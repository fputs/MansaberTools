local ns = MansaberTools

local WhoQueue = {
    _ownerSpecs = {},   -- owner -> { eligible = fn(key), isMock = fn(key), getCandidate = fn(key) }
    manual = {},
    owners = {},        -- key -> interested modules, retained while pending
    queue = {},         -- array of normalized keys
    queuedSet = {},     -- key -> displayName
    mockProfiles = {},  -- key -> fake /who payload (used in Debug Mode)
    lastSentAt = -10,
    lastCooldown = 5.5,
    cooldown = 5.5,
    debugCooldown = 0.8,
    pendingKey = nil,
    pendingName = nil,
    pendingAt = 0,
    pendingSeq = 0,
    pendingTimeout = 4.0,
    lastStatus = "Idle",
}
ns.WhoQueue = WhoQueue

local function isDebug()
    return ns.LFGIsDebugMode and ns.LFGIsDebugMode() or false
end

local function debugLog(msg)
    if ns.LFGDebug then ns.LFGDebug(msg) end
end

function WhoQueue:RegisterOwner(owner, spec)
    self._ownerSpecs[owner] = spec
end

local function FormatResultLine(payload)
    local gText = payload.guild and (payload.guild ~= "" and ("<" .. payload.guild .. ">") or "<No Guild>") or "<Unknown>"
    return string.format("/who: %s (Lv %s) %s - %s",
        tostring(payload.fullName), tostring(payload.level or "?"), gText, tostring(payload.zone or "?"))
end

function WhoQueue:RegisterMockProfile(name, profile)
    local key = ns.NormalizeKey(name)
    if not key then
        return
    end
    self.mockProfiles[key] = profile
    debugLog("Registered mock /who profile for " .. tostring(name))
end

function WhoQueue:ClearMockProfiles()
    wipe(self.mockProfiles)
end

function WhoQueue:GetCount(owner)
    if not owner then return #self.queue end
    local count = 0
    for _, key in ipairs(self.queue) do
        if self.owners[key] and self.owners[key][owner] then count = count + 1 end
    end
    return count
end

function WhoQueue:GetCooldownRemaining()
    local elapsed = (GetTime and GetTime() or time()) - self.lastSentAt
    local rem = (self.lastCooldown or self.cooldown) - elapsed
    return rem > 0 and rem or 0
end

-- Pure read: timeouts are handled by a timer scheduled in StartPending
function WhoQueue:IsPending()
    return self.pendingKey ~= nil
end

function WhoQueue:CanRunNow()
    if not ns.Enabled("lfg") then return false end
    if self:IsPending() then
        return false
    end
    return self:GetCooldownRemaining() <= 0
end

-- Clears the pending lookup and notifies listeners.
-- payload: resolved /who data (found) or nil (not found / timeout)
-- reason: "found" | "not_found" | "timeout"
function WhoQueue:ResolvePending(payload, reason, isMock)
    local key = self.pendingKey
    local name = self.pendingName
    if not key then
        return
    end
    self.owners[key] = nil
    self.pendingCandidate = nil
    self.pendingOwner = nil
    self.pendingKey = nil
    self.pendingName = nil

    local prefix = isMock and "[MOCK] " or ""
    if payload then
        self.lastStatus = prefix .. "Updated " .. tostring(name)
        if isMock then
            debugLog(prefix .. FormatResultLine(payload))
        else
            ns.Print(FormatResultLine(payload))
        end
    else
        self.lastStatus = prefix .. ((reason == "timeout") and "Timed out: " or "Not found: ") .. tostring(name)
        ns:Emit("WHO_NOT_FOUND", key, name, reason or "not_found")
    end
    if payload and not isMock then ns:Emit("WHO_FINISHED", key) end
    ns:Emit("WHO_QUEUE_UPDATED")
end

local function dequeue(self, key)
    self.manual[key], self.queuedSet[key] = nil, nil
    for i, queued in ipairs(self.queue) do
        if queued == key then table.remove(self.queue, i); break end
    end
end

