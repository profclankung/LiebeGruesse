-- Raid analysis: the pulls (stored per guild), what each raider sent, the score
-- and the weak points. Only officers and the raid lead keep anything.
local _, ns = ...
local A = {}
ns.Analysis = A
local L, Names, Theme = ns.L, ns.Names, ns.Theme
local RA = ns.RaidAnalysis

local SAME_PULL = 30        -- records of one pull start within this many seconds
local NIGHT_SHIFT = 6 * 3600   -- a raid night that runs past midnight stays one night

A.WEIGHTS = { flask = 20, food = 10, weapon = 15, pots = 15, trinkets = 15, cds = 15, death = 10 }
A.PARTS = { "flask", "food", "weapon", "pots", "trinkets", "cds", "death" }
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

local function changed() ns.Debounce("analysis-redraw", 0.3, function() ns.Fire("LG_ANALYSIS") end) end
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
function A.RaidPulls(p)
    local key, out = A.RaidKey(p), {}
    for _, q in ipairs(A.Pulls()) do if A.RaidKey(q) == key then out[#out + 1] = q end end
    table.sort(out, function(a, b) return (a.at or 0) < (b.at or 0) end)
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
    -- the first boss of a new raid: the views go to it, also when an older raid was picked
    if A.raid ~= "all" and #A.RaidPulls(p) == 1 then A.raid = nil end
    changed()
    A.ToastSoon(p)
end)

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
        w = num(d.w, -1, 9999999), wo = num(d.wo, -1, 9999999), p = {}, d = num(d.d, 0, 36000),
        t = triples(d.t, 3), cd = triples(d.cd, 3), ci = triples(d.ci, 2), x = d.x == 1 and 1 or nil }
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
local function pack(p) return { id = p.id, e = p.e, n = p.n, at = p.at, z = p.z, p = p.p, roster = p.roster } end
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
function A.FlaskValue(r)
    local elixirs = 0
    for _, v in ipairs(r.fx or {}) do
        local kind = RA.KindOf(v)
        if kind == "flask" then return 1 end
        elixirs = elixirs + 1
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
local function ratio(list, kill, weighted)
    local used, possible = 0, 0
    for _, t in ipairs(list or {}) do
        local w = weighted and A.CdWeight(t[1], kill) or 1
        if (t[3] or 0) > 0 and w > 0 then used, possible = used + w * math.min(t[2] or 0, t[3]), possible + w * t[3] end
    end
    if possible == 0 then return nil end
    return used / possible
end

function A.Parts(r)
    local v = {}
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
    v.trinkets = ratio(r.t)
    -- cooldowns count for damage dealers; tanks' and healers' are situational
    if r.r == "d" then v.cds = ratio(r.cd, r.ok == 1, true) end
    -- a death counts in a kill, and in a wipe when it came 15 s before the end or earlier
    v.death = (r.d and (r.ok == 1 or r.d < (r.l or 0) - 15)) and 0 or 1
    return v
end

function A.Score(r)
    local v = A.Parts(r)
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

-- the rows of a pull: players with data worst first, then the ones without
function A.Rows(p)
    local rows, missing = {}, {}
    for key, r in pairs(p.p) do
        local score, parts = A.Score(r)
        rows[#rows + 1] = { key = key, r = r, score = score, parts = parts, class = r.c }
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
        for _, t in ipairs(r.t or {}) do if (t[3] or 0) > 0 then tu, tp = tu + math.min(t[2], t[3]), tp + t[3] end end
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
    { "Runa", "SHAMAN", "d", { 17538, 11405 }, { 12404, 12404 }, { [13442] = 0, [13446] = 1, [5634] = 1 }, 21180, { 425336 } },
    { "Elin", "PRIEST", "d", { 17628, 11474 }, { 20749 }, { [13444] = 2 }, 18820, { 401977 }, { 14751 } },
    { "Hallgrim", "DRUID", "h", { 17627, 24363 }, { 20748 }, { [13444] = 1, [12662] = 1 }, 19950, {}, { 29166, 17116 } },
    { "Mira", "PRIEST", "h", { 17627, 24363 }, { 20748 }, { [13444] = 2, [20520] = 1 }, 19950, {}, { 14751, 10060 } },
    { "Brunhild", "PALADIN", "h", { 17627 }, { 20748 }, { [13444] = 1 }, 19950, {}, { 20216 } },
    { "Lyra", "SHAMAN", "h", { 17627, 24363 }, { 20748 }, { [13444] = 1, [9421] = 1 }, 19950, {}, { 16190, 16188 } },
    { "Thorgar", "WARRIOR", "t", { 17626, 11348, 3593 }, { 12643 }, { [13442] = 1, [13457] = 1, [9421] = 1, [13455] = 1 }, 20130, {}, { 871, 12975 } },
    { "Odo", "MAGE", "d" },   -- no addon: no data
}
local BOSSES = { { 663, "Lucifron", 118, 1 }, { 664, "Magmadar", 47, 0 }, { 664, "Magmadar", 91, 0 }, { 664, "Magmadar", 168, 1 },
    { 665, "Gehennas", 100, 1 }, { 666, "Garr", 125, 0 }, { 666, "Garr", 192, 1 } }
local TRINKET_CD = { [21180] = 120, [18820] = 90, [19950] = 120, [20130] = 120 }

-- (a second click ends it; the message after a pull shows as well – the board
-- has its own test and comes with the ready check test)
function A.Test(quiet)
    if A.testing and not quiet then A.EndTest(); return end
    A.testing = true
    testPulls = {}
    local start = ns.Now() - 3 * 3600
    local readyAt = {}   -- [name .. id] = time a long cooldown is back (Recklessness)
    for i, b in ipairs(BOSSES) do
        local at = start + i * 600
        local p = newPull(b[1], b[2], at)
        p.l, p.ok = b[3], b[4] == 1
        for j, s in ipairs(SAMPLE) do
            local key = Names.Key(s[1])
            p.roster[key] = s[2]
            if s[4] then
                -- some players slack on some pulls: deterministic, so the night tells a story
                local slack = (j + i) % 5 == 0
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
