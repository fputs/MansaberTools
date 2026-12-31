local ns = MansaberTools

ns.CastBar = ns.CastBar or {}
local CastBar = ns.CastBar
local Latency = CastBar.Latency
local Crafting = CastBar.Crafting

local DEFAULT_W = 208
local DEFAULT_H = 22
local ICON_GAP = 2
local FADE_SUCCESS = 0.25
local HOLD_FAIL = 0.35
local FADE_FAIL = 0.35
local PREVIEW_MODES = { "cast", "channel", "craft50" }

local COLORS = {
    cast = { 0.85, 0.62, 0.16, 1.0 },
    channel = { 0.24, 0.68, 0.90, 1.0 },
    craft = { 0.25, 0.72, 0.45, 1.0 },
    fail = { 0.85, 0.22, 0.22, 1.0 },
    lag = { 0.88, 0.16, 0.16, 0.74 },
}

local PREVIEW_SPECS = {
    cast = {
        label = "Normal Cast",
        name = "Greater Heal",
        duration = 2.5,
        lag = 0.065,
        delay = 0.3,
        isChannel = false,
        isCraft = false,
        icon = 135913,
    },
    channel = {
        label = "Channel",
        name = "Arcane Missiles",
        duration = 4.0,
        lag = 0.085,
        delay = 0,
        isChannel = true,
        isCraft = false,
        icon = 136096,
    },
    craft50 = {
        label = "Craft Queue (50x)",
        name = "Heavy Runecloth Bandage",
        duration = 300.0,
        singleDuration = 6.0,
        total = 50,
        current = 21,
        startElapsed = 120.0,
        lag = 0,
        delay = 0,
        isChannel = false,
        isCraft = true,
        icon = 133685,
    },
}

CastBar.state = {
    mode = "idle", -- "idle" | "cast" | "channel" | "craft" | "fade"
    name = "",
    icon = nil,
    startTime = 0,
    endTime = 0,
    duration = 0,
    delay = 0,
    lag = 0,
    castGUID = nil,
    spellID = nil,
    failed = false,
    failText = nil,
    fadeStart = 0,
    fadeHold = 0,
    fadeDuration = 0,
}

CastBar.preview = {
    active = false,
    mode = "cast",
    coarse = false,
    startedAt = 0,
}

CastBar._blizzHooked = false
CastBar._editModeHooked = false
CastBar._suppressingAlpha = false

local function nowTime()
    return (GetTime and GetTime()) or 0
end

local function cfg()
    return ns.db and ns.db.castbar
end

local function getBlizzardCastBar()
    return _G.PlayerCastingBarFrame or _G.CastingBarFrame
end

local function isEditModeOpen()
    local em = _G.EditModeManagerFrame
    if em and em.IsShown then
        local ok, shown = pcall(em.IsShown, em)
        if ok and shown then return true end
    end
    return false
end

function CastBar.FormatSeconds(sec)
    if type(sec) ~= "number" or sec < 0 then sec = 0 end
    if sec >= 60 then
        local total = math.floor(sec + 0.5)
        local mins = math.floor(total / 60)
        local rem = total % 60
        return string.format("%d:%02d", mins, rem)
    end
    return string.format("%.1f", sec)
end

function CastBar.FormatTimePair(remaining, total, formatMode)
    local rem = math.max(0, remaining or 0)
    local tot = math.max(0, total or 0)
    if formatMode == "remaining" then
        if rem >= 60 then
            return CastBar.FormatSeconds(rem)
        end
        return string.format("%.1fs", rem)
    elseif formatMode == "elapsed_total" then
        local elapsed = math.max(0, math.min(tot, tot - rem))
        if tot >= 60 then
            return CastBar.FormatSeconds(elapsed) .. "/" .. CastBar.FormatSeconds(tot)
        end
        return string.format("%.1f/%.1f", elapsed, tot)
    end
    -- Default: remaining_total ("1.4/2.5" or "3:00/5:00")
    if tot >= 60 then
        return CastBar.FormatSeconds(rem) .. "/" .. CastBar.FormatSeconds(tot)
    end
    return string.format("%.1f/%.1f", rem, tot)
end

local function setBlizzAlpha(bar, alpha)
    if not bar or not bar.SetAlpha then return end
    CastBar._suppressingAlpha = true
    pcall(bar.SetAlpha, bar, alpha)
    CastBar._suppressingAlpha = false
end

