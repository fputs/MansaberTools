local ns = MansaberTools
local Scanner = ns.Bags.Scanner

local Filters = {
    _rules = {},
    _order = {},
    _sectionOrder = {},
    _subtypeParent = {},
}
ns.Bags.Filters = Filters

local L = {
    RECENT      = "Recent",
    FREE_SPACE  = "Free Space",
    JUNK        = "Junk",
    KEYS        = "Keys",
    QUEST       = "Quest",
    PROFESSIONS = "Professions",
    CAMP        = "Camp Supplies",
    EQUIPMENT   = "Equipment",
    ARMOR       = "Armor",
    WEAPONS     = "Weapons",
    JEWELRY     = "Jewelry",
    AMMO        = "Ammunition",
    CONSUMABLE  = "Consumable",
    TRADE_GOODS = "Trade Goods",
    REAGENT     = "Reagents",
    CONTAINER   = "Containers",
    RECIPE      = "Recipes",
    MISC        = "Miscellaneous",
}
Filters.LABELS = L

-- Default display order (index 1 appears at the very top of the bag window)
Filters.DEFAULT_SECTION_ORDER = {
    L.RECENT,
    L.QUEST,
    L.PROFESSIONS,
    L.CAMP,
    L.TRADE_GOODS,
    L.REAGENT,
    L.WEAPONS,
    L.AMMO,
    L.ARMOR,
    L.EQUIPMENT,
    L.JEWELRY,
    L.RECIPE,
    L.CONTAINER,
    L.CONSUMABLE,
    L.MISC,
    L.JUNK,
    L.KEYS,
    L.FREE_SPACE,
}

Filters._builtinSections = {}
for _, secName in ipairs(Filters.DEFAULT_SECTION_ORDER) do
    Filters._builtinSections[secName] = true
end

function Filters:SetSectionOrder(name, weight)
    self._sectionOrder[name] = weight
end

-- Default display weights (higher appears nearer the top of the bag window)
Filters:SetSectionOrder(L.RECENT, 100)
Filters:SetSectionOrder(L.QUEST, 30)
Filters:SetSectionOrder(L.PROFESSIONS, 25)
Filters:SetSectionOrder(L.CAMP, 24)
Filters:SetSectionOrder(L.TRADE_GOODS, 20)
Filters:SetSectionOrder(L.REAGENT, 18)
Filters:SetSectionOrder(L.WEAPONS, 12)
Filters:SetSectionOrder(L.AMMO, 11.5)
Filters:SetSectionOrder(L.ARMOR, 11)
Filters:SetSectionOrder(L.EQUIPMENT, 10)
Filters:SetSectionOrder(L.JEWELRY, 9)
Filters:SetSectionOrder(L.RECIPE, 5)
Filters:SetSectionOrder(L.CONTAINER, 0)
Filters:SetSectionOrder(L.CONSUMABLE, -10)
Filters:SetSectionOrder(L.MISC, -20)
Filters:SetSectionOrder(L.JUNK, -40)
Filters:SetSectionOrder(L.KEYS, -50)
Filters:SetSectionOrder(L.FREE_SPACE, -100)

