local ns = MansaberTools
local Scanner = ns.Bags.Scanner
local Filters = ns.Bags.Filters
local IB = ns.Bags.ItemButton
local Section = ns.Bags.Section
local BagBar = ns.Bags.BagBar
local ContextMenu = ns.Bags.ContextMenu

local Window = {}
Window.__index = Window
ns.Bags.Window = Window

local PAD = 12
local SLOT_GAP = 4
local SECTION_GAP = 10
local HEADER_H = 62
local FOOTER_H = 40
local MAX_CONTENT_H = 520

local function cfg()
    return (ns.db and ns.db.bags) or {
        columns = 10,
        slotSize = 38,
        combineStacks = true,
        showFreeSpace = true,
        qualityBorders = true,
        minQuality = 1,
        dimSearch = true,
        autoOpen = true,
        showBagBar = false,
        gamepadNav = true,
        recentEnabled = true,
        recentMinutes = 30,
        filters = {},
    }
end

function Window:New(opts)
    local w = setmetatable({
        kind = opts.kind or "bags",
        frameName = opts.frameName or "MansaberToolsBagsFrame",
        posKey = opts.posKey or "bags",
        title = opts.title or "Bags",
        hasBagBar = opts.hasBagBar ~= false,
        sections = {},
        activeButtons = {},
        _gridRows = {},
        _preferredCol = nil,
        _lastFocusedIndex = nil,
        _viewportH = MAX_CONTENT_H,
        _totalContentH = 0,
        searchText = "",
        showAll = false,
        hoverBag = nil,
        selectedIndex = nil,
        showingDetails = false,
        hasFocus = true,
        _interactionOpen = {},
        _externalItemBtn = nil,
        _externalItemKind = nil,
        _dirty = false,
        _pendingAction = nil,
    }, Window)
    return w
end

function Window:GetBagIDs()
    return Scanner:GetBagIDs()
end

function Window:IsShown()
    return self.frame and self.frame:IsShown() or false
end

function Window:EnsureFrame()
    if self.frame then return self.frame end

    local f = ns.CreateWindow(self.frameName, 450, 360, {
        strata = "HIGH",
        onDragStop = function(selfFrame)
            if ns.db and ns.db.ui and ns.db.ui[self.posKey] then
                local pt, _, relPt, x, y = selfFrame:GetPoint()
                ns.db.ui[self.posKey].point = pt
                ns.db.ui[self.posKey].relativePoint = relPt
                ns.db.ui[self.posKey].x = x
                ns.db.ui[self.posKey].y = y
            end
        end,
    })
    self.frame = f
    f:SetToplevel(true)

    local pos = ns.db and ns.db.ui and ns.db.ui[self.posKey]
    f:ClearAllPoints()
    if pos and pos.point then
        f:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or 0)
    else
        f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 90)
    end

    -- Own combat-safe Escape handler (never UISpecialFrames, avoiding Forever bag/bank taint).
    if f.EnableKeyboard then f:EnableKeyboard(true) end
    if f.SetPropagateKeyboardInput then f:SetPropagateKeyboardInput(true) end
    f:SetScript("OnKeyDown", function(selfFrame, key)
        if InCombatLockdown and InCombatLockdown() then return end
        if key == "ESCAPE" then
            if selfFrame.SetPropagateKeyboardInput then selfFrame:SetPropagateKeyboardInput(false) end
            if ContextMenu:IsShown() then
                ContextMenu:Back()
            elseif self.searchText ~= "" then
                self:SetSearch("")
            else
                self:Hide()
            end
        else
            if selfFrame.SetPropagateKeyboardInput then selfFrame:SetPropagateKeyboardInput(true) end
        end
    end)
    f:HookScript("OnHide", function(selfFrame)
        if not (InCombatLockdown and InCombatLockdown()) and selfFrame.SetPropagateKeyboardInput then
            selfFrame:SetPropagateKeyboardInput(true)
        end
    end)

    if ns.Controller then ns.Controller:TrackWindow(f) end

    -- Row 1: Title + Action buttons + Close
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("|cffffd147" .. self.title .. "|r")
    self.titleText = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() self:Hide() end)

    local settingsBtn = ns.CreateSmallButton(f, 64, 20, "Config")
    settingsBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    settingsBtn:SetScript("OnClick", function()
        if ns.SettingsUI then ns.SettingsUI:Show("bags") end
    end)
    self.settingsBtn = settingsBtn

    local sortBtn = ns.CreateSmallButton(f, 50, 20, "Sort")
    sortBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -4, 0)
    sortBtn:SetScript("OnClick", function() self:SortBags() end)
    self.sortBtn = sortBtn

    local allBtn = ns.CreateSmallButton(f, 68, 20, "All Slots")
    allBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
    allBtn:SetScript("OnClick", function()
        self.showAll = not self.showAll
        self:Rebuild()
    end)
    self.allSlotsBtn = allBtn

    if self.hasBagBar then
        local bagsBtn = ns.CreateSmallButton(f, 52, 20, "Bags")
        bagsBtn:SetPoint("RIGHT", allBtn, "LEFT", -4, 0)
        bagsBtn:SetScript("OnClick", function()
            local c = cfg()
            c.showBagBar = not c.showBagBar
            self:Rebuild()
            ns:Emit("SETTINGS_CHANGED")
        end)
        self.bagsBtn = bagsBtn
    end

    -- Row 2: Search bar
    local searchBox = ns.CreateInput(f, 220, 20)
    searchBox:SetPoint("TOPLEFT", 16, -34)
    searchBox:SetPoint("TOPRIGHT", -68, -34)
    searchBox:SetScript("OnTextChanged", function(box)
        self.searchText = strtrim(box:GetText() or "")
        if self.searchPlaceholder then
            self.searchPlaceholder:SetShown(self.searchText == "")
        end
        self:ApplyHighlights()
    end)
    searchBox:SetScript("OnEscapePressed", function(box)
        box:SetText("")
        box:ClearFocus()
    end)
    self.searchBox = searchBox

    local placeholder = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", 6, 0)
    placeholder:SetText("Search bags...")
    self.searchPlaceholder = placeholder

    local clearSearch = ns.CreateSmallButton(f, 50, 20, "Clear")
    clearSearch:SetPoint("LEFT", searchBox, "RIGHT", 4, 0)
    clearSearch:SetScript("OnClick", function() self:SetSearch("") end)
    self.clearSearchBtn = clearSearch

    local hdrRule = ns.CreateDivider(f, 0.55)
    hdrRule:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(HEADER_H - 3))
    hdrRule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -(HEADER_H - 3))

    -- Optional Bag Bar
    if self.hasBagBar then
        self.bagBar = BagBar:Create(f, function(bagID)
            self.hoverBag = bagID
            self:ApplyHighlights()
        end)
        self.bagBar:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -HEADER_H)
        self.bagBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -HEADER_H)
    end

    -- Scrollable content area for sections
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -HEADER_H)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, FOOTER_H + 6)
    local content = CreateFrame("Frame", self.frameName .. "Content", scroll)
    content:SetWidth(380)
    content:SetHeight(1)
    scroll:SetScrollChild(content)
    self.scroll = scroll
    self.content = content

    -- Footer: Controller hint line + Free Space + Gold
    local hintText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hintText:SetPoint("BOTTOMLEFT", 12, 24)
    hintText:SetPoint("BOTTOMRIGHT", -12, 24)
    hintText:SetJustifyH("LEFT")
    self.hintText = hintText

    local freeText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    freeText:SetPoint("BOTTOMLEFT", 12, 8)
    self.freeText = freeText

    local moneyText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moneyText:SetPoint("BOTTOMRIGHT", -12, 8)
    self.moneyText = moneyText

    return f
