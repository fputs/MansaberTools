local ns = MansaberTools
local Scanner = ns.Bags.Scanner
local Filters = ns.Bags.Filters

local CM = {
    frame = nil,
    rows = {},
    items = {},
    selectedIndex = 1,
    view = "main",
    targetBtn = nil,
    targetEntry = nil,
    container = nil,
    _closeOnPad1Up = false,
}
ns.Bags.ContextMenu = CM

local ROW_H = 22
local MENU_W = 224
local PAD = 8
local HEADER_H = 26

local function pickupItem(bag, slot)
    local fn = (C_Container and C_Container.PickupContainerItem) or _G.PickupContainerItem
    if fn then pcall(fn, bag, slot) end
end

local function splitItem(bag, slot, amount)
    local fn = (C_Container and C_Container.SplitContainerItem) or _G.SplitContainerItem
    if fn then pcall(fn, bag, slot, amount) end
end

local function getUseLabel(entry)
    if _G.MerchantFrame and _G.MerchantFrame.IsShown and _G.MerchantFrame:IsShown() then
        return "Sell Item"
    elseif _G.GuildBankFrame and _G.GuildBankFrame.IsShown and _G.GuildBankFrame:IsShown() then
        return "Deposit to Guild Bank"
    elseif _G.BankFrame and _G.BankFrame.IsShown and _G.BankFrame:IsShown() then
        return "Deposit to Bank"
    elseif _G.TradeFrame and _G.TradeFrame.IsShown and _G.TradeFrame:IsShown() then
        return "Add to Trade"
    elseif _G.MailFrame and _G.MailFrame.IsShown and _G.MailFrame:IsShown() then
        return "Attach to Mail"
    elseif entry and entry.equipSlot and entry.equipSlot ~= "" then
        return "Equip"
    end
    return "Use"
end

local function actionSlotDesc(slot)
    if not HasAction or not HasAction(slot) then
        return "|cff7a869a(empty)|r"
    end
    if GetActionInfo then
        local ok, kind, id = pcall(GetActionInfo, slot)
        if ok and kind == "item" and id then
            local name = C_Item and C_Item.GetItemInfo and select(1, pcall(C_Item.GetItemInfo, id)) and C_Item.GetItemInfo(id)
            if type(name) == "string" and name ~= "" then return name end
            return "Item"
        elseif ok and kind == "spell" and id then
            if C_Spell and C_Spell.GetSpellName then
                local sok, sname = pcall(C_Spell.GetSpellName, id)
                if sok and type(sname) == "string" and sname ~= "" then return sname end
            elseif GetSpellInfo then
                local sok, sname = pcall(GetSpellInfo, id)
                if sok and type(sname) == "string" and sname ~= "" then return sname end
            end
            return "Spell"
        elseif ok and type(kind) == "string" then
            return kind
        end
    end
    return "Occupied"
end

function CM:IsShown()
    return self.frame and self.frame:IsShown() or false
end