function CastBar:ApplyBlizzardSuppression()
    local blizz = getBlizzardCastBar()
    if not blizz then return end
    if ns.ready and not ns.conflict and ns.Enabled("castbar") and not isEditModeOpen() then
        setBlizzAlpha(blizz, 0)
    else
        setBlizzAlpha(blizz, 1)
    end
end

function CastBar:HookBlizzard()
    local blizz = getBlizzardCastBar()
    if blizz and not self._blizzHooked then
        self._blizzHooked = true
        if hooksecurefunc then
            if blizz.SetAlpha then
                pcall(hooksecurefunc, blizz, "SetAlpha", function(bar, alpha)
                    if CastBar._suppressingAlpha then return end
                    if ns.ready and not ns.conflict and ns.Enabled("castbar") and not isEditModeOpen() then
                        if alpha ~= 0 then
                            setBlizzAlpha(bar, 0)
                        end
                    end
                end)
            end
            if blizz.SetScale then
                pcall(hooksecurefunc, blizz, "SetScale", function()
                    CastBar:SyncLayout()
                end)
            end
            if blizz.SetPoint then
                pcall(hooksecurefunc, blizz, "SetPoint", function()
                    CastBar:SyncLayout()
                end)
            end
        end
        if blizz.HookScript then
            pcall(blizz.HookScript, blizz, "OnShow", function()
                CastBar:ApplyBlizzardSuppression()
            end)
        end
    end

    if not self._editModeHooked then
        self._editModeHooked = true
        local em = _G.EditModeManagerFrame
        if em and em.HookScript then
            pcall(em.HookScript, em, "OnShow", function()
                CastBar:OnEditModeChanged(true)
            end)
            pcall(em.HookScript, em, "OnHide", function()
                CastBar:OnEditModeChanged(false)
            end)
        end
        local reg = _G.EventRegistry
        if reg and reg.RegisterCallback then
            pcall(reg.RegisterCallback, reg, "EditMode.Enter", function()
                CastBar:OnEditModeChanged(true)
            end, CastBar)
            pcall(reg.RegisterCallback, reg, "EditMode.Exit", function()
                CastBar:OnEditModeChanged(false)
            end, CastBar)
        end
    end
end

function CastBar:OnEditModeChanged(entering)
    self:ApplyBlizzardSuppression()
    if entering then
        if self.preview.active then
            self:SetPreview(false)
        end
        if self.frame then self.frame:Hide() end
    else
        self:SyncLayout()
        if self.state.mode ~= "idle" and ns.Enabled("castbar") then
            if self.frame then self.frame:Show() end
        end
    end
end

local function updatePreviewHint()
    if not CastBar.previewOverlay or not CastBar.previewOverlay.hint then return end
    local spec = PREVIEW_SPECS[CastBar.preview.mode] or PREVIEW_SPECS.cast
    local step = CastBar.preview.coarse and "10px" or "1px"
    CastBar.previewOverlay.hint:SetText(string.format(
        "|cffffd147%s|r · Drag or D-Pad (%s) · A:Cycle · LB/RB:Step · X:EditMode · B:Lock",
        spec.label, step
    ))
end

local function saveCustomPosition(frame)
    if not frame or not ns.db or not ns.db.ui or not ns.db.castbar then return end
    local point, _, relPoint, x, y = frame:GetPoint()
    if type(point) == "string" and type(relPoint) == "string" and type(x) == "number" and type(y) == "number" then
        ns.db.castbar.anchorMode = "custom"
        ns.db.ui.castbar = {
            point = point,
            relativePoint = relPoint,
            x = math.floor(x + 0.5),
            y = math.floor(y + 0.5),
        }
        ns:Emit("SETTINGS_CHANGED")
    end
end

