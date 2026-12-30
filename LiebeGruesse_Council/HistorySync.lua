-- The loot history kept the same on every client of the guild, quietly in the background.
-- Whoever asks sends one number per raid day (HY, guild channel). A member whose number for
-- a day differs answers (HX: "I do it", so the others stay silent) and whispers a short code
-- per award of those days (HL). From that both know what the other lacks: the one names what
-- it wants (HN), and both send only that (HM). So gaps of any age close, nothing comes twice
-- (an award is known by its id), a correction beats what it corrected, a deletion stays one.
-- Nothing of this happens in a fight or in a raid group: what is due then waits.
local _, ns = ...
local Council, Comm, Names, L = ns.Council, ns.Comm, ns.Names, ns.L
local Sync = {}
ns.CouncilSync = Sync

local DAY = 86400
local FIRST, AGAIN, SPREAD = 40, 600, 300     -- first question after login; then every 10–15 min
local SOON = 60                               -- something came or went: look again, others may have more
local MAX_DAYS, BATCH = 8, 6                  -- days per answer, awards per message
local PARTNER_FOR, TRIED_FOR = 600, 3600

function Sync.Idle() return not ns.InCombat() and not IsInRaid() end

---------------------------------------------------------------------------
-- What is here: a code per award, a sum per day
---------------------------------------------------------------------------
local MOD = 2147483647
local codes = setmetatable({}, { __mode = "k" })
local function code(r)
    local c = codes[r]
    if c and c.id == r.id and c.et == r.et and c.to == r.to then return c.v end
    local h, s = 7, r.id .. "|" .. tostring(r.et or 0) .. "|" .. tostring(r.to)
    for i = 1, #s do h = (h * 131 + s:byte(i)) % MOD end
    codes[r] = { id = r.id, et = r.et, to = r.to, v = h }
    return h
