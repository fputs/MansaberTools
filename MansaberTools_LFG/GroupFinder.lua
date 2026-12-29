local ns = MansaberTools

local GroupFinder = {
    isListed = false,
    activeEntry = nil,
    activityName = nil,
    targetZone = nil,
    manualTargetZone = nil,
    minLevelSuggestion = nil,
    maxLevelSuggestion = nil,
    fakeListed = false,
    fakeActivityName = "Blackrock Depths",
    fakeMinLevel = 52,
    fakeMaxLevel = 60,
    registeredEvents = {},
    recentEvents = {},
    _diagHooks = {},
}
ns.GroupFinder = GroupFinder

local function isDebug()
    return ns.LFGIsDebugMode and ns.LFGIsDebugMode() or false
end

local function debugLog(msg)
    if ns.LFGDebug then ns.LFGDebug(msg) end
end

function GroupFinder:RegisterDiagHook(id, fn)
    self._diagHooks[id] = fn
end

local function SafeSerialize(val, depth)
    depth = depth or 0
    if ns.IsSecret(val) then
        return "<SECRET>"
    end
    if val == nil then return "nil" end
    local t = type(val)
    if t == "string" or t == "number" or t == "boolean" then
        return val
    end
    if t == "table" then
        if depth >= 3 then
            return "<table:max_depth>"
        end
        local out = {}
        for k, v in pairs(val) do
            local ks = ns.IsSecret(k) and "<SECRET_KEY>" or tostring(k)
            out[ks] = SafeSerialize(v, depth + 1)
        end
        return out
    end
    return "<" .. t .. ">"
end

function GroupFinder:IsListed()
    if self.fakeListed and isDebug() then
        return true
    end
    return self.isListed
end

function GroupFinder:SetFakeListing(enabled, activityName)
    local wasListed = self:IsListed()
    self.fakeListed = enabled and true or false
    if activityName and activityName ~= "" then
        self.fakeActivityName = activityName
    end
    debugLog("Fake listing: " .. (self.fakeListed and ("ON (" .. self.fakeActivityName .. ")") or "OFF"))
    ns:Emit("GROUP_LISTING_CHANGED", self:IsListed(), wasListed)
end

function GroupFinder:SetManualTargetZone(zoneName)
    local clean = ns.SafeString(zoneName)
    if clean then
        clean = strtrim(clean)
    end
    if not clean or clean == "" or string.lower(clean) == "auto" then
        self.manualTargetZone = nil
        debugLog("Proximity target reset to Auto")
        ns:Emit("GROUP_LISTING_CHANGED", self:IsListed(), self:IsListed())
        return true, nil
    end

    local resolved, cont = nil, nil
    if ns.Zones then
        resolved, cont = ns.Zones:ResolveZone(clean)
    end
    self.manualTargetZone = clean
    debugLog("Manual proximity target set: " .. clean .. " (mapped=" .. tostring(cont ~= nil) .. ")")
    ns:Emit("GROUP_LISTING_CHANGED", self:IsListed(), self:IsListed())
    return cont ~= nil, resolved
end

function GroupFinder:GetContext()
    local isFake = self.fakeListed and isDebug()
    local listed = self:IsListed()
    local actName = isFake and self.fakeActivityName or self.activityName
    local wings = not isFake and self.wings or nil
    local playerZone = GetRealZoneText and ns.SafeString(GetRealZoneText())

    -- Priority: 1. Manual target override -> 2. Active listed dungeon -> 3. Player's current zone
    local targetZone = nil
    local targetLabel = nil
    local targetSource = "player"

    if self.manualTargetZone and self.manualTargetZone ~= "" then
        targetZone = self.manualTargetZone
        targetLabel = self.manualTargetZone
        targetSource = "manual"
    elseif listed and actName and ns.Zones then
        local options = wings and #wings > 0 and wings or { { name = actName } }
        for _, wing in ipairs(options) do
            local _, cont = ns.Zones:ResolveZone(wing.name)
            if cont then
                targetZone, targetLabel, targetSource = wing.name, actName, "listing"
                break
            end
        end
    end

    if not targetZone then
        targetZone = playerZone
        targetLabel = playerZone
        targetSource = "player"
    end

    return {
        isListed = listed,
        isFakeListing = isFake,
        activityName = actName,
        wings = wings,
        targetZone = targetZone,
        targetLabel = targetLabel,
        targetSource = targetSource,
        minLevelSuggestion = isFake and self.fakeMinLevel or self.minLevelSuggestion,
        maxLevelSuggestion = isFake and self.fakeMaxLevel or self.maxLevelSuggestion,
        activeEntry = self.activeEntry,
        playerZone = playerZone,
        playerGuild = GetGuildInfo and ns.SafeString(GetGuildInfo("player")) or nil,
    }
end

