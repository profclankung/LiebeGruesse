-- Raids as cards: a raid (instance and evening) with its picture. The raid
-- analysis (overview, head of the views) and the loot council (history) share them.
--   UI.RaidArt(place)         { key, color, short, pic } of an instance name
--   UI.RaidCard(parent, kind) kind "hero" | "mini" | "loot"; card:Fill(data), card:Rise(i)
--   UI.RaidBanner(parent)     the slim head: banner:Fill(place, title, sub)
-- Only small pieces move (a card, its picture), never a page.
local _, ns = ...
local UI, Theme = ns.UI, ns.Theme
local Motion = UI.Motion
local PATH = ns.media .. "Raids\\"

-- the pictures: 4.03 : 1, the name of the raid is written bottom right (right of NAME_U)
local ASPECT, NAME_U = 2000 / 496, 0.665
local ART = {
    hyjal = { key = "hyjal", pic = "hyjal", color = { 0.906, 0.604, 0.753 }, short = "Hyjal", cx = 0.40 },
    onyxia = { key = "onyxia", pic = "onyxia", color = { 0.949, 0.475, 0.227 }, short = "Onyxia", cx = 0.43 },
    barrow = { key = "barrow", pic = "barrow", color = { 0.353, 0.663, 0.941 }, short = "Barrow Deeps", tiny = "Barrow", cx = 0.40 },
}
local NAMES = {
    ["hyjal summit"] = "hyjal", ["mount hyjal"] = "hyjal", ["hyjalgipfel"] = "hyjal", ["der hyjalgipfel"] = "hyjal",
    ["onyxia's lair"] = "onyxia", ["onyxias hort"] = "onyxia",
    ["the barrow deeps"] = "barrow", ["barrow deeps"] = "barrow",
}
local OTHER = { 0.725, 0.643, 0.549 }
local others = {}
function UI.RaidArt(place)
    local name = type(place) == "string" and place ~= "" and place or "?"
    local key = NAMES[name:lower()]
    if key then return ART[key] end
    others[name] = others[name] or { key = name:lower(), color = OTHER, short = name }
    return others[name]
end

-- the part of the picture that fills w × h: "full" the whole width with the name
-- (cut at the top), "band" a slim strip of its middle, else a part left of the name
local function cropOf(art, w, h, mode, zoom)
    if not art.pic or w <= 0 or h <= 0 then return end
    local ar = w / h
    local u0, u1, v0, v1
    if mode == "full" and ar >= ASPECT * 0.8 then
        local v = math.min(1, ASPECT / ar)
        local u = math.min(1, ar / ASPECT)
        u0, u1, v0, v1 = 1 - u, 1, 1 - v, 1
    elseif mode == "band" and ar >= ASPECT then
        local v = ASPECT / ar
        u0, u1, v0, v1 = 0, 1, math.max(0, 0.46 - v / 2), math.min(1, 0.46 + v / 2)
    else
        local u, v = ar / ASPECT, 1
        if u > NAME_U then u, v = NAME_U, NAME_U * ASPECT / ar end
        u0 = math.max(0, math.min(NAME_U - u, art.cx - u / 2))
        u1 = u0 + u
        v0 = math.max(0, math.min(1 - v, 0.5 - v / 2)); v1 = v0 + v
    end
    if zoom and zoom > 1 then
        local du, dv = (u1 - u0) * (1 - 1 / zoom) / 2, (v1 - v0) * (1 - 1 / zoom) / 2
        u0, u1, v0, v1 = u0 + du, u1 - du, v0 + dv, v1 - dv
    end
    return u0, u1, v0, v1
end
local function crop(tex, art, w, h, mode, zoom)
    local u0, u1, v0, v1 = cropOf(art, w, h, mode, zoom)
    if u0 then tex:SetTexCoord(u0, u1, v0, v1) end
end
UI.RaidCrop = crop

