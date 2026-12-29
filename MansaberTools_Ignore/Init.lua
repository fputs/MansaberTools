local addonName = ...
local ns = MansaberTools
local DB = ns.Database

-- === Debug Logging ===

function ns.IsDebugMode()
    return ns.ignore and ns.ignore.settings and ns.ignore.settings.debugMode == true
end

function ns.Debug(msg)
    if ns.IsDebugMode() and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff9800[Mansaber Tools: Ignore]|r " .. tostring(msg))
    end
end

function ns.SetDebugMode(enabled)
    if not ns.ignore then return end
    ns.ignore.settings.debugMode = enabled and true or false
    ns.Print("Debug mode: " .. (ns.ignore.settings.debugMode and "|cff66bb6aON|r" or "|cff9e9e9eOFF|r"))
    ns:Emit("SETTINGS_CHANGED")
end

-- === Schema, Defaults, Migration & Legacy Import ===

local ignoreDefaults = {
    players = {},
    guilds = {},
    guildWhitelist = {},
    recruitRules = {},
    auditLog = {},
    reviewQueue = {},
    nextAuditId = 1,
    settings = {
        syncNativeIgnores = true,
        filterChannels = true,
        filterSay = true,
        filterYell = true,
        filterWhisper = true,
        filterEmote = true,
        enableSpamFilters = true,
        bypassFriends = true,
        bypassOwnGuild = true,
        bypassGroupMembers = true,
        autoDeclineGuildInvites = true,
        autoDeclinePartyInvites = true,
        autoDeclineDuels = true,
        warnGroupRoster = true,
        showTooltips = true,
        announceBlocks = false,
        announceAutoGuildIgnore = true,
        guildCacheTTL = 86400 * 30,
        guildCacheMaxEntries = 5000,
        recruitScanner = {
            enabled = true,
            mode = "auto",
            suppressQueuedMessages = false,
            channels = {
                general = true,
                trade = true,
                lfg = false,
                services = false,
                yell = false,
            },
            language = {
                enabled = true,
                mode = "blocklist",
                minConfidence = "STRONG",
                blocked = {
                    RU = true, CJK = true, AR = false, HE = false, EL = false, TH = false,
                    ES = false, PT = false, FR = false, DE = false, PL = false, IT = false, TR = false,
                },
                allowed = { EN = true },
            },
            presets = {
                gdkpBoost = true,
                massInvite = false,
                discordUrl = false,
                formattingSpam = true,
            },
            formatting = {
                capsPercent = 65,
                capsMinAlpha = 20,
                maxRaidIcons = 4,
                punctWallLen = 5,
            },
            flood = {
                enabled = true,
                maxPosts = 3,
                windowMinutes = 5,
                maxAlts = 2,
                altWindowMinutes = 10,
            },
        },
        debugMode = false,
    },
}

local managementDefaults = {
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = 0,
    activeTab = "players",
}

local function migrateIgnore(db)
    local from = tonumber(db.dbVersion) or 0
    if from < 2 and type(db.auditLog) == "table" then
        local history, queue = {}, {}
        local nextId = tonumber(db.nextAuditId) or 1
        if db.reviewQueue then queue = db.reviewQueue end
        for _, entry in ipairs(db.auditLog) do
            nextId = math.max(nextId, (entry.id or 0) + 1)
            if entry.status == "queued" then
                table.insert(queue, entry)
            else
                table.insert(history, entry)
                local rec = db.guilds and db.guilds[entry.guildKey]
                if rec and not rec.auditId and entry.status == "ignored"
                    and rec.source ~= "manual" and rec.source == entry.source
                    and rec.sampleMsg and rec.sampleMsg == entry.message and rec.sampleSender == entry.sender
                then
                    rec.auditId = entry.id
                end
            end
        end
        db.auditLog, db.reviewQueue, db.nextAuditId = history, queue, nextId
    end
    db.dbVersion = math.max(from, DB.LEGACY_VERSION)
end

