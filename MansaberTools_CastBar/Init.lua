local addonName = ...
local ns = MansaberTools
local DB = ns.Database
local CastBar = ns.CastBar

local castbarDefaults = {
    castbar = {
        anchorMode = "editmode",
        width = 208,
        height = 22,
        scale = 1.0,
        timeFormat = "remaining_total",
        showIcon = true,
        showLagBar = true,
        lagSide = "auto",
        showLagText = true,
        showDelay = true,
        showSpark = true,
        craftUnified = true,
    },
    ui = {
        castbar = {
            point = "BOTTOM",
            relativePoint = "BOTTOM",
            x = 0,
            y = 150,
        },
    },
}

local VALID_ANCHORS = { editmode = true, custom = true }
local VALID_TIME_FORMATS = { remaining_total = true, remaining = true, elapsed_total = true }
local VALID_LAG_SIDES = { auto = true, left = true }

local function validateCastBar(db)
    DB.ApplyDefaults(db, castbarDefaults)
    local c = db.castbar
    assert(VALID_ANCHORS[c.anchorMode], "Invalid castbar anchorMode")
    assert(type(c.width) == "number" and c.width >= 140 and c.width <= 420, "Invalid castbar width")
    assert(type(c.height) == "number" and c.height >= 14 and c.height <= 40, "Invalid castbar height")
    assert(type(c.scale) == "number" and c.scale >= 0.5 and c.scale <= 2.0, "Invalid castbar scale")
    assert(VALID_TIME_FORMATS[c.timeFormat], "Invalid castbar timeFormat")
    assert(VALID_LAG_SIDES[c.lagSide], "Invalid castbar lagSide")
    assert(type(c.showIcon) == "boolean")
    assert(type(c.showLagBar) == "boolean")
    assert(type(c.showLagText) == "boolean")
    assert(type(c.showDelay) == "boolean")
    assert(type(c.showSpark) == "boolean")
    assert(type(c.craftUnified) == "boolean")
    DB.ValidatePosition(db.ui.castbar)
end

local ANCHOR_LABELS = {
    editmode = "Follow Edit Mode",
    custom = "Custom Position",
}
local ANCHOR_BY_LABEL = {
    ["Follow Edit Mode"] = "editmode",
    ["Custom Position"] = "custom",
}

local FORMAT_LABELS = {
    remaining_total = "Rem / Total",
    remaining = "Remaining Only",
    elapsed_total = "Elapsed / Total",
}
local FORMAT_BY_LABEL = {
    ["Rem / Total"] = "remaining_total",
    ["Remaining Only"] = "remaining",
    ["Elapsed / Total"] = "elapsed_total",
}

local LAG_SIDE_LABELS = {
    auto = "Auto (Quartz)",
    left = "Left Side",
}
local LAG_SIDE_BY_LABEL = {
    ["Auto (Quartz)"] = "auto",
    ["Left Side"] = "left",
}

local function applyChange()
    CastBar:SyncLayout()
    if CastBar.preview.active then
        CastBar:RenderPreview((GetTime and GetTime()) or 0)
    elseif CastBar.state.mode ~= "idle" then
        CastBar:RenderLive((GetTime and GetTime()) or 0)
    end
    ns:Emit("SETTINGS_CHANGED")
end

local function castToggle(field, name, desc, keywords)
    return {
        type = "toggle",
        key = "castbar." .. field,
        name = name,
        desc = desc,
        keywords = keywords,
        get = function() return ns.db and ns.db.castbar and ns.db.castbar[field] == true end,
        set = function(val)
            if not ns.db or not ns.db.castbar then return end
            ns.db.castbar[field] = val == true
            applyChange()
        end,
    }
end

-- === Shared Settings Schema ===

