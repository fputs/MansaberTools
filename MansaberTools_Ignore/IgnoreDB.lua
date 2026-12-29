local ns = MansaberTools

local IgnoreDB = {
    MAX_NATIVE_IGNORES = 50,
    _isSyncingNative = false,
    _lastNativeKeys = nil,
    _pendingNativeAdds = {},
    _pendingNativeRemovals = {},
    _cancelledRemovals = {},
}
ns.IgnoreDB = IgnoreDB

local function IsExpired(rec)
    return rec and rec.expiresAt and rec.expiresAt > 0 and time() >= rec.expiresAt
end

local function ComputeExpiresAt(days)
    local d = tonumber(days)
    if d and d > 0 then
        return time() + math.floor(d * 86400)
    end
    return nil
end

local function GetNativeIgnoreMap()
    local map = {}
    if not (C_FriendList and C_FriendList.GetNumIgnores and C_FriendList.GetIgnoreName) then
        return map, 0, false
    end
    local ok, num = pcall(C_FriendList.GetNumIgnores)
    if not ok or ns.IsSecret(num) or type(num) ~= "number" or num < 0 then
        return map, 0, false
    end
    local complete = true
    for i = 1, num do
        local readable, name = pcall(C_FriendList.GetIgnoreName, i)
        local raw = readable and ns.SafeString(name) or nil
        local key = ns.NormalizeKey(raw)
        if key and not map[key] then
            map[key] = raw
        else
            -- An unreadable or duplicate slot makes absence ambiguous.
            complete = false
        end
    end
    return map, num, complete
end

local function ShouldNativeSyncSource(source)
    return source == "manual" or source == "native_import"
end

-- Menus and editors hold a reference to the decision they were opened for.
-- Replacing it must invalidate stale actions even for the same name.
local function copyDecision(existing)
    if not existing then return end
    local rec = {}
    for k, v in pairs(existing) do rec[k] = v end
    return rec
end

-- === Player Ignores ===

function IgnoreDB:AddPlayer(name, opts)
    if not ns.ignore then
        return false, "DB not ready"
    end
    opts = opts or {}
    local displayName = ns.NormalizeName(name)
    local key = ns.NormalizeKey(displayName)
    if not key or not displayName then
        return false, "Invalid player name"
    end

    local selfKey = ns.NormalizeKey(ns.GetPlayerFullName())
    if selfKey and key == selfKey then
        return false, "Cannot ignore yourself"
    end

    local existing = ns.ignore.players[key]
    local source = opts.source or (existing and existing.source) or "manual"
    local rec = copyDecision(existing) or {
        name = displayName,
        addedAt = time(),
        nativeSynced = false,
    }
    rec.name = displayName
    rec.source = source
    if opts.note ~= nil then
        rec.note = strtrim(tostring(opts.note))
    elseif rec.note == nil then
        rec.note = ""
    end
    if opts.expiresDays ~= nil then
        rec.expiresAt = ComputeExpiresAt(opts.expiresDays)
    end
    if opts.class then
        rec.class = opts.class
    end
    ns.ignore.players[key] = rec

    local requested = self._pendingNativeRemovals[key]
    if type(requested) == "number" then self._cancelledRemovals[key] = requested end
    self._pendingNativeRemovals[key] = nil
    if not ShouldNativeSyncSource(source) then rec.nativeSynced = false end
    if opts.syncNative ~= false and ns.ignore.settings.syncNativeIgnores and ShouldNativeSyncSource(source) then
        -- A new local decision takes precedence over a prior native removal.
        if self._lastNativeKeys then self._lastNativeKeys[key] = nil end
        self:SyncWithNative()
    end

    ns:Emit("IGNORE_DB_CHANGED", "player_add", key, rec)
    return true, rec
end

function IgnoreDB:RemovePlayer(name, opts)
    if not ns.ignore then
        return false
    end
    opts = opts or {}
    local key = ns.NormalizeKey(name)
    if not key then
        return false
    end
    local existing = ns.ignore.players[key]
    if not existing then
        return false
    end
    ns.ignore.players[key] = nil

    if ns.Enabled("ignore") and opts.syncNative ~= false
        and ns.ignore.settings.syncNativeIgnores
        and C_FriendList and C_FriendList.DelIgnore
    then
        -- At login badges are unconfirmed. Stage expiry before the first
        -- import, and let a complete snapshot determine whether to delete.
        if existing.nativeSynced or self._pendingNativeAdds[key]
            or (IsExpired(existing) and ShouldNativeSyncSource(existing.source)) then
            -- Also cancel an add that hasn't appeared in the native list yet.
            self._pendingNativeRemovals[key] = true
            if not opts.deferSync then self:SyncWithNative() end
        end
    end

    ns:Emit("IGNORE_DB_CHANGED", "player_remove", key)
    return true
