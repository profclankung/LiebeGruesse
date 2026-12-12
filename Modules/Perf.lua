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
-- the running recording: addon share of the frame time so far (nil without one)
function Perf.LiveShare()
    if not rec or (rec.nFrames or 0) < 10 then return nil end
    local fps, _, perFrame, share = Perf.FpsCost(rec.nFrames, rec.frameMs, rec.addonMs)
    return share, perFrame, fps
end
function Perf.RecordingFight() return rec ~= nil and rec.fight == true end

-- fight = true: runs until Perf.Finish (end of combat), no fixed length,
-- a live line on screen and a short summary in chat instead of the report window
-- quiet = true (the debug module): no chat line, no frame count afterwards –
-- the numbers go to Perf.lastFightInfo
function Perf.Record(seconds, fight, quiet)
    if rec then if not fight then ns.Print(L.PERF_REC_BUSY) end; return end
    seconds = math.max(3, math.min(120, tonumber(seconds) or 15))
    -- (the game's memory count walks every addon and can freeze a frame: a quiet
    -- fight recording of the debug module starts and ends without it)
    if UpdateAddOnMemoryUsage and not quiet then pcall(UpdateAddOnMemoryUsage) end
    local getMem = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
    local okM, mem = pcall(getMem or function() return 0 end, "LiebeGruesse")
    rec = { t0 = GetTime(), seconds = seconds, mem0 = okM and tonumber(mem) or 0, fps = {}, loops = {}, tweens = 0,
        lua0 = luaKB(), window = ns.Window and ns.Window.CurrentKey and ns.Window.CurrentKey() or "closed" }
    wipe(P.data)
    P.frameMs, P.frameTop, P.frameTopMs = 0, nil, 0
    rec.hitches = {}
    rec.fight = fight
    rec.quiet = quiet
    -- every frame: its real length and the addon code in it (fps with and without the addon)
    rec.nFrames, rec.frameMs, rec.addonMs = 0, 0, 0
    -- the per-frame meter (Perf.Refresh) feeds the recording, hitches included
    Perf.Refresh()
    if not fight then ns.Print(L.PERF_REC_START:format(seconds)) end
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
    if not fight then
        local mine = rec
        C_Timer.After(seconds, function() if rec == mine then Perf.Finish() end end)
    end
end

-- addon share of the frame time and the estimated frame rate without the addon
local function fpsCost(n, frameMs, addonMs)
    if n < 1 or frameMs <= 0 then return nil end
    local fps = n / (frameMs / 1000)
    local without = n / (math.max(1, frameMs - addonMs) / 1000)
    return fps, without, addonMs / n, addonMs / frameMs * 100
end
Perf.FpsCost = fpsCost

