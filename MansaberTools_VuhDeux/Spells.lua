local ns = MansaberTools

ns.VuhDeux = ns.VuhDeux or {}
local Spells = {}
ns.VuhDeux.Spells = Spells

-- Group-equivalent raid & utility buffs (WoW Forever).
-- Short combat buffs set skipMissing = true (no OOC missing-buff reminder) and
-- showInCombat = true (stay visible mid-fight even when long raid buffs hide in combat).
Spells.RAID_BUFFS = {
    {
        key = "motw",
        label = "Mark of the Wild",
        class = "DRUID",
        icon = 136078,
        spells = { "Mark of the Wild", "Gift of the Wild" },
        defaultOn = true,
    },
    {
        key = "innervate",
        label = "Innervate",
        class = "DRUID",
        icon = 136048,
        spells = { "Innervate" },
        defaultOn = true,
        skipMissing = true,
        showInCombat = true,
    },
    {
        key = "freedom",
        label = "Blessing of Freedom",
        class = "PALADIN",
        icon = 135968,
        spells = { "Blessing of Freedom" },
        defaultOn = true,
        skipMissing = true,
        showInCombat = true,
    },
    {
        key = "divine_intervention",
        label = "Divine Intervention",
        class = "PALADIN",
        icon = 136107,
        spells = { "Divine Intervention" },
        defaultOn = true,
        skipMissing = true,
        showInCombat = true,
    },
    {
        key = "power_infusion",
        label = "Power Infusion",
        class = "PRIEST",
        icon = 135939,
        spells = { "Power Infusion" },
        defaultOn = true,
        skipMissing = true,
        showInCombat = true,
    },
    {
        key = "fear_ward",
        label = "Fear Ward",
        class = "PRIEST",
        icon = 135903,
        spells = { "Fear Ward" },
        defaultOn = true,
        skipMissing = true,
        showInCombat = true,
    },
    {
        key = "mana_tide",
        label = "Mana Tide Totem",
        class = "SHAMAN",
        icon = 135861,
        spells = { "Mana Tide Totem" },
        defaultOn = true,
        skipMissing = true,
        showInCombat = true,
    },
    {
        key = "soulstone",
        label = "Soulstone Resurrection",
        class = "WARLOCK",
        icon = 136210,
        spells = { "Soulstone Resurrection" },
        castSpells = {
            "Create Soulstone (Minor)",
            "Create Soulstone (Lesser)",
            "Create Soulstone",
            "Create Soulstone (Greater)",
            "Create Soulstone (Major)",
        },
        defaultOn = true,
        skipMissing = true,
    },
    {
        key = "fortitude",
        label = "Power Word: Fortitude",
        class = "PRIEST",
        icon = 135987,
        spells = { "Power Word: Fortitude", "Prayer of Fortitude" },
        defaultOn = true,
    },
    {
        key = "intellect",
        label = "Arcane Intellect",
        class = "MAGE",
        icon = 135932,
        spells = { "Arcane Intellect", "Arcane Brilliance" },
        defaultOn = true,
    },
    {
        key = "spirit",
        label = "Divine Spirit",
        class = "PRIEST",
        icon = 135898,
        spells = { "Divine Spirit", "Prayer of Spirit" },
        defaultOn = false,
    },
    {
        key = "shadow",
        label = "Shadow Protection",
        class = "PRIEST",
        icon = 136121,
        spells = { "Shadow Protection", "Prayer of Shadow Protection" },
        defaultOn = false,
    },
    {
        key = "pws",
        label = "Power Word: Shield",
        class = "PRIEST",
        icon = 135940,
        spells = { "Power Word: Shield" },
        defaultOn = false,
        skipMissing = true,
        showInCombat = true,
        allowInHoTs = true,
    },
    {
        key = "thorns",
        label = "Thorns",
        class = "DRUID",
        icon = 136104,
        spells = { "Thorns" },
        defaultOn = false,
    },
    {
        key = "kings",
        label = "Blessing of Kings",
        class = "PALADIN",
        icon = 135995,
        spells = { "Blessing of Kings", "Greater Blessing of Kings" },
        defaultOn = true,
    },
    {
        key = "might",
        label = "Blessing of Might",
        class = "PALADIN",
        icon = 135906,
        spells = { "Blessing of Might", "Greater Blessing of Might" },
        defaultOn = false,
    },
    {
        key = "wisdom",
        label = "Blessing of Wisdom",
        class = "PALADIN",
        icon = 135970,
        spells = { "Blessing of Wisdom", "Greater Blessing of Wisdom" },
        defaultOn = false,
    },
    {
        key = "light",
        label = "Blessing of Light",
        class = "PALADIN",
        icon = 135944,
        spells = { "Blessing of Light", "Greater Blessing of Light" },
        defaultOn = false,
    },
    {
        key = "salvation",
        label = "Blessing of Salvation",
        class = "PALADIN",
        icon = 135967,
        spells = { "Blessing of Salvation", "Greater Blessing of Salvation" },
        defaultOn = false,
    },
    {
        key = "sanctuary",
        label = "Blessing of Sanctuary",
        class = "PALADIN",
        icon = 136051,
        spells = { "Blessing of Sanctuary", "Greater Blessing of Sanctuary" },
        defaultOn = false,
    },
    {
        key = "amplify_magic",
        label = "Amplify Magic",
        class = "MAGE",
        icon = 135907,
        spells = { "Amplify Magic" },
        defaultOn = false,
        skipMissing = true,
    },
    {
        key = "dampen_magic",
        label = "Dampen Magic",
        class = "MAGE",
        icon = 136006,
        spells = { "Dampen Magic" },
        defaultOn = false,
        skipMissing = true,
    },
    {
        key = "battle_shout",
        label = "Battle Shout",
        class = "WARRIOR",
        icon = 132333,
        spells = { "Battle Shout" },
        defaultOn = false,
    },
    {
        key = "recklessness",
        label = "Recklessness",
        class = "WARRIOR",
        icon = 132110,
        spells = { "Recklessness" },
        defaultOn = false,
        skipMissing = true,
        showInCombat = true,
    },
    {
        key = "death_wish",
        label = "Death Wish",
        class = "WARRIOR",
        icon = 136147,
        spells = { "Death Wish" },
        defaultOn = false,
        skipMissing = true,
        showInCombat = true,
    },
}

