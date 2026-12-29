local ns = MansaberTools

ns.Bags = ns.Bags or {}
local Scanner = {
    bags = {},            -- bagID -> { size, free, family, slots = { [slot] = slotData } }
    knownCounts = {},     -- itemId -> last observed total count across player bags
    recent = {},          -- itemId -> timestamp acquired this session
    pendingItems = {},    -- itemId -> true while awaiting GET_ITEM_INFO_RECEIVED
    sessionStarted = false,
}
ns.Bags.Scanner = Scanner

local FAMILY_WORDS = {
    [0x0001] = "arrows",
    [0x0002] = "bullets",
    [0x0004] = "shards",
    [0x0008] = "leather",
    [0x0010] = "inscription",
    [0x0020] = "herbs",
    [0x0040] = "enchanting",
    [0x0080] = "engineering",
    [0x0100] = "keys",
    [0x0200] = "gems",
    [0x0400] = "mining",
    [0x8000] = "fishing",
    [0x10000] = "cooking",
}

local NON_EQUIP_SLOTS = {
    [""] = true,
    INVTYPE_BAG = true,
    INVTYPE_NON_EQUIP = true,
    INVTYPE_NON_EQUIP_IGNORE = true,
}

local function safeNum(val)
    if ns.IsSecret(val) or type(val) ~= "number" then return nil end
    return val
end

local function safeBool(val)
    if ns.IsSecret(val) then return false end
    return val == true
end

function Scanner.GetReagentBagID()
    return Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag or nil
end

function Scanner.GetKeyringID()
    return (Enum and Enum.BagIndex and Enum.BagIndex.Keyring) or KEYRING_CONTAINER or nil
end

function Scanner.GetNumBagSlots()
    return safeNum(NUM_BAG_SLOTS) or 4
end

