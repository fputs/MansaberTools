local H = dofile("tests/harness.lua")

local function setup(set)
    local state = {set=set, writes={}, saves={}, overrides={}}
    local n = H.load(nil, function()
        _G.GetCurrentBindingSet = function() return state.set end
        _G.GetBindingAction = function(key, includeOverrides)
            if includeOverrides and state.overrides[key] ~= nil then return state.overrides[key] end
            return H.bindings[key] or ""
        end
        _G.SetBinding = function(key, command)
            table.insert(state.writes, key)
            assert(not H.combat and not H.bindings[key] and not state.overrides[key])
            assert(command and not H.keys[command])
            H.bindings[key], H.keys[command] = command, key
            H.fire("UPDATE_BINDINGS")
            return true
        end
        _G.SaveBindings = function(id) table.insert(state.saves, id) end
    end)
    return n.Controller, state
end

local function click(card)
    -- Run the handler even when disabled to exercise the final safety checks.
    card.applyKeys:GetScript("OnClick")()
end

local card, state = setup(2)
H.keys.MANSABERTOOLS_SKULL = "PAD1"
H.bindings.PAD1 = "MANSABERTOOLS_SKULL"
H.bindings.F7 = "ACTIONBUTTON1"
state.overrides.F7 = "" -- Hidden base binding.
state.overrides.F8 = "OTHER_ADDON"
local getKey = GetBindingKey
_G.GetBindingKey = function(command)
    if command == "MANSABERTOOLS_SQUARE" then return nil, "PAD2" end
    return getKey(command)
