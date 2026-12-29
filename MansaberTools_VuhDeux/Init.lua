local addonName = ...
local ns = MansaberTools
local DB = ns.Database

local VD = ns.VuhDeux
local Spells = VD.Spells
local ClickCast = VD.ClickCast
local Frames = VD.Frames
local SettingsUI = VD.SettingsUI

local defaultBuffFlags = {}
for _, group in ipairs(Spells.RAID_BUFFS) do
    defaultBuffFlags[group.key] = group.defaultOn == true
end

local vuhdeuxDefaults = {
    vuhdeux = {
        showSolo = false,
        hideBlizzardFrames = true,
        tooltipMode = "ooc",
        clickOn = "auto",
        showAllSpellRanks = false,
        partyWidth = 120,
        partyHeight = 46,
        raidWidth = 92,
        raidHeight = 38,
        spacing = 4,
        raidLayout = "columns",
        raidGrowDir = "right",
        barColorMode = "class",
        powerBarMode = "healers",
        showRoleIcon = true,
        showRaidMarks = true,
        showHealPrediction = true,
        outOfRangeAlpha = 0.45,
        showHoTs = true,
        maxHoTs = 4,
        hotIconSize = 16,
        showHoTCountdown = true,
        showBuffs = true,
        hideBuffsInCombat = true,
        onlyCastableBuffs = false,
        buffDisplayMode = "active",
        buffFlags = defaultBuffFlags,
        buffOrder = {},
        customBuffs = "",
        showDefensives = true,
        defIconSize = 22,
        debuffMode = "dispellable",
        maxDebuffs = 3,
        debuffIconSize = 16,
        dispelHighlight = true,
        profiles = {},
    },
    ui = {
        vuhdeux = {
            point = "CENTER",
            relativePoint = "CENTER",
            x = 0,
            y = -160,
        },
    },
}

local VALID_TOOLTIP_MODES = { ooc = true, always = true, never = true }
local VALID_CLICK_ON = { auto = true, down = true, up = true }
local VALID_RAID_LAYOUT = { columns = true, rows = true }
local VALID_GROW_DIRS = { right = true, left = true }
local VALID_BAR_COLORS = { class = true, gradient = true }
local VALID_POWER_MODES = { healers = true, all = true, off = true }
local VALID_BUFF_MODES = { active = true, missing = true }
local VALID_DEBUFF_MODES = { off = true, dispellable = true, all = true }

