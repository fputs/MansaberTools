local ns = MansaberTools
local queue = ns.WhoQueue
local contacts = ns.Contacts

local UI = {
    frame = nil,
    activeTab = "applicants", -- "applicants" | "contacts"
    roleFilter = "ALL",       -- Applicants tab filter
    contactFilters = {},      -- Contacts tab filter: { search, preferred, role, listed }
    contactPage = 1,
    contactList = {},
    applicantList = {},
    selectedApplicant = nil,
    selectedContact = nil,
    applicantRows = {},
    contactRows = {},
    details = nil,
    menuEntries = {},
    menuIndex = 1,
}
ns.LFGUI = UI

local ROW_H = 28
local CONTACT_PAGE = 6

local COLUMNS = {
    { key = "name", label = "Applicant", width = 170 },
    { key = "role", label = "Role", width = 62 },
    { key = "guild", label = "Guild", width = 148 },
    { key = "zone", label = "Location", width = 175 },
    { key = "info", label = "Info", width = 165 },
}

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function gamepadNavEnabled()
    return not (ns.lfg and ns.lfg.settings and ns.lfg.settings.gamepadNav == false)
end

local function cycle(values, value, step)
    step = step or 1
    for i, v in ipairs(values) do
        if v == value then
            return values[((i - 1 + step) % #values) + 1]
        end
    end
    return values[1]
end

local function label(parent, text, x, y, width, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, -y)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetText(text or "")
    return fs
end

local function styleTab(btn, active)
    ns.SetButtonActive(btn, active)
end

function UI:IsOpen()
    return ns.Enabled("lfg") and self.frame ~= nil and self.frame:IsShown() and not self.closing
end

function UI:IsMenuOpen()
    return self.contextCatcher ~= nil and self.contextCatcher:IsShown()
end

function UI:CloseMenu()
    if self.contextCatcher and self.contextCatcher:IsShown() then
        self.contextCatcher:Hide()
        self:UpdateBottomBar()
        ns:Emit("ROUTE_REFRESH")
        return true
    end
    return false
end

function UI:ActiveOwner()
    return self.activeTab == "contacts" and "contacts" or "applicants"
end

function UI:SelectedPerson()
    if self.activeTab == "contacts" then return self.selectedContact end
    return self.selectedApplicant
end

function UI:WhoIdentity(key, owner)
    if (owner or self:ActiveOwner()) == "contacts" then
        return contacts:Get(key)
    end
    return ns.WhisperTracker.candidates[key]
end

function UI:ValidWhoTarget(btn, key)
    if not self:IsOpen() then return false end
    local owner = btn._owner
    if btn == self.whoSelectedBtn then
        if owner == "contacts" then
            local r = contacts:Get(key)
            return r ~= nil and btn._identity == r and self.selectedContact == r and contacts:Matches(r, self.contactFilters)
        end
        return self.selectedApplicant ~= nil and self.selectedApplicant == btn._identity and ns.WhisperTracker.candidates[key] == btn._identity
    end
    if btn == self.whoNextBtn then
        if queue:PeekNext(owner) ~= key then return false end
        if owner == "contacts" then
            local r = contacts:Get(key)
            return r ~= nil and btn._identity == r and contacts:Matches(r, self.contactFilters)
        end
        return ns.WhisperTracker.candidates[key] == btn._identity
    end
    return false
end

-- Returns the secure button name to route gamepad X (PAD3) to, if armed.
function UI:GetGamepadWhoButtonName()
    if not self:IsOpen() or not gamepadNavEnabled() or self:IsMenuOpen() then return nil end
    if self.whoSelectedBtn and self.whoSelectedBtn:IsEnabled() and self.whoSelectedBtn._targetName then
        return "MansaberToolsWhoSelectedButton"
    end
    if self.whoNextBtn and self.whoNextBtn:IsEnabled() and self.whoNextBtn._targetName then
        return "MansaberToolsWhoNextButton"
    end
    return nil
end

-- === Tooltips ===

local function showApplicantTooltip(row, c)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local title = ns.FormatClassColor(c.class, c.displayName)
    if c.level then title = title .. " |cffcccccc(Lv " .. tostring(c.level) .. ")|r" end
    GameTooltip:AddLine(title)

    local status = not c.isFake and ns.Roster and ns.Roster.status[c.key]
    if status then GameTooltip:AddLine("Status · " .. status, 1, 0.8, 0.3) end
    local contactDesc = not c.isFake and contacts:Describe(c.key)
    if contactDesc then GameTooltip:AddLine(contactDesc, 0.45, 0.9, 1, true) end
    if not c.isFake and ns.Listings then
        for _, item in ipairs(ns.Listings:Evidence(c.name)) do
            GameTooltip:AddLine(ns.Listings:Describe(item), 0.49, 0.88, 1, true)
        end
    end

    local meta = {}
    if c.race then meta[#meta + 1] = c.race end
    if c.classLocalized then meta[#meta + 1] = c.classLocalized end
    if c.role then meta[#meta + 1] = "Role: " .. c.role end
    if #meta > 0 then GameTooltip:AddLine(table.concat(meta, " · "), 0.8, 0.8, 0.8) end

    local guildDisplay = c.guild == nil and "Unknown (needs /who)" or (c.guild == "" and "<None>" or ("<" .. c.guild .. ">"))
    if c.staleGuild and c.staleGuild ~= "" then
        guildDisplay = string.format("|cffffca28Stale: <%s> (%s)|r", c.staleGuild, ns.FormatAge(c.guildUpdatedAt))
    elseif c.guild ~= nil and c.guildUpdatedAt then
        guildDisplay = guildDisplay .. " |cff888888(" .. ns.FormatAge(c.guildUpdatedAt) .. ")|r"
    end
    GameTooltip:AddDoubleLine("Guild:", guildDisplay, 0.7, 0.7, 0.7, 1, 1, 1)

    local locDisplay
    if c.zone and c.zone ~= "" then
        locDisplay = c.zone .. (c.zoneUpdatedAt and (" |cff888888(" .. ns.FormatAge(c.zoneUpdatedAt) .. ")|r") or "")
    elseif c.staleZone and c.staleZone ~= "" then
        locDisplay = "|cffffca28Stale: " .. c.staleZone .. " (" .. ns.FormatAge(c.staleZoneAt) .. ")|r"
    else
        locDisplay = "Unknown (needs /who)"
    end
    GameTooltip:AddDoubleLine("Location:", locDisplay, 0.7, 0.7, 0.7, 1, 1, 1)

    if c.facts and c.facts.travel and c.facts.travel.label then
        GameTooltip:AddDoubleLine("Distance:", c.facts.travel.label, 0.7, 0.7, 0.7, 0.6, 0.9, 1)
    end
    if c.facts and c.facts.language then
        GameTooltip:AddDoubleLine("Language:", c.facts.language.code .. " (" .. c.facts.language.classification .. ")", 0.7, 0.7, 0.7, 1, 0.85, 0.45)
    end

    local note = not c.isFake and ns.Cache:GetPlayerNote(c.displayName) or nil
    if note then GameTooltip:AddDoubleLine("Note:", note, 1, 0.82, 0, 0.55, 0.95, 1) end

    if c.whispers and #c.whispers > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Whispers:", 1, 0.82, 0)
        for i = 1, #c.whispers do
            local w = c.whispers[i]
            local ts = date("%H:%M:%S", w.timestamp or time())
            GameTooltip:AddLine("|cff888888[" .. ts .. "]|r " .. tostring(w.text), 1, 0.65, 0.9, true)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cff888888Right-click or press Y for actions|r")
    GameTooltip:Show()
end

local function showContactTooltip(row, r)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local e = ns.Cache:Get(r.name) or {}
    GameTooltip:AddLine((r.pinned and "|cffffd264*|r " or "") .. ns.FormatClassColor(e.class, r.name))
    GameTooltip:AddLine(r.role .. " · " .. r.preference .. (r.tags ~= "" and (" · " .. r.tags) or ""), 0.8, 0.85, 0.9)
    GameTooltip:AddLine(contacts:Presence(r), 0.7, 0.9, 1)
    local note = ns.Cache:GetPlayerNote(r.name)
    if note and note ~= "" then GameTooltip:AddDoubleLine("Note:", note, 1, 0.82, 0, 0.55, 0.95, 1) end
    if ns.Listings then
        for _, item in ipairs(ns.Listings:Evidence(r.name)) do
            GameTooltip:AddLine(ns.Listings:Describe(item), 0.49, 0.88, 1, true)
        end
    end
    GameTooltip:Show()
end

local function formatApplicantInfo(c)
    local parts = {}
    if c.inGroup then
        parts[#parts + 1] = "|cff66bb6aIn Group|r"
    elseif c.withdrawn then
        parts[#parts + 1] = "|cff9e9e9eWithdrew|r"
    elseif ns.Roster and ns.Roster.pending[c.key] then
        parts[#parts + 1] = "|cffffd264Pending|r"
    end
    if c.facts then
        if c.facts.sameGuild then parts[#parts + 1] = "|cff66bb6aGuild|r" end
        if c.facts.levelFit == "very_low" then parts[#parts + 1] = "|cffff6b6bLow Lv|r"
        elseif c.facts.levelFit == "low" then parts[#parts + 1] = "|cffffca28Under Lv|r" end
        if c.facts.language then
            local code = c.facts.language.code
            if c.facts.language.isNonEn then
                parts[#parts + 1] = "|cffff9800" .. code .. "|r"
            else
                parts[#parts + 1] = "|cff88d498EN|r"
            end
        end
    end
    if c.whoStatus == "pending" then parts[#parts + 1] = "|cff4fc3f7/who...|r"
    elseif c.whoStatus == "timeout" then parts[#parts + 1] = "|cffff8a65No /who|r"
    elseif c.whoStatus == "not_found" then parts[#parts + 1] = "|cffff8a65Offline?|r" end
    parts[#parts + 1] = "|cff888888" .. ns.WhisperTracker:FormatShortAge(c) .. "|r"
    return table.concat(parts, " · ")
end

-- === Note Dialog & Gamepad-Navigable Action Menu ===

function UI:ShowNoteDialog(targetName)
    if not self.noteDialog then
        local d = ns.CreateWindow("MansaberToolsLFGNoteDialog", 340, 114, { strata = "FULLSCREEN_DIALOG", chrome = "compact" })
        d:SetPoint("CENTER")
        ns.Controller:TrackWindow(d)
        d.title = label(d, "", 14, 12, 300, "GameFontNormal")
        d.eb = ns.CreateInput(d, 304, 22)
        d.eb:SetPoint("TOPLEFT", 18, -38)
        d.eb:SetScript("OnEscapePressed", function() d:Hide() end)
        local function save()
            if d._targetName then ns.Cache:SetPlayerNote(d._targetName, d.eb:GetText() or "") end
            d:Hide()
        end
        d.eb:SetScript("OnEnterPressed", save)
        local saveBtn = ns.CreateSmallButton(d, 74, 22, "Save")
        saveBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        saveBtn:SetScript("OnClick", save)
        local clearBtn = ns.CreateSmallButton(d, 70, 22, "Clear")
        clearBtn:SetPoint("RIGHT", saveBtn, "LEFT", -6, 0)
        clearBtn:SetScript("OnClick", function()
            if d._targetName then ns.Cache:SetPlayerNote(d._targetName, "") end
            d:Hide()
        end)
        local cancelBtn = ns.CreateSmallButton(d, 70, 22, "Cancel")
        cancelBtn:SetPoint("RIGHT", clearBtn, "LEFT", -6, 0)
        cancelBtn:SetScript("OnClick", function() d:Hide() end)
        self.noteDialog = d
    end
    self.noteDialog._targetName = targetName
    self.noteDialog.title:SetText("Note for " .. tostring(targetName))
    self.noteDialog.eb:SetText(ns.Cache:GetPlayerNote(targetName) or "")
    self.noteDialog:Show()
    self.noteDialog.eb:SetFocus()
end

function UI:PaintMenuHighlight()
    if not self.contextMenu then return end
    for i, entry in ipairs(self.menuEntries) do
        local item = self.contextMenu.items[i]
        if item and item:IsShown() and not entry.header then
            if i == self.menuIndex then
                item:SetBackdropColor(0.28, 0.52, 0.82, 0.55)
            else
                item:SetBackdropColor(0, 0, 0, 0)
            end
        end
    end
end

function UI:MoveMenu(delta)
    local n = #self.menuEntries
    if n == 0 then return false end
    local idx = self.menuIndex
    for _ = 1, n do
        idx = ((idx - 1 + delta) % n) + 1
        if self.menuEntries[idx] and not self.menuEntries[idx].header then
            self.menuIndex = idx
            self:PaintMenuHighlight()
            return true
        end
    end
    return false
end

function UI:ActivateMenu()
    local e = self.menuEntries[self.menuIndex]
    if not e or e.header or not e.fn then return false end
    local fn = e.fn
    self:CloseMenu()
    fn()
    return true
end

function UI:OpenActionMenu(entries, anchorFrame)
    if not entries or #entries == 0 then return end
    if self.details and GameTooltip then GameTooltip:Hide(); self.details = nil end
    if not self.contextCatcher then
        local catcher = CreateFrame("Button", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN")
        catcher:Hide()
        catcher:SetScript("OnClick", function() self:CloseMenu() end)
        ns.Controller:TrackWindow(catcher)

        local m = CreateFrame("Frame", "MansaberToolsLFGContextMenu", catcher, "BackdropTemplate")
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetBackdrop(ns.Backdrop.window)
        m:SetBackdropColor(ns.Palette.popup[1], ns.Palette.popup[2], ns.Palette.popup[3], ns.Palette.popup[4])
        m:SetBackdropBorderColor(ns.Palette.border[1], ns.Palette.border[2], ns.Palette.border[3], ns.Palette.border[4])
        ns.DecorateWindow(m, { chrome = "compact", cornerSize = 26 })
        m:EnableMouse(true)
        m:SetClampedToScreen(true)
        m.items = {}
        self.contextCatcher = catcher
        self.contextMenu = m
    end

    self.menuEntries = entries
    self.menuIndex = 1
    for i, e in ipairs(entries) do
        if not e.header then self.menuIndex = i; break end
    end

    local m = self.contextMenu
    local y = -8
    for i, e in ipairs(entries) do
        local item = m.items[i]
        if not item then
            item = CreateFrame("Button", nil, m, "BackdropTemplate")
            item:SetHeight(21)
            item:SetBackdrop(ns.Backdrop.flat)
            item.text = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            item.text:SetPoint("LEFT", 10, 0)
            item.text:SetPoint("RIGHT", -10, 0)
            item.text:SetJustifyH("LEFT")
            item.text:SetWordWrap(false)
            m.items[i] = item
        end
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", 6, y)
        item:SetPoint("TOPRIGHT", -6, y)
        if e.header then
            item:Disable()
            item:SetBackdropColor(0, 0, 0, 0)
            item.text:SetText("|cffffd147" .. e.header .. "|r")
            item:SetScript("OnEnter", nil)
            item:SetScript("OnLeave", nil)
            item:SetScript("OnClick", nil)
            y = y - 20
        else
            item:Enable()
            local col = e.color or { 0.92, 0.92, 0.92 }
            item.text:SetTextColor(col[1], col[2], col[3])
            item.text:SetText(e.label)
            local idx = i
            item:SetScript("OnEnter", function()
                self.menuIndex = idx
                self:PaintMenuHighlight()
            end)
            item:SetScript("OnClick", function()
                self.menuIndex = idx
                self:ActivateMenu()
            end)
            y = y - 22
        end
        item:Show()
    end
    for i = #entries + 1, #m.items do m.items[i]:Hide() end
    m:SetSize(232, math.abs(y) + 8)
    m:ClearAllPoints()
    if anchorFrame then
        m:SetPoint("TOPLEFT", anchorFrame, "TOPRIGHT", 6, 0)
    else
        local scale = UIParent:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (cx / scale) + 4, (cy / scale) - 4)
    end
    self:PaintMenuHighlight()
    self.contextCatcher:Show()
    self:UpdateBottomBar()
    ns:Emit("ROUTE_REFRESH")
end

function UI:ShowContextMenu(c, anchorFrame)
    if not c or c.isFake or ns.WhisperTracker.candidates[c.key] ~= c then return end
    local entries = { { header = c.displayName } }
    if ns.Roster:CanInvite(c) then
        entries[#entries + 1] = { label = "Invite to Group", color = { 0.45, 0.92, 0.55 }, fn = function()
            if ns.WhisperTracker.candidates[c.key] == c then ns:InvitePlayer(c) end
        end }
    end
    entries[#entries + 1] = { label = "Whisper Player", fn = function()
        if ns.WhisperTracker.candidates[c.key] == c and ChatFrame_SendTell then ChatFrame_SendTell(c.name) end
    end }
    entries[#entries + 1] = { label = contacts:Get(c.displayName) and "View in Contacts" or "Pin Private Contact", fn = function()
        if ns.WhisperTracker.candidates[c.key] ~= c then return end
        local r = contacts:Get(c.displayName) or contacts:Pin(c.displayName)
        if r then
            self:SelectTab("contacts")
            self:SelectContact(r)
        end
    end }
    entries[#entries + 1] = { label = "Set / Edit Note...", fn = function()
        if ns.WhisperTracker.candidates[c.key] == c then self:ShowNoteDialog(c.displayName) end
    end }
    if ns.Enabled("ignore") and ns.IgnoreDB then
        entries[#entries + 1] = { label = "Ignore Player", color = { 0.95, 0.45, 0.45 }, fn = function()
            if ns.WhisperTracker.candidates[c.key] ~= c then return end
            local ok, err = ns.IgnoreDB:AddPlayer(c.displayName, { source = "manual" })
            if not ok then ns.Print(err) end
        end }
        if c.guild and c.guild ~= "" and not ns.IgnoreDB:IsOwnGuild(c.guild) then
            local g = c.guild
            entries[#entries + 1] = { label = "Ignore Guild <" .. g .. ">", color = { 0.95, 0.45, 0.45 }, fn = function()
                if ns.WhisperTracker.candidates[c.key] ~= c then return end
                local ok, err = ns.IgnoreDB:AddGuild(g, { source = "manual", force = true })
                if not ok then ns.Print(err) end
            end }
        end
    end
    entries[#entries + 1] = { label = "Dismiss", fn = function() ns.WhisperTracker:Dismiss(c.key) end }
    self:OpenActionMenu(entries, anchorFrame)
end

function UI:ShowContactContextMenu(r, anchorFrame)
    if not r or contacts:Get(r.name) ~= r then return end
    local entries = { { header = r.name } }
    if ns.Roster:CanInvite(r) then
        entries[#entries + 1] = { label = "Invite to Group", color = { 0.45, 0.92, 0.55 }, fn = function()
            if contacts:Get(r.name) == r then ns:InvitePlayer(r) end
        end }
    end
    if contacts:CanAct(ns.NormalizeKey(r.name)) then
        entries[#entries + 1] = { label = "Whisper Player", fn = function()
            if contacts:Get(r.name) == r and ChatFrame_SendTell then ChatFrame_SendTell(r.name:gsub(" ", "-")) end
        end }
    end
    entries[#entries + 1] = { label = "Queue Filtered /who", fn = function()
        queue:Shortlist(self.contactList, "contacts")
        self:UpdateBottomBar()
    end }
    entries[#entries + 1] = { label = r.preference == "Preferred" and "Clear Preferred" or "Mark Preferred", fn = function()
        if contacts:Get(r.name) == r then
            contacts:Edit(r, r.tags, r.role, r.preference == "Preferred" and "Neutral" or "Preferred", nil)
            self:SelectContact(r)
        end
    end }
    entries[#entries + 1] = { label = r.pinned and "Unpin Contact" or "Pin Contact", fn = function()
        if contacts:Get(r.name) ~= r then return end
        if r.pinned then contacts:Unpin(r) else contacts:Pin(r.name) end
    end }
    entries[#entries + 1] = { label = "Delete Contact", color = { 0.95, 0.45, 0.45 }, fn = function()
        if contacts:Get(r.name) == r then contacts:Delete(r) end
    end }
    self:OpenActionMenu(entries, anchorFrame)
end

-- === Selection, Filtering & Refresh ===

function UI:CancelPress()
    for _, b in ipairs({ self.whoNextBtn, self.whoSelectedBtn, self.inviteBtn, self.whisperBtn, self.actionBtn }) do
        if b then b._pressed = nil end
    end
    self.confirmDelete = nil
    if self.deleteContactBtn then self.deleteContactBtn:SetText("Delete") end
end

function UI:SelectApplicant(c)
    if self.details then
        if GameTooltip then GameTooltip:Hide() end
        self.details = nil
    end
    self.selectedApplicant = (c and not inCombat() and ns.WhisperTracker.candidates[c.key] == c) and c or nil
    self.focusRow = nil
    self:RefreshApplicants()
    if self.focusRow and self.appScroll then
        for i, row in ipairs(self.applicantRows) do
            if row == self.focusRow then
                local top = (i - 1) * ROW_H
                local offset, height = self.appScroll:GetVerticalScroll(), self.appScroll:GetHeight()
                if top < offset then
                    self.appScroll:SetVerticalScroll(top)
                elseif top + ROW_H > offset + height then
                    self.appScroll:SetVerticalScroll(top + ROW_H - height)
                end
                break
            end
        end
    end
    self:UpdateBottomBar()
    ns:Emit("ROUTE_REFRESH")
end

function UI:SelectContact(r)
    self:CancelPress()
    if self.details then
        if GameTooltip then GameTooltip:Hide() end
        self.details = nil
    end
    self.selectedContact = (r and contacts:Get(r.name) == r) and r or nil
    local cur = self.selectedContact
    self.editRole = cur and cur.role or "Any"
    self.editPref = cur and cur.preference or "Neutral"
    if self.contactTagsBox then self.contactTagsBox:SetText(cur and cur.tags or "") end
    self.savedNote = cur and ns.Cache:GetPlayerNote(cur.name) or ""
    if self.contactNoteBox then self.contactNoteBox:SetText(self.savedNote) end
    self:RefreshContacts()
    self:UpdateBottomBar()
    ns:Emit("ROUTE_REFRESH")
end

function UI:SelectTab(tab)
    if tab ~= "applicants" and tab ~= "contacts" then tab = "applicants" end
    self.activeTab = tab
    self:CloseMenu()
    self:CancelPress()
    if self.details and GameTooltip then GameTooltip:Hide(); self.details = nil end
    if self.frame then
        styleTab(self.tabApplicantsBtn, tab == "applicants")
        styleTab(self.tabContactsBtn, tab == "contacts")
        self.applicantsPanel:SetShown(tab == "applicants")
        self.contactsPanel:SetShown(tab == "contacts")
        self.clearBtn:SetShown(tab == "applicants")
    end
    self:RefreshAll()
    ns:Emit("ROUTE_REFRESH")
end

function UI:FilterContacts()
    if not self.frame then return end
    if inCombat() then self._filterDirty = true; return end
    self.contactPage = 1
    self._filterDirty = nil
    local text = strtrim(self.contactSearchBox:GetText() or "")
    self.contactFilters.search = text ~= "" and text or nil
    queue:Shortlist({}, "contacts")
    self:SelectContact(nil)
end

function UI:RefreshHeader()
    if not self.frame or inCombat() then return end
    local lfgTxt = ns.GroupFinder and ns.GroupFinder:GetStatusText() or "Not Listed"
    local rosterTxt = ns.Roster and ns.Roster:Summary() or ""
    local listed = ns.GroupFinder and ns.GroupFinder:IsListed()
    local prefix = listed and ("|cff66bb6a" .. lfgTxt .. "|r") or ("|cff9e9e9e" .. lfgTxt .. "|r")
    self.statusLine:SetText(rosterTxt ~= "" and (prefix .. "   ·   " .. rosterTxt) or prefix)

    local appCount = #ns.WhisperTracker:GetCandidates()
    local conCount = 0
    for _ in pairs(ns.db and ns.db.contacts or {}) do conCount = conCount + 1 end
    self.tabApplicantsBtn:SetText(appCount > 0 and string.format("Applicants (%d)", appCount) or "Applicants")
    self.tabContactsBtn:SetText(conCount > 0 and string.format("Contacts (%d)", conCount) or "Contacts")
end

local function createApplicantRow(parent, idx)
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(ROW_H)
    row:SetBackdrop(ns.Backdrop.flat)
    row:EnableMouse(true)
    row._baseAlpha = (idx % 2 == 0) and 0.08 or 0.03
    row:SetBackdropColor(1, 1, 1, row._baseAlpha)
    row:SetScript("OnEnter", function(selfRow)
        if selfRow._candidate ~= UI.selectedApplicant then selfRow:SetBackdropColor(0.3, 0.55, 0.85, 0.22) end
        if selfRow._candidate then showApplicantTooltip(selfRow, selfRow._candidate) end
    end)
    row:SetScript("OnLeave", function(selfRow)
        if selfRow._candidate == UI.selectedApplicant then
            selfRow:SetBackdropColor(0.08, 0.56, 0.86, 0.58)
        else
            selfRow:SetBackdropColor(1, 1, 1, selfRow._baseAlpha)
        end
        GameTooltip:Hide()
    end)
    row:SetScript("OnMouseUp", function(selfRow, btn)
        if btn == "LeftButton" and selfRow._candidate and not inCombat() then
            UI:SelectApplicant(selfRow._candidate)
        elseif btn == "RightButton" and selfRow._candidate then
            GameTooltip:Hide()
            UI:ShowContextMenu(selfRow._candidate)
        end
    end)
    local prev
    for i = 1, #COLUMNS do
        local col = COLUMNS[i]
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if prev then fs:SetPoint("LEFT", prev, "RIGHT", 6, 0) else fs:SetPoint("LEFT", 8, 0) end
        fs:SetWidth(col.width)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        row[col.key .. "Text"] = fs
        prev = fs
    end
    return row
end

function UI:RefreshApplicants()
    if not self.frame or inCombat() then return end
    local all = ns.WhisperTracker:GetCandidates()
    local filtered = {}
    local counts = { ALL = #all, Tank = 0, Healer = 0, DPS = 0, Needed = 0 }
    for _, c in ipairs(all) do
        if counts[c.role] ~= nil then counts[c.role] = counts[c.role] + 1 end
        local isNeeded = ns.Roster and ns.Roster:Needed(c)
        if isNeeded then counts.Needed = counts.Needed + 1 end
        if self.roleFilter == "ALL" or (self.roleFilter == "Needed" and isNeeded) or c.role == self.roleFilter then
            filtered[#filtered + 1] = c
        end
    end
    self.applicantList = filtered

    for _, btn in ipairs(self.roleFilterBtns) do
        local n = counts[btn._filterKey] or 0
        btn:SetText(n > 0 and string.format("%s (%d)", btn._baseLabel, n) or btn._baseLabel)
        styleTab(btn, btn._filterKey == self.roleFilter)
    end

    local kept = false
    for i, c in ipairs(filtered) do
        local row = self.applicantRows[i]
        if not row then
            row = createApplicantRow(self.appContent, i)
            row:SetPoint("TOPLEFT", 0, -((i - 1) * ROW_H))
            row:SetPoint("TOPRIGHT", 0, -((i - 1) * ROW_H))
            self.applicantRows[i] = row
        end
        row._candidate = c
        local badge = ""
        if not c.isFake then
            local rec = contacts:Get(c.key)
            if rec then
                badge = rec.preference == "Preferred" and "|cff66ee88[+]|r "
                    or rec.preference == "Avoid" and "|cffff6b6b[!]|r "
                    or "|cff4fc3f7[C]|r "
            end
        end
        local lv = c.level and (" |cffbbbbbb" .. c.level .. "|r") or ""
        row.nameText:SetText(badge .. ns.FormatClassColor(c.class, c.displayName) .. lv)
        local roleText = c.role or "?"
        if ns.Roster and ns.Roster:Needed(c) then roleText = "|cff66ee88" .. roleText .. "|r" end
        row.roleText:SetText(roleText)
        row.guildText:SetText(c.guild == nil and "|cff777777—|r" or (c.guild == "" and "|cff777777<None>|r" or ("<" .. c.guild .. ">")))

        local loc = c.zone and c.zone ~= "" and c.zone
            or (c.staleZone and ("|cffffca28" .. c.staleZone .. "*|r") or "|cff777777—|r")
        if c.facts and c.facts.travel and c.facts.travel.label and c.zone and c.zone ~= "" then
            loc = loc .. " |cff80d8ff(" .. c.facts.travel.label .. ")|r"
        end
        row.zoneText:SetText(loc)
        row.infoText:SetText(formatApplicantInfo(c))

        if c == self.selectedApplicant then
            kept = true
            self.focusRow = row
            row:SetBackdropColor(0.08, 0.56, 0.86, 0.58)
        else
            row:SetBackdropColor(1, 1, 1, row._baseAlpha)
        end
        row:SetAlpha((c.withdrawn or ns.WhisperTracker:IsStale(c)) and 0.55 or 1.0)
        row:Show()
    end
    for i = #filtered + 1, #self.applicantRows do
        self.applicantRows[i]._candidate = nil
        self.applicantRows[i]:Hide()
    end
    if self.selectedApplicant and not kept then
        self.selectedApplicant = nil
        self.focusRow = nil
    end
    self.appContent:SetHeight(math.max(1, #filtered * ROW_H))
    self.appEmptyText:SetShown(#filtered == 0)
end

local function detailLine(value, at)
    return value and ((value == "" and "No guild" or value) .. " · " .. ns.FormatAge(at)) or "Unknown"
end

function UI:RefreshContacts(tick)
    if not self.frame or inCombat() then return end
    local list = self.contactList
    if not tick or self.contactFilters.listed then
        list = contacts:List(self.contactFilters)
        self.contactList = list
        for i, item in ipairs(list) do
            if item == self.selectedContact then self.contactPage = math.ceil(i / CONTACT_PAGE); break end
        end
        for i = #queue.queue, 1, -1 do
            local key = queue.queue[i]
            if queue.owners[key] and queue.owners[key].contacts then
                local item = contacts:Get(key)
                if not item or not contacts:Matches(item, self.contactFilters) then
                    queue:Cancel(key, "contacts")
                end
            end
        end
    end
    local pages = math.max(1, math.ceil(#list / CONTACT_PAGE))
    self.contactPage = math.min(pages, math.max(1, self.contactPage))
    local r = self.selectedContact
    if r and (contacts:Get(r.name) ~= r or not contacts:Matches(r, self.contactFilters)) then
        self.selectedContact = nil
        r = nil
    end

    self.contactFocusRow = nil
    for i, row in ipairs(self.contactRows) do
        local item = list[(self.contactPage - 1) * CONTACT_PAGE + i]
        row._record = item
        row:SetShown(item ~= nil)
        if item then
            local e = ns.Cache:Get(item.name) or {}
            row.title:SetText((item.pinned and "|cffffd264*|r " or "") .. ns.FormatClassColor(e.class, item.name))
            row.meta:SetText(item.role .. " · " .. item.preference)
            row.presence:SetText(contacts:Presence(item))
            row.listing:SetText(ns.Listings and ns.Listings:Summary(item.name) or "")
            if item == r then
                self.contactFocusRow = row
                row:SetBackdropColor(ns.Palette.rowActive[1], ns.Palette.rowActive[2], ns.Palette.rowActive[3], ns.Palette.rowActive[4])
            else
                local bg = (i % 2 == 0) and ns.Palette.rowEven or ns.Palette.rowOdd
                row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
            end
        end
    end

    self.cPrefBtn:SetText(self.contactFilters.preferred and "Pref: On" or "Preferred")
    ns.SetButtonActive(self.cPrefBtn, self.contactFilters.preferred == true)
    local lm = self.contactFilters.listed or "All"
    self.cListedBtn:SetText(lm == "All" and "Listed: All" or ("Listed: " .. lm))
    self.cRoleBtn:SetText("Role: " .. (self.contactFilters.role or "Any"))
    self.cPagesText:SetText(string.format("%d · %d/%d", #list, self.contactPage, pages))
    self.cPrevBtn:SetEnabled(self.contactPage > 1)
    self.cNextBtn:SetEnabled(self.contactPage < pages)
    self.cScopeText:SetText(ns.Listings and ns.Listings:Scope() or "")

    self.editRoleBtn:SetText(self.editRole or "Any")
    self.editPrefBtn:SetText(self.editPref or "Neutral")
    self.pinContactBtn:SetText(r and r.pinned and "Unpin" or "Pin")
    for _, b in ipairs({ self.saveContactBtn, self.pinContactBtn, self.deleteContactBtn, self.editRoleBtn, self.editPrefBtn }) do
        b:SetEnabled(r ~= nil)
    end
    self.contactTagsBox:SetEnabled(r ~= nil)
    self.contactNoteBox:SetEnabled(r ~= nil)
    self.cSelectedName:SetText(r and r.name or "Select a contact")
    if r then
        local e = ns.Cache:Get(r.name) or {}
        local blocked = ns:IsPlayerBlocked(ns.NormalizeKey(r.name))
        self.cInfoText:SetText((blocked and "|cffff7777Ignored|r · " or "")
            .. (e.classLocalized or e.class or "Unknown class")
            .. "\nGuild: " .. detailLine(e.guild, e.guildUpdatedAt)
            .. "\nZone: " .. detailLine(e.zone, e.zoneUpdatedAt)
            .. "\n" .. contacts:Presence(r))
        local lines = {}
        if ns.Listings then
            for _, item in ipairs(ns.Listings:Evidence(r.name)) do lines[#lines + 1] = ns.Listings:Describe(item) end
        end
        self.cSourcesText:SetText(#lines > 0 and table.concat(lines, "\n") or "")
    else
        self.cInfoText:SetText("Pin players via the box above, right-click an applicant, or right-click a party/target frame.")
        self.cSourcesText:SetText("")
    end
end

function UI:UpdateWhoButtons()
    if not self.frame or inCombat() then return end
    local owner = self:ActiveOwner()
    local count = queue:GetCount(owner)
    local rem = queue:GetCooldownRemaining()
    local pending = queue:IsPending()
    local ready = self:IsOpen() and queue:CanRunNow()

    local _, nextName = queue:PeekNext(owner)
    if pending then
        self.whoNextBtn:SetText("Querying...")
    elseif rem > 0 then
        self.whoNextBtn:SetText(string.format("Who Next (%d) %.1fs", count, rem))
    else
        self.whoNextBtn:SetText(string.format("Who Next (%d)", count))
    end
    local prevNext = self.whoNextBtn._targetName
    queue:ArmSecureWho(self.whoNextBtn, ready and nextName or nil, owner)

    local sel = self:SelectedPerson()
    local selName = nil
    if ready and sel then
        if owner == "contacts" then
            if contacts:Get(sel.name) == sel and contacts:CanAct(ns.NormalizeKey(sel.name)) then selName = sel.name end
        elseif ns.WhisperTracker.candidates[sel.key] == sel and ns.WhisperTracker:CanLookup(sel.key) then
            selName = sel.displayName
        end
    end
    local prevSel = self.whoSelectedBtn._targetName
    queue:ArmSecureWho(self.whoSelectedBtn, selName, owner)

    if prevNext ~= self.whoNextBtn._targetName or prevSel ~= self.whoSelectedBtn._targetName then
        ns:Emit("ROUTE_REFRESH")
    end
end

function UI:UpdateBottomBar()
    if not self.frame or inCombat() then return end
    self:UpdateWhoButtons()
    local sel = self:SelectedPerson()
    local isContacts = self.activeTab == "contacts"
    local canAct = sel ~= nil and ns.Roster:Eligible(sel)
    self.inviteBtn:SetEnabled(canAct and ns.Roster:CanInvite(sel))
    self.whisperBtn:SetEnabled(canAct)
    if isContacts then
        self.actionBtn:SetText("Queue Filtered")
        self.actionBtn:SetEnabled(#self.contactList > 0)
    else
        self.actionBtn:SetText("Dismiss")
        self.actionBtn:SetEnabled(sel ~= nil)
    end
    if self:IsMenuOpen() then
        self.bottomStatus:SetText("|cffffd147D-Pad|r Move  ·  |cffffd147A|r Select  ·  |cffffd147B|r Back")
    elseif gamepadNavEnabled() then
        self.bottomStatus:SetText("|cffffd147D-Pad|r Nav  ·  |cffffd147LB/RB|r Tabs  ·  |cffffd147A|r Details  ·  |cffffd147X|r Who  ·  |cffffd147Y|r Actions  ·  |cffffd147B|r Back   |cff8fa6c9(" .. tostring(queue.lastStatus or "Idle") .. ")|r")
    else
        local selLabel = sel and ("|cffffd147" .. (sel.displayName or sel.name) .. "|r") or "No selection"
        self.bottomStatus:SetText(selLabel .. "   ·   " .. tostring(queue.lastStatus or "Idle"))
    end
end

function UI:RefreshAll(tick)
    if not self.frame or not self.frame:IsShown() or inCombat() then return end
    self:RefreshHeader()
    if self.activeTab == "applicants" then
        self:RefreshApplicants()
    else
        self:RefreshContacts(tick)
    end
    self:UpdateBottomBar()
end

-- === Native Gamepad & Keyboard Navigation ===

function UI:ToggleDetails()
    local show = not self.details
    if GameTooltip then GameTooltip:Hide() end
    self.details = nil
    if not show then return end
    if self.activeTab == "applicants" then
        if not self.selectedApplicant and #self.applicantList > 0 then
            self:SelectApplicant(self.applicantList[1])
        end
        if self.selectedApplicant and self.focusRow then
            showApplicantTooltip(self.focusRow, self.selectedApplicant)
            self.details = true
        end
    else
        if not self.selectedContact and #self.contactList > 0 then
            self:SelectContact(self.contactList[1])
        end
        if self.selectedContact and self.contactFocusRow then
            showContactTooltip(self.contactFocusRow, self.selectedContact)
            self.details = true
        end
    end
end

function UI:MoveSelection(step)
    if self.activeTab == "applicants" then
        local n = #self.applicantList
        if n == 0 then return false end
        local idx = step == 1 and 0 or (n + 1)
        for i, c in ipairs(self.applicantList) do
            if c == self.selectedApplicant then idx = i; break end
        end
        idx = math.min(n, math.max(1, idx + step))
        self:SelectApplicant(self.applicantList[idx])
        return true
    else
        local n = #self.contactList
        if n == 0 then return false end
        local idx = step == 1 and (self.contactPage - 1) * CONTACT_PAGE or math.min(self.contactPage * CONTACT_PAGE, n) + 1
        for i, r in ipairs(self.contactList) do
            if r == self.selectedContact then idx = i; break end
        end
        idx = ((idx - 1 + step) % n) + 1
        self.contactPage = math.ceil(idx / CONTACT_PAGE)
        self:SelectContact(self.contactList[idx])
        return true
    end
end

function UI:CycleFilter(step)
    step = step or 1
    if self.activeTab == "applicants" then
        self.roleFilter = cycle({ "ALL", "Tank", "Healer", "DPS", "Needed" }, self.roleFilter, step)
        self:RefreshApplicants()
        self:UpdateBottomBar()
    else
        local pages = math.max(1, math.ceil(#self.contactList / CONTACT_PAGE))
        if pages > 1 then
            self.contactPage = ((self.contactPage - 1 + step) % pages) + 1
            self:SelectContact(self.contactList[(self.contactPage - 1) * CONTACT_PAGE + 1])
        else
            self.contactFilters.role = cycle(contacts.roles, self.contactFilters.role or "Any", step)
            self:FilterContacts()
        end
    end
end

function UI:OpenSelectedMenu()
    if self.activeTab == "applicants" then
        if not self.selectedApplicant and #self.applicantList > 0 then
            self:SelectApplicant(self.applicantList[1])
        end
        if self.selectedApplicant and not self.selectedApplicant.isFake then
            self:ShowContextMenu(self.selectedApplicant, self.focusRow)
            return true
        end
    else
        if not self.selectedContact and #self.contactList > 0 then
            self:SelectContact(self.contactList[1])
        end
        if self.selectedContact then
            self:ShowContactContextMenu(self.selectedContact, self.contactFocusRow)
            return true
        end
    end
    return false
end

function UI:StepBack()
    if self:CloseMenu() then return true end
    if self.details then
        if GameTooltip then GameTooltip:Hide() end
        self.details = nil
        return true
    end
    if self:SelectedPerson() then
        if self.activeTab == "contacts" then self:SelectContact(nil) else self:SelectApplicant(nil) end
        return true
    end
    self:Hide()
    return true
end

-- Native gamepad handler: works directly with D-Pad, LB/RB, A/X/Y/B without Steam overlays.
function UI:HandleGamePad(button)
    if not self:IsOpen() or not gamepadNavEnabled() or inCombat() or ns.IsTyping() then
        return false
    end
    if self:IsMenuOpen() then
        if button == "PADDUP" then return self:MoveMenu(-1)
        elseif button == "PADDDOWN" then return self:MoveMenu(1)
        elseif button == "PAD1" then return self:ActivateMenu()
        elseif button == "PAD2" or button == "PAD4" then return self:CloseMenu()
        elseif button == "PADDLEFT" or button == "PADDRIGHT" or button == "PAD3" then return true end
        return false
    end

    if button == "PADDUP" then
        self:MoveSelection(-1)
        return true
    elseif button == "PADDDOWN" then
        self:MoveSelection(1)
        return true
    elseif button == "PADDLEFT" then
        self:CycleFilter(-1)
        return true
    elseif button == "PADDRIGHT" then
        self:CycleFilter(1)
        return true
    elseif button == "PADLSHOULDER" or button == "PADRSHOULDER" then
        self:SelectTab(self.activeTab == "applicants" and "contacts" or "applicants")
        return true
    elseif button == "PAD1" then
        self:ToggleDetails()
        return true
    elseif button == "PAD4" then
        self:OpenSelectedMenu()
        return true
    elseif button == "PAD3" then
        -- When a Who button is armed, Controller routes PAD3 securely; consume when unarmed so spells don't fire.
        return self:GetGamepadWhoButtonName() == nil
    elseif button == "PAD2" then
        return self:StepBack()
    end
    return false
end

-- Optional keyboard/legacy press handler
function UI:Navigate(action)
    if not self:IsOpen() or inCombat() or ns.IsTyping() then return end
    if self:IsMenuOpen() then
        if action == "BACK" then self:CloseMenu()
        elseif action == "PREVIOUS_ROW" then self:MoveMenu(-1)
        elseif action == "NEXT_ROW" then self:MoveMenu(1)
        elseif action == "DETAILS" then self:ActivateMenu() end
        return
    end
    if action == "BACK" then
        self:StepBack()
    elseif action == "INVITE_SELECTED" then
        local person = self:SelectedPerson()
        if person then ns:InvitePlayer(person) end
    elseif action == "DETAILS" then
        self:ToggleDetails()
    elseif action == "ROLE" then
        self:CycleFilter(1)
    elseif action == "NEXT_ROW" then
        self:MoveSelection(1)
    elseif action == "PREVIOUS_ROW" then
        self:MoveSelection(-1)
    end
end

-- === Window Construction ===

function UI:Build()
    if self.frame or inCombat() then return end

    local f = ns.CreateWindow("MansaberToolsLFGFrame", 790, 486, {
        strata = "HIGH",
        combatSafeDrag = true,
        onDragStop = function(selfFrame)
            if ns.db and ns.db.ui and ns.db.ui.lfg then
                local pt, _, relPt, x, y = selfFrame:GetPoint()
                ns.db.ui.lfg.point, ns.db.ui.lfg.relativePoint = pt, relPt
                ns.db.ui.lfg.x, ns.db.ui.lfg.y = x, y
            end
        end,
    })
    self.frame = f
    ns.Controller:TrackWindow(f)

    local pos = ns.db and ns.db.ui and ns.db.ui.lfg
    f:ClearAllPoints()
    f:SetPoint((pos and pos.point) or "CENTER", UIParent, (pos and pos.relativePoint) or "CENTER", (pos and pos.x) or 0, (pos and pos.y) or 0)

    -- Header bar
    label(f, "|cffffd147Mansaber Tools|r |cff8fa6c9· LFG|r", 14, 12, 190, "GameFontNormalLarge")
    self.statusLine = label(f, "", 206, 15, 390, "GameFontHighlightSmall")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() self:Hide() end)

    local settingsBtn = ns.CreateSmallButton(f, 74, 22, "Settings")
    settingsBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    settingsBtn:SetScript("OnClick", function()
        if ns.SettingsUI then ns.SettingsUI:Show("lfg") end
    end)

    self.clearBtn = ns.CreateSmallButton(f, 56, 22, "Clear")
    self.clearBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -4, 0)
    self.clearBtn:SetScript("OnClick", function() ns.WhisperTracker:ClearCandidates() end)

    -- Tabs row
    self.tabApplicantsBtn = ns.CreateSmallButton(f, 126, 24, "Applicants")
    self.tabApplicantsBtn:SetPoint("TOPLEFT", 14, -38)
    self.tabApplicantsBtn:SetScript("OnClick", function() self:SelectTab("applicants") end)

    self.tabContactsBtn = ns.CreateSmallButton(f, 126, 24, "Contacts")
    self.tabContactsBtn:SetPoint("LEFT", self.tabApplicantsBtn, "RIGHT", 6, 0)
    self.tabContactsBtn:SetScript("OnClick", function() self:SelectTab("contacts") end)

    local hdrRule = ns.CreateDivider(f, 0.65)
    hdrRule:SetPoint("TOPLEFT", 12, -65)
    hdrRule:SetPoint("TOPRIGHT", -12, -65)

    -- === Tab 1: Applicants Panel ===
    local app = CreateFrame("Frame", nil, f)
    app:SetPoint("TOPLEFT", 12, -68)
    app:SetPoint("BOTTOMRIGHT", -12, 62)
    self.applicantsPanel = app

    self.roleFilterBtns = {}
    local ROLE_DEFS = {
        { key = "ALL", label = "All", w = 68 },
        { key = "Tank", label = "Tank", w = 74 },
        { key = "Healer", label = "Heal", w = 74 },
        { key = "DPS", label = "DPS", w = 72 },
        { key = "Needed", label = "Need", w = 78 },
    }
    local prevPill
    for i, def in ipairs(ROLE_DEFS) do
        local btn = ns.CreateSmallButton(app, def.w, 20, def.label)
        if prevPill then btn:SetPoint("LEFT", prevPill, "RIGHT", 4, 0) else btn:SetPoint("TOPLEFT", 2, 0) end
        btn._filterKey = def.key
        btn._baseLabel = def.label
        btn:SetScript("OnClick", function()
            self.roleFilter = def.key
            self:RefreshApplicants()
            self:UpdateBottomBar()
        end)
        self.roleFilterBtns[i] = btn
        prevPill = btn
    end

    local hdrBg = CreateFrame("Frame", nil, app, "BackdropTemplate")
    hdrBg:SetPoint("TOPLEFT", 0, -26)
    hdrBg:SetPoint("TOPRIGHT", 0, -26)
    hdrBg:SetHeight(22)
    hdrBg:SetBackdrop(ns.Backdrop.panel)
    hdrBg:SetBackdropColor(ns.Palette.header[1], ns.Palette.header[2], ns.Palette.header[3], 0.94)
    hdrBg:SetBackdropBorderColor(ns.Palette.subtleBorder[1], ns.Palette.subtleBorder[2], ns.Palette.subtleBorder[3], 0.70)
    local prevCol
    for _, col in ipairs(COLUMNS) do
        local fs = hdrBg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if prevCol then fs:SetPoint("LEFT", prevCol, "RIGHT", 6, 0) else fs:SetPoint("LEFT", 8, 0) end
        fs:SetWidth(col.width)
        fs:SetJustifyH("LEFT")
        fs:SetText(col.label)
        prevCol = fs
    end

    local appScroll = CreateFrame("ScrollFrame", "MansaberToolsLFGAppScroll", app, "UIPanelScrollFrameTemplate")
    appScroll:SetPoint("TOPLEFT", 0, -50)
    appScroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local appContent = CreateFrame("Frame", nil, appScroll)
    appContent:SetSize(740, 1)
    appScroll:SetScrollChild(appContent)
    self.appScroll = appScroll
    self.appContent = appContent

    self.appEmptyText = app:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    self.appEmptyText:SetPoint("CENTER", appScroll, "CENTER", 0, 0)
    self.appEmptyText:SetText("No applicants yet.\nList in Group Finder (or enable Capture Always in Settings) to capture whispers.")

    -- === Tab 2: Contacts Panel ===
    local con = CreateFrame("Frame", nil, f)
    con:SetPoint("TOPLEFT", 12, -68)
    con:SetPoint("BOTTOMRIGHT", -12, 62)
    con:Hide()
    self.contactsPanel = con

    self.contactSearchBox = ns.CreateInput(con, 190, 22)
    self.contactSearchBox:SetPoint("TOPLEFT", 6, -2)
    self.contactSearchBox:SetScript("OnTextChanged", function() self:FilterContacts() end)
    local ph = self.contactSearchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ph:SetPoint("LEFT", 6, 0)
    ph:SetText("Search name, note, tag, guild...")
    self.contactSearchBox:HookScript("OnTextChanged", function(box)
        ph:SetShown(strtrim(box:GetText() or "") == "")
    end)

    self.cPrefBtn = ns.CreateSmallButton(con, 92, 22, "Preferred")
    self.cPrefBtn:SetPoint("LEFT", self.contactSearchBox, "RIGHT", 6, 0)
    self.cPrefBtn:SetScript("OnClick", function()
        self.contactFilters.preferred = not self.contactFilters.preferred
        self:FilterContacts()
    end)

    self.cListedBtn = ns.CreateSmallButton(con, 112, 22, "Listed: All")
    self.cListedBtn:SetPoint("LEFT", self.cPrefBtn, "RIGHT", 4, 0)
    self.cListedBtn:SetScript("OnClick", function()
        self.contactFilters.listed = cycle(ns.Listings.filterModes, self.contactFilters.listed or "All")
        self:FilterContacts()
    end)

    self.cRoleBtn = ns.CreateSmallButton(con, 94, 22, "Role: Any")
    self.cRoleBtn:SetPoint("LEFT", self.cListedBtn, "RIGHT", 4, 0)
    self.cRoleBtn:SetScript("OnClick", function()
        self.contactFilters.role = cycle(contacts.roles, self.contactFilters.role or "Any")
        self:FilterContacts()
    end)

    self.pinNameBox = ns.CreateInput(con, 144, 22)
    self.pinNameBox:SetPoint("TOPRIGHT", -62, -2)
    local pinPh = self.pinNameBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    pinPh:SetPoint("LEFT", 6, 0)
    pinPh:SetText("First Last...")
    self.pinNameBox:HookScript("OnTextChanged", function(box)
        pinPh:SetShown(strtrim(box:GetText() or "") == "")
    end)
    local function doPin()
        self.pinNameBox:ClearFocus()
        local r = contacts:Pin(self.pinNameBox:GetText())
        if not r then return end
        self.pinNameBox:SetText("")
        self.contactSearchBox:SetText("")
        self.contactFilters = {}
        self:FilterContacts()
        self:SelectContact(r)
    end
    self.pinNameBox:SetScript("OnEnterPressed", function() if self:IsOpen() and not inCombat() then doPin() end end)
    local addPinBtn = ns.CreateSmallButton(con, 54, 22, "Pin")
    addPinBtn:SetPoint("LEFT", self.pinNameBox, "RIGHT", 4, 0)
    addPinBtn:SetScript("OnClick", doPin)

    -- Left list (6 compact rows)
    for i = 1, CONTACT_PAGE do
        local row = CreateFrame("Button", nil, con, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 2, -32 - (i - 1) * 48)
        row:SetSize(470, 46)
        row:SetBackdrop(ns.Backdrop.flat)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.title = label(row, "", 8, 4, 300, "GameFontHighlight")
        row.meta = label(row, "", 314, 5, 148, "GameFontNormalSmall")
        row.meta:SetJustifyH("RIGHT")
        row.presence = label(row, "", 8, 19, 454, "GameFontHighlightSmall")
        row.listing = label(row, "", 8, 32, 454, "GameFontHighlightSmall")
        row.listing:SetTextColor(0.49, 0.88, 1)
        row:SetScript("OnClick", function(_, btn)
            if not (self:IsOpen() and not inCombat() and row._record) then return end
            self:SelectContact(row._record)
            if btn == "RightButton" then self:ShowContactContextMenu(row._record) end
        end)
        self.contactRows[i] = row
    end

    self.cPrevBtn = ns.CreateSmallButton(con, 28, 22, "<")
    self.cPrevBtn:SetPoint("TOPLEFT", 2, -324)
    self.cPrevBtn:SetScript("OnClick", function() self.contactPage = self.contactPage - 1; self:SelectContact(nil) end)
    self.cPagesText = label(con, "", 36, 330, 80, "GameFontHighlightSmall")
    self.cNextBtn = ns.CreateSmallButton(con, 28, 22, ">")
    self.cNextBtn:SetPoint("TOPLEFT", 118, -324)
    self.cNextBtn:SetScript("OnClick", function() self.contactPage = self.contactPage + 1; self:SelectContact(nil) end)
    self.cScopeText = label(con, "", 156, 330, 316, "GameFontDisableSmall")
    self.cScopeText:SetJustifyH("RIGHT")

    -- Right detail/edit pane
    local detail = ns.CreatePanelBox(con)
    detail:SetPoint("TOPLEFT", 482, -32)
    detail:SetPoint("BOTTOMRIGHT", -2, 6)

    self.cSelectedName = label(detail, "Select a contact", 10, 8, 260, "GameFontNormal")
    self.cInfoText = label(detail, "", 10, 26, 260, "GameFontHighlightSmall")
    self.cInfoText:SetWordWrap(true)
    self.cInfoText:SetHeight(62)
    self.cInfoText:SetJustifyV("TOP")

    self.cSourcesText = label(detail, "", 10, 92, 260, "GameFontHighlightSmall")
    self.cSourcesText:SetTextColor(0.49, 0.88, 1)
    self.cSourcesText:SetWordWrap(true)
    self.cSourcesText:SetHeight(42)
    self.cSourcesText:SetJustifyV("TOP")

    label(detail, "Role", 10, 140, 120, "GameFontNormalSmall")
    label(detail, "Preference", 144, 140, 120, "GameFontNormalSmall")
    self.editRoleBtn = ns.CreateSmallButton(detail, 124, 22, "Any")
    self.editRoleBtn:SetPoint("TOPLEFT", 10, -156)
    self.editRoleBtn:SetScript("OnClick", function()
        self.editRole = cycle(contacts.roles, self.editRole)
        self.editRoleBtn:SetText(self.editRole)
    end)
    self.editPrefBtn = ns.CreateSmallButton(detail, 124, 22, "Neutral")
    self.editPrefBtn:SetPoint("TOPLEFT", 144, -156)
    self.editPrefBtn:SetScript("OnClick", function()
        self.editPref = cycle(contacts.preferences, self.editPref)
        self.editPrefBtn:SetText(self.editPref)
    end)

    label(detail, "Tags", 10, 186, 260, "GameFontNormalSmall")
    self.contactTagsBox = ns.CreateInput(detail, 254, 22)
    self.contactTagsBox:SetPoint("TOPLEFT", 14, -202)

    label(detail, "Note", 10, 232, 260, "GameFontNormalSmall")
    self.contactNoteBox = ns.CreateInput(detail, 254, 22)
    self.contactNoteBox:SetPoint("TOPLEFT", 14, -248)

    self.saveContactBtn = ns.CreateSmallButton(detail, 82, 22, "Save")
    self.saveContactBtn:SetPoint("TOPLEFT", 10, -280)
    self.saveContactBtn:SetScript("OnClick", function()
        local note = self.contactNoteBox:GetText()
        if note == self.savedNote then note = nil end
        if contacts:Edit(self.selectedContact, self.contactTagsBox:GetText(), self.editRole, self.editPref, note) then
            self.contactTagsBox:ClearFocus()
            self.contactNoteBox:ClearFocus()
            self:SelectContact(self.selectedContact)
        end
    end)
    self.pinContactBtn = ns.CreateSmallButton(detail, 82, 22, "Unpin")
    self.pinContactBtn:SetPoint("LEFT", self.saveContactBtn, "RIGHT", 6, 0)
    self.pinContactBtn:SetScript("OnClick", function()
        local r = self.selectedContact
        if not r or contacts:Get(r.name) ~= r then return end
        if r.pinned then contacts:Unpin(r) else contacts:Pin(r.name) end
    end)
    self.deleteContactBtn = ns.CreateSmallButton(detail, 82, 22, "Delete")
    self.deleteContactBtn:SetPoint("LEFT", self.pinContactBtn, "RIGHT", 6, 0)
    self.deleteContactBtn:SetScript("OnClick", function()
        if self.confirmDelete == self.selectedContact then
            contacts:Delete(self.selectedContact)
            self.confirmDelete = nil
            self.deleteContactBtn:SetText("Delete")
        else
            self.confirmDelete = self.selectedContact
            self.deleteContactBtn:SetText("Confirm?")
        end
    end)

    -- === Shared Bottom Action Bar ===
    self.whoNextBtn = queue:CreateWhoButton(self, "applicants", f, 152, 24, "Who Next (0)", "MansaberToolsWhoNextButton")
    self.whoNextBtn:SetPoint("BOTTOMLEFT", 14, 30)

    self.whoSelectedBtn = queue:CreateWhoButton(self, "applicants", f, 126, 24, "Who Selected", "MansaberToolsWhoSelectedButton")
    self.whoSelectedBtn:SetPoint("LEFT", self.whoNextBtn, "RIGHT", 6, 0)

    self.inviteBtn = ns.CreateSmallButton(f, 80, 24, "Invite")
    self.inviteBtn:SetPoint("LEFT", self.whoSelectedBtn, "RIGHT", 6, 0)
    self.inviteBtn:SetScript("OnClick", function()
        local person = self:SelectedPerson()
        if person then ns:InvitePlayer(person) end
    end)

    self.whisperBtn = ns.CreateSmallButton(f, 84, 24, "Whisper")
    self.whisperBtn:SetPoint("LEFT", self.inviteBtn, "RIGHT", 6, 0)
    self.whisperBtn:SetScript("OnClick", function()
        local person = self:SelectedPerson()
        if not person or not ns.Roster:Eligible(person) then return end
        if ChatFrame_SendTell then
            ChatFrame_SendTell(person.key and person.name or person.name:gsub(" ", "-"))
        end
    end)

    self.actionBtn = ns.CreateSmallButton(f, 118, 24, "Dismiss")
    self.actionBtn:SetPoint("LEFT", self.whisperBtn, "RIGHT", 6, 0)
    self.actionBtn:SetScript("OnClick", function()
        if self.activeTab == "contacts" then
            queue:Shortlist(self.contactList, "contacts")
            self:UpdateBottomBar()
        elseif self.selectedApplicant then
            ns.WhisperTracker:Dismiss(self.selectedApplicant.key)
        end
    end)

    self.bottomStatus = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    self.bottomStatus:SetPoint("BOTTOMLEFT", 14, 10)
    self.bottomStatus:SetPoint("BOTTOMRIGHT", -14, 10)
    self.bottomStatus:SetJustifyH("LEFT")
    self.bottomStatus:SetWordWrap(false)

    f:SetScript("OnUpdate", function(_, delta)
        self._tick = (self._tick or 0) + delta
        self._ageTick = (self._ageTick or 0) + delta
        if self._tick >= 0.25 then
            self._tick = 0
            self:UpdateWhoButtons()
        end
        if self._ageTick >= 5 then
            self._ageTick = 0
            self:RefreshAll(true)
        end
    end)

    styleTab(self.tabApplicantsBtn, true)
    styleTab(self.tabContactsBtn, false)
end

function UI:Show(tab, automatic)
    if not ns.Enabled("lfg") then return ns.Print("Enable LFG in /mansaber settings.") end
    if inCombat() then
        if not automatic or not self._pendingVisibility then
            self._pendingVisibility = automatic and "auto" or "show"
            if tab then self._pendingTab = tab end
        end
        return
    end
    self._pendingVisibility = nil
    if not self.frame then self:Build() end
    self.closing = nil
    self.frame:Show()
    if tab then self:SelectTab(tab) else self:RefreshAll() end
    if self._filterDirty then self:FilterContacts() end
    ns:Emit("ROUTE_REFRESH")
end

function UI:Hide()
    self:CloseMenu()
    self:CancelPress()
    if self.details and GameTooltip then GameTooltip:Hide(); self.details = nil end
    if inCombat() then
        self._pendingVisibility = "hide"
        self.closing = true
        return
    end
    self._pendingVisibility = nil
    self.closing = nil
    if self.frame then self.frame:Hide() end
    ns:Emit("ROUTE_REFRESH")
end

function UI:Toggle(tab)
    if self:IsOpen() and (not tab or self.activeTab == tab) then
        self:Hide()
    else
        self:Show(tab)
    end
end

-- === Events ===

local combatFrame = CreateFrame("Frame")
combatFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
combatFrame:SetScript("OnEvent", function(_, event)
    if not UI.frame then return end
    if event == "PLAYER_REGEN_DISABLED" then
        UI:CloseMenu()
        UI:CancelPress()
        UI.selectedApplicant = nil
        UI.selectedContact = nil
        if UI.bottomStatus then UI.bottomStatus:SetText("Combat · LFG actions paused") end
    else
        local pending = UI._pendingVisibility
        UI._pendingVisibility = nil
        if pending == "hide" or UI.closing then
            UI:Hide()
        elseif pending == "show" or pending == "auto" then
            UI:Show(UI._pendingTab, pending == "auto")
            UI._pendingTab = nil
        elseif UI:IsOpen() then
            if UI._filterDirty then UI:FilterContacts() else UI:RefreshAll() end
        end
    end
end)

for _, ev in ipairs({
    "CANDIDATES_UPDATED", "CONTACTS_CHANGED", "CONTACT_PRESENCE",
    "LISTINGS_CHANGED", "ROSTER_CHANGED", "GROUP_LISTING_CHANGED",
    "IGNORE_DB_CHANGED", "WHO_QUEUE_UPDATED", "PLAYER_NOTES_CHANGED",
}) do
    ns:On(ev, function()
        if UI:IsOpen() and not inCombat() then UI:RefreshAll() end
    end)
end

ns:On("SETTINGS_CHANGED", function()
    if not ns.Enabled("lfg") then UI:Hide()
    elseif UI:IsOpen() and not inCombat() then UI:RefreshAll() end
end)
