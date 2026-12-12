-- The "Classic" look (Appearance › Theme › Classic): leather, dark parchment and
-- gold ornaments over the same layout. Only textures – nothing animates and
-- nothing runs on a timer. The pieces are made the first time Classic is
-- picked; switched back, they are only hidden.
--   • every box of the widget kit: a faint paper grain over its fill
--   • windows of their own on the screen (blessing bar, ready check, popups …):
--     leather, an inner gold rule and gold corners once they are big enough
--   • the main window: leather, gold double edge with corners, trims with an
--     ornament under the header and above the footer
--   • buttons: the game's red button with a gold bevel and gold text
local _, ns = ...
local Theme = ns.Theme
local UI = ns.UI
local Classic = {}
ns.Classic = Classic

local SHAPES = ns.media .. "Shapes\\"
local LEATHER, PAPER = SHAPES .. "classic-leather", SHAPES .. "classic-paper"
local CORNER, ORN = SHAPES .. "classic-corner", SHAPES .. "classic-orn"
local GOLD, GOLD_DIM, GOLD_LIGHT = { 0.788, 0.635, 0.353 }, { 0.42, 0.318, 0.188 }, { 0.953, 0.827, 0.541 }
local LEATHER_TINT = { 0.36, 0.235, 0.14 }
-- boxes that get the paper grain (rows and small marks stay plain)
local PAPER_ROLES = { panel = true, header = true, sidebar = true, bg = true, button = true, buttonHot = true }
-- the four corners: point, texcoords (the file is the top left one), x / y sign
local CORNERS = {
    { "TOPLEFT", 0, 1, 0, 1, -1, 1 }, { "TOPRIGHT", 1, 0, 0, 1, 1, 1 },
    { "BOTTOMLEFT", 0, 1, 1, 0, -1, -1 }, { "BOTTOMRIGHT", 1, 0, 1, 0, 1, -1 },
}

local dressed = setmetatable({}, { __mode = "k" })   -- frame -> its classic pieces
function Classic.On() return Theme.classicOn == true end

local function tile(parent, file, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -5)
    t:SetTexture(file, "REPEAT", "REPEAT")
    if t.SetHorizTile then t:SetHorizTile(true); t:SetVertTile(true) end
    t:SetAllPoints()
    return t
end
local function rgb(t, c, a) t:SetVertexColor(c[1], c[2], c[3], a or 1) end

-- four gold corners on a frame (on `on`, above its children)
local function corners(on, size)
    local list = {}
    for i, c in ipairs(CORNERS) do
        local t = on:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetTexture(CORNER)
        t:SetTexCoord(c[2], c[3], c[4], c[5])
        rgb(t, GOLD_LIGHT)
        list[i] = t
    end
    function list.Place(s)
        local o = s * 3 / 64   -- the outer rule of the picture lies on the frame's edge
        for i, c in ipairs(CORNERS) do
            local t = list[i]
            t:ClearAllPoints()
            t:SetSize(s, s)
            t:SetPoint(c[1], c[6] * o, c[7] * o)
        end
    end
    list.Place(size or 32)
    return list
end
-- a rule round a frame, `inset` inside its edge
local function rule(on, inset, c, a, layer)
    local list = {}
    for i = 1, 4 do
        local t = on:CreateTexture(nil, layer or "OVERLAY", nil, 5)
        t:SetTexture(Theme.WHITE)
        rgb(t, c, a)
        list[i] = t
    end
    list[1]:SetPoint("TOPLEFT", inset, -inset); list[1]:SetPoint("TOPRIGHT", -inset, -inset); UI.Hair(list[1])
    list[2]:SetPoint("BOTTOMLEFT", inset, inset); list[2]:SetPoint("BOTTOMRIGHT", -inset, inset); UI.Hair(list[2])
    list[3]:SetPoint("TOPLEFT", inset, -inset); list[3]:SetPoint("BOTTOMLEFT", inset, inset); UI.Hair(list[3], "v")
    list[4]:SetPoint("TOPRIGHT", -inset, -inset); list[4]:SetPoint("BOTTOMRIGHT", -inset, inset); UI.Hair(list[4], "v")
    return list
end
local function showAll(list, on) for _, t in ipairs(list) do t:SetShown(on) end end