local function validateVuhDeux(db)
    -- Seamless migration from pre-rename DeuxDu / HealFrames SavedVariables
    if db.vuhdeux == nil then
        if type(db.deuxdu) == "table" then
            db.vuhdeux = db.deuxdu
            db.deuxdu = nil
        elseif type(db.healframes) == "table" then
            db.vuhdeux = db.healframes
            db.healframes = nil
        end
    end
    if db.ui and db.ui.vuhdeux == nil then
        if type(db.ui.deuxdu) == "table" then
            db.ui.vuhdeux = db.ui.deuxdu
            db.ui.deuxdu = nil
        elseif type(db.ui.healframes) == "table" then
            db.ui.vuhdeux = db.ui.healframes
            db.ui.healframes = nil
        end
    end

    DB.ApplyDefaults(db, vuhdeuxDefaults)
    local c = db.vuhdeux
    assert(type(c.showSolo) == "boolean")
    assert(type(c.hideBlizzardFrames) == "boolean")
    assert(VALID_TOOLTIP_MODES[c.tooltipMode], "Invalid vuhdeux tooltipMode")
    assert(VALID_CLICK_ON[c.clickOn], "Invalid vuhdeux clickOn")
    assert(type(c.showAllSpellRanks) == "boolean")
    assert(type(c.partyWidth) == "number" and c.partyWidth >= 80 and c.partyWidth <= 220, "Invalid partyWidth")
    assert(type(c.partyHeight) == "number" and c.partyHeight >= 28 and c.partyHeight <= 80, "Invalid partyHeight")
    assert(type(c.raidWidth) == "number" and c.raidWidth >= 60 and c.raidWidth <= 180, "Invalid raidWidth")
    assert(type(c.raidHeight) == "number" and c.raidHeight >= 24 and c.raidHeight <= 70, "Invalid raidHeight")
    assert(type(c.spacing) == "number" and c.spacing >= 0 and c.spacing <= 16, "Invalid spacing")
    assert(VALID_RAID_LAYOUT[c.raidLayout], "Invalid raidLayout")
    assert(VALID_GROW_DIRS[c.raidGrowDir], "Invalid raidGrowDir")
    assert(VALID_BAR_COLORS[c.barColorMode], "Invalid barColorMode")
    assert(VALID_POWER_MODES[c.powerBarMode], "Invalid powerBarMode")
    assert(type(c.showRoleIcon) == "boolean")
    assert(type(c.showRaidMarks) == "boolean")
    assert(type(c.showHealPrediction) == "boolean")
    assert(type(c.outOfRangeAlpha) == "number" and c.outOfRangeAlpha >= 0.20 and c.outOfRangeAlpha <= 1.0, "Invalid outOfRangeAlpha")
    assert(type(c.showHoTs) == "boolean")
    assert(type(c.maxHoTs) == "number" and c.maxHoTs >= 1 and c.maxHoTs <= 4, "Invalid maxHoTs")
    assert(type(c.hotIconSize) == "number" and c.hotIconSize >= 12 and c.hotIconSize <= 24, "Invalid hotIconSize")
    assert(type(c.showHoTCountdown) == "boolean")
    assert(type(c.showBuffs) == "boolean")
    assert(type(c.hideBuffsInCombat) == "boolean")
    assert(type(c.onlyCastableBuffs) == "boolean")
    assert(VALID_BUFF_MODES[c.buffDisplayMode], "Invalid buffDisplayMode")
    assert(type(c.buffFlags) == "table")
    for k, v in pairs(c.buffFlags) do
        assert(type(k) == "string" and type(v) == "boolean")
    end
    assert(type(c.buffOrder) == "table")
    for i = 1, #c.buffOrder do
        assert(type(c.buffOrder[i]) == "string" and c.buffOrder[i] ~= "")
    end
    assert(type(c.customBuffs) == "string")
    assert(type(c.showDefensives) == "boolean")
    assert(type(c.defIconSize) == "number" and c.defIconSize >= 16 and c.defIconSize <= 30, "Invalid defIconSize")
    assert(VALID_DEBUFF_MODES[c.debuffMode], "Invalid debuffMode")
    assert(type(c.maxDebuffs) == "number" and c.maxDebuffs >= 1 and c.maxDebuffs <= 4, "Invalid maxDebuffs")
    assert(type(c.debuffIconSize) == "number" and c.debuffIconSize >= 12 and c.debuffIconSize <= 24, "Invalid debuffIconSize")
    assert(type(c.dispelHighlight) == "boolean")
    assert(type(c.profiles) == "table")
    for profileKey, bindings in pairs(c.profiles) do
        assert(type(profileKey) == "string" and type(bindings) == "table")
        for bindKey, entry in pairs(bindings) do
            local mod, btn = ClickCast.ParseKey(bindKey)
            assert(mod ~= nil and btn ~= nil, "Invalid click-cast binding key")
            assert(type(entry) == "table" and ClickCast.VALID_ACTIONS[entry.action], "Invalid click-cast action")
            assert(entry.value == nil or type(entry.value) == "string", "Invalid click-cast value")
        end
    end
    DB.ValidatePosition(db.ui.vuhdeux)
end

local function applyChange()
    if Frames.preview.active then
        Frames:RenderPreview()
    elseif ns.Enabled("vuhdeux") then
        Frames:ApplyLayout()
    end
    ns:Emit("SETTINGS_CHANGED")
end

local function vdToggle(field, name, desc, keywords)
    return {
        type = "toggle",
        key = "vuhdeux." .. field,
        name = name,
        desc = desc,
        keywords = keywords,
        get = function() return ns.db and ns.db.vuhdeux and ns.db.vuhdeux[field] == true end,
        set = function(val)
            if not ns.db or not ns.db.vuhdeux then return end
            ns.db.vuhdeux[field] = val == true
            applyChange()
        end,
    }
end

local function mapSelect(field, name, desc, keywords, labels, byLabel, order)
    return {
        type = "select",
        key = "vuhdeux." .. field,
        name = name,
        desc = desc,
        keywords = keywords,
        choices = order,
        get = function()
            local cur = ns.db and ns.db.vuhdeux and ns.db.vuhdeux[field]
            return labels[cur] or order[1]
        end,
        set = function(label)
            local v = byLabel[label]
            if v and ns.db and ns.db.vuhdeux then
                ns.db.vuhdeux[field] = v
                applyChange()
            end
        end,
    }
