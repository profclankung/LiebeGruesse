-- Raid analysis: the pulls (stored per guild), what each raider sent, the score
-- and the weak points. Only officers and the raid lead keep anything.
local _, ns = ...
local A = {}
ns.Analysis = A
local L, Names, Theme = ns.L, ns.Names, ns.Theme
local RA = ns.RaidAnalysis

local SAME_PULL = 30        -- records of one pull start within this many seconds
local NIGHT_SHIFT = 6 * 3600   -- a raid night that runs past midnight stays one night

A.WEIGHTS = { flask = 20, food = 10, weapon = 15, pots = 15, trinkets = 15, cds = 15, death = 10, enchant = 0 }
A.PARTS = { "flask", "food", "weapon", "pots", "trinkets", "cds", "death", "enchant" }
A.POT_MIN = 45     -- a potion counts in fights of at least this many seconds

-- The scoring setup is the same for the whole guild (the same scores for every
-- officer): weighting and the potion minimum. Officers change it; it goes to
-- the guild and is taken from officers when newer.
function A.Config()
    local g = ns.Database.Guild()
    g.analysis = type(g.analysis) == "table" and g.analysis or {}
    local a = g.analysis
    a.cfg = type(a.cfg) == "table" and a.cfg or { t = 0 }
    return a.cfg
end
function A.CanEdit()
    return IsInGuild() and ns.Guild and ns.Guild.IsOfficer(Names.Me()) == true or false
end
local function clamp(v, lo, hi, def) v = tonumber(v); if not v then return def end return math.max(lo, math.min(hi, math.floor(v + 0.5))) end
-- the weighting in use (0..30 per part)
function A.Weights()
    local own = A.Config().weights
    if type(own) ~= "table" then return A.WEIGHTS end
    local out = {}
    for k, w in pairs(A.WEIGHTS) do out[k] = clamp(own[k], 0, 30, w) end
    return out
end
function A.PotMin() return clamp(A.Config().potMin, 15, 180, A.POT_MIN) end

local function configChanged()
    local c = A.Config()
    c.t, c.by = ns.Now(), Names.Me()
    A.Changed()
    ns.Debounce("analysis-cfg-push", 3, function() A.ShareConfig() end)
end
function A.SetWeight(part, value)
    if not A.CanEdit() then return end
    local c = A.Config()
    c.weights = type(c.weights) == "table" and c.weights or {}
    c.weights[part] = value
    configChanged()
end
function A.SetPotMin(v)
    if not A.CanEdit() then return end
    A.Config().potMin = v
    configChanged()
end
function A.ResetWeights()
    if not A.CanEdit() then return end
    local c = A.Config()
    c.weights, c.potMin = nil, nil
    configChanged()
end
-- only known values, clamped
function A.CleanConfig(d)
    if type(d) ~= "table" then return nil end
    local c = { t = tonumber(d.t) or 0, by = type(d.by) == "string" and d.by:sub(1, 64) or nil }
    if type(d.weights) == "table" then
        c.weights = {}
        for k, w in pairs(A.WEIGHTS) do c.weights[k] = clamp(d.weights[k], 0, 30, w) end
    end
    if d.potMin ~= nil then c.potMin = clamp(d.potMin, 15, 180, A.POT_MIN) end
    return c
end
function A.ShareConfig()
    if not (A.CanEdit() and IsInGuild()) then return false end
    local c = A.Config()
    if (c.t or 0) == 0 then return false end
    ns.Comm.Send("RAC", { cfg = c }, "GUILD", { priority = "normal" })
    return true
end
ns.Comm.Register("RAC", function(data, sender, channel)
    if channel ~= "GUILD" or not ns.Guild or ns.Guild.IsOfficer(sender) ~= true then return end
    local c = A.CleanConfig(data.cfg)
    local mine = A.Config()
    if not c or c.t <= (mine.t or 0) or c.t > ns.Now() + 120 then return end
    c.by = c.by or sender
    ns.Database.Guild().analysis.cfg = c
    A.Changed()
    if A.CanSee() then ns.Print(L.AN_CFG_GOT:format(Names.Display(sender))) end
end)
-- after login: ask the guild for a newer setup; an officer with a newer one answers
ns.Comm.Register("RACQ", function(data, sender, channel)
    if channel ~= "GUILD" or Names.Same(sender, Names.Me()) then return end
    if (A.Config().t or 0) > (tonumber(data.t) or 0) then
        ns.Debounce("analysis-cfg-answer", 2 + math.random() * 4, function() A.ShareConfig() end)
    end
end)
ns.After(20, function()
    if IsInGuild() then ns.Comm.Send("RACQ", { t = A.Config().t or 0 }, "GUILD", { priority = "bulk" }) end
end)

function A.Settings()
    local s = ns.Database.Settings()
    s.analysis = type(s.analysis) == "table" and s.analysis or {}
    local o = s.analysis
    if o.toast == nil then o.toast = true end
    if o.board == nil then o.board = true end
    if type(o.boardMin) ~= "number" then o.boardMin = 4 end
    if type(o.keep) ~= "number" then o.keep = 120 end
    if o.gear == nil then o.gear = true end
    if o.compare == nil then o.compare = true end
    return o
end
-- pulls kept (own setting)
function A.Keep() return math.max(30, math.min(300, A.Settings().keep or 120)) end
-- (the oldest go with the next pull, not while the slider moves)
function A.SetKeep(v) A.Settings().keep = v end

-- only officers of the guild and the raid lead see it (and keep the data)
function A.CanSee()
    if A.testing then return true end
    if UnitIsGroupLeader and ns.Call(UnitIsGroupLeader, "player") == true and IsInRaid() then return true end
    return IsInGuild() and ns.Guild and ns.Guild.IsOfficer(Names.Me()) == true or false
end

local function store()
    local g = ns.Database.Guild()
    g.analysis = type(g.analysis) == "table" and g.analysis or {}
    local a = g.analysis
    a.pulls = type(a.pulls) == "table" and a.pulls or {}
    return a
end
-- the test pulls live only in this session
local testPulls
function A.Pulls() return testPulls or store().pulls end

-- what the views work out from the pulls is kept until something changes
local cache = {}
local function stale() wipe(cache) end
A.Stale = stale
local function changed() stale(); ns.Debounce("analysis-redraw", 0.3, function() ns.Fire("LG_ANALYSIS") end) end
A.Changed = changed

---------------------------------------------------------------------------
-- Pulls
---------------------------------------------------------------------------
local function findPull(e, at)
    for _, p in ipairs(A.Pulls()) do
        if p.e == e and math.abs((p.at or 0) - at) <= SAME_PULL then return p end
    end
end

-- the raid instance we are in (nil outside: a world boss)
local function placeNow()
    if not ns.RaidInstance() then return nil end
    local name = ns.Call(GetInstanceInfo)
    if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then return name end
end

-- too many pulls: whole raids go, the oldest first – never a part of one (so up
-- to one raid more than the setting stays). list: oldest first
local function trim(list)
    while #list > A.Keep() do
        local key, n = A.RaidKey(list[1]), 0
        for _, p in ipairs(list) do if A.RaidKey(p) == key then n = n + 1 end end
        if #list - n < A.Keep() then return end
        for i = #list, 1, -1 do if A.RaidKey(list[i]) == key then table.remove(list, i) end end
    end
end

