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
    -- Never promote an aura whose name is unreadable (secret) from the unfiltered
    -- HELPFUL|PLAYER fallback; secret-only combat HoTs come from HELPFUL|PLAYER|RAID_IN_COMBAT.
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

function Auras.UpdateHoTs(btn, unit, inCombat, cfg)
    local slots = btn and btn.hotIcons
    if not slots then return 0 end
    if not (cfg and cfg.showHoTs) or not unit then
        hideUnused(slots, 0)
        return 0
    end

    local maxHoTs = math.min(#slots, (cfg and cfg.maxHoTs) or 4)
    local seenIDs = {}
    local used = 0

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
        for i = 1, #combatRaw do
            pushHoT(combatRaw[i])
            if used >= maxHoTs then break end
        end

        -- 2. Classic / Forever fallback: HELPFUL|PLAYER catches player-cast HoTs
        --    (such as Priest Renew or Classic spell ranks) omitted by RAID_IN_COMBAT.
        if used < maxHoTs then
            local playerRaw = Auras.Fetch(unit, "HELPFUL|PLAYER", 16)
            for i = 1, #playerRaw do
                local aura = playerRaw[i]
                if isHoTAllowedInCombatFallback(aura, cfg) then
                    pushHoT(aura)
                    if used >= maxHoTs then break end
                end
            end
        end
    else
        local raw = Auras.Fetch(unit, "HELPFUL|PLAYER", 16)
        for i = 1, #raw do
            local aura = raw[i]
            if not isRaidBuffOutOfCombat(aura, cfg) then
                pushHoT(aura)
                if used >= maxHoTs then break end
            end
        end
    end

    hideUnused(slots, used)
    return used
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

    -- 3. Non-secret HARMFUL scan: catches dispellable types (Curse, Poison, Magic, Disease)
    --    directly from dispelName even while shapeshifted or when C-side filters omit a Classic spell.
    local allHarmful = nil
    if used < maxDebuffs then
        allHarmful = Auras.Fetch(unit, "HARMFUL", 16)
        if Spells.PlayerHasAnyDispel() then
            for i = 1, #allHarmful do
                local aura = allHarmful[i]
                if aura.dispelName ~= nil and not ns.IsSecret(aura.dispelName)
                    and Spells.CanPlayerDispelType(aura.dispelName) then
                    pushDebuff(aura, true)
                    if used >= maxDebuffs then break end
                end
            end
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
