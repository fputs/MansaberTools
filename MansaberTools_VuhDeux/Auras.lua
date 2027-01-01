local ns = MansaberTools

ns.VuhDeux = ns.VuhDeux or {}
local Auras = {}
ns.VuhDeux.Auras = Auras

local Spells = ns.VuhDeux.Spells

-- Secret-safe aura list query using Forever 16001 / Midnight 12.0 C_UnitAuras APIs.
function Auras.Fetch(unit, filter, maxCount)
    local out = {}
    if not unit or not C_UnitAuras then
        return out
    end
    local limit = maxCount or 40

    if C_UnitAuras.GetUnitAuras then
        local ok, list = pcall(C_UnitAuras.GetUnitAuras, unit, filter, limit)
        if ok and type(list) == "table" and not ns.IsSecret(list) then
            for i = 1, #list do
                local aura = list[i]
                if aura ~= nil and not ns.IsSecret(aura) then
                    out[#out + 1] = aura
                    if #out >= limit then break end
                end
            end
            if #out > 0 then
                return out
            end
        end
    end

    if C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if not ok or aura == nil then
                break
            end
            if not ns.IsSecret(aura) then
                out[#out + 1] = aura
                if #out >= limit then break end
            end
        end
    end

    return out
end

-- Scale native Cooldown countdown numbers proportionally to the aura icon size
-- so they never overtake compact 14-24px HoT/debuff/defensive icons.
function Auras.StyleCooldownFont(iconFrame)
    local cd = iconFrame and iconFrame.cooldown
    if not cd or not cd.GetRegions then return end
    local iconSize = iconFrame._iconSize or (iconFrame.GetWidth and iconFrame:GetWidth()) or 16
    local fontSize = math.max(8, math.min(13, math.floor(iconSize * 0.52)))
    if cd._styledFontSize == fontSize then return end
    local regions = { cd:GetRegions() }
    local styled = false
    for i = 1, #regions do
        local reg = regions[i]
        if reg and reg.GetObjectType and reg:GetObjectType() == "FontString" and reg.SetFont then
            local curFont = reg.GetFont and reg:GetFont()
            local fontPath = (type(curFont) == "string" and curFont ~= "") and curFont
                or (_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
            pcall(reg.SetFont, reg, fontPath, fontSize, "OUTLINE")
            styled = true
        end
    end
    if styled then
        cd._styledFontSize = fontSize
    end
end

-- Configure a native Cooldown widget with spinning wheel + optional countdown numbers to 0.
-- Uses Midnight/Forever secret-safe DurationObject path first, with non-secret fallback.
function Auras.ApplyCooldown(iconFrame, unit, aura, showCountdown)
    local cd = iconFrame and iconFrame.cooldown
    if not cd then return end

    local hideNums = (showCountdown == false)
    cd.noCooldownCount = hideNums
    if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetReverse then cd:SetReverse(true) end
    if cd.SetHideCountdownNumbers then
        cd:SetHideCountdownNumbers(hideNums)
    end
    if not hideNums then
        Auras.StyleCooldownFont(iconFrame)
    end

    -- Path 1: Secret-safe DurationObject (works in combat under Forever 16001 / Midnight 12.0)
    if unit and aura and aura.auraInstanceID ~= nil
        and C_UnitAuras and C_UnitAuras.GetAuraDuration
        and cd.SetCooldownFromDurationObject then
        local okDur, durObj = pcall(C_UnitAuras.GetAuraDuration, unit, aura.auraInstanceID)
        if okDur and durObj ~= nil then
            local okSet = pcall(cd.SetCooldownFromDurationObject, cd, durObj)
            if okSet then
                cd:Show()
                return
            end
        end
    end

    -- Path 2: Non-secret numeric duration + expirationTime fallback
    local dur = aura and aura.duration
    local exp = aura and aura.expirationTime
    if dur ~= nil and exp ~= nil
        and not ns.IsSecret(dur) and not ns.IsSecret(exp)
        and type(dur) == "number" and type(exp) == "number"
        and dur > 0 and exp > 0 then
        if cd.SetCooldown then
            cd:SetCooldown(exp - dur, dur)
        end
        cd:Show()
        return
    end

    if cd.Clear then cd:Clear() end
    cd:Hide()
end

function Auras.ApplyStacks(iconFrame, unit, aura)
    local countText = iconFrame and iconFrame.count
    if not countText then return end

    -- Path 1: Secret-safe display string (safe to pass directly into FontString:SetText)
    if unit and aura and aura.auraInstanceID ~= nil
        and C_UnitAuras and C_UnitAuras.GetAuraApplicationDisplayCount then
        local ok, txt = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, aura.auraInstanceID, 2, 99)
        if ok and txt ~= nil then
            countText:SetText(txt)
            countText:Show()
            return
        end
    end

    -- Path 2: Non-secret numeric stack count
    local apps = aura and aura.applications
    if apps ~= nil and not ns.IsSecret(apps) and type(apps) == "number" and apps > 1 then
        countText:SetText(tostring(apps))
        countText:Show()
        return
    end

    countText:SetText("")
    countText:Hide()
end

local cachedDispelCurve = false

local function getDispelColorCurve()
    if cachedDispelCurve ~= false then
        return cachedDispelCurve
    end
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then
        cachedDispelCurve = nil
        return nil
    end
    local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
    if not ok or not curve or not curve.AddPoint then
        cachedDispelCurve = nil
        return nil
    end
    if curve.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then
        pcall(curve.SetType, curve, Enum.LuaCurveType.Step)
    end
    local dt = Enum and Enum.AuraDispelType
    local points = {
        { (dt and dt.None) or 0, Spells.DISPEL_COLORS.none },
        { (dt and dt.Magic) or 1, Spells.DISPEL_COLORS.Magic },
        { (dt and dt.Curse) or 2, Spells.DISPEL_COLORS.Curse },
        { (dt and dt.Disease) or 3, Spells.DISPEL_COLORS.Disease },
        { (dt and dt.Poison) or 4, Spells.DISPEL_COLORS.Poison },
        { (dt and dt.Bleed) or 11, Spells.DISPEL_COLORS.Bleed },
    }
    for i = 1, #points do
        local col = points[i][2]
        local okC, cObj = pcall(CreateColor, col[1], col[2], col[3], 1)
        if okC and cObj then
            pcall(curve.AddPoint, curve, points[i][1], cObj)
        end
    end
    cachedDispelCurve = curve
    return curve
end

function Auras.ApplyDispelColor(iconFrame, unit, aura)
    local r, g, b = 0.85, 0.22, 0.22
    local resolved = false

    -- Try Blizzard's secret-safe dispel type color helper (Midnight / Forever 16001)
    if unit and aura and aura.auraInstanceID ~= nil
        and C_UnitAuras and C_UnitAuras.GetAuraDispelTypeColor then
        local curve = getDispelColorCurve()
        local ok, color
        if curve then
            ok, color = pcall(C_UnitAuras.GetAuraDispelTypeColor, unit, aura.auraInstanceID, curve)
        else
            ok, color = pcall(C_UnitAuras.GetAuraDispelTypeColor, unit, aura.auraInstanceID)
        end
        if ok and color and not ns.IsSecret(color) and type(color) == "table" then
            if color.GetRGB then
                local cr, cg, cb = color:GetRGB()
                if cr ~= nil and cg ~= nil and cb ~= nil then
                    r, g, b = cr, cg, cb
                    resolved = true
                end
            elseif color.r ~= nil and color.g ~= nil and color.b ~= nil then
                r, g, b = color.r, color.g, color.b
                resolved = true
            end
        end
    end

    if not resolved then
        local c = Spells.GetDispelColor(aura and aura.dispelName)
        r, g, b = c[1], c[2], c[3]
    end

    if iconFrame and iconFrame.SetBackdropBorderColor then
        iconFrame:SetBackdropBorderColor(r, g, b, 1)
    end
    return { r, g, b }
end

local function setIconTexture(iconFrame, tex)
    if not iconFrame or not iconFrame.icon then return end
    if tex ~= nil then
        iconFrame.icon:SetTexture(tex)
    else
        iconFrame.icon:SetTexture(134400)
    end
end

local function hideUnused(slots, usedCount)
    if not slots then return end
    for i = (usedCount or 0) + 1, #slots do
        local slot = slots[i]
        if slot then
            if slot.cooldown and slot.cooldown.Clear then slot.cooldown:Clear() end
            slot:Hide()
        end
    end
end

local unitHotMemo = {}       -- [unitKey] = { [auraInstanceID] = "hot" | "nonhot" }
local unitWSMemo = {}        -- [unitKey] = { [auraInstanceID] = true }
local unitGuidCache = {}     -- [unit] = last non-secret GUID (keeps memo keys stable when UnitGUID is secret in combat)
local recentPlayerCast = nil -- { kind = "hot" | "nonhot", selfOnly = boolean, time = number }
local hotDebugLog = {}       -- ring buffer of recent combat/transition UpdateHoTs snapshots
local hotDebugLastSig = {}   -- [unit] = last logged signature to avoid spam
Auras.hotDebugLive = false
Auras._auraContainerAddonLoaded = false
Auras._auraContainerStatus = {}

local function ensureAuraContainerAddon()
    if Auras._auraContainerAddonLoaded then return end
    Auras._auraContainerAddonLoaded = true
    if C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
end

local function styleNativeHoTButton(button, iconSize, showCountdown)
    if not button then return end
    iconSize = iconSize or 16
    local hideNums = (showCountdown == false)

    -- Keep AuraContainer buttons click-through so unit clicks always hit VuhDeux's secure button
    if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
    if button.SetMouseMotionEnabled then pcall(button.SetMouseMotionEnabled, button, false) end
    if button.EnableMouse then pcall(button.EnableMouse, button, false) end
    if button.SetHideTooltipInCombat then pcall(button.SetHideTooltipInCombat, button, true) end
    if button.SetSize then pcall(button.SetSize, button, iconSize, iconSize) end

    if not button._vdStyled then
        button._vdStyled = true

        local bg = button:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(button)
        bg:SetColorTexture(0.28, 0.85, 0.45, 0.95)
        button._vdBorder = bg

        local icon = (button.GetIcon and button:GetIcon()) or nil
        if not icon then
            icon = button:CreateTexture(nil, "ARTWORK")
            if button.SetIcon then
                pcall(button.SetIcon, button, icon)
            end
        end
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
            if icon.SetTexCoord then
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            button._vdIcon = icon
        end

        local cd = (button.GetDurationCooldown and button:GetDurationCooldown()) or nil
        if not cd then
            cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
            if button.SetDurationCooldown then
                pcall(button.SetDurationCooldown, button, cd)
            end
        end
        if cd then
            cd:ClearAllPoints()
            cd:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
            cd:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
            if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
            if cd.SetDrawEdge then cd:SetDrawEdge(false) end
            if cd.SetReverse then cd:SetReverse(true) end
            button._vdCooldown = cd
        end

        local count = (button.GetApplicationCount and button:GetApplicationCount()) or nil
        if not count then
            count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            if button.SetApplicationCount then
                pcall(button.SetApplicationCount, button, count)
            end
        end
        if count then
            count:ClearAllPoints()
            count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, -1)
            button._vdCount = count
        end
    end

    local cd = button._vdCooldown or (button.GetDurationCooldown and button:GetDurationCooldown())
    if cd then
        cd.noCooldownCount = hideNums
        if cd.SetHideCountdownNumbers then
            pcall(cd.SetHideCountdownNumbers, cd, hideNums)
        end
        if not hideNums then
            Auras.StyleCooldownFont({ cooldown = cd, _iconSize = iconSize })
        end
    end
end

function Auras.EnsureHoTContainer(btn, cfg)
    if not btn or not btn.overlay or btn._isPreview then return nil end
    if btn._hotContainer then return btn._hotContainer end
    if btn.__hotContainerUnsupported then return nil end
    if InCombatLockdown and InCombatLockdown() then return nil end

    ensureAuraContainerAddon()

    local ok, ac = pcall(CreateFrame, "AuraContainer", nil, btn.overlay, "CustomAuraContainerTemplate")
    local hasNativeAC = ok and type(ac) == "table"
        and type(rawget(ac, "AddAuraGroup")) == "function"
        and type(rawget(ac, "SetUnit")) == "function"
    if not hasNativeAC then
        btn.__hotContainerUnsupported = true
        Auras._auraContainerStatus.available = false
        Auras._auraContainerStatus.err = ok and "template-missing" or tostring(ac)
        return nil
    end

    Auras._auraContainerStatus.available = true
    if ac.SetMouseClickEnabled then pcall(ac.SetMouseClickEnabled, ac, false) end
    if ac.SetMouseMotionEnabled then pcall(ac.SetMouseMotionEnabled, ac, false) end
    if ac.EnableMouse then pcall(ac.EnableMouse, ac, false) end

    local iconSize = (cfg and cfg.hotIconSize) or 16
    local showCountdown = not cfg or cfg.showHoTCountdown ~= false
    local maxHoTs = math.max(1, math.min(6, (cfg and cfg.maxHoTs) or 4))

    local okGrp, errGrp = pcall(ac.AddAuraGroup, ac, "hots", "HELPFUL|PLAYER", {
        maxFrameCount = maxHoTs,
        initializeFrame = function(auraBtn)
            styleNativeHoTButton(auraBtn, ac._vdIconSize or iconSize, ac._vdShowCountdown ~= false)
        end,
    })
    Auras._auraContainerStatus.addGroup = okGrp and "ok" or tostring(errGrp)
    if not okGrp then
        btn.__hotContainerUnsupported = true
        ac:Hide()
        return nil
    end

    ac._vdIconSize = iconSize
    ac._vdShowCountdown = showCountdown
    btn._hotContainer = ac
    Auras.ConfigureHoTContainer(btn, cfg)
    return ac
end

function Auras.ConfigureHoTContainer(btn, cfg)
    local ac = btn and btn._hotContainer
    if not ac then return end
    local enabled = (cfg and cfg.showHoTs) == true
    local iconSize = (cfg and cfg.hotIconSize) or 16
    local showCountdown = not cfg or cfg.showHoTCountdown ~= false
    local maxHoTs = math.max(1, math.min(6, (cfg and cfg.maxHoTs) or 4))

    ac._vdIconSize = iconSize
    ac._vdShowCountdown = showCountdown

    if not (InCombatLockdown and InCombatLockdown()) then
        if ac.SetAuraGroupFilterString then
            pcall(ac.SetAuraGroupFilterString, ac, "hots", "HELPFUL|PLAYER")
        end
        if ac.SetAuraGroupMaxFrameCount then
            local okM, errM = pcall(ac.SetAuraGroupMaxFrameCount, ac, "hots", maxHoTs)
            Auras._auraContainerStatus.maxCount = okM and tostring(maxHoTs) or tostring(errM)
        end
        if ac.SetAuraGroupCandidateFilters then
            local hotIDs = Spells.BuildHoTSpellIDSet(cfg)
            local okF, errF = pcall(ac.SetAuraGroupCandidateFilters, ac, "hots", { includeSpellIDs = hotIDs })
            Auras._auraContainerStatus.candFilter = okF and "ok" or tostring(errF)
        end
        if ac.SetAuraGroupLayout then
            local okL, errL = pcall(ac.SetAuraGroupLayout, ac, "hots", {
                elementWidth = iconSize,
                elementHeight = iconSize,
                elementSpacing = 2,
                lineSpacing = 2,
            })
            Auras._auraContainerStatus.layout = okL and "ok" or tostring(errL)
        end
        if ac.SetFlowLayoutAnchorPoint then
            pcall(ac.SetFlowLayoutAnchorPoint, ac, "BOTTOMRIGHT")
        end
        if ac.SetFlowLayoutGrowthDirection then
            pcall(ac.SetFlowLayoutGrowthDirection, ac, -1, 1)
        end
        if ac.SetAuraGroupEnabled then
            pcall(ac.SetAuraGroupEnabled, ac, "hots", enabled)
        end
        if ac.SetEnabled then
            pcall(ac.SetEnabled, ac, enabled)
        end

        if ac.GetAuraGroupFrameCount and ac.GetAuraGroupFrame then
            local okC, cnt = pcall(ac.GetAuraGroupFrameCount, ac, "hots")
            if okC and type(cnt) == "number" then
                for i = 1, cnt do
                    local okB, auraBtn = pcall(ac.GetAuraGroupFrame, ac, "hots", i)
                    if okB and auraBtn then
                        styleNativeHoTButton(auraBtn, iconSize, showCountdown)
                    end
                end
            end
        end
    end

    if enabled then
        ac:Show()
    else
        ac:Hide()
    end
end

function Auras.LayoutHoTContainer(btn, cfg, showPower)
    local ac = btn and btn._hotContainer
    if not ac then
        ac = Auras.EnsureHoTContainer(btn, cfg)
    end
    if not ac then return end
    if InCombatLockdown and InCombatLockdown() then return end

    local hotSize = (cfg and cfg.hotIconSize) or 16
    local maxHoTs = math.max(1, math.min(6, (cfg and cfg.maxHoTs) or 4))
    local bottomOffset = showPower and 6 or 2
    local totalW = maxHoTs * hotSize + math.max(0, maxHoTs - 1) * 2

    ac:ClearAllPoints()
    ac:SetPoint("BOTTOMRIGHT", btn.overlay, "BOTTOMRIGHT", -2, bottomOffset)
    ac:SetSize(totalW, hotSize)
    if ac.SetFlowLayoutMaximumLineSize then
        pcall(ac.SetFlowLayoutMaximumLineSize, ac, totalW)
    end
    Auras.ConfigureHoTContainer(btn, cfg)
end

function Auras.BindHoTContainerUnit(btn, unit, cfg)
    local ac = btn and btn._hotContainer
    if not ac then
        ac = Auras.EnsureHoTContainer(btn, cfg)
    end
    if not ac then return false end

    local enabled = (cfg and cfg.showHoTs) == true
    if not enabled or not unit then
        if ac._vdUnit ~= nil then
            ac._vdUnit = nil
            if ac.SetUnit then pcall(ac.SetUnit, ac, nil) end
        end
        ac:Hide()
        return true
    end

    if ac._vdUnit ~= unit then
        ac._vdUnit = unit
        pcall(ac.SetUnit, ac, unit)
    end
    ac:Show()
    if ac.UpdateAllAuras then
        pcall(ac.UpdateAllAuras, ac)
    end
    return true
end

function Auras.ResetMemo()
    wipe(unitHotMemo)
    wipe(unitWSMemo)
    wipe(unitGuidCache)
    wipe(hotDebugLog)
    wipe(hotDebugLastSig)
    recentPlayerCast = nil
end

local function unitMemoKey(unit)
    if UnitGUID then
        local guid = ns.SafeString(UnitGUID(unit))
        if guid and guid ~= "" then
            unitGuidCache[unit] = guid
            return guid
        end
    end
    return unitGuidCache[unit] or unit
end

local function getUnitMemo(store, unit)
    local key = unitMemoKey(unit)
    local memo = store[key]
    if not memo then
        memo = {}
        store[key] = memo
    end
    return memo
end

local function pruneMemo(memo, presentIDs)
    for id in pairs(memo) do
        if not presentIDs[id] then
            memo[id] = nil
        end
    end
end

function Auras.RecordPlayerSpellCast(spellID, cfg)
    -- Always clear any prior cast classification so a new secret-ID cast can never
    -- inherit a previous non-HoT cast's classification.
    recentPlayerCast = nil
    local name = Spells.ResolveSpellName(spellID)
    if not name or name == "" then return end
    local now = (GetTime and GetTime()) or 0
    local group = Spells.MatchRaidBuffName(name)
    if group then
        if group.allowInHoTs then
            local flags = cfg and cfg.buffFlags
            local watchedInBuffs = flags and flags[group.key] == true or false
            recentPlayerCast = { kind = watchedInBuffs and "nonhot" or "hot", selfOnly = false, time = now }
        else
            recentPlayerCast = { kind = "nonhot", selfOnly = false, time = now }
        end
        return
    end
    local defKind = Spells.ClassifyDefensiveName(name)
    if defKind then
        recentPlayerCast = { kind = "nonhot", selfOnly = (defKind == "personal"), time = now }
        return
    end
    if Spells.IsKnownNonHoTBuffName(name) then
        recentPlayerCast = { kind = "nonhot", selfOnly = true, time = now }
    elseif Spells.IsKnownHoTName(name) then
        recentPlayerCast = { kind = "hot", selfOnly = false, time = now }
    end
end

-- Returns isPermanent, isDefinitive (only non-secret duration == 0 is safe to memoize).
local function isAuraKnownPermanent(unit, aura)
    local dur = aura and aura.duration
    if dur ~= nil and not ns.IsSecret(dur) and type(dur) == "number" then
        return dur == 0, true
    end
    local id = aura and aura.auraInstanceID
    if unit and id ~= nil and not ns.IsSecret(id)
        and C_UnitAuras and C_UnitAuras.GetAuraDuration then
        local ok, durObj = pcall(C_UnitAuras.GetAuraDuration, unit, id)
        if ok and durObj and durObj.IsZero then
            local okZ, z = pcall(durObj.IsZero, durObj)
            if okZ and not ns.IsSecret(z) and z == true then
                return true, false
            end
        end
    end
    return false, false
end

local function recordSeen(seenIDs, aura)
    local id = aura and aura.auraInstanceID
    if id ~= nil and not ns.IsSecret(id) then
        if seenIDs[id] then return true end
        seenIDs[id] = true
    end
    return false
end

local function isRaidBuffOutOfCombat(aura, cfg)
    if not aura then return false end
    local name = ns.SafeString(aura.name)
    if name then
        if Spells.IsKnownNonHoTBuffName(name) then
            return true
        end
        local group = Spells.MatchRaidBuffName(name)
        if group then
            if group.allowInHoTs then
                -- Spells like Power Word: Shield stay in the caster's HoTs row unless
                -- the player explicitly enabled watching them in Optional Buffs.
                local flags = cfg and cfg.buffFlags
                return flags and flags[group.key] == true or false
            end
            return true
        end
    end
    -- Out-of-combat long-duration / permanent buffs (> 180s or 0 duration) belong in the
    -- Buffs slot rather than the combat HoTs row.
    local dur = aura.duration
    if dur ~= nil and not ns.IsSecret(dur) and type(dur) == "number" then
        if dur == 0 or dur > 180 then
            return true
        end
    end
    return false
end

local function isHoTAllowedInCombatFallback(aura, cfg)
    if not aura then return false end
    local name = ns.SafeString(aura.name)
    if not name or name == "" then
        return false
    end
    if isRaidBuffOutOfCombat(aura, cfg) then
        return false
    end
    local dur = aura.duration
    if dur ~= nil and not ns.IsSecret(dur) and type(dur) == "number" then
        return dur > 0 and dur <= 180
    end
    -- Duration is secret in combat: allow known healer HoTs/shields by name without
    -- leaking permanent self-buffs (Inner Fire, Shadowform, Find Herbs, etc.).
    return Spells.IsKnownHoTName(name)
end

local function fmtVal(v)
    if v == nil then return "nil" end
    if ns.IsSecret(v) then return "<secret:" .. type(v) .. ">" end
    return tostring(v)
end

local function inspectDurObj(unit, id)
    if not unit or id == nil or ns.IsSecret(id) then return "no-id" end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDuration) then return "no-api" end
    local ok, durObj = pcall(C_UnitAuras.GetAuraDuration, unit, id)
    if not ok then return "err" end
    if durObj == nil then return "nil" end
    if ns.IsSecret(durObj) then return "<secret-obj>" end
    local zStr = "no-isZero"
    if durObj.IsZero then
        local okZ, z = pcall(durObj.IsZero, durObj)
        zStr = okZ and ("isZero=" .. fmtVal(z)) or "isZero=err"
    end
    return zStr