local CASTBAR_SETTINGS = {
    {
        key = "display",
        name = "Display & Preview",
        desc = "Cast timer format, icon, spark, pushback delay and unlock preview.",
        options = {
            {
                type = "text",
                name = "Current status",
                keywords = "castbar status lag craft edit mode",
                get = function() return CastBar:Describe() end,
            },
            {
                type = "button",
                key = "castbar.preview",
                name = "Unlock & Live Preview",
                desc = "Drag with mouse or nudge with gamepad D-Pad (B locks).",
                label = "Toggle Preview",
                keywords = "castbar unlock lock preview test drag move controller",
                disabled = function() return InCombatLockdown and InCombatLockdown() or false end,
                onClick = function()
                    CastBar:SetPreview(not CastBar.preview.active)
                end,
            },
            {
                type = "button",
                key = "castbar.cyclePreview",
                name = "Cycle Preview Sample",
                desc = "Switch preview between Cast, Channel, and 50x Craft Queue.",
                label = "Cycle Sample",
                keywords = "castbar preview sample craft channel test",
                disabled = function() return InCombatLockdown and InCombatLockdown() or false end,
                onClick = function()
                    CastBar:CyclePreviewMode()
                end,
            },
            { type = "header", name = "Time & Visuals" },
            {
                type = "select",
                key = "castbar.timeFormat",
                name = "Cast time format",
                desc = "Show remaining/total (1.4/2.5), remaining only, or elapsed/total.",
                keywords = "castbar time format remaining elapsed total countdown",
                choices = {
                    "Rem / Total",
                    "Remaining Only",
                    "Elapsed / Total",
                },
                get = function()
                    local fmt = ns.db and ns.db.castbar and ns.db.castbar.timeFormat or "remaining_total"
                    return FORMAT_LABELS[fmt] or FORMAT_LABELS.remaining_total
                end,
                set = function(label)
                    local fmt = FORMAT_BY_LABEL[label]
                    if fmt and ns.db and ns.db.castbar then
                        ns.db.castbar.timeFormat = fmt
                        applyChange()
                    end
                end,
            },
            castToggle("showIcon", "Show spell icon",
                "Show the spell or recipe icon on the left side of the bar.", "castbar icon spell"),
            castToggle("showDelay", "Show pushback delay (+0.5)",
                "Show red delay text when damage pushes back a cast.", "castbar pushback delay hit"),
            castToggle("showSpark", "Show progress spark",
                "Display a glowing spark on the active progress edge.", "castbar spark edge glow"),
        },
    },
    {
        key = "latency_crafting",
        name = "Latency & Crafting",
        desc = "Red lag safezone, millisecond latency readout and craft queue bar.",
        options = {
            { type = "header", name = "Lag Safezone" },
            castToggle("showLagBar", "Show red lag zone",
                "Draw measured cast latency (with world ping fallback) on the bar.",
                "castbar lag latency red quartz safezone ping"),
            {
                type = "select",
                key = "castbar.lagSide",
                name = "Lag zone placement",
                desc = "Auto anchors to the finish end (right cast / left channel).",
                keywords = "castbar lag side left right quartz safezone channel",
                disabled = function() return not (ns.db and ns.db.castbar and ns.db.castbar.showLagBar) end,
                choices = {
                    "Auto (Quartz)",
                    "Left Side",
                },
                get = function()
                    local side = ns.db and ns.db.castbar and ns.db.castbar.lagSide or "auto"
                    return LAG_SIDE_LABELS[side] or LAG_SIDE_LABELS.auto
                end,
                set = function(label)
                    local side = LAG_SIDE_BY_LABEL[label]
                    if side and ns.db and ns.db.castbar then
                        ns.db.castbar.lagSide = side
                        applyChange()
                    end
                end,
            },
            castToggle("showLagText", "Show latency text (+ms)",
                "Display measured latency (e.g. +42ms) next to cast time.",
                "castbar latency ms ping text"),
            { type = "header", name = "Profession Crafting Queue" },
            castToggle("craftUnified", "Unified craft queue bar",
                "Fill across the entire multi-item craft queue (off resets per item).",
                "castbar crafting profession queue tradeskill total time unified"),
        },
    },
    {
        key = "layout",
        name = "Position & Size",
        desc = "Follow Blizzard Edit Mode automatically or set custom dimensions.",
        options = {
            {
                type = "select",
                key = "castbar.anchorMode",
                name = "Positioning mode",
                desc = "Follow Edit Mode inherits Blizzard's castbar position and scale.",
                keywords = "castbar position anchor edit mode resize scale",
                choices = {
                    "Follow Edit Mode",
                    "Custom Position",
                },
                get = function()
                    local mode = ns.db and ns.db.castbar and ns.db.castbar.anchorMode or "editmode"
                    return ANCHOR_LABELS[mode] or ANCHOR_LABELS.editmode
                end,
                set = function(label)
                    local mode = ANCHOR_BY_LABEL[label]
                    if mode and ns.db and ns.db.castbar then
                        ns.db.castbar.anchorMode = mode
                        applyChange()
                    end
                end,
            },
            {
                type = "number",
                key = "castbar.height",
                name = "Bar height (14-40 px)",
                desc = "Height of the castbar in pixels (default 22).",
                keywords = "castbar height size tall compact",
                min = 14, max = 40,
                get = function() return ns.db and ns.db.castbar and ns.db.castbar.height or 22 end,
                set = function(val)
                    if not ns.db or not ns.db.castbar then return end
                    ns.db.castbar.height = math.floor(val)
                    applyChange()
                end,
            },
            {
                type = "number",
                key = "castbar.width",
                name = "Custom width (140-420 px)",
                desc = "Width in Custom Position mode (default 208).",
                keywords = "castbar width size custom",
                min = 140, max = 420,
                disabled = function() return not (ns.db and ns.db.castbar and ns.db.castbar.anchorMode == "custom") end,
                get = function() return ns.db and ns.db.castbar and ns.db.castbar.width or 208 end,
                set = function(val)
                    if not ns.db or not ns.db.castbar then return end
                    ns.db.castbar.width = math.floor(val)
                    applyChange()
                end,
            },
            {
                type = "number",
                key = "castbar.scalePct",
                name = "Custom scale % (50-200)",
                desc = "Scale in Custom Position mode (Edit Mode uses its own scale).",
                keywords = "castbar scale size percent custom",
                min = 50, max = 200,
                disabled = function() return not (ns.db and ns.db.castbar and ns.db.castbar.anchorMode == "custom") end,
                get = function() return math.floor(((ns.db and ns.db.castbar and ns.db.castbar.scale) or 1.0) * 100 + 0.5) end,
                set = function(val)
                    if not ns.db or not ns.db.castbar then return end
                    ns.db.castbar.scale = math.max(0.5, math.min(2.0, math.floor(val) / 100))
                    applyChange()
                end,
            },
            {
                type = "button",
                key = "castbar.reset",
                name = "Reset to Edit Mode Default",
                desc = "Restore Follow Edit Mode and 208x22 dimensions.",
                label = "Reset Layout",
                keywords = "castbar reset default edit mode position",
                onClick = function()
                    CastBar:ResetToEditMode()
                    ns.Print("Cast Bar reset to follow Edit Mode (208x22).")
                end,
            },
        },
    },
}

