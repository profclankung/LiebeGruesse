-- A list of entries as lines that open (design 3: Texts, Debuffs, Auto need,
-- notification types):
--   switch · icon · name · a sample in its colour · when it comes · chevron
-- A click on a line opens its settings right under it, in up to three columns
-- (each api:Heading starts one) – the same calls as a popover:
--   build(api): api:Toggle(label, get, set) · api:Slider(label, min, max, step, get, set, fmt)
--               api:Dropdown(label, items, get, set) · api:Multi(label, items, get, set, none)
--               api:Edit(label, get, set, placeholder) · api:Color(label, get, set, hasAlpha, reset)
--               api:Info(label, text) · api:Heading(text) · api:Button(label, text, fn, icon)  (buttons: a line below)
--   UI.FoldList(form, fill, o) -> f (f.Rebuild(), f.Open(key))
--   fill() -> { { key, title, icon, glyph, sample, sampleColor = { r, g, b }, when, get, set, build, changed,
--                 remove, removeTip, tip = fn -> lines, onOpen = fn (its settings were opened) }, ... }
--   o.onMove(from, to): lines can be dragged into another order
local _, ns = ...
local UI, L, Theme = ns.UI, ns.L, ns.Theme

local LINE_H, ROW_H, COL_GAP = 42, 34, 24

