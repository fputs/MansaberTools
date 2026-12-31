local _, ns = ...

local DMB = {}
ns.DruidManaBar = DMB

local POWER_MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local POWER_RAGE = (Enum and Enum.PowerType and Enum.PowerType.Rage) or 1
local POWER_ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3

local BAR_TEXTURE = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana"
local BAR_MASK_ATLAS = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask"
local MID_MASK_ATLAS = "Unit_BarMask"
local COMBAT_GLOW_ATLAS = "UI-HUD-UnitFrame-Player-PortraitOn-InCombat"

local bar
local isMouseOver = false
local artSwapped = false
local hookedPlayerArt = false
local hookedVehicleArt = false

local function isDruidPlayer()
    if not UnitClass then return false end
    local _, class = UnitClass("player")
    return not ns.IsSecret(class) and class == "DRUID"
end

local function getCVar(name)
    if C_CVar and C_CVar.GetCVar then
        return C_CVar.GetCVar(name)
    end
    if GetCVar then
        return GetCVar(name)
    end
    return nil
end

local function getPlayerManaBar()
    if PlayerFrame_GetManaBar then
        return PlayerFrame_GetManaBar()
    end
    return nil
end

local function getPlayerContainer()
    return PlayerFrame and PlayerFrame.PlayerFrameContainer or nil
end

local function isBlockedByPlayerFrame()
    if not PlayerFrame then return true end
    if PlayerFrame.state == "vehicle" then return true end
    if PlayerFrame.activeAlternatePowerBar then return true end
    if UNIT_FRAME_SHOW_HEALTH_ONLY then return true end
    return false
end

local function useAtlasSizeFlag()
    return (TextureKitConstants and TextureKitConstants.UseAtlasSize) or true
end

function ns.DruidManaBarEnabled()
    if not ns.db or ns.conflict then return false end
    if ns.db.coreSettings and ns.db.coreSettings.druidManaBar ~= nil then
        return ns.db.coreSettings.druidManaBar == true
    end
    return true
end

function ns.SetDruidManaBarEnabled(enabled)
    if not ns.db then return end
    ns.db.coreSettings = ns.db.coreSettings or {}
    ns.db.coreSettings.druidManaBar = enabled == true
    DMB:Apply()
    ns:Emit("SETTINGS_CHANGED")
end

local function setFrameArt(showBar)
    local container = getPlayerContainer()
    local manaBar = getPlayerManaBar()
    if not container or not container.AlternatePowerFrameTexture or not container.FrameTexture then
        return
    end
    if isBlockedByPlayerFrame() then
        artSwapped = false
        return
    end
    if not showBar and not artSwapped then
        return
    end

    local useAtlas = useAtlasSizeFlag()
    if showBar then
        container.FrameTexture:Hide()
        container.AlternatePowerFrameTexture:Show()
        if container.FrameFlash then
            container.FrameFlash:SetAtlas(COMBAT_GLOW_ATLAS, useAtlas)
            container.FrameFlash:ClearAllPoints()
            container.FrameFlash:SetPoint("CENTER", container, "CENTER", 0, 0)
        end
        if manaBar and manaBar.ManaBarMask then
            manaBar.ManaBarMask:SetAtlas(MID_MASK_ATLAS, useAtlas)
        end
        artSwapped = true
    else
        container.AlternatePowerFrameTexture:Hide()
        container.FrameTexture:Show()
        if container.FrameFlash then
            container.FrameFlash:SetAtlas(COMBAT_GLOW_ATLAS, useAtlas)
            container.FrameFlash:ClearAllPoints()
            container.FrameFlash:SetPoint("CENTER", container, "CENTER", 0, 0)
        end
        if manaBar and manaBar.ManaBarMask then
            manaBar.ManaBarMask:SetAtlas(BAR_MASK_ATLAS, useAtlas)
        end
        artSwapped = false
    end
end

local function getManaPercent()
    if UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100 then
        return UnitPowerPercent("player", POWER_MANA, false, CurveConstants.ScaleTo100)
    end
    local cur = UnitPower and UnitPower("player", POWER_MANA)
    local max = UnitPowerMax and UnitPowerMax("player", POWER_MANA)
    if cur == nil or max == nil or ns.IsSecret(cur) or ns.IsSecret(max) then
        return nil
    end
    if max > 0 then
        return (cur / max) * 100
    end
    return 0
