-- Appearance: how every part of the addon looks and moves, laid out like the
-- UI addon's Appearance section (own code): one tab each for Motion, Theme,
-- Icons, Glows, Bars, Windows, Text and Colors. The look tabs start with a
-- preview of every module the tab reaches (UI.PreviewStrip, it stays while
-- the settings scroll), then the look rows, then one line per module: does
-- it follow the look or keep its own, and a way to its settings.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local A = {}
ns.Appearance = A

local ROLE_LABELS = {
    { "accent", "COLOR_ACCENT" }, { "text", "COLOR_TEXT" }, { "textDim", "COLOR_TEXT_DIM" }, { "muted", "COLOR_MUTED" },
    { "bg", "COLOR_BG" }, { "sidebar", "COLOR_SIDEBAR" }, { "header", "COLOR_HEADER" }, { "panel", "COLOR_PANEL" },
    { "rowAlt", "COLOR_ROW_ALT" }, { "input", "COLOR_INPUT" }, { "border", "COLOR_BORDER" }, { "borderDim", "COLOR_BORDER_DIM" },
    { "button", "COLOR_BUTTON" }, { "buttonHot", "COLOR_BUTTON_HOT" }, { "accentDim", "COLOR_ACCENT_DIM" },
    { "good", "COLOR_GOOD" }, { "warn", "COLOR_WARN" }, { "bad", "COLOR_BAD" },
}

local TABS = {
    { key = "motion", icon = "zap" }, { key = "theme", icon = "palette" }, { key = "icons", icon = "grid-3x3" },
    { key = "glows", icon = "sparkles" }, { key = "bars", icon = "sliders-horizontal" },
    { key = "windows", icon = "layout-grid" }, { key = "text", icon = "book-open" }, { key = "colors", icon = "gem" },
}

local function settings() return ns.Database.Settings() end
local function moduleOn(key) return ns.Database.ModuleOn(key) end
local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end

-- opens a module's settings (its page, and the tab when it has tabs)
function A.OpenSettings(pageKey, tab)
    if not pageKey then return end
    if ns.Window.ShowSettings then ns.Window.ShowSettings(pageKey) else ns.Window.Show(pageKey) end
    local p = ns.Window.Page(pageKey)
    if tab and p and p.ShowTab then ns.Safe(p.ShowTab, tab) end
end

---------------------------------------------------------------------------
-- Samples drawn in the previews (never module code: the preview shows what
-- the look does with them)
---------------------------------------------------------------------------
local function sampleIcon(parent, size, tex)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.edge = f:CreateTexture(nil, "BACKGROUND")
    f.edge:SetAllPoints()
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetTexture(tex)
    f.size = size
    return f