end

function Window:SetSearch(text)
    self.searchText = strtrim(text or "")
    if self.searchBox then
        self.searchBox:SetText(self.searchText)
        if self.searchText == "" then self.searchBox:ClearFocus() end
    end
    if self.searchPlaceholder then
        self.searchPlaceholder:SetShown(self.searchText == "")
    end
    self:ApplyHighlights()
end

function Window:MatchesSearch(entry, sectionName)
    local q = self.searchText:lower()
    if q == "" then return true end
    if entry.empty then return false end
    local hay = table.concat({
        entry.name or "",
        entry.class or "",
        entry.subclass or "",
        sectionName or "",
    }, " "):lower()
    return hay:find(q, 1, true) ~= nil
end

function Window:GetSelectedButton()
    return self.selectedIndex and self.activeButtons[self.selectedIndex] or nil
end

function Window:ApplyHighlights()
    local c = cfg()
    local searching = self.searchText ~= ""
    local dimSearch = c.dimSearch ~= false
    local selBtn = self:GetSelectedButton()
    for _, btn in ipairs(self.activeButtons) do
        local entry = btn._entry
        if entry then
            local dim = false
            local focused = (btn == selBtn)
            local highlight = focused
            if self.hoverBag ~= nil then
                local inHoverBag = (entry.bag == self.hoverBag)
                if not inHoverBag and entry.stacks then
                    for _, s in ipairs(entry.stacks) do
                        if s.bag == self.hoverBag then
                            inHoverBag = true
                            break
                        end
                    end
                end
                if inHoverBag then
                    highlight = true
                else
                    dim = true
                end
            elseif searching and dimSearch then
                dim = not self:MatchesSearch(entry, btn._sectionName)
            end
            btn._dim:SetShown(dim)
            btn._bagHighlight:SetShown(highlight)
            IB:SetFocused(btn, focused)
        end
    end
end

local EXTERNAL_PANELS = {
    { frame = "MerchantFrame", event = "MERCHANT" },
    { frame = "BankFrame", event = "BANK" },
    { frame = "GuildBankFrame", event = "GUILDBANK" },
    { frame = "MailFrame", event = "MAIL" },
    { frame = "TradeFrame", event = "TRADE" },
    { frame = "AuctionFrame", event = "AUCTION" },
    { frame = "AuctionHouseFrame", event = "AUCTION" },
    { frame = "CharacterFrame" },
    { frame = "InspectFrame" },
    { frame = "TradeSkillFrame" },
    { frame = "CraftFrame" },
    { frame = "LootFrame" },
}

function Window:CountExternalPanels()
    local count = 0
    local countedEvent = {}
    for _, spec in ipairs(EXTERNAL_PANELS) do
        local f = _G[spec.frame]
        if f and f.IsShown and f:IsShown() then
            count = count + 1
            if spec.event then countedEvent[spec.event] = true end
        end
    end
    for ev, open in pairs(self._interactionOpen) do
        if open and not countedEvent[ev] then
            count = count + 1
        end
    end
    return count
end

local function isDescendantOf(frame, ancestor)
    local cur = frame
    local depth = 0
    while cur and depth < 12 do
        if cur == ancestor then return true end
        if not cur.GetParent or (cur.IsForbidden and cur:IsForbidden()) then return false end
        cur = cur:GetParent()
        depth = depth + 1
    end
    return false
end

local function readNumMethod(obj, method)
    local fn = obj and obj[method]
    if type(fn) ~= "function" then return nil end
    local ok, val = pcall(fn, obj)
    if ok and not ns.IsSecret(val) and type(val) == "number" then
        return val
    end
    return nil
end

local function classifyExternalItemButton(owner)
    if not owner or ns.IsSecret(owner) or type(owner) ~= "table" then return nil end
    if owner.IsForbidden and owner:IsForbidden() then return nil end
    local name = owner.GetName and owner:GetName()
    local isStr = type(name) == "string" and name ~= ""

    local bankOpen = (_G.BankFrame and _G.BankFrame.IsShown and _G.BankFrame:IsShown())
    if bankOpen then
        if isStr and (name:match("^BankFrameItem%d+$") or name:match("^ReagentBankFrameItem%d+$")) then
            return "bank"
        end
        if isStr and name:match("^ContainerFrame%d+Item%d+$") then
            local p = owner.GetParent and owner:GetParent()
            local bagID = readNumMethod(p, "GetID")
            if bagID and bagID > 0 then
                local isPlayerBag = false
                for _, id in ipairs(Scanner:GetBagIDs()) do
                    if id == bagID then isPlayerBag = true; break end
                end
                if not isPlayerBag then return "bank" end
            end
        end
        if isDescendantOf(owner, _G.BankFrame) then
            local slotNum = readNumMethod(owner, "GetContainerSlotID") or readNumMethod(owner, "GetID")
            local hasBag = readNumMethod(owner, "GetBankTabID") ~= nil or type(rawget(owner, "bagID")) == "number"
            if slotNum and slotNum > 0 and (hasBag or rawget(owner, "icon") or rawget(owner, "Icon")) then
                return "bank"
            end
        end
    end

    local gbankOpen = (_G.GuildBankFrame and _G.GuildBankFrame.IsShown and _G.GuildBankFrame:IsShown())
    if gbankOpen then
        if isStr and name:match("^GuildBankColumn%d+Button%d+$") then
            return "guildbank"
        end
        if isDescendantOf(owner, _G.GuildBankFrame) then
            local slotID = readNumMethod(owner, "GetID") or 0
            local p = owner.GetParent and owner:GetParent()
            local pName = p and p.GetName and p:GetName()
            if slotID >= 1 and slotID <= 98 and ((type(pName) == "string" and pName:match("Column")) or rawget(owner, "icon") or rawget(owner, "Icon")) then
                return "guildbank"
            end
        end
    end

    return nil
end

