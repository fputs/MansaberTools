local ns = MansaberTools

local FilterEngine = {
    _astCache = {},
}
ns.FilterEngine = FilterEngine

local RAID_ICON_WORDS = {
    "{rt1}", "{rt2}", "{rt3}", "{rt4}", "{rt5}", "{rt6}", "{rt7}", "{rt8}",
    "{star}", "{circle}", "{diamond}", "{triangle}", "{moon}", "{square}", "{cross}", "{skull}",
}

local function EscapeLuaPattern(s)
    return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

function FilterEngine.CountRaidIcons(rawMsg)
    if not rawMsg or rawMsg == "" then
        return 0
    end
    local lower = string.lower(rawMsg)
    local count = 0
    for _, token in ipairs(RAID_ICON_WORDS) do
        local start = 1
        while true do
            local s, e = lower:find(token, start, true)
            if not s then
                break
            end
            count = count + 1
            start = e + 1
        end
    end
    -- Also count inline raid targeting texture icons |TInterface\TargetingFrame\UI-RaidTargetingIcon_N:...|t
    for _ in lower:gmatch("|tinterface\\targetingframe\\ui%-raidtargetingicon_%d") do
        count = count + 1
    end
    return count
end

function FilterEngine.ComputeCapsPercent(strippedText)
    if not strippedText or strippedText == "" then
        return 0, 0
    end
    local upper = 0
    local alpha = 0
    for ch in strippedText:gmatch("%a") do
        alpha = alpha + 1
        if ch:match("%u") then
            upper = upper + 1
        end
    end
    if alpha == 0 then
        return 0, 0
    end
    return math.floor((upper / alpha) * 100 + 0.5), alpha
end

function FilterEngine:BuildContext(rawMsg, channelName)
    local raw = ns.SafeString(rawMsg) or ""
    local stripped = ns.StripFormatting(raw)
    return {
        raw = raw,
        text = stripped,
        lower = string.lower(stripped),
        channel = string.lower(ns.SafeString(channelName) or ""),
    }
end

-- === Tokenizer & Recursive-Descent Parser ===

local VALID_PREDICATES = {
    word = true,
    contains = true,
    pattern = true,
    icon = true,
    link = true,
    caps = true,
    len = true,
    channel = true,
}