function CastBar:EnsureFrame()
    if self.frame then return self.frame end

    local f = CreateFrame("Frame", "MansaberToolsCastBarFrame", UIParent, "BackdropTemplate")
    f:SetSize(DEFAULT_W, DEFAULT_H)
    f:SetFrameStrata("MEDIUM")
    f:SetBackdrop(ns.Backdrop.flat)
    f:SetBackdropColor(ns.Palette.bg[1], ns.Palette.bg[2], ns.Palette.bg[3], ns.Palette.bg[4])
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame)
        if not CastBar.preview.active then return end
        if InCombatLockdown and InCombatLockdown() then return end
        selfFrame:StartMoving()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        saveCustomPosition(selfFrame)
        CastBar:SyncLayout()
    end)

    -- 1px border frame using subtle flat edges
    local border = CreateFrame("Frame", nil, f, "BackdropTemplate")
    border:SetAllPoints(f)
    border:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    border:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], ns.Palette.subtleBorder[4])
    f.border = border

    -- Left spell icon (inside compact total footprint)
    local iconFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
    iconFrame:SetSize(DEFAULT_H, DEFAULT_H)
    iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    iconFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    iconFrame:SetBackdropColor(0, 0, 0, 0.8)
    iconFrame:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], ns.Palette.subtleBorder[4])
    local iconTex = iconFrame:CreateTexture(nil, "ARTWORK")
    iconTex:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
    iconTex:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
    iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconFrame.tex = iconTex
    f.iconFrame = iconFrame

    -- StatusBar
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", DEFAULT_H + ICON_GAP, -1)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)

    local barBg = bar:CreateTexture(nil, "BACKGROUND")
    barBg:SetAllPoints(bar)
    barBg:SetColorTexture(0.04, 0.07, 0.13, 0.92)
    bar.bg = barBg

    -- Red lag safezone overlay
    local lagTex = bar:CreateTexture(nil, "OVERLAY")
    lagTex:SetColorTexture(COLORS.lag[1], COLORS.lag[2], COLORS.lag[3], COLORS.lag[4])
    lagTex:Hide()
    bar.lag = lagTex

    -- Text overlay frame sits above lag & bar fill
    local textLayer = CreateFrame("Frame", nil, bar)
    textLayer:SetAllPoints(bar)
    textLayer:SetFrameLevel(bar:GetFrameLevel() + 2)

    -- Progress spark
    local spark = textLayer:CreateTexture(nil, "ARTWORK")
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(14, DEFAULT_H * 1.65)
    spark:Hide()
    f.spark = spark

    -- Right-aligned cast time (+ optional delay / latency)
    local timeText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timeText:SetPoint("RIGHT", textLayer, "RIGHT", -4, 0)
    timeText:SetJustifyH("RIGHT")
    timeText:SetWordWrap(false)
    f.timeText = timeText

    -- Left-aligned spell name, anchored to timeText's left so it auto-truncates cleanly
    local spellText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    spellText:SetPoint("LEFT", textLayer, "LEFT", 4, 0)
    spellText:SetPoint("RIGHT", timeText, "LEFT", -6, 0)
    spellText:SetJustifyH("LEFT")
    spellText:SetWordWrap(false)
    f.spellText = spellText

    f.bar = bar
    f:Hide()
    self.frame = f

    -- Dedicated Unlock/Preview overlay tracked by ns.Controller ONLY when preview is active.
    -- Keeping the HUD castbar itself untracked prevents normal casts from stealing gamepad input.
    local overlay = CreateFrame("Frame", "MansaberToolsCastBarPreviewOverlay", f)
    overlay:SetAllPoints(f)
    local hint = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOM", overlay, "TOP", 0, 5)
    hint:SetJustifyH("CENTER")
    overlay.hint = hint
    overlay:SetScript("OnHide", function()
        if CastBar.preview.active then
            CastBar:SetPreview(false)
        end
    end)
    overlay:Hide()
    self.previewOverlay = overlay

    if ns.Controller then
        ns.Controller:TrackWindow(overlay)
    end

    self:SyncLayout()
    return f
end

function CastBar:SyncLayout()
    local f = self.frame
    if not f then return end
    local c = cfg()
    local width = (c and c.width) or DEFAULT_W
    local height = (c and c.height) or DEFAULT_H
    local anchorMode = (c and c.anchorMode) or "editmode"
    local showIcon = not c or c.showIcon ~= false

    local blizz = getBlizzardCastBar()
    if anchorMode == "editmode" and blizz then
        local blizzScale = 1
        if blizz.GetScale then
            local ok, s = pcall(blizz.GetScale, blizz)
            if ok and not ns.IsSecret(s) and type(s) == "number" and s > 0.2 and s < 4 then
                blizzScale = s
            end
        end
        f:SetSize(DEFAULT_W, height)
        f:SetScale(blizzScale)
        f:ClearAllPoints()
        f:SetPoint("CENTER", blizz, "CENTER", 0, 0)
    else
        local scale = (c and c.scale) or 1.0
        f:SetSize(width, height)
        f:SetScale(scale)
        local pos = ns.db and ns.db.ui and ns.db.ui.castbar
        f:ClearAllPoints()
        if pos then
            f:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
        else
            f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 150)
        end
    end

    local barLeft = 1
    if showIcon then
        f.iconFrame:SetSize(height, height)
        f.iconFrame:Show()
        barLeft = height + ICON_GAP
    else
        f.iconFrame:Hide()
    end

    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", barLeft, -1)
    f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    f.spark:SetSize(14, height * 1.65)
