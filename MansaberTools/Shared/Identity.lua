local _, ns = ...

-- === WoW: Forever (16001) Safety & Normalization Utilities ===

function ns.IsSecret(val)
    return issecretvalue and issecretvalue(val) or false
end

-- Read only the first result. Check restrictions before boolean or numeric use.
function ns.Read(api, ...)
    if not api then return nil end
    local value = api(...)
    if ns.IsSecret(value) then return nil end
    return value
end

function ns.SafeString(val)
    if ns.IsSecret(val) or val == nil then
        return nil
    end
    if type(val) ~= "string" then
        return tostring(val)
    end
    return val
end

function ns.StripFormatting(str)
    local safe = ns.SafeString(str)
    if not safe or safe == "" then
        return ""
    end
    local clean = safe:gsub("|c%x%x%x%x%x%x%x%x", "")
    clean = clean:gsub("|r", "")
    clean = clean:gsub("|H.-|h(.-)|h", "%1")
    clean = clean:gsub("|T.-|t", "")
    clean = clean:gsub("|A.-|a", "")
    return clean
end

-- WoW: Forever uses "FirstName-LastName" (UnitName / chat) and "FirstName LastName" (GuildRoster).
-- Normalize hyphens and extra whitespace to single spaces for consistent display.
function ns.NormalizeName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then
        return nil
    end
    local clean = strtrim((safe:gsub("%-+", " "):gsub("%s+", " ")))
    if clean == "" then
        return nil
    end
    return clean
end

-- Case-insensitive lookup key for a player name
function ns.NormalizeKey(name)
    local clean = ns.NormalizeName(name)
    if not clean then
        return nil
    end
    return string.lower(clean)
end

-- Only accept a full Forever identity. Never repair macro syntax into another name.
function ns.ContactName(raw)
    if ns.IsSecret(raw) or type(raw) ~= "string" or raw:find("[%c|/\"%[%]]") then return end
    local name = ns.NormalizeName(raw)
    if name and #name <= 96 and name:match("^[%a\128-\255']+ [%a\128-\255']+$") then return name end
end

function ns.ValidLineID(id)
    return not ns.IsSecret(id) and type(id) == "number" and id > 0
end

function ns.IsFriend(name)
    local display = ns.NormalizeName(name)
    if not display or not (C_FriendList and C_FriendList.IsFriend) then return false end
    local function friend(target)
        local ok, yes = pcall(C_FriendList.IsFriend, target)
        return ok and not ns.IsSecret(yes) and yes
    end
    return friend(display) or (display:find(" ") ~= nil and friend((display:gsub(" ", "-"))))
end

-- Normalizes a guild name (strips surrounding < > or quotes/whitespace).
-- Returns: guildKey (lowercase), displayName
function ns.NormalizeGuildKey(guildName)
    local safe = ns.SafeString(guildName)
    if not safe or safe == "" then
        return nil, nil
    end
    local clean = strtrim(ns.StripFormatting(safe))
    -- Strip optional surrounding angle brackets or guillemets
    clean = clean:gsub("^<+", ""):gsub(">+$", "")
    clean = clean:gsub("^\194\171+", ""):gsub("\194\187+$", "")
    clean = strtrim(clean):gsub("%s+", " ")
    if clean == "" then
        return nil, nil
    end
    return string.lower(clean), clean
end

-- Builds "FirstName LastName" for a unit token (Forever returns surname in UnitName's 2nd slot)
function ns.GetUnitFullName(unit)
    if ns.IsSecret(unit) or not unit or not UnitName or not ns.Read(UnitExists, unit) then
        return nil
    end
    local first, last = UnitName(unit)
    if ns.IsSecret(last) then return nil end
    first = ns.SafeString(first)
    if not first or first == "" or first == UNKNOWNOBJECT then
        return nil
    end
    last = ns.SafeString(last)
    if last and last ~= "" then
        return first .. " " .. last
    end
    return first
end

function ns.GetPlayerFullName()
    return ns.GetUnitFullName("player")
end

function ns.GetPlayerGuildName()
    if not GetGuildInfo then
        return nil
    end
    local g = GetGuildInfo("player")
    g = ns.SafeString(g)
    if not g or g == "" then
        return nil
    end
    return g
end

function ns.ForEachGroupUnit(fn)
    local num = ns.Read(GetNumGroupMembers) or 0
    if num <= 0 then
        return
    end
    if ns.Read(IsInRaid) then
        for i = 1, num do
            fn("raid" .. i)
        end
    else
        for i = 1, num - 1 do
            fn("party" .. i)
        end
    end
end

function ns.FormatClassColor(classFile, text)
    text = text or ""
    if not classFile then
        return text
    end
    if C_ClassColor and C_ClassColor.GetClassColor then
        local color = C_ClassColor.GetClassColor(classFile)
        if color then
            return color:WrapTextInColorCode(text)
        end
    end
    local rc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if rc then
        return string.format("|cff%02x%02x%02x%s|r", rc.r * 255, rc.g * 255, rc.b * 255, text)
    end
    return text
end

function ns.FormatAge(ts)
    if not ts then
        return "unknown"
    end
    local delta = math.max(0, time() - ts)
    if delta < 60 then
        return tostring(delta) .. "s ago"
    elseif delta < 3600 then
        return tostring(math.floor(delta / 60)) .. "m ago"
    elseif delta < 86400 then
        return tostring(math.floor(delta / 3600)) .. "h ago"
    else
        return tostring(math.floor(delta / 86400)) .. "d ago"
    end
end

function ns.FormatExpiry(expiresAt)
    if not expiresAt or expiresAt <= 0 then
        return "Never"
    end
    local rem = expiresAt - time()
    if rem <= 0 then
        return "Expired"
    elseif rem < 3600 then
        return tostring(math.max(1, math.floor(rem / 60))) .. "m left"
    elseif rem < 86400 then
        return tostring(math.floor(rem / 3600)) .. "h left"
    else
        return tostring(math.ceil(rem / 86400)) .. "d left"
    end
end