end
-- (only what others would take: see Council.CleanRecord)
local function counts(r)
    return type(r) == "table" and not r.test and not r.testOnly and type(r.id) == "string" and type(r.by) == "string"
        and type(r.to) == "string" and type(r.t) == "number" and type(r.i) == "string" and r.t <= ns.Now()
        and r.id:sub(1, #r.by + 1) == r.by .. ":"
end
-- the first day to compare: deletions are remembered longer than that, and a full list
-- has already dropped its oldest awards (they must not come back again and again)
local function firstDay()
    local list = ns.Database.Guild().lootHistory
    local from = math.floor((ns.Now() - Council.HISTORY_DAYS * DAY) / DAY)
    if #list >= Council.HISTORY_MAX - 20 and list[1] then from = math.max(from, math.floor((list[1].t or 0) / DAY) + 1) end
    return from
end
-- day -> { sum, n, list }
local function days(from)
    local out = {}
    for _, r in ipairs(ns.Database.Guild().lootHistory) do
        local d = counts(r) and math.floor(r.t / DAY)
        if d and d >= from then
            local x = out[d]
            if not x then x = { sum = 0, list = {} }; out[d] = x end
            x.sum = (x.sum + code(r)) % MOD
            x.list[#x.list + 1] = r
        end
    end
    return out
end
Sync.Days = days

---------------------------------------------------------------------------
-- Work that waits for a quiet moment, one piece at a time
---------------------------------------------------------------------------
local work, worker = {}, nil
local function later(fn)
    work[#work + 1] = fn
    if worker then return end
    worker = ns.NewTicker("HistorySync.lua:work", 2, function()
        if not work[1] then worker:Cancel(); worker = nil; return end
        -- (behind everything else the addon has to say)
        if Sync.Idle() and Comm.QueueSize() < 3 then ns.Safe(table.remove(work, 1)) end
    end)
end

local due, asked, answered
local function soon(s) due = math.min(due or math.huge, GetTime() + s) end
-- (counted anew with every message, so nobody asks for what is still on its way)
local function afterwards() due = GetTime() + SOON + math.random() * 30 end
local function quiet() due = GetTime() + AGAIN + math.random() * SPREAD end

-- who we compare with right now: only from them awards are taken by whisper
local partners = {}
local function partner(key)
    local p = partners[key]
    if p and GetTime() > p.untilT then partners[key] = nil; p = nil end
    return p
end
local function meet(key)
    partners[key] = { count = 0, untilT = GetTime() + PARTNER_FOR }
end

local function sendRecords(target, list)
    for i = 1, #list, BATCH do
        local part = {}
        for k = i, math.min(i + BATCH - 1, #list) do part[#part + 1] = list[k] end
        later(function() Comm.Send("HM", { l = part }, "WHISPER", { target = target, priority = "bulk" }) end)
    end
end

---------------------------------------------------------------------------
-- Asking
---------------------------------------------------------------------------
function Sync.Ask()
    if not IsInGuild() then return false end
    local from, d = firstDay(), {}
    for day, x in pairs(days(from)) do d[#d + 1] = day; d[#d + 1] = x.sum end
    asked, answered = GetTime(), nil
    quiet()
    Comm.Send("HY", { f = from, d = d }, "GUILD", { priority = "bulk" })
    return true
end

-- days that differ, newest first; pairs already gone through are left out for an hour
-- (nobody can settle them: e.g. a correction one of the two may not accept)
local tried = {}
local function differing(data, key)
    local from = math.max(firstDay(), tonumber(data.f) or 0)
    local theirs, mine, out, equal, more = {}, days(from), {}, true, false
    for i = 1, math.min(#data.d, 3000), 2 do
        local day, sum = tonumber(data.d[i]), tonumber(data.d[i + 1])
        if day and sum and day >= from then theirs[day] = sum end
    end
    local function look(day)
        local a, b = mine[day] and mine[day].sum or 0, theirs[day] or 0
        if a == b then return end
        equal = false
        local pair = key .. ":" .. day .. ":" .. a .. ":" .. b
        if tried[pair] and GetTime() - tried[pair] < TRIED_FOR then return end
        if b == 0 then more = true end
        out[#out + 1] = { day = day, pair = pair, list = mine[day] and mine[day].list or {} }
    end
    for day in pairs(mine) do look(day) end
    for day in pairs(theirs) do if not mine[day] then look(day) end end
    table.sort(out, function(x, y) return x.day > y.day end)
    return out, equal, more
end

Comm.Register("HY", function(data, sender, channel, raw)
    if channel ~= "GUILD" or type(data.d) ~= "table" or not ns.Guild.IsMember(sender) or not Sync.Idle() then return end
    local out, equal, more = differing(data, sender)
    -- (the same as here: this question was ours too)
    if equal then quiet() end
    if #out == 0 then return end
    -- whoever has days the other lacks altogether goes first
    Comm.ReplyOnce("lchist2:" .. sender, more and 2 or 9, more and 8 or 16, function()
        if not Sync.Idle() then return end
        local now = differing(data, sender)
        if #now == 0 then return end
        Comm.Send("HX", { to = sender }, "GUILD", { priority = "alert" })
        local list = {}
        for k = 1, math.min(#now, MAX_DAYS) do
            local x = now[k]
            tried[x.pair] = GetTime()
            local c = {}
            for i, r in ipairs(x.list) do c[i] = code(r) end
            list[k] = { d = x.day, c = c }
        end
        meet(sender)
        Comm.Send("HL", { l = list }, "WHISPER", { target = raw, priority = "bulk" })
    end)
end)
Comm.Register("HX", function(data, sender, channel)
    if channel == "GUILD" and type(data.to) == "string" and ns.Guild.IsMember(sender) then Comm.Answered("lchist2:" .. data.to) end
end)

---------------------------------------------------------------------------
-- The answer: what each of the two lacks
---------------------------------------------------------------------------
Comm.Register("HL", function(data, sender, channel, raw)
    if channel ~= "WHISPER" or type(data.l) ~= "table" or not ns.Guild.IsMember(sender) then return end
    if not asked or GetTime() - asked > 180 or (answered and answered ~= sender) then return end
    answered = sender
    meet(sender)
    later(function()
        local mine, want, give = days(firstDay()), {}, {}
        for k = 1, math.min(#data.l, MAX_DAYS) do
            local x = data.l[k]
            local day = type(x) == "table" and tonumber(x.d)
            if day and type(x.c) == "table" then
                local have, theirs = {}, {}
                for _, r in ipairs(mine[day] and mine[day].list or {}) do have[code(r)] = r end
                for i = 1, math.min(#x.c, 500) do
                    local c = tonumber(x.c[i])
                    if c then
                        theirs[c] = true
                        if not have[c] then want[#want + 1] = c end
                    end
                end
                for c, r in pairs(have) do if not theirs[c] then give[#give + 1] = r end end
            end
        end
        if #want > 0 then Comm.Send("HN", { n = want }, "WHISPER", { target = raw, priority = "bulk" }) end
        sendRecords(raw, give)
        if #give > 0 then later(afterwards) end
    end)
end)

Comm.Register("HN", function(data, sender, channel, raw)
    if channel ~= "WHISPER" or type(data.n) ~= "table" or not partner(sender) then return end
    later(function()
        local want, list = {}, {}
        for i = 1, math.min(#data.n, 2000) do local c = tonumber(data.n[i]); if c then want[c] = true end end
        for _, x in pairs(days(firstDay())) do
            for _, r in ipairs(x.list) do if want[code(r)] then list[#list + 1] = r end end
        end
        table.sort(list, function(a, b) return a.t > b.t end)
        sendRecords(raw, list)
    end)
end)

Comm.Register("HM", function(data, sender, channel, raw)
    local p = channel == "WHISPER" and ns.Guild.IsMember(sender) and partner(sender)
    if not p then return end
    p.untilT = GetTime() + PARTNER_FOR
    later(function()
        local changed, gone = 0, {}
        for i, x in ipairs(type(data.l) == "table" and data.l or {}) do
            if i > 20 or p.count >= Council.HISTORY_MAX then break end
            p.count = p.count + 1
            local did, tomb = Council.MergeRecord(x, sender)
            if did then changed = changed + 1 end
            if tomb then gone[#gone + 1] = tomb end
        end
        for i, x in ipairs(type(data.g) == "table" and data.g or {}) do
            if i > 20 then break end
            if type(x) == "table" and Council.MergeRemoved(x.k, x.by, tonumber(x.t)) then changed = changed + 1 end
        end
        -- deleted here: they learn it too
        if #gone > 0 then Comm.Send("HM", { g = gone }, "WHISPER", { target = raw, priority = "bulk" }) end
        if changed > 0 then afterwards() end
    end)
end)

---------------------------------------------------------------------------
-- When: after login, then now and then, and soon after a raid
---------------------------------------------------------------------------
-- (asked by hand on the Sync tab: false = waits for the end of the fight or the raid)
function Sync.Now()
    if not Sync.Idle() then due = 0; return false end
    return Sync.Ask()
end
local inRaid
ns.On("LG_READY", function()
    if Sync.ticker then return end
    soon(FIRST + math.random() * 20)
    Sync.ticker = ns.NewTicker("HistorySync.lua:due", 10, function()
        local raid = IsInRaid() and true or false
        if inRaid and not raid then soon(30 + math.random() * 60) end
        inRaid = raid
        if not due or GetTime() < due or not Sync.Idle() or work[1] then return end
        Sync.Ask()
        -- (nobody with this version is there or knows more: the question older versions answer)
        if not Sync.askedOld then
            Sync.askedOld = true
            local at = asked
            ns.After(45, function() if Sync.Idle() and asked == at and not answered then Council.AskNewer() end end)
        end
    end)
end)