function CM:EnsureFrame()
    if self.frame then return self.frame end

    local f = CreateFrame("Frame", "MansaberToolsBagsContextMenu", UIParent, "BackdropTemplate")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetBackdrop(ns.Backdrop and ns.Backdrop.window or {
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(0.06, 0.08, 0.12, 0.98)
    f:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.95)
    f:Hide()

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", PAD + 2, -PAD)
    title:SetPoint("TOPRIGHT", -(PAD + 2), -PAD)
    title:SetJustifyH("LEFT")
    self.titleText = title

    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetTexture("Interface\\Buttons\\WHITE8x8")
    rule:SetVertexColor(0.28, 0.36, 0.48, 0.8)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", PAD, -(PAD + 18))
    rule:SetPoint("TOPRIGHT", -PAD, -(PAD + 18))

    local footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", PAD + 2, 7)
    footer:SetPoint("BOTTOMRIGHT", -(PAD + 2), 7)
    footer:SetJustifyH("LEFT")
    footer:SetText("|cff4fc3f7A|r Select · |cff4fc3f7B|r Back")
    self.footerText = footer

    self.frame = f
    return f
end

function CM:AcquireRow(i)
    local row = self.rows[i]
    if row then return row end

    row = CreateFrame("Button", nil, self.frame)
    row:SetHeight(ROW_H)
    row:RegisterForClicks("LeftButtonUp")

    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetAllPoints(row)
    hl:SetTexture("Interface\\Buttons\\WHITE8x8")
    hl:SetVertexColor(0.22, 0.48, 0.68, 0.55)
    hl:Hide()
    row._hl = hl

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", 6, 0)
    label:SetPoint("RIGHT", -30, 0)
    label:SetJustifyH("LEFT")
    row._label = label

    local hint = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("RIGHT", -6, 0)
    hint:SetJustifyH("RIGHT")
    row._hint = hint

    row:SetScript("OnEnter", function()
        self:SelectIndex(i)
    end)
    row:SetScript("OnClick", function()
        local item = self.items[i]
        if not item then return end
        if item.run then
            item.run()
        elseif item.clickButton == "LeftButton" and self.targetEntry then
            pickupItem(self.targetEntry.bag, self.targetEntry.slot)
            self:Hide()
        else
            self:Hide()
        end
    end)

    self.rows[i] = row
    return row
end

function CM:GetActiveItem()
    return self.items[self.selectedIndex]
end

function CM:GetActiveRouteClick()
    if not self:IsShown() then return nil, nil end
    local item = self:GetActiveItem()
    if not item or not item.clickButton or not self.targetBtn then return nil, nil end
    local btnName = self.targetBtn.GetName and self.targetBtn:GetName()
    if type(btnName) ~= "string" or btnName == "" then return nil, nil end
    return btnName, item.clickButton
end

function CM:Render(titleText, items, defaultIdx)
    self:EnsureFrame()
    self.items = items or {}
    self.selectedIndex = math.max(1, math.min(defaultIdx or 1, math.max(1, #self.items)))
    self.titleText:SetText(titleText or "Item Actions")

    local y = PAD + HEADER_H
    for i, item in ipairs(self.items) do
        local row = self:AcquireRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", PAD, -y)
        row:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -PAD, -y)
        row._label:SetText(item.label or "")
        row._hint:SetText(item.hint or "")
        row:Show()
        y = y + ROW_H
    end
    for i = #self.items + 1, #self.rows do
        self.rows[i]:Hide()
    end

    local totalH = y + 22
    self.frame:SetSize(MENU_W, totalH)
    self:ApplyRowHighlight()
    self.frame:Show()
    if self.container then self.container:UpdateHintText() end
    ns:Emit("ROUTE_REFRESH")
end

function CM:ApplyRowHighlight()
    for i = 1, #self.items do
        local row = self.rows[i]
        if row and row._hl then
            row._hl:SetShown(i == self.selectedIndex)
        end
    end
end

function CM:SelectIndex(idx)
    local n = #self.items
    if n == 0 then return end
    self.selectedIndex = ((idx - 1) % n) + 1
    self:ApplyRowHighlight()
    ns:Emit("ROUTE_REFRESH")
end

function CM:Move(delta)
    if not self:IsShown() or #self.items == 0 then return false end
    self:SelectIndex(self.selectedIndex + delta)
    return true
end

function CM:BindToSlot(actionSlot)
    local entry = self.targetEntry
    if not entry or entry.empty then
        self:Hide()
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("Cannot bind items to action bar during combat.")
        self:Hide()
        return
    end
    pickupItem(entry.bag, entry.slot)
    if PlaceAction then
        pcall(PlaceAction, actionSlot)
    end
    if ClearCursor then
        pcall(ClearCursor)
    end
    ns.Print(string.format("Bound %s to Action Bar slot %d.", entry.name or "item", actionSlot))
    self:Hide()
end

function CM:ShowBindView()
    local entry = self.targetEntry
    if not entry or entry.empty then return end
    self.view = "bind"
    local items = {}
    local firstEmpty = nil
    for slot = 1, 12 do
        if not (HasAction and HasAction(slot)) then
            firstEmpty = slot
            break
        end
    end
    if firstEmpty then
        items[#items + 1] = {
            label = string.format("|cff72df92First Empty (Slot %d)|r", firstEmpty),
            run = function() self:BindToSlot(firstEmpty) end,
        }
    end
    for slot = 1, 12 do
        local s = slot
        items[#items + 1] = {
            label = string.format("Slot %d: %s", s, actionSlotDesc(s)),
            run = function() self:BindToSlot(s) end,
        }
    end
    items[#items + 1] = {
        label = "< Back",
        run = function() self:ShowMainView() end,
    }
    self:Render("Bind: " .. (entry.name or "Item"), items, 1)
end

function CM:ShowDestroyView()
    local entry = self.targetEntry
    if not entry or entry.empty then return end
    self.view = "destroy"
    local items = {
        {
            label = "Cancel",
            run = function() self:ShowMainView() end,
        },
        {
            label = "|cffff5555Confirm Destroy|r",
            run = function()
                if InCombatLockdown and InCombatLockdown() then
                    ns.Print("Cannot destroy items during combat.")
                    self:Hide()
                    return
                end
                pickupItem(entry.bag, entry.slot)
                if DeleteCursorItem then
                    pcall(DeleteCursorItem)
                end
                self:Hide()
            end,
        },
    }
    self:Render("|cffff6666Destroy " .. (entry.name or "Item") .. "?|r", items, 1)
end

function CM:ShowMainView()
    local btn = self.targetBtn
    local entry = self.targetEntry
    local container = self.container
    if not btn or not entry or not container then
        self:Hide()
        return
    end
    self.view = "main"
    local items = {}

    if entry.empty then
        if CursorHasItem and CursorHasItem() then
            items[#items + 1] = { label = "Place Held Item", clickButton = "LeftButton", hint = "A" }
        end
        items[#items + 1] = {
            label = "Next Section",
            run = function() self:Hide(); container:JumpNextSection() end,
        }
        items[#items + 1] = {
            label = "Sort Bags",
            run = function() self:Hide(); container:SortBags() end,
        }
        items[#items + 1] = {
            label = container.showAll and "Collapse Empty Slots" or "Show All Slots",
            run = function()
                self:Hide()
                container.showAll = not container.showAll
                container:Rebuild()
            end,
        }
        self:Render("Free Space", items, 1)
        return
    end

    local useLabel = getUseLabel(entry)
    items[#items + 1] = { label = useLabel, clickButton = "RightButton", hint = "X" }
    items[#items + 1] = {
        label = (CursorHasItem and CursorHasItem()) and "Swap / Place" or "Grab / Pick Up",
        clickButton = "LeftButton",
        hint = "A",
    }
    items[#items + 1] = {
        label = "Bind to Action Bar >",
        run = function() self:ShowBindView() end,
    }
    if (entry.count or 1) > 1 then
        local half = math.max(1, math.floor(entry.count / 2))
        items[#items + 1] = {
            label = string.format("Split Stack (%d)", half),
            run = function()
                splitItem(entry.bag, entry.slot, half)
                self:Hide()
            end,
        }
    end
    if entry.link then
        items[#items + 1] = {
            label = "Link in Chat",
            run = function()
                if ChatEdit_InsertLink then
                    pcall(ChatEdit_InsertLink, entry.link)
                else
                    ns.Print(entry.link)
                end
                self:Hide()
            end,
        }
    end
    if btn._sectionName == Filters.LABELS.RECENT then
        items[#items + 1] = {
            label = "Clear Recent",
            run = function()
                Scanner:ClearRecent()
                self:Hide()
                container:Rebuild()
            end,
        }
    end
    items[#items + 1] = {
        label = "Next Section",
        run = function() self:Hide(); container:JumpNextSection() end,
    }
    items[#items + 1] = {
        label = "Sort Bags",
        run = function() self:Hide(); container:SortBags() end,
    }
    items[#items + 1] = {
        label = "|cffff7777Destroy Item >|r",
        run = function() self:ShowDestroyView() end,
    }

    self:Render(entry.name or "Item Actions", items, 1)
end

function CM:Open(container, btn)
    if not container or not btn or not btn._entry then return end
    if InCombatLockdown and InCombatLockdown() then return end
    self:EnsureFrame()
    self.container = container
    self.targetBtn = btn
    self.targetEntry = btn._entry
    self._closeOnPad1Up = false
    if GameTooltip then GameTooltip:Hide() end
    self.frame:ClearAllPoints()
    self.frame:SetPoint("TOPRIGHT", btn, "TOPLEFT", -6, 4)
    self:ShowMainView()
end

function CM:Hide()
    local wasShown = self:IsShown()
    self._closeOnPad1Up = false
    self.view = "main"
    self.targetBtn = nil
    self.targetEntry = nil
    if self.frame then self.frame:Hide() end
    if wasShown then
        if self.container then
            self.container:UpdateHintText()
            if self.container:IsShown() and self.container.hasFocus and self.container.selectedIndex then
                self.container:ShowSelectedTooltip()
            end
        end
        ns:Emit("ROUTE_REFRESH")
    end
end

function CM:Back()
    if not self:IsShown() then return false end
    if self.view ~= "main" then
        self:ShowMainView()
    else
        self:Hide()
    end
    return true
end

function CM:Activate()
    if not self:IsShown() then return false end
    local item = self:GetActiveItem()
    if not item then return true end
    if item.clickButton then
        -- Let WoW dispatch PAD1 through the active SetOverrideBindingClick on the Blizzard item button.
        self._closeOnPad1Up = true
        return false
    end
    if item.run then
        item.run()
    end
    return true
end

function CM:HandleGamePad(button)
    if not self:IsShown() then return false end
    if button == "PADDUP" then
        return self:Move(-1)
    elseif button == "PADDDOWN" then
        return self:Move(1)
    elseif button == "PADDLEFT" then
        if self.view ~= "main" then
            self:ShowMainView()
        end
        return true
    elseif button == "PADDRIGHT" then
        return true
    elseif button == "PAD1" then
        return self:Activate()
    elseif button == "PAD2" then
        return self:Back()
    elseif button == "PAD4" then
        self:Hide()
        return true
    elseif button == "PAD3" then
        return true
    end
    return false
end

function CM:HandleGamePadUp(button)
    if button == "PAD1" and self._closeOnPad1Up then
        self._closeOnPad1Up = false
        self:Hide()
    end
end
