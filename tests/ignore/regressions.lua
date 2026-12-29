-- Run with luajit or lua5.1 from the IgnoreListPlus repository root.
-- Each check starts with a fresh, in-memory copy of the addon's test environment.
local H = dofile("tests/harness.lua")
local total, failures = 0, 0

local function check(label, fn)
    total = total + 1
    local ok, err = pcall(function()
        local ns = H.load()
        fn(ns)
        assert(#H.errors == 0, H.errors[1])
    end)
    if ok then
        print("PASS  " .. label)
    else
        failures = failures + 1
        print("FAIL  " .. label .. "  " .. tostring(err))
    end
end

local function trade(msg, sender, id)
    return H.sendChat("CHAT_MSG_CHANNEL", msg, sender, "Trade", id)
end

check("A rejected native add preserves the local ignore", function(ns)
    H.addIgnore = function() return false end
    assert(ns.IgnoreDB:AddPlayer("First Last", { note = "keep me" }))
    H.fire("IGNORELIST_UPDATE")
    local rec = ns.IgnoreDB:GetPlayer("First Last")
    assert(rec and rec.note == "keep me", "local ignore was deleted")
    assert(not rec.nativeSynced, "unconfirmed native ignore marked synced")
end)

check("A partially readable native list preserves notes", function(ns)
    ns.IgnoreDB:AddPlayer("First Last", { note = "keep me" })
    H.nativeIgnores[1] = H.secret("First Last")
    H.fire("IGNORELIST_UPDATE")
    H.nativeIgnores[1] = "First Last"
    H.fire("IGNORELIST_UPDATE")
    local rec = ns.IgnoreDB:GetPlayer("First Last")
    assert(rec and rec.note == "keep me", "note lost after the name became readable")
end)

check("Separate acknowledgements for two adds preserve the second note", function(ns)
    local requested = {}
    H.addIgnore = function(name) requested[name] = true end
    ns.IgnoreDB:AddPlayer("First One")
    ns.IgnoreDB:AddPlayer("Second Two", { note = "keep me" })
    H.nativeIgnores[1] = "First One"
    H.fire("IGNORELIST_UPDATE")
    assert(requested["Second Two"], "second native add was never requested")
    H.nativeIgnores[2] = "Second Two"
    H.fire("IGNORELIST_UPDATE")
    local rec = ns.IgnoreDB:GetPlayer("Second Two")
    assert(rec and rec.note == "keep me", "note lost on the later acknowledgement")
end)

check("A simulation previews a block without changing live state", function(ns)
    local blocked = ns.ChatFilter:SimulateMessage("<Gold Sharks> recruiting GDKP buyers")
    assert(blocked, "expected a preview of a blocked message")
    assert(ns.IgnoreDB:GetGuildCount() == 0, "guild was added to live ignores")
    assert(#ns.ignore.auditLog == 0, "audit entry created")
    assert(ns.ChatFilter.sessionBlocked == 0, "live blocked counter incremented")
    assert(not ns.GuildCache:GetGuild("Sim Recruiter"), "test sender cached")
end)

check("A second simulation is independent of the first", function(ns)
    SlashCmdList.MANSABER("sim Trade|<Gold Sharks> recruiting GDKP buyers")
    local blocked, reason = ns.ChatFilter:SimulateMessage("hello")
    assert(not blocked, reason)
end)

check("A mention does not override observed membership or decline an invite", function(ns)
    ns.IgnoreDB:AddGuild("Night Watch")
    H.whoResults = {{fullName = "Luna-Beam", fullGuildName = "Sunny Day"}}
    H.fire("WHO_LIST_UPDATE")
    H.sendChat("CHAT_MSG_WHISPER", "What do you think of <Night Watch>?", "Luna-Beam", "", 1)
    H.fire("PARTY_INVITE_REQUEST", "Luna-Beam")
    assert(H.declinedGroups == 0, "party invite declined based on the mention")
    assert(ns.GuildCache:GetGuild("Luna Beam") == "Sunny Day", "observed guild overwritten")
end)

check("An ad alone does not grant the own-guild spam bypass", function()
    H.myGuild = "Night Watch"
    trade("<Night Watch> is recruiting", "Random-Sender", 1)
    assert(trade("WTS boost", "Control-Sender", 2), "control did not match spam filter")
    assert(trade("WTS boost", "Random-Sender", 3), "matched spam passed for the ad sender")
end)

check("Joining an ignored guild protects its members on this character", function(ns)
    ns.IgnoreDB:AddGuild("Night Watch")
    H.myGuild = "Night Watch"
    ns.GuildCache:RecordGuildMember("Luna Beam", "Night Watch", "own_guild")
    assert(ns.IgnoreDB:IsGuildWhitelisted("Night Watch"))
    assert(not ns.IgnoreDB:IsPlayerIgnored("Luna Beam"), "guildmate still ignored")
    H.fire("PARTY_INVITE_REQUEST", "Luna-Beam")
    assert(H.declinedGroups == 0, "guildmate's party invite declined")
end)

check("An old audit action cannot undo a later manual decision", function(ns)
    trade("<Gold Sharks> recruiting GDKP buyers", "Some-One", 1)
    local id = ns.ignore.auditLog[1].id
    ns.IgnoreDB:RemoveGuild("Gold Sharks")
    ns.IgnoreDB:AddGuild("Gold Sharks", { source = "manual", note = "keep me" })
    ns.RecruitScanner:UndoAuditEntry(id, false)
    local ignored, rec = ns.IgnoreDB:IsGuildIgnored("Gold Sharks")
    assert(ignored and rec.note == "keep me", "manual ignore deleted")
end)

check("Queue updates keep the sample, channel and sender together", function(ns)
    ns.ignore.settings.recruitScanner.mode = "review"
    local msg1 = "<Gold Sharks> recruiting GDKP buyers"
    local msg2 = "<Gold Sharks> recruiting GDKP raiders"
    trade(msg1, "First-One", 1)
    H.sendChat("CHAT_MSG_CHANNEL", msg2, "Second-Two", "General", 2)
    local e = ns.RecruitScanner:GetAuditLog("queued")[1]
    local second = e.message == msg2 and e.sender == "Second Two" and e.channel == "General"
    assert(second, "the sample is attributed to the wrong sender and channel")
end)

check("Lua pattern complement classes retain their meaning", function(ns)
    local expr = "[pattern=^%D+$]"
    assert(not ns.FilterEngine:Evaluate(expr, "123"), "%D matched digits")
    assert(ns.FilterEngine:Evaluate(expr, "abc"), "%D missed non-digits")
end)

check("An invalid trailing escape is caught before a rule can be saved", function(ns)
    assert(not ns.FilterEngine:ValidateExpression("[pattern=foo%]"), "invalid pattern accepted")
end)

local samples = {
    { "AR", "نقابة تبحث عن لاعبين" },
    { "HE", "גילדה מגייסת שחקנים" },
    { "EL", "Συντεχνία αναζητά παίκτες" },
    { "TH", "กิลด์รับสมัครผู้เล่น" },
    { "RU", "Гильдия ищет игроков" },
}
for _, sample in ipairs(samples) do
    local code, body = sample[1], sample[2]
    check("The scanner reaches language detection for " .. code .. " recruitment", function(ns)
        local msg = "<Oak> " .. body
        local cfg = ns.ignore.settings.recruitScanner.language
        cfg.blocked[code] = true
        local det = ns.Language:Detect(msg, "Oak")
        assert(det.primaryLang == code and ns.Language:ShouldFlag(det, cfg), "classifier missed sample")
        trade(msg, "Some-One", 1)
        assert(ns.IgnoreDB:IsGuildIgnored("Oak"), "classifier flagged the sample but the scanner missed it")
    end)
end

check("Unit capture keeps the class returned in the second slot", function(ns)
    H.units.target = {first = "Luna", last = "Beam", guild = "Sunny Day", class = "ROGUE"}
    H.fire("PLAYER_TARGET_CHANGED")
    assert(ns.GuildCache:GetEntry("Luna Beam").class == "ROGUE", "class was lost")
end)

check("A delayed add can be cancelled before it appears in the native list", function(ns)
    local requests = 0
    H.addIgnore = function() requests = requests + 1 end
    ns.IgnoreDB:AddPlayer("Pending Name")
    H.fire("IGNORELIST_UPDATE")
    assert(requests == 1 and not ns.IgnoreDB:GetPlayer("Pending Name").nativeSynced)
    ns.IgnoreDB:RemovePlayer("Pending Name")
    H.nativeIgnores[1] = "Pending Name"
    H.fire("IGNORELIST_UPDATE")
    assert(not ns.IgnoreDB:GetPlayer("Pending Name") and #H.nativeIgnores == 0)
end)

check("A lost native request retries without sacrificing the local note", function(ns)
    H.addIgnore = function() end
    ns.IgnoreDB:AddPlayer("Retry Name", {note = "keep me"})
    H.addIgnore = nil
    H.advance(31)
    ns.IgnoreDB:SyncWithNative()
    local rec = ns.IgnoreDB:GetPlayer("Retry Name")
    assert(#H.nativeIgnores == 1 and rec.nativeSynced and rec.note == "keep me")
end)

check("Previews do not add player ignores, count hits, announce or enqueue", function(ns)
    ns.ignore.settings.recruitScanner.mode = "review"
    ns.ignore.settings.announceBlocks = true
    local printed = #H.printed
    local _, spam = ns.FilterEngine:AddSpamFilter("Example", "[contains=example]", "ignore_player")
    local _, rule = ns.FilterEngine:AddRecruitRule("Weekend", "[word=weekend]")
    assert(ns.ChatFilter:SimulateMessage("example"))
    local blocked, reason = ns.ChatFilter:SimulateMessage("<Oak> recruiting weekend raiders")
    assert(not blocked and reason:find("Would queue", 1, true))
    assert(#H.printed == printed and spam.hits == 0 and rule.hits == 0)
    assert(ns.IgnoreDB:GetPlayerCount() == 0 and ns.RecruitScanner:GetQueuedCount() == 0)
    assert(ns.ignore.nextAuditId == 1 and ns.ChatFilter.sessionBlocked == 0)
end)

check("Previews read the flood window without adding posts", function(ns)
    local msg = "<Oak> recruiting healers"
    local history = ns.RecruitScanner._floodHistory
    assert(not ns.ChatFilter:SimulateMessage(msg, "One"))
    assert(next(history) == nil)
    assert(not trade(msg, "One", 1))
    assert(not trade(msg, "One", 2))
    assert(ns.ChatFilter:SimulateMessage(msg, "One"))
    assert(#history.oak == 2 and not ns.IgnoreDB:IsGuildIgnored("Oak"))
    assert(trade(msg, "One", 3))
    assert(ns.RecruitScanner:UndoAuditEntry(ns.ignore.auditLog[1].id, false))
    assert(not trade(msg, "One", 4))
end)

check("Previews leave expired records and native slots untouched", function(ns)
    ns.IgnoreDB:AddPlayer("Sim Recruiter", {expiresDays = 1})
    ns.IgnoreDB:AddGuild("Oak", {expiresDays = 1})
    ns.GuildCache:RecordGuildMember("Sim Recruiter", "Oak", "who")
    H.advance(31 * 86400)
    assert(not ns.ChatFilter:SimulateMessage("<Oak> recruiting healers", "Sim Recruiter"))
    assert(ns.ignore.players["sim recruiter"] and ns.ignore.guilds.oak)
    assert(ns.db.observations["sim recruiter"] and #H.nativeIgnores == 1)
end)

check("The cleanup ticker drops idle guilds but preserves active recruiters", function(ns)
    trade("<Old Guild> recruiting healers", "One", 1)
    H.advance(601)
    trade("<New Guild> recruiting healers", "Two", 2)
    for _, ticker in ipairs(H.tickers) do ticker.fn() end
    local history = ns.RecruitScanner._floodHistory
    assert(not history["old guild"] and #history["new guild"] == 1)
end)

check("Missing line IDs do not multiply one message across chat frames", function(ns)
    local function post()
        return H.sendChat("CHAT_MSG_CHANNEL", "<Oak> recruiting healers", "One", "Trade", 0, 3)
    end
    assert(not post() and not post() and post())
    assert(ns.ChatFilter.sessionBlocked == 1)
end)

check("Public mentions and advertisements cannot change a confirmed guild", function(ns)
    ns.IgnoreDB:AddGuild("Night Watch")
    ns.GuildCache:RecordGuildMember("Luna Beam", "Sunny Day", "who")
    local old = H.now
    H.advance(60)
    assert(trade("What about <Night Watch>?", "Luna-Beam", 1))
    assert(trade("<Night Watch> recruiting", "Luna-Beam", 2))
    local rec = ns.GuildCache:GetEntry("Luna Beam")
    assert(rec.source == "who" and rec.guild == "Sunny Day" and rec.updatedAt == old)
    assert(not ns.IgnoreDB:IsPlayerIgnored("Luna Beam"))
end)

check("Nil guild data cannot renew membership and an empty guild clears it", function(ns)
    H.units.target = {first = "Luna", last = "Beam", guild = "Night Watch"}
    H.fire("PLAYER_TARGET_CHANGED")
    H.units.target.guild = nil
    H.advance(60)
    H.fire("PLAYER_TARGET_CHANGED")
    assert(ns.GuildCache:GetEntry("Luna Beam").updatedAt == H.now - 60)
    H.units.target.guild = ""
    H.fire("PLAYER_TARGET_CHANGED")
    assert(ns.GuildCache:GetKnownMemberCount("Night Watch") == 0)
    trade("<Night Watch> recruiting", "Luna-Beam", 1)
    assert(not ns.GuildCache:GetGuild("Luna Beam"))
end)

check("Own-guild protection is character-specific and respects direct ignores", function(ns)
    ns.IgnoreDB:AddGuild("Oak")
    ns.GuildCache:RecordGuildMember("Luna Beam", "Oak", "who")
    H.myGuild = "Oak"
    assert(not ns.IgnoreDB:IsGuildIgnored("Oak"))
    assert(not trade("<Oak> recruiting healers", "Other", 1))
    ns.IgnoreDB:AddPlayer("Luna Beam")
    assert(ns.IgnoreDB:IsPlayerIgnored("Luna Beam"))
    ns.IgnoreDB:RemovePlayer("Luna Beam")
    H.myGuild = "Elsewhere"
    assert(ns.IgnoreDB:IsPlayerIgnored("Luna Beam"))
end)

check("Pending reviews survive history eviction, clearing and reload", function(ns)
    ns.ignore.settings.recruitScanner.mode = "review"
    for i = 1, 205 do trade("<Oak " .. i .. "> recruiting GDKP", "One", i) end
    local scanner = ns.RecruitScanner
    assert(scanner:GetQueuedCount() == 205 and #ns.ignore.auditLog == 0)
    for i = 1, 201 do assert(scanner:DismissQueuedEntry(i)) end
    assert(#ns.ignore.auditLog == 200 and scanner:GetQueuedCount() == 4)
    scanner:ClearAuditLog()
    local reloaded = H.load(ns.db)
    scanner = reloaded.RecruitScanner
    assert(#scanner:GetAuditLog("all") == 4 and scanner:GetQueuedCount() == 4)
    assert(scanner:ApproveQueuedEntry(202))
    assert(not scanner:ApproveQueuedEntry(202) and not scanner:DismissQueuedEntry(202))
    assert(scanner:UndoAuditEntry(202, false))
    assert(scanner:UndoAuditEntry(203, true))
    assert(scanner:GetQueuedCount() == 2 and reloaded.IgnoreDB:IsGuildWhitelisted("Oak 203"))
end)

check("Upgrading a v1 log preserves pending reviews, valid undo and unique IDs", function()
    local ns = H.legacy("ignore", {
        dbVersion = 1,
        guilds = {oak = {name = "Oak", source = "auto_lang", sampleMsg = "ad", sampleSender = "One"}},
        auditLog = {
            {id = 8, status = "queued", guildKey = "elm", guildName = "Elm", ts = 11},
            {id = 7, status = "ignored", guildKey = "oak", guildName = "Oak", ts = 10,
                message = "ad", sender = "One", source = "auto_lang"},
        },
    })
    assert(ns.ignore.dbVersion == 2 and ns.ignore.nextAuditId == 9)
    assert(#ns.ignore.reviewQueue == 1 and #ns.ignore.auditLog == 1)
    assert(ns.RecruitScanner:UndoAuditEntry(7, false))
    assert(ns.RecruitScanner:ApproveQueuedEntry(8))
    assert(ns.ignore.guilds.elm.auditId == 8)
end)

check("Outdated queue actions cannot overwrite or whitelist a manual ignore", function(ns)
    ns.ignore.settings.recruitScanner.mode = "review"
    trade("<Oak> recruiting GDKP", "One", 1)
    ns.IgnoreDB:AddGuild("Oak", {source = "manual", note = "keep me"})
    assert(not ns.RecruitScanner:ApproveQueuedEntry(1))
    assert(not ns.RecruitScanner:UndoAuditEntry(1, true))
    assert(ns.ignore.guilds.oak.note == "keep me")
    assert(ns.RecruitScanner:GetQueuedCount() == 0)
end)

check("Pattern validation covers suffixes, captures, sets and escaped delimiters", function(ns)
    local fe = ns.FilterEngine
    for _, bad in ipairs({"foo%b", "foo%f", "foo%1", "foo(", "foo)", "foo[abc", "foo%"}) do
        local expr = "not [pattern=" .. bad .. "]"
        assert(not fe:ValidateExpression(expr), bad)
        assert(not fe:Evaluate(expr, "foo"), bad)
    end
    assert(fe:Evaluate("[pattern=%f[%u]%u+%f[%U]]", "an ABC"))
    assert(fe:Evaluate("[pattern=Buy%s+GOLD%D]", "BUY gold!"))
    assert(not fe:Evaluate("[pattern=Buy%s+GOLD%D]", "buy gold1"))
    assert(not fe:Evaluate("[pattern=^[A-Z]+$]", "abc"))
    assert(fe:Evaluate("[pattern=%bAZ]", "AxyZ"))
    assert(fe:Evaluate("[pattern=%b[]]", "[tag]"))
    assert(fe:Evaluate("[pattern=%[foo%]]", "[foo]"))
    assert(fe:Evaluate("[pattern=^(%a+)%s+%1$]", "echo echo"))
    assert(fe:Evaluate("[pattern=^%S+$]", "ABC"))
    assert(not fe:Evaluate("[pattern=^%S+$]", "A B"))
end)

check("Slash commands set, reject invalid and clear expiration days", function(ns)
    local slash = SlashCmdList.MANSABER
    slash("add Luna Beam")
    slash("guild add Sunny Day")
    slash("expire 2 Luna-Beam")
    slash("guild expire 5 Sunny Day")
    slash("expire -1 Luna Beam")
    slash("guild expire 1.5 Sunny Day")
    assert(ns.IgnoreDB:GetPlayer("Luna Beam").expiresAt == H.now + 2 * 86400)
    assert(ns.ignore.guilds["sunny day"].expiresAt == H.now + 5 * 86400)
    slash("expire 0 Luna Beam")
    slash("guild expire 0 Sunny Day")
    assert(not ns.IgnoreDB:GetPlayer("Luna Beam").expiresAt and not ns.ignore.guilds["sunny day"].expiresAt)
end)

check("Event callbacks receive arguments even across nil values", function(ns)
    local seen
    ns:On("EXAMPLE", function(first, gap, last) seen = first == 1 and gap == nil and last == 3 end)
    ns:Emit("EXAMPLE", 1, nil, 3)
    assert(seen)
end)

check("An addon removal frees a slot for a waiting player immediately", function(ns)
    for i = 1, 51 do ns.IgnoreDB:AddPlayer("Player " .. i) end
    assert(ns.IgnoreDB:RemovePlayer("Player 1"))
    assert(#H.nativeIgnores == 50 and ns.IgnoreDB:GetPlayer("Player 51").nativeSynced)
end)

check("A casual public mention cannot turn a stranger into a guild member", function(ns)
    ns.IgnoreDB:AddGuild("Night Guild")
    assert(trade("Have you heard of <Night Guild>?", "Random-Sender", 1))
    assert(not H.sendChat("CHAT_MSG_WHISPER", "hello", "Random-Sender", "", 2))
    H.fire("PARTY_INVITE_REQUEST", "Random-Sender")
    assert(H.declinedGroups == 0)
end)

check("Anonymous previews do not inherit the old simulator's cached membership", function(ns)
    ns.IgnoreDB:AddGuild("Old Tests")
    ns.GuildCache:RecordGuildMember("Sim Recruiter", "Old Tests", "recruit_ad")
    assert(not ns.ChatFilter:SimulateMessage("hello"))
    assert(ns.ChatFilter:SimulateMessage("hello", "Sim Recruiter"))
end)

check("Switching to auto mode resolves the pending review but keeps the new undo", function(ns)
    local cfg = ns.ignore.settings.recruitScanner
    cfg.mode = "review"
    trade("<Oak> recruiting GDKP", "One", 1)
    cfg.mode = "auto"
    trade("<Oak> recruiting GDKP", "One", 2)
    assert(ns.RecruitScanner:GetQueuedCount() == 0)
    assert(not ns.RecruitScanner:UndoAuditEntry(1, false))
    assert(ns.RecruitScanner:UndoAuditEntry(2, false))
end)

print(string.format("%d checks, %d failed", total, failures))
if failures > 0 then os.exit(1) end