function Perf.Finish()
    if not rec then return end
    if rec.ticker then rec.ticker:Cancel() end
    local r = rec
    rec = nil
    -- the profiler keeps running only while the bar is shown
    Perf.Refresh()
    local dur = math.max(0.1, GetTime() - r.t0)
    if UpdateAddOnMemoryUsage and not r.quiet then pcall(UpdateAddOnMemoryUsage) end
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
    add(("LG perf %s%s | %.0f s | window: %s | motion: %s"):format(ns.version or "?", r.fight and " | FIGHT" or "", dur,
        tostring(r.window), ns.UI and ns.UI.Motion and ns.UI.Motion.Preset() or "?"))
    local fps, without, perFrame, share = fpsCost(r.nFrames, r.frameMs, r.addonMs)
    if fps then
        add(("fps cost: %.0f fps measured, about %.0f without the addon (-%.1f fps) | addon %.2f ms per frame = %.1f%% of the frame time"):format(
            fps, without, without - fps, perFrame, share))
    end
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
    -- the numbers of a fight (debug module): parts by time, the worst hitch
    if r.fight then
        local parts = {}
        for i = 1, math.min(12, #list) do
            local d = list[i]
            parts[i] = { kind = d.kind, label = d.label, ms = d.ms, n = d.n, max = d.max }
        end
        local h = hitches[1]
        Perf.lastFightInfo = { dur = dur, fps = fps, without = without, perFrame = perFrame, share = share,
            fpsAvg = #r.fps > 0 and fpsSum / #r.fps or nil, fpsMin = fpsMin ~= math.huge and fpsMin or nil,
            hitches = #hitches, hitchMs = h and h.ms, hitchAddon = h and h.addon, hitchTop = h and h.top, hitchAt = h and h.t,
            parts = parts, total = total }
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
    local main = not r.quiet and _G.LiebeGruesseMainWindow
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
    local text
    if r.fight then
        -- no frame count here: walking every frame of the game right after the pull ends would itself stutter
        text = table.concat(out, "\n")
        Perf.lastFight = text
        if r.quiet then return end
        local top = list[1] and (list[1].kind == "update" or list[1].kind == "event" or list[1].kind == "timer"
            or list[1].kind == "debounce" or list[1].kind == "ticker") and list[1] or nil
        ns.Print(L.PERF_FIGHT_DONE:format(dur, Perf.ShareColor(share or 0), perFrame or 0, share or 0, fps or 0, without or 0,
            top and (top.label .. " " .. fmtMs(top.ms) .. " ms") or "–"))
        return
    end
    local s = Perf.Snapshot()
    add(("frames: %s (%s shown) | theme: %s texts, %s textures, %s repaint hooks"):format(tostring(s.frames), tostring(s.shownFrames),
        tostring(s.texts), tostring(s.fills), tostring(s.hooks)))
    copyWindow(table.concat(out, "\n"))
end

---------------------------------------------------------------------------
-- Performance bar (/lg perf bar): a small bar, always on screen until switched
-- off, with the addon's share of the frame time, the fps and the fps without
-- the addon. Shown by itself during a fight while the fight test is on.
-- While the bar is shown the profiler runs (a clock call per handler).
---------------------------------------------------------------------------
-- green under 1 %, yellow under 3 %, red above
function Perf.ShareColor(share)
    if share < 1 then return "|cff5fd35f" elseif share < 3 then return "|cffffd24a" end
    return "|cffff5a4a"
end

function Perf.BarOn() return ns.db and ns.db.perfBar == true end

local bar, barTicker
local acc = { n = 0, ms = 0, addon = 0 }

-- every frame: its real length and the addon code in it; a long frame is a hitch
local function watchFrame(_, elapsed)
    local addon, top = P.frameMs or 0, P.frameTop
    P.frameMs, P.frameTop, P.frameTopMs = 0, nil, 0
    local ms = (elapsed or 0) * 1000
    acc.n, acc.ms, acc.addon = acc.n + 1, acc.ms + ms, acc.addon + addon
    if rec then
        rec.nFrames, rec.frameMs, rec.addonMs = rec.nFrames + 1, rec.frameMs + ms, rec.addonMs + addon
        if ms > 50 then
            rec.hitches[#rec.hitches + 1] = { ms = ms, addon = addon, top = top, t = GetTime() - rec.t0 }
        end
    end
end

local function makeBar()
    bar = CreateFrame("Frame", "LiebeGruessePerfBar", UIParent, "BackdropTemplate")
    ns.UI.Skin(bar, "bg", "border")
    bar:SetSize(350, 20) -- fixed: the bar never changes its size
    bar:SetFrameStrata("HIGH")
    bar:SetClampedToScreen(true)
    bar:EnableMouse(true)
    bar:SetMovable(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.perfBarPos = { p, rp, x, y }
    end)
    -- right-click: report of the last fight, Shift+right-click: hide the bar
    bar:SetScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" then return end
        if IsShiftKeyDown() then Perf.ToggleBar() else Perf.ShowLastFight() end
    end)
    bar:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.PERF_BAR_TIP_TITLE)
        GameTooltip:AddLine(L.PERF_BAR_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local pos = ns.db and ns.db.perfBarPos
    if pos then bar:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else bar:SetPoint("TOP", UIParent, "TOP", 0, -120) end
    bar.text = ns.UI.Text(bar, 11, "text")
    bar.text:SetPoint("LEFT", 10, 0)
end

local function updateBar()
    if not (bar and bar:IsShown()) then return end
    local fps, without, perFrame, share = fpsCost(acc.n, acc.ms, acc.addon)
    acc.n, acc.ms, acc.addon = 0, 0, 0
    if not fps then return end
    local fight = rec and rec.fight and L.PERF_BAR_FIGHT or ""
    bar.text:SetText(fight .. L.PERF_LIVE:format(Perf.ShareColor(share), perFrame, share, fps, without))
end

-- starts or stops the meter, the profiler and the bar for what is on right now
function Perf.Refresh()
    -- the bar: only /lg perf bar switches it, nothing else shows or hides it
    local showBar = Perf.BarOn()
    local need = showBar or rec ~= nil
    if need and not P.on then
        P.frameMs, P.frameTop, P.frameTopMs = 0, nil, 0
        acc.n, acc.ms, acc.addon = 0, 0, 0
    end
    P.on = need
    Perf.watch = Perf.watch or CreateFrame("Frame")
    Perf.watch:SetScript("OnUpdate", need and watchFrame or nil)
    if showBar then
        if not bar then makeBar() end
        if not bar:IsShown() then bar.text:SetText(L.PERF_LIVE_WAIT) end
        bar:Show()
        barTicker = barTicker or C_Timer.NewTicker(0.5, updateBar)
    else
        if bar then bar:Hide() end
        if barTicker then barTicker:Cancel(); barTicker = nil end
    end
end

function Perf.ToggleBar()
    ns.db.perfBar = not Perf.BarOn()
    Perf.Refresh()
    ns.Print(ns.db.perfBar and L.PERF_BAR_ON or L.PERF_BAR_OFF)
end

---------------------------------------------------------------------------
-- /lg perf fight: records every fight by itself (start to end of combat);
-- afterwards one line in chat, the full report with /lg perf last. Only for
-- this session: after /reload or a new login it is off again.
---------------------------------------------------------------------------

local fightEvents = CreateFrame("Frame")
fightEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if not rec then Perf.Record(nil, true) end
    elseif rec and rec.fight then
        Perf.Finish()
    end
end)

