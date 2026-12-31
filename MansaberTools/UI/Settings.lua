local _, ns = ...

local UI = {
    currentModule = "core",
    currentCategory = "suite",
    _railPool = {},
    _pickerPool = {},
    _searchPool = {},
    _rowPools = {
        header = {},
        text = {},
        toggle = {},
        select = {},
        number = {},
        input = {},
        button = {},
    },
    _rowCounts = {},
    _customFrames = {},
    _suiteSwitches = {},
    _optionControls = {},
}
ns.SettingsUI = UI

local WINDOW_W, WINDOW_H = 820, 560
local HEADER_H = 52
local RAIL_W = 176
local ROW_PAD = 14

-- === Core's Own Declarative Settings Schema ===

local function buildSuiteOverview(parent, width)
    if not UI._suiteOverview then
        UI._suiteOverview = {
            container = CreateFrame("Frame", nil, parent),
            rows = {},
        }
    end
    local ov = UI._suiteOverview
    local container = ov.container
    container:SetWidth(width)
    container:Show()

    local entries = {}
    local seen = {}
    for _, m in ipairs(ns.Manifest:All()) do
        if m.key ~= "core" then
            seen[m.key] = true
            local spec = ns.GetModule(m.key)
            entries[#entries + 1] = {
                key = m.key,
                name = (spec and spec.name) or m.name,
                blurb = m.blurb or "",
                spec = spec,
                status = ns.Manifest:StatusOf(m.key),
            }
        end
    end
    for _, spec in ipairs(ns.GetModules()) do
        if not seen[spec.id] then
            entries[#entries + 1] = {
                key = spec.id,
                name = spec.name,
                blurb = spec.blurb or "",
                spec = spec,
                status = ns.Enabled(spec.id) and "active" or "paused",
            }
        end
    end

    local inCombat = InCombatLockdown and InCombatLockdown() or false
    local y = 0
    for idx, entry in ipairs(entries) do
        local row = ov.rows[idx]
        if not row then
            row = CreateFrame("Frame", nil, container, "BackdropTemplate")
            row:SetBackdrop(ns.Backdrop.flat)

            row.cb = ns.CreateCheckbox(row, "")
            row.cb:SetPoint("TOPLEFT", 8, -8)

            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.title:SetPoint("TOPLEFT", 36, -8)

            row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.badge:SetPoint("LEFT", row.title, "RIGHT", 8, 0)

            row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.desc:SetPoint("TOPLEFT", 36, -26)
            row.desc:SetJustifyH("LEFT")
            row.desc:SetWordWrap(false)

            row.cfgBtn = ns.CreateSmallButton(row, 74, 22, "Settings")
            row.cfgBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)

            row.openBtn = ns.CreateSmallButton(row, 62, 22, "Open")
            ov.rows[idx] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        row:SetSize(width, 54)
        local bg = ((idx - 1) % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
        row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])

        local key, spec, status = entry.key, entry.spec, entry.status
        local loaded = spec ~= nil
        local combatLocked = loaded and spec.combatLockToggle == true and inCombat

        row.cb:SetChecked(loaded and ns.Enabled(key) or false)
        row.cb:SetEnabled(loaded and not combatLocked)
        row.cb:SetScript("OnClick", function(selfCb)
            if not loaded then return end
            if spec.combatLockToggle and InCombatLockdown and InCombatLockdown() then
                selfCb:SetChecked(ns.Enabled(key))
                return
            end
            ns.SetEnabled(key, selfCb:GetChecked() == true)
        end)
        UI._suiteSwitches[key] = row.cb

        row.title:SetText(entry.name)
        local badgeText = status == "active" and "|cff66bb6aActive|r"
            or status == "paused" and "|cffffca28Paused|r"
            or status == "disabled" and "|cff9e9e9eDisabled in AddOns|r"
            or "|cff777777Not installed|r"
        row.badge:SetText(badgeText)

        row.desc:SetWidth(width - 196)
        row.desc:SetText(entry.blurb)

        local hasSettings = loaded and spec.settings and #spec.settings > 0
        if hasSettings then
            row.cfgBtn:SetScript("OnClick", function()
                UI:SelectModule(key)
            end)
            row.cfgBtn:Show()
        else
            row.cfgBtn:Hide()
        end

        if loaded and spec.open then
            row.openBtn:ClearAllPoints()
            row.openBtn:SetPoint("RIGHT", row, "RIGHT", hasSettings and -88 or -8, 0)
            row.openBtn:SetEnabled(ns.Enabled(key))
            row.openBtn:SetScript("OnClick", function()
                spec.open()
            end)
            row.openBtn:Show()
        else
            row.openBtn:Hide()
        end

        row:Show()
        y = y - 58
    end

    for idx = #entries + 1, #ov.rows do
        ov.rows[idx]:Hide()
    end

    local totalH = math.max(60, -y)
    container:SetHeight(totalH)
    return container, totalH
