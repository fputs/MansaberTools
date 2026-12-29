local H = dofile("tests/harness.lua")

local function stepUpdate(frame, dt)
    if dt and dt > 0 then
        H.advance(dt)
    end
    local fn = frame:GetScript("OnUpdate")
    if fn then fn(frame, dt or 0) end
end

-- 1. Normal cast lifecycle, compact default footprint, time formatting, lag safezone & pushback
do
    local n = H.load()
    local cb = n.CastBar
    assert(n.Enabled("castbar"))
    assert(cb.frame ~= nil)

    -- Default footprint matches Blizzard's default castbar (~208x22) and follows PlayerCastingBarFrame
    assert(cb.frame:GetWidth() == 208 and cb.frame:GetHeight() == 22)
    local pt, relTo = cb.frame:GetPoint()
    assert(pt == "CENTER" and relTo == _G.PlayerCastingBarFrame)
    assert(_G.PlayerCastingBarFrame:GetAlpha() == 0)

    -- Send -> Start cast with 60ms RTT
    H.clock = 100.0
    H.fire("UNIT_SPELLCAST_SENT", "player", "Target", "cast-1", 133)
    H.clock = 100.06
    H.casting = {
        name = "Fireball",
        icon = 135812,
        startMS = 100060,
        endMS = 102560, -- 2.5s cast
        castGUID = "cast-1",
        spellID = 133,
    }
    H.fire("UNIT_SPELLCAST_START", "player", "cast-1", 133)

    assert(cb.frame:IsShown())
    assert(cb.state.mode == "cast")
    assert(cb.frame.spellText:GetText() == "Fireball")
    assert(cb.frame.timeText:GetText():find("2.5/2.5", 1, true))
    assert(cb.frame.timeText:GetText():find("+60ms", 1, true))

    -- Quartz safezone on normal cast anchors to RIGHT side
    assert(cb.frame.bar.lag:IsShown())
    local lagPt = cb.frame.bar.lag:GetPoint()
    assert(lagPt == "TOPRIGHT")

    -- Advance 1.1s -> remaining 1.4 / 2.5
    stepUpdate(cb.frame, 1.1)
    assert(cb.frame.timeText:GetText():find("1.4/2.5", 1, true))
    assert(cb.frame.bar:GetValue() > 0.43 and cb.frame.bar:GetValue() < 0.45)

    -- Spell pushback (+0.5s)
    H.casting.startMS = 100560
    H.casting.endMS = 103060
    H.fire("UNIT_SPELLCAST_DELAYED", "player", "cast-1", 133)
    assert(cb.state.delay > 0.49 and cb.state.delay < 0.51)
    assert(cb.frame.timeText:GetText():find("+0.5", 1, true))

    -- Cast finishes cleanly and fades out
    H.casting = nil
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 133)
    assert(cb.state.mode == "fade" and not cb.state.failed)
    stepUpdate(cb.frame, 0.30)
    assert(cb.state.mode == "idle" and not cb.frame:IsShown())
    assert(#H.errors == 0, H.errors[1])
end

-- 2. Channeled spell: drains right-to-left, red safezone on LEFT, and left-side override on casts
do
    local n = H.load()
    local cb = n.CastBar
    H.netWorldMS = 85 -- fallback when UNIT_SPELLCAST_SENT wasn't fired

    H.clock = 200.0
    H.channeling = {
        name = "Arcane Missiles",
        icon = 136096,
        startMS = 200000,
        endMS = 204000, -- 4.0s channel
        spellID = 5143,
    }
    H.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "chan-1", 5143)
    assert(cb.state.mode == "channel")
    assert(cb.frame.bar.lag:IsShown())
    local lagPt = cb.frame.bar.lag:GetPoint()
    assert(lagPt == "TOPLEFT") -- Quartz safezone for channel is LEFT
    assert(cb.frame.timeText:GetText():find("+85ms", 1, true))

    -- After 1.0s of 4.0s channel: 75% remaining (draining leftwards)
    stepUpdate(cb.frame, 1.0)
    assert(cb.frame.bar:GetValue() > 0.74 and cb.frame.bar:GetValue() < 0.76)
    assert(cb.frame.timeText:GetText():find("3.0/4.0", 1, true))

    -- Interrupt channel -> red flash + "Interrupted" + fade out
    H.channeling = nil
    H.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "chan-1", 5143)
    assert(cb.state.mode == "fade" and cb.state.failed)
    assert(cb.frame.spellText:GetText() == "Interrupted")
    stepUpdate(cb.frame, 0.80)
    assert(cb.state.mode == "idle" and not cb.frame:IsShown())

    -- User selects lagSide = "left" -> normal cast ALSO anchors lag bar on LEFT
    n.db.castbar.lagSide = "left"
    H.clock = 210.0
    H.casting = { name = "Frostbolt", startMS = 210000, endMS = 212000, castGUID = "c2", spellID = 116 }
    H.fire("UNIT_SPELLCAST_START", "player", "c2", 116)
    assert(cb.frame.bar.lag:IsShown())
    assert(cb.frame.bar.lag:GetPoint() == "TOPLEFT")

    -- Extreme lag clamps to 50% of bar width (never swallows the whole bar)
    assert(cb.Latency.ComputeLagFraction(3.0, 2.0) == 0.50)
    assert(#H.errors == 0, H.errors[1])
end

-- 3. Multi-item Crafting Queue (50x6s = 5:00): unified progress, 3:00/5:00, gap tolerance, per-item toggle & cancel
do
    local n = H.load()
    local cb = n.CastBar
    H.recipes[777] = { name = "Heavy Runecloth Bandage" }

    -- Queue 50 crafts via modern C_TradeSkillUI.CraftRecipe
    H.clock = 300.0
    _G.C_TradeSkillUI.CraftRecipe(777, 50)

    -- Craft #1 starts (6.0s each -> 300s = 5:00 total)
    H.casting = {
        name = "Heavy Runecloth Bandage",
        icon = 133685,
        startMS = 300000,
        endMS = 306000,
        castGUID = "craft-1",
        spellID = 777,
    }
    H.fire("UNIT_SPELLCAST_START", "player", "craft-1", 777)
    assert(cb.state.mode == "craft")
    assert(cb.frame.spellText:GetText() == "Heavy Runecloth Bandage (1/50)")
    assert(cb.frame.timeText:GetText() == "5:00/5:00")
    assert(not cb.frame.bar.lag:IsShown()) -- unified multi-craft hides lag sliver

    -- Simulate completing 20 items cleanly, including a 200ms inter-craft server gap
    for i = 1, 20 do
        H.clock = H.clock + 6.0
        H.casting = nil
        H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "craft-" .. i, 777)
        H.fire("UNIT_SPELLCAST_STOP", "player", "craft-" .. i, 777)
        -- Still active during 200ms grace gap (no flicker or fade!)
        assert(cb.state.mode == "craft" and cb.frame:IsShown())
        H.clock = H.clock + 0.2
        local startMS = math.floor(H.clock * 1000)
        H.casting = {
            name = "Heavy Runecloth Bandage",
            icon = 133685,
            startMS = startMS,
            endMS = startMS + 6000,
            castGUID = "craft-" .. (i + 1),
            spellID = 777,
        }
        H.fire("UNIT_SPELLCAST_START", "player", "craft-" .. (i + 1), 777)
    end

    -- Now at start of craft #21 of 50 -> exactly 30 crafts left * 6s = 180s = 3:00 remaining out of 5:00!
    stepUpdate(cb.frame, 0)
    assert(cb.frame.spellText:GetText() == "Heavy Runecloth Bandage (21/50)")
    assert(cb.frame.timeText:GetText() == "3:00/5:00")
    assert(cb.frame.bar:GetValue() > 0.39 and cb.frame.bar:GetValue() < 0.41)

    -- Toggle to per-item bar fill: bar resets per item (50% after 3s), text still shows full queue countdown
    n.db.castbar.craftUnified = false
    stepUpdate(cb.frame, 3.0)
    assert(cb.frame.bar:GetValue() > 0.49 and cb.frame.bar:GetValue() < 0.51)
    assert(cb.frame.timeText:GetText():find("2:57/5:00", 1, true))

    -- Interrupting cancels crafting queue immediately
    H.casting = nil
    H.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "craft-21", 777)
    assert(not cb.Crafting:IsActive())
    assert(cb.state.mode == "fade" and cb.state.failed)

    -- Classic DoTradeSkill hook works identically
    n.db.castbar.craftUnified = true
    H.classicRecipes[4] = { name = "Copper Bar" }
    H.clock = 600.0
    _G.DoTradeSkill(4, 10)
    H.casting = { name = "Copper Bar", startMS = 600000, endMS = 603000, castGUID = "smelt-1", spellID = 2657 }
    H.fire("UNIT_SPELLCAST_START", "player", "smelt-1", 2657)
    assert(cb.state.mode == "craft")
    assert(cb.frame.spellText:GetText() == "Copper Bar (1/10)")
    assert(cb.frame.timeText:GetText() == "30.0/30.0")
    _G.StopTradeSkillRepeat()
    assert(not cb.Crafting:IsActive())
    assert(#H.errors == 0, H.errors[1])
end

-- 4. Edit Mode sync, Blizzard castbar suppression & restore on disable, and secret-value safety
do
    local n = H.load()
    local cb = n.CastBar
    local blizz = _G.PlayerCastingBarFrame
    local em = _G.EditModeManagerFrame

    -- Blizzard trying to reset alpha back to 1 is suppressed while active
    blizz:SetAlpha(1)
    assert(blizz:GetAlpha() == 0)

    -- Opening Edit Mode restores Blizzard's bar so player can drag & resize it
    em:Show()
    assert(blizz:GetAlpha() == 1)
    blizz:SetScale(1.3)
    em:Hide()
    -- Closing Edit Mode re-suppresses Blizzard's bar and syncs scale to 1.3
    assert(blizz:GetAlpha() == 0)
    assert(cb.frame:GetScale() == 1.3)

    -- Secret timestamps fall back safely to Blizzard's bar without Lua error
    H.casting = {
        name = H.secret("Secret Spell"),
        startMS = H.secret(100000),
        endMS = H.secret(102000),
        castGUID = H.secret("sec-1"),
        spellID = H.secret(999),
    }
    H.fire("UNIT_SPELLCAST_START", "player", H.secret("sec-1"), H.secret(999))
    assert(cb.state.mode == "idle" and not cb.frame:IsShown())
    assert(blizz:GetAlpha() == 1)
    H.casting = nil

    -- Disabling module restores Blizzard's castbar cleanly
    n.SetEnabled("castbar", false)
    assert(blizz:GetAlpha() == 1)
    n.SetEnabled("castbar", true)
    assert(blizz:GetAlpha() == 0)
    assert(#H.errors == 0, H.errors[1])
end

-- 5. Unlock/Preview mode, Gamepad D-Pad nudging, B close, combat auto-exit, and Settings/Slash commands
do
    local n = H.load()
    local cb = n.CastBar
    local run = SlashCmdList.MANSABER
    local listener = assert(n.Controller.listener)

    -- Normal idle state does NOT report an open window (never blocks Fishing or steals B)
    assert(not n.Controller:AnyWindowShown())

    -- Unlock via slash command
    run("castbar unlock")
    assert(cb.preview.active and cb.frame:IsShown() and cb.previewOverlay:IsShown())
    assert(n.Controller:AnyWindowShown())

    -- D-Pad nudge automatically switches to custom position and moves by 1px
    local origY = n.db.ui.castbar.y
    listener:GetScript("OnGamePadButtonDown")(listener, "PADDUP")
    assert(n.db.castbar.anchorMode == "custom")
    assert(n.db.ui.castbar.y == origY + 1)

    -- LB toggles coarse 10px nudge
    listener:GetScript("OnGamePadButtonDown")(listener, "PADLSHOULDER")
    listener:GetScript("OnGamePadButtonDown")(listener, "PADDRIGHT")
    assert(n.db.ui.castbar.x == 10)

    -- A cycles preview sample: cast -> channel -> craft50
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD1")
    assert(cb.preview.mode == "channel")
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD1")
    assert(cb.preview.mode == "craft50")
    assert(cb.frame.spellText:GetText():find("Heavy Runecloth Bandage", 1, true))

    -- X resets back to Edit Mode anchor
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD3")
    assert(n.db.castbar.anchorMode == "editmode")

    -- B locks & closes preview cleanly
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD2")
    assert(not cb.preview.active and not cb.frame:IsShown() and not cb.previewOverlay:IsShown())
    assert(not n.Controller:AnyWindowShown())

    -- Entering combat while unlocked exits preview immediately
    run("castbar craft")
    assert(cb.preview.active)
    H.setCombat(true)
    assert(not cb.preview.active and not cb.frame:IsShown())
    H.setCombat(false)

    -- Time format choices & Shared Settings search discoverability
    assert(cb.FormatTimePair(1.4, 2.5, "remaining_total") == "1.4/2.5")
    assert(cb.FormatTimePair(1.4, 2.5, "remaining") == "1.4s")
    assert(cb.FormatTimePair(1.4, 2.5, "elapsed_total") == "1.1/2.5")
    assert(cb.FormatTimePair(180, 300, "remaining_total") == "3:00/5:00")
    assert(cb.FormatTimePair(180, 300, "remaining") == "3:00")
    assert(cb.FormatTimePair(180, 300, "elapsed_total") == "2:00/5:00")

    local hits = n.SettingsUI:SearchSettings("quartz")
    assert(#hits > 0 and hits[1].moduleKey == "castbar")

    -- Diagnostics command runs cleanly
    run("diag")
    assert(#H.errors == 0, H.errors[1])
end

print("castbar tests passed")
