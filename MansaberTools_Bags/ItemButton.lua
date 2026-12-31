local ns = MansaberTools

local IB = {
    _parents = {}, -- host -> { [bagID] = parentFrame }
    _pools = {},   -- host -> { [bagID] = { btn, ... } }
    _seq = 0,
}
ns.Bags.ItemButton = IB

local FALLBACK_QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 }, -- Poor
    [1] = { 1.00, 1.00, 1.00 }, -- Common
    [2] = { 0.12, 1.00, 0.00 }, -- Uncommon
    [3] = { 0.00, 0.44, 0.87 }, -- Rare
    [4] = { 0.64, 0.21, 0.93 }, -- Epic
    [5] = { 1.00, 0.50, 0.00 }, -- Legendary
}

local function qualityColor(q)
    if C_Item and C_Item.GetItemQualityColor then
        local ok, r, g, b = pcall(C_Item.GetItemQualityColor, q)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return r, g, b
        end
    end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.r then
        return c.r, c.g, c.b
    end
    local fb = FALLBACK_QUALITY_COLORS[q] or FALLBACK_QUALITY_COLORS[1]
    return fb[1], fb[2], fb[3]
end

function IB.FormatCount(n)
    if not n or n <= 1 then return "" end
    if n >= 10000 then
        return string.format("%dk", math.floor(n / 1000))
    end
    return tostring(n)
end

function IB:BagParent(host, bagID)
    local byBag = self._parents[host]
    if not byBag then
        byBag = {}
        self._parents[host] = byBag
    end
    local p = byBag[bagID]
    if p then return p end

    local rawName = host.GetName and host:GetName()
    local baseName = (type(rawName) == "string" and rawName ~= "") and rawName or "MansaberToolsBags"
    local safeID = bagID < 0 and ("M" .. tostring(-bagID)) or tostring(bagID)
    p = CreateFrame("Frame", baseName .. "BagParent_" .. safeID, host)
    p:SetID(bagID)
    p:SetAllPoints(host)
    if host.GetFrameLevel then
        p:SetFrameLevel((host:GetFrameLevel() or 1) + 2)
    end
    byBag[bagID] = p
    return p
end

local function templateChild(btn, suffix)
    local name = btn.GetName and btn:GetName()
    return name and _G[name .. suffix] or nil
end

local function silenceBlizzardDecor(b)
    local normal = b.GetNormalTexture and b:GetNormalTexture()
    if normal then
        normal:SetTexture(nil)
        normal:SetAlpha(0)
        normal:Hide()
    end
    for _, key in ipairs({ "NewItemTexture", "BattlepayItemTexture", "ItemContextOverlay", "Flash", "NormalTexture", "IconBorder", "IconOverlay", "Border", "Count" }) do
        local tex = templateChild(b, key) or rawget(b, key)
        if type(tex) == "table" then
            if tex.SetAlpha then tex:SetAlpha(0) end
            if tex.Hide then tex:Hide() end
        end
    end
    for _, key in ipairs({ "newitemglowAnim", "flashAnim", "NewItemAnim" }) do
        local anim = rawget(b, key)
        if type(anim) == "table" and anim.Stop then pcall(anim.Stop, anim) end
    end
end

local function styleButton(b)
    if b._mtStyled then return end
    b._mtStyled = true
    silenceBlizzardDecor(b)

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(0.06, 0.10, 0.19, 0.92)
    b._bg = bg

    local icon = rawget(b, "icon") or rawget(b, "Icon") or templateChild(b, "IconTexture") or templateChild(b, "Icon")
    if type(icon) ~= "table" then
        icon = b:CreateTexture(nil, "ARTWORK")
        b._ownIcon = true
    end
    icon:SetAllPoints(b)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b._icon = icon

    -- 4-edge crisp quality border
    local borders = {}
    local bw = 2
    for _, edge in ipairs({ "top", "bottom", "left", "right" }) do
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        t:Hide()
        borders[edge] = t
    end
    borders.top:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    borders.top:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    borders.top:SetHeight(bw)
    borders.bottom:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    borders.bottom:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    borders.bottom:SetHeight(bw)
    borders.left:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -bw)
    borders.left:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, bw)
    borders.left:SetWidth(bw)
    borders.right:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, -bw)
    borders.right:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, bw)
    borders.right:SetWidth(bw)
    b._borders = borders

    local dim = b:CreateTexture(nil, "OVERLAY")
    dim:SetAllPoints(b)
    dim:SetTexture("Interface\\Buttons\\WHITE8x8")
    dim:SetVertexColor(0.02, 0.03, 0.05, 0.72)
    dim:Hide()
    b._dim = dim

    local hl = b:CreateTexture(nil, "OVERLAY")
    hl:SetAllPoints(b)
    hl:SetTexture("Interface\\Buttons\\WHITE8x8")
    hl:SetVertexColor(0.38, 0.70, 0.98, 0.28)
    hl:Hide()
    b._bagHighlight = hl

    local textLayer = CreateFrame("Frame", nil, b)
    textLayer:SetAllPoints(b)
    if b.GetFrameLevel then
        textLayer:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    end

    -- High-contrast gold focus ring for controller selection (distinct from quality borders)
    local focusEdges = {}
    local fw = 2
    for _, edge in ipairs({ "top", "bottom", "left", "right" }) do
        local t = textLayer:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        t:SetVertexColor(1.0, 0.84, 0.22, 1.0)
        t:Hide()
        focusEdges[edge] = t
    end
    focusEdges.top:SetPoint("TOPLEFT", textLayer, "TOPLEFT", -1, 1)
    focusEdges.top:SetPoint("TOPRIGHT", textLayer, "TOPRIGHT", 1, 1)
    focusEdges.top:SetHeight(fw)
    focusEdges.bottom:SetPoint("BOTTOMLEFT", textLayer, "BOTTOMLEFT", -1, -1)
    focusEdges.bottom:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", 1, -1)
    focusEdges.bottom:SetHeight(fw)
    focusEdges.left:SetPoint("TOPLEFT", textLayer, "TOPLEFT", -1, 1)
    focusEdges.left:SetPoint("BOTTOMLEFT", textLayer, "BOTTOMLEFT", -1, -1)
    focusEdges.left:SetWidth(fw)
    focusEdges.right:SetPoint("TOPRIGHT", textLayer, "TOPRIGHT", 1, 1)
    focusEdges.right:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", 1, -1)
    focusEdges.right:SetWidth(fw)
    b._focusEdges = focusEdges
    b._focused = false

    local count = textLayer:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    count:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", -2, 2)
    count:SetJustifyH("RIGHT")
    b._count = count
