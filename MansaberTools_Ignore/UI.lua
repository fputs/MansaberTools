local ns = MansaberTools

local UI = {
    frame = nil,
    activeTab = "players",
    guildSubMode = "ignored",     -- "ignored" | "whitelist"
    scannerSubTab = "audit",      -- "audit" | "language" | "presets" | "rules"
    auditFilter = "all",          -- "all" | "queued" | "ignored"
    simChannel = "Trade",
    _tabs = {},
    _panels = {},
    _scannerSubPanels = {},
    _scannerSubBtns = {},
    _langCheckboxes = {},
}
ns.Management = UI

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileEdge = true,
    tileSize = 16,
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local INNER_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileEdge = true,
    tileSize = 16,
    edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

-- === Widget Helpers ===

local CreateSmallButton = ns.CreateSmallButton

local function CreateCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.label = text
    cb:SetScript("OnClick", function(self)
        if onClick then
            onClick(self:GetChecked() and true or false, self)
        end
    end)
    return cb
end

local function CreateEditBox(parent, width, height, onEnter)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(width, height)
    eb:SetAutoFocus(false)
    eb:SetFontObject("GameFontHighlightSmall")
    eb:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    if onEnter then
        eb:SetScript("OnEnterPressed", function(self)
            onEnter(self:GetText(), self)
            self:ClearFocus()
        end)
    end
    return eb
end

local function CreatePanelBox(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop(INNER_BACKDROP)
    box:SetBackdropColor(0.06, 0.07, 0.09, 0.85)
    box:SetBackdropBorderColor(0.3, 0.34, 0.4, 0.8)
    return box
end

-- The scroll child represents the full height but only the visible rows
-- (plus one partially visible row) need frames. Rebind callbacks on reuse.
local function UpdateVisibleRows(box, offset)
    if not box.renderRow then return end
    local first = math.max(1, math.floor(offset / box.rowHeight) + 1)
    if first == box.firstVisible then return end
    box.firstVisible = first
    local capacity = math.ceil(box.viewportHeight / box.rowHeight) + 1
    local count = math.max(0, math.min(capacity, #box.items - first + 1))
    for slot = 1, count do
        local index = first + slot - 1
        local row = box.rows[slot]
        if row then row:ClearAllPoints() end
        box.rows[slot] = box.renderRow(index, box.items[index], row)
    end
    for slot = count + 1, #box.rows do box.rows[slot]:Hide() end
end

local function SetScrollRows(box, items, rowHeight, renderRow)
    box.items, box.rowHeight, box.renderRow = items, rowHeight, renderRow
    box.firstVisible = nil
    local height = math.max(1, #items * rowHeight)
    box.content:SetHeight(height)
    local offset = box.scroll:GetVerticalScroll()
    local limit = math.max(0, height - box.viewportHeight)
    if offset > limit then
        offset = limit
        box.scroll:SetVerticalScroll(offset)
    end
    UpdateVisibleRows(box, offset)
end

local function CreateScrollContainer(parent, width, height)
    local box = CreatePanelBox(parent)
    box:SetSize(width, height)

    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -26, 6)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width - 34, 10)
    scroll:SetScrollChild(content)

    box.scroll = scroll
    box.content = content
    box.rows = {}
    box.viewportHeight = height - 12
    scroll:HookScript("OnVerticalScroll", function(_, offset)
        UpdateVisibleRows(box, offset)
    end)
    return box
end

local function Truncate(str, maxLen)
    str = tostring(str or "")
    if #str <= maxLen then
        return str
    end
    -- Never split a UTF-8 sequence when shortening a localized ad or name.
    local last = maxLen - 3
    while last > 0 and str:byte(last + 1) >= 128 and str:byte(last + 1) < 192 do
        last = last - 1
    end
    return str:sub(1, last) .. "..."
end

local function SetActiveTabButtonStyle(btn, isActive)
    if not btn then
        return
    end
    if isActive then
        btn:LockHighlight()
    else
        btn:UnlockHighlight()
    end
end

-- === Popup Dialogs ===

function UI:EnsureRuleDialog()
    if self.ruleDialog then
        return self.ruleDialog
    end

    local dlg = CreateFrame("Frame", "MansaberToolsManagementRuleDialog", UIParent, "BackdropTemplate")
    dlg:SetSize(480, 260)
    dlg:SetPoint("CENTER")
    dlg:SetFrameStrata("DIALOG")
    dlg:SetBackdrop(BACKDROP)
    dlg:SetBackdropColor(0.08, 0.09, 0.12, 0.96)
    dlg:SetBackdropBorderColor(0.45, 0.65, 0.85, 0.95)
    dlg:EnableMouse(true)
    dlg:SetMovable(true)
    dlg:RegisterForDrag("LeftButton")
    dlg:SetScript("OnDragStart", dlg.StartMoving)
    dlg:SetScript("OnDragStop", dlg.StopMovingOrSizing)
    dlg:Hide()
    ns.Controller:TrackWindow(dlg)

    dlg.title = dlg:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    dlg.title:SetPoint("TOPLEFT", 14, -12)
    dlg.title:SetText("Edit Filter Rule")

    local nameLbl = dlg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameLbl:SetPoint("TOPLEFT", 16, -40)
    nameLbl:SetText("Rule Name:")

    dlg.nameEdit = CreateEditBox(dlg, 360, 22)
    dlg.nameEdit:SetPoint("LEFT", nameLbl, "RIGHT", 10, 0)

    local exprLbl = dlg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    exprLbl:SetPoint("TOPLEFT", 16, -72)
    exprLbl:SetText("Expression:")

    dlg.exprEdit = CreateEditBox(dlg, 444, 24)
    dlg.exprEdit:SetPoint("TOPLEFT", exprLbl, "BOTTOMLEFT", 4, -6)

    local help = dlg:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    help:SetPoint("TOPLEFT", dlg.exprEdit, "BOTTOMLEFT", -2, -8)
    help:SetWidth(448)
    help:SetJustifyH("LEFT")
    help:SetText("Syntax: [word=x] [contains=x] [pattern=lua] [icon=N] [caps=N] [len=N] [link=any|item] [channel=trade] combined with and / or / not / (...)")

    dlg.actionCheck = CreateCheckbox(dlg, "Also add sender to addon ignore list on match (never uses native 50 slots)", nil)
    dlg.actionCheck:SetPoint("TOPLEFT", help, "BOTTOMLEFT", -2, -10)

    dlg.statusText = dlg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dlg.statusText:SetPoint("TOPLEFT", dlg.actionCheck, "BOTTOMLEFT", 2, -6)
    dlg.statusText:SetWidth(444)
    dlg.statusText:SetJustifyH("LEFT")
    dlg.statusText:SetText("")

    local saveBtn = CreateSmallButton(dlg, 90, 24, "Save")
    saveBtn:SetPoint("BOTTOMRIGHT", -16, 14)
    saveBtn:SetScript("OnClick", function()
        local name = strtrim(dlg.nameEdit:GetText() or "")
        local expr = strtrim(dlg.exprEdit:GetText() or "")
        if name == "" then
            dlg.statusText:SetText("|cffff6b6bPlease enter a rule name.|r")
            return
        end
        local ok, err = ns.FilterEngine:ValidateExpression(expr)
        if not ok then
            dlg.statusText:SetText("|cffff6b6bInvalid expression: " .. tostring(err) .. "|r")
            return
        end

        local action = dlg.actionCheck:GetChecked() and "ignore_player" or "filter"
        if dlg._mode == "spam" then
            if dlg._editingItem then
                dlg._editingItem.name = name
                dlg._editingItem.expr = expr
                dlg._editingItem.action = action
                ns:Emit("FILTERS_CHANGED")
            else
                ns.FilterEngine:AddSpamFilter(name, expr, action)
            end
        else
            if dlg._editingItem then
                dlg._editingItem.name = name
                dlg._editingItem.expr = expr
                ns:Emit("FILTERS_CHANGED")
            else
                ns.FilterEngine:AddRecruitRule(name, expr)
            end
        end
        dlg:Hide()
        UI:RefreshAll()
    end)

    local cancelBtn = CreateSmallButton(dlg, 80, 24, "Cancel")
    cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -8, 0)
    cancelBtn:SetScript("OnClick", function()
        dlg:Hide()
    end)

    self.ruleDialog = dlg
    return dlg
end

function UI:ShowRuleDialog(mode, item)
    local dlg = self:EnsureRuleDialog()
    dlg._mode = mode
    dlg._editingItem = item
    if mode == "spam" then
        dlg.title:SetText(item and "Edit Chat Spam Filter" or "New Chat Spam Filter")
        dlg.actionCheck:Show()
        dlg.actionCheck:SetChecked(item and item.action == "ignore_player" or false)
    else
        dlg.title:SetText(item and "Edit Guild Recruitment Rule" or "New Guild Recruitment Rule")
        dlg.actionCheck:Hide()
    end
    dlg.nameEdit:SetText(item and item.name or "")
    dlg.exprEdit:SetText(item and item.expr or "")
    dlg.statusText:SetText("")
    dlg:Show()
end

local function currentDecision(kind, name)
    if kind == "player" then return ns.IgnoreDB:GetPlayer(name) end
    return ns.IgnoreDB:GetGuildByKey(ns.NormalizeGuildKey(name))
end

local function closeEditor(dlg)
    dlg:Hide()
    local afterClose = dlg._afterClose
    dlg._afterClose, dlg._decision = nil, nil
    if afterClose then afterClose() end
end

function UI:EnsureNoteDialog()
    if self.noteDialog then
        return self.noteDialog
    end
    local dlg = CreateFrame("Frame", "MansaberToolsManagementNoteDialog", UIParent, "BackdropTemplate")
    dlg:SetSize(380, 202)
    dlg:SetPoint("CENTER")
    dlg:SetFrameStrata("DIALOG")
    dlg:SetBackdrop(BACKDROP)
    dlg:SetBackdropColor(0.08, 0.09, 0.12, 0.96)
    dlg:SetBackdropBorderColor(0.45, 0.65, 0.85, 0.95)
    dlg:EnableMouse(true)
    dlg:Hide()
    ns.Controller:TrackWindow(dlg)

    dlg.title = dlg:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    dlg.title:SetPoint("TOPLEFT", 14, -12)

    dlg.noteEdit = CreateEditBox(dlg, 344, 24)
    dlg.noteEdit:SetPoint("TOPLEFT", 18, -46)

    dlg.expiryLabel = dlg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dlg.expiryLabel:SetPoint("TOPLEFT", 16, -84)
    dlg.daysEdit = CreateEditBox(dlg, 70, 22)
    dlg.daysEdit:SetPoint("TOPRIGHT", -18, -78)
    dlg.expiryHelp = dlg:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dlg.expiryHelp:SetPoint("TOPLEFT", 16, -112)

    dlg.dayBtn = CreateSmallButton(dlg, 76, 24, "1 day")
    dlg.dayBtn:SetPoint("BOTTOMLEFT", 14, 14)
    dlg.dayBtn:SetScript("OnClick", function() dlg.daysEdit:SetText("1") end)
    local saveBtn = CreateSmallButton(dlg, 80, 24, "Save")
    dlg.saveBtn = saveBtn
    saveBtn:SetPoint("BOTTOMRIGHT", -14, 14)
    saveBtn:SetScript("OnClick", function()
        if not dlg._decision or currentDecision(dlg._kind, dlg._target) ~= dlg._decision then
            closeEditor(dlg)
            ns.Print("This ignore changed. Reopen it to edit the current decision.")
            return
        end
        local days = strtrim(dlg.daysEdit:GetText() or "")
        if days ~= "" then
            local ok, err = ns.IgnoreDB:SetExpiry(dlg._kind, dlg._target, days)
            if not ok then
                dlg.expiryHelp:SetText("|cffff6b6b" .. err .. "|r")
                return
            end
        end
        local text = dlg.noteEdit:GetText() or ""
        if dlg._kind == "player" then
            ns.IgnoreDB:SetPlayerNote(dlg._target, text)
        elseif dlg._kind == "guild" then
            ns.IgnoreDB:SetGuildNote(dlg._target, text)
        end
        closeEditor(dlg)
        UI:RefreshAll()
    end)

    local cancelBtn = CreateSmallButton(dlg, 80, 24, "Cancel")
    cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -8, 0)
    cancelBtn:SetScript("OnClick", function()
        closeEditor(dlg)
    end)

    self.noteDialog = dlg
    return dlg
