local addonName = ...
local ns = MansaberTools
local DB = ns.Database

local marksDefaults = {
    marks = {
        mouseover = false,
        sequence = "8756",
    },
}

local function validateMarks(db)
    DB.ApplyDefaults(db, marksDefaults)
    local sequence = db.marks.sequence
    assert(type(sequence) == "string" and sequence:match("^[1-8]+$") and not sequence:match("(.).*%1"))
end

local markActions = { NEXT = true, CLEAR = true, RESET = true }
for _, icon in ipairs(ns.Marks.icons) do
    markActions[icon:upper()] = true
end

-- === Pooled Quick Mark Sequence Editor (for Shared Settings) ===

local sequenceUI = {}

local function buildMarkSequencePanel(parent, width)
    local orderedIds, inSeq, activeCount = ns.Marks:GetAllOrderedIds()
    local seq = (ns.db and ns.db.marks and ns.db.marks.sequence) or ns.Marks.DEFAULT_SEQUENCE
    local inCombat = InCombatLockdown and InCombatLockdown() == true or false

    local items = {}
    for i, id in ipairs(orderedIds) do
        local rank = inSeq[id]
        local included = rank ~= nil
        items[i] = {
            id = id,
            label = ns.Marks.icons[id],
            icon = ns.Marks.ICON_TEXTURE,
            texCoord = ns.Marks.ICON_COORDS[id],
            checked = included,
            toggleDisabled = included and activeCount <= 1,
            rankText = included and (tostring(rank) .. ".") or "-",
            tag = included and nil or "excluded",
            dim = not included,
        }
    end

    return ns.BuildReorderList(sequenceUI, parent, width, {
        items = items,
        isCustom = seq ~= ns.Marks.DEFAULT_SEQUENCE,
        disabled = inCombat,
        disabledText = "|cffff8066Combat lockdown:|r leave combat to reorder or toggle Quick Mark icons.",
        infoText = "Drag or click-to-place icons to set your Next Mark order. Check or uncheck icons to include them in the cycle.",
        onMove = function(id, targetIndex)
            if ns.Marks:MoveInSequence(id, targetIndex) then
                ns:Emit("SETTINGS_CHANGED")
                if ns.SettingsUI then ns.SettingsUI:Refresh() end
            end
        end,
        onToggle = function(id, checked)
            if ns.Marks:ToggleInSequence(id, checked) then
                ns:Emit("SETTINGS_CHANGED")
                if ns.SettingsUI then ns.SettingsUI:Refresh() end
            end
        end,
        onReset = function()
            if ns.Marks:ResetSequence() then
                ns:Emit("SETTINGS_CHANGED")
                if ns.SettingsUI then ns.SettingsUI:Refresh() end
            end
        end,
    })
end
ns.Marks._sequenceUI = sequenceUI

-- === Shared Settings Schema ===

local MARKS_SETTINGS = {
    {
        key = "marks",
        name = "Quick Marks",
        desc = "Configure target-only vs mouseover-first aiming and your quick-mark icon sequence.",
        options = {
            {
                type = "text",
                name = "Current status",
                get = function()
                    return ns.Marks:Describe() .. "  /  Order: " .. ns.Marks:SequenceText()
                end,
            },
            {
                type = "toggle",
                key = "marks.mouseover",
                name = "Prefer mouseover target (with target fallback)",
                desc = "Mark the unit under your cursor first; falls back to your current target when empty.",
                keywords = "marks mouseover target aiming",
                disabled = function() return InCombatLockdown and InCombatLockdown() or false end,
                get = function() return ns.db and ns.db.marks and ns.db.marks.mouseover == true end,
                set = function(val)
                    ns.Marks:Configure(val and "mouseover" or "target")
                end,
            },
            { type = "header", name = "Next Mark Sequence" },
            {
                type = "custom",
                name = "Mark sequence",
                keywords = "marks sequence order skull cross moon square triangle diamond circle star drag reorder",
                build = buildMarkSequencePanel,
            },
            {
                type = "button",
                name = "Reset sequence position",
                desc = "Return Next Mark to the first icon in your sequence.",
                label = "Reset",
                keywords = "marks reset next",
                disabled = function() return InCombatLockdown and InCombatLockdown() or false end,
                onClick = function() ns.Marks:Configure("reset") end,
            },
            {
                type = "button",
                name = "Steam Controller & key bindings",
                desc = "Open the setup card to inspect or assign quick-mark shortcuts.",
                label = "Controller Card",
                keywords = "marks controller bindings keys",
                onClick = function() ns.Controller:Show() end,
            },
        },
    },
}

-- === Slash Commands, Diagnostics & Controller Integration ===

ns:RegisterCommand("marks", function(_, _, option)
    if option == "" then
        return ns.Controller:Show()
    end
    if InCombatLockdown and InCombatLockdown() then
        return ns.Print("Change mark settings outside combat.")
    end
    if not ns.Marks:Configure(option) then
        return ns.Print("Use /mansaber marks on/off, target, mouseover, reset or sequence <unique icon names or IDs 1-8>.")
    end
    ns.Print(ns.Marks:Describe() .. "  /  " .. ns.Marks:SequenceText())
end)
ns:RegisterHelpLine("marks", 30, "Quick marks: marks [on/off, target, mouseover, sequence Skull Cross Moon, reset]")

ns:RegisterDiagProvider("marks", 10, function()
    local key = ns.Controller:Key("SKULL")
    ns.Print("Skull: " .. (key or "unassigned") .. " / " ..
        (key and ns.SafeString(ns.Read(GetBindingAction, key, true)) or "unavailable"))
end)

ns:On("BEFORE_ROUTE_REFRESH", function()
    ns.Marks:SyncButton()
end)

ns.Controller:RegisterRouteProvider("marks", function(ctrl)
    if ns.Enabled("marks") and ns.Marks.button then
        for action in pairs(markActions) do
            ctrl:Route(action, "MansaberToolsMarkButton", action)
        end
    end
end)

ns.Controller:RegisterPressHandler("marks", 10, function(action)
    if markActions[action] then
        -- Mark actions normally arrive as hardware clicks. Never simulate a
        -- protected click from a Lua binding, even outside combat.
        if ns.Enabled("marks") then
            ns.Print("Secure marking unavailable. Check /mansaber diag outside combat.")
        end
        return true
    end
end)

ns.Controller:RegisterCardSection("marks", {
    build = function(ctrl, f, label)
        ctrl.mode = label(20, 358, "", "GameFontNormal")
        ctrl.marksSettings = ns.CreateSmallButton(f, 138, 24, "Marks Settings")
        ctrl.marksSettings:SetPoint("TOPLEFT", 616, -351)
        ctrl.marksSettings:SetScript("OnClick", function()
            if ns.SettingsUI then ns.SettingsUI:Show("marks") end
        end)
    end,
    refresh = function(ctrl)
        if not ctrl.mode then return end
        ctrl.mode:SetText(ns.Marks:Describe() .. "  /  Order: " .. ns.Marks:SequenceText())
    end,
})

ns:RegisterModule("marks", {
    addonName = addonName,
    name = "Marks",
    order = 30,
    combatLockToggle = true,
    defaults = marksDefaults,
    validate = validateMarks,
    open = function() ns.Controller:Show() end,
    statusText = function() return ns.Marks:Describe() .. "  /  " .. ns.Marks:SequenceText() end,
    settings = MARKS_SETTINGS,
})
