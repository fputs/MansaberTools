local ns = MansaberTools

ns.CastBar = ns.CastBar or {}

local Latency = {
    sentAt = nil,
    sentGUID = nil,
    lastLag = 0,
    lastSource = "none",
}
ns.CastBar.Latency = Latency

local MAX_SENT_AGE = 2.5
local DEFAULT_MAX_FRACTION = 0.50

local function nowTime(override)
    if type(override) == "number" then return override end
    return (GetTime and GetTime()) or 0
end

local function readNetLagSeconds()
    if not GetNetStats then return 0 end
    local ok, _, _, homeMS, worldMS = pcall(GetNetStats)
    if not ok then return 0 end
    if not ns.IsSecret(worldMS) and type(worldMS) == "number" and worldMS > 0 then
        return worldMS / 1000
    end
    if not ns.IsSecret(homeMS) and type(homeMS) == "number" and homeMS > 0 then
        return homeMS / 1000
    end
    return 0
end

function Latency:OnSpellSent(now, castGUID)
    self.sentAt = nowTime(now)
    self.sentGUID = (not ns.IsSecret(castGUID) and type(castGUID) == "string" and castGUID ~= "") and castGUID or nil
end

function Latency:ClearSent()
    self.sentAt = nil
    self.sentGUID = nil
end

function Latency:MeasureStart(now, castGUID)
    local t = nowTime(now)
    local measured
    if self.sentAt then
        local guidMatch = true
        if self.sentGUID and not ns.IsSecret(castGUID) and type(castGUID) == "string" and castGUID ~= "" then
            guidMatch = (self.sentGUID == castGUID)
        end
        local dt = t - self.sentAt
        if guidMatch and dt >= 0 and dt <= MAX_SENT_AGE then
            measured = dt
        end
    end
    self.sentAt = nil
    self.sentGUID = nil

    if measured ~= nil then
        self.lastLag = measured
        self.lastSource = "measured"
        return measured, "measured"
    end

    local fallback = readNetLagSeconds()
    self.lastLag = fallback
    self.lastSource = fallback > 0 and "netstats" or "none"
    return fallback, self.lastSource
end

function Latency.ComputeLagFraction(lagSec, durationSec, maxFraction)
    if type(lagSec) ~= "number" or type(durationSec) ~= "number" then return 0 end
    if lagSec <= 0 or durationSec <= 0 then return 0 end
    local cap = (type(maxFraction) == "number" and maxFraction > 0 and maxFraction <= 1) and maxFraction or DEFAULT_MAX_FRACTION
    local frac = lagSec / durationSec
    if frac > cap then return cap end
    if frac < 0 then return 0 end
    return frac
end

function Latency.ResolveSide(lagSideSetting, isChannel)
    if lagSideSetting == "left" then
        return "LEFT"
    end
    return isChannel and "LEFT" or "RIGHT"
end

function Latency.FormatMS(lagSec)
    if type(lagSec) ~= "number" or lagSec <= 0 then return nil end
    local ms = math.floor(lagSec * 1000 + 0.5)
    if ms <= 0 then return nil end
    return string.format("+%dms", ms)
end

function Latency:Reset()
    self.sentAt = nil
    self.sentGUID = nil
    self.lastLag = 0
    self.lastSource = "none"
end