local buffGroupByKey = {}
local buffGroupBySpellLower = {}
for _, group in ipairs(Spells.RAID_BUFFS) do
    buffGroupByKey[group.key] = group
    for _, spellName in ipairs(group.spells) do
        buffGroupBySpellLower[string.lower(spellName)] = group
    end
end

function Spells.GetBuffGroup(key)
    return buffGroupByKey[key]
end

function Spells.MatchRaidBuffName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then return nil end
    return buffGroupBySpellLower[string.lower(safe)]
end

function Spells.IsKnownRaidBuffName(name)
    return Spells.MatchRaidBuffName(name) ~= nil
end

-- Known short-duration healer HoTs & shields for combat fallback and native AuraContainer
-- includeSpellIDs filtering (Classic / TBC / Forever 16001 ranks).
Spells.COMBAT_HOT_SPELLS = {
    ["renew"] = true,
    ["rejuvenation"] = true,
    ["regrowth"] = true,
    ["lifebloom"] = true,
    ["wild growth"] = true,
    ["power word: shield"] = true,
    ["abolish poison"] = true,
    ["abolish disease"] = true,
    ["prayer of mending"] = true,
    ["earth shield"] = true,
    ["riptide"] = true,
    ["sacred shield"] = true,
    ["beacon of light"] = true,
    ["inspiration"] = true,
    ["ancestral fortitude"] = true,
    ["healing way"] = true,
}

Spells.COMBAT_HOT_SPELL_IDS = {
    rejuvenation = { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299, 26981, 26982 },
    regrowth = { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858, 26980 },
    lifebloom = { 33763 },
    wild_growth = { 48438, 53248, 53249, 53251 },
    abolish_poison = { 2893 },
    renew = { 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315, 25221, 25222 },
    pws = { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901, 25217, 25218 },
    abolish_disease = { 552 },
    prayer_of_mending = { 33076, 41635 },
    inspiration = { 14893, 15357, 15359, 15362, 15363 },
    earth_shield = { 974, 32593, 32594 },
    riptide = { 61295 },
    ancestral_fortitude = { 16236, 16237, 16240 },
    healing_way = { 29203 },
    sacred_shield = { 53601, 58597 },
    beacon_of_light = { 53563 },
}

