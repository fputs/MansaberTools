local ns = MansaberTools

local WhisperTracker = {
    candidates = {}, -- key -> candidate table
    order = {},      -- array of keys
}
ns.WhisperTracker = WhisperTracker

local PURE_DPS_CLASSES = {
    MAGE = true,
    ROGUE = true,
    WARLOCK = true,
    HUNTER = true,
}

local ROLE_PATTERNS = {
    Tank = {
        "%f[%a]tank%f[%A]", "%f[%a]tanque%f[%A]", "%f[%a]mt%f[%A]", "%f[%a]ot%f[%A]", "%f[%a]prot%f[%A]",
    },
    Healer = {
        "%f[%a]heal", "%f[%a]resto%f[%A]", "%f[%a]holy%f[%A]", "%f[%a]disc%f[%A]",
        "%f[%a]heiler%f[%A]", "%f[%a]soin%f[%A]", "%f[%a]cura",
    },
    DPS = {
        "%f[%a]dps%f[%A]", "%f[%a]dd%f[%A]", "%f[%a]ret%f[%A]", "%f[%a]shadow%f[%A]", "%f[%a]fury%f[%A]",
        "%f[%a]arms%f[%A]", "%f[%a]boomkin%f[%A]", "%f[%a]ele%f[%A]", "%f[%a]enh%f[%A]",
    },
}
local ROLE_ORDER = { "Tank", "Healer", "DPS" }

local LFG_EXTRA_PATTERNS = {
    "%f[%a]inv", "%f[%a]tank", "%f[%a]feral%f[%A]", "%f[%a]lfg%f[%A]",
    "%f[%a]spot%f[%A]", "%f[%a]room%f[%A]", "%f[%a]join%f[%A]", "%f[%a]come%f[%A]",
    "%f[%a]run%f[%A]", "%f[%a]group%f[%A]", "%f[%a]grupo%f[%A]", "%f[%a]gruppe%f[%A]",
    "%f[%a]groupe%f[%A]", "%f[%a]ready%f[%A]", "%f[%a]omw%f[%A]", "%d%d",
}

local function matchesAny(lowerText, patterns)
    for i = 1, #patterns do
        if lowerText:find(patterns[i]) then return true end
    end
    return false
end

local function hasLFGIntent(text)
    local lower = string.lower(text or "")
    for _, role in ipairs(ROLE_ORDER) do
        if matchesAny(lower, ROLE_PATTERNS[role]) then return true end
    end
    return matchesAny(lower, LFG_EXTRA_PATTERNS)
end

local function getGroupMemberKeys()
    local members = {}
    ns.ForEachGroupUnit(function(unit)
        local key = ns.NormalizeKey(ns.GetUnitFullName(unit))
        if key then members[key] = true end
    end)
    return members
end

local function isUnitInCurrentGroup(targetKey)
    return targetKey ~= nil and getGroupMemberKeys()[targetKey] == true
end

local function isFriendOrGuildmate(fullName)
    if ns.IsFriend(fullName) then return true end
    if ns.Read(IsInGuild) and GetGuildInfo and ns.Cache then
        local myGuild = ns.SafeString(GetGuildInfo("player"))
        local cached = ns.Cache:IsGuildFresh(fullName) and ns.Cache:Get(fullName)
        if myGuild and myGuild ~= "" and cached and cached.guild
            and ns.NormalizeGuildKey(cached.guild) == ns.NormalizeGuildKey(myGuild) then
            return true
        end
    end
    return false
end

local function inferRole(classFile, whispers)
    if classFile and PURE_DPS_CLASSES[classFile] then return "DPS" end
    if whispers then
        for i = #whispers, 1, -1 do
            local txt = string.lower(whispers[i].text or "")
            for _, role in ipairs(ROLE_ORDER) do
                if matchesAny(txt, ROLE_PATTERNS[role]) then return role end
            end
        end
    end
    return "Unknown"
end

