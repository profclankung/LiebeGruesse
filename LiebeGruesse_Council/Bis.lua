-- BiS & Prio: the guild's BiS lists from the website (code "lglc-prio" v1, pasted by an
-- officer), shared with the guild by the addon. The website stays the only place where
-- lists are edited; here they are read: prio per item, who needs it, the suggestion per
-- item in the council window, "My BiS", raider suggestions and the loot specs.
-- The other way: "lglc-addon" v1 (raid and gear, sessions this client saw, awards,
-- suggestions, loot specs) to paste on the website. Never a web address in any text.
local _, ns = ...
local L, Names, Items, Comm = ns.L, ns.Names, ns.Items, ns.Comm
local Council = ns.Council
local Bis = ns.NewModule("bisprio")
ns.Bis = Bis

Bis.TIERS = { "p1", "p2", "p3" }
local TIER_ORDER = { p1 = 0, p2 = 1, p3 = 2, none = 3 }
Bis.TIER_ORDER = TIER_ORDER
local OFF_HAND_OPTION = "off hand option"
local NEG = -math.huge

-- wowtbc's slot names (the website keeps them) -> inventory slots of the game
Bis.INV = {
    head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 }, hands = { 10 }, waist = { 6 },
    legs = { 7 }, feet = { 8 }, finger = { 11, 12 }, ["finger 1"] = { 11, 12 }, ["finger 2"] = { 11, 12 },
    trinket = { 13, 14 }, ["trinket 1"] = { 13, 14 }, ["trinket 2"] = { 13, 14 },
    weapon = { 16 }, ["one hand"] = { 16 }, ["main hand"] = { 16 }, ["two hand"] = { 16 },
    ["off hand"] = { 17 }, [OFF_HAND_OPTION] = { 17 }, ["held in off-hand"] = { 17 }, shield = { 17 }, ranged = { 18 }, relic = { 18 },
}
-- the slot names in list order (compact codes send the index)
Bis.SLOT_ORDER = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger 1", "finger 2",
    "trinket 1", "trinket 2", "weapon", "one hand", "main hand", "two hand", "off hand", OFF_HAND_OPTION, "held in off-hand",
    "shield", "ranged", "relic", "finger", "trinket" }
local SLOT_INDEX = {}
for i, s in ipairs(Bis.SLOT_ORDER) do SLOT_INDEX[s] = i end
-- inventory slot -> the list slots that fill it
Bis.SLOT_LISTS = {}
for name, slots in pairs(Bis.INV) do
    for _, id in ipairs(slots) do
        Bis.SLOT_LISTS[id] = Bis.SLOT_LISTS[id] or {}
        table.insert(Bis.SLOT_LISTS[id], name)
    end
end

-- talent tree names (English and German client) -> the website's spec keys
local TREES = {
    DRUID = { balance = "bal", gleichgewicht = "bal", feral = "fdps", ["feral combat"] = "fdps", ["wilder kampf"] = "fdps",
        restoration = "rdru", wiederherstellung = "rdru" },
    HUNTER = { ["beast mastery"] = "bm", tierherrschaft = "bm", marksmanship = "mm", treffsicherheit = "mm", survival = "sv", ["überleben"] = "sv" },
    MAGE = { arcane = "arc", arkan = "arc", fire = "fire", feuer = "fire", frost = "frost" },
    PALADIN = { holy = "hpal", heilig = "hpal", protection = "ppal", schutz = "ppal", retribution = "ret", vergeltung = "ret" },
    PRIEST = { discipline = "disc", disziplin = "disc", holy = "hpri", heilig = "hpri", shadow = "spri", schatten = "spri", schattenmagie = "spri" },
    ROGUE = { assassination = "assa", meucheln = "assa", combat = "comb", kampf = "comb", subtlety = "sub", ["täuschung"] = "sub" },
    SHAMAN = { elemental = "ele", elementar = "ele", elementarkampf = "ele", enhancement = "enh", ["verstärkung"] = "enh",
        restoration = "rsha", wiederherstellung = "rsha" },
    WARLOCK = { affliction = "affl", gebrechen = "affl", demonology = "demo", ["dämonologie"] = "demo", destruction = "destro", ["zerstörung"] = "destro" },
    WARRIOR = { arms = "arms", waffen = "arms", fury = "fury", furor = "fury", protection = "pwar", schutz = "pwar" },
}
-- the specs when no list is there yet (names as the website calls them)
Bis.DEFAULT_SPECS = {
    { "bal", "Balance", "DRUID" }, { "ftank", "Feral Tank", "DRUID" }, { "fdps", "Feral DPS", "DRUID" }, { "rdru", "Restoration", "DRUID", true },
    { "bm", "Beast Mastery", "HUNTER" }, { "mm", "Marksmanship", "HUNTER" }, { "sv", "Survival", "HUNTER" }, { "svm", "Survival Melee", "HUNTER" },
    { "arc", "Arcane", "MAGE" }, { "fire", "Fire", "MAGE" }, { "frost", "Frost", "MAGE" },
    { "hpal", "Holy", "PALADIN", true }, { "ppal", "Protection", "PALADIN" }, { "ret", "Retribution", "PALADIN" }, { "shock", "Shockadin", "PALADIN" },
    { "disc", "Discipline", "PRIEST", true }, { "hpri", "Holy", "PRIEST", true }, { "spri", "Shadow", "PRIEST" },
    { "assa", "Assassination", "ROGUE" }, { "comb", "Combat", "ROGUE" }, { "sub", "Subtlety", "ROGUE" },
    { "ele", "Elemental", "SHAMAN" }, { "enh", "Enhancement", "SHAMAN" }, { "rsha", "Restoration", "SHAMAN", true },
    { "affl", "Affliction", "WARLOCK" }, { "demo", "Demonology", "WARLOCK" }, { "destro", "Destruction", "WARLOCK" },
    { "arms", "Arms", "WARRIOR" }, { "fury", "Fury", "WARRIOR" }, { "pwar", "Protection", "WARRIOR" },
}

