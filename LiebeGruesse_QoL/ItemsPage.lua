-- Item manager settings (Quality of life › Item manager), built as cards like the
-- mockup: a header line (character, Copy from, On), the element in game (item bar
-- and cooldown bar) with Preview / Move elements, four views as tabs and the
-- cards of the view – two side by side where there is room.
--   Q.ItemsPane(holder, lists) -> pane (pane.Refresh, pane.form.reveal, pane.SearchHits)
local _, ns = ...
local UI, L, Theme = ns.UI, ns.L, ns.Theme
local Q = ns.QoLKit
local IM = ns.QoLItems
local Items = ns.Items

local PAD, GAP, ROW_H, TITLE_H = 16, 12, 34, 34
local TWO_COLS = 900   -- narrower: every card over the full width

local OPT = {}
for _, o in ipairs(IM.OPTIONS) do OPT[o.key] = o end
local FMT = {
    pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end,
    secs = function(v) return ("%d s"):format(math.floor(v + 0.5)) end,
}

local function spellName(id)
    local n
    if C_Spell and C_Spell.GetSpellName then
        local ok, v = pcall(C_Spell.GetSpellName, id); if ok then n = v end
    end
    if not n and GetSpellInfo then
        local ok, v = pcall(GetSpellInfo, id); if ok then n = v end
    end
    return (type(n) == "string" and not ns.IsSecret(n)) and n or nil
end
local function itemName(id)
    local info = Items.Info(id)
    if not info and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return info and info.name or ("#" .. id)
end

-- a small rounded label ("Learned", "Built in", …) in a colour role
local function badge(parent, role)
    local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(b)
    b.text = UI.Text(b, 10, role or "text", "CENTER")
    b.text:SetPoint("CENTER")
    function b:Set(text, r)
        self.text:SetText(text or "")
        local cr, cg, cb = Theme.Color(r or role or "muted")
        self:SetBackdropColor(cr, cg, cb, 0.14)
        self:SetBackdropBorderColor(cr, cg, cb, 0.35)
        self.text:SetTextColor(cr, cg, cb)
        self:SetSize(math.ceil((self.text:GetStringWidth() or 30) + 16), 18)
    end
    return b
end

