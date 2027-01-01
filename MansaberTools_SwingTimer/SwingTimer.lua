local ns = MansaberTools

ns.SwingTimer = ns.SwingTimer or {}
local ST = ns.SwingTimer
local Tracker = ST.Tracker

local DEFAULT_W = 208
local DEFAULT_H = 14
local BAR_GAP = 2
local FADE_DURATION = 0.35
local OOC_ALWAYS_ALPHA = 0.35
local PREVIEW_MODES = { "melee_queue", "dual_wield", "hunter_clip", "out_of_range" }

local COLORS = {
    mainhand = { 0.30, 0.56, 0.86, 1.0 },
    offhand = { 0.24, 0.44, 0.68, 1.0 },
    queued = { 0.92, 0.70, 0.18, 1.0 },
    autoshot = { 0.86, 0.90, 0.96, 1.0 },
    wand = { 0.52, 0.44, 0.88, 1.0 },
    ranged = { 0.72, 0.82, 0.94, 1.0 },
    clip = { 0.88, 0.18, 0.18, 0.76 },
    outOfRange = { 0.72, 0.24, 0.24, 0.85 },
    readyDim = { 0.38, 0.48, 0.62, 0.75 },
}

local PREVIEW_SPECS = {
    melee_queue = {
        label = "2H + Heroic Strike",
        bars = {
            {
                hand = "mainhand",
                duration = 3.2,
                queued = "Heroic Strike",
                outOfRange = false,
                clip = 0,
                color = COLORS.queued,
            },
        },
    },
    dual_wield = {
        label = "Dual Wield (MH + OH)",
        bars = {
            {
                hand = "mainhand",
                duration = 2.6,
                offset = 0.0,
                color = COLORS.mainhand,
            },
            {
                hand = "offhand",
                duration = 1.8,
                offset = 0.7,
                color = COLORS.offhand,
            },
        },
    },
    hunter_clip = {
        label = "Hunter Auto Shot",
        bars = {
            {
                hand = "ranged",
                rangedKind = "autoshot",
                duration = 2.8,
                clip = 0.5,
                color = COLORS.autoshot,
            },
        },
    },
    out_of_range = {
        label = "Melee Out of Range",
        bars = {
            {
                hand = "mainhand",
                duration = 2.4,
                outOfRange = true,
                color = COLORS.outOfRange,
            },
        },
    },
}

ST.preview = {
    active = false,
    mode = "melee_queue",
    coarse = false,
    startedAt = 0,
}

ST.fade = {
    active = false,
    startedAt = 0,
    fromAlpha = 1.0,
}

ST._editModeHooked = false
ST._castBarHooked = false

local function nowTime()
    return (GetTime and GetTime()) or 0
end

local function cfg()
    return ns.db and ns.db.swingtimer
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

local function getCastBarAnchor()
    if ns.IsLoaded("castbar") and ns.Enabled("castbar") and ns.CastBar and ns.CastBar.frame then
        return ns.CastBar.frame, "castbar"
    end
    local blizz = getBlizzardCastBar()
    if blizz then
        return blizz, "blizz_castbar"
    end
    return nil, "none"
end

function ST.FormatSeconds(sec)
    if type(sec) ~= "number" or sec < 0 then sec = 0 end
    return string.format("%.1f", sec)
end

local function updatePreviewHint()
    if not ST.previewOverlay or not ST.previewOverlay.hint then return end
    local spec = PREVIEW_SPECS[ST.preview.mode] or PREVIEW_SPECS.melee_queue
    local step = ST.preview.coarse and "10px" or "1px"
    ST.previewOverlay.hint:SetText(string.format(
        "|cffffd147%s|r · Drag or D-Pad (%s) · A:Cycle · LB/RB:Step · X:Reset · B:Lock",
        spec.label, step
    ))
end

local function saveCustomPosition(frame)
    if not frame or not ns.db or not ns.db.ui or not ns.db.swingtimer then return end
    local point, _, relPoint, x, y = frame:GetPoint()
    if type(point) == "string" and type(relPoint) == "string" and type(x) == "number" and type(y) == "number" then
        ns.db.swingtimer.anchorMode = "custom"
        ns.db.ui.swingtimer = {
            point = point,
            relativePoint = relPoint,
            x = math.floor(x + 0.5),
            y = math.floor(y + 0.5),
        }
        ns:Emit("SETTINGS_CHANGED")
    end
