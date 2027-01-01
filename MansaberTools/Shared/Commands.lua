local _, ns = ...

-- Define all binding display names in Core alongside Bindings.xml so WoW's
-- Key Bindings UI never shows raw global tokens when optional addons are off.
BINDING_HEADER_MANSABERTOOLS = "Mansaber Tools"
BINDING_NAME_MANSABERTOOLS_MANAGEMENT = "Toggle Ignore Manager"
BINDING_NAME_MANSABERTOOLS_LFG = "Toggle LFG"
_G["BINDING_NAME_CLICK MansaberToolsWhoNextButton:LeftButton"] = "Who next player"
_G["BINDING_NAME_CLICK MansaberToolsWhoSelectedButton:LeftButton"] = "Who selected player"

local EXTRA_BINDING_NAMES = {
    INVITE_SELECTED = "Invite selected player",
    PREVIOUS_ROW = "Previous row",
    NEXT_ROW = "Next row",
    DETAILS = "Toggle details",
    ROLE = "Cycle filter",
    BACK = "Back / Close",
    NEXT = "Next mark",
    CLEAR = "Clear mark",
    RESET = "Reset marks",
    STAR = "Mark Star",
    CIRCLE = "Mark Circle",
    DIAMOND = "Mark Diamond",
    TRIANGLE = "Mark Triangle",
    MOON = "Mark Moon",
    SQUARE = "Mark Square",
    CROSS = "Mark Cross",
    SKULL = "Mark Skull",
    FISHING = "Fishing button",
}
for action, label in pairs(EXTRA_BINDING_NAMES) do
    _G["BINDING_NAME_MANSABERTOOLS_" .. action] = label
end

function ns.IsTyping()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    return ns.IsSecret(focus) or focus ~= nil
end

function MansaberTools_Management()
    if ns.IsTyping() then return end
    if not ns.db or ns.conflict then return end
    if ns.Management then
        ns.Management:Toggle()
    elseif ns.SettingsUI then
        ns.SettingsUI:Toggle()
    end
end

function MansaberTools_LFG()
    if ns.IsTyping() or (InCombatLockdown and InCombatLockdown()) then return end
    if ns.Enabled("lfg") and ns.LFGUI then
        ns.LFGUI:Toggle()
    end
end

-- === Extensible Command, Compartment, Stats & Diagnostics Registries ===

local Commands = {
    _handlers = {},
    _help = {},
    _compartment = {},
    _stats = {},
    _diag = {},
    _debug = {},
    _moduleAliases = {
        ignore = "ignore",
        lfg = "lfg",
        applicants = "lfg",
        contacts = "lfg",
        listings = "lfg",
        marks = "marks",
        bags = "bags",
        fishing = "fishing",
        fish = "fishing",
        castbar = "castbar",
        cast = "castbar",
        cb = "castbar",
    },
}
ns.Commands = Commands