local fightArmed = false
local function armFight(on)
    fightArmed = on
    if on then
        fightEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
        fightEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
        -- switched on in the middle of a fight: record the rest of it
        if InCombatLockdown and InCombatLockdown() and not rec then Perf.Record(nil, true) end
    else
        fightEvents:UnregisterAllEvents()
        if rec and rec.fight then Perf.Finish() end
    end
end

function Perf.FightArmed() return fightArmed end

function Perf.ToggleFight()
    armFight(not fightArmed)
    ns.Print(fightArmed and L.PERF_FIGHT_ON or L.PERF_FIGHT_OFF)
end

function Perf.ShowLastFight()
    if Perf.lastFight then copyWindow(Perf.lastFight) else ns.Print(L.PERF_FIGHT_NONE) end
end

ns.On("PLAYER_LOGIN", function()
    -- 1.2.3: bar and fight test off once for everyone; the fight test is no
    -- longer saved at all
    if not ns.db.perfOff1 then ns.db.perfOff1 = true; ns.db.perfBar = nil end
    ns.db.perfFight = nil
    if Perf.BarOn() then Perf.Refresh() end
end)

---------------------------------------------------------------------------
-- /lg perf mem: where the addon's memory goes. Memory before and after a full
-- clean-up (the rest is garbage waiting to be freed), then the saved data and
-- the running tables per part, estimated by walking them a few milliseconds
-- per frame (a whole walk at once would stutter). Whatever is left is the code.
---------------------------------------------------------------------------
local memWalk
local function addonKB()
    if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
    local getMem = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
    local ok, kb = pcall(getMem or function() return 0 end, ns.name or "LiebeGruesse")
    return ok and tonumber(kb) or 0
end

function Perf.MemoryRunning() return memWalk ~= nil end