function WhoQueue:StartPending(key, name, cooldown, statusText, owner)
    owner = owner or "applicants"
    local spec = self._ownerSpecs[owner]
    self.pendingOwner = owner
    self.pendingCandidate = self.mockProfiles[key] and spec and spec.getCandidate and spec.getCandidate(key) or nil
    self.owners[key] = self.owners[key] or {}
    self.owners[key][owner] = true
    dequeue(self, key)
    self.pendingSeq = self.pendingSeq + 1
    self.pendingKey = key
    self.pendingName = name
    self.pendingAt = GetTime and GetTime() or time()
    self.lastSentAt = self.pendingAt
    self.lastCooldown = cooldown
    self.lastStatus = statusText

    local seq = self.pendingSeq
    if C_Timer and C_Timer.After then
        C_Timer.After(self.pendingTimeout, function()
            if self.pendingSeq == seq and self.pendingKey == key then
                self:ResolvePending(nil, "timeout")
            end
        end)
        C_Timer.After(cooldown, function()
            if self.lastSentAt + self.lastCooldown <= (GetTime and GetTime() or time()) then
                ns:Emit("WHO_QUEUE_UPDATED")
            end
        end)
    end
    ns:Emit("WHO_SENT", key, name)
    ns:Emit("WHO_QUEUE_UPDATED")
end

function WhoQueue:Eligible(key, owner)
    local spec = self._ownerSpecs[owner or "applicants"]
    return spec ~= nil and spec.eligible ~= nil and spec.eligible(key) == true
end

function WhoQueue:Enqueue(name, prioritize, owner, silent)
    owner = owner or "applicants"
    local displayName = ns.NormalizeName(name)
    local key = ns.NormalizeKey(displayName)
    if not key or self:BuildMacroText(displayName) == "" or not self:Eligible(key, owner) then return false end
    local owners = self.owners[key] or {}
    if owners[owner] and not prioritize then return false end
    owners[owner], self.owners[key] = true, owners
    if self.pendingKey ~= key then
        if prioritize then
            dequeue(self, key)
            self.manual[key] = true
            table.insert(self.queue, 1, key)
        elseif not self.queuedSet[key] then
            table.insert(self.queue, key)
        end
        self.queuedSet[key] = displayName
    end
    if not silent then ns:Emit("WHO_QUEUE_UPDATED") end
    return true
end

-- Applicant lifecycle events must never discard another view's work.
function WhoQueue:Cancel(key, owner, silent)
    owner = owner or "applicants"
    local owners = self.owners[key]
    if not owners or not owners[owner] then return end
    owners[owner] = nil
    if owner == "applicants" then self.manual[key] = nil end
    if not next(owners) then
        self.owners[key] = nil
        if key == self.pendingKey then
            self.pendingSeq = self.pendingSeq + 1
            self.pendingKey, self.pendingName, self.pendingCandidate, self.pendingOwner = nil, nil, nil, nil
            self.lastStatus = "Idle"
        else
            dequeue(self, key)
        end
    end
    if not silent then ns:Emit("WHO_QUEUE_UPDATED") end
end

function WhoQueue:Remove(name, owner)
    local key = ns.NormalizeKey(name)
    if self.queuedSet[key] then self:Cancel(key, owner) end
end

function WhoQueue:Clear(owner)
    for key in pairs(self.owners) do self:Cancel(key, owner, true) end
    if not owner or owner == "applicants" then wipe(self.mockProfiles) end
    if not self.pendingKey then self.lastStatus = "Idle" end
    ns:Emit("WHO_QUEUE_UPDATED")
end

-- Replace only unsent contact work. Keep any in-flight request attached.
function WhoQueue:Shortlist(records, owner)
    owner = owner or "contacts"
    local spec = self._ownerSpecs[owner]
    for i = #self.queue, 1, -1 do self:Cancel(self.queue[i], owner, true) end
    for _, r in ipairs(records or {}) do
        if not spec or not spec.ownsRecord or spec.ownsRecord(r) then
            self:Enqueue(r.name, false, owner, true)
        end
    end
    ns:Emit("WHO_QUEUE_UPDATED")
end

