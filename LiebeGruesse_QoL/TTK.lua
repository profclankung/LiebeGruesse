-- Time to kill: how long until your target dies, as one number on screen.
--
-- The clock starts when you enter combat with the target, or when you pick it in
-- combat. The model is the average damage since then:
--   seconds left = T * h / (start - h)
-- T = seconds since the clock started, h = health share now, start = health share
-- at the start: what could be read, else 100 %. For a target picked in a running
-- fight that is a guess, so its number gets a "~" in front (or is hidden).
--
-- On Forever the target's health is mostly a "secret value": an addon may show it
-- but may not compare it or calculate with it. Then the addon hands the game a
-- curve (health share -> seconds left), the game evaluates it and returns a value
-- that can only be displayed. Alerts work the same way: "30 s or less left" is a
-- health share, so the game switches the alert's layers on; the addon never learns
-- when an alert fires. Phase timers ("Execute 12s") are health marks, exact.
-- Where the health can be read, the damage of the last seconds counts too.
--
-- The frames are made only once the element is switched on or shown as a sample.
-- Movable ("Move elements").
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local TTK = {}
ns.QoLTTK = TTK

local TICK = 0.2        -- seconds between checks of the target (cheap: a handful of calls)
local MARK_HIDE = 2     -- a phase timer's time is hidden in its last seconds (see MarkTime)
local SLOTS = 32        -- targets remembered at once (switching back keeps the estimate)
local EPS = 1e-5        -- width of the step at each minute mark (health share)
local PULSE = 0.8       -- seconds for the glow to rise (and as long to fade) when an alert pulses
local MAX_ALERTS = 6
local MARKS = 3         -- health marks (execute, boss phases)
local HOLD = 1.5        -- seconds after a health change that the number counts down from it (see Anchor)
local WINDOW = 8        -- readable health: the last seconds that count as "recent damage"
local RECENT = 0.55     -- ... and their weight against the whole fight
local SMOOTH = 2.5      -- ... and the seconds a change of the damage takes to come through
local SAMPLES = 48      -- ... and the readings kept at most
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
    maxShow = 1200,     -- seconds: hidden while more than this is left
    delay = 2,          -- seconds of fighting before the first number
    skipLate = false,   -- no number for a target picked in a running fight (start unknown)
    prefix = false,     -- "TTK" in front of the number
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
    -- settings from before the 20 minute limit: the old default goes up with it
    if s.model ~= 2 then
        s.model = 2
        if s.maxShow == 600 then s.maxShow = 1200 end
    end
    s.maxShow = math.max(10, math.min(1200, math.floor((tonumber(s.maxShow) or 1200) + 0.5)))
    s.delay = math.max(1, math.min(10, tonumber(s.delay) or 2))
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
-- curves the game evaluates against the target's health share
------------------------------------------------------------------------
local readyCurve, waitCurve, winCurve, secCurve, minCurve, ttdCurve, markCurve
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
    readyCurve, winCurve = NewCurve(true, true), NewCurve(true, true)
    waitCurve = NewCurve(true, true)
    secCurve, ttdCurve, markCurve = NewCurve(false, false), NewCurve(false, false), NewCurve(false, false)
    minCurve = NewCurve(false, true)
    if not (readyCurve and waitCurve and winCurve and secCurve and ttdCurve and markCurve and minCurve
        and CreateColor and type(UnitHealthPercent) == "function") then
        return false
    end
    ON, OFF = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0)
    return true
end

-- the game's answer for the target as the opacity of a frame; false when that failed
local function GameAlpha(frame, curve)
    local ok, colour = pcall(UnitHealthPercent, "target", true, curve)
    if not ok or type(colour) ~= "table" then return false end
    local okA, _, _, _, a = pcall(colour.GetRGBA, colour)
    if not okA then return false end
    return (pcall(frame.SetAlpha, frame, a))
end

-- the game's answer as a number that can only be shown (ok, value)
local function GameNumber(curve)
    return pcall(UnitHealthPercent, "target", true, curve)
end

-- seconds -> health share for start s after T seconds (the inverse of the model)
local function ShareAt(D, T, s) return s * D / (T + D) end

