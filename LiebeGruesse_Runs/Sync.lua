-- Speedruns: guild records, plausibility checks and sync.
--   SR   a new record (top 10 of its wing), GUILD, right at the kill: the elected
--        sender at once, the rest of the group a few seconds later only when
--        nobody sent it (a sender with an old version or sharing off lost it before)
--   SRM  DPS/HPS of a shared record (damage meter, read after combat), GUILD
--   SRQ  login: newest record and records per wing, GUILD
--   SRA  "I answer X" with my newest record and counts (the others stay quiet), GUILD
--   SRB  records the other side misses, WHISPER: answer to SRQ, and the asker
--        sends back what the answering player misses
--   SRX  a run that does not count (left early, bosses missing), GUILD, bulk:
--        shown under Leaderboard › Show invalid, never ranked
-- Every record is checked before it is stored: known instance and wing, every
-- required boss killed (full clear without rares), realistic time, valid group,
-- splits in order, fresh (live).
local _, ns = ...
local Sync = {}
ns.RunsSync = Sync
local Comm, Names, L, Data = ns.Comm, ns.Names, ns.L, ns.RunsData

local MAX_RECORDS, PER_WING = 400, 15
local LIVE = 1800          -- live records are at most 30 min old
local FUTURE = 120

local function store()
    local g = ns.Database.Guild()
    g.runs = g.runs or {}
    g.runs.list = g.runs.list or {}
    g.runs.invalid = g.runs.invalid or {}
    return g.runs
end
function Sync.List() return store().list end
function Sync.InvalidList() return store().invalid end
local MAX_INVALID, INVALID_PER_WING = 80, 6