local function newPull(e, name, at)
    local list = A.Pulls()
    local p = { id = ("%s:%d"):format(tostring(e), at), e = e, n = name, at = at, p = {}, roster = {} }
    list[#list + 1] = p
    table.sort(list, function(a, b) return (a.at or 0) < (b.at or 0) end)
    trim(list)
    stale()
    return p
end

-- newest first
function A.Sorted()
    local out = {}
    for _, p in ipairs(A.Pulls()) do out[#out + 1] = p end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

function A.ByID(id)
    for _, p in ipairs(A.Pulls()) do if p.id == id then return p end end
end

function A.Night(p) return date("%Y-%m-%d", (p.at or 0) - NIGHT_SHIFT) end
function A.NightTitle(p) return date("%a %d %b", (p.at or 0) - NIGHT_SHIFT) end

-- which raid a boss belongs to: by its encounter id (pulls kept before the place
-- was noted, and the same raid from clients in other languages), else the place
-- noted at the pull. { first id, last id, raid }
local BOSS_RAID = {
    { 3337, 3349, "Hyjal Summit" }, { 3483, 3491, "The Barrow Deeps" }, { 1084, 1084, "Onyxia's Lair" },
    { 663, 672, "Molten Core" }, { 610, 617, "Blackwing Lair" }, { 709, 717, "Temple of Ahn'Qiraj" },
    { 718, 723, "Ruins of Ahn'Qiraj" }, { 784, 793, "Zul'Gurub" }, { 1107, 1121, "Naxxramas" },
    { 267, 276, "Blackrock Spire" }, { 3062, 3069, "Blackrock Spire" },
}
local function placeKey(p)
    for _, b in ipairs(BOSS_RAID) do
        if ns.Num(p.e) and p.e >= b[1] and p.e <= b[2] then return b[3] end
    end
    return p.z
end
function A.Place(p) return p.z or placeKey(p) or L.AN_WORLD end
-- the same raid for everybody (the loot history asks for it): evening and picture
function A.PlaceKey(p) return placeKey(p) or "?" end
function A.LootKey(p) return A.Night(p) .. "|" .. ns.UI.RaidArt(placeKey(p)).key end
-- one raid = one instance on one raid night
function A.RaidKey(p) return A.Night(p) .. "|" .. (placeKey(p) or "?"):lower() end

-- the raid picked above the views: nil = the newest one (a running raid shows by
-- itself), "all", or the key of a raid
A.raid = nil
-- every raid, the newest first: { key, title (instance), day, n (pulls), at (first), last (last pull) }
function A.Raids()
    local out, byKey = {}, {}
    for _, p in ipairs(A.Sorted()) do
        local k = A.RaidKey(p)
        local e = byKey[k]
        if not e then e = { key = k, title = A.Place(p), day = A.NightTitle(p), n = 0, at = p.at or 0, last = p.at or 0 }; byKey[k] = e; out[#out + 1] = e end
        e.n = e.n + 1
        e.at = math.min(e.at, p.at or e.at)
    end
    return out, byKey
end
-- the key of the raid shown ("all": every one), nil without pulls
function A.RaidShown()
    if A.raid == "all" then return "all" end
    local newest
    for _, p in ipairs(A.Sorted()) do
        local k = A.RaidKey(p)
        newest = newest or k
        if not A.raid or k == A.raid then return k end
    end
    A.raid = nil   -- (the picked raid is gone)
    return newest
end
-- the pulls the views show, newest first
function A.Shown()
    local list, key = A.Sorted(), A.RaidShown()
    if key == "all" then return list end
    local out = {}
    for _, p in ipairs(list) do if A.RaidKey(p) == key then out[#out + 1] = p end end
    return out
end

-- the pulls of the raid of p, oldest first, and the number of p in it
local function groups()
    local all = A.Pulls()
    local g = cache.groups
    if g and g.list == all and g.n == #all then return g.by end
    stale()
    local by = {}
    for _, q in ipairs(all) do
        local k = A.RaidKey(q)
        by[k] = by[k] or {}
        table.insert(by[k], q)
    end
    for _, t in pairs(by) do table.sort(t, function(a, b) return (a.at or 0) < (b.at or 0) end) end
    cache.groups = { list = all, n = #all, by = by }
    return by
end
function A.PullsOf(key) return groups()[key] or {} end
function A.RaidPulls(p)
    local out = {}
    for i, q in ipairs(A.PullsOf(A.RaidKey(p))) do out[i] = q end
    return out
end
function A.Number(p)
    for i, q in ipairs(A.RaidPulls(p)) do if q == p then return i end end
    return 1
end

function A.Length(p)
    if p.l then return p.l end
    local best = 0
    for _, r in pairs(p.p) do best = math.max(best, r.l or 0) end
    return best
end
function A.Killed(p)
    if p.ok ~= nil then return p.ok end
    for _, r in pairs(p.p) do if r.ok == 1 then return true end end
    return false
end

function A.Clock(sec)
    sec = math.max(0, math.floor((sec or 0) + 0.5))
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

-- the group at the end of the fight: who should have sent something
local function rosterNow()
    local out = {}
    for unit, key in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        out[key] = class or "?"
    end
    return out
end

local current
ns.On("ENCOUNTER_START", function(_, e, name)
    if not RA.Active() or ns.IsSecret(e) then return end
    current = { e = e, n = (type(name) == "string" and not ns.IsSecret(name)) and name or nil, at = ns.Now(), t0 = GetTime() }
end)
ns.On("ENCOUNTER_END", function(_, e, _, _, _, success)
    local c = current
    current = nil
    if not c or ns.IsSecret(e) or e ~= c.e or not A.CanSee() then return end
    local p = findPull(c.e, c.at) or newPull(c.e, c.n, c.at)
    p.l = math.floor(GetTime() - c.t0 + 0.5)
    if not ns.IsSecret(success) then p.ok = success == 1 end
    p.roster = rosterNow()
    p.z = p.z or placeNow()
    A.ReadMeterSoon(p, A.MeterSession())
    stale()
    -- the first boss of a new raid: the views go to it, also when an older raid was picked
    if A.raid ~= "all" and #A.RaidPulls(p) == 1 then A.raid = nil end
    changed()
    A.ToastSoon(p)
end)

---------------------------------------------------------------------------
-- The game's own damage meter: hidden in a fight, readable right after it. The
-- officer's client reads everybody of the group from it – nothing is sent for it.
-- p.m = { [raider] = { damage, healing, taken, avoidable, interrupts, dispels } }
---------------------------------------------------------------------------
A.METER = { "DamageDone", "HealingDone", "DamageTaken", "AvoidableDamageTaken", "Interrupts", "Dispels" }
local function meter(fn, ...)
    fn = C_DamageMeter and C_DamageMeter[fn]
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not ns.IsSecret(v) and type(v) == "table" then return v end
end
-- the id of the running (newest) fight
function A.MeterSession()
    local list = meter("GetAvailableCombatSessions")
    local last = list and list[#list]
    local id = type(last) == "table" and last.sessionID
    if ns.Num(id) then return id end
end
-- nil: hidden, or nothing there
function A.ReadMeter(id, roster)
    local types = Enum and Enum.DamageMeterType
    if not id or not types then return nil end
    local byGUID, out, any = {}, {}, false
    for unit, key in ns.GroupUnits() do
        local guid = ns.Call(UnitGUID, unit)
        if guid then byGUID[guid] = key end
    end
    for i, name in ipairs(A.METER) do
        local s = types[name] ~= nil and meter("GetCombatSessionFromID", id, types[name])
        local list = s and s.combatSources
        if ns.IsSecret(list) then return nil end
        for _, src in ipairs(type(list) == "table" and list or {}) do
            local guid, who, n = src.sourceGUID, src.name, src.totalAmount
            if ns.IsSecret(n) then return nil end
            local key = not ns.IsSecret(guid) and guid and byGUID[guid]
            if not key and type(who) == "string" and not ns.IsSecret(who) and who ~= "" then key = Names.Key(who) end
            if key and roster[key] and ns.Num(n) and n > 0 then
                out[key] = out[key] or { 0, 0, 0, 0, 0, 0 }
                out[key][i] = out[key][i] + math.floor(n + 0.5)
                any = true
            end
        end
    end
    return any and out or nil
end
function A.ReadMeterSoon(p, id, try)
    if not id then return end
    try = try or 1
    ns.AfterCombat("an-meter-" .. p.id, function()
        -- (the last heals still come in for a moment)
        ns.After(3, function()
            if not InCombatLockdown() then
                local m = A.ReadMeter(id, p.roster or {})
                if m then p.m = m; changed(); return end
            end
            if try < 4 then A.ReadMeterSoon(p, id, try + 1) end
        end)
    end)
end
function A.CleanMeter(m)
    if type(m) ~= "table" then return nil end
    local out, n = {}, 0
    for key, v in pairs(m) do
        if type(key) == "string" and #key <= 64 and type(v) == "table" and n < 45 then
            local e = {}
            for i = 1, #A.METER do e[i] = ns.Num(v[i]) and math.floor(math.max(0, math.min(1e9, v[i]))) or 0 end
            out[key], n = e, n + 1
        end
    end
    return n > 0 and out or nil
end
-- { rows = { { key, class, v } }, sum = { … }, max = { … }, secs, n } of these pulls
function A.Performance(pulls)
    local d = { rows = {}, sum = { 0, 0, 0, 0, 0, 0 }, max = { 0, 0, 0, 0, 0, 0 }, secs = 0, n = 0 }
    local by = {}
    for _, p in ipairs(pulls) do
        if p.m then
            d.n, d.secs = d.n + 1, d.secs + A.Length(p)
            for key, v in pairs(p.m) do
                local row = by[key]
                if not row then
                    row = { key = key, v = { 0, 0, 0, 0, 0, 0 }, secs = 0 }
                    by[key] = row
                    d.rows[#d.rows + 1] = row
                end
                local class = p.p[key] and p.p[key].c or p.roster[key]
                row.class = row.class or (class ~= "?" and class) or nil
                row.secs = row.secs + A.Length(p)
                for i = 1, #A.METER do row.v[i] = row.v[i] + (v[i] or 0) end
            end
        end
    end
    for _, row in ipairs(d.rows) do
        for i = 1, #A.METER do
            d.sum[i] = d.sum[i] + row.v[i]
            d.max[i] = math.max(d.max[i], row.v[i])
        end
    end
    return d
end
-- 1234567 -> "1.23m", 45678 -> "45.7k"
function A.Short(n)
    if n >= 1e6 then return ("%.2fm"):format(n / 1e6) elseif n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
    return tostring(math.floor(n + 0.5))
end
-- damage and healing per second of a raider in a raid, over the pulls there are numbers for
function A.PerSecond(raidKey, raider)
    for _, row in ipairs(A.Performance(A.PullsOf(raidKey)).rows) do
        if row.key == raider then return A.Short(row.v[1] / math.max(1, row.secs)), A.Short(row.v[2] / math.max(1, row.secs)) end
    end
end

---------------------------------------------------------------------------
-- Records of the raiders
---------------------------------------------------------------------------
local function num(v, lo, hi)
    if not ns.Num(v) then return nil end
    return math.floor(math.max(lo, math.min(hi, v)))
end
local function idOrName(v)
    if ns.Num(v) then return num(v, 1, 9999999) end
    if type(v) == "string" and v ~= "" then return v:sub(1, 60) end
end
local function triples(list, n)
    local out = {}
    for _, t in ipairs(type(list) == "table" and list or {}) do
        if type(t) == "table" and ns.Num(t[1]) then
            local e = { num(t[1], 1, 9999999), num(t[2], 0, 99) or 0 }
            if n == 3 then e[3] = num(t[3], 0, 99) or 0 end
            out[#out + 1] = e
        end
        if #out >= 12 then break end
    end
    return out
end

-- only known fields, numbers clamped
function A.Clean(data)
    local d = ns.Clean(data, 3)
    if type(d) ~= "table" or not ns.Num(d.e) or not ns.Num(d.at) then return nil end
    local r = { e = d.e, n = type(d.n) == "string" and d.n:sub(1, 60) or nil, at = num(d.at, 0, 4e9), l = num(d.l, 0, 36000) or 0,
        ok = d.ok == 1 and 1 or 0, c = type(d.c) == "string" and d.c:upper():sub(1, 12) or nil,
        r = (d.r == "t" or d.r == "h") and d.r or "d", fx = {}, fd = idOrName(d.fd),
        b = type(d.b) == "string" and d.b:gsub("[^a-z]", ""):sub(1, 16) or nil, w = num(d.w, -1, 9999999), wo = num(d.wo, -1, 9999999), p = {}, d = num(d.d, 0, 36000),
        t = triples(d.t, 3), cd = triples(d.cd, 3), ci = triples(d.ci, 2), x = d.x == 1 and 1 or nil,
        g = type(d.g) == "string" and #d.g <= 500 and d.g:match("^[%d:,]+$") or nil }
    if type(d.ex) == "table" then
        r.ex = {}
        for _, v in ipairs(d.ex) do
            if ns.Num(v) and RA.EXTRA[v] and #r.ex < 8 then r.ex[#r.ex + 1] = v end
        end
    end
    for _, v in ipairs(type(d.fx) == "table" and d.fx or {}) do
        local x = idOrName(v)
        if x then r.fx[#r.fx + 1] = x end
        if #r.fx >= 6 then break end
    end
    for id, n in pairs(type(d.p) == "table" and d.p or {}) do
        id, n = num(id, 1, 9999999), num(n, 0, 99)
        if id and n and n > 0 then r.p[id] = n end
    end
    return r
end

local GROUP = { RAID = true, PARTY = true, INSTANCE_CHAT = true, LOCAL = true }
function A.Add(sender, d)
    local p = findPull(d.e, d.at)
    if not p then
        p = newPull(d.e, d.n, d.at)
        -- (our own client missed the end of the fight, e.g. a /reload in it: the
        -- group now tells who is missing)
        if IsInRaid() and not A.testing then p.roster, p.z = rosterNow(), placeNow() end
    end
    p.n = p.n or d.n
    local key = Names.Key(sender)
    -- the gear is kept once per raid, again only when it changed
    if d.g then
        if not A.Settings().gear then d.g = nil
        else
            local before = A.GearText(p, key)
            if before == d.g then d.g = nil end
        end
    end
    p.p[key] = d
    if not p.roster[key] then p.roster[key] = d.c or "?" end
    changed()
    A.ToastSoon(p)
    return p
end

---------------------------------------------------------------------------
-- Sharing between officers: for whoever missed the raid. Only officers send
-- and take it, by whisper; pulls of the last two weeks, merged by pull id.
---------------------------------------------------------------------------
local SHARE_DAYS, SHARE_MAX = 14, 40
local function pack(p) return { id = p.id, e = p.e, n = p.n, at = p.at, z = p.z, p = p.p, m = p.m, roster = p.roster } end
local function count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
local function officersOnline()
    local names = {}
    for key, g in pairs(ns.Guild and ns.Guild.members or {}) do
        if g.online and not Names.Same(key, Names.Me()) and ns.Guild.IsOfficer(key) then names[#names + 1] = g.name or Names.Display(key) end
    end
    return names
end
A.OfficersOnline = officersOnline

-- pulls of others into the own store (never into the test pulls)
function A.Merge(list)
    local own = store().pulls
    local byId = {}
    for _, p in ipairs(own) do byId[p.id] = p end
    local added = 0
    for _, x in ipairs(type(list) == "table" and list or {}) do
        local e = type(x) == "table" and type(x.e) == "number" and x.e or nil
        local at = e and type(x.at) == "number" and math.floor(x.at) or nil
        if e and at and type(x.p) == "table" then
            local id = ("%s:%d"):format(tostring(e), at)
            local p = byId[id]
            local fresh = not p
            if fresh then
                p = { id = id, e = e, n = type(x.n) == "string" and x.n:sub(1, 60) or nil, at = at, p = {}, roster = {} }
            end
            p.z = p.z or (type(x.z) == "string" and x.z ~= "" and ns.Clean(x.z:sub(1, 60)) or nil)
            local got = 0
            for key, r in pairs(x.p) do
                if type(key) == "string" and #key <= 64 and not p.p[key] then
                    local d = A.Clean(r)
                    if d then p.p[key] = d; got = got + 1 end
                end
            end
            if not p.m then
                p.m = A.CleanMeter(x.m)
                if p.m then got = got + 1 end
            end
            for key, c in pairs(type(x.roster) == "table" and x.roster or {}) do
                if type(key) == "string" and #key <= 64 and type(c) == "string" and not p.roster[key] then p.roster[key] = c:sub(1, 12) end
            end
            if fresh and got > 0 then own[#own + 1] = p; byId[id] = p end
            if got > 0 then added = added + 1 end
        end
    end
    if added > 0 then
        table.sort(own, function(a, b) return (a.at or 0) < (b.at or 0) end)
        trim(own)
        changed()
    end
    return added
end

local function send(kind, data, names)
    for _, name in ipairs(names) do ns.Comm.Send(kind, data, "WHISPER", { target = name, priority = "bulk" }) end
end
-- the raid night of a pull to every officer online
function A.ShareNight(p)
    if A.testing or not p then return 0 end
    local names = officersOnline()
    if #names == 0 then ns.Print(L.AN_SHARE_NONE); return 0 end
    local out = {}
    for _, q in ipairs(A.RaidPulls(p)) do out[#out + 1] = pack(q) end
    send("RAS", { pulls = out }, names)
    ns.Print(L.AN_SHARE_SENT:format(#out, #names))
    return #out
end
-- asks the officers online for what we do not have
function A.Fetch()
    local names = officersOnline()
    if #names == 0 then ns.Print(L.AN_SHARE_NONE); return 0 end
    local have = {}
    for _, p in ipairs(store().pulls) do have[p.id] = count(p.p) end
    send("RAQ", { have = have }, names)
    ns.Print(L.AN_FETCH_SENT:format(#names))
    return #names
end
local function fromOfficer(sender, channel)
    return channel == "WHISPER" and ns.Guild and ns.Guild.IsOfficer(sender) == true and A.CanSee()
end
ns.Comm.Register("RAS", function(data, sender, channel)
    if not fromOfficer(sender, channel) then return end
    local n = A.Merge(data.pulls)
    if n > 0 then ns.Print(L.AN_SHARE_GOT:format(n, Names.Display(sender))) end
end)
ns.Comm.Register("RAQ", function(data, sender, channel)
    if not fromOfficer(sender, channel) then return end
    local have = type(data.have) == "table" and data.have or {}
    local since, out = ns.Now() - SHARE_DAYS * 86400, {}
    local own = store().pulls
    for i = #own, 1, -1 do
        local p = own[i]
        if (p.at or 0) >= since and count(p.p) > (tonumber(have[p.id]) or 0) then out[#out + 1] = pack(p) end
        if #out >= SHARE_MAX then break end
    end
    if #out > 0 then send("RAS", { pulls = out }, { Names.Display(sender) }) end
end)

ns.Comm.Register("RAP", function(data, sender, channel)
    if not GROUP[channel] or not A.CanSee() then return end
    -- (older versions send in dungeons too)
    if channel ~= "LOCAL" and IsInRaid() and not RA.Active() then return end
    -- only from the own group (and oneself)
    if channel ~= "LOCAL" and not ns.UnitForKey(sender) then return end
    local d = A.Clean(data)
    if d then A.Add(sender, d) end
end)

---------------------------------------------------------------------------
-- Score: each part 0..1 (nil: does not count for this player), weighted
---------------------------------------------------------------------------
-- a flask or two elixirs are the full value; a low-level elixir counts half of one
function A.FlaskValue(r)
    local elixirs = 0
    for _, v in ipairs(r.fx or {}) do
        local kind = RA.KindOf(v)
        if kind == "flask" then return 1 end
        if not RA.NOT_ELIXIR[v] and not RA.EXTRA[v] then elixirs = elixirs + (RA.WEAK_ELIXIR[v] and 0.5 or 1) end
    end
    return math.min(1, elixirs / 2)
end

-- Long cooldowns (Recklessness: 30 min) are saved for the right pull: never
-- scored – the table shows them in colour when they were ready and not used
A.LONG_CD = 600
function A.CdLength(id)
    local Spells = ns.CooldownSpells
    if not Spells then return 0 end
    for _, spell in ipairs(Spells.list) do
        if spell.id == id then return Spells.Cooldown(spell) or spell.cd or 0 end
    end
    return 0
end
function A.CdWeight(id)
    if A.CdLength(id) < A.LONG_CD then return 1 end
    return 0
end
-- the on-use trinkets of a record: { { item, used, possible, note } }. note: why it is
-- not scored – "situational" (kept for the right moment) or "long" (10 min or more).
-- Records of older versions could take the short lock two trinkets share for the
-- cooldown: with the cooldown from the game data the possible uses come out right.
function A.Trinkets(r)
    local out = {}
    for _, t in ipairs(r.t or {}) do
        local cd, used, possible = RA.TRINKET_CD[t[1]], t[2] or 0, t[3] or 0
        if cd then possible = math.min(possible, math.max(used, RA.Possible(r.l or 0, cd, 0))) end
        out[#out + 1] = { t[1], used, possible,
            RA.SITUATIONAL_TRINKET[t[1]] and "situational" or (cd or 0) >= A.LONG_CD and "long" or nil }
    end
    return out
end
-- used and possible uses of the scored ones
function A.TrinketUses(r)
    local used, possible = 0, 0
    for _, t in ipairs(A.Trinkets(r)) do
        if not t[4] and t[3] > 0 then used, possible = used + math.min(t[2], t[3]), possible + t[3] end
    end
    return used, possible
end
local function ratio(list, kill)
    local used, possible = 0, 0
    for _, t in ipairs(list or {}) do
        local w = A.CdWeight(t[1], kill)
        if (t[3] or 0) > 0 and w > 0 then used, possible = used + w * math.min(t[2] or 0, t[3]), possible + w * t[3] end
    end
    if possible == 0 then return nil end
    return used / possible
end

-- scrolls, alcohol and camp buffs of a record (older versions counted alcohol as an
-- elixir); nil: unknown
function A.Extras(r)
    local out = {}
    for _, id in ipairs(r.ex or {}) do out[#out + 1] = id end
    for _, id in ipairs(r.fx or {}) do if RA.EXTRA[id] then out[#out + 1] = id end end
    if #out == 0 and not r.ex then return nil end
    table.sort(out, function(a, b)
        local x, y = RA.EXTRA_ORDER[RA.EXTRA[a]], RA.EXTRA_ORDER[RA.EXTRA[b]]
        if x ~= y then return x < y end
        return a < b
    end)
    return out
end

---------------------------------------------------------------------------
-- Gear: what a raider wore in a raid (sent with the record after a pull)
---------------------------------------------------------------------------
-- the newest one up to pull p (nil: of the whole raid list)
function A.GearText(p, key, list)
    local found
    for _, q in ipairs(list or A.PullsOf(A.RaidKey(p))) do
        if p and (q.at or 0) > (p.at or 0) then break end
        local r = q.p[key]
        if r and r.g then found = r.g end
    end
    return found
end
-- text -> { [slot] = "item:id:enchant" }, like the gear of the roster
local parsed = setmetatable({}, { __mode = "v" })
function A.ParseGear(text)
    if not text then return nil end
    local g = parsed[text]
    if g then return g end
    g = {}
    for slot, id, enchant in text:gmatch("(%d+):(%d+):(%d+)") do
        g[tonumber(slot)] = ("item:%s:%s"):format(id, enchant ~= "0" and enchant or "")
    end
    parsed[text] = g
    return g
end
-- the gear of a raider in the raid of p, and where it is from: "raid", or "guild"
-- (pulls of older versions: what the guild list knows now)
function A.Gear(p, key)
    local g = A.ParseGear(A.GearText(nil, key, A.PullsOf(A.RaidKey(p))))
    if g then return g, "raid" end
    local m = not A.testing and ns.Database.Member(key)
    g = m and ns.Inspect and ns.Inspect.Gear(m)
    if g and next(g) then return g, "guild" end
end
-- "miss" | "weak" | "ok" | nil (this slot carries no enchant)
function A.EnchantState(slot, item, class)
    if not ns.Items.ShouldEnchant(slot, item, class) then return nil end
    local id = ns.Items.Enchant(item)
    if not id then return "miss" end
    return RA.WEAK_ENCHANT[id] and "weak" or "ok"
end
-- what the enchant of an item is called ("Greater Stats"), and its whole name and effect
function A.EnchantName(item, slotKey)
    local id = ns.Items.Enchant(item)
    if not id then return nil end
    local any, fits
    if slotKey == "mainhand" then slotKey = "weapon" end
    for _, e in ipairs(ns.EnchantData and ns.EnchantData.list or {}) do
        if e.id == id and not fits then
            any = any or e
            for _, s in ipairs(e.slots or {}) do if s:gsub("%s", "") == slotKey then fits = e end end
        end
    end
    any = fits or any
    if any then return (any.name:gsub("^Enchant [^%-]- %- ", "")), any.name, any.info end
    local text = ns.Items.EnchantShort(item) or L.AN_G_ENCH_ID:format(id)
    return text, text
end
-- slot ids without and with a weak enchant, slots that take one
function A.EnchantGaps(gear, class)
    local miss, weak, n = {}, {}, 0
    for _, slot in ipairs(ns.Items.SLOTS) do
        local st = gear and gear[slot.id] and A.EnchantState(slot.id, gear[slot.id], class)
        if st then n = n + 1 end
        if st == "miss" then miss[#miss + 1] = slot elseif st == "weak" then weak[#weak + 1] = slot end
    end
    return miss, weak, n
end

-- p, key: the pull and the raider (only the enchants need them)
function A.Parts(r, p, key)
    local v = {}
    if p and key and A.Weights().enchant > 0 then
        local miss, weak, n = A.EnchantGaps(A.ParseGear(A.GearText(p, key)), r.c)
        if n > 0 then v.enchant = (n - #miss - #weak * 0.5) / n end
    end
    -- (x: the raider's addon read nothing before the pull – unknown, not missing)
    if not r.x then
        v.flask = A.FlaskValue(r)
        v.food = r.fd and 1 or 0
        if r.w and r.w >= 0 then v.weapon = r.w > 0 and 1 or 0 end
    end
    if (r.l or 0) >= A.PotMin() then
        local n = 0
        for _, c in pairs(r.p or {}) do n = n + c end
        v.pots = n > 0 and 1 or 0
    end
    local tu, tp = A.TrinketUses(r)
    v.trinkets = tp > 0 and tu / tp or nil
    -- cooldowns count for damage dealers; tanks' and healers' are situational
    if r.r == "d" then v.cds = ratio(r.cd, r.ok == 1) end
    -- a death counts in a kill, and in a wipe when it came 15 s before the end or earlier
    v.death = (r.d and (r.ok == 1 or r.d < (r.l or 0) - 15)) and 0 or 1
    return v
end

function A.Score(r, p, key)
    local v = A.Parts(r, p, key)
    local sum, w = 0, 0
    for k, weight in pairs(A.Weights()) do
        if v[k] ~= nil and weight > 0 then sum, w = sum + v[k] * weight, w + weight end
    end
    if w == 0 then return 100, v end
    return math.floor(sum / w * 100 + 0.5), v
end

-- colour role of a value 0..1 / a score 0..100
function A.Role(v)
    if v == nil then return "muted" end
    if v >= 1 then return "good" elseif v > 0 then return "warn" end
    return "bad"
end
function A.ScoreRole(s)
    if not s then return "muted" end
    return s >= 85 and "good" or s >= 60 and "warn" or "bad"
end

-- Raid buffs missing at the pull (shown, never scored: the raider cannot cast them).
-- Fortitude, Mark and Intellect are expected when their class is there, a talent
-- (Divine Spirit) when somebody has it, blessings as many as there are paladins –
-- but never more than anybody in the raid got.
local MANA = { MAGE = true, WARLOCK = true, PRIEST = true, HUNTER = true, SHAMAN = true, PALADIN = true }
local SPIRIT = { MAGE = true, PRIEST = true }
local function blessings(b)
    local n = 0
    for _, e in ipairs(RA.RAID_BUFFS) do if e.bless and b:find(e.key, 1, true) then n = n + 1 end end
    return n
end
local function buffsOf(p)
    local c = { class = {}, any = {}, bless = 0 }
    for _, class in pairs(p.roster or {}) do c.class[class] = (c.class[class] or 0) + 1 end
    for _, r in pairs(p.p) do
        if r.b then
            for k in r.b:gmatch(".") do c.any[k] = true end
            c.bless = math.max(c.bless, blessings(r.b))
        end
    end
    c.bless = math.min(c.bless, c.class.PALADIN or 0)
    return c
end
local function wants(key, r, player)
    if key ~= "i" and key ~= "s" then return true end
    if r.c == "DRUID" then   -- balance and restoration, not feral
        if r.r == "h" then return true elseif r.r == "t" then return false end
        return ns.SpecTree(ns.SpecPoints(ns.Database.Member and ns.Database.Member(player))) == 1
    end
    return (key == "i" and MANA or SPIRIT)[r.c or ""] == true
end
-- list of buff keys ("b": blessings), blessings had, blessings expected; nil: unknown (old version)
function A.MissingBuffs(c, r, player)
    if not r.b then return nil end
    local out = {}
    for _, e in ipairs(RA.RAID_BUFFS) do
        if not e.bless and not r.b:find(e.key, 1, true) and wants(e.key, r, player)
            and (c.any[e.key] or (not e.talent and c.class[e.class])) then out[#out + 1] = e.key end
    end
    local had = blessings(r.b)
    if had < c.bless then out[#out + 1] = "b" end
    return out, had, c.bless
end

-- the rows of a pull: players with data worst first, then the ones without
function A.Rows(p)
    local rows, missing = {}, {}
    local buffs = buffsOf(p)
    for key, r in pairs(p.p) do
        local score, parts = A.Score(r, p, key)
        local noBuff, bless, blessOf = A.MissingBuffs(buffs, r, key)
        rows[#rows + 1] = { key = key, r = r, score = score, parts = parts, class = r.c,
            noBuff = noBuff, bless = bless, blessOf = blessOf }
    end
    for key, class in pairs(p.roster or {}) do
        if not p.p[key] then missing[#missing + 1] = { key = key, class = class, none = true } end
    end
    table.sort(rows, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        return a.key < b.key
    end)
    table.sort(missing, function(a, b) return a.key < b.key end)
    for _, m in ipairs(missing) do rows[#rows + 1] = m end
    return rows
end

-- who was there without a record in this pull: "lost" sent one in another pull of
-- the raid (it did not arrive this time), "none" never did (no addon, old version)
function A.Missing(p, pulls)
    local lost, none = {}, {}
    local sent = {}
    for _, q in ipairs(pulls or A.RaidPulls(p)) do for key in pairs(q.p) do sent[key] = true end end
    for key in pairs(p.roster or {}) do
        if not p.p[key] then local t = sent[key] and lost or none; t[#t + 1] = key end
    end
    table.sort(lost); table.sort(none)
    return lost, none
end

-- the numbers of the tiles
function A.Summary(p)
    local s = { n = 0, flask = 0, weapon = 0, weaponN = 0, pots = 0, potUsers = 0, deaths = 0, early = 0 }
    local tu, tp, cu, cp = 0, 0, 0, 0
    for _, r in pairs(p.p) do
        s.n = s.n + 1
        if r.x or A.FlaskValue(r) >= 1 then s.flask = s.flask + 1 end
        if r.w and r.w >= 0 and not r.x then
            s.weaponN = s.weaponN + 1
            if r.w > 0 then s.weapon = s.weapon + 1 end
        end
        local n = 0
        for _, c in pairs(r.p or {}) do n = n + c end
        s.pots = s.pots + n
        if n > 0 then s.potUsers = s.potUsers + 1 end
        if r.d then
            s.deaths = s.deaths + 1
            if r.d < 60 then s.early = s.early + 1 end
        end
        local u, possible = A.TrinketUses(r)
        tu, tp = tu + u, tp + possible
        if r.r == "d" then
            for _, t in ipairs(r.cd or {}) do
                local w = A.CdWeight(t[1], r.ok == 1)
                if (t[3] or 0) > 0 and w > 0 then cu, cp = cu + w * math.min(t[2], t[3]), cp + w * t[3] end
            end
        end
    end
    s.trinkets = tp > 0 and math.floor(tu / tp * 100 + 0.5) or nil
    s.cds = cp > 0 and math.floor(cu / cp * 100 + 0.5) or nil
    return s
end

---------------------------------------------------------------------------
-- A whole raid: the numbers of its card, its views and the raider card
---------------------------------------------------------------------------
-- sums over records; add(sum, r, p, key)
local PCT = { { "flask", "AN_COL_FLASK" }, { "food", "AN_COL_FOOD" }, { "weapon", "AN_T_WEAPON" }, { "pots", "AN_POTIONS" },
    { "trinkets", "AN_COL_TRINKETS" }, { "cds", "AN_COL_CDS" } }
A.SUM_PARTS = PCT
function A.NewSum()
    local s = { n = 0, deaths = 0, early = 0 }
    for _, e in ipairs(PCT) do s[e[1]] = { 0, 0 } end
    return s
end
function A.AddSum(s, r)
    s.n = s.n + 1
    local v = A.Parts(r)
    local function add(k, had, of) s[k][1], s[k][2] = s[k][1] + had, s[k][2] + of end
    for _, k in ipairs({ "flask", "food", "weapon", "pots" }) do if v[k] ~= nil then add(k, v[k] >= 1 and 1 or 0, 1) end end
    local tu, tp = A.TrinketUses(r)
    add("trinkets", tu, tp)
    if r.r == "d" then
        for _, t in ipairs(r.cd or {}) do
            if (t[3] or 0) > 0 and A.CdWeight(t[1]) > 0 then add("cds", math.min(t[2] or 0, t[3]), t[3]) end
        end
    end
    if r.d then
        s.deaths = s.deaths + 1
        if r.d < 60 then s.early = s.early + 1 end
    end
end
function A.Percent(e) return e[2] > 0 and math.floor(e[1] / e[2] * 100 + 0.5) or nil end

-- average score of a raider in a raid (nil: nothing sent)
function A.RaiderScore(key, raider)
    local sum, n = 0, 0
    for _, p in ipairs(A.PullsOf(key)) do
        local r = p.p[raider]
        if r then sum, n = sum + (A.Score(r, p, raider)), n + 1 end
    end
    return n > 0 and math.floor(sum / n + 0.5) or nil
end

-- { key, place, title, day, at, stop, n, kills, secs, sent, total, score, weak, weakPct }
function A.RaidInfo(key)
    groups()   -- (drops what is out of date)
    cache.info = cache.info or {}
    if cache.info[key] then return cache.info[key] end
    local pulls = A.PullsOf(key)
    local first, last = pulls[1], pulls[#pulls]
    if not first then return nil end
    local e = { key = key, place = A.PlaceKey(first), title = A.Place(last), day = A.NightTitle(first), at = first.at or 0,
        stop = (last.at or 0) + A.Length(last), n = #pulls, kills = 0, secs = 0, sent = 0, total = 0 }
    if ns.UI.RaidArt(e.place).pic then e.title = e.place end
    local sum, there, avg = A.NewSum(), {}, {}
    for _, p in ipairs(pulls) do
        if A.Killed(p) then e.kills = e.kills + 1 end
        e.secs = e.secs + A.Length(p)
        for k in pairs(p.roster or {}) do there[k] = there[k] or false end
        for k, r in pairs(p.p) do
            there[k] = true
            A.AddSum(sum, r)
            local a = avg[k] or { 0, 0 }
            avg[k] = a
            a[1], a[2] = a[1] + (A.Score(r, p, k)), a[2] + 1
        end
    end
    for _, sent in pairs(there) do
        e.total = e.total + 1
        if sent then e.sent = e.sent + 1 end
    end
    local total, n = 0, 0
    for _, a in pairs(avg) do total, n = total + a[1] / a[2], n + 1 end
    e.score = n > 0 and math.floor(total / n + 0.5) or nil
    for _, part in ipairs(PCT) do
        local pct = A.Percent(sum[part[1]])
        if pct and pct < 100 and (not e.weakPct or pct < e.weakPct) then e.weak, e.weakPct = L[part[2]], pct end
    end
    e.sum = sum
    cache.info[key] = e
    return e
end
-- the raid of the same instance before this one
function A.RaidBefore(key)
    local me = A.RaidInfo(key)
    if not me then return nil end
    local best
    for k in pairs(groups()) do
        local e = k ~= key and A.RaidInfo(k)
        if e and e.place == me.place and e.at < me.at and (not best or e.at > best.at) then best = e end
    end
    return best
end
-- the views go to this raid (the newest one stays "the newest": the next raid shows by itself)
function A.PickRaid(key, pullID)
    local raids = A.Raids()
    A.raid = not (raids[1] and raids[1].key == key) and key or nil
    A.selected = pullID
end

-- what went wrong in a pull, the worst first: { { role, text, who } }
function A.WeakPoints(p)
    local miss = { weapon = {}, flask = {}, food = {}, death = {}, cds = {} }
    for key, r in pairs(p.p) do
        local v = A.Parts(r)
        local name = Names.Display(key)
        if v.weapon == 0 then miss.weapon[#miss.weapon + 1] = name end
        if v.flask == 0 then miss.flask[#miss.flask + 1] = name end
        if v.food == 0 then miss.food[#miss.food + 1] = name end
        if v.death == 0 then miss.death[#miss.death + 1] = name end
        if v.cds and v.cds < 1 then miss.cds[#miss.cds + 1] = name end
    end
    local function who(list)
        table.sort(list)
        if #list <= 2 then return table.concat(list, ", ") end
        return ("%s, %s +%d"):format(list[1], list[2], #list - 2)
    end
    local out = {}
    local function add(list, role, fmt)
        if #list > 0 then out[#out + 1] = { role = role, text = fmt:format(#list), who = who(list), n = #list } end
    end
    add(miss.death, "bad", L.AN_WEAK_DEATHS)
    add(miss.weapon, "bad", L.AN_WEAK_WEAPON)
    add(miss.flask, "bad", L.AN_WEAK_FLASK)
    add(miss.cds, "warn", L.AN_WEAK_CDS)
    add(miss.food, "warn", L.AN_WEAK_FOOD)
    return out
end

---------------------------------------------------------------------------
-- The message after a pull: once the records came in
---------------------------------------------------------------------------
local toastFor = {}
function A.ShowToast(p)
        if not A.CanSee() then return end
        local n, total = 0, 0
        for _ in pairs(p.p) do n = n + 1 end
        for _ in pairs(p.roster or {}) do total = total + 1 end
        if n == 0 then return end
        local weak = A.WeakPoints(p)
        local lines = {}
        for _, w in ipairs(weak) do
            if #lines >= 2 then break end
            if w.text ~= L.AN_WEAK_DEATHS:format(w.n) then
                lines[#lines + 1] = Theme.HexColor(w.role, "● ") .. w.text .. Theme.HexColor("muted", "  " .. w.who)
            end
        end
        -- nothing to fix (deaths alone: every wipe has them): no message, it is in the window
        if #lines == 0 and not A.testing then return end
        if #lines == 0 then lines[1] = Theme.HexColor("good", L.AN_TOAST_CLEAN) end
        if not A.testing and A.lastToast and GetTime() - A.lastToast < 300 then return end
        A.lastToast = GetTime()
        local title = L.AN_TOAST_TITLE:format(A.Number(p), p.n or "?")
        local sub = L.AN_TOAST_SUB:format(A.Killed(p) and L.AN_KILL or L.AN_WIPE, A.Clock(A.Length(p)), n, math.max(n, total))
        ns.UI.Toast(L.AN_TOAST_KICKER, title, nil, { kicker = L.AN_TOAST_KICKER, style = "card", duration = 10,
            lines = { Theme.HexColor("muted", sub), unpack(lines) },
            action = function() A.Open(p.id) end, actionText = L.AN_TOAST_OPEN })
end

function A.ToastSoon(p)
    if not A.Settings().toast or A.testing then return end
    if toastFor[p.id] then return end
    toastFor[p.id] = true
    ns.After(8, function() A.ShowToast(p) end)
end

---------------------------------------------------------------------------
-- Test: a raid night of sample pulls (only this session, nothing sent)
---------------------------------------------------------------------------
-- { name, class, role, flask/elixirs, weapon (main, off), potions & items, trinket, scored cds, other cds }
local SAMPLE = {
    { "Borin", "WARRIOR", "d", { 17626, 17538, 11405, 16323 }, { 12404, 12404 }, { [13442] = 2, [13446] = 1, [10646] = 2 }, 21180, { 12328, 1719 } },
    { "Thalia", "MAGE", "d", { 17628, 17539, 26276 }, { 20749 }, { [13444] = 2, [12662] = 1 }, 18820, { 12042, 12043 } },
    { "Grimbar", "ROGUE", "d", { 17538, 11405, 16323 }, { 12404, 0 }, { [13446] = 1, [18641] = 3, [9030] = 1 }, 21180, { 13750, 13877 } },   -- combat: no Cold Blood
    { "Vex", "ROGUE", "d", { 17538, 11334 }, { 12404, 0 }, { [13446] = 1, [10646] = 1 }, 21180, { 14177 } },   -- assassination: Cold Blood only
    { "Selva", "HUNTER", "d", { 17626, 17538 }, { 12404 }, { [13444] = 1, [13446] = 1 }, 21180, { 3045, 19574 } },
    { "Kael", "WARLOCK", "d", { 17628, 11474, 17539 }, { 20749 }, { [13444] = 1, [20520] = 1, [13459] = 1 }, 18820, {} },
    { "Runa", "SHAMAN", "d", { 17538, 1245249 }, { 12404, 12404 }, { [13442] = 0, [13446] = 1, [5634] = 1 }, 21180, { 425336 } },
    { "Elin", "PRIEST", "d", { 17628, 11474 }, { 20749 }, { [13444] = 2 }, 18820, { 401977 }, { 14751 } },
    { "Hallgrim", "DRUID", "h", { 17627, 24363 }, { 20748 }, { [13444] = 1, [12662] = 1 }, 19950, {}, { 29166, 17116 } },
    { "Mira", "PRIEST", "h", { 17627, 24363 }, { 20748 }, { [13444] = 2, [20520] = 1 }, 19950, {}, { 14751, 10060 } },
    { "Brunhild", "PALADIN", "h", { 17627 }, { 20748 }, { [13444] = 1 }, 19950, {}, { 20216 } },
    { "Lyra", "SHAMAN", "h", { 17627, 24363 }, { 20748 }, { [13444] = 1, [9421] = 1 }, 19950, {}, { 16190, 16188 } },
    { "Thorgar", "WARRIOR", "t", { 17626, 11348, 3593 }, { 12643 }, { [13442] = 1, [13457] = 1, [9421] = 1, [13455] = 1 }, 20130, {}, { 871, 12975 } },
    { "Odo", "MAGE", "d" },   -- no addon: no data
}
-- the raids of the test: { days ago, instance, { encounter, boss, length, kill, minutes after the first pull } }
local HYJAL = { "Bandalar, Summit Guardian", "Old Gloomlurker", "Gharalis the Abyssal", "Kathris the Haunted", "Ancient of Decay" }
local RAIDS = {
    { 0, "Hyjal Summit", { { 3337, HYJAL[1], 118, 1, 0 }, { 3338, HYJAL[2], 47, 0, 10 }, { 3338, HYJAL[2], 91, 0, 15 }, { 3338, HYJAL[2], 168, 1, 21 },
        { 3339, HYJAL[3], 100, 1, 32 }, { 3340, HYJAL[4], 125, 0, 47 }, { 3340, HYJAL[4], 192, 1, 53 } } },
    { 2, "Onyxia's Lair", { { 1084, "Onyxia", 212, 0, 0 }, { 1084, "Onyxia", 431, 1, 9 } } },
    { 4, "Hyjal Summit", { { 3337, HYJAL[1], 131, 1, 0 }, { 3338, HYJAL[2], 74, 0, 12 }, { 3338, HYJAL[2], 180, 1, 19 }, { 3339, HYJAL[3], 95, 1, 35 },
        { 3340, HYJAL[4], 88, 0, 44 }, { 3340, HYJAL[4], 140, 0, 51 }, { 3340, HYJAL[4], 204, 1, 58 } } },
    { 5, "The Barrow Deeps", { { 3483, "Chillhowl", 98, 1, 0 }, { 3484, "Amethrax", 140, 1, 9 }, { 3485, "Khalith the Dreadspinner", 136, 1, 16 },
        { 3486, "Torment of the Sayaad", 228, 0, 30 }, { 3486, "Torment of the Sayaad", 144, 1, 41 } } },
    { 7, "Upper Blackrock Spire", { { 3062, "Pyroguard Emberseer", 64, 1, 0 }, { 3065, "The Beast", 71, 1, 14 } } },
    { 9, "Onyxia's Lair", { { 1084, "Onyxia", 388, 0, 0 } } },
}
-- the gear of the test: { slot, item, fitting enchant, weak one }
local WORN = { { 1, 12640, 1508 }, { 2, 18404, 904 }, { 3, 12927, 2488 }, { 15, 13340, 7667, 247 }, { 5, 11726, 1891, 847 }, { 9, 12936, 7656, 247 },
    { 10, 15063, 8206, 930 }, { 6, 13142 }, { 7, 15062, 1508 }, { 8, 14616, 1887, 247 }, { 11, 17713 }, { 12, 18500 }, { 13, 13965 }, { 14, 11815 },
    { 16, 17068, 2646, 241 } }
local function sampleGear(j)
    local out = {}
    for k, e in ipairs(WORN) do
        local ench, roll = e[3] or 0, (j * 7 + k * 5) % 13
        if ench > 0 and roll < (j % 4) then ench = 0 elseif e[4] and roll == 5 then ench = e[4] end
        out[#out + 1] = ("%d:%d:%d"):format(e[1], e[2], ench)
    end
    return table.concat(out, ",")
end
local SCROLLS, CAMP = { 12179, 12174, 12178, 12176 }, { 1230164, 1230653, 1229513 }
local TRINKET_CD = { [21180] = 120, [18820] = 90, [19950] = 120, [20130] = 120 }

-- (a second click ends it; the message after a pull shows as well – the board
-- has its own test and comes with the ready check test)
function A.Test(quiet)
    if A.testing and not quiet then A.EndTest(); return end
    A.testing = true
    testPulls = {}
    A.raid, A.selected = nil, nil
    for n, raid in ipairs(RAIDS) do
    -- (the raid of tonight, the others at the same time of day)
    local start = ns.Now() - 3 * 3600 - raid[1] * 86400
    local BOSSES = raid[3]
    local readyAt = {}   -- [name .. id] = time a long cooldown is back (Recklessness)
    for i, b in ipairs(BOSSES) do
        local at = start + b[5] * 60
        local p = newPull(b[1], b[2], at)
        p.l, p.ok, p.z = b[3], b[4] == 1, raid[2]
        for j, s in ipairs(SAMPLE) do
            local key = Names.Key(s[1])
            p.roster[key] = s[2]
            if s[4] and i > 1 then   -- (the first pull has none: like one of an older version)
                local dmg = ((s[3] == "d") and 520 or s[3] == "t" and 190 or 60) + (j * 37 + i * 53) % 190
                local heal = s[3] == "h" and 380 + (j * 29 + i * 41) % 160 or (j * 7) % 25
                p.m = p.m or {}
                p.m[key] = { dmg * b[3], heal * b[3], ((s[3] == "t") and 420 or 45 + (j * 13 + i * 17) % 60) * b[3],
                    (j + i) % 4 == 0 and 900 + j * 310 or 0, (j + i) % 3 == 0 and s[3] == "d" and 1 + j % 3 or 0, s[3] == "h" and (j + i) % 5 or 0 }
            end
            if s[4] then
                -- some players slack on some pulls: deterministic, so the night tells a story
                local slack = (j + i + (n - 1) * 2) % 5 == 0
                local r = { e = b[1], n = b[2], at = at, l = b[3], ok = b[4], c = s[2], r = s[3], fx = {}, p = {}, t = {}, cd = {}, ci = {} }
                for k, id in ipairs(s[4]) do
                    -- Borin forgets everything early, Selva drops an elixir later in the night
                    if not ((j == 1 and i <= 2) or (j == 4 and i >= 5 and k == 2) or (slack and k == 1 and s[3] == "d")) then
                        r.fx[#r.fx + 1] = id
                    end
                end
                -- the newest pull: Borin with a flask and eight elixirs (the cell shows "+n")
                if j == 1 and i == #BOSSES then r.fx = { 17626, 17538, 11405, 16323, 11334, 3593, 24382, 16329, 17038 } end
                r.fd = not (slack and j % 2 == 0) and ({ 18192, 19710, 24799, 25661 })[(j % 4) + 1] or nil
                -- raid buffs: Grimbar came late (no Mark), Kael got no blessing, Selva no Intellect
                r.ex = {}
                if (j + i) % 3 ~= 0 then r.ex[1] = SCROLLS[j % 4 + 1] end
                if j % 4 == 1 then r.ex[#r.ex + 1] = 20875 end
                if j % 3 ~= 1 then r.ex[#r.ex + 1] = CAMP[j % 3 + 1] end
                if i == 1 then r.g = sampleGear(j) end
                r.b = j == 3 and "fk" or j == 6 and "fmi" or j == 5 and "fmk" or "fmik"
                r.w = s[5][1]
                if (j == 1 and i <= 3) or (j == 5 and i == 6) then r.w = 0 end
                if s[5][2] then r.wo = s[5][2] end
                if b[3] >= 45 then
                    for id, n in pairs(s[6]) do
                        local m = slack and 0 or n + ((i + j) % 3 == 0 and 1 or 0)
                        if m > 0 then r.p[id] = m end
                    end
                end
                local tcd = TRINKET_CD[s[7]] or 120
                local tp = RA.Possible(b[3], tcd, 0)
                r.t = { { s[7], slack and 0 or math.max(0, tp - ((j + i) % 3 == 0 and 1 or 0)), tp } }
                for _, id in ipairs(s[8] or {}) do
                    local cd = A.CdLength(id)
                    if cd <= 0 then cd = id == 1719 and 1800 or 180 end
                    local rk = s[1] .. id
                    local readyIn = math.max(0, (readyAt[rk] or 0) - at)
                    local possible = RA.Possible(b[3], cd, readyIn)
                    local used = possible
                    if slack or (j == 3 and i >= 4 and id == 13877) then used = math.max(0, possible - 1) end
                    r.cd[#r.cd + 1] = { id, used, possible }
                    if used > 0 then readyAt[rk] = at + cd end
                end
                for k, id in ipairs(s[9] or {}) do
                    if (i + k) % 2 == 1 or s[3] ~= "d" then r.ci[#r.ci + 1] = { id, ((i + j + k) % 2) + 1 } end
                end
                if (j == 1 and i == 2) or (j == 2 and i == 3) or (j == 5 and i == 6) or (j == 13 and i == 3) then r.d = math.floor(b[3] * 0.4) end
                p.p[key] = r
            end
        end
    end
    end
    table.sort(testPulls, function(a, b) return a.at < b.at end)
    changed()
    if quiet then return end
    local list = testPulls
    A.Open()
    ns.Print(L.TEST_TAG .. " " .. L.AN_TEST_NOTE)
    local newest = list[#list]
    if newest then A.ShowToast(newest) end
end

function A.EndTest()
    if not A.testing then return end
    A.testing, testPulls = nil, nil
    changed()
    if A.EndTestBoard then A.EndTestBoard() end
end
