local ns = MansaberTools

local Fishing = {
    channeling = false,
    _uiOpen = {},
    _lastClickAt = 0,
}
ns.Fishing = Fishing

local MAINHAND_SLOT = 16
local FISHING_BASE_SPELL_ID = 7620

local KNOWN_ROD_IDS = {
    [6256] = true,  -- Fishing Pole
    [6365] = true,  -- Strong Fishing Pole
    [6366] = true,  -- Darkwood Fishing Pole
    [6367] = true,  -- Big Iron Fishing Pole
    [12225] = true, -- Blump Family Fishing Pole
    [19022] = true, -- Nat Pagle's Extreme Angler FC-5000
    [19970] = true, -- Arcanite Fishing Pole
    [25978] = true, -- Seth's Graphite Fishing Pole
    [44050] = true, -- Mastercraft Kalu'ak Fishing Pole
    [45858] = true, -- Nat's Lucky Fishing Pole
    [45991] = true, -- Bone Fishing Pole
    [45992] = true, -- Jeweled Fishing Pole
}

local FISHING_SPELL_IDS = {
    [7620] = true,
    [7731] = true,
    [7732] = true,
    [18248] = true,
    [33095] = true,
    [51294] = true,
    [88868] = true,
    [110410] = true,
    [131474] = true,
    [131476] = true,
    [131490] = true,
    [158743] = true,
    [271616] = true,
    [271656] = true,
    [271675] = true,
    [271677] = true,
    [377895] = true,
}

local INTERACTION_FRAMES = {
    "MerchantFrame",
    "BankFrame",
    "GuildBankFrame",
    "MailFrame",
    "TradeFrame",
    "AuctionFrame",
    "AuctionHouseFrame",
    "GossipFrame",
    "QuestFrame",
    "LootFrame",
}

local UI_OPEN_EVENTS = {
    MERCHANT_SHOW = "merchant",
    BANKFRAME_OPENED = "bank",
    GUILDBANKFRAME_OPENED = "guildbank",
    MAIL_SHOW = "mail",
    TRADE_SHOW = "trade",
    AUCTION_HOUSE_SHOW = "auction",
    GOSSIP_SHOW = "gossip",
    QUEST_GREETING = "quest",
    QUEST_DETAIL = "quest",
    QUEST_PROGRESS = "quest",
    QUEST_COMPLETE = "quest",
    LOOT_OPENED = "loot",
}

local UI_CLOSE_EVENTS = {
    MERCHANT_CLOSED = "merchant",
    BANKFRAME_CLOSED = "bank",
    GUILDBANKFRAME_CLOSED = "guildbank",
    MAIL_CLOSED = "mail",
    TRADE_CLOSED = "trade",
    AUCTION_HOUSE_CLOSED = "auction",
    GOSSIP_CLOSED = "gossip",
    QUEST_FINISHED = "quest",
    LOOT_CLOSED = "loot",
}

function Fishing:GetBoundKey()
    if ns.Controller and ns.Controller.Key then
        return ns.Controller:Key("FISHING")
    end
    return nil
end

local function readSpellName(spellID)
    if not spellID or ns.IsSecret(spellID) then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and not ns.IsSecret(info) and type(info) == "table" then
            return ns.SafeString(info.name)
        end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok then
            return ns.SafeString(name)
        end
    end
    return nil
end

function Fishing:GetFishingSpellName()
    if not self._spellName then
        self._spellName = readSpellName(FISHING_BASE_SPELL_ID) or "Fishing"
    end
    return self._spellName
end

-- Returns true if definitely Fishing, false if definitely another spell,
-- or nil if the spell identity was secret/unreadable.
function Fishing:IsFishingSpell(spellID, spellName)
    local readable = false
    if spellID ~= nil and not ns.IsSecret(spellID) and type(spellID) == "number" then
        readable = true
        if FISHING_SPELL_IDS[spellID] then
            return true
        end
    end
    local name = ns.SafeString(spellName) or readSpellName(spellID)
    if name and name ~= "" then
        readable = true
        local low = name:lower()
        local expected = self:GetFishingSpellName():lower()
        if low == expected or low == "fishing" then
            return true
        end
    end
    if readable then
        return false
    end
    return nil
