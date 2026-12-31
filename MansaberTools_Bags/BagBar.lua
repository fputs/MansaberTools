local ns = MansaberTools
local Scanner = ns.Bags.Scanner

local BagBar = {}
ns.Bags.BagBar = BagBar

local BACKPACK_ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local EMPTY_BAG_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"

local function bagInventorySlot(bag)
    if bag <= 0 then return nil end
    local toInv = C_Container and C_Container.ContainerIDToInventoryID
    if toInv then
        local ok, inv = pcall(toInv, bag)
        if ok and not ns.IsSecret(inv) and type(inv) == "number" then return inv end
    end
    return nil
end

local function bagTexture(bag)
    if bag == 0 then return BACKPACK_ICON end
    local inv = bagInventorySlot(bag)
    if inv and _G.GetInventoryItemTexture then
        local ok, tex = pcall(_G.GetInventoryItemTexture, "player", inv)
        if ok and not ns.IsSecret(tex) and tex then return tex end
    end
    return EMPTY_BAG_ICON
end

function BagBar:Create(parent, onHoverBag)
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bar:SetBackdrop(ns.Backdrop.panel)
    bar:SetBackdropColor(ns.Palette.rail[1], ns.Palette.rail[2], ns.Palette.rail[3], 0.92)
    bar:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.70)
    bar:SetHeight(36)
    bar:Hide()
    bar._buttons = {}
    bar._onHoverBag = onHoverBag
    return bar
end

function BagBar:Refresh(bar, bagIDs)
    if not bar then return end
    for _, btn in ipairs(bar._buttons) do btn:Hide() end

    local shown = {}
    for _, bag in ipairs(bagIDs) do
        if not Scanner:IsKeyring(bag) then
            local rec = Scanner.bags[bag]
            if bag <= Scanner.GetNumBagSlots() or (rec and rec.size > 0) then
                shown[#shown + 1] = bag
            end
        end
    end

    for i, bag in ipairs(shown) do
        local btn = bar._buttons[i]
        if not btn then
            btn = CreateFrame("Button", nil, bar, "BackdropTemplate")
            btn:SetSize(28, 28)
            btn:SetBackdrop(ns.Backdrop.panel)
            btn:SetBackdropColor(0.07, 0.11, 0.20, 0.95)
            btn:SetBackdropBorderColor(0.55, 0.45, 0.22, 0.85)
            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", 2, -2)
            icon:SetPoint("BOTTOMRIGHT", -2, 2)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            btn._icon = icon
            local lbl = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            lbl:SetPoint("BOTTOMRIGHT", -1, 1)
            btn._label = lbl

            btn:SetScript("OnEnter", function(slotBtn)
                if bar._onHoverBag then bar._onHoverBag(slotBtn._bag) end
                if GameTooltip then
                    local rec = Scanner.bags[slotBtn._bag]
                    GameTooltip:SetOwner(slotBtn, "ANCHOR_TOP")
                    GameTooltip:AddLine(Scanner:GetBagName(slotBtn._bag), 1, 1, 1)
                    if rec and rec.size > 0 then
                        GameTooltip:AddLine(string.format("%d / %d slots free", rec.free or 0, rec.size), 0.7, 0.85, 1)
                    else
                        GameTooltip:AddLine("Empty bag slot", 0.6, 0.6, 0.6)
                    end
                    GameTooltip:Show()
                end
            end)
            btn:SetScript("OnLeave", function()
                if bar._onHoverBag then bar._onHoverBag(nil) end
                if GameTooltip then GameTooltip:Hide() end
            end)
            btn:SetScript("OnClick", function(slotBtn)
                if InCombatLockdown and InCombatLockdown() then return end
                local inv = bagInventorySlot(slotBtn._bag)
                if inv and PickupBagFromSlot then
                    pcall(PickupBagFromSlot, inv)
                end
            end)
            bar._buttons[i] = btn
        end

        btn._bag = bag
        btn:ClearAllPoints()
        btn:SetPoint("LEFT", bar, "LEFT", 8 + (i - 1) * 34, 0)
        btn._icon:SetTexture(bagTexture(bag))
        local rec = Scanner.bags[bag]
        btn._label:SetText((rec and rec.size > 0) and tostring(rec.free or 0) or "")
        btn:Show()
    end
end