function WhisperTracker:IsWithdrawMessage(text)
    return ns.IsWithdrawMessage(text)
end

function WhisperTracker:ShouldCapture()
    if not ns.Enabled("lfg") then return false end
    if ns.lfg and ns.lfg.settings and ns.lfg.settings.captureAlways then return true end
    return ns.GroupFinder ~= nil and ns.GroupFinder:IsListed()
end

function WhisperTracker:GetCandidateAge(c)
    if not c or not c.lastSeen then return 0 end
    return math.max(0, time() - c.lastSeen)
end

function WhisperTracker:IsStale(c)
    if not c or c.inGroup then return false end
    local mins = (ns.lfg and ns.lfg.settings and ns.lfg.settings.staleMinutes) or 10
    return self:GetCandidateAge(c) >= (mins * 60)
end

function WhisperTracker:FormatShortAge(c)
    local secs = self:GetCandidateAge(c)
    if secs < 60 then return "<1m"
    elseif secs < 3600 then return tostring(math.floor(secs / 60)) .. "m"
    else return tostring(math.floor(secs / 3600)) .. "h" end
end

local function bestProximity(zone, ctx)
    if not zone or zone == "" or not ns.Zones then return nil end
    local best = nil
    local function offer(targetZone)
        if not targetZone or targetZone == "" then return end
        local prox = ns.Zones:GetProximity(zone, targetZone)
        if not prox or prox.status == "unknown" then return end
        if not best then best = prox; return end
        local function rank(p)
            if p.status == "same" then return 0 end
            if p.status == "same_continent" then return (p.hops or 99) end
            return 100
        end
        if rank(prox) < rank(best) then best = prox end
    end
    if ctx.targetSource ~= "manual" and ctx.wings and #ctx.wings > 0 then
        for _, wing in ipairs(ctx.wings) do offer(wing.name) end
    end
    if not best then offer(ctx.targetZone) end
    if not best then return nil end

    local label
    if best.status == "same" then
        label = "Here"
    elseif best.status == "same_continent" and best.hops then
        label = best.hops == 1 and "1 hop" or (best.hops .. " hops")
    elseif best.status == "different_continent" then
        label = "Other cont"
    end
    return { status = best.status, hops = best.hops, label = label }
end

local function computeLevelFit(level, ctx)
    if not level or not ctx then return nil end
    local minLv = ctx.minLevelSuggestion or ctx.minLevel
    local maxLv = ctx.maxLevelSuggestion or ctx.maxLevel
    if not minLv then return nil end
    if level < minLv - 3 then return "very_low" end
    if level < minLv then return "low" end
    if maxLv and level > maxLv then return "over" end
    return "ok"
end

-- Build plain, factual indicators for a candidate (no numeric scoring).
function WhisperTracker:BuildFacts(c, ctx)
    ctx = ctx or (ns.GroupFinder and ns.GroupFinder:GetContext() or {})
    local travel = bestProximity(c.zone, ctx)
    local levelFit = computeLevelFit(c.level, ctx)

    local langInfo = nil
    if ns.Language then
        local det = ns.Language:DetectApplicant(c.whispers, c.guild)
        if det and det.primaryLang and (det.classification == "STRONG" or det.classification == "POSSIBLE" or det.classification == "MIXED") then
            langInfo = {
                code = det.primaryLang,
                classification = det.classification,
                isNonEn = det.primaryLang ~= "EN",
                evidence = det.evidence,
            }
        end
    end

    local sameGuild = false
    if c.guild and c.guild ~= "" and ns.Read(IsInGuild) and GetGuildInfo then
        local myGuild = ns.SafeString(GetGuildInfo("player"))
        if myGuild and myGuild ~= "" and ns.NormalizeGuildKey(c.guild) == ns.NormalizeGuildKey(myGuild) then
            sameGuild = true
        end
    end

    return {
        travel = travel,
        levelFit = levelFit,
        language = langInfo,
        sameGuild = sameGuild,
    }
