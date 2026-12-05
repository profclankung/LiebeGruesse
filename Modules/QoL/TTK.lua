-- Time to kill: how long until your target dies, as one number on screen.
--
-- On Forever the target's health is a "secret value": an addon may show it but
-- may not compare it or calculate with it. So this never reads the health. It
-- hands the game a curve (health share -> seconds left), the game evaluates it
-- and returns a value that can only be displayed. The model is the usual
-- "average damage since the fight began":
--   seconds left = T * h / (start - h)
-- T = seconds since the first health change seen, h = health share now,
-- start = health share at that first change. `start` cannot be read either, so
-- the health scale is cut into narrow bands; at the first change the game marks
-- (as an invisible / visible frame) which band the target was in, and every band
-- keeps its own number. Only the marked band's is seen.
-- Alerts work the same way: "30 s or less left" is a health share for each band,
-- so the game switches the alert's layers on; the addon never learns when an
-- alert fires. Phase timers ("Execute 12s") are health marks, exact.
--
-- The frames (about a thousand: bands × remembered targets) are made only once
-- the element is switched on or shown as a sample. Movable ("Move elements").
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local TTK = {}
ns.QoLTTK = TTK

local TICK = 0.25       -- seconds between checks of the target (cheap: a handful of calls)
local PASS = 0.5        -- seconds one pass over all bands is spread over; at most two passes a second
local FIRST_PASS = 0.25 -- ... and the first pass on a new or re-picked target, so it shows sooner
local MARK_HIDE = 2     -- a phase timer's time is hidden in its last seconds (see MarkTime)
local STEP = 0.015      -- width of a health band (1.5 %)
local LOWEST = 0.10     -- a target first seen below 10 % gets no number (it dies anyway)
local MIN_TIME = 2      -- seconds of fighting before a number shows
local MIN_LOSS = 0.06   -- health share that must be lost before a number shows
local EVADE = 4         -- target out of combat with no health change this long: start over
local SLOTS = 6         -- targets remembered at once (switching back keeps the estimate)
local EPS = 1e-5        -- width of the step at each minute mark (health share)
local PULSE = 0.8       -- seconds for the glow to rise (and as long to fade) when an alert pulses
local MAX_ALERTS = 6
local MARKS = 3         -- health marks (execute, boss phases)
local OPENER = 3        -- in a group, the first seconds of a fight are not counted (the tank alone)
local HOLD = 3          -- seconds after a health change that the number counts down from it (see Anchor)
local MAX_BANDS = 12    -- bands worked out in one frame at most
TTK.MAX_ALERTS, TTK.MARKS = MAX_ALERTS, MARKS

