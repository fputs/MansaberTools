local ns = MansaberTools

ns.VuhDeux = ns.VuhDeux or {}
local UnitFrame = {}
ns.VuhDeux.UnitFrame = UnitFrame

local Auras = ns.VuhDeux.Auras

local BAR_TEX = "Interface\\Buttons\\WHITE8x8"
local BORDER_BACKDROP = {
    bgFile = BAR_TEX,
    edgeFile = BAR_TEX,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

-- Incoming heal bar colors: rich green when heal fits, lighter green when overhealing.
UnitFrame.HEAL_COLOR_NORMAL = { 0.12, 0.64, 0.26, 0.90 }
UnitFrame.HEAL_COLOR_OVERHEAL = { 0.56, 0.96, 0.66, 0.98 }
local OVERHEAL_EDGE_WIDTH = 4

local healPredictionCalc = nil

local function getHealPredictionCalculator()
    if healPredictionCalc == false then
        return nil
    end
    if healPredictionCalc ~= nil then
        return healPredictionCalc
    end
    if not (CreateUnitHealPredictionCalculator and UnitGetDetailedHealPrediction) then
        healPredictionCalc = false
        return nil
    end
    local ok, calc = pcall(CreateUnitHealPredictionCalculator)
    if not ok or not calc then
        healPredictionCalc = false
        return nil
    end
    if calc.SetIncomingHealOverflowPercent then
        pcall(calc.SetIncomingHealOverflowPercent, calc, 1.0)
    end
    if calc.SetIncomingHealClampMode and Enum and Enum.UnitIncomingHealClampMode then
        local clampMode = Enum.UnitIncomingHealClampMode.MissingHealth
        if clampMode ~= nil then
            pcall(calc.SetIncomingHealClampMode, calc, clampMode)
        end
    end
    healPredictionCalc = calc
    return calc
end

function UnitFrame:ResetHealPredictionCalculator()
    healPredictionCalc = nil
end

local function hideHealPrediction(btn)
    if btn.healPred then
        btn.healPred:SetValue(0)
        btn.healPred:Hide()
    end
    if btn.healPredOverheal then
        btn.healPredOverheal:SetValue(0)
        btn.healPredOverheal:SetAlpha(0)
        btn.healPredOverheal:Hide()
    end
    if btn.healPredOverhealEdge then
        btn.healPredOverhealEdge:SetValue(0)
        btn.healPredOverhealEdge:SetAlpha(0)
        btn.healPredOverhealEdge:Hide()
    end
    btn._isOverhealing = false
end

local function syncHealBarWidth(btn, barW)
    if type(barW) ~= "number" or barW <= 0 then return end
    if btn.healPred then btn.healPred:SetWidth(barW) end
    if btn.healPredOverheal then btn.healPredOverheal:SetWidth(barW) end
end

local RAID_MARK_COORDS = {
    [1] = { 0.00, 0.25, 0.00, 0.25 }, -- Star
    [2] = { 0.25, 0.50, 0.00, 0.25 }, -- Circle
    [3] = { 0.50, 0.75, 0.00, 0.25 }, -- Diamond
    [4] = { 0.75, 1.00, 0.00, 0.25 }, -- Triangle
    [5] = { 0.00, 0.25, 0.25, 0.50 }, -- Moon
    [6] = { 0.25, 0.50, 0.25, 0.50 }, -- Square
    [7] = { 0.50, 0.75, 0.25, 0.50 }, -- Cross
    [8] = { 0.75, 1.00, 0.25, 0.50 }, -- Skull
}

local ROLE_ATLASES = {
    TANK = { "roleicon-tiny-tank", "groupfinder-icon-role-micro-tank" },
    HEALER = { "roleicon-tiny-healer", "groupfinder-icon-role-micro-healer" },
}

local ROLE_PORTRAIT_TEX = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_SMALL_COORDS = {
    TANK = { 0, 19 / 64, 22 / 64, 41 / 64 },
    HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
}

local function findRoleAtlas(role)
    local candidates = ROLE_ATLASES[role]
    if not candidates or not (C_Texture and C_Texture.GetAtlasInfo) then
        return nil
    end
    for i = 1, #candidates do
        local ok, info = pcall(C_Texture.GetAtlasInfo, candidates[i])
        if ok and info then
            return candidates[i]
        end
    end
    return nil
end

local POWER_MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0

local HEALER_CLASSES = {
    DRUID = true,
    PRIEST = true,
    PALADIN = true,
    SHAMAN = true,
}

local MANA_CLASSES = {
    DRUID = true,
    PRIEST = true,
    MAGE = true,
    WARLOCK = true,
    PALADIN = true,
    SHAMAN = true,
}

local POWER_FALLBACK = {
    [0] = { 0.14, 0.44, 0.92 }, -- Mana
    [1] = { 0.85, 0.18, 0.18 }, -- Rage
    [2] = { 0.92, 0.52, 0.18 }, -- Focus
    [3] = { 0.96, 0.86, 0.22 }, -- Energy
    [6] = { 0.18, 0.76, 0.92 }, -- Runic Power
}

local function unitHasMana(unit, pType)
    if pType == POWER_MANA then
        return true
    end
    local classFile = nil
    if UnitClass then
        local _, cls = UnitClass(unit)
        classFile = ns.SafeString(cls)
    end
    if classFile and MANA_CLASSES[classFile] then
        return true
    end
    if pType == nil and UnitPowerMax then
        local maxMana = ns.Read(UnitPowerMax, unit, POWER_MANA)
        if type(maxMana) == "number" and maxMana > 0 then
            return true
        end
    end
    return false
end

local function cfg()
    return ns.db and ns.db.vuhdeux
end

local function createAuraSlot(parent, size)
    local slot = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    slot._iconSize = size
    slot:SetSize(size, size)
    slot:SetBackdrop(BORDER_BACKDROP)
    slot:SetBackdropColor(0.03, 0.04, 0.06, 0.95)
    slot:SetBackdropBorderColor(0.20, 0.24, 0.32, 1)

    local tex = slot:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", -1, 1)
    if tex.SetTexCoord then
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    slot.icon = tex

    local cd = CreateFrame("Cooldown", nil, slot, "CooldownFrameTemplate")
    cd:SetAllPoints(tex)
    if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetReverse then cd:SetReverse(true) end
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
    cd:Hide()
    slot.cooldown = cd

    local textLayer = CreateFrame("Frame", nil, slot)
    textLayer:SetAllPoints(slot)
    textLayer:SetFrameLevel((slot:GetFrameLevel() or 1) + 4)

    local count = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", -1, 1)
    count:SetJustifyH("RIGHT")
    count:Hide()
    slot.count = count

    slot:Hide()
    return slot
end

local function classColor(classFile)
    if classFile and C_ClassColor and C_ClassColor.GetClassColor then
        local ok, col = pcall(C_ClassColor.GetClassColor, classFile)
        if ok and col and col.GetRGB then
            local r, g, b = col:GetRGB()
            if type(r) == "number" then return r, g, b end
        end
    end
    local rc = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if rc then
        return rc.r, rc.g, rc.b
    end
    return 0.30, 0.68, 0.42
end

local function healthGradient(pct)
    if pct <= 0 then return 0.85, 0.16, 0.16 end
    if pct >= 1 then return 0.18, 0.78, 0.30 end
    if pct < 0.5 then
        local t = pct * 2
        return 0.88, 0.16 + 0.68 * t, 0.16
    end
    local t = (pct - 0.5) * 2
    return 0.88 - 0.70 * t, 0.84 - 0.06 * t, 0.16 + 0.14 * t
end

local function shouldShowTooltip(c)
    if ns.ShowTooltips and not ns.ShowTooltips() then
        return false
    end
    local mode = (c and c.tooltipMode) or "ooc"
    if mode == "never" then return false end
    if mode == "ooc" and InCombatLockdown and InCombatLockdown() then
        return false
    end
    return true
end

function UnitFrame:InitButton(btn, isPreview)
    if btn._hfInitialized then return btn end
    btn._hfInitialized = true
    btn._isPreview = isPreview == true

    local baseLevel = (btn.GetFrameLevel and btn:GetFrameLevel()) or 1

    -- Outer frame border & dark missing-health background
    local bg = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    bg:SetAllPoints(btn)
    bg:SetFrameLevel(baseLevel)
    bg:SetBackdrop(BORDER_BACKDROP)
    bg:SetBackdropColor(0.06, 0.07, 0.10, 0.94)
    bg:SetBackdropBorderColor(0.18, 0.22, 0.28, 1)
    btn.bg = bg

    -- Health bar (clips incoming heal prediction bars cleanly inside the frame bounds)
    local healthBar = CreateFrame("StatusBar", nil, btn)
    healthBar:SetFrameLevel(baseLevel + 1)
    healthBar:SetStatusBarTexture(BAR_TEX)
    healthBar:SetMinMaxValues(0, 1)
    healthBar:SetValue(1)
    healthBar:SetStatusBarColor(0.24, 0.68, 0.36, 1)
    if healthBar.SetClipsChildren then
        healthBar:SetClipsChildren(true)
    end
    btn.healthBar = healthBar

    local healthTex = healthBar.GetStatusBarTexture and healthBar:GetStatusBarTexture() or nil

    -- Subtle dispel highlight tint over health bar
    local dispelTint = healthBar:CreateTexture(nil, "OVERLAY")
    dispelTint:SetAllPoints(healthBar)
    dispelTint:SetColorTexture(0.20, 0.60, 1.00, 0.22)
    dispelTint:Hide()
    btn.dispelTint = dispelTint

    -- Your incoming heal bar (normal green; anchored to healthBar's fill edge so secret
    -- combat health/heal values render natively on the C-side without Lua arithmetic)
    local healNormal = UnitFrame.HEAL_COLOR_NORMAL
    local healOver = UnitFrame.HEAL_COLOR_OVERHEAL

    local healPred = CreateFrame("StatusBar", nil, healthBar)
    healPred:SetFrameLevel(baseLevel + 2)
    healPred:SetStatusBarTexture(BAR_TEX)
    healPred:SetMinMaxValues(0, 1)
    healPred:SetValue(0)
    healPred:SetStatusBarColor(healNormal[1], healNormal[2], healNormal[3], healNormal[4])
    if healthTex then
        healPred:SetPoint("TOPLEFT", healthTex, "TOPRIGHT", 0, 0)
        healPred:SetPoint("BOTTOMLEFT", healthTex, "BOTTOMRIGHT", 0, 0)
    else
        healPred:SetPoint("TOPLEFT", healthBar, "TOPLEFT", 0, 0)
        healPred:SetPoint("BOTTOMLEFT", healthBar, "BOTTOMLEFT", 0, 0)
    end
    healPred:SetWidth(118)
    healPred:Hide()
    btn.healPred = healPred

    -- Lighter-green overheal layer aligned identically over healPred (driven via
    -- SetAlphaFromBoolean for secret combat values or direct alpha for non-secret values)
    local healPredOverheal = CreateFrame("StatusBar", nil, healthBar)
    healPredOverheal:SetFrameLevel(baseLevel + 3)
    healPredOverheal:SetStatusBarTexture(BAR_TEX)
    healPredOverheal:SetMinMaxValues(0, 1)
    healPredOverheal:SetValue(0)
    healPredOverheal:SetStatusBarColor(healOver[1], healOver[2], healOver[3], healOver[4])
    if healthTex then
        healPredOverheal:SetPoint("TOPLEFT", healthTex, "TOPRIGHT", 0, 0)
        healPredOverheal:SetPoint("BOTTOMLEFT", healthTex, "BOTTOMRIGHT", 0, 0)
    else
        healPredOverheal:SetPoint("TOPLEFT", healthBar, "TOPLEFT", 0, 0)
        healPredOverheal:SetPoint("BOTTOMLEFT", healthBar, "BOTTOMLEFT", 0, 0)
    end
    healPredOverheal:SetWidth(118)
    healPredOverheal:SetAlpha(0)
    healPredOverheal:Hide()
    btn.healPredOverheal = healPredOverheal

    -- Right-edge lighter-green strip so overhealing a full-HP target stays visible
    -- (min=0, max=1, value=playerHeal collapses to 0px whenever YOU are not healing)
    local healPredOverhealEdge = CreateFrame("StatusBar", nil, healthBar)
    healPredOverhealEdge:SetFrameLevel(baseLevel + 3)
    healPredOverhealEdge:SetStatusBarTexture(BAR_TEX)
    healPredOverhealEdge:SetMinMaxValues(0, 1)
    healPredOverhealEdge:SetValue(0)
    healPredOverhealEdge:SetStatusBarColor(healOver[1], healOver[2], healOver[3], healOver[4])
    healPredOverhealEdge:SetPoint("TOPRIGHT", healthBar, "TOPRIGHT", 0, 0)
    healPredOverhealEdge:SetPoint("BOTTOMRIGHT", healthBar, "BOTTOMRIGHT", 0, 0)
    healPredOverhealEdge:SetWidth(OVERHEAL_EDGE_WIDTH)
    healPredOverhealEdge:SetAlpha(0)
    healPredOverhealEdge:Hide()
    btn.healPredOverhealEdge = healPredOverhealEdge

    if healthBar.HookScript then
        healthBar:HookScript("OnSizeChanged", function(_, width)
            syncHealBarWidth(btn, width)
        end)
    end

    local absorbBar = healthBar:CreateTexture(nil, "ARTWORK")
    absorbBar:SetColorTexture(0.32, 0.84, 1.00, 0.42)
    absorbBar:Hide()
    btn.absorbBar = absorbBar

    -- Thin bottom Power / Mana bar
    local powerBar = CreateFrame("StatusBar", nil, btn)
    powerBar:SetFrameLevel(baseLevel + 2)
    powerBar:SetStatusBarTexture(BAR_TEX)
    powerBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 1)
    powerBar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    powerBar:SetHeight(4)
    powerBar:SetMinMaxValues(0, 1)
    powerBar:SetValue(1)
    powerBar:SetStatusBarColor(0.14, 0.44, 0.92, 1)
    btn.powerBar = powerBar

    -- Aura & indicator overlay layer above bars
    local overlay = CreateFrame("Frame", nil, btn)
    overlay:SetAllPoints(btn)
    overlay:SetFrameLevel(baseLevel + 4)
    btn.overlay = overlay

    -- Topmost text layer above all aura icons (aura textLayers sit at baseLevel + 9)
    local textOverlay = CreateFrame("Frame", nil, btn)
    textOverlay:SetAllPoints(btn)
    textOverlay:SetFrameLevel(baseLevel + 12)
    btn.textOverlay = textOverlay

    local nameText = textOverlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", healthBar, "LEFT", 4, 0)
    nameText:SetPoint("RIGHT", healthBar, "RIGHT", -4, 0)
    nameText:SetJustifyH("CENTER")
    if nameText.SetJustifyV then nameText:SetJustifyV("MIDDLE") end
    if nameText.SetShadowOffset then nameText:SetShadowOffset(1, -1) end
    nameText:SetWordWrap(false)
    btn.nameText = nameText

    local statusText = textOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusText:SetPoint("TOP", nameText, "BOTTOM", 0, -1)
    statusText:SetJustifyH("CENTER")
    statusText:Hide()
    btn.statusText = statusText

    local roleIcon = textOverlay:CreateTexture(nil, "OVERLAY")
    roleIcon:SetSize(13, 13)
    roleIcon:SetPoint("BOTTOMLEFT", textOverlay, "BOTTOMLEFT", 3, 6)
    roleIcon:Hide()
    btn.roleIcon = roleIcon

    local raidMark = textOverlay:CreateTexture(nil, "OVERLAY")
    raidMark:SetSize(13, 13)
    raidMark:SetPoint("TOP", textOverlay, "TOP", 0, -2)
    raidMark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    raidMark:Hide()
    btn.raidMark = raidMark

    btn._isPreview = isPreview == true
    -- Pooled aura icon arrays:
    -- 1. Your HoTs (bottom-right, growing left; backed by native AuraContainer on Forever 16001)
    btn.hotIcons = {}
    for i = 1, 4 do
        btn.hotIcons[i] = createAuraSlot(overlay, 16)
    end
    if not isPreview then
        Auras.EnsureHoTContainer(btn, cfg())
    end
    -- 2. Optional Buffs (top-left, growing right; hides in combat when enabled)
    btn.buffIcons = {}
    for i = 1, 3 do
        btn.buffIcons[i] = createAuraSlot(overlay, 14)
    end
    -- 3. Prominent Defensives (center-left)
    btn.defIcons = {}
    for i = 1, 2 do
        btn.defIcons[i] = createAuraSlot(overlay, 22)
    end
    -- 4. Debuffs (top-right, growing left)
    btn.debuffIcons = {}
    for i = 1, 4 do
        btn.debuffIcons[i] = createAuraSlot(overlay, 16)
    end

    if not isPreview then
        btn:SetScript("OnEnter", function(selfBtn)
            local u = selfBtn._unit or (selfBtn.GetAttribute and ns.SafeString(selfBtn:GetAttribute("unit")))
            if not u or not shouldShowTooltip(cfg()) then return end
            if GameTooltip and GameTooltip.SetOwner and GameTooltip.SetUnit then
                GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetUnit, GameTooltip, u)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip and GameTooltip.Hide then
                GameTooltip:Hide()
            end
        end)
    end

    UnitFrame:ApplyStyle(btn, 120, 46, cfg())
    return btn