function GroupFinder:GetTargetButtonText()
    local ctx = self:GetContext()
    if ctx.targetSource == "manual" then
        return "Target: " .. tostring(ctx.targetLabel)
    elseif ctx.targetSource == "listing" then
        return "Target: LFG (" .. tostring(ctx.targetLabel) .. ")"
    end
    return "Target: Auto (My Zone)"
end

function GroupFinder:GetStatusText()
    if self.fakeListed and isDebug() then
        return "Listed [FAKE]: " .. self.fakeActivityName
    end
    if not self.isListed then
        return "Not Listed"
    end
    if self.activityName and self.activityName ~= "" then
        return "Listed: " .. self.activityName
    end
    return "Listed in Group Finder"
end

-- Read optional Forever APIs without retaining restricted fields.
function GroupFinder:Read(method, ...)
    local fn = C_LFGList and C_LFGList[method]
    if type(fn) ~= "function" then return nil end
    local ok, value, extra = pcall(fn, ...)
    if not ok or ns.IsSecret(value) then return nil end
    if not ns.IsSecret(extra) then return value, extra end
    return value
end

local function positive(n)
    if not ns.IsSecret(n) and type(n) == "number" and n > 0 then return n end
end

function GroupFinder:Activities(entry)
    local list, seen, missing = {}, {}, false
    local function add(id)
        if not positive(id) then missing = true; return end
        if seen[id] then return end
        seen[id] = true
        local info = self:Read("GetActivityInfoTable", id)
        if type(info) ~= "table" then missing = true; return end
        local name = ns.SafeString(info.fullName) or ns.SafeString(info.shortName)
        if not name or strtrim(name) == "" then missing = true; return end
        list[#list + 1] = {
            id = id, name = name, short = ns.SafeString(info.shortName),
            min = positive(info.minLevelSuggestion), max = positive(info.maxLevelSuggestion),
        }
    end
    if ns.IsSecret(entry.activityIDs) then
        missing = true
    elseif type(entry.activityIDs) == "table" then
        for _, id in ipairs(entry.activityIDs) do add(id) end
    end
    if positive(entry.activityID) then add(entry.activityID) end
    return list, missing or #list == 0
end

function GroupFinder:Refresh()
    if not ns.db then return end
    local wasListed = self.isListed
    local listed = self:Read("HasActiveEntryInfo") == true
    local entry = listed and self:Read("GetActiveEntryInfo") or nil
    if type(entry) ~= "table" then entry = nil end
    local wings = entry and self:Activities(entry) or {}
    local names, signature = {}, {}
    for i, wing in ipairs(wings) do
        names[i] = wing.name
        signature[i] = table.concat({ wing.id, wing.min or 0, wing.max or 0 }, "/")
    end
    local actName = wings[1] and table.concat(names, ", ") or (entry and ns.SafeString(entry.name))
    local minLv, maxLv = wings[1] and wings[1].min, wings[1] and wings[1].max
    local fingerprint = table.concat(signature, ",")
    local changed = listed ~= wasListed or actName ~= self.activityName or fingerprint ~= self.fingerprint

    self.wings, self.fingerprint = wings, fingerprint
    self.isListed = listed
    self.activeEntry = entry
    self.activityName = actName
    self.minLevelSuggestion = minLv
    self.maxLevelSuggestion = maxLv

    if not changed then
        return
    end

    ns:Emit("GROUP_LISTING_CHANGED", listed, wasListed, actName, minLv, maxLv)
end

