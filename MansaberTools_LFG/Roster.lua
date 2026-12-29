local ns = MansaberTools

-- Lightweight live party/raid seat counter and pending-invite tracker.
local Roster = {
    roles = { "Tank", "Healer", "DPS" },
    timeout = 60,
    pending = {}, -- key -> { name, role, expires, external }
    status = {},  -- key -> "pending" | "joined" | "declined" | "timeout" | "withdrawn"
    state = nil,
}
ns.Roster = Roster

local ASSIGNED = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }

local function normalizeRole(value)
    if value == "Tank" or value == "Healer" or value == "DPS" then return value end
    return "Unknown"
end

local function isTankingDefault()
    return ns.lfg and ns.lfg.settings and ns.lfg.settings.tanking ~= false
end

local function finish(key, result)
    Roster.pending[key] = nil
    Roster.status[key] = result
end

local function readRoster()
    local count, raid = ns.Read(GetNumGroupMembers), ns.Read(IsInRaid)
    local sizeKnown = type(count) == "number" and count >= 0 and count <= 40 and count % 1 == 0
    local total = sizeKnown and math.max(1, count) or 1
    local s = {
        raid = raid == true,
        count = total,
        ordered = {},
        members = {},
        readable = sizeKnown and type(raid) == "boolean",
    }
    local player = ns.NormalizeKey(ns.GetPlayerFullName())
    local function add(unit)
        local name = ns.NormalizeName(ns.GetUnitFullName(unit))
        local key = ns.NormalizeKey(name)
        if not key or s.members[key] then
            s.readable = false
            return
        end
        local r = ASSIGNED[ns.Read(UnitGroupRolesAssigned, unit)]
        if key == player and ns.Enabled("lfg") and isTankingDefault() then
            r = "Tank"
        end
        local class = UnitClass and ns.SafeString(select(2, UnitClass(unit))) or nil
        local entry = { key = key, name = name, role = normalizeRole(r), class = class }
        s.members[key] = entry
        s.ordered[#s.ordered + 1] = entry
    end
    if not s.raid then add("player") end
    if sizeKnown then ns.ForEachGroupUnit(add) end
    if not s.members[player] or #s.ordered ~= total then s.readable = false end
    s.leader = s.readable and (count == 0
        or ns.Read(UnitIsGroupLeader, "player") == true
        or (s.raid and ns.Read(UnitIsGroupAssistant, "player") == true))
    return s
end

local function reconcile(s)
    if s.readable then
        for key in pairs(s.members) do
            if Roster.pending[key] then
                finish(key, "joined")
            end
        end
    end
    local now = time()
    for key, entry in pairs(Roster.pending) do
        if now >= entry.expires then
            finish(key, "timeout")
        end
    end
end

local function calculate(s)
    s.size = s.raid and 40 or 5
    if s.raid then
        s.need = { Tank = 0, Healer = 0, DPS = 0 }
        s.reserved = 0
        for key in pairs(Roster.pending) do
            if not s.members[key] then s.reserved = s.reserved + 1 end
        end
        s.open = math.max(0, s.size - s.count - s.reserved)
        s.needs = s.readable and (s.count .. " in raid") or "Roster unavailable"
        return
    end

    s.need = { Tank = 1, Healer = 1, DPS = 3 }
    s.reserved = 0
    local function consume(r)
        if s.need[r] then s.need[r] = math.max(0, s.need[r] - 1) end
    end
    for _, member in ipairs(s.ordered) do consume(member.role) end
    for key, entry in pairs(Roster.pending) do
        if not s.members[key] then
            s.reserved = s.reserved + 1
            consume(entry.role)
        end
    end
    s.open = math.max(0, s.size - s.count - s.reserved)
    local parts, missing = {}, 0
    for _, r in ipairs(Roster.roles) do
        if s.open == 0 then s.need[r] = 0 end
        local n = s.need[r]
        if n > 0 then
            missing = missing + n
            parts[#parts + 1] = (n > 1 and (n .. " ") or "") .. r
        end
    end
    if not s.readable then
        s.needs = "Roster unavailable"
    elseif s.open == 0 then
        s.needs = s.count >= s.size and "Full" or "All spots pending"
    elseif missing > s.open then
        for i, part in ipairs(parts) do parts[i] = part:gsub("^%d+ ", "") end
        s.needs = s.open .. " open (" .. table.concat(parts, "/") .. ")"
    else
        s.needs = "Need " .. table.concat(parts, ", ")
    end
end

function Roster:Refresh()
    if not ns.db or ns.conflict then return end
    local s = readRoster()
    if ns.Enabled("lfg") then reconcile(s) end
    calculate(s)
    self.state = s
    ns:Emit("ROSTER_CHANGED")
    return s
end

function Roster:Summary()
    local s = self.state
    if not s or not s.readable then return "Roster unavailable" end
    if s.raid then
        return "Raid " .. s.count .. (s.reserved > 0 and (" +" .. s.reserved .. " pending") or "")
    end
    local label = "Party " .. s.count .. "/" .. s.size
    if s.reserved > 0 then label = label .. " +" .. s.reserved .. " pend" end
    return label .. " · " .. s.needs
end

function Roster:RoleOf(key)
    local c = ns.WhisperTracker and ns.WhisperTracker.candidates[key]
    local contact = ns.Contacts and ns.Contacts:Get(key)
    return normalizeRole((c and not c.isFake and c.role ~= "Unknown" and c.role) or (contact and contact.role))
end

function Roster:Needed(person)
    local s = self.state
    if not ns.Enabled("lfg") or not s or not s.readable or s.open <= 0 then return false end
    local name = type(person) == "table" and person.name or person
    local key = ns.NormalizeKey(name)
    if not key or s.members[key] or self.pending[key] then return false end
    if s.raid then return true end
    local r = self:RoleOf(key)
    return (s.need[r] or 0) > 0
end

function Roster:Eligible(person)
    if not person or ns.conflict then return false end
    if person.key then
        return ns.WhisperTracker ~= nil and ns.WhisperTracker:CanAct(person)
    end
    return ns.Contacts ~= nil and ns.Contacts:Get(person.name) == person
        and ns.Contacts:CanAct(ns.NormalizeKey(person.name))
end

function Roster:CanInvite(person)
    local s = self.state
    if not s or not s.leader or s.open <= 0 or not self:Eligible(person) then return false end
    local key = ns.NormalizeKey(person.name)
    return key ~= nil and not s.members[key] and not self.pending[key]
end

function Roster:Reserve(name, external)
    local key = ns.NormalizeKey(name)
    if not ns.Enabled("lfg") or not key or self.pending[key] or ns.WhoQueue:IsMockName(key)
        or (self.state and self.state.members[key]) then
        return nil
    end
    local entry = {
        name = ns.NormalizeName(name),
        role = self:RoleOf(key),
        expires = time() + self.timeout,
        external = external == true,
    }
    self.pending[key] = entry
    self.status[key] = "pending"
    self:Refresh()
    if C_Timer and C_Timer.After then
        C_Timer.After(self.timeout, function()
            if Roster.pending[key] == entry then Roster:Refresh() end
        end)
    end
    return entry
end

function Roster:Invite(person)
    if not person or ns.IsTyping() or (InCombatLockdown and InCombatLockdown()) then return false end
    self:Refresh()
    if not self:CanInvite(person) then return false end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not invite then
        ns.Print("Invite unavailable.")
        return false
    end
    local key = ns.NormalizeKey(person.name)
    local entry = self:Reserve(person.name, false)
    local target = person.key and person.name or person.name:gsub(" ", "-")
    local ok, result = pcall(invite, target)
    if not ok or (not ns.IsSecret(result) and result == false) then
        if entry and self.pending[key] == entry then
            finish(key, "failed")
            self:Refresh()
        end
        ns.Print("Invite failed. Check group permissions.")
        return false
    end
    return true
end

function Roster:Reset()
    wipe(self.pending)
    wipe(self.status)
    self:Refresh()
end

local function systemName(text, format)
    if not format then return nil end
    local first, last = format:match("^(.-)%%s(.-)$")
    if not first or text:sub(1, #first) ~= first or text:sub(#text - #last + 1) ~= last then return nil end
    local name = strtrim(text:sub(#first + 1, #text - #last))
    return ns.NormalizeName(name:match("^%[(.-)%]$") or name)
end

local events = CreateFrame("Frame")
for _, ev in ipairs({
    "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED",
    "PARTY_LEADER_CHANGED", "CHAT_MSG_SYSTEM", "CHAT_MSG_WHISPER",
}) do
    events:RegisterEvent(ev)
end
if not (C_Timer and C_Timer.After) then
    events:SetScript("OnUpdate", function()
        local now = time()
        for _, entry in pairs(Roster.pending) do
            if now >= entry.expires then Roster:Refresh(); break end
        end
    end)
end
events:SetScript("OnEvent", function(_, event, text, player, _, _, _, _, _, _, channel, _, lineID)
    if not ns.ready or ns.conflict then return end
    if event == "CHAT_MSG_SYSTEM" or event == "CHAT_MSG_WHISPER" then
        if not ns.Enabled("lfg") or ns.IsSecret(text) or type(text) ~= "string" then return end
        if event == "CHAT_MSG_WHISPER" then
            local key = ns.NormalizeKey(player)
            if Roster.pending[key] and not ns.IsSecret(channel) and ns.IsWithdrawMessage(text)
                and not ns:IsWhisperBlocked(text, player, channel, lineID) then
                finish(key, "withdrawn")
                Roster:Refresh()
            end
        else
            local clean = ns.StripFormatting(text)
            local name = systemName(clean, ERR_INVITE_PLAYER_S)
            if name then Roster:Reserve(name, true); return end
            local key = ns.NormalizeKey(systemName(clean, ERR_DECLINE_GROUP_S))
            if key and Roster.pending[key] then
                finish(key, "declined")
                Roster:Refresh()
            end
        end
    else
        Roster:Refresh()
    end
end)

ns:On("SETTINGS_CHANGED", function()
    if not ns.Enabled("lfg") then Roster:Reset() else Roster:Refresh() end
end)
ns:On("ADDON_READY", function() Roster:Refresh() end)