end

function UnitFrame:LayoutAuraSlots(btn, c, showPower)
    local hotSize = (c and c.hotIconSize) or 16
    local buffSize = math.max(12, hotSize - 2)
    local defSize = (c and c.defIconSize) or 22
    local debSize = (c and c.debuffIconSize) or 16
    local bottomOffset = showPower and 6 or 2

    -- HoTs: bottom-right, growing left
    for i = 1, #btn.hotIcons do
        local slot = btn.hotIcons[i]
        slot._iconSize = hotSize
        slot:SetSize(hotSize, hotSize)
        Auras.StyleCooldownFont(slot)
        slot:ClearAllPoints()
        slot:SetPoint("BOTTOMRIGHT", btn.overlay, "BOTTOMRIGHT", -2 - (i - 1) * (hotSize + 2), bottomOffset)
    end
    if not btn._isPreview then
        Auras.LayoutHoTContainer(btn, c, showPower)
    end

    -- Optional Buffs: top-left, growing right (shifted right dynamically if defIcons are active)
    btn._buffOffsetX = 0
    btn._buffOffsetSize = buffSize
    for i = 1, #btn.buffIcons do
        local slot = btn.buffIcons[i]
        slot._iconSize = buffSize
        slot:SetSize(buffSize, buffSize)
        Auras.StyleCooldownFont(slot)
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", btn.overlay, "TOPLEFT", 2 + (i - 1) * (buffSize + 2), -2)
    end

    -- Debuffs: top-right, growing left
    for i = 1, #btn.debuffIcons do
        local slot = btn.debuffIcons[i]
        slot._iconSize = debSize
        slot:SetSize(debSize, debSize)
        Auras.StyleCooldownFont(slot)
        slot:ClearAllPoints()
        slot:SetPoint("TOPRIGHT", btn.overlay, "TOPRIGHT", -2 - (i - 1) * (debSize + 2), -2)
    end

    -- Prominent Defensives: top-left so they never cover the bottom-left Tank/Healer role icon
    for i = 1, #btn.defIcons do
        local slot = btn.defIcons[i]
        slot._iconSize = defSize
        slot:SetSize(defSize, defSize)
        Auras.StyleCooldownFont(slot)
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", btn.overlay, "TOPLEFT", 2 + (i - 1) * (defSize + 2), -2)
    end

    if btn.roleIcon then
        btn.roleIcon:ClearAllPoints()
        btn.roleIcon:SetPoint("BOTTOMLEFT", btn.textOverlay, "BOTTOMLEFT", 3, showPower and 6 or 3)
    end