end

function WhisperTracker:GetCandidates()
    local list = {}
    local rank = {}
    for i = 1, #self.order do
        local c = self.candidates[self.order[i]]
        if c and not c.blocked then
            list[#list + 1] = c
            rank[c] = c.withdrawn and 2 or (self:IsStale(c) and 1 or 0)
        end
    end
    local function prefOrder(c)
        if c.isFake or not ns.Contacts then return 1 end
        local rec = ns.Contacts:Get(c.key)
        if not rec then return 1 end
        if rec.preference == "Preferred" then return 0 end
        if rec.preference == "Avoid" then return 2 end
        return 1
    end
    local function needOrder(c)
        if ns.Roster and ns.Roster:Needed(c) then return 0 end
        return 1
    end
    table.sort(list, function(a, b)
        if rank[a] ~= rank[b] then return rank[a] < rank[b] end
        local pa, pb = prefOrder(a), prefOrder(b)
        if pa ~= pb then return pa < pb end
        local na, nb = needOrder(a), needOrder(b)
        if na ~= nb then return na < nb end
        return (a.lastSeen or 0) > (b.lastSeen or 0)
    end)
    return list
end

function WhisperTracker:IsBlocked(key)
    return ns:IsPlayerBlocked(key)
end

function WhisperTracker:CanLookup(key)
    local c = self.candidates[key]
    if not ns.Enabled("lfg") or not key then return false end
    if c and c.isFake then return ns.WhoQueue.mockProfiles[key] ~= nil end
    return not (c and (c.withdrawn or c.inGroup)) and not self:IsBlocked(key) and not isUnitInCurrentGroup(key)
end

function WhisperTracker:CanAct(c)
    return c and not c.isFake and self.candidates[c.key] == c and self:CanLookup(c.key)
end

function WhisperTracker:Refresh(c)
    if c.isFake then return end
    local key, queue = c.key, ns.WhoQueue
    local e = ns.Cache:Get(key) or {}
    local guild, zone = ns.Cache:IsGuildFresh(key), ns.Cache:IsZoneFresh(key)
    c.guild, c.zone = guild and e.guild or nil, zone and e.zone or nil
    c.guildUpdatedAt, c.zoneUpdatedAt = e.guildUpdatedAt, e.zoneUpdatedAt
    c.staleGuild, c.staleZone = not guild and e.guild or nil, not zone and e.zone or nil
    c.staleZoneAt, c.guildSource, c.dataSource = e.zoneUpdatedAt, e.source, e.zoneSource or e.source
    for _, field in ipairs({ "level", "class", "classLocalized", "race", "guid" }) do
        c[field] = e[field] or c[field]
    end
    c.blocked = self:IsBlocked(key)
    if c.blocked or c.withdrawn or c.inGroup or not ns.Enabled("lfg") then
        queue:Cancel(key, "applicants")
        c.whoStatus = "inactive"
    elseif queue.pendingKey == key then
        queue:Enqueue(c.displayName, false, "applicants")
        c.whoStatus = "pending"
    elseif queue.manual[key] then
        c.whoStatus = "queued"
    elseif c.whoStatus ~= "timeout" and c.whoStatus ~= "not_found" then
        if guild and zone then
            queue:Remove(key, "applicants")
            c.whoStatus = e.zoneSource == "who" and "done" or "cached"
        else
            c.whoStatus = "queued"
            queue:Enqueue(c.displayName, false, "applicants")
        end
    end
end

function WhisperTracker:EvaluateCandidate(c, ctx)
    self:Refresh(c)
    c.role = inferRole(c.class, c.whispers)
    c.facts = self:BuildFacts(c, ctx)
end

function WhisperTracker:ReevaluateAll()
    local ctx = ns.GroupFinder and ns.GroupFinder:GetContext() or {}
    for _, c in pairs(self.candidates) do self:EvaluateCandidate(c, ctx) end
    if next(self.candidates) then ns:Emit("CANDIDATES_UPDATED") end
end

function WhisperTracker:Dismiss(key)
    if not self.candidates[key] then return end
    wipe(self.candidates[key].whispers)
    ns.WhoQueue:Cancel(key, "applicants")
    ns.WhoQueue.mockProfiles[key] = nil
    self.candidates[key] = nil
    for i = #self.order, 1, -1 do
        if self.order[i] == key then table.remove(self.order, i) end
    end
    ns:Emit("CANDIDATES_UPDATED")
end

function WhisperTracker:ClearCandidates()
    for _, c in pairs(self.candidates) do wipe(c.whispers) end
    wipe(self.candidates)
    wipe(self.order)
    if ns.WhoQueue then ns.WhoQueue:Clear("applicants") end
    ns:Emit("CANDIDATES_UPDATED")
end

function WhisperTracker:RefreshGroupMembership()
    local members = getGroupMemberKeys()
    for key in pairs(members) do
        if not self.candidates[key] then ns.WhoQueue:Cancel(key, "applicants") end
    end
    local changed = false
    for key, c in pairs(self.candidates) do
        local nowInGroup = not c.isFake and members[key] == true
        if c.inGroup ~= nowInGroup then
            c.inGroup = nowInGroup
            changed = true
        end
    end
    if changed then self:ReevaluateAll() end
end

function WhisperTracker:RecordWhisper(fullName, text, guid, isSimulated, channel, lineID)
    local safeName = ns.SafeString(fullName)
    local safeText = ns.SafeString(text)
    local safeGuid = ns.SafeString(guid)
    if not safeName or not safeText then return end

    local displayName = ns.NormalizeName(safeName)
    local key = ns.NormalizeKey(displayName)
    if not key or not ns.Enabled("lfg") then return end
    if not isSimulated and (ns.IsSecret(channel) or self:IsBlocked(key)
        or ns:IsWhisperBlocked(safeText, safeName, channel, lineID)) then
        return
    end
    local existing = self.candidates[key]
    if existing and existing.isFake and not isSimulated then
        self:Dismiss(key)
        existing = nil
    elseif existing and not existing.isFake and isSimulated then
        return
    end

    if not isSimulated then
        if isUnitInCurrentGroup(key) then return end
        if not existing and ns.lfg and ns.lfg.settings and ns.lfg.settings.filterSocialChatter then
            if isFriendOrGuildmate(safeName) and not hasLFGIntent(safeText) then return end
        end
    end

    local c = existing
    local isNew = false
    if not c then
        isNew = true
        c = {
            key = key, name = safeName, displayName = displayName, guid = safeGuid,
            role = "Unknown", whispers = {}, whoStatus = "queued",
            firstSeen = time(), lastSeen = time(),
            inGroup = false, withdrawn = false, isFake = isSimulated and true or false,
        }
        self.candidates[key] = c
        table.insert(self.order, 1, key)
    end

    c.lastSeen = time()
    if safeGuid and not c.guid then c.guid = safeGuid end
    table.insert(c.whispers, { text = safeText, timestamp = time() })

    if not isNew and self:IsWithdrawMessage(safeText) then
        c.withdrawn = true
        ns.WhoQueue:Remove(displayName, "applicants")
    elseif c.withdrawn and hasLFGIntent(safeText) then
        c.withdrawn = false
    end

    if c.guid and GetPlayerInfoByGUID then
        local locClass, engClass, locRace = GetPlayerInfoByGUID(c.guid)
        if not ns.IsSecret(engClass) and engClass then c.class = engClass end
        if not ns.IsSecret(locClass) and locClass then c.classLocalized = locClass end
        if not ns.IsSecret(locRace) and locRace then c.race = locRace end
    end

    if isSimulated then
        ns.WhoQueue:Enqueue(displayName, false, "applicants")
    elseif isNew or hasLFGIntent(safeText) then
        c.whoStatus = nil
    end

    self:EvaluateCandidate(c)
    ns:Emit("CANDIDATES_UPDATED")
    return true
end

local PRESET_FAKES = {
    { name = "Kaelen", class = "WARRIOR", race = "Human", level = 60, guild = "Iron Vanguard", zone = "Blackrock Mountain", whisper = "60 prot tank right outside, ready to go!" },
    { name = "Mateo", class = "PRIEST", race = "Dwarf", level = 58, guild = "Los Caballeros", zone = "Stormwind City", whisper = "hola amigo invita heal porfa" },
    { name = "Lukas", class = "MAGE", race = "Gnome", level = 60, guild = "Sturmwind Garde", zone = "Ironforge", whisper = "moin, 60 mage dps suche gruppe" },
    { name = "Aurelia", class = "DRUID", race = "Night Elf", level = 59, guild = "Les Gardiens", zone = "Darnassus", whisper = "salut dispo soin ou tank" },
    { name = "Bram", class = "HUNTER", race = "Dwarf", level = 60, guild = "", zone = "Searing Gorge", whisper = "hey can I come dps?" },
}
local presetCursor = 0

function WhisperTracker:InjectFakeCandidate(opts)
    opts = opts or {}
    local name = ns.SafeString(opts.name) or "TestPlayer"
    local displayName = ns.NormalizeName(name)
    local key = ns.NormalizeKey(displayName)
    if not key or not ns.Enabled("lfg") then return end
    if self.candidates[key] then
        if not self.candidates[key].isFake then return end
        self:Dismiss(key)
    elseif ns.WhoQueue.queuedSet[key] or ns.WhoQueue.pendingKey == key then
        return
    end
    local classFile = opts.class and string.upper(opts.class) or "WARRIOR"
    local resolveViaWho = opts.resolveViaWho ~= false
    if resolveViaWho then
        ns.WhoQueue:RegisterMockProfile(displayName, {
            fullName = name, class = classFile, classLocalized = classFile,
            race = opts.race or "Human", level = tonumber(opts.level) or 60,
            guild = opts.guild or "", zone = opts.zone or "Stormwind City",
            offline = opts.offline == true,
        })
    end
    self:RecordWhisper(name, opts.whisper or "inv", nil, true)
    local c = self.candidates[key]
    if c then
        c.class = c.class or classFile
        c.classLocalized = c.classLocalized or classFile
        c.race = c.race or opts.race
        if not resolveViaWho then
            local now = time()
            c.level, c.guild, c.zone = tonumber(opts.level) or 60, opts.guild or "", opts.zone or "Stormwind City"
            c.guildUpdatedAt, c.zoneUpdatedAt = now, now
            c.whoStatus, c.dataSource = "cached", "mock_cache"
            ns.WhoQueue:Remove(displayName, "applicants")
        end
        self:EvaluateCandidate(c)
        ns:Emit("CANDIDATES_UPDATED")
    end
end

function WhisperTracker:ClearFakes()
    for key, c in pairs(self.candidates) do
        if c.isFake then self:Dismiss(key) end
    end
    ns.WhoQueue:ClearMockProfiles()
end

function WhisperTracker:InjectPresetFake(customName)
    presetCursor = (presetCursor % #PRESET_FAKES) + 1
    local p = PRESET_FAKES[presetCursor]
    self:InjectFakeCandidate({
        name = customName or p.name, class = p.class, race = p.race, level = p.level,
        guild = p.guild, zone = p.zone, whisper = p.whisper, offline = p.offline, resolveViaWho = true,
    })
end

local frame = CreateFrame("Frame")
for _, ev in ipairs({ "CHAT_MSG_WHISPER", "GROUP_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA" }) do
    frame:RegisterEvent(ev)
end
local recent, ids = {}, {}
frame:SetScript("OnEvent", function(_, event, text, playerName, _, _, _, _, _, _, channel, _, lineID, guid)
    if not ns.Enabled("lfg") then return end
    if event == "CHAT_MSG_WHISPER" then
        if ns.IsSecret(text) or ns.IsSecret(channel) or not ns.NormalizeKey(playerName) then return end
        if not WhisperTracker:ShouldCapture() then return end
        if ns.ValidLineID(lineID) then
            if recent[lineID] == playerName then return end
            recent[lineID] = playerName
            table.insert(ids, lineID)
            if #ids > 64 then recent[table.remove(ids, 1)] = nil end
        end
        WhisperTracker:RecordWhisper(playerName, text, guid, false, channel, lineID)
    elseif event == "GROUP_ROSTER_UPDATE" then
        WhisperTracker:RefreshGroupMembership()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        WhisperTracker:ReevaluateAll()
    end
end)

ns:On("GROUP_LISTING_CHANGED", function() WhisperTracker:ReevaluateAll() end)
ns:On("WHO_SENT", function(key)
    local c = WhisperTracker.candidates[key]
    if c then
        c.whoStatus = "pending"
        WhisperTracker:EvaluateCandidate(c)
        ns:Emit("CANDIDATES_UPDATED")
    end
end)
ns:On("OBSERVED", function(key)
    local c = WhisperTracker.candidates[key]
    if not c and (ns.WhoQueue.queuedSet[key] or ns.WhoQueue.pendingKey == key)
        and not WhisperTracker:CanLookup(key) then
        ns.WhoQueue:Cancel(key, "applicants")
    end
    if not c or c.isFake then return end
    WhisperTracker:EvaluateCandidate(c)
    ns:Emit("CANDIDATES_UPDATED")
end)
ns:On("WHO_FINISHED", function(key)
    local c = WhisperTracker.candidates[key]
    if c and not c.isFake then
        WhisperTracker:EvaluateCandidate(c)
        ns:Emit("CANDIDATES_UPDATED")
    end
end)
ns:On("WHO_RESULT", function(key, payload)
    local c = WhisperTracker.candidates[key]
    if not c or not c.isFake or payload.source ~= "mock_who" then return end
    c.guild, c.zone = payload.guild, payload.zone
    c.level, c.class, c.race = payload.level, payload.class, payload.race
    c.guildUpdatedAt, c.zoneUpdatedAt = time(), time()
    c.whoStatus, c.dataSource = "done", "mock_who"
    WhisperTracker:EvaluateCandidate(c)
    ns:Emit("CANDIDATES_UPDATED")
end)
ns:On("WHO_NOT_FOUND", function(key, _, reason)
    local c = WhisperTracker.candidates[key]
    if not c then return end
    c.whoStatus = reason == "timeout" and "timeout" or "not_found"
    WhisperTracker:EvaluateCandidate(c)
    ns:Emit("CANDIDATES_UPDATED")
end)
ns:On("ZONE_MAPPING_CHANGED", function() WhisperTracker:ReevaluateAll() end)

local function checkEligibility()
    local q = ns.WhoQueue
    if q.pendingKey and not WhisperTracker:CanLookup(q.pendingKey) then q:Cancel(q.pendingKey, "applicants") end
    for n = #q.queue, 1, -1 do
        local key = q.queue[n]
        if not WhisperTracker:CanLookup(key) then q:Remove(key, "applicants") end
    end
    WhisperTracker:ReevaluateAll()
end
ns:On("IGNORE_DB_CHANGED", checkEligibility)
ns:On("SETTINGS_CHANGED", checkEligibility)
ns:On("ADDON_READY", function()
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(2, function()
            for _, c in pairs(WhisperTracker.candidates) do
                if not c.isFake and (c.blocked ~= WhisperTracker:IsBlocked(c.key)
                    or (c.guild ~= nil) ~= ns.Cache:IsGuildFresh(c.key)
                    or (c.zone ~= nil) ~= ns.Cache:IsZoneFresh(c.key)) then
                    WhisperTracker:ReevaluateAll()
                    break
                end
            end
        end)
    end
end)
