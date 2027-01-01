local ns = MansaberTools

ns.SwingTimer = ns.SwingTimer or {}
local ST = ns.SwingTimer

local Tracker = {}
ST.Tracker = Tracker

local AUTO_SHOT_CLIP_SEC = 0.5
local PARRY_HASTE_REDUCTION = 0.40
local PARRY_HASTE_FLOOR = 0.20
local MIN_SWING_DURATION = 0.15
local FALLBACK_SWING_DEDUP_SEC = 0.08

-- Next-swing melee abilities that replace the next main-hand auto-attack.
-- Checked both by spell ID (Classic/Forever ranks) and by localized/English name.
local QUEUED_ABILITIES = {
    {
        name = "Heroic Strike",
        class = "WARRIOR",
        ids = { 78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286, 29707, 30324 },
    },
    {
        name = "Cleave",
        class = "WARRIOR",
        ids = { 845, 7369, 11608, 11609, 20569, 25231 },
    },
    {
        name = "Maul",
        class = "DRUID",
        ids = { 6807, 6808, 6809, 8972, 9745, 9880, 9881, 26996 },
    },
    {
        name = "Raptor Strike",
        class = "HUNTER",
        ids = { 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266, 27014 },
    },
}

local QUEUED_BY_ID = {}
local QUEUED_BY_LOWER_NAME = {}
for i = 1, #QUEUED_ABILITIES do
    local entry = QUEUED_ABILITIES[i]
    QUEUED_BY_LOWER_NAME[string.lower(entry.name)] = entry.name
    for j = 1, #entry.ids do
        QUEUED_BY_ID[entry.ids[j]] = entry.name
    end
end

local AUTO_SHOT_IDS = { [75] = true }
local WAND_SHOOT_IDS = { [5019] = true }

local function makeHandState(key)
    return {
        key = key,
        active = false,
        startTime = 0,
        endTime = 0,
        duration = 0,
        speed = 0,
        lastSwingAt = -100,
        source = "none",
    }
end

Tracker.hands = {
    mainhand = makeHandState("mainhand"),
    offhand = makeHandState("offhand"),
    ranged = makeHandState("ranged"),
}

Tracker.state = {
    inCombat = false,
    autoAttacking = false,
    autoShooting = false,
    wokeInCombat = false,
    outOfRange = false,
    dualWielding = false,
    playerClass = nil,
    rangedKind = "ranged", -- "autoshot" | "wand" | "ranged"
    lastSwingGroup = "melee", -- "melee" | "ranged"
    queuedAbility = nil,
    queuedBySend = nil,
    queuedSentAt = -100,
    lastParryHasteAt = -100,
}

Tracker.probeData = {
    lastPlayerSwing = nil,
    lastRangeUpdate = nil,
    lastUnitCombat = nil,
    playerSwingCount = 0,
}

local function nowTime()
    return (GetTime and GetTime()) or 0
end

local function cfg()
    return ns.db and ns.db.swingtimer
end

local function safeNumber(v)
    if v == nil or ns.IsSecret(v) or type(v) ~= "number" then
        return nil
    end
    if v ~= v or math.abs(v) == math.huge then
        return nil
    end
    return v
end

local function readPlayerClass()
    if not UnitClass then return nil end
    local ok, _, cls = pcall(UnitClass, "player")
    if ok and not ns.IsSecret(cls) and type(cls) == "string" then
        return cls
    end
    return nil
end

local function isWandEquipped()
    if not GetInventoryItemID then return false end
    local okId, itemID = pcall(GetInventoryItemID, "player", 18)
    if not okId or itemID == nil or ns.IsSecret(itemID) then
        return false
    end
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return false end
    local okInfo, _, _, _, _, _, classID, subclassID = pcall(getInstant, itemID)
    if not okInfo or ns.IsSecret(classID) or ns.IsSecret(subclassID) then
        return false
    end
    local weaponClass = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local wandSub = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Wand) or 19
    return classID == weaponClass and subclassID == wandSub
end

function Tracker:DetectRangedKind()
    local cls = self.state.playerClass or readPlayerClass()
    self.state.playerClass = cls
    if cls == "HUNTER" then
        self.state.rangedKind = "autoshot"
    elseif isWandEquipped() or cls == "MAGE" or cls == "PRIEST" or cls == "WARLOCK" then
        self.state.rangedKind = "wand"
    else
        self.state.rangedKind = "ranged"
    end
    return self.state.rangedKind
end

function Tracker:GetClipDuration()
    if self.state.rangedKind == "autoshot" then
        return AUTO_SHOT_CLIP_SEC
    end
    return 0
