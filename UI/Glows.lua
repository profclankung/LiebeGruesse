-- Glows for icons: one call puts a glow of a chosen style on a frame (or
-- takes it away). The styles and their order follow the UI addon's glow
-- list (own code, own drawing), then the addon's own extras:
--   none     – no glow
--   pixel    – Pixel Glow: thin lines running round the edge (lines,
--              thickness, speed, a track of its own colour behind them)
--   button   – Action Button Glow: the game's spell alert, halo and ants
--   autocast – Auto-Cast Shine: small sparkles circling the edge
--   assist   – GCD: the ants of the rotation helper
--   proc     – Modern WoW Glow: the proc loop of the action bars
--   ants     – Classic WoW Glow: the classic ants round a spell alert
--   pulse    – the edge pulses (a coloured border fading in and out)
--   dashes   – dashes run around the edge
--   light    – a soft halo breathing around the icon
--   shine    – a soft light over the whole icon, breathing
--   blackout – the icon covered in one colour
-- Animated with animation groups (the game runs them); the sparkles and the
-- pixel lines move by script, from shared frames that run only while some show.
local _, ns = ...
local Theme = ns.Theme

local G = {}
ns.Glows = G

G.STYLES = { "none", "pixel", "button", "autocast", "assist", "proc", "ants", "pulse", "dashes", "light", "shine", "blackout" }

local ANTS = "Interface\\SpellActivationOverlay\\IconAlertAnts"
local ALERT = "Interface\\SpellActivationOverlay\\IconAlert"
local ALERT_HALO = { 0.0078125, 0.5078125, 0.27734375, 0.52734375 }
local SPARK = "Interface\\Artifacts\\Artifacts"
local SPARK_COORDS = { 0.8115234375, 0.9169921875, 0.8798828125, 0.9853515625 }

-- flip books: the sheet, its grid and how far the art reaches past the icon
local BOOKS = {
    proc = { atlas = "UI-HUD-ActionBar-Proc-Loop-Flipbook", rows = 6, cols = 5, frames = 30, dur = 1, pad = 1.4 },
    assist = { atlas = "RotationHelper_Ants_Flipbook", rows = 6, cols = 5, frames = 30, dur = 1, pad = 1.6 },
    ants = { tex = ANTS, rows = 5, cols = 5, frames = 22, dur = 0.3, fw = 48, fh = 48, pad = 1.25 },
}

local function hasAtlas(name)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return false end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
end

---------------------------------------------------------------------------
-- The parts (each made the first time it is needed, kept on the frame)
---------------------------------------------------------------------------
local function pulse(b, on, c, size, speed)
    if not on then if b.pulse then b.pulse.anim:Stop(); b.pulse:Hide() end return end
    if not b.pulse then
        b.pulse = CreateFrame("Frame", nil, b, "BackdropTemplate")
        b.pulse:SetFrameLevel(b:GetFrameLevel() + 6)
        b.pulse.anim = b.pulse:CreateAnimationGroup()
        ns.Loop(b.pulse.anim, "BOUNCE", "Glows.lua: pulse")
        b.pulse.fade = b.pulse.anim:CreateAnimation("Alpha")
        b.pulse.fade:SetFromAlpha(1); b.pulse.fade:SetToAlpha(0.2)
    end
    if b.pulse.size ~= size then
        b.pulse.size = size
        b.pulse:ClearAllPoints()
        b.pulse:SetPoint("TOPLEFT", -size, size); b.pulse:SetPoint("BOTTOMRIGHT", size, -size)
        b.pulse:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = size })
    end
    b.pulse.fade:SetDuration(0.5 / speed)
    b.pulse:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    b.pulse:Show()
    if not b.pulse.anim:IsPlaying() then b.pulse.anim:Play() end
end

-- a texture laid over the icon that breathes (light: the button border; shine: a soft fill)
local function breathing(b, key, on, c, speed, build)
    local t = b[key]
    if not on then if t then t.anim:Stop(); t:Hide() end return end
    if not t then
        t = b:CreateTexture(nil, "OVERLAY", nil, 7)
        build(t)
        t:SetBlendMode("ADD")
        t.anim = t:CreateAnimationGroup()
        ns.Loop(t.anim, "BOUNCE", "Glows.lua: " .. key)
        t.fade = t.anim:CreateAnimation("Alpha")
        b[key] = t
    end
    return t
