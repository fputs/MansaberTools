-- Offline unit & integration tests for IgnoreListPlus (WoW: Forever, Interface 16001)
-- Run from repo root: luajit tests/ignore/run_tests.lua

local H = dofile("tests/harness.lua")

local passed, failed = 0, 0

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok and #H.errors > 0 then ok, err = false, H.errors[1] end
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL [" .. name .. "]: " .. tostring(err))
    end
end

local function eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "assert_eq") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

-- ============================================================================
-- 1. Core Forever Normalization & Secret Value Guards
-- ============================================================================

test("Forever surname normalization and guild key normalization", function()
    local ns = H.load()
    eq(ns.NormalizeName("Morgan-Aethelwulf"), "Morgan Aethelwulf")
    eq(ns.NormalizeName("  Morgan   Aethelwulf  "), "Morgan Aethelwulf")
    eq(ns.NormalizeKey("Morgan-Aethelwulf"), "morgan aethelwulf")
    eq(ns.NormalizeKey("morgan aethelwulf"), "morgan aethelwulf")

    local gk1, gd1 = ns.NormalizeGuildKey(" <Open Hearth> ")
    eq(gk1, "open hearth")
    eq(gd1, "Open Hearth")
    local gk2, gd2 = ns.NormalizeGuildKey("\194\171Los Caballeros\194\187")
    eq(gk2, "los caballeros")
    eq(gd2, "Los Caballeros")
end)