end

local function vdNumber(field, name, desc, keywords, minVal, maxVal)
    return {
        type = "number",
        key = "vuhdeux." .. field,
        name = name,
        desc = desc,
        keywords = keywords,
        min = minVal,
        max = maxVal,
        get = function() return ns.db and ns.db.vuhdeux and ns.db.vuhdeux[field] or minVal end,
        set = function(val)
            if not ns.db or not ns.db.vuhdeux then return end
            ns.db.vuhdeux[field] = math.floor(val)
            applyChange()
        end,
    }
end

local TOOLTIP_LABELS = { ooc = "Out of combat only", always = "Always show", never = "Never show" }
local TOOLTIP_BY_LABEL = { ["Out of combat only"] = "ooc", ["Always show"] = "always", ["Never show"] = "never" }

local CLICK_LABELS = { auto = "Match WoW Key Down CVar", down = "On Mouse Down", up = "On Mouse Up" }
local CLICK_BY_LABEL = { ["Match WoW Key Down CVar"] = "auto", ["On Mouse Down"] = "down", ["On Mouse Up"] = "up" }

local LAYOUT_LABELS = { columns = "Columns by raid group", rows = "Rows by raid group" }
local LAYOUT_BY_LABEL = { ["Columns by raid group"] = "columns", ["Rows by raid group"] = "rows" }

local GROW_LABELS = { right = "Spill right", left = "Spill left" }
local GROW_BY_LABEL = { ["Spill right"] = "right", ["Spill left"] = "left" }

local COLOR_LABELS = { class = "Class colors", gradient = "Health gradient (OOC/non-secret)" }
local COLOR_BY_LABEL = { ["Class colors"] = "class", ["Health gradient (OOC/non-secret)"] = "gradient" }

local POWER_LABELS = { healers = "Healers only", all = "All group members", off = "Off" }
local POWER_BY_LABEL = { ["Healers only"] = "healers", ["All group members"] = "all", ["Off"] = "off" }

local BUFF_MODE_LABELS = { active = "Show active buffs", missing = "Show missing buffs (OOC only)" }
local BUFF_MODE_BY_LABEL = { ["Show active buffs"] = "active", ["Show missing buffs (OOC only)"] = "missing" }

local DEBUFF_LABELS = { off = "Off", dispellable = "Dispellable only", all = "All debuffs" }
local DEBUFF_BY_LABEL = { ["Off"] = "off", ["Dispellable only"] = "dispellable", ["All debuffs"] = "all" }

-- === Declarative Shared Settings Schema ===