end

function DMB:UpdateText()
    if not bar then return end
    local mode = getCVar("statusTextDisplay")
    if not mode or mode == "" then
        mode = getCVar("statusText") == "1" and "NUMERIC" or "NONE"
    end
    if mode == "NONE" and isMouseOver then
        mode = "NUMERIC"
    end

    bar.TextString:Hide()
    bar.LeftText:Hide()
    bar.RightText:Hide()

    if mode == "NUMERIC" then
        bar.TextString:SetFormattedText("%s / %s", UnitPower("player", POWER_MANA), UnitPowerMax("player", POWER_MANA))
        bar.TextString:Show()
    elseif mode == "PERCENT" then
        local percent = getManaPercent()
        if percent then
            bar.TextString:SetFormattedText("%.0f%%", percent)
            bar.TextString:Show()
        end
    elseif mode == "BOTH" then
        local percent = getManaPercent()
        if percent then
            bar.LeftText:SetFormattedText("%.0f%%", percent)
            bar.LeftText:Show()
        end
        bar.RightText:SetFormattedText("%s", UnitPower("player", POWER_MANA))
        bar.RightText:Show()
    end
end

function DMB:UpdateValue()
    if not bar then return end
    -- Avoid Lua arithmetic or comparisons so WoW Forever secret power values stay safe.
    bar:SetMinMaxValues(0, UnitPowerMax("player", POWER_MANA))
    bar:SetValue(UnitPower("player", POWER_MANA))
    self:UpdateText()
end

local function syncBarGeometry()
    local manaBar = getPlayerManaBar()
    if not bar or not manaBar then return end
    local w = manaBar.GetWidth and manaBar:GetWidth() or 0
    local h = manaBar.GetHeight and manaBar:GetHeight() or 0
    if type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
        bar:SetSize(w, h)
    end
    if manaBar.GetFrameLevel then
        bar:SetFrameLevel((manaBar:GetFrameLevel() or 1) + 1)
    end
end

function DMB:UpdatePowerType()
    if not bar then return end
    local enabled = ns.DruidManaBarEnabled() and isDruidPlayer()
    local powerType = enabled and UnitPowerType and UnitPowerType("player") or nil
    local shifted = (not ns.IsSecret(powerType)) and (powerType == POWER_RAGE or powerType == POWER_ENERGY)
    local show = enabled and shifted and not isBlockedByPlayerFrame()

    if show then
        syncBarGeometry()
        self:UpdateValue()
    end
    bar:SetShown(show)
    setFrameArt(show)
end

local function registerUnitEventSafe(frame, eventName, unit)
    if frame.RegisterUnitEvent then
        pcall(frame.RegisterUnitEvent, frame, eventName, unit)
    else
        pcall(frame.RegisterEvent, frame, eventName)
    end
end

local function installHooks()
    if not hookedPlayerArt and hooksecurefunc and type(_G.PlayerFrame_ToPlayerArt) == "function" then
        hooksecurefunc("PlayerFrame_ToPlayerArt", function()
            DMB:UpdatePowerType()
        end)
        hookedPlayerArt = true
    end
    if not hookedVehicleArt and hooksecurefunc and type(_G.PlayerFrame_ToVehicleArt) == "function" then
        hooksecurefunc("PlayerFrame_ToVehicleArt", function()
            DMB:UpdatePowerType()
        end)
        hookedVehicleArt = true
    end
end

