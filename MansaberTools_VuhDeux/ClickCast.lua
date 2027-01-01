local ns = MansaberTools

ns.VuhDeux = ns.VuhDeux or {}
local ClickCast = {
    pendingApply = false,
}
ns.VuhDeux.ClickCast = ClickCast

ClickCast.BUTTONS = {
    { id = "1", label = "Left Click" },
    { id = "2", label = "Right Click" },
    { id = "3", label = "Middle Click" },
    { id = "4", label = "Button 4" },
    { id = "5", label = "Button 5" },
}

-- Canonical WoW SecureButton_GetModifierPrefix order: alt-, ctrl-, shift-.
ClickCast.MODIFIERS = {
    { prefix = "", label = "None" },
    { prefix = "shift-", label = "Shift" },
    { prefix = "ctrl-", label = "Ctrl" },
    { prefix = "alt-", label = "Alt" },
}

ClickCast.ALL_MODIFIERS = {
    { prefix = "", label = "None" },
    { prefix = "shift-", label = "Shift" },
    { prefix = "ctrl-", label = "Ctrl" },
    { prefix = "alt-", label = "Alt" },
    { prefix = "ctrl-shift-", label = "Ctrl+Shift" },
    { prefix = "alt-shift-", label = "Alt+Shift" },
    { prefix = "alt-ctrl-", label = "Alt+Ctrl" },
    { prefix = "alt-ctrl-shift-", label = "Alt+Ctrl+Shift" },
}

ClickCast.ACTIONS = {
    { id = "none", label = "Default / None" },
    { id = "spell", label = "Cast Spell" },
    { id = "target", label = "Target Unit" },
    { id = "focus", label = "Set Focus" },
    { id = "menu", label = "Unit Menu" },
    { id = "macro", label = "Macro" },
}

local VALID_BUTTONS = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, ["5"] = true }
local VALID_MODS = {
    [""] = true,
    ["shift-"] = true,
    ["ctrl-"] = true,
    ["alt-"] = true,
    ["ctrl-shift-"] = true,
    ["alt-shift-"] = true,
    ["alt-ctrl-"] = true,
    ["alt-ctrl-shift-"] = true,
}
local VALID_ACTIONS = { none = true, spell = true, target = true, focus = true, menu = true, macro = true }

local MOUSE_BUTTON_MAP = {
    LeftButton = "1",
    RightButton = "2",
    MiddleButton = "3",
    Button4 = "4",
    Button5 = "5",
}

local SHORT_BUTTON_LABELS = {
    ["1"] = "Left",
    ["2"] = "Right",
    ["3"] = "Middle",
    ["4"] = "Button 4",
    ["5"] = "Button 5",
}

local MOD_DISPLAY_LABELS = {
    [""] = "",
    ["shift-"] = "Shift",
    ["ctrl-"] = "Ctrl",
    ["alt-"] = "Alt",
    ["ctrl-shift-"] = "Ctrl+Shift",
    ["alt-shift-"] = "Alt+Shift",
    ["alt-ctrl-"] = "Alt+Ctrl",
    ["alt-ctrl-shift-"] = "Alt+Ctrl+Shift",
}

local MOD_ORDER_INDEX = {}
for i, m in ipairs(ClickCast.ALL_MODIFIERS) do
    MOD_ORDER_INDEX[m.prefix] = i
end

ClickCast.VALID_ACTIONS = VALID_ACTIONS

function ClickCast.MapMouseButton(mouseButton)
    return MOUSE_BUTTON_MAP[mouseButton]
end

-- Build the exact canonical modifier prefix matching Blizzard's SecureButton_GetModifierPrefix.
function ClickCast.GetCurrentModifierPrefix()
    local prefix = ""
    if IsShiftKeyDown and IsShiftKeyDown() then
        prefix = "shift-" .. prefix
    end
    if IsControlKeyDown and IsControlKeyDown() then
        prefix = "ctrl-" .. prefix
    end
    if IsAltKeyDown and IsAltKeyDown() then
        prefix = "alt-" .. prefix
    end
    return prefix
end

function ClickCast.FormatBindingKey(modPrefix, buttonId)
    local btnLabel = SHORT_BUTTON_LABELS[buttonId] or ("Button " .. tostring(buttonId))
    local modLabel = MOD_DISPLAY_LABELS[modPrefix or ""] or ""
    if modLabel ~= "" then
        return modLabel .. "+" .. btnLabel
    end
    return btnLabel
end

local function cfg()
    return ns.db and ns.db.vuhdeux
end

function ClickCast.MakeKey(modPrefix, buttonId)
    if not VALID_MODS[modPrefix] or not VALID_BUTTONS[buttonId] then
        return nil
    end
    return modPrefix .. buttonId
end

function ClickCast.ParseKey(key)
    if type(key) ~= "string" then return nil, nil end
    local mod, btn = key:match("^([a-z%-]-)([1-5])$")
    if mod and VALID_MODS[mod] and VALID_BUTTONS[btn] then
        return mod, btn
    end
    return nil, nil
end

