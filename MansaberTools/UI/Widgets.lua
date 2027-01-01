local _, ns = ...

ns.Media = {
    crest = "Interface\\AddOns\\MansaberTools\\Media\\AllianceCrest",
    corner = "Interface\\AddOns\\MansaberTools\\Media\\AllianceCorner",
    topTrim = "Interface\\AddOns\\MansaberTools\\Media\\AllianceTopTrim",
}

-- Stormwind / Alliance royal navy & burnished gold theme
ns.Palette = {
    bg = { 0.043, 0.075, 0.145, 0.96 },
    header = { 0.030, 0.055, 0.118, 0.98 },
    panel = { 0.068, 0.110, 0.200, 0.90 },
    rail = { 0.034, 0.060, 0.122, 0.95 },
    popup = { 0.036, 0.062, 0.128, 0.99 },
    border = { 0.78, 0.62, 0.24, 0.96 },
    subtleBorder = { 0.48, 0.40, 0.20, 0.80 },
    steelBorder = { 0.26, 0.40, 0.62, 0.85 },
    divider = { 0.72, 0.56, 0.22, 0.72 },
    gold = { 0.96, 0.79, 0.30, 1 },
    accent = { 0.38, 0.70, 0.98, 1 },
    rowEven = { 0.090, 0.142, 0.242, 0.58 },
    rowOdd = { 0.062, 0.102, 0.184, 0.38 },
    rowHover = { 0.13, 0.22, 0.38, 0.86 },
    rowActive = { 0.11, 0.29, 0.54, 0.92 },
    buttonBg = { 0.09, 0.18, 0.34, 0.96 },
    buttonDown = { 0.06, 0.13, 0.25, 0.98 },
    buttonActive = { 0.15, 0.32, 0.58, 0.98 },
    buttonDisabled = { 0.07, 0.09, 0.14, 0.78 },
    buttonBorder = { 0.66, 0.52, 0.22, 0.90 },
    buttonBorderActive = { 0.95, 0.78, 0.28, 1.0 },
    buttonBorderDisabled = { 0.24, 0.28, 0.36, 0.65 },
}

ns.Hex = {
    brand = "|cffffd147",
    gold = "|cfff0c75e",
    accent = "|cff63b3ff",
    muted = "|cff8fa6c9",
    ok = "|cff66bb6a",
    warn = "|cffffca28",
    danger = "|cffff6b6b",
}

ns.Backdrop = {
    window = {
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 2,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    },
    panel = {
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    },
    flat = {
        bgFile = "Interface\\Buttons\\WHITE8x8",
    },
}

local function paintAllianceButton(btn)
    if not btn or not btn._mtBg then return end
    local enabled = not btn.IsEnabled or btn:IsEnabled()
    local active = btn._mtActive == true
    local down = btn._mtDown == true
    local P = ns.Palette
    local bg, br
    if not enabled then
        bg, br = P.buttonDisabled, P.buttonBorderDisabled
    elseif down then
        bg, br = P.buttonDown, P.buttonBorderActive
    elseif active then
        bg, br = P.buttonActive, P.buttonBorderActive
    else
        bg, br = P.buttonBg, P.buttonBorder
    end
    btn._mtBg:SetColorTexture(bg[1], bg[2], bg[3], bg[4])
    if btn._mtSheen then
        btn._mtSheen:SetShown(enabled and not down)
    end
    for _, edge in pairs(btn._mtEdges) do
        edge:SetColorTexture(br[1], br[2], br[3], br[4])
    end
    local fs = btn._mtLabel or (btn.GetFontString and btn:GetFontString())
    if fs and fs.SetTextColor then
        if not enabled then
            fs:SetTextColor(0.50, 0.54, 0.62)
        elseif active then
            fs:SetTextColor(1.0, 0.86, 0.34)
        else
            fs:SetTextColor(0.95, 0.91, 0.78)
        end
    end
end

