local ns = MansaberTools

ns.VuhDeux = ns.VuhDeux or {}
local Frames = {
    liveButtons = {},
    buttonsByUnit = {},
    raidHeaders = {},
    preview = {
        active = false,
        count = 5,
    },
    unlocked = false,
    pendingLayout = false,
    _blizzHooked = false,
    _editModeHooked = false,
    _suppressingBlizz = false,
    _probeListenerActive = false,
    _lastCastObservation = nil,
}
ns.VuhDeux.Frames = Frames

local ClickCast = ns.VuhDeux.ClickCast
local UnitFrame = ns.VuhDeux.UnitFrame
local Auras = ns.VuhDeux.Auras
local Spells = ns.VuhDeux.Spells

local BLIZZ_FRAMES = {
    "CompactPartyFrame",
    "CompactRaidFrameManager",
    "CompactRaidFrameContainer",
    "PartyFrame",
}

local PREVIEW_SAMPLE_UNITS = {
    { name = "Thorin", class = "WARRIOR", role = "TANK", hp = 0.72, myHeal = 0.18, mana = 0.40, powerType = 1, mark = 6, aggro = true,
        hots = { { icon = 136081, rem = 11.4, dur = 15, stacks = 1 }, { icon = 136085, rem = 4.2, dur = 21, stacks = 1 } },
        buffs = { { key = "motw", icon = 136078 } },
        defs = { { icon = 132362, rem = 8.0, dur = 12, kind = "personal" }, { icon = 135964, rem = 9.5, dur = 10, kind = "external" } },
        debuffs = {},
    },
    { name = "Lyra", class = "DRUID", role = "HEALER", hp = 0.96, mana = 0.84, powerType = 0,
        hots = { { icon = 136081, rem = 14.0, dur = 15, stacks = 1 } },
        buffs = { { key = "motw", icon = 136078 }, { key = "fortitude", icon = 135987 } },
        defs = {},
        debuffs = {},
    },
    { name = "Kaelen", class = "MAGE", role = "DAMAGER", hp = 0.54, mana = 0.65, powerType = 0,
        hots = { { icon = 136085, rem = 8.5, dur = 12, stacks = 1 } },
        buffs = { { key = "intellect", icon = 135932 } },
        defs = {},
        debuffs = { { icon = 136139, rem = 6.2, dur = 10, dispel = "Curse", dispellable = true } },
    },
    { name = "Vex", class = "ROGUE", role = "DAMAGER", hp = 0.83, myHeal = 0.25, mana = 0.90, powerType = 3,
        hots = {},
        buffs = { { key = "motw", icon = 136078 } },
        defs = { { icon = 136205, rem = 5.0, dur = 10, kind = "personal" } },
        debuffs = { { icon = 132090, rem = 9.0, dur = 12, dispel = "Bleed", dispellable = false } },
    },
    { name = "Seraph", class = "PRIEST", role = "HEALER", hp = 0.89, mana = 0.72, powerType = 0,
        hots = { { icon = 135953, rem = 6.8, dur = 15, stacks = 1 } },
        buffs = { { key = "fortitude", icon = 135987 } },
        defs = {},
        debuffs = { { icon = 135812, rem = 4.5, dur = 8, dispel = "Magic", dispellable = true } },
    },
    { name = "Bram", class = "PALADIN", role = "TANK", hp = 0.64, mana = 0.58, powerType = 0, mark = 4,
        hots = { { icon = 136081, rem = 3.1, dur = 15, stacks = 1 } },
        buffs = { { key = "kings", icon = 135995 } },
        defs = { { icon = 135896, rem = 6.5, dur = 8, kind = "external" } },
        debuffs = {},
    },
    { name = "Nyx", class = "WARLOCK", role = "DAMAGER", hp = 0.41, mana = 0.45, powerType = 0,
        hots = {},
        buffs = {},
        defs = {},
        debuffs = { { icon = 136066, rem = 11.0, dur = 15, dispel = "Poison", dispellable = true } },
    },
    { name = "Toren", class = "SHAMAN", role = "HEALER", hp = 0.91, mana = 0.61, powerType = 0,
        hots = { { icon = 136081, rem = 12.2, dur = 15, stacks = 1 } },
        buffs = { { key = "motw", icon = 136078 } },
        defs = {},
        debuffs = {},
    },
    { name = "Aela", class = "HUNTER", role = "DAMAGER", hp = 0.78, mana = 0.70, powerType = 0, rangeOut = true,
        hots = {},
        buffs = { { key = "motw", icon = 136078 } },
        defs = {},
        debuffs = {},
    },
    { name = "Garr", class = "WARRIOR", role = "DAMAGER", hp = 0.0, mana = 0.0, powerType = 1, dead = true,
        hots = {},
        buffs = {},
        defs = {},
        debuffs = {},
    },
}

local function cfg()
    return ns.db and ns.db.vuhdeux
end

local function inCombatNow()
    return InCombatLockdown and InCombatLockdown() == true or false
end

local function isEditModeOpen()
    local em = _G.EditModeManagerFrame
    if em and em.IsShown then
        local ok, shown = pcall(em.IsShown, em)
        if ok and shown then return true end
    end
    return false
end

local function isInRaidNow()
    return IsInRaid and ns.Read(IsInRaid) == true or false
end

local function isInGroupNow()
    if IsInGroup then
        return ns.Read(IsInGroup) == true
    end
    local n = GetNumGroupMembers and ns.Read(GetNumGroupMembers) or 0
    return type(n) == "number" and n > 0
end

-- === Blizzard Default Frame Suppression ===

local function setBlizzSuppressed(frame, suppress)
    if not frame then return end
    Frames._suppressingBlizz = true
    if suppress then
        if frame.SetAlpha then pcall(frame.SetAlpha, frame, 0) end
        if not inCombatNow() and frame.Hide then
            pcall(frame.Hide, frame)
        end
    else
        if frame.SetAlpha then pcall(frame.SetAlpha, frame, 1) end
        if not inCombatNow() and frame.Show and (isInGroupNow() or frame:GetName() == "CompactRaidFrameManager") then
            pcall(frame.Show, frame)
        end
    end
    Frames._suppressingBlizz = false
end

function Frames:ApplyBlizzardSuppression()
    local c = cfg()
    local shouldHide = ns.ready and not ns.conflict and ns.Enabled("vuhdeux")
        and c and c.hideBlizzardFrames ~= false and not isEditModeOpen()

    for _, globalName in ipairs(BLIZZ_FRAMES) do
        local f = _G[globalName]
        if f then
            setBlizzSuppressed(f, shouldHide)
        end
    end
end

