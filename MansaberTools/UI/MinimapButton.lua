local _, ns = ...

local MB = {}
ns.MinimapButton = MB

local SIZE = 31
local ICON_SIZE = 22
local DEFAULT_ANGLE = 225 -- lower-left rim
local RIM_OFFSET = 6

local button

function MB:GetAngle()
    local m = ns.db and ns.db.ui and ns.db.ui.minimap
    return (m and tonumber(m.angle)) or DEFAULT_ANGLE
end

local function setAngle(angle)
    if ns.db and ns.db.ui and ns.db.ui.minimap then
        ns.db.ui.minimap.angle = angle
    end
end

local function place(angle)
    if not button or not Minimap then return end
    local width = (Minimap.GetWidth and Minimap:GetWidth()) or 140
    local r = (width / 2) + RIM_OFFSET
    local rad = math.rad(angle)
    local x, y = math.cos(rad), math.sin(rad)
    local shape = type(_G.GetMinimapShape) == "function" and _G.GetMinimapShape()
    if shape == "SQUARE" then
        local k = 1 / math.max(math.abs(x), math.abs(y))
        x, y = x * k, y * k
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x * r, y * r)
    MB._lastX, MB._lastY = x * r, y * r
end

local function cursorAngle()
    if not Minimap or not Minimap.GetCenter or not GetCursorPosition then
        return MB:GetAngle()
    end
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = (Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()) or 1
    if not mx or not my or not px or not py or scale == 0 then
        return MB:GetAngle()
    end
    px, py = px / scale, py / scale
    return math.deg(math.atan2(py - my, px - mx)) % 360
end

local function activeCount()
    local active, loaded = 0, 0
    for _, spec in ipairs(ns.GetModules()) do
        loaded = loaded + 1
        if ns.Enabled(spec.id) then active = active + 1 end
    end
    return active, loaded
end

local function create()
    if button or not Minimap then return button end

    local b = CreateFrame("Button", "MansaberToolsMinimapButton", Minimap)
    b:SetSize(SIZE, SIZE)
    b:SetFrameStrata("MEDIUM")
    if Minimap.GetFrameLevel then
        b:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetMovable(true)

    local ring = b:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(50, 50)
    ring:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", b, "CENTER", 0, 0)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ns.Media and ns.Media.crest or "Interface\\Icons\\INV_Misc_Spyglass_03")
    icon:SetTexCoord(0.02, 0.98, 0.02, 0.98)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.icon = icon

    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    local dragging = false
    local function iconUp()
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    end

    b:SetScript("OnMouseDown", function()
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", b, "CENTER", 1, -1)
    end)
    b:SetScript("OnMouseUp", iconUp)

    b:SetScript("OnClick", function(_, mouseButton)
        if dragging then return end
        if GameTooltip then GameTooltip:Hide() end
        if mouseButton == "RightButton" then
            if ns.SettingsUI then ns.SettingsUI:Toggle() end
        elseif mouseButton == "LeftButton" or mouseButton == nil then
            if ns.Enabled("lfg") and ns.LFGUI then
                if not (InCombatLockdown and InCombatLockdown()) then
                    ns.LFGUI:Toggle()
                end
            elseif ns.SettingsUI then
                ns.SettingsUI:Toggle()
            end
        end
    end)

    b:SetScript("OnDragStart", function(self)
        dragging = true
        if GameTooltip then GameTooltip:Hide() end
        self:SetScript("OnUpdate", function() place(cursorAngle()) end)
    end)
    b:SetScript("OnDragStop", function(self)
        dragging = false
        self:SetScript("OnUpdate", nil)
        iconUp()
        local angle = cursorAngle()
        setAngle(angle)
        place(angle)
    end)
    b:SetScript("OnHide", function(self)
        dragging = false
        self:SetScript("OnUpdate", nil)
        iconUp()
    end)

    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cffffd147Mansaber Tools|r |cff8fa6c9v" .. tostring(ns.version) .. "|r")
        local active, loaded = activeCount()
        GameTooltip:AddLine(string.format("Modules active: %d / %d loaded", active, loaded), 0.78, 0.86, 0.96)
        if ns.Enabled("lfg") and ns.LFGUI then
            GameTooltip:AddLine("|cff63b3ffLeft-Click:|r Toggle LFG", 1, 1, 1)
            GameTooltip:AddLine("|cff63b3ffRight-Click:|r Open settings", 1, 1, 1)
        else
            GameTooltip:AddLine("|cff63b3ffLeft/Right-Click:|r Open settings", 1, 1, 1)
        end
        GameTooltip:AddLine("Drag to move around the minimap.", 0.65, 0.72, 0.82)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    button = b
    MB.button = b
    place(MB:GetAngle())
    return b
end

function MB:Apply()
    if ns.conflict or not ns.db then
        if button then button:Hide() end
        return
    end
    local hide = ns.db.ui and ns.db.ui.minimap and ns.db.ui.minimap.hide == true
    if not hide then
        create()
        if button then
            place(self:GetAngle())
            button:Show()
        end
    elseif button then
        button:Hide()
    end
end

function MB:SetShown(shown)
    if not ns.db or not ns.db.ui or not ns.db.ui.minimap then return end
    ns.db.ui.minimap.hide = not shown
    self:Apply()
    ns:Emit("SETTINGS_CHANGED")
end

function MB:ResetPosition()
    setAngle(DEFAULT_ANGLE)
    if button then place(DEFAULT_ANGLE) end
end

ns:On("ADDON_READY", function()
    MB:Apply()
end)

ns:On("SETTINGS_CHANGED", function()
    MB:Apply()
end)