end
-- the global icon look on a sample: crop, frame thickness and frame colour
-- (r, g, b: the element's own frame colour while the look keeps it)
local function paintIcon(f, r, g, b)
    local bw = Theme.IconBorder(1) or 1
    local cr, cg, cb, ca = Theme.IconBorderColor(r or 0, g or 0, b or 0, 1)
    f.edge:SetColorTexture(cr, cg, cb, ca or 1)
    f.edge:SetShown(bw > 0)
    f.tex:ClearAllPoints()
    f.tex:SetPoint("TOPLEFT", bw, -bw)
    f.tex:SetPoint("BOTTOMRIGHT", -bw, bw)
    Theme.Crop(f.tex)
end
local function iconText(f, text, size, point, x, y, color)
    local fs = f:CreateFontString(nil, "OVERLAY")
    fs:SetPoint(point or "CENTER", x or 0, y or 0)
    f.texts = f.texts or {}
    f.texts[#f.texts + 1] = { fs = fs, size = size, text = text, color = color }
    return fs
end
local function paintTexts(f)
    for _, t in ipairs(f.texts or {}) do
        Theme.SetFontOutline(t.fs, Theme.Font(true), t.size, Theme.TextOutline(nil, "OUTLINE"))
        local txt = t.text
        if type(txt) == "function" then txt = txt() end
        t.fs:SetText(txt or "")
        local c = t.color or { 1, 1, 1 }
        t.fs:SetTextColor(c[1], c[2], c[3], 1)
    end
end
-- a row of sample icons in a preview group, under its caption
local function iconRow(g, size, list)
    local CAP = UI.PREVIEW_CAPTION_H
    g.icons = {}
    for i, it in ipairs(list) do
        local f = sampleIcon(g, size, it.tex)
        f:SetPoint("TOPLEFT", (i - 1) * (size + 4), -CAP - 2)
        if it.dim then f.tex:SetDesaturated(true); f:SetAlpha(0.5) end
        f.own = it.edge
        if it.time then iconText(f, it.time, math.max(9, math.floor(size * 0.36)), "CENTER", 0, 0, it.timeColor) end
        if it.count then iconText(f, it.count, math.max(8, math.floor(size * 0.28)), "BOTTOMRIGHT", -1, 2) end
        g.icons[i] = f
    end
    g.w, g.h = #list * size + (#list - 1) * 4, CAP + 2 + size
end
local function paintIconRow(g)
    for _, f in ipairs(g.icons or {}) do
        local e = f.own
        paintIcon(f, e and e[1], e and e[2], e and e[3])
        paintTexts(f)
    end
end
-- a sample bar: icon, fill in the bar texture, name and time
local function sampleBar(parent, w, h, o)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0, 0, 0, 0.55)
    local x = 0
    if o.icon then
        f.icon = sampleIcon(f, h, o.icon)
        f.icon:SetPoint("LEFT")
        x = h + 1
    end
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetPoint("TOPLEFT", x + 1, -1)
    f.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    f.bar:SetMinMaxValues(0, 1)
    f.bar:SetValue(o.value or 0.6)
    f.color = o.color or { 0.4, 0.7, 1 }
    if o.name then f.name = f.bar:CreateFontString(nil, "OVERLAY"); f.name:SetPoint("LEFT", 4, 0); f.nameText = o.name end
    if o.time then f.time = f.bar:CreateFontString(nil, "OVERLAY"); f.time:SetPoint("RIGHT", -4, 0); f.timeText = o.time end
    if o.mark then
        f.mark = f.bar:CreateTexture(nil, "OVERLAY")
        f.mark:SetColorTexture(0.3, 1, 0.4, 0.9)
        f.mark:SetSize(2, h)
        f.markAt = o.mark
    end
    return f
end
local function paintBar(f, ownTexture)
    f.bar:SetStatusBarTexture(Theme.BarTexture(ownTexture))
    f.bar:SetStatusBarColor(f.color[1], f.color[2], f.color[3], 1)
    if f.icon then paintIcon(f.icon) end
    local fs = math.max(9, math.floor(f:GetHeight() * 0.55))
    if f.name then
        Theme.SetFontOutline(f.name, Theme.Font(), fs, Theme.TextOutline(nil, "OUTLINE"))
        local t = f.nameText
        f.name:SetText(type(t) == "function" and t() or t)
        f.name:SetTextColor(1, 1, 1)
    end
    if f.time then
        Theme.SetFontOutline(f.time, Theme.Font(true), fs, Theme.TextOutline(nil, "OUTLINE"))
        local t = f.timeText
        f.time:SetText(type(t) == "function" and t() or t)
        f.time:SetTextColor(1, 1, 1)
    end
    if f.mark then
        f.mark:ClearAllPoints()
        f.mark:SetPoint("CENTER", f.bar, "LEFT", (f.bar:GetWidth() or 100) * f.markAt, 0)
    end
end
local function classColor(token)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if c then return { c.r, c.g, c.b } end
    return { 0.8, 0.8, 0.8 }
end
-- a time written the way the Text tab says (own: as the element writes it)
local function timeText(sec, own) return function() return Theme.FormatTime(sec) or own end end

---------------------------------------------------------------------------
-- A small window in a set of colours (theme cards, the Theme and Windows
-- previews): sidebar, header, rows, an accent button
---------------------------------------------------------------------------
local function miniWindow(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    local function tex(layer) return f:CreateTexture(nil, layer or "ARTWORK") end
    f.parts = {}
    local function part(role, t, a) f.parts[#f.parts + 1] = { t = t, role = role, a = a } return t end
    local bg = part("bg", tex("BACKGROUND")); bg:SetAllPoints()
    local sw = math.floor(w * 0.26)
    local side = part("sidebar", tex("BORDER")); side:SetPoint("TOPLEFT"); side:SetPoint("BOTTOMLEFT"); side:SetWidth(sw)
    local head = part("header", tex("BORDER")); head:SetPoint("TOPLEFT", sw, 0); head:SetPoint("TOPRIGHT"); head:SetHeight(math.floor(h * 0.18))
    local line = part("accent", tex()); line:SetPoint("TOPLEFT", head, "BOTTOMLEFT"); line:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT"); ns.UI.Hair(line)
    local title = part("text", tex()); title:SetPoint("LEFT", head, "LEFT", 6, 0); title:SetSize(math.floor(w * 0.22), 3)
    -- sidebar entries, the second one active
    for i = 1, 4 do
        local e = part(i == 2 and "accent" or "textDim", tex(), i == 2 and 1 or 0.5)
        e:SetPoint("TOPLEFT", 5, -math.floor(h * 0.22) - (i - 1) * 8)
        e:SetSize(sw - 12, 2)
    end
    -- rows on stripes
    local rowsTop = math.floor(h * 0.18) + 6
    local rowH = math.max(6, math.floor((h - rowsTop - 18) / 3))
    for i = 1, 3 do
        local s = part(i % 2 == 1 and "panel" or "rowAlt", tex("BORDER"))
        s:SetPoint("TOPLEFT", sw + 5, -(rowsTop + (i - 1) * rowH))
        s:SetPoint("TOPRIGHT", -5, -(rowsTop + (i - 1) * rowH))
        s:SetHeight(rowH)
        local t = part("text", tex(), 0.8)
        t:SetPoint("LEFT", s, "LEFT", 4, 0); t:SetSize(math.floor((w - sw) * 0.3), 2)
        local k = part(i == 1 and "accent" or "button", tex())
        k:SetPoint("RIGHT", s, "RIGHT", -4, 0); k:SetSize(math.floor((w - sw) * 0.16), math.max(3, rowH - 4))
    end
    local btn = part("accent", tex(), 0.9)
    btn:SetPoint("BOTTOMRIGHT", -5, 4); btn:SetSize(math.floor((w - sw) * 0.28), 7)
    local edge = CreateFrame("Frame", nil, f, "BackdropTemplate")
    edge:SetAllPoints()
    edge:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = 1 })
    f.edge = edge
    -- colors: a role → { r, g, b, a } table (a preset), nil: the theme in use
    function f.Paint(colors)
        for _, p in ipairs(f.parts) do
            local c = colors and colors[p.role]
            local r, g, b, a
            if c then r, g, b, a = c[1], c[2], c[3], c[4] or 1 else r, g, b, a = Theme.Color(p.role) end
            p.t:SetColorTexture(r, g, b, (a or 1) * (p.a or 1))
        end
        local bc = colors and colors.borderDim
        if bc then edge:SetBackdropBorderColor(bc[1], bc[2], bc[3], 1) else edge:SetBackdropBorderColor(Theme.Color("borderDim")) end
    end
    return f
end
A.MiniWindow = miniWindow

---------------------------------------------------------------------------
-- The line per module: status dot and word, "Open Settings"
-- mods = { { label, page, tab, own = fn() -> n (own values) or 0, on = fn() } }
---------------------------------------------------------------------------
local function perModule(form, mods, title)
    local sec = form:Section(title or L.APP_PER_MODULE)
    sec:Note(L.APP_PER_MODULE_NOTE)
    for _, m in ipairs(mods) do
        sec:Control(m.label, function(row)
            local f = CreateFrame("Frame", nil, row)
            f:SetSize(330, 28)
            local open = UI.Button(f, L.APP_OPEN_SETTINGS, 130, 26, function() A.OpenSettings(m.page, m.tab) end)
            open:SetPoint("RIGHT")
            local word = UI.Text(f, 12, "text", "RIGHT")
            word:SetPoint("RIGHT", open, "LEFT", -14, 0)
            local dot = UI.StatusDot(f)
            dot:SetPoint("RIGHT", word, "LEFT", -8, 0)
            function f:Refresh()
                local on = not m.on or m.on()
                local own = (on and m.own) and (ns.Try(m.own) or 0) or 0
                local kind, text
                if not on then kind, text = "off", L.APP_STATUS_OFF
                elseif own > 0 then kind, text = "warn", own > 1 and L.APP_STATUS_OWN_N:format(own) or L.APP_STATUS_OWN
                else kind, text = "good", L.APP_STATUS_FOLLOWS end
                dot:SetStatus(kind)
                word:SetText(text)
                local c = UI.STATUS[kind]
                word:SetTextColor(c[1], c[2], c[3])
            end
            f:Refresh()
            return f
        end, { width = 330, tip = m.tip })
    end
    return sec
end
A.PerModule = perModule

-- the cooldown displays that keep a value of their own (bars tab: texture …)
local function cdOwn(field)
    local Bars = ns.CooldownBars
    local cd = settings().cd
    if not (Bars and Bars.OwnValue and cd and cd.displays) then return 0 end
    local n = 0
    for _, d in pairs(cd.displays) do
        if type(d) == "table" and not d.temp and ns.Try(Bars.OwnValue, d, field) ~= nil then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
UI.AddPage("appearance", L.PAGE_APPEARANCE, 1.5, function(content, page)
    local theme = settings().theme
    local TD = ns.Database.DEFAULTS and ns.Database.DEFAULTS.settings.theme or {}
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
    holder:SetPoint("BOTTOMRIGHT")
    local tabs = {}
    -- the rows know their default (a dot marks changed ones)
    local function tget(key, fallback)
        return UI.WithDefault(function() local v = theme[key]; if v == nil then v = fallback end; return v end,
            function() local d = TD[key]; if d == nil then d = fallback end; return d end)
    end
    -- a change of the look: every element and the tab's preview draw again
    local function hud(form)
        return function(key)
            return function(v)
                theme[key] = v
                ns.Debounce("theme-hud", 0.15, function()
                    Theme.RefreshHud()
                    if form.strip then form.strip.Paint() end
                    form:Refresh()
                end)
            end
        end
    end

    ---------------------------------------------------------------------
    -- Motion: one card per pace, each playing its own motion
    ---------------------------------------------------------------------
    local cards = {}
    local function refreshCards() for _, c in ipairs(cards) do c.Refresh() end end
    local function choose(v)
        theme.motion = v
        refreshCards()
        if tabs.motion then tabs.motion.Refresh() end
    end
    tabs.motion = UI.SettingsPane(holder, function(form)
        local mo = form:Section(L.SET_MOTION)
        mo:Note(L.MOTION_CHOOSE .. " – " .. L.SET_MOTION_TIP, { height = 44 })
        local row = CreateFrame("Frame", nil, form.scroll)
        local CARD_H = 22 + 64 + UI.MOTION_GRID_H + 70 + 52
        for _, key in ipairs({ "off", "relaxed", "snappy" }) do
            local up = key:upper()
            local card = CreateFrame("Frame", nil, row, "BackdropTemplate")
            UI.Round(card, 3)
            card.inUse = UI.Text(row, 11, "accent", "CENTER", nil, true)
            card.inUse:SetPoint("BOTTOM", card, "TOP", 0, 6)
            card.inUse:SetText(ns.Upper(L.MOTION_IN_USE))
            card.topLine = card:CreateTexture(nil, "OVERLAY")
            card.topLine:SetColorTexture(1, 1, 1, 0.35)
            card.topLine:SetPoint("TOPLEFT", 3, 0); card.topLine:SetPoint("TOPRIGHT", -3, 0); card.topLine:SetHeight(2)
            card.title = UI.Text(card, 17, "text", "CENTER", nil, true)
            card.title:SetPoint("TOP", 0, -16)
            card.title:SetText(L["MOTION_" .. up])
            card.sub = UI.Text(card, 10, "muted", "CENTER", nil, true)
            card.sub:SetPoint("TOP", card.title, "BOTTOM", 0, -4)
            card.sub:SetText(ns.Upper(L["MOTION_" .. up .. "_SUB"]))
            local stage = CreateFrame("Frame", nil, card, "BackdropTemplate")
            UI.Round(stage, 3)
            stage:SetBackdropColor(0, 0, 0, 0.45)
            stage:SetBackdropBorderColor(1, 1, 1, 0.06)
            stage:SetPoint("TOPLEFT", 14, -64)
            stage:SetPoint("TOPRIGHT", -14, -64)
            stage:SetHeight(UI.MOTION_GRID_H)
            card.preview = UI.MotionPreview(stage, key, true)
            card.preview:SetPoint("TOPLEFT", 0, -4)
            card.preview:SetPoint("TOPRIGHT", 0, -4)
            card.desc = UI.Text(card, 11, "textDim", "CENTER")
            card.desc:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 6, -12)
            card.desc:SetPoint("TOPRIGHT", stage, "BOTTOMRIGHT", -6, -12)
            card.desc:SetWordWrap(true)
            if card.desc.SetMaxLines then card.desc:SetMaxLines(3) end
            card.desc:SetText(L["MOTION_" .. up .. "_DESC"])
            card.use = UI.Button(card, L.MOTION_USE, 120, 32, function() choose(key) end)
            card.use:SetPoint("BOTTOMLEFT", 14, 14)
            card.use:SetPoint("BOTTOMRIGHT", -14, 14)
            function card.Refresh()
                local on = UI.Motion.Preset() == key
                local r, g, b = Theme.Color("accent")
                card:SetBackdropColor(UI.LOOK.dark[1], UI.LOOK.dark[2], UI.LOOK.dark[3], 0.9)
                if on then card:SetBackdropBorderColor(r, g, b, 1) else card:SetBackdropBorderColor(1, 1, 1, 0.12) end
                card.inUse:SetShown(on)
                card.topLine:SetShown(not on)
                card.title:SetTextColor(Theme.Color(on and "accent" or "text"))
                card.sub:SetTextColor(Theme.Color(on and "accent" or "muted"))
                card.use:SetText(on and L.MOTION_IN_USE or L.MOTION_USE)
                card.use.lgAccent = on
                card.use:SetEnabled(not on)
                UI.PaintButton(card.use, false)
            end
            card.Refresh()
            cards[#cards + 1] = card
        end
        local function place()
            local w = row:GetWidth() or 0
            if w <= 0 then return end
            local cw = (w - 2 * 14) / 3
            for i, card in ipairs(cards) do
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * (cw + 14), -22)
                card:SetSize(cw, CARD_H - 22)
            end
        end
        row:SetScript("OnSizeChanged", place)
        mo:Custom(row, CARD_H + 8)
    end)

    ---------------------------------------------------------------------
    -- Theme: the look in use large, then one card per theme
    ---------------------------------------------------------------------
    local themeCards = {}
    tabs.theme = UI.SettingsPane(holder, function(form)
        -- left: the look (Modern / Classic), right: the theme in use
        local presetOf = {}
        for _, p in ipairs(Theme.PRESETS) do presetOf[p.key] = p end
        UI.PreviewStrip(form, 150, function(add)
            local look = add(L.APP_PV_THEME_LOOK)
            look.choices = {}
            local CW, CH = 150, 84
            for i, st in ipairs({ { key = "modern", text = L.APP_LOOK_MODERN }, { key = "classic", text = L.APP_LOOK_CLASSIC } }) do
                local b = CreateFrame("Button", nil, look)
                b:SetSize(CW + 8, CH + 8 + 20)
                b:SetPoint("TOPLEFT", (i - 1) * (CW + 20), -UI.PREVIEW_CAPTION_H - 2)
                UI.Round(b, 3)
                b.win = miniWindow(b, CW, CH)
                b.win:SetPoint("TOP", 0, -4)
                b.name = UI.Text(b, 12, "text", "CENTER", nil, true)
                b.name:SetPoint("BOTTOM", 0, 5)
                b.name:SetText(st.text)
                b.key = st.key
                b:SetScript("OnClick", function() Theme.SetStyle(st.key); A.RefreshAll() end)
                b:SetScript("OnEnter", function(self) self.hot = true; if look.PaintChoices then look.PaintChoices() end end)
                b:SetScript("OnLeave", function(self) self.hot = false; if look.PaintChoices then look.PaintChoices() end end)
                look.choices[i] = b
            end
            function look.PaintChoices()
                local style = Theme.Style()
                local r, g, bl = Theme.Color("accent")
                UI.painting = true
                for _, b in ipairs(look.choices) do
                    local on = b.key == style
                    b:SetBackdropColor(UI.LOOK.dark[1], UI.LOOK.dark[2], UI.LOOK.dark[3], 0.9)
                    if on then b:SetBackdropBorderColor(r, g, bl, 1)
                    elseif b.hot then b:SetBackdropBorderColor(1, 1, 1, 0.35)
                    else b:SetBackdropBorderColor(1, 1, 1, 0.12) end
                    b.name:SetTextColor(on and r or 0.85, on and g or 0.85, on and bl or 0.85)
                end
                UI.painting = false
            end
            look.w, look.h = 2 * CW + 28, UI.PREVIEW_CAPTION_H + 2 + CH + 28
            local g = add(L.APP_PV_THEME_IN_USE)
            g.win = miniWindow(g, 300, 112)
            g.win:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 2)
            g.w, g.h = 300, UI.PREVIEW_CAPTION_H + 2 + 112
        end, function(groups)
            local look = groups[1]
            look.choices[1].win.Paint((presetOf[Theme.ModernPreset()] or presetOf[Theme.DEFAULT]).colors)
            look.choices[2].win.Paint(presetOf.classic.colors)
            look.PaintChoices()
            groups[2].win.Paint(nil)
        end)
        local sec = form:Section(L.APP_THEMES)
        local grid = CreateFrame("Frame", nil, form.scroll)
        local CARD_W_MIN, CARD_H, GAP = 190, 218, 14
        local function themeCard(p)
            local card = CreateFrame("Button", nil, grid, "BackdropTemplate")
            UI.Round(card, 3)
            card.inUse = UI.Text(card, 10, "accent", "CENTER", nil, true)
            card.inUse:SetPoint("TOP", 0, -8)
            card.inUse:SetText(ns.Upper(L.MOTION_IN_USE))
            card.title = UI.Text(card, 15, "text", "CENTER", nil, true)
            card.title:SetPoint("TOP", 0, -24)
            card.title:SetText(p.name)
            card.sub = UI.Text(card, 10, "muted", "CENTER")
            card.sub:SetPoint("TOP", card.title, "BOTTOM", 0, -3)
            card.sub:SetText(p.desc or "")
            card.win = miniWindow(card, 150, 76)
            card.win:SetPoint("TOP", 0, -64)
            card.use = UI.Button(card, L.MOTION_USE, 120, 28, function() Theme.SetPreset(p.key); A.RefreshAll() end)
            card.use:SetPoint("BOTTOMLEFT", 12, 12)
            card.use:SetPoint("BOTTOMRIGHT", -12, 12)
            card:SetScript("OnClick", function() Theme.SetPreset(p.key); A.RefreshAll() end)
            function card.Refresh()
                local on = Theme.ActiveKey() == p.key
                local r, g, b = Theme.Color("accent")
                card:SetBackdropColor(UI.LOOK.dark[1], UI.LOOK.dark[2], UI.LOOK.dark[3], 0.9)
                if on then card:SetBackdropBorderColor(r, g, b, 1) else card:SetBackdropBorderColor(1, 1, 1, 0.12) end
                card.inUse:SetShown(on)
                local a = p.colors and p.colors.accent
                card.title:SetTextColor(on and r or 0.85, on and g or 0.85, on and b or 0.85)
                if a then card.sub:SetTextColor(a[1], a[2], a[3], 0.8) end
                card.win.Paint(p.colors)
                card.use:SetText(on and L.MOTION_IN_USE or L.MOTION_USE)
                card.use.lgAccent = on
                card.use:SetEnabled(not on)
                UI.PaintButton(card.use, false)
            end
            return card
        end
        local function rebuild()
            -- the colourways (Classic is picked above, as a look of its own)
            local list = {}
            for _, p in ipairs(Theme.Presets()) do if not p.classic then list[#list + 1] = p end end
            for i, p in ipairs(list) do
                local c = themeCards[i]
                if not c or c.key ~= p.key then
                    if c then c:Hide() end
                    c = themeCard(p)
                    c.key = p.key
                    themeCards[i] = c
                end
                c:Show()
                c.Refresh()
            end
            for i = #list + 1, #themeCards do themeCards[i]:Hide() end
            return #list
        end
        local n = rebuild()
        local function place(w, inForm)
            w = w or grid:GetWidth() or 0
            if w <= 0 then return end
            local per = math.max(1, math.min(4, math.floor((w + GAP) / (CARD_W_MIN + GAP))))
            local cw = (w - (per - 1) * GAP) / per
            local shown = 0
            for _, c in ipairs(themeCards) do
                if c:IsShown() then
                    local col, row = shown % per, math.floor(shown / per)
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", grid, "TOPLEFT", col * (cw + GAP), -row * (CARD_H + GAP))
                    c:SetSize(cw, CARD_H)
                    shown = shown + 1
                end
            end
            local rows = math.ceil(shown / per)
            local h = rows * CARD_H + (rows - 1) * GAP + 8
            if math.abs((grid:GetHeight() or 0) - h) > 1 then
                grid:SetHeight(h)
                if not inForm then form:Layout() end
            end
        end
        function grid.Fit(_, w) place(w, true) end
        sec:Custom(grid, math.ceil(n / 4) * (CARD_H + GAP))
        local more = form:Section(L.APP_THEME_MORE)
        more:Segment(L.SET_TONE, { { value = "warm", text = L.SET_TONE_WARM }, { value = "neutral", text = L.SET_TONE_NEUTRAL },
                { value = "theme", text = L.SET_TONE_THEME } },
            tget("tone", Theme.TONE_DEFAULT), function(v) theme.tone = v; Theme.Apply(); A.RefreshAll() end,
            { tip = L.SET_TONE_TIP, width = 260 })
        if Theme.EUIAvailable() then more:Note(L.SET_THEME_EUI_TIP) end
        more:Buttons({ { L.SET_RESET_COLORS, function() Theme.SetPreset(Theme.ActiveKey()); A.RefreshAll() end, width = 220, icon = "rotate-ccw" } })
        function form.extraRefresh() rebuild(); place() end
    end)

    ---------------------------------------------------------------------
    -- Icons
    ---------------------------------------------------------------------
    tabs.icons = UI.SettingsPane(holder, function(form)
        local set = hud(form)
        UI.PreviewStrip(form, 100, function(add)
            local db = add(L.QOL_DB)
            iconRow(db, 30, { { tex = 132363, time = timeText(12, "12"), count = "5" }, { tex = 136033, time = timeText(28, "28") },
                { tex = 136130, dim = true }, { tex = 136105, time = timeText(3, "3"), timeColor = { 1, 0.3, 0.2 } } })
            db.mod = "qol"
            local buffs = add(L.APP_PV_BUFFS)
            iconRow(buffs, 30, { { tex = 135987, time = timeText(95, "1m") }, { tex = 136090, time = timeText(14, "14") }, { tex = 135932, time = timeText(41, "41") } })
            buffs.mod = "cooldowns"
            local items = add(L.QOL_IT)
            iconRow(items, 34, { { tex = 133441 }, { tex = 133453, time = timeText(83, "1:23"), timeColor = { 1, 1, 1 } } })
            items.mod = "qol"
        end, function(groups)
            for _, g in ipairs(groups) do
                g.on = moduleOn(g.mod)
                paintIconRow(g)
            end
        end)
        local look = form:Section(L.APP_ICON_LOOK)
        look:Slider(L.HUD_ICON_CROP, 0, 0.3, 0.01, tget("iconCrop", 0.08), set("iconCrop"),
            { fmt = pct, tip = L.HUD_ICON_CROP_TIP })
        look:Slider(L.HUD_ICON_BORDER, -1, 4, 1, UI.WithDefault(function() return theme.iconBorder or -1 end, function() return -1 end),
            function(v) set("iconBorder")(v >= 0 and v or nil) end,
            { fmt = function(v) return v < 0 and L.HUD_OWN or ("%d px"):format(v) end })
        look:Segment(L.HUD_ICON_COLOR, { { value = "auto", text = L.HUD_OWN }, { value = "black", text = L.HUD_BLACK },
                { value = "accent", text = L.HUD_ACCENT }, { value = "class", text = L.HUD_CLASS } },
            tget("iconBorderColor", "auto"), set("iconBorderColor"), { tip = L.HUD_ICON_COLOR_TIP, width = 320 })
        look:Note(L.APP_ICON_NOTE)
        perModule(form, {
            { label = L.QOL_DB, page = "qol", tab = "debuffs", on = function() return moduleOn("qol") end },
            { label = L.QOL_IT, page = "qol", tab = "items", on = function() return moduleOn("qol") end },
            { label = L.APP_PV_BUFFS, page = "cooldowns", on = function() return moduleOn("cooldowns") end },
            { label = L.APP_CD_DISPLAYS, page = "cooldowns", on = function() return moduleOn("cooldowns") end,
              own = function() return cdOwn("iconZoom") end, tip = L.APP_CD_OWN_TIP },
        })
    end)

    ---------------------------------------------------------------------
    -- Glows (Modules/AppearanceGlows.lua)
    ---------------------------------------------------------------------
    tabs.glows = UI.SettingsPane(holder, function(form) ns.Safe(A.BuildGlows, form) end)

    ---------------------------------------------------------------------
    -- Bars
    ---------------------------------------------------------------------
    tabs.bars = UI.SettingsPane(holder, function(form)
        local set = hud(form)
        UI.PreviewStrip(form, 100, function(add)
            local cd = add(L.APP_CD_DISPLAYS)
            cd.bars = {
                sampleBar(cd, 180, 18, { icon = 135871, name = "Shield Wall", time = timeText(134, "2:14"), value = 0.7, color = classColor("WARRIOR") }),
                sampleBar(cd, 180, 18, { icon = 135928, name = "Divine Protection", time = timeText(38, "38"), value = 0.35, color = classColor("PALADIN") }),
            }
            for i, b in ipairs(cd.bars) do b:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 2 - (i - 1) * 21) end
            cd.w, cd.h = 180, UI.PREVIEW_CAPTION_H + 2 + 39
            cd.mod = "cooldowns"
            local mana = add(L.QOL_MANA)
            mana.bars = {
                sampleBar(mana, 150, 14, { name = "Elune", time = "82%", value = 0.82, color = { 0.2, 0.5, 1 } }),
                sampleBar(mana, 150, 14, { name = "Thrall", time = "41%", value = 0.41, color = { 0.2, 0.5, 1 } }),
            }
            for i, b in ipairs(mana.bars) do b:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 2 - (i - 1) * 17) end
            mana.w, mana.h = 150, UI.PREVIEW_CAPTION_H + 2 + 31
            mana.mod = "qol"
            local lava = add(L.APP_PV_LAVA)
            lava.bars = { sampleBar(lava, 160, 16, { name = L.APP_PV_LAVA_TICK, time = "1.2", value = 0.55, color = { 1, 0.45, 0.1 }, mark = 0.8 }) }
            lava.bars[1]:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 2)
            lava.w, lava.h = 160, UI.PREVIEW_CAPTION_H + 2 + 16
            lava.mod = "qol"
        end, function(groups)
            for _, g in ipairs(groups) do
                g.on = moduleOn(g.mod)
                for _, b in ipairs(g.bars) do paintBar(b) end
            end
        end)
        local look = form:Section(L.APP_BAR_LOOK)
        look:Dropdown(L.HUD_BAR_TEXTURE, function()
            local out = { { value = "", text = L.HUD_OWN } }
            for _, t in ipairs(Theme.Textures()) do out[#out + 1] = t end
            return out
        end, tget("barTexture", ""), function(v) set("barTexture")(v ~= "" and v or nil) end, { tip = L.HUD_BAR_TIP })
        perModule(form, {
            { label = L.APP_CD_DISPLAYS, page = "cooldowns", on = function() return moduleOn("cooldowns") end,
              own = function() return cdOwn("texture") end, tip = L.APP_CD_OWN_TIP },
            { label = L.QOL_MANA, page = "qol", tab = "mana", on = function() return moduleOn("qol") end },
            { label = L.APP_PV_LAVA, page = "qol", tab = "lava", on = function() return moduleOn("qol") end },
        })
    end)

    ---------------------------------------------------------------------
    -- Windows
    ---------------------------------------------------------------------
    tabs.windows = UI.SettingsPane(holder, function(form)
        UI.PreviewStrip(form, 110, function(add)
            local m = add(L.APP_PV_MAIN)
            m.win = miniWindow(m, 170, 74)
            m.win:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 2)
            m.w, m.h = 170, UI.PREVIEW_CAPTION_H + 2 + 74
            local t = add(L.APP_PV_TOAST)
            t.box = CreateFrame("Frame", nil, t, "BackdropTemplate")
            t.box:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 2)
            t.box:SetSize(170, 52)
            t.box:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
            t.title = UI.Text(t.box, 12, "accent"); t.title:SetPoint("TOPLEFT", 10, -9); t.title:SetText(L.APP_PV_TOAST_TITLE)
            t.text = UI.Text(t.box, 11, "textDim"); t.text:SetPoint("TOPLEFT", 10, -27); t.text:SetText(L.APP_PV_TOAST_TEXT)
            t.w, t.h = 170, UI.PREVIEW_CAPTION_H + 2 + 52
            local p = add(L.APP_PV_POPUP)
            p.box = CreateFrame("Frame", nil, p, "BackdropTemplate")
            p.box:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 2)
            p.box:SetSize(160, 58)
            p.box:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
            p.title = UI.Text(p.box, 11, "text"); p.title:SetPoint("TOPLEFT", 9, -8); p.title:SetText(L.APP_PV_POPUP_TITLE)
            p.btns = {}
            for i, txt in ipairs({ L.APP_PV_NEED, L.APP_PV_PASS }) do
                local b = CreateFrame("Frame", nil, p.box, "BackdropTemplate")
                b:SetSize(66, 18)
                b:SetPoint("BOTTOMLEFT", 9 + (i - 1) * 74, 9)
                b:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
                b.fs = UI.Text(b, 10, "text", "CENTER"); b.fs:SetPoint("CENTER"); b.fs:SetText(txt)
                b.accent = i == 1
                p.btns[i] = b
            end
            p.w, p.h = 160, UI.PREVIEW_CAPTION_H + 2 + 58
        end, function(groups)
            local a = theme.windowAlpha or 1
            groups[1].win.Paint(nil)
            groups[1].win:SetAlpha(a)
            local function boxPaint(box, edgeRole)
                local r, g, b = Theme.Color("panel")
                box:SetBackdropColor(r, g, b, 0.96)
                box:SetBackdropBorderColor(Theme.Color(edgeRole))
            end
            boxPaint(groups[2].box, "accent")
            groups[2].title:SetTextColor(Theme.Color("accent"))
            boxPaint(groups[3].box, "borderDim")
            for _, b in ipairs(groups[3].btns) do
                local r, g, bb = Theme.Color(b.accent and "accent" or "button")
                b:SetBackdropColor(r, g, bb, b.accent and 0.25 or 1)
                b:SetBackdropBorderColor(Theme.Color(b.accent and "accent" or "borderDim"))
            end
        end)
        local w = form:Section(L.APP_WINDOW_LOOK)
        local scaleSl
        scaleSl = w:Slider(L.SCALE, 0.75, 2, 0.05, tget("windowScale"),
            function(v)
                theme.windowScale = math.min(v, ns.Window.MaxScale())
                ns.Window.ApplyLook(scaleSl)
                local hs = _G.LiebeGruesseMainWindow and _G.LiebeGruesseMainWindow.scaleSlider
                if hs then hs:Refresh() end
            end,
            { defer = "drag", fmt = pct, tip = L.SCALE_SHIFT_TIP })
        w:Slider(L.OPACITY, 0.3, 1, 0.05, tget("windowAlpha"),
            function(v) theme.windowAlpha = v; ns.Window.ApplyLook(); if form.strip then form.strip.Paint() end end, { fmt = pct })
        w:Toggle(L.SET_HEADER_MAPS, UI.WithDefault(function() return theme.headerMaps ~= false end, function() return true end),
            function(v) theme.headerMaps = v; ns.Window.UpdateMap() end, { tip = L.SET_HEADER_MAPS_TIP })
    end)

    ---------------------------------------------------------------------
    -- Text
    ---------------------------------------------------------------------
    tabs.text = UI.SettingsPane(holder, function(form)
        local set = hud(form)
        UI.PreviewStrip(form, 110, function(add)
            local w = add(L.APP_PV_WINDOW_TEXT)
            w.head = UI.Text(w, 16, "text", nil, nil, true); w.head:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 4)
            w.head:SetText(L.APP_PV_TEXT_HEAD)
            w.body = UI.Text(w, 12, "textDim"); w.body:SetPoint("TOPLEFT", w.head, "BOTTOMLEFT", 0, -6)
            w.body:SetText(L.APP_PV_TEXT_BODY)
            w.muted = UI.Text(w, 11, "muted"); w.muted:SetPoint("TOPLEFT", w.body, "BOTTOMLEFT", 0, -4)
            w.muted:SetText(L.APP_PV_TEXT_MUTED)
            w.w, w.h = 200, UI.PREVIEW_CAPTION_H + 70
            local s = add(L.APP_PV_SCREEN_TEXT)
            s.big = s:CreateFontString(nil, "OVERLAY"); s.big:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 4)
            s.small = s:CreateFontString(nil, "OVERLAY"); s.small:SetPoint("TOPLEFT", s.big, "BOTTOMLEFT", 0, -6)
            s.w, s.h = 180, UI.PREVIEW_CAPTION_H + 60
            local t = add(L.HUD_TIME)
            t.lines = {}
            for i, sec in ipairs({ 4032, 272, 41 }) do
                local fs = t:CreateFontString(nil, "OVERLAY")
                fs:SetPoint("TOPLEFT", 0, -UI.PREVIEW_CAPTION_H - 4 - (i - 1) * 18)
                t.lines[i] = { fs = fs, sec = sec }
            end
            t.w, t.h = 110, UI.PREVIEW_CAPTION_H + 58
        end, function(groups)
            local s = groups[2]
            local outline = Theme.TextOutline(nil, "OUTLINE")
            Theme.SetFontOutline(s.big, Theme.Font(true), 22, outline)
            s.big:SetText(L.APP_PV_SCREEN_BIG); s.big:SetTextColor(1, 0.82, 0.25)
            Theme.SetFontOutline(s.small, Theme.Font(), 13, outline)
            s.small:SetText(L.APP_PV_SCREEN_SMALL); s.small:SetTextColor(1, 1, 1)
            for _, l in ipairs(groups[3].lines) do
                Theme.SetFontOutline(l.fs, Theme.Font(true), 14, outline)
                l.fs:SetText(Theme.FormatTime(l.sec) or (l.sec >= 3600 and "1h" or l.sec >= 60 and ("%dm"):format(math.floor(l.sec / 60 + 0.5)) or tostring(l.sec)))
                l.fs:SetTextColor(1, 1, 1)
            end
        end)
        local f = form:Section(L.APP_FONTS)
        f:Dropdown(L.FONT, function() return Theme.Fonts() end, tget("font"),
            function(v) theme.font = v; Theme.Apply(); if form.strip then form.strip.Paint() end end)
        f:Segment(L.SET_FONT_WEIGHT, { { value = "normal", text = L.SET_WEIGHT_NORMAL }, { value = "strong", text = L.SET_WEIGHT_STRONG }, { value = "bold", text = L.SET_WEIGHT_BOLD } },
            tget("weight", "strong"), function(v) theme.weight = v; Theme.Apply(); if form.strip then form.strip.Paint() end end,
            { tip = L.SET_WEIGHT_TIP, show = function() return theme.font == "Barlow" or (theme.font == "Expressway" and not Theme.HasExpressway()) end })
        f:Slider(L.SET_FONT_SCALE, 0.8, 1.4, 0.05, tget("fontScale"),
            function(v) theme.fontScale = v; ns.Debounce("theme-font", 0.25, function() Theme.Apply(true) end) end,
            { defer = true, fmt = pct })
        local o = form:Section(L.APP_SCREEN_TEXT)
        o:Segment(L.HUD_OUTLINE, { { value = "auto", text = L.HUD_OWN }, { value = "OUTLINE", text = L.HUD_OUTLINE_THIN }, { value = "THICKOUTLINE", text = L.HUD_OUTLINE_THICK },
                { value = "SHADOW", text = L.HUD_OUTLINE_SHADOW }, { value = "NONE", text = L.HUD_OUTLINE_NONE } },
            tget("hudOutline", "auto"), set("hudOutline"), { tip = L.HUD_OUTLINE_TIP, width = 380 })
        o:Segment(L.HUD_TIME, { { value = "auto", text = L.HUD_OWN }, { value = "short", text = "5m · 42s" },
                { value = "clock", text = "5:03" }, { value = "long", text = "5m 3s" } },
            tget("timeFormat", "auto"), set("timeFormat"), { tip = L.HUD_TIME_TIP, width = 320 })
        o:Note(L.HUD_NOTE)
    end)

    ---------------------------------------------------------------------
    -- Colors
    ---------------------------------------------------------------------
    tabs.colors = UI.SettingsPane(holder, function(form)
        local GROUPS = {
            { L.APP_PV_ACCENT, { "accent", "accentDim" } },
            { L.APP_PV_SURFACES, { "bg", "sidebar", "header", "panel", "rowAlt", "input" } },
            { L.APP_PV_TEXTS, { "text", "textDim", "muted" } },
            { L.APP_PV_STATES, { "good", "warn", "bad" } },
        }
        UI.PreviewStrip(form, 80, function(add)
            for _, gdef in ipairs(GROUPS) do
                local g = add(gdef[1])
                g.sw = {}
                for i, role in ipairs(gdef[2]) do
                    local box = CreateFrame("Frame", nil, g, "BackdropTemplate")
                    box:SetSize(24, 24)
                    box:SetPoint("TOPLEFT", (i - 1) * 28, -UI.PREVIEW_CAPTION_H - 4)
                    box:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
                    box:SetBackdropBorderColor(1, 1, 1, 0.25)
                    g.sw[i] = { box = box, role = role }
                end
                g.w, g.h = #gdef[2] * 28 - 4, UI.PREVIEW_CAPTION_H + 28
            end
        end, function(groups)
            for _, g in ipairs(groups) do
                for _, s in ipairs(g.sw) do s.box:SetBackdropColor(Theme.Color(s.role)) end
            end
        end)
        local c = form:Section(L.SET_COLORS)
        c:Note(L.SET_COLORS_HINT)
        for i, entry in ipairs(ROLE_LABELS) do
            local role = entry[1]
            c:Color(L[entry[2]], function() return Theme.Color(role) end,
                function(r, g, b, a) Theme.SetColor(role, r, g, b, a); if form.strip then form.strip.Paint() end end,
                { col = (i % 2 == 1) and 1 or 2, alpha = true })
        end
        c:Buttons({ { L.SET_RESET_COLORS, function() Theme.SetPreset(Theme.ActiveKey()); A.RefreshAll() end, width = 220, icon = "rotate-ccw" } })
    end)

    ---------------------------------------------------------------------
    -- Tab bar, the line under the title per tab, search
    ---------------------------------------------------------------------
    local defs = {}
    for _, t in ipairs(TABS) do
        defs[#defs + 1] = { key = t.key, title = L["APP_TAB_" .. t.key:upper()], icon = t.icon }
    end
    local bar = UI.SubTabs(content, defs, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        tabs[key].Refresh()
        local f = tabs[key].form
        if f.extraRefresh then ns.Safe(f.extraRefresh) end
        if f.strip then f.strip.Paint() end
        if key == "motion" then refreshCards() end
        ns.Window.SetSubtitle(page, L["APP_HEAD_" .. key:upper()])
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("theme")
    for key, t in pairs(tabs) do t.form.reveal = function() bar:Select(key) end end
    page.ShowTab = function(key)
        -- the tabs of the earlier layout
        if key == "style" then key = "theme" elseif key == "hud" then key = "icons" elseif key == "window" then key = "windows" end
        if tabs[key] then bar:Select(key) end
    end
    page.Search = function(text)
        page.query = text
        return UI.TabSearch(bar, tabs, text)
    end
    -- everything the page shows drawn again (a theme change, a reset)
    function A.RefreshAll()
        for _, t in pairs(tabs) do
            if t:IsShown() then
                t.Refresh()
                if t.form.extraRefresh then ns.Safe(t.form.extraRefresh) end
                if t.form.strip then t.form.strip.Paint() end
            end
        end
        refreshCards()
    end
    page.OnShow = function()
        local t = tabs[bar.current]
        t.Refresh()
        if t.form.extraRefresh then ns.Safe(t.form.extraRefresh) end
        if t.form.strip then t.form.strip.Paint() end
        refreshCards()
        ns.Window.SetSubtitle(page, L["APP_HEAD_" .. bar.current:upper()])
    end
    A.page, A.tabs, A.bar = page, tabs, bar
end, { section = "top", icon = "palette" })
