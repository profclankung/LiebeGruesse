-- Active buffs: chosen defensive and external buffs as big icons while they
-- run – who gave it to whom and the time left.
--
-- Two sources:
--   * the buffs on the group members (UNIT_AURA): target, caster and exact
--     time left; the duration read here is remembered per spell
--   * the casts of the group members: caster and start; the target is known
--     for buffs on oneself and for own casts, else it waits for the buff.
--     Used while the game hides the buffs (secret values).
-- /lg test auras records what the game hands out (in and out of boss fights).
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Spells = ns.CooldownSpells

local Buffs = {}
ns.CooldownBuffs = Buffs

-- { spell id, only on the caster himself, seconds until a real duration was
--   read from a buff, shown by default }
-- The seconds are only a start (Classic values, not checked on Forever): the
-- first buff read from the game replaces them.
local LIST = {
    -- tanks
    { 871, true, 10, true },        -- Shield Wall
    { 12975, true, 20, true },      -- Last Stand
    { 22812, true, 15, true },      -- Barkskin
    { 22842, true, 10, true },      -- Frenzied Regeneration
    { 1311015, true, nil, true },   -- Templar's Bulwark
    -- AoE taunts sit on the enemies: only seen from the cast (caster's name)
    { 1161, true, 6, true, true },  -- Challenging Shout
    { 5209, true, 6, true, true },  -- Challenging Roar
    { 498, true, 8, true },         -- Divine Protection
    -- immunities and blessings
    { 642, true, 12, true },        -- Divine Shield
    { 11958, true, 10, true },      -- Ice Block
    { 1022, false, 10, true },      -- Blessing of Protection
    { 1044, false, 10, true },      -- Blessing of Freedom
    { 6940, false, 30, true },      -- Blessing of Sacrifice
    -- externals
    { 29166, false, 20, true },     -- Innervate
    { 10060, false, 15, true },     -- Power Infusion
    -- personal
    { 5277, true, 15, true },       -- Evasion
    { 19263, true, 10, true },      -- Deterrence
    { 20230, true, 15, true },      -- Retaliation
    -- offensive (off by default)
    { 1719, true, 15, false },      -- Recklessness
    { 12328, true, 30, false },     -- Death Wish
    { 13750, true, 15, false },     -- Adrenaline Rush
    { 12042, true, 15, false },     -- Arcane Power
    { 3045, true, 15, false },      -- Rapid Fire
    { 2983, true, 15, false },      -- Sprint
}
-- Every other id the game has for these buffs (higher ranks, WoW: Forever
-- versions), read from the client with /lg test spellids (1.60.1, enUS). The
-- game's aura lists in combat find a buff only by its exact id.
Buffs.FOREVER_IDS = {
    [871] = { 15062, 29061, 1277424 },                                -- Shield Wall
    [12975] = { 12976 },                                              -- Last Stand
    [22812] = { 20655, 428713, 1289128 },                             -- Barkskin
    [22842] = { 22845, 428708 },                                      -- Frenzied Regeneration
    [498] = { 5573, 13007, 27778, 27779, 458312, 458371, 1213300 },   -- Divine Protection
    [642] = { 659, 1020, 13874 },                                     -- Divine Shield
    [11958] = { 27619 },                                              -- Ice Block
    [1022] = { 5599, 10278, 442948 },                                 -- Blessing of Protection
    [6940] = { 20729 },                                               -- Blessing of Sacrifice
    [29166] = { 456195 },                                             -- Innervate
    [5277] = { 4086, 15087 },                                         -- Evasion
    [20230] = { 20240, 22857, 22858 },                                -- Retaliation
    [1719] = { 13847 },                                               -- Recklessness
    [13750] = { 28752, 28753 },                                       -- Adrenaline Rush
    [12042] = { 430952 },                                             -- Arcane Power
    [3045] = { 28755, 1227772 },                                      -- Rapid Fire
    [2983] = { 8696, 11305, 26542, 26543 },                           -- Sprint
}
local builtinAlias = {}
for id, list in pairs(Buffs.FOREVER_IDS) do for _, raw in ipairs(list) do builtinAlias[raw] = id end end
Buffs.builtinAlias = builtinAlias

-- built-in buffs plus the player's own (settings: custom[id] = { name })
local byId, customNames = {}, {}
for i, b in ipairs(LIST) do byId[b[1]] = { id = b[1], onSelf = b[2], dur = b[3], on = b[4], enemy = b[5], order = i } end
Buffs.byId = byId

-- defaults filled once per table (hot path: every UNIT_AURA of the raid asks)
local filled
local function settings()
    local cd = ns.Database.Settings().cd
    cd.buffs = cd.buffs or {}
    local s = cd.buffs
    if s == filled then return s end
    if s.enabled == nil then s.enabled = true end
    s.spells = s.spells or {}
    s.dur = s.dur or {}
    s.size = s.size or 44
    s.max = s.max or 8
    -- one under the other by default (the first version had them side by side)
    if not s.v2 then s.v2 = true; s.orient = "V" end
    s.orient = s.orient or "V"
    if s.names == nil then s.names = true end
    if s.solo == nil then s.solo = false end
    -- look
    s.gap = s.gap or 6
    s.perLine = s.perLine or 8
    s.sort = s.sort or "time"
    s.nameFormat = s.nameFormat or "both"
    if s.classColors == nil then s.classColors = true end
    s.nameSize = s.nameSize or 11
    s.nameWidth = s.nameWidth or 90
    if s.spellName == nil then s.spellName = false end
    if s.showTime == nil then s.showTime = true end
    s.timeSize = s.timeSize or 0
    s.timePos = s.timePos or "CENTER"
    s.timeX, s.timeY = s.timeX or 0, s.timeY or 0
    if s.swipe == nil then s.swipe = true end
    if s.border == nil then s.border = true end
    s.alpha = s.alpha or 1
    s.custom = s.custom or {}
    -- buff ids seen on the members that differ from the watched spell id (raw id = watched id),
    -- learned out of combat: the game's own lists in combat only find a buff by its exact id
    s.aliases = s.aliases or {}
    filled = s
    return s
end
Buffs.Settings = settings

local function gameName(id)
    local name
    if C_Spell and C_Spell.GetSpellName then name = ns.Call(C_Spell.GetSpellName, id) end
    if not name and GetSpellInfo then name = ns.Call(GetSpellInfo, id) end
    if type(name) == "string" and name ~= "" then return name end
end

function Buffs.Name(id)
    local spell = Spells.byId[id]
    if spell and not (byId[id] and byId[id].custom) then return Spells.Name(spell) end
    local c = ns.db and settings().custom[id]
    return gameName(id) or (c and c.name) or ("#" .. tostring(id))
end

function Buffs.Icon(id)
    local spell = Spells.byId[id]
    if spell then return Spells.Icon(spell) end
    local icon
    if C_Spell and C_Spell.GetSpellTexture then icon = ns.Call(C_Spell.GetSpellTexture, id) end
    if not icon and GetSpellTexture then icon = ns.Call(GetSpellTexture, id) end
    return icon or 134400
end

-- own buffs join the list (after a change or once the settings exist)
function Buffs.Rebuild()
    for id, b in pairs(byId) do if b.custom then byId[id] = nil end end
    wipe(customNames)
    if not ns.db then return end
    for id, c in pairs(settings().custom) do
        if not byId[id] then
            byId[id] = { id = id, onSelf = false, on = true, custom = true, order = 1000 + id }
            local name = gameName(id) or c.name
            if name then customNames[name] = id end
        end
    end
end

-- Adds an own buff by spell ID (or by name, if the game knows it).
-- Returns the id, or nil and "unknown" / "exists".
function Buffs.AddCustom(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local id = tonumber(text)
    if not id and text ~= "" then
        if C_Spell and C_Spell.GetSpellInfo then
            local info = ns.Call(C_Spell.GetSpellInfo, text)
            if type(info) == "table" and ns.Num(info.spellID) then id = info.spellID end
        end
        if not id and GetSpellInfo then
            local r = { ns.Call(GetSpellInfo, text) }
            if ns.Num(r[7]) then id = r[7] end
        end
        if not id then
            local known = Spells.byName[text]
            if known then id = known end
        end
    end
    if not id then return nil, "unknown" end
    if byId[id] then return nil, "exists" end
    local name = gameName(id)
    if not name then return nil, "unknown" end
    settings().custom[id] = { name = name }
    Buffs.Rebuild()
    Buffs.Refresh()
    return id
end

function Buffs.RemoveCustom(id)
    if not (byId[id] and byId[id].custom) then return end
    settings().custom[id] = nil
    settings().spells[id] = nil
    settings().dur[id] = nil
    for k, e in pairs(Buffs.active) do if e.id == id then Buffs.active[k] = nil end end
    Buffs.Rebuild()
    Buffs.Refresh()
end

-- buffs in the list order (built-in ones the tracker knows, then the own ones)
function Buffs.List()
    local out = {}
    for _, b in ipairs(LIST) do
        if Spells.byId[b[1]] then out[#out + 1] = byId[b[1]] end
    end
    local own = {}
    for _, b in pairs(byId) do if b.custom then own[#own + 1] = b end end
    table.sort(own, function(a, b) return Buffs.Name(a.id) < Buffs.Name(b.id) end)
    for _, b in ipairs(own) do out[#out + 1] = b end
    return out
end

function Buffs.Wanted(id)
    local b = byId[id]
    if not b then return false end
    local v = settings().spells[id]
    if v == nil then return b.on end
    return v
end

function Buffs.SetWanted(id, on)
    local b = byId[id]
    if not b then return end
    if on == b.on then settings().spells[id] = nil else settings().spells[id] = on end
    Buffs.Refresh()
end

-- duration read from the game, else the start value
-- The duration a buff lasts, best source first: read from the buff itself
-- (out of combat), else from the spell's own tooltip text in the game
-- ("… for 10 sec."), else the start value of the list.
local descDur = {}   -- [id] = seconds from the tooltip text (read once per session)
Buffs.descDur = descDur
-- WoW: Forever durations per spell id (each rank its own), from the spells'
-- tooltips as azeroth.wiki's API lists them (abilities, 2026-12-03)
Buffs.FOREVER_DUR = {
    [1311015] = 8,                                -- Templar's Bulwark
    [498] = 6, [5573] = 8,                        -- Divine Protection
    [642] = 10, [1020] = 12,                      -- Divine Shield
    [1022] = 6, [5599] = 8, [10278] = 10,         -- Blessing of Protection
    [1044] = 10,                                  -- Blessing of Freedom
    [6940] = 30, [20729] = 30,                    -- Blessing of Sacrifice
    [871] = 12, [12975] = 20,                     -- Shield Wall, Last Stand
    [22812] = 15, [22842] = 10,                   -- Barkskin, Frenzied Regeneration
    [11958] = 10, [29166] = 20, [10060] = 15,     -- Ice Block, Innervate, Power Infusion
    [5277] = 15, [19263] = 10, [20230] = 15,      -- Evasion, Deterrence, Retaliation
    [1161] = 6, [5209] = 6,                       -- Challenging Shout, Challenging Roar
    [1719] = 15, [12328] = 30, [13750] = 15,      -- Recklessness, Death Wish, Adrenaline Rush
    [12042] = 15, [3045] = 15,                    -- Arcane Power, Rapid Fire
    [2983] = 15, [8696] = 15, [11305] = 15,       -- Sprint (every rank)
}
-- raw: the id that was really cast (its rank), when known
function Buffs.Duration(id, raw)
    local F = Buffs.FOREVER_DUR
    if raw and raw ~= id and F[raw] then return F[raw] end
    local d = ns.db and settings().dur[id]
    if d then return d end
    if F[id] then return F[id] end
    if descDur[id] then return descDur[id] end
    return byId[id] and byId[id].dur
end

-- "for 10 sec", "lasts 2 min", "für 8 Sek.", "3 Min." -> seconds (the first one in the text)
function Buffs.ParseDuration(text)
    if type(text) ~= "string" or text == "" then return nil end
    local t = text:lower()
    local patterns = {
        { "for (%d+%.?%d*) sec", 1 }, { "lasts (%d+%.?%d*) sec", 1 }, { "for (%d+%.?%d*) min", 60 }, { "lasts (%d+%.?%d*) min", 60 },
        { "(%d+%.?%d*) sec", 1 }, { "(%d+%.?%d*) min", 60 },
        { "für (%d+[,%.]?%d*) sek", 1 }, { "für (%d+[,%.]?%d*) min", 60 }, { "(%d+[,%.]?%d*) sek", 1 },
    }
    for _, p in ipairs(patterns) do
        local v = t:match(p[1])
        if v then
            local n = tonumber((v:gsub(",", ".")))
            if n and n > 0 and n <= 3600 then return n * p[2] end
        end
    end
end

local function description(id)
    local d
    if C_Spell and C_Spell.GetSpellDescription then d = ns.Call(C_Spell.GetSpellDescription, id) end
    if (type(d) ~= "string" or d == "") and GetSpellDescription then d = ns.Call(GetSpellDescription, id) end
    return type(d) == "string" and d ~= "" and d or nil
end

-- every watched buff without a read duration: its tooltip text (asks the game
-- to load spell data it has not loaded yet; the answer comes as an event)
function Buffs.ReadDescriptions()
    local missing = 0
    for id in pairs(byId) do
        if not descDur[id] then
            local d = description(id)
            local secs = d and Buffs.ParseDuration(d)
            if secs then descDur[id] = secs
            elseif not d then
                missing = missing + 1
                if C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
            end
        end
    end
    return missing
end
ns.On("SPELL_DATA_LOAD_RESULT", function(_, id)
    if byId[id] and not descDur[id] then ns.Debounce("cdbuffs-desc", 1, Buffs.ReadDescriptions) end
end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(4, Buffs.ReadDescriptions) end)

---------------------------------------------------------------------------
-- What runs: [key] = { id, target, targetClass, caster, casterClass,
-- expires (nil: no end), duration, from = "aura" | "cast", unit }
---------------------------------------------------------------------------
local active = {}
Buffs.active = active

local diag   -- the record of /lg test auras while it runs

local function phase()
    if ns.EncounterInProgress() then return "boss" end
    if InCombatLockdown and InCombatLockdown() then return "combat" end
    return "out"
end
local function count(field, n)
    if not diag then return end
    local p = diag.phases[phase()]
    p[field] = (p[field] or 0) + (n or 1)
end

local function groupUnit(unit)
    if type(unit) ~= "string" or ns.IsSecret(unit) then return false end
    if unit == "player" then return true end
    if IsInRaid() then return unit:find("^raid%d+$") ~= nil end
    return unit:find("^party%d$") ~= nil
end

-- short name and class of a unit (nil while hidden)
-- names read once are kept (in combat the game may hide them): [name] = { unit, class }
local seenName = {}
local function who(unit)
    if type(unit) ~= "string" or ns.IsSecret(unit) then return nil end
    local name = ns.Call(UnitName, unit)
    if type(name) ~= "string" or name == "" then return nil end
    local _, class = ns.Call(UnitClass, unit)
    seenName[name] = { unit = unit, class = class }
    return name, class
end
-- the group as it was read last (out of combat): name -> unit, class
local function remember()
    for u in ns.GroupUnits() do who(u) end
end

local function plain(v) return v ~= nil and not ns.IsSecret(v) end

-- spell id of a watched buff (built-in by id or rank, own ones by id or name)
local nameOf = {}
local function watchedId(spellId, name)
    local id
    if ns.Num(spellId) then
        if byId[spellId] then return spellId end
        local alias = builtinAlias[spellId] or (ns.db and settings().aliases[spellId])
        if alias and byId[alias] then return alias end
        id = Spells.Resolve(spellId)
        if (not id or not byId[id]) and next(customNames) and name == nil then
            if nameOf[spellId] == nil then nameOf[spellId] = gameName(spellId) or false end
            name = nameOf[spellId] or nil
        end
    end
    if (not id or not byId[id]) and type(name) == "string" and not ns.IsSecret(name) then
        id = customNames[name] or Spells.byName[name]
    end
    if id and byId[id] then return id end
end

local function running()
    if diag then return true end
    local s = settings()
    if not s.enabled or not ns.Database.Settings().cd.enabled then return false end
    if ns.Database.Settings().modules.cooldowns == false then return false end
    return true
end

-- Reads the buffs of one unit. Returns false when the game hides them,
-- otherwise true and whether its entries changed (only then a new layout).
local function scanUnit(unit)
    local tName, tClass = who(unit)
    if not tName then return nil end
    count("scans")
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then count("noApi"); return false end
    local found = {}
    for i = 1, 40 do
        local ok, a = pcall(get, unit, i, "HELPFUL")
        if not ok then count("errors"); return false end
        if ns.IsSecret(a) then count("secretAura"); return false end
        if type(a) ~= "table" then break end
        count("auras")
        local name, spellId, expires, duration, source = a.name, a.spellId, a.expirationTime, a.duration, a.sourceUnit
        if ns.IsSecret(name) then count("secretName") end
        if ns.IsSecret(spellId) then count("secretId") end
        if ns.IsSecret(expires) then count("secretTime") end
        if ns.IsSecret(source) then count("secretSource") elseif source then count("withSource") end
        local id = watchedId(spellId, name)
        -- right after a watched self-buff was cast: its own buff id is learned
        if not id and Buffs.LearnFrom then Buffs.LearnFrom(tName, unit, spellId, name, duration, source) end
        if id then
            count("watched")
            if spellId == id and Buffs.SameIdSeen then Buffs.SameIdSeen(tName, id) end
            if ns.Num(spellId) and spellId ~= id and ns.db and settings().aliases[spellId] ~= id then
                settings().aliases[spellId] = id
                if Buffs.Native and Buffs.Native.FilterChanged then Buffs.Native.FilterChanged() end
            end
            local cName, cClass = who(source)
            if not cName and byId[id].onSelf then cName, cClass = tName, tClass end
            local exp = ns.Num(expires) and expires > 0 and expires or nil
            local dur = ns.Num(duration) and duration > 0 and duration or nil
            if dur and ns.db then settings().dur[id] = dur end
            found[#found + 1] = { id = id, caster = cName, casterClass = cClass, expires = exp, duration = dur,
                instance = plain(a.auraInstanceID) and a.auraInstanceID or nil }
            if diag and #diag.samples < 40 then
                diag.samples[#diag.samples + 1] = ("%s · %s (buff id %s) on %s from %s · %s s left of %s"):format(phase(),
                    Buffs.Name(id), ns.IsSecret(spellId) and "<secret>" or tostring(spellId), tName, tostring(cName or (ns.IsSecret(source) and "<secret>" or "?")),
                    exp and ("%.1f"):format(exp - GetTime()) or "?", tostring(dur or "?"))
            end
        end
    end
    count("readable")
    -- what this unit has now replaces what was read before
    local before = {}
    for k, e in pairs(active) do
        if e.from == "aura" and e.target == tName then before[k] = e.expires or 0 end
    end
    for k, e in pairs(active) do
        if e.from == "aura" and e.target == tName then active[k] = nil end
    end
    local now = GetTime()
    for _, f in ipairs(found) do
        -- the cast seen before is confirmed by the buff
        for k, e in pairs(active) do
            if (e.from == "cast" or e.from == "comm") and e.id == f.id and (not f.caster or e.caster == f.caster)
                and (not e.target or e.target == tName) then active[k] = nil end
        end
        if not f.expires or f.expires > now then
            active[("a:%d:%s:%s"):format(f.id, tName, f.caster or "?")] = { id = f.id, target = tName, targetClass = tClass,
                caster = f.caster, casterClass = f.casterClass, expires = f.expires, duration = f.duration,
                from = "aura", unit = unit, instance = f.instance }
        end
    end
    local changed = false
    for k, e in pairs(active) do
        if e.from == "aura" and e.target == tName then
            if before[k] ~= (e.expires or 0) then changed = true end
            before[k] = nil
        end
    end
    return true, changed or next(before) ~= nil
end

local dirty, scanPending = {}, false
local function flush()
    scanPending = false
    local any = false
    for unit in pairs(dirty) do
        dirty[unit] = nil
        -- hidden auras (false) or nothing new: no layout (the game's own
        -- aura containers update by themselves, Modules/Cooldowns/BuffsNative.lua)
        local _, changed = scanUnit(unit)
        if changed then any = true end
    end
    if any then Buffs.Refresh() end
end

-- unit: one unit, nil: everybody in the group
function Buffs.ScanSoon(unit, delay)
    if unit then dirty[unit] = true
    else for u in ns.GroupUnits() do dirty[u] = true end end
    if not scanPending then
        scanPending = true
        ns.After(delay or 0.2, flush)
    end
end

local function hasEntries(unit)
    for _, e in pairs(active) do if e.unit == unit then return true end end
    return false
end

-- only auras that can matter: a watched one added, or a change on a unit
-- that has one (raids fire this event all the time)
-- In combat the game may hand out every field as a secret value: then
-- nothing is compared and the unit is simply read.
local function relevant(unit, info)
    if diag then return true end
    if ns.IsSecret(info) or type(info) ~= "table" then return true end
    local full, removed, updated, added = info.isFullUpdate, info.removedAuraInstanceIDs, info.updatedAuraInstanceIDs, info.addedAuras
    if ns.IsSecret(full) or ns.IsSecret(removed) or ns.IsSecret(updated) or ns.IsSecret(added) then return true end
    if full ~= false then return true end
    if hasEntries(unit) and (removed ~= nil or updated ~= nil) then return true end
    if type(added) ~= "table" then return false end
    for _, a in ipairs(added) do
        if ns.IsSecret(a) or type(a) ~= "table" then return true end
        local id, name = a.spellId, a.name
        if ns.IsSecret(id) or ns.IsSecret(name) then return true end
        if watchedId(id, name) then return true end
    end
    return false
end

ns.On("UNIT_AURA", function(_, unit, info)
    if not running() or not groupUnit(unit) then return end
    count("auraEvents")
    if relevant(unit, info) then Buffs.ScanSoon(unit) end
end)

---------------------------------------------------------------------------
-- Casts
---------------------------------------------------------------------------
local sentTarget = {}   -- own casts: [spell id] = { name, at }
ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, _, spellId)
    if unit ~= "player" or ns.IsSecret(target) or ns.IsSecret(spellId) or type(target) ~= "string" or target == "" then return end
    local id = watchedId(spellId)
    if id then sentTarget[id] = { name = (target:match("^([^%-]+)") or target), at = GetTime() } end
end)
-- the target of your own cast of a watched buff on someone else (sent along with the cast message)
function Buffs.SentTarget(id)
    local b = byId[id]
    local s = sentTarget[id]
    if not b or b.onSelf or not s or GetTime() - s.at > 3 then return nil end
    if type(s.name) ~= "string" or s.name == "" or s.name:find(";", 1, true) then return nil end
    return s.name
end

-- The buff a spell really puts on its caster can have its own id and name
-- (Templar's Bulwark: the game's lists in combat don't find it by the spell).
-- Out of combat: right after a watched self-buff is cast, the new buff on the
-- caster with the expected duration is learned as its buff id.
local learnAfter = {}   -- [caster name] = { id, at, before = { [spell id] = true } }
local function auraIds(unit)
    local out = {}
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return out end
    for i = 1, 40 do
        local ok, a = pcall(get, unit, i, "HELPFUL")
        if not ok or ns.IsSecret(a) or type(a) ~= "table" then break end
        if ns.Num(a.spellId) then out[a.spellId] = true end
    end
    return out
end
local function learnFrom(tName, unit, spellId, name, duration, source)
    local l = learnAfter[tName]
    if not l or GetTime() - l.at > 2.5 then return end
    if not ns.Num(spellId) or l.before[spellId] or byId[spellId] then return end
    if type(source) == "string" and not ns.IsSecret(source) and source ~= unit then
        local ok, same = pcall(UnitIsUnit, source, unit)
        if ok and same == false then return end
    end
    local want = Buffs.Duration(l.id)
    if want and ns.Num(duration) and duration > 0 and math.abs(duration - want) > 1.5 then return end
    learnAfter[tName] = nil
    if not ns.db then return end
    -- once, in the chat: what was found (to be built in for everybody)
    if Buffs.NATIVE_MISSES[l.id] and settings().aliases[spellId] ~= l.id then
        ns.Print(L.CD_BUFFS_LEARNED:format(Buffs.Name(l.id), tostring(name or "?"), spellId))
    end
    settings().aliases[spellId] = l.id
    settings().nativeFound = settings().nativeFound or {}
    settings().nativeFound[l.id] = true
    count("learned")
    if Buffs.Native and Buffs.Native.FilterChanged then Buffs.Native.FilterChanged() end
end

Buffs.LearnFrom = learnFrom
-- right after the cast the buff carries the spell's own id: then the game's
-- lists simply don't draw it (said once in the chat, remembered)
function Buffs.SameIdSeen(tName, id)
    local l = learnAfter[tName]
    if not l or l.id ~= id or GetTime() - l.at > 2.5 or not Buffs.NATIVE_MISSES[id] or not ns.db then return end
    learnAfter[tName] = nil
    local s = settings()
    s.sameId = s.sameId or {}
    if not s.sameId[id] then
        s.sameId[id] = true
        ns.Print(L.CD_BUFFS_SAME_ID:format(Buffs.Name(id), id))
    end
end
-- buffs the game's own lists never draw in combat although they carry the
-- spell's own id (Templar's Bulwark: its absorb shield, buff id 1311015, read
-- out of combat on 2026-12-03). They are left out of those lists; in combat
-- they come from the caster's addon report – in boss fights too, wherever the
-- game lets addon messages through.
Buffs.NATIVE_MISSES = { [1311015] = true }
function Buffs.NativeMisses(id)
    return Buffs.NATIVE_MISSES[id] == true
end

local lastCast = {}
local function onCast(_, unit, _, spellID)
    if not running() then return end
    if ns.IsSecret(unit) or ns.IsSecret(spellID) then count("castsSecret"); return end
    if not groupUnit(unit) then return end
    count(unit == "player" and "castsOwn" or "castsOther")
    local id = watchedId(spellID)
    if not id then return end
    count("castsWatched")
    local cName, cClass = who(unit)
    if not cName then return end
    local now = GetTime()
    local seen = cName .. ":" .. id
    if lastCast[seen] and now - lastCast[seen] < 1 then return end
    lastCast[seen] = now
    local b = byId[id]
    local target, tClass
    if b.onSelf and not InCombatLockdown() then
        learnAfter[cName] = { id = id, at = now, before = auraIds(unit) }
    end
    if b.onSelf then
        target, tClass = cName, cClass
    elseif unit == "player" then
        local s = sentTarget[id]
        if s and now - s.at < 3 then
            target = s.name
            local _, c = ns.Call(UnitClass, target)
            tClass = c
        end
    end
    local dur = Buffs.Duration(id, spellID)
    if dur then
        -- the buff itself was read already: nothing to add
        local covered = false
        for _, e in pairs(active) do
            if e.from == "aura" and e.id == id and e.caster == cName and (not e.expires or e.expires > now + dur - 3) then covered = true end
        end
        if not covered then
            active[("c:%d:%s"):format(id, cName)] = { id = id, target = target, targetClass = tClass, caster = cName,
                casterClass = cClass, expires = now + dur, duration = dur, from = "cast" }
        end
    end
    -- the buff should be on someone now
    Buffs.ScanSoon(b.onSelf and unit or nil, 0.3)
    Buffs.Refresh()
end

-- A group member's addon reported the cast of a watched buff (the cooldown
-- tracker's message). In combat the game hides buffs and casts from addons,
-- so this is the one source that still works there. The buff lasts as long
-- as it was read last time (out of combat) or its start value; a buff on
-- someone else shows the caster only. While the game's own lists already
-- draw something on that member, it is left to them (no double icon).
function Buffs.FromComm(id, sender, elapsed, raw, sentTo)
    if not running() then return end
    count("commGot")
    id = watchedId(id)
    local b = id and byId[id]
    if not b or b.enemy then return end
    count("commWatched")
    local dur = Buffs.Duration(id, tonumber(raw))
    elapsed = tonumber(elapsed) or 0
    if not dur then count("commNoDur"); return end
    if elapsed >= dur then count("commLate"); return end
    -- the name without the realm ("Name-Realm", on WoW: Forever also "Name Realm")
    local short = tostring(sender or ""):match("^([^%-%s]+)")
    if not short or short == "" then return end
    -- the unit and class: as read last (in combat the game may hide names)
    local unit, class
    local known = seenName[short]
    if known then unit, class = known.unit, known.class end
    if not unit then
        for u in ns.GroupUnits() do
            local n, c = who(u)
            if n == short then unit, class = u, c end
        end
    end
    if not unit then count("commNoUnit") end
    local now = GetTime()
    -- already on screen from the buff itself or the seen cast: nothing twice
    for _, e in pairs(active) do
        if e.id == id and e.caster == short and e.from ~= "comm" and (not e.expires or e.expires > now) then return end
    end
    count("commShown")
    -- the target: the caster himself, or the name his addon sent along (newer versions)
    local target = b.onSelf and short or (type(sentTo) == "string" and sentTo ~= "" and sentTo) or nil
    local tClass = b.onSelf and class or (target and seenName[target] and seenName[target].class) or nil
    active[("m:%d:%s"):format(id, short)] = { id = id, caster = short, casterClass = class,
        target = target, targetClass = tClass,
        expires = now + dur - elapsed, duration = dur, from = "comm", unit = unit }
    count("castsWatched")
    Buffs.Refresh()
end

local castFrame = CreateFrame("Frame")
if castFrame.RegisterUnitEvent and pcall(castFrame.RegisterUnitEvent, castFrame, "UNIT_SPELLCAST_SUCCEEDED", "player") then
    castFrame:SetScript("OnEvent", function(_, event, ...) ns.Safe(onCast, event, ...) end)
    ns.On("UNIT_SPELLCAST_SUCCEEDED", function(event, unit, ...)
        if not ns.IsSecret(unit) and unit == "player" then return end
        onCast(event, unit, ...)
    end)
else
    ns.On("UNIT_SPELLCAST_SUCCEEDED", onCast)
end

ns.On("GROUP_ROSTER_UPDATE", function()
    if not running() then return end
    -- raids fire it in bursts: once after the last one
    ns.Debounce("cdbuffs-roster", 0.3, function()
        -- units move around: read everybody again (entries are kept by name);
        -- whoever left takes his buffs along
        local here = {}
        for unit in ns.GroupUnits() do
            local name = who(unit)
            if name then here[name] = true end
        end
        for k, e in pairs(active) do
            if e.from == "aura" and not here[e.target] then active[k] = nil end
        end
        Buffs.ScanSoon(nil, 0.2)
    end)
end)
ns.On("PLAYER_ENTERING_WORLD", function()
    wipe(active)
    if running() then Buffs.ScanSoon(nil, 2) end
end)

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
local frame
local icons = {}
local SAMPLES = {
    { 1022, "Aria", "PALADIN", "Corvin", "ROGUE", 8 },
    { 29166, "Brenna", "DRUID", "Dalia", "PRIEST", 16 },
    { 871, "Torvald", "WARRIOR", nil, nil, 9 },
    { 10060, "Dalia", "PRIEST", "Elwin", "MAGE", 12 },
}

local function previewing()
    return ns.Cooldowns and ns.Cooldowns.IsPreview and ns.Cooldowns.IsPreview()
end

local function visible()
    local s = settings()
    if not s.enabled or not ns.Database.Settings().cd.enabled then return false end
    if ns.Database.Settings().modules.cooldowns == false then return false end
    if previewing() then return true end
    if not IsInGroup() and not s.solo then return false end
    return true
end

-- position of a buff in the list on the left (sort "list")
local function listRank(id)
    local b = byId[id]
    return b and b.order or 9999
end

local function entries()
    local s = settings()
    local list, now = {}, GetTime()
    -- the game draws the buffs on the members itself (hidden auras)
    local native = Buffs.Native and Buffs.Native.On() and not previewing()
    if previewing() then
        for i, x in ipairs(SAMPLES) do
            local left = x[6] - ((now * 0.5 + i * 3) % x[6])
            list[#list + 1] = { id = x[1], caster = x[2], casterClass = x[3], target = x[4] or x[2], targetClass = x[5] or x[3],
                expires = now + left, duration = x[6] }
        end
    else
        for k, e in pairs(active) do
            if e.expires and e.expires <= now then
                active[k] = nil
            elseif Buffs.Wanted(e.id) and not (native and not (byId[e.id] and byId[e.id].enemy) and not (e.from == "comm" and Buffs.NativeMisses(e.id))) then
                list[#list + 1] = e
            end
        end
    end
    local sort = s.sort
    table.sort(list, function(a, b)
        if sort == "list" and a.id ~= b.id then return listRank(a.id) < listRank(b.id) end
        local ea, eb = a.expires or math.huge, b.expires or math.huge
        if ea ~= eb then
            if sort == "longest" then return ea > eb end
            return ea < eb
        end
        if a.id ~= b.id then return a.id < b.id end
        return (a.target or "") < (b.target or "")
    end)
    return list
end
Buffs.Entries = entries

local function colored(name, class, useColor)
    if not name then return "?" end
    if class and useColor ~= false then return "|c" .. ns.ClassHex(class) .. name .. "|r" end
    return name
end

-- the line below the icon: "both" caster › target, "target" or "caster" only
function Buffs.Label(e, format, useColor)
    format = format or "both"
    local caster = colored(e.caster, e.casterClass, useColor)
    -- target unknown (a buff reported by the caster's addon on someone else): the caster only, no "› ?"
    if not e.target then return e.caster and caster or "?" end
    local target = colored(e.target, e.targetClass, useColor)
    local onSelf = not e.caster or e.caster == e.target
    if format == "caster" then return e.caster and caster or target end
    if format == "target" then return target end
    if onSelf then return target end
    return caster .. " › " .. target
end

-- the time on the icon: where the settings put it
function Buffs.PlaceTime(fs, icon)
    local s = settings()
    if ns.QoLKit then ns.QoLKit.PlaceText(fs, icon, s.timePos, s.timeX, s.timeY, 2)
    else fs:ClearAllPoints(); fs:SetPoint("CENTER", icon, "CENTER") end
end

local function newIcon()
    local b = CreateFrame("Frame", nil, frame)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(Theme.WHITE)
    b.bg:SetVertexColor(0, 0, 0, 1)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.tex)
    if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
    if b.cd.SetDrawEdge then b.cd:SetDrawEdge(false) end
    b.over = CreateFrame("Frame", nil, b)
    b.over:SetAllPoints(b.tex)
    b.over:SetFrameLevel(b:GetFrameLevel() + 5)
    b.time = b.over:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(b.time, Theme.Font(true), 16, "OUTLINE")
    b.time:SetPoint("CENTER", 0, 0)
    b.name = b:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(b.name, Theme.Font(), 11, "OUTLINE")
    b.name:SetJustifyH("CENTER")
    b.name:SetJustifyV("TOP")
    b.name:SetWordWrap(true)
    b.spell = b:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(b.spell, Theme.Font(), 10, "OUTLINE")
    b.spell:SetJustifyH("CENTER")
    b.spell:SetWordWrap(false)
    return b
end

local function timeText(left)
    if left >= 60 then return ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)) end
    if left < 10 then return ("%.1f"):format(left) end
    return ("%d"):format(math.floor(left))
end

local tickAcc = 0
local function tick(_, elapsed)
    tickAcc = tickAcc + elapsed
    if tickAcc < 0.1 then return end
    tickAcc = 0
    local now, gone = GetTime(), false
    local showTime = settings().showTime
    for _, b in ipairs(icons) do
        if b:IsShown() and b.entry then
            local e = b.entry
            if e.expires then
                local left = e.expires - now
                if left <= 0 then gone = true end
                b.time:SetText(showTime and left > 0 and timeText(left) or "")
            end
        end
    end
    if gone or previewing() then Buffs.Layout() end
end

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseActiveBuffs", UIParent)
    frame:SetSize(200, 70)
    frame:SetFrameStrata("MEDIUM")
    ns.OnUpdate(frame, "Buffs.lua:636", tick)
    frame:Hide()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    Buffs.frame = frame
end

-- size of one buff (icon plus the lines below it)
local function cellSize(s)
    local size = s.size
    local w = s.names and math.max(size, s.nameWidth) or size
    if s.spellName then w = math.max(w, s.nameWidth) end
    local h = size
    if s.names then h = h + s.nameSize * 2 + 6 end
    if s.spellName then h = h + s.nameSize + 4 end
    return w, h
end

-- where buff i (from 0) sits: a line holds perLine buffs, then the next line
local function spot(i, s, cw, ch)
    local per = math.max(1, s.perLine)
    local line, pos = math.floor(i / per), i % per
    if s.orient == "V" then return line * (cw + s.gap), pos * (ch + s.gap) end
    return pos * (cw + s.gap), line * (ch + s.gap)
end

-- the placeholder in unlock mode: as big as a few buffs, not wider
local function sizeHolder(s)
    if not Buffs.holder then return end
    local cw, ch = cellSize(s)
    local n = math.min(3, s.max, math.max(1, s.perLine))
    local w, h
    if s.orient == "V" then w, h = cw, n * ch + (n - 1) * s.gap
    else w, h = n * cw + (n - 1) * s.gap, ch end
    local scale = ns.Movers and ns.Movers.Scale and ns.Movers.Scale("cdBuffs") or 1
    Buffs.holder:SetSize(math.max(24, w * scale), math.max(24, h * scale))
end

function Buffs.Layout()
    if not ns.db then return end
    if not frame then create() end
    local s = settings()
    sizeHolder(s)
    frame:SetAlpha(s.alpha)
    if not visible() then frame:Hide(); return end
    local list = entries()
    local size = s.size
    local cw, ch = cellSize(s)
    local n = math.min(#list, s.max)
    local maxX, maxY = 0, 0
    local timeSize = s.timeSize > 0 and s.timeSize or math.max(10, math.floor(size * 0.36))
    for i = 1, n do
        local e = list[i]
        local b = icons[i] or newIcon()
        icons[i] = b
        b.entry = e
        b:SetSize(cw, ch)
        local x, y = spot(i - 1, s, cw, ch)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -y)
        maxX, maxY = math.max(maxX, x + cw), math.max(maxY, y + ch)
        b.bg:ClearAllPoints()
        b.bg:SetPoint("TOP", 0, 0)
        b.bg:SetSize(size, size)
        b.bg:SetShown(s.border)
        local inset = s.border and 1 or 0
        b.tex:ClearAllPoints()
        b.tex:SetPoint("TOPLEFT", b.bg, "TOPLEFT", inset, -inset)
        b.tex:SetPoint("BOTTOMRIGHT", b.bg, "BOTTOMRIGHT", -inset, inset)
        b.tex:SetTexture(Buffs.Icon(e.id))
        -- outline and colour from the time's "⋮" (white and outlined by default)
        if not ns.QoLKit.Font(b.time, s, "time", timeSize) then b.time:SetTextColor(1, 1, 1) end
        Buffs.PlaceTime(b.time, b.tex)
        if s.swipe and e.expires and e.duration and b.cd.SetCooldown then
            b.cd:SetCooldown(e.expires - e.duration, e.duration)
            b.cd:Show()
        else
            if b.cd.Clear then b.cd:Clear() end
            b.cd:Hide()
        end
        b.time:SetText(s.showTime and e.expires and timeText(math.max(0, e.expires - GetTime())) or "")
        local below = b.bg
        Theme.SetFont(b.name, Theme.Font(), s.nameSize, "OUTLINE")
        b.name:ClearAllPoints()
        b.name:SetPoint("TOP", below, "BOTTOM", 0, -3)
        b.name:SetWidth(cw)
        b.name:SetText(s.names and Buffs.Label(e, s.nameFormat, s.classColors) or "")
        b.name:SetShown(s.names)
        if s.names then below = b.name end
        Theme.SetFont(b.spell, Theme.Font(), math.max(7, s.nameSize - 1), "OUTLINE")
        b.spell:ClearAllPoints()
        b.spell:SetPoint("TOP", below, "BOTTOM", 0, -2)
        b.spell:SetWidth(cw)
        b.spell:SetText(s.spellName and Theme.HexColor("muted", Buffs.Name(e.id)) or "")
        b.spell:SetShown(s.spellName)
        b:Show()
    end
    for i = n + 1, #icons do icons[i]:Hide(); icons[i].entry = nil end
    local nativeShown = false
    if Buffs.Native then
        if previewing() then Buffs.Native.Hide() else nativeShown = Buffs.Native.Layout(n > 0 and icons[n] or nil) end
    end
    if n == 0 and not nativeShown then frame:Hide(); return end
    frame:SetSize(math.max(cw, maxX), math.max(ch, maxY))
    frame:Show()
end

local layoutPending = false
function Buffs.Refresh()
    if layoutPending then return end
    layoutPending = true
    ns.After(0.05, function() layoutPending = false; Buffs.Layout() end)
end

ns.On("LG_COOLDOWNS", function() Buffs.Refresh() end)
ns.On("LG_MOVERS", function() Buffs.Refresh() end)
ns.On("LG_READY", function()
    if ns.Movers and ns.Movers.Anchor then
        Buffs.holder = ns.Movers.Anchor("cdBuffs", L.CD_BUFFS_MOVER, { "CENTER", "CENTER", 0, 180 }, 90, 160, nil,
            { icon = "shield", scalable = true,
              settings = function() if ns.CooldownsPage and ns.CooldownsPage.OpenBuffs then ns.CooldownsPage.OpenBuffs() end end,
              onFollow = function() if ns.db then sizeHolder(settings()) end end,
              preview = function(kit)
                  local s = settings()
                  local cw, ch = cellSize(s)
                  for i = 0, 2 do
                      local x, y = spot(i, s, cw, ch)
                      if x + cw > kit.w + 1 or y + ch > kit.h + 1 then break end
                      kit:Rect(x + (cw - s.size) / 2, y, s.size, s.size, "accentDim", 1)
                      if s.names then kit:Rect(x + 4, y + s.size + 4, math.max(4, cw - 8), 4, "text", 0.7) end
                  end
              end })
    end
    Buffs.Rebuild()
    if not frame then create() end
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("cdBuffs", frame) end
    if ns.db then sizeHolder(settings()) end
    if running() then Buffs.ScanSoon(nil, 3) end
end)

---------------------------------------------------------------------------
-- /lg test auras: what the game hands out about buffs and casts, split into
-- boss fights, other combat and out of combat. Nothing is sent.
---------------------------------------------------------------------------
local DIAG_MINUTES = 20
local FIELDS = {
    { "auraEvents", "buff events of group members" },
    { "scans", "units read" },
    { "readable", "  of them readable" },
    { "secretAura", "  hidden as a whole (secret)" },
    { "errors", "  errors" },
    { "auras", "buffs read" },
    { "secretName", "  name hidden" },
    { "secretId", "  spell id hidden" },
    { "secretTime", "  time left hidden" },
    { "secretSource", "  caster hidden" },
    { "withSource", "  caster readable" },
    { "watched", "  watched buffs found" },
    { "castsOwn", "own casts" },
    { "castsOther", "casts of others" },
    { "castsSecret", "  casts hidden" },
    { "castsWatched", "  casts of watched buffs" },
    { "commGot", "addon reports of casts (group)" },
    { "commWatched", "  of watched buffs" },
    { "commNoDur", "  no duration known yet" },
    { "commLate", "  arrived after the buff" },
    { "commNoUnit", "  sender not found in the group" },
    { "commShown", "  shown" },
    { "learned", "buff ids learned after a cast" },
}

function Buffs.DiagActive() return diag ~= nil end

function Buffs.StartDiag()
    diag = { started = GetTime(), phases = { boss = {}, combat = {}, out = {} }, samples = {}, encounters = {} }
    ns.Print(L.CD_BUFFS_DIAG_STARTED:format(DIAG_MINUTES))
    Buffs.ScanSoon(nil, 0.5)
    local mine = diag
    ns.After(DIAG_MINUTES * 60, function() if diag == mine then Buffs.StopDiag() end end)
end

function Buffs.DiagReport()
    if not diag then return "" end
    local lines = {}
    local function add(fmt, ...) lines[#lines + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
    add("Liebe Gruesse %s – active buffs report (%d s recorded)", tostring(ns.version), math.floor(GetTime() - diag.started))
    add("client: %s", tostring((ns.Call(GetBuildInfo))))
    add("C_UnitAuras.GetAuraDataByIndex: %s", tostring(C_UnitAuras ~= nil and C_UnitAuras.GetAuraDataByIndex ~= nil))
    add("boss fights: %s", #diag.encounters > 0 and table.concat(diag.encounters, ", ") or "none")
    local N = Buffs.Native
    if N and N.Diag then
        for _, line in ipairs(N.Diag()) do add(line) end
    end
    local al = {}
    for raw, id in pairs(settings().aliases) do al[#al + 1] = ("%s = %s (%s)"):format(tostring(raw), tostring(id), Buffs.Name(id)) end
    add("learned buff ids: %s", #al > 0 and table.concat(al, ", ") or "none")
    -- how long each watched buff lasts and where that comes from
    local durs = {}
    for _, b in ipairs(Buffs.List()) do
        if Buffs.Wanted(b.id) then
            local read, tip, start = settings().dur[b.id], descDur[b.id], b.dur
            local v = read or tip or start
            durs[#durs + 1] = ("%s %s (%s)"):format(Buffs.Name(b.id), v and (v .. " s") or "?",
                read and "read" or tip and "tooltip" or start and "start value" or "unknown")
        end
    end
    add("durations: %s", table.concat(durs, ", "))
    add("")
    add("%-34s %8s %8s %8s", "", "boss", "combat", "out")
    for _, f in ipairs(FIELDS) do
        add("%-34s %8d %8d %8d", f[2], diag.phases.boss[f[1]] or 0, diag.phases.combat[f[1]] or 0, diag.phases.out[f[1]] or 0)
    end
    add("")
    add("watched buffs seen:")
    for _, s in ipairs(diag.samples) do add("  " .. s) end
    if #diag.samples == 0 then add("  none") end
    return table.concat(lines, "\n")
end

function Buffs.StopDiag()
    if not diag then return end
    local text = Buffs.DiagReport()
    local b = diag.phases.boss
    ns.Print(L.CD_BUFFS_DIAG_SUMMARY:format(b.scans or 0, b.readable or 0, b.secretAura or 0, b.castsOther or 0, b.castsSecret or 0))
    diag = nil
    if ns.Share and ns.Share.ShowText then
        ns.Share.ShowText(L.CD_BUFFS_DIAG_TITLE, L.CD_BUFFS_DIAG_HINT, text)
    else
        for line in text:gmatch("[^\n]+") do ns.Print(line) end
    end
end

function Buffs.ToggleDiag()
    if diag then Buffs.StopDiag() else Buffs.StartDiag() end
end

ns.On("ENCOUNTER_START", function(_, _, name)
    if diag then diag.encounters[#diag.encounters + 1] = plain(name) and tostring(name) or "?" end
end)
ns.On("ENCOUNTER_END", function()
    if diag then ns.Print(L.CD_BUFFS_DIAG_BOSS_DONE) end
end)

-- the fight starts (names still readable here): keep who is who for the
-- reports that come in while the game hides names
ns.On("PLAYER_REGEN_DISABLED", function() if running() and IsInGroup() then remember() end end)
