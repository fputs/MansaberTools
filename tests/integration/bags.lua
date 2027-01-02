local H = dofile("tests/harness.lua")

local function seedItems()
    H.money = 123456 -- 12g 34s 56c
    H.items = {
        [100] = { name = "Major Healing Potion", quality = 1, class = "Consumable", subclass = "Potion", classID = 0, subclassID = 1, maxStack = 5 },
        [101] = { name = "Conjured Crystal Water", quality = 1, class = "Consumable", subclass = "Food & Drink", classID = 0, subclassID = 5, maxStack = 20 },
        [102] = { name = "Linen Cloth", quality = 1, class = "Trade Goods", subclass = "Cloth", classID = 7, subclassID = 5, maxStack = 20 },
        [103] = { name = "Peacebloom", quality = 1, class = "Trade Goods", subclass = "Herb", classID = 7, subclassID = 9, maxStack = 20 },
        [104] = { name = "Ruined Pelt", quality = 0, class = "Miscellaneous", subclass = "Junk", classID = 15, subclassID = 0, maxStack = 20 },
        [105] = { name = "Head of VanCleef", quality = 1, class = "Quest", subclass = "Quest", classID = 12, subclassID = 0, maxStack = 1 },
        [2901] = { name = "Mining Pick", quality = 1, class = "Weapon", subclass = "One-Handed Axes", equipSlot = "INVTYPE_WEAPON", classID = 2, subclassID = 0, maxStack = 1 },
        [106] = { name = "Valor Breastplate", quality = 3, itemLevel = 60, class = "Armor", subclass = "Plate", equipSlot = "INVTYPE_CHEST", classID = 4, subclassID = 4, maxStack = 1 },
        [107] = { name = "Quel'Serrar", quality = 4, itemLevel = 65, class = "Weapon", subclass = "One-Handed Swords", equipSlot = "INVTYPE_WEAPONMAINHAND", classID = 2, subclassID = 7, maxStack = 1 },
        [108] = { name = "Band of Accuria", quality = 4, itemLevel = 78, class = "Armor", subclass = "Miscellaneous", equipSlot = "INVTYPE_FINGER", classID = 4, subclassID = 0, maxStack = 1 },
        [109] = { name = "Thorium Headed Arrow", quality = 2, class = "Projectile", subclass = "Arrow", equipSlot = "INVTYPE_AMMO", classID = 6, subclassID = 2, maxStack = 200 },
        [110] = { name = "Formula: Enchant Weapon", quality = 2, class = "Recipe", subclass = "Enchanting", classID = 9, subclassID = 8, maxStack = 1 },
        [111] = { name = "Arcane Powder", quality = 1, class = "Reagent", subclass = "Reagent", classID = 5, subclassID = 0, maxStack = 20 },
        [112] = { name = "Shadowforge Key", quality = 1, class = "Key", subclass = "Key", classID = 13, subclassID = 0, maxStack = 1 },
        [113] = { name = "Generic Trade Item", quality = 1, class = "Trade Goods", subclass = "Trade Goods (OBSOLETE)", classID = 7, subclassID = 0, maxStack = 20 },
        [279940] = { name = "Camp Tent Kit", quality = 1, class = "Consumable", subclass = "Other", classID = 0, subclassID = 8, maxStack = 1 },
        [114] = { name = "Fresh Drop Sword", quality = 2, itemLevel = 40, class = "Weapon", subclass = "Swords", equipSlot = "INVTYPE_WEAPON", classID = 2, subclassID = 7, maxStack = 1 },
    }
    H.bags = {
        [0] = {
            size = 16,
            family = 0,
            slots = {
                [1] = { itemID = 100, stackCount = 5 },
                [2] = { itemID = 101, stackCount = 20 },
                [3] = { itemID = 102, stackCount = 20 },
                [4] = { itemID = 102, stackCount = 15 }, -- second stack of Linen Cloth
                [5] = { itemID = 104, stackCount = 3 },  -- Junk
                [6] = { itemID = 105, stackCount = 1 },  -- Quest
                [7] = { itemID = 2901, stackCount = 1 }, -- Mining Pick -> Professions (not Equipment!)
                [8] = { itemID = 106, stackCount = 1 },  -- Armor
                [9] = { itemID = 107, stackCount = 1 },  -- Weapon
                [10] = { itemID = 108, stackCount = 1 }, -- Jewelry
                [11] = { itemID = 109, stackCount = 200 }, -- Ammo
                [12] = { itemID = 110, stackCount = 1 }, -- Recipe
                [13] = { itemID = 111, stackCount = 10 }, -- Reagent
                [14] = { itemID = 113, stackCount = 2 }, -- Generic Trade Good
                [15] = { itemID = 279940, stackCount = 1 }, -- Forever Camp Supply
            },
        },
        [1] = {
            size = 12,
            family = 0x0020, -- Herb bag (specialty)
            name = "Herb Pouch",
            slots = {
                [1] = { itemID = 103, stackCount = 20 },
            },
        },
        [5] = {
            size = 10,
            family = 0,
            name = "Artisan Satchel",
            slots = {
                [1] = { itemID = 102, stackCount = 5 },
            },
        },
        [-1] = {
            size = 4,
            family = 0x0100,
            slots = {
                [1] = { itemID = 112, stackCount = 1 },
            },
        },
    }
end

local function findSection(model, name)
    for _, sec in ipairs(model) do
        if sec.name == name then return sec end
    end
end