end

function UI:ShowNoteDialog(kind, targetName, currentNote, afterClose)
    local dlg = self:EnsureNoteDialog()
    dlg._kind = kind
    dlg._target = targetName
    dlg.title:SetText("Edit " .. tostring(targetName))
    local rec = currentDecision(kind, targetName)
    dlg._decision, dlg._afterClose = rec, afterClose
    dlg.expiryLabel:SetText("Expiry: " .. ns.FormatExpiry(rec and rec.expiresAt) .. "     Set days from now:")
    dlg.daysEdit:SetText("")
    dlg.expiryHelp:SetText("Leave blank to keep the current expiry. Use 0 for never.")
    dlg.noteEdit:SetText(currentNote or "")
    dlg:Show()
end

-- === Tab 1: Players ===

local function BuildPlayersTab(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local searchLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    searchLbl:SetPoint("TOPLEFT", 10, -10)
    searchLbl:SetText("Search:")

    p.searchBox = CreateEditBox(p, 150, 20)
    p.searchBox:SetPoint("LEFT", searchLbl, "RIGHT", 6, 0)
    p.searchBox:SetScript("OnTextChanged", function()
        UI:RefreshPlayersTab()
    end)

    local addLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    addLbl:SetPoint("LEFT", p.searchBox, "RIGHT", 14, 0)
    addLbl:SetText("Add:")

    p.addNameBox = CreateEditBox(p, 145, 20)
    p.addNameBox:SetPoint("LEFT", addLbl, "RIGHT", 6, 0)

    local noteLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteLbl:SetPoint("LEFT", p.addNameBox, "RIGHT", 8, 0)
    noteLbl:SetText("Note:")

    p.addNoteBox = CreateEditBox(p, 130, 20)
    p.addNoteBox:SetPoint("LEFT", noteLbl, "RIGHT", 6, 0)

    local addBtn = CreateSmallButton(p, 64, 22, "Ignore")
    addBtn:SetPoint("LEFT", p.addNoteBox, "RIGHT", 8, 0)
    addBtn:SetScript("OnClick", function()
        local name = strtrim(p.addNameBox:GetText() or "")
        local note = strtrim(p.addNoteBox:GetText() or "")
        if name == "" then
            return
        end
        local ok, err = ns.IgnoreDB:AddPlayer(name, { note = note, source = "manual" })
        if ok then
            p.addNameBox:SetText("")
            p.addNoteBox:SetText("")
        else
            ns.Print("Could not add player: " .. tostring(err))
        end
        UI:RefreshAll()
    end)

    -- Native sync info bar
    p.nativeStatus = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.nativeStatus:SetPoint("TOPLEFT", 10, -38)

    local syncBtn = CreateSmallButton(p, 84, 20, "Sync Native")
    syncBtn:SetPoint("TOPRIGHT", -10, -34)
    syncBtn:SetScript("OnClick", function()
        local pushed, imported = ns.IgnoreDB:SyncWithNative()
        ns.Print(string.format("Native sync: %d imported, %d pushed.", imported or 0, pushed or 0))
        UI:RefreshAll()
    end)

    p.list = CreateScrollContainer(p, 704, 376)
    p.list:SetPoint("TOPLEFT", 10, -60)

    return p
end

function UI:RefreshPlayersTab()
    local p = self._panels.players
    if not p or not ns.ignore then
        return
    end
    local used, cap = ns.IgnoreDB:GetNativeUsage()
    local syncOn = ns.ignore.settings.syncNativeIgnores
    p.nativeStatus:SetText(string.format(
        "Blizzard Native Ignore List: %d / %d slots (%s — manual player ignores only; guild ignores never use native slots)",
        used, cap, syncOn and "Sync ON" or "Sync OFF"
    ))

    local items = ns.IgnoreDB:GetSortedPlayers(p.searchBox:GetText())
    local content = p.list.content
    local rowH = 26

    SetScrollRows(p.list, items, rowH, function(i, entry, row)
        if not row then
            row = CreateFrame("Frame", nil, content)
            row:SetSize(668, rowH)
            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()
            row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.nameText:SetPoint("LEFT", 6, 0)
            row.nameText:SetWidth(160)
            row.nameText:SetJustifyH("LEFT")

            row.badgeText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.badgeText:SetPoint("LEFT", row.nameText, "RIGHT", 6, 0)
            row.badgeText:SetWidth(78)
            row.badgeText:SetJustifyH("LEFT")

            row.expText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.expText:SetPoint("LEFT", row.badgeText, "RIGHT", 6, 0)
            row.expText:SetWidth(66)
            row.expText:SetJustifyH("LEFT")

            row.noteText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.noteText:SetPoint("LEFT", row.expText, "RIGHT", 6, 0)
            row.noteText:SetWidth(218)
            row.noteText:SetJustifyH("LEFT")

            row.editBtn = CreateSmallButton(row, 48, 20, "Edit")
            row.editBtn:SetPoint("RIGHT", -64, 0)

            row.delBtn = CreateSmallButton(row, 58, 20, "Remove")
            row.delBtn:SetPoint("RIGHT", -2, 0)
        end

        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowH))
        row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.01)

        local rec = entry.rec
        row.nameText:SetText(ns.FormatClassColor(rec.class, rec.name))
        if rec.nativeSynced then
            row.badgeText:SetText("|cff66bb6a[Native]|r")
        elseif rec.source == "spam" then
            row.badgeText:SetText("|cffffca28[Spam]|r")
        else
            row.badgeText:SetText("|cff90caf9[Addon]|r")
        end
        row.expText:SetText(ns.FormatExpiry(rec.expiresAt))
        row.noteText:SetText(Truncate(rec.note or "", 36))

        row.editBtn:SetScript("OnClick", function()
            UI:ShowNoteDialog("player", rec.name, rec.note)
        end)
        row.delBtn:SetScript("OnClick", function()
            ns.IgnoreDB:RemovePlayer(rec.name)
            UI:RefreshAll()
        end)
        row:Show()
        return row
    end)
