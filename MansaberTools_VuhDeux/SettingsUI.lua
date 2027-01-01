local ns = MansaberTools

ns.VuhDeux = ns.VuhDeux or {}
local SettingsUI = {
    selectedMod = "",
    statusMsg = nil,
    quickbindMode = false,
    spellTab = "All",
    spellFilter = "",
}
ns.VuhDeux.SettingsUI = SettingsUI

local ClickCast = ns.VuhDeux.ClickCast
local Spells = ns.VuhDeux.Spells
local Frames = ns.VuhDeux.Frames

local ACTION_LABELS = {
    none = "Default",
    spell = "Cast Spell",
    target = "Target",
    focus = "Set Focus",
    menu = "Unit Menu",
    macro = "Macro",
}

local ACTIVE_ACTION_LABELS = {
    target = "Target Unit",
    focus = "Set Focus",
    menu = "Open Unit Menu",
}

local UNIT_ACTION_CARDS = {
    {
        action = "target",
        name = "Target Unit",
        bindDisplay = "Target Unit",
        tooltipDesc = "Selects the clicked party or raid member as your target (like default Left Click).",
        icon = 132213, -- Ability_Hunter_SniperShot
        defaultMod = "",
        defaultButton = "1",
        defaultLabel = "Left",
    },
    {
        action = "menu",
        name = "Open Unit Menu",
        bindDisplay = "Open Unit Menu",
        tooltipDesc = "Opens the unit's right-click context menu (whisper, inspect, trade, invite, raid mark, etc.).",
        icon = 134063, -- INV_Misc_Gear_01
        defaultMod = "alt-",
        defaultButton = "2",
        defaultLabel = "Alt+Right",
    },
    {
        action = "focus",
        name = "Set Focus",
        bindDisplay = "Set Focus",
        tooltipDesc = "Sets the clicked party or raid member as your focus target.",
        icon = 133885, -- INV_Misc_Eye_01
    },
}

local ACTION_ORDER = { "none", "spell", "target", "focus", "menu", "macro" }