end

function UnitFrame:ApplyPowerColor(bar, powerType)
    if not bar then return end
    local pType = powerType or POWER_MANA
    local col = (PowerBarColor and PowerBarColor[pType]) or nil
    if col and type(col.r) == "number" then
        bar:SetStatusBarColor(col.r, col.g, col.b, 1)
    else
        local fb = POWER_FALLBACK[pType] or POWER_FALLBACK[POWER_MANA]
        bar:SetStatusBarColor(fb[1], fb[2], fb[3], 1)
    end
end

function UnitFrame:SetPowerBarVisible(btn, show, c)
    if not btn or not btn.powerBar then return end
    show = show == true
    if btn._powerShown ~= show then
        btn._powerShown = show
        btn.healthBar:ClearAllPoints()
        btn.healthBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
        btn.healthBar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, show and 6 or 1)
        self:LayoutAuraSlots(btn, c, show)
    end
    if show then
        btn.powerBar:Show()
    else
        btn.powerBar:Hide()
    end
end

function UnitFrame:ApplyStyle(btn, w, h, c)
    if not btn or not btn._hfInitialized then return end
    if btn._isPreview or not (InCombatLockdown and InCombatLockdown()) then
        btn:SetSize(w, h)
    end
    local mode = (c and c.powerBarMode) or "mana"
    local showPower = btn._powerShown
    if showPower == nil or mode == "off" then
        showPower = mode ~= "off"
    end
    btn._powerShown = showPower
    btn.healthBar:ClearAllPoints()
    btn.healthBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    btn.healthBar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, showPower and 6 or 1)
    if showPower then
        btn.powerBar:Show()
    else
        btn.powerBar:Hide()
    end
    syncHealBarWidth(btn, math.max(1, (w or 120) - 2))
    self:LayoutAuraSlots(btn, c, showPower)
