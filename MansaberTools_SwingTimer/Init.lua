local addonName = ...
local ns = MansaberTools
local DB = ns.Database
local ST = ns.SwingTimer

local swingtimerDefaults = {
    swingtimer = {
        anchorMode = "custom",
        anchorGap = 4,
        width = 208,
        barHeight = 14,
        scale = 1.0,
        visibilityMode = "combat_active",
        barDirection = "fill",
        showText = true,
        showSpeed = false,
        showSpark = true,
        showMainHand = true,
        showOffHand = true,
        showRanged = true,
        separateRanged = false,
        showQueued = true,
        showClipZone = true,
        parryHaste = true,
        showOutOfRange = true,
    },
    ui = {
        swingtimer = {
            point = "CENTER",
            relativePoint = "CENTER",
            x = 0,
            y = 0,
        },
    },
}

local VALID_ANCHORS = { below_castbar = true, above_castbar = true, custom = true }
local VALID_VISIBILITY = { combat_active = true, swinging_only = true, always = true }
local VALID_DIRECTIONS = { fill = true, drain = true }

local function validateSwingTimer(db)
    DB.ApplyDefaults(db, swingtimerDefaults)
    local c = db.swingtimer
    assert(VALID_ANCHORS[c.anchorMode], "Invalid swingtimer anchorMode")
    assert(type(c.anchorGap) == "number" and c.anchorGap >= 0 and c.anchorGap <= 24, "Invalid swingtimer anchorGap")
    assert(type(c.width) == "number" and c.width >= 120 and c.width <= 420, "Invalid swingtimer width")
    assert(type(c.barHeight) == "number" and c.barHeight >= 8 and c.barHeight <= 28, "Invalid swingtimer barHeight")
    assert(type(c.scale) == "number" and c.scale >= 0.5 and c.scale <= 2.0, "Invalid swingtimer scale")
    assert(VALID_VISIBILITY[c.visibilityMode], "Invalid swingtimer visibilityMode")
    assert(VALID_DIRECTIONS[c.barDirection], "Invalid swingtimer barDirection")
    for _, k in ipairs({
        "showText", "showSpeed", "showSpark",
        "showMainHand", "showOffHand", "showRanged", "separateRanged",
        "showQueued", "showClipZone", "parryHaste", "showOutOfRange",
    }) do
        assert(type(c[k]) == "boolean", "Invalid swingtimer boolean: " .. k)
    end
    DB.ValidatePosition(db.ui.swingtimer)
end

local ANCHOR_LABELS = {
    below_castbar = "Below Cast Bar",
    above_castbar = "Above Cast Bar",
    custom = "Custom Position",
}
local ANCHOR_BY_LABEL = {
    ["Below Cast Bar"] = "below_castbar",
    ["Above Cast Bar"] = "above_castbar",
    ["Custom Position"] = "custom",
}

local VIS_LABELS = {
    combat_active = "Combat & Active",
    swinging_only = "Only While Swinging",
    always = "Always Visible",
}
local VIS_BY_LABEL = {
    ["Combat & Active"] = "combat_active",
    ["Only While Swinging"] = "swinging_only",
    ["Always Visible"] = "always",
}

local DIR_LABELS = {
    fill = "Fill Left to Right",
    drain = "Drain Right to Left",
}
local DIR_BY_LABEL = {
    ["Fill Left to Right"] = "fill",
    ["Drain Right to Left"] = "drain",
}

local function applyChange()
    ST:SyncLayout()
    if ST.preview.active then
        ST:RenderPreview((GetTime and GetTime()) or 0)
    elseif ns.Enabled("swingtimer") then
        ST:RefreshVisibility((GetTime and GetTime()) or 0)
    end
    ns:Emit("SETTINGS_CHANGED")
end

local function swingToggle(field, name, desc, keywords)
    return {
        type = "toggle",
        key = "swingtimer." .. field,
        name = name,
        desc = desc,
        keywords = keywords,
        get = function() return ns.db and ns.db.swingtimer and ns.db.swingtimer[field] == true end,
        set = function(val)
            if not ns.db or not ns.db.swingtimer then return end
            ns.db.swingtimer[field] = val == true
            applyChange()
        end,
    }
end

-- === Shared Settings Schema ===