function ns.SkinButton(btn)
    if not btn or btn._mtSkinned then return btn end
    btn._mtSkinned = true

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    btn._mtBg = bg

    local sheen = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    sheen:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    sheen:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    sheen:SetHeight(1)
    sheen:SetColorTexture(0.55, 0.78, 1.0, 0.16)
    btn._mtSheen = sheen

    local edges = {}
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        edges[side] = btn:CreateTexture(nil, "BORDER")
    end
    edges.top:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    edges.top:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    edges.top:SetHeight(1)
    edges.bottom:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    edges.bottom:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    edges.bottom:SetHeight(1)
    edges.left:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -1)
    edges.left:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 1)
    edges.left:SetWidth(1)
    edges.right:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, -1)
    edges.right:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 1)
    edges.right:SetWidth(1)
    btn._mtEdges = edges

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(0.38, 0.68, 1.0, 0.24)
    if btn.SetHighlightTexture then
        btn:SetHighlightTexture(hl, "ADD")
    end

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    fs:SetJustifyH("CENTER")
    fs:SetWordWrap(false)
    if btn.SetFontString then
        btn:SetFontString(fs)
    end
    btn._mtLabel = fs

    btn:HookScript("OnMouseDown", function(self)
        if not self.IsEnabled or self:IsEnabled() then
            self._mtDown = true
            paintAllianceButton(self)
        end
    end)
    btn:HookScript("OnMouseUp", function(self)
        self._mtDown = false
        paintAllianceButton(self)
    end)
    btn:HookScript("OnEnable", function(self)
        self._mtDown = false
        paintAllianceButton(self)
    end)
    btn:HookScript("OnDisable", function(self)
        self._mtDown = false
        paintAllianceButton(self)
    end)

    paintAllianceButton(btn)
    return btn
end

function ns.SetButtonActive(btn, active)
    if not btn then return end
    btn._mtActive = active == true
    if btn._mtSkinned then
        paintAllianceButton(btn)
    elseif btn.LockHighlight and btn.UnlockHighlight then
        if active then btn:LockHighlight() else btn:UnlockHighlight() end
    end
end

function ns.CreateSmallButton(parent, width, height, label)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)
    ns.SkinButton(btn)
    btn:SetText(label or "")
    return btn
end

function ns.CreateDivider(parent, alpha)
    local line = parent:CreateTexture(nil, "ARTWORK")
    local d = ns.Palette.divider
    line:SetColorTexture(d[1], d[2], d[3], alpha or d[4])
    line:SetHeight(1)
    return line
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