end

-- Apply non-secret player incoming heal bar (used by both live OOC updates and Preview).
function UnitFrame:ApplyHealPredictionValues(btn, hp, maxHP, myHeal, showPred)
    if not btn or not btn.healPred then return end
    if not showPred or type(hp) ~= "number" or type(maxHP) ~= "number" or maxHP <= 0
        or type(myHeal) ~= "number" or myHeal <= 0 then
        hideHealPrediction(btn)
        return
    end

    local barW = (btn.healthBar and btn.healthBar.GetWidth and btn.healthBar:GetWidth()) or 0
    if barW <= 0 then
        local bw = (btn.GetWidth and btn:GetWidth()) or 0
        barW = bw > 2 and (bw - 2) or 118
    end
    syncHealBarWidth(btn, barW)

    local missingHP = math.max(0, maxHP - hp)
    local effectiveHeal = math.min(missingHP, myHeal)
    local isOverheal = (hp + myHeal) > maxHP
    local col = isOverheal and UnitFrame.HEAL_COLOR_OVERHEAL or UnitFrame.HEAL_COLOR_NORMAL
    btn._isOverhealing = isOverheal

    btn.healPred:SetMinMaxValues(0, maxHP)
    btn.healPred:SetValue(effectiveHeal)
    btn.healPred:SetStatusBarColor(col[1], col[2], col[3], col[4])
    if effectiveHeal > 0 then
        btn.healPred:Show()
    else
        btn.healPred:Hide()
    end

    if btn.healPredOverheal then
        btn.healPredOverheal:SetMinMaxValues(0, maxHP)
        btn.healPredOverheal:SetValue(effectiveHeal)
        if isOverheal and effectiveHeal > 0 then
            btn.healPredOverheal:SetAlpha(1)
            btn.healPredOverheal:Show()
        else
            btn.healPredOverheal:SetAlpha(0)
            btn.healPredOverheal:Hide()
        end
    end

    if btn.healPredOverhealEdge then
        -- Show crisp right-edge lighter-green strip when overhealing at or very near 100% HP
        -- where the missing-health gap is narrower than OVERHEAL_EDGE_WIDTH.
        local effPx = (effectiveHeal / maxHP) * barW
        if isOverheal and effPx < OVERHEAL_EDGE_WIDTH then
            btn.healPredOverhealEdge:SetMinMaxValues(0, 1)
            btn.healPredOverhealEdge:SetValue(1)
            btn.healPredOverhealEdge:SetAlpha(1)
            btn.healPredOverhealEdge:Show()
        else
            btn.healPredOverhealEdge:SetValue(0)
            btn.healPredOverhealEdge:SetAlpha(0)
            btn.healPredOverhealEdge:Hide()
        end
    end