end

local function createBarRow(parent)
    local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    holder:SetSize(DEFAULT_W, DEFAULT_H)
    holder:SetBackdrop(ns.Backdrop.flat)
    holder:SetBackdropColor(ns.Palette.bg[1], ns.Palette.bg[2], ns.Palette.bg[3], ns.Palette.bg[4])

    local border = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    border:SetAllPoints(holder)
    border:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    border:SetBackdropBorderColor(
        ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2],
        ns.Palette.subtleBorder[3], ns.Palette.subtleBorder[4]
    )
    holder.border = border

    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)

    local barBg = bar:CreateTexture(nil, "BACKGROUND")
    barBg:SetAllPoints(bar)
    barBg:SetColorTexture(0.04, 0.07, 0.13, 0.92)
    bar.bg = barBg

    local clipTex = bar:CreateTexture(nil, "OVERLAY")
    clipTex:SetColorTexture(COLORS.clip[1], COLORS.clip[2], COLORS.clip[3], COLORS.clip[4])
    clipTex:Hide()
    bar.clip = clipTex

    local textLayer = CreateFrame("Frame", nil, bar)
    textLayer:SetAllPoints(bar)
    textLayer:SetFrameLevel(bar:GetFrameLevel() + 2)

    local spark = textLayer:CreateTexture(nil, "ARTWORK")
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(12, DEFAULT_H * 1.65)
    spark:Hide()
    holder.spark = spark

    local rightText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightText:SetPoint("RIGHT", textLayer, "RIGHT", -4, 0)
    rightText:SetJustifyH("RIGHT")
    rightText:SetWordWrap(false)
    holder.rightText = rightText

    local leftText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    leftText:SetPoint("LEFT", textLayer, "LEFT", 4, 0)
    leftText:SetPoint("RIGHT", rightText, "LEFT", -6, 0)
    leftText:SetJustifyH("LEFT")
    leftText:SetWordWrap(false)
    holder.leftText = leftText

    holder.bar = bar
    holder:Hide()
    return holder
end

function ST:EnsureFrame()
    if self.frame then return self.frame end

    local f = CreateFrame("Frame", "MansaberToolsSwingTimerFrame", UIParent)
    f:SetSize(DEFAULT_W, DEFAULT_H)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame)
        if not ST.preview.active then return end
        if InCombatLockdown and InCombatLockdown() then return end
        selfFrame:StartMoving()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        saveCustomPosition(selfFrame)
        ST:SyncLayout()
    end)

    self.rows = {
        createBarRow(f),
        createBarRow(f),
        createBarRow(f),
    }

    f:Hide()
    self.frame = f

    -- Dedicated Unlock/Preview overlay tracked by ns.Controller ONLY when preview is active.
    -- Keeping the HUD bars untracked prevents combat swings from stealing gamepad input.
    local overlay = CreateFrame("Frame", "MansaberToolsSwingTimerPreviewOverlay", f)
    overlay:SetAllPoints(f)
    local hint = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOM", overlay, "TOP", 0, 5)
    hint:SetJustifyH("CENTER")
    overlay.hint = hint
    overlay:SetScript("OnHide", function()
        if ST.preview.active then
            ST:SetPreview(false)
        end
    end)
    overlay:Hide()
    self.previewOverlay = overlay

    if ns.Controller then
        ns.Controller:TrackWindow(overlay)
    end

    self:HookAnchors()
    self:SyncLayout()
    return f
end