function Window:ClearExternalItemFocus()
    if self._externalItemBtn ~= nil or self._externalItemKind ~= nil then
        self._externalItemBtn = nil
        self._externalItemKind = nil
        self:UpdateHintText()
        if not (InCombatLockdown and InCombatLockdown()) then
            ns:Emit("ROUTE_REFRESH")
        end
    end
end

function Window:HookTooltipForBankTransfer()
    if self._tooltipBankHooked or not GameTooltip or not GameTooltip.HookScript then return end
    self._tooltipBankHooked = true
    GameTooltip:HookScript("OnShow", function(tip)
        if not ns.Enabled("bags") or ns.Bags.conflict or not self:IsShown() then return end
        if self.hasFocus or (InCombatLockdown and InCombatLockdown()) then
            self:ClearExternalItemFocus()
            return
        end
        local owner = tip.GetOwner and tip:GetOwner()
        local kind = classifyExternalItemButton(owner)
        if kind then
            if self._externalItemBtn ~= owner or self._externalItemKind ~= kind then
                self._externalItemBtn = owner
                self._externalItemKind = kind
                self:UpdateHintText()
                ns:Emit("ROUTE_REFRESH")
            end
        else
            self:ClearExternalItemFocus()
        end
    end)
    GameTooltip:HookScript("OnHide", function()
        self:ClearExternalItemFocus()
    end)
end

function Window:GetExternalTransferRoute()
    if not self:IsShown() or self.hasFocus or (InCombatLockdown and InCombatLockdown()) then return nil, nil end
    local btn = self._externalItemBtn
    if not btn or not self._externalItemKind then return nil, nil end
    if btn.IsShown and not btn:IsShown() then return nil, nil end
    local name = btn.GetName and btn:GetName()
    if type(name) == "string" and name ~= "" then
        return name, "RightButton"
    end
    return nil, nil
end

function Window:TransferExternalItemFallback()
    local btn = self._externalItemBtn
    local kind = self._externalItemKind
    if not btn or not kind or (InCombatLockdown and InCombatLockdown()) then return false end
    -- If it has a global name, PAD3 override routing handles it natively via RightButton.
    local name = btn.GetName and btn:GetName()
    if type(name) == "string" and name ~= "" then return false end

    if kind == "guildbank" then
        local tab = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
        local slot = btn.GetID and btn:GetID()
        if AutoStoreGuildBankItem and tab and slot and slot > 0 then
            pcall(AutoStoreGuildBankItem, tab, slot)
            return true
        end
        return false
    end

    if kind == "bank" then
        local pickupFn = (C_Container and C_Container.PickupContainerItem) or _G.PickupContainerItem
        if not pickupFn then return false end
        local rawBag = rawget(btn, "bagID")
        local bankBag = readNumMethod(btn, "GetBankTabID")
            or (type(rawBag) == "number" and rawBag or nil)
            or readNumMethod(btn.GetParent and btn:GetParent(), "GetID")
        local bankSlot = readNumMethod(btn, "GetContainerSlotID") or readNumMethod(btn, "GetID")
        if not bankBag or not bankSlot or bankSlot <= 0 then return false end
        local _, empties = Scanner:GetAllSlots(self:GetBagIDs())
        local dest = empties and empties[1]
        if not dest then
            ns.Print("No free bag slot available.")
            return true
        end
        pcall(pickupFn, bankBag, bankSlot)
        pcall(pickupFn, dest.bag, dest.slot)
        return true
    end
    return false
end

function Window:HookExternalPanels()
    if not self._hookedExternal then self._hookedExternal = {} end
    for _, spec in ipairs(EXTERNAL_PANELS) do
        local f = _G[spec.frame]
        if f and f.HookScript and not self._hookedExternal[f] then
            self._hookedExternal[f] = true
            f:HookScript("OnShow", function()
                if self:IsShown() then
                    self:SetFocus(false)
                end
            end)
            f:HookScript("OnHide", function()
                if self:IsShown() and self:CountExternalPanels() == 0 then
                    self:SetFocus(true)
                end
            end)
        end
    end
end

function Window:UpdateFocusVisuals()
    if not self.frame or not self.frame.SetBackdropBorderColor then return end
    local extCount = self:CountExternalPanels()
    if self.hasFocus and extCount > 0 then
        local g = ns.Palette and ns.Palette.gold or { 0.96, 0.79, 0.30, 1 }
        self.frame:SetBackdropBorderColor(g[1], g[2], g[3], 1)
    else
        local br = ns.Palette and ns.Palette.border or { 0.78, 0.62, 0.24, 0.96 }
        self.frame:SetBackdropBorderColor(br[1], br[2], br[3], br[4] or 1)
    end
end