local DEFAULTS = {
    enabled = false,
    -- where it shows
    openWorld = true, dungeons = true, raids = true, pvp = true,
    groupOnly = false, eliteOnly = false,
    -- look ("" = the addon's font)
    font = "", size = 24, outline = "OUTLINE", color = { 1, 1, 1 },
    background = false, bgAlpha = 0.55,
    format = "mss",     -- "mss" (1:23) or "sec" (83)
    maxShow = 600,      -- seconds: hidden while more than this is left
    labelScale = 0.6,   -- alert text, share of the number's size
    markScale = 0.55,   -- phase timer line, share of the number's size
    testSeconds = 45,   -- the sample countdown starts here
    -- at: seconds left. recolor: the number takes the alert's colour from then on.
    -- pulse: a light copy of the number fades in and out. text: shown above the number
    alerts = {},
    marks = {
        { on = false, pct = 20, name = "Execute", color = { 1, 0.25, 0.25 } },
        { on = false, pct = 65, name = "Phase 2", color = { 0.4, 0.8, 1 } },
        { on = false, pct = 40, name = "Phase 3", color = { 0.4, 0.8, 1 } },
    },
}
-- each added alert gets the next of these times and colours
local NEW_ALERTS = {
    { at = 30, color = { 1, 0.5, 0.1 } },
    { at = 10, color = { 1, 0.15, 0.15 } },
    { at = 60, color = { 1, 0.82, 0 } },
    { at = 20, color = { 0.3, 1, 0.3 } },
    { at = 45, color = { 0.3, 0.8, 1 } },
    { at = 5, color = { 0.85, 0.45, 1 } },
}

local function rgb(c, d)
    c = type(c) == "table" and c or d or { 1, 1, 1 }
    return c[1] or 1, c[2] or 1, c[3] or 1
end
local function color3(c, d)
    local r, g, b = rgb(c, d)
    return { math.max(0, math.min(1, r)), math.max(0, math.min(1, g)), math.max(0, math.min(1, b)) }
end

-- fills in what is missing and clamps what is out of range (also after an import)
local function sanitize(s)
    local list = {}
    if type(s.alerts) == "table" then
        for _, a in ipairs(s.alerts) do
            if type(a) == "table" and #list < MAX_ALERTS then list[#list + 1] = a end
        end
    end
    for _, a in ipairs(list) do
        if type(a.on) ~= "boolean" then a.on = true end
        a.at = math.floor((tonumber(a.at) or 30) + 0.5)
        if a.at < 1 or a.at > 900 then a.at = 30 end
        a.color = color3(a.color)
        if type(a.recolor) ~= "boolean" then a.recolor = true end
        if type(a.pulse) ~= "boolean" then a.pulse = false end
        a.text = type(a.text) == "string" and a.text:sub(1, 40) or ""
    end
    s.alerts = list
    if type(s.marks) ~= "table" then s.marks = {} end
    for i = 1, MARKS do
        local m, d = s.marks[i], DEFAULTS.marks[i]
        if type(m) ~= "table" then m = {}; s.marks[i] = m end
        if type(m.on) ~= "boolean" then m.on = d.on end
        m.pct = math.floor((tonumber(m.pct) or d.pct) + 0.5)
        if m.pct < 1 or m.pct > 99 then m.pct = d.pct end
        m.name = type(m.name) == "string" and m.name:sub(1, 20) or d.name
        m.color = color3(m.color, d.color)
    end
    for i = #s.marks, MARKS + 1, -1 do s.marks[i] = nil end
    s.size = math.max(8, math.min(120, math.floor((tonumber(s.size) or 24) + 0.5)))
    s.maxShow = math.max(10, math.min(900, math.floor((tonumber(s.maxShow) or 600) + 0.5)))
    s.testSeconds = math.max(5, math.min(300, math.floor((tonumber(s.testSeconds) or 45) + 0.5)))
    if s.format ~= "mss" and s.format ~= "sec" then s.format = "mss" end
    return s
end
local checked = setmetatable({}, { __mode = "k" })
function TTK.Settings()
    local s = Q.Settings("ttk", DEFAULTS)
    if not checked[s] then checked[s] = true; sanitize(s) end
    return s
end
local function S() return TTK.Settings() end

------------------------------------------------------------------------
-- safe reads: anything secret or failing counts as "unknown" (nil)
------------------------------------------------------------------------
local function IsSecret(v)
    if issecretvalue == nil then return false end
    local ok, s = pcall(issecretvalue, v)
    return (not ok) or s == true
end
local function Plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    if IsSecret(a) then a = nil end
    if IsSecret(b) then b = nil end
    return a, b
end
local function Bool(fn, ...)
    local v = Plain(fn, ...)
    if type(v) == "boolean" then return v end
    return nil
end

------------------------------------------------------------------------
-- alerts and marks (the page edits them through these)
------------------------------------------------------------------------
function TTK.AddAlert()
    local s = S()
    local n = #s.alerts
    if n >= MAX_ALERTS then return end
    local used = {}
    for _, a in ipairs(s.alerts) do used[a.at] = true end
    local pick = NEW_ALERTS[n + 1]
    for _, c in ipairs(NEW_ALERTS) do
        if not used[c.at] then pick = c; break end
    end
    s.alerts[n + 1] = { on = true, at = pick.at, color = { pick.color[1], pick.color[2], pick.color[3] },
        recolor = true, pulse = false, text = "" }
    TTK.ApplyStyle()
end
function TTK.RemoveAlert(i)
    table.remove(S().alerts, i)
    TTK.ApplyStyle()
end
-- a start that shows what it can do: the execute timer and a "No DW" alert
function TTK.WarriorPreset()
    local s = S()
    local m = s.marks[1]
    m.on, m.pct, m.name, m.color = true, 20, "Execute", { 1, 0.25, 0.25 }
    s.alerts = { { on = true, at = 30, color = { 1, 0.5, 0.1 }, recolor = false, pulse = true, text = "No DW" } }
    TTK.ApplyStyle()
end

------------------------------------------------------------------------
-- bands of the health scale
------------------------------------------------------------------------
local BANDS = {}
do
    local hi = 1
    while hi - STEP >= LOWEST - 1e-9 do
        local lo = hi - STEP
        BANDS[#BANDS + 1] = { lo = lo, hi = (hi >= 1) and 1.01 or hi, start = (lo + hi) / 2 }
        hi = lo
    end
end

------------------------------------------------------------------------
-- curves the game evaluates against the target's health share
------------------------------------------------------------------------
local gateCurve, readyCurve, waitCurve, winCurve, secCurve, minCurve, ttdCurve, markCurve
local ON, OFF

local function NewCurve(colour, step)
    local make = C_CurveUtil and (colour and C_CurveUtil.CreateColorCurve or C_CurveUtil.CreateCurve)
    if type(make) ~= "function" then return nil end
    local ok, c = pcall(make)
    if not ok or not c then return nil end
    if Enum and Enum.LuaCurveType then
        pcall(c.SetType, c, step and Enum.LuaCurveType.Step or Enum.LuaCurveType.Linear)
    end
    return c
end

local function InitCurves()
    gateCurve, readyCurve, winCurve = NewCurve(true, true), NewCurve(true, true), NewCurve(true, true)
    waitCurve = NewCurve(true, true)
    secCurve, ttdCurve, markCurve = NewCurve(false, false), NewCurve(false, false), NewCurve(false, false)
    minCurve = NewCurve(false, true)
    if not (gateCurve and readyCurve and waitCurve and winCurve and secCurve and ttdCurve and markCurve and minCurve
        and CreateColor and type(UnitHealthPercent) == "function") then
        return false
    end
    ON, OFF = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0)
    return true
end

-- the game's answer for the target as the opacity of a frame; false when that failed
local function GameAlpha(frame, curve)
    local ok, colour = pcall(UnitHealthPercent, "target", false, curve)
    if not ok or type(colour) ~= "table" then return false end
    local okA, _, _, _, a = pcall(colour.GetRGBA, colour)
    if not okA then return false end
    return (pcall(frame.SetAlpha, frame, a))
end

-- the game's answer as a number that can only be shown (ok, value)
local function GameNumber(curve)
    return pcall(UnitHealthPercent, "target", false, curve)
end

-- seconds -> health share for start s after T seconds (the inverse of the model)
local function ShareAt(D, T, s) return s * D / (T + D) end

-- Health changes in steps (a hit, a tick). Between two changes the health stands
-- still while the time runs, so "now" would make the estimate climb until the next
-- hit knocks it down: 34, 35, 36, 34 … Instead the estimate is made as of the last
-- health change and counted down in real time from there. After HOLD seconds
-- without a change it climbs again. est.T + est.shift is the real time since the
-- first change.
local est = { T = 0, shift = 0 }
local function Anchor(t, now)
    local T = now - t.t0
    local hit = t.hit
    if not hit or hit - t.t0 < MIN_TIME then
        est.T, est.shift = T, 0
        return T
    end
    local gap = math.max(0, math.floor(now - hit))
    if gap <= HOLD then
        est.T, est.shift = hit - t.t0, gap
    else
        est.T, est.shift = hit - t.t0 + gap - HOLD, HOLD
    end
    return T
end
-- what the bands depend on besides the health: a pass runs only when this changed
local function PassKey(t, now)
    local hit = t.hit
    if not hit or hit - t.t0 < MIN_TIME then return -1, math.floor((now - t.t0) * 2) end
    return hit, math.floor(now - hit)
end

-- the health share where the number shows D seconds, for start s, as of the last change
local function At(D, s) return ShareAt(D + est.shift, est.T, s) end

-- the seconds at which the time curves have a point (every minute mark among them)
local KNOTS = {}
local function BuildKnots()
    for i = #KNOTS, 1, -1 do KNOTS[i] = nil end
    local D = 5
    while D <= S().maxShow do
        KNOTS[#KNOTS + 1] = D
        D = D + (D < 60 and 5 or D < 180 and 10 or 30)
    end
end

------------------------------------------------------------------------
-- alerts: which layers exist, worked out once per settings change
------------------------------------------------------------------------
-- plan.layers: alerts that recolor, pulse or show text, highest first, each with
-- the seconds where the next one takes over (lo). plan.top: the highest one's seconds.
-- plan.marks: health marks that are on, lowest first, each with the share where
-- the next one above takes over (cap)
local plan = { layers = {}, top = nil, marks = {}, pairs = {}, pairOf = {} }

local function BuildPlan()
    local s = S()
    local layers = {}
    for i, a in ipairs(s.alerts) do
        if a.on and (a.recolor or a.pulse or a.text ~= "") then layers[#layers + 1] = { i = i, at = a.at } end
    end
    table.sort(layers, function(x, y) if x.at ~= y.at then return x.at > y.at end return x.i < y.i end)
    local kept = {}
    for n, Ly in ipairs(layers) do
        local nxt = layers[n + 1]
        Ly.lo = nxt and nxt.at or 0
        if Ly.lo < Ly.at then kept[#kept + 1] = Ly end -- two alerts at the same second: the first wins
    end
    -- the waterfall: from the longest alert down, each one keeps what the longer
    -- ones set unless it sets its own. Only alerts the fight is long enough to
    -- reach count (time fought + time left >= the alert's seconds), so the style
    -- depends on the first alert reached (t) and the alert due now (c): pairs t <= c
    local function Waterfall(Ly, t, c)
        local r, g, b = rgb(s.color)
        local pulse, text, tr, tg, tb = false, "", 1, 1, 1
        for k = t, c do
            local a = s.alerts[kept[k].i]
            if a.recolor then r, g, b = rgb(a.color) end
            if a.pulse then pulse = true end
            if a.text ~= "" then text = a.text; tr, tg, tb = rgb(a.color) end
        end
        Ly.r, Ly.g, Ly.b, Ly.pulse, Ly.text, Ly.tr, Ly.tg, Ly.tb = r, g, b, pulse, text, tr, tg, tb
        return Ly
    end
    plan.pairs, plan.pairOf = {}, {}
    for c, Ly in ipairs(kept) do Waterfall(Ly, 1, c) end
    for t = 1, #kept do
        plan.pairOf[t] = {}
        for c = t, #kept do
            plan.pairs[#plan.pairs + 1] = Waterfall({ t = t, c = c }, t, c)
            plan.pairOf[t][c] = #plan.pairs
        end
    end
    plan.layers = kept
    plan.top = kept[1] and kept[1].at or nil
    local marks = {}
    for i, m in ipairs(s.marks) do
        if m.on then marks[#marks + 1] = { i = i, p = m.pct / 100 } end
    end
    table.sort(marks, function(x, y) if x.p ~= y.p then return x.p < y.p end return x.i < y.i end)
    local keptMarks = {}
    for _, m in ipairs(marks) do
        local last = keptMarks[#keptMarks]
        if not last or last.p < m.p then keptMarks[#keptMarks + 1] = m end
    end
    for n, m in ipairs(keptMarks) do
        local up = keptMarks[n + 1]
        m.cap = up and up.p or 1.01
    end
    plan.marks = keptMarks
end

-- the style shown at v seconds left in a fight `length` seconds long (plain
-- numbers: the samples only), or nil for the plain number
local function PlainLayer(v, length)
    local K = plan.layers
    for c, Ly in ipairs(K) do
        if v <= Ly.at and v > Ly.lo then
            for t = 1, c do
                if K[t].at <= length then return plan.pairs[plan.pairOf[t][c]] end
            end
            return nil
        end
    end
end
-- the mark the target is heading for at health share h, or nil below the lowest
local function PlainMark(h)
    for _, m in ipairs(plan.marks) do
        if h > m.p and h <= m.cap then return m end
    end
end

------------------------------------------------------------------------
-- fonts
------------------------------------------------------------------------
local function FontFile()
    local s = S()
    if s.font and s.font ~= "" then
        local p = Theme.FontPath and Theme.FontPath(s.font)
        if p then return p end
    end
    return Theme.Font(true)
end
local function Flags()
    local o = Theme.TextOutline(S().outline, "OUTLINE")
    return (o == "OUTLINE" or o == "THICKOUTLINE") and o or "", o == "SHADOW"
end

local WAIT_ALPHA = 0.45 -- the placeholder while there is no estimate: the number's shape, faint
local function WaitText() return S().format == "sec" and "--" or "-:--" end

local function StyleText(fs, size, r, g, b)
    local s = S()
    size = size or s.size
    local file = FontFile()
    local flags, shadow = Flags()
    if fs.fontFile ~= file or fs.fontSize ~= size or fs.fontFlags ~= flags then -- often unchanged
        Theme.SetFont(fs, file, size, flags, true)
        fs.fontFile, fs.fontSize, fs.fontFlags = file, size, flags
    end
    if not r then r, g, b = rgb(s.color) end
    fs:SetTextColor(r, g, b, 1)
    if shadow then
        local d = math.max(1, math.floor(size / 14 + 0.5))
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(d, -d)
    else
        fs:SetShadowOffset(0, 0)
    end
end
TTK.StyleText = StyleText

local GLOW_MIX = 0.6 -- how far the glow copy is lightened toward a warm white
local function GlowColor(r, g, b)
    return r + (1 - r) * GLOW_MIX, g + (0.94 - g) * GLOW_MIX, b + (0.82 - b) * GLOW_MIX
end
TTK.GlowColor = GlowColor
local function StyleGlow(fs, r, g, b)
    StyleText(fs, nil, GlowColor(r, g, b))
    fs:SetShadowOffset(0, 0)
end
local function LabelSize() local s = S(); return math.max(9, math.floor(s.size * s.labelScale + 0.5)) end
local function MarkSize() local s = S(); return math.max(8, math.floor(s.size * s.markScale + 0.5)) end
TTK.LabelSize, TTK.MarkSize = LabelSize, MarkSize

------------------------------------------------------------------------
-- the sample (plain numbers): what shows at v seconds left of a test fight
-- `length` seconds long that loses health evenly – the page's preview and the
-- sample on screen share it
------------------------------------------------------------------------
function TTK.SampleState(v, length)
    local s = S()
    local secs = math.floor(math.max(0, v))
    local text = s.format == "sec" and ("%d"):format(secs) or ("%d:%02d"):format(math.floor(secs / 60), secs % 60)
    local st = { text = text }
    st.r, st.g, st.b = rgb(s.color)
    local Ly = PlainLayer(v, length)
    if Ly then
        st.r, st.g, st.b, st.pulse = Ly.r, Ly.g, Ly.b, Ly.pulse
        if Ly.text ~= "" then st.label, st.lr, st.lg, st.lb = Ly.text, Ly.tr, Ly.tg, Ly.tb end
    end
    local h = v / math.max(1, length)
    local m = PlainMark(h)
    if m then
        local mk = s.marks[m.i]
        st.mark, st.mr, st.mg, st.mb = mk.name, rgb(mk.color)
        st.markTime = ("%ds"):format(math.floor((h - m.p) * length))
    end
    return st
end
function TTK.Plan() return plan end

------------------------------------------------------------------------
-- the frame on screen
------------------------------------------------------------------------
-- tracks[n].gates[k]: one frame per band and remembered target; the game makes
-- the band the target was in at its first change visible. bands[k]: what is shown
-- for band k (number, alert layers), one set for all targets, moved into the
-- current target's gates
local anchor, holder, content, measure, marksFrame
local sample, sampleBg, sampleLabel, samplePulse, sampleGlow, sampleMarkName, sampleMarkTime
local pending
local markNames = {}
local tracks, bands = {}, {}
local cur          -- the current target's track
local broken       -- the game did not answer as expected: shown once
local noCurves     -- the client lacks the curve API
local previewUntil, previewFrom
local sweep = { on = false, next = 1, track = nil, t0 = nil, left = 0, keyA = nil, keyB = nil, spread = PASS }
local events       -- the frame with the target's events (registered while on)

local function Broken()
    if broken then return end
    broken = true
    ns.Print(L.QOL_TTK_BROKEN)
end

-- the pulse: a lighter copy of the number fades in over it and out again, for as
-- long as the alert is due; the number keeps its opacity and size (crisp)
local function NewPulse(frame)
    frame:SetAlpha(0)
    if type(frame.CreateAnimationGroup) ~= "function" then return nil end
    local ok, ag = pcall(frame.CreateAnimationGroup, frame)
    if not ok or not ag then return nil end
    ns.Loop(ag, "BOUNCE", "TTK.lua: alert pulse")
    local okA, a = pcall(ag.CreateAnimation, ag, "Alpha")
    if okA and a then
        pcall(a.SetFromAlpha, a, 0)
        pcall(a.SetToAlpha, a, 0.85)
        pcall(a.SetDuration, a, PULSE)
        pcall(a.SetSmoothing, a, "IN_OUT")
    end
    return ag
end
local function Pulse(ag, on)
    if not ag then return end
    local playing = ag:IsPlaying()
    if on and not playing then ag:Play() elseif not on and playing then ag:Stop() end
end

-- the alert text sits above the number, the mark line under it
local function NewLabel(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("BOTTOM", parent, "TOP", 0, 2)
    return fs
end
local function NewMarkName(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("TOPRIGHT", parent, "BOTTOM", -3, -2)
    return fs
end
local function NewMarkTime(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("TOPLEFT", parent, "BOTTOM", 3, -2)
    return fs
end

-- a band: the number (ready) and, exactly where it is hidden, the placeholder (wait)
local function NewBand()
    local c = { layers = {} }
    local h = CreateFrame("Frame", nil, content)
    h:SetAllPoints(content)
    c.holder = h
    local w = CreateFrame("Frame", nil, h)
    w:SetAllPoints(h)
    c.wait = w
    c.waitText = w:CreateFontString(nil, "OVERLAY")
    c.waitText:SetPoint("CENTER")
    local r = CreateFrame("Frame", nil, h)
    r:SetAllPoints(h)
    r:SetAlpha(0)
    c.ready = r
    c.bg = r:CreateTexture(nil, "BACKGROUND")
    c.bg:SetAllPoints(r)
    c.base = CreateFrame("Frame", nil, r)
    c.base:SetAllPoints(r)
    c.baseText = c.base:CreateFontString(nil, "OVERLAY")
    c.baseText:SetPoint("CENTER")
    c.markFrame = CreateFrame("Frame", nil, r)
    c.markFrame:SetAllPoints(r)
    c.markFrame:SetAlpha(0)
    c.markTime = NewMarkTime(c.markFrame)
    return c
end

-- a layer in a band: one per pair in plan.pairs (made the first time it is needed)
local function AlertLayers(c, i)
    if c.layers[i] then return end
    local r = c.ready
    local f = CreateFrame("Frame", nil, r)
    f:SetAllPoints(r)
    f:SetAlpha(0)
    local fs = f:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("CENTER")
    local p = CreateFrame("Frame", nil, f)
    p:SetAllPoints(f)
    local glow = p:CreateFontString(nil, "OVERLAY")
    glow:SetPoint("CENTER")
    c.layers[i] = { frame = f, pulse = p, anim = NewPulse(p), text = fs, glow = glow, label = NewLabel(f) }
end

local function Levels(c)
    local lv = c.ready:GetFrameLevel() or 0
    c.base:SetFrameLevel(lv + 2)
    for i = 1, #c.layers do c.layers[i].frame:SetFrameLevel(lv + 2) end
    c.markFrame:SetFrameLevel(lv + 2)
end

local function StyleBand(c)
    local s = S()
    local r0, g0, b0 = rgb(s.color)
    c.bg:SetColorTexture(0, 0, 0, s.bgAlpha)
    c.bg:SetShown(s.background)
    StyleText(c.baseText)
    for p = 1, #plan.pairs do AlertLayers(c, p) end
    Levels(c)
    for p = #plan.pairs + 1, #c.layers do
        c.layers[p].frame:SetAlpha(0)
        Pulse(c.layers[p].anim, false)
    end
    for p, P in ipairs(plan.pairs) do
        local lay = c.layers[p]
        StyleText(lay.text, nil, P.r, P.g, P.b)
        StyleGlow(lay.glow, P.r, P.g, P.b)
        StyleText(lay.label, LabelSize(), P.tr, P.tg, P.tb)
        lay.label:SetText(P.text)
        Pulse(lay.anim, P.pulse)
        lay.frame:SetAlpha(0)
    end
    c.base:SetAlpha(1)
    StyleText(c.waitText)
    c.waitText:SetTextColor(r0, g0, b0, WAIT_ALPHA)
    c.waitText:SetText(WaitText())
    StyleText(c.markTime, MarkSize(), 0.9, 0.9, 0.9)
    c.markFrame:SetAlpha(0)
end

local function StyleMarks()
    for i, m in ipairs(S().marks) do
        StyleText(markNames[i].text, MarkSize(), rgb(m.color))
        markNames[i].text:SetText(m.name)
        markNames[i].frame:SetAlpha(0)
    end
end

local function NewTrack()
    local t = { gates = {}, used = 0 }
    for k = 1, #BANDS do
        local g = CreateFrame("Frame", nil, content)
        g:SetAllPoints(content)
        g:SetAlpha(0)
        t.gates[k] = g
    end
    return t
end

local function Reset(t)
    t.t0, t.last, t.first, t.midFight, t.hit = nil, nil, nil, nil, nil
    for k = 1, #BANDS do t.gates[k]:SetAlpha(0) end
end

-- move what is shown into this target's gates, hidden until the next update fills it
local function Attach(t)
    for k, c in ipairs(bands) do
        c.ready:SetAlpha(0)
        c.wait:SetAlpha(1)
        c.holder:SetParent(t.gates[k])
        Levels(c)
    end
end

local function SampleText() return S().format == "sec" and "817" or "13:37" end

-- size of the frame: the widest text it can show, plus a margin
local function SizeAnchor()
    local s = S()
    StyleText(measure)
    measure:SetText(s.format == "sec" and "888" or "88:88")
    local w = measure:GetStringWidth() or (s.size * 3)
    local h = measure:GetStringHeight() or s.size
    w, h = math.floor(w + s.size * 0.6 + 0.5), math.floor(h + s.size * 0.35 + 0.5)
    anchor:SetSize(w, h)
    if holder then holder:SetSize(w, h) end
end

------------------------------------------------------------------------
-- when it shows
------------------------------------------------------------------------
local STRONG = { elite = true, rareelite = true, rare = true, worldboss = true }

local function Hostile()
    return Bool(UnitExists, "target") == true and Bool(UnitCanAttack, "player", "target") == true
        and Bool(UnitIsDeadOrGhost, "target") ~= true
end

local function WantedTarget()
    if not S().eliteOnly then return true end
    if STRONG[Plain(UnitClassification, "target") or ""] then return true end
    return Plain(UnitLevel, "target") == -1
end

-- the "Show in" settings for where the player is now
function TTK.AllowedHere()
    local s = S()
    if not s.enabled then return false end
    if s.groupOnly and Bool(IsInGroup) ~= true then return false end
    local inInstance, kind = Plain(IsInInstance)
    if inInstance ~= true or kind == nil or kind == "none" then return s.openWorld end
    if kind == "raid" then return s.raids end
    if kind == "pvp" or kind == "arena" then return s.pvp end
    return s.dungeons -- party, scenario and anything else instanced
end

------------------------------------------------------------------------
-- following the target
------------------------------------------------------------------------
local useCount = 0
local function TargetChanged()
    local had = cur
    cur = nil
    sweep.on = false
    if not anchor then return end
    if had then
        for _, c in ipairs(bands) do
            c.ready:SetAlpha(0)
            c.wait:SetAlpha(1)
        end
    end
    if #tracks == 0 or not Hostile() then return end
    local guid = Plain(UnitGUID, "target")
    if type(guid) ~= "string" then guid = nil end
    local oldest
    for _, t in ipairs(tracks) do
        if guid and t.guid == guid then cur = t; break end
        if not oldest or t.used < oldest.used then oldest = t end
    end
    if not cur then
        cur = oldest
        Reset(cur)
        cur.guid = guid
        -- already fighting when you picked it: its opener (the tank alone) is over
        cur.midFight = Bool(UnitAffectingCombat, "target") == true
    end
    useCount = useCount + 1
    cur.used = useCount
    Attach(cur)
end

-- the target's health changed: the first change starts the count
-- health: true for UNIT_HEALTH, false for UNIT_COMBAT (also misses and dodges)
local wanted = false -- set by Refresh: the number may show here, for this target
local function HealthChanged(health)
    if broken or noCurves or not cur then return end
    local now = GetTime()
    if cur.t0 then -- counting already: only the times (the cheap, common case in a long fight)
        cur.last = now
        if health then cur.hit = now end
        return
    end
    if not wanted or not Hostile() then return end
    cur.last = now
    if health then cur.hit = now end
    cur.first = cur.first or now
    -- in a group, a pull you saw start: leave out its opener (often the tank alone)
    if not cur.midFight and Bool(IsInGroup) == true and now - cur.first < OPENER then return end
    for k, b in ipairs(BANDS) do
        gateCurve:ClearPoints()
        gateCurve:AddPoint(0, OFF)
        gateCurve:AddPoint(b.lo, ON)
        if b.hi <= 1 then gateCurve:AddPoint(b.hi, OFF) end
        if not GameAlpha(cur.gates[k], gateCurve) then
            Reset(cur)
            Broken()
            return
        end
    end
    cur.t0 = now
end

------------------------------------------------------------------------
-- the number
------------------------------------------------------------------------
-- "Execute 12s": seconds until the target reaches the next mark, one straight
-- piece per mark. Heading for mark p from start s after T seconds, at health h:
-- T * (h - p) / (s - h) seconds
local function MarkTime(c, s, T)
    local ms = plan.marks
    local Ta, sh = est.T, est.shift
    markCurve:ClearPoints()
    markCurve:AddPoint(0, 0)
    local lastX = 0
    for _, m in ipairs(ms) do
        local p = m.p
        if p >= s then break end
        if p > lastX then
            markCurve:AddPoint(p, 0)
            lastX = p
        end
        local topH = math.min(m.cap, s)
        if sh > 0 then
            local h0 = (sh * s + Ta * p) / (Ta + sh) -- counted down to 0 here
            if h0 > lastX and h0 < topH - 2 * EPS then
                markCurve:AddPoint(h0, 0)
                lastX = h0
            end
        end
        for _, D in ipairs(KNOTS) do
            local h = ((D + sh) * s + Ta * p) / (Ta + D + sh)
            if h >= topH - 2 * EPS then break end
            markCurve:AddPoint(h, D)
            lastX = h
        end
        if m.cap < s then
            local x = m.cap - math.min(EPS, (m.cap - lastX) / 4)
            if x > lastX then
                markCurve:AddPoint(x, math.max(0, math.min(Ta * (m.cap - p) / (s - m.cap) - sh, 3600)))
                lastX = x
            end
        end
    end
    local ok, v = GameNumber(markCurve)
    if not ok then return false end
    local okT, txt = pcall(string.format, "%ds", v)
    if not okT then return false end
    c.markTime:SetText(txt)
    -- hidden below the lowest mark, and in each mark's last MARK_HIDE seconds (the
    -- name switches the moment a mark is crossed, the time only at the next pass)
    winCurve:ClearPoints()
    winCurve:AddPoint(0, OFF)
    for _, m in ipairs(ms) do
        local p = m.p
        if p >= s then break end
        winCurve:AddPoint(p > ms[1].p and p - EPS or p, OFF)
        local on = ((MARK_HIDE + sh) * s + Ta * p) / (Ta + MARK_HIDE + sh)
        if on < math.min(m.cap, s) then winCurve:AddPoint(on, ON) end
    end
    return GameAlpha(c.markFrame, winCurve)
end

-- visible while lo < health share <= hi: exact, the same for every band
local function HealthWindow(frame, lo, hi)
    winCurve:ClearPoints()
    if lo > 0 then
        winCurve:AddPoint(0, OFF)
        winCurve:AddPoint(lo, ON)
    else
        winCurve:AddPoint(0, ON)
    end
    if hi and hi <= 1 then winCurve:AddPoint(hi, OFF) end
    return GameAlpha(frame, winCurve)
end

local function UpdateMarks()
    for _, m in ipairs(plan.marks) do
        if not HealthWindow(markNames[m.i].frame, m.p, m.cap) then return false end
    end
    return true
end

local minuteMarks = {} -- health shares of the minute marks in the current band (reused)

-- visible while lo < seconds left <= hi (lo 0: down to the end; hi nil: no upper end)
local function Window(frame, lo, hi, T, s)
    winCurve:ClearPoints()
    if lo > 0 then
        winCurve:AddPoint(0, OFF)
        winCurve:AddPoint(At(lo, s), ON)
    else
        winCurve:AddPoint(0, ON)
    end
    if hi then winCurve:AddPoint(At(hi, s), OFF) end
    return GameAlpha(frame, winCurve)
end

-- like Window, for several ranges: wins[1..n] = { lo, hi }, ascending and apart
local MIN_WIN = 0.05
local baseWins = {}
local function Windows(frame, wins, n, T, s)
    winCurve:ClearPoints()
    if wins[1][1] > 0 then winCurve:AddPoint(0, OFF) end
    for i = 1, n do
        local lo, hi = wins[i][1], wins[i][2]
        winCurve:AddPoint(lo > 0 and At(lo, s) or 0, ON)
        if hi then winCurve:AddPoint(At(hi, s), OFF) end
    end
    return GameAlpha(frame, winCurve)
end

local function UpdateBand(k, T)
    local c = bands[k]
    local s = BANDS[k].start
    local st = S()
    -- shown once enough health is gone, and while no more than maxShow seconds are left
    local top = math.min(s - MIN_LOSS, At(st.maxShow, s))
    if top <= 0 then
        c.ready:SetAlpha(0)
        c.wait:SetAlpha(1)
        return true
    end
    local nMarks = 0
    local text
    if st.format == "sec" then
        ttdCurve:ClearPoints()
        ttdCurve:AddPoint(0, 0)
        if est.shift > 0 then ttdCurve:AddPoint(At(0, s), 0) end
        for _, D in ipairs(KNOTS) do
            local h = At(D, s)
            ttdCurve:AddPoint(h, D)
            if h >= top then break end
        end
        local okV, v = GameNumber(ttdCurve)
        if not okV then return false end
        local ok, txt = pcall(string.format, "%d", v)
        if not ok then return false end
        text = txt
    else
        -- minutes: a step at each minute mark. Seconds within the minute: rise to
        -- 59.99, then fall to 0 at the mark over a sliver (the number is hidden there)
        secCurve:ClearPoints()
        secCurve:AddPoint(0, 0)
        if est.shift > 0 then secCurve:AddPoint(At(0, s), 0) end
        minCurve:ClearPoints()
        minCurve:AddPoint(0, 0)
        local prev = 0
        for _, D in ipairs(KNOTS) do
            local h = At(D, s)
            if D % 60 == 0 then
                local eps = math.min(EPS, (h - prev) / 4)
                secCurve:AddPoint(h - eps, 59.99)
                secCurve:AddPoint(h, 0)
                minCurve:AddPoint(h, D / 60)
                if h < top then
                    nMarks = nMarks + 1
                    minuteMarks[nMarks] = h - eps
                    nMarks = nMarks + 1
                    minuteMarks[nMarks] = h
                end
            else
                secCurve:AddPoint(h, D % 60)
            end
            prev = h
            if h >= top then break end
        end
        local okM, m = GameNumber(minCurve)
        local okS, sec = GameNumber(secCurve)
        if not (okM and okS) then return false end
        local ok, txt = pcall(string.format, "%d:%02d", m, sec)
        if not ok then return false end
        text = txt
    end
    c.baseText:SetText(text)
    readyCurve:ClearPoints()
    readyCurve:AddPoint(0, ON)
    for i = 1, nMarks, 2 do
        readyCurve:AddPoint(minuteMarks[i], OFF)
        readyCurve:AddPoint(minuteMarks[i + 1], ON)
    end
    readyCurve:AddPoint(top, OFF)
    if not GameAlpha(c.ready, readyCurve) then return false end
    -- the placeholder: above top, where the number is hidden
    waitCurve:ClearPoints()
    waitCurve:AddPoint(0, OFF)
    waitCurve:AddPoint(top, ON)
    if not GameAlpha(c.wait, waitCurve) then return false end
    -- alerts. At D seconds left the fight is T + D long. The alert due is c; the
    -- first alert reached is t, the longest one with at_t <= T + D
    if plan.top then
        local K = plan.layers
        local nb = 0
        for ci = #K, 1, -1 do
            local lo, hi = K[ci].lo, K[ci].at - T
            if hi > lo + MIN_WIN then
                nb = nb + 1
                baseWins[nb] = baseWins[nb] or {}
                baseWins[nb][1], baseWins[nb][2] = lo, hi
            end
        end
        nb = nb + 1
        baseWins[nb] = baseWins[nb] or {}
        baseWins[nb][1], baseWins[nb][2] = plan.top, nil
        if not Windows(c.base, baseWins, nb, T, s) then return false end
        for p, P in ipairs(plan.pairs) do
            local layer = c.layers[p]
            local lo = math.max(K[P.c].lo, K[P.t].at - T)
            local hi = K[P.c].at
            if P.t > 1 then hi = math.min(hi, K[P.t - 1].at - T) end
            if hi > lo + MIN_WIN and hi > MIN_WIN then
                layer.text:SetText(text)
                if P.pulse then layer.glow:SetText(text) end
                if not Window(layer.frame, lo, hi, T, s) then return false end
            else
                layer.frame:SetAlpha(0)
            end
        end
    end
    if plan.marks[1] then
        if not MarkTime(c, s, T) then return false end
    end
    return true
end

-- the sample countdown: plain numbers, the addon picks colour, text and pulse itself
local function ShowSample(now)
    local v = math.max(previewUntil - now, 0)
    local st = TTK.SampleState(v, previewFrom)
    sample:SetText(st.text)
    sample:SetTextColor(st.r, st.g, st.b, 1)
    if st.label then
        StyleText(sampleLabel, LabelSize(), st.lr, st.lg, st.lb)
        sampleLabel:SetText(st.label)
        sampleLabel:Show()
    else
        sampleLabel:Hide()
    end
    if st.pulse then
        sampleGlow:SetText(st.text)
        sampleGlow:SetTextColor(GlowColor(st.r, st.g, st.b))
    end
    Pulse(samplePulse, st.pulse == true)
    if st.mark then
        StyleText(sampleMarkName, MarkSize(), st.mr, st.mg, st.mb)
        sampleMarkName:SetText(st.mark)
        StyleText(sampleMarkTime, MarkSize(), 0.9, 0.9, 0.9)
        sampleMarkTime:SetText(st.markTime)
        sampleMarkName:Show()
        sampleMarkTime:Show()
    end
end

function TTK.Refresh()
    if not anchor then return end
    local now = GetTime()
    local s = S()
    -- sample content (the page's "Preview", unlock mode with previews): a countdown that starts again
    local sampling = Q.Sample("ttk")
    if sampling and (not previewUntil or now >= previewUntil) then
        previewFrom = s.testSeconds
        previewUntil = now + previewFrom
    elseif not sampling then
        previewUntil = nil
    end
    if not previewUntil then Pulse(samplePulse, false) end
    local sweeping = sweep.on
    sweep.on = false -- back on below, only when the number is to be worked out
    sampleLabel:Hide()
    sampleMarkName:Hide()
    sampleMarkTime:Hide()
    if previewUntil then
        content:Hide()
        marksFrame:Hide()
        pending:Hide()
        sample:Show()
        sampleBg:SetColorTexture(0, 0, 0, s.bgAlpha)
        sampleBg:SetShown(s.background)
        ShowSample(now)
        anchor:Show()
        return
    end
    sample:Hide()
    sampleBg:Hide()
    pending:Hide()
    wanted = false
    if broken or noCurves or not TTK.AllowedHere() or not cur or not Hostile() or not WantedTarget() then
        anchor:Hide()
        return
    end
    wanted = true
    -- out of combat and quiet for a while (evaded, reset): start over at the next change
    local fighting = Bool(UnitAffectingCombat, "target")
    if fighting == false and now - (cur.last or 0) > EVADE then
        if cur.t0 or cur.first or cur.last then Reset(cur) end
        anchor:Hide()
        return
    end
    if not cur.t0 then
        -- being fought, no estimate yet: the placeholder, and the phase timer names (exact from the start)
        content:Hide()
        if fighting ~= true then
            anchor:Hide()
            return
        end
        if not UpdateMarks() then
            Broken()
            anchor:Hide()
            return
        end
        marksFrame:Show()
        pending:Show()
        anchor:Show()
        return
    end
    if not UpdateMarks() then
        Broken()
        anchor:Hide()
        return
    end
    marksFrame:Show()
    anchor:Show()
    local T = now - cur.t0
    if T < MIN_TIME then
        content:Hide()
        pending:Show()
        return
    end
    if not (sweeping and sweep.track == cur and sweep.t0 == cur.t0) then
        -- a new fight or target: each band shows once it has been worked out for it
        for _, c in ipairs(bands) do
            c.ready:SetAlpha(0)
            c.wait:SetAlpha(1)
        end
        sweep.track, sweep.t0, sweep.next = cur, cur.t0, 1
        sweep.left, sweep.spread = #BANDS, FIRST_PASS
        sweep.keyA, sweep.keyB = PassKey(cur, now)
    end
    sweep.on = true
    content:Show()
end

-- this frame's share of the current pass; a new pass only when something changed.
-- false when the game did not answer
local function Sweep(dt)
    if not (cur and cur == sweep.track and cur.t0 == sweep.t0) then return true end
    local now = GetTime()
    if sweep.left <= 0 then
        local a, b = PassKey(cur, now)
        if a == sweep.keyA and b == sweep.keyB then return true end
        sweep.keyA, sweep.keyB, sweep.left, sweep.spread = a, b, #BANDS, PASS
    end
    local T = Anchor(cur, now)
    sweep.budget = (sweep.budget or 0) + #BANDS * dt / sweep.spread
    local n = math.min(sweep.left, math.floor(sweep.budget), MAX_BANDS)
    sweep.budget = sweep.budget - n
    if sweep.left - n <= 0 then sweep.budget = 0 end
    sweep.left = sweep.left - n
    for _ = 1, n do
        local k = sweep.next
        if not UpdateBand(k, T) then return false end
        local layers = bands[k].layers
        for p, P in ipairs(plan.pairs) do
            if P.pulse then Pulse(layers[p].anim, true) end
        end
        sweep.next = k % #BANDS + 1
    end
    return true
end

function TTK.ApplyStyle()
    BuildPlan() -- (also without the display: the page's preview reads it)
    if not anchor then return end
    local s = S()
    sweep.left, sweep.keyA = 0, nil -- settings changed: every band again, at once
    for _, c in ipairs(bands) do StyleBand(c) end
    StyleMarks()
    StyleText(sample)
    StyleText(pending)
    local r, g, b = rgb(s.color)
    pending:SetTextColor(r, g, b, WAIT_ALPHA)
    pending:SetText(WaitText())
    StyleGlow(sampleGlow, r, g, b)
    sample:SetText(SampleText())
    SizeAnchor()
    BuildKnots()
    TTK.Refresh()
end

local function CreateDisplay()
    anchor = CreateFrame("Frame", "LiebeGruesseTTK", UIParent)
    anchor:SetFrameStrata("MEDIUM")
    anchor:SetSize(80, 30)
    anchor:EnableMouse(false)
    content = CreateFrame("Frame", nil, anchor)
    content:SetAllPoints(anchor)
    sampleBg = anchor:CreateTexture(nil, "BACKGROUND")
    sampleBg:SetAllPoints(anchor)
    local sp = CreateFrame("Frame", nil, anchor)
    sp:SetAllPoints(anchor)
    sample = sp:CreateFontString(nil, "OVERLAY")
    sample:SetPoint("CENTER")
    sampleLabel = NewLabel(sp)
    local sg = CreateFrame("Frame", nil, sp)
    sg:SetAllPoints(sp)
    samplePulse = NewPulse(sg)
    sampleGlow = sg:CreateFontString(nil, "OVERLAY")
    sampleGlow:SetPoint("CENTER")
    sampleMarkName, sampleMarkTime = NewMarkName(anchor), NewMarkTime(anchor)
    pending = anchor:CreateFontString(nil, "OVERLAY")
    pending:SetPoint("CENTER")
    pending:Hide()
    marksFrame = CreateFrame("Frame", nil, anchor)
    marksFrame:SetAllPoints(anchor)
    for i = 1, MARKS do
        local f = CreateFrame("Frame", nil, marksFrame)
        f:SetAllPoints(marksFrame)
        f:SetAlpha(0)
        markNames[i] = { frame = f, text = NewMarkName(f) }
    end
    measure = anchor:CreateFontString(nil, "OVERLAY")
    measure:Hide()
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("qolTTK", anchor) else anchor:SetPoint("CENTER", 0, 160) end
    TTK.ApplyStyle()
    anchor:Hide()

    -- the update runs on its own frame, which stays shown while the number is hidden
    local elapsed = 0
    local ticker = CreateFrame("Frame", nil, UIParent)
    ns.OnUpdate(ticker, "TTK.lua: update", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= TICK then
            elapsed = 0
            TTK.Refresh()
        end
        if sweep.on and not Sweep(dt) then
            sweep.on = false
            Broken()
            anchor:Hide()
        end
    end)
    TTK.ticker = ticker
end

-- the bands and remembered targets (most of the frames): only once it is switched on
local function BuildBands()
    if #tracks > 0 then return end
    for i = 1, SLOTS do tracks[i] = NewTrack() end
    for k = 1, #BANDS do bands[k] = NewBand() end
    Attach(tracks[1])
end

-- the target's events only while it is on (UNIT_HEALTH fires often)
local function Listen(on)
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", ns.Timed("event", "TTK.lua: target", function(_, event, unit)
            if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
                TargetChanged()
                TTK.Refresh()
            elseif unit == "target" then
                HealthChanged(event == "UNIT_HEALTH")
            end
        end))
    end
    if on == events.on then return end
    events.on = on
    if on then
        events:RegisterEvent("PLAYER_TARGET_CHANGED")
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        for _, e in ipairs({ "UNIT_HEALTH", "UNIT_COMBAT" }) do
            if not pcall(events.RegisterUnitEvent, events, e, "target") then pcall(events.RegisterEvent, events, e) end
        end
    else
        events:UnregisterAllEvents()
    end
end

-- builds the display when it is first needed (on, or a sample), follows on / off
function TTK.Update()
    local s = S()
    local need = s.enabled or Q.Sample("ttk")
    if need and not anchor then CreateDisplay() end
    if s.enabled and not noCurves and anchor then BuildBands() end
    Listen(s.enabled and not noCurves)
    if not anchor then return end
    TTK.ticker:SetShown(need and true or false)
    if not s.enabled then
        cur = nil
        sweep.on = false
    elseif not cur then
        TargetChanged()
    end
    TTK.ApplyStyle()
    if not need then anchor:Hide() end
end

-- the page's preview reads this: true when the client cannot work out the number
function TTK.Unsupported() return noCurves == true end

-- for the offline tests
TTK.test = {
    bands = bands, tracks = tracks, markNames = markNames, plan = plan,
    Current = function() return cur end, Anchor = function() return anchor end,
    Events = function() return events end, Sample = function() return sample, sampleLabel end,
    IsBroken = function() return broken end,
}

ns.On("LG_MOVERS", function() TTK.Update() end)
ns.On("LG_QOL", function(_, key) if key == "ttk" then TTK.Update() end end)
Theme.OnApply(function() if anchor then TTK.ApplyStyle() end end)

ns.On("LG_READY", function()
    local s = S()
    noCurves = not InitCurves()
    BuildPlan()
    holder = ns.Movers.Anchor("qolTTK", L.QOL_TTK_MOVER, { "CENTER", "CENTER", 0, 160 }, 90, 34, nil,
        { icon = "timer", scalable = true, settings = function() ns.Window.ShowSettings("qol", L.QOL_TTK) end,
          preview = function(kit)
              kit:Rect(kit.w * 0.18, kit.h * 0.2, kit.w * 0.64, kit.h * 0.6, "text", 0.5)
          end })
    if s.enabled then TTK.Update() end
end)