function WhoQueue:PeekNext(owner)
    for _, key in ipairs(self.queue) do
        if not owner or (self.owners[key] and self.owners[key][owner]) then return key, self.queuedSet[key] end
    end
end

function WhoQueue:IsMockName(name)
    local key = ns.NormalizeKey(name)
    if not key then return false end
    if self.mockProfiles[key] ~= nil then return true end
    for _, spec in pairs(self._ownerSpecs) do
        if spec.isMock and spec.isMock(key) then return true end
    end
    return false
end

function WhoQueue:BuildMacroText(name)
    local displayName = ns.NormalizeName(name)
    if not displayName or displayName == "" then
        return ""
    end
    -- Strip quotes/newlines for macro safety
    local safe = displayName:gsub('["\r\n]', "")
    if strtrim(safe) == "" then return "" end
    return '/who n-"' .. safe .. '"'
end

-- Called from SecureActionButton PostClick after Blizzard's secure macro executes /who
function WhoQueue:MarkSecureWhoSent(name, owner)
    local displayName = ns.NormalizeName(name)
    local key = ns.NormalizeKey(displayName)
    if not key or not displayName then
        return
    end
    if not self:CanRunNow(owner) or not self:Eligible(key, owner) or self:IsMockName(key) then return end
    self.lastQuerySent = 'n-"' .. displayName .. '"'
    debugLog("Secure macro /who sent for " .. displayName)
    self:StartPending(key, displayName, self.cooldown, "Querying " .. displayName .. "...", owner)
end

-- Runs a Debug-Mode mock /who locally (no server traffic, nothing written to the persistent cache)
function WhoQueue:RunMockForName(name)
    if not self:CanRunNow() then
        return false, "cooldown"
    end
    local displayName = ns.NormalizeName(name)
    local key = ns.NormalizeKey(displayName)
    local mock = key and isDebug() and self.mockProfiles[key] or nil
    if not mock then
        return false, "not_mock"
    end

    debugLog("Simulating /who response for " .. displayName)
    self:StartPending(key, displayName, self.debugCooldown, "Mock /who " .. displayName .. "...")
    local seq = self.pendingSeq

    local resolve = function()
        local spec = self._ownerSpecs[self.pendingOwner or "applicants"]
        local current = spec and spec.getCandidate and spec.getCandidate(key) or nil
        if self.pendingSeq ~= seq or self.pendingKey ~= key or self.pendingCandidate ~= current then
            return
        end
        if mock.offline then
            self:ResolvePending(nil, "not_found", true)
            return
        end
        local payload = {
            name = displayName,
            fullName = mock.fullName or displayName,
            guild = mock.guild or "",
            zone = mock.zone or "",
            level = mock.level,
            class = mock.class,
            classLocalized = mock.classLocalized or mock.class,
            race = mock.race,
            source = "mock_who",
        }
        ns:Emit("WHO_RESULT", key, payload)
        self:ResolvePending(payload, "found", true)
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(0.35, resolve)
    else
        resolve()
    end
    return true
end

local function SafeField(v)
    if ns.IsSecret(v) or v == nil then
        return nil
    end
    return v
end

-- Only Who evidence satisfies a queued manual refresh. Remove it before
-- OBSERVED so incomplete applicant data can still queue an automatic lookup.
local function ObserveWho(key, payload)
    if WhoQueue.manual[key] and not WhoQueue.mockProfiles[key] then WhoQueue:Remove(key) end
    WhoQueue:Remove(key, "contacts")
    ns.Cache:Upsert(payload.fullName, payload)
    ns:Emit("WHO_RESULT", key, payload)
end

