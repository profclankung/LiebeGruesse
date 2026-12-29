-- Notifications (toasts): kicker, text, detail lines, an optional row of
-- class icons and a draining timer bar (right to left) that shows how long the
-- toast stays. Hover pauses it and shows the details.
-- Three looks (per notification type, Settings › Notifications):
--   compact   – one slim line card (icon, kicker, text, click hint)
--   card      – the standard card with details
--   highlight – a bigger card tinted in a highlight colour (milestones); for
--               celebrations a slow light burst behind the icon and a short
--               confetti shower. Effects are AnimationGroups that play only
--               while the toast is on screen (stopped on hide). The toast's
--               OnUpdate (timer bar) exists only while a toast is shown –
--               nothing runs while no toast is visible.
-- The toasts and the quick actions lines share one anchor in unlock mode
-- ("Notifications & quick actions"): UI.ToastLayout places both stacks.
-- A reaction (congratulate, welcome) runs with a click on the card: the hint
-- line says what a click does, after the click the card shows "Sent!" for a
-- moment and goes. Holding Alt the stack can be dragged (UI/Movers.lua).
local _, ns = ...
local UI, Theme = ns.UI, ns.Theme

local toasts, queue, pool = {}, {}, {}
local DURATION, WIDTH, HOLDER_H = 7, 360, 200
local BAR_H = 3
UI.TOAST_WIDTH = WIDTH
UI.toasts = toasts   -- for tests

local function N() return ns.Notify and ns.Notify.Settings and ns.Notify.Settings() or nil end
local function opt(k, def)
    local n = N()
    local v = n and n[k]
    if v == nil then return def end
    return v
end

function UI.ToastScale()
    local m = ns.Database.Settings().movers
    return (m and tonumber(m.toastScale)) or 1
end
function UI.ToastWidth() return math.max(280, math.min(520, tonumber(opt("width", WIDTH)) or WIDTH)) end
function UI.ToastMax() return math.max(1, math.min(6, math.floor(tonumber(opt("max", 3)) or 3))) end
function UI.ToastSpacing() return math.max(0, math.min(24, tonumber(opt("spacing", 6)) or 6)) end
function UI.ToastGrow() return opt("grow", "down") == "up" and "up" or "down" end
local function stackCfg()
    local n = N()
    return (n and n.stack) or { docked = false, order = "above", gap = 8 }
end
function UI.ToastStackDocked() return stackCfg().docked == true end

-- highlight colours (the theme accent is "accent")
local COLORS = {
    orange = { 1.00, 0.55, 0.16 }, gold = { 1.00, 0.80, 0.28 }, epic = { 0.70, 0.38, 1.00 },
    green = { 0.36, 0.86, 0.42 }, blue = { 0.38, 0.62, 1.00 }, red = { 1.00, 0.33, 0.30 },
}
UI.TOAST_COLORS = { "accent", "orange", "gold", "epic", "green", "blue", "red" }
function UI.ToastColor(name)
    local c = COLORS[name]
    if c then return c[1], c[2], c[3] end
    return Theme.Color("accent")
end
-- own look of a toast text ("⋮" in Settings › Notifications): <p>Size (0 = the look's
-- size), <p>Outline (unset = the soft shadow of every toast text), <p>Color (only once
-- picked; returns true then). prefix "title" = kicker line, "text" = main text.
function UI.ToastTextSize(prefix, size)
    local own = tonumber(opt(prefix .. "Size", 0)) or 0
    if own > 0 then return own, true end
    return size, false
end
local function textLook(fs, prefix, path, size)
    local outline = Theme.TextOutline(opt(prefix .. "Outline", nil), "SHADOW")
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    Theme.SetFont(fs, path, (UI.ToastTextSize(prefix, size)), flags, true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.8)
    else fs:SetShadowOffset(0, 0) end
    local c = opt(prefix .. "Color", nil)
    if type(c) == "table" then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1); return true end
    return false
end

local function hex(r, g, b, text) return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), text) end

---------------------------------------------------------------------------
-- Stack geometry: where the toasts and the docked quick actions go
---------------------------------------------------------------------------
-- offsets (screen units) of the two blocks from the anchor; qbOff = nil when undocked
function UI.StackSlots(toastH, qbH, cfg, dir)
    if not cfg or not cfg.docked then return 0, nil end
    local gap = tonumber(cfg.gap) or 8
    -- "above" = on screen above the toasts: the first block when the stack grows down
    local qbFirst
    if dir == "up" then qbFirst = cfg.order == "below" else qbFirst = cfg.order ~= "below" end
    if qbFirst then return (qbH > 0) and (qbH + gap) or 0, 0 end
    return 0, (toastH > 0) and (toastH + gap) or 0
end

local ghosts, ghostsOn = {}, false

local function layout()
    local holder = _G.LiebeGruesseAnchor_toasts
    local s = UI.ToastScale()
    local spacing = UI.ToastSpacing()
    local dir = UI.ToastGrow()
    local list = toasts
    if #toasts == 0 and ghostsOn then list = ghosts end
    for _, g in ipairs(ghosts) do g:SetShown(ghostsOn and list == ghosts) end
    local toastH = 0
    for i, t in ipairs(list) do toastH = toastH + (t:GetHeight() or 0) * s + (i > 1 and spacing * s or 0) end
    local QB = ns.QuickBar
    local qbH = (QB and QB.BlockExtent) and QB.BlockExtent() or 0
    local tOff, qOff = UI.StackSlots(toastH, qbH, stackCfg(), dir)
    local y = tOff / s
    for _, t in ipairs(list) do
        t:ClearAllPoints()
        t:SetScale(s)
        if holder then
            if dir == "up" then t:SetPoint("BOTTOM", holder, "BOTTOM", 0, y)
            else t:SetPoint("TOP", holder, "TOP", 0, -y) end
        else
            t:SetPoint("TOP", UIParent, "TOP", 0, -120 - y)
        end
        y = y + (t:GetHeight() or 0) + spacing
    end
    if qOff and holder and QB and QB.Dock then QB.Dock(holder, dir, qOff) end
end
UI.ToastLayout = layout
function UI.ToastStats() return #toasts, #pool, #queue end

