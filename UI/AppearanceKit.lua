-- Appearance kit: the parts the Appearance page and the modules share, built
-- after the UI addon's options (own code):
--   UI.GlowControl(parent, desc, changed, o)  one glow setting in a row: its
--       preview icon, the colour trio (Default / Custom / Class), the cog with
--       the pixel glow's settings and the style dropdown
--   UI.GlowPreview(parent, size, desc)        an icon wearing a glow setting
--   UI.StatusDot(parent, role)                 the round status dot of a row
--   UI.PreviewStrip(form, height, build, paint) the preview at the top of an
--       Appearance tab: a row of groups (caption over samples), spread over
--       the width, fixed above the scrolling settings
-- desc: { get = fn() -> spec, set = fn(field, value), inherit = text (a
-- first choice that clears the own glow: "Same as all"), noNone = bool }
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local PREVIEW_ICON = 136197

---------------------------------------------------------------------------
-- Preview icon
---------------------------------------------------------------------------
function UI.GlowPreview(parent, size, desc, icon)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    local edge = f:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(0, 0, 0, 1)
    local tex = f:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", -1, 1)
    tex:SetTexture(icon or PREVIEW_ICON)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.tex = tex
    -- the glow sits on its own frame above the icon
    local ov = CreateFrame("Frame", nil, f)
    ov:SetAllPoints()
    ov:SetFrameLevel(f:GetFrameLevel() + 2)
    ov:EnableMouse(false)
    f.ov = ov
    function f.Refresh()
        if not f:IsVisible() then return end
        local spec = ns.Try(desc.get)
        if not spec or not spec.style or spec.style == "none" then
            ns.Glows.Stop(ov)
            f:SetAlpha(0.3)
            return
        end
        f:SetAlpha(1)
        ns.Glows.ApplySpec(ov, spec)
    end
    -- hidden: the glow stops (it leaves the shared drivers)
    f:SetScript("OnHide", function() ns.Glows.Stop(ov) end)
    f:SetScript("OnShow", function() f.Refresh() end)
    return f
end

---------------------------------------------------------------------------
-- Colour trio: Default (gold, the flip books in their own art), Custom
-- (a colour of your own), Class; the one in use bright with an accent edge
---------------------------------------------------------------------------
local SW = 20
function UI.GlowSwatches(parent, desc, changed)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(3 * SW + 2 * 6, SW)
    f.boxes = {}
    local MODES = { { "default", "GLOW_MODE_DEFAULT" }, { "custom", "GLOW_MODE_CUSTOM" }, { "class", "GLOW_MODE_CLASS" } }
    local function spec() return ns.Try(desc.get) or {} end
    local function colorOf(mode)
        if mode == "default" then local c = ns.Glows.DEFAULT_COLOR; return c[1], c[2], c[3] end
        if mode == "class" then
            local _, class = UnitClass("player")
            local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
            if c then return c.r, c.g, c.b end
            return 1, 1, 1
        end
        local c = spec().color
        if type(c) == "table" and c[1] then return c[1], c[2], c[3] end
        local d = ns.Glows.DEFAULT_COLOR
        return d[1], d[2], d[3]
    end
    for i, m in ipairs(MODES) do
        local box = CreateFrame("Button", nil, f, "BackdropTemplate")
        UI.Round(box, 3)
        box:SetSize(SW, SW)
        box:SetPoint("LEFT", (i - 1) * (SW + 6), 0)
        box.fill = UI.RoundFill(box, 2)
        box.fill:SetPoint("TOPLEFT", 2, -2)
        box.fill:SetPoint("BOTTOMRIGHT", -2, 2)
        box.mode = m[1]
        box:SetScript("OnEnter", function(self)
            self.hot = true; f:Refresh()
            UI.Tooltip(self, L[m[2]], m[1] == "custom" and { L.GLOW_MODE_CUSTOM_TIP } or nil)
        end)
        box:SetScript("OnLeave", function(self) self.hot = false; f:Refresh(); GameTooltip:Hide() end)
        box:SetScript("OnClick", function(self)
            local s = spec()
            if f.locked then return end
            if self.mode == "custom" and s.mode == "custom" then
                -- the custom swatch in use: pick its colour
                local r, g, b = colorOf("custom")
                UI.PickColor(r, g, b, 1, false, function(nr, ng, nb)
                    ns.Safe(desc.set, "color", { nr, ng, nb })
                    f:Refresh()
                    if changed then changed() end
                end)
                return
            end
            -- an inactive custom swatch only selects the custom colour
            if self.mode == "custom" and not (type(s.color) == "table" and s.color[1]) then
                local d = ns.Glows.DEFAULT_COLOR
                ns.Safe(desc.set, "color", { d[1], d[2], d[3] })
            end
            ns.Safe(desc.set, "mode", self.mode)
            f:Refresh()
            if changed then changed() end
        end)
        f.boxes[i] = box
    end
    function f:Refresh()
        local s = spec()
        local mode = s.mode or "custom"
        -- no glow, or a style without colour: the swatches rest
        self.locked = not s.style or s.style == "none"
        for _, box in ipairs(self.boxes) do
            box.fill:SetBackdropColor(colorOf(box.mode))
            local on = box.mode == mode
            if on and not self.locked then
                local ar, ag, ab = Theme.Color("accent")
                box:SetBackdropBorderColor(ar, ag, ab, 1)
            else
                box:SetBackdropBorderColor(1, 1, 1, box.hot and 0.6 or 0.18)
            end
            box:SetBackdropColor(0, 0, 0, 0)
            box:SetAlpha(self.locked and 0.3 or ((on or box.hot) and 1 or 0.45))
        end
    end
    f:Refresh()
    return f
