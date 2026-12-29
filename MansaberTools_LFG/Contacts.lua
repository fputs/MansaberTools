local ns = MansaberTools

local Contacts = {
    roles = { "Any", "Tank", "Healer", "DPS" },
    preferences = { "Neutral", "Preferred", "Avoid" },
    checks = {},
    roster = {},
}
ns.Contacts = Contacts

local function member(options, value)
    for _, choice in ipairs(options) do
        if choice == value then return true end
    end
end

local FIELDS = {
    name = true, role = true, preference = true, tags = true, pinned = true,
    seenAt = true, seenSource = true,
}
local SOURCES = {
    Who = true, Group = true, Whisper = true, Target = true,
    Mouseover = true, Nameplate = true, Guild = true,
}

function Contacts:ValidRecord(key, r)
    if type(r) ~= "table" or not ns.ContactName(r.name) or ns.NormalizeKey(r.name) ~= key then return false end
    for field in pairs(r) do if not FIELDS[field] then return false end end
    return type(r.tags) == "string" and type(r.pinned) == "boolean"
        and member(self.roles, r.role) and member(self.preferences, r.preference)
        and ((r.seenAt == nil and r.seenSource == nil) or
            (type(r.seenAt) == "number" and r.seenAt >= 0 and SOURCES[r.seenSource]))
end

function Contacts:Get(name)
    if ns.Enabled("lfg") and ns.db and ns.db.contacts then
        return ns.db.contacts[ns.NormalizeKey(name)]
    end
end

function Contacts:CanAct(key)
    return self:Get(key) and not ns.WhoQueue:IsMockName(key) and not ns:IsPlayerBlocked(key)
end

function Contacts:Describe(name)
    local r = self:Get(name)
    if r then
        return (r.pinned and "Pinned" or "Contact") .. " · " .. r.role .. " · " .. r.preference
            .. (r.tags ~= "" and (" · " .. r.tags) or "")
    end
end

local function markSeen(r, source, at)
    if not r.seenAt or at >= r.seenAt then
        r.seenSource, r.seenAt = source, at
    end
end

function Contacts:Pin(raw)
    if not ns.Enabled("lfg") then return end
    local name = ns.ContactName(raw)
    if not name or ns.WhoQueue:IsMockName(name) then
        ns.Print("Enter a real player's first and last name.")
        return
    end
    local key = ns.NormalizeKey(name)
    local r = self:Get(key) or { name = name, role = "Any", preference = "Neutral", tags = "" }
    r.pinned = true
    ns.db.contacts[key] = r
    local e = ns.Cache:Get(key)
    if e and e.sightingAt and SOURCES[e.sightingSource] then markSeen(r, e.sightingSource, e.sightingAt) end
    local candidate = ns.WhisperTracker and ns.WhisperTracker.candidates[key]
    if candidate and not candidate.isFake then markSeen(r, "Whisper", candidate.lastSeen) end
    local group = self.roster[key]
    if group and group.connected then markSeen(r, "Group", group.at) end
    ns:Emit("CONTACTS_CHANGED", key)
    ns.Print("Pinned " .. r.name .. " in private contacts.")
    return r
end

function Contacts:Edit(r, tags, role, preference, note)
    if not r or self:Get(r.name) ~= r or not member(self.roles, role) or not member(self.preferences, preference)
        or type(tags) ~= "string" or (note ~= nil and type(note) ~= "string") then
        return
    end
    r.tags, r.role, r.preference = strtrim(tags), role, preference
    if note ~= nil then ns.Cache:SetPlayerNote(r.name, note) end
    ns:Emit("CONTACTS_CHANGED", ns.NormalizeKey(r.name))
    return true
end

function Contacts:Unpin(r)
    if r and self:Get(r.name) == r then
        r.pinned = false
        ns:Emit("CONTACTS_CHANGED", ns.NormalizeKey(r.name))
    end
end

function Contacts:Delete(r)
    if not r or self:Get(r.name) ~= r then return end
    local key = ns.NormalizeKey(r.name)
    ns.db.contacts[key], self.checks[key] = nil, nil
    ns.WhoQueue:Cancel(key, "contacts")
    ns:Emit("CONTACTS_CHANGED", key)
end

local function contains(value, text)
    return not text or text == "" or (value or ""):lower():find(text:lower(), 1, true) ~= nil
end

-- Unified query matches name, note, tags, class, guild, or active dungeon listing.
function Contacts:Matches(r, f)
    f = f or {}
    if f.preferred and r.preference ~= "Preferred" then return false end
    if f.role and f.role ~= "Any" then
        local roleMatch = (r.role == f.role)
        if not roleMatch and f.listed and f.listed ~= "All" and ns.Listings then
            roleMatch = ns.Listings:Matches(r.name, { kind = f.listed, advertised = f.role })
        end
        if not roleMatch then return false end
    end
    if f.listed and f.listed ~= "All" then
        if not ns.Listings or not ns.Listings:Matches(r.name, { kind = f.listed }) then return false end
    end
    local q = f.search and strtrim(f.search) or ""
    if q ~= "" then
        local e = ns.Cache:Get(r.name) or {}
        local hit = contains(r.name, ns.NormalizeName(q))
            or contains(ns.Cache:GetPlayerNote(r.name), q)
            or contains(r.tags, q)
            or contains(e.class, q)
            or contains(e.classLocalized, q)
            or contains(e.guild, q)
            or (ns.Listings and ns.Listings:Matches(r.name, { dungeon = q }))
        if not hit then return false end
    end
    return true