function Perf.Memory(onDone)
    if memWalk then return end
    local before, luaBefore = addonKB(), luaKB()
    pcall(collectgarbage, "collect")
    local after, luaAfter = addonKB(), luaKB()
    local seen, rows = { [_G] = true }, {}
    local budget = (debugprofilestop and 4) or nil
    local clock = debugprofilestop or function() return 0 end
    local t0 = clock()
    local function pause()
        if budget and clock() - t0 > budget then coroutine.yield(); t0 = clock() end
    end
    -- rough Lua sizes: a table head, its array and hash slots, each string once
    local function size(root)
        local bytes, frames, stack = 0, 0, { root }
        local steps = 0
        while #stack > 0 do
            local v = table.remove(stack)
            local t = type(v)
            if t == "string" then
                if not seen[v] then seen[v] = true; bytes = bytes + 25 + #v end
            elseif t == "function" then
                if not seen[v] then seen[v] = true; bytes = bytes + 40 end
            elseif t == "table" and not seen[v] then
                seen[v] = true
                if type(rawget(v, 0)) == "userdata" then frames = frames + 1 end
                local n = #v
                bytes = bytes + 56 + n * 16
                for k, x in next, v do
                    if not (type(k) == "number" and k >= 1 and k <= n and k % 1 == 0) then bytes = bytes + 40 end
                    if type(k) ~= "number" then stack[#stack + 1] = k end
                    stack[#stack + 1] = x
                end
            end
            steps = steps + 1
            if steps % 500 == 0 then pause() end
        end
        return bytes / 1024, frames
    end
    local co = coroutine.create(function()
        local db = ns.db or {}
        seen[db] = true
        local guilds = type(db.guilds) == "table" and db.guilds or {}
        seen[guilds] = true
        for gname, g in pairs(guilds) do
            if type(g) == "table" then
                seen[g] = true
                for k, v in pairs(g) do
                    local kb = size(v)
                    rows[#rows + 1] = { group = "saved", label = "guild " .. tostring(gname) .. " > " .. tostring(k), kb = kb }
                end
            end
        end
        for k, v in pairs(db) do
            if k ~= "guilds" then rows[#rows + 1] = { group = "saved", label = tostring(k), kb = (size(v)) } end
        end
        -- the running parts: tables of each part of the addon (frames counted, the
        -- saved data above not again)
        for k, v in pairs(ns) do
            if type(v) == "table" and k ~= "db" then
                local kb, frames = size(v)
                rows[#rows + 1] = { group = "running", label = tostring(k), kb = kb, frames = frames }
            end
        end
    end)
    local ticker
    memWalk = true
    local function finish()
        if ticker then ticker:Cancel() end
        memWalk = nil
        local sum = { saved = 0, running = 0 }
        for _, r in ipairs(rows) do sum[r.group] = sum[r.group] + r.kb end
        table.sort(rows, function(a, b) return a.kb > b.kb end)
        local out = {}
        local function add(s) out[#out + 1] = s end
        local function mb(kb) return ("%.1f MB"):format(kb / 1024) end
        add(("LG memory %s"):format(ns.version or "?"))
        add(("addon now: %s, after a clean-up: %s (garbage waiting: %s)"):format(mb(before), mb(after), mb(math.max(0, before - after))))
        add(("all addons (Lua): %s, after the clean-up: %s"):format(mb(luaBefore), mb(luaAfter)))
        add(("estimate: saved data %s, running tables %s, code and the rest %s"):format(mb(sum.saved), mb(sum.running),
            mb(math.max(0, after - sum.saved - sum.running))))
        local s = Perf.Snapshot()
        add(("frames in the game: %s (%s shown)"):format(tostring(s.frames), tostring(s.shownFrames)))
        local main = _G.LiebeGruesseMainWindow
        local built = {}
        for _, key in ipairs(ns.Window and ns.Window.PageKeys and ns.Window.PageKeys() or {}) do
            local pg = ns.Window.Page(key)
            if pg and pg.frame then built[#built + 1] = key end
        end
        add(("main window %s, built pages (%d): %s"):format(main and "built" or "not built", #built, table.concat(built, ", ")))
        for _, group in ipairs({ "saved", "running" }) do
            add("")
            add(group == "saved" and "saved data (biggest):" or "running tables (biggest, frames):")
            local n = 0
            for _, r in ipairs(rows) do
                if r.group == group and n < 20 and r.kb >= 1 then
                    n = n + 1
                    add(("  %8.0f KB  %s%s"):format(r.kb, r.label, r.frames and r.frames > 0 and (" (" .. r.frames .. " frames)") or ""))
                end
            end
        end
        local text = table.concat(out, "\n")
        Perf.lastMemory = text
        if onDone then onDone(text) else copyWindow(text) end
    end
    local function step()
        t0 = clock()
        local ok, err = coroutine.resume(co)
        if not ok then memWalk = nil; if ticker then ticker:Cancel() end; ns.Print("perf mem: " .. tostring(err)); return end
        if coroutine.status(co) == "dead" then finish() end
    end
    if C_Timer and C_Timer.NewTicker and budget then
        ns.Print(L.PERF_MEM_START)
        ticker = C_Timer.NewTicker(0, step)
    else
        budget = nil
        step()
    end
end
