-- Glows for icons: one call puts a glow of a chosen style on a frame (or
-- takes it away). Styles:
--   none     – no glow
--   pulse    – the edge pulses (a coloured border fading in and out)
--   dashes   – dashes run around the edge
--   light    – a soft halo breathing around the icon
--   button   – the game's spell alert: a halo with ants running round
--   autocast – small sparkles circling the edge (like a pet's autocast)
--   proc     – the modern proc loop of the action bars
--   assist   – the ants of the rotation helper
--   ants     – the classic ants around a spell alert
--   shine    – a soft light over the whole icon, breathing
--   blackout – the icon covered in one colour
-- Animated with animation groups (the game runs them); only the sparkles
-- move by script, from one shared frame that runs only while some show.
local _, ns = ...
local Theme = ns.Theme

local G = {}
ns.Glows = G

G.STYLES = { "none", "pulse", "dashes", "light", "button", "autocast", "proc", "assist", "ants", "shine", "blackout" }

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
    -- coloured: the art in grey, tinted (the ants keep their own gold when no colour is wanted)
    d.tex:SetDesaturated(true)
    d.tex:SetVertexColor(c[1], c[2], c[3], 1)
    d.flip:SetFlipBookRows(def.rows); d.flip:SetFlipBookColumns(def.cols); d.flip:SetFlipBookFrames(def.frames)
    d.flip:SetFlipBookFrameWidth(def.fw or 0); d.flip:SetFlipBookFrameHeight(def.fh or 0)
    d.flip:SetDuration(def.dur / speed)
    d.tex:Show()
    if halo then
        d.halo:SetSize(w * 1.6, h * 1.6)
        d.halo:SetDesaturated(true)
        d.halo:SetVertexColor(c[1], c[2], c[3], 1)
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
    ns.OnUpdate(driver, "Glows.lua: sparkles", function(self, elapsed)
        acc = acc + elapsed
        if acc < 0.016 then return end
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

---------------------------------------------------------------------------
-- The one call
---------------------------------------------------------------------------
-- b: the frame (an icon); kind: one of G.STYLES; color { r, g, b };
-- o: { glowSize = edge thickness 1–4, glowSpeed = 0.5–2 (1 = normal) }
function G.Apply(b, kind, color, o)
    if not b then return end
    local c = color or { 1, 0.8, 0.2 }
    o = o or {}
    local speed = math.max(0.25, tonumber(o.glowSpeed) or 1)
    local size = math.max(1, math.floor(tonumber(o.glowSize) or 2))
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

-- the styles for a dropdown: { value, text }
function G.Choices()
    local out = {}
    for _, k in ipairs(G.STYLES) do out[#out + 1] = { value = k, text = ns.L["GLOW_" .. k:upper()] or k } end
    return out
end
