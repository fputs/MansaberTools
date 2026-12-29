local H = dofile("tests/harness.lua")
local n = H.load({
    ignore = { settings = { syncNativeIgnores = false } },
    lfg = { learnedZones = { ["hidden lake"] = "darkshore" } },
})
local run = SlashCmdList.MANSABER
assert(type(run) == "function" and _G.SLASH_MANSABER1 == "/mansaber")
for key in pairs(SlashCmdList) do assert(key == "MANSABER") end
for key in pairs(_G) do
    if key:match("^SLASH_") then assert(key == "SLASH_MANSABER1") end
    if key:match("^BINDING_") then assert(key:lower():find("mansabertools", 1, true)) end
end
assert(_G.BINDING_HEADER_MANSABERTOOLS == "Mansaber Tools")
assert(_G["BINDING_NAME_CLICK MansaberToolsWhoNextButton:LeftButton"])

run("help")
run("settings")
assert(n.SettingsUI:IsOpen() and n.SettingsUI.currentModule == "core")
run("show players")
assert(n.Management.activeTab == "players")
run("add Test Person | keep me")
run("sync")
assert(#H.nativeIgnores == 0 and H.printed[#H.printed]:find("Native sync is off"))
local statsStart = #H.printed + 1
run("stats")
local sawZones = false
for i = statsStart, #H.printed do
    if H.printed[i]:find("Learned zones: 1", 1, true) then sawZones = true end
end
assert(sawZones)
run("lfg")
assert(n.LFGUI:IsOpen() and _G.MansaberToolsWhoNextButton == n.LFGUI.whoNextBtn)
run("lfg hide")
assert(not n.LFGUI:IsOpen())
run("contacts")
assert(n.LFGUI:IsOpen() and n.LFGUI.activeTab == "contacts")
run("lfg hide")
run("debug ignore on")
assert(n.IsDebugMode() and not n.LFGIsDebugMode())
run("sim Trade|WTS boost")
assert(not n.LFGIsDebugMode())
run("debug lfg on")
run("debug ignore off")
assert(not n.IsDebugMode() and n.LFGIsDebugMode())
run("debug lfg off")
run("lfg off")
run("who Other Person")
assert(not n.Enabled("lfg") and n.WhoQueue:GetCount() == 0)
run("settings")
assert(n.SettingsUI:IsOpen())
run("lfg on")
run("who Other Person")
assert(n.WhoQueue:GetCount() == 1)
for _, line in ipairs(H.printed) do
    assert(not line:lower():find("/ilp") and not line:lower():find("/scr"))
end
n = H.load(n.db)
assert(n.IgnoreDB:GetPlayer("Test Person").note == "keep me")
assert(n.lfg.learnedZones["hidden lake"] == "darkshore" and not n.ignore.settings.syncNativeIgnores)
assert(#H.errors == 0, H.errors[1])
print("Single Mansaber Tools command, key bindings and saved settings passed")
