local addonName, ns = ...

_G.MansaberTools = ns
ns.name = addonName
do
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    ns.version = (getMeta and getMeta(addonName, "Version")) or "1.10.3"
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd147[Mansaber Tools]|r " .. tostring(msg))
    end
end

-- === Internal Event Bus ===

local unpack = unpack or table.unpack
ns._listeners = {}

function ns:On(eventName, fn)
    if not self._listeners[eventName] then
        self._listeners[eventName] = {}
    end
    table.insert(self._listeners[eventName], fn)
end

function ns:Emit(eventName, ...)
    local list = self._listeners[eventName]
    if not list then
        return
    end
    local handler = geterrorhandler and geterrorhandler() or print
    -- Lua 5.1 xpcall does not forward extra arguments. Keep nil holes.
    local args, count = { ... }, select("#", ...)
    for i = 1, #list do
        xpcall(function() list[i](unpack(args, 1, count)) end, handler)
    end
end

-- === Session Log ===

ns.session = { log = {} }
function ns.LogSession(kind, data)
    if not ns.db then
        return
    end
    if type(ns.session.log) ~= "table" then
        ns.session.log = {}
    end
    local entry = {
        ts = date("%H:%M:%S"),
        kind = kind,
        data = data,
    }
    table.insert(ns.session.log, entry)
    while #ns.session.log > 120 do
        table.remove(ns.session.log, 1)
    end
end

-- === Module Registry ===

ns._modules = {}
ns._moduleOrder = {}
ns._addonNames = { [addonName] = true }

local function rebuildOrder()
    local list = {}
    for id in pairs(ns._modules) do
        list[#list + 1] = id
    end
    table.sort(list, function(a, b)
        local ma, mb = ns._modules[a], ns._modules[b]
        local oa, ob = ma.order or 50, mb.order or 50
        if oa ~= ob then return oa < ob end
        return (ma.name or a) < (mb.name or b)
    end)
    ns._moduleOrder = list
end

function ns:RegisterModule(id, spec)
    assert(type(id) == "string" and id ~= "" and type(spec) == "table")
    spec.id = id
    spec.name = spec.name or id
    spec.order = spec.order or 50
    spec.addonName = spec.addonName or ("MansaberTools_" .. id)
    if spec.version == nil then
        local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
        spec.version = (getMeta and getMeta(spec.addonName, "Version")) or ns.version
    end
    self._modules[id] = spec
    self._addonNames[spec.addonName] = true
    rebuildOrder()

    -- Support dynamic / post-login module loading gracefully.
    if self.ready and self.db and not self.conflict then
        if self.db.modules[id] == nil then
            self.db.modules[id] = spec.defaultEnabled ~= false
        end
        if self.HydrateModule then
            self.HydrateModule(self.db, spec)
        end
        if spec.onDBReady then spec.onDBReady(self.db) end
        if spec.onReady then spec.onReady(self.db) end
    end

    self:Emit("MODULE_REGISTERED", id, spec)
    return spec
end

function ns.IsLoaded(module)
    return ns._modules[module] ~= nil
end

function ns.GetModule(module)
    return ns._modules[module]
end

function ns.GetModules()
    local out = {}
    for i = 1, #ns._moduleOrder do
        out[i] = ns._modules[ns._moduleOrder[i]]
    end
    return out
end

function ns.Enabled(module)
    return ns.db ~= nil and not ns.conflict and ns._modules[module] ~= nil and ns.db.modules[module] == true
end

function ns.SetEnabled(module, enabled)
    local spec = ns._modules[module]
    if not ns.db or ns.conflict or not spec then return end
    local nextState = enabled == true
    if ns.db.modules[module] == nextState then return end
    ns.db.modules[module] = nextState
    if nextState then
        if spec.onEnable then spec.onEnable() end
    else
        if spec.onDisable then spec.onDisable() end
    end
    ns:Emit("SETTINGS_CHANGED")
end

-- === Suite Boot & Legacy Conflict Guard ===

local boot = CreateFrame("Frame")
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    boot:RegisterEvent(event)
end

local startupSaved
local function legacyActive()
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return ns.Read(loaded, "IgnoreListPlus") or ns.Read(loaded, "Screener")
end

local function closeAllWindows()
    for i = 1, #ns._moduleOrder do
        local spec = ns._modules[ns._moduleOrder[i]]
        if spec and spec.close then
            pcall(spec.close)
        end
    end
    if ns.SettingsUI and ns.SettingsUI.Hide then pcall(ns.SettingsUI.Hide, ns.SettingsUI) end
    if ns.HideCopyDialog then pcall(ns.HideCopyDialog) end
    if ns.Controller and ns.Controller.frame then pcall(ns.Controller.frame.Hide, ns.Controller.frame) end
    if ns.MinimapButton and ns.MinimapButton.Apply then pcall(ns.MinimapButton.Apply, ns.MinimapButton) end
    if ns.DruidManaBar and ns.DruidManaBar.Apply then pcall(ns.DruidManaBar.Apply, ns.DruidManaBar) end
end

local function enterConflict()
    if ns.conflict then return end
    ns.conflict = true
    if ns.db then
        if not ns.ready then MansaberToolsDB = startupSaved end
        closeAllWindows()
    end
    startupSaved = nil
    ns.Print("Disable IgnoreListPlus and Screener, then reload to run Mansaber Tools.")
end

boot:SetScript("OnEvent", function(_, event, arg, action)
    if ns.conflict or ns.IsSecret(arg) then return end
    if event == "ADDON_LOADED" and (arg == "IgnoreListPlus" or arg == "Screener" or legacyActive()) then
        enterConflict()
    elseif event == "ADDON_LOADED" and arg == addonName and not ns._coreLoaded then
        ns._coreLoaded = true
        startupSaved = MansaberToolsDB
    elseif event == "PLAYER_LOGIN" and ns._coreLoaded and not ns.ready then
        if legacyActive() then
            enterConflict()
            return
        end
        local importing = type(startupSaved) == "table" and startupSaved.staged ~= nil
        local ok, candidate = pcall(ns.Import, startupSaved)
        if not ok then
            ns.Print("Invalid or unsupported saved data. Suite inactive. Restore a backup before retrying.")
            return
        end
        MansaberToolsDB = candidate
        startupSaved = nil
        ns.db = candidate
        for i = 1, #ns._moduleOrder do
            local spec = ns._modules[ns._moduleOrder[i]]
            if spec and spec.onDBReady then spec.onDBReady(candidate) end
        end
        ns:Emit("DB_READY")
        ns.ready = true
        for i = 1, #ns._moduleOrder do
            local spec = ns._modules[ns._moduleOrder[i]]
            if spec and spec.onReady then spec.onReady(candidate) end
        end
        ns:Emit("ADDON_READY")
        if importing then
            if ns.IgnoreDB and ns.ignore then
                ns.Print(string.format("Imported. %d players, %d guilds, %d reviews, %d conflicts. Use /mansaber stats to recheck.",
                    ns.IgnoreDB:GetPlayerCount(), ns.IgnoreDB:GetGuildCount(), #ns.ignore.reviewQueue, #candidate.conflicts))
            else
                ns.Print(string.format("Imported saved data (%d conflicts). Use /mansaber stats to recheck.", #candidate.conflicts))
            end
        end
    elseif ns._addonNames[arg] and event ~= "ADDON_LOADED" then
        ns.session.lastBlockedAction = {
            event = event,
            func = ns.SafeString(action),
            addon = arg,
            capturedAt = time(),
        }
    end
end)