end

local function queryWeaponSpeeds()
    local mh, oh, ranged = nil, nil, nil
    if UnitAttackSpeed then
        local ok, rawMH, rawOH = pcall(UnitAttackSpeed, "player")
        if ok then
            mh = safeNumber(rawMH)
            oh = safeNumber(rawOH)
        end
    end
    if UnitRangedDamage then
        local ok, rawR = pcall(UnitRangedDamage, "player")
        if ok then
            ranged = safeNumber(rawR)
        end
    end
    return mh, oh, ranged
end

local function scaleActiveHand(hand, newSpeed, t)
    if not hand or not newSpeed or newSpeed < MIN_SWING_DURATION then return end
    local oldSpeed = hand.speed
    hand.speed = newSpeed
    if not hand.active or hand.duration <= 0 then return end
    local rem = hand.endTime - t
    if rem <= 0 then return end
    local base = (oldSpeed and oldSpeed >= MIN_SWING_DURATION) and oldSpeed or hand.duration
    if math.abs(newSpeed - base) <= 0.01 then return end
    local ratio = newSpeed / base
    local newRem = math.max(0.02, rem * ratio)
    local newDur = math.max(newRem, newSpeed)
    hand.duration = newDur
    hand.endTime = t + newRem
    hand.startTime = hand.endTime - newDur
end

function Tracker:RefreshSpeeds(t)
    t = t or nowTime()
    self:DetectRangedKind()
    local mh, oh, ranged = queryWeaponSpeeds()
    if mh and mh >= MIN_SWING_DURATION then
        scaleActiveHand(self.hands.mainhand, mh, t)
    end
    if oh and oh >= MIN_SWING_DURATION then
        self.state.dualWielding = true
        scaleActiveHand(self.hands.offhand, oh, t)
    elseif oh ~= nil then
        -- Explicit 0/non-positive offhand speed means not dual-wielding
        self.state.dualWielding = false
        self.hands.offhand.speed = 0
        self.hands.offhand.active = false
    elseif mh ~= nil then
        -- UnitAttackSpeed returned numeric MH and nil OH -> not dual-wielding
        self.state.dualWielding = false
        self.hands.offhand.speed = 0
        self.hands.offhand.active = false
    end
    if ranged and ranged >= MIN_SWING_DURATION then
        scaleActiveHand(self.hands.ranged, ranged, t)
    end
end

function Tracker:ResolveSwingHand(swingType)
    if swingType == nil or ns.IsSecret(swingType) then
        return nil
    end
    local pst = Enum and Enum.PlayerSwingType
    if type(swingType) == "number" then
        local mhVal = (pst and pst.MainHand) or 0
        local ohVal = (pst and pst.OffHand) or 1
        local rgVal = (pst and pst.Ranged) or 2
        if swingType == mhVal then return "mainhand" end
        if swingType == ohVal then return "offhand" end
        if swingType == rgVal then return "ranged" end
        return nil
    end
    if type(swingType) == "string" then
        local low = string.lower(swingType)
        if low == "mainhand" or low == "mh" or low == "main_hand" then return "mainhand" end
        if low == "offhand" or low == "oh" or low == "off_hand" then return "offhand" end
        if low == "ranged" or low == "autoshot" or low == "wand" then return "ranged" end
    end
    return nil
end

function Tracker:StartSwing(handKey, durationSec, source, t)
    t = t or nowTime()
    local hand = self.hands[handKey]
    if not hand then return false end

    local dur = safeNumber(durationSec)
    if not dur or dur < MIN_SWING_DURATION then
        if hand.speed and hand.speed >= MIN_SWING_DURATION then
            dur = hand.speed
        else
            local mh, oh, rg = queryWeaponSpeeds()
            if handKey == "mainhand" then dur = mh
            elseif handKey == "offhand" then dur = oh
            elseif handKey == "ranged" then dur = rg
            end
        end
    end
    if not dur or dur < MIN_SWING_DURATION then
        return false
    end

    hand.active = true
    hand.startTime = t
    hand.duration = dur
    hand.endTime = t + dur
    hand.speed = dur
    hand.lastSwingAt = t
    hand.source = source or "unknown"

    self.state.wokeInCombat = true
    if handKey == "offhand" then
        self.state.dualWielding = true
        self.state.lastSwingGroup = "melee"
    elseif handKey == "mainhand" then
        self.state.lastSwingGroup = "melee"
        -- Main-hand swing consumes any pending send-tracked next-swing ability;
        -- re-verify with IsCurrentSpell in case the player immediately re-queued.
        self.state.queuedBySend = nil
        self:RefreshQueuedAbility()
    elseif handKey == "ranged" then
        self.state.lastSwingGroup = "ranged"
        self:DetectRangedKind()
    end

    return true
