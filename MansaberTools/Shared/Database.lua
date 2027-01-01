local _, ns = ...

local SUITE_VERSION = 5
local Database = {
    SUITE_VERSION = SUITE_VERSION,
    LEGACY_VERSION = 2,
}
ns.Database = Database

local VALID_POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local function ApplyDefaults(dst, src)
    for k, v in pairs(src) do
        assert(dst[k] == nil or type(dst[k]) == type(v))
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = {}
            end
            ApplyDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end
Database.ApplyDefaults = ApplyDefaults

-- Never mutate the live database or staged backups during validation.
local function Copy(v, depth)
    depth = depth or 0
    if type(v) ~= "table" then
        assert(type(v) == "boolean" or type(v) == "string" or
            (type(v) == "number" and math.abs(v) < math.huge))
        return v
    end
    assert(depth < 50)
    local t = {}
    for k, value in pairs(v) do
        assert(type(k) == "string" or type(k) == "number" or type(k) == "boolean")
        t[k] = Copy(value, depth + 1)
    end
    return t
end
Database.Copy = Copy

local function Keys(t)
    local list = {}
    for k in pairs(t) do
        assert(type(k) == "string")
        list[#list + 1] = k
    end
    table.sort(list)
    return list
end
Database.Keys = Keys

local function Normalized(db, kind, src, normalize, dst)
    dst = dst or {}
    for _, raw in ipairs(Keys(src)) do
        local key = assert(normalize(raw))
        local value = src[raw]
        if dst[key] ~= nil then
            table.insert(db.conflicts, { kind = kind, key = raw, value = value })
        else
            dst[key] = value
        end
    end
    return dst
end
Database.Normalized = Normalized

local function Array(t)
    local n = 0
    for k, entry in pairs(t) do
        assert(type(k) == "number" and k >= 1 and k % 1 == 0 and type(entry) == "table")
        n = n + 1
    end
    assert(n == #t)
    return t
end
Database.Array = Array

-- For a later import, fill untouched defaults but retain local decisions.
local function Merge(dst, src, defaults)
    for k, v in pairs(src) do
        local default = defaults and defaults[k]
        if dst[k] == nil or dst[k] == default then
            dst[k] = v
        elseif type(v) == "table" and type(dst[k]) == "table" then
            Merge(dst[k], v, default)
        end
    end
end
Database.Merge = Merge

local function inferred(source)
    return source == "recruit_ad" or source == "guild_mention"
end

local function MergeObservations(db, cache)
    for _, raw in ipairs(Keys(cache)) do
        local key = assert(ns.NormalizeKey(raw))
        local v = cache[raw]
        assert(type(v) == "table")
        local source = v.source or "legacy"
        if source ~= "mock_who" and source ~= "mock_cache" and source ~= "sim" then
            local e = db.observations[key] or { name = ns.NormalizeName(v.name or raw) }
            db.observations[key] = e
            local ts = v.updatedAt or 0
            local gts, zts = v.guildUpdatedAt or ts, v.zoneUpdatedAt or ts
            local better = inferred(e.source) and not inferred(source)
            assert(v.guild == nil or type(v.guild) == "string")
            local gkey, guild = ns.NormalizeGuildKey(v.guild)
            if (gkey or v.guild == "") and (not e.guildUpdatedAt or better or
                (inferred(e.source) == inferred(source) and gts > e.guildUpdatedAt)) then
                e.guildKey, e.guild = gkey, guild or ""
                e.source, e.guildUpdatedAt = source, gts
            end
            if v.zone and v.zone ~= "" and zts > (e.zoneUpdatedAt or -1) then
                e.zone, e.zoneUpdatedAt, e.zoneSource = v.zone, zts, v.zoneSource or source
            end
            e.fieldTimes = e.fieldTimes or {}
            for _, field in ipairs({ "fullName", "class", "classLocalized", "race", "guid", "level" }) do
                if v[field] and (not e[field] or ts > (e.fieldTimes[field] or e.lastSeen or 0)) then
                    e[field], e.fieldTimes[field] = v[field], ts
                end
            end
            e.lastSeen = math.max(e.lastSeen or 0, ts, zts, gts)
            e.updatedAt = e.guildUpdatedAt or e.lastSeen
        end
    end
end
Database.MergeObservations = MergeObservations

function Database.ValidatePosition(pos)
    assert(type(pos) == "table" and VALID_POINTS[pos.point] and VALID_POINTS[pos.relativePoint])
    assert(type(pos.x) == "number" and type(pos.y) == "number")
end

local function validateCore(db)
    for _, marker in pairs(db.imports) do
        assert(type(marker) == "table" and (marker.version == 1 or marker.version == 2)
            and type(marker.complete) == "boolean")
    end
    for _, note in pairs(db.playerNotes) do
        assert(type(note) == "string")
    end
    for key, rec in pairs(db.observations) do
        assert(type(key) == "string" and ns.NormalizeKey(key) == key and type(rec) == "table")
        if rec.fieldTimes ~= nil then
            for _, ts in pairs(rec.fieldTimes) do assert(type(ts) == "number") end
        end
        for _, k in ipairs({ "name", "fullName", "zone", "guild", "guildKey", "class", "classLocalized", "race", "guid", "source", "zoneSource", "sightingSource" }) do
            assert(rec[k] == nil or type(rec[k]) == "string")
        end
        for _, k in ipairs({ "guildUpdatedAt", "zoneUpdatedAt", "updatedAt", "lastSeen", "level", "sightingAt" }) do
            assert(rec[k] == nil or type(rec[k]) == "number")
        end
    end
    Database.ValidatePosition(db.ui.settings)
    assert(type(db.ui.minimap) == "table")
    assert(type(db.ui.minimap.hide) == "boolean")
    assert(type(db.ui.minimap.angle) == "number" and math.abs(db.ui.minimap.angle) < math.huge)
    if db.coreSettings ~= nil then
        assert(type(db.coreSettings) == "table")
        assert(db.coreSettings.showTooltips == nil or type(db.coreSettings.showTooltips) == "boolean")
        assert(db.coreSettings.druidManaBar == nil or type(db.coreSettings.druidManaBar) == "boolean")
        for _, k in ipairs({ "retentionTTL", "maxEntries", "guildTTL", "zoneTTL" }) do
            local v = db.coreSettings[k]
            assert(v == nil or (type(v) == "number" and v >= 1 and v < math.huge))
        end
    end
end

function ns.HydrateModule(db, spec)
    if spec.defaults then
        ApplyDefaults(db, spec.defaults)
    end
    if spec.validate then
        spec.validate(db)
    end
end

function ns.Import(saved, ignore, screener)
    local db = saved == nil and {} or Copy(saved, 0)
    assert(type(db) == "table")
    local version = db.dbVersion
    assert(version == nil or (type(version) == "number" and version % 1 == 0
        and version >= 1 and version <= SUITE_VERSION))

    ApplyDefaults(db, {
        modules = { ignore = true, lfg = true, marks = true, bags = true, fishing = true, castbar = true, swingtimer = false, vuhdeux = true },
        imports = {},
        conflicts = {},
        ui = {
            settings = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 },
            minimap = { hide = false, angle = 225 },
        },
        observations = {},
        playerNotes = {},
    })
    -- Migrate legacy per-LFG module flags seamlessly into the single `lfg` switch.
    if saved and type(saved.modules) == "table" and saved.modules.lfg == nil
        and (saved.modules.screener ~= nil or saved.modules.contacts ~= nil) then
        db.modules.lfg = (saved.modules.screener == true) or (saved.modules.contacts == true)
    end
    -- Migrate pre-rename `deuxdu` / `healframes` module switch and saved settings into `vuhdeux`.
    if saved and type(saved.modules) == "table" and saved.modules.vuhdeux == nil then
        if saved.modules.deuxdu ~= nil then
            db.modules.vuhdeux = saved.modules.deuxdu == true
        elseif saved.modules.healframes ~= nil then
            db.modules.vuhdeux = saved.modules.healframes == true
        end
    end
    if db.vuhdeux == nil then
        if type(db.deuxdu) == "table" then
            db.vuhdeux = db.deuxdu
            db.deuxdu = nil
        elseif type(db.healframes) == "table" then
            db.vuhdeux = db.healframes
            db.healframes = nil
        end
    end
    if type(db.ui) == "table" and db.ui.vuhdeux == nil then
        if type(db.ui.deuxdu) == "table" then
            db.ui.vuhdeux = db.ui.deuxdu
            db.ui.deuxdu = nil
        elseif type(db.ui.healframes) == "table" then
            db.ui.vuhdeux = db.ui.healframes
            db.ui.healframes = nil
        end
    end
    db.dbVersion = SUITE_VERSION

    if db.staged ~= nil then assert(type(db.staged) == "table") end
    local staged = db.staged or {}
    for k in pairs(staged) do assert(k == "ignore" or k == "screener") end
    if ignore ~= nil then staged.ignore = Copy(ignore, 0) end
    if screener ~= nil then staged.screener = Copy(screener, 0) end

    local modules = ns.GetModules()
    local imported = {}
    local remainingStaged = {}
    for kind, src in pairs(staged) do
        local handled = false
        for _, spec in ipairs(modules) do
            if spec.legacyKind == kind and spec.importLegacy then
                handled = true
                if spec.importLegacy(db, src) then
                    imported[kind] = true
                end
                break
            end
        end
        if not handled then
            -- Target addon is not currently loaded; preserve staged input safely.
            remainingStaged[kind] = src
        end
    end

    for _, spec in ipairs(modules) do
        if db.modules[spec.id] == nil then
            db.modules[spec.id] = spec.defaultEnabled ~= false
        end
        ns.HydrateModule(db, spec)
    end

    validateCore(db)

    if db.holdNative and next(imported) then
        if db.ignore and db.ignore.settings then
            db.ignore.settings.syncNativeIgnores = false
        end
    end

    if next(remainingStaged) then
        db.staged = remainingStaged
    else
        db.staged = nil
        db.holdNative = nil
    end
    return db
end