function Window:SetFocus(focused, autoSelect)
    local nextFocus = focused ~= false
    local changed = (self.hasFocus ~= nextFocus)
    self.hasFocus = nextFocus
    if nextFocus then
        self._externalItemBtn = nil
        self._externalItemKind = nil
    end
    if not nextFocus then
        if self.selectedIndex then
            self._lastFocusedIndex = self.selectedIndex
        end
        self:ClearSelection()
    elseif autoSelect and #self.activeButtons > 0 and not self.selectedIndex then
        local idx = self._lastFocusedIndex and math.min(self._lastFocusedIndex, #self.activeButtons) or 1
        self:SelectIndex(idx)
    else
        self:UpdateHintText()
        if changed then ns:Emit("ROUTE_REFRESH") end
    end
    self:UpdateFocusVisuals()
end

function Window:UpdateHintText()
    if not self.hintText then return end
    if ContextMenu:IsShown() then
        self.hintText:SetText("|cffffd147D-Pad|r Choose · |cffffd147A|r Select · |cffffd147B|r Back")
        return
    end
    local extCount = self:CountExternalPanels()
    if not self.hasFocus and extCount > 0 then
        if self._externalItemKind == "bank" or self._externalItemKind == "guildbank" then
            self.hintText:SetText("|cffffd147X|r Move to Bags · |cff8fa6c9LT / RT: Focus Bags|r")
        else
            self.hintText:SetText("|cff8fa6c9LT / RT: Focus Bags|r")
        end
        return
    end
    local btn = self:GetSelectedButton()
    if btn and btn._entry then
        local switchHint = extCount > 0 and " · |cffffd147LT/RT|r Window" or " · |cffffd147B|r Close"
        if CursorHasItem and CursorHasItem() then
            self.hintText:SetText("|cffffd147Holding item|r · |cff63b3ffA|r Place/Swap · |cff63b3ffB|r Ungrab")
        elseif btn._entry.empty then
            self.hintText:SetText("|cffffd147Free Space|r · |cff63b3ffA|r Place · |cff63b3ffY|r Menu" .. switchHint)
        else
            self.hintText:SetText("|cff63b3ffA|r Grab · |cff63b3ffX|r Use/Sell · |cff63b3ffY|r Menu" .. switchHint)
        end
    else
        if extCount > 0 then
            self.hintText:SetText("|cff8fa6c9D-Pad: Browse · LT / RT: Switch window|r")
        else
            self.hintText:SetText("|cff8fa6c9D-Pad: Browse · B: Close|r")
        end
    end
end

function Window:ScrollToButton(btn)
    if not self.scroll or not btn or not btn._yTop then return end
    local viewH = self._viewportH or MAX_CONTENT_H
    local maxScroll = math.max(0, (self._totalContentH or 0) - viewH)
    local cur = (self.scroll.GetVerticalScroll and self.scroll:GetVerticalScroll()) or 0
    local top = math.max(0, btn._yTop - 24)
    local bot = (btn._yBottom or btn._yTop) + 8
    if top < cur then
        self.scroll:SetVerticalScroll(math.max(0, math.min(maxScroll, top)))
    elseif bot > cur + viewH then
        self.scroll:SetVerticalScroll(math.max(0, math.min(maxScroll, bot - viewH)))
    end
end

function Window:ShowSelectedTooltip()
    local btn = self:GetSelectedButton()
    if not btn or not btn._entry or not GameTooltip then return end
    GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
    if btn._entry.empty then
        GameTooltip:AddLine("Free Space", 0.5, 0.85, 1.0)
        if CursorHasItem and CursorHasItem() then
            GameTooltip:AddLine("Press A to place held item here", 1, 0.85, 0.3)
        else
            GameTooltip:AddLine("Empty bag slot", 0.7, 0.7, 0.7)
        end
    elseif GameTooltip.SetBagItem then
        pcall(GameTooltip.SetBagItem, GameTooltip, btn._entry.bag, btn._entry.slot)
    else
        GameTooltip:AddLine(btn._entry.name or "Item", 1, 1, 1)
    end
    GameTooltip:Show()
    self.showingDetails = true
end

function Window:ClearSelection()
    if ContextMenu:IsShown() then ContextMenu:Hide() end
    local had = self.selectedIndex ~= nil or self.showingDetails
    self.selectedIndex = nil
    self._preferredCol = nil
    if self.showingDetails then
        self.showingDetails = false
        if GameTooltip then GameTooltip:Hide() end
    end
    self:ApplyHighlights()
    self:UpdateHintText()
    if had then ns:Emit("ROUTE_REFRESH") end
end

function Window:JumpNextSection()
    local n = #self.activeButtons
    if n == 0 then return true end
    local cur = self.selectedIndex
    local curSec = cur and self.activeButtons[cur] and self.activeButtons[cur]._sectionName or nil
    for offset = 1, n do
        local idx = (((cur or 0) + offset - 1) % n) + 1
        local btn = self.activeButtons[idx]
        if btn and btn._sectionName ~= curSec then
            self:SelectIndex(idx)
            return true
        end
    end
    self:SelectIndex(1)
    return true
end

function Window:OpenContextMenu()
    if not self:IsShown() or (InCombatLockdown and InCombatLockdown()) then return false end
    if #self.activeButtons == 0 then return false end
    if not self.selectedIndex then
        self:SelectIndex(1)
    end
    local btn = self:GetSelectedButton()
    if not btn then return false end
    ContextMenu:Open(self, btn)
    return true
end

function Window:IsContextMenuOpen()
    return ContextMenu:IsShown()
end

function Window:SelectIndex(idx, preserveCol)
    local n = #self.activeButtons
    if n == 0 or not idx then
        return self:ClearSelection()
    end
    self.selectedIndex = ((idx - 1) % n) + 1
    local btn = self.activeButtons[self.selectedIndex]
    if not preserveCol and btn then
        self._preferredCol = btn._gridCol
    end
    self:ApplyHighlights()
    self:ScrollToButton(btn)
    self:ShowSelectedTooltip()
    self:UpdateHintText()
    ns:Emit("ROUTE_REFRESH")
end

function Window:ShowSelectedDetails()
    local btn = self:GetSelectedButton()
    if not btn or not btn._entry or not GameTooltip then
        return
    end
    if self.showingDetails then
        self.showingDetails = false
        GameTooltip:Hide()
        return
    end
    self:ShowSelectedTooltip()
end

function Window:MoveGrid(dir)
    local n = #self.activeButtons
    if n == 0 then return true end
    if not self.selectedIndex then
        if dir == "UP" or dir == "LEFT" then
            self:SelectIndex(n)
        else
            self:SelectIndex(1)
        end
        return true
    end
    if dir == "RIGHT" then
        self:SelectIndex(self.selectedIndex + 1)
        return true
    elseif dir == "LEFT" then
        self:SelectIndex(self.selectedIndex - 1)
        return true
    end
    local rows = self._gridRows
    local numRows = rows and #rows or 0
    if numRows == 0 then return true end
    local curBtn = self.activeButtons[self.selectedIndex]
    local curRow = (curBtn and curBtn._gridGlobalRow) or 1
    local wantCol = self._preferredCol or (curBtn and curBtn._gridCol) or 1
    local targetRow
    if dir == "DOWN" then
        targetRow = (curRow % numRows) + 1
    else
        targetRow = ((curRow - 2) % numRows) + 1
    end
    local rowIndices = rows[targetRow]
    if not rowIndices or #rowIndices == 0 then return true end
    local targetCol = math.min(wantCol, #rowIndices)
    self:SelectIndex(rowIndices[targetCol], true)
    return true
end

function Window:Navigate(action)
    if not self:IsShown() or (InCombatLockdown and InCombatLockdown()) or (ns.IsTyping and ns.IsTyping()) then
        return false
    end
    if ContextMenu:IsShown() then
        if action == "BACK" then
            return ContextMenu:Back()
        elseif action == "PREVIOUS_ROW" then
            return ContextMenu:Move(-1)
        elseif action == "NEXT_ROW" then
            return ContextMenu:Move(1)
        elseif action == "ROLE" then
            ContextMenu:Hide()
            return true
        elseif action == "DETAILS" then
            return ContextMenu:Activate()
        end
        return true
    end
    if action == "BACK" then
        if CursorHasItem and CursorHasItem() then
            if ClearCursor then ClearCursor() end
            self:UpdateHintText()
            if self.selectedIndex then self:ShowSelectedTooltip() end
        elseif self.searchText ~= "" then
            self:SetSearch("")
        elseif self.selectedIndex then
            self:ClearSelection()
        else
            self:Hide()
        end
        return true
    elseif action == "NEXT_ROW" then
        return self:MoveGrid("RIGHT")
    elseif action == "PREVIOUS_ROW" then
        return self:MoveGrid("LEFT")
    elseif action == "ROLE" then
        return self:OpenContextMenu()
    elseif action == "DETAILS" then
        if not self.selectedIndex then
            if #self.activeButtons > 0 then
                self:SelectIndex(1)
            end
        else
            self:ShowSelectedDetails()
        end
        return true
    end
    return false
end

function Window:HandleGamePad(button)
    if not self:IsShown() or (InCombatLockdown and InCombatLockdown()) or (ns.IsTyping and ns.IsTyping()) then
        return false
    end

    local extCount = self:CountExternalPanels()
    if cfg().gamepadNav ~= false and (button == "PADRTRIGGER" or button == "PADLTRIGGER") then
        if extCount == 0 then return false end
        local now = GetTime and GetTime() or 0
        if self._lastTriggerAt and (now - self._lastTriggerAt) < 0.25 then
            return true
        end
        if self.hasFocus then
            self._lastTriggerAt = now
            self:SetFocus(false)
            return true
        elseif button == "PADRTRIGGER" or extCount == 1 then
            self._lastTriggerAt = now
            self:SetFocus(true, true)
            return true
        end
        return false
    end

    if ContextMenu:IsShown() then
        return ContextMenu:HandleGamePad(button)
    end

    if button == "PAD2" then
        if CursorHasItem and CursorHasItem() then
            if ClearCursor then ClearCursor() end
            self:UpdateHintText()
            if self.selectedIndex then self:ShowSelectedTooltip() end
            return true
        end
        return false
    end
    if cfg().gamepadNav == false then return false end

    if not self.hasFocus and extCount > 0 then
        if button == "PAD3" and self._externalItemBtn and self._externalItemKind then
            return self:TransferExternalItemFallback()
        end
        return false
    end

    if button == "PADDUP" then
        return self:MoveGrid("UP")
    elseif button == "PADDDOWN" then
        return self:MoveGrid("DOWN")
    elseif button == "PADDLEFT" then
        return self:MoveGrid("LEFT")
    elseif button == "PADDRIGHT" then
        return self:MoveGrid("RIGHT")
    elseif button == "PAD4" then
        return self:OpenContextMenu()
    elseif button == "PAD3" then
        -- Consume X on empty/unfocused slots so vendor Multi-Buy cannot fire while Bags has focus.
        local btn = self:GetSelectedButton()
        if not btn or not btn._entry or btn._entry.empty then
            return true
        end
    end
    return false
end

function Window:HandleGamePadUp(button)
    ContextMenu:HandleGamePadUp(button)
end

function Window:UpdateMoney()
    if not self.moneyText then return end
    local copper = GetMoney and ns.Read(GetMoney) or 0
    self.moneyText:SetText(Scanner.FormatMoney(copper))
end

function Window:SortBags()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("Cannot sort bags during combat.")
        return false
    end
    local sortFn = (C_Container and C_Container.SortBags) or _G.SortBags
    if not sortFn then
        ns.Print("Bag sorting is unavailable on this client.")
        return false
    end
    local ok = pcall(sortFn)
    return ok
end

local function isBetterGroupStack(candidate, current)
    if not current then return true end
    local candLocked = candidate.isLocked == true
    local curLocked = current.isLocked == true
    if candLocked ~= curLocked then
        return not candLocked
    end
    local candCount = candidate.count or 1
    local curCount = current.count or 1
    if candCount ~= curCount then
        return candCount > curCount
    end
    if candidate.bag ~= current.bag then
        return (candidate.bag or 0) < (current.bag or 0)
    end
    return (candidate.slot or 0) < (current.slot or 0)
end

local function applyActiveStack(entry, stack)
    entry.bag = stack.bag
    entry.slot = stack.slot
    entry.count = stack.count or 1
    entry.link = stack.link or entry.link
    entry.isLocked = stack.isLocked == true
end

local function groupSectionEntries(rawItems, combine)
    if not combine then
        local out = {}
        for i, item in ipairs(rawItems) do out[i] = item end
        Filters.SortItems(out)
        return out
    end

    local byKey, out = {}, {}
    for _, item in ipairs(rawItems) do
        local key = item.itemId and tostring(item.itemId) or (item.bag .. ":" .. item.slot)
        local group = byKey[key]
        if not group then
            group = {}
            for k, v in pairs(item) do group[k] = v end
            group.totalCount = item.count or 1
            group.stackCount = 1
            group.stacks = { item }
            byKey[key] = group
            out[#out + 1] = group
        else
            group.totalCount = group.totalCount + (item.count or 1)
            group.stackCount = group.stackCount + 1
            group.stacks[#group.stacks + 1] = item
            if isBetterGroupStack(item, group) then
                applyActiveStack(group, item)
            end
        end
    end
    Filters.SortItems(out)
    return out
end

function Window:BuildSectionModel()
    local c = cfg()
    local bagIDs = self:GetBagIDs()
    local items, empties = Scanner:GetAllSlots(bagIDs)
    local bySection = {}

    for _, item in ipairs(items) do
        local sec = Filters:Classify(item, c)
        bySection[sec] = bySection[sec] or {}
        bySection[sec][#bySection[sec] + 1] = item
    end

    local names = {}
    for name in pairs(bySection) do names[#names + 1] = name end
    table.sort(names, function(a, b) return Filters:CompareSections(a, b, c) end)

    local combine = (c.combineStacks ~= false) and not self.showAll
    local result = {}
    for _, name in ipairs(names) do
        local entries = groupSectionEntries(bySection[name], combine)
        result[#result + 1] = {
            name = name,
            entries = entries,
            rawCount = #bySection[name],
        }
    end

    -- Free Space section: expanded in All Slots mode, or collapsed single tile when enabled
    if self.showAll and #empties > 0 then
        result[#result + 1] = {
            name = Filters.LABELS.FREE_SPACE,
            entries = empties,
            rawCount = #empties,
            isFree = true,
        }
    elseif c.showFreeSpace ~= false and #empties > 0 then
        local firstFree = empties[1]
        for _, e in ipairs(empties) do
            if Scanner:CountsAsFree(e.bag) then firstFree = e; break end
        end
        local summary = Scanner:GetFreeSummary(bagIDs)
        if summary.free > 0 then
            result[#result + 1] = {
                name = Filters.LABELS.FREE_SPACE,
                entries = {
                    { bag = firstFree.bag, slot = firstFree.slot, empty = true, freeCount = summary.free },
                },
                rawCount = summary.free,
                isFree = true,
            }
        end
    end

    table.sort(result, function(a, b) return Filters:CompareSections(a.name, b.name, c) end)
    return result
end

function Window:ReleaseAll()
    for i = #self.activeButtons, 1, -1 do
        IB:Release(self.content, self.activeButtons[i])
        self.activeButtons[i] = nil
    end
    for i = #self.sections, 1, -1 do
        Section:Release(self.sections[i])
        self.sections[i] = nil
    end
end

function Window:Rebuild()
    if not self.frame then return end
    if InCombatLockdown and InCombatLockdown() then
        self._dirty = true
        return
    end
    self._dirty = false
    if ContextMenu:IsShown() then ContextMenu:Hide() end

    local c = cfg()
    local columns = math.max(6, math.min(20, c.columns or 10))
    local slotSize = math.max(28, math.min(56, c.slotSize or 38))
    local gridW = columns * slotSize + (columns - 1) * SLOT_GAP

    local showBar = self.hasBagBar and c.showBagBar == true
    local topOffset = HEADER_H
    if self.bagBar then
        if showBar then
            BagBar:Refresh(self.bagBar, self:GetBagIDs())
            self.bagBar:Show()
            topOffset = HEADER_H + 40
        else
            self.bagBar:Hide()
        end
    end

    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.frame, "TOPLEFT", PAD, -topOffset)
    self.scroll:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -28, FOOTER_H + 6)
    self.content:SetWidth(gridW)

    if self.allSlotsBtn then
        self.allSlotsBtn:SetText("All Slots")
        ns.SetButtonActive(self.allSlotsBtn, self.showAll == true)
    end
    if self.bagsBtn then
        ns.SetButtonActive(self.bagsBtn, showBar == true)
    end

    local prevIdx = self.selectedIndex
    local prevBtn = prevIdx and self.activeButtons[prevIdx]
    local prevSel = prevBtn and prevBtn._entry
    local prevBag = prevSel and prevSel.bag
    local prevSlot = prevSel and prevSel.slot
    local prevItemId = prevSel and prevSel.itemId
    local prevSection = prevBtn and prevBtn._sectionName
    local prevEmpty = prevSel and (prevSel.empty == true) or false
    self:ReleaseAll()
    self._gridRows = {}

    local model = self:BuildSectionModel()
    self._lastModel = model
    local y = 0

    for _, group in ipairs(model) do
        local hint, onClick
        if group.name == Filters.LABELS.RECENT then
            hint = "right-click: clear"
            onClick = function(mouseButton)
                if mouseButton == "RightButton" then
                    Scanner:ClearRecent()
                    self:Rebuild()
                end
            end
        elseif group.isFree then
            hint = self.showAll and "click: collapse" or "click: all slots"
            onClick = function()
                self.showAll = not self.showAll
                self:Rebuild()
            end
        end

        local sec = Section:Acquire(self.content, group.name, "(" .. tostring(group.rawCount) .. ")", hint, onClick)
        sec:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)

        local buttons = {}
        local baseIdx = #self.activeButtons
        for _, entry in ipairs(group.entries) do
            local btn = IB:Acquire(self.content, entry.bag)
            btn._sectionName = group.name
            IB:Update(btn, entry, c)
            buttons[#buttons + 1] = btn
            self.activeButtons[#self.activeButtons + 1] = btn
        end

        local h = Section:Layout(sec, buttons, columns, slotSize, SLOT_GAP, y)
        local lastSecRow = nil
        for i, btn in ipairs(buttons) do
            if btn._gridSecRow ~= lastSecRow then
                self._gridRows[#self._gridRows + 1] = {}
                lastSecRow = btn._gridSecRow
            end
            local rowNum = #self._gridRows
            btn._gridGlobalRow = rowNum
            self._gridRows[rowNum][#self._gridRows[rowNum] + 1] = baseIdx + i
        end
        self.sections[#self.sections + 1] = sec
        y = y + h + SECTION_GAP
    end

    local totalContentH = math.max(60, y)
    self.content:SetHeight(totalContentH)
    self._totalContentH = totalContentH

    local winW = math.max(380, gridW + PAD + 32)
    local visibleH = math.min(MAX_CONTENT_H, totalContentH + 8)
    self._viewportH = visibleH
    local winH = topOffset + visibleH + FOOTER_H + 10
    self.frame:SetSize(winW, winH)

    local summary = Scanner:GetFreeSummary(self:GetBagIDs())
    self.freeText:SetText(summary.text)
    self:UpdateMoney()

    -- Keep controller selection attached across rebuilds (advancing cleanly if an item was used/sold).
    if prevIdx ~= nil then
        local matchedIdx = nil
        if prevBag ~= nil and prevSlot ~= nil then
            for i, btn in ipairs(self.activeButtons) do
                if btn._entry and btn._entry.bag == prevBag and btn._entry.slot == prevSlot
                    and ((btn._entry.empty == true) == prevEmpty) then
                    matchedIdx = i
                    break
                end
            end
        end
        if not matchedIdx and not prevEmpty and prevItemId ~= nil then
            for i, btn in ipairs(self.activeButtons) do
                if btn._entry and not btn._entry.empty and btn._entry.itemId == prevItemId
                    and (prevSection == nil or btn._sectionName == prevSection) then
                    matchedIdx = i
                    break
                end
            end
        end
        if matchedIdx then
            self:SelectIndex(matchedIdx, true)
        elseif #self.activeButtons > 0 then
            self:SelectIndex(math.min(prevIdx, #self.activeButtons), true)
        else
            self:ClearSelection()
        end
    else
        self.selectedIndex = nil
        self:ApplyHighlights()
        self:UpdateHintText()
    end
end

local function isBetterUnlockedStack(live, best, curBag, curSlot, btnBag)
    if not best then return true end
    local lCount = live.count or 1
    local bCount = best.count or 1
    if lCount ~= bCount then return lCount > bCount end
    local lCur = (live.bag == curBag and live.slot == curSlot)
    local bCur = (best.bag == curBag and best.slot == curSlot)
    if lCur ~= bCur then return lCur end
    local lSameBag = (live.bag == btnBag)
    local bSameBag = (best.bag == btnBag)
    if lSameBag ~= bSameBag then return lSameBag end
    if live.bag ~= best.bag then return live.bag < best.bag end
    return live.slot < best.slot
end

function Window:UpdateLocks()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local needsRebuild = false
    for _, btn in ipairs(self.activeButtons) do
        local entry = btn._entry
        if entry and not entry.empty then
            if entry.stacks and #entry.stacks > 1 then
                local bestUnlocked = nil
                local curBag, curSlot = entry.bag, entry.slot
                local btnBag = btn._bagID
                for _, s in ipairs(entry.stacks) do
                    local rec = Scanner.bags[s.bag]
                    local live = rec and rec.slots[s.slot]
                    if live and live.itemId == entry.itemId then
                        s.count = live.count
                        s.isLocked = live.isLocked == true
                        if not s.isLocked and isBetterUnlockedStack(live, bestUnlocked, curBag, curSlot, btnBag) then
                            bestUnlocked = live
                        end
                    end
                end

                if bestUnlocked then
                    if bestUnlocked.bag ~= btnBag then
                        applyActiveStack(entry, bestUnlocked)
                        if inCombat then
                            self._dirty = true
                            IB:UpdateLock(btn, false)
                        else
                            needsRebuild = true
                        end
                    else
                        local slotChanged = (entry.slot ~= bestUnlocked.slot)
                        applyActiveStack(entry, bestUnlocked)
                        if not inCombat and btn:GetID() ~= bestUnlocked.slot then
                            btn:SetID(bestUnlocked.slot)
                        elseif inCombat and btn:GetID() ~= bestUnlocked.slot then
                            self._dirty = true
                        end
                        IB:UpdateLock(btn, false)
                        if slotChanged then
                            IB:UpdateCooldown(btn)
                            if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(btn) and GameTooltip.SetBagItem then
                                pcall(GameTooltip.SetBagItem, GameTooltip, entry.bag, entry.slot)
                            end
                        end
                    end
                else
                    entry.isLocked = true
                    IB:UpdateLock(btn, true)
                end
            else
                local rec = Scanner.bags[entry.bag]
                local slot = rec and rec.slots[entry.slot]
                local locked = slot and slot.isLocked or false
                entry.isLocked = locked
                IB:UpdateLock(btn, locked)
            end
        end
    end
    if needsRebuild and not inCombat then
        self:Rebuild()
    end
end

function Window:UpdateCooldowns()
    for _, btn in ipairs(self.activeButtons) do
        IB:UpdateCooldown(btn)
    end
end

local hiddenBlizzardParent = CreateFrame("Frame", "MansaberToolsHiddenBlizzardBags", UIParent)
hiddenBlizzardParent:Hide()

local function isPlayerBagID(bagID)
    if type(bagID) ~= "number" then return false end
    for _, id in ipairs(Scanner:GetBagIDs()) do
        if id == bagID then return true end
    end
    return false
end

function Window:HookBlizzardFrames()
    if self._blizzFramesHooked then return end
    self._blizzFramesHooked = true
    for i = 1, 13 do
        local f = _G["ContainerFrame" .. i]
        if f and f.HookScript then
            f:HookScript("OnShow", function(frame)
                if not ns.Enabled("bags") or ns.Bags.conflict then
                    if frame._mtSuppressedAlpha and frame.SetAlpha then
                        frame._mtSuppressedAlpha = nil
                        pcall(frame.SetAlpha, frame, 1)
                    end
                    return
                end
                local bagID = frame.GetID and frame:GetID()
                if isPlayerBagID(bagID) then
                    if InCombatLockdown and InCombatLockdown() then
                        if frame.SetAlpha then
                            frame._mtSuppressedAlpha = true
                            pcall(frame.SetAlpha, frame, 0)
                        end
                    else
                        pcall(frame.Hide, frame)
                    end
                elseif frame._mtSuppressedAlpha and frame.SetAlpha then
                    frame._mtSuppressedAlpha = nil
                    pcall(frame.SetAlpha, frame, 1)
                end
            end)
        end
    end
end

function Window:SuppressBlizzardBags(suppress)
    self:HookBlizzardFrames()
    if InCombatLockdown and InCombatLockdown() then
        self._pendingSuppress = suppress == true
        return
    end
    self._pendingSuppress = nil
    local combined = _G.ContainerFrameCombinedBags
    if combined and combined.SetParent then
        if suppress then
            if not self._combinedOrigParent then
                self._combinedOrigParent = (combined.GetParent and combined:GetParent()) or UIParent
            end
            pcall(combined.SetParent, combined, hiddenBlizzardParent)
            if combined.Hide and combined:IsShown() then
                pcall(combined.Hide, combined)
            end
        elseif self._combinedOrigParent then
            pcall(combined.SetParent, combined, self._combinedOrigParent)
            self._combinedOrigParent = nil
        end
    end
    for i = 1, 13 do
        local f = _G["ContainerFrame" .. i]
        if f then
            if f._mtSuppressedAlpha and f.SetAlpha then
                f._mtSuppressedAlpha = nil
                pcall(f.SetAlpha, f, 1)
            end
            if suppress and f.Hide and f:IsShown() and isPlayerBagID(f.GetID and f:GetID()) then
                pcall(f.Hide, f)
            end
        end
    end
end

function Window:Prewarm()
    if not ns.Enabled("bags") or ns.Bags.conflict then return end
    if InCombatLockdown and InCombatLockdown() then
        self._needsPrewarm = true
        return
    end
    self._needsPrewarm = false
    self:SuppressBlizzardBags(true)
    self:HookExternalPanels()
    self:HookTooltipForBankTransfer()
    self:EnsureFrame()
    Scanner:ScanAll(self:GetBagIDs())
    self:Rebuild()
end

function Window:HideBlizzardBags()
    if InCombatLockdown and InCombatLockdown() then return end
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.Hide then
        pcall(ContainerFrameCombinedBags.Hide, ContainerFrameCombinedBags)
    end
    for i = 1, 13 do
        local f = _G["ContainerFrame" .. i]
        if f and f.Hide and f:IsShown() and isPlayerBagID(f.GetID and f:GetID()) then
            pcall(f.Hide, f)
        end
    end
end

function Window:Show(opts)
    if not ns.Enabled("bags") or ns.Bags.conflict then return end
    local autoOpened = opts and opts.autoOpened == true
    local inCombat = InCombatLockdown and InCombatLockdown()
    if not self.frame then
        if inCombat then
            self._pendingAction = "show"
            return
        end
        self:EnsureFrame()
    end
    self:HookExternalPanels()
    self:HookTooltipForBankTransfer()
    self.hasFocus = not autoOpened
    if autoOpened then
        self:ClearSelection()
    end
    if inCombat then
        self._dirty = true
        self.frame:Show()
        self:UpdateLocks()
        self:UpdateCooldowns()
        self:UpdateMoney()
        self:UpdateHintText()
        self:UpdateFocusVisuals()
        return
    end
    self:SuppressBlizzardBags(true)
    self:HideBlizzardBags()
    Scanner:ScanAll(self:GetBagIDs())
    self.frame:Show()
    self:Rebuild()
    self:UpdateFocusVisuals()
    ns:Emit("ROUTE_REFRESH")
end

function Window:Hide()
    if not self.frame then return end
    self:ClearSelection()
    self._externalItemBtn = nil
    self._externalItemKind = nil
    self.hasFocus = true
    self.hoverBag = nil
    self.frame:Hide()
    if not (InCombatLockdown and InCombatLockdown()) then
        self:HideBlizzardBags()
        ns:Emit("ROUTE_REFRESH")
    end
end

function Window:Toggle()
    if self:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

-- === Primary Player Bags Instance & Event Wiring ===

local Container = Window:New({
    kind = "bags",
    frameName = "MansaberToolsBagsFrame",
    posKey = "bags",
    title = "Bags",
    hasBagBar = true,
})
ns.Bags.Container = Container

local rescanQueued = false
local function scheduleRescan()
    if rescanQueued then return end
    rescanQueued = true
    local run = function()
        rescanQueued = false
        if not ns.Enabled("bags") or ns.Bags.conflict then return end
        Scanner:ScanAll(Container:GetBagIDs())
        if Container:IsShown() then Container:Rebuild() end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0, run)
    else
        run()
    end
end

local eventFrame = CreateFrame("Frame")
for _, ev in ipairs({
    "BAG_UPDATE",
    "BAG_UPDATE_DELAYED",
    "ITEM_LOCK_CHANGED",
    "TRADE_PLAYER_ITEM_CHANGED",
    "MAIL_SEND_INFO_UPDATE",
    "BAG_UPDATE_COOLDOWN",
    "PLAYER_MONEY",
    "GET_ITEM_INFO_RECEIVED",
    "ITEM_DATA_LOAD_RESULT",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "MERCHANT_SHOW",
    "MERCHANT_CLOSED",
    "MAIL_SHOW",
    "MAIL_CLOSED",
    "TRADE_SHOW",
    "TRADE_CLOSED",
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "GUILDBANKFRAME_OPENED",
    "GUILDBANKFRAME_CLOSED",
}) do
    pcall(eventFrame.RegisterEvent, eventFrame, ev)
end

local AUTO_OPEN_EVENTS = {
    MERCHANT_SHOW = "MERCHANT",
    MAIL_SHOW = "MAIL",
    TRADE_SHOW = "TRADE",
    AUCTION_HOUSE_SHOW = "AUCTION",
    BANKFRAME_OPENED = "BANK",
    GUILDBANKFRAME_OPENED = "GUILDBANK",
}

local AUTO_CLOSE_EVENTS = {
    MERCHANT_CLOSED = "MERCHANT",
    MAIL_CLOSED = "MAIL",
    TRADE_CLOSED = "TRADE",
    AUCTION_HOUSE_CLOSED = "AUCTION",
    BANKFRAME_CLOSED = "BANK",
    GUILDBANKFRAME_CLOSED = "GUILDBANK",
}

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if not ns.ready or ns.conflict or not ns.Enabled("bags") or ns.Bags.conflict then return end

    if event == "BAG_UPDATE" then
        scheduleRescan()
    elseif event == "BAG_UPDATE_DELAYED" then
        rescanQueued = false
        Scanner:ScanAll(Container:GetBagIDs())
        if Container:IsShown() then Container:Rebuild() end
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        local id = not ns.IsSecret(arg1) and tonumber(arg1) or nil
        if id and Scanner.pendingItems[id] then
            scheduleRescan()
        end
    elseif event == "ITEM_LOCK_CHANGED" or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "MAIL_SEND_INFO_UPDATE" then
        Scanner:ScanAll(Container:GetBagIDs())
        if Container:IsShown() then
            Container:UpdateLocks()
            Container:UpdateHintText()
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        if Container:IsShown() then Container:UpdateCooldowns() end
    elseif event == "PLAYER_MONEY" then
        if Container:IsShown() then Container:UpdateMoney() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        Container:ClearSelection()
        Container._externalItemBtn = nil
        Container._externalItemKind = nil
    elseif event == "PLAYER_REGEN_ENABLED" then
        if Container._pendingSuppress ~= nil then
            Container:SuppressBlizzardBags(Container._pendingSuppress)
        elseif ns.Enabled("bags") and not ns.Bags.conflict then
            Container:SuppressBlizzardBags(true)
        end
        if Container._needsPrewarm then
            Container:Prewarm()
        end
        local pending = Container._pendingAction
        Container._pendingAction = nil
        if pending == "hide" then
            Container:Hide()
        elseif pending == "show" then
            Container:Show()
        elseif Container._dirty and Container:IsShown() then
            Scanner:ScanAll(Container:GetBagIDs())
            Container:Rebuild()
        end
    elseif AUTO_OPEN_EVENTS[event] then
        local kind = AUTO_OPEN_EVENTS[event]
        Container._interactionOpen[kind] = true
        Container:HookExternalPanels()
        if Container:IsShown() then
            Container:SetFocus(false)
        elseif cfg().autoOpen ~= false then
            Container._autoOpened = true
            Container:Show({ autoOpened = true })
        end
    elseif AUTO_CLOSE_EVENTS[event] then
        local kind = AUTO_CLOSE_EVENTS[event]
        Container._interactionOpen[kind] = nil
        Container:ClearExternalItemFocus()
        if Container._autoOpened then
            Container._autoOpened = false
            Container:Hide()
        elseif Container:IsShown() and Container:CountExternalPanels() == 0 then
            Container:SetFocus(true)
        end
    end
end)

-- === Safe Blizzard Bag Replacement Hooks ===

local hooked = false
local pendingHookAction = nil
local pendingHookAutoOpen = false
local hookFlushQueued = false

local function flushHookAction()
    hookFlushQueued = false
    local action = pendingHookAction
    local autoOpen = pendingHookAutoOpen
    pendingHookAction = nil
    pendingHookAutoOpen = false
    if not action or not ns.Enabled("bags") or ns.Bags.conflict then return end
    if action == "toggle" then
        Container:Toggle()
    elseif action == "open" then
        if not Container:IsShown() then
            Container:Show(autoOpen and { autoOpened = true } or nil)
        end
    elseif action == "close" then
        if Container:IsShown() then
            Container:Hide()
        end
    end
end

local function queueHookAction(action, autoOpen)
    if not ns.Enabled("bags") or ns.Bags.conflict then return end
    -- Blizzard's ToggleAllBags() internally calls OpenAllBags()/CloseAllBags() and
    -- OpenBag(0..N)/CloseBag(0..N). Because hooksecurefunc is a post-hook, inner hooks
    -- fire first and the outermost caller fires last; coalescing to the next tick lets
    -- the outermost intent win and avoids N redundant scans/rebuilds + instant re-hide.
    pendingHookAction = action
    pendingHookAutoOpen = autoOpen == true
    if not hookFlushQueued then
        hookFlushQueued = true
        if C_Timer and C_Timer.After then
            C_Timer.After(0, flushHookAction)
        else
            flushHookAction()
        end
    end
end

function Container:HookBlizzardBags()
    if hooked or ns.Bags.conflict then return end
    hooked = true

    local function wrap(globalName, action, checkBagArg)
        local orig = _G[globalName]
        if type(orig) ~= "function" then return end
        if hooksecurefunc then
            hooksecurefunc(globalName, function(arg1)
                if not ns.Enabled("bags") or ns.Bags.conflict then return end
                if checkBagArg and type(arg1) == "number" and not isPlayerBagID(arg1) then
                    return
                end
                local autoOpen = (not checkBagArg) and (action == "open") and (arg1 ~= nil)
                queueHookAction(action, autoOpen)
            end)
        end
    end

    wrap("ToggleAllBags", "toggle", false)
    wrap("OpenAllBags", "open", false)
    wrap("CloseAllBags", "close", false)
    wrap("ToggleBackpack", "toggle", false)
    wrap("OpenBackpack", "open", false)
    wrap("CloseBackpack", "close", false)
    wrap("ToggleBag", "toggle", true)
    wrap("OpenBag", "open", true)
    wrap("CloseBag", "close", true)
end