local function HandleWhoListUpdate()
    if not (C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetWhoInfo) then
        return
    end

    local numResults = SafeField(C_FriendList.GetNumWhoResults())
    if type(numResults) ~= "number" then return end
    local pendingKey = WhoQueue.pendingKey
    if WhoQueue.mockProfiles[pendingKey] then pendingKey = nil end
    local pendingPayload = nil
    local rawSamples = isDebug() and {} or nil

    for i = 1, numResults do
        local info = C_FriendList.GetWhoInfo(i)
        if SafeField(info) and ns.NormalizeKey(info.fullName) then
            local displayName = ns.NormalizeName(info.fullName)
            local key = ns.NormalizeKey(displayName)

            local payload = {
                name = displayName,
                fullName = info.fullName,
                guild = SafeField(info.fullGuildName),
                zone = SafeField(info.area),
                level = SafeField(info.level),
                classLocalized = SafeField(info.classStr),
                class = SafeField(info.filename),
                race = SafeField(info.raceStr),
                source = "who",
            }

            if rawSamples and #rawSamples < 5 then
                table.insert(rawSamples, payload)
            end

            if pendingKey and key == pendingKey then
                pendingPayload = payload
            end

            ObserveWho(key, payload)
        end
    end

    if rawSamples and ns.db then
        ns.session.lastWhoDiag = {
            capturedAt = date("%Y-%m-%d %H:%M:%S"),
            lastQuerySent = WhoQueue.lastQuerySent,
            pendingName = WhoQueue.pendingName,
            numResults = numResults,
            samples = rawSamples,
        }
    end

    if pendingKey and WhoQueue.pendingKey == pendingKey then
        if pendingPayload then
            WhoQueue:ResolvePending(pendingPayload, "found")
        elseif numResults == 0 then
            WhoQueue:ResolvePending(nil, "not_found")
        end
    end
end

-- Parse single-line chat /who output if Blizzard routes <=3 results to CHAT_MSG_SYSTEM:
-- NOTE: matches English client text only.
local function TryParseSystemWho(msg)
    if ns.IsSecret(msg) or not msg or msg == "" then
        return nil
    end
    local clean = ns.StripFormatting(msg)
    local name, levelStr, rest = clean:match("^%[(.-)%]:%s*Level%s+(%d+)%s+(.+)$")
    if not ns.NormalizeName(name) or not levelStr or not rest then
        return nil
    end

    local guild = ""
    local zone
    local gName, afterGuild = rest:match("^.-%s*<(.-)>%s*%-%s*(.+)$")
    if gName and afterGuild then
        guild = gName
        zone = afterGuild
    else
        zone = rest:match("^.-%s*%-%s*(.+)$")
    end

    if not zone then
        return nil
    end

    return {
        name = ns.NormalizeName(name),
        fullName = name,
        level = tonumber(levelStr),
        guild = guild,
        zone = strtrim(zone),
        source = "who_chat",
    }
end

local function HandleSystemMessage(msg)
    local parsed = TryParseSystemWho(msg)
    if parsed then
        local key = ns.NormalizeKey(parsed.fullName)
        ObserveWho(key, parsed)
        if not WhoQueue.mockProfiles[key] and WhoQueue.pendingKey and key == WhoQueue.pendingKey then
            WhoQueue:ResolvePending(parsed, "found")
        end
    elseif WhoQueue.pendingKey and not WhoQueue.mockProfiles[WhoQueue.pendingKey] and msg:find("^0 players? total") then
        WhoQueue:ResolvePending(nil, "not_found")
    end

    if isDebug() and ns.db and (parsed or msg:find("players? total")) then
        debugLog("CHAT_MSG_SYSTEM: " .. tostring(msg))
        ns.session.lastWhoSystemMsg = {
            capturedAt = date("%Y-%m-%d %H:%M:%S"),
            lastQuerySent = WhoQueue.lastQuerySent,
            text = msg,
        }
    end
end

local frame = CreateFrame("Frame")
if not (C_Timer and C_Timer.After) then
    frame:SetScript("OnUpdate", function()
        if not WhoQueue.pendingKey then return end
        local now = GetTime and GetTime() or time()
        if now - WhoQueue.pendingAt >= WhoQueue.pendingTimeout then
            WhoQueue:ResolvePending(nil, "timeout")
        end
    end)
end
frame:RegisterEvent("WHO_LIST_UPDATE")
frame:RegisterEvent("CHAT_MSG_SYSTEM")
frame:SetScript("OnEvent", function(_, event, arg1)
    if ns.conflict or not ns.db then return end
    if event == "WHO_LIST_UPDATE" then
        debugLog("WHO_LIST_UPDATE fired")
        HandleWhoListUpdate()
    elseif event == "CHAT_MSG_SYSTEM" then
        if not ns.IsSecret(arg1) and arg1 then
            HandleSystemMessage(arg1)
        end
    end
end)