local function checkAudit(d)
    local ids = {}
    local function validId(id)
        return type(id) == "number" and id >= 1 and id % 1 == 0 and id < 2 ^ 53 - 1
    end
    assert(validId(d.nextAuditId))
    local function reserve(id)
        assert(validId(id))
        d.nextAuditId = math.max(d.nextAuditId, id + 1)
    end
    for _, list in ipairs({ d.auditLog, d.reviewQueue }) do
        for _, item in ipairs(DB.Array(list)) do
            reserve(item.id)
            assert(not ids[item.id] and (item.status == "queued") == (list == d.reviewQueue))
            item.guildKey = assert(ns.NormalizeGuildKey(item.guildKey or item.guildName))
            assert(ns.NormalizeGuildKey(item.guildName) == item.guildKey)
            if item.ts == nil then item.ts = 0 end
            assert(type(item.ts) == "number" and type(item.status) == "string")
            for _, field in ipairs({ "guildName", "source", "reason", "message", "sender", "channel", "detail" }) do
                assert(item[field] == nil or type(item[field]) == "string")
            end
            ids[item.id] = item
        end
    end
    for key, rec in pairs(d.guilds) do
        if rec.auditId then
            reserve(rec.auditId)
            local owner = ids[rec.auditId]
            if rec.source == "manual" or (owner and (owner.guildKey ~= key or owner.status ~= "ignored"
                or (owner.source and owner.source ~= rec.source))) then
                rec.auditId = nil
            end
        end
    end
    while #d.auditLog > 200 do table.remove(d.auditLog) end
    assert(validId(d.nextAuditId))
end

local function mergeAudit(dst, src)
    dst.auditLog, dst.reviewQueue = dst.auditLog or {}, dst.reviewQueue or {}
    dst.guilds, dst.nextAuditId = dst.guilds or {}, dst.nextAuditId or 1
    checkAudit(dst)
    src.auditLog, src.reviewQueue = src.auditLog or {}, src.reviewQueue or {}
    src.guilds, src.nextAuditId = src.guilds or {}, src.nextAuditId or 1
    checkAudit(src)
    local offset = dst.nextAuditId - 1
    for _, k in ipairs({ "auditLog", "reviewQueue" }) do
        for _, entry in ipairs(src[k]) do
            entry.id = entry.id + offset
            table.insert(dst[k], entry)
        end
    end
    for _, rec in pairs(src.guilds) do
        if rec.auditId then rec.auditId = rec.auditId + offset end
    end
    dst.nextAuditId = offset + src.nextAuditId
end

local function mergeRules(db, kind, incoming)
    if incoming == nil then return end
    local dst = db.ignore
    local current = dst[kind]
    if current == nil then dst[kind] = incoming; return end
    local defaults = kind == "spamFilters" and ns.FilterEngine:CreateDefaultSpamFilters() or {}
    local untouched = #defaults == #current
    for index, rule in ipairs(defaults) do
        for k, v in pairs(rule) do
            if not current[index] or current[index][k] ~= v then untouched = false end
        end
    end
    if untouched then dst[kind] = incoming; return end
    local ids = {}
    for _, rule in ipairs(current) do if rule.id then ids[rule.id] = true end end
    for _, rule in ipairs(DB.Array(incoming)) do
        if ids[rule.id] then
            table.insert(db.conflicts, { kind = kind, value = rule })
        else
            table.insert(current, rule)
        end
    end
end