end

local function updateSecretHealPrediction(btn, unit, maxHP, rawMyHeal)
    local barW = (btn.healthBar and btn.healthBar.GetWidth and btn.healthBar:GetWidth()) or 0
    if barW <= 0 then
        local bw = (btn.GetWidth and btn:GetWidth()) or 0
        barW = bw > 2 and (bw - 2) or 118
    end
    syncHealBarWidth(btn, barW)

    local healNormal = UnitFrame.HEAL_COLOR_NORMAL
    local calc = getHealPredictionCalculator()
    if calc then
        if calc.ResetPredictedValues then
            pcall(calc.ResetPredictedValues, calc)
        end
        local okPred = pcall(UnitGetDetailedHealPrediction, unit, "player", calc)
        if okPred and calc.GetIncomingHeals then
            local okInc, _, playerHeal, _, healClamped = pcall(calc.GetIncomingHeals, calc)
            if okInc and playerHeal ~= nil then
                local calcMax = maxHP
                if calc.GetMaximumHealth then
                    local okMax, m = pcall(calc.GetMaximumHealth, calc)
                    if okMax and m ~= nil then
                        calcMax = m
                    end
                end

                btn.healPred:SetMinMaxValues(0, calcMax)
                btn.healPred:SetValue(playerHeal)
                btn.healPred:SetStatusBarColor(healNormal[1], healNormal[2], healNormal[3], healNormal[4])
                btn.healPred:Show()

                local overhealHandled = false
                if btn.healPredOverheal and healClamped ~= nil then
                    btn.healPredOverheal:SetMinMaxValues(0, calcMax)
                    btn.healPredOverheal:SetValue(playerHeal)
                    if not ns.IsSecret(healClamped) then
                        local isOver = healClamped == true
                        btn._isOverhealing = isOver
                        btn.healPredOverheal:SetAlpha(isOver and 1 or 0)
                        btn.healPredOverheal:Show()
                        overhealHandled = true
                    elseif btn.healPredOverheal.SetAlphaFromBoolean then
                        local okA = pcall(btn.healPredOverheal.SetAlphaFromBoolean, btn.healPredOverheal, healClamped, 1, 0)
                        if okA then
                            btn.healPredOverheal:Show()
                            overhealHandled = true
                        end
                    end
                    if not overhealHandled then
                        btn.healPredOverheal:SetValue(0)
                        btn.healPredOverheal:SetAlpha(0)
                        btn.healPredOverheal:Hide()
                    end
                elseif btn.healPredOverheal then
                    btn.healPredOverheal:SetValue(0)
                    btn.healPredOverheal:SetAlpha(0)
                    btn.healPredOverheal:Hide()
                end

                if btn.healPredOverhealEdge and healClamped ~= nil then
                    btn.healPredOverhealEdge:SetMinMaxValues(0, 1)
                    btn.healPredOverhealEdge:SetValue(playerHeal)
                    if not ns.IsSecret(healClamped) then
                        btn.healPredOverhealEdge:SetAlpha(healClamped == true and 1 or 0)
                        btn.healPredOverhealEdge:Show()
                    elseif btn.healPredOverhealEdge.SetAlphaFromBoolean then
                        local okE = pcall(btn.healPredOverhealEdge.SetAlphaFromBoolean, btn.healPredOverhealEdge, healClamped, 1, 0)
                        if okE then
                            btn.healPredOverhealEdge:Show()
                        else
                            btn.healPredOverhealEdge:SetAlpha(0)
                            btn.healPredOverhealEdge:Hide()
                        end
                    else
                        btn.healPredOverhealEdge:SetAlpha(0)
                        btn.healPredOverhealEdge:Hide()
                    end
                elseif btn.healPredOverhealEdge then
                    btn.healPredOverhealEdge:SetValue(0)
                    btn.healPredOverhealEdge:SetAlpha(0)
                    btn.healPredOverhealEdge:Hide()
                end
                return
            end
        end
    end

    -- Fallback when UnitHealPredictionCalculator is unavailable: still render your
    -- incoming heal natively via C-side StatusBar without arithmetic on secret values.
    if rawMyHeal ~= nil then
        btn.healPred:SetMinMaxValues(0, maxHP)
        btn.healPred:SetValue(rawMyHeal)
        btn.healPred:SetStatusBarColor(healNormal[1], healNormal[2], healNormal[3], healNormal[4])
        btn.healPred:Show()
    else
        btn.healPred:SetValue(0)
        btn.healPred:Hide()
    end
    if btn.healPredOverheal then
        btn.healPredOverheal:SetValue(0)
        btn.healPredOverheal:SetAlpha(0)
        btn.healPredOverheal:Hide()
    end
    if btn.healPredOverhealEdge then
        btn.healPredOverhealEdge:SetValue(0)
        btn.healPredOverhealEdge:SetAlpha(0)
        btn.healPredOverhealEdge:Hide()
    end
    btn._isOverhealing = false