function Frames:HookBlizzard()
    if not self._blizzHooked then
        self._blizzHooked = true
        for _, globalName in ipairs(BLIZZ_FRAMES) do
            local f = _G[globalName]
            if f then
                if hooksecurefunc and f.SetAlpha then
                    pcall(hooksecurefunc, f, "SetAlpha", function(bar, alpha)
                        if Frames._suppressingBlizz then return end
                        local c = cfg()
                        if ns.ready and not ns.conflict and ns.Enabled("vuhdeux")
                            and c and c.hideBlizzardFrames ~= false and not isEditModeOpen() then
                            if alpha ~= 0 then
                                setBlizzSuppressed(bar, true)
                            end
                        end
                    end)
                end
                if f.HookScript then
                    pcall(f.HookScript, f, "OnShow", function(bar)
                        if Frames._suppressingBlizz then return end
                        local c = cfg()
                        if ns.ready and not ns.conflict and ns.Enabled("vuhdeux")
                            and c and c.hideBlizzardFrames ~= false and not isEditModeOpen() then
                            setBlizzSuppressed(bar, true)
                        end
                    end)
                end
            end
        end
    end

    if not self._editModeHooked then
        self._editModeHooked = true
        local em = _G.EditModeManagerFrame
        if em and em.HookScript then
            pcall(em.HookScript, em, "OnShow", function() Frames:ApplyBlizzardSuppression() end)
            pcall(em.HookScript, em, "OnHide", function() Frames:ApplyBlizzardSuppression() end)
        end
        local reg = _G.EventRegistry
        if reg and reg.RegisterCallback then
            pcall(reg.RegisterCallback, reg, "EditMode.Enter", function() Frames:ApplyBlizzardSuppression() end, Frames)
            pcall(reg.RegisterCallback, reg, "EditMode.Exit", function() Frames:ApplyBlizzardSuppression() end, Frames)
        end
    end
end

-- === Anchor & Secure Group Headers ===

local function saveAnchorPosition(anchor)
    if not anchor or not ns.db or not ns.db.ui then return end
    local point, _, relPoint, x, y = anchor:GetPoint()
    if type(point) == "string" and type(relPoint) == "string" and type(x) == "number" and type(y) == "number" then
        ns.db.ui.vuhdeux = {
            point = point,
            relativePoint = relPoint,
            x = math.floor(x + 0.5),
            y = math.floor(y + 0.5),
        }
    end
end

function Frames:BuildAnchor()
    if self.anchor then return self.anchor end
    local anchor = CreateFrame("Frame", "MansaberToolsVuhDeuxAnchor", UIParent)
    anchor:SetSize(240, 24)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    anchor:SetFrameStrata("MEDIUM")
    anchor:Show()
    self.anchor = anchor
    self:RestoreAnchorPosition()
    return anchor
end

function Frames:RestoreAnchorPosition()
    if not self.anchor then return end
    if inCombatNow() then
        self.pendingLayout = true
        return
    end
    local pos = ns.db and ns.db.ui and ns.db.ui.vuhdeux
    self.anchor:ClearAllPoints()
    self.anchor:SetPoint(
        (pos and pos.point) or "CENTER",
        UIParent,
        (pos and pos.relativePoint) or "CENTER",
        (pos and pos.x) or 0,
        (pos and pos.y) or -160
    )
end

function Frames:ResetPosition()
    if ns.db and ns.db.ui then
        ns.db.ui.vuhdeux = { point = "CENTER", relativePoint = "CENTER", x = 0, y = -160 }
    end
    self:RestoreAnchorPosition()
    ns:Emit("SETTINGS_CHANGED")
end