local function importLegacyIgnore(db, src)
    assert(type(src) == "table")
    local version = src.dbVersion == nil and 1 or src.dbVersion
    assert(version == 1 or version == 2)
    db.ignore = db.ignore or {}
    local sourceVersion = db.ignore.dbVersion
    assert(sourceVersion == nil or sourceVersion == DB.LEGACY_VERSION)
    if db.imports.ignore and db.imports.ignore.complete then return false end
    for _, field in ipairs({ "players", "guilds", "guildWhitelist", "guildCache", "settings", "ui", "auditLog", "reviewQueue", "spamFilters", "recruitRules" }) do
        assert(src[field] == nil or type(src[field]) == "table")
    end
    local dst = db.ignore
    if src.auditLog then DB.Array(src.auditLog) end
    migrateIgnore(src)
    for _, field in ipairs({ "players", "guilds", "guildWhitelist" }) do
        local normalize = field == "players" and ns.NormalizeKey or ns.NormalizeGuildKey
        src[field] = DB.Normalized(db, field, src[field] or {}, normalize)
    end
    mergeAudit(dst, src)
    dst.players = DB.Normalized(db, "players", src.players, ns.SafeString, dst.players)
    dst.guildWhitelist = dst.guildWhitelist or {}
    for _, field in ipairs({ "guildWhitelist", "guilds" }) do
        for _, key in ipairs(DB.Keys(src[field])) do
            local rec = src[field][key]
            if dst.guilds[key] or dst.guildWhitelist[key] then
                table.insert(db.conflicts, { kind = field, key = key, value = rec })
            else
                dst[field][key] = rec
            end
        end
    end
    mergeRules(db, "spamFilters", src.spamFilters)
    mergeRules(db, "recruitRules", src.recruitRules)
    DB.MergeObservations(db, src.guildCache or {})
    dst.settings = dst.settings or {}
    DB.Merge(dst.settings, src.settings or {}, ignoreDefaults.settings)
    db.ui.management = db.ui.management or {}
    DB.Merge(db.ui.management, src.ui or {}, managementDefaults)
    dst.dbVersion = DB.LEGACY_VERSION
    db.imports.ignore = { version = version, complete = true }
    return true
end

local function validateIgnore(db)
    db.ignore = db.ignore or {}
    db.ui.management = db.ui.management or {}
    local i = db.ignore
    local sourceVersion = i.dbVersion
    assert(sourceVersion == nil or sourceVersion == DB.LEGACY_VERSION)
    local scanner = i.settings and i.settings.recruitScanner
    local lang = scanner and scanner.language
    local emptyBlocked = lang and lang.blocked and not next(lang.blocked)
    local emptyAllowed = lang and lang.allowed and not next(lang.allowed)
    DB.ApplyDefaults(i, ignoreDefaults)
    if emptyBlocked then lang.blocked = {} end
    if emptyAllowed then lang.allowed = {} end
    DB.ApplyDefaults(db.ui.management, managementDefaults)
    if i.spamFilters == nil then i.spamFilters = ns.FilterEngine:CreateDefaultSpamFilters() end
    for _, list in ipairs({ i.spamFilters, i.recruitRules }) do
        for _, rule in ipairs(DB.Array(list)) do
            assert(type(rule.expr) == "string" and type(rule.name) == "string")
            assert(not rule.hits or type(rule.hits) == "number")
        end
    end
    for _, list in ipairs({ i.guilds, i.guildWhitelist, i.players }) do
        for key, rec in pairs(list) do
            assert(type(key) == "string" and type(rec) == "table")
            rec.name = rec.name or key
            assert(type(rec.name) == "string" and (not rec.expiresAt or type(rec.expiresAt) == "number"))
            assert(not rec.addedAt or type(rec.addedAt) == "number")
            local normalize = list == i.players and ns.NormalizeKey or ns.NormalizeGuildKey
            assert(normalize(rec.name) == key)
            for _, field in ipairs({ "note", "reason", "source", "sampleMsg", "sampleSender" }) do
                assert(rec[field] == nil or type(rec[field]) == "string")
            end
            if list == i.players then rec.nativeSynced = false end
        end
    end
    DB.ValidatePosition(db.ui.management)
    checkAudit(i)
    for _, key in ipairs(DB.Keys(i.guildWhitelist)) do
        if i.guilds[key] then
            table.insert(db.conflicts, { kind = "guilds", key = key, value = i.guilds[key] })
            i.guilds[key] = nil
        end
    end
    local seen, pending = {}, {}
    for _, entry in ipairs(i.reviewQueue) do
        if seen[entry.guildKey] then
            table.insert(db.conflicts, { kind = "reviewQueue", key = entry.guildKey, value = entry })
        else
            seen[entry.guildKey] = true
            table.insert(pending, entry)
        end
    end
    i.reviewQueue = pending
    assert(i.settings.guildCacheMaxEntries >= 1)