end

---------------------------------------------------------------------------
-- The cog: the settings a style has beyond its colour
---------------------------------------------------------------------------
local BREATHE = { pulse = true, light = true, shine = true }
local function cogRows(desc)
    return function(pop)
        local s = ns.Try(desc.get) or {}
        local function get(k, d) return function() local v = (ns.Try(desc.get) or {})[k]; if v == nil then v = d end; return v end end
        local function set(k) return function(v) ns.Safe(desc.set, k, v) end end
        if s.style == "pixel" then
            pop:Slider(L.GLOW_LINES, 2, 16, 1, get("lines", 8), set("lines"))
            pop:Slider(L.GLOW_THICKNESS, 1, 4, 1, get("thickness", 2), set("thickness"))
            pop:Slider(L.GLOW_SPEED, 1, 8, 1, get("speed", 5), set("speed"))
            pop:Toggle(L.GLOW_BG, function() return (ns.Try(desc.get) or {}).bg == true end,
                function(v) ns.Safe(desc.set, "bg", v and true or nil) end)
            pop:Color(L.GLOW_BG_COLOR, function()
                local c = (ns.Try(desc.get) or {}).bgColor or { 0, 0, 0 }
                return c[1], c[2], c[3]
            end, function(r, g, b) ns.Safe(desc.set, "bgColor", { r, g, b }) end)
        else
            if s.style == "pulse" then pop:Slider(L.GLOW_THICKNESS, 1, 4, 1, get("thickness", 2), set("thickness")) end
            pop:Slider(L.GLOW_SPEED, 0.5, 2, 0.25, get("breathe", 1), set("breathe"),
                function(v) return ("%.2f×"):format(v) end)
        end
    end
end
local function hasCog(style) return style == "pixel" or BREATHE[style] end

function UI.GlowCog(parent, desc, changed)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(22, 22)
    b.icon = UI.Icon(b, "settings", 16, "textDim")
    b.icon:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(Theme.Color("text"))
        local s = ns.Try(desc.get) or {}
        if hasCog(s.style) then UI.Tooltip(self, L.GLOW_SETTINGS)
        else UI.Tooltip(self, L.GLOW_SETTINGS, { L.GLOW_SETTINGS_NEED }) end
    end)
    b:SetScript("OnLeave", function(self) self.icon:SetVertexColor(Theme.Color("textDim")); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        local s = ns.Try(desc.get) or {}
        if not hasCog(s.style) then return end
        UI.Popover(self, s.style == "pixel" and L.GLOW_PIXEL_SETTINGS or L.GLOW_SETTINGS, cogRows(desc),
            function() if changed then changed() end end)
    end)
    function b:Refresh()
        local s = ns.Try(desc.get) or {}
        self:SetAlpha(hasCog(s.style) and 1 or 0.3)
    end
    b:Refresh()
    return b
end

