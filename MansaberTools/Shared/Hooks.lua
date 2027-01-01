local _, ns = ...

local Hooks = {
    _blockProviders = {},
    _chatFilters = {},
    _inviteHandlers = {},
    _tooltipProviders = {},
    _itemTooltipProviders = {},
    _menuProviders = {},
    _tooltipsHooked = false,
    _menusHooked = false,
}
ns.Hooks = Hooks

local UNIT_MENU_TAGS = {
    "MENU_UNIT_PLAYER",
    "MENU_UNIT_ENEMY_PLAYER",
    "MENU_UNIT_TARGET",
    "MENU_UNIT_FOCUS",
    "MENU_UNIT_PARTY",
    "MENU_UNIT_RAID",
    "MENU_UNIT_RAID_PLAYER",
    "MENU_UNIT_FRIEND",
    "MENU_UNIT_FRIEND_OFFLINE",
    "MENU_UNIT_CHAT_ROSTER",
    "MENU_UNIT_COMMUNITIES_GUILD_MEMBER",
    "MENU_UNIT_COMMUNITIES_WOW_MEMBER",
}

local function sortedEntries(map)
    local out = {}
    for _, entry in pairs(map) do
        out[#out + 1] = entry
    end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    return out
end

-- === Shared Block & Chat Filter Policy Gates ===

function ns:RegisterBlockProvider(id, fn)
    Hooks._blockProviders[id] = fn
end

function ns:IsPlayerBlocked(key)
    if not key or self.conflict or not self.db then return false end
    for _, fn in pairs(Hooks._blockProviders) do
        if fn(key) then return true end
    end
    return false
end

function ns:RegisterChatFilter(id, fn)
    Hooks._chatFilters[id] = fn
end

function ns:IsMessageBlocked(event, msg, sender, channel, lineID)
    if self.conflict or not self.db then return false end
    for _, fn in pairs(Hooks._chatFilters) do
        if fn(event, msg, sender, channel, lineID) then return true end
    end
    return false
end

function ns:IsWhisperBlocked(msg, sender, channel, lineID)
    return self:IsMessageBlocked("CHAT_MSG_WHISPER", msg, sender, channel, lineID)
end

-- === Shared Invite Helper (delegates to registered module handlers first) ===

function ns:RegisterInviteHandler(id, order, fn)
    if type(order) == "function" then fn, order = order, 50 end
    Hooks._inviteHandlers[id] = { id = id, order = order or 50, fn = fn }
end

function ns:InvitePlayer(person)
    if not person or self.conflict or (self.IsTyping and self.IsTyping()) then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    for _, handler in ipairs(sortedEntries(Hooks._inviteHandlers)) do
        local handled, ok = handler.fn(person)
        if handled then return ok == true end
    end
    local name = type(person) == "table" and person.name or person
    local key = self.NormalizeKey(name)
    if not key or self:IsPlayerBlocked(key) then return false end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not invite then
        self.Print("Invite unavailable.")
        return false
    end
    local target = (type(person) == "table" and person.key) and name or name:gsub(" ", "-")
    local ok, result = pcall(invite, target)
    if not ok or (not self.IsSecret(result) and result == false) then
        self.Print("Invite failed. Check group permissions.")
        return false
    end
    return true
end

-- === Shared Tooltip Setting & Dispatcher ===

function ns.ShowTooltipsEnabled()
    if not ns.db or ns.conflict then return false end
    if ns.db.coreSettings and ns.db.coreSettings.showTooltips ~= nil then
        return ns.db.coreSettings.showTooltips == true
    end
    if ns.ignore and ns.ignore.settings and ns.ignore.settings.showTooltips ~= nil then
        return ns.ignore.settings.showTooltips == true
    end
    return true
end

function ns.SetShowTooltips(enabled)
    if not ns.db then return end
    local val = enabled == true
    ns.db.coreSettings = ns.db.coreSettings or {}
    ns.db.coreSettings.showTooltips = val
    if ns.ignore and ns.ignore.settings then
        ns.ignore.settings.showTooltips = val
    end
    ns:Emit("SETTINGS_CHANGED")
end

function ns:RegisterTooltipProvider(id, order, fn)
    Hooks._tooltipProviders[id] = { id = id, order = order or 50, fn = fn }
end

function ns:RegisterItemTooltipProvider(id, order, fn)
    Hooks._itemTooltipProviders[id] = { id = id, order = order or 50, fn = fn }
end

local function OnUnitTooltip(tooltip)
    if not ns.ShowTooltipsEnabled() then
        return
    end
    if not tooltip or not tooltip.GetUnit then
        return
    end
    local _, unit = tooltip:GetUnit()
    if ns.IsSecret(unit) or not unit or not ns.Read(UnitExists, unit) or not ns.Read(UnitIsPlayer, unit) then
        return
    end
    local fullName = ns.GetUnitFullName(unit)
    if not fullName then
        return
    end
    for _, provider in ipairs(sortedEntries(Hooks._tooltipProviders)) do
        provider.fn(tooltip, unit, fullName)
    end
end

local function ResolveTooltipItem(tooltip, data)
    local link, itemID, count = nil, nil, nil
    if type(data) == "table" then
        if not ns.IsSecret(data.hyperlink) and type(data.hyperlink) == "string" then
            link = data.hyperlink
        end
        if not ns.IsSecret(data.id) and type(data.id) == "number" then
            itemID = data.id
        end
        if not ns.IsSecret(data.quantity) and type(data.quantity) == "number" and data.quantity > 0 then
            count = data.quantity
        end
    end
    if not link and tooltip and tooltip.GetItem then
        local ok, _, tipLink, tipID = pcall(tooltip.GetItem, tooltip)
        if ok then
            if not ns.IsSecret(tipLink) and type(tipLink) == "string" and tipLink ~= "" then
                link = tipLink
            end
            if not itemID and not ns.IsSecret(tipID) and type(tipID) == "number" then
                itemID = tipID
            end
        end
    end
    if not itemID and link then
        itemID = tonumber(link:match("item:(%d+)"))
    end
    if not count and tooltip and tooltip.GetOwner then
        local ok, owner = pcall(tooltip.GetOwner, tooltip)
        if ok and owner and not ns.IsSecret(owner) then
            local c = owner.count or (owner.GetCount and ns.Read(owner.GetCount, owner))
            if type(c) == "number" and c > 0 then
                count = c
            elseif owner.Count and owner.Count.GetText then
                local txt = ns.SafeString(owner.Count:GetText())
                local n = txt and tonumber(txt)
                if n and n > 0 then count = n end
            elseif owner._entry and type(owner._entry.count) == "number" and owner._entry.count > 0 then
                count = owner._entry.count
            end
        end
    end
    return link, itemID, count or 1
end

local function OnItemTooltip(tooltip, data)
    if not ns.ShowTooltipsEnabled() or not tooltip then
        return
    end
    local link, itemID, count = ResolveTooltipItem(tooltip, data)
    if not link and not itemID then
        return
    end
    for _, provider in ipairs(sortedEntries(Hooks._itemTooltipProviders)) do
        provider.fn(tooltip, link, itemID, count, data)
    end
end

function Hooks:HookTooltips()
    if self._tooltipsHooked then return end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        if Enum.TooltipDataType.Unit then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
        end
        if Enum.TooltipDataType.Item then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
        end
        self._tooltipsHooked = true
    end
end

-- === Shared Right-Click Unit Context Menu Dispatcher ===

function Hooks.IsGamePadActive()
    -- IsUsingGamepad() reflects the actual active input device (false on mouse & keyboard
    -- even when the account-synced GamePadEnable CVar is 1 from another PC like Steambox).
    if IsUsingGamepad then
        return ns.Read(IsUsingGamepad) == true
    end
    if C_GamePad and C_GamePad.IsEnabled and ns.Read(C_GamePad.IsEnabled) == true then
        return true
    end
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if get then
        local val = ns.Read(get, "GamePadEnable")
        if val == "1" or val == 1 or val == true then
            return true
        end
    end
    return false
end

function ns:RegisterUnitMenuProvider(id, order, fn)
    Hooks._menuProviders[id] = { id = id, order = order or 50, fn = fn }
end

local function ResolveContextTarget(contextData)
    if not contextData then
        return nil, nil
    end
    local fullName = nil
    local guildName = nil

    if not ns.IsSecret(contextData.unit) and contextData.unit and ns.Read(UnitExists, contextData.unit) and ns.Read(UnitIsPlayer, contextData.unit) then
        fullName = ns.GetUnitFullName(contextData.unit)
        guildName = GetGuildInfo and ns.SafeString(GetGuildInfo(contextData.unit)) or nil
    end
    local rawName = not ns.IsSecret(contextData.name) and contextData.name or nil
    if not rawName and not ns.IsSecret(contextData.chatTarget) and contextData.chatTarget then
        rawName = contextData.chatTarget
    end
    if not fullName and rawName and rawName ~= "" then
        local server = not ns.IsSecret(contextData.server) and contextData.server and contextData.server or nil
        if server and server ~= "" and not rawName:find("-", 1, true) and not rawName:find(" ", 1, true) then
            fullName = ns.NormalizeName(rawName .. " " .. server)
        else
            fullName = ns.NormalizeName(rawName)
        end
    end
    if fullName and guildName == nil and ns.GuildCache then
        guildName = ns.GuildCache:GetGuild(fullName)
    end
    return fullName, (guildName ~= "" and guildName or nil)
end

local function ModifyUnitMenu(_, rootDescription, contextData)
    if not rootDescription or not ns.db or ns.conflict then
        return
    end
    if Hooks.IsGamePadActive() or (InCombatLockdown and InCombatLockdown()) then
        return
    end
    local fullName, guildName = ResolveContextTarget(contextData)
    if not fullName then
        return
    end
    local selfKey = ns.NormalizeKey(ns.GetPlayerFullName())
    if selfKey and ns.NormalizeKey(fullName) == selfKey then
        return
    end

    local actions = {}
    for _, provider in ipairs(sortedEntries(Hooks._menuProviders)) do
        provider.fn(actions, contextData, fullName, guildName)
    end
    if #actions == 0 then
        return
    end

    rootDescription:CreateDivider()
    rootDescription:CreateTitle("Mansaber Tools")
    for _, item in ipairs(actions) do
        rootDescription:CreateButton(item.label, item.fn)
    end
end

function Hooks:HookMenus()
    if self._menusHooked then return end
    -- Modifying MENU_UNIT_* in GamePad mode taints Forever's controller Y target context menu.
    if self.IsGamePadActive() then return end
    if Menu and Menu.ModifyMenu then
        for _, tag in ipairs(UNIT_MENU_TAGS) do
            Menu.ModifyMenu(tag, ModifyUnitMenu)
        end
        self._menusHooked = true
    end
end

ns:On("ADDON_READY", function()
    Hooks:HookTooltips()
    Hooks:HookMenus()
    if not Hooks._gpListener then
        local f = CreateFrame("Frame")
        pcall(f.RegisterEvent, f, "GAME_PAD_ACTIVE_CHANGED")
        f:SetScript("OnEvent", function(_, _, isActive)
            if not ns.IsSecret(isActive) and isActive == false then
                Hooks:HookMenus()
            end
        end)
        Hooks._gpListener = f
    end
end)

-- Exposed for unit tests
Hooks._OnUnitTooltip = OnUnitTooltip
Hooks._OnItemTooltip = OnItemTooltip
Hooks._ModifyUnitMenu = ModifyUnitMenu