-- horizontal colour gradient on a texture (modern and older clients)
local function gradient(tex, r1, g1, b1, a1, r2, g2, b2, a2, orient)
    orient = orient or "HORIZONTAL"
    if CreateColor and pcall(tex.SetGradient, tex, orient, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2)) then return end
    if tex.SetGradientAlpha and pcall(tex.SetGradientAlpha, tex, orient, r1, g1, b1, a1, r2, g2, b2, a2) then return end
    tex:SetVertexColor(r2, g2, b2, a2)
end

local function paintBar(t)
    local r, g, b = Theme.Color("accent")
    if t.style == "highlight" then r, g, b = UI.ToastColor(t.color) end
    -- darker at the start, bright towards the (moving) end
    gradient(t.fill, r * 0.45, g * 0.45, b * 0.45, 0.9, math.min(1, r * 1.15 + 0.1), math.min(1, g * 1.15 + 0.08), math.min(1, b * 1.15 + 0.05), 1)
    gradient(t.glow, r, g, b, 0, 1, 0.95, 0.85, 0.55)
    gradient(t.shineL, 1, 1, 1, 0, 1, 1, 1, 0.35)
    gradient(t.shineR, 1, 1, 1, 0.35, 1, 1, 1, 0)
end

---------------------------------------------------------------------------
-- Effects: a slow light burst (thin rays turning behind the icon) and a short
-- confetti shower. Both are AnimationGroups on the toast's own textures: the
-- game runs them only while the toast is visible, OnHide stops them, and no
-- addon code runs per frame for them.
---------------------------------------------------------------------------
local RAYS, CONFETTI = 8, 22
local CONFETTI_COLORS = { { 1, 0.82, 0.3 }, { 1, 0.55, 0.16 }, { 1, 0.42, 0.67 }, { 0.36, 0.86, 0.8 }, { 0.7, 0.45, 1 }, { 1, 1, 1 } }

local function canRotate(tex) return tex and tex.SetRotation ~= nil end

local function buildRays(t)
    if t.rays then return end
    t.rays = {}
    for i = 1, RAYS do
        local r = t:CreateTexture(nil, "BORDER", nil, -2)
        r:SetTexture(Theme.WHITE)
        pcall(r.SetRotation, r, (i - 1) * math.pi / RAYS)
        local g = r:CreateAnimationGroup()
        local rot = g:CreateAnimation("Rotation")
        if rot.SetDegrees then rot:SetDegrees(-360) end
        if rot.SetDuration then rot:SetDuration(30) end
        if g.SetLooping then ns.Loop(g, "REPEAT", "Toast.lua:167") end
        r.anim = g
        r:Hide()
        t.rays[i] = r
    end
end

