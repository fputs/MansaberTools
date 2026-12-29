local H = dofile("tests/harness.lua")

local function bindFishing(primary, secondary)
    -- Clear previous fishing bindings
    for k, cmd in pairs(H.bindings) do
        if cmd == "MANSABERTOOLS_FISHING" then H.bindings[k] = nil end
    end
    if primary and secondary then
        H.keys.MANSABERTOOLS_FISHING = { primary, secondary }
        H.bindings[primary] = "MANSABERTOOLS_FISHING"
        H.bindings[secondary] = "MANSABERTOOLS_FISHING"
    elseif primary then
        H.keys.MANSABERTOOLS_FISHING = primary
        H.bindings[primary] = "MANSABERTOOLS_FISHING"
    else
        H.keys.MANSABERTOOLS_FISHING = nil
    end
    H.fire("UPDATE_BINDINGS")
end

local function equipMainHand(itemID)
    H.equipped[16] = itemID
    H.fire("PLAYER_EQUIPMENT_CHANGED", 16, itemID ~= nil)
end

-- 1. Native WoW keybind ('Fishing button'): unbound does nothing, bound activates only with a rod
do
    local n = H.load()
    local run = SlashCmdList.MANSABER
    assert(_G.BINDING_NAME_MANSABERTOOLS_FISHING == "Fishing button")
    assert(n.Enabled("fishing") and not n.Fishing:GetBoundKey())
    -- No Fishing settings panel in Shared Settings (toggled via Suite & Addons only)
    local spec = n.GetModule("fishing")
    assert(spec and not spec.settings)

    -- Even with a rod equipped, nothing is overridden until the player binds 'Fishing button'
    equipMainHand(6256)
    assert(n.Fishing:IsRodEquipped() and not H.routes.PAD3)
    assert(n.Fishing:Describe():find("Unbound", 1, true))

    -- Bind Gamepad X (PAD3) via native WoW Key Bindings
    bindFishing("PAD3")
    assert(n.Fishing:GetBoundKey() == "PAD3")
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")
    assert(H.routePriority.PAD3 == false)
    assert(_G.MansaberToolsFishButton.attrs.type == "spell")
    assert(_G.MansaberToolsFishButton.attrs.spell == "Fishing")
    assert(_G.MansaberToolsFishButton.attrs.useOnKeyDown == true)

    -- Unequip rod -> PAD3 override clears; pressing unbound/unarmed press handler is a safe no-op
    equipMainHand(nil)
    assert(not n.Fishing:IsRodEquipped() and not H.routes.PAD3)
    MansaberTools_Press("FISHING", "down")
    MansaberTools_Press("FISHING", "up")

    -- Equip a normal sword -> PAD3 stays unrouted
    H.items[19019] = { name = "Thunderfury", class = "Weapon", subclass = "Sword", classID = 2, subclassID = 7 }
    equipMainHand(19019)
    assert(not n.Fishing:IsRodEquipped() and not H.routes.PAD3)

    -- Equip a custom fishing rod via classID=2, subclassID=20
    H.items[280001] = { name = "Custom Forever Angler", class = "Weapon", subclass = "Fishing Poles", classID = 2, subclassID = 20 }
    equipMainHand(280001)
    assert(n.Fishing:IsRodEquipped() and H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Works with priority over WoW Forever's native InputFunctionBindingButton_PAD3
    H.routes.PAD3 = "CLICK InputFunctionBindingButton_PAD3:LeftButton"
    H.routeOwners.PAD3 = nil
    n.Controller:RefreshRoutes()
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton" and H.routePriority.PAD3 == true)

    -- Channel Fishing -> bound key switches to INTERACTTARGET (also with priority over Forever)
    H.routes.PAD3 = "CLICK InputFunctionBindingButton_PAD3:LeftButton"
    H.routeOwners.PAD3 = nil
    H.channeling = { name = "Fishing", spellID = 7620 }
    H.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-1", 7620)
    assert(n.Fishing:IsChanneling())
    assert(H.routes.PAD3 == "INTERACTTARGET" and H.routePriority.PAD3 == true)

    -- Channel stops -> bound key returns immediately to Cast Fishing
    H.channeling = nil
    H.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-1", 7620)
    assert(not n.Fishing:IsChanneling())
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Non-fishing channel while holding rod (e.g. Hearthstone) must NOT switch to INTERACTTARGET
    H.channeling = { name = "Hearthstone", spellID = 8690 }
    H.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-2", 8690)
    assert(not n.Fishing:IsChanneling() and H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")
    H.channeling = nil
    H.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-2", 8690)

    -- Secret spellID fallback activates only right after MansaberToolsFishButton PreClick
    _G.MansaberToolsFishButton:GetScript("PreClick")(_G.MansaberToolsFishButton)
    H.channeling = { name = H.secret("Fishing"), spellID = H.secret(7620) }
    H.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-3", H.secret(7620))
    assert(n.Fishing:IsChanneling() and H.routes.PAD3 == "INTERACTTARGET")
    H.channeling = nil
    H.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-3", H.secret(7620))
    assert(not n.Fishing:IsChanneling() and H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Both primary and secondary native WoW keybind slots are routed cleanly
    bindFishing("PAD3", "F")
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")
    assert(H.routes.F == "CLICK MansaberToolsFishButton:LeftButton")
    H.channeling = { name = "Fishing", spellID = 7620 }
    H.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-4", 7620)
    assert(H.routes.PAD3 == "INTERACTTARGET" and H.routes.F == "INTERACTTARGET")
    H.channeling = nil
    H.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-4", 7620)

    -- Slash status and SoftTargetInteract warning hint
    H.cvars.SoftTargetInteract = "0"
    assert(n.Fishing:SoftTargetWarning() ~= nil)
    run("fish")
    assert(H.printed[#H.printed]:find("SoftTargetInteract", 1, true))
    H.cvars.SoftTargetInteract = "3"
    assert(n.Fishing:SoftTargetWarning() == nil)
    assert(#H.errors == 0, H.errors[1])
end

-- 2. Yields to Bags, LFG, Settings, Blizzard interaction frames, typing, death and other addons
do
    local n = H.load()
    bindFishing("PAD3")
    equipMainHand(6256)
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Settings window opens -> Fishing yields PAD3; /mansaber settings fishing opens Suite & Addons
    SlashCmdList.MANSABER("settings fishing")
    assert(n.SettingsUI:IsOpen() and n.SettingsUI.currentModule == "core" and n.SettingsUI.currentCategory == "suite")
    assert(not H.routes.PAD3)
    n.SettingsUI:Hide()
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Bags window opens with an item -> Bags (order 15) owns PAD3 over Fishing (order 80)
    H.items[6948] = { name = "Hearthstone", quality = 1, class = "Miscellaneous", subclass = "Other" }
    H.bags[0] = { size = 16, slots = { [1] = { itemID = 6948, stackCount = 1 } } }
    n.Bags.Container:Show()
    local listener = assert(n.Controller.listener)
    listener:GetScript("OnGamePadButtonDown")(listener, "PADDDOWN")
    assert(H.routes.PAD3 and H.routes.PAD3:match("^CLICK MansaberToolsBagItem_%d+:RightButton$"))
    n.Bags.Container:Hide()
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- LFG window opens -> Fishing yields
    n.LFGUI:Show("applicants")
    assert(H.routes.PAD3 ~= "CLICK MansaberToolsFishButton:LeftButton")
    n.LFGUI:Hide()
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Blizzard interaction events (Merchant, Loot) yield PAD3 and restore on close
    H.fire("MERCHANT_SHOW")
    assert(not H.routes.PAD3)
    H.fire("MERCHANT_CLOSED")
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    H.fire("LOOT_OPENED")
    assert(not H.routes.PAD3)
    H.fire("LOOT_CLOSED")
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Death clears PAD3 and channel; resurrection restores
    H.channeling = { name = "Fishing", spellID = 7620 }
    H.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-d", 7620)
    assert(H.routes.PAD3 == "INTERACTTARGET")
    H.dead = true
    H.channeling = nil
    H.fire("PLAYER_DEAD")
    assert(not n.Fishing:IsChanneling() and not H.routes.PAD3)
    H.dead = false
    H.fire("PLAYER_ALIVE")
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Respects another addon's active override on the bound key
    H.routes.PAD3 = "OTHER_ADDON_ACTION"
    H.routeOwners.PAD3 = nil
    n.Controller:RefreshRoutes()
    assert(H.routes.PAD3 == "OTHER_ADDON_ACTION")
    H.routes.PAD3 = nil
    n.Controller:RefreshRoutes()
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")
    assert(#H.errors == 0, H.errors[1])
end

-- 3. Instant combat recovery via padRoutes state driver while preserving Marks in combat
do
    local n = H.load()
    H.keys.MANSABERTOOLS_SKULL = "F6"
    H.bindings.F6 = "MANSABERTOOLS_SKULL"
    bindFishing("PAD3")
    equipMainHand(6256)
    assert(H.routes.F6 == "CLICK MansaberToolsMarkButton:SKULL")
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Enter combat: padRoutes clears PAD3 immediately, Marks keeps F6!
    H.setCombat(true)
    assert(not H.routes.PAD3)
    assert(H.routes.F6 == "CLICK MansaberToolsMarkButton:SKULL")
    assert(not n.Fishing:IsChanneling())

    -- Cannot toggle Fishing during combat lockdown
    SlashCmdList.MANSABER("fish off")
    assert(n.Enabled("fishing"))

    -- Leave combat: PAD3 re-arms automatically because rod is still equipped
    H.setCombat(false)
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")
    assert(H.routes.F6 == "CLICK MansaberToolsMarkButton:SKULL")
    assert(#H.errors == 0, H.errors[1])
end

-- 4. Disable/enable, rebinding in WoW Key Bindings, and diagnostics
do
    local n = H.load()
    local run = SlashCmdList.MANSABER
    bindFishing("PAD3")
    equipMainHand(6256)
    assert(H.routes.PAD3 == "CLICK MansaberToolsFishButton:LeftButton")

    -- Rebinding to a keyboard key in WoW Key Bindings immediately switches the route
    bindFishing("F")
    assert(not H.routes.PAD3 and H.routes.F == "CLICK MansaberToolsFishButton:LeftButton")

    -- Disable clears routes; re-enable restores
    run("fish off")
    assert(not n.Enabled("fishing") and not H.routes.F)
    run("fish on")
    assert(n.Enabled("fishing") and H.routes.F == "CLICK MansaberToolsFishButton:LeftButton")

    -- Diagnostics run cleanly
    run("diag")
    assert(#H.errors == 0, H.errors[1])
end

print("Fishing native keybind, bobber reel-in, UI yield and combat clear passed")
