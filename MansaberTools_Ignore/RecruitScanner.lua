local ns = MansaberTools

local RecruitScanner = {
    -- In-memory flood tracking: guildKey -> { { ts = number, sender = string }, ... }
    _floodHistory = {},
    MAX_AUDIT_ENTRIES = 200,
}
ns.RecruitScanner = RecruitScanner

-- Non-guild bracketed tags to ignore when scanning [Bracket] names
local IGNORED_BRACKET_TAGS = {
    eu = true, na = true, us = true, oce = true, latam = true, br = true,
    en = true, es = true, pt = true, fr = true, de = true, ru = true, pl = true, it = true, tr = true,
    h = true, a = true, horde = true, alliance = true,
    pve = true, pvp = true, rp = true, rppvp = true, hc = true, hardcore = true,
    lfm = true, lfg = true, wts = true, wtb = true, wtt = true,
    tank = true, heal = true, healer = true, dps = true,
    mc = true, bwl = true, aq = true, aq20 = true, aq40 = true, zg = true, naxx = true, ony = true,
}

-- Multi-lingual guild recruitment signal patterns (evaluated on lowercased hyperlink-stripped text)
local RECRUIT_SIGNALS = {
    -- English
    "recruit", "guild", "raiding", "raid team", "raid night", "raid time", "raid day",
    "raid schedule", "core spot", "core roster", "progression", "semi%-?hardcore",
    "leveling guild", "social guild", "casual guild", "all classes", "all levels",
    "everyone welcome", "whisper for inv", "pst for inv", "apply on discord",
    -- Spanish
    "hermandad", "reclut", "raideo", "raidear", "habla hispana", "horario",
    -- Portuguese
    "guilda", "irmandade", "recrut", "horario de brasilia",
    -- French
    "guilde", "recrute", "recrutement", "soirs de raid", "francophone",
    -- German
    "gilde", "sucht", "suchen", "rekrut", "raidtage", "raidzeiten", "verstaerkung", "verstarkung",
    -- Polish
    "gildia", "rekrutuje", "rekrutacja", "szukamy",
    -- Italian
    "gilda", "cerchiamo",
    -- Turkish
    "lonca", "ariyoruz", "alim",
    -- Lua's lower() only folds ASCII. Include common non-Latin case variants.
    "гильд", "Гильд", "ГИЛЬД", "набор", "Набор", "НАБОР", "статик", "Статик",
    "نقابة", "تجنيد", "تبحث عن لاعبين",
    "גילדה", "מגייסת", "מגייסים",
    "συντεχνία", "Συντεχνία", "ΣΥΝΤΕΧΝΙΑ", "αναζητά παίκτες",
    "กิลด์", "รับสมัคร",
    -- CJK ("公会", "公會", "招募", "招人", "길드", "모집")
    "\229\133\172\228\188\154", "\229\133\172\230\156\131", "\230\139\155\229\139\159", "\230\139\155\228\186\186",
    "\234\184\184\235\147\156", "\235\170\168\236\167\145",
}

local PRESET_PATTERNS = {
    gdkpBoost = {
        "%f[%w]gdkp%f[%W]",
        "gold%s*bid",
        "paid%s+carry",
        "paid%s+boost",
        "boost%s+guild",
        "carry%s+guild",
        "%f[%w]wts%f[%W].-%f[%w]raid%f[%W]",
        "%f[%w]wts%f[%W].-%f[%w]carry%f[%W]",
        "%f[%w]wts%f[%W].-%f[%w]boost%f[%W]",
        "buying%s+and%s+selling%s+runs",
    },
    massInvite = {
        "everyone%s+welcome",
        "all%s+levels%s+welcome",
        "all%s+levels%s+and%s+classes",
        "no%s+requirements",
        "no%s+reqs",
        "mass%s+invite",
        "auto%s*invite",
        "invite%s+anyone",
        "1000%+?%s*members",
        "500%+?%s*members",
        "social%s*/%s*leveling",
        "leveling%s*/%s*social",
    },
    discordUrl = {
        "discord%.gg/",
        "discord%.com/invite",
        "https?://",
        "www%.",
        "[%w%-]+%.com%f[%W]",
        "[%w%-]+%.org%f[%W]",
        "[%w%-]+%.net%f[%W]",
    },
}