end

function Tracker:OnPlayerSwing(rawDuration, rawType, t)
    t = t or nowTime()
    self.probeData.playerSwingCount = self.probeData.playerSwingCount + 1
    self.probeData.lastPlayerSwing = {
        at = t,
        durationType = type(rawDuration),
        durationSecret = ns.IsSecret(rawDuration),
        duration = safeNumber(rawDuration),
        swingTypeType = type(rawType),
        swingTypeSecret = ns.IsSecret(rawType),
        swingType = (not ns.IsSecret(rawType)) and rawType or nil,
    }

    local handKey = self:ResolveSwingHand(rawType)
    if not handKey then
        -- If swingType was omitted or unknown, fall back to mainhand unless actively auto-shooting.
        handKey = (self.state.autoShooting and not self.state.autoAttacking) and "ranged" or "mainhand"
    end
    return self:StartSwing(handKey, rawDuration, "PLAYER_SWING", t)
end

function Tracker:OnRangeUpdate(arg1, arg2, t)
    t = t or nowTime()
    self.probeData.lastRangeUpdate = {
        at = t,
        arg1Type = type(arg1),
        arg1Secret = ns.IsSecret(arg1),
        arg1 = (not ns.IsSecret(arg1)) and arg1 or nil,
        arg2Type = type(arg2),
        arg2Secret = ns.IsSecret(arg2),
        arg2 = (not ns.IsSecret(arg2)) and arg2 or nil,
    }

    local inRange = nil
    if not ns.IsSecret(arg1) and type(arg1) == "boolean" then
        inRange = arg1
    elseif not ns.IsSecret(arg2) and type(arg2) == "boolean" then
        inRange = arg2
    end
    if inRange ~= nil then
        self.state.outOfRange = not inRange
        return true
    end
    return false
end

function Tracker:OnUnitCombat(unit, action, t)
    t = t or nowTime()
    if ns.IsSecret(unit) or unit ~= "player" then return false end
    local safeAction = ns.SafeString(action)
    self.probeData.lastUnitCombat = {
        at = t,
        action = safeAction,
        actionSecret = ns.IsSecret(action),
    }
    if safeAction ~= "PARRY" then return false end

    local c = cfg()
    if c and c.parryHaste == false then return false end

    local mh = self.hands.mainhand
    if not mh.active or mh.duration <= 0 then return false end
    local rem = mh.endTime - t
    local floorRem = mh.duration * PARRY_HASTE_FLOOR
    if rem <= floorRem then return false end

    local reduced = math.max(floorRem, rem - (mh.duration * PARRY_HASTE_REDUCTION))
    mh.endTime = t + reduced
    mh.startTime = mh.endTime - mh.duration
    self.state.lastParryHasteAt = t
    return true
end

local function isSpellCurrent(idOrName)
    if C_Spell and C_Spell.IsCurrentSpell then
        local ok, cur = pcall(C_Spell.IsCurrentSpell, idOrName)
        if ok and not ns.IsSecret(cur) and cur == true then
            return true
        end
    end
    if IsCurrentSpell then
        local ok, cur = pcall(IsCurrentSpell, idOrName)
        if ok and not ns.IsSecret(cur) and cur == true then
            return true
        end
    end
    return false
end

local function identifyQueuedAbility(spellID, spellName)
    if spellID and not ns.IsSecret(spellID) and QUEUED_BY_ID[spellID] then
        return QUEUED_BY_ID[spellID]
    end
    local safeName = ns.SafeString(spellName)
    if safeName and safeName ~= "" then
        local match = QUEUED_BY_LOWER_NAME[string.lower(safeName)]
        if match then return match end
    end
    return nil
end

local function lookupSpellName(spellID)
    if not spellID or ns.IsSecret(spellID) then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and not ns.IsSecret(info.name) then
            return info.name
        end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and not ns.IsSecret(name) then
            return name
        end
    end
    return nil
end