function ns.DecorateWindow(f, opts)
    if not f or f._mtDecorated then return f end
    opts = opts or {}
    if opts.chrome == "none" then return f end
    f._mtDecorated = true

    local compact = opts.chrome == "compact"
    local cornerSize = opts.cornerSize or (compact and 36 or 52)
    local cornerOut = compact and 4 or 5

    -- Subtle inner gold hairline frame inset 3px inside the outer gold border
    local inset = CreateFrame("Frame", nil, f, "BackdropTemplate")
    inset:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
    inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    inset:SetBackdrop(ns.Backdrop.panel)
    inset:SetBackdropColor(0, 0, 0, 0)
    inset:SetBackdropBorderColor(0.56, 0.45, 0.18, 0.35)
    if inset.EnableMouse then inset:EnableMouse(false) end

    -- Four eagle-wing gold filigree corner clasps on frame's OVERLAY layer
    -- (renders above the window border while staying behind child controls/close buttons)
    local corners = {}
    local specs = {
        { key = "tl", point = "TOPLEFT", x = -cornerOut, y = cornerOut, tc = { 0, 1, 0, 1 } },
        { key = "tr", point = "TOPRIGHT", x = cornerOut, y = cornerOut, tc = { 1, 0, 0, 1 } },
        { key = "bl", point = "BOTTOMLEFT", x = -cornerOut, y = -cornerOut, tc = { 0, 1, 1, 0 } },
        { key = "br", point = "BOTTOMRIGHT", x = cornerOut, y = -cornerOut, tc = { 1, 0, 1, 0 } },
    }
    for _, sp in ipairs(specs) do
        local tex = f:CreateTexture(nil, "OVERLAY", nil, 6)
        tex:SetTexture(ns.Media.corner)
        tex:SetTexCoord(sp.tc[1], sp.tc[2], sp.tc[3], sp.tc[4])
        tex:SetSize(cornerSize, cornerSize)
        tex:SetPoint(sp.point, f, sp.point, sp.x, sp.y)
        corners[sp.key] = tex
    end

    -- Top-center eagle-wing gold trim + Alliance lion crest crowning the top border
    local topBadge = CreateFrame("Frame", nil, f)
    topBadge:SetPoint("CENTER", f, "TOP", 0, 0)
    topBadge:SetSize(compact and 160 or 260, compact and 24 or 44)
    if topBadge.EnableMouse then topBadge:EnableMouse(false) end
    if f.GetFrameLevel and topBadge.SetFrameLevel then
        topBadge:SetFrameLevel((f:GetFrameLevel() or 1) + 4)
    end

    local trimW = compact and 148 or 248
    local trimH = compact and 18 or 30
    local topTrim = topBadge:CreateTexture(nil, "OVERLAY", nil, 6)
    topTrim:SetTexture(ns.Media.topTrim)
    topTrim:SetSize(trimW, trimH)
    topTrim:SetPoint("CENTER", f, "TOP", 0, compact and 3 or 5)

    local crest
    if not compact and opts.crest ~= false then
        crest = topBadge:CreateTexture(nil, "OVERLAY", nil, 7)
        crest:SetTexture(ns.Media.crest)
        crest:SetSize(38, 38)
        crest:SetPoint("CENTER", f, "TOP", 0, 13)
    end

    -- Matching subtle eagle-wing clasp centered on the bottom border
    local botTrim = f:CreateTexture(nil, "OVERLAY", nil, 6)
    botTrim:SetTexture(ns.Media.topTrim)
    botTrim:SetTexCoord(0, 1, 1, 0)
    botTrim:SetSize(compact and 116 or 176, compact and 14 or 22)
    botTrim:SetPoint("CENTER", f, "BOTTOM", 0, compact and -1 or -2)

    f._chrome = {
        inset = inset,
        corners = corners,
        topBadge = topBadge,
        topTrim = topTrim,
        crest = crest,
        bottomTrim = botTrim,
    }
    return f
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
    ns.DecorateWindow(f, opts)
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
        panel:SetBackdrop(ns.Backdrop.panel)
        panel:SetBackdropColor(ns.Palette.rail[1], ns.Palette.rail[2], ns.Palette.rail[3], 0.90)
        panel:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.65)

        panel.info = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        panel.info:SetPoint("TOPLEFT", 10, -8)
        panel.info:SetJustifyH("LEFT")
        panel.info:SetWordWrap(true)

        panel.resetBtn = ns.CreateSmallButton(panel, 118, 22, "Reset Default")
        panel.resetBtn:SetPoint("TOPRIGHT", -10, -8)

        -- Bright Stormwind gold insertion indicator line shown during drag or click-to-place hover
        local dropLine = panel:CreateTexture(nil, "OVERLAY")
        dropLine:SetHeight(2)
        dropLine:SetColorTexture(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 1)
        dropLine:Hide()
        panel.dropLine = dropLine

        -- Floating ghost row following the mouse while dragging
        local ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        ghost:SetFrameStrata("TOOLTIP")
        ghost:SetBackdrop(ns.Backdrop.panel)
        ghost:SetBackdropColor(ns.Palette.rowActive[1], ns.Palette.rowActive[2], ns.Palette.rowActive[3], 0.96)
        ghost:SetBackdropBorderColor(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 1)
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
    local baseInfo = opts.infoText or "Drag rows to reorder, or click one to pick up and click another to place."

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
            panel.info:SetText(ns.Hex.brand .. "Picked:|r " .. tostring(items[picked].label or items[picked].id)
                .. " — click a row to place (right-click to cancel).")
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
                    row:SetBackdropColor(0.14, 0.22, 0.36, 0.45)
                    row.hint:SetText(ns.Hex.brand .. "Dragging...|r")
                    row.hint:Show()
                elseif picked == i then
                    row:SetBackdropColor(ns.Palette.rowActive[1], ns.Palette.rowActive[2], ns.Palette.rowActive[3], ns.Palette.rowActive[4])
                    row.hint:SetText(ns.Hex.brand .. "Picked|r")
                    row.hint:Show()
                elseif state.hoverIndex == i then
                    row:SetBackdropColor(ns.Palette.rowHover[1], ns.Palette.rowHover[2], ns.Palette.rowHover[3], ns.Palette.rowHover[4])
                    if picked then
                        row.hint:SetText(ns.Hex.accent .. "Click to place|r")
                    else
                        row.hint:SetText("Drag or click")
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

-- === Shared Scrollable Copy / Export Dialog ===

local copyDialog

local function selectAllCopyText(f)
    if not f or not f.editBox then return end
    if f.editBox.SetFocus then f.editBox:SetFocus() end
    if f.editBox.HighlightText then f.editBox:HighlightText() end
end