-- Health changes in steps (a hit, a tick). Between two changes the health stands
-- still while the time runs, so "now" would make the estimate climb until the next
-- hit knocks it down: 34, 35, 36, 34 … Instead the estimate is made as of the last
-- health change and counted down in real time from there. After HOLD seconds
-- without a change it climbs again. est.T + est.shift is the time fought.
local est = { T = 0, shift = 0 }
local function Anchor(t, now)
    local e = now - t.t0
    local gap = t.hit and math.min(HOLD, math.max(0, now - t.hit), e * 0.5) or 0
    if gap < 0.001 then gap = 0 end
    est.T, est.shift = e - gap, gap
    return e
end
-- the number moves once a second, in step with the first one (e: seconds fought)
local function NextSecond(e)
    local d = S().delay
    return math.max(e + 0.78, d + math.floor(e - d + 0.04) + 0.96)
end

-- the health share where the number shows D seconds, for start s, as of the last change
local function At(D, s) return ShareAt(D + est.shift, est.T, s) end

-- the seconds at which the time curves have a point (every minute mark among them)
local KNOTS = {}
local function BuildKnots()
    for i = #KNOTS, 1, -1 do KNOTS[i] = nil end
    local D, top = 1, S().maxShow
    while D < top do
        KNOTS[#KNOTS + 1] = D
        D = D + (D < 60 and 1 or D < 180 and 5 or D < 600 and 10 or 30)
    end
    KNOTS[#KNOTS + 1] = top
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
local function Prefix() return S().prefix and L.QOL_TTK_SHORT .. "  " or "" end
-- h, rate: the health share and the share lost a second (left out: an even fight)
function TTK.SampleState(v, length, h, rate)
    local s = S()
    local secs = math.floor(math.max(0, v))
    local text = s.format == "sec" and ("%d"):format(secs) or ("%d:%02d"):format(math.floor(secs / 60), secs % 60)
    local st = { text = Prefix() .. text }
    st.r, st.g, st.b = rgb(s.color)
    local Ly = PlainLayer(v, length)
    if Ly then
        st.r, st.g, st.b, st.pulse = Ly.r, Ly.g, Ly.b, Ly.pulse
        if Ly.text ~= "" then st.label, st.lr, st.lg, st.lb = Ly.text, Ly.tr, Ly.tg, Ly.tb end
    end
    h, rate = h or v / math.max(1, length), rate or 1 / math.max(1, length)
    local m = PlainMark(h)
    if m then
        local mk = s.marks[m.i]
        st.mark, st.mr, st.mg, st.mb = mk.name, rgb(mk.color)
        st.markTime = ("%ds"):format(math.floor((h - m.p) / rate))
    end
    return st
end
function TTK.Plan() return plan end

------------------------------------------------------------------------
-- the frame on screen
------------------------------------------------------------------------
-- band: what is shown for a target whose health only the game knows (number,
-- alert layers). The sample's lines also show the number where the health can be read
local anchor, holder, content, measure, marksFrame
local sample, sampleBg, sampleLabel, samplePulse, sampleGlow, sampleMarkName, sampleMarkTime
local pending
local markNames = {}
local band
local cur          -- the current target: guid, t0 (clock started), start (health share then),
                   -- uncertain (that share is a guess), hit (last health change)
local due = 0      -- seconds fought at which the number is worked out next
local broken       -- the game did not answer as expected: shown once
local noCurves     -- the client lacks the curve API
local previewUntil, previewFrom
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

-- the number (ready) and, exactly where it is hidden, the placeholder (wait)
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

local function SampleText() return Prefix() .. (S().format == "sec" and "817" or "13:37") end

-- size of the frame: the widest text it can show, plus a margin
local function SizeAnchor()
    local s = S()
    StyleText(measure)
    measure:SetText(Prefix() .. (s.format == "sec" and "888" or "88:88"))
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
local active = false   -- you are in combat
local before, held     -- health share and id of the target you picked before the fight
local seen, ring, ringAt = {}, {}, 0 -- remembered targets by id; the oldest makes room

local function InCombat() return Bool(UnitAffectingCombat, "player") == true or Bool(InCombatLockdown) == true end
local function TargetId()
    local guid = Plain(UnitGUID, "target")
    if type(guid) == "string" and guid ~= "" then return guid end
end
-- the target's health share where the client lets an addon read it, else nil
local function Readable()
    local h = Plain(UnitHealthPercent, "target", true)
    if type(h) ~= "number" or h <= 0 then return nil end
    if h > 1 then h = h / 100 end
    return h <= 1 and h or nil
end
local function Forget(guid) if guid then seen[guid] = nil end end
local function ForgetAll()
    for k in pairs(seen) do seen[k] = nil end
    for k in pairs(ring) do ring[k] = nil end
    ringAt, cur, before, held = 0, nil, nil, nil
end

-- readable health: its changes in the last WINDOW seconds, and the damage from them
local smp = { t = {}, h = {}, rate = nil, at = nil, updated = nil }
local plain -- what the readable number shows until it is due again
local function ClearSamples()
    for i = #smp.t, 1, -1 do smp.t[i], smp.h[i] = nil, nil end
    smp.rate, smp.at, smp.updated, plain = nil, nil, nil, nil
end
local function AddSample(e, h)
    local t, hs = smp.t, smp.h
    local n = #t
    if hs[n] == h then return end
    n = n + 1
    t[n], hs[n], smp.at = e, h, e
    while n > SAMPLES or (n > 2 and t[2] < e - WINDOW) do
        table.remove(t, 1); table.remove(hs, 1)
        n = n - 1
    end
    if e <= 0 then return end
    local whole = (cur.start - h) / e -- share lost a second since the start
    if n < 4 or e - t[1] < 1.5 then
        if e >= S().delay then smp.rate, smp.updated = whole, e end
        return
    end
    -- the straight line that fits the recent changes best
    local mt, mh = 0, 0
    for i = 1, n do mt, mh = mt + t[i] / n, mh + hs[i] / n end
    local up, down = 0, 0
    for i = 1, n do
        up = up + (t[i] - mt) * (hs[i] - mh)
        down = down + (t[i] - mt) ^ 2
    end
    if down <= 0 then return end
    local want = RECENT * math.max(0, -up / down) + (1 - RECENT) * whole
    if smp.rate then
        smp.rate = smp.rate + (1 - math.exp((smp.updated - e) / SMOOTH)) * (want - smp.rate)
    else
        smp.rate = whole
    end
    smp.updated = e
end
-- seconds left and the share lost a second; nil without damage
local function ReadableLeft(e, h)
    local at = smp.at or e
    local hold = math.min(HOLD, e - at)
    local rate = smp.rate or (cur.start - h) / math.max(0.001, at)
    if e - at > hold then rate = rate * at / (e - hold) end -- no damage for a while: it climbs
    if rate <= 0 then return nil end
    return math.max(0, h / rate - hold), rate
end

-- starts the clock for the target, or takes up the one it had (pull: the fight begins now)
local function Start(pull)
    if cur or not active or not Hostile() then return end
    local now, guid, h = GetTime(), TargetId(), Readable()
    if pull and not h and (not held or not guid or held == guid) then h = before end
    before, held = nil, nil
    ClearSamples()
    due = 0
    local old = guid and seen[guid]
    if old and not (h and (old.uncertain or h >= old.start)) then
        cur = old
        cur.hit = nil
        return
    end
    cur = { guid = guid, t0 = now, start = h or 1, uncertain = not h and not pull }
    if h then AddSample(0, h) end
    if guid then
        ringAt = ringAt % SLOTS + 1
        local gone = ring[ringAt]
        if gone and seen[gone.guid] == gone then seen[gone.guid] = nil end
        ring[ringAt], seen[guid] = cur, cur
    end
end

local function TargetChanged()
    cur, before, held = nil, nil, nil
    ClearSamples()
    if active then
        Start(false)
    elseif Hostile() then
        before, held = Readable(), TargetId()
    end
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

-- T: seconds fought
local function UpdateBand(T)
    local c = band
    local s = cur.start
    local st = S()
    local lead = Prefix() .. (cur.uncertain and "~" or "")
    local top = At(st.maxShow, s) -- shown while no more than maxShow seconds are left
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
        local ok, txt = pcall(string.format, "%s%d", lead, v)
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
        local ok, txt = pcall(string.format, "%s%d:%02d", lead, m, sec)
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
                if P.pulse then layer.glow:SetText(text); Pulse(layer.anim, true) end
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

-- plain numbers (the sample, readable health): the addon picks colour, text and pulse itself
local function ShowPlain(st)
    sample:Show()
    sampleBg:SetColorTexture(0, 0, 0, S().bgAlpha)
    sampleBg:SetShown(S().background)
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
    sampleLabel:Hide()
    sampleMarkName:Hide()
    sampleMarkTime:Hide()
    if previewUntil then
        content:Hide()
        marksFrame:Hide()
        pending:Hide()
        ShowPlain(TTK.SampleState(math.max(previewUntil - now, 0), previewFrom))
        anchor:Show()
        return
    end
    sample:Hide()
    sampleBg:Hide()
    pending:Hide()
    -- a target that became attackable in the fight
    if not cur then Start(false) end
    local hostile = Hostile()
    if cur and not hostile then
        if Bool(UnitIsDeadOrGhost, "target") == true then Forget(TargetId() or cur.guid) end
        cur = nil
    end
    if broken or noCurves or not cur or not band or not TTK.AllowedHere() or not WantedTarget()
        or (cur.uncertain and s.skipLate) then
        Pulse(samplePulse, false)
        anchor:Hide()
        return
    end
    local e = now - cur.t0
    local h = Readable()
    if h and h < cur.start then AddSample(e, h) else ClearSamples() end
    if h and e >= s.delay then
        -- the health can be read: plain numbers
        content:Hide()
        marksFrame:Hide()
        if not plain or e >= due then
            plain = nil
            local v, rate
            if h < cur.start then v, rate = ReadableLeft(e, h) end
            if v and v < s.maxShow then
                plain = TTK.SampleState(v, e + v, h, rate)
                due = v > 10 and NextSecond(e) or 0
            end
        end
        if plain then ShowPlain(plain) else Pulse(samplePulse, false); pending:Show() end
        anchor:Show()
        return
    end
    Pulse(samplePulse, false)
    if not UpdateMarks() then
        Broken()
        anchor:Hide()
        return
    end
    marksFrame:Show()
    anchor:Show()
    if e < s.delay then -- too early: the placeholder, and the phase timer names (exact from the start)
        content:Hide()
        pending:Show()
        return
    end
    if e >= due then
        due = cur.hit and NextSecond(e) or e + math.min(0.9, math.max(0.5, e / 60))
        if not UpdateBand(Anchor(cur, now)) then
            Broken()
            anchor:Hide()
            return
        end
    end
    content:Show()
end

function TTK.ApplyStyle()
    BuildPlan() -- (also without the display: the page's preview reads it)
    if not anchor then return end
    local s = S()
    due, plain = 0, nil -- settings changed: the number again, at once
    if band then StyleBand(band) end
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
            if active and not InCombat() then active = false; ForgetAll() end
            TTK.Refresh()
        end
    end)
    TTK.ticker = ticker
end

-- the target's events only while it is on (UNIT_HEALTH fires often)
local function Listen(on)
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", ns.Timed("event", "TTK.lua: target", function(_, event, unit)
            if event == "UNIT_HEALTH" then
                if cur and unit == "target" then cur.hit = GetTime() end
                return
            elseif event == "PLAYER_REGEN_DISABLED" then
                active = true
                Start(true)
            elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_LEAVING_WORLD" then
                active = false
                ForgetAll()
            else
                if event == "PLAYER_ENTERING_WORLD" then ForgetAll() end
                if event == "PLAYER_ENTERING_WORLD" or not active then active = InCombat() end
                TargetChanged()
            end
            TTK.Refresh()
        end))
    end
    if on == events.on then return end
    events.on = on
    if on then
        for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
            "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(e) end
        if not pcall(events.RegisterUnitEvent, events, "UNIT_HEALTH", "target") then pcall(events.RegisterEvent, events, "UNIT_HEALTH") end
    else
        events:UnregisterAllEvents()
    end
end

-- builds the display when it is first needed (on, or a sample), follows on / off
function TTK.Update()
    local s = S()
    local need = s.enabled or Q.Sample("ttk")
    if need and not anchor then CreateDisplay() end
    if s.enabled and not noCurves and anchor and not band then band = NewBand() end
    Listen(s.enabled and not noCurves)
    if not anchor then return end
    TTK.ticker:SetShown(need and true or false)
    if not s.enabled then
        active = false
        ForgetAll()
    elseif not active then
        active = InCombat() -- switched on in a fight
        TargetChanged()
    end
    TTK.ApplyStyle()
    if not need then anchor:Hide() end
end

-- the page's preview reads this: true when the client cannot work out the number
function TTK.Unsupported() return noCurves == true end

-- for the offline tests
TTK.test = {
    markNames = markNames, plan = plan, Band = function() return band end, IsActive = function() return active end,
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
