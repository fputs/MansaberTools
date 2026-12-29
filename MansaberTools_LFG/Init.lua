local addonName = ...
local ns = MansaberTools
local DB = ns.Database

-- === Debug Logging ===

function ns.LFGIsDebugMode()
    return ns.lfg and ns.lfg.settings and ns.lfg.settings.debugMode == true
end

function ns.LFGDebug(msg)
    if ns.LFGIsDebugMode() and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff9800[Mansaber Tools: LFG]|r " .. tostring(msg))
    end
end

function ns.LFGSetDebugMode(enabled)
    if not ns.lfg then return end
    ns.lfg.settings.debugMode = enabled and true or false
    ns.Print("LFG debug mode: " .. (ns.lfg.settings.debugMode and "|cff66bb6aON|r" or "|cff9e9e9eOFF|r"))
    if not ns.lfg.settings.debugMode then
        ns.WhisperTracker:ClearFakes()
        ns.GroupFinder:SetFakeListing(false)
    end
    ns:Emit("SETTINGS_CHANGED")
end

-- === Schema, Defaults, Validation & Legacy Screener Migration ===

local lfgDefaults = {
    settings = {
        autoOpenOnList = true,
        captureAlways = false,
        filterSocialChatter = true,
        staleMinutes = 10,
        tanking = true,
        gamepadNav = true,
        debugMode = false,
    },
    learnedZones = {},
}

local lfgUIDefaults = {
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = 0,
}

local function importLegacyScreener(db, src)
    assert(type(src) == "table")
    local version = src.dbVersion == nil and 1 or src.dbVersion
    assert(version == 1 or version == 2)
    if db.imports.screener and db.imports.screener.complete then return false end
    for _, field in ipairs({ "cache", "playerNotes", "settings", "ui", "scoring", "guildMemory", "learnedZones" }) do
        assert(src[field] == nil or type(src[field]) == "table")
    end
    db.lfg = db.lfg or {}
    local dst = db.lfg
    DB.Normalized(db, "playerNotes", src.playerNotes or {}, ns.NormalizeKey, db.playerNotes)
    dst.learnedZones = dst.learnedZones or {}
    for alias, zone in pairs(src.learnedZones or {}) do
        local prior = dst.learnedZones[alias]
        if prior ~= nil and prior ~= zone then zone = false end
        dst.learnedZones[alias] = zone
    end
    DB.MergeObservations(db, src.cache or {})
    dst.settings = dst.settings or {}
    if type(src.settings) == "table" then
        for _, k in ipairs({ "autoOpenOnList", "captureAlways", "filterSocialChatter", "staleMinutes", "debugMode" }) do
            if src.settings[k] ~= nil and (dst.settings[k] == nil or dst.settings[k] == lfgDefaults.settings[k]) then
                dst.settings[k] = src.settings[k]
            end
        end
        db.coreSettings = db.coreSettings or {}
        if type(src.settings.zoneCacheTTL) == "number" and not db.coreSettings.zoneTTL then
            db.coreSettings.zoneTTL = src.settings.zoneCacheTTL
        end
        if type(src.settings.guildCacheTTL) == "number" and not db.coreSettings.guildTTL then
            db.coreSettings.guildTTL = src.settings.guildCacheTTL
        end
    end
    db.ui.lfg = db.ui.lfg or {}
    if type(src.ui) == "table" then
        DB.Merge(db.ui.lfg, {
            point = src.ui.point, relativePoint = src.ui.relativePoint,
            x = src.ui.x, y = src.ui.y,
        }, lfgUIDefaults)
    end
    db.imports.screener = { version = version, complete = true }
    return true
end