local function ensureCopyDialog()
    if copyDialog then return copyDialog end

    local W, H = 640, 410
    local f = ns.CreateWindow("MansaberToolsCopyDialog", W, H, {
        strata = "FULLSCREEN_DIALOG",
        chrome = "compact",
    })
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    if UISpecialFrames then
        table.insert(UISpecialFrames, "MansaberToolsCopyDialog")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, -12)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    f.title = title

    local closeX = ns.CreateSmallButton(f, 22, 22, "X")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)
    closeX:SetScript("OnClick", function()
        if f.editBox and f.editBox.ClearFocus then f.editBox:ClearFocus() end
        f:Hide()
    end)

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subtitle:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -34)
    subtitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -34)
    subtitle:SetJustifyH("LEFT")
    subtitle:SetWordWrap(false)
    f.subtitle = subtitle

    local boxPanel = ns.CreatePanelBox(f, ns.Palette.rail, ns.Palette.subtleBorder)
    boxPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -54)
    boxPanel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 44)

    local scroll = CreateFrame("ScrollFrame", "MansaberToolsCopyDialogScroll", boxPanel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", boxPanel, "TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", boxPanel, "BOTTOMRIGHT", -28, 8)
    f.scroll = scroll

    local eb = CreateFrame("EditBox", "MansaberToolsCopyDialogEditBox", scroll)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject("GameFontHighlightSmall")
    eb:SetWidth(W - 64)
    eb:SetHeight(H - 120)
    if eb.SetMaxLetters then eb:SetMaxLetters(0) end
    eb:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        f:Hide()
    end)
    eb:SetScript("OnTextChanged", function(self, isUserInput)
        if isUserInput and f._rawText ~= nil then
            self:SetText(f._rawText)
            if self.HighlightText then self:HighlightText() end
        end
    end)
    if scroll.SetScrollChild then
        scroll:SetScrollChild(eb)
    end
    f.editBox = eb

    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusText:SetPoint("LEFT", f, "BOTTOMLEFT", 14, 22)
    statusText:SetPoint("RIGHT", f, "BOTTOMRIGHT", -246, 22)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(false)
    f.statusText = statusText

    local copyBtn = ns.CreateSmallButton(f, 146, 24, "Select All (Ctrl+C)")
    copyBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -94, 10)
    copyBtn:SetScript("OnClick", function()
        -- Never call Blizzard's protected CopyToClipboard() from addon code
        -- (it triggers ADDON_ACTION_BLOCKED). Focus + highlight for instant Ctrl+C instead.
        selectAllCopyText(f)
        f.statusText:SetText(ns.Hex.brand .. "All text selected — press Ctrl+C (Cmd+C on Mac) to copy.|r")
    end)
    f.copyBtn = copyBtn

    local closeBtn = ns.CreateSmallButton(f, 76, 24, "Close")
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
    closeBtn:SetScript("OnClick", function()
        if eb.ClearFocus then eb:ClearFocus() end
        f:Hide()
    end)
    f.closeBtn = closeBtn

    f:HookScript("OnHide", function()
        if eb.ClearFocus then eb:ClearFocus() end
    end)

    if ns.Controller and ns.Controller.TrackWindow then
        ns.Controller:TrackWindow(f)
    end

    copyDialog = f
    ns.CopyDialog = f
    return f
end

function ns.ShowCopyDialog(title, linesOrText, subtitle)
    local f = ensureCopyDialog()
    local raw
    if type(linesOrText) == "table" then
        local clean = {}
        for i = 1, #linesOrText do
            clean[i] = ns.StripFormatting and ns.StripFormatting(linesOrText[i]) or tostring(linesOrText[i])
        end
        raw = table.concat(clean, "\n")
    else
        raw = ns.StripFormatting and ns.StripFormatting(linesOrText or "") or tostring(linesOrText or "")
    end

    f._rawText = raw
    f.title:SetText(title or "Mansaber Tools — Copy Report")
    f.subtitle:SetText(subtitle or "Press Ctrl+C (Cmd+C on Mac) to copy the selected text, then paste it into chat/Discord. Esc closes.")
    f.statusText:SetText(ns.Hex.muted .. "All text selected — press Ctrl+C to copy.|r")
    f.editBox:SetText(raw)
    if f.scroll and f.scroll.SetVerticalScroll then
        f.scroll:SetVerticalScroll(0)
    end
    f:Show()
    -- Defer EditBox focus & highlight to the next frame so we never steal focus from
    -- ChatFrame1EditBox while a slash command is still running (which would prevent WoW
    -- from clearing the typed slash command from the chat input box).
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if f:IsShown() then
                selectAllCopyText(f)
            end
        end)
    else
        selectAllCopyText(f)
    end
    return f
end

function ns.HideCopyDialog()
    if copyDialog then
        copyDialog:Hide()
    end
end