---------------------------------------------------------------------------
-- One glow setting in a row (right to left): style dropdown, cog, colour
-- trio, preview
---------------------------------------------------------------------------
UI.GLOW_CONTROL_W = 180 + 8 + 22 + 10 + (3 * SW + 12) + 12 + 28
function UI.GlowControl(parent, desc, changed, o)
    o = o or {}
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(UI.GLOW_CONTROL_W, 30)
    local parts = {}
    local function refresh()
        for _, p in ipairs(parts) do if p.Refresh then p:Refresh() end end
        if f.preview then f.preview.Refresh() end
    end
    local function after()
        ns.Glows.Changed()
        refresh()
        if changed then changed() end
    end
    local function items()
        local out = {}
        if desc.inherit then out[#out + 1] = { value = "", text = desc.inherit } end
        for _, c in ipairs(ns.Glows.Choices(desc.noNone)) do out[#out + 1] = c end
        return out
    end
    local function styleNow()
        if desc.inherit and desc.isOwn and not desc.isOwn() then return "" end
        local s = ns.Try(desc.get) or {}
        return s.style or "none"
    end
    local dd = UI.Dropdown(f, 180, items, styleNow, function(v)
        if v == "" and desc.clear then ns.Safe(desc.clear) else ns.Safe(desc.set, "style", v) end
        after()
    end)
    dd:SetPoint("RIGHT")
    parts[#parts + 1] = dd
    local cog = UI.GlowCog(f, desc, after)
    cog:SetPoint("RIGHT", dd, "LEFT", -8, 0)
    parts[#parts + 1] = cog
    local sw = UI.GlowSwatches(f, desc, after)
    sw:SetPoint("RIGHT", cog, "LEFT", -10, 0)
    parts[#parts + 1] = sw
    f.preview = UI.GlowPreview(f, 28, desc, o.icon)
    f.preview:SetPoint("RIGHT", sw, "LEFT", -12, 0)
    f.dropdown, f.cog, f.swatches = dd, cog, sw
    function f:Refresh() refresh() end
    f:SetScript("OnShow", function() refresh() end)
    refresh()
    return f
end

---------------------------------------------------------------------------
-- Status dot (green: matches, amber: differs, grey: off / not set)
---------------------------------------------------------------------------
UI.STATUS = { good = { 0.30, 0.82, 0.45 }, warn = { 0.91, 0.69, 0.29 }, off = { 0.55, 0.55, 0.55 } }
function UI.StatusDot(parent)
    local d = UI.Shape(parent:CreateTexture(nil, "OVERLAY"), "circle")
    d:SetSize(8, 8)
    function d:SetStatus(kind)
        local c = UI.STATUS[kind] or UI.STATUS.off
        self:SetVertexColor(c[1], c[2], c[3], 1)
    end
    d:SetStatus("off")
    return d
end

---------------------------------------------------------------------------
-- Preview strip: the samples of every module a tab reaches, at the top of
-- the tab (it stays while the settings scroll). Groups: { caption, w, h,
-- frame } made by build(add); add(caption) -> group frame. paint(groups)
-- repaints them (on show and after every change, never on a timer).
---------------------------------------------------------------------------
local CAPTION_H, MIN_GAP, PAD = 18, 24, 24
function UI.PreviewStrip(form, height, build, paint)
    local pane = form.scroll:GetParent()
    local strip = CreateFrame("Frame", nil, pane)
    strip:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    strip:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -8, 0)
    strip:SetHeight(height)
    -- a faint tint and a line under it, shared by every tab
    strip.bg = strip:CreateTexture(nil, "BACKGROUND")
    strip.bg:SetAllPoints()
    strip.bg:SetColorTexture(1, 1, 1, 0.02)
    strip.line = UI.Fill(strip, "borderDim", "ARTWORK")
    strip.line:SetPoint("BOTTOMLEFT"); strip.line:SetPoint("BOTTOMRIGHT"); strip.line:SetHeight(1)
    strip.groups = {}
    local function add(caption)
        local g = CreateFrame("Frame", nil, strip)
        g.label = UI.Text(g, 12, "text")
        g.label:SetAlpha(0.8)
        g.label:SetPoint("TOPLEFT")
        g.label:SetText(caption)
        g.caption = caption
        g.w, g.h = 10, CAPTION_H
        g.on = true
        strip.groups[#strip.groups + 1] = g
        return g
    end
    strip.empty = UI.Text(strip, 12, "muted", "CENTER")
    strip.empty:SetPoint("CENTER")
    strip.empty:SetText(L.APP_PREVIEW_EMPTY)
    strip.empty:Hide()
    ns.Safe(build, add, strip)
    function strip.Layout()
        local W = strip:GetWidth() or 0
        if W <= 0 then return end
        local shown, total, tallest = {}, 0, 0
        for _, g in ipairs(strip.groups) do
            g:SetShown(g.on)
            if g.on then
                local lw = math.ceil(g.label:GetStringWidth() or 0)
                g.fw = math.max(g.w, lw)
                g:SetSize(g.fw, g.h)
                total = total + g.fw
                tallest = math.max(tallest, g.h)
                shown[#shown + 1] = g
            end
        end
        strip.empty:SetShown(#shown == 0)
        if #shown == 0 then return end
        -- the groups spread over the width; too wide: the strip shrinks them
        local avail = W - 2 * PAD
        local scale = 1
        local need = total + MIN_GAP * (#shown - 1)
        if need > avail then scale = math.max(0.5, avail / need) end
        local gap = #shown > 1 and math.max(MIN_GAP, (avail / scale - total) / (#shown - 1)) or 0
        local x = #shown > 1 and PAD / scale or (W / scale - total) / 2
        -- every group hangs from one top line (the tallest centred)
        local top = ((height - 8) / scale - tallest) / 2
        for _, g in ipairs(shown) do
            g:SetScale(scale)
            g:ClearAllPoints()
            g:SetPoint("TOPLEFT", strip, "TOPLEFT", x, -top)
            x = x + g.fw + gap
        end
    end
    function strip.Paint()
        if not strip:IsVisible() then return end
        ns.Safe(paint, strip.groups, strip)
        strip.Layout()
    end
    strip:SetScript("OnShow", function() strip.Paint() end)
    strip:SetScript("OnSizeChanged", function() strip.Layout() end)
    form.scroll:ClearAllPoints()
    form.scroll:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -8)
    form.scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -8, 0)
    form.strip = strip
    return strip
end
UI.PREVIEW_CAPTION_H = CAPTION_H
