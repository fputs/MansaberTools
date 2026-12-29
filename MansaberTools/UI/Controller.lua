local _, ns = ...

local Controller = {
    windows = {},
    _routeProviders = {},
    _pressHandlers = {},
    _gamepadHandlers = {},
    _gamepadUpHandlers = {},
    _closeHooks = {},
    _cardSections = {},
}
ns.Controller = Controller

local clicks = {
    WHO_NEXT = "CLICK MansaberToolsWhoNextButton:LeftButton",
    WHO_SELECTED = "CLICK MansaberToolsWhoSelectedButton:LeftButton",
}
local function binding(action)
    return clicks[action] or ("MANSABERTOOLS_" .. action)
end
Controller.Binding = binding

local function sortedEntries(map)
    local out = {}
    for _, entry in pairs(map) do out[#out + 1] = entry end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    return out
end

function Controller:RegisterRouteProvider(id, order, fn)
    if type(order) == "function" then
        fn, order = order, 50
    end
    self._routeProviders[id] = { id = id, order = order or 50, fn = fn }
end

function Controller:RegisterPressHandler(id, order, fn)
    self._pressHandlers[id] = { id = id, order = order or 50, fn = fn }
end

function Controller:RegisterGamePadHandler(id, order, fn)
    self._gamepadHandlers[id] = { id = id, order = order or 50, fn = fn }
end

function Controller:RegisterGamePadUpHandler(id, fn)
    self._gamepadUpHandlers[id] = fn
end

function Controller:RegisterCloseHook(id, fn)
    self._closeHooks[id] = fn
end

function Controller:RegisterCardSection(id, spec)
    self._cardSections[id] = spec
end

-- A failed read must not look like an unassigned action. Inspect both slots.
local function assignedKey(command)
    if not GetBindingKey then return nil, false end
    local ok, first, second = pcall(GetBindingKey, command)
    if not ok or ns.IsSecret(first) or ns.IsSecret(second) then return nil, false end
    if (first ~= nil and type(first) ~= "string") or (second ~= nil and type(second) ~= "string") then
        return nil, false
    end
    return first or second, true, first and second
end

function Controller:Key(action)
    local key = assignedKey(binding(action))
    return key
end

-- The bindings are static. The player chooses a layer in Steam Input.
-- Remember even rejected presses until release so holding through a state
-- change cannot turn an unavailable action into an accepted one.
local held = {}
function MansaberTools_Press(action, state)
    if state == "up" then held[action] = nil; return end
    if state ~= "down" or held[action] then return end
    held[action] = true
    if not ns.ready or ns.conflict or ns.IsTyping() then return end
    for _, entry in ipairs(sortedEntries(Controller._pressHandlers)) do
        if entry.fn(action) then return end
    end
end

-- The second column of each entry is a suggestion, never a default binding.
local layout = {
    {
        { "SKULL", "F6", "A" }, { "CROSS", "F7", "X" },
        { "MOON", "F8", "Y" }, { "SQUARE", "F9", "B" },
        { "NEXT", "F10", "Up" }, { "CLEAR", "F11", "Down" },
        { "RESET", "CTRL-F10", "Left" },
        { "STAR", "CTRL-F6" }, { "CIRCLE", "CTRL-F7" },
        { "DIAMOND", "CTRL-F8" }, { "TRIANGLE", "CTRL-F9" },
    },
    {
        { "LFG", "SHIFT-F5", "Toggle" },
    },
}

-- Steam sends keyboard shortcuts for marks; LFG and Bags use native gamepad input.

-- Keep the normal suggestions available to their own actions. Prefer single
-- keystrokes that are easy to enter in Steam Input. Avoid letters and Alt.
local alternatives = {}
local reserved = {}
for _, column in ipairs(layout) do
    for _, item in ipairs(column) do reserved[item[2]] = true end
end
for _, modifier in ipairs({ "", "SHIFT-", "CTRL-" }) do
    for i = 11, 1, -1 do
        local key = modifier .. "F" .. i
        if not reserved[key] then alternatives[#alternatives + 1] = key end
    end
    if modifier ~= "SHIFT-" then
        for i = 1, 10 do
            alternatives[#alternatives + 1] = modifier .. "NUMPAD" .. (i % 10)
        end
    end
end

local function owner(key, overrides)
    if not GetBindingAction then return end
    local ok, command = pcall(GetBindingAction, key, overrides)
    if ok and not ns.IsSecret(command) and type(command) == "string" then return command end
end

-- Keep the existing named shortcuts and both binding slots. Route only keys
-- already owned by our actions to secure buttons, with no saved key writes.
-- Out-of-combat gamepad / fishing overrides live on `padRoutes`, which clears
-- itself immediately inside the restricted environment when entering combat so
-- normal combat buttons return instantly without touching Marks' combat routes.
local routes = CreateFrame("Frame")
local padRoutes = CreateFrame("Frame", "MansaberToolsPadRoutes", UIParent, "SecureHandlerStateTemplate")
if RegisterStateDriver and padRoutes and padRoutes.SetAttribute then
    padRoutes:SetAttribute("_onstate-combat", [[
        if newstate == "1" then
            self:ClearBindings()
        end
    ]])
    RegisterStateDriver(padRoutes, "combat", "[combat] 1; 0")
end
local routing = false
local activeRouteTargets = {}
local activePadRoutes = {}

local padRoles = {
    "GamePadCursorLeftClick", "GamePadCursorRightClick",
    "GamePadEmulateAlt", "GamePadEmulateCtrl", "GamePadEmulateShift",
}

local function isForeverGamepadOverride(action)
    return type(action) == "string" and action:match("^CLICK InputFunctionBindingButton_") ~= nil
end

local function isAllowedPadOverride(action)
    if isForeverGamepadOverride(action) then return true end
    if type(action) ~= "string" then return false end
    return action:match("^CLICK MansaberTools") ~= nil
        or action:match("^CLICK BankFrameItem%d+:") ~= nil
        or action:match("^CLICK ReagentBankFrameItem%d+:") ~= nil
        or action:match("^CLICK ContainerFrame%d+Item%d+:") ~= nil
        or action:match("^CLICK GuildBankColumn%d+Button%d+:") ~= nil
end

function Controller:IsPadKeyNotOverridden(padKey)
    if not padKey or padKey == "" then return false end
    local base = owner(padKey, false)
    local active = owner(padKey, true)
    if not base or not active then return false end
    if active ~= "" and active ~= "NONE" and active ~= base and not isAllowedPadOverride(active) then
        return false
    end
    return true
end

function Controller:IsPadKeyOverrideFree(padKey)
    if not self:IsPadKeyNotOverridden(padKey) then return false end
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if get then
        local upper = padKey:upper()
        for _, role in ipairs(padRoles) do
            local ok, key = pcall(get, role)
            if not ok or ns.IsSecret(key) or (type(key) == "string" and key:upper() == upper) then return false end
        end
    end
    return true
end

function Controller:IsPadKeyFree(padKey)
    if not self:IsPadKeyOverrideFree(padKey) then return false end
    local base = owner(padKey, false)
    return base == "" or base == "NONE"
end

function Controller:Route(action, button, click)
    if activeRouteTargets[action] then return end
    local command = binding(action)
    local key, _, secondary = assignedKey(command)
    activeRouteTargets[action] = "CLICK " .. button .. ":" .. click
    for _, slot in ipairs({ key, secondary }) do
        if owner(slot, false) == command and owner(slot, true) == command then
            SetOverrideBindingClick(routes, false, slot, button, click)
        end
    end
end

function Controller:RouteFreePadKey(padKey, button, click)
    if activePadRoutes[padKey] then return false end
    if not self:IsPadKeyFree(padKey) then return false end
    SetOverrideBindingClick(padRoutes, false, padKey, button, click)
    activePadRoutes[padKey] = "CLICK " .. button .. ":" .. click
    return true
end

function Controller:RoutePadKey(padKey, button, click)
    if activePadRoutes[padKey] then return false end
    if not self:IsPadKeyOverrideFree(padKey) then return false end
    local active = owner(padKey, true)
    local usePriority = isForeverGamepadOverride(active)
    SetOverrideBindingClick(padRoutes, usePriority, padKey, button, click)
    activePadRoutes[padKey] = "CLICK " .. button .. ":" .. click
    return true
end

function Controller:RoutePadCommand(padKey, command)
    if not SetOverrideBinding or not command or command == "" then return false end
    if activePadRoutes[padKey] then return false end
    if not self:IsPadKeyOverrideFree(padKey) then return false end
    local active = owner(padKey, true)
    local usePriority = isForeverGamepadOverride(active)
    SetOverrideBinding(padRoutes, usePriority, padKey, command)
    activePadRoutes[padKey] = command
    return true
end

function Controller:RouteActionOutOfCombat(action, button, click)
    if activeRouteTargets[action] then return false end
    local command = binding(action)
    local key, _, secondary = assignedKey(command)
    local routed = false
    activeRouteTargets[action] = "CLICK " .. button .. ":" .. click
    for _, slot in ipairs({ key, secondary }) do
        if not activePadRoutes[slot] then
            local base = owner(slot, false)
            local active = owner(slot, true)
            if base == command and (active == command or isForeverGamepadOverride(active)) then
                local usePriority = isForeverGamepadOverride(active)
                SetOverrideBindingClick(padRoutes, usePriority, slot, button, click)
                activePadRoutes[slot] = "CLICK " .. button .. ":" .. click
                routed = true
            end
        end
    end
    return routed
end

function Controller:RouteActionCommand(action, targetCommand)
    if not SetOverrideBinding or not targetCommand or targetCommand == "" then return false end
    if activeRouteTargets[action] then return false end
    local command = binding(action)
    local key, _, secondary = assignedKey(command)
    local routed = false
    activeRouteTargets[action] = targetCommand
    for _, slot in ipairs({ key, secondary }) do
        if not activePadRoutes[slot] then
            local base = owner(slot, false)
            local active = owner(slot, true)
            if base == command and (active == command or isForeverGamepadOverride(active)) then
                local usePriority = isForeverGamepadOverride(active)
                SetOverrideBinding(padRoutes, usePriority, slot, targetCommand)
                activePadRoutes[slot] = targetCommand
                routed = true
            end
        end
    end
    return routed
end

local function installRoutes()
    ClearOverrideBindings(routes)
    if padRoutes then ClearOverrideBindings(padRoutes) end
    wipe(activeRouteTargets)
    wipe(activePadRoutes)
    for _, entry in ipairs(sortedEntries(Controller._routeProviders)) do
        entry.fn(Controller)
    end
end

function Controller:RefreshRoutes()
    if routing or not ns.ready or (InCombatLockdown and InCombatLockdown()) then return end
    ns:Emit("BEFORE_ROUTE_REFRESH")
    if not ClearOverrideBindings or not SetOverrideBindingClick then return end
    routing = true
    local ok, reason = pcall(installRoutes)
    routing = false
    if not ok then ns.Print("Key setup failed: " .. (ns.SafeString(reason) or "unknown error")) end
end

routes:RegisterEvent("UPDATE_BINDINGS")
routes:RegisterEvent("PLAYER_REGEN_ENABLED")
routes:RegisterEvent("PLAYER_ENTERING_WORLD")
routes:RegisterEvent("GROUP_ROSTER_UPDATE")
routes:SetScript("OnEvent", function(_, event)
    if event == "GROUP_ROSTER_UPDATE" then
        ns:Emit("BEFORE_ROUTE_REFRESH")
    else
        Controller:RefreshRoutes()
    end
end)
ns:On("ADDON_READY", function() Controller:RefreshRoutes() end)
ns:On("SETTINGS_CHANGED", function() Controller:RefreshRoutes() end)
ns:On("ROUTE_REFRESH", function() Controller:RefreshRoutes() end)

-- Observe native gamepad input only while our windows are visible. Steam grip
-- layers send keyboard commands instead. Consume only buttons actively handled
-- by an open module window (restoring propagation on release).
local consumedPadButtons = {}

local function restorePropagation(frame)
    if not frame or not frame.SetPropagateKeyboardInput then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if not next(consumedPadButtons) then
        frame:SetPropagateKeyboardInput(true)
    end
end

local function onGamePadButtonDown(self, button)
    if ns.IsSecret(button) or type(button) ~= "string" or not ns.ready or ns.conflict then return end
    if not IsModifierKeyDown then return end
    local modified = IsModifierKeyDown()
    local isTrigger = (button == "PADLTRIGGER" or button == "PADRTRIGGER")
    if isTrigger and consumedPadButtons[button] then
        if not (InCombatLockdown and InCombatLockdown()) and self.SetPropagateKeyboardInput then
            self:SetPropagateKeyboardInput(false)
        end
        return
    end
    if not isTrigger and (ns.IsSecret(modified) or modified) then
        if not (InCombatLockdown and InCombatLockdown()) and self.SetPropagateKeyboardInput then
            self:SetPropagateKeyboardInput(true)
        end
        return
    end

    local handled = false
    local allowed = isTrigger and Controller:IsPadKeyNotOverridden(button) or Controller:IsPadKeyOverrideFree(button)
    if not (InCombatLockdown and InCombatLockdown()) and not (ns.IsTyping and ns.IsTyping()) and allowed then
        for _, entry in ipairs(sortedEntries(Controller._gamepadHandlers)) do
            if entry.fn(button) then
                handled = true
                break
            end
        end
    end

    if not (InCombatLockdown and InCombatLockdown()) and self.SetPropagateKeyboardInput then
        self:SetPropagateKeyboardInput(not handled)
    end
    if handled then
        consumedPadButtons[button] = true
        return
    end

    if ns.IsSecret(modified) or modified then return end
    if button ~= "PAD2" or not Controller:IsPadKeyFree("PAD2") then return end

    -- Cancel our own edits without saving. Leave chat and other addons alone.
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if ns.IsSecret(focus) then return end
    if focus then
        local parent = focus
        while parent and not Controller.windows[parent] do
            if not parent.GetParent or (parent.IsForbidden and parent:IsForbidden()) then return end
            parent = parent:GetParent()
        end
        if not parent then return end
        focus:ClearFocus()
    end

    local skip = {}
    for _, hook in pairs(Controller._closeHooks) do
        local special = hook()
        if special then skip[special] = true end
    end
    for window in pairs(Controller.windows) do
        if window:IsShown() and not skip[window] then window:Hide() end
    end
end

local function onGamePadButtonUp(self, button)
    if ns.IsSecret(button) or type(button) ~= "string" then return end
    for _, fn in pairs(Controller._gamepadUpHandlers) do
        fn(button)
    end
    local wasConsumed = consumedPadButtons[button]
    consumedPadButtons[button] = nil
    if InCombatLockdown and InCombatLockdown() then return end
    if self.SetPropagateKeyboardInput then
        if wasConsumed then
            self:SetPropagateKeyboardInput(false)
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function() restorePropagation(self) end)
            else
                restorePropagation(self)
            end
        else
            restorePropagation(self)
        end
    end
end

function Controller:AnyWindowShown()
    for window in pairs(self.windows) do
        if window and window.IsShown and window:IsShown() then
            return true
        end
    end
    return false
end

local function updateListener()
    local anyShown = Controller:AnyWindowShown()
    if Controller.listener then
        if anyShown then
            Controller.listener:Show()
        else
            wipe(consumedPadButtons)
            restorePropagation(Controller.listener)
            Controller.listener:Hide()
        end
    end
    if ns.ready and not (InCombatLockdown and InCombatLockdown()) then
        Controller:RefreshRoutes()
    end
end

function Controller:TrackWindow(window)
    self.windows[window] = true
    window:HookScript("OnShow", updateListener)
    window:HookScript("OnHide", updateListener)
end

local listener = CreateFrame("Frame", nil, UIParent)
listener:SetFrameStrata("DIALOG")
listener:Hide()
local function prepareListener()
    if ns.conflict then return end
    if not listener.EnableGamePadButton or not listener.SetPropagateKeyboardInput then return end
    if InCombatLockdown and InCombatLockdown() then
        listener:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    listener:UnregisterEvent("PLAYER_REGEN_ENABLED")
    wipe(consumedPadButtons)
    listener:SetPropagateKeyboardInput(true)
    listener:SetScript("OnGamePadButtonDown", onGamePadButtonDown)
    listener:SetScript("OnGamePadButtonUp", onGamePadButtonUp)
    listener:EnableGamePadButton(true)
    Controller.listener = listener
    updateListener()
end

ns:On("ADDON_READY", prepareListener)
listener:SetScript("OnEvent", prepareListener)

-- Use the same checks for the preview and again immediately before each write.
-- A temporary override can hide an ordinary binding, or occupy a free key.
local function assignment(action, suggested)
    local command = binding(action)
    local key, readable = assignedKey(command)
    local check = key or suggested
    local base, active = owner(check, false), owner(check, true)
    if not readable or not base or not active then return check .. " (?)" end
    if activeRouteTargets[action] and base == command and active == activeRouteTargets[action] then
        active = command
    end
    if (base ~= "" and base ~= command) or (active ~= "" and active ~= command) then
        return "|cffff8066" .. check .. " busy|r", not key and "busy" or nil
    end
    if key then return "|cff72df92" .. key .. "|r" end
    if base ~= "" or active ~= "" then return check .. " (?)" end
    return "|cffffd264" .. check .. "|r", "free"
end

local scopes = { [1] = "Account", [2] = "Character" }
local function writableSet()
    local locked = InCombatLockdown and InCombatLockdown()
    if not ns.ready or ns.conflict or not InCombatLockdown or ns.IsSecret(locked) or locked then
        return nil, "Set up shortcuts outside combat."
    end
    local ok, set = pcall(GetCurrentBindingSet)
    if not ok or ns.IsSecret(set) or not scopes[set] or not SetBinding or not SaveBindings
        or not GetBindingKey or not GetBindingAction then
        return nil, "Automatic setup unavailable. Use Key Bindings."
    end
    return set
end

function Controller:ApplyFreeKeys()
    local set = writableSet()
    if not set or set ~= self.previewSet then
        self:Refresh()
        return ns.Print("Binding setup changed or unavailable. Review the card and try again.")
    end
    local preview = self.preview
    local added, skipped, failed = 0, 0, 0
    for _, column in ipairs(layout) do
        for _, item in ipairs(column) do
            local action = item[1]
            local key = preview[action]
            if not key or writableSet() ~= set or select(2, assignment(action, key)) ~= "free" then
                skipped = skipped + 1
            else
                local command = binding(action)
                local ok, result = pcall(SetBinding, key, command)
                if ok and not ns.IsSecret(result) and result ~= false and owner(key, false) == command then
                    added = added + 1
                else
                    failed = failed + 1
                end
            end
        end
    end
    local summary = string.format("%s shortcuts: %d added, %d skipped, %d failed.", scopes[set], added, skipped, failed)
    if added > 0 then
        local ok, result = false, nil
        if writableSet() == set then ok, result = pcall(SaveBindings, set) end
        if not ok or ns.IsSecret(result) or result == false then
            summary = summary .. " Could not save. Check Key Bindings before reloading."
        end
        self:RefreshRoutes()
    end
    ns.Print(summary)
    self:Refresh()
    ns:Emit("BINDINGS_APPLIED")
end

function Controller:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    local count, replacements, cursor = 0, 0, 1
    local preview = {}
    for _, column in ipairs(layout) do
        for _, item in ipairs(column) do
            local action, key = item[1], item[2]
            local text, status = assignment(action, key)
            if status == "busy" then
                while cursor <= #alternatives do
                    local candidate = alternatives[cursor]
                    cursor = cursor + 1
                    if owner(candidate, false) == "" and owner(candidate, true) == "" then
                        key, status = candidate, "free"
                        text = "|cffffd264" .. key .. " *|r"
                        replacements = replacements + 1
                        break
                    end
                end
            end
            self.keyText[action]:SetText(text)
            if status == "free" then
                preview[action] = key
                count = count + 1
            end
        end
    end
    local set, reason = writableSet()
    self.previewSet, self.preview = set, preview
    self.applyKeys:SetEnabled(set ~= nil and count > 0)
    self.bindingInfo:SetText(reason or string.format("%s  /  %d free suggestions (%d alternate)  /  Existing keys stay unchanged.", scopes[set], count, replacements))
    for _, section in pairs(self._cardSections) do
        if section.refresh then section.refresh(self) end
    end
end

function Controller:Build()
    local f = CreateFrame("Frame", "MansaberToolsController", UIParent, "BackdropTemplate")
    self.frame = f
    f:Hide()
    f:SetFrameStrata("DIALOG")
    f:SetSize(776, 572)
    f:SetPoint("CENTER")
    f:EnableMouse(true)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
    f:SetBackdropColor(0.05, 0.07, 0.11, 0.98)
    f:SetBackdropBorderColor(0.35, 0.42, 0.55, 1)
    if UISpecialFrames then table.insert(UISpecialFrames, "MansaberToolsController") end
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)

    local function label(x, y, text, font)
        local line = f:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
        line:SetPoint("TOPLEFT", x, -y)
        line:SetText(text)
        return line
    end
    self._label = label

    label(20, 16, "Steam Controller   /   Mansaber Tools", "GameFontNormalLarge")
    label(20, 44, "Key Bindings > AddOns > Mansaber Tools     |cff72df92Assigned|r     |cffffd264Suggested     * Alternate|r     |cffff8066Busy|r")
    label(20, 76, "Quick Marks    /    Optional grip or key binds", "GameFontNormal")
    label(398, 76, "Native Gamepad UI    /    LFG & Bags", "GameFontNormal")
    self.keyText = {}
    for i, column in ipairs(layout) do
        local x = i == 1 and 20 or 398
        for j, item in ipairs(column) do
            local y = 82 + j * 20
            label(x, y, item[3] or "")
            label(x + 54, y, _G["BINDING_NAME_" .. binding(item[1])])
            self.keyText[item[1]] = label(x + 220, y, "")
        end
    end
    label(398, 134, "No Steam Action Set Layer needed for windows:")
    label(398, 158, "LFG:  D-Pad Nav  ·  LB/RB Tabs  ·  A Details")
    label(398, 178, "          X Secure /who  ·  Y Actions  ·  B Back")
    label(398, 206, "Bags: D-Pad Grid  ·  A Use/Sell  ·  X Pick Up")
    label(398, 226, "          Y Item Menu  ·  LT/RT Focus  ·  B Back")
    label(398, 254, "Fishing: Bind 'Fishing button' in Key Bindings")
    label(398, 276, "Configure gamepad options in /mansaber settings.")

    if next(self._cardSections) then
        for _, section in pairs(self._cardSections) do
            if section.build then section.build(self, f, label) end
        end
    else
        label(20, 358, "Enable MansaberTools_Marks in AddOns to configure quick marks.", "GameFontDisableSmall")
    end

    self:TrackWindow(f)
    label(20, 466, "Keep enemy targeting on the base layout. Use the right pad as a mouse for mouseover marks.")
    label(20, 490, "Bare gamepad B closes all Mansaber windows when free. Grip + B uses the layer's key.")
    self.bindingInfo = label(20, 532, "", "GameFontNormal")
    self.applyKeys = ns.CreateSmallButton(f, 160, 26, "Apply free keys")
    self.applyKeys:SetPoint("TOPRIGHT", -22, -525)
    self.applyKeys:SetScript("OnClick", function() Controller:ApplyFreeKeys() end)
    f:RegisterEvent("UPDATE_BINDINGS")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function() Controller:Refresh() end)
end

function Controller:Show()
    if not self.frame then self:Build() end
    self.frame:Show()
    self:Refresh()
end

function Controller:Hide()
    if self.frame then self.frame:Hide() end
end

ns:On("SETTINGS_CHANGED", function() Controller:Refresh() end)
ns:On("MARKS_CHANGED", function() Controller:Refresh() end)
