local H = dofile("tests/harness.lua")

-- 1. Non-Druid characters stay completely inert (no bar created, PlayerFrame untouched)
do
    local n = H.load(nil, function()
        H.units.player = { class = "WARRIOR", powerType = 1, powers = { [0] = 0, [1] = 40 }, maxPowers = { [0] = 0, [1] = 100 } }
    end, nil, {})
    assert(n.DruidManaBarEnabled() == true)
    assert(n.DruidManaBar.bar == nil)
    assert(_G.MansaberToolsDruidManaBar == nil)
    assert(PlayerFrame.PlayerFrameContainer.FrameTexture:IsShown())
    assert(not PlayerFrame.PlayerFrameContainer.AlternatePowerFrameTexture:IsShown())
    assert(PlayerFrame_GetManaBar().ManaBarMask:GetAtlas() == "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask")

    SlashCmdList.MANSABER("druidmana status")
    assert(H.printed[#H.printed]:find("non%-Druid"))
    assert(#H.errors == 0, H.errors[1])
end

-- 2. Druid lifecycle: caster -> Bear (Rage) -> Cat (Energy) -> caster, live mana ticks, text modes & hover
do
    local n = H.load(nil, function()
        H.units.player = {
            class = "DRUID",
            powerType = 0,
            powers = { [0] = 2400, [1] = 0, [3] = 100 },
            maxPowers = { [0] = 3200, [1] = 100, [3] = 100 },
        }
        H.cvars.statusTextDisplay = "NUMERIC"
    end, nil, {})

    local bar = n.DruidManaBar.bar
    local manaBar = PlayerFrame_GetManaBar()
    local container = PlayerFrame.PlayerFrameContainer

    -- Created for Druid, hidden in caster form (Mana is primary), standard art preserved
    assert(bar and bar == _G.MansaberToolsDruidManaBar)
    assert(not bar:IsShown())
    assert(container.FrameTexture:IsShown())
    assert(not container.AlternatePowerFrameTexture:IsShown())
    assert(manaBar.ManaBarMask:GetAtlas() == "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask")
    assert(bar._mouseMotion == true and bar._mouseClick == false)

    -- Shift to Bear Form (Rage = 1)
    H.units.player.powerType = 1
    H.units.player.powers[0] = 1600
    H.fire("UNIT_DISPLAYPOWER", "player")

    assert(bar:IsShown())
    assert(bar:GetWidth() == 124 and bar:GetHeight() == 10)
    assert(bar:GetFrameLevel() == manaBar:GetFrameLevel() + 1)
    local pt, relTo, relPt, ox, oy = bar:GetPoint(1)
    assert(pt == "TOPLEFT" and relTo == manaBar and relPt == "BOTTOMLEFT" and ox == 0 and oy == -1)
    assert(bar._minVal == 0 and bar._maxVal == 3200 and bar:GetValue() == 1600)
    assert(bar.TextString:IsShown() and bar.TextString:GetText() == "1600 / 3200")
    assert(not bar.LeftText:IsShown() and not bar.RightText:IsShown())
    assert(not container.FrameTexture:IsShown())
    assert(container.AlternatePowerFrameTexture:IsShown())
    assert(manaBar.ManaBarMask:GetAtlas() == "Unit_BarMask")
    assert(container.FrameFlash:GetAtlas() == "UI-HUD-UnitFrame-Player-PortraitOn-InCombat")

    -- Mana regeneration tick while in Bear Form updates bar and text; Rage tick is ignored cleanly
    H.units.player.powers[0] = 2000
    H.fire("UNIT_POWER_FREQUENT", "player", "RAGE")
    assert(bar:GetValue() == 1600) -- Rage token skipped
    H.fire("UNIT_POWER_FREQUENT", "player", "MANA")
    assert(bar:GetValue() == 2000)
    assert(bar.TextString:GetText() == "2000 / 3200")

    -- PERCENT mode
    H.cvars.statusTextDisplay = "PERCENT"
    H.fire("CVAR_UPDATE", "statusTextDisplay", "PERCENT")
    assert(bar.TextString:IsShown() and bar.TextString:GetText() == "62%" or bar.TextString:GetText() == "63%")

    -- BOTH mode
    H.units.player.powers[0] = 1600
    H.cvars.statusTextDisplay = "BOTH"
    H.fire("CVAR_UPDATE", "statusTextDisplay", "BOTH")
    assert(not bar.TextString:IsShown())
    assert(bar.LeftText:IsShown() and bar.LeftText:GetText() == "50%")
    assert(bar.RightText:IsShown() and bar.RightText:GetText() == "1600")

    -- NONE mode + mouseover shows numeric text, mouseleave hides it
    H.cvars.statusTextDisplay = "NONE"
    H.fire("CVAR_UPDATE", "statusTextDisplay", "NONE")
    assert(not bar.TextString:IsShown() and not bar.LeftText:IsShown() and not bar.RightText:IsShown())
    bar:GetScript("OnEnter")(bar)
    assert(bar.TextString:IsShown() and bar.TextString:GetText() == "1600 / 3200")
    bar:GetScript("OnLeave")(bar)
    assert(not bar.TextString:IsShown())

    -- Shift to Cat Form (Energy = 3) during combat: stays shown and updates safely
    H.setCombat(true)
    H.units.player.powerType = 3
    H.units.player.powers[0] = 1200
    H.fire("UNIT_DISPLAYPOWER", "player")
    assert(bar:IsShown() and bar:GetValue() == 1200)

    -- Blizzard calls PlayerFrame_ToPlayerArt mid-form: hook reapplies our bar & frame art
    PlayerFrame_ToPlayerArt()
    assert(bar:IsShown())
    assert(not container.FrameTexture:IsShown())
    assert(container.AlternatePowerFrameTexture:IsShown())
    assert(manaBar.ManaBarMask:GetAtlas() == "Unit_BarMask")

    -- Entering a vehicle hides bar and leaves vehicle art alone
    PlayerFrame_ToVehicleArt()
    assert(not bar:IsShown())
    assert(not container.AlternatePowerFrameTexture:IsShown())
    assert(not container.FrameTexture:IsShown())

    -- Leaving vehicle back into Cat Form restores bar & 3-bar art
    PlayerFrame_ToPlayerArt()
    assert(bar:IsShown() and container.AlternatePowerFrameTexture:IsShown())

    -- Shift back to Caster Form (Mana = 0): bar hides and standard PlayerFrame art is restored
    H.units.player.powerType = 0
    H.fire("UNIT_DISPLAYPOWER", "player")
    assert(not bar:IsShown())
    assert(container.FrameTexture:IsShown())
    assert(not container.AlternatePowerFrameTexture:IsShown())
    assert(manaBar.ManaBarMask:GetAtlas() == "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask")

    H.setCombat(false)
    assert(#H.errors == 0, H.errors[1])
end

-- 3. Secret power values (Forever 16001) & activeAlternatePowerBar guard
do
    local n = H.load(nil, function()
        H.units.player = {
            class = "DRUID",
            powerType = 1,
            powers = { [0] = H.secret(900) },
            maxPowers = { [0] = H.secret(1800) },
        }
        H.cvars.statusTextDisplay = "BOTH"
    end, nil, {})

    local bar = n.DruidManaBar.bar
    assert(bar and bar:IsShown())
    assert(bar.LeftText:IsShown() and bar.LeftText:GetText() == "50%")
    assert(bar.RightText:IsShown() and bar.RightText:GetText() == "900")

    -- If Blizzard sets activeAlternatePowerBar, hide our bar without touching frame art
    _G.PlayerFrame.activeAlternatePowerBar = {}
    n.DruidManaBar:UpdatePowerType()
    assert(not bar:IsShown())
    _G.PlayerFrame.activeAlternatePowerBar = nil
    n.DruidManaBar:UpdatePowerType()
    assert(bar:IsShown())
    assert(#H.errors == 0, H.errors[1])
end

-- 4. Live toggle via Settings, slash command, persistence across reload, and Settings search
do
    local n = H.load(nil, function()
        H.units.player = {
            class = "DRUID",
            powerType = 1,
            powers = { [0] = 1500 },
            maxPowers = { [0] = 3000 },
        }
    end, nil, {})

    local bar = n.DruidManaBar.bar
    local container = PlayerFrame.PlayerFrameContainer
    assert(bar and bar:IsShown() and container.AlternatePowerFrameTexture:IsShown())

    -- Disable live via slash command (no reload required!)
    SlashCmdList.MANSABER("druidmana off")
    assert(not n.DruidManaBarEnabled())
    assert(not bar:IsShown())
    assert(container.FrameTexture:IsShown())
    assert(not container.AlternatePowerFrameTexture:IsShown())

    -- Reload persists disabled state and does not create/show bar
    local n2 = H.load(n.db, function()
        H.units.player = {
            class = "DRUID",
            powerType = 1,
            powers = { [0] = 1500 },
            maxPowers = { [0] = 3000 },
        }
    end, nil, {})
    assert(not n2.DruidManaBarEnabled())
    assert(n2.DruidManaBar.bar == nil)
    assert(PlayerFrame.PlayerFrameContainer.FrameTexture:IsShown())

    -- Enable live via Settings setter (lazily creates bar and shows immediately)
    n2.SetDruidManaBarEnabled(true)
    assert(n2.DruidManaBarEnabled())
    assert(n2.DruidManaBar.bar and n2.DruidManaBar.bar:IsShown())
    assert(PlayerFrame.PlayerFrameContainer.AlternatePowerFrameTexture:IsShown())

    -- Cross-module Settings search finds Druid mana bar under Core > General
    local hits = n2.SettingsUI:SearchSettings("druid mana")
    assert(#hits >= 1 and hits[1].loaded and hits[1].moduleKey == "core" and hits[1].categoryKey == "general")

    -- /mansaber diag reports DruidManaBar
    SlashCmdList.MANSABER("diag")
    local sawDiag = false
    for _, line in ipairs(H.printed) do
        if line:find("DruidManaBar:", 1, true) then sawDiag = true end
    end
    assert(sawDiag)
    assert(#H.errors == 0, H.errors[1])
end

print("Core Druid mana bar tests passed")