local SWINGTIMER_SETTINGS = {
    {
        key = "display",
        name = "Display & Preview",
        desc = "Visibility rules, bar direction, text readouts, spark and unlock preview.",
        options = {
            {
                type = "text",
                name = "Current status",
                keywords = "swing timer status melee ranged wand",
                get = function() return ST:Describe() end,
            },
            {
                type = "button",
                key = "swingtimer.preview",
                name = "Unlock & Live Preview",
                desc = "Drag with mouse or nudge with gamepad D-Pad (B locks).",
                label = "Toggle Preview",
                keywords = "swing timer unlock lock preview test drag move controller",
                disabled = function() return (InCombatLockdown and InCombatLockdown()) or not ns.Enabled("swingtimer") end,
                onClick = function()
                    ST:SetPreview(not ST.preview.active)
                end,
            },
            {
                type = "button",
                key = "swingtimer.cyclePreview",
                name = "Cycle Preview Sample",
                desc = "Switch between 2H Queue, Dual Wield, Hunter Auto Shot, and Out of Range.",
                label = "Cycle Sample",
                keywords = "swing timer preview sample dual wield hunter autoshot queue",
                disabled = function() return (InCombatLockdown and InCombatLockdown()) or not ns.Enabled("swingtimer") end,
                onClick = function()
                    ST:CyclePreviewMode()
                end,
            },
            { type = "header", name = "Visibility & Style" },
            {
                type = "select",
                key = "swingtimer.visibilityMode",
                name = "Visibility mode",
                desc = "Combat & Active wakes only when you attack, shoot, or wand (hides for casters).",
                keywords = "swing timer visibility combat active wake hide fade always",
                choices = {
                    "Combat & Active",
                    "Only While Swinging",
                    "Always Visible",
                },
                get = function()
                    local m = ns.db and ns.db.swingtimer and ns.db.swingtimer.visibilityMode or "combat_active"
                    return VIS_LABELS[m] or VIS_LABELS.combat_active
                end,
                set = function(label)
                    local m = VIS_BY_LABEL[label]
                    if m and ns.db and ns.db.swingtimer then
                        ns.db.swingtimer.visibilityMode = m
                        applyChange()
                    end
                end,
            },
            {
                type = "select",
                key = "swingtimer.barDirection",
                name = "Bar direction",
                desc = "Fill left-to-right toward the next swing, or drain right-to-left.",
                keywords = "swing timer direction fill drain reverse progress",
                choices = {
                    "Fill Left to Right",
                    "Drain Right to Left",
                },
                get = function()
                    local d = ns.db and ns.db.swingtimer and ns.db.swingtimer.barDirection or "fill"
                    return DIR_LABELS[d] or DIR_LABELS.fill
                end,
                set = function(label)
                    local d = DIR_BY_LABEL[label]
                    if d and ns.db and ns.db.swingtimer then
                        ns.db.swingtimer.barDirection = d
                        applyChange()
                    end
                end,
            },
            swingToggle("showText", "Show text readouts",
                "Show hand/queued ability label on the left and remaining time on the right.",
                "swing timer text label countdown seconds"),
            swingToggle("showSpeed", "Show weapon speed",
                "Append weapon swing speed (e.g. 2.6s) to the hand label.",
                "swing timer weapon speed attack haste"),
            swingToggle("showSpark", "Show progress spark",
                "Display a glowing spark on the active progress edge.",
                "swing timer spark edge glow"),
        },
    },
    {
        key = "weapons",
        name = "Weapons & Combat",
        desc = "Tracked hands, melee-weaving layout, queued hits, Auto Shot clip and parry-haste.",
        options = {
            { type = "header", name = "Tracked Weapons" },
            swingToggle("showMainHand", "Track Main-Hand",
                "Show the Main-Hand melee swing bar.",
                "swing timer mainhand mh melee"),
            swingToggle("showOffHand", "Track Off-Hand",
                "Stack an Off-Hand bar below Main-Hand when dual-wielding.",
                "swing timer offhand oh dual wield"),
            swingToggle("showRanged", "Track Ranged / Wand",
                "Track Hunter Auto Shot and caster Wand Shoot timers.",
                "swing timer ranged hunter autoshot wand shoot"),
            swingToggle("separateRanged", "Separate Ranged bar (weaving)",
                "Show Ranged as its own stacked row instead of sharing the primary slot.",
                "swing timer melee weave separate ranged hunter"),
            { type = "header", name = "Combat Cues" },
            swingToggle("showQueued", "Queued next-swing highlight",
                "Highlight MH gold when Heroic Strike, Cleave, Maul, or Raptor Strike is queued.",
                "swing timer queue heroic strike cleave maul raptor highlight"),
            swingToggle("showClipZone", "Hunter Auto Shot clip zone",
                "Draw the red ~0.5s Auto Shot draw zone so you know when to stop moving.",
                "swing timer hunter autoshot clip red zone yaht"),
            swingToggle("parryHaste", "Parry-haste adjustment",
                "Shorten MH remaining time (40% reduction, 20% floor) when you parry.",
                "swing timer parry haste tank melee"),
            swingToggle("showOutOfRange", "Out-of-range warning",
                "Tint melee bars when auto-attacking out of range.",
                "swing timer range oor warning"),
        },
    },
    {
        key = "layout",
        name = "Position & Size",
        desc = "Starts centered on screen for easy placement, or anchors to Cast Bar.",
        options = {
            {
                type = "select",
                key = "swingtimer.anchorMode",
                name = "Anchor position",
                desc = "Custom Position starts centered on screen; or snap below/above Cast Bar.",
                keywords = "swing timer anchor position castbar edit mode custom center",
                choices = {
                    "Custom Position",
                    "Below Cast Bar",
                    "Above Cast Bar",
                },
                get = function()
                    local m = ns.db and ns.db.swingtimer and ns.db.swingtimer.anchorMode or "custom"
                    return ANCHOR_LABELS[m] or ANCHOR_LABELS.custom
                end,
                set = function(label)
                    local m = ANCHOR_BY_LABEL[label]
                    if m and ns.db and ns.db.swingtimer then
                        ns.db.swingtimer.anchorMode = m
                        applyChange()
                    end
                end,
            },
            {
                type = "number",
                key = "swingtimer.barHeight",
                name = "Bar height (8-28 px)",
                desc = "Height of each swing bar in pixels (default 14).",
                keywords = "swing timer height size compact",
                min = 8, max = 28,
                get = function() return ns.db and ns.db.swingtimer and ns.db.swingtimer.barHeight or 14 end,
                set = function(val)
                    if not ns.db or not ns.db.swingtimer then return end
                    ns.db.swingtimer.barHeight = math.floor(val)
                    applyChange()
                end,
            },
            {
                type = "number",
                key = "swingtimer.anchorGap",
                name = "Cast Bar gap (0-24 px)",
                desc = "Vertical spacing between Cast Bar and Swing Timer (default 4).",
                keywords = "swing timer gap spacing offset castbar",
                min = 0, max = 24,
                disabled = function() return ns.db and ns.db.swingtimer and ns.db.swingtimer.anchorMode == "custom" end,
                get = function() return ns.db and ns.db.swingtimer and ns.db.swingtimer.anchorGap or 4 end,
                set = function(val)
                    if not ns.db or not ns.db.swingtimer then return end
                    ns.db.swingtimer.anchorGap = math.floor(val)
                    applyChange()
                end,
            },
            {
                type = "number",
                key = "swingtimer.width",
                name = "Custom width (120-420 px)",
                desc = "Width in Custom Position mode (default 208).",
                keywords = "swing timer width size custom",
                min = 120, max = 420,
                disabled = function() return not (ns.db and ns.db.swingtimer and ns.db.swingtimer.anchorMode == "custom") end,
                get = function() return ns.db and ns.db.swingtimer and ns.db.swingtimer.width or 208 end,
                set = function(val)
                    if not ns.db or not ns.db.swingtimer then return end
                    ns.db.swingtimer.width = math.floor(val)
                    applyChange()
                end,
            },
            {
                type = "number",
                key = "swingtimer.scalePct",
                name = "Custom scale % (50-200)",
                desc = "Scale in Custom Position mode (anchored modes inherit Cast Bar scale).",
                keywords = "swing timer scale size percent custom",
                min = 50, max = 200,
                disabled = function() return not (ns.db and ns.db.swingtimer and ns.db.swingtimer.anchorMode == "custom") end,
                get = function() return math.floor(((ns.db and ns.db.swingtimer and ns.db.swingtimer.scale) or 1.0) * 100 + 0.5) end,
                set = function(val)
                    if not ns.db or not ns.db.swingtimer then return end
                    ns.db.swingtimer.scale = math.max(0.5, math.min(2.0, math.floor(val) / 100))
                    applyChange()
                end,
            },
            {
                type = "button",
                key = "swingtimer.reset",
                name = "Reset to Center of Screen",
                desc = "Restore centered default position and 208x14 dimensions.",
                label = "Reset Layout",
                keywords = "swing timer reset default center anchor position",
                onClick = function()
                    ST:ResetLayout()
                    ns.Print("Swing Timer reset to center of screen (208x14).")
                end,
            },
        },
    },
}