local VUHDEUX_SETTINGS = {
    {
        key = "general",
        name = "General & Preview",
        desc = "Mouse-and-keyboard party & raid frame replacement, solo visibility, live unlock preview, and Forever API probe.",
        options = {
            {
                type = "text",
                name = "Current status",
                keywords = "vuhdeux status raid party preview",
                get = function() return Frames:Describe() end,
            },
            {
                type = "toggle",
                key = "vuhdeux.unlock",
                name = "Unlock frame to move",
                desc = "Show a draggable handle above the live frame so you can reposition it with the mouse (auto-locks in combat).",
                keywords = "vuhdeux unlock lock drag move position handle",
                disabled = function() return InCombatLockdown and InCombatLockdown() or false end,
                get = function() return Frames.unlocked == true end,
                set = function(val)
                    Frames:SetUnlocked(val == true)
                end,
            },
            {
                type = "toggle",
                key = "vuhdeux.preview",
                name = "Debug / Preview mode",
                desc = "Display a draggable fake party or raid grid (use the 5 / 10 / 20 / 40 buttons on the preview bar to switch sizes) with sample HoTs, buffs, defensives and debuffs.",
                keywords = "vuhdeux debug preview mode fake test party raid 5 10 20 40 drag move placement",
                disabled = function() return InCombatLockdown and InCombatLockdown() or false end,
                get = function() return Frames.preview.active == true end,
                set = function(val)
                    Frames:SetPreview(val == true)
                end,
            },
            {
                type = "toggle",
                key = "vuhdeux.hideSolo",
                name = "Turn off during solo play",
                desc = "Hide Mansaber VuhDeux when you are not in a party or raid (frames automatically reappear when you join a party or raid).",
                keywords = "vuhdeux solo hide off turn off self frame show",
                get = function() return not (ns.db and ns.db.vuhdeux and ns.db.vuhdeux.showSolo == true) end,
                set = function(val)
                    if not ns.db or not ns.db.vuhdeux then return end
                    ns.db.vuhdeux.showSolo = val ~= true
                    applyChange()
                end,
            },
            vdToggle("hideBlizzardFrames", "Hide Blizzard default Party & Raid frames",
                "Suppress Blizzard's CompactPartyFrame, CompactRaidFrameContainer and PartyFrame while Mansaber VuhDeux is active (pauses in Edit Mode).",
                "vuhdeux blizzard hide replace default party raid frames"),
            mapSelect("tooltipMode", "Unit hover tooltips",
                "Control whether hovering over a unit cell displays the unit tooltip (also respects Core Show Tooltips).",
                "vuhdeux tooltip hover combat",
                TOOLTIP_LABELS, TOOLTIP_BY_LABEL, { "Out of combat only", "Always show", "Never show" }),
            { type = "header", name = "Forever 16001 Diagnostics" },
            {
                type = "button",
                key = "vuhdeux.probe",
                name = "Run Forever API Probe",
                desc = "Print Forever 16001 C_UnitAuras / DurationObject / secret-value & spellcast probe results to chat (informs Phase 2 healer CD tracker).",
                label = "Run API Probe",
                keywords = "vuhdeux probe api secret values forever cooldown tracker diagnostic",
                onClick = function()
                    Frames:RunAPIProbe()
                end,
            },
        },
    },
    {
        key = "clickcast",
        name = "Click Casting",
        desc = "Clique-style Quickbind spell picker and manual click-cast editor (Left/Right/Middle/Button4/Button5 with Shift/Ctrl/Alt). No mouseover casting.",
        options = {
            mapSelect("clickOn", "Click trigger edge",
                "Choose whether click-casts fire on mouse down, mouse up, or match WoW's ActionButtonUseKeyDown setting.",
                "vuhdeux click down up trigger",
                CLICK_LABELS, CLICK_BY_LABEL, { "Match WoW Key Down CVar", "On Mouse Down", "On Mouse Up" }),
            {
                type = "custom",
                name = "Quickbind & Click-Cast Bindings",
                keywords = "vuhdeux click cast quickbind clique spellbook spell ranks highest rank macro target focus menu left right middle shift ctrl alt profile",
                build = function(parent, width)
                    return SettingsUI:BuildClickCastPanel(parent, width)
                end,
            },
        },
    },
    {
        key = "layout",
        name = "Layout & Bars",
        desc = "Separate Party and Raid cell sizes, group arrangement, bar colors, mana bars, range fade and overlays.",
        options = {
            { type = "header", name = "Dimensions & Grid" },
            vdNumber("partyWidth", "Party cell width (80-220)", "Width of each unit cell in 5-player party or solo view.", "vuhdeux party width size", 80, 220),
            vdNumber("partyHeight", "Party cell height (28-80)", "Height of each unit cell in 5-player party or solo view.", "vuhdeux party height size", 28, 80),
            vdNumber("raidWidth", "Raid cell width (60-180)", "Width of each unit cell in raid groups.", "vuhdeux raid width size", 60, 180),
            vdNumber("raidHeight", "Raid cell height (24-70)", "Height of each unit cell in raid groups.", "vuhdeux raid height size", 24, 70),
            vdNumber("spacing", "Cell spacing in pixels (0-16)", "Gap between unit cells and raid groups.", "vuhdeux spacing gap margin", 0, 16),
            mapSelect("raidLayout", "Raid group orientation",
                "Arrange raid subgroups 1-8 as vertical columns or horizontal rows.",
                "vuhdeux raid layout columns rows groups",
                LAYOUT_LABELS, LAYOUT_BY_LABEL, { "Columns by raid group", "Rows by raid group" }),
            mapSelect("raidGrowDir", "Raid growth direction",
                "Choose whether additional raid groups spill to the right or to the left as raid size increases.",
                "vuhdeux raid grow growth spill direction left right expand",
                GROW_LABELS, GROW_BY_LABEL, { "Spill right", "Spill left" }),
            { type = "header", name = "Bars & Indicators" },
            mapSelect("barColorMode", "Health bar color",
                "Use class colors or a green-yellow-red health gradient (falls back to class color when health is secret in combat).",
                "vuhdeux bar color class gradient health",
                COLOR_LABELS, COLOR_BY_LABEL, { "Class colors", "Health gradient (OOC/non-secret)" }),
            mapSelect("powerBarMode", "Bottom mana / power bar",
                "Show a thin 4px mana/resource bar along the bottom edge of unit cells.",
                "vuhdeux mana power resource bar healers",
                POWER_LABELS, POWER_BY_LABEL, { "Healers only", "All group members", "Off" }),
            vdToggle("showRoleIcon", "Show Tank / Healer role badges",
                "Display compact T/H role indicators on group members.", "vuhdeux role tank healer icon"),
            vdToggle("showRaidMarks", "Show raid target markers",
                "Display Skull, Cross, Moon, Square, etc. assigned to party/raid members.", "vuhdeux raid mark skull cross target icon"),
            vdToggle("showHealPrediction", "Show incoming heals & absorb overlays",
                "Render incoming heal and shield absorb overlays when non-secret values are available.", "vuhdeux incoming heal prediction absorb shield"),
            {
                type = "number",
                key = "vuhdeux.outOfRangePct",
                name = "Out-of-range opacity % (20-100)",
                desc = "Alpha opacity for unit frames that are out of spell range (default 45%).",
                keywords = "vuhdeux range opacity alpha fade dim",
                min = 20, max = 100,
                get = function() return math.floor(((ns.db and ns.db.vuhdeux and ns.db.vuhdeux.outOfRangeAlpha) or 0.45) * 100 + 0.5) end,
                set = function(val)
                    if not ns.db or not ns.db.vuhdeux then return end
                    ns.db.vuhdeux.outOfRangeAlpha = math.max(0.20, math.min(1.0, math.floor(val) / 100))
                    applyChange()
                end,
            },
            {
                type = "button",
                key = "vuhdeux.resetPos",
                name = "Reset Frame Position",
                desc = "Move Mansaber VuhDeux back to the default bottom-center position.",
                label = "Reset Position",
                keywords = "vuhdeux reset position center default",
                disabled = function() return InCombatLockdown and InCombatLockdown() or false end,
                onClick = function()
                    Frames:ResetPosition()
                    ns.Print("Mansaber VuhDeux position reset to default.")
                end,
            },
        },
    },
    {
        key = "hots_buffs",
        name = "HoTs & Buffs",
        desc = "Your HoTs with spinning countdown wheels and optional raid buffs (like Mark of the Wild) that can hide during combat.",
        options = {
            { type = "header", name = "Your HoTs (Bottom-Right)" },
            vdToggle("showHoTs", "Show your HoTs",
                "Show your active HoTs (Rejuvenation, Regrowth, Lifebloom, Renew, Riptide, etc.) with spinning clock wheels.",
                "vuhdeux hot hots rejuvenation renew regrowth lifebloom wheel clock"),
            vdToggle("showHoTCountdown", "Show HoT countdown numbers",
                "Display scaled numeric seconds over the spinning HoT wheel (uncheck to remove numbers and show only the spinning countdown).",
                "vuhdeux hot countdown timer numbers hide remove spinny wheel clock seconds zero"),
            vdNumber("maxHoTs", "Max HoT icons per unit (1-4)", "Maximum number of your HoT icons shown in the bottom-right corner.", "vuhdeux max hots count", 1, 4),
            vdNumber("hotIconSize", "HoT icon size in pixels (12-24)", "Size of each HoT icon square.", "vuhdeux hot icon size", 12, 24),
            { type = "header", name = "Optional Buffs (Top-Left, e.g. Mark of the Wild)" },
            vdToggle("showBuffs", "Show optional buffs",
                "Show raid buffs such as Mark of the Wild, Power Word: Fortitude, Arcane Intellect and Blessings.",
                "vuhdeux buff buffs mark of the wild fortitude intellect blessings"),
            vdToggle("hideBuffsInCombat", "Hide buffs during combat",
                "Automatically hide optional buffs as soon as you enter combat and show them again when combat ends.",
                "vuhdeux hide buffs combat mark of the wild disappear"),
            {
                type = "toggle",
                key = "vuhdeux.onlyCastableBuffs",
                name = "Only show buffs I can cast",
                desc = "Filter watched raid buffs to spells your character can cast (e.g. Druids only see Mark of the Wild and Thorns).",
                keywords = "vuhdeux only castable buffs player class druid mark of the wild thorns fortitude intellect blessings",
                get = function() return ns.db and ns.db.vuhdeux and ns.db.vuhdeux.onlyCastableBuffs == true end,
                set = function(val)
                    if not ns.db or not ns.db.vuhdeux then return end
                    ns.db.vuhdeux.onlyCastableBuffs = val == true
                    if val == true then
                        Spells.EnableCastableBuffFlags(ns.db.vuhdeux)
                    end
                    applyChange()
                end,
            },
            mapSelect("buffDisplayMode", "Buff display mode",
                "Show icons when watched buffs are active, or show missing-buff reminders out of combat.",
                "vuhdeux buff mode active missing rebuff",
                BUFF_MODE_LABELS, BUFF_MODE_BY_LABEL, { "Show active buffs", "Show missing buffs (OOC only)" }),
            {
                type = "custom",
                name = "Watched Raid Buffs",
                keywords = "vuhdeux mark of the wild fortitude intellect thorns kings might wisdom salvation sanctuary",
                build = function(parent, width)
                    return SettingsUI:BuildBuffFlagsPanel(parent, width)
                end,
            },
            {
                type = "input",
                key = "vuhdeux.customBuffs",
                name = "Extra custom buff names (comma-separated)",
                desc = "Optional extra buff names to track in the Buffs slot out of combat (e.g. Battle Shout, Soulstone).",
                keywords = "vuhdeux custom buffs list names",
                get = function() return (ns.db and ns.db.vuhdeux and ns.db.vuhdeux.customBuffs) or "" end,
                set = function(val)
                    if not ns.db or not ns.db.vuhdeux then return end
                    ns.db.vuhdeux.customBuffs = tostring(val or "")
                    applyChange()
                end,
            },
        },
    },
    {
        key = "defensives_debuffs",
        name = "Defensives & Debuffs",
        desc = "Prominent defensive cooldown badges (Shield Wall, Ironbark, etc.) and 3-way debuff filtering.",
        options = {
            { type = "header", name = "Defensives (Center-Left Badge)" },
            vdToggle("showDefensives", "Show party/raid defensives",
                "Display personal and external defensives (Shield Wall, Ironbark, Barkskin, Pain Suppression, Blessing of Protection) with spinning cooldown wheels.",
                "vuhdeux defensives shield wall ironbark barkskin pain suppression external"),
            vdNumber("defIconSize", "Defensive badge size in pixels (16-30)", "Size of the prominent defensive cooldown badge.", "vuhdeux defensive icon size", 16, 30),
            { type = "header", name = "Debuffs (Top-Right)" },
            mapSelect("debuffMode", "Debuff filter mode",
                "Turn debuffs off, show only debuffs your character can dispel, or show all debuffs.",
                "vuhdeux debuff debuffs off dispellable dispel all magic curse poison disease",
                DEBUFF_LABELS, DEBUFF_BY_LABEL, { "Off", "Dispellable only", "All debuffs" }),
            vdNumber("maxDebuffs", "Max debuff icons per unit (1-4)", "Maximum number of debuff icons shown in the top-right corner.", "vuhdeux max debuffs count", 1, 4),
            vdNumber("debuffIconSize", "Debuff icon size in pixels (12-24)", "Size of each debuff icon square.", "vuhdeux debuff icon size", 12, 24),
            vdToggle("dispelHighlight", "Highlight frame on dispellable debuff",
                "Add a dispel-type border glow and subtle health-bar tint whenever a unit has a debuff you can dispel.",
                "vuhdeux dispel highlight border glow tint magic curse poison disease"),
        },
    },
}