-- 1. Standalone boot (Core + Bags only), scanning, specialty/reagent free space, sections & stacking
do
    local n = H.load(nil, function()
        seedItems()
        local combined = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
        combined:Hide()
        local bag1 = CreateFrame("Frame", "ContainerFrame1", UIParent)
        bag1:SetID(0)
        bag1:Hide()
        local bankBag = CreateFrame("Frame", "ContainerFrame6", UIParent)
        bankBag:SetID(6)
        bankBag:Hide()
        local merchant = CreateFrame("Frame", "MerchantFrame", UIParent)
        merchant:Hide()
        local charFrame = CreateFrame("Frame", "CharacterFrame", UIParent)
        charFrame:Hide()
        local bankFrame = CreateFrame("Frame", "BankFrame", UIParent)
        bankFrame:Hide()
        local bankItem = CreateFrame("Button", "BankFrameItem3", bankFrame)
        bankItem:SetID(3)
        bankItem:Show()
        local gbankFrame = CreateFrame("Frame", "GuildBankFrame", UIParent)
        gbankFrame:Hide()
        local gbankCol = CreateFrame("Frame", "GuildBankColumn1", gbankFrame)
        local gbankBtn = CreateFrame("Button", "GuildBankColumn1Button4", gbankCol)
        gbankBtn:SetID(4)
        gbankBtn:Show()
    end, nil, { "MansaberTools_Bags" })
    assert(n.Enabled("bags") and not n.Enabled("ignore"))
    -- Prewarmed at login: frame exists (hidden) and Blizzard combined bags is reparented to hidden parent
    assert(n.Bags.Container.frame and not n.Bags.Container:IsShown())
    assert(_G.ContainerFrameCombinedBags:GetParent() == _G.MansaberToolsHiddenBlizzardBags)
    assert(not _G.MansaberToolsHiddenBlizzardBags:IsShown())

    -- Blizzard bag hook opens our window cleanly even when ToggleAllBags internally
    -- calls OpenAllBags() + OpenBag(0..4) (must rebuild ONCE and stay open, not toggle closed!)
    local rebuildCalls = 0
    local origRebuild = n.Bags.Container.Rebuild
    n.Bags.Container.Rebuild = function(self, ...)
        rebuildCalls = rebuildCalls + 1
        return origRebuild(self, ...)
    end
    ToggleAllBags()
    H.advance(0)
    assert(n.Bags.Container:IsShown())
    assert(rebuildCalls == 1)

    -- Pressing ToggleAllBags again closes cleanly in a single step
    ToggleAllBags()
    H.advance(0)
    assert(not n.Bags.Container:IsShown())

    -- ToggleBackpack (internally calling OpenBackpack -> OpenBag(0)) opens cleanly once
    _G.ToggleBackpack()
    H.advance(0)
    assert(n.Bags.Container:IsShown())
    assert(rebuildCalls == 2)

    -- Opening a bank bag ID (not a player bag) must not disturb or re-trigger player bags
    n.Bags.Container:Hide()
    _G.OpenBag(6)
    H.advance(0)
    assert(not n.Bags.Container:IsShown())

    -- Re-open for subsequent checks
    ToggleAllBags()
    H.advance(0)
    assert(n.Bags.Container:IsShown())
    n.Bags.Container.Rebuild = origRebuild

    -- Free space excludes specialty herb bag, reagent bag, and keyring from general count
    local free = n.Bags.Scanner:GetFreeSummary()
    assert(free.free == 1 and free.total == 16)
    assert(free.specialFree == 20) -- 11 herb + 9 reagent
    assert(free.text == "1 / 16 free (+20 profession)")

    -- Verify section classification and virtual stack combining
    local model = n.Bags.Container._lastModel
    assert(not findSection(model, "Recent")) -- login never starts with Recent items
    assert(findSection(model, "Quest").rawCount == 1)
    assert(findSection(model, "Professions").rawCount == 1) -- Mining Pick is in Professions, not Equipment!
    assert(findSection(model, "Equipment").rawCount == 4) -- Chest, Sword, Ring, Arrow
    assert(findSection(model, "Junk").rawCount == 1)
    assert(findSection(model, "Recipes").rawCount == 1)
    assert(findSection(model, "Reagents").rawCount == 1)
    assert(findSection(model, "Keys").rawCount == 1)
    assert(findSection(model, "Herb Pouch").rawCount == 1)
    assert(findSection(model, "Artisan Satchel").rawCount == 1)
    -- Two Linen Cloth stacks (20 + 15 = 35) combine into 1 visual entry in Trade Goods (+1 Generic Trade Item)
    local tg = findSection(model, "Trade Goods")
    assert(tg and tg.rawCount == 3 and #tg.entries == 2)
    local linen
    for _, e in ipairs(tg.entries) do if e.itemId == 102 then linen = e end end
    assert(linen and linen.totalCount == 35 and linen.stackCount == 2)
    -- Camp Supplies off by default -> Camp Tent Kit lands in Consumable
    assert(not findSection(model, "Camp Supplies"))
    assert(findSection(model, "Consumable").rawCount == 3)

    -- Verify taint-free per-bag parent IDs on all pooled buttons
    for _, btn in ipairs(n.Bags.Container.activeButtons) do
        assert(btn:GetParent():GetID() == btn._entry.bag)
        assert(btn:GetID() == btn._entry.slot)
    end

    -- Verify All Slots mode expands physical stacks and empty slots
    n.Bags.Container.allSlotsBtn:GetScript("OnClick")()
    assert(n.Bags.Container.showAll)
    local expandedTG = findSection(n.Bags.Container._lastModel, "Trade Goods")
    assert(#expandedTG.entries == 3) -- 2 separate Linen Cloth stacks + 1 generic
    assert(findSection(n.Bags.Container._lastModel, "Free Space").rawCount == 24) -- 1 + 11 + 9 + 3
    n.Bags.Container.allSlotsBtn:GetScript("OnClick")()
    assert(not n.Bags.Container.showAll)

    -- Verify subtype splits & Camp Supplies opt-in
    n.db.bags.filters.campsupplies = true
    n.db.bags.filters.equipmentSplit = true
    n.db.bags.filters.consumableSplit = true
    n.db.bags.filters.tradeGoodsSplit = true
    n.Bags.Container:Rebuild()
    model = n.Bags.Container._lastModel
    assert(findSection(model, "Camp Supplies").rawCount == 1)
    assert(findSection(model, "Weapons").rawCount == 1)
    assert(findSection(model, "Armor").rawCount == 1)
    assert(findSection(model, "Jewelry").rawCount == 1)
    assert(findSection(model, "Ammunition").rawCount == 1)
    assert(findSection(model, "Potion").rawCount == 1)
    assert(findSection(model, "Food & Drink").rawCount == 1)
    assert(findSection(model, "Cloth").rawCount == 2)
    -- Generic/obsolete Trade Goods stays in parent "Trade Goods" section!
    assert(findSection(model, "Trade Goods").rawCount == 1)

    -- Verify Recent item acquisition, expiry, and right-click header clear
    H.bags[0].slots[16] = { itemID = 114, stackCount = 1 }
    H.fire("BAG_UPDATE_DELAYED")
    local recent = findSection(n.Bags.Container._lastModel, "Recent")
    assert(recent and recent.rawCount == 1 and recent.entries[1].itemId == 114)
    -- Right-clicking Recent header clears it early
    local recentSec
    for _, s in ipairs(n.Bags.Container.sections) do
        if s.name == "Recent" then recentSec = s; break end
    end
    assert(recentSec)
    recentSec.header:GetScript("OnClick")(recentSec.header, "RightButton")
    assert(not findSection(n.Bags.Container._lastModel, "Recent"))
    assert(findSection(n.Bags.Container._lastModel, "Weapons").rawCount == 2)

    -- Verify search dimming and quality borders
    n.Bags.Container:SetSearch("quel")
    local matched, dimmed = 0, 0
    for _, btn in ipairs(n.Bags.Container.activeButtons) do
        if btn._dim:IsShown() then dimmed = dimmed + 1 else matched = matched + 1 end
        if btn._entry.itemId == 107 then
            assert(not btn._dim:IsShown() and btn._borderShown)
        end
        if btn._entry.itemId == 104 then -- Poor quality (0) < minQuality (1)
            assert(not btn._borderShown)
        end
    end
    assert(matched == 1 and dimmed > 5)
    n.Bags.Container:SetSearch("")

    -- Verify Bag Bar hover highlighting
    n.db.bags.showBagBar = true
    n.Bags.Container:Rebuild()
    assert(n.Bags.Container.bagBar:IsShown())
    local herbBtn = n.Bags.Container.bagBar._buttons[2]
    assert(herbBtn and herbBtn._bag == 1)
    herbBtn:GetScript("OnEnter")(herbBtn)
    for _, btn in ipairs(n.Bags.Container.activeButtons) do
        if btn._entry.bag == 1 then
            assert(btn._bagHighlight:IsShown() and not btn._dim:IsShown())
        else
            assert(btn._dim:IsShown())
        end
    end
    herbBtn:GetScript("OnLeave")(herbBtn)

    -- Verify vanilla-like controller navigation: 2D D-Pad grid, auto-tooltip, auto-scroll,
    -- taint-free override click routing (RightButton Use/Sell & LeftButton Pick Up/Place),
    -- ClearCursor on Back, non-interference with bound/CVar keys, and combat safety.
    local function press(action)
        MansaberTools_Press(action, "down")
        MansaberTools_Press(action, "up")
    end
    local listener = n.Controller.listener
    local function pad(button)
        assert(listener._gamepad)
        if listener:IsShown() then
            listener:GetScript("OnGamePadButtonDown")(listener, button)
            listener:GetScript("OnGamePadButtonUp")(listener, button)
            H.advance(0)
        end
    end

    -- Bind left-grip DETAILS and WHO_SELECTED to verify override routing
    H.keys.MANSABERTOOLS_DETAILS = "SHIFT-F6"
    H.bindings["SHIFT-F6"] = "MANSABERTOOLS_DETAILS"
    H.keys["CLICK MansaberToolsWhoSelectedButton:LeftButton"] = "SHIFT-F7"
    H.bindings["SHIFT-F7"] = "CLICK MansaberToolsWhoSelectedButton:LeftButton"
    -- Also bind D-Pad & PAD1 to toolbar buttons to verify Bags consumes/overrides them while open
    H.bindings.PADDDOWN = "ACTIONBUTTON1"
    H.bindings.PADDUP = "ACTIONBUTTON2"
    H.bindings.PADDRIGHT = "ACTIONBUTTON3"
    H.bindings.PAD1 = "ACTIONBUTTON4"
    n.Controller:RefreshRoutes()

    assert(n.Bags.Container:IsShown())
    assert(listener:IsShown())
    -- Nothing selected yet -> zero override routes installed
    assert(not H.routes["SHIFT-F6"] and not H.routes["SHIFT-F7"] and not H.routes["PAD1"] and not H.routes["PAD3"])

    -- 2D D-Pad navigation (using real WoW PADD* names) consumes press (stops toolbar button)
    -- and restores propagation after release
    listener:GetScript("OnGamePadButtonDown")(listener, "PADDDOWN")
    assert(listener._propagate == false)
    listener:GetScript("OnGamePadButtonUp")(listener, "PADDDOWN")
    H.advance(0)
    assert(listener._propagate == true)
    assert(n.Bags.Container.selectedIndex == 1)
    local selBtn = n.Bags.Container:GetSelectedButton()
    assert(selBtn and selBtn._focused and GameTooltip:IsShown() and GameTooltip:IsOwned(selBtn) and GameTooltip._ownerAnchor == "ANCHOR_LEFT")
    -- Vanilla controller mappings: A (PAD1) / L5+A = Grab (LeftButton), X (PAD3) / L5+X = Use (RightButton)
    local selName = selBtn:GetName()
    assert(H.routes["SHIFT-F6"] == "CLICK " .. selName .. ":LeftButton")
    assert(H.routes["SHIFT-F7"] == "CLICK " .. selName .. ":RightButton")
    assert(H.routes["PAD1"] == "CLICK " .. selName .. ":LeftButton")
    assert(H.routes["PAD3"] == "CLICK " .. selName .. ":RightButton")

    -- Move right then down across sections & rows, verifying 2D preferred column retention
    n.db.bags.filters.equipmentSplit = false
    n.db.bags.filters.consumableSplit = false
    n.db.bags.filters.tradeGoodsSplit = false
    n.db.bags.columns = 6
    n.Bags.Container:Rebuild()
    -- Find a section with >= 3 items (Equipment has 4) to test col preservation across rows
    local equipStart
    for i, b in ipairs(n.Bags.Container.activeButtons) do
        if b._sectionName == "Equipment" then equipStart = i; break end
    end
    assert(equipStart)
    n.Bags.Container:SelectIndex(equipStart + 2) -- col 3 of Equipment row
    local col3Btn = n.Bags.Container:GetSelectedButton()
    assert(col3Btn._gridCol == 3)
    local prevRow = col3Btn._gridGlobalRow
    pad("PADDDOWN")
    local belowBtn = n.Bags.Container:GetSelectedButton()
    assert(belowBtn._gridGlobalRow ~= prevRow)
    assert(n.Bags.Container._preferredCol == 3)
    pad("PADDUP")
    assert(n.Bags.Container:GetSelectedButton() == col3Btn)

    -- Verify Y (PAD4) opens the item Context Menu (Use, Grab, Bind, Split, Link, Next Section, Sort, Destroy)
    local cm = n.Bags.ContextMenu
    pad("PAD4")
    assert(cm:IsShown() and cm.view == "main")
    -- Row 1 is Use/Equip (native RightButton routed to PAD1); pressing A propagates to route and release closes menu
    local menuBtnName = col3Btn:GetName()
    assert(H.routes["PAD1"] == "CLICK " .. menuBtnName .. ":RightButton")
    assert(not H.routes["PAD3"])
    listener:GetScript("OnGamePadButtonDown")(listener, "PAD1")
    assert(listener._propagate == true and cm._closeOnPad1Up == true)
    listener:GetScript("OnGamePadButtonUp")(listener, "PAD1")
    H.advance(0)
    assert(not cm:IsShown())

    -- Re-open Y menu, navigate to "Bind to Action Bar >", pick First Empty (Slot 2 when Slot 1 is occupied)
    H.actionSlots[1] = { kind = "spell", id = 100 }
    pad("PAD4")
    assert(cm:IsShown())
    pad("PADDDOWN") -- Grab
    pad("PADDDOWN") -- Bind to Action Bar >
    assert(not H.routes["PAD1"]) -- Lua action row -> no PAD1 override route
    pad("PAD1") -- open Bind submenu
    assert(cm:IsShown() and cm.view == "bind")
    pad("PAD1") -- First Empty (Slot 2)
    assert(not cm:IsShown() and H.actionSlots[2] ~= nil and H.placedActions[1] == 2)

    -- Test Destroy confirmation flow: defaults to Cancel (B or A on Cancel stays safe; Down+A confirms destroy)
    pad("PAD4")
    assert(cm:IsShown())
    pad("PADDUP") -- wrap to last item: Destroy Item >
    pad("PAD1") -- opens Destroy confirmation
    assert(cm:IsShown() and cm.view == "destroy" and cm.selectedIndex == 1)
    pad("PAD2") -- B returns to main view without destroying
    assert(cm:IsShown() and cm.view == "main" and H.deletedItems == 0)
    pad("PADDUP") -- Destroy Item >
    pad("PAD1") -- opens Destroy confirmation
    pad("PADDDOWN") -- Confirm Destroy
    pad("PAD1") -- destroys item
    assert(not cm:IsShown() and H.deletedItems == 1)

    -- Test Split Stack on a stacked item (Major Healing Potion count=5) and Next Section via Y menu
    local stackIdx
    for i, b in ipairs(n.Bags.Container.activeButtons) do
        if b._entry and (b._entry.count or 1) > 1 then stackIdx = i; break end
    end
    assert(stackIdx)
    n.Bags.Container:SelectIndex(stackIdx)
    pad("PAD4")
    local splitRow
    for i, it in ipairs(cm.items) do
        if it.label:find("Split Stack", 1, true) then splitRow = i; break end
    end
    assert(splitRow)
    cm:SelectIndex(splitRow)
    pad("PAD1")
    assert(not cm:IsShown() and #H.splitItems == 1 and H.splitItems[1].amount >= 1)
    H.cursorHasItem = false

    -- Jump Next Section via Y menu
    n.Bags.Container:SelectIndex(equipStart + 2)
    local curSec = n.Bags.Container:GetSelectedButton()._sectionName
    pad("PAD4")
    local nextSecRow
    for i, it in ipairs(cm.items) do
        if it.label == "Next Section" then nextSecRow = i; break end
    end
    assert(nextSecRow)
    cm:SelectIndex(nextSecRow)
    pad("PAD1")
    assert(not cm:IsShown() and n.Bags.Container:GetSelectedButton()._sectionName ~= curSec)

    -- Verify consuming/selling the focused item keeps controller selection clamped on the next slot
    -- (and frees a bag slot so the Free Space tile appears below)
    local focusEntry = n.Bags.Container:GetSelectedButton()._entry
    if focusEntry and not focusEntry.empty and H.bags[focusEntry.bag] then
        local removedIdx = n.Bags.Container.selectedIndex
        H.bags[focusEntry.bag].slots[focusEntry.slot] = nil
        H.fire("BAG_UPDATE_DELAYED")
        assert(n.Bags.Container.selectedIndex == math.min(removedIdx, #n.Bags.Container.activeButtons))
        assert(GameTooltip:IsShown())
    end
    H.bags[0].slots[16] = nil
    H.fire("BAG_UPDATE_DELAYED")

    -- Verify Free Space empty slot routes A/L5+A (LeftButton Place) but NOT X/L5+X (RightButton Use)
    local freeIdx
    for i, b in ipairs(n.Bags.Container.activeButtons) do
        if b._entry and b._entry.empty then freeIdx = i; break end
    end
    assert(freeIdx)
    n.Bags.Container:SelectIndex(freeIdx)
    local freeName = n.Bags.Container:GetSelectedButton():GetName()
    assert(H.routes["SHIFT-F6"] == "CLICK " .. freeName .. ":LeftButton")
    assert(H.routes["PAD1"] == "CLICK " .. freeName .. ":LeftButton")
    assert(not H.routes["SHIFT-F7"] and not H.routes["PAD3"])

    -- Verify auto-scroll when bag content exceeds viewport height
    n.Bags.Container._viewportH = 120
    n.Bags.Container.scroll:SetVerticalScroll(0)
    n.Bags.Container:SelectIndex(#n.Bags.Container.activeButtons)
    assert(n.Bags.Container.scroll:GetVerticalScroll() > 0)
    n.Bags.Container:SelectIndex(1)
    assert(n.Bags.Container.scroll:GetVerticalScroll() == 0)

    -- Verify holding an item + Back (L5 + B and bare PAD2) calls ClearCursor() without closing bags
    local prevCleared = H.cursorCleared
    H.cursorHasItem = true
    press("BACK")
    assert(not H.cursorHasItem and H.cursorCleared == prevCleared + 1 and n.Bags.Container:IsShown() and n.Bags.Container.selectedIndex == 1)
    H.cursorHasItem = true
    pad("PAD2")
    assert(not H.cursorHasItem and H.cursorCleared == prevCleared + 2 and n.Bags.Container:IsShown() and n.Bags.Container.selectedIndex == 1)

    -- Verify non-interference when another addon holds an active override or GamePadCursor CVar claims a key
    H.routes.PADDRIGHT = "OTHER_ADDON"
    local beforeRight = n.Bags.Container.selectedIndex
    pad("PADDRIGHT")
    assert(n.Bags.Container.selectedIndex == beforeRight)
    H.routes.PADDRIGHT = nil
    H.cvars.GamePadCursorLeftClick = "PAD1"
    n.Controller:RefreshRoutes()
    assert(not H.routes["PAD1"])
    H.cvars.GamePadCursorLeftClick = nil
    n.Controller:RefreshRoutes()
    assert(H.routes["PAD1"] ~= nil)

    -- Verify disabling gamepadNav disables native PAD1/PAD3/DPAD while preserving left-grip routes
    n.db.bags.gamepadNav = false
    n.Controller:RefreshRoutes()
    assert(not H.routes["PAD1"] and not H.routes["PAD3"])
    assert(H.routes["SHIFT-F6"] ~= nil and H.routes["SHIFT-F7"] ~= nil)
    local beforePad = n.Bags.Container.selectedIndex
    pad("PADDDOWN")
    assert(n.Bags.Container.selectedIndex == beforePad)
    press("NEXT_ROW")
    assert(n.Bags.Container.selectedIndex ~= beforePad)
    n.db.bags.gamepadNav = true
    n.Controller:RefreshRoutes()

    -- Verify layered Back clears selection (and clears override routes) before closing bags
    press("BACK")
    assert(n.Bags.Container.selectedIndex == nil and n.Bags.Container:IsShown())
    assert(not H.routes["SHIFT-F6"] and not H.routes["SHIFT-F7"] and not H.routes["PAD1"] and not H.routes["PAD3"])
    press("NEXT_ROW")
    assert(n.Bags.Container.selectedIndex == 1)

    -- Verify Sort out of combat vs blocked in combat, and combat clearing selection
    assert(n.Bags.Container:SortBags() and H.sortedBags == 1)
    H.setCombat(true)
    assert(n.Bags.Container.selectedIndex == nil)
    assert(not n.Bags.Container:SortBags() and H.sortedBags == 1)

    -- Verify mid-combat bag open/close works immediately while Blizzard bags stay suppressed
    -- and bank bags remain untouched
    n.Bags.Container:Hide()
    assert(not n.Bags.Container:IsShown())
    H.setCombat(false)
    H.setCombat(true)
    ToggleAllBags()
    H.advance(0)
    assert(n.Bags.Container:IsShown())
    assert(_G.ContainerFrameCombinedBags:GetParent() == _G.MansaberToolsHiddenBlizzardBags)
    -- Player individual bag frame shown mid-combat gets alpha-suppressed; bank bag stays visible
    _G.ContainerFrame1:Show()
    assert(_G.ContainerFrame1:GetAlpha() == 0)
    _G.ContainerFrame6:Show()
    assert(_G.ContainerFrame6:GetAlpha() == 1 and _G.ContainerFrame6:IsShown())
    -- Closing bags mid-combat works immediately (no stuck-open frame)
    ToggleAllBags()
    H.advance(0)
    assert(not n.Bags.Container:IsShown())
    H.setCombat(false)
    assert(not H.routes["SHIFT-F6"] and not H.routes["PAD1"])
    assert(_G.ContainerFrame1:GetAlpha() == 1 and not _G.ContainerFrame1:IsShown())
    assert(_G.ContainerFrame6:GetAlpha() == 1 and _G.ContainerFrame6:IsShown())

    -- Verify Back closes bag window when nothing is selected
    n.Bags.Container:Show()
    assert(n.Bags.Container:IsShown())
    press("BACK")
    assert(not n.Bags.Container:IsShown())

    -- Restore split filter so reload persistence check below stays consistent
    n.db.bags.filters.equipmentSplit = true

    -- Verify Shared Settings integration, combatLockToggle, controls and cross-module search
    SlashCmdList.MANSABER("settings")
    assert(n.SettingsUI:IsOpen() and n.SettingsUI._suiteSwitches.bags:IsEnabled())
    H.setCombat(true)
    assert(not n.SettingsUI._suiteSwitches.bags:IsEnabled())
    H.setCombat(false)
    assert(n.SettingsUI._suiteSwitches.bags:IsEnabled())

    SlashCmdList.MANSABER("bags settings")
    assert(n.SettingsUI:IsOpen() and n.SettingsUI.currentModule == "bags" and n.SettingsUI.currentCategory == "layout")
    local combineCb = n.SettingsUI._optionControls["bags.combineStacks"]
    assert(combineCb and combineCb:GetChecked())
    combineCb:SetChecked(false)
    combineCb:GetScript("OnClick")(combineCb)
    assert(n.db.bags.combineStacks == false)
    combineCb:SetChecked(true)
    combineCb:GetScript("OnClick")(combineCb)
    assert(n.db.bags.combineStacks == true)

    local qualityBtn = n.SettingsUI._optionControls["bags.minQuality"]
    assert(qualityBtn and qualityBtn:GetText() == "Common")
    qualityBtn:GetScript("OnClick")(qualityBtn)
    assert(n.db.bags.minQuality == 2)

    local colBox = n.SettingsUI._optionControls["bags.columns"]
    colBox:SetText("12")
    colBox:GetScript("OnEnterPressed")(colBox)
    assert(n.db.bags.columns == 12)

    for _, query in ipairs({ "combine", "consumable", "auto-open", "recent duration", "gamepad" }) do
        local hits = n.SettingsUI:SearchSettings(query)
        assert(#hits >= 1 and hits[1].moduleKey == "bags", "missing search hit for " .. query)
    end

    -- Verify auto-open/close at merchant AND LT/RT trigger focus switching between Vendor/Character and Bags
    _G.MerchantFrame:Show()
    H.fire("MERCHANT_SHOW")
    assert(n.Bags.Container:IsShown() and not n.Bags.Container.hasFocus)
    assert(not H.routes["PAD1"] and not H.routes["PAD3"])
    -- While Merchant has focus, D-Pad is NOT consumed by Bags (propagates to Merchant)
    listener:GetScript("OnGamePadButtonDown")(listener, "PADDDOWN")
    assert(listener._propagate == true and n.Bags.Container.selectedIndex == nil)
    listener:GetScript("OnGamePadButtonUp")(listener, "PADDDOWN")
    H.advance(0)
    -- Right Trigger moves focus into Bags even when WoW Forever's InputFunctionBindingButton_*
    -- overrides and GamePadEmulateShift/Ctrl are active, and debounces dual-stage trigger bounce.
    H.cvars.GamePadEmulateShift = "PADLTRIGGER"
    H.cvars.GamePadEmulateCtrl = "PADLSHOULDER"
    H.routes.PADLTRIGGER = "CLICK InputFunctionBindingButton_PADLTRIGGER:LeftButton"
    H.routes.PADRTRIGGER = "CLICK InputFunctionBindingButton_PADRTRIGGER:LeftButton"
    H.routes.PADDRIGHT = "CLICK InputFunctionBindingButton_PADDRIGHT:LeftButton"
    H.routes.PAD1 = "CLICK InputFunctionBindingButton_PAD1:LeftButton"
    H.routes.PAD3 = "CLICK InputFunctionBindingButton_PAD3:LeftButton"
    H.modified = true
    listener:GetScript("OnGamePadButtonDown")(listener, "PADRTRIGGER")
    assert(listener._propagate == false and n.Bags.Container.hasFocus and n.Bags.Container.selectedIndex == 1)
    assert(H.routes["PAD1"]:match("^CLICK MansaberToolsBagItem_%d+:LeftButton$") and H.routePriority["PAD1"] == true)
    assert(H.routes["PAD3"]:match("^CLICK MansaberToolsBagItem_%d+:RightButton$") and H.routePriority["PAD3"] == true)
    -- Duplicate bounce firing within 0.25s must NOT toggle focus back out
    listener:GetScript("OnGamePadButtonDown")(listener, "PADRTRIGGER")
    assert(n.Bags.Container.hasFocus and n.Bags.Container.selectedIndex == 1)
    listener:GetScript("OnGamePadButtonUp")(listener, "PADRTRIGGER")
    H.modified = false
    H.advance(0.05)
    listener:GetScript("OnGamePadButtonDown")(listener, "PADRTRIGGER")
    listener:GetScript("OnGamePadButtonUp")(listener, "PADRTRIGGER")
    assert(n.Bags.Container.hasFocus and n.Bags.Container.selectedIndex == 1)
    H.advance(0.3)
    assert(listener._propagate == true)
    -- Move to slot 2, then Left Trigger hands focus back to Merchant (clears selection & routes)
    pad("PADDRIGHT")
    assert(n.Bags.Container.selectedIndex == 2)
    H.modified = true
    listener:GetScript("OnGamePadButtonDown")(listener, "PADLTRIGGER")
    assert(listener._propagate == false and not n.Bags.Container.hasFocus and n.Bags.Container.selectedIndex == nil)
    assert(not H.routes["PAD1"] and not H.routes["PAD3"])
    listener:GetScript("OnGamePadButtonUp")(listener, "PADLTRIGGER")
    H.modified = false
    H.cvars.GamePadEmulateShift = nil
    H.cvars.GamePadEmulateCtrl = nil
    H.routes.PADLTRIGGER = nil
    H.routes.PADRTRIGGER = nil
    H.routes.PADDRIGHT = nil
    H.advance(0.3)
    -- Right Trigger returns to Bags on remembered slot 2
    pad("PADRTRIGGER")
    assert(n.Bags.Container.hasFocus and n.Bags.Container.selectedIndex == 2)
    -- With 2 external panels (Merchant + Character) open and Bags unfocused, LT propagates while RT enters Bags
    _G.CharacterFrame:Show()
    assert(not n.Bags.Container.hasFocus)
    H.advance(0.3)
    listener:GetScript("OnGamePadButtonDown")(listener, "PADLTRIGGER")
    assert(listener._propagate == true and not n.Bags.Container.hasFocus)
    listener:GetScript("OnGamePadButtonUp")(listener, "PADLTRIGGER")
    H.advance(0.3)
    pad("PADRTRIGGER")
    assert(n.Bags.Container.hasFocus)
    _G.CharacterFrame:Hide()
    _G.MerchantFrame:Hide()
    H.fire("MERCHANT_CLOSED")
    assert(not n.Bags.Container:IsShown())

    -- Manual open alongside CharacterFrame starts focused; opening CharacterFrame yields focus, closing restores it
    n.Bags.Container:Show()
    assert(n.Bags.Container:IsShown() and n.Bags.Container.hasFocus)
    _G.CharacterFrame:Show()
    assert(not n.Bags.Container.hasFocus)
    H.advance(0.3)
    pad("PADLTRIGGER")
    assert(n.Bags.Container.hasFocus)
    H.advance(0.3)
    pad("PADLTRIGGER")
    assert(not n.Bags.Container.hasFocus)
    _G.CharacterFrame:Hide()
    assert(n.Bags.Container.hasFocus)
    n.Bags.Container:Hide()

    -- Verify X (PAD3) moves items to & from Personal Bank (named RightButton route + unnamed fallback)
    _G.BankFrame:Show()
    H.routes.PAD3 = "CLICK InputFunctionBindingButton_PAD3:LeftButton"
    H.fire("BANKFRAME_OPENED")
    assert(n.Bags.Container:IsShown() and not n.Bags.Container.hasFocus)
    GameTooltip:SetOwner(_G.BankFrameItem3, "ANCHOR_RIGHT")
    GameTooltip:Show()
    assert(H.routes["PAD3"] == "CLICK BankFrameItem3:RightButton" and H.routePriority["PAD3"] == true)
    GameTooltip:Hide()
    assert(not H.routes["PAD3"])
    -- Unnamed BankPanel button falls back to PickupContainerItem(bankBag, bankSlot) -> free player slot
    local unnamedBankBtn = CreateFrame("Button", nil, _G.BankFrame)
    unnamedBankBtn.bagID = -1
    unnamedBankBtn:SetID(7)
    unnamedBankBtn.icon = {}
    unnamedBankBtn:Show()
    local prevPicked = #H.pickedItems
    GameTooltip:SetOwner(unnamedBankBtn, "ANCHOR_RIGHT")
    GameTooltip:Show()
    pad("PAD3")
    assert(#H.pickedItems == prevPicked + 2 and H.pickedItems[prevPicked + 1].bag == -1 and H.pickedItems[prevPicked + 1].slot == 7)
    GameTooltip:Hide()
    -- Switch focus into Bags with RT -> X deposits Bags -> Bank via RightButton
    H.advance(0.3)
    pad("PADRTRIGGER")
    assert(n.Bags.Container.hasFocus and H.routes["PAD3"]:match("^CLICK MansaberToolsBagItem_%d+:RightButton$"))
    _G.BankFrame:Hide()
    H.fire("BANKFRAME_CLOSED")
    assert(not n.Bags.Container:IsShown())

    -- Verify X (PAD3) moves items to & from Guild Bank (auto-open, named RightButton route, unnamed AutoStoreGuildBankItem, Deposit label)
    _G.GuildBankFrame:Show()
    H.guildBankTab = 2
    H.routes.PAD3 = "CLICK InputFunctionBindingButton_PAD3:LeftButton"
    H.fire("GUILDBANKFRAME_OPENED")
    assert(n.Bags.Container:IsShown() and not n.Bags.Container.hasFocus)
    GameTooltip:SetOwner(_G.GuildBankColumn1Button4, "ANCHOR_RIGHT")
    GameTooltip:Show()
    assert(H.routes["PAD3"] == "CLICK GuildBankColumn1Button4:RightButton" and H.routePriority["PAD3"] == true)
    GameTooltip:Hide()
    -- Unnamed Guild Bank button falls back to AutoStoreGuildBankItem(tab, slot)
    local unnamedGBBtn = CreateFrame("Button", nil, _G.GuildBankColumn1)
    unnamedGBBtn:SetID(9)
    unnamedGBBtn.icon = {}
    unnamedGBBtn:Show()
    GameTooltip:SetOwner(unnamedGBBtn, "ANCHOR_RIGHT")
    GameTooltip:Show()
    pad("PAD3")
    assert(#H.guildBankWithdrawn == 1 and H.guildBankWithdrawn[1].tab == 2 and H.guildBankWithdrawn[1].slot == 9)
    GameTooltip:Hide()
    -- Switch focus into Bags with RT -> X deposits Bags -> Guild Bank, Y menu shows "Deposit to Guild Bank"
    H.advance(0.3)
    pad("PADRTRIGGER")
    assert(n.Bags.Container.hasFocus and H.routes["PAD3"]:match("^CLICK MansaberToolsBagItem_%d+:RightButton$"))
    pad("PAD4")
    assert(cm:IsShown() and cm.items[1].label == "Deposit to Guild Bank")
    pad("PAD2")
    _G.GuildBankFrame:Hide()
    H.fire("GUILDBANKFRAME_CLOSED")
    assert(not n.Bags.Container:IsShown())

    -- Verify persistence across reload
    local reloaded = H.load(n.db, seedItems, nil, { "MansaberTools_Bags" })
    assert(reloaded.db.bags.columns == 12 and reloaded.db.bags.minQuality == 2 and reloaded.db.bags.filters.equipmentSplit)

    -- Verify runtime disable restores Blizzard combined bags to UIParent
    local combinedReloaded
    local reloaded2 = H.load(n.db, function()
        seedItems()
        combinedReloaded = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
        combinedReloaded:Hide()
    end, nil, { "MansaberTools_Bags" })
    assert(combinedReloaded:GetParent() == _G.MansaberToolsHiddenBlizzardBags)
    SlashCmdList.MANSABER("bags off")
    assert(not reloaded2.Enabled("bags"))
    assert(combinedReloaded:GetParent() == UIParent)
    ToggleAllBags()
    H.advance(0)
    assert(not reloaded2.Bags.Container:IsShown())
    SlashCmdList.MANSABER("bags on")
    assert(reloaded2.Enabled("bags"))
    assert(combinedReloaded:GetParent() == _G.MansaberToolsHiddenBlizzardBags)
    assert(#H.errors == 0, H.errors[1])
end

-- 2. Quest section toggle + custom section ordering (Settings UI, subtype follow, reload persistence)
do
    local n = H.load(nil, function()
        seedItems()
        -- Also add a quest-starter item whose itemType is Miscellaneous (flagged via GetContainerItemQuestInfo)
        H.items[115] = { name = "Unsigned Letter", quality = 1, class = "Miscellaneous", subclass = "Other", classID = 15, subclassID = 0, maxStack = 1, isQuestItem = true, questID = 999 }
        H.bags[0].slots[16] = { itemID = 115, stackCount = 1 }
    end, nil, { "MansaberTools_Bags" })

    local function sectionIndex(model, name)
        for i, sec in ipairs(model) do
            if sec.name == name then return i end
        end
        return nil
    end

    n.Bags.Container:Show()
    local model = n.Bags.Container._lastModel
    -- Quest filter ON: both class="Quest" (105) and GetContainerItemQuestInfo starter (115) land in Quest
    local questSec = findSection(model, "Quest")
    assert(questSec and questSec.rawCount == 2, "Quest section should hold both quest items when enabled")
    assert(not findSection(model, "Miscellaneous"))

    -- Quest filter OFF: Quest section disappears completely and quest items fold into Miscellaneous!
    n.db.bags.filters.quest = false
    n.Bags.Container:Rebuild()
    model = n.Bags.Container._lastModel
    assert(not findSection(model, "Quest"), "Quest section must disappear when quest filter is disabled")
    local miscSec = findSection(model, "Miscellaneous")
    assert(miscSec and miscSec.rawCount == 2, "Quest items should fold into Miscellaneous when quest filter is off")

    -- Re-enable Quest filter -> Quest returns
    n.db.bags.filters.quest = true
    n.Bags.Container:Rebuild()
    assert(findSection(n.Bags.Container._lastModel, "Quest").rawCount == 2)

    -- Default section order: Quest is above Consumable
    model = n.Bags.Container._lastModel
    assert(sectionIndex(model, "Quest") < sectionIndex(model, "Consumable"))

    -- Move Consumable to Top via Click-to-Place in Settings -> Bags -> Section Order
    SlashCmdList.MANSABER("bags settings")
    n.SettingsUI:SelectModule("bags", "order")
    local state = n.Bags._sectionOrderUI
    local panel = state.panel
    assert(panel and panel:IsShown())
    local function rowByName(name)
        for _, row in ipairs(panel.rows) do
            if row:IsShown() and row.label:GetText() == name then
                return row
            end
        end
    end
    local consumableRow = assert(rowByName("Consumable"))
    -- Click once to pick up, right-click to cancel
    consumableRow:GetScript("OnClick")(consumableRow, "LeftButton")
    assert(state.pickedIndex == consumableRow._index)
    consumableRow:GetScript("OnClick")(consumableRow, "RightButton")
    assert(state.pickedIndex == nil)

    -- Click Consumable to pick up, hover row 1 (shows drop line), click row 1 to place at top!
    consumableRow:GetScript("OnClick")(consumableRow, "LeftButton")
    local topRow = panel.rows[1]
    topRow:GetScript("OnEnter")(topRow)
    assert(panel.dropLine:IsShown())
    topRow:GetScript("OnClick")(topRow, "LeftButton")
    assert(state.pickedIndex == nil and not panel.dropLine:IsShown())
    assert(n.db.bags.sectionOrder[1] == "Consumable")
    model = n.Bags.Container._lastModel
    assert(sectionIndex(model, "Consumable") == 1, "Consumable moved to very top of bag window via click-to-place")
    assert(sectionIndex(model, "Consumable") < sectionIndex(model, "Quest"))

    -- Drag-and-drop: drag Consumable (row 1) down to row 3
    panel._top = 600
    local dragRow = assert(rowByName("Consumable"))
    H.cursorX, H.cursorY = 200, 550 -- row 1 area (600 - 42 = 558 top of row 1)
    dragRow:GetScript("OnDragStart")(dragRow)
    assert(state.draggingIndex == 1 and panel.ghost:IsShown() and panel.dropLine:IsShown())
    H.cursorY = 490 -- 558 - 490 = 68px -> floor(68 / 28) + 1 = row 3
    panel:GetScript("OnUpdate")(panel)
    assert(state.dropIndex == 3)
    dragRow:GetScript("OnDragStop")(dragRow)
    assert(state.draggingIndex == nil and not panel.ghost:IsShown() and not panel.dropLine:IsShown())
    assert(n.db.bags.sectionOrder[3] == "Consumable", "Consumable moved to slot 3 via drag-and-drop")

    -- Move back to top to verify subtype splits follow their parent section automatically
    assert(n.Bags.Filters:MoveSectionTo("Consumable", 1, n.db.bags))
    n.db.bags.filters.consumableSplit = true
    n.Bags.Container:Rebuild()
    model = n.Bags.Container._lastModel
    assert(sectionIndex(model, "Potion") < sectionIndex(model, "Quest"), "Consumable split follows Consumable above Quest")
    assert(sectionIndex(model, "Food & Drink") < sectionIndex(model, "Quest"))
    n.db.bags.filters.consumableSplit = false

    -- Move Consumable down 1 spot (so Recent moves above it)
    assert(n.Bags.Filters:MoveSection("Consumable", "down", n.db.bags))
    assert(n.db.bags.sectionOrder[2] == "Consumable")

    -- Persist custom sectionOrder across reload
    local reloaded = H.load(n.db, seedItems, nil, { "MansaberTools_Bags" })
    assert(reloaded.db.bags.sectionOrder[2] == "Consumable")

    -- Reset Default Order restores Quest above Consumable
    reloaded.Bags.Filters:ResetSectionOrder(reloaded.db.bags)
    assert(#reloaded.db.bags.sectionOrder == 0)
    reloaded.Bags.Container:Show()
    assert(sectionIndex(reloaded.Bags.Container._lastModel, "Quest") < sectionIndex(reloaded.Bags.Container._lastModel, "Consumable"))
    assert(#H.errors == 0, H.errors[1])
end

-- 3. Coexistence guard when ForeverForge_Bags is loaded
do
    local n = H.load(nil, function()
        seedItems()
        H.loadedAddons["ForeverForge_Bags"] = true
    end, nil, { "MansaberTools_Bags" })
    assert(n.Bags.conflict == true)
    ToggleAllBags()
    H.advance(0)
    assert(not n.Bags.Container:IsShown())
    assert(#H.errors == 0, H.errors[1])
end

-- 4. Trading / locking multiple stacks inside a single combined icon (same-bag, cross-bag, unlock, controller & combat)
do
    local n = H.load(nil, function()
        H.items = {
            [14047] = { name = "Runecloth", quality = 1, class = "Trade Goods", subclass = "Cloth", classID = 7, subclassID = 5, maxStack = 20 },
            [100] = { name = "Major Healing Potion", quality = 1, class = "Consumable", subclass = "Potion", classID = 0, subclassID = 1, maxStack = 5 },
        }
        H.bags = {
            [0] = {
                size = 16,
                family = 0,
                slots = {
                    [1] = { itemID = 14047, stackCount = 7 },  -- partial stack
                    [2] = { itemID = 14047, stackCount = 20 }, -- full stack #1 (bag 0)
                    [3] = { itemID = 14047, stackCount = 20 }, -- full stack #2 (bag 0)
                    [4] = { itemID = 100, stackCount = 5 },
                },
            },
            [2] = {
                size = 14,
                family = 0,
                name = "Traveler's Backpack",
                slots = {
                    [1] = { itemID = 14047, stackCount = 20 }, -- full stack #3 (bag 2)
                },
            },
        }
        local tradeFrame = CreateFrame("Frame", "TradeFrame", UIParent)
        tradeFrame:Hide()
    end, nil, { "MansaberTools_Bags" })

    local function findRuneclothBtn()
        for i, btn in ipairs(n.Bags.Container.activeButtons) do
            if btn._entry and btn._entry.itemId == 14047 then
                return btn, i
            end
        end
    end

    -- Open Trade -> Bags auto-opens unfocused; switch focus into Bags and select Runecloth
    _G.TradeFrame:Show()
    H.fire("TRADE_SHOW")
    assert(n.Bags.Container:IsShown() and not n.Bags.Container.hasFocus)
    n.Bags.Container:SetFocus(true, false)

    local btn = findRuneclothBtn()
    assert(btn and btn._entry.totalCount == 67 and btn._entry.stackCount == 4)
    -- Largest unlocked stack (20) in bag 0 slot 2 is selected ahead of partial stack (7) in slot 1
    assert(btn:GetParent():GetID() == 0 and btn:GetID() == 2)
    assert(btn._entry.bag == 0 and btn._entry.slot == 2 and btn._entry.count == 20 and not btn._locked)
    assert(btn._count:GetText() == "67")

    -- Bag Bar hover on Bag 2 highlights combined Runecloth even while its active stack is in Bag 0
    n.db.bags.showBagBar = true
    n.Bags.Container:Rebuild()
    btn = findRuneclothBtn()
    local bag2Btn
    for _, b in ipairs(n.Bags.Container.bagBar._buttons) do
        if b:IsShown() and b._bag == 2 then bag2Btn = b; break end
    end
    assert(bag2Btn)
    bag2Btn:GetScript("OnEnter")(bag2Btn)
    assert(btn._bagHighlight:IsShown() and not btn._dim:IsShown())
    bag2Btn:GetScript("OnLeave")(bag2Btn)
    n.db.bags.showBagBar = false
    n.Bags.Container:Rebuild()

    -- Focus Runecloth with controller and verify PAD3 routes to it
    local idx
    btn, idx = findRuneclothBtn()
    n.Bags.Container:SelectIndex(idx)
    local firstBtnName = btn:GetName()
    assert(H.routes["PAD3"] == "CLICK " .. firstBtnName .. ":RightButton")

    -- Right-click #1 into Trade: bag 0 slot 2 locks -> button stays in-place on Bag 0 and advances to slot 3 (20)
    H.bags[0].slots[2].isLocked = true
    H.fire("ITEM_LOCK_CHANGED", 0, 2)
    local after1 = findRuneclothBtn()
    assert(after1 == btn, "same-bag unlocked stack should update in place without swapping frames")
    assert(after1:GetParent():GetID() == 0 and after1:GetID() == 3)
    assert(after1._entry.bag == 0 and after1._entry.slot == 3 and after1._entry.count == 20)
    assert(not after1._locked and not after1._entry.isLocked)
    assert(H.routes["PAD3"] == "CLICK " .. firstBtnName .. ":RightButton")

    -- Right-click #2 into Trade: bag 0 slot 3 locks -> next full unlocked stack is bag 2 slot 1 (cross-bag!)
    H.bags[0].slots[3].isLocked = true
    H.fire("ITEM_LOCK_CHANGED", 0, 3)
    local after2 = findRuneclothBtn()
    assert(after2 and after2:GetParent():GetID() == 2 and after2:GetID() == 1)
    assert(after2._entry.bag == 2 and after2._entry.slot == 1 and after2._entry.count == 20)
    assert(not after2._locked and not after2._entry.isLocked)
    assert(after2._count:GetText() == "67")
    -- Controller selection and PAD3 route stay glued to the new Bag 2 Runecloth button!
    assert(n.Bags.Container:GetSelectedButton() == after2)
    assert(H.routes["PAD3"] == "CLICK " .. after2:GetName() .. ":RightButton")

    -- Right-click #3 into Trade: bag 2 slot 1 locks -> falls back to partial unlocked stack (bag 0 slot 1, count 7)
    H.bags[2].slots[1].isLocked = true
    H.fire("ITEM_LOCK_CHANGED", 2, 1)
    local after3 = findRuneclothBtn()
    assert(after3 and after3:GetParent():GetID() == 0 and after3:GetID() == 1)
    assert(after3._entry.bag == 0 and after3._entry.slot == 1 and after3._entry.count == 7)
    assert(not after3._locked and not after3._entry.isLocked)
    assert(n.Bags.Container:GetSelectedButton() == after3)

    -- Right-click #4 into Trade: bag 0 slot 1 locks -> all 4 stacks locked -> icon greys out (desaturated)
    H.bags[0].slots[1].isLocked = true
    H.fire("ITEM_LOCK_CHANGED", 0, 1)
    local after4 = findRuneclothBtn()
    assert(after4 and after4._locked == true and after4._entry.isLocked == true)

    -- Removing Trade Slot #2 unlocks bag 0 slot 3 via TRADE_PLAYER_ITEM_CHANGED -> button unlocks and targets (0, 3)
    H.bags[0].slots[3].isLocked = false
    H.fire("TRADE_PLAYER_ITEM_CHANGED", 2)
    local afterUnlock = findRuneclothBtn()
    assert(afterUnlock and afterUnlock:GetParent():GetID() == 0 and afterUnlock:GetID() == 3)
    assert(afterUnlock._entry.bag == 0 and afterUnlock._entry.slot == 3 and not afterUnlock._locked)

    -- Cross-bag lock change during combat defers Rebuild via _dirty until combat ends
    H.bags[2].slots[1].isLocked = false
    H.setCombat(true)
    H.bags[0].slots[3].isLocked = true
    H.fire("ITEM_LOCK_CHANGED", 0, 3)
    assert(n.Bags.Container._dirty == true)
    assert(findRuneclothBtn():GetParent():GetID() == 0)
    H.setCombat(false)
    local afterCombat = findRuneclothBtn()
    assert(afterCombat and afterCombat:GetParent():GetID() == 2 and afterCombat:GetID() == 1 and not afterCombat._locked)

    _G.TradeFrame:Hide()
    H.fire("TRADE_CLOSED")
    assert(#H.errors == 0, H.errors[1])
end

print("Bags scanning, priority sections, stacking, search, bag bar and taint-safe pooling passed")