end

local function light(b, on, c, speed)
    local t = breathing(b, "glowLight", on, c, speed, function(t) t:SetTexture("Interface\\Buttons\\UI-ActionButton-Border") end)
    if not t then return end
    local w = b:GetWidth() or 36
    t:ClearAllPoints(); t:SetPoint("CENTER"); t:SetSize(w * 1.85, w * 1.85)
    t:SetVertexColor(c[1], c[2], c[3], 1)
    t.fade:SetFromAlpha(1); t.fade:SetToAlpha(0.35); t.fade:SetDuration(0.7 / speed)
    t:Show()
    if not t.anim:IsPlaying() then t.anim:Play() end
end

local function shine(b, on, c, speed)
    local t = breathing(b, "glowShine", on, c, speed, function(t) t:SetColorTexture(1, 1, 1, 1) end)
    if not t then return end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", 1, -1); t:SetPoint("BOTTOMRIGHT", -1, 1)
    t:SetVertexColor(c[1], c[2], c[3], 1)
    t.fade:SetFromAlpha(0.45); t.fade:SetToAlpha(0.08); t.fade:SetDuration(0.8 / speed)
    t:Show()
    if not t.anim:IsPlaying() then t.anim:Play() end
end

local function blackout(b, on, c)
    if not on then if b.glowFill then b.glowFill:Hide() end return end
    if not b.glowFill then
        b.glowFill = b:CreateTexture(nil, "OVERLAY", nil, 6)
        b.glowFill:SetPoint("TOPLEFT", 1, -1); b.glowFill:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    b.glowFill:SetColorTexture(c[1], c[2], c[3], 0.6)
    b.glowFill:Show()
end

local function dashes(b, on, c)
    if on then
        local edge = ns.Movers.DashedEdge(b)
        edge:SetColor(c[1], c[2], c[3])
        edge:Show()
    elseif b.lgEdge then
        b.lgEdge:Hide()
    end
end

-- a flip book (a sheet of frames played in a loop) over the icon
local function book(b, key, on, c, speed, halo)
    local d = b.glowBook
    if not on then
        if d and d.key == key then d.tex:Hide(); d.anim:Stop(); if d.halo then d.halo:Hide() end; d.key = nil end
        return
    end
    local def = BOOKS[key]
    -- an art the client does not have: the classic ants instead
    if def.atlas and not hasAtlas(def.atlas) then def = BOOKS.ants end
    if not d then
        d = {}
        d.tex = b:CreateTexture(nil, "OVERLAY", nil, 7)
        d.tex:SetPoint("CENTER")
        d.anim = d.tex:CreateAnimationGroup()
        ns.Loop(d.anim, "REPEAT", "Glows.lua: flip book")
        d.flip = d.anim:CreateAnimation("FlipBook")
        b.glowBook = d
    end
    if halo and not d.halo then
        d.halo = b:CreateTexture(nil, "OVERLAY", nil, 6)
        d.halo:SetTexture(ALERT)
        d.halo:SetTexCoord(ALERT_HALO[1], ALERT_HALO[2], ALERT_HALO[3], ALERT_HALO[4])
        d.halo:SetBlendMode("ADD")
        d.halo:SetPoint("CENTER")
    end
    d.key = key
    local w, h = b:GetWidth() or 36, b:GetHeight() or 36
    d.tex:SetSize(w * def.pad, h * def.pad)
    if def.atlas then d.tex:SetAtlas(def.atlas) else d.tex:SetTexture(def.tex); d.tex:SetTexCoord(0, 1, 0, 1) end
    d.tex:SetBlendMode("ADD")
    -- coloured: the art in grey, tinted; c.untinted (colour "Default"): the art's own look
    d.tex:SetDesaturated(not c.untinted)
    if c.untinted then d.tex:SetVertexColor(1, 1, 1, 1) else d.tex:SetVertexColor(c[1], c[2], c[3], 1) end
    d.flip:SetFlipBookRows(def.rows); d.flip:SetFlipBookColumns(def.cols); d.flip:SetFlipBookFrames(def.frames)
    d.flip:SetFlipBookFrameWidth(def.fw or 0); d.flip:SetFlipBookFrameHeight(def.fh or 0)
    d.flip:SetDuration(def.dur / speed)
    d.tex:Show()
    if halo then
        d.halo:SetSize(w * 1.6, h * 1.6)
        d.halo:SetDesaturated(not c.untinted)
        if c.untinted then d.halo:SetVertexColor(1, 1, 1, 1) else d.halo:SetVertexColor(c[1], c[2], c[3], 1) end
        d.halo:Show()
    elseif d.halo then
        d.halo:Hide()
    end
    d.anim:Stop(); d.anim:Play()