-- === Slash Commands & Diagnostics ===

local function vuhdeuxCmd(_, _, option, arg)
    if option == "" or option == "status" then
        ns.Print("Mansaber VuhDeux: " .. Frames:Describe())
        return
    elseif option == "unlock" or option == "preview" or option == "debug" or option == "test" then
        local count = tonumber(arg)
        if Frames:SetPreview(true, count) then
            ns.Print("Mansaber VuhDeux preview active (" .. tostring(Frames.preview.count) .. "). Drag anywhere on the grid or bar to move; click Done or run /mansaber vuhdeux lock when finished.")
        end
        return
    elseif option == "lock" or option == "hide" then
        Frames:SetPreview(false)
        Frames:SetUnlocked(false)
        ns.Print("Mansaber VuhDeux locked.")
        return
    elseif option == "solo" then
        if InCombatLockdown and InCombatLockdown() then
            ns.Print("Cannot change Mansaber VuhDeux solo visibility during combat.")
            return
        end
        local c = ns.db and ns.db.vuhdeux
        if not c then return end
        if arg == "on" then
            c.showSolo = true
        elseif arg == "off" then
            c.showSolo = false
        else
            c.showSolo = c.showSolo ~= true
        end
        applyChange()
        ns.Print("Mansaber VuhDeux solo play: " .. (c.showSolo and "ON (shown solo)" or "OFF (hidden solo)") .. ".")
        return
    elseif option == "probe" or option == "api" then
        Frames:RunAPIProbe()
        return
    elseif option == "reset" then
        if InCombatLockdown and InCombatLockdown() then
            ns.Print("Cannot reset Mansaber VuhDeux position during combat.")
            return
        end
        Frames:ResetPosition()
        ns.Print("Mansaber VuhDeux position reset to default.")
        return
    elseif option == "settings" or option == "config" then
        if ns.SettingsUI then ns.SettingsUI:Show("vuhdeux") end
        return
    end
    ns.Print("Use /mansaber vuhdeux [on/off, unlock [5|10|20|40], lock, solo [on/off], probe, reset, settings, status].")
