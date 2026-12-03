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

---------------------------------------------------------------------------
-- /lg perf [seconds]: records what the addon spends time on (default 15 s;
-- use the game as usual meanwhile – open the window, switch pages, fight),
-- then shows a report to copy and paste: the busiest frame updates, events,
-- timers, layouts and page builds with calls, total and worst time, the
-- animation loops that played, memory growth and frame rate.
---------------------------------------------------------------------------
local P = ns.Prof
local rec
local function luaKB() local ok, kb = pcall(collectgarbage, "count"); return ok and tonumber(kb) or 0 end

local function fmtMs(v) return v >= 100 and ("%.0f"):format(v) or ("%.1f"):format(v) end

local function copyWindow(text)
    local UI = ns.UI
    local f = Perf.copy
    if not f then
        f = CreateFrame("Frame", "LiebeGruessePerfReport", UIParent, "BackdropTemplate")
        UI.Skin(f, "bg", "border")
        f:SetSize(760, 520)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f.title = UI.Text(f, 14, "text")
        f.title:SetPoint("TOPLEFT", 14, -12)
        f.title:SetText(L.PERF_REC_TITLE)
        f.hint = UI.Text(f, 11, "muted")
        f.hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
        f.hint:SetText(L.PERF_REC_COPY)
        UI.CloseX(f, function() f:Hide() end)
        local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -52)
        scroll:SetPoint("BOTTOMRIGHT", -34, 14)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetWidth(700)
        box:SetFontObject(ChatFontNormal)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        scroll:SetScrollChild(box)
        f.box = box
        Perf.copy = f
    end
    f.box:SetText(text)
    f:Show()
    f.box:SetFocus()
    f.box:HighlightText()
end

function Perf.Recording() return rec ~= nil end