local function sortedList(map)
    local out = {}
    for _, entry in pairs(map) do out[#out + 1] = entry end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    return out
end

function ns:RegisterCommand(cmd, handler)
    Commands._handlers[string.lower(cmd)] = handler
end

function ns:RegisterModuleAlias(alias, moduleId)
    Commands._moduleAliases[string.lower(alias)] = moduleId
end

function ns:RegisterHelpLine(id, order, text)
    Commands._help[id] = { id = id, order = order or 50, text = text }
end

function ns:RegisterCompartmentLine(id, order, fn)
    Commands._compartment[id] = { id = id, order = order or 50, fn = fn }
end

function ns:RegisterStatsProvider(id, order, fn)
    Commands._stats[id] = { id = id, order = order or 50, fn = fn }
end

function ns:RegisterDiagProvider(id, order, fn)
    Commands._diag[id] = { id = id, order = order or 50, fn = fn }
end

function ns:RegisterDebugHandler(name, fn)
    Commands._debug[string.lower(name)] = fn
end

-- === Addon Compartment Callbacks (Interface 16001) ===

function MansaberTools_OnAddonCompartmentClick(_, buttonName)
    if not ns.db or ns.conflict then return end
    if buttonName == "RightButton" then
        MansaberTools_Management()
    elseif ns.Enabled("lfg") and ns.LFGUI then
        MansaberTools_LFG()
    elseif ns.SettingsUI then
        ns.SettingsUI:Toggle()
    end
end

function MansaberTools_OnAddonCompartmentEnter(_, menuButtonFrame)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(menuButtonFrame or UIParent, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cff4fc3f7Mansaber Tools|r v" .. tostring(ns.version))
    for _, entry in ipairs(sortedList(Commands._compartment)) do
        local line, r, g, b = entry.fn()
        if line then
            if r then GameTooltip:AddLine(line, r, g, b) else GameTooltip:AddLine(line) end
        end
    end
    if ns.Enabled("lfg") and ns.LFGUI then
        GameTooltip:AddLine("|cff66bb6aLeft-Click:|r Toggle LFG", 1, 1, 1)
    else
        GameTooltip:AddLine("|cff66bb6aLeft-Click:|r Open suite settings", 1, 1, 1)
    end
    if ns.Management then
        GameTooltip:AddLine("|cff66bb6aRight-Click:|r Manage ignores", 1, 1, 1)
    else
        GameTooltip:AddLine("|cff66bb6aRight-Click:|r Open suite settings", 1, 1, 1)
    end
    GameTooltip:Show()
end

function MansaberTools_OnAddonCompartmentLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

-- === Core Slash Commands ===

local function printHelp()
    ns.Print("/mansaber opens suite settings. Use /mansaber followed by a command below.")
    ns.Print("Suite: settings [module], minimap [show/hide/reset], stats, diag, controller, ttl zone/guild/retention <seconds>")
    for _, entry in ipairs(sortedList(Commands._help)) do
        ns.Print(entry.text)
    end
    ns.Print("Modules: <ignore|lfg|marks|bags|fishing|castbar|vuhdeux> on/off")
end

local function handleTTL(rest)
    local field, seconds = rest:lower():match("^(%a+)%s+(%d+)$")
    local ttl = tonumber(seconds)
    if (field ~= "zone" and field ~= "guild" and field ~= "retention") or not ttl or ttl < 1 or ttl >= math.huge then
        return ns.Print("Use /mansaber ttl zone/guild/retention <positive seconds>")
    end
    ns.Cache:SetTTL(field, ttl)
    ns.Print(field .. " set to " .. ttl .. " seconds.")
end

local function handleMinimap(rest)
    local opt = rest:lower()
    if not ns.MinimapButton then return end
    if opt == "hide" or opt == "off" then
        ns.MinimapButton:SetShown(false)
        ns.Print("Minimap button hidden. Use /mansaber minimap show or /mansaber settings to restore it.")
    elseif opt == "show" or opt == "on" then
        ns.MinimapButton:SetShown(true)
        ns.Print("Minimap button shown.")
    elseif opt == "reset" then
        ns.MinimapButton:ResetPosition()
        ns.Print("Minimap button position reset.")
    else
        ns.Print("Use /mansaber minimap [show|hide|reset].")
    end
end

local function handleStats()
    local printed = false
    for _, entry in ipairs(sortedList(Commands._stats)) do
        entry.fn()
        printed = true
    end
    if not printed then
        local cCount = ns.Cache and ns.Cache:GetEntryCount() or 0
        ns.Print(string.format("Cached players: %d | Loaded modules: %d", cCount, #ns.GetModules()))
    end
end

local function handleDiag()
    local lines = {}
    local origPrint = ns.Print
    ns.Print = function(msg)
        lines[#lines + 1] = tostring(msg)
        origPrint(msg)
    end
    local ok, err = pcall(function()
        local blocked = ns.session.lastBlockedAction
        ns.Print("Mansaber Tools v" .. tostring(ns.version) .. " Diagnostics")
        ns.Print("Last blocked action this session: " .. (blocked and
            (blocked.event .. " " .. (blocked.func or "(unknown)")) or "none"))
        for _, entry in ipairs(sortedList(Commands._diag)) do
            entry.fn()
        end
    end)
    ns.Print = origPrint
    if not ok then error(err) end
    if ns.ShowCopyDialog then
        ns.ShowCopyDialog("Mansaber Tools — Diagnostics", lines)
    end
end

local function mansaber(msg)
    if not ns.db or ns.conflict then return end
    local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.*)$")
    cmd = cmd:lower()
    local option = rest:lower()

    if cmd == "" then
        if ns.SettingsUI then ns.SettingsUI:Toggle() end
        return
    elseif cmd == "settings" or cmd == "config" then
        if ns.SettingsUI then
            if option == "" then
                ns.SettingsUI:Show()
            else
                local target = Commands._moduleAliases[option] or option
                local spec = target ~= "core" and ns.GetModule(target) or nil
                if target == "core" or (spec and spec.settings and #spec.settings > 0) then
                    ns.SettingsUI:Show(target)
                elseif spec then
                    ns.Print(spec.name .. " has no settings panel. Opening Suite & Addons.")
                    ns.SettingsUI:Show("core", "suite")
                else
                    local entry = ns.Manifest and ns.Manifest:Get(target)
                    if entry then
                        local status = ns.Manifest:StatusOf(target)
                        local why = status == "disabled" and "disabled in AddOns" or "not installed"
                        ns.Print(entry.name .. " is " .. why .. ". Opening Suite & Addons.")
                    else
                        ns.Print("Unknown settings module '" .. strtrim(rest) .. "'. Opening Suite & Addons.")
                    end
                    ns.SettingsUI:Show("core", "suite")
                end
            end
        end
        return
    elseif cmd == "minimap" then
        return handleMinimap(rest)
    elseif cmd == "help" then
        return printHelp()
    elseif cmd == "stats" then
        return handleStats()
    elseif cmd == "diag" then
        return handleDiag()
    elseif cmd == "controller" then
        if ns.Controller then ns.Controller:Show() end
        return
    elseif cmd == "ttl" then
        return handleTTL(rest)
    elseif cmd == "debug" then
        local target, state = option:match("^(%a+)%s+(%a+)$")
        local fn = target and Commands._debug[target]
        if not fn or (state ~= "on" and state ~= "off") then
            return ns.Print("Use /mansaber debug ignore/lfg on/off.")
        end
        return fn(state == "on")
    end

    local moduleId = Commands._moduleAliases[cmd]
    if moduleId and (option == "on" or option == "off") then
        if not ns.IsLoaded(moduleId) then
            return ns.Print("Addon for '" .. cmd .. "' is not loaded. Enable it in the WoW AddOns list.")
        end
        local spec = ns.GetModule(moduleId)
        if spec and spec.combatLockToggle and InCombatLockdown and InCombatLockdown() then
            return ns.Print("Change " .. spec.name .. " settings outside combat.")
        end
        ns.SetEnabled(moduleId, option == "on")
        if spec and spec.statusText then
            ns.Print(spec.statusText())
        else
            ns.Print(cmd .. " " .. option)
        end
        return
    end

    local handler = Commands._handlers[cmd]
    if handler then
        return handler(cmd, rest, option)
    end

    if moduleId and not ns.IsLoaded(moduleId) then
        return ns.Print("Addon for '" .. cmd .. "' is not loaded. Enable it in the WoW AddOns list.")
    end

    printHelp()
end

ns:On("ADDON_READY", function()
    SLASH_MANSABER1 = "/mansaber"
    SlashCmdList.MANSABER = mansaber
end)
