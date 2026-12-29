local H = dofile("tests/harness.lua")

-- A retry cannot revive a superseded decision or duplicate an open review.
local n = H.load()
n.IgnoreDB:WhitelistGuild("Oak")
n.IgnoreDB:AddGuild("Ash")
n.ignore.settings.recruitScanner.mode = "review"
H.sendChat("CHAT_MSG_CHANNEL", "<Local> recruiting GDKP", "One", "Trade", 1)
local d = n.Import(n.db, {
    dbVersion=2, guilds={oak={name="Oak",source="manual"}}, guildWhitelist={ash={name="Ash"}},
    reviewQueue={{guildKey="local",guildName="LOCAL",status="queued",id=1}},
    guildCache={a={updatedAt=H.now,source="target"}},
}, {cache={a={guild="Ignored",updatedAt=H.now-1}}})
assert(d.ignore.guildWhitelist.oak and not d.ignore.guilds.oak)
assert(d.ignore.guilds.ash and not d.ignore.guildWhitelist.ash)
assert(#d.ignore.reviewQueue == 1 and #d.conflicts == 3 and d.ignore.nextAuditId == 3)
assert(d.observations.a.guild == "Ignored" and d.observations.a.guildUpdatedAt == H.now-1)
d.holdNative, d.staged = true, {ignore={dbVersion=2}}
d.ignore.settings.syncNativeIgnores = true
assert(n.Import(d).ignore.settings.syncNativeIgnores)
assert(not pcall(n.Import, {ignore={dbVersion=3}}))
assert(not pcall(n.Import, nil, {players={one={name="Two",source="manual"}}}))
assert(not pcall(n.Import, nil, {guildCache={a={guild={}}}}))

-- Login must reconcile expired manual records only against a readable list.
n = H.load({ignore={players={
    bob={name="Bob",source="manual",expiresAt=100,nativeSynced=true},
    sam={name="Sam",source="spam_filter"},
}}}, function() H.nativeIgnores={"Bob","Sam"} end)
assert(not n.ignore.players.bob and #H.nativeIgnores == 1 and H.nativeIgnores[1] == "Sam")
assert(not n.ignore.players.sam.nativeSynced)
H.nativeIgnores={}
H.fire("IGNORELIST_UPDATE")
assert(n.ignore.players.sam)
n.IgnoreDB:AddPlayer("New")
_G.C_FriendList.DelIgnore = function() end
n.IgnoreDB:RemovePlayer("New")
n.IgnoreDB:AddPlayer("New", {note="replaced"})
H.nativeIgnores={}
H.fire("IGNORELIST_UPDATE")
assert(n.ignore.players.new.note == "replaced" and H.nativeIgnores[1] == "New")

n = H.load()
n.lfg.settings.captureAlways=true
H.friends["Bob Ray"]=true
H.fire("CHAT_MSG_WHISPER","hi there","Bob-Ray")
assert(#n.WhisperTracker:GetCandidates() == 0)
H.fire("CHAT_MSG_WHISPER","inv","Joe")
local q=n.WhoQueue
q:MarkSecureWhoSent("Joe")
H.fire("CHAT_MSG_SYSTEM","0 players total")
H.fire("CHAT_MSG_WHISPER","thanks","Joe")
assert(n.WhisperTracker.candidates.joe.whoStatus == "not_found" and q:GetCount() == 0)
H.fire("CHAT_MSG_WHISPER","inv","Joe")
assert(q:GetCount() == 1)

n=H.load()
n.lfg.settings.captureAlways=true
for _, name in ipairs({"One","Two"}) do
    n.Cache:Upsert(name,{zone="Stormwind City",guild=name})
    H.fire("CHAT_MSG_WHISPER","inv",name)
end
q=n.WhoQueue
q:Enqueue("Two",true)
q:MarkSecureWhoSent("One")
H.whoResults={{fullName="One",fullGuildName="First",area="Stormwind City"},
              {fullName="Two",fullGuildName="Second",area="Stormwind City"}}
H.fire("WHO_LIST_UPDATE")
assert(q:GetCount()==0 and not q.manual.two and not q.pendingKey)
assert(#H.errors==0,H.errors[1])
print("Import, native, social and lookup regressions passed")

n = H.load(nil,function()
    _G.C_Map = {
        GetMapInfo = function() return H.secret({}) end,
        GetMapChildrenInfo = function() return {
            {mapID=1,name="Darkshore"}, {mapID=2,name="Westfall"},
            {mapID=3,parentMapID=1,name="Hidden Village"},
            {mapID=4,parentMapID=2,name="Hidden Village"},
            {mapID=5,parentMapID=1,name="Secret Lake"},
            {mapID=6,parentMapID=99,name="Restricted"},
        } end,
    }
end)
assert(n.lfg.learnedZones["hidden village"] == false)
n.Zones:LearnSubzone("Secret Lake","Darkshore",true)
assert(n.lfg.learnedZones["secret lake"] == "darkshore")
n = H.load(n.db)
assert(not select(2,n.Zones:ResolveZone("Hidden Village")))
assert(n.Zones:ResolveZone("Secret Lake") == "darkshore")
n.ignore.settings.guildCacheMaxEntries = 1
n.ignore.settings.guildCacheTTL = 10
n.Cache:Upsert("Zed",{guild="Old"})
n.Cache:Upsert("Ace",{guild="New",zone="Westfall"})
assert(n.Cache:GetEntryCount() == 1 and n.Cache:GetKnownMemberCount("New") == 1)
H.advance(11)
assert(n.Cache:IsZoneFresh("Ace") and not n.Cache:IsGuildFresh("Ace"))
assert(#H.errors == 0,H.errors[1])
print("Map ambiguity and independent retention passed")

n = H.load({ignore={players={late={name="Late",source="manual",expiresAt=100}}}},function()
    H.nativeIgnores = {"Late", H.secret("unreadable")}
end)
assert(#H.nativeIgnores == 2 and not n.ignore.players.late)
H.nativeIgnores[2] = "Other"
H.fire("IGNORELIST_UPDATE")
assert(#H.nativeIgnores == 1 and H.nativeIgnores[1] == "Other")
local requests = 0
H.addIgnore = function() requests = requests + 1 end
n.IgnoreDB:AddPlayer("Retry")
n.SetEnabled("ignore",true)
assert(requests == 1 and not n.ignore.players.retry.nativeSynced)
H.advance(31,true)
assert(requests == 2)
n.SetEnabled("ignore",false)
H.advance(31,true)
assert(requests == 2)

n = H.load()
local buttons = {}
local root = {
    CreateDivider=function() end, CreateTitle=function() end,
    CreateButton=function(_,label,fn) buttons[label]=fn end,
}
H.units.target = {first="Sam",last="Roy",guild="Oak"}
n.IgnoreDB:AddPlayer("Sam Roy")
n.Safeguards._ModifyUnitMenu(nil,root,{unit="target"})
n.IgnoreDB:AddPlayer("Sam Roy",{note="replacement"})
n.IgnoreDB:WhitelistGuild("Oak")
buttons["Unignore Player (Mansaber Tools)"]()
buttons["Ignore Guild <Oak>"]()
assert(n.IgnoreDB:GetPlayer("Sam Roy").note == "replacement" and n.IgnoreDB:IsGuildWhitelisted("Oak"))
assert(not n.WhoQueue:Enqueue('""',true))
assert(#H.errors == 0,H.errors[1])
print("Partial native snapshots, retries, stale menus and input validation passed")

local repaired = n.Import({ignore={
    guilds={oak={name="Oak"}}, guildWhitelist={oak={name="Oak"}},
    reviewQueue={{id=4,guildName="Ash",status="queued"},{id=7,guildName="ASH",status="queued"}},
}})
assert(#repaired.conflicts == 2 and repaired.ignore.guildWhitelist.oak and not repaired.ignore.guilds.oak)
assert(#repaired.ignore.reviewQueue == 1 and repaired.ignore.nextAuditId == 8)
n = H.load(repaired)
assert(n.RecruitScanner:ApproveQueuedEntry(4) and n.ignore.guilds.ash.auditId == 4)
assert(n.RecruitScanner:UndoAuditEntry(4,false))
assert(#H.errors == 0,H.errors[1])
print("Saved conflict recovery and audit ownership passed")