end
SlashCmdList.MANSABER("controller")
assert(#state.writes == 0 and #state.saves == 0)
assert(card.bindingInfo:GetText():find("Character") and card.bindingInfo:GetText():find("10 free"))
assert(card.keyText.CROSS:GetText():find("F5 *", 1, true) and card.keyText.MOON:GetText():find("F4 *", 1, true))
assert(card.preview.CROSS == "F5" and card.preview.MOON == "F4")
assert(card.keyText.SQUARE:GetText():find("PAD2"))
-- Conflict appears after preview without an UPDATE_BINDINGS event.
H.bindings.F11 = "TOGGLEBAGS"
click(card)
assert(#state.writes == 9 and #state.saves == 1 and state.saves[1] == 2)
assert(H.bindings.F5 == "MANSABERTOOLS_CROSS" and H.bindings.F4 == "MANSABERTOOLS_MOON")
assert(not H.bindings.F6 and H.bindings.F7 == "ACTIONBUTTON1")
assert(not H.bindings.F8 and not H.bindings.F9 and H.bindings.F11 == "TOGGLEBAGS")
assert(H.bindings.F10 == "MANSABERTOOLS_NEXT")
assert(H.bindings["SHIFT-F5"] == "MANSABERTOOLS_LFG")
assert(H.printed[#H.printed]:find("9 added, 3 skipped, 0 failed"))
-- A newly busy key was skipped. Only a fresh click can accept its replacement.
assert(card.applyKeys:IsEnabled() and card.preview.CLEAR == "F3" and not H.bindings.F3)
click(card)
assert(#state.writes == 10 and state.writes[10] == "F3" and #state.saves == 2)
H.bindings.F11 = nil
H.fire("UPDATE_BINDINGS")
assert(not card.applyKeys:IsEnabled() and H.keys.MANSABERTOOLS_CLEAR == "F3")
click(card)
assert(#state.writes == 10 and #state.saves == 2)

-- Skip blocked, overridden and unreadable alternatives. Don't redistribute
-- the remaining suggestions if UPDATE_BINDINGS fires between writes.
card, state = setup(1)
H.bindings.F5, H.bindings.F4 = "PARTY4", "PARTY3"
state.overrides.F3, state.overrides.F2, state.overrides.F1 = "OTHER", H.secret("other"), "PLAYER"
H.bindings.F6, H.bindings.F7 = "ONE", "TWO"
H.bindings.NUMPAD1 = "ACTION"
card:Show()
assert(card.preview.SKULL == "NUMPAD2" and card.preview.CROSS == "NUMPAD3")
H.bindings.NUMPAD2 = "LATE"
click(card)
assert(H.bindings.NUMPAD2 == "LATE" and not H.keys.MANSABERTOOLS_SKULL)
assert(H.bindings.NUMPAD3 == "MANSABERTOOLS_CROSS" and card.preview.SKULL == "NUMPAD4")
assert(#state.writes == 11 and #state.saves == 1)

-- Simulate a heavily customized profile with every preferred shortcut taken.
card, state = setup(1)
card:Show()
for _, key in pairs(card.preview) do H.bindings[key] = "EXISTING" end
card:Refresh()
local unique = {}
for action, key in pairs(card.preview) do
    assert(not unique[key] and not H.bindings[key] and card.keyText[action]:GetText():find("*", 1, true))
    unique[key] = true
end
click(card)
assert(#state.writes == 12 and #state.saves == 1)
for _, key in ipairs(state.writes) do assert(unique[key]) end

-- No safe alternative means no write and no save.
card, state = setup(1)
_G.GetBindingAction = function() return "BUSY" end
card:Show()
assert(card.keyText.SKULL:GetText():find("busy") and not card.applyKeys:IsEnabled())
click(card)
assert(#state.writes == 0 and #state.saves == 0)

card, state = setup(1)
card:Show()
H.setCombat(true)
assert(not card.applyKeys:IsEnabled())
click(card)
H.setCombat(false)
assert(card.applyKeys:IsEnabled() and #state.writes == 0 and #state.saves == 0)
state.set = 2
click(card)
assert(#state.writes == 0 and card.bindingInfo:GetText():find("Character"))
state.set = 1
H.fire("UPDATE_BINDINGS")
click(card)
assert(#state.writes == 12 and #state.saves == 1 and state.saves[1] == 1)

card, state = setup(0)
card:Show()
click(card)
state.set = H.secret(1)
card:Refresh()
click(card)
state.set = 1
_G.SaveBindings = nil
card:Refresh()
click(card)
assert(not card.applyKeys:IsEnabled() and #state.writes == 0 and #state.saves == 0)

card, state = setup(1)
local readKey, readAction = GetBindingKey, GetBindingAction
_G.GetBindingKey = function(command)
    if command == "MANSABERTOOLS_SKULL" then return H.secret("private") end
    if command == "MANSABERTOOLS_CROSS" then error("unavailable") end
    return readKey(command)
end
_G.GetBindingAction = function(key, overrides)
    if key == "F8" then return nil end
    if key == "F9" then return H.secret("private") end
    if key == "F10" then error("unavailable") end
    return readAction(key, overrides)
end
_G.SaveBindings = function() error("save unavailable") end
card:Show()
click(card)
assert(#state.writes == 7 and state.writes[1] == "F11")
assert(H.printed[#H.printed]:find("Could not save"))

card, state = setup(1)
_G.SetBinding = function(key)
    if key == "F6" then error("restricted") end
    if key == "F7" then return true end -- No change on readback.
    return false
end
card:Show()
click(card)
assert(#state.saves == 0 and H.printed[#H.printed]:find("12 failed"))
assert(#H.errors == 0, H.errors[1])
print("Opt-in bindings, existing keys, overrides, lockdown and save failures passed")

-- Existing named WoW bindings (including a secondary key) should dispatch a
-- hardware click after login, without rewriting any of the player's keys.
local n = H.load(nil, function()
    H.keys.MANSABERTOOLS_SKULL = "F6"
    H.keys.MANSABERTOOLS_NEXT = "NUMPAD3"
    H.keys.MANSABERTOOLS_CLEAR = "NUMPAD4"
    H.keys.MANSABERTOOLS_CROSS = "F7"
    H.bindings.F6, H.bindings.PAD1 = "MANSABERTOOLS_SKULL", "MANSABERTOOLS_SKULL"
    H.bindings.NUMPAD3, H.bindings.NUMPAD4 = "MANSABERTOOLS_NEXT", "MANSABERTOOLS_CLEAR"
    H.bindings.F7, H.routes.F7 = "MANSABERTOOLS_CROSS", "OTHER_ADDON"
    local key = GetBindingKey
    _G.GetBindingKey = function(command)
        if command == "MANSABERTOOLS_SKULL" then return "F6", "PAD1" end
        return key(command)
    end
    _G.SetBinding = function() error("Unexpected binding change") end
    _G.SaveBindings = function() error("Unexpected save") end
end)
local function tap(key)
    local action = assert(GetBindingAction(key, true):match("^CLICK MansaberToolsMarkButton:(%u+)$"))
    H.markEdge(action, true)
    H.markEdge(action, true)
    H.markEdge(action, false)
end
assert(H.routes.F7 == "OTHER_ADDON" and H.routes.PAD1 == H.routes.F6)
assert(GetBindingAction("F6", false) == "MANSABERTOOLS_SKULL")
n.Controller:Show()
assert(n.Controller.keyText.SKULL:GetText():find("72df92F6"))
H.units.target = {}
tap("F6")
tap("NUMPAD4")
assert(#H.marks == 2 and H.marks[1].icon == 8 and H.marks[2].icon == 0)
H.setCombat(true)
H.fire("UPDATE_BINDINGS")
tap("NUMPAD3")
tap("NUMPAD3")
assert(#H.marks == 4 and H.marks[3].icon == 8 and H.marks[4].icon == 7)
H.setCombat(false)
assert(n.Marks.index == 3)
SlashCmdList.MANSABER("marks off")
assert(not H.routes.F6 and not H.routes.PAD1 and H.routes.F7 == "OTHER_ADDON")
SlashCmdList.MANSABER("marks on")
H.bindings.F6 = "ACTIONBUTTON1"
H.fire("UPDATE_BINDINGS")
assert(GetBindingAction("F6", true) == "ACTIONBUTTON1")
tap("PAD1")
assert(#H.marks == 5 and H.marks[5].icon == 8)
H.fire("ADDON_ACTION_BLOCKED", "MansaberTools", "ExampleFunction")
SlashCmdList.MANSABER("diag")
assert(table.concat(H.printed, "\n"):find("ADDON_ACTION_BLOCKED ExampleFunction"))
assert(#H.errors == 0, H.errors[1])
print("Secure mark routing, combat, reassignment, secondary keys and diagnostics passed")