end

function IgnoreDB:GetPlayer(name)
    if not ns.ignore then
        return nil
    end
    local key = ns.NormalizeKey(name)
    if not key then
        return nil
    end
    local rec = ns.ignore.players[key]
    if rec and IsExpired(rec) then
        self:RemovePlayer(key)
        return nil
    end
    return rec
end

function IgnoreDB:SetPlayerNote(name, note)
    local rec = self:GetPlayer(name)
    if not rec then
        return false
    end
    rec.note = strtrim(tostring(note or ""))
    ns:Emit("IGNORE_DB_CHANGED", "player_update", ns.NormalizeKey(name), rec)
    return true
end

function IgnoreDB:SetExpiry(kind, name, days)
    local d = tonumber(days)
    if not d or d < 0 or d ~= math.floor(d) or d * 86400 >= math.huge then
        return false, "Enter whole days, or 0 for never."
    end
    local key, rec
    if kind == "player" then
        key = ns.NormalizeKey(name)
        rec = self:GetPlayer(name)
    elseif kind == "guild" then
        key = ns.NormalizeGuildKey(name)
        rec = self:GetGuildByKey(key)
    end
    if not rec then return false, "Ignore not found." end
    rec.expiresAt = ComputeExpiresAt(d)
    ns:Emit("IGNORE_DB_CHANGED", kind .. "_update", key, rec)
    return true, ns.FormatExpiry(rec.expiresAt)
end

function IgnoreDB:SetPlayerExpiry(name, days)
    return self:SetExpiry("player", name, days)
end

-- Checks direct player ignore AND cached guild membership against ignored guilds.
-- Returns: isIgnored (bool), kind ("player" | "guild" | nil), record (table | nil)
function IgnoreDB:IsPlayerIgnored(name, preview)
    if not ns.ignore then
        return false, nil, nil
    end
    local key = ns.NormalizeKey(name)
    if not key then
        return false, nil, nil
    end

    local selfKey = ns.NormalizeKey(ns.GetPlayerFullName())
    if selfKey and key == selfKey then
        return false, nil, nil
    end

    local pRec = ns.ignore.players[key]
    if pRec then
        if IsExpired(pRec) then
            if not preview then self:RemovePlayer(key) end
        else
            return true, "player", pRec
        end
    end

    if ns.GuildCache then
        local guildName, guildKey = ns.GuildCache:GetGuild(key, preview)
        if guildKey then
            local gRec = self:GetGuildByKey(guildKey, preview)
            if gRec and not self:IsOwnGuild(guildKey) then
                return true, "guild", gRec, guildName
            end
        end
    end

    return false, nil, nil
end

function IgnoreDB:GetPlayerCount()
    if not ns.ignore then
        return 0
    end
    local n = 0
    for _ in pairs(ns.ignore.players) do
        n = n + 1
    end
    return n
end

function IgnoreDB:GetSortedPlayers(searchFilter)
    local list = {}
    if not ns.ignore then
        return list
    end
    local q = searchFilter and string.lower(strtrim(searchFilter)) or ""
    for key, rec in pairs(ns.ignore.players) do
        if not IsExpired(rec) then
            if q == ""
                or string.find(key, q, 1, true)
                or (rec.note and string.find(string.lower(rec.note), q, 1, true))
            then
                table.insert(list, { key = key, rec = rec })
            end
        end
    end
    table.sort(list, function(a, b)
        return a.key < b.key
    end)
    return list
end

-- === Guild Ignores & Whitelist (Unlimited Addon Layer — Never Touches Native 50-Slot List) ===

function IgnoreDB:IsOwnGuild(guildName)
    local myGuild = ns.GetPlayerGuildName()
    if not myGuild then
        return false
    end
    local myKey = ns.NormalizeGuildKey(myGuild)
    local targetKey = ns.NormalizeGuildKey(guildName)
    return myKey ~= nil and myKey == targetKey
end

function IgnoreDB:IsGuildWhitelisted(guildName)
    if not ns.ignore then
        return false
    end
    if self:IsOwnGuild(guildName) then
        return true
    end
    local gKey = ns.NormalizeGuildKey(guildName)
    return gKey ~= nil and ns.ignore.guildWhitelist[gKey] ~= nil
end

