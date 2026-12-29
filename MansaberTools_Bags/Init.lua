local addonName = ...
local ns = MansaberTools
local DB = ns.Database
local Scanner = ns.Bags.Scanner
local Filters = ns.Bags.Filters
local Container = ns.Bags.Container

local bagsDefaults = {
    bags = {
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
        sectionOrder = {},
        filters = {
            keyring = true,
            reagentbag = true,
            specialtybag = true,
            junk = true,
            quest = true,
            professions = true,
            campsupplies = false,
            equipment = true,
            equipmentSplit = false,
            consumableSplit = false,
            tradeGoodsSplit = false,
        },
    },
    ui = {
        bags = {
            point = "BOTTOMRIGHT",
            relativePoint = "BOTTOMRIGHT",
            x = -40,
            y = 90,
        },
    },
}

local function validateBags(db)
    DB.ApplyDefaults(db, bagsDefaults)
    local b = db.bags
    assert(type(b.columns) == "number" and b.columns >= 6 and b.columns <= 20)
    assert(type(b.slotSize) == "number" and b.slotSize >= 28 and b.slotSize <= 56)
    assert(type(b.minQuality) == "number" and b.minQuality >= 0 and b.minQuality <= 5)
    assert(type(b.recentMinutes) == "number" and b.recentMinutes >= 1 and b.recentMinutes <= 240)
    assert(type(b.sectionOrder) == "table")
    for i = 1, #b.sectionOrder do
        assert(type(b.sectionOrder[i]) == "string" and b.sectionOrder[i] ~= "")
    end
    assert(type(b.filters) == "table")
    DB.ValidatePosition(db.ui.bags)
end

local QUALITY_LABELS = {
    [0] = "Poor",
    [1] = "Common",
    [2] = "Uncommon",
    [3] = "Rare",
    [4] = "Epic",
}
local QUALITY_BY_LABEL = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4 }

local function refreshIfOpen()
    if Container:IsShown() then Container:Rebuild() end
    ns:Emit("SETTINGS_CHANGED")
end

local function bagToggle(field, name, desc, keywords)
    return {
        type = "toggle",
        key = "bags." .. field,
        name = name,
        desc = desc,
        keywords = keywords,
        get = function() return ns.db and ns.db.bags and ns.db.bags[field] == true end,
        set = function(val)
            if not ns.db or not ns.db.bags then return end
            ns.db.bags[field] = val
            refreshIfOpen()
        end,
    }
end

local function filterToggle(id, name, desc, keywords)
    return {
        type = "toggle",
        key = "bags.filter." .. id,
        name = name,
        desc = desc,
        keywords = keywords,
        get = function() return ns.db and ns.db.bags and ns.db.bags.filters[id] == true end,
        set = function(val)
            if not ns.db or not ns.db.bags then return end
            ns.db.bags.filters[id] = val
            refreshIfOpen()
        end,
    }
end

-- === Pooled Section Order Editor (for Shared Settings) ===

local sectionOrderUI = {}