local function GetConfig()
    return ns.ignore and ns.ignore.settings and ns.ignore.settings.recruitScanner or nil
end

function RecruitScanner:IsMonitoredChannel(event, channelBaseName)
    local cfg = GetConfig()
    if not cfg or not cfg.enabled then
        return false
    end
    local ch = cfg.channels or {}
    if event == "CHAT_MSG_YELL" then
        return ch.yell == true
    end
    if event ~= "CHAT_MSG_CHANNEL" then
        return false
    end
    local base = string.lower(ns.SafeString(channelBaseName) or "")
    if base == "" then
        return false
    end
    if base:find("services", 1, true) then
        return ch.services == true
    end
    if base:find("^general") then
        return ch.general == true
    end
    if base:find("^trade") then
        return ch.trade == true
    end
    if base:find("lookingforgroup", 1, true) or base:find("^lfg") then
        return ch.lfg == true
    end
    return false
end

local function StripNonGuildLinks(rawMsg)
    local s = ns.SafeString(rawMsg) or ""
    -- Remove hyperlinks completely so [Item Link] is never mistaken for [Guild Name]
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("|H.-|h.-|h", " ")
    s = s:gsub("|T.-|t", " "):gsub("|A.-|a", " ")
    return s
end

local function IsValidGuildCandidate(candidate)
    if not candidate then
        return false
    end
    local clean = strtrim(candidate):gsub("%s+", " ")
    local len = #clean
    if len < 2 or len > 48 then
        return false
    end
    -- Reject URLs, pure numbers, raid progress like "8/8" or "10/10 MC", or common short tags
    if clean:find("://", 1, true) or clean:find("^%d+/%d+") or clean:find("^%d+$") then
        return false
    end
    -- Must contain at least 2 letters (ASCII or UTF-8 multibyte)
    local letters = 0
    for _ in clean:gmatch("[%a\194-\244]") do
        letters = letters + 1
    end
    if letters < 2 then
        return false
    end
    local lower = string.lower(clean)
    if IGNORED_BRACKET_TAGS[lower] then
        return false
    end
    return true, clean
end

function RecruitScanner:HasRecruitmentSignal(textNoLinks)
    if not textNoLinks or textNoLinks == "" then
        return false
    end
    -- A guild called <Some Guild> is not itself a recruitment signal.
    local lower = string.lower(textNoLinks):gsub("<[^<>]+>", ""):gsub("«.-»", ""):gsub("%[[^%[%]]+%]", "")
    for _, pat in ipairs(RECRUIT_SIGNALS) do
        if lower:find(pat) then
            return true
        end
    end
    return false
end

-- Extract guild name from a clubFinder hyperlink if present in rawMsg
function RecruitScanner:ExtractClubFinderGuild(rawMsg)
    local raw = ns.SafeString(rawMsg)
    if not raw or raw == "" then
        return nil
    end
    -- Case-insensitive match on |HclubFinder:...|h[Guild: Name]|h
    local linkText = raw:match("|H[cC][lL][uU][bB][fF][iI][nN][dD][eE][rR]:[^|]+|h%[(.-)%]|h")
    if not linkText then
        return nil
    end
    -- Strip optional "Guild: " / localized "Hermandad: " prefix
    local stripped = linkText:gsub("^[^:]+:%s*", "")
    local ok, clean = IsValidGuildCandidate(stripped)
    return ok and clean or nil
end