local function registerLiveButton(btn, isRaid)
    if not btn or btn._hfRegistered then return end
    btn._hfRegistered = true
    btn._isRaid = isRaid == true
    UnitFrame:InitButton(btn, false)
    Frames.liveButtons[#Frames.liveButtons + 1] = btn

    local c = cfg()
    local w = isRaid and ((c and c.raidWidth) or 92) or ((c and c.partyWidth) or 120)
    local h = isRaid and ((c and c.raidHeight) or 38) or ((c and c.partyHeight) or 46)
    UnitFrame:ApplyStyle(btn, w, h, c)

    local unit = btn.GetAttribute and ns.SafeString(btn:GetAttribute("unit")) or nil
    btn._unit = unit
    ClickCast:ApplyToButton(btn, unit)

    if btn.HookScript then
        btn:HookScript("OnAttributeChanged", function(selfBtn, attrName, attrValue)
            if attrName == "unit" then
                local newUnit = ns.SafeString(attrValue)
                selfBtn._unit = newUnit
                Frames:RebuildUnitIndex()
                if not inCombatNow() then
                    ClickCast:ApplyToButton(selfBtn, newUnit)
                else
                    ClickCast.pendingApply = true
                end
                if newUnit then
                    UnitFrame:UpdateAll(selfBtn, newUnit, inCombatNow(), cfg())
                end
            end
        end)
    end
end

function Frames:RebuildUnitIndex()
    wipe(self.buttonsByUnit)
    for i = 1, #self.liveButtons do
        local btn = self.liveButtons[i]
        local u = btn and ((btn.GetAttribute and ns.SafeString(btn:GetAttribute("unit"))) or btn._unit)
        if u and u ~= "" then
            btn._unit = u
            if not self.buttonsByUnit[u] then
                self.buttonsByUnit[u] = {}
            end
            local list = self.buttonsByUnit[u]
            list[#list + 1] = btn
        end
    end
end

function Frames:DiscoverHeaderChildren()
    local function scan(header, isRaid)
        if not header or not header.GetAttribute then return end
        for i = 1, 40 do
            local child = header:GetAttribute("child" .. i)
            if child then
                registerLiveButton(child, isRaid)
                local u = child.GetAttribute and ns.SafeString(child:GetAttribute("unit")) or nil
                child._unit = u
            elseif i > 5 then
                break
            end
        end
    end

    scan(self.partyHeader, false)
    for g = 1, #self.raidHeaders do
        scan(self.raidHeaders[g], true)
    end
    self:RebuildUnitIndex()
end

local function configureHeaderAttributes(header, opts)
    if not header or not header.SetAttribute or inCombatNow() then return end
    -- initialConfigFunction runs inside WoW's RestrictedFrames sandbox where
    -- FrameHandle only exposes restricted-safe methods (SetWidth/SetHeight).
    -- Never call RegisterForClicks here; ClickCast:ApplyToButton handles it
    -- in normal Lua outside combat.
    local initSnippet = string.format([[
        self:SetWidth(%d)
        self:SetHeight(%d)
    ]], opts.width, opts.height)

    -- Use SecureActionButtonTemplate (not SecureUnitButtonTemplate) so clicks go
    -- directly to SecureActionButton_OnClick(self, button, down) instead of
    -- SecureUnitButton_OnClick, which intercepts clicks via Blizzard's
    -- C_ClickBindings and can drop the `down` flag on modern clients.
    header:SetAttribute("template", "SecureActionButtonTemplate")
    header:SetAttribute("templateType", "Button")
    header:SetAttribute("initialConfigFunction", initSnippet)
    header:SetAttribute("showParty", opts.showParty == true)
    header:SetAttribute("showRaid", opts.showRaid == true)
    header:SetAttribute("showPlayer", opts.showPlayer == true)
    header:SetAttribute("showSolo", opts.showSolo == true)
    header:SetAttribute("point", opts.point or "TOP")
    header:SetAttribute("xOffset", opts.xOffset or 0)
    header:SetAttribute("yOffset", opts.yOffset or -opts.spacing)
    header:SetAttribute("unitsPerColumn", 5)
    header:SetAttribute("maxColumns", 1)
    header:SetAttribute("columnSpacing", opts.spacing or 4)
    header:SetAttribute("columnAnchorPoint", "LEFT")
    if opts.groupFilter then
        header:SetAttribute("groupFilter", tostring(opts.groupFilter))
        header:SetAttribute("groupingOrder", tostring(opts.groupFilter))
        header:SetAttribute("groupBy", "GROUP")
    else
        header:SetAttribute("sortMethod", "INDEX")
    end
end

local function attachHeaderChildHook(header, isRaid)
    if not header or not header.HookScript or header._hfChildHooked then return end
    header._hfChildHooked = true
    header:HookScript("OnAttributeChanged", function(_, attrName, attrValue)
        if type(attrName) == "string" and attrName:match("^child%d+$") and attrValue then
            registerLiveButton(attrValue, isRaid)
            Frames:RebuildUnitIndex()
            if attrValue._unit then
                UnitFrame:UpdateAll(attrValue, attrValue._unit, inCombatNow(), cfg())
            end
        end
    end)
end

function Frames:BuildHeaders()
    if self.partyHeader then return end
    if inCombatNow() then
        self.pendingLayout = true
        return
    end
    local anchor = self:BuildAnchor()

    -- Party (+ optional solo) SecureGroupHeaderTemplate
    local party = CreateFrame("Frame", "MansaberToolsVuhDeuxPartyHeader", anchor, "SecureGroupHeaderTemplate")
    party:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
    party:Hide()
    attachHeaderChildHook(party, false)
    self.partyHeader = party

    -- 8 Raid subgroup headers (groups 1..8)
    for g = 1, 8 do
        local rh = CreateFrame("Frame", "MansaberToolsVuhDeuxRaidHeader" .. g, anchor, "SecureGroupHeaderTemplate")
        rh:Hide()
        attachHeaderChildHook(rh, true)
        self.raidHeaders[g] = rh
    end
end

function Frames:ApplyLayout()
    if inCombatNow() then
        self.pendingLayout = true
        return false
    end
    self.pendingLayout = false

    local c = cfg()
    if not c then return false end
    self:BuildAnchor()
    self.anchor:Show()
    self:BuildHeaders()

    local enabled = ns.ready and not ns.conflict and ns.Enabled("vuhdeux")
    local spacing = c.spacing or 4
    local pw, ph = c.partyWidth or 120, c.partyHeight or 46
    local rw, rh = c.raidWidth or 92, c.raidHeight or 38
    local raidLayout = c.raidLayout or "columns"
    local growLeft = (c.raidGrowDir == "left")

    -- Hide headers before mutating attributes so re-showing them always runs
    -- a single clean SecureGroupHeader_Update pass with the final attributes.
    self.partyHeader:Hide()
    for g = 1, 8 do
        self.raidHeaders[g]:Hide()
    end

    -- Configure Party header
    configureHeaderAttributes(self.partyHeader, {
        width = pw,
        height = ph,
        spacing = spacing,
        showParty = true,
        showPlayer = true,
        showRaid = false,
        showSolo = c.showSolo == true,
        point = "TOP",
        xOffset = 0,
        yOffset = -spacing,
    })

    -- Configure Raid subgroup headers
    for g = 1, 8 do
        local header = self.raidHeaders[g]
        header:ClearAllPoints()
        if raidLayout == "rows" then
            if growLeft then
                header:SetPoint("TOPRIGHT", self.anchor, "TOPLEFT", rw, -(g - 1) * (rh + spacing))
                configureHeaderAttributes(header, {
                    width = rw,
                    height = rh,
                    spacing = spacing,
                    showParty = false,
                    showPlayer = false,
                    showRaid = true,
                    showSolo = false,
                    groupFilter = g,
                    point = "RIGHT",
                    xOffset = -spacing,
                    yOffset = 0,
                })
            else
                header:SetPoint("TOPLEFT", self.anchor, "TOPLEFT", 0, -(g - 1) * (rh + spacing))
                configureHeaderAttributes(header, {
                    width = rw,
                    height = rh,
                    spacing = spacing,
                    showParty = false,
                    showPlayer = false,
                    showRaid = true,
                    showSolo = false,
                    groupFilter = g,
                    point = "LEFT",
                    xOffset = spacing,
                    yOffset = 0,
                })
            end
        else
            local colOffset = (g - 1) * (rw + spacing)
            header:SetPoint("TOPLEFT", self.anchor, "TOPLEFT", growLeft and -colOffset or colOffset, 0)
            configureHeaderAttributes(header, {
                width = rw,
                height = rh,
                spacing = spacing,
                showParty = false,
                showPlayer = false,
                showRaid = true,
                showSolo = false,
                groupFilter = g,
                point = "TOP",
                xOffset = 0,
                yOffset = -spacing,
            })
        end
    end

    -- Show/hide headers based on enabled state & preview
    local showLive = enabled and not self.preview.active
    if showLive then
        if isInRaidNow() then
            for g = 1, 8 do self.raidHeaders[g]:Show() end
        elseif isInGroupNow() or c.showSolo == true then
            self.partyHeader:Show()
        end
    end

    self:DiscoverHeaderChildren()

    -- Re-style & reapply click-cast bindings to all live buttons
    for i = 1, #self.liveButtons do
        local btn = self.liveButtons[i]
        if btn then
            local w = btn._isRaid and rw or pw
            local h = btn._isRaid and rh or ph
            UnitFrame:ApplyStyle(btn, w, h, c)
            ClickCast:ApplyToButton(btn, btn._unit)
        end
    end

    self:RefreshAllLiveUnits()
    self:ApplyBlizzardSuppression()
    self:UpdateControlBar()

    if showLive and C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if not ns.Enabled("vuhdeux") or Frames.preview.active then return end
            Frames:DiscoverHeaderChildren()
            if not inCombatNow() then
                ClickCast:ApplyAll(Frames.liveButtons)
            end
            Frames:RefreshAllLiveUnits()
        end)
    end
    return true
end

function Frames:RefreshAllLiveUnits()
    local c = cfg()
    local combat = inCombatNow()
    for i = 1, #self.liveButtons do
        local btn = self.liveButtons[i]
        if btn and btn._unit then
            UnitFrame:UpdateAll(btn, btn._unit, combat, c)
        end
    end
end

function Frames:RefreshAllHealth()
    if not ns.Enabled("vuhdeux") or self.preview.active then return end
    local c = cfg()
    for i = 1, #self.liveButtons do
        local btn = self.liveButtons[i]
        if btn and btn._unit then
            UnitFrame:UpdateHealth(btn, btn._unit, c)
        end
    end
end

function Frames:RefreshAllAuras(forceCombat)
    local c = cfg()
    local combat = forceCombat ~= nil and forceCombat or inCombatNow()
    for i = 1, #self.liveButtons do
        local btn = self.liveButtons[i]
        if btn and btn._unit then
            UnitFrame:UpdateAuras(btn, btn._unit, combat, c)
        end
    end
end

function Frames:RefreshAllRanges()
    if not ns.Enabled("vuhdeux") or self.preview.active then return end
    local c = cfg()
    for i = 1, #self.liveButtons do
        local btn = self.liveButtons[i]
        if btn and btn._unit then
            UnitFrame:UpdateRange(btn, btn._unit, c)
            if UnitFrame:UpdateStatusText(btn, btn._unit) then
                UnitFrame:UpdateHealth(btn, btn._unit, c)
            end
        end
    end
end

-- === Unlocked Drag Handle (Shown ONLY while Unlocked from Settings, OOC) ===

function Frames:BuildControlBar()
    if self.controlBar then return self.controlBar end
    local anchor = self:BuildAnchor()

    local bar = CreateFrame("Frame", "MansaberToolsVuhDeuxControlBar", anchor, "BackdropTemplate")
    bar:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4)
    bar:SetSize(224, 24)
    bar:SetFrameStrata("FULLSCREEN")
    bar:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    bar:SetBackdropColor(ns.Palette.header[1], ns.Palette.header[2], ns.Palette.header[3], 0.96)
    bar:SetBackdropBorderColor(ns.Palette.border[1], ns.Palette.border[2], ns.Palette.border[3], 1)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function()
        if Frames.unlocked and not inCombatNow() then
            anchor:StartMoving()
        end
    end)
    bar:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        saveAnchorPosition(anchor)
        ns:Emit("SETTINGS_CHANGED")
    end)

    local dragHint = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dragHint:SetPoint("LEFT", bar, "LEFT", 8, 0)
    dragHint:SetText("|cffffd147VuhDeux|r (drag)")
    bar.dragHint = dragHint

    local lockBtn = ns.CreateSmallButton(bar, 54, 18, "Lock")
    lockBtn:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    lockBtn:SetScript("OnClick", function()
        Frames:SetUnlocked(false)
    end)
    bar.lockBtn = lockBtn

    bar:Hide()
    self.controlBar = bar
    return bar