local function getActiveExtraSections()
    local extras, seen = {}, {}
    local bagIDs = Container:GetBagIDs()
    for _, bag in ipairs(bagIDs) do
        if Scanner:IsReagentBag(bag) or Scanner:IsSpecialtyBag(bag) then
            local name = Scanner:GetBagName(bag)
            if name and name ~= "" and not Filters._builtinSections[name] and not seen[name] then
                seen[name] = true
                extras[#extras + 1] = name
            end
        end
    end
    table.sort(extras)
    return extras
end

local function sectionStatusHint(name, c)
    local L = Filters.LABELS
    local f = (c and c.filters) or {}
    if name == L.RECENT and c and c.recentEnabled == false then return "off" end
    if name == L.QUEST and f.quest == false then return "off" end
    if name == L.JUNK and f.junk == false then return "off" end
    if name == L.PROFESSIONS and f.professions == false then return "off" end
    if name == L.CAMP and f.campsupplies ~= true then return "off" end
    if name == L.KEYS and f.keyring == false then return "off" end
    if name == L.FREE_SPACE and c and c.showFreeSpace == false then return "off" end
    if name == L.EQUIPMENT and (f.equipment == false or f.equipmentSplit == true) then return "split/off" end
    if (name == L.WEAPONS or name == L.AMMO or name == L.ARMOR or name == L.JEWELRY) and not (f.equipment ~= false and f.equipmentSplit == true) then
        return "split off"
    end
    if not Filters._builtinSections[name] then return "bag" end
    return nil
end

local function buildSectionOrderPanel(parent, width)
    local c = ns.db and ns.db.bags
    local extras = getActiveExtraSections()
    local list = Filters:GetSectionOrderList(c, extras)
    local isCustom = c and type(c.sectionOrder) == "table" and #c.sectionOrder > 0

    local items = {}
    for i, secName in ipairs(list) do
        local hint = sectionStatusHint(secName, c)
        items[i] = {
            id = secName,
            label = secName,
            tag = hint,
            dim = hint ~= nil and hint ~= "bag",
        }
    end

    return ns.BuildReorderList(sectionOrderUI, parent, width, {
        items = items,
        isCustom = isCustom,
        infoText = "Drag any section up/down to reorder, or click to pick up and click a destination row to place. Subtype splits follow their parent.",
        onMove = function(secName, targetIndex)
            if Filters:MoveSectionTo(secName, targetIndex, c, extras) then
                refreshIfOpen()
                if ns.SettingsUI then ns.SettingsUI:Refresh() end
            end
        end,
        onReset = function()
            Filters:ResetSectionOrder(c)
            refreshIfOpen()
            if ns.SettingsUI then ns.SettingsUI:Refresh() end
        end,
    })
end
ns.Bags._sectionOrderUI = sectionOrderUI

-- === Declarative Shared Settings Schema ===

local BAGS_SETTINGS = {
    {
        key = "layout",
        name = "Layout & Display",
        desc = "Grid dimensions, virtual stack combining, quality borders and search highlighting.",
        options = {
            {
                type = "text",
                name = "Bag space",
                keywords = "bags free space slots count",
                get = function()
                    local summary = Scanner:GetFreeSummary(Container:GetBagIDs())
                    return "Current space: " .. summary.text
                end,
            },
            {
                type = "button",
                key = "bags.open",
                name = "Bag Window",
                desc = "Open the unified sectioned bag window.",
                label = "Open Bags",
                keywords = "bags satchel inventory open",
                onClick = function() Container:Show() end,
            },
            { type = "header", name = "Grid & Stacking" },
            {
                type = "number",
                key = "bags.columns",
                name = "Columns per row (6-20)",
                desc = "Number of item slots per row inside each section.",
                keywords = "columns width grid slots",
                min = 6, max = 20,
                get = function() return ns.db.bags.columns end,
                set = function(val)
                    ns.db.bags.columns = math.floor(val)
                    refreshIfOpen()
                end,
            },
            {
                type = "number",
                key = "bags.slotSize",
                name = "Slot size in pixels (28-56)",
                desc = "Size of each item icon button.",
                keywords = "slot size icon scale",
                min = 28, max = 56,
                get = function() return ns.db.bags.slotSize end,
                set = function(val)
                    ns.db.bags.slotSize = math.floor(val)
                    refreshIfOpen()
                end,
            },
            bagToggle("combineStacks", "Combine identical stacks",
                "Merge multiple stacks of the same item into one slot showing the combined total.", "combine stack merge"),
            bagToggle("showFreeSpace", "Show collapsed Free Space tile",
                "Display a clickable Free Space tile at the bottom of the grid.", "free space empty slots"),
            bagToggle("showBagBar", "Show equipped Bag Bar",
                "Display the bag icon strip at the top to inspect or swap bags and highlight items by bag.", "bag bar equipped"),
            { type = "header", name = "Quality Borders & Search" },
            bagToggle("qualityBorders", "Color borders by item quality",
                "Draw quality-colored borders around items.", "quality rarity border color"),
            {
                type = "select",
                key = "bags.minQuality",
                name = "Minimum border quality",
                desc = "Lowest rarity that receives a colored border.",
                keywords = "quality minimum rarity poor common uncommon rare epic",
                choices = { "Poor", "Common", "Uncommon", "Rare", "Epic" },
                disabled = function() return not (ns.db and ns.db.bags and ns.db.bags.qualityBorders) end,
                get = function() return QUALITY_LABELS[ns.db.bags.minQuality] or "Common" end,
                set = function(label)
                    ns.db.bags.minQuality = QUALITY_BY_LABEL[label] or 1
                    refreshIfOpen()
                end,
            },
            bagToggle("dimSearch", "Dim non-matching items during search",
                "Darken items that do not match the active bag search query.", "search dim filter"),
        },
    },
    {
        key = "sections",
        name = "Sections & Filters",
        desc = "Choose which item sections and subtype splits organize your bags.",
        options = {
            { type = "header", name = "Recent Pickups" },
            bagToggle("recentEnabled", "Show Recent section for new pickups",
                "Keep newly looted items at the top until they age out or you right-click the header.", "recent new loot"),
            {
                type = "number",
                key = "bags.recentMinutes",
                name = "Recent duration (minutes)",
                desc = "Minutes a newly looted item stays in the Recent section before filing into its normal section.",
                keywords = "recent duration minutes new loot expire",
                min = 1, max = 240,
                disabled = function() return not (ns.db and ns.db.bags and ns.db.bags.recentEnabled) end,
                get = function() return ns.db.bags.recentMinutes end,
                set = function(val)
                    ns.db.bags.recentMinutes = math.floor(val)
                    refreshIfOpen()
                end,
            },
            {
                type = "button",
                key = "bags.clearRecent",
                name = "Clear Recent items now",
                desc = "Move all items currently in Recent back into their normal sections immediately.",
                label = "Clear Recent",
                keywords = "recent clear file now",
                onClick = function()
                    Scanner:ClearRecent()
                    refreshIfOpen()
                end,
            },
            { type = "header", name = "Item Sections" },
            filterToggle("junk", "Junk section (gray items)", "Group poor-quality items together.", "junk gray poor"),
            filterToggle("quest", "Quest section", "Keep quest items in their own section.", "quest"),
            filterToggle("professions", "Professions section (tools)", "Keep mining picks, fishing poles, rods and tools together.", "professions tools"),
            filterToggle("campsupplies", "Camp Supplies section (Forever)", "Group WoW Forever camp kits, blueprints and seeds.", "camp supplies forever"),
            filterToggle("equipment", "Equipment section", "Group wearable and wieldable gear together.", "equipment gear armor weapons"),
            filterToggle("equipmentSplit", "Split Equipment into Weapons / Ammo / Armor / Jewelry",
                "Separate equippable items into Weapons, Ammunition, Armor and Jewelry sections.", "equipment split weapons armor jewelry ammo"),
            filterToggle("consumableSplit", "Split Consumables by subtype (Potions, Food, Bandages...)",
                "Group consumables into separate sections by game subtype (Potions, Elixirs, Food & Drink, Bandages).", "consumable split potion food drink bandage"),
            filterToggle("tradeGoodsSplit", "Split Trade Goods by subtype (Cloth, Herb, Metal...)",
                "Group crafting materials into separate sections by subtype (Cloth, Herb, Metal & Stone, Leather).", "trade goods split crafting cloth herb metal"),
            { type = "header", name = "Container Sections" },
            filterToggle("keyring", "Keys section (Keyring)", "Show keyring contents in a dedicated Keys section.", "keyring keys"),
            filterToggle("reagentbag", "Profession Bag section", "Show profession/reagent bag contents under its bag name.", "reagent profession bag"),
            filterToggle("specialtybag", "Specialty Bags sections", "Show herb, leather, enchanting or ammo bags under their bag names.", "specialty herb quiver soul bag"),
        },
    },
    {
        key = "order",
        name = "Section Order",
        desc = "Reorder how sections appear from top to bottom inside the bag window.",
        options = {
            {
                type = "custom",
                name = "Bag Section Order",
                keywords = "section order sort reorder priority move up down top bottom bags",
                build = buildSectionOrderPanel,
            },
        },
    },
    {
        key = "behavior",
        name = "Behavior",
        desc = "Automatic opening at vendors/mail/trade/bank and window position.",
        options = {
            bagToggle("autoOpen", "Auto-open bags at vendor, mail, trade, bank and auction house",
                "Open automatically when interacting with merchants, mailboxes, trade windows, banks or auctions.", "auto open vendor merchant mail trade bank auction"),
            bagToggle("gamepadNav", "Gamepad D-Pad & face button navigation",
                "Use vanilla-style gamepad controls while Bags is open: D-Pad to browse, A to grab/place, X to use/sell, Y for item context menu (bind, split, destroy), B to ungrab/close, and LT/RT to switch windows.", "gamepad controller dpad steam deck face buttons context menu"),
            {
                type = "button",
                key = "bags.resetPos",
                name = "Reset bag window position",
                desc = "Move the bag window back to its default lower-right position.",
                label = "Reset Position",
                keywords = "reset position window",
                onClick = function()
                    ns.db.ui.bags = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT", x = -40, y = 90 }
                    if Container.frame then
                        Container.frame:ClearAllPoints()
                        Container.frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 90)
                    end
                    ns.Print("Bag window position reset.")
                    ns:Emit("SETTINGS_CHANGED")
                end,
            },
        },
    },
}