end

-- === Shared Settings Schema ===

local function settingToggle(key, name, desc, keywords, extra)
    return {
        type = "toggle",
        key = "ignore." .. key,
        name = name,
        desc = desc,
        keywords = keywords,
        get = function() return ns.ignore and ns.ignore.settings[key] == true end,
        set = function(val)
            if not ns.ignore then return end
            ns.ignore.settings[key] = val
            if extra then extra(val) end
            ns:Emit("SETTINGS_CHANGED")
        end,
    }
end

local IGNORE_SETTINGS = {
    {
        key = "filtering",
        name = "Sync & Filtering",
        desc = "Native ignore synchronization, filtered chat channels and safety bypasses.",
        options = {
            {
                type = "button",
                name = "Ignore Manager",
                desc = "Open the full manager for Players, Guilds, Spam Filters, Recruit Scanner and Trade Simulator.",
                label = "Open Manager",
                keywords = "players guilds spam scanner manager",
                onClick = function() ns.Management:Show() end,
            },
            { type = "header", name = "Native Sync & Channels" },
            settingToggle("syncNativeIgnores", "Sync manual player ignores to native 50-slot list",
                "Push manual player ignores into Blizzard's 50-slot native list.", "native sync 50 slot", function(val)
                    ns.IgnoreDB:ResetNative()
                    if val then ns.IgnoreDB:SyncWithNative() end
                end),
            settingToggle("enableSpamFilters", "Enable chat spam filters", nil, "spam filter rules"),
            settingToggle("filterChannels", "Filter public channels (General / Trade / LFG)", nil, "channels trade general lfg"),
            settingToggle("filterSay", "Filter Say chat", nil, "say"),
            settingToggle("filterYell", "Filter Yell chat", nil, "yell"),
            settingToggle("filterWhisper", "Filter Whispers", nil, "whisper"),
            settingToggle("filterEmote", "Filter Emotes", nil, "emote"),
            { type = "header", name = "Safety Bypasses" },
            settingToggle("bypassFriends", "Never auto-filter Friends", nil, "bypass friends"),
            settingToggle("bypassOwnGuild", "Never auto-filter Own Guildmates", nil, "bypass guild"),
            settingToggle("bypassGroupMembers", "Never auto-filter Party / Raid Members", nil, "bypass group party raid"),
        },
    },
    {
        key = "safeguards",
        name = "Safeguards & Alerts",
        desc = "Automatic invite/duel declines, group warnings and recruitment alerts.",
        options = {
            settingToggle("autoDeclineGuildInvites", "Auto-decline guild invites from ignored guilds", nil, "decline guild invite"),
            settingToggle("autoDeclinePartyInvites", "Auto-decline party invites from ignored players", nil, "decline party invite"),
            settingToggle("autoDeclineDuels", "Auto-decline duels from ignored players", nil, "decline duel"),
            settingToggle("warnGroupRoster", "Warn when grouping with an ignored player or guild", nil, "warn group roster"),
            settingToggle("announceAutoGuildIgnore", "Print notice when a guild is auto-ignored", nil, "announce guild auto"),
            settingToggle("announceBlocks", "Print notice on every blocked chat message", nil, "announce block chat"),
            settingToggle("debugMode", "Ignore debug logging mode", nil, "debug ignore log"),
        },
    },
}

-- === Slash Commands ===

local function SplitNameAndNote(str)
    if not str or str == "" then return nil, nil end
    local pipePos = str:find("|", 1, true)
    if pipePos then
        local name = strtrim(str:sub(1, pipePos - 1))
        local note = strtrim(str:sub(pipePos + 1))
        return (name ~= "" and name or nil), (note ~= "" and note or nil)
    end
    local clean = strtrim(str)
    return (clean ~= "" and clean or nil), nil
end

