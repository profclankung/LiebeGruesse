-- Paladin blessings: who blesses which class, who is missing what, and a
-- small bar for paladins with one-click (greater) blessings.
-- Assignments sync between paladins with this addon and with PallyPower users.
-- Cost: nothing outside a group; in a group only UNIT_AURA of group members,
-- throttled, and only while you are a paladin or the page is open.
local _, ns = ...
local L, Names, Comm, Theme = ns.L, ns.Names, ns.Comm, ns.Theme
local B = ns.NewModule("blessings")
ns.Blessings = B

---------------------------------------------------------------------------
-- Spells (greater = whole class, WoW: Forever has them too). Forever has only
-- Kings, Might and Wisdom as blessings: no Salvation (it stacks there), no
-- Sanctuary, and Light became Oath of Light (one target, on top of a blessing –
-- a button on the bar, not an assignment). Blessings a paladin does not know are
-- never offered (Kings needs a talent); without the greater one the
-- bar casts the normal one. Ranks are also found by name in the spell book, and
-- blessing ids seen on players are learned (Forever can use other ids).
---------------------------------------------------------------------------
B.LIST = {
    { key = "kings", single = { 20217 }, greater = { 25898 }, short = "K" },
    { key = "might", single = { 19740, 19834, 19835, 19836, 19837, 19838, 25291 }, greater = { 25782, 25916 }, short = "M" },
    { key = "wisdom", single = { 19742, 19850, 19852, 19853, 19854, 25290 }, greater = { 25894, 25918 }, short = "W" },
}
B.BY_KEY = {}
for i, b in ipairs(B.LIST) do b.order = i; b.baseN = #b.single; B.BY_KEY[b.key] = b end
-- auras in PallyPower's order: Devotion, Retribution, Concentration, Shadow,
-- Frost, Fire resistance, Sanctity (the bar's aura button uses this list too)
B.AURAS = { { 465 }, { 7294 }, { 19746 }, { 19876 }, { 19888 }, { 19891 }, { 20218 } }
local setAura   -- (Auras, below)

B.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

---------------------------------------------------------------------------
-- Specs: what a player wants depends on what he plays (feral druid: Might,
-- restoration druid: Wisdom)
---------------------------------------------------------------------------
-- kind of player per class and talent tree (feral = cat or bear, decided by the group role)
local TREE_TYPES = {
    WARRIOR = { "melee", "melee", "tank" }, PALADIN = { "healer", "tank", "melee" },
    HUNTER = { "ranged", "ranged", "melee" },   -- survival fights in melee
    ROGUE = { "melee", "melee", "melee" },
    PRIEST = { "healer", "healer", "caster" }, SHAMAN = { "caster", "melee", "healer" },
    MAGE = { "caster", "caster", "caster" }, WARLOCK = { "caster", "caster", "caster" },
    DRUID = { "caster", "feral", "healer" },
}
-- without talents or role: what most of the class plays in a raid
local CLASS_TYPE = { WARRIOR = "melee", PALADIN = "healer", HUNTER = "ranged", ROGUE = "melee", PRIEST = "healer",
    SHAMAN = "healer", MAGE = "caster", WARLOCK = "caster", DRUID = "healer" }
local TANKS = { WARRIOR = true, PALADIN = true, DRUID = true, SHAMAN = true }
local HEALERS = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true }
local DAMAGE = { WARRIOR = "melee", PALADIN = "melee", HUNTER = "ranged", ROGUE = "melee", PRIEST = "caster", MAGE = "caster", WARLOCK = "caster" }
-- best first: the blessing of the class (Might or Wisdom) before Kings, so one
-- paladin gives every class its own one and a second paladin adds Kings
-- (hunters live on mana: Wisdom; a survival hunter in melee: Might)
local TYPE_WISHES = {
    tank = { "might", "kings" },
    melee = { "might", "kings" },
    ranged = { "wisdom", "kings", "might" },
    caster = { "wisdom", "kings" },
    healer = { "wisdom", "kings" },
}
B.TYPES = { "tank", "melee", "ranged", "caster", "healer" }
B.CLASS_TYPE = CLASS_TYPE

-- wish list of a kind of player: the own priorities (Blessings › Settings,
-- Modules/Blessings/Prios.lua) or the defaults below
function B.Wishes(kind, class)
    local own = ns.BlessPrios and ns.BlessPrios.Wishes(kind, class)
    if own then return own end
    return B.DefaultWishes(kind, class)
