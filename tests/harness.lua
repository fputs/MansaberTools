-- Minimal WoW: Forever (Interface 16001) API stub + addon loader for offline tests.
-- Usage: local H = dofile("tests/harness.lua"); local ns = H.load()

local H = {}

local unpack = unpack or table.unpack

-- Controllable clocks & timers
H.now = 1700000000
H.clock = 100.0
H.timers = {}
H.tickers = {}

function H.advance(seconds, tick)
    H.now = H.now + seconds
    H.clock = H.clock + seconds
    local due = {}
    local remaining = {}
    for _, t in ipairs(H.timers) do
        if t.at <= H.clock then
            table.insert(due, t)
        else
            table.insert(remaining, t)
        end
    end
    H.timers = remaining
    for _, tk in ipairs(H.tickers) do
        if tick and tk.at <= H.clock then
            tk.at = H.clock + tk.interval
            tk.fn()
        end
    end
    for _, t in ipairs(due) do
        t.fn()
    end
end

-- Secret value wrapper (simulates Midnight / Forever 16001 issecretvalue)
local SecretMT = { __ilp_secret = true }
function H.secret(val)
    return setmetatable({ _v = val }, SecretMT)
end

-- Frames & events
H.frames = {}
local FrameMT = {}
FrameMT.__index = FrameMT
function FrameMT:RegisterEvent(ev) self.events[ev] = true end
function FrameMT:RegisterUnitEvent(ev, unit)
    self.events[ev] = true
    self._unitEvents = self._unitEvents or {}
    self._unitEvents[ev] = unit
end
function FrameMT:UnregisterEvent(ev)
    self.events[ev] = nil
    if self._unitEvents then self._unitEvents[ev] = nil end
end
function FrameMT:SetScript(name, fn) self.scripts[name] = fn end
function FrameMT:GetScript(name) return self.scripts[name] end

function H.fire(event, ...)
    local unitArg = select(1, ...)
    for _, f in ipairs(H.frames) do
        local unitFilter = f._unitEvents and f._unitEvents[event]
        if f.events[event] and (not unitFilter or unitArg == nil or unitArg == unitFilter) and f:GetScript("OnEvent") then
            f:GetScript("OnEvent")(f, event, ...)
        end
    end
end

-- Chat filter registry & multi-frame dispatch helper
H.chatFilters = {}

function H.sendChat(event, msg, sender, channelBaseName, lineID, numFrames)
    local list = H.chatFilters[event] or {}
    local frames = numFrames or 1
    local lastBlocked = false
    for fIdx = 1, frames do
        local blocked = false
        H.chatFrames[fIdx] = H.chatFrames[fIdx] or { id = fIdx }
        for _, fn in ipairs(list) do
            -- Signature: (chatFrame, event, msg, sender, lang, chanStr, target, flags, zoneChID, chIdx, chBaseName, langID, lineID)
            local res = fn(H.chatFrames[fIdx], event, msg, sender, "", "", "", "", 0, 2, channelBaseName or "", 0, lineID or 0)
            if res == true then
                blocked = true
                break
            end
        end
        lastBlocked = blocked
    end
    return lastBlocked
end

-- World / social / safeguard state
H.units = {}
H.myName = { first = "Test", last = "Player" }
H.myGuild = nil
H.groupSize = 0
H.inRaid = false
H.friends = {}
H.nativeIgnores = {}
H.whoResults = {}
H.printed = {}
H.errors = {}
H.declinedGuilds = 0
H.declinedGroups = 0
H.canceledDuels = 0
H.hiddenPopups = {}
H.tooltipCallbacks = {}
H.menuModifiers = {}