end

local CORE_SCHEMA = {
    {
        key = "suite",
        name = "Suite & Addons",
        desc = "Enable or pause Mansaber Tools modules and open their windows.",
        options = {
            { type = "custom", build = buildSuiteOverview },
        },
    },
    {
        key = "general",
        name = "General",
        desc = "Minimap launcher, Druid form mana bar, tooltips and controller setup.",
        options = {
            { type = "header", name = "Minimap Button" },
            {
                type = "toggle",
                key = "minimap.show",
                name = "Show minimap button",
                desc = "Display the crest button on the minimap rim (drag to move).",
                keywords = "minimap button icon launcher hide show",
                get = function() return not (ns.db and ns.db.ui.minimap and ns.db.ui.minimap.hide) end,
                set = function(val)
                    if ns.MinimapButton then ns.MinimapButton:SetShown(val) end
                end,
            },
            {
                type = "button",
                name = "Reset minimap position",
                desc = "Return the minimap button to the lower-left rim.",
                label = "Reset",
                keywords = "minimap position angle reset",
                onClick = function()
                    if ns.MinimapButton then ns.MinimapButton:ResetPosition() end
                end,
            },
            { type = "header", name = "Player Frame" },
            {
                type = "toggle",
                key = "core.druidManaBar",
                name = "Druid mana bar in forms",
                desc = "Show a mana bar under the Player Frame in Bear or Cat form (Druids only).",
                keywords = "druid mana bar power shapeshift bear cat form player frame",
                get = function() return ns.DruidManaBarEnabled() end,
                set = function(val) ns.SetDruidManaBarEnabled(val) end,
            },
            { type = "header", name = "Shared Integration" },
            {
                type = "toggle",
                key = "core.showTooltips",
                name = "Show info in unit tooltips",
                desc = "Add saved contact and ignore notes to player tooltips.",
                keywords = "tooltip unit hover contact ignore",
                get = function() return ns.ShowTooltipsEnabled() end,
                set = function(val) ns.SetShowTooltips(val) end,
            },
            {
                type = "button",
                name = "Steam Controller & key bindings",
                desc = "Review or apply free keyboard and controller shortcuts.",
                label = "Controller",
                keywords = "controller steam gamepad bindings keys",
                onClick = function()
                    if ns.Controller then ns.Controller:Show() end
                end,
            },
        },
    },
    {
        key = "cache",
        name = "Observations & Cache",
        desc = "Shared player guild, class, level and zone cache across modules.",
        options = {
            {
                type = "text",
                name = "Cached players",
                get = function()
                    local n = ns.Cache and ns.Cache:GetEntryCount() or 0
                    local cap = ns.Cache and ns.Cache.GetMaxEntries and ns.Cache.GetMaxEntries() or 5000
                    return string.format("%d / %d players currently tracked in shared observations.", n, cap)
                end,
            },
            { type = "header", name = "Freshness & Retention" },
            {
                type = "number",
                key = "cache.zoneTTL",
                name = "Zone freshness (seconds)",
                desc = "Seconds before a zone sighting suggests a fresh /who (default 180).",
                keywords = "ttl zone freshness location",
                min = 10, max = 86400,
                get = function() return ns.Cache.GetZoneFreshTTL() end,
                set = function(val) ns.Cache:SetTTL("zone", val) end,
            },
            {
                type = "number",
                key = "cache.guildTTL",
                name = "Guild freshness (seconds)",
                desc = "Seconds a guild sighting stays fresh for screening (default 86400).",
                keywords = "ttl guild freshness",
                min = 60, max = 2592000,
                get = function() return ns.Cache.GetGuildFreshTTL() end,
                set = function(val) ns.Cache:SetTTL("guild", val) end,
            },
            {
                type = "number",
                key = "cache.retentionDays",
                name = "Observation retention (days)",
                desc = "Days to retain cached sightings before expiring (default 30).",
                keywords = "ttl retention days expire cache",
                min = 1, max = 365,
                get = function() return math.max(1, math.floor(ns.Cache.GetRetentionTTL() / 86400 + 0.5)) end,
                set = function(val) ns.Cache:SetTTL("retention", val * 86400) end,
            },
            {
                type = "number",
                key = "cache.maxEntries",
                name = "Maximum cached players",
                desc = "Prunes oldest 10% when exceeded; pins, notes and ignores stay (default 5000).",
                keywords = "cache limit max entries prune",
                min = 100, max = 50000,
                get = function() return ns.Cache.GetMaxEntries() end,
                set = function(val) ns.Cache:SetTTL("maxEntries", val) end,
            },
        },
    },
}