local function validateLFG(db)
    db.lfg = db.lfg or {}
    db.contacts = db.contacts or {}
    db.ui.lfg = db.ui.lfg or {}

    -- Seamlessly migrate prior suite v5 screener / formation fields once if db.lfg is new.
    if not db.lfg.settings and type(db.screener) == "table" and type(db.screener.settings) == "table" then
        db.lfg.settings = {}
        for _, k in ipairs({ "autoOpenOnList", "captureAlways", "filterSocialChatter", "staleMinutes", "debugMode" }) do
            if db.screener.settings[k] ~= nil then db.lfg.settings[k] = db.screener.settings[k] end
        end
        db.coreSettings = db.coreSettings or {}
        if type(db.screener.settings.zoneCacheTTL) == "number" and not db.coreSettings.zoneTTL then
            db.coreSettings.zoneTTL = db.screener.settings.zoneCacheTTL
        end
        if type(db.screener.settings.guildCacheTTL) == "number" and not db.coreSettings.guildTTL then
            db.coreSettings.guildTTL = db.screener.settings.guildCacheTTL
        end
    end
    if not db.lfg.learnedZones and type(db.screener) == "table" and type(db.screener.learnedZones) == "table" then
        db.lfg.learnedZones = db.screener.learnedZones
    end
    if db.lfg.settings and db.lfg.settings.tanking == nil and type(db.formation) == "table" and type(db.formation.tanking) == "boolean" then
        db.lfg.settings.tanking = db.formation.tanking
    end
    if db.ui.lfg.point == nil and type(db.ui.applicants) == "table" and db.ui.applicants.point then
        db.ui.lfg.point = db.ui.applicants.point
        db.ui.lfg.relativePoint = db.ui.applicants.relativePoint
        db.ui.lfg.x = db.ui.applicants.x
        db.ui.lfg.y = db.ui.applicants.y
    end

    DB.ApplyDefaults(db.lfg, lfgDefaults)
    DB.ApplyDefaults(db.ui.lfg, lfgUIDefaults)
    DB.ValidatePosition(db.ui.lfg)

    for key, zone in pairs(db.lfg.learnedZones) do
        assert(type(key) == "string" and (zone == false or type(zone) == "string"))
    end
    for key, record in pairs(db.contacts) do
        assert(ns.Contacts:ValidRecord(key, record))
    end
end

-- === Declarative Shared Settings Schema (ALL LFG settings live here) ===