function ClickCast:GetSpecSuffix()
    if GetSpecialization then
        local ok, idx = pcall(GetSpecialization)
        if ok and not ns.IsSecret(idx) and type(idx) == "number" and idx >= 1 then
            if GetSpecializationInfo then
                local ok2, specID, specName = pcall(GetSpecializationInfo, idx)
                if ok2 and not ns.IsSecret(specID) and type(specID) == "number" and specID > 0 then
                    local cleanName = ns.SafeString(specName)
                    return "spec" .. tostring(specID), cleanName or ("Spec " .. tostring(idx))
                end
            end
            return "spec" .. tostring(idx), "Spec " .. tostring(idx)
        end
    end
    if GetActiveTalentGroup then
        local ok, grp = pcall(GetActiveTalentGroup)
        if ok and not ns.IsSecret(grp) and type(grp) == "number" and grp >= 1 then
            return "talent" .. tostring(grp), "Spec " .. tostring(grp)
        end
    end
    return "default", nil
end

function ClickCast:GetProfileKey()
    local charName = ns.GetPlayerFullName() or "Player"
    local charKey = ns.NormalizeKey(charName) or "player"
    local suffix, specLabel = self:GetSpecSuffix()
    return charKey .. ":" .. suffix, charName, specLabel
end

function ClickCast:GetProfileLabel()
    local _, charName, specLabel = self:GetProfileKey()
    if specLabel and specLabel ~= "" then
        return charName .. " · " .. specLabel
    end
    return charName
end

function ClickCast:GetBindings(create)
    local c = cfg()
    if not c then return {} end
    c.profiles = c.profiles or {}
    local key = self:GetProfileKey()
    if not c.profiles[key] and create then
        c.profiles[key] = {}
    end
    return c.profiles[key] or {}
end

function ClickCast:GetEntry(modPrefix, buttonId)
    local k = ClickCast.MakeKey(modPrefix, buttonId)
    if not k then return nil end
    local profile = self:GetBindings(false)
    return profile[k]
end

function ClickCast:GetDefaultEntry(modPrefix, buttonId)
    if modPrefix == "" and buttonId == "1" then
        return { action = "target", value = "", isDefault = true }
    end
    if modPrefix == "alt-" and buttonId == "2" then
        return { action = "menu", value = "", isDefault = true }
    end
    return { action = "none", value = "", isDefault = true }
end

function ClickCast:GetEffectiveEntry(bindings, modPrefix, buttonId)
    local k = ClickCast.MakeKey(modPrefix, buttonId)
    local entry = k and bindings and bindings[k]
    if entry and VALID_ACTIONS[entry.action] and entry.action ~= "none" then
        return entry
    end
    return self:GetDefaultEntry(modPrefix, buttonId)
end

-- Sanitize macro text for unit-button click-casting. Never inject @mouseover.
function ClickCast.ContainsMouseover(text)
    if type(text) ~= "string" then return false end
    local low = string.lower(text)
    return low:find("@mouseover", 1, true) ~= nil
        or low:find("target=mouseover", 1, true) ~= nil
end

function ClickCast.ResolveMacro(macroText, unit)
    if type(macroText) ~= "string" or macroText == "" then return "" end
    local targetUnit = ns.SafeString(unit) or "player"
    local out = macroText:gsub("{[Uu][Nn][Ii][Tt]}", targetUnit)
    out = out:gsub("@[Uu][Nn][Ii][Tt]", "@" .. targetUnit)
    return out
end

function ClickCast:SetEntry(modPrefix, buttonId, action, value)
    local k = ClickCast.MakeKey(modPrefix, buttonId)
    if not k then return false, "Invalid mouse button or modifier." end
    if not VALID_ACTIONS[action] then return false, "Invalid action type." end

    local cleanVal = strtrim(tostring(value or ""))
    if action == "spell" and cleanVal == "" then
        return false, "Enter a spell name."
    end
    if action == "macro" then
        if cleanVal == "" then
            return false, "Enter macro text."
        end
        if ClickCast.ContainsMouseover(cleanVal) then
            return false, "Mouseover macros are disabled; use {unit} or @unit instead."
        end
    end

    local profile = self:GetBindings(true)
    if action == "none" then
        profile[k] = nil
    else
        profile[k] = {
            action = action,
            value = (action == "spell" or action == "macro") and cleanVal or "",
        }
    end
    ns:Emit("VUHDEUX_BINDINGS_CHANGED")
    ns:Emit("SETTINGS_CHANGED")
    return true
end

function ClickCast:ClearEntry(modPrefix, buttonId)
    return self:SetEntry(modPrefix, buttonId, "none", "")
end

function ClickCast:ResetProfile()
    local c = cfg()
    if not c or not c.profiles then return end
    local key = self:GetProfileKey()
    c.profiles[key] = {}
    ns:Emit("VUHDEUX_BINDINGS_CHANGED")
    ns:Emit("SETTINGS_CHANGED")
end

function ClickCast:GetClickRegistration()
    local c = cfg()
    local mode = (c and c.clickOn) or "auto"
    if mode == "down" then
        return "AnyDown"
    elseif mode == "up" then
        return "AnyUp"
    end
    local keyDown = GetCVarBool and ns.Read(GetCVarBool, "ActionButtonUseKeyDown")
    return keyDown and "AnyDown" or "AnyUp"
