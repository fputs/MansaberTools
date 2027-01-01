local _, ns = ...

local Manifest = {}
ns.Manifest = Manifest

-- Static catalog of known Mansaber Tools suite addons. Allows the shared
-- Settings window and search to surface disabled or uninstalled addons clearly.
local MODULES = {
    {
        key = "core",
        name = "Core",
        addonName = "MansaberTools",
        order = 1,
        blurb = "Settings window, minimap button, Druid mana bar, cache and controller.",
        keywords = "core suite minimap settings tooltips observations cache ttl controller bindings language druid mana bar shapeshift player frame",
    },
    {
        key = "ignore",
        name = "Ignore",
        addonName = "MansaberTools_Ignore",
        order = 10,
        blurb = "Account-wide player/guild ignores, native sync, spam and recruit filters.",
        keywords = "ignore guild spam filter recruit scanner audit review native sync safeguards auto decline",
    },
    {
        key = "lfg",
        name = "LFG",
        addonName = "MansaberTools_LFG",
        order = 20,
        blurb = "Applicant whispers, private contacts, Group Finder listings and /who queue.",
        keywords = "lfg applicants screener contacts directory listings dungeon group finder whisper role travel proximity who roster seats pending invite",
    },
    {
        key = "marks",
        name = "Marks",
        addonName = "MansaberTools_Marks",
        order = 30,
        blurb = "Target and mouseover raid marking with custom sequences for gamepad.",
        keywords = "marks raid target skull cross moon square mouseover sequence controller",
    },
    {
        key = "bags",
        name = "Bags",
        addonName = "MansaberTools_Bags",
        order = 40,
        blurb = "Sectioned bag grid with search, quality borders, stack merging and sort.",
        keywords = "bags satchel inventory sections consumables crafting trade goods junk quest equipment search sort",
    },
    {
        key = "fishing",
        name = "Fishing",
        addonName = "MansaberTools_Fishing",
        order = 50,
        blurb = "One-button fishing keybind when a rod is equipped: cast and reel in.",
        keywords = "fishing rod pole cast bobber reel interact keybind controller",
    },
    {
        key = "castbar",
        name = "Cast Bar",
        addonName = "MansaberTools_CastBar",
        order = 70,
        blurb = "Compact player castbar with lag safezone, craft queue timer and Edit Mode.",
        keywords = "castbar cast bar latency lag quartz safezone crafting profession queue timer countdown edit mode pushback spark",
    },
    {
        key = "swingtimer",
        name = "Swing Timer",
        addonName = "MansaberTools_SwingTimer",
        order = 75,
        blurb = "Optional MH/OH/Ranged swing timer with queued hits, clip zone and parry-haste.",
        keywords = "swing timer melee mainhand offhand ranged hunter autoshot wand shoot clip zone heroic strike cleave maul raptor parry haste range",
    },
    {
        key = "vuhdeux",
        name = "VuhDeux",
        addonName = "MansaberTools_VuhDeux",
        order = 80,
        blurb = "Party and raid frames with click-casting, Quickbind, HoTs, buffs and debuffs.",
        keywords = "vuhdeux vd deuxdu dd healframes heal frames raid party click cast quickbind clique healbot vuhdo hot buff mark of the wild defensive shield wall ironbark debuff dispel",
    },
}

local byKey = {}
for _, m in ipairs(MODULES) do
    byKey[m.key] = m
end

function Manifest:All()
    return MODULES
end

function Manifest:Get(key)
    return byKey[key]
end

local installedCache, installedCacheAt = nil, -10

function Manifest:ScanInstalled(force)
    local now = GetTime and GetTime() or 0
    if installedCache and not force and (now - installedCacheAt) < 5 then
        return installedCache
    end

    local found = {}
    local getNum = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
    local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local count = getNum and ns.Read(getNum) or 0
    if type(count) == "number" then
        for i = 1, count do
            local name = getInfo and ns.SafeString(getInfo(i))
            if name and name:find("^MansaberTools") then
                local loaded = isLoaded and ns.Read(isLoaded, name) == true or false
                local version = getMeta and ns.SafeString(getMeta(name, "Version")) or nil
                found[name] = { name = name, loaded = loaded, version = version }
            end
        end
    end

    installedCache, installedCacheAt = found, now
    return found
end

function Manifest:IsInstalled(addonName)
    local list = self:ScanInstalled()
    return list[addonName] ~= nil
end

-- Returns: "active" | "paused" | "disabled" | "missing"
function Manifest:StatusOf(key)
    if key == "core" then
        return (ns.db and not ns.conflict) and "active" or "disabled"
    end
    if ns.IsLoaded(key) then
        return ns.Enabled(key) and "active" or "paused"
    end
    local m = byKey[key]
    local addonName = (m and m.addonName) or ("MansaberTools_" .. tostring(key))
    if self:IsInstalled(addonName) then
        return "disabled"
    end
    return "missing"
end

function Manifest:Invalidate()
    installedCache = nil
end