local LFG_SETTINGS = {
    {
        key = "general",
        name = "Applicants & Roster",
        desc = "Configure whisper capture, auto-opening, stale threshold and your default role.",
        options = {
            {
                type = "button",
                name = "LFG Window",
                desc = "Open the unified LFG window (Applicants & Contacts).",
                label = "Open LFG",
                keywords = "lfg applicants contacts listings open window",
                onClick = function() ns.LFGUI:Show() end,
            },
            { type = "header", name = "Whisper Capture" },
            {
                type = "toggle",
                key = "lfg.autoOpenOnList",
                name = "Auto-open LFG when listing a group",
                desc = "Automatically open the LFG window when your Group Finder listing becomes active.",
                keywords = "auto open listing lfg",
                get = function() return ns.lfg and ns.lfg.settings.autoOpenOnList == true end,
                set = function(val)
                    if not ns.lfg then return end
                    ns.lfg.settings.autoOpenOnList = val
                    ns:Emit("SETTINGS_CHANGED")
                end,
            },
            {
                type = "toggle",
                key = "lfg.captureAlways",
                name = "Capture whispers outside Group Finder listings",
                desc = "Keep capturing applicant whispers even when you have no active Group Finder listing.",
                keywords = "always capture whisper lfg",
                get = function() return ns.lfg and ns.lfg.settings.captureAlways == true end,
                set = function(val)
                    if not ns.lfg then return end
                    ns.lfg.settings.captureAlways = val
                    ns:Emit("SETTINGS_CHANGED")
                end,
            },
            {
                type = "toggle",
                key = "lfg.filterSocialChatter",
                name = "Skip non-LFG social chatter from friends and guildmates",
                desc = "Ignore casual whispers from friends or guildmates unless they include LFG or role keywords.",
                keywords = "social chatter friends guild filter",
                get = function() return ns.lfg and ns.lfg.settings.filterSocialChatter == true end,
                set = function(val)
                    if not ns.lfg then return end
                    ns.lfg.settings.filterSocialChatter = val
                    ns:Emit("SETTINGS_CHANGED")
                end,
            },
            {
                type = "number",
                key = "lfg.staleMinutes",
                name = "Stale applicant threshold (minutes)",
                desc = "Dim and sort applicants down after this many minutes without a new whisper (default 10).",
                keywords = "stale minutes dim timeout",
                min = 1, max = 120,
                get = function() return (ns.lfg and ns.lfg.settings.staleMinutes) or 10 end,
                set = function(val)
                    if not ns.lfg then return end
                    ns.lfg.settings.staleMinutes = math.floor(val)
                    ns:Emit("SETTINGS_CHANGED")
                end,
            },
            { type = "header", name = "Party & Debug" },
            {
                type = "toggle",
                key = "lfg.tanking",
                name = "Default to 'I'm tanking'",
                desc = "Count yourself as the party's Tank when computing open dungeon spots.",
                keywords = "tanking role tank party seats",
                get = function() return ns.lfg and ns.lfg.settings.tanking ~= false end,
                set = function(val)
                    if not ns.lfg then return end
                    ns.lfg.settings.tanking = val
                    ns.Roster:Refresh()
                    ns:Emit("SETTINGS_CHANGED")
                end,
            },
            {
                type = "toggle",
                key = "lfg.gamepadNav",
                name = "Gamepad D-Pad & face button navigation",
                desc = "Use D-Pad, LB/RB (Tabs), A (Details), X (Who), Y (Actions) and B (Back) directly while LFG is open without Steam overlays.",
                keywords = "gamepad controller dpad steam deck face buttons native",
                get = function() return not (ns.lfg and ns.lfg.settings and ns.lfg.settings.gamepadNav == false) end,
                set = function(val)
                    if not ns.lfg then return end
                    ns.lfg.settings.gamepadNav = val
                    ns:Emit("SETTINGS_CHANGED")
                end,
            },
            {
                type = "text",
                name = "Saved contacts & search scope",
                get = function()
                    local total, pinned = 0, 0
                    for _, r in pairs(ns.db and ns.db.contacts or {}) do
                        total = total + 1
                        if r.pinned then pinned = pinned + 1 end
                    end
                    return string.format("%d contacts (%d pinned)  ·  %s", total, pinned, ns.Listings:Scope())
                end,
            },
            {
                type = "toggle",
                key = "lfg.debugMode",
                name = "LFG debug mode (enables /mansaber fake & preset)",
                desc = "Allow test slash commands (/mansaber preset, fake, fakelisting) and diagnostic logs.",
                keywords = "debug fake preset simulation mock",
                get = function() return ns.LFGIsDebugMode() end,
                set = function(val) ns.LFGSetDebugMode(val) end,
            },
        },
    },
}

-- === Slash Commands ===