local function buildConfetti(t)
    if t.confetti then return end
    t.confetti = {}
    for i = 1, CONFETTI do
        local p = t:CreateTexture(nil, "OVERLAY", nil, 2)
        p:SetTexture(Theme.WHITE)
        local c = CONFETTI_COLORS[(i % #CONFETTI_COLORS) + 1]
        p:SetVertexColor(c[1], c[2], c[3], 1)
        p:SetSize(i % 3 == 0 and 3 or 4, i % 2 == 0 and 6 or 4)
        local g = p:CreateAnimationGroup()
        p.move = g:CreateAnimation("Translation")
        p.spin = g:CreateAnimation("Rotation")
        p.fade = g:CreateAnimation("Alpha")
        if p.fade.SetFromAlpha then p.fade:SetFromAlpha(1); p.fade:SetToAlpha(0)
        elseif p.fade.SetChange then p.fade:SetChange(-1) end
        if g.SetScript then g:SetScript("OnFinished", function() p:Hide() end) end
        p.anim = g
        p:Hide()
        t.confetti[i] = p
    end
end

-- new random paths: from the top across the card, falling with a little drift
local function playConfetti(t)
    local w = t.w or WIDTH
    for _, p in ipairs(t.confetti) do
        if p.anim.Stop then p.anim:Stop() end
        local dur = 1.8 + math.random() * 1.2
        local delay = math.random() * 0.8
        p:ClearAllPoints()
        p:SetPoint("CENTER", t, "TOPLEFT", 60 + math.random() * (w - 80), -(4 + math.random() * 8))
        if p.move.SetOffset then p.move:SetOffset((math.random() - 0.5) * 40, -(50 + math.random() * 50)) end
        if p.move.SetSmoothing then p.move:SetSmoothing("IN") end
        for _, a in ipairs({ p.move, p.spin }) do
            if a.SetDuration then a:SetDuration(dur) end
            if a.SetStartDelay then a:SetStartDelay(delay) end
        end
        if p.spin.SetDegrees then p.spin:SetDegrees((math.random() - 0.5) * 720) end
        if p.fade.SetDuration then p.fade:SetDuration(0.6) end
        if p.fade.SetStartDelay then p.fade:SetStartDelay(delay + dur - 0.6) end
        p:Show()
        if p.anim.Play then p.anim:Play() end
    end
end

local function stopFx(t)
    for _, list in ipairs({ t.rays or {}, t.confetti or {} }) do
        for _, x in ipairs(list) do
            if x.anim and x.anim.Stop then x.anim:Stop() end
            x:Hide()
        end
    end
    t.fxKey, t.fxRays, t.fxConfAt = nil, false, nil
end
UI.ToastStopFx = stopFx

-- start (or keep running) the effects of a highlight toast
local function setFx(t, opts, iconSize)
    local celebrate = opts.celebrate and t.style == "highlight"
    if not celebrate then
        if t.fxRays or t.fxConfAt then stopFx(t) end
        return
    end
    local cx, cy = 12 + iconSize / 2, -(12 + iconSize / 2)
    if canRotate(t.icon) then
        buildRays(t)
        local r, g, b = UI.ToastColor(t.color)
        for _, ray in ipairs(t.rays) do
            ray:ClearAllPoints()
            ray:SetPoint("CENTER", t, "TOPLEFT", cx, cy)
            ray:SetSize(iconSize * 3.2, 2)
            ray:SetVertexColor(r, g, b, 0.22)
            ray:Show()
            if not t.fxRays and ray.anim.Play then ray.anim:Play() end
        end
        t.fxRays = true
    end
    -- confetti once per toast (and again on "Replay"); a merged toast does not restart it
    buildConfetti(t)
    if opts.replay or t.fxKey ~= opts.kind or not t.fxConfAt then
        t.fxConfAt = GetTime()
        playConfetti(t)
    end
    t.fxKey = opts.kind
end

---------------------------------------------------------------------------
-- The toast frame
---------------------------------------------------------------------------
local function dismiss(t)
    t.ends, t.hover = 0, nil
    GameTooltip:Hide()
end

-- after a reaction: the hint says "Sent!", the bar runs out quickly, then the card goes
local SENT_TIME = 1.2
local function showSent(t)
    t.sent = true
    t.hover = nil
    t.hint:SetText(Theme.HexColor("good", ns.L.NTF_SENT))
    if not t.hint:GetPoint() then t.hint:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -10, BAR_H + 6) end
    t.hint:Show()
    GameTooltip:Hide()
    local now = GetTime()
    t.started, t.total, t.ends = now, SENT_TIME, now + SENT_TIME
    t:SetAlpha(1)
end
UI.ToastSent = showSent

local function make()
    local t = UI.Panel(UIParent, "bg", "border")
    t:SetSize(WIDTH, 60)
    t.lgNoOpen = true   -- toasts slide and fade on their own
    t.lgNoChrome = true -- (a toast, not a window: no title line)
    UI.Float(t)
    if t.SetClipsChildren then t:SetClipsChildren(true) end
    -- highlight tint: the colour fades from the left
    t.tint = t:CreateTexture(nil, "BACKGROUND", nil, 2)
    t.tint:SetTexture(Theme.WHITE)
    t.tint:SetAllPoints()
    t.tint:Hide()
    t.accent = UI.Fill(t, "accent", "ARTWORK")
    t.accent:SetPoint("TOPLEFT"); t.accent:SetPoint("BOTTOMLEFT"); t.accent:SetWidth(3)

    t.iconBorder = UI.Fill(t, "borderDim", "BORDER")
    t.iconBorder:SetSize(42, 42)
    t.iconBorder:SetPoint("TOPLEFT", 10, -10)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetPoint("TOPLEFT", t.iconBorder, "TOPLEFT", 1, -1)
    t.icon:SetPoint("BOTTOMRIGHT", t.iconBorder, "BOTTOMRIGHT", -1, 1)
    ns.Theme.Crop(t.icon)
    -- card/highlight look: round portrait in a ring and the logo as a faint watermark
    -- (a client without masks keeps the square icon)
    local okMask, mask = pcall(function() return t.CreateMaskTexture and t:CreateMaskTexture() end)
    if okMask and mask and mask.SetTexture and t.icon.AddMaskTexture then
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(t.icon)
        t.iconMask = mask
    end
    -- opts.badge: a coloured tile with a big sign (e.g. "!") instead of a picture
    t.badge = t:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(t.badge, Theme.Font(true), 28, "OUTLINE")
    t.badge:SetShadowOffset(1, -1)
    t.badge:SetShadowColor(0, 0, 0, 0.9)
    t.badge:SetPoint("CENTER", t.iconBorder, "CENTER", 0, 0)
    t.badge:Hide()
    t.ring = t:CreateTexture(nil, "OVERLAY", nil, 1)
    t.ring:SetTexture(Theme.Icon("portrait-ring"))
    t.ring:Hide()
    t.mark = t:CreateTexture(nil, "BACKGROUND", nil, 3)
    t.mark:SetTexture(ns.media .. "logo")
    t.mark:SetAlpha(0.06)
    t.mark:Hide()

    t.kicker = UI.Text(t, 10, "accent")
    t.when = UI.Text(t, 10, "muted", "RIGHT")
    -- cross: dismiss (the same as a click without action)
    t.closeX = UI.IconButton(t, "x", 14, function() dismiss(t) end)
    t.closeX:SetPoint("TOPRIGHT", -6, -6)
    t.closeX.tip = ns.L.CLOSE
    -- small glyph of the notification type, left of the cross
    t.glyph = UI.Icon(t, "bell", 12, "muted")
    t.text = UI.Text(t, 13, "text")
    t.text:SetWordWrap(false)
    t.lines = {}
    t.classes = {}
    -- what a click does ("Click: congratulate"), after a reaction "Sent!"
    t.hint = UI.Text(t, 10, "muted", "RIGHT")
    t.hint:SetWordWrap(false)

    -- timer bar: track, gradient fill (clips the shimmer), soft glow at the end
    t.track = UI.Fill(t, "borderDim", "BORDER")
    t.track:SetPoint("BOTTOMLEFT", 1, 1); t.track:SetPoint("BOTTOMRIGHT", -1, 1)
    t.track:SetHeight(BAR_H)
    t.bar = CreateFrame("Frame", nil, t)
    t.bar:SetPoint("BOTTOMLEFT", 1, 1)
    t.bar:SetHeight(BAR_H)
    if t.bar.SetClipsChildren then t.bar:SetClipsChildren(true) end
    t.fill = t.bar:CreateTexture(nil, "ARTWORK")
    t.fill:SetTexture(Theme.WHITE)
    t.fill:SetAllPoints()
    t.shineL = t.bar:CreateTexture(nil, "OVERLAY")
    t.shineL:SetTexture(Theme.WHITE)
    t.shineL:SetSize(22, BAR_H)
    t.shineR = t.bar:CreateTexture(nil, "OVERLAY")
    t.shineR:SetTexture(Theme.WHITE)
    t.shineR:SetSize(22, BAR_H)
    t.shineR:SetPoint("LEFT", t.shineL, "RIGHT")
    t.glow = t:CreateTexture(nil, "OVERLAY")
    t.glow:SetTexture(Theme.WHITE)
    t.glow:SetSize(28, BAR_H + 2)
    t.glow:SetPoint("BOTTOMRIGHT", t.bar, "BOTTOMRIGHT", 0, -1)

    t:EnableMouse(true)
    -- hover: details tooltip; the toast (and its bar) pause while the mouse is on it
    t:SetScript("OnEnter", function(self)
        if self.sent then return end
        if opt("pause", true) ~= false then self.hover = GetTime() end
        self:SetAlpha(1)
        if self.onEnter then ns.Safe(self.onEnter, self) end
    end)
    t:SetScript("OnLeave", function(self)
        -- resume exactly where it stopped: bar and shine move on from the same point
        if self.hover then
            local paused = GetTime() - self.hover
            self.ends = self.ends + paused
            self.started = self.started + paused
        end
        self.hover = nil
        GameTooltip:Hide()
    end)
    t:SetScript("OnMouseUp", function(self, button)
        -- Alt belongs to moving (UI/Movers.lua); a reaction runs only once
        if self.asks and button == "LeftButton" then return end
        if self.sent or (ns.Movers and ns.Movers.FreeKey and ns.Movers.FreeKey()) then return end
        if button == "LeftButton" and self.action then
            local action = self.action
            self.action = nil
            ns.Safe(action)
            -- congratulate / welcome: a short "Sent!" on the card, then it goes
            if self.reaction then showSent(self); return end
        end
        dismiss(self)
    end)
    -- runs only while the toast is shown
    ns.OnUpdate(t, "Toast.lua:397", function(self, elapsed)
        local now = GetTime()
        -- held while it is dragged with Alt (the time does not run)
        if self.lgGrab and self.lgGrab.moving then
            local d = tonumber(elapsed) or 0
            self.ends, self.started = self.ends + d, self.started + d
            return
        end
        if self.hover then return end
        local left = self.ends - now
        if left <= 0 then
            self:Hide()
            for i, other in ipairs(toasts) do if other == self then table.remove(toasts, i) break end end
            layout()
            if #queue > 0 then UI.Toast(unpack(table.remove(queue, 1))) end
            return
        end
        local full = (self:GetWidth() or WIDTH) - 2
        local w = math.max(0.5, full * math.min(1, left / self.total))
        self.bar:SetWidth(w)
        self.glow:SetShown(w > 6)
        -- a soft shine runs along the bar
        local x = ((now - self.started) * 140) % (full + 44) - 44
        self.shineL:ClearAllPoints()
        self.shineL:SetPoint("BOTTOMLEFT", self.bar, "BOTTOMLEFT", x, 0)
        if left < 0.5 then self:SetAlpha(left / 0.5) end
    end)
    t:SetScript("OnHide", function(self)
        stopFx(self)
        if self.lgGrab then self.lgGrab:Hide() end
        -- back to the pool only once it is really done (not when the whole UI is
        -- hidden with Alt+Z: it stays in the stack) and never twice
        if self.pooled or (self.ends and self.ends > GetTime() and not UIParent:IsShown()) then return end
        for i, other in ipairs(toasts) do if other == self then table.remove(toasts, i) break end end
        self.pooled = true
        pool[#pool + 1] = self
    end)
    if ns.Movers and ns.Movers.MarkAlt then ns.Movers.MarkAlt(t) end
    return t
end

-- bigger groups: one thin bar split by class (largest first) plus the count;
-- the names stay in the hover tooltip
local GROUP_ICONS = 5
local function classBar(t, list, anchor, width)
    if not t.comp then
        t.comp = CreateFrame("Frame", nil, t)
        t.comp.icon = UI.Icon(t.comp, "users", 11, "good")
        t.comp.icon:SetPoint("LEFT", 0, 0)
        t.comp.count = UI.Text(t.comp, 11, "textDim")
        t.comp.count:SetPoint("LEFT", t.comp.icon, "RIGHT", 4, 0)
        t.comp.segs = {}
    end
    t.comp:SetSize(width, 14)
    local counts, order = {}, {}
    for _, class in ipairs(list) do
        if not counts[class] then counts[class] = 0; order[#order + 1] = class end
        counts[class] = counts[class] + 1
    end
    table.sort(order, function(a, b) if counts[a] ~= counts[b] then return counts[a] > counts[b] end return a < b end)
    t.comp.count:SetText(Theme.HexColor("text", tostring(#list)) .. " " .. ns.L.TOAST_FROM_GUILD)
    local x0 = 4 + 11 + 4 + 96
    local room = width - x0
    local x = x0
    for i, class in ipairs(order) do
        local seg = t.comp.segs[i]
        if not seg then seg = t.comp:CreateTexture(nil, "ARTWORK"); seg:SetTexture(Theme.WHITE); t.comp.segs[i] = seg end
        local w = math.max(2, room * counts[class] / #list - 1)
        seg:ClearAllPoints()
        seg:SetPoint("LEFT", t.comp, "LEFT", x, 0)
        seg:SetSize(w, 5)
        seg:SetVertexColor(ns.ClassColor(class))
        seg:Show()
        x = x + w + 1
    end
    for i = #order + 1, #t.comp.segs do t.comp.segs[i]:Hide() end
    t.comp:ClearAllPoints()
    t.comp:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -5)
    t.comp:Show()
end

local function classRow(t, list)
    if list and #list > GROUP_ICONS then
        for _, tex in ipairs(t.classes) do tex:Hide() end
        return 0
    end
    local n = 0
    for i, class in ipairs(list or {}) do
        if i > 18 then break end
        n = i
        local tex = t.classes[i]
        if not tex then
            tex = t:CreateTexture(nil, "ARTWORK")
            tex:SetSize(14, 14)
            t.classes[i] = tex
        end
        if not ns.SetClassIcon(tex, class) then tex:SetTexture(134400) end
        tex:Show()
    end
    for i = n + 1, #t.classes do t.classes[i]:Hide() end
    if not t.more then t.more = UI.Text(t, 10, "muted") end
    local extra = #(list or {}) - n
    t.more:SetText(extra > 0 and ("+" .. extra) or "")
    return n
end

local function inInstance()
    local inside = ns.Call(IsInInstance)
    return inside == true or inside == 1
end

-- opts: { kicker = "LEVEL UP", lines = { "detail", … }, classes = { "WARRIOR", … },
--         action = fn, actionText = "Click: …" (hint line), reaction = true (the action sends
--         something: "Sent!" after the click; button = old name of the same flag),
--         big = true, sound = "milestone"|"epic"|"ping", sub = "single detail line" (old),
--         onEnter = fn(toast), duration = seconds, wrap = max. lines for the main text,
--         iconColor = { r, g, b } (icon border, e.g. item quality), page = page key,
--         kind = notification type (Notify.KINDS; otherwise found from the kicker),
--         style = "compact"|"card"|"highlight", color = highlight colour, celebrate = effects,
--         setIcon = fn(tex) (draws the icon itself, e.g. an atlas),
--         buttons = { { text, fn, accent }, … } (a question: a click beside them does nothing),
--         group = key (similar toasts are merged), milestone = true (max level, 300 …) }
-- Notify.Prepare fills style, colour, sound, duration and group from the settings of the type.
function UI.Toast(title, text, icon, opts)
    opts = opts or {}
    local Notify = ns.Notify
    if not opts._prepared then
        opts._prepared = true
        if Notify and Notify.Prepare then
            local ok, show = pcall(Notify.Prepare, title, text, icon, opts)
            if ok and show == false then opts._blocked = true end
        end
    end
    if opts._blocked then return end
    if not ns.Database.Settings().toasts then return end
    if opt("combat", "hold") ~= "show" and ns.InCombat() then
        if #queue < 5 then queue[#queue + 1] = { title, text, icon, opts } end
        return
    end
    -- dungeons and raids: everything, only the highlights, or nothing (still logged and in chat)
    local inst = opt("instance", "show")
    if inst ~= "show" and not opts.sample and inInstance() then
        if inst == "hide" or opts.style ~= "highlight" then return end
    end
    -- similar toasts: the visible (or waiting) one counts up instead of a new card
    if opts.group and opt("group", true) ~= false then
        for _, t in ipairs(toasts) do
            if t.group == opts.group and t:IsShown() and not t.sent then
                opts._count = (t.count or 1) + 1
                UI.ToastFill(t, title, text, icon, opts)
                t.total = opts.duration or ((t.style == "highlight" or opts.big) and DURATION + 4 or DURATION)
                t.started = GetTime()
                t.ends = t.started + t.total
                t:SetAlpha(1)
                if opts.sound and GetTime() - (t.soundAt or 0) > 3 then ns.Sound(opts.sound); t.soundAt = GetTime() end
                layout()
                return t
            end
        end
        for i, q in ipairs(queue) do
            if q[4] and q[4].group == opts.group then
                opts._count = (q[4]._count or 1) + 1
                queue[i] = { title, text, icon, opts }
                return
            end
        end
    end
    if #toasts >= UI.ToastMax() then
        if #queue < 10 then queue[#queue + 1] = { title, text, icon, opts } end
        return
    end
    local t = table.remove(pool) or make()
    t.pooled = nil
    t.count = nil
    t.sent = nil
    UI.ToastFill(t, title, text, icon, opts)
    if opts.sound then ns.Sound(opts.sound); t.soundAt = GetTime() end
    t.total = opts.duration or ((t.style == "highlight" or opts.big) and DURATION + 4 or DURATION)
    t.started = GetTime()
    t.ends = t.started + t.total
    t:SetAlpha(1)
    t:Show()
    toasts[#toasts + 1] = t
    layout()
    return t
end

-- the content of a toast (also previews: settings, setup assistant, unlock mode)
function UI.ToastFill(t, title, text, icon, opts)
    opts = opts or {}
    local L = ns.L
    local style = opts.style
    if style ~= "compact" and style ~= "highlight" then style = "card" end
    local w = math.floor(opts.width or UI.ToastWidth())
    t.w, t.style, t.color, t.kind = w, style, opts.color or "accent", opts.kind
    t.group, t.count, t.page = opts.group, opts._count or 1, opts.page
    t:SetWidth(w)
    local hl = style == "highlight"
    local compact = style == "compact"
    local cr, cg, cb = UI.ToastColor(t.color)

    -- frame: highlight = coloured edge and a tint fading in from the left
    if hl then
        t:SetBackdropBorderColor(cr, cg, cb, 0.95)
        gradient(t.tint, cr, cg, cb, 0.30, cr, cg, cb, 0.02)
        t.tint:Show()
    else
        t:SetBackdropBorderColor(Theme.Color("border"))
        t.tint:Hide()
    end
    t.accent:SetShown(hl or (style == "card" and opts.big == true))
    if hl then t.accent:SetVertexColor(cr, cg, cb) else t.accent:SetVertexColor(Theme.Color("accent")) end

    -- icon
    local iconSize = compact and 30 or (hl and 52 or 46)
    local pad = compact and 8 or (hl and 12 or 10)
    t.iconBorder:SetSize(iconSize, iconSize)
    t.iconBorder:ClearAllPoints()
    t.iconBorder:SetPoint("TOPLEFT", pad, -pad)
    if opts.badge then
        t.icon:SetTexture(Theme.WHITE)
        t.icon:SetTexCoord(0, 1, 0, 1)
        t.icon:SetVertexColor(cr * 0.28, cg * 0.28, cb * 0.28, 1)
        Theme.SetFont(t.badge, Theme.Font(true), math.floor(iconSize * 0.66), "OUTLINE")
        t.badge:SetTextColor(cr, cg, cb, 1)
        t.badge:SetText(opts.badge)
        t.badge:Show()
    else
        t.icon:SetTexture(icon or (ns.media .. "icon"))
        ns.Theme.Crop(t.icon)
        if opts.setIcon then opts.setIcon(t.icon) end
        t.icon:SetVertexColor(1, 1, 1, 1)
        t.badge:Hide()
    end
    -- square portrait; round in a ring with "Round icons" (card and highlight, not the compact line)
    local round = not compact and t.iconMask ~= nil and opt("roundIcons", false) == true
    if t.iconMask then
        if round and not t.masked then t.icon:AddMaskTexture(t.iconMask); t.masked = true
        elseif not round and t.masked then t.icon:RemoveMaskTexture(t.iconMask); t.masked = nil end
    end
    t.iconBorder:SetShown(not round)
    t.ring:SetShown(round)
    if round then
        t.ring:ClearAllPoints()
        t.ring:SetPoint("CENTER", t.iconBorder, "CENTER")
        t.ring:SetSize(iconSize + 10, iconSize + 10)
        local rr, rg, rb = Theme.Color("accent")
        if opts.iconColor then rr, rg, rb = opts.iconColor[1], opts.iconColor[2], opts.iconColor[3]
        elseif hl then rr, rg, rb = cr, cg, cb end
        t.ring:SetVertexColor(rr, rg, rb, 1)
    end
    if opts.iconColor then t.iconBorder:SetVertexColor(opts.iconColor[1], opts.iconColor[2], opts.iconColor[3])
    elseif hl then t.iconBorder:SetVertexColor(cr, cg, cb)
    else t.iconBorder:SetVertexColor(Theme.Color("borderDim")) end

    -- kicker (+ count of merged toasts), time, type glyph
    local kicker = ns.Upper(opts.kicker or title or ns.title)
    if (t.count or 1) > 1 then kicker = kicker .. "  " .. Theme.HexColor("text", "×" .. t.count) end
    t.kicker:SetText(kicker)
    if not textLook(t.kicker, "title", Theme.Font(false), Theme.FontSize(10)) then
        if hl then t.kicker:SetTextColor(cr, cg, cb) else t.kicker:SetTextColor(Theme.Color("accent")) end
    end
    t.kicker:ClearAllPoints()
    t.kicker:SetPoint("TOPLEFT", t.iconBorder, "TOPRIGHT", compact and 9 or 10, compact and -1 or -1)
    t.when:SetText(opts.when or "")
    t.when:ClearAllPoints()
    t.glyph:ClearAllPoints()
    local glyphSize = compact and 12 or 20
    t.glyph:SetSize(glyphSize, glyphSize)
    t.glyph:SetPoint("TOPRIGHT", -26, compact and -7 or -9)
    if opts.glyph then
        Theme.SetIcon(t.glyph, opts.glyph)
        if hl then t.glyph:SetVertexColor(cr, cg, cb)
        elseif compact then t.glyph:SetVertexColor(Theme.Color("muted"))
        else t.glyph:SetVertexColor(Theme.Color("accent")) end
        t.glyph:Show()
        t.when:SetPoint("RIGHT", t.glyph, "LEFT", -6, 0)
    else
        t.glyph:Hide()
        t.when:SetPoint("TOPRIGHT", -26, -10)
    end

    -- the click: a reaction (GZ, Welcome …) or opening something; the hint line says which
    t.action = opts.action
    t.reaction = (opts.action and (opts.reaction or opts.button or opts.react)) and true or false
    t.sent = nil
    local hint = opts.action and opts.actionText or nil
    t.hint:SetText(hint or "")
    t.hint:ClearAllPoints()
    local left = pad + iconSize + (compact and 9 or 10)
    local textW = w - left - (compact and 14 or 20)
    local hintW = 0
    if hint and compact then
        -- compact: the hint sits on the kicker line, left of the type glyph
        hintW = math.min(math.floor(w * 0.45), math.ceil(t.hint:GetStringWidth() or 0) + 2)
        t.hint:SetWidth(hintW)
        if opts.glyph then t.hint:SetPoint("RIGHT", t.glyph, "LEFT", -6, 0)
        else t.hint:SetPoint("TOPRIGHT", t, "TOPRIGHT", -26, -9) end
    end
    t.kicker:SetWidth(math.max(40, w - left - 60 - (hintW > 0 and hintW + 6 or 0)))

    -- main text: big font on highlight cards; long texts (announcements) wrap up to opts.wrap lines
    local main = t.text
    if not textLook(main, "text", Theme.Font(not compact), Theme.FontSize(hl and 17 or (compact and 13 or 15))) then
        main:SetTextColor(Theme.Color("text"))
    end
    local wrap = (not compact) and tonumber(opts.wrap) or nil
    main:SetWordWrap(wrap ~= nil)
    if main.SetMaxLines then main:SetMaxLines(wrap or 0) end
    main:ClearAllPoints()
    main:SetPoint("TOPLEFT", t.kicker, "BOTTOMLEFT", 0, compact and -3 or -4)
    main:SetWidth(textW)
    main:SetText(text or "")
    local lineH = hl and 20 or (compact and 16 or 18)
    -- own text sizes ("⋮"): the lines grow with them
    local textSize, ownText = UI.ToastTextSize("text", 0)
    local kickSize, ownKick = UI.ToastTextSize("title", 0)
    if ownText then lineH = textSize + 3 end
    local kickH = ownKick and (kickSize + 2) or 12
    local textH = lineH
    if wrap then
        local h = ns.Call(main.GetStringHeight, main)
        if ns.Num(h) and h > 0 then textH = math.min(math.max(lineH, math.ceil(h)), wrap * lineH) end
    end

    -- detail lines under the text (not in the compact look: they stay in the hover tooltip)
    local lines = compact and {} or (opts.lines or (opts.sub and opts.sub ~= "" and { opts.sub }) or {})
    local y = -pad - kickH - 4 - textH   -- kicker + text
    local prev = main
    local detailW = w - left - 14
    for i, l in ipairs(lines) do
        local fs = t.lines[i]
        if not fs then fs = UI.Text(t, 11, "textDim"); t.lines[i] = fs end
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -5 or -3)
        fs:SetWidth(detailW)
        fs:SetWordWrap(false)
        fs:SetText(l)
        fs:Show()
        prev = fs
        y = y - 15
    end
    for i = #lines + 1, #t.lines do t.lines[i]:Hide() end
    -- class icons (e.g. the guild members at a boss kill); big groups as a class bar
    local classes = (not compact) and opts.classes or nil
    local n = classRow(t, classes)
    if t.comp then t.comp:Hide() end
    if classes and #classes > GROUP_ICONS then
        classBar(t, classes, prev, w - left - 14)
        if t.more then t.more:SetText("") end
        y = y - 18
    elseif n > 0 then
        for i = 1, n do
            t.classes[i]:ClearAllPoints()
            t.classes[i]:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", (i - 1) * 16, -5)
        end
        t.more:ClearAllPoints()
        t.more:SetPoint("LEFT", t.classes[n], "RIGHT", 4, 0)
        y = y - 18
    elseif t.more then
        t.more:SetText("")
    end
    local h
    if compact then
        h = math.max(46, pad + iconSize + pad + BAR_H)
        if ownText or ownKick then h = math.max(h, pad + kickH + 3 + lineH + pad + BAR_H) end
    else
        h = math.max(hl and 76 or 62, -y + 14)
        if hint then
            t.hint:SetWidth(w - left - 14)
            t.hint:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -10, BAR_H + 6)
            h = h + 14
        end
    end
    t.asks = opts.buttons ~= nil
    for i = 1, math.max(#(opts.buttons or {}), #(t.btns or {})) do
        local def = opts.buttons and opts.buttons[i]
        t.btns = t.btns or {}
        local b = t.btns[i]
        if def and not b then
            b = UI.Button(t, "", 100, 24, function(self) local fn = self.run; dismiss(t); if fn then ns.Safe(fn) end end)
            if i == 1 then UI.AccentButton(b) end
            t.btns[i] = b
        end
        if b then b:SetShown(def ~= nil) end
        if def then
            local room = w - left - 12
            b.run = def[2]
            b:SetText(def[1])
            b:SetWidth(#opts.buttons == 1 and room or i == 1 and math.floor(room * 0.62) or math.floor(room * 0.38) - 8)
            b:ClearAllPoints()
            if i == 1 then b:SetPoint("BOTTOMLEFT", left, BAR_H + 9) else b:SetPoint("LEFT", t.btns[i - 1], "RIGHT", 8, 0) end
        end
    end
    if opts.buttons then h = h + 32 end
    t:SetHeight(h)
    -- the logo as a faint watermark on the right (card and highlight)
    t.mark:SetShown(not compact)
    if not compact then
        t.mark:ClearAllPoints()
        t.mark:SetSize(h * 1.25, h * 1.25)
        t.mark:SetPoint("RIGHT", t, "RIGHT", h * 0.3, 0)
        if hl then t.mark:SetVertexColor(cr, cg, cb) else t.mark:SetVertexColor(1, 1, 1) end
        t.mark:SetAlpha(hl and 0.10 or 0.05)
    end
    paintBar(t)
    t.bar:SetWidth(w - 2)
    setFx(t, opts, iconSize)
    return t
end

-- a toast that stays inside another frame (settings preview, setup assistant): no timer, no click
function UI.ToastPreview(parent)
    local t = make()
    ns.OnUpdate(t, "Toast.lua:787", nil)
    t:SetScript("OnHide", function(self) stopFx(self) end)
    t:SetScript("OnMouseUp", nil)
    t:SetScript("OnEnter", nil)
    t:SetScript("OnLeave", nil)
    t.isPreview = true
    t.closeX:Hide()
    t:SetParent(parent)
    t:SetFrameStrata(parent:GetFrameStrata())
    t:SetFrameLevel(parent:GetFrameLevel() + 5)
    Theme.OnApply(function() paintBar(t) end)
    return t
end

---------------------------------------------------------------------------
-- Stack preview: real toasts (sample data) and the docked quick actions in
-- the current layout, scaled to fit the frame. pv:Update(kinds, o)
--   kinds: notification types to show (Notify.SampleToast), o.qbList: quick
--   actions sample lines, o.replay: restart the effects
---------------------------------------------------------------------------
function UI.StackPreview(parent)
    local pv = CreateFrame("Frame", nil, parent)
    -- (never past its box: toasts that grow after the fit stay inside)
    if pv.SetClipsChildren then pv:SetClipsChildren(true) end
    pv.lgScrolls = true   -- (the look check: cut here on purpose)
    pv.stage = CreateFrame("Frame", nil, pv)
    pv.stage:SetSize(10, 10)
    pv.qb = CreateFrame("Frame", nil, pv.stage)
    pv.toasts = {}
    function pv:Update(kinds, o)
        o = o or {}
        local Notify, QB = ns.Notify, ns.QuickBar
        if not Notify then return end
        local ts = UI.ToastScale()
        local spacing = UI.ToastSpacing()
        local dir = UI.ToastGrow()
        local toastsOn = ns.Database.Settings().toasts ~= false and not o.noToasts
        local maxN = math.min(UI.ToastMax(), o.max or 3, #kinds)
        local count = toastsOn and maxN or 0
        local toastH = 0
        for i = 1, count do
            local t = self.toasts[i]
            if not t then t = UI.ToastPreview(self.stage); self.toasts[i] = t end
            local title, text, icon, topts = Notify.SampleToast(kinds[i])
            topts.replay = o.replay
            UI.ToastFill(t, title, text, icon, topts)
            t:SetScale(ts)
            t:Show()
            toastH = toastH + (t:GetHeight() or 0) * ts + (i > 1 and spacing * ts or 0)
        end
        for i = count + 1, #self.toasts do self.toasts[i]:Hide() end
        -- quick actions: shown when they share the anchor (or o.qbAlways)
        local q = QB and QB.Settings()
        local showQB = q and q.enabled and o.qb ~= false and (UI.ToastStackDocked() or o.qbAlways)
        local qH, qW = 0, 0
        if showQB then
            local rows, w, h = QB.PreviewRows(self.qb, o.qbList or QB.SampleLines(1), self.qbRows, nil, o.qbLayout)
            self.qbRows = rows
            self.qb:SetScale(q.scale or 1)
            self.qb:SetSize(w, h)
            qW, qH = w * (q.scale or 1), h * (q.scale or 1)
            self.qb:Show()
        else
            self.qb:Hide()
        end
        local cfg = stackCfg()
        local tOff, qOff = UI.StackSlots(toastH, qH, { docked = showQB, order = cfg.order, gap = cfg.gap }, dir)
        local total = math.max(1, tOff + toastH, (qOff or 0) + qH)
        local width = math.max(1, count > 0 and UI.ToastWidth() * ts or 0, qW)
        self.stage:SetSize(width, total)
        local yT = tOff / ts
        for i = 1, count do
            local t = self.toasts[i]
            t:ClearAllPoints()
            if dir == "up" then t:SetPoint("BOTTOM", self.stage, "BOTTOM", 0, yT)
            else t:SetPoint("TOP", self.stage, "TOP", 0, -yT) end
            yT = yT + (t:GetHeight() or 0) + spacing
        end
        if showQB then
            local s = q.scale or 1
            self.qb:ClearAllPoints()
            if dir == "up" then self.qb:SetPoint("BOTTOM", self.stage, "BOTTOM", 0, (qOff or 0) / s)
            else self.qb:SetPoint("TOP", self.stage, "TOP", 0, -(qOff or 0) / s) end
        end
        local pw = (self:GetWidth() or 0) > 0 and self:GetWidth() or (o.w or 360)
        local ph = (self:GetHeight() or 0) > 0 and self:GetHeight() or (o.h or 200)
        local fit = math.min(1, (pw - 16) / width, (ph - 16) / total)
        fit = math.max(0.2, fit)
        self.fit = fit
        self.stage:SetScale(fit)
        self.stage:ClearAllPoints()
        if dir == "up" then self.stage:SetPoint("BOTTOM", self, "BOTTOM", 0, 8 / fit)
        else self.stage:SetPoint("TOP", self, "TOP", 0, -8 / fit) end
        self.count, self.qbShown = count, showQB and true or false
        -- the toasts take their real height a frame later (wrapped text): fit once more then
        if not o.refit then
            local again = {}
            for k, v in pairs(o) do again[k] = v end
            again.refit, again.replay = true, nil
            ns.After(0, function() if self:IsVisible() then self:Update(kinds, again) end end)
        end
        return count
    end
    return pv
end

---------------------------------------------------------------------------
-- Unlock mode: sample toasts at the real anchor (they show where the stack goes)
---------------------------------------------------------------------------
local function refreshGhosts()
    ghostsOn = ns.Movers and ns.Movers.ShowSamples() and ns.Database.Settings().toasts ~= false
    if ghostsOn and ns.Notify and ns.Notify.SampleToast then
        for i, kind in ipairs({ "lvl", "first" }) do
            local g = ghosts[i]
            if not g then
                g = UI.ToastPreview(UIParent)
                g:SetFrameStrata("HIGH")
                g:EnableMouse(false)
                ghosts[i] = g
            end
            local title, text, icon, o = ns.Notify.SampleToast(kind)
            UI.ToastFill(g, title, text, icon, o)
        end
    end
    if not ghostsOn then for _, g in ipairs(ghosts) do g:Hide() end end
    layout()
end
UI.ToastGhosts = ghosts

-- anchor size and label follow the settings (width, docked quick actions)
function UI.ToastAnchor()
    local a = ns.Movers and ns.Movers.anchors and ns.Movers.anchors.toasts
    if not a then return end
    local L = ns.L
    local w = UI.ToastWidth() * UI.ToastScale()
    local docked = UI.ToastStackDocked()
    local QB = ns.QuickBar
    if docked and QB then
        local q = QB.Settings()
        w = math.max(w, (QB.BarWidth and QB.BarWidth(q) or q.width) * (q.scale or 1))
    end
    a.holder:SetSize(w, HOLDER_H)
    a.label = docked and L.NTF_STACK_MOVER or L.MOVER_TOASTS
    ns.Movers.SetDisabled("quickBar", docked)
    if ns.Movers.active then ns.Movers.Refresh() end
    if QB and QB.Layout then QB.Layout() end
    layout()
end

ns.On("PLAYER_REGEN_ENABLED", function()
    ns.After(2, function()
        -- back in a fight already: they keep waiting (UI.Toast would queue them
        -- again – an unbounded loop here was "script ran too long")
        if ns.InCombat() then return end
        local tries = #queue
        while tries > 0 and #queue > 0 and #toasts < UI.ToastMax() do
            tries = tries - 1
            UI.Toast(unpack(table.remove(queue, 1)))
        end
    end)
end)

ns.On("LG_MOVERS", function() refreshGhosts() end)

ns.On("LG_READY", function()
    local L = ns.L
    if ns.Notify and ns.Notify.MigrateStack then ns.Safe(ns.Notify.MigrateStack) end
    local function n() return ns.Notify.Settings() end
    local function changed() UI.ToastAnchor(); if ns.Notify.PreviewChanged then ns.Notify.PreviewChanged() end end
    local holder = ns.Movers.Anchor("toasts", L.MOVER_TOASTS, { "TOP", "TOP", 0, -110 }, WIDTH, HOLDER_H, nil, { icon = "newspaper",
        preview = false, padlock = false,   -- sample toasts of its own in unlock mode; toasts move with Shift
        settings = function() ns.Window.ShowSettings("notifications", L.NTF_STACK) end,
        sizes = {
            { label = L.MOVE_SCALE, min = 0.6, max = 1.6, step = 0.05, pct = true, get = UI.ToastScale,
              set = function(v) ns.Database.Settings().movers.toastScale = v; changed() end },
            { label = L.NTF_WIDTH, min = 280, max = 520, step = 10, get = UI.ToastWidth,
              set = function(v) n().width = v; changed() end },
            { label = L.NTF_SPACING, min = 0, max = 24, step = 1, get = UI.ToastSpacing,
              set = function(v) n().spacing = v; changed() end },
            { label = L.NTF_STACK_GAP, min = 0, max = 40, step = 1, get = function() return n().stack.gap end,
              set = function(v) n().stack.gap = v; changed() end },
        },
        extra = {
            { text = L.NTF_SHOW_SAMPLES, func = function() ns.Notify.ShowSamples() end },
            { text = L.NTF_QB_OPTIONS, func = function() ns.Window.ShowSettings("quick") end },
        },
        onFollow = function() layout() end,
        -- Alt + drag: the toasts on screen move the stack (they are placed, not attached)
        altFrames = function() return toasts end,
    })
    local a = ns.Movers.anchors.toasts
    -- the samples under the placeholder stay visible
    if a and a.overlay then a.overlay.fillAlpha = 0.35 end
    if holder then UI.ToastAnchor() end
end)