-- === Schema Access & Cross-Module Search ===

local function getModuleInfo(moduleKey)
    if moduleKey == "core" then
        return {
            id = "core",
            name = "Core",
            version = ns.version,
            settings = CORE_SCHEMA,
        }
    end
    local spec = ns.GetModule(moduleKey)
    if spec then
        return spec
    end
    return nil
end

function UI:GetModulesForPicker()
    local items = {
        {
            key = "core",
            name = "Core",
            version = ns.version,
            status = "active",
            selectable = true,
        },
    }
    local seen = { core = true }
    for _, spec in ipairs(ns.GetModules()) do
        seen[spec.id] = true
        items[#items + 1] = {
            key = spec.id,
            name = spec.name,
            version = spec.version or ns.version,
            status = ns.Enabled(spec.id) and "active" or "paused",
            selectable = spec.settings and #spec.settings > 0,
        }
    end
    for _, m in ipairs(ns.Manifest:All()) do
        if not seen[m.key] then
            local status = ns.Manifest:StatusOf(m.key)
            if status == "disabled" or status == "missing" then
                items[#items + 1] = {
                    key = m.key,
                    name = m.name,
                    status = status,
                    selectable = false,
                }
            end
        end
    end
    return items
end

function UI:SearchSettings(query)
    local text = strtrim(query or ""):lower()
    if #text < 2 then return {} end
    local words = {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end

    local hits = {}
    local function matchHaystack(haystack, name)
        local phrase = haystack:find(text, 1, true)
        if not phrase and #words > 1 then
            for _, w in ipairs(words) do
                if not haystack:find(w, 1, true) then return nil end
            end
        elseif not phrase then
            return nil
        end
        if name:lower():find(text, 1, true) then return 1 end
        return phrase and 2 or 3
    end

    local function scanModule(modKey, modName, schema)
        for _, cat in ipairs(schema or {}) do
            local heading = ""
            for _, opt in ipairs(cat.options or {}) do
                if opt.type == "header" then heading = opt.name or "" end
                if opt.name then
                    local hay = table.concat({
                        opt.name or "", opt.desc or "", opt.keywords or "",
                        cat.name or "", modName or "", heading,
                    }, " "):lower()
                    local rank = matchHaystack(hay, opt.name)
                    if rank then
                        hits[#hits + 1] = {
                            name = opt.name,
                            path = modName .. " > " .. (cat.name or cat.key),
                            moduleKey = modKey,
                            categoryKey = cat.key,
                            loaded = true,
                            rank = rank,
                        }
                    end
                end
            end
        end
    end

    scanModule("core", "Core", CORE_SCHEMA)
    for _, spec in ipairs(ns.GetModules()) do
        scanModule(spec.id, spec.name, spec.settings)
    end
    for _, m in ipairs(ns.Manifest:All()) do
        if m.key ~= "core" and not ns.IsLoaded(m.key) then
            local hay = table.concat({ m.name, m.blurb or "", m.keywords or "" }, " "):lower()
            local rank = matchHaystack(hay, m.name)
            if rank then
                local status = ns.Manifest:StatusOf(m.key)
                hits[#hits + 1] = {
                    name = m.name .. " addon",
                    path = (status == "disabled" and "Disabled in AddOns: " or "Not installed: ") .. m.addonName,
                    moduleKey = m.key,
                    loaded = false,
                    rank = rank + 10,
                }
            end
        end
    end

    table.sort(hits, function(a, b)
        if a.loaded ~= b.loaded then return a.loaded end
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.name < b.name
    end)
    local trimmed = {}
    for i = 1, math.min(8, #hits) do trimmed[i] = hits[i] end
    return trimmed
end

-- === Window Construction & Pooled Declarative Rendering ===

local function closePopups()
    if UI.pickerMenu then UI.pickerMenu:Hide() end
    if UI.searchMenu then UI.searchMenu:Hide() end
    if UI.popupCatcher then UI.popupCatcher:Hide() end
end

local function clearPooledInputFocus()
    for _, kind in ipairs({ "number", "input" }) do
        for _, row in ipairs(UI._rowPools[kind]) do
            if row.box and row.box.HasFocus and row.box:HasFocus() then
                row.box:ClearFocus()
            end
        end
    end
end

function UI:EnsureFrame()
    if self.frame then return self.frame end

    local f = ns.CreateWindow("MansaberToolsSettingsFrame", WINDOW_W, WINDOW_H, {
        onDragStop = function(selfFrame)
            if ns.db and ns.db.ui and ns.db.ui.settings then
                local pt, _, relPt, x, y = selfFrame:GetPoint()
                ns.db.ui.settings.point = pt
                ns.db.ui.settings.relativePoint = relPt
                ns.db.ui.settings.x = x
                ns.db.ui.settings.y = y
            end
        end,
    })
    self.frame = f
    f:SetScript("OnHide", function()
        closePopups()
        clearPooledInputFocus()
    end)

    local pos = ns.db and ns.db.ui and ns.db.ui.settings
    f:ClearAllPoints()
    f:SetPoint((pos and pos.point) or "CENTER", UIParent, (pos and pos.relativePoint) or "CENTER", (pos and pos.x) or 0, (pos and pos.y) or 0)

    -- Standard Escape close (safe in and out of combat: no secure children).
    if UISpecialFrames then
        table.insert(UISpecialFrames, "MansaberToolsSettingsFrame")
    end

    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function()
        if UI:IsOpen() then UI:Refresh() end
    end)

    if ns.Controller then ns.Controller:TrackWindow(f) end

    -- Top Header Bar
    local header = CreateFrame("Frame", nil, f, "BackdropTemplate")
    header:SetPoint("TOPLEFT", 6, -6)
    header:SetPoint("TOPRIGHT", -6, -6)
    header:SetHeight(HEADER_H)
    header:SetBackdrop(ns.Backdrop.flat)
    header:SetBackdropColor(ns.Palette.header[1], ns.Palette.header[2], ns.Palette.header[3], ns.Palette.header[4])
    self.header = header

    local hdrRule = ns.CreateDivider(header, 0.80)
    hdrRule:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    hdrRule:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)

    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ns.Media and ns.Media.crest or "Interface\\Icons\\INV_Misc_Spyglass_03")
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", header, "LEFT", 12, 0)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("|cffffd147Mansaber Tools|r")

    local pickerBtn = ns.CreateSmallButton(header, 152, 24, "Core")
    pickerBtn:SetPoint("LEFT", title, "RIGHT", 16, 0)
    pickerBtn:SetScript("OnClick", function()
        if UI.pickerMenu:IsShown() then
            closePopups()
        else
            UI:ShowModulePicker()
        end
    end)
    self.pickerBtn = pickerBtn

    local searchBox = ns.CreateInput(header, 224, 22)
    searchBox:SetPoint("LEFT", pickerBtn, "RIGHT", 14, 0)
    searchBox:SetScript("OnTextChanged", function(box)
        UI:UpdateSearch(box:GetText())
    end)
    searchBox:SetScript("OnEscapePressed", function(box)
        box:SetText("")
        box:ClearFocus()
        closePopups()
    end)
    searchBox:SetScript("OnEnterPressed", function(box)
        box:ClearFocus()
        if UI._lastHits and UI._lastHits[1] and UI._lastHits[1].loaded then
            local hit = UI._lastHits[1]
            box:SetText("")
            closePopups()
            UI:SelectModule(hit.moduleKey, hit.categoryKey)
        end
    end)
    self.searchBox = searchBox

    local searchPlaceholder = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    searchPlaceholder:SetPoint("LEFT", 6, 0)
    searchPlaceholder:SetText("Search all settings...")
    self.searchPlaceholder = searchPlaceholder

    local verText = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    verText:SetPoint("RIGHT", header, "RIGHT", -34, 0)
    self.verText = verText

    local closeBtn = CreateFrame("Button", nil, header, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", 2, 2)
    closeBtn:SetScript("OnClick", function() UI:Hide() end)

    -- Left Category Rail
    local rail = CreateFrame("Frame", nil, f, "BackdropTemplate")
    rail:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    rail:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 6, 6)
    rail:SetWidth(RAIL_W)
    rail:SetBackdrop(ns.Backdrop.flat)
    rail:SetBackdropColor(ns.Palette.rail[1], ns.Palette.rail[2], ns.Palette.rail[3], ns.Palette.rail[4])
    self.rail = rail

    local railEdge = rail:CreateTexture(nil, "ARTWORK")
    railEdge:SetColorTexture(ns.Palette.divider[1], ns.Palette.divider[2], ns.Palette.divider[3], 0.45)
    railEdge:SetWidth(1)
    railEdge:SetPoint("TOPRIGHT", rail, "TOPRIGHT", 0, 0)
    railEdge:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", 0, 0)

    local railTitle = rail:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    railTitle:SetPoint("TOPLEFT", 12, -10)
    self.railTitle = railTitle

    -- Center Options Pane
    local pane = CreateFrame("Frame", nil, f)
    pane:SetPoint("TOPLEFT", rail, "TOPRIGHT", 6, 0)
    pane:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 6)
    self.pane = pane

    local paneTitle = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    paneTitle:SetPoint("TOPLEFT", ROW_PAD, -10)
    self.paneTitle = paneTitle

    local paneDesc = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    paneDesc:SetPoint("TOPLEFT", paneTitle, "BOTTOMLEFT", 0, -4)
    paneDesc:SetWidth(WINDOW_W - RAIL_W - 56)
    paneDesc:SetJustifyH("LEFT")
    paneDesc:SetWordWrap(true)
    self.paneDesc = paneDesc

    local scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 4, -56)
    scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -26, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(WINDOW_W - RAIL_W - 56)
    content:SetHeight(1)
    scroll:SetScrollChild(content)
    self.scroll = scroll
    self.content = content

    -- Click-outside catcher for dropdown popups
    local popupCatcher = CreateFrame("Button", nil, f)
    popupCatcher:SetAllPoints(f)
    popupCatcher:SetFrameStrata("TOOLTIP")
    popupCatcher:SetFrameLevel(1)
    popupCatcher:Hide()
    popupCatcher:SetScript("OnClick", function()
        closePopups()
        if UI.searchBox then UI.searchBox:ClearFocus() end
    end)
    self.popupCatcher = popupCatcher

    -- Module Picker Dropdown Popup
    local pickerMenu = ns.CreatePanelBox(f, ns.Palette.popup, ns.Palette.border)
    pickerMenu:SetFrameStrata("TOOLTIP")
    pickerMenu:SetFrameLevel(10)
    pickerMenu:SetPoint("TOPLEFT", pickerBtn, "BOTTOMLEFT", 0, -2)
    pickerMenu:SetWidth(240)
    pickerMenu:Hide()
    self.pickerMenu = pickerMenu

    -- Search Results Popup
    local searchMenu = ns.CreatePanelBox(f, ns.Palette.popup, ns.Palette.border)
    searchMenu:SetFrameStrata("TOOLTIP")
    searchMenu:SetFrameLevel(10)
    searchMenu:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", -4, -2)
    searchMenu:SetWidth(340)
    searchMenu:Hide()
    self.searchMenu = searchMenu

    return f