-- Extract guild name from a recruitment post.
-- Returns: guildName (string | nil), extractionMethod ("clubFinder" | "bracket" | nil)
function RecruitScanner:ExtractRecruitmentGuild(rawMsg)
    local cfGuild = self:ExtractClubFinderGuild(rawMsg)
    if cfGuild then
        return cfGuild, "clubFinder"
    end

    local noLinks = StripNonGuildLinks(rawMsg)
    if not self:HasRecruitmentSignal(noLinks) then
        return nil, nil
    end

    -- Priority 1: <<Guild Name>>
    for cand in noLinks:gmatch("<<([^<>]+)>>") do
        local ok, clean = IsValidGuildCandidate(cand)
        if ok then
            return clean, "bracket"
        end
    end
    -- Priority 2: <Guild Name>
    for cand in noLinks:gmatch("<([^<>]+)>") do
        local ok, clean = IsValidGuildCandidate(cand)
        if ok then
            return clean, "bracket"
        end
    end
    -- Priority 3: «Guild Name»
    for cand in noLinks:gmatch("«(.-)»") do
        local ok, clean = IsValidGuildCandidate(cand)
        if ok then
            return clean, "bracket"
        end
    end
    -- Priority 4: [Guild Name] (after stripping WoW item/spell links)
    for cand in noLinks:gmatch("%[([^%[%]]+)%]") do
        local ok, clean = IsValidGuildCandidate(cand)
        if ok then
            return clean, "bracket"
        end
    end

    return nil, nil
end

-- Checks if rawMsg mentions any ALREADY-IGNORED guild via clubFinder link or bracketed tag.
-- Used across all channels to catch brand-new uncached alt recruiters immediately.
function RecruitScanner:FindMentionedIgnoredGuild(rawMsg, preview)
    if not ns.IgnoreDB then
        return nil, nil
    end
    local cfGuild = self:ExtractClubFinderGuild(rawMsg)
    if cfGuild then
        local ignored, rec = ns.IgnoreDB:IsGuildIgnored(cfGuild, preview)
        if ignored then
            return cfGuild, rec, true
        end
    end
    local noLinks = StripNonGuildLinks(rawMsg)
    local patterns = { "<<([^<>]+)>>", "<([^<>]+)>", "«(.-)»", "%[([^%[%]]+)%]" }
    for _, pat in ipairs(patterns) do
        for cand in noLinks:gmatch(pat) do
            local ignored, rec = ns.IgnoreDB:IsGuildIgnored(cand, preview)
            if ignored then
                local ad = self:HasRecruitmentSignal(noLinks) or noLinks:lower():find("%f[%w]lfm%f[%W]") ~= nil
                return rec.name, rec, ad
            end
        end
    end
    return nil, nil
end

-- === Preset & Flood Evaluators ===

local function MatchAnyPattern(lowerText, list)
    for _, pat in ipairs(list) do
        if lowerText:find(pat) then
            return pat
        end
    end
    return nil
end

local function EvaluatePresets(rawMsg, strippedText, cfg)
    local presets = cfg.presets or {}
    local lower = string.lower(strippedText)

    if presets.gdkpBoost then
        if MatchAnyPattern(lower, PRESET_PATTERNS.gdkpBoost) then
            return "preset_gdkp", "Preset: GDKP / Boost / Carry"
        end
    end
    if presets.massInvite then
        if MatchAnyPattern(lower, PRESET_PATTERNS.massInvite) then
            return "preset_mass", "Preset: Mass-Invite / Social Spam"
        end
    end
    if presets.discordUrl then
        if MatchAnyPattern(lower, PRESET_PATTERNS.discordUrl) then
            return "preset_url", "Preset: Discord / External URL"
        end
    end
    if presets.formattingSpam and ns.FilterEngine then
        local fmt = cfg.formatting or {}
        local capsPct, alphaCount = ns.FilterEngine.ComputeCapsPercent(strippedText)
        local minAlpha = fmt.capsMinAlpha or 20
        local maxCaps = fmt.capsPercent or 65
        if alphaCount >= minAlpha and capsPct >= maxCaps then
            return "preset_format", string.format("Preset: Excessive Caps (%d%%)", capsPct)
        end
        local icons = ns.FilterEngine.CountRaidIcons(rawMsg)
        local maxIcons = fmt.maxRaidIcons or 4
        if icons >= maxIcons then
            return "preset_format", string.format("Preset: Raid Icon Spam (%d icons)", icons)
        end
        local wallLen = fmt.punctWallLen or 5
        local wallPat = "[!?*=~%-]" .. string.rep("[!?*=~%-]", math.max(0, wallLen - 1))
        if strippedText:find(wallPat) then
            return "preset_format", "Preset: Repeated Symbol Wall"
        end
    end

    return nil, nil
end