end

function UnitFrame:UpdateHealth(btn, unit, c)
    if not btn or not btn.healthBar or not unit then return end
    local maxHP = UnitHealthMax and UnitHealthMax(unit) or 1
    local hp = UnitHealth and UnitHealth(unit) or 0

    -- Pass values straight into StatusBar (Midnight/Forever secret-safe C-side rendering)
    btn.healthBar:SetMinMaxValues(0, maxHP)
    btn.healthBar:SetValue(hp)

    self:UpdateStatusText(btn, unit)

    local dead = (UnitIsDead and ns.Read(UnitIsDead, unit) == true)
        or (UnitIsGhost and ns.Read(UnitIsGhost, unit) == true)
        or (UnitIsDeadOrGhost and ns.Read(UnitIsDeadOrGhost, unit) == true)
    local connected = UnitIsConnected and ns.Read(UnitIsConnected, unit)
    local offline = connected == false

    local r, g, b
    if dead or offline then
        r, g, b = 0.28, 0.28, 0.32
    elseif c and c.barColorMode == "gradient"
        and not ns.IsSecret(hp) and not ns.IsSecret(maxHP)
        and type(hp) == "number" and type(maxHP) == "number" and maxHP > 0 then
        r, g, b = healthGradient(hp / maxHP)
    else
        local _, classFile = nil, nil
        if UnitClass then
            local _, cls = UnitClass(unit)
            classFile = ns.SafeString(cls)
        end
        r, g, b = classColor(classFile)
    end
    btn.healthBar:SetStatusBarColor(r, g, b, 1)

    -- Incoming heal (yours) & absorb prediction overlays
    local showPred = c and c.showHealPrediction ~= false
    if showPred and not dead and not offline then
        local rawMyHeal = UnitGetIncomingHeals and UnitGetIncomingHeals(unit, "player") or nil
        local hpReadable = not ns.IsSecret(hp) and not ns.IsSecret(maxHP)
            and type(hp) == "number" and type(maxHP) == "number" and maxHP > 0
        local healReadable = (rawMyHeal == nil)
            or (not ns.IsSecret(rawMyHeal) and type(rawMyHeal) == "number")

        if hpReadable and healReadable then
            self:ApplyHealPredictionValues(btn, hp, maxHP, rawMyHeal or 0, true)
        else
            updateSecretHealPrediction(btn, unit, maxHP, rawMyHeal)
        end

        if hpReadable then
            local barW = btn.healthBar:GetWidth() or 90
            local abs = UnitGetTotalAbsorbs and ns.Read(UnitGetTotalAbsorbs, unit) or 0
            local curRatio = math.max(0, math.min(1, hp / maxHP))

            if type(abs) == "number" and abs > 0 then
                local absRatio = math.min(1, abs / maxHP)
                local startX = math.min(barW, barW * math.min(1, curRatio))
                local availW = math.max(2, math.min(barW - startX, barW * absRatio))
                if availW <= 2 then
                    -- Full HP with shield: draw crisp absorb overlay anchored to right edge
                    btn.absorbBar:ClearAllPoints()
                    btn.absorbBar:SetPoint("TOPRIGHT", btn.healthBar, "TOPRIGHT", 0, 0)
                    btn.absorbBar:SetPoint("BOTTOMRIGHT", btn.healthBar, "BOTTOMRIGHT", 0, 0)
                    btn.absorbBar:SetWidth(math.max(3, math.min(barW * 0.35, barW * absRatio)))
                else
                    btn.absorbBar:ClearAllPoints()
                    btn.absorbBar:SetPoint("TOPLEFT", btn.healthBar, "TOPLEFT", startX, 0)
                    btn.absorbBar:SetPoint("BOTTOMLEFT", btn.healthBar, "BOTTOMLEFT", startX, 0)
                    btn.absorbBar:SetWidth(availW)
                end
                btn.absorbBar:Show()
            else
                btn.absorbBar:Hide()
            end
        else
            btn.absorbBar:Hide()
        end
    else
        hideHealPrediction(btn)
        btn.absorbBar:Hide()
    end