end

function Frames:UpdateControlBar()
    local enabled = ns.ready and not ns.conflict and ns.Enabled("vuhdeux")
    if not enabled or not self.unlocked or self.preview.active or inCombatNow() then
        if self.controlBar then
            self.controlBar:Hide()
        end
        return
    end

    local anchor = self:BuildAnchor()
    anchor:Show()
    local bar = self:BuildControlBar()
    bar:SetFrameStrata("FULLSCREEN")
    bar:Show()
end

function Frames:SetUnlocked(unlocked)
    local want = unlocked == true
    if want and inCombatNow() then
        ns.Print("Cannot unlock Mansaber VuhDeux during combat.")
        return false
    end
    if want and self.preview.active then
        self.preview.active = false
        if self.previewContainer then self.previewContainer:Hide() end
        self:ApplyLayout()
    end
    self.unlocked = want
    if not want and self.anchor then
        self.anchor:StopMovingOrSizing()
        saveAnchorPosition(self.anchor)
    end
    self:UpdateControlBar()
    ns:Emit("SETTINGS_CHANGED")
    return true
end

-- === Mouse-Draggable Unlock / Live Preview Mode ===

local function buildPreviewUI()
    if Frames.previewContainer then return Frames.previewContainer end
    local anchor = Frames:BuildAnchor()

    local cont = CreateFrame("Frame", "MansaberToolsVuhDeuxPreview", anchor, "BackdropTemplate")
    cont:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
    cont:SetSize(120, 240)
    cont:SetFrameStrata("FULLSCREEN")
    cont:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = -2, right = -2, top = -2, bottom = -2 },
    })
    cont:SetBackdropColor(0.03, 0.055, 0.11, 0.40)
    cont:SetBackdropBorderColor(ns.Palette.border[1], ns.Palette.border[2], ns.Palette.border[3], 0.80)
    cont:EnableMouse(true)
    cont:RegisterForDrag("LeftButton")
    cont:SetScript("OnDragStart", function()
        if not inCombatNow() then anchor:StartMoving() end
    end)
    cont:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        saveAnchorPosition(anchor)
        ns:Emit("SETTINGS_CHANGED")
    end)
    cont:Hide()
    Frames.previewContainer = cont

    -- Draggable top bar above the preview grid
    local bar = CreateFrame("Frame", nil, cont, "BackdropTemplate")
    bar:SetPoint("BOTTOMLEFT", cont, "TOPLEFT", 0, 4)
    bar:SetSize(392, 26)
    bar:SetFrameStrata("FULLSCREEN")
    bar:SetBackdrop(ns.Backdrop.panel)
    bar:SetBackdropColor(ns.Palette.header[1], ns.Palette.header[2], ns.Palette.header[3], 0.97)
    bar:SetBackdropBorderColor(ns.Palette.border[1], ns.Palette.border[2], ns.Palette.border[3], 1)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function()
        if not inCombatNow() then anchor:StartMoving() end
    end)
    bar:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        saveAnchorPosition(anchor)
        ns:Emit("SETTINGS_CHANGED")
    end)
    Frames.previewBar = bar

    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("LEFT", bar, "LEFT", 8, 0)
    title:SetText("|cffffd147VuhDeux|r (drag)")
    Frames.previewTitle = title

    local lockBtn = ns.CreateSmallButton(bar, 54, 20, "Done")
    lockBtn:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    lockBtn:SetScript("OnClick", function() Frames:SetPreview(false) end)

    local resetBtn = ns.CreateSmallButton(bar, 54, 20, "Reset")
    resetBtn:SetPoint("RIGHT", lockBtn, "LEFT", -4, 0)
    resetBtn:SetScript("OnClick", function() Frames:ResetPosition() end)

    local sizes = { 40, 20, 10, 5 }
    local prevBtn = resetBtn
    Frames.previewSizeButtons = {}
    for _, count in ipairs(sizes) do
        local b = ns.CreateSmallButton(bar, 32, 20, tostring(count))
        b:SetPoint("RIGHT", prevBtn, "LEFT", -3, 0)
        b:SetScript("OnClick", function() Frames:SetPreview(true, count) end)
        Frames.previewSizeButtons[count] = b
        prevBtn = b
    end

    Frames.previewButtons = {}
    for i = 1, 40 do
        local cell = CreateFrame("Frame", nil, cont)
        UnitFrame:InitButton(cell, true)
        cell:EnableMouse(true)
        cell:RegisterForDrag("LeftButton")
        cell:SetScript("OnDragStart", function()
            if not inCombatNow() then anchor:StartMoving() end
        end)
        cell:SetScript("OnDragStop", function()
            anchor:StopMovingOrSizing()
            saveAnchorPosition(anchor)
            ns:Emit("SETTINGS_CHANGED")
        end)
        cell:Hide()
        Frames.previewButtons[i] = cell
    end

    return cont
