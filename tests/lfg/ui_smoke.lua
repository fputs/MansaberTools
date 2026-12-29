local H = dofile("tests/harness.lua")

local function pad(button)
    local listener = assert(MansaberTools.Controller.listener)
    assert(listener:IsShown(), "Controller gamepad listener must be active while LFG is open")
    listener:GetScript("OnGamePadButtonDown")(listener, button)
    listener:GetScript("OnGamePadButtonUp")(listener, button)
end

local ok, err = pcall(function()
    local n = H.load()
    local ui = n.LFGUI
    local invited, told = {}, {}
    _G.InviteUnit = function(who) invited[#invited + 1] = who end
    _G.ChatFrame_SendTell = function(who) told[#told + 1] = who end
    H.leader = true

    SlashCmdList.MANSABER("always")
    SlashCmdList.MANSABER("lfg")
    assert(ui:IsOpen() and ui.activeTab == "applicants")

    -- Add two applicants and one contact
    H.fire("CHAT_MSG_WHISPER", "60 healer ready", "Elara-Moon")
    H.advance(1)
    H.fire("CHAT_MSG_WHISPER", "inv dps mage", "Bram-Stone")
    n.Contacts:Pin("Thorne Vale")

    -- Native D-Pad selection & Details toggle (A)
    pad("PADDDOWN")
    assert(ui.selectedApplicant and ui.selectedApplicant.key == "bram stone")
    pad("PADDDOWN")
    assert(ui.selectedApplicant and ui.selectedApplicant.key == "elara moon")
    pad("PADDUP")
    assert(ui.selectedApplicant and ui.selectedApplicant.key == "bram stone")

    -- Native gamepad X (PAD3) is securely routed to MansaberToolsWhoSelectedButton!
    assert(H.routes.PAD3 == "CLICK MansaberToolsWhoSelectedButton:LeftButton")

    -- A toggles Details tooltip
    pad("PAD1")
    assert(ui.details == true)
    pad("PAD1")
    assert(not ui.details)

    -- D-Pad Right cycles role filter (ALL -> Tank -> Healer -> ...)
    pad("PADDRIGHT")
    assert(ui.roleFilter == "Tank")
    pad("PADDLEFT")
    assert(ui.roleFilter == "ALL")

    -- Y (PAD4) opens gamepad-navigable Action Menu; A invites highlighted item!
    pad("PADDDOWN") -- select first row
    assert(ui.selectedApplicant ~= nil)
    pad("PAD4")
    assert(ui:IsMenuOpen())
    -- First non-header item is "Invite to Group"
    pad("PAD1")
    assert(not ui:IsMenuOpen() and #invited == 1)

    -- Open Action Menu again: Invite is now hidden (pending), so Whisper is first!
    pad("PAD4")
    assert(ui:IsMenuOpen())
    pad("PAD1")
    assert(#told == 1)

    -- LB / RB switches seamlessly to Contacts tab and back
    pad("PADRSHOULDER")
    assert(ui.activeTab == "contacts")
    pad("PADDDOWN")
    assert(ui.selectedContact and ui.selectedContact.name == "Thorne Vale")
    -- Y opens Contacts Action Menu; B closes menu without closing window
    pad("PAD4")
    assert(ui:IsMenuOpen())
    pad("PAD2")
    assert(not ui:IsMenuOpen() and ui:IsOpen() and ui.selectedContact ~= nil)
    -- B again clears selection, B again closes window!
    pad("PAD2")
    assert(ui:IsOpen() and ui.selectedContact == nil)
    pad("PAD2")
    assert(not ui:IsOpen())

    -- Combat safety: auto-open defers until out of combat, Hide defers safely
    H.setCombat(true)
    H.lfg = { activityIDs = { 1 } }
    H.fire("LFG_UPDATE")
    assert(not ui:IsOpen())
    H.setCombat(false)
    assert(ui:IsOpen() and ui.activeTab == "applicants")
    H.setCombat(true)
    ui:Hide()
    assert(ui.frame:IsShown())
    H.setCombat(false)
    assert(not ui.frame:IsShown())

    -- Note dialog & manual toggle
    ui:Show("applicants")
    ui:ShowNoteDialog("Elara Moon")
    assert(ui.noteDialog:IsShown())
    ui.noteDialog.eb:SetText("Great priest")
    ui.noteDialog.eb:GetScript("OnEnterPressed")()
    assert(not ui.noteDialog:IsShown() and n.Cache:GetPlayerNote("Elara Moon") == "Great priest")
    ui:Toggle()
    assert(not ui:IsOpen())
end)

if not ok then
    print("LFG UI smoke FAIL: " .. tostring(err))
    os.exit(1)
end
if #H.errors > 0 then
    for _, e in ipairs(H.errors) do print("Listener error: " .. tostring(e)) end
    os.exit(1)
end
print("LFG UI & native gamepad navigation smoke passed")