end

function UnitFrame:UpdatePower(btn, unit, c)
    if not btn or not btn.powerBar or not unit then return end
    local mode = (c and c.powerBarMode) or "mana"
    if mode == "off" then
        self:SetPowerBarVisible(btn, false, c)
        return
    end

    local pType = UnitPowerType and ns.Read(UnitPowerType, unit)
    local hasMana = unitHasMana(unit, pType)
    local show = (mode == "all")
    if mode == "mana" then
        show = hasMana
    elseif mode == "healers" then
        local role = UnitGroupRolesAssigned and ns.Read(UnitGroupRolesAssigned, unit)
        if role == "HEALER" then
            show = true
        elseif role == nil or role == "NONE" then
            local classFile = nil
            if UnitClass then
                local _, cls = UnitClass(unit)
                classFile = ns.SafeString(cls)
            end
            if classFile and HEALER_CLASSES[classFile] and (pType == nil or pType == POWER_MANA) then
                show = true
            end
        end
    end

    if not show then
        self:SetPowerBarVisible(btn, false, c)
        return
    end

    local displayPowerType, maxP, curP
    if mode == "mana" or (mode == "healers" and hasMana) then
        displayPowerType = POWER_MANA
        maxP = UnitPowerMax and UnitPowerMax(unit, POWER_MANA) or 1
        curP = UnitPower and UnitPower(unit, POWER_MANA) or 0
    else
        displayPowerType = pType or POWER_MANA
        maxP = UnitPowerMax and UnitPowerMax(unit) or 1
        curP = UnitPower and UnitPower(unit) or 0
    end
    btn.powerBar:SetMinMaxValues(0, maxP)
    btn.powerBar:SetValue(curP)
    self:ApplyPowerColor(btn.powerBar, displayPowerType)
    self:SetPowerBarVisible(btn, true, c)
end

function UnitFrame:ApplyRoleIcon(btn, role, c)
    if not btn or not btn.roleIcon then return end
    if (c and c.showRoleIcon == false) or (role ~= "TANK" and role ~= "HEALER") then
        btn.roleIcon:Hide()
        return
    end
    local icon = btn.roleIcon
    local atlas = findRoleAtlas(role)
    if atlas and icon.SetAtlas then
        icon:SetAtlas(atlas, false)
    else
        icon:SetTexture(ROLE_PORTRAIT_TEX)
        if icon.SetTexCoord then
            local applied = false
            if GetTexCoordsForRoleSmallCircle then
                local ok, l, r, t, b = pcall(GetTexCoordsForRoleSmallCircle, role)
                if ok and type(l) == "number" then
                    icon:SetTexCoord(l, r, t, b)
                    applied = true
                end
            end
            if not applied then
                local coords = ROLE_SMALL_COORDS[role]
                icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            end
        end
    end
    icon:Show()
end