end

local function createButton(parent, bagID)
    IB._seq = IB._seq + 1
    local name = "MansaberToolsBagItem_" .. tostring(IB._seq)
    local ok, btn = pcall(CreateFrame, "ItemButton", name, parent, "ContainerFrameItemButtonTemplate")
    if not ok or not btn then
        ok, btn = pcall(CreateFrame, "Button", name, parent, "ContainerFrameItemButtonTemplate")
    end
    if not ok or not btn then
        btn = CreateFrame("Button", name, parent)
    end
    btn._bagID = bagID
    btn._bagParent = parent
    styleButton(btn)
    return btn
end

function IB:Acquire(host, bagID)
    local byBag = self._pools[host]
    if not byBag then
        byBag = {}
        self._pools[host] = byBag
    end
    local pool = byBag[bagID]
    if not pool then
        pool = {}
        byBag[bagID] = pool
    end
    local btn = table.remove(pool)
    if not btn then
        local parent = self:BagParent(host, bagID)
        btn = createButton(parent, bagID)
    end
    btn:Show()
    return btn
end

function IB:Release(host, btn)
    if not btn then return end
    btn._entry = nil
    btn._gridCol = nil
    btn._gridSecRow = nil
    btn._gridGlobalRow = nil
    btn._yTop = nil
    btn._yBottom = nil
    self:SetFocused(btn, false)
    btn:ClearAllPoints()
    btn:Hide()
    local byBag = self._pools[host]
    if not byBag then
        byBag = {}
        self._pools[host] = byBag
    end
    local bagID = btn._bagID or 0
    byBag[bagID] = byBag[bagID] or {}
    table.insert(byBag[bagID], btn)
end

function IB:SetFocused(btn, focused)
    if not btn or not btn._focusEdges then return end
    local on = focused == true
    btn._focused = on
    for _, edge in pairs(btn._focusEdges) do
        if on then edge:Show() else edge:Hide() end
    end
end

local function setBorders(btn, show, r, g, b)
    for _, edge in pairs(btn._borders) do
        if show then
            edge:SetVertexColor(r, g, b, 0.95)
            edge:Show()
        else
            edge:Hide()
        end
    end
    btn._borderShown = show == true
end

function IB:UpdateLock(btn, locked)
    if not btn or not btn._icon then return end
    if btn._icon.SetDesaturated then
        btn._icon:SetDesaturated(locked == true)
    end
    btn._locked = locked == true
end

function IB:UpdateCooldown(btn)
    if not btn or not btn._entry or btn._entry.empty then return end
    local cd = rawget(btn, "Cooldown") or templateChild(btn, "Cooldown")
    local getCD = C_Container and C_Container.GetContainerItemCooldown
    if type(cd) ~= "table" or not getCD or not CooldownFrame_Set then return end
    local ok, start, duration, enable = pcall(getCD, btn._entry.bag, btn._entry.slot)
    if ok and not ns.IsSecret(start) and not ns.IsSecret(duration) then
        CooldownFrame_Set(cd, start or 0, duration or 0, enable)
    end
end

function IB:Update(btn, entry, cfg, opts)
    opts = opts or {}
    btn._entry = entry
    btn:SetSize(cfg.slotSize or 38, cfg.slotSize or 38)
    btn:SetID(entry.slot or 0)
    silenceBlizzardDecor(btn)

    if entry.empty then
        btn._icon:SetTexture(nil)
        btn._icon:Hide()
        btn._count:SetText(entry.freeCount and entry.freeCount > 1 and tostring(entry.freeCount) or "")
        setBorders(btn, false)
        btn._bg:SetVertexColor(0.045, 0.075, 0.145, 0.78)
        btn._dim:SetShown(opts.dim == true)
        btn._bagHighlight:SetShown(opts.highlight == true)
        self:UpdateLock(btn, false)
        return
    end

    btn._bg:SetVertexColor(0.07, 0.11, 0.20, 0.95)
    if entry.icon then
        if SetItemButtonTexture and not btn._ownIcon then
            pcall(SetItemButtonTexture, btn, entry.icon)
        end
        btn._icon:SetTexture(entry.icon)
        btn._icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        btn._icon:Show()
    else
        btn._icon:SetTexture(nil)
        btn._icon:Hide()
    end

    local total = entry.totalCount or entry.count or 1
    btn._count:SetText(IB.FormatCount(total))

    local q = entry.quality or 1
    local showBorder = (cfg.qualityBorders ~= false) and q >= (cfg.minQuality or 1)
    if showBorder then
        local r, g, b = qualityColor(q)
        setBorders(btn, true, r, g, b)
    else
        setBorders(btn, false)
    end

    btn._dim:SetShown(opts.dim == true)
    btn._bagHighlight:SetShown(opts.highlight == true)
    self:UpdateLock(btn, entry.isLocked)
    self:UpdateCooldown(btn)
end