-- === Slash Commands, Diagnostics & Controller Registration ===

local function swingCmd(_, _, option)
    if option == "" or option == "status" then
        ns.Print("Swing Timer: " .. ST:Describe())
        return
    elseif option == "unlock" or option == "preview" or option == "test" then
        if not ns.Enabled("swingtimer") then
            ns.Print("Swing Timer is paused. Run /mansaber swing on first.")
            return
        end
        if ST:SetPreview(true, "melee_queue") then
            ns.Print("Swing Timer unlocked (preview active). Drag or use D-Pad to move; press B or /mansaber swing lock when done.")
        end
        return
    elseif option == "lock" or option == "hide" then
        ST:SetPreview(false)
        ns.Print("Swing Timer locked.")
        return
    elseif option == "reset" then
        ST:ResetLayout()
        ns.Print("Swing Timer reset to center of screen (208x14).")
        return
    elseif option == "probe" then
        local lines = ST.Tracker:Probe()
        for _, line in ipairs(lines) do
            ns.Print(line)
        end
        if ns.ShowCopyDialog then
            ns.ShowCopyDialog("Mansaber Swing Timer — API Probe", lines)
        end
        return
    elseif option == "settings" or option == "config" then
        if ns.SettingsUI then ns.SettingsUI:Show("swingtimer") end
        return
    end
    ns.Print("Use /mansaber swing [on/off, status, unlock, lock, reset, probe, settings].")