end

-- === Tab 2: Guilds ===

local function BuildGuildsTab(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    p.ignoredModeBtn = CreateSmallButton(p, 130, 22, "Ignored Guilds")
    p.ignoredModeBtn:SetPoint("TOPLEFT", 10, -8)
    p.ignoredModeBtn:SetScript("OnClick", function()
        UI.guildSubMode = "ignored"
        UI:RefreshGuildsTab()
    end)

    p.whitelistModeBtn = CreateSmallButton(p, 115, 22, "Whitelist")
    p.whitelistModeBtn:SetPoint("LEFT", p.ignoredModeBtn, "RIGHT", 6, 0)
    p.whitelistModeBtn:SetScript("OnClick", function()
        UI.guildSubMode = "whitelist"
        UI:RefreshGuildsTab()
    end)

    local searchLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    searchLbl:SetPoint("LEFT", p.whitelistModeBtn, "RIGHT", 16, 0)
    searchLbl:SetText("Search:")

    p.searchBox = CreateEditBox(p, 145, 20)
    p.searchBox:SetPoint("LEFT", searchLbl, "RIGHT", 6, 0)
    p.searchBox:SetScript("OnTextChanged", function()
        UI:RefreshGuildsTab()
    end)

    local addLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    addLbl:SetPoint("TOPLEFT", 10, -38)
    addLbl:SetText("Guild:")

    p.addGuildBox = CreateEditBox(p, 200, 20)
    p.addGuildBox:SetPoint("LEFT", addLbl, "RIGHT", 6, 0)

    local noteLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteLbl:SetPoint("LEFT", p.addGuildBox, "RIGHT", 10, 0)
    noteLbl:SetText("Note:")

    p.addNoteBox = CreateEditBox(p, 175, 20)
    p.addNoteBox:SetPoint("LEFT", noteLbl, "RIGHT", 6, 0)

    local addIgnoreBtn = CreateSmallButton(p, 96, 22, "Ignore Guild")
    addIgnoreBtn:SetPoint("LEFT", p.addNoteBox, "RIGHT", 8, 0)
    addIgnoreBtn:SetScript("OnClick", function()
        local g = strtrim(p.addGuildBox:GetText() or "")
        local n = strtrim(p.addNoteBox:GetText() or "")
        if g == "" then return end
        local ok, err = ns.IgnoreDB:AddGuild(g, { note = n, source = "manual", force = true })
        if ok then
            p.addGuildBox:SetText("")
            p.addNoteBox:SetText("")
        else
            ns.Print("Could not ignore guild: " .. tostring(err))
        end
        UI:RefreshAll()
    end)

    local addWlBtn = CreateSmallButton(p, 80, 22, "Whitelist")
    addWlBtn:SetPoint("LEFT", addIgnoreBtn, "RIGHT", 6, 0)
    addWlBtn:SetScript("OnClick", function()
        local g = strtrim(p.addGuildBox:GetText() or "")
        local n = strtrim(p.addNoteBox:GetText() or "")
        if g == "" then return end
        ns.IgnoreDB:WhitelistGuild(g, n)
        p.addGuildBox:SetText("")
        p.addNoteBox:SetText("")
        UI:RefreshAll()
    end)

    p.list = CreateScrollContainer(p, 704, 370)
    p.list:SetPoint("TOPLEFT", 10, -66)

    return p
end

function UI:RefreshGuildsTab()
    local p = self._panels.guilds
    if not p or not ns.ignore then
        return
    end
    p.ignoredModeBtn:SetText(string.format("Ignored Guilds (%d)", ns.IgnoreDB:GetGuildCount()))
    p.whitelistModeBtn:SetText(string.format("Whitelist (%d)", ns.IgnoreDB:GetWhitelistCount()))
    SetActiveTabButtonStyle(p.ignoredModeBtn, self.guildSubMode == "ignored")
    SetActiveTabButtonStyle(p.whitelistModeBtn, self.guildSubMode == "whitelist")

    local items = (self.guildSubMode == "ignored")
        and ns.IgnoreDB:GetSortedGuilds(p.searchBox:GetText())
        or ns.IgnoreDB:GetSortedWhitelist(p.searchBox:GetText())

    local content = p.list.content
    local rowH = 28

    SetScrollRows(p.list, items, rowH, function(i, entry, row)
        if not row then
            row = CreateFrame("Frame", nil, content)
            row:SetSize(668, rowH)
            row:EnableMouse(true)
            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()

            row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.nameText:SetPoint("LEFT", 6, 0)
            row.nameText:SetWidth(185)
            row.nameText:SetJustifyH("LEFT")

            row.membersText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.membersText:SetPoint("LEFT", row.nameText, "RIGHT", 6, 0)
            row.membersText:SetWidth(75)
            row.membersText:SetJustifyH("LEFT")

            row.reasonText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.reasonText:SetPoint("LEFT", row.membersText, "RIGHT", 6, 0)
            row.reasonText:SetWidth(202)
            row.reasonText:SetJustifyH("LEFT")

            row.editBtn = CreateSmallButton(row, 48, 20, "Edit")
            row.editBtn:SetPoint("RIGHT", -136, 0)
            row.btn1 = CreateSmallButton(row, 68, 20, "Whitelist")
            row.btn1:SetPoint("RIGHT", -64, 0)

            row.btn2 = CreateSmallButton(row, 58, 20, "Remove")
            row.btn2:SetPoint("RIGHT", -2, 0)
        end

        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowH))
        row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.01)

        local rec = entry.rec
        if self.guildSubMode == "ignored" then
            local memCount = ns.GuildCache and ns.GuildCache:GetKnownMemberCount(rec.name) or 0
            row.nameText:SetText("|cffff8a80<" .. rec.name .. ">|r")
            row.membersText:SetText(string.format("%d cached", memCount))
            row.reasonText:SetText(Truncate(rec.reason or rec.note or "Manual", 30))
            row.editBtn:Show()
            row.editBtn:SetScript("OnClick", function()
                UI:ShowNoteDialog("guild", rec.name, rec.note)
            end)
            row.btn1:Show()
            row.btn1:SetText("Whitelist")
            row.btn1:SetScript("OnClick", function()
                ns.IgnoreDB:WhitelistGuild(rec.name, "Whitelisted from Guilds tab")
                UI:RefreshAll()
            end)
            row.btn2:SetScript("OnClick", function()
                ns.IgnoreDB:RemoveGuild(rec.name)
                UI:RefreshAll()
            end)
            row:SetScript("OnEnter", function(selfRow)
                if not GameTooltip then return end
                GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
                GameTooltip:AddLine("<" .. rec.name .. ">", 1, 0.45, 0.45)
                GameTooltip:AddLine("Reason: " .. tostring(rec.reason or "Manual"), 1, 0.82, 0)
                GameTooltip:AddLine("Expiry: " .. ns.FormatExpiry(rec.expiresAt), 0.85, 0.85, 0.85)
                if rec.note and rec.note ~= "" then
                    GameTooltip:AddLine("Note: " .. rec.note, 0.85, 0.85, 0.85, true)
                end
                if rec.sampleMsg and rec.sampleMsg ~= "" then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Triggering message (" .. tostring(rec.sampleSender or "?") .. "):", 0.7, 0.85, 1)
                    GameTooltip:AddLine(rec.sampleMsg, 0.9, 0.9, 0.9, true)
                end
                local members = ns.GuildCache and ns.GuildCache:GetKnownMembers(rec.name) or {}
                if #members > 0 then
                    GameTooltip:AddLine(" ")
                    local shown = {}
                    for m = 1, math.min(#members, 12) do
                        table.insert(shown, members[m])
                    end
                    local extra = (#members > 12) and (" ... (+" .. tostring(#members - 12) .. " more)") or ""
                    GameTooltip:AddLine("Cached members: " .. table.concat(shown, ", ") .. extra, 0.75, 0.75, 0.75, true)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)
        else
            row.nameText:SetText("|cff66bb6a<" .. rec.name .. ">|r")
            row.membersText:SetText("Protected")
            row.reasonText:SetText(Truncate(rec.note or "Whitelisted", 38))
            row.editBtn:Hide()
            row.btn1:Hide()
            row.btn2:SetScript("OnClick", function()
                ns.IgnoreDB:UnwhitelistGuild(rec.name)
                UI:RefreshAll()
            end)
            row:SetScript("OnEnter", nil)
            row:SetScript("OnLeave", nil)
        end

        row:Show()
        return row
    end)
end

-- === Tab 3: Spam Filters ===

local function BuildSpamTab(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    local newBtn = CreateSmallButton(p, 96, 22, "+ New Filter")
    newBtn:SetPoint("TOPLEFT", 10, -8)
    newBtn:SetScript("OnClick", function()
        UI:ShowRuleDialog("spam", nil)
    end)

    local resetBtn = CreateSmallButton(p, 108, 22, "Reset Defaults")
    resetBtn:SetPoint("LEFT", newBtn, "RIGHT", 6, 0)
    resetBtn:SetScript("OnClick", function()
        ns.FilterEngine:ResetDefaultSpamFilters()
        UI:RefreshAll()
    end)

    local testLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    testLbl:SetPoint("TOPLEFT", 10, -38)
    testLbl:SetText("Test Msg:")

    p.testBox = CreateEditBox(p, 420, 20)
    p.testBox:SetPoint("LEFT", testLbl, "RIGHT", 6, 0)

    local testBtn = CreateSmallButton(p, 58, 22, "Test")
    testBtn:SetPoint("LEFT", p.testBox, "RIGHT", 8, 0)
    testBtn:SetScript("OnClick", function()
        local sample = p.testBox:GetText() or ""
        local ctx = ns.FilterEngine:BuildContext(sample, "Trade")
        local matched = nil
        for _, f in ipairs(ns.ignore.spamFilters or {}) do
            if f.enabled and ns.FilterEngine:Evaluate(f.expr, ctx) then
                matched = f
                break
            end
        end
        if matched then
            p.testResult:SetText("|cffff6b6bMATCHED:|r " .. matched.name)
        else
            p.testResult:SetText("|cff66bb6aNo enabled spam filter matched.|r")
        end
    end)

    p.testResult = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.testResult:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)
    p.testResult:SetWidth(155)
    p.testResult:SetJustifyH("LEFT")

    p.list = CreateScrollContainer(p, 704, 370)
    p.list:SetPoint("TOPLEFT", 10, -66)

    return p
end

function UI:RefreshSpamTab()
    local p = self._panels.spam
    if not p or not ns.ignore then
        return
    end
    local items = ns.ignore.spamFilters or {}
    local content = p.list.content
    local rowH = 30

    SetScrollRows(p.list, items, rowH, function(i, f, row)
        if not row then
            row = CreateFrame("Frame", nil, content)
            row:SetSize(668, rowH)
            row:EnableMouse(true)
            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()

            row.cb = CreateCheckbox(row, "", nil)
            row.cb:SetPoint("LEFT", 4, 0)

            row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.nameText:SetPoint("LEFT", row.cb, "RIGHT", 2, 0)
            row.nameText:SetWidth(175)
            row.nameText:SetJustifyH("LEFT")

            row.exprText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.exprText:SetPoint("LEFT", row.nameText, "RIGHT", 6, 0)
            row.exprText:SetWidth(240)
            row.exprText:SetJustifyH("LEFT")

            row.hitsText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.hitsText:SetPoint("LEFT", row.exprText, "RIGHT", 6, 0)
            row.hitsText:SetWidth(60)
            row.hitsText:SetJustifyH("RIGHT")

            row.editBtn = CreateSmallButton(row, 48, 20, "Edit")
            row.editBtn:SetPoint("RIGHT", -56, 0)

            row.delBtn = CreateSmallButton(row, 48, 20, "Del")
            row.delBtn:SetPoint("RIGHT", -2, 0)
        end

        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowH))
        row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.01)
        row.cb:SetChecked(f.enabled == true)
        row.cb:SetScript("OnClick", function(cbSelf)
            f.enabled = cbSelf:GetChecked() and true or false
        end)
        row.nameText:SetText(Truncate(f.name, 26))
        row.exprText:SetText(Truncate(f.expr, 42))
        row.hitsText:SetText(tostring(f.hits or 0) .. " hits")

        row.editBtn:SetScript("OnClick", function()
            UI:ShowRuleDialog("spam", f)
        end)
        if f.builtin then
            row.delBtn:Hide()
        else
            row.delBtn:Show()
            row.delBtn:SetScript("OnClick", function()
                table.remove(ns.ignore.spamFilters, i)
                UI:RefreshAll()
            end)
        end
        row:SetScript("OnEnter", function(selfRow)
            if not GameTooltip then return end
            GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
            GameTooltip:AddLine(f.name, 1, 0.82, 0)
            GameTooltip:AddLine("Expression: " .. tostring(f.expr), 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("Action: " .. (f.action == "ignore_player" and "Hide + Addon-Ignore Sender" or "Hide Message Only"), 0.7, 0.85, 1)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        row:Show()
        return row
    end)
end

-- === Tab 4: Recruit Scanner ===

local function BuildScannerTab(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetAllPoints()

    -- Top master bar
    p.enableCb = CreateCheckbox(p, "Enable Guild Recruitment Scanner", function(val)
        ns.ignore.settings.recruitScanner.enabled = val
    end)
    p.enableCb:SetPoint("TOPLEFT", 10, -8)

    local modeLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    modeLbl:SetPoint("LEFT", p.enableCb.label, "RIGHT", 18, 0)
    modeLbl:SetText("Mode:")

    p.autoModeBtn = CreateSmallButton(p, 86, 20, "Auto-Ignore")
    p.autoModeBtn:SetPoint("LEFT", modeLbl, "RIGHT", 6, 0)
    p.autoModeBtn:SetScript("OnClick", function()
        ns.ignore.settings.recruitScanner.mode = "auto"
        UI:RefreshScannerTab()
    end)

    p.reviewModeBtn = CreateSmallButton(p, 96, 20, "Review Queue")
    p.reviewModeBtn:SetPoint("LEFT", p.autoModeBtn, "RIGHT", 4, 0)
    p.reviewModeBtn:SetScript("OnClick", function()
        ns.ignore.settings.recruitScanner.mode = "review"
        UI:RefreshScannerTab()
    end)

    -- Channels row
    local chLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    chLbl:SetPoint("TOPLEFT", 14, -36)
    chLbl:SetText("Scan Channels:")

    p.chGeneral = CreateCheckbox(p, "General", function(v) ns.ignore.settings.recruitScanner.channels.general = v end)
    p.chGeneral:SetPoint("LEFT", chLbl, "RIGHT", 8, 0)
    p.chTrade = CreateCheckbox(p, "Trade", function(v) ns.ignore.settings.recruitScanner.channels.trade = v end)
    p.chTrade:SetPoint("LEFT", p.chGeneral.label, "RIGHT", 12, 0)
    p.chLfg = CreateCheckbox(p, "LFG", function(v) ns.ignore.settings.recruitScanner.channels.lfg = v end)
    p.chLfg:SetPoint("LEFT", p.chTrade.label, "RIGHT", 12, 0)
    p.chServices = CreateCheckbox(p, "Services", function(v) ns.ignore.settings.recruitScanner.channels.services = v end)
    p.chServices:SetPoint("LEFT", p.chLfg.label, "RIGHT", 12, 0)
    p.chYell = CreateCheckbox(p, "Yell", function(v) ns.ignore.settings.recruitScanner.channels.yell = v end)
    p.chYell:SetPoint("LEFT", p.chServices.label, "RIGHT", 12, 0)

    -- Scanner sub-tabs
    local subDefs = {
        { key = "audit", label = "Audit & Queue", w = 128 },
        { key = "language", label = "Languages", w = 100 },
        { key = "presets", label = "Presets & Flood", w = 120 },
        { key = "rules", label = "Custom Rules", w = 110 },
    }
    local prevBtn = nil
    for _, sd in ipairs(subDefs) do
        local btn = CreateSmallButton(p, sd.w, 22, sd.label)
        if not prevBtn then
            btn:SetPoint("TOPLEFT", 10, -64)
        else
            btn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        end
        btn:SetScript("OnClick", function()
            UI.scannerSubTab = sd.key
            UI:RefreshScannerTab()
        end)
        UI._scannerSubBtns[sd.key] = btn
        prevBtn = btn
    end

    local subArea = CreateFrame("Frame", nil, p)
    subArea:SetPoint("TOPLEFT", 10, -92)
    subArea:SetPoint("BOTTOMRIGHT", -10, 8)

    -- Sub-panel 1: Audit & Review Queue
    local auditPanel = CreateFrame("Frame", nil, subArea)
    auditPanel:SetAllPoints()

    auditPanel.fAll = CreateSmallButton(auditPanel, 58, 20, "All")
    auditPanel.fAll:SetPoint("TOPLEFT", 0, 0)
    auditPanel.fAll:SetScript("OnClick", function() UI.auditFilter = "all"; UI:RefreshScannerTab() end)

    auditPanel.fQueued = CreateSmallButton(auditPanel, 90, 20, "Queued")
    auditPanel.fQueued:SetPoint("LEFT", auditPanel.fAll, "RIGHT", 4, 0)
    auditPanel.fQueued:SetScript("OnClick", function() UI.auditFilter = "queued"; UI:RefreshScannerTab() end)

    auditPanel.fIgnored = CreateSmallButton(auditPanel, 80, 20, "Ignored")
    auditPanel.fIgnored:SetPoint("LEFT", auditPanel.fQueued, "RIGHT", 4, 0)
    auditPanel.fIgnored:SetScript("OnClick", function() UI.auditFilter = "ignored"; UI:RefreshScannerTab() end)

    local clearLogBtn = CreateSmallButton(auditPanel, 80, 20, "Clear Log")
    clearLogBtn:SetPoint("TOPRIGHT", 0, 0)
    clearLogBtn:SetScript("OnClick", function()
        ns.RecruitScanner:ClearAuditLog()
        UI:RefreshAll()
    end)

    auditPanel.list = CreateScrollContainer(auditPanel, 704, 312)
    auditPanel.list:SetPoint("TOPLEFT", 0, -26)
    UI._scannerSubPanels.audit = auditPanel

    -- Sub-panel 2: Languages
    local langPanel = CreatePanelBox(subArea)
    langPanel:SetAllPoints()

    langPanel.enableCb = CreateCheckbox(langPanel, "Enable Language Auto-Ignore", function(v)
        ns.ignore.settings.recruitScanner.language.enabled = v
    end)
    langPanel.enableCb:SetPoint("TOPLEFT", 12, -10)

    langPanel.blockModeBtn = CreateSmallButton(langPanel, 130, 22, "Blocklist Mode")
    langPanel.blockModeBtn:SetPoint("TOPLEFT", 14, -40)
    langPanel.blockModeBtn:SetScript("OnClick", function()
        ns.ignore.settings.recruitScanner.language.mode = "blocklist"
        UI:RefreshScannerTab()
    end)

    langPanel.allowModeBtn = CreateSmallButton(langPanel, 130, 22, "Allowlist Mode")
    langPanel.allowModeBtn:SetPoint("LEFT", langPanel.blockModeBtn, "RIGHT", 6, 0)
    langPanel.allowModeBtn:SetScript("OnClick", function()
        ns.ignore.settings.recruitScanner.language.mode = "allowlist"
        UI:RefreshScannerTab()
    end)

    langPanel.confStrongBtn = CreateSmallButton(langPanel, 118, 22, "Strict (Strong)")
    langPanel.confStrongBtn:SetPoint("LEFT", langPanel.allowModeBtn, "RIGHT", 18, 0)
    langPanel.confStrongBtn:SetScript("OnClick", function()
        ns.ignore.settings.recruitScanner.language.minConfidence = "STRONG"
        UI:RefreshScannerTab()
    end)

    langPanel.confPossibleBtn = CreateSmallButton(langPanel, 118, 22, "Broad (Possible)")
    langPanel.confPossibleBtn:SetPoint("LEFT", langPanel.confStrongBtn, "RIGHT", 4, 0)
    langPanel.confPossibleBtn:SetScript("OnClick", function()
        ns.ignore.settings.recruitScanner.language.minConfidence = "POSSIBLE"
        UI:RefreshScannerTab()
    end)

    langPanel.modeHelp = langPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    langPanel.modeHelp:SetPoint("TOPLEFT", 14, -68)
    langPanel.modeHelp:SetWidth(670)
    langPanel.modeHelp:SetJustifyH("LEFT")

    -- 2-column grid for all 14 languages/scripts
    for idx, item in ipairs(ns.Language.LANGUAGES) do
        local col = (idx - 1) % 2
        local rowIdx = math.floor((idx - 1) / 2)
        local cb = CreateCheckbox(langPanel, item.code .. " — " .. item.label, function(checked)
            local lcfg = ns.ignore.settings.recruitScanner.language
            if lcfg.mode == "allowlist" then
                lcfg.allowed[item.code] = checked
            else
                lcfg.blocked[item.code] = checked
            end
        end)
        cb:SetPoint("TOPLEFT", 16 + col * 320, -96 - rowIdx * 28)
        UI._langCheckboxes[item.code] = cb
    end
    UI._scannerSubPanels.language = langPanel

    -- Sub-panel 3: Presets & Flood
    local presetPanel = CreatePanelBox(subArea)
    presetPanel:SetAllPoints()

    local pHdr = presetPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pHdr:SetPoint("TOPLEFT", 14, -12)
    pHdr:SetText("Recruitment Content Presets")

    presetPanel.cbGdkp = CreateCheckbox(presetPanel, "Auto-ignore GDKP / Paid Boost / Carry guilds", function(v)
        ns.ignore.settings.recruitScanner.presets.gdkpBoost = v
    end)
    presetPanel.cbGdkp:SetPoint("TOPLEFT", 14, -36)

    presetPanel.cbMass = CreateCheckbox(presetPanel, "Auto-ignore Mass-Invite / 'Everyone Welcome' social cesspool ads", function(v)
        ns.ignore.settings.recruitScanner.presets.massInvite = v
    end)
    presetPanel.cbMass:SetPoint("TOPLEFT", 14, -64)

    presetPanel.cbDiscord = CreateCheckbox(presetPanel, "Auto-ignore recruitment ads containing Discord invites or external URLs", function(v)
        ns.ignore.settings.recruitScanner.presets.discordUrl = v
    end)
    presetPanel.cbDiscord:SetPoint("TOPLEFT", 14, -92)

    presetPanel.cbFormat = CreateCheckbox(presetPanel, "Auto-ignore Excessive ALL-CAPS (65%+), Raid Icon Spam (4+), or Symbol Walls", function(v)
        ns.ignore.settings.recruitScanner.presets.formattingSpam = v
    end)
    presetPanel.cbFormat:SetPoint("TOPLEFT", 14, -120)

    local fHdr = presetPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fHdr:SetPoint("TOPLEFT", 14, -162)
    fHdr:SetText("Flood & Multi-Recruiter Detection")

    presetPanel.cbFlood = CreateCheckbox(presetPanel, "Enable Flood / Multi-Alt Auto-Ignore", function(v)
        ns.ignore.settings.recruitScanner.flood.enabled = v
    end)
    presetPanel.cbFlood:SetPoint("TOPLEFT", 14, -186)

    local lblPosts = presetPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lblPosts:SetPoint("TOPLEFT", 20, -220)
    lblPosts:SetText("Max posts per guild:")
    presetPanel.maxPostsBox = CreateEditBox(presetPanel, 44, 20)
    presetPanel.maxPostsBox:SetPoint("LEFT", lblPosts, "RIGHT", 8, 0)

    local lblWin = presetPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lblWin:SetPoint("LEFT", presetPanel.maxPostsBox, "RIGHT", 14, 0)
    lblWin:SetText("within (minutes):")
    presetPanel.winMinBox = CreateEditBox(presetPanel, 44, 20)
    presetPanel.winMinBox:SetPoint("LEFT", lblWin, "RIGHT", 8, 0)

    local lblAlts = presetPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lblAlts:SetPoint("TOPLEFT", 20, -252)
    lblAlts:SetText("Max distinct recruiter alts:")
    presetPanel.maxAltsBox = CreateEditBox(presetPanel, 44, 20)
    presetPanel.maxAltsBox:SetPoint("LEFT", lblAlts, "RIGHT", 8, 0)

    local lblAltWin = presetPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lblAltWin:SetPoint("LEFT", presetPanel.maxAltsBox, "RIGHT", 14, 0)
    lblAltWin:SetText("within (minutes):")
    presetPanel.altWinBox = CreateEditBox(presetPanel, 44, 20)
    presetPanel.altWinBox:SetPoint("LEFT", lblAltWin, "RIGHT", 8, 0)

    local applyFloodBtn = CreateSmallButton(presetPanel, 100, 22, "Save Limits")
    applyFloodBtn:SetPoint("TOPLEFT", 20, -286)
    applyFloodBtn:SetScript("OnClick", function()
        local f = ns.ignore.settings.recruitScanner.flood
        f.maxPosts = math.max(1, tonumber(presetPanel.maxPostsBox:GetText()) or 3)
        f.windowMinutes = math.max(1, tonumber(presetPanel.winMinBox:GetText()) or 5)
        f.maxAlts = math.max(1, tonumber(presetPanel.maxAltsBox:GetText()) or 2)
        f.altWindowMinutes = math.max(1, tonumber(presetPanel.altWinBox:GetText()) or 10)
        ns.Print("Saved flood & multi-recruiter thresholds.")
        UI:RefreshScannerTab()
    end)

    UI._scannerSubPanels.presets = presetPanel

    -- Sub-panel 4: Custom Guild Recruitment Rules
    local rulesPanel = CreateFrame("Frame", nil, subArea)
    rulesPanel:SetAllPoints()

    local newRuleBtn = CreateSmallButton(rulesPanel, 128, 22, "+ New Guild Rule")
    newRuleBtn:SetPoint("TOPLEFT", 0, 0)
    newRuleBtn:SetScript("OnClick", function()
        UI:ShowRuleDialog("recruit", nil)
    end)

    local ruleInfo = rulesPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ruleInfo:SetPoint("LEFT", newRuleBtn, "RIGHT", 10, 0)
    ruleInfo:SetText("Any recruitment ad matching an enabled rule auto-ignores (or queues) that guild.")

    rulesPanel.list = CreateScrollContainer(rulesPanel, 704, 310)
    rulesPanel.list:SetPoint("TOPLEFT", 0, -28)
    UI._scannerSubPanels.rules = rulesPanel

    return p
end

function UI:RefreshScannerTab()
    local p = self._panels.scanner
    if not p or not ns.ignore then
        return
    end
    local cfg = ns.ignore.settings.recruitScanner
    p.enableCb:SetChecked(cfg.enabled == true)
    SetActiveTabButtonStyle(p.autoModeBtn, cfg.mode ~= "review")
    SetActiveTabButtonStyle(p.reviewModeBtn, cfg.mode == "review")

    p.chGeneral:SetChecked(cfg.channels.general == true)
    p.chTrade:SetChecked(cfg.channels.trade == true)
    p.chLfg:SetChecked(cfg.channels.lfg == true)
    p.chServices:SetChecked(cfg.channels.services == true)
    p.chYell:SetChecked(cfg.channels.yell == true)

    local qCount = ns.RecruitScanner:GetQueuedCount()
    self._scannerSubBtns.audit:SetText(qCount > 0 and string.format("Audit & Queue (%d)", qCount) or "Audit & Queue")

    for k, panel in pairs(self._scannerSubPanels) do
        local active = (k == self.scannerSubTab)
        SetActiveTabButtonStyle(self._scannerSubBtns[k], active)
        if active then panel:Show() else panel:Hide() end
    end

    if self.scannerSubTab == "audit" then
        local ap = self._scannerSubPanels.audit
        ap.fQueued:SetText(string.format("Queued (%d)", qCount))
        SetActiveTabButtonStyle(ap.fAll, self.auditFilter == "all")
        SetActiveTabButtonStyle(ap.fQueued, self.auditFilter == "queued")
        SetActiveTabButtonStyle(ap.fIgnored, self.auditFilter == "ignored")

        local entries = ns.RecruitScanner:GetAuditLog(self.auditFilter)
        local content = ap.list.content
        local rowH = 30
        SetScrollRows(ap.list, entries, rowH, function(i, e, row)
            if not row then
                row = CreateFrame("Frame", nil, content)
                row:SetSize(668, rowH)
                row:EnableMouse(true)
                row.bg = row:CreateTexture(nil, "BACKGROUND")
                row.bg:SetAllPoints()

                row.guildText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.guildText:SetPoint("LEFT", 6, 0)
                row.guildText:SetWidth(148)
                row.guildText:SetJustifyH("LEFT")

                row.statusText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.statusText:SetPoint("LEFT", row.guildText, "RIGHT", 4, 0)
                row.statusText:SetWidth(72)
                row.statusText:SetJustifyH("LEFT")

                row.reasonText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                row.reasonText:SetPoint("LEFT", row.statusText, "RIGHT", 4, 0)
                row.reasonText:SetWidth(218)
                row.reasonText:SetJustifyH("LEFT")

                row.dismiss = CreateSmallButton(row, 58, 20, "Dismiss")
                row.dismiss:SetPoint("RIGHT", -146, 0)
                row.act1 = CreateSmallButton(row, 68, 20, "Undo")
                row.act1:SetPoint("RIGHT", -74, 0)

                row.act2 = CreateSmallButton(row, 68, 20, "Whitelist")
                row.act2:SetPoint("RIGHT", -2, 0)
            end

            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowH))
            row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.01)
            row.guildText:SetText("<" .. Truncate(e.guildName, 20) .. ">")

            row.dismiss:Hide()
            if e.status == "queued" then
                row.dismiss:Show()
                row.dismiss:SetScript("OnClick", function()
                    ns.RecruitScanner:DismissQueuedEntry(e.id)
                end)
                row.statusText:SetText("|cffffca28[Queued]|r")
                row.act1:Show()
                row.act1:SetText("Ignore")
                row.act1:SetScript("OnClick", function()
                    ns.RecruitScanner:ApproveQueuedEntry(e.id)
                    UI:RefreshAll()
                end)
                row.act2:Show()
                row.act2:SetText("Whitelist")
                row.act2:SetScript("OnClick", function()
                    ns.RecruitScanner:UndoAuditEntry(e.id, true)
                    UI:RefreshAll()
                end)
            elseif e.status == "ignored" then
                row.statusText:SetText("|cffff6b6b[Ignored]|r")
                row.act1:Show()
                row.act1:SetText("Undo")
                row.act1:SetScript("OnClick", function()
                    ns.RecruitScanner:UndoAuditEntry(e.id, false)
                    UI:RefreshAll()
                end)
                row.act2:Show()
                row.act2:SetText("Whitelist")
                row.act2:SetScript("OnClick", function()
                    ns.RecruitScanner:UndoAuditEntry(e.id, true)
                    UI:RefreshAll()
                end)
            elseif e.status == "whitelisted" then
                row.statusText:SetText("|cff66bb6a[WL]|r")
                row.act1:Hide()
                row.act2:Hide()
            else
                row.statusText:SetText("|cff9e9e9e[" .. tostring(e.status) .. "]|r")
                row.act1:Hide()
                row.act2:Hide()
            end

            if (e.status == "queued" or e.status == "ignored") and not ns.RecruitScanner:CanActOnEntry(e) then
                row.act1:Hide()
                row.act2:Hide()
                if e.status == "ignored" then row.statusText:SetText("|cff9e9e9e[Past]|r") end
            end
            row.reasonText:SetText(Truncate((e.reason or "") .. " — " .. (e.message or ""), 34))
            row:SetScript("OnEnter", function(selfRow)
                if not GameTooltip then return end
                GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
                GameTooltip:AddLine("<" .. tostring(e.guildName) .. ">", 1, 0.82, 0)
                GameTooltip:AddLine("Reason: " .. tostring(e.detail or e.reason), 1, 0.5, 0.5, true)
                GameTooltip:AddLine("Sender: " .. tostring(e.sender) .. " | Channel: " .. tostring(e.channel) .. " | " .. ns.FormatAge(e.ts), 0.75, 0.85, 1)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(tostring(e.message or ""), 0.9, 0.9, 0.9, true)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)
            row:Show()
            return row
        end)

    elseif self.scannerSubTab == "language" then
        local lp = self._scannerSubPanels.language
        local lcfg = cfg.language
        lp.enableCb:SetChecked(lcfg.enabled == true)
        SetActiveTabButtonStyle(lp.blockModeBtn, lcfg.mode ~= "allowlist")
        SetActiveTabButtonStyle(lp.allowModeBtn, lcfg.mode == "allowlist")
        SetActiveTabButtonStyle(lp.confStrongBtn, lcfg.minConfidence ~= "POSSIBLE")
        SetActiveTabButtonStyle(lp.confPossibleBtn, lcfg.minConfidence == "POSSIBLE")

        if lcfg.mode == "allowlist" then
            lp.modeHelp:SetText("Allowlist Mode: Check the languages you WANT to allow. Any guild confidently detected in an unchecked language is auto-ignored (neutral/unclear ads are left alone).")
            for code, cb in pairs(self._langCheckboxes) do
                cb:SetChecked(lcfg.allowed[code] == true)
            end
        else
            lp.modeHelp:SetText("Blocklist Mode: Check each language or script you want to auto-ignore when detected in guild recruitment posts.")
            for code, cb in pairs(self._langCheckboxes) do
                cb:SetChecked(lcfg.blocked[code] == true)
            end
        end

    elseif self.scannerSubTab == "presets" then
        local pp = self._scannerSubPanels.presets
        pp.cbGdkp:SetChecked(cfg.presets.gdkpBoost == true)
        pp.cbMass:SetChecked(cfg.presets.massInvite == true)
        pp.cbDiscord:SetChecked(cfg.presets.discordUrl == true)
        pp.cbFormat:SetChecked(cfg.presets.formattingSpam == true)
        pp.cbFlood:SetChecked(cfg.flood.enabled == true)
        pp.maxPostsBox:SetText(tostring(cfg.flood.maxPosts or 3))
        pp.winMinBox:SetText(tostring(cfg.flood.windowMinutes or 5))
        pp.maxAltsBox:SetText(tostring(cfg.flood.maxAlts or 2))
        pp.altWinBox:SetText(tostring(cfg.flood.altWindowMinutes or 10))

    elseif self.scannerSubTab == "rules" then
        local rp = self._scannerSubPanels.rules
        local rules = ns.ignore.recruitRules or {}
        local content = rp.list.content
        local rowH = 30
        SetScrollRows(rp.list, rules, rowH, function(i, r, row)
            if not row then
                row = CreateFrame("Frame", nil, content)
                row:SetSize(668, rowH)
                row.bg = row:CreateTexture(nil, "BACKGROUND")
                row.bg:SetAllPoints()

                row.cb = CreateCheckbox(row, "", nil)
                row.cb:SetPoint("LEFT", 4, 0)

                row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.nameText:SetPoint("LEFT", row.cb, "RIGHT", 2, 0)
                row.nameText:SetWidth(165)
                row.nameText:SetJustifyH("LEFT")

                row.exprText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                row.exprText:SetPoint("LEFT", row.nameText, "RIGHT", 6, 0)
                row.exprText:SetWidth(250)
                row.exprText:SetJustifyH("LEFT")

                row.hitsText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.hitsText:SetPoint("LEFT", row.exprText, "RIGHT", 6, 0)
                row.hitsText:SetWidth(60)
                row.hitsText:SetJustifyH("RIGHT")

                row.editBtn = CreateSmallButton(row, 48, 20, "Edit")
                row.editBtn:SetPoint("RIGHT", -56, 0)

                row.delBtn = CreateSmallButton(row, 48, 20, "Del")
                row.delBtn:SetPoint("RIGHT", -2, 0)
            end
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowH))
            row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.01)
            row.cb:SetChecked(r.enabled == true)
            row.cb:SetScript("OnClick", function(cbSelf)
                r.enabled = cbSelf:GetChecked() and true or false
            end)
            row.nameText:SetText(Truncate(r.name, 24))
            row.exprText:SetText(Truncate(r.expr, 42))
            row.hitsText:SetText(tostring(r.hits or 0) .. " hits")
            row.editBtn:SetScript("OnClick", function()
                UI:ShowRuleDialog("recruit", r)
            end)
            row.delBtn:SetScript("OnClick", function()
                table.remove(ns.ignore.recruitRules, i)
                UI:RefreshAll()
            end)
            row:Show()
            return row
        end)
    end
