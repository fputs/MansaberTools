local H = dofile("tests/harness.lua")
local ns = H.load(nil, function()
    _G.C_FriendList, _G.C_LFGList, _G.C_Map, _G.Menu, _G.TooltipDataProcessor = nil, nil, nil, nil, nil
    _G.GetGuildInfo, _G.GetPlayerInfoByGUID, _G.GetRealZoneText, _G.GetBuildInfo = nil, nil, nil, nil
    _G.ChatFrameUtil, _G.GetBindingKey, _G.C_Timer = nil, nil, nil
end)
SlashCmdList.MANSABER("diag")
SlashCmdList.MANSABER("always")
H.fire("CHAT_MSG_WHISPER", "inv", "Someone")
H.fire("WHO_LIST_UPDATE")
ns.IgnoreDB:AddPlayer("Someone")
assert(not ns.WhisperTracker:CanAct(ns.WhisperTracker.candidates.someone))
assert(#H.errors == 0, H.errors[1])

ns = H.load()
SlashCmdList.MANSABER("always")
ns.ignore.settings.recruitScanner.mode = "review"
H.sendChat("CHAT_MSG_CHANNEL", "<Queued> recruiting GDKP", "Ad Guy", "Trade", 1, 2)
assert(ns.RecruitScanner:GetQueuedCount() == 1)
H.fire("CHAT_MSG_WHISPER", "inv", "Ad-Guy")
local c = ns.WhisperTracker.candidates["ad guy"]
assert(c and not c.guild and ns.WhisperTracker:CanAct(c))
ns.Cache:Upsert("Ad Guy", { guild = "Queued", zone = "Westfall" })
assert(ns.WhisperTracker:CanAct(c))
assert(ns.RecruitScanner:ApproveQueuedEntry(1))
assert(c.blocked and not ns.WhisperTracker:CanAct(c))
ns.IgnoreDB:SetExpiry("guild", "Queued", 1)
H.advance(86401, true)
assert(not c.blocked and ns.WhisperTracker:CanAct(c))
assert(not c.guild and c.staleGuild == "Queued")
H.fire("CHAT_MSG_WHISPER", H.secret("private"), "Somebody")
H.fire("CHAT_MSG_WHISPER", "private", H.secret("Somebody"))
assert(#ns.WhisperTracker:GetCandidates() == 1)
ns.SetEnabled("lfg", false)
H.lfg = { activityIDs = { 100 } }
H.fire("LFG_UPDATE")
assert(not ns.LFGUI:IsOpen() and not next(ns.WhisperTracker.candidates))
assert(#H.errors == 0, H.errors[1])

ns = H.load()
ns.IgnoreDB:AddPlayer("One", { note = "keep" })
H.nativeIgnores = { "Two", "Two" }
H.fire("IGNORELIST_UPDATE")
assert(ns.IgnoreDB:GetPlayer("One").note == "keep")
H.nativeIgnores = { "One" }
_G.C_FriendList.DelIgnore = function() end
ns.IgnoreDB:RemovePlayer("One")
H.fire("IGNORELIST_UPDATE")
assert(not ns.ignore.players.one and ns.IgnoreDB._pendingNativeRemovals.one)
H.nativeIgnores = {}
H.fire("IGNORELIST_UPDATE")
assert(not next(ns.IgnoreDB._pendingNativeRemovals))
assert(#H.errors == 0, H.errors[1])
print("Missing APIs, review, expiry and native acknowledgement checks passed")