-- string.find on an empty subject never examines the suffix after a
-- nonmatching literal. Check the entire predicate, including escapes and
-- captures, while locating its closing bracket.
local function ReadPredicateValue(expr, start, pattern)
    local i, depth, captures = start, 0, 0
    local open, closed = {}, {}
    local parts, literalStart = {}, start
    while i <= #expr do
        local c = expr:sub(i, i)
        if pattern and c == "%" then
            i = i + 1
            local code = expr:sub(i, i)
            if depth == 0 then
                if code == "b" then
                    i = i + 2 -- two literal delimiters
                elseif code == "f" and expr:sub(i + 1, i + 1) ~= "[" then
                    return nil, "Invalid Lua frontier pattern"
                elseif code:match("%d") and not closed[tonumber(code)] then
                    return nil, "Invalid Lua capture reference"
                end
            end
        elseif c == "[" and (not pattern or depth == 0) then
            depth = depth + 1
            if pattern then
                if expr:sub(i + 1, i + 1) == "^" then i = i + 1 end
                if expr:sub(i + 1, i + 1) == "]" then i = i + 1 end
            end
        elseif c == "]" then
            if depth == 0 then
                if #open > 0 then return nil, "Unclosed Lua capture" end
                parts[#parts + 1] = expr:sub(literalStart, i - 1)
                return i, table.concat(parts)
            end
            depth = depth - 1
        elseif pattern and depth == 0 then
            if c == "(" then
                captures = captures + 1
                if captures > 32 then return nil, "Too many Lua captures" end
                open[#open + 1] = captures
            elseif c == ")" then
                if #open == 0 then return nil, "Unexpected ')' in Lua pattern" end
                closed[table.remove(open)] = true
            elseif c:match("[a-zA-Z]") then
                -- Keep ordinary literals case-insensitive without rewriting
                -- Lua escapes (%D, %u), bracket sets, or balanced delimiters.
                parts[#parts + 1] = expr:sub(literalStart, i - 1)
                parts[#parts + 1] = "[" .. c:lower() .. c:upper() .. "]"
                literalStart = i + 1
            end
        end
        i = i + 1
    end
    return nil, "Unclosed predicate or incomplete Lua escape"
end

local function Tokenize(expr)
    local tokens = {}
    local i = 1
    local len = #expr

    while i <= len do
        local ch = expr:sub(i, i)
        if ch:match("%s") then
            i = i + 1
        elseif ch == "(" then
            table.insert(tokens, { kind = "LPAREN" })
            i = i + 1
        elseif ch == ")" then
            table.insert(tokens, { kind = "RPAREN" })
            i = i + 1
        elseif ch == "[" then
            local eq = expr:find("=", i + 1, true)
            if not eq then return nil, "Predicate must use [tag=value] format" end
            local tag = string.lower(strtrim(expr:sub(i + 1, eq - 1)))
            local last, val = ReadPredicateValue(expr, eq + 1, tag == "pattern")
            if not last then return nil, val end
            if not VALID_PREDICATES[tag] then
                return nil, "Unknown predicate tag: [" .. tag .. "=...]"
            end
            if val == "" then
                return nil, "Empty value for predicate [" .. tag .. "=]"
            end
            if tag == "icon" or tag == "caps" or tag == "len" then
                local num = tonumber(val)
                if not num or num < 0 then
                    return nil, "Predicate [" .. tag .. "=] requires a non-negative number"
                end
                val = num
            elseif tag ~= "pattern" then
                val = string.lower(val)
            end
            table.insert(tokens, { kind = "PRED", tag = tag, val = val })
            i = last + 1
        else
            local s, e = expr:find("^[%a]+", i)
            if not s then
                return nil, "Unexpected character '" .. ch .. "' at position " .. tostring(i)
            end
            local kw = string.lower(expr:sub(s, e))
            if kw == "and" then
                table.insert(tokens, { kind = "AND" })
            elseif kw == "or" then
                table.insert(tokens, { kind = "OR" })
            elseif kw == "not" then
                table.insert(tokens, { kind = "NOT" })
            else
                return nil, "Unexpected token '" .. expr:sub(s, e) .. "' (wrap text in [word=...] or [contains=...])"
            end
            i = e + 1
        end
    end

    if #tokens == 0 then
        return nil, "Filter expression is empty"
    end
    return tokens, nil
end

local function ParseTokens(tokens)
    local pos = 1
    local function peek() return tokens[pos] end
    local function consume()
        local t = tokens[pos]
        pos = pos + 1
        return t
    end

    local parseOr

    local function parsePrimary()
        local t = peek()
        if not t then
            return nil, "Unexpected end of expression"
        end
        if t.kind == "LPAREN" then
            consume()
            local node, err = parseOr()
            if not node then
                return nil, err
            end
            local close = peek()
            if not close or close.kind ~= "RPAREN" then
                return nil, "Missing closing ')'"
            end
            consume()
            return node, nil
        elseif t.kind == "PRED" then
            consume()
            local predNode = { op = "PRED", tag = t.tag, val = t.val }
            if t.tag == "word" then
                predNode.wordPat = "%f[%w]" .. EscapeLuaPattern(t.val) .. "%f[%W]"
            end
            return predNode, nil
        else
            return nil, "Expected predicate or '(' near " .. tostring(t.kind)
        end
    end

    local function parseNot()
        local t = peek()
        if t and t.kind == "NOT" then
            consume()
            local child, err = parseNot()
            if not child then
                return nil, err
            end
            return { op = "NOT", child = child }, nil
        end
        return parsePrimary()
    end

    local function parseAnd()
        local left, err = parseNot()
        if not left then
            return nil, err
        end
        while peek() and peek().kind == "AND" do
            consume()
            local right, rerr = parseNot()
            if not right then
                return nil, rerr
            end
            left = { op = "AND", left = left, right = right }
        end
        return left, nil
    end

    parseOr = function()
        local left, err = parseAnd()
        if not left then
            return nil, err
        end
        while peek() and peek().kind == "OR" do
            consume()
            local right, rerr = parseAnd()
            if not right then
                return nil, rerr
            end
            left = { op = "OR", left = left, right = right }
        end
        return left, nil
    end

    local ast, err = parseOr()
    if not ast then
        return nil, err
    end
    if pos <= #tokens then
        return nil, "Unexpected trailing token: " .. tostring(tokens[pos].kind)
    end
    return ast, nil
end

function FilterEngine:Compile(expr)
    if type(expr) ~= "string" then
        return nil, "Expression must be a string"
    end
    local cached = self._astCache[expr]
    if cached then
        return cached.ast, cached.err
    end
    local tokens, err = Tokenize(expr)
    if not tokens then
        self._astCache[expr] = { ast = nil, err = err }
        return nil, err
    end
    local ast, perr = ParseTokens(tokens)
    self._astCache[expr] = { ast = ast, err = perr }
    return ast, perr
end

function FilterEngine:ValidateExpression(expr)
    local ast, err = self:Compile(expr)
    return ast ~= nil, err
end

local function EvalNode(node, ctx)
    local op = node.op
    if op == "AND" then
        return EvalNode(node.left, ctx) and EvalNode(node.right, ctx)
    elseif op == "OR" then
        return EvalNode(node.left, ctx) or EvalNode(node.right, ctx)
    elseif op == "NOT" then
        return not EvalNode(node.child, ctx)
    elseif op == "PRED" then
        local tag = node.tag
        local val = node.val
        if tag == "contains" then
            return ctx.lower:find(val, 1, true) ~= nil
        elseif tag == "word" then
            return ctx.lower:find(node.wordPat) ~= nil
        elseif tag == "pattern" then
            return ctx.text:find(val) ~= nil
        elseif tag == "icon" then
            if ctx._iconCount == nil then
                ctx._iconCount = FilterEngine.CountRaidIcons(ctx.raw)
            end
            return ctx._iconCount >= val
        elseif tag == "caps" then
            if ctx._capsPct == nil then
                ctx._capsPct, ctx._alphaCount = FilterEngine.ComputeCapsPercent(ctx.text)
            end
            return ctx._alphaCount >= 12 and ctx._capsPct >= val
        elseif tag == "len" then
            return #ctx.text >= val
        elseif tag == "link" then
            if val == "any" then
                return ctx.raw:find("|H[^:]+:") ~= nil
            end
            return string.lower(ctx.raw):find("|h" .. val .. ":", 1, true) ~= nil
        elseif tag == "channel" then
            return ctx.channel:find(val, 1, true) ~= nil
        end
    end
    return false
end

function FilterEngine:Evaluate(expr, ctxOrRawMsg, channelName)
    local ast, err = self:Compile(expr)
    if not ast then
        return false, err
    end
    local ctx = type(ctxOrRawMsg) == "table" and ctxOrRawMsg or self:BuildContext(ctxOrRawMsg, channelName)
    -- A runtime pattern error must fail the whole rule, even under "not".
    local ok, result = pcall(EvalNode, ast, ctx)
    if not ok then return false, result end
    return result, nil
end

-- === Built-In Default Spam Filters ===

function FilterEngine:CreateDefaultSpamFilters()
    return {
        {
            id = "gold_sellers",
            name = "Gold Sellers & RMT Websites",
            expr = "([word=gold] or [contains=cheap] or [contains=fast delivery] or [contains=24/7]) and ([contains=.com] or [contains=.net] or [contains=.org] or [contains=www.] or [contains=usd] or [contains=paypal] or [contains=g2g])",
            enabled = true,
            builtin = true,
            hits = 0,
            action = "filter",
        },
        {
            id = "boost_carry",
            name = "Boost / Carry / Paid Run Spam",
            expr = "([word=wts] or [word=selling] or [word=sell]) and ([word=boost] or [word=boosts] or [word=carry] or [word=carries] or [word=afk] or [word=powerlevel] or [word=powerleveling] or [contains=vip run])",
            enabled = true,
            builtin = true,
            hits = 0,
            action = "filter",
        },
        {
            id = "excessive_icons",
            name = "Excessive Raid Icons (5+)",
            expr = "[icon=5]",
            enabled = true,
            builtin = true,
            hits = 0,
            action = "filter",
        },
        {
            id = "caps_wall",
            name = "ALL-CAPS Shout Wall (80%+, 40+ chars)",
            expr = "[caps=80] and [len=40]",
            enabled = false,
            builtin = true,
            hits = 0,
            action = "filter",
        },
        {
            id = "thunderfury_meme",
            name = "Thunderfury / Anal Meme Spam",
            expr = "[contains=thunderfury, blessed blade] or ([word=anal] and [link=any])",
            enabled = false,
            builtin = true,
            hits = 0,
            action = "filter",
        },
    }
end

function FilterEngine:ResetDefaultSpamFilters()
    if not ns.ignore then
        return
    end
    -- Preserve user custom filters while replacing built-in entries cleanly
    local customs = {}
    if type(ns.ignore.spamFilters) == "table" then
        for _, f in ipairs(ns.ignore.spamFilters) do
            if not f.builtin then
                table.insert(customs, f)
            end
        end
    end
    local fresh = self:CreateDefaultSpamFilters()
    for _, c in ipairs(customs) do
        table.insert(fresh, c)
    end
    ns.ignore.spamFilters = fresh
    ns:Emit("FILTERS_CHANGED")
end

function FilterEngine:AddSpamFilter(name, expr, action)
    if not ns.ignore then
        return false, "DB not ready"
    end
    local ok, err = self:ValidateExpression(expr)
    if not ok then
        return false, err
    end
    if type(ns.ignore.spamFilters) ~= "table" then
        ns.ignore.spamFilters = self:CreateDefaultSpamFilters()
    end
    local id = "custom_" .. tostring(time()) .. "_" .. tostring(#ns.ignore.spamFilters + 1)
    local item = {
        id = id,
        name = strtrim(name or "Custom Filter"),
        expr = strtrim(expr),
        enabled = true,
        builtin = false,
        hits = 0,
        action = (action == "ignore_player") and "ignore_player" or "filter",
    }
    table.insert(ns.ignore.spamFilters, item)
    ns:Emit("FILTERS_CHANGED")
    return true, item
end

function FilterEngine:AddRecruitRule(name, expr)
    if not ns.ignore then
        return false, "DB not ready"
    end
    local ok, err = self:ValidateExpression(expr)
    if not ok then
        return false, err
    end
    if type(ns.ignore.recruitRules) ~= "table" then
        ns.ignore.recruitRules = {}
    end
    local id = "rrule_" .. tostring(time()) .. "_" .. tostring(#ns.ignore.recruitRules + 1)
    local item = {
        id = id,
        name = strtrim(name or "Guild Rule"),
        expr = strtrim(expr),
        enabled = true,
        hits = 0,
    }
    table.insert(ns.ignore.recruitRules, item)
    ns:Emit("FILTERS_CHANGED")
    return true, item
end

function FilterEngine:MatchSpamFilters(ctx)
    if not ns.ignore or not ns.ignore.settings.enableSpamFilters or type(ns.ignore.spamFilters) ~= "table" then
        return nil
    end
    for _, filter in ipairs(ns.ignore.spamFilters) do
        if filter.enabled and filter.expr and filter.expr ~= "" then
            if self:Evaluate(filter.expr, ctx) then
                if not ctx.preview then filter.hits = (filter.hits or 0) + 1 end
                return filter
            end
        end
    end
    return nil
end

function FilterEngine:MatchRecruitRules(ctx)
    if not ns.ignore or type(ns.ignore.recruitRules) ~= "table" then
        return nil
    end
    for _, rule in ipairs(ns.ignore.recruitRules) do
        if rule.enabled and rule.expr and rule.expr ~= "" then
            if self:Evaluate(rule.expr, ctx) then
                if not ctx.preview then rule.hits = (rule.hits or 0) + 1 end
                return rule
            end
        end
    end
    return nil
end
