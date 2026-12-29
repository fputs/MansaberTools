local H = dofile("tests/harness.lua")
local ns = H.load()
local t, q, cache = ns.WhisperTracker, ns.WhoQueue, ns.Cache
ns.lfg.settings.captureAlways = true
local function whisper(name, text)
    H.fire("CHAT_MSG_WHISPER", text or "inv tank", name)
    return t.candidates[ns.NormalizeKey(name)]
end
local a = whisper("A")
local b = whisper("B")
q:MarkSecureWhoSent("A")
H.whoResults = {
    {fullName="A", fullGuildName="", area="Westfall"},
    {fullName="B", fullGuildName=H.secret("hidden"), area="Westfall"},
}
H.fire("WHO_LIST_UPDATE")
assert(not q:IsPending() and q:GetCount() == 1 and q:PeekNext() == "b")
assert(a.guild == "" and b.guild == nil)
cache:Upsert("B", {guild="Bee"})
assert(q:GetCount() == 0)
H.advance(181)
whisper("A")
assert(a.zone == nil and a.staleZone == "Westfall" and q.queuedSet.a)
whisper("A", "nvm")
assert(not q.queuedSet.a)
whisper("A")
assert(q.queuedSet.a)
q:MarkSecureWhoSent("A")
t:ClearCandidates()
a = whisper("A")
assert(q:GetCooldownRemaining() > 5 and not q:IsPending())
H.advance(5)
assert(a.whoStatus == "queued")
H.advance(1)
q:MarkSecureWhoSent("A")
H.advance(5, true)
assert(a.whoStatus == "timeout" and q:GetCount() == 0)
whisper("A")
assert(q:GetCount() == 1)
H.fire("CHAT_MSG_SYSTEM", "[A]: Level 45 Human Mage <Two> - Westfall")
assert(q:GetCount() == 0 and a.guild == "Two")
SlashCmdList.MANSABER("who A")
t:ReevaluateAll()
assert(q:GetCount() == 1)
H.groupSize, H.units.party1 = 2, {first="A"}
H.fire("GROUP_ROSTER_UPDATE")
assert(a.inGroup and q:GetCount() == 0)
ns.ignore.settings.guildCacheMaxEntries = 10
for i=1,10 do cache:Upsert("Other"..i, {guild="Bee"}) end
assert(cache:GetEntryCount() <= 10)
assert(#H.errors == 0, H.errors[1])
print("Who lifecycle and freshness passed")
