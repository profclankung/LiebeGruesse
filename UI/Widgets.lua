-- Widget kit: dark cards, accent toggles, sliders, dropdowns and settings forms
local _, ns = ...
local UI = {}
ns.UI = UI
local Theme = ns.Theme
local WHITE = Theme.WHITE

local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }

function UI.Skin(frame, bg, border)
    -- (a rounded frame paints its own textures: the backdrop mixin would replace its colour functions)
    -- (design 2.0: a square box of pixel-exact pieces – the backdrop's 1 unit edge came
    -- out soft or broken at most UI scales)
    if not frame.lgRound then
        if frame.SetBackdrop then pcall(frame.SetBackdrop, frame, nil) end
        UI.RoundPixel(frame, 0)
    end
    if frame:GetParent() == UIParent then frame.lgOpaque = true end
    frame:SetBackdropColor(Theme.SkinColor(frame, bg or "panel"))
    frame:SetBackdropBorderColor(Theme.Color(border or "borderDim"))
    Theme.RegisterSkin(frame, bg or "panel", border or "borderDim")
    if ns.Classic then ns.Classic.Skinned(frame, bg or "panel") end
end

function UI.Panel(parent, bg, border)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Skin(f, bg, border)
    return f
end

-- head: titles/numbers font; big text (15+) uses it automatically
function UI.Text(parent, size, color, justify, flags, head)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    if head == nil then head = (size or 12) >= 15 end
    Theme.SetFont(fs, Theme.TextFont(head, size or 12), Theme.FontSize(size or 12), flags or "")
    fs:SetTextColor(Theme.Color(color or "text"))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    Theme.RegisterText(fs, size or 12, color or "text", flags, head)
    fs.isHead = head
    return fs
end

function UI.Fill(parent, color, layer)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    t:SetVertexColor(Theme.SkinColor(nil, color))
    Theme.RegisterFill(t, color)
    return t
end