end

-- sparkles circling the edge: 4 rings of 4, each ring a little smaller and later
local sparkFrames = {}
local driver
local function sparkPos(dist, w, h)
    if dist < w then return dist, 0 end
    dist = dist - w
    if dist < h then return w, -dist end
    dist = dist - h
    if dist < w then return w - dist, -h end
    return 0, -(h - (dist - w))
end
local function sparkStep(b, elapsed)
    local d = b.glowSpark
    d.t = (d.t + elapsed / d.period) % 1
    local w, h = b:GetWidth() or 36, b:GetHeight() or 36
    local around = 2 * (w + h)
    for ring = 1, 4 do
        for i = 1, 4 do
            local dot = d.dots[(ring - 1) * 4 + i]
            local p = (d.t + (i - 1) / 4 + (ring - 1) * 0.03) % 1
            -- the inner rings run the other way round
            if ring % 2 == 0 then p = 1 - p end
            local x, y = sparkPos(p * around, w, h)
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", b, "TOPLEFT", x, y)
        end
    end
end
local function ensureDriver()
    if driver then return end
    driver = CreateFrame("Frame")
    driver:Hide()
    local acc = 0
    -- 30 steps a second look the same as 60 and cost half
    ns.OnUpdate(driver, "Glows.lua: sparkles", function(self, elapsed)
        acc = acc + elapsed
        if acc < 0.033 then return end
        local step = acc
        acc = 0
        local any = false
        for f in pairs(sparkFrames) do
            if f:IsVisible() then sparkStep(f, step) end
            any = true
        end
        if not any then self:Hide() end
    end)
end
local function autocast(b, on, c, speed)
    local d = b.glowSpark
    if not on then
        if d then for _, dot in ipairs(d.dots) do dot:Hide() end end
        sparkFrames[b] = nil
        return
    end
    if not d then
        d = { dots = {}, t = 0 }
        local sizes = { 7, 6, 5, 4 }
        for ring = 1, 4 do
            for _ = 1, 4 do
                local dot = b:CreateTexture(nil, "OVERLAY", nil, 7)
                dot:SetTexture(SPARK)
                dot:SetTexCoord(SPARK_COORDS[1], SPARK_COORDS[2], SPARK_COORDS[3], SPARK_COORDS[4])
                dot:SetDesaturated(true)
                dot:SetBlendMode("ADD")
                dot:SetSize(sizes[ring], sizes[ring])
                d.dots[#d.dots + 1] = dot
            end
        end
        b.glowSpark = d
    end
    d.period = 2 / speed
    for _, dot in ipairs(d.dots) do dot:SetVertexColor(c[1], c[2], c[3], 1); dot:Show() end
    sparkFrames[b] = true
    ensureDriver()
    driver:Show()
end

-- pixel glow: n thin lines running round the edge; one shared driver moves
-- them (only while some show), each line is two textures so it bends round
-- a corner
local pixelFrames = {}
local pixelDriver
-- a piece of the way round (a..z on edge e: 1 top, 2 right, 3 bottom, 4 left)
local function edgeRect(tex, host, e, a, z, w, h, t)
    local len = z - a
    if len <= 0.01 then tex:Hide(); return end
    tex:ClearAllPoints()
    if e == 1 then tex:SetPoint("TOPLEFT", host, "TOPLEFT", a, 0); tex:SetSize(len, t)
    elseif e == 2 then tex:SetPoint("TOPLEFT", host, "TOPLEFT", w - t, -a); tex:SetSize(t, len)
    elseif e == 3 then tex:SetPoint("TOPLEFT", host, "TOPLEFT", w - z, -(h - t)); tex:SetSize(len, t)
    else tex:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -(h - z)); tex:SetSize(t, len) end
    tex:Show()
