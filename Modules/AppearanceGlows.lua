-- Appearance › Glows, laid out like the UI addon's glow page (own code):
-- a short intro, the GLOW TEMPLATE (style, colour, cog, preview and "Apply
-- to All Active Glows"), then MODULE GLOWS: one card per module with every
-- place that glows (UI/Glows.lua sites) – its glow, whether it matches the
-- template, a way to its settings and "Apply Template".
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local A = ns.Appearance
local G = ns.Glows

local HEAD_H, ROW_H, ROW_STACK_H, SUB_H, TOOLS_H = 54, 44, 78, 28, 46
local CARD_ICONS = { reminders = "lg-reminders", qol = "lg-qol", cooldowns = "lg-cooldowns" }

local function statusOf(spec)
    if not spec or not spec.style or spec.style == "none" then return "off", L.GLOW_STATUS_OFF end
    if G.Matches(spec) then return "good", L.GLOW_STATUS_MATCHES end
    return "warn", L.GLOW_STATUS_DIFFERS
end
local function isOn(site)
    local s = ns.Try(site.get)
    return s and s.style and s.style ~= "none"
end

-- every site grouped by its card, cards in their order
local function cardsNow()
    local byCard, order = {}, {}
    for _, s in ipairs(G.Sites()) do
        local c = byCard[s.card]
        if not c then
            c = { key = s.card, title = s.cardTitle or s.card, order = s.order or 99, sites = {} }
            byCard[s.card] = c
            order[#order + 1] = c
        end
        c.sites[#c.sites + 1] = s
    end
    table.sort(order, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.title < b.title end)
    return order
end

local function hideInactive(card)
    local t = ns.Database.Settings().theme
    return t.glowHideOff and t.glowHideOff[card] or false
end
local function setHideInactive(card, v)
    local t = ns.Database.Settings().theme
    t.glowHideOff = t.glowHideOff or {}
    t.glowHideOff[card] = v or nil
end
local function collapsed(card)
    local t = ns.Database.Settings().theme
    return t.glowCollapsed and t.glowCollapsed[card] or false
end
local function setCollapsed(card, v)
    local t = ns.Database.Settings().theme
    t.glowCollapsed = t.glowCollapsed or {}
    t.glowCollapsed[card] = v or nil
end

function A.BuildGlows(form)
    local cards = {}          -- card frames by key
    local refreshAll          -- forward

    ---------------------------------------------------------------------
    -- Intro
    ---------------------------------------------------------------------
    local introSec = form:Section(L.GLOW_INTRO_TITLE)
    local intro = CreateFrame("Frame", nil, form.scroll)
    intro.text = UI.Text(intro, 14, "text", "CENTER")
    intro.text:SetAlpha(0.65)
    intro.text:SetPoint("TOPLEFT", 40, -8)
    intro.text:SetPoint("TOPRIGHT", -40, -8)
    intro.text:SetWordWrap(true)
    intro.text:SetText(L.GLOW_INTRO)
    function intro.Fit(self, w)
        self.text:SetWidth(math.max(100, w - 80))
        self:SetHeight(math.ceil(self.text:GetStringHeight() or 40) + 18)
    end
    introSec:Custom(intro, 70)

    ---------------------------------------------------------------------
    -- Template: style, cog, colour trio, preview; "Apply to All"
    ---------------------------------------------------------------------
    local tplSec = form:Section(L.GLOW_TEMPLATE)
    local tplDesc = {
        get = function() return G.Template() end,
        set = function(field, v) G.TemplateW()[field] = v end,
        noNone = true,
    }
    local row = CreateFrame("Frame", nil, form.scroll)
    row.label = UI.Text(row, 13, "text")
    row.label:SetPoint("TOPLEFT", 20, -10)
    row.label:SetText(L.GLOW_STYLE)
    row.ctrl = UI.GlowControl(row, tplDesc, function() refreshAll() end)
    row.ctrl.preview:SetSize(36, 36)
    row.apply = UI.Button(row, L.GLOW_APPLY_ALL, 190, 28, function()
        local n = 0
        for _, s in ipairs(G.Sites()) do
            if isOn(s) then G.ApplyTemplate(s); n = n + 1 end
        end
        G.Changed()
        ns.Debounce("theme-hud", 0.15, Theme.RefreshHud)
        ns.Print(L.GLOW_APPLIED:format(n))
        refreshAll()
    end, "sparkles")
    row.apply:SetScript("OnEnter", function(self) UI.Tooltip(self, L.GLOW_APPLY_ALL, { L.GLOW_APPLY_ALL_TIP }) end)
    row.apply:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function row.Fit(_, w)
        -- side by side when it fits, else the button under the control
        row.ctrl:ClearAllPoints(); row.apply:ClearAllPoints()
        if w >= UI.GLOW_CONTROL_W + 190 + 120 then
            row.ctrl:SetPoint("LEFT", row, "LEFT", 120, 0)
            row.apply:SetPoint("RIGHT", -20, 0)
            row.label:ClearAllPoints(); row.label:SetPoint("LEFT", 20, 0)
            row:SetHeight(56)
        else
            row.label:ClearAllPoints(); row.label:SetPoint("TOPLEFT", 20, -12)
            row.ctrl:SetPoint("TOPRIGHT", -20, -6)
            row.apply:SetPoint("BOTTOMRIGHT", -20, 10)
            row:SetHeight(92)
        end
    end
    tplSec:Custom(row, 56)

    ---------------------------------------------------------------------
    -- Module glows: one card per module
    ---------------------------------------------------------------------
    local modSec = form:Section(L.GLOW_MODULES)
    local holder = CreateFrame("Frame", nil, form.scroll)
    holder:SetHeight(10)
    modSec:Custom(holder, 10)
    local empty = UI.Text(holder, 12, "muted", "CENTER")
    empty:SetPoint("TOP", 0, -12)
    empty:SetText(L.GLOW_NO_SITES)

    -- one place that glows: label (and what it belongs to), its glow,
    -- status, Open Settings, Apply Template
    local function siteRow(parent)
        local r = CreateFrame("Frame", nil, parent)
        r.hover = UI.Fill(r, "hover", "BACKGROUND"); r.hover:SetAllPoints(); r.hover:Hide()
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) self.hover:Show() end)
        r:SetScript("OnLeave", function(self) self.hover:Hide() end)
        r.label = UI.Text(r, 13, "text")
        r.label:SetWordWrap(false)
        r.desc = {
            get = function() return r.site and ns.Try(r.site.get) end,
            set = function(field, v) if r.site then ns.Safe(r.site.set, field, v) end end,
        }
        r.ctrl = UI.GlowControl(r, r.desc, function() refreshAll() end)
        r.applyBtn = UI.Button(r, L.GLOW_APPLY_TEMPLATE, 110, 24, function()
            if not r.site then return end
            G.ApplyTemplate(r.site)
            G.Changed()
            refreshAll()
        end)
        r.open = UI.Button(r, L.APP_OPEN_SETTINGS, 104, 24, function()
            if r.site then A.OpenSettings(r.site.page, r.site.tab) end
        end)
        r.word = UI.Text(r, 12, "text", "LEFT")
        r.word:SetWidth(78)
        r.dot = UI.StatusDot(r)
        function r.Set(site)
            r.site = site
            r.label:SetText(site.label or "")
        end
        function r.Paint()
            local kind, text = statusOf(ns.Try(r.site.get))
            r.dot:SetStatus(kind)
            r.word:SetText(text)
            local c = UI.STATUS[kind]
            r.word:SetTextColor(c[1], c[2], c[3])
            r.applyBtn:SetEnabled(kind == "warn")
            r.applyBtn:SetAlpha(kind == "warn" and 1 or 0.4)
            r.ctrl:Refresh()
        end
        -- wide: one line; narrow: the glow on a second line
        function r.Place(w)
            local stacked = w < 20 + 150 + UI.GLOW_CONTROL_W + 16 + 92 + 104 + 110 + 36
            r.stacked = stacked
            r.applyBtn:ClearAllPoints(); r.open:ClearAllPoints(); r.word:ClearAllPoints(); r.dot:ClearAllPoints()
            r.ctrl:ClearAllPoints(); r.label:ClearAllPoints()
            if stacked then
                r.label:SetPoint("TOPLEFT", 20, -14)
                r.applyBtn:SetPoint("TOPRIGHT", -16, -9)
                r.ctrl:SetPoint("BOTTOMRIGHT", -16, 8)
            else
                r.label:SetPoint("LEFT", 20, 0)
                r.applyBtn:SetPoint("RIGHT", -16, 0)
            end
            r.open:SetPoint("RIGHT", r.applyBtn, "LEFT", -8, 0)
            r.word:SetPoint("RIGHT", r.open, "LEFT", -12, 0)
            r.dot:SetPoint("RIGHT", r.word, "LEFT", -6, 0)
            if not stacked then r.ctrl:SetPoint("RIGHT", r.dot, "LEFT", -16, 0) end
            r.label:SetPoint("RIGHT", stacked and r.dot or r.ctrl, "LEFT", -12, 0)
            return stacked and ROW_STACK_H or ROW_H
        end
        return r
    end

    local function newCard(def)
        local card = CreateFrame("Frame", nil, holder, "BackdropTemplate")
        UI.Round(card, 4)
        card.key = def.key
        card.rows, card.subs = {}, {}
        local head = CreateFrame("Button", nil, card)
        head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(HEAD_H)
        head.glyph = UI.Icon(head, CARD_ICONS[def.key] or "sparkles", 18, "accent")
        head.glyph:SetPoint("LEFT", 18, 0)
        head.title = UI.Text(head, 14, "text", nil, nil, true)
        head.title:SetPoint("TOPLEFT", 50, -12)
        head.desc = UI.Text(head, 11, "text")
        head.desc:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -4)
        head.chevron = UI.Icon(head, "chevron-down", 12, "muted")
        head.chevron:SetPoint("RIGHT", -18, 0)
        head:SetScript("OnEnter", function(self) self.chevron:SetVertexColor(Theme.Color("text")) end)
        head:SetScript("OnLeave", function(self) self.chevron:SetVertexColor(Theme.Color("muted")) end)
        head:SetScript("OnClick", function()
            setCollapsed(card.key, not collapsed(card.key))
            refreshAll()
        end)
        card.head = head
        -- the tools of the card: hide inactive, apply the template to all of it
        local tools = CreateFrame("Frame", nil, card)
        tools:SetPoint("TOPLEFT", 0, -HEAD_H); tools:SetPoint("TOPRIGHT", 0, -HEAD_H); tools:SetHeight(TOOLS_H)
        tools.hide = UI.Check(tools, "", function() return hideInactive(card.key) end,
            function(v) setHideInactive(card.key, v); refreshAll() end, L.GLOW_HIDE_OFF_TIP)
        tools.hide:SetPoint("LEFT", 18, 0)
        tools.apply = UI.Button(tools, L.GLOW_APPLY_MODULE, 220, 26, function()
            for _, s in ipairs(card.sites or {}) do if isOn(s) then G.ApplyTemplate(s) end end
            G.Changed()
            refreshAll()
        end)
        tools.apply:SetPoint("RIGHT", -16, 0)
        tools.line = UI.Fill(tools, "borderDim", "ARTWORK")
        tools.line:SetPoint("BOTTOMLEFT", 16, 0); tools.line:SetPoint("BOTTOMRIGHT", -16, 0); tools.line:SetHeight(1)
        card.tools = tools
        card.title = def.title
        return card
    end

    local function subHeader(card, i)
        local s = card.subs[i]
        if not s then
            s = CreateFrame("Frame", nil, card)
            s.text = UI.Text(s, 11, "text", nil, nil, true)
            s.text:SetAlpha(0.55)
            s.text:SetPoint("LEFT", 20, -2)
            s.line = s:CreateTexture(nil, "ARTWORK")
            s.line:SetColorTexture(1, 1, 1, 0.08)
            s.line:SetHeight(1)
            s.line:SetPoint("LEFT", s.text, "RIGHT", 10, 0)
            s.line:SetPoint("RIGHT", -16, -2)
            card.subs[i] = s
        end
        return s
    end

    -- lay one card out; returns its height
    local function layoutCard(card, def, w)
        card.sites = def.sites
        local active, differ = 0, 0
        for _, s in ipairs(def.sites) do
            local kind = statusOf(ns.Try(s.get))
            if kind ~= "off" then active = active + 1 end
            if kind == "warn" then differ = differ + 1 end
        end
        card.head.title:SetText(def.title)
        local kind, text
        if active == 0 then kind, text = "off", L.GLOW_CARD_NONE
        elseif differ == 0 then kind, text = "good", L.GLOW_CARD_MATCH:format(active)
        else kind, text = "warn", L.GLOW_CARD_DIFFER:format(differ) end
        local c = UI.STATUS[kind]
        card.head.desc:SetText(text)
        card.head.desc:SetTextColor(c[1], c[2], c[3], kind == "off" and 0.6 or 0.9)
        local closed = collapsed(card.key)
        Theme.SetIcon(card.head.chevron, closed and "chevron-right" or "chevron-down")
        card:SetBackdropColor(UI.LOOK.dark[1], UI.LOOK.dark[2], UI.LOOK.dark[3], 0.9)
        card:SetBackdropBorderColor(1, 1, 1, 0.1)
        card.tools:SetShown(not closed)
        local hide = hideInactive(card.key)
        local off = #def.sites - active
        card.tools.hide.label:SetText(L.GLOW_HIDE_OFF:format(off))
        card.tools.hide:Fit()
        card.tools.hide:Refresh()
        card.tools.apply:SetEnabled(differ > 0)
        card.tools.apply:SetAlpha(differ > 0 and 1 or 0.4)
        local y = HEAD_H
        if not closed then y = y + TOOLS_H + 6 end
        local nRow, nSub, lastSub = 0, 0, false
        for _, s in ipairs(def.sites) do
            local show = not closed and not (hide and not isOn(s))
            if show then
                -- a sub-header where the group changes
                local sub = s.sub or false
                if sub ~= lastSub and sub then
                    nSub = nSub + 1
                    local h = subHeader(card, nSub)
                    h.text:SetText(ns.Upper(sub))
                    h:ClearAllPoints()
                    h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("TOPRIGHT", 0, -y); h:SetHeight(SUB_H)
                    h:Show()
                    y = y + SUB_H
                end
                lastSub = sub
                nRow = nRow + 1
                local r = card.rows[nRow]
                if not r then r = siteRow(card); card.rows[nRow] = r end
                r.Set(s)
                r.Paint()
                local rh = r.Place(w)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y); r:SetHeight(rh)
                r:Show()
                y = y + rh
            end
        end
        for i = nRow + 1, #card.rows do card.rows[i]:Hide(); card.rows[i].site = nil end
        for i = nSub + 1, #card.subs do card.subs[i]:Hide() end
        if not closed then y = y + 8 end
        return y
    end

    -- w: the width the form gives (Fit); inForm: the form is laying out now
    local function layout(w, inForm)
        w = w or holder:GetWidth() or 0
        if w <= 0 then return end
        local defs = cardsNow()
        local y, seen = 0, {}
        for _, def in ipairs(defs) do
            local card = cards[def.key]
            if not card then card = newCard(def); cards[def.key] = card end
            seen[def.key] = true
            local h = layoutCard(card, def, w)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -y)
            card:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -y)
            card:SetHeight(h)
            card:Show()
            y = y + h + 12
        end
        for k, card in pairs(cards) do if not seen[k] then card:Hide() end end
        empty:SetShown(#defs == 0)
        local total = math.max(40, y)
        if math.abs((holder:GetHeight() or 0) - total) > 1 then
            holder:SetHeight(total)
            if not inForm then form:Layout() end
        end
    end

    function refreshAll()
        row.ctrl:Refresh()
        layout()
    end
    function holder.Fit(_, w) layout(w, true) end
    holder:SetScript("OnShow", function() refreshAll() end)
    function form.extraRefresh() refreshAll() end
    A.GlowsRefresh = refreshAll
end