function ST:HookAnchors()
    if not self._editModeHooked then
        self._editModeHooked = true
        local em = _G.EditModeManagerFrame
        if em and em.HookScript then
            pcall(em.HookScript, em, "OnShow", function()
                ST:OnEditModeChanged(true)
            end)
            pcall(em.HookScript, em, "OnHide", function()
                ST:OnEditModeChanged(false)
            end)
        end
        local reg = _G.EventRegistry
        if reg and reg.RegisterCallback then
            pcall(reg.RegisterCallback, reg, "EditMode.Enter", function()
                ST:OnEditModeChanged(true)
            end, ST)
            pcall(reg.RegisterCallback, reg, "EditMode.Exit", function()
                ST:OnEditModeChanged(false)
            end, ST)
        end
    end

    if not self._castBarHooked and ns.CastBar and hooksecurefunc and type(ns.CastBar.SyncLayout) == "function" then
        self._castBarHooked = true
        pcall(hooksecurefunc, ns.CastBar, "SyncLayout", function()
            if ns.Enabled("swingtimer") then
                ST:SyncLayout()
            end
        end)
    end
end

function ST:OnEditModeChanged(entering)
    if entering then
        if self.preview.active then
            self:SetPreview(false)
        end
        if self.frame then self.frame:Hide() end
    else
        self:SyncLayout()
        if ns.Enabled("swingtimer") then
            self:RefreshVisibility(nowTime())
        end
    end
end

local function ensureUpdating()
    local f = ST.frame
    if not f then return end
    f:SetScript("OnUpdate", function()
        ST:OnUpdate()
    end)
end

local function stopUpdating()
    if ST.frame then
        ST.frame:SetScript("OnUpdate", nil)
    end
end

local function resolveWidthAndScale()
    local c = cfg()
    local anchorMode = (c and c.anchorMode) or "custom"
    local width = (c and c.width) or DEFAULT_W
    local scale = (c and c.scale) or 1.0

    if anchorMode == "below_castbar" or anchorMode == "above_castbar" then
        local target, kind = getCastBarAnchor()
        local hasRect = true
        if target and target.GetCenter then
            local ok, cx, cy = pcall(target.GetCenter, target)
            if not ok or cx == nil or cy == nil then
                hasRect = false
            end
        end
        if target and hasRect then
            local tw = target.GetWidth and target:GetWidth()
            if not ns.IsSecret(tw) and type(tw) == "number" and tw >= 120 and tw <= 460 then
                width = tw
            else
                width = DEFAULT_W
            end
            if target.GetScale then
                local ok, s = pcall(target.GetScale, target)
                if ok and not ns.IsSecret(s) and type(s) == "number" and s > 0.2 and s < 4 then
                    scale = s
                else
                    scale = 1.0
                end
            else
                scale = 1.0
            end
            return width, scale, target, kind
        end
    end

    return width, scale, nil, "custom"
end

function ST:SyncLayout(visibleCount)
    local f = self.frame
    if not f then return end
    local c = cfg()
    local barH = (c and c.barHeight) or DEFAULT_H
    local gap = (c and c.anchorGap) or 4
    local anchorMode = (c and c.anchorMode) or "custom"
    local count = math.max(1, visibleCount or self._lastRowCount or 1)

    local width, scale, anchorFrame = resolveWidthAndScale()
    local totalH = (count * barH) + ((count - 1) * BAR_GAP)

    f:SetSize(width, totalH)
    f:SetScale(scale)
    f:ClearAllPoints()

    if anchorFrame and anchorMode == "below_castbar" then
        f:SetPoint("TOP", anchorFrame, "BOTTOM", 0, -gap)
    elseif anchorFrame and anchorMode == "above_castbar" then
        f:SetPoint("BOTTOM", anchorFrame, "TOP", 0, gap)
    else
        local pos = ns.db and ns.db.ui and ns.db.ui.swingtimer
        if pos then
            f:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
        else
            f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
    end

    for i = 1, #self.rows do
        local row = self.rows[i]
        row:SetSize(width, barH)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -((i - 1) * (barH + BAR_GAP)))
        row.spark:SetSize(12, barH * 1.65)
    end
end

