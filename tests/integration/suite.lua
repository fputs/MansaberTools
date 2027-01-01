local H = dofile("tests/harness.lua")

local function click(btn, arg)
    btn:GetScript("OnClick")(btn, arg or "LeftButton")
end

-- 1. Core alone: Minimap button, Shared Settings, Search, Manifest states, TTLs, Compartment
do
    local n = H.load(nil, function()
        H.installedAddons = { "MansaberTools", "MansaberTools_Ignore", "MansaberTools_LFG" }
    end, nil, {})
    assert(n.db and n.ready and not n.conflict)
    assert(#n.GetModules() == 0)
    assert(n.Manifest:StatusOf("core") == "active")
    assert(n.Manifest:StatusOf("ignore") == "disabled")
    assert(n.Manifest:StatusOf("lfg") == "disabled")
    assert(n.Manifest:StatusOf("marks") == "missing")
    assert(not n.Enabled("ignore") and not n.Enabled("lfg"))
    -- Core must NOT load LFG-only helpers!
    assert(not n.Zones and not n.GroupFinder and not n.WhoQueue)
    -- Core DOES provide shared Language engine!
    assert(n.Language and n.Language:Detect("hola hermandad reclutando").primaryLang == "ES")

    local mb = n.MinimapButton.button
    assert(mb and mb:IsShown() and not n.SettingsUI:IsOpen())
    -- Core alone (LFG not loaded): both Left-Click and Right-Click toggle Settings
    click(mb, "LeftButton")
    assert(n.SettingsUI:IsOpen() and n.SettingsUI.currentModule == "core")
    click(mb, "RightButton")
    assert(not n.SettingsUI:IsOpen())
    click(mb, "RightButton")
    assert(n.SettingsUI:IsOpen())
    click(mb, "LeftButton")
    assert(not n.SettingsUI:IsOpen())

    -- Dragging minimap button updates and persists angle, supports square minimaps
    H.cursorX, H.cursorY = 1000, 800
    mb:GetScript("OnDragStart")(mb)
    mb:GetScript("OnUpdate")(mb)
    mb:GetScript("OnDragStop")(mb)
    assert(math.abs(n.db.ui.minimap.angle - 90) < 0.01)

    _G.GetMinimapShape = function() return "SQUARE" end
    H.cursorX, H.cursorY = 1100, 800
    mb:GetScript("OnDragStop")(mb)
    local expectedR = (140 / 2) + 6
    assert(math.abs(n.MinimapButton._lastX - expectedR) < 0.01 and math.abs(n.MinimapButton._lastY - expectedR) < 0.01)
    _G.GetMinimapShape = nil

    SlashCmdList.MANSABER("minimap hide")
    assert(not mb:IsShown() and n.db.ui.minimap.hide)
    SlashCmdList.MANSABER("minimap show")
    assert(mb:IsShown() and not n.db.ui.minimap.hide)
    SlashCmdList.MANSABER("minimap reset")
    assert(n.db.ui.minimap.angle == 225)

    SlashCmdList.MANSABER("")
    assert(n.SettingsUI:IsOpen())
    assert(not n.SettingsUI._suiteSwitches.ignore:IsEnabled())
    n.SettingsUI:ShowModulePicker()
    assert(n.SettingsUI.pickerMenu:IsShown())

    local coreHits = n.SettingsUI:SearchSettings("minimap")
    assert(#coreHits >= 1 and coreHits[1].loaded and coreHits[1].moduleKey == "core")
    local unloadedHits = n.SettingsUI:SearchSettings("skull")
    assert(#unloadedHits >= 1 and not unloadedHits[1].loaded and unloadedHits[1].moduleKey == "marks")

    SlashCmdList.MANSABER("ttl zone 240")
    assert(n.Cache.GetZoneFreshTTL() == 240)
    SlashCmdList.MANSABER("help")
    SlashCmdList.MANSABER("stats")
    SlashCmdList.MANSABER("diag")
    SlashCmdList.MANSABER("lfg")
    assert(H.printed[#H.printed]:find("not loaded", 1, true))
    SlashCmdList.MANSABER("ignore on")
    assert(H.printed[#H.printed]:find("not loaded", 1, true))
    MansaberTools_OnAddonCompartmentEnter(nil, UIParent)
    MansaberTools_OnAddonCompartmentLeave()
    MansaberTools_OnAddonCompartmentClick(nil, "LeftButton")
    assert(#H.errors == 0, H.errors[1])
end

-- 2. Each of the 5 component addons standalone with Core alone
do
    -- Ignore standalone (no duplicate Settings tab!)
    local n = H.load(nil, nil, nil, { "MansaberTools_Ignore" })
    assert(n.Enabled("ignore") and not n.Enabled("lfg"))
    SlashCmdList.MANSABER("add Solo Troll | rude")
    assert(n:IsPlayerBlocked("solo troll"))
    assert(H.sendChat("CHAT_MSG_WHISPER", "hi", "Solo-Troll", "", 1))
    SlashCmdList.MANSABER("ignore")
    assert(n.Management.frame:IsShown() and not n.Management._panels.settings)
    n.SettingsUI:Show("ignore")
    assert(n.SettingsUI.currentModule == "ignore")
    assert(#n.SettingsUI:SearchSettings("native") >= 1)
    assert(#H.errors == 0, H.errors[1])

    -- LFG standalone (no Ignore, Marks, Bags)
    n = H.load(nil, nil, nil, { "MansaberTools_LFG" })
    assert(n.Enabled("lfg") and not n.Enabled("ignore"))
    assert(n.Zones and n.GroupFinder and n.WhoQueue and n.Roster and n.Contacts and n.Listings)
    local invited = {}
    _G.InviteUnit = function(who) invited[#invited + 1] = who end
    H.leader = true
    SlashCmdList.MANSABER("always")
    SlashCmdList.MANSABER("lfg")
    H.fire("CHAT_MSG_WHISPER", "inv heal", "Solo-Healer")
    assert(n.WhisperTracker.candidates["solo healer"])
    assert(n:InvitePlayer(n.WhisperTracker.candidates["solo healer"]) and invited[1] == "Solo-Healer")
    SlashCmdList.MANSABER("contacts add Aria Vale")
    local rec = n.Contacts:Get("Aria Vale")
    assert(rec and rec.pinned)
    -- Unit tooltip & right-click menu work without Ignore addon
    H.units.target = { first = "Aria", last = "Vale", isPlayer = true }
    local tipLines = {}
    local tip = {
        GetUnit = function() return "Aria Vale", "target" end,
        AddLine = function(_, line) tipLines[#tipLines + 1] = line end,
    }
    n.Hooks._OnUnitTooltip(tip)
    assert(#tipLines == 1 and tipLines[1]:find("Pinned", 1, true))
    local menuButtons = {}
    local rootDesc = {
        CreateDivider = function() end,
        CreateTitle = function() end,
        CreateButton = function(_, label) menuButtons[#menuButtons + 1] = label end,
    }
    n.Hooks._ModifyUnitMenu(nil, rootDesc, { unit = "target" })
    assert(#menuButtons == 1 and menuButtons[1] == "Pin private contact")
    n.SettingsUI:Show("lfg")
    assert(n.SettingsUI.currentModule == "lfg")
    assert(#H.errors == 0, H.errors[1])

    -- Marks standalone
    n = H.load(nil, nil, nil, { "MansaberTools_Marks" })
    assert(n.Enabled("marks") and not n.Enabled("lfg"))
    H.units.target = {}
    H.markEdge("NEXT", true)
    H.markEdge("NEXT", false)
    assert(#H.marks == 1 and H.marks[1].icon == 8)
    SlashCmdList.MANSABER("controller")
    assert(n.Controller.frame:IsShown() and n.Controller.mode:GetText():find("Skull Cross Moon Square", 1, true))
    n.SettingsUI:Show("marks")
    assert(n.SettingsUI.currentModule == "marks")
    assert(#H.errors == 0, H.errors[1])

    -- Bags standalone
    n = H.load(nil, nil, nil, { "MansaberTools_Bags" })
    assert(n.Enabled("bags") and not n.Enabled("lfg"))
    SlashCmdList.MANSABER("bags")
    assert(n.Bags.Container:IsShown())
    n.SettingsUI:Show("bags")
    assert(n.SettingsUI.currentModule == "bags")
    assert(#H.errors == 0, H.errors[1])

    -- Fishing standalone
    n = H.load(nil, nil, nil, { "MansaberTools_Fishing" })
    assert(n.Enabled("fishing") and not n.Enabled("bags"))
    H.keys.MANSABERTOOLS_FISHING = "PAD3"
    H.bindings.PAD3 = "MANSABERTOOLS_FISHING"
    H.fire("UPDATE_BINDINGS")
    H.equipped[16] = 6256
    H.fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")
    assert(not n.GetModule("fishing").settings)
    assert(#H.errors == 0, H.errors[1])
end

-- 3. SavedVariables preservation across partial loads
do
    local full = H.load()
    full.IgnoreDB:AddPlayer("Keep Ignored", { note = "stay", syncNative = false })
    full.Contacts:Pin("Keep Contact")
    full.lfg.learnedZones["hidden cave"] = "westfall"
    SlashCmdList.MANSABER("marks sequence Cross Skull")
    full.db.ui.minimap.angle = 135

    -- Reload with ONLY Core + LFG, make an edit, save
    local partial = H.load(full.db, nil, nil, { "MansaberTools_LFG" })
    assert(partial.Contacts:Get("Keep Contact").pinned)
    partial.Contacts:Pin("Second Contact")
    assert(partial.db.ui.minimap.angle == 135)

    -- Reload full suite again: every previously disabled addon's data survived untouched!
    local restored = H.load(partial.db)
    assert(restored.IgnoreDB:GetPlayer("Keep Ignored").note == "stay")
    assert(restored.Contacts:Get("Keep Contact").pinned)
    assert(restored.Contacts:Get("Second Contact").pinned)
    assert(restored.lfg.learnedZones["hidden cave"] == "westfall")
    assert(restored.db.marks.sequence == "78")
    assert(restored.db.ui.minimap.angle == 135)
    assert(#H.errors == 0, H.errors[1])
end

-- 4. Shared coreSettings stay authoritative across partial loads
do
    local n1 = H.load()
    n1.SetShowTooltips(false)
    n1.Cache:SetTTL("zone", 300)
    n1.Cache:SetTTL("retention", 86400 * 14)

    local n2 = H.load(n1.db, nil, nil, { "MansaberTools_LFG" })
    assert(not n2.ShowTooltipsEnabled() and n2.Cache.GetZoneFreshTTL() == 300)
    n2.SetShowTooltips(true)

    local n3 = H.load(n2.db)
    assert(n3.ShowTooltipsEnabled() and n3.ignore.settings.showTooltips == true)
    assert(n3.Cache.GetZoneFreshTTL() == 300 and n3.Cache.GetRetentionTTL() == 86400 * 14)
    assert(#H.errors == 0, H.errors[1])
end

-- 5. GamePad mode skips Menu.ModifyMenu registration and unit menu mutation to prevent target-menu taint,
--    while mouse & keyboard with synced GamePadEnable=1 (IsUsingGamepad() == false) still hooks chat & target menus.
do
    local n = H.load(nil, function()
        _G.C_GamePad = { IsEnabled = function() return true end }
    end)
    assert(not n.Hooks._menusHooked)
    assert(next(H.menuModifiers) == nil)
    H.units.target = { first = "Friendly", last = "Player", guid = "Player-99", guild = "Guild" }
    local touched = false
    local rootDesc = {
        CreateDivider = function() touched = true end,
        CreateTitle = function() touched = true end,
        CreateButton = function(_, label) touched = true; return label end,
    }
    n.Hooks._ModifyUnitMenu(nil, rootDesc, { unit = "target" })
    assert(not touched)

    -- Mouse & keyboard with GamePadEnable=1 (synced CVar from Steambox) -> IsUsingGamepad() == false -> menus ARE hooked!
    local usingPad = false
    local n2 = H.load(nil, function()
        H.cvars.GamePadEnable = "1"
        _G.C_GamePad = { IsEnabled = function() return true end }
        _G.IsUsingGamepad = function() return usingPad end
    end)
    assert(n2.Hooks._menusHooked)
    assert(H.menuModifiers["MENU_UNIT_FRIEND"] ~= nil)
    assert(H.menuModifiers["MENU_UNIT_PLAYER"] ~= nil)
    assert(H.menuModifiers["MENU_UNIT_TARGET"] ~= nil)

    -- Chat right-click with hyphenated Forever name + server does not duplicate surname and exposes Ignore Player
    local chatLabels = {}
    local chatDesc = {
        CreateDivider = function() end,
        CreateTitle = function() end,
        CreateButton = function(_, label, fn) chatLabels[#chatLabels + 1] = { label = label, fn = fn } end,
    }
    n2.Hooks._ModifyUnitMenu(nil, chatDesc, { name = "Spam-Troll", server = "Troll" })
    local ignoreBtn
    for _, b in ipairs(chatLabels) do
        if b.label == "Ignore Player (Mansaber Tools)" then ignoreBtn = b end
    end
    assert(ignoreBtn ~= nil, "Chat right-click must expose Ignore Player (Mansaber Tools)")
    ignoreBtn.fn()
    assert(n2:IsPlayerBlocked("spam troll"))

    -- Switching to active gamepad mid-session suppresses unit menu mutation immediately
    usingPad = true
    local padTouched = false
    n2.Hooks._ModifyUnitMenu(nil, {
        CreateDivider = function() padTouched = true end,
        CreateTitle = function() padTouched = true end,
        CreateButton = function() padTouched = true end,
    }, { name = "Other-Player" })
    assert(not padTouched)

    assert(#H.errors == 0, H.errors[1])
end

-- 6. Minimap button: Left-Click toggles LFG when active, Right-Click always toggles Settings
do
    local n = H.load()
    local mb = n.MinimapButton.button
    assert(mb and n.Enabled("lfg") and n.LFGUI)
    assert(not n.LFGUI:IsOpen() and not n.SettingsUI:IsOpen())

    -- Left-Click opens and closes LFG
    click(mb, "LeftButton")
    assert(n.LFGUI:IsOpen() and not n.SettingsUI:IsOpen())
    click(mb, "LeftButton")
    assert(not n.LFGUI:IsOpen())

    -- Right-Click opens and closes Settings
    click(mb, "RightButton")
    assert(n.SettingsUI:IsOpen() and not n.LFGUI:IsOpen())
    click(mb, "RightButton")
    assert(not n.SettingsUI:IsOpen())

    -- When LFG is paused, Left-Click falls back to Settings
    n.SetEnabled("lfg", false)
    click(mb, "LeftButton")
    assert(n.SettingsUI:IsOpen() and not n.LFGUI:IsOpen())
    click(mb, "LeftButton")
    assert(not n.SettingsUI:IsOpen())
    assert(#H.errors == 0, H.errors[1])
end

-- 7. Alliance theme chrome and concise button labels across all panels
do
    local n = H.load()
    assert(n.Media and n.Media.crest and n.Media.corner and n.Media.topTrim)
    n.SettingsUI:Show()
    assert(n.SettingsUI.frame._chrome and n.SettingsUI.frame._chrome.crest)
    assert(n.SettingsUI.frame._chrome.corners.tl and n.SettingsUI.frame._chrome.corners.br)
    assert(n.SettingsUI.frame._chrome.topTrim and n.SettingsUI.frame._chrome.bottomTrim)

    n.Management:Show()
    assert(n.Management.frame._chrome and n.Management.frame._chrome.crest)
    n.LFGUI:Show()
    assert(n.LFGUI.frame._chrome and n.LFGUI.frame._chrome.crest)
    n.Controller:Show()
    assert(n.Controller.frame._chrome and n.Controller.frame._chrome.crest)
    n.Bags.Container:Show()
    assert(n.Bags.Container.frame._chrome and n.Bags.Container.frame._chrome.crest)

    -- Verify every Shared Settings select choice and action button fits comfortably
    for _, spec in ipairs(n.GetModules()) do
        for _, cat in ipairs(spec.settings or {}) do
            for _, opt in ipairs(cat.options or {}) do
                if opt.type == "select" then
                    for _, choice in ipairs(opt.choices or {}) do
                        assert(#choice <= 20, "Select choice too wide for button: " .. tostring(choice))
                    end
                elseif opt.type == "button" then
                    local lbl = opt.label or opt.name or ""
                    assert(#lbl <= 18, "Button label too wide: " .. tostring(lbl))
                end
            end
        end
    end
    for _, m in ipairs(n.Manifest:All()) do
        assert(#(m.blurb or "") <= 82, "Manifest blurb too verbose: " .. tostring(m.key))
    end
    assert(#H.errors == 0, H.errors[1])
end

-- 8. Shared Copy Dialog: diag & swing probe pop up copyable report, singleton reuse, edit protection, clipboard & close
do
    local n = H.load()
    assert(n.CopyDialog == nil, "CopyDialog is created lazily")

    -- /mansaber diag opens the copy dialog with stripped plain text & version header
    SlashCmdList.MANSABER("diag")
    local dlg = n.CopyDialog
    assert(dlg and dlg:IsShown(), "/mansaber diag opens MansaberToolsCopyDialog")
    local txt = dlg.editBox:GetText()
    assert(txt:find("Mansaber Tools v", 1, true), "diag copy text includes version header")
    assert(txt:find("Last blocked action this session:", 1, true), "diag copy text includes Last blocked action")
    assert(not txt:find("|cff", 1, true), "diag copy text strips WoW color escapes")
    assert(H.focus ~= dlg.editBox, "ShowCopyDialog must not steal focus synchronously during slash command")
    H.advance(0)
    assert(H.focus == dlg.editBox, "next-frame timer focuses the EditBox for instant Ctrl+C")

    -- User typing/backspacing inside the EditBox is reverted to the raw report
    dlg.editBox:SetText("accidental delete")
    dlg.editBox:GetScript("OnTextChanged")(dlg.editBox, true)
    assert(dlg.editBox:GetText() == txt, "OnTextChanged(isUserInput=true) restores report text")

    -- Select All button highlights & never invokes protected _G.CopyToClipboard (which triggers ADDON_ACTION_BLOCKED)
    local origCopy = _G.CopyToClipboard
    local calledProtected = false
    _G.CopyToClipboard = function() calledProtected = true; return true end
    click(dlg.copyBtn)
    assert(not calledProtected, "Select All button must never call protected CopyToClipboard")
    assert(H.focus == dlg.editBox)
    assert(dlg.statusText:GetText():find("Ctrl%+C"), "status tells user to press Ctrl+C")
    _G.CopyToClipboard = origCopy

    -- Escape inside EditBox clears focus and hides the dialog
    dlg.editBox:GetScript("OnEscapePressed")(dlg.editBox)
    assert(not dlg:IsShown() and H.focus == nil, "Escape closes copy dialog and clears focus")

    -- /mansaber swing probe reuses the same singleton dialog (zero frame leaks)
    local framesBefore = #H.frames
    SlashCmdList.MANSABER("swing probe")
    assert(n.CopyDialog == dlg and dlg:IsShown(), "/mansaber swing probe reuses singleton copy dialog")
    assert(#H.frames == framesBefore, "reopening copy dialog creates zero new WoW frames")
    assert(dlg.editBox:GetText():find("SwingTimer Probe |", 1, true))

    -- HideCopyDialog and Close button both close cleanly
    click(dlg.closeBtn)
    assert(not dlg:IsShown())
    n.ShowCopyDialog("Test Title", { "line1", "|cff00ff00line2|r" })
    assert(dlg:IsShown() and dlg.editBox:GetText() == "line1\nline2")
    n.HideCopyDialog()
    assert(not dlg:IsShown())
    assert(#H.errors == 0, H.errors[1])
end

print("Modular suite, standalone addons, Core purity, and Shared Settings passed")
