local _, ns = ...

ns.Palette = {
    bg = { 0.055, 0.07, 0.10, 0.96 },
    panel = { 0.09, 0.11, 0.15, 0.90 },
    rail = { 0.04, 0.055, 0.08, 0.92 },
    border = { 0.35, 0.42, 0.55, 0.95 },
    subtleBorder = { 0.24, 0.30, 0.40, 0.80 },
    accent = { 0.31, 0.76, 0.97, 1 },
    rowEven = { 0.13, 0.16, 0.22, 0.55 },
    rowOdd = { 0.10, 0.13, 0.18, 0.35 },
    rowActive = { 0.10, 0.36, 0.55, 0.90 },
}

ns.Backdrop = {
    window = {
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
    },
    panel = {
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
    },
    flat = {
        bgFile = "Interface\\Buttons\\WHITE8x8",
    },
}

function ns.CreateSmallButton(parent, width, height, label)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, height)
    btn:SetText(label)
    local fs = btn:GetFontString()
    if fs then
        fs:SetFontObject("GameFontNormalSmall")
    end
    return btn
end

function ns.CreatePanelBox(parent, bg, border)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop(ns.Backdrop.panel)
    local c = bg or ns.Palette.panel
    local b = border or ns.Palette.subtleBorder
    f:SetBackdropColor(c[1], c[2], c[3], c[4])
    f:SetBackdropBorderColor(b[1], b[2], b[3], b[4])
    return f
end

function ns.CreateCheckbox(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cb.label:SetText(label or "")
    if onClick then
        cb:SetScript("OnClick", function(self)
            onClick(self:GetChecked() == true, self)
        end)
    end
    return cb
end

function ns.CreateInput(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width or 140, height or 22)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box
end

function ns.CreateWindow(name, width, height, opts)
    opts = opts or {}
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetFrameStrata(opts.strata or "DIALOG")
    f:SetBackdrop(ns.Backdrop.window)
    local bg = opts.bg or ns.Palette.bg
    local br = opts.border or ns.Palette.border
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    f:SetBackdropBorderColor(br[1], br[2], br[3], br[4])
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not opts.combatSafeDrag or not (InCombatLockdown and InCombatLockdown()) then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if opts.onDragStop then opts.onDragStop(self) end
    end)
    f:Hide()
    return f
end

