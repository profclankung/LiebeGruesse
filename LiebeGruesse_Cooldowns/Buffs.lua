-- Active buffs: chosen defensive and external buffs as big icons while they
-- run – who gave it to whom and the time left.
--
-- Sources, best first:
--   * the buffs on the group members (UNIT_AURA, while the game lets addons
--     read them): target, caster and exact time left
--   * while the game hides the list of a member's buffs: each watched buff
--     asked for by its id (readBySpellId) – whatever the game still answers
--   * while the game hides buffs (secret values): its own aura lists draw the
--     buffs on each member (BuffsNative.lua) – target and time, no caster
--   * the casts of the group members (caster and start; the target for buffs
--     on oneself and for own casts) and the casters' addon reports (caster,
--     target and duration from newer versions)
-- One buff is shown once: what the casts and reports tell fills in what the
-- buff read from the member lacks (Buffs.SameBuff, entries()).
-- /lg test auras records what the game hands out (in and out of boss fights).
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Spells = ns.CooldownSpells

local Buffs = {}
ns.CooldownBuffs = Buffs

-- { spell id, only on the caster himself, seconds until a real duration was
--   read from a buff, shown by default, only seen from the cast (AoE taunts),
--   watched only on tanks by default }
-- The seconds are only a start (Classic values, not checked on Forever): the
-- first buff read from the game replaces them.
-- The order is the order of the row (sort "As listed", the first one at the
-- start of the row) and of the game's lists: tank cooldowns, then what is put
-- on the tank, then the rest. By default everything is watched on tanks only.
local LIST = {
    -- tanks
    { 871, true, 10, true, nil, true },        -- Shield Wall
    { 12975, true, 20, true, nil, true },      -- Last Stand
    { 22812, true, 15, true, nil, true },      -- Barkskin
    { 22842, true, 10, true, nil, true },      -- Frenzied Regeneration
    { 1311015, true, nil, true, nil, true },   -- Templar's Bulwark
    -- put on the tank
    { 6940, false, 30, true, nil, true },      -- Blessing of Sacrifice
    { 1277462, false, nil, true, nil, true, "external" },   -- Contingency Plan (priest, WoW: Forever)
    { 10060, false, 15, true, nil, true },     -- Power Infusion
    -- immunities and blessings
    { 642, true, 12, true, nil, true },        -- Divine Shield
    { 11958, true, 10, true, nil, true },      -- Ice Block
    { 29166, false, 20, true, nil, true },     -- Innervate
    { 1022, false, 10, true, nil, true },      -- Blessing of Protection
    { 1044, false, 10, true, nil, true },      -- Blessing of Freedom
    -- other: Aspect of the Pack dazes whoever is hit – shown once, on the hunter (no end: it runs until switched)
    { 13159, false, nil, true, nil, true, "util" },   -- Aspect of the Pack (no cooldown: not in the cooldown list)
    -- AoE taunts sit on the enemies: only seen from the cast (caster's name)
    { 1161, true, 6, true, true },   -- Challenging Shout
    { 5209, true, 6, true, true },   -- Challenging Roar
    { 498, true, 8, true },          -- Divine Protection
    -- personal
    { 5277, true, 15, true },        -- Evasion
    { 20230, true, 15, true },       -- Retaliation
    -- off by default (switch on in the list)
    { 19263, true, 10, false },      -- Deterrence
    -- offensive
    { 1719, true, 15, false },      -- Recklessness
    { 12328, true, 30, false },     -- Death Wish
    { 13750, true, 15, false },     -- Adrenaline Rush
    { 12042, true, 15, false },     -- Arcane Power
    { 3045, true, 15, false },      -- Rapid Fire
    { 2983, true, 15, false },      -- Sprint
}
-- buffs that share one place in the row of the game's lists (one list per
-- tank holds them all, like the tank cooldowns of one tank)
Buffs.SLOT = { [871] = "tank", [12975] = "tank", [22812] = "tank", [22842] = "tank", [1311015] = "tank",
    [6940] = "ext", [1277462] = "ext" }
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
    [1277462] = { 1277456, 1277457, 1277458, 1277459, 1277460, 1277463, 1277464, 1277465, 1277466, 1277467,
        1277634, 1277638, 1277639, 1277640, 1277663 },              -- Contingency Plan (all ids of the name in the client data)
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
for i, b in ipairs(LIST) do byId[b[1]] = { id = b[1], onSelf = b[2], dur = b[3], on = b[4], enemy = b[5], tank = b[6] or false, cat = b[7], order = i } end
Buffs.byId = byId
-- group auras: one buff the caster spreads over everyone near him (Aspect of
-- the Pack sits on each member in range) – shown once, on the caster himself.
-- [id] = the class that casts it (the game's lists in a fight: only on members of that class)
Buffs.GROUP_AURA = { [13159] = "HUNTER" }

-- defaults filled once per table (hot path: every UNIT_AURA of the raid asks)
local filled
local function settings()
    local cd = ns.Database.Settings().cd
    cd.buffs = cd.buffs or {}
    local s = cd.buffs
    if s == filled then return s end
    if s.enabled == nil then s.enabled = false end   -- a window: off until switched on
    s.spells = s.spells or {}
    s.dur = s.dur or {}
    s.size = s.size or 41
    s.max = s.max or 8
    -- one under the other by default (the first version had them side by side)
    if not s.v2 then s.v2 = true; s.orient = "V" end
    s.orient = s.orient or "V"
    if s.names == nil then s.names = true end
    if s.solo == nil then s.solo = false end
    -- look
    s.gap = s.gap or 1
    s.perLine = s.perLine or 4
    s.sort = s.sort or "time"
    s.nameFormat = s.nameFormat or "both"
    if s.classColors == nil then s.classColors = true end
    s.nameSize = s.nameSize or 12
    s.nameWidth = s.nameWidth or 90
    if s.spellName == nil then s.spellName = false end
    -- the name texts (outline, colour and offset in their "⋮": nameOutline,
    -- nameColor, nameX, nameY; spellSize, spellOutline, spellColor)
    s.nameSide = s.nameSide or "SPLIT"
    s.nameSep = s.nameSep or "gt"
    if s.nameSepDim == nil then s.nameSepDim = false end
    s.nameLines = s.nameLines or 2
    if s.nameShort == nil then s.nameShort = true end
    s.nameX, s.nameY = s.nameX or 0, s.nameY or 0
    s.spellSize = s.spellSize or 0
    if s.showTime == nil then s.showTime = true end
    s.timeSize = s.timeSize or 0
    -- 1.3.4: the new default look once for everyone – a row of 42 px icons,
    -- the caster above, the target below, first names, time 14
    if not s.v3 then
        s.v3 = true
        -- (1.5: 41 px, 1 px apart, four per line – the author's look; set only on a first start)
        s.size, s.gap, s.orient, s.nameSize, s.nameSide, s.nameShort = 41, 1, "H", 12, "SPLIT", true
        s.perLine = 4
        s.nameFormat, s.timeSize = "both", 14
    end
    s.timePos = s.timePos or "CENTER"
    s.timeX, s.timeY = s.timeX or 0, s.timeY or 0
    if s.swipe == nil then s.swipe = true end
    if s.border == nil then s.border = true end
    s.alpha = s.alpha or 1
    s.custom = s.custom or {}
    -- who a buff is watched on: [id] = "tank" or "all" (nil: the list's default)
    s.roles = s.roles or {}
    -- buff ids seen on the members that differ from the watched spell id (raw id = watched id),
    -- the same spell by rank or name: the game's own lists in combat only find a buff by its exact id
    s.aliases = s.aliases or {}
    -- grow: "LEFT" (the row starts at the right edge of its place) or "RIGHT"
    s.grow = s.grow or "LEFT"
    -- source: "game" – in a group the game's own aura lists draw the buffs, in
    -- and out of combat; "mixed" – the addon reads them where it may (1.3.3)
    s.source = s.source or "mixed"
    -- 1.3.4: once for everyone new compact defaults – a row
    -- growing left in the fixed order, watched on tanks only, the game's lists
    if not s.v4 then
        s.v4 = true
        s.sort, s.grow, s.source, s.orient, s.max = "list", "LEFT", "game", "H", 8
        wipe(s.roles)
        for id in pairs(s.spells) do if byId[id] then s.spells[id] = nil end end
    end
    -- 1.4.1: the addon reads the buffs itself again (as up to 1.3.3), the game's
    -- lists only while it hides the auras; order and look stay as they are
    if not s.v5 then s.v5 = true; s.source = "mixed" end
    -- left over from the guessing of 1.1.4 (see Buffs.CheckAliases)
    s.nativeFound, s.sameId = nil, nil
    filled = s
    return s
end
Buffs.Settings = settings
-- the settings were swapped (another profile): fill the defaults again
function Buffs.SettingsChanged() filled = nil end

local function gameName(id)
    local name
    if C_Spell and C_Spell.GetSpellName then name = ns.Call(C_Spell.GetSpellName, id) end
    if not name and GetSpellInfo then name = ns.Call(GetSpellInfo, id) end
    if type(name) == "string" and name ~= "" then return name end
end

-- English names of buffs that are not in the cooldown list (the game's name comes first)
local FALLBACK_NAMES = { [13159] = "Aspect of the Pack", [1277462] = "Contingency Plan" }

function Buffs.Name(id)
    local spell = Spells.byId[id]
    if spell and not (byId[id] and byId[id].custom) then return Spells.Name(spell) end
    local c = ns.db and settings().custom[id]
    return gameName(id) or (c and c.name) or FALLBACK_NAMES[id] or ("#" .. tostring(id))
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
    if Buffs.ProbeIdsChanged then Buffs.ProbeIdsChanged() end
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
        if Spells.byId[b[1]] or b[7] then out[#out + 1] = byId[b[1]] end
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
    if Buffs.ProbeIdsChanged then Buffs.ProbeIdsChanged() end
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

-- Names: WoW: Forever characters have a first name and a surname ("Mily
-- Dreamkeeper") – there are no realms. A name is kept whole (Names.Strip);
-- two names are the same character when equal, or when one side lacks the
-- surname and the first names match (Names.Same, as everywhere in the addon).
local function full(name)
    if type(name) ~= "string" or ns.IsSecret(name) then return nil end
    local n = Names.Strip(name)
    if n and n ~= "" then return n end
end
local function sameName(a, b)
    if a == nil or b == nil then return false end
    if a == b then return true end
    return Names.Same(Names.Key(a), Names.Key(b))
end
Buffs.FullName, Buffs.SameName = full, sameName
-- a member's buff of a group aura counts when it is the caster's own (caster
-- unknown: when the member is of the casting class)
local function onCaster(id, cName, tName, tClass)
    local cls = Buffs.GROUP_AURA[id]
    if not cls then return true end
    if cName then return sameName(cName, tName) end
    return tClass == nil or tClass == cls
end

-- full name and class of a unit (nil while hidden)
-- names read once are kept (in combat the game may hide them): [key] = { name, unit, class }
local seenName = {}
local function who(unit)
    if type(unit) ~= "string" or ns.IsSecret(unit) then return nil end
    local name = full(Names.Unit(unit))
    if not name then return nil end
    local _, class = ns.Call(UnitClass, unit)
    seenName[Names.Key(name)] = { name = name, unit = unit, class = class }
    return name, class
end
-- what was read last about a name: exact, else the one character it can be
local function seen(name)
    local key = name and Names.Key(name)
    if not key then return nil end
    if seenName[key] then return seenName[key] end
    local hit
    for k, v in pairs(seenName) do
        if Names.Same(k, key) then
            if hit then return nil end   -- two can be meant: none
            hit = v
        end
    end
    return hit
end
-- a first name alone (older versions, the cast event) becomes the full name
-- of the one group member it can be; with two such members it stays as it is
local function complete(name)
    local s = name and seen(name)
    return s and s.name or name
end

-- the class of a group member as read last (by name, or by unit token: the
-- game may hide classes while it hides buffs)
function Buffs.ClassOf(name, unit)
    local v = name and seen(name)
    if v and v.class then return v.class end
    if unit then
        for _, x in pairs(seenName) do
            if x.unit == unit and x.class then return x.class end
        end
    end
end

-- the group as it was read last (out of combat): name -> unit, class
-- (read anew: whoever left goes, unit tokens that moved are right again –
-- only while the game hands out the names)
-- namesFresh: the names were read after the last group change (then a unit
-- token still names the member read last, even while the game hides names)
local namesFresh = false
local readTanks   -- (below: the tanks are read with the names)
local function remember()
    local old = {}
    for k, v in pairs(seenName) do old[k] = v end
    wipe(seenName)
    local any = false
    for u in ns.GroupUnits() do if who(u) then any = true end end
    readTanks()
    if not any then for k, v in pairs(old) do seenName[k] = v end end
    namesFresh = any
end

---------------------------------------------------------------------------
-- Tanks: a buff can be watched on tanks only (Shield Wall, Aspect of the
-- Pack …). A tank is a member with the tank role or the main tank
-- assignment, read out of combat and kept (the game may hide them in a
-- fight). Nobody marked as tank: every member counts (else nothing shows).
---------------------------------------------------------------------------
local tankNames, tankUnits, anyTank = {}, {}, false
function readTanks()
    local names, units, any = {}, {}, false
    for u in ns.GroupUnits() do
        local role = ns.Call(UnitGroupRolesAssigned or function() end, u)
        local main = GetPartyAssignment and ns.Call(GetPartyAssignment, "MAINTANK", u)
        if ns.IsSecret(role) or ns.IsSecret(main) then return false end
        if role == "TANK" or main == true then
            any = true
            units[u] = true
            local name = full(Names.Unit(u))
            if name then names[Names.Key(name)] = true end
        end
    end
    local changed = any ~= anyTank
    if not changed then
        for k in pairs(names) do if not tankNames[k] then changed = true end end
        for k in pairs(tankNames) do if not names[k] then changed = true end end
    end
    tankNames, tankUnits, anyTank = names, units, any
    return changed
end
Buffs.ReadTanks = readTanks

-- watched on tanks only (the player's choice, else the list's default)
function Buffs.TankOnly(id)
    local b = byId[id]
    -- (a group aura is shown on its caster, whoever tanks)
    if not b or b.enemy or Buffs.GROUP_AURA[id] then return false end
    local v = ns.db and settings().roles[id]
    -- (1.4.1: every buff on every member by default – a tank role is not
    -- applied to the game's lists in a fight anyway)
    if v == nil then return false end
    return v == "tank"
end
function Buffs.SetTankOnly(id, on)
    local b = byId[id]
    if not b then return end
    if not on then settings().roles[id] = nil   -- the default (everyone): nothing stored
    else settings().roles[id] = on and "tank" or "all" end
    if Buffs.ProbeIdsChanged then Buffs.ProbeIdsChanged() end
    if Buffs.Native and Buffs.Native.FilterChanged then Buffs.Native.FilterChanged() end
    Buffs.Refresh()
end
-- does this member count as a tank? (nobody marked: everybody does)
function Buffs.IsTankName(name)
    if not anyTank then return true end
    if not name then return true end
    local key = Names.Key(name)
    if tankNames[key] then return true end
    for k in pairs(tankNames) do if Names.Same(k, key) then return true end end
    return false
end
function Buffs.IsTankUnit(unit)
    if not anyTank then return true end
    for _, v in pairs(seenName) do
        if v.unit == unit then return Buffs.IsTankName(v.name) end
    end
    return tankUnits[unit] == true
end
function Buffs.AnyTank() return anyTank end
-- the member on a unit token as read last (only while namesFresh)
local function rememberedOn(unit)
    if not namesFresh then return nil end
    for _, v in pairs(seenName) do
        if v.unit == unit then return v.name, v.class end
    end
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

-- The buff ids to ask for one by one while the game hides the list of a
-- member's buffs: { raw buff id, watched id } for every watched buff (not the
-- AoE taunts on the enemies), its other ranks and the ids learned for it.
-- Made anew after a change of the chosen buffs or a learned id.
-- Each entry also carries the class that casts it (nil: own buffs, any class)
-- and whether it only sits on the caster: asked for only where it can be
-- (probeWanted).
local probeIds
local function probeList()
    if probeIds then return probeIds end
    probeIds = {}
    local seenRaw = {}
    local function add(raw, id)
        if seenRaw[raw] then return end
        seenRaw[raw] = true
        local spell = Spells.byId[id]
        local class = spell and not byId[id].custom and spell.class ~= "ALL" and spell.class or nil
        -- (a group aura counts only on members of its class: asked only there)
        local group = Buffs.GROUP_AURA[id]
        probeIds[#probeIds + 1] = { raw, id, group or class, byId[id].onSelf or group ~= nil }
    end
    for id, b in pairs(byId) do
        if Buffs.Wanted(id) and not b.enemy then add(id, id) end
    end
    for raw, id in pairs(builtinAlias) do
        if byId[id] and Buffs.Wanted(id) and not byId[id].enemy then add(raw, id) end
    end
    for raw, id in pairs(ns.db and settings().aliases or {}) do
        if byId[id] and Buffs.Wanted(id) and not byId[id].enemy then add(raw, id) end
    end
    return probeIds
end
function Buffs.ProbeIdsChanged() probeIds = nil end

-- the class of a group member: from the game, else as read last (the game
-- may hide classes in combat); nil when unknown
local function classOn(unit)
    local _, class = ns.Call(UnitClass, unit)
    if type(class) == "string" and not ns.IsSecret(class) then return class end
    return Buffs.ClassOf(nil, unit)
end
Buffs.UnitClass = classOn
-- the classes in the group (nil: one member's class is unknown – then
-- nothing is left out)
local function groupClasses()
    local set = {}
    for u in ns.GroupUnits() do
        local c = classOn(u)
        if not c then return nil end
        set[c] = true
    end
    return set
end
-- can this buff be on this member at all? A buff only on its caster: only
-- on a member of its class; one given to others: only while someone of its
-- class is in the group. Unknown classes leave nothing out.
local function probeWanted(p, unitClass, classes, isTank)
    if isTank == false and Buffs.TankOnly(p[2]) then return false end
    local class, onSelf = p[3], p[4]
    if not class then return true end
    if onSelf then return unitClass == nil or unitClass == class end
    return classes == nil or classes[class] == true
end

-- members whose buffs were all secret when last asked (the list and each id):
-- [unit] = when. While the game hides them, every UNIT_AURA would ask each
-- watched id again for nothing (a raid in a boss fight: many times a second);
-- such a member is asked again after BLIND_RETRY at the earliest. The game's
-- own lists keep drawing meanwhile. Fight over, group changed or the game lets
-- addons read again: everybody is read at once.
local blind, BLIND_RETRY = {}, 5
Buffs.blind = blind

-- While the game hides the list of a member's buffs, each watched buff id is
-- asked for by itself (C_UnitAuras.GetUnitAuraBySpellID). Returns the buffs found and the watched ids the game kept secret
-- ([id] = true: nothing known, what was read before stays), or nil when the
-- game has no such call. One buff per id: two of the same spell on one
-- member show as one.
local function readBySpellId(unit, tName, tClass)
    local get = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
    if not get then count("probeNoApi"); return nil end
    local found, unknown, readable, seenInst = {}, {}, {}, {}
    local answered = false   -- the game said something plain (a buff, or "not there")
    local unitClass = tClass or classOn(unit)
    local classes = groupClasses()
    local isTank = Buffs.IsTankUnit(unit)
    for _, p in ipairs(probeList()) do
        local raw, id = p[1], p[2]
        local ok, a, probed
        if probeWanted(p, unitClass, classes, isTank) then
            ok, a = pcall(get, unit, raw)
            probed = true
            count("probeAsked")
        else
            ok = true; count("probeSkipped")
        end
        if not ok then
            count("probeErrors"); unknown[id] = true
        elseif ns.IsSecret(a) then
            count("probeSecret"); unknown[id] = true
        elseif a == nil then
            if probed then answered = true end
        elseif type(a) == "table" then
            count("probeReadable")
            answered = true
            readable[id] = true
            local inst = plain(a.auraInstanceID) and a.auraInstanceID or nil
            if not (inst and seenInst[inst]) then
                if inst then seenInst[inst] = true end
                local expires, duration, source = a.expirationTime, a.duration, a.sourceUnit
                local cName, cClass = who(source)
                if not cName and byId[id].onSelf then cName, cClass = tName, tClass end
                local exp = ns.Num(expires) and expires > 0 and expires or nil
                local dur = ns.Num(duration) and duration > 0 and duration or nil
                if dur and ns.db then settings().dur[id] = dur end
                if onCaster(id, cName, tName, unitClass) then
                    found[#found + 1] = { id = id, caster = cName, casterClass = cClass, expires = exp, duration = dur, instance = inst }
                end
                if diag and #diag.samples < 40 then
                    diag.samples[#diag.samples + 1] = ("%s · by spell id: %s (buff id %d) on %s from %s · %s s left"):format(phase(),
                        Buffs.Name(id), raw, tName, tostring(cName or (ns.IsSecret(source) and "<secret>" or "?")),
                        exp and ("%.1f"):format(exp - GetTime()) or "?")
                end
            end
        end
    end
    -- an id found under one of its buff ids is known, even if another one was secret
    for id in pairs(readable) do unknown[id] = nil end
    count("probeUsed")
    return found, unknown, answered
end

-- Reads the buffs of one unit. Returns false when the game hides them,
-- otherwise true and whether its entries changed (only then a new layout).
local function scanUnit(unit)
    local tName, tClass = who(unit)
    if not tName then tName, tClass = rememberedOn(unit) end
    if not tName then return nil end
    count("scans")
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then count("noApi"); return false end
    local found, unknown = {}, nil
    for i = 1, 40 do
        local ok, a = pcall(get, unit, i, "HELPFUL")
        -- refused (in a fight on Forever): the game's lists draw the buffs now
        if not ok then count("errors"); Buffs.readFailAt = GetTime(); return false end
        if ns.IsSecret(a) then
            count("secretAura")
            -- the list is hidden: each watched buff asked for by itself
            local byId_, unknownIds, anyReadable = readBySpellId(unit, tName, tClass)
            if not byId_ then return false end
            blind[unit] = (not anyReadable) and GetTime() or nil
            found, unknown = byId_, unknownIds
            break
        end
        if type(a) ~= "table" then break end
        count("auras")
        local name, spellId, expires, duration, source = a.name, a.spellId, a.expirationTime, a.duration, a.sourceUnit
        if ns.IsSecret(name) then count("secretName") end
        if ns.IsSecret(spellId) then count("secretId") end
        if ns.IsSecret(expires) then count("secretTime") end
        if ns.IsSecret(source) then count("secretSource") elseif source then count("withSource") end
        local id = watchedId(spellId, name)
        if id then
            count("watched")
            -- another id of the same spell (rank or name): the game's lists look for it too
            if ns.Num(spellId) and spellId ~= id and ns.db and settings().aliases[spellId] ~= id then
                settings().aliases[spellId] = id
                Buffs.ProbeIdsChanged()
                if Buffs.Native and Buffs.Native.FilterChanged then Buffs.Native.FilterChanged() end
            end
            local cName, cClass = who(source)
            if not cName and byId[id].onSelf then cName, cClass = tName, tClass end
            local exp = ns.Num(expires) and expires > 0 and expires or nil
            local dur = ns.Num(duration) and duration > 0 and duration or nil
            if dur and ns.db then settings().dur[id] = dur end
            if onCaster(id, cName, tName, tClass) then
                found[#found + 1] = { id = id, caster = cName, casterClass = cClass, expires = exp, duration = dur,
                    instance = plain(a.auraInstanceID) and a.auraInstanceID or nil }
            end
            if diag and #diag.samples < 40 then
                diag.samples[#diag.samples + 1] = ("%s · %s (buff id %s) on %s from %s · %s s left of %s"):format(phase(),
                    Buffs.Name(id), ns.IsSecret(spellId) and "<secret>" or tostring(spellId), tName, tostring(cName or (ns.IsSecret(source) and "<secret>" or "?")),
                    exp and ("%.1f"):format(exp - GetTime()) or "?", tostring(dur or "?"))
            end
        end
    end
    if not unknown then count("readable"); blind[unit] = nil end
    -- what this unit has now replaces what was read before; a caster that
    -- came from a cast or a report stays with the same buff (its instance id).
    -- A buff the game kept secret when asked by its id stays as it was read.
    local before, kept = {}, {}
    for k, e in pairs(active) do
        if e.from == "aura" and sameName(e.target, tName) and not (unknown and unknown[e.id]) then
            before[k] = e.expires or 0
            if e.instance and e.caster then kept[e.instance] = e end
            active[k] = nil
        end
    end
    local now = GetTime()
    for _, f in ipairs(found) do
        local old = f.instance and kept[f.instance]
        if not f.caster and old and old.id == f.id then f.caster, f.casterClass = old.caster, old.casterClass end
        -- the cast seen before, or the caster's report, is confirmed by the buff:
        -- by the caster when the buff names one, else by the report's target
        for k, e in pairs(active) do
            if (e.from == "cast" or e.from == "comm") and e.id == f.id then
                local same
                if f.caster then same = sameName(e.caster, f.caster) and (not e.target or sameName(e.target, tName))
                else same = sameName(e.target, tName) end
                if same then
                    if not f.caster then f.caster, f.casterClass = e.caster, e.casterClass end
                    active[k] = nil
                end
            end
        end
        if not f.expires or f.expires > now then
            active[("a:%d:%s:%s"):format(f.id, tName, f.caster or "?")] = { id = f.id, target = tName, targetClass = tClass,
                caster = f.caster, casterClass = f.casterClass, expires = f.expires, duration = f.duration,
                from = "aura", unit = unit, instance = f.instance }
        end
    end
    local changed = false
    for k, e in pairs(active) do
        if e.from == "aura" and sameName(e.target, tName) and not (unknown and unknown[e.id] and before[k] == nil) then
            if before[k] ~= (e.expires or 0) then changed = true end
            before[k] = nil
        end
    end
    return true, changed or next(before) ~= nil
end

local dirty, scanPending = {}, false
local function flush()
    scanPending = false
    local any, wait = false, nil
    local now = GetTime()
    for unit in pairs(dirty) do
        local b = not diag and blind[unit]
        if b and now - b < BLIND_RETRY then
            -- all secret a moment ago: stays dirty, asked when the pause is over
            count("blindWait")
            local left = BLIND_RETRY - (now - b)
            wait = wait and math.min(wait, left) or left
        else
            dirty[unit] = nil
            -- hidden auras (false) or nothing new: no layout (the game's own
            -- aura containers update by themselves, Modules/Cooldowns/BuffsNative.lua)
            local _, changed = scanUnit(unit)
            if changed then any = true end
        end
    end
    if any then Buffs.Refresh() end
    if wait and not scanPending then
        scanPending = true
        ns.After(wait + 0.05, flush)
    end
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
local sentTarget = {}   -- own casts: [spell id] = { name, at, guid }
ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, castGUID, spellId)
    if unit ~= "player" or ns.IsSecret(target) or ns.IsSecret(spellId) or type(target) ~= "string" or target == "" then return end
    local id = watchedId(spellId)
    local name = full(target)
    if id and name and not name:find(";", 1, true) then
        sentTarget[id] = { name = name, at = GetTime(), guid = plain(castGUID) and castGUID or nil }
    end
end)
-- the target of your own cast of a watched buff on someone else (sent along with the cast message)
function Buffs.SentTarget(id)
    local b = byId[id]
    local s = sentTarget[id]
    if not b or b.onSelf or not s or GetTime() - s.at > 3 then return nil end
    return s.name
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

-- Buff ids stored by 1.1.4 right after a cast were a guess (a stance or any
-- other new buff could be taken): only ids the game confirms as the same
-- spell – by rank or by the same name – are kept. A name the game has not
-- loaded yet keeps its id until the next check.
function Buffs.CheckAliases()
    if not ns.db then return 0 end
    local al = settings().aliases
    local gone = 0
    for raw, id in pairs(al) do
        local ok = builtinAlias[raw] == id or Spells.Resolve(raw) == id
        if not ok then
            local a, b = gameName(raw), gameName(id)
            ok = not a or not b or a == b
        end
        if not ok then al[raw] = nil; gone = gone + 1 end
    end
    if gone > 0 then Buffs.ProbeIdsChanged() end
    if gone > 0 and Buffs.Native and Buffs.Native.FilterChanged then Buffs.Native.FilterChanged() end
    return gone
end
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(6, Buffs.CheckAliases) end)

local lastCast = {}
local function onCast(_, unit, castGUID, spellID)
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
    local castKey = cName .. ":" .. id
    if lastCast[castKey] and now - lastCast[castKey] < 1 then return end
    lastCast[castKey] = now
    local b = byId[id]
    local target, tClass
    if b.onSelf then
        target, tClass = cName, cClass
    elseif unit == "player" then
        local s = sentTarget[id]
        -- the same cast (its cast id), else one sent just before
        local sameCast = s and s.guid and plain(castGUID) and s.guid == castGUID
        if s and (sameCast or (not (s.guid and plain(castGUID)) and now - s.at < 3)) then
            target = complete(s.name)
            local _, c = ns.Call(UnitClass, target)
            tClass = c or (seen(target) and seen(target).class)
        end
    end
    local dur = Buffs.Duration(id, spellID)
    if dur then
        active[("c:%d:%s"):format(id, cName)] = { id = id, target = target, targetClass = tClass, caster = cName,
            casterClass = cClass, expires = now + dur, duration = dur, from = "cast" }
    end
    -- the buff should be on someone now
    Buffs.ScanSoon(b.onSelf and unit or nil, 0.3)
    Buffs.Refresh()
end

-- A group member's addon reported the cast of a watched buff (the cooldown
-- tracker's message). In combat the game hides casts from addons, so this is
-- the one source of the caster there. sentTo: the target his addon sent along,
-- secs: how long the buff lasts on his side (both from 1.1.5 on); else the
-- duration of the reported spell. Shown once with the buff read from the
-- member (entries()).
function Buffs.FromComm(id, sender, elapsed, raw, sentTo, secs)
    if not running() then return end
    count("commGot")
    id = watchedId(id)
    local b = id and byId[id]
    if not b then return end
    count("commWatched")
    secs = tonumber(secs)
    local dur = (secs and secs > 0 and secs <= 600) and secs or Buffs.Duration(id, tonumber(raw))
    elapsed = tonumber(elapsed) or 0
    if not dur then count("commNoDur"); return end
    if elapsed >= dur then count("commLate"); return end
    local name = complete(full(sender))
    if not name then return end
    -- the unit and class: as read last (in combat the game may hide names)
    local unit, class
    local known = seen(name)
    if known then unit, class = known.unit, known.class end
    if not unit then
        for u in ns.GroupUnits() do
            local n, c = who(u)
            if sameName(n, name) then unit, class = u, c end
        end
    end
    if not unit then count("commNoUnit") end
    -- the target: the caster himself, or the name his addon sent along
    local target = b.onSelf and name or complete(full(sentTo))
    local tClass = b.onSelf and class or (target and seen(target) and seen(target).class) or nil
    count("commShown")
    active[("m:%d:%s"):format(id, name)] = { id = id, caster = name, casterClass = class,
        target = target, targetClass = tClass,
        expires = GetTime() + dur - elapsed, duration = dur, from = "comm", unit = unit }
    Buffs.Refresh()
end

local castFrame = CreateFrame("Frame")
if castFrame.RegisterUnitEvent and pcall(castFrame.RegisterUnitEvent, castFrame, "UNIT_SPELLCAST_SUCCEEDED", "player") then
    castFrame:SetScript("OnEvent", ns.Timed("event", "own cast > Cooldowns/Buffs", function(_, event, ...) ns.Safe(onCast, event, ...) end))
    ns.On("UNIT_SPELLCAST_SUCCEEDED", function(event, unit, ...)
        if not ns.IsSecret(unit) and unit == "player" then return end
        onCast(event, unit, ...)
    end)
else
    ns.On("UNIT_SPELLCAST_SUCCEEDED", onCast)
end

ns.On("GROUP_ROSTER_UPDATE", function()
    -- unit tokens may name other members now, until the names are read again
    namesFresh = false
    if not running() then return end
    -- raids fire it in bursts: once after the last one
    ns.Debounce("cdbuffs-roster", 0.3, function()
        -- units move around: read everybody again (entries are kept by name);
        -- whoever left takes his buffs along
        wipe(blind)
        remember()
        local here = {}
        for _, v in pairs(seenName) do here[#here + 1] = v.name end
        for k, e in pairs(active) do
            if e.from == "aura" then
                local stays = false
                for _, n in ipairs(here) do if sameName(n, e.target) then stays = true end end
                if not stays then active[k] = nil end
            end
        end
        Buffs.Refresh()
        Buffs.ScanSoon(nil, 0.2)
    end)
end)
-- roles set or changed: the tank-only buffs follow (out of combat; in a fight
-- the roles read before stay)
ns.On("PLAYER_ROLES_ASSIGNED", function()
    if ns.InCombat() then return end
    if readTanks() then
        Buffs.ScanSoon(nil, 0.2)
        Buffs.Refresh()
    end
end)
ns.On("PLAYER_ENTERING_WORLD", function()
    wipe(active)
    wipe(blind)
    if running() then Buffs.ScanSoon(nil, 2) end
end)
-- the game lets addons read buffs again (fight over): everybody is read anew –
-- buffs given during the fight, and those that ended early go
local function readAgain() wipe(blind); if running() and IsInGroup() then Buffs.ScanSoon(nil, 0.5) end end
ns.On("PLAYER_REGEN_ENABLED", readAgain)
ns.On("ENCOUNTER_END", function() ns.After(1, readAgain) end)
ns.On("ENCOUNTER_START", function() wipe(blind) end)
ns.On("ADDON_RESTRICTION_STATE_CHANGED", function() ns.After(0.5, readAgain) end)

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

-- Is it the same buff? Same spell; caster and target the same where both are
-- known. Caster and target known on both sides: one caster puts one such buff
-- on one member. Otherwise the times have to fit as well.
local MATCH_SECS = 4
local function sameBuff(a, b)
    if a.id ~= b.id then return false end
    if a.caster and b.caster and not sameName(a.caster, b.caster) then return false end
    if a.target and b.target and not sameName(a.target, b.target) then return false end
    if a.caster and b.caster and a.target and b.target then return true end
    if not a.expires or not b.expires then return true end
    return math.abs(a.expires - b.expires) <= MATCH_SECS
end
Buffs.SameBuff = sameBuff

local function isClaim(e) return e.from == "cast" or e.from == "comm" end

-- One icon per buff. A cast seen or reported that belongs to a buff read from
-- the member is taken into it (the caster, when the buff lacks one) and
-- dropped; a cast seen and reported counts once. A report that could belong
-- to more than one buff fills in nothing (no guessing who gave what).
local function merge(list)
    local out, claims = {}, {}
    for _, e in ipairs(list) do
        if isClaim(e) then claims[#claims + 1] = e else out[#out + 1] = e end
    end
    -- own casts first (exact start), then those that know their target
    table.sort(claims, function(a, b)
        if (a.from == "cast") ~= (b.from == "cast") then return a.from == "cast" end
        if (a.target ~= nil) ~= (b.target ~= nil) then return a.target ~= nil end
        return (a.key or "") < (b.key or "")
    end)
    for _, c in ipairs(claims) do
        local hit, n = nil, 0
        for _, e in ipairs(out) do
            if sameBuff(e, c) then hit = hit or e; n = n + 1 end
        end
        if n == 0 then
            out[#out + 1] = c
        else
            if n == 1 then
                -- the caster, or his full name where the buff had the first name only
                if not hit.caster or (#c.caster > #hit.caster and sameName(hit.caster, c.caster)) then
                    hit.caster, hit.casterClass = c.caster, c.casterClass or hit.casterClass
                end
                if not hit.target and c.target then hit.target, hit.targetClass = c.target, c.targetClass end
                -- cast again while the old one still showed (the buff can't be read now)
                if c.expires and hit.expires and c.expires > hit.expires + MATCH_SECS then
                    hit.expires, hit.duration = c.expires, c.duration
                end
            end
            count("merged")
            if c.key and active[c.key] == c then active[c.key] = nil end
        end
    end
    return out
end

-- does the game's own list draw this entry right now? (then the own icon steps aside)
-- the member's unit of an entry (nil: unknown)
local function unitOf(e)
    return e.from == "aura" and e.unit or (e.target and seen(e.target) and seen(e.target).unit) or nil
end
-- does the game's list draw this entry? Only a buff on someone unknown: every
-- buff the addon knows on a member (read before the fight, an own cast, a
-- report) keeps its own icon, and the member's list leaves it out
-- (Buffs.KnownOn). The lists missed such buffs (Blessing of Freedom read
-- before the fight, Evasion) and whether they show anything cannot be read.
-- A buff without an end (Aspect of the Pack) read before the fight is the
-- exception: the addon would never see it go (every read is refused in a fight,
-- it has no time to run out) – the member's list of the game draws it, so
-- switching it off in the fight shows. After the fight it is read again.
local function handedOver(e)
    return e.from == "aura" and not e.expires and e.target ~= nil
end
Buffs.HandedOver = handedOver
local function drawnByGame(e, drawn)
    if not drawn or not drawn[e.id] then return false end
    if Buffs.Native and Buffs.Native.GameMode and Buffs.Native.GameMode() then return true end
    if handedOver(e) then return true end
    return not e.target or not unitOf(e)
end

-- a buff watched on tanks only: shown when its target is a tank (a buff on
-- oneself: the caster); target unknown: shown
local function onTank(e)
    if not Buffs.TankOnly(e.id) then return true end
    local b = byId[e.id]
    return Buffs.IsTankName(e.target or (b and b.onSelf and e.caster) or nil)
end

-- the watched buffs the addon knows on a member now (its list leaves them out)
function Buffs.KnownOn(unit)
    local out, now = {}, GetTime()
    if type(unit) ~= "string" then return out end
    local native = Buffs.Native and Buffs.Native.On()
    for _, e in pairs(active) do
        if e.target and (not e.expires or e.expires > now) and not (native and handedOver(e)) then
            local u = unitOf(e)
            if u == unit or (u and ns.Call(UnitIsUnit, u, unit) == true) then out[e.id] = true end
        end
    end
    return out
end

local function entries()
    local s = settings()
    local list, now = {}, GetTime()
    if previewing() then
        for i, x in ipairs(SAMPLES) do
            local left = x[6] - ((now * 0.5 + i * 3) % x[6])
            list[#list + 1] = { id = x[1], caster = x[2], casterClass = x[3], target = x[4] or x[2], targetClass = x[5] or x[3],
                expires = now + left, duration = x[6] }
        end
    else
        -- the game draws the buffs on the members itself (hidden auras): the
        -- ids its lists look for
        local drawn = Buffs.Native and Buffs.Native.On() and Buffs.Native.WantedMap() or nil
        for k, e in pairs(active) do
            if e.expires and e.expires <= now then
                active[k] = nil
            elseif Buffs.Wanted(e.id) and not drawnByGame(e, drawn) and onTank(e) then
                e.key = k
                list[#list + 1] = e
            end
        end
        list = merge(list)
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

-- the sign between caster and target ("line": the target in its own line)
Buffs.SEPS = { gt = " > ", arrow = " -> ", dash = " - ", slash = " / ", line = "\n" }

-- the names: "both" caster > target, "target" or "caster" only
-- (separator, first names only and grey sign from the settings)
function Buffs.Label(e, format, useColor, short)
    format = format or "both"
    local s = ns.db and settings()
    local function nm(n)
        if n and (short or (s and s.nameShort)) then return n:match("^(%S+)") or n end
        return n
    end
    local caster = colored(nm(e.caster), e.casterClass or Buffs.ClassOf(e.caster), useColor)
    -- target unknown (a buff reported by the caster's addon on someone else): the caster only, no "> ?"
    if not e.target then return e.caster and caster or "?" end
    local target = colored(nm(e.target), e.targetClass or Buffs.ClassOf(e.target), useColor)
    local onSelf = not e.caster or sameName(e.caster, e.target)
    if format == "caster" then return e.caster and caster or target end
    if format == "target" then return target end
    if onSelf then return target end
    local sep = Buffs.SEPS[s and s.nameSep or "gt"] or " > "
    if s and s.nameSepDim and sep ~= "\n" then sep = Theme.HexColor("muted", sep) end
    return caster .. sep .. target
end

-- the names under an icon: full names when they fit in their lines, else
-- first names only ("Flauschige Sanftpfote > Arya Brightstar" was cut off)
local function cut(fs)
    if fs.IsTruncated then
        local ok, t = pcall(fs.IsTruncated, fs)
        if ok and not ns.IsSecret(t) then return t == true end
    end
    local w, lines = fs:GetWidth() or 0, fs.GetMaxLines and fs:GetMaxLines() or 1
    local full = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0
    return w > 0 and full > w * math.max(1, lines) * 0.92
end
function Buffs.SetLabel(fs, e, s)
    if fs.above then fs.above:SetText("") end
    if not s.names then fs:SetText(""); return end
    if s.nameSide == "SPLIT" then
        local short = s.nameShort
        fs:SetText(e.target and Buffs.Label(e, "target", s.classColors, short) or "")
        local caster = e.caster and Buffs.Label({ caster = e.caster, casterClass = e.casterClass }, "caster", s.classColors, short) or ""
        if s.nameFormat == "target" then caster = "" end
        if s.nameFormat == "caster" then fs:SetText(caster); caster = "" end
        if fs.above then fs.above:SetText(caster) end
        return
    end
    fs:SetText(Buffs.Label(e, s.nameFormat, s.classColors))
    if not s.nameShort and cut(fs) then fs:SetText(Buffs.Label(e, s.nameFormat, s.classColors, true)) end
end

---------------------------------------------------------------------------
-- The texts of one buff (own icons and the game's lists alike)
---------------------------------------------------------------------------
local function nameLines(s)
    local n = math.max(1, math.floor(tonumber(s.nameLines) or 2))
    if s.nameSep == "line" and s.nameFormat ~= "target" and s.nameFormat ~= "caster" then n = math.max(n, 2) end
    return n
end
local function spellSize(s)
    return (tonumber(s.spellSize) or 0) > 0 and s.spellSize or math.max(7, s.nameSize - 1)
end
-- height of the texts (names, spell name)
local function textHeight(s)
    local h = 0
    if s.names and s.nameSide == "SPLIT" then h = h + 2 * (s.nameSize + 3)
    elseif s.names then h = h + s.nameSize * nameLines(s) + 4 end
    if s.spellName then h = h + spellSize(s) + 3 end
    return h
end

-- size of one buff (icon plus its texts)
local function cellSize(s)
    local size, th = s.size, textHeight(s)
    local tw = (s.names or s.spellName) and s.nameWidth or 0
    if s.nameSide == "RIGHT" then
        return size + (tw > 0 and tw + 6 or 0), math.max(size, th)
    end
    -- caster above, target below: as wide as the icon, the names cut off at the neighbour
    if s.nameSide == "SPLIT" then return size, size + th end
    return math.max(size, tw), size + th
end
Buffs.CellSize = cellSize

-- font, outline and colour of a text; default colour when none is picked in its "⋮"
function Buffs.TextFont(fs, s, prefix, size, r, g, b)
    local outline = Theme.TextOutline(s[prefix .. "Outline"], "OUTLINE")
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    Theme.SetFont(fs, Theme.Font(), size, flags, true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    else fs:SetShadowOffset(0, 0) end
    local c = s[prefix .. "Color"]
    if type(c) == "table" then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1)
    else fs:SetTextColor(r or 1, g or 1, b or 1) end
end

-- icon background, names and spell name inside one cell: names below, above
-- or to the right of the icon, with the offset from the names' "⋮"
function Buffs.PlaceParts(cell, bg, name, spell, s, cw)
    local x, y = tonumber(s.nameX) or 0, tonumber(s.nameY) or 0
    local lines = nameLines(s)
    bg:ClearAllPoints(); name:ClearAllPoints(); spell:ClearAllPoints()
    bg:SetSize(s.size, s.size)
    Buffs.TextFont(name, s, "name", s.nameSize)
    -- the caster's name above the icon ("SPLIT"); made once per buff
    if not name.above then
        name.above = (name:GetParent() or cell):CreateFontString(nil, "OVERLAY")
        name.above:SetJustifyH("CENTER"); name.above:SetJustifyV("BOTTOM"); name.above:SetWordWrap(false)
    end
    local above = name.above
    above:ClearAllPoints()
    if not above.gameText then above:SetShown(s.names and s.nameSide == "SPLIT") end   -- (the game shows its own text)
    if s.nameSide == "SPLIT" then
        Buffs.TextFont(above, s, "name", s.nameSize)
        local tw = cw + s.gap
        name:SetWordWrap(false)
        if name.SetMaxLines then name:SetMaxLines(1) end
        name:SetHeight(s.nameSize + 2); spell:SetHeight(spellSize(s) + 2)
        above:SetHeight(s.nameSize + 2)
        bg:SetPoint("TOP", cell, "TOP", 0, s.names and -(s.nameSize + 3) or 0)
        name:SetJustifyH("CENTER"); spell:SetJustifyH("CENTER"); name:SetJustifyV("TOP")
        name:SetWidth(tw); above:SetWidth(tw); spell:SetWidth(math.max(tw, s.nameWidth))
        above:SetPoint("BOTTOM", bg, "TOP", x, 1 - y)
        name:SetPoint("TOP", bg, "BOTTOM", x, -1 + y)
        if s.names then spell:SetPoint("TOP", name, "BOTTOM", -x, -1)
        else spell:SetPoint("TOP", bg, "BOTTOM", 0, -3) end
        return
    end
    local mr, mg, mb = Theme.Color("muted")
    Buffs.TextFont(spell, s, "spell", spellSize(s), mr, mg, mb)
    name:SetWordWrap(lines > 1)
    if name.SetMaxLines then name:SetMaxLines(lines) end
    name:SetHeight(s.nameSize * lines + 2)
    spell:SetHeight(spellSize(s) + 2)
    if s.nameSide == "RIGHT" then
        local tw = s.nameWidth
        bg:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0)
        name:SetJustifyH("LEFT"); spell:SetJustifyH("LEFT"); name:SetJustifyV("TOP")
        name:SetWidth(tw); spell:SetWidth(tw)
        name:SetPoint("TOPLEFT", bg, "TOPRIGHT", 6 + x, y)
        if s.names then spell:SetPoint("TOPLEFT", name, "BOTTOMLEFT", -x, -1)
        else spell:SetPoint("TOPLEFT", bg, "TOPRIGHT", 6, 0) end
    elseif s.nameSide == "ABOVE" then
        local th = textHeight(s)
        bg:SetPoint("TOP", cell, "TOP", 0, -th)
        name:SetJustifyH("CENTER"); spell:SetJustifyH("CENTER"); name:SetJustifyV("BOTTOM")
        name:SetWidth(cw); spell:SetWidth(cw)
        spell:SetPoint("BOTTOM", bg, "TOP", 0, 2)
        name:SetPoint("BOTTOM", s.spellName and spell or bg, "TOP", x, 2 + y)
    else
        bg:SetPoint("TOP", cell, "TOP", 0, 0)
        name:SetJustifyH("CENTER"); spell:SetJustifyH("CENTER"); name:SetJustifyV("TOP")
        name:SetWidth(cw); spell:SetWidth(cw)
        name:SetPoint("TOP", bg, "BOTTOM", x, -3 + y)
        if s.names then spell:SetPoint("TOP", name, "BOTTOM", -x, -1)
        else spell:SetPoint("TOP", bg, "BOTTOM", 0, -3) end
    end
end

-- the time on the icon: where the settings put it
function Buffs.PlaceTime(fs, icon)
    local s = settings()
    if ns.QoLKit then ns.QoLKit.PlaceText(fs, icon, s.timePos, s.timeX, s.timeY, 2)
    else fs:ClearAllPoints(); fs:SetPoint("CENTER", icon, "CENTER") end
end

local function newIcon(parent)
    local b = CreateFrame("Frame", nil, parent or frame)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(Theme.WHITE)
    b.bg:SetVertexColor(0, 0, 0, 1)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    ns.Theme.Crop(b.tex)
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
    local own = ns.Theme.FormatTime(left); if own then return own end
    if left >= 60 then return ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)) end
    if left < 10 then return ("%.1f"):format(left) end
    return ("%d"):format(math.floor(left))
end

local tickAcc, drawAcc, drawSig = 0, 0, ""
local function tick(_, elapsed)
    tickAcc = tickAcc + elapsed
    drawAcc = drawAcc + elapsed
    if tickAcc < 0.1 then return end
    tickAcc = 0
    local now, gone = GetTime(), false
    -- the game's lists started or stopped showing a member's buffs: the own
    -- icons step in or out (checked twice a second)
    if drawAcc >= 0.5 and Buffs.Native then
        drawAcc = 0
        local sig = Buffs.Native.DrawSignature()
        if sig ~= drawSig then drawSig = sig; gone = true end
        if Buffs.DiagLists then Buffs.DiagLists() end
    end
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

-- where buff i (from 0) sits: a line holds perLine buffs, then the next line
local function spot(i, s, cw, ch)
    local per = math.max(1, s.perLine)
    local line, pos = math.floor(i / per), i % per
    if s.orient == "V" then return line * (cw + s.gap), pos * (ch + s.gap) end
    return pos * (cw + s.gap), line * (ch + s.gap)
end

-- the row grows to the left: it starts at the right edge of its place
local function leftward(s) return s.grow == "LEFT" and s.orient ~= "V" end
Buffs.Leftward = leftward

-- the placeholder in unlock mode: as big as a few buffs, not wider
local function holderSize(s)
    local cw, ch = cellSize(s)
    local n = math.min(3, s.max, math.max(1, s.perLine))
    if s.orient == "V" then return cw, n * ch + (n - 1) * s.gap end
    return n * cw + (n - 1) * s.gap, ch
end
local function sizeHolder(s)
    if not Buffs.holder then return end
    local w, h = holderSize(s)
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
        local x, y = Buffs.FillIcon(b, e, s, i, cw, ch, timeSize, n, true)
        maxX, maxY = math.max(maxX, x + cw), math.max(maxY, y + ch)
    end
    for i = n + 1, #icons do icons[i]:Hide(); icons[i].entry = nil end
    local nativeShown = false
    if Buffs.Native then
        if previewing() then Buffs.Native.Hide() else nativeShown = Buffs.Native.Layout(n > 0 and icons[n] or nil) end
    end
    if n == 0 and not nativeShown then frame:Hide(); return end
    -- growing left: the frame keeps the placeholder's width, the row hangs
    -- from its right edge (it may reach out to the left)
    if leftward(s) then frame:SetSize((holderSize(s)), math.max(ch, maxY))
    else frame:SetSize(math.max(cw, maxX), math.max(ch, maxY)) end
    frame:Show()
end

-- one buff icon with its look (on screen and in the page's live preview)
function Buffs.Icons() return icons end   -- (tests)

-- n: how many are shown; fromRight: placed from the right edge of the parent
-- (on screen; the preview mirrors the row instead)
-- the look (fonts, sizes, places) is only set when it changed: in a raid the
-- buffs change all the time, and all of it for every icon each time was slow
local lookGen = 0
Theme.OnApply(function() lookGen = lookGen + 1 end)
local function iconLook(s)
    local keys, out = {}, {}
    for k, v in pairs(s) do
        local t = type(v)
        if t == "number" or t == "string" or t == "boolean" then keys[#keys + 1] = k
        elseif t == "table" and type(k) == "string" and k:find("Color$") then keys[#keys + 1] = k end
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = s[k]
        if type(v) == "table" then v = ("%s,%s,%s,%s"):format(tostring(v[1]), tostring(v[2]), tostring(v[3]), tostring(v[4])) end
        out[#out + 1] = k .. "=" .. tostring(v)
    end
    out[#out + 1] = lookGen .. "|" .. tostring(Theme.Font())
    return table.concat(out, ";")
end
local look, lookAt   -- built once per moment, not for every icon

function Buffs.FillIcon(b, e, s, i, cw, ch, timeSize, n, fromRight)
        b.entry = e
        if i == 1 or not look or lookAt ~= GetTime() then look, lookAt = iconLook(s), GetTime() end
        if b.look == look and b.lookI == i and b.lookN == n and b.lookW == cw and b.lookH == ch
            and b.lookTime == timeSize and b.lookRight == fromRight then
            return Buffs.FillContent(b, e, s, b.lookX, b.lookY)
        end
        b:SetSize(cw, ch)
        local x, y = spot(i - 1, s, cw, ch)
        b:ClearAllPoints()
        if leftward(s) and fromRight then
            b:SetPoint("TOPRIGHT", -x, -y)
        elseif leftward(s) then
            -- the preview: the first one at the right end of its line
            local per = math.max(1, s.perLine)
            local line, pos = math.floor((i - 1) / per), (i - 1) % per
            local inLine = math.min(per, (n or i) - line * per)
            x = (inLine - 1 - pos) * (cw + s.gap)
            b:SetPoint("TOPLEFT", x, -y)
        else
            b:SetPoint("TOPLEFT", x, -y)
        end
        Buffs.PlaceParts(b, b.bg, b.name, b.spell, s, cw)
        b.bg:SetShown(s.border)
        local inset = s.border and Theme.IconBorder(1) or 0
        b.bg:SetVertexColor(Theme.IconBorderColor(0, 0, 0, 1))
        b.tex:ClearAllPoints()
        b.tex:SetPoint("TOPLEFT", b.bg, "TOPLEFT", inset, -inset)
        b.tex:SetPoint("BOTTOMRIGHT", b.bg, "BOTTOMRIGHT", -inset, inset)
        -- outline and colour from the time's "⋮" (white and outlined by default)
        if not ns.QoLKit.Font(b.time, s, "time", timeSize) then b.time:SetTextColor(1, 1, 1) end
        Buffs.PlaceTime(b.time, b.tex)
        b.look, b.lookI, b.lookN, b.lookW, b.lookH, b.lookTime, b.lookRight = look, i, n, cw, ch, timeSize, fromRight
        b.lookX, b.lookY = x, y
        return Buffs.FillContent(b, e, s, x, y)
end
-- the buff itself: icon, time and names
function Buffs.FillContent(b, e, s, x, y)
        b.tex:SetTexture(Buffs.Icon(e.id))
        if s.swipe and e.expires and e.duration and b.cd.SetCooldown then
            b.cd:SetCooldown(e.expires - e.duration, e.duration)
            b.cd:Show()
        else
            if b.cd.Clear then b.cd:Clear() end
            b.cd:Hide()
        end
        b.time:SetText(s.showTime and e.expires and timeText(math.max(0, e.expires - GetTime())) or "")
        Buffs.SetLabel(b.name, e, s)
        b.name:SetShown(s.names)
        b.spell:SetText(s.spellName and Buffs.Name(e.id) or "")
        b.spell:SetShown(s.spellName)
        b:Show()
        return x, y
end

-- the page's live preview: the sample buffs with the real look, their times
-- running in a loop; returns width and height (UI.LivePreview)
function Buffs.PaintPreview(stage, now)
    local s = settings()
    stage.buffIcons = stage.buffIcons or {}
    local cw, ch = cellSize(s)
    local timeSize = s.timeSize > 0 and s.timeSize or math.max(10, math.floor(s.size * 0.36))
    local n = math.min(#SAMPLES, s.max, 4)
    local maxX, maxY = 0, 0
    for i = 1, n do
        local x = SAMPLES[i]
        -- in real time: the end stays put until the loop starts over (the swipe runs smoothly)
        local left = x[6] - ((now + i * 3) % x[6])
        local e = { id = x[1], caster = x[2], casterClass = x[3], target = x[4] or x[2], targetClass = x[5] or x[3],
            expires = now + left, duration = x[6] }
        local b = stage.buffIcons[i] or newIcon(stage)
        stage.buffIcons[i] = b
        local bx, by = Buffs.FillIcon(b, e, s, i, cw, ch, timeSize, n)
        maxX, maxY = math.max(maxX, bx + cw), math.max(maxY, by + ch)
    end
    for i = n + 1, #stage.buffIcons do stage.buffIcons[i]:Hide() end
    return math.max(cw, maxX), math.max(ch, maxY)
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
                      local top = (s.names and s.nameSide == "SPLIT") and s.nameSize + 3 or 0
                      kit:Rect(x + (cw - s.size) / 2, y + top, s.size, s.size, "accentDim", 1)
                      if s.names then kit:Rect(x + 4, y + top + s.size + 4, math.max(4, cw - 8), 4, "text", 0.7) end
                      if top > 0 then kit:Rect(x + 4, y + 4, math.max(4, cw - 8), 4, "text", 0.7) end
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
    { "probeUsed", "    read by spell id instead" },
    { "probeAsked", "    buff ids asked for" },
    { "probeSkipped", "    left out (class not there)" },
    { "probeReadable", "    asked by spell id: readable" },
    { "probeSecret", "    asked by spell id: secret" },
    { "probeErrors", "    asked by spell id: errors" },
    { "probeNoApi", "    asked by spell id: no API" },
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
    { "merged", "casts/reports shown with their buff (no double icon)" },
}

function Buffs.DiagActive() return diag ~= nil end

-- the report: per member, what the game's lists show in a fight against what
-- the addon knows of him (each change once, up to 60 lines)
function Buffs.DiagLists()
    local N = Buffs.Native
    if not diag or not N or not N.On() or not N.Units then return end
    diag.lists = diag.lists or {}
    diag.listSig = diag.listSig or {}
    if #diag.lists >= 60 then return end
    local drawn, now = N.WantedMap(), GetTime()
    for _, unit in ipairs(N.Units()) do
        local name = who(unit) or unit
        local known = {}
        for _, e in pairs(active) do
            if drawn[e.id] and unitOf(e) == unit and (not e.expires or e.expires > now) then
                known[#known + 1] = ("%s (%s, %s)"):format(Buffs.Name(e.id), e.from or "?",
                    e.expires and ("%.0f s left"):format(e.expires - now) or "no end")
            end
        end
        table.sort(known)
        local shown = N.Shown(unit)
        local line = ("%s: list shows %s · addon knows %s"):format(name, shown == nil and "? (hidden)" or tostring(shown),
            #known > 0 and table.concat(known, ", ") or "nothing")
        local sig = tostring(shown) .. "|" .. #known .. "|" .. table.concat(known, ","):gsub("%d+ s left", "")
        if diag.listSig[unit] ~= sig then
            diag.listSig[unit] = sig
            diag.lists[#diag.lists + 1] = ("%s · %ds · %s"):format(phase(), math.floor(now - diag.started), line)
        end
    end
end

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
    add("other buff ids of watched spells: %s", #al > 0 and table.concat(al, ", ") or "none")
    -- how secret the game keeps each watched buff (NeverSecret: readable in boss fights too)
    if C_Secrets and C_Secrets.GetSpellAuraSecrecy then
        local levelName = {}
        for k, v in pairs(Enum and Enum.SecrecyLevel or {}) do levelName[v] = k end
        local sec = {}
        for _, b in ipairs(Buffs.List()) do
            if Buffs.Wanted(b.id) then
                local ok, level = pcall(C_Secrets.GetSpellAuraSecrecy, b.id)
                local text = not ok and "error" or ns.IsSecret(level) and "<secret>" or tostring(levelName[level] or level)
                sec[#sec + 1] = ("%s %s"):format(Buffs.Name(b.id), text)
            end
        end
        add("aura secrecy: %s", table.concat(sec, ", "))
    else
        add("aura secrecy: C_Secrets.GetSpellAuraSecrecy missing")
    end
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
    add("game lists in fights (per member: icons the game's list shows · buffs the addon knows):")
    for _, s in ipairs(diag.lists or {}) do add("  " .. s) end
    if not diag.lists or #diag.lists == 0 then add("  none (no fight with hidden auras)") end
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
    -- kept (also over a /reload): /lg test aurareport opens it again
    if ns.db then ns.db.lastAuraReport = text end
    Buffs.ShowReport(text)
    ns.Print(L.CD_BUFFS_DIAG_AGAIN)
end

function Buffs.ShowReport(text)
    text = text or (ns.db and ns.db.lastAuraReport)
    if not text then ns.Print(L.CD_BUFFS_DIAG_NONE); return end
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
ns.On("PLAYER_REGEN_DISABLED", function()
    if running() and IsInGroup() then remember() end
    -- (buffs without an end go to the game's lists now: Buffs.HandedOver)
    if running() then Buffs.Refresh() end
end)
