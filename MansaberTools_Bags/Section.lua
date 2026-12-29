local ns = MansaberTools

local Section = {
    _pool = {},
}
ns.Bags.Section = Section

local HEADER_H = 22
local GAP = 4

local function create(parent)
    local s = CreateFrame("Frame", nil, parent)

    local header = CreateFrame("Button", nil, s)
    header:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, 0)
    header:SetHeight(HEADER_H - 2)
    header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    s.header = header

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", header, "LEFT", 2, 0)
    s.title = title

    local count = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    count:SetPoint("LEFT", title, "RIGHT", 6, 0)
    s.count = count

    local hint = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("RIGHT", header, "RIGHT", -2, 0)
    s.hint = hint

    local rule = s:CreateTexture(nil, "ARTWORK")
    rule:SetTexture("Interface\\Buttons\\WHITE8x8")
    rule:SetVertexColor(0.28, 0.36, 0.48, 0.70)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -(HEADER_H - 2))
    rule:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, -(HEADER_H - 2))
    s.rule = rule

    header:SetScript("OnClick", function(_, mouseButton)
        if s._onClick then s._onClick(mouseButton) end
    end)

    s.buttons = {}
    return s
end

function Section:Acquire(parent, name, countText, hintText, onClick)
    local s = table.remove(self._pool)
    if not s then
        s = create(parent)
    else
        s:SetParent(parent)
    end
    if parent.GetFrameLevel then
        s:SetFrameLevel((parent:GetFrameLevel() or 1) + 1)
    end
    s.name = name
    s.title:SetText("|cff7fd4f7" .. tostring(name) .. "|r")
    s.count:SetText(countText or "")
    s.hint:SetText(hintText or "")
    s._onClick = onClick
    s.header:EnableMouse(onClick ~= nil)
    wipe(s.buttons)
    s:Show()
    return s
end

function Section:Release(s)
    if not s then return end
    s._onClick = nil
    wipe(s.buttons)
    s:ClearAllPoints()
    s:Hide()
    table.insert(self._pool, s)
end

-- Positions pooled buttons visually inside this section without changing their bagID parent.
function Section:Layout(s, buttons, columns, slotSize, gap, secTopY)
    gap = gap or GAP
    columns = math.max(1, columns or 10)
    slotSize = slotSize or 38
    secTopY = secTopY or 0
    local step = slotSize + gap
    local width = columns * slotSize + math.max(0, columns - 1) * gap

    s.buttons = buttons
    for i, btn in ipairs(buttons) do
        local col = (i - 1) % columns
        local row = math.floor((i - 1) / columns)
        local relTop = HEADER_H + 2 + row * step
        btn._gridCol = col + 1
        btn._gridSecRow = row + 1
        btn._yTop = secTopY + relTop
        btn._yBottom = btn._yTop + slotSize
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", s, "TOPLEFT", col * step, -relTop)
    end

    local rows = math.max(1, math.ceil(#buttons / columns))
    local height = HEADER_H + 2 + rows * slotSize + math.max(0, rows - 1) * gap
    s:SetSize(width, height)
    return height
end