end

function ClickCast:ApplyToButton(btn, unit)
    if not btn or not btn.SetAttribute then return false end
    if InCombatLockdown and InCombatLockdown() then
        self.pendingApply = true
        return false
    end

    local reg = self:GetClickRegistration()
    if btn.RegisterForClicks then
        -- Register both Up and Down so SecureActionButton_OnClick always receives
        -- the matching phase (whether firing on key-down or mouse-up) and never
        -- silently drops clicks when ActionButtonUseKeyDown / isSecureMousePress differ.
        btn:RegisterForClicks("AnyUp", "AnyDown")
    end
    btn:SetAttribute("useOnKeyDown", reg == "AnyDown")

    local bindings = self:GetBindings(false)
    local resolvedUnit = unit or (btn.GetAttribute and ns.SafeString(btn:GetAttribute("unit"))) or "player"

    for _, mod in ipairs(ClickCast.ALL_MODIFIERS) do
        local p = mod.prefix
        for _, b in ipairs(ClickCast.BUTTONS) do
            local id = b.id
            local eff = self:GetEffectiveEntry(bindings, p, id)
            local typeAttr = p .. "type" .. id
            local spellAttr = p .. "spell" .. id
            local macroAttr = p .. "macrotext" .. id

            if eff.action == "spell" and eff.value and eff.value ~= "" then
                btn:SetAttribute(typeAttr, "spell")
                btn:SetAttribute(spellAttr, eff.value)
                btn:SetAttribute(macroAttr, nil)
            elseif eff.action == "target" then
                btn:SetAttribute(typeAttr, "target")
                btn:SetAttribute(spellAttr, nil)
                btn:SetAttribute(macroAttr, nil)
            elseif eff.action == "focus" then
                btn:SetAttribute(typeAttr, "focus")
                btn:SetAttribute(spellAttr, nil)
                btn:SetAttribute(macroAttr, nil)
            elseif eff.action == "menu" then
                btn:SetAttribute(typeAttr, "togglemenu")
                btn:SetAttribute(spellAttr, nil)
                btn:SetAttribute(macroAttr, nil)
            elseif eff.action == "macro" and eff.value and eff.value ~= "" then
                btn:SetAttribute(typeAttr, "macro")
                btn:SetAttribute(spellAttr, nil)
                btn:SetAttribute(macroAttr, ClickCast.ResolveMacro(eff.value, resolvedUnit))
            else
                btn:SetAttribute(typeAttr, nil)
                btn:SetAttribute(spellAttr, nil)
                btn:SetAttribute(macroAttr, nil)
            end
        end
    end

    return true
end

function ClickCast:ApplyAll(buttons)
    if InCombatLockdown and InCombatLockdown() then
        self.pendingApply = true
        return false
    end
    self.pendingApply = false
    if not buttons then return true end
    for i = 1, #buttons do
        local btn = buttons[i]
        if btn then
            self:ApplyToButton(btn, btn._unit)
        end
    end
    return true
end

function ClickCast:CountCustomBindings()
    local bindings = self:GetBindings(false)
    local n = 0
    for _, entry in pairs(bindings) do
        if type(entry) == "table" and entry.action and entry.action ~= "none" then
            n = n + 1
        end
    end
    return n
end

function ClickCast:GetSortedCustomBindings()
    local bindings = self:GetBindings(false)
    local list = {}
    for key, entry in pairs(bindings) do
        if type(entry) == "table" and entry.action and entry.action ~= "none" then
            local mod, btn = ClickCast.ParseKey(key)
            if mod ~= nil and btn ~= nil then
                list[#list + 1] = {
                    key = key,
                    modPrefix = mod,
                    buttonId = btn,
                    comboLabel = ClickCast.FormatBindingKey(mod, btn),
                    action = entry.action,
                    value = entry.value or "",
                }
            end
        end
    end
    table.sort(list, function(a, b)
        local ma = MOD_ORDER_INDEX[a.modPrefix] or 99
        local mb = MOD_ORDER_INDEX[b.modPrefix] or 99
        if ma ~= mb then return ma < mb end
        return a.buttonId < b.buttonId
    end)
    return list
end

function ClickCast:FindBindingsForSpell(castValue)
    if type(castValue) ~= "string" or castValue == "" then return {} end
    local target = string.lower(strtrim(castValue))
    local sorted = self:GetSortedCustomBindings()
    local out = {}
    for i = 1, #sorted do
        local b = sorted[i]
        if b.action == "spell" and string.lower(strtrim(b.value or "")) == target then
            out[#out + 1] = b
        end
    end
    return out
end

function ClickCast:FindBindingsForAction(action)
    if type(action) ~= "string" or action == "" or action == "none" then return {} end
    local sorted = self:GetSortedCustomBindings()
    local out = {}
    for i = 1, #sorted do
        if sorted[i].action == action then
            out[#out + 1] = sorted[i]
        end
    end
    return out
end