---------------------------------------------------------------------------
-- JSON (only for the website's codes): objects, arrays, strings, numbers,
-- true/false/null. null in an array keeps its place (index stays, value nil).
---------------------------------------------------------------------------
local function utf8char(cp)
    if cp < 0x80 then return string.char(cp) end
    if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
    return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end
local ESC = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

function Bis.JsonDecode(text)
    if type(text) ~= "string" then return nil, "no text" end
    local pos = 1
    local value
    local function skip() pos = text:find("[^ \t\r\n]", pos) or (#text + 1) end
    local function fail(msg) error({ json = msg .. " at " .. pos }, 0) end
    local function str()
        pos = pos + 1
        local parts = {}
        while true do
            local s, e = text:find('["\\]', pos)
            if not s then fail("open string") end
            parts[#parts + 1] = text:sub(pos, s - 1)
            if text:sub(s, s) == '"' then pos = s + 1; break end
            local c = text:sub(s + 1, s + 1)
            if c == "u" then
                local hex = text:sub(s + 2, s + 5)
                local cp = tonumber(hex, 16)
                if not cp then fail("bad escape") end
                -- surrogate pairs (emoji) are not needed: one replacement char
                if cp >= 0xD800 and cp <= 0xDFFF then
                    if text:sub(s + 6, s + 7) == "\\u" then s = s + 6 end
                    cp = 0xFFFD
                end
                parts[#parts + 1] = utf8char(cp)
                pos = s + 6
            else
                parts[#parts + 1] = ESC[c] or c
                pos = s + 2
            end
        end
        return table.concat(parts)
    end
    function value()
        skip()
        local c = text:sub(pos, pos)
        if c == "{" then
            local out = {}
            pos = pos + 1
            skip()
            if text:sub(pos, pos) == "}" then pos = pos + 1; return out end
            while true do
                skip()
                if text:sub(pos, pos) ~= '"' then fail("key expected") end
                local k = str()
                skip()
                if text:sub(pos, pos) ~= ":" then fail("colon expected") end
                pos = pos + 1
                out[k] = value()
                skip()
                local d = text:sub(pos, pos)
                pos = pos + 1
                if d == "}" then return out end
                if d ~= "," then fail("comma expected") end
            end
        elseif c == "[" then
            local out, n = {}, 0
            pos = pos + 1
            skip()
            if text:sub(pos, pos) == "]" then pos = pos + 1; out.n = 0; return out end
            while true do
                n = n + 1
                out[n] = value()
                skip()
                local d = text:sub(pos, pos)
                pos = pos + 1
                if d == "]" then out.n = n; return out end
                if d ~= "," then fail("comma expected") end
            end
        elseif c == '"' then
            return str()
        elseif text:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
        elseif text:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
        elseif text:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
        else
            local s, e = text:find("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
            if not s then fail("unexpected '" .. c .. "'") end
            pos = e + 1
            return tonumber(text:sub(s, e))
        end
    end
    local ok, res = pcall(value)
    if not ok then return nil, type(res) == "table" and res.json or tostring(res) end
    return res
end

---------------------------------------------------------------------------
-- Storage (the council module's own saved file)
---------------------------------------------------------------------------
local function gdb() return ns.Database.Guild() end
-- the lists: { rev, ex, phase, phaseName, t, by, specs, order, lists, items, src, sst, partial }
function Bis.LiveData()
    local d = gdb().bis
    if type(d) ~= "table" or type(d.lists) ~= "table" then return nil end
    return d
end
-- the lists shown: the live ones, or an earlier phase's while the BiS Manager
-- looks at it (Bis.ViewPhase); the exchange with the guild always uses LiveData
function Bis.Data()
    local v = Bis.viewPhase and Bis.Phases()[Bis.viewPhase]
    if type(v) == "table" and type(v.lists) == "table" then return v end
    return Bis.LiveData()
end
-- the phase number of a set of lists ("t1", "Phase 2" -> 1, 2)
function Bis.PhaseNumber(d)
    if type(d) ~= "table" then return nil end
    return tonumber(tostring(d.phaseName or ""):match("(%d+)")) or tonumber(tostring(d.phase or ""):match("(%d+)"))
end
-- earlier phases: [number] = the lists as they were when the next phase came
function Bis.Phases()
    local g = gdb()
    g.bisPhases = type(g.bisPhases) == "table" and g.bisPhases or {}
    return g.bisPhases
end
-- n: an earlier phase to show, nil: the live lists
function Bis.ViewPhase(n)
    local live = Bis.PhaseNumber(Bis.LiveData())
    if n == live or not (n and Bis.Phases()[n]) then n = nil end
    if Bis.viewPhase ~= n then Bis.viewPhase = n; Bis.index = nil end
    return n
end
function Bis.HasData() return Bis.Data() ~= nil end
-- loot specs: key -> { s = spec key, t = time, by = who set it }
function Bis.Specs()
    local g = gdb()
    if type(g.bisSpecs) ~= "table" then g.bisSpecs = {} end
    return g.bisSpecs
end
-- suggestions: id -> { id, t, author, class, spec, phase, slot, kind, item, replaces, order, note, listRev, st, by }
function Bis.Suggestions()
    local g = gdb()
    if type(g.bisSugg) ~= "table" then g.bisSugg = {} end
    return g.bisSugg
end
-- the sessions this client saw: id -> session snapshot
function Bis.Log()
    local g = gdb()
    if type(g.lcLog) ~= "table" then g.lcLog = {} end
    return g.lcLog
end

-- who has which version: key -> { rev, t } (from the login question every client sends)
function Bis.Seen()
    local g = gdb()
    if type(g.bisSeen) ~= "table" then g.bisSeen = {} end
    return g.bisSeen
end
function Bis.NoteSeen(key, rev)
    key = Names.Key(key)
    if key then Bis.Seen()[key] = { rev = tonumber(rev) or 0, t = ns.Now() } end
end

local function changed()
    Bis.index = nil
    ns.Fire("LG_BIS")
end
Bis.Changed = changed

-- spec info: { key, name, class, healer, weight }
function Bis.SpecInfo(spec)
    local d = Bis.Data()
    local x = d and d.specs and d.specs[spec]
    if x then return { key = spec, name = x.n, class = x.c, healer = x.h, weight = x.w or 1 } end
    for _, e in ipairs(Bis.DEFAULT_SPECS) do
        if e[1] == spec then return { key = spec, name = e[2], class = e[3], healer = e[4] or false, weight = 1 } end
    end
    return nil
end

-- an icon per website spec, as a texture string ("|T…|t"); unknown: the class icon
local SPEC_ICON = {
    bal = "Spell_Nature_StarFall", ftank = "Ability_Racial_BearForm", fdps = "Ability_Druid_CatForm", rdru = "Spell_Nature_HealingTouch",
    bm = "Ability_Hunter_BeastTaming", mm = "Ability_Marksmanship", sv = "Ability_Hunter_SwiftStrike", svm = "Ability_MeleeDamage",
    arc = "Spell_Holy_MagicalSentry", fire = "Spell_Fire_FireBolt02", frost = "Spell_Frost_FrostBolt02",
    hpal = "Spell_Holy_HolyBolt", ppal = "Spell_Holy_DevotionAura", ret = "Spell_Holy_AuraOfLight", shock = "Spell_Holy_SearingLight",
    disc = "Spell_Holy_WordFortitude", hpri = "Spell_Holy_GuardianSpirit", spri = "Spell_Shadow_ShadowWordPain",
    assa = "Ability_Rogue_Eviscerate", comb = "Ability_BackStab", sub = "Ability_Stealth",
    ele = "Spell_Nature_Lightning", enh = "Spell_Nature_LightningShield", rsha = "Spell_Nature_MagicImmunity",
    affl = "Spell_Shadow_DeathCoil", demo = "Spell_Shadow_Metamorphosis", destro = "Spell_Shadow_RainOfFire",
    arms = "Ability_Warrior_SavageBlow", fury = "Ability_Warrior_InnerRage", pwar = "Ability_Warrior_DefensiveStance",
}
function Bis.SpecIconFile(spec) return SPEC_ICON[spec] and ("Interface\\Icons\\" .. SPEC_ICON[spec]) or nil end
function Bis.SpecIcon(spec, size)
    size = size or 16
    local icon = SPEC_ICON[spec]
    if icon then return ("|TInterface\\Icons\\%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(icon, size, size) end
    local x = Bis.SpecInfo(spec)
    return x and ns.ClassIcon(x.class, size) or ""
end
-- "Fury" or "Fury Warrior"
function Bis.SpecName(spec, withClass)
    local x = spec and Bis.SpecInfo(spec)
    if not x then return spec and tostring(spec) or "" end
    if not withClass then return x.name end
    local cls = (LOCALIZED_CLASS_NAMES_MALE or {})[x.class or ""] or x.class or ""
    return x.name .. " " .. cls
end
-- the specs of a class (in the website's order)
function Bis.ClassSpecs(class)
    local out = {}
    local d = Bis.Data()
    if d and d.order then
        for _, k in ipairs(d.order) do
            local x = d.specs[k]
            if x and x.c == class then out[#out + 1] = k end
        end
    end
    if #out == 0 then
        for _, e in ipairs(Bis.DEFAULT_SPECS) do if e[3] == class then out[#out + 1] = e[1] end end
    end
    return out
end

---------------------------------------------------------------------------
-- Index: per spec and item the best entry of the list
---------------------------------------------------------------------------
local function tierOf(e)
    if e.slot == OFF_HAND_OPTION then return "p3" end
    if not e.a then return "p1" end
    if e.d == nil then return e.r <= 3 and "p2" or "p3" end
    return e.d >= -1 and "p2" or "p3"
end
local function scoreOf(e, weight)
    local base
    if e.slot == OFF_HAND_OPTION then base = 50 - (e.r - 1)
    elseif not e.a then base = 100
    elseif e.d == nil then base = 100 - 5 * (e.r - 1)
    else base = 100 + 10 * e.d end
    return math.floor(base * (weight or 1) * 100 + 0.5) / 100
end
Bis.TierOf, Bis.ScoreOf = tierOf, scoreOf
function Bis.TierOrder(e) return TIER_ORDER[tierOf(e)] end
local function better(e, cur)
    local a, b = TIER_ORDER[tierOf(e)], TIER_ORDER[tierOf(cur)]
    return a < b or (a == b and scoreOf(e) > scoreOf(cur))
end

local function index()
    if Bis.index then return Bis.index end
    local idx = { best = {}, bySlot = {} }
    local d = Bis.Data()
    for spec, rows in pairs(d and d.lists or {}) do
        local best, bySlot = {}, {}
        for _, e in ipairs(rows) do
            local cur = best[e.i]
            if not cur or better(e, cur) then best[e.i] = e end
            bySlot[e.slot] = bySlot[e.slot] or {}
            table.insert(bySlot[e.slot], e)
        end
        for _, list in pairs(bySlot) do table.sort(list, function(a, b) return a.r < b.r end) end
        idx.best[spec], idx.bySlot[spec] = best, bySlot
    end
    Bis.index = idx
    return idx
end
function Bis.Best(spec, itemId)
    local b = spec and index().best[spec]
    return b and itemId and b[itemId] or nil
end
-- the list of one slot for a spec, rank order
function Bis.SlotList(spec, slot)
    local b = spec and index().bySlot[spec]
    return b and b[slot] or {}
end
function Bis.HasList(spec)
    local d = Bis.Data()
    return d and spec and d.lists[spec] ~= nil and #d.lists[spec] > 0 or false
end

local function itemId(item)
    if type(item) == "number" then return item end
    if type(item) ~= "string" then return nil end
    return tonumber(item:match("item:(%d+)")) or tonumber(item)
end
Bis.ItemId = itemId

---------------------------------------------------------------------------
-- Tier tokens: "Corrupted Helm of the Harbinger" becomes the class's set piece for that
-- slot, in the variant the raider picks. The lists only know the pieces, so a token
-- counts as the best piece of its slot on the spec's list.
---------------------------------------------------------------------------
local TOKEN_GROUPS = {
    { "HUNTER", "MAGE", "DRUID" },          -- of the Warden
    { "PALADIN", "ROGUE", "PRIEST" },       -- of the Sentinel
    { "WARRIOR", "SHAMAN", "WARLOCK" },     -- of the Harbinger
}
local TOKENS = {}
for first, slot in pairs({ [279024] = { "chest", "INVTYPE_CHEST" }, [279028] = { "shoulder", "INVTYPE_SHOULDER" }, [279031] = { "head", "INVTYPE_HEAD" },
    [279034] = { "hands", "INVTYPE_HAND" }, [279037] = { "legs", "INVTYPE_LEGS" }, [279040] = { "feet", "INVTYPE_FEET" } }) do
    for g, classes in ipairs(TOKEN_GROUPS) do
        local set = {}
        for _, c in ipairs(classes) do set[c] = true end
        TOKENS[first + g - 1] = { id = first + g - 1, slot = slot[1], loc = slot[2], classes = set }
    end
end
Bis.TOKENS = TOKENS
-- the pieces the tokens turn into: the item ids of each class's sets
local SET_IDS = { MAGE = { 280450, 280455 }, ROGUE = { 280872, 280879 }, WARLOCK = { 280882, 280889 }, HUNTER = { 280893, 280898 },
    WARRIOR = { 280899, 280910 }, PRIEST = { 280912, 280924 }, PALADIN = { 280925, 280942 }, SHAMAN = { 280944, 280963 }, DRUID = { 280965, 281003 } }
Bis.SET_IDS = SET_IDS
-- { id, slot, loc, classes } of a tier token, nil for everything else
function Bis.Token(item)
    local id = itemId(item)
    return id and TOKENS[id] or nil
end

-- the classes of a token or a set piece, known before the game has loaded the item
local setClasses = {}
function Bis.KnownClasses(item)
    local id = itemId(item)
    if not id then return nil end
    if TOKENS[id] then return TOKENS[id].classes end
    for class, r in pairs(SET_IDS) do
        if id >= r[1] and id <= r[2] then
            setClasses[class] = setClasses[class] or { [class] = true }
            return setClasses[class]
        end
    end
end

local function plainTier(id, spec)
    local d = Bis.Data()
    local it = d and d.items and d.items[id]
    if it and it.ov then
        for _, t in ipairs(Bis.TIERS) do
            for _, s in ipairs(it[t] or {}) do if s == spec then return t end end
        end
        return "none"
    end
    local e = Bis.Best(spec, id)
    return e and tierOf(e) or "none"
end

-- the set piece a spec takes for a token (item id), nil when none is on its list
function Bis.TokenPiece(item, spec)
    local tok = Bis.Token(item)
    local info = tok and spec and Bis.SpecInfo(spec)
    local range = info and tok.classes[info.class] and SET_IDS[info.class]
    if not range then return nil end
    local idx = index()
    idx.pieces = idx.pieces or {}
    local key = tok.id .. ":" .. spec
    if idx.pieces[key] == nil then
        local pick, order, score
        for _, e in ipairs(Bis.SlotList(spec, tok.slot)) do
            if e.i >= range[1] and e.i <= range[2] then
                local o, sc = TIER_ORDER[plainTier(e.i, spec)] or 9, scoreOf(e)
                if not pick or o < order or (o == order and sc > score) then pick, order, score = e.i, o, sc end
            end
        end
        idx.pieces[key] = pick or false
    end
    return idx.pieces[key] or nil
end

---------------------------------------------------------------------------
-- Quest drops handed in for gear: the lists only know the rewards, so the drop counts as
-- the best reward on the spec's list (every class may take any of them). Only drops whose
-- rewards are known for WoW: Forever.
---------------------------------------------------------------------------
local ONYXIA = { from = "Onyxia", 18403, 18404, 18406 }   -- Dragonslayer's Signet, Onyxia Tooth Pendant, Onyxia Blood Talisman
local REWARDS = { [18422] = ONYXIA, [18423] = ONYXIA }     -- Head of Onyxia (Horde, Alliance)
-- the item ids a quest drop is handed in for, nil for everything else
function Bis.Rewards(item)
    local id = itemId(item)
    return id and REWARDS[id] or nil
end
-- the reward a spec takes (item id), nil when none is on its list
function Bis.RewardPiece(item, spec)
    local pick, order, score
    for _, id in ipairs(spec and Bis.Rewards(item) or {}) do
        local o = TIER_ORDER[plainTier(id, spec)] or 9
        local e = Bis.Best(spec, id)
        local sc = e and scoreOf(e) or 0
        if plainTier(id, spec) ~= "none" and (not pick or o < order or (o == order and sc > score)) then pick, order, score = id, o, sc end
    end
    return pick
end
-- what a token or quest drop becomes for a spec (item id), nil: nothing on its list
function Bis.Piece(item, spec)
    if Bis.Token(item) then return Bis.TokenPiece(item, spec) end
    if Bis.Rewards(item) then return Bis.RewardPiece(item, spec) end
end
-- a drop that is not worn itself but becomes something the lists know
function Bis.Becomes(item) return Bis.Token(item) ~= nil or Bis.Rewards(item) ~= nil end
-- the item that counts for a spec: what a token or quest drop becomes, else the item itself
local function countsAs(item, spec)
    if Bis.Becomes(item) then return Bis.Piece(item, spec) end
    return itemId(item)
end

-- the tier of an item for a spec: an override from the website counts as it is, else the list
function Bis.TierFor(item, spec)
    local id = spec and countsAs(item, spec)
    return id and plainTier(id, spec) or "none"
end

-- the specs per tier of an item, as the website computed them (weights, overrides)
function Bis.ItemTiers(item)
    local d = Bis.Data()
    local id = itemId(item)
    local tok = d and Bis.Becomes(id)
    if not tok then return d and id and d.items and d.items[id] or nil end
    -- a token or quest drop: every spec with the piece it would take
    local idx = index()
    idx.tokenTiers = idx.tokenTiers or {}
    if not idx.tokenTiers[id] then
        local out = {}
        local specs = {}
        for spec in pairs(d.lists or {}) do specs[#specs + 1] = spec end
        table.sort(specs)
        for _, spec in ipairs(specs) do
            local t = Bis.TierFor(id, spec)
            if t ~= "none" then out[t] = out[t] or {}; table.insert(out[t], spec) end
        end
        idx.tokenTiers[id] = out
    end
    return next(idx.tokenTiers[id]) and idx.tokenTiers[id] or nil
end
-- where it drops: "Boss", "Raid"
function Bis.Source(item)
    local d = Bis.Data()
    local id = itemId(item)
    local s = d and id and d.src and d.src[id]
    if type(s) ~= "table" then return nil end
    return s[1], s[2]
end

-- what this boss drops for me: { { id, tier } } best tier first; items I wear or
-- carry are left out (for the boss tooltip)
function Bis.ForBoss(boss)
    local d = Bis.Data()
    if type(boss) ~= "string" or boss == "" or not d or not d.src then return {} end
    local me = Names.Me()
    local spec = me and Bis.SpecOf(me, select(2, UnitClass("player")))
    if not spec then return {} end
    local out = {}
    local want = boss:lower()
    for id, s in pairs(d.src) do
        if type(s) == "table" and type(s[1]) == "string" and s[1]:lower() == want then
            local tier = Bis.TierFor(id, spec)
            local have = (GetItemCount and (GetItemCount(id, true) or 0) > 0) or (IsEquippedItem and IsEquippedItem(id))
            if tier ~= "none" and not have then out[#out + 1] = { id = tonumber(id) or id, tier = tier } end
        end
    end
    -- (her quest drops: the reward for my spec)
    local rewards = {}
    for id, r in pairs(REWARDS) do
        local piece = r.from:lower() == want and Bis.RewardPiece(id, spec)
        local have = piece and ((GetItemCount and (GetItemCount(piece, true) or 0) > 0) or (IsEquippedItem and IsEquippedItem(piece)))
        if piece and not have and not rewards[piece] then
            rewards[piece] = true
            out[#out + 1] = { id = piece, tier = Bis.TierFor(piece, spec) }
        end
    end
    table.sort(out, function(a, b)
        local x, y = TIER_ORDER[a.tier] or 9, TIER_ORDER[b.tier] or 9
        if x ~= y then return x < y end
        return tostring(a.id) < tostring(b.id)
    end)
    return out
end

-- raids: the website's list (code field "raids") or the known raids of the game;
-- dungeons, quests, vendors and crafted items are no raid
local KNOWN_RAIDS = {}
for _, r in ipairs({ "Molten Core", "Onyxia's Lair", "Blackwing Lair", "Zul'Gurub", "Ruins of Ahn'Qiraj", "Temple of Ahn'Qiraj",
    "Ahn'Qiraj Temple", "Naxxramas", "Karazhan", "Gruul's Lair", "Magtheridon's Lair", "Serpentshrine Cavern", "Tempest Keep",
    "The Eye", "Hyjal Summit", "Black Temple", "Zul'Aman", "Sunwell Plateau", "Barrow Deeps" }) do KNOWN_RAIDS[r:lower()] = true end
function Bis.IsRaid(name)
    if type(name) ~= "string" then return false end
    local d = Bis.Data()
    if d and type(d.raids) == "table" and #d.raids > 0 then
        for _, r in ipairs(d.raids) do if r:lower() == name:lower() then return true end end
        return false
    end
    return KNOWN_RAIDS[name:lower()] == true
end

---------------------------------------------------------------------------
-- Raiders: loot spec, gear
---------------------------------------------------------------------------
local function classOf(key)
    local g = key and ns.Guild.Find(key)
    if g and g.class then return g.class end
    local m = key and ns.Database.Member(key)
    if m and m.c then return m.c end
    if key and Names.Same(key, Names.Me()) then local _, c = ns.Call(UnitClass, "player"); return c end
    return nil
end
Bis.ClassOf = classOf

-- the loot spec from talents: tree name -> spec key, else the class's first spec
function Bis.SpecFromTalents(class, tree)
    if not class then return nil, true end
    local t = TREES[class]
    local key = type(tree) == "string" and tree:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    if t and t[key] then return t[key], false end
    return Bis.ClassSpecs(class)[1], true
end

-- the loot spec of a player: picked in My BiS (or by an officer), else from talents
ns.On("CHARACTER_POINTS_CHANGED", function() Bis.myTalents = nil end)
ns.On("PLAYER_TALENT_UPDATE", function() Bis.myTalents = nil end)
function Bis.SpecOf(key, class)
    if not key then return nil end
    local k = Names.Key(key)
    local set = k and Bis.Specs()[k]
    if set and set.s then return set.s, "set" end
    class = class or classOf(k)
    local m = ns.Database.Member(k)
    local tree = m and ((m.insp and m.insp.sp) or m.sp)
    local points = m and ns.SpecPoints and ns.SpecPoints(m)
    if Names.Same(k, Names.Me()) then
        -- your own: the talents as they are now (the stored profile may be old or empty)
        -- (read at most every 5 seconds: the council asks for it per item)
        local c = Bis.myTalents
        if not c or GetTime() - c.t > 5 then
            local ok, best, tp = pcall(function() return ns.Profile.ReadTalents(false) end)
            c = { t = GetTime(), ok = ok, best = ok and best or nil, tp = ok and tp or nil }
            Bis.myTalents = c
        end
        local ok, best, tp = c.ok, c.best, c.tp
        if ok and tp then points = tp end
        if ok and best then tree = best else tree = (m and m.sp) or tree end
    end
    local spec, guessed = Bis.SpecFromTalents(class, tree)
    -- no tree name: the tree with the most points, by its English name
    if guessed and class and points then
        local i = ns.SpecTree(points)
        local names = i and ns.TreeNames(class)
        if names and names[i] then
            local s2, g2 = Bis.SpecFromTalents(class, names[i])
            if not g2 then spec, guessed = s2, false end
        end
    end
    return spec, guessed and "guess" or "talents"
end

-- worn gear of a player: inventory slot -> itemString (nil when unknown)
function Bis.GearOf(key)
    if not key then return nil end
    if Names.Same(key, Names.Me()) then return ns.Profile and ns.Profile.ReadGear("player") or nil end
    local m = ns.Database.Member(key)
    if m and ns.Inspect then
        local g = ns.Inspect.Gear(m)
        if g and next(g) then return g end
    end
    return nil
end

---------------------------------------------------------------------------
-- Evaluation (the website's raid night rules): tier, status, what it replaces
--   status: "has" wears it · "better" wears something at least as good on the
--   list · "need" an upgrade · "nogear" gear unknown
-- worn: list of itemStrings in the slots the drop would fill, or nil (unknown)
---------------------------------------------------------------------------
function Bis.Evaluate(item, spec, worn)
    if not itemId(item) or not spec then return nil end
    -- (a token: the piece it becomes; without one it is on no list)
    local id = countsAs(item, spec) or itemId(item)
    local tier = Bis.TierFor(id, spec)
    local drop = Bis.Best(spec, id)
    local dropScore = drop and scoreOf(drop) or NEG
    local out = { tier = tier, entry = drop, score = drop and scoreOf(drop) or 0, spec = spec,
        piece = Bis.Becomes(item) and id ~= itemId(item) and id or nil }
    if not worn then out.status = "nogear"; return out end
    for _, g in ipairs(worn) do
        if itemId(g) == id then out.status, out.worn = "has", g; return out end
    end
    if #worn == 0 then out.status = "need"; return out end
    -- the one the drop would replace: the weakest (not on the list = weakest)
    local target, value
    for _, g in ipairs(worn) do
        local e = Bis.Best(spec, itemId(g))
        local v = e and scoreOf(e) or NEG
        if not target or v < value then target, value = g, v end
    end
    out.worn, out.wornEntry = target, Bis.Best(spec, itemId(target))
    out.status = (value >= dropScore and drop) and "better" or "need"
    return out
end

-- the worn items for a drop: the slots it fits (the list's slot, else the item's own slot)
function Bis.WornFor(item, spec, gear)
    if not gear then return nil end
    local tok = Bis.Token(item)
    local e = not tok and Bis.Best(spec, countsAs(item, spec))
    local slots = tok and Bis.INV[tok.slot] or e and Bis.INV[e.slot] or (Council.CompareSlots and Council.CompareSlots(type(item) == "string" and item or ("item:" .. tostring(item))))
    local out = {}
    for _, s in ipairs(slots or {}) do
        local g = gear[s] or gear[tostring(s)]
        if type(g) == "string" and g ~= "" then out[#out + 1] = g end
    end
    return out
end

-- "−0.4", "BiS", "#3"
function Bis.DeltaText(e)
    if not e then return "" end
    if not e.a then return "BiS" end
    if e.d == nil then return "#" .. tostring(e.r) end
    if e.d == 0 then return "±0" end
    local s = ("%.1f"):format(e.d):gsub("%.0$", "")
    if e.d > 0 then return "+" .. s end
    return s
end

---------------------------------------------------------------------------
-- Council: the candidates of a session item, best first
---------------------------------------------------------------------------
local NO_WANT = { pass = true, autopass = true, none = true, wait = true }
local STATUS_ORDER = { need = 0, nogear = 0, better = 1, has = 2 }

-- items a player got in this session
function Bis.WonTonight(s, key)
    local n = 0
    for _, it in ipairs(s and s.items or {}) do
        if it.awarded and Names.Same(it.awarded, key) then n = n + 1 end
    end
    return n
end

-- one candidate: { key, name, class, spec, tier, status, worn, entry, score, tonight, won30, out }
function Bis.Candidate(s, i, key, c)
    local item = s.items[i]
    local class = c and c.c or classOf(key)
    local spec = Bis.SpecOf(key, class)
    local worn
    if c and type(c.g) == "table" and #c.g > 0 then worn = c.g else worn = Bis.WornFor(item.s, spec, Bis.GearOf(key)) end
    -- (a quest drop: the slot depends on the reward, his answer may name another one)
    if Bis.Rewards(item.s) then worn = Bis.WornFor(item.s, spec, Bis.GearOf(key)) or worn end
    local ev = spec and Bis.Evaluate(item.s, spec, worn) or { tier = "none", status = "nogear", score = 0 }
    ev.key, ev.name, ev.class, ev.spec = key, c and c.name or key, class, spec
    ev.hasList = Bis.HasList(spec)
    ev.tonight = Bis.WonTonight(s, key)
    ev.won30 = Council.WonRecent(key, 30)
    ev.out = ev.status == "has" or ev.status == "better"
    ev.answer = c and c.r
    ev.reward = Bis.Rewards(item.s) and ev.piece or nil
    ev.order = c and select(2, Council.ResponseInfo(c.r, s)) or 99
    return ev
end

-- the ranking for item i (the suggestion panel): everybody who answered (not Pass), best first; has it / has better last.
-- The answer comes first (BiS, Upgrade, Offspec: the order of the buttons), the lists sort within it
function Bis.Ranking(s, i)
    local out = {}
    if not s or not s.items[i] then return out end
    for key, c in pairs(s.cand[i] or {}) do
        if type(c) == "table" and not NO_WANT[c.r or "none"] and not c.removed then
            out[#out + 1] = Bis.Candidate(s, i, key, c)
        end
    end
    table.sort(out, function(a, b)
        if a.out ~= b.out then return not a.out end
        if a.order ~= b.order then return a.order < b.order end
        local ta, tb = TIER_ORDER[a.tier] or 3, TIER_ORDER[b.tier] or 3
        if ta ~= tb then return ta < tb end
        local sa, sb = STATUS_ORDER[a.status] or 0, STATUS_ORDER[b.status] or 0
        if sa ~= sb then return sa < sb end
        if a.tonight ~= b.tonight then return a.tonight < b.tonight end
        if a.won30 ~= b.won30 then return a.won30 < b.won30 end
        local wa = (Bis.SpecInfo(a.spec) or {}).weight or 1
        local wb = (Bis.SpecInfo(b.spec) or {}).weight or 1
        if a.score * wa ~= b.score * wb then return a.score * wa > b.score * wb end
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

-- how many in the group have the item as P1 (and do not wear it yet)
-- Raiders for whom item i is BiS (P1, not worn, nothing better) but who did not press
-- BiS: { { key, name, class, answer = response key or nil (no answer yet) }, … },
-- the ones with another answer first
function Bis.NotPressed(s, i)
    local out = {}
    local item = s and s.items[i]
    if not item or not Bis.HasData() then return out end
    -- the BiS button of this item (an own answer set without one: its first button)
    local list = Council.ItemResponses(s, i)
    local bis = list[1] and list[1].k
    for _, r in ipairs(list) do if r.k == "bis" then bis = "bis" end end
    local cands = s.cand[i] or {}
    local function check(key, class)
        local c = cands[key]
        if not c then for k, x in pairs(cands) do if Names.Same(k, key) then c = x; break end end end
        if c and (c.removed or c.r == bis) then return end
        class = class or (c and c.c) or classOf(key)
        local spec = Bis.SpecOf(key, class)
        if not spec or Bis.TierFor(item.s, spec) ~= "p1" then return end
        local worn = c and type(c.g) == "table" and #c.g > 0 and c.g or Bis.WornFor(item.s, spec, Bis.GearOf(key))
        local ev = Bis.Evaluate(item.s, spec, worn)
        if not ev or ev.status == "has" or ev.status == "better" then return end
        local r = c and c.r
        if r == "none" or r == "wait" then r = nil end
        out[#out + 1] = { key = key, name = c and c.name or key, class = class, answer = r }
    end
    if s.test then
        check(Names.Me())
        for _, f in ipairs(Council.testFakes or {}) do check(f.key, f.class) end
    else
        for unit, key in ns.GroupUnits() do
            local _, class = ns.Call(UnitClass, unit)
            check(key, class)
        end
    end
    table.sort(out, function(a, b)
        if (a.answer ~= nil) ~= (b.answer ~= nil) then return a.answer ~= nil end
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

function Bis.P1InGroup(item)
    local n = 0
    local function count(key, class)
        local spec = Bis.SpecOf(key, class)
        if spec and Bis.TierFor(item, spec) == "p1" then
            local ev = Bis.Evaluate(item, spec, Bis.WornFor(item, spec, Bis.GearOf(key)))
            if ev and ev.status ~= "has" then n = n + 1 end
        end
    end
    local s = Council.session
    if s and s.test then
        count(Names.Me())
        for _, f in ipairs(Council.testFakes or {}) do count(f.key, f.class) end
    else
        for unit, key in ns.GroupUnits() do
            local _, class = ns.Call(UnitClass, unit)
            count(key, class)
        end
    end
    return n
end

-- item id -> how many of the raiders ({ spec, gear }) have it as P1 and do not wear it yet;
-- goes over the P1 entries of the specs that are there, not over every item per raider
function Bis.P1Counts(raiders)
    local out, bySpec = {}, {}
    local d = Bis.Data()
    if not d then return out end
    for _, r in ipairs(raiders) do
        if r.spec then
            bySpec[r.spec] = bySpec[r.spec] or { seen = {} }
            table.insert(bySpec[r.spec], r)
        end
    end
    local function note(id, spec)
        local list = bySpec[spec]
        if not list or list.seen[id] then return end
        list.seen[id] = true
        if Bis.TierFor(id, spec) ~= "p1" then return end
        for _, r in ipairs(list) do
            local ev = Bis.Evaluate(id, spec, Bis.WornFor(id, spec, r.gear))
            if ev and ev.status ~= "has" then out[id] = (out[id] or 0) + 1 end
        end
    end
    for spec in pairs(bySpec) do
        for _, e in ipairs(d.lists[spec] or {}) do if not e.a then note(e.i, spec) end end
    end
    -- (overrides count as they are, also outside the lists)
    for id, it in pairs(d.items or {}) do
        if it.ov then for _, spec in ipairs(it.p1 or {}) do note(id, spec) end end
    end
    return out
end

---------------------------------------------------------------------------
-- Import "lglc-prio" v1
---------------------------------------------------------------------------
local function str(v, max) return type(v) == "string" and v ~= "" and v:sub(1, max or 80) or nil end
local function specList(v)
    local out = {}
    if type(v) ~= "table" then return out end
    for k = 1, (v.n or #v) do if type(v[k]) == "string" then out[#out + 1] = v[k] end end
    return out
end

-- reads a pasted code; returns the parsed data or nil, error text
function Bis.Parse(text)
    if type(text) ~= "string" then return nil, L.BIS_ERR_EMPTY end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, L.BIS_ERR_EMPTY end
    if text:sub(1, 1) ~= "{" then return nil, L.BIS_ERR_NOT_CODE end
    local j, err = Bis.JsonDecode(text)
    if type(j) ~= "table" then return nil, L.BIS_ERR_BROKEN:format(err or "?") end
    if j.format ~= "lglc-prio" then
        if j.format == "lglc-raid" or j.format == "lglc-addon" then return nil, L.BIS_ERR_WRONG_WAY end
        return nil, L.BIS_ERR_NOT_CODE
    end
    if tonumber(j.v) ~= 1 then return nil, L.BIS_ERR_VERSION:format(tostring(j.v)) end
    local d = {
        rev = tonumber(j.rev) or 0, ex = tonumber(j.exported) or 0, phase = str(j.phase, 16), phaseName = str(j.phaseName, 40),
        scope = j.scope == "spec" and "spec" or "all", specs = {}, order = {}, lists = {}, items = {}, src = {}, sst = {},
    }
    d.raids = specList(j.raids)
    for k = 1, (type(j.specs) == "table" and (j.specs.n or #j.specs) or 0) do
        local x = j.specs[k]
        local key = type(x) == "table" and str(x.key, 12)
        if key then
            d.specs[key] = { n = str(x.name, 40) or key, c = str(x.class, 12), h = x.healer == true or nil, w = tonumber(x.weight) or 1 }
            d.order[#d.order + 1] = key
        end
    end
    local rows = 0
    for spec, list in pairs(type(j.lists) == "table" and j.lists or {}) do
        if type(spec) == "string" and type(list) == "table" then
            local out = {}
            for k = 1, (list.n or #list) do
                local r = list[k]
                local slot, rank, id = type(r) == "table" and str(r[1], 24), r and tonumber(r[2]), r and tonumber(r[3])
                if slot and rank and id and Bis.INV[slot] then
                    out[#out + 1] = { slot = slot, r = rank, i = id, a = (r[4] == 1 or r[4] == true) or nil, d = tonumber(r[5]) }
                end
            end
            d.lists[spec] = out
            rows = rows + #out
        end
    end
    local nItems, nOv = 0, 0
    for id, it in pairs(type(j.items) == "table" and j.items or {}) do
        local n = tonumber(id)
        if n and type(it) == "table" then
            d.items[n] = { p1 = specList(it.p1), p2 = specList(it.p2), p3 = specList(it.p3), none = specList(it.none), ov = (it.ov == 1 or it.ov == true) or nil }
            nItems = nItems + 1
            if d.items[n].ov then nOv = nOv + 1 end
        end
    end
    for id, s in pairs(type(j.src) == "table" and j.src or {}) do
        local n = tonumber(id)
        if n and type(s) == "table" then d.src[n] = { str(s[1], 60), str(s[2], 60) } end
    end
    for id, st in pairs(type(j.suggestionStatus) == "table" and j.suggestionStatus or {}) do
        if type(id) == "string" and (st == "done" or st == "dismissed") then d.sst[id] = st end
    end
    -- enchants (optional: older codes have none, then d.ench stays nil)
    d.ench, d.enInfo = ns.Enchants.Read(j.enchants, j.enchantInfo)
    if rows == 0 and nItems == 0 then return nil, L.BIS_ERR_EMPTY_LISTS end
    d.nRows, d.nItems, d.nOv = rows, nItems, nOv
    local nSpecs = 0
    for _ in pairs(d.lists) do nSpecs = nSpecs + 1 end
    d.nSpecs = nSpecs
    return d
end

-- what an import would change: { newer, older, same, changedSpecs = {...}, changedItems = n }
function Bis.Compare(d)
    local cur = Bis.LiveData()
    local out = { changedSpecs = {}, changedItems = 0 }
    if not cur then out.newer = true; return out end
    if d.rev > (cur.rev or 0) or (d.rev == (cur.rev or 0) and d.ex > (cur.ex or 0)) then out.newer = true
    elseif d.rev == (cur.rev or 0) and d.ex == (cur.ex or 0) then out.same = true
    else out.older = true end
    local function sig(list)
        local parts = {}
        for _, e in ipairs(list or {}) do parts[#parts + 1] = e.slot .. e.r .. ":" .. e.i .. (e.a and "a" or "") .. tostring(e.d) end
        return table.concat(parts, ",")
    end
    for spec, list in pairs(d.lists) do
        if sig(list) ~= sig(cur.lists[spec]) then out.changedSpecs[#out.changedSpecs + 1] = spec end
    end
    table.sort(out.changedSpecs)
    out.changedEnch = ns.Enchants.CountChanges(d, cur)
    local function tiers(it)
        if not it then return "" end
        return table.concat(it.p1, ",") .. "/" .. table.concat(it.p2, ",") .. "/" .. table.concat(it.p3, ",") .. (it.ov and "!" or "")
    end
    for id, it in pairs(d.items) do
        if tiers(it) ~= tiers(cur.items and cur.items[id]) then out.changedItems = out.changedItems + 1 end
    end
    return out
end

-- the data put in: all lists replace everything, one list replaces that spec (and the items)
function Bis.Store(d, by)
    local g = gdb()
    local cur = Bis.LiveData()
    if d.scope == "spec" and cur then
        for spec, list in pairs(d.lists) do cur.lists[spec] = list end
        for spec, x in pairs(d.specs) do
            if not cur.specs[spec] then cur.order[#cur.order + 1] = spec end
            cur.specs[spec] = x
        end
        cur.items = d.items
        for id, s in pairs(d.src) do cur.src[id] = s end
        ns.Enchants.TakeSpecs(cur, d)
        cur.rev, cur.ex, cur.phase, cur.phaseName = d.rev, d.ex, d.phase or cur.phase, d.phaseName or cur.phaseName
        cur.t, cur.by = ns.Now(), by or Names.Me()
        if d.raids and #d.raids > 0 then cur.raids = d.raids end
    else
        -- a new phase: the old lists stay to look back at
        local was, now = Bis.PhaseNumber(cur), Bis.PhaseNumber(d)
        if cur and not cur.partial and was and now and was ~= now then Bis.Phases()[was] = cur end
        g.bis = { rev = d.rev, ex = d.ex, phase = d.phase, phaseName = d.phaseName, specs = d.specs, order = d.order, lists = d.lists,
            items = d.items, src = d.src, sst = d.sst, t = ns.Now(), by = by or Names.Me(), partial = d.partial, raids = d.raids,
            ench = d.ench, enInfo = d.enInfo }
    end
    ns.Enchants.Prune()
    Bis.NoteSeen(Names.Me(), d.rev)
    -- the website handled suggestions
    local sugg = Bis.Suggestions()
    for id, st in pairs(d.sst or {}) do
        if sugg[id] and sugg[id].st ~= st then sugg[id].st = st; sugg[id].web = true end
    end
    if Bis.LiveData() then Bis.LiveData().sst = d.sst or (Bis.LiveData().sst) end
    changed()
end

-- may I import lists and send them to the guild? officers and the council
function Bis.MayImport()
    return ns.Admin and ns.Admin.CanEditLC() or false
end

-- the officer pastes a code: checks, stores, sends to the guild
function Bis.Import(text, sendToGuild, parsed)
    if not Bis.MayImport() then return nil, L.BIS_ERR_NOT_ALLOWED end
    local d, err = parsed, nil
    if not d then d, err = Bis.Parse(text) end
    if not d then return nil, err end
    local cmp = Bis.Compare(d)
    if cmp.older then return nil, L.BIS_ERR_OLDER:format(d.rev, (Bis.LiveData() or {}).rev or 0) end
    if d.scope == "spec" and not Bis.LiveData() then return nil, L.BIS_ERR_SPEC_FIRST end
    Bis.Store(d, Names.Me())
    if sendToGuild then Bis.SendAll("GUILD") end
    return d, cmp
end

---------------------------------------------------------------------------
-- Guild: compact codes, version check at login, whispered catch up
--   LBA announce { rev, ex, en }    GUILD: "I have this version" (en: with enchants)
--   LBQ ask      { rev, ex, nen, et }  GUILD: login, newer versions answer with LBA
--                (nen: my lists came without enchants, et: my newest own enchant change)
--   LBR request  { specs, en }      WHISPER to an LBA sender (nil = all; en: only the enchants)
--   LBE enchants { eo } GUILD: own changes; { rev, ex, en, ei, eo } WHISPER: answer to LBR
--   LBG suggestion { x } / { id, st }   GUILD, or WHISPER to an officer who missed it
--   LBK receipt  { id }             WHISPER: the officer has the suggestion
--   LBD data     { ... }            GUILD (after import) or WHISPER (catch up)
--   LBS loot spec { who, s, t }     GUILD
--   LBG suggestion { x } / status { id, st }  GUILD
---------------------------------------------------------------------------
local function packList(list)
    local parts = {}
    for _, e in ipairs(list) do
        parts[#parts + 1] = table.concat({ SLOT_INDEX[e.slot] or 0, e.r, e.i, e.a and 1 or 0, e.d and ("%g"):format(e.d) or "" }, ",")
    end
    return table.concat(parts, ";")
end
local function unpackList(s)
    local out = {}
    for row in tostring(s or ""):gmatch("[^;]+") do
        local slot, r, i, a, d = row:match("^(%d+),(%d+),(%d+),(%d),(.*)$")
        local name = slot and Bis.SLOT_ORDER[tonumber(slot)]
        if name then out[#out + 1] = { slot = name, r = tonumber(r), i = tonumber(i), a = a == "1" or nil, d = tonumber(d) } end
    end
    return out
end
Bis.PackList, Bis.UnpackList = packList, unpackList

-- the data as a message: specs filtered (nil = all)
function Bis.Pack(specs)
    local d = Bis.LiveData()
    if not d then return nil end
    local want
    if specs then want = {}; for _, s in ipairs(specs) do want[s] = true end end
    local pos = {}
    for k, s in ipairs(d.order) do pos[s] = k end
    local function idx(list)
        local out = {}
        for _, s in ipairs(list or {}) do out[#out + 1] = pos[s] or s end
        return out
    end
    local lists, srcIds = {}, {}
    for spec, list in pairs(d.lists) do
        if not want or want[spec] then
            lists[spec] = packList(list)
            for _, e in ipairs(list) do srcIds[e.i] = true end
        end
    end
    local items = {}
    for id, it in pairs(d.items) do
        items[id] = { idx(it.p1), idx(it.p2), idx(it.p3), idx(it.none), it.ov and 1 or nil }
    end
    local src = {}
    for id in pairs(srcIds) do if d.src[id] then src[id] = d.src[id] end end
    local specsOut = {}
    for _, s in ipairs(d.order) do
        local x = d.specs[s]
        specsOut[#specsOut + 1] = { s, x.n, x.c, x.h and 1 or 0, x.w or 1 }
    end
    -- (enchants are small: always those of every spec; older versions skip the fields)
    local en, ei = ns.Enchants.Pack(d)
    return { rev = d.rev, ex = d.ex, ph = d.phase, pn = d.phaseName, by = d.by, sp = specsOut, l = lists, it = items, src = src,
        sst = d.sst, part = want and true or nil, ra = d.raids, en = en, ei = ei, eo = ns.Enchants.OwnList() }
end

function Bis.Unpack(m)
    if type(m) ~= "table" or type(m.sp) ~= "table" or type(m.l) ~= "table" then return nil end
    local d = { rev = tonumber(m.rev) or 0, ex = tonumber(m.ex) or 0, phase = str(m.ph, 16), phaseName = str(m.pn, 40),
        specs = {}, order = {}, lists = {}, items = {}, src = {}, sst = {}, scope = "all", partial = m.part and true or nil }
    d.raids = {}
    for _, r in ipairs(type(m.ra) == "table" and m.ra or {}) do if type(r) == "string" then d.raids[#d.raids + 1] = r end end
    for _, x in ipairs(m.sp) do
        if type(x) == "table" and type(x[1]) == "string" then
            d.specs[x[1]] = { n = str(x[2], 40) or x[1], c = str(x[3], 12), h = x[4] == 1 or nil, w = tonumber(x[5]) or 1 }
            d.order[#d.order + 1] = x[1]
        end
    end
    local function names(list)
        local out = {}
        for _, v in ipairs(type(list) == "table" and list or {}) do
            local s = type(v) == "number" and d.order[v] or (type(v) == "string" and v) or nil
            if s then out[#out + 1] = s end
        end
        return out
    end
    for spec, s in pairs(m.l) do if type(spec) == "string" then d.lists[spec] = unpackList(s) end end
    for id, it in pairs(type(m.it) == "table" and m.it or {}) do
        local n = tonumber(id)
        if n and type(it) == "table" then d.items[n] = { p1 = names(it[1]), p2 = names(it[2]), p3 = names(it[3]), none = names(it[4]), ov = it[5] == 1 or nil } end
    end
    for id, s in pairs(type(m.src) == "table" and m.src or {}) do
        local n = tonumber(id)
        if n and type(s) == "table" then d.src[n] = { str(s[1], 60), str(s[2], 60) } end
    end
    for id, st in pairs(type(m.sst) == "table" and m.sst or {}) do
        if type(id) == "string" and (st == "done" or st == "dismissed") then d.sst[id] = st end
    end
    d.ench, d.enInfo = ns.Enchants.Unpack(m.en, m.ei)
    return d
end

-- the lists I need: all for the council, else my loot spec
local function wanted()
    if Bis.MayImport() then return nil end
    local spec = Bis.SpecOf(Names.Me())
    return spec and { spec } or nil
end
Bis.Wanted = wanted

-- do I have what I need of this version?
-- (en: the other side has them with enchants)
local function complete(rev, ex, en)
    local d = Bis.LiveData()
    if not d then return false end
    if (d.rev or 0) < rev or ((d.rev or 0) == rev and (d.ex or 0) < ex) then return false end
    if en and not d.ench and d.rev == rev and d.ex == ex then return false end
    if d.partial then
        local want = wanted()
        if not want then return false end
        for _, s in ipairs(want) do if not d.lists[s] then return false end end
    end
    return true
end
Bis.Complete = complete

function Bis.SendAll(channel, target, specs)
    local m = Bis.Pack(specs)
    if not m then return false end
    local specsOut = {}
    for k, x in pairs(Bis.Specs()) do
        if type(x) == "table" and x.s then specsOut[k] = { x.s, x.t or 0, x.by } end
    end
    m.ls = specsOut
    return Comm.Send("LBD", m, channel, { target = target, priority = "bulk" })
end

local function takeSpecs(list)
    local mine = Bis.Specs()
    for k, x in pairs(type(list) == "table" and list or {}) do
        local key = Names.Key(k)
        if key and type(x) == "table" and type(x[1]) == "string" then
            local t = tonumber(x[2]) or 0
            if not mine[key] or (mine[key].t or 0) < t then mine[key] = { s = x[1], t = t, by = type(x[3]) == "string" and x[3] or nil } end
        end
    end
end

local askedFrom, askedEnch
Comm.Register("LBD", function(data, sender, channel)
    if channel ~= "GUILD" and channel ~= "WHISPER" then return end
    if not ns.Guild.IsMember(sender) and not Names.Same(sender, Names.Me()) then return end
    if channel == "GUILD" then
        -- (only the council sends the lists to everybody)
        if not ns.Guild.IsOfficer(sender) and not Council.IsCouncilMember(sender) then return end
    elseif not Comm.Expected("lb-data", sender) then
        return
    end
    local d = Bis.Unpack(data)
    if not d then return end
    takeSpecs(data.ls)
    ns.Enchants.TakeOwn(data.eo)
    local cur = Bis.LiveData()
    local newer = not cur or d.rev > (cur.rev or 0) or (d.rev == (cur.rev or 0) and d.ex > (cur.ex or 0))
    local fills = cur and d.rev == cur.rev and d.ex == cur.ex and cur.partial
    if newer then
        Bis.Store(d, type(data.by) == "string" and data.by or sender)
        if channel == "GUILD" then ns.Print(L.BIS_RECEIVED:format(d.rev, Names.Display(sender))) end
    elseif fills then
        for spec, list in pairs(d.lists) do cur.lists[spec] = list end
        for id, s in pairs(d.src) do cur.src[id] = s end
        if not d.partial then cur.partial = nil end
        if d.ench and not cur.ench then cur.ench, cur.enInfo = d.ench, d.enInfo; ns.Enchants.Prune() end
        changed()
    else
        changed()
    end
    askedFrom = nil
    -- an older version sent them without enchants: ask once whether somebody has these
    local now = Bis.LiveData()
    if channel == "WHISPER" and now and not now.ench and not askedEnch then askedEnch = true; ns.After(20, Bis.Ask) end
end)

Comm.Register("LBA", function(data, sender, channel)
    if channel ~= "GUILD" or Names.Same(sender, Names.Me()) then return end
    Bis.NoteSeen(sender, data.rev)
    local rev, ex = tonumber(data.rev) or 0, tonumber(data.ex) or 0
    local d = Bis.LiveData()
    -- someone else already answered with this (or a newer) version
    if d and (rev > (d.rev or 0) or (rev == (d.rev or 0) and ex >= (d.ex or 0) and (data.en or not d.ench))) then Comm.Answered("lb") end
    if complete(rev, ex, data.en) or askedFrom then return end
    askedFrom = sender
    Comm.Expect("lb-data", 600)
    Comm.Expected("lb-data", sender)   -- (locks the sender in)
    -- the same lists, only the enchants are missing here: just these
    local onlyEnch = data.en and complete(rev, ex) or nil
    Comm.Send("LBR", { specs = wanted(), en = onlyEnch }, "WHISPER", { target = sender, priority = "normal" })
    ns.After(600, function() askedFrom = nil end)
end)

Comm.Register("LBQ", function(data, sender, channel)
    if channel ~= "GUILD" or Names.Same(sender, Names.Me()) then return end
    Bis.NoteSeen(sender, data.rev)
    takeSpecs(data.ls)
    ns.Enchants.Answer(data.et)
    local d = Bis.LiveData()
    if not d or d.partial then return end
    local rev, ex = tonumber(data.rev) or 0, tonumber(data.ex) or 0
    if (d.rev or 0) > rev or ((d.rev or 0) == rev and (d.ex or 0) > ex) or (data.part and (d.rev or 0) == rev)
        or (data.nen and d.ench and d.rev == rev and d.ex == ex) then
        Comm.ReplyOnce("lb", 2, 9, function() Comm.Send("LBA", { rev = d.rev, ex = d.ex, en = d.ench and true or nil }, "GUILD", { priority = "normal" }) end)
    end
end)

Comm.Register("LBR", function(data, sender, channel)
    if channel ~= "WHISPER" or not ns.Guild.IsMember(sender) then return end
    local d = Bis.LiveData()
    if not d or d.partial then return end
    if data.en then
        local en, ei = ns.Enchants.Pack(d)
        if en then Comm.Send("LBE", { rev = d.rev, ex = d.ex, en = en, ei = ei, eo = ns.Enchants.OwnList() }, "WHISPER", { target = sender, priority = "bulk" }) end
        return
    end
    local specs
    if type(data.specs) == "table" then
        specs = {}
        for _, s in ipairs(data.specs) do if type(s) == "string" and d.lists[s] then specs[#specs + 1] = s end end
        if #specs == 0 then specs = nil end
    end
    Bis.SendAll("WHISPER", sender, specs)
end)

Comm.Register("LBE", function(data, sender, channel)
    if Names.Same(sender, Names.Me()) then return end
    if channel == "GUILD" then
        -- own changes: only from the council, like the lists
        if not ns.Guild.IsOfficer(sender) and not Council.IsCouncilMember(sender) then return end
        if data.all then Comm.Answered("lbe") end   -- (a single new change answers nobody)
        if ns.Enchants.TakeOwn(data.eo) then changed() end
        return
    end
    if channel ~= "WHISPER" or not ns.Guild.IsMember(sender) or not Comm.Expected("lb-data", sender) then return end
    askedFrom = nil
    ns.Enchants.TakeOwn(data.eo)
    local d = Bis.LiveData()
    if d and not d.ench and d.rev == tonumber(data.rev) and d.ex == tonumber(data.ex) then
        d.ench, d.enInfo = ns.Enchants.Unpack(data.en, data.ei)
        ns.Enchants.Prune()
    end
    changed()
end)

-- my version to the guild (login, after a loot spec change)
function Bis.Ask()
    if not IsInGuild() then return false end
    local d = Bis.LiveData()
    local own = {}
    local me = Names.Me()
    local mine = me and Bis.Specs()[Names.Key(me)]
    if mine then own[Names.Key(me)] = { mine.s, mine.t or 0, mine.by } end
    Comm.Send("LBQ", { rev = d and d.rev or 0, ex = d and d.ex or 0, part = d and d.partial or nil, ls = own,
        nen = d and not d.ench or nil, et = ns.Enchants.Newest() }, "GUILD", { priority = "normal" })
    return true
end

---------------------------------------------------------------------------
-- Loot spec
---------------------------------------------------------------------------
function Bis.SetSpec(key, spec)
    key = Names.Key(key)
    if not key or not spec then return end
    local mine = Names.Same(key, Names.Me())
    if not mine and not Bis.MayImport() then return end
    local t = ns.Now()
    Bis.Specs()[key] = { s = spec, t = t, by = Names.Me() }
    changed()
    if IsInGuild() then Comm.Send("LBS", { who = key, s = spec, t = t }, "GUILD", { priority = "normal" }) end
    -- a raider with only his own list asks for the new one
    local d = Bis.LiveData()
    if mine and d and d.partial and not d.lists[spec] then Bis.Ask() end
end

Comm.Register("LBS", function(data, sender, channel)
    if channel ~= "GUILD" then return end
    local who = Names.Key(data.who)
    if not who or type(data.s) ~= "string" then return end
    if not Names.Same(who, sender) and not ns.Guild.IsOfficer(sender) and not Council.IsCouncilMember(sender) then return end
    local cur = Bis.Specs()[who]
    local t = tonumber(data.t) or ns.Now()
    if cur and (cur.t or 0) >= t then return end
    Bis.Specs()[who] = { s = data.s, t = t, by = sender }
    changed()
end)

---------------------------------------------------------------------------
-- Suggestions: a raider suggests, the officers see them, the website decides
--   kind: "bis" (item as BiS), "alt" (item as alternative), "order" (new order), "new"
---------------------------------------------------------------------------
local function cleanSuggestion(x)
    if type(x) ~= "table" or type(x.id) ~= "string" or type(x.author) ~= "string" then return nil end
    local kinds = { bis = true, alt = true, order = true, new = true }
    local order
    if type(x.order) == "table" then
        order = {}
        for _, id in ipairs(x.order) do if tonumber(id) then order[#order + 1] = tonumber(id) end end
    end
    return { id = x.id:sub(1, 80), t = tonumber(x.t) or ns.Now(), author = x.author:sub(1, 60), class = str(x.class, 12),
        spec = str(x.spec, 12), phase = str(x.phase, 16), slot = str(x.slot, 24), kind = kinds[x.kind] and x.kind or "new",
        item = tonumber(x.item), replaces = tonumber(x.replaces), order = order, note = str(x.note, 240), listRev = tonumber(x.listRev),
        st = (x.st == "done" or x.st == "dismissed") and x.st or "open" }
end

function Bis.Suggest(spec, slot, kind, item, replaces, note, order)
    local me = Names.Me()
    if not me or not spec or not slot then return nil end
    local d = Bis.LiveData()
    local t = ns.Now()
    local x = cleanSuggestion({ id = me .. ":" .. t, t = t, author = me, class = classOf(me), spec = spec, phase = d and d.phase,
        slot = slot, kind = kind, item = itemId(item), replaces = itemId(replaces), note = note, order = order, listRev = d and d.rev })
    Bis.Suggestions()[x.id] = x
    changed()
    if IsInGuild() then Comm.Send("LBG", { x = x }, "GUILD", { priority = "normal" }) end
    return x
end

-- an officer marks it: "done" (taken to the website), "dismissed", "open"
function Bis.SetSuggestionState(id, st)
    local x = Bis.Suggestions()[id]
    if not x or not Bis.MayImport() then return end
    x.st, x.by, x.stT = st, Names.Me(), ns.Now()
    changed()
    if IsInGuild() then Comm.Send("LBG", { id = id, st = st }, "GUILD", { priority = "normal" }) end
end

function Bis.DeleteSuggestion(id)
    local x = Bis.Suggestions()[id]
    if not x then return end
    if not Names.Same(x.author, Names.Me()) and not Bis.MayImport() then return end
    Bis.Suggestions()[id] = nil
    changed()
end

Comm.Register("LBG", function(data, sender, channel)
    if channel ~= "GUILD" and channel ~= "WHISPER" then return end
    local list = Bis.Suggestions()
    if type(data.x) == "table" then
        local x = cleanSuggestion(data.x)
        if not x or not Names.Same(x.author, sender) then return end
        local cur = list[x.id]
        if cur then x.st = cur.st end
        list[x.id] = x
        changed()
        -- receipt: the author stops sending it to us
        if Bis.MayImport() then Comm.Send("LBK", { id = x.id }, "WHISPER", { target = sender, priority = "bulk" }) end
        if not cur and Bis.MayImport() then ns.Print(L.BIS_NEW_SUGGESTION:format(Names.Display(sender), Bis.SpecName(x.spec))) end
    elseif channel == "GUILD" and type(data.id) == "string" and list[data.id] then
        if not ns.Guild.IsOfficer(sender) and not Council.IsCouncilMember(sender) then return end
        local st = data.st
        if st == "done" or st == "dismissed" or st == "open" then
            list[data.id].st, list[data.id].by, list[data.id].stT = st, sender, ns.Now()
            changed()
        end
    end
end)

-- Delivery like the bug reports: officers who are offline get a suggestion
-- later. The author keeps who confirmed it (x.acks, own copy only) and
-- whispers it to every online officer without a receipt – at login and
-- whenever an officer comes online – for 30 days.
local KEEP_DAYS = 30
local function needsDelivery(x)
    return Names.Same(x.author, Names.Me()) and x.st == "open" and (ns.Now() - (x.t or 0)) < KEEP_DAYS * 86400
end
function Bis.FlushSuggestions()
    if not IsInGuild() or not ns.Bugs or not ns.Bugs.Targets then return 0 end
    local _, officers = ns.Bugs.Targets()
    local sent = 0
    for _, x in pairs(Bis.Suggestions()) do
        if needsDelivery(x) then
            x.acks = type(x.acks) == "table" and x.acks or {}
            for _, key in ipairs(officers) do
                if not x.acks[key] then
                    local out = {}
                    for k, v in pairs(x) do if k ~= "acks" then out[k] = v end end
                    Comm.Send("LBG", { x = out }, "WHISPER", { target = Names.Display(key), priority = "bulk" })
                    sent = sent + 1
                end
            end
        end
    end
    return sent
end
Comm.Register("LBK", function(data, sender, channel)
    if channel ~= "WHISPER" or type(data.id) ~= "string" then return end
    if not ns.Guild.IsOfficer(sender) and not Council.IsCouncilMember(sender) then return end
    local x = Bis.Suggestions()[data.id]
    if not x or not Names.Same(x.author, Names.Me()) then return end
    x.acks = type(x.acks) == "table" and x.acks or {}
    x.acks[Names.Key(sender) or sender] = true
end)
local officersOnline = {}
ns.On("LG_ROSTER", function()
    if ns.Bugs and ns.Bugs.NewOfficerOnline and ns.Bugs.NewOfficerOnline(officersOnline) then
        ns.Debounce("bis-sugg-flush", 4, Bis.FlushSuggestions)
    end
end)
ns.On("LG_READY", function() ns.After(12, Bis.FlushSuggestions) end)

-- open suggestions for the officers, newest first
function Bis.OpenSuggestions(all)
    local out = {}
    for _, x in pairs(Bis.Suggestions()) do
        if all or x.st == "open" then out[#out + 1] = x end
    end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end
function Bis.MySuggestions()
    local out = {}
    for _, x in pairs(Bis.Suggestions()) do
        if Names.Same(x.author, Names.Me()) then out[#out + 1] = x end
    end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

-- a suggestion as one line for the website's review (the officer copies it)
function Bis.SuggestionText(x)
    local function name(id) return id and (Items.NameText(id) or ("#" .. id)) or "–" end
    local kind = ({ bis = L.BIS_SUG_AS_BIS, alt = L.BIS_SUG_AS_ALT, order = L.BIS_SUG_ORDER, new = L.BIS_SUG_NEW })[x.kind] or x.kind
    local parts = { Names.Display(x.author), Bis.SpecName(x.spec, true), x.slot or "", kind .. ": " .. name(x.item) }
    if x.replaces then parts[#parts + 1] = L.BIS_SUG_INSTEAD:format(name(x.replaces)) end
    if x.note then parts[#parts + 1] = "\"" .. x.note .. "\"" end
    return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- Observer log: every session this client sees (any role), for the website
---------------------------------------------------------------------------
local LOG_DAYS, LOG_MAX = 45, 60
local function snapshot(s)
    if not s or s.test or not s.id then return end
    local log = Bis.Log()
    local zone = ns.Call(GetInstanceInfo)
    local old = log[tostring(s.id)]
    local x = { id = tostring(s.id), started = s.started, ended = s.ended and (old and old.ended or ns.Now()) or nil,
        zone = (old and old.zone) or (type(zone) == "string" and zone ~= "" and zone or nil), ml = s.ml, items = {}, t = ns.Now() }
    for i, item in ipairs(s.items) do
        local responses = {}
        for key, c in pairs(s.cand[i] or {}) do
            if type(c) == "table" and c.r ~= "wait" then
                local ev = Bis.Candidate(s, i, key, c)
                local info = Council.ResponseInfo(c.r, s)
                responses[#responses + 1] = { name = c.name or key, key = key, class = ev.class, spec = ev.spec, r = info and info.t, rk = c.r,
                    n = c.n, il = c.il, roll = c.roll, g = c.g, prio = Bis.HasData() and ev.tier or nil,
                    status = Bis.HasData() and ev.status or nil }
            end
        end
        local votes = {}
        for cand, voters in pairs(s.votes[i] or {}) do
            local list = {}
            for v in pairs(voters) do list[#list + 1] = v end
            if #list > 0 then votes[cand] = list end
        end
        local oldItem = old and old.items[i]
        x.items[i] = { s = item.s, boss = (oldItem and oldItem.boss) or s.boss or Council.LastBoss(), awarded = item.awarded, ar = item.ar,
            at = item.awarded and ((oldItem and oldItem.awarded == item.awarded and oldItem.at) or ns.Now()) or nil,
            responses = responses, votes = votes }
    end
    log[x.id] = x
end

function Bis.Record()
    local s = Council.session
    if s and not s.test then ns.Safe(snapshot, s) end
end

-- old sessions go after LOG_DAYS (and beyond LOG_MAX)
function Bis.PruneLog()
    local log = Bis.Log()
    local list = {}
    local cut = ns.Now() - LOG_DAYS * 86400
    for id, x in pairs(log) do
        if type(x) ~= "table" or (x.t or 0) < cut then log[id] = nil else list[#list + 1] = x end
    end
    table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
    for k = LOG_MAX + 1, #list do log[list[k].id] = nil end
end

-- sessions of the last hours, newest last
function Bis.RecentSessions(hours)
    local out = {}
    local cut = ns.Now() - (hours or 16) * 3600
    for _, x in pairs(Bis.Log()) do
        if (x.started or x.t or 0) >= cut then out[#out + 1] = x end
    end
    table.sort(out, function(a, b) return (a.started or 0) < (b.started or 0) end)
    return out
end

---------------------------------------------------------------------------
-- Export "lglc-addon" v1 (what goes to the website)
---------------------------------------------------------------------------
local J, A = Council.JsonObject, Council.JsonArray
local function web(key, raw) return Council.WebName(key, raw) end
local function whole(v) v = tonumber(v); return v and math.floor(v) or nil end

-- awards in the loot history of the last hours
function Bis.RecentAwards(hours)
    local out = {}
    local cut = ns.Now() - (hours or 16) * 3600
    local all = Council.AllRecords and Council.AllRecords() or {}
    for _, r in ipairs(all) do
        if (r.t or 0) >= cut and r.to and not r.test then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.t or 0) < (b.t or 0) end)
    return out
end

-- loot specs changed since the last export
function Bis.ChangedSpecs()
    local out = {}
    local since = gdb().bisSpecsSent or 0
    for key, x in pairs(Bis.Specs()) do
        if type(x) == "table" and (x.t or 0) > since then out[#out + 1] = { key = key, x = x } end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

-- parts: { raid = true, awards = true, sessions = true, suggestions = true, specs = true }
function Bis.ExportAddon(parts, hours)
    hours = hours or 16
    local d = Bis.LiveData()
    local fields, nf = {}, 0
    local function put(k, v) fields[nf + 1], fields[nf + 2] = k, v; nf = nf + 2 end
    put("format", "lglc-addon"); put("v", 1); put("addon", ns.version); put("exported", whole(ns.Now())); put("by", web(Names.Me()))
    put("guild", (ns.Call(GetGuildInfo, "player"))); put("listRev", d and d.rev or nil)
    local counts = {}
    if parts.raid then
        local _, obj = Council.RaidExport()
        if obj and obj.jsonObj then
            local src, out, n = obj.jsonObj, {}, 0
            for k = 1, src.n, 2 do
                if src[k] ~= "format" and src[k] ~= "v" then n = n + 2; out[n - 1], out[n] = src[k], src[k + 1] end
            end
            out.n = n
            put("raid", { jsonObj = out })
            counts.raid = true
        end
    end
    if parts.sessions or parts.awards then
        local sessions = {}
        for _, x in ipairs(Bis.RecentSessions(hours)) do
            local items = {}
            for _, it in ipairs(x.items or {}) do
                local responses = {}
                for _, r in ipairs(it.responses or {}) do
                    local gear = {}
                    for _, g in ipairs(type(r.g) == "table" and r.g or {}) do if type(g) == "string" then gear[#gear + 1] = g end end
                    responses[#responses + 1] = J("name", web(r.key, r.name), "class", r.class, "spec", r.spec, "response", r.r,
                        "responseKey", r.rk, "note", r.n or "", "ilvl", r.il, "roll", r.roll, "gear", A(gear), "prio", r.prio, "status", r.status)
                end
                local votes = {}
                for cand, list in pairs(it.votes or {}) do
                    local names = {}
                    for _, v in ipairs(list) do names[#names + 1] = web(v) end
                    votes[#votes + 1] = web(cand); votes[#votes + 1] = A(names)
                end
                votes.n = #votes
                items[#items + 1] = J("item", it.s, "boss", it.boss, "awarded", it.awarded and web(it.awarded) or nil,
                    "reason", type(it.ar) == "string" and it.ar:match("^reason:(.*)") or nil, "awardedAt", whole(it.at),
                    "responses", A(responses), "votes", { jsonObj = votes })
            end
            sessions[#sessions + 1] = J("id", x.id, "started", whole(x.started), "ended", whole(x.ended), "zone", x.zone,
                "ml", web(x.ml), "test", false, "items", A(items))
        end
        if parts.sessions then put("sessions", A(sessions)); counts.sessions = #sessions end
    end
    if parts.awards then
        local awards = {}
        for _, r in ipairs(Bis.RecentAwards(hours)) do
            local reason = type(r.rk) == "string" and r.rk:match("^reason:(.*)") or nil
            awards[#awards + 1] = J("id", r.id or (tostring(r.t) .. ":" .. tostring(r.i)), "t", whole(r.t), "item", r.i, "to", web(r.to),
                "response", r.r, "responseKey", r.rk, "reason", reason, "by", web(r.by), "zone", r.z, "boss", r.b, "votes", r.v)
        end
        put("awards", A(awards))
        counts.awards = #awards
    end
    if parts.suggestions then
        local list = {}
        for _, x in ipairs(Bis.OpenSuggestions()) do
            list[#list + 1] = J("id", x.id, "t", whole(x.t), "author", web(x.author), "class", x.class, "spec", x.spec, "phase", x.phase,
                "slot", x.slot, "kind", x.kind, "item", x.item, "replaces", x.replaces, "order", x.order and A(x.order) or nil,
                "note", x.note, "listRev", x.listRev)
        end
        put("suggestions", A(list))
        counts.suggestions = #list
    end
    if parts.specs then
        local list = {}
        for _, e in ipairs(Bis.ChangedSpecs()) do
            list[#list + 1] = J("name", web(e.key), "class", classOf(e.key), "spec", e.x.s, "t", whole(e.x.t), "by", web(e.x.by))
        end
        put("lootSpecs", A(list))
        counts.specs = #list
        gdb().bisSpecsSent = ns.Now()
    end
    local text = Council.JsonEncode({ jsonObj = (function() fields.n = nf; return fields end)() })
    -- (the game's edit boxes read "|" as an escape)
    text = text:gsub("|", "/")
    return text, counts
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.On("LG_COUNCIL", function()
    if Council.session and not Council.session.test then ns.Debounce("bis-record", 2, Bis.Record) end
end)

-- the lists that come with the addon (BisDefault.lua): taken when the guild has
-- none or older ones; read once, then the text is dropped from memory
function Bis.ApplyDefault()
    local def = ns.BisDefault
    if not def or not def.Take then return false end
    local cur = Bis.LiveData()
    -- (a raider's newer partial lists stay: the full ones come from the guild)
    local older = not cur or (cur.rev or 0) < def.rev or ((cur.rev or 0) == def.rev and ((cur.ex or 0) < def.ex or cur.partial))
    local text = def.Take()
    if not older or not text then return false end
    local d = Bis.Parse(text)
    if not d then return false end
    Bis.Store(d, "Addon")
    return true
end

function Bis:OnLogin()
    ns.After(3, function() if IsInGuild() then pcall(Bis.ApplyDefault) end end)
    ns.After(30, function()
        Bis.PruneLog()
        if IsInGuild() then Bis.Ask() end
        if IsInGuild() and ns.BisWeights then ns.After(5, ns.BisWeights.AskGuild) end
        -- my open suggestions once more (officers who were offline)
        local cut = ns.Now() - 14 * 86400
        for _, x in ipairs(Bis.MySuggestions()) do
            if x.st == "open" and (x.t or 0) > cut and IsInGuild() then Comm.Send("LBG", { x = x }, "GUILD", { priority = "bulk" }) end
        end
    end)
end

---------------------------------------------------------------------------
-- Display helpers (council window, popup, pages)
---------------------------------------------------------------------------
Bis.TIER_HEX = { p1 = "fff2a33a", p2 = "ff5aa9f0", p3 = "ffa39d98", none = "ff6d6764" }
Bis.TIER_RGB = { p1 = { 0.95, 0.64, 0.23 }, p2 = { 0.35, 0.66, 0.94 }, p3 = { 0.64, 0.62, 0.60 }, none = { 0.43, 0.40, 0.39 } }
function Bis.TierText(t)
    if not t or t == "none" or not Bis.TIER_HEX[t] then return "|c" .. Bis.TIER_HEX.none .. "–|r" end
    return "|c" .. Bis.TIER_HEX[t] .. t:upper() .. "|r"
end
-- "Fury · Arms · Enhancement" (at most n, then "+2")
function Bis.SpecNames(list, n)
    local out = {}
    n = n or 4
    for k, spec in ipairs(list or {}) do
        if k > n then out[#out + 1] = "+" .. (#list - n); break end
        out[#out + 1] = Bis.SpecName(spec)
    end
    return table.concat(out, " · ")
end
-- the same as icons, for tight lines; named = icon and name (tooltips)
function Bis.SpecIcons(list, n, size, named)
    local out = {}
    for k, spec in ipairs(list or {}) do
        if k > n then out[#out + 1] = "+" .. (#list - n); break end
        out[#out + 1] = Bis.SpecIcon(spec, size) .. (named and (" " .. Bis.SpecName(spec)) or "")
    end
    return table.concat(out, named and " · " or " ")
end
-- class colour of a spec
function Bis.SpecHex(spec)
    local x = Bis.SpecInfo(spec)
    local c = x and RAID_CLASS_COLORS and RAID_CLASS_COLORS[x.class or ""]
    if not c then return "ffe6e3e0" end
    return ("ff%02x%02x%02x"):format(math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255))
end
function Bis.When(t)
    if not t or t <= 0 then return "?" end
    return date("%d %b %H:%M", t)
end
-- "10 min ago", "yesterday"
function Bis.Ago(t)
    local d = ns.Now() - (t or 0)
    if d < 3600 then return L.BIS_AGO_MIN:format(math.max(1, math.floor(d / 60))) end
    if d < 86400 then return L.BIS_AGO_H:format(math.floor(d / 3600)) end
    if d < 2 * 86400 then return L.BIS_YESTERDAY end
    return L.BIS_DAYS_AGO:format(math.floor(d / 86400))
end