---------------------------------------------------------------------------
-- Plausibility: returns true or false, reason
---------------------------------------------------------------------------
local ROLES = { T = true, H = true, D = true }
-- loose: an invalid run (bosses missing, short) – everything else is checked the same
function Sync.Valid(r, sender, live, loose)
    if type(r) ~= "table" then return false, "no record" end
    if type(r.id) ~= "string" or #r.id > 80 then return false, "id" end
    -- voided during the run (someone joined, left the instance alive, reset);
    -- loose: the list of invalid runs takes them
    if r.x ~= nil and not loose then return false, tostring(r.x) end
    local wing = Data.BY_KEY[r.w]
    if not wing then return false, "unknown wing" end
    if r.i ~= wing.inst or r.k ~= wing.kind then return false, "instance" end
    if not ns.Num(r.raw) or r.raw < (loose and 30 or Data.MinTime(r.w)) or r.raw > 6 * 3600 then return false, "time" end
    if not ns.Num(r.d) or r.d < 0 or r.d > 500 or r.d % 1 ~= 0 then return false, "deaths" end
    if not ns.Num(r.t) or r.t > ns.Now() + FUTURE then return false, "date" end
    if live and r.t < ns.Now() - LIVE then return false, "too old" end
    -- splits: in order, inside the run, the last one is the end of the run
    if type(r.s) ~= "table" or #r.s < 1 or #r.s > 40 then return false, "splits" end
    local prev = 0
    for _, sp in ipairs(r.s) do
        if type(sp) ~= "table" or not ns.Num(sp.s) or type(sp.b) ~= "string" or #sp.b > 60 then return false, "split" end
        -- every boss belongs to the wing (names from the shared data, the same on every client)
        if not Data.InWing(r.w, sp) then return false, "boss not in this instance" end
        if sp.s < prev or sp.s > r.raw + 5 then return false, "split order" end
        prev = sp.s
    end
    local last = r.s[#r.s]
    if math.abs(last.s - r.raw) > 10 then return false, "end" end
    -- full clear: the end boss and every other required boss of the wing (rares not needed)
    if not loose and #Data.Missing(r.w, r.s) > 0 then return false, "not every boss killed" end
    -- the group
    if type(r.g) ~= "table" then return false, "group" end
    local n = #r.g
    if wing.kind == "party" and (n < 1 or n > 5) then return false, "group size" end
    if wing.kind == "raid" and (n < 5 or n > 40) then return false, "group size" end
    local inGroup = false
    for _, m in ipairs(r.g) do
        if type(m) ~= "table" or type(m.k) ~= "string" or #m.k > 40 or not ROLES[m.r] then return false, "member" end
        if m.c ~= nil and (type(m.c) ~= "string" or #m.c > 12) then return false, "class" end
        if sender and Names.Same(m.k, sender) then inGroup = true end
    end
    if sender and live then
        if not inGroup then return false, "sender not in group" end
        if not Names.Same(r.by, sender) then return false, "author" end
    end
    return true
end

-- a stored copy with only known fields (strings cut, no extra data)
local function clean(r)
    r = ns.Clean(r, 4)
    if type(r) ~= "table" then return nil end
    local out = { id = r.id, w = r.w, i = r.i, k = r.k, t = r.t, raw = r.raw, d = r.d, by = r.by, v = r.v, s = {}, g = {} }
    if type(r.x) == "string" and #r.x <= 12 then out.x = r.x end
    if type(r.xn) == "string" and #r.xn <= 40 then out.xn = r.xn end
    for i, sp in ipairs(type(r.s) == "table" and r.s or {}) do
        if i > 40 then break end
        if type(sp) == "table" then out.s[#out.s + 1] = { e = tonumber(sp.e) or 0, b = sp.b, s = sp.s } end
    end
    for i, m in ipairs(type(r.g) == "table" and r.g or {}) do
        if i > 40 then break end
        if type(m) == "table" then
            local dps = type(m.dps) == "number" and m.dps or nil
            out.g[#out.g + 1] = { k = m.k, c = m.c, r = m.r, dps = dps, hps = type(m.hps) == "number" and m.hps or nil }
        end
    end
    return out
end
Sync.Clean = clean

local function memberSig(r)
    local keys = {}
    for _, m in ipairs(r.g or {}) do keys[#keys + 1] = m.k end
    table.sort(keys)
    return table.concat(keys, ",")
end

-- the same run recorded by several members: same wing, same group, about the same time
local function duplicate(r)
    local sig = memberSig(r)
    for _, o in ipairs(store().list) do
        if o.id == r.id then return o end
        if o.w == r.w and math.abs((o.t or 0) - (r.t or 0)) < 900 and memberSig(o) == sig then return o end
    end
end

local function prune()
    local list = store().list
    local byWing = {}
    for _, r in ipairs(list) do byWing[r.w] = byWing[r.w] or {}; table.insert(byWing[r.w], r) end
    local keep = {}
    for _, rs in pairs(byWing) do
        table.sort(rs, function(a, b) return a.raw + a.d * 5 < b.raw + b.d * 5 end)
        for i, r in ipairs(rs) do if i <= PER_WING then keep[r] = true end end
    end
    for i = #list, 1, -1 do if not keep[list[i]] then table.remove(list, i) end end
    table.sort(list, function(a, b) return (a.t or 0) < (b.t or 0) end)
    while #list > MAX_RECORDS do table.remove(list, 1) end
end

-- rank of a record in its wing (1 = guild record), nil when not in the top 10
function Sync.Rank(r)
    for i, o in ipairs(ns.Runs.Records(r.w, "guild")) do
        if i > 10 then return nil end
        if o == r or o.id == r.id then return i end
    end
end

-- stores a record; own records (from Runs.Finish) are shared when they made the list
function Sync.AddRecord(r, own)
    r = clean(r)
    if not r or not Sync.Valid(r) then return false end
    if duplicate(r) then return false end
    local list = store().list
    list[#list + 1] = r
    prune()
    ns.Fire("LG_RUNS")
    if own and Sync.Rank(r) then Sync.Share(r) end
    return true
end

-- stores a run that does not count (newest few per wing)
function Sync.AddInvalid(r)
    r = clean(r)
    if not r or not Sync.Valid(r, nil, nil, true) then return false end
    local runs = store()
    local sig = memberSig(r)
    for _, list in ipairs({ runs.list, runs.invalid }) do
        for _, o in ipairs(list) do
            if o.id == r.id or (o.w == r.w and math.abs((o.t or 0) - (r.t or 0)) < 900 and memberSig(o) == sig) then return false end
        end
    end
    r.ok = false
    local list = runs.invalid
    list[#list + 1] = r
    table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
    local n = {}
    for i = 1, #list do
        local o = list[i]
        if o then
            n[o.w] = (n[o.w] or 0) + 1
            if n[o.w] > INVALID_PER_WING then list[i] = false end
        end
    end
    for i = #list, 1, -1 do if not list[i] then table.remove(list, i) end end
    while #list > MAX_INVALID do table.remove(list) end
    ns.Fire("LG_RUNS")
    return true
end

---------------------------------------------------------------------------
-- Sending: one sender per group (the addon user with speedruns and the lowest
-- name sends at once); everybody else waits a few seconds and sends only when
-- no SR of this run came in meanwhile
---------------------------------------------------------------------------
function Sync.IsSender(r)
    local me = Names.Me()
    local best = me
    for _, m in ipairs(r.g or {}) do
        local h = ns.Versions and ns.Versions.heard[m.k]
        if h and ns.Now() - (h.t or 0) < 4 * 3600 and ns.CompareVersions(h.v or "0", "1.0.90") >= 0 and m.k < best then best = m.k end
    end
    return best == me
end

-- the same topic on every client of the group: wing + members
local function topic(r) return "sr:" .. tostring(r.w) .. ":" .. memberSig(r) end
Sync.shared = {}      -- [record id] = true: we sent it (DPS/HPS follow from us)

local function send(r)
    local copy = clean(r)
    copy.by = Names.Me()
    Sync.shared[copy.id] = true
    Comm.Send("SR", { r = copy }, "GUILD", { priority = "alert" })
end

function Sync.Share(r)
    if not ns.Runs.Settings().share or not IsInGuild() then return false end
    if Sync.IsSender(r) then send(r); return true end
    Comm.ReplyOnce(topic(r), 4, 15, function() send(r) end)
    return true
end

-- invalid runs: same election, own topic, bulk (nobody waits for them)
local function topicX(r) return "srx:" .. tostring(r.w) .. ":" .. memberSig(r) end
function Sync.ShareInvalid(rec)
    Sync.AddInvalid(rec)
    if not ns.Runs.Settings().share or not IsInGuild() or not Sync.Valid(clean(rec), nil, nil, true) then return false end
    local function go()
        local copy = clean(rec)
        copy.by = Names.Me()
        Comm.Send("SRX", { r = copy }, "GUILD", { priority = "bulk" })
    end
    if Sync.IsSender(rec) then go() else Comm.ReplyOnce(topicX(rec), 4, 15, go) end
    return true
end
Comm.Register("SRX", function(data, sender, channel)
    if channel ~= "GUILD" then return end
    local r = clean(data.r)
    if r then Comm.Answered(topicX(r)) end
    if not r or not ns.Guild.IsMember(sender) or not ns.Runs.Settings().accept then return end
    if Sync.Valid(r, sender, true, true) then Sync.AddInvalid(r) end
end)

local function newGuildRecord(r)
    local best = ns.Runs.Best(r.w, "guild")
    if best and best.id == r.id and ns.Runs.Settings().announce then
        local kicker = L.RUN_NEW_GUILD
        ns.UI.Toast(kicker, L.RUN_TOAST_TEXT:format(Data.Name(r.w), ns.Runs.Format(ns.Runs.Final(r))), nil,
            { kicker = kicker, lines = { L.RUN_TOAST_BY:format(Names.Display(r.by or "?")) },
              action = function() ns.Window.Show("runs") end, actionText = L.RUN_TOAST_CLICK, page = "runs" })
    end
end

Sync.rejected = {}
Comm.Register("SR", function(data, sender, channel)
    if channel ~= "GUILD" then return end
    local r = clean(data.r)
    -- somebody of the group sent this run: the others stay quiet
    if r then Comm.Answered(topic(r)) end
    if not ns.Guild.IsMember(sender) or not ns.Runs.Settings().accept then return end
    local ok, why = Sync.Valid(r, sender, true)
    if not ok then
        Sync.rejected[#Sync.rejected + 1] = { by = sender, why = why, t = ns.Now() }
        while #Sync.rejected > 20 do table.remove(Sync.rejected, 1) end
        return
    end
    if Sync.AddRecord(r) then newGuildRecord(r) end
end)

---------------------------------------------------------------------------
-- Login sync: newest record plus the number of records per wing. "Newer than"
-- alone missed older records (one fresh own run and nothing else came back);
-- a wing where the other side has more records is sent completely.
---------------------------------------------------------------------------
local function newest()
    local t = 0
    for _, r in ipairs(store().list) do if (r.t or 0) > t then t = r.t end end
    return t
end
local function counts()
    local c = {}
    for _, r in ipairs(store().list) do c[r.w] = (c[r.w] or 0) + 1 end
    return c
end
Sync.Counts = counts

-- records the other side (newest n, counts c) does not have
function Sync.Missing(n, c)
    n = tonumber(n) or 0
    c = type(c) == "table" and c or {}
    local mine, out = counts(), {}
    for _, r in ipairs(store().list) do
        if (r.t or 0) > n or (mine[r.w] or 0) > (tonumber(c[r.w]) or 0) then out[#out + 1] = r end
    end
    return out
end

-- One answer gives at most MAX_SEND records, newest first, and never the same
-- record twice to one player in a session: a whole wing went out every time
-- (400 message pieces, 7 minutes in the queue – longer than the asker listens,
-- so it never got them all and asked again at its next login).
local MAX_SEND = 24
local sentTo = {}
Sync.sentTo = sentTo
function Sync.Pick(list, raw)
    local key = Names.Key(raw) or tostring(raw)
    local done = sentTo[key] or {}
    sentTo[key] = done
    local fresh = {}
    for _, r in ipairs(list) do if r.id and not done[r.id] then fresh[#fresh + 1] = r end end
    table.sort(fresh, function(a, b) return (a.t or 0) > (b.t or 0) end)
    local out = {}
    for i = 1, math.min(MAX_SEND, #fresh) do out[i] = fresh[i]; done[fresh[i].id] = true end
    return out
end
local function sendList(list, raw)
    list = Sync.Pick(list, raw)
    for i = 1, #list, 4 do
        Comm.Send("SRB", { r = { unpack(list, i, math.min(#list, i + 3)) } }, "WHISPER", { target = raw, priority = "bulk" })
    end
end

Comm.Register("SRQ", function(data, sender, channel, raw)
    if channel ~= "GUILD" or not ns.Guild.IsMember(sender) then return end
    local list = Sync.Missing(data.n, data.c)
    -- nothing to give: an answer still helps when the asker has records we miss
    local theirs, mine = 0, #store().list
    for _, n in pairs(type(data.c) == "table" and data.c or {}) do theirs = theirs + (tonumber(n) or 0) end
    if #list == 0 and theirs <= mine then return end
    Comm.ReplyOnce("runs:" .. sender, 3, 12, function()
        -- what the asker sends back to us
        Comm.Expect("runs-push:" .. sender, 180)
        Comm.Send("SRA", { to = sender, n = newest(), c = counts() }, "GUILD", { priority = "bulk" })
        sendList(Sync.Missing(data.n, data.c), raw)
    end)
end)
Comm.Register("SRA", function(data, sender, channel, raw)
    if not data.to then return end
    Comm.Answered("runs:" .. data.to)
    if not Names.Same(data.to, Names.Me()) or not Comm.Expected("runs-sync", sender) then return end
    -- give back what the answering player misses (newer runs of ours, wings with more records)
    if data.c then sendList(Sync.Missing(data.n, data.c), raw) end
end)
Comm.Register("SRB", function(data, sender, channel)
    if channel ~= "WHISPER" or type(data.r) ~= "table" or not ns.Guild.IsMember(sender) then return end
    if not Comm.Expected("runs-sync", sender) and not Comm.Expected("runs-push:" .. sender, sender) then return end
    for i, r in ipairs(data.r) do
        if i > 4 then break end
        r = clean(r)
        if r and Sync.Valid(r) then Sync.AddRecord(r) end
    end
end)

function Sync.Ask()
    if not IsInGuild() or ns.Database.Settings().modules.runs == false then return end
    Comm.Expect("runs-sync", 180)
    Comm.Send("SRQ", { n = newest(), c = counts() }, "GUILD", { priority = "bulk" })
end
ns.On("LG_READY", function() ns.After(65, Sync.Ask) end)

---------------------------------------------------------------------------
-- 1.0.92: verified = full clear (every required boss, rares not needed).
-- Older records with only the end boss leave the guild list and the own bests.
---------------------------------------------------------------------------
function Sync.Recheck()
    local runs = store()
    if runs.full == 1 then return end
    runs.full = 1
    local list = runs.list
    -- they stay visible under Show invalid
    for i = #list, 1, -1 do
        if not Sync.Valid(list[i]) then Sync.AddInvalid(table.remove(list, i)) end
    end
    for _, char in pairs(ns.db.chars or {}) do
        for _, r in ipairs(type(char.runs) == "table" and type(char.runs.history) == "table" and char.runs.history or {}) do
            if r.ok and not Sync.Valid(clean(r)) then r.ok = false end
        end
    end
    ns.Fire("LG_RUNS")
end
ns.On("LG_READY", function() ns.After(3, Sync.Recheck) end)

---------------------------------------------------------------------------
-- Damage meter: Forever blocks the combat log for addons; the client's own
-- meter (C_DamageMeter) is read instead. Totals of the overall session are
-- taken when a run is armed (out of combat) and again after the run (after
-- combat – values are secret in a fight); the difference over the run time is
-- the DPS/HPS of the run. No meter API: DPS/HPS stay empty.
---------------------------------------------------------------------------
local Meter = {}
ns.RunsMeter = Meter
function Meter.Available() return type(C_DamageMeter) == "table" and type(C_DamageMeter.GetCombatSessionFromType) == "function" end

local function meterType(kind)
    local T = Enum and Enum.DamageMeterType
    if kind == "heal" then return T and T.HealingDone or 2 end
    return T and T.DamageDone or 0
end
local function overall()
    local S = Enum and Enum.DamageMeterSessionType
    return S and S.Overall or 0
end

-- { [key] = total } of the overall session, nil while unreadable (secret, no API)
function Meter.Totals(kind)
    if not Meter.Available() then return nil end
    local session = ns.Call(C_DamageMeter.GetCombatSessionFromType, overall(), meterType(kind))
    local sources = type(session) == "table" and (session.combatSources or session.sources)
    if type(sources) ~= "table" then return nil end
    local byGuid = {}
    for unit, key in ns.GroupUnits() do
        local guid = ns.Call(UnitGUID, unit)
        if type(guid) == "string" then byGuid[guid] = key end
    end
    local out, any = {}, false
    for _, src in ipairs(sources) do
        local key = type(src.sourceGUID) == "string" and byGuid[src.sourceGUID]
            or (type(src.name) == "string" and Names.Key(src.name))
        local total = src.totalAmount
        if key and ns.Num(total) then out[key] = (out[key] or 0) + total; any = true end
    end
    if not any and #sources > 0 then return nil end
    return out
end

-- totals when a run is armed (Runs.Check)
function Meter.Snapshot(run)
    local dmg, heal = Meter.Totals("dmg"), Meter.Totals("heal")
    if dmg or heal then run.m0 = { d = dmg or {}, h = heal or {} } end
end

-- per member { dps, hps } of a finished run, nil while unreadable
function Meter.Read(run)
    if not Meter.Available() or ns.InCombat() then return nil end
    local dmg, heal = Meter.Totals("dmg"), Meter.Totals("heal")
    if not dmg and not heal then return nil end
    local m0 = type(run.m0) == "table" and run.m0 or { d = {}, h = {} }
    local secs = math.max(1, tonumber(run.raw) or 1)
    local out = {}
    for _, m in ipairs(run.g or {}) do
        local function rate(now, before)
            local v = now and now[m.k]
            if not v then return nil end
            local b = before and before[m.k] or 0
            -- the meter was reset during the run: its total is all we have
            if b > v then b = 0 end
            return math.floor((v - b) / secs + 0.5)
        end
        local dps, hps = rate(dmg, m0.d), rate(heal, m0.h)
        if dps or hps then out[m.k] = { dps = dps, hps = hps } end
    end
    return next(out) and out or nil
end

local function apply(rec, values)
    if type(rec) ~= "table" or type(values) ~= "table" then return false end
    local changed = false
    for _, m in ipairs(rec.g or {}) do
        local v = values[m.k]
        if type(v) == "table" then
            if ns.Num(v.dps) and v.dps >= 0 and v.dps < 1e6 then m.dps = v.dps; changed = true end
            if ns.Num(v.hps) and v.hps >= 0 and v.hps < 1e6 then m.hps = v.hps; changed = true end
        end
    end
    return changed
end

-- after a finished run: read once combat is over (a few tries while values are
-- secret), store in the own history and the guild list, send what we shared
function Meter.After(rec, m0)
    if not Meter.Available() or not rec then return end
    local tries = 0
    local function try()
        tries = tries + 1
        local values = Meter.Read({ raw = rec.raw, g = rec.g, m0 = m0 })
        if not values then
            if tries < 6 then ns.After(5, function() ns.AfterCombat("runs-meter", try) end) end
            return
        end
        apply(rec, values)
        for _, r in ipairs(store().list) do if r.id == rec.id then apply(r, values) end end
        ns.Fire("LG_RUNS")
        -- our SR went out without the numbers: they follow (a later fallback SR carries them itself)
        if Sync.shared[rec.id] then
            local send = {}
            for k, v in pairs(values) do send[#send + 1] = { k = k, dps = v.dps, hps = v.hps } end
            Comm.Send("SRM", { id = rec.id, g = send }, "GUILD", { priority = "normal" })
        end
    end
    ns.After(2, function() ns.AfterCombat("runs-meter", try) end)
end

Comm.Register("SRM", function(data, sender, channel)
    if channel ~= "GUILD" or type(data.id) ~= "string" or type(data.g) ~= "table" or not ns.Guild.IsMember(sender) then return end
    local values = {}
    for i, v in ipairs(data.g) do
        if i > 40 then break end
        if type(v) == "table" and type(v.k) == "string" then values[v.k] = { dps = tonumber(v.dps), hps = tonumber(v.hps) } end
    end
    for _, r in ipairs(store().list) do
        -- only the sender of the record adds its numbers
        if r.id == data.id and Names.Same(r.by, sender) and apply(r, values) then ns.Fire("LG_RUNS") end
    end
end)

function Meter.Report()
    if not Meter.Available() then print("  damage meter API: none (DPS/HPS stay empty)"); return end
    local names = {}
    for k, v in pairs(C_DamageMeter) do if type(v) == "function" then names[#names + 1] = k end end
    table.sort(names)
    print("  damage meter API: C_DamageMeter." .. table.concat(names, ", C_DamageMeter."))
    local dmg, heal = Meter.Totals("dmg"), Meter.Totals("heal")
    local n = 0
    for _ in pairs(dmg or {}) do n = n + 1 end
    print(("  damage meter now: damage %s (%d players) · healing %s"):format(dmg and "readable" or "not readable", n,
        heal and "readable" or "not readable"))
end
