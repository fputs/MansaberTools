local ns = MansaberTools

local ChatFilter = {
    sessionBlocked = 0,
    _lineCache = {},     -- lineID -> { blocked = bool, reason = string }
    _lineOrder = {},     -- FIFO eviction order
    MAX_LINE_CACHE = 64,
    _registered = false,
}
ns.ChatFilter = ChatFilter

local CHAT_EVENTS = {
    "CHAT_MSG_CHANNEL",
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_EMOTE",
    "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_AFK",
    "CHAT_MSG_DND",
}

local function IsEventEnabled(event)
    local s = ns.ignore and ns.ignore.settings
    if not s then
        return false
    end
    if event == "CHAT_MSG_CHANNEL" then
        return s.filterChannels == true
    elseif event == "CHAT_MSG_SAY" then
        return s.filterSay == true
    elseif event == "CHAT_MSG_YELL" then
        return s.filterYell == true
    elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_AFK" or event == "CHAT_MSG_DND" then
        return s.filterWhisper == true
    elseif event == "CHAT_MSG_EMOTE" or event == "CHAT_MSG_TEXT_EMOTE" then
        return s.filterEmote == true
    end
    return false
end

local function IsBypassedSender(senderName, preview)
    local s = ns.ignore and ns.ignore.settings
    if not s or not senderName then
        return false
    end
    local key = ns.NormalizeKey(senderName)
    if not key then
        return false
    end

    -- Own character is always bypassed
    local selfKey = ns.NormalizeKey(ns.GetPlayerFullName())
    if selfKey and key == selfKey then
        return true
    end

    if s.bypassFriends and ns.IsFriend(senderName) then return true end

    if s.bypassOwnGuild and ns.GuildCache then
        local myGuild = ns.GetPlayerGuildName()
        if myGuild then
            local myKey = ns.NormalizeGuildKey(myGuild)
            local _, senderGuildKey, observed = ns.GuildCache:GetGuild(key, preview)
            if observed and myKey and myKey == senderGuildKey then
                return true
            end
        end
    end

    if s.bypassGroupMembers then
        local inGroup = false
        ns.ForEachGroupUnit(function(unit)
            if not inGroup then
                local uName = ns.GetUnitFullName(unit)
                if uName and ns.NormalizeKey(uName) == key then
                    inGroup = true
                end
            end
        end)
        if inGroup then
            return true
        end
    end

    return false
end

local function CacheLineResult(lineID, blocked, reason, event, sender)
    if not lineID or lineID == 0 then
        return
    end
    if not ChatFilter._lineCache[lineID] then
        table.insert(ChatFilter._lineOrder, lineID)
        while #ChatFilter._lineOrder > ChatFilter.MAX_LINE_CACHE do
            local oldest = table.remove(ChatFilter._lineOrder, 1)
            ChatFilter._lineCache[oldest] = nil
        end
    end
    ChatFilter._lineCache[lineID] = { blocked = blocked, reason = reason, event = event, sender = sender }
end

function ChatFilter:EvaluateMessage(event, rawMsg, sender, channelBaseName, lineID, preview)
    if not preview and not ns.Enabled("ignore") then return false end
    if not ns.ignore then
        return false, nil
    end
    if ns.IsSecret(rawMsg) or ns.IsSecret(sender) or ns.IsSecret(channelBaseName) then
        return false, nil
    end

    if preview or not ns.ValidLineID(lineID) then lineID = nil end

    -- Deduplicate across multiple ChatFrames firing for the exact same lineID
    if lineID and lineID ~= 0 then
        local cached = self._lineCache[lineID]
        if cached and cached.event == event and cached.sender == sender then
            return cached.blocked, cached.reason
        end
    end

    local blocked = false
    local reason = nil

    if IsEventEnabled(event) then
        local senderName = ns.NormalizeName(sender)
        local selfKey = ns.NormalizeKey(ns.GetPlayerFullName())
        local senderKey = ns.NormalizeKey(senderName)

        if not (selfKey and senderKey == selfKey) then
            -- 1. Direct player ignore OR cached ignored-guild member
            if ns.IgnoreDB and senderName then
                local isIgnored, kind, rec = ns.IgnoreDB:IsPlayerIgnored(senderName, preview)
                if isIgnored then
                    blocked = true
                    if kind == "guild" then
                        reason = "Ignored guild member: <" .. tostring(rec and rec.name) .. ">"
                    else
                        reason = "Ignored player: " .. senderName
                    end
                end
            end

            -- Skip automated recruitment/spam filters for friends, own guildmates, and group members
            local bypassed = (not blocked) and IsBypassedSender(senderName, preview)

            if not blocked and not bypassed then
                local ctx = ns.FilterEngine and ns.FilterEngine:BuildContext(rawMsg, channelBaseName) or nil

                if ctx then ctx.preview = preview end

                -- 2. Recruitment Scanner (General / Trade / configured channels)
                if ns.RecruitScanner then
                    local rBlock, rReason = ns.RecruitScanner:ProcessMessage(event, rawMsg, senderName, channelBaseName, ctx)
                    blocked, reason = rBlock, rReason
                end

                -- 3. Any channel mentioning an already-ignored guild (catches uncached alts anywhere)
                if not blocked and ns.RecruitScanner then
                    local mentionedGuild, _, isAd = ns.RecruitScanner:FindMentionedIgnoredGuild(rawMsg, preview)
                    if mentionedGuild then
                        if isAd and not preview and event == "CHAT_MSG_CHANNEL" and ns.GuildCache and senderName then
                            ns.GuildCache:RecordGuildMember(senderName, mentionedGuild, "guild_mention")
                        end
                        blocked = true
                        reason = "Mentioned ignored guild: <" .. mentionedGuild .. ">"
                    end
                end

                -- 4. GIL-style Chat Spam Filter Engine
                if not blocked and ns.FilterEngine and ctx then
                    local matchedFilter = ns.FilterEngine:MatchSpamFilters(ctx)
                    if matchedFilter then
                        blocked = true
                        reason = "Spam filter: " .. tostring(matchedFilter.name)
                        if not preview and matchedFilter.action == "ignore_player" and ns.IgnoreDB and senderName then
                            ns.IgnoreDB:AddPlayer(senderName, {
                                source = "spam",
                                note = "Auto-ignored by spam filter: " .. tostring(matchedFilter.name),
                                syncNative = false,
                            })
                        end
                    end
                end
            end
        end
    end

    if blocked and not preview then
        self.sessionBlocked = self.sessionBlocked + 1
        ns.Debug("Blocked [" .. tostring(channelBaseName or event) .. "] " .. tostring(sender) .. ": " .. tostring(reason))
        if ns.ignore.settings.announceBlocks then
            ns.Print("Blocked message from " .. tostring(sender) .. " (" .. tostring(reason) .. ")")
        end
    end

    CacheLineResult(lineID, blocked, reason, event, sender)
    return blocked, reason