function IgnoreDB:WhitelistGuild(guildName, note)
    if not ns.ignore then
        return false, nil
    end
    local gKey, displayName = ns.NormalizeGuildKey(guildName)
    if not gKey then
        return false, nil
    end
    ns.ignore.guildWhitelist[gKey] = {
        name = displayName,
        addedAt = time(),
        note = strtrim(tostring(note or "")),
    }
    -- Whitelisting a guild also removes it from the ignored guilds table
    if ns.ignore.guilds[gKey] then
        ns.ignore.guilds[gKey] = nil
    end
    ns:Emit("IGNORE_DB_CHANGED", "guild_whitelist", gKey)
    return true, displayName
end

function IgnoreDB:UnwhitelistGuild(guildName)
    if not ns.ignore then
        return false
    end
    local gKey = ns.NormalizeGuildKey(guildName)
    if not gKey or not ns.ignore.guildWhitelist[gKey] then
        return false
    end
    ns.ignore.guildWhitelist[gKey] = nil
    ns:Emit("IGNORE_DB_CHANGED", "guild_unwhitelist", gKey)
    return true
end

function IgnoreDB:AddGuild(guildName, opts)
    if not ns.ignore then
        return false, "DB not ready"
    end
    opts = opts or {}
    local gKey, displayName = ns.NormalizeGuildKey(guildName)
    if not gKey or not displayName then
        return false, "Invalid guild name"
    end

    if self:IsOwnGuild(displayName) and not opts.allowOwnGuild then
        return false, "Cannot ignore your own guild"
    end

    if not opts.force and self:IsGuildWhitelisted(displayName) then
        return false, "Guild is whitelisted"
    end

    if opts.force and ns.ignore.guildWhitelist[gKey] then
        ns.ignore.guildWhitelist[gKey] = nil
    end

    local existing = ns.ignore.guilds[gKey]
    local rec = copyDecision(existing) or {
        name = displayName,
        addedAt = time(),
    }
    rec.name = displayName
    rec.source = opts.source or "manual"
    rec.auditId = opts.auditId
    rec.reason = opts.reason or "Manual"
    if opts.note ~= nil then
        rec.note = strtrim(tostring(opts.note))
    elseif rec.note == nil then
        rec.note = ""
    end
    rec.sampleMsg = opts.sampleMsg
    rec.sampleSender = opts.sampleSender
    if opts.expiresDays ~= nil then
        rec.expiresAt = ComputeExpiresAt(opts.expiresDays)
    end
    ns.ignore.guilds[gKey] = rec

    ns:Emit("IGNORE_DB_CHANGED", "guild_add", gKey, rec)
    return true, rec
end

function IgnoreDB:RemoveGuild(guildName)
    if not ns.ignore then
        return false
    end
    local gKey = ns.NormalizeGuildKey(guildName)
    if not gKey or not ns.ignore.guilds[gKey] then
        return false
    end
    ns.ignore.guilds[gKey] = nil
    ns:Emit("IGNORE_DB_CHANGED", "guild_remove", gKey)
    return true
end

function IgnoreDB:GetGuildByKey(gKey, preview)
    if not ns.ignore or not gKey then
        return nil
    end
    local rec = ns.ignore.guilds[gKey]
    if rec and IsExpired(rec) then
        if not preview then
            ns.ignore.guilds[gKey] = nil
            ns:Emit("IGNORE_DB_CHANGED", "guild_expire", gKey)
        end
        return nil
    end
    return rec
end

function IgnoreDB:IsGuildIgnored(guildName, preview)
    local gKey = ns.NormalizeGuildKey(guildName)
    if not gKey then
        return false, nil
    end
    local rec = self:GetGuildByKey(gKey, preview)
    if rec and self:IsOwnGuild(guildName) then return false, nil end
    return rec ~= nil, rec
end

function IgnoreDB:SetGuildNote(guildName, note)
    local gKey = ns.NormalizeGuildKey(guildName)
    local rec = self:GetGuildByKey(gKey)
    if not rec then
        return false
    end
    rec.note = strtrim(tostring(note or ""))
    ns:Emit("IGNORE_DB_CHANGED", "guild_update", gKey, rec)
    return true
end

function IgnoreDB:SetGuildExpiry(guildName, days)
    return self:SetExpiry("guild", guildName, days)
end

function IgnoreDB:GetGuildCount()
    if not ns.ignore then
        return 0
    end
    local n = 0
    for _ in pairs(ns.ignore.guilds) do
        n = n + 1
    end
    return n
end

