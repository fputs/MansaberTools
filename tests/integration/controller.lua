local H = dofile("tests/harness.lua")
local function press(action)
    local mark = _G.MansaberToolsMarkButton
    if mark and (mark.attrs["icon-" .. action] or action == "RESET" or action == "NEXT") then
        H.markEdge(action, true)
        H.markEdge(action, true)
        H.markEdge(action, false)
        return
    end
    MansaberTools_Press(action, "down")
    MansaberTools_Press(action, "down")
    MansaberTools_Press(action, "up")
    MansaberTools_Press(action, "up")
end

local n = H.load()
local run = SlashCmdList.MANSABER
assert(n.db.dbVersion == 5 and n.Enabled("marks") and not n.db.marks.mouseover)
assert(n.Marks:SequenceText() == "Skull Cross Moon Square")
for line in io.lines("MansaberTools/Bindings.xml") do
    local name = line:match('<Binding name="([^"]+)"')
    if name then assert(_G["BINDING_NAME_" .. name], name) end
end
press("NEXT")
assert(#H.marks == 0 and n.Marks.index == 1)
H.units.target, H.units.mouseover = {}, {}
for id, icon in ipairs(n.Marks.icons) do
    press(icon:upper())
    assert(#H.marks == id and H.marks[id].icon == id and H.marks[id].unit == "target")
end
press("CLEAR")
assert(#H.marks == 9 and H.marks[9].icon == 0 and n.Marks.index == 1)
run("marks mouseover")
run("marks sequence Moon, Star 8")
press("NEXT")
assert(H.marks[10].unit == "mouseover" and H.marks[10].icon == 5)
for _, bad in ipairs({ "", " , ", "moon 5", "0", "1 9", "Skull junk" }) do
    run("marks sequence " .. bad)
    assert(n.db.marks.sequence == "518" and n.Marks.index == 2)
end
H.units.mouseover = nil
press("NEXT")
assert(H.marks[11].unit == "target" and H.marks[11].icon == 1)
press("NEXT")
assert(H.marks[12].icon == 8 and n.Marks.index == 1)
press("NEXT")
press("RESET")
assert(#H.marks == 13 and n.Marks.index == 1)

H.inRaid = true
press("NEXT")
H.assistant = H.secret(true)
press("NEXT")
H.inRaid = H.secret(false)
press("NEXT")
assert(#H.marks == 13 and n.Marks.index == 1)
H.inRaid, H.assistant = true, true
H.fire("GROUP_ROSTER_UPDATE")
H.setCombat(true)
press("NEXT")
H.leader, H.assistant = true, false
press("NEXT")
H.leader = false
press("NEXT")
assert(#H.marks == 15 and n.Marks.index == 3)
H.setCombat(false)
H.inRaid = false
local exists = UnitExists
_G.UnitExists = function() return H.secret(true) end
press("NEXT")
_G.UnitExists = exists
-- Even when no secure binding is active, ordinary Lua may never issue a mark.
MansaberTools_Press("NEXT", "down")
MansaberTools_Press("NEXT", "up")
H.advance(10, true)
assert(H.blocked == 0 and #H.marks == 15 and n.Marks.index == 3)

-- Controller setup card shows Marks bindings + opens Marks Settings in Shared Settings
H.keys.MANSABERTOOLS_SKULL, H.bindings.F7 = "PAD1", "OTHER"
run("controller")
local card = n.Controller
assert(card.frame:IsShown() and card.mode:GetText():find("Moon Star Skull", 1, true))
assert(card.keyText.SKULL:GetText():find("PAD1") and card.keyText.CROSS:GetText():find("*", 1, true))
H.bindings.F7 = nil
H.fire("UPDATE_BINDINGS")
assert(not card.keyText.CROSS:GetText():find("*", 1, true))
card.marksSettings:GetScript("OnClick")(card.marksSettings)
assert(n.SettingsUI:IsOpen() and n.SettingsUI.currentModule == "marks")

run("marks off")
press("NEXT")
assert(#H.marks == 15 and not n.Enabled("marks"))
run("marks on")
run("lfg off")
press("NEXT")
assert(#H.marks == 16 and H.marks[16].icon == 8)

-- Bare gamepad B cancels our edit box focus and closes open toolkit windows
run("lfg on")
n.LFGUI:Show("contacts")
n.LFGUI.contactSearchBox:SetFocus()
assert(n.IsTyping())
local listener = assert(n.Controller.listener)
listener:GetScript("OnGamePadButtonDown")(listener, "PAD2")
assert(not n.IsTyping() and not n.LFGUI:IsOpen() and not n.SettingsUI:IsOpen())

-- Schema upgrades preserve marks and migrate legacy screener toggle
local old = { dbVersion = 1, modules = { screener = false }, playerNotes = { abc = "kept" } }
n = H.load(old)
assert(not old.marks and old.dbVersion == 1 and n.db.dbVersion == 5 and n.Enabled("marks"))
assert(not n.Enabled("lfg") and n.db.playerNotes.abc == "kept")
for _, bad in ipairs({ "", "88", "9", "5 8", "a", 5 }) do
    assert(not pcall(n.Import, { dbVersion = 2, marks = { sequence = bad } }))
end

assert(#H.errors == 0, H.errors[1])
-- Quick Marks visual reorder list (drag-and-drop, click-to-place, checkboxes, combat lock)
do
    local m = H.load(nil, nil, nil, { "MansaberTools_Marks" })
    m.SettingsUI:Show("marks")
    local state = m.Marks._sequenceUI
    local panel = assert(state and state.panel and state.panel:IsShown() and state.panel)
    assert(m.db.marks.sequence == "8756")

    local function rowByLabel(lbl)
        for _, r in ipairs(panel.rows) do
            if r:IsShown() and r.label:GetText() == lbl then return r end
        end
    end

    -- Click-to-place Moon (slot 3) to slot 1 -> "5876"
    local moonRow = assert(rowByLabel("Moon"))
    assert(moonRow.cb:GetChecked() and moonRow.icon:IsShown())
    moonRow:GetScript("OnClick")(moonRow, "LeftButton")
    panel.rows[1]:GetScript("OnClick")(panel.rows[1], "LeftButton")
    assert(m.db.marks.sequence == "5876")

    -- Check Triangle checkbox to append it -> "58764"
    local triRow = assert(rowByLabel("Triangle"))
    assert(not triRow.cb:GetChecked())
    triRow.cb:SetChecked(true)
    triRow.cb:GetScript("OnClick")(triRow.cb)
    assert(m.db.marks.sequence == "58764")

    -- Uncheck Square -> "5874"
    local sqRow = assert(rowByLabel("Square"))
    sqRow.cb:SetChecked(false)
    sqRow.cb:GetScript("OnClick")(sqRow.cb)
    assert(m.db.marks.sequence == "5874")

    -- Drag excluded Star into slot 1 auto-includes Star at slot 1 -> "15874"
    panel._top = 600
    local starRow = assert(rowByLabel("Star"))
    H.cursorX, H.cursorY = 200, 350
    starRow:GetScript("OnDragStart")(starRow)
    H.cursorY = 550 -- row 1
    panel:GetScript("OnUpdate")(panel)
    starRow:GetScript("OnDragStop")(starRow)
    assert(m.db.marks.sequence == "15874")

    -- Cannot remove the final remaining mark
    assert(m.Marks:SetSequenceIds({ 8 }))
    assert(not m.Marks:ToggleInSequence(8, false) and m.db.marks.sequence == "8")

    -- Combat lockdown disables reordering and reset
    H.setCombat(true)
    m.SettingsUI:Refresh()
    assert(not panel.resetBtn:IsEnabled())
    H.setCombat(false)

    -- Reset Default restores "8756"
    m.SettingsUI:Refresh()
    panel.resetBtn:GetScript("OnClick")(panel.resetBtn)
    assert(m.db.marks.sequence == "8756")
    assert(#H.errors == 0)
end

print("Controller, marks, native gamepad B and schema upgrade passed")