-- Builds a { [spellID] = true } lookup combining all known Classic/Forever HoT spell IDs
-- plus any learned HoT ranks from the player's live spellbook (respecting buffFlags.pws).
function Spells.BuildHoTSpellIDSet(cfg)
    local out = {}
    local pwsInBuffs = cfg and cfg.buffFlags and cfg.buffFlags.pws == true or false
    for key, ids in pairs(Spells.COMBAT_HOT_SPELL_IDS) do
        if not (key == "pws" and pwsInBuffs) then
            for i = 1, #ids do
                out[ids[i]] = true
            end
        end
    end
    if Spells.GetPlayerSpells then
        local allSpells = Spells.GetPlayerSpells(true)
        for i = 1, #allSpells do
            local entry = allSpells[i]
            local id = entry and entry.spellID
            local name = entry and entry.name
            if type(id) == "number" and id > 0 and Spells.IsKnownHoTName(name) then
                if not (pwsInBuffs and string.lower(name) == "power word: shield") then
                    out[id] = true
                end
            end
        end
    end
    return out
end

function Spells.IsKnownHoTName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then return false end
    return Spells.COMBAT_HOT_SPELLS[string.lower(safe)] == true
end

-- Short player self-buffs that should never appear in the HoTs row (e.g. 30s Paladin Seals).
Spells.EXCLUDED_HOT_SPELLS = {
    ["seal of righteousness"] = true,
    ["seal of the crusader"] = true,
    ["seal of command"] = true,
    ["seal of justice"] = true,
    ["seal of light"] = true,
    ["seal of wisdom"] = true,
    ["seal of blood"] = true,
    ["seal of vengeance"] = true,
    ["seal of the martyr"] = true,
    ["seal of corruption"] = true,
}

-- Long/permanent self-buffs and forms that should never leak into the combat HoTs row
-- if recast mid-combat when aura fields are secret.
Spells.NON_HOT_PLAYER_BUFFS = {
    ["inner fire"] = true,
    ["shadowform"] = true,
    ["touch of weakness"] = true,
    ["feedback"] = true,
    ["elune's grace"] = true,
    ["omen of clarity"] = true,
    ["clearcasting"] = true,
    ["nature's grasp"] = true,
    ["bear form"] = true,
    ["dire bear form"] = true,
    ["cat form"] = true,
    ["travel form"] = true,
    ["aquatic form"] = true,
    ["moonkin form"] = true,
    ["tree of life"] = true,
    ["lightning shield"] = true,
    ["water shield"] = true,
    ["find herbs"] = true,
    ["find minerals"] = true,
    ["find treasure"] = true,
    ["track humanoids"] = true,
    ["devotion aura"] = true,
    ["retribution aura"] = true,
    ["concentration aura"] = true,
    ["shadow resistance aura"] = true,
    ["frost resistance aura"] = true,
    ["fire resistance aura"] = true,
    ["sanctity aura"] = true,
    ["righteous fury"] = true,
}

Spells.COMBAT_HOT_CLASSES = {
    PRIEST = true,
    DRUID = true,
    SHAMAN = true,
}

function Spells.IsExcludedHoTName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then return false end
    local low = string.lower(safe)
    if Spells.EXCLUDED_HOT_SPELLS[low] then
        return true
    end
    return low:match("^seal of ") ~= nil
end

function Spells.IsKnownNonHoTBuffName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then return false end
    if Spells.IsExcludedHoTName(safe) then
        return true
    end
    return Spells.NON_HOT_PLAYER_BUFFS[string.lower(safe)] == true
end

function Spells.IsWeakenedSoulName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then return false end
    return string.lower(safe) == "weakened soul"
end

function Spells.PlayerHasCombatHoTs()
    if UnitClass then
        local _, cls = UnitClass("player")
        local safeCls = ns.SafeString(cls)
        if safeCls and Spells.COMBAT_HOT_CLASSES[safeCls] then
            return true
        end
    end
    local spellSet, spellCount = Spells.GetPlayerSpellNameSet()
    if spellCount and spellCount > 0 then
        for spellLower in pairs(Spells.COMBAT_HOT_SPELLS) do
            if spellSet[spellLower] then
                return true
            end
        end
    end
    return false
end

function Spells.PlayerCanTrackWeakenedSoul()
    if UnitClass then
        local _, cls = UnitClass("player")
        local safeCls = ns.SafeString(cls)
        if safeCls == "PRIEST" then
            return true
        end
    end
    local spellSet, spellCount = Spells.GetPlayerSpellNameSet()
    if spellCount and spellCount > 0 and spellSet["power word: shield"] then
        return true
    end
    return false