end

ns:RegisterModuleAlias("swingtimer", "swingtimer")
ns:RegisterModuleAlias("swing", "swingtimer")
ns:RegisterModuleAlias("st", "swingtimer")
ns:RegisterCommand("swingtimer", swingCmd)
ns:RegisterCommand("swing", swingCmd)
ns:RegisterCommand("st", swingCmd)
ns:RegisterHelpLine("swingtimer", 75, "Swing Timer: swing [on/off, status, unlock, lock, reset, probe, settings]")

ns:RegisterDiagProvider("swingtimer", 45, function()
    ns.Print(string.format("SwingTimer: %s | Anchor=%s | Vis=%s | Swings=%d | OOR=%s | Queued=%s",
        ns.Enabled("swingtimer") and "on" or "off",
        (ns.db and ns.db.swingtimer and ns.db.swingtimer.anchorMode) or "custom",
        (ns.db and ns.db.swingtimer and ns.db.swingtimer.visibilityMode) or "combat_active",
        ST.Tracker.probeData.playerSwingCount or 0,
        tostring(ST.Tracker.state.outOfRange),
        tostring(ST.Tracker.state.queuedAbility or "none")))
end)

if ns.Controller then
    -- Order 26 sits just after CastBar (25), below Settings (10) / Bags (15) / LFG (20).
    ns.Controller:RegisterGamePadHandler("swingtimer", 26, function(button)
        return ST:HandleGamePad(button)
    end)
    ns.Controller:RegisterPressHandler("swingtimer", 26, function(action)
        if not ST.preview.active then return false end
        if action == "BACK" then
            ST:SetPreview(false)
            return true
        end
        return false
    end)
    ns.Controller:RegisterCloseHook("swingtimer", function()
        if ST.preview.active then
            ST:SetPreview(false)
            return ST.previewOverlay
        end
        return nil
    end)
end

ns:RegisterModule("swingtimer", {
    addonName = addonName,
    name = "Swing Timer",
    order = 75,
    defaultEnabled = false,
    combatLockToggle = false,
    defaults = swingtimerDefaults,
    validate = validateSwingTimer,
    onReady = function()
        if ns.Enabled("swingtimer") then
            ST:Enable()
        end
    end,
    onEnable = function()
        ST:Enable()
    end,
    onDisable = function()
        ST:Disable()
    end,
    close = function()
        ST:SetPreview(false)
    end,
    settings = SWINGTIMER_SETTINGS,
})