-- a window of its own: leather, an inner gold rule, corners from 90 px up
local function dressWindow(frame)
    local d = { leather = tile(frame, LEATHER, "BACKGROUND", -5) }
    rgb(d.leather, LEATHER_TINT, 0.88)
    local deco = CreateFrame("Frame", nil, frame)
    deco:SetAllPoints()
    deco:SetFrameLevel(frame:GetFrameLevel() + 15)
    d.deco = deco
    d.rule = rule(deco, 3, GOLD_DIM, 0.9)
    d.corners = corners(deco, 24)
    local function fit()
        local w, h = frame:GetSize()
        local m = math.min(w or 0, h or 0)
        local s = m >= 220 and 34 or (m >= 90 and 24 or 0)
        d.small = s == 0
        if s > 0 then d.corners.Place(s) end
        showAll(d.corners, Classic.On() and not d.small)
    end
    frame:HookScript("OnSizeChanged", fit)
    d.fit = fit
    fit()
    return d
end

local function paint(frame, d)
    local on = Classic.On()
    if d.paper then d.paper:SetShown(on) end
    if d.leather then d.leather:SetShown(on) end
    if d.deco then d.deco:SetShown(on); if d.fit then d.fit() end end
end

-- every box of the widget kit passes here (UI.Skin); only while Classic is on
-- (or was on: a box made later still gets its pieces)
function Classic.Skinned(frame, role)
    local d = dressed[frame]
    if not Classic.On() then
        if d then paint(frame, d) end
        return
    end
    if not d then
        if frame.lgOpaque and (role == "bg" or role == "panel") then
            d = dressWindow(frame)
        elseif PAPER_ROLES[role] and (frame.lgRadius or 0) <= 4 then
            d = { paper = tile(frame, PAPER, "BACKGROUND", -5) }
            rgb(d.paper, { 1, 0.86, 0.62 }, 0.1)
        else
            return
        end
        dressed[frame] = d
    end
    paint(frame, d)
end