end
local function pixelStep(b, elapsed)
    local d = b.glowPixel
    d.t = (d.t + elapsed / d.period) % 1
    local w, h = d:GetWidth() or 0, d:GetHeight() or 0
    if w <= 0 or h <= 0 then return end
    local t = d.thick
    local edges = d.edges
    edges[1], edges[2], edges[3], edges[4] = w, h, w, h
    local around = 2 * (w + h)
    local len = math.max(2, around / d.n * 0.5)
    for i = 1, d.n do
        local pair = d.lines[i]
        local start = ((d.t + (i - 1) / d.n) % 1) * around
        local e = 1
        while e < 4 and start >= edges[e] do start = start - edges[e]; e = e + 1 end
        local first = math.min(edges[e], start + len)
        edgeRect(pair[1], d, e, start, first, w, h, t)
        local rest = len - (first - start)
        if rest > 0.01 then edgeRect(pair[2], d, e % 4 + 1, 0, rest, w, h, t) else pair[2]:Hide() end
    end
end
local function ensurePixelDriver()
    if pixelDriver then return end
    pixelDriver = CreateFrame("Frame")
    pixelDriver:Hide()
    local acc = 0
    ns.OnUpdate(pixelDriver, "Glows.lua: pixel lines", function(self, elapsed)
        acc = acc + elapsed
        if acc < 0.033 then return end
        local step = acc
        acc = 0
        local any = false
        for f in pairs(pixelFrames) do
            if f:IsVisible() then pixelStep(f, step) end
            any = true
        end
        if not any then self:Hide() end
    end)
end
local function pixel(b, on, c, o)
    local d = b.glowPixel
    if not on then
        if d then d:Hide() end
        pixelFrames[b] = nil
        return
    end
    if not d then
        d = CreateFrame("Frame", nil, b)
        d:SetAllPoints()
        d:SetFrameLevel(b:GetFrameLevel() + 6)
        d.lines, d.track, d.edges, d.t = {}, {}, {}, 0
        for i = 1, 4 do
            local tr = d:CreateTexture(nil, "ARTWORK")
            tr:SetColorTexture(1, 1, 1, 1)
            d.track[i] = tr
        end
        b.glowPixel = d
    end
    local n = math.max(2, math.min(16, math.floor(tonumber(o.glowLines) or 8)))
    local thick = math.max(1, math.min(4, math.floor(tonumber(o.glowSize) or 2)))
    for i = #d.lines + 1, n do
        local a, z = d:CreateTexture(nil, "OVERLAY", nil, 7), d:CreateTexture(nil, "OVERLAY", nil, 7)
        a:SetColorTexture(1, 1, 1, 1); z:SetColorTexture(1, 1, 1, 1)
        d.lines[i] = { a, z }
    end
    for i, pair in ipairs(d.lines) do
        for _, tex in ipairs(pair) do
            tex:SetVertexColor(c[1], c[2], c[3], 1)
            if i > n then tex:Hide() end
        end
    end
    d.n, d.thick = n, thick
    -- speed 1–8 (higher = faster): one lap takes 9 − speed seconds (5 = 4 s)
    d.period = math.max(1, 9 - math.max(1, math.min(8, tonumber(o.glowPixelSpeed) or 5)))
    -- the track behind the lines (background)
    local bg = o.glowBg and (o.glowBgColor or { 0, 0, 0 })
    for i, tr in ipairs(d.track) do
        if bg then
            tr:ClearAllPoints()
            if i == 1 then tr:SetPoint("TOPLEFT"); tr:SetPoint("TOPRIGHT"); tr:SetHeight(thick)
            elseif i == 2 then tr:SetPoint("BOTTOMLEFT"); tr:SetPoint("BOTTOMRIGHT"); tr:SetHeight(thick)
            elseif i == 3 then tr:SetPoint("TOPLEFT", 0, -thick); tr:SetPoint("BOTTOMLEFT", 0, thick); tr:SetWidth(thick)
            else tr:SetPoint("TOPRIGHT", 0, -thick); tr:SetPoint("BOTTOMRIGHT", 0, thick); tr:SetWidth(thick) end
            tr:SetVertexColor(bg[1] or 0, bg[2] or 0, bg[3] or 0, 1)
            tr:Show()
        else
            tr:Hide()
        end
    end
    d:Show()
    pixelStep(b, 0)
    pixelFrames[b] = true
    ensurePixelDriver()
    pixelDriver:Show()
end