end

function UI:ShowModulePicker()
    if self.searchMenu then self.searchMenu:Hide() end
    local items = self:GetModulesForPicker()
    local y = -6
    for i, item in ipairs(items) do
        local btn = self._pickerPool[i]
        if not btn then
            btn = CreateFrame("Button", nil, self.pickerMenu, "BackdropTemplate")
            btn:SetSize(228, 24)
            btn:SetBackdrop(ns.Backdrop.flat)
            btn.left = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            btn.left:SetPoint("LEFT", 8, 0)
            btn.right = btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            btn.right:SetPoint("RIGHT", -8, 0)
            self._pickerPool[i] = btn
        end

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 6, y)
        if item.key == self.currentModule then
            btn:SetBackdropColor(ns.Palette.rowActive[1], ns.Palette.rowActive[2], ns.Palette.rowActive[3], ns.Palette.rowActive[4])
        else
            btn:SetBackdropColor(ns.Palette.rowOdd[1], ns.Palette.rowOdd[2], ns.Palette.rowOdd[3], 0.72)
        end
        btn.left:SetFontObject(item.selectable and "GameFontHighlightSmall" or "GameFontDisableSmall")
        btn.left:SetText(item.name)

        local tag = item.status == "active" and ("|cff66bb6av" .. tostring(item.version or ns.version) .. "|r")
            or item.status == "paused" and "|cffffca28paused|r"
            or item.status == "disabled" and "disabled in AddOns"
            or "not installed"
        btn.right:SetText(tag)

        if item.selectable then
            btn:Enable()
            btn:SetScript("OnClick", function()
                closePopups()
                self:SelectModule(item.key)
            end)
        else
            btn:Disable()
            btn:SetScript("OnClick", nil)
        end
        btn:Show()
        y = y - 26
    end
    for i = #items + 1, #self._pickerPool do
        self._pickerPool[i]:Hide()
    end
    self.pickerMenu:SetHeight(math.max(36, -y + 6))
    if self.popupCatcher then self.popupCatcher:Show() end
    self.pickerMenu:Show()