end
function B.DefaultWishes(kind, class)
    local out = {}
    for _, b in ipairs(TYPE_WISHES[kind] or TYPE_WISHES.melee) do out[#out + 1] = b end
    -- paladins and shamans fight in melee but need mana; their tanks want Kings first
    if (kind == "melee" or kind == "tank") and (class == "PALADIN" or class == "SHAMAN") then
        if kind == "tank" then return { "kings", "wisdom", "might" } end
        out[#out + 1] = "wisdom"
    end
    -- a hunter in melee still has a mana bar
    if kind == "melee" and class == "HUNTER" then out[#out + 1] = "wisdom" end
    return out
end

B.testTypes, B.testPoints = {}, {}
-- talent points of a player ("a/b/c": own profile or inspect); data with only a
-- spec name gives its tree. nil: unknown
function B.SpecPoints(key, class)
    if B.test then return B.testPoints[key] end
    local m = key and ns.Database.Member(key)
    local points = m and ns.SpecPoints(m)
    if ns.SpecTree(points) then return points end
    local name = m and ns.SpecName(m.sp or (m.insp and m.insp.sp), class)
    for i, t in ipairs(name and ns.TreeNames(class) or {}) do
        if t == name then return (i == 1 and "1/0/0") or (i == 2 and "0/1/0") or "0/0/1" end
    end
end
-- what a group member plays: tank role, talents (own profile or inspect), group role, class
function B.UnitType(unit, key, class)
    if B.test then return B.testTypes[unit] or CLASS_TYPE[class] or "melee", "test" end
    local role = UnitGroupRolesAssigned and ns.Call(UnitGroupRolesAssigned, unit)
    if role == "TANK" and TANKS[class] then return "tank", "role" end
    -- raid marks: Main Tank (and Main Assist, option) count as tanks
    if TANKS[class] and B.RaidMark(unit) then return "tank", "mark" end
    local tree = ns.SpecTree(B.SpecPoints(key, class))
    local kind = tree and TREE_TYPES[class] and TREE_TYPES[class][tree]
    if kind == "feral" then kind = "melee" end
    if kind then return kind, "talents" end
    if role == "HEALER" and HEALERS[class] then return "healer", "role" end
    if role == "DAMAGER" and DAMAGE[class] then return DAMAGE[class], "role" end
    return CLASS_TYPE[class] or "melee", "class"
end

-- Main Tank mark of the raid (Main Assist too with the option "mainAssistTank")
local function marked(kind, unit)
    if not GetPartyAssignment then return false end
    local v = ns.Call(GetPartyAssignment, kind, unit)
    if v == nil or ns.IsSecret(v) then return false end
    return v and true or false
end
function B.RaidMark(unit)
    if not unit or not ns.InRaid() then return false end
    if marked("MAINTANK", unit) then return true end
    return B.Settings().mainAssistTank == true and marked("MAINASSIST", unit)
end

local spellOf = {}    -- [spellId] = blessing key
local nameOf = {}     -- [localized aura name] = blessing key
for _, b in ipairs(B.LIST) do
    for _, kind in ipairs({ "single", "greater" }) do
        for _, id in ipairs(b[kind]) do spellOf[id] = b.key end
    end
end
local function learnNames()
    if next(nameOf) then return end
    local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
    for id, key in pairs(spellOf) do
        local name = get and ns.Call(get, id)
        if type(name) == "string" and name ~= "" then nameOf[name] = key end
    end
end

local function known(id)
    if IsPlayerSpell then return ns.Call(IsPlayerSpell, id) == true end
    if IsSpellKnown then return ns.Call(IsSpellKnown, id) == true end
    return false
end
B.Known = known
-- any rank of this spell in the spell book, found by its name (ids may differ on Forever)
local function knownByName(id)
    local name = B.SpellName and B.SpellName(id)
    if type(name) ~= "string" or name == "" then return false end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = ns.Call(C_Spell.GetSpellInfo, name)
        if type(info) == "table" and info.spellID then return true end
    end
    if C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
        if ns.Call(C_SpellBook.FindSpellBookSlotForSpell, name) then return true end
    end
    return false
end
B.KnownByName = knownByName
-- highest known rank of a blessing ("single"/"greater"), as a spell id; casting
-- goes by name, so the game takes the highest rank you really have
function B.SpellFor(key, kind)
    local b = B.BY_KEY[key]
    local ids = b and b[kind] or {}
    for i = #ids, 1, -1 do if known(ids[i]) then return ids[i] end end
    if ids[1] and knownByName(ids[1]) then return ids[1] end
end

-- a blessing aura with an id this addon did not know (WoW: Forever): learn it,
-- so counting, own casts and the live strip know it too (saved per account)
function B.Learn(id, key, name, quiet)
    local b = B.BY_KEY[key]
    if type(id) ~= "number" or not b or spellOf[id] then return false end
    local gname = B.SpellName(b.greater[1])
    local kind = (name and gname and name == gname) and "greater" or "single"
    table.insert(b[kind], id)
    spellOf[id] = key
    if not quiet then
        local o = B.Settings()
        o.learned = o.learned or {}
        o.learned[id] = key .. ":" .. kind
        if ns.BlessNative and ns.BlessNative.ResetFilters then ns.BlessNative.ResetFilters() end
    end
    return true
end
ns.On("LG_READY", function()
    for id, v in pairs(B.Settings().learned or {}) do
        local key = type(v) == "string" and v:match("^(%a+)")
        local b = key and B.BY_KEY[key]
        local kind = v:match(":(%a+)$")
        if b and not spellOf[tonumber(id)] and (kind == "single" or kind == "greater") then
            table.insert(b[kind], tonumber(id)); spellOf[tonumber(id)] = key
        end
    end
end)
function B.SpellName(id)
    local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
    return id and get and ns.Call(get, id) or nil
end
function B.Icon(key)
    local b = B.BY_KEY[key]
    if not b then return nil end
    local get = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
    return (get and ns.Call(get, b.greater[1])) or (get and ns.Call(get, b.single[1])) or 135995
end
function B.Name(key) return L["BLESS_" .. tostring(key):upper()] end

-- rank of the highest known normal blessing (0: not known). The rank text of
-- the spell book first ("Rank 7"), else the place in the id list; ids learned
-- on WoW: Forever without a rank text count as rank 1.
function B.OwnRank(key)
    local b = B.BY_KEY[key]
    local id = b and B.SpellFor(key, "single")
    if not id then return 0 end
    local name = B.SpellName(id)
    if name and C_Spell and C_Spell.GetSpellInfo then
        local info = ns.Call(C_Spell.GetSpellInfo, name)
        if type(info) == "table" and type(info.spellID) == "number" then id = info.spellID end
    end
    local sub = (C_Spell and C_Spell.GetSpellSubtext and ns.Call(C_Spell.GetSpellSubtext, id))
        or (GetSpellSubtext and ns.Call(GetSpellSubtext, id))
    local n = type(sub) == "string" and not ns.IsSecret(sub) and tonumber(sub:match("(%d+)"))
    if n then return math.min(n, 15) end
    for i, sid in ipairs(b.single) do if sid == id and i <= b.baseN then return i end end
    return 1
end
function B.OwnRanks()
    local out = {}
    for _, b in ipairs(B.LIST) do out[b.key] = B.OwnRank(b.key) end
    return out
end

-- own abilities: { kings = 0/1/2, ... } (1 = single only, 2 = greater)
function B.OwnSkills()
    local out = {}
    for _, b in ipairs(B.LIST) do
        out[b.key] = (B.SpellFor(b.key, "greater") and 2) or (B.SpellFor(b.key, "single") and 1) or 0
    end
    return out
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
-- paladins[key] = { key, name, unit, addon = "lg"/"pp"/nil, can = {...}, set = { [class] = blessing } }
B.paladins = {}
B.status = {}     -- [class] = { total, have = { [b] = n }, left = { [b] = seconds }, units = { ... } }
B.missing = {}    -- { { key, name, class, list = { blessing, ... } } }

function B.Settings()
    local s = ns.Database.Settings()
    s.blessings = s.blessings or {}
    local o = s.blessings
    -- bar: off by default (Setup › Blessings or the page switch it on)
    local d = { bar = false, raidOnly = false, solo = true, scale = 1, freeAssign = false, ppRead = true, ppSync = true, live = true,
        players = true, times = true, counts = true, side = "auto", aura = true, seal = false, fury = false, autoNew = true, autoSmart = true, takeSmart = true, listPlayers = false,
        compact = false, whisperGuests = true, mainAssistTank = false, bench = 0, announce = "group", announceChannel = "" }
    -- 1.3.2: button and strip for paladins only by default (once for everyone; raid leads switch it on under "Who sees it")
    if not o.whoPaladins then o.whoPaladins = true; o.overview = "off" end
    -- 1.0.87: "left" was the stored default; the new default opens toward the screen centre
    if o.sideAuto == nil then
        if o.side == "left" or o.side == nil then o.side = "auto" end
        o.sideAuto = true
    end
    for k, v in pairs(d) do if o[k] == nil then o[k] = v end end
    return o
end
local function enabled() return ns.Database.Settings().modules.blessings ~= false end
B.Enabled = enabled

local function isPaladin() local _, c = ns.Call(UnitClass, "player"); return c == "PALADIN" end
B.IsPaladin = isPaladin
-- a paladin without this addon and without PallyPower
local function isGuest(p) return p ~= nil and not p.me and not p.addon end
B.IsGuest = isGuest

-- saved own choices survive /reload; assignments for others only live per group
-- drops blessings this addon does not know (any more): Salvation from 1.0.84 test builds
local function clean(t)
    for k, b in pairs(t) do if not B.BY_KEY[b] then t[k] = nil end end
    return t
end
local function ownSet()
    local char = ns.Database.Char()
    char.blessings = clean(char.blessings or {})
    return char.blessings
end
-- own single blessings: [player key] = blessing; pinned = set by hand (Smart assign keeps it)
local function ownSingles()
    local char = ns.Database.Char()
    char.blessSingle = clean(char.blessSingle or {})
    char.blessPinned = char.blessPinned or {}
    return char.blessSingle, char.blessPinned
end

-- the blessing a paladin gives this player: his single one, else the class blessing
local function gives(p, key, class)
    return (key and p.single and p.single[key]) or (p.set and p.set[class]) or nil
end
B.Gives = gives

local function encode(set)
    local chars = {}
    for i, class in ipairs(B.CLASSES) do
        local b = set and set[class]
        chars[i] = b and B.BY_KEY[b] and B.BY_KEY[b].short or "."
    end
    return table.concat(chars)
end
local BY_SHORT = {}
for _, b in ipairs(B.LIST) do BY_SHORT[b.short] = b.key end
-- singles for the sync: { [player key] = "L" or "L!" (! = set by hand) }
local function encodeSingles(p)
    local out = {}
    for key, b in pairs(p.single or {}) do
        local s = B.BY_KEY[b] and B.BY_KEY[b].short
        if s then out[key] = s .. ((p.pinned and p.pinned[key]) and "!" or "") end
    end
    return out
end
local function decodeSingles(t)
    local single, pinned = {}, {}
    if type(t) ~= "table" then return nil end
    local n = 0
    for key, v in pairs(t) do
        if type(key) == "string" and type(v) == "string" and n < 60 then
            local b = BY_SHORT[v:sub(1, 1)]
            local k = Names.Key(key)
            if b and k then single[k] = b; pinned[k] = v:sub(2, 2) == "!" or nil; n = n + 1 end
        end
    end
    return single, pinned
end
B.EncodeSingles, B.DecodeSingles = encodeSingles, decodeSingles
local function decode(text)
    local set = {}
    if type(text) ~= "string" then return set end
    for i, class in ipairs(B.CLASSES) do set[class] = BY_SHORT[text:sub(i, i)] end
    return set
end
local function encodeSkills(can)
    local out = {}
    for i, b in ipairs(B.LIST) do out[i] = tostring(can and can[b.key] or 0) end
    return table.concat(out)
end
local function decodeSkills(text)
    local can = {}
    for i, b in ipairs(B.LIST) do can[b.key] = tonumber(tostring(text or ""):sub(i, i)) or 0 end
    return can
end
-- ranks: one hex digit per blessing; known auras: "1"/"0" per aura
local function encodeRanks(rank)
    local out = {}
    for i, b in ipairs(B.LIST) do out[i] = ("%x"):format(math.min(15, math.max(0, rank and rank[b.key] or 0))) end
    return table.concat(out)
end
local function decodeRanks(text)
    local rank = {}
    for i, b in ipairs(B.LIST) do rank[b.key] = tonumber(text:sub(i, i), 16) or 0 end
    return rank
end
local function encodeAuraCan(can)
    local out = {}
    for i in ipairs(B.AURAS) do out[i] = (can and can[i]) and "1" or "0" end
    return table.concat(out)
end
local function decodeAuraCan(text)
    local can = {}
    for i in ipairs(B.AURAS) do if text:sub(i, i) == "1" then can[i] = true end end
    return can
end
B.EncodeRanks, B.DecodeRanks = encodeRanks, decodeRanks

---------------------------------------------------------------------------
-- Group roster: paladins and class counts (rebuilt on roster changes)
---------------------------------------------------------------------------
local classUnits = {}   -- [class] = { unit, ... }
local lastGood = {}     -- last good aura reading per unit: [unit] = { guid, [blessing] = expires (GetTime) }
B.classUnits = classUnits
B.members = {}   -- [player key] = { key, name, unit, class }
B.unitKey = {}   -- [unit] = player key
B.lacks = {}     -- [player key] = { blessing, ... } planned for him but not on him
B.unitHas = {}   -- [player key] = { has = { [blessing] = seconds left }, estimated }

local function addMember(unit, key, name, class)
    B.members[key] = { key = key, name = name, unit = unit, class = class }
    B.unitKey[unit] = key
end

-- a guest's talents (guild profile or inspect): Kings needs 10 points in
-- Protection – with fewer he cannot have it (unless he was seen giving it)
local function guestSkills(p)
    local pts = ns.SpecPoints(ns.Database.Member(p.key))
    if type(pts) ~= "string" then return end
    local trees = {}
    for n in pts:gmatch("%d+") do trees[#trees + 1] = tonumber(n) end
    p.can = p.can or {}
    if trees[2] and trees[2] < 10 and not ((p.can.kings or 0) > 0) then p.can.kings = 0 end
end

local function mine(p)
    p.addon, p.me = "lg", true
    p.can = B.OwnSkills()
    p.rank = B.OwnRanks()
    p.auraCan = B.OwnAuras()
    p.aura = B.OwnAura()
    p.set = ownSet()
    p.single, p.pinned = ownSingles()
    local char = ns.Database.Char()
    p.rev, p.revBy = tonumber(char.blessRev), char.blessRevBy
end

-- B.incomplete: a group member the game does not know yet (just joined: no
-- class, name "Unknown") – the roster is read again a moment later
-- the bench: raid groups from Settings().bench on (0 = off). Paladins there
-- keep their assignments; their group is only not counted or blessed.
function B.Benched(unit)
    local from = tonumber(B.Settings().bench) or 0
    if from < 2 or not ns.InRaid() then return false end
    local n = unit and tostring(unit):match("^raid(%d+)$")
    if not n then return false end
    local _, _, sub = ns.Call(GetRaidRosterInfo, tonumber(n))
    if ns.IsSecret(sub) then return false end
    sub = tonumber(sub)
    return sub ~= nil and sub >= from
end

function B.Rebuild()
    if B.test then return end
    wipe(classUnits)   -- (lastGood stays: it checks the GUID behind each unit)
    wipe(B.members); wipe(B.unitKey)
    B.incomplete = false
    local seen = {}
    local me = Names.Me()
    local unknown = UNKNOWNOBJECT or "Unknown"
    local count = 0
    for unit, key, name in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        count = count + 1
        if not class or name == unknown then B.incomplete = true end
        if class and name ~= unknown then
            -- the bench (raid groups from the option "bench" on) is not blessed or counted
            if not B.Benched(unit) then
                classUnits[class] = classUnits[class] or {}
                table.insert(classUnits[class], unit)
                addMember(unit, key, name, class)
            end
            if class == "PALADIN" then
                seen[key] = true
                local p = B.paladins[key] or { key = key, set = {}, can = {} }
                p.name, p.unit = name, unit
                if Names.Same(key, me) then mine(p) elseif not p.addon then guestSkills(p) end
                B.paladins[key] = p
            end
        end
    end
    -- solo paladin: show yourself too
    if not ns.InGroup() and isPaladin() then
        local p = B.paladins[me] or { key = me }
        mine(p)
        p.name, p.unit = Names.Unit("player"), "player"
        B.paladins[me] = p
        seen[me] = true
        local _, class = ns.Call(UnitClass, "player")
        if class then
            classUnits[class] = classUnits[class] or { "player" }
            addMember("player", me, p.name, class)
        end
    end
    for key in pairs(B.paladins) do if not seen[key] then B.paladins[key] = nil end end
    if ns.InGroup() and GetNumGroupMembers and count < (ns.Call(GetNumGroupMembers) or 0) then B.incomplete = true end
end

function B.PaladinList()
    local list = {}
    for _, p in pairs(B.paladins) do list[#list + 1] = p end
    table.sort(list, function(a, b)
        if (a.me or false) ~= (b.me or false) then return a.me == true end
        if (a.addon ~= nil) ~= (b.addon ~= nil) then return a.addon ~= nil end
        return a.key < b.key
    end)
    return list
end

function B.Me() return B.paladins[Names.Me()] end

-- may I change this paladin's assignment?
-- A paladin without any addon is planned by whoever leads, or by a paladin
-- with this addon (nobody else would; the plan reaches him by whisper).
function B.CanEdit(p)
    if not p then return false end
    if B.test then return true end
    if p.me then return true end
    if not ns.InGroup() then return false end
    if isGuest(p) and isPaladin() then return true end
    return ns.IsGroupLead("player") or p.free == true
end

-- may Smart assign plan him? Whoever may change him – and every paladin with this
-- addon the others with this addon (option "takeSmart" of the one who is planned):
-- with nobody allowed to touch the others, two Kings stayed two Kings
function B.CanPlan(p)
    if B.CanEdit(p) then return true end
    if not p or not ns.InGroup() or not isPaladin() then return false end
    return p.addon == "lg" and p.takes == true
end

---------------------------------------------------------------------------
-- Buff scan: who has which blessing (and how long it lasts)
---------------------------------------------------------------------------
local function auraBlessing(spellId, name)
    return (spellId and spellOf[spellId]) or (name and nameOf[name])
end

-- Reads the blessings on a unit. Returns out, reliable: in combat the game can
-- hide aura data (secret values); then the result is not trustworthy and the
-- caller keeps the last good reading instead of showing "nobody buffed".
-- from: optional table, filled with [blessing] = unit of the caster
local function unitBlessings(unit, out, from)
    wipe(out)
    if from then wipe(from) end
    local reliable = true
    for i = 1, 40 do
        local name, spellId, expires, source
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok or ns.IsSecret(a) then reliable = false; break end
            if type(a) ~= "table" then break end
            name, spellId, expires, source = a.name, a.spellId, a.expirationTime, a.sourceUnit
        else
            local ok, n, _, _, _, _, exp, src, _, _, id = pcall(UnitBuff, unit, i)
            if not ok or ns.IsSecret(n) then reliable = false; break end
            if not n then break end
            name, spellId, expires, source = n, id, exp, src
        end
        if ns.IsSecret(name) then name = nil end
        if ns.IsSecret(spellId) then spellId = nil end
        if ns.IsSecret(expires) then expires = nil end
        if ns.IsSecret(source) then source = nil end
        if name == nil and spellId == nil then
            reliable = false
        else
            local key = auraBlessing(spellId, name)
            if key and type(spellId) == "number" and not spellOf[spellId] then B.Learn(spellId, key, name) end
            if key then out[key] = (type(expires) == "number" and expires > 0) and (expires - GetTime()) or 3600 end
            if key and from and type(source) == "string" then from[key] = source end
        end
    end
    return out, reliable
end

-- dead or a ghost (a hidden answer counts as alive)
local function isDead(unit)
    local v = ns.Call(UnitIsDeadOrGhost, unit)
    return v == true or (v ~= nil and v ~= false and not ns.IsSecret(v) and v ~= 0)
end
B.IsDead = isDead
-- why nobody can bless him now: "dead", "offline" or nil
function B.Away(unit)
    if B.test then return unit == "lgtest-mage-5" and "offline" or nil end
    if not unit then return nil end
    if UnitIsConnected and ns.Call(UnitIsConnected, unit) == false then return "offline" end
    return isDead(unit) and "dead" or nil
end

local function rememberedBlessings(unit, out)
    wipe(out)
    local m = lastGood[unit]
    local guid = ns.Call(UnitGUID, unit)
    if not m or (guid and m.guid and m.guid ~= guid) then return out end
    local now = GetTime()
    for b, exp in pairs(m) do
        if b ~= "guid" and exp > now then out[b] = exp - now end
    end
    return out
end
local function remember(unit, has)
    local m = { guid = ns.Call(UnitGUID, unit) }
    local now = GetTime()
    for b, left in pairs(has) do m[b] = now + left end
    lastGood[unit] = m
end

---------------------------------------------------------------------------
-- Own casts: in combat the auras are hidden, so our own casts are the only
-- news. A player carries one blessing per paladin: whatever we cast on him
-- replaces the blessing we gave him before – also Protection, Freedom and
-- Sacrifice, which are not tracked themselves. Only the remembered state is
-- corrected; the next readable scan replaces it anyway.
---------------------------------------------------------------------------
local SHORT_IDS = { 1022, 5599, 10278, 1044, 6940, 20729 }   -- Protection, Freedom, Sacrifice
local shortNames
local function isShort(name)
    if type(name) ~= "string" then return false end
    if not shortNames then
        shortNames = {}
        for _, id in ipairs(SHORT_IDS) do
            local n = B.SpellName(id)
            if type(n) == "string" and n ~= "" then shortNames[n] = true end
        end
    end
    return shortNames[name] == true
end
local function isGreater(id)
    for _, b in ipairs(B.LIST) do
        for _, g in ipairs(b.greater) do if g == id then return true end end
    end
    return false
end
local function memo(unit)
    local guid = ns.Call(UnitGUID, unit)
    local m = lastGood[unit]
    if not m or (guid and m.guid and m.guid ~= guid) then
        m = { guid = guid }
        lastGood[unit] = m
    end
    return m
end
local function unitClass(unit)
    for class, units in pairs(classUnits) do
        for _, u in ipairs(units) do if u == unit then return class end end
    end
end
-- group unit (as used by the scan) for a name from the cast event
local function unitByName(name)
    if type(name) ~= "string" or name == "" or ns.IsSecret(name) then return nil end
    local key = Names.Key(Names.Strip and Names.Strip(name) or name)
    if not key then return nil end
    for _, units in pairs(classUnits) do
        for _, u in ipairs(units) do
            local n = Names.Unit(u)
            if n and (Names.Same(Names.Key(n), key) or Names.Same(Names.Key((n:match("^(%S+)"))), key)) then return u end
        end
    end
end

local pending   -- { unit, spell, at }: target of our next blessing cast
-- the bar knows its target when it is clicked (also in combat)
function B.NoteCastTarget(unit, spell)
    if B.test or type(unit) ~= "string" or type(spell) ~= "string" then return end
    pending = { unit = unit, spell = spell, at = GetTime() }
end

function B.OwnCast(unit, spellId)
    if B.test or not unit or not spellId then return false end
    local name = B.SpellName(spellId)
    local key = spellOf[spellId]
    if not key and not isShort(name) then return false end
    local class = unitClass(unit)
    if not class then return false end
    local me = B.Me()
    local mine = me and me.set and me.set[class]
    local targets = { unit }
    if key and isGreater(spellId) then targets = classUnits[class] or targets end
    local now = GetTime()
    for _, u in ipairs(targets) do
        local m = memo(u)
        if mine then m[mine] = nil end
        if key then m[key] = now + 3600 end
    end
    ns.Debounce("bless-scan", 0.3, B.Scan)
    return true
end

-- casts from macros or key binds: the target name of the cast event
ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, _, spellId)
    if unit ~= "player" or ns.IsSecret(spellId) or ns.IsSecret(target) or type(spellId) ~= "number" then return end
    if not isPaladin() then return end
    local name = B.SpellName(spellId)
    if not (spellOf[spellId] or isShort(name)) then return end
    if pending and GetTime() - pending.at < 1 and pending.spell == name then return end   -- the bar set it a moment ago
    local u = unitByName(target)
    if u then pending = { unit = u, spell = name, at = GetTime() } end
end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellId)
    if unit ~= "player" or ns.IsSecret(spellId) or type(spellId) ~= "number" then return end
    if not pending or GetTime() - pending.at > 8 then return end
    local name = B.SpellName(spellId)
    if not name or name ~= pending.spell then return end
    local u = pending.unit
    pending = nil
    ns.Safe(B.OwnCast, u, spellId)
end)
B.IsShortBlessing, B.UnitByName = isShort, unitByName
B.Memory = function(unit) return lastGood[unit] end

---------------------------------------------------------------------------
-- Paladins without the addon (no PallyPower either): nobody tells us what
-- they bless, but every blessing on a player names its caster. What a guest
-- gives most in a class counts as his assignment until someone plans him
-- (p.planned); a blessing seen from him means he knows it (Kings needs a talent).
---------------------------------------------------------------------------
local function sourceKey(source)
    if B.unitKey[source] then return B.unitKey[source] end
    local name = Names.Unit(source)
    return name and Names.Key(name)
end
-- returns true when the assignment of a guest changed (the counts need a new scan)
local function noteGuests(seen)
    local changedAny = false
    for key, classes in pairs(seen) do
        local p = B.paladins[key]
        if isGuest(p) then
            p.seen = p.seen or {}
            p.can = p.can or {}
            for class, count in pairs(classes) do
                local best
                for b, n in pairs(count) do
                    if not best or n > count[best] then best = b end
                    if (p.can[b] or 0) < 1 then p.can[b] = 1 end
                end
                p.seen[class] = best
            end
            if not p.planned then
                p.set = p.set or {}
                for class, b in pairs(p.seen) do
                    if p.set[class] ~= b then p.set[class] = b; changedAny = true end
                end
            end
        end
    end
    return changedAny
end

local scratch, fromScratch, lastSeen = {}, {}, {}
-- in a fight the game can leave single buffs out of the list: a blessing read
-- before and not run out is unknown then, not missing
local function leftOut(unit, has)
    if not ns.InCombat() or ns.Call(UnitIsUnit, unit, "player") == true then return false end
    for b in pairs(rememberedBlessings(unit, lastSeen)) do if not has[b] then return true end end
    return false
end
function B.Scan()
    if B.test then return B.TestScan() end
    B.lastScan = GetTime()
    learnNames()
    wipe(B.status)
    wipe(B.missing)
    wipe(B.lacks)
    wipe(B.unitHas)
    local guestSeen = {}   -- [paladin key] = { [class] = { [blessing] = players } }
    for class, units in pairs(classUnits) do
        -- want/units: who should have a blessing (a single from that paladin replaces his class blessing)
        local st = { total = 0, have = {}, left = {}, need = {}, want = {}, units = {} }
        for _, unit in ipairs(units) do
            if ns.Call(UnitExists, unit) then
                st.total = st.total + 1
                local key = B.unitKey[unit]
                local has, reliable = unitBlessings(unit, scratch, fromScratch)
                if reliable and leftOut(unit, has) then reliable = false end
                -- dead: every blessing is gone. In combat the remembered state
                -- would keep him green, so it is dropped (rebuffed after the rez).
                if not reliable and isDead(unit) then
                    lastGood[unit] = nil
                    has, reliable = wipe(scratch), true
                    wipe(fromScratch)
                end
                if reliable then
                    remember(unit, has)
                    for b, source in pairs(fromScratch) do
                        local pk = sourceKey(source)
                        if pk and isGuest(B.paladins[pk]) then
                            local c = guestSeen[pk] or {}
                            guestSeen[pk] = c
                            c[class] = c[class] or {}
                            c[class][b] = (c[class][b] or 0) + 1
                        end
                    end
                else
                    has = rememberedBlessings(unit, scratch); st.estimated = true
                end
                local copy = {}
                for b, left in pairs(has) do copy[b] = left end
                if key then B.unitHas[key] = { has = copy, estimated = not reliable } end
                B.CountUnit(st, unit, key, class, copy)
            end
        end
        B.status[class] = st
    end
    table.sort(B.missing, function(a, b) return a.key < b.key end)
    if noteGuests(guestSeen) then ns.Debounce("bless-scan", 0.3, B.Scan) end
    ns.Fire("LG_BLESSINGS")
end

-- adds one player to the class status and the missing list
function B.CountUnit(st, unit, key, class, has)
    local wantU = {}
    for _, p in pairs(B.paladins) do
        local b = gives(p, key, class)
        if b then wantU[b] = true end
    end
    local miss = {}
    for _, info in ipairs(B.LIST) do
        local b = info.key
        if wantU[b] then
            st.want[b] = (st.want[b] or 0) + 1
            st.units[b] = st.units[b] or {}
            table.insert(st.units[b], unit)
            if has[b] then
                st.have[b] = (st.have[b] or 0) + 1
                st.left[b] = math.min(st.left[b] or math.huge, has[b])
            else
                miss[#miss + 1] = b
                st.need[b] = st.need[b] or {}
                table.insert(st.need[b], unit)
            end
        end
    end
    if #miss > 0 then
        if key then B.lacks[key] = miss end
        local m = key and B.members[key]
        local name = (m and m.name) or Names.Unit(unit) or unit
        B.missing[#B.missing + 1] = { key = key or Names.Key(name), name = name, class = class, list = miss, unit = unit }
    end
end

-- players who should get blessing b in this class (count for a bar row / grid cell)
function B.Wanted(class, b)
    local st = B.status[class]
    if not st then return 0, 0 end
    return st.have[b] or 0, st.want[b] or 0
end

-- state of a single blessing: has (bool), seconds left, estimated, unit
function B.SingleState(key, b)
    local m = B.members[key]
    local u = B.unitHas[key]
    local left = u and u.has[b]
    return left ~= nil, left, u and u.estimated, m and m.unit
end

-- counts for the page header
function B.Summary()
    local pal, synced = 0, 0
    local pp = 0
    for _, p in pairs(B.paladins) do
        pal = pal + 1
        if p.addon then synced = synced + 1 end
        if p.addon == "pp" then pp = pp + 1 end
    end
    local dup = 0
    local given = {}
    for _, p in pairs(B.paladins) do
        for class, b in pairs(p.set or {}) do
            local k = class .. b
            if given[k] then dup = dup + 1 end
            given[k] = true
        end
    end
    return { paladins = pal, synced = synced, pallyPower = pp, missing = #B.missing, duplicates = dup }
end

---------------------------------------------------------------------------
-- Changing assignments
---------------------------------------------------------------------------
-- Every assignment carries a revision (server time of the change, and who
-- made it). The sync only takes a plan that is not older than the one we
-- have: a paladin who missed the raid lead's smart assign (combat, boss
-- fight) and answers with his old blessings no longer undoes it – the one
-- who made the newer plan sends it to him again instead.
local receiving = false   -- applying a plan from the sync: it keeps its revision
local function stamp(p, rev, by)
    p.rev, p.revBy = rev, by
    if p.me and not B.test then
        local char = ns.Database.Char()
        char.blessRev, char.blessRevBy = rev, by
    end
end
local smartRun = false    -- Smart assign is writing its plan
local function changed(p, quiet)
    if not receiving then stamp(p, ns.Now(), Names.Me()); p.smart = smartRun or nil end
    if p.me and not B.test then
        -- p.set usually IS the saved table (Rebuild): wiping it would lose
        -- every assignment, so copy only when they are different tables
        local saved = ownSet()
        if saved ~= p.set then
            wipe(saved)
            for class, b in pairs(p.set or {}) do saved[class] = b end
        end
        local single, pinned = ownSingles()
        if single ~= p.single then
            wipe(single)
            for k, b in pairs(p.single or {}) do single[k] = b end
        end
        if pinned ~= p.pinned then
            wipe(pinned)
            for k, v in pairs(p.pinned or {}) do pinned[k] = v end
        end
    end
    -- planned by hand or smart assign: what he was seen giving no longer overrides it
    if isGuest(p) then p.planned = true end
    if not quiet then B.Share(p) end
    ns.Debounce("bless-scan", 0.3, B.Scan)
    if ns.BlessingsBar then ns.BlessingsBar.Update() end
end

-- A class gets each blessing from one paladin only: picking one another
-- paladin gives this class swaps the two (when you may change him).
function B.Set(p, class, blessing)
    if not B.CanEdit(p) then return false end
    p.set = p.set or {}
    local other = B.TakenBy(p, class, blessing)
    if other then
        if not B.CanEdit(other) then
            ns.Print(L.BLESS_TAKEN:format(Names.Display(other.name or other.key), B.Name(blessing), ns.ClassName(class)))
            return false
        end
        other.set[class] = p.set[class]
        changed(other)
    end
    p.set[class] = blessing
    changed(p)
    return true
end

-- note behind a blessing in a cell menu: not known, or given by another paladin (swap)
function B.MenuNote(p, class, b)
    local can = p.can and p.can[b]
    if p.addon and can == 0 then return Theme.HexColor("muted", "  " .. L.BLESS_NOT_KNOWN) end
    local other = B.TakenBy(p, class, b)
    if other then return Theme.HexColor("muted", "  " .. L.BLESS_TAKEN_NOTE:format(Names.Display(other.name or other.key))) end
    return ""
end

-- blessings this paladin can cast (unknown skills: everything)
local function canCast(p, b)
    local can = p.can and p.can[b]
    return can == nil or can > 0
end
B.CanCast = canCast

-- the paladin who already gives this class blessing b (not p), or nil
function B.TakenBy(p, class, b)
    if not b then return nil end
    for _, o in pairs(B.paladins) do
        if o ~= p and o.set and o.set[class] == b then return o end
    end
end

-- Mouse wheel: next/previous blessing the paladin knows (then "none") and
-- no other paladin gives this class (one blessing per class only once;
-- a player can still get it twice through a single blessing).
-- Assignments change at once; the sync is sent once the wheel rests.
function B.Cycle(p, class, delta, keep)
    if not B.CanEdit(p) then return false end
    local options = {}
    for _, b in ipairs(B.LIST) do
        if canCast(p, b.key) and not B.TakenBy(p, class, b.key) then options[#options + 1] = b.key end
    end
    if not keep then options[#options + 1] = false end   -- the bar keeps its row
    if #options == 0 then return false end
    p.set = p.set or {}
    local current = p.set[class] or false
    local pos = keep and 0 or #options
    for i, v in ipairs(options) do if v == current then pos = i end end
    pos = ((pos - 1 + (delta < 0 and 1 or -1)) % #options) + 1
    p.set[class] = options[pos] or nil
    changed(p, true)
    ns.Debounce("bless-wheel-share", 1, function() B.Share(p) end)
    return true
end

-- Shift + mouse wheel: the whole row of a paladin – this class cycles, every
-- class in the group (solo: all) gets the same blessing.
function B.CycleRow(p, class, delta, keep)
    if not B.Cycle(p, class, delta, keep) then return false end
    local b = p.set[class]
    local solo = not ns.InGroup() and not B.test
    for _, c in ipairs(B.CLASSES) do
        -- a class that gets it from another paladin keeps what it has
        if (solo or (B.classUnits[c] and #B.classUnits[c] > 0) or c == class) and not B.TakenBy(p, c, b) then p.set[c] = b end
    end
    changed(p, true)
    ns.Debounce("bless-wheel-share", 1, function() B.Share(p) end)
    return true
end
local function shift() return IsShiftKeyDown and IsShiftKeyDown() and true or false end
-- wheel on a class: shift = whole row
function B.WheelClass(p, class, delta, keep)
    if shift() then return B.CycleRow(p, class, delta, keep) end
    return B.Cycle(p, class, delta, keep)
end

-- Single blessing for one player (replaces this paladin's class blessing on him).
-- Set by hand = pinned (Smart assign keeps it and plans around it). blessing nil removes it.
function B.SetSingle(p, key, blessing, auto)
    if not B.CanEdit(p) or type(key) ~= "string" then return false end
    p.single = p.single or {}
    p.pinned = p.pinned or {}
    p.single[key] = blessing or nil
    p.pinned[key] = (blessing and not auto) and true or nil
    changed(p)
    return true
end

-- mouse wheel on a player: his class blessing (no single), then every other
-- blessing this paladin knows as a single one (set by hand)
function B.CycleSingle(p, key, delta)
    if not B.CanEdit(p) or type(key) ~= "string" then return false end
    local m = B.members[key]
    local classB = m and p.set and p.set[m.class]
    local options = { false }
    for _, b in ipairs(B.LIST) do
        if canCast(p, b.key) and b.key ~= classB then options[#options + 1] = b.key end
    end
    if #options == 1 then return false end
    p.single = p.single or {}
    p.pinned = p.pinned or {}
    local pos = 1
    for i, v in ipairs(options) do if v == (p.single[key] or false) then pos = i end end
    pos = ((pos - 1 + (delta < 0 and 1 or -1)) % #options) + 1
    local b = options[pos] or nil
    p.single[key], p.pinned[key] = b, b and true or nil
    changed(p, true)
    ns.Debounce("bless-wheel-share", 1, function() B.Share(p) end)
    return true
end

-- singles of a paladin for players in the group, sorted by class and name
function B.Singles(p)
    local out = {}
    for key, b in pairs(p and p.single or {}) do
        local m = B.members[key]
        if m then out[#out + 1] = { key = key, blessing = b, member = m, pinned = p.pinned and p.pinned[key] or false } end
    end
    local order = {}
    for i, c in ipairs(B.CLASSES) do order[c] = i end
    table.sort(out, function(a, b)
        local ca, cb = order[a.member.class] or 99, order[b.member.class] or 99
        if ca ~= cb then return ca < cb end
        return a.key < b.key
    end)
    return out
end

-- removes every single blessing of one player (all paladins you may change)
function B.ClearSingles(key)
    local n = 0
    for _, p in ipairs(B.PaladinList()) do
        if p.single and p.single[key] and B.CanEdit(p) then
            p.single[key] = nil
            if p.pinned then p.pinned[key] = nil end
            changed(p)
            n = n + 1
        end
    end
    return n
end

-- what each paladin gives a player: { { p, blessing, single, classB } }
function B.GivenTo(key, class)
    local out = {}
    for _, p in ipairs(B.PaladinList()) do
        local single = p.single and p.single[key]
        local classB = p.set and p.set[class]
        if single or classB then out[#out + 1] = { p = p, blessing = single or classB, single = single ~= nil, classB = classB,
            pinned = single ~= nil and p.pinned ~= nil and p.pinned[key] == true } end
    end
    return out
end

function B.Clear(p)
    if not B.CanEdit(p) then return false end
    p.set, p.single, p.pinned = {}, {}, {}
    setAura(p, nil)
    changed(p)
    return true
end

---------------------------------------------------------------------------
-- Undo: what replaces a whole plan (Smart assign, also by itself; Clear; a
-- preset) remembers how the paladins it changed stood before. The last few
-- steps of this group; single changes by hand are no steps of their own.
---------------------------------------------------------------------------
local UNDO_MAX = 10
local undo, undoing = {}, false
local undonePlan   -- the plan the last undo went back to: Smart assign by itself leaves it
local function copyOf(t)
    local out = {}
    for k, v in pairs(t or {}) do out[k] = v end
    return out
end
local function planOf(p)
    local singles = {}
    for key, b in pairs(p.single or {}) do singles[#singles + 1] = key .. "=" .. b end
    table.sort(singles)
    return encode(p.set) .. "|" .. table.concat(singles, ",") .. "|" .. tostring(p.aura)
end
local function wholePlan()
    local plan = {}
    for _, p in ipairs(B.PaladinList()) do plan[#plan + 1] = p.key .. planOf(p) end
    table.sort(plan)
    return table.concat(plan, ";")
end
function B.ForgetUndo() wipe(undo); undonePlan = nil end
-- runs fn as one step; label = what the tooltip of the undo button names
function B.Step(label, fn, ...)
    if undoing then return fn(...) end
    local before = {}
    for key, p in pairs(B.paladins) do
        before[key] = { plan = planOf(p), set = copyOf(p.set), single = copyOf(p.single), pinned = copyOf(p.pinned), aura = p.aura, planned = p.planned }
    end
    undoing = true
    local ok, a, b = pcall(fn, ...)
    undoing = false
    local step, n = { label = label, paladins = {} }, 0
    for key, e in pairs(before) do
        local p = B.paladins[key]
        if p and planOf(p) ~= e.plan then step.paladins[key] = e; n = n + 1 end
    end
    if n > 0 then
        undo[#undo + 1] = step
        if #undo > UNDO_MAX then table.remove(undo, 1) end
    end
    if not ok then error(a, 0) end
    return a, b
end
-- what an undo would take back (label), or nil
function B.UndoLabel() return undo[#undo] and undo[#undo].label or nil end
function B.Undo()
    if InCombatLockdown and InCombatLockdown() then ns.Print(L.BLESS_WHEEL_COMBAT); return false end
    local step = table.remove(undo)
    if not step then return false end
    if not B.test then B.Rebuild() end
    local n = 0
    for key, e in pairs(step.paladins) do
        local p = B.paladins[key]
        if p and B.CanPlan(p) then
            p.set, p.single, p.pinned = clean(copyOf(e.set)), clean(copyOf(e.single)), copyOf(e.pinned)
            setAura(p, e.aura)
            -- (a paladin only Smart assign may change takes it as one)
            smartRun = not B.CanEdit(p)
            changed(p)
            smartRun = false
            p.planned = e.planned
            n = n + 1
        end
    end
    undonePlan = wholePlan()
    ns.Print(L.BLESS_UNDONE:format(step.label))
    return n > 0
end
-- Clear: every paladin you may change, as one step. Returns how many
function B.ClearAll()
    return B.Step(L.BLESS_CLEAR, function()
        local n = 0
        for _, p in ipairs(B.PaladinList()) do if B.Clear(p) then n = n + 1 end end
        return n
    end)
end

---------------------------------------------------------------------------
-- Changes from the bar's mouse wheel in combat. The secure buttons already
-- cast the new choice; here only the plan follows (bar texts, counts). The
-- other paladins hear of it once the fight is over.
---------------------------------------------------------------------------
local function shareAfterCombat(p)
    ns.AfterCombat("bless-combat-share", function() if B.paladins[p.key] then B.Share(p) end end)
end
function B.CombatSet(p, class, blessing)
    if not p or not class or not blessing then return end
    p.set = p.set or {}
    p.set[class] = blessing
    changed(p, true)
    shareAfterCombat(p)
end
-- blessing nil: back to his class blessing
function B.CombatSingle(p, key, blessing)
    if not p or type(key) ~= "string" then return end
    p.single, p.pinned = p.single or {}, p.pinned or {}
    p.single[key], p.pinned[key] = blessing or nil, blessing and true or nil
    changed(p, true)
    shareAfterCombat(p)
end

---------------------------------------------------------------------------
-- Presets: the whole plan (class blessings, singles and aura of every
-- paladin) under a name. Loading gives it back to every paladin in the group
-- you may change; paladins who are not there are named and skipped.
---------------------------------------------------------------------------
local function presetStore()
    local o = B.Settings()
    o.presets = o.presets or {}
    return o.presets
end
function B.PresetNames()
    local list = {}
    for name in pairs(presetStore()) do list[#list + 1] = name end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end
function B.Preset(name) return presetStore()[name] end
function B.SavePreset(name)
    name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return false end
    local pals, n = {}, 0
    for _, p in pairs(B.paladins) do
        if next(p.set or {}) or next(p.single or {}) or p.aura then
            pals[p.key] = { name = p.name, set = copyOf(p.set), single = copyOf(p.single), pinned = copyOf(p.pinned), aura = p.aura }
            n = n + 1
        end
    end
    if n == 0 then ns.Print(L.BLESS_PRESET_EMPTY); return false end
    presetStore()[name] = { saved = ns.Now(), paladins = pals }
    ns.Print(L.BLESS_PRESET_SAVED:format(name, n))
    return true
end
function B.DeletePreset(name)
    if presetStore()[name] == nil then return false end
    presetStore()[name] = nil
    ns.Print(L.BLESS_PRESET_DELETED:format(name))
    return true
end
-- returns how many paladins got their plan back
local loadPreset
function B.LoadPreset(name) return (B.Step(L.BLESS_PRESETS .. " · " .. tostring(name), loadPreset, name)) end
loadPreset = function(name)
    local pr = presetStore()[name]
    if not pr then return 0 end
    if ns.InCombat() then ns.Print(L.BLESS_WHEEL_COMBAT); return 0 end
    B.Rebuild()
    local done, away, locked = 0, {}, {}
    for key, e in pairs(pr.paladins or {}) do
        local p
        for k, q in pairs(B.paladins) do if Names.Same(k, key) then p = q end end
        local shown = Names.Display(e.name or key) or key
        if not p then away[#away + 1] = shown
        elseif not B.CanEdit(p) then locked[#locked + 1] = shown
        else
            p.set = clean(copyOf(e.set))
            p.single = clean(copyOf(e.single))
            -- (presets saved before 1.5.15 do not say which singles were set by hand: none)
            p.pinned = {}
            for k in pairs(e.pinned or {}) do if p.single[k] then p.pinned[k] = true end end
            setAura(p, e.aura)
            changed(p)
            done = done + 1
        end
    end
    ns.Print(L.BLESS_PRESET_LOADED:format(name, done))
    if #away > 0 then ns.Print(L.BLESS_PRESET_AWAY:format(table.concat(away, ", "))) end
    if #locked > 0 then ns.Print(L.BLESS_PRESET_LOCKED:format(table.concat(locked, ", "))) end
    return done
end
-- the presets menu (strip header, bar): load, save the current plan, delete
function B.PresetMenu(anchor)
    if not (ns.UI and ns.UI.OpenMenu) then return end
    local items = {}
    for _, name in ipairs(B.PresetNames()) do
        items[#items + 1] = { value = "load:" .. name, text = name }
    end
    if #items == 0 then items[#items + 1] = { value = "none", text = Theme.HexColor("muted", L.BLESS_PRESET_NONE) } end
    items[#items + 1] = { value = "save", text = Theme.HexColor("accent", L.BLESS_PRESET_SAVE) }
    for _, name in ipairs(B.PresetNames()) do
        items[#items + 1] = { value = "del:" .. name, text = Theme.HexColor("muted", L.BLESS_PRESET_DELETE:format(name)) }
    end
    ns.UI.OpenMenu(anchor, items, function(v)
        if v == "save" then
            ns.Share.Prompt(L.BLESS_PRESET_SAVE, L.BLESS_PRESET_SAVE_HINT, L.BLESS_PRESET_SAVE_BUTTON, function(text) return B.SavePreset(text) end)
        elseif v:find("^load:") then B.LoadPreset(v:sub(6))
        elseif v:find("^del:") then B.DeletePreset(v:sub(5)) end
    end, 220)
end

---------------------------------------------------------------------------
-- Smart assign: class blessings from what the players of each class play,
-- then single blessings for players who want something else than their
-- class gets (feral druid among restoration druids, a tank among holy
-- paladins). It starts fresh: every assignment you may change is replaced –
-- except singles set by hand, they stay and the rest is planned around them;
-- paladins you may not change keep their blessings and count as given. Only classes in the group get something.
---------------------------------------------------------------------------
-- rank of a blessing a paladin knows (0: unknown – guests without data)
local function rankOf(p, b) return (p and p.rank and p.rank[b]) or 0 end
B.RankOf = rankOf

-- Two or more paladins and no Kings from a paladin you may not
-- change: the editable paladin who knows Kings and has the weakest Might and
-- Wisdom ranks (ties: who gives Kings now) gives it to every class.
function B.KingsPaladin(edit, fixed, classes, W)
    local n = #edit
    for _, p in ipairs(fixed) do
        if next(p.set or {}) then n = n + 1 end
        for _, b in pairs(p.set or {}) do if b == "kings" then return nil end end
    end
    if n < 2 then return nil end
    local wanted = false
    for _, class in ipairs(classes) do if (W[class].kings or 0) > 0 then wanted = true end end
    if not wanted then return nil end
    local best, bestV
    for _, p in ipairs(edit) do
        if canCast(p, "kings") then
            local v = rankOf(p, "might") + rankOf(p, "wisdom")
            for _, b in pairs(p.set or {}) do if b == "kings" then v = v - 0.5; break end end
            if not bestV or v < bestV then best, bestV = p, v end
        end
    end
    return best
end

-- Three or more paladins: one gives Kings, one Might, one Wisdom – each to
-- every class that wants it, so nobody needs a single blessing; a fourth one
-- only gets an aura. kingsP: the Kings paladin (B.KingsPaladin) or nil.
-- Returns { [paladin key] = blessing }, or nil when this does not fit: fewer
-- than three paladins, or one you may not change gives a mix.
function B.Roles(edit, fixed, kingsP)
    local n, covered = #edit, {}
    for _, p in ipairs(fixed) do
        local only
        for _, b in pairs(p.set or {}) do
            if only and only ~= b then return nil end
            only = b
        end
        if only then n = n + 1; covered[only] = true end
    end
    if n < 3 then return nil end
    local roles, free = {}, {}
    if kingsP then roles[kingsP.key] = "kings" end
    for _, p in ipairs(edit) do if p ~= kingsP then free[#free + 1] = p end end
    -- how well p suits blessing b: his rank, then who gives it now
    local function fit(p, b)
        if not canCast(p, b) then return nil end
        local v = rankOf(p, b) * 2
        for _, have in pairs(p.set or {}) do if have == b then v = v + 1; break end end
        return v
    end
    -- the best pair for Might and Wisdom (one of them alone when only that is open)
    local best, bestV
    local none = {}
    local function options(b)
        local out = {}
        if not covered[b] then for _, p in ipairs(free) do if fit(p, b) then out[#out + 1] = p end end end
        out[#out + 1] = none
        return out
    end
    for _, m in ipairs(options("might")) do
        for _, w in ipairs(options("wisdom")) do
            if m == none or m ~= w then
                local v = (m ~= none and 1000 + fit(m, "might") or 0) + (w ~= none and 1000 + fit(w, "wisdom") or 0)
                if not bestV or v > bestV then best, bestV = { m, w }, v end
            end
        end
    end
    if best[1] ~= none then roles[best[1].key] = "might" end
    if best[2] ~= none then roles[best[2].key] = "wisdom" end
    return roles
end

---------------------------------------------------------------------------
-- Auras: one per paladin. An aura only reaches the paladin's own group (in a
-- raid his subgroup), so within a group no aura twice. Your own aura is the
-- one the bar casts (Settings auraSpell). Index = PallyPower's aura number.
---------------------------------------------------------------------------
B.AURA_KEYS = { "devotion", "retribution", "concentration", "shadow", "frost", "fire", "sanctity" }
-- smart assign: Devotion, Concentration, Retribution, the resistances, Sanctity
B.AURA_ORDER = { 1, 3, 2, 4, 5, 6, 7 }
function B.AuraName(i)
    local ids = B.AURAS[i]
    return ids and B.SpellName(ids[1]) or L["BLESS_AURA_" .. tostring(B.AURA_KEYS[i]):upper()]
end
function B.AuraIcon(i)
    local ids = B.AURAS[i]
    local get = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
    return ids and get and ns.Call(get, ids[1]) or 135893
end
function B.KnownAny(ids)
    for _, id in ipairs(ids or {}) do if known(id) then return true end end
    return ids and ids[1] and knownByName(ids[1]) or false
end
function B.OwnAuras()
    local out = {}
    for i, ids in ipairs(B.AURAS) do if B.KnownAny(ids) then out[i] = true end end
    return out
end
function B.OwnAura()
    local want = B.Settings().auraSpell
    for i, ids in ipairs(B.AURAS) do if ids[1] == want then return i end end
end
setAura = function(p, i)
    if not B.AURAS[i or 0] then i = nil end
    if p.me and not B.test then B.Settings().auraSpell = i and B.AURAS[i][1] or nil end
    p.aura = i
end
-- may this paladin use aura i (no data: every aura but the Sanctity talent)
local function auraCan(p, i)
    if p.auraCan then return p.auraCan[i] == true end
    return i ~= 7
end
B.AuraCan = auraCan
-- raid subgroup of a paladin (party / solo: 1)
function B.Subgroup(p)
    if B.test then return p and p.testGroup or 1 end
    local n = p and p.unit and tostring(p.unit):match("^raid(%d+)$")
    if not n then return 1 end
    local _, _, sub = ns.Call(GetRaidRosterInfo, tonumber(n))
    return tonumber(sub) or 1
end
-- the paladin in p's group who has aura i already (not p), or nil
function B.AuraTakenBy(p, i)
    if not i then return nil end
    local g = B.Subgroup(p)
    for _, o in pairs(B.paladins) do
        if o ~= p and o.aura == i and B.Subgroup(o) == g then return o end
    end
end
function B.SetAura(p, i)
    if not B.CanEdit(p) then return false end
    setAura(p, i)
    changed(p)
    return true
end
-- mouse wheel: the next aura he knows that nobody in his group has, then none
function B.CycleAura(p, delta)
    if not B.CanEdit(p) then return false end
    local options = {}
    for i in ipairs(B.AURAS) do
        if auraCan(p, i) and not B.AuraTakenBy(p, i) then options[#options + 1] = i end
    end
    options[#options + 1] = false
    local pos = #options
    for n, v in ipairs(options) do if v == (p.aura or false) then pos = n end end
    pos = ((pos - 1 + (delta < 0 and 1 or -1)) % #options) + 1
    setAura(p, options[pos] or nil)
    changed(p, true)
    ns.Debounce("bless-wheel-share", 1, function() B.Share(p) end)
    return true
end
-- smart assign: per group the auras in B.AURA_ORDER, each to a paladin who
-- knows it (who has it now first); auras of fixed paladins count as taken.
-- Returns { [paladin key] = aura index }
function B.SuggestAuras(edit, fixed)
    local out, groups = {}, {}
    for _, p in ipairs(edit) do
        local g = B.Subgroup(p)
        groups[g] = groups[g] or {}
        table.insert(groups[g], p)
    end
    for g, free in pairs(groups) do
        local taken = {}
        for _, p in ipairs(fixed) do if p.aura and B.Subgroup(p) == g then taken[p.aura] = true end end
        for _, i in ipairs(B.AURA_ORDER) do
            if not taken[i] and #free > 0 then
                local pick
                for n, p in ipairs(free) do
                    if auraCan(p, i) and (not pick or (p.aura == i and free[pick].aura ~= i)) then pick = n end
                end
                if pick then
                    out[free[pick].key] = i
                    taken[i] = true
                    table.remove(free, pick)
                end
            end
        end
    end
    return out
end

local function weights(members)
    local w = {}
    for _, m in ipairs(members) do
        local n = #m.wishes
        for i, b in ipairs(m.wishes) do w[b] = (w[b] or 0) + (n - i + 1) end
    end
    return w
end
local function ordered(w)
    local list = {}
    for b, v in pairs(w) do if v > 0 then list[#list + 1] = b end end
    table.sort(list, function(a, b)
        if w[a] ~= w[b] then return w[a] > w[b] end
        return B.BY_KEY[a].order < B.BY_KEY[b].order
    end)
    return list
end

-- group members by class with what they play: { [class] = { { key, unit, kind, wishes } } }
-- Only classes that are really there (solo: only yourself – Rebuild puts you
-- into classUnits); a class joining later is filled in by FillNew.
function B.GroupWishes()
    local members, classes = {}, {}
    for _, class in ipairs(B.CLASSES) do
        local units = classUnits[class]
        if units and #units > 0 then
            classes[#classes + 1] = class
            members[class] = {}
            for _, unit in ipairs(units) do
                local key = B.unitKey[unit]
                local kind, source = B.UnitType(unit, key, class)
                table.insert(members[class], { key = key, unit = unit, kind = kind, source = source, wishes = B.Wishes(kind, class) })
            end
        end
    end
    return members, classes
end

-- every order of a list (up to 6 entries; more keep the given order)
local function permutations(list)
    if #list > 6 then return { list } end
    local out = {}
    local function walk(rest, acc)
        if #rest == 0 then out[#out + 1] = acc; return end
        for i = 1, #rest do
            local r, a = {}, {}
            for j, v in ipairs(rest) do if j ~= i then r[#r + 1] = v end end
            for _, v in ipairs(acc) do a[#a + 1] = v end
            a[#a + 1] = rest[i]
            walk(r, a)
        end
    end
    walk(list, {})
    return out
end

-- onlyMe: change only your own assignments (first start of the bar).
-- Two paladins: one gives Kings to everyone (and nothing else), the other one
-- Might or Wisdom per class and every single blessing. Three or more: one
-- Kings, one Might, one Wisdom (B.Roles), no singles.
-- Otherwise (one paladin, nobody knows Kings, someone you may not change gives
-- a mix) – class blessings: the paladins take turns per class, each giving the best
-- wish nobody gives yet – so the first one gives every class its own blessing
-- (Might or Wisdom), the second Kings. The order of the paladins is the one
-- that covers the most wishes (Kings goes to whoever knows it); ties keep what
-- is set now. No class gets the same blessing twice.
-- Singles: a player whose wishes differ from his class (feral druid among
-- restoration druids, a retribution paladin among holy ones) gets from a
-- paladin whose blessing he does not want or already has the best wish still
-- open. Paladins you may not change count as given. A paladin whose singles
-- cover a whole class with one blessing gives it as the class blessing instead.
-- Whoever clicks gets the same plan: the paladins are taken by name (not
-- yourself first), and a second click without changes in the raid changes
-- nothing. Returns true and how many paladins got a new plan (0: it stood).
-- What a plan gives: every player's wishes (the first counts most) that are covered once
local function worth(all, members, classes, setOf, singleOf)
    local v, twice = 0, 0
    for _, class in ipairs(classes) do
        for _, m in ipairs(members[class]) do
            local got = {}
            for _, p in ipairs(all) do
                local b = (m.key and singleOf(p)[m.key]) or setOf(p)[class]
                if b then
                    if got[b] then twice = twice + 1 end
                    got[b] = true
                end
            end
            for i, b in ipairs(m.wishes) do if got[b] then v = v + #m.wishes - i + 1 end end
        end
    end
    return v, twice
end
-- mode true: only yourself (see above); "auto": the check that runs by itself – paladins
-- without an addon keep what they give (nobody is whispered), and the plan is only taken
-- when it is better than what is set.
function B.Suggest(mode)
    local onlyMe, auto = mode == true, mode == "auto"
    local list = {}
    for _, p in ipairs(B.PaladinList()) do if B.CanPlan(p) or not ns.InGroup() then list[#list + 1] = p end end
    if #list == 0 then return false end
    local all = B.PaladinList()
    table.sort(all, function(a, b) return a.key < b.key end)
    local members, classes = B.GroupWishes()
    local function editable(p)
        if onlyMe then return p.me end
        if auto and isGuest(p) then return false end
        return B.CanPlan(p)
    end

    local edit, fixed, new = {}, {}, {}
    for _, p in ipairs(all) do
        if editable(p) then
            edit[#edit + 1] = p
            new[p.key] = {}
        else
            fixed[#fixed + 1] = p
            local copy = {}
            for class, b in pairs(p.set or {}) do copy[class] = b end
            new[p.key] = copy
        end
    end
    local W, order = {}, {}
    for _, class in ipairs(classes) do
        W[class] = weights(members[class])
        order[class] = ordered(W[class])
    end
    -- two or more paladins: one of them gives Kings to every class
    -- (like PallyPower) – the one who knows it with the weakest Might and
    -- Wisdom, so the strong ranks stay free for the class blessings
    local perms, given = edit, fixed
    -- (not on the first start of the bar: every new paladin would pick himself)
    local kingsP = not onlyMe and B.KingsPaladin(edit, fixed, classes, W) or nil
    if kingsP then
        perms, given = {}, { kingsP }
        for _, p in ipairs(edit) do if p ~= kingsP then perms[#perms + 1] = p end end
        for _, p in ipairs(fixed) do given[#given + 1] = p end
        for _, class in ipairs(classes) do
            if (W[class].kings or 0) > 0 then new[kingsP.key][class] = "kings" end
        end
    end
    -- three or more: one blessing per paladin
    local roles = not onlyMe and B.Roles(edit, fixed, kingsP) or nil
    if roles then
        perms = {}
        for _, p in ipairs(edit) do
            local b = roles[p.key]
            new[p.key] = {}
            for _, class in ipairs(classes) do
                if b and (W[class][b] or 0) > 0 then new[p.key][class] = b end
            end
        end
    end
    -- class blessings for one order of the editable paladins (out = nil: only
    -- the score). Higher ranks score a little more: of two paladins the one
    -- with Might rank 7 gives Might, not the one with rank 2.
    local function fill(perm, out)
        local score = 0
        for _, class in ipairs(classes) do
            local taken = {}
            for _, p in ipairs(given) do
                local b = new[p.key][class]
                if b then taken[b] = true end
            end
            for _, p in ipairs(perm) do
                local pick
                for _, b in ipairs(order[class]) do
                    if not taken[b] and canCast(p, b) then pick = b; break end
                end
                if pick then
                    taken[pick] = true
                    score = score + W[class][pick] * 100 + rankOf(p, pick) * 2
                    if p.set and p.set[class] == pick then score = score + 1 end
                end
                if out then out[p.key][class] = pick end
            end
        end
        return score
    end
    local best, bestScore
    for _, perm in ipairs(permutations(perms)) do
        local score = fill(perm)
        if not bestScore or score > bestScore then best, bestScore = perm, score end
    end
    fill(best or perms, new)

    -- singles start fresh; those of paladins we may not change stay, and those
    -- set by hand for somebody in the group (byHand: [player key] = true)
    local singles, pins, byHand = {}, {}, {}
    for _, p in ipairs(all) do
        local s, pin = {}, {}
        if not editable(p) then
            for key, b in pairs(p.single or {}) do s[key] = b end
        else
            for key in pairs(p.pinned or {}) do
                local b = p.single and p.single[key]
                if b and canCast(p, b) and (B.members[key] or ns.UnitForKey(key)) then
                    s[key], pin[key], byHand[key] = b, true, true
                end
            end
        end
        singles[p.key], pins[p.key] = s, pin
    end
    for _, class in ipairs(classes) do
        for _, m in ipairs(members[class]) do
            -- (one blessing per paladin: only who has one by hand needs a look)
            if m.key and (not roles or byHand[m.key]) then
                local function locked(p) return not editable(p) or pins[p.key][m.key] end
                -- as many wishes as paladins can give him: one paladin = his first wish only
                local givers = #edit
                for _, p in ipairs(fixed) do
                    if singles[p.key][m.key] or new[p.key][class] then givers = givers + 1 end
                end
                local rank = {}
                for i, b in ipairs(m.wishes) do rank[b] = i end
                local covered, redo, idle = {}, {}, {}
                -- what he surely gets first
                for _, p in ipairs(all) do
                    if locked(p) then
                        local b = singles[p.key][m.key] or new[p.key][class]
                        if b and rank[b] then covered[b] = true end
                    end
                end
                for _, p in ipairs(edit) do
                    if not locked(p) then
                        local b = new[p.key][class]
                        if p == kingsP then
                            -- only Kings, never a single – unless he has Kings from another one by hand
                            if byHand[m.key] and covered.kings then redo[#redo + 1] = p else covered[b or 0] = true end
                        elseif not b then idle[#idle + 1] = p
                        elseif rank[b] and rank[b] <= givers and not covered[b] then covered[b] = true
                        else redo[#redo + 1] = p end
                    end
                end
                -- open wishes: first from paladins giving him something unwanted or doubled, then from idle ones
                local used = {}
                for i, b in ipairs(m.wishes) do
                    if not covered[b] then
                        -- the highest rank among those giving him something unwanted, else among the idle ones
                        local pick
                        for _, group in ipairs({ redo, idle }) do
                            for _, p in ipairs(group) do
                                -- an idle paladin only helps within the wishes there are givers for
                                local isIdle = not new[p.key][class]
                                if not used[p] and canCast(p, b) and (i <= givers or not isIdle)
                                    and (not pick or rankOf(p, b) > rankOf(pick, b)) then pick = p end
                            end
                            if pick then break end
                        end
                        if pick then
                            if b ~= new[pick.key][class] then singles[pick.key][m.key] = b end
                            used[pick], covered[b] = true, true
                        end
                    end
                end
            end
        end
    end
    -- singles that cover a whole class with the same blessing (one player in
    -- the class, or all want the same): that is the class blessing then
    for _, class in ipairs(classes) do
        for _, p in ipairs(edit) do
            local same
            for _, m in ipairs(members[class]) do
                local b = m.key and not pins[p.key][m.key] and singles[p.key][m.key]
                if not b or (same and b ~= same) then same = nil; break end
                same = b
            end
            if same then
                for _, o in ipairs(all) do
                    if o ~= p and new[o.key][class] == same then same = nil; break end
                end
            end
            if same then
                new[p.key][class] = same
                for _, m in ipairs(members[class]) do singles[p.key][m.key] = nil end
            end
        end
    end
    -- auras: one per paladin, none twice in a (raid) group; not on the first
    -- start of the bar (onlyMe), where your own pick stays
    local auras = not onlyMe and B.SuggestAuras(edit, fixed) or {}
    if auto then
        local was, wasTwice = worth(all, members, classes, function(p) return p.set or {} end, function(p) return p.single or {} end)
        local is, isTwice = worth(all, members, classes, function(p) return new[p.key] end, function(p) return singles[p.key] end)
        if is < was or (is == was and isTwice >= wasTwice) then return true, 0 end
    end
    local guests, count = {}, 0
    smartRun = not onlyMe
    for _, p in ipairs(all) do
        if editable(p) then
            local before = planOf(p)
            p.set = new[p.key]
            p.single, p.pinned = singles[p.key], pins[p.key]
            if not onlyMe then setAura(p, auras[p.key]) end
            if not p.addon and not p.me then p.planned = true end
            -- unchanged: nothing is sent and the revision stays
            if planOf(p) ~= before then
                count = count + 1
                if not p.addon and not p.me then guests[#guests + 1] = p end
                changed(p)
            end
        end
    end
    smartRun = false
    if not onlyMe and #guests > 0 and B.Settings().whisperGuests then B.WhisperGuests(guests) end
    return true, count
end

-- the Smart assign button (page, bar, quick window, raid menu, key binding)
function B.SmartAssign()
    if InCombatLockdown and InCombatLockdown() then ns.Print(L.BLESS_WHEEL_COMBAT); return false end
    local ok, count = B.Step(L.BLESS_SMART, B.Suggest)
    if not ok then ns.Print(L.BLESS_CANT_EDIT)
    elseif count == 0 then ns.Print(L.BLESS_SUGGEST_SAME)
    else ns.Print(L.BLESS_SUGGESTED) end
    -- who keeps his own plan (an older version, or he does not take it)
    local locked = {}
    for _, p in ipairs(ok and B.PaladinList() or {}) do
        if not B.CanPlan(p) and next(p.set or {}) then locked[#locked + 1] = Names.Display(p.name or p.key) end
    end
    if #locked > 0 then ns.Print(L.BLESS_SMART_LOCKED:format(table.concat(locked, ", "))) end
    return ok
end

-- By itself: a paladin joined or left, or a class gets a blessing twice. One paladin
-- with this addon does it for all (the first by name), a moment later, so that the
-- plans of the others are here. A plan that is as good is never touched.
local function paladinSig()
    local keys = {}
    for key in pairs(B.paladins) do keys[#keys + 1] = key end
    table.sort(keys)
    return table.concat(keys, ","), #keys
end
local function classTwice()
    for _, class in ipairs(B.CLASSES) do
        local seen = {}
        if classUnits[class] and #classUnits[class] > 0 then
            for _, p in pairs(B.paladins) do
                local b = p.set and p.set[class]
                if b then
                    if seen[b] then return true end
                    seen[b] = true
                end
            end
        end
    end
    return false
end
local lastPlan, lastPlanAt
function B.AutoCheck()
    if B.test or not enabled() or not isPaladin() or not ns.InGroup() or B.Settings().autoSmart == false then return false end
    if InCombatLockdown and InCombatLockdown() then ns.AfterCombat("bless-auto", B.AutoSoon); return false end
    B.Rebuild()
    if B.incomplete then return false end
    local char = ns.Database.Char()
    local sig, count = paladinSig()
    if count < 2 then char.blessPals = sig; return false end
    if sig == char.blessPals and not classTwice() then return false end
    local first
    for key, p in pairs(B.paladins) do
        -- (not one who is offline or has this switched off: the next one does it)
        local there = p.me or (p.addon == "lg" and p.auto and not (UnitIsConnected and p.unit and ns.Call(UnitIsConnected, p.unit) == false))
        if there and (not first or key < first) then first = key end
    end
    char.blessPals = sig
    if first ~= Names.Me() then return false end
    if undonePlan and undonePlan == wholePlan() then return false end
    local _, changedN = B.Step(L.BLESS_AUTO_SMART, B.Suggest, "auto")
    if (changedN or 0) == 0 then return false end
    -- (somebody who always answers with his old plan: not again and again)
    local plan = wholePlan()
    if plan ~= lastPlan or GetTime() - (lastPlanAt or -999) > 300 then ns.Print(L.BLESS_AUTO_DONE) end
    lastPlan, lastPlanAt = plan, GetTime()
    return true
end
function B.AutoSoon()
    if B.test or not isPaladin() or not ns.InGroup() then return end
    -- (after our own plan: time for the answers, no quick back and forth)
    local wait = math.max(8, (lastPlanAt or -999) + 30 - GetTime())
    ns.Debounce("bless-auto", wait, function() ns.Safe(B.AutoCheck) end)
end

---------------------------------------------------------------------------
-- New in the group: a class you do not bless yet gets a blessing from you
-- right away (own assignments only, option "autoNew"). Your main blessing if
-- the class wants it, else the best wish no other paladin gives that class
-- (main blessings of other addon paladins are left to them – they fill in too).
---------------------------------------------------------------------------
local function mainBlessing(p)
    local count, best = {}, nil
    for _, b in pairs(p.set or {}) do count[b] = (count[b] or 0) + 1 end
    for _, info in ipairs(B.LIST) do
        local n = count[info.key]
        if n and (not best or n > count[best]) then best = info.key end
    end
    return best
end
B.MainBlessing = mainBlessing

-- classes: { [class] = true }; returns { [class] = blessing } of what was filled in
function B.FillNew(classes)
    local me = B.Me()
    if not me or not me.me or not (ns.InGroup() or B.test) or B.Settings().autoNew == false or not classes then return nil end
    me.can = B.test and me.can or B.OwnSkills()
    local myMain = mainBlessing(me)
    local othersMain = {}
    for _, p in pairs(B.paladins) do
        if not p.me and p.addon == "lg" then local m = mainBlessing(p); if m then othersMain[m] = true end end
    end
    local members = B.GroupWishes()
    local filled = {}
    for _, class in ipairs(B.CLASSES) do
        local units = classUnits[class]
        if classes[class] and units and #units > 0 and not (me.set and me.set[class]) then
            local taken = {}
            for _, p in pairs(B.paladins) do
                if not p.me and p.set and p.set[class] then taken[p.set[class]] = true end
            end
            local order = ordered(weights(members[class] or {}))
            local wanted = {}
            for _, b in ipairs(order) do wanted[b] = true end
            local pick
            if myMain and wanted[myMain] and not taken[myMain] and canCast(me, myMain) then pick = myMain end
            -- never the main blessing of another paladin (Kings of the Kings
            -- paladin): every paladin fills in at the same moment, he takes it
            if not pick then
                for _, b in ipairs(order) do
                    if not taken[b] and canCast(me, b) and not othersMain[b] then pick = b; break end
                end
            end
            if pick then
                me.set = me.set or {}
                me.set[class] = pick
                filled[class] = pick
            end
        end
    end
    if not next(filled) then return nil end
    changed(me)
    local parts = {}
    for _, class in ipairs(B.CLASSES) do
        if filled[class] then parts[#parts + 1] = ns.ClassName(class) .. ": " .. B.Name(filled[class]) end
    end
    ns.Print(L.BLESS_NEW_CLASS:format(table.concat(parts, ", ")))
    return filled
end

---------------------------------------------------------------------------
-- Telling people: whisper each paladin, announce in the group
---------------------------------------------------------------------------
-- Chat lines stay plain ASCII (the chat font of other players has no arrows or
-- dashes); colored = class colors for lines only printed for you.
local function describe(set, colored)
    local byB = {}
    for _, class in ipairs(B.CLASSES) do
        local b = set and set[class]
        if b and classUnits[class] then
            byB[b] = byB[b] or {}
            local cname = ns.ClassName(class)
            table.insert(byB[b], colored and ("|c%s%s|r"):format(ns.ClassHex(class), cname) or cname)
        end
    end
    local parts = {}
    for _, b in ipairs(B.LIST) do
        if byB[b.key] then parts[#parts + 1] = B.Name(b.key) .. ": " .. table.concat(byB[b.key], ", ") end
    end
    return #parts > 0 and table.concat(parts, colored and "  |cff808080·|r  " or " / ") or nil
end
B.Describe = describe
-- singles of a paladin as one line ("Single Might: Dyaxler, Borin / Single Kings: Jory"), nil without
local function describeSingles(p, colored)
    local byB = {}
    for _, s in ipairs(B.Singles(p)) do
        byB[s.blessing] = byB[s.blessing] or {}
        local name = Names.Display(s.member.name)
        table.insert(byB[s.blessing], colored and ns.ColorName(s.member.name, s.member.class) or name)
    end
    local parts = {}
    for _, b in ipairs(B.LIST) do
        if byB[b.key] then parts[#parts + 1] = L.BLESS_SINGLE_LINE:format(B.Name(b.key)) .. ": " .. table.concat(byB[b.key], ", ") end
    end
    if #parts == 0 then return nil end
    local text = table.concat(parts, colored and "  |cff808080·|r  " or " / ")
    return (not colored and #text > 240) and (text:sub(1, 237) .. "...") or text
end
B.DescribeSingles = describeSingles

-- one paladin's blessings as chat lines (class blessings, singles)
-- "... / Aura: Devotion Aura" behind a paladin's line
local function withAura(text, p)
    if not p.aura then return text end
    local a = L.BLESS_AURA_LINE:format(B.AuraName(p.aura) or "?")
    return text and (text .. " / " .. a) or a
end
local function whisperLines(p)
    local text, single = withAura(describe(p.set), p), describeSingles(p)
    if not (text or single) then return nil end
    local msg = ns.Messages.Format("blessWhisper", { blessings = text or single, player = Names.Display(p.name) })
    return msg, text and single or nil
end

function B.WhisperAll()
    local n = 0
    for _, p in ipairs(B.PaladinList()) do
        local msg, extra = whisperLines(p)
        if msg and not p.me then
            if B.test then
                ns.Print(L.TEST_TAG .. " " .. ns.ColorName(p.name, "PALADIN") .. ": " .. (describe(p.set, true) or describeSingles(p, true)))
                if extra then ns.Print(L.TEST_TAG .. " " .. ns.ColorName(p.name, "PALADIN") .. ": " .. describeSingles(p, true)) end
            else
                ns.SendChat(msg, "WHISPER", p.name)
                if extra then ns.SendChat(extra, "WHISPER", p.name) end
            end
            n = n + 1
        end
    end
    ns.Print(L.BLESS_WHISPERED:format(n))
end

-- paladins without the addon learn their part by whisper after smart assign
-- (waits for the end of combat; option "whisperGuests")
function B.WhisperGuests(list)
    local n = 0
    for _, p in ipairs(list) do
        local msg, extra = whisperLines(p)
        if msg and p.name then
            if B.test then
                ns.Print(L.TEST_TAG .. " " .. L.BLESS_WHISPER_TO:format(ns.ColorName(p.name, "PALADIN"), describe(p.set, true) or describeSingles(p, true) or ""))
            else
                ns.SendChatAuto("bless-guest-" .. p.key, msg, "WHISPER", p.name)
                if extra then ns.SendChatAuto("bless-guest2-" .. p.key, extra, "WHISPER", p.name) end
            end
            n = n + 1
        end
    end
    if n > 0 then ns.Print(L.BLESS_GUESTS_WHISPERED:format(n)) end
    return n
end

function B.Announce()
    if B.test then
        ns.Print(L.TEST_TAG .. " " .. L.BLESS_ANNOUNCE_HEAD)
        for _, p in ipairs(B.PaladinList()) do
            local name = ns.ColorName(p.name, "PALADIN")
            local text = withAura(describe(p.set, true), p)
            if text then ns.Print(L.TEST_TAG .. " " .. name .. "  " .. text) end
            local single = describeSingles(p, true)
            if single then ns.Print(L.TEST_TAG .. " " .. name .. "  " .. single) end
        end
        return
    end
    local channel, target = B.AnnounceTarget()
    if not channel then return end
    local function send(text) ns.SendChat(text, channel, target) end
    send(L.BLESS_ANNOUNCE_HEAD)
    for _, p in ipairs(B.PaladinList()) do
        local text = withAura(describe(p.set), p)
        if text then send(("%s - %s"):format(Names.Display(p.name), text)) end
        local single = describeSingles(p)
        if single then send(("%s - %s"):format(Names.Display(p.name), single)) end
    end
end

-- where "Announce" writes (option "announce"): the group (raid / party), a raid
-- warning (lead and assists; else the raid) or a chat channel by name.
-- Returns chat type and target, nil (with a message) when it cannot.
function B.AnnounceTarget()
    local o = B.Settings()
    if o.announce == "channel" then
        local name = tostring(o.announceChannel or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local id = name ~= "" and GetChannelName and ns.Call(GetChannelName, name)
        if type(id) == "number" and id > 0 then return "CHANNEL", id end
        ns.Print(L.BLESS_ANNOUNCE_NO_CHANNEL:format(name ~= "" and name or "?"))
        return nil
    end
    if not ns.InGroup() then ns.Print(L.NOT_IN_GROUP); return nil end
    if o.announce == "rw" and ns.InRaid() and ns.IsGroupLead("player") then return "RAID_WARNING" end
    return ns.InRaid() and "RAID" or "PARTY"
end

---------------------------------------------------------------------------
-- Sync: own protocol ("BL") plus PallyPower ("PLPWR")
---------------------------------------------------------------------------
local PP = "PLPWR"
local PP_CLASSES = { "WARRIOR", "ROGUE", "PRIEST", "DRUID", "PALADIN", "HUNTER", "MAGE", "WARLOCK", "SHAMAN" }
-- 4 = Salvation (not a blessing on Forever), 7 = Sacrifice: kept as they are
local PP_BLESS = { ["1"] = "wisdom", ["2"] = "might", ["3"] = "kings" }
local PP_DIGIT = { wisdom = "1", might = "2", kings = "3" }
local PP_SKILLS = { "wisdom", "might", "kings", false, false, false }   -- order of the skill pairs in SELF
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then ns.Call(C_ChatInfo.RegisterAddonMessagePrefix, PP) end
local senderMayAssign   -- defined below

-- PallyPower runs on this client itself: it speaks for us, we only listen
local function ppSelfLoaded()
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return loaded and ns.Call(loaded, "PallyPower") and true or false
end
local function ppSend() return B.Settings().ppSync and not ppSelfLoaded() end
local function ppRead() return B.Settings().ppRead end

-- 9 class digits plus the unused tenth; digits this addon does not know
-- (4–9: none of them is a blessing on Forever) stay as they were
local function ppSet(set, other)
    local out = {}
    for i, class in ipairs(PP_CLASSES) do
        out[i] = (set and PP_DIGIT[set[class]]) or (other and other[class]) or "n"
    end
    return table.concat(out) .. "n"
end
-- reads 9 class digits: known blessings, other digits kept apart
local function ppParse(text)
    local set, other = {}, {}
    for i, class in ipairs(PP_CLASSES) do
        local c = text:sub(i, i)
        if PP_BLESS[c] then set[class] = PP_BLESS[c] elseif c:find("^[4-9]$") then other[class] = c end
    end
    return set, other
end
-- own skills: highest known rank (hex) and a talent digit per blessing
local function ppSkills()
    local out = {}
    for _, key in ipairs(PP_SKILLS) do
        local rank = key and B.OwnRank(key) or 0
        out[#out + 1] = rank > 0 and ("%x0"):format(rank) or "nn"
    end
    return table.concat(out)
end
-- own auras for PallyPower ("ASELF"): rank and talent per aura, then the aura
local function ppAuras(p)
    local out = {}
    for i in ipairs(B.AURAS) do out[i] = (p.auraCan and p.auraCan[i]) and "10" or "nn" end
    return table.concat(out) .. "@" .. tostring(p.aura or 0)
end
B.PPSet, B.PPParse, B.PPSkills, B.PPAuras = ppSet, ppParse, ppSkills, ppAuras

-- PallyPower single blessings: "NASSIGN <paladin> <class no.> <player> <digit>", names with
-- "_" instead of the space, up to five per message joined by "@"; digit 0 = removed
local PP_CLASS_NO = {}
for i, c in ipairs(PP_CLASSES) do PP_CLASS_NO[c] = i end
local function wire(name) return (tostring(name or ""):gsub(" ", "_")) end
local function unwire(name) return (tostring(name or ""):gsub("_", " ")) end
function B.PPSingles(p)
    local list, now = {}, {}
    local pname = wire(p.name or Names.Display(p.key))
    for key, b in pairs(p.single or {}) do
        local m = B.members[key]
        local digit, no = PP_DIGIT[b], m and PP_CLASS_NO[m.class]
        if m and digit and no then
            list[#list + 1] = ("%s %d %s %s"):format(pname, no, wire(m.name), digit)
            now[key] = no
        end
    end
    -- removed since the last message: digit 0
    for key, no in pairs(p.ppSent or {}) do
        local m = B.members[key]
        if not now[key] and m then list[#list + 1] = ("%s %d %s 0"):format(pname, no, wire(m.name)) end
    end
    table.sort(list)
    local out = {}
    for i = 1, #list, 5 do out[#out + 1] = "NASSIGN " .. table.concat(list, "@", i, math.min(i + 4, #list)) end
    return out, now
end
local function sendPPSingles(p, channel)
    local msgs, now = B.PPSingles(p)
    p.ppSent = now
    for _, m in ipairs(msgs) do Comm.SendRaw(PP, m, channel, { priority = "normal" }) end
end

function B.Share(p)
    if B.test then return end
    if not ns.InGroup() or not enabled() then return end
    local me = Names.Me()
    p = p or B.Me()
    if not p then return end
    local mine = Names.Same(p.key, me)
    Comm.Send("BL", { p = p.key, s = encode(p.set), i = encodeSingles(p), c = mine and encodeSkills(p.can) or nil, f = mine and (B.Settings().freeAssign and 1 or nil) or nil,
        sm = p.smart and 1 or nil, ts = mine and B.Settings().takeSmart ~= false and 1 or nil,
        as = mine and B.Settings().autoSmart ~= false and 1 or nil,
        r = mine and encodeRanks(p.rank) or nil, ak = mine and encodeAuraCan(p.auraCan) or nil, a = p.aura or 0,
        v = p.rev or 0, vb = p.rev and p.revBy or nil },
        "GROUP", { priority = "alert" })
    -- PallyPower users (guests without this addon) see it too
    local channel = ns.GroupChannel()
    if channel and ppSend() then
        if mine then
            if not isPaladin() then return end
            Comm.SendRaw(PP, "SELF " .. ppSkills() .. "@" .. ppSet(p.set), channel, { priority = "normal" })
            Comm.SendRaw(PP, "ASELF " .. ppAuras(p), channel, { priority = "normal" })
            sendPPSingles(p, channel)
            Comm.SendRaw(PP, "FREEASSIGN " .. (B.Settings().freeAssign and "YES" or "NO"), channel, { priority = "normal" })
        elseif senderMayAssign(me, p.key) then
            Comm.SendRaw(PP, ("PASSIGN %s@%s"):format(p.name or Names.Display(p.key), ppSet(p.set, p.ppOther)), channel, { priority = "normal" })
            Comm.SendRaw(PP, ("AASSIGN %s %d"):format(p.name or Names.Display(p.key), p.aura or 0), channel, { priority = "normal" })
            sendPPSingles(p, channel)
            -- a guest answers REQ with SELF: shows whether the change arrived
            if p.addon == "pp" then
                ns.Debounce("bless-pp-verify", 1.5, function()
                    local ch = ns.GroupChannel()
                    if ch and ppSend() then Comm.SendRaw(PP, "REQ", ch, { priority = "normal" }) end
                end)
            end
        end
    end
end

function B.Request()
    if not ns.InGroup() or not enabled() then return end
    Comm.Send("BLQ", {}, "GROUP", { priority = "normal" })
    local channel = ns.GroupChannel()
    if channel and (ppRead() or ppSend()) then Comm.SendRaw(PP, "REQ", channel, { priority = "normal" }) end
end

senderMayAssign = function(senderKey, targetKey)
    if Names.Same(senderKey, targetKey) then return true end
    local unit = ns.UnitForKey(senderKey)
    if unit and ns.IsGroupLead(unit) then return true end
    local target = B.paladins[targetKey]
    if target ~= nil and target.free == true then return true end
    -- a paladin without addons: planned by paladins with this addon
    local sender = B.paladins[senderKey]
    return isGuest(target) and sender ~= nil and not isGuest(sender)
end

-- singles: { single, pinned } or nil (sender without singles: keep ours)
local function apply(targetKey, set, can, free, via, other, singles)
    B.Rebuild()
    local p = B.paladins[targetKey]
    if not p then return end
    if singles then p.single, p.pinned = singles[1], singles[2] end
    if p.me then
        -- someone (lead) assigned us: take it over
        p.set = set
        changed(p, true)
    else
        p.set = set
        if via == "pp" then p.ppOther = other or {} end
        if can then p.can = can end
        if free ~= nil then p.free = free end
        -- a plan for a guest from someone else does not give him the addon
        if via ~= "lg" then p.addon = p.addon == "lg" and "lg" or via
        elseif not p.addon then p.planned = true end
        ns.Debounce("bless-scan", 0.3, B.Scan)
        if ns.BlessingsBar then ns.BlessingsBar.Update() end
    end
end

Comm.Register("BL", function(data, sender)
    if not enabled() or type(data.p) ~= "string" then return end
    local target = Names.Key(data.p)
    if not target or Names.Same(sender, Names.Me()) then return end
    local p = B.paladins[target]
    if not p then B.Rebuild(); p = B.paladins[target] end
    if not senderMayAssign(sender, target) then
        -- Smart assign of another paladin: taken by whoever allows it
        local from = B.paladins[sender]
        local takes
        if p and p.me then takes = B.Settings().takeSmart ~= false else takes = p and p.takes end
        if data.sm ~= 1 or not from or not takes then return end
    end
    if p and Names.Same(target, sender) then p.addon, p.takes, p.auto = "lg", data.ts == 1, data.as == 1 end
    B.AutoSoon()
    -- an older plan than ours (he missed the newer one): keep ours, and
    -- whoever made ours sends it again. Older versions send no revision.
    local v = tonumber(data.v)
    if p and v and p.rev and v < p.rev then
        if not p.me and Names.Same(target, sender) then
            if data.c then p.can, p.free = decodeSkills(data.c), data.f == 1 end
            if type(data.r) == "string" then p.rank = decodeRanks(data.r) end
            if type(data.ak) == "string" then p.auraCan = decodeAuraCan(data.ak) end
        end
        if p.me or Names.Same(p.revBy, Names.Me()) then
            ns.Debounce("bless-resend-" .. target, 1 + math.random() * 2, function()
                local q = B.paladins[target]
                if q then B.Share(q) end
            end)
        end
        return
    end
    local single, pinned = decodeSingles(data.i)
    receiving = true
    local ok, err = pcall(apply, target, decode(data.s), data.c and decodeSkills(data.c) or nil, data.c and (data.f == 1) or nil, "lg", nil,
        single and { single, pinned } or nil)
    receiving = false
    if not ok then error(err, 0) end
    p = B.paladins[target]
    if not p then return end
    p.smart = data.sm == 1 or nil
    if v then stamp(p, v, type(data.vb) == "string" and Names.Key(data.vb) or sender)
    elseif p.me then stamp(p, ns.Now(), sender) end
    -- ranks, known auras (from the paladin himself) and his aura (older versions send none)
    if not p.me and type(data.r) == "string" then p.rank = decodeRanks(data.r) end
    if not p.me and type(data.ak) == "string" then p.auraCan = decodeAuraCan(data.ak) end
    if type(data.a) == "number" then
        local i = data.a > 0 and data.a or nil
        if p.aura ~= i then
            setAura(p, i)
            if ns.BlessingsBar then ns.BlessingsBar.Update() end
        end
    end
end)

Comm.Register("BLQ", function()
    if not enabled() or not isPaladin() then return end
    ns.Debounce("bless-reply", 1 + math.random() * 2, function() B.Rebuild(); B.Share(B.Me()) end)
end)

local function hearPallyPower(text, senderKey)
    local me = Names.Me()
    if Names.Same(senderKey, me) then return end
    B.Rebuild()
    if text == "REQ" then
        if isPaladin() and ppSend() then ns.Debounce("bless-reply", 1 + math.random() * 2, function() B.Share(B.Me()) end) end
        return
    end
    if not ppRead() then return end
    local free = text:match("^FREEASSIGN (%u+)")
    if free then
        local p = B.paladins[senderKey]
        if p and p.addon ~= "lg" and (free == "YES" or free == "NO") then p.free = free == "YES" end
        return
    end
    local skills, set = text:match("^SELF ([0-9a-fn]*)@([0-9n]*)")
    if skills then
        local p = B.paladins[senderKey]
        if not p or #skills < 6 then return end
        local can, rank = {}, {}
        for i, k in ipairs(PP_SKILLS) do
            local c = skills:sub(2 * i - 1, 2 * i - 1)
            if k then
                can[k] = (c == "" or c == "n") and 0 or 2
                rank[k] = tonumber(c, 16) or 0
            end
        end
        local s, other = ppParse(set)
        if p.addon ~= "lg" then
            apply(senderKey, s, can, nil, "pp", other)
            p = B.paladins[senderKey]
            if p then p.rank = rank end
        end
        return
    end
    -- auras of a PallyPower paladin: "ASELF <rank+talent per aura>@<aura>"
    local aSkills, aura = text:match("^ASELF ([0-9a-fn]*)@([0-9n]*)")
    if aSkills then
        local p = B.paladins[senderKey]
        if not p or p.addon == "lg" then return end
        p.auraCan = {}
        for i in ipairs(B.AURAS) do
            local c = aSkills:sub(2 * i - 1, 2 * i - 1)
            if c ~= "" and c ~= "n" then p.auraCan[i] = true end
        end
        setAura(p, tonumber(aura))
        if p.addon ~= "lg" then p.addon = "pp" end
        ns.Fire("LG_BLESSINGS")
        return
    end
    local function target(name)
        local key = Names.Key(Names.Strip(name))
        if key and B.paladins[key] and senderMayAssign(senderKey, key) then return key end
    end
    local function current(key)
        local p = B.paladins[key]
        local s, o = {}, {}
        for c, b in pairs(p.set or {}) do s[c] = b end
        for c, d in pairs(p.ppOther or {}) do o[c] = d end
        return s, o
    end
    local aName, aNo = text:match("^AASSIGN (.*) (%d+)$")
    if aName then
        local key = target(aName)
        local p = key and B.paladins[key]
        if p then
            setAura(p, tonumber(aNo))
            if p.me then changed(p, true) else ns.Fire("LG_BLESSINGS") end
            if ns.BlessingsBar then ns.BlessingsBar.Update() end
        end
        return
    end
    local name, classIdx, digit = text:match("^ASSIGN (.*) (%d+) (%d+)$")
    if name then
        local key, class = target(name), PP_CLASSES[tonumber(classIdx)]
        if key and class then
            local s, o = current(key)
            s[class], o[class] = PP_BLESS[digit], (digit:find("^[4-9]$") and digit) or nil
            apply(key, s, nil, nil, "pp", o)
        end
        return
    end
    local pname, pset = text:match("^PASSIGN (.*)@([0-9n]*)$")
    if pname then
        local key = target(pname)
        if key then
            local s, o = ppParse(pset)
            apply(key, s, nil, nil, "pp", o)
        end
        return
    end
    if text:find("^NASSIGN ") then
        local touched = {}
        for entry in text:sub(9):gmatch("[^@]+") do
            local pname, no, tname, digit = entry:match("^(%S+) (%d+) (%S+) (%d+)$")
            local key = pname and target(unwire(pname))
            local tkey = tname and Names.Key(unwire(tname))
            local p = key and B.paladins[key]
            if p and tkey and PP_CLASSES[tonumber(no)] then
                p.single, p.pinned = p.single or {}, p.pinned or {}
                local b = PP_BLESS[digit]
                p.single[tkey] = b
                p.pinned[tkey] = b and true or nil   -- set by a person
                touched[p] = true
            end
        end
        for p in pairs(touched) do
            if p.me then changed(p, true)
            else
                if p.addon ~= "lg" then p.addon = "pp" end
                ns.Debounce("bless-scan", 0.3, B.Scan)
                if ns.BlessingsBar then ns.BlessingsBar.Update() end
            end
        end
        return
    end
    local mname, mdigit = text:match("^MASSIGN (.*) (%d+)$")
    if mname then
        local key = target(mname)
        if key then
            local s, o = ppParse(mdigit:sub(1, 1):rep(#PP_CLASSES))
            apply(key, s, nil, nil, "pp", o)
        end
        return
    end
    if text:find("^CLEAR") then
        local auras = not text:find("SKIP")   -- "CLEAR SKIP": auras stay
        for key in pairs(B.paladins) do
            if senderMayAssign(senderKey, key) then
                apply(key, {}, nil, nil, "pp", {})
                if auras and B.paladins[key] then setAura(B.paladins[key], nil) end
            end
        end
    end
end

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
    if prefix ~= PP or not enabled() then return end
    if ns.IsSecret(text) or ns.IsSecret(sender) or type(text) ~= "string" then return end
    if channel ~= "RAID" and channel ~= "PARTY" and channel ~= "WHISPER" and channel ~= "INSTANCE_CHAT" then return end
    local key = Names.Key(Names.Strip(sender))
    if key then ns.Safe(hearPallyPower, text, key) end
end)

---------------------------------------------------------------------------
-- Events (cheap: nothing outside a group unless you are a paladin)
---------------------------------------------------------------------------
local function wanted()
    if B.test then return true end
    local shown = ns.Window.IsShown("blessings") and true or false
    if not enabled() then return shown end
    -- the overview for raid leaders without paladin needs the scan too
    if ns.BlessOverview and ns.BlessOverview.ShouldShow() then return true end
    if isPaladin() then
        local o = B.Settings()
        -- solo: the bar shows your own buffs (only "player" auras get scanned)
        if o.bar and (ns.InGroup() or o.solo) then return true end
        return shown
    end
    if not ns.InGroup() then return shown end
    return shown
end
B.Active = wanted

-- classes present at the last look (nil: not in a group) and classes that
-- joined since, filled in once the other paladins had time to sync
local present, newClasses, retries, joinedAt = nil, {}, 0, -999
local function fillLater()
    if not ns.InGroup() or not next(newClasses) then return end
    if InCombatLockdown and InCombatLockdown() then ns.AfterCombat("bless-fill", fillLater); return end
    local list = newClasses
    newClasses = {}
    B.Rebuild()
    ns.Safe(B.FillNew, list)
end
local function rosterChanged()
    if not enabled() then return end
    B.Rebuild()
    -- someone joined and the game does not know him yet: look again shortly
    if B.incomplete and retries < 10 then
        retries = retries + 1
        ns.Debounce("bless-roster-retry", 2, rosterChanged)
    elseif not B.incomplete then
        retries = 0
    end
    if ns.InGroup() and not B.test then
        local now = {}
        for class, units in pairs(classUnits) do if #units > 0 then now[class] = true end end
        -- after a login or /reload inside a group nothing is new; after joining everything is
        if present or GetTime() - joinedAt < 20 then
            for class in pairs(now) do
                if not present or not present[class] then newClasses[class] = true end
            end
        end
        present = now
        if next(newClasses) and isPaladin() then ns.Debounce("bless-fill-new", 6, fillLater) end
    else
        if present then B.ForgetUndo() end
        present, newClasses = nil, {}
    end
    if wanted() then ns.Debounce("bless-scan", 0.5, B.Scan) end
    if ns.BlessingsBar then ns.BlessingsBar.Update() end
    if ns.InGroup() and paladinSig() ~= ns.Database.Char().blessPals then B.AutoSoon() end
end
B.RosterChanged = rosterChanged
ns.On("GROUP_ROSTER_UPDATE", function() ns.Debounce("bless-roster", 1, rosterChanged) end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.Debounce("bless-roster", 2, rosterChanged) end)
ns.On("GROUP_JOINED", function() joinedAt = GetTime(); B.ForgetUndo(); ns.After(3, B.Request) end)
ns.On("SPELLS_CHANGED", function()
    if not isPaladin() then return end
    ns.Debounce("bless-skills", 2, function()
        local p = B.Me()
        if p then p.can, p.rank, p.auraCan = B.OwnSkills(), B.OwnRanks(), B.OwnAuras() end
    end)
end)
-- raids fire UNIT_AURA constantly: one scan at most every 1.5 s (5 s in combat);
-- a throttle, not a debounce, so it still runs while auras keep changing
local scanPending = false
ns.On("UNIT_AURA", function(_, unit)
    if scanPending or type(unit) ~= "string" then return end
    if not (unit == "player" or unit:find("^raid%d") or unit:find("^party%d")) then return end
    if not wanted() then return end
    scanPending = true
    ns.After((InCombatLockdown and InCombatLockdown()) and 5 or 1.5, function() scanPending = false; B.Scan() end)
end)
ns.On("LG_READY", function()
    if isPaladin() then ns.After(4, rosterChanged) end
end)

---------------------------------------------------------------------------
-- Test mode (/lg test bless): made-up paladins and raiders for 3 minutes.
-- Nothing is sent, whispered or saved; the bar shows even for non-paladins
-- and its clicks cast nothing.
---------------------------------------------------------------------------
local TEST_RAID = { WARRIOR = 6, ROGUE = 3, HUNTER = 3, PRIEST = 4, MAGE = 5, WARLOCK = 3, DRUID = 3, PALADIN = 4 }
local TEST_FIRST = { "Arwen", "Borin", "Cara", "Dorn", "Elin", "Falk", "Gwen", "Hask", "Ilsa", "Jory", "Kael", "Lyra", "Miro",
    "Nessa", "Orin", "Pella", "Quin", "Rhea", "Soren", "Tamsin", "Ulric", "Vela", "Wren", "Xander", "Yara", "Zeno", "Aldo",
    "Brin", "Cyra", "Dexter", "Edda", "Fenn" }
local TEST_LAST = { "Stormwind", "Ironfist", "Lightweaver", "Shadowsong", "Morningdew", "Greyholt", "Ashvale", "Brightwater" }
-- what the made-up raiders play: a warrior tank, a protection paladin, a feral druid
local TEST_TYPES = { ["lgtest-warrior-1"] = "tank", ["lgtest-paladin-4"] = "tank", ["lgtest-druid-3"] = "melee" }
local TEST_POINTS = { WARRIOR = "17/34/0", ROGUE = "15/31/5", HUNTER = "5/31/15", PRIEST = "20/31/0", MAGE = "10/0/41",
    WARLOCK = "30/21/0", DRUID = "11/0/40", PALADIN = "35/16/0", ["lgtest-warrior-1"] = "8/5/38", ["lgtest-paladin-4"] = "0/40/11",
    ["lgtest-druid-3"] = "0/40/11", ["lgtest-priest-4"] = "13/0/38" }

function B.TestScan()
    wipe(B.status)
    wipe(B.missing)
    wipe(B.lacks)
    wipe(B.unitHas)
    for class, units in pairs(classUnits) do
        local st = { total = #units, have = {}, left = {}, need = {}, want = {}, units = {} }
        for i, unit in ipairs(units) do
            local key = B.unitKey[unit]
            -- some players miss a blessing, some run out soon
            local has = {}
            for _, b in ipairs(B.LIST) do
                local hash = (#class * 7 + #b.key * 3 + i * 5) % 9
                if hash ~= 0 then has[b.key] = hash == 1 and 140 or (600 + hash * 120) end
            end
            if key then B.unitHas[key] = { has = has } end
            B.CountUnit(st, unit, key, class, has)
        end
        B.status[class] = st
    end
    table.sort(B.missing, function(a, b) return a.key < b.key end)
    ns.Fire("LG_BLESSINGS")
end

function B.Test(seconds)
    seconds = seconds or 180
    B.test = GetTime() + seconds
    wipe(B.paladins)
    wipe(classUnits)
    wipe(B.members); wipe(B.unitKey); wipe(B.testTypes); wipe(B.testPoints)
    B.ForgetUndo()
    local n = 0
    for _, class in ipairs(B.CLASSES) do
        local count = TEST_RAID[class]
        if count then
            classUnits[class] = {}
            for i = 1, count do
                local unit = ("lgtest-%s-%d"):format(class:lower(), i)
                classUnits[class][i] = unit
                n = n + 1
                local name = TEST_FIRST[(n - 1) % #TEST_FIRST + 1] .. " " .. TEST_LAST[(n - 1) % #TEST_LAST + 1]
                addMember(unit, Names.Key(name), name, class)
                B.testTypes[unit] = TEST_TYPES[unit]
                B.testPoints[Names.Key(name)] = TEST_POINTS[unit] or TEST_POINTS[class]
            end
        end
    end
    local function keyOf(unit) return B.unitKey[unit] end
    local me = Names.Me()
    local full = { kings = 2, might = 2, wisdom = 2 }
    local allAuras = { true, true, true, true, true, true }
    -- you: Might / Wisdom (your own blessing per class); Wisdom for the protection paladin by hand
    B.paladins[me] = { key = me, name = Names.Unit("player") or Names.Display(me), unit = "player", addon = "lg", me = true,
        can = isPaladin() and B.OwnSkills() or full, set = { WARRIOR = "might", ROGUE = "might", HUNTER = "might", PALADIN = "wisdom",
            PRIEST = "wisdom", MAGE = "wisdom", WARLOCK = "wisdom", DRUID = "wisdom" },
        single = { [keyOf("lgtest-druid-3")] = "might" }, pinned = { [keyOf("lgtest-druid-3")] = true },
        rank = isPaladin() and B.OwnRanks() or { kings = 1, might = 7, wisdom = 6 }, auraCan = isPaladin() and B.OwnAuras() or allAuras, aura = 1, testGroup = 1 }
    B.paladins["test lightbringer"] = { key = "test lightbringer", name = "Test Lightbringer", addon = "lg", can = full,
        set = { WARRIOR = "kings", ROGUE = "kings", HUNTER = "kings", PRIEST = "kings", MAGE = "kings", WARLOCK = "kings", DRUID = "kings", PALADIN = "kings" },
        rank = { kings = 1, might = 5, wisdom = 4 }, auraCan = allAuras, aura = 3, testGroup = 1 }
    -- a paladin without the addon: what he gives was seen on the players
    B.paladins["test silverhand"] = { key = "test silverhand", name = "Test Silverhand", can = { kings = 0, might = 1, wisdom = 1 },
        set = { PALADIN = "might", HUNTER = "wisdom" }, seen = { PALADIN = "might", HUNTER = "wisdom" }, single = {}, pinned = {}, testGroup = 2 }
    B.paladins["test pallypower"] = { key = "test pallypower", name = "Test PallyPower", addon = "pp", can = full, set = {},
        rank = { kings = 1, might = 7, wisdom = 2 }, auraCan = allAuras, aura = 2, testGroup = 2 }
    B.TestScan()
    if ns.BlessingsBar then ns.BlessingsBar.Update() end
    ns.Window.Show("blessings")
    ns.Print(L.TEST_TAG .. " " .. L.BLESS_TEST_ON:format(math.floor(seconds / 60)))
    ns.After(seconds, function()
        if not B.test or GetTime() < B.test - 1 then return end
        B.StopTest()
    end)
end

-- /lg test blessspells: which ranks you know (by id or by name), learned ids
function B.SpellReport()
    learnNames()
    for _, b in ipairs(B.LIST) do
        local function part(kind)
            local id = B.SpellFor(b.key, kind)
            local how = id and (known(id) and ("id " .. id) or L.BLESS_SPELLS_BYNAME) or "–"
            return how
        end
        local learned = {}
        for id, v in pairs(B.Settings().learned or {}) do if tostring(v):match("^" .. b.key .. ":") then learned[#learned + 1] = tostring(id) end end
        ns.Print(L.BLESS_SPELLS_LINE:format(B.Name(b.key), part("single"), part("greater"),
            #learned > 0 and table.concat(learned, ", ") or "–"))
    end
end

-- /lg test blessspec: what every group member plays and wants, and what you give him
function B.SpecReport()
    if not B.test then B.Rebuild() end
    local members, classes = B.GroupWishes()
    if not ns.InGroup() and not B.test then ns.Print(L.BLESS_SPEC_SOLO); return end
    local me = B.Me()
    for _, class in ipairs(classes) do
        for _, m in ipairs(members[class]) do
            local info = m.key and B.members[m.key]
            local names = {}
            for _, b in ipairs(m.wishes) do names[#names + 1] = B.Name(b) end
            local mine = me and gives(me, m.key, class)
            ns.Print(L.BLESS_SPEC_LINE:format(ns.ColorName(info and info.name or m.unit or "?", class), L["BLESS_TYPE_" .. m.kind:upper()] or m.kind,
                L["BLESS_SRC_" .. tostring(m.source):upper()] or tostring(m.source), table.concat(names, ", "),
                mine and B.Name(mine) or "–"))
        end
    end
end

function B.StopTest()
    if not B.test then return end
    B.test = nil
    wipe(B.paladins)
    wipe(B.status)
    wipe(B.missing)
    wipe(B.testTypes); wipe(B.testPoints); wipe(B.lacks)
    B.ForgetUndo()
    rosterChanged()
    if wanted() then B.Scan() else ns.Fire("LG_BLESSINGS") end
    ns.AfterCombat("bless-bar", function() if ns.BlessingsBar then ns.BlessingsBar.Update() end end)
    ns.Print(L.TEST_TAG .. " " .. L.BLESS_TEST_OFF)
end