local function SetExpiryFromCommand(kind, args)
    local days, name = args:match("^(%S+)%s+(.+)$")
    if not name then
        local prefix = kind == "guild" and "guild " or ""
        ns.Print("Usage: /mansaber " .. prefix .. "expire <days> <name> (0 for never)")
        return
    end
    local ok, result = ns.IgnoreDB:SetExpiry(kind, name, days)
    ns.Print(ok and (name .. " expiry: " .. result) or result)
end

ns:RegisterCommand("ignore", function(_, rest)
    if rest == "" then
        ns.Management:Toggle()
    else
        ns.Management:Show(rest:lower())
    end
end)
ns:RegisterCommand("show", function(_, rest)
    ns.Management:Show(rest ~= "" and rest:lower() or nil)
end)
ns:RegisterCommand("hide", function()
    ns.Management:Hide()
end)
ns:RegisterCommand("add", function(_, rest)
    local target, note = SplitNameAndNote(rest)
    if not target then
        return ns.Print("Usage: /mansaber add <Player Name> [| optional note]")
    end
    local ok, err = ns.IgnoreDB:AddPlayer(target, { note = note, source = "manual" })
    if ok then
        ns.Print("Ignored player: |cffff6b6b" .. ns.NormalizeName(target) .. "|r" .. (note and (" (" .. note .. ")") or ""))
    else
        ns.Print("Could not ignore player: " .. tostring(err))
    end
end)
ns:RegisterCommand("expire", function(_, rest)
    SetExpiryFromCommand("player", rest)
end)
ns:RegisterCommand("remove", function(_, rest)
    if rest == "" then
        return ns.Print("Usage: /mansaber remove <Player Name>")
    end
    if ns.IgnoreDB:RemovePlayer(rest) then
        ns.Print("Removed player from ignore list: |cff66bb6a" .. ns.NormalizeName(rest) .. "|r")
    else
        ns.Print("Player not found on ignore list: " .. rest)
    end
end)
ns:RegisterCommand("guild", function(_, rest)
    local sub, gRest = strsplit(" ", rest, 2)
    sub = string.lower(sub or "")
    gRest = strtrim(gRest or "")
    if sub == "add" then
        local gName, note = SplitNameAndNote(gRest)
        if not gName then
            return ns.Print("Usage: /mansaber guild add <Guild Name> [| optional note]")
        end
        local ok, err = ns.IgnoreDB:AddGuild(gName, { note = note, source = "manual", force = true })
        if ok then
            local _, display = ns.NormalizeGuildKey(gName)
            ns.Print("Ignored guild: |cffff6b6b<" .. tostring(display) .. ">|r")
        else
            ns.Print("Could not ignore guild: " .. tostring(err))
        end
    elseif sub == "expire" then
        SetExpiryFromCommand("guild", gRest)
    elseif sub == "remove" then
        if gRest == "" then
            return ns.Print("Usage: /mansaber guild remove <Guild Name>")
        end
        if ns.IgnoreDB:RemoveGuild(gRest) then
            ns.Print("Unignored guild: |cff66bb6a<" .. gRest .. ">|r")
        else
            ns.Print("Guild not found on ignore list: " .. gRest)
        end
    elseif sub == "whitelist" then
        if gRest == "" then
            return ns.Print("Usage: /mansaber guild whitelist <Guild Name>")
        end
        local ok, display = ns.IgnoreDB:WhitelistGuild(gRest)
        if ok then
            ns.Print("Whitelisted guild: |cff66bb6a<" .. tostring(display) .. ">|r")
        end
    else
        ns.Print("Usage: /mansaber guild <add|remove|whitelist> <Guild Name> [| note] or /mansaber guild expire <days> <Guild Name>")
    end
end)
ns:RegisterCommand("sync", function()
    if not ns.Enabled("ignore") or not ns.ignore.settings.syncNativeIgnores then
        return ns.Print("Native sync is off. See /mansaber settings.")
    end
    local pushed, imported = ns.IgnoreDB:SyncWithNative()
    ns.Print(string.format("Native ignore sync complete: %d imported, %d pushed.", imported or 0, pushed or 0))
end)
ns:RegisterCommand("sim", function(_, rest)
    if rest == "" then
        return ns.Print("Usage: /mansaber sim [Channel|]<Message>  (e.g. /mansaber sim Trade|<Foo> Reclutando raids!)")
    end
    local chName, simMsg = "Trade", rest
    local bar = rest:find("|", 1, true)
    if bar then
        local prefix = strtrim(rest:sub(1, bar - 1))
        local body = strtrim(rest:sub(bar + 1))
        if prefix ~= "" and body ~= "" then
            chName, simMsg = prefix, body
        end
    end
    local blocked, reason = ns.ChatFilter:SimulateMessage(simMsg, nil, chName)
    ns.Print(string.format("Sim [%s]: %s (%s)", chName, blocked and "|cffff6b6bBLOCKED|r" or "|cff66bb6aALLOWED|r", tostring(reason or "passed")))
end)