function Tracker:RefreshQueuedAbility()
    local c = cfg()
    if c and c.showQueued == false then
        self.state.queuedAbility = nil
        return nil
    end

    local cls = self.state.playerClass or readPlayerClass()
    self.state.playerClass = cls
    local found = nil
    local apiAvailable = (C_Spell and C_Spell.IsCurrentSpell ~= nil) or (IsCurrentSpell ~= nil)

    if apiAvailable then
        for i = 1, #QUEUED_ABILITIES do
            local entry = QUEUED_ABILITIES[i]
            if not cls or cls == entry.class then
                if isSpellCurrent(entry.name) then
                    found = entry.name
                    break
                end
                for j = 1, #entry.ids do
                    if isSpellCurrent(entry.ids[j]) then
                        found = entry.name
                        break
                    end
                end
                if found then break end
            end
        end
    end

    if not found and self.state.queuedBySend then
        local age = nowTime() - self.state.queuedSentAt
        if not apiAvailable and age >= 0 and age <= 6.0 then
            found = self.state.queuedBySend
        else
            self.state.queuedBySend = nil
        end
    end

    self.state.queuedAbility = found
    return found
end

function Tracker:OnSpellSent(unit, spellID, t)
    if ns.IsSecret(unit) or unit ~= "player" then return false end
    t = t or nowTime()
    local name = lookupSpellName(spellID)
    local ability = identifyQueuedAbility(spellID, name)
    if ability then
        self.state.queuedBySend = ability
        self.state.queuedSentAt = t
        local c = cfg()
        if not c or c.showQueued ~= false then
            self.state.queuedAbility = ability
        end
        return true
    end
    return false
end

function Tracker:OnSpellSucceeded(unit, spellID, t)
    if ns.IsSecret(unit) or unit ~= "player" then return false end
    t = t or nowTime()
    local safeID = safeNumber(spellID)
    local name = lookupSpellName(safeID)

    local ability = identifyQueuedAbility(safeID, name)
    if ability then
        -- Next-swing ability landed: clear queue and ensure MH timer resets if PLAYER_SWING didn't fire.
        self.state.queuedBySend = nil
        self.state.queuedAbility = nil
        if (t - self.hands.mainhand.lastSwingAt) > FALLBACK_SWING_DEDUP_SEC then
            self:StartSwing("mainhand", nil, "SPELLCAST_NEXT_SWING", t)
        end
        return true
    end

    local isAutoShot = (safeID and AUTO_SHOT_IDS[safeID]) or (name == "Auto Shot")
    local isWand = (safeID and WAND_SHOOT_IDS[safeID]) or (name == "Shoot")
    if isAutoShot or isWand then
        self.state.rangedKind = isAutoShot and "autoshot" or "wand"
        if (t - self.hands.ranged.lastSwingAt) > FALLBACK_SWING_DEDUP_SEC then
            self:StartSwing("ranged", nil, isAutoShot and "AUTOSHOT_FALLBACK" or "WAND_FALLBACK", t)
        end
        return true
    end

    return false
end

function Tracker:OnCombatChanged(inCombat, t)
    t = t or nowTime()
    self.state.inCombat = inCombat == true
    if not self.state.inCombat then
        self.state.outOfRange = false
        self.state.queuedAbility = nil
        self.state.queuedBySend = nil
        if not self:AnyHandTicking(t) then
            self.state.wokeInCombat = false
        end
    end
end

function Tracker:OnAutoAttackChanged(active)
    self.state.autoAttacking = active == true
    if self.state.autoAttacking then
        self.state.wokeInCombat = true
        self.state.lastSwingGroup = "melee"
    else
        self.state.outOfRange = false
    end
end

function Tracker:OnAutoShootChanged(active)
    self.state.autoShooting = active == true
    if self.state.autoShooting then
        self.state.wokeInCombat = true
        self.state.lastSwingGroup = "ranged"
        self:DetectRangedKind()
    end
end

function Tracker:Tick(t)
    t = t or nowTime()
    local anyTicking = false
    for _, hand in pairs(self.hands) do
        if hand.active then
            if t >= hand.endTime then
                hand.active = false
            else
                anyTicking = true
            end
        end
    end
    if not anyTicking and not self.state.inCombat and not self.state.autoAttacking and not self.state.autoShooting then
        self.state.wokeInCombat = false
    end
    return anyTicking
end

function Tracker:AnyHandTicking(t)
    t = t or nowTime()
    for _, hand in pairs(self.hands) do
        if hand.active and t < hand.endTime then
            return true
        end
    end
    return false
end