---------------------------------------------------------------------------
-- The one call
---------------------------------------------------------------------------
-- b: the frame (an icon); kind: one of G.STYLES; color { r, g, b } (with
-- .untinted: the flip books keep their own art); o: { glowSize = edge
-- thickness 1–4, glowSpeed = 0.5–2 (1 = normal), pixel glow: glowLines 2–16,
-- glowPixelSpeed 1–8, glowBg, glowBgColor }
function G.Apply(b, kind, color, o)
    if not b then return end
    local c = color or G.DEFAULT_COLOR
    o = o or {}
    local speed = math.max(0.25, tonumber(o.glowSpeed) or 1)
    local size = math.max(1, math.floor(tonumber(o.glowSize) or 2))
    pixel(b, kind == "pixel", c, o)
    pulse(b, kind == "pulse", c, size, speed)
    dashes(b, kind == "dashes", c)
    light(b, kind == "light", c, speed)
    shine(b, kind == "shine", c, speed)
    blackout(b, kind == "blackout", c)
    autocast(b, kind == "autocast", c, speed)
    local bookKey = (kind == "proc" or kind == "assist" or kind == "ants") and kind or (kind == "button" and "ants") or nil
    if b.glowBook and b.glowBook.key and b.glowBook.key ~= bookKey then book(b, b.glowBook.key, false) end
    if bookKey then book(b, bookKey, true, c, speed, kind == "button") end
end

-- every glow off
function G.Stop(b) G.Apply(b, "none") end

---------------------------------------------------------------------------
-- A glow setting as one table (a "spec"), the way every place that glows
-- keeps it:
--   style      one of G.STYLES ("none" = off)
--   mode       "default" (gold; the flip books in their own art), "custom"
--              (color), "class" (your class colour)
--   color      { r, g, b } for "custom"
--   lines, thickness, speed (1–8), bg, bgColor: the pixel glow
--   breathe    how fast pulse, light and shine breathe (1 = normal)
---------------------------------------------------------------------------
G.DEFAULT_COLOR = { 1, 0.788, 0.137 }
G.FLIPBOOKS = { button = true, proc = true, assist = true, ants = true }
-- styles that take no colour
G.NO_COLOR = { none = true }

function G.SpecColor(spec)
    local mode = spec.mode or "custom"
    if mode == "class" then
        local _, class = UnitClass("player")
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return { c.r, c.g, c.b } end
    elseif mode == "default" then
        if G.FLIPBOOKS[spec.style] then return { 1, 1, 1, untinted = true } end
        return G.DEFAULT_COLOR
    end
    local c = spec.color
    if type(c) == "table" and c[1] then
        if ns.UI and ns.UI.ResolveColor then ns.UI.ResolveColor(c) end
        return c
    end
    return G.DEFAULT_COLOR
end

-- puts the glow of a spec on a frame (style "none" or nil: off)
function G.ApplySpec(b, spec)
    if not b then return end
    if not spec or not spec.style or spec.style == "none" then G.Stop(b); return end
    G.Apply(b, spec.style, G.SpecColor(spec), {
        glowSize = spec.thickness or 2, glowSpeed = spec.breathe or 1,
        glowLines = spec.lines or 8, glowPixelSpeed = spec.speed or 5,
        glowBg = spec.bg, glowBgColor = spec.bgColor,
    })
end

---------------------------------------------------------------------------
-- The template (Appearance › Glows): set once, then taken by the places that
-- glow with "Apply". Only a pattern – nothing reads it to draw.
---------------------------------------------------------------------------
G.TEMPLATE_DEFAULTS = { style = "pixel", mode = "default", lines = 8, thickness = 2, speed = 5 }
function G.Template()
    local t = ns.Database and ns.Database.Settings().theme
    local tpl = t and t.glowTemplate
    if not tpl then return G.TEMPLATE_DEFAULTS end
    return tpl
end
function G.TemplateW()
    local t = ns.Database.Settings().theme
    if not t.glowTemplate then
        t.glowTemplate = {}
        for k, v in pairs(G.TEMPLATE_DEFAULTS) do t.glowTemplate[k] = v end
    end
    return t.glowTemplate
end