function GroupFinder:PrintDebug()
    if not GetBuildInfo then return ns.Print("Build information unavailable.") end
    local buildVersion, buildNum, buildDate, tocVersion = GetBuildInfo()
    local diag = {
        capturedAt = date("%Y-%m-%d %H:%M:%S"),
        build = { version = buildVersion, number = buildNum, date = buildDate, interface = tocVersion },
        playerZone = GetRealZoneText and ns.SafeString(GetRealZoneText()),
        lfgNamespaces = {},
        cLfgListMethods = {},
        cFriendListMethods = {},
        registeredEvents = SafeSerialize(self.registeredEvents),
        recentEvents = SafeSerialize(self.recentEvents),
        hasActiveEntry = false,
        activeEntry = nil,
        activities = {},
        applicants = nil,
    }

    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "table" and (k:find("^C_LFG") or k:find("^C_Group") or k:find("^C_Browse")) then
            local methods = {}
            for mk, mv in pairs(v) do
                if type(mv) == "function" then
                    table.insert(methods, tostring(mk))
                end
            end
            table.sort(methods)
            diag.lfgNamespaces[k] = methods
        end
    end

    if C_LFGList then
        for mk, mv in pairs(C_LFGList) do
            if type(mv) == "function" then
                table.insert(diag.cLfgListMethods, tostring(mk))
            end
        end
        table.sort(diag.cLfgListMethods)

        local okHas, hasActive = pcall(function()
            return C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo()
        end)
        diag.hasActiveEntry = okHas and not ns.IsSecret(hasActive) and (hasActive == true) or false
        ns.Print("C_LFGList exists: true | HasActiveEntryInfo: " .. tostring(diag.hasActiveEntry) .. " | methods: " .. tostring(#diag.cLfgListMethods))

        if diag.hasActiveEntry and C_LFGList.GetActiveEntryInfo then
            local okEntry, entry = pcall(C_LFGList.GetActiveEntryInfo)
            if okEntry and not ns.IsSecret(entry) and type(entry) == "table" then
                diag.activeEntry = SafeSerialize(entry)
                for k, v in pairs(diag.activeEntry) do
                    if type(v) == "table" then
                        local items = {}
                        for sk, sv in pairs(v) do
                            table.insert(items, tostring(sk) .. "=" .. tostring(sv))
                        end
                        ns.Print("  entry." .. tostring(k) .. " = {" .. table.concat(items, ", ") .. "}")
                    else
                        ns.Print("  entry." .. tostring(k) .. " = " .. tostring(v))
                    end
                end

                local ids = {}
                if not ns.IsSecret(entry.activityID) and entry.activityID then
                    table.insert(ids, entry.activityID)
                end
                if not ns.IsSecret(entry.activityIDs) and type(entry.activityIDs) == "table" then
                    for _, id in ipairs(entry.activityIDs) do
                        if not ns.IsSecret(id) then
                            table.insert(ids, id)
                        end
                    end
                end
                for _, id in ipairs(ids) do
                    if C_LFGList.GetActivityInfoTable then
                        local okAct, actInfo = pcall(C_LFGList.GetActivityInfoTable, id)
                        if okAct and not ns.IsSecret(actInfo) and actInfo then
                            diag.activities[tostring(id)] = SafeSerialize(actInfo)
                            ns.Print("  activity[" .. tostring(id) .. "]: fullName=" .. tostring(ns.SafeString(actInfo.fullName)) .. ", minLv=" .. tostring(ns.SafeString(actInfo.minLevel)) .. ", maxLv=" .. tostring(ns.SafeString(actInfo.maxLevel)))
                        end
                    end
                end
            end
        end

        if C_LFGList.GetApplicants then
            local okApp, apps = pcall(C_LFGList.GetApplicants)
            if okApp and not ns.IsSecret(apps) and type(apps) == "table" then
                diag.applicants = SafeSerialize(apps)
                ns.Print("  GetApplicants count: " .. tostring(#apps))
            end
        end
    else
        ns.Print("C_LFGList exists: false")
    end

    if C_FriendList then
        for mk, mv in pairs(C_FriendList) do
            if type(mv) == "function" then
                table.insert(diag.cFriendListMethods, tostring(mk))
            end
        end
        table.sort(diag.cFriendListMethods)
    end

    for _, fn in pairs(self._diagHooks) do
        fn(diag)
    end
    if ns.db then
        ns.session.lastDiag = diag
        ns.Print("API snapshot captured for this session.")
    end
end

local PROBE_EVENTS = {
    "LFG_LIST_ACTIVE_ENTRY_UPDATE",
    "LFG_LIST_APPLICANT_LIST_UPDATED",
    "LFG_LIST_APPLICANT_UPDATED",
    "LFG_LIST_ENTRY_CREATION_FAILED",
    "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS",
    "LFG_LIST_ENTRY_EXPIRED_TIMEOUT",
    "LFG_LIST_SEARCH_RESULTS_RECEIVED",
    "LFG_LIST_SEARCH_RESULT_UPDATED",
    "LFG_LIST_SEARCH_FAILED",
    "LFG_UPDATE",
    "PLAYER_ENTERING_WORLD",
}

local frame = CreateFrame("Frame")
for i = 1, #PROBE_EVENTS do
    local ev = PROBE_EVENTS[i]
    local ok = pcall(frame.RegisterEvent, frame, ev)
    GroupFinder.registeredEvents[ev] = ok
end

frame:SetScript("OnEvent", function(_, event, id)
    if ns.conflict or not ns.db then return end
    if event:find("^LFG_LIST_SEARCH_") then
        ns:Emit("LFG_SEARCH_EVENT", event, id)
    end
    if event ~= "PLAYER_ENTERING_WORLD" then
        table.insert(GroupFinder.recentEvents, date("%H:%M:%S") .. " " .. tostring(event))
        if #GroupFinder.recentEvents > 20 then
            table.remove(GroupFinder.recentEvents, 1)
        end
        debugLog("Event fired: " .. tostring(event))
    end
    if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "LFG_UPDATE" then
        GroupFinder:Refresh()
    end
end)

ns:On("ADDON_READY", function()
    GroupFinder:Refresh()
end)