function IgnoreDB:GetWhitelistCount()
    if not ns.ignore then
        return 0
    end
    local n = 0
    for _ in pairs(ns.ignore.guildWhitelist) do
        n = n + 1
    end
    return n
end

function IgnoreDB:GetSortedGuilds(searchFilter)
    local list = {}
    if not ns.ignore then
        return list
    end
    local q = searchFilter and string.lower(strtrim(searchFilter)) or ""
    for key, rec in pairs(ns.ignore.guilds) do
        if not IsExpired(rec) then
            if q == ""
                or string.find(key, q, 1, true)
                or (rec.reason and string.find(string.lower(rec.reason), q, 1, true))
                or (rec.note and string.find(string.lower(rec.note), q, 1, true))
            then
                table.insert(list, { key = key, rec = rec })
            end
        end
    end
    table.sort(list, function(a, b)
        if (a.rec.addedAt or 0) ~= (b.rec.addedAt or 0) then
            return (a.rec.addedAt or 0) > (b.rec.addedAt or 0)
        end
        return a.key < b.key
    end)
    return list
end

function IgnoreDB:GetSortedWhitelist(searchFilter)
    local list = {}
    if not ns.ignore then
        return list
    end
    local q = searchFilter and string.lower(strtrim(searchFilter)) or ""
    for key, rec in pairs(ns.ignore.guildWhitelist) do
        if q == "" or string.find(key, q, 1, true) then
            table.insert(list, { key = key, rec = rec })
        end
    end
    table.sort(list, function(a, b)
        return a.key < b.key
    end)
    return list
end

-- === Blizzard 50-Slot Native Ignore Synchronization ===

function IgnoreDB:GetNativeUsage()
    local _, count = GetNativeIgnoreMap()
    return count, self.MAX_NATIVE_IGNORES
end

function IgnoreDB:SyncWithNative()
    if not ns.Enabled("ignore") or not ns.ignore.settings.syncNativeIgnores then
        return 0, 0
    end
    if not (C_FriendList and C_FriendList.GetNumIgnores and C_FriendList.GetIgnoreName and C_FriendList.AddIgnore) then
        return 0, 0
    end
    if self._isSyncingNative then
        return 0, 0
    end

    local nativeMap, nativeCount, complete = GetNativeIgnoreMap()
    if not complete then return 0, 0 end

    self._isSyncingNative = true
    local imported, pushed = 0, 0
    local changed = false
    local now = time()

    -- Process local removals first. Re-read to reclaim slots immediately
    -- when DelIgnore completes while our event guard is active.
    local attemptedRemoval = false
    for key in pairs(self._pendingNativeRemovals) do
        if nativeMap[key] then
            self._pendingNativeAdds[key] = nil
            local ok, result = pcall(C_FriendList.DelIgnore, nativeMap[key])
            if ok and not ns.IsSecret(result) and result ~= false then self._pendingNativeRemovals[key] = now end
            attemptedRemoval = true
        end
    end
    if attemptedRemoval then
        nativeMap, nativeCount, complete = GetNativeIgnoreMap()
        if not complete then
            self._isSyncingNative = false
            return 0, 0
        end
    end

    -- Reserve slots for asynchronous adds, but never treat a request as a
    -- confirmed ignore. A lost acknowledgement can be retried on a later sync.
    for key, requestedAt in pairs(self._pendingNativeAdds) do
        if nativeMap[key] or now - requestedAt >= 30 then
            self._pendingNativeAdds[key] = nil
        else
            nativeCount = nativeCount + 1
        end
    end

    for key in pairs(self._pendingNativeRemovals) do
        if not nativeMap[key] and not self._pendingNativeAdds[key] then
            self._pendingNativeRemovals[key] = nil
        end
    end

    -- A delayed acknowledgement of our own deletion must not erase a
    -- newer manual decision. Leave it eligible for the push below.
    for key, sentAt in pairs(self._cancelledRemovals) do
        if now - sentAt >= 30 then
            self._cancelledRemovals[key] = nil
        elseif not nativeMap[key] then
            if self._lastNativeKeys then self._lastNativeKeys[key] = nil end
            self._cancelledRemovals[key] = nil
        end
    end

    -- 1. Propagate removals made via Blizzard's native Ignore UI since our last snapshot
    if self._lastNativeKeys then
        for prevKey in pairs(self._lastNativeKeys) do
            if not nativeMap[prevKey] and ns.ignore.players[prevKey] and ns.ignore.players[prevKey].nativeSynced then
                ns.ignore.players[prevKey] = nil
                changed = true
                ns.Debug("Native un-ignore propagated for " .. prevKey)
            end
        end
    end

    -- 2. Import any native ignores missing from MansaberToolsDB.ignore.players
    for key, rawName in pairs(nativeMap) do
        local rec = ns.ignore.players[key]
        if not rec and not self._pendingNativeRemovals[key] then
            ns.ignore.players[key] = {
                name = ns.NormalizeName(rawName) or rawName,
                note = "",
                source = "native_import",
                addedAt = time(),
                nativeSynced = true,
            }
            imported = imported + 1
            changed = true
        elseif rec and ShouldNativeSyncSource(rec.source) and not rec.nativeSynced then
            changed = true
            rec.nativeSynced = true
        end
    end

    -- 3. Push eligible manual players into native slots up to MAX_NATIVE_IGNORES (50)
    local candidates = {}
    -- Reconcile saved badges once on login. With all slots occupied there
    -- is no need to scan the unlimited addon list for every new local add.
    local hasSpace = nativeCount < self.MAX_NATIVE_IGNORES
    if hasSpace or not self._lastNativeKeys then
        for key, rec in pairs(ns.ignore.players) do
            if not nativeMap[key] then
                rec.nativeSynced = false
                if hasSpace and not self._pendingNativeAdds[key]
                    and not IsExpired(rec) and ShouldNativeSyncSource(rec.source)
                then
                    table.insert(candidates, { key = key, rec = rec })
                end
            end
        end
    end
    table.sort(candidates, function(a, b)
        local aAt = a.rec.addedAt or 0
        local bAt = b.rec.addedAt or 0
        if aAt ~= bAt then
            return aAt < bAt
        end
        return a.key < b.key
    end)

    for _, item in ipairs(candidates) do
        if nativeCount >= self.MAX_NATIVE_IGNORES then
            break
        end
        local ok, result = pcall(C_FriendList.AddIgnore, item.rec.name)
        if ok and not ns.IsSecret(result) and result ~= false then
            nativeCount = nativeCount + 1
            self._pendingNativeAdds[item.key] = now
            pushed = pushed + 1
        end
    end

    -- Some clients update synchronously while the event guard is active.
    -- Only record names actually observed, never speculative additions.
    if pushed > 0 then
        local after, _, readable = GetNativeIgnoreMap()
        if readable then
            for key in pairs(self._pendingNativeAdds) do
                if after[key] and ns.ignore.players[key] then
                    self._pendingNativeAdds[key] = nil
                    nativeMap[key] = after[key]
                    ns.ignore.players[key].nativeSynced = true
                    changed = true
                end
            end
        end
    end
    self._lastNativeKeys = nativeMap
    self._isSyncingNative = false

    if changed then
        ns:Emit("IGNORE_DB_CHANGED", "native_sync")
    end
    return pushed, imported