-- === Slash Commands ===

ns:RegisterModuleAlias("bags", "bags")
ns:RegisterCommand("bags", function(_, _, option)
    if option == "settings" or option == "config" then
        if ns.SettingsUI then ns.SettingsUI:Show("bags") end
        return
    end
    if ns.Bags.conflict then
        return ns.Print("Disable ForeverForge_Bags and reload to use MansaberTools_Bags.")
    end
    if not ns.Enabled("bags") then
        return ns.Print("Use /mansaber bags on.")
    end
    if option == "" then
        Container:Toggle()
    elseif option == "hide" then
        Container:Hide()
    elseif option == "sort" then
        Container:SortBags()
    elseif option == "scan" then
        Scanner:ScanAll(Container:GetBagIDs())
        if Container:IsShown() then Container:Rebuild() end
        ns.Print("Bags rescanned.")
    elseif option == "clearrecent" then
        Scanner:ClearRecent()
        refreshIfOpen()
        ns.Print("Cleared Recent bag items.")
    elseif option == "reset" then
        ns.db.ui.bags = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT", x = -40, y = 90 }
        if Container.frame then
            Container.frame:ClearAllPoints()
            Container.frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 90)
        end
        ns:Emit("SETTINGS_CHANGED")
        ns.Print("Bag window position reset.")
    else
        ns.Print("Use /mansaber bags [on/off, hide, settings, sort, scan, clearrecent, reset].")
    end
