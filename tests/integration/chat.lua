local H = dofile("tests/harness.lua")

local function setup()
    local n = H.load()
    H.lfg = { activityIDs = { 1 } }
    H.activities[1] = { fullName = "Blackrock Depths" }
    H.fire("LFG_UPDATE")
    n.lfg.settings.debugMode = true
    return n
end

local function deliver(name, text, id, rawFirst)
    local function raw()
        H.fire("CHAT_MSG_WHISPER", text, name, "", "", "", "", 0, 2, "", 0, id, "G1")
    end
    if rawFirst then raw() end
    local blocked = H.sendChat("CHAT_MSG_WHISPER", text, name, "", id, 2)
    if not rawFirst then raw() end
    return blocked
end

local good = "60 prot tank right outside, ready to go!"
for _, first in ipairs({ true, false }) do
    for _, id in ipairs({ 42, false, 0, -1, H.secret(17) }) do
        for _, kind in ipairs({ "direct", "guild", "filter", "spam", "friend", "normal" }) do
            local n = setup()
            local allowed = kind == "friend" or kind == "normal"
            n.Cache:Upsert("Kaelen", { guild = "Iron Vanguard", zone = "Blackrock Mountain" })
            local text = good
            if kind == "direct" then n.IgnoreDB:AddPlayer("Kaelen", { syncNative = false })
            elseif kind == "guild" then n.IgnoreDB:AddGuild("Iron Vanguard")
            elseif kind == "filter" then text = "WTS boost"
            elseif kind == "spam" then n.FilterEngine:AddSpamFilter("test", "[word=prot]", "ignore_player")
            elseif kind == "friend" then H.friends.Kaelen = true; text = "WTS boost inv" end
            assert(deliver("Kaelen", text, id or nil, first) == not allowed, kind)
            local c = n.WhisperTracker.candidates.kaelen
            assert(n.ChatFilter.sessionBlocked == (allowed and 0 or 1))
            if allowed then
                assert(#c.whispers == 1 and c.guid == "G1" and n.WhisperTracker:CanAct(c))
                if kind == "normal" then
                    assert(c.role == "Tank" and c.facts.travel and c.facts.travel.status == "same")
                    assert(c.facts.language and c.facts.language.code == "EN")
                end
            else
                assert(not c and n.WhoQueue:GetCount() == 0)
                if kind == "filter" then assert(not n.IgnoreDB:GetPlayer("Kaelen") and n.ignore.spamFilters[2].hits == 1) end
                if kind == "spam" then assert(n.IgnoreDB:GetPlayer("Kaelen").source == "spam") end
                assert(#H.nativeIgnores == 0)
            end
            assert(#H.errors == 0, H.errors[1])
        end
    end
end

for _, path in ipairs({ "list", "system" }) do
    local n = setup()
    n.IgnoreDB:AddGuild("Iron Vanguard")
    assert(not deliver("Kaelen", good, 12, true))
    local c = n.WhisperTracker.candidates.kaelen
    n.WhoQueue:MarkSecureWhoSent("Kaelen")
    if path == "list" then
        H.whoResults = { { fullName = "Kaelen", fullGuildName = "Iron Vanguard", area = "Blackrock Mountain" } }
        H.fire("WHO_LIST_UPDATE")
    else
        H.fire("CHAT_MSG_SYSTEM", "[Kaelen]: Level 60 Human Warrior <Iron Vanguard> - Blackrock Mountain")
    end
    assert(c.blocked and not n.WhisperTracker:CanAct(c) and #n.WhisperTracker:GetCandidates() == 0)
    assert(not n.WhoQueue:IsPending() and n.WhoQueue:GetCount() == 0)
    n.ignore.settings.filterWhisper = false
    deliver("Kaelen", "private", 13)
    n.IgnoreDB:RemoveGuild("Iron Vanguard")
    assert(#c.whispers == 1 and n.WhisperTracker:CanAct(c))
    assert(#H.errors == 0, H.errors[1])
end
print("Chat delivery, gating and factual applicant screening passed")