end

local function probeRawAuraAPIs(unit, sampleID)
    local lines = {}
    if not C_UnitAuras then
        lines[#lines + 1] = "RawAPI: C_UnitAuras=nil"
        return lines
    end
    for _, flt in ipairs({ "HELPFUL|PLAYER|RAID_IN_COMBAT", "HELPFUL|PLAYER", "HELPFUL" }) do
        local guaStr = "no-api"
        if C_UnitAuras.GetUnitAuras then
            local ok, list = pcall(C_UnitAuras.GetUnitAuras, unit, flt, 40)
            if not ok then
                guaStr = "ERR(" .. tostring(list) .. ")"
            elseif list == nil then
                guaStr = "nil"
            elseif ns.IsSecret(list) then
                guaStr = "<secret:" .. type(list) .. ">"
            elseif type(list) == "table" then
                local okLen, len = pcall(function() return #list end)
                if not okLen then
                    guaStr = "tbl(#ERR:" .. tostring(len) .. ")"
                else
                    local secItems = 0
                    for i = 1, len do
                        if ns.IsSecret(list[i]) then secItems = secItems + 1 end
                    end
                    guaStr = string.format("n=%d(sec=%d)", len, secItems)
                end
            else
                guaStr = type(list)
            end
        end

        local idxStr = "no-api"
        if C_UnitAuras.GetAuraDataByIndex then
            local count, secCount, errMsg = 0, 0, nil
            for i = 1, 40 do
                local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, flt)
                if not ok then
                    errMsg = tostring(a)
                    break
                end
                if a == nil then break end
                count = count + 1
                if ns.IsSecret(a) then secCount = secCount + 1 end
            end
            idxStr = errMsg and ("ERR(" .. errMsg .. ")") or string.format("n=%d(sec=%d)", count, secCount)
        end

        local slotStr = "no-api"
        if C_UnitAuras.GetAuraSlots then
            local ok, res = pcall(function()
                local vals = { C_UnitAuras.GetAuraSlots(unit, flt) }
                -- First return is continuationToken; slots start at index 2
                local nSlots = math.max(0, #vals - 1)
                local firstData = ""
                if nSlots > 0 and C_UnitAuras.GetAuraDataBySlot then
                    local okD, d = pcall(C_UnitAuras.GetAuraDataBySlot, unit, vals[2])
                    if not okD then
                        firstData = " slot1=ERR"
                    elseif d == nil then
                        firstData = " slot1=nil"
                    elseif ns.IsSecret(d) then
                        firstData = " slot1=<secret>"
                    else
                        firstData = string.format(" slot1(id=%s,name=%s)", fmtVal(d.auraInstanceID), fmtVal(d.name))
                    end
                end
                return string.format("slots=%d%s", nSlots, firstData)
            end)
            slotStr = ok and res or ("ERR(" .. tostring(res) .. ")")
        end

        lines[#lines + 1] = string.format("RAW [%s] GUA=%s | ByIdx=%s | Slots=%s", flt, guaStr, idxStr, slotStr)
    end

    if sampleID and C_UnitAuras.GetAuraDataByAuraInstanceID then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, sampleID)
        if not ok then
            lines[#lines + 1] = "RAW ByID(" .. tostring(sampleID) .. ")=ERR(" .. tostring(a) .. ")"
        elseif a == nil then
            lines[#lines + 1] = "RAW ByID(" .. tostring(sampleID) .. ")=nil"
        elseif ns.IsSecret(a) then
            lines[#lines + 1] = "RAW ByID(" .. tostring(sampleID) .. ")=<secret>"
        else
            lines[#lines + 1] = string.format("RAW ByID(%s) name=%s dur=%s isPlayer=%s",
                tostring(sampleID), fmtVal(a.name), fmtVal(a.duration), fmtVal(a.isFromPlayerOrPet))
        end
    end
    return lines
end

local function pushHotDebugEntry(entry)
    hotDebugLog[#hotDebugLog + 1] = entry
    while #hotDebugLog > 10 do
        table.remove(hotDebugLog, 1)
    end
    if Auras.hotDebugLive then
        ns.Print("[VD HoT] " .. entry.summary)
        for i = 1, #entry.details do
            ns.Print("  " .. entry.details[i])
        end
    end
end

local function classifySecretCombatHoT(unit, aura, id, memo)
    if id ~= nil and memo[id] then
        return memo[id] == "hot", "memo:" .. tostring(memo[id])
    end
    local isPerm, definitive = isAuraKnownPermanent(unit, aura)
    if isPerm then
        if definitive and id ~= nil then memo[id] = "nonhot" end
        return false, definitive and "perm-dur0" or "perm-isZero"
    end
    -- NOTE: Do NOT reject via HELPFUL|BIG_DEFENSIVE or HELPFUL|EXTERNAL_DEFENSIVE here.
    -- On WoW Forever 16001 those C-side filter tokens are over-broad and match ordinary
    -- HELPFUL buffs/HoTs (Rejuvenation, Regrowth, Renew, PW:S), which would hide every
    -- secret HoT for the entire fight.
    local now = (GetTime and GetTime()) or 0
    if recentPlayerCast and (now - recentPlayerCast.time) <= 1.5 then
        local applies = (not recentPlayerCast.selfOnly) or (unit == "player")
        if applies then
            local isHot = (recentPlayerCast.kind == "hot")
            if id ~= nil then memo[id] = isHot and "hot" or "nonhot" end
            return isHot, "recentCast:" .. tostring(recentPlayerCast.kind)
        end
    end
    -- On Forever 16001, Classic HoTs/shields (Rejuvenation, Regrowth, Renew, PW:S) can be
    -- omitted from RAID_IN_COMBAT and have secret name/duration when applied mid-combat.
    -- Pre-combat long buffs/forms are already blocked via memo[id] == "nonhot", and gating
    -- brand-new secret auras to HoT-casting classes keeps Paladin Seals & non-healer procs out.
    local isHot = Spells.PlayerHasCombatHoTs()
    if id ~= nil then memo[id] = isHot and "hot" or "nonhot" end
    return isHot, "hasCombatHoTs:" .. tostring(isHot)
end

function Auras.UpdateHoTs(btn, unit, inCombat, cfg)
    local slots = btn and btn.hotIcons
    if not slots then return 0 end
    if not (cfg and cfg.showHoTs) or not unit then
        if btn._hotContainer then
            Auras.BindHoTContainerUnit(btn, nil, cfg)
        end
        hideUnused(slots, 0)
        return 0
    end

    -- Forever 16001 / Patch 12.1 native C-side AuraContainer path:
    -- Renders HoT icons, spinning countdown wheels, and stack counts natively in C++
    -- even during combat when C_UnitAuras Lua queries are blocked by secret-aura taint.
    if not btn._isPreview and Auras.BindHoTContainerUnit(btn, unit, cfg) then
        hideUnused(slots, 0)
        return 0
    end

    local maxHoTs = math.min(#slots, (cfg and cfg.maxHoTs) or 4)
    local memo = getUnitMemo(unitHotMemo, unit)
    local presentIDs = {}
    local seenIDs = {}
    local used = 0
    local traceDetails = {}
    local combatRawCount = 0
    local playerRawCount

    local function pushHoT(aura)
        if not aura or Spells.IsExcludedHoTName(aura.name) then return false end
        if recordSeen(seenIDs, aura) then return false end
        used = used + 1
        local slot = slots[used]
        slot:SetAlpha(1)
        setIconTexture(slot, aura.icon)
        if slot.SetBackdropBorderColor then
            slot:SetBackdropBorderColor(0.28, 0.85, 0.45, 0.95)
        end
        Auras.ApplyCooldown(slot, unit, aura, cfg.showHoTCountdown ~= false)
        Auras.ApplyStacks(slot, unit, aura)
        slot:Show()
        return true
    end

    if inCombat then
        -- 1. Midnight / Forever native secret-safe combat HoT filter.
        local combatRaw = Auras.Fetch(unit, "HELPFUL|PLAYER|RAID_IN_COMBAT", 16)
        combatRawCount = #combatRaw
        for i = 1, #combatRaw do
            local aura = combatRaw[i]
            local id = aura and aura.auraInstanceID
            if id ~= nil and not ns.IsSecret(id) then
                presentIDs[id] = true
                if not Spells.IsExcludedHoTName(aura.name) then
                    memo[id] = "hot"
                end
            end
            local pushed = (used < maxHoTs) and pushHoT(aura) or false
            if #traceDetails < 10 then
                traceDetails[#traceDetails + 1] = string.format("RIC id=%s name=%s dur=%s %s -> %s",
                    fmtVal(id), fmtVal(aura and aura.name), fmtVal(aura and aura.duration),
                    inspectDurObj(unit, id), pushed and "SHOWN" or "SKIP")
            end
        end

        -- 2. Classic / Forever fallback: HELPFUL|PLAYER catches player-cast HoTs & shields
        --    (such as Rejuvenation, Regrowth, Renew and Power Word: Shield) omitted by
        --    RAID_IN_COMBAT, including when aura fields are secret in combat.
        local playerRaw = Auras.Fetch(unit, "HELPFUL|PLAYER", 40)
        playerRawCount = #playerRaw
        for i = 1, #playerRaw do
            local aura = playerRaw[i]
            local id = aura and aura.auraInstanceID
            local safeID = (id ~= nil and not ns.IsSecret(id)) and id or nil
            if safeID then
                presentIDs[safeID] = true
            end
            if not (safeID and seenIDs[safeID]) then
                local allowed, reason
                local readableName = ns.SafeString(aura and aura.name)
                if readableName and readableName ~= "" then
                    allowed = isHoTAllowedInCombatFallback(aura, cfg)
                    reason = allowed and "readable:hot" or "readable:nonhot"
                    if safeID then
                        memo[safeID] = allowed and "hot" or "nonhot"
                    end
                else
                    allowed, reason = classifySecretCombatHoT(unit, aura, safeID, memo)
                end
                local pushed = (allowed and used < maxHoTs) and pushHoT(aura) or false
                if #traceDetails < 10 then
                    traceDetails[#traceDetails + 1] = string.format("PLR id=%s name=%s dur=%s %s memo=%s (%s) -> %s",
                        fmtVal(id), fmtVal(aura and aura.name), fmtVal(aura and aura.duration),
                        inspectDurObj(unit, safeID), tostring(safeID and memo[safeID] or "nil"),
                        tostring(reason), pushed and "SHOWN" or "HIDE")
                end
            end
        end
    else
        local raw = Auras.Fetch(unit, "HELPFUL|PLAYER", 40)
        playerRawCount = #raw
        for i = 1, #raw do
            local aura = raw[i]
            local id = aura and aura.auraInstanceID
            local safeID = (id ~= nil and not ns.IsSecret(id)) and id or nil
            if safeID then
                presentIDs[safeID] = true
            end
            local excluded = Spells.IsExcludedHoTName(aura.name) or isRaidBuffOutOfCombat(aura, cfg)
            if safeID and (ns.SafeString(aura.name) ~= nil or (aura.duration ~= nil and not ns.IsSecret(aura.duration))) then
                memo[safeID] = excluded and "nonhot" or "hot"
            end
            local pushed = (not excluded and used < maxHoTs) and pushHoT(aura) or false
            if #traceDetails < 10 then
                traceDetails[#traceDetails + 1] = string.format("OOC id=%s name=%s dur=%s memo=%s -> %s",
                    fmtVal(id), fmtVal(aura and aura.name), fmtVal(aura and aura.duration),
                    tostring(safeID and memo[safeID] or "nil"), pushed and "SHOWN" or "HIDE")
            end
        end
    end

    pruneMemo(memo, presentIDs)
    hideUnused(slots, used)

    local sig = string.format("%s:%d:%d:%d", tostring(inCombat), combatRawCount, playerRawCount, used)
    if hotDebugLastSig[unit] ~= sig then
        hotDebugLastSig[unit] = sig
        if inCombat and combatRawCount == 0 and playerRawCount == 0 then
            local sampleID = next(memo)
            local rawLines = probeRawAuraAPIs(unit, sampleID)
            for i = 1, #rawLines do
                traceDetails[#traceDetails + 1] = rawLines[i]
            end
        end
        local rawGuid = UnitGUID and UnitGUID(unit) or nil
        pushHotDebugEntry({
            summary = string.format("t=%.1f unit=%s combat=%s key=%s guid=%s RIC=%d PLR=%d shown=%d/%d hasHoTs=%s",
                (GetTime and GetTime()) or 0, tostring(unit), tostring(inCombat),
                tostring(unitMemoKey(unit)), fmtVal(rawGuid),
                combatRawCount, playerRawCount, used, maxHoTs, tostring(Spells.PlayerHasCombatHoTs())),
            details = traceDetails,
        })
    end
    return used
end

function Auras.DumpHoTDebug(unit)
    local target = unit or "player"
    local lines = {}
    local function add(msg)
        lines[#lines + 1] = msg
        ns.Print(msg)
    end

    local ver, build, _, iface = "", "", "", 0
    if GetBuildInfo then
        local okB, v, b, _, i = pcall(GetBuildInfo)
        if okB then ver, build, iface = v, b, i end
    end
    local locale = (type(_G.GetLocale) == "function" and _G.GetLocale()) or "unknown"
    local rawGuid = UnitGUID and UnitGUID(target) or nil
    local cls = nil
    if UnitClass then
        local _, c = UnitClass("player")
        cls = c
    end
    local combatNow = (InCombatLockdown and InCombatLockdown() == true)
        or (UnitAffectingCombat and ns.Read(UnitAffectingCombat, "player") == true) or false
    local castStr = recentPlayerCast
        and string.format("%s(selfOnly=%s, age=%.1fs)", tostring(recentPlayerCast.kind), tostring(recentPlayerCast.selfOnly), ((GetTime and GetTime()) or 0) - recentPlayerCast.time)
        or "none"
    local vdCfg = ns.db and ns.db.vuhdeux
    local blocked = ns.session and ns.session.lastBlockedAction
    local inGrp = IsInGroup and ns.Read(IsInGroup) == true or false
    local inRd = IsInRaid and ns.Read(IsInRaid) == true or false

    add(string.format("VuhDeux HoT Debug | Addon=v%s | Build=%s (%s) iface=%s | Locale=%s",
        tostring(ns.version), tostring(ver), tostring(build), tostring(iface), tostring(locale)))
    add(string.format("  unit=%s combat=%s class=%s hasHoTs=%s group=%s raid=%s guid=%s key=%s recentCast=%s",
        tostring(target), tostring(combatNow), fmtVal(cls), tostring(Spells.PlayerHasCombatHoTs()),
        tostring(inGrp), tostring(inRd), fmtVal(rawGuid), tostring(unitMemoKey(target)), castStr))
    add(string.format("  Settings: showHoTs=%s maxHoTs=%s hotSize=%s countdown=%s pwsInBuffs=%s showSolo=%s | LastBlocked=%s",
        tostring(vdCfg and vdCfg.showHoTs), tostring(vdCfg and vdCfg.maxHoTs),
        tostring(vdCfg and vdCfg.hotIconSize), tostring(vdCfg and vdCfg.showHoTCountdown),
        tostring(vdCfg and vdCfg.buffFlags and vdCfg.buffFlags.pws == true),
        tostring(vdCfg and vdCfg.showSolo),
        blocked and (tostring(blocked.event) .. " " .. tostring(blocked.func)) or "none"))

    local st = Auras._auraContainerStatus
    add(string.format("  AuraContainer: avail=%s addGroup=%s max=%s cand=%s layout=%s err=%s",
        tostring(st.available), tostring(st.addGroup), tostring(st.maxCount),
        tostring(st.candFilter), tostring(st.layout), tostring(st.err or "none")))

    local Frames = ns.VuhDeux and ns.VuhDeux.Frames
    if Frames and Frames.liveButtons then
        add("  LiveButtons (" .. #Frames.liveButtons .. "):")
        for i = 1, math.min(8, #Frames.liveButtons) do
            local btn = Frames.liveButtons[i]
            local ac = btn and btn._hotContainer
            if ac then
                local okCnt, gCnt = false, nil
                if ac.GetAuraGroupFrameCount then
                    okCnt, gCnt = pcall(ac.GetAuraGroupFrameCount, ac, "hots")
                end
                local visChildren, secretChildren = 0, 0
                if okCnt and not ns.IsSecret(gCnt) and type(gCnt) == "number" and ac.GetAuraGroupFrame then
                    for j = 1, gCnt do
                        local okF, ab = pcall(ac.GetAuraGroupFrame, ac, "hots", j)
                        if okF and ab and not ns.IsSecret(ab) and ab.IsShown then
                            local okS, shown = pcall(ab.IsShown, ab)
                            if okS then
                                if ns.IsSecret(shown) then
                                    secretChildren = secretChildren + 1
                                elseif shown then
                                    visChildren = visChildren + 1
                                end
                            end
                        end
                    end
                end
                local okSh, acShown = false, nil
                if ac.IsShown then okSh, acShown = pcall(ac.IsShown, ac) end
                local okEn, acEn = false, nil
                if ac.IsEnabled then okEn, acEn = pcall(ac.IsEnabled, ac) end
                local okGrpEn, grpEn = false, nil
                if ac.IsAuraGroupEnabled then okGrpEn, grpEn = pcall(ac.IsAuraGroupEnabled, ac, "hots") end
                local visStr = secretChildren > 0
                    and string.format("vis=%d,secret=%d", visChildren, secretChildren)
                    or string.format("vis=%d", visChildren)
                add(string.format("    [%d] btnUnit=%s acUnit=%s acShown=%s acEn=%s grpEn=%s frames=%s(%s)",
                    i, tostring(btn._unit), tostring(ac._vdUnit),
                    okSh and fmtVal(acShown) or "err",
                    okEn and fmtVal(acEn) or "?",
                    okGrpEn and fmtVal(grpEn) or "?",
                    okCnt and fmtVal(gCnt) or "?",
                    visStr))
            else
                add(string.format("    [%d] btnUnit=%s ac=nil unsupported=%s",
                    i, tostring(btn and btn._unit), tostring(btn and btn.__hotContainerUnsupported)))
            end
        end
    end

    -- List active HELPFUL|PLAYER spell IDs when readable (out of combat) and check HoT whitelist membership.
    local hotSet = Spells.BuildHoTSpellIDSet and Spells.BuildHoTSpellIDSet(vdCfg) or {}
    local activePlr = Auras.Fetch(target, "HELPFUL|PLAYER", 40)
    if #activePlr > 0 then
        add("  Active HELPFUL|PLAYER (" .. #activePlr .. "):")
        for i = 1, #activePlr do
            local a = activePlr[i]
            if a and not ns.IsSecret(a) then
                local sid = a.spellId
                local safeSid = (sid ~= nil and not ns.IsSecret(sid)) and sid or nil
                add(string.format("    spellId=%s name=%s dur=%s inHoTWhitelist=%s",
                    fmtVal(sid), fmtVal(a.name), fmtVal(a.duration),
                    tostring(safeSid ~= nil and hotSet[safeSid] == true)))
            else
                add("    aura=" .. fmtVal(a))
            end
        end
    end

    local memo = getUnitMemo(unitHotMemo, target)
    local rawLines = probeRawAuraAPIs(target, next(memo))
    for i = 1, #rawLines do
        add("  " .. rawLines[i])
    end

    add(string.format("  Recent UpdateHoTs transitions (%d stored; live=%s):", #hotDebugLog, tostring(Auras.hotDebugLive)))
    for i = 1, #hotDebugLog do
        local e = hotDebugLog[i]
        add("  [" .. i .. "] " .. e.summary)
        for j = 1, #e.details do
            add("      " .. e.details[j])
        end
    end

    if ns.ShowCopyDialog then
        ns.ShowCopyDialog("Mansaber VuhDeux — HoT Debug Report", lines)
    end
    return lines
end

function Auras.DumpAuraContainerProbe()
    local lines = {}
    local function add(msg)
        lines[#lines + 1] = msg
        ns.Print(msg)
    end

    if C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
        pcall(C_AddOns.LoadAddOn, "Blizzard_APIDocumentationGenerated")
    end

    local ok, f = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    add("ACProbe CreateFrame(CustomAuraContainerTemplate): ok=" .. tostring(ok))
    if not ok or not f then
        add("  err=" .. tostring(f))
        if ns.ShowCopyDialog then
            ns.ShowCopyDialog("Mansaber VuhDeux — AuraContainer Probe", lines)
        end
        return lines
    end

    local mtMethods, ownMethods = {}, {}
    local mt = getmetatable(f)
    local idx = mt and mt.__index
    if type(idx) == "table" then
        for k in pairs(idx) do
            if type(k) == "string" and (k:find("Aura") or k:find("Unit") or k:find("Flow") or k:find("Layout") or k:find("Sort") or k:find("Filter") or k:find("Enable") or k:find("Group") or k:find("Slot") or k:find("Frame") or k:find("Button")) then
                mtMethods[#mtMethods + 1] = k
            end
        end
    end
    for k, v in pairs(f) do
        if type(k) == "string" and type(v) == "function" then
            ownMethods[#ownMethods + 1] = k
        end
    end
    table.sort(mtMethods)
    table.sort(ownMethods)
    add("  MT methods (" .. #mtMethods .. "): " .. table.concat(mtMethods, ", "))
    if #ownMethods > 0 then
        add("  Own methods (" .. #ownMethods .. "): " .. table.concat(ownMethods, ", "))
    end

    -- Check AuraButton frame type methods if available
    local okB, b = pcall(CreateFrame, "AuraButton", nil, f)
    if okB and b then
        local bMethods = {}
        local bmt = getmetatable(b)
        local bidx = bmt and bmt.__index
        if type(bidx) == "table" then
            for k in pairs(bidx) do
                if type(k) == "string" and (k:find("Aura") or k:find("Icon") or k:find("Duration") or k:find("Cooldown") or k:find("Count") or k:find("App") or k:find("Text") or k:find("Border") or k:find("Dispel") or k:find("Color") or k:find("Alpha") or k:find("Pandemic") or k:find("Bar") or k:find("Unit") or k:find("Region")) then
                    bMethods[#bMethods + 1] = k
                end
            end
        end
        table.sort(bMethods)
        add("  AuraButton MT (" .. #bMethods .. "): " .. table.concat(bMethods, ", "))
    else
        add("  AuraButton CreateFrame: ok=" .. tostring(okB) .. " " .. tostring(b))
    end

    -- Print AuraContainerUtil functions
    local apiDoc = _G.APIDocumentation
    if apiDoc and apiDoc.systems then
        for _, sys in ipairs(apiDoc.systems) do
            local sName = sys and sys.Name or ""
            if sName == "AuraContainerUtil" and sys.Functions then
                add("  AuraContainerUtil funcs (" .. #sys.Functions .. "):")
                for _, fn in ipairs(sys.Functions) do
                    local args = {}
                    if fn.Arguments then
                        for _, a in ipairs(fn.Arguments) do
                            args[#args + 1] = tostring(a.Name) .. ":" .. tostring(a.Type)
                        end
                    end
                    add("    " .. tostring(fn.Name) .. "(" .. table.concat(args, ", ") .. ")")
                end
            end
        end
    end

    -- Test AddAuraGroup signature and inspect CustomAuraButton methods
    local seenBtn = nil
    local function inspectBtn(btn, label)
        if not btn then return end
        local fns = {}
        for k, v in pairs(btn) do
            if type(k) == "string" and type(v) == "function" then
                fns[#fns + 1] = k
            end
        end
        table.sort(fns)
        add("  " .. label .. " own fns (" .. #fns .. "): " .. table.concat(fns, ", "))
    end

    local ok1, err1 = pcall(f.AddAuraGroup, f, "test1", "HELPFUL|PLAYER", {
        maxFrameCount = 2,
        initializeFrame = function(btn)
            seenBtn = seenBtn or btn
        end,
    })
    add("  AddAuraGroup(key, filter, opts): ok=" .. tostring(ok1) .. " err=" .. tostring(err1))

    if not ok1 then
        local ok2, err2 = pcall(f.AddAuraGroup, f, "test2", {
            filterString = "HELPFUL|PLAYER",
            maxFrameCount = 2,
            initializeFrame = function(btn)
                seenBtn = seenBtn or btn
            end,
        })
        add("  AddAuraGroup(key, opts): ok=" .. tostring(ok2) .. " err=" .. tostring(err2))
    end

    local okU, errU = pcall(f.SetUnit, f, "player")
    local okE, errE = pcall(f.SetEnabled, f, true)
    local okUp, errUp = pcall(f.UpdateAllAuras, f)
    add(string.format("  SetUnit=%s(%s) SetEnabled=%s(%s) UpdateAll=%s(%s)",
        tostring(okU), tostring(errU), tostring(okE), tostring(errE), tostring(okUp), tostring(errUp)))

    local grpKey = ok1 and "test1" or "test2"
    local okC, cnt = pcall(f.GetAuraGroupFrameCount, f, grpKey)
    local okF, gf1 = pcall(f.GetAuraGroupFrame, f, grpKey, 1)
    add(string.format("  GroupFrameCount(%s)=%s(%s) Frame1=%s(%s)",
        grpKey, tostring(okC), tostring(cnt), tostring(okF), tostring(gf1 ~= nil)))
    inspectBtn(seenBtn or gf1, "CustomAuraButton")
    if f.SetEnabled then pcall(f.SetEnabled, f, false) end
    f:Hide()
    if ns.ShowCopyDialog then
        ns.ShowCopyDialog("Mansaber VuhDeux — AuraContainer Probe", lines)
    end
    return lines
end

local function findMatchingGroup(auraName, groups)
    local safe = ns.SafeString(auraName)
    if not safe or safe == "" then return nil end
    local low = string.lower(safe)
    for i = 1, #groups do
        local g = groups[i]
        for j = 1, #g.spells do
            if string.lower(g.spells[j]) == low then
                return g
            end
        end
    end
    return nil
end

local function positionBuffSlots(btn, slots, defCount, cfg)
    if not btn or not btn.overlay or not slots then return end
    local hotSize = (cfg and cfg.hotIconSize) or 16
    local buffSize = math.max(12, hotSize - 2)
    local defSize = (cfg and cfg.defIconSize) or 22
    local baseOffset = (defCount and defCount > 0) and (defCount * (defSize + 2)) or 0
    if btn._buffOffsetX == baseOffset and btn._buffOffsetSize == buffSize then
        return
    end
    btn._buffOffsetX = baseOffset
    btn._buffOffsetSize = buffSize
    for i = 1, #slots do
        local slot = slots[i]
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", btn.overlay, "TOPLEFT", 2 + baseOffset + (i - 1) * (buffSize + 2), -2)
    end
end

function Auras.UpdateBuffs(btn, unit, inCombat, cfg, defCount)
    local slots = btn and btn.buffIcons
    if not slots then return 0 end

    -- Hide optional buffs completely when disabled.
    if not (cfg and cfg.showBuffs) or not unit then
        hideUnused(slots, 0)
        return 0
    end

    local mode = cfg.buffDisplayMode or "active"
    local hideLongInCombat = inCombat and (cfg.hideBuffsInCombat ~= false or mode == "missing")
    local watched = Spells.GetWatchedBuffGroups(cfg)
    if hideLongInCombat then
        -- Long raid buffs hide in combat (and Missing mode is OOC-only), while short-lived
        -- combat utility buffs (Innervate, Blessing of Freedom, Power Infusion, Fear Ward,
        -- Divine Intervention, Mana Tide Totem, etc.) and short custom buffs remain visible mid-fight.
        local combatWatched = {}
        for i = 1, #watched do
            if watched[i].showInCombat or watched[i].isCustom then
                combatWatched[#combatWatched + 1] = watched[i]
            end
        end
        watched = combatWatched
        if #watched == 0 then
            hideUnused(slots, 0)
            return 0
        end
    end

    positionBuffSlots(btn, slots, defCount or 0, cfg)

    local maxBuffs = #slots
    local used = 0

    local allHelpful = Auras.Fetch(unit, "HELPFUL", 40)
    local seenSecret = false
    local presentByKey = {}

    for i = 1, #allHelpful do
        local aura = allHelpful[i]
        if ns.IsSecret(aura.name) then
            seenSecret = true
        else
            local matched = findMatchingGroup(aura.name, watched)
            if matched and not presentByKey[matched.key] then
                presentByKey[matched.key] = aura
            end
        end
    end

    if not inCombat and mode == "missing" then
        if seenSecret then
            hideUnused(slots, 0)
            return 0
        end
        for i = 1, #watched do
            local g = watched[i]
            if not g.skipMissing and not presentByKey[g.key] then
                used = used + 1
                local slot = slots[used]
                slot:SetAlpha(0.72)
                setIconTexture(slot, g.icon)
                if slot.SetBackdropBorderColor then
                    slot:SetBackdropBorderColor(0.95, 0.70, 0.18, 0.95)
                end
                if slot.cooldown then
                    if slot.cooldown.Clear then slot.cooldown:Clear() end
                    slot.cooldown:Hide()
                end
                if slot.count then
                    slot.count:SetText("!")
                    slot.count:Show()
                end
                slot:Show()
                if used >= maxBuffs then break end
            end
        end
    else
        -- Active mode (OOC, or in combat):
        -- Match readable HELPFUL auras against the active watched buff list first.
        -- Only fall back to C-side HELPFUL|RAID when long raid buffs are allowed in combat
        -- (otherwise HELPFUL|RAID would leak hidden long buffs when aura names are secret).
        if not hideLongInCombat and (seenSecret or (inCombat and #allHelpful == 0)) and not next(presentByKey) then
            local combatFilter = cfg.onlyCastableBuffs and "HELPFUL|PLAYER|RAID" or "HELPFUL|RAID"
            local raw = Auras.Fetch(unit, combatFilter, maxBuffs)
            for i = 1, #raw do
                local aura = raw[i]
                used = used + 1
                local slot = slots[used]
                slot:SetAlpha(1)
                setIconTexture(slot, aura.icon)
                if slot.SetBackdropBorderColor then
                    slot:SetBackdropBorderColor(0.35, 0.72, 0.95, 0.9)
                end
                Auras.ApplyCooldown(slot, unit, aura, false)
                Auras.ApplyStacks(slot, unit, aura)
                slot:Show()
                if used >= maxBuffs then break end
            end
        else
            for i = 1, #watched do
                local g = watched[i]
                local aura = presentByKey[g.key]
                local allowCustomInCombat = true
                if aura and hideLongInCombat and g.isCustom and not g.showInCombat then
                    local dur = aura.duration
                    allowCustomInCombat = (dur ~= nil and not ns.IsSecret(dur) and type(dur) == "number" and dur > 0 and dur <= 180)
                end
                if aura and allowCustomInCombat then
                    used = used + 1
                    local slot = slots[used]
                    slot:SetAlpha(1)
                    setIconTexture(slot, aura.icon or g.icon)
                    if slot.SetBackdropBorderColor then
                        slot:SetBackdropBorderColor(0.35, 0.72, 0.95, 0.9)
                    end
                    Auras.ApplyCooldown(slot, unit, aura, false)
                    Auras.ApplyStacks(slot, unit, aura)
                    slot:Show()
                    if used >= maxBuffs then break end
                end
            end
        end
    end

    hideUnused(slots, used)
    return used
end

local function isDefensiveDurationPlausible(aura)
    if not aura then return false end
    local dur = aura.duration
    if dur ~= nil and not ns.IsSecret(dur) and type(dur) == "number" then
        -- Real defensive cooldowns are temporary buffs (never permanent 0s tracking/auras
        -- or > 3 min long-duration buffs like Mark of the Wild / Fortitude / Blessings).
        if dur <= 0 or dur > 180 then
            return false
        end
    end
    return true
end

local function isUnitVisibleForSecretDefensives(unit)
    if UnitIsVisible then
        local vis = ns.Read(UnitIsVisible, unit)
        if vis == false then
            return false
        end
    end
    return true
end

local function classifyFilterDefensive(aura, filterKind, inCombat, allowSecretFilter)
    if not aura then return nil end
    if not isDefensiveDurationPlausible(aura) then
        return nil
    end
    -- Whenever aura.name is readable (non-secret), verify against the defensive catalog so
    -- over-broad/out-of-range C-side filter matches (e.g. Find Herbs, Mark of the Wild,
    -- Fortitude, Blessings on Forever 16001) never appear in the defensives slot.
    if aura.name ~= nil and not ns.IsSecret(aura.name) then
        return Spells.ClassifyDefensiveName(aura.name)
    end
    if inCombat and allowSecretFilter then
        return filterKind
    end
    return nil
end

function Auras.UpdateDefensives(btn, unit, inCombat, cfg)
    if type(inCombat) == "table" and cfg == nil then
        cfg = inCombat
        inCombat = false
    end
    local slots = btn and btn.defIcons
    if not slots then return 0 end
    if not (cfg and cfg.showDefensives) or not unit then
        hideUnused(slots, 0)
        return 0
    end

    local maxDefs = #slots
    local seenIDs = {}
    local collected = {}
    local allowSecretFilter = isUnitVisibleForSecretDefensives(unit)

    -- 1. External defensives (Blessing of Protection, Blessing of Sacrifice)
    local externals = Auras.Fetch(unit, "HELPFUL|EXTERNAL_DEFENSIVE", maxDefs)
    for i = 1, #externals do
        local aura = externals[i]
        local kind = classifyFilterDefensive(aura, "external", inCombat, allowSecretFilter)
        if kind and not recordSeen(seenIDs, aura) then
            collected[#collected + 1] = { aura = aura, kind = kind }
            if #collected >= maxDefs then break end
        end
    end

    -- 2. Personal major defensives (Shield Wall, Barkskin, Ice Block, Divine Shield, etc.)
    if #collected < maxDefs then
        local personals = Auras.Fetch(unit, "HELPFUL|BIG_DEFENSIVE", maxDefs)
        for i = 1, #personals do
            local aura = personals[i]
            local kind = classifyFilterDefensive(aura, "personal", inCombat, allowSecretFilter)
            if kind and not recordSeen(seenIDs, aura) then
                collected[#collected + 1] = { aura = aura, kind = kind }
                if #collected >= maxDefs then break end
            end
        end
    end

    -- 3. Non-secret fallback scan (catches Classic/Forever defensives not yet tagged by C-side filters)
    if #collected < maxDefs then
        local helpful = Auras.Fetch(unit, "HELPFUL", 40)
        for i = 1, #helpful do
            local aura = helpful[i]
            local kind = Spells.ClassifyDefensiveName(aura.name)
            if kind and isDefensiveDurationPlausible(aura) and not recordSeen(seenIDs, aura) then
                collected[#collected + 1] = { aura = aura, kind = kind }
                if #collected >= maxDefs then break end
            end
        end
    end

    local used = 0
    for i = 1, math.min(#collected, maxDefs) do
        local item = collected[i]
        used = used + 1
        local slot = slots[used]
        slot:SetAlpha(1)
        setIconTexture(slot, item.aura.icon)
        if slot.SetBackdropBorderColor then
            if item.kind == "external" then
                slot:SetBackdropBorderColor(0.28, 0.88, 1.00, 1)
            else
                slot:SetBackdropBorderColor(1.00, 0.78, 0.22, 1)
            end
        end
        Auras.ApplyCooldown(slot, unit, item.aura, true)
        Auras.ApplyStacks(slot, unit, item.aura)
        slot:Show()
    end

    hideUnused(slots, used)
    return used
end

function Auras.UpdateDebuffs(btn, unit, cfg)
    local slots = btn and btn.debuffIcons
    if not slots then return 0, false, nil end

    local mode = (cfg and cfg.debuffMode) or "dispellable"
    if mode == "off" or not unit then
        hideUnused(slots, 0)
        return 0, false, nil
    end

    local maxDebuffs = math.min(#slots, (cfg and cfg.maxDebuffs) or 3)
    local trackWS = Spells.PlayerCanTrackWeakenedSoul()
    local wsMemo = trackWS and getUnitMemo(unitWSMemo, unit) or nil
    local seenIDs = {}
    local used = 0
    local hasDispellable = false
    local highlightColor = nil

    local function pushDebuff(aura, isDispellable)
        if recordSeen(seenIDs, aura) then return false end
        used = used + 1
        local slot = slots[used]
        slot:SetAlpha(1)
        setIconTexture(slot, aura.icon)
        local col = Auras.ApplyDispelColor(slot, unit, aura)
        if isDispellable and not hasDispellable then
            hasDispellable = true
            highlightColor = col
        end
        Auras.ApplyCooldown(slot, unit, aura, true)
        Auras.ApplyStacks(slot, unit, aura)
        slot:Show()
        return true
    end

    -- 1. Midnight / Forever 12.0 native secret-safe player-dispellable filter.
    local dispellable = Auras.Fetch(unit, "HARMFUL|RAID_PLAYER_DISPELLABLE", maxDebuffs)
    for i = 1, #dispellable do
        pushDebuff(dispellable[i], true)
        if used >= maxDebuffs then break end
    end

    -- 2. Classic / Forever fallback: HARMFUL|RAID catches player-dispellable debuffs
    --    (e.g. Druid curses/poisons in combat or shapeshift) if RAID_PLAYER_DISPELLABLE misses them.
    if used < maxDebuffs then
        local raidDisp = Auras.Fetch(unit, "HARMFUL|RAID", maxDebuffs)
        local playerCanDispel = Spells.PlayerHasAnyDispel()
        for i = 1, #raidDisp do
            local aura = raidDisp[i]
            local id = aura and aura.auraInstanceID
            local safeID = (id ~= nil and not ns.IsSecret(id)) and id or nil
            local isWS = trackWS and (Spells.IsWeakenedSoulName(aura and aura.name) or (safeID and wsMemo[safeID]))
            if not isWS then
                local allowed = false
                if aura.dispelName ~= nil and not ns.IsSecret(aura.dispelName) then
                    allowed = Spells.CanPlayerDispelType(aura.dispelName)
                elseif playerCanDispel then
                    allowed = true
                end
                if allowed then
                    pushDebuff(aura, true)
                    if used >= maxDebuffs then break end
                end
            end
        end
    end

    -- 3. Non-secret HARMFUL scan: catches dispellable types (Curse, Poison, Magic, Disease)
    --    directly from dispelName even while shapeshifted or when C-side filters omit a Classic spell,
    --    and records readable Weakened Soul auraInstanceIDs for Priests.
    local allHarmful = nil
    if used < maxDebuffs or trackWS then
        allHarmful = Auras.Fetch(unit, "HARMFUL", 16)
        local wsPresent = trackWS and {} or nil
        if trackWS then
            for i = 1, #allHarmful do
                local aura = allHarmful[i]
                local id = aura and aura.auraInstanceID
                local safeID = (id ~= nil and not ns.IsSecret(id)) and id or nil
                if safeID then
                    wsPresent[safeID] = true
                    if Spells.IsWeakenedSoulName(aura.name) then
                        wsMemo[safeID] = true
                    end
                end
            end
        end
        if used < maxDebuffs and Spells.PlayerHasAnyDispel() then
            for i = 1, #allHarmful do
                local aura = allHarmful[i]
                if aura.dispelName ~= nil and not ns.IsSecret(aura.dispelName)
                    and Spells.CanPlayerDispelType(aura.dispelName) then
                    pushDebuff(aura, true)
                    if used >= maxDebuffs then break end
                end
            end
        end

        -- 3b. Priests always see Weakened Soul (OOC and secret combat) to time Power Word: Shield,
        --     without triggering the dispellable-debuff highlight tint.
        if trackWS then
            local playerHarmful = Auras.Fetch(unit, "HARMFUL|PLAYER", 4)
            for i = 1, #playerHarmful do
                local aura = playerHarmful[i]
                local id = aura and aura.auraInstanceID
                local safeID = (id ~= nil and not ns.IsSecret(id)) and id or nil
                if safeID then wsPresent[safeID] = true end
                local readableName = ns.SafeString(aura and aura.name)
                if readableName and readableName ~= "" then
                    if Spells.IsWeakenedSoulName(readableName) then
                        if safeID then wsMemo[safeID] = true end
                        if used < maxDebuffs then pushDebuff(aura, false) end
                    end
                elseif used < maxDebuffs then
                    -- On a friendly party/raid member, Weakened Soul is the only HARMFUL|PLAYER
                    -- debuff a Priest applies, so secret HARMFUL|PLAYER stays 100% accurate in combat.
                    if safeID then wsMemo[safeID] = true end
                    pushDebuff(aura, false)
                end
            end
            if used < maxDebuffs then
                for i = 1, #allHarmful do
                    local aura = allHarmful[i]
                    local id = aura and aura.auraInstanceID
                    local safeID = (id ~= nil and not ns.IsSecret(id)) and id or nil
                    if Spells.IsWeakenedSoulName(aura.name) or (safeID and wsMemo[safeID]) then
                        pushDebuff(aura, false)
                        if used >= maxDebuffs then break end
                    end
                end
            end
            pruneMemo(wsMemo, wsPresent)
        end
    end

    -- 4. In "all" mode, fill remaining debuff slots with all harmful auras.
    if mode == "all" and used < maxDebuffs then
        allHarmful = allHarmful or Auras.Fetch(unit, "HARMFUL", 16)
        for i = 1, #allHarmful do
            pushDebuff(allHarmful[i], false)
            if used >= maxDebuffs then break end
        end
    end

    hideUnused(slots, used)
    return used, hasDispellable, highlightColor
end

function Auras.UpdateUnit(btn, unit, inCombat, cfg)
    Auras.UpdateHoTs(btn, unit, inCombat, cfg)
    local defCount = Auras.UpdateDefensives(btn, unit, inCombat, cfg)
    Auras.UpdateBuffs(btn, unit, inCombat, cfg, defCount)
    local _, hasDispellable, dispelColor = Auras.UpdateDebuffs(btn, unit, cfg)
    return hasDispellable, dispelColor
end
