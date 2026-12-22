-- BiS Manager: stat weights per spec and what an item is worth with them.
-- The defaults come from the EP presets of WoWSims Forever (MIT licence,
-- github.com/wowsims/forever, ui/specs/*/presets.ts), turned from "per rating
-- point" into "per 1 %" with the sim's rates (hit 10, crit 14, haste 10, expertise
-- 10, dodge 12, parry 15 rating per 1 %). Specs the sim has no preset for are made
-- from its nearest presets (mages and warlocks from its casters, healers from its
-- priest healers); protection paladins and Shockadins keep our own estimates. The loot council
-- changes them per spec (BiS Manager › Weights) for the whole guild; everyone sees them.
-- An item's stats: the game's GetItemStats where it has them, plus the tooltip
-- lines (equip effects like spell damage, hit and crit, which vanilla items carry
-- as "Equip:" lines).
local _, ns = ...
local L = ns.L
local W = {}
ns.BisWeights = W

-- the stats in the order of the Weights page: key, label, percent (value per 1 %)
W.STATS = {
    { "str", "Strength" }, { "agi", "Agility" }, { "sta", "Stamina" }, { "int", "Intellect" }, { "spi", "Spirit" },
    { "ap", "Attack Power" }, { "rap", "Ranged Attack Power" }, { "feralap", "Feral Attack Power" },
    { "sp", "Spell Damage" }, { "heal", "Healing" },
    { "arcane", "Arcane Spell Damage" }, { "fire", "Fire Spell Damage" }, { "frost", "Frost Spell Damage" },
    { "holy", "Holy Spell Damage" }, { "nature", "Nature Spell Damage" }, { "shadow", "Shadow Spell Damage" },
    { "hit", "Hit", true }, { "crit", "Crit", true }, { "spellhit", "Spell Hit", true }, { "spellcrit", "Spell Crit", true },
    { "haste", "Haste", true }, { "exp", "Expertise", true }, { "arp", "Armor Penetration" }, { "spen", "Spell Penetration" },
    { "mp5", "Mana per 5" }, { "wdps", "Weapon DPS" }, { "rdps", "Ranged Weapon DPS" }, { "wskill", "Weapon Skill" },
    { "armor", "Armor" }, { "def", "Defense" }, { "dodge", "Dodge", true }, { "parry", "Parry", true },
    { "block", "Block", true }, { "blockvalue", "Block Value" },
}
W.LABEL, W.PERCENT = {}, {}
for _, s in ipairs(W.STATS) do W.LABEL[s[1]] = s[2]; W.PERCENT[s[1]] = s[3] or nil end

-- our own estimates (see the top); the main stat of each spec is 1
W.DEFAULT = {
    -- Druid (WoWSims: Pre-Raid BiS, Bear, Cat; restoration: own)
    bal    = { int = 0.23, spi = 0.02, sp = 1, arcane = 0.62, nature = 0.38, hit = 11.5, crit = 10.08, haste = 10, mp5 = 0.08 },
    ftank  = { sta = 1.11, str = 0.46, agi = 0.44, ap = 0.21, feralap = 0.21, hit = 7.33, crit = 4.83, haste = 1.49, arp = 0.07,
               exp = 21.49, def = 1.87, dodge = 2.67, armor = 0.2 },
    fdps   = { str = 0.6, agi = 0.68, int = 0.05, spi = 0.02, ap = 0.24, feralap = 0.24, hit = 5.75, crit = 7.42, haste = 2.07,
               arp = 0.08, exp = 5.5, mp5 = 0.07 },
    rdru   = { heal = 1, crit = 3.22, haste = 4.8, int = 0.3, spi = 0.25, mp5 = 0.6 }, -- like the sim's Holy Raid Healing
    -- Hunter (WoWSims: Turret, Weave, Melee; gear attack power counts for both)
    bm     = { agi = 1, int = 0.81, spi = 0.21, ap = 0.34, rap = 0.34, arp = 0.12, hit = 13.2, crit = 12.18, haste = 7.1, mp5 = 0.66, rdps = 2.63 },
    mm     = { agi = 1, int = 0.81, spi = 0.21, ap = 0.34, rap = 0.34, arp = 0.12, hit = 13.2, crit = 12.18, haste = 7.1, mp5 = 0.66, rdps = 2.63 },
    sv     = { agi = 1, str = 0.22, int = 0.44, spi = 0.03, ap = 0.39, rap = 0.19, arp = 0.14, hit = 14.3, crit = 11.62, haste = 5.2,
               exp = 6.4, mp5 = 0.1, rdps = 0.31 },
    svm    = { agi = 1, str = 0.38, int = 0.69, ap = 0.48, rap = 0.14, arp = 0.15, hit = 23.2, crit = 15.82, haste = 8.3, exp = 18.4,
               mp5 = 0.22, wdps = 2.28, rdps = 0.06 },
    -- Mage (no preset: the sim's casters averaged – Balance, Elemental, Shadow – with the spec's school)
    arc    = { int = 0.23, spi = 0.02, sp = 1, arcane = 1, hit = 11.8, crit = 10.8, haste = 7.1, mp5 = 0.04 },
    fire   = { int = 0.23, spi = 0.02, sp = 1, fire = 1, hit = 11.8, crit = 10.8, haste = 7.1, mp5 = 0.04 },
    frost  = { int = 0.23, spi = 0.02, sp = 1, frost = 1, hit = 11.8, crit = 10.8, haste = 7.1, mp5 = 0.04 },
    -- Paladin (WoWSims: Unsealed Wrath for Retribution; the others own)
    -- (Holy: the sim's priest healers averaged, spirit low – paladins regenerate little from it)
    hpal   = { heal = 1, crit = 4.97, haste = 2.9, int = 0.3, spi = 0.05, mp5 = 0.4 },
    ppal   = { sta = 1, def = 1.4, dodge = 11, parry = 10, block = 7, blockvalue = 0.3, armor = 0.06, sp = 0.5, holy = 0.5, int = 0.3,
               mp5 = 1.5, agi = 0.5, str = 0.2, spellhit = 6, hit = 4 },
    ret    = { str = 2.4, agi = 1.91, int = 1.48, sp = 1.95, holy = 1.59, spen = 0.66, ap = 1, hit = 77.6, crit = 38.36, haste = 35.3,
               arp = 0.23, exp = 54.5, mp5 = 0.01, wdps = 14.14 },
    shock  = { sp = 1, holy = 1, spellcrit = 12, spellhit = 10, int = 0.3, mp5 = 1.5, heal = 0.3, sta = 0.2 },
    -- Priest (WoWSims: Disc Raid Healing, Holy Raid Healing, Shadow)
    disc   = { heal = 1, crit = 6.72, haste = 1, int = 0.2, spi = 0.1, mp5 = 0.19 },
    hpri   = { heal = 1, crit = 3.22, haste = 4.8, int = 0.3, spi = 0.25, mp5 = 0.6 },
    spri   = { int = 0.26, sp = 1, shadow = 1, spen = 2.49, hit = 12, crit = 13.86, haste = -0.9, mp5 = 0.01 },
    -- Rogue (WoWSims: Assassination, Combat Sinister, Subtlety)
    assa   = { sta = 0.01, agi = 2.06, str = 1.1, ap = 1, crit = 28.28, haste = 19.3, hit = 28, exp = 27.7, arp = 0.4, spen = 0.65, wdps = 8.44 },
    comb   = { sta = 0.01, agi = 1.96, str = 1.1, ap = 1, crit = 23.8, haste = 17.2, hit = 24.2, exp = 25.5, arp = 0.41, spen = 0.19, wdps = 10.57 },
    sub    = { sta = 0.01, agi = 1.93, str = 1.1, ap = 1, crit = 22.82, haste = 14.3, hit = 21.2, exp = 24.2, arp = 0.33, spen = 0.16, wdps = 10.47 },
    -- Shaman (WoWSims: Default, Pre-BiS; restoration own)
    ele    = { int = 0.19, spi = 0.02, sp = 1, fire = 0.31, nature = 0.69, spen = 1.81, hit = 11.8, crit = 8.54, haste = 12.3, mp5 = 0.04 },
    enh    = { str = 2.2, agi = 1.54, int = 2.21, spi = 0.28, ap = 1, hit = 77, crit = 40.74, haste = 25.2, exp = 50.2, arp = 0.39,
               sp = 1.38, fire = 0.69, nature = 0.69, spen = 3.09, wdps = 14.44 },
    rsha   = { heal = 1, crit = 4.97, haste = 2.9, int = 0.3, spi = 0.1, mp5 = 0.4 }, -- the sim's priest healers averaged
    -- Warlock (no preset: the sim's Shadow priest, the closest shadow caster; Destruction also fire)
    affl   = { int = 0.26, sp = 1, shadow = 1, spen = 2.49, hit = 12, crit = 10.8, haste = 7.1, mp5 = 0.01 },
    demo   = { int = 0.26, sp = 1, shadow = 1, spen = 1.5, hit = 12, crit = 10.8, haste = 7.1, mp5 = 0.01 },
    destro = { int = 0.26, sp = 1, shadow = 1, fire = 0.5, spen = 1.5, hit = 12, crit = 12, haste = 7.1, mp5 = 0.01 },
    -- Warrior (WoWSims: Pre-BiS Arms, Pre-BiS Fury, Pre-BiS Balanced)
    arms   = { str = 2.2, agi = 1.76, ap = 1, arp = 0.46, hit = 50.3, haste = 12.9, crit = 32.48, exp = 15.7, wdps = 16.71 },
    fury   = { str = 2.2, agi = 1.7, ap = 1, arp = 0.39, hit = 16.9, haste = 17.6, crit = 31.64, exp = 23.5, wdps = 12.59 },
    pwar   = { sta = 1.15, str = 0.62, agi = 0.56, ap = 0.27, hit = 0.4, crit = 6.16, haste = 2.7, exp = 21.6, arp = 0.11, def = 0.32,
               blockvalue = 0.74, dodge = 1.08, parry = 1.65, armor = 0.07, wdps = 1.39 },
}

---------------------------------------------------------------------------
-- The weights in use: the player's own per spec, else the defaults
---------------------------------------------------------------------------
-- The guild's weights: only the loot council (officers and council members)
-- changes them, everyone gets and sees them (like the BiS lists). Per spec:
-- { o = { stat = value } (the changes against the defaults), t = time, by = who }
local function guild()
    local g = ns.Database.Guild()
    g.bisWeights = type(g.bisWeights) == "table" and g.bisWeights or {}
    return g.bisWeights
end
W.Guild = guild
function W.MayEdit() return ns.Bis and ns.Bis.MayImport() or false end
function W.Get(spec)
    local e = guild()[spec]
    local base = W.DEFAULT[spec] or {}
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    for k, v in pairs(e and e.o or {}) do out[k] = v ~= 0 and v or nil end
    return out
end
function W.IsChanged(spec) local e = guild()[spec]; return e ~= nil and next(e.o or {}) ~= nil end
-- who changed a spec's weights last and when (nil: never)
function W.ChangedBy(spec) local e = guild()[spec]; if e and e.by then return e.by, e.t end end

local function send(list)
    if IsInGuild() and ns.Comm then ns.Comm.Send("LBW", { w = list }, "GUILD", { priority = "normal" }) end
end
local function put(spec, o)
    if not W.MayEdit() then return false end
    if next(o) == nil and not guild()[spec] then return true end
    local e = { o = o, t = ns.Now(), by = ns.Names.Me() }
    guild()[spec] = e
    ns.Fire("LG_BIS_WEIGHTS", spec)
    send({ [spec] = e })
    return true
end
function W.Set(spec, stat, value)
    value = tonumber(value) or 0
    local e = guild()[spec]
    local o = {}
    for k, v in pairs(e and e.o or {}) do o[k] = v end
    local base = (W.DEFAULT[spec] or {})[stat] or 0
    if math.abs(value - base) < 1e-9 then o[stat] = nil else o[stat] = value end
    return put(spec, o)
end
function W.Reset(spec) return put(spec, {}) end

-- the newest change: the guild's weights we have (asked for at login)
local function newest()
    local t = 0
    for _, e in pairs(guild()) do if type(e) == "table" then t = math.max(t, tonumber(e.t) or 0) end end
    return t
end
local function clean(e)
    if type(e) ~= "table" or type(e.o) ~= "table" or type(e.by) ~= "string" then return nil end
    local o = {}
    for k, v in pairs(e.o) do if W.LABEL[k] and tonumber(v) then o[k] = tonumber(v) end end
    return { o = o, t = tonumber(e.t) or 0, by = e.by:sub(1, 60) }
end
local function fromCouncil(who)
    return ns.Guild.IsOfficer(who) or (ns.Council and ns.Council.IsCouncilMember(who)) or false
end
if ns.Comm then
    ns.Comm.Register("LBW", function(data, sender, channel)
        if channel ~= "GUILD" or type(data.w) ~= "table" then return end
        -- only the council sends them (nobody can pass changes off as theirs)
        if not fromCouncil(sender) then return end
        ns.Comm.Answered("lbw")
        local any = false
        for spec, raw in pairs(data.w) do
            local e = type(spec) == "string" and W.DEFAULT[spec] and clean(raw)
            if e then
                local cur = guild()[spec]
                if not cur or (cur.t or 0) < e.t then guild()[spec] = e; any = true end
            end
        end
        if any then ns.Fire("LG_BIS_WEIGHTS") end
    end)
    -- at login (Bis:OnLogin): a council member with newer weights sends them (once for the guild)
    ns.Comm.Register("LBV", function(data, sender, channel)
        if channel ~= "GUILD" or ns.Names.Same(sender, ns.Names.Me()) then return end
        local t = tonumber(data.t) or 0
        if newest() <= t or not W.MayEdit() then return end
        ns.Comm.ReplyOnce("lbw", 2, 9, function()
            local list = {}
            for spec, e in pairs(guild()) do if type(e) == "table" and (e.t or 0) > t then list[spec] = e end end
            if next(list) then send(list) end
        end)
    end)
end
function W.AskGuild()
    if IsInGuild() and ns.Comm then ns.Comm.Send("LBV", { t = newest() }, "GUILD", { priority = "bulk" }) end
end

-- as text: "fury:str=1,agi=0.7,…" (one spec per line) – to share in chat or a note
function W.Export(spec)
    local w, parts = W.Get(spec), {}
    for _, s in ipairs(W.STATS) do
        local v = w[s[1]]
        if v and v ~= 0 then parts[#parts + 1] = s[1] .. "=" .. (("%.2f"):format(v):gsub("%.?0+$", "")) end
    end
    return spec .. ":" .. table.concat(parts, ",")
end
-- reads one or more export lines; returns the specs it set
function W.Import(text)
    local done = {}
    if not W.MayEdit() then return done end
    for line in tostring(text or ""):gmatch("[^\r\n]+") do
        local spec, rest = line:match("^%s*([%w]+)%s*:%s*(.-)%s*$")
        if spec and (W.DEFAULT[spec] or (ns.Bis and ns.Bis.SpecInfo(spec))) then
            local vals = {}
            for k, v in rest:gmatch("([%a]+)%s*=%s*([%-%d%.]+)") do
                if W.LABEL[k] then vals[k] = tonumber(v) end
            end
            if next(vals) then
                local o = {}
                for _, s in ipairs(W.STATS) do
                    local k = s[1]
                    local v = vals[k] or 0
                    local base = (W.DEFAULT[spec] or {})[k] or 0
                    if math.abs(v - base) > 1e-9 then o[k] = v end
                end
                put(spec, o)
                done[#done + 1] = spec
            end
        end
    end
    return done
end

---------------------------------------------------------------------------
-- An item's stats
---------------------------------------------------------------------------
local API = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi", ITEM_MOD_ATTACK_POWER_SHORT = "ap",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap", ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feralap",
    ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
    RESISTANCE0_NAME = "armor", ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "def",
    ITEM_MOD_BLOCK_VALUE_SHORT = "blockvalue", ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "wdps",
    ITEM_MOD_SPELL_POWER_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal", ITEM_MOD_SPELL_PENETRATION_SHORT = "spen",
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "arp",
    ITEM_MOD_HIT_RATING_SHORT = "hit", ITEM_MOD_CRIT_RATING_SHORT = "crit", ITEM_MOD_HASTE_RATING_SHORT = "haste",
    ITEM_MOD_EXPERTISE_RATING_SHORT = "exp", ITEM_MOD_DODGE_RATING_SHORT = "dodge", ITEM_MOD_PARRY_RATING_SHORT = "parry",
    ITEM_MOD_BLOCK_RATING_SHORT = "block",
}
-- ratings (API and "rating" tooltip lines) per 1 % (WoWSims Forever's rates)
local RATE = { ITEM_MOD_HIT_RATING_SHORT = 10, ITEM_MOD_CRIT_RATING_SHORT = 14, ITEM_MOD_HASTE_RATING_SHORT = 10,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 10, ITEM_MOD_DODGE_RATING_SHORT = 12, ITEM_MOD_PARRY_RATING_SHORT = 15,
    ITEM_MOD_BLOCK_RATING_SHORT = 5 }
local RATING_LINES = {
    { "Improves hit rating by (%d+)", "hit", 10 }, { "Increases your hit rating by (%d+)", "hit", 10 },
    { "Improves critical strike rating by (%d+)", "crit", 14 }, { "Increases your critical strike rating by (%d+)", "crit", 14 },
    { "Improves haste rating by (%d+)", "haste", 10 }, { "Increases your haste rating by (%d+)", "haste", 10 },
    { "Increases your expertise rating by (%d+)", "exp", 10 }, { "Increases expertise rating by (%d+)", "exp", 10 },
    { "Increases your dodge rating by (%d+)", "dodge", 12 }, { "Increases your parry rating by (%d+)", "parry", 15 },
    { "Increases your shield block rating by (%d+)", "block", 5 }, { "Increases defense rating by (%d+)", "def", 1 },
    { "Increases your armor penetration rating by (%d+)", "arp", 1 }, { "Your attacks ignore (%d+) of your opponent's armor", "arp", 1 },
    { "Decreases the magical resistances of your spell targets by (%d+)", "spen", 1 }, { "Increases spell penetration by (%d+)", "spen", 1 },
    { "Increases your expertise by (%d+)", "exp", 1 },
}
-- tooltip lines (enUS); each: pattern, stat(s)
local LINES = {
    { "^%+(%d+) Strength$", "str" }, { "^%+(%d+) Agility$", "agi" }, { "^%+(%d+) Stamina$", "sta" },
    { "^%+(%d+) Intellect$", "int" }, { "^%+(%d+) Spirit$", "spi" },
    { "^(%d+) Armor$", "armor" }, { "^(%d+) Block$", "blockvalue" },
    { "%(([%d%.]+) damage per second%)", "wdps" },
    { "Increases healing done by up to (%d+) and damage done by up to (%d+)", "heal", "sp" },
    { "Increases damage and healing done by magical spells and effects by up to (%d+)", "sp", "heal" },
    { "Increases healing done by spells and effects by up to (%d+)", "heal" },
    { "Increases damage done by Arcane spells and effects by up to (%d+)", "arcane" },
    { "Increases damage done by Fire spells and effects by up to (%d+)", "fire" },
    { "Increases damage done by Frost spells and effects by up to (%d+)", "frost" },
    { "Increases damage done by Holy spells and effects by up to (%d+)", "holy" },
    { "Increases damage done by Nature spells and effects by up to (%d+)", "nature" },
    { "Increases damage done by Shadow spells and effects by up to (%d+)", "shadow" },
    { "Improves your chance to hit with spells by (%d+)%%", "spellhit" },
    { "Improves your chance to get a critical strike with spells by (%d+)%%", "spellcrit" },
    { "Improves your chance to hit by (%d+)%%", "hit" },
    { "Improves your chance to get a critical strike by (%d+)%%", "crit" },
    { "Restores (%d+) mana per 5 sec", "mp5" },
    { "%+(%d+) ranged Attack Power", "rap" },
    { "%+(%d+) Attack Power in Cat, Bear", "feralap" },
    { "%+(%d+) Attack Power", "ap" },
    { "Increased Defense %+(%d+)", "def" },
    { "Increases your chance to dodge an attack by (%d+)%%", "dodge" },
    { "Increases your chance to parry an attack by (%d+)%%", "parry" },
    { "Increases your chance to block attacks with a shield by (%d+)%%", "block" },
    { "Increases the block value of your shield by (%d+)", "blockvalue" },
    { "Increases your attack and casting speed by (%d+)%%", "haste" },
    { "Increased %a+ %+(%d+)", "wskill" },
}

local function idOf(item)
    if type(item) == "number" then return item end
    return tonumber(tostring(item or ""):match("item:(%d+)") or item)
end
W.cache = {}
-- { stat = value } of an item; nil while the game does not know the item yet
local MERGE = { spellhit = "hit", spellcrit = "crit" }
function W.ItemStats(item)
    local id = idOf(item)
    if not id then return nil end
    local link = type(item) == "string" and item:match("item:[%-%d:]+") or ("item:" .. id)
    local hit = W.cache[link]
    if hit then return hit end
    if GetItemInfo and not GetItemInfo(id) then return nil end
    local out = {}
    local ok, api = pcall(GetItemStats or (C_Item and C_Item.GetItemStats) or function() end, link)
    if ok and type(api) == "table" then
        for k, v in pairs(api) do
            local key = API[k]
            if key and type(v) == "number" then out[key] = v / (RATE[k] or 1) end
        end
    end
    -- the tooltip: the equip lines (and the base stats when the game gave none)
    local fromTip = {}
    for _, line in ipairs(ns.Items.TipLines and ns.Items.TipLines(link) or {}) do
        local text = line:gsub("^Equip: ", ""):gsub("%.$", "")
        for _, p in ipairs(LINES) do
            local a, b = text:match(p[1])
            if a then
                fromTip[p[2]] = (fromTip[p[2]] or 0) + tonumber(a)
                if p[3] then fromTip[p[3]] = (fromTip[p[3]] or 0) + tonumber(b or a) end
                break
            end
        end
        for _, p in ipairs(RATING_LINES) do
            local a = text:match(p[1])
            if a then fromTip[p[2]] = (fromTip[p[2]] or 0) + tonumber(a) / p[3]; break end
        end
    end
    for k, v in pairs(fromTip) do
        if out[k] == nil or v > out[k] then out[k] = v end
    end
    -- a ranged weapon's DPS counts as ranged weapon DPS
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local loc = instant and select(4, ns.Call(instant, id))
    if out.wdps and (loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" or loc == "INVTYPE_THROWN") then
        out.rdps, out.wdps = out.wdps, nil
    end
    -- on Forever hit and crit are one stat each, for spells and weapons alike
    for from, to in pairs(MERGE) do
        if out[from] then out[to] = math.max(out[to] or 0, out[from]); out[from] = nil end
    end
    W.cache[link] = out
    return out
end

-- an item's worth for a spec (nil while unknown)
-- the weight of a stat: hit and crit take the spell weights when a spec
-- (a caster) only has those
function W.WeightOf(w, k)
    if k == "hit" then return w.hit or w.spellhit or 0 end
    if k == "crit" then return w.crit or w.spellcrit or 0 end
    return w[k] or 0
end
function W.Score(item, spec, weights)
    local st = W.ItemStats(item)
    if not st then return nil end
    local w = weights or W.Get(spec)
    local sum = 0
    for k, v in pairs(st) do sum = sum + v * W.WeightOf(w, k) end
    return sum
end
-- a whole set: { [invSlot] = item } -> total score, summed stats
function W.SetScore(items, spec)
    local w = W.Get(spec)
    local total, stats = 0, {}
    for _, item in pairs(items or {}) do
        local st = item and W.ItemStats(item)
        for k, v in pairs(st or {}) do
            stats[k] = (stats[k] or 0) + v
            total = total + v * W.WeightOf(w, k)
        end
    end
    return total, stats
end
-- the stats that matter for a spec, best first (for the gear score card)
function W.TopStats(spec, n)
    local w, list = W.Get(spec), {}
    for _, s in ipairs(W.STATS) do
        if not MERGE[s[1]] and W.WeightOf(w, s[1]) > 0 then list[#list + 1] = s[1] end
    end
    table.sort(list, function(a, b)
        local wa = W.WeightOf(w, a) * (W.PERCENT[a] and 1 or 10)
        local wb = W.WeightOf(w, b) * (W.PERCENT[b] and 1 or 10)
        if wa ~= wb then return wa > wb end
        return a < b
    end)
    while n and #list > n do table.remove(list) end
    return list
end
function W.FormatStat(k, v)
    if not v then return "0" end
    if W.PERCENT[k] then return ("%.1f%%"):format(v) end
    if v ~= math.floor(v) then return ("%.1f"):format(v) end
    return tostring(v)
end

-- items the game loads later: drop the cache entry so the next read is complete
ns.On("GET_ITEM_INFO_RECEIVED", function(_, id)
    if not id then return end
    W.cache["item:" .. id] = nil
end)
ns.On("LG_PROFILE", function() W.cache = {} end)
