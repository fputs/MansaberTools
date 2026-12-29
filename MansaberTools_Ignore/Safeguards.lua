local ns = MansaberTools

local Safeguards = {
    _warnedGroupKeys = {},
}
ns.Safeguards = Safeguards

-- === Auto-Decline Invites & Duels + Group Roster Warnings ===

local function CheckGroupRoster()
    if not ns.Enabled("ignore") or not ns.ignore.settings.warnGroupRoster or not ns.IgnoreDB then
        return
    end
    local num = ns.Read(GetNumGroupMembers) or 0
    if num <= 0 then
        wipe(Safeguards._warnedGroupKeys)
        return
    end

    local present = {}
    ns.ForEachGroupUnit(function(unit)
        local fullName = ns.GetUnitFullName(unit)
        if fullName then
            local key = ns.NormalizeKey(fullName)
            present[key] = true
            if not Safeguards._warnedGroupKeys[key] then
                local isIgnored, kind, rec = ns.IgnoreDB:IsPlayerIgnored(fullName)
                if isIgnored then
                    Safeguards._warnedGroupKeys[key] = true
                    if kind == "guild" then
                        ns.Print(string.format("|cffff6b6bWARNING:|r Group member |cffffff00%s|r belongs to ignored guild |cffff6b6b<%s>|r (%s)",
                            fullName, tostring(rec and rec.name), tostring(rec and rec.reason or "")))
                    else
                        local noteText = (rec and rec.note and rec.note ~= "") and (" — " .. rec.note) or ""
                        ns.Print(string.format("|cffff6b6bWARNING:|r Group member |cffffff00%s|r is on your ignore list%s",
                            fullName, noteText))
                    end
                end
            end
        end
    end)

    for k in pairs(Safeguards._warnedGroupKeys) do
        if not present[k] then
            Safeguards._warnedGroupKeys[k] = nil
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("GUILD_INVITE_REQUEST")
frame:RegisterEvent("PARTY_INVITE_REQUEST")
frame:RegisterEvent("DUEL_REQUESTED")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")

frame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if not ns.Enabled("ignore") or not ns.IgnoreDB then
        return
    end

    if event == "GUILD_INVITE_REQUEST" then
        local inviter = ns.SafeString(arg1)
        local guildName = ns.SafeString(arg2)
        if ns.ignore.settings.autoDeclineGuildInvites then
            local guildBlocked = guildName and ns.IgnoreDB:IsGuildIgnored(guildName)
            local playerBlocked = inviter and ns.IgnoreDB:IsPlayerIgnored(inviter)
            if guildBlocked or playerBlocked then
                if DeclineGuild then
                    DeclineGuild()
                end
                if GuildInviteFrame and GuildInviteFrame.Hide then
                    GuildInviteFrame:Hide()
                end
                ns.Print(string.format("Auto-declined guild invite from %s (|cffff6b6b<%s>|r).",
                    tostring(inviter or "?"), tostring(guildName or "?")))
            end
        end
    elseif event == "PARTY_INVITE_REQUEST" then
        local inviter = ns.SafeString(arg1)
        if inviter and ns.ignore.settings.autoDeclinePartyInvites then
            local blocked, kind, rec = ns.IgnoreDB:IsPlayerIgnored(inviter)
            if blocked then
                if DeclineGroup then
                    DeclineGroup()
                end
                if StaticPopup_Hide then
                    StaticPopup_Hide("PARTY_INVITE")
                end
                local why = (kind == "guild") and ("ignored guild <" .. tostring(rec and rec.name) .. ">") or "ignored player"
                ns.Print(string.format("Auto-declined party invite from |cffffff00%s|r (%s).", inviter, why))
            end
        end
    elseif event == "DUEL_REQUESTED" then
        local challenger = ns.SafeString(arg1)
        if challenger and ns.ignore.settings.autoDeclineDuels then
            local blocked = ns.IgnoreDB:IsPlayerIgnored(challenger)
            if blocked then
                if CancelDuel then
                    CancelDuel()
                end
                if StaticPopup_Hide then
                    StaticPopup_Hide("DUEL_REQUESTED")
                end
                ns.Print("Auto-declined duel from |cffffff00" .. challenger .. "|r.")
            end
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        CheckGroupRoster()
    end