function UnitFrame:UpdateStatusText(btn, unit)
    if not btn or not btn.statusText or not unit then return false end
    local connected = UnitIsConnected and ns.Read(UnitIsConnected, unit)
    local ghost = UnitIsGhost and ns.Read(UnitIsGhost, unit) == true
    local dead = (UnitIsDead and ns.Read(UnitIsDead, unit) == true)
        or (UnitIsDeadOrGhost and ns.Read(UnitIsDeadOrGhost, unit) == true)
    local afk = UnitIsAFK and ns.Read(UnitIsAFK, unit) == true

    local nextState = nil
    if connected == false then
        nextState = "OFFLINE"
    elseif ghost then
        nextState = "GHOST"
    elseif dead then
        nextState = "DEAD"
    elseif afk then
        nextState = "AFK"
    end

    if btn._statusState ~= nextState then
        btn._statusState = nextState
        if nextState == "OFFLINE" then
            btn.statusText:SetText("|cff9e9e9eOFFLINE|r")
            btn.statusText:Show()
        elseif nextState == "GHOST" then
            btn.statusText:SetText("|cffbdbdbdGHOST|r")
            btn.statusText:Show()
        elseif nextState == "DEAD" then
            btn.statusText:SetText("|cffe57373DEAD|r")
            btn.statusText:Show()
        elseif nextState == "AFK" then
            btn.statusText:SetText("|cffffca28AFK|r")
            btn.statusText:Show()
        else
            btn.statusText:SetText("")
            btn.statusText:Hide()
        end
    elseif not nextState and btn.statusText:IsShown() then
        btn.statusText:SetText("")
        btn.statusText:Hide()
    end

    local prevDeadOrOffline = btn._deadOrOffline == true
    local nowDeadOrOffline = (connected == false) or ghost or dead
    btn._deadOrOffline = nowDeadOrOffline
    return prevDeadOrOffline ~= nowDeadOrOffline
end

function UnitFrame:UpdateIdentity(btn, unit, c)
    if not btn or not unit then return end
    local full = ns.GetUnitFullName and ns.GetUnitFullName(unit)
    local display = full
    if not display and UnitName then
        display = ns.SafeString(UnitName(unit))
    end
    if display and #display > 14 then
        -- Prefer first name on compact raid tiles so names never clip awkwardly
        local first = display:match("^(%S+)")
        display = (first and #first <= 14) and first or display:sub(1, 13)
    end
    btn.nameText:SetText(display or unit)

    -- Dead / Ghost / Offline / AFK text
    self:UpdateStatusText(btn, unit)

    -- Role icon (Tank shield / Healer cross; DPS stays unmarked)
    local role = UnitGroupRolesAssigned and ns.Read(UnitGroupRolesAssigned, unit)
    self:ApplyRoleIcon(btn, role, c)

    -- Raid target icon
    if c and c.showRaidMarks ~= false and GetRaidTargetIndex then
        local idx = ns.Read(GetRaidTargetIndex, unit)
        local coords = idx and RAID_MARK_COORDS[idx]
        if coords then
            if btn.raidMark.SetTexCoord then
                btn.raidMark:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            end
            btn.raidMark:Show()
        else
            btn.raidMark:Hide()
        end
    else
        btn.raidMark:Hide()
    end
end

function UnitFrame:UpdateRange(btn, unit, c)
    if not btn or not unit then return end
    local oocAlpha = (c and c.outOfRangeAlpha) or 0.45
    if unit == "player" or (UnitIsUnit and ns.Read(UnitIsUnit, unit, "player") == true) then
        btn:SetAlpha(1.0)
        return
    end
    if not UnitInRange then
        btn:SetAlpha(1.0)
        return
    end

    local inRange, checked = UnitInRange(unit)
    if ns.IsSecret(inRange) then
        if btn.SetAlphaFromBoolean then
            pcall(btn.SetAlphaFromBoolean, btn, inRange, 1.0, oocAlpha)
        else
            btn:SetAlpha(1.0)
        end
        return
    end
    if not ns.IsSecret(checked) and checked == false then
        btn:SetAlpha(1.0)
        return
    end
    btn:SetAlpha(inRange == false and oocAlpha or 1.0)
end

function UnitFrame:UpdateBorder(btn, unit, c)
    if not btn or not btn.bg then return end
    local isTarget = unit and UnitIsUnit and ns.Read(UnitIsUnit, unit, "target") == true
    local threat = unit and UnitThreatSituation and ns.Read(UnitThreatSituation, unit)
    local hasAggro = type(threat) == "number" and threat >= 2
    local dispelHighlight = (c and c.dispelHighlight ~= false) and btn._hasDispellable == true and btn._dispelColor

    if dispelHighlight then
        local dc = btn._dispelColor
        btn.dispelTint:SetColorTexture(dc[1], dc[2], dc[3], 0.22)
        btn.dispelTint:Show()
    else
        btn.dispelTint:Hide()
    end

    if isTarget then
        btn.bg:SetBackdropBorderColor(0.98, 0.98, 0.98, 1)
    elseif dispelHighlight then
        local dc = btn._dispelColor
        btn.bg:SetBackdropBorderColor(dc[1], dc[2], dc[3], 1)
    elseif hasAggro then
        btn.bg:SetBackdropBorderColor(0.95, 0.18, 0.18, 1)
    else
        btn.bg:SetBackdropBorderColor(0.18, 0.22, 0.28, 1)
    end
end

function UnitFrame:UpdateAuras(btn, unit, inCombat, c)
    if not btn or not unit then return end
    local hasDispellable, dispelColor = Auras.UpdateUnit(btn, unit, inCombat, c)
    btn._hasDispellable = hasDispellable == true
    btn._dispelColor = dispelColor
    self:UpdateBorder(btn, unit, c)
end

function UnitFrame:UpdateAll(btn, unit, inCombat, c)
    if not btn or not unit then return end
    if UnitExists and not ns.Read(UnitExists, unit) then
        return
    end
    c = c or cfg()
    self:UpdateIdentity(btn, unit, c)
    self:UpdateHealth(btn, unit, c)
    self:UpdatePower(btn, unit, c)
    self:UpdateAuras(btn, unit, inCombat, c)
    self:UpdateRange(btn, unit, c)
end