-- Returns a complete, de-duplicated section order array starting from saved
-- user overrides, followed by any missing defaults and optional dynamic names.
function Filters:GetSectionOrderList(cfg, extras)
    cfg = cfg or (ns.db and ns.db.bags)
    local saved = cfg and cfg.sectionOrder
    local list, seen = {}, {}
    local function add(name)
        if type(name) == "string" and name ~= "" and not seen[name] then
            seen[name] = true
            list[#list + 1] = name
        end
    end
    if type(saved) == "table" and #saved > 0 then
        for i = 1, #saved do add(saved[i]) end
    end
    for i = 1, #self.DEFAULT_SECTION_ORDER do
        add(self.DEFAULT_SECTION_ORDER[i])
    end
    if type(extras) == "table" then
        for i = 1, #extras do add(extras[i]) end
    end
    return list
end

function Filters:SectionOrder(name, cfg)
    cfg = cfg or (ns.db and ns.db.bags)
    local saved = cfg and cfg.sectionOrder
    if type(saved) == "table" and #saved > 0 then
        for i = 1, #saved do
            if saved[i] == name then
                return 1000 - i
            end
        end
        local parent = self._subtypeParent[name]
        if parent then
            return self:SectionOrder(parent, cfg) - 0.5
        end
        -- Built-in sections not explicitly listed yet still follow their default order
        -- relative to any remaining entries.
        for i = 1, #self.DEFAULT_SECTION_ORDER do
            if self.DEFAULT_SECTION_ORDER[i] == name then
                return 500 - i
            end
        end
        return 0
    end
    local parent = self._subtypeParent[name]
    if parent then
        return self:SectionOrder(parent, cfg) - 0.5
    end
    return self._sectionOrder[name] or 0
end

function Filters:MoveSectionTo(name, targetIndex, cfg, extras)
    cfg = cfg or (ns.db and ns.db.bags)
    if not cfg or type(name) ~= "string" or name == "" or type(targetIndex) ~= "number" then
        return false
    end
    local list = self:GetSectionOrderList(cfg, extras)
    local idx
    for i = 1, #list do
        if list[i] == name then idx = i; break end
    end
    if not idx then return false end

    local dest = math.max(1, math.min(#list, math.floor(targetIndex)))
    if dest == idx then return false end

    table.remove(list, idx)
    table.insert(list, dest, name)
    cfg.sectionOrder = list
    return true
end

function Filters:MoveSection(name, direction, cfg, extras)
    cfg = cfg or (ns.db and ns.db.bags)
    if not cfg or type(name) ~= "string" or name == "" then return false end
    local list = self:GetSectionOrderList(cfg, extras)
    local idx
    for i = 1, #list do
        if list[i] == name then idx = i; break end
    end
    if not idx then return false end

    local target
    if direction == "up" and idx > 1 then
        target = idx - 1
    elseif direction == "down" and idx < #list then
        target = idx + 1
    elseif direction == "top" and idx > 1 then
        target = 1
    elseif direction == "bottom" and idx < #list then
        target = #list
    else
        return false
    end

    return self:MoveSectionTo(name, target, cfg, extras)
end

function Filters:ResetSectionOrder(cfg)
    cfg = cfg or (ns.db and ns.db.bags)
    if not cfg then return end
    cfg.sectionOrder = {}
end

local function rebuildRuleOrder()
    local list = {}
    for id in pairs(Filters._rules) do list[#list + 1] = id end
    table.sort(list, function(a, b)
        local ra, rb = Filters._rules[a], Filters._rules[b]
        if ra.priority ~= rb.priority then return ra.priority > rb.priority end
        return a < b
    end)
    Filters._order = list
end

function Filters:Register(id, priority, fn, meta)
    self._rules[id] = {
        id = id,
        priority = priority or 50,
        fn = fn,
        meta = meta or {},
    }
    rebuildRuleOrder()
end

function Filters:IsEnabled(id, cfg)
    local f = cfg and cfg.filters
    if f and f[id] ~= nil then
        return f[id] == true
    end
    local rule = self._rules[id]
    if rule and rule.meta and rule.meta.default ~= nil then
        return rule.meta.default == true
    end
    return true
end

function Filters:Classify(slotData, cfg)
    if not slotData then return L.MISC end
    if slotData.empty then return L.FREE_SPACE end
    for i = 1, #self._order do
        local id = self._order[i]
        local rule = self._rules[id]
        if self:IsEnabled(id, cfg) then
            local section = rule.fn(slotData, cfg)
            if section then return section end
        end
    end
    return L.MISC
end

function Filters:CompareSections(a, b, cfg)
    local oa, ob = self:SectionOrder(a, cfg), self:SectionOrder(b, cfg)
    if oa ~= ob then return oa > ob end
    return a < b
end

function Filters.SortItems(items)
    table.sort(items, function(a, b)
        local qa, qb = a.quality or 0, b.quality or 0
        if qa ~= qb then return qa > qb end
        local la, lb = a.itemLevel or 0, b.itemLevel or 0
        if la ~= lb then return la > lb end
        local na, nb = (a.name or ""):lower(), (b.name or ""):lower()
        if na ~= nb then return na < nb end
        local ca, cb = a.count or 1, b.count or 1
        if ca ~= cb then return ca > cb end
        if a.bag ~= b.bag then return (a.bag or 0) < (b.bag or 0) end
        return (a.slot or 0) < (b.slot or 0)
    end)
end

-- === [99] Keyring, [98] Profession Bag, [97] Specialty Bags ===

Filters:Register("keyring", 99, function(slotData)
    if Scanner:IsKeyring(slotData.bag) then
        return L.KEYS
    end
end)

Filters:Register("reagentbag", 98, function(slotData)
    if Scanner:IsReagentBag(slotData.bag) then
        return Scanner:GetBagName(slotData.bag)
    end
end)

Filters:Register("specialtybag", 97, function(slotData)
    if Scanner:IsSpecialtyBag(slotData.bag) then
        return Scanner:GetBagName(slotData.bag)
    end
end)

-- === [95] Recent Items ===

Filters:Register("recent", 95, function(slotData, cfg)
    if cfg and cfg.recentEnabled == false then return nil end
    local minutes = (cfg and cfg.recentMinutes) or 30
    if Scanner:IsRecent(slotData.itemId, minutes * 60) then
        return L.RECENT
    end
end)

-- === [85] Junk ===

Filters:Register("junk", 85, function(slotData)
    if slotData.quality == 0 then
        return L.JUNK
    end
end)

-- === [75] Quest ===

Filters:Register("quest", 75, function(slotData)
    if slotData.isQuestItem == true or tonumber(slotData.classID) == 12 then
        return L.QUEST
    end
    local cls = slotData.class
    if cls and cls:lower() == "quest" then
        return L.QUEST
    end
end)

-- === [70] Professions (Tools) ===

local TOOL_IDS = {
    [7005] = true,  -- Skinning Knife
    [2901] = true,  -- Mining Pick
    [5956] = true,  -- Blacksmith Hammer
    [6218] = true,  -- Runed Copper Rod
    [6339] = true,  -- Runed Silver Rod
    [11130] = true, -- Runed Golden Rod
    [11145] = true, -- Runed Truesilver Rod
    [16207] = true, -- Runed Arcanite Rod
    [6219] = true,  -- Arclight Spanner
    [10498] = true, -- Gyromatic Micro-Adjustor
    [6256] = true,  -- Fishing Pole
    [6365] = true,  -- Strong Fishing Pole
    [6366] = true,  -- Darkwood Fishing Pole
    [6367] = true,  -- Big Iron Fishing Pole
    [12225] = true, -- Blump Family Fishing Pole
    [19022] = true, -- Nat Pagle's Extreme Angler FC-5000
    [19970] = true, -- Arcanite Fishing Pole
    [5060] = true,  -- Thieves' Tools
    [4471] = true,  -- Flint and Tinder
    [9149] = true,  -- Philosopher's Stone
    [15846] = true, -- Salt Shaker
}

local TOOL_NAMES = {
    "skinning knife", "mining pick", "blacksmith hammer", "fishing pole",
    "arclight spanner", "micro-adjustor", "thieves' tools", "flint and tinder",
    "philosopher's stone", "salt shaker",
}

local toolCache = {}

function Filters.IsProfessionTool(slotData)
    local id = slotData and slotData.itemId
    if not id then return false end
    if TOOL_IDS[id] then return true end
    if toolCache[id] ~= nil then return toolCache[id] end
    if not slotData.name or slotData.incomplete then return false end
    local lower = slotData.name:lower()
    local hit = lower:find("^runed .+ rod$") ~= nil
    if not hit then
        for _, w in ipairs(TOOL_NAMES) do
            if lower:find(w, 1, true) then hit = true; break end
        end
    end
    toolCache[id] = hit
    return hit
end

Filters:Register("professions", 70, function(slotData)
    if Filters.IsProfessionTool(slotData) then
        return L.PROFESSIONS
    end
end)

-- === [65] Camp Supplies (WoW Forever, opt-in) ===

local CAMP_RANGES = {
    { 279938, 279990, 0 },  -- Camp kits & stations
    { 273085, 273124, 9 },  -- Station blueprints
    { 273141, 273141, 9 },  -- Blueprint: Fishing Rack
    { 273125, 273131, 15 }, -- Station power components
    { 268415, 268418, 7 },  -- Greenhouse herb seeds
}

function Filters.IsCampSupply(slotData)
    local id = slotData and tonumber(slotData.itemId)
    if not id then return false end
    for _, r in ipairs(CAMP_RANGES) do
        if id >= r[1] and id <= r[2] then
            local cls = tonumber(slotData.classID)
            return cls == nil or cls == r[3]
        end
    end
    return false
end

Filters:Register("campsupplies", 65, function(slotData)
    if Filters.IsCampSupply(slotData) then
        return L.CAMP
    end
end, { default = false })

-- === [60] Equipment ===

local JEWELRY_SLOTS = {
    INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true,
}

local WEAPON_SLOTS = {
    INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true,
    INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
    INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true,
}

local function equipmentKind(slotData)
    local slot = slotData.equipSlot
    if slot == "INVTYPE_AMMO" or slotData.classID == 6 then return L.AMMO end
    if JEWELRY_SLOTS[slot] then return L.JEWELRY end
    if WEAPON_SLOTS[slot] or slotData.classID == 2 then return L.WEAPONS end
    return L.ARMOR
end

Filters:Register("equipment", 60, function(slotData, cfg)
    if Scanner.IsEquippable(slotData) then
        if cfg and cfg.filters and cfg.filters.equipmentSplit then
            return equipmentKind(slotData)
        end
        return L.EQUIPMENT
    end
end)

-- === [10] Item Category Fallback (+ Optional Subtype Splits) ===

local CLASS_TO_SECTION = {
    ["consumable"]    = L.CONSUMABLE,
    ["trade goods"]   = L.TRADE_GOODS,
    ["tradeskill"]    = L.TRADE_GOODS,
    ["reagent"]       = L.REAGENT,
    ["projectile"]    = L.AMMO,
    ["quiver"]        = L.AMMO,
    ["container"]     = L.CONTAINER,
    ["recipe"]        = L.RECIPE,
    ["miscellaneous"] = L.MISC,
}

local SPLIT_FLAG = {
    [L.CONSUMABLE]  = "consumableSplit",
    [L.TRADE_GOODS] = "tradeGoodsSplit",
}

local GENERIC_SUBCLASS = {
    [0] = { [8] = true },
    [7] = { [0] = true, [11] = true },
}

local VAGUE_SUB = {
    consumable = true, consumables = true,
    ["trade goods"] = true, tradeskill = true,
    other = true, miscellaneous = true,
}

local function subtypeSection(slotData, parent)
    local sub = slotData.subclass
    if type(sub) ~= "string" or sub == "" then return nil end
    local low = sub:lower()
    if VAGUE_SUB[low] or low == (slotData.class or ""):lower() or low == parent:lower() then return nil end
    if low:find("obsolete", 1, true) then return nil end
    local cls, subID = tonumber(slotData.classID), tonumber(slotData.subclassID)
    if cls and subID and GENERIC_SUBCLASS[cls] and GENERIC_SUBCLASS[cls][subID] then return nil end
    if Filters._builtinSections[sub] and not Filters._subtypeParent[sub] then return nil end
    return sub
end

Filters:Register("itemcategory", 10, function(slotData, cfg)
    local cls = slotData.class
    if not cls or cls == "" then return L.MISC end
    local low = cls:lower()
    -- If the dedicated Quest section is disabled, fold Quest items into Miscellaneous
    -- rather than recreating a "Quest" section via the raw class name fallback.
    if low == "quest" or tonumber(slotData.classID) == 12 then
        return L.MISC
    end
    local section = CLASS_TO_SECTION[low]
    if section then
        local splitFlag = SPLIT_FLAG[section]
        if splitFlag and cfg and cfg.filters and cfg.filters[splitFlag] then
            local sub = subtypeSection(slotData, section)
            if sub then
                if not Filters._subtypeParent[sub] then
                    Filters._subtypeParent[sub] = section
                end
                return sub
            end
        end
        return section
    end
    return cls
end)