end)

-- === Unit Tooltip & Context Menu Providers (registered into Core Hooks) ===

ns:RegisterTooltipProvider("ignore", 20, function(tooltip, unit, fullName)
    if not ns.Enabled("ignore") or not ns.IgnoreDB then return end
    local liveGuild = GetGuildInfo and ns.SafeString(GetGuildInfo(unit))
    local isIgnored, kind, rec = ns.IgnoreDB:IsPlayerIgnored(fullName)
    if liveGuild ~= nil and kind == "guild" then isIgnored = false end
    if not isIgnored and liveGuild and liveGuild ~= "" then
        local gIgnored, gRec = ns.IgnoreDB:IsGuildIgnored(liveGuild)
        if gIgnored then
            isIgnored, kind, rec = true, "guild", gRec
        end
    end

    if isIgnored then
        if kind == "guild" then
            local reasonText = (rec and rec.reason and rec.reason ~= "") and (" (" .. rec.reason .. ")") or ""
            tooltip:AddLine("|cffff5252[Mansaber Tools: Ignored Guild: <" .. tostring(rec and rec.name) .. ">]|r" .. reasonText)
        else
            local noteText = (rec and rec.note and rec.note ~= "") and (" — " .. rec.note) or ""
            tooltip:AddLine("|cffff5252[Mansaber Tools: Ignored Player]|r" .. noteText)
        end
    end
end)

ns:RegisterUnitMenuProvider("ignore", 20, function(actions, _, fullName, guildName)
    if not ns.Enabled("ignore") or not ns.IgnoreDB then return end
    local directRec = ns.IgnoreDB:GetPlayer(fullName)
    if directRec then
        actions[#actions + 1] = {
            label = "Unignore Player (Mansaber Tools)",
            fn = function()
                if not ns.Enabled("ignore") or ns.IgnoreDB:GetPlayer(fullName) ~= directRec then return end
                if not ns.IgnoreDB:RemovePlayer(fullName) then return end
                ns.Print("Removed player from ignore list: |cff66bb6a" .. fullName .. "|r")
            end,
        }
    else
        actions[#actions + 1] = {
            label = "Ignore Player (Mansaber Tools)",
            fn = function()
                if not ns.Enabled("ignore") or ns.IgnoreDB:GetPlayer(fullName) then return end
                if not ns.IgnoreDB:AddPlayer(fullName, { source = "manual" }) then return end
                ns.Print("Ignored player: |cffff6b6b" .. fullName .. "|r")
            end,
        }
    end

    if guildName then
        local ignored, guildRec = ns.IgnoreDB:IsGuildIgnored(guildName)
        local gKey = ns.NormalizeGuildKey(guildName)
        local whitelist = ns.ignore.guildWhitelist[gKey]
        if ignored then
            actions[#actions + 1] = {
                label = "Unignore Guild <" .. guildName .. ">",
                fn = function()
                    if not ns.Enabled("ignore") or ns.IgnoreDB:GetGuildByKey(gKey) ~= guildRec then return end
                    if not ns.IgnoreDB:RemoveGuild(guildName) then return end
                    ns.Print("Unignored guild: |cff66bb6a<" .. guildName .. ">|r")
                end,
            }
        elseif not ns.IgnoreDB:IsOwnGuild(guildName) then
            actions[#actions + 1] = {
                label = "Ignore Guild <" .. guildName .. ">",
                fn = function()
                    if not ns.Enabled("ignore") or ns.IgnoreDB:GetGuildByKey(gKey)
                        or ns.ignore.guildWhitelist[gKey] ~= whitelist then return end
                    if not ns.IgnoreDB:AddGuild(guildName, { source = "manual", force = true }) then return end
                    ns.Print("Ignored guild: |cffff6b6b<" .. guildName .. ">|r")
                end,
            }
        end
    end
end)

-- Exposed for unit tests (delegates to Core's unified tooltip/menu dispatchers)
Safeguards._OnUnitTooltip = function(...) return ns.Hooks._OnUnitTooltip(...) end
Safeguards._ModifyUnitMenu = function(...) return ns.Hooks._ModifyUnitMenu(...) end
Safeguards._CheckGroupRoster = CheckGroupRoster
