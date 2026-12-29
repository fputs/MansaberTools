local ns = MansaberTools

ns.CastBar = ns.CastBar or {}

local Crafting = {
    pending = nil,
    queue = nil,
    _hooked = false,
}
ns.CastBar.Crafting = Crafting

local ARM_TIMEOUT = 3.0
local GRACE_WINDOW = 1.5

local function nowTime(override)
    if type(override) == "number" then return override end
    return (GetTime and GetTime()) or 0
end

local function normalizeName(name)
    local safe = ns.SafeString(name)
    if not safe or safe == "" then return nil end
    return safe:lower()
end

local function readRepeatCount()
    if C_TradeSkillUI and C_TradeSkillUI.GetRemainingRecasts then
        local ok, rem = pcall(C_TradeSkillUI.GetRemainingRecasts)
        if ok and not ns.IsSecret(rem) and type(rem) == "number" and rem >= 0 then
            return rem
        end
    end
    if GetTradeskillRepeatCount then
        local ok, count = pcall(GetTradeskillRepeatCount)
        if ok and not ns.IsSecret(count) and type(count) == "number" and count >= 0 then
            return count
        end
    end
    return nil
end

local function readRecipeNameModern(recipeID)
    if not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo) or not recipeID then return nil end
    local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
    if ok and not ns.IsSecret(info) and type(info) == "table" then
        return ns.SafeString(info.name)
    end
    return nil
end

local function readRecipeNameClassic(index)
    if not GetTradeSkillInfo or not index then return nil end
    local ok, name = pcall(GetTradeSkillInfo, index)
    if ok then return ns.SafeString(name) end
    return nil
end

function Crafting:Arm(count, recipeName, spellID, now)
    local n = tonumber(count)
    if not n or n <= 1 then
        self.pending = nil
        return false
    end
    n = math.floor(n)
    self.pending = {
        total = n,
        recipeName = ns.SafeString(recipeName),
        recipeKey = normalizeName(recipeName),
        spellID = (not ns.IsSecret(spellID) and type(spellID) == "number") and spellID or nil,
        armedAt = nowTime(now),
    }
    return true
end

function Crafting:IsActive(now)
    local q = self.queue
    if not q then return false end
    local t = nowTime(now)
    if q.inGrace and q.graceUntil and t > q.graceUntil then
        self.queue = nil
        return false
    end
    return true
end

function Crafting:Cancel()
    self.pending = nil
    self.queue = nil
end

local function matchesRecipe(expectedKey, expectedSpellID, spellName, spellID)
    if expectedSpellID and not ns.IsSecret(spellID) and type(spellID) == "number" then
        if expectedSpellID == spellID then return true end
    end
    local key = normalizeName(spellName)
    if expectedKey and key then
        if expectedKey == key then return true end
        -- Some professions prefix/suffix recipe names slightly vs spell cast text
        if key:find(expectedKey, 1, true) or expectedKey:find(key, 1, true) then
            return true
        end
        return false
    end
    -- If either name is unavailable/secret, allow match only within active window
    return true
end

function Crafting:OnCastStart(spellName, spellID, startSec, endSec, now)
    local t = nowTime(now)
    local duration = (type(startSec) == "number" and type(endSec) == "number") and (endSec - startSec) or 0
    if duration <= 0 then return nil end

    -- 1. Check active queue continuation first
    local q = self.queue
    if q then
        if q.inGrace and q.graceUntil and t > q.graceUntil then
            self.queue = nil
            q = nil
        elseif not matchesRecipe(q.spellKey, q.spellID, spellName, spellID) then
            -- Player started casting an unrelated spell
            self.queue = nil
            q = nil
        end
    end

    if q then
        -- If a previous craft finished without SUCCEEDED firing before START, keep count monotonic
        if not q.inGrace and q.currentStart and startSec > q.currentStart + 0.05 then
            q.completed = math.min(q.total - 1, q.completed + 1)
        end
        q.inGrace = false
        q.graceUntil = nil
        q.currentStart = startSec
        q.currentEnd = endSec
        q.singleDuration = duration
        q.current = math.min(q.total, q.completed + 1)

        -- Reconcile downward if the client explicitly reports fewer remaining repeats
        local apiRem = readRepeatCount()
        if apiRem and apiRem > 0 and apiRem < (q.total - q.completed) then
            q.total = q.completed + apiRem
            q.current = math.min(q.total, q.completed + 1)
        end

        q.totalDuration = q.total * q.singleDuration
        local remainingAfterThis = math.max(0, q.total - q.current)
        q.liveEnd = endSec + (remainingAfterThis * q.singleDuration)
        return q
    end

    -- 2. Promote an armed pending queue
    local p = self.pending
    if p then
        self.pending = nil
        if (t - p.armedAt) <= ARM_TIMEOUT and matchesRecipe(p.recipeKey, p.spellID, spellName, spellID) then
            local safeSpell = ns.SafeString(spellName) or p.recipeName or "Crafting"
            local total = p.total
            local apiRem = readRepeatCount()
            if apiRem and apiRem > 1 and apiRem < total then
                total = apiRem
            end
            self.queue = {
                total = total,
                completed = 0,
                current = 1,
                spellName = safeSpell,
                spellKey = normalizeName(safeSpell) or p.recipeKey,
                spellID = (not ns.IsSecret(spellID) and type(spellID) == "number") and spellID or p.spellID,
                singleDuration = duration,
                totalDuration = total * duration,
                currentStart = startSec,
                currentEnd = endSec,
                liveEnd = endSec + ((total - 1) * duration),
                inGrace = false,
                graceUntil = nil,
            }
            return self.queue
        end
    end

    return nil