end

local function setBarColor(color)
    local f = CastBar.frame
    if not f then return end
    f.bar:SetStatusBarColor(color[1], color[2], color[3], color[4] or 1)
end

local function setBorderColor(color)
    local f = CastBar.frame
    if not f then return end
    f.border:SetBackdropBorderColor(color[1], color[2], color[3], color[4] or 1)
    f.iconFrame:SetBackdropBorderColor(color[1], color[2], color[3], color[4] or 1)
end

local function updateLagOverlay(lagSec, durationSec, isChannel, showForThisCast)
    local f = CastBar.frame
    if not f then return end
    local c = cfg()
    if not showForThisCast or (c and c.showLagBar == false) then
        f.bar.lag:Hide()
        return
    end
    local frac = Latency.ComputeLagFraction(lagSec, durationSec)
    if frac <= 0 then
        f.bar.lag:Hide()
        return
    end
    local barWidth = f.bar:GetWidth()
    if type(barWidth) ~= "number" or barWidth <= 0 then
        local totalW = f:GetWidth() or DEFAULT_W
        local showIcon = not c or c.showIcon ~= false
        local h = f:GetHeight() or DEFAULT_H
        barWidth = math.max(10, totalW - (showIcon and (h + ICON_GAP + 1) or 2))
    end
    local lagW = math.max(1, barWidth * frac)
    local side = Latency.ResolveSide(c and c.lagSide or "auto", isChannel)
    f.bar.lag:ClearAllPoints()
    if side == "LEFT" then
        f.bar.lag:SetPoint("TOPLEFT", f.bar, "TOPLEFT", 0, 0)
        f.bar.lag:SetPoint("BOTTOMLEFT", f.bar, "BOTTOMLEFT", 0, 0)
    else
        f.bar.lag:SetPoint("TOPRIGHT", f.bar, "TOPRIGHT", 0, 0)
        f.bar.lag:SetPoint("BOTTOMRIGHT", f.bar, "BOTTOMRIGHT", 0, 0)
    end
    f.bar.lag:SetWidth(lagW)
    f.bar.lag:Show()
end

local function updateSpark(progress, visible)
    local f = CastBar.frame
    if not f then return end
    local c = cfg()
    if not visible or (c and c.showSpark == false) then
        f.spark:Hide()
        return
    end
    local barWidth = f.bar:GetWidth()
    if type(barWidth) ~= "number" or barWidth <= 0 then
        barWidth = DEFAULT_W - DEFAULT_H - ICON_GAP
    end
    local clamped = math.max(0, math.min(1, progress or 0))
    f.spark:ClearAllPoints()
    f.spark:SetPoint("CENTER", f.bar, "LEFT", barWidth * clamped, 0)
    f.spark:Show()
end