end

function Fishing.IsRodItem(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then return false end
    if KNOWN_ROD_IDS[itemID] then return true end

    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if getInstant then
        local ok, _, _, subType, _, _, classID, subclassID = pcall(getInstant, itemID)
        if ok then
            local weaponClass = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
            local poleSubclass = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20
            if not ns.IsSecret(classID) and not ns.IsSecret(subclassID)
                and classID == weaponClass and subclassID == poleSubclass then
                return true
            end
            local safeSub = ns.SafeString(subType)
            if safeSub then
                local low = safeSub:lower()
                if low == "fishing poles" or low == "fishing pole" then
                    return true
                end
            end
        end
    end

    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInfo then
        local ok, name = pcall(getInfo, itemID)
        local safeName = ok and ns.SafeString(name)
        if safeName then
            local low = safeName:lower()
            if low:find("fishing pole", 1, true) or low:find("fishing rod", 1, true) then
                return true
            end
        end
    end

    return false
end

function Fishing:IsRodEquipped()
    local itemID = ns.Read(GetInventoryItemID, "player", MAINHAND_SLOT)
    if type(itemID) ~= "number" then return false end
    return self.IsRodItem(itemID)
end

function Fishing:IsChanneling()
    return self.channeling == true
end

function Fishing:SyncChannelState()
    if not UnitChannelInfo then
        self.channeling = false
        return
    end
    local ok, name, _, _, _, _, _, _, spellID = pcall(UnitChannelInfo, "player")
    if not ok or name == nil then
        self.channeling = false
        return
    end
    local match = self:IsFishingSpell(spellID, name)
    if match ~= nil then
        self.channeling = match
    elseif not self:IsRodEquipped() then
        self.channeling = false
    end
end

function Fishing:IsBlockedByUI()
    if ns.IsTyping and ns.IsTyping() then return true end
    if ns.Controller and ns.Controller.AnyWindowShown and ns.Controller:AnyWindowShown() then
        return true
    end
    if UnitIsDeadOrGhost and ns.Read(UnitIsDeadOrGhost, "player") == true then
        return true
    end
    if next(self._uiOpen) ~= nil then
        return true
    end
    for i = 1, #INTERACTION_FRAMES do
        local f = _G[INTERACTION_FRAMES[i]]
        if f and f.IsShown and f:IsShown() then
            return true
        end
    end
    return false
end

function Fishing:ShouldRoute()
    if not ns.ready or ns.conflict or not ns.Enabled("fishing") then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if not self:IsRodEquipped() then return false end
    if self:IsBlockedByUI() then return false end
    return true
end

function Fishing:SyncButton()
    if (InCombatLockdown and InCombatLockdown()) or not ns.ready or ns.conflict then return end
    if not self.button then
        local btn = CreateFrame("Button", "MansaberToolsFishButton", UIParent, "SecureActionButtonTemplate")
        btn:RegisterForClicks("AnyDown")
        btn:SetAttribute("useOnKeyDown", true)
        btn:SetAttribute("type", "spell")
        btn:SetScript("PreClick", function()
            self._lastClickAt = GetTime and GetTime() or 0
        end)
        self.button = btn
    end
    self.button:SetAttribute("spell", self:GetFishingSpellName())
end

function Fishing:SoftTargetWarning()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not get then return nil end
    local ok, val = pcall(get, "SoftTargetInteract")
    if not ok or ns.IsSecret(val) then return nil end
    if tostring(val) == "0" then
        return "Interact Key (SoftTargetInteract) is Off in WoW Options — enable it so reeling in works."
    end
    return nil
end

function Fishing:Describe()
    local key = self:GetBoundKey()
    if not ns.Enabled("fishing") then
        return "Off" .. (key and (" (" .. key .. ")") or "")
    end
    if not key then
        return "Unbound · Bind 'Fishing button' in Key Bindings > AddOns > Mansaber Tools"
    end
    if not self:IsRodEquipped() then
        return "Standby · Equip a fishing rod (" .. key .. ")"
    end
    if InCombatLockdown and InCombatLockdown() then
        return "Paused (combat) · " .. key
    end
    if self:IsBlockedByUI() then
        return "Yielded (UI open) · " .. key
    end
    if self:IsChanneling() then
        return "Channeling · Press " .. key .. " to Reel In"
    end
    return "Ready · Press " .. key .. " to Cast Fishing"
end

function Fishing:ResetTransient()
    self.channeling = false
    wipe(self._uiOpen)
end

local function refreshIfSafe()
    if not ns.ready or ns.conflict then return end
    if InCombatLockdown and InCombatLockdown() then return end
    ns:Emit("ROUTE_REFRESH")
end

local watcher = CreateFrame("Frame")
for _, ev in ipairs({
    "PLAYER_EQUIPMENT_CHANGED",
    "UNIT_INVENTORY_CHANGED",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD",
    "PLAYER_UNGHOST",
    "PLAYER_ALIVE",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
}) do
    watcher:RegisterEvent(ev)
end
for ev in pairs(UI_OPEN_EVENTS) do watcher:RegisterEvent(ev) end
for ev in pairs(UI_CLOSE_EVENTS) do watcher:RegisterEvent(ev) end

watcher:SetScript("OnEvent", function(_, event, arg1, _, arg3)
    if not ns.ready or ns.conflict then return end

    local openKey = UI_OPEN_EVENTS[event]
    if openKey then
        Fishing._uiOpen[openKey] = true
        refreshIfSafe()
        return
    end
    local closeKey = UI_CLOSE_EVENTS[event]
    if closeKey then
        Fishing._uiOpen[closeKey] = nil
        refreshIfSafe()
        return
    end

    if event == "PLAYER_EQUIPMENT_CHANGED" then
        if not ns.IsSecret(arg1) and type(arg1) == "number" and arg1 ~= MAINHAND_SLOT then
            return
        end
        if not Fishing:IsRodEquipped() then
            Fishing.channeling = false
        end
        refreshIfSafe()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if ns.IsSecret(arg1) or arg1 ~= "player" then return end
        if not Fishing:IsRodEquipped() then
            Fishing.channeling = false
        end
        refreshIfSafe()
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        if ns.IsSecret(arg1) or arg1 ~= "player" then return end
        if not Fishing:IsRodEquipped() then
            Fishing.channeling = false
            return
        end
        local chanName
        if UnitChannelInfo then
            local ok, n = pcall(UnitChannelInfo, "player")
            if ok then chanName = n end
        end
        local match = Fishing:IsFishingSpell(arg3, chanName)
        if match == true then
            Fishing.channeling = true
            refreshIfSafe()
        elseif match == nil then
            local now = GetTime and GetTime() or 0
            if Fishing._lastClickAt > 0 and (now - Fishing._lastClickAt) <= 1.0 then
                Fishing.channeling = true
                refreshIfSafe()
            end
        else
            if Fishing.channeling then
                Fishing.channeling = false
                refreshIfSafe()
            end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if ns.IsSecret(arg1) or arg1 ~= "player" then return end
        if Fishing.channeling then
            Fishing.channeling = false
            refreshIfSafe()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        Fishing.channeling = false
    elseif event == "PLAYER_REGEN_ENABLED" then
        Fishing:SyncButton()
        Fishing:SyncChannelState()
        refreshIfSafe()
    elseif event == "PLAYER_ENTERING_WORLD" then
        wipe(Fishing._uiOpen)
        Fishing:SyncButton()
        Fishing:SyncChannelState()
        refreshIfSafe()
    elseif event == "PLAYER_DEAD" then
        Fishing.channeling = false
        refreshIfSafe()
    elseif event == "PLAYER_UNGHOST" or event == "PLAYER_ALIVE" then
        Fishing:SyncChannelState()
        refreshIfSafe()
    end
end)