local function lfgCmd(cmd, rest, option)
    if not ns.Enabled("lfg") then
        return ns.Print("Enable LFG in /mansaber settings.")
    end
    if cmd == "lfg" or cmd == "applicants" then
        if option == "hide" then return ns.LFGUI:Hide() end
        if option == "contacts" then return ns.LFGUI:Show("contacts") end
        return ns.LFGUI:Show("applicants")
    elseif cmd == "contacts" then
        if option == "hide" then return ns.LFGUI:Hide() end
        if option:match("^add%s+") then return ns.Contacts:Pin(rest:sub(4)) end
        return ns.LFGUI:Show("contacts")
    elseif cmd == "listings" then
        ns.Print("Search in Group Finder, then filter Contacts. " .. ns.Listings:Scope())
        return ns.LFGUI:Show("contacts")
    elseif cmd == "always" then
        ns.lfg.settings.captureAlways = not ns.lfg.settings.captureAlways
        ns.Print("LFG capture: " .. (ns.lfg.settings.captureAlways and "|cff66bb6aAlways|r" or "|cffffca28Listed Only|r"))
        ns:Emit("SETTINGS_CHANGED")
    elseif cmd == "clear" then
        ns.WhisperTracker:ClearCandidates()
        ns.Print("Cleared applicant list.")
    elseif cmd == "who" then
        if rest == "" then return ns.Print("Usage: /mansaber who <PlayerName>") end
        if not ns.WhoQueue:Enqueue(rest, true, "applicants") then
            return ns.Print("Player unavailable or lookup pending.")
        end
        ns.Print("Queued /who for " .. rest .. ". Click 'Who Next' in LFG to execute.")
        ns.LFGUI:Show("applicants")
    elseif cmd == "target" then
        if rest == "" then
            return ns.Print("Current target: " .. ns.GroupFinder:GetTargetButtonText() .. ". Use /mansaber target <zone|auto>.")
        end
        local mapped = ns.GroupFinder:SetManualTargetZone(rest)
        if option == "auto" then
            ns.Print("Proximity target set to Auto.")
        elseif mapped then
            ns.Print("Proximity target set to: " .. rest)
        else
            ns.Print("Proximity target set to '" .. rest .. "' (unmapped in Zones.lua).")
        end
    elseif cmd == "preset" then
        if not ns.LFGIsDebugMode() then ns.LFGSetDebugMode(true) end
        ns.WhisperTracker:InjectPresetFake(rest ~= "" and rest or nil)
        ns.LFGUI:Show("applicants")
    elseif cmd == "fake" then
        if not ns.LFGIsDebugMode() then ns.LFGSetDebugMode(true) end
        local parts = { strsplit("|", rest) }
        local function trimPart(idx)
            local v = parts[idx]
            if not v then return nil end
            v = strtrim(v)
            return v ~= "" and v or nil
        end
        local name = trimPart(1)
        if not name then
            return ns.Print("Usage: /mansaber fake Name | Class | Level | Guild | Zone | Whisper")
        end
        ns.WhisperTracker:InjectFakeCandidate({
            name = name,
            class = trimPart(2) and string.upper(trimPart(2)) or "WARRIOR",
            level = tonumber(trimPart(3)) or 60,
            guild = trimPart(4) or "",
            zone = trimPart(5) or "Stormwind City",
            whisper = trimPart(6) or "inv please",
            resolveViaWho = true,
        })
        ns.LFGUI:Show("applicants")
    elseif cmd == "fakelisting" then
        if not ns.LFGIsDebugMode() then ns.LFGSetDebugMode(true) end
        ns.GroupFinder:SetFakeListing(not ns.GroupFinder.fakeListed, rest ~= "" and rest or nil)
        ns.LFGUI:Show("applicants")
    end
end

for _, cmd in ipairs({ "lfg", "applicants", "contacts", "listings", "always", "clear", "who", "target", "preset", "fake", "fakelisting" }) do
    ns:RegisterCommand(cmd, lfgCmd)
end

ns:RegisterDebugHandler("lfg", function(on)
    if not ns.Enabled("lfg") then return ns.Print("Enable LFG in /mansaber settings.") end
    ns.LFGSetDebugMode(on)
end)

ns:RegisterHelpLine("lfg", 20, "LFG: lfg [hide, on/off], contacts [add First Last], listings, who, clear, always, target")

-- === WhoQueue Owners, Core Hooks, Tooltips, Menus, Controller & Diagnostics ===

ns.WhoQueue:RegisterOwner("applicants", {
    eligible = function(key) return ns.WhisperTracker:CanLookup(key) end,
    isMock = function(key)
        local c = ns.WhisperTracker.candidates[key]
        return c ~= nil and c.isFake == true
    end,
    getCandidate = function(key) return ns.WhisperTracker.candidates[key] end,
})

ns.WhoQueue:RegisterOwner("contacts", {
    eligible = function(key) return ns.Contacts:CanAct(key) and true or false end,
    ownsRecord = function(r) return ns.Contacts:Get(r.name) == r end,
})

ns:RegisterInviteHandler("lfg", 20, function(person)
    if ns.Enabled("lfg") then
        return true, ns.Roster:Invite(person)
    end
    return false
end)

ns:RegisterTooltipProvider("lfg", 10, function(tooltip, _, fullName)
    local contact = ns.Contacts:Describe(fullName)
    if contact then
        tooltip:AddLine("Mansaber Tools · " .. contact, 0.45, 0.9, 1, true)
    end
end)

