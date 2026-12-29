local _, ns = ...

local GuildCache = {
    -- In-memory reverse index: guildKey -> { [playerKey] = true }
    _guildIndex = {},
    _entryCount = 0,
}
ns.GuildCache, ns.Cache = GuildCache, GuildCache
local Cache = GuildCache

local function retentionTTL()
    return (ns.db and ns.db.coreSettings and ns.db.coreSettings.retentionTTL)
        or (ns.ignore and ns.ignore.settings and ns.ignore.settings.guildCacheTTL)
        or (86400 * 30)
end

local function maxEntriesLimit()
    return (ns.db and ns.db.coreSettings and ns.db.coreSettings.maxEntries)
        or (ns.ignore and ns.ignore.settings and ns.ignore.settings.guildCacheMaxEntries)
        or 5000
end

local function guildFreshTTL()
    return (ns.db and ns.db.coreSettings and ns.db.coreSettings.guildTTL) or 86400
end

local function zoneFreshTTL()
    return (ns.db and ns.db.coreSettings and ns.db.coreSettings.zoneTTL) or 180
end

Cache.GetRetentionTTL = retentionTTL
Cache.GetMaxEntries = maxEntriesLimit
Cache.GetGuildFreshTTL = guildFreshTTL
Cache.GetZoneFreshTTL = zoneFreshTTL

function Cache:SetTTL(kind, seconds)
    if not ns.db then return false end
    local val = tonumber(seconds)
    if not val or val < 1 or val >= math.huge then return false end
    ns.db.coreSettings = ns.db.coreSettings or {}
    if kind == "zone" then
        ns.db.coreSettings.zoneTTL = val
    elseif kind == "guild" then
        ns.db.coreSettings.guildTTL = val
    elseif kind == "retention" then
        ns.db.coreSettings.retentionTTL = val
        if ns.ignore and ns.ignore.settings then ns.ignore.settings.guildCacheTTL = val end
    elseif kind == "maxEntries" then
        ns.db.coreSettings.maxEntries = math.floor(val)
        if ns.ignore and ns.ignore.settings then ns.ignore.settings.guildCacheMaxEntries = math.floor(val) end
        self:PruneOverflow()
    else
        return false
    end
    ns:Emit("SETTINGS_CHANGED")
    return true
end

local function IndexRemove(playerKey, oldGuildKey)
    if not oldGuildKey then
        return
    end
    local bucket = GuildCache._guildIndex[oldGuildKey]
    if bucket then
        bucket[playerKey] = nil
        if next(bucket) == nil then
            GuildCache._guildIndex[oldGuildKey] = nil
        end
    end
end

local function IndexAdd(playerKey, newGuildKey)
    if not newGuildKey then
        return
    end
    local bucket = GuildCache._guildIndex[newGuildKey]
    if not bucket then
        bucket = {}
        GuildCache._guildIndex[newGuildKey] = bucket
    end
    bucket[playerKey] = true
end

local function expire(key, entry, preview)
    local now, ttl = time(), retentionTTL()
    local last = entry.lastSeen or entry.updatedAt or 0
    local freshZone = entry.zoneUpdatedAt and now - entry.zoneUpdatedAt <= zoneFreshTTL()
    if last > 0 and now - last > ttl and not freshZone then
        if not preview then
            IndexRemove(key, entry.guildKey)
            ns.db.observations[key] = nil
            GuildCache._entryCount = GuildCache._entryCount - 1
        end
        return nil
    end
    if entry.guildUpdatedAt and now - entry.guildUpdatedAt > ttl then
        if preview then return nil end
        IndexRemove(key, entry.guildKey)
        entry.guild, entry.guildKey, entry.guildUpdatedAt, entry.source = nil, nil, nil, nil
    end
    return entry
end

function GuildCache:RebuildIndex()
    if not ns.db or not ns.db.observations then return end
    self._guildIndex, self._entryCount = {}, 0
    for key, e in pairs(ns.db.observations) do
        self._entryCount = self._entryCount + 1
        if expire(key, e) then IndexAdd(key, e.guildKey) end
    end
    self:PruneOverflow()
end

function GuildCache:GetEntryCount()
    return self._entryCount
end

function GuildCache:GetEntry(name, preview)
    local key = ns.NormalizeKey(name)
    local e = ns.db and ns.db.observations[key]
    if e then return expire(key, e, preview) end
end

local function IsInferred(source)
    return source == "guild_mention" or source == "recruit_ad"
end

-- The third result distinguishes observed membership from chat attribution.
function GuildCache:GetGuild(playerName, preview)
    local entry = self:GetEntry(playerName, preview)
    if not entry or not entry.guildKey then
        return nil, nil
    end
    return entry.guild, entry.guildKey, not IsInferred(entry.source)