end

-- === Main Window Assembly ===

function UI:EnsureFrame()
    if self.frame then
        return self.frame
    end

    local f = CreateFrame("Frame", "MansaberToolsManagementMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(724, 520)
    f:SetFrameStrata("HIGH")
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.06, 0.07, 0.09, 0.95)
    f:SetBackdropBorderColor(0.35, 0.42, 0.52, 0.95)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        if ns.ignore and ns.db.ui.management then
            local pt, _, relPt, x, y = selfFrame:GetPoint()
            ns.db.ui.management.point = pt
            ns.db.ui.management.relativePoint = relPt
            ns.db.ui.management.x = x
            ns.db.ui.management.y = y
        end
    end)
    f:Hide()
    ns.Controller:TrackWindow(f)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "MansaberToolsManagementMainFrame")
    end

    f:ClearAllPoints()
    -- Restore position
    local pos = ns.ignore and ns.db.ui.management
    f:SetPoint((pos and pos.point) or "CENTER", UIParent, (pos and pos.relativePoint) or "CENTER", (pos and pos.x) or 0, (pos and pos.y) or 0)

    -- Header
    f.titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.titleText:SetPoint("TOPLEFT", 14, -12)
    f.titleText:SetText("|cff4fc3f7Mansaber Tools|r |cff888888v" .. tostring(ns.version) .. "|r")

    f.summaryText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.summaryText:SetPoint("TOPRIGHT", -38, -16)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    -- Tab bar
    local tabDefs = {
        { key = "players", label = "Players", w = 112 },
        { key = "guilds", label = "Guilds", w = 112 },
        { key = "spam", label = "Spam Filters", w = 124 },
        { key = "scanner", label = "Recruit Scanner", w = 160 },
    }
    local prevTab = nil
    for _, td in ipairs(tabDefs) do
        local btn = CreateSmallButton(f, td.w, 24, td.label)
        if not prevTab then
            btn:SetPoint("TOPLEFT", 12, -40)
        else
            btn:SetPoint("LEFT", prevTab, "RIGHT", 6, 0)
        end
        btn:SetScript("OnClick", function()
            UI:SelectTab(td.key)
        end)
        self._tabs[td.key] = btn
        prevTab = btn
    end

    local settingsBtn = CreateSmallButton(f, 96, 24, "Settings")
    settingsBtn:SetPoint("TOPRIGHT", -12, -40)
    settingsBtn:SetScript("OnClick", function()
        if ns.SettingsUI then ns.SettingsUI:Show("ignore") end
    end)

    -- Content container
    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 0, -70)
    body:SetPoint("BOTTOMRIGHT", 0, 6)

    self._panels.players = BuildPlayersTab(body)
    self._panels.guilds = BuildGuildsTab(body)
    self._panels.spam = BuildSpamTab(body)
    self._panels.scanner = BuildScannerTab(body)

    self.frame = f
    self:SelectTab((ns.ignore and ns.db.ui.management and ns.db.ui.management.activeTab) or "players")
    return f
