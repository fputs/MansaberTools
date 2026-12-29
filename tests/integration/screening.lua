local H = dofile("tests/harness.lua")
local n = H.load()
n.lfg.settings.captureAlways = true
local t = n.WhisperTracker
for _, name in ipairs({ "One", "Two" }) do
    n.Cache:Upsert(name, { guild = "Phoenix", zone = "Hidden Dock" })
    H.fire("CHAT_MSG_WHISPER", "hola invita porfa", name)
end
local c = t.candidates.one
assert(c.facts.language and c.facts.language.code == "ES")
assert(not c.facts.travel)
assert(n.Zones:LearnSubzone("Hidden Dock", "Stormwind City"))
assert(c.facts.travel and c.facts.travel.status == "same")
n.Zones:LearnSubzone("Hidden Dock", "Darkshore")
assert(not select(2, n.Zones:ResolveZone("Hidden Dock")))

n.LFGSetDebugMode(true)
t:InjectPresetFake("One")
assert(t.candidates.one == c and #c.whispers == 1 and not n.WhoQueue.mockProfiles.one)
t:InjectPresetFake("Other")
assert(n.WhoQueue:RunMockForName("Other"))
H.fire("CHAT_MSG_WHISPER", "inv", "Other")
H.advance(1)
assert(not t.candidates.other.isFake and not t.candidates.other.guild)
t:InjectPresetFake()
n.GroupFinder:SetFakeListing(true)
n.LFGSetDebugMode(false)
assert(#t:GetCandidates() == 3 and not next(n.WhoQueue.mockProfiles) and not n.GroupFinder.fakeListed)
assert(#H.errors == 0, H.errors[1])

n = H.load(n.db)
assert(not select(2, n.Zones:ResolveZone("Hidden Dock")))
H.subZone = H.secret("Secret")
H.fire("ZONE_CHANGED")
assert(#H.errors == 0, H.errors[1])
print("Zone learning, factual language detection and simulations passed")