end

function GuildCache:GetKnownMemberCount(guildName)
    local gKey = ns.NormalizeGuildKey(guildName)
    if not gKey then
        return 0
    end
    local bucket = self._guildIndex[gKey]
    if not bucket then
        return 0
    end
    local n = 0
    for key in pairs(bucket) do
        if self:GetGuild(key, true) then n = n + 1 end
    end
    return n
end

function GuildCache:GetKnownMembers(guildName)
    local out = {}
    local gKey = ns.NormalizeGuildKey(guildName)
    if not gKey then
        return out
    end
    local bucket = self._guildIndex[gKey]
    if not bucket then
        return out
    end
    for pKey in pairs(bucket) do
        local entry = ns.db and ns.db.observations[pKey]
        if self:GetGuild(pKey, true) then table.insert(out, (entry and entry.name) or pKey) end
    end
    table.sort(out)
    return out
end

function GuildCache:PruneOverflow(newest)
    if not ns.db or not ns.db.observations then
        return
    end
    local maxEntries = maxEntriesLimit()
    if self._entryCount <= maxEntries then
        return
    end
    -- Evict oldest 10% to avoid sorting on every insert
    local all = {}
    for pKey, entry in pairs(ns.db.observations) do
        if pKey ~= newest then
            table.insert(all, { key = pKey, ts = entry.lastSeen or entry.updatedAt or 0, gKey = entry.guildKey })
        end
    end
    table.sort(all, function(a, b)
        if a.ts == b.ts then return a.key < b.key end
        return a.ts < b.ts
    end)
    local targetRemove = self._entryCount - math.max(1, math.floor(maxEntries * 0.9))
    for i = 1, math.min(targetRemove, #all) do
        local item = all[i]
        IndexRemove(item.key, item.gKey)
        ns.db.observations[item.key] = nil
        self._entryCount = math.max(0, self._entryCount - 1)
    end
end

function Cache:RecordGuildMember(name, guild, source, extra)
    local fields = extra or {}
    fields.guild, fields.source = guild, source
    return self:Upsert(name, fields)
end

function Cache:Upsert(name, fields)
    local key = ns.NormalizeKey(name)
    if ns.conflict or not key or not ns.db then return end
    local e = self:GetEntry(key)
    local source = ns.SafeString(fields.source) or "unknown"
    if e and IsInferred(source) and e.guildUpdatedAt and
        (not IsInferred(e.source) or (e.source == "recruit_ad" and source == "guild_mention")) then
        return e
    end
    if not e then
        e = { name = ns.NormalizeName(name), fullName = name }
        ns.db.observations[key] = e
        self._entryCount = self._entryCount + 1
    end
    local now = time()
    local guild = ns.SafeString(fields.guild)
    local gkey, display = ns.NormalizeGuildKey(guild)
    if gkey or guild == "" then
        IndexRemove(key, e.guildKey)
        e.guildKey, e.guild = gkey, display or ""
        e.guildUpdatedAt, e.source = now, source
        IndexAdd(key, gkey)
    end
    local zone = ns.SafeString(fields.zone)
    if zone and zone ~= "" then
        e.zone, e.zoneUpdatedAt, e.zoneSource = zone, now, source
    end
    for _, field in ipairs({ "class", "classLocalized", "level", "race", "guid", "fullName" }) do
        local value = fields[field]
        if not ns.IsSecret(value) and value and (field ~= "level" or value > 0) then
            e[field] = value
            if e.fieldTimes then e.fieldTimes[field] = now end
        end
    end
    e.updatedAt = e.guildUpdatedAt or now
    e.lastSeen = now
    self:PruneOverflow(key)
    ns:Emit("OBSERVED", key, source)
    return e
end

Cache.Get = Cache.GetEntry
function Cache:FormatAge(ts)
    return ns.FormatAge(ts)
end

function Cache:IsGuildFresh(name, maxAge)
    local entry = self:Get(name)
    if not entry or IsInferred(entry.source) or entry.guild == nil then
        return false
    end
    local ts = entry.guildUpdatedAt or entry.updatedAt
    if not ts then
        return false
    end
    local ttl = maxAge or guildFreshTTL()
    return (time() - ts) <= ttl
end

function Cache:IsZoneFresh(name, maxAge)
    local entry = self:Get(name)
    if not entry or not entry.zone or entry.zone == "" then
        return false
    end
    local ts = entry.zoneUpdatedAt or entry.updatedAt
    if not ts then
        return false
    end
    local ttl = maxAge or zoneFreshTTL()
    return (time() - ts) <= ttl
end

function Cache:IsFresh(name)
    return self:IsGuildFresh(name) and self:IsZoneFresh(name)
end

-- === Personal Player Notes ===

function Cache:GetPlayerNote(name)
    if not ns.db or type(ns.db.playerNotes) ~= "table" then
        return nil
    end
    local key = ns.NormalizeKey(name)
    if not key then
        return nil
    end
    local note = ns.db.playerNotes[key]
    return (note and note ~= "") and note or nil
end

function Cache:SetPlayerNote(name, noteText)
    if not ns.db then
        return false
    end
    local key = ns.NormalizeKey(name)
    if not key then
        return false
    end
    if type(ns.db.playerNotes) ~= "table" then
        ns.db.playerNotes = {}
    end
    local clean = noteText and strtrim(noteText) or ""
    if clean == "" then
        ns.db.playerNotes[key] = nil
    else
        ns.db.playerNotes[key] = clean
    end
    if ns.Emit then
        ns:Emit("PLAYER_NOTES_CHANGED", key)
    end
    return true
end

local function CaptureUnit(unit, source, allowRetry)
    if ns.IsSecret(unit) or not ns.db or ns.conflict or not unit or not ns.Read(UnitExists, unit) then
        return
    end
    if not ns.Read(UnitIsPlayer, unit) then
        return
    end

    local fullName = ns.GetUnitFullName(unit)
    if not fullName then
        return
    end

    local guildName = GetGuildInfo and ns.SafeString(GetGuildInfo(unit))

    local classFile, className
    if UnitClass then className, classFile = UnitClass(unit) end
    local level = UnitLevel and UnitLevel(unit)
    if ns.IsSecret(classFile) then classFile = nil end
    if ns.IsSecret(level) then level = nil end

    local zone = source ~= "group" and GetRealZoneText and ns.SafeString(GetRealZoneText()) or nil
    Cache:Upsert(fullName, {
        source = source, guild = guildName, class = classFile, classLocalized = className, level = level, zone = zone,
        race = UnitRace and ns.SafeString(UnitRace(unit)),
        guid = UnitGUID and ns.SafeString(UnitGUID(unit)),
    })

    -- Nameplate guild packets can arrive shortly after NAME_PLATE_UNIT_ADDED; retry once on same GUID
    if allowRetry and not guildName and C_Timer and C_Timer.After and UnitGUID then
        local guid = ns.SafeString(UnitGUID(unit))
        if guid then
            C_Timer.After(0.5, function()
                if ns.Read(UnitExists, unit) and ns.Read(UnitIsPlayer, unit) and ns.SafeString(UnitGUID(unit)) == guid then
                    CaptureUnit(unit, source, false)
                end
            end)
        end
    end
end

local GUILD_SCAN_THROTTLE = 10
local lastGuildScanAt = -10

local function ScanOwnGuildRoster()
    if not ns.db or ns.conflict or not ns.Read(IsInGuild) then
        return
    end
    local now = GetTime and GetTime() or 0
    if (now - lastGuildScanAt) < GUILD_SCAN_THROTTLE then
        return
    end
    lastGuildScanAt = now

    local myGuild = ns.GetPlayerGuildName()
    if not myGuild or not GetNumGuildMembers or not GetGuildRosterInfo then
        return
    end
    local total = GetNumGuildMembers()
    if ns.IsSecret(total) or not total then return end
    for i = 1, total do
        local fullName, _, _, level, className, zone, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if not ns.IsSecret(online) and online and not ns.IsSecret(fullName) and fullName then
            GuildCache:RecordGuildMember(fullName, myGuild, "own_guild", { class = classFile, classLocalized = className, level = level, zone = zone })
        end
    end
end

local tickerStarted = false
ns:On("DB_READY", function()
    GuildCache:RebuildIndex()
    if not tickerStarted and C_Timer and C_Timer.NewTicker then
        tickerStarted = true
        C_Timer.NewTicker(300, function() if not ns.conflict then GuildCache:RebuildIndex() end end)
    end
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("GUILD_INVITE_REQUEST")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")

frame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if not ns.db or ns.conflict then
        return
    end
    if event == "GUILD_INVITE_REQUEST" then
        local guild = ns.SafeString(arg2)
        if guild then Cache:RecordGuildMember(arg1, guild, "guild_invite") end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        CaptureUnit("mouseover", "mouseover", false)
    elseif event == "PLAYER_TARGET_CHANGED" then
        CaptureUnit("target", "target", false)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        CaptureUnit(arg1, "nameplate", true)
    elseif event == "GROUP_ROSTER_UPDATE" then
        ns.ForEachGroupUnit(function(unit)
            CaptureUnit(unit, "group", false)
        end)
    elseif event == "GUILD_ROSTER_UPDATE" then
        ScanOwnGuildRoster()
    end
end)