-- several raids in one evening: a slice of the card for each, cut at a slant. Every slice
-- reaches under the next one; its own left edge leans (the corner of the picture moves,
-- and with it the corner of what is shown, so nothing is distorted).
local LEAN, SLICES = 0.05, 4
local function slices(v, arts, w, h, zoom)
    v.parts = v.parts or {}
    local n = arts and math.min(#arts, SLICES) or 0
    w, h = w - 2, h - 2
    for i = 1, math.max(n, #v.parts) do
        local t = v.parts[i]
        if i <= n and not t then
            t = v:CreateTexture(nil, "BACKGROUND", nil, -5 + i)   -- (over the fill of the card, under the shade)
            v.parts[i] = t
        end
        t:SetShown(i <= n)
        if i <= n and w > 0 and h > 0 then
            local art = arts[i]
            local lean = t.SetVertexOffset and w * LEAN or 0
            local x0 = i > 1 and w * (i - 1) / n - lean or 0
            local x1 = i < n and w * i / n + lean or w
            local pw, cut = x1 - x0, i > 1 and 2 * lean or 0
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", 1 + x0, -1); t:SetSize(pw, h)
            if t.SetVertexOffset then t:SetVertexOffset(UPPER_LEFT_VERTEX or 1, cut, 0) end
            if art.pic then
                t:SetTexture(PATH .. art.pic)
                local u0, u1, v0, v1 = cropOf(art, pw, h, "part", zoom)
                t:SetTexCoord(u0 + (u1 - u0) * cut / pw, v0, u0, v1, u1, v0, u1, v1)
            else
                local c = art.color
                t:SetColorTexture(c[1] * 0.25, c[2] * 0.25, c[3] * 0.25, 1)
            end
        end
    end
end
-- "Hyjal + Onyxia", each in its colour
function UI.RaidNames(places)
    local out, long = {}, #places > 2
    for i, p in ipairs(places) do
        local art = UI.RaidArt(p)
        local c = art.color
        out[i] = ns.Hex(c[1], c[2], c[3], long and art.tiny or art.short)
    end
    return table.concat(out, Theme.HexColor("muted", " + "))
end

-- edge, picture, shade and the coloured edge on the left; f.v holds all of it
local function base(f, mode)
    local v = CreateFrame("Frame", nil, f)
    v:SetPoint("TOPLEFT"); v:SetPoint("BOTTOMRIGHT")
    UI.Round(v, 3)
    v.lgCustom = true
    f.v, f.mode = v, mode
    v.pic = v:CreateTexture(nil, "BACKGROUND", nil, -4)
    v.pic:SetPoint("TOPLEFT", 1, -1); v.pic:SetPoint("BOTTOMRIGHT", -1, 1)
    v.shade = UI.VGradient(v, { 0, 0, 0, 0.18 }, { 0, 0, 0, 0.88 }, "BACKGROUND")
    v.shade:SetDrawLayer("BACKGROUND", 0)
    v.shade:SetPoint("TOPLEFT", 1, -1); v.shade:SetPoint("BOTTOMRIGHT", -1, 1)
    v.edge = v:CreateTexture(nil, "ARTWORK", nil, 3)
    v.edge:SetPoint("TOPLEFT", 1, -1); v.edge:SetPoint("BOTTOMLEFT", 1, 1); v.edge:SetWidth(4)
    function f:Crop(zoom)
        self.zoom = zoom or self.zoom or 1
        if self.arts then slices(self.v, self.arts, self:GetWidth() or 0, self:GetHeight() or 0, self.zoom)
        elseif self.art then crop(self.v.pic, self.art, self:GetWidth() or 0, self:GetHeight() or 0, self.mode, self.zoom) end
    end
    -- places: several raids share the card (the first one gives edge and glow their colour)
    function f:SetArt(place, places)
        local art = UI.RaidArt(places and places[1] or place)
        self.art, self.arts = art, nil
        if places and #places > 1 then
            self.arts = {}
            for i, p in ipairs(places) do self.arts[i] = UI.RaidArt(p) end
        elseif self.v.parts then slices(self.v, nil, 0, 0) end
        local c = art.color
        self.v.edge:SetColorTexture(c[1], c[2], c[3], 1)
        if self.arts then
            self.v.pic:Hide(); self.v.shade:Show()
            self:Crop()
        elseif art.pic then
            self.v.pic:SetTexture(PATH .. art.pic)
            self.v.pic:Show(); self.v.shade:Show()
            self:Crop()
        else
            self.v.pic:Hide(); self.v.shade:Hide()
        end
        return art
    end
    f:HookScript("OnSizeChanged", function(self) self:Crop() end)
end

-- a dark plate behind texts that stand on the picture
local function plate(parent, a)
    local p = CreateFrame("Frame", nil, parent)
    UI.Round(p, 3, true)
    p:SetBackdropColor(0, 0, 0, a or 0.55)
    return p
end

local LIFT, ZOOM, RISE = 4, 1.05, 14
local function place(c)
    c.v:ClearAllPoints()
    local y = (c.up or 0) * LIFT - (c.low or 0) * RISE
    c.v:SetPoint("TOPLEFT", 0, y); c.v:SetPoint("BOTTOMRIGHT", 0, y)
end
local function paint(c)
    local v, col = c.v, c.art and c.art.color or OTHER
    v:SetBackdropColor(0.102, 0.090, 0.086, 1)
    if c.on or c.hot then v:SetBackdropBorderColor(col[1], col[2], col[3], 1)
    else v:SetBackdropBorderColor(0.227, 0.212, 0.204, 1) end
    c.glow:SetShown((c.on or c.hot) == true)
end

local function hover(c, on)
    if c.hot == on then return end
    c.hot = on
    paint(c)
    local dur = Motion.Time("fade")
    Motion.Tween(c, "lift", c.up or 0, on and 1 or 0, dur and dur * 0.7, function(self, x) self.up = x; place(self) end)
    if c.arts or c.art and c.art.pic then
        Motion.Tween(c, "zoom", c.zoom or 1, on and ZOOM or 1, dur and dur * 1.4, function(self, x) self:Crop(x) end)
    end
    -- the light strip runs across once
    if on and dur then
        c.sheen:Show()
        Motion.Tween(c, "sheen", 0, 1, dur * 2.8, function(self, x)
            local w = self:GetWidth() or 0
            self.sheen:ClearAllPoints()
            self.sheen:SetPoint("LEFT", self.clip, "LEFT", -90 + x * (w + 100), 0)
        end, function(self) self.sheen:Hide() end, Motion.EASE.soft)
    end
end

local function stat(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(60, 32)
    s.value = UI.Text(s, 16, "text", nil, nil, true); s.value:SetPoint("TOPLEFT", 0, 0)
    s.label = UI.Text(s, 10.5, "textDim"); s.label:SetPoint("TOPLEFT", 0, -19)
    return s
end

UI.RAID_CARD_H = { hero = 184, mini = 134, loot = 84 }
-- data: place (or places: several raids of one evening), title, sub, stats = { { value, label } }, score, scoreRole, weak (text),
--   answers (text), on (picked), onClick, tip
function UI.RaidCard(parent, kind)
    local c = CreateFrame("Button", nil, parent)
    c.kind = kind
    c:SetHeight(UI.RAID_CARD_H[kind] or 134)
    base(c, kind == "hero" and "full" or "part")
    local v = c.v
    -- glow round the card in the colour of the raid: two soft lines outside the edge
    c.glow = CreateFrame("Frame", nil, v)
    c.glow:SetPoint("TOPLEFT", -2, 2); c.glow:SetPoint("BOTTOMRIGHT", 2, -2)
    c.glow.lines = {}
    for i = 1, 2 do
        local o = 2 - i
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local t = c.glow:CreateTexture(nil, "BACKGROUND")
            if side == "TOP" or side == "BOTTOM" then
                t:SetPoint(side .. "LEFT", 3 - o, side == "TOP" and -o or o); t:SetPoint(side .. "RIGHT", -3 + o, side == "TOP" and -o or o)
                t:SetHeight(1)
            else
                t:SetPoint("TOP" .. side, side == "LEFT" and o or -o, -3 + o); t:SetPoint("BOTTOM" .. side, side == "LEFT" and o or -o, 3 - o)
                t:SetWidth(1)
            end
            t.a = i == 1 and 0.35 or 0.15
            c.glow.lines[#c.glow.lines + 1] = t
        end
    end
    c.glow:Hide()
    c.clip = CreateFrame("Frame", nil, v)
    c.clip:SetPoint("TOPLEFT", 1, -1); c.clip:SetPoint("BOTTOMRIGHT", -1, 1)
    if c.clip.SetClipsChildren then c.clip:SetClipsChildren(true) end
    c.sheen = c.clip:CreateTexture(nil, "ARTWORK")
    c.sheen:SetTexture(PATH .. "sheen")
    c.sheen:SetBlendMode("ADD"); c.sheen:SetVertexColor(1, 1, 1, 0.16)
    c.sheen:SetSize(90, (UI.RAID_CARD_H[kind] or 134))
    c.sheen:Hide()
    local top = CreateFrame("Frame", nil, v)
    top:SetAllPoints()
    top:SetFrameLevel((c.clip:GetFrameLevel() or 1) + 1)
    c.top = top
    c.plate = plate(top)
    c.plate:SetPoint("TOPLEFT", 14, kind == "loot" and -10 or -12)
    c.title = UI.Text(c.plate, kind == "hero" and 17 or kind == "loot" and 14 or 15, "text", nil, nil, true)
    c.title:SetPoint("TOPLEFT", 8, -6)
    c.sub = UI.Text(c.plate, 11, "text")
    c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3)
    c.stats = {}
    if kind == "loot" then
        c.answers = UI.Text(top, 11, "text")
        c.answers:SetPoint("BOTTOMLEFT", 16, 10); c.answers:SetPoint("BOTTOMRIGHT", -10, 10)
    else
        c.weak = UI.Text(top, 11.5, "warn")
        c.weak:SetPoint("BOTTOMLEFT", 16, 11)
        if kind == "mini" then
            c.box = plate(top)
            c.box:SetSize(40, 36); c.box:SetPoint("TOPRIGHT", -12, -12)
            c.box.value = UI.Text(c.box, 16, "text", "CENTER", nil, true); c.box.value:SetPoint("TOP", 0, -4)
            c.box.label = UI.Text(c.box, 10, "textDim", "CENTER"); c.box.label:SetPoint("BOTTOM", 0, 4)
        end
    end
    c.buttons = {}
    -- hero: buttons top right, { text, fn } – the first one stands left
    function c:SetButtons(list)
        local last
        for i = #list, 1, -1 do
            local b = UI.Button(top, list[i][1], 76, 24, function() ns.Safe(list[i][2], self) end)
            if last then b:SetPoint("RIGHT", last, "LEFT", -8, 0) else b:SetPoint("TOPRIGHT", -12, -12) end
            b:HookScript("OnEnter", function() hover(c, true) end)
            b:HookScript("OnLeave", function() if not c:IsMouseOver() then hover(c, false) end end)
            self.buttons[i] = b
            last = b
        end
    end
    function c:Fit()
        local w = self:GetWidth() or 0
        local right = self.box and 58 or (#self.buttons > 0 and #self.buttons * 88) or 0
        local max = math.max(60, w - 14 - right - 28)
        for _, fs in ipairs({ self.title, self.sub }) do fs:SetWidth(0) end
        local tw = math.max(self.title:GetStringWidth() or 0, self.sub:GetStringWidth() or 0)
        tw = math.min(max, math.ceil(tw) + 1)
        for _, fs in ipairs({ self.title, self.sub }) do fs:SetWidth(tw) end
        self.plate:SetSize(tw + 16, self.kind == "loot" and 40 or self.kind == "hero" and 44 or 42)
    end
    function c:Fill(d)
        self.data = d
        local art = self:SetArt(d.place, d.places)
        self.on = d.on == true
        for _, t in ipairs(self.glow.lines) do t:SetColorTexture(art.color[1], art.color[2], art.color[3], t.a) end
        self.title:SetText(d.title); self.title:SetTextColor(art.color[1], art.color[2], art.color[3])
        self.sub:SetText(d.sub or "")
        if self.answers then self.answers:SetText(d.answers or "") end
        if self.weak then self.weak:SetText(d.weak or "") end
        if self.box then
            self.box:SetShown(d.score ~= nil)
            self.box.value:SetText(d.score and Theme.HexColor(d.scoreRole or "text", tostring(d.score)) or "")
            self.box.label:SetText(d.scoreLabel or "")
        end
        local x = 16
        for i = 1, math.max(#(d.stats or {}), #self.stats) do
            local e = d.stats and d.stats[i]
            local s = self.stats[i]
            if e and not s then s = stat(top); self.stats[i] = s end
            if s then s:SetShown(e ~= nil) end
            if e then
                s.value:SetText(e[1]); s.label:SetText(e[2])
                local w = math.ceil(math.max(s.value:GetStringWidth() or 0, s.label:GetStringWidth() or 0, 24))
                s:SetWidth(w)
                s:ClearAllPoints(); s:SetPoint("BOTTOMLEFT", x, 30)
                x = x + w + 22
            end
        end
        self:Fit()
        paint(self)
    end
    -- comes in from below, one card after the other (i = its place)
    function c:Rise(i)
        local dur = Motion.Time("fade")
        if not dur then self.low = 0; self.v:SetAlpha(1); place(self); return end
        local wait = math.min(12, (i or 1) - 1) * 0.07
        local total = wait + dur * 1.6
        Motion.Tween(self, "rise", 0, total, total, function(card, t)
            local p = math.max(0, math.min(1, (t - wait) / (total - wait)))
            p = Motion.EASE.out(p)
            card.low = 1 - p
            card.v:SetAlpha(p)
            place(card)
        end, nil, function(p) return p end)
    end
    c:HookScript("OnSizeChanged", function(self) if self.data then self:Fit() end end)
    c:SetScript("OnEnter", function(self)
        hover(self, true)
        if self.data and self.data.tip then UI.Tooltip(self, self.data.title, { self.data.tip }) end
    end)
    c:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        if not (self.IsMouseOver and self:IsMouseOver()) then hover(self, false) end
    end)
    c:SetScript("OnHide", function(self)
        for _, ch in ipairs({ "lift", "zoom", "sheen", "rise" }) do Motion.Stop(self, ch) end
        self.hot, self.up, self.low, self.zoom = nil, 0, 0, 1
        self.v:SetAlpha(1); self.sheen:Hide(); place(self); self:Crop(1)
        if self.data then paint(self) end
    end)
    c:SetScript("OnClick", function(self) if self.data and self.data.onClick then ns.Safe(self.data.onClick, self) end end)
    paint(c)
    return c
end

-- the slim head above the views of one raid; buttons: { text, fn } on the right
function UI.RaidBanner(parent, onBack, backText)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(50)
    base(b, "band")
    b.v:SetBackdropColor(0.102, 0.090, 0.086, 1); b.v:SetBackdropBorderColor(0.227, 0.212, 0.204, 1)
    local veil = b.v:CreateTexture(nil, "BACKGROUND", nil, -2)
    veil:SetPoint("TOPLEFT", 1, -1); veil:SetPoint("BOTTOMRIGHT", -1, 1); veil:SetColorTexture(0, 0, 0, 0.38)
    b.back = UI.Button(b.v, backText, 92, 24, onBack, "chevron-left")
    b.back:SetPoint("LEFT", 16, 0)
    b.title = UI.Text(b.v, 16, "text", nil, nil, true)
    b.title:SetPoint("TOPLEFT", b.back, "TOPRIGHT", 14, 7)
    b.sub = UI.Text(b.v, 11, "text")
    b.sub:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -3)
    b.right = UI.Button(b.v, "", 130, 24, function() if b.onRight then ns.Safe(b.onRight) end end)
    b.right:SetPoint("RIGHT", -14, 0)
    b.right:Hide()
    function b:Fill(place, title, sub)
        local art = self:SetArt(place)
        self.title:SetText(title); self.title:SetTextColor(art.color[1], art.color[2], art.color[3])
        self.sub:SetText(sub or "")
    end
    function b:SetRight(text, fn)
        self.onRight = fn
        self.right:SetShown(fn ~= nil)
        if fn then self.right:SetText(text) end
    end
    return b
end