function Q.ItemsPane(holder, lists)
    local pane = CreateFrame("Frame", nil, holder)
    pane:SetAllPoints()
    pane:Hide()
    local scroll, child = UI.ScrollArea(pane)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    local view = "bar"
    local refreshers = {}      -- controls with :Refresh()
    local repaints = {}        -- functions run on Refresh
    local cards = {}           -- { card, view = "bar" | … , span = 1 | 2 }
    local labels = {}          -- every row label (search, tests)
    local relayout
    -- (lists and other parts ask for a new layout when their height changes)
    local form = { built = false, labels = labels }
    function form:Layout() if relayout then relayout() end end
    function form:Refresh() pane.Refresh() end
    pane.form = form
    local up = function() IM.Update() end

    ---------------------------------------------------------------------
    -- cards and rows
    ---------------------------------------------------------------------
    -- design 3: a card is a panel with a head (title, what is set, chevron) that folds;
    -- cards without a title (notes) and wide ones (lists) take the whole width
    local HEAD = 44
    local function newCard(v, title, o)
        o = o or {}
        local c = CreateFrame("Frame", nil, child, "BackdropTemplate")
        UI.Round(c, 3)
        if o.accent then
            local r, g, b = Theme.Color("accent")
            c:SetBackdropColor(r, g, b, 0.07)
            c:SetBackdropBorderColor(r, g, b, 0.45)
        elseif o.dark then
            c:SetBackdropColor(0, 0, 0, 0.35)
            c:SetBackdropBorderColor(1, 1, 1, 0.07)
        else
            UI.Skin(c, "panel", "borderDim")
        end
        c.sums = {}
        if title then
            c.head = CreateFrame("Button", nil, c)
            c.head:SetPoint("TOPLEFT", 0, 0); c.head:SetPoint("TOPRIGHT", 0, 0)
            c.head:SetHeight(HEAD)
            c.title = UI.Text(c.head, 13, o.accent and "accent" or "text", "LEFT", nil, true)
            c.title:SetPoint("LEFT", PAD + 2, 0)
            c.title:SetText(title)
            c.title:SetWordWrap(false)
            c.chev = UI.Icon(c.head, "chevron-down", 12, "muted")
            c.chev:SetPoint("RIGHT", -16, 0)
            -- what is set (or the card's hint), muted on the right
            c.hint = UI.Text(c.head, 11, "muted", "RIGHT")
            c.hint:SetPoint("RIGHT", c.chev, "LEFT", -12, 0)
            c.hint:SetPoint("LEFT", c.title, "RIGHT", 16, 0)
            c.hint:SetWordWrap(false)
            c.headLine = UI.Fill(c.head, "borderDim", "ARTWORK")
            c.headLine:SetPoint("BOTTOMLEFT", 1, 0); c.headLine:SetPoint("BOTTOMRIGHT", -1, 0)
            UI.Hair(c.headLine)
            c.head:SetScript("OnClick", function() c.collapsed = not c.collapsed; relayout() end)
            c.head:SetScript("OnEnter", function() c.chev:SetVertexColor(Theme.Color("text")) end)
            c.head:SetScript("OnLeave", function() c.chev:SetVertexColor(Theme.Color("muted")) end)
        end
        c.items = {}
        c.top = title and (HEAD + 10) or 12
        function c:Add(f, h, opts)
            opts = opts or {}
            f:SetParent(self)
            self.items[#self.items + 1] = { f = f, h = h, show = opts.show, gap = opts.gap or 0, indent = opts.indent or 0 }
            return f
        end
        function c:Summary()
            if o.hint then return o.hint end
            local parts = {}
            for _, fn in ipairs(self.sums) do
                local ok, t = pcall(fn)
                if ok and t and t ~= "" then parts[#parts + 1] = t end
            end
            return table.concat(parts, " · ")
        end
        function c:Fit(w)
            if self.hint then self.hint:SetText(self:Summary()) end
            if self.chev then Theme.SetIcon(self.chev, self.collapsed and "chevron-right" or "chevron-down") end
            if self.headLine then self.headLine:SetShown(not self.collapsed) end
            if self.collapsed then
                for _, it in ipairs(self.items) do it.f:Hide() end
                return HEAD
            end
            local y = -self.top
            for _, it in ipairs(self.items) do
                local on = not it.show or it.show()
                it.f:SetShown(on and true or false)
                if on then
                    it.f:ClearAllPoints()
                    it.f:SetPoint("TOPLEFT", self, "TOPLEFT", PAD + it.indent, y)
                    it.f:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, y)
                    local h = type(it.h) == "function" and it.h(w - 2 * PAD - it.indent) or it.h
                    it.f:SetHeight(math.max(1, h))
                    y = y - h - it.gap
                end
            end
            return -y + 12
        end
        cards[#cards + 1] = { card = c, view = v, wide = o.wide or not title or o.accent or o.dark or false }
        return c
    end

    -- a line of text (wraps; its height follows the width)
    local function note(card, text, opts)
        opts = opts or {}
        local f = CreateFrame("Frame")
        f.text = UI.Text(f, opts.size or 11, opts.color or "muted", "LEFT")
        f.text:SetPoint("TOPLEFT")
        f.text:SetPoint("TOPRIGHT")
        f.text:SetWordWrap(true)
        if f.text.SetSpacing then f.text:SetSpacing(3) end
        f.text:SetText(text)
        card:Add(f, function(w)
            f.text:SetWidth(w)
            return math.ceil((f.text:GetStringHeight() or 14)) + (opts.after or 8)
        end, { show = opts.show })
        return f
    end

    -- a row: label on the left, the control on the right
    local function row(card, label, ctl, opts)
        opts = opts or {}
        local r = CreateFrame("Frame")
        r.label = UI.Text(r, 12, "text", "LEFT")
        r.label:SetPoint("LEFT")
        r.label:SetWordWrap(false)
        r.label:SetText(label)
        labels[#labels + 1] = label
        ctl:SetParent(r)
        ctl:ClearAllPoints()
        ctl:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.label:SetPoint("RIGHT", ctl, "LEFT", -10, 0)
        if opts.tip then
            r:EnableMouse(true)
            r:SetScript("OnEnter", function(self) UI.Tooltip(self, label, { opts.tip }) end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        if ctl.Refresh then refreshers[#refreshers + 1] = ctl end
        card:Add(r, opts.height or ROW_H, { show = opts.show })
        return r
    end

    -- a row from the option table (IM.OPTIONS): toggle, slider, segment or dropdown
    local function optRow(card, key, after)
        local o = OPT[key]
        local label = L[o.label] or o.label
        after = after or up
        local function get() local v = IM.Settings()[key]; if v == nil then v = o.default end; return v end
        local function set(v) IM.Settings()[key] = v; ns.Safe(after); relayout() end
        local ctl
        if o.kind == "toggle" then
            local box = CreateFrame("Frame")
            box:SetSize(40, 22)
            box.t = UI.Toggle(box, get, set)
            box.t:SetPoint("RIGHT")
            box.Refresh = function() box.t:Refresh() end
            if o.text then
                box:SetSize(68, 22)
                box.more = UI.MoreButton(box, function(btn)
                    UI.Popover(btn, label, Q.TextOptions(IM.Settings, o.text, Q.POS_ICON, after), function() pane.Refresh() end)
                end, nil, 22)
                box.more:SetPoint("RIGHT", box.t, "LEFT", -8, 0)
            end
            ctl = box
        elseif o.kind == "slider" then
            ctl = UI.Slider(CreateFrame("Frame"), nil, o.min, o.max, o.step, get, set, o.fmt and FMT[o.fmt] or nil)
            ctl:SetWidth(140)
        else
            local items = {}
            for _, it in ipairs(o.items or {}) do items[#items + 1] = { value = it[1], text = L[it[2]] or it[2] } end
            if o.kind == "segment" then
                ctl = UI.Segmented(CreateFrame("Frame"), math.max(140, 52 * #items), items, get, set)
            else
                ctl = UI.Dropdown(CreateFrame("Frame"), 170, items, get, set)
            end
        end
        local shown = o.show and function() return o.show(IM.Settings()) and true or false end or nil
        if card.sums then card.sums[#card.sums + 1] = function()
            if shown and not shown() then return nil end
            local v = get()
            if o.kind == "toggle" then return v and UI.SummaryWord(label) or nil end
            if o.kind == "slider" then
                local f = o.fmt and FMT[o.fmt]
                return UI.SummaryWord(label) .. " " .. (f and f(v) or tostring(v))
            end
            for _, it in ipairs(o.items or {}) do if it[1] == v then return UI.SummaryWord(L[it[2]] or it[2]) end end
        end end
        return row(card, label, ctl, { tip = o.tip and L[o.tip] or nil, show = shown })
    end
    local function optRows(card, section, after)
        for _, o in ipairs(IM.OPTIONS) do if o.section == section then optRow(card, o.key, after) end end
    end

    ---------------------------------------------------------------------
    -- top: character, Copy from, On
    ---------------------------------------------------------------------
    local head = CreateFrame("Frame", nil, child)
    head.note = UI.Text(head, 12, "textDim", "LEFT")
    head.note:SetPoint("LEFT", 2, 0)
    head.onLabel = UI.Text(head, 12, "text", "RIGHT")
    head.onLabel:SetText(L.QOL_ON)
    head.on = UI.Toggle(head, function() return IM.Settings().enabled end, function(v) IM.Settings().enabled = v and true or false; up() end)
    head.on:SetPoint("RIGHT", -2, 0)
    head.onLabel:SetPoint("RIGHT", head.on, "LEFT", -8, 0)
    refreshers[#refreshers + 1] = head.on
    head.copy = UI.Button(head, L.QOL_IT_COPY_BTN .. "  ▾", 230, 26, function(self)
        local items = {}
        for _, k in ipairs(IM.OtherChars()) do items[#items + 1] = { value = k, text = k } end
        UI.OpenMenu(self, items, function(k)
            if k and IM.CopyFrom(k) then
                ns.Print(L.QOL_IT_COPIED:format(k))
                pane.Refresh()
            end
        end, 230)
    end)
    head.copy.tip = { L.QOL_IT_COPY_TIP }
    head.copy:SetPoint("RIGHT", head.onLabel, "LEFT", -18, 0)
    head.note:SetPoint("RIGHT", head.copy, "LEFT", -12, 0)
    head.note:SetWordWrap(false)
    repaints[#repaints + 1] = function()
        head.note:SetText(L.QOL_IT_CHAR_NOTE:format(Theme.HexColor("text", IM.CharKey())))
        head.copy:SetShown(#IM.OtherChars() > 0)
    end

    ---------------------------------------------------------------------
    -- in game: the item bar and (when on) the cooldown bar to its left
    ---------------------------------------------------------------------
    local function paintCD(host, n, sample)
        local s = IM.Settings()
        host.icons = host.icons or {}
        local size, gap = s.cdSize, s.cdGap
        local per = math.max(1, tonumber(s.cdPerRow) or 2)
        local cols, rows = math.min(per, n), math.ceil(n / per)
        local step = size + gap
        for k = 1, n do
            local b = host.icons[k]
            if not b then b = IM.NewIcon(host); b:EnableMouse(false); host.icons[k] = b end
            IM.StyleIcon(b, size)
            -- as in the game: the soonest in the corner, lines toward cdRows
            local c, r = (k - 1) % per, math.floor((k - 1) / per)
            local x = (s.cdGrow == "LEFT") and (cols - 1 - c) * step or c * step
            local y = (s.cdRows ~= "DOWN") and (rows - 1 - r) * step or r * step
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", host, "TOPLEFT", x, -y)
            b.icon:SetTexture(IM.SAMPLE_ICONS[k + 1] or IM.SAMPLE_ICONS[1])
            local cooling = k <= 2 or not s.cdReady
            b.icon:SetDesaturated(cooling)
            b.icon:SetAlpha(cooling and (tonumber(s.cdAlpha) or 0.45) or 1)
            b.time:SetText((cooling and s.cdTime) and IM.FormatLeft(k * 47) or "")
            b.queued:Hide()
            if sample and b.num then b.num:Hide() end
            b:Show()
        end
        for k = n + 1, #host.icons do host.icons[k]:Hide() end
        local w, h = cols * step - gap, rows * step - gap
        host:SetSize(math.max(1, w), math.max(1, h))
        return w, h
    end
    local live = UI.LivePreview(function(stage, now)
        stage.bar = stage.bar or CreateFrame("Frame", nil, stage)
        stage.cd = stage.cd or CreateFrame("Frame", nil, stage)
        local w, h = IM.PaintPreview(stage.bar, now)
        w, h = w or 10, h or 10
        stage.bar:SetSize(math.max(1, w), math.max(1, h))
        local cw, ch = 0, 0
        if IM.Settings().cdBar then cw, ch = paintCD(stage.cd, 3) end
        stage.cd:SetShown(cw > 0)
        local x = cw > 0 and cw + 10 or 0
        local H = math.max(h, ch)
        stage.cd:ClearAllPoints(); stage.cd:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 0, 0)
        stage.bar:ClearAllPoints(); stage.bar:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", x, 0)
        return x + w, H
    end, { fixed = true })
    local liveCard = newCard("all", nil)
    liveCard.top = 0
    if live.line then live.line:Hide() end
    live:SetParent(liveCard)
    live:ClearAllPoints()
    live:SetPoint("TOPLEFT", 250, -10)
    live:SetPoint("BOTTOMRIGHT", liveCard, "BOTTOMRIGHT", -10, 10)
    live.field = UI.Fill(live, "bg", "BACKGROUND")
    live.field:SetAllPoints()
    live.field:SetAlpha(0.55)
    local side = CreateFrame("Frame", nil, liveCard)
    side:SetPoint("TOPLEFT", 0, 0)
    side:SetPoint("BOTTOMLEFT", 0, 0)
    side:SetWidth(250)
    side.rule = UI.Fill(side, "borderDim", "ARTWORK")
    side.rule:Hide()
    side.cap = UI.Text(side, 10, "muted", "LEFT", nil, true)
    side.cap:SetPoint("TOPLEFT", 20, -20)
    side.cap:SetText(ns.Upper(L.QOL_IT_LIVE))
    side.text = UI.Text(side, 11, "textDim", "LEFT")
    side.text:SetPoint("TOPLEFT", side.cap, "BOTTOMLEFT", 0, -6)
    side.text:SetWidth(214)
    side.text:SetText(L.QOL_IT_LIVE_NOTE)
    side.preview = UI.Button(side, L.QOL_PREVIEW, 100, 24, function() Q.TogglePreview("items") end, "eye")
    side.preview.tip = { L.QOL_PREVIEW_TIP }
    side.preview:SetPoint("BOTTOMLEFT", 20, 16)
    side.place = UI.Button(side, L.QOL_PLACE, 110, 24, function() ns.Window.ToggleMovers() end, "move")
    side.place.tip = { L.QOL_PLACE_TIP }
    side.place:SetPoint("LEFT", side.preview, "RIGHT", 6, 0)
    -- (design 3: Preview / Move sit in the page's head)
    side.preview:Hide(); side.place:Hide()
    liveCard.Fit = function() return 128 end
    pane.live = live

    ---------------------------------------------------------------------
    -- the four views
    ---------------------------------------------------------------------
    local tabsRow = CreateFrame("Frame", nil, child)
    local tabs = UI.SubTabs(tabsRow, { { key = "bar", title = L.QOL_IT_VIEW_BAR }, { key = "auto", title = L.QOL_IT_VIEW_AUTO },
        { key = "menu", title = L.QOL_IT_VIEW_MENU }, { key = "fx", title = L.QOL_IT_VIEW_FX } }, function(v)
        if view == v then return end
        view = v
        pane.Refresh()
    end)
    tabs:SetPoint("BOTTOMLEFT", tabsRow, "BOTTOMLEFT", 0, 0)
    tabs:SetPoint("BOTTOMRIGHT", tabsRow, "BOTTOMRIGHT", 0, 0)
    tabs:Select(view)
    tabsRow.rule = UI.Fill(tabsRow, "borderDim", "BACKGROUND")
    tabsRow.rule:SetPoint("BOTTOMLEFT"); tabsRow.rule:SetPoint("BOTTOMRIGHT"); ns.UI.Hair(tabsRow.rule)
    Q.ItemsView = function(v) tabs:Select(v) end
    Q.ItemsViewCurrent = function() return view end
    -- (the views are picked by the segment in the QoL page head now; this row stays hidden)
    tabsRow:Hide()

    ---------------------------------------------------------------------
    -- Bars
    ---------------------------------------------------------------------
    -- the slots on the bar as chips: drag sorts, x takes it off, "+ Add slot" brings one in
    local slotsCard = newCard("bar", L.QOL_IT_SLOTS_HEAD, { hint = L.QOL_IT_SLOTS_HOW, wide = true })
    local chips = CreateFrame("Frame")
    chips.pool = {}
    chips.add = UI.Button(chips, "+  " .. L.QOL_IT_ADD_SLOT, 120, 30, function(self)
        local items = {}
        for _, id in ipairs(IM.SlotView(IM.Profile())) do
            if not IM.IsTicked(IM.Profile(), id) then items[#items + 1] = { value = id, text = IM.SlotName(id) } end
        end
        UI.OpenMenu(self, items, function(id)
            if id then IM.SetTicked(IM.Profile(), id, true); up(); pane.Refresh() end
        end, 180)
    end)
    local function chipAt(i)
        local c = chips.pool[i]
        if c then return c end
        c = CreateFrame("Button", nil, chips, "BackdropTemplate")
        UI.Round(c)
        c:SetBackdropColor(1, 1, 1, 0.05)
        c:SetBackdropBorderColor(1, 1, 1, 0.12)
        c:SetHeight(30)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(22, 22)
        c.icon:SetPoint("LEFT", 5, 0)
        Theme.Crop(c.icon)
        c.text = UI.Text(c, 12, "text", "LEFT")
        c.text:SetPoint("LEFT", c.icon, "RIGHT", 8, 0)
        c.x = UI.IconButton(c, "x", 16, function()
            if c.slot then IM.SetTicked(IM.Profile(), c.slot, false); up(); pane.Refresh() end
        end, true)
        c.x:SetPoint("RIGHT", -5, 0)
        c:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(1, 1, 1, 0.3)
            UI.Tooltip(self, IM.SlotName(self.slot), { IM.EquippedName(self.slot) or L.QOL_IT_EMPTY_SLOT, Theme.HexColor("muted", L.QOL_TILE_DRAG) })
        end)
        c:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(1, 1, 1, 0.12); GameTooltip:Hide() end)
        -- drag: the chip goes where the cursor lets go (by its x)
        c:RegisterForDrag("LeftButton")
        c:SetScript("OnDragStart", function(self) self:SetAlpha(0.5); GameTooltip:Hide() end)
        c:SetScript("OnDragStop", function(self)
            self:SetAlpha(1)
            local x = GetCursorPosition and GetCursorPosition()
            if not x then return end
            x = x / self:GetEffectiveScale()
            -- the new place: 1 + the other chips left of the cursor (same line or above)
            local to = 1
            local cy = select(2, GetCursorPosition()) / self:GetEffectiveScale()
            for k = 1, chips.n or 0 do
                local o = chips.pool[k]
                if o ~= self and o:GetLeft() then
                    local above = cy < (o:GetBottom() or 0)
                    local sameLine = cy >= (o:GetBottom() or 0) and cy <= (o:GetTop() or 0)
                    if above or (sameLine and x > (o:GetLeft() + o:GetRight()) / 2) then to = to + 1 end
                end
            end
            if to ~= self.index then IM.MoveSlot(IM.Profile(), self.index, to); up(); pane.Refresh() end
        end)
        chips.pool[i] = c
        return c
    end
    function chips.Rebuild()
        local n = 0
        for _, id in ipairs(IM.SlotView(IM.Profile())) do
            if IM.IsTicked(IM.Profile(), id) then
                n = n + 1
                local c = chipAt(n)
                c.slot, c.index = id, n
                c.icon:SetTexture(IM.SlotIcon(id))
                c.text:SetText(IM.SlotName(id))
                c:SetWidth(math.ceil((c.text:GetStringWidth() or 60) + 64))
                c:Show()
            end
        end
        for i = n + 1, #chips.pool do chips.pool[i]:Hide() end
        chips.n = n
    end
    -- chips wrap into lines
    slotsCard:Add(chips, function(w)
        local x, y = 0, 0
        local function put(f)
            local fw = f:GetWidth()
            if x > 0 and x + fw > w then x, y = 0, y + 38 end
            f:ClearAllPoints(); f:SetPoint("TOPLEFT", chips, "TOPLEFT", x, -y)
            x = x + fw + 8
        end
        for i = 1, chips.n or 0 do put(chips.pool[i]) end
        put(chips.add)
        return y + 38
    end)
    lists.itSlots = { Rebuild = function() chips.Rebuild(); if form.built then relayout() end end }

    local sizeCard = newCard("bar", L.QOL_IT_SIZE, { span = 1 })
    optRows(sizeCard, "layout")
    -- where it shows: the same switches as everywhere (Profiles & Presets › Visibility)
    if ns.Visibility then
        local whereCard = newCard("bar", L.VIS_WHERE)
        whereCard.sums[1] = function() return UI.WhereSummary("qolItems") end
        row(whereCard, L.VIS_SHOW_IN, UI.WhereShowIn(CreateFrame("Frame"), "qolItems", function() relayout() end), { tip = L.VIS_WHERE_TIP })
        row(whereCard, L.VIS_WHEN, UI.WhereWhen(CreateFrame("Frame"), "qolItems", 260, function() relayout() end))
    end
    local fadeCard = newCard("bar", L.QOL_IT_FADING, { span = 1 })
    optRows(fadeCard, "fade")
    local lookCard = newCard("bar", L.QOL_LOOK)
    optRows(lookCard, "look")
    do
        -- the glow: its control is wide, so it sits under its label
        local g = CreateFrame("Frame")
        g.label = UI.Text(g, 12, "text", "LEFT")
        g.label:SetPoint("TOPLEFT", 0, -8)
        g.label:SetText(L.QOL_IT_GLOW)
        labels[#labels + 1] = L.QOL_IT_GLOW
        g.ctl = UI.GlowControl(g, { get = IM.GlowGet, set = IM.GlowSet }, function() up(); pane.Refresh() end)
        g.ctl:SetPoint("TOPLEFT", 0, -28)
        if g.ctl.Refresh then refreshers[#refreshers + 1] = g.ctl end
        lookCard:Add(g, 62)
        local when = UI.Segmented(CreateFrame("Frame"), 210, { { value = "effect", text = L.QOL_IT_GLOW_EFFECT }, { value = "ready", text = L.QOL_IT_GLOW_READY },
            { value = "both", text = L.QOL_IT_GLOW_BOTH } }, function() return IM.Settings().glowWhen end,
            function(v) IM.Settings().glowWhen = v; up() end)
        row(lookCard, L.QOL_IT_GLOW_WHEN, when, { show = function() return IM.GlowGet().style ~= "none" end })
    end
    local msgCard = newCard("bar", L.QOL_IT_MESSAGES)
    optRows(msgCard, "basics")
    optRows(msgCard, "alerts", function() IM.PaintAlerts() end)

    -- cooldown bar: what it is, its switch and settings, and the order of its icons
    local cdCard = newCard("bar", L.QOL_IT_CDBAR_HEAD, { wide = true })
    note(cdCard, L.QOL_IT_CDBAR_NOTE)
    optRow(cdCard, "cdBar", function() IM.PaintCooldownBar() end)
    do
        -- two columns inside: the settings on the left, the order on the right
        local body = CreateFrame("Frame")
        local left = CreateFrame("Frame", nil, body)
        local right = CreateFrame("Frame", nil, body, "BackdropTemplate")
        UI.Round(right)
        right:SetBackdropColor(0, 0, 0, 0.3)
        right:SetBackdropBorderColor(1, 1, 1, 0.06)
        right.cap = UI.Text(right, 10, "muted", "LEFT", nil, true)
        right.cap:SetPoint("TOPLEFT", 14, -12)
        right.cap:SetText(ns.Upper(L.QOL_IT_ORDER))
        right.sample = CreateFrame("Frame", nil, right)
        right.text = UI.Text(right, 11, "muted", "CENTER")
        right.text:SetPoint("BOTTOMLEFT", 10, 12); right.text:SetPoint("BOTTOMRIGHT", -10, 12)
        right.text:SetWordWrap(true)
        right.text:SetText(L.QOL_IT_ORDER_NOTE)
        -- the left column is a small card of its own (rows), drawn into body
        local sub = { items = {}, top = 0 }
        local inner = {}
        for _, o in ipairs(IM.OPTIONS) do
            if o.section == "cdbar" and o.key ~= "cdBar" then inner[#inner + 1] = o.key end
        end
        local fakeCard = { items = {} }
        function fakeCard:Add(f, h, opts) f:SetParent(left); self.items[#self.items + 1] = { f = f, h = h, show = opts and opts.show } ; return f end
        for _, k in ipairs(inner) do optRow(fakeCard, k, function() IM.PaintCooldownBar() end) end
        local function paintOrder()
            local w, h = paintCD(right.sample, 4, true)
            for k, b in ipairs(right.sample.icons) do
                b.num = b.num or UI.Text(b, 13, "accent", "CENTER", "OUTLINE")
                b.num:SetPoint("CENTER")
                b.num:SetText(k <= 4 and tostring(k) or "")
                b.num:Show()
                b.time:SetText("")
            end
            right.sample:ClearAllPoints()
            right.sample:SetPoint("CENTER", right, "CENTER", 0, 8)
            return w, h
        end
        right:SetScript("OnShow", paintOrder)
        repaints[#repaints + 1] = function() if right:IsVisible() then paintOrder() end end
        cdCard:Add(body, function(w)
            local two = w >= 520
            local lw = two and math.floor(w * 0.58) or w
            local y = 0
            left:ClearAllPoints(); left:SetPoint("TOPLEFT"); left:SetWidth(lw)
            for _, it in ipairs(fakeCard.items) do
                local on = not it.show or it.show()
                it.f:SetShown(on and true or false)
                if on then
                    it.f:ClearAllPoints()
                    it.f:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y)
                    it.f:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -y)
                    it.f:SetHeight(it.h)
                    y = y + it.h
                end
            end
            left:SetHeight(math.max(1, y))
            right:ClearAllPoints()
            if two then
                right:SetPoint("TOPLEFT", left, "TOPRIGHT", 24, 0)
                right:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
                right:SetHeight(math.max(180, y))
                return math.max(y, 180)
            end
            right:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -10)
            right:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -y - 10)
            right:SetHeight(180)
            return y + 190
        end, { show = function() return IM.Settings().cdBar end })
    end

    ---------------------------------------------------------------------
    -- Auto queue
    ---------------------------------------------------------------------
    local nowCard = newCard("auto", L.QOL_IT_STATUS, { accent = true })
    do
        local n = CreateFrame("Frame")
        n.text = UI.Text(n, 12, "text", "LEFT")
        n.text:SetPoint("TOPLEFT")
        n.text:SetPoint("TOPRIGHT", -230, 0)
        n.text:SetWordWrap(true)
        if n.text.SetSpacing then n.text:SetSpacing(5) end
        n.label = UI.Text(n, 12, "text", "RIGHT")
        n.label:SetText(L.QOL_IT_AUTO)
        labels[#labels + 1] = L.QOL_IT_AUTO
        n.toggle = UI.Toggle(n, function() return IM.Settings().autoQueue end, function(v) IM.Settings().autoQueue = v and true or false; up(); pane.Refresh() end)
        n.toggle:SetPoint("TOPRIGHT", 0, 0)
        n.label:SetPoint("RIGHT", n.toggle, "LEFT", -8, 0)
        refreshers[#refreshers + 1] = n.toggle
        local function paintNow()
            local out = {}
            for _, l in ipairs(IM.AutoStatusLines()) do
                out[#out + 1] = l.slot and (Theme.HexColor("accent", IM.SlotName(l.slot)) .. "   " .. l.text) or l.text
            end
            n.text:SetText(table.concat(out, "\n"))
        end
        repaints[#repaints + 1] = paintNow
        nowCard:Add(n, function(w)
            n.text:SetWidth(math.max(100, w - 230))
            paintNow()
            return math.max(22, math.ceil(n.text:GetStringHeight() or 20)) + 4
        end)
        local tick = 0
        ns.OnUpdate(n, "ItemsPage.lua: now", function(_, el)
            tick = tick + (el or 0)
            if tick < 1 then return end
            tick = 0
            paintNow()
            -- the times in the lists run on
            for _, l in ipairs({ lists.itPrio, lists.itPrio2, lists.itOwn }) do
                if l and not l.dragFrom and l:IsVisible() then l.Rebuild() end
            end
        end)
    end
    local howCard = newCard("auto", nil, { dark = true })
    note(howCard, L.QOL_IT_LISTS_HOW, { color = "textDim", after = 2 })

    local function addTrinket(id, slot, at)
        if not IM.IsTrinket(id) then ns.Print(L.QOL_IT_NOT_TRINKET); return false end
        IM.AddToSlot(id, slot, at)
        return true
    end
    -- one list per slot: a line per trinket, top first; drag sorts, drag into the other
    -- list changes its slot, x removes, bag items can be dropped on it
    local function prioList(slot)
        local l = Q.ListFrame(form, function()
            local out = {}
            for i, id in ipairs(IM.SlotPriority(slot)) do
                local info = Items.Info(id)
                local sub, state, role = IM.PrioState(id)
                local o = IM.PrioOpts(id)
                out[#out + 1] = { num = tostring(i), icon = Items.Icon(id), title = info and info.name or ("#" .. id),
                    sub = state and (sub .. " · " .. Theme.HexColor(role or "muted", state)) or sub,
                    link = info and info.link or ("item:" .. id), id = id,
                    hint = L.QOL_IT_PRIO_HINT,
                    chips = {
                        { text = L.QOL_IT_PRIO_KEEP_SHORT, tip = L.QOL_IT_PRIO_KEEP_TIP,
                          on = function() return o.keep ~= false end, click = function() o.keep = o.keep == false end },
                        { text = L.QOL_IT_PRIO_STOP, tip = L.QOL_IT_PRIO_STOP_TIP,
                          on = function() return o.stop == true end, click = function() o.stop = (not o.stop) or nil end },
                    },
                    remove = function()
                        local k = IM.InPriority(id)
                        if k then table.remove(IM.Settings().priority, k) end
                        ns.Fire("LG_QOL", "itemsPriority")
                    end }
            end
            return out
        end, function(from, to) IM.MovePriorityInSlot(slot, from, to); ns.Fire("LG_QOL", "itemsPriority") end)
        l.lineMode = true
        l.emptyText = L.QOL_IT_LIST_EMPTY
        l.itemsList = true
        l.AcceptItems(function(id, _, at) return addTrinket(id, slot, at) end)
        l.onDropIn = function(d, at) if d and d.id then addTrinket(d.id, slot, at) end end
        return l
    end
    local list1, list2 = prioList(13), prioList(14)
    list1.peers, list2.peers = { list2 }, { list1 }
    lists.itPrio, lists.itPrio2 = list1, list2
    local c1 = newCard("auto", L.QOL_IT_LIST_T1)
    c1:Add(list1, function() return list1:GetHeight() end)
    local c2 = newCard("auto", L.QOL_IT_LIST_T2)
    c2:Add(list2, function() return list2:GetHeight() end)

    -- your trinkets (worn and in the bags) that are on no list yet: T1 / T2 or drag onto a list
    local ownCard = newCard("auto", L.QOL_IT_OWN_OTHER, { hint = L.QOL_IT_OWN_HOW, wide = true })
    local own = Q.ListFrame(form, function()
        local out = {}
        for _, it in ipairs(IM.OwnTrinkets()) do
            if not IM.InPriority(it.id) then
                local info = Items.Info(it.id)
                local id = it.id
                out[#out + 1] = { icon = it.icon or Items.Icon(id), title = info and info.name or ("#" .. id),
                    sub = it.worn and (L.QOL_IT_WORN .. " · " .. IM.SlotName(it.worn)) or L.QOL_IT_IN_BAGS,
                    link = it.link, id = id, hint = L.QOL_IT_OWN_HINT,
                    chips = {
                        { text = "T1", tip = L.QOL_IT_PRIO_T1, on = function() return false end, click = function() addTrinket(id, 13) end },
                        { text = "T2", tip = L.QOL_IT_PRIO_T2, on = function() return false end, click = function() addTrinket(id, 14) end },
                    } }
            end
        end
        return out
    end)
    own.lineMode = true
    own.emptyText = L.QOL_IT_OWN_EMPTY
    own.itemsList = true
    own.dragTo = { list1, list2 }
    lists.itOwn = own
    ownCard:Add(own, function() return own:GetHeight() end)
    do
        local add = UI.EditBox(CreateFrame("Frame"), 220, 26, L.QOL_IT_PRIO_ADD_PH)
        add.onEnter = function(self)
            local text = self:GetText() or ""
            if text == "" then return end
            local r, err = IM.AddPriority(text)
            if r then ns.Print(L.QOL_ADDED:format(tostring(text))); self:SetText("")
            else ns.Print(err == "exists" and L.QOL_IT_PRIO_EXISTS or L.QOL_IT_PRIO_UNKNOWN) end
            pane.Refresh()
        end
        lists.itAdd = add
        row(ownCard, L.QOL_IT_PRIO_ADD, add, { tip = L.QOL_IT_PRIO_ADD_TIP })
    end

    local rulesCard = newCard("auto", L.QOL_IT_RULES)
    optRows(rulesCard, "auto", function() up() end)
    local switchCard = newCard("auto", L.QOL_IT_SWITCHES_HEAD)
    do
        local function explain(text, role, line)
            local f = CreateFrame("Frame")
            f.b = badge(f, role)
            f.b:Set(text, role)
            f.b:SetPoint("TOPLEFT", 0, -2)
            f.t = UI.Text(f, 11, "textDim", "LEFT")
            f.t:SetPoint("TOPLEFT", 0, -26)
            f.t:SetPoint("TOPRIGHT", 0, -26)
            f.t:SetWordWrap(true)
            f.t:SetText(line)
            switchCard:Add(f, function(w) f.t:SetWidth(w); return 34 + math.ceil(f.t:GetStringHeight() or 14) end)
        end
        explain(L.QOL_IT_PRIO_KEEP_SHORT, "accent", L.QOL_IT_KEEP_NOTE)
        explain(L.QOL_IT_PRIO_STOP, "warn", L.QOL_IT_STOP_NOTE)
    end

    ---------------------------------------------------------------------
    -- Swap menu
    ---------------------------------------------------------------------
    local stepsCard = newCard("menu", L.QOL_IT_SWAP_HEAD, { wide = true })
    for i, key in ipairs({ "QOL_IT_SWAP_1", "QOL_IT_SWAP_2", "QOL_IT_SWAP_3" }) do
        local f = CreateFrame("Frame")
        f.n = UI.Text(f, 14, "accent", "LEFT", nil, true)
        f.n:SetPoint("TOPLEFT", 0, 0)
        f.n:SetText(tostring(i))
        f.t = UI.Text(f, 12, "text", "LEFT")
        f.t:SetPoint("TOPLEFT", 24, -1)
        f.t:SetPoint("TOPRIGHT", 0, -1)
        f.t:SetWordWrap(true)
        f.t:SetText(L[key])
        stepsCard:Add(f, function(w) f.t:SetWidth(w - 24); return math.ceil(f.t:GetStringHeight() or 14) + 10 end)
    end
    note(stepsCard, L.QOL_IT_SWAP_GREY, { after = 0 })
    local menuCard = newCard("menu", L.QOL_IT_MENU)
    for _, o in ipairs(IM.OPTIONS) do
        if o.section == "menu" and o.key ~= "trinketMenu" then optRow(menuCard, o.key) end
    end
    local trinketCard = newCard("menu", L.QOL_IT_TRINKETS)
    optRow(trinketCard, "trinketMenu")
    note(trinketCard, L.QOL_IT_TRINKET_MENU_TIP)

    local waitCard = newCard("menu", L.QOL_IT_WAITING)
    note(waitCard, L.QOL_IT_QUEUE_NOTE)
    do
        local w = CreateFrame("Frame")
        w.rows = {}
        w.all = UI.Button(w, L.QOL_IT_QUEUE_CLEAR, 130, 26, function() IM.CancelAll(); pane.Refresh() end, "x")
        w.empty = UI.Text(w, 12, "muted", "LEFT")
        w.empty:SetText(L.QOL_IT_QUEUE_NOW .. ": " .. L.QOL_IT_QUEUE_EMPTY)
        local function list()
            local out = {}
            for k, e in pairs(IM.Queue()) do
                if type(e) == "table" then out[#out + 1] = { slot = tonumber(k), e = e } end
            end
            table.sort(out, function(a, b) return a.slot < b.slot end)
            return out
        end
        waitCard:Add(w, function(width)
            local q = list()
            for i, d in ipairs(q) do
                local r = w.rows[i]
                if not r then
                    r = CreateFrame("Frame", nil, w, "BackdropTemplate")
                    UI.Round(r)
                    r:SetBackdropColor(1, 1, 1, 0.04)
                    r:SetBackdropBorderColor(1, 1, 1, 0.06)
                    r:SetHeight(34)
                    r.icon = UI.Icon(r, "timer", 14, "warn")
                    r.icon:SetPoint("LEFT", 10, 0)
                    r.text = UI.Text(r, 12, "text", "LEFT")
                    r.text:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
                    r.text:SetPoint("RIGHT", -100, 0)
                    r.text:SetWordWrap(false)
                    r.cancel = UI.Button(r, L.QOL_IT_WAIT_CANCEL, 80, 24, function(self) IM.Cancel(self.slot); pane.Refresh() end)
                    r.cancel:SetPoint("RIGHT", -6, 0)
                    w.rows[i] = r
                end
                r.cancel.slot = d.slot
                r.text:SetText(Theme.HexColor("accent", IM.SlotName(d.slot)) .. "  →  " .. tostring(d.e.link or d.e.id))
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -(i - 1) * 40)
                r:SetPoint("TOPRIGHT", 0, -(i - 1) * 40)
                r:Show()
            end
            for i = #q + 1, #w.rows do w.rows[i]:Hide() end
            local y = #q * 40
            w.empty:SetShown(#q == 0)
            w.empty:ClearAllPoints(); w.empty:SetPoint("TOPLEFT", 2, -4)
            if #q == 0 then y = 26 end
            w.all:ClearAllPoints(); w.all:SetPoint("TOPLEFT", 0, -y - 4)
            w.all:SetShown(#q > 0)
            return y + (#q > 0 and 34 or 0)
        end)
    end

    ---------------------------------------------------------------------
    -- Effects: what an item gives (own, learned, built in)
    ---------------------------------------------------------------------
    local fxIntro = newCard("fx", nil, { dark = true })
    note(fxIntro, L.QOL_IT_CAT_NOTE2, { color = "textDim", after = 2 })
    local fxFilter, fxQuery = "all", ""
    local fxCard = newCard("fx", L.QOL_IT_CAT, { wide = true })
    do
        local tools = CreateFrame("Frame")
        tools.search = UI.EditBox(tools, 260, 26, L.QOL_IT_CAT_SEARCH_PH)
        tools.search:SetPoint("LEFT")
        tools.search.onChange = function(_, text) fxQuery = text or ""; relayout() end
        tools.seg = UI.Segmented(tools, 320, { { value = "all", text = L.QOL_IT_FX_ALL }, { value = "learned", text = L.QOL_IT_CAT_LEARNED },
            { value = "own", text = L.QOL_IT_CAT_OWN }, { value = "builtin", text = L.QOL_IT_CAT_BUILTIN } },
            function() return fxFilter end, function(v) fxFilter = v; relayout() end)
        tools.seg:SetPoint("RIGHT")
        tools.search:SetPoint("RIGHT", tools.seg, "LEFT", -12, 0)
        refreshers[#refreshers + 1] = tools.seg
        fxCard:Add(tools, 38)

        local MAX = 60
        local t = CreateFrame("Frame")
        t.rows = {}
        t.head = CreateFrame("Frame", nil, t)
        t.head:SetHeight(22)
        local function col(parent, text, size, color)
            local fs = UI.Text(parent, size or 12, color or "text", "LEFT")
            fs:SetWordWrap(false)
            if text then fs:SetText(text) end
            return fs
        end
        t.h1 = col(t.head, ns.Upper(L.QOL_IT_FX_ITEM), 10, "muted")
        t.h2 = col(t.head, ns.Upper(L.QOL_IT_FX_BUFF), 10, "muted")
        t.h3 = col(t.head, ns.Upper(L.QOL_IT_FX_SOURCE), 10, "muted")
        t.more = UI.Text(t, 11, "muted", "LEFT")
        local function matches(id, name, e)
            if fxQuery == "" then return true end
            local q = fxQuery:lower()
            if tostring(name):lower():find(q, 1, true) or tostring(id):find(q, 1, true) then return true end
            for _, sid in ipairs(e and (e.buffs or e) or {}) do
                if tostring(sid):find(q, 1, true) or tostring(spellName(sid) or ""):lower():find(q, 1, true) then return true end
            end
            return false
        end
        local function entries()
            local s = IM.Shared()
            local out = {}
            local ids = {}
            for id in pairs(s.customBuffs) do ids[#ids + 1] = id end
            table.sort(ids)
            for _, id in ipairs(ids) do
                local e = s.customBuffs[id]
                local kind = e.learned and "learned" or "own"
                if (fxFilter == "all" or fxFilter == kind) and matches(id, itemName(id), e) then
                    out[#out + 1] = { id = id, e = e, kind = kind }
                end
            end
            if fxFilter == "all" or fxFilter == "builtin" then
                local b = {}
                for id in pairs(ns.ITEM_BUFFS or {}) do if not s.customBuffs[id] then b[#b + 1] = id end end
                table.sort(b, function(x, y) return itemName(x) < itemName(y) end)
                for _, id in ipairs(b) do
                    if matches(id, itemName(id), ns.ITEM_BUFFS[id]) then
                        out[#out + 1] = { id = id, e = ns.ITEM_BUFFS[id], kind = s.hiddenBuffs[id] and "off" or "builtin" }
                    end
                end
            end
            return out
        end
        local KIND = { learned = { "QOL_IT_CAT_LEARNED", "accent" }, own = { "QOL_IT_CAT_OWN", "textDim" },
            builtin = { "QOL_IT_CAT_BUILTIN", "muted" }, off = { "QOL_IT_CAT_OFF", "muted" } }
        local function rowAt(i)
            local r = t.rows[i]
            if r then return r end
            r = CreateFrame("Button", nil, t)
            r:SetHeight(40)
            r.line = UI.Fill(r, "borderDim", "BACKGROUND")
            r.line:SetPoint("TOPLEFT"); r.line:SetPoint("TOPRIGHT"); ns.UI.Hair(r.line)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(26, 26)
            r.icon:SetPoint("LEFT", 0, 0)
            Theme.Crop(r.icon)
            r.name = col(r)
            r.buff = col(r, nil, 12, "textDim")
            r.badge = badge(r)
            r.b1 = UI.Button(r, "", 84, 24, function(self) if self.fn then self.fn(); pane.Refresh() end end)
            r.b2 = UI.Button(r, "", 72, 24, function(self) if self.fn then self.fn(); pane.Refresh() end end)
            r.b1:SetPoint("RIGHT", 0, 0)
            r.b2:SetPoint("RIGHT", r.b1, "LEFT", -6, 0)
            r:SetScript("OnEnter", function(self)
                if not self.id then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.id)
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            t.rows[i] = r
            return r
        end
        fxCard:Add(t, function(w)
            local list = entries()
            local c1, c2, c3 = 0, math.floor(w * 0.36), math.floor(w * 0.66)
            t.h1:ClearAllPoints(); t.h1:SetPoint("LEFT", t.head, "LEFT", c1, 0)
            t.h2:ClearAllPoints(); t.h2:SetPoint("LEFT", t.head, "LEFT", c2, 0)
            t.h3:ClearAllPoints(); t.h3:SetPoint("LEFT", t.head, "LEFT", c3, 0)
            t.head:ClearAllPoints(); t.head:SetPoint("TOPLEFT"); t.head:SetPoint("TOPRIGHT")
            local n = math.min(#list, MAX)
            for i = 1, n do
                local d = list[i]
                local r = rowAt(i)
                r.id = d.id
                r.icon:SetTexture(Items.Icon(d.id) or 134400)
                r.icon:SetDesaturated(d.kind == "off")
                r.name:ClearAllPoints(); r.name:SetPoint("LEFT", r, "LEFT", 36, 0); r.name:SetWidth(c2 - 44)
                r.name:SetText(itemName(d.id))
                r.name:SetTextColor(Theme.Color(d.kind == "off" and "muted" or "text"))
                local buffs = {}
                for _, sid in ipairs(d.e and (d.e.buffs or d.e) or {}) do buffs[#buffs + 1] = spellName(sid) or ("#" .. sid) end
                r.buff:ClearAllPoints(); r.buff:SetPoint("LEFT", r, "LEFT", c2, 0); r.buff:SetWidth(c3 - c2 - 10)
                r.buff:SetText(#buffs > 0 and table.concat(buffs, ", ") or L.QOL_IT_CAT_NONE)
                local k = KIND[d.kind]
                r.badge:Set(L[k[1]], k[2])
                r.badge:ClearAllPoints(); r.badge:SetPoint("LEFT", r, "LEFT", c3, 0)
                local id = d.id
                if d.kind == "learned" or d.kind == "own" then
                    r.b1.label:SetText(d.kind == "learned" and L.QOL_IT_FX_FORGET or L.QOL_IT_FX_DELETE)
                    r.b1.fn = function() IM.RemoveBuffEntry(id) end
                    r.b2:Hide()
                else
                    local off = d.kind == "off"
                    r.b1.label:SetText(off and L.QOL_IT_FX_ON or L.QOL_IT_FX_OFF)
                    r.b1.fn = function() IM.Shared().hiddenBuffs[id] = (not off) and true or nil end
                    r.b2:Hide()
                end
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -24 - (i - 1) * 40)
                r:SetPoint("TOPRIGHT", 0, -24 - (i - 1) * 40)
                r:Show()
            end
            for i = n + 1, #t.rows do t.rows[i]:Hide(); t.rows[i].id = nil end
            local y = 24 + n * 40
            t.more:ClearAllPoints(); t.more:SetPoint("TOPLEFT", 0, -y - 8)
            if #list == 0 then
                t.more:SetText(L.QOL_IT_CAT_EMPTY); y = y + 30
            elseif #list > MAX then
                t.more:SetText(L.QOL_IT_FX_MORE:format(#list - MAX)); y = y + 30
            else
                t.more:SetText("")
            end
            return y
        end)
        lists.itCat = { Rebuild = function() relayout() end }
    end
    local addCard = newCard("fx", L.QOL_IT_CAT_ADD, { wide = true })
    note(addCard, L.QOL_IT_FX_ADD_NOTE)
    do
        local f = CreateFrame("Frame")
        f.item = UI.EditBox(f, 210, 26, L.QOL_IT_FX_ITEM_PH)
        f.item:SetPoint("TOPLEFT", 0, 0)
        f.buffs = UI.EditBox(f, 220, 26, L.QOL_IT_FX_BUFF_PH)
        f.buffs:SetPoint("LEFT", f.item, "RIGHT", 8, 0)
        f.buffs:SetPoint("RIGHT", f, "RIGHT", -96, 0)
        local function add()
            local text = ((f.item:GetText() or "") .. " " .. (f.buffs:GetText() or "")):gsub("^%s+", ""):gsub("%s+$", "")
            if text == "" then return end
            local id, err = IM.AddBuffEntry(text)
            if id then ns.Print(L.QOL_ADDED:format(tostring(text))); f.item:SetText(""); f.buffs:SetText("")
            else ns.Print(err == "buffs" and L.QOL_IT_CAT_NEED_BUFF or L.QOL_IT_CAT_UNKNOWN) end
            pane.Refresh()
        end
        f.item.onEnter, f.buffs.onEnter = add, add
        f.add = UI.Button(f, L.QOL_IT_FX_ADD_BTN, 88, 26, add)
        UI.AccentButton(f.add)
        f.add:SetPoint("TOPRIGHT", 0, 0)
        local function take(slot)
            local id, r = IM.TakeNewestBuff(slot)
            if id then ns.Print(L.QOL_IT_CAT_TAKEN:format(IM.EquippedName(slot) or ("#" .. id), tostring(r)))
            else ns.Print(L.QOL_IT_CAT_NO_BUFF) end
            pane.Refresh()
        end
        f.t1 = UI.Button(f, L.QOL_IT_CAT_TAKE13, 200, 26, function() take(13) end, "sparkles")
        f.t1.tip = { L.QOL_IT_CAT_TAKE_TIP }
        f.t1:SetPoint("TOPLEFT", 0, -36)
        f.t2 = UI.Button(f, L.QOL_IT_CAT_TAKE14, 200, 26, function() take(14) end, "sparkles")
        f.t2.tip = { L.QOL_IT_CAT_TAKE_TIP }
        f.t2:SetPoint("LEFT", f.t1, "RIGHT", 8, 0)
        lists.itCatAdd = f.item
        addCard:Add(f, 64)
    end

    ---------------------------------------------------------------------
    -- layout: header, live card, tabs, then the cards of the view
    -- (two half cards side by side where there is room)
    ---------------------------------------------------------------------
    local busy, again = false, false
    local foldsDone = {}
    relayout = function()
        if busy then again = true; return end
        busy = true
        local loops = 0
        repeat
            again = false
            loops = loops + 1
            local W = math.floor((child:GetWidth() or 0) - 4)
            if W < 100 then W = 700 end
            local y = 0
            local function place(f, x, w, h)
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
                f:SetSize(w, h)
                f:Show()
            end
            -- (the character and Copy from moved into the page head's tag)
            head:Hide()
            place(liveCard, 0, W, 128); y = y + 128 + 12
            tabsRow:Hide()
            local two = W >= TWO_COLS
            local half = math.floor((W - GAP) / 2)
            local shown = {}
            for _, e in ipairs(cards) do
                if e.view == view then shown[#shown + 1] = e
                elseif e.view ~= "all" then e.card:Hide() end
            end
            -- wide windows: the first two cards of a view open, the rest closed (once per view)
            if two and not foldsDone[view] then
                foldsDone[view] = true
                local n = 0
                for _, e in ipairs(shown) do
                    if not e.wide then n = n + 1; if n > 2 then e.card.collapsed = true end end
                end
            end
            -- two columns: the next card into the shorter one; wide cards across both
            local colY = { y, y }
            for _, e in ipairs(shown) do
                if two and not e.wide then
                    local c = (colY[2] < colY[1]) and 2 or 1
                    local x = c == 1 and 0 or half + GAP
                    local w = c == 1 and half or (W - x)
                    local h = e.card:Fit(w)
                    y = colY[c]
                    place(e.card, x, w, h)
                    colY[c] = colY[c] + h + GAP
                else
                    local top = math.max(colY[1], colY[2])
                    y = top
                    local h = e.card:Fit(W)
                    place(e.card, 0, W, h)
                    colY[1], colY[2] = top + h + GAP, top + h + GAP
                end
            end
            y = math.max(colY[1], colY[2])
            child:SetHeight(y + 20)
        until not again or loops >= 3
        if scroll.UpdateBar then scroll.UpdateBar() end
        busy = false
    end
    child:HookScript("OnSizeChanged", function() relayout() end)

    function pane.Refresh()
        chips.Rebuild()
        for _, l in ipairs({ list1, list2, own }) do l.Rebuild() end
        for _, fn in ipairs(repaints) do ns.Safe(fn) end
        for _, c in ipairs(refreshers) do if c.Refresh then ns.Safe(c.Refresh, c) end end
        tabs:Select(view)
        relayout()
    end
    pane.SearchHits = function(q)
        q = (q or ""):lower()
        if q == "" then return 0 end
        local n = 0
        for _, l in ipairs(labels) do if tostring(l):lower():find(q, 1, true) then n = n + 1 end end
        return n
    end
    pane.SearchApply = function() end
    Q.ItemsRefresh = function() pane.Refresh() end
    Q.ItemsLabels = labels
    pane:SetScript("OnShow", function() pane.Refresh() end)
    UI.AcceptLinks(lists.itCatAdd)
    pane.Refresh()
    form.built = true
    return pane
end