---------------------------------------------------------------------------
-- the settings of an open line: columns of rows (label left, control right)
---------------------------------------------------------------------------
local function inlineSettings(parent, build, onChange)
    local box = CreateFrame("Frame", nil, parent)
    local groups, buttons, controls = {}, {}, {}
    local cur
    local function changed()
        for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end
        if onChange then ns.Safe(onChange) end
    end
    local function group(title)
        cur = { title = title, rows = {} }
        groups[#groups + 1] = cur
        if title then
            cur.head = UI.Text(box, 10, "muted", "LEFT", nil, true)
            cur.head:SetText(ns.Upper(title))
        end
        return cur
    end
    local function row(label, ctl, w)
        if not cur then group(nil) end
        local r = CreateFrame("Frame", nil, box)
        r:SetHeight(ROW_H)
        r.label = UI.Text(r, 12, "text", "LEFT")
        r.label:SetPoint("LEFT", 0, 0)
        r.label:SetWordWrap(false)
        r.label:SetText(label or "")
        r.ctlW = w
        if ctl then
            ctl:SetParent(r)
            ctl:ClearAllPoints()
            ctl:SetPoint("RIGHT", r, "RIGHT", 0, 0)
            r.ctl = ctl
            if ctl.Refresh then controls[#controls + 1] = ctl end
        end
        r.line = UI.Fill(r, "borderDim", "ARTWORK")
        r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
        UI.Hair(r.line)
        cur.rows[#cur.rows + 1] = r
        return r
    end
    local api = {}
    function api:Heading(text) group(text) end
    function api:Toggle(label, get, set)
        local t = UI.Toggle(box, get, function(v) ns.Safe(set, v); changed() end)
        row(label, t, 40)
        return t
    end
    function api:Slider(label, minV, maxV, step, get, set, fmt)
        local s = UI.Slider(box, nil, minV, maxV, step, get, function(v) ns.Safe(set, v); if onChange then ns.Safe(onChange) end end, fmt)
        s:SetWidth(150)
        row(label, s, 150)
        return s
    end
    function api:Dropdown(label, items, get, set)
        local d = UI.Dropdown(box, 150, items, get, function(v) ns.Safe(set, v); changed() end)
        row(label, d, 150)
        return d
    end
    function api:Edit(label, get, set, placeholder)
        local e = UI.EditBox(box, 150, 24, placeholder)
        local function commit(self)
            local text = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
            ns.Safe(set, text)
            changed()
        end
        e.onEnter, e.onCommit = commit, commit
        e.Refresh = function(self) if not self:HasFocus() then self:SetText(get() or "") end end
        UI.AcceptLinks(e)
        row(label, e, 150)
        return e
    end
    function api:Multi(label, items, get, set, none)
        local d = UI.Dropdown(box, 150, items, function() return nil end, function() end)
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
        row(label, d, 150)
        return d
    end
    function api:Color(label, get, set, hasAlpha, reset)
        local holder = CreateFrame("Frame", nil, box)
        local c = UI.ColorChoice(holder, get, function(...) ns.Safe(set, ...); if onChange then ns.Safe(onChange) end end, hasAlpha)
        c:SetPoint("RIGHT", 0, 0)
        local w = c:GetWidth() or 80
        if reset then
            local back = UI.IconButton(holder, "rotate-ccw", 16, function() ns.Safe(reset); changed() end)
            back:SetPoint("RIGHT", c, "LEFT", -8, 0)
            back.tip = L.TEXT_COLOR_RESET
            w = w + 24
        end
        holder:SetSize(w, 24)
        holder.Refresh = function() if c.Refresh then c:Refresh() end end
        row(label, holder, w)
        return c
    end
    function api:Info(label, text)
        local t = UI.Text(box, 12, "textDim", "RIGHT")
        t:SetText(text or "")
        local r = row(label, nil, 0)
        t:SetParent(r)
        t:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        t:SetPoint("LEFT", r.label, "RIGHT", 10, 0)
        return t
    end
    function api:Button(_, text, fn, icon)
        local b = UI.Button(box, text, 10, 26, function() ns.Safe(fn); changed() end, icon)
        b:SetWidth(math.max(90, b:NeededWidth() + 8))
        buttons[#buttons + 1] = b
        return b
    end
    ns.Safe(build, api)
    for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end

    -- columns as wide as the line allows (narrow: one below the other)
    function box.Fit(w)
        local cols = math.min(#groups, w >= 760 and 3 or (w >= 480 and 2 or 1))
        cols = math.max(1, cols)
        local cw = math.floor((w - (cols - 1) * COL_GAP) / cols)
        local colH = {}
        for c = 1, cols do colH[c] = 0 end
        for gi, g in ipairs(groups) do
            -- the next group into the shortest column (in order while they are even)
            local c = ((gi - 1) % cols) + 1
            if gi > cols then
                for k = 1, cols do if colH[k] < colH[c] then c = k end end
            end
            local x, y = (c - 1) * (cw + COL_GAP), colH[c]
            if g.head then
                g.head:ClearAllPoints()
                g.head:SetPoint("TOPLEFT", box, "TOPLEFT", x, -(y + 6))
                y = y + 22
            end
            for i, r in ipairs(g.rows) do
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", box, "TOPLEFT", x, -y)
                r:SetWidth(cw)
                r.label:SetPoint("RIGHT", r, "RIGHT", -((r.ctlW or 0) + 10), 0)
                r.line:SetShown(i < #g.rows)
                y = y + ROW_H
            end
            colH[c] = y + 8
        end
        local h = 0
        for c = 1, cols do h = math.max(h, colH[c]) end
        -- the buttons: one line below the columns
        local x = 0
        for _, b in ipairs(buttons) do
            b:ClearAllPoints()
            if x > 0 and x + b:GetWidth() > w then x = 0; h = h + 32 end
            b:SetPoint("TOPLEFT", box, "TOPLEFT", x, -(h + 4))
            x = x + b:GetWidth() + 8
        end
        if #buttons > 0 then h = h + 36 end
        box:SetHeight(math.max(1, h))
        return h
    end
    function box.Refresh() for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end end
    return box
end
UI.InlineSettings = inlineSettings

---------------------------------------------------------------------------
-- the list
---------------------------------------------------------------------------
function UI.FoldList(form, fill, o)
    o = o or {}
    local f = CreateFrame("Frame")
    f.lines, f.data = {}, {}
    f.onMove = o.onMove
    f.drop = UI.Fill(f, "accent", "OVERLAY")
    f.drop:SetHeight(2)
    f.drop:Hide()
    f.empty = UI.Text(f, 11, "muted")
    f.empty:SetPoint("TOPLEFT", 18, -12)
    local place

    local function paint(r)
        local d = r.data
        if not d then return end
        local on = not d.get or (d.get() and true or false)
        if r.toggle then r.toggle:Refresh() end
        r.title:SetTextColor(Theme.Color(on and "text" or "muted"))
        r.icon:SetDesaturated(not on)
        r.icon:SetAlpha(on and 1 or 0.45)
        r.sample:SetAlpha(on and 1 or 0.45)
        local open = f.openKey ~= nil and f.openKey == d.key
        local ar, ag, ab = Theme.Color("accent")
        r.bg:SetColorTexture(ar, ag, ab, open and 0.05 or 0)
        r.hover:SetShown(r.hot == true and not open)
        Theme.SetIcon(r.chev, open and "chevron-up" or "chevron-down")
        r.chev:SetShown(d.build ~= nil)
        r.remove:SetShown(d.remove ~= nil and (r.hot == true or open))
    end

    -- where a dragged line lands: before line n (by the cursor's height)
    local function slotAt()
        local top, left = f:GetTop(), f:GetLeft()
        if not top or not GetCursorPosition then return nil end
        local cx, cy = GetCursorPosition()
        local sc = f:GetEffectiveScale()
        local y, x = top - cy / sc, cx / sc - (left or 0)
        local col = (f.twoCols and x > (f:GetWidth() or 0) / 2) and 2 or 1
        local last
        for i, r in ipairs(f.lines) do
            if r:IsShown() and r.top and (r.col or 1) == col then
                if y < r.top + LINE_H / 2 then return i, r.top, r.left, r.lw end
                last = r
            end
        end
        if last then return last.index + 1, last.top + (last:GetHeight() or LINE_H), last.left, last.lw end
        return #f.data + 1, f.bottom or 0, 0, f:GetWidth()
    end

    local function newLine()
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(LINE_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(0, 0, 0, 0)
        r.hover = UI.Fill(r, "hover", "BACKGROUND")
        r.hover:SetPoint("TOPLEFT", 0, 0); r.hover:SetPoint("TOPRIGHT", 0, 0); r.hover:SetHeight(LINE_H)
        r.hover:Hide()
        r.rule = UI.Fill(r, "borderDim", "ARTWORK")
        r.rule:SetPoint("BOTTOMLEFT", 0, 0); r.rule:SetPoint("BOTTOMRIGHT", 0, 0)
        UI.Hair(r.rule)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.title = UI.Text(r, 13, "text", "LEFT", nil, true)
        r.title:SetWordWrap(false)
        r.sample = UI.Text(r, 12, "text", "LEFT", nil, true)
        r.sample:SetWordWrap(false)
        r.when = UI.Text(r, 11, "muted", "LEFT")
        r.when:SetWordWrap(false)
        r.chev = UI.Icon(r, "chevron-down", 12, "muted")
        r.remove = UI.IconButton(r, "x", 16, function() if r.data and r.data.remove then r.data.remove(); f.Rebuild() end end, true)
        r.remove:SetFrameLevel(r:GetFrameLevel() + 3)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self)
            local d = self.data
            if not d then return end
            if d.build then
                if f.openKey == d.key then f.openKey = nil else f.openKey = d.key end
                f.Rebuild()
                if UI.Sound then UI.Sound("toggle") end
            elseif d.get and d.set then
                d.set(not d.get()); paint(self)
            end
        end)
        r:SetScript("OnEnter", function(self)
            self.hot = true; paint(self)
            local d = self.data
            if not (d and d.tip) then return end
            local lines = {}
            for _, l in ipairs(d.tip() or {}) do lines[#lines + 1] = l end
            if f.onMove then lines[#lines + 1] = Theme.HexColor("muted", L.QOL_TILE_DRAG) end
            UI.Tooltip(self, d.title or "", lines)
        end)
        r:SetScript("OnLeave", function(self)
            self.hot = self.remove:IsMouseOver() or (self.toggle and self.toggle:IsMouseOver()) or false
            paint(self); GameTooltip:Hide()
        end)
        r.remove:HookScript("OnEnter", function() r.hot = true; paint(r) end)
        if f.onMove then
            r:RegisterForDrag("LeftButton")
            r:SetScript("OnDragStart", function(self)
                GameTooltip:Hide()
                f.dragFrom = self.index
                self:SetAlpha(0.5)
                ns.OnUpdate(f, "FoldList.lua: drag", function()
                    local slot, at, x0, lw = slotAt()
                    f.dropAt = slot
                    f.drop:ClearAllPoints()
                    f.drop:SetPoint("TOPLEFT", x0 or 0, -(at or 0) + 1)
                    f.drop:SetWidth(lw or f:GetWidth() or 100)
                    f.drop:Show()
                end)
            end)
            r:SetScript("OnDragStop", function(self)
                self:SetAlpha(1)
                ns.OnUpdate(f, "FoldList.lua: drag", nil)
                f.drop:Hide()
                local from, slot = f.dragFrom, f.dropAt
                f.dragFrom, f.dropAt = nil, nil
                f.Drop(from, slot)
            end)
        end
        return r
    end

    -- one line at x0 / y, lw wide; returns its height
    local function layoutLine(r, x0, y, lw)
        local d = r.data
        local sampleX = math.floor(lw * (f.twoCols and 0.52 or 0.40))
        local whenX = math.floor(lw * (f.twoCols and 0.78 or 0.64))
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", f, "TOPLEFT", x0, -y)
        r:SetWidth(lw)
        r.top, r.left, r.lw = y, x0, lw
        local x = 18
        if r.toggle then
            r.toggle:ClearAllPoints()
            r.toggle:SetPoint("LEFT", r, "TOPLEFT", x, -LINE_H / 2)
            x = x + 54
        end
        r.icon:ClearAllPoints()
        if d.icon or d.glyph then
            r.icon:SetPoint("LEFT", r, "TOPLEFT", x, -LINE_H / 2)
            r.icon:Show()
            x = x + 32
        else
            r.icon:Hide()
        end
        r.title:ClearAllPoints()
        r.title:SetPoint("LEFT", r, "TOPLEFT", x, -LINE_H / 2)
        r.title:SetWidth(math.max(40, sampleX - x - 12))
        r.sample:ClearAllPoints()
        r.sample:SetPoint("LEFT", r, "TOPLEFT", sampleX, -LINE_H / 2)
        r.sample:SetWidth(math.max(30, whenX - sampleX - 12))
        r.when:ClearAllPoints()
        r.when:SetPoint("LEFT", r, "TOPLEFT", whenX, -LINE_H / 2)
        r.when:SetWidth(math.max(30, lw - whenX - 64))
        r.chev:ClearAllPoints()
        r.chev:SetPoint("RIGHT", r, "TOPRIGHT", -18, -LINE_H / 2)
        r.remove:ClearAllPoints()
        r.remove:SetPoint("RIGHT", r, "TOPRIGHT", d.build and -40 or -16, -LINE_H / 2)
        local h = LINE_H
        if r.body then
            local inset = f.twoCols and 18 or 72
            r.body:ClearAllPoints()
            r.body:SetPoint("TOPLEFT", r, "TOPLEFT", inset, -(LINE_H + 4))
            local bh = r.body.Fit(lw - inset - 24)
            r.body:SetWidth(lw - inset - 24)
            h = LINE_H + 4 + bh + 14
        end
        r:SetHeight(h)
        return h
    end

    -- the lines below each other; o.columns: two side by side on wide lists
    place = function()
        local w = f:GetWidth() or 0
        if w < 50 then return end
        f.twoCols = o.columns and w >= 760 or false
        local y = 0
        if f.twoCols then
            local gap = 16
            local cw = math.floor((w - gap) / 2)
            local shown = {}
            for _, r in ipairs(f.lines) do if r:IsShown() then shown[#shown + 1] = r end end
            for k = 1, #shown, 2 do
                local a, b = shown[k], shown[k + 1]
                a.col = 1
                local h = layoutLine(a, 0, y, cw)
                if b then
                    b.col = 2
                    h = math.max(h, layoutLine(b, cw + gap, y, w - cw - gap))
                end
                y = y + h
            end
        else
            for _, r in ipairs(f.lines) do
                if r:IsShown() then r.col = 1; y = y + layoutLine(r, 0, y, w) end
            end
        end
        f.bottom = y
        local total = math.max(#f.data == 0 and 40 or 1, y)
        if math.abs((f:GetHeight() or 0) - total) > 0.5 then
            f:SetHeight(total)
            if form.built then form:Layout() end
        end
    end
    Theme.OnApply(function() place() end)
    f:SetScript("OnSizeChanged", function(_, w)
        if f.lastW and math.abs(f.lastW - w) < 1 then return end
        f.lastW = w
        place()
    end)

    function f.Rebuild()
        local data = fill() or {}
        f.data = data
        local labels = {}
        for i, d in ipairs(data) do
            d.key = d.key or i
            local r = f.lines[i] or newLine()
            f.lines[i] = r
            r.data, r.index = d, i
            if d.get and d.set and not r.toggle then
                r.toggle = UI.Toggle(r, function() return r.data and r.data.get and r.data.get() end,
                    function(v) if r.data and r.data.set then r.data.set(v); paint(r) end end)
                r.toggle:SetFrameLevel(r:GetFrameLevel() + 3)
            end
            if r.toggle then r.toggle:SetShown(d.get ~= nil) end
            if d.glyph then
                r.icon:SetTexture(Theme.Icon(d.glyph, 20)); r.icon:SetTexCoord(0, 1, 0, 1)
                r.icon:SetVertexColor(Theme.Color(d.glyphColor or "accent"))
            elseif d.icon then
                r.icon:SetTexture(d.icon); Theme.Crop(r.icon); r.icon:SetVertexColor(1, 1, 1)
            end
            r.title:SetText(d.title or "")
            r.sample:SetText(d.sample or "")
            local c = d.sampleColor
            if c then r.sample:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1) else r.sample:SetTextColor(Theme.Color("textDim")) end
            r.when:SetText(d.when or "")
            -- the open line: its settings below it (built anew – values may have changed)
            if r.body then r.body:Hide(); r.body:SetParent(nil); r.body = nil end
            if d.build and f.openKey == d.key then
                r.body = inlineSettings(r, d.build, function()
                    if d.changed then ns.Safe(d.changed) end
                    -- the line follows (sample, when) without closing
                    local nd = fill() or {}
                    for _, x in ipairs(nd) do
                        if (x.key or 0) == d.key then
                            r.sample:SetText(x.sample or ""); r.when:SetText(x.when or "")
                            local xc = x.sampleColor
                            if xc then r.sample:SetTextColor(xc[1] or 1, xc[2] or 1, xc[3] or 1) end
                        end
                    end
                    paint(r)
                end)
                r.body:Show()
                if d.onOpen then ns.Safe(d.onOpen) end
            end
            labels[#labels + 1] = d.title or ""
            if d.build then labels[#labels + 1] = UI.PopoverLabels(d.build) end
            r:Show()
            paint(r)
        end
        for i = #data + 1, #f.lines do
            local r = f.lines[i]
            r:Hide(); r.data = nil
            if r.body then r.body:Hide(); r.body:SetParent(nil); r.body = nil end
        end
        f.empty:SetText(#data == 0 and (f.emptyText or "") or "")
        -- the settings search finds the lines and what is inside them
        f.searchText = table.concat(labels, " ")
        place()
    end
    -- a dropped line: from its place to before line slot
    function f.Drop(from, slot)
        if not (f.onMove and from and slot) then return end
        local to = slot > from and slot - 1 or slot
        if to ~= from then f.onMove(from, to); f.Rebuild() end
    end
    function f.Open(key)
        f.openKey = key
        f.Rebuild()
    end
    return f
end
