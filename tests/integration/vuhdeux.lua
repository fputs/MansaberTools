-- Integration & regression tests for MansaberTools_VuhDeux.
local H = dofile("tests/harness.lua")

local function eq(a, b, msg)
    assert(a == b, (msg or "mismatch") .. ": got " .. tostring(a) .. ", expected " .. tostring(b))
end

-- === 1. Standalone loading, DB defaults, validation, and zero gamepad hooks ===
do
    local ns = H.load(nil, nil, nil, { "MansaberTools_VuhDeux" })
    assert(ns.IsLoaded("vuhdeux") and ns.Enabled("vuhdeux"), "healframes should load standalone with Core")
    eq(ns.db.vuhdeux.showSolo, false)
    eq(ns.db.vuhdeux.hideBlizzardFrames, true)
    eq(ns.db.vuhdeux.showHoTs, true)
    eq(ns.db.vuhdeux.showBuffs, true)
    eq(ns.db.vuhdeux.hideBuffsInCombat, true)
    eq(ns.db.vuhdeux.showDefensives, true)
    eq(ns.db.vuhdeux.debuffMode, "dispellable")
    eq(ns.db.vuhdeux.powerBarMode, "mana")
    eq(ns.db.vuhdeux.schemaVersion, 2)

    -- Confirm mouse-and-keyboard only: zero gamepad handlers, routes, or TrackWindow registration
    assert(ns.Controller._gamepadHandlers["vuhdeux"] == nil, "must not register gamepad handler")
    assert(ns.Controller._pressHandlers["vuhdeux"] == nil, "must not register press handler")
    assert(ns.Controller._routeProviders["vuhdeux"] == nil, "must not register pad route provider")
    assert(not ns.Controller.windows[ns.VuhDeux.Frames.anchor], "anchor must not be tracked by bare B")
    assert(not ns.Controller.windows[ns.VuhDeux.Frames.partyHeader], "partyHeader must not be tracked by bare B")

    -- combatLockToggle must be true for secure frames
    eq(ns.GetModule("vuhdeux").combatLockToggle, true)
    assert(#H.errors == 0)

    -- Seamless SavedVariables migration from legacy healframes and deuxdu keys
    local migrated = H.load({
        modules = { healframes = true },
        healframes = { showSolo = true, debuffMode = "all", profiles = { ["test player:default"] = { ["1"] = { action = "spell", value = "Renew" } } } },
        ui = { healframes = { point = "CENTER", relativePoint = "CENTER", x = 42, y = -120 } },
    }, nil, nil, { "MansaberTools_VuhDeux" })
    eq(migrated.db.modules.vuhdeux, true)
    eq(migrated.db.vuhdeux.showSolo, true)
    eq(migrated.db.vuhdeux.debuffMode, "all")
    eq(migrated.db.vuhdeux.profiles["test player:default"]["1"].value, "Renew")
    eq(migrated.db.ui.vuhdeux.x, 42)
    eq(migrated.db.healframes, nil)

    local migrated2 = H.load({
        modules = { deuxdu = true },
        deuxdu = { onlyCastableBuffs = true, showHoTCountdown = false },
        ui = { deuxdu = { point = "CENTER", relativePoint = "CENTER", x = -18, y = -90 } },
    }, nil, nil, { "MansaberTools_VuhDeux" })
    eq(migrated2.db.modules.vuhdeux, true)
    eq(migrated2.db.vuhdeux.onlyCastableBuffs, true)
    eq(migrated2.db.vuhdeux.showHoTCountdown, false)
    eq(migrated2.db.ui.vuhdeux.x, -18)
    eq(migrated2.db.deuxdu, nil)
    assert(#H.errors == 0)
end

-- === 2. Blizzard Party & Raid frame suppression and clean restore ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.inRaid = false
    end, nil, { "MansaberTools_VuhDeux" })

    eq(_G.CompactPartyFrame:GetAlpha(), 0)
    eq(_G.CompactRaidFrameContainer:GetAlpha(), 0)
    eq(_G.PartyFrame:GetAlpha(), 0)
    assert(not _G.CompactPartyFrame:IsShown())

    -- Opening Edit Mode pauses suppression cleanly
    _G.EditModeManagerFrame:Show()
    eq(_G.CompactPartyFrame:GetAlpha(), 1)
    _G.EditModeManagerFrame:Hide()
    eq(_G.CompactPartyFrame:GetAlpha(), 0)

    -- Disabling module restores Blizzard frames cleanly
    ns.SetEnabled("vuhdeux", false)
    eq(_G.CompactPartyFrame:GetAlpha(), 1)
    eq(_G.CompactRaidFrameContainer:GetAlpha(), 1)
    eq(_G.PartyFrame:GetAlpha(), 1)
    assert(_G.CompactPartyFrame:IsShown())
    assert(#H.errors == 0)
end

-- === 3. Click-casting matrix: NO mouseover, per-char/spec, combat deferral ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.specIndex = 1
        H.specID = 105
        H.specName = "Restoration"
        H.units["party1"] = { first = "Thorin", last = "Stone", class = "WARRIOR", role = "TANK", hp = 80, maxHP = 100 }
    end, nil, { "MansaberTools_VuhDeux" })

    local CC = ns.VuhDeux.ClickCast
    local F = ns.VuhDeux.Frames
    eq(CC:GetProfileKey(), "test player:spec105")

    local child = H.spawnHeaderUnit(F.partyHeader, 1, "party1")
    F:ApplyLayout()

    -- Defaults: unbound Left = target, unbound Alt+Right = togglemenu, unbound Shift+Left = nil
    eq(child:GetAttribute("type1"), "target")
    eq(child:GetAttribute("alt-type2"), "togglemenu")
    eq(child:GetAttribute("shift-type1"), nil)
    -- Never wildcard "*type1" so Shift+Left cannot accidentally fall through to target
    eq(child:GetAttribute("*type1"), nil)

    -- Bind spells across Left, Right, Middle, Button4, Button5 and modifiers
    assert(CC:SetEntry("", "1", "spell", "Rejuvenation"))
    assert(CC:SetEntry("", "2", "spell", "Regrowth"))
    assert(CC:SetEntry("shift-", "1", "spell", "Remove Curse"))
    assert(CC:SetEntry("ctrl-", "3", "spell", "Swiftmend"))
    assert(CC:SetEntry("", "4", "focus", ""))
    assert(CC:SetEntry("alt-", "5", "macro", "/cast [@unit] Nature's Swiftness\n/cast [@unit] Healing Touch"))

    -- Mouseover macros must be strictly rejected
    local okMouseover, errMsg = CC:SetEntry("ctrl-", "1", "macro", "/cast [@mouseover] Rejuvenation")
    assert(okMouseover == false and errMsg:find("Mouseover"), "must reject @mouseover macros")

    eq(child:GetAttribute("type1"), "spell")
    eq(child:GetAttribute("spell1"), "Rejuvenation")
    eq(child:GetAttribute("type2"), "spell")
    eq(child:GetAttribute("spell2"), "Regrowth")
    eq(child:GetAttribute("shift-type1"), "spell")
    eq(child:GetAttribute("shift-spell1"), "Remove Curse")
    eq(child:GetAttribute("ctrl-type3"), "spell")
    eq(child:GetAttribute("ctrl-spell3"), "Swiftmend")
    eq(child:GetAttribute("type4"), "focus")
    eq(child:GetAttribute("alt-type5"), "macro")
    eq(child:GetAttribute("alt-macrotext5"), "/cast [@party1] Nature's Swiftness\n/cast [@party1] Healing Touch")

    -- Per-spec isolation: switching spec switches binding table cleanly
    H.specIndex = 2
    H.specID = 104
    H.specName = "Guardian"
    H.fire("PLAYER_SPECIALIZATION_CHANGED")
    eq(CC:GetProfileKey(), "test player:spec104")
    eq(child:GetAttribute("type1"), "target", "new spec starts with defaults")
    eq(child:GetAttribute("spell1"), nil)

    -- Switch back to Restoration during combat: deferred cleanly until PLAYER_REGEN_ENABLED
    H.setCombat(true)
    H.specIndex = 1
    H.specID = 105
    H.specName = "Restoration"
    H.fire("PLAYER_SPECIALIZATION_CHANGED")
    eq(CC.pendingApply, true)
    eq(child:GetAttribute("type1"), "target", "no secure attribute writes during combat")

    H.setCombat(false)
    eq(CC.pendingApply, false)
    eq(child:GetAttribute("type1"), "spell")
    eq(child:GetAttribute("spell1"), "Rejuvenation")
    assert(#H.errors == 0)
end

-- === 4. HoTs (spinning wheel + countdown), Buffs (hide in combat + missing mode), Defensives, Debuffs ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.units["party1"] = {
            first = "Thorin", last = "Stone", class = "WARRIOR", role = "TANK",
            hp = 72, maxHP = 100, power = 40, maxPower = 100, powerType = 1,
            inRange = true, threat = 3, raidMark = 8,
        }
        H.unitAuras["party1"] = {
            -- Player HoT (Rejuvenation)
            {
                auraInstanceID = 101,
                name = "Rejuvenation",
                icon = 136081,
                duration = 15,
                expirationTime = H.clock + 12,
                applications = 1,
                filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = true },
            },
            -- Stacked HoT (Regrowth with 3 stacks to verify stack counter rendering)
            {
                auraInstanceID = 102,
                name = "Regrowth",
                icon = 136085,
                duration = 21,
                expirationTime = H.clock + 15,
                applications = 3,
                filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = true },
            },
            -- Raid Buff (Mark of the Wild) — should appear in Buffs, NOT HoTs
            {
                auraInstanceID = 103,
                name = "Mark of the Wild",
                icon = 136078,
                duration = 1800,
                expirationTime = H.clock + 1750,
                applications = 1,
                filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|RAID"] = true },
            },
            -- External Defensive (Blessing of Protection)
            {
                auraInstanceID = 104,
                name = "Blessing of Protection",
                icon = 135964,
                duration = 10,
                expirationTime = H.clock + 8,
                applications = 1,
                filters = { ["HELPFUL"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true },
            },
            -- Personal Defensive (Shield Wall)
            {
                auraInstanceID = 105,
                name = "Shield Wall",
                icon = 132362,
                duration = 12,
                expirationTime = H.clock + 8,
                applications = 1,
                filters = { ["HELPFUL"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true },
            },
            -- Dispellable Debuff (Curse)
            {
                auraInstanceID = 201,
                name = "Curse of Weakness",
                icon = 136139,
                duration = 10,
                expirationTime = H.clock + 7,
                dispelName = "Curse",
                filters = { ["HARMFUL"] = true, ["HARMFUL|RAID_PLAYER_DISPELLABLE"] = true },
            },
            -- Non-dispellable Debuff (Bleed)
            {
                auraInstanceID = 202,
                name = "Deep Wound",
                icon = 132090,
                duration = 12,
                expirationTime = H.clock + 10,
                dispelName = "Bleed",
                filters = { ["HARMFUL"] = true },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local child = H.spawnHeaderUnit(F.partyHeader, 1, "party1")
    F:ApplyLayout()

    -- HoTs: Rejuvenation + Regrowth shown (Mark of the Wild excluded from HoT row!)
    assert(child.hotIcons[1]:IsShown(), "HoT 1 (Rejuv) shown")
    eq(child.hotIcons[1].icon._texture, 136081)
    eq(child.hotIcons[1].cooldown._drawSwipe, true, "spinning clock wheel enabled")
    eq(child.hotIcons[1].cooldown._hideCountdown, false, "countdown numbers to 0 enabled")
    eq(child.hotIcons[1].cooldown._cdDur, 15)
    assert(child.hotIcons[2]:IsShown(), "HoT 2 (Regrowth) shown")
    eq(child.hotIcons[2].count:GetText(), "3", "Regrowth stack count")
    assert(not child.hotIcons[3]:IsShown(), "Mark of the Wild must NOT appear in HoT slots")

    -- Optional Buffs: Mark of the Wild shown out of combat
    assert(child.buffIcons[1]:IsShown(), "Mark of the Wild shown out of combat")
    eq(child.buffIcons[1].icon._texture, 136078)

    -- Defensives: Blessing of Protection (external) + Shield Wall (personal) both shown
    assert(child.defIcons[1]:IsShown(), "Blessing of Protection defensive shown")
    eq(child.defIcons[1].icon._texture, 135964)
    eq(child.defIcons[1].cooldown._drawSwipe, true)
    assert(child.defIcons[2]:IsShown(), "Shield Wall defensive shown")
    eq(child.defIcons[2].icon._texture, 132362)

    -- Debuffs default = "dispellable": only Curse shown + dispel tint active
    assert(child.debuffIcons[1]:IsShown(), "Dispellable Curse shown")
    eq(child.debuffIcons[1].icon._texture, 136139)
    assert(not child.debuffIcons[2]:IsShown(), "Non-dispellable Bleed hidden in dispellable mode")
    assert(child.dispelTint:IsShown(), "Dispel highlight tint active")

    -- Switch debuffs to "all": both Curse and Bleed shown
    ns.db.vuhdeux.debuffMode = "all"
    F:RefreshAllAuras(false)
    assert(child.debuffIcons[1]:IsShown() and child.debuffIcons[2]:IsShown(), "All debuffs shown in all mode")

    -- Switch debuffs to "off": all debuffs & dispel highlight hidden
    ns.db.vuhdeux.debuffMode = "off"
    F:RefreshAllAuras(false)
    assert(not child.debuffIcons[1]:IsShown() and not child.debuffIcons[2]:IsShown(), "All debuffs hidden in off mode")
    assert(not child.dispelTint:IsShown(), "Dispel highlight cleared when debuffs off")

    -- Enter combat: Mark of the Wild disappears immediately when hideBuffsInCombat == true!
    H.setCombat(true)
    assert(not child.buffIcons[1]:IsShown(), "Buffs must disappear during combat")
    assert(child.hotIcons[1]:IsShown(), "HoTs remain visible during combat")

    -- Exit combat: Mark of the Wild returns!
    H.setCombat(false)
    assert(child.buffIcons[1]:IsShown(), "Buffs return after combat ends")

    -- Missing buffs mode (OOC): MotW is present, Fortitude/Intellect/Kings are missing -> shown as missing reminders
    ns.db.vuhdeux.buffDisplayMode = "missing"
    F:RefreshAllAuras(false)
    assert(child.buffIcons[1]:IsShown(), "Missing buff reminder shown for Fortitude")
    eq(child.buffIcons[1].icon._texture, 135987, "Fortitude missing (MotW is present)")
    eq(child.buffIcons[1].count:GetText(), "!")

    assert(#H.errors == 0)
end

-- === 5. Forever 16001 / Midnight 12.0 Secret Values Safety in Combat ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.units["party1"] = {
            first = "Secret", last = "Tank", class = "WARRIOR", role = "TANK",
            hp = H.secret(55),
            maxHP = H.secret(100),
            inRange = H.secret(false),
        }
        local fakeDurObj = { _opaque = "DurationObject_101" }
        H.auraDurations["party1"] = { [301] = fakeDurObj }
        H.unitAuras["party1"] = {
            {
                auraInstanceID = 301,
                name = H.secret("Rejuvenation"),
                icon = 136081,
                duration = H.secret(15),
                expirationTime = H.secret(115),
                applications = H.secret(1),
                filters = { ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = true },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local child = H.spawnHeaderUnit(F.partyHeader, 1, "party1")
    F:ApplyLayout()

    H.setCombat(true)
    ns.db.vuhdeux.barColorMode = "gradient" -- must fall back cleanly without dividing secret HP!
    H.fire("UNIT_HEALTH", "party1")
    H.fire("UNIT_AURA", "party1")
    F:RefreshAllRanges()

    assert(#H.errors == 0, "zero Lua errors when handling secret health, range, and aura fields")
    assert(child.hotIcons[1]:IsShown(), "secret HoT still renders via C-side filter")
    assert(child.hotIcons[1].cooldown._cdObj ~= nil, "secret HoT uses SetCooldownFromDurationObject")
    eq(child.hotIcons[1].cooldown._drawSwipe, true)
    eq(child.hotIcons[1].cooldown._hideCountdown, false)
    eq(child._alphaFromBool, true, "secret UnitInRange routed through SetAlphaFromBoolean")
    eq(child:GetAlpha(), 0.45, "out-of-range alpha applied cleanly")
    H.setCombat(false)
end

-- === 6. Preview/Unlock mode, combat auto-lock, Shared Settings UI, and API Probe ===
do
    local ns = H.load()
    local F = ns.VuhDeux.Frames

    assert(F:SetPreview(true, 20), "Preview 20 should open out of combat")
    eq(F.preview.active, true)
    eq(F.preview.count, 20)
    assert(F.previewContainer:IsShown())
    assert(F.previewContainer:GetWidth() >= 360 and F.previewContainer:GetHeight() >= 190, "preview container must have explicit non-zero dimensions")
    eq(F.previewContainer:GetFrameStrata(), "FULLSCREEN", "preview must render above DIALOG settings window")
    assert(F.previewButtons[1]:IsShown() and F.previewButtons[20]:IsShown())
    assert(not F.previewButtons[21]:IsShown())

    -- Settings Debug / Preview mode toggle; size switching lives solely on the preview bar (5/10/20/40)
    ns.SettingsUI:Show("vuhdeux", "general")
    local previewCb = assert(ns.SettingsUI._optionControls["vuhdeux.preview"])
    assert(ns.SettingsUI._optionControls["vuhdeux.previewSize"] == nil, "preview size selector removed from settings")
    eq(previewCb:GetChecked(), true)
    F.previewSizeButtons[40]:GetScript("OnClick")(F.previewSizeButtons[40])
    eq(F.preview.count, 40)
    assert(F.previewButtons[40]:IsShown())
    F.previewSizeButtons[5]:GetScript("OnClick")(F.previewSizeButtons[5])
    eq(F.preview.count, 5)
    assert(F.previewButtons[5]:IsShown() and not F.previewButtons[6]:IsShown())
    F.previewSizeButtons[10]:GetScript("OnClick")(F.previewSizeButtons[10])
    eq(F.preview.count, 10)
    assert(F.previewButtons[10]:IsShown() and not F.previewButtons[11]:IsShown())
    -- Toggle Debug / Preview mode off from Settings
    previewCb:SetChecked(false)
    previewCb:GetScript("OnClick")(previewCb)
    eq(F.preview.active, false)
    assert(not F.previewContainer:IsShown())
    -- Re-open for layout/combat checks
    previewCb:SetChecked(true)
    previewCb:GetScript("OnClick")(previewCb)
    eq(F.preview.active, true)

    -- Raid growth direction: Spill right (default) vs Spill left
    eq(ns.db.vuhdeux.raidGrowDir, "right")
    eq(F.raidHeaders[1]._points[1].x, 0)
    assert(F.raidHeaders[2]._points[1].x > 0, "default spills raid groups right")

    ns.SettingsUI:SelectModule("vuhdeux", "layout")
    local growBtn = assert(ns.SettingsUI._optionControls["vuhdeux.raidGrowDir"])
    eq(growBtn:GetText(), "Spill right")
    growBtn:GetScript("OnClick")(growBtn)
    eq(ns.db.vuhdeux.raidGrowDir, "left")
    -- Preview flips to TOPRIGHT anchoring with negative X offsets for groups 2..8
    eq(F.previewContainer._points[1].point, "TOPRIGHT")
    eq(F.previewButtons[1]._points[1].x, 0)
    assert(F.previewButtons[6]._points[1].x < 0, "group 2 spills left in preview")
    -- Live raid headers spill left too (Group 1 at 0, Group 2 at negative X)
    F:ApplyLayout()
    eq(F.raidHeaders[1]._points[1].x, 0, "group 1 stays pinned at anchor")
    assert(F.raidHeaders[2]._points[1].x < 0, "group 2 spills left in live raid headers")
    -- Rows mode + Spill left uses RIGHT anchor and negative xOffset
    ns.db.vuhdeux.raidLayout = "rows"
    F:ApplyLayout()
    eq(F.raidHeaders[1]:GetAttribute("point"), "RIGHT")
    assert(F.raidHeaders[1]:GetAttribute("xOffset") < 0, "rows spill left with negative xOffset")
    -- Restore defaults
    ns.db.vuhdeux.raidLayout = "columns"
    ns.db.vuhdeux.raidGrowDir = "right"
    F:ApplyLayout()
    ns.SettingsUI:Hide()

    -- Entering combat automatically locks preview
    H.setCombat(true)
    eq(F.preview.active, false)
    assert(not F.previewContainer:IsShown())
    assert(F:SetPreview(true, 5) == false, "cannot unlock preview during combat")
    H.setCombat(false)

    -- Shared Settings custom panels render without errors or leaks
    ns.SettingsUI:Show("vuhdeux")
    ns.SettingsUI:SelectModule("vuhdeux", "clickcast")
    assert(ns.VuhDeux.SettingsUI._ccPanel:IsShown())
    ns.SettingsUI:SelectModule("vuhdeux", "hots_buffs")
    local buffPanel = ns.VuhDeux.SettingsUI._buffPanel
    assert(buffPanel and buffPanel:IsShown())

    -- Watched Raid Buffs reorder list: click-to-place Blessing of Kings to slot 1
    local function buffRow(lbl)
        for _, r in ipairs(buffPanel.rows) do
            if r:IsShown() and r.label:GetText() == lbl then return r end
        end
    end
    local kingsRow = assert(buffRow("Blessing of Kings"))
    assert(kingsRow.cb:GetChecked() and kingsRow.icon:IsShown())
    kingsRow:GetScript("OnClick")(kingsRow, "LeftButton")
    buffPanel.rows[1]:GetScript("OnClick")(buffPanel.rows[1], "LeftButton")
    eq(ns.db.vuhdeux.buffOrder[1], "kings")
    eq(ns.VuhDeux.Spells.GetWatchedBuffGroups(ns.db.vuhdeux)[1].key, "kings")

    -- Toggle Thorns watch checkbox on
    local thornsRow = assert(buffRow("Thorns"))
    assert(not thornsRow.cb:GetChecked())
    thornsRow.cb:SetChecked(true)
    thornsRow.cb:GetScript("OnClick")(thornsRow.cb)
    eq(ns.db.vuhdeux.buffFlags.thorns, true)

    -- Reset Default restores Mark of the Wild at slot 1
    buffPanel.resetBtn:GetScript("OnClick")(buffPanel.resetBtn)
    eq(#ns.db.vuhdeux.buffOrder, 0)
    eq(ns.VuhDeux.Spells.GetWatchedBuffGroups(ns.db.vuhdeux)[1].key, "motw")
    ns.SettingsUI:Hide()

    -- API Probe records party spellcast observation and prints report
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "cast-1", H.secret(740))
    local lines = F:RunAPIProbe()
    assert(#lines >= 5, "API probe prints multi-line report")
    assert(lines[#lines]:find("spellIDSecret=true"), "API probe reports secret spellID observation")
    assert(#H.errors == 0)
end

-- === 7. Solo & Party SecureGroupHeader visibility + restricted initialConfigFunction safety ===
do
    local ns = H.load(nil, function()
        H.groupSize = 0
        H.inRaid = false
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    -- Solo with showSolo = false: party header hidden
    assert(not F.partyHeader:IsShown(), "partyHeader hidden solo when showSolo=false")

    -- Verify initialConfigFunction contains no illegal restricted calls (like RegisterForClicks)
    local snippet = F.partyHeader:GetAttribute("initialConfigFunction") or ""
    assert(snippet:find("SetWidth", 1, true) and snippet:find("SetHeight", 1, true), "sets width/height")
    assert(not snippet:find("RegisterForClicks", 1, true), "must NOT call RegisterForClicks in restricted snippet")
    eq(F.partyHeader:GetAttribute("template"), "SecureActionButtonTemplate")
    eq(F.partyHeader:GetAttribute("templateType"), "Button")

    -- Enable showSolo: partyHeader shows immediately and dynamically created child auto-registers!
    ns.db.vuhdeux.showSolo = true
    F:ApplyLayout()
    assert(F.partyHeader:IsShown(), "partyHeader must show solo when showSolo=true")
    eq(F.partyHeader:GetAttribute("showSolo"), true)

    -- Spawning child via restricted sandbox + header OnAttributeChanged auto-registers & styles it
    local soloBtn = H.spawnHeaderUnit(F.partyHeader, 1, "player")
    eq(#F.liveButtons, 1, "child auto-registered via header OnAttributeChanged")
    assert(soloBtn._hfInitialized, "solo button initialized automatically")
    eq(soloBtn._template, "SecureActionButtonTemplate", "live buttons use SecureActionButtonTemplate to avoid C_ClickBindings interference")
    eq(#(soloBtn._clicks or {}), 2, "live buttons register both AnyUp and AnyDown")
    eq(soloBtn._clicks[1], "AnyUp")
    eq(soloBtn._clicks[2], "AnyDown")
    eq(soloBtn:GetAttribute("useOnKeyDown"), true, "useOnKeyDown tracks ActionButtonUseKeyDown (H.keyDown=true)")
    eq(soloBtn:GetAttribute("type1"), "target", "click-cast defaults applied automatically")

    -- Switching clickOn to "up" / "down" toggles useOnKeyDown while keeping both AnyUp and AnyDown registered
    ns.db.vuhdeux.clickOn = "up"
    F:ApplyLayout()
    eq(soloBtn:GetAttribute("useOnKeyDown"), false, "clickOn=up sets useOnKeyDown=false")
    eq(#(soloBtn._clicks or {}), 2)
    ns.db.vuhdeux.clickOn = "down"
    F:ApplyLayout()
    eq(soloBtn:GetAttribute("useOnKeyDown"), true, "clickOn=down sets useOnKeyDown=true")
    eq(#(soloBtn._clicks or {}), 2)
    ns.db.vuhdeux.clickOn = "auto"
    F:ApplyLayout()
    assert(soloBtn.healthBar:GetFrameLevel() > soloBtn.bg:GetFrameLevel(), "healthBar must render above bg")
    assert(soloBtn.textOverlay:GetFrameLevel() > soloBtn.overlay:GetFrameLevel(), "name layer must render above aura icons")
    eq(soloBtn.nameText._points[1].point, "LEFT", "name centered vertically on healthBar")
    eq(soloBtn.nameText._points[1].relTo, soloBtn.healthBar, "name anchored to healthBar middle")

    -- Joining a party with showSolo = false still shows partyHeader
    ns.db.vuhdeux.showSolo = false
    H.groupSize = 3
    H.units["party1"] = { first = "Lyra", last = "Leaf", class = "DRUID", role = "HEALER", hp = 95, maxHP = 100 }
    H.fire("GROUP_ROSTER_UPDATE")
    assert(F.partyHeader:IsShown(), "partyHeader must show in party even when showSolo=false")
    local p1 = H.spawnHeaderUnit(F.partyHeader, 2, "party1")
    eq(#F.liveButtons, 2)
    eq(p1._unit, "party1")

    -- Locked by default: no floating buttons or bars attached to the live frame
    eq(F.unlocked, false)
    assert(not (F.controlBar and F.controlBar:IsShown()), "no floating bar shown on live frame while locked")

    -- Unlocking from Settings shows the temporary drag handle; locking or combat hides it completely
    ns.SettingsUI:Show("vuhdeux", "general")
    local unlockCb = assert(ns.SettingsUI._optionControls["vuhdeux.unlock"])
    eq(unlockCb:GetChecked(), false)
    unlockCb:SetChecked(true)
    unlockCb:GetScript("OnClick")(unlockCb)
    eq(F.unlocked, true)
    assert(F.controlBar and F.controlBar:IsShown(), "drag handle shown only while unlocked")
    assert(not ns.Controller.windows[F.controlBar], "drag handle must stay mouse-only (not TrackWindow)")
    assert(rawget(F.controlBar, "soloBtn") == nil, "no solo button on the frame itself")

    -- Entering combat automatically locks and hides the drag handle
    H.setCombat(true)
    eq(F.unlocked, false, "combat entry auto-locks frame movement")
    assert(not F.controlBar:IsShown(), "drag handle hidden during combat")
    eq(F:SetUnlocked(true), false, "cannot unlock during combat")
    H.setCombat(false)
    assert(not F.controlBar:IsShown(), "drag handle stays hidden when locked after combat")

    -- Re-unlock and click Lock button on drag handle -> hides handle & unchecks Settings toggle
    F:SetUnlocked(true)
    assert(F.controlBar:IsShown())
    F.controlBar.lockBtn:GetScript("OnClick")(F.controlBar.lockBtn)
    eq(F.unlocked, false)
    assert(not F.controlBar:IsShown())
    eq(ns.SettingsUI._optionControls["vuhdeux.unlock"]:GetChecked(), false)

    -- Solo toggle in Settings ("Turn off during solo play") controls solo visibility
    H.groupSize = 0
    H.fire("GROUP_ROSTER_UPDATE")
    assert(not F.partyHeader:IsShown(), "hidden when solo with showSolo=false")

    local hideSoloCb = assert(ns.SettingsUI._optionControls["vuhdeux.hideSolo"])
    eq(hideSoloCb:GetChecked(), true, "Turn off during solo play checked by default")

    -- Uncheck "Turn off during solo play" -> solo frame appears (with no on-frame buttons)
    hideSoloCb:SetChecked(false)
    hideSoloCb:GetScript("OnClick")(hideSoloCb)
    eq(ns.db.vuhdeux.showSolo, true)
    assert(F.partyHeader:IsShown(), "solo frame shown when solo enabled")
    assert(not F.controlBar:IsShown(), "no floating buttons on solo frame when locked")

    -- Re-check "Turn off during solo play" -> solo frame hides immediately
    hideSoloCb:SetChecked(true)
    hideSoloCb:GetScript("OnClick")(hideSoloCb)
    eq(ns.db.vuhdeux.showSolo, false)
    assert(not F.partyHeader:IsShown(), "solo frame hidden when turned off in Settings")
    ns.SettingsUI:Hide()
    assert(#H.errors == 0)
end

-- === 8. Clique-style Quickbind spellbook list + All Ranks vs Always Highest Rank toggle ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.units["party1"] = { first = "Thorin", last = "Stone", class = "WARRIOR", role = "TANK", hp = 80, maxHP = 100 }
        H.spellBookTabs = {
            {
                name = "General",
                offset = 0,
                items = {
                    { name = "Attack", subName = "", spellID = 6603, icon = 132150 },
                    { name = "Shadowmeld", subName = "Racial", spellID = 20580, icon = 132089 },
                    { name = "Dodge", subName = "Passive", spellID = 81, icon = 136047, isPassive = true },
                },
            },
            {
                name = "Restoration",
                offset = 3,
                items = {
                    { name = "Healing Touch", subName = "Rank 1", spellID = 5185, icon = 136041 },
                    { name = "Healing Touch", subName = "Rank 4", spellID = 5188, icon = 136041 },
                    { name = "Healing Touch", subName = "Rank 11", spellID = 25297, icon = 136042 },
                    { name = "Rejuvenation", subName = "Rank 1", spellID = 774, icon = 136081 },
                    { name = "Rejuvenation", subName = "Rank 10", spellID = 25299, icon = 136081 },
                    { name = "Remove Curse", subName = "", spellID = 2782, icon = 135952 },
                    { name = "Cat Form", subName = "Shapeshift", spellID = 768, icon = 132115 },
                },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local Spells = ns.VuhDeux.Spells
    local CC = ns.VuhDeux.ClickCast
    local F = ns.VuhDeux.Frames
    local SUI = ns.VuhDeux.SettingsUI
    local child = H.spawnHeaderUnit(F.partyHeader, 1, "party1")

    -- Highest-rank-only mode (default): deduplicates ranked spells into bare spell names (always casts highest rank)
    local hiSpells, tabs = Spells.GetPlayerSpells(false)
    eq(#tabs, 3, "All + General + Restoration")
    eq(#hiSpells, 5, "Attack & Dodge skipped; Shadowmeld, Cat Form, Healing Touch, Rejuvenation, Remove Curse kept")

    local htHi
    for _, sp in ipairs(hiSpells) do
        if sp.name == "Healing Touch" then htHi = sp end
    end
    assert(htHi, "Healing Touch present in highest-rank mode")
    eq(htHi.castValue, "Healing Touch", "bare spell name always casts highest learned rank")
    eq(htHi.maxRank, 11)
    eq(htHi.icon, 136042, "uses highest rank icon")

    -- All-ranks mode: lists every individual learned rank with (Rank X), leaving unranked/Shapeshift bare
    local allSpells = Spells.GetPlayerSpells(true)
    eq(#allSpells, 8, "3 HT ranks + 2 Rejuv ranks + Remove Curse + Cat Form + Shadowmeld")
    local hasHT4, hasCatBare = false, false
    for _, sp in ipairs(allSpells) do
        if sp.castValue == "Healing Touch(Rank 4)" then hasHT4 = true end
        if sp.name == "Cat Form" and sp.castValue == "Cat Form" then hasCatBare = true end
    end
    assert(hasHT4, "all-ranks mode includes exact Healing Touch(Rank 4)")
    assert(hasCatBare, "non-rank subtext (Shapeshift) stays bare spell name")

    -- Open Click Casting settings panel
    ns.SettingsUI:Show("vuhdeux", "clickcast")
    local panel = SUI._ccPanel
    assert(panel and panel:IsShown())

    local function findCardByTitlePrefix(prefix)
        for _, card in ipairs(panel.spellCards) do
            if card:IsShown() and card.nameText:GetText():find(prefix, 1, true) then
                return card
            end
        end
    end

    -- Whole spell card is a clickable Button (icon frame does not swallow clicks)
    local htCard = assert(findCardByTitlePrefix("Healing Touch"))
    eq(htCard._frameType, "Button", "entire spell card must be a clickable Button")
    eq(#(htCard._clicks or {}), 5, "spell card must register all 5 mouse buttons")
    eq(htCard.iconFrame._frameType, "Frame", "icon frame must not be a separate mouse-stealing Button")
    assert(not htCard.iconFrame:GetScript("OnClick"), "icon frame must not intercept clicks from spell card")

    -- Clicking spell card while Quickbind Mode is OFF does NOT create a binding
    eq(SUI.quickbindMode, false)
    htCard:GetScript("OnClick")(htCard, "LeftButton")
    eq(CC:CountCustomBindings(), 0, "clicking spell card with Quickbind OFF must not bind")

    -- Toggle Quickbind Mode ON and click Healing Touch card with Shift + Left
    panel.quickbindBtn:GetScript("OnClick")(panel.quickbindBtn)
    eq(SUI.quickbindMode, true)
    H.shiftDown = true
    htCard = assert(findCardByTitlePrefix("Healing Touch"))
    htCard:GetScript("OnClick")(htCard, "LeftButton")
    H.shiftDown = false

    eq(child:GetAttribute("shift-type1"), "spell")
    eq(child:GetAttribute("shift-spell1"), "Healing Touch", "highest-rank mode binds bare Healing Touch")

    -- Multi-modifier quickbind: Ctrl+Shift+Right on Rejuvenation card
    H.ctrlDown = true
    H.shiftDown = true
    local rejuvCard = assert(findCardByTitlePrefix("Rejuvenation"))
    rejuvCard:GetScript("OnClick")(rejuvCard, "RightButton")
    H.ctrlDown = false
    H.shiftDown = false
    eq(child:GetAttribute("ctrl-shift-type2"), "spell")
    eq(child:GetAttribute("ctrl-shift-spell2"), "Rejuvenation")

    -- Toggle "Show all spell ranks" ON and quickbind Healing Touch (Rank 4) to Alt + Button4
    panel.allRanksCb:SetChecked(true)
    panel.allRanksCb:GetScript("OnClick")(panel.allRanksCb)
    eq(ns.db.vuhdeux.showAllSpellRanks, true)

    local ht4Card = assert(findCardByTitlePrefix("Healing Touch |cff9aa8b8(Rank 4)"))
    H.altDown = true
    ht4Card:GetScript("OnClick")(ht4Card, "Button4")
    H.altDown = false
    eq(child:GetAttribute("alt-type4"), "spell")
    eq(child:GetAttribute("alt-spell4"), "Healing Touch(Rank 4)")
    eq(CC:CountCustomBindings(), 3)

    -- Quickbind built-in Unit Actions: Target Unit, Open Unit Menu, Set Focus
    local function findActionCard(actionId)
        for _, card in ipairs(panel.actionCards or {}) do
            if card:IsShown() and card._unitAction == actionId then
                return card
            end
        end
    end

    local targetCard = assert(findActionCard("target"), "Target Unit quickbind card present")
    local menuCard = assert(findActionCard("menu"), "Open Unit Menu quickbind card present")
    local focusCard = assert(findActionCard("focus"), "Set Focus quickbind card present")
    eq(targetCard._frameType, "Button", "Target Unit card must be a full clickable Button")
    eq(menuCard._frameType, "Button", "Open Unit Menu card must be a full clickable Button")
    eq(focusCard._frameType, "Button", "Set Focus card must be a full clickable Button")
    eq(#(targetCard._clicks or {}), 5)
    assert(targetCard.subText:GetText():find("Default: Left", 1, true), "Target Unit shows default Left before override")
    assert(menuCard.subText:GetText():find("Default: Alt+Right", 1, true), "Open Unit Menu shows default Alt+Right before override")

    -- Bind bare Left to Healing Touch -> Target Unit default is overwritten and shows Not bound
    htCard = assert(findCardByTitlePrefix("Healing Touch"))
    htCard:GetScript("OnClick")(htCard, "LeftButton")
    eq(child:GetAttribute("type1"), "spell")
    targetCard = assert(findActionCard("target"))
    eq(targetCard.subText:GetText(), "Not bound", "Target Unit shows Not bound when default Left is overridden")

    -- Quickbind Target Unit to Alt+Left, Open Unit Menu to Alt+Right, and Set Focus to Ctrl+Middle
    H.altDown = true
    targetCard:GetScript("OnClick")(targetCard, "LeftButton")
    eq(child:GetAttribute("alt-type1"), "target", "Quickbinding Target Unit to Alt+Left sets secure alt-type1=target")
    eq(child:GetAttribute("alt-spell1"), nil, "Alt+Left target clears alt-spell1")

    menuCard = assert(findActionCard("menu"))
    menuCard:GetScript("OnClick")(menuCard, "RightButton")
    eq(child:GetAttribute("alt-type2"), "togglemenu", "Quickbinding Open Unit Menu to Alt+Right sets secure alt-type2=togglemenu")
    eq(child:GetAttribute("alt-spell2"), nil, "Alt+Right menu clears alt-spell2")
    H.altDown = false

    H.ctrlDown = true
    focusCard = assert(findActionCard("focus"))
    focusCard:GetScript("OnClick")(focusCard, "MiddleButton")
    H.ctrlDown = false
    eq(child:GetAttribute("ctrl-type3"), "focus", "Quickbinding Set Focus sets secure type=focus")

    targetCard = assert(findActionCard("target"))
    menuCard = assert(findActionCard("menu"))
    assert(targetCard.subText:GetText():find("Alt+Left", 1, true), "Target Unit card displays bound Alt+Left combo")
    assert(menuCard.subText:GetText():find("Alt+Right", 1, true), "Open Unit Menu card displays bound Alt+Right combo")
    eq(CC:CountCustomBindings(), 7)

    -- Closing Settings automatically exits Quickbind Mode
    ns.SettingsUI:Hide()
    eq(SUI.quickbindMode, false)

    -- Clicking Unit Action cards while Quickbind is OFF does not modify bindings
    ns.SettingsUI:Show("vuhdeux", "clickcast")
    eq(SUI.quickbindMode, false)
    targetCard = assert(findActionCard("target"))
    targetCard:GetScript("OnClick")(targetCard, "Button5")
    eq(CC:CountCustomBindings(), 7, "clicking action card with Quickbind OFF must not bind")
    ns.SettingsUI:Hide()

    -- Legacy Classic spellbook fallback works when C_SpellBook has 0 tabs
    H.spellBookTabs = {}
    H.legacySpellBookTabs = {
        {
            name = "Holy",
            offset = 0,
            items = {
                { name = "Flash Heal", subName = "Rank 1", spellID = 2061, icon = 135907 },
                { name = "Flash Heal", subName = "Rank 7", spellID = 10917, icon = 135907 },
            },
        },
    }
    local legHi = Spells.GetPlayerSpells(false)
    local legAll = Spells.GetPlayerSpells(true)
    eq(#legHi, 1)
    eq(legHi[1].castValue, "Flash Heal")
    eq(#legAll, 2)
    eq(legAll[1].castValue, "Flash Heal(Rank 1)")
    eq(legAll[2].castValue, "Flash Heal(Rank 7)")
    assert(#H.errors == 0)
end

-- === 9. Only castable buffs (e.g. Druid -> MotW & Thorns) + HoT countdown font scaling & hide toggle ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.units["player"] = { first = "Test", last = "Player", class = "DRUID" }
        H.units["party1"] = { first = "Thorin", last = "Stone", class = "WARRIOR", role = "TANK", hp = 85, maxHP = 100 }
        H.spellBookTabs = {
            {
                name = "Restoration",
                offset = 0,
                items = {
                    { name = "Mark of the Wild", subName = "Rank 7", spellID = 9885, icon = 136078 },
                    { name = "Thorns", subName = "Rank 6", spellID = 9910, icon = 136104 },
                    { name = "Rejuvenation", subName = "Rank 10", spellID = 25299, icon = 136081 },
                },
            },
        }
        H.unitAuras["party1"] = {
            {
                auraInstanceID = 501,
                name = "Rejuvenation",
                icon = 136081,
                duration = 15,
                expirationTime = H.clock + 11,
                applications = 1,
                filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = true },
            },
            {
                auraInstanceID = 502,
                name = "Power Word: Fortitude",
                icon = 135987,
                duration = 1800,
                expirationTime = H.clock + 1700,
                filters = { ["HELPFUL"] = true, ["HELPFUL|RAID"] = true },
            },
            {
                auraInstanceID = 503,
                name = "Mark of the Wild",
                icon = 136078,
                duration = 1800,
                expirationTime = H.clock + 1700,
                filters = { ["HELPFUL"] = true, ["HELPFUL|RAID"] = true },
            },
            {
                auraInstanceID = 504,
                name = "Thorns",
                icon = 136104,
                duration = 600,
                expirationTime = H.clock + 550,
                filters = { ["HELPFUL"] = true, ["HELPFUL|RAID"] = true },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local child = H.spawnHeaderUnit(F.partyHeader, 1, "party1")
    F:ApplyLayout()

    -- HoT countdown font scaled down cleanly to fit 16px icon (8pt OUTLINE instead of 18pt)
    eq(child.hotIcons[1].cooldown._hideCountdown, false)
    eq(child.hotIcons[1].cooldown.noCooldownCount, false)
    eq(child.hotIcons[1].cooldown._cdText._fontSize, 8, "16px HoT icon scales countdown font to 8pt")
    eq(child.hotIcons[1].cooldown._cdText._fontFlags, "OUTLINE")

    -- Toggling HoT countdown numbers OFF hides numbers (including OmniCC noCooldownCount) while keeping spinny swipe
    ns.SettingsUI:Show("vuhdeux", "hots_buffs")
    local cdCb = assert(ns.SettingsUI._optionControls["vuhdeux.showHoTCountdown"])
    cdCb:SetChecked(false)
    cdCb:GetScript("OnClick")(cdCb)
    eq(ns.db.vuhdeux.showHoTCountdown, false)
    eq(child.hotIcons[1].cooldown._hideCountdown, true, "countdown numbers hidden")
    eq(child.hotIcons[1].cooldown.noCooldownCount, true, "OmniCC/third-party countdown suppressed")
    eq(child.hotIcons[1].cooldown._drawSwipe, true, "spinning clock wheel stays active")

    -- Toggle "Only show buffs I can cast": Druid sees ONLY Mark of the Wild and Thorns (Fortitude hidden!)
    local castCb = assert(ns.SettingsUI._optionControls["vuhdeux.onlyCastableBuffs"])
    castCb:SetChecked(true)
    castCb:GetScript("OnClick")(castCb)
    eq(ns.db.vuhdeux.onlyCastableBuffs, true)
    eq(ns.db.vuhdeux.buffFlags.thorns, true, "enabling castable-only auto-checks Druid's Thorns")

    local watched = ns.VuhDeux.Spells.GetWatchedBuffGroups(ns.db.vuhdeux)
    eq(#watched, 2, "Druid watches only MotW and Thorns")
    eq(watched[1].key, "motw")
    eq(watched[2].key, "thorns")

    -- Unit frame buff slots show MotW & Thorns, NOT Power Word: Fortitude
    assert(child.buffIcons[1]:IsShown() and child.buffIcons[2]:IsShown())
    assert(not child.buffIcons[3]:IsShown(), "Fortitude filtered out for Druid")
    eq(child.buffIcons[1].icon._texture, 136078)
    eq(child.buffIcons[2].icon._texture, 136104)

    -- Watched Raid Buffs list in Settings shows only the 2 Druid buffs and reorders both ways cleanly
    local buffPanel = ns.VuhDeux.SettingsUI._buffPanel
    local shownRows = 0
    for _, r in ipairs(buffPanel.rows) do
        if r:IsShown() then shownRows = shownRows + 1 end
    end
    eq(shownRows, 2, "Settings buff list shows only Druid's 2 castable buffs")

    -- Move MotW (row 1) below Thorns (row 2)
    buffPanel.rows[1]:GetScript("OnClick")(buffPanel.rows[1], "LeftButton")
    buffPanel.rows[2]:GetScript("OnClick")(buffPanel.rows[2], "LeftButton")
    eq(ns.VuhDeux.Spells.GetWatchedBuffGroups(ns.db.vuhdeux)[1].key, "thorns", "Thorns moved to slot 1")
    eq(ns.VuhDeux.Spells.GetWatchedBuffGroups(ns.db.vuhdeux)[2].key, "motw", "MotW moved to slot 2")
    ns.SettingsUI:Hide()
    assert(#H.errors == 0)
end

-- === 10. Mana / Power bars: all mana classes shown by default, non-mana hidden, Bear/Cat Druid, migration & Settings ===
do
    -- Legacy SavedVariables with old default powerBarMode="healers" (no schemaVersion) migrates to "mana"
    local migOld = H.load({
        dbVersion = 5,
        vuhdeux = { powerBarMode = "healers" },
    }, nil, nil, { "MansaberTools_VuhDeux" })
    eq(migOld.db.vuhdeux.powerBarMode, "mana", "legacy healers default upgrades to mana")
    eq(migOld.db.vuhdeux.schemaVersion, 2)

    -- Explicit schemaVersion=2 preserves intentional "healers" choice across reloads
    local keepHealers = H.load({
        dbVersion = 5,
        vuhdeux = { schemaVersion = 2, powerBarMode = "healers" },
    }, nil, nil, { "MansaberTools_VuhDeux" })
    eq(keepHealers.db.vuhdeux.powerBarMode, "healers", "explicit healers selection preserved")

    -- Existing "all" or "off" choices are never overwritten by migration
    local keepAll = H.load({
        dbVersion = 5,
        vuhdeux = { powerBarMode = "all" },
    }, nil, nil, { "MansaberTools_VuhDeux" })
    eq(keepAll.db.vuhdeux.powerBarMode, "all")

    -- Mixed party & raid classes in default "mana" mode
    local ns = H.load(nil, function()
        H.groupSize = 8
        H.inRaid = true
        H.units["raid1"] = { first = "Thorin", class = "WARRIOR", role = "TANK", hp = 80, maxHP = 100, power = 40, maxPower = 100, powerType = 1 }
        H.units["raid2"] = { first = "Vex", class = "ROGUE", role = "DAMAGER", hp = 90, maxHP = 100, power = 70, maxPower = 100, powerType = 3 }
        H.units["raid3"] = { first = "Kaelen", class = "MAGE", role = "DAMAGER", hp = 70, maxHP = 100, powers = { [0] = 2400 }, maxPowers = { [0] = 4000 }, powerType = 0 }
        H.units["raid4"] = { first = "Aela", class = "HUNTER", role = "DAMAGER", hp = 85, maxHP = 100, powers = { [0] = 1800 }, maxPowers = { [0] = 3000 }, powerType = 0 }
        H.units["raid5"] = { first = "Bram", class = "PALADIN", role = "TANK", hp = 75, maxHP = 100, powers = { [0] = 1500 }, maxPowers = { [0] = 2500 }, powerType = 0 }
        H.units["raid6"] = { first = "Lyra", class = "DRUID", role = "TANK", hp = 92, maxHP = 100, power = 55, maxPower = 100, powers = { [0] = 1600, [1] = 55 }, maxPowers = { [0] = 3200, [1] = 100 }, powerType = 1 }
        H.units["raid7"] = { first = "Seraph", class = "PRIEST", role = "HEALER", hp = 95, maxHP = 100, powers = { [0] = H.secret(2100) }, maxPowers = { [0] = H.secret(3000) }, powerType = 0 }
        H.units["raid8"] = { first = "Nyx", class = "WARLOCK", role = "DAMAGER", hp = 60, maxHP = 100, powers = { [0] = 1200 }, maxPowers = { [0] = 2400 }, powerType = 0 }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local btns = {}
    for i = 1, 5 do
        btns[i] = H.spawnHeaderUnit(F.raidHeaders[1], i, "raid" .. i)
    end
    for i = 6, 8 do
        btns[i] = H.spawnHeaderUnit(F.raidHeaders[2], i - 5, "raid" .. i)
    end
    F:ApplyLayout()

    -- Warrior & Rogue have NO mana bar, and their healthBar fills the bottom cleanly (y=1)
    assert(not btns[1].powerBar:IsShown(), "Warrior has no mana bar in mana mode")
    eq(btns[1].healthBar._points[2].y, 1, "Warrior healthBar fills full height when power bar hidden")
    assert(not btns[2].powerBar:IsShown(), "Rogue has no mana bar in mana mode")
    eq(btns[2].healthBar._points[2].y, 1, "Rogue healthBar fills full height when power bar hidden")

    -- Mage, Hunter (Classic/Forever mana), Paladin tank, Bear Druid, Priest (secret), Warlock ALL show blue mana bars!
    for _, idx in ipairs({ 3, 4, 5, 6, 7, 8 }) do
        assert(btns[idx].powerBar:IsShown(), "raid" .. idx .. " should show mana bar in mana mode")
        eq(btns[idx].healthBar._points[2].y, 6, "raid" .. idx .. " healthBar leaves room for mana bar")
        eq(btns[idx].powerBar._barColor[3], 0.92, "raid" .. idx .. " uses mana blue color")
    end
    -- Bear-form Druid tank specifically displays Mana (1600 / 3200), NOT Rage (55 / 100)
    eq(btns[6].powerBar._maxVal, 3200, "Bear Druid shows max mana")
    eq(btns[6].powerBar:GetValue(), 1600, "Bear Druid shows current mana")

    -- Live mana tick via UNIT_POWER_UPDATE & UNIT_POWER_FREQUENT updates Mage & Bear Druid
    H.units["raid3"].powers[0] = 3100
    H.fire("UNIT_POWER_UPDATE", "raid3")
    eq(btns[3].powerBar:GetValue(), 3100)
    H.units["raid6"].powers[0] = 2000
    H.fire("UNIT_POWER_FREQUENT", "raid6")
    eq(btns[6].powerBar:GetValue(), 2000)

    -- Preview mode in "mana" shows Druid (2), Mage (3), Priest (5), hides Warrior (1), Rogue (4)
    assert(F:SetPreview(true, 5))
    assert(not F.previewButtons[1].powerBar:IsShown(), "preview Warrior hidden in mana mode")
    assert(F.previewButtons[2].powerBar:IsShown(), "preview Druid shown in mana mode")
    assert(F.previewButtons[3].powerBar:IsShown(), "preview Mage shown in mana mode")
    assert(not F.previewButtons[4].powerBar:IsShown(), "preview Rogue hidden in mana mode")
    assert(F.previewButtons[5].powerBar:IsShown(), "preview Priest shown in mana mode")
    F:SetPreview(false)

    -- Cycle powerBarMode in Settings: Mana Classes -> Healers Only -> All Members -> Off -> Mana Classes
    ns.SettingsUI:Show("vuhdeux", "layout")
    local pBtn = assert(ns.SettingsUI._optionControls["vuhdeux.powerBarMode"])
    eq(pBtn:GetText(), "Mana Classes")

    -- -> Healers Only
    pBtn:GetScript("OnClick")(pBtn)
    eq(ns.db.vuhdeux.powerBarMode, "healers")
    eq(pBtn:GetText(), "Healers Only")
    assert(not btns[3].powerBar:IsShown(), "Mage hidden in healers mode")
    assert(not btns[4].powerBar:IsShown(), "Hunter hidden in healers mode")
    assert(not btns[5].powerBar:IsShown(), "Paladin tank hidden in healers mode")
    assert(btns[7].powerBar:IsShown(), "Priest healer shown in healers mode")

    -- -> All Members (Warrior gets Rage red, Rogue gets Energy yellow)
    pBtn:GetScript("OnClick")(pBtn)
    eq(ns.db.vuhdeux.powerBarMode, "all")
    eq(pBtn:GetText(), "All Members")
    assert(btns[1].powerBar:IsShown(), "Warrior shown in all mode")
    eq(btns[1].powerBar._barColor[1], 0.85, "Warrior uses Rage red in all mode")
    assert(btns[2].powerBar:IsShown(), "Rogue shown in all mode")
    eq(btns[2].powerBar._barColor[1], 0.96, "Rogue uses Energy yellow in all mode")

    -- -> Off
    pBtn:GetScript("OnClick")(pBtn)
    eq(ns.db.vuhdeux.powerBarMode, "off")
    eq(pBtn:GetText(), "Off")
    for i = 1, 8 do
        assert(not btns[i].powerBar:IsShown(), "all power bars hidden in off mode")
    end

    -- -> Back to Classes with mana
    pBtn:GetScript("OnClick")(pBtn)
    eq(ns.db.vuhdeux.powerBarMode, "mana")
    assert(btns[3].powerBar:IsShown() and not btns[1].powerBar:IsShown())

    -- Role icons: Tank gets blue shield, Healer gets healer icon, DPS stays unmarked
    assert(btns[1].roleIcon:IsShown(), "Tank Warrior shows role icon")
    eq(btns[1].roleIcon._texture, "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    eq(btns[1].roleIcon._texCoords[1], 0, "Tank shield texcoord left")
    eq(btns[1].roleIcon._texCoords[3], 22 / 64, "Tank shield texcoord top")
    eq(btns[1].roleIcon._points[1].y, 3, "Warrior Tank role icon sits at y=3 without power bar")
    assert(btns[5].roleIcon:IsShown(), "Tank Paladin shows role icon")
    eq(btns[5].roleIcon._points[1].y, 6, "Paladin Tank role icon sits above mana bar at y=6")
    assert(btns[7].roleIcon:IsShown(), "Healer Priest shows role icon")
    eq(btns[7].roleIcon._texture, "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    eq(btns[7].roleIcon._texCoords[1], 20 / 64, "Healer icon texcoord left")
    eq(btns[7].roleIcon._texCoords[3], 1 / 64, "Healer icon texcoord top")
    assert(not btns[2].roleIcon:IsShown(), "DPS Rogue stays unmarked")
    assert(not btns[3].roleIcon:IsShown(), "DPS Mage stays unmarked")

    -- Atlas path used automatically when Blizzard's tiny role atlases exist (Forever 16001)
    _G.C_Texture = {
        GetAtlasInfo = function(name)
            if name == "roleicon-tiny-tank" or name == "roleicon-tiny-healer" then
                return { width = 12, height = 12 }
            end
            return nil
        end,
    }
    F:RefreshAllLiveUnits()
    eq(btns[1].roleIcon:GetAtlas(), "roleicon-tiny-tank", "Tank uses Blizzard tiny tank shield atlas")
    eq(btns[7].roleIcon:GetAtlas(), "roleicon-tiny-healer", "Healer uses Blizzard tiny healer atlas")
    assert(not btns[3].roleIcon:IsShown(), "DPS stays unmarked with atlases too")
    assert(F:SetPreview(true, 5))
    assert(F.previewButtons[1].roleIcon:IsShown() and F.previewButtons[1].roleIcon:GetAtlas() == "roleicon-tiny-tank")
    assert(F.previewButtons[2].roleIcon:IsShown() and F.previewButtons[2].roleIcon:GetAtlas() == "roleicon-tiny-healer")
    assert(not F.previewButtons[3].roleIcon:IsShown(), "Preview DPS Mage stays unmarked")
    F:SetPreview(false)

    -- Toggling showRoleIcon off hides all role icons cleanly
    ns.db.vuhdeux.showRoleIcon = false
    F:RefreshAllLiveUnits()
    assert(not btns[1].roleIcon:IsShown() and not btns[7].roleIcon:IsShown(), "showRoleIcon=false hides icons")
    _G.C_Texture = nil

    -- Bogus non-defensive buffs returned by Forever 16001 HELPFUL|EXTERNAL_DEFENSIVE (e.g. Find Herbs,
    -- Mark of the Wild, Power Word: Fortitude, Blessings on out-of-range units) must NEVER appear in defIcons!
    H.unitAuras["raid1"] = {
        {
            auraInstanceID = 701,
            name = "Find Herbs",
            icon = 133939,
            duration = 0,
            expirationTime = 0,
            filters = { ["HELPFUL"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true },
        },
        {
            auraInstanceID = 702,
            name = "Mark of the Wild",
            icon = 136078,
            duration = 1800,
            expirationTime = H.clock + 1500,
            filters = { ["HELPFUL"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true },
        },
        {
            auraInstanceID = 703,
            name = "Power Word: Fortitude",
            icon = 135987,
            duration = 1800,
            expirationTime = H.clock + 1500,
            filters = { ["HELPFUL"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true },
        },
    }
    F:RefreshAllAuras(false)
    assert(not btns[1].defIcons[1]:IsShown(), "Find Herbs / MotW / Fortitude must never show in defIcons")
    assert(not btns[1].defIcons[2]:IsShown(), "second defIcon slot stays hidden for non-defensive buffs")

    -- Secret out-of-visibility unit under EXTERNAL_DEFENSIVE in combat is skipped; visible unit in combat shows real secret defensive
    H.unitAuras["raid1"] = {
        {
            auraInstanceID = 704,
            name = H.secret("Shield Wall"),
            icon = 132362,
            duration = H.secret(12),
            expirationTime = H.secret(H.clock + 12),
            filters = { ["HELPFUL"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true },
        },
    }
    _G.UnitIsVisible = function() return false end
    F:RefreshAllAuras(true)
    assert(not btns[1].defIcons[1]:IsShown(), "secret defensive ignored when unit is not visible")
    _G.UnitIsVisible = function() return true end
    F:RefreshAllAuras(true)
    assert(btns[1].defIcons[1]:IsShown(), "visible unit shows secret in-combat defensive")
    _G.UnitIsVisible = nil

    ns.SettingsUI:Hide()
    assert(#H.errors == 0)
end

-- === 11. In-combat debuffs for Druids (HARMFUL|RAID & dispelName fallbacks, GetAuraDataByIndex fallback, ColorCurve, self-heal) ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.units["player"] = { first = "Thalorin", class = "DRUID" }
        H.units["party1"] = { first = "Ezekiel", class = "PALADIN", role = "TANK", hp = 85, maxHP = 100 }
        H.spellBookTabs = {
            {
                name = "Restoration",
                offset = 0,
                items = {
                    { name = "Remove Curse", subName = "", spellID = 2782, icon = 135952 },
                    { name = "Cure Poison", subName = "", spellID = 8946, icon = 136067 },
                },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local Spells = ns.VuhDeux.Spells
    local child = H.spawnHeaderUnit(F.partyHeader, 1, "party1")
    F:ApplyLayout()

    -- Druid with Remove Curse + Cure Poison can dispel Curse & Poison, NOT Magic or Disease
    assert(Spells.CanPlayerDispelType("Curse"), "Druid can dispel Curse")
    assert(Spells.CanPlayerDispelType("Poison"), "Druid can dispel Poison")
    assert(not Spells.CanPlayerDispelType("Magic"), "Classic Druid cannot dispel Magic")
    assert(not Spells.CanPlayerDispelType("Disease"), "Classic Druid cannot dispel Disease")

    H.setCombat(true)

    -- Case A: During combat, RAID_PLAYER_DISPELLABLE returns empty, but HARMFUL|RAID has a secret Curse
    local curvePoints = {}
    _G.CreateColor = function(r, g, b, a)
        return {
            r = r, g = g, b = b, a = a,
            GetRGB = function(self) return self.r, self.g, self.b end,
        }
    end
    _G.C_CurveUtil = {
        CreateColorCurve = function()
            return {
                SetType = function() end,
                AddPoint = function(_, x, col) curvePoints[x] = col end,
            }
        end,
    }
    local origDispelColor = _G.C_UnitAuras.GetAuraDispelTypeColor
    _G.C_UnitAuras.GetAuraDispelTypeColor = function(_, _, curve)
        assert(curve ~= nil, "GetAuraDispelTypeColor must pass ColorCurve")
        local c = curvePoints[2] -- Curse
        return {
            GetRGB = function() return H.secret(c.r), H.secret(c.g), H.secret(c.b) end,
        }
    end

    H.unitAuras["party1"] = {
        {
            auraInstanceID = 801,
            name = H.secret("Curse of Tongues"),
            icon = 136140,
            duration = H.secret(30),
            expirationTime = H.secret(H.clock + 30),
            dispelName = H.secret("Curse"),
            filters = { ["HARMFUL"] = true, ["HARMFUL|RAID"] = true },
        },
    }
    H.fire("UNIT_AURA", "party1")
    assert(child.debuffIcons[1]:IsShown(), "Druid sees secret Curse via HARMFUL|RAID during combat")
    eq(child.debuffIcons[1].icon._texture, 136140)
    assert(child.dispelTint:IsShown(), "Dispel highlight active during combat")
    assert(ns.IsSecret(child._dispelColor[1]), "Secret ColorCurve RGB passed through cleanly to widget")

    _G.C_UnitAuras.GetAuraDispelTypeColor = origDispelColor
    _G.C_CurveUtil = nil
    _G.CreateColor = nil

    -- Case B: Neither RAID_PLAYER_DISPELLABLE nor HARMFUL|RAID matches, but HARMFUL has readable Curse (and Disease ignored)
    H.unitAuras["party1"] = {
        {
            auraInstanceID = 802,
            name = "Diseased Bite",
            icon = 132100,
            duration = 20,
            expirationTime = H.clock + 20,
            dispelName = "Disease",
            filters = { ["HARMFUL"] = true },
        },
        {
            auraInstanceID = 803,
            name = "Curse of Weakness",
            icon = 136139,
            duration = 30,
            expirationTime = H.clock + 30,
            dispelName = "Curse",
            filters = { ["HARMFUL"] = true },
        },
    }
    H.fire("UNIT_AURA", "party1")
    assert(child.debuffIcons[1]:IsShown(), "Druid sees readable Curse via HARMFUL fallback in combat")
    eq(child.debuffIcons[1].icon._texture, 136139)
    assert(not child.debuffIcons[2]:IsShown(), "Disease stays hidden for Druid in dispellable mode")

    -- Case C: C_UnitAuras.GetUnitAuras returns empty in combat while GetAuraDataByIndex returns the Curse
    local origGetUnitAuras = _G.C_UnitAuras.GetUnitAuras
    local origGetAuraByIdx = _G.C_UnitAuras.GetAuraDataByIndex
    _G.C_UnitAuras.GetUnitAuras = function() return {} end
    _G.C_UnitAuras.GetAuraDataByIndex = function(u, idx, flt)
        return origGetUnitAuras(u, flt, 40)[idx]
    end
    H.unitAuras["party1"] = {
        {
            auraInstanceID = 804,
            name = "Curse of Agony",
            icon = 136139,
            duration = 24,
            expirationTime = H.clock + 24,
            dispelName = "Curse",
            filters = { ["HARMFUL"] = true, ["HARMFUL|RAID_PLAYER_DISPELLABLE"] = true },
        },
    }
    H.fire("UNIT_AURA", "party1")
    assert(child.debuffIcons[1]:IsShown(), "Auras.Fetch falls back to GetAuraDataByIndex when GetUnitAuras returns empty")
    _G.C_UnitAuras.GetUnitAuras = origGetUnitAuras
    _G.C_UnitAuras.GetAuraDataByIndex = origGetAuraByIdx

    -- Case D: Self-healing buttonsByUnit when UNIT_AURA arrives for an unindexed party unit during combat
    wipe(F.buttonsByUnit)
    H.unitAuras["party1"] = {
        {
            auraInstanceID = 805,
            name = "Poison Bolt",
            icon = 136066,
            duration = 12,
            expirationTime = H.clock + 12,
            dispelName = "Poison",
            filters = { ["HARMFUL"] = true, ["HARMFUL|RAID_PLAYER_DISPELLABLE"] = true },
        },
    }
    H.fire("UNIT_AURA", "party1")
    assert(child.debuffIcons[1]:IsShown(), "dispatchUnitEvent self-heals buttonsByUnit during combat")
    eq(child.debuffIcons[1].icon._texture, 136066)

    -- Case E: UPDATE_SHAPESHIFT_FORM refreshes auras immediately during combat
    H.unitAuras["party1"] = {}
    H.fire("UPDATE_SHAPESHIFT_FORM")
    assert(not child.debuffIcons[1]:IsShown(), "UPDATE_SHAPESHIFT_FORM refreshes debuffs immediately")

    H.setCombat(false)
    assert(#H.errors == 0)
end

-- === 12. Innervate treated like Mark of the Wild / Thorns in Watched Raid Buffs ===
do
    -- Scenario A: Priest healer receiving Innervate from a Druid (even while already having MotW, Fort, Intellect)
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.units["player"] = { first = "Seraph", class = "PRIEST", role = "HEALER", hp = 95, maxHP = 100 }
        H.units["party1"] = { first = "Thalorin", class = "DRUID", role = "DAMAGER", hp = 90, maxHP = 100 }
        H.unitAuras["player"] = {
            {
                auraInstanceID = 901,
                name = "Mark of the Wild",
                icon = 136078,
                duration = 1800,
                expirationTime = H.clock + 1700,
                filters = { ["HELPFUL"] = true },
            },
            {
                auraInstanceID = 902,
                name = "Power Word: Fortitude",
                icon = 135987,
                duration = 1800,
                expirationTime = H.clock + 1700,
                filters = { ["HELPFUL"] = true, ["HELPFUL|RAID"] = true },
            },
            {
                auraInstanceID = 903,
                name = "Arcane Intellect",
                icon = 135932,
                duration = 1800,
                expirationTime = H.clock + 1700,
                filters = { ["HELPFUL"] = true },
            },
            {
                auraInstanceID = 904,
                name = "Innervate",
                icon = 136048,
                duration = 20,
                expirationTime = H.clock + 18,
                filters = { ["HELPFUL"] = true },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local child = H.spawnHeaderUnit(F.partyHeader, 1, "player")
    F:ApplyLayout()

    -- Innervate is enabled by default and shown in buffIcons (prioritized so it appears even with MotW/Fort/Int)
    eq(ns.db.vuhdeux.buffFlags.innervate, true, "Innervate watched by default")
    assert(child.buffIcons[1]:IsShown() and child.buffIcons[1].icon._texture == 136078, "MotW in buff slot 1")
    assert(child.buffIcons[2]:IsShown() and child.buffIcons[2].icon._texture == 136048, "Innervate in buff slot 2")
    assert(child.buffIcons[3]:IsShown() and child.buffIcons[3].icon._texture == 135987, "Fortitude in buff slot 3")
    assert(not child.hotIcons[1]:IsShown(), "Innervate from another player must not appear in HoTs")
    assert(not child.defIcons[1]:IsShown(), "Innervate must not appear in Defensives")

    -- Combat with hideBuffsInCombat == true (default):
    -- Long raid buffs (MotW, Fortitude, Intellect) hide in combat, while short combat buffs (Innervate) stay visible!
    H.setCombat(true)
    assert(child.buffIcons[1]:IsShown() and child.buffIcons[1].icon._texture == 136048, "Innervate stays visible during combat even when hideBuffsInCombat=true")
    assert(not child.buffIcons[2]:IsShown(), "Long raid buffs (MotW/Fort/Int) stay hidden during combat")

    -- Combat with hideBuffsInCombat == false: readable HELPFUL scan shows MotW, Innervate, and Fortitude
    -- even though HELPFUL|RAID on a Priest only returns Fortitude!
    ns.db.vuhdeux.hideBuffsInCombat = false
    F:RefreshAllAuras(true)
    assert(child.buffIcons[1]:IsShown() and child.buffIcons[1].icon._texture == 136078, "MotW shown in combat when hideBuffsInCombat=false")
    assert(child.buffIcons[2]:IsShown() and child.buffIcons[2].icon._texture == 136048, "Innervate shown in combat on healer when hideBuffsInCombat=false")

    -- Combat with secret aura names:
    -- When hideBuffsInCombat == false, falls back cleanly to HELPFUL|RAID without errors;
    -- when hideBuffsInCombat == true, does NOT leak long HELPFUL|RAID buffs.
    H.unitAuras["player"] = {
        {
            auraInstanceID = 905,
            name = H.secret("Power Word: Fortitude"),
            icon = 135987,
            duration = H.secret(1800),
            expirationTime = H.secret(H.clock + 1700),
            filters = { ["HELPFUL"] = true, ["HELPFUL|RAID"] = true },
        },
    }
    F:RefreshAllAuras(true)
    assert(child.buffIcons[1]:IsShown() and child.buffIcons[1].icon._texture == 135987, "secret combat buffs fall back cleanly to HELPFUL|RAID when hideBuffsInCombat=false")
    ns.db.vuhdeux.hideBuffsInCombat = true
    F:RefreshAllAuras(true)
    assert(not child.buffIcons[1]:IsShown(), "secret HELPFUL|RAID long buffs do not leak when hideBuffsInCombat=true")
    H.setCombat(false)

    -- Missing (OOC) mode must NOT spam a missing-Innervate reminder when a unit has MotW/Fort/Int/Kings
    H.unitAuras["player"] = {
        {
            auraInstanceID = 906,
            name = "Mark of the Wild",
            icon = 136078,
            duration = 1800,
            expirationTime = H.clock + 1700,
            filters = { ["HELPFUL"] = true },
        },
        {
            auraInstanceID = 907,
            name = "Power Word: Fortitude",
            icon = 135987,
            duration = 1800,
            expirationTime = H.clock + 1700,
            filters = { ["HELPFUL"] = true },
        },
        {
            auraInstanceID = 908,
            name = "Arcane Intellect",
            icon = 135932,
            duration = 1800,
            expirationTime = H.clock + 1700,
            filters = { ["HELPFUL"] = true },
        },
        {
            auraInstanceID = 909,
            name = "Blessing of Kings",
            icon = 135995,
            duration = 600,
            expirationTime = H.clock + 550,
            filters = { ["HELPFUL"] = true },
        },
    }
    ns.db.vuhdeux.buffDisplayMode = "missing"
    F:RefreshAllAuras(false)
    assert(not child.buffIcons[1]:IsShown(), "Innervate does not trigger a missing-buff reminder in Missing (OOC) mode")

    -- Toggle Innervate off in Settings -> Watched Raid Buffs hides it in active mode
    ns.db.vuhdeux.buffDisplayMode = "active"
    H.unitAuras["player"] = {
        {
            auraInstanceID = 910,
            name = "Innervate",
            icon = 136048,
            duration = 20,
            expirationTime = H.clock + 18,
            filters = { ["HELPFUL"] = true },
        },
    }
    F:RefreshAllAuras(false)
    assert(child.buffIcons[1]:IsShown() and child.buffIcons[1].icon._texture == 136048, "Innervate shown when enabled")

    ns.SettingsUI:Show("vuhdeux", "hots_buffs")
    local buffPanel = ns.VuhDeux.SettingsUI._buffPanel
    local innervateRow
    for _, r in ipairs(buffPanel.rows) do
        if r:IsShown() and r.label:GetText() == "Innervate" then innervateRow = r end
    end
    assert(innervateRow and innervateRow.cb:GetChecked(), "Innervate row shown and checked in Settings")
    innervateRow.cb:SetChecked(false)
    innervateRow.cb:GetScript("OnClick")(innervateRow.cb)
    eq(ns.db.vuhdeux.buffFlags.innervate, false)
    assert(not child.buffIcons[1]:IsShown(), "unchecking Innervate hides it from buffIcons")
    ns.SettingsUI:Hide()
    assert(#H.errors == 0)

    -- Scenario B: Druid casting Innervate on healer — excluded from HoTs, shown in Buffs, included in onlyCastableBuffs
    local nsDruid = H.load(nil, function()
        H.groupSize = 5
        H.units["player"] = { first = "Thalorin", class = "DRUID" }
        H.units["party1"] = { first = "Seraph", class = "PRIEST", role = "HEALER", hp = 95, maxHP = 100 }
        H.spellBookTabs = {
            {
                name = "Restoration",
                offset = 0,
                items = {
                    { name = "Mark of the Wild", subName = "Rank 7", spellID = 9885, icon = 136078 },
                    { name = "Thorns", subName = "Rank 6", spellID = 9910, icon = 136104 },
                    { name = "Innervate", subName = "", spellID = 29166, icon = 136048 },
                },
            },
        }
        H.unitAuras["party1"] = {
            {
                auraInstanceID = 920,
                name = "Innervate",
                icon = 136048,
                duration = 20,
                expirationTime = H.clock + 19,
                filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local FD = nsDruid.VuhDeux.Frames
    local healerBtn = H.spawnHeaderUnit(FD.partyHeader, 1, "party1")
    FD:ApplyLayout()

    assert(not healerBtn.hotIcons[1]:IsShown(), "Druid's own Innervate must appear in Buffs, NOT HoTs")
    assert(healerBtn.buffIcons[1]:IsShown() and healerBtn.buffIcons[1].icon._texture == 136048, "Druid sees Innervate in Buffs on healer")

    nsDruid.db.vuhdeux.onlyCastableBuffs = true
    nsDruid.VuhDeux.Spells.EnableCastableBuffFlags(nsDruid.db.vuhdeux)
    local druidWatched = nsDruid.VuhDeux.Spells.GetWatchedBuffGroups(nsDruid.db.vuhdeux)
    eq(#druidWatched, 3, "Druid with Innervate learned watches MotW, Innervate, and Thorns")
    eq(druidWatched[1].key, "motw")
    eq(druidWatched[2].key, "innervate")
    eq(druidWatched[3].key, "thorns")
    assert(#H.errors == 0)

    -- Scenario C: WoW Forever short combat buffs across classes (Freedom, Power Infusion, Fear Ward,
    -- Divine Intervention, Mana Tide, Soulstone), defIcon offset, PW:S HoT preservation, and Forever-only cleanup
    local nsF = H.load(nil, function()
        H.groupSize = 5
        H.units["player"] = { first = "Seraph", class = "PRIEST", role = "HEALER", hp = 95, maxHP = 100 }
        H.units["party1"] = { first = "Thorin", class = "WARRIOR", role = "TANK", hp = 80, maxHP = 100 }
        H.unitAuras["party1"] = {
            {
                auraInstanceID = 930,
                name = "Shield Wall",
                icon = 132362,
                duration = 10,
                expirationTime = H.clock + 8,
                filters = { ["HELPFUL"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true },
            },
            {
                auraInstanceID = 931,
                name = "Blessing of Freedom",
                icon = 135968,
                duration = 14,
                expirationTime = H.clock + 12,
                filters = { ["HELPFUL"] = true },
            },
            {
                auraInstanceID = 932,
                name = "Fear Ward",
                icon = 135903,
                duration = 600,
                expirationTime = H.clock + 500,
                filters = { ["HELPFUL"] = true },
            },
            {
                auraInstanceID = 933,
                name = "Power Word: Shield",
                icon = 135940,
                duration = 30,
                expirationTime = H.clock + 25,
                filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = true },
            },
            {
                auraInstanceID = 934,
                name = "Soulstone Resurrection",
                icon = 136210,
                duration = 1800,
                expirationTime = H.clock + 1500,
                filters = { ["HELPFUL"] = true },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local FF = nsF.VuhDeux.Frames
    local SpF = nsF.VuhDeux.Spells
    local tankBtn = H.spawnHeaderUnit(FF.partyHeader, 1, "party1")
    FF:ApplyLayout()

    -- Out of combat: Shield Wall in defIcons[1], Freedom/Fear Ward/Soulstone in buffIcons (shifted right past defIcons!),
    -- and Priest's own Power Word: Shield stays in hotIcons because buffFlags.pws defaults to false!
    assert(tankBtn.defIcons[1]:IsShown() and tankBtn.defIcons[1].icon._texture == 132362, "Shield Wall in defIcons[1]")
    assert(tankBtn.buffIcons[1]:IsShown() and tankBtn.buffIcons[1].icon._texture == 135968, "Blessing of Freedom in buffIcons[1]")
    assert(tankBtn.buffIcons[2]:IsShown() and tankBtn.buffIcons[2].icon._texture == 135903, "Fear Ward in buffIcons[2]")
    assert(tankBtn.buffIcons[3]:IsShown() and tankBtn.buffIcons[3].icon._texture == 136210, "Soulstone in buffIcons[3]")
    assert(tankBtn.buffIcons[1]._points[1].x > 22, "buffIcons shifted right so it never overlaps active defIcons")
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 135940, "Priest PW:S stays in HoTs when buffFlags.pws=false")

    -- In combat (hideBuffsInCombat == true): Freedom and Fear Ward stay visible; Soulstone hides!
    H.setCombat(true)
    assert(tankBtn.buffIcons[1]:IsShown() and tankBtn.buffIcons[1].icon._texture == 135968, "Blessing of Freedom stays visible in combat")
    assert(tankBtn.buffIcons[2]:IsShown() and tankBtn.buffIcons[2].icon._texture == 135903, "Fear Ward stays visible in combat")
    assert(not tankBtn.buffIcons[3]:IsShown(), "Soulstone hides in combat when hideBuffsInCombat=true")

    -- Power Infusion, Divine Intervention, Mana Tide Totem all stay visible in combat
    H.unitAuras["party1"] = {
        { auraInstanceID = 935, name = "Power Infusion", icon = 135939, duration = 15, expirationTime = H.clock + 12, filters = { ["HELPFUL"] = true } },
        { auraInstanceID = 936, name = "Divine Intervention", icon = 136107, duration = 180, expirationTime = H.clock + 170, filters = { ["HELPFUL"] = true } },
        { auraInstanceID = 937, name = "Mana Tide Totem", icon = 135861, duration = 12, expirationTime = H.clock + 10, filters = { ["HELPFUL"] = true } },
    }
    FF:RefreshAllAuras(true)
    eq(tankBtn.buffIcons[1]._points[1].x, 2, "buffIcons resets to x=2 when defIcons clears")
    assert(tankBtn.buffIcons[1]:IsShown() and tankBtn.buffIcons[1].icon._texture == 136107, "Divine Intervention shown in combat")
    assert(tankBtn.buffIcons[2]:IsShown() and tankBtn.buffIcons[2].icon._texture == 135939, "Power Infusion shown in combat")
    assert(tankBtn.buffIcons[3]:IsShown() and tankBtn.buffIcons[3].icon._texture == 135861, "Mana Tide Totem shown in combat")

    -- Optional default-off combat buffs (Recklessness, Death Wish) stay hidden unless toggled on
    H.unitAuras["party1"] = {
        { auraInstanceID = 938, name = "Recklessness", icon = 132110, duration = 15, expirationTime = H.clock + 14, filters = { ["HELPFUL"] = true } },
        { auraInstanceID = 939, name = "Death Wish", icon = 136147, duration = 30, expirationTime = H.clock + 25, filters = { ["HELPFUL"] = true } },
    }
    FF:RefreshAllAuras(true)
    assert(not tankBtn.buffIcons[1]:IsShown(), "Recklessness/Death Wish off by default")
    nsF.db.vuhdeux.buffFlags.recklessness = true
    nsF.db.vuhdeux.buffFlags.death_wish = true
    FF:RefreshAllAuras(true)
    assert(tankBtn.buffIcons[1]:IsShown() and tankBtn.buffIcons[1].icon._texture == 132110, "Recklessness shown in combat when enabled")
    assert(tankBtn.buffIcons[2]:IsShown() and tankBtn.buffIcons[2].icon._texture == 136147, "Death Wish shown in combat when enabled")
    H.setCombat(false)

    -- Warlock onlyCastableBuffs matches Soulstone Resurrection via Create Soulstone spell
    local nsLock = H.load(nil, function()
        H.units["player"] = { first = "Nyx", class = "WARLOCK" }
        H.spellBookTabs = {
            {
                name = "Demonology",
                offset = 0,
                items = {
                    { name = "Create Soulstone (Major)", subName = "", spellID = 20757, icon = 136210 },
                },
            },
        }
    end, nil, { "MansaberTools_VuhDeux" })
    nsLock.db.vuhdeux.onlyCastableBuffs = true
    local lockWatched = nsLock.VuhDeux.Spells.GetWatchedBuffGroups(nsLock.db.vuhdeux)
    eq(#lockWatched, 1, "Warlock with Create Soulstone watches Soulstone Resurrection")
    eq(lockWatched[1].key, "soulstone")

    -- Non-Forever spells cleaned out from defensives catalog
    assert(SpF.ClassifyDefensiveName("Blessing of Protection") == "external")
    assert(SpF.ClassifyDefensiveName("Blessing of Sacrifice") == "external")
    assert(SpF.ClassifyDefensiveName("Ironbark") == nil, "non-Forever Ironbark removed")
    assert(SpF.ClassifyDefensiveName("Pain Suppression") == nil, "non-Forever Pain Suppression removed")
    assert(SpF.ClassifyDefensiveName("Hand of Protection") == nil, "non-Forever Hand alias removed")
    assert(SpF.ClassifyDefensiveName("Life Cocoon") == nil, "non-Forever Life Cocoon removed")
    assert(#H.errors == 0)
end

-- === 14. In-combat HoT fallback (Renew omitted by Forever RAID_IN_COMBAT) & short custom buffs ===
do
    local ns = H.load(nil, function()
        H.groupSize = 2
        H.units["player"] = { first = "Lyra", class = "PRIEST", hp = 100, maxHP = 100 }
        H.units["party1"] = { first = "Thorin", class = "WARRIOR", role = "TANK", hp = 85, maxHP = 100 }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local tankBtn = H.spawnHeaderUnit(F.partyHeader, 1, "party1")

    -- 1. Renew omitted by HELPFUL|PLAYER|RAID_IN_COMBAT still stays visible in combat via HELPFUL|PLAYER fallback,
    --    while Fortitude and Shadowform remain excluded.
    H.unitAuras["party1"] = {
        { auraInstanceID = 961, name = "Renew", icon = 135953, duration = 15, expirationTime = H.clock + 12,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 962, name = "Power Word: Fortitude", icon = 135987, duration = 1800, expirationTime = H.clock + 1700,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 963, name = "Shadowform", icon = 136200, duration = 0, expirationTime = 0,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
    }
    ns.db.vuhdeux.hideBuffsInCombat = true
    H.setCombat(true)
    F:RefreshAllAuras(true)
    assert(tankBtn.hotIcons[1]:IsShown(), "Renew must stay visible in combat even when RAID_IN_COMBAT omits it")
    eq(tankBtn.hotIcons[1].icon._texture, 135953)
    assert(not tankBtn.hotIcons[2]:IsShown(), "Fortitude and Shadowform must NOT leak into combat HoTs")

    -- 2. Pre-combat long buff (id=973) memoized OOC stays excluded when secret in combat,
    --    while Renew with secret duration stays visible and Rejuvenation is not duplicated.
    H.setCombat(false)
    H.unitAuras["party1"] = {
        { auraInstanceID = 973, name = "Power Word: Fortitude", icon = 135987, duration = 1800, expirationTime = H.clock + 1750,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
    }
    F:RefreshAllAuras(false)
    assert(not tankBtn.hotIcons[1]:IsShown(), "Fortitude excluded OOC and memoized as non-HoT")

    H.setCombat(true)
    H.unitAuras["party1"] = {
        { auraInstanceID = 970, name = "Rejuvenation", icon = 136081, duration = H.secret(12), expirationTime = H.secret(H.clock + 10),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = true } },
        { auraInstanceID = 971, name = "Renew", icon = 135953, duration = H.secret(15), expirationTime = H.secret(H.clock + 14),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 972, name = "Inner Fire", icon = 135926, duration = H.secret(600), expirationTime = H.secret(H.clock + 500),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 973, name = H.secret("Power Word: Fortitude"), icon = 135987, duration = H.secret(1800), expirationTime = H.secret(H.clock + 1700),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
    }
    F:RefreshAllAuras(true)
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 136081, "Rejuvenation shown once from RAID_IN_COMBAT")
    assert(tankBtn.hotIcons[2]:IsShown() and tankBtn.hotIcons[2].icon._texture == 135953, "Renew with secret duration shown from fallback")
    assert(not tankBtn.hotIcons[3]:IsShown(), "No duplicate Rejuvenation and no Inner Fire / memoized Fortitude leak")

    -- 3. Custom watched Renew (cast by another Priest) stays visible in combat while long custom buffs hide.
    ns.db.vuhdeux.customBuffs = "Renew, Elixir of the Mongoose"
    H.unitAuras["party1"] = {
        { auraInstanceID = 981, name = "Renew", icon = 135953, duration = H.secret(15), expirationTime = H.secret(H.clock + 12),
            filters = { ["HELPFUL"] = true } },
        { auraInstanceID = 982, name = "Elixir of the Mongoose", icon = 134812, duration = 3600, expirationTime = H.clock + 3500,
            filters = { ["HELPFUL"] = true } },
    }
    F:RefreshAllAuras(true)
    assert(tankBtn.buffIcons[1]:IsShown() and tankBtn.buffIcons[1].icon._texture == 135953, "Custom watched Renew stays visible in combat")
    assert(not tankBtn.buffIcons[2]:IsShown(), "Long custom buff hides in combat when hideBuffsInCombat is on")
    -- 4. Paladin Seals (30s self-buffs) must never appear in the HoTs row out of combat or in combat.
    H.unitAuras["party1"] = {
        { auraInstanceID = 991, name = "Seal of Righteousness", icon = 132325, duration = 30, expirationTime = H.clock + 28,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = true } },
        { auraInstanceID = 992, name = "Seal of Command", icon = 132347, duration = 30, expirationTime = H.clock + 25,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 993, name = "Seal of the Crusader", icon = 135924, duration = 30, expirationTime = H.clock + 20,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 994, name = "Seal of Wisdom", icon = 135960, duration = 30, expirationTime = H.clock + 22,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
    }
    H.setCombat(false)
    F:RefreshAllAuras(false)
    assert(not tankBtn.hotIcons[1]:IsShown(), "Paladin Seals must NOT appear in HoTs out of combat")
    H.setCombat(true)
    F:RefreshAllAuras(true)
    assert(not tankBtn.hotIcons[1]:IsShown(), "Paladin Seals must NOT appear in HoTs in combat")
    H.setCombat(false)
    assert(#H.errors == 0)
end

-- === 15. Player incoming heal bar + lighter-green overheal shading (non-secret, secret combat, fallback & preview) ===
do
    local ns = H.load(nil, function()
        H.groupSize = 5
        H.units["party1"] = {
            first = "Thorin", last = "Stone", class = "WARRIOR", role = "TANK",
            hp = 50, maxHP = 100, myIncHeal = 25, otherIncHeal = 40,
        }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local UF = ns.VuhDeux.UnitFrame
    local tankBtn = H.spawnHeaderUnit(F.partyHeader, 1, "party1")
    F:ApplyLayout()

    local normCol = UF.HEAL_COLOR_NORMAL
    local overCol = UF.HEAL_COLOR_OVERHEAL
    assert(overCol[2] > normCol[2] and overCol[1] > normCol[1] and overCol[3] > normCol[3],
        "overheal shade must be a noticeably lighter green than normal heal shade")
    eq(tankBtn.healthBar._clipsChildren, true, "healthBar clips incoming heal bars inside frame bounds")
    eq(tankBtn.healPred._points[1].relTo, tankBtn.healthBar:GetStatusBarTexture(), "healPred anchors to healthBar fill edge")
    eq(tankBtn.healPred._points[1].relPoint, "TOPRIGHT")

    -- 1. Non-secret heal that fits (50 + 25 = 75 <= 100): normal green, even when another healer casts 40.
    assert(tankBtn.healPred:IsShown(), "your incoming heal bar shown")
    eq(tankBtn.healPred:GetValue(), 25, "shows exact amount your heal will put on target")
    eq(tankBtn.healPred._barColor[1], normCol[1])
    eq(tankBtn.healPred._barColor[2], normCol[2])
    eq(tankBtn.healPred._barColor[3], normCol[3])
    eq(tankBtn._isOverhealing, false)
    assert(not tankBtn.healPredOverheal:IsShown(), "overheal layer hidden when your heal does not overheal")
    assert(not tankBtn.healPredOverhealEdge:IsShown(), "overheal edge hidden when not overhealing")

    -- 2. Exact heal (50 + 50 == 100): still not an overheal.
    H.units["party1"].myIncHeal = 50
    H.fire("UNIT_HEAL_PREDICTION", "party1")
    assert(tankBtn.healPred:IsShown())
    eq(tankBtn.healPred:GetValue(), 50)
    eq(tankBtn._isOverhealing, false)
    eq(tankBtn.healPred._barColor[2], normCol[2], "exact fill stays normal green")

    -- 3. Overhealing (80 + 35 = 115 > 100): clamped to missing 20 HP and turns lighter green!
    H.units["party1"].hp = 80
    H.units["party1"].myIncHeal = 35
    H.fire("UNIT_HEALTH", "party1")
    assert(tankBtn.healPred:IsShown())
    eq(tankBtn.healPred:GetValue(), 20, "clamped to remaining 20 missing HP")
    eq(tankBtn._isOverhealing, true)
    eq(tankBtn.healPred._barColor[1], overCol[1])
    eq(tankBtn.healPred._barColor[2], overCol[2])
    eq(tankBtn.healPred._barColor[3], overCol[3])
    assert(tankBtn.healPredOverheal:IsShown() and tankBtn.healPredOverheal:GetAlpha() == 1,
        "overheal layer active in lighter green")
    assert(not tankBtn.healPredOverhealEdge:IsShown(), "no extra edge strip needed when 20% missing gap is wide")

    -- 4. Mid-cast damage drops HP to 60 (60 + 35 = 95 <= 100): dynamically switches back to normal green!
    H.units["party1"].hp = 60
    H.fire("UNIT_HEALTH", "party1")
    eq(tankBtn.healPred:GetValue(), 35)
    eq(tankBtn._isOverhealing, false)
    eq(tankBtn.healPred._barColor[2], normCol[2], "switches back to normal green when target takes damage")

    -- 5. Full-HP overheal (100 + 35 > 100): shows lighter-green right-edge strip so overheal is still visible.
    H.units["party1"].hp = 100
    H.units["party1"].myIncHeal = 35
    H.fire("UNIT_HEALTH", "party1")
    eq(tankBtn._isOverhealing, true)
    assert(not tankBtn.healPred:IsShown(), "no missing HP gap at 100% HP")
    assert(tankBtn.healPredOverhealEdge:IsShown() and tankBtn.healPredOverhealEdge:GetAlpha() == 1,
        "full-HP overheal shows lighter-green right-edge indicator")

    -- 6. Cast cancelled / finished via UNIT_SPELLCAST_STOP on player (with another healer still casting): hides cleanly.
    H.units["party1"].myIncHeal = 0
    H.units["party1"].otherIncHeal = 60
    H.fire("UNIT_SPELLCAST_STOP", "player")
    assert(not tankBtn.healPred:IsShown(), "hidden when you are not healing")
    assert(not tankBtn.healPredOverheal:IsShown())
    assert(not tankBtn.healPredOverhealEdge:IsShown(), "other healer must not light up your overheal bar")

    -- 7. Disabled via showHealPrediction = false or dead unit: stays hidden.
    H.units["party1"].hp = 50
    H.units["party1"].myIncHeal = 30
    ns.db.vuhdeux.showHealPrediction = false
    H.fire("UNIT_HEAL_PREDICTION", "party1")
    assert(not tankBtn.healPred:IsShown(), "hidden when showHealPrediction is off")
    ns.db.vuhdeux.showHealPrediction = true
    H.units["party1"].dead = true
    H.fire("UNIT_HEALTH", "party1")
    assert(not tankBtn.healPred:IsShown(), "hidden when target is dead")
    H.units["party1"].dead = false

    -- 8. Combat secret values WITH UnitHealPredictionCalculator (Forever 16001 / Midnight 12.0).
    H.setCombat(true)
    H.units["party1"].hp = H.secret(50)
    H.units["party1"].maxHP = H.secret(100)
    H.units["party1"].myIncHeal = H.secret(25)
    H.units["party1"].otherIncHeal = H.secret(0)
    H.fire("UNIT_HEAL_PREDICTION", "party1")
    assert(#H.errors == 0, "zero Lua errors on secret incoming heal (normal)")
    assert(tankBtn.healPred:IsShown(), "secret incoming heal bar renders via C-side StatusBar")
    eq(tankBtn.healPredOverheal._alphaFromBool, true, "overheal alpha driven via secret-safe SetAlphaFromBoolean")
    eq(tankBtn.healPredOverheal:GetAlpha(), 0, "non-overhealing secret heal keeps overheal alpha at 0")

    H.units["party1"].hp = H.secret(80)
    H.units["party1"].myIncHeal = H.secret(35)
    H.fire("UNIT_HEALTH", "party1")
    assert(#H.errors == 0, "zero Lua errors on secret overheal")
    assert(tankBtn.healPred:IsShown())
    assert(tankBtn.healPredOverheal:IsShown())
    eq(tankBtn.healPredOverheal:GetAlpha(), 1, "overhealing secret heal turns lighter green (alpha 1)")
    eq(tankBtn.healPredOverhealEdge:GetAlpha(), 1, "overheal edge active on secret overheal")

    -- 9. Combat secret fallback WITHOUT UnitHealPredictionCalculator: still renders green bar with zero errors.
    local savedCreateCalc = _G.CreateUnitHealPredictionCalculator
    _G.CreateUnitHealPredictionCalculator = nil
    UF:ResetHealPredictionCalculator()
    H.fire("UNIT_HEAL_PREDICTION", "party1")
    assert(#H.errors == 0, "zero Lua errors when calculator API is absent in combat")
    assert(tankBtn.healPred:IsShown(), "fallback StatusBar still renders secret player heal")
    assert(not tankBtn.healPredOverheal:IsShown())
    _G.CreateUnitHealPredictionCalculator = savedCreateCalc
    UF:ResetHealPredictionCalculator()
    H.setCombat(false)

    -- 10. Preview mode displays both normal green (Thorin) and lighter green overheal (Vex), and respects toggle.
    assert(F:SetPreview(true, 5))
    local p1 = F.previewButtons[1] -- Thorin: 72% HP + 18% heal = 90% (normal green)
    local p2 = F.previewButtons[2] -- Lyra: no heal
    local p4 = F.previewButtons[4] -- Vex: 83% HP + 25% heal = 108% (lighter green overheal)
    assert(p1.healPred:IsShown() and p1._isOverhealing == false, "preview shows normal green heal on Thorin")
    eq(p1.healPred:GetValue(), 18)
    eq(p1.healPred._barColor[2], normCol[2])
    assert(not p2.healPred:IsShown(), "preview hides heal bar when sample has no incoming heal")
    assert(p4.healPred:IsShown() and p4._isOverhealing == true, "preview shows lighter-green overheal on Vex")
    eq(p4.healPred:GetValue(), 17)
    eq(p4.healPred._barColor[2], overCol[2])

    ns.db.vuhdeux.showHealPrediction = false
    F:RenderPreview()
    assert(not p1.healPred:IsShown() and not p4.healPred:IsShown(), "disabling showHealPrediction hides preview bars")
    ns.db.vuhdeux.showHealPrediction = true
    F:SetPreview(false)
    assert(#H.errors == 0)
end

-- === 16. Secret combat Renew & Power Word: Shield (pre-combat & mid-combat casts) + Priest Weakened Soul ===
do
    local ns = H.load(nil, function()
        H.groupSize = 2
        H.units["player"] = { first = "Seraph", class = "PRIEST", guid = "Player-1-0001", hp = 100, maxHP = 100 }
        H.units["party1"] = { first = "Thorin", class = "WARRIOR", guid = "Player-1-0002", role = "TANK", hp = 80, maxHP = 100 }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local selfBtn = H.spawnHeaderUnit(F.partyHeader, 1, "player")
    local tankBtn = H.spawnHeaderUnit(F.partyHeader, 2, "party1")
    F:ApplyLayout()

    -- 1. Out of combat: Priest buffs self & tank with Fortitude, Inner Fire, Shadowform, Renew, PW:S, and tank gets Weakened Soul.
    H.unitAuras["player"] = {
        { auraInstanceID = 1001, name = "Power Word: Fortitude", icon = 135987, duration = 1800, expirationTime = H.clock + 1790,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1002, name = "Inner Fire", icon = 135926, duration = 600, expirationTime = H.clock + 590,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1003, name = "Shadowform", icon = 136200, duration = 0, expirationTime = 0,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1004, name = "Renew", icon = 135953, duration = 15, expirationTime = H.clock + 14,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1005, name = "Power Word: Shield", icon = 135940, duration = 30, expirationTime = H.clock + 28,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1006, name = "Weakened Soul", icon = 135871, duration = 15, expirationTime = H.clock + 13,
            filters = { ["HARMFUL"] = true, ["HARMFUL|PLAYER"] = true } },
    }
    H.unitAuras["party1"] = {
        { auraInstanceID = 2001, name = "Power Word: Fortitude", icon = 135987, duration = 1800, expirationTime = H.clock + 1790,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 2002, name = "Renew", icon = 135953, duration = 15, expirationTime = H.clock + 14,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        -- Weakened Soul cast by ANOTHER priest (only in HARMFUL, not HARMFUL|PLAYER)
        { auraInstanceID = 2003, name = "Weakened Soul", icon = 135871, duration = 15, expirationTime = H.clock + 12,
            filters = { ["HARMFUL"] = true } },
    }
    F:RefreshAllAuras(false)

    -- OOC: Renew & PW:S show on self (Fort/Inner Fire/Shadowform excluded); Renew shows on tank; Weakened Soul shows on both without dispel tint.
    assert(selfBtn.hotIcons[1]:IsShown() and selfBtn.hotIcons[1].icon._texture == 135953, "Renew shown on self OOC")
    assert(selfBtn.hotIcons[2]:IsShown() and selfBtn.hotIcons[2].icon._texture == 135940, "PW:S shown on self OOC")
    assert(not selfBtn.hotIcons[3]:IsShown(), "Fortitude, Inner Fire, Shadowform excluded OOC")
    assert(selfBtn.debuffIcons[1]:IsShown() and selfBtn.debuffIcons[1].icon._texture == 135871, "Priest sees own Weakened Soul OOC in dispellable mode")
    assert(not selfBtn.dispelTint:IsShown(), "Weakened Soul must NOT trigger dispel highlight")
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 135953, "Renew shown on tank OOC")
    assert(tankBtn.debuffIcons[1]:IsShown() and tankBtn.debuffIcons[1].icon._texture == 135871, "Priest sees another priest's Weakened Soul OOC")
    assert(not tankBtn.dispelTint:IsShown(), "Weakened Soul must NOT trigger dispel highlight on tank")

    -- 2. Priest enters combat (Forever 16001: all combat aura names & durations turn SECRET, and RAID_IN_COMBAT omits Renew & PW:S).
    H.auraDurations["player"] = { [1004] = { _opaque = "dur_renew_self" }, [1005] = { _opaque = "dur_pws_self" }, [1006] = { _opaque = "dur_ws_self" } }
    H.auraDurations["party1"] = { [2002] = { _opaque = "dur_renew_tank" }, [2003] = { _opaque = "dur_ws_tank" } }
    H.unitAuras["player"] = {
        { auraInstanceID = 1001, name = H.secret("Power Word: Fortitude"), icon = 135987, duration = H.secret(1800), expirationTime = H.secret(H.clock + 1790),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1002, name = H.secret("Inner Fire"), icon = 135926, duration = H.secret(600), expirationTime = H.secret(H.clock + 590),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1003, name = H.secret("Shadowform"), icon = 136200, duration = H.secret(0), expirationTime = H.secret(0),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1004, name = H.secret("Renew"), icon = 135953, duration = H.secret(15), expirationTime = H.secret(H.clock + 14),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1005, name = H.secret("Power Word: Shield"), icon = 135940, duration = H.secret(30), expirationTime = H.secret(H.clock + 28),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1006, name = H.secret("Weakened Soul"), icon = 135871, duration = H.secret(15), expirationTime = H.secret(H.clock + 13),
            filters = { ["HARMFUL"] = true, ["HARMFUL|PLAYER"] = true } },
    }
    H.unitAuras["party1"] = {
        { auraInstanceID = 2001, name = H.secret("Power Word: Fortitude"), icon = 135987, duration = H.secret(1800), expirationTime = H.secret(H.clock + 1790),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 2002, name = H.secret("Renew"), icon = 135953, duration = H.secret(15), expirationTime = H.secret(H.clock + 14),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 2003, name = H.secret("Weakened Soul"), icon = 135871, duration = H.secret(15), expirationTime = H.secret(H.clock + 12),
            filters = { ["HARMFUL"] = true } },
    }
    H.setCombat(true)
    assert(selfBtn.hotIcons[1]:IsShown() and selfBtn.hotIcons[1].icon._texture == 135953, "Pre-combat Renew MUST NOT disappear on combat entry")
    assert(selfBtn.hotIcons[2]:IsShown() and selfBtn.hotIcons[2].icon._texture == 135940, "Pre-combat PW:S MUST NOT disappear on combat entry")
    assert(not selfBtn.hotIcons[3]:IsShown(), "Fortitude/Inner Fire/Shadowform stay excluded when secret in combat")
    assert(selfBtn.debuffIcons[1]:IsShown() and selfBtn.debuffIcons[1].icon._texture == 135871, "Weakened Soul stays visible on self in combat")
    assert(not selfBtn.dispelTint:IsShown())
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 135953, "Pre-combat Renew stays visible on tank in combat")
    assert(tankBtn.debuffIcons[1]:IsShown() and tankBtn.debuffIcons[1].icon._texture == 135871, "Memoized Weakened Soul from another priest stays visible in combat")

    -- 3. Priest is mid-combat and casts fresh Renew + Power Word: Shield on tank (brand-new secret auraInstanceIDs + secret spellIDs).
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-renew", H.secret(25315))
    H.auraDurations["party1"][2010] = { _opaque = "dur_new_renew" }
    H.auraDurations["party1"][2011] = { _opaque = "dur_new_pws" }
    H.auraDurations["party1"][2012] = { _opaque = "dur_new_ws" }
    H.unitAuras["party1"] = {
        { auraInstanceID = 2001, name = H.secret("Power Word: Fortitude"), icon = 135987, duration = H.secret(1800), expirationTime = H.secret(H.clock + 1750),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 2010, name = H.secret("Renew"), icon = 135953, duration = H.secret(15), expirationTime = H.secret(H.clock + 15),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 2011, name = H.secret("Power Word: Shield"), icon = 135940, duration = H.secret(30), expirationTime = H.secret(H.clock + 30),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 2012, name = H.secret("Weakened Soul"), icon = 135871, duration = H.secret(15), expirationTime = H.secret(H.clock + 15),
            filters = { ["HARMFUL"] = true, ["HARMFUL|PLAYER"] = true } },
    }
    H.fire("UNIT_AURA", "party1")
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 135953, "Mid-combat cast Renew appears immediately even when secret")
    assert(tankBtn.hotIcons[2]:IsShown() and tankBtn.hotIcons[2].icon._texture == 135940, "Mid-combat cast PW:S appears immediately even when secret")
    assert(not tankBtn.hotIcons[3]:IsShown(), "Fortitude stays excluded alongside mid-combat Renew & PW:S")
    assert(tankBtn.debuffIcons[1]:IsShown() and tankBtn.debuffIcons[1].icon._texture == 135871, "Mid-combat Weakened Soul appears immediately via HARMFUL|PLAYER")
    assert(tankBtn.debuffIcons[1].cooldown._cdObj ~= nil, "Weakened Soul uses DurationObject countdown wheel in combat")
    assert(not tankBtn.dispelTint:IsShown(), "Mid-combat Weakened Soul does not trigger dispel tint")

    -- 4. Mid-combat Inner Fire recast (readable spellID) does NOT leak into HoTs, and a subsequent secret Renew still appears.
    local origGetSpellInfo = _G.GetSpellInfo
    _G.GetSpellInfo = function(sid)
        if sid == 10952 then return "Inner Fire" end
        return origGetSpellInfo and origGetSpellInfo(sid)
    end
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-if", 10952)
    H.unitAuras["player"] = {
        { auraInstanceID = 1001, name = H.secret("Power Word: Fortitude"), icon = 135987, duration = H.secret(1800), expirationTime = H.secret(H.clock + 1700),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 1020, name = H.secret("Inner Fire"), icon = 135926, duration = H.secret(600), expirationTime = H.secret(H.clock + 600),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
    }
    H.fire("UNIT_AURA", "player")
    assert(not selfBtn.hotIcons[1]:IsShown(), "Mid-combat recast Inner Fire classified non-HoT via spellcast and excluded")

    -- Subsequent secret Renew cast clears stale non-HoT cast classification and appears immediately.
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-renew-2", H.secret(25315))
    H.unitAuras["player"][#H.unitAuras["player"] + 1] = {
        auraInstanceID = 1021, name = H.secret("Renew"), icon = 135953, duration = H.secret(15), expirationTime = H.secret(H.clock + 15),
        filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true },
    }
    H.fire("UNIT_AURA", "player")
    assert(selfBtn.hotIcons[1]:IsShown() and selfBtn.hotIcons[1].icon._texture == 135953, "Secret Renew after Inner Fire appears immediately")
    assert(not selfBtn.hotIcons[2]:IsShown(), "Inner Fire stays excluded")
    _G.GetSpellInfo = origGetSpellInfo

    -- 5. Paladin casting a fully-secret Seal mid-combat does NOT leak into HoTs, and non-Priests do NOT show Weakened Soul in dispellable mode.
    H.units["player"] = { first = "Bram", class = "PALADIN", guid = "Player-1-0003", hp = 100, maxHP = 100 }
    ns.VuhDeux.Auras.ResetMemo()
    H.unitAuras["player"] = {
        { auraInstanceID = 3001, name = H.secret("Seal of Righteousness"), icon = 132325, duration = H.secret(30), expirationTime = H.secret(H.clock + 30),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 3002, name = "Weakened Soul", icon = 135871, duration = 15, expirationTime = H.clock + 14,
            filters = { ["HARMFUL"] = true } },
    }
    H.fire("UNIT_AURA", "player")
    assert(not selfBtn.hotIcons[1]:IsShown(), "Fully-secret Paladin Seal cast mid-combat must NOT leak into HoTs")
    assert(not selfBtn.debuffIcons[1]:IsShown(), "Non-Priest must NOT show Weakened Soul in dispellable debuff mode")

    H.setCombat(false)
    assert(#H.errors == 0)
end

-- === 17. Forever 16001 over-broad BIG_DEFENSIVE/EXTERNAL_DEFENSIVE filters & secret UnitGUID must NOT hide Druid/Priest HoTs ===
do
    local ns = H.load(nil, function()
        H.groupSize = 2
        H.units["player"] = { first = "Malfurion", class = "DRUID", guid = "Player-2-0001", hp = 100, maxHP = 100 }
        H.units["party1"] = { first = "Thorin", class = "WARRIOR", guid = "Player-2-0002", role = "TANK", hp = 85, maxHP = 100 }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local selfBtn = H.spawnHeaderUnit(F.partyHeader, 1, "player")
    local tankBtn = H.spawnHeaderUnit(F.partyHeader, 2, "party1")
    F:ApplyLayout()

    -- 1. OOC: Druid buffs Mark of the Wild and casts pre-combat Rejuvenation on tank.
    H.unitAuras["party1"] = {
        { auraInstanceID = 4001, name = "Mark of the Wild", icon = 136078, duration = 1800, expirationTime = H.clock + 1790,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true } },
        { auraInstanceID = 4002, name = "Rejuvenation", icon = 136081, duration = 12, expirationTime = H.clock + 11,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true } },
    }
    F:RefreshAllAuras(false)
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 136081, "OOC Rejuvenation shown")
    assert(not tankBtn.hotIcons[2]:IsShown(), "OOC Mark of the Wild excluded from HoTs")

    -- 2. Enter combat: Forever 16001 makes UnitGUID + aura name/duration secret AND returns over-broad
    --    HELPFUL|BIG_DEFENSIVE / HELPFUL|EXTERNAL_DEFENSIVE matches on ALL helpful auras.
    H.units["party1"].guid = H.secret("Player-2-0002")
    H.unitAuras["party1"] = {
        { auraInstanceID = 4001, name = H.secret("Mark of the Wild"), icon = 136078, duration = H.secret(1800), expirationTime = H.secret(H.clock + 1785),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true } },
        { auraInstanceID = 4002, name = H.secret("Rejuvenation"), icon = 136081, duration = H.secret(12), expirationTime = H.secret(H.clock + 10),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true } },
    }
    H.setCombat(true)
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 136081,
        "Pre-combat Rejuvenation stays visible in combat despite secret UnitGUID and over-broad BIG_DEFENSIVE filter")
    assert(not tankBtn.hotIcons[2]:IsShown(),
        "Pre-combat Mark of the Wild stays memoized non-HoT despite secret UnitGUID")

    -- 3. Mid-combat: Druid shifts into Bear Form (self-only non-HoT) and casts Regrowth on tank (secret, matching over-broad BIG_DEFENSIVE).
    local origGetSpellInfo = _G.GetSpellInfo
    _G.GetSpellInfo = function(sid)
        if sid == 5487 then return "Bear Form" end
        return origGetSpellInfo and origGetSpellInfo(sid)
    end
    H.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-bear", 5487)
    H.unitAuras["player"] = {
        { auraInstanceID = 4010, name = H.secret("Bear Form"), icon = 132276, duration = H.secret(0), expirationTime = H.secret(0),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true } },
    }
    H.fire("UNIT_AURA", "player")
    assert(not selfBtn.hotIcons[1]:IsShown(), "Self-only Bear Form excluded from player HoTs")

    -- Brand-new secret Regrowth on party1 within 1.5s of self-only Bear Form must NOT be poisoned,
    -- and over-broad BIG_DEFENSIVE / EXTERNAL_DEFENSIVE filters must NOT hide it!
    H.unitAuras["party1"][#H.unitAuras["party1"] + 1] = {
        auraInstanceID = 4003, name = H.secret("Regrowth"), icon = 136085, duration = H.secret(21), expirationTime = H.secret(H.clock + 21),
        filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true },
    }
    H.fire("UNIT_AURA", "party1")
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 136081, "Rejuvenation remains visible")
    assert(tankBtn.hotIcons[2]:IsShown() and tankBtn.hotIcons[2].icon._texture == 136085,
        "Mid-combat secret Regrowth stays visible despite over-broad BIG_DEFENSIVE and recent self-only Bear Form")
    _G.GetSpellInfo = origGetSpellInfo

    -- 4. Priest mid-combat secret Renew with over-broad BIG_DEFENSIVE filter ALSO stays visible.
    H.units["player"] = { first = "Seraph", class = "PRIEST", guid = "Player-2-0003", hp = 100, maxHP = 100 }
    ns.VuhDeux.Auras.ResetMemo()
    H.unitAuras["party1"] = {
        { auraInstanceID = 4020, name = H.secret("Renew"), icon = 135953, duration = H.secret(15), expirationTime = H.secret(H.clock + 15),
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true, ["HELPFUL|BIG_DEFENSIVE"] = true, ["HELPFUL|EXTERNAL_DEFENSIVE"] = true } },
    }
    H.fire("UNIT_AURA", "party1")
    assert(tankBtn.hotIcons[1]:IsShown() and tankBtn.hotIcons[1].icon._texture == 135953,
        "Priest mid-combat secret Renew stays visible despite over-broad BIG_DEFENSIVE filter")

    H.setCombat(false)
    assert(#H.errors == 0)
end

-- === 18. Forever 16001 native AuraContainer HoT rendering (immune to combat C_UnitAuras taint) ===
do
    local mockContainers = {}
    local origCreateFrame = nil

    local ns = H.load(nil, function()
        H.groupSize = 2
        H.units["player"] = { first = "Malfurion", class = "DRUID", guid = "Player-3-0001", hp = 100, maxHP = 100 }
        H.units["party1"] = { first = "Thorin", class = "WARRIOR", guid = "Player-3-0002", role = "TANK", hp = 85, maxHP = 100 }
        origCreateFrame = _G.CreateFrame
        _G.CreateFrame = function(frameType, name, parent, template)
            local f = origCreateFrame(frameType, name, parent, template)
            if frameType == "AuraContainer" and template == "CustomAuraContainerTemplate" then
                f._groups = {}
                f._unit = nil
                f._enabled = false
                f._updates = 0
                f.AddAuraGroup = function(self, key, filter, opts)
                    local b = origCreateFrame("Button", nil, self)
                    b._icon = nil
                    b._cd = nil
                    b._count = nil
                    b.GetIcon = function(sb) return sb._icon end
                    b.SetIcon = function(sb, tex) sb._icon = tex end
                    b.GetDurationCooldown = function(sb) return sb._cd end
                    b.SetDurationCooldown = function(sb, cd) sb._cd = cd end
                    b.GetApplicationCount = function(sb) return sb._count end
                    b.SetApplicationCount = function(sb, fs) sb._count = fs end
                    b.SetHideTooltipInCombat = function(sb, v) sb._hideTip = v end
                    self._groups[key] = {
                        filter = filter,
                        opts = opts,
                        frames = { b },
                        maxCount = opts and opts.maxFrameCount or 10,
                        enabled = true,
                    }
                    if opts and opts.initializeFrame then
                        opts.initializeFrame(b)
                    end
                end
                f.SetAuraGroupFilterString = function(self, key, filter)
                    if self._groups[key] then self._groups[key].filter = filter end
                end
                f.SetAuraGroupMaxFrameCount = function(self, key, n)
                    if self._groups[key] then self._groups[key].maxCount = n end
                end
                f.SetAuraGroupCandidateFilters = function(self, key, cand)
                    if self._groups[key] then self._groups[key].cand = cand end
                end
                f.SetAuraGroupLayout = function(self, key, layout)
                    if self._groups[key] then self._groups[key].layout = layout end
                end
                f.SetAuraGroupEnabled = function(self, key, en)
                    if self._groups[key] then self._groups[key].enabled = en == true end
                end
                f.GetAuraGroupFrameCount = function(self, key)
                    return self._groups[key] and #self._groups[key].frames or 0
                end
                f.GetAuraGroupFrame = function(self, key, idx)
                    return self._groups[key] and self._groups[key].frames[idx] or nil
                end
                f.SetFlowLayoutAnchorPoint = function(self, pt) self._flowAnchor = pt end
                f.SetFlowLayoutGrowthDirection = function(self, dx, dy) self._flowDir = { dx, dy } end
                f.SetFlowLayoutMaximumLineSize = function(self, w) self._flowMaxW = w end
                f.SetUnit = function(self, u) self._unit = u end
                f.SetEnabled = function(self, en) self._enabled = en == true end
                f.UpdateAllAuras = function(self) self._updates = self._updates + 1 end
                mockContainers[#mockContainers + 1] = f
            end
            return f
        end
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local selfBtn = H.spawnHeaderUnit(F.partyHeader, 1, "player")
    local tankBtn = H.spawnHeaderUnit(F.partyHeader, 2, "party1")
    F:ApplyLayout()

    assert(selfBtn._hotContainer ~= nil and tankBtn._hotContainer ~= nil, "Live buttons create native AuraContainer")
    local ac = tankBtn._hotContainer
    assert(ac._groups.hots ~= nil, "HoTs aura group registered")
    eq(ac._groups.hots.filter, "HELPFUL|PLAYER")
    eq(ac._groups.hots.maxCount, 4)
    assert(ac._groups.hots.cand and ac._groups.hots.cand.includeSpellIDs[774], "Includes Druid Rejuvenation spell ID")
    assert(ac._groups.hots.cand.includeSpellIDs[8936], "Includes Druid Regrowth spell ID")
    assert(ac._groups.hots.cand.includeSpellIDs[139], "Includes Priest Renew spell ID")
    assert(ac._groups.hots.cand.includeSpellIDs[17], "Includes Priest PW:S by default")
    assert(not ac._groups.hots.cand.includeSpellIDs[1126], "Excludes Mark of the Wild")
    eq(ac._flowAnchor, "BOTTOMRIGHT")
    eq(ac._unit, "party1")
    assert(ac._enabled and ac:IsShown())

    -- Button inside AuraContainer is click-through with icon, cooldown & count bound
    local ab = ac._groups.hots.frames[1]
    assert(ab._vdIcon ~= nil and ab._vdCooldown ~= nil and ab._vdCount ~= nil)
    assert(ab._mouseClick == false and ab._mouseMotion == false, "AuraContainer button is click-through")

    -- Even when C_UnitAuras throws Forever 16001 combat secret taint errors, AuraContainer stays active & shown!
    local origGUA = _G.C_UnitAuras.GetUnitAuras
    local origGIdx = _G.C_UnitAuras.GetAuraDataByIndex
    _G.C_UnitAuras.GetUnitAuras = function() error("Auras cannot be accessed when secret while tainted by 'MansaberTools_VuhDeux'") end
    _G.C_UnitAuras.GetAuraDataByIndex = function() error("Auras cannot be accessed when secret while tainted by 'MansaberTools_VuhDeux'") end
    H.setCombat(true)
    H.fire("UNIT_AURA", "party1")
    assert(ac:IsShown() and ac._unit == "party1" and ac._updates >= 1, "AuraContainer stays bound and visible in combat despite C_UnitAuras taint")
    assert(not tankBtn.hotIcons[1]:IsShown(), "Manual fallback hotIcons stay hidden when AuraContainer is active")

    H.setCombat(false)
    _G.C_UnitAuras.GetUnitAuras = origGUA
    _G.C_UnitAuras.GetAuraDataByIndex = origGIdx

    -- Enabling PW:S in Optional Buffs removes PW:S spell IDs from HoT container candidateFilters
    ns.db.vuhdeux.buffFlags.pws = true
    ns.VuhDeux.Auras.ConfigureHoTContainer(tankBtn, ns.db.vuhdeux)
    assert(not ac._groups.hots.cand.includeSpellIDs[17], "PW:S excluded from HoT AuraContainer when watched in Buffs")

    -- Disabling showHoTs hides and disables the AuraContainer cleanly
    ns.db.vuhdeux.showHoTs = false
    ns.VuhDeux.Auras.ConfigureHoTContainer(tankBtn, ns.db.vuhdeux)
    assert(not ac:IsShown() and not ac._enabled)

    -- Re-enable and verify copy-popup diagnostic commands (hotdebug, probe, acprobe)
    ns.db.vuhdeux.showHoTs = true
    ns.db.vuhdeux.buffFlags.pws = false
    ns.VuhDeux.Auras.ConfigureHoTContainer(tankBtn, ns.db.vuhdeux)
    H.unitAuras["player"] = {
        { auraInstanceID = 5001, spellId = 774, name = "Rejuvenation", icon = 136081, duration = 12, expirationTime = H.clock + 10,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
        { auraInstanceID = 5002, spellId = 1126, name = "Mark of the Wild", icon = 136078, duration = 1800, expirationTime = H.clock + 1700,
            filters = { ["HELPFUL"] = true, ["HELPFUL|PLAYER"] = true } },
    }

    SlashCmdList.MANSABER("vd hotdebug")
    assert(ns.CopyDialog and ns.CopyDialog:IsShown(), "/mansaber vd hotdebug opens copy dialog")
    local hotTxt = ns.CopyDialog.editBox:GetText()
    assert(hotTxt:find("VuhDeux HoT Debug | Addon=v", 1, true), "hotdebug includes addon version")
    assert(hotTxt:find("Settings: showHoTs=true maxHoTs=4", 1, true), "hotdebug includes HoT settings")
    assert(hotTxt:find("AuraContainer: avail=true", 1, true), "hotdebug includes AuraContainer status")
    assert(hotTxt:find("btnUnit=party1", 1, true), "hotdebug lists live button AuraContainer state")
    assert(hotTxt:find("spellId=774 name=Rejuvenation", 1, true) and hotTxt:find("inHoTWhitelist=true", 1, true),
        "hotdebug reports active spellId and HoT whitelist match")
    assert(hotTxt:find("spellId=1126 name=Mark of the Wild", 1, true) and hotTxt:find("inHoTWhitelist=false", 1, true),
        "hotdebug reports non-HoT spellId whitelist exclusion")

    -- Secret return values from AuraContainer / CustomAuraButton (Forever 16001) must never error in hotdebug
    local origAbIsShown = ab.IsShown
    local origAcIsShown = ac.IsShown
    ab.IsShown = function() return H.secret(true) end
    ac.IsShown = function() return H.secret(true) end
    SlashCmdList.MANSABER("vd hotdebug")
    assert(ns.CopyDialog:IsShown() and ns.CopyDialog.editBox:GetText():find("secret=1", 1, true),
        "hotdebug handles secret CustomAuraButton:IsShown() cleanly without Lua error")
    ab.IsShown = origAbIsShown
    ac.IsShown = origAcIsShown

    SlashCmdList.MANSABER("vd probe")
    assert(ns.CopyDialog:IsShown() and ns.CopyDialog.editBox:GetText():find("VuhDeux API Probe", 1, true),
        "/mansaber vd probe opens copy dialog with API probe")

    SlashCmdList.MANSABER("vd acprobe")
    assert(ns.CopyDialog:IsShown() and ns.CopyDialog.editBox:GetText():find("ACProbe CreateFrame", 1, true),
        "/mansaber vd acprobe opens copy dialog with AuraContainer probe")

    ns.HideCopyDialog()
    assert(#H.errors == 0)
end

-- === Death / Ghost -> Resurrection clears statusText cleanly ===
do
    local ns = H.load(nil, function()
        H.groupSize = 2
        H.units["player"] = { first = "Test", last = "Player", class = "DRUID", hp = 100, maxHP = 100 }
        H.units["party1"] = { first = "Thorin", last = "Stone", class = "WARRIOR", role = "TANK", hp = 100, maxHP = 100 }
    end, nil, { "MansaberTools_VuhDeux" })

    local F = ns.VuhDeux.Frames
    local playerBtn = H.spawnHeaderUnit(F.partyHeader, 1, "player")
    local p1Btn = H.spawnHeaderUnit(F.partyHeader, 2, "party1")
    F:ApplyLayout()

    assert(not p1Btn.statusText:IsShown(), "alive party member has no status text")

    -- 1. Party member dies -> shows DEAD
    H.units["party1"].hp = 0
    H.units["party1"].dead = true
    H.fire("UNIT_HEALTH", "party1")
    assert(p1Btn.statusText:IsShown() and p1Btn.statusText:GetText():find("DEAD", 1, true), "DEAD shown on UNIT_HEALTH")

    -- 2. Party member releases spirit -> shows GHOST
    H.units["party1"].dead = false
    H.units["party1"].ghost = true
    H.units["party1"].hp = 1
    H.fire("UNIT_FLAGS", "party1")
    assert(p1Btn.statusText:IsShown() and p1Btn.statusText:GetText():find("GHOST", 1, true), "GHOST shown when spirit released")

    -- 3. Party member comes back to life with ONLY UNIT_HEALTH (no UNIT_FLAGS!) -> GHOST must clear immediately!
    H.units["party1"].ghost = false
    H.units["party1"].dead = false
    H.units["party1"].hp = 50
    H.fire("UNIT_HEALTH", "party1")
    assert(not p1Btn.statusText:IsShown(), "GHOST text must hide when party member resurrects on UNIT_HEALTH")
    eq(p1Btn.statusText:GetText(), "", "status text cleared on resurrection")

    -- 4. Party member becomes GHOST again and resurrects via INCOMING_RESURRECT_CHANGED -> GHOST clears
    H.units["party1"].ghost = true
    H.units["party1"].hp = 1
    H.fire("UNIT_FLAGS", "party1")
    assert(p1Btn.statusText:IsShown() and p1Btn.statusText:GetText():find("GHOST", 1, true))
    H.units["party1"].ghost = false
    H.units["party1"].hp = 60
    H.fire("INCOMING_RESURRECT_CHANGED", "party1")
    assert(not p1Btn.statusText:IsShown(), "GHOST clears on INCOMING_RESURRECT_CHANGED")

    -- 5. Party member becomes GHOST again and resurrects far away with NO event -> 0.25s ticker clears GHOST & restores bar color!
    H.units["party1"].ghost = true
    H.units["party1"].hp = 1
    H.fire("UNIT_FLAGS", "party1")
    assert(p1Btn.statusText:IsShown() and p1Btn.statusText:GetText():find("GHOST", 1, true))
    local deadColor = p1Btn.healthBar._barColor
    assert(deadColor and deadColor[1] < 0.35 and deadColor[2] < 0.35, "ghost bar is grey")
    H.units["party1"].ghost = false
    H.units["party1"].hp = 100
    H.advance(0.25, true)
    assert(not p1Btn.statusText:IsShown(), "GHOST clears on range/status ticker even if no unit event fired")
    local aliveColor = p1Btn.healthBar._barColor
    assert(aliveColor and (aliveColor[1] ~= deadColor[1] or aliveColor[2] ~= deadColor[2]), "alive bar color restored after ticker detects resurrection")

    -- 6. Player death/release/resurrect via PLAYER_DEAD / PLAYER_UNGHOST / PLAYER_ALIVE
    H.dead = true
    H.fire("PLAYER_DEAD")
    assert(playerBtn.statusText:IsShown() and playerBtn.statusText:GetText():find("DEAD", 1, true))
    H.dead = false
    H.units["player"].ghost = true
    H.fire("UNIT_FLAGS", "player")
    assert(playerBtn.statusText:IsShown() and playerBtn.statusText:GetText():find("GHOST", 1, true))
    H.units["player"].ghost = false
    H.fire("PLAYER_UNGHOST")
    assert(not playerBtn.statusText:IsShown(), "player GHOST clears on PLAYER_UNGHOST")
    assert(#H.errors == 0)
end

print("vuhdeux integration: PASS")