end

function UI:UpdateSearch(text)
    if self.searchPlaceholder then
        self.searchPlaceholder:SetShown((text or "") == "")
    end
    if self.pickerMenu then self.pickerMenu:Hide() end
    local hits = self:SearchSettings(text)
    self._lastHits = hits
    if #hits == 0 then
        if self.searchMenu then self.searchMenu:Hide() end
        if self.popupCatcher then self.popupCatcher:Hide() end
        return
    end
    local y = -6
    for i, hit in ipairs(hits) do
        local btn = self._searchPool[i]
        if not btn then
            btn = CreateFrame("Button", nil, self.searchMenu, "BackdropTemplate")
            btn:SetSize(328, 34)
            btn:SetBackdrop(ns.Backdrop.flat)
            btn:SetBackdropColor(ns.Palette.rowOdd[1], ns.Palette.rowOdd[2], ns.Palette.rowOdd[3], 0.85)
            btn.name = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            btn.name:SetPoint("TOPLEFT", 8, -4)
            btn.path = btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            btn.path:SetPoint("TOPLEFT", 8, -18)
            self._searchPool[i] = btn
        end

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 6, y)
        btn.name:SetFontObject(hit.loaded and "GameFontHighlightSmall" or "GameFontDisableSmall")
        btn.name:SetText(hit.name)
        btn.path:SetText(hit.path)
        btn:SetScript("OnClick", function()
            closePopups()
            if hit.loaded then
                self.searchBox:SetText("")
                self.searchBox:ClearFocus()
                self:SelectModule(hit.moduleKey, hit.categoryKey)
            else
                ns.Print(hit.path)
            end
        end)
        btn:Show()
        y = y - 36
    end
    for i = #hits + 1, #self._searchPool do
        self._searchPool[i]:Hide()
    end
    self.searchMenu:SetHeight(-y + 6)
    if self.popupCatcher then self.popupCatcher:Show() end
    self.searchMenu:Show()