end

function Crafting:OnCastDelayed(startSec, endSec)
    local q = self.queue
    if not q or q.inGrace then return end
    if type(startSec) ~= "number" or type(endSec) ~= "number" then return end
    q.currentStart = startSec
    q.currentEnd = endSec
    local remainingAfterThis = math.max(0, q.total - q.current)
    q.liveEnd = endSec + (remainingAfterThis * q.singleDuration)
end

-- Returns true if the queue is continuing (staying in grace window), false if finished or inactive.
function Crafting:OnCastSucceeded(spellName, spellID, now)
    local q = self.queue
    if not q then return false end
    if not matchesRecipe(q.spellKey, q.spellID, spellName, spellID) then
        return false
    end
    q.completed = math.min(q.total, q.completed + 1)
    if q.completed >= q.total then
        self.queue = nil
        return false
    end
    local t = nowTime(now)
    q.inGrace = true
    q.graceUntil = t + GRACE_WINDOW
    q.graceRemaining = math.max(0, (q.total - q.completed) * q.singleDuration)
    return true
end

function Crafting:OnCastAborted()
    if self.queue or self.pending then
        self.queue = nil
        self.pending = nil
        return true
    end
    return false
end

function Crafting:Snapshot(now)
    local q = self.queue
    if not q then return nil end
    local t = nowTime(now)
    if q.inGrace then
        if q.graceUntil and t > q.graceUntil then
            self.queue = nil
            return nil
        end
        local rem = q.graceRemaining or math.max(0, (q.total - q.completed) * q.singleDuration)
        local tot = q.totalDuration
        local elapsed = math.max(0, tot - rem)
        return {
            active = true,
            inGrace = true,
            spellName = q.spellName,
            completed = q.completed,
            current = math.min(q.total, q.completed + 1),
            total = q.total,
            remaining = rem,
            totalDuration = tot,
            elapsed = elapsed,
            progress = tot > 0 and math.max(0, math.min(1, elapsed / tot)) or 0,
            singleRemaining = 0,
            singleDuration = q.singleDuration,
        }
    end

    local rem = math.max(0, q.liveEnd - t)
    local tot = q.totalDuration
    if rem > tot then rem = tot end
    local elapsed = math.max(0, tot - rem)
    local singleRem = math.max(0, q.currentEnd - t)
    return {
        active = true,
        inGrace = false,
        spellName = q.spellName,
        completed = q.completed,
        current = q.current,
        total = q.total,
        remaining = rem,
        totalDuration = tot,
        elapsed = elapsed,
        progress = tot > 0 and math.max(0, math.min(1, elapsed / tot)) or 0,
        singleRemaining = singleRem,
        singleDuration = q.singleDuration,
    }
end

function Crafting:InstallHooks()
    if self._hooked then return end
    self._hooked = true

    if hooksecurefunc then
        if C_TradeSkillUI and C_TradeSkillUI.CraftRecipe then
            pcall(hooksecurefunc, C_TradeSkillUI, "CraftRecipe", function(recipeID, numCasts)
                if not ns.Enabled("castbar") then return end
                local count = tonumber(numCasts) or 1
                if count > 1 then
                    Crafting:Arm(count, readRecipeNameModern(recipeID), recipeID)
                else
                    Crafting.pending = nil
                end
            end)
        end
        if C_TradeSkillUI and C_TradeSkillUI.StopRecipeRepeat then
            pcall(hooksecurefunc, C_TradeSkillUI, "StopRecipeRepeat", function()
                Crafting:Cancel()
            end)
        end
        if DoTradeSkill then
            pcall(hooksecurefunc, "DoTradeSkill", function(index, repeatCount)
                if not ns.Enabled("castbar") then return end
                local count = tonumber(repeatCount) or 1
                if count > 1 then
                    Crafting:Arm(count, readRecipeNameClassic(index), nil)
                else
                    Crafting.pending = nil
                end
            end)
        end
        if StopTradeSkillRepeat then
            pcall(hooksecurefunc, "StopTradeSkillRepeat", function()
                Crafting:Cancel()
            end)
        end
    end
end