local function buildTimeDisplay(remaining, total, delaySec, lagSec, allowLagText)
    local c = cfg()
    local fmt = (c and c.timeFormat) or "remaining_total"
    local parts = {}

    if (not c or c.showDelay ~= false) and type(delaySec) == "number" and delaySec >= 0.05 then
        parts[#parts + 1] = string.format("|cffff5252+%.1f|r", delaySec)
    end
    parts[#parts + 1] = CastBar.FormatTimePair(remaining, total, fmt)
    if allowLagText and (not c or c.showLagText ~= false) then
        local lagStr = Latency.FormatMS(lagSec)
        if lagStr then
            parts[#parts + 1] = "|cffff7b7b" .. lagStr .. "|r"
        end
    end
    return table.concat(parts, " ")
end

local function readUnitCastInfo(isChannel)
    local fn = isChannel and UnitChannelInfo or UnitCastingInfo
    if not fn then return nil end
    local ok, name, text, texture, startTimeMS, endTimeMS, _, castID, notInterruptible, spellID = pcall(fn, "player")
    if not ok or name == nil then return nil end

    -- Channel returns (name, text, texture, startTimeMS, endTimeMS, isTradeSkill, notInterruptible, spellID)
    if isChannel then
        spellID = notInterruptible
        castID = nil
    end

    if ns.IsSecret(startTimeMS) or ns.IsSecret(endTimeMS) then
        return { secret = true }
    end
    if type(startTimeMS) ~= "number" or type(endTimeMS) ~= "number" or endTimeMS <= startTimeMS then
        return nil
    end

    local safeName = ns.SafeString(text) or ns.SafeString(name) or "Casting"
    local safeIcon = (not ns.IsSecret(texture) and texture) or nil
    local safeGUID = (not ns.IsSecret(castID) and type(castID) == "string") and castID or nil
    local safeSpellID = (not ns.IsSecret(spellID) and type(spellID) == "number") and spellID or nil

    return {
        name = safeName,
        icon = safeIcon,
        startSec = startTimeMS / 1000,
        endSec = endTimeMS / 1000,
        castGUID = safeGUID,
        spellID = safeSpellID,
    }
end

local function ensureUpdating()
    local f = CastBar.frame
    if not f then return end
    f:SetScript("OnUpdate", function()
        CastBar:OnUpdate()
    end)
end

local function stopUpdating()
    if CastBar.frame then
        CastBar.frame:SetScript("OnUpdate", nil)
    end
end

function CastBar:ClearState(hideFrame)
    local st = self.state
    st.mode = "idle"
    st.name = ""
    st.icon = nil
    st.startTime = 0
    st.endTime = 0
    st.duration = 0
    st.delay = 0
    st.lag = 0
    st.castGUID = nil
    st.spellID = nil
    st.failed = false
    st.failText = nil
    if hideFrame and self.frame and not self.preview.active then
        self.frame:Hide()
        stopUpdating()
    end
end

function CastBar:BeginFade(failed, label)
    local st = self.state
    if st.mode == "idle" or st.mode == "fade" then return end
    local f = self:EnsureFrame()
    st.mode = "fade"
    st.failed = failed == true
    st.failText = label
    st.fadeStart = nowTime()
    st.fadeHold = failed and HOLD_FAIL or 0
    st.fadeDuration = failed and FADE_FAIL or FADE_SUCCESS
    if failed then
        setBarColor(COLORS.fail)
        setBorderColor(COLORS.fail)
        f.bar:SetValue(1)
        f.spellText:SetText(label or "Interrupted")
        f.timeText:SetText("")
    else
        f.bar:SetValue(1)
    end
    f.bar.lag:Hide()
    f.spark:Hide()
    if not isEditModeOpen() then
        f:SetAlpha(1)
        f:Show()
        ensureUpdating()
    end
end

function CastBar:StartCast(isChannel, eventCastGUID, eventSpellID)
    if not ns.ready or ns.conflict or not ns.Enabled("castbar") then return end
    if self.preview.active then
        self:SetPreview(false)
    end

    local info = readUnitCastInfo(isChannel)
    if not info then return end
    if info.secret then
        -- Secret cast timestamps: fall back cleanly to Blizzard's bar for this cast
        local blizz = getBlizzardCastBar()
        if blizz then setBlizzAlpha(blizz, 1) end
        self:ClearState(true)
        return
    end

    self:ApplyBlizzardSuppression()
    local f = self:EnsureFrame()
    self:SyncLayout()

    local t = nowTime()
    local guid = info.castGUID or (not ns.IsSecret(eventCastGUID) and type(eventCastGUID) == "string" and eventCastGUID or nil)
    local spellID = info.spellID or (not ns.IsSecret(eventSpellID) and type(eventSpellID) == "number" and eventSpellID or nil)
    local lagSec = Latency:MeasureStart(t, guid)

    local craftQueue = nil
    if not isChannel then
        craftQueue = Crafting:OnCastStart(info.name, spellID, info.startSec, info.endSec, t)
    else
        Crafting:Cancel()
    end

    local st = self.state
    st.mode = craftQueue and "craft" or (isChannel and "channel" or "cast")
    st.name = info.name
    st.icon = info.icon
    st.startTime = info.startSec
    st.endTime = info.endSec
    st.duration = info.endSec - info.startSec
    st.delay = 0
    st.lag = lagSec
    st.castGUID = guid
    st.spellID = spellID
    st.failed = false
    st.failText = nil

    if info.icon then
        f.iconFrame.tex:SetTexture(info.icon)
    else
        f.iconFrame.tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end

    setBorderColor(ns.Palette.subtleBorder)
    if st.mode == "craft" then
        setBarColor(COLORS.craft)
    elseif st.mode == "channel" then
        setBarColor(COLORS.channel)
    else
        setBarColor(COLORS.cast)
    end

    local unifiedCraft = (st.mode == "craft") and (not cfg() or cfg().craftUnified ~= false)
    updateLagOverlay(st.lag, st.duration, isChannel, not unifiedCraft)

    f:SetAlpha(1)
    if not isEditModeOpen() then
        f:Show()
    end
    self:RenderLive(t)
    ensureUpdating()
end

function CastBar:HandleDelayed(isChannel)
    local st = self.state
    if st.mode == "idle" or st.mode == "fade" then return end
    local info = readUnitCastInfo(isChannel)
    if not info or info.secret then return end

    local delta = info.endSec - st.endTime
    if delta > 0 then
        st.delay = st.delay + delta
    elseif isChannel and info.endSec < st.endTime then
        -- Channel pushback reduces remaining channel time
        st.delay = st.delay + (st.endTime - info.endSec)
    end
    st.startTime = info.startSec
    st.endTime = info.endSec
    st.duration = math.max(0.01, info.endSec - info.startSec)

    if st.mode == "craft" then
        Crafting:OnCastDelayed(info.startSec, info.endSec)
    end
    self:RenderLive(nowTime())
end

function CastBar:RenderPreview(t)
    local f = self.frame
    if not f then return end
    local spec = PREVIEW_SPECS[self.preview.mode] or PREVIEW_SPECS.cast
    local c = cfg()
    local elapsedCycle = (t - self.preview.startedAt) % math.max(1, spec.isCraft and 12 or (spec.duration + 0.6))

    f.iconFrame.tex:SetTexture(spec.icon)
    setBorderColor(ns.Palette.accent)

    if spec.isCraft then
        setBarColor(COLORS.craft)
        local unified = not c or c.craftUnified ~= false
        local remTotal = math.max(0, spec.duration - (spec.startElapsed + elapsedCycle))
        local progress
        if unified then
            progress = math.max(0, math.min(1, (spec.duration - remTotal) / spec.duration))
        else
            progress = (elapsedCycle % spec.singleDuration) / spec.singleDuration
        end
        f.bar:SetValue(progress)
        f.spellText:SetText(string.format("%s (%d/%d)", spec.name, spec.current, spec.total))
        f.timeText:SetText(buildTimeDisplay(remTotal, spec.duration, 0, 0, false))
        updateLagOverlay(0, spec.singleDuration, false, false)
        updateSpark(progress, true)
    else
        local dt = math.min(spec.duration, elapsedCycle)
        local rem = math.max(0, spec.duration - dt)
        local progress = spec.isChannel and (rem / spec.duration) or (dt / spec.duration)
        setBarColor(spec.isChannel and COLORS.channel or COLORS.cast)
        f.bar:SetValue(progress)
        f.spellText:SetText(spec.name)
        f.timeText:SetText(buildTimeDisplay(rem, spec.duration, spec.delay, spec.lag, true))
        updateLagOverlay(spec.lag, spec.duration, spec.isChannel, true)
        updateSpark(progress, true)
    end
end

function CastBar:RenderLive(t)
    local f = self.frame
    if not f then return end
    local st = self.state
    local c = cfg()

    if st.mode == "craft" then
        local snap = Crafting:Snapshot(t)
        if not snap then
            self:BeginFade(false)
            return
        end
        local unified = not c or c.craftUnified ~= false
        local progress
        if unified then
            progress = snap.progress
        else
            if snap.inGrace then
                progress = 1
            else
                progress = snap.singleDuration > 0
                    and math.max(0, math.min(1, (snap.singleDuration - snap.singleRemaining) / snap.singleDuration))
                    or 0
            end
        end
        f.bar:SetValue(progress)
        f.spellText:SetText(string.format("%s (%d/%d)", snap.spellName, snap.current, snap.total))
        f.timeText:SetText(buildTimeDisplay(snap.remaining, snap.totalDuration, st.delay, st.lag, not unified))
        updateLagOverlay(st.lag, snap.singleDuration, false, not unified)
        updateSpark(progress, not snap.inGrace)
        return
    end

    if st.mode == "cast" or st.mode == "channel" then
        local rem = math.max(0, st.endTime - t)
        local dur = math.max(0.01, st.duration)
        local isChannel = (st.mode == "channel")
        local progress = isChannel and math.max(0, math.min(1, rem / dur))
            or math.max(0, math.min(1, (t - st.startTime) / dur))
        f.bar:SetValue(progress)
        f.spellText:SetText(st.name)
        f.timeText:SetText(buildTimeDisplay(rem, dur, st.delay, st.lag, true))
        updateSpark(progress, true)
        if rem <= 0 and t >= st.endTime + 0.15 then
            self:BeginFade(false)
        end
        return
    end

    if st.mode == "fade" then
        local dt = t - st.fadeStart
        if dt < st.fadeHold then
            f:SetAlpha(1)
            return
        end
        local fadeElapsed = dt - st.fadeHold
        if fadeElapsed >= st.fadeDuration then
            f:SetAlpha(1)
            self:ClearState(true)
            return
        end
        local alpha = math.max(0, 1 - (fadeElapsed / math.max(0.01, st.fadeDuration)))
        f:SetAlpha(alpha)
    end
end

function CastBar:OnUpdate()
    local t = nowTime()
    if self.preview.active then
        self:RenderPreview(t)
        return
    end
    if self.state.mode == "idle" then
        if self.frame then self.frame:Hide() end
        stopUpdating()
        return
    end
    self:RenderLive(t)
end

function CastBar:SetPreview(enabled, mode)
    local on = enabled == true
    if on and (not ns.ready or ns.conflict or not ns.Enabled("castbar")) then
        return false
    end
    if on and InCombatLockdown and InCombatLockdown() then
        ns.Print("Exit combat before unlocking the Cast Bar.")
        return false
    end
    if mode and PREVIEW_SPECS[mode] then
        self.preview.mode = mode
    end

    local f = self:EnsureFrame()
    self.preview.active = on
    if on then
        self.preview.startedAt = nowTime()
        self:SyncLayout()
        f:EnableMouse(true)
        f:SetAlpha(1)
        f:Show()
        self.previewOverlay:Show()
        updatePreviewHint()
        self:RenderPreview(nowTime())
        ensureUpdating()
    else
        f:EnableMouse(false)
        if self.previewOverlay:IsShown() then
            self.previewOverlay:Hide()
        end
        setBorderColor(ns.Palette.subtleBorder)
        if self.state.mode == "idle" then
            f:Hide()
            stopUpdating()
        else
            self:RenderLive(nowTime())
        end
    end
    ns:Emit("SETTINGS_CHANGED")
    return true
end

function CastBar:CyclePreviewMode()
    local cur = self.preview.mode
    local nextMode = PREVIEW_MODES[1]
    for i = 1, #PREVIEW_MODES do
        if PREVIEW_MODES[i] == cur then
            nextMode = PREVIEW_MODES[(i % #PREVIEW_MODES) + 1]
            break
        end
    end
    self.preview.mode = nextMode
    self.preview.startedAt = nowTime()
    if not self.preview.active then
        self:SetPreview(true, nextMode)
    else
        updatePreviewHint()
        self:RenderPreview(nowTime())
        ns:Emit("SETTINGS_CHANGED")
    end
    return nextMode
end

function CastBar:Nudge(dx, dy)
    if not ns.db or not ns.db.castbar or not ns.db.ui then return end
    if ns.db.castbar.anchorMode ~= "custom" then
        ns.db.castbar.anchorMode = "custom"
    end
    local pos = ns.db.ui.castbar
    pos.x = (pos.x or 0) + dx
    pos.y = (pos.y or 0) + dy
    self:SyncLayout()
    ns:Emit("SETTINGS_CHANGED")
end

function CastBar:ResetToEditMode()
    if not ns.db or not ns.db.castbar or not ns.db.ui then return end
    ns.db.castbar.anchorMode = "editmode"
    ns.db.castbar.width = DEFAULT_W
    ns.db.castbar.height = DEFAULT_H
    ns.db.castbar.scale = 1.0
    ns.db.ui.castbar = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 150 }
    self:SyncLayout()
    ns:Emit("SETTINGS_CHANGED")
end

function CastBar:HandleGamePad(button)
    if not self.preview.active then return false end
    if InCombatLockdown and InCombatLockdown() then return false end

    local step = self.preview.coarse and 10 or 1
    if button == "PADDUP" then
        self:Nudge(0, step)
        return true
    elseif button == "PADDDOWN" then
        self:Nudge(0, -step)
        return true
    elseif button == "PADDLEFT" then
        self:Nudge(-step, 0)
        return true
    elseif button == "PADDRIGHT" then
        self:Nudge(step, 0)
        return true
    elseif button == "PADLSHOULDER" or button == "PADRSHOULDER" then
        self.preview.coarse = not self.preview.coarse
        updatePreviewHint()
        return true
    elseif button == "PAD1" then
        self:CyclePreviewMode()
        return true
    elseif button == "PAD3" then
        self:ResetToEditMode()
        return true
    elseif button == "PAD2" then
        self:SetPreview(false)
        return true
    end
    return false
end

function CastBar:Describe()
    if not ns.Enabled("castbar") then
        return "Paused (Blizzard default castbar active)"
    end
    local c = cfg()
    local anchor = (c and c.anchorMode == "custom") and "Custom position" or "Following Edit Mode"
    local lag = Latency.FormatMS(Latency.lastLag) or "0ms"
    local snap = Crafting:Snapshot()
    local craftStr = snap and string.format(" · Crafting %d/%d", snap.current, snap.total) or ""
    return string.format("Active · %s · Last lag %s%s", anchor, lag, craftStr)
end

function CastBar:Enable()
    self:EnsureFrame()
    self:HookBlizzard()
    Crafting:InstallHooks()
    self:SyncLayout()
    self:ApplyBlizzardSuppression()
    -- Pick up any cast already in progress (e.g. after /reload)
    if readUnitCastInfo(false) then
        self:StartCast(false)
    elseif readUnitCastInfo(true) then
        self:StartCast(true)
    end
end

function CastBar:Disable()
    self:SetPreview(false)
    Crafting:Cancel()
    Latency:Reset()
    self:ClearState(true)
    self:ApplyBlizzardSuppression()
end

-- === Event Listener ===

local events = CreateFrame("Frame")
for _, ev in ipairs({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
    "UNIT_SPELLCAST_SENT",
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_CHANNEL_STOP",
}) do
    events:RegisterEvent(ev)
end

events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if not ns.ready or ns.conflict then return end

    if event == "PLAYER_REGEN_DISABLED" then
        if CastBar.preview.active then
            CastBar:SetPreview(false)
        end
        return
    end

    if not ns.Enabled("castbar") then return end

    if event == "PLAYER_ENTERING_WORLD" then
        CastBar:HookBlizzard()
        CastBar:SyncLayout()
        CastBar:ApplyBlizzardSuppression()
        return
    end

    if ns.IsSecret(arg1) or arg1 ~= "player" then return end

    if event == "UNIT_SPELLCAST_SENT" then
        -- (unit, target, castGUID, spellID)
        Latency:OnSpellSent(nowTime(), arg3)
    elseif event == "UNIT_SPELLCAST_START" then
        -- (unit, castGUID, spellID)
        CastBar:StartCast(false, arg2, arg3)
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        CastBar:StartCast(true, arg2, arg3)
    elseif event == "UNIT_SPELLCAST_DELAYED" then
        CastBar:HandleDelayed(false)
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        CastBar:HandleDelayed(true)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- (unit, castGUID, spellID)
        if CastBar.state.mode == "craft" then
            local continuing = Crafting:OnCastSucceeded(CastBar.state.name, arg3, nowTime())
            if continuing then
                CastBar:RenderLive(nowTime())
                return
            end
            CastBar:BeginFade(false)
        elseif CastBar.state.mode == "cast" then
            local guidMatch = (not CastBar.state.castGUID) or ns.IsSecret(arg2) or (CastBar.state.castGUID == arg2)
            if guidMatch then
                CastBar:BeginFade(false)
            end
        end
    elseif event == "UNIT_SPELLCAST_STOP" then
        if CastBar.state.mode == "craft" then
            -- Stay live while Crafting is in its inter-craft grace window
            if Crafting:IsActive(nowTime()) then
                CastBar:RenderLive(nowTime())
                return
            end
            CastBar:BeginFade(false)
        elseif CastBar.state.mode == "cast" then
            local guidMatch = (not CastBar.state.castGUID) or ns.IsSecret(arg2) or (CastBar.state.castGUID == arg2)
            if guidMatch then
                CastBar:BeginFade(false)
            end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if CastBar.state.mode == "channel" then
            CastBar:BeginFade(false)
        end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        local wasCraft = Crafting:OnCastAborted()
        if wasCraft or CastBar.state.mode == "cast" or CastBar.state.mode == "channel" or CastBar.state.mode == "craft" then
            CastBar:BeginFade(true, "Interrupted")
        end
    elseif event == "UNIT_SPELLCAST_FAILED" then
        if CastBar.state.mode == "cast" or CastBar.state.mode == "craft" then
            local guidMatch = (not CastBar.state.castGUID) or ns.IsSecret(arg2) or (CastBar.state.castGUID == arg2)
            if guidMatch then
                Crafting:OnCastAborted()
                CastBar:BeginFade(true, "Failed")
            end
        end
    end
end)