end

function UI:SelectTab(tabKey)
    if not self._panels[tabKey] then
        tabKey = "players"
    end
    self.activeTab = tabKey
    if ns.ignore and ns.db.ui.management then
        ns.db.ui.management.activeTab = tabKey
    end
    for k, panel in pairs(self._panels) do
        local active = (k == tabKey)
        SetActiveTabButtonStyle(self._tabs[k], active)
        if active then panel:Show() else panel:Hide() end
    end
    self:RefreshAll()
end

function UI:RefreshHeader()
    if not self.frame or not ns.ignore then
        return
    end
    local pCount = ns.IgnoreDB:GetPlayerCount()
    local gCount = ns.IgnoreDB:GetGuildCount()
    local qCount = ns.RecruitScanner:GetQueuedCount()
    local blocked = ns.ChatFilter and ns.ChatFilter.sessionBlocked or 0
    self.frame.summaryText:SetText(string.format(
        "Players: %d | Guilds: %d | Blocked: %d", pCount, gCount, blocked
    ))
    if self._tabs.scanner then
        self._tabs.scanner:SetText(qCount > 0 and string.format("Recruit Scanner (%d)", qCount) or "Recruit Scanner")
    end
end

function UI:RefreshAll()
    if not self.frame or not ns.ignore then
        return
    end
    self:RefreshHeader()
    if self.activeTab == "players" then
        self:RefreshPlayersTab()
    elseif self.activeTab == "guilds" then
        self:RefreshGuildsTab()
    elseif self.activeTab == "spam" then
        self:RefreshSpamTab()
    elseif self.activeTab == "scanner" then
        self:RefreshScannerTab()
    end
end

function UI:Show(tabKey)
    local f = self:EnsureFrame()
    if tabKey and self._panels[tabKey] then
        self:SelectTab(tabKey)
    else
        self:RefreshAll()
    end
    f:Show()
end

function UI:Hide()
    if self.frame then
        self.frame:Hide()
    end
end

function UI:Toggle()
    local f = self:EnsureFrame()
    if f:IsShown() then
        f:Hide()
    else
        self:RefreshAll()
        f:Show()
    end
end

-- Live UI refresh when underlying data changes
ns:On("IGNORE_DB_CHANGED", function()
    if UI.frame and UI.frame:IsShown() then
        UI:RefreshAll()
    end
end)
ns:On("AUDIT_LOG_CHANGED", function()
    if UI.frame and UI.frame:IsShown() then
        UI:RefreshAll()
    end
end)
ns:On("FILTERS_CHANGED", function()
    if UI.frame and UI.frame:IsShown() then
        UI:RefreshAll()
    end
end)
ns:On("SETTINGS_CHANGED", function()
    if UI.frame and UI.frame:IsShown() then
        UI:RefreshAll()
    end
end)