end

function IgnoreDB:PruneExpired()
    if ns.conflict or not ns.ignore then
        return 0
    end
    local pruned = 0
    local expiredPlayers = {}
    for key, rec in pairs(ns.ignore.players) do
        if IsExpired(rec) then
            table.insert(expiredPlayers, key)
        end
    end
    for _, key in ipairs(expiredPlayers) do
        self:RemovePlayer(key, {deferSync=true})
        pruned = pruned + 1
    end
    if #expiredPlayers > 0 then self:SyncWithNative() end

    local expiredGuilds = {}
    for key, rec in pairs(ns.ignore.guilds) do
        if IsExpired(rec) then
            table.insert(expiredGuilds, key)
        end
    end
    for _, key in ipairs(expiredGuilds) do
        self:RemoveGuild(key)
        pruned = pruned + 1
    end
    return pruned
end

-- === Event Wiring ===

ns:On("ADDON_READY", function()
    IgnoreDB:PruneExpired()
    IgnoreDB:SyncWithNative()
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(30, function()
            if next(IgnoreDB._pendingNativeAdds) or next(IgnoreDB._pendingNativeRemovals) then
                IgnoreDB:SyncWithNative()
            end
        end)
        C_Timer.NewTicker(300, function()
            IgnoreDB:PruneExpired()
        end)
    end
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("IGNORELIST_UPDATE")
frame:SetScript("OnEvent", function(_, event)
    if event == "IGNORELIST_UPDATE" and ns.ignore and not IgnoreDB._isSyncingNative then
        IgnoreDB:SyncWithNative()
    end
end)

function IgnoreDB:ResetNative()
    self._lastNativeKeys = nil
    wipe(self._pendingNativeAdds)
    wipe(self._pendingNativeRemovals)
    wipe(self._cancelledRemovals)
end