function Scanner:GetBagIDs()
    local list = {}
    local num = self.GetNumBagSlots()
    for bag = 0, num do
        list[#list + 1] = bag
    end
    local reagent = self.GetReagentBagID()
    if reagent and reagent > num then
        list[#list + 1] = reagent
    end
    local keyring = self.GetKeyringID()
    if keyring then
        list[#list + 1] = keyring
    end
    return list
end

function Scanner:GetContainerNumSlots(bag)
    local fn = (C_Container and C_Container.GetContainerNumSlots) or _G.GetContainerNumSlots
    if not fn then return 0 end
    local ok, n = pcall(fn, bag)
    return (ok and safeNum(n)) or 0
end

function Scanner:GetContainerNumFreeSlots(bag)
    local fn = (C_Container and C_Container.GetContainerNumFreeSlots) or _G.GetContainerNumFreeSlots
    if not fn then return 0, 0 end
    local ok, free, family = pcall(fn, bag)
    if not ok then return 0, 0 end
    return safeNum(free) or 0, safeNum(family) or 0
end

function Scanner:GetBagName(bag)
    if bag == 0 then return "Backpack" end
    local fn = (C_Container and C_Container.GetBagName) or _G.GetBagName
    if fn then
        local ok, name = pcall(fn, bag)
        name = ok and ns.SafeString(name) or nil
        if name and name ~= "" then return name end
    end
    if self:IsKeyring(bag) then return "Keys" end
    if self:IsReagentBag(bag) then return "Profession Bag" end
    return "Bag " .. tostring(bag)
end

function Scanner:IsKeyring(bag)
    local kr = self.GetKeyringID()
    return kr ~= nil and bag == kr
end

function Scanner:IsReagentBag(bag)
    local rb = self.GetReagentBagID()
    return rb ~= nil and bag == rb
end

function Scanner:IsSpecialBag(bag)
    return self:IsKeyring(bag) or self:IsReagentBag(bag)
end

function Scanner:BagFamily(bag)
    local _, family = self:GetContainerNumFreeSlots(bag)
    return family
end

function Scanner:IsSpecialtyBag(bag)
    if type(bag) ~= "number" or bag < 1 or bag > self.GetNumBagSlots() then
        return false
    end
    return self:BagFamily(bag) ~= 0
end

function Scanner:CountsAsFree(bag)
    return not self:IsSpecialBag(bag) and not self:IsSpecialtyBag(bag)
end

function Scanner.IsEquippable(slotData)
    if not slotData or not slotData.itemId then return false end
    local eq = slotData.equipSlot
    if eq and not NON_EQUIP_SLOTS[eq] then
        return true
    end
    return false
end

local function readItemMetadata(itemId, link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local query = link or itemId
    if not query then return nil end

    local name, itemLink, quality, itemLevel, minLevel, itemType, itemSubType, maxStack, equipLoc, texture, sellPrice, classID, subclassID
    if getInfo then
        local ok, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12, r13 = pcall(getInfo, query)
        if ok then
            name, itemLink, quality, itemLevel, minLevel = ns.SafeString(r1), ns.SafeString(r2), safeNum(r3), safeNum(r4), safeNum(r5)
            itemType, itemSubType, maxStack, equipLoc = ns.SafeString(r6), ns.SafeString(r7), safeNum(r8), ns.SafeString(r9)
            texture, sellPrice, classID, subclassID = r10, safeNum(r11), safeNum(r12), safeNum(r13)
            if ns.IsSecret(texture) then texture = nil end
        end
    end

    local incomplete = (name == nil or itemType == nil)
    if incomplete and getInstant then
        local ok, _, iClass, iSub, iEquip, iIcon, iClassID, iSubID = pcall(getInstant, query)
        if ok then
            itemType = itemType or ns.SafeString(iClass)
            itemSubType = itemSubType or ns.SafeString(iSub)
            equipLoc = equipLoc or ns.SafeString(iEquip)
            if not texture and not ns.IsSecret(iIcon) then texture = iIcon end
            classID = classID or safeNum(iClassID)
            subclassID = subclassID or safeNum(iSubID)
        end
    end

    return {
        name = name,
        link = itemLink or link,
        quality = quality,
        itemLevel = itemLevel or 0,
        minLevel = minLevel or 0,
        class = itemType,
        subclass = itemSubType,
        maxStack = maxStack or 1,
        equipSlot = equipLoc,
        icon = texture,
        sellPrice = sellPrice or 0,
        classID = classID,
        subclassID = subclassID,
        incomplete = incomplete,
    }
end

local function readSlot(bag, slot)
    local getInfo = C_Container and C_Container.GetContainerItemInfo
    if not getInfo then return nil end
    local ok, info = pcall(getInfo, bag, slot)
    if not ok or ns.IsSecret(info) or type(info) ~= "table" then
        return nil
    end
    local itemId = safeNum(info.itemID)
    local link = ns.SafeString(info.hyperlink)
    if not itemId and not link then
        return nil
    end

    local meta = readItemMetadata(itemId, link) or {}
    local icon = (not ns.IsSecret(info.iconFileID) and info.iconFileID) or meta.icon
    local quality = safeNum(info.quality)
    if quality == nil then quality = meta.quality or 1 end

    if meta.incomplete and itemId then
        Scanner.pendingItems[itemId] = true
    elseif itemId then
        Scanner.pendingItems[itemId] = nil
    end

    local isQuestItem = false
    local getQuestInfo = (C_Container and C_Container.GetContainerItemQuestInfo) or _G.GetContainerItemQuestInfo
    if getQuestInfo then
        local qOk, qInfo = pcall(getQuestInfo, bag, slot)
        if qOk and not ns.IsSecret(qInfo) then
            if type(qInfo) == "table" then
                isQuestItem = safeBool(qInfo.isQuestItem) or (safeNum(qInfo.questID) ~= nil)
            elseif type(qInfo) == "boolean" then
                isQuestItem = qInfo
            end
        end
    end

    local fallbackName = link and ns.StripFormatting(link):match("%[(.-)%]") or ("Item #" .. tostring(itemId or "?"))
    return {
        bag = bag,
        slot = slot,
        itemId = itemId,
        link = link or meta.link,
        name = meta.name or fallbackName,
        icon = icon,
        count = safeNum(info.stackCount) or 1,
        maxStack = meta.maxStack or 1,
        quality = quality,
        itemLevel = meta.itemLevel or 0,
        class = meta.class,
        subclass = meta.subclass,
        classID = meta.classID,
        subclassID = meta.subclassID,
        equipSlot = meta.equipSlot,
        sellPrice = meta.sellPrice or 0,
        isLocked = safeBool(info.isLocked),
        hasNoValue = safeBool(info.hasNoValue),
        isQuestItem = isQuestItem,
        incomplete = meta.incomplete == true,
    }
end

function Scanner:ScanBag(bag)
    local size = self:GetContainerNumSlots(bag)
    local free, family = self:GetContainerNumFreeSlots(bag)
    local slots = {}
    local used = 0
    for slot = 1, size do
        local data = readSlot(bag, slot)
        if data then
            slots[slot] = data
            used = used + 1
        end
    end
    if size > 0 and free == 0 and used < size then
        -- Fallback when stubbed GetContainerNumFreeSlots wasn't set
        free = size - used
    end
    self.bags[bag] = {
        bag = bag,
        size = size,
        free = free,
        used = used,
        family = family,
        slots = slots,
    }
    return self.bags[bag]
end

local function updateRecentCounts(bagIDs)
    local counts = {}
    for _, bag in ipairs(bagIDs) do
        local rec = Scanner.bags[bag]
        if rec then
            for _, item in pairs(rec.slots) do
                if item.itemId then
                    counts[item.itemId] = (counts[item.itemId] or 0) + (item.count or 1)
                end
            end
        end
    end

    if Scanner.sessionStarted then
        local now = time()
        for itemId, count in pairs(counts) do
            if count > (Scanner.knownCounts[itemId] or 0) then
                Scanner.recent[itemId] = now
            end
        end
        for itemId in pairs(Scanner.recent) do
            if not counts[itemId] then
                Scanner.recent[itemId] = nil
            end
        end
    end
    Scanner.knownCounts = counts
end

function Scanner:ScanAll(bagIDs)
    bagIDs = bagIDs or self:GetBagIDs()
    local active = {}
    for _, bag in ipairs(bagIDs) do
        active[bag] = true
        self:ScanBag(bag)
    end
    for bag in pairs(self.bags) do
        if not active[bag] then
            self.bags[bag] = nil
        end
    end
    updateRecentCounts(bagIDs)
    return self.bags
end

function Scanner:BeginSession(bagIDs)
    wipe(self.recent)
    wipe(self.knownCounts)
    wipe(self.pendingItems)
    self.sessionStarted = false
    self:ScanAll(bagIDs)
    self.sessionStarted = true
end

function Scanner:IsRecent(itemId, maxAgeSeconds)
    local at = itemId and self.recent[itemId]
    if not at then return false end
    local maxAge = maxAgeSeconds or 1800
    if (time() - at) > maxAge then
        self.recent[itemId] = nil
        return false
    end
    return true
end

function Scanner:ClearRecent()
    wipe(self.recent)
end

function Scanner:GetAllSlots(bagIDs)
    bagIDs = bagIDs or self:GetBagIDs()
    local items, empties = {}, {}
    for _, bag in ipairs(bagIDs) do
        local rec = self.bags[bag]
        if rec and rec.size > 0 then
            for slot = 1, rec.size do
                local item = rec.slots[slot]
                if item then
                    items[#items + 1] = item
                else
                    empties[#empties + 1] = { bag = bag, slot = slot, empty = true }
                end
            end
        end
    end
    return items, empties
end

function Scanner:GetFreeSummary(bagIDs)
    bagIDs = bagIDs or self:GetBagIDs()
    local free, total = 0, 0
    local specialFree, kinds, words = 0, 0, {}
    for _, bag in ipairs(bagIDs) do
        local rec = self.bags[bag]
        if rec and rec.size > 0 then
            if self:CountsAsFree(bag) then
                free = free + (rec.free or 0)
                total = total + rec.size
            elseif self:IsReagentBag(bag) or self:IsSpecialtyBag(bag) then
                local sf = rec.free or 0
                if sf > 0 then
                    specialFree = specialFree + sf
                    local word = self:IsReagentBag(bag) and "profession" or (FAMILY_WORDS[rec.family or 0] or "profession")
                    if not words[word] then
                        words[word] = true
                        kinds = kinds + 1
                    end
                    words.last = word
                end
            end
        end
    end
    local extra = ""
    if specialFree > 0 then
        extra = string.format(" (+%d %s)", specialFree, kinds == 1 and words.last or "profession")
    end
    return {
        free = free,
        total = total,
        specialFree = specialFree,
        text = string.format("%d / %d free%s", free, total, extra),
    }
end

function Scanner.FormatMoney(copper)
    copper = safeNum(copper) or 0
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    if gold > 0 then
        return string.format("|cffffd700%dg|r |cffc7c7cf%ds|r |cffeda55f%dc|r", gold, silver, cop)
    elseif silver > 0 then
        return string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", silver, cop)
    end
    return string.format("|cffeda55f%dc|r", cop)
end
