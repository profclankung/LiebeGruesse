-- /lg test perf: what the addon holds right now (memory, frames, running
-- animations, theme registry, toasts). Run it twice – after login and after a
-- while of clicking around – and compare: whatever keeps growing is the leak.
-- Reads only; nothing runs in the background.
local _, ns = ...
local L = ns.L
local Perf = {}
ns.Perf = Perf

local last

local function frames()
    local n, shown = 0, 0
    if not EnumerateFrames then return nil end
    local f = EnumerateFrames()
    while f do
        n = n + 1
        -- other addons' and protected frames can answer with a "secret" value:
        -- never test it directly (that was the error in /lg test perf)
        local ok, sh = pcall(f.IsShown, f)
        if ok and not ns.IsSecret(sh) and sh == true then shown = shown + 1 end
        f = EnumerateFrames(f)
    end
    return n, shown
end

function Perf.Snapshot()
    local s = {}
    if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
    local getMem = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
    if getMem then
        local ok, kb = pcall(getMem, "LiebeGruesse")
        if ok and ns.Num(kb) then s.mem = kb end
    end
    s.frames, s.shownFrames = frames()
    local Motion = ns.UI.Motion
    s.tweens = Motion and Motion.Count and Motion.Count() or 0
    if ns.Theme.Stats then s.skins, s.fills, s.texts, s.hooks = ns.Theme.Stats() end
    if ns.UI.ToastStats then s.toasts, s.pool, s.queue = ns.UI.ToastStats() end
    local okGc, kb = pcall(collectgarbage, "count")
    s.lua = okGc and kb or nil
    s.t = GetTime()
    return s
end

local function diff(a, b, key)
    if not (a and b and a[key] and b[key]) then return "" end
    local d = b[key] - a[key]
    if math.abs(d) < 0.5 then return "" end
    return ("  (%s%d)"):format(d > 0 and "+" or "", math.floor(d + 0.5))
end

-- short texts for the test suite card
function Perf.Lines(s)
    s = s or Perf.Snapshot()
    return {
        mem = s.mem and ("%d KB%s"):format(math.floor(s.mem), diff(last, s, "mem")) or "?",
        frames = ("%s (%s shown)%s"):format(tostring(s.frames or "?"), tostring(s.shownFrames or "?"), diff(last, s, "frames")),
        motion = ("%d running"):format(s.tweens or 0),
        theme = ("%s texts, %s textures, %s hooks%s"):format(tostring(s.texts), tostring(s.fills), tostring(s.hooks), diff(last, s, "texts")),
        toasts = ("%s shown, %s pooled, %s waiting"):format(tostring(s.toasts), tostring(s.pool), tostring(s.queue)),
    }
end
function Perf.Last() return last end
-- the card's texts of the last measurement (the card never measures by itself:
-- counting every frame of the game and every addon's memory is too slow to
-- run while a page is built)
function Perf.LastLines() return Perf.lastLines end

---------------------------------------------------------------------------
-- Stress test: opens every page of the main window several times, one page
-- per step (no freeze), times each switch and compares memory and frames
-- before and after. Shows whether clicking around makes the addon slower.
---------------------------------------------------------------------------
local stress
local function now() return debugprofilestop and debugprofilestop() or (GetTime() * 1000) end

function Perf.Stress(rounds, onDone)
    if stress then ns.Print(L.TEST_TAG .. " " .. L.PERF_STRESS_BUSY); return end
    if InCombatLockdown and InCombatLockdown() then ns.Print(L.TEST_TAG .. " " .. L.PERF_STRESS_COMBAT); return end
    local keys = ns.Window.PageKeys()
    if #keys == 0 then return end
    rounds = rounds or 3
    pcall(collectgarbage, "collect")
    local before = Perf.Snapshot()
    stress = { i = 0, total = #keys * rounds, times = {}, firstRound = 0, lastRound = 0 }
    -- the measurements run in their own frame, never together with a page build
    ns.Print(L.TEST_TAG .. " " .. L.PERF_STRESS_START:format(#keys, rounds))
    local back = ns.Window.CurrentKey and ns.Window.CurrentKey() or "tests"
    local function step()
        if not stress then return end
        stress.i = stress.i + 1
        if stress.i > stress.total and not stress.measured then
            stress.measured = true
            ns.Safe(ns.Window.Show, back)
            ns.After(0.05, step)
            return
        end
        if stress.i > stress.total then
            pcall(collectgarbage, "collect")
            local after = Perf.Snapshot()
            local list = {}
            for k, t in pairs(stress.times) do list[#list + 1] = { k = k, ms = t.sum / t.n } end
            table.sort(list, function(a, b) return a.ms > b.ms end)
            local slow = {}
            for i = 1, math.min(3, #list) do slow[i] = ("%s %.0f ms"):format(list[i].k, list[i].ms) end
            local r = {
                rounds = rounds, pages = #keys,
                first = stress.firstRound, last = stress.lastRound,
                mem = (after.mem and before.mem) and (after.mem - before.mem) or nil,
                frames = (after.frames and before.frames) and (after.frames - before.frames) or nil,
                slow = table.concat(slow, " · "),
            }
            stress = nil
            ns.Print(L.TEST_TAG .. " " .. L.PERF_STRESS_DONE:format(r.first, r.last, r.mem and math.floor(r.mem) or 0,
                r.frames or 0, r.slow))
            Perf.lastStress = r
            if onDone then ns.Safe(onDone, r) end
            return
        end
        local k = keys[(stress.i - 1) % #keys + 1]
        local round = math.floor((stress.i - 1) / #keys) + 1
        local t0 = now()
        ns.Safe(ns.Window.Show, k)
        local ms = now() - t0
        local e = stress.times[k] or { sum = 0, n = 0 }
        e.sum, e.n = e.sum + ms, e.n + 1
        stress.times[k] = e
        if round == 1 then stress.firstRound = stress.firstRound + ms end
        if round == rounds then stress.lastRound = stress.lastRound + ms end
        ns.After(0.05, step)
    end
    ns.After(0.05, step)
end
function Perf.Running() return stress ~= nil end

function Perf.Report()
    local s = Perf.Snapshot()
    local p = function(fmt, ...) ns.Print(L.TEST_TAG .. " " .. fmt:format(...)) end
    p("Addon memory: %s KB%s · all addons (Lua): %s KB", s.mem and math.floor(s.mem) or "?", diff(last, s, "mem"),
        s.lua and math.floor(s.lua) or "?")
    p("Frames in the game: %s (%s shown)%s", tostring(s.frames or "?"), tostring(s.shownFrames or "?"), diff(last, s, "frames"))
    p("Running animations: %d · theme: %s frames, %s textures, %s texts%s, %s repaint hooks%s", s.tweens,
        tostring(s.skins), tostring(s.fills), tostring(s.texts), diff(last, s, "texts"), tostring(s.hooks), diff(last, s, "hooks"))
    p("Notifications: %s shown, %s pooled%s, %s waiting", tostring(s.toasts), tostring(s.pool), diff(last, s, "pool"), tostring(s.queue))
    if last then p("Compared with the last /lg test perf %d s ago.", math.floor(s.t - last.t)) end
    Perf.lastLines = Perf.Lines(s)
    last = s
end
