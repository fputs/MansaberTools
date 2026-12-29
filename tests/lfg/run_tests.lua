local H = dofile("tests/harness.lua")

-- 1. Zones & travel proximity
do
    local n = H.load(nil, function()
        _G.ERR_INVITE_PLAYER_S = "You have invited %s to join your group."
        _G.ERR_DECLINE_GROUP_S = "%s declines your group invitation."
    end)
    local z = n.Zones
    local proxSame = z:GetProximity("Blackrock Mountain", "Blackrock Depths")
    assert(proxSame.status == "same" and proxSame.hops == 0)
    local proxNear = z:GetProximity("Searing Gorge", "Blackrock Depths")
    assert(proxNear.status == "same_continent" and proxNear.hops == 1)
    local proxOther = z:GetProximity("Orgrimmar", "Stormwind City")
    assert(proxOther.status == "different_continent")
    assert(not select(2, z:ResolveZone("NotARealZoneXYZ")))
    assert(#H.errors == 0, H.errors[1])
end

-- 2. Factual WhisperTracker (no numeric scoring, natural sorting, level/travel/language facts)
do
    local n = H.load(nil, function()
        _G.ERR_INVITE_PLAYER_S = "You have invited %s to join your group."
        _G.ERR_DECLINE_GROUP_S = "%s declines your group invitation."
    end)
    H.lfg = { activityIDs = { 1 } }
    H.activities[1] = { fullName = "Blackrock Depths", minLevelSuggestion = 52, maxLevelSuggestion = 60 }
    H.fire("LFG_UPDATE")

    n.Cache:Upsert("Near Heal", { class = "PRIEST", level = 58, guild = "Good Folk", zone = "Blackrock Mountain" })
    n.Cache:Upsert("Far Low", { class = "MAGE", level = 46, guild = "Los Caballeros", zone = "Darnassus" })
    n.Cache:Upsert("Pref DPS", { class = "ROGUE", level = 60, guild = "Pals", zone = "Stormwind City" })
    local pref = n.Contacts:Pin("Pref DPS")
    n.Contacts:Edit(pref, "solid", "DPS", "Preferred", "Great kicks")

    H.fire("CHAT_MSG_WHISPER", "inv heal ready to go", "Near-Heal")
    H.advance(2)
    H.fire("CHAT_MSG_WHISPER", "hola amigo invita dps porfa", "Far-Low")
    H.advance(2)
    H.fire("CHAT_MSG_WHISPER", "inv dps", "Pref-DPS")

    local heal = n.WhisperTracker.candidates["near heal"]
    local low = n.WhisperTracker.candidates["far low"]
    assert(not heal.analysis, "Numeric scoring should be removed")
    assert(heal.role == "Healer" and heal.facts.travel.label == "Here" and heal.facts.levelFit == "ok")
    assert(heal.facts.language and heal.facts.language.code == "EN")
    assert(low.role == "DPS" and low.facts.levelFit == "very_low" and low.facts.travel.label == "Other cont")
    assert(low.facts.language and low.facts.language.code == "ES" and low.facts.language.isNonEn)

    -- Preferred contact sorts first; active candidates sort before withdrawn/stale
    local list = n.WhisperTracker:GetCandidates()
    assert(#list == 3 and list[1].key == "pref dps")
    H.fire("CHAT_MSG_WHISPER", "nvm found group", "Pref-DPS")
    list = n.WhisperTracker:GetCandidates()
    assert(list[3].key == "pref dps" and list[3].withdrawn)
    assert(#H.errors == 0, H.errors[1])
end

-- 3. Lightweight Roster seat counter & pending invite tracking
do
    local n = H.load(nil, function()
        _G.ERR_INVITE_PLAYER_S = "You have invited %s to join your group."
        _G.ERR_DECLINE_GROUP_S = "%s declines your group invitation."
    end)
    local invited = {}
    _G.InviteUnit = function(target) invited[#invited + 1] = target end
    H.leader = true
    H.groupSize = 4
    H.units.party1 = { first = "Ally", last = "One", role = "DAMAGER" }
    H.units.party2 = { first = "Ally", last = "Two", role = "DAMAGER" }
    H.units.party3 = { first = "Ally", last = "Three", role = "DAMAGER" }
    H.fire("GROUP_ROSTER_UPDATE")

    assert(n.Roster.state.count == 4 and n.Roster.state.open == 1)
    assert(n.Roster.state.need.Healer == 1 and n.Roster.state.need.Tank == 0)
    assert(n.Roster:Summary():find("Need Healer", 1, true))

    local h = n.Contacts:Pin("Elara Moon")
    n.Contacts:Edit(h, "", "Healer", "Preferred")
    assert(n.Roster:Needed(h) and n.Roster:CanInvite(h))
    assert(n:InvitePlayer(h) and invited[1] == "Elara-Moon")
    assert(n.Roster.state.open == 0 and n.Roster.state.reserved == 1 and not n.Roster:CanInvite(h))

    -- Decline frees the seat immediately
    H.fire("CHAT_MSG_SYSTEM", "Elara Moon declines your group invitation.")
    assert(n.Roster.state.open == 1 and n.Roster.status["elara moon"] == "declined")

    -- Re-invite and timeout frees the seat after 60s
    assert(n:InvitePlayer(h) and n.Roster.state.open == 0)
    H.advance(61, true)
    assert(n.Roster.state.open == 1 and n.Roster.status["elara moon"] == "timeout")

    -- External invite + roster join reconciles cleanly
    H.fire("CHAT_MSG_SYSTEM", "You have invited [Elara Moon] to join your group.")
    assert(n.Roster.state.open == 0 and n.Roster.pending["elara moon"].external)
    H.groupSize = 5
    H.units.party4 = { first = "Elara", last = "Moon", role = "HEALER" }
    H.fire("GROUP_ROSTER_UPDATE")
    assert(not n.Roster.pending["elara moon"] and n.Roster.status["elara moon"] == "joined")
    assert(n.Roster:Summary():find("Full", 1, true))
    assert(#H.errors == 0, H.errors[1])
end

-- 4. Contacts & Listings matching (Group Finder + LFG chat + unified search)
do
    local ids, rows, players
    local n = H.load(nil, function()
        ids = { 31, 45 }
        H.activities = {
            [1] = { fullName = "Blackrock Depths", shortName = "BRD" },
            [2] = { fullName = "Lower Blackrock Spire", shortName = "LBRS" },
        }
        rows = {
            [31] = { leaderName = "River-Moon", numMembers = 1, activityIDs = { 1, 2 }, age = 37, isDelisted = false },
            [45] = { leaderName = "River-Moss", numMembers = 2, activityID = 1, age = 23, isDelisted = false },
        }
        players = {
            [31] = { { name = "River Moon", lfgRoles = { healer = true }, isLeader = true } },
            [45] = {
                { name = "River Moss", assignedRole = "TANK", isLeader = true },
                { name = "River Moons", lfgRoles = { dps = true }, isLeader = false },
            },
        }
        _G.C_LFGList.GetFilteredSearchResults = function() return 2, ids end
        _G.C_LFGList.GetSearchResultInfo = function(id) return rows[id] end
        _G.C_LFGList.GetSearchResultPlayerInfo = function(id, i) return players[id][i] end
    end)

    local r1 = n.Contacts:Pin("River Moon")
    local r2 = n.Contacts:Pin("River Moss")
    local r3 = n.Contacts:Pin("Chat Friend")
    n.Contacts:Edit(r1, "chill", "Healer", "Preferred", "Top priest")
    H.fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")

    assert(n.Listings:Summary(r1.name):find("Looking", 1, true))
    assert(n.Listings:Summary(r2.name):find("Recruiting", 1, true))
    -- Unified search matches note, tag, name, or active dungeon listing!
    assert(#n.Contacts:List({ search = "BRD" }) == 2)
    assert(#n.Contacts:List({ search = "LBRS", listed = "Looking" }) == 1)
    assert(#n.Contacts:List({ search = "Top priest" }) == 1)
    assert(#n.Contacts:List({ search = "chill", preferred = true }) == 1)

    -- LFG channel ad matching & withdrawal
    H.fire("CHAT_MSG_CHANNEL", "LFG BRD healer", "Chat-Friend", "", "", "", "", 0, 2, "LookingForGroup", 0, 5)
    assert(n.Listings:Summary(r3.name):find("LFG chat", 1, true))
    assert(#n.Contacts:List({ search = "BRD" }) == 3)
    H.fire("CHAT_MSG_CHANNEL", "nvm full", "Chat-Friend", "", "", "", "", 0, 2, "LookingForGroup", 0, 6)
    assert(#n.Listings:Evidence(r3.name) == 0)

    -- Delisting clears stale Finder result
    rows[31].isDelisted = true
    H.fire("LFG_LIST_SEARCH_RESULT_UPDATED", 31)
    assert(#n.Listings:Evidence(r1.name) == 0)

    -- Legacy schema upgrade (v1/v5 screener + formation -> db.lfg + db.contacts)
    local migrated = H.load({
        dbVersion = 5,
        modules = { screener = true, contacts = true },
        screener = { settings = { captureAlways = true, staleMinutes = 15 }, learnedZones = { ["old cave"] = "westfall" } },
        formation = { tanking = false },
        contacts = { ["river moon"] = { name = "River Moon", role = "Healer", preference = "Preferred", tags = "BRD", pinned = true } },
    })
    assert(migrated.Enabled("lfg") and migrated.lfg.settings.captureAlways == true)
    assert(migrated.lfg.settings.staleMinutes == 15 and migrated.lfg.settings.tanking == false)
    assert(migrated.lfg.learnedZones["old cave"] == "westfall")
    assert(migrated.Contacts:Get("River Moon").pinned)
    assert(#H.errors == 0, H.errors[1])
end

print("LFG core unit tests passed")
