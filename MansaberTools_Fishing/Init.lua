local addonName = ...
local ns = MansaberTools
local Fishing = ns.Fishing

-- === Slash Commands, Diagnostics & Controller Integration ===

local function fishingCmd(_, _, option)
    if option == "" or option == "status" then
        ns.Print("Fishing: " .. Fishing:Describe())
        local warn = Fishing:SoftTargetWarning()
        if warn then ns.Print(warn) end
        return
    end
    ns.Print("Use /mansaber fish [on/off, status]. Bind 'Fishing button' in Key Bindings > AddOns > Mansaber Tools.")
end

ns:RegisterModuleAlias("fishing", "fishing")
ns:RegisterModuleAlias("fish", "fishing")
ns:RegisterCommand("fishing", fishingCmd)
ns:RegisterCommand("fish", fishingCmd)
ns:RegisterHelpLine("fishing", 80, "Fishing: fish [on/off, status] (bind 'Fishing button' in Key Bindings)")

ns:RegisterDiagProvider("fishing", 30, function()
    local key = Fishing:GetBoundKey()
    local active = key and GetBindingAction and ns.SafeString(ns.Read(GetBindingAction, key, true)) or "unassigned"
    ns.Print(string.format("Fishing: %s | Rod=%s | Channeling=%s | %s -> %s",
        ns.Enabled("fishing") and "on" or "off",
        tostring(Fishing:IsRodEquipped()),
        tostring(Fishing:IsChanneling()),
        key or "unassigned",
        active or "none"))
    local warn = Fishing:SoftTargetWarning()
    if warn then
        ns.Print("Fishing hint: " .. warn)
    end
end)

ns:On("BEFORE_ROUTE_REFRESH", function()
    Fishing:SyncButton()
end)

if ns.Controller then
    -- Order 80 ensures open UI modules (Bags=15, LFG=20) always take priority on shared keys.
    ns.Controller:RegisterRouteProvider("fishing", 80, function(ctrl)
        if not Fishing:ShouldRoute() then return end
        if Fishing:IsChanneling() then
            ctrl:RouteActionCommand("FISHING", "INTERACTTARGET")
        elseif Fishing.button then
            ctrl:RouteActionOutOfCombat("FISHING", "MansaberToolsFishButton", "LeftButton")
        end
    end)

    ns.Controller:RegisterPressHandler("fishing", 20, function(action)
        if action == "FISHING" then
            -- Fishing casts via hardware click override when a rod is equipped out of combat.
            return true
        end
    end)
end

ns:RegisterModule("fishing", {
    addonName = addonName,
    name = "Fishing",
    order = 80,
    combatLockToggle = true,
    onReady = function()
        Fishing:SyncButton()
        Fishing:SyncChannelState()
    end,
    onEnable = function()
        Fishing:SyncButton()
        Fishing:SyncChannelState()
    end,
    onDisable = function()
        Fishing:ResetTransient()
    end,
})