end)
ns:RegisterHelpLine("bags", 40, "Bags: bags [on/off, hide, settings, sort, scan, clearrecent, reset]")

-- === Module Registration & ForeverForge_Bags Coexistence Guard ===

local function checkForeverForgeConflict()
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if isLoaded and ns.Read(isLoaded, "ForeverForge_Bags") == true then
        ns.Bags.conflict = true
        ns.Print("ForeverForge_Bags is loaded; MansaberTools_Bags is standing down. Disable ForeverForge_Bags and reload to switch.")
        return true
    end
    return false
end

local function closeAndResetTransient()
    Container.showAll = false
    Container.hoverBag = nil
    Container:ClearSelection()
    Container:SetSearch("")
    Container:Hide()
end

local function disableBags()
    closeAndResetTransient()
    Container:SuppressBlizzardBags(false)
end

if ns.Controller then
    local ContextMenu = ns.Bags.ContextMenu
    ns.Controller:RegisterRouteProvider("bags", 15, function(ctrl)
        if not Container:IsShown() or (InCombatLockdown and InCombatLockdown()) then return end
        local usePad = not ns.db or not ns.db.bags or ns.db.bags.gamepadNav ~= false
        if not Container.hasFocus then
            if usePad then
                local extBtn, extClick = Container:GetExternalTransferRoute()
                if extBtn and extClick then
                    ctrl:RoutePadKey("PAD3", extBtn, extClick)
                end
            end
            return
        end
        if ContextMenu and ContextMenu:IsShown() then
            local menuBtn, menuClick = ContextMenu:GetActiveRouteClick()
            if menuBtn and menuClick then
                ctrl:Route("DETAILS", menuBtn, menuClick)
                if usePad then
                    ctrl:RoutePadKey("PAD1", menuBtn, menuClick)
                end
            end
            return
        end
        local btn = Container:GetSelectedButton()
        local btnName = btn and btn.GetName and btn:GetName()
        if type(btnName) ~= "string" or btnName == "" then return end
        local isEmpty = btn._entry and btn._entry.empty
        -- Vanilla controller bag mappings: A = Grab/Place (LeftButton), X = Use/Equip/Sell (RightButton)
        ctrl:Route("DETAILS", btnName, "LeftButton")
        if not isEmpty then
            ctrl:Route("WHO_SELECTED", btnName, "RightButton")
        end
        if usePad then
            ctrl:RoutePadKey("PAD1", btnName, "LeftButton")
            if not isEmpty then
                ctrl:RoutePadKey("PAD3", btnName, "RightButton")
            end
        end
    end)
    ns.Controller:RegisterGamePadHandler("bags", 25, function(button)
        return Container:HandleGamePad(button)
    end)
    ns.Controller:RegisterGamePadUpHandler("bags", function(button)
        Container:HandleGamePadUp(button)
    end)
    ns.Controller:RegisterPressHandler("bags", 25, function(action)
        if Container:IsShown() then
            return Container:Navigate(action)
        end
    end)
    ns.Controller:RegisterCloseHook("bags", function()
        if Container:IsShown() then
            Container:ClearSelection()
            Container:SetSearch("")
            Container:Hide()
            return Container.frame
        end
    end)
end

ns:RegisterModule("bags", {
    addonName = addonName,
    name = "Bags",
    order = 40,
    combatLockToggle = true,
    defaults = bagsDefaults,
    validate = validateBags,
    onReady = function()
        if checkForeverForgeConflict() then return end
        Scanner:BeginSession(Container:GetBagIDs())
        Container:HookBlizzardBags()
        if ns.Enabled("bags") then
            Container:Prewarm()
        end
    end,
    onEnable = function()
        if not ns.Bags.conflict then
            Container:Prewarm()
        end
    end,
    onDisable = disableBags,
    open = function() Container:Show() end,
    isOpen = function() return Container:IsShown() end,
    close = closeAndResetTransient,
    settings = BAGS_SETTINGS,
})