local function installGlobals()
    local Stub
    local mt = {}
    mt.__index = function(_, k)
        if k == "GetEffectiveScale" then return function() return 1 end end
        if k == "GetTop" then return function(self) return self._top or 600 end end
        if k == "GetBottom" then return function(self) return (self._top or 600) - (self._height or 314) end end
        if k == "GetWidth" then return function(self) return self._width or 140 end end
        if k == "GetCenter" then return function(self) return self._cx or 1000, self._cy or 700 end end
        if k == "GetFrameLevel" then return function(self) return self._level or 1 end end
        if k == "SetFrameLevel" then return function(self, lvl) self._level = lvl end end
        if k == "SetWidth" then return function(self, w) self._width = w end end
        if k == "SetHeight" then return function(self, h) self._height = h end end
        if k == "SetSize" then return function(self, w, h) self._width, self._height = w, h end end
        if k == "SetAttribute" then return function(self, a, v)
            assert(not H.combat)
            self.attrs[a] = v
            self.writes = self.writes + 1
            local fn = self:GetScript("OnAttributeChanged")
            if fn then fn(self, a, v) end
        end end
        if k == "GetAttribute" then return function(self, a) return self.attrs[a] end end
        if k == "RegisterEvent" then return FrameMT.RegisterEvent end
        if k == "RegisterUnitEvent" then return FrameMT.RegisterUnitEvent end
        if k == "UnregisterEvent" then return FrameMT.UnregisterEvent end
        if k:sub(1, 1) == "_" then return nil end
        if k == "activeAlternatePowerBar" then return nil end
        if k == "GetParent" then return function(self) return self._parent end end
        if k == "SetParent" then return function(self, p) self._parent = p end end
        if k == "SetAlpha" then return function(self, a) self._alpha = a end end
        if k == "GetAlpha" then return function(self) return self._alpha ~= nil and self._alpha or 1 end end
        if k == "SetScale" then return function(self, s) self._scale = s end end
        if k == "GetScale" then return function(self) return self._scale or 1 end end
        if k == "SetMinMaxValues" then return function(self, lo, hi) self._minVal, self._maxVal = lo, hi end end
        if k == "SetValue" then return function(self, v) self._value = v end end
        if k == "GetValue" then return function(self) return self._value or 0 end end
        if k == "SetStatusBarColor" then return function(self, r, g, b, a) self._barColor = { r, g, b, a } end end
        if k == "SetStatusBarTexture" then return function(self, tex)
            self._statusBarTextureName = tex
            self._statusBarTexture = self._statusBarTexture or Stub()
            self._statusBarTexture._texture = tex
        end end
        if k == "GetStatusBarTexture" then return function(self)
            self._statusBarTexture = self._statusBarTexture or Stub()
            return self._statusBarTexture
        end end
        if k == "CreateMaskTexture" then return function(self)
            local m = Stub()
            self._masks = self._masks or {}
            self._masks[#self._masks + 1] = m
            return m
        end end
        if k == "AddMaskTexture" then return function(self, m)
            self._appliedMasks = self._appliedMasks or {}
            self._appliedMasks[#self._appliedMasks + 1] = m
        end end
        if k == "SetAtlas" then return function(self, atlas, useSize)
            self._atlas = atlas
            self._useAtlasSize = useSize
        end end
        if k == "GetAtlas" then return function(self) return self._atlas end end
        if k == "SetMouseMotionEnabled" then return function(self, v) self._mouseMotion = v == true end end
        if k == "SetMouseClickEnabled" then return function(self, v) self._mouseClick = v == true end end
        if k == "SetBackdropBorderColor" then return function(self, r, g, b, a) self._borderColor = { r, g, b, a } end end
        if k == "SetColorTexture" then return function(self, r, g, b, a) self._colorTex = { r, g, b, a } end end
        if k == "SetTexture" then return function(self, tex) self._texture = tex end end
        if k == "SetTexCoord" then return function(self, ...) self._texCoords = { ... } end end
        if k == "RegisterForClicks" then return function(self, ...) self._clicks = { ... } end end
        if k == "SetDrawSwipe" then return function(self, v) self._drawSwipe = v == true end end
        if k == "SetDrawEdge" then return function(self, v) self._drawEdge = v == true end end
        if k == "SetReverse" then return function(self, v) self._reverse = v == true end end
        if k == "SetHideCountdownNumbers" then return function(self, v) self._hideCountdown = v == true end end
        if k == "SetCooldown" then return function(self, start, dur) self._cdStart, self._cdDur, self._cdObj = start, dur, nil end end
        if k == "SetCooldownFromDurationObject" then return function(self, obj) self._cdObj = obj end end
        if k == "Clear" then return function(self) self._cdStart, self._cdDur, self._cdObj = nil, nil, nil end end
        if k == "SetClipsChildren" then return function(self, v) self._clipsChildren = v == true end end
        if k == "SetAlphaFromBoolean" then return function(self, cond, tAlpha, fAlpha)
            local val = cond
            if type(cond) == "table" and getmetatable(cond) == SecretMT then val = cond._v end
            self._alpha = val and tAlpha or fAlpha
            self._alphaFromBool = true
        end end
        if k == "ClearAllPoints" then return function(self) self._points = {} end end
        if k == "SetPoint" then return function(self, point, relTo, relPoint, x, y)
            if type(relTo) == "number" then
                x, y, relTo, relPoint = relTo, relPoint, nil, point
            end
            self._points = self._points or {}
            self._points[#self._points + 1] = {
                point = point, relTo = relTo, relPoint = relPoint or point, x = x or 0, y = y or 0,
            }
        end end
        if k == "GetName" then return function(self) return self._name end end
        if k == "SetID" then return function(self, id) self._id = id end end
        if k == "GetID" then return function(self) return self._id or 0 end end
        if k == "SetFrameStrata" then return function(self, strata) self._strata = strata end end
        if k == "GetFrameStrata" then return function(self) return self._strata end end
        if k == "IsForbidden" then return function() return false end end
        if k == "SetPropagateKeyboardInput" then return function(self, on)
            assert(not H.combat)
            self._propagate = on
        end end
        if k == "EnableGamePadButton" then return function(self, on)
            assert(not H.combat)
            self._gamepad = on
        end end
        if k == "GetHeight" then return function(self) return self._height or 314 end end
        if k == "SetFocus" then return function(self) H.focus = self end end
        if k == "ClearFocus" then return function(self) if H.focus == self then H.focus = nil end end end
        if k == "HasFocus" then return function(self) return H.focus == self end end
        if k == "SetOwner" then return function(self, owner, anchor) self._owner, self._ownerAnchor = owner, anchor end end
        if k == "GetOwner" then return function(self) return self._owner end end
        if k == "IsOwned" then return function(self, owner) return self._owner == owner end end
        if k == "GetPoint" then return function(self, idx)
            local p = self._points and self._points[idx or 1]
            if p then return p.point, p.relTo, p.relPoint, p.x, p.y end
            return "CENTER", nil, "CENTER", 0, 0
        end end
        if k == "SetShown" then return function(self, v) self._shown = not not v end end
        if k == "SetEnabled" then return function(self, v) self._disabled = not v end end
        if k == "Enable" then return function(self) self._disabled = false end end
        if k == "Disable" then return function(self) self._disabled = true end end
        if k == "IsEnabled" then return function(self) return not self._disabled end end
        if k == "IsShown" then return function(self) return rawget(self, "_shown") end end
        if k == "Show" or k == "Hide" then return function(self)
            local shown = k == "Show"
            if self._shown == shown then return end
            self._shown = shown
            local handler = self:GetScript("On" .. k)
            if handler then handler(self) end
        end end
        if k == "GetText" then return function(self) return rawget(self, "_text") or "" end end
        if k == "SetText" then return function(self, v) rawset(self, "_text", tostring(v or "")) end end
        if k == "SetFormattedText" then return function(self, fmt, ...)
            local args = { ... }
            for i = 1, select("#", ...) do
                local v = args[i]
                if type(v) == "table" and getmetatable(v) == SecretMT then
                    args[i] = v._v
                end
            end
            rawset(self, "_text", string.format(fmt, unpack(args, 1, select("#", ...))))
        end end
        if k == "GetChecked" then return function(self) return rawget(self, "_checked") == true end end
        if k == "SetChecked" then return function(self, v) rawset(self, "_checked", v and true or false) end end
        if k == "GetVerticalScroll" then return function(self) return rawget(self, "_offset") or 0 end end
        if k == "SetVerticalScroll" then
            return function(self, offset)
                rawset(self, "_offset", offset)
                local onScroll = self:GetScript("OnVerticalScroll")
                if onScroll then onScroll(self, offset) end
            end
        end
        if k == "SetScript" or k == "HookScript" then
            return function(self, ev, fn)
                local sc = rawget(self, "_scripts") or {}
                rawset(self, "_scripts", sc)
                local old = sc[ev]
                if k == "HookScript" and old then
                    sc[ev] = function(...) old(...); fn(...) end
                else
                    sc[ev] = fn
                end
            end
        end
        if k == "GetScript" then
            return function(self, ev)
                local sc = rawget(self, "_scripts")
                return sc and sc[ev]
            end
        end
        return function() return Stub() end
    end
    Stub = function() return setmetatable({ events = {}, attrs = {}, writes = 0 }, mt) end

    _G.CreateFrame = function(frameType, name, parent, template)
        local f = Stub()
        f._frameType = frameType
        f._template = template
        f._parent = parent
        f._name = name
        if frameType == "Cooldown" then
            local cdText = Stub()
            cdText.GetObjectType = function() return "FontString" end
            cdText.GetFont = function(self) return self._fontPath or "Fonts\\FRIZQT__.TTF", self._fontSize or 18, self._fontFlags or "" end
            cdText.SetFont = function(self, path, size, flags) self._fontPath, self._fontSize, self._fontFlags = path, size, flags end
            f._cdText = cdText
            f.GetRegions = function(self) return self._cdText end
        end
        table.insert(H.frames, f)
        if name then _G[name] = f end
        return f
    end
    _G.UIParent = Stub()
    _G.Minimap = Stub()
    _G.Minimap._width, _G.Minimap._cx, _G.Minimap._cy = 140, 1000, 700
    _G.GameTooltip = Stub()
    _G.UISpecialFrames = {}

    _G.RegisterStateDriver = function(btn) btn.driver = true end
    _G.InCombatLockdown = function() return H.combat end
    _G.GetCVar = function(name) return H.cvars[name] or "" end
    _G.C_CVar = {
        GetCVar = function(name) return H.cvars[name] end,
    }
    _G.GetCVarBool = function() return H.keyDown end
    _G.GetBindingKey = function(action)
        local v = H.keys[action]
        if type(v) == "table" then return unpack(v) end
        return v
    end
    _G.GetBindingAction = function(key, active)
        return active and H.routes[key] or H.bindings[key] or ""
    end
    _G.ClearOverrideBindings = function(owner)
        assert(not H.combat)
        for key, frame in pairs(H.routeOwners) do
            if frame == owner then H.routes[key], H.routeOwners[key], H.routePriority[key] = nil, nil, nil end
        end
    end
    _G.SetOverrideBinding = function(owner, priority, key, command)
        assert(not H.combat)
        local replacingForever = H.routes[key] and H.routes[key]:match("^CLICK InputFunctionBindingButton_") ~= nil
        assert(command == "INTERACTTARGET")
        assert(H.bindings[key] == "MANSABERTOOLS_FISHING")
        assert(not priority or replacingForever)
        assert(not H.routes[key] or replacingForever)
        H.routes[key], H.routeOwners[key] = command, owner
        H.routePriority[key] = priority == true
    end
    _G.SetOverrideBindingClick = function(owner, priority, key, name, action)
        assert(not H.combat)
        local replacingForever = H.routes[key] and H.routes[key]:match("^CLICK InputFunctionBindingButton_") ~= nil
        if name:match("^MansaberToolsBagItem_%d+$") or name == "MansaberToolsWhoNextButton" or name == "MansaberToolsWhoSelectedButton" then
            assert(action == "LeftButton" or action == "RightButton")
            assert(not priority or replacingForever)
        elseif name == "MansaberToolsFishButton" then
            assert(action == "LeftButton")
            assert(H.bindings[key] == "MANSABERTOOLS_FISHING")
            assert(not priority or replacingForever)
        elseif name:match("^BankFrameItem%d+$") or name:match("^ReagentBankFrameItem%d+$")
            or name:match("^ContainerFrame%d+Item%d+$") or name:match("^GuildBankColumn%d+Button%d+$") then
            assert(action == "RightButton")
            assert(not priority or replacingForever)
        elseif action == "LeftButton" then
            assert(not priority)
            local target = assert(name:match("^MansaberToolsContact(Who%a+)$"))
            assert(H.bindings[key] == "CLICK MansaberTools" .. target .. "Button:LeftButton")
        else
            assert(not priority)
            assert(H.bindings[key] == "MANSABERTOOLS_" .. action)
        end
        assert(not H.routes[key] or replacingForever)
        H.routes[key], H.routeOwners[key] = "CLICK " .. name .. ":" .. action, owner
        H.routePriority[key] = priority == true
    end
    _G.SecureHandlerWrapScript = function(btn, script, header, pre, post)
        assert(not H.combat and script == "OnClick" and header == btn)
        assert(btn._template == "SecureActionButtonTemplate")
        -- Exercise the actual snippets with only the restricted operations they use.
        local function compile(args, body)
            local chunk = assert(loadstring("return function(" .. args .. ") " .. body .. " end"))
            setfenv(chunk, {
                tonumber = tonumber, string = string, UnitExists = function(unit) return UnitExists(unit) end,
                PlayerInGroup = function() if H.inRaid then return "raid" end end,
            })
            return chunk()
        end
        btn._before = compile("self,button,down", pre)
        btn._after = compile("self,message,button,down", post)
    end
    _G.GetCurrentKeyBoardFocus = function() return H.focus end
    _G.IsModifierKeyDown = function() return H.modified end
    _G.GetCursorPosition = function() return H.cursorX, H.cursorY end
    _G.GetBuildInfo = function() return "test", 1, "", 16001 end
    _G.GetRealZoneText = function() return H.zone end
    _G.GetSubZoneText = function() return H.subZone end
    _G.UnitRace = function(u) local d = H.units[u]; return d and d.race end
    _G.UnitGroupRolesAssigned = function(u) local d = H.units[u]; return (d and d.role) or "NONE" end
    _G.GetPlayerInfoByGUID = function() end
    _G.C_LFGList = {
        HasActiveEntryInfo = function() return H.lfg ~= nil end,
        GetActiveEntryInfo = function() return H.lfg end,
        GetActivityInfoTable = function(id) return H.activities[id] end,
    }
    _G.issecretvalue = function(v)
        return type(v) == "table" and getmetatable(v) == SecretMT
    end
    _G.time = function() return H.now end
    _G.GetTime = function() return H.clock end
    _G.date = function(fmt) return os.date(fmt or "%c", H.now) end
    _G.strtrim = function(s) return (tostring(s or ""):match("^%s*(.-)%s*$")) end
    _G.strsplit = function(sep, str, limit)
        local out = {}
        local start = 1
        while true do
            if limit and #out == limit - 1 then
                table.insert(out, str:sub(start))
                break
            end
            local s, e = str:find(sep, start, true)
            if not s then
                table.insert(out, str:sub(start))
                break
            end
            table.insert(out, str:sub(start, s - 1))
            start = e + 1
        end
        return unpack(out)
    end
    _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    _G.geterrorhandler = function() return function(err) table.insert(H.errors, err) end end
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(H.printed, msg) end }
    _G.SlashCmdList = {}
    _G.UNKNOWNOBJECT = "Unknown"
    _G.C_AddOns = {
        GetAddOnMetadata = function() return "1.6.0-test" end,
        GetNumAddOns = function() return #H.installedAddons end,
        GetAddOnInfo = function(i) return H.installedAddons[i] end,
        IsAddOnLoaded = function(name) return H.loadedAddons[name] == true end,
    }
    _G.C_Timer = {
        After = function(delay, fn)
            table.insert(H.timers, { at = H.clock + delay, fn = fn })
        end,
        NewTicker = function(interval, fn)
            local tk = { at = H.clock + interval, interval = interval, fn = fn }
            table.insert(H.tickers, tk)
            return tk
        end,
    }

    -- Units
    _G.UnitExists = function(u)
        if u == "player" then return true end
        return H.units[u] ~= nil
    end
    _G.UnitIsPlayer = function(u)
        if u == "player" then return true end
        return H.units[u] ~= nil and H.units[u].isPlayer ~= false
    end
    _G.UnitName = function(u)
        if u == "player" then return H.myName.first, H.myName.last end
        local d = H.units[u]
        if d then return d.first, d.last end
    end
    _G.UnitIsConnected = function(u) if H.units[u] then return H.units[u].connected end end
    _G.UnitGUID = function(u) local d = H.units[u]; return d and d.guid end
    _G.UnitClass = function(u) local d = H.units[u]; if d then return d.class, d.class end end
    _G.UnitLevel = function(u) local d = H.units[u]; return d and d.level or 0 end
    _G.GetGuildInfo = function(u)
        if u == "player" then return H.myGuild end
        local d = H.units[u]
        return d and d.guild
    end
    _G.IsInGuild = function() return H.myGuild ~= nil end
    _G.GetNumGuildMembers = function() return 0 end
    _G.GetGuildRosterInfo = function() end
    _G.GetNumGroupMembers = function() return H.groupSize end
    _G.IsInRaid = function() return H.inRaid end
    _G.IsInGroup = function() return H.inRaid or (H.groupSize or 0) > 0 end
    _G.UnitIsGroupLeader = function() return H.leader end
    _G.UnitIsGroupAssistant = function() return H.assistant end
    _G.UnitIsDeadOrGhost = function(u)
        if u == "player" then return H.dead == true end
        local d = H.units[u]
        return d ~= nil and (d.dead == true or d.ghost == true)
    end
    _G.UnitIsDead = function(u)
        if u == "player" then return H.dead == true end
        local d = H.units[u]
        return d ~= nil and d.dead == true
    end
    _G.UnitIsGhost = function(u)
        local d = H.units[u]
        return d ~= nil and d.ghost == true
    end
    _G.UnitIsAFK = function(u)
        local d = H.units[u]
        return d ~= nil and d.afk == true
    end
    _G.UnitIsUnit = function(a, b)
        if b == "target" then return H.targetUnit == a end
        if a == "target" then return H.targetUnit == b end
        return a == b
    end
    _G.UnitHealth = function(u)
        local d = H.units[u]
        if d and d.hp ~= nil then return d.hp end
        return 100
    end
    _G.UnitHealthMax = function(u)
        local d = H.units[u]
        if d and d.maxHP ~= nil then return d.maxHP end
        return 100
    end
    _G.UnitPower = function(u, pType)
        local d = H.units[u]
        if d then
            if pType ~= nil and d.powers and d.powers[pType] ~= nil then return d.powers[pType] end
            if d.power ~= nil then return d.power end
        end
        return 100
    end
    _G.UnitPowerMax = function(u, pType)
        local d = H.units[u]
        if d then
            if pType ~= nil and d.maxPowers and d.maxPowers[pType] ~= nil then return d.maxPowers[pType] end
            if d.maxPower ~= nil then return d.maxPower end
        end
        return 100
    end
    _G.UnitPowerPercent = function(u, pType)
        local cur = _G.UnitPower(u, pType)
        local max = _G.UnitPowerMax(u, pType)
        local isSecret = (type(cur) == "table" and getmetatable(cur) == SecretMT)
            or (type(max) == "table" and getmetatable(max) == SecretMT)
        local cVal = (type(cur) == "table" and getmetatable(cur) == SecretMT) and cur._v or cur
        local mVal = (type(max) == "table" and getmetatable(max) == SecretMT) and max._v or max
        local pct = (type(mVal) == "number" and mVal > 0) and (cVal / mVal * 100) or 0
        return isSecret and H.secret(pct) or pct
    end
    _G.CurveConstants = { ScaleTo100 = 1 }
    _G.TextureKitConstants = { UseAtlasSize = true }
    _G.UnitPowerType = function(u)
        local d = H.units[u]
        return (d and d.powerType) or 0
    end
    _G.UnitInRange = function(u)
        local d = H.units[u]
        if d and d.inRange ~= nil then return d.inRange, true end
        return true, true
    end
    _G.UnitThreatSituation = function(u)
        local d = H.units[u]
        return d and d.threat or 0
    end
    _G.GetRaidTargetIndex = function(u)
        local d = H.units[u]
        return d and d.raidMark or nil
    end
    local function unwrapSecret(v)
        if type(v) == "table" and getmetatable(v) == SecretMT then
            return v._v, true
        end
        return v, false
    end

    _G.UnitGetIncomingHeals = function(u, healer)
        local d = H.units[u]
        if not d then return 0 end
        if healer == "player" then
            if d.myIncHeal ~= nil then return d.myIncHeal end
            return d.incHeal or 0
        end
        if d.myIncHeal ~= nil or d.otherIncHeal ~= nil then
            local mVal, mSec = unwrapSecret(d.myIncHeal or 0)
            local oVal, oSec = unwrapSecret(d.otherIncHeal or 0)
            local total = (type(mVal) == "number" and mVal or 0) + (type(oVal) == "number" and oVal or 0)
            return (mSec or oSec) and H.secret(total) or total
        end
        return d.incHeal or 0
    end
    _G.CreateUnitHealPredictionCalculator = function()
        local calc = {
            _overflow = 1.0,
            _clampMode = 0,
            _maxHP = 100,
            _curHP = 100,
            _allHeal = 0,
            _playerHeal = 0,
            _otherHeal = 0,
            _clamped = false,
        }
        function calc:ResetPredictedValues()
            self._allHeal, self._playerHeal, self._otherHeal, self._clamped = 0, 0, 0, false
        end
        function calc:SetIncomingHealOverflowPercent(pct)
            self._overflow = pct
        end
        function calc:SetIncomingHealClampMode(mode)
            self._clampMode = mode
        end
        function calc:GetMaximumHealth()
            return self._maxHP
        end
        function calc:GetCurrentHealth()
            return self._curHP
        end
        function calc:GetIncomingHeals()
            return self._allHeal, self._playerHeal, self._otherHeal, self._clamped
        end
        return calc
    end
    _G.UnitGetDetailedHealPrediction = function(u, healer, calc)
        if not calc then return end
        local d = H.units[u]
        local rawHP = (d and d.hp ~= nil) and d.hp or 100
        local rawMax = (d and d.maxHP ~= nil) and d.maxHP or 100
        local rawMy = 0
        if d then
            if healer == "player" then
                rawMy = (d.myIncHeal ~= nil) and d.myIncHeal or (d.incHeal or 0)
            else
                rawMy = d.incHeal or 0
            end
        end
        local rawOther = (d and d.otherIncHeal ~= nil) and d.otherIncHeal or 0

        local hpVal, hpSec = unwrapSecret(rawHP)
        local maxVal, maxSec = unwrapSecret(rawMax)
        local myVal, mySec = unwrapSecret(rawMy)
        local othVal, othSec = unwrapSecret(rawOther)
        local isSec = hpSec or maxSec or mySec or othSec

        local cap = math.max(0, (maxVal * (calc._overflow or 1.0)) - hpVal)
        local totalRaw = myVal + othVal
        local clamped = totalRaw > cap and totalRaw > 0
        local effAll = math.min(cap, totalRaw)
        local effMy = math.min(cap, myVal)
        local effOth = math.min(math.max(0, cap - effMy), othVal)

        calc._maxHP = rawMax
        calc._curHP = rawHP
        calc._allHeal = isSec and H.secret(effAll) or effAll
        calc._playerHeal = isSec and H.secret(effMy) or effMy
        calc._otherHeal = isSec and H.secret(effOth) or effOth
        calc._clamped = isSec and H.secret(clamped) or clamped
    end
    _G.UnitGetTotalAbsorbs = function(u)
        local d = H.units[u]
        return d and d.absorb or 0
    end
    _G.GetSpecialization = function()
        return H.specIndex
    end
    _G.GetSpecializationInfo = function(idx)
        if idx and idx == H.specIndex then
            return H.specID, H.specName
        end
    end
    _G.C_UnitAuras = {
        GetUnitAuras = function(unit, filter, maxCount)
            local list = H.unitAuras and H.unitAuras[unit]
            if not list then return {} end
            local out = {}
            for _, a in ipairs(list) do
                if not filter or (a.filters and a.filters[filter]) then
                    out[#out + 1] = a
                    if maxCount and #out >= maxCount then break end
                end
            end
            return out
        end,
        GetAuraDataByIndex = function(unit, idx, filter)
            local matched = _G.C_UnitAuras.GetUnitAuras(unit, filter, 40)
            return matched[idx]
        end,
        GetAuraDuration = function(unit, auraInstanceID)
            local byUnit = H.auraDurations and H.auraDurations[unit]
            return byUnit and byUnit[auraInstanceID] or nil
        end,
        GetAuraApplicationDisplayCount = function(unit, auraInstanceID, minDisplay)
            local list = H.unitAuras and H.unitAuras[unit]
            if not list then return "" end
            for _, a in ipairs(list) do
                if a.auraInstanceID == auraInstanceID then
                    local apps = a.applications
                    if type(apps) == "table" and getmetatable(apps) == SecretMT then apps = apps._v end
                    if type(apps) == "number" and apps >= (minDisplay or 2) then
                        return tostring(apps)
                    end
                    return ""
                end
            end
            return ""
        end,
        IsAuraFilteredOutByInstanceID = function(unit, auraInstanceID, filter)
            local list = H.unitAuras and H.unitAuras[unit]
            if not list then return true end
            for _, a in ipairs(list) do
                if a.auraInstanceID == auraInstanceID then
                    return not (a.filters and a.filters[filter] == true)
                end
            end
            return true
        end,
    }
    for _, bfName in ipairs({ "CompactPartyFrame", "CompactRaidFrameManager", "CompactRaidFrameContainer", "PartyFrame" }) do
        local bf = _G.CreateFrame("Frame", bfName, _G.UIParent)
        bf:SetAlpha(1)
        bf:Show()
        _G[bfName] = bf
    end
    _G.GetInventoryItemID = function(unit, slot)
        if unit == "player" then return H.equipped[slot] end
    end
    _G.UnitChannelInfo = function(unit)
        if unit == "player" and H.channeling then
            return H.channeling.name, H.channeling.text or H.channeling.name, H.channeling.icon,
                H.channeling.startMS or 0, H.channeling.endMS or 1000,
                false, false, H.channeling.spellID
        end
    end
    _G.UnitCastingInfo = function(unit)
        if unit == "player" and H.casting then
            return H.casting.name, H.casting.text or H.casting.name, H.casting.icon,
                H.casting.startMS or 0, H.casting.endMS or 1000,
                H.casting.isTradeSkill == true, H.casting.castGUID,
                H.casting.notInterruptible == true, H.casting.spellID
        end
    end
    _G.GetNetStats = function()
        return 0, 0, H.netHomeMS or 0, H.netWorldMS or 0
    end
    local blizzCastBar = _G.CreateFrame("StatusBar", "PlayerCastingBarFrame", _G.UIParent)
    blizzCastBar:SetSize(208, 11)
    blizzCastBar:SetScale(1)
    blizzCastBar:SetAlpha(1)
    blizzCastBar:Hide()
    _G.PlayerCastingBarFrame = blizzCastBar
    local playerFrame = _G.CreateFrame("Frame", "PlayerFrame", _G.UIParent)
    playerFrame.state = "player"
    local playerManaBar = _G.CreateFrame("StatusBar", "PlayerFrameManaBar", playerFrame)
    playerManaBar:SetSize(124, 10)
    playerManaBar:SetFrameLevel(3)
    playerManaBar.ManaBarMask = Stub()
    playerManaBar.ManaBarMask:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask", true)
    local pfContainer = _G.CreateFrame("Frame", nil, playerFrame)
    pfContainer.FrameTexture = Stub()
    pfContainer.FrameTexture:Show()
    pfContainer.AlternatePowerFrameTexture = Stub()
    pfContainer.AlternatePowerFrameTexture:Hide()
    pfContainer.FrameFlash = Stub()
    pfContainer.FrameFlash:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-InCombat", true)
    playerFrame.PlayerFrameContainer = pfContainer
    _G.PlayerFrame = playerFrame
    _G.PlayerFrame_GetManaBar = function() return playerManaBar end
    _G.PlayerFrame_ToPlayerArt = function()
        playerFrame.state = "player"
        pfContainer.AlternatePowerFrameTexture:Hide()
        pfContainer.FrameTexture:Show()
        playerManaBar.ManaBarMask:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask", true)
    end
    _G.PlayerFrame_ToVehicleArt = function()
        playerFrame.state = "vehicle"
        pfContainer.AlternatePowerFrameTexture:Hide()
        pfContainer.FrameTexture:Hide()
    end
    local editModeFrame = _G.CreateFrame("Frame", "EditModeManagerFrame", _G.UIParent)
    editModeFrame:Hide()
    _G.EditModeManagerFrame = editModeFrame
    _G.C_TradeSkillUI = {
        CraftRecipe = function(recipeID, numCasts)
            H.lastCraftModern = { recipeID = recipeID, numCasts = numCasts }
        end,
        GetRecipeInfo = function(recipeID)
            local r = H.recipes and H.recipes[recipeID]
            return r and { name = r.name, recipeID = recipeID } or nil
        end,
        GetRemainingRecasts = function()
            return H.remainingRecasts
        end,
        StopRecipeRepeat = function()
            H.stoppedCraft = (H.stoppedCraft or 0) + 1
        end,
    }
    _G.DoTradeSkill = function(index, repeatCount)
        H.lastCraftClassic = { index = index, repeatCount = repeatCount }
    end
    _G.GetTradeSkillInfo = function(index)
        local r = H.classicRecipes and H.classicRecipes[index]
        return r and r.name or nil
    end
    _G.GetTradeskillRepeatCount = function()
        return H.classicRepeatCount
    end
    _G.StopTradeSkillRepeat = function()
        H.stoppedCraft = (H.stoppedCraft or 0) + 1
    end
    _G.C_Spell = {
        GetSpellInfo = function(id)
            local name = H.spells[id]
            if name then return { name = name, spellID = id } end
        end,
        IsCurrentSpell = function(idOrName)
            if H.currentSpells == nil then return false end
            return H.currentSpells[idOrName] == true
        end,
    }
    _G.GetSpellInfo = function(id)
        return H.spells[id]
    end
    _G.IsCurrentSpell = function(idOrName)
        if H.currentSpells == nil then return false end
        return H.currentSpells[idOrName] == true
    end
    _G.UnitAttackSpeed = function(unit)
        if unit == "player" then
            return H.attackSpeedMH, H.attackSpeedOH
        end
    end
    _G.UnitRangedDamage = function(unit)
        if unit == "player" then
            return H.rangedSpeed
        end
    end
    _G.UnitAffectingCombat = function(unit)
        if unit == "player" then return H.combat == true end
        local d = H.units[unit]
        return d ~= nil and d.inCombat == true
    end
    _G.SetRaidTarget = function()
        H.blocked = H.blocked + 1
        error("SetRaidTarget requires a secure action")
    end

    -- Friends / Native Ignores / Who
    _G.C_FriendList = {
        IsFriend = function(name) return H.friends[name] == true end,
        GetNumIgnores = function() return #H.nativeIgnores end,
        GetIgnoreName = function(i) return H.nativeIgnores[i] end,
        AddIgnore = function(name)
            if H.addIgnore then return H.addIgnore(name) end
            for _, n in ipairs(H.nativeIgnores) do
                if string.lower(n) == string.lower(name) then
                    return false
                end
            end
            if #H.nativeIgnores >= 50 then
                return false
            end
            table.insert(H.nativeIgnores, name)
            H.fire("IGNORELIST_UPDATE")
            return true
        end,
        DelIgnore = function(name)
            for i = #H.nativeIgnores, 1, -1 do
                if string.lower(H.nativeIgnores[i]) == string.lower(name) then
                    table.remove(H.nativeIgnores, i)
                    H.fire("IGNORELIST_UPDATE")
                    return true
                end
            end
            return false
        end,
        GetNumWhoResults = function() return #H.whoResults end,
        GetWhoInfo = function(i) return H.whoResults[i] end,
    }

    -- Chat filters (WoW 12.0 / Forever 16001)
    _G.ChatFrameUtil = {
        AddMessageEventFilter = function(event, fn)
            H.chatFilters[event] = H.chatFilters[event] or {}
            table.insert(H.chatFilters[event], fn)
        end,
    }

    -- Safeguard actions
    _G.DeclineGuild = function() H.declinedGuilds = H.declinedGuilds + 1 end
    _G.DeclineGroup = function() H.declinedGroups = H.declinedGroups + 1 end
    _G.CancelDuel = function() H.canceledDuels = H.canceledDuels + 1 end
    _G.GuildInviteFrame = { Hide = function() H.hiddenPopups.GUILD_INVITE = true end }
    _G.StaticPopup_Hide = function(which) H.hiddenPopups[which] = true end

    -- Tooltips & Context Menus (16001)
    _G.Enum = {
        TooltipDataType = { Unit = 1, Item = 0 },
        PowerType = { Mana = 0, Rage = 1, Focus = 2, Energy = 3 },
        BagIndex = { ReagentBag = 5, Keyring = -1 },
        ItemClass = { Weapon = 2 },
        ItemWeaponSubclass = { Wand = 19, Fishingpole = 20 },
        PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 },
        AuctionHouseSortOrder = { Price = 0, Name = 1, Level = 2, Bid = 3, Buyout = 4, TimeRemaining = 5 },
        AuctionHouseTimeLeftBand = { Short = 0, Medium = 1, Long = 2, VeryLong = 3 },
        SpellBookSpellBank = { Player = 0, Pet = 1 },
        SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
    }
    _G.BOOKTYPE_SPELL = "spell"
    _G.C_SpellBook = {
        GetNumSpellBookSkillLines = function()
            return #(H.spellBookTabs or {})
        end,
        GetSpellBookSkillLineInfo = function(idx)
            local tab = H.spellBookTabs and H.spellBookTabs[idx]
            if not tab then return nil end
            return {
                name = tab.name,
                itemIndexOffset = tab.offset or 0,
                numSpellBookItems = #(tab.items or {}),
                offSpecID = tab.offSpecID,
                isGuild = tab.isGuild == true,
                shouldHide = tab.shouldHide == true,
            }
        end,
        GetSpellBookItemInfo = function(slot, bank)
            if bank ~= 0 then return nil end
            for _, tab in ipairs(H.spellBookTabs or {}) do
                local off = tab.offset or 0
                local idx = slot - off
                if idx >= 1 and tab.items and tab.items[idx] then
                    local it = tab.items[idx]
                    return {
                        name = it.name,
                        subName = it.subName,
                        spellID = it.spellID,
                        actionID = it.spellID,
                        iconID = it.icon,
                        itemType = it.itemType or 1,
                        isPassive = it.isPassive == true,
                        isOffSpec = it.isOffSpec == true,
                    }
                end
            end
            return nil
        end,
        GetSpellBookItemName = function(slot, bank)
            if bank ~= 0 then return nil end
            for _, tab in ipairs(H.spellBookTabs or {}) do
                local off = tab.offset or 0
                local idx = slot - off
                if idx >= 1 and tab.items and tab.items[idx] then
                    local it = tab.items[idx]
                    return it.name, it.subName or ""
                end
            end
            return nil
        end,
        GetSpellBookItemTexture = function(slot, bank)
            if bank ~= 0 then return nil end
            for _, tab in ipairs(H.spellBookTabs or {}) do
                local off = tab.offset or 0
                local idx = slot - off
                if idx >= 1 and tab.items and tab.items[idx] then
                    return tab.items[idx].icon
                end
            end
            return nil
        end,
        IsSpellBookItemPassive = function(slot, bank)
            if bank ~= 0 then return false end
            for _, tab in ipairs(H.spellBookTabs or {}) do
                local off = tab.offset or 0
                local idx = slot - off
                if idx >= 1 and tab.items and tab.items[idx] then
                    return tab.items[idx].isPassive == true
                end
            end
            return false
        end,
    }
    _G.GetNumSpellTabs = function()
        return #(H.legacySpellBookTabs or {})
    end
    _G.GetSpellTabInfo = function(idx)
        local tab = H.legacySpellBookTabs and H.legacySpellBookTabs[idx]
        if not tab then return nil end
        return tab.name, tab.icon or 134400, tab.offset or 0, #(tab.items or {}), false, tab.offSpecID or 0
    end
    _G.GetSpellBookItemInfo = function(slot)
        for _, tab in ipairs(H.legacySpellBookTabs or {}) do
            local off = tab.offset or 0
            local idx = slot - off
            if idx >= 1 and tab.items and tab.items[idx] then
                local it = tab.items[idx]
                return it.skillType or "SPELL", it.spellID
            end
        end
        return nil
    end
    _G.GetSpellBookItemName = function(slot)
        for _, tab in ipairs(H.legacySpellBookTabs or {}) do
            local off = tab.offset or 0
            local idx = slot - off
            if idx >= 1 and tab.items and tab.items[idx] then
                local it = tab.items[idx]
                return it.name, it.subName or ""
            end
        end
        return nil
    end
    _G.GetSpellBookItemTexture = function(slot)
        for _, tab in ipairs(H.legacySpellBookTabs or {}) do
            local off = tab.offset or 0
            local idx = slot - off
            if idx >= 1 and tab.items and tab.items[idx] then
                return tab.items[idx].icon
            end
        end
        return nil
    end
    _G.IsPassiveSpell = function(slot)
        for _, tab in ipairs(H.legacySpellBookTabs or {}) do
            local off = tab.offset or 0
            local idx = slot - off
            if idx >= 1 and tab.items and tab.items[idx] then
                return tab.items[idx].isPassive == true
            end
        end
        return false
    end
    _G.AuctionHouseFrameDisplayMode = {
        Buy = 1,
        ItemBuy = 2,
        CommoditiesBuy = 3,
        ItemSell = 4,
        CommoditiesSell = 5,
        Auctions = 6,
    }
    _G.GetRealmName = function() return H.realm or "Forever" end
    _G.GetServerTime = function() return H.now end
    _G.IsShiftKeyDown = function() return H.shiftDown == true end
    _G.IsControlKeyDown = function() return H.ctrlDown == true end
    _G.IsAltKeyDown = function() return H.altDown == true end
    _G.BUTTON_LAG_AUCTIONHOUSE = "Auction House"
    _G.AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"
    _G.AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"
    _G.AUCTION_OUTBID_MAIL_SUBJECT = "Outbid on %s"
    _G.AUCTION_REMOVED_MAIL_SUBJECT = "Auction cancelled: %s"
    _G.AUCTION_INVOICE_MAIL_SUBJECT = "Auction successful: %s (Invoice)"
    _G.AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
    _G.ItemLocation = {
        CreateFromBagAndSlot = function(bag, slot)
            return { bagID = bag, slotIndex = slot, IsValid = function() return bag ~= nil and slot ~= nil end }
        end,
    }
    _G.LinkUtil = {
        ExtractLink = function(link)
            if type(link) ~= "string" then return nil end
            local lt, opts, name = link:match("|H([^:]+):([^|]+)|h%[([^%]]+)%]|h")
            if lt then return lt, opts, name end
            lt, opts = link:match("([^:]+):(.+)")
            return lt, opts, ""
        end,
    }
    _G.GetInboxNumItems = function()
        return #(H.inbox or {}), #(H.inbox or {})
    end
    _G.GetInboxHeaderInfo = function(index)
        local m = H.inbox and H.inbox[index]
        if not m then return nil end
        return m.icon or 134400, m.stationary or 1, m.sender or "Auction House",
            m.subject or "", m.money or 0, m.cod or 0, m.daysLeft or 29.9,
            m.itemCount or 0, m.wasRead == true, m.wasReturned == true,
            m.textCreated ~= false, m.canReply == true, m.gm == true,
            m.itemQuantity or 1, m.itemLink
    end
    _G.NUM_BAG_SLOTS = 4
    _G.KEYRING_CONTAINER = -1
    _G.ITEM_QUALITY_COLORS = {
        [0] = { r = 0.62, g = 0.62, b = 0.62 },
        [1] = { r = 1, g = 1, b = 1 },
        [2] = { r = 0.12, g = 1, b = 0 },
        [3] = { r = 0, g = 0.44, b = 0.87 },
        [4] = { r = 0.64, g = 0.21, b = 0.93 },
    }
    _G.GetMoney = function() return H.money end
    _G.C_Container = {
        GetContainerNumSlots = function(bag)
            local b = H.bags[bag]
            return b and b.size or 0
        end,
        GetContainerNumFreeSlots = function(bag)
            local b = H.bags[bag]
            if not b then return 0, 0 end
            local used = 0
            for _ in pairs(b.slots or {}) do used = used + 1 end
            return math.max(0, (b.size or 0) - used), b.family or 0
        end,
        GetContainerItemInfo = function(bag, slot)
            local b = H.bags[bag]
            local s = b and b.slots and b.slots[slot]
            if not s then return nil end
            local meta = H.items[s.itemID] or {}
            return {
                itemID = s.itemID,
                hyperlink = s.hyperlink or meta.link or ("|Hitem:" .. tostring(s.itemID) .. "|h[" .. tostring(meta.name or ("Item " .. s.itemID)) .. "]|h"),
                iconFileID = s.iconFileID or meta.icon or 134400,
                stackCount = s.stackCount or 1,
                quality = s.quality ~= nil and s.quality or meta.quality or 1,
                isLocked = s.isLocked == true,
                hasNoValue = s.hasNoValue == true,
            }
        end,
        GetBagName = function(bag)
            local b = H.bags[bag]
            return b and b.name or nil
        end,
        GetContainerItemCooldown = function() return 0, 0, 0 end,
        GetContainerItemQuestInfo = function(bag, slot)
            local b = H.bags[bag]
            local s = b and b.slots and b.slots[slot]
            local meta = s and H.items[s.itemID]
            local isQuest = (s and s.isQuestItem == true) or (meta and meta.isQuestItem == true) or false
            return { isQuestItem = isQuest, questID = (s and s.questID) or (meta and meta.questID) or nil, isActive = false }
        end,
        ContainerIDToInventoryID = function(bag) return bag > 0 and (30 + bag) or nil end,
        SortBags = function() H.sortedBags = H.sortedBags + 1 end,
        PickupContainerItem = function(bag, slot)
            H.pickedItems[#H.pickedItems + 1] = { bag = bag, slot = slot }
            H.cursorHasItem = true
        end,
        SplitContainerItem = function(bag, slot, amount)
            H.splitItems[#H.splitItems + 1] = { bag = bag, slot = slot, amount = amount }
            H.cursorHasItem = true
        end,
    }
    _G.C_Item = {
        GetItemInfo = function(query)
            local id = type(query) == "number" and query or tonumber(tostring(query):match("item:(%d+)"))
            local m = id and H.items[id]
            if not m or m.uncached then return nil end
            return m.name, m.link or ("|Hitem:" .. id .. "|h[" .. m.name .. "]|h"),
                m.quality or 1, m.itemLevel or 1, m.minLevel or 1,
                m.class or "Miscellaneous", m.subclass or "Other",
                m.maxStack or 20, m.equipSlot or "", m.icon or 134400,
                m.sellPrice or 0, m.classID or 15, m.subclassID or 0
        end,
        GetItemInfoInstant = function(query)
            local id = type(query) == "number" and query or tonumber(tostring(query):match("item:(%d+)"))
            local m = id and H.items[id]
            if not m then return nil end
            return id, m.class, m.subclass, m.equipSlot or "", m.icon or 134400, m.classID, m.subclassID
        end,
        GetItemQualityColor = function(q)
            local c = _G.ITEM_QUALITY_COLORS[q] or _G.ITEM_QUALITY_COLORS[1]
            return c.r, c.g, c.b
        end,
        GetDetailedItemLevelInfo = function(query)
            local id = type(query) == "number" and query or tonumber(tostring(query):match("item:(%d+)"))
            local m = id and H.items[id]
            return m and m.itemLevel or 0
        end,
        IsItemBindToAccountUntilEquip = function() return false end,
    }
    _G.C_AuctionHouse = {
        MakeItemKey = function(itemID, itemLevel, itemSuffix, battlePetSpeciesID)
            return {
                itemID = itemID or 0,
                itemLevel = itemLevel or 0,
                itemSuffix = itemSuffix or 0,
                battlePetSpeciesID = battlePetSpeciesID or 0,
            }
        end,
        GetItemKeyFromItem = function(loc)
            if type(loc) ~= "table" or loc.bagID == nil or loc.slotIndex == nil then return nil end
            local b = H.bags[loc.bagID]
            local s = b and b.slots and b.slots[loc.slotIndex]
            if not s then return nil end
            local m = H.items[s.itemID] or {}
            return {
                itemID = s.itemID,
                itemLevel = m.isEquipment and (m.itemLevel or 0) or 0,
                itemSuffix = s.itemSuffix or 0,
                battlePetSpeciesID = 0,
            }
        end,
        GetItemKeyInfo = function(itemKey)
            if not itemKey or not itemKey.itemID then return nil end
            if H.ahMissingInfo and H.ahMissingInfo[itemKey.itemID] then return nil end
            local m = H.items[itemKey.itemID]
            if not m then return nil end
            return {
                itemName = m.name or ("Item " .. tostring(itemKey.itemID)),
                battlePetLink = nil,
                quality = m.quality or 1,
                iconFileID = m.icon or 134400,
                isPet = false,
                isCommodity = m.isCommodity == true or ((m.maxStack or 1) > 1 and not m.isEquipment),
                isEquipment = m.isEquipment == true,
            }
        end,
        SendBrowseQuery = function(query)
            H.ahBrowseQueries[#H.ahBrowseQueries + 1] = query
            H.ahBrowseCursor = math.min(#H.ahBrowseResults, H.ahBrowsePageSize or #H.ahBrowseResults)
            H.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        end,
        GetBrowseResults = function()
            local out = {}
            local lim = H.ahBrowseCursor or #H.ahBrowseResults
            for i = 1, math.min(lim, #H.ahBrowseResults) do
                out[i] = H.ahBrowseResults[i]
            end
            return out
        end,
        HasFullBrowseResults = function()
            return (H.ahBrowseCursor or #H.ahBrowseResults) >= #H.ahBrowseResults
        end,
        RequestMoreBrowseResults = function()
            local start = (H.ahBrowseCursor or 0) + 1
            local step = H.ahBrowsePageSize or #H.ahBrowseResults
            local stop = math.min(#H.ahBrowseResults, start + step - 1)
            H.ahBrowseCursor = stop
            local added = {}
            for i = start, stop do
                added[#added + 1] = H.ahBrowseResults[i]
            end
            H.fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", added)
        end,
        IsThrottledMessageSystemReady = function()
            return H.ahThrottled ~= true
        end,
        ReplicateItems = function()
            H.ahReplicateCalls = (H.ahReplicateCalls or 0) + 1
            if H.ahReplicateEnabled ~= false then
                H.fire("REPLICATE_ITEM_LIST_UPDATE")
            end
        end,
        GetNumReplicateItems = function()
            return #(H.ahReplicateItems or {})
        end,
        GetReplicateItemInfo = function(idx)
            local r = H.ahReplicateItems and H.ahReplicateItems[idx + 1]
            if not r then return nil end
            return r.name, r.texture, r.count or 1, r.quality or 1, false, 0, 0,
                r.minBid or 0, 0, r.buyoutPrice or 0, 0, false, r.owner or "Seller",
                nil, false, false, r.itemID, false
        end,
        GetReplicateItemLink = function(idx)
            local r = H.ahReplicateItems and H.ahReplicateItems[idx + 1]
            return r and r.link or nil
        end,
        SendSearchQuery = function(itemKey, sorts, separateOwnerItems)
            H.ahSearchQueries[#H.ahSearchQueries + 1] = {
                itemKey = itemKey,
                sorts = sorts,
                separateOwnerItems = separateOwnerItems,
            }
            if not itemKey then return end
            local m = H.items[itemKey.itemID]
            local isComm = m and (m.isCommodity == true or ((m.maxStack or 1) > 1 and not m.isEquipment))
            if isComm then
                H.fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemKey.itemID)
            else
                H.fire("ITEM_SEARCH_RESULTS_UPDATED", itemKey)
            end
        end,
        GetNumCommoditySearchResults = function(itemID)
            local list = H.ahCommodityResults and H.ahCommodityResults[itemID]
            return list and #list or 0
        end,
        GetCommoditySearchResultInfo = function(itemID, idx)
            local list = H.ahCommodityResults and H.ahCommodityResults[itemID]
            return list and list[idx] or nil
        end,
        GetNumItemSearchResults = function(itemKey)
            local list = itemKey and H.ahItemResults and H.ahItemResults[itemKey.itemID]
            return list and #list or 0
        end,
        GetItemSearchResultInfo = function(itemKey, idx)
            local list = itemKey and H.ahItemResults and H.ahItemResults[itemKey.itemID]
            return list and list[idx] or nil
        end,
        CalculateCommodityDeposit = function(itemID, duration, quantity)
            local m = H.items[itemID]
            local sell = m and m.sellPrice or 0
            local mult = duration == 1 and 0.15 or (duration == 2 and 0.30 or 0.60)
            return math.max(100, math.floor(sell * mult * (quantity or 1)))
        end,
        CalculateItemDeposit = function(itemLocation, duration, quantity)
            local b = itemLocation and H.bags[itemLocation.bagID]
            local s = b and b.slots and b.slots[itemLocation.slotIndex]
            local m = s and H.items[s.itemID]
            local sell = m and m.sellPrice or 0
            local mult = duration == 1 and 0.15 or (duration == 2 and 0.30 or 0.60)
            return math.max(100, math.floor(sell * mult * (quantity or 1)))
        end,
        PostCommodity = function(itemLocation, duration, quantity, unitPrice)
            H.ahPosted[#H.ahPosted + 1] = {
                kind = "commodity",
                bag = itemLocation and itemLocation.bagID,
                slot = itemLocation and itemLocation.slotIndex,
                duration = duration,
                quantity = quantity,
                unitPrice = unitPrice,
            }
            H.fire("AUCTION_HOUSE_AUCTION_CREATED", #H.ahPosted)
            return true
        end,
        PostItem = function(itemLocation, duration, quantity, bid, buyout)
            H.ahPosted[#H.ahPosted + 1] = {
                kind = "item",
                bag = itemLocation and itemLocation.bagID,
                slot = itemLocation and itemLocation.slotIndex,
                duration = duration,
                quantity = quantity,
                bid = bid,
                buyout = buyout,
            }
            H.fire("AUCTION_HOUSE_AUCTION_CREATED", #H.ahPosted)
            return true
        end,
        QueryOwnedAuctions = function(sorts)
            H.ahOwnedQueries = (H.ahOwnedQueries or 0) + 1
            H.ahLastOwnedSorts = sorts
            H.fire("OWNED_AUCTIONS_UPDATED")
        end,
        GetNumOwnedAuctions = function()
            return #(H.ahOwned or {})
        end,
        GetOwnedAuctionInfo = function(idx)
            return H.ahOwned and H.ahOwned[idx] or nil
        end,
        CancelAuction = function(auctionID)
            H.ahCanceled[#H.ahCanceled + 1] = auctionID
            for i = #(H.ahOwned or {}), 1, -1 do
                if H.ahOwned[i].auctionID == auctionID then
                    table.remove(H.ahOwned, i)
                    break
                end
            end
            H.fire("AUCTION_CANCELED", auctionID)
        end,
    }
    local ahFrame = _G.CreateFrame("Frame", "AuctionHouseFrame", _G.UIParent)
    ahFrame._displayMode = _G.AuctionHouseFrameDisplayMode.Buy
    ahFrame.GetDisplayMode = function(self) return self._displayMode end
    ahFrame.SetDisplayMode = function(self, mode) self._displayMode = mode end
    ahFrame.CommoditiesSellFrame = _G.CreateFrame("Frame", nil, ahFrame)
    ahFrame.CommoditiesSellFrame.SetItem = function(self, loc) self._item = loc end
    ahFrame.CommoditiesSellFrame.PriceInput = { SetAmount = function(self, amt) self._amount = amt end }
    ahFrame.ItemSellFrame = _G.CreateFrame("Frame", nil, ahFrame)
    ahFrame.ItemSellFrame.SetItem = function(self, loc) self._item = loc end
    ahFrame.ItemSellFrame.BuyoutModeCheckButton = { GetChecked = function() return true end }
    ahFrame.ItemSellFrame.PriceInput = { SetAmount = function(self, amt) self._amount = amt end }
    ahFrame.BrowseResultsFrame = {
        ItemList = {
            SetSelectedEntry = function(self, entry)
                self._selected = entry
                H.ahSelectedBrowse = entry
            end,
        },
    }
    ahFrame:Hide()
    _G.AuctionHouseFrame = ahFrame
    _G.GetItemInfo = _G.C_Item.GetItemInfo
    _G.GetItemInfoInstant = _G.C_Item.GetItemInfoInstant
    _G.OpenBag = function() end
    _G.CloseBag = function() end
    _G.ToggleBag = function(id) _G.OpenBag(id) end
    _G.OpenBackpack = function() _G.OpenBag(0) end
    _G.CloseBackpack = function() _G.CloseBag(0) end
    _G.ToggleBackpack = function() _G.OpenBackpack() end
    _G.OpenAllBags = function()
        for bag = 0, 4 do _G.OpenBag(bag) end
    end
    _G.CloseAllBags = function()
        for bag = 0, 4 do _G.CloseBag(bag) end
    end
    _G.ToggleAllBags = function() _G.OpenAllBags() end
    _G.hooksecurefunc = function(a, b, c)
        local function pack(...) return select("#", ...), { ... } end
        if type(a) == "table" and type(b) == "string" and type(c) == "function" then
            local orig = a[b]
            if type(orig) == "function" then
                a[b] = function(...)
                    local n, res = pack(orig(...))
                    c(...)
                    return unpack(res, 1, n)
                end
            end
        elseif type(a) == "string" and type(b) == "function" then
            local orig = _G[a]
            if type(orig) == "function" then
                _G[a] = function(...)
                    local n, res = pack(orig(...))
                    b(...)
                    return unpack(res, 1, n)
                end
            end
        end
    end
    _G.PickupBagFromSlot = function(inv) H.pickedBagSlot = inv end
    _G.CursorHasItem = function() return H.cursorHasItem == true end
    _G.ClearCursor = function() H.cursorHasItem = false; H.cursorCleared = H.cursorCleared + 1 end
    _G.DeleteCursorItem = function()
        if H.cursorHasItem then
            H.deletedItems = H.deletedItems + 1
            H.cursorHasItem = false
        end
    end
    _G.HasAction = function(slot) return H.actionSlots[slot] ~= nil end
    _G.GetActionInfo = function(slot)
        local a = H.actionSlots[slot]
        if a then return a.kind, a.id end
    end
    _G.PlaceAction = function(slot)
        H.actionSlots[slot] = { kind = "item", id = 1, placed = true }
        H.placedActions[#H.placedActions + 1] = slot
        H.cursorHasItem = false
    end
    _G.ChatEdit_InsertLink = function(link) H.linkedChat[#H.linkedChat + 1] = link; return true end
    _G.GetCurrentGuildBankTab = function() return H.guildBankTab or 1 end
    _G.AutoStoreGuildBankItem = function(tab, slot)
        H.guildBankWithdrawn[#H.guildBankWithdrawn + 1] = { tab = tab, slot = slot }
    end
    _G.TooltipDataProcessor = {
        AddTooltipPostCall = function(dataType, fn)
            H.tooltipCallbacks[dataType] = H.tooltipCallbacks[dataType] or {}
            table.insert(H.tooltipCallbacks[dataType], fn)
        end,
    }
    _G.Menu = {
        ModifyMenu = function(tag, fn)
            H.menuModifiers[tag] = H.menuModifiers[tag] or {}
            table.insert(H.menuModifiers[tag], fn)
        end,
    }
end

-- Model the state driver separately from insecure attribute writes. This
-- checks our bindings and recovery, not the live client's secure execution.
function H.setCombat(locked)
    H.combat = locked
    if locked then
        for _, button in ipairs(H.frames) do
            if rawget(button, "driver") then
                local snippet = button.attrs["_onstate-combat"] or ""
                if snippet:find('self:ClearBindings()', 1, true) then
                    for key, owner in pairs(H.routeOwners) do
                        if owner == button then
                            H.routes[key], H.routeOwners[key], H.routePriority[key] = nil, nil, nil
                        end
                    end
                else
                    assert(snippet:find('self:SetAttribute("type", nil)', 1, true))
                    button.attrs.type = nil
                end
            end
        end
    end
    H.fire(locked and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

-- Model the macro the active edge would see between PreClick and PostClick.
function H.clickEdge(btn, down)
    if not btn:IsEnabled() then return end
    btn:GetScript("PreClick")(btn, "LeftButton", down)
    if down == H.keyDown and btn.attrs.type == "macro" then
        H.macros[#H.macros + 1] = btn.attrs.macrotext
    end
    btn:GetScript("PostClick")(btn, "LeftButton", down)
end

-- A hardware click runs the wrapped secure action between ordinary scripts.
function H.markEdge(action, down)
    local btn = assert(_G.MansaberToolsMarkButton)
    local attrs = btn.attrs
    local handle = {
        GetAttribute = function(_, key) return attrs[key] end,
        SetAttribute = function(_, key, value) attrs[key] = value end,
    }
    btn:GetScript("PreClick")(btn, action, down)
    local allow, message = btn._before(handle, action, down)
    if allow ~= false and down == attrs.useOnKeyDown and attrs.type == "raidtarget" then
        assert(attrs.action == "set" or attrs.action == "clear")
        if not H.inRaid or H.leader or H.assistant then
            H.marks[#H.marks + 1] = {unit = attrs.unit, icon = attrs.action == "clear" and 0 or attrs.marker}
        end
    end
    if message ~= nil then btn._after(handle, message, action, down) end
    btn:GetScript("PostClick")(btn, action, down)
    assert(not attrs.type and H.blocked == 0)
end

function H.reset()
    H.now, H.clock = 1700000000, 100.0
    H.timers, H.tickers, H.frames, H.chatFilters = {}, {}, {}, {}
    H.units, H.friends, H.nativeIgnores, H.whoResults = {}, {}, {}, {}
    H.printed, H.errors = {}, {}
    H.myName = { first = "Test", last = "Player" }
    H.myGuild, H.groupSize, H.inRaid = nil, 0, false
    H.declinedGuilds, H.declinedGroups, H.canceledDuels = 0, 0, 0
    H.hiddenPopups, H.tooltipCallbacks, H.menuModifiers = {}, {}, {}
    H.chatFrames = {}
    H.addIgnore = nil
    H.zone, H.subZone, H.lfg, H.activities = "Stormwind City", "", nil, {}
    H.combat, H.keyDown = false, true
    H.leader, H.assistant, H.focus, H.modified = false, false, nil, false
    H.keys, H.bindings, H.marks, H.macros = {}, {}, {}, {}
    H.cvars = {}
    H.routes, H.routeOwners, H.routePriority, H.blocked = {}, {}, {}, 0
    H.cursorX, H.cursorY = 100, 100
    H.bags, H.items, H.money, H.sortedBags, H.pickedBagSlot = {}, {}, 0, 0, nil
    H.cursorHasItem, H.cursorCleared = false, 0
    H.pickedItems, H.splitItems, H.deletedItems = {}, {}, 0
    H.actionSlots, H.placedActions, H.linkedChat = {}, {}, {}
    H.guildBankTab, H.guildBankWithdrawn = 1, {}
    H.equipped, H.channeling, H.casting, H.dead = {}, nil, nil, false
    H.netHomeMS, H.netWorldMS = 0, 0
    H.recipes, H.classicRecipes = {}, {}
    H.remainingRecasts, H.classicRepeatCount = nil, nil
    H.lastCraftModern, H.lastCraftClassic, H.stoppedCraft = nil, nil, 0
    H.spells = { [7620] = "Fishing", [7731] = "Fishing", [8690] = "Hearthstone" }
    H.currentSpells = {}
    H.attackSpeedMH, H.attackSpeedOH, H.rangedSpeed = 2.6, nil, nil
    H.spellBookTabs, H.legacySpellBookTabs = {}, {}
    H.realm, H.shiftDown, H.ctrlDown, H.altDown = "Forever", false, false, false
    H.inbox = {}
    H.ahBrowseResults, H.ahBrowseQueries, H.ahBrowseCursor, H.ahBrowsePageSize = {}, {}, 0, nil
    H.ahMissingInfo, H.ahThrottled = {}, false
    H.ahReplicateEnabled, H.ahReplicateCalls, H.ahReplicateItems = true, 0, {}
    H.ahSearchQueries, H.ahCommodityResults, H.ahItemResults = {}, {}, {}
    H.ahPosted, H.ahOwned, H.ahOwnedQueries, H.ahCanceled = {}, {}, 0, {}
    H.ahSelectedBrowse = nil
    H.unitAuras, H.auraDurations = {}, {}
    H.specIndex, H.specID, H.specName = nil, nil, nil
    H.targetUnit = nil
    H.loadedAddons = {}
    H.installedAddons = {
        "MansaberTools",
        "MansaberTools_Ignore",
        "MansaberTools_LFG",
        "MansaberTools_Marks",
        "MansaberTools_Bags",
        "MansaberTools_Fishing",
        "MansaberTools_CastBar",
        "MansaberTools_SwingTimer",
        "MansaberTools_VuhDeux",
    }
end

H.COMPONENTS = {
    "MansaberTools_Ignore",
    "MansaberTools_LFG",
    "MansaberTools_Marks",
    "MansaberTools_Bags",
    "MansaberTools_Fishing",
    "MansaberTools_CastBar",
    "MansaberTools_SwingTimer",
    "MansaberTools_VuhDeux",
}

function H.spawnHeaderUnit(header, idx, unit)
    local tpl = (header.GetAttribute and header:GetAttribute("template")) or "SecureActionButtonTemplate"
    local child = _G.CreateFrame("Button", (header:GetName() or "Header") .. "UnitButton" .. idx, header, tpl)
    -- Execute initialConfigFunction in a restricted FrameHandle sandbox that mirrors
    -- Blizzard's RestrictedFrames.lua (intentionally omitting RegisterForClicks!).
    local snippet = header.GetAttribute and header:GetAttribute("initialConfigFunction")
    if type(snippet) == "string" and snippet ~= "" then
        local chunk = assert(loadstring("return function(self)\n" .. snippet .. "\nend"))
        local handle = {
            SetWidth = function(_, w) child:SetWidth(w) end,
            SetHeight = function(_, h) child:SetHeight(h) end,
            SetAttribute = function(_, k, v) child:SetAttribute(k, v) end,
            GetAttribute = function(_, k) return child:GetAttribute(k) end,
        }
        setfenv(chunk, {})
        chunk()(handle)
    end
    header:SetAttribute("child" .. idx, child)
    child:SetAttribute("unit", unit)
    return child
end

local original = {}
for k,v in pairs(_G) do original[k] = v end

function H.legacy(kind, data)
    return H.load({ staged = { [kind] = data } })
end

local function loadAddon(name, addonTable)
    local toc = name .. "/" .. name .. ".toc"
    for file in io.lines(toc) do
        if file:match("%.lua$") then
            assert(loadfile(name .. "/" .. file))(name, addonTable)
        end
    end
    H.loadedAddons[name] = true
    H.fire("ADDON_LOADED", name)
end

function H.load(saved, setup, beforeLogin, components)
    assert(#H.errors == 0, H.errors[1])
    for k in pairs(_G) do if original[k] == nil then _G[k] = nil end end
    for k,v in pairs(original) do _G[k] = v end
    H.reset()
    installGlobals()
    _G.MansaberToolsDB = saved
    if setup then setup() end
    local ns = {}
    loadAddon("MansaberTools", ns)
    local toLoad = components == nil and H.COMPONENTS or components
    for _, comp in ipairs(toLoad) do
        loadAddon(comp, {})
    end
    if beforeLogin then beforeLogin() end
    H.fire("PLAYER_LOGIN")
    return ns
end

return H