-- === Secure /who Button Helpers (LFG-only) ===

local function CreateSecureSmallButton(parent, width, height, label, globalName)
    local btn = CreateFrame("Button", globalName, parent, "UIPanelButtonTemplate,SecureActionButtonTemplate,SecureHandlerStateTemplate")
    btn:SetSize(width, height)
    btn:SetText(label)
    btn:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    if RegisterStateDriver then
        btn:SetAttribute("_onstate-combat", [[
            if newstate == "locked" then self:SetAttribute("type", nil) end
        ]])
        RegisterStateDriver(btn, "combat", "[combat] locked; open")
    end
    local fs = btn:GetFontString()
    if fs then
        fs:SetFontObject("GameFontNormalSmall")
    end
    return btn
end

local function IsActiveClickEdge(down)
    local useKeyDown = (GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")) and true or false
    return (down == true) == useKeyDown
end

local function InCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function validTarget(btn)
    if InCombat() or ns.IsTyping() or not btn._targetName or not WhoQueue:CanRunNow() then return false end
    local key = ns.NormalizeKey(btn._targetName)
    return WhoQueue:Eligible(key, btn._owner) and btn._view:ValidWhoTarget(btn, key)
end

local function beforeWho(btn, _, down)
    local valid = validTarget(btn)
    if down then
        btn._pressed = valid and not IsActiveClickEdge(down) or nil
    else
        valid = valid and btn._pressed
        btn._pressed = nil
    end
    btn._cancelClick = not valid and IsActiveClickEdge(down)
    if btn._cancelClick and not InCombat() and btn._macroArmed then
        btn:SetAttribute("type", nil)
    end
end

local function afterWho(btn, _, down)
    if btn._cancelClick then
        btn._cancelClick = nil
        if not InCombat() then btn._view:UpdateWhoButtons() end
        return
    end
    if not IsActiveClickEdge(down) or not validTarget(btn) then return end
    if btn._isMock then
        WhoQueue:RunMockForName(btn._targetName)
    elseif btn._macroArmed then
        WhoQueue:MarkSecureWhoSent(btn._targetName, btn._owner)
    end
end

function WhoQueue:ArmSecureWho(btn, name, owner)
    if owner then btn._owner = owner end
    local key = ns.NormalizeKey(name)
    if not key or not self:Eligible(key, btn._owner) then name, key = nil, nil end
    local identity = btn._view:WhoIdentity(key, btn._owner)
    local mock = name and self:IsMockName(name) or false
    if btn._initialized and btn._identity == identity and btn._targetName == name and btn._isMock == mock
        and (not btn._macroArmed or btn:GetAttribute("type") == "macro") then return end
    btn._pressed = nil
    btn._identity, btn._initialized = identity, true
    btn._targetName = name
    if not name then
        btn:SetAttribute("type", nil)
        btn:SetAttribute("macrotext", nil)
        btn._isMock = false
        btn._macroArmed = false
        btn:Disable()
        return
    end
    if mock then
        btn:SetAttribute("type", nil)
        btn:SetAttribute("macrotext", nil)
        btn._isMock = true
        btn._macroArmed = false
    else
        btn:SetAttribute("type", "macro")
        local prefix = RegisterStateDriver and "" or "/stopmacro [combat]\n"
        btn:SetAttribute("macrotext", prefix .. self:BuildMacroText(name))
        btn._isMock = false
        btn._macroArmed = true
    end
    btn:Enable()
end

function WhoQueue:CreateWhoButton(view, owner, ...)
    local btn = CreateSecureSmallButton(...)
    btn._view, btn._owner = view, owner
    btn:SetScript("PreClick", beforeWho)
    btn:SetScript("PostClick", afterWho)
    return btn
end

-- Exposed for unit tests
WhoQueue._TryParseSystemWho = TryParseSystemWho
WhoQueue._HandleWhoListUpdate = HandleWhoListUpdate