end

function UI:BuildRail(info)
    self.railTitle:SetText("|cffffd147" .. string.upper(info.name or info.id or "CORE") .. "|r")
    local cats = info.settings or {}
    local y = -32
    for i, cat in ipairs(cats) do
        local btn = self._railPool[i]
        if not btn then
            btn = CreateFrame("Button", nil, self.rail, "BackdropTemplate")
            btn:SetSize(RAIL_W - 16, 28)
            btn:SetBackdrop(ns.Backdrop.flat)
            btn.accent = btn:CreateTexture(nil, "OVERLAY")
            btn.accent:SetColorTexture(ns.Palette.gold[1], ns.Palette.gold[2], ns.Palette.gold[3], 1)
            btn.accent:SetWidth(3)
            btn.accent:SetPoint("TOPLEFT", 0, 0)
            btn.accent:SetPoint("BOTTOMLEFT", 0, 0)
            btn.lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            btn.lbl:SetPoint("LEFT", 10, 0)
            btn.lbl:SetPoint("RIGHT", -6, 0)
            btn.lbl:SetJustifyH("LEFT")
            btn.lbl:SetWordWrap(false)
            self._railPool[i] = btn
        end

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 8, y)
        local active = (cat.key == self.currentCategory)
        if active then
            btn:SetBackdropColor(ns.Palette.rowActive[1], ns.Palette.rowActive[2], ns.Palette.rowActive[3], ns.Palette.rowActive[4])
        else
            btn:SetBackdropColor(ns.Palette.rowOdd[1], ns.Palette.rowOdd[2], ns.Palette.rowOdd[3], 0.55)
        end
        btn.accent:SetShown(active)
        btn.lbl:SetFontObject(active and "GameFontHighlight" or "GameFontNormalSmall")
        btn.lbl:SetText(cat.name or cat.key)
        btn:SetScript("OnClick", function()
            closePopups()
            self.currentCategory = cat.key
            self:Refresh()
        end)
        btn:Show()
        y = y - 32
    end
    for i = #cats + 1, #self._railPool do
        self._railPool[i]:Hide()
    end
end

local function createPooledRow(parent, kind)
    if kind == "header" then
        local row = CreateFrame("Frame", nil, parent)
        row.lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.lbl:SetPoint("BOTTOMLEFT", 0, 5)
        row.rule = ns.CreateDivider(row, 0.55)
        row.rule:SetPoint("BOTTOMLEFT", 0, 1)
        row.rule:SetPoint("BOTTOMRIGHT", 0, 1)
        return row
    end

    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetBackdrop(ns.Backdrop.flat)

    if kind == "text" then
        row.lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.lbl:SetPoint("LEFT", 10, 0)
        row.lbl:SetJustifyH("LEFT")
        return row
    end

    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.desc:SetJustifyH("LEFT")
    row.desc:SetWordWrap(true)

    if kind == "toggle" then
        row.cb = ns.CreateCheckbox(row, "")
        row.cb:SetPoint("LEFT", 8, 0)
    elseif kind == "select" then
        row.btn = ns.CreateSmallButton(row, 154, 22, "")
        row.btn:SetPoint("RIGHT", -8, 0)
    elseif kind == "number" or kind == "input" then
        row.apply = ns.CreateSmallButton(row, 58, 22, "Apply")
        row.apply:SetPoint("RIGHT", -8, 0)
        row.box = ns.CreateInput(row, kind == "number" and 72 or 168, 22)
        row.box:SetPoint("RIGHT", row.apply, "LEFT", -6, 0)
    elseif kind == "button" then
        row.btn = ns.CreateSmallButton(row, 126, 22, "")
        row.btn:SetPoint("RIGHT", -8, 0)
    end

    return row