end

local function renderPreviewCell(cell, sample, idx, c, now)
    local isRaid = Frames.preview.count > 5
    local w = isRaid and (c.raidWidth or 92) or (c.partyWidth or 120)
    local h = isRaid and (c.raidHeight or 38) or (c.partyHeight or 46)
    UnitFrame:ApplyStyle(cell, w, h, c)

    local label = sample.name
    if idx > #PREVIEW_SAMPLE_UNITS then
        label = sample.name .. tostring(idx)
    end
    cell.nameText:SetText(label)

    cell.healthBar:SetMinMaxValues(0, 100)
    local hpVal = sample.dead and 0 or math.floor(sample.hp * 100)
    cell.healthBar:SetValue(hpVal)

    local r, g, b = 0.28, 0.28, 0.32
    if not sample.dead then
        local rc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[sample.class]
        if rc then
            r, g, b = rc.r, rc.g, rc.b
        else
            r, g, b = 0.28, 0.68, 0.42
        end
    end
    cell.healthBar:SetStatusBarColor(r, g, b, 1)

    local healVal = (not sample.dead and sample.myHeal) and math.floor(sample.myHeal * 100) or 0
    UnitFrame:ApplyHealPredictionValues(cell, hpVal, 100, healVal, c.showHealPrediction ~= false)
    if cell.absorbBar then
        cell.absorbBar:Hide()
    end

    if sample.dead then
        cell.statusText:SetText("|cffe57373DEAD|r")
        cell.statusText:Show()
    else
        cell.statusText:Hide()
    end

    -- Power bar
    local pMode = c.powerBarMode or "mana"
    local samplePowerType = sample.powerType or 0
    local showPower = (pMode == "all")
        or (pMode == "mana" and samplePowerType == 0)
        or (pMode == "healers" and sample.role == "HEALER")
    if showPower then
        local colorType = (pMode == "all") and samplePowerType or 0
        cell.powerBar:SetMinMaxValues(0, 100)
        cell.powerBar:SetValue(math.floor((sample.mana or 0.7) * 100))
        UnitFrame:ApplyPowerColor(cell.powerBar, colorType)
    end
    UnitFrame:SetPowerBarVisible(cell, showPower, c)

    -- Role icon & mark
    UnitFrame:ApplyRoleIcon(cell, sample.role, c)
    cell.raidMark:Hide()

    -- Alpha (out of range sample)
    cell:SetAlpha(sample.rangeOut and (c.outOfRangeAlpha or 0.45) or 1.0)

    -- Sample HoTs with live spinning wheel + countdown to 0
    local maxHoTs = math.min(#cell.hotIcons, c.maxHoTs or 4)
    local hotUsed = 0
    if c.showHoTs ~= false and not sample.dead then
        for i = 1, math.min(#sample.hots, maxHoTs) do
            local ht = sample.hots[i]
            hotUsed = hotUsed + 1
            local slot = cell.hotIcons[hotUsed]
            slot:SetAlpha(1)
            slot.icon:SetTexture(ht.icon)
            slot:SetBackdropBorderColor(0.28, 0.85, 0.45, 0.95)
            Auras.ApplyCooldown(slot, nil, {
                duration = ht.dur,
                expirationTime = now + ht.rem,
            }, c.showHoTCountdown ~= false)
            if ht.stacks and ht.stacks > 1 then
                slot.count:SetText(tostring(ht.stacks))
                slot.count:Show()
            else
                slot.count:SetText("")
                slot.count:Hide()
            end
            slot:Show()
        end
    end
    for i = hotUsed + 1, #cell.hotIcons do cell.hotIcons[i]:Hide() end

    -- Sample Buffs (e.g. Mark of the Wild)
    local buffUsed = 0
    if c.showBuffs ~= false and not sample.dead then
        local watched = Spells.GetWatchedBuffGroups(c)
        local watchedByKey = {}
        for i = 1, #watched do watchedByKey[watched[i].key] = watched[i] end

        if c.buffDisplayMode == "missing" then
            local sampleMissing = nil
            for i = 1, #watched do
                if not watched[i].skipMissing then
                    sampleMissing = watched[i]
                    break
                end
            end
            sampleMissing = sampleMissing or watched[1]
            if #sample.buffs == 0 and sampleMissing then
                buffUsed = 1
                local slot = cell.buffIcons[1]
                slot:SetAlpha(0.72)
                slot.icon:SetTexture(sampleMissing.icon or 136078)
                slot:SetBackdropBorderColor(0.95, 0.70, 0.18, 0.95)
                slot.cooldown:Hide()
                slot.count:SetText("!")
                slot.count:Show()
                slot:Show()
            end
        else
            for i = 1, #sample.buffs do
                local bf = sample.buffs[i]
                if watchedByKey[bf.key] then
                    buffUsed = buffUsed + 1
                    local slot = cell.buffIcons[buffUsed]
                    slot:SetAlpha(1)
                    slot.icon:SetTexture(bf.icon)
                    slot:SetBackdropBorderColor(0.35, 0.72, 0.95, 0.9)
                    slot.cooldown:Hide()
                    slot.count:Hide()
                    slot:Show()
                    if buffUsed >= #cell.buffIcons then break end
                end
            end
        end
    end
    for i = buffUsed + 1, #cell.buffIcons do cell.buffIcons[i]:Hide() end

    -- Sample Defensives (Shield Wall, Blessing of Protection)
    local defUsed = 0
    if c.showDefensives ~= false and not sample.dead then
        for i = 1, math.min(#sample.defs, #cell.defIcons) do
            local df = sample.defs[i]
            defUsed = defUsed + 1
            local slot = cell.defIcons[defUsed]
            slot:SetAlpha(1)
            slot.icon:SetTexture(df.icon)
            if df.kind == "external" then
                slot:SetBackdropBorderColor(0.28, 0.88, 1.00, 1)
            else
                slot:SetBackdropBorderColor(1.00, 0.78, 0.22, 1)
            end
            Auras.ApplyCooldown(slot, nil, {
                duration = df.dur,
                expirationTime = now + df.rem,
            }, true)
            slot.count:Hide()
            slot:Show()
        end
    end
    for i = defUsed + 1, #cell.defIcons do cell.defIcons[i]:Hide() end

    -- Sample Debuffs (Off / Dispellable / All)
    local dMode = c.debuffMode or "dispellable"
    local debUsed = 0
    local hasDisp = false
    local dispCol = nil
    if dMode ~= "off" and not sample.dead then
        local maxDeb = math.min(#cell.debuffIcons, c.maxDebuffs or 3)
        for i = 1, #sample.debuffs do
            local dbEntry = sample.debuffs[i]
            if dMode == "all" or dbEntry.dispellable then
                debUsed = debUsed + 1
                local slot = cell.debuffIcons[debUsed]
                local col = Spells.GetDispelColor(dbEntry.dispel)
                slot:SetAlpha(1)
                slot.icon:SetTexture(dbEntry.icon)
                slot:SetBackdropBorderColor(col[1], col[2], col[3], 1)
                Auras.ApplyCooldown(slot, nil, {
                    duration = dbEntry.dur,
                    expirationTime = now + dbEntry.rem,
                }, true)
                slot.count:Hide()
                slot:Show()
                if dbEntry.dispellable and not hasDisp then
                    hasDisp = true
                    dispCol = col
                end
                if debUsed >= maxDeb then break end
            end
        end
    end
    for i = debUsed + 1, #cell.debuffIcons do cell.debuffIcons[i]:Hide() end

    -- Border & dispel tint
    if hasDisp and c.dispelHighlight ~= false and dispCol then
        cell.dispelTint:SetColorTexture(dispCol[1], dispCol[2], dispCol[3], 0.22)
        cell.dispelTint:Show()
        cell.bg:SetBackdropBorderColor(dispCol[1], dispCol[2], dispCol[3], 1)
    else
        cell.dispelTint:Hide()
        if sample.aggro then
            cell.bg:SetBackdropBorderColor(0.95, 0.18, 0.18, 1)
        else
            cell.bg:SetBackdropBorderColor(0.18, 0.22, 0.28, 1)
        end
    end
end

function Frames:RenderPreview()
    if not self.preview.active then return end
    local anchor = self:BuildAnchor()
    anchor:Show()
    local cont = buildPreviewUI()
    local c = cfg() or {}
    local count = self.preview.count or 5
    local isRaid = count > 5
    local w = isRaid and (c.raidWidth or 92) or (c.partyWidth or 120)
    local h = isRaid and (c.raidHeight or 38) or (c.partyHeight or 46)
    local spacing = c.spacing or 4
    local raidLayout = c.raidLayout or "columns"
    local growLeft = (c.raidGrowDir == "left")
    local now = (GetTime and GetTime()) or 0

    local numGroups = math.max(1, math.ceil(count / 5))
    local perGroup = math.min(5, count)
    local gridW, gridH
    if isRaid and raidLayout == "rows" then
        gridW = perGroup * w + math.max(0, perGroup - 1) * spacing
        gridH = numGroups * h + math.max(0, numGroups - 1) * spacing
    else
        gridW = numGroups * w + math.max(0, numGroups - 1) * spacing
        gridH = perGroup * h + math.max(0, perGroup - 1) * spacing
    end
    cont:ClearAllPoints()
    if growLeft then
        -- Keep Group 1 pinned at anchor and spill extra groups/columns to the left.
        cont:SetPoint("TOPRIGHT", anchor, "TOPLEFT", w, 0)
    else
        cont:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
    end
    cont:SetSize(math.max(1, gridW), math.max(1, gridH))
    cont:SetFrameStrata("FULLSCREEN")
    if self.previewBar then
        self.previewBar:ClearAllPoints()
        if growLeft then
            self.previewBar:SetPoint("BOTTOMRIGHT", cont, "TOPRIGHT", 0, 4)
        else
            self.previewBar:SetPoint("BOTTOMLEFT", cont, "TOPLEFT", 0, 4)
        end
        self.previewBar:SetFrameStrata("FULLSCREEN")
        self.previewBar:Show()
    end
    if self.previewTitle then
        local modeLbl = count <= 5 and "5-Party" or (tostring(count) .. "-Raid")
        self.previewTitle:SetText("|cff4fc3f7VuhDeux " .. modeLbl .. "|r (drag)")
    end
    if self.previewSizeButtons then
        for sz, btn in pairs(self.previewSizeButtons) do
            local label = tostring(sz)
            btn:SetText(sz == count and ("|cff4fc3f7" .. label .. "|r") or label)
        end
    end

    for i = 1, 40 do
        local cell = self.previewButtons[i]
        if i <= count then
            local sample = PREVIEW_SAMPLE_UNITS[((i - 1) % #PREVIEW_SAMPLE_UNITS) + 1]
            local grp = math.floor((i - 1) / 5)
            local pos = (i - 1) % 5
            cell:ClearAllPoints()
            if growLeft then
                if isRaid and raidLayout == "rows" then
                    cell:SetPoint("TOPRIGHT", cont, "TOPRIGHT", -pos * (w + spacing), -grp * (h + spacing))
                else
                    cell:SetPoint("TOPRIGHT", cont, "TOPRIGHT", -grp * (w + spacing), -pos * (h + spacing))
                end
            else
                if isRaid and raidLayout == "rows" then
                    cell:SetPoint("TOPLEFT", cont, "TOPLEFT", pos * (w + spacing), -grp * (h + spacing))
                else
                    cell:SetPoint("TOPLEFT", cont, "TOPLEFT", grp * (w + spacing), -pos * (h + spacing))
                end
            end
            renderPreviewCell(cell, sample, i, c, now)
            cell:Show()
        else
            cell:Hide()
        end
    end

    cont:Show()
end

function Frames:SetPreview(active, count)
    local want = active == true
    if want and inCombatNow() then
        ns.Print("Cannot unlock Mansaber VuhDeux preview during combat.")
        return false
    end
    if count == 5 or count == 10 or count == 20 or count == 40 then
        self.preview.count = count
    end
    self.preview.active = want
    if want then
        self.unlocked = false
        self:RenderPreview()
    elseif self.previewContainer then
        self.previewContainer:Hide()
    end
    self:ApplyLayout()
    ns:Emit("SETTINGS_CHANGED")
    return true
end

-- === WoW Forever (16001) Live API Probe (for Phase 2 Healer CD Tracker) ===

function Frames:RunAPIProbe()
    local ver, build, _, iface = "", "", "", 0
    if GetBuildInfo then
        local ok, v, b, d, i = pcall(GetBuildInfo)
        if ok then ver, build, _, iface = v, b, d, i end
    end

    local lines = {}
    local function add(msg)
        lines[#lines + 1] = msg
        ns.Print(msg)
    end

    add(string.format("VuhDeux API Probe | Build=%s (%s) Interface=%s | InCombat=%s",
        tostring(ver), tostring(build), tostring(iface), tostring(inCombatNow())))

    local hasUA = C_UnitAuras ~= nil
    add(string.format("  C_UnitAuras=%s GetUnitAuras=%s GetAuraDuration=%s DispelColor=%s AppCount=%s",
        tostring(hasUA),
        tostring(hasUA and C_UnitAuras.GetUnitAuras ~= nil),
        tostring(hasUA and C_UnitAuras.GetAuraDuration ~= nil),
        tostring(hasUA and C_UnitAuras.GetAuraDispelTypeColor ~= nil),
        tostring(hasUA and C_UnitAuras.GetAuraApplicationDisplayCount ~= nil)))

    local probeBtn = self.liveButtons[1]
    local probeCD = probeBtn and probeBtn.hotIcons and probeBtn.hotIcons[1] and probeBtn.hotIcons[1].cooldown
    add(string.format("  SetCooldownFromDurationObject=%s SetAlphaFromBoolean=%s CLEU=%s",
        tostring(probeCD ~= nil and probeCD.SetCooldownFromDurationObject ~= nil),
        tostring(probeBtn ~= nil and probeBtn.SetAlphaFromBoolean ~= nil),
        tostring(_G.CombatLogGetCurrentEventInfo ~= nil)))

    local hp = UnitHealth and UnitHealth("player")
    local sampleUnit = (isInRaidNow() and "raid1") or (isInGroupNow() and "party1") or "player"
    local rawMyHeal = UnitGetIncomingHeals and UnitGetIncomingHeals(sampleUnit, "player") or nil
    add(string.format("  HealPred: UnitGetIncomingHeals=%s CalcAPI=%s MyHealSecret=%s",
        tostring(_G.UnitGetIncomingHeals ~= nil),
        tostring(_G.CreateUnitHealPredictionCalculator ~= nil and _G.UnitGetDetailedHealPrediction ~= nil),
        tostring(ns.IsSecret(rawMyHeal))))
    local hotList = Auras.Fetch(sampleUnit, "HELPFUL|PLAYER|RAID_IN_COMBAT", 4)
    local playerHelpList = Auras.Fetch(sampleUnit, "HELPFUL|PLAYER", 16)
    local playerHarmList = Auras.Fetch(sampleUnit, "HARMFUL|PLAYER", 4)
    local defList = Auras.Fetch(sampleUnit, "HELPFUL|BIG_DEFENSIVE", 4)
    local extList = Auras.Fetch(sampleUnit, "HELPFUL|EXTERNAL_DEFENSIVE", 4)
    local dispList = Auras.Fetch(sampleUnit, "HARMFUL|RAID_PLAYER_DISPELLABLE", 4)
    local raidDebList = Auras.Fetch(sampleUnit, "HARMFUL|RAID", 4)
    local allDebList = Auras.Fetch(sampleUnit, "HARMFUL", 8)

    local firstHotSecret = "n/a"
    if hotList[1] then
        firstHotSecret = string.format("name=%s dur=%s",
            tostring(ns.IsSecret(hotList[1].name)),
            tostring(ns.IsSecret(hotList[1].duration)))
    elseif playerHelpList[1] then
        firstHotSecret = string.format("pName=%s pDur=%s",
            tostring(ns.IsSecret(playerHelpList[1].name)),
            tostring(ns.IsSecret(playerHelpList[1].duration)))
    end
    local firstDebSecret = "n/a"
    if allDebList[1] then
        firstDebSecret = string.format("name=%s dispel=%s",
            tostring(ns.IsSecret(allDebList[1].name)),
            tostring(ns.IsSecret(allDebList[1].dispelName)))
    end

    add(string.format("  Unit=%s UnitHealthSecret=%s | HoTs=%d PlayerBuffs=%d PlayerDebuffs=%d (%s) BigDef=%d ExtDef=%d Dispel=%d RaidDeb=%d AllDeb=%d (%s)",
        sampleUnit, tostring(ns.IsSecret(hp)), #hotList, #playerHelpList, #playerHarmList, firstHotSecret, #defList, #extList, #dispList, #raidDebList, #allDebList, firstDebSecret))

    local c = cfg() or {}
    local pHdr = self.partyHeader
    local pChild1 = pHdr and pHdr.GetAttribute and pHdr:GetAttribute("child1") or nil
    local pChildUnit = pChild1 and pChild1.GetAttribute and ns.SafeString(pChild1:GetAttribute("unit")) or "nil"
    add(string.format("  Headers: InGroup=%s InRaid=%s ShowSolo=%s | PartyShown=%s Child1=%s(shown=%s unit=%s) | LiveBtns=%d",
        tostring(isInGroupNow()), tostring(isInRaidNow()), tostring(c.showSolo == true),
        tostring(pHdr ~= nil and pHdr.IsShown and pHdr:IsShown() == true),
        tostring(pChild1 ~= nil),
        tostring(pChild1 ~= nil and pChild1.IsShown and pChild1:IsShown() == true),
        tostring(pChildUnit), #self.liveButtons))

    if Spells.GetPlayerSpells then
        local allSpells = Spells.GetPlayerSpells(true)
        local hiSpells = Spells.GetPlayerSpells(false)
        add(string.format("  Spellbook: C_SpellBook=%s Legacy=%s | Highest=%d AllRanks=%d",
            tostring(C_SpellBook ~= nil and C_SpellBook.GetNumSpellBookSkillLines ~= nil),
            tostring(_G.GetNumSpellTabs ~= nil),
            #hiSpells, #allSpells))
    end

    if self._lastCastObservation then
        local obs = self._lastCastObservation
        add(string.format("  Last Party/Raid UNIT_SPELLCAST_SUCCEEDED: unit=%s inCombat=%s spellIDSecret=%s value=%s",
            tostring(obs.unit), tostring(obs.inCombat), tostring(obs.secret), tostring(obs.spellID)))
    else
        add("  Last Party/Raid UNIT_SPELLCAST_SUCCEEDED: none seen yet (cast a spell in party/raid combat and re-run /mansaber vuhdeux probe)")
    end

    if ns.ShowCopyDialog then
        ns.ShowCopyDialog("Mansaber VuhDeux — API Probe", lines)
    end
    return lines
end

-- === Central Event Dispatcher & Lifecycle ===

local function isGroupUnitToken(u)
    return u == "player" or u:match("^party%d+$") ~= nil or u:match("^raid%d+$") ~= nil
end

local function dispatchUnitEvent(event, unit)
    if not ns.Enabled("vuhdeux") or Frames.preview.active then return end
    local safeUnit = ns.SafeString(unit)
    if not safeUnit then return end
    local list = Frames.buttonsByUnit[safeUnit]
    if not list and isGroupUnitToken(safeUnit) then
        Frames:DiscoverHeaderChildren()
        list = Frames.buttonsByUnit[safeUnit]
    end
    if not list then return end

    local c = cfg()
    local combat = inCombatNow()
    for i = 1, #list do
        local btn = list[i]
        if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH"
            or event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" then
            UnitFrame:UpdateHealth(btn, safeUnit, c)
        elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
            or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
            UnitFrame:UpdatePower(btn, safeUnit, c)
        elseif event == "UNIT_AURA" then
            UnitFrame:UpdateAuras(btn, safeUnit, combat, c)
        elseif event == "UNIT_THREAT_SITUATION_UPDATE" then
            UnitFrame:UpdateBorder(btn, safeUnit, c)
        elseif event == "UNIT_CONNECTION" or event == "UNIT_NAME_UPDATE" or event == "UNIT_FLAGS"
            or event == "INCOMING_RESURRECT_CHANGED" or event == "UNIT_PHASE" then
            UnitFrame:UpdateIdentity(btn, safeUnit, c)
            UnitFrame:UpdateHealth(btn, safeUnit, c)
            if event == "UNIT_PHASE" then
                UnitFrame:UpdateRange(btn, safeUnit, c)
            end
        end
    end
end

local function onEvent(_, event, arg1, _, arg3, arg4)
    if ns.conflict then return end

    if event == "UNIT_SPELLCAST_SENT" then
        if ns.SafeString(arg1) == "player" and ns.ready and ns.Enabled("vuhdeux") then
            Auras.RecordPlayerSpellCast(arg4, cfg())
        end
        return
    end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local u = ns.SafeString(arg1)
        if u and (u:match("^party%d+$") or u:match("^raid%d+$")) then
            local sec = ns.IsSecret(arg3)
            Frames._lastCastObservation = {
                unit = u,
                inCombat = inCombatNow(),
                secret = sec,
                spellID = sec and "<secret>" or tostring(arg3),
            }
        elseif u == "player" and ns.ready and ns.Enabled("vuhdeux") then
            Auras.RecordPlayerSpellCast(arg3, cfg())
            Frames:RefreshAllHealth()
        end
        return
    end

    if not ns.ready or not ns.Enabled("vuhdeux") then return end

    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_STOP"
        or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if ns.SafeString(arg1) == "player" then
            Frames:RefreshAllHealth()
        end
        return
    end

    if event == "PLAYER_REGEN_DISABLED" then
        if Frames.preview.active then
            Frames.preview.active = false
            if Frames.previewContainer then Frames.previewContainer:Hide() end
        end
        if Frames.unlocked then
            Frames.unlocked = false
            if Frames.anchor then Frames.anchor:StopMovingOrSizing() end
        end
        if Frames.controlBar then Frames.controlBar:Hide() end
        -- Immediately hide combat-hidden buffs on combat entry.
        Frames:RefreshAllAuras(true)
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        if Frames.pendingLayout then
            Frames:ApplyLayout()
        elseif ClickCast.pendingApply then
            ClickCast:ApplyAll(Frames.liveButtons)
        end
        -- Immediately restore out-of-combat buffs on combat exit.
        Frames:RefreshAllAuras(false)
        Frames:ApplyBlizzardSuppression()
        Frames:UpdateControlBar()
        return
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if inCombatNow() then
            Frames:DiscoverHeaderChildren()
            Frames:RefreshAllLiveUnits()
            Frames.pendingLayout = true
        else
            Frames:ApplyLayout()
        end
        return
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED" then
        Spells.InvalidateDispelCache()
        ClickCast:ApplyAll(Frames.liveButtons)
        Frames:RefreshAllAuras(inCombatNow())
        ns:Emit("SETTINGS_CHANGED")
        return
    elseif event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_TAB" then
        Spells.InvalidateDispelCache()
        local c = cfg()
        if Auras and Auras.ConfigureHoTContainer then
            for i = 1, #Frames.liveButtons do
                Auras.ConfigureHoTContainer(Frames.liveButtons[i], c)
            end
        end
        Frames:RefreshAllAuras(inCombatNow())
        ns:Emit("SETTINGS_CHANGED")
        return
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        Frames:RefreshAllAuras(inCombatNow())
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        local c = cfg()
        for i = 1, #Frames.liveButtons do
            local btn = Frames.liveButtons[i]
            if btn and btn._unit then
                UnitFrame:UpdateBorder(btn, btn._unit, c)
            end
        end
        return
    elseif event == "PLAYER_ROLES_ASSIGNED" then
        local c = cfg()
        for i = 1, #Frames.liveButtons do
            local btn = Frames.liveButtons[i]
            if btn and btn._unit then
                UnitFrame:UpdateIdentity(btn, btn._unit, c)
                UnitFrame:UpdatePower(btn, btn._unit, c)
            end
        end
        return
    elseif event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        dispatchUnitEvent("UNIT_FLAGS", "player")
        return
    elseif event == "RAID_TARGET_UPDATE" then
        local c = cfg()
        for i = 1, #Frames.liveButtons do
            local btn = Frames.liveButtons[i]
            if btn and btn._unit then
                UnitFrame:UpdateIdentity(btn, btn._unit, c)
            end
        end
        return
    end

    dispatchUnitEvent(event, arg1)
end

local EVENTS = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH",
    "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_AURA",
    "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
    "UNIT_CONNECTION", "UNIT_NAME_UPDATE", "UNIT_FLAGS",
    "INCOMING_RESURRECT_CHANGED", "UNIT_PHASE",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "UNIT_THREAT_SITUATION_UPDATE",
    "UNIT_SPELLCAST_SENT",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_SUCCEEDED",
    "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE", "PLAYER_ROLES_ASSIGNED",
    "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
    "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "UPDATE_SHAPESHIFT_FORM",
}

function Frames:EnsureEventFrame()
    if self.eventFrame then return self.eventFrame end
    local ef = CreateFrame("Frame")
    for _, ev in ipairs(EVENTS) do
        pcall(ef.RegisterEvent, ef, ev)
    end
    ef:SetScript("OnEvent", onEvent)
    self.eventFrame = ef

    if C_Timer and C_Timer.NewTicker and not self.rangeTicker then
        self.rangeTicker = C_Timer.NewTicker(0.25, function()
            Frames:RefreshAllRanges()
        end)
    end
    return ef
end

function Frames:Enable()
    self:EnsureEventFrame()
    self:HookBlizzard()
    self:ApplyLayout()
end

function Frames:Disable()
    if self.preview.active then
        self.preview.active = false
        if self.previewContainer then self.previewContainer:Hide() end
    end
    if self.unlocked then
        self.unlocked = false
        if self.anchor then self.anchor:StopMovingOrSizing() end
    end
    if self.controlBar then self.controlBar:Hide() end
    if not inCombatNow() then
        if self.partyHeader then self.partyHeader:Hide() end
        for g = 1, #self.raidHeaders do
            self.raidHeaders[g]:Hide()
        end
    else
        self.pendingLayout = true
    end
    self:ApplyBlizzardSuppression()
end

function Frames:Describe()
    local c = cfg() or {}
    local state = ns.Enabled("vuhdeux") and "Active" or "Paused"
    local binds = ClickCast:CountCustomBindings()
    local mode = self.preview.active and ("Preview (" .. tostring(self.preview.count) .. ")")
        or (isInRaidNow() and "Raid")
        or (isInGroupNow() and "Party")
        or (c.showSolo and "Solo" or "Hidden (Solo)")
    return string.format("%s · %s · %d click-cast bind(s) · Debuffs: %s · Buffs: %s",
        state, mode, binds,
        tostring(c.debuffMode or "dispellable"),
        (c.showBuffs == false) and "off" or (c.hideBuffsInCombat ~= false and "OOC only" or "always"))
end

ns:On("VUHDEUX_BINDINGS_CHANGED", function()
    Frames:DiscoverHeaderChildren()
    ClickCast:ApplyAll(Frames.liveButtons)
end)
