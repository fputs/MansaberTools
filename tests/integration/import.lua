local H = dofile("tests/harness.lua")
local ns = H.load()
local ignore = {
    dbVersion = 1, settings = { syncNativeIgnores = false }, spamFilters = {},
    players = { ["a-b"] = {note="alt"}, ["A B"] = {note="first"} },
    guildCache = { x = {guild="Ad", source="recruit_ad", updatedAt=H.now} },
    auditLog = { {id=32, guildKey="a", guildName="A", status="queued"} },
}
local screen = {
    dbVersion = 2, playerNotes = {["A-B"]="tank"}, sessionLog = {"private"},
    cache = { x = {guild="Direct", zone="Westfall", updatedAt=H.now-100}, y = {source="sim"} },
}
local first = ns.Import(nil, ignore)
assert(not first.imports.screener and #first.conflicts == 1)
first.ignore.players["a b"].note = "edited"
local db = ns.Import(first, ignore, screen)
assert(db.imports.ignore.version == 1 and db.imports.screener.complete)
assert(db.ignore.players["a b"].note == "edited" and db.playerNotes["a b"] == "tank")
assert(db.observations.x.guild == "Direct" and not db.observations.y and not db.lfg.sessionLog)
assert(not db.ignore.settings.syncNativeIgnores and #db.ignore.spamFilters == 0)
assert(db.ignore.nextAuditId == 33 and #db.ignore.reviewQueue == 1)
assert(ignore.dbVersion == 1 and not ignore.reviewQueue and first.observations.x.guild == "Ad")
assert(not pcall(ns.Import, {dbVersion=6}))
assert(not pcall(ns.Import, db, {dbVersion=3}))
assert(not pcall(ns.Import, nil, {players={x=true}}))
local bad = {staged={ignore=ignore, screener={settings="bad"}}}
local failed = H.load(bad)
assert(not failed.db and MansaberToolsDB == bad and bad.staged.ignore == ignore and #H.nativeIgnores == 0)
local loaded = H.load({holdNative=true, staged={ignore={players={a={source="manual"}}}}})
assert(not loaded.db.staged and #H.nativeIgnores == 0 and not loaded.ignore.settings.syncNativeIgnores)
assert(#H.errors == 0, H.errors[1])
print("Import and failure recovery passed")

-- A later ILP transfer can encounter audit IDs and rules already in use.
local live = H.load()
live.ignore.settings.recruitScanner.mode = "review"
H.sendChat("CHAT_MSG_CHANNEL", "<Local> recruiting GDKP", "One", "Trade", 1)
assert(live.RecruitScanner:GetQueuedCount() == 1)
live.FilterEngine:AddSpamFilter("local", "[word=hello]")
local legacy = {
    dbVersion = 2,
    guilds = { guild = { name="Guild", auditId=1, source="auto_lang" } },
    auditLog = {{id=1,guildName="Guild",guildKey="guild",status="ignored",source="auto_lang"}},
    spamFilters = {{id="custom",name="old",enabled=false,hits=43,expr=" [word=ABC] "}},
    players = { old={expiresAt=H.now-1, source="manual"} },
}
local later = live.Import(live.db, legacy)
assert(later.ignore.guilds.guild.auditId == 2 and later.ignore.nextAuditId == 3)
assert(later.ignore.spamFilters[6].name == "local")
local rule = later.ignore.spamFilters[7]
assert(rule.name == "old" and not rule.enabled and rule.hits == 43 and rule.expr == " [word=ABC] ")
live = H.load(later)
assert(live.RecruitScanner:UndoAuditEntry(2, false) and live.RecruitScanner:GetQueuedCount() == 1)
assert(not live.ignore.players.old and #H.nativeIgnores == 0)
assert(#H.errors == 0,H.errors[1])