end

function UI:AcquireRow(kind)
    local pool = self._rowPools[kind]
    local idx = (self._rowCounts[kind] or 0) + 1
    self._rowCounts[kind] = idx
    local row = pool[idx]
    if not row then
        row = createPooledRow(self.content, kind)
        pool[idx] = row
    end
    return row
end

function UI:BuildRow(opt, y, width, stripeIndex)
    local parent = self.content
    local disabled = opt.disabled and opt.disabled() == true or false

    if opt.type == "custom" and opt.build then
        local frame, h = opt.build(parent, width)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", ROW_PAD, y)
        frame:Show()
        self._customFrames[#self._customFrames + 1] = frame
        return y - (h or 40) - 8
    end

    if opt.type == "header" then
        local row = self:AcquireRow("header")
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ROW_PAD, y)
        row:SetSize(width, 26)
        row.lbl:SetText("|cffffd147" .. tostring(opt.name or "") .. "|r")
        row:Show()
        return y - 30
    end

    local kind = self._rowPools[opt.type] and opt.type or "text"
    local hasDesc = opt.desc and opt.desc ~= ""
    local rowH = hasDesc and 48 or 30
    local row = self:AcquireRow(kind)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", ROW_PAD, y)
    row:SetSize(width, rowH)
    local bg = (stripeIndex % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
    row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])

    if kind == "text" then
        row.lbl:SetWidth(width - 20)
        row.lbl:SetText(opt.get and opt.get() or (opt.name or ""))
        row:Show()
        return y - rowH - 4
    end

    local leftOffset = (kind == "toggle") and 36 or 10
    local rightReserve = (kind == "toggle") and 12
        or (kind == "select") and 172
        or (kind == "button") and 144
        or (kind == "number") and 152
        or (kind == "input") and 248
        or 16
    local textW = math.max(140, width - leftOffset - rightReserve)

    row.title:SetFontObject(disabled and "GameFontDisableSmall" or "GameFontHighlightSmall")
    row.title:ClearAllPoints()
    row.title:SetPoint("TOPLEFT", leftOffset, hasDesc and -7 or -9)
    row.title:SetWidth(textW)
    row.title:SetText(opt.name or "")

    if hasDesc then
        row.desc:ClearAllPoints()
        row.desc:SetPoint("TOPLEFT", leftOffset, -23)
        row.desc:SetWidth(textW)
        row.desc:SetText(opt.desc)
        row.desc:Show()
    else
        row.desc:Hide()
    end

    if kind == "toggle" then
        row.cb:SetChecked(opt.get and opt.get() == true or false)
        row.cb:SetEnabled(not disabled)
        row.cb:SetScript("OnClick", function(cbSelf)
            if opt.set then opt.set(cbSelf:GetChecked() == true) end
            self:Refresh()
        end)
        if opt.key then self._optionControls[opt.key] = row.cb end
    elseif kind == "select" then
        local choices = opt.choices or {}
        local current = opt.get and opt.get() or choices[1]
        row.btn:SetText(tostring(current or ""))
        row.btn:SetEnabled(not disabled)
        row.btn:SetScript("OnClick", function()
            local idx = 1
            for i, c in ipairs(choices) do
                if c == current then idx = i % #choices + 1; break end
            end
            if opt.set then opt.set(choices[idx]) end
            self:Refresh()
        end)
        if opt.key then self._optionControls[opt.key] = row.btn end
    elseif kind == "number" or kind == "input" then
        row.apply:SetEnabled(not disabled)
        row.box:SetEnabled(not disabled)
        if not (row.box.HasFocus and row.box:HasFocus()) then
            row.box:SetText(tostring(opt.get and opt.get() or ""))
        end
        local function commit()
            row.box:ClearFocus()
            local raw = strtrim(row.box:GetText() or "")
            if kind == "number" then
                local num = tonumber(raw)
                if not num or (opt.min and num < opt.min) or (opt.max and num > opt.max) then
                    ns.Print("Enter a valid number for " .. tostring(opt.name) .. ".")
                    row.box:SetText(tostring(opt.get and opt.get() or ""))
                    return
                end
                if opt.set then opt.set(num) end
            else
                if opt.set then opt.set(raw) end
            end
            self:Refresh()
        end
        row.apply:SetScript("OnClick", commit)
        row.box:SetScript("OnEnterPressed", commit)
        if opt.key then self._optionControls[opt.key] = row.box end
    elseif kind == "button" then
        row.btn:SetText(opt.label or opt.name or "Run")
        row.btn:SetEnabled(not disabled)
        row.btn:SetScript("OnClick", function()
            if opt.onClick then opt.onClick() end
            self:Refresh()
        end)
        if opt.key then self._optionControls[opt.key] = row.btn end
    end

    row:Show()
    return y - rowH - 4