local function sameColor(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for i = 1, 3 do if math.abs((a[i] or 0) - (b[i] or 0)) > 0.004 then return false end end
    return true
end
-- does a spec look like the template? (style, colour and – for the pixel
-- glow – its lines, thickness, speed and track)
function G.Matches(spec, t)
    t = t or G.Template()
    if (spec.style or "none") ~= t.style then return false end
    if (spec.mode or "custom") ~= (t.mode or "default") then return false end
    if t.mode == "custom" and not sameColor(spec.color, t.color) then return false end
    if t.style == "pixel" then
        if (spec.lines or 8) ~= (t.lines or 8) or (spec.thickness or 2) ~= (t.thickness or 2)
            or (spec.speed or 5) ~= (t.speed or 5) then return false end
        if (spec.bg and true or false) ~= (t.bg and true or false) then return false end
        if t.bg and not sameColor(spec.bgColor or { 0, 0, 0 }, t.bgColor or { 0, 0, 0 }) then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Glow sites: every place of the addon that glows registers here, so the
-- Glows tab can show and change all of them in one place.
--   G.RegisterSite({ id, card, cardTitle, order, label, sub, page, tab,
--     get = fn() -> spec, set = fn(field, value), list = fn() -> sites })
-- list: a site that stands for several (one row each), e.g. the reminders
-- with a glow of their own.
---------------------------------------------------------------------------
G.sites = {}
function G.RegisterSite(site)
    for i, s in ipairs(G.sites) do
        if s.id == site.id then G.sites[i] = site; return end
    end
    G.sites[#G.sites + 1] = site
end
function G.Sites()
    local out = {}
    for _, s in ipairs(G.sites) do
        if s.list then
            for _, item in ipairs(ns.Try(s.list) or {}) do
                item.card = item.card or s.card
                item.cardTitle = item.cardTitle or s.cardTitle
                item.order = item.order or s.order
                item.page = item.page or s.page
                item.tab = item.tab or s.tab
                out[#out + 1] = item
            end
        elseif not (s.available and not s.available()) then
            out[#out + 1] = s
        end
    end
    return out
end

-- the template written into a site (one change per field, like an edit)
function G.ApplyTemplate(site, t)
    t = t or G.Template()
    site.set("style", t.style)
    site.set("mode", t.mode or "default")
    if t.mode == "custom" and t.color then site.set("color", { t.color[1], t.color[2], t.color[3] }) end
    site.set("lines", t.lines or 8)
    site.set("thickness", t.thickness or 2)
    site.set("speed", t.speed or 5)
    site.set("bg", t.bg and true or nil)
    if t.bgColor then site.set("bgColor", { t.bgColor[1], t.bgColor[2], t.bgColor[3] }) end
end

-- counts changes (glows kept running compare it)
G.rev = 0
function G.Changed() G.rev = G.rev + 1 end

-- A module's glow kept as one table in its settings: owner() -> settings table,
-- key -> the spec there (made from defaults the first time). Returns get, set
-- (as UI.GlowControl and G.RegisterSite take them).
G.OFF = { style = "none", mode = "default" }
function G.Store(owner, key, defaults)
    defaults = defaults or G.OFF
    local function get()
        local s = owner()
        local g = s[key]
        if type(g) ~= "table" then
            g = {}
            for k, v in pairs(defaults) do g[k] = type(v) == "table" and { v[1], v[2], v[3] } or v end
            s[key] = g
        end
        return g
    end
    local function set(field, v) get()[field] = v; G.Changed() end
    return get, set
end
-- a glow on a host, redrawn only when it changes (on / off, or the settings);
-- spec nil or style "none": off
function G.Show(host, spec)
    if not host then return end
    local key = spec and spec.style and spec.style ~= "none" and (spec.style .. ":" .. G.rev) or nil
    if key == host.lgGlowKey then return end
    host.lgGlowKey = key
    if key then G.ApplySpec(host, spec) else G.Stop(host) end
end
-- a frame over a button that carries its glow (the button itself may be a secure one)
function G.Host(b, over)
    if b.lgGlowHost then return b.lgGlowHost end
    local h = CreateFrame("Frame", nil, b)
    h:SetAllPoints(over or b)
    h:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    h:EnableMouse(false)
    b.lgGlowHost = h
    return h
end

-- the styles for a dropdown: { value, text }; noNone: without "None"
function G.Choices(noNone)
    local out = {}
    for _, k in ipairs(G.STYLES) do
        if not (noNone and k == "none") then
            out[#out + 1] = { value = k, text = ns.L["GLOW_" .. k:upper()] or k }
        end
    end
    return out
end