local function applyRowVisuals(row, spec, width)
    local c = cfg()
    local drain = (c and c.barDirection == "drain")
    local showText = not c or c.showText ~= false
    local showSpeed = c and c.showSpeed == true
    local showSpark = not c or c.showSpark ~= false
    local showClip = not c or c.showClipZone ~= false

    local rawProgress = math.max(0, math.min(1, spec.progress or 0))
    local barVal = drain and (1 - rawProgress) or rawProgress

    local col = spec.color or COLORS.mainhand
    row.bar:SetStatusBarColor(col[1], col[2], col[3], col[4] or 1)
    row.bar:SetValue(barVal)

    local borderCol = spec.borderColor or ns.Palette.subtleBorder
    row.border:SetBackdropBorderColor(borderCol[1], borderCol[2], borderCol[3], borderCol[4] or 1)

    local barWidth = row.bar:GetWidth()
    if type(barWidth) ~= "number" or barWidth <= 0 then
        barWidth = math.max(10, (width or DEFAULT_W) - 2)
    end

    -- Hunter Auto Shot red clip zone at the finish end of the swing
    if showClip and spec.clipDuration and spec.clipDuration > 0 and spec.duration and spec.duration > 0 then
        local frac = math.max(0, math.min(0.5, spec.clipDuration / spec.duration))
        local clipW = math.max(1, barWidth * frac)
        row.bar.clip:ClearAllPoints()
        if drain then
            row.bar.clip:SetPoint("TOPLEFT", row.bar, "TOPLEFT", 0, 0)
            row.bar.clip:SetPoint("BOTTOMLEFT", row.bar, "BOTTOMLEFT", 0, 0)
        else
            row.bar.clip:SetPoint("TOPRIGHT", row.bar, "TOPRIGHT", 0, 0)
            row.bar.clip:SetPoint("BOTTOMRIGHT", row.bar, "BOTTOMRIGHT", 0, 0)
        end
        row.bar.clip:SetWidth(clipW)
        row.bar.clip:Show()
    else
        row.bar.clip:Hide()
    end

    if showSpark and spec.active then
        row.spark:ClearAllPoints()
        row.spark:SetPoint("CENTER", row.bar, "LEFT", barWidth * barVal, 0)
        row.spark:Show()
    else
        row.spark:Hide()
    end

    if showText then
        local left = spec.leftLabel or ""
        if showSpeed and spec.speed and spec.speed > 0 then
            left = left ~= "" and string.format("%s (%.1fs)", left, spec.speed) or string.format("%.1fs", spec.speed)
        end
        row.leftText:SetText(left)
        row.leftText:Show()

        local right = ""
        if spec.active then
            right = ST.FormatSeconds(spec.remaining)
        elseif spec.outOfRange then
            right = "OOR"
        elseif spec.speed and spec.speed > 0 then
            right = "Ready"
        end
        row.rightText:SetText(right)
        row.rightText:Show()
    else
        row.leftText:Hide()
        row.rightText:Hide()
    end

    row:Show()
end