function Perf.Record(seconds)
    if rec then ns.Print(L.PERF_REC_BUSY); return end
    seconds = math.max(3, math.min(120, tonumber(seconds) or 15))
    if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
    local getMem = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
    local okM, mem = pcall(getMem or function() return 0 end, "LiebeGruesse")
    rec = { t0 = GetTime(), seconds = seconds, mem0 = okM and tonumber(mem) or 0, fps = {}, loops = {}, tweens = 0,
        lua0 = luaKB(), window = ns.Window and ns.Window.CurrentKey and ns.Window.CurrentKey() or "closed" }
    wipe(P.data)
    P.frameMs, P.frameTop, P.frameTopMs = 0, nil, 0
    rec.hitches = {}
    -- every frame: a frame that took long is a hitch; the addon time of that frame tells whether it was us
    Perf.watch = Perf.watch or CreateFrame("Frame")
    Perf.watch:SetScript("OnUpdate", function(_, elapsed)
        local addon, top = P.frameMs or 0, P.frameTop
        P.frameMs, P.frameTop, P.frameTopMs = 0, nil, 0
        if elapsed and elapsed > 0.05 and rec then
            rec.hitches[#rec.hitches + 1] = { ms = elapsed * 1000, addon = addon, top = top, t = GetTime() - rec.t0 }
        end
    end)
    P.on = true
    ns.Print(L.PERF_REC_START:format(seconds))
    -- twice a second: frame rate, running tweens, animation loops that play
    rec.ticker = C_Timer.NewTicker(0.5, function()
        if not rec then return end
        rec.fps[#rec.fps + 1] = GetFramerate and GetFramerate() or 0
        local Motion = ns.UI and ns.UI.Motion
        rec.tweens = math.max(rec.tweens, Motion and Motion.Count and Motion.Count() or 0)
        for g, label in pairs(P.loops) do
            local ok, playing = pcall(g.IsPlaying, g)
            if ok and playing then rec.loops[label] = (rec.loops[label] or 0) + 1 end
        end
    end)
    C_Timer.After(seconds, function() Perf.Finish() end)
end

function Perf.Finish()
    if not rec then return end
    P.on = false
    if rec.ticker then rec.ticker:Cancel() end
    if Perf.watch then Perf.watch:SetScript("OnUpdate", nil) end
    local r = rec
    rec = nil
    local dur = math.max(0.1, GetTime() - r.t0)
    if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
    local getMem = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
    local okM, mem = pcall(getMem or function() return 0 end, "LiebeGruesse")
    local list, total = {}, 0
    for _, d in pairs(P.data) do
        list[#list + 1] = d
        if d.kind == "update" or d.kind == "event" or d.kind == "timer" or d.kind == "debounce" or d.kind == "ticker" then total = total + d.ms end
    end
    table.sort(list, function(a, b) if a.ms ~= b.ms then return a.ms > b.ms end return a.n > b.n end)
    local fpsSum, fpsMin = 0, math.huge
    for _, v in ipairs(r.fps) do fpsSum = fpsSum + v; fpsMin = math.min(fpsMin, v) end
    local out = {}
    local function add(s) out[#out + 1] = s end
    add(("LG perf %s | %.0f s | window: %s | motion: %s"):format(ns.version or "?", dur, tostring(r.window),
        ns.UI and ns.UI.Motion and ns.UI.Motion.Preset() or "?"))
    add(("addon time: %s ms total = %s ms per second (%.1f%% of a 60 fps frame budget)"):format(
        fmtMs(total), fmtMs(total / dur), total / dur / 1000 * 100))
    add(("fps: avg %.0f, min %.0f | memory: %+.0f KB (%.0f KB/s) | Lua garbage: %+.0f KB | tweens at once: max %d"):format(
        #r.fps > 0 and fpsSum / #r.fps or 0, fpsMin == math.huge and 0 or fpsMin,
        ((okM and tonumber(mem)) or 0) - r.mem0, (((okM and tonumber(mem)) or 0) - r.mem0) / dur,
        luaKB() - r.lua0, r.tweens))
    -- hitches: frames over 50 ms, with how much of that was addon code
    local hitches = r.hitches or {}
    table.sort(hitches, function(a, b) return a.ms > b.ms end)
    add(("hitches (frames over 50 ms): %d"):format(#hitches))
    for i = 1, math.min(8, #hitches) do
        local h = hitches[i]
        add(("  %6.0f ms at %4.1f s - addon code in that frame: %.1f ms%s"):format(h.ms, h.t, h.addon,
            h.top and (" (biggest: " .. h.top .. ")") or ""))
    end
    -- frames of the addon: main window and its built pages
    local function count(f)
        local n, shown, regions = 0, 0, 0
        local stack = { f }
        while #stack > 0 do
            local x = table.remove(stack)
            n = n + 1
            if x.IsVisible and x:IsVisible() then shown = shown + 1 end
            if x.GetNumRegions then regions = regions + (x:GetNumRegions() or 0) end
            if x.GetChildren then for _, c in ipairs({ x:GetChildren() }) do stack[#stack + 1] = c end end
        end
        return n, shown, regions
    end
    local main = _G.LiebeGruesseMainWindow
    if main then
        local n, sh, rg = count(main)
        add(("main window: %d frames (%d visible), %d textures/texts"):format(n, sh, rg))
        local list2 = {}
        for _, key in ipairs(ns.Window.PageKeys and ns.Window.PageKeys() or {}) do
            local pg = ns.Window.Page(key)
            if pg and pg.frame then
                local pn, _, pr = count(pg.frame)
                list2[#list2 + 1] = { key = key, n = pn, r = pr }
            end
        end
        table.sort(list2, function(a, b) return a.n + a.r > b.n + b.r end)
        local parts = {}
        for i = 1, math.min(8, #list2) do parts[#parts + 1] = ("%s %d/%d"):format(list2[i].key, list2[i].n, list2[i].r) end
        add("built pages (frames/regions): " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
    end
    add("")
    add("kind     | calls | /s    | total ms | max ms | where")
    for i = 1, math.min(40, #list) do
        local d = list[i]
        add(("%-8s | %5d | %5.1f | %8s | %6s | %s"):format(d.kind, d.n, d.n / dur, fmtMs(d.ms), fmtMs(d.max), d.label))
    end
    if #list == 0 then add("(nothing ran)") end
    local loops = {}
    for label, n in pairs(r.loops) do loops[#loops + 1] = ("%s (%d%%)"):format(label, math.floor(n / math.max(1, #r.fps) * 100 + 0.5)) end
    table.sort(loops)
    add("")
    add("animation loops playing: " .. (#loops > 0 and table.concat(loops, ", ") or "none"))
    local s = Perf.Snapshot()
    add(("frames: %s (%s shown) | theme: %s texts, %s textures, %s repaint hooks"):format(tostring(s.frames), tostring(s.shownFrames),
        tostring(s.texts), tostring(s.fills), tostring(s.hooks)))
    copyWindow(table.concat(out, "\n"))
end