end

function Contacts:List(filters)
    local list = {}
    if ns.Enabled("lfg") and ns.db and ns.db.contacts then
        for _, r in pairs(ns.db.contacts) do
            if self:Matches(r, filters) then list[#list + 1] = r end
        end
        table.sort(list, function(a, b)
            if a.pinned ~= b.pinned then return a.pinned end
            return a.name:lower() < b.name:lower()
        end)
    end
    return list
end

-- Saved sightings survive reload. Online/Offline require session evidence.
function Contacts:Presence(r)
    local key = ns.NormalizeKey(r.name)
    local group, check = self.roster[key], self.checks[key]
    if group then
        return (group.connected and "Online" or "Offline") .. " · Group · " .. ns.FormatAge(group.at)
    end
    local prior = r.seenAt and ("Seen " .. ns.FormatAge(r.seenAt) .. " · " .. r.seenSource)
    if check and check.result == "Who" and time() - check.at <= 180 then
        return "Online · Who · " .. ns.FormatAge(check.at)
    end
    if check and check.result ~= "Who" and (not r.seenAt or r.seenAt <= check.at) then
        return "Unknown · " .. check.result .. " " .. ns.FormatAge(check.at) .. (prior and (" · " .. prior) or "")
    end
    return prior or "Unknown"
end

local function updateRoster()
    wipe(Contacts.roster)
    if not ns.Enabled("lfg") then return end
    ns.ForEachGroupUnit(function(unit)
        local key = ns.NormalizeKey(ns.GetUnitFullName(unit))
        local connected = ns.Read(UnitIsConnected, unit)
        if key and type(connected) == "boolean" then
            Contacts.roster[key] = { connected = connected, at = time() }
            local r = Contacts:Get(key)
            if r and connected then markSeen(r, "Group", time()) end
            if not connected then Contacts.checks[key] = nil end
        end
    end)
    ns:Emit("CONTACT_PRESENCE")
end

local function sighting(key, source)
    local r = Contacts:Get(key)
    if not r or not source then return end
    markSeen(r, source, time())
    if source == "Who" then
        Contacts.checks[key] = { result = source, at = time() }
    elseif Contacts.checks[key] and Contacts.checks[key].result ~= "Who" then
        Contacts.checks[key] = nil
    end
    ns:Emit("CONTACT_PRESENCE", key)
end

local OBSERVED_SOURCES = {
    who = "Who", who_chat = "Who", nameplate = "Nameplate",
    target = "Target", mouseover = "Mouseover", own_guild = "Guild",
}
ns:On("OBSERVED", function(key, source)
    if not ns.Enabled("lfg") then return end
    local e, evidence = ns.db.observations[key], OBSERVED_SOURCES[source]
    if evidence and e then e.sightingAt, e.sightingSource = time(), evidence end
    if not Contacts:Get(key) then return end
    if not Contacts:CanAct(key) then ns.WhoQueue:Cancel(key, "contacts") end
    if evidence then sighting(key, evidence) else ns:Emit("CONTACT_PRESENCE", key) end
end)

ns:On("WHO_NOT_FOUND", function(key, _, reason)
    if not Contacts:Get(key) or ns.WhoQueue:IsMockName(key) then return end
    Contacts.checks[key] = { result = reason == "timeout" and "Timeout" or "No match", at = time() }
    ns:Emit("CONTACT_PRESENCE", key)
end)

local function prune()
    for key, owners in pairs(ns.WhoQueue.owners) do
        if owners.contacts and not Contacts:CanAct(key) then
            ns.WhoQueue:Cancel(key, "contacts")
        end
    end
end
ns:On("IGNORE_DB_CHANGED", prune)
ns:On("SETTINGS_CHANGED", function()
    prune()
    if not ns.Enabled("lfg") then wipe(Contacts.checks) end
    updateRoster()
end)
ns:On("ADDON_READY", updateRoster)

local events = CreateFrame("Frame")
for _, ev in ipairs({ "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION", "PLAYER_ENTERING_WORLD", "CHAT_MSG_WHISPER" }) do
    events:RegisterEvent(ev)
end
events:SetScript("OnEvent", function(_, event, text, player, _, _, _, _, _, _, channel, _, lineID)
    if not ns.Enabled("lfg") then return end
    if event == "CHAT_MSG_WHISPER" then
        local key = ns.NormalizeKey(player)
        if not ns.IsSecret(text) and not ns.IsSecret(channel) and Contacts:CanAct(key)
            and not ns:IsWhisperBlocked(text, player, channel, lineID) then
            sighting(key, "Whisper")
        end
    else
        updateRoster()
    end
end)