local function buildLiveBarSpecs(t)
    local c = cfg()
    local showMH = not c or c.showMainHand ~= false
    local showOH = not c or c.showOffHand ~= false
    local showRanged = not c or c.showRanged ~= false
    local separateRanged = c and c.separateRanged == true
    local showQueued = not c or c.showQueued ~= false
    local showOOR = not c or c.showOutOfRange ~= false

    local st = Tracker.state
    local mh = Tracker:GetHandProgress("mainhand", t)
    local oh = Tracker:GetHandProgress("offhand", t)
    local rg = Tracker:GetHandProgress("ranged", t)

    local specs = {}

    local function makeMeleeSpec(handKey, prog)
        local isMH = (handKey == "mainhand")
        local oor = showOOR and st.outOfRange and st.autoAttacking
        local queued = isMH and showQueued and st.queuedAbility
        local label = queued or (isMH and "MH" or "OH")
        local color
        if oor then
            color = COLORS.outOfRange
        elseif queued then
            color = COLORS.queued
        elseif not prog.active then
            color = COLORS.readyDim
        else
            color = isMH and COLORS.mainhand or COLORS.offhand
        end
        return {
            hand = handKey,
            active = prog.active,
            progress = prog.progress,
            remaining = prog.remaining,
            duration = prog.duration,
            speed = prog.speed,
            leftLabel = label,
            color = color,
            outOfRange = oor,
            clipDuration = 0,
        }
    end

    local function makeRangedSpec(prog)
        local kind = st.rangedKind
        local label = kind == "autoshot" and "Auto Shot"
            or kind == "wand" and "Wand"
            or "Ranged"
        local color = kind == "autoshot" and COLORS.autoshot
            or kind == "wand" and COLORS.wand
            or COLORS.ranged
        if not prog.active then
            color = COLORS.readyDim
        end
        return {
            hand = "ranged",
            active = prog.active,
            progress = prog.progress,
            remaining = prog.remaining,
            duration = prog.duration,
            speed = prog.speed,
            leftLabel = label,
            color = color,
            outOfRange = false,
            clipDuration = Tracker:GetClipDuration(),
        }
    end

    local useRangedPrimary = (not separateRanged) and showRanged and (
        (not showMH)
        or (st.lastSwingGroup == "ranged" and (rg.active or st.autoShooting or not mh.active))
    )

    if useRangedPrimary then
        specs[#specs + 1] = makeRangedSpec(rg)
    else
        if showMH then
            specs[#specs + 1] = makeMeleeSpec("mainhand", mh)
        end
        if showOH and (st.dualWielding or oh.active) then
            specs[#specs + 1] = makeMeleeSpec("offhand", oh)
        end
        if separateRanged and showRanged and (rg.active or st.autoShooting or rg.speed > 0) then
            specs[#specs + 1] = makeRangedSpec(rg)
        end
    end

    return specs
end

function ST:RenderPreview(t)
    local f = self.frame
    if not f then return end
    local spec = PREVIEW_SPECS[self.preview.mode] or PREVIEW_SPECS.melee_queue
    local bars = spec.bars
    local count = #bars

    if self._lastRowCount ~= count then
        self._lastRowCount = count
        self:SyncLayout(count)
    end

    local width = f:GetWidth() or DEFAULT_W
    for i = 1, #self.rows do
        local row = self.rows[i]
        local b = bars[i]
        if b then
            local cycle = b.duration + 0.4
            local dt = ((t - self.preview.startedAt) + (b.offset or 0)) % cycle
            local active = dt < b.duration
            local clamped = math.min(b.duration, dt)
            local rem = math.max(0, b.duration - clamped)
            local progress = b.duration > 0 and (clamped / b.duration) or 1
            local label
            if b.queued then
                label = b.queued
            elseif b.hand == "offhand" then
                label = "OH"
            elseif b.hand == "ranged" then
                label = (b.rangedKind == "autoshot") and "Auto Shot" or "Wand"
            else
                label = "MH"
            end
            applyRowVisuals(row, {
                active = active,
                progress = progress,
                remaining = rem,
                duration = b.duration,
                speed = b.duration,
                leftLabel = label,
                color = b.color,
                borderColor = ns.Palette.accent,
                outOfRange = b.outOfRange == true,
                clipDuration = b.clip or 0,
            }, width)
        else
            row:Hide()
        end
    end
end

function ST:RenderLive(t)
    local f = self.frame
    if not f then return end

    Tracker:Tick(t)
    local shouldShow, isActive = Tracker:ShouldShowBars(t)

    if not shouldShow then
        if not self.fade.active and f:IsShown() then
            self.fade.active = true
            self.fade.startedAt = t
            self.fade.fromAlpha = f:GetAlpha() or 1.0
        end
        if self.fade.active then
            local elapsed = t - self.fade.startedAt
            if elapsed >= FADE_DURATION then
                self.fade.active = false
                f:SetAlpha(1)
                f:Hide()
                stopUpdating()
                return
            end
            local alpha = math.max(0, self.fade.fromAlpha * (1 - (elapsed / FADE_DURATION)))
            f:SetAlpha(alpha)
        else
            f:Hide()
            stopUpdating()
            return
        end
    else
        self.fade.active = false
        local targetAlpha = isActive and 1.0 or OOC_ALWAYS_ALPHA
        f:SetAlpha(targetAlpha)
        if not isEditModeOpen() and not f:IsShown() then
            f:Show()
        end
    end

    local specs = buildLiveBarSpecs(t)
    local count = #specs
    if count == 0 then
        f:Hide()
        stopUpdating()
        return
    end

    if self._lastRowCount ~= count then
        self._lastRowCount = count
        self:SyncLayout(count)
    end

    local width = f:GetWidth() or DEFAULT_W
    for i = 1, #self.rows do
        local row = self.rows[i]
        if specs[i] then
            applyRowVisuals(row, specs[i], width)
        else
            row:Hide()
        end
    end

    -- Keep OnUpdate running only while actively ticking, fading, or in preview
    if Tracker:AnyHandTicking(t) or self.fade.active then
        ensureUpdating()
    else
        stopUpdating()
    end
end

function ST:RefreshVisibility(t)
    if not ns.ready or ns.conflict or not ns.Enabled("swingtimer") then
        if self.frame then
            self.frame:Hide()
            stopUpdating()
        end
        return
    end
    self:EnsureFrame()
    if self.preview.active then
        self:RenderPreview(t or nowTime())
        return
    end
    self:RenderLive(t or nowTime())
end

function ST:OnUpdate()
    local t = nowTime()
    if self.preview.active then
        self:RenderPreview(t)
        return
    end
    if not ns.Enabled("swingtimer") then
        if self.frame then self.frame:Hide() end
        stopUpdating()
        return
    end
    self:RenderLive(t)
end

function ST:SetPreview(enabled, mode)
    local on = enabled == true
    if on and (not ns.ready or ns.conflict or not ns.Enabled("swingtimer")) then
        return false
    end
    if on and InCombatLockdown and InCombatLockdown() then
        ns.Print("Exit combat before unlocking the Swing Timer.")
        return false
    end
    if mode and PREVIEW_SPECS[mode] then
        self.preview.mode = mode
    end

    local f = self:EnsureFrame()
    self.preview.active = on
    self.fade.active = false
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
        self._lastRowCount = nil
        self:RefreshVisibility(nowTime())
    end
    ns:Emit("SETTINGS_CHANGED")
    return true
end

function ST:CyclePreviewMode()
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

function ST:Nudge(dx, dy)
    if not ns.db or not ns.db.swingtimer or not ns.db.ui then return end
    if ns.db.swingtimer.anchorMode ~= "custom" then
        ns.db.swingtimer.anchorMode = "custom"
    end
    local pos = ns.db.ui.swingtimer
    pos.x = (pos.x or 0) + dx
    pos.y = (pos.y or 0) + dy
    self:SyncLayout()
    ns:Emit("SETTINGS_CHANGED")
end

function ST:ResetLayout()
    if not ns.db or not ns.db.swingtimer or not ns.db.ui then return end
    ns.db.swingtimer.anchorMode = "custom"
    ns.db.swingtimer.width = DEFAULT_W
    ns.db.swingtimer.barHeight = DEFAULT_H
    ns.db.swingtimer.anchorGap = 4
    ns.db.swingtimer.scale = 1.0
    ns.db.ui.swingtimer = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
    self:SyncLayout()
    ns:Emit("SETTINGS_CHANGED")
end

function ST:HandleGamePad(button)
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
        self:ResetLayout()
        return true
    elseif button == "PAD2" then
        self:SetPreview(false)
        return true
    end
    return false
end

function ST:Describe()
    if not ns.Enabled("swingtimer") then
        return "Paused (opt-in via Suite & Addons or /mansaber swing on)"
    end
    local c = cfg()
    local anchor = (c and c.anchorMode == "below_castbar") and "Below Cast Bar"
        or (c and c.anchorMode == "above_castbar") and "Above Cast Bar"
        or "Custom position"
    local vis = (c and c.visibilityMode == "always") and "Always"
        or (c and c.visibilityMode == "swinging_only") and "Swinging only"
        or "Combat & Active"
    local mh = Tracker.hands.mainhand.speed
    local oh = Tracker.hands.offhand.speed
    local speedStr = mh and mh > 0
        and (oh and oh > 0 and string.format(" · %.1fs / %.1fs", mh, oh) or string.format(" · %.1fs", mh))
        or ""
    return string.format("Active · %s · %s%s", anchor, vis, speedStr)
end

function ST:Enable()
    self:EnsureFrame()
    self:HookAnchors()
    Tracker:Reset()
    Tracker:SetRangeCheckEnabled(true)
    self:SyncLayout()
    self:RefreshVisibility(nowTime())
end

function ST:Disable()
    self:SetPreview(false)
    self.fade.active = false
    Tracker:SetRangeCheckEnabled(false)
    Tracker:Reset()
    if self.frame then
        self.frame:Hide()
        stopUpdating()
    end
end

-- === Event Listener ===

local events = CreateFrame("Frame")
local function registerEventSafe(ev)
    pcall(events.RegisterEvent, events, ev)
end

for _, ev in ipairs({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_ENTER_COMBAT",
    "PLAYER_LEAVE_COMBAT",
    "START_AUTOREPEAT_SPELL",
    "STOP_AUTOREPEAT_SPELL",
    "PLAYER_SWING",
    "PLAYER_SWING_RANGE_UPDATE",
    "UNIT_ATTACK_SPEED",
    "UNIT_COMBAT",
    "CURRENT_SPELL_CAST_CHANGED",
    "UNIT_SPELLCAST_SENT",
    "UNIT_SPELLCAST_SUCCEEDED",
    "PLAYER_EQUIPMENT_CHANGED",
    "UPDATE_SHAPESHIFT_FORM",
}) do
    registerEventSafe(ev)
end

events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if not ns.ready or ns.conflict then return end

    if event == "PLAYER_REGEN_DISABLED" then
        if ST.preview.active then
            ST:SetPreview(false)
        end
        if ns.Enabled("swingtimer") then
            Tracker:OnCombatChanged(true, nowTime())
            ST:RefreshVisibility(nowTime())
        end
        return
    end

    if not ns.Enabled("swingtimer") then return end

    local t = nowTime()
    if event == "PLAYER_ENTERING_WORLD" then
        ST:HookAnchors()
        Tracker:RefreshSpeeds(t)
        ST:SyncLayout()
        ST:RefreshVisibility(t)
    elseif event == "PLAYER_REGEN_ENABLED" then
        Tracker:OnCombatChanged(false, t)
        ST:RefreshVisibility(t)
    elseif event == "PLAYER_ENTER_COMBAT" then
        Tracker:OnAutoAttackChanged(true)
        ST:RefreshVisibility(t)
    elseif event == "PLAYER_LEAVE_COMBAT" then
        Tracker:OnAutoAttackChanged(false)
        ST:RefreshVisibility(t)
    elseif event == "START_AUTOREPEAT_SPELL" then
        Tracker:OnAutoShootChanged(true)
        ST:RefreshVisibility(t)
    elseif event == "STOP_AUTOREPEAT_SPELL" then
        Tracker:OnAutoShootChanged(false)
        ST:RefreshVisibility(t)
    elseif event == "PLAYER_SWING" then
        if Tracker:OnPlayerSwing(arg1, arg2, t) then
            ST:RefreshVisibility(t)
        end
    elseif event == "PLAYER_SWING_RANGE_UPDATE" then
        if Tracker:OnRangeUpdate(arg1, arg2, t) then
            ST:RefreshVisibility(t)
        end
    elseif event == "UNIT_ATTACK_SPEED" then
        if arg1 == nil or (not ns.IsSecret(arg1) and arg1 == "player") then
            Tracker:RefreshSpeeds(t)
            ST:RefreshVisibility(t)
        end
    elseif event == "UNIT_COMBAT" then
        if Tracker:OnUnitCombat(arg1, arg2, t) then
            ST:RefreshVisibility(t)
        end
    elseif event == "CURRENT_SPELL_CAST_CHANGED" then
        Tracker:RefreshQueuedAbility()
        ST:RefreshVisibility(t)
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- (unit, target, castGUID, spellID)
        if Tracker:OnSpellSent(arg1, arg4, t) then
            ST:RefreshVisibility(t)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- (unit, castGUID, spellID)
        if Tracker:OnSpellSucceeded(arg1, arg3, t) then
            ST:RefreshVisibility(t)
        end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UPDATE_SHAPESHIFT_FORM" then
        Tracker:RefreshSpeeds(t)
        ST:RefreshVisibility(t)
    end
end)

ns:On("SETTINGS_CHANGED", function()
    if ns.Enabled("swingtimer") and ST.frame then
        ST:SyncLayout()
    end
end)