end

-- Some events have no line ID. Coalesce only consecutive deliveries to
-- different frames in the same tick. A repeat in the same frame is a new post.
local lastDelivery
local function OnChatMessageFilter(frame, event, msg, sender, _, _, _, _, _, _, channelBaseName, _, lineID)
    if not ns.Enabled("ignore") then return false end
    if not ns.ValidLineID(lineID) then lineID = nil end
    if frame and GetTime and (not lineID or lineID == 0)
        and not ns.IsSecret(msg) and not ns.IsSecret(sender) and not ns.IsSecret(channelBaseName)
    then
        local now, prev = GetTime(), lastDelivery
        if prev and prev.time == now and prev.event == event and prev.msg == msg
            and prev.sender == sender and prev.channel == channelBaseName and not prev.frames[frame]
        then
            prev.frames[frame] = true
            return prev.blocked
        end
        local blocked = ChatFilter:EvaluateMessage(event, msg, sender, channelBaseName)
        lastDelivery = {
            time = now, event = event, msg = msg, sender = sender, channel = channelBaseName,
            frames = { [frame] = true }, blocked = blocked,
        }
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function()
                if lastDelivery and lastDelivery.time == now then lastDelivery = nil end
            end)
        end
        return blocked
    end
    lastDelivery = nil
    local blocked = ChatFilter:EvaluateMessage(event, msg, sender, channelBaseName, lineID)
    return blocked
end

-- The raw event may precede every ChatFrame. Only read the live decision
-- here. Previewing a new line cannot claim its ID or increment counters.
function ChatFilter:BlocksEvent(event, msg, sender, channel, id)
    if not ns.Enabled("ignore") then return false end
    if ns.IsSecret(msg) or ns.IsSecret(sender) or ns.IsSecret(channel) then return false end
    if ns.ValidLineID(id) then
        local hit = self._lineCache[id]
        if hit and hit.event == event and hit.sender == sender then return hit.blocked end
    elseif lastDelivery and lastDelivery.event == event and lastDelivery.time == GetTime()
        and lastDelivery.sender == sender and lastDelivery.msg == msg and lastDelivery.channel == channel then
        return lastDelivery.blocked
    end
    return self:EvaluateMessage(event, msg, sender, channel, nil, true)
end

function ChatFilter:BlocksWhisper(...)
    return self:BlocksEvent("CHAT_MSG_WHISPER", ...)
end

function ChatFilter:SimulateMessage(rawMsg, sender, channelBaseName)
    if ns.IsSecret(channelBaseName) then return false end
    local event = "CHAT_MSG_CHANNEL"
    if channelBaseName and string.lower(channelBaseName) == "yell" then
        event = "CHAT_MSG_YELL"
    elseif channelBaseName and string.lower(channelBaseName) == "say" then
        event = "CHAT_MSG_SAY"
    end
    -- Anonymous previews must not inherit old cached data for "Sim Recruiter".
    return self:EvaluateMessage(event, rawMsg, sender, channelBaseName or "Trade", nil, true)
end

function ChatFilter:Register()
    if self._registered then
        return
    end
    local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if not addFilter then
        return
    end
    for _, ev in ipairs(CHAT_EVENTS) do
        addFilter(ev, OnChatMessageFilter)
    end
    self._registered = true
end

ns:On("ADDON_READY", function()
    ChatFilter:Register()
end)

-- Exposed for unit tests
ChatFilter._OnChatMessageFilter = OnChatMessageFilter