ns:RegisterDebugHandler("ignore", function(on) ns.SetDebugMode(on) end)
ns:RegisterHelpLine("ignore", 10, "Ignores: ignore [on/off], show [players, guilds, spam, scanner], hide, add, remove, expire, guild, sim, sync")

-- === Core Policy Gates, Controller Hook, Compartment & Stats ===

ns:RegisterBlockProvider("ignore", function(key)
    if not ns.Enabled("ignore") or not ns.IgnoreDB then return false end
    local blocked, kind = ns.IgnoreDB:IsPlayerIgnored(key, true)
    if not blocked or kind == "player" then return blocked end
    return select(3, ns.Cache:GetGuild(key, true)) == true
end)

ns:RegisterChatFilter("ignore", function(event, msg, sender, channel, lineID)
    return ns.ChatFilter:BlocksEvent(event, msg, sender, channel, lineID)
end)

ns.Controller:RegisterCloseHook("ignore", function()
    if ns.Management and ns.Management.noteDialog then
        ns.Management.noteDialog._afterClose, ns.Management.noteDialog._decision = nil, nil
    end
end)

ns:RegisterCompartmentLine("ignore", 30, function()
    return "Blocked this session: " .. tostring(ns.ChatFilter and ns.ChatFilter.sessionBlocked or 0)
end)

ns:RegisterStatsProvider("ignore", 10, function()
    local pCount = ns.IgnoreDB:GetPlayerCount()
    local gCount = ns.IgnoreDB:GetGuildCount()
    local cCount = ns.GuildCache:GetEntryCount()
    local blocked = ns.ChatFilter.sessionBlocked or 0
    ns.Print(string.format("Pending reviews: %d | Import conflicts: %d", #ns.ignore.reviewQueue, #ns.db.conflicts))
    ns.Print(string.format("Players: %d | Guilds: %d | Cached players: %d | Session blocked: %d", pCount, gCount, cCount, blocked))
    ns.Print(string.format("Spam filters: %d | Recruitment rules: %d | Audit entries: %d",
        #ns.ignore.spamFilters, #ns.ignore.recruitRules, #ns.ignore.auditLog))
end)

ns:RegisterModule("ignore", {
    addonName = addonName,
    name = "Ignore",
    order = 10,
    legacyKind = "ignore",
    importLegacy = importLegacyIgnore,
    validate = validateIgnore,
    onDBReady = function(db)
        ns.ignore = db.ignore
        local core = db.coreSettings
        if core and ns.ignore and ns.ignore.settings then
            if core.showTooltips ~= nil then ns.ignore.settings.showTooltips = core.showTooltips == true end
            if core.retentionTTL then ns.ignore.settings.guildCacheTTL = core.retentionTTL end
            if core.maxEntries then ns.ignore.settings.guildCacheMaxEntries = core.maxEntries end
        end
    end,
    onEnable = function()
        ns.IgnoreDB:ResetNative()
        ns.IgnoreDB:SyncWithNative()
    end,
    onDisable = function()
        ns.IgnoreDB:ResetNative()
    end,
    open = function() ns.Management:Show() end,
    isOpen = function() return ns.Management.frame and ns.Management.frame:IsShown() or false end,
    close = function() ns.Management:Hide() end,
    settings = IGNORE_SETTINGS,
})