-- Icon texture from Media\Icons, tinted with a color role
function UI.Icon(parent, name, size, color, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(Theme.Icon(name, size or 14))
    t:SetSize(size or 14, size or 14)
    t:SetVertexColor(Theme.Color(color or "textDim"))
    if color then Theme.RegisterFill(t, color) end
    -- whole screen pixels, on the pixel grid (a fractional size or place came out soft)
    t.lgSize = size or 14
    if UI.FitIcon then UI.FitIcon(t) end
    return t
end

---------------------------------------------------------------------------
-- the UI addon look for controls: rounded boxes (4 px corners, 1 px edge),
-- white edges and texts at set opacities, pill switches, round knobs
---------------------------------------------------------------------------
local SHAPES = "Interface\\AddOns\\LiebeGruesse\\Media\\Shapes\\"
UI.SHAPES = SHAPES
UI.LOOK = {
    button = { 0.071, 0.067, 0.067 },   -- grey buttons (#121111)
    dark = { 0.071, 0.067, 0.067 },     -- accent buttons, knob backs
    input = { 0.071, 0.067, 0.067 },    -- dropdowns and their menus
    box = { 0.071, 0.067, 0.067 },      -- number boxes
    check = { 0.122, 0.114, 0.114 },    -- check boxes (#1f1d1d)
    edge = { 0.267, 0.255, 0.251 },     -- field edge #444140
    edgeHot = { 0.467, 0.443, 0.427 },  -- field edge on hover #77716d
    btnEdge = { 0.365, 0.349, 0.345 },  -- button edge #5d5958
    btnText = { 0.890, 0.878, 0.867 },  -- button text #e3e0dd
    field = { 0.839, 0.827, 0.816 },    -- text in fields #d6d3d0
}
local LOOK = UI.LOOK
-- a texture of the shape set; m: corner size kept when the texture is stretched
function UI.Shape(tex, name, m)
    tex:SetTexture(SHAPES .. name)
    if m and tex.SetTextureSliceMargins then
        pcall(tex.SetTextureSliceMargins, tex, m, m, m, m)
        if tex.SetTextureSliceMode then pcall(tex.SetTextureSliceMode, tex, 0) end
    end
    return tex
end
-- turns a frame into a rounded box (radius r, default 4): fill and 1 px edge
-- built from pieces – straight parts as plain colour, the corners as quarter
-- circles – so it stays sharp at every size (a stretched texture got blurry).
-- The frame's SetBackdropColor / SetBackdropBorderColor colour fill and edge
-- (code and the theme that paint the old square backdrop keep working).
-- the sharp corner ring drawn for a radius (1 px at that radius; the nearest one made)
local RINGS = { 2, 3, 4, 5, 6, 8, 10, 12, 16 }
local function ringFor(r)
    local best = RINGS[1]
    for _, x in ipairs(RINGS) do if math.abs(x - r) < math.abs(best - r) then best = x end end
    return best
end
local QUAD = { { "TOPLEFT", 0, 0.5, 0, 0.5 }, { "TOPRIGHT", 0.5, 1, 0, 0.5 },
    { "BOTTOMLEFT", 0, 0.5, 0.5, 1 }, { "BOTTOMRIGHT", 0.5, 1, 0.5, 1 } }
-- Small radii (up to 5 units) are drawn pixel by pixel: a corner of R screen
-- pixels is built from 1 px rows on the pixel grid, the edge 1 px thick – no
-- scaled corner image the game smooths (soft, uneven corners). Rebuilt when
-- the size or the scale changes (UI.RoundRefresh after a window scale).
local roundFrames = setmetatable({}, { __mode = "k" })
-- left inset of each corner row (row 0 = the outer one) for a corner of R pixels
local insetCache = {}
local function insets(R)
    local t = insetCache[R]
    if t then return t end
    t = { [0] = R }
    for i = 1, R - 1 do t[i] = math.ceil(R - math.sqrt(R * R - (R - i) * (R - i)) - 1e-6) end
    insetCache[R] = t
    return t
end
local function screenPixel(frame)
    local s = frame:GetEffectiveScale() or 1
    local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
    if not ph or ph <= 0 or s <= 0 then return nil end
    return 768 / ph / s
end
-- coverage of each corner pixel (R x R, row 0 = the outer one, column 0 = the
-- outer one): fill = share inside the circle, edge = share of the 1 px ring.
-- Partly covered pixels are drawn at that opacity: the corner reads smooth
-- although every piece is a whole screen pixel (no scaled image, no blur).
local coverCache = {}
local function coverage(R)
    local c = coverCache[R]
    if c then return c end
    c = { fill = {}, edge = {} }
    local N = 6
    for j = 0, R - 1 do
        c.fill[j], c.edge[j] = {}, {}
        for i = 0, R - 1 do
            local inF, inE = 0, 0
            for sy = 0, N - 1 do
                for sx = 0, N - 1 do
                    local x = i + (sx + 0.5) / N - R
                    local y = j + (sy + 0.5) / N - R
                    local d = math.sqrt(x * x + y * y)
                    if d <= R then
                        inF = inF + 1
                        if d > R - 1 then inE = inE + 1 end
                    end
                end
            end
            c.fill[j][i] = inF / (N * N)
            c.edge[j][i] = inE / (N * N)
            -- tiny corners (1-2 px) stay hard: a half-lit pixel there read as a notch
            if R <= 2 then
                c.fill[j][i] = c.fill[j][i] >= 0.5 and 1 or 0
                c.edge[j][i] = c.edge[j][i] >= 0.5 and 1 or 0
            end
        end
    end
    coverCache[R] = c
    return c
end
local CORNERS = { { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }
-- a page that sets its own OnShow / OnSizeChanged later (SetScript drops hooks)
-- must not take the box's drawing with it: the hook is put back right after
local function keepHooks(self, script, fn)
    self.lgRawSetScript(self, script, fn)
    if (script == "OnShow" or script == "OnSizeChanged") and self.lgRoundBuild then self:HookScript(script, self.lgRoundBuild) end
end
local function pixelRound(frame, r, noEdge)
    local pool = { fill = {}, edge = {} }
    local colors = { fill = { 0, 0, 0, 1 }, edge = { 1, 1, 1, 1 } }
    local function tex(kind, i, cov)
        local list = pool[kind]
        local t = list[i]
        if not t then
            if kind == "fill" then t = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
            else t = frame:CreateTexture(nil, "BORDER", nil, 6) end
            t:SetColorTexture(1, 1, 1, 1)
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
            list[i] = t
        end
        t.lgCov = cov or 1
        local c = colors[kind]
        t:SetVertexColor(c[1], c[2], c[3], c[4] * t.lgCov)
        t:ClearAllPoints()
        t:Show()
        return t
    end
    local built
    local function build()
        -- only once it can be seen (its OnShow builds it): a box in a hidden tab or a
        -- page built in advance costs nothing; asking the size of a box that is
        -- being built made the game lay out the whole page again, box after box
        if not frame:IsVisible() then return end
        local px = screenPixel(frame) or 1
        local R = math.max(0, math.floor(r / px + 0.5))
        if R > 0 then
            local w, h = frame:GetSize()
            if w and h and w > 0 and h > 0 then R = math.min(R, math.floor(math.min(w, h) / px / 2)) end
        end
        local key = R .. "|" .. px
        if key == built then return end
        built = key
        local cv = coverage(R)
        local nf, ne = 0, 0
        local function F(cov) nf = nf + 1; return tex("fill", nf, cov) end
        local function E(cov) ne = ne + 1; return tex("edge", ne, cov) end
        local m = F()
        m:SetPoint("TOPLEFT", 0, -R * px); m:SetPoint("BOTTOMRIGHT", 0, R * px)
        for j = 0, R - 1 do
            -- the fully covered part of the row as one run, the rest pixel by pixel
            local k = R
            while k > 0 and cv.fill[j][k - 1] >= 0.999 do k = k - 1 end
            local y = j * px
            local t = F(); t:SetPoint("TOPLEFT", k * px, -y); t:SetPoint("TOPRIGHT", -k * px, -y); t:SetHeight(px)
            local b = F(); b:SetPoint("BOTTOMLEFT", k * px, y); b:SetPoint("BOTTOMRIGHT", -k * px, y); b:SetHeight(px)
            for i = 0, k - 1 do
                local f = cv.fill[j][i]
                if f > 0.02 then
                    for _, q in ipairs(CORNERS) do
                        local p = F(f); p:SetPoint(q[1], q[2] * i * px, q[3] * y); p:SetSize(px, px)
                    end
                end
            end
        end
        if not noEdge then
            local x0 = R * px
            local t = E(); t:SetPoint("TOPLEFT", x0, 0); t:SetPoint("TOPRIGHT", -x0, 0); t:SetHeight(px)
            local b = E(); b:SetPoint("BOTTOMLEFT", x0, 0); b:SetPoint("BOTTOMRIGHT", -x0, 0); b:SetHeight(px)
            local l = E(); l:SetPoint("TOPLEFT", 0, -x0); l:SetPoint("BOTTOMLEFT", 0, x0); l:SetWidth(px)
            local rr = E(); rr:SetPoint("TOPRIGHT", 0, -x0); rr:SetPoint("BOTTOMRIGHT", 0, x0); rr:SetWidth(px)
            for j = 0, R - 1 do
                for i = 0, R - 1 do
                    local e = cv.edge[j][i]
                    if e > 0.02 then
                        for _, q in ipairs(CORNERS) do
                            local p = E(e); p:SetPoint(q[1], q[2] * i * px, q[3] * j * px); p:SetSize(px, px)
                        end
                    end
                end
            end
        end
        for i = nf + 1, #pool.fill do pool.fill[i]:Hide() end
        for i = ne + 1, #pool.edge do pool.edge[i]:Hide() end
    end
    frame:HookScript("OnShow", build)
    frame:HookScript("OnSizeChanged", build)
    frame.lgRoundBuild = function() build() end
    if not frame.lgRawSetScript then frame.lgRawSetScript = frame.SetScript; frame.SetScript = keepHooks end
    roundFrames[frame] = true
    build()
    return pool.fill, pool.edge, colors
end
local iconTex = setmetatable({}, { __mode = "k" })
function UI.FitIcon(t)
    if not t.lgRawSize then
        -- a size set later (code that makes an icon bigger or smaller) is kept as its new size
        t.lgRawSize = t.SetSize
        t.SetSize = function(self, w, h)
            if w and h and math.abs(w - h) < 0.01 then self.lgSize = w; UI.FitIcon(self) else self.lgSize = nil; self.lgRawSize(self, w, h) end
        end
        iconTex[t] = true
    end
    if not t.lgSize then return end
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true); t:SetTexelSnappingBias(0) end
    local parent = t:GetParent()
    local px = parent and screenPixel(parent)
    if not px then t.lgRawSize(t, t.lgSize, t.lgSize); return end
    local n = math.max(1, math.floor(t.lgSize / px + 0.5))
    t.lgRawSize(t, n * px, n * px)
end
-- a hairline texture exactly one screen pixel thick, on the pixel grid ("h": its
-- height, "v": its width); 1 unit came out soft or vanished at many scales.
-- (anything but a texture keeps the plain 1 unit)
local hairTex = setmetatable({}, { __mode = "k" })
local function hairFit(t)
    local parent = t:GetParent()
    local px = parent and screenPixel(parent) or 1
    if hairTex[t] == "v" then t:SetWidth(px) else t:SetHeight(px) end
end
function UI.Hair(t, axis)
    if not t then return t end
    if not (t.GetObjectType and t:GetObjectType() == "Texture") then
        if axis == "v" then t:SetWidth(1) else t:SetHeight(1) end
        return t
    end
    hairTex[t] = axis == "v" and "v" or "h"
    t.lgHair = true
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    hairFit(t)
    return t
end
-- after a scale change: every rounded box redraws its pixels, icons take whole pixels again
function UI.RoundRefresh()
    for f in pairs(roundFrames) do
        if f.lgRoundBuild and f:IsVisible() then f.lgRoundBuild() end
    end
    for t in pairs(iconTex) do
        if t.lgSize and t:IsVisible() then UI.FitIcon(t) end
    end
    for t in pairs(hairTex) do hairFit(t) end
end

function UI.Round(frame, r, noEdge)
    if frame.lgRound then return frame end
    r = r or 3
    if frame.SetBackdrop then pcall(frame.SetBackdrop, frame, nil) end
    if r <= 16 then return UI.RoundPixel(frame, r, noEdge) end
    local fill, edge = {}, {}
    local function plain(list, layer, sub)
        local t = frame:CreateTexture(nil, layer, nil, sub)
        t:SetColorTexture(1, 1, 1, 1)
        list[#list + 1] = t
        return t
    end
    -- fill: a band across the middle, strips above and below, four round corners
    local mid = plain(fill, "BACKGROUND", -6)
    mid:SetPoint("TOPLEFT", 0, -r); mid:SetPoint("BOTTOMRIGHT", 0, r)
    local top = plain(fill, "BACKGROUND", -6)
    top:SetPoint("TOPLEFT", r, 0); top:SetPoint("TOPRIGHT", -r, 0); top:SetHeight(r)
    local bottom = plain(fill, "BACKGROUND", -6)
    bottom:SetPoint("BOTTOMLEFT", r, 0); bottom:SetPoint("BOTTOMRIGHT", -r, 0); bottom:SetHeight(r)
    for _, q in ipairs(QUAD) do
        local t = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        t:SetTexture(SHAPES .. "corner-fill-hd")
        t:SetTexCoord(q[2], q[3], q[4], q[5])
        t:SetSize(r, r)
        t:SetPoint(q[1])
        fill[#fill + 1] = t
    end
    if not noEdge then
        local e1 = plain(edge, "BORDER", 6); e1:SetPoint("TOPLEFT", r, 0); e1:SetPoint("TOPRIGHT", -r, 0); UI.Hair(e1)
        local e2 = plain(edge, "BORDER", 6); e2:SetPoint("BOTTOMLEFT", r, 0); e2:SetPoint("BOTTOMRIGHT", -r, 0); UI.Hair(e2)
        -- (the sides reach 0.4 r into the corners, where the arc is still straight up:
        -- on a pill, r = half the height, they had no length and a side showed a gap)
        local e3 = plain(edge, "BORDER", 6); e3:SetPoint("TOPLEFT", 0, -r * 0.6); e3:SetPoint("BOTTOMLEFT", 0, r * 0.6); UI.Hair(e3, "v")
        local e4 = plain(edge, "BORDER", 6); e4:SetPoint("TOPRIGHT", 0, -r * 0.6); e4:SetPoint("BOTTOMRIGHT", 0, r * 0.6); UI.Hair(e4, "v")
        for _, q in ipairs(QUAD) do
            local t = frame:CreateTexture(nil, "BORDER", nil, 6)
            t:SetTexture(SHAPES .. "corner-edge-" .. ringFor(r))
            t:SetTexCoord(q[2], q[3], q[4], q[5])
            t:SetSize(r, r)
            t:SetPoint(q[1])
            edge[#edge + 1] = t
        end
    end
    -- the edge one screen pixel thick and on the pixel grid (1 unit came out as a soft 2 px line)
    if #edge > 0 then
        for i = 1, 4 do
            local t = edge[i]
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
        end
        local function sharpen()
            local s = frame:GetEffectiveScale() or 1
            local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
            if not ph or ph <= 0 or s <= 0 then return end
            local px = 768 / ph / s
            edge[1]:SetHeight(px); edge[2]:SetHeight(px); edge[3]:SetWidth(px); edge[4]:SetWidth(px)
        end
        frame:HookScript("OnShow", sharpen)
        frame:HookScript("OnSizeChanged", sharpen)
        sharpen()
    end
    local fr, fg, fb, fa, er, eg, eb, ea = 0, 0, 0, 1, 1, 1, 1, 1
    frame.lgRound = { fill = fill, edge = edge }
    -- coloured by its page (not by the button look): a theme repaint keeps these colours
    frame.SetBackdropColor = function(_, cr, cg, cb, ca)
        if not UI.painting then frame.lgCustom = true end
        fr, fg, fb, fa = cr or 0, cg or 0, cb or 0, ca or 1
        fr, fg, fb = Theme.Warm(fr, fg, fb)
        for _, t in ipairs(fill) do t:SetVertexColor(fr, fg, fb, fa) end
    end
    frame.SetBackdropBorderColor = function(_, cr, cg, cb, ca)
        if not UI.painting then frame.lgCustom = true end
        er, eg, eb, ea = cr or 1, cg or 1, cb or 1, ca or 1
        er, eg, eb = Theme.Warm(er, eg, eb)
        for _, t in ipairs(edge) do t:SetVertexColor(er, eg, eb, ea) end
    end
    frame.GetBackdropColor = function() return fr, fg, fb, fa end
    frame.GetBackdropBorderColor = function() return er, eg, eb, ea end
    return frame
end
function UI.RoundPixel(frame, r, noEdge)
    frame.lgRadius = r
    local fill, edge, colors = pixelRound(frame, r, noEdge)
    frame.lgRound = { fill = fill, edge = edge }
    frame.SetBackdropColor = function(_, cr, cg, cb, ca)
        if not UI.painting then frame.lgCustom = true end
        local c = colors.fill
        c[1], c[2], c[3], c[4] = cr or 0, cg or 0, cb or 0, ca or 1
        c[1], c[2], c[3] = Theme.Warm(c[1], c[2], c[3])
        for _, t in ipairs(fill) do t:SetVertexColor(c[1], c[2], c[3], c[4] * (t.lgCov or 1)) end
    end
    frame.SetBackdropBorderColor = function(_, cr, cg, cb, ca)
        if not UI.painting then frame.lgCustom = true end
        local c = colors.edge
        c[1], c[2], c[3], c[4] = cr or 1, cg or 1, cb or 1, ca or 1
        c[1], c[2], c[3] = Theme.Warm(c[1], c[2], c[3])
        for _, t in ipairs(edge) do t:SetVertexColor(c[1], c[2], c[3], c[4] * (t.lgCov or 1)) end
    end
    frame.GetBackdropColor = function() local c = colors.fill; return c[1], c[2], c[3], c[4] end
    frame.GetBackdropBorderColor = function() local c = colors.edge; return c[1], c[2], c[3], c[4] end
    return frame
end
-- a card: rounded box in the panel colour with a faint edge (theme colours)
function UI.Card(parent, r, bg, border)
    local f = CreateFrame("Frame", nil, parent)
    UI.Round(f, r or 3)
    UI.Skin(f, bg or "panel", border or "borderDim")
    return f
end

-- a thin bar: faint track, fill from the left.  m:SetValue(0..1)  m:SetRole(role)
function UI.Meter(parent, h, role)
    local m = CreateFrame("Frame", nil, parent)
    m:SetHeight(h or 4)
    m.track = m:CreateTexture(nil, "BACKGROUND")
    m.track:SetColorTexture(1, 1, 1, 0.07)
    m.track:SetAllPoints()
    m.fill = UI.Fill(m, role or "accent", "ARTWORK")
    m.fill:SetPoint("TOPLEFT"); m.fill:SetPoint("BOTTOMLEFT")
    m.role, m.value = role or "accent", 0
    local function apply()
        local w = m:GetWidth() or 0
        m.fill:SetShown(m.value > 0 and w > 0)
        m.fill:SetWidth(math.max(1, w * m.value))
    end
    function m:SetValue(v)
        self.value = math.max(0, math.min(1, tonumber(v) or 0))
        apply()
    end
    function m:SetRole(r)
        if r == self.role then return end
        self.role = r
        self.fill:SetVertexColor(Theme.Color(r))
        Theme.RegisterFill(self.fill, r)
    end
    m:SetScript("OnSizeChanged", apply)
    return m
end

-- a rounded box of its own (no edge) inside a parent: colour with :SetBackdropColor
function UI.RoundFill(parent, r)
    local f = CreateFrame("Frame", nil, parent)
    UI.Round(f, r, true)
    return f
end
-- Title Case as the design 2.0 writes names and labels ("Close with Escape"):
-- first letters up, small words (and, of, the, …) down except at the start;
-- colour codes, textures and /commands stay as they are
local SMALL = { ["and"] = 1, ["or"] = 1, ["of"] = 1, ["the"] = 1, ["to"] = 1, ["a"] = 1, ["an"] = 1, ["in"] = 1, ["on"] = 1,
    ["for"] = 1, ["per"] = 1, ["by"] = 1, ["with"] = 1, ["at"] = 1, ["from"] = 1, ["vs"] = 1 }
function UI.TitleCase(s)
    if type(s) ~= "string" or s == "" then return s end
    local out, i, first = {}, 1, true
    local function plain(t)
        return (t:gsub("()([%a][%w'%-]*)", function(pos, w)
            local before = pos > 1 and t:sub(pos - 1, pos - 1) or ""
            if before == "/" or before:match("[%w']") then return w end
            local isFirst = first
            first = false
            if not isFirst and SMALL[w] then return w end
            return w:sub(1, 1):upper() .. w:sub(2)
        end))
    end
    while i <= #s do
        local p = s:find("|", i, true)
        if not p then out[#out + 1] = plain(s:sub(i)); break end
        if p > i then out[#out + 1] = plain(s:sub(i, p - 1)) end
        local c = s:sub(p + 1, p + 1)
        local e
        if c == "c" then e = p + 9
        elseif c == "T" or c == "A" or c == "H" then
            local q = s:find("|" .. (c == "T" and "t" or (c == "A" and "a" or "h")), p + 2, true)
            e = q and (q + 1) or #s
        else e = p + 1 end
        out[#out + 1] = s:sub(p, e)
        i = e + 1
    end
    return table.concat(out)
end
-- text on a solid accent fill: white, dark on a light accent (gold, lime, light blue)
function UI.OnAccent()
    local r, g, b = Theme.Color("accent")
    local lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    if lum > 0.7 then return 0.071, 0.067, 0.067 end
    return 1, 1, 1
end
-- white text / icon at an opacity (the theme may repaint the colour, the opacity stays)
local function whiteAt(region, a)
    if not region then return end
    if region.SetTextColor then region:SetTextColor(1, 1, 1) else region:SetVertexColor(1, 1, 1) end
    region:SetAlpha(a)
end
UI.WhiteAt = whiteAt

---------------------------------------------------------------------------
-- Motion: windows fade, menus unroll, bars glide, numbers count.
-- Presets (Appearance › Motion): off, relaxed (default), snappy.
-- Fades are AnimationGroups; glides, counts and unrolls share one driver
-- frame whose OnUpdate only runs while something moves (it hides itself
-- when the last tween ends) – nothing runs while the UI is idle.
---------------------------------------------------------------------------
local Motion = {}
UI.Motion = Motion
-- seconds per kind of motion; ease: the curve of glides and unrolls
-- ("soft": slow start and end, "back": quick with a small overshoot),
-- open: windows rise from `rise` of their size (scale) while they fade in
Motion.PRESETS = {
    relaxed = { fade = 0.28, out = 0.2, page = 0.26, unroll = 0.28, glide = 0.75, count = 0.95, open = 0.3,
        ease = "soft", smooth = "IN_OUT", rise = 0.96 },
    snappy = { fade = 0.1, out = 0.08, page = 0.09, unroll = 0.13, glide = 0.28, count = 0.32, open = 0.18,
        ease = "back", smooth = "OUT", rise = 0.9 },
}
Motion.ORDER = { "off", "relaxed", "snappy" }
Motion.DEFAULT = "relaxed"

function Motion.Preset()
    if Motion.forced then return Motion.forced end
    local t = ns.db and ns.db.settings and ns.db.settings.theme
    local key = t and t.motion or Motion.DEFAULT
    if key ~= "off" and not Motion.PRESETS[key] then key = Motion.DEFAULT end
    return key
end
function Motion.On() return Motion.Preset() ~= "off" end
-- runs fn with a given preset (previews of each preset side by side)
function Motion.Using(preset, fn, ...)
    local before = Motion.forced
    Motion.forced = preset
    local ok, err = pcall(fn, ...)
    Motion.forced = before
    if not ok and geterrorhandler then geterrorhandler()(err) end
end
-- duration of a kind of motion, nil while motion is off (or before the
-- first frame was drawn: Motion.ready)
function Motion.Time(kind)
    if not Motion.ready then return nil end
    local p = Motion.PRESETS[Motion.Preset()]
    return p and p[kind or "fade"]
end

-- easing curves (progress 0..1 -> 0..1); "back" overshoots a little
local EASE = {
    out = function(p) p = 1 - p; return 1 - p * p * p end,
    soft = function(p) return p < 0.5 and 4 * p * p * p or 1 - (-2 * p + 2) ^ 3 / 2 end,
    back = function(p) local c = 1.70158; p = p - 1; return 1 + (c + 1) * p * p * p + c * p * p end,
}
Motion.EASE = EASE
-- the preset's curve for shapes (unroll, glide, open); numbers never overshoot
function Motion.Ease()
    local p = Motion.PRESETS[Motion.Preset()]
    return EASE[p and p.ease or "out"] or EASE.out
end

-- tweens[owner][channel] = { from, to, dur, t, apply, done }
local tweens = setmetatable({}, { __mode = "k" })
-- The driver (no parent, so it also ticks with the UI hidden) runs one
-- OnUpdate on the first drawn frame to mark Motion.ready, then hides until
-- a tween starts.
local driver = CreateFrame("Frame")
local easeOut = EASE.out

function Motion.Step(elapsed)
    local list = {}
    for owner, chans in pairs(tweens) do
        for channel, tw in pairs(chans) do list[#list + 1] = { owner, channel, tw } end
    end
    for _, e in ipairs(list) do
        local owner, channel, tw = e[1], e[2], e[3]
        local chans = tweens[owner]
        if chans and chans[channel] == tw then
            if ns.Prof.on then ns.Prof.Add("tween", tostring(channel), 0) end
            tw.t = tw.t + (elapsed or 0)
            local p = tw.dur > 0 and math.min(1, tw.t / tw.dur) or 1
            local last = p >= 1
            tw.v = last and tw.to or (tw.from + (tw.to - tw.from) * (tw.ease or easeOut)(p))
            if last then
                chans[channel] = nil
                if not next(chans) then tweens[owner] = nil end
            end
            local ok, err = pcall(tw.apply, owner, tw.v, last, p)
            if not ok then
                if chans[channel] == tw then chans[channel] = nil end
                geterrorhandler()(err)
            elseif last and tw.done then
                ns.Safe(tw.done, owner)
            end
        end
    end
    if not next(tweens) then driver:Hide() end
end
ns.OnUpdate(driver, "Widgets.lua:199", function(_, elapsed)
    Motion.ready = true
    Motion.Step(elapsed)
end)
Motion.driver = driver

-- Runs apply(owner, value, last, progress) every frame from `from` to `to`
-- (eased out). Without a duration (motion off) the end value is applied at
-- once. ease: a curve (Motion.EASE / Motion.Ease()), eased out by default.
-- Returns true while it animates.
function Motion.Tween(owner, channel, from, to, dur, apply, done, ease)
    if not dur or dur <= 0 or from == to then
        Motion.Stop(owner, channel)
        apply(owner, to, true, 1)
        if done then done(owner) end
        return false
    end
    tweens[owner] = tweens[owner] or {}
    tweens[owner][channel] = { from = from, to = to, v = from, dur = dur, t = 0, apply = apply, done = done, ease = ease }
    apply(owner, from, false, 0)
    driver:Show()
    return true
end
-- finish = true applies the end value now
function Motion.Stop(owner, channel, finish)
    local chans = tweens[owner]
    local tw = chans and chans[channel]
    if not tw then return end
    chans[channel] = nil
    if not next(chans) then tweens[owner] = nil end
    if finish then pcall(tw.apply, owner, tw.to, true, 1) end
end
function Motion.Get(owner, channel)
    local chans = tweens[owner]
    return chans and chans[channel]
end
function Motion.Busy() return next(tweens) ~= nil end
function Motion.Count()
    local n = 0
    for _, chans in pairs(tweens) do for _ in pairs(chans) do n = n + 1 end end
    return n
end

-- fades on a frame: one AnimationGroup per frame, created on first use
local function fader(frame)
    local g = frame.lgFader
    if g then return g end
    g = frame:CreateAnimationGroup()
    g.alpha = g:CreateAnimation("Alpha")
    if g.alpha.SetSmoothing then g.alpha:SetSmoothing("OUT") end
    g:SetScript("OnFinished", function(self)
        local fn = self.after
        self.after = nil
        if fn then ns.Safe(fn, frame) end
    end)
    frame.lgFader = g
    return g
end
-- the preset's smoothing (soft in and out, or quick out)
local function smooth(g)
    local p = Motion.PRESETS[Motion.Preset()]
    if g.alpha.SetSmoothing then g.alpha:SetSmoothing(p and p.smooth or "OUT") end
end
local function stopFade(frame)
    local g = frame.lgFader
    if g and g.IsPlaying and g:IsPlaying() then g.after = nil; g:Stop() end
end

-- a frame that was just shown fades in (to the alpha it has)
function Motion.FadeIn(frame, kind)
    if not frame then return false end
    stopFade(frame)
    -- pages and tab contents: the cover (an alpha animation on a big frame is slow)
    -- (never an alpha animation on them: their subtree can be huge)
    if kind == "page" then
        local dur = Motion.Time("page")
        return dur ~= nil and frame:IsVisible() and Motion.Cover(frame, 1, 0, dur) or false
    end
    local dur = Motion.Time(kind or "fade")
    if not dur or not frame:IsVisible() then return false end
    local g = fader(frame)
    smooth(g)
    g.alpha:SetFromAlpha(0)
    g.alpha:SetToAlpha(frame:GetAlpha() or 1)
    g.alpha:SetDuration(dur)
    g:Play()
    return true
end
-- fades a shown frame out, then done(frame) (usually its own Hide)
function Motion.FadeOut(frame, done, kind)
    stopFade(frame)
    local dur = Motion.Time(kind or "out")
    if not dur or not frame:IsVisible() then
        if done then ns.Safe(done, frame) end
        return false
    end
    local g = fader(frame)
    smooth(g)
    g.alpha:SetFromAlpha(frame:GetAlpha() or 1)
    g.alpha:SetToAlpha(0)
    g.alpha:SetDuration(dur)
    g.after = done
    g:Play()
    if g.IsPlaying and not g:IsPlaying() then
        -- the client did not start it: close right away
        g.after = nil
        if done then ns.Safe(done, frame) end
        return false
    end
    return true
end
-- true while a fade-out runs on the frame
function Motion.Leaving(frame)
    local g = frame and frame.lgFader
    return g ~= nil and g.after ~= nil
end
-- calls a fade-out off (the frame stays)
function Motion.Stay(frame)
    local g = frame and frame.lgFader
    if g and g.after then stopFade(frame); return true end
    return false
end
-- hides a frame with a short fade (closing buttons)
function Motion.Hide(frame)
    if not frame or not frame:IsShown() then return end
    if not Motion.FadeOut(frame, function(f) f:Hide() end) then frame:Hide() end
end

-- Windows and pages fade with a cover: a flat piece in the window's own colour
-- over the frame that fades out (open) or in (close). The frame itself is never
-- animated – an animation on a window with its pages (thousands of frames and
-- texts) took seconds to start (/lg perf: Window.Show / Close 4.5 s).
local function bgOf(frame)
    local p = frame
    while p and p ~= UIParent do
        -- (a frame with see-through fill names its colour: the main window)
        if p.lgCoverColor then return p.lgCoverColor() end
        if p.GetBackdropColor then
            local ok, r, g, b, a = pcall(p.GetBackdropColor, p)
            if ok and r and (a or 0) >= 0.85 then return r, g, b end
        end
        p = p:GetParent()
    end
end
local function coverOf(frame)
    local c = frame.lgCover
    if not c then
        c = CreateFrame("Frame", nil, frame)
        c:SetAllPoints()
        c:EnableMouse(false)
        c.tex = c:CreateTexture(nil, "OVERLAY", nil, 7)
        c.tex:SetAllPoints()
        c:Hide()
        frame.lgCover = c
    end
    c:SetFrameStrata(frame:GetFrameStrata())
    c:SetFrameLevel(math.min(9000, (frame:GetFrameLevel() or 1) + 400))
    return c
end
-- from / to: cover opacity (1 = only the window colour shows); false when the
-- frame has no solid background to cover with
function Motion.Cover(frame, from, to, dur, done)
    local r, g, b = bgOf(frame)
    if not r or not dur then return false end
    local c = coverOf(frame)
    c.tex:SetColorTexture(r, g, b, 1)
    c:SetAlpha(from)
    c:Show()
    Motion.Tween(c, "cover", from, to, dur, function(f, v, last)
        f:SetAlpha(v)
        if last and to <= 0 then f:Hide() end
    end, function() if done then ns.Safe(done, frame) end end, Motion.Ease())
    return true
end
local function stopCover(frame)
    local c = frame and frame.lgCover
    if c then Motion.Stop(c, "cover"); c:Hide() end
end

function Motion.Open(frame)
    if not frame then return false end
    stopCover(frame)
    frame.lgClosing = nil
    stopFade(frame)
    local dur = Motion.Time("open")
    if not dur or not frame:IsVisible() then return false end
    -- (no solid background: it opens at once – never an alpha animation on a window)
    return Motion.Cover(frame, 1, 0, dur)
end
-- a window shown again while it closes stays
function Motion.CancelClose(frame)
    if frame and frame.lgClosing then frame.lgClosing = nil; stopCover(frame) end
end
-- closes a window: the cover fades in, then done(frame) – by default its own Hide
function Motion.Close(frame, done)
    if not frame then return false end
    done = done or function(f) f:Hide() end
    if not frame:IsShown() then return false end
    if frame.lgClosing then return true end   -- already closing
    stopFade(frame)
    local dur = Motion.Time("out")
    if not dur or not frame:IsVisible() then ns.Safe(done, frame); return false end
    frame.lgClosing = true
    if Motion.Cover(frame, 0, 1, dur, function(f)
        if not f.lgClosing then return end
        f.lgClosing = nil
        ns.Safe(done, f)
        stopCover(f)
    end) then return true end
    frame.lgClosing = nil
    ns.Safe(done, frame)
    return false
end

-- Scale of an element (scale sliders): glides to the new scale; with motion
-- off, while hidden or on the first call it is set at once
function Motion.GlideScale(f, to)
    if not f or not to then return end
    local tw = Motion.Get(f, "scale")
    if tw and math.abs(tw.to - to) < 0.0005 then return end
    local from = tw and tw.v or (f:GetScale() or 1)
    local dur = Motion.Time("glide")
    if not dur or not f:IsVisible() or math.abs(from - to) < 0.001 then
        Motion.Stop(f, "scale")
        f:SetScale(to)
        return
    end
    Motion.Tween(f, "scale", from, to, math.min(dur, 0.35), function(fr, v, last)
        fr:SetScale(last and to or math.max(0.05, v))
    end, nil, Motion.Ease())
end

-- a menu laid out at its full height (hung from its TOP points) unrolls downwards
function Motion.Unroll(frame, height)
    local dur = Motion.Time("unroll")
    if not dur or not height or height <= 8 or not frame:IsVisible() then
        Motion.Stop(frame, "unroll")
        frame:SetAlpha(1)
        return false
    end
    if frame.SetClipsChildren and not frame.lgClips then frame:SetClipsChildren(true); frame.lgClips = true end
    local h0 = math.min(8, height)
    return Motion.Tween(frame, "unroll", h0, height, dur, function(f, v, last, p)
        f:SetHeight(last and height or math.max(1, v))
        f:SetAlpha(last and 1 or math.min(1, 0.25 + (p or 0) * 1.5))
    end, nil, Motion.Ease())
end

-- Bar fills: width = full * frac; a new frac glides, a new full (resize) jumps.
-- key: what the bar shows (pooled rows) – a different key never glides.
function Motion.GlideWidth(tex, frac, full, minW, key)
    frac = math.max(0, math.min(1, tonumber(frac) or 0))
    full, minW = math.max(0, tonumber(full) or 0), minW or 1
    local old = tex.lgFrac
    local tw = Motion.Get(tex, "glide")
    if key ~= nil and tex.lgKey ~= key then old, tw = nil, nil end
    tex.lgFrac, tex.lgFull, tex.lgMin, tex.lgKey = frac, full, minW, key
    if tw and tw.to == frac then return true end   -- same target: keeps gliding (with the new width)
    if tw then old = tw.v end
    local dur = Motion.Time("glide")
    if dur and old and math.abs(old - frac) > 0.001 and tex:IsVisible() then
        return Motion.Tween(tex, "glide", old, frac, dur, function(t, v)
            t:SetWidth(math.max(t.lgMin or 1, (t.lgFull or 0) * math.min(1, v)))
        end, nil, Motion.Ease())
    end
    Motion.Stop(tex, "glide")
    tex:SetWidth(math.max(minW, full * frac))
    return false
end
-- StatusBar values glide to the new value
function Motion.GlideValue(bar, value)
    local tw = Motion.Get(bar, "value")
    local old = tw and tw.v or bar:GetValue()
    local dur = Motion.Time("glide")
    if dur and old and old ~= value and bar:IsVisible() then
        return Motion.Tween(bar, "value", old, value, dur, function(b, v) b:SetValue(v) end, nil, Motion.Ease())
    end
    Motion.Stop(bar, "value")
    bar:SetValue(value)
    return false
end

-- numbers in text: "1,234", "12.5", "-250", "45%" (anything else is plain text)
local function readNumber(text)
    if type(text) == "number" then text = tostring(text) end
    if type(text) ~= "string" then return nil end
    local sign, body, suffix = text:match("^([%+%-]?)(%d[%d,%.]*)(%%?)$")
    if not body or body:find("[,%.]$") then return nil end
    local commas = body:find(",", 1, true) ~= nil
    local plain = body:gsub(",", "")
    local int, frac = plain:match("^(%d+)%.?(%d*)$")
    if not int then return nil end
    local value = tonumber(plain)
    if not value then return nil end
    if sign == "-" then value = -value end
    return value, { decimals = #frac, commas = commas, plus = sign == "+", suffix = suffix }
end
local function writeNumber(v, f)
    local s
    if f.decimals > 0 then s = ("%." .. f.decimals .. "f"):format(math.abs(v)) else s = tostring(math.floor(math.abs(v) + 0.5)) end
    if f.commas then
        local int, rest = s:match("^(%d+)(.*)$")
        int = int:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
        s = int .. rest
    end
    local neg = v < 0 and s:find("[1-9]")
    return (neg and "-" or (f.plus and "+" or "")) .. s .. f.suffix
end
Motion.ReadNumber, Motion.WriteNumber = readNumber, writeNumber

-- A font string whose numbers count to each new value: fs:SetText("1,234")
-- counts from the number it showed before (only while it is on screen).
function Motion.CountingText(fs)
    if fs.lgRawSetText then return fs end
    local raw = fs.SetText
    fs.lgRawSetText = raw
    fs.SetText = function(self, text, ...)
        local value, f = readNumber(text)
        local tw = Motion.Get(self, "count")
        if value == nil then
            if tw then Motion.Stop(self, "count") end
            self.lgNum = nil
            return raw(self, text, ...)
        end
        local old = tw and tw.v or self.lgNum
        self.lgNum, self.lgNumFmt = value, f
        if tw and tw.to == value then return end
        local dur = Motion.Time("count")
        if dur and old and old ~= value and self:IsVisible() then
            Motion.Tween(self, "count", old, value, dur, function(s, v, last)
                raw(s, last and writeNumber(value, s.lgNumFmt) or writeNumber(v, s.lgNumFmt))
            end)
            return
        end
        if tw then Motion.Stop(self, "count") end
        return raw(self, text, ...)
    end
    return fs
end

-- Separate windows/popups (council window, dialogs, votes): always above
-- the main window, raised when shown or clicked; they rise and fade in when
-- they open (Motion.Open) and their cross closes them with a short fade
-- (frame.lgNoOpen = true: a window that animates itself).
function UI.Float(frame, strata)
    frame:SetFrameStrata(strata or "DIALOG")
    frame:SetToplevel(true)
    -- (design 2.0: the main window's look – background, steel line, square close button)
    if not frame.lgNoChrome and UI.Chrome then UI.Chrome(frame) end
    frame:SetClampedToScreen(true)
    frame:HookScript("OnShow", function(self)
        self:Raise()
        if not self.lgNoOpen then Motion.Open(self) end
    end)
    hooksecurefunc(frame, "Show", Motion.CancelClose)
    return frame
end

---------------------------------------------------------------------------
-- Square window buttons (design 2.0): dark fill, 1 px edge, accent edge on
-- hover – the same as the main window's close and fold buttons.
---------------------------------------------------------------------------
function UI.SquareLook(b, size)
    if size then b:SetSize(size, size) end
    if not b.lgRound then UI.Round(b, 3) end
    b.lgCustom = true
    local function paint(hot)
        UI.painting = true
        b:SetBackdropColor(0.114, 0.106, 0.102, 1)
        if hot then b:SetBackdropBorderColor(Theme.Color("accent")) else b:SetBackdropBorderColor(0.42, 0.408, 0.4, 1) end
        UI.painting = false
        if b.icon then b.icon:SetVertexColor(0.9, 0.89, 0.88) end
        if b.dots then for _, d in ipairs(b.dots) do d:SetVertexColor(0.9, 0.89, 0.88, hot and 1 or 0.8) end end
    end
    b:HookScript("OnEnter", function() paint(true) end)
    b:HookScript("OnLeave", function() paint(false) end)
    Theme.OnApply(function() paint(false) end)
    paint(false)
    return b
end

---------------------------------------------------------------------------
-- Window chrome of the design 2.0 for the addon's own windows (UI.Float): the
-- main window's background (dark umber, grain, vignette), a steel line under
-- the title bar with a light running along it, a square close button.
--   frame.lgTitleH: height of the title bar (else frame.head's, else 32)
--   frame.lgNoChrome: keep the old look (set before UI.Float)
---------------------------------------------------------------------------
local STEEL_D, STEEL_M = { 0.227, 0.251, 0.282 }, { 0.337, 0.4, 0.463 }
local SPARK = { 0.624, 0.714, 0.812 }
local function chromePixel(f)
    local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
    local s = f:GetEffectiveScale() or 1
    if not ph or ph <= 0 or s <= 0 then return 1 end
    return 768 / ph / s
end
UI.chromeFrames = setmetatable({}, { __mode = "k" })   -- (for /lg test shots)
function UI.Chrome(frame)
    if frame.lgChrome or frame.lgNoChrome then return frame end
    local c = {}
    frame.lgChrome = c
    UI.chromeFrames[frame] = true
    -- the window's own fill goes (the art below is the fill); the edge stays
    frame.lgOpaque = true
    if frame.SetBackdropColor then
        local set = frame.SetBackdropColor
        frame.SetBackdropColor = function(self, r, g, b) set(self, r, g, b, 0) end
        frame:SetBackdropColor(0, 0, 0)
    end
    local back = CreateFrame("Frame", nil, frame)
    back:SetPoint("TOPLEFT", 1, -1); back:SetPoint("BOTTOMRIGHT", -1, 1)
    back:SetFrameLevel(frame:GetFrameLevel())
    c.back = back
    local base = back:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetColorTexture(0.051, 0.043, 0.043, 1)
    base:SetAllPoints()
    local top = UI.VGradient(back, { 0.071, 0.063, 0.063, 1 }, { 0.071, 0.063, 0.063, 0 }, "BACKGROUND")
    top:SetDrawLayer("BACKGROUND", -7)
    top:SetAllPoints()
    local mottle = back:CreateTexture(nil, "BACKGROUND", nil, -5)
    mottle:SetTexture(SHAPES .. "mottle")
    mottle:SetVertexColor(0, 0, 0, 1)
    mottle:SetAllPoints()
    local grain = back:CreateTexture(nil, "BACKGROUND", nil, -4)
    grain:SetTexture(SHAPES .. "grain", "REPEAT", "REPEAT")
    grain:SetVertexColor(1, 0.9, 0.8, 0.06)
    grain:SetAllPoints()
    local vignette = back:CreateTexture(nil, "BORDER", nil, -8)
    vignette:SetTexture(SHAPES .. "vignette")
    vignette:SetVertexColor(0, 0, 0, 0.3)
    vignette:SetAllPoints()
    -- title bar: a faint shade, the steel line under it (1 screen pixel + shadow)
    local over = CreateFrame("Frame", nil, frame)
    over:SetAllPoints()
    over:SetFrameLevel(frame:GetFrameLevel() + 2)
    c.over = over
    local shade = UI.VGradient(back, { 0.047, 0.039, 0.039, 0.8 }, { 0, 0, 0, 0.25 }, "BACKGROUND")
    shade:SetDrawLayer("BACKGROUND", -3)
    local shadow = over:CreateTexture(nil, "ARTWORK", nil, 1)
    shadow:SetColorTexture(0, 0, 0, 1)
    local line = over:CreateTexture(nil, "ARTWORK", nil, 3)
    line:SetTexture(Theme.WHITE)
    for _, t in ipairs({ shadow, line }) do if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end end
    if line.SetGradient and CreateColor then
        line:SetGradient("HORIZONTAL", CreateColor(STEEL_D[1], STEEL_D[2], STEEL_D[3], 0.5), CreateColor(STEEL_M[1], STEEL_M[2], STEEL_M[3], 1))
    else
        line:SetVertexColor(STEEL_M[1], STEEL_M[2], STEEL_M[3], 0.8)
    end
    -- the light: a short spark running along the line now and then
    local clip = CreateFrame("Frame", nil, over)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local spark = CreateFrame("Frame", nil, clip)
    local halves = {}
    for j = 1, 2 do
        local t = spark:CreateTexture(nil, "OVERLAY")
        t:SetTexture(Theme.WHITE)
        local a1, a2 = j == 1 and 0 or 0.55, j == 1 and 0.55 or 0
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(SPARK[1], SPARK[2], SPARK[3], a1), CreateColor(SPARK[1], SPARK[2], SPARK[3], a2))
        else
            t:SetVertexColor(SPARK[1], SPARK[2], SPARK[3], 0.3)
        end
        halves[j] = t
    end
    local anim = spark:CreateAnimationGroup()
    local move = anim:CreateAnimation("Translation")
    ns.Loop(anim, "REPEAT", "Widgets.lua: window light")
    local DASH = 56
    local function layout()
        local W = frame:GetWidth() or 0
        if W <= 0 then return end
        local px = chromePixel(frame)
        local h = frame.lgTitleH or (frame.head and frame.head.GetHeight and frame.head:GetHeight()) or 32
        local T = frame:GetTop() or 0
        -- on a whole screen pixel (counted from the screen, as the main window does)
        local y = T - math.floor((T - h) / px + 0.5) * px
        shade:ClearAllPoints(); shade:SetPoint("TOPLEFT", 0, 0); shade:SetPoint("TOPRIGHT", 0, 0); shade:SetHeight(math.max(1, y))
        line:ClearAllPoints(); line:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -y); line:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -y); line:SetHeight(px)
        shadow:ClearAllPoints(); shadow:SetPoint("TOPLEFT", line, "BOTTOMLEFT"); shadow:SetPoint("TOPRIGHT", line, "BOTTOMRIGHT"); shadow:SetHeight(px)
        clip:ClearAllPoints(); clip:SetPoint("TOPLEFT", line, "TOPLEFT"); clip:SetPoint("TOPRIGHT", line, "TOPRIGHT"); clip:SetHeight(px)
        spark:SetSize(DASH, px)
        halves[1]:ClearAllPoints(); halves[1]:SetPoint("LEFT"); halves[1]:SetSize(DASH / 2, px)
        halves[2]:ClearAllPoints(); halves[2]:SetPoint("RIGHT"); halves[2]:SetSize(DASH / 2, px)
        spark:ClearAllPoints(); spark:SetPoint("TOPLEFT", clip, "TOPLEFT", -DASH, 0)
        move:SetOffset(W + DASH, 0)
        local dur = (W + DASH) / 110
        move:SetDuration(dur)
        move:SetStartDelay(math.max(0, 8 - dur))
        -- the frame's own head fill: the shade replaces it
        if frame.head and frame.head.SetAlpha then frame.head:SetAlpha(0) end
        local tiles = math.max(1, (chromePixel(frame) > 0) and (1 / chromePixel(frame)) or 1)
        grain:SetTexCoord(0, (back:GetWidth() or 0) * tiles / 256, 0, (back:GetHeight() or 0) * tiles / 256)
    end
    c.layout = layout
    frame:HookScript("OnSizeChanged", layout)
    frame:HookScript("OnShow", function()
        layout()
        if UI.Motion and UI.Motion.On and UI.Motion.On() then anim:Stop(); anim:Play() end
    end)
    frame:HookScript("OnHide", function() anim:Stop() end)
    if frame.HookScript then frame:HookScript("OnDragStop", layout) end
    -- the close button: square like the main window's (after the window built its parts)
    ns.After(0, function()
        local x = frame.closeX or frame.close or frame.closeBtn
        if x and x.GetObjectType and x:GetObjectType() == "Button" and not x.lgSquare then
            x.lgSquare = true
            UI.SquareLook(x, math.max(20, math.min(24, x:GetWidth() or 20)))
        end
        if frame.moreX and not frame.moreX.lgSquare then
            frame.moreX.lgSquare = true
            UI.SquareLook(frame.moreX, math.max(20, math.min(24, (frame.closeX or frame.moreX):GetWidth() or 20)))
        end
        layout()
    end)
    layout()
    return frame
end

-- Stat tile: icon in the accent colour and a small upper-case label on top,
-- a big number below; flat dark fill with a faint edge.
--   local t = UI.StatTile(parent, icon, label)   t.value:SetText("12")   t.cmp (right, optional text)
function UI.StatTile(parent, icon, label)
    local t = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(t, 3)
    -- a card of the design 2.0: #222020 with a #2e2a29 edge
    t:SetBackdropColor(0.133, 0.125, 0.125, 1)
    t:SetBackdropBorderColor(0.180, 0.165, 0.161, 1)
    t.icon = UI.Icon(t, icon or "star", 15, "accent")
    t.icon:SetPoint("TOPLEFT", 14, -12)
    t.label = UI.Text(t, 11, "muted", nil, nil, true)
    -- one line beside the icon (both anchors on the same height)
    t.label:SetPoint("TOPLEFT", t, "TOPLEFT", 37, -13)
    t.label:SetPoint("TOPRIGHT", t, "TOPRIGHT", -10, -13)
    t.label:SetText(ns.Upper(label or ""))
    t.value = Motion.CountingText(UI.Text(t, 24, "text", nil, nil, true))   -- numbers count (Motion)
    t.value:SetPoint("BOTTOMLEFT", 14, 10)
    t.cmp = UI.Text(t, 11, "accent", "RIGHT")
    t.cmp:SetPoint("BOTTOMRIGHT", -12, 12)
    return t
end

-- Inline icon for font strings: UI.Glyph("star", "gold", 14) -> "|T...|t"
local GLYPH_PATH = "Interface\\AddOns\\LiebeGruesse\\Media\\Icons\\"
function UI.Glyph(name, role, size)
    local r, g, b = Theme.Color(role or "textDim")
    size = size or 14
    local path, dim = Theme.IconFile(name, size)
    return ("|T%s.tga:%d:%d:0:0:%d:%d:0:%d:0:%d:%d:%d:%d|t"):format(path, size, size, dim, dim, dim, dim,
        math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

-- Horizontal fade from a color role to transparent
function UI.Gradient(parent, role, alpha, layer)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    local function apply()
        local r, g, b = Theme.Color(role)
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(r, g, b, alpha or 0.35), CreateColor(r, g, b, 0))
        elseif t.SetGradientAlpha then
            t:SetGradientAlpha("HORIZONTAL", r, g, b, alpha or 0.35, r, g, b, 0)
        else
            t:SetVertexColor(r, g, b, (alpha or 0.35) / 2)
        end
    end
    apply()
    Theme.OnApply(apply)
    return t
end

-- Vertical fade between two colors {r,g,b,a} (top -> bottom)
function UI.VGradient(parent, top, bottom, layer)
    -- no SetGradient: this client draws its gradients far too dark. A ramp
    -- picture (alpha 0 at the top row .. 1 at the bottom) cut to the wanted
    -- alpha range does the same with one colour; two colours are mixed
    -- towards the stronger end (all gradients here are nearly one colour)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    local a1, a2 = top[4] or 1, bottom[4] or 1
    local hi = math.max(a1, a2)
    if hi <= 0 then t:SetColorTexture(0, 0, 0, 0); return t end
    local w1 = a1 / (a1 + a2)
    local r = top[1] * w1 + bottom[1] * (1 - w1)
    local g = top[2] * w1 + bottom[2] * (1 - w1)
    local b = top[3] * w1 + bottom[3] * (1 - w1)
    if math.abs(a1 - a2) < 0.001 then
        t:SetColorTexture(r, g, b, hi)
    else
        t:SetTexture(SHAPES .. "ramp")
        -- v = alpha / hi (half a texel in from both ends)
        local function v(a) return (0.5 + (a / hi) * 254) / 256 end
        t:SetTexCoord(0, 1, v(a1), v(a2))
        t:SetVertexColor(r, g, b, hi)
    end
    return t
end

-- Corner brackets (two 1px strokes per corner). The flat look (1.0.94) draws
-- none; pass force = true for a frame that still wants them.
function UI.Corners(parent, size, role, layer, force)
    if not force then return {} end
    size, role = size or 7, role or "bronze"
    local corners = {}
    for _, spec in ipairs({ { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }) do
        local point, sx, sy = spec[1], spec[2], spec[3]
        local h = UI.Fill(parent, role, layer or "OVERLAY")
        h:SetSize(size, 1)
        h:SetPoint(point, parent, point, -sx, -sy)
        local v = UI.Fill(parent, role, layer or "OVERLAY")
        v:SetSize(1, size)
        v:SetPoint(point, parent, point, -sx, -sy)
        corners[#corners + 1] = h
        corners[#corners + 1] = v
    end
    return corners
end

-- Card title: small upper-case text in the muted colour and a thin rule to the
-- right (up to rightAnchor when given). Returns the font string.
function UI.CardTitle(card, text, rightAnchor, y)
    y = y or -10
    -- small upper-case title like the settings sections (the diamond stays hidden)
    local d = UI.Fill(card, "bronze", "ARTWORK")
    d:SetSize(5, 5)
    d:SetPoint("TOPLEFT", 14, y - 4)
    d:Hide()
    local fs = UI.Text(card, 12, "muted", nil, nil, true)
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(ns.Upper(text or ""))
    local rule = UI.Fill(card, "borderDim", "ARTWORK")
    UI.Hair(rule)
    rule:SetPoint("LEFT", fs, "RIGHT", 10, 0)
    if rightAnchor then rule:SetPoint("RIGHT", rightAnchor, "LEFT", -8, 0) else rule:SetPoint("RIGHT", card, "TOPRIGHT", -12, y - 7) end
    fs.rule, fs.diamond = rule, d
    UI.Corners(card)
    return fs
end

function UI.Tooltip(owner, title, lines)
    ns.TipOwner(owner, "ANCHOR_RIGHT")
    local tr, tg, tb = Theme.Color("text")
    GameTooltip:SetText(title or "", tr, tg, tb)
    local r, g, b = Theme.Color("textDim")
    -- a bare string is one line (UI.Button .tip is a list, UI.IconButton .tip a string)
    if type(lines) == "string" then lines = { lines } end
    -- ({ left, right }: two columns – a name and what is about it)
    for _, line in ipairs(lines or {}) do
        if type(line) == "table" then GameTooltip:AddDoubleLine(line[1] or "", line[2] or "", r, g, b, r, g, b)
        else GameTooltip:AddLine(line, r, g, b, true) end
    end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
-- grey button: dark fill, white edge 0.3, white text 0.55 (hover 0.45 / 0.7);
-- accent button: darker fill, accent edge and text 0.7 (hover 1)
local paintLook
local function paintButton(b, hot)
    UI.painting = true
    local ok, err = pcall(paintLook, b, hot)
    UI.painting = false
    if not ok then error(err, 0) end
end
function paintLook(b, hot)
    local on = b:IsEnabled()
    local h = hot and on
    if ns.Classic and ns.Classic.ButtonLook(b, h, on) then return end
    if b.lgFilled then
        -- filled: the one thing to click in a row (the picked look of the segments)
        local r, g, bl = Theme.Color("accent")
        local k = h and 1 or 0.86
        b:SetBackdropColor(r * k, g * k, bl * k, on and 1 or 0.3)
        b:SetBackdropBorderColor(r, g, bl, on and 1 or 0.3)
        local tr, tg, tb = UI.OnAccent()
        if b.label then b.label:SetTextColor(tr, tg, tb); b.label:SetAlpha(on and 1 or 0.4) end
        if b.icon then b.icon:SetVertexColor(tr, tg, tb); b.icon:SetAlpha(on and 1 or 0.4) end
        return
    end
    if b.lgAccent then
        -- accent: a 6 % accent fill on the dark field, accent edge and text
        local r, g, bl = Theme.Color("accent")
        local d = LOOK.dark
        local k = h and 0.12 or 0.06
        b:SetBackdropColor(d[1] + (r - d[1]) * k, d[2] + (g - d[2]) * k, d[3] + (bl - d[3]) * k, 1)
        b:SetBackdropBorderColor(r, g, bl, not on and 0.3 or 1)
        if b.label then b.label:SetTextColor(r, g, bl); b.label:SetAlpha(not on and 0.3 or 1) end
        if b.icon then b.icon:SetVertexColor(r, g, bl); b.icon:SetAlpha(not on and 0.3 or 1) end
        return
    end
    b:SetBackdropColor(LOOK.button[1], LOOK.button[2], LOOK.button[3], 1)
    if h and b.danger then
        local r, g, bl = Theme.Color("bad")
        b:SetBackdropBorderColor(r, g, bl, 0.8)
    else
        local e = h and LOOK.edgeHot or LOOK.btnEdge
        b:SetBackdropBorderColor(e[1], e[2], e[3], not on and 0.5 or 1)
    end
    if b.label then
        local t = LOOK.btnText
        b.label:SetTextColor(h and 1 or t[1], h and 1 or t[2], h and 1 or t[3])
        b.label:SetAlpha(not on and 0.35 or 1)
    end
    -- an icon with its own colour (b.iconColor, e.g. a padlock: red locked, green open)
    if b.icon and b.iconColor then
        local r, g, bl = Theme.Color(b.iconColor)
        b.icon:SetVertexColor(r, g, bl)
        b.icon:SetAlpha(not on and 0.3 or (h and 1 or 0.85))
    elseif b.icon and not b.danger then whiteAt(b.icon, not on and 0.25 or (h and 0.8 or 0.55)) end
end
UI.PaintButton = paintButton

function UI.Button(parent, text, width, height, onClick, icon)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width or 100, height or 24)
    UI.Round(b)
    b.label = UI.Text(b, 12, "text", "CENTER")
    b.label:SetPoint("CENTER", icon and 8 or 0, 0)
    b.label:SetText(text or "")
    if icon then
        b.icon = UI.Icon(b, icon, 13, "textDim")
        b.icon:SetPoint("RIGHT", b.label, "LEFT", -6, 0)
    end
    b:SetScript("OnEnter", function(self)
        paintButton(self, true)
        if self.tip then UI.Tooltip(self, self.tipTitle or self.label:GetText(), self.tip) end
    end)
    b:SetScript("OnLeave", function(self)
        paintButton(self, false)
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self, ...) if onClick then ns.Safe(onClick, self, ...) end end)
    -- the text never spills over the edge: a button only ever grows to fit its label
    function b:NeededWidth()
        local t = self.label:GetText()
        if not t or t == "" or not self.label:IsShown() then return 0 end
        return math.ceil((self.label:GetStringWidth() or 0) + (self.icon and 19 or 0) + 24)
    end
    function b:FitText()
        if self.noFit then return end
        local need = self:NeededWidth()
        if need > (self:GetWidth() or 0) then self:SetWidth(need) end
    end
    function b:SetText(t) self.label:SetText(t); self:FitText() end
    hooksecurefunc(b, "Disable", function(self) paintButton(self, false) end)
    hooksecurefunc(b, "Enable", function(self) paintButton(self, false) end)
    hooksecurefunc(b, "SetEnabled", function(self) paintButton(self, false) end)
    -- (a button its page coloured itself keeps those colours: lgCustom)
    Theme.OnApply(function() if not b.lgCustom then paintButton(b, false) end; b:FitText() end)
    paintButton(b, false)
    b:FitText()
    return b
end

-- Main action of a window (e.g. Close in the footer): accent edge and text,
-- brighter on hover
function UI.AccentButton(b)
    if not b.lgRound then UI.Round(b) end
    b.lgAccent = true
    paintButton(b, false)
    if not b.lgAccentHooked then
        b.lgAccentHooked = true
        b:HookScript("OnEnter", function(self) paintButton(self, true) end)
        b:HookScript("OnLeave", function(self) paintButton(self, false) end)
        Theme.OnApply(function() paintButton(b, false) end)
    end
    return b
end

-- Small square icon button (header controls)
function UI.IconButton(parent, icon, size, onClick, danger)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(size or 26, size or 26)
    UI.Round(b)
    b.danger = danger
    b.icon = UI.Icon(b, icon, math.floor((size or 26) * 0.55), danger and "bad" or "textDim")
    b.icon:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        paintButton(self, true)
        local tip, lines = self.tip, self.tipLines
        -- (a list like UI.Button's .tip: its first line is the title)
        if type(tip) == "table" then
            lines = lines or { unpack(tip, 2) }
            tip = tip[1]
        end
        if tip then UI.Tooltip(self, tip, lines) end
    end)
    b:SetScript("OnLeave", function(self) paintButton(self, false); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, ...) if onClick then ns.Safe(onClick, self, ...) end end)
    Theme.OnApply(function() if not b.lgCustom then paintButton(b, false) end end)
    paintButton(b, false)
    return b
end

---------------------------------------------------------------------------
-- Flash: a frame (accent frame or fill) pulses and fades out – shows where a
-- search result is. Uses an animation group, no OnUpdate.
---------------------------------------------------------------------------
-- the mark lasts about 5 s in all (pulses, hold, fade)
UI.FLASH_TIME = 5
UI.FLASH_HOLD = 2.9
-- The cross at the top right of a window (every window of the addon can be closed)
-- and a "⋮" menu left of it. onClose decides what closing means (default: hide
-- the frame). The menu holds frame.lgMenu(entries) (a window's own entries,
-- added to the list), reset position / size (UI.RememberPosition /
-- UI.Resizable) and Close. Things placed left of the cross go left of frame.moreX.
function UI.WindowMenu(frame, close)
    local L = ns.L
    local entries = {}
    if frame.lgMenuTitle then entries[1] = { title = frame.lgMenuTitle } end
    if frame.lgMenu then ns.Safe(frame.lgMenu, entries) end
    local resets = {}
    if frame.lgPosKey then
        resets[#resets + 1] = { text = L.MOVE_RESET, func = function()
            UI.ResetWindowPosition(frame, frame.lgPosKey, frame.lgPosDefault)
        end }
    end
    if frame.lgSizeReset then resets[#resets + 1] = { text = L.WIN_RESET_SIZE, func = frame.lgSizeReset } end
    if #resets > 0 then
        if #entries > 0 then entries[#entries + 1] = { divider = true } end
        for _, e in ipairs(resets) do entries[#entries + 1] = e end
    end
    if #entries > 0 then entries[#entries + 1] = { divider = true } end
    entries[#entries + 1] = { text = L.CLOSE, color = "bad", func = close }
    return entries
end
function UI.CloseX(frame, onClose, size, x, y)
    local function close()
        -- the window fades out first; onClose then runs as its hiding
        Motion.Close(frame, function() if onClose then ns.Safe(onClose) else frame:Hide() end end)
    end
    local b = UI.IconButton(frame, "x", size or 18, close)
    b:SetPoint("TOPRIGHT", x or -8, y or -8)
    b.tip = ns.L.CLOSE
    b:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
    frame.closeX = b
    local more = UI.MoreButton(frame, function() UI.ContextMenu(UI.WindowMenu(frame, close)) end, nil, size or 18)
    more:SetPoint("RIGHT", b, "LEFT", -2, 0)
    more:SetFrameLevel(b:GetFrameLevel())
    frame.moreX = more
    -- (design 2.0: two small square buttons)
    UI.SquareLook(b, size or 18)
    UI.SquareLook(more, size or 18)
    b.lgSquare, more.lgSquare = true, true
    more:ClearAllPoints()
    more:SetPoint("RIGHT", b, "LEFT", -3, 0)
    return b
end

function UI.Flash(f, restart)
    if not f then return end
    if f.flashAnim and f.flashAnim:IsPlaying() and not restart then return end
    if not f.flashAnim then
        local g = f:CreateAnimationGroup()
        local function step(from, to, dur, order)
            local a = g:CreateAnimation("Alpha")
            if a.SetFromAlpha then a:SetFromAlpha(from); a:SetToAlpha(to) elseif a.SetChange then a:SetChange(to - from) end
            a:SetDuration(dur)
            a:SetOrder(order)
        end
        -- two pulses, then it stays marked for a while and fades out slowly
        step(0, 1, 0.18, 1); step(1, 0.35, 0.35, 2); step(0.35, 1, 0.35, 3); step(1, 0.35, 0.35, 4); step(0.35, 1, 0.35, 5)
        step(1, 1, UI.FLASH_HOLD, 6); step(1, 0, 0.5, 7)
        g:SetScript("OnFinished", function() f:Hide(); f:SetAlpha(1) end)
        f.flashAnim = g
    end
    f:Show()
    f.flashAnim:Stop()
    f.flashAnim:Play()
end

---------------------------------------------------------------------------
-- Page search over sub tabs: every tab is searched, the tabs show their
-- number of hits, and when the open tab has none the first tab with hits opens.
--   tabs[key].SearchHits(q) -> n   tabs[key].SearchApply(q)   (both optional)
---------------------------------------------------------------------------
function UI.TabSearch(bar, tabs, query)
    local q = (query or ""):find("%S") and query or ""
    local hits, total = {}, 0
    for _, b in ipairs(bar.buttons) do
        local t = tabs[b.key]
        local n = (q ~= "" and t and t.SearchHits) and (ns.Try(t.SearchHits, q) or 0) or 0
        if type(n) ~= "number" then n = 0 end
        hits[b.key] = n
        total = total + n
        bar:SetHits(b.key, q ~= "" and n or nil)
    end
    if q ~= "" and (hits[bar.current] or 0) == 0 then
        for _, b in ipairs(bar.buttons) do
            if hits[b.key] > 0 then bar:Select(b.key); break end
        end
    end
    local t = tabs[bar.current]
    if t and t.SearchApply then ns.Safe(t.SearchApply, q) end
    return total
end

---------------------------------------------------------------------------
-- Empty state: icon in a small bronze-framed tile, a line of text and a hint
--   local e = UI.Empty(parent); e:Set(icon, text, hint); e:SetPoint(...)
---------------------------------------------------------------------------
function UI.Empty(parent, width)
    local e = CreateFrame("Frame", nil, parent)
    e:SetSize(width or 380, 110)
    e.tile = UI.Panel(e, "input", "bronzeDim")
    e.tile:SetSize(44, 44)
    e.tile:SetPoint("TOP", 0, 0)
    UI.Corners(e.tile, 6)
    e.icon = UI.Icon(e.tile, "dot", 20, "bronze")
    e.icon:SetPoint("CENTER")
    e.text = UI.Text(e, 13, "textDim", "CENTER")
    e.text:SetPoint("TOP", e.tile, "BOTTOM", 0, -12)
    e.text:SetWidth(width or 380)
    e.text:SetWordWrap(true)
    e.hint = UI.Text(e, 11, "muted", "CENTER")
    e.hint:SetPoint("TOP", e.text, "BOTTOM", 0, -6)
    e.hint:SetWidth(width or 380)
    e.hint:SetWordWrap(true)
    function e:Set(icon, text, hint)
        Theme.SetIcon(self.icon, icon or "dot")
        self.text:SetText(text or "")
        self.hint:SetText(hint or "")
        self.hint:SetShown((hint or "") ~= "")
    end
    -- little room (a short list): only the text, no icon tile
    function e:SetCompact(on)
        self.tile:SetShown(not on)
        self.text:ClearAllPoints()
        if on then self.text:SetPoint("TOP", 0, 0) else self.text:SetPoint("TOP", self.tile, "BOTTOM", 0, -12) end
    end
    function e:SetTextWidth(w)
        self:SetWidth(w)
        self.text:SetWidth(w)
        self.hint:SetWidth(w)
    end
    return e
end

-- small search mark in the top right corner of a frame (after the flash);
-- ns.Window.SetMark hides it again with the next click in the window
function UI.Pin(parent)
    if parent.searchPin then return parent.searchPin end
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(12, 12)
    p:SetPoint("TOPRIGHT", -3, -2)
    p:SetFrameLevel(parent:GetFrameLevel() + 8)
    -- engraved style: accent diamond with a light centre
    p.bg = UI.Fill(p, "accent", "ARTWORK")
    p.bg:SetSize(8, 8)
    p.bg:SetPoint("CENTER")
    if p.bg.SetRotation then p.bg:SetRotation(math.rad(45)) end
    p.dot = UI.Fill(p, "text", "OVERLAY")
    p.dot:SetSize(2, 2)
    p.dot:SetPoint("CENTER")
    p:Hide()
    parent.searchPin = p
    return p
end

-- the empty state for a search without a match
function UI.EmptySearch(e, query)
    e:Set("search", ns.L.SEARCH_NOTHING:format(query or ""), ns.L.SEARCH_NOTHING_HINT)
end

---------------------------------------------------------------------------
-- Inputs
---------------------------------------------------------------------------
function UI.EditBox(parent, width, height, placeholder)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(width or 160, height or 24)
    -- the UI addon look: dark rounded field, white edge 0.2 (0.4 while typing or hovered)
    UI.Round(e, 3)
    local E, EH = LOOK.edge, LOOK.edgeHot
    e:SetBackdropColor(0.098, 0.094, 0.094, 1)
    e:SetBackdropBorderColor(E[1], E[2], E[3], 1)
    e:HookScript("OnEnter", function(self) if not self:HasFocus() then self:SetBackdropBorderColor(EH[1], EH[2], EH[3], 1) end end)
    e:HookScript("OnLeave", function(self) if not self:HasFocus() then self:SetBackdropBorderColor(E[1], E[2], E[3], 1) end end)
    Theme.SetFont(e, Theme.Font(), Theme.FontSize(12), "")
    e:SetTextColor(Theme.Color("text"))
    Theme.RegisterText(e, 12, nil, "")
    e:SetTextInsets(8, 8, 0, 0)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); if self.onEnter then ns.Safe(self.onEnter, self) end end)
    e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(Theme.Color("accent")) end)
    e:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(E[1], E[2], E[3], 1)
        if self.onCommit then ns.Safe(self.onCommit, self) end
    end)
    if placeholder then
        e.placeholder = UI.Text(e, 12, "muted")
        e.placeholder:SetPoint("LEFT", 8, 0)
        e.placeholder:SetPoint("RIGHT", -8, 0)
        e.placeholder:SetText(placeholder)
    end
    e:SetScript("OnTextChanged", function(self, user)
        if self.placeholder then self.placeholder:SetShown(self:GetText() == "") end
        if self.onChange then ns.Safe(self.onChange, self, self:GetText(), user) end
    end)
    return e
end

-- Switch: accent track with a light knob when on
function UI.Toggle(parent, get, set)
    local t = CreateFrame("Button", nil, parent, "BackdropTemplate")
    t:SetSize(35, 18)
    -- the UI addon's switch: pill track (grey 0.65 -> accent 0.75), round knob
    -- (white 0.5 -> 1) that glides from left to right
    t.track = UI.Shape(t:CreateTexture(nil, "BACKGROUND"), "pill")
    t.track:SetAllPoints()
    t.knob = UI.Shape(t:CreateTexture(nil, "ARTWORK"), "circle")
    t.knob:SetSize(16, 16)
    local function paint(self, v)
        local r, g, b = Theme.Color("accent")
        local function mix(a, c) return a + (c - a) * v end
        self.track:SetVertexColor(mix(0.239, r), mix(0.227, g), mix(0.224, b), 1)
        local h = self:GetHeight() or 18
        local d = math.max(6, h - 5)
        self.knob:SetSize(d, d)
        self.knob:ClearAllPoints()
        self.knob:SetPoint("LEFT", math.floor(2.5 + v * ((self:GetWidth() or 35) - 5 - d) + 0.5), 0)
        self.knob:SetVertexColor(mix(0.741, 1), mix(0.725, 1), mix(0.714, 1), 1)
    end
    function t:Refresh()
        local on = get() and true or false
        local was = self.on
        self.on = on
        local to = on and 1 or 0
        local tw = Motion.Get(self, "switch")
        local from = tw and tw.v or (was == nil and to or (was and 1 or 0))
        local dur = Motion.Time("fade")
        if dur and from ~= to and self:IsVisible() then
            Motion.Tween(self, "switch", from, to, math.min(0.18, dur), paint, nil, Motion.EASE.soft)
        else
            Motion.Stop(self, "switch")
            paint(self, to)
        end
    end
    t:SetScript("OnClick", function(self)
        ns.Safe(set, not get())
        self:Refresh()
    end)
    Theme.OnApply(function() t:Refresh() end)
    t:Refresh()
    return t
end

-- Toggle with label to the right (filters, small option rows)
function UI.Check(parent, label, get, set, tip)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(200, 20)
    c.toggle = UI.Toggle(c, get, set)
    c.toggle:SetPoint("LEFT")
    c.label = UI.Text(c, 12, "textDim")
    c.label:SetPoint("LEFT", c.toggle, "RIGHT", 8, 0)
    c.label:SetText(label)
    -- as wide as switch + label: measured again when the font size changes
    function c:Fit() self:SetWidth(48 + math.max(20, self.label:GetStringWidth() or 60)) end
    c:Fit()
    Theme.OnApply(function() c:Fit() end)
    function c:Refresh() self.toggle:Refresh() end
    c:SetScript("OnClick", function() c.toggle:Click() end)
    c:SetScript("OnEnter", function(self)
        self.label:SetTextColor(Theme.Color("text"))
        if tip then UI.Tooltip(self, label, { tip }) end
    end)
    c:SetScript("OnLeave", function(self) self.label:SetTextColor(Theme.Color("textDim")); GameTooltip:Hide() end)
    return c
end

---------------------------------------------------------------------------
-- Smart placement: menus and hover strips open to the side with room, so
-- they never end up off screen or clamped over the element that opened them.
--   UI.ScreenBox(f)       left, right, top, bottom of f in UIParent units (nil: not placed)
--   UI.Extent(f, w, h)    w and h of f's own units in UIParent units
---------------------------------------------------------------------------
function UI.ScreenBox(f)
    if not (f and f.GetLeft) then return nil end
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (l and r and t and b) then return nil end
    local s = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    return l * s, r * s, t * s, b * s
end
function UI.Extent(f, w, h)
    local s = ((f and f.GetEffectiveScale and f:GetEffectiveScale()) or 1) / (UIParent:GetEffectiveScale() or 1)
    return (w or 0) * s, (h or 0) * s
end

---------------------------------------------------------------------------
-- Dropdown: items() returns { {value=, text=}, ... }
---------------------------------------------------------------------------
local menu
local function getMenu()
    if menu then return menu end
    menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    UI.Round(menu)
    menu:SetBackdropColor(LOOK.input[1], LOOK.input[2], LOOK.input[3], 0.98)
    menu:SetBackdropBorderColor(1, 1, 1, 0.2)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu.buttons = {}
    menu:Hide()
    menu.catcher = CreateFrame("Button", nil, UIParent)
    menu.catcher:SetAllPoints(UIParent)
    menu.catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    menu.catcher:SetScript("OnClick", function() menu:Hide() end)
    menu.catcher:Hide()
    menu:SetScript("OnHide", function() menu.catcher:Hide() end)
    return menu
end

---------------------------------------------------------------------------
-- Search menu: dropdown with a search field, group headings and rows with
-- an icon, a tag and a value on the right. Arrow keys + Enter, Esc closes.
--   UI.SearchMenu(anchor, { width, placeholder, text, point = { point, relPoint, x, y }, twoLine,
--                           build = fn(query) -> entries, onPick = fn(value) })
--   entry: { head = "TITLE" } or { value, text, sub, prefix, right, tag, setIcon = fn(tex), border = { r, g, b },
--            children = { entry, … } }
--   twoLine: rows with a second line (sub: breadcrumb "Page › Card"); prefix in
--   accent before the text ("Section:"); children: the same label in several
--   places – the row opens / closes (+ / −), the children are picked.
---------------------------------------------------------------------------
local search
local SEARCH_ROWS, SEARCH_ROW_H, SEARCH_ROW_H2, SEARCH_HEAD_H, SEARCH_MAX_H = 12, 26, 38, 24, 456
local function getSearch()
    if search then return search end
    local s = UI.Panel(UIParent, "panel", "border")
    s:SetFrameStrata("FULLSCREEN_DIALOG")
    s:SetClampedToScreen(true)
    s:EnableMouse(true)
    UI.Corners(s)
    s:Hide()
    s.catcher = CreateFrame("Button", nil, UIParent)
    s.catcher:SetAllPoints(UIParent)
    s.catcher:SetFrameStrata("FULLSCREEN")
    s.catcher:SetScript("OnClick", function() s:Hide() end)
    s.catcher:Hide()
    s:SetScript("OnHide", function() s.catcher:Hide(); s.edit:ClearFocus() end)
    s.edit = UI.EditBox(s, 200, 26, "")
    s.edit:SetPoint("TOPLEFT", 8, -8)
    s.edit:SetPoint("TOPRIGHT", -8, -8)
    s.edit:SetTextInsets(26, 8, 0, 0)
    s.edit.icon = UI.Icon(s.edit, "search", 12, "textDim")
    s.edit.icon:SetPoint("LEFT", 8, 0)
    if s.edit.placeholder then s.edit.placeholder:ClearAllPoints(); s.edit.placeholder:SetPoint("LEFT", 26, 0) end
    s.edit:SetScript("OnEscapePressed", function() s:Hide() end)
    s.rows = {}
    s.hint = UI.Text(s, 10, "muted")
    s.hint:SetPoint("BOTTOMLEFT", 10, 7)
    s:EnableMouseWheel(true)
    search = s
    return s
end

function UI.SearchMenu(anchor, opts)
    local s = getSearch()
    local width = opts.width or 330
    local twoLine = opts.twoLine
    s.opts, s.offset, s.sel, s.open = opts, 0, nil, {}
    s:SetWidth(width)
    if s.edit.placeholder then s.edit.placeholder:SetText(opts.placeholder or "") end
    s.hint:SetText(opts.hint or "")

    local function pickable(i) local e = s.entries[i]; return e and not e.head end
    local function rowH(e)
        if not e or e.head then return SEARCH_HEAD_H end
        return (twoLine and e.sub) and SEARCH_ROW_H2 or SEARCH_ROW_H
    end
    -- entries from the offset on that fit into the list height
    local function fitting(from)
        local h, n = 0, 0
        local maxH = twoLine and SEARCH_MAX_H or SEARCH_ROWS * SEARCH_ROW_H
        for i = from, #s.entries do
            local eh = rowH(s.entries[i])
            if h + eh > maxH and n > 0 then break end
            h, n = h + eh, n + 1
        end
        return n, h
    end
    -- groups that are open show their children right below
    local function flatten()
        local out = {}
        for _, e in ipairs(s.raw or {}) do
            out[#out + 1] = e
            if e.children and s.open[e] then
                for _, c in ipairs(e.children) do c.child = true; out[#out + 1] = c end
            end
        end
        s.entries = out
    end
    local draw
    local function choose(e)
        if not e or e.head then return end
        if e.children then
            s.open[e] = not s.open[e]
            flatten()
            for i, x in ipairs(s.entries) do if x == e then s.sel = i end end
            draw()
            return
        end
        s:Hide()
        ns.Safe(opts.onPick, e.value)
    end
    draw = function()
        local visible, listH = fitting(s.offset + 1)
        local y = -42
        for i = 1, visible do
            local e = s.entries[i + s.offset]
            local r = s.rows[i]
            if not r then
                r = CreateFrame("Button", nil, s)
                r.hl = UI.Fill(r, "hover", "HIGHLIGHT"); r.hl:SetAllPoints()
                r.sel = UI.Fill(r, "selected", "BORDER"); r.sel:SetAllPoints()
                r.bar = UI.Fill(r, "accent", "ARTWORK"); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(2)
                r.guide = UI.Fill(r, "borderDim", "ARTWORK"); UI.Hair(r.guide, "v")
                r.guide:SetPoint("TOPLEFT", 19, 0); r.guide:SetPoint("BOTTOMLEFT", 19, 0)
                r.border = r:CreateTexture(nil, "ARTWORK"); r.border:SetTexture(Theme.WHITE); r.border:SetSize(18, 18)
                r.icon = r:CreateTexture(nil, "OVERLAY"); r.icon:SetSize(16, 16); r.icon:SetPoint("CENTER", r.border, "CENTER")
                r.text = UI.Text(r, 13, "text")
                r.sub = UI.Text(r, 11, "muted")
                r.right = UI.Text(r, 13, "text", "RIGHT", nil, true)
                r.right:SetPoint("RIGHT", -10, 0)
                r.tag = UI.Text(r, 10, "bronze", "RIGHT", nil, true)
                r.tag:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
                r.head = UI.Text(r, 11, "bronze", "LEFT", nil, true)
                r.head:SetPoint("BOTTOMLEFT", 10, 3)
                s.rows[i] = r
            end
            local h = rowH(e)
            r:SetHeight(h)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 1, y)
            r:SetPoint("TOPRIGHT", -1, y)
            y = y - h
            local isHead = e and e.head
            r.head:SetShown(isHead and true or false)
            r.head:SetText(isHead and ns.Upper(e.head) or "")
            for _, part in ipairs({ r.text, r.right, r.tag, r.icon, r.border }) do part:SetShown(e ~= nil and not isHead) end
            r.hl:SetShown(e ~= nil and not isHead)
            local selected = (i + s.offset) == s.sel
            r.sel:SetShown(selected); r.bar:SetShown(selected)
            local child = e and e.child and true or false
            r.guide:SetShown(child)
            if e and not isHead then
                local indent = child and 18 or 0
                local hasSub = twoLine and e.sub ~= nil
                r.border:ClearAllPoints()
                r.border:SetPoint("LEFT", 10 + indent, 0)
                local x = (e.setIcon or e.border) and (10 + indent + 18 + 8) or (10 + indent)
                r.text:ClearAllPoints(); r.sub:ClearAllPoints()
                if hasSub then
                    r.text:SetPoint("TOPLEFT", x, -5)
                    r.sub:SetPoint("TOPLEFT", x, -21)
                else
                    r.text:SetPoint("LEFT", x, 0)
                end
                local title = ns.Highlight(e.text or "", s.query or "", e.hlRole)
                if e.prefix then title = Theme.HexColor("accent", e.prefix) .. " " .. title end
                if e.children then title = title .. "  " .. Theme.HexColor("accent", s.open[e] and "−" or "+") end
                r.text:SetText(title)
                r.sub:SetShown(hasSub)
                r.sub:SetText(hasSub and e.sub or "")
                r.right:SetText(e.right or "")
                r.tag:SetText(e.tag and ns.Upper(e.tag) or "")
                local free = width - x - 10 - (r.right:GetStringWidth() or 0) - (e.tag and (r.tag:GetStringWidth() or 0) + 8 or 0) - 16
                r.text:SetWidth(math.max(40, free))
                r.sub:SetWidth(math.max(40, width - x - 16))
                if e.setIcon then e.setIcon(r.icon) else r.icon:SetTexture(nil) end
                local b = e.border
                r.border:SetShown(b ~= nil)
                if b then r.border:SetVertexColor(b[1], b[2], b[3], 1) end
            else
                r.sub:Hide()
            end
            r:SetScript("OnClick", function() choose(e) end)
            r:Show()
        end
        for i = visible + 1, #s.rows do s.rows[i]:Hide() end
        local hintH = (opts.hint and opts.hint ~= "") and 22 or 6
        s:SetHeight(42 + math.max(SEARCH_ROW_H, listH) + hintH)
    end
    local function rebuild(text)
        s.query = text or ""
        local ok, res = pcall(opts.build, (text or ""):lower())
        if not ok then ns.Safe(error, res) end
        s.raw = (ok and type(res) == "table") and res or {}
        s.open = {}
        flatten()
        s.offset, s.sel = 0, nil
        for i = 1, #s.entries do if pickable(i) then s.sel = i; break end end
        draw()
    end
    local function move(delta)
        if not s.sel then return end
        local i = s.sel
        repeat i = i + delta until i < 1 or i > #s.entries or pickable(i)
        if i < 1 or i > #s.entries then return end
        s.sel = i
        if s.sel <= s.offset then s.offset = math.max(0, s.sel - 2) end
        while s.sel > s.offset + fitting(s.offset + 1) do s.offset = s.offset + 1 end
        draw()
    end
    s.edit.onChange = function(_, text) rebuild(text) end
    s.edit:SetScript("OnArrowPressed", function(_, key) if key == "UP" then move(-1) elseif key == "DOWN" then move(1) end end)
    s.edit:SetScript("OnEnterPressed", function()
        local e = s.sel and s.entries[s.sel]
        if e and e.children then choose(e); return end
        s:Hide()
        if e and not e.head then ns.Safe(opts.onPick, e.value) end
    end)
    s:SetScript("OnMouseWheel", function(_, delta)
        s.offset = math.max(0, math.min(math.max(0, #s.entries - 3), s.offset - delta * 3))
        draw()
    end)
    s.edit:SetText(opts.text or "")
    rebuild(opts.text or "")
    s:ClearAllPoints()
    if opts.point then
        local p = opts.point
        s:SetPoint(p[1], anchor, p[2], p[3] or 0, p[4] or 0)
    else
        s:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    end
    s.catcher:Show()
    local was = s:IsShown()
    s:Show()
    if not was then Motion.FadeIn(s) end
    s.edit:SetFocus()
end

local MAX_VISIBLE = 14
function UI.OpenMenu(anchor, items, onPick, width, current)
    local ROW = 26
    local m = getMenu()
    width = width or anchor:GetWidth()
    m.items, m.onPick, m.offset = items, onPick, 0
    local visible = math.min(#items, MAX_VISIBLE)
    local function draw()
        for i = 1, visible do
            local item = m.items[i + m.offset]
            local b = m.buttons[i]
            if not b then
                b = CreateFrame("Button", nil, m)
                b:SetHeight(ROW)
                -- hover: white 0.08 behind the row, the text turns white; the current item rests at 0.04
                b.sel = b:CreateTexture(nil, "BACKGROUND")
                b.sel:SetColorTexture(1, 1, 1, 0.04)
                b.sel:SetAllPoints()
                b.hl = b:CreateTexture(nil, "HIGHLIGHT")
                b.hl:SetColorTexture(1, 1, 1, 0.08)
                b.hl:SetAllPoints()
                -- check box of multi-choice items (item.checked true / false)
                b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
                UI.Round(b.box)
                b.box:SetSize(16, 16)
                b.box:SetPoint("LEFT", 10, 0)
                b.box.fill = UI.RoundFill(b.box, 2)
                b.box.fill:SetPoint("TOPLEFT", 2, -2); b.box.fill:SetPoint("BOTTOMRIGHT", -2, 2)
                b.text = UI.Text(b, 13, "textDim")
                b.text:SetPoint("RIGHT", -8, 0)
                b:SetScript("OnEnter", function(self) self.text:SetAlpha(1) end)
                b:SetScript("OnLeave", function(self) self.text:SetAlpha(self.restAlpha or 0.53) end)
                m.buttons[i] = b
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 1, -4 - (i - 1) * ROW)
            b:SetPoint("TOPRIGHT", -1, -4 - (i - 1) * ROW)
            b.text:SetText(item and item.text or "")
            local isCurrent = item and current ~= nil and item.value == current
            b.sel:SetShown(isCurrent or false)
            local checkable = item and item.checked ~= nil
            b.box:SetShown(checkable or false)
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT", checkable and 34 or 10, 0)
            b.text:SetPoint("RIGHT", -8, 0)
            if checkable then
                local r, g, bl = Theme.Color("accent")
                b.box:SetBackdropColor(LOOK.check[1], LOOK.check[2], LOOK.check[3], 1)
                if item.checked then b.box:SetBackdropBorderColor(r, g, bl, 0.8) else b.box:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.6) end
                b.box.fill:SetBackdropColor(r, g, bl, 1)
                b.box.fill:SetShown(item.checked and true or false)
            end
            b.text:SetTextColor(1, 1, 1)
            b.restAlpha = (isCurrent or (checkable and item.checked)) and 0.9 or 0.53
            b.text:SetAlpha(b.restAlpha)
            -- font lists preview the font itself
            if item and item.path and tostring(item.path):lower():find("%.[ot]tf$") then
                Theme.SetFont(b.text, item.path, Theme.FontSize(13), "")
            else
                Theme.SetFont(b.text, Theme.Font(), Theme.FontSize(13), "")
            end
            b:SetScript("OnClick", function() m:Hide(); if item then ns.Safe(m.onPick, item.value, item) end end)
            b:Show()
        end
        for i = visible + 1, #m.buttons do m.buttons[i]:Hide() end
    end
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseWheel", function(_, delta)
        m.offset = math.max(0, math.min(#m.items - visible, m.offset - delta * 3))
        draw()
    end)
    draw()
    m:SetSize(width, visible * ROW + 7)
    m:ClearAllPoints()
    -- below the anchor; above it when there is no room below (and room above),
    -- right-aligned when it would run off the right edge
    local l, r, t, b = UI.ScreenBox(anchor)
    local up, right = false, false
    if l then
        local mw, mh = UI.Extent(m, width, visible * ROW + 7)
        up = b - mh - 2 < 0 and t + mh + 2 <= UIParent:GetHeight()
        right = l + mw > UIParent:GetWidth() and r - mw >= 0
    end
    local h = right and "RIGHT" or "LEFT"
    m:SetPoint((up and "BOTTOM" or "TOP") .. h, anchor, (up and "TOP" or "BOTTOM") .. h, 0, up and 2 or -2)
    -- above whatever opened it (an option popover sits in the same strata at
    -- level 50); the click catcher between the two
    local top = math.max(60, (anchor.GetFrameLevel and anchor:GetFrameLevel() or 0) + 10)
    m.catcher:SetFrameLevel(top)
    m:SetFrameLevel(top + 5)
    for _, b in ipairs(m.buttons) do b:SetFrameLevel(top + 6); b.box:SetFrameLevel(top + 7) end
    m.catcher:Show()
    m:Show()
    Motion.Unroll(m, visible * ROW + 7)
end

function UI.Dropdown(parent, width, items, get, set)
    -- the entries: a function that returns them, or the list itself
    local given = items
    items = function()
        if type(given) == "function" then return given() or {} end
        return type(given) == "table" and given or {}
    end
    local d = CreateFrame("Button", nil, parent, "BackdropTemplate")
    d:SetSize(width or 150, 26)
    UI.Round(d, 3)
    d.label = UI.Text(d, 11, "text", nil, nil, true)
    d.label:SetPoint("LEFT", 10, 0)
    d.label:SetPoint("RIGHT", -24, 0)
    d.arrow = UI.Icon(d, "chevron-down", 10, "textDim")
    d.arrow:SetPoint("RIGHT", -9, 0)
    -- field #121111, edge #444140 (hover #77716d), text #d6d3d0
    local function paint(self, hot)
        UI.painting = true
        self:SetBackdropColor(LOOK.input[1], LOOK.input[2], LOOK.input[3], 1)
        local e = hot and LOOK.edgeHot or LOOK.edge
        self:SetBackdropBorderColor(e[1], e[2], e[3], 1)
        UI.painting = false
        local t = LOOK.field
        self.label:SetTextColor(t[1], t[2], t[3]); self.label:SetAlpha(1)
        self.arrow:SetVertexColor(0.663, 0.647, 0.631); self.arrow:SetAlpha(1)
    end
    function d:Refresh()
        local current = get()
        local text
        for _, item in ipairs(items()) do
            if item.value == current then text = item.text; break end
        end
        self.label:SetText(text or (current and tostring(current) or "–"))
        paint(self, self:IsMouseOver())
    end
    d:SetScript("OnEnter", function(self) paint(self, true) end)
    d:SetScript("OnLeave", function(self) paint(self, false) end)
    d:SetScript("OnClick", function(self)
        UI.OpenMenu(self, items(), function(value) ns.Safe(set, value); self:Refresh() end, self.menuWidth, get())
    end)
    Theme.OnApply(function() paint(d, false) end)
    d:Refresh()
    return d
end

-- Segmented choice: options = { {value=, text=}, ... }
-- runs fn (a switch: tab, segment, filter chip); every frame next to it
-- (children of parent) that was hidden before and is shown after fades in
function UI.FadeSwitch(parent, fn, ...)
    if not (parent and parent.GetChildren and Motion.Time("page")) then return ns.Safe(fn, ...) end
    local before = {}
    for _, c in ipairs({ parent:GetChildren() }) do before[c] = c:IsShown() end
    ns.Safe(fn, ...)
    for _, c in ipairs({ parent:GetChildren() }) do
        if not before[c] and c:IsShown() then Motion.FadeIn(c, "page") end
    end
end

-- text of a part that is not picked (Classic: muted gold)
local function segOff(hot)
    if Theme.classicOn then
        if hot then return 1, 0.9, 0.6 end
        return 0.8, 0.7, 0.5
    end
    if hot then return 1, 1, 1 end
    return 0.725, 0.714, 0.702
end
function UI.Segmented(parent, width, options, get, set)
    -- the UI addon look: rounded box (fill 0.9, white edge 0.2), the picked part
    -- as a rounded accent pill inside, texts white 0.5 (hover 0.75, picked 1)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(f, 3)
    f:SetBackdropColor(LOOK.input[1], LOOK.input[2], LOOK.input[3], 1)
    f:SetBackdropBorderColor(LOOK.edge[1], LOOK.edge[2], LOOK.edge[3], 1)
    f:SetSize(width or 240, 24)
    f.buttons = {}
    local w = (width or 240) / #options
    for i, opt in ipairs(options) do
        local b = CreateFrame("Button", nil, f)
        b:SetPoint("TOPLEFT", (i - 1) * w, 0)
        b:SetSize(w, 24)
        b.bg = UI.RoundFill(b, 3)
        b.bg:SetPoint("TOPLEFT", 2, -2)
        b.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        -- the text over the (solid) pill
        b.top = CreateFrame("Frame", nil, b)
        b.top:SetAllPoints()
        b.text = UI.Text(b.top, 11, "text", "CENTER", nil, true)
        b.text:SetPoint("CENTER")
        b.text:SetText(opt.text)
        b:SetScript("OnEnter", function(self) if not self.on then self.text:SetTextColor(segOff(true)) end end)
        b:SetScript("OnLeave", function(self) if not self.on then self.text:SetTextColor(segOff(false)) end end)
        b:SetScript("OnClick", function() UI.FadeSwitch(parent, set, opt.value); f:Refresh() end)
        b.value = opt.value
        f.buttons[i] = b
    end
    -- buttons share the width; follows SetWidth (responsive toolbars)
    function f:Layout()
        local bw = (self:GetWidth() or width or 240) / #self.buttons
        for i, b in ipairs(self.buttons) do
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", (i - 1) * bw, 0); b:SetSize(bw, 24)
        end
    end
    f:SetScript("OnSizeChanged", function(self) self:Layout() end)
    function f:Refresh()
        local current = get()
        local r, g, bl = Theme.Color("accent")
        local tr, tg, tb = UI.OnAccent()
        -- Classic: the picked part as the game's red button, its text gold
        if Theme.classicOn then r, g, bl = 0.55, 0.09, 0.05; tr, tg, tb = 1, 0.82, 0 end
        for _, b in ipairs(self.buttons) do
            local on = b.value == current
            b.on = on
            -- the pill right on the button, the text always above it
            b.bg:SetFrameLevel(b:GetFrameLevel())
            b.top:SetFrameLevel(b:GetFrameLevel() + 2)
            b.bg:SetBackdropColor(r, g, bl, 1)
            b.bg:SetShown(on)
            if on then b.text:SetTextColor(tr, tg, tb) else b.text:SetTextColor(segOff(false)) end
            b.text:SetAlpha(1)
        end
    end
    Theme.OnApply(function() f:Refresh() end)
    f:Refresh()
    return f
end

---------------------------------------------------------------------------
-- Filter chips: a row of small toggle buttons (icon, label, count), one active.
--   UI.FilterChips(parent, items { {value, text, icon = name or texture id, color = role (icon in that colour), dot = colour role, tip} }, get, set [, opts])
--   opts.pill: fully round chips (28 high)
-- Too narrow: chips shrink to the icon (label + count move into the tooltip).
---------------------------------------------------------------------------
function UI.FilterChips(parent, items, get, set, opts)
    opts = opts or {}
    local H = opts.pill and 28 or 24
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(H)
    bar.chips = {}
    local GAP = opts.pill and 8 or 6
    -- the UI addon look: rounded chips; the picked one with an accent edge and a
    -- faint accent fill, the others grey with a white edge
    local function paint(c)
        local on = c.value == get()
        local r, g, bl = Theme.Color("accent")
        if on then
            local d = LOOK.input
            c:SetBackdropColor(d[1] + (r - d[1]) * 0.16, d[2] + (g - d[2]) * 0.16, d[3] + (bl - d[3]) * 0.16, 1)
            c:SetBackdropBorderColor(r, g, bl, 1)
        else
            c:SetBackdropColor(LOOK.input[1], LOOK.input[2], LOOK.input[3], 1)
            local e = c.hot and LOOK.edgeHot or LOOK.edge
            c:SetBackdropBorderColor(e[1], e[2], e[3], 1)
        end
        whiteAt(c.label, on and 1 or (c.hot and 0.95 or 0.82))
        whiteAt(c.count, on and 0.9 or 0.5)
        if c.dotRole or c.tintRole then c.icon:SetVertexColor(Theme.Color(c.dotRole or c.tintRole))
        elseif c.iconRole then c.icon:SetVertexColor(Theme.Color(on and "accent" or (c.hot and "textDim" or "muted"))) end
        if not (c.dotRole or c.tintRole) then c.icon:SetDesaturated(not on and not c.hot and not c.iconRole) end
        c.icon:SetAlpha((on or c.hot) and 1 or 0.75)
    end
    for i, item in ipairs(items) do
        local c = CreateFrame("Button", nil, bar, "BackdropTemplate")
        UI.Round(c, opts.pill and 12 or nil)
        c:SetHeight(H)
        c.value, c.text = item.value, item.text
        if item.icon == false then
            -- text only
            c.icon = c:CreateTexture(nil, "ARTWORK")
            c.icon:SetSize(1, 1)
            c.icon:Hide()
            c.noIcon = true
        elseif item.dot then
            c.icon = UI.Shape(c:CreateTexture(nil, "ARTWORK"), "circle")
            c.icon:SetSize(8, 8)
            c.dotRole = item.dot
        elseif type(item.icon) == "string" and item.color then
            -- an icon in its own colour (item.color = role), like a dot
            c.icon = UI.Icon(c, item.icon, 13)
            c.tintRole = item.color
        elseif type(item.icon) == "string" then
            c.icon = UI.Icon(c, item.icon, 13, "muted")
            c.iconRole = true
        else
            c.icon = c:CreateTexture(nil, "ARTWORK")
            c.icon:SetSize(14, 14)
            c.icon:SetTexture(item.icon or 134400)
            ns.Theme.Crop(c.icon)
        end
        c.label = UI.Text(c, opts.pill and 12 or 11, "muted", "LEFT")
        c.label:SetText(item.text)
        c.count = UI.Text(c, opts.pill and 11 or 10, "muted", "LEFT", nil, true)
        c:SetScript("OnClick", function(self)
            if get() == self.value then return end
            UI.FadeSwitch(parent, set, self.value)
            bar:Refresh()
        end)
        c:SetScript("OnEnter", function(self)
            self.hot = true; paint(self)
            local lines = {}
            if item.tip then lines[#lines + 1] = item.tip end
            if self.n then lines[#lines + 1] = ns.L.CHIP_COUNT:format(self.n) end
            -- always a tooltip: the full name and the number of entries
            UI.Tooltip(self, self.text, lines)
        end)
        c:SetScript("OnLeave", function(self) self.hot = nil; paint(self); GameTooltip:Hide() end)
        bar.chips[i] = c
    end
    -- n = entries behind a chip (nil hides the number)
    function bar:SetCount(value, n)
        for _, c in ipairs(self.chips) do
            if c.value == value then c.n = n; c.count:SetText(n and tostring(n) or "") end
        end
        self:Fit()
    end
    -- the number shows only when there is something behind the chip
    local function hasCount(c) return c.n ~= nil and c.n > 0 end
    local function fullWidth(c, withCount)
        local tw = c.label:GetStringWidth() or 0
        if tw <= 0 then tw = #c.text * 6 end
        local show = withCount and hasCount(c)
        local cw = show and ((c.count:GetStringWidth() or 0) > 0 and c.count:GetStringWidth() or #tostring(c.n) * 6) or 0
        local pad = opts.pill and 12 or 8
        return math.ceil(pad + (c.noIcon and 0 or ((c.dotRole and 8 or 14) + (opts.pill and 7 or 5))) + tw + (show and (7 + cw) or 0) + pad + 1)
    end
    -- wide: icon, label and count; narrower: without counts; narrow: icons only
    function bar:Fit()
        local avail = self:GetWidth() or 0
        -- (no width: a bar held between two points that left it no room – icons
        -- only; a bar with one point has no width yet – full size)
        if avail <= 0 then avail = (self:GetNumPoints() or 0) > 1 and 0 or 1e9 end
        local function total(withCount)
            local sum = 0
            for _, c in ipairs(self.chips) do sum = sum + fullWidth(c, withCount) + GAP end
            return sum - GAP
        end
        local withCount = total(true) <= avail
        local small = not withCount and total(false) > avail
        local x = 0
        for _, c in ipairs(self.chips) do
            local small = small and not c.noIcon
            c.small = small
            c.label:SetShown(not small); c.count:SetShown(not small and withCount and hasCount(c))
            c.icon:ClearAllPoints()
            local w
            if small then
                c.icon:SetPoint("CENTER")
                w = 28
            else
                c.icon:SetPoint("LEFT", opts.pill and 12 or 8, 0)
                c.label:ClearAllPoints()
                if c.noIcon then c.label:SetPoint("LEFT", opts.pill and 12 or 8, 0)
                else c.label:SetPoint("LEFT", c.icon, "RIGHT", opts.pill and 7 or 5, 0) end
                c.count:ClearAllPoints(); c.count:SetPoint("LEFT", c.label, "RIGHT", 7, 0)
                w = fullWidth(c, withCount)
            end
            c:SetWidth(w)
            c:ClearAllPoints(); c:SetPoint("LEFT", x, 0)
            x = x + w + GAP
        end
        self.usedWidth = x - GAP
    end
    function bar:Refresh()
        for _, c in ipairs(self.chips) do paint(c) end
    end
    bar:SetScript("OnSizeChanged", function(self) self:Fit() end)
    Theme.OnApply(function() bar:Refresh() end)
    bar:Fit(); bar:Refresh()
    return bar
end

function UI.Divider(parent, role)
    local t = UI.Fill(parent, role or "borderDim", "ARTWORK")
    UI.Hair(t)
    return t
end

function UI.Header(parent, text)
    local fs = UI.Text(parent, 13, "gold", "LEFT")
    fs:SetText(text)
    return fs
end

-- Square item icon with tooltip
function UI.ItemIcon(parent, size)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    f:SetSize(size or 20, size or 20)
    UI.Skin(f, "input", "border")
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetPoint("TOPLEFT", 1, -1)
    f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    ns.Theme.Crop(f.tex)
    function f:SetItem(item)
        self.item = item
        if item then
            self.tex:SetTexture(ns.Items.Icon(item))
            local info = ns.Items.Info(item)
            local q = info and info.quality
            local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            if c then self:SetBackdropBorderColor(c.r, c.g, c.b, 1) else self:SetBackdropBorderColor(Theme.Color("border")) end
            self:Show()
        else
            self:Hide()
        end
    end
    f:SetScript("OnEnter", function(self) if self.item then ns.Items.ShowTooltip(self, self.item) end end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnClick", function(self)
        if self.item and IsModifiedClick and IsModifiedClick("CHATLINK") then
            local link = ns.Items.Link(self.item)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        end
    end)
    return f
end

-- Slim scrollbar beside a scroll frame: a faint 4 px track over the full
-- height and a light thumb that can be dragged; the mouse wheel scrolls too.
--   local sb = UI.ScrollBar(scroll, child, x)   -- x: offset of the track from the right edge
--   sb.Update()   sb.onUpdate = fn(atEnd, scrollable)
function UI.ScrollBar(scroll, child, x)
    local sb = {}
    local track = CreateFrame("Frame", nil, scroll:GetParent() or scroll)
    track:SetWidth(4)
    track:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", x or 8, 0)
    track:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", x or 8, 0)
    track:SetFrameLevel(scroll:GetFrameLevel() + 10)
    local tbg = track:CreateTexture(nil, "BACKGROUND")
    tbg:SetTexture(WHITE); tbg:SetVertexColor(1, 1, 1, 0.03); tbg:SetAllPoints()
    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(4)
    -- wider hit area than the drawn thumb
    thumb:SetHitRectInsets(-6, -6, 0, 0)
    local tt = thumb:CreateTexture(nil, "ARTWORK")
    tt:SetTexture(WHITE); tt:SetVertexColor(1, 1, 1, 0.27); tt:SetAllPoints()
    thumb:SetScript("OnEnter", function() tt:SetVertexColor(1, 1, 1, 0.45) end)
    thumb:SetScript("OnLeave", function() if not thumb.dragging then tt:SetVertexColor(1, 1, 1, 0.27) end end)
    local function range()
        local h, ch = scroll:GetHeight() or 1, child:GetHeight() or 1
        return h, ch, math.max(0, ch - h)
    end
    function sb.Update()
        local h, ch, max = range()
        local scrollable = ch > h + 1
        track:SetShown(scrollable)
        if scrollable then
            local size = math.max(40, h * h / ch)
            local pos = (scroll:GetVerticalScroll() or 0) / max * (h - size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", track, "TOP", 0, -pos)
            thumb:SetHeight(size)
        end
        if sb.onUpdate then sb.onUpdate(not scrollable or (scroll:GetVerticalScroll() or 0) >= max - 1, scrollable) end
    end
    -- drag: the thumb follows the cursor
    thumb:SetScript("OnMouseDown", function(self)
        local _, cy = GetCursorPosition()
        self.dragging = { y = cy / (self:GetEffectiveScale() or 1), v = scroll:GetVerticalScroll() or 0 }
        ns.OnUpdate(self, "Widgets.lua:1621", function()
            local _, y = GetCursorPosition()
            y = y / (self:GetEffectiveScale() or 1)
            local h, _, max = range()
            local size = self:GetHeight() or 40
            local per = max / math.max(1, h - size)
            scroll:SetVerticalScroll(math.min(max, math.max(0, self.dragging.v + (self.dragging.y - y) * per)))
            sb.Update()
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.dragging = nil
        ns.OnUpdate(self, "Widgets.lua:1633", nil)
        tt:SetVertexColor(1, 1, 1, 0.27)
    end)
    -- the wheel glides to its target (quick at first, slowing down); several
    -- notches add up; motion "off": at once
    local target, last
    local glider = CreateFrame("Frame", nil, scroll)
    glider:Hide()
    ns.OnUpdate(glider, "Widgets.lua:1641", function(self, elapsed)
        local _, _, max = range()
        local cur = scroll:GetVerticalScroll() or 0
        -- moved by something else meanwhile (jump to a setting, drag): stop
        if last and math.abs(cur - last) > 1 then self:Hide(); target = nil; return end
        target = math.max(0, math.min(max, target or cur))
        local diff = target - cur
        local nextV = math.abs(diff) < 0.5 and target or cur + diff * math.min(1, 12 * elapsed)
        scroll:SetVerticalScroll(nextV)
        last = nextV
        sb.Update()
        if nextV == target then self:Hide(); target, last = nil, nil end
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        -- Shift + wheel in the main window: its scale (Window.ShiftWheel)
        if ns.Window and ns.Window.ShiftWheel and ns.Window.ShiftWheel(self, delta) then return end
        local _, _, max = range()
        local base = (glider:IsShown() and target) or self:GetVerticalScroll() or 0
        local to = math.min(max, math.max(0, base - delta * 60))
        if not Motion.On() then
            self:SetVerticalScroll(to)
            sb.Update()
            return
        end
        target, last = to, self:GetVerticalScroll() or 0
        glider:Show()
    end)
    sb.track, sb.thumb = track, thumb
    return sb
end

-- a one-line text that may be cut with "...": hovering its owner shows it whole
-- (only when it really is cut; the look check counts it as fine)
function UI.FullTextOnHover(fs, owner, title)
    if not owner then
        -- a thin hover area right over the text (clicks go through to what lies under it)
        owner = CreateFrame("Frame", nil, fs:GetParent())
        owner:SetAllPoints(fs)
        owner:SetFrameLevel((fs:GetParent():GetFrameLevel() or 0) + 2)
        owner:EnableMouse(true)
        if owner.SetMouseClickEnabled then owner:SetMouseClickEnabled(false) end
        fs.lgHover = owner
    end
    if owner.lgFullText then return end
    owner.lgFullText = true
    if owner.EnableMouse and not (owner.IsMouseEnabled and owner:IsMouseEnabled()) then owner:EnableMouse(true) end
    owner:HookScript("OnEnter", function(self)
        if not (fs:IsVisible() and fs.IsTruncated and fs:IsTruncated()) then return end
        local t = fs:GetText()
        if not t or t == "" then return end
        if GameTooltip:IsOwned(self) and GameTooltip:IsShown() then
            GameTooltip:AddLine(t, 0.85, 0.85, 0.85, true); GameTooltip:Show()
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if title then GameTooltip:AddLine(title, 1, 1, 1) end
            GameTooltip:AddLine(t, 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end
    end)
    owner:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
end

-- Scrollable content frame with the slim scrollbar on the right
function UI.ScrollArea(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    local sb = UI.ScrollBar(scroll, child, 8)
    scroll:HookScript("OnSizeChanged", function(self, w) child:SetWidth(w); sb.Update() end)
    scroll.child = child
    scroll.UpdateBar = sb.Update
    scroll.bar = sb
    return scroll, child
end

---------------------------------------------------------------------------
-- Slider: UI.Slider(parent, label, min, max, step, get, set, fmt)
-- With a label the slider stacks label/value above the track; without one it
-- is a compact track with the value on the right (for form rows).
---------------------------------------------------------------------------
function UI.Slider(parent, label, minV, maxV, step, get, set, fmt)
    local f = CreateFrame("Frame", nil, parent)
    local compact = label == nil
    f:SetSize(compact and 200 or 300, compact and 20 or 36)
    f.value = UI.Text(f, 11, "text", "RIGHT")
    if compact then
        f.box = CreateFrame("Frame", nil, f, "BackdropTemplate")
        UI.Round(f.box, 3)
        f.box:SetBackdropColor(LOOK.box[1], LOOK.box[2], LOOK.box[3], 1)
        f.box:SetBackdropBorderColor(0.290, 0.278, 0.275, 1)
        f.box:SetSize(34, 22)
        f.box:SetPoint("RIGHT")
        f.value:SetParent(f.box)
        f.value:SetPoint("CENTER", f.box, "CENTER", 0, 0)
        f.value:SetJustifyH("CENTER")
        f.value:SetWidth(34)
        Theme.SetFont(f.value, Theme.Font(true), Theme.FontSize(11), "")
        Theme.RegisterText(f.value, 11, nil, nil, true)
        f.value:SetTextColor(0.902, 0.890, 0.878)
    else
        f.label = UI.Text(f, 11, "textDim")
        f.label:SetPoint("TOPLEFT")
        f.label:SetText(label)
        f.value:SetPoint("TOPRIGHT")
    end
    local s = CreateFrame("Slider", nil, f)
    if compact then
        s:SetPoint("LEFT")
        s:SetPoint("RIGHT", f.box, "LEFT", -10, 0)
    else
        s:SetPoint("TOPLEFT", 0, -18)
        s:SetPoint("TOPRIGHT", 0, -18)
    end
    -- the UI addon's slider: 4 px round track (white 0.16), accent fill 0.75,
    -- round accent knob 14 px
    s:SetHeight(16)
    s.track = UI.RoundFill(s, 1)
    s.track:SetFrameLevel(math.max(0, s:GetFrameLevel() - 1))
    s.track:SetBackdropColor(0.302, 0.286, 0.282, 1)
    s.track:SetHeight(2)
    s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT")
    s.fill = UI.RoundFill(s, 1)
    s.fill:SetFrameLevel(math.max(0, s:GetFrameLevel() - 1))
    s.fill:SetHeight(2)
    s.fill:SetPoint("LEFT")
    local function fillColor() local r, g, b = Theme.Color("accent"); s.fill:SetBackdropColor(r, g, b, 1) end
    fillColor()
    Theme.OnApply(fillColor)
    s:SetOrientation("HORIZONTAL")
    s:SetThumbTexture(SHAPES .. "circle")
    local thumb = s:GetThumbTexture()
    thumb:SetSize(12, 12)
    thumb:SetVertexColor(Theme.Color("accent"))
    Theme.RegisterFill(thumb, "accent")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step or 1)
    s:SetObeyStepOnDrag(true)
    s:EnableMouseWheel(true)
    local function show(v)
        f.value:SetText(fmt and fmt(v) or (step and step < 1 and ("%.2f"):format(v) or tostring(math.floor(v + 0.5))))
        local w = s:GetWidth() or 0
        s.fill:SetWidth(math.max(1, w * (v - minV) / math.max(0.0001, maxV - minV)))
    end
    -- f.defer = true: while the knob is dragged only the number changes, the
    -- value is set once the mouse button is up (sliders that scale their own
    -- window would otherwise move away under the cursor and run off). The
    -- client may change the value before OnMouseDown fires, so the button
    -- state is asked directly; a watcher (only while a value waits) sets it
    -- after release, mouse wheel steps a moment after the last notch.
    local updating, pending, lastWheel, dragging = false, nil, 0, false
    local WHEEL_WAIT = 0.35
    local function buttonDown() return IsMouseButtonDown and IsMouseButtonDown("LeftButton") end
    local function release()
        dragging = false
        ns.OnUpdate(f, "Widgets.lua:1760", nil)
        if pending ~= nil then
            local v = pending
            pending = nil
            ns.Safe(set, v)
        end
    end
    local function watch()
        if buttonDown() or GetTime() - lastWheel < WHEEL_WAIT then return end
        release()
    end
    s:SetScript("OnValueChanged", function(_, v)
        if step then v = math.floor(v / step + 0.5) * step end
        show(v)
        if updating then return end
        -- typed values (and keys) apply at once; drags and wheel steps wait
        if f.defer and (dragging or buttonDown() or GetTime() - lastWheel < WHEEL_WAIT) then
            pending = v
            if not f:GetScript("OnUpdate") then ns.OnUpdate(f, "Widgets.lua:1778", watch) end
            return
        end
        ns.Safe(set, v)
    end)
    s:EnableMouse(true)
    s:HookScript("OnMouseDown", function() dragging = true end)
    s:HookScript("OnMouseUp", function() if not (GetTime() - lastWheel < WHEEL_WAIT) then release() end end)
    s:HookScript("OnHide", release)
    s:SetScript("OnMouseWheel", function(self, delta)
        -- f.defer = "drag": only drags wait, every wheel notch applies at once
        if f.defer ~= "drag" then lastWheel = GetTime() end
        self:SetValue(math.min(maxV, math.max(minV, self:GetValue() + delta * (step or 1))))
    end)
    s:SetScript("OnSizeChanged", function() show(s:GetValue() or minV) end)
    function f:Refresh()
        updating = true
        local v = get() or minV
        s:SetValue(v)
        show(v)
        updating = false
    end
    -- the value box takes typed values: click, type, Enter (Esc keeps the old one);
    -- percentages are typed as shown ("95" = 95 %)
    if f.box then
        -- shown as percent of a fraction (1.4 → "140%"), not a value that is a percent already (volume 0–100)
        local top = fmt and tonumber((tostring(fmt(maxV) or ""):match("%d+")))
        local percent = top ~= nil and maxV ~= 0 and math.abs(top - maxV * 100) < 1.5
        local input = CreateFrame("EditBox", nil, f.box)
        input:SetAllPoints()
        input:SetAutoFocus(false)
        input:SetJustifyH("CENTER")
        Theme.SetFont(input, Theme.Font(), Theme.FontSize(11), "")
        input:SetTextColor(Theme.Color("text"))
        Theme.RegisterText(input, 11, "text", "")
        input:SetTextInsets(2, 2, 0, 0)
        input:SetText("")
        local cancel = false
        local function plain()
            local t = tostring(f.value:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%%", "")
            return tonumber((t:gsub(",", "."))) and t or ""
        end
        input:SetScript("OnEditFocusGained", function(self)
            cancel = false
            f.value:Hide()
            self:SetText(plain())
            self:HighlightText()
            f.box:SetBackdropBorderColor(Theme.Color("accent"))
        end)
        input:SetScript("OnEditFocusLost", function(self)
            local n = tonumber((tostring(self:GetText() or ""):gsub(",", "."):match("%-?%d+%.?%d*")) or "")
            self:SetText("")
            f.value:Show()
            f.box:SetBackdropBorderColor(Theme.Color("borderDim"))
            if cancel or not n then return end
            if percent then n = n / 100 end
            if step then n = math.floor(n / step + 0.5) * step end
            s:SetValue(math.min(maxV, math.max(minV, n)))
        end)
        input:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        input:SetScript("OnEscapePressed", function(self) cancel = true; self:ClearFocus() end)
        f.input = input
    end
    f.slider = s
    -- a new range (e.g. the largest window scale that still fits the screen)
    function f:SetRange(a, b)
        minV, maxV = a, b
        s:SetMinMaxValues(a, b)
        if self.Refresh then self:Refresh() end
    end
    f:Refresh()
    return f
end

---------------------------------------------------------------------------
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Color picker in the UI addon's look: saturation/brightness field, hue bar
-- (and an opacity bar), New / Prev, Hex, cancel / OK and the last colours.
-- Every change is handed to the callback right away; cancel (also the cross
-- and Escape) gives the old colour back.
---------------------------------------------------------------------------
local function hsv2rgb(h, s, v)
    local i = math.floor(h * 6) % 6
    local f = h * 6 - math.floor(h * 6)
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    if i == 0 then return v, t, p elseif i == 1 then return q, v, p elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v elseif i == 4 then return t, p, v end
    return v, p, q
end
local function rgb2hsv(r, g, b)
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    local d = mx - mn
    local h = 0
    if d > 0 then
        if mx == r then h = ((g - b) / d) % 6 elseif mx == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
        h = h / 6
    end
    return h, mx > 0 and d / mx or 0, mx
end
UI.HSV2RGB, UI.RGB2HSV = hsv2rgb, rgb2hsv

local picker
local PICK_SQ, BAR_W = 236, 18
local function gradient(tex, dir, c1, c2)
    tex:SetColorTexture(1, 1, 1, 1)
    if tex.SetGradient and CreateColor then
        tex:SetGradient(dir, CreateColor(c1[1], c1[2], c1[3], c1[4]), CreateColor(c2[1], c2[2], c2[3], c2[4]))
    elseif tex.SetGradientAlpha then
        tex:SetGradientAlpha(dir, c1[1], c1[2], c1[3], c1[4], c2[1], c2[2], c2[3], c2[4])
    end
end
local function recentList()
    local st = ns.db and ns.db.settings
    if not st then return {} end
    st.recentColors = st.recentColors or {}
    return st.recentColors
end

local function buildPicker()
    local p = CreateFrame("Frame", "LiebeGruesseColorPicker", UIParent, "BackdropTemplate")
    UI.Round(p, 3)
    p:SetBackdropColor(LOOK.dark[1], LOOK.dark[2], LOOK.dark[3], 0.97)
    p:SetBackdropBorderColor(1, 1, 1, 0.1)
    p:SetSize(440, 372)
    p:SetPoint("CENTER")
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:SetMovable(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", p.StartMoving)
    p:SetScript("OnDragStop", p.StopMovingOrSizing)
    p:Hide()
    tinsert(UISpecialFrames, "LiebeGruesseColorPicker")
    p.title = UI.Text(p, 14, "text", "CENTER")
    p.title:SetPoint("TOP", 0, -14)
    p.title:SetText(ns.L.COLOR_PICKER or "Color Picker")
    whiteAt(p.title, 0.85)
    local close = UI.IconButton(p, "x", 24, function() p.Cancel() end)
    close:SetPoint("TOPRIGHT", -10, -9)

    -- saturation (left → right) and brightness (bottom → top) for the current hue
    local sq = CreateFrame("Button", nil, p)
    sq:SetSize(PICK_SQ, PICK_SQ)
    sq:SetPoint("TOPLEFT", 16, -46)
    sq.hue = sq:CreateTexture(nil, "BACKGROUND")
    sq.hue:SetAllPoints()
    local white = sq:CreateTexture(nil, "BORDER")
    white:SetAllPoints()
    gradient(white, "HORIZONTAL", { 1, 1, 1, 1 }, { 1, 1, 1, 0 })
    local black = sq:CreateTexture(nil, "ARTWORK")
    black:SetAllPoints()
    gradient(black, "VERTICAL", { 0, 0, 0, 1 }, { 0, 0, 0, 0 })
    sq.mark = sq:CreateTexture(nil, "OVERLAY")
    sq.mark:SetTexture(SHAPES .. "circle")
    sq.mark:SetSize(10, 10)
    sq.markIn = sq:CreateTexture(nil, "OVERLAY", nil, 1)
    sq.markIn:SetTexture(SHAPES .. "circle")
    sq.markIn:SetSize(6, 6)
    sq.markIn:SetPoint("CENTER", sq.mark)
    sq.markIn:SetVertexColor(0, 0, 0, 1)

    -- hue bar: six gradients from red at the top back to red at the bottom
    local hue = CreateFrame("Button", nil, p)
    hue:SetSize(BAR_W, PICK_SQ)
    hue:SetPoint("TOPLEFT", sq, "TOPRIGHT", 12, 0)
    local stops = { { 1, 0, 0 }, { 1, 0, 1 }, { 0, 0, 1 }, { 0, 1, 1 }, { 0, 1, 0 }, { 1, 1, 0 }, { 1, 0, 0 } }
    for i = 1, 6 do
        local t = hue:CreateTexture(nil, "ARTWORK")
        t:SetPoint("TOPLEFT", 0, -(PICK_SQ / 6) * (6 - i))
        t:SetSize(BAR_W, PICK_SQ / 6)
        local lo, hi = stops[i], stops[i + 1]
        gradient(t, "VERTICAL", { lo[1], lo[2], lo[3], 1 }, { hi[1], hi[2], hi[3], 1 })
    end
    hue.mark = hue:CreateTexture(nil, "OVERLAY")
    hue.mark:SetColorTexture(1, 1, 1, 1)
    hue.mark:SetSize(BAR_W + 6, 2)

    -- opacity bar (only for colours with opacity)
    local alpha = CreateFrame("Button", nil, p)
    alpha:SetSize(BAR_W, PICK_SQ)
    alpha:SetPoint("TOPLEFT", hue, "TOPRIGHT", 10, 0)
    alpha.bg = alpha:CreateTexture(nil, "BACKGROUND")
    alpha.bg:SetAllPoints()
    alpha.bg:SetColorTexture(0.15, 0.15, 0.15, 1)
    alpha.fill = alpha:CreateTexture(nil, "ARTWORK")
    alpha.fill:SetAllPoints()
    alpha.mark = alpha:CreateTexture(nil, "OVERLAY")
    alpha.mark:SetColorTexture(1, 1, 1, 1)
    alpha.mark:SetSize(BAR_W + 6, 2)

    -- right column: New, Prev, Hex, cancel, OK
    local col = CreateFrame("Frame", nil, p)
    col:SetPoint("TOPLEFT", sq, "TOPRIGHT", 78, 0)
    col:SetSize(86, PICK_SQ)
    local function label(text, y)
        local l = UI.Text(col, 11, "text")
        l:SetPoint("TOPLEFT", 0, y)
        l:SetText(text)
        whiteAt(l, 0.6)
        return l
    end
    label(ns.L.COLOR_NEW or "New", 0)
    local new = UI.RoundFill(col, 3)
    new:SetPoint("TOPLEFT", 0, -16); new:SetSize(84, 30)
    local prev = CreateFrame("Button", nil, col)
    prev:SetPoint("TOPLEFT", 0, -50); prev:SetSize(84, 30)
    prev.fill = UI.RoundFill(prev, 3)
    prev.fill:SetAllPoints()
    p.prevFill = prev.fill
    label(ns.L.COLOR_PREV or "Prev", -84)
    label("Hex#", -116)
    local hex = UI.EditBox(col, 84, 26)
    hex:SetPoint("TOPLEFT", 0, -132)
    hex:SetJustifyH("CENTER")
    hex:SetMaxLetters(8)
    local cancel = CreateFrame("Button", nil, col)
    cancel:SetSize(84, 20)
    cancel:SetPoint("TOPLEFT", 0, -172)
    cancel.text = UI.Text(cancel, 11, "text", "CENTER")
    cancel.text:SetPoint("CENTER")
    cancel.text:SetText(ns.L.COLOR_CANCEL or "cancel")
    whiteAt(cancel.text, 0.55)
    cancel:SetScript("OnEnter", function(self) whiteAt(self.text, 0.9) end)
    cancel:SetScript("OnLeave", function(self) whiteAt(self.text, 0.55) end)
    cancel:SetScript("OnClick", function() p.Cancel() end)
    local ok = UI.Button(col, "OK", 84, 26, function() p.Confirm() end)
    ok:SetPoint("TOPLEFT", 0, -198)

    -- last used colours
    local recentHead = UI.Text(p, 11, "text")
    recentHead:SetPoint("TOPLEFT", sq, "BOTTOMLEFT", 0, -18)
    recentHead:SetText(ns.L.COLOR_RECENT or "Recent Colors")
    whiteAt(recentHead, 0.6)
    p.recent = {}
    for i = 1, 10 do
        local b = CreateFrame("Button", nil, p, "BackdropTemplate")
        UI.Round(b, 3)
        b:SetSize(22, 22)
        b:SetPoint("TOPLEFT", recentHead, "BOTTOMLEFT", (i - 1) * 28, -6)
        b:SetBackdropBorderColor(1, 1, 1, 0.25)
        b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(1, 1, 1, 0.8) end)
        b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(1, 1, 1, 0.25) end)
        b:SetScript("OnClick", function(self)
            local c = self.color
            if not c then return end
            p.h, p.s, p.v = rgb2hsv(c[1], c[2], c[3])
            if p.hasAlpha and c[4] then p.a = c[4] end
            p.Update(true)
        end)
        p.recent[i] = b
    end

    -- state → everything on screen; notify = hand the colour to the callback
    function p.RGB() return hsv2rgb(p.h, p.s, p.v) end
    function p.Update(notify, keepHex)
        local r, g, b = p.RGB()
        sq.hue:SetColorTexture(hsv2rgb(p.h, 1, 1))
        sq.mark:ClearAllPoints()
        sq.mark:SetPoint("CENTER", sq, "BOTTOMLEFT", p.s * PICK_SQ, p.v * PICK_SQ)
        sq.mark:SetVertexColor(1, 1, 1, 1)
        hue.mark:ClearAllPoints()
        hue.mark:SetPoint("CENTER", hue, "TOP", 0, -(p.h * PICK_SQ))
        alpha:SetShown(p.hasAlpha)
        gradient(alpha.fill, "VERTICAL", { r, g, b, 0 }, { r, g, b, 1 })
        alpha.mark:ClearAllPoints()
        alpha.mark:SetPoint("CENTER", alpha, "BOTTOM", 0, (p.a or 1) * PICK_SQ)
        new:SetBackdropColor(r, g, b, p.hasAlpha and (p.a or 1) or 1)
        if not keepHex then hex:SetText(("%02X%02X%02X"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)) end
        if notify and p.callback then ns.Safe(p.callback, r, g, b, p.hasAlpha and p.a or p.old[4]) end
    end
    -- dragging in the field or a bar
    local function track(which)
        return function(self)
            p.dragging = which
            ns.OnUpdate(self, "Widgets.lua: color picker drag", function()
                if not IsMouseButtonDown("LeftButton") then ns.OnUpdate(self, "", nil); p.dragging = nil; return end
                local x, y = GetCursorPosition()
                local sc = self:GetEffectiveScale()
                x, y = x / sc - self:GetLeft(), y / sc - self:GetBottom()
                local fx = math.max(0, math.min(1, x / self:GetWidth()))
                local fy = math.max(0, math.min(1, y / self:GetHeight()))
                if which == "sq" then p.s, p.v = fx, fy
                elseif which == "hue" then p.h = math.min(0.9999, 1 - fy)
                else p.a = fy end
                p.Update(true)
            end)
        end
    end
    sq:SetScript("OnMouseDown", track("sq"))
    hue:SetScript("OnMouseDown", track("hue"))
    alpha:SetScript("OnMouseDown", track("alpha"))
    hex:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        local t = (self:GetText() or ""):gsub("#", "")
        if #t == 6 and t:match("^%x+$") then
            local r, g, b = tonumber(t:sub(1, 2), 16) / 255, tonumber(t:sub(3, 4), 16) / 255, tonumber(t:sub(5, 6), 16) / 255
            p.h, p.s, p.v = rgb2hsv(r, g, b)
            p.Update(true, true)
        end
    end)
    prev:SetScript("OnClick", function()
        local o = p.old
        p.h, p.s, p.v = rgb2hsv(o[1], o[2], o[3])
        p.a = o[4]
        p.Update(true)
    end)
    function p.Cancel()
        local o, cb = p.old, p.callback
        p.callback = nil
        p:Hide()
        if cb and o then ns.Safe(cb, o[1], o[2], o[3], o[4]) end
    end
    function p.Confirm()
        local r, g, b = p.RGB()
        local list = recentList()
        for i = #list, 1, -1 do
            local c = list[i]
            if math.abs(c[1] - r) + math.abs(c[2] - g) + math.abs(c[3] - b) < 0.01 then table.remove(list, i) end
        end
        table.insert(list, 1, { r, g, b, p.hasAlpha and p.a or nil })
        while #list > 10 do table.remove(list) end
        p.callback = nil
        p:Hide()
    end
    -- closed by Escape: like cancel
    p:SetScript("OnHide", function() if p.callback then p.Cancel() end end)
    return p
end

function UI.PickColor(r, g, b, a, hasAlpha, callback)
    picker = picker or buildPicker()
    local p = picker
    if p:IsShown() and p.callback then p.Cancel() end
    p.old = { r or 1, g or 1, b or 1, a or 1 }
    p.hasAlpha = hasAlpha and true or false
    p.h, p.s, p.v = rgb2hsv(r or 1, g or 1, b or 1)
    p.a = a or 1
    p.callback = callback
    for i, btn in ipairs(p.recent) do
        local c = recentList()[i]
        btn.color = c
        btn:SetShown(c ~= nil)
        if c then btn:SetBackdropColor(c[1], c[2], c[3], 1) end
    end
    -- Prev shows the colour the picker started with
    p.prevFill:SetBackdropColor(r or 1, g or 1, b or 1, a or 1)
    p:Show()
    p.Update(false)
end

-- Color swatch; with a label the label sits to the right
function UI.ColorSwatch(parent, label, get, set, hasAlpha)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(label and 150 or 20, 18)
    -- the colour in a square with 3 px corners and a light edge (#e6e3e0)
    f.box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    UI.Round(f.box, 3)
    f.box:SetSize(18, 18)
    f.box:SetPoint(label and "LEFT" or "RIGHT")
    f.box:SetBackdropColor(0, 0, 0, 0)
    f.box:SetBackdropBorderColor(0.902, 0.890, 0.878, 1)
    f.color = UI.RoundFill(f.box, 2)
    f.color:SetPoint("TOPLEFT", 1, -1)
    f.color:SetPoint("BOTTOMRIGHT", -1, 1)
    if label then
        f.label = UI.Text(f, 12, "textDim")
        f.label:SetPoint("LEFT", f.box, "RIGHT", 8, 0)
        f.label:SetText(label)
    end
    function f:Refresh()
        local r, g, b, a = get()
        self.color:SetBackdropColor(r or 1, g or 1, b or 1, a or 1)
    end
    f:SetScript("OnEnter", function(self) self.box:SetBackdropBorderColor(Theme.Color("accent")) end)
    f:SetScript("OnLeave", function(self) self.box:SetBackdropBorderColor(0.902, 0.890, 0.878, 1) end)
    f:SetScript("OnClick", function(self)
        local r, g, b, a = get()
        UI.PickColor(r or 1, g or 1, b or 1, a or 1, hasAlpha, function(nr, ng, nb, na)
            ns.Safe(set, nr, ng, nb, na)
            self:Refresh()
        end)
    end)
    f:Refresh()
    return f
end

---------------------------------------------------------------------------
-- Light edge: the addon's own border of header and footer – a dim line, on
-- it a streak of accent light that is brightest at `at` (0..1 of the width)
-- and fades to both ends, and a soft glow rising from it (side "BOTTOM":
-- the edge under a frame, light rising up; "TOP": over it, light falling down)
---------------------------------------------------------------------------
local function gradient(tex, dir, r, g, b, a1, a2)
    if tex.SetGradient and CreateColor then
        tex:SetGradient(dir, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
    elseif tex.SetGradientAlpha then
        tex:SetGradientAlpha(dir, r, g, b, a1, r, g, b, a2)
    else
        tex:SetVertexColor(r, g, b, math.max(a1, a2) * 0.5)
    end
end
function UI.GlowEdge(parent, side, at)
    at = at or 0.3
    side = side or "BOTTOM"
    local e = {}
    local function tex(layer, blend)
        local t = parent:CreateTexture(nil, layer or "ARTWORK")
        t:SetTexture(WHITE)
        if blend then t:SetBlendMode(blend) end
        return t
    end
    e.base = tex("ARTWORK")
    e.base:SetPoint(side .. "LEFT"); e.base:SetPoint(side .. "RIGHT"); UI.Hair(e.base)
    -- the streak in two halves (rising to `at`, falling after it)
    e.left, e.right = tex("ARTWORK", "ADD"), tex("ARTWORK", "ADD")
    -- the glow: one soft cone (Media/Shapes/edge-glow: brightest at the line's
    -- middle, fading away from the line and to both sides – no hard edges),
    -- centred on the streak's brightest point and never wider than the frame
    e.glow = tex("BORDER", "ADD")
    UI.Shape(e.glow, "edge-glow")
    if side == "TOP" then e.glow:SetTexCoord(0, 1, 1, 0) end   -- light falling down from the line
    local GLOW_H, GLOW_MAX = 22, 560
    local function place()
        local w = parent:GetWidth() or 0
        local px = math.floor(w * at)
        e.left:ClearAllPoints(); e.right:ClearAllPoints()
        e.left:SetPoint(side .. "LEFT", 0, 0); e.left:SetSize(math.max(1, px), 1)
        -- the right half hangs from both ends: it can never run past the frame
        -- (a fixed width from an older size drew a line out of the window)
        e.right:SetPoint(side .. "LEFT", px, 0); e.right:SetPoint(side .. "RIGHT", 0, 0); UI.Hair(e.right)
        -- as wide as fits on both sides of the brightest point (inside the frame)
        local half = math.min(GLOW_MAX / 2, px, w - px, w * 0.35)
        local dy = side == "BOTTOM" and 1 or -1
        e.glow:ClearAllPoints()
        e.glow:SetPoint(side .. "LEFT", px - half, dy)
        e.glow:SetSize(math.max(1, half * 2), GLOW_H)
    end
    local function paint()
        local r, g, b = Theme.Color("accent")
        local br, bg, bb = Theme.Color("borderDim")
        e.base:SetVertexColor(br, bg, bb, 1)
        gradient(e.left, "HORIZONTAL", r, g, b, 0, 0.95)
        gradient(e.right, "HORIZONTAL", r, g, b, 0.95, 0)
        e.glow:SetVertexColor(r, g, b, 0.3)
    end
    parent:HookScript("OnSizeChanged", place)
    Theme.OnApply(paint)
    place(); paint()
    e.Place, e.Paint = place, paint
    return e
end

---------------------------------------------------------------------------
-- Colour with a source: accent colour, class colour or an own colour.
-- Stored as { r, g, b[, a], m = "accent" | "class" } (no m: own colour).
-- Getters may return a 5th value (the source), setters get it as 5th value:
-- set(r, g, b, a, m). The accent and class sources stay current: every
-- stored colour with a source follows the theme's accent and the class of
-- the character playing (UI.ResolveColors, on login and with every theme change).
---------------------------------------------------------------------------
function UI.SourceColor(m)
    if m == "accent" then return Theme.Color("accent") end
    if m == "class" then
        local _, class = ns.Call(UnitClass, "player")
        return ns.ClassColor(class)
    end
end
-- a stored colour table with its source brought up to date (returns it)
function UI.ResolveColor(c)
    if type(c) == "table" and (c.m == "accent" or c.m == "class") then
        local r, g, b = UI.SourceColor(c.m)
        if r then c[1], c[2], c[3] = r, g, b end
    end
    return c
end
-- a colour table for a setter: set(r, g, b, a, m) -> { r, g, b, a, m = m }
function UI.ColorTable(r, g, b, a, m)
    local c = { r, g, b }
    if a ~= nil then c[4] = a end
    if m == "accent" or m == "class" then c.m = m end
    return UI.ResolveColor(c)
end
-- every colour with a source in the settings (account and character)
function UI.ResolveColors()
    local seen = {}
    local function walk(t, depth)
        if seen[t] or depth > 8 then return end
        seen[t] = true
        if t.m and t[1] then UI.ResolveColor(t) end
        for k, v in pairs(t) do
            if type(v) == "table" and type(k) ~= "number" then walk(v, depth + 1) end
        end
    end
    local ok, st = pcall(function() return ns.Database.Settings() end)
    if ok and type(st) == "table" then walk(st, 0) end
    if type(ns.char) == "table" then walk(ns.char, 0) end
end
ns.On("LG_READY", function() ns.Safe(UI.ResolveColors) end)
Theme.OnApply(function() if ns.db then ns.Safe(UI.ResolveColors) end end)

-- three small squares: accent colour, class colour, own colour (opens the
-- colour picker). The one in use has an accent ring.
local COLOR_SOURCES = { { "accent", "COLOR_SRC_ACCENT" }, { "class", "COLOR_SRC_CLASS" }, { "custom", "COLOR_SRC_CUSTOM" } }
function UI.ColorChoice(parent, get, set, hasAlpha)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(3 * 22 + 2 * 5, 22)
    f.boxes = {}
    local function current()
        local r, g, b, a, m = get()
        return r or 1, g or 1, b or 1, a or 1, (m == "accent" or m == "class") and m or "custom"
    end
    for i, src in ipairs(COLOR_SOURCES) do
        local box = CreateFrame("Button", nil, f, "BackdropTemplate")
        UI.Round(box)
        box:SetSize(22, 22)
        box:SetPoint("LEFT", (i - 1) * 27, 0)
        box:SetBackdropColor(0, 0, 0, 0)
        box.fill = UI.RoundFill(box, 3)
        box.fill:SetPoint("TOPLEFT", 2, -2)
        box.fill:SetPoint("BOTTOMRIGHT", -2, 2)
        box.src = src[1]
        box:SetScript("OnEnter", function(self)
            self.hot = true; f:Refresh()
            UI.Tooltip(self, ns.L[src[2]], self.src == "custom" and { ns.L.COLOR_SRC_CUSTOM_TIP } or nil)
        end)
        box:SetScript("OnLeave", function(self) self.hot = false; f:Refresh(); GameTooltip:Hide() end)
        box:SetScript("OnClick", function(self)
            local r, g, b, a = current()
            if self.src == "custom" then
                UI.PickColor(r, g, b, a, hasAlpha, function(nr, ng, nb, na)
                    ns.Safe(set, nr, ng, nb, na, nil)
                    f:Refresh()
                end)
            else
                local sr, sg, sb = UI.SourceColor(self.src)
                ns.Safe(set, sr, sg, sb, a, self.src)
                f:Refresh()
            end
        end)
        f.boxes[i] = box
    end
    function f:Refresh()
        local r, g, b, a, m = current()
        for _, box in ipairs(self.boxes) do
            if box.src == "custom" then
                -- the own colour: what is set now (or the last colour while a source is in use)
                box.fill:SetBackdropColor(r, g, b, a)
            else
                local sr, sg, sb = UI.SourceColor(box.src)
                box.fill:SetBackdropColor(sr or 1, sg or 1, sb or 1, 1)
            end
            local on = box.src == m
            if on then
                local ar, ag, ab = Theme.Color("accent")
                box:SetBackdropBorderColor(ar, ag, ab, 1)
            else
                box:SetBackdropBorderColor(1, 1, 1, box.hot and 0.6 or 0.18)
            end
            box.fill:SetAlpha(on and 1 or 0.55)
        end
    end
    Theme.OnApply(function() if f:IsVisible() then f:Refresh() end end)
    f:Refresh()
    return f
end

---------------------------------------------------------------------------
-- Sub tabs inside a page: white active tab with accent underline
---------------------------------------------------------------------------
function UI.SubTabs(parent, tabs, onSelect)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(28)
    bar.buttons = {}
    -- room between the tabs, the padding round a title and the smallest tab (TopRow changes them)
    bar.gap, bar.pad, bar.minW = 6, 28, 60
    local x = 0
    for i, tab in ipairs(tabs) do
        tab.title = UI.TitleCase(tab.title)
        local b = CreateFrame("Button", nil, bar)
        b:SetHeight(28)
        b.text = UI.Text(b, 15, "textDim", "CENTER", nil, true)
        b.text:SetPoint("CENTER", 0, 1)
        b.text:SetText(tab.iconOnly and "" or tab.title)
        -- a small muted note right of the title (e.g. "4 / 9"), see bar:SetNote
        b.note = UI.Text(b, 12, "muted", "LEFT", nil, false)
        b.note:SetPoint("LEFT", b.text, "RIGHT", 5, 0)
        b.note:Hide()
        local w = math.max(60, (b.text:GetStringWidth() or 0) + 28, #tab.title * 6.5 + 28)
        -- icon-only tab (little room): the title shows in the tooltip
        if tab.iconOnly and tab.icon then
            b.icon = UI.Icon(b, tab.icon, 14, "muted")
            b.icon:SetPoint("CENTER", 0, 1)
            b.tipTitle = tab.title
            w = 40
        end
        b:SetWidth(w)
        b:SetPoint("LEFT", x, 0)
        x = x + w + bar.gap
        b.def, b.natural = tab, w
        b.compact = tab.iconOnly and w or math.max(48, math.min(w, (b.text:GetStringWidth() or (#tab.title * 6)) + 14))
        b.line = UI.Fill(b, "accent", "ARTWORK")
        b.line:SetPoint("BOTTOMLEFT", 6, 0); b.line:SetPoint("BOTTOMRIGHT", -6, 0); b.line:SetHeight(2)
        -- glow of the active tab: a soft accent light rising from its line
        b.glow = b:CreateTexture(nil, "BORDER")
        b.glow:SetTexture(WHITE)
        b.glow:SetBlendMode("ADD")
        b.glow:SetPoint("BOTTOMLEFT", 6, 2); b.glow:SetPoint("BOTTOMRIGHT", -6, 2); b.glow:SetHeight(14)
        b.glow:Hide()
        local function glowColor()
            local r, g, bl = Theme.Color("accent")
            if b.glow.SetGradient and CreateColor then
                b.glow:SetGradient("VERTICAL", CreateColor(r, g, bl, 0.28), CreateColor(r, g, bl, 0))
            elseif b.glow.SetGradientAlpha then
                b.glow:SetGradientAlpha("VERTICAL", r, g, bl, 0.28, r, g, bl, 0)
            else
                b.glow:SetVertexColor(r, g, bl, 0.12)
            end
        end
        glowColor()
        Theme.OnApply(glowColor)
        b:SetScript("OnClick", function() bar:Select(tab.key) end)
        local function tint(self, role)
            self.text:SetTextColor(Theme.Color(role))
            if self.icon then self.icon:SetVertexColor(Theme.Color(role)) end
        end
        b.tint = tint
        b:SetScript("OnEnter", function(self)
            if bar.current ~= self.key then tint(self, "text") end
            if self.tipTitle then UI.Tooltip(self, self.tipTitle) end
        end)
        b:SetScript("OnLeave", function(self)
            if bar.current ~= self.key then tint(self, "textDim") end
            if self.tipTitle then GameTooltip:Hide() end
        end)
        b.key = tab.key
        -- search hits in this tab (small accent number, top right)
        b.hits = UI.Text(b, 10, "accent", "LEFT", nil, true)
        b.hits:SetPoint("LEFT", b.text, "RIGHT", 4, 4)
        b.hits:Hide()
        bar.buttons[i] = b
    end
    -- the note right of a tab title (nil or "" removes it); the tab grows to fit
    local function noteW(b) return (b.noteText and b.noteText ~= "") and ((b.note:GetStringWidth() or 0) > 0 and b.note:GetStringWidth() or #b.noteText * 6) + 5 or 0 end
    local function measure(b)
        local def = b.def
        if def.iconOnly then return end
        local shown = b.text:GetText()
        b.text:SetText(def.title)
        local tw = b.text:GetStringWidth() or 0
        local nw = noteW(b)
        b.natural = math.max(bar.minW, tw + nw + bar.pad, tw == 0 and #def.title * 6.5 * UI.FontGrow() + nw + bar.pad or 0)
        b.compact = math.max(math.min(48, bar.minW), math.min(b.natural, tw + nw + math.min(14, bar.pad)))
        b.text:SetText(shown)
        b.text:ClearAllPoints()
        b.text:SetPoint("CENTER", -math.floor(nw / 2), 1)
    end
    function bar:SetNote(key, s)
        for _, b in ipairs(self.buttons) do
            if b.key == key and b.noteText ~= s then
                b.noteText = s
                b.note:SetText(s or "")
                b.note:SetShown(s ~= nil and s ~= "" and b.text:GetText() ~= "")
                measure(b)
                if self.lastMax then self:Fit(self.lastMax)
                else
                    local x = 0
                    for _, o in ipairs(self.buttons) do
                        if not o.off then
                            o:SetWidth(o.def.iconOnly and o:GetWidth() or o.natural)
                            o:ClearAllPoints(); o:SetPoint("LEFT", x, 0)
                            x = x + o:GetWidth() + self.gap
                        end
                    end
                end
            end
        end
    end
    -- hides a tab (e.g. one only officers may open); the others close up
    function bar:SetTabShown(key, on)
        local changed = false
        for _, b in ipairs(self.buttons) do
            if b.key == key and (not b.off) ~= (on and true or false) then b.off = not on or nil; changed = true end
        end
        if not changed then return end
        if self.lastMax then self:Fit(self.lastMax); return end
        local x = 0
        for _, o in ipairs(self.buttons) do
            o:SetShown(not o.off)
            if not o.off then
                o:ClearAllPoints(); o:SetPoint("LEFT", x, 0)
                x = x + (o:GetWidth() or 0) + self.gap
            end
        end
    end
    -- n = number of search hits in that tab (nil hides it)
    function bar:SetHits(key, n)
        for _, b in ipairs(self.buttons) do
            if b.key == key then
                b.hits:SetShown(n ~= nil and n > 0)
                b.hits:SetText(n and n > 0 and tostring(n) or "")
            end
        end
    end
    local divider = UI.Divider(bar)
    divider:SetPoint("BOTTOMLEFT"); divider:SetPoint("BOTTOMRIGHT")
    bar.divider = divider
    -- the first tab row a page builds directly on itself is its top row (Window: no extra title row)
    local W = ns.Window
    if W and W.buildingFrame and parent == W.buildingFrame and not W.ownTabs then W.ownTabs = bar end
    -- little room: narrower tabs first, then tabs with an icon show only the icon
    -- (title in the tooltip). Returns the width the tabs take.
    function bar:Fit(maxW)
        self.lastMax = maxW
        -- iconsFrom: in the compact mode, tabs (with an icon, not the current one)
        -- from this many counted from the end on show only their icon
        local function apply(mode, iconsFrom)
            local x = 0
            local fromEnd = 0
            local n = #self.buttons
            for i, b in ipairs(self.buttons) do
              b:SetShown(not b.off)
              if not b.off then
                local def = b.def
                local partly = false
                if iconsFrom and def.icon and b.key ~= self.current then
                    fromEnd = 0
                    for j = i, n do
                        local o = self.buttons[j]
                        if o.def.icon and o.key ~= self.current then fromEnd = fromEnd + 1 end
                    end
                    partly = fromEnd <= iconsFrom
                end
                local iconOnly = def.iconOnly or (mode == "icons" and def.icon ~= nil) or partly
                local w
                if iconOnly then
                    if not b.icon then b.icon = UI.Icon(b, def.icon, 14, "muted"); b.icon:SetPoint("CENTER", 0, 1) end
                    b.icon:Show()
                    b.text:SetText("")
                    b.note:Hide()
                    b.tipTitle = def.title
                    w = 40
                else
                    if b.icon then b.icon:Hide() end
                    b.text:SetText(def.title)
                    b.note:SetShown(b.noteText ~= nil and b.noteText ~= "")
                    b.tipTitle = nil
                    w = (mode == "natural") and b.natural or b.compact
                end
                b:SetWidth(w)
                b:ClearAllPoints()
                b:SetPoint("LEFT", x, 0)
                x = x + w + self.gap
              end
            end
            return x - self.gap
        end
        local used
        for _, mode in ipairs({ "natural", "compact" }) do
            used = apply(mode)
            self.mode = mode
            if used <= maxW then break end
        end
        -- still too wide: tabs at the end show only their icon, one more at a
        -- time (the current tab keeps its title), all of them at the last
        if used > maxW then
            for k = 1, #self.buttons - 1 do
                used = apply("compact", k)
                self.mode = "mixed"
                if used <= maxW then break end
            end
            if used > maxW then used = apply("icons"); self.mode = "icons" end
        end
        for _, b in ipairs(self.buttons) do b.tint(b, b.key == self.current and "text" or "textDim") end
        return used
    end
    -- the page's top row in the main window: 45 high, 14 pt titles with 6 px
    -- padding and 24 px between the tabs, the accent line 2 px above the bottom
    -- edge and as wide as the tab; no glow (the strip behind is the window's)
    function bar:TopRow(h)
        self.topRow = true
        self.gap, self.pad, self.minW = 24, 13, 30
        self:SetHeight(h)
        for _, b in ipairs(self.buttons) do
            b:SetHeight(h)
            Theme.RegisterText(b.text, 14, b.key == self.current and "text" or "textDim", nil, true)
            Theme.SetFont(b.text, Theme.Font(true), Theme.FontSize(14), "")
            b.line:ClearAllPoints()
            b.line:SetPoint("BOTTOMLEFT", 0, 2); b.line:SetPoint("BOTTOMRIGHT", 0, 2)
            b.glow:Hide()
            b.glow.off = true
            if not b.grow then
                b.grow = b.line:CreateAnimationGroup()
                local sc = b.grow:CreateAnimation("Scale")
                if sc.SetScaleFrom then sc:SetScaleFrom(0.01, 1); sc:SetScaleTo(1, 1)
                elseif sc.SetFromScale then sc:SetFromScale(0.01, 1); sc:SetToScale(1, 1) end
                sc:SetDuration(0.25)
                if sc.SetSmoothing then sc:SetSmoothing("OUT") end
            end
            measure(b)
        end
        if self.divider then self.divider:Hide() end
        -- the row fits its width (more tabs than room: compact titles, then icons)
        if not self.fitHooked then
            self.fitHooked = true
            self:HookScript("OnSizeChanged", function(bar, w)
                w = tonumber(w) or 0
                if w > 50 and math.abs(w - (bar.lastMax or 0)) > 0.5 then bar:Fit(w) end
            end)
        end
        local w = self:GetWidth() or 0
        if w > 50 and not self.lastMax then self.lastMax = w end
        if self.lastMax then self:Fit(self.lastMax)
        else
            local x = 0
            for _, b in ipairs(self.buttons) do
                b:SetWidth(b.def.iconOnly and b:GetWidth() or b.natural)
                b:ClearAllPoints(); b:SetPoint("LEFT", x, 0)
                x = x + b:GetWidth() + self.gap
            end
        end
    end
    -- the tabs as a small segment (a page inside a group of pages: the group has the top row)
    function bar:SegmentRow(h)
        h = h or 24
        self.segRow = true
        self.gap, self.pad, self.minW = 0, 24, 40
        self:SetHeight(h)
        if not self.segBox then
            self.segBox = CreateFrame("Frame", nil, self)
            self.segBox:SetFrameLevel(math.max(0, self:GetFrameLevel() - 1))
            UI.Round(self.segBox, 3)
            UI.Skin(self.segBox, "input", "borderDim")
        end
        local x = 0
        for _, b in ipairs(self.buttons) do
            b:SetHeight(h)
            Theme.RegisterText(b.text, 11.5, b.key == self.current and "text" or "textDim", nil, true)
            Theme.SetFont(b.text, Theme.Font(true), Theme.FontSize(11.5), "")
            b.line.off = true; b.line:Hide()
            b.glow.off = true; b.glow:Hide()
            if not b.segFill then
                b.segFill = UI.Fill(b, "accent", "BACKGROUND")
                b.segFill:SetPoint("TOPLEFT", 2, -2); b.segFill:SetPoint("BOTTOMRIGHT", -2, 2)
            end
            measure(b)
            b:SetWidth(b.natural)
            b:ClearAllPoints(); b:SetPoint("LEFT", x, 0)
            x = x + b.natural
        end
        self.segBox:ClearAllPoints()
        self.segBox:SetPoint("LEFT", 0, 0)
        self.segBox:SetSize(x, h)
        self.Fit = function() return x end
        if self.current then self:Select(self.current) end
    end
    function bar:Select(key)
        local switching = self.current ~= nil and self.current ~= key and Motion.Time("page")
        self.current = key
        for _, b in ipairs(self.buttons) do
            local on = b.key == key
            b.line:SetShown(on and not b.line.off)
            if b.segFill then b.segFill:SetShown(on) end
            -- no alpha fade on the glow: an Alpha animation on a gradient
            -- texture drops the gradient and flashes a white box
            b.glow:SetShown(on and not b.glow.off)
            if on and switching and b.grow then b.grow:Stop(); b.grow:Play() end
            b.tint(b, on and "text" or "textDim")
        end
        -- partly icons only: the new current tab shows its title
        if self.mode == "mixed" and self.lastMax then self:Fit(self.lastMax) end
        -- tab switch: whatever the new tab shows fades in (frames that were hidden before)
        local before
        if switching then
            before = {}
            for _, c in ipairs({ parent:GetChildren() }) do before[c] = c:IsShown() end
        end
        ns.Safe(onSelect, key)
        if before then
            for _, c in ipairs({ parent:GetChildren() }) do
                if c ~= self and not before[c] and c:IsShown() then Motion.FadeIn(c, "page") end
            end
        end
    end
    Theme.OnApply(function()
        -- the font size changed: the tabs take the width of their titles again
        local x = 0
        for _, b in ipairs(bar.buttons) do
            local def = b.def
            measure(b)
            if not bar.lastMax then
                b:SetWidth(b.natural)
                b:ClearAllPoints()
                b:SetPoint("LEFT", x, 0)
                x = x + b.natural + bar.gap
            end
        end
        if bar.lastMax then bar:Fit(bar.lastMax) end
        if bar.current then
            for _, b in ipairs(bar.buttons) do b.tint(b, b.key == bar.current and "text" or "textDim") end
        end
    end)
    return bar
end

---------------------------------------------------------------------------
-- Side tabs: the tabs of a page as a list on the left – icon tile, title, a
-- short line below and (optional) an on / off switch per entry. Same calls as
-- UI.SubTabs (Select, SetHits, buttons, current), so UI.TabSearch works.
--   tabs = { { key, title, sub, icon, get = fn() -> on, set = fn(on) }, ... }
--   bar.Refresh() repaints every switch (after a change elsewhere)
---------------------------------------------------------------------------
UI.SIDE_TABS_W = 236
function UI.SideTabs(parent, tabs, onSelect)
    -- (design 2.0: a card with plain entries – name, short line, a dot for on / off;
    -- the picked one tinted with an accent edge. The switch sits by the page title.)
    local ROW, GAPY = 42, 2
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetWidth(UI.SIDE_TABS_W)
    bar.buttons = {}
    UI.Round(bar, 3)
    UI.Skin(bar, "panel", "borderDim")
    local function paint(b)
        local on = b.key == bar.current
        local live = not b.def.get or b.def.get()
        local r, g, bl = Theme.Color("accent")
        b.box:SetBackdropColor(r, g, bl, on and 0.14 or 0)
        b.box:SetBackdropBorderColor(r, g, bl, on and 0.8 or 0)
        b.title:SetTextColor(Theme.Color((on or live) and "text" or "textDim"))
        b.tile:SetBackdropColor(Theme.Color(live and "accentDim" or "input"))
        b.tile:SetBackdropBorderColor(Theme.Color(on and "accent" or "borderDim"))
        b.icon:SetVertexColor(Theme.Color(live and "accent" or "muted"))
        if b.dot then b.dot:SetVertexColor(Theme.Color(live and "good" or "muted")); b.dot:SetAlpha(live and 1 or 0.6) end
    end
    for i, tab in ipairs(tabs) do
        local b = CreateFrame("Button", nil, bar)
        b:SetHeight(ROW)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * (ROW + GAPY))
        b:SetPoint("TOPRIGHT", -6, -6 - (i - 1) * (ROW + GAPY))
        b.def, b.key = tab, tab.key
        b.box = CreateFrame("Frame", nil, b)
        b.box:SetAllPoints()
        b.box:SetFrameLevel(b:GetFrameLevel())
        UI.Round(b.box, 3)
        b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetAlpha(0.5)
        -- (the icon tile only shows on narrow pages, where the names go)
        b.tile = UI.Panel(b, "accentDim", "borderDim")
        b.tile:SetSize(30, 30)
        b.tile:SetPoint("CENTER")
        b.tile:Hide()
        b.icon = UI.Icon(b.tile, tab.icon or "dot", 16, "accent")
        b.icon:SetPoint("CENTER")
        b.title = UI.Text(b, 12.5, "text", "LEFT", nil, true)
        b.title:SetText(tab.title)
        b.sub = UI.Text(b, 10, "textDim", "LEFT")
        b.sub:SetText(tab.sub or "")
        b.sub:SetWordWrap(false)
        if tab.get and tab.set then
            b.dot = UI.Shape(b:CreateTexture(nil, "OVERLAY"), "circle")
            b.dot:SetSize(6, 6)
            b.dot:SetPoint("RIGHT", -10, 0)
        end
        local right = b.dot and -24 or -8
        if tab.sub then
            b.title:SetHeight(16); b.sub:SetHeight(12)
            b.title:SetPoint("TOPLEFT", b, "TOPLEFT", 9, -7)
            b.sub:SetPoint("TOPLEFT", b, "TOPLEFT", 9, -24)
        else
            b.title:SetPoint("LEFT", b, "LEFT", 9, 0)
        end
        b.title:SetPoint("RIGHT", b, "RIGHT", right, 0)
        b.sub:SetPoint("RIGHT", b, "RIGHT", right, 0)
        b.hits = UI.Text(b, 10, "accent", "LEFT", nil, true)
        b.hits:SetPoint("LEFT", b.title, "LEFT", (b.title:GetStringWidth() or 60) + 4, 4)
        b.hits:Hide()
        b:SetScript("OnClick", function() bar:Select(tab.key) end)
        b:SetScript("OnEnter", function(self)
            if bar.current ~= self.key then self.title:SetTextColor(Theme.Color("text")) end
            -- icons only: the name moves into the tooltip
            if bar.compact then
                local sub = self.sub:GetText()
                UI.Tooltip(self, tab.title, sub and sub ~= "" and { sub } or nil)
            end
        end)
        b:SetScript("OnLeave", function(self) paint(self); if bar.compact then GameTooltip:Hide() end end)
        b.tint = function(self) paint(self) end
        bar.buttons[i] = b
    end
    bar:SetHeight(12 + #tabs * (ROW + GAPY))
    function bar:SetHits(key, n)
        for _, b in ipairs(self.buttons) do
            if b.key == key then
                b.hits:ClearAllPoints()
                b.hits:SetPoint("LEFT", b.title, "LEFT", math.min((b.title:GetStringWidth() or 60), 130) + 4, 4)
                b.hits:SetShown(n ~= nil and n > 0)
                b.hits:SetText(n and n > 0 and tostring(n) or "")
            end
        end
    end
    -- narrow pages: only the icon tiles (name and short line in the tooltip)
    function bar:SetCompact(on)
        on = on and true or false
        if self.compact == on then return end
        self.compact = on
        for _, b in ipairs(self.buttons) do
            b.title:SetShown(not on)
            b.sub:SetShown(not on)
            if on then b.hits:Hide() end
            if b.dot then b.dot:SetShown(not on) end
            b.tile:SetShown(on)
        end
    end
    -- the short line under a title (e.g. a count that changes)
    function bar:SetSub(key, text)
        for _, b in ipairs(self.buttons) do
            if b.key == key and b.sub:GetText() ~= text then b.sub:SetText(text or "") end
        end
    end
    function bar:Fit() return self:GetWidth() end
    function bar.Refresh() for _, b in ipairs(bar.buttons) do paint(b) end end
    function bar:Select(key)
        local switching = self.current ~= nil and self.current ~= key and Motion.Time("page")
        self.current = key
        for _, b in ipairs(self.buttons) do paint(b) end
        local before
        if switching then
            before = {}
            for _, c in ipairs({ parent:GetChildren() }) do before[c] = c:IsShown() end
        end
        ns.Safe(onSelect, key)
        if before then
            for _, c in ipairs({ parent:GetChildren() }) do
                if c ~= self and not before[c] and c:IsShown() then Motion.FadeIn(c, "page") end
            end
        end
    end
    Theme.OnApply(function() bar.Refresh() end)
    return bar
end

---------------------------------------------------------------------------
-- Toolbar: a row of buttons at the top of a page
---------------------------------------------------------------------------
function UI.Toolbar(parent, buttons)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(26)
    bar.buttons = {}
    for i, def in ipairs(buttons) do
        local b = UI.Button(bar, def.text, def.width or 110, 26, def.onClick, def.icon)
        if def.text == "" and b.icon then b.icon:ClearAllPoints(); b.icon:SetPoint("CENTER") end
        if def.tip then b.tip = { def.tip } end
        b.noFit = true   -- the toolbar sizes its buttons itself
        b.fullW = math.max(def.width or 110, b:NeededWidth())
        bar.buttons[i] = b
    end
    -- too narrow: buttons with an icon shrink to the icon (last ones first), the name moves into the tooltip
    function bar:Fit()
        local avail = self:GetWidth() or 0
        if avail <= 0 then avail = 1e9 end
        local total = 0
        for _, b in ipairs(self.buttons) do total = total + b.fullW + 8 end
        local small = {}
        for i = #self.buttons, 1, -1 do
            if total - 8 <= avail then break end
            local b = self.buttons[i]
            if b.icon then small[i] = true; total = total - b.fullW + 34 end
        end
        local x = 0
        -- bar.right: the buttons sit at the right end
        if self.right and avail < 1e9 then x = math.max(0, avail - (total - 8)) end
        for i, b in ipairs(self.buttons) do
            if b.label and not b.fullText then b.fullText = b.label:GetText() end
            local s = small[i]
            b:SetWidth(s and 34 or b.fullW)
            b.label:SetShown(not s)
            if b.icon then
                b.icon:ClearAllPoints()
                if s or (b.fullText or "") == "" then b.icon:SetPoint("CENTER") else b.icon:SetPoint("RIGHT", b.label, "LEFT", -6, 0) end
            end
            b.tipTitle = s and b.fullText or nil
            if s and not b.tip then b.tip = {} end
            b:ClearAllPoints()
            b:SetPoint("LEFT", x, 0)
            x = x + (s and 34 or b.fullW) + 8
        end
    end
    bar:SetScript("OnSizeChanged", function(self) self:Fit() end)
    bar:Fit()
    return bar
end

---------------------------------------------------------------------------
-- Windows remember where they were dragged (moved by their own title area,
-- not in the global "move elements" mode).
--   UI.RememberPosition(frame, key, default { point, relPoint, x, y })
---------------------------------------------------------------------------
local function windowPositions()
    local st = ns.Database.Settings()
    st.windowPos = st.windowPos or {}
    return st.windowPos
end
function UI.HasWindowPosition(key) return windowPositions()[key] ~= nil end
-- puts a window back on its saved place (e.g. after it was docked elsewhere)
function UI.ApplyWindowPosition(frame, key, default)
    local p = windowPositions()[key] or default or { "CENTER", "CENTER", 0, 0 }
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end
function UI.RememberPosition(frame, key, default)
    frame.lgPosKey, frame.lgPosDefault = key, default   -- "⋮" › Reset position
    local pos = windowPositions()[key]
    -- older versions kept these windows in the move-elements mode
    local m = ns.Database.Settings().movers
    if not pos and m and m.pos and m.pos[key] then pos = m.pos[key]; windowPositions()[key] = pos end
    local p = pos or default or { "CENTER", "CENTER", 0, 0 }
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    frame:HookScript("OnDragStop", function(self)
        local left, top = self:GetLeft(), self:GetTop()
        if not left or not top then return end
        windowPositions()[key] = { "TOPLEFT", "BOTTOMLEFT", left, top }
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end)
end
-- back to the saved place (after the frame sat docked to another one)
function UI.RestorePosition(frame)
    local p = windowPositions()[frame.lgPosKey] or frame.lgPosDefault or { "CENTER", "CENTER", 0, 0 }
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end
function UI.ResetWindowPosition(frame, key, default)
    windowPositions()[key] = nil
    local p = default or { "CENTER", "CENTER", 0, 0 }
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

---------------------------------------------------------------------------
-- Resizable windows: corner grip, size bounds, size saved per key.
--   UI.Resizable(frame, "council", minW, minH, maxW, maxH, onResize)
---------------------------------------------------------------------------
function UI.Resizable(frame, key, minW, minH, maxW, maxH, onResize)
    local st = ns.Database.Settings()
    st.sizes = st.sizes or {}
    local saved = st.sizes[key]
    if saved and saved[1] and saved[2] then
        frame:SetSize(math.max(minW, math.min(maxW, saved[1])), math.max(minH, math.min(maxH, saved[2])))
    end
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(minW, minH, maxW, maxH)
    elseif frame.SetMinResize then frame:SetMinResize(minW, minH); if frame.SetMaxResize then frame:SetMaxResize(maxW, maxH) end end
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        st.sizes[key] = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
        if onResize then ns.Safe(onResize, frame) end
    end)
    grip:SetScript("OnEnter", function(self) UI.Tooltip(self, ns.L.RESIZE_TIP) end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- double-click the grip (or "⋮" › Reset size): back to the default size
    local function resetSize()
        st.sizes[key] = nil
        if frame.defaultSize then frame:SetSize(frame.defaultSize[1], frame.defaultSize[2]) end
        if onResize then ns.Safe(onResize, frame) end
    end
    grip:SetScript("OnDoubleClick", resetSize)
    frame.lgSizeReset = resetSize
    if onResize then
        frame:HookScript("OnSizeChanged", function() ns.Debounce("resize-" .. key, 0.05, function() ns.Safe(onResize, frame) end) end)
    end
    frame.grip = grip
    return grip
end

---------------------------------------------------------------------------
-- Settings forms: full-width sections with striped two-column rows.
--   local form = UI.Form(parent)
--   local s = form:Section("Title")
--   s:Toggle(label, get, set, { col = 1|2|0, tip = , show = fn })
--   s:Slider(label, min, max, step, get, set, { fmt = fn, ... })
--   s:Dropdown(label, items, get, set, opts)    s:Segment(label, options, get, set, opts)
--   s:Color(label, get, set, opts)              s:Edit(label, get, set, opts)
--   s:Buttons({ {text, fn}, ... }, opts)          s:Note(text, opts)
--   form:Refresh()  form:Layout()
---------------------------------------------------------------------------
-- Layout: every section spans the full width – a small upper-case heading
-- (chevron on the right folds it), below it a flat block with striped lines.
-- With room the rows sit in two columns (label left, control right in each
-- half, a thin line between the halves); notes, buttons and custom content
-- (col = 0) take a whole line.
-- compact (Ben, 1.1.7): low lines, small headings, tight gaps – long pages get short
local ROW_H, CONTROL_W, HEAD_H, CARD_GAP, GRID_MIN = 44, 150, 26, 20, 640
local SLIDER_W = 185
-- design 3 (12-12): every section is a card with its title, a summary of what is set
-- and a chevron inside; wide forms put the cards in two columns (the live preview
-- stays a band on top). Closed cards still say what is set.
local FOLD_H, COLS_MIN, COL_GAP = 44, 900, 12
UI.FORM_COLS_MIN = COLS_MIN
-- the summary of a closed card: its values in a few words ("group + raid · always")
local function lowFirst(s)
    s = tostring(s or "")
    if s:sub(2, 2):match("%l") then return s:sub(1, 1):lower() .. s:sub(2) end
    return s
end
UI.SummaryWord = lowFirst
-- bigger text (window header "Font size") → taller lines; the default size keeps them as they are
function UI.FontGrow()
    return math.max(1, Theme.FontSize(1000) / 950)
end
UI.FORM_ROW_H = ROW_H

-- every form, with the page it was built on (settings search)
UI.forms = {}

function UI.Form(parent)
    local scroll, body = UI.ScrollArea(parent)
    local form = { scroll = scroll, body = body, sections = {}, page = ns.Window and ns.Window.building }
    UI.forms[#UI.forms + 1] = form
    -- another font size: lines and notes take their new heights
    Theme.OnApply(function() if form.Layout and #form.sections > 0 then ns.Safe(form.Layout, form) end end)

    -- areas (Ben 12-16): a tab row above the cards – "Simple" (the settings the
    -- page names in form.simple), "All" and one tab per card; a search always
    -- looks through everything
    local function searching() return (form.queryText or ""):find("%S") ~= nil end
    local function areaOn() return form.area ~= nil and not searching() end
    local function inArea(section, row)
        if not areaOn() then return true end
        if form.area == "simple" then
            local k = type(row.labelText) == "string" and row.labelText:lower()
            return (k and form.simple and form.simple[k]) and true or false
        end
        return form.area == section
    end

    -- a setting that differs from its default gets a small glowing dot left of
    -- its label; a click on it sets the default again
    local function same(a, b)
        if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.0005 end
        return a == b
    end
    local function isDefault(row)
        local d = row.defaultFn and row.defaultFn()
        if d == nil then return true end
        if row.isColor then
            if type(d) ~= "table" then return true end
            local cur = { row.getFn() }
            for i = 1, 3 do if not same(cur[i] or 1, d[i] or 1) then return false end end
            if cur[5] ~= d.m then return false end   -- accent / class source
            return row.hasAlpha ~= true or same(cur[4] or 1, d[4] or 1)
        end
        if type(d) == "table" then return true end
        return same(row.getFn(), d)
    end
    local function watch(row, get, set, o, isColor)
        local defFn = o.default or UI.DefaultOf[get]
        if not defFn or type(get) ~= "function" then return set end
        row.getFn, row.defaultFn, row.isColor, row.hasAlpha = get, defFn, isColor, o.alpha
        local dot = CreateFrame("Button", nil, row)
        dot:SetSize(14, 14)
        dot:SetPoint("LEFT", 4, 0)
        dot:SetFrameLevel(row:GetFrameLevel() + 4)
        dot.halo = UI.Icon(dot, "dot", 14, "accent", "BACKGROUND")
        dot.halo:SetPoint("CENTER")
        dot.halo:SetAlpha(0.45)
        dot.core = UI.Icon(dot, "dot", 6, "accent", "ARTWORK")
        dot.core:SetPoint("CENTER")
        -- the halo breathes a few times when the dot appears, then stays still
        -- (an endless loop on every changed setting kept the window redrawing)
        local pulse = dot.halo:CreateAnimationGroup()
        ns.Loop(pulse, "BOUNCE", "Widgets.lua:2249")
        pulse:SetScript("OnLoop", function(self)
            self.loops = (self.loops or 0) + 1
            if self.loops >= 4 then self:Stop() end
        end)
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.25); fade:SetToAlpha(1)
        fade:SetDuration(0.9)
        if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
        dot.pulse = pulse
        dot:SetScript("OnShow", function(self)
            self.pulse.loops = 0
            if Motion.On() then self.pulse:Play() end
        end)
        dot:SetScript("OnHide", function(self) self.pulse:Stop() end)
        dot:SetScript("OnEnter", function(self)
            self.halo:SetAlpha(0.8)
            UI.Tooltip(self, ns.L.CHANGED_SETTING, { ns.L.CHANGED_SETTING_TIP })
        end)
        dot:SetScript("OnLeave", function(self) self.halo:SetAlpha(0.45); GameTooltip:Hide() end)
        dot:SetScript("OnClick", function()
            local d = defFn()
            if d == nil then return end
            if isColor and type(d) == "table" then ns.Safe(set, d[1], d[2], d[3], d[4] or 1, d.m)
            elseif type(d) ~= "table" then ns.Safe(set, d) end
            form:Refresh()
        end)
        dot:Hide()
        row.dot = dot
        function row.UpdateDot()
            local ok, def = pcall(isDefault, row)
            dot:SetShown(ok and not def)
        end
        row.UpdateDot()
        return function(...)
            ns.Safe(set, ...)
            row.UpdateDot()
        end
    end

    local function newRow(label, opts)
        local row = CreateFrame("Frame", nil, body)
        row:SetHeight(opts.height or ROW_H)
        row:SetFrameLevel(body:GetFrameLevel() + 3)
        row.opts = opts
        row.labelText = label   -- as given (searches and jumps compare it); shown in Title Case
        row.hover = UI.Fill(row, "hover", "BACKGROUND")
        row.hover:SetPoint("TOPLEFT", 1, 0); row.hover:SetPoint("BOTTOMRIGHT", -1, 0)
        row.hover:Hide()
        row:SetScript("OnEnter", function(self) self.hover:Show() end)
        row:SetScript("OnLeave", function(self) self.hover:Hide() end)
        if label then
            row.label = UI.Text(row, 12, "text", nil, nil, true)
            row.label:SetPoint("LEFT", 18, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -(opts.labelRight or (CONTROL_W + 32)), 0)
            -- long labels take a second line instead of being cut
            row.label:SetWordWrap(true)
            if row.label.SetMaxLines then row.label:SetMaxLines(2) end
            label = UI.TitleCase(label)
            row.label:SetText(label)
        end
        -- narrow forms (side panels): when the label would get too little room
        -- next to a wide control, the label goes on top and the control below
        function row.Fit(self, rw)
            local c = self.control
            if not self.label or not c or c == self or type(c) ~= "table" or not c.GetWidth or self.opts.labelWidth then return end
            local right = self.opts.labelRight or (CONTROL_W + 32)
            local stacked = right > 90 and (rw - 20 - right) < 120
            local base = math.floor((self.opts.height or ROW_H) * UI.FontGrow() + 0.5)
            self.label:ClearAllPoints()
            c:ClearAllPoints()
            if stacked then
                self:SetHeight(base + 24)
                self.label:SetPoint("TOPLEFT", self.labelLeft or 18, -8)
                self.label:SetPoint("RIGHT", self, "RIGHT", -18, 0)
                c:SetPoint("BOTTOMRIGHT", -18, 7)
            else
                self.label:SetPoint("LEFT", self.labelLeft or 18, 0)
                self.label:SetPoint("RIGHT", self, "RIGHT", -right, 0)
                c:SetPoint("RIGHT", -18, 0)
                -- a label on two lines (long, or big text) gets the room it needs
                local lh = self.label:GetStringHeight() or 0
                self:SetHeight(math.max(base, math.ceil(lh) + 14))
                -- a name with a line below it (row.sub): both as one block, centred
                if self.sub then
                    local h = self:GetHeight()
                    local nh = math.ceil(self.label:GetStringHeight() or 14)
                    local sh = math.ceil(self.sub:GetStringHeight() or 12)
                    local top = math.floor((h - nh - 3 - sh) / 2 + 0.5)
                    self.label:ClearAllPoints()
                    self.label:SetPoint("TOPLEFT", self.labelLeft or 18, -top)
                    self.label:SetPoint("RIGHT", self, "RIGHT", -right, 0)
                    self.sub:ClearAllPoints()
                    self.sub:SetPoint("TOPLEFT", self.label, "BOTTOMLEFT", 0, -3)
                    self.sub:SetPoint("RIGHT", self, "RIGHT", -right, 0)
                end
            end
            self.stacked = stacked
        end
        row:EnableMouse(true)
        if opts.tip then
            row:SetScript("OnEnter", function(self) self.hover:Show(); UI.Tooltip(self, label, { opts.tip }) end)
            row:SetScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
        end
        return row
    end

    function form:Section(title, opts)
        opts = opts or {}
        local section = { rows = {}, collapsed = opts.collapsed or false, wide = opts.wide, grid = opts.grid, pair = opts.pair,
            show = opts.show, title = title or "", locked = opts.locked, lockTip = opts.lockTip, bare = opts.bare,
            gridMin = opts.gridMin, summary = opts.summary, foldSet = opts.collapsed ~= nil or opts.open ~= nil }
        if opts.open then section.collapsed = false end
        -- the card: title, summary and chevron in its head, the rows below a hairline
        section.card = CreateFrame("Frame", nil, body)
        section.card:SetFrameLevel(body:GetFrameLevel() + 1)
        UI.Round(section.card, 3)
        if section.bare then
            -- opts.bare: no box (cards that stand on the page, as the "Parts" of Blessings)
            section.card:SetBackdropColor(0, 0, 0, 0)
            section.card:SetBackdropBorderColor(0, 0, 0, 0)
        else
            UI.Skin(section.card, "panel", "borderDim")
        end
        section.card.stripes, section.card.vlines = {}, {}
        local head = CreateFrame("Button", nil, body)
        head:SetFrameLevel(body:GetFrameLevel() + 3)
        head:SetHeight(FOLD_H)
        -- heading: the title, what is set (muted, right), the chevron
        head.text = UI.Text(head, 13, "text", nil, nil, true)
        head.text:SetPoint("LEFT", 18, 0)
        head.text:SetText((title or "") .. (opts.hint and ("  " .. Theme.HexColor("muted", "(" .. opts.hint .. ")")) or ""))
        head.chevron = UI.Icon(head, "chevron-down", 12, "muted")
        head.chevron:SetPoint("RIGHT", -16, 0)
        -- read-only card (opts.locked): a small lock left of the chevron
        head.lock = UI.Icon(head, "lock", 11, "muted")
        head.lock:SetPoint("RIGHT", head.chevron, "LEFT", -8, 0)
        head.lock:Hide()
        head.sum = UI.Text(head, 11, "muted", "RIGHT")
        head.sum:SetWordWrap(false)
        head.sum:SetPoint("RIGHT", head.chevron, "LEFT", -12, 0)
        head.sum:SetPoint("LEFT", head.text, "RIGHT", 16, 0)
        UI.FullTextOnHover(head.sum, head)
        head.line = UI.Fill(head, "borderDim", "ARTWORK")
        head.line:SetPoint("BOTTOMLEFT", 1, 0); head.line:SetPoint("BOTTOMRIGHT", -1, 0)
        UI.Hair(head.line)
        head:SetScript("OnEnter", function(self) self.chevron:SetVertexColor(Theme.Color("text")) end)
        head:SetScript("OnLeave", function(self) self.chevron:SetVertexColor(Theme.Color("muted")) end)
        head:SetScript("OnClick", function()
            section.collapsed = not section.collapsed
            Theme.SetIcon(head.chevron, section.collapsed and "chevron-right" or "chevron-down")
            form:Layout()
        end)
        section.head = head
        self.sections[#self.sections + 1] = section

        local function add(row, control, opts2)
            row.control = control
            row.col = opts2.col or 1
            -- right to left after the control: "⋮" (further options of this row),
            -- then the row's colour (opts.swatch = { get, set, alpha = bool,
            -- plain = bool (own colour only) }) – the colour sits in the row it belongs to
            local leftOf = control
            if opts2.more and control and control ~= row then
                local right = (opts2.labelRight or (CONTROL_W + 32)) + 22
                opts2.labelRight = right
                if row.label then row.label:SetPoint("RIGHT", row, "RIGHT", -right, 0) end
                row.more = UI.MoreButton(row, function(btn)
                    UI.Popover(btn, opts2.moreTitle or row.labelText or "", opts2.more, function() form:Refresh() end)
                end, opts2.moreTip)
                row.more:SetPoint("RIGHT", control, "LEFT", -6, 0)
                leftOf = row.more
                -- the search finds the options inside the popover too
                local labels = UI.PopoverLabels(opts2.more)
                if labels ~= "" then row.searchText = ((row.searchText or "") .. " " .. labels) end
            end
            local sw = opts2.swatch
            if sw and control and control ~= row then
                local function sset(...) ns.Safe(sw[2], ...); form:Refresh() end
                local c = sw.plain and UI.ColorSwatch(row, nil, sw[1], sset, sw.alpha) or UI.ColorChoice(row, sw[1], sset, sw.alpha)
                c:SetPoint("RIGHT", leftOf, "LEFT", -8, 0)
                local right = (opts2.labelRight or (CONTROL_W + 32)) + (c:GetWidth() or 24) + 10
                opts2.labelRight = right
                if row.label then row.label:SetPoint("RIGHT", row, "RIGHT", -right, 0) end
                row.swatch = c
                local inner = control.Refresh
                if type(control) == "table" then
                    control.Refresh = function(self, ...)
                        if inner then inner(self, ...) end
                        c:Refresh()
                    end
                end
            end
            -- a small live picture of the setting (opts.thumb = fn(holder), e.g. an icon with the chosen glow)
            if opts2.thumb and control and control ~= row then
                local th = CreateFrame("Frame", nil, row)
                th:SetSize(26, 26)
                th:SetPoint("RIGHT", row.swatch or leftOf, "LEFT", -10, 0)
                local right = (opts2.labelRight or (CONTROL_W + 32)) + 36
                opts2.labelRight = right
                if row.label then row.label:SetPoint("RIGHT", row, "RIGHT", -right, 0) end
                row.thumb = th
                ns.Safe(opts2.thumb, th)
                local inner2 = control.Refresh
                if type(control) == "table" then
                    control.Refresh = function(self, ...)
                        if inner2 then inner2(self, ...) end
                        ns.Safe(opts2.thumb, th)
                    end
                end
            end
            section.rows[#section.rows + 1] = row
            return control, row
        end

        function section:Toggle(label, get, set, o)
            o = o or {}
            -- the switch is 40 px wide: the label may use the rest of the row
            o.labelRight = o.labelRight or 76
            local row = newRow(label, o)
            set = watch(row, get, set, o)
            local t = UI.Toggle(row, get, function(v) ns.Safe(set, v); form:Refresh() end)
            t:SetPoint("RIGHT", -18, 0)
            row:EnableMouse(true)
            row:SetScript("OnMouseUp", function() t:Click() end)
            -- summary: the label of a switch that is on (not the module's own "On")
            row.sumFn = function()
                if label == (ns.L.QOL_ON or "On") then return nil end
                local ok, v = pcall(get)
                if ok and v then return lowFirst(label) end
            end
            return add(row, t, o)
        end
        function section:Slider(label, minV, maxV, step, get, set, o)
            o = o or {}
            local row = newRow(label, o)
            set = watch(row, get, set, o)
            -- 141 track, 10 gap, 34 number box (176 / 42 px in the mockup)
            o.labelRight = o.labelRight or (SLIDER_W + 32)
            local s = UI.Slider(row, nil, minV, maxV, step, get, set, o.fmt)
            s.defer = o.defer
            s:SetWidth(SLIDER_W)
            s:SetPoint("RIGHT", -18, 0)
            row.sumFn = function()
                local ok, v = pcall(get)
                if not ok or type(v) ~= "number" then return nil end
                local txt = o.fmt and ns.Try(o.fmt, v) or (math.floor(v) == v and tostring(v) or ("%.1f"):format(v))
                return lowFirst(label) .. " " .. tostring(txt or "")
            end
            return add(row, s, o)
        end
        -- any control: make(row, changed) -> frame (it keeps its own width;
        -- changed() refreshes the form); o.width: the room it takes
        function section:Control(label, make, o)
            o = o or {}
            o.labelRight = o.labelRight or ((o.width or CONTROL_W) + 32)
            local row = newRow(label, o)
            local c = make(row, function() form:Refresh() end)
            c:SetPoint("RIGHT", -18, 0)
            return add(row, c, o)
        end
        function section:Dropdown(label, items, get, set, o)
            o = o or {}
            local row = newRow(label, o)
            set = watch(row, get, set, o)
            local d = UI.Dropdown(row, o.width or CONTROL_W, items, get, function(v) ns.Safe(set, v); form:Refresh() end)
            d:SetPoint("RIGHT", -18, 0)
            row.sumFn = function() local t = d.label and d.label:GetText(); if t and t ~= "" then return lowFirst(t) end end
            return add(row, d, o)
        end
        -- several choices in one dropdown (check boxes; it stays open while ticking):
        -- items = { { value, text }, ... }, get(value) -> bool, set(value, on)
        function section:Multi(label, items, get, set, o)
            o = o or {}
            local row = newRow(label, o)
            local list = function() return type(items) == "function" and items() or items end
            local d = UI.Dropdown(row, o.width or CONTROL_W, list, function() return nil end, function() end)
            d:SetPoint("RIGHT", -18, 0)
            function d:Refresh()
                local names = {}
                for _, it in ipairs(list()) do if get(it.value) then names[#names + 1] = it.text end end
                self.label:SetText(#names == 0 and (o.none or "–") or table.concat(names, ", "))
            end
            local function open(self)
                local entries = {}
                for _, it in ipairs(list()) do entries[#entries + 1] = { value = it.value, text = it.text, checked = get(it.value) and true or false } end
                UI.OpenMenu(self, entries, function(value)
                    ns.Safe(set, value, not get(value))
                    self:Refresh()
                    form:Refresh()
                    open(self)   -- stays open for the next tick
                end, self.menuWidth)
            end
            d:SetScript("OnClick", open)
            d:Refresh()
            row.sumFn = function() local t = d.label and d.label:GetText(); if t and t ~= "" and t ~= "–" then return t end end
            return add(row, d, o)
        end
        function section:Segment(label, options, get, set, o)
            o = o or {}
            o.labelRight = (o.width or 280) + 24
            local row = newRow(label, o)
            set = watch(row, get, set, o)
            local sgm = UI.Segmented(row, o.width or 280, options, get, function(v) ns.Safe(set, v); form:Refresh() end)
            sgm:SetPoint("RIGHT", -18, 0)
            row.sumFn = function()
                local ok, v = pcall(get)
                if not ok then return nil end
                for _, opt in ipairs(options) do if opt.value == v then return lowFirst(opt.text) end end
            end
            return add(row, sgm, o)
        end
        function section:Color(label, get, set, o)
            o = o or {}
            o.labelRight = 110
            local row = newRow(label, o)
            set = watch(row, get, set, o, true)
            -- accent / class / own colour (o.plain: only the own colour)
            local c = o.plain and UI.ColorSwatch(row, nil, get, set, o.alpha) or UI.ColorChoice(row, get, set, o.alpha)
            c:SetPoint("RIGHT", -18, 0)
            return add(row, c, o)
        end
        function section:Edit(label, get, set, o)
            o = o or {}
            local row = newRow(label, o)
            local e = UI.EditBox(row, o.width or CONTROL_W, 28, o.placeholder)
            e:SetPoint("RIGHT", -18, 0)
            local function commit(self)
                local text = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                ns.Safe(set, text)
            end
            e.onEnter, e.onCommit = commit, commit
            -- o.live: every typed character goes to set (search fields)
            if o.live then e.onChange = function(self, text, user) if user then ns.Safe(set, text or "") end end end
            e.Refresh = function(self) if not self:HasFocus() then self:SetText(get() or "") end end
            return add(row, e, o)
        end
        -- read-only value: label left, text right (clipped); o.tipFn = dynamic tooltip lines
        function section:Info(label, valueFn, o)
            o = o or {}
            local row = newRow(label, o)
            local lw = o.labelWidth or 130
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", 16, 0)
            row.label:SetWidth(lw)
            row.label:SetTextColor(Theme.Color("textDim"))
            local value = UI.Text(row, 12, "text", "RIGHT")
            value:SetPoint("LEFT", row, "LEFT", 16 + lw + 10, 0)
            value:SetPoint("RIGHT", -14, 0)
            row.value = value
            if o.tipFn then
                row:SetScript("OnEnter", function(self)
                    self.hover:Show()
                    local lines = {}
                    for line in tostring(o.tipFn() or ""):gmatch("[^\n]+") do lines[#lines + 1] = line end
                    UI.Tooltip(self, label, lines)
                end)
                row:SetScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
            end
            local control = { Refresh = function() value:SetText(ns.Try(valueFn) or "") end }
            add(row, control, o)
            control.Refresh()
            return value, row
        end
        function section:Buttons(list, o)
            o = o or {}
            o.col = o.col or 0
            local row = CreateFrame("Frame", nil, body)
            row:SetFrameLevel(body:GetFrameLevel() + 3)
            row:SetHeight(44)
            row.opts = o
            row.buttons = {}
            for _, def in ipairs(list) do
                local b = UI.Button(row, def[1], def.width or 140, 28, def[2], def.icon)
                b.searchLabel = def[1]
                if def.tip then b.tip = { def.tip } end
                row.buttons[#row.buttons + 1] = b
            end
            -- buttons wrap into more lines when the card is narrow
            function row:Flow(width)
                local x, y = 14, 8
                for _, b in ipairs(self.buttons) do
                    local w = b:GetWidth()
                    if x > 14 and x + w > width - 14 then x, y = 14, y + 34 end
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", x, -y)
                    x = x + w + 8
                end
                self:SetHeight(y + 36)
            end
            return add(row, nil, o)
        end
        function section:Note(text, o)
            o = o or {}
            o.col = o.col or 0
            local row = CreateFrame("Frame", nil, body)
            row:SetFrameLevel(body:GetFrameLevel() + 3)
            row.opts = o
            row.text = UI.Text(row, 11, "muted")
            row.text:SetPoint("TOPLEFT", 14, -8)
            row.text:SetPoint("TOPRIGHT", -14, -8)
            row.text:SetWordWrap(true)
            row.text:SetJustifyV("TOP")
            row.text:SetText(text)
            row.noteText = text
            row:SetHeight((o.height or 20) + 12)
            return add(row, nil, o)
        end
        -- any frame; it is sized to the column width
        function section:Custom(frame, height, o)
            o = o or {}
            frame:SetParent(body)
            frame:SetFrameLevel(body:GetFrameLevel() + 3)
            local row = frame
            row.opts = o
            row:SetHeight(height)
            row.custom = true
            o.col = 0
            section.wide = true
            return add(row, nil, o)
        end
        return section
    end

    -- Read-only rows: Section(title, { locked = fn, lockTip = text }) or a row's
    -- opts.locked / opts.lockTip. A locked row is dimmed and covered by a shield
    -- that explains who may change it (never a silent, dead control).
    local function applyLocks(section, rows)
        local sectionLocked = section.locked and section.locked() or false
        if section.head.lock then section.head.lock:SetShown(sectionLocked) end
        for _, row in ipairs(rows) do
            local o = row.opts or {}
            local locked = sectionLocked and not o.unlocked or (o.locked and o.locked()) or false
            if locked and not row.shield then
                local shield = CreateFrame("Button", nil, row)
                shield:SetAllPoints()
                shield:SetFrameLevel(row:GetFrameLevel() + 20)
                shield:SetScript("OnEnter", function(self)
                    if row.hover then row.hover:Show() end
                    UI.Tooltip(self, row.labelText or row.searchTitle or section.title, { self.tipText })
                end)
                shield:SetScript("OnLeave", function() if row.hover then row.hover:Hide() end; GameTooltip:Hide() end)
                row.shield = shield
            end
            if row.shield then
                row.shield.tipText = o.lockTip or section.lockTip or ns.L.LOCKED_TIP
                row.shield:SetShown(locked)
            end
            local target = (row.control and row.control ~= row) and row.control or nil
            if target and target.SetAlpha then target:SetAlpha(locked and 0.4 or 1)
            elseif row.custom or row.buttons then
                for _, b in ipairs(row.buttons or {}) do b:SetAlpha(locked and 0.4 or 1) end
                if row.custom then row:SetAlpha(locked and 0.55 or 1) end
            end
        end
    end

    -- pooled textures of a block: stripes (every second line) and column lines
    local function blockFill(card, pool, n)
        local t = card[pool][n]
        if not t then
            t = card:CreateTexture(nil, pool == "stripes" and "BORDER" or "ARTWORK")
            t:SetTexture(WHITE)
            if pool == "vlines" then t:SetVertexColor(0.078, 0.075, 0.075, 1) end
            card[pool][n] = t
        end
        return t
    end

    -- a row takes a whole line when it says so (col = 0), is custom content or
    -- its control does not fit into half a line next to a label
    local function fullLine(row, half)
        local col = row.opts.col or 1
        if col == 0 or row.custom or row.buttons or row.noteText then return true end
        local c = row.control
        local cw = (c and c ~= row and c.GetWidth and c:GetWidth()) or 0
        return cw + 140 > half
    end

    -- what a card says in its head: opts.summary(), or the values of its rows
    local function summaryOf(section)
        if section.summary then
            local t = ns.Try(section.summary)
            return t and tostring(t) or ""
        end
        local parts = {}
        for _, row in ipairs(section.rows) do
            if row.sumFn and not (row.opts.show and not row.opts.show()) then
                local ok, t = pcall(row.sumFn)
                if ok and t and t ~= "" then parts[#parts + 1] = t end
                if #parts >= 6 then break end
            end
        end
        return table.concat(parts, " · ")
    end

    -- the first card that says something (an overview's status line)
    function form.FirstSummary()
        for _, section in ipairs(form.sections) do
            if not (section.show and not section.show()) then
                local t = summaryOf(section)
                if t ~= "" then return t end
            end
        end
        return ""
    end

    -- one card at x0 / top, w wide: its head, then its rows; returns where it ends
    local function layoutSection(section, visibleRows, x0, top, w, inColumn)
        local card = section.card
        local head = section.head
        local hasHead = (section.title or "") ~= ""
        local headH = hasHead and math.floor(FOLD_H * math.min(1.25, UI.FontGrow()) + 0.5) or 0
        head:SetHeight(math.max(1, headH))
        head:SetShown(hasHead)
        local blockTop = top + headH
        local inner = 0
        -- two columns of rows when the card is wide enough
        -- (a card in one of two columns: one setting per line)
        local gridded = not inColumn and w >= (section.gridMin or GRID_MIN)
        local half = math.floor(w / 2)
        local line, nStripe, nV = 0, 0, 0
        local function placeLine(h, split, plain)
            line = line + 1
            -- a hairline between the lines (none above the first)
            nStripe = nStripe + 1
            local s = blockFill(card, "stripes", nStripe)
            s:SetVertexColor(0.137, 0.122, 0.125, 1)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -(headH + inner))
            s:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -(headH + inner))
            s:SetHeight(1)
            s:SetShown(line > 1 and not section.bare and not plain)
            if split then
                nV = nV + 1
                local v = blockFill(card, "vlines", nV)
                v:ClearAllPoints()
                v:SetPoint("TOPLEFT", card, "TOPLEFT", half, -(headH + inner))
                v:SetSize(1, math.max(1, h))
                v:Show()
            end
            inner = inner + h
        end
        local function put(r, x, rw)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", body, "TOPLEFT", x0 + x, -(blockTop + inner))
            r.layoutY = blockTop + inner
            r:SetWidth(rw)
            if r.Fit then r:Fit(rw) end
            -- notes wrap: as tall as their text (big text, narrow window)
            if r.noteText and r.text then
                local o = r.opts or {}
                local th = r.text:GetStringHeight() or 0
                r:SetHeight(math.max((o.height or 20) + 12, math.ceil(th) + 12))
            end
        end
        local i = 1
        while i <= #visibleRows do
            local row = visibleRows[i]
            local nextRow = visibleRows[i + 1]
            if gridded and not fullLine(row, half) then
                -- left half, and the next row on the right when it fits there
                put(row, 0, half)
                local h = row:GetHeight()
                if nextRow and not fullLine(nextRow, half) then
                    put(nextRow, half + 1, w - half - 1)
                    h = math.max(h, nextRow:GetHeight())
                    i = i + 2
                else
                    i = i + 1
                end
                placeLine(h, true)
            else
                if row.Flow then row:Flow(w) end
                put(row, 0, w)
                placeLine(row:GetHeight(), false, row.opts and row.opts.plain)
                i = i + 1
            end
        end
        for k = nStripe + 1, #card.stripes do card.stripes[k]:Hide() end
        for k = nV + 1, #card.vlines do card.vlines[k]:Hide() end
        -- a little room under the last line
        local pad = inner > 0 and 4 or 0
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", body, "TOPLEFT", x0, -top)
        card:SetSize(w, math.max(1, headH + inner + pad))
        card:SetShown(headH + inner > 0)
        section.layoutY = top
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", body, "TOPLEFT", x0, -top)
        head:SetWidth(w)
        head.line:SetShown(inner > 0)
        Theme.SetIcon(head.chevron, section.collapsed and "chevron-right" or "chevron-down")
        -- the summary: what is set, so a closed card says it without opening
        head.sum:SetText(summaryOf(section))
        -- (too long for the room: from its start, cut at the end)
        local sw = (head.sum.GetUnboundedStringWidth and head.sum:GetUnboundedStringWidth()) or head.sum:GetStringWidth() or 0
        head.sum:SetJustifyH(sw > (head.sum:GetWidth() or 0) and "LEFT" or "RIGHT")
        -- very long titles are clipped before the chevron
        local ht = head.text
        local tw = (ht.GetUnboundedStringWidth and ht:GetUnboundedStringWidth()) or ht:GetStringWidth() or 0
        if tw > w - 80 then ht:SetWidth(math.max(40, w - 80)); ht.clipped = true
        elseif ht.clipped then ht:SetWidth(tw + 2); ht.clipped = nil end
        return top + headH + inner + pad
    end

    function form:Layout()
        if self.areaBar then self:PaintAreas() end
        local width = body:GetWidth() or 1000
        if width < 2 then width = 1000 end
        local cols = width >= COLS_MIN and not self.oneColumn
        -- wide forms: the first two cards open, the rest closed (they say what is set);
        -- decided once, a card keeps what the user did with it
        if cols and not self.foldsDecided then
            self.foldsDecided = true
            local n = 0
            for _, section in ipairs(self.sections) do
                if not section.foldSet and (section.title or "") ~= "" and not section.wide then
                    n = n + 1
                    if n > (self.openCards or 2) then section.collapsed = true end
                end
            end
        end
        local gap = cols and COL_GAP or CARD_GAP
        local colW = math.floor((width - COL_GAP) / 2)
        local colY = { 0, 0 }
        local y = 0
        -- two cards side by side (opts.pair on both: the first left, the next right)
        local pairBottom, pairTop, pairLeft
        -- first: which rows and cards show (a card alone between wide ones takes the whole width)
        local vis = {}
        for si, section in ipairs(self.sections) do
            -- rows that are shown, stacked inside the card
            local visibleRows = {}
            local filtering = self.query ~= nil
            for _, row in ipairs(section.rows) do
                local visible = (filtering or areaOn() or not section.collapsed) and (not row.opts.show or row.opts.show()) and not row.filteredOut
                    and inArea(section, row)
                row:SetShown(visible)
                if visible then visibleRows[#visibleRows + 1] = row end
            end
            applyLocks(section, visibleRows)
            -- a search hides cards without a match; opts.show hides a whole card
            local skip = (filtering and #visibleRows == 0) or (section.show and not section.show()) or (areaOn() and #visibleRows == 0)
            if skip then for _, row in ipairs(section.rows) do row:Hide() end end
            section.card:SetShown(not skip)
            section.head:SetShown(not skip)
            if skip then section.skipped = true else section.skipped = nil end
            vis[si] = visibleRows
        end
        local function lone(si)
            local function wideOrNone(k)
                while self.sections[k] and self.sections[k].skipped do k = k + (k < si and -1 or 1) end
                local o = self.sections[k]
                return o == nil or o.wide
            end
            return wideOrNone(si - 1) and wideOrNone(si + 1)
        end
        for si, section in ipairs(self.sections) do
            local visibleRows = vis[si]
            if not section.skipped then
                if cols then
                    if section.wide or lone(si) then
                        -- a list or a wide block: the whole width, below both columns
                        local top = math.max(colY[1], colY[2])
                        local bottom = layoutSection(section, visibleRows, 0, top, width)
                        colY[1], colY[2] = bottom + gap, bottom + gap
                    else
                        -- into the shorter column
                        local c = (colY[2] < colY[1]) and 2 or 1
                        local x0 = c == 1 and 0 or colW + COL_GAP
                        local w = c == 1 and colW or (width - x0)
                        local bottom = layoutSection(section, visibleRows, x0, colY[c], w, true)
                        colY[c] = bottom + gap
                    end
                    y = math.max(colY[1], colY[2])
                else
                    local w, top, x0 = width, y, 0
                    if section.pair and width >= 600 then
                        if pairLeft then
                            -- the right one of a pair: next to the left one
                            top, x0 = pairTop, math.floor((width - CARD_GAP) / 2) + CARD_GAP
                            w = width - x0
                        else
                            local nxt
                            for k = si + 1, #self.sections do
                                local o = self.sections[k]
                                if not (o.show and not o.show()) then nxt = o; break end
                            end
                            if nxt and nxt.pair then
                                pairLeft, pairTop = true, y
                                w = math.floor((width - CARD_GAP) / 2)
                            end
                        end
                    end
                    y = layoutSection(section, visibleRows, x0, top, w) + gap
                    if x0 > 0 then
                        -- right one done: below the taller of the two
                        y = math.max(y, pairBottom or y)
                        pairLeft, pairTop, pairBottom = nil, nil, nil
                    elseif pairLeft then
                        pairBottom = y
                    end
                end
            end
        end
        local shown = false
        for _, section in ipairs(self.sections) do if not section.skipped then shown = true end end
        if self.query and not shown then
            if not self.empty then
                self.empty = UI.Empty(body, 420)
                self.empty:SetPoint("TOP", 0, -40)
            end
            UI.EmptySearch(self.empty, self.queryText)
            self.empty:Show()
        elseif self.empty then
            self.empty:Hide()
        end
        body:SetHeight(math.max(1, y - gap + 8))
        scroll.UpdateBar()
    end

    -- text a row is found by: its label, tooltip, note text or button texts
    function form.RowText(row)
        local parts = { row.searchText or "" }
        if row.label then parts[#parts + 1] = row.label:GetText() or "" end
        if row.text and row.text.GetText then parts[#parts + 1] = row.text:GetText() or "" end
        if row.opts and type(row.opts.tip) == "string" then parts[#parts + 1] = row.opts.tip end
        for _, b in ipairs(row.buttons or {}) do parts[#parts + 1] = b.searchLabel or "" end
        return table.concat(parts, " ")
    end

    -- "jump to": the row (or card) with this label – card opened, scrolled into view, flashed
    function form:JumpTo(label)
        if not label then return false end
        -- (case does not count: labels are shown in Title Case, the search may hold either)
        local want = label:lower()
        local function same(x) return type(x) == "string" and x:lower() == want end
        local hit, hitSection
        for _, section in ipairs(self.sections) do
            if same(section.title) then hit, hitSection = section.card, section end
            for _, row in ipairs(section.rows) do
                local match = same(row.labelText) or same(row.searchTitle)
                for _, b in ipairs(row.buttons or {}) do if same(b.searchLabel) then match = true end end
                if match and not hit then hit, hitSection = row, section end
            end
            if hit then break end
        end
        if not hit then return false end
        if hitSection.collapsed then
            hitSection.collapsed = false
            Theme.SetIcon(hitSection.head.chevron, "chevron-down")
        end
        self:Layout()
        local y = (hit == hitSection.card) and (hitSection.layoutY or 0) or (hit.layoutY or 0)
        local max = math.max(0, (body:GetHeight() or 0) - (scroll:GetHeight() or 0))
        scroll:SetVerticalScroll(math.max(0, math.min(max, y - 60)))
        scroll.UpdateBar()
        if not hit.flash then
            hit.flash = CreateFrame("Frame", nil, hit, "BackdropTemplate")
            hit.flash:SetPoint("TOPLEFT", 2, 0); hit.flash:SetPoint("BOTTOMRIGHT", -2, 0)
            hit.flash:SetFrameLevel(hit:GetFrameLevel() + 6)
            UI.Skin(hit.flash, "selected", "accent")
            hit.flash:SetBackdropColor(Theme.Color("accent"))
            local r, g, b = Theme.Color("accent")
            hit.flash:SetBackdropColor(r, g, b, 0.14)
            hit.flash:Hide()
        end
        UI.Flash(hit.flash, true)
        local pin = UI.Pin(hit)
        pin:Hide()
        local token = {}
        self.markToken = token
        ns.After(UI.FLASH_TIME, function()
            if self.markToken ~= token then return end
            pin:Show()
        end)
        if ns.Window.SetMark then
            ns.Window.SetMark(function()
                self.markToken = nil
                pin:Hide()
                if hit.flash.flashAnim then hit.flash.flashAnim:Stop() end
                hit.flash:Hide()
            end)
        end
        return true
    end

    -- Enter in the page search: the first visible match flashes
    function form:JumpFirst()
        local f = self.firstHit
        if not f then return false end
        if f.card then return self:JumpTo(f.title) end
        return self:JumpTo(f.labelText or f.searchTitle or (f.buttons and f.buttons[1] and f.buttons[1].searchLabel))
    end

    -- page search: nothing is hidden – matching rows (and card titles) are marked,
    -- cards with a match open, the view scrolls to the first match. Returns the number of hits.
    -- the tab row: form:Areas(parent, { "label", ... }) after the cards exist;
    -- labels name the rows of "Simple" (no labels: no Simple tab, "All" first)
    function form:Areas(parent, simpleLabels, below)
        local set, n = {}, 0
        for _, label in ipairs(simpleLabels or {}) do
            if type(label) == "string" then set[label:lower()] = true; n = n + 1 end
        end
        self.simple = n > 0 and set or nil
        local bar = CreateFrame("Frame", nil, parent)
        bar:SetHeight(26)
        bar.buttons = {}
        self.areaBar = bar
        -- a sticky preview band (UI.StickyPreview) counts as "below" too
        self:PlaceAreas(below or self.sticky)
        local function make(key, title)
            local b = CreateFrame("Button", nil, bar)
            b.key = key
            b.text = UI.Text(b, 12, "muted")
            b.text:SetPoint("CENTER", 0, 1)
            b.text:SetText(title)
            b.line = UI.Fill(b, "accent", "ARTWORK")
            b.line:SetPoint("BOTTOMLEFT", 4, 0); b.line:SetPoint("BOTTOMRIGHT", -4, 0); b.line:SetHeight(2)
            b:SetSize(math.ceil(b.text:GetStringWidth() or 40) + 20, 22)
            b:SetScript("OnClick", function()
                form.area = b.key ~= "all" and b.key or nil
                if form.scroll then form.scroll:SetVerticalScroll(0) end
                form:Layout()
            end)
            b:SetScript("OnEnter", function(self) self.text:SetTextColor(Theme.Color("text")) end)
            b:SetScript("OnLeave", function() form:PaintAreas() end)
            bar.buttons[#bar.buttons + 1] = b
            return b
        end
        if self.simple then make("simple", ns.L.AREA_SIMPLE or "Simple") end
        make("all", ns.L.AREA_ALL or "All")
        for _, section in ipairs(self.sections) do
            if (section.title or "") ~= "" then make(section, section.title) end
        end
        -- what does not fit in the one row goes behind "More ▾" (the open one shows its name there)
        local more = CreateFrame("Button", nil, bar)
        more.text = UI.Text(more, 12, "muted")
        more.text:SetPoint("CENTER", 0, 1)
        more.line = UI.Fill(more, "accent", "ARTWORK")
        more.line:SetPoint("BOTTOMLEFT", 4, 0); more.line:SetPoint("BOTTOMRIGHT", -4, 0); more.line:SetHeight(2)
        more:SetHeight(22)
        more:SetScript("OnClick", function()
            local entries = {}
            for _, b in ipairs(bar.overflow or {}) do
                local on = b.key == form.area
                entries[#entries + 1] = { text = b.text:GetText(), checked = on, func = function() b:Click() end }
            end
            if #entries > 0 then UI.ContextMenu(entries) end
        end)
        more:SetScript("OnEnter", function(self) self.text:SetTextColor(Theme.Color("text")) end)
        more:SetScript("OnLeave", function() form:PaintAreas() end)
        more:Hide()
        bar.more = more
        self.area = self.simple and "simple" or nil
        bar:SetScript("OnSizeChanged", function() form:PaintAreas() end)
        self:PaintAreas()
        return bar
    end

    -- below: a band the cards sit under (the row goes between them)
    function form:PlaceAreas(below)
        local bar = self.areaBar
        if not bar then return end
        bar:ClearAllPoints()
        if below then
            bar:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 6, -8)
            bar:SetPoint("TOPRIGHT", below, "BOTTOMRIGHT", -6, -8)
        else
            bar:SetPoint("TOPLEFT", 6, 0)
            bar:SetPoint("TOPRIGHT", -14, 0)
        end
        bar.lastH = nil
        if bar.buttons[1] then self:PaintAreas() end
    end

    -- places the tabs in one row, marks the open one, moves the cards below the row;
    -- the ones that do not fit go into the "More ▾" menu at the end of the row
    function form:PaintAreas()
        local bar = self.areaBar
        if not bar then return end
        local width = math.max(200, bar:GetWidth() or 600)
        local vis, total = {}, 0
        for _, b in ipairs(bar.buttons) do
            local hidden = type(b.key) == "table" and b.key.show and not b.key.show()
            if hidden then b:Hide() else vis[#vis + 1] = b; total = total + b:GetWidth() + 2 end
        end
        local more = bar.more
        local overflow = {}
        local room = width
        if total - 2 > width and more then
            -- room for the menu button (its widest label: the open tab's name)
            local widest = 0
            for _, b in ipairs(vis) do widest = math.max(widest, b:GetWidth()) end
            room = width - math.max(80, widest + 22) - 4
        end
        local x, full = 0, false
        for i, b in ipairs(vis) do
            local w = b:GetWidth()
            -- (Simple and All always stay in the row; after the first that does not fit, all go to the menu)
            if full or (x + w > room and i > 2) then
                full = true
                overflow[#overflow + 1] = b
                b:Hide()
            else
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, 0)
                b:Show()
                x = x + w + 2
                local on = (b.key == "all" and self.area == nil) or b.key == self.area
                b.text:SetTextColor(Theme.Color(on and "text" or "muted"))
                b.line:SetShown(on)
            end
        end
        bar.overflow = overflow
        if more then
            more:SetShown(#overflow > 0)
            if #overflow > 0 then
                local open
                for _, b in ipairs(overflow) do if b.key == self.area then open = b end end
                local label = open and open.text:GetText() or (ns.L.AREA_MORE or "More") .. " (" .. #overflow .. ")"
                more.text:SetText(label .. "  " .. UI.Glyph("chevron-down", open and "text" or "muted", 10))
                more.text:SetTextColor(Theme.Color(open and "text" or "muted"))
                more.line:SetShown(open ~= nil)
                more:SetWidth(math.ceil(more.text:GetStringWidth() or 60) + 20)
                more:ClearAllPoints()
                more:SetPoint("TOPLEFT", x, 0)
            end
        end
        local h = 26
        if bar.lastH ~= h then
            bar.lastH = h
            bar:SetHeight(h)
            self.scroll:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", -6, -4)
        end
    end

    function form:Filter(query)
        local q = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local hq = q ~= "" and query or nil
        self.query = nil
        self.queryText = query
        local hits, first = 0, nil
        for _, section in ipairs(self.sections) do
            local title = section.title
            local whole = hq and ns.SearchMatch(section.title, q)
            section.head.text:SetText(hq and ns.Highlight(title, hq) or title)
            local any = whole
            for _, row in ipairs(section.rows) do
                row.filteredOut = nil
                local own = hq and ns.SearchMatch(form.RowText(row), q) or false
                local visible = not (row.opts.show and not row.opts.show())
                if own and visible then
                    hits = hits + 1
                    any = true
                    first = first or row
                end
                if row.label and row.labelText then local t = UI.TitleCase(row.labelText); row.label:SetText(hq and ns.Highlight(t, hq) or t) end
                if row.noteText then row.text:SetText(hq and ns.Highlight(row.noteText, hq) or row.noteText) end
                for _, b in ipairs(row.buttons or {}) do
                    if b.searchLabel then b:SetText(hq and ns.Highlight(b.searchLabel, hq) or b.searchLabel) end
                end
                if row.Highlight then ns.Safe(row.Highlight, row, hq) end
                if own and not row.hitBg then
                    row.hitBg = UI.Fill(row, "accent", "BACKGROUND")
                    row.hitBg:SetPoint("TOPLEFT", 4, -2); row.hitBg:SetPoint("BOTTOMRIGHT", -4, 2)
                    row.hitBg:SetAlpha(0.14)
                    row.hitBar = UI.Fill(row, "accent", "ARTWORK")
                    row.hitBar:SetPoint("TOPLEFT", 4, -2); row.hitBar:SetPoint("BOTTOMLEFT", 4, 2); row.hitBar:SetWidth(2)
                end
                if row.hitBg then row.hitBg:SetShown(own); row.hitBar:SetShown(own) end
            end
            if whole and not first then hits = hits + 1; first = section end
            -- a closed card with a match opens
            if hq and any and section.collapsed then
                section.collapsed = false
                Theme.SetIcon(section.head.chevron, "chevron-down")
            end
        end
        self.hits, self.firstHit = hits, first
        self:Layout()
        if first then
            local y = first.card and (first.layoutY or 0) or (first.layoutY or 0)
            local max = math.max(0, (body:GetHeight() or 0) - (scroll:GetHeight() or 0))
            scroll:SetVerticalScroll(math.max(0, math.min(max, y - 60)))
            scroll.UpdateBar()
        elseif not hq then
            scroll:SetVerticalScroll(0)
            scroll.UpdateBar()
        end
        return hits
    end

    scroll:HookScript("OnSizeChanged", function()
        local w = math.floor(body:GetWidth() or 0)
        if w ~= form.lastWidth then
            form.lastWidth = w
            ns.Debounce(tostring(form) .. "-layout", 0.05, function() form:Layout() end)
        end
    end)

    function form:Refresh()
        for _, section in ipairs(self.sections) do
            for _, row in ipairs(section.rows) do
                if row.control and row.control.Refresh then row.control:Refresh() end
                if row.UpdateDot then row.UpdateDot() end
            end
        end
        self:Layout()
    end

    -- timed while /lg perf records
    local rawLayout = form.Layout
    function form.Layout(self, ...)
        return ns.Prof.Run("layout", "settings form " .. tostring(self.page or "?"), rawLayout, self, ...)
    end
    return form
end

---------------------------------------------------------------------------
-- Context menu (right-click), opened at the cursor. Two levels.
--   UI.ContextMenu({
--     { title = "Name" },                                  -- header line
--     { text = "Award", func = fn, disabled = bool, checked = bool, color = role },
--     { divider = true },
--     { text = "Award for ...", submenu = { ... } },
--   })
---------------------------------------------------------------------------
local ctx = {}
local CTX_ROW = 22

local function ctxLevel(level)
    if ctx[level] then return ctx[level] end
    local m = UI.Panel(UIParent, "input", "border")
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetFrameLevel(10 + level * 10)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m.rows = {}
    m:Hide()
    ctx[level] = m
    if level == 1 then
        m.catcher = CreateFrame("Button", nil, UIParent)
        m.catcher:SetAllPoints(UIParent)
        m.catcher:SetFrameStrata("FULLSCREEN")
        m.catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        m.catcher:SetScript("OnClick", function() UI.CloseContextMenu() end)
        m.catcher:Hide()
    end
    return m
end

function UI.CloseContextMenu()
    for _, m in pairs(ctx) do m:Hide() end
    if ctx[1] and ctx[1].catcher then ctx[1].catcher:Hide() end
end

local function ctxRow(m, i)
    local b = m.rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, m)
    b:SetHeight(CTX_ROW)
    b.hl = UI.Fill(b, "selected", "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.check = UI.Icon(b, "badge-check", 12, "accent")
    b.check:SetPoint("LEFT", 8, 0)
    b.text = UI.Text(b, 12, "textDim")
    b.text:SetPoint("LEFT", 26, 0)
    b.text:SetPoint("RIGHT", -22, 0)
    b.arrow = UI.Icon(b, "chevron-right", 10, "muted")
    b.arrow:SetPoint("RIGHT", -8, 0)
    b.line = UI.Fill(b, "borderDim", "ARTWORK")
    UI.Hair(b.line)
    b.line:SetPoint("LEFT", 6, 0)
    b.line:SetPoint("RIGHT", -6, 0)
    m.rows[i] = b
    return b
end

local function openLevel(level, entries, anchor)
    local m = ctxLevel(level)
    for l = level + 1, #ctx do ctx[l]:Hide() end
    local y, width = -4, 160
    local i = 0
    for _, e in ipairs(entries) do
        i = i + 1
        local b = ctxRow(m, i)
        local h = e.divider and 7 or CTX_ROW
        b:SetHeight(h)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 1, y)
        b:SetPoint("TOPRIGHT", -1, y)
        y = y - h
        b.line:SetShown(e.divider == true)
        b.text:SetShown(not e.divider)
        b.check:SetShown(e.checked == true)
        b.arrow:SetShown(e.submenu ~= nil)
        b.hl:SetShown(not e.divider and not e.title and not e.disabled)
        if not e.divider then
            b.text:SetText(e.title or e.text or "")
            local role = e.title and "gold" or (e.disabled and "muted" or (e.color or "textDim"))
            b.text:SetTextColor(Theme.Color(role))
            b.text:SetPoint("LEFT", e.title and 10 or 26, 0)
            width = math.max(width, (b.text:GetStringWidth() or 0) + (e.title and 30 or 60))
        end
        b:SetScript("OnEnter", function(self)
            if e.submenu and not e.disabled then openLevel(level + 1, e.submenu, self)
            elseif ctx[level + 1] then for l = level + 1, #ctx do ctx[l]:Hide() end end
            if e.tip then UI.Tooltip(self, e.text, { e.tip }) end
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            if e.divider or e.title or e.disabled then return end
            if e.submenu then openLevel(level + 1, e.submenu, self); return end
            UI.CloseContextMenu()
            if e.func then ns.Safe(e.func) end
        end)
        b:Show()
    end
    for j = i + 1, #m.rows do m.rows[j]:Hide() end
    m:SetSize(math.min(320, width), -y + 4)
    m:ClearAllPoints()
    -- opens toward the side with room: left of the cursor / parent row near the
    -- right edge, upward near the bottom edge
    local mw, mh = UI.Extent(m, math.min(320, width), -y + 4)
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local l, r, t = UI.ScreenBox(anchor)
    if anchor and l then
        local left = r + 2 + mw > W and l - 2 - mw >= 0
        local up = t + 4 - mh < 0 and mh <= H
        local v = up and "BOTTOM" or "TOP"
        m:SetPoint(v .. (left and "RIGHT" or "LEFT"), anchor, v .. (left and "LEFT" or "RIGHT"), left and -2 or 2, up and -4 or 4)
    else
        local x, cy = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        local px, py = x / scale, cy / scale
        local left = px + 2 + mw > W and px - 2 - mw >= 0
        local up = py - 2 - mh < 0 and py + 2 + mh <= H
        m:SetPoint((up and "BOTTOM" or "TOP") .. (left and "RIGHT" or "LEFT"), UIParent, "BOTTOMLEFT",
            px + (left and -2 or 2), py + (up and 2 or -2))
    end
    m:Show()
    Motion.Unroll(m, -y + 4)
    return m
end

function UI.ContextMenu(entries)
    UI.CloseContextMenu()
    ctxLevel(1).catcher:Show()
    return openLevel(1, entries)
end

---------------------------------------------------------------------------
-- Motion preview (Appearance › Motion): a menu that unrolls, a bar that
-- glides, a number that counts and a small window that opens – played with
-- the chosen preset. It replays every few seconds only while it is on screen.
---------------------------------------------------------------------------
UI.MOTION_PREVIEW_H = 150
UI.MOTION_GRID_H = 244
local PREVIEW_LOOP = 3.2
-- grid = true: the cards of Appearance › Motion (the UI addon's look) – menu top
-- left, bar and numbers top right, two windows below
function UI.MotionPreview(parent, preset, grid)
    local L = ns.L
    local p = CreateFrame("Frame", nil, parent)
    p.preset = preset
    p.grid = grid
    p:SetHeight(grid and UI.MOTION_GRID_H or UI.MOTION_PREVIEW_H)
    p.cells = {}
    local function cell(title)
        local c = CreateFrame("Frame", nil, p)
        c.head = UI.Text(c, 11, "muted", nil, nil, true)
        c.head:SetPoint("TOPLEFT", 0, -10)
        c.head:SetText(ns.Upper(title))
        p.cells[#p.cells + 1] = c
        return c
    end

    -- menu: a dropdown box and its list unrolling below it
    local menuCell = cell(L.MOTION_PV_MENUS)
    local box = UI.Panel(menuCell, "input", "border")
    box:SetHeight(24)
    box:SetPoint("TOPLEFT", 0, -30)
    box:SetPoint("TOPRIGHT", -16, -30)
    box.text = UI.Text(box, 12, "text")
    box.text:SetPoint("LEFT", 8, 0)
    box.text:SetText(L.MOTION_PV_ITEM_LEVEL)
    box.arrow = UI.Icon(box, "chevron-down", 10, "textDim")
    box.arrow:SetPoint("RIGHT", -7, 0)
    local list = UI.Panel(menuCell, "input", "border")
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2)
    local LIST_H = 4 * 18 + 2
    list:SetHeight(LIST_H)
    for i, key in ipairs({ "MOTION_PV_QUALITY", "MOTION_PV_ITEM_LEVEL", "MOTION_PV_NAME", "MOTION_PV_TYPE" }) do
        local row = CreateFrame("Frame", nil, list)
        row:SetHeight(18)
        row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 18)
        row:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * 18)
        if i == 2 then
            local sel = UI.Fill(row, "selected", "BACKGROUND"); sel:SetAllPoints()
            local bar = UI.Fill(row, "accent", "ARTWORK"); bar:SetPoint("TOPLEFT"); bar:SetPoint("BOTTOMLEFT"); bar:SetWidth(2)
        end
        row.text = UI.Text(row, 11, i == 2 and "text" or "textDim")
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetText(L[key])
    end
    p.list = list

    -- bar: a name, the track with its fill and the percentage
    local barCell = cell(L.MOTION_PV_BAR)
    local name = UI.Text(barCell, 12, "text")
    name:SetPoint("TOPLEFT", 0, -32)
    name:SetText(L.MOTION_PV_DUMMY)
    local track = barCell:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(WHITE)
    track:SetVertexColor(0, 0, 0, 0.35)
    track:SetHeight(10)
    track:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
    track:SetPoint("RIGHT", barCell, "RIGHT", -16, 0)
    local fill = UI.Fill(barCell, grid and "bad" or "accent", "ARTWORK")
    fill:SetHeight(10)
    fill:SetPoint("TOPLEFT", track, "TOPLEFT")
    UI.Hair(fill, "v")
    local pct = Motion.CountingText(UI.Text(barCell, 12, "textDim", "CENTER", nil, true))
    pct:SetPoint("TOP", track, "BOTTOM", 0, -6)
    p.fill, p.track, p.pct = fill, track, pct

    -- counting number with a change next to it
    local numCell = cell(L.MOTION_PV_NUMBERS)
    local number = Motion.CountingText(UI.Text(numCell, 22, "text", nil, nil, true))
    number:SetPoint("TOPLEFT", 0, -34)
    local delta = UI.Text(numCell, 12, "bad", nil, nil, true)
    delta:SetPoint("LEFT", number, "RIGHT", 8, 0)
    if grid then
        local coin = numCell:CreateTexture(nil, "ARTWORK")
        coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        coin:SetSize(12, 12)
        coin:SetPoint("LEFT", number, "RIGHT", 6, 0)
        delta:ClearAllPoints()
        delta:SetPoint("LEFT", coin, "RIGHT", 6, 0)
    end
    p.number, p.delta = number, delta

    -- window: a small card with lines that fades in
    local winCell = cell(L.MOTION_PV_WINDOWS)
    local win = UI.Panel(winCell, "bg", "borderDim")
    win:SetPoint("TOPLEFT", 0, -30)
    win:SetSize(124, 84)
    for i = 1, 3 do
        local y = -14 - (i - 1) * 24
        local a = UI.Fill(win, "accent", "ARTWORK")
        a:SetHeight(2); a:SetWidth(i == 2 and 62 or 78)
        a:SetPoint("TOPLEFT", 12, y)
        local m = UI.Fill(win, "muted", "ARTWORK")
        m:SetHeight(2); m:SetWidth(i == 3 and 54 or 70)
        m:SetPoint("TOPLEFT", 20, y - 7)
    end
    p.win = win
    -- the cards show a second, bigger window next to the small one
    if grid then
        local big = UI.Panel(winCell, "bg", "borderDim")
        big:SetPoint("TOPLEFT", win, "TOPRIGHT", 8, 0)
        big:SetPoint("RIGHT", winCell, "RIGHT", -8, 0)
        big:SetHeight(84)
        local a = UI.Fill(big, "gold", "ARTWORK"); a:SetHeight(2); a:SetWidth(90); a:SetPoint("TOPLEFT", 10, -10)
        local b2 = UI.Fill(big, "accent", "ARTWORK"); b2:SetHeight(2); b2:SetPoint("TOPLEFT", 10, -22); b2:SetPoint("RIGHT", -12, 0)
        for i = 1, 4 do
            local m = UI.Fill(big, "muted", "ARTWORK"); m:SetHeight(2)
            m:SetPoint("TOPLEFT", 10, -22 - i * 12); m:SetPoint("RIGHT", -(12 + (i % 2) * 30), 0)
        end
        p.win2 = big
    end

    local function layout()
        local w = p:GetWidth() or 0
        if w <= 0 then return end
        if p.grid then
            -- menu | bar + numbers, windows below across the width
            local half = math.floor((w - 28) / 2)
            local mc, bc, nc, wc = p.cells[1], p.cells[2], p.cells[3], p.cells[4]
            mc:ClearAllPoints(); mc:SetPoint("TOPLEFT", p, "TOPLEFT", 14, 0); mc:SetSize(half, 118)
            bc:ClearAllPoints(); bc:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + half + 14, 0); bc:SetSize(half - 14, 70)
            nc:ClearAllPoints(); nc:SetPoint("TOPLEFT", bc, "BOTTOMLEFT", 0, 4); nc:SetSize(half - 14, 52)
            wc:ClearAllPoints(); wc:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -124); wc:SetSize(w - 28, 116)
            Motion.GlideWidth(fill, fill.lgFrac or 0.86, math.max(20, half - 14 - 16), 1)
            return
        end
        local cw = w / #p.cells
        for i, c in ipairs(p.cells) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (i - 1) * cw, 0)
            c:SetSize(math.max(60, cw - 14), UI.MOTION_PREVIEW_H)
        end
        local tw = math.max(20, cw - 14 - 16)
        Motion.GlideWidth(fill, fill.lgFrac or 0.86, tw, 1)
    end
    p:SetScript("OnSizeChanged", layout)

    -- two states the preview swings between
    p.state = false
    local show
    local function showAs(state, animate)
        local tw = p.track:GetWidth() or 0
        if tw <= 1 then tw = math.max(20, (p:GetWidth() or 400) / (p.grid and 2 or 4) - 30) end
        local frac = state and 0.42 or 0.86
        if not animate then
            Motion.Stop(fill, "glide"); fill.lgFrac = nil
            p.number.lgNum = nil; p.pct.lgNum = nil
        end
        Motion.GlideWidth(fill, frac, tw, 1)
        p.pct:SetText(("%d%%"):format(math.floor(frac * 100 + 0.5)))
        p.number:SetText(state and "12,595" or "12,345")
        p.delta:SetText(state and "+250" or "-250")
        p.delta:SetTextColor(Theme.Color(state and "good" or "bad"))
        if animate then
            Motion.Unroll(p.list, LIST_H)
            Motion.Open(p.win)
            if p.win2 then Motion.Open(p.win2) end
        else
            Motion.Stop(p.list, "unroll"); p.list:SetHeight(LIST_H); p.list:SetAlpha(1)
        end
    end
    show = function(state, animate)
        if p.preset then Motion.Using(p.preset, showAs, state, animate) else showAs(state, animate) end
    end
    function p:Play()
        p.state = not p.state
        show(p.state, true)
    end
    -- replay loop: only while the preview is visible and motion is on
    local token = 0
    local function loop(my)
        -- a card of one preset always plays ("Off" swings at once)
        if my ~= token or not p:IsVisible() or not (p.preset or Motion.On()) then return end
        p:Play()
        ns.After(PREVIEW_LOOP, function() loop(my) end)
    end
    p:SetScript("OnShow", function()
        layout()
        show(p.state, false)
        token = token + 1
        local my = token
        ns.After(0.4, function() loop(my) end)
    end)
    -- the preset changed: play it now and keep looping (or stand still for "off")
    function p:Restart()
        token = token + 1
        local my = token
        if p.preset or Motion.On() then loop(my) else show(p.state, false) end
    end
    p:SetScript("OnHide", function() token = token + 1 end)
    show(false, false)
    return p
end

-- /lg test motion
function Motion.Report()
    local p = Motion.PRESETS[Motion.Preset()]
    ns.Print(("Motion: %s%s, idle: %s"):format(Motion.Preset(),
        p and (" (fade %.2f s, windows %.2f s, menus %.2f s, bars %.2f s, numbers %.2f s, curve %s)"):format(p.fade, p.open, p.unroll, p.glide, p.count, p.ease) or "",
        Motion.Busy() and "animating" or "nothing running"))
    if ns.Window and ns.Window.ShowSettings then ns.Window.ShowSettings("appearance", ns.L.SET_MOTION) end
end

---------------------------------------------------------------------------
-- "⋮" button and option popover: further options of a settings row in a
-- small panel next to it (closes on a click elsewhere or Escape)
--   UI.Popover(anchor, title, function(pop)
--       pop:Slider(label, min, max, step, get, set, fmt)
--       pop:Dropdown(label, items, get, set)   pop:Toggle(label, get, set)
--   end, onChange)
---------------------------------------------------------------------------
-- size: a square button (control strips), dots closer together
function UI.MoreButton(parent, onClick, tip, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size and math.max(16, math.floor(size * 0.8)) or 20, size or 26)
    -- the UI addon's "⋮": three round 4 px dots 6.5 px apart, white 0.55 (hover 0.75)
    local dot = size and math.max(3, math.floor(size * 4 / 30 + 0.5)) or 4
    local gap = size and math.max(dot + 2, size * 6.5 / 30) or 6.5
    b.dots = {}
    for i = 1, 3 do
        local d = UI.Shape(b:CreateTexture(nil, "OVERLAY"), "circle")
        d:SetSize(dot, dot)
        d:SetPoint("CENTER", 0, (2 - i) * gap)
        d:SetVertexColor(1, 1, 1, 0.55)
        b.dots[i] = d
    end
    local function tint(a) for _, d in ipairs(b.dots) do d:SetVertexColor(1, 1, 1, a) end end
    b:SetScript("OnEnter", function(self)
        tint(0.75)
        UI.Tooltip(self, tip or ns.L.MORE_OPTIONS)
    end)
    b:SetScript("OnLeave", function() tint(0.55); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self) GameTooltip:Hide(); ns.Safe(onClick, self) end)
    return b
end

local popover
local POP_W, POP_ROW = 300, 34
local function getPopover()
    if popover then return popover end
    local p = UI.Panel(UIParent, "panel", "border")
    _G.LiebeGruessePopover = p
    if UISpecialFrames then table.insert(UISpecialFrames, "LiebeGruessePopover") end
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetFrameLevel(50)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:SetWidth(POP_W)
    p.title = UI.Text(p, 12, "text", "CENTER", nil, true)
    p.title:SetPoint("TOP", 0, -10)
    -- a click anywhere else closes it
    p.catcher = CreateFrame("Button", nil, UIParent)
    p.catcher:SetAllPoints(UIParent)
    p.catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    p.catcher:SetFrameLevel(10)
    p.catcher:RegisterForClicks("AnyUp")
    p.catcher:SetScript("OnClick", function() p:Hide() end)
    p.catcher:Hide()
    p:SetScript("OnHide", function() p.catcher:Hide(); p.anchor = nil end)
    p.rows = {}
    p:Hide()
    popover = p
    return p
end
function UI.PopoverShown() return popover ~= nil and popover:IsShown() end

-- default values of settings rows: UI.WithDefault(get, defaultFn) returns get;
-- a form row with that get marks itself when the value differs
UI.DefaultOf = setmetatable({}, { __mode = "k" })
function UI.WithDefault(get, defaultFn)
    if type(get) == "function" and type(defaultFn) == "function" then UI.DefaultOf[get] = defaultFn end
    return get
end

---------------------------------------------------------------------------
-- Text and position options of an element, the the UI addon way: one "⋮"
-- popover per text with size, outline, colour (or class colour) and an X / Y
-- offset. The values live in a table under prefix keys:
--   <p>Size, <p>Outline ("" | "OUTLINE" | "THICKOUTLINE" | "SHADOW"),
--   <p>Color = { r, g, b }, <p>Class (bool), <p>X, <p>Y
--   s:Slider(L.FONT_SIZE, ..., { more = function(pop) UI.TextOptions(pop, store, "name", { x = 60 }) end })
--   UI.ApplyText(fs, store, "name", { size = 12 }) -> x, y (the offsets to place it with)
-- o: { size = {min, max}, x = range, y = range, color = false, class = true, noSize = true }
---------------------------------------------------------------------------
UI.TEXT_OUTLINES = { "", "OUTLINE", "THICKOUTLINE", "SHADOW" }
function UI.TextOptions(pop, store, prefix, o)
    o = o or {}
    local L = ns.L
    local function key(k) return prefix .. k end
    local function get(k, d) return function() local v = store[key(k)]; if v == nil then v = d end; return v end end
    local function set(k) return function(v) store[key(k)] = v end end
    if not o.noSize then
        local sz = o.size or { 6, 40 }
        pop:Slider(L.FONT_SIZE, sz[1], sz[2], 1, get("Size", o.sizeDefault or 12), set("Size"))
    end
    pop:Dropdown(L.TEXT_OUTLINE, function()
        return { { value = "", text = L.TEXT_OUTLINE_NONE }, { value = "SHADOW", text = L.TEXT_OUTLINE_SHADOW },
            { value = "OUTLINE", text = L.TEXT_OUTLINE_THIN }, { value = "THICKOUTLINE", text = L.TEXT_OUTLINE_THICK } }
    end, get("Outline", o.outlineDefault or "SHADOW"), set("Outline"))
    if o.class then pop:Toggle(L.TEXT_CLASS_COLOR, get("Class", false), set("Class")) end
    if o.color ~= false then
        pop:Color(L.TEXT_COLOR, function()
            local c = store[key("Color")] or o.colorDefault or { 1, 1, 1 }
            return c[1], c[2], c[3], nil, c.m
        end, function(r, g, b, _, m) store[key("Color")] = UI.ColorTable(r, g, b, nil, m) end, nil, function() store[key("Color")] = nil end)
    end
    local rx, ry = o.x or 100, o.y or 60
    if rx then pop:Slider(L.TEXT_OFFSET_X, -rx, rx, 1, get("X", 0), set("X")) end
    if ry then pop:Slider(L.TEXT_OFFSET_Y, -ry, ry, 1, get("Y", 0), set("Y")) end
end

-- applies size, outline and colour of UI.TextOptions to a font string;
-- returns the X / Y offset. classColor: r, g, b used when <p>Class is on.
function UI.ApplyText(fs, store, prefix, d, cr, cg, cb)
    d = d or {}
    local function v(k, def) local x = store[prefix .. k]; if x == nil then x = def end; return x end
    local outline = Theme.TextOutline(store[prefix .. "Outline"], d.outline or "SHADOW")
    local path = select(1, fs:GetFont()) or Theme.Font()
    Theme.SetFont(fs, path, v("Size", d.size or 12), (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or "", true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    else fs:SetShadowOffset(0, 0) end
    if v("Class", false) and cr then
        fs:SetTextColor(cr, cg, cb)
    else
        local c = v("Color", d.color or { 1, 1, 1 })
        fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1)
    end
    return v("X", d.x or 0), v("Y", d.y or 0)
end

-- the labels a popover would show (for the search of the settings)
function UI.PopoverLabels(build)
    local out = {}
    local api = setmetatable({}, { __index = function() return function(_, label) out[#out + 1] = tostring(label or "") end end })
    pcall(build, api)
    return table.concat(out, " ")
end

function UI.Popover(anchor, title, build, onChange)
    local p = getPopover()
    -- the same button again: closes it
    if p:IsShown() and p.anchor == anchor then p:Hide(); return end
    for _, r in ipairs(p.rows) do r:Hide() end
    wipe(p.rows)
    p.anchor = anchor
    p.title:SetText(title or "")
    local y = 32
    local controls = {}
    local function changed() for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end; if onChange then ns.Safe(onChange) end end
    local function row(label)
        local r = CreateFrame("Frame", nil, p)
        r:SetHeight(POP_ROW)
        r:SetPoint("TOPLEFT", 0, -y)
        r:SetPoint("TOPRIGHT", 0, -y)
        r.label = UI.Text(r, 12, "textDim")
        r.label:SetPoint("LEFT", 12, 0)
        r.label:SetText(label or "")
        y = y + POP_ROW
        p.rows[#p.rows + 1] = r
        return r
    end
    local api = {}
    function api:Slider(label, minV, maxV, step, get, set, fmt)
        local r = row(label)
        local s = UI.Slider(r, nil, minV, maxV, step, get, function(v) ns.Safe(set, v); if onChange then ns.Safe(onChange) end end, fmt)
        s:SetWidth(180)
        s:SetPoint("RIGHT", -12, 0)
        controls[#controls + 1] = s
        return s
    end
    function api:Dropdown(label, items, get, set)
        local r = row(label)
        local d = UI.Dropdown(r, 180, items, get, function(v) ns.Safe(set, v); changed() end)
        d:SetPoint("RIGHT", -12, 0)
        controls[#controls + 1] = d
        return d
    end
    -- a text field: taken with Enter or when it loses the focus
    function api:Edit(label, get, set, placeholder)
        local r = row(label)
        local e = UI.EditBox(r, 180, 24, placeholder)
        e:SetPoint("RIGHT", -12, 0)
        local function commit(self)
            local text = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
            ns.Safe(set, text)
            changed()
        end
        e.onEnter, e.onCommit = commit, commit
        e.Refresh = function(self) if not self:HasFocus() then self:SetText(get() or "") end end
        UI.AcceptLinks(e)
        controls[#controls + 1] = e
        return e
    end
    -- a button (e.g. "Remove"): runs fn, then the popover closes
    function api:Button(label, text, fn, icon)
        local r = row(label)
        local b = UI.Button(r, text, 120, 24, function() p:Hide(); ns.Safe(fn); if onChange then ns.Safe(onChange) end end, icon)
        b:SetPoint("RIGHT", -12, 0)
        return b
    end
    -- a small heading between groups of rows (muted, upper case)
    function api:Heading(text)
        local r = row("")
        r:SetHeight(22)
        y = y - POP_ROW + 22
        r.label:SetText(ns.Upper(text or ""))
        r.label:ClearAllPoints()
        r.label:SetPoint("BOTTOMLEFT", 12, 3)
        Theme.SetFont(r.label, Theme.Font(), 10)
        r.label:SetTextColor(Theme.Color("muted"))
        r.heading = true
        return r
    end
    -- several picks in one menu (stays open while ticking); none = "none" text
    function api:Multi(label, items, get, set, none)
        local r = row(label)
        local d = UI.Dropdown(r, 180, items, function() return nil end, function() end)
        d:SetPoint("RIGHT", -12, 0)
        function d:Refresh()
            local names = {}
            for _, it in ipairs(items) do if get(it.value) then names[#names + 1] = it.text end end
            self.label:SetText(#names == 0 and (none or "–") or table.concat(names, ", "))
        end
        local function open(self)
            local entries = {}
            for _, it in ipairs(items) do entries[#entries + 1] = { value = it.value, text = it.text, checked = get(it.value) and true or false } end
            UI.OpenMenu(self, entries, function(value)
                ns.Safe(set, value, not get(value))
                changed()
                open(self)
            end, self.menuWidth)
        end
        d:SetScript("OnClick", open)
        controls[#controls + 1] = d
        return d
    end
    function api:Toggle(label, get, set)
        local r = row(label)
        local t = UI.Toggle(r, get, function(v) ns.Safe(set, v); changed() end)
        t:SetPoint("RIGHT", -12, 0)
        controls[#controls + 1] = t
        return t
    end
    -- the game's colour picker lies below this panel: the panel closes first.
    -- reset: fn back to the default colour – a small arrow left of the swatch
    function api:Color(label, get, set, hasAlpha, reset)
        local r = row(label)
        local c = UI.ColorChoice(r, get, function(...) ns.Safe(set, ...); if onChange then ns.Safe(onChange) end end, hasAlpha)
        c:SetPoint("RIGHT", -12, 0)
        if reset then
            local back = UI.IconButton(r, "rotate-ccw", 16, function()
                ns.Safe(reset)
                changed()
            end)
            back:SetPoint("RIGHT", c, "LEFT", -8, 0)
            back.tip = ns.L.TEXT_COLOR_RESET
        end
        -- the own colour: the popover makes way for the colour picker
        local own = c.boxes[3]
        local click = own:GetScript("OnClick")
        own:SetScript("OnClick", function(self, ...) p:Hide(); click(self, ...) end)
        controls[#controls + 1] = c
        return c
    end
    ns.Safe(build, api)
    for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end
    -- as wide as its longest label plus its controls: a label never runs under
    -- its slider (the controls sit right, the labels left)
    local need = POP_W
    for _, r in ipairs(p.rows) do
        local cw, n = 0, 0
        for _, child in ipairs({ r:GetChildren() }) do
            if child:IsShown() then cw = cw + (child:GetWidth() or 0); n = n + 1 end
        end
        cw = cw + math.max(0, n - 1) * 8 + 12
        r.ctrlW = cw
        local lw = (r.label.GetUnboundedStringWidth and r.label:GetUnboundedStringWidth()) or r.label:GetStringWidth() or 0
        need = math.max(need, 12 + lw + 16 + cw)
    end
    need = math.min(math.floor(need + 0.5), 560)
    p:SetWidth(need)
    for _, r in ipairs(p.rows) do
        if not r.heading then
            r.label:ClearAllPoints()
            r.label:SetPoint("LEFT", 12, 0)
            r.label:SetPoint("RIGHT", r, "RIGHT", -((r.ctrlW or 0) + 10), 0)
            r.label:SetWordWrap(false)
        end
    end
    p:SetHeight(y + 8)
    p:ClearAllPoints()
    p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 8, -4)
    p.catcher:Show()
    p:Show()
    Motion.Open(p)
    return p
end

---------------------------------------------------------------------------
-- Links into fields: shift-click an item or a spell while a field marked
-- with UI.AcceptLinks(box) has the focus puts its link in. Every way the
-- game hands out the link is listened to (ChatEdit_InsertLink, the newer
-- ChatFrameUtil.InsertLink, HandleModifiedItemClick) – once per click.
---------------------------------------------------------------------------
function UI.AcceptLinks(box)
    if box then box.lgAcceptLinks = true end
    return box
end
local lastLink, lastLinkAt = nil, 0
function UI.TakeLink(link)
    if type(link) ~= "string" or link == "" or ns.IsSecret(link) then return end
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if not (focus and focus.lgAcceptLinks and focus.Insert) then return end
    local now = GetTime()
    if link == lastLink and now - lastLinkAt < 0.25 then return end
    lastLink, lastLinkAt = link, now
    focus:Insert(link)
end
if hooksecurefunc then
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", UI.TakeLink) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", UI.TakeLink) end
    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function(link)
            if IsModifiedClick and IsModifiedClick("CHATLINK") then UI.TakeLink(link) end
        end)
    end
end