local ICON_BORDER_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function nextAction(current)
    for i = 1, #ACTION_ORDER do
        if ACTION_ORDER[i] == current then
            return ACTION_ORDER[(i % #ACTION_ORDER) + 1]
        end
    end
    return "spell"
end

local function refreshFrames()
    if Frames.preview.active then
        Frames:RenderPreview()
    elseif ns.Enabled("vuhdeux") then
        Frames:ApplyLayout()
    end
end

local function getClassHint()
    if UnitClass then
        local _, cls = UnitClass("player")
        local safe = ns.SafeString(cls)
        if safe and Spells.CLASS_HINTS[safe] then
            return "Common spells: " .. Spells.CLASS_HINTS[safe]
        end
    end
    return "Type any spell name (e.g. Rejuvenation, Flash Heal, Remove Curse) or macro using @unit."
end

local function formatBoundCombos(binds)
    if not binds or #binds == 0 then return nil end
    local parts = {}
    for i = 1, #binds do
        parts[i] = binds[i].comboLabel
    end
    return table.concat(parts, ", ")
end

local function describeBindingTarget(bind)
    if bind.action == "spell" then
        return bind.value
    elseif bind.action == "macro" then
        local oneLine = tostring(bind.value or ""):gsub("[\r\n]+", " ")
        if #oneLine > 44 then oneLine = oneLine:sub(1, 41) .. "..." end
        return "Macro: " .. oneLine
    end
    return ACTIVE_ACTION_LABELS[bind.action] or ACTION_LABELS[bind.action] or tostring(bind.action)
end

local function createQuickbindCard(panel)
    local card = CreateFrame("Button", nil, panel, "BackdropTemplate")
    card:SetBackdrop(ICON_BORDER_BACKDROP)
    card:EnableMouse(true)
    if card.RegisterForClicks then
        card:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
    end

    local iconFrame = CreateFrame("Frame", nil, card, "BackdropTemplate")
    iconFrame:SetSize(30, 30)
    iconFrame:SetPoint("LEFT", 5, 0)
    iconFrame:SetBackdrop(ICON_BORDER_BACKDROP)
    iconFrame:SetBackdropColor(0.03, 0.04, 0.06, 1)
    if iconFrame.EnableMouse then
        iconFrame:EnableMouse(false)
    end

    local tex = iconFrame:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", -2, 2)
    if tex.SetTexCoord then
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    iconFrame.icon = tex
    card.iconFrame = iconFrame

    local nameText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 6, -2)
    nameText:SetPoint("RIGHT", card, "RIGHT", -6, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    card.nameText = nameText

    local subText = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subText:SetPoint("BOTTOMLEFT", iconFrame, "BOTTOMRIGHT", 6, 2)
    subText:SetPoint("RIGHT", card, "RIGHT", -6, 0)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)
    card.subText = subText

    return card
end

local function ensureActionCard(panel, idx)
    local card = panel.actionCards[idx]
    if card then return card end
    card = createQuickbindCard(panel)
    panel.actionCards[idx] = card
    return card
end

local function ensureSpellCard(panel, idx)
    local card = panel.spellCards[idx]
    if card then return card end
    card = createQuickbindCard(panel)
    panel.spellCards[idx] = card
    return card
end

local function ensureTabButton(panel, idx)
    local btn = panel.spellTabButtons[idx]
    if btn then return btn end
    btn = ns.CreateSmallButton(panel, 76, 20, "")
    panel.spellTabButtons[idx] = btn
    return btn
end

local function ensureActiveBindRow(panel, idx)
    local row = panel.activeRows[idx]
    if row then return row end
    row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    row:SetBackdrop(ns.Backdrop.flat)

    row.combo = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.combo:SetPoint("LEFT", 8, 0)
    row.combo:SetWidth(128)
    row.combo:SetJustifyH("LEFT")

    row.target = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.target:SetPoint("LEFT", row.combo, "RIGHT", 6, 0)
    row.target:SetPoint("RIGHT", row, "RIGHT", -58, 0)
    row.target:SetJustifyH("LEFT")
    row.target:SetWordWrap(false)

    row.clearBtn = ns.CreateSmallButton(row, 54, 20, "Clear")
    row.clearBtn:SetPoint("RIGHT", -6, 0)

    panel.activeRows[idx] = row
    return row
end

function SettingsUI:QuickbindAction(action, value, displayLabel, mouseButton)
    if not action or action == "none" then return false end
    local buttonId = ClickCast.MapMouseButton(mouseButton)
    if not buttonId then
        self.statusMsg = "|cffff8066Unsupported mouse button for Quickbind: " .. tostring(mouseButton) .. "|r"
        if self._ccPanel and self._ccPanel.statusText then
            self._ccPanel.statusText:SetText(self.statusMsg)
        end
        return false
    end

    local modPrefix = ClickCast.GetCurrentModifierPrefix()
    local ok, err = ClickCast:SetEntry(modPrefix, buttonId, action, value or "")
    if ok then
        local combo = ClickCast.FormatBindingKey(modPrefix, buttonId)
        local targetLabel = displayLabel or value or ACTIVE_ACTION_LABELS[action] or ACTION_LABELS[action] or action
        self.statusMsg = "|cff66bb6aBound " .. combo .. " -> " .. tostring(targetLabel) .. "|r"
    else
        self.statusMsg = "|cffff8066" .. tostring(err) .. "|r"
    end
    if ns.SettingsUI then ns.SettingsUI:Refresh() end
    return ok
end

function SettingsUI:QuickbindSpell(spell, mouseButton)
    if not spell or not spell.castValue then return false end
    return self:QuickbindAction("spell", spell.castValue, spell.bindDisplay or spell.castValue, mouseButton)
end

function SettingsUI:BuildClickCastPanel(parent, width)
    if not self._ccPanel then
        local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        panel:SetBackdrop(ns.Backdrop.panel)
        panel:SetBackdropColor(ns.Palette.rail[1], ns.Palette.rail[2], ns.Palette.rail[3], 0.90)
        panel:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.65)

        panel.profileText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        panel.profileText:SetPoint("TOPLEFT", 10, -8)
        panel.profileText:SetJustifyH("LEFT")

        panel.resetBtn = ns.CreateSmallButton(panel, 108, 22, "Reset Profile")
        panel.resetBtn:SetPoint("TOPRIGHT", -10, -6)

        -- Quickbind control strip
        local qbBar = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        qbBar:SetBackdrop(ICON_BORDER_BACKDROP)
        panel.qbBar = qbBar

        panel.quickbindBtn = ns.CreateSmallButton(qbBar, 154, 24, "Quickbind: OFF")
        panel.quickbindBtn:SetPoint("TOPLEFT", 8, -8)

        panel.allRanksCb = ns.CreateCheckbox(qbBar, "Show all ranks (off = max rank)")
        panel.allRanksCb:SetPoint("LEFT", panel.quickbindBtn, "RIGHT", 12, 0)

        panel.qbHelp = qbBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        panel.qbHelp:SetPoint("TOPLEFT", 8, -36)
        panel.qbHelp:SetJustifyH("LEFT")
        panel.qbHelp:SetWordWrap(true)

        -- Unit Actions quickbind section (Target Unit, Open Unit Menu, Set Focus)
        panel.actionHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        panel.actionHeader:SetJustifyH("LEFT")
        panel.actionCards = {}

        -- Spellbook header + search + tab filters
        panel.spellHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        panel.spellHeader:SetJustifyH("LEFT")

        panel.spellSearchLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        panel.spellSearchLabel:SetText("Filter:")

        panel.spellSearch = ns.CreateInput(panel, 156, 20)
        panel.spellSearchClear = ns.CreateSmallButton(panel, 52, 20, "Clear")

        panel.spellTabButtons = {}
        panel.spellCards = {}
        panel.emptySpellsText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        panel.emptySpellsText:SetJustifyH("LEFT")
        panel.emptySpellsText:SetWordWrap(true)

        -- Active bindings summary section
        panel.activeHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        panel.activeHeader:SetJustifyH("LEFT")
        panel.activeEmptyText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        panel.activeEmptyText:SetJustifyH("LEFT")
        panel.activeRows = {}

        -- Manual editor section
        panel.manualHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        panel.manualHeader:SetJustifyH("LEFT")

        panel.hintText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        panel.hintText:SetJustifyH("LEFT")
        panel.hintText:SetWordWrap(true)

        panel.modButtons = {}
        for i, mod in ipairs(ClickCast.MODIFIERS) do
            local btn = ns.CreateSmallButton(panel, 72, 22, mod.label)
            btn._modPrefix = mod.prefix
            panel.modButtons[i] = btn
        end

        panel.rows = {}
        for i, b in ipairs(ClickCast.BUTTONS) do
            local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
            row:SetBackdrop(ns.Backdrop.flat)
            row._buttonId = b.id

            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetPoint("TOPLEFT", 8, -8)

            row.defaultHint = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.defaultHint:SetPoint("TOPLEFT", 8, -24)

            row.actionBtn = ns.CreateSmallButton(row, 96, 22, "")
            row.actionBtn:SetPoint("LEFT", 112, 0)

            row.valueBox = ns.CreateInput(row, 168, 22)
            row.valueBox:SetPoint("LEFT", row.actionBtn, "RIGHT", 6, 0)

            row.saveBtn = ns.CreateSmallButton(row, 52, 22, "Save")
            row.saveBtn:SetPoint("LEFT", row.valueBox, "RIGHT", 6, 0)

            row.clearBtn = ns.CreateSmallButton(row, 54, 22, "Clear")
            row.clearBtn:SetPoint("LEFT", row.saveBtn, "RIGHT", 4, 0)

            panel.rows[i] = row
        end

        panel.statusText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        panel.statusText:SetJustifyH("LEFT")
        panel.statusText:SetWordWrap(true)

        panel:HookScript("OnHide", function()
            if not (ns.SettingsUI and ns.SettingsUI:IsOpen()
                and ns.SettingsUI.currentModule == "vuhdeux"
                and ns.SettingsUI.currentCategory == "clickcast") then
                SettingsUI.quickbindMode = false
            end
        end)
        if ns.SettingsUI and ns.SettingsUI.frame and ns.SettingsUI.frame.HookScript then
            ns.SettingsUI.frame:HookScript("OnHide", function()
                SettingsUI.quickbindMode = false
            end)
        end

        self._ccPanel = panel
    end

    local panel = self._ccPanel
    panel:SetParent(parent)
    panel:SetWidth(width)

    local c = ns.db and ns.db.vuhdeux
    local showAllRanks = c and c.showAllSpellRanks == true or false
    local inCombat = InCombatLockdown and InCombatLockdown() == true or false
    local profileLabel = ClickCast:GetProfileLabel()
    local customCount = ClickCast:CountCustomBindings()
    local combatTag = inCombat and "  |cffff8066(Combat: applies after combat)|r" or ""

    panel.profileText:SetText(string.format("|cffffd147Profile:|r %s  ·  %d custom bind(s)%s", profileLabel, customCount, combatTag))
    panel.resetBtn:SetScript("OnClick", function()
        ClickCast:ResetProfile()
        SettingsUI.statusMsg = "|cff66bb6aProfile bindings reset to defaults.|r"
        if ns.SettingsUI then ns.SettingsUI:Refresh() end
    end)

    -- 1. Quickbind mode + All Ranks toggle bar
    local y = -34
    local qbBarH = 62
    panel.qbBar:ClearAllPoints()
    panel.qbBar:SetPoint("TOPLEFT", 8, y)
    panel.qbBar:SetSize(width - 16, qbBarH)
    if self.quickbindMode then
        panel.qbBar:SetBackdropColor(0.09, 0.22, 0.42, 0.96)
        panel.qbBar:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 1)
        ns.SetButtonActive(panel.quickbindBtn, true)
        panel.quickbindBtn:SetText("Quickbind: ON")
        panel.qbHelp:SetText("|cffffd147Quickbind active:|r Click any unit action or spell below with mouse + Shift/Ctrl/Alt to bind.")
    else
        panel.qbBar:SetBackdropColor(ns.Palette.panel[1], ns.Palette.panel[2], ns.Palette.panel[3], 0.92)
        panel.qbBar:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.9)
        ns.SetButtonActive(panel.quickbindBtn, false)
        panel.quickbindBtn:SetText("Quickbind: OFF")
        panel.qbHelp:SetText("Enable Quickbind to click any unit action or spell below with a mouse + modifier combo.")
    end
    panel.qbHelp:SetWidth(width - 34)

    panel.quickbindBtn:SetScript("OnClick", function()
        SettingsUI.quickbindMode = not SettingsUI.quickbindMode
        SettingsUI.statusMsg = SettingsUI.quickbindMode
            and "|cffffd147Quickbind ON — click any unit action or spell below with mouse + modifier combo.|r"
            or "Quickbind OFF."
        if ns.SettingsUI then ns.SettingsUI:Refresh() end
    end)

    panel.allRanksCb:SetChecked(showAllRanks)
    panel.allRanksCb:SetScript("OnClick", function(selfCb)
        if not ns.db or not ns.db.vuhdeux then return end
        ns.db.vuhdeux.showAllSpellRanks = selfCb:GetChecked() == true
        SettingsUI.statusMsg = ns.db.vuhdeux.showAllSpellRanks
            and "Showing all individual spell ranks (binds exact rank)."
            or "Showing one entry per spell (always casts highest learned rank)."
        ns:Emit("SETTINGS_CHANGED")
        if ns.SettingsUI then ns.SettingsUI:Refresh() end
    end)

    y = y - qbBarH - 10

    -- 2. Built-in Unit Actions (Target Unit, Open Unit Menu, Set Focus)
    panel.actionHeader:ClearAllPoints()
    panel.actionHeader:SetPoint("TOPLEFT", 10, y)
    panel.actionHeader:SetText("|cffffd147Unit Actions|r  |cff8fa6c9(Target, Right-Click Menu & Focus)|r")
    y = y - 20

    local actionCols = #UNIT_ACTION_CARDS
    local actionGapX = 6
    local actionCardW = math.floor((width - 16 - actionGapX * (actionCols - 1)) / actionCols)
    local actionCardH = 40

    for i, act in ipairs(UNIT_ACTION_CARDS) do
        local card = ensureActionCard(panel, i)
        local cx = 8 + (i - 1) * (actionCardW + actionGapX)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", cx, y)
        card:SetSize(actionCardW, actionCardH)
        card._unitAction = act.action

        local customBinds = ClickCast:FindBindingsForAction(act.action)
        local boundText = formatBoundCombos(customBinds)
        local defaultActive = false
        if act.defaultButton then
            defaultActive = (ClickCast:GetEntry(act.defaultMod or "", act.defaultButton) == nil)
        end

        local bgR, bgG, bgB, bgA
        if boundText then
            bgR, bgG, bgB, bgA = 0.08, 0.22, 0.20, 0.72
        else
            local bg = ns.Palette.rowEven
            bgR, bgG, bgB, bgA = bg[1], bg[2], bg[3], bg[4]
        end

        card.iconFrame.icon:SetTexture(act.icon)

        local function applyActionRestStyle(selfCard)
            selfCard:SetBackdropColor(bgR, bgG, bgB, bgA)
            if SettingsUI.quickbindMode then
                selfCard:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 0.85)
                selfCard.iconFrame:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 1)
            elseif boundText then
                selfCard:SetBackdropBorderColor(0.40, 0.78, 0.45, 0.70)
                selfCard.iconFrame:SetBackdropBorderColor(0.40, 0.78, 0.45, 0.95)
            else
                selfCard:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.45)
                selfCard.iconFrame:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.9)
            end
        end
        applyActionRestStyle(card)

        card.nameText:SetText(act.name)
        if boundText then
            card.subText:SetText("|cff66bb6a" .. boundText .. "|r")
        elseif defaultActive then
            card.subText:SetText("|cff8fa6c9Default: " .. act.defaultLabel .. "|r")
        else
            card.subText:SetText("Not bound")
        end

        card:SetScript("OnEnter", function(selfCard)
            if SettingsUI.quickbindMode then
                selfCard:SetBackdropColor(0.11, 0.26, 0.46, 0.94)
                selfCard:SetBackdropBorderColor(0.40, 0.95, 0.55, 1)
                selfCard.iconFrame:SetBackdropBorderColor(0.40, 0.95, 0.55, 1)
            else
                selfCard:SetBackdropColor(ns.Palette.rowHover[1], ns.Palette.rowHover[2], ns.Palette.rowHover[3], ns.Palette.rowHover[4])
                selfCard:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 0.75)
            end
            if GameTooltip and GameTooltip.SetOwner then
                GameTooltip:SetOwner(selfCard, "ANCHOR_RIGHT")
                if GameTooltip.SetText then
                    GameTooltip:SetText(act.name, 1, 1, 1)
                end
                if GameTooltip.AddLine then
                    GameTooltip:AddLine(act.tooltipDesc, 1, 0.88, 0.48, true)
                    if boundText then
                        GameTooltip:AddLine("Bound: " .. boundText, 0.40, 0.78, 0.45, true)
                    end
                    if defaultActive then
                        GameTooltip:AddLine("Default active: " .. act.defaultLabel, 0.65, 0.75, 0.88, true)
                    end
                    GameTooltip:AddLine(" ")
                    if SettingsUI.quickbindMode then
                        GameTooltip:AddLine("Quickbind ON: Click anywhere on this action with any mouse button + Shift/Ctrl/Alt to bind.", 0.31, 0.76, 0.97, true)
                    else
                        GameTooltip:AddLine("Enable Quickbind Mode above to bind by clicking this action.", 0.7, 0.7, 0.7, true)
                    end
                end
                GameTooltip:Show()
            end
        end)

        card:SetScript("OnLeave", function(selfCard)
            applyActionRestStyle(selfCard)
            if GameTooltip and GameTooltip.Hide then
                GameTooltip:Hide()
            end
        end)

        card:SetScript("OnClick", function(_, mouseButton)
            if not SettingsUI.quickbindMode then
                SettingsUI.statusMsg = "|cffffd264Turn on Quickbind Mode above, then click any action or spell to bind it.|r"
                panel.statusText:SetText(SettingsUI.statusMsg)
                return
            end
            SettingsUI:QuickbindAction(act.action, "", act.bindDisplay, mouseButton)
        end)

        card:Show()
    end

    y = y - actionCardH - 12

    -- 3. Available Spells list (from player's spellbook)
    local allSpells, tabs = Spells.GetPlayerSpells(showAllRanks)
    local tabValid = false
    for i = 1, #tabs do
        if tabs[i] == self.spellTab then tabValid = true; break end
    end
    if not tabValid then self.spellTab = "All" end

    local rankModeTag = showAllRanks and "All Ranks" or "Max Rank"
    panel.spellHeader:ClearAllPoints()
    panel.spellHeader:SetPoint("TOPLEFT", 10, y)
    panel.spellHeader:SetText(string.format("|cffffd147Available Spells|r  |cff8fa6c9(%s · %d)|r", rankModeTag, #allSpells))

    panel.spellSearchClear:ClearAllPoints()
    panel.spellSearchClear:SetPoint("TOPRIGHT", -10, y + 2)
    panel.spellSearchClear:SetEnabled(self.spellFilter ~= "")
    panel.spellSearchClear:SetScript("OnClick", function()
        SettingsUI.spellFilter = ""
        panel.spellSearch:SetText("")
        panel.spellSearch:ClearFocus()
        if ns.SettingsUI then ns.SettingsUI:Refresh() end
    end)

    panel.spellSearch:ClearAllPoints()
    panel.spellSearch:SetPoint("RIGHT", panel.spellSearchClear, "LEFT", -6, 0)
    if not (panel.spellSearch.HasFocus and panel.spellSearch:HasFocus()) then
        panel.spellSearch:SetText(self.spellFilter or "")
    end
    panel.spellSearch:SetScript("OnTextChanged", function(box)
        local txt = strtrim(box:GetText() or "")
        if txt ~= (SettingsUI.spellFilter or "") then
            SettingsUI.spellFilter = txt
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end
    end)

    panel.spellSearchLabel:ClearAllPoints()
    panel.spellSearchLabel:SetPoint("RIGHT", panel.spellSearch, "LEFT", -6, 0)

    y = y - 24

    -- Skill-line tab filter buttons (wrap cleanly if needed)
    local tabX = 10
    local tabRowY = y
    local maxRight = width - 10
    for i, tabName in ipairs(tabs) do
        local btn = ensureTabButton(panel, i)
        local bw = math.max(54, math.min(126, (#tabName * 7) + 22))
        if tabX + bw > maxRight and tabX > 10 then
            tabX = 10
            tabRowY = tabRowY - 24
        end
        btn:SetSize(bw, 20)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", tabX, tabRowY)
        local isSel = (tabName == self.spellTab)
        btn:SetText(tabName)
        ns.SetButtonActive(btn, isSel)
        btn:SetScript("OnClick", function()
            SettingsUI.spellTab = tabName
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end)
        btn:Show()
        tabX = tabX + bw + 4
    end
    for i = #tabs + 1, #panel.spellTabButtons do
        panel.spellTabButtons[i]:Hide()
    end
    y = tabRowY - 26

    -- Filter spells by selected tab & search text
    local needle = string.lower(self.spellFilter or "")
    local visibleSpells = {}
    for i = 1, #allSpells do
        local sp = allSpells[i]
        local tabOk = (self.spellTab == "All") or (sp.tabName == self.spellTab)
        local textOk = (needle == "")
            or string.lower(sp.name):find(needle, 1, true) ~= nil
            or string.lower(sp.castValue):find(needle, 1, true) ~= nil
            or string.lower(sp.tabName or ""):find(needle, 1, true) ~= nil
        if tabOk and textOk then
            visibleSpells[#visibleSpells + 1] = sp
        end
    end

    if #visibleSpells == 0 then
        for i = 1, #panel.spellCards do
            panel.spellCards[i]:Hide()
        end
        panel.emptySpellsText:ClearAllPoints()
        panel.emptySpellsText:SetPoint("TOPLEFT", 12, y - 4)
        panel.emptySpellsText:SetWidth(width - 24)
        if #allSpells == 0 then
            panel.emptySpellsText:SetText("No castable spells were read from your spellbook yet. You can still enter spells manually below.")
        else
            panel.emptySpellsText:SetText("No spells match the current tab or search filter.")
        end
        panel.emptySpellsText:Show()
        y = y - 34
    else
        panel.emptySpellsText:Hide()
        local cols = 2
        local gapX = 6
        local gapY = 4
        local cardW = math.floor((width - 16 - gapX) / cols)
        local cardH = 40

        for i, spell in ipairs(visibleSpells) do
            local card = ensureSpellCard(panel, i)
            local col = (i - 1) % cols
            local rowIdx = math.floor((i - 1) / cols)
            local cx = 8 + col * (cardW + gapX)
            local cy = y - rowIdx * (cardH + gapY)

            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", cx, cy)
            card:SetSize(cardW, cardH)

            local binds = ClickCast:FindBindingsForSpell(spell.castValue)
            local boundText = formatBoundCombos(binds)

            local bgR, bgG, bgB, bgA
            if boundText then
                bgR, bgG, bgB, bgA = 0.08, 0.22, 0.20, 0.72
            else
                local bg = (rowIdx % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
                bgR, bgG, bgB, bgA = bg[1], bg[2], bg[3], bg[4]
            end

            card.iconFrame.icon:SetTexture(spell.icon or 134400)

            local function applyCardRestStyle(selfCard)
                selfCard:SetBackdropColor(bgR, bgG, bgB, bgA)
                if SettingsUI.quickbindMode then
                    selfCard:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 0.85)
                    selfCard.iconFrame:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 1)
                elseif boundText then
                    selfCard:SetBackdropBorderColor(0.40, 0.78, 0.45, 0.70)
                    selfCard.iconFrame:SetBackdropBorderColor(0.40, 0.78, 0.45, 0.95)
                else
                    selfCard:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.45)
                    selfCard.iconFrame:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.9)
                end
            end
            applyCardRestStyle(card)

            local titleText = spell.name
            if showAllRanks and spell.rankLabel then
                titleText = spell.name .. " |cff9aa8b8(" .. spell.rankLabel .. ")|r"
            elseif not showAllRanks and spell.maxRank then
                titleText = spell.name .. " |cff80cbc4(Max)|r"
            end
            card.nameText:SetText(titleText)

            if boundText then
                card.subText:SetText("|cff66bb6a" .. boundText .. "|r")
            else
                card.subText:SetText(spell.displaySub or "")
            end

            card:SetScript("OnEnter", function(selfCard)
                if SettingsUI.quickbindMode then
                    selfCard:SetBackdropColor(0.11, 0.26, 0.46, 0.94)
                    selfCard:SetBackdropBorderColor(0.40, 0.95, 0.55, 1)
                    selfCard.iconFrame:SetBackdropBorderColor(0.40, 0.95, 0.55, 1)
                else
                    selfCard:SetBackdropColor(ns.Palette.rowHover[1], ns.Palette.rowHover[2], ns.Palette.rowHover[3], ns.Palette.rowHover[4])
                    selfCard:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 0.75)
                end
                if GameTooltip and GameTooltip.SetOwner then
                    GameTooltip:SetOwner(selfCard, "ANCHOR_RIGHT")
                    local setOk = false
                    if spell.spellID and GameTooltip.SetSpellByID then
                        setOk = pcall(GameTooltip.SetSpellByID, GameTooltip, spell.spellID)
                    end
                    if not setOk and GameTooltip.SetText then
                        GameTooltip:SetText(spell.bindDisplay or spell.name, 1, 1, 1)
                    end
                    if GameTooltip.AddLine then
                        GameTooltip:AddLine(" ")
                        if SettingsUI.quickbindMode then
                            GameTooltip:AddLine("Quickbind ON: Click anywhere on this spell with any mouse button + Shift/Ctrl/Alt to bind.", 0.31, 0.76, 0.97, true)
                        else
                            GameTooltip:AddLine("Enable Quickbind Mode above to bind by clicking this spell.", 0.7, 0.7, 0.7, true)
                        end
                    end
                    GameTooltip:Show()
                end
            end)

            card:SetScript("OnLeave", function(selfCard)
                applyCardRestStyle(selfCard)
                if GameTooltip and GameTooltip.Hide then
                    GameTooltip:Hide()
                end
            end)

            card:SetScript("OnClick", function(_, mouseButton)
                if not SettingsUI.quickbindMode then
                    SettingsUI.statusMsg = "|cffffd264Turn on Quickbind Mode above, then click any action or spell to bind it.|r"
                    panel.statusText:SetText(SettingsUI.statusMsg)
                    return
                end
                SettingsUI:QuickbindSpell(spell, mouseButton)
            end)

            card:Show()
        end
        for i = #visibleSpells + 1, #panel.spellCards do
            panel.spellCards[i]:Hide()
        end

        local numRows = math.ceil(#visibleSpells / cols)
        y = y - (numRows * (cardH + gapY)) - 8
    end

    -- 3. Active Custom Bindings summary (covers all 8 modifier combinations)
    local activeBinds = ClickCast:GetSortedCustomBindings()
    panel.activeHeader:ClearAllPoints()
    panel.activeHeader:SetPoint("TOPLEFT", 10, y)
    panel.activeHeader:SetText(string.format("|cffffd147Active Custom Bindings|r  |cff8fa6c9(%d)|r", #activeBinds))
    y = y - 22

    if #activeBinds == 0 then
        for i = 1, #panel.activeRows do
            panel.activeRows[i]:Hide()
        end
        panel.activeEmptyText:ClearAllPoints()
        panel.activeEmptyText:SetPoint("TOPLEFT", 12, y - 2)
        panel.activeEmptyText:SetText("No custom bindings yet. Unbound Left = Target · Alt+Right = Menu.")
        panel.activeEmptyText:Show()
        y = y - 24
    else
        panel.activeEmptyText:Hide()
        for i, bind in ipairs(activeBinds) do
            local row = ensureActiveBindRow(panel, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 8, y)
            row:SetSize(width - 16, 24)
            local bg = (i % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
            row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
            row.combo:SetText("|cffffd147" .. bind.comboLabel .. "|r")
            row.target:SetText(describeBindingTarget(bind))
            row.clearBtn:SetScript("OnClick", function()
                ClickCast:ClearEntry(bind.modPrefix, bind.buttonId)
                SettingsUI.statusMsg = "|cff66bb6aCleared " .. bind.comboLabel .. ".|r"
                if ns.SettingsUI then ns.SettingsUI:Refresh() end
            end)
            row:Show()
            y = y - 26
        end
        for i = #activeBinds + 1, #panel.activeRows do
            panel.activeRows[i]:Hide()
        end
        y = y - 6
    end

    -- 4. Manual Binding Editor (Target, Focus, Unit Menu, Macros, custom spell names)
    panel.manualHeader:ClearAllPoints()
    panel.manualHeader:SetPoint("TOPLEFT", 10, y)
    panel.manualHeader:SetText("|cffffd147Manual Binding Editor|r  |cff8fa6c9(Target, Focus, Menu & @unit Macros)|r")
    y = y - 20

    panel.hintText:ClearAllPoints()
    panel.hintText:SetPoint("TOPLEFT", 10, y)
    panel.hintText:SetWidth(width - 20)
    panel.hintText:SetText(getClassHint())
    y = y - 30

    for i, btn in ipairs(panel.modButtons) do
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 10 + (i - 1) * 78, y)
        local isSel = (btn._modPrefix == self.selectedMod)
        local lbl = btn._modPrefix == "" and "None"
            or (btn._modPrefix == "shift-" and "Shift")
            or (btn._modPrefix == "ctrl-" and "Ctrl")
            or "Alt"
        btn:SetText(lbl)
        ns.SetButtonActive(btn, isSel)
        btn:SetScript("OnClick", function()
            SettingsUI.selectedMod = btn._modPrefix
            SettingsUI.statusMsg = nil
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end)
    end
    y = y - 30

    local modPrefix = self.selectedMod
    local inputW = math.max(110, width - 356)

    for i, b in ipairs(ClickCast.BUTTONS) do
        local row = panel.rows[i]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, y)
        row:SetSize(width - 16, 42)
        local bg = (i % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
        row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])

        local saved = ClickCast:GetEntry(modPrefix, b.id)
        local def = ClickCast:GetDefaultEntry(modPrefix, b.id)
        local curAction = (saved and saved.action) or "none"
        local curValue = (saved and saved.value) or ""

        row.label:SetText(b.label)
        if curAction == "none" then
            local defDesc = def.action == "target" and "Default: Target"
                or (def.action == "menu" and "Default: Unit Menu")
                or "Unbound"
            row.defaultHint:SetText(defDesc)
        else
            row.defaultHint:SetText("|cff66bb6aCustom|r")
        end

        row.actionBtn:SetText(ACTION_LABELS[curAction] or curAction)
        row.actionBtn:SetScript("OnClick", function()
            local nxt = nextAction(curAction)
            if nxt == "spell" or nxt == "macro" then
                local existing = row.valueBox:GetText()
                if strtrim(existing or "") ~= "" then
                    local ok, err = ClickCast:SetEntry(modPrefix, b.id, nxt, existing)
                    SettingsUI.statusMsg = ok and "|cff66bb6aBinding saved.|r" or ("|cffff8066" .. tostring(err) .. "|r")
                else
                    row._pendingAction = nxt
                    row.actionBtn:SetText(ACTION_LABELS[nxt])
                    row.valueBox:SetEnabled(true)
                    row.valueBox:SetFocus()
                    SettingsUI.statusMsg = nxt == "spell"
                        and "|cffffd264Type a spell name and click Save.|r"
                        or "|cffffd264Type a macro using @unit (no @mouseover) and click Save.|r"
                    panel.statusText:SetText(SettingsUI.statusMsg)
                    return
                end
            else
                row._pendingAction = nil
                ClickCast:SetEntry(modPrefix, b.id, nxt, "")
                SettingsUI.statusMsg = "|cff66bb6aBinding updated.|r"
            end
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end)

        local effectiveAction = row._pendingAction or curAction
        local needsText = (effectiveAction == "spell" or effectiveAction == "macro")
        row.valueBox:SetWidth(inputW)
        row.valueBox:SetEnabled(needsText)
        if not (row.valueBox.HasFocus and row.valueBox:HasFocus()) then
            row.valueBox:SetText(curValue)
        end

        local function commitRow()
            row.valueBox:ClearFocus()
            local actionToSave = row._pendingAction or curAction
            if actionToSave == "none" then
                actionToSave = "spell"
            end
            local ok, err = ClickCast:SetEntry(modPrefix, b.id, actionToSave, row.valueBox:GetText())
            if ok then
                row._pendingAction = nil
                SettingsUI.statusMsg = "|cff66bb6aSaved " .. b.label .. ".|r"
            else
                SettingsUI.statusMsg = "|cffff8066" .. tostring(err) .. "|r"
            end
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end

        row.valueBox:SetScript("OnEnterPressed", commitRow)
        row.valueBox:SetScript("OnEscapePressed", function(box)
            row._pendingAction = nil
            box:ClearFocus()
            box:SetText(curValue)
        end)
        row.saveBtn:SetEnabled(needsText)
        row.saveBtn:SetScript("OnClick", commitRow)

        row.clearBtn:SetEnabled(saved ~= nil or row._pendingAction ~= nil)
        row.clearBtn:SetScript("OnClick", function()
            row._pendingAction = nil
            ClickCast:ClearEntry(modPrefix, b.id)
            SettingsUI.statusMsg = "|cff66bb6aCleared " .. b.label .. ".|r"
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end)

        y = y - 46
    end

    panel.statusText:ClearAllPoints()
    panel.statusText:SetPoint("TOPLEFT", 10, y - 4)
    panel.statusText:SetWidth(width - 20)
    panel.statusText:SetText(self.statusMsg or "Unbound Left = Target · Unbound Alt+Right = Unit Menu · Macros support @unit / {unit}.")

    local totalH = (-y) + 28
    panel:SetHeight(totalH)
    panel:Show()
    return panel, totalH
end

SettingsUI._buffListState = SettingsUI._buffListState or {}

function SettingsUI:BuildBuffFlagsPanel(parent, width)
    local c = ns.db and ns.db.vuhdeux
    local flags = (c and c.buffFlags) or {}
    local showBuffs = c and c.showBuffs == true
    local onlyCastable = c and c.onlyCastableBuffs == true
    local ordered = Spells.GetDisplayRaidBuffs(c)
    local isCustom = c and type(c.buffOrder) == "table" and #c.buffOrder > 0

    local items = {}
    for i, group in ipairs(ordered) do
        local checked = flags[group.key]
        if checked == nil then checked = group.defaultOn == true end
        items[i] = {
            id = group.key,
            label = group.label,
            icon = group.icon,
            checked = checked == true,
            tag = checked and nil or "off",
            dim = not checked,
        }
    end

    local infoMsg = onlyCastable
        and (#items > 0
            and "Showing only buffs you can cast. Drag or click to prioritize; toggle to watch."
            or "No built-in raid buffs match your class (add custom buffs below).")
        or "Drag or click to prioritize the 3 buff slots per unit. Toggle to watch."

    local panel, totalH = ns.BuildReorderList(self._buffListState, parent, width, {
        items = items,
        isCustom = isCustom,
        disabled = not showBuffs,
        disabledText = "Enable 'Show optional buffs' above to toggle and prioritize watched raid buffs.",
        infoText = infoMsg,
        onMove = function(key, targetIndex)
            if not c then return end
            local targetKey = ordered[targetIndex] and ordered[targetIndex].key
            local destIdx = targetIndex
            if targetKey then
                local full = Spells.GetOrderedRaidBuffs(c)
                for idx = 1, #full do
                    if full[idx].key == targetKey then
                        destIdx = idx
                        break
                    end
                end
            end
            if Spells.MoveBuffTo(key, destIdx, c) then
                refreshFrames()
                ns:Emit("SETTINGS_CHANGED")
                if ns.SettingsUI then ns.SettingsUI:Refresh() end
            end
        end,
        onToggle = function(key, checked)
            if not c then return end
            c.buffFlags = c.buffFlags or {}
            c.buffFlags[key] = checked == true
            refreshFrames()
            ns:Emit("SETTINGS_CHANGED")
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end,
        onReset = function()
            if not c then return end
            Spells.ResetBuffOrder(c)
            refreshFrames()
            ns:Emit("SETTINGS_CHANGED")
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end,
    })
    self._buffPanel = panel
    return panel, totalH
end