local function FloodWindows(flood)
    return math.max(30, (flood.windowMinutes or 5) * 60),
        math.max(30, (flood.altWindowMinutes or 10) * 60)
end

local function RecentPosts(bucket, cutoff)
    local recent = {}
    for _, post in ipairs(bucket or {}) do
        if post.ts >= cutoff then recent[#recent + 1] = post end
    end
    return recent
end

function RecruitScanner:PruneFloodHistory()
    local cfg = GetConfig()
    if not cfg or not cfg.flood.enabled then
        wipe(self._floodHistory)
        return
    end
    local cutoff = time() - math.max(FloodWindows(cfg.flood))
    for key, bucket in pairs(self._floodHistory) do
        local recent = RecentPosts(bucket, cutoff)
        self._floodHistory[key] = #recent > 0 and recent or nil
    end
end

ns:On("ADDON_READY", function()
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(60, function() RecruitScanner:PruneFloodHistory() end)
    end
end)

function RecruitScanner:TrackAndCheckFlood(guildKey, senderKey, cfg, preview)
    local flood = cfg.flood
    if not flood or not flood.enabled then
        return false, nil
    end

    local now = time()
    local postWinSec, altWinSec = FloodWindows(flood)
    local bucket = RecentPosts(self._floodHistory[guildKey], now - math.max(postWinSec, altWinSec))
    bucket[#bucket + 1] = { ts = now, sender = senderKey or "unknown" }
    if not preview then self._floodHistory[guildKey] = bucket end

    local postsInWin, altCount, altsSeen = 0, 0, {}
    for _, item in ipairs(bucket) do
        local age = now - item.ts
        if age <= postWinSec then postsInWin = postsInWin + 1 end
        if age <= altWinSec and not altsSeen[item.sender] then
            altsSeen[item.sender] = true
            altCount = altCount + 1
        end
    end

    local maxPosts = flood.maxPosts or 3
    if maxPosts > 0 and postsInWin >= maxPosts then
        return true, string.format("Flood: %d posts in %dm", postsInWin, flood.windowMinutes or 5)
    end
    local maxAlts = flood.maxAlts or 2
    if maxAlts > 0 and altCount >= maxAlts then
        return true, string.format("Multi-Recruiter: %d alts in %dm", altCount, flood.altWindowMinutes or 10)
    end
    return false, nil
end

-- === Audit Log & Review Queue ===

local function NextAuditId()
    local id = ns.ignore.nextAuditId
    ns.ignore.nextAuditId = id + 1
    return id
end

local function FindById(list, id)
    for i, entry in ipairs(list) do
        if entry.id == id then return entry, i end
    end
end

-- Pending reviews are never evicted by the history limit or Clear Log.
function RecruitScanner:RecordAuditEntry(entry)
    local db = ns.ignore
    if not db then return nil end
    local pending = entry.status == "queued"
    local list = pending and db.reviewQueue or db.auditLog
    if pending then
        for i, previous in ipairs(list) do
            if previous.guildKey == entry.guildKey then
                -- Keep the identity but replace the entire sample as a unit.
                entry.id = previous.id
                table.remove(list, i)
                break
            end
        end
    end
    entry.id = entry.id or NextAuditId()
    entry.ts = time()
    table.insert(list, 1, entry)
    if not pending then
        while #list > self.MAX_AUDIT_ENTRIES do table.remove(list) end
    end
    ns:Emit("AUDIT_LOG_CHANGED")
    return entry
end

function RecruitScanner:FindAuditEntry(entryId)
    if not ns.ignore then return nil end
    return FindById(ns.ignore.reviewQueue, entryId) or FindById(ns.ignore.auditLog, entryId)
end

-- Check the current decision, including re-adds under the same guild name.
function RecruitScanner:CanActOnEntry(entry)
    if not entry or not ns.ignore or not ns.IgnoreDB then return false end
    local rec = ns.IgnoreDB:GetGuildByKey(entry.guildKey, true)
    if entry.status == "queued" then
        return not rec and not ns.IgnoreDB:IsGuildWhitelisted(entry.guildName)
    end
    return entry.status == "ignored" and rec ~= nil and entry.id ~= nil and rec.auditId == entry.id
end

local function ApplyIgnore(entry)
    entry.id = entry.id or NextAuditId()
    return ns.IgnoreDB:AddGuild(entry.guildName, {
        source = entry.source or "auto_review",
        reason = entry.reason or "Review Approved",
        note = entry.detail or "",
        sampleMsg = entry.message,
        sampleSender = entry.sender,
        auditId = entry.id,
    })
end

local function FinishReview(index, status)
    local entry = table.remove(ns.ignore.reviewQueue, index)
    entry.status = status
    RecruitScanner:RecordAuditEntry(entry)
    return true
end

-- A manual action or a new automatic decision resolves a pending review
-- for that guild. An approval completes its own entry after AddGuild returns.
ns:On("IGNORE_DB_CHANGED", function(action, key, rec)
    if action ~= "guild_add" and action ~= "guild_whitelist" then return end
    for i, entry in ipairs(ns.ignore.reviewQueue) do
        if entry.guildKey == key then
            if action == "guild_whitelist" then
                FinishReview(i, "whitelisted")
            elseif rec.auditId ~= entry.id then
                FinishReview(i, "superseded")
            end
            return
        end
    end
end)

function RecruitScanner:ApproveQueuedEntry(entryId)
    if not ns.ignore then return false end
    local entry, index = FindById(ns.ignore.reviewQueue, entryId)
    if not self:CanActOnEntry(entry) or not ApplyIgnore(entry) then return false end
    return FinishReview(index, "ignored")
end

function RecruitScanner:UndoAuditEntry(entryId, alsoWhitelist)
    local entry = self:FindAuditEntry(entryId)
    if not self:CanActOnEntry(entry) then return false end
    if alsoWhitelist then
        if not ns.IgnoreDB:WhitelistGuild(entry.guildName, "Whitelisted via Audit Undo") then return false end
        entry.status = "whitelisted"
    elseif entry.status == "ignored" and ns.IgnoreDB:RemoveGuild(entry.guildName) then
        entry.status = "undone"
    else
        return false
    end
    self._floodHistory[entry.guildKey] = nil
    ns:Emit("AUDIT_LOG_CHANGED")
    return true
end

function RecruitScanner:DismissQueuedEntry(entryId)
    if not ns.ignore then return false end
    local entry, index = FindById(ns.ignore.reviewQueue, entryId)
    if not entry then return false end
    self._floodHistory[entry.guildKey] = nil
    return FinishReview(index, "dismissed")
end

function RecruitScanner:GetQueuedCount()
    return ns.ignore and #ns.ignore.reviewQueue or 0
end

function RecruitScanner:GetAuditLog(filterStatus)
    local out = {}
    if not ns.ignore then return out end
    local all = not filterStatus or filterStatus == "all"
    if all or filterStatus == "queued" then
        for _, e in ipairs(ns.ignore.reviewQueue) do out[#out + 1] = e end
    end
    if filterStatus ~= "queued" then
        for _, e in ipairs(ns.ignore.auditLog) do
            if all or e.status == filterStatus then out[#out + 1] = e end
        end
    end
    if all and #ns.ignore.reviewQueue > 0 then
        table.sort(out, function(a, b)
            if a.ts ~= b.ts then return a.ts > b.ts end
            return a.id > b.id
        end)
    end
    return out
end

function RecruitScanner:ClearAuditLog()
    if not ns.ignore then return end
    ns.ignore.auditLog = {}
    ns:Emit("AUDIT_LOG_CHANGED")
end

-- === Main Processing Entry Point ===

--[[
    Processes an incoming chat message from ChatFilter.
    Returns:
      shouldSuppress (bool),
      reason (string | nil),
      extractedGuild (string | nil)
]]
function RecruitScanner:ProcessMessage(event, rawMsg, sender, channelBaseName, ctx)
    local cfg = GetConfig()
    if not cfg or not cfg.enabled then
        return false, nil, nil
    end
    if not self:IsMonitoredChannel(event, channelBaseName) then
        return false, nil, nil
    end

    local guildName = self:ExtractRecruitmentGuild(rawMsg)
    if not guildName then
        return false, nil, nil
    end

    local gKey, gDisplay = ns.NormalizeGuildKey(guildName)
    if not gKey then
        return false, nil, nil
    end

    local preview = ctx and ctx.preview
    local senderName = ns.NormalizeName(sender) or "Unknown"
    local senderKey = ns.NormalizeKey(senderName)

    -- Attribute the recruiter to this guild in GuildCache immediately
    if not preview and ns.GuildCache and senderKey then
        ns.GuildCache:RecordGuildMember(senderName, gDisplay, "recruit_ad")
    end

    -- Protect own guild and whitelisted guilds from any auto-ignore
    if ns.IgnoreDB and ns.IgnoreDB:IsGuildWhitelisted(gDisplay) then
        return false, nil, gDisplay
    end

    -- Already ignored guild? Suppress immediately (even for a brand-new uncached alt!)
    if ns.IgnoreDB and ns.IgnoreDB:IsGuildIgnored(gDisplay, preview) then
        return true, "Ignored guild ad: <" .. gDisplay .. ">", gDisplay
    end

    local stripped = (ctx and ctx.text) or ns.StripFormatting(rawMsg)
    local matchSource, matchReason, matchDetail = nil, nil, nil

    -- 1. Language filter (Blocklist or Allowlist)
    if ns.Language and cfg.language and cfg.language.enabled then
        local det = ns.Language:Detect(stripped, gDisplay)
        local flagged, langCode, detail = ns.Language:ShouldFlag(det, cfg.language)
        if flagged then
            matchSource = "auto_lang"
            matchReason = "Lang: " .. tostring(langCode)
            matchDetail = detail
        end
    end

    -- 2. Custom Guild Recruitment Rules (boolean/regex expressions)
    if not matchSource and ns.FilterEngine then
        local evalCtx = ctx or ns.FilterEngine:BuildContext(rawMsg, channelBaseName)
        local matchedRule = ns.FilterEngine:MatchRecruitRules(evalCtx)
        if matchedRule then
            matchSource = "auto_regex"
            matchReason = "Rule: " .. (matchedRule.name or "Custom")
            matchDetail = "Matched rule: " .. tostring(matchedRule.expr)
        end
    end

    -- 3. Toggleable Preset Rules (GDKP/Boost, Mass-Invite, Discord/URL, Formatting)
    if not matchSource then
        local pSource, pReason = EvaluatePresets(rawMsg, stripped, cfg)
        if pSource then
            matchSource = pSource
            matchReason = pReason
            matchDetail = pReason
        end
    end

    -- 4. Flood & Multi-Recruiter Sliding Window
    if not matchSource then
        local flooded, fReason = self:TrackAndCheckFlood(gKey, senderKey, cfg, preview)
        if flooded then
            matchSource = "auto_flood"
            matchReason = fReason
            matchDetail = fReason
        end
    end

    if not matchSource then
        return false, nil, gDisplay
    end

    if preview then
        if cfg.mode == "review" then
            return cfg.suppressQueuedMessages == true, "Would queue <" .. gDisplay .. "> (" .. matchReason .. ")", gDisplay
        end
        return true, "Would ignore <" .. gDisplay .. "> (" .. matchReason .. ")", gDisplay
    end

    local entry = {
        guildName = gDisplay,
        guildKey = gKey,
        sender = senderName,
        channel = channelBaseName or event,
        message = stripped,
        source = matchSource,
        reason = matchReason,
        detail = matchDetail,
        status = cfg.mode == "review" and "queued" or "ignored",
    }
    if entry.status == "queued" then
        self:RecordAuditEntry(entry)
        return cfg.suppressQueuedMessages == true, "Queued guild <" .. gDisplay .. "> (" .. matchReason .. ")", gDisplay
    end
    if not ApplyIgnore(entry) then return false, nil, gDisplay end
    self:RecordAuditEntry(entry)
    if ns.ignore.settings.announceAutoGuildIgnore then
        ns.Print(string.format("Auto-ignored guild |cffff6b6b<%s>|r (%s) — /mansaber show scanner to undo.", gDisplay, tostring(matchReason)))
    end

    return true, "Auto-ignored guild <" .. gDisplay .. "> (" .. tostring(matchReason) .. ")", gDisplay
end