ns:RegisterUnitMenuProvider("lfg", 10, function(actions, contextData, fullName)
    if not ns.Enabled("lfg") then return end
    local unit = contextData and contextData.unit
    local canPin = not ns.IsSecret(unit) and unit
        and ns.Read(UnitIsPlayer, unit) and ns.GetUnitFullName(unit) == fullName
    if canPin then
        actions[#actions + 1] = {
            label = "Pin private contact",
            fn = function()
                if ns.Read(UnitIsPlayer, unit) and ns.GetUnitFullName(unit) == fullName then
                    ns.Contacts:Pin(fullName)
                end
            end,
        }
    end
end)

ns:On("GROUP_LISTING_CHANGED", function(listed, wasListed)
    if listed and not wasListed and ns.Enabled("lfg") and ns.lfg and ns.lfg.settings.autoOpenOnList then
        ns.LFGUI:Show("applicants", true)
    end
end)

ns.Controller:RegisterRouteProvider("lfg", 20, function(ctrl)
    local btnName = ns.LFGUI:GetGamepadWhoButtonName()
    if btnName then
        ctrl:RoutePadKey("PAD3", btnName, "LeftButton")
    end
end)

ns.Controller:RegisterGamePadHandler("lfg", 20, function(button)
    return ns.LFGUI:HandleGamePad(button)
end)

ns.Controller:RegisterPressHandler("lfg", 30, function(action)
    if ns.LFGUI:IsOpen() then
        ns.LFGUI:Navigate(action)
        return true
    end
end)

ns.Controller:RegisterCloseHook("lfg", function()
    if ns.LFGUI:IsOpen() then
        ns.LFGUI:Hide()
        return ns.LFGUI.frame
    end
end)

ns:RegisterCompartmentLine("lfg", 20, function()
    local status = ns.GroupFinder:GetStatusText()
    local count = #ns.WhisperTracker:GetCandidates()
    local queued = ns.WhoQueue:GetCount()
    return string.format("LFG: %s | Applicants: %d | /who: %d", status, count, queued), 0.75, 0.85, 1
end)

ns:RegisterStatsProvider("lfg", 20, function()
    local learned, contactsCount = 0, 0
    for _ in pairs(ns.lfg and ns.lfg.learnedZones or {}) do learned = learned + 1 end
    for _ in pairs(ns.db and ns.db.contacts or {}) do contactsCount = contactsCount + 1 end
    ns.Print(string.format("LFG contacts: %d | Learned zones: %d | /who queue: %d",
        contactsCount, learned, ns.WhoQueue:GetCount()))
end)

ns.GroupFinder:RegisterDiagHook("listings", function(diag)
    diag.search = ns.Listings:Diagnostics()
end)

ns:RegisterDiagProvider("lfg", 20, function()
    ns.Print("=== LFG Diagnostics ===")
    ns.Print("DebugMode: " .. tostring(ns.LFGIsDebugMode()) .. " | CaptureAlways: " .. tostring(ns.lfg and ns.lfg.settings.captureAlways))
    ns.GroupFinder:PrintDebug()
    ns.Print("WhoQueue size: " .. tostring(ns.WhoQueue:GetCount()) .. ", cooldown: " .. string.format("%.1fs", ns.WhoQueue:GetCooldownRemaining()))
end)

ns:RegisterModule("lfg", {
    addonName = addonName,
    name = "LFG",
    order = 20,
    legacyKind = "screener",
    importLegacy = importLegacyScreener,
    validate = validateLFG,
    onDBReady = function(db)
        ns.lfg = db.lfg
    end,
    onDisable = function()
        ns.WhisperTracker:ClearCandidates()
        ns.GroupFinder:SetFakeListing(false)
        wipe(ns.Contacts.checks)
        ns.Listings.search = nil
        wipe(ns.Listings.ads)
        ns.Roster:Reset()
        ns.LFGUI:Hide()
    end,
    open = function() ns.LFGUI:Show() end,
    isOpen = function() return ns.LFGUI:IsOpen() end,
    close = function()
        ns.WhisperTracker:ClearCandidates()
        ns.LFGUI:Hide()
    end,
    settings = LFG_SETTINGS,
})
