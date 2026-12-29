local H = dofile("tests/harness.lua")
local ns = H.load()

local ok, err = pcall(function()
    -- Seed realistic state across all tabs
    ns.IgnoreDB:AddPlayer("Griefer One", { note = "ninja looted", source = "manual" })
    ns.IgnoreDB:AddPlayer("Spammer Two", { note = "spammer", source = "spam", syncNative = false })
    ns.IgnoreDB:AddGuild("Bad Guild", { source = "auto_lang", reason = "Lang: ES", sampleMsg = "<Bad Guild> Hermandad reclutando!", sampleSender = "Recruiter One" })
    ns.IgnoreDB:WhitelistGuild("Good Friends", "Ally guild")
    ns.GuildCache:RecordGuildMember("Recruiter One", "Bad Guild", "recruit_ad")
    ns.FilterEngine:AddRecruitRule("No Late Night", "[contains=late night]")

    ns.ignore.settings.recruitScanner.mode = "review"
    ns.ignore.settings.recruitScanner.presets.gdkpBoost = true
    H.sendChat("CHAT_MSG_CHANNEL", "<Queued GDKP> recruiting buyers for GDKP!", "Queue Guy", "Trade", 1)

    -- Exercise Addon Compartment callbacks
    MansaberTools_OnAddonCompartmentEnter(nil, UIParent)
    MansaberTools_OnAddonCompartmentLeave()
    MansaberTools_OnAddonCompartmentClick(nil, "RightButton")

    -- Walk all 4 main tabs
    for _, tab in ipairs({ "players", "guilds", "spam", "scanner" }) do
        ns.Management:SelectTab(tab)
    end

    -- Walk Guilds sub-modes
    ns.Management:SelectTab("guilds")
    ns.Management.guildSubMode = "whitelist"
    ns.Management:RefreshGuildsTab()
    ns.Management.guildSubMode = "ignored"
    ns.Management:RefreshGuildsTab()

    -- Walk Recruit Scanner sub-tabs & language modes
    ns.Management:SelectTab("scanner")
    for _, sub in ipairs({ "audit", "language", "presets", "rules" }) do
        ns.Management.scannerSubTab = sub
        ns.Management:RefreshScannerTab()
    end
    ns.ignore.settings.recruitScanner.language.mode = "allowlist"
    ns.Management.scannerSubTab = "language"
    ns.Management:RefreshScannerTab()

    -- Exercise preview via /mansaber sim and dismissing a pending review.
    SlashCmdList.MANSABER("sim Trade|<Preview Guild> recruiting GDKP")
    assert(H.printed[#H.printed]:find("Would queue", 1, true))
    assert(ns.RecruitScanner:GetQueuedCount() == 1)
    ns.Management.scannerSubTab = "audit"
    ns.Management:SelectTab("scanner")
    local reviewRow = ns.Management._scannerSubPanels.audit.list.rows[1]
    assert(reviewRow.dismiss:IsShown())
    reviewRow.dismiss:GetScript("OnClick")()
    assert(ns.RecruitScanner:GetQueuedCount() == 0)
    assert(not reviewRow.dismiss:IsShown())

    -- Large lists reuse the same frames. A click after scrolling must target
    -- the currently displayed record, even after a search shrinks the list.
    ns.Management:Hide()
    for i = 1, 1000 do
        ns.IgnoreDB:AddPlayer(string.format("Example %04d", i), { syncNative = false })
    end
    ns.Management:Show("players")
    local players = ns.Management._panels.players
    local list = players.list
    local first = list.rows[1]
    assert(#list.rows <= 16)
    list.scroll:SetVerticalScroll(26 * 500 + 3)
    assert(first == list.rows[1] and first.nameText:GetText() == "Example 0501")
    first.editBtn:GetScript("OnClick")()
    local dlg = ns.Management.noteDialog
    dlg.daysEdit:SetText("-1")
    dlg.saveBtn:GetScript("OnClick")()
    assert(dlg:IsShown() and not ns.IgnoreDB:GetPlayer("Example 0501").expiresAt)
    dlg.daysEdit:SetText("2")
    dlg.noteEdit:SetText("two days")
    dlg.saveBtn:GetScript("OnClick")()
    assert(ns.IgnoreDB:GetPlayer("Example 0501").expiresAt == H.now + 2 * 86400)
    assert(ns.IgnoreDB:GetPlayer("Example 0501").note == "two days")
    assert(not ns.IgnoreDB:GetPlayer("Example 0001").expiresAt)
    players.searchBox:SetText("Example 0001")
    players.searchBox:GetScript("OnTextChanged")()
    assert(list.scroll:GetVerticalScroll() == 0 and not list.rows[2]:IsShown())
    first.delBtn:GetScript("OnClick")()
    assert(not ns.IgnoreDB:GetPlayer("Example 0001") and ns.IgnoreDB:GetPlayer("Example 0501"))

    ns.Management:SelectTab("guilds")
    local guildRow = ns.Management._panels.guilds.list.rows[1]
    guildRow.editBtn:GetScript("OnClick")()
    dlg.daysEdit:SetText("3")
    dlg.saveBtn:GetScript("OnClick")()
    assert(ns.ignore.guilds["bad guild"].expiresAt == H.now + 3 * 86400)
    guildRow.editBtn:GetScript("OnClick")()
    dlg.noteEdit:SetText("updated")
    dlg.saveBtn:GetScript("OnClick")()
    assert(ns.ignore.guilds["bad guild"].expiresAt == H.now + 3 * 86400)
    assert(ns.ignore.guilds["bad guild"].note == "updated")

    -- Recycled guild, filter, rule and review rows also use the current
    -- absolute index. Exercise actions that would otherwise hit the first row.
    ns.Management:Hide()
    for i = 1, 40 do
        local name = string.format("Extra %02d", i)
        ns.IgnoreDB:AddGuild(name)
        ns.FilterEngine:AddSpamFilter(name, "[word=sample]")
        ns.FilterEngine:AddRecruitRule(name, "[word=sample]")
        H.sendChat("CHAT_MSG_CHANNEL", "<Review " .. i .. "> recruiting GDKP", "Ad Guy", "Trade", 100 + i)
    end
    ns.Management:Show("guilds")
    local function scrollTo21(box)
        local row = box.rows[1]
        box.scroll:SetVerticalScroll(box.rowHeight * 20)
        assert(row == box.rows[1] and #box.rows < 20)
        return row, box.items[21]
    end
    local row, guild = scrollTo21(ns.Management._panels.guilds.list)
    row.btn1:GetScript("OnClick")()
    assert(ns.IgnoreDB:IsGuildWhitelisted(guild.rec.name))
    assert(ns.ignore.guilds["bad guild"])

    ns.Management:SelectTab("spam")
    local spamRow, spam = scrollTo21(ns.Management._panels.spam.list)
    spamRow.editBtn:GetScript("OnClick")()
    assert(ns.Management.ruleDialog._editingItem == spam)
    ns.Management.ruleDialog:Hide()
    spamRow.delBtn:GetScript("OnClick")()
    assert(#ns.ignore.spamFilters == 44 and ns.ignore.spamFilters[21] ~= spam)
    assert(ns.ignore.spamFilters[1].builtin)

    ns.Management.scannerSubTab = "rules"
    ns.Management:SelectTab("scanner")
    local ruleRow, rule = scrollTo21(ns.Management._scannerSubPanels.rules.list)
    ruleRow.cb:SetChecked(false)
    ruleRow.cb:GetScript("OnClick")(ruleRow.cb)
    assert(not rule.enabled and ns.ignore.recruitRules[1].enabled)

    ns.Management.scannerSubTab = "audit"
    ns.Management.auditFilter = "queued"
    ns.Management:RefreshScannerTab()
    local auditRow, entry = scrollTo21(ns.Management._scannerSubPanels.audit.list)
    auditRow.act1:GetScript("OnClick")()
    assert(ns.ignore.guilds[entry.guildKey].auditId == entry.id)
    assert(ns.RecruitScanner:GetQueuedCount() == 39)

    -- Open dialogs
    ns.Management:ShowRuleDialog("spam", nil)
    ns.Management:ShowRuleDialog("recruit", ns.ignore.recruitRules[1])
    ns.Management:ShowNoteDialog("player", "Griefer One", "ninja looted")

    ns.Management:Toggle()
    ns.Management:Toggle()
    ns.Management:Hide()
end)

if not ok then
    print("UI smoke FAIL: " .. tostring(err))
    os.exit(1)
end
if #H.errors > 0 then
    for _, e in ipairs(H.errors) do
        print("Listener error: " .. tostring(e))
    end
    os.exit(1)
end

print("UI smoke ok")