function DMB:EnsureBar()
    if bar then return bar end
    if not isDruidPlayer() then return nil end

    local manaBar = getPlayerManaBar()
    local container = getPlayerContainer()
    if not PlayerFrame or not manaBar or not container or not container.AlternatePowerFrameTexture then
        return nil
    end

    local b = CreateFrame("StatusBar", "MansaberToolsDruidManaBar", PlayerFrame)
    b:SetPoint("TOPLEFT", manaBar, "BOTTOMLEFT", 0, -1)
    b:SetStatusBarTexture(BAR_TEXTURE)
    b:Hide()

    local barTexture = b.GetStatusBarTexture and b:GetStatusBarTexture()
    if barTexture then
        if barTexture.SetTexelSnappingBias then barTexture:SetTexelSnappingBias(0) end
        if barTexture.SetSnapToPixelGrid then barTexture:SetSnapToPixelGrid(false) end
        if b.CreateMaskTexture and barTexture.AddMaskTexture then
            b.Mask = b:CreateMaskTexture()
            b.Mask:SetAtlas(BAR_MASK_ATLAS, useAtlasSizeFlag())
            b.Mask:SetPoint("TOPLEFT", -2, 2)
            barTexture:AddMaskTexture(b.Mask)
        end
    end

    b.TextString = b:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    b.TextString:SetPoint("CENTER")

    b.LeftText = b:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    b.LeftText:SetPoint("LEFT", 2, 0)

    b.RightText = b:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    b.RightText:SetPoint("RIGHT", -2, 0)

    if b.SetMouseMotionEnabled then b:SetMouseMotionEnabled(true) end
    if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end
    b:SetScript("OnEnter", function()
        isMouseOver = true
        DMB:UpdateText()
    end)
    b:SetScript("OnLeave", function()
        isMouseOver = false
        DMB:UpdateText()
    end)

    b:RegisterEvent("PLAYER_ENTERING_WORLD")
    b:RegisterEvent("CVAR_UPDATE")
    b:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    registerUnitEventSafe(b, "UNIT_DISPLAYPOWER", "player")
    registerUnitEventSafe(b, "UNIT_MAXPOWER", "player")
    registerUnitEventSafe(b, "UNIT_POWER_FREQUENT", "player")
    registerUnitEventSafe(b, "UNIT_POWER_UPDATE", "player")

    b:SetScript("OnEvent", function(_, event, unit, powerToken)
        if event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_SHAPESHIFT_FORM" then
            DMB:UpdatePowerType()
        elseif event == "UNIT_DISPLAYPOWER" then
            if unit == nil or unit == "player" then
                DMB:UpdatePowerType()
            end
        elseif event == "CVAR_UPDATE" then
            if b:IsShown() then
                DMB:UpdateText()
            end
        elseif unit == nil or unit == "player" then
            if b:IsShown() and (powerToken == nil or ns.IsSecret(powerToken) or powerToken == "MANA") then
                DMB:UpdateValue()
            end
        end
    end)

    bar = b
    DMB.bar = b
    syncBarGeometry()
    installHooks()
    return b
end

function DMB:Apply()
    if ns.conflict or not ns.db or not ns.DruidManaBarEnabled() or not isDruidPlayer() then
        isMouseOver = false
        if bar then
            bar:Hide()
            setFrameArt(false)
        end
        return
    end
    if self:EnsureBar() then
        self:UpdatePowerType()
    end
end

function DMB:Describe()
    if not isDruidPlayer() then
        return string.format("%s (inactive: non-Druid character)", ns.DruidManaBarEnabled() and "on" or "off")
    end
    if not ns.DruidManaBarEnabled() then
        return "off"
    end
    if not bar then
        return "on (PlayerFrame unavailable)"
    end
    return bar:IsShown() and "on (showing in form)" or "on (hidden: Mana is primary power)"
end

local function handleCommand(_, _, option)
    if option == "on" then
        ns.SetDruidManaBarEnabled(true)
        ns.Print("Druid mana bar: " .. DMB:Describe())
    elseif option == "off" then
        ns.SetDruidManaBarEnabled(false)
        ns.Print("Druid mana bar: off")
    elseif option == "" or option == "status" then
        ns.Print("Druid mana bar: " .. DMB:Describe())
    else
        ns.Print("Use /mansaber druidmana [on|off|status].")
    end
end

ns:RegisterCommand("druidmana", handleCommand)
ns:RegisterCommand("mana", handleCommand)
ns:RegisterHelpLine("druidmana", 5, "Druid Mana Bar: druidmana [on/off/status] (Core Player Frame bar in Bear/Cat form)")
ns:RegisterDiagProvider("druidmana", 15, function()
    ns.Print("DruidManaBar: " .. DMB:Describe())
end)

ns:On("ADDON_READY", function()
    DMB:Apply()
end)

ns:On("SETTINGS_CHANGED", function()
    DMB:Apply()
end)