end

ns:RegisterModuleAlias("vuhdeux", "vuhdeux")
ns:RegisterModuleAlias("vd", "vuhdeux")
ns:RegisterModuleAlias("deuxdu", "vuhdeux")
ns:RegisterModuleAlias("dd", "vuhdeux")
ns:RegisterModuleAlias("healframes", "vuhdeux")
ns:RegisterModuleAlias("heal", "vuhdeux")
ns:RegisterModuleAlias("hf", "vuhdeux")
ns:RegisterModuleAlias("frames", "vuhdeux")
ns:RegisterCommand("vuhdeux", vuhdeuxCmd)
ns:RegisterCommand("vd", vuhdeuxCmd)
ns:RegisterCommand("deuxdu", vuhdeuxCmd)
ns:RegisterCommand("dd", vuhdeuxCmd)
ns:RegisterCommand("healframes", vuhdeuxCmd)
ns:RegisterCommand("heal", vuhdeuxCmd)
ns:RegisterCommand("hf", vuhdeuxCmd)
ns:RegisterCommand("frames", vuhdeuxCmd)
ns:RegisterHelpLine("vuhdeux", 80, "VuhDeux: vuhdeux [on/off, unlock [5|10|20|40], lock, solo [on/off], probe, reset, settings]")

ns:RegisterDiagProvider("vuhdeux", 50, function()
    ns.Print(string.format("VuhDeux: %s | Profile=%s | LiveButtons=%d | Preview=%s (%d) | PendingLayout=%s PendingBinds=%s",
        Frames:Describe(),
        ClickCast:GetProfileLabel(),
        #Frames.liveButtons,
        tostring(Frames.preview.active),
        Frames.preview.count,
        tostring(Frames.pendingLayout),
        tostring(ClickCast.pendingApply)))
end)

-- Mouse-and-keyboard only module: intentionally registers no gamepad handlers,
-- no pad routes, no Bindings.xml entries, and never registers live frames with
-- Controller:TrackWindow.
ns:RegisterModule("vuhdeux", {
    addonName = addonName,
    name = "VuhDeux",
    order = 80,
    combatLockToggle = true,
    defaults = vuhdeuxDefaults,
    validate = validateVuhDeux,
    onReady = function()
        if ns.Enabled("vuhdeux") then
            Frames:Enable()
        else
            Frames:HookBlizzard()
            Frames:ApplyBlizzardSuppression()
        end
    end,
    onEnable = function()
        Frames:Enable()
    end,
    onDisable = function()
        Frames:Disable()
    end,
    close = function()
        Frames:SetPreview(false)
    end,
    settings = VUHDEUX_SETTINGS,
})