end

function Spells.ResolveSpellName(spellID)
    if spellID == nil or ns.IsSecret(spellID) or type(spellID) ~= "number" then
        return nil
    end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok then
            local safe = ns.SafeString(name)
            if safe and safe ~= "" then return safe end
        end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok then
            local safe = ns.SafeString(name)
            if safe and safe ~= "" then return safe end
        end
    end
    return nil
end

function Spells.ParseCustomBuffs(raw)
    local list = {}
    local lookup = {}
    if type(raw) ~= "string" or raw == "" then
        return list, lookup
    end
    for piece in raw:gmatch("[^,]+") do
        local clean = strtrim(piece)
        if clean ~= "" then
            local low = string.lower(clean)
            if not lookup[low] then
                lookup[low] = clean
                list[#list + 1] = {
                    key = "custom:" .. low,
                    label = clean,
                    icon = 134400,
                    spells = { clean },
                    lower = low,
                    isCustom = true,
                    showInCombat = Spells.IsKnownHoTName(clean),
                }
            end
        end
    end
    return list, lookup
end

function Spells.GetOrderedRaidBuffs(cfg)
    local saved = cfg and cfg.buffOrder
    local out, seen = {}, {}
    if type(saved) == "table" and #saved > 0 then
        for i = 1, #saved do
            local key = saved[i]
            local g = buffGroupByKey[key]
            if g and not seen[key] then
                seen[key] = true
                out[#out + 1] = g
            end
        end
    end
    for _, group in ipairs(Spells.RAID_BUFFS) do
        if not seen[group.key] then
            seen[group.key] = true
            out[#out + 1] = group
        end
    end
    return out
end

function Spells.MoveBuffTo(key, targetIndex, cfg)
    if not cfg or not buffGroupByKey[key] or type(targetIndex) ~= "number" then
        return false
    end
    local ordered = Spells.GetOrderedRaidBuffs(cfg)
    local keys = {}
    local fromIdx
    for i = 1, #ordered do
        keys[i] = ordered[i].key
        if keys[i] == key then fromIdx = i end
    end
    if not fromIdx then return false end
    local dest = math.max(1, math.min(#keys, math.floor(targetIndex)))
    if dest == fromIdx then return false end
    table.remove(keys, fromIdx)
    table.insert(keys, dest, key)
    cfg.buffOrder = keys
    return true
end

function Spells.ResetBuffOrder(cfg)
    if not cfg then return end
    cfg.buffOrder = {}
end

function Spells.GetPlayerSpellNameSet()
    local set = {}
    local count = 0
    if Spells.GetPlayerSpells then
        local list = Spells.GetPlayerSpells(false)
        for i = 1, #list do
            local name = list[i] and list[i].name
            if type(name) == "string" and name ~= "" then
                local low = string.lower(name)
                if not set[low] then
                    set[low] = true
                    count = count + 1
                end
            end
        end
    end
    return set, count
end

function Spells.CanPlayerCastBuffGroup(group, spellSet, spellCount)
    if not group then return false end
    if spellSet == nil then
        spellSet, spellCount = Spells.GetPlayerSpellNameSet()
    end
    if spellCount and spellCount > 0 then
        local candidates = group.castSpells or group.spells or {}
        for i = 1, #candidates do
            if spellSet[string.lower(candidates[i])] then
                return true
            end
        end
        return false
    end
    -- Fallback when spellbook has not populated yet: match player class.
    if group.class and UnitClass then
        local _, cls = UnitClass("player")
        local safeCls = ns.SafeString(cls)
        if safeCls and safeCls ~= "" then
            return group.class == safeCls
        end
    end
    return true
end

function Spells.GetDisplayRaidBuffs(cfg)
    local ordered = Spells.GetOrderedRaidBuffs(cfg)
    if not (cfg and cfg.onlyCastableBuffs) then
        return ordered
    end
    local spellSet, spellCount = Spells.GetPlayerSpellNameSet()
    local out = {}
    for i = 1, #ordered do
        if Spells.CanPlayerCastBuffGroup(ordered[i], spellSet, spellCount) then
            out[#out + 1] = ordered[i]
        end
    end
    return out
end

function Spells.EnableCastableBuffFlags(cfg)
    if not cfg then return end
    cfg.buffFlags = cfg.buffFlags or {}
    local spellSet, spellCount = Spells.GetPlayerSpellNameSet()
    for _, group in ipairs(Spells.RAID_BUFFS) do
        if Spells.CanPlayerCastBuffGroup(group, spellSet, spellCount) then
            cfg.buffFlags[group.key] = true
        end
    end
end

function Spells.GetWatchedBuffGroups(cfg)
    local out = {}
    local flags = (cfg and cfg.buffFlags) or {}
    local onlyCastable = cfg and cfg.onlyCastableBuffs == true
    local spellSet, spellCount
    if onlyCastable then
        spellSet, spellCount = Spells.GetPlayerSpellNameSet()
    end
    local ordered = Spells.GetOrderedRaidBuffs(cfg)
    for _, group in ipairs(ordered) do
        local castOk = (not onlyCastable) or Spells.CanPlayerCastBuffGroup(group, spellSet, spellCount)
        local enabled = flags[group.key]
        if enabled == nil then
            enabled = group.defaultOn == true
        end
        if castOk and enabled then
            out[#out + 1] = group
        end
    end
    local custom = Spells.ParseCustomBuffs(cfg and cfg.customBuffs or "")
    for i = 1, #custom do
        local cg = custom[i]
        if (not onlyCastable) or (not spellCount or spellCount == 0) or spellSet[cg.lower] then
            out[#out + 1] = cg
        end
    end
    return out
end

-- Non-secret fallback catalog for major personal and external defensives (WoW Forever).
-- Supplements Blizzard's native HELPFUL|BIG_DEFENSIVE and HELPFUL|EXTERNAL_DEFENSIVE filters.
Spells.EXTERNAL_DEFENSIVES = {
    ["blessing of protection"] = true,
    ["blessing of sacrifice"] = true,
}

Spells.PERSONAL_DEFENSIVES = {
    ["shield wall"] = true,
    ["last stand"] = true,
    ["shield block"] = true,
    ["barkskin"] = true,
    ["frenzied regeneration"] = true,
    ["divine shield"] = true,
    ["divine protection"] = true,
    ["ice block"] = true,
    ["evasion"] = true,
    ["deterrence"] = true,
    ["feint"] = true,
    ["desperate prayer"] = true,
}

-- Returns: "external" | "personal" | nil
function Spells.ClassifyDefensiveName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then return nil end
    local low = string.lower(safe)
    if Spells.EXTERNAL_DEFENSIVES[low] then return "external" end
    if Spells.PERSONAL_DEFENSIVES[low] then return "personal" end
    return nil
end

Spells.DISPEL_COLORS = {
    Magic = { 0.20, 0.60, 1.00 },
    Curse = { 0.68, 0.28, 1.00 },
    Disease = { 0.65, 0.44, 0.16 },
    Poison = { 0.16, 0.78, 0.24 },
    Bleed = { 0.88, 0.20, 0.24 },
    none = { 0.85, 0.22, 0.22 },
}

function Spells.GetDispelColor(dispelName)
    local safe = ns.SafeString(dispelName)
    if safe and Spells.DISPEL_COLORS[safe] then
        return Spells.DISPEL_COLORS[safe]
    end
    if safe and DebuffTypeColor and DebuffTypeColor[safe] then
        local c = DebuffTypeColor[safe]
        if type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number" then
            return { c.r, c.g, c.b }
        end
    end
    return Spells.DISPEL_COLORS.none
end

-- Dispel capabilities by learned spell (WoW Forever), with class fallback
-- when the spellbook has not populated yet.
local DISPEL_SPELL_TYPES = {
    ["remove curse"] = { Curse = true },
    ["remove lesser curse"] = { Curse = true },
    ["cure poison"] = { Poison = true },
    ["abolish poison"] = { Poison = true },
    ["dispel magic"] = { Magic = true },
    ["cure disease"] = { Disease = true },
    ["abolish disease"] = { Disease = true },
    ["cleanse"] = { Magic = true, Poison = true, Disease = true },
    ["purify"] = { Poison = true, Disease = true },
}

local CLASS_DISPEL_FALLBACK = {
    DRUID = { Curse = true, Poison = true },
    PRIEST = { Magic = true, Disease = true },
    PALADIN = { Magic = true, Poison = true, Disease = true },
    SHAMAN = { Poison = true, Disease = true },
    MAGE = { Curse = true },
}

local cachedDispelTypes = nil
local cachedDispelHasAny = nil

function Spells.InvalidateDispelCache()
    cachedDispelTypes = nil
    cachedDispelHasAny = nil
end

function Spells.GetPlayerDispelTypes()
    if cachedDispelTypes then
        return cachedDispelTypes, cachedDispelHasAny
    end

    local classFile = nil
    if UnitClass then
        local _, cls = UnitClass("player")
        classFile = ns.SafeString(cls)
    end

    local types = {}
    local spellSet, spellCount = Spells.GetPlayerSpellNameSet()
    if spellCount and spellCount > 0 then
        for spellLower, grants in pairs(DISPEL_SPELL_TYPES) do
            if spellSet[spellLower] then
                for dtype in pairs(grants) do
                    types[dtype] = true
                end
            end
        end
    elseif classFile and CLASS_DISPEL_FALLBACK[classFile] then
        for dtype in pairs(CLASS_DISPEL_FALLBACK[classFile]) do
            types[dtype] = true
        end
    end

    local hasAny = next(types) ~= nil
    cachedDispelTypes = types
    cachedDispelHasAny = hasAny
    return types, hasAny
end

function Spells.CanPlayerDispelType(dispelName)
    local safe = ns.SafeString(dispelName)
    if not safe or safe == "" then return false end
    local types = Spells.GetPlayerDispelTypes()
    return types[safe] == true
end

function Spells.PlayerHasAnyDispel()
    local _, hasAny = Spells.GetPlayerDispelTypes()
    return hasAny == true
end

-- Class healing spell suggestions shown in Settings as quick-reference hints only (WoW Forever).
Spells.CLASS_HINTS = {
    DRUID = "Rejuvenation, Regrowth, Healing Touch, Swiftmend, Remove Curse, Abolish Poison, Mark of the Wild, Innervate, Thorns",
    PRIEST = "Renew, Flash Heal, Greater Heal, Power Word: Shield, Dispel Magic, Abolish Disease, Power Word: Fortitude, Fear Ward, Power Infusion",
    PALADIN = "Flash of Light, Holy Light, Holy Shock, Cleanse, Blessing of Protection, Blessing of Freedom, Blessing of Sacrifice, Blessing of Kings",
    SHAMAN = "Healing Wave, Lesser Healing Wave, Chain Heal, Cure Poison, Cure Disease",
}

local SKIP_NON_CAST_SPELLS = {
    ["attack"] = true,
    ["auto shot"] = true,
    ["shoot"] = true,
    ["throw"] = true,
    ["dodge"] = true,
    ["parry"] = true,
    ["block"] = true,
    ["dual wield"] = true,
}

local function parseRankInfo(subName)
    local clean = ns.SafeString(subName)
    if not clean or clean == "" then
        return nil, nil
    end
    local low = string.lower(clean)
    if low:find("passive", 1, true) then
        return nil, "passive"
    end
    -- Only treat actual rank subtexts (e.g. "Rank 4") as downrankable suffixes,
    -- never "Shapeshift", "Racial", or profession descriptors.
    if low:find("rank", 1, true) then
        local num = tonumber(clean:match("(%d+)"))
        if num then
            return num, clean
        end
    end
    return nil, nil
end

local function resolveSpellSubtext(spellID, fallbackSub)
    local clean = ns.SafeString(fallbackSub)
    if clean and clean ~= "" then return clean end
    if spellID then
        if C_Spell and C_Spell.GetSpellSubtext then
            local ok, sub = pcall(C_Spell.GetSpellSubtext, spellID)
            if ok then
                local s = ns.SafeString(sub)
                if s and s ~= "" then return s end
            end
        end
        if GetSpellSubtext then
            local ok, sub = pcall(GetSpellSubtext, spellID)
            if ok then
                local s = ns.SafeString(sub)
                if s and s ~= "" then return s end
            end
        end
    end
    return ""
end

local function resolveSpellIcon(iconID, spellID, name)
    if iconID ~= nil and not ns.IsSecret(iconID) then
        return iconID
    end
    if spellID and C_Spell and C_Spell.GetSpellTexture then
        local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
        if ok and tex ~= nil and not ns.IsSecret(tex) then return tex end
    end
    if spellID and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and info.iconID ~= nil and not ns.IsSecret(info.iconID) then
            return info.iconID
        end
    end
    if GetSpellTexture then
        local ok, tex = pcall(GetSpellTexture, spellID or name)
        if ok and tex ~= nil and not ns.IsSecret(tex) then return tex end
    end
    return 134400
end

local function scanModernSpellBook()
    if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo) then
        return nil
    end
    local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
    local spellType = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
    local okN, numLines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
    if not okN or type(numLines) ~= "number" or numLines <= 0 then
        return {}
    end

    local raw = {}
    for lineIdx = 1, numLines do
        local okL, line = pcall(C_SpellBook.GetSpellBookSkillLineInfo, lineIdx)
        if okL and type(line) == "table"
            and not line.isGuild
            and not line.shouldHide
            and (line.offSpecID == nil or line.offSpecID == 0) then
            local tabName = ns.SafeString(line.name) or "Spells"
            local offset = tonumber(line.itemIndexOffset) or 0
            local count = tonumber(line.numSpellBookItems) or 0
            for i = 1, count do
                local slot = offset + i
                local okI, info = pcall(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                if okI and type(info) == "table" and not info.isOffSpec then
                    local isSpell = (info.itemType == nil) or (info.itemType == spellType) or (info.itemType == "SPELL")
                    local isPassive = info.isPassive == true
                    if not isPassive and C_SpellBook.IsSpellBookItemPassive then
                        local okP, p = pcall(C_SpellBook.IsSpellBookItemPassive, slot, bank)
                        if okP and p == true then isPassive = true end
                    end
                    if isSpell and not isPassive then
                        local sName, sSub = nil, nil
                        if C_SpellBook.GetSpellBookItemName then
                            local okNm, n, sub = pcall(C_SpellBook.GetSpellBookItemName, slot, bank)
                            if okNm then
                                sName = ns.SafeString(n)
                                sSub = ns.SafeString(sub)
                            end
                        end
                        sName = sName or ns.SafeString(info.name)
                        local spellID = (not ns.IsSecret(info.spellID) and type(info.spellID) == "number" and info.spellID)
                            or (not ns.IsSecret(info.actionID) and type(info.actionID) == "number" and info.actionID)
                            or nil
                        sSub = resolveSpellSubtext(spellID, sSub or info.subName)
                        if sName and sName ~= "" then
                            local tex = info.iconID
                            if tex == nil and C_SpellBook.GetSpellBookItemTexture then
                                local okT, t = pcall(C_SpellBook.GetSpellBookItemTexture, slot, bank)
                                if okT then tex = t end
                            end
                            raw[#raw + 1] = {
                                name = sName,
                                subName = sSub,
                                icon = resolveSpellIcon(tex, spellID, sName),
                                spellID = spellID,
                                slot = slot,
                                tabName = tabName,
                                tabIndex = lineIdx,
                                order = #raw + 1,
                            }
                        end
                    end
                end
            end
        end
    end
    return raw
end

local function scanLegacySpellBook()
    if not (GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName) then
        return {}
    end
    local book = BOOKTYPE_SPELL or "spell"
    local okN, numTabs = pcall(GetNumSpellTabs)
    if not okN or type(numTabs) ~= "number" or numTabs <= 0 then
        return {}
    end

    local raw = {}
    for tabIdx = 1, numTabs do
        local okT, tabName, _, offset, numSlots, _, offSpecID = pcall(GetSpellTabInfo, tabIdx)
        if okT and tabName and (offSpecID == nil or offSpecID == 0) then
            local safeTab = ns.SafeString(tabName) or "Spells"
            local start = tonumber(offset) or 0
            local count = tonumber(numSlots) or 0
            for i = 1, count do
                local slot = start + i
                local skillType, spellID = "SPELL", nil
                if GetSpellBookItemInfo then
                    local okI, st, sid = pcall(GetSpellBookItemInfo, slot, book)
                    if okI then
                        skillType = st
                        if type(sid) == "number" and not ns.IsSecret(sid) then
                            spellID = sid
                        end
                    end
                end
                if skillType == "SPELL" then
                    local isPassive = false
                    if IsPassiveSpell then
                        local okP, p = pcall(IsPassiveSpell, slot, book)
                        if okP and p == true then isPassive = true end
                    end
                    if not isPassive then
                        local okNm, sName, sSub = pcall(GetSpellBookItemName, slot, book)
                        if okNm then
                            local cleanName = ns.SafeString(sName)
                            local cleanSub = resolveSpellSubtext(spellID, sSub)
                            if cleanName and cleanName ~= "" then
                                local tex = nil
                                if GetSpellBookItemTexture then
                                    local okTex, t = pcall(GetSpellBookItemTexture, slot, book)
                                    if okTex then tex = t end
                                end
                                raw[#raw + 1] = {
                                    name = cleanName,
                                    subName = cleanSub,
                                    icon = resolveSpellIcon(tex, spellID, cleanName),
                                    spellID = spellID,
                                    slot = slot,
                                    tabName = safeTab,
                                    tabIndex = tabIdx,
                                    order = #raw + 1,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    return raw
end

-- Scan castable player spells for Clique-style Quickbind.
-- showAllRanks == false: one entry per spell using bare spell name (always casts highest learned rank).
-- showAllRanks == true:  every individual learned rank using "SpellName(Rank X)" (and bare name for unranked spells).
function Spells.GetPlayerSpells(showAllRanks)
    local raw = scanModernSpellBook()
    if not raw or #raw == 0 then
        raw = scanLegacySpellBook()
    end

    local tabSeen = {}
    local tabs = { "All" }

    local filtered = {}
    for i = 1, #raw do
        local entry = raw[i]
        local lowName = string.lower(entry.name)
        local rankNum, rankLabel = parseRankInfo(entry.subName)
        if not SKIP_NON_CAST_SPELLS[lowName] and rankLabel ~= "passive" then
            entry.lowName = lowName
            entry.rankNum = rankNum
            entry.rankLabel = rankLabel
            filtered[#filtered + 1] = entry
            if not tabSeen[entry.tabName] then
                tabSeen[entry.tabName] = true
                tabs[#tabs + 1] = entry.tabName
            end
        end
    end

    local out = {}
    if showAllRanks then
        local seenKey = {}
        for i = 1, #filtered do
            local e = filtered[i]
            local castValue = e.rankLabel and (e.name .. "(" .. e.rankLabel .. ")") or e.name
            local dedupeKey = string.lower(castValue)
            if not seenKey[dedupeKey] then
                seenKey[dedupeKey] = true
                out[#out + 1] = {
                    name = e.name,
                    castValue = castValue,
                    rankNum = e.rankNum,
                    rankLabel = e.rankLabel,
                    displaySub = e.rankLabel or e.tabName,
                    bindDisplay = e.rankLabel and (e.name .. " (" .. e.rankLabel .. ")") or e.name,
                    icon = e.icon,
                    spellID = e.spellID,
                    slot = e.slot,
                    tabName = e.tabName,
                    tabIndex = e.tabIndex,
                    order = e.order,
                }
            end
        end
        table.sort(out, function(a, b)
            if a.tabIndex ~= b.tabIndex then return a.tabIndex < b.tabIndex end
            if a.name ~= b.name then return a.name < b.name end
            local ra = a.rankNum or 0
            local rb = b.rankNum or 0
            if ra ~= rb then return ra < rb end
            return a.order < b.order
        end)
    else
        local byName = {}
        for i = 1, #filtered do
            local e = filtered[i]
            local existing = byName[e.lowName]
            if not existing then
                local item = {
                    name = e.name,
                    castValue = e.name,
                    maxRank = e.rankNum,
                    icon = e.icon,
                    spellID = e.spellID,
                    slot = e.slot,
                    tabName = e.tabName,
                    tabIndex = e.tabIndex,
                    order = e.order,
                }
                byName[e.lowName] = item
                out[#out + 1] = item
            else
                -- Keep highest rank's icon/spellID/maxRank while always binding bare spell name
                if e.rankNum and (not existing.maxRank or e.rankNum > existing.maxRank) then
                    existing.maxRank = e.rankNum
                    existing.icon = e.icon
                    existing.spellID = e.spellID
                    existing.slot = e.slot
                end
            end
        end
        for i = 1, #out do
            local item = out[i]
            if item.maxRank then
                item.displaySub = "Always highest (Rank " .. tostring(item.maxRank) .. ")"
                item.bindDisplay = item.name .. " (Always highest rank)"
            else
                item.displaySub = item.tabName
                item.bindDisplay = item.name
            end
        end
        table.sort(out, function(a, b)
            if a.tabIndex ~= b.tabIndex then return a.tabIndex < b.tabIndex end
            if a.name ~= b.name then return a.name < b.name end
            return a.order < b.order
        end)
    end

    return out, tabs
end