function Tracker:GetHandProgress(handKey, t)
    t = t or nowTime()
    local hand = self.hands[handKey]
    if not hand then
        return { active = false, remaining = 0, duration = 0, progress = 1, speed = 0 }
    end
    local dur = hand.duration > 0 and hand.duration or hand.speed
    if hand.active and hand.duration > 0 and t < hand.endTime then
        local rem = math.max(0, hand.endTime - t)
        local prog = math.max(0, math.min(1, (t - hand.startTime) / hand.duration))
        return {
            active = true,
            remaining = rem,
            duration = hand.duration,
            progress = prog,
            speed = hand.speed > 0 and hand.speed or hand.duration,
        }
    end
    return {
        active = false,
        remaining = 0,
        duration = dur,
        progress = 1,
        speed = hand.speed,
    }
end

function Tracker:ShouldShowBars(t)
    t = t or nowTime()
    local c = cfg()
    local mode = (c and c.visibilityMode) or "combat_active"
    local anyTicking = self:AnyHandTicking(t)

    if mode == "always" then
        local active = anyTicking or self.state.inCombat or self.state.autoAttacking or self.state.autoShooting
        return true, active
    end
    if mode == "swinging_only" then
        return anyTicking, anyTicking
    end
    -- Default: "combat_active" (Wake on Attack)
    if anyTicking then
        return true, true
    end
    if self.state.inCombat and self.state.wokeInCombat then
        return true, true
    end
    if self.state.autoAttacking or self.state.autoShooting then
        return true, true
    end
    return false, false
end

function Tracker:SetRangeCheckEnabled(enabled)
    if C_SwingTimer and C_SwingTimer.EnableRangeCheck then
        local mhVal = (Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand) or 0
        pcall(C_SwingTimer.EnableRangeCheck, mhVal, enabled == true)
    end
end

function Tracker:Reset()
    for key in pairs(self.hands) do
        self.hands[key] = makeHandState(key)
    end
    self.state.inCombat = (UnitAffectingCombat and pcall(UnitAffectingCombat, "player") and UnitAffectingCombat("player") == true) or false
    self.state.autoAttacking = false
    self.state.autoShooting = false
    self.state.wokeInCombat = false
    self.state.outOfRange = false
    self.state.queuedAbility = nil
    self.state.queuedBySend = nil
    self.state.queuedSentAt = -100
    self:RefreshSpeeds(nowTime())
end

function Tracker:Probe()
    local mh, oh, rg = queryWeaponSpeeds()
    local pst = Enum and Enum.PlayerSwingType
    local pstStr = pst
        and string.format("MH=%s OH=%s Ranged=%s", tostring(pst.MainHand), tostring(pst.OffHand), tostring(pst.Ranged))
        or "absent"
    local lp = self.probeData.lastPlayerSwing
    local lpStr = lp
        and string.format("count=%d dur=%s(%s%s) type=%s(%s%s)",
            self.probeData.playerSwingCount,
            tostring(lp.duration), lp.durationType, lp.durationSecret and ",SECRET" or "",
            tostring(lp.swingType), lp.swingTypeType, lp.swingTypeSecret and ",SECRET" or "")
        or "none yet (swing once to capture)"
    local lr = self.probeData.lastRangeUpdate
    local lrStr = lr
        and string.format("a1=%s(%s%s) a2=%s(%s%s)",
            tostring(lr.arg1), lr.arg1Type, lr.arg1Secret and ",SECRET" or "",
            tostring(lr.arg2), lr.arg2Type, lr.arg2Secret and ",SECRET" or "")
        or "none yet"
    local castLoaded = ns.IsLoaded("castbar") and ns.Enabled("castbar") and "active" or (ns.IsLoaded("castbar") and "paused" or "not loaded")
    local lines = {
        string.format("SwingTimer Probe | Class=%s | Ranged=%s | DW=%s | CastBar=%s",
            tostring(self.state.playerClass or readPlayerClass() or "?"),
            tostring(self.state.rangedKind),
            tostring(self.state.dualWielding),
            castLoaded),
        string.format("  Enum.PlayerSwingType: %s | Speeds: MH=%s OH=%s Ranged=%s",
            pstStr, tostring(mh or "nil"), tostring(oh or "nil"), tostring(rg or "nil")),
        string.format("  PLAYER_SWING: %s", lpStr),
        string.format("  PLAYER_SWING_RANGE_UPDATE: %s | OutOfRange=%s | Queued=%s",
            lrStr, tostring(self.state.outOfRange), tostring(self.state.queuedAbility or "none")),
        string.format("  IsCurrentSpell=%s | C_Spell.IsCurrentSpell=%s",
            tostring(IsCurrentSpell ~= nil),
            tostring(C_Spell ~= nil and C_Spell.IsCurrentSpell ~= nil)),
    }
    return lines
end
