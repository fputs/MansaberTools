local H = dofile("tests/harness.lua")
for _, name in ipairs({ "ignore", "lfg" }) do
    local ns = H.load()
    ns.SetEnabled(name, false)
    ns = H.load(ns.db)
    local n = #H.tickers
    H.fire("PLAYER_LOGIN")
    H.fire("ADDON_LOADED", "MansaberTools")
    assert(not ns.Enabled(name) and #H.tickers == n and #H.chatFilters.CHAT_MSG_WHISPER == 1)
    ns.lfg.settings.captureAlways = true
    ns.IgnoreDB:AddPlayer("Some One")
    H.fire("PARTY_INVITE_REQUEST", "Some One")
    H.fire("CHAT_MSG_WHISPER", "inv", "Other One")
    if name == "ignore" then
        assert(H.declinedGroups == 0 and #H.nativeIgnores == 0)
        assert(not H.sendChat("CHAT_MSG_WHISPER", "inv", "Some One"))
        assert(ns.WhisperTracker.candidates["other one"])
    else
        assert(not next(ns.WhisperTracker.candidates))
    end
    assert(#H.errors == 0, H.errors[1])
end
local ns = H.load(nil, function() _G.C_AddOns.IsAddOnLoaded = function() return true end end)
assert(ns.conflict and not ns.db and not next(H.chatFilters))
local original = { staged = { ignore = { players = { one = { source = "manual" } } } } }
ns = H.load(original, nil, function() H.fire("ADDON_LOADED", "Screener") end)
assert(ns.conflict and not ns.ready and MansaberToolsDB == original and original.staged.ignore)
assert(not next(H.chatFilters) and not SlashCmdList.MANSABER and not next(H.nativeIgnores))
assert(#H.errors == 0, H.errors[1])
print("Startup and module switches passed")