---------------------------------------------------------------------------
-- buttons: the game's red button – a red face that is lighter at the top with
-- a soft gloss, a gold bevel (light above, dark below), gold text; a danger
-- button (close) shows its icon in gold. Pieces made on the first paint in Classic.
---------------------------------------------------------------------------
local RAMP = SHAPES .. "ramp"
local BTN = {
    base = { 0.29, 0.035, 0.02 }, light = { 0.62, 0.1, 0.05 }, lightHot = { 0.8, 0.17, 0.08 },
    offBase = { 0.16, 0.14, 0.13 }, offLight = { 0.3, 0.27, 0.25 },
    edge = { 0.79, 0.6, 0.25 }, edgeHot = { 1, 0.85, 0.45 }, edgeOff = { 0.4, 0.35, 0.28 },
    text = { 1, 0.82, 0 }, textHot = { 1, 0.95, 0.7 }, textOff = { 0.55, 0.52, 0.48 },
}
local function buttonPieces(b)
    local p = b.lgClassicBtn
    if p then return p end
    p = {}
    local function tex(layer, sub)
        local t = b:CreateTexture(nil, layer, nil, sub)
        t:SetTexture(Theme.WHITE)
        p[#p + 1] = t
        return t
    end
    p.base = tex("BACKGROUND", -4); p.base:SetPoint("TOPLEFT", 2, -2); p.base:SetPoint("BOTTOMRIGHT", -2, 2)
    -- lighter at the top: the ramp (alpha 0 above .. 1 below) turned upside down
    p.light = tex("BACKGROUND", -3); p.light:SetTexture(RAMP); p.light:SetTexCoord(0, 1, 1, 0); p.light:SetAllPoints(p.base)
    p.gloss = tex("BACKGROUND", -2); p.gloss:SetTexture(RAMP); p.gloss:SetTexCoord(0, 1, 1, 0)
    p.gloss:SetPoint("TOPLEFT", p.base); p.gloss:SetPoint("TOPRIGHT", p.base)
    p.gloss:SetPoint("BOTTOM", b, "CENTER")
    p.gloss:SetVertexColor(1, 0.9, 0.75, 0.16)
    -- bevel just inside the gold edge
    p.hiT = tex("BORDER", 7); p.hiT:SetPoint("TOPLEFT", 1, -1); p.hiT:SetPoint("TOPRIGHT", -1, -1); UI.Hair(p.hiT)
    p.hiL = tex("BORDER", 7); p.hiL:SetPoint("TOPLEFT", 1, -1); p.hiL:SetPoint("BOTTOMLEFT", 1, 1); UI.Hair(p.hiL, "v")
    p.loB = tex("BORDER", 7); p.loB:SetPoint("BOTTOMLEFT", 1, 1); p.loB:SetPoint("BOTTOMRIGHT", -1, 1); UI.Hair(p.loB)
    p.loR = tex("BORDER", 7); p.loR:SetPoint("TOPRIGHT", -1, -1); p.loR:SetPoint("BOTTOMRIGHT", -1, 1); UI.Hair(p.loR, "v")
    b.lgClassicBtn = p
    return p
end
-- paints b the classic way; false (and its pieces hidden) while Classic is off
function Classic.ButtonLook(b, hot, on)
    local p = b.lgClassicBtn
    if not Classic.On() then
        if p then for _, t in ipairs(p) do t:Hide() end end
        return false
    end
    p = buttonPieces(b)
    for _, t in ipairs(p) do t:Show() end
    local base = on and BTN.base or BTN.offBase
    local light = not on and BTN.offLight or (hot and BTN.lightHot or BTN.light)
    p.base:SetVertexColor(base[1], base[2], base[3], 1)
    p.light:SetVertexColor(light[1], light[2], light[3], 1)
    p.gloss:SetShown(on)
    local hiA = on and 0.75 or 0.3
    p.hiT:SetVertexColor(1, 0.86, 0.5, hiA); p.hiL:SetVertexColor(1, 0.86, 0.5, hiA * 0.7)
    p.loB:SetVertexColor(0.16, 0.08, 0.02, 1); p.loR:SetVertexColor(0.16, 0.08, 0.02, 1)
    b:SetBackdropColor(0.1, 0.04, 0.02, 1)
    local e = not on and BTN.edgeOff or (hot and BTN.edgeHot or BTN.edge)
    b:SetBackdropBorderColor(e[1], e[2], e[3], 1)
    local t = not on and BTN.textOff or (hot and BTN.textHot or BTN.text)
    if b.label then b.label:SetTextColor(t[1], t[2], t[3]); b.label:SetAlpha(1) end
    if b.icon then
        local c = (b.danger or b.lgAccent or hot) and t or { 0.95, 0.86, 0.66 }
        if not on then c = BTN.textOff end
        b.icon:SetVertexColor(c[1], c[2], c[3]); b.icon:SetAlpha(1)
    end
    return true
end

---------------------------------------------------------------------------
-- the main window
---------------------------------------------------------------------------
local win   -- its classic pieces
local function trim(parent, anchor, point, rel, y)
    -- a gold band (light line, gold, dark line) with the ornament in its middle
    local t = {}
    local function band(off, h, c, a)
        local x = parent:CreateTexture(nil, "OVERLAY", nil, 4)
        x:SetTexture(Theme.WHITE)
        rgb(x, c, a)
        x:SetPoint(point .. "LEFT", anchor, rel .. "LEFT", 0, y + off)
        x:SetPoint(point .. "RIGHT", anchor, rel .. "RIGHT", 0, y + off)
        x:SetHeight(h)
        t[#t + 1] = x
        return x
    end
    band(1, 1, GOLD_LIGHT, 0.9)
    band(0, 3, GOLD, 1)
    band(-3, 1, { 0.1, 0.06, 0.03 }, 1)
    local o = parent:CreateTexture(nil, "OVERLAY", nil, 7)
    o:SetTexture(ORN)
    rgb(o, GOLD_LIGHT)
    o:SetSize(150, 38)
    o:SetPoint("CENTER", anchor, rel, 0, y - 0.5)
    t[#t + 1] = o
    return t
end

function Classic.DressWindow(frame)
    if win or not frame then return end
    if not Classic.On() then Classic.pendingWindow = frame; return end
    Classic.pendingWindow = nil
    local w = { frame = frame }
    win = w
    -- leather over the umber background (the vignette above it keeps the edges dark)
    w.leather = tile(frame.back, LEATHER, "BACKGROUND", -3)
    rgb(w.leather, LEATHER_TINT)
    -- the sidebar a shade darker, like a parchment board
    w.side = frame.side:CreateTexture(nil, "BACKGROUND", nil, -7)
    w.side:SetAllPoints()
    w.side:SetColorTexture(0.07, 0.045, 0.025, 0.55)
    w.sidePaper = tile(frame.side, PAPER, "BACKGROUND", -6)
    rgb(w.sidePaper, { 1, 0.86, 0.62 }, 0.08)
    -- ornaments above the content
    local deco = CreateFrame("Frame", nil, frame)
    deco:SetAllPoints()
    deco:SetFrameLevel((frame.over and frame.over:GetFrameLevel() or frame:GetFrameLevel() + 30) + 2)
    w.deco = deco
    w.outer = rule(deco, 0, { 0.05, 0.03, 0.015 }, 1)
    w.gold1 = rule(deco, 1, GOLD, 1)
    w.gold2 = rule(deco, 2, GOLD, 1)
    w.inner = rule(deco, 5, GOLD_DIM, 1)
    -- the edge between sidebar and pages: a gold line in a dark groove
    local g = deco:CreateTexture(nil, "OVERLAY", nil, 3)
    g:SetColorTexture(0.05, 0.03, 0.015, 1)
    g:SetPoint("TOPRIGHT", frame.side, "TOPRIGHT", 1, -5); g:SetPoint("BOTTOMRIGHT", frame.side, "BOTTOMRIGHT", 1, 5); g:SetWidth(3)
    local gl = deco:CreateTexture(nil, "OVERLAY", nil, 4)
    gl:SetTexture(Theme.WHITE); rgb(gl, GOLD, 0.85)
    gl:SetPoint("TOPRIGHT", frame.side, "TOPRIGHT", 0, -5); gl:SetPoint("BOTTOMRIGHT", frame.side, "BOTTOMRIGHT", 0, 5); UI.Hair(gl, "v")
    w.groove = { g, gl }
    w.corners = corners(deco, 52)
    -- trims: under the header, above the footer
    w.trimTop = trim(deco, frame.header or frame.titleBox, "TOP", "BOTTOM", 2)
    w.trimBottom = frame.footer and trim(deco, frame.footer, "TOP", "TOP", 0) or {}
    -- the window buttons: the red classic button (close: its X in gold); their own paint runs
    -- first, Classic.ButtonLook paints over it (and hides its pieces when Classic is off)
    if frame.closeBtn then frame.closeBtn.danger = true end
    for _, b in ipairs({ frame.closeBtn, frame.minimizeBtn }) do
        local own = b.Paint
        b.Paint = function(self, hot)
            own(self, hot)
            UI.painting = true
            Classic.ButtonLook(self, hot, true)
            UI.painting = false
        end
    end
    Classic.PaintWindow()
end

function Classic.PaintWindow()
    local w = win
    if not w then return end
    local on = Classic.On()
    local f = w.frame
    for _, t in ipairs({ w.leather, w.side, w.sidePaper }) do t:SetShown(on) end
    w.deco:SetShown(on)
    -- the steel lines (and their running light) belong to the modern look
    if f.over then f.over:SetShown(not on) end
    if f.glowCool then f.glowCool:SetShown(not on) end
    if ns.Window and ns.Window.Lights and f:IsShown() then ns.Window.Lights(not on) end
    for _, b in ipairs({ f.closeBtn, f.minimizeBtn }) do if b and b.Paint then b:Paint(false) end end
end

-- after every theme change: pieces made when Classic comes on, shown or hidden
Theme.OnApply(function()
    if Classic.On() then
        Theme.EachSkin(Classic.Skinned)
        if Classic.pendingWindow then Classic.DressWindow(Classic.pendingWindow) end
    else
        for frame, d in pairs(dressed) do paint(frame, d) end
    end
    Classic.PaintWindow()
end)

-- /lg test perf: classic pieces made
function Classic.Stats()
    local n = 0
    for _ in pairs(dressed) do n = n + 1 end
    return n, win ~= nil
end
