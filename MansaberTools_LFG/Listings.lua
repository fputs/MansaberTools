local ns = MansaberTools
local finder = ns.GroupFinder
local ROLES = { "Tank", "Healer", "DPS" }
local L = {
    ads = {},
    filterModes = { "All", "Any", "Looking" },
}
ns.Listings = L

local function fresh(at)
    return at and (time() - at) < 120
end

local function number(n)
    if not ns.IsSecret(n) and type(n) == "number" and n >= 0 and n % 1 == 0 then return n end
end

local function keyOf(name)
    return ns.NormalizeKey(ns.ContactName(name))
end

local function rolesOf(player)
    local roles = {}
    if type(player) ~= "table" then return roles end
    local flags = player.lfgRoles
    if not ns.IsSecret(flags) and type(flags) == "table" then
        for field, role in pairs({ tank = "Tank", healer = "Healer", dps = "DPS" }) do
            if not ns.IsSecret(flags[field]) and flags[field] == true then roles[role] = true end
        end
    end
    local assigned = ns.SafeString(player.assignedRole)
    local role = ({ TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS", DPS = "DPS" })[assigned]
    if not next(roles) and role then roles[role] = true end
    return roles
end

local function readResult(id)
    local result = { people = {}, wings = {} }
    local data = finder:Read("GetSearchResultInfo", id)
    if type(data) ~= "table" or ns.IsSecret(data.isDelisted) or data.isDelisted ~= false
        or ns.IsSecret(data.censored) or data.censored or ns.IsSecret(data.searchResultID)
        or (data.searchResultID and data.searchResultID ~= id) then
        result.delisted = type(data) == "table" and not ns.IsSecret(data.isDelisted) and data.isDelisted == true
        result.partial = not result.delisted
        return result
    end
    local count = number(data.numMembers)
    if not count or count < 1 or count > 40 then result.partial = true; return result end
    result.age = number(data.age)
    result.wings, result.missingActivity = finder:Activities(data)
    result.partial = result.missingActivity
    local leader = finder:Read("GetSearchResultLeaderInfo", id)
    local leaderKey = keyOf(data.leaderName)
    local function add(key, kind, info)
        local roles = rolesOf(info)
        local prior = result.people[key]
        if prior and next(prior.roles) and not next(roles) then return end
        result.people[key] = {
            kind = kind, roles = roles, wings = result.wings,
            listedAt = result.age and (time() - result.age), source = "Finder",
        }
    end
    local lead = type(leader) == "table" and keyOf(leader.name)
    if leaderKey and lead and lead ~= leaderKey then result.partial = true; return result end
    leaderKey = leaderKey or lead
    local members = {}
    for i = 1, count do
        local player = finder:Read("GetSearchResultPlayerInfo", id, i)
        local key = type(player) == "table" and keyOf(player.name)
        if key then
            local isLead = not ns.IsSecret(player.isLeader) and player.isLeader == true
            if isLead or count == 1 then
                if leaderKey and leaderKey ~= key then result.partial = true; return result end
                leaderKey = key
            end
            members[key] = player
        end
    end
    if leaderKey then add(leaderKey, count == 1 and "Looking" or "Recruiting", leader) end
    for key, player in pairs(members) do
        if key == leaderKey then
            add(key, count == 1 and "Looking" or "Recruiting", player)
        elseif leaderKey or (not ns.IsSecret(player.isLeader) and player.isLeader == false) then
            add(key, "Member", player)
        end
    end
    local known = 0
    for _ in pairs(result.people) do known = known + 1 end
    if known ~= count or not leaderKey then result.partial = true; result.missingIdentity = true end
    if known > count then result.people = {} end
    return result
end

local function index(search)
    search.byKey, search.partial = {}, search.limited
    for _, id in ipairs(search.ids) do
        local result = search.results[id]
        if result.partial then search.partial = true end
        if #result.wings > 0 then
            for key, item in pairs(result.people) do
                local list = search.byKey[key] or {}
                search.byKey[key] = list
                item.at = search.at
                list[#list + 1] = item
            end
        end
    end
end

function L:SearchEvent(event, id)
    local search = self.search
    if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
        local filtered = C_LFGList and C_LFGList.GetFilteredSearchResults
        local total, ids = finder:Read(filtered and "GetFilteredSearchResults" or "GetSearchResults")
        search = nil
        if type(ids) == "table" then
            search = { at = time(), total = number(total), ids = {}, results = {}, scope = filtered and "Filtered" or "Returned" }
            for _, token in ipairs(ids) do
                if number(token) and token > 0 and not search.results[token] and #search.ids < 250 then
                    search.ids[#search.ids + 1] = token
                    search.results[token] = readResult(token)
                else
                    search.limited = true
                end
            end
            search.limited = search.limited or search.total ~= #search.ids
        end
    elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
        if not search or not fresh(search.at) then return end
        if not number(id) then
            search = nil
        elseif not search.results[id] or search.results[id].delisted then
            return
        else
            search.results[id] = readResult(id)
        end
    else
        search = nil
    end
    if search then index(search) end
    self.search = search
    ns:Emit("LISTINGS_CHANGED")
end

function L:Scope()
    local s = self.search
    if not ns.Enabled("lfg") then return "LFG off" end
    if not s or not fresh(s.at) then return "No Group Finder search" end
    return string.format("%s %d/%s%s · %s", s.scope, #s.ids, s.total or "?",
        s.partial and " · Partial" or "", ns.FormatAge(s.at))
end

function L:Diagnostics()
    local s = self.search
    local report = { scope = self:Scope(), samples = {}, applicants = {} }
    local counts = {
        Looking = 0, Recruiting = 0, Member = 0, delisted = 0, multiple = 0, roles = 0,
        unreadable = 0, missingIdentity = 0, missingActivity = 0,
    }
    report.counts = counts
    if s and fresh(s.at) then
        for _, id in ipairs(s.ids) do
            local result = s.results[id]
            if result.partial then counts.unreadable = counts.unreadable + 1 end
            if result.missingIdentity then counts.missingIdentity = counts.missingIdentity + 1 end
            if result.missingActivity then counts.missingActivity = counts.missingActivity + 1 end
            if result.delisted then counts.delisted = counts.delisted + 1 end
            if #result.wings > 1 then counts.multiple = counts.multiple + 1 end
            for _, item in pairs(result.people) do
                counts[item.kind] = counts[item.kind] + 1
                if next(item.roles) then counts.roles = counts.roles + 1 end
                report.samples[item.kind] = { roles = item.roles, activities = item.wings, age = result.age }
            end
        end
    end
    ns.Print(report.scope .. string.format(" · solo %d, leaders %d, members %d · roles %d · delisted %d",
        counts.Looking, counts.Recruiting, counts.Member, counts.roles, counts.delisted))
    return report
end

local ALIASES = {
    brd = "Blackrock Depths", lbrs = "Lower Blackrock Spire", ubrs = "Upper Blackrock Spire",
    sm = "Scarlet Monastery", scholo = "Scholomance", strat = "Stratholme", zf = "Zul'Farrak",
    rfc = "Ragefire Chasm", wc = "Wailing Caverns", sfk = "Shadowfang Keep", mara = "Maraudon",
    bfd = "Blackfathom Deeps", rfk = "Razorfen Kraul", rfd = "Razorfen Downs", st = "Sunken Temple",
}
local function canonical(text)
    text = strtrim(text):lower()
    return ALIASES[text] and ALIASES[text]:lower() or text
end

local function matchesWing(wings, query)
    if not query then return true end
    for part in query:gmatch("[^,]+") do
        local target = canonical(part)
        for _, wing in ipairs(wings) do
            local parent = wing.name:match("^(.-)%s+%-%s+") or wing.name:match("^(.-)[:(]")
            if canonical(wing.name) == target or (parent and canonical(parent) == target)
                or (wing.short and canonical(wing.short) == target)
                or (wing.id and tostring(wing.id) == strtrim(part)) then
                return true
            end
        end
    end
    return false
end

local function word(text, pattern)
    return text:find("%f[%w]" .. pattern .. "%f[%W]")
end

local function parse(text, source, at)
    text = ns.StripFormatting(text):lower()
    local recruiting = word(text, "lf%d*m") or text:find("looking for more")
    local seeking = word(text, "lfg") or text:find("looking for group")
    if source == "Chat" and not recruiting and not seeking then return end
    local wings, seen = {}, {}
    local function check(token, name)
        if not seen[name] and word(text, token) then
            seen[name] = true
            wings[#wings + 1] = { name = name }
        end
    end
    for token, name in pairs(ALIASES) do
        check(token, name)
        check(name:lower(), name)
    end
    for _, name in ipairs(ns.Zones.DUNGEONS) do
        check(name:lower(), name)
    end
    table.sort(wings, function(a, b) return a.name < b.name end)
    local roles = {}
    if not recruiting then
        if word(text, "heal") or word(text, "heals") or word(text, "healer") then roles.Healer = true end
        if word(text, "tank") or word(text, "tanking") then roles.Tank = true end
        if word(text, "dps") then roles.DPS = true end
    end
    return {
        kind = source, source = source, wings = wings, roles = roles, at = at,
        intent = recruiting and "LFM" or seeking and "LFG" or nil,
    }
end

local chat = CreateFrame("Frame")
chat:RegisterEvent("CHAT_MSG_CHANNEL")
chat:SetScript("OnEvent", function(_, event, text, sender, _, _, _, _, _, _, channel, _, id)
    if not ns.Enabled("lfg") or ns.IsSecret(text) or type(text) ~= "string"
        or ns.IsSecret(channel) or type(channel) ~= "string" then
        return
    end
    local name = channel:lower():gsub("%s", "")
    if name ~= "lookingforgroup" and name ~= "lfg" then return end
    local key = keyOf(sender)
    local candidate = ns.WhisperTracker and ns.WhisperTracker.candidates[key]
    local hasContact = ns.Contacts and ns.Contacts:Get(key)
    if not key or (not hasContact and (not candidate or candidate.isFake))
        or key == ns.NormalizeKey(ns.GetPlayerFullName()) or ns.WhoQueue:IsMockName(key)
        or ns:IsPlayerBlocked(key) or ns:IsMessageBlocked(event, text, sender, channel, id) then
        return
    end
    local previous = L.ads[key]
    if previous and ns.ValidLineID(id) and previous.id == id then return end
    local ad = parse(text, "Chat", time())
    if ns.IsWithdrawMessage(text) or (not ad and word(text:lower(), "full")) then
        if not previous then return end
        L.ads[key] = nil
    elseif ad then
        ad.id = ns.ValidLineID(id) and id or nil
        L.ads[key] = ad
    else
        return
    end
    for k, item in pairs(L.ads) do
        if not fresh(item.at) then L.ads[k] = nil end
    end
    ns:Emit("LISTINGS_CHANGED")
end)

local function accepts(item, filters)
    if filters.kind and filters.kind ~= "All" and filters.kind ~= "Any" and filters.kind ~= item.kind then
        return false
    end
    if not matchesWing(item.wings, filters.dungeon) then return false end
    if filters.advertised and filters.advertised ~= "Any" and not item.roles[filters.advertised] then
        return false
    end
    return true
end

function L:Evidence(name, filters)
    local items = {}
    local key = keyOf(name)
    if not ns.Enabled("lfg") or not key or ns.WhoQueue:IsMockName(key) or ns:IsPlayerBlocked(key) then
        return items
    end
    local function offer(item)
        if item and fresh(item.at) and accepts(item, filters or {}) then items[#items + 1] = item end
    end
    local s = self.search
    if s and fresh(s.at) then
        for _, item in ipairs(s.byKey[key] or {}) do offer(item) end
    end
    offer(self.ads[key])
    local c = ns.WhisperTracker and ns.WhisperTracker.candidates[key]
    if c and not c.isFake and not c.withdrawn and fresh(c.lastSeen) then
        local w = c.whispers[#c.whispers]
        if w and not ns.IsWithdrawMessage(w.text) then
            if not w.listing then w.listing = parse(w.text, "Whisper", w.timestamp) end
            offer(w.listing)
        end
    end
    return items
end

function L:Matches(name, f)
    if not ns.Enabled("lfg") then return false end
    if not (f.dungeon or (f.kind and f.kind ~= "All") or (f.advertised and f.advertised ~= "Any")) then
        return true
    end
    return #self:Evidence(name, f) > 0
end

local LABELS = {
    Looking = "Looking", Recruiting = "Recruiting", Member = "In group",
    Chat = "LFG chat", Whisper = "Whisper",
}

function L:Describe(item)
    local roles, names = {}, {}
    for _, r in ipairs(ROLES) do if item.roles[r] then roles[#roles + 1] = r end end
    for _, wing in ipairs(item.wings) do names[#names + 1] = wing.name end
    local intent = item.intent and (" " .. item.intent) or ""
    local age = item.listedAt and ns.FormatAge(item.listedAt) or ns.FormatAge(item.at)
    return LABELS[item.kind] .. intent .. " · " .. age
        .. (#roles > 0 and (" · " .. table.concat(roles, "/")) or "")
        .. (#names > 0 and (" · " .. table.concat(names, ", ")) or "")
end

function L:Summary(name, filters)
    if not ns.Enabled("lfg") then return "" end
    if ns:IsPlayerBlocked(ns.NormalizeKey(name)) then return "Ignored" end
    local items = self:Evidence(name, filters)
    if items[1] then
        return (#items > 1 and ("+" .. (#items - 1) .. " ") or "") .. self:Describe(items[1])
    end
    local s = self.search
    if s and fresh(s.at) and not s.partial then return "No listing in search" end
    return ""
end

ns:On("LFG_SEARCH_EVENT", function(event, id)
    if ns.Enabled("lfg") then L:SearchEvent(event, id) end
end)

ns:On("SETTINGS_CHANGED", function()
    if not ns.Enabled("lfg") then
        L.search = nil
        wipe(L.ads)
    end
end)