-- Reusable pooled reorderable list supporting both Drag-and-Drop (floating ghost
-- + cyan insertion bar) and Click-to-Place (click to pick up, click target row
-- to move, right-click or re-click to cancel).
function ns.BuildReorderList(state, parent, width, opts)
    local ROW_H = 26
    local ROW_GAP = 2
    local ROW_STEP = ROW_H + ROW_GAP
    local LIST_TOP = 42

    if not state.panel then
        local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        panel:SetBackdrop(ns.Backdrop.flat)
        panel:SetBackdropColor(0.05, 0.07, 0.11, 0.90)

        panel.info = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        panel.info:SetPoint("TOPLEFT", 10, -8)
        panel.info:SetJustifyH("LEFT")
        panel.info:SetWordWrap(true)

        panel.resetBtn = ns.CreateSmallButton(panel, 118, 22, "Reset Default")
        panel.resetBtn:SetPoint("TOPRIGHT", -10, -8)

        -- Bright cyan insertion indicator line shown during drag or click-to-place hover
        local dropLine = panel:CreateTexture(nil, "OVERLAY")
        dropLine:SetHeight(2)
        dropLine:SetColorTexture(0.31, 0.76, 0.97, 1)
        dropLine:Hide()
        panel.dropLine = dropLine

        -- Floating ghost row following the mouse while dragging
        local ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        ghost:SetFrameStrata("TOOLTIP")
        ghost:SetBackdrop(ns.Backdrop.panel)
        ghost:SetBackdropColor(0.10, 0.36, 0.55, 0.94)
        ghost:SetBackdropBorderColor(0.31, 0.76, 0.97, 1)
        ghost:SetHeight(ROW_H)
        ghost.text = ghost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ghost.text:SetPoint("LEFT", 10, 0)
        ghost:Hide()
        panel.ghost = ghost

        panel.rows = {}
        panel:HookScript("OnHide", function()
            state.draggingIndex = nil
            state.dropIndex = nil
            state.pickedIndex = nil
            panel:SetScript("OnUpdate", nil)
            panel.ghost:Hide()
            panel.dropLine:Hide()
        end)

        state.panel = panel
    end

    local panel = state.panel
    panel:SetParent(parent)
    panel:SetWidth(width)

    local items = opts.items or {}
    local count = #items
    local isCustom = opts.isCustom == true
    local listDisabled = opts.disabled == true
    local hasToggle = type(opts.onToggle) == "function"
    local baseInfo = opts.infoText or "Drag any row to reorder, or click a row to pick it up and click another row to place it."

    if listDisabled then
        state.draggingIndex = nil
        state.dropIndex = nil
        state.pickedIndex = nil
        panel:SetScript("OnUpdate", nil)
        panel.ghost:Hide()
        panel.dropLine:Hide()
    elseif state.pickedIndex and state.pickedIndex > count then
        state.pickedIndex = nil
    end

    local function positionDropLine(targetIdx, sourceIdx)
        if listDisabled or not targetIdx or targetIdx < 1 or targetIdx > count then
            panel.dropLine:Hide()
            return
        end
        local lineY
        if sourceIdx and targetIdx > sourceIdx then
            -- Moving downward: lands below the target row
            lineY = -(LIST_TOP + (targetIdx * ROW_STEP) - ROW_GAP)
        else
            -- Moving upward (or same slot): lands above the target row
            lineY = -(LIST_TOP + ((targetIdx - 1) * ROW_STEP))
        end
        panel.dropLine:ClearAllPoints()
        panel.dropLine:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, lineY)
        panel.dropLine:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, lineY)
        panel.dropLine:Show()
    end

    local function paintRows()
        local picked = state.pickedIndex
        local dragging = state.draggingIndex
        if listDisabled and opts.disabledText then
            panel.info:SetText(opts.disabledText)
        elseif picked and items[picked] then
            panel.info:SetText("|cff4fc3f7Picked:|r " .. tostring(items[picked].label or items[picked].id)
                .. " — click a destination row to place it (right-click or click again to cancel).")
        else
            panel.info:SetText(baseInfo)
        end

        for i = 1, count do
            local row = panel.rows[i]
            if row then
                if listDisabled then
                    local bg = (i % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
                    row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] * 0.65)
                    row.hint:Hide()
                elseif dragging == i then
                    row:SetBackdropColor(0.18, 0.24, 0.34, 0.45)
                    row.hint:SetText("|cff4fc3f7Dragging...|r")
                    row.hint:Show()
                elseif picked == i then
                    row:SetBackdropColor(ns.Palette.rowActive[1], ns.Palette.rowActive[2], ns.Palette.rowActive[3], ns.Palette.rowActive[4])
                    row.hint:SetText("|cff4fc3f7Picked|r")
                    row.hint:Show()
                elseif state.hoverIndex == i then
                    row:SetBackdropColor(0.16, 0.22, 0.31, 0.85)
                    if picked then
                        row.hint:SetText("|cff4fc3f7Click to place here|r")
                    else
                        row.hint:SetText("Drag or click to pick")
                    end
                    row.hint:Show()
                else
                    local bg = (i % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
                    row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
                    row.hint:Hide()
                end
            end
        end
    end

    local function cursorToTargetIndex()
        local scale = (panel.GetEffectiveScale and panel:GetEffectiveScale()) or 1
        if scale <= 0 then scale = 1 end
        local cx, cy = 0, 0
        if GetCursorPosition then
            local rx, ry = GetCursorPosition()
            if type(rx) == "number" and type(ry) == "number" then
                cx, cy = rx / scale, ry / scale
            end
        end
        local top = (panel.GetTop and panel:GetTop()) or 0
        local listTopY = top - LIST_TOP
        local offset = listTopY - cy
        local idx = math.floor(offset / ROW_STEP) + 1
        if idx < 1 then idx = 1 end
        if idx > count then idx = count end
        return idx, cx, cy
    end

    local function finishDrag()
        local fromIdx = state.draggingIndex
        local toIdx = state.dropIndex
        state.draggingIndex = nil
        state.dropIndex = nil
        panel:SetScript("OnUpdate", nil)
        panel.ghost:Hide()
        panel.dropLine:Hide()

        if not listDisabled and fromIdx and toIdx and fromIdx ~= toIdx and items[fromIdx] and opts.onMove then
            opts.onMove(items[fromIdx].id, toIdx)
        else
            paintRows()
        end
    end

    panel.info:SetWidth(width - 144)
    panel.resetBtn:SetEnabled(isCustom and not listDisabled)
    panel.resetBtn:SetScript("OnClick", function()
        if listDisabled then return end
        state.pickedIndex = nil
        state.draggingIndex = nil
        state.dropIndex = nil
        panel:SetScript("OnUpdate", nil)
        panel.ghost:Hide()
        panel.dropLine:Hide()
        if opts.onReset then opts.onReset() end
    end)

    local y = -LIST_TOP
    for i, item in ipairs(items) do
        local row = panel.rows[i]
        if not row then
            row = CreateFrame("Button", nil, panel, "BackdropTemplate")
            row:SetBackdrop(ns.Backdrop.flat)
            row:EnableMouse(true)
            row:RegisterForDrag("LeftButton")
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

            row.grip = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.grip:SetPoint("LEFT", 8, 0)
            row.grip:SetText("::")

            row.cb = ns.CreateCheckbox(row, "")
            row.cb:SetSize(20, 20)
            row.cb:SetPoint("LEFT", row.grip, "RIGHT", 4, 0)
            row.cb:Hide()

            row.rank = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.rank:SetWidth(22)
            row.rank:SetJustifyH("RIGHT")

            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(16, 16)
            row.icon:Hide()

            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetJustifyH("LEFT")

            row.tag = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.tag:SetPoint("LEFT", row.label, "RIGHT", 8, 0)

            row.hint = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.hint:SetPoint("RIGHT", -10, 0)
            row.hint:SetJustifyH("RIGHT")
            row.hint:Hide()

            panel.rows[i] = row
        end

        row._index = i
        row._id = item.id
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, y)
        row:SetSize(width - 16, ROW_H)

        if hasToggle then
            row.cb:Show()
            row.cb:SetChecked(item.checked == true)
            row.cb:SetEnabled((not listDisabled) and (item.toggleDisabled ~= true))
            row.cb:SetScript("OnClick", function(selfCb)
                if listDisabled then
                    selfCb:SetChecked(item.checked == true)
                    return
                end
                state.pickedIndex = nil
                panel.dropLine:Hide()
                opts.onToggle(item.id, selfCb:GetChecked() == true)
            end)
            row.rank:ClearAllPoints()
            row.rank:SetPoint("LEFT", row.cb, "RIGHT", 2, 0)
        else
            row.cb:Hide()
            row.rank:ClearAllPoints()
            row.rank:SetPoint("LEFT", row.grip, "RIGHT", 6, 0)
        end

        row.rank:SetText(item.rankText ~= nil and tostring(item.rankText) or (tostring(i) .. "."))

        if item.icon ~= nil then
            row.icon:SetTexture(item.icon)
            if row.icon.SetTexCoord then
                local tc = item.texCoord
                if tc then
                    row.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
                else
                    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
            end
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", row.rank, "RIGHT", 6, 0)
            row.icon:Show()
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        else
            row.icon:Hide()
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row.rank, "RIGHT", 8, 0)
        end

        local dimmed = listDisabled or item.dim == true
        row.label:SetFontObject(dimmed and "GameFontDisableSmall" or "GameFontHighlightSmall")
        row.label:SetText(item.label or item.id)
        if item.tag and item.tag ~= "" then
            row.tag:SetText("(" .. item.tag .. ")")
            row.tag:Show()
        else
            row.tag:Hide()
        end

        row:SetScript("OnEnter", function(selfRow)
            if listDisabled then return end
            state.hoverIndex = selfRow._index
            if state.pickedIndex and state.pickedIndex ~= selfRow._index then
                positionDropLine(selfRow._index, state.pickedIndex)
            elseif not state.draggingIndex then
                panel.dropLine:Hide()
            end
            paintRows()
        end)
        row:SetScript("OnLeave", function(selfRow)
            if state.hoverIndex == selfRow._index then
                state.hoverIndex = nil
            end
            if not state.draggingIndex then
                panel.dropLine:Hide()
            end
            paintRows()
        end)

        row:SetScript("OnDragStart", function(selfRow)
            if listDisabled then return end
            state.pickedIndex = nil
            state.draggingIndex = selfRow._index
            state.dropIndex = selfRow._index
            panel.ghost:SetWidth(math.max(160, width - 40))
            panel.ghost.text:SetText("::  " .. tostring(item.label or item.id))
            local targetIdx, cx, cy = cursorToTargetIndex()
            state.dropIndex = targetIdx
            panel.ghost:ClearAllPoints()
            panel.ghost:SetPoint("LEFT", UIParent, "BOTTOMLEFT", cx + 10, cy)
            panel.ghost:Show()
            positionDropLine(targetIdx, state.draggingIndex)
            paintRows()

            panel:SetScript("OnUpdate", function()
                if not state.draggingIndex then return end
                local idx, ux, uy = cursorToTargetIndex()
                state.dropIndex = idx
                panel.ghost:ClearAllPoints()
                panel.ghost:SetPoint("LEFT", UIParent, "BOTTOMLEFT", ux + 10, uy)
                positionDropLine(idx, state.draggingIndex)
            end)
        end)

        row:SetScript("OnDragStop", function()
            if state.draggingIndex then
                finishDrag()
            end
        end)

        row:SetScript("OnClick", function(selfRow, button)
            if listDisabled or state.draggingIndex then return end
            if button == "RightButton" then
                if state.pickedIndex then
                    state.pickedIndex = nil
                    panel.dropLine:Hide()
                    paintRows()
                end
                return
            end
            if state.pickedIndex == nil then
                state.pickedIndex = selfRow._index
                panel.dropLine:Hide()
                paintRows()
            elseif state.pickedIndex == selfRow._index then
                state.pickedIndex = nil
                panel.dropLine:Hide()
                paintRows()
            else
                local fromIdx = state.pickedIndex
                local toIdx = selfRow._index
                state.pickedIndex = nil
                panel.dropLine:Hide()
                if items[fromIdx] and opts.onMove then
                    opts.onMove(items[fromIdx].id, toIdx)
                else
                    paintRows()
                end
            end
        end)

        row:Show()
        y = y - ROW_STEP
    end

    for i = count + 1, #panel.rows do
        panel.rows[i]:Hide()
    end

    paintRows()
    local totalH = LIST_TOP + (count * ROW_STEP) + 8
    panel:SetHeight(totalH)
    panel:Show()
    return panel, totalH
end