end

function UI:Refresh()
    if not self.frame or not self.frame:IsShown() or not ns.db then return end
    local info = getModuleInfo(self.currentModule)
    if not info or not info.settings or #info.settings == 0 then
        self.currentModule = "core"
        info = getModuleInfo("core")
    end

    local category = nil
    for _, cat in ipairs(info.settings) do
        if cat.key == self.currentCategory then category = cat; break end
    end
    if not category then
        category = info.settings[1]
        self.currentCategory = category and category.key or nil
    end

    local pageChanged = (self._lastRenderedModule ~= self.currentModule)
        or (self._lastRenderedCategory ~= self.currentCategory)
    if pageChanged then
        clearPooledInputFocus()
        if self.scroll and self.scroll.SetVerticalScroll then
            self.scroll:SetVerticalScroll(0)
        end
        self._lastRenderedModule = self.currentModule
        self._lastRenderedCategory = self.currentCategory
    end

    self.pickerBtn:SetText(info.name or info.id)
    local modVer = info.version or ns.version
    if self.currentModule == "core" or modVer == ns.version then
        self.verText:SetText("|cff8fa6c9v" .. tostring(ns.version) .. "|r")
    else
        self.verText:SetText("|cff8fa6c9v" .. tostring(ns.version) .. " · " .. tostring(info.name) .. " v" .. tostring(modVer) .. "|r")
    end

    self:BuildRail(info)

    for i = 1, #self._customFrames do
        self._customFrames[i]:Hide()
        self._customFrames[i] = nil
    end
    if self._suiteOverview and self._suiteOverview.container then
        self._suiteOverview.container:Hide()
    end
    wipe(self._rowCounts)
    wipe(self._suiteSwitches)
    wipe(self._optionControls)

    if category then
        self.paneTitle:SetText("|cffffd147" .. tostring(category.name or category.key) .. "|r")
        self.paneDesc:SetText(category.desc or "")
        local width = WINDOW_W - RAIL_W - 64
        local y = -4
        local stripeIndex = 0
        for _, opt in ipairs(category.options or {}) do
            y = self:BuildRow(opt, y, width, stripeIndex)
            stripeIndex = stripeIndex + 1
        end
        self.content:SetHeight(math.max(1, -y + 10))
    else
        self.paneTitle:SetText(info.name or "")
        self.paneDesc:SetText("")
        self.content:SetHeight(1)
    end

    for kind, pool in pairs(self._rowPools) do
        local used = self._rowCounts[kind] or 0
        local isInput = (kind == "number" or kind == "input")
        for i = used + 1, #pool do
            local row = pool[i]
            if isInput and row.box and row.box.HasFocus and row.box:HasFocus() then
                row.box:ClearFocus()
            end
            row:Hide()
        end
    end
end

function UI:SelectModule(moduleKey, categoryKey)
    local info = getModuleInfo(moduleKey)
    if not info or not info.settings or #info.settings == 0 then
        moduleKey = "core"
        info = getModuleInfo("core")
    end
    self.currentModule = moduleKey
    self.currentCategory = categoryKey or (info.settings[1] and info.settings[1].key) or nil
    self:Refresh()
end

function UI:IsOpen()
    return self.frame and self.frame:IsShown() or false
end

function UI:Show(moduleKey, categoryKey)
    if not ns.db or ns.conflict then return end
    local f = self:EnsureFrame()
    if moduleKey then
        self.currentModule = moduleKey
        self.currentCategory = categoryKey
    end
    f:Show()
    self:Refresh()
end

function UI:Hide()
    if self.frame then self.frame:Hide() end
end

function UI:Toggle(moduleKey, categoryKey)
    if self:IsOpen() and not moduleKey then
        self:Hide()
    else
        self:Show(moduleKey, categoryKey)
    end
end

for _, ev in ipairs({ "SETTINGS_CHANGED", "MODULE_REGISTERED", "MARKS_CHANGED", "IGNORE_DB_CHANGED", "LISTINGS_CHANGED" }) do
    ns:On(ev, function()
        if UI:IsOpen() then UI:Refresh() end
    end)
end