test("Secret values never throw in ChatFilter or GuildCache", function()
    local ns = H.load()
    local blocked = H.sendChat("CHAT_MSG_CHANNEL", H.secret("secret text"), H.secret("Secret Sender"), "Trade", 101)
    eq(blocked, false)
    eq(ns.IsSecret(H.secret("x")), true)
    eq(ns.SafeString(H.secret("x")), nil)
    eq(#H.errors, 0)
end)

-- ============================================================================
-- 2. Player Ignore DB, Expiration & 50-Slot Native Sync
-- ============================================================================

test("Manual player ignores sync up to 50 native slots; guild/spam ignores never touch native", function()
    local ns = H.load()

    -- Add 52 manual players: first 50 sync to native, 51-52 remain in unlimited addon DB
    for i = 1, 52 do
        local ok = ns.IgnoreDB:AddPlayer("Player " .. i, { source = "manual", note = "toxic" })
        eq(ok, true)
    end
    eq(ns.IgnoreDB:GetPlayerCount(), 52)
    eq(#H.nativeIgnores, 50)
    eq(ns.IgnoreDB:IsPlayerIgnored("Player 52"), true)

    -- Add a guild ignore and verify native count stays 50 and guild is NOT added to native list
    local gOk = ns.IgnoreDB:AddGuild("Spam Guild", { source = "manual" })
    eq(gOk, true)
    eq(#H.nativeIgnores, 50)

    -- Remove a native player manually through Blizzard UI -> propagates back to ILP
    C_FriendList.DelIgnore("Player 1")
    eq(ns.IgnoreDB:GetPlayer("Player 1"), nil)
    -- Next available manual player (Player 51) fills the freed native slot
    eq(#H.nativeIgnores, 50)
    eq(ns.IgnoreDB:GetPlayer("Player 51").nativeSynced, true)
end)

test("Player and guild expiration pruning", function()
    local ns = H.load()
    ns.IgnoreDB:AddPlayer("Temp Troll", { expiresDays = 1 })
    ns.IgnoreDB:AddGuild("Temp Guild", { expiresDays = 2 })
    eq(ns.IgnoreDB:IsPlayerIgnored("Temp Troll"), true)
    eq(ns.IgnoreDB:IsGuildIgnored("Temp Guild"), true)

    H.advance(86400 + 5)
    eq(ns.IgnoreDB:IsPlayerIgnored("Temp Troll"), false)
    eq(ns.IgnoreDB:IsGuildIgnored("Temp Guild"), true)

    H.advance(86400 + 5)
    eq(ns.IgnoreDB:PruneExpired(), 1)
    eq(ns.IgnoreDB:IsGuildIgnored("Temp Guild"), false)
end)

-- ============================================================================
-- 3. Passive GuildCache & Entire-Guild Ignoring
-- ============================================================================

test("GuildCache captures mouseover, target, nameplate delayed retry, /who, and system /who", function()
    local ns = H.load()

    -- Mouseover
    H.units.mouseover = { first = "Alice", last = "Vane", guid = "Player-1", guild = "Toxic Syndicate", class = "ROGUE", level = 60 }
    H.fire("UPDATE_MOUSEOVER_UNIT")
    eq(ns.GuildCache:GetGuild("Alice Vane"), "Toxic Syndicate")

    -- Nameplate with nil guild initially, populated 0.5s later
    H.units.nameplate1 = { first = "Bob", last = "Stone", guid = "Player-2", guild = nil, class = "WARRIOR", level = 58 }
    H.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(ns.GuildCache:GetGuild("Bob Stone"), nil)
    H.units.nameplate1.guild = "Toxic Syndicate"
    H.advance(0.6)
    eq(ns.GuildCache:GetGuild("Bob Stone"), "Toxic Syndicate")

    -- WHO_LIST_UPDATE harvest
    H.whoResults = {
        { fullName = "Cara-Frost", fullGuildName = "Toxic Syndicate", level = 60, filename = "MAGE" },
    }
    H.fire("WHO_LIST_UPDATE")
    eq(ns.GuildCache:GetGuild("Cara Frost"), "Toxic Syndicate")

    -- Single-line CHAT_MSG_SYSTEM /who harvest
    H.fire("CHAT_MSG_SYSTEM", "|Hplayer:Dave|h[Dave Ironhand]|h: Level 45 Dwarf Paladin <Toxic Syndicate> - Ironforge")
    eq(ns.GuildCache:GetGuild("Dave Ironhand"), "Toxic Syndicate")
    eq(ns.GuildCache:GetKnownMemberCount("Toxic Syndicate"), 4)

    -- Ignore the guild -> all 4 members are now ignored!
    ns.IgnoreDB:AddGuild("Toxic Syndicate", { source = "manual" })
    local ign, kind, rec = ns.IgnoreDB:IsPlayerIgnored("Bob-Stone")
    eq(ign, true)
    eq(kind, "guild")
    eq(rec.name, "Toxic Syndicate")

    -- Chat from cached member is blocked
    local chatBlocked = H.sendChat("CHAT_MSG_SAY", "hello world", "Dave-Ironhand", "", 501)
    eq(chatBlocked, true)
end)

-- ============================================================================
-- 4. FilterEngine (GIL-style Boolean & Pattern Engine)
-- ============================================================================

test("FilterEngine evaluates boolean precedence, nested pattern brackets, icons, caps, links, channels", function()
    local ns = H.load()
    local FE = ns.FilterEngine

    -- Precedence: not > and > or
    local ok, err = FE:ValidateExpression("([word=wts] or [word=sell]) and ([contains=boost] or [pattern=carry[%s%d]*run]) and not [word=free]")
    eq(ok, true, err)
    eq(FE:Evaluate("([word=wts] or [word=sell]) and ([contains=boost] or [pattern=carry[%s%d]*run]) and not [word=free]", "WTS fast boost 50g"), true)
    eq(FE:Evaluate("([word=wts] or [word=sell]) and ([contains=boost] or [pattern=carry[%s%d]*run]) and not [word=free]", "WTS free boost"), false)

    -- Icons & caps & length & link & channel
    eq(FE:Evaluate("[icon=3]", "{star}{rt1}{skull} recruiting now!"), true)
    eq(FE:Evaluate("[icon=4]", "{star}{rt1}{skull} recruiting now!"), false)
    eq(FE:Evaluate("[caps=70] and [len=20]", "BUY CHEAP GOLD RIGHT NOW FAST DELIVERY"), true)
    eq(FE:Evaluate("[caps=70]", "LFM MC"), false) -- below min alpha guard
    eq(FE:Evaluate("[link=item] and [channel=trade]", "WTS |cffa335ee|Hitem:19019|h[Thunderfury]|h|r", "Trade - City"), true)
    eq(FE:Evaluate("[link=item] and [channel=trade]", "WTS |cffa335ee|Hitem:19019|h[Thunderfury]|h|r", "General - Elwynn"), false)

    -- Invalid expressions fail validation cleanly without throwing
    local bad1 = FE:ValidateExpression("[unknown=foo]")
    eq(bad1, false)
    local bad2 = FE:ValidateExpression("[pattern=%b]")
    eq(bad2, false)
    local bad3 = FE:ValidateExpression("([word=wts]")
    eq(bad3, false)
end)

-- ============================================================================
-- 5. Multi-Language Detection (Blocklist & Allowlist)
-- ============================================================================

test("Language detects Latin and non-Latin scripts accurately while keeping neutral WoW jargon UNCLEAR", function()
    local ns = H.load()
    local L = ns.Language

    -- English
    local dEn = L:Detect("<Iron Vanguard> is recruiting friendly raiders for Tuesday/Thursday progression! Whisper for invite.", "Iron Vanguard")
    eq(dEn.primaryLang, "EN")
    eq(dEn.classification, "STRONG")

    -- Spanish
    local dEs = L:Detect("<Caballeros de la Noche> Hermandad habla hispana reclutando todas las clases para raideo! Buen ambiente!", "Caballeros de la Noche")
    eq(dEs.primaryLang, "ES")
    eq(dEs.classification, "STRONG")

    -- Portuguese
    local dPt = L:Detect("<Guardioes do Sul> Guilda brasileira estamos recrutando jogadores para horario de brasilia! Chama no wisp!", "Guardioes do Sul")
    eq(dPt.primaryLang, "PT")
    eq(dPt.classification, "STRONG")

    -- French
    local dFr = L:Detect("<Les Ombres> Guilde francophone recrute des joueurs pour 2 soirs de raid, bonne ambiance!", "Les Ombres")
    eq(dFr.primaryLang, "FR")
    eq(dFr.classification, "STRONG")

    -- German
    local dDe = L:Detect("<Schattenwache> Deutsche Gilde sucht Verstaerkung fuer gemeinsame Raidtage, bei Interesse meldet euch!", "Schattenwache")
    eq(dDe.primaryLang, "DE")
    eq(dDe.classification, "STRONG")

    -- Polish
    local dPl = L:Detect("<Husaria> Polska gildia rekrutuje aktywnych graczy na rajdy, mila atmosfera!", "Husaria")
    eq(dPl.primaryLang, "PL")
    eq(dPl.classification, "STRONG")

    -- Cyrillic
    local dRu = L:Detect("<Статик> Гильдия ведет набор игроков в рейд!", "Статик")
    eq(dRu.primaryLang, "RU")
    eq(dRu.classification, "STRONG")

    -- CJK
    local dCjk = L:Detect("<龙之谷> 公会招募各职业DPS和治疗!", "龙之谷")
    eq(dCjk.primaryLang, "CJK")
    eq(dCjk.classification, "STRONG")

    -- Neutral WoW jargon stays UNCLEAR
    local dNeu = L:Detect("LFM MC 2x tank 1x heal DPS", nil)
    eq(dNeu.classification, "UNCLEAR")

    -- Allowlist mode (EN only): flags ES/DE/RU, allows EN & UNCLEAR
    local allowCfg = { enabled = true, mode = "allowlist", minConfidence = "STRONG", allowed = { EN = true } }
    eq(L:ShouldFlag(dEn, allowCfg), false)
    eq(L:ShouldFlag(dNeu, allowCfg), false)
    eq(L:ShouldFlag(dEs, allowCfg), true)
    eq(L:ShouldFlag(dDe, allowCfg), true)
    eq(L:ShouldFlag(dRu, allowCfg), true)

    -- Blocklist mode (ES + RU only): flags ES/RU, allows EN/FR
    local blockCfg = { enabled = true, mode = "blocklist", minConfidence = "STRONG", blocked = { ES = true, RU = true } }
    eq(L:ShouldFlag(dEs, blockCfg), true)
    eq(L:ShouldFlag(dRu, blockCfg), true)
    eq(L:ShouldFlag(dFr, blockCfg), false)
    eq(L:ShouldFlag(dEn, blockCfg), false)
end)

-- ============================================================================
-- 6. Recruitment Scanner: Extraction, Auto-Ignore, Presets, Flood, Review, Undo
-- ============================================================================

test("RecruitScanner extracts clubFinder & bracketed guild names while ignoring item links", function()
    local ns = H.load()
    local RS = ns.RecruitScanner

    local g1, m1 = RS:ExtractRecruitmentGuild("Join us! |cffffd100|HclubFinder:ClubFinder-1-2-3-4|h[Guild: Happy Leveling]|h|r")
    eq(g1, "Happy Leveling")
    eq(m1, "clubFinder")

    local g2, m2 = RS:ExtractRecruitmentGuild("<Dawn Breakers> is now recruiting healers for BWL progression!")
    eq(g2, "Dawn Breakers")
    eq(m2, "bracket")

    local g3 = RS:ExtractRecruitmentGuild("[EU] <<Crimson Order>> raiding guild recruiting all classes")
    eq(g3, "Crimson Order")

    -- Item link should NOT be misidentified as a guild name
    local gItem = RS:ExtractRecruitmentGuild("WTS |cffff8000|Hitem:19019|h[Thunderfury, Blessed Blade of the Windseeker]|h|r whisper offers")
    eq(gItem, nil)
end)

test("RecruitScanner auto-ignores via language, custom rule, presets, and flood/multi-alt windows", function()
    local ns = H.load()
    local cfg = ns.ignore.settings.recruitScanner
    cfg.language.blocked.ES = true
    cfg.presets.massInvite = true
    cfg.presets.discordUrl = true

    -- 1. Language auto-ignore (Spanish) in Trade chat
    local b1 = H.sendChat("CHAT_MSG_CHANNEL", "<Furia Latina> Hermandad habla hispana reclutando gente para raideo!", "Carlos-Vega", "Trade - City", 2001, 3)
    eq(b1, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Furia Latina"), true)
    -- Recruiter was automatically cached into the guild
    eq(ns.GuildCache:GetGuild("Carlos Vega"), "Furia Latina")

    -- Brand-new unseen alt advertising <Furia Latina> is immediately blocked & cached
    local bAlt = H.sendChat("CHAT_MSG_CHANNEL", "<Furia Latina> LFM MC", "Brandnew-Alt", "General - Stormwind", 2002)
    eq(bAlt, true)
    eq(ns.GuildCache:GetGuild("Brandnew Alt"), "Furia Latina")

    -- 2. Custom regex/boolean guild rule
    ns.FilterEngine:AddRecruitRule("No Loot Council", "[contains=loot council]")
    local bRule = H.sendChat("CHAT_MSG_CHANNEL", "<Sweat Lords> recruiting warriors! Loot council, Tue/Thu raids.", "Tryhard-One", "Trade - City", 2003)
    eq(bRule, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Sweat Lords"), true)

    -- 3. Preset: GDKP
    local bGdkp = H.sendChat("CHAT_MSG_CHANNEL", "<Gold Sharks> recruiting buyers and pumpers for weekly GDKP raids!", "Rich-Guy", "Trade - City", 2004)
    eq(bGdkp, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Gold Sharks"), true)

    -- 4. Preset: Mass-invite
    local bMass = H.sendChat("CHAT_MSG_CHANNEL", "<Mega Cesspool> recruiting! Everyone welcome, no requirements!", "Spammer-A", "General - Elwynn", 2005)
    eq(bMass, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Mega Cesspool"), true)

    -- 5. Flood (3 posts in 5 min) — verify multi-frame lineID deduplication does NOT falsely trigger on post 1!
    local f1 = H.sendChat("CHAT_MSG_CHANNEL", "<Steady Raiders> is recruiting raiders for casual MC nights.", "Recruiter-One", "Trade - City", 3001, 3)
    eq(f1, false)
    eq(ns.IgnoreDB:IsGuildIgnored("Steady Raiders"), false)

    H.advance(30)
    local f2 = H.sendChat("CHAT_MSG_CHANNEL", "<Steady Raiders> is recruiting raiders for casual MC nights.", "Recruiter-One", "Trade - City", 3002, 3)
    eq(f2, false)

    H.advance(30)
    local f3 = H.sendChat("CHAT_MSG_CHANNEL", "<Steady Raiders> is recruiting raiders for casual MC nights.", "Recruiter-One", "Trade - City", 3003, 3)
    eq(f3, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Steady Raiders"), true)

    -- 6. Multi-recruiter alts (2 distinct alts within 10 min)
    local m1 = H.sendChat("CHAT_MSG_CHANNEL", "<Alt Army> is recruiting players for dungeon runs!", "Alt-Alpha", "Trade - City", 3010)
    eq(m1, false)
    H.advance(60)
    local m2 = H.sendChat("CHAT_MSG_CHANNEL", "<Alt Army> is recruiting players for dungeon runs!", "Alt-Beta", "Trade - City", 3011)
    eq(m2, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Alt Army"), true)
end)

test("Review Queue mode, Whitelist protection, Own Guild protection, and Audit Undo", function()
    local ns = H.load()
    H.myGuild = "My Cool Guild"
    ns.ignore.settings.recruitScanner.mode = "review"
    ns.ignore.settings.recruitScanner.presets.gdkpBoost = true

    -- Own guild is never queued or ignored
    H.sendChat("CHAT_MSG_CHANNEL", "<My Cool Guild> recruiting for weekly GDKP!", "Officer-Bob", "Trade - City", 4001)
    eq(ns.IgnoreDB:IsGuildIgnored("My Cool Guild"), false)
    eq(ns.RecruitScanner:GetQueuedCount(), 0)

    -- Review mode queues guild without ignoring yet
    H.sendChat("CHAT_MSG_CHANNEL", "<Shady GDKP> recruiting buyers for GDKP runs!", "Shady-Guy", "Trade - City", 4002)
    eq(ns.IgnoreDB:IsGuildIgnored("Shady GDKP"), false)
    eq(ns.RecruitScanner:GetQueuedCount(), 1)

    local log = ns.RecruitScanner:GetAuditLog("queued")
    eq(#log, 1)
    local entryId = log[1].id

    -- Approve queued entry -> ignores guild
    eq(ns.RecruitScanner:ApproveQueuedEntry(entryId), true)
    eq(ns.IgnoreDB:IsGuildIgnored("Shady GDKP"), true)
    eq(ns.RecruitScanner:GetQueuedCount(), 0)

    -- Undo + Whitelist -> removes guild ignore and protects against future auto-ignore
    eq(ns.RecruitScanner:UndoAuditEntry(entryId, true), true)
    eq(ns.IgnoreDB:IsGuildIgnored("Shady GDKP"), false)
    eq(ns.IgnoreDB:IsGuildWhitelisted("Shady GDKP"), true)

    ns.ignore.settings.recruitScanner.mode = "auto"
    local afterWl = H.sendChat("CHAT_MSG_CHANNEL", "<Shady GDKP> recruiting buyers for GDKP runs!", "Shady-Guy", "Trade - City", 4003)
    eq(afterWl, false)
    eq(ns.IgnoreDB:IsGuildIgnored("Shady GDKP"), false)
end)

-- ============================================================================
-- 7. Safeguards: Auto-Decline, Group Warnings, Tooltips, Right-Click Menus
-- ============================================================================

test("Safeguards auto-decline guild/party/duel, warn group roster, annotate tooltips, and extend menus", function()
    local ns = H.load()
    ns.IgnoreDB:AddGuild("Cesspool Guild", { source = "manual", reason = "Manual" })
    ns.GuildCache:RecordGuildMember("Annoying Rogue", "Cesspool Guild", "mouseover")

    -- Guild invite from unseen recruiter of ignored guild -> auto-declined AND recruiter cached
    H.fire("GUILD_INVITE_REQUEST", "Unseen-Recruiter", "Cesspool Guild")
    eq(H.declinedGuilds, 1)
    eq(ns.GuildCache:GetGuild("Unseen Recruiter"), "Cesspool Guild")

    -- Party invite & duel from ignored guild member -> auto-declined
    H.fire("PARTY_INVITE_REQUEST", "Annoying-Rogue")
    eq(H.declinedGroups, 1)
    H.fire("DUEL_REQUESTED", "Annoying-Rogue")
    eq(H.canceledDuels, 1)

    -- Group roster warning fires once
    H.groupSize = 2
    H.units.party1 = { first = "Annoying", last = "Rogue", guid = "Player-99", guild = "Cesspool Guild" }
    local beforePrints = #H.printed
    H.fire("GROUP_ROSTER_UPDATE")
    local afterFirst = #H.printed
    eq(afterFirst > beforePrints, true)
    H.fire("GROUP_ROSTER_UPDATE")
    eq(#H.printed, afterFirst) -- did not duplicate warning

    -- Unit tooltip annotation
    local tipLines = {}
    local fakeTip = {
        GetUnit = function() return "Annoying Rogue", "party1" end,
        AddLine = function(_, text) table.insert(tipLines, text) end,
    }
    ns.Safeguards._OnUnitTooltip(fakeTip)
    eq(#tipLines, 1)
    eq(tipLines[1]:find("Cesspool Guild", 1, true) ~= nil, true)

    -- Menu.ModifyMenu buttons work end-to-end
    H.units.target = { first = "Fresh", last = "Target", guid = "Player-100", guild = "New Guild" }
    local buttons = {}
    local fakeRoot = {
        CreateDivider = function() end,
        CreateTitle = function() end,
        CreateButton = function(_, label, cb)
            buttons[label] = cb
        end,
    }
    ns.Safeguards._ModifyUnitMenu(nil, fakeRoot, { unit = "target" })
    assert(buttons["Ignore Player (Mansaber Tools)"], "expected Ignore Player menu button")
    assert(buttons["Ignore Guild <New Guild>"], "expected Ignore Guild menu button")
    buttons["Ignore Guild <New Guild>"]()
    eq(ns.IgnoreDB:IsGuildIgnored("New Guild"), true)
end)

-- ============================================================================
-- 8. Additional Edge Cases: Slash Commands, Bypasses, Scripts, Spam Action
-- ============================================================================

test("Slash commands, spam-filter ignore_player action, safety bypasses, and additional scripts/presets", function()
    local ns = H.load()
    local slash = _G.SlashCmdList.MANSABER

    -- Slash add/remove player with Forever two-word surname + pipe note
    slash("add Bad Actor | griefed BRD")
    local rec = ns.IgnoreDB:GetPlayer("Bad-Actor")
    assert(rec, "expected Bad Actor to be added")
    eq(rec.note, "griefed BRD")
    slash("remove Bad Actor")
    eq(ns.IgnoreDB:GetPlayer("Bad Actor"), nil)

    -- Slash guild add / whitelist / remove
    slash("guild add Evil Guild | toxic")
    eq(ns.IgnoreDB:IsGuildIgnored("Evil Guild"), true)
    slash("guild whitelist Evil Guild")
    eq(ns.IgnoreDB:IsGuildIgnored("Evil Guild"), false)
    eq(ns.IgnoreDB:IsGuildWhitelisted("Evil Guild"), true)

    -- Spam filter with action = "ignore_player" blocks + addon-ignores sender without touching native list
    local nativeBefore = #H.nativeIgnores
    local ok = ns.FilterEngine:AddSpamFilter("Auto Ignore Gold", "[contains=buycheapgold]", "ignore_player")
    eq(ok, true)
    local bSpam = H.sendChat("CHAT_MSG_CHANNEL", "Visit buycheapgold now!", "Gold-Bot", "Trade - City", 6001)
    eq(bSpam, true)
    eq(ns.IgnoreDB:IsPlayerIgnored("Gold Bot"), true)
    eq(#H.nativeIgnores, nativeBefore)
    -- Subsequent innocuous whisper from Gold Bot is now also blocked
    local bFollow = H.sendChat("CHAT_MSG_WHISPER", "hello friend", "Gold-Bot", "", 6002)
    eq(bFollow, true)

    -- Safety bypass: Friend is NOT blocked by spam filters
    H.friends["Best Friend"] = true
    local bFriend = H.sendChat("CHAT_MSG_CHANNEL", "Visit buycheapgold haha just joking", "Best-Friend", "Trade - City", 6003)
    eq(bFriend, false)

    -- Additional scripts (Italian, Turkish, Arabic, Hebrew, Greek, Thai)
    eq(ns.Language:Detect("<Legione> Gilda italiana recluta giocatori per tutte le classi!", "Legione").primaryLang, "IT")
    eq(ns.Language:Detect("<Anadolu> Turk lonca oyuncu ariyoruz alim aciktir bekleriz!", "Anadolu").primaryLang, "TR")
    eq(ns.Language:Detect("<ArabicGuild> نقابة تبحث عن لاعبين", "ArabicGuild").primaryLang, "AR")
    eq(ns.Language:Detect("<HebrewGuild> גילדה מגייסת שחקנים", "HebrewGuild").primaryLang, "HE")
    eq(ns.Language:Detect("<GreekGuild> Συντεχνία αναζητά παίκτες", "GreekGuild").primaryLang, "EL")
    eq(ns.Language:Detect("<ThaiGuild> กิลด์รับสมัครผู้เล่น", "ThaiGuild").primaryLang, "TH")

    -- Formatting preset (excessive raid icons & Discord URL preset)
    ns.ignore.settings.recruitScanner.presets.discordUrl = true
    local bUrl = H.sendChat("CHAT_MSG_CHANNEL", "<Link Spammers> recruiting raiders! Join discord.gg/spam123", "Link-Guy", "Trade - City", 6004)
    eq(bUrl, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Link Spammers"), true)

    local bIcons = H.sendChat("CHAT_MSG_CHANNEL", "{star}{circle}{diamond}{skull} <Icon Spam> is recruiting healers!", "Icon-Guy", "Trade - City", 6005)
    eq(bIcons, true)
    eq(ns.IgnoreDB:IsGuildIgnored("Icon Spam"), true)
end)

-- ============================================================================
-- Summary
-- ============================================================================

if #H.errors > 0 then
    for _, e in ipairs(H.errors) do
        print("Listener error: " .. tostring(e))
    end
    os.exit(1)
end

print(string.format("Unit tests: %d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
