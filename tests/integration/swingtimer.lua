local H = dofile("tests/harness.lua")

local function stepUpdate(frame, dt)
    if dt and dt > 0 then
        H.advance(dt)
    end
    local fn = frame and frame:GetScript("OnUpdate")
    if fn then fn(frame, dt or 0) end
end

-- 1. Paused (opt-in) by default, persists when enabled, and starts centered on screen
do
    local n = H.load()
    local run = SlashCmdList.MANSABER
    assert(n.IsLoaded("swingtimer"))
    assert(not n.Enabled("swingtimer"))
    assert(n.Manifest:StatusOf("swingtimer") == "paused")

    -- Ignored while paused: PLAYER_SWING does not spawn or show frame; unlock reminds user to enable
    H.fire("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    assert(not n.SwingTimer.frame or not n.SwingTimer.frame:IsShown())
    run("swing unlock")
    assert(not n.SwingTimer.preview.active)
    assert(H.printed[#H.printed]:find("paused", 1, true))

    -- Opt in via /mansaber swing on -> defaults centered on screen (CENTER, 0, 0)
    run("swing on")
    assert(n.Enabled("swingtimer"))
    assert(n.SwingTimer.frame ~= nil)
    local pt, relTo, relPt, x, y = n.SwingTimer.frame:GetPoint()
    assert(pt == "CENTER" and relTo == _G.UIParent and relPt == "CENTER" and x == 0 and y == 0)
    assert(n.SwingTimer.frame:GetWidth() == 208)

    -- Optional Below Cast Bar anchor snaps cleanly to CastBar.frame
    n.db.swingtimer.anchorMode = "below_castbar"
    n.SwingTimer:SyncLayout()
    local cbPt, cbRel, cbRelPt, _, cbY = n.SwingTimer.frame:GetPoint()
    assert(cbPt == "TOP" and cbRel == n.CastBar.frame and cbRelPt == "BOTTOM" and cbY == -4)

    -- Enabled state survives reload
    local reloaded = H.load(n.db)
    assert(reloaded.Enabled("swingtimer"))
    assert(#H.errors == 0, H.errors[1])
end

-- 2. Main-Hand + Off-Hand dual-wield tracking via PLAYER_SWING, mid-swing haste rescaling, speed & drain
do
    local n = H.load()
    n.SetEnabled("swingtimer", true)
    local st = n.SwingTimer
    H.attackSpeedMH = 2.6
    H.attackSpeedOH = 1.8
    H.fire("UNIT_ATTACK_SPEED", "player")
    assert(st.Tracker.state.dualWielding == true)

    H.clock = 100.0
    H.fire("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    H.fire("PLAYER_SWING", 1.8, Enum.PlayerSwingType.OffHand)
    assert(st.frame:IsShown())
    assert(st.rows[1]:IsShown() and st.rows[2]:IsShown() and not st.rows[3]:IsShown())
    -- 2 rows of 14px + 2px gap = 30px
    assert(st.frame:GetHeight() == 30)
    assert(st.rows[1].leftText:GetText() == "MH")
    assert(st.rows[2].leftText:GetText() == "OH")
    assert(st.rows[1].rightText:GetText() == "2.6")
    assert(st.rows[2].rightText:GetText() == "1.8")

    -- Advance 1.3s -> MH halfway (0.50, 1.3s left), OH 0.5s left
    stepUpdate(st.frame, 1.3)
    assert(st.rows[1].bar:GetValue() > 0.49 and st.rows[1].bar:GetValue() < 0.51)
    assert(st.rows[1].rightText:GetText() == "1.3")
    assert(st.rows[1].spark:IsShown())
    assert(st.rows[2].rightText:GetText() == "0.5")

    -- Mid-swing haste buff (e.g. Flurry / Slice and Dice): MH 2.6 -> 1.8 scales remaining 1.3 * (1.8/2.6) = 0.9s
    H.attackSpeedMH = 1.8
    H.fire("UNIT_ATTACK_SPEED", "player")
    local mhProg = st.Tracker:GetHandProgress("mainhand", H.clock)
    assert(mhProg.active and mhProg.remaining > 0.88 and mhProg.remaining < 0.92)
    assert(mhProg.progress > 0.49 and mhProg.progress < 0.51)

    -- Show weapon speed + Drain direction
    n.db.swingtimer.showSpeed = true
    n.db.swingtimer.barDirection = "drain"
    st:RefreshVisibility(H.clock)
    assert(st.rows[1].leftText:GetText() == "MH (1.8s)")
    assert(st.rows[1].bar:GetValue() > 0.49 and st.rows[1].bar:GetValue() < 0.51)

    -- Advance 0.45s more -> progress 0.75, so drain bar value is 0.25
    stepUpdate(st.frame, 0.45)
    assert(st.rows[1].bar:GetValue() > 0.23 and st.rows[1].bar:GetValue() < 0.27)

    -- Hide text toggle works
    n.db.swingtimer.showText = false
    st:RefreshVisibility(H.clock)
    assert(not st.rows[1].leftText:IsShown() and not st.rows[1].rightText:IsShown())
    assert(#H.errors == 0, H.errors[1])
end

-- 3. Queued next-swing highlight, Parry-Haste, and Out-of-Range feedback
do
    local n = H.load()
    H.units.player = { class = "WARRIOR" }
    n.SetEnabled("swingtimer", true)
    local st = n.SwingTimer

    H.clock = 200.0
    H.fire("PLAYER_ENTER_COMBAT")
    H.fire("PLAYER_SWING", 3.0, Enum.PlayerSwingType.MainHand)
    assert(st.rows[1].leftText:GetText() == "MH")

    -- Queue Heroic Strike via IsCurrentSpell + CURRENT_SPELL_CAST_CHANGED
    H.currentSpells["Heroic Strike"] = true
    H.fire("CURRENT_SPELL_CAST_CHANGED")
    assert(st.Tracker.state.queuedAbility == "Heroic Strike")
    assert(st.rows[1].leftText:GetText() == "Heroic Strike")
    local col = st.rows[1].bar._barColor
    assert(col and col[1] > 0.85 and col[2] > 0.60) -- gold highlight

    -- Parry-haste: at t=200.6 (2.4s left of 3.0s), player parries -> -40% of 3.0s (-1.2s) -> 1.2s left
    H.advance(0.6)
    H.fire("UNIT_COMBAT", "player", "PARRY", "", 0, 0)
    local afterParry1 = st.Tracker:GetHandProgress("mainhand", H.clock)
    assert(afterParry1.remaining > 1.18 and afterParry1.remaining < 1.22)

    -- Second parry right away clamps at 20% floor (0.6s of 3.0s)
    H.fire("UNIT_COMBAT", "player", "PARRY", "", 0, 0)
    local afterParry2 = st.Tracker:GetHandProgress("mainhand", H.clock)
    assert(afterParry2.remaining > 0.58 and afterParry2.remaining < 0.62)

    -- Third parry at floor does not shorten below 20%
    H.fire("UNIT_COMBAT", "player", "PARRY", "", 0, 0)
    local afterParry3 = st.Tracker:GetHandProgress("mainhand", H.clock)
    assert(afterParry3.remaining > 0.58 and afterParry3.remaining < 0.62)

    -- Landing next swing clears queued ability when IsCurrentSpell is false
    H.currentSpells["Heroic Strike"] = nil
    H.fire("PLAYER_SWING", 3.0, Enum.PlayerSwingType.MainHand)
    assert(st.Tracker.state.queuedAbility == nil)
    assert(st.rows[1].leftText:GetText() == "MH")

    -- Out-of-range via PLAYER_SWING_RANGE_UPDATE
    H.fire("PLAYER_SWING_RANGE_UPDATE", false)
    assert(st.Tracker.state.outOfRange == true)
    local oorCol = st.rows[1].bar._barColor
    assert(oorCol and oorCol[1] > 0.65 and oorCol[2] < 0.30) -- crimson tint
    -- 2-arg form (unit, inRange) clears OOR cleanly
    H.fire("PLAYER_SWING_RANGE_UPDATE", "player", true)
    assert(st.Tracker.state.outOfRange == false)

    -- Disable parryHaste option -> ignores parry events
    n.db.swingtimer.parryHaste = false
    H.clock = 210.0
    H.fire("PLAYER_SWING", 3.0, Enum.PlayerSwingType.MainHand)
    H.advance(0.5)
    H.fire("UNIT_COMBAT", "player", "PARRY", "", 0, 0)
    local unchanged = st.Tracker:GetHandProgress("mainhand", H.clock)
    assert(unchanged.remaining > 2.48 and unchanged.remaining < 2.52)

    -- Fallback send-based queue detection works when IsCurrentSpell API is unavailable
    local savedIsCur, savedCSpellCur = _G.IsCurrentSpell, _G.C_Spell.IsCurrentSpell
    _G.IsCurrentSpell = nil
    _G.C_Spell.IsCurrentSpell = nil
    H.spells[6807] = "Maul"
    H.fire("UNIT_SPELLCAST_SENT", "player", "Mob", "c-maul", 6807)
    assert(st.Tracker.state.queuedAbility == "Maul")
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c-maul", 6807)
    assert(st.Tracker.state.queuedAbility == nil)
    _G.IsCurrentSpell, _G.C_Spell.IsCurrentSpell = savedIsCur, savedCSpellCur
    assert(#H.errors == 0, H.errors[1])
end

-- 4. Hunter Auto Shot clip zone, separate melee-weaving bar, and caster Wand fallback
do
    local n = H.load()
    H.units.player = { class = "HUNTER" }
    H.rangedSpeed = 2.8
    n.SetEnabled("swingtimer", true)
    local st = n.SwingTimer

    H.clock = 300.0
    H.fire("START_AUTOREPEAT_SPELL")
    H.fire("PLAYER_SWING", 2.8, Enum.PlayerSwingType.Ranged)
    assert(st.frame:IsShown())
    assert(st.rows[1].leftText:GetText() == "Auto Shot")
    assert(st.rows[1].bar.clip:IsShown())
    assert(st.rows[1].bar.clip:GetPoint() == "TOPRIGHT")

    -- Drain mode moves Hunter clip zone to LEFT end
    n.db.swingtimer.barDirection = "drain"
    st:RefreshVisibility(H.clock)
    assert(st.rows[1].bar.clip:GetPoint() == "TOPLEFT")
    n.db.swingtimer.barDirection = "fill"

    -- Separate Ranged bar (melee weaving): shows MH + Ranged simultaneously
    n.db.swingtimer.separateRanged = true
    H.fire("PLAYER_SWING", 3.4, Enum.PlayerSwingType.MainHand)
    assert(st.rows[1]:IsShown() and st.rows[2]:IsShown())
    assert(st.rows[1].leftText:GetText() == "MH")
    assert(st.rows[2].leftText:GetText() == "Auto Shot")
    assert(st.rows[2].bar.clip:IsShown())

    -- Caster Wand fallback via UNIT_SPELLCAST_SUCCEEDED (Shoot = 5019) has NO red clip zone
    local nPriest = H.load()
    H.units.player = { class = "PRIEST" }
    H.rangedSpeed = 1.6
    H.spells[5019] = "Shoot"
    nPriest.SetEnabled("swingtimer", true)
    local pst = nPriest.SwingTimer
    H.clock = 400.0
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "wand-1", 5019)
    assert(pst.frame:IsShown())
    assert(pst.rows[1].leftText:GetText() == "Wand")
    assert(not pst.rows[1].bar.clip:IsShown())
    assert(pst.Tracker:GetHandProgress("ranged", H.clock).duration == 1.6)
    assert(#H.errors == 0, H.errors[1])
end

-- 5. Wake on Attack (caster silence in combat), visibility modes, and smooth fade
do
    local n = H.load()
    H.units.player = { class = "PRIEST" }
    n.SetEnabled("swingtimer", true)
    local st = n.SwingTimer

    -- Entering combat as a caster without attacking/wanding keeps Swing Timer hidden!
    H.clock = 500.0
    H.setCombat(true)
    assert(not st.frame:IsShown())

    -- Once the player starts attacking or swings, bar wakes up
    H.fire("PLAYER_ENTER_COMBAT")
    assert(st.frame:IsShown() and st.frame:GetAlpha() == 1.0)
    H.fire("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    stepUpdate(st.frame, 2.1) -- swing finishes while still auto-attacking in combat -> stays shown (Ready)
    assert(st.frame:IsShown() and st.rows[1].rightText:GetText() == "Ready")

    -- Leave combat & stop attacking -> fades smoothly over 0.35s then hides and stops OnUpdate
    H.fire("PLAYER_LEAVE_COMBAT")
    H.setCombat(false)
    assert(st.fade.active == true)
    stepUpdate(st.frame, 0.40)
    assert(not st.frame:IsShown() and not st.fade.active)
    assert(st.frame:GetScript("OnUpdate") == nil)

    -- Only While Swinging mode hides immediately after swing ends even while in combat
    n.db.swingtimer.visibilityMode = "swinging_only"
    H.setCombat(true)
    H.fire("PLAYER_ENTER_COMBAT")
    assert(not st.frame:IsShown())
    H.fire("PLAYER_SWING", 1.5, Enum.PlayerSwingType.MainHand)
    assert(st.frame:IsShown())
    stepUpdate(st.frame, 1.6)
    assert(st.fade.active == true)
    stepUpdate(st.frame, 0.40)
    assert(not st.frame:IsShown())
    H.fire("PLAYER_LEAVE_COMBAT")
    H.setCombat(false)

    -- Always Visible mode shows dimmed out of combat (0.35) and full alpha in combat
    n.db.swingtimer.visibilityMode = "always"
    st:RefreshVisibility(H.clock)
    assert(st.frame:IsShown() and st.frame:GetAlpha() < 0.4)
    H.setCombat(true)
    assert(st.frame:GetAlpha() == 1.0)
    H.setCombat(false)
    assert(#H.errors == 0, H.errors[1])
end

-- 6. Standalone (without CastBar) centers by default, snaps to PlayerCastingBarFrame on request, Edit Mode sync & secret-value safety
do
    local n = H.load(nil, nil, nil, { "MansaberTools_SwingTimer" })
    n.SetEnabled("swingtimer", true)
    local st = n.SwingTimer
    local blizz = _G.PlayerCastingBarFrame
    local em = _G.EditModeManagerFrame

    local pt0, relTo0 = st.frame:GetPoint()
    assert(pt0 == "CENTER" and relTo0 == _G.UIParent)

    -- Below Cast Bar option snaps to Blizzard PlayerCastingBarFrame when CastBar isn't loaded
    n.db.swingtimer.anchorMode = "below_castbar"
    st:SyncLayout()
    local pt, relTo = st.frame:GetPoint()
    assert(pt == "TOP" and relTo == blizz)

    -- Above Cast Bar option flips anchor point cleanly
    n.db.swingtimer.anchorMode = "above_castbar"
    st:SyncLayout()
    local pt2, relTo2, relPt2 = st.frame:GetPoint()
    assert(pt2 == "BOTTOM" and relTo2 == blizz and relPt2 == "TOP")

    -- Edit Mode hides bar while open, then picks up new Blizzard castbar scale on close
    n.db.swingtimer.visibilityMode = "always"
    st:RefreshVisibility(H.clock)
    assert(st.frame:IsShown())
    em:Show()
    assert(not st.frame:IsShown())
    blizz:SetScale(1.25)
    em:Hide()
    assert(st.frame:GetScale() == 1.25)

    -- Secret values in Forever 16001 events never throw errors
    H.attackSpeedMH = H.secret(2.6)
    H.attackSpeedOH = H.secret(1.8)
    H.fire("UNIT_ATTACK_SPEED", "player")
    H.fire("PLAYER_SWING", H.secret(2.6), H.secret(0))
    H.fire("PLAYER_SWING_RANGE_UPDATE", H.secret(false))
    H.fire("UNIT_COMBAT", H.secret("player"), H.secret("PARRY"))
    H.fire("UNIT_SPELLCAST_SENT", H.secret("player"), "Mob", "c", H.secret(78))
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", H.secret("c"), H.secret(75))

    -- Probe & diag commands run cleanly
    SlashCmdList.MANSABER("swing probe")
    SlashCmdList.MANSABER("diag")
    assert(#H.errors == 0, H.errors[1])
end

-- 7. Controller Unlock Preview, D-Pad nudge, sample cycle, X reset, B lock, combat exit & Settings search
do
    local n = H.load()
    local run = SlashCmdList.MANSABER
    local listener = assert(n.Controller.listener)
    local st = n.SwingTimer

    run("swing on")
    -- Normal combat swing must NOT mark an open controller window (never steals B or blocks Fishing)
    H.fire("PLAYER_SWING", 2.5, Enum.PlayerSwingType.MainHand)
    assert(st.frame:IsShown() and not n.Controller:AnyWindowShown())

    -- Unlock preview via slash command
    run("swing unlock")
    assert(st.preview.active and st.frame:IsShown() and st.previewOverlay:IsShown())
    assert(n.Controller:AnyWindowShown())
    assert(st.rows[1].leftText:GetText() == "Heroic Strike")

    -- D-Pad nudge switches to custom position and moves 1px
    local origY = n.db.ui.swingtimer.y
    listener:GetScript("OnGamePadButtonDown")(listener, "PADDUP")
    assert(n.db.swingtimer.anchorMode == "custom")
    assert(n.db.ui.swingtimer.y == origY + 1)

    -- LB toggles 10px coarse step
    listener:GetScript("OnGamePadButtonDown")(listener, "PADLSHOULDER")
    listener:GetScript("OnGamePadButtonDown")(listener, "PADDRIGHT")
    assert(n.db.ui.swingtimer.x == 10)

    -- A cycles preview samples: melee_queue -> dual_wield -> hunter_clip -> out_of_range
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD1")
    assert(st.preview.mode == "dual_wield" and st.rows[1]:IsShown() and st.rows[2]:IsShown())
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD1")
    assert(st.preview.mode == "hunter_clip" and st.rows[1].bar.clip:IsShown())
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD1")
    assert(st.preview.mode == "out_of_range")

    -- X resets back to center of screen (CENTER, 0, 0)
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD3")
    assert(n.db.swingtimer.anchorMode == "custom")
    assert(n.db.ui.swingtimer.point == "CENTER" and n.db.ui.swingtimer.x == 0 and n.db.ui.swingtimer.y == 0)

    -- B locks & closes preview
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD2")
    assert(not st.preview.active and not st.previewOverlay:IsShown())
    assert(not n.Controller:AnyWindowShown())

    -- Combat entry auto-closes unlock preview immediately
    run("swing unlock")
    assert(st.preview.active)
    H.setCombat(true)
    assert(not st.preview.active and not st.previewOverlay:IsShown())
    H.setCombat(false)

    -- Disabling cleanly hides frame and resets state
    run("swing off")
    assert(not n.Enabled("swingtimer") and not st.frame:IsShown())

    -- Cross-module Settings search discovers Swing Timer options
    local parryHits = n.SettingsUI:SearchSettings("parry")
    assert(#parryHits > 0 and parryHits[1].moduleKey == "swingtimer")
    local clipHits = n.SettingsUI:SearchSettings("autoshot")
    assert(#clipHits > 0 and clipHits[1].moduleKey == "swingtimer")
    assert(#H.errors == 0, H.errors[1])
end

print("swingtimer tests passed")