-- === Slash Commands, Diagnostics & Controller Registration ===

local function castbarCmd(_, _, option)
    if option == "" or option == "status" then
        ns.Print("Cast Bar: " .. CastBar:Describe())
        return
    elseif option == "unlock" or option == "preview" or option == "test" then
        if CastBar:SetPreview(true, "cast") then
            ns.Print("Cast Bar unlocked (preview active). Drag or use D-Pad to move; press B or /mansaber castbar lock when done.")
        end
        return
    elseif option == "craft" then
        if CastBar:SetPreview(true, "craft50") then
            ns.Print("Cast Bar unlocked (50-item crafting queue preview).")
        end
        return
    elseif option == "channel" then
        if CastBar:SetPreview(true, "channel") then
            ns.Print("Cast Bar unlocked (channel preview).")
        end
        return
    elseif option == "lock" or option == "hide" then
        CastBar:SetPreview(false)
        ns.Print("Cast Bar locked.")
        return
    elseif option == "reset" then
        CastBar:ResetToEditMode()
        ns.Print("Cast Bar reset to follow Edit Mode (208x22).")
        return
    elseif option == "settings" or option == "config" then
        if ns.SettingsUI then ns.SettingsUI:Show("castbar") end
        return
    end
    ns.Print("Use /mansaber castbar [on/off, status, unlock, lock, craft, channel, reset, settings].")
end

ns:RegisterModuleAlias("castbar", "castbar")
ns:RegisterModuleAlias("cast", "castbar")
ns:RegisterModuleAlias("cb", "castbar")
ns:RegisterCommand("castbar", castbarCmd)
ns:RegisterCommand("cast", castbarCmd)
ns:RegisterCommand("cb", castbarCmd)
ns:RegisterHelpLine("castbar", 70, "Cast Bar: castbar [on/off, unlock, lock, craft, channel, reset, settings]")

ns:RegisterDiagProvider("castbar", 40, function()
    local blizz = _G.PlayerCastingBarFrame or _G.CastingBarFrame
    ns.Print(string.format("CastBar: %s | Anchor=%s | BlizzFrame=%s | Preview=%s | LastLag=%dms (%s)",
        ns.Enabled("castbar") and "on" or "off",
        (ns.db and ns.db.castbar and ns.db.castbar.anchorMode) or "editmode",
        blizz and (blizz.GetName and blizz:GetName() or "present") or "none",
        tostring(CastBar.preview.active),
        math.floor((CastBar.Latency.lastLag or 0) * 1000 + 0.5),
        tostring(CastBar.Latency.lastSource)))
end)

if ns.Controller then
    -- Order 25 ensures Settings (10) / Bags (15) / LFG (20) win when both are open,
    -- while CastBar Preview captures D-Pad/A/X/B cleanly when unlocked alone.
    ns.Controller:RegisterGamePadHandler("castbar", 25, function(button)
        return CastBar:HandleGamePad(button)
    end)
    ns.Controller:RegisterPressHandler("castbar", 25, function(action)
        if not CastBar.preview.active then return false end
        if action == "BACK" then
            CastBar:SetPreview(false)
            return true
        end
        return false
    end)
    ns.Controller:RegisterCloseHook("castbar", function()
        if CastBar.preview.active then
            CastBar:SetPreview(false)
            return CastBar.previewOverlay
        end
        return nil
    end)
end

ns:RegisterModule("castbar", {
    addonName = addonName,
    name = "Cast Bar",
    order = 70,
    combatLockToggle = false,
    defaults = castbarDefaults,
    validate = validateCastBar,
    onReady = function()
        if ns.Enabled("castbar") then
            CastBar:Enable()
        else
            CastBar:HookBlizzard()
            CastBar:ApplyBlizzardSuppression()
        end
    end,
    onEnable = function()
        CastBar:Enable()
    end,
    onDisable = function()
        CastBar:Disable()
    end,
    close = function()
        CastBar:SetPreview(false)
    end,
    settings = CASTBAR_SETTINGS,
})
