-- Loot council page parts: ticking entries (Shift-click ticks a range), the
-- bar of the ticked entries, deleting with a second click and an undo – and
-- the History tab (every evening, search, filters, the player's card, clean up).
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

local K = {}
ns.CouncilKit = K
ns.CouncilTabs = ns.CouncilTabs or {}

---------------------------------------------------------------------------
-- A small check box
---------------------------------------------------------------------------
function K.CheckBox(parent, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(15, 15)
    UI.Round(b, 3)
    b:SetBackdropColor(UI.LOOK.check[1], UI.LOOK.check[2], UI.LOOK.check[3], 1)
    b:SetBackdropBorderColor(UI.LOOK.edge[1], UI.LOOK.edge[2], UI.LOOK.edge[3], 1)
    b.fill = UI.Fill(b, "accent", "ARTWORK")
    b.fill:SetPoint("TOPLEFT", 1, -1); b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    b.mark = UI.Icon(b, "check", 11, "bg", "OVERLAY")
    b.mark:SetPoint("CENTER")
    b.mark:SetVertexColor(0.07, 0.07, 0.07)
    function b:SetChecked(on)
        self.on = on and true or false
        self.fill:SetShown(self.on)
        self.mark:SetShown(self.on)
        if self.on then self:SetBackdropBorderColor(Theme.Color("accent"))
        else self:SetBackdropBorderColor(UI.LOOK.edge[1], UI.LOOK.edge[2], UI.LOOK.edge[3], 1) end
    end
    b:SetScript("OnClick", function(self, button) if onClick then onClick(self, button) end end)
    b:SetChecked(false)
    return b
end

---------------------------------------------------------------------------
-- Ticked entries of one list: Shift-click ticks everything between
---------------------------------------------------------------------------
function K.Selection(onChange)
    local sel = { keys = {}, last = nil }
    function sel:Count() local n = 0; for _ in pairs(self.keys) do n = n + 1 end; return n end
    function sel:Has(key) return self.keys[key] == true end
    function sel:Clear() wipe(self.keys); self.last = nil; if onChange then onChange() end end
    function sel:Toggle(key, rows)
        if IsShiftKeyDown and IsShiftKeyDown() and self.last and rows then
            local a, b
            for i, r in ipairs(rows) do
                if r.key == self.last then a = i end
                if r.key == key then b = i end
            end
            if a and b then
                if a > b then a, b = b, a end
                for i = a, b do if rows[i].r then self.keys[rows[i].key] = true end end
                self.last = key
                if onChange then onChange() end
                return
            end
        end
        self.keys[key] = not self.keys[key] or nil
        self.last = key
        if onChange then onChange() end
    end
    -- the ticked records among the rows shown (rows that went away drop out)
    function sel:Records(rows)
        local out, keep = {}, {}
        for _, r in ipairs(rows or {}) do
            if self.keys[r.key] and r.r then out[#out + 1] = r.r; keep[r.key] = true end
        end
        for k in pairs(self.keys) do if not keep[k] then self.keys[k] = nil end end
        return out
    end
    function sel:All(rows, on)
        wipe(self.keys)
        if on then for _, r in ipairs(rows or {}) do if r.r then self.keys[r.key] = true end end end
        if onChange then onChange() end
    end
    return sel
end

-- the check box column: drawn per line (decorate), a click ticks the row
function K.CheckDecorate(sel, rowsFn, inner)
    return function(line, row)
        if not line.cb then
            line.cb = K.CheckBox(line, function(self)
                if self.row then sel:Toggle(self.row.key, rowsFn()) end
            end)
            line.cb:SetPoint("LEFT", 12, 0)
            line.cb:SetFrameLevel(line:GetFrameLevel() + 6)
        end
        line.cb.row = row
        line.cb:SetShown(row ~= nil and row.r ~= nil)
        if row then line.cb:SetChecked(sel:Has(row.key)) end
        if inner then inner(line, row) end
    end
end

---------------------------------------------------------------------------
-- "Click again" within 4 seconds (no confirm dialog)
---------------------------------------------------------------------------
local armed = {}
function K.Armed(key) return armed[key] ~= nil and GetTime() < armed[key] end
function K.Arm(key, redraw)
    if K.Armed(key) then armed[key] = nil; return true end
    armed[key] = GetTime() + 4
    ns.After(4.05, function() if armed[key] and GetTime() >= armed[key] then armed[key] = nil; if redraw then redraw() end end end)
    return false
end
function K.Disarm(key) armed[key] = nil end

---------------------------------------------------------------------------
-- The bar of the ticked entries: tick all, count, the actions, ×
---------------------------------------------------------------------------
function K.SelectionBar(parent)
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(bar, 3, true)
    UI.Skin(bar, "panel", "borderDim")
    bar:SetHeight(40)
    bar.tint = UI.Fill(bar, "accent", "BACKGROUND")
    bar.tint:SetAllPoints(); bar.tint:SetAlpha(0.1)
    bar.all = K.CheckBox(bar, function() if bar.onAll then bar.onAll() end end)
    bar.all:SetPoint("LEFT", 13, 0)
    bar.all:SetChecked(true)
    bar.count = UI.Text(bar, 12.5, "text", nil, nil, true)
    bar.count:SetPoint("LEFT", bar.all, "RIGHT", 10, 0)
    bar.note = UI.Text(bar, 11, "textDim")
    bar.note:SetPoint("LEFT", bar.count, "RIGHT", 8, 0)
    bar.close = UI.IconButton(bar, "x", 22, function() if bar.onClose then bar.onClose() end end)
    bar.close:SetPoint("RIGHT", -8, 0)
    bar.buttons = {}
    -- buttons: { { text, icon, onClick, danger, width } } placed right to left before ×
    function bar:SetButtons(list)
        for _, b in ipairs(self.buttons) do b:Hide() end
        local prev = self.close
        for k = #list, 1, -1 do
            local d = list[k]
            local b = self.buttons[k]
            if not b then
                b = UI.Button(self, "", 100, 26, function(btn) if btn.fn then btn.fn() end end)
                self.buttons[k] = b
            end
            b.fn = d.onClick
            b:SetText((d.icon and (UI.Glyph(d.icon, d.danger and "bad" or "textDim", 12) .. " ") or "") .. d.text)
            b:SetWidth(d.width or math.ceil((b.text and b.text:GetStringWidth() or 80) + 28))
            if b.SetBackdropBorderColor then
                if d.danger then b:SetBackdropBorderColor(Theme.Color("bad")) else b:SetBackdropBorderColor(UI.LOOK.btnEdge[1], UI.LOOK.btnEdge[2], UI.LOOK.btnEdge[3], 1) end
            end
            if b.text then b.text:SetTextColor(Theme.Color(d.armed and "text" or (d.danger and "bad" or "text"))) end
            if b.SetBackdropColor and d.armed then local r, g, bb = Theme.Color("bad"); b:SetBackdropColor(r * 0.8, g * 0.8, bb * 0.8, 1)
            elseif b.SetBackdropColor then local B = UI.LOOK.button; b:SetBackdropColor(B[1], B[2], B[3], 1) end
            b:ClearAllPoints()
            b:SetPoint("RIGHT", prev, "LEFT", prev == self.close and -10 or -8, 0)
            b:Show()
            prev = b
        end
    end
    return bar
end

---------------------------------------------------------------------------
-- The undo bar: "2 entries deleted – for the whole guild · Undo · 8 s"
---------------------------------------------------------------------------
function K.UndoBar(parent)
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(bar, 3, true)
    UI.Skin(bar, "panel", "border")
    bar:SetHeight(40)
    bar.icon = UI.Icon(bar, "trash-2", 12, "textDim")
    bar.icon:SetPoint("LEFT", 16, 0)
    bar.text = UI.Text(bar, 12, "text", nil, nil, true)
    bar.text:SetPoint("LEFT", bar.icon, "RIGHT", 12, 0)
    bar.secs = UI.Text(bar, 11, "textDim", "RIGHT", nil, true)
    bar.secs:SetPoint("RIGHT", -14, 0)
    bar.undo = UI.Button(bar, UI.Glyph("rotate-ccw", "text", 12) .. " " .. L.LCH_UNDO, 72, 26, function() Council.UndoDelete() end)
    bar.undo:SetPoint("RIGHT", bar.secs, "LEFT", -10, 0)
    function bar:Update()
        local p = Council.PendingDelete()
        self:SetShown(p ~= nil)
        if not p then return end
        self.text:SetText(L.LCH_DELETED_N:format(p.n) .. (p.guild and (" – " .. L.LCH_FOR_GUILD) or ""))
        self.secs:SetText(("%d s"):format(math.max(0, math.ceil(p.untilT - GetTime()))))
    end
    bar:SetScript("OnShow", function(self)
        ns.OnUpdate(self, "HistoryTab.lua:undo", function(f, elapsed)
            f.acc = (f.acc or 0) + elapsed
            if f.acc < 0.25 then return end
            f.acc = 0
            f:Update()
        end)
    end)
    bar:SetScript("OnHide", function(self) ns.OnUpdate(self, "HistoryTab.lua:undo", nil) end)
    bar:Hide()
    ns.On("LG_COUNCIL_UNDO", function() bar:Update() end)
    return bar
end

-- the player picker of "Change winner": the group (the simulated raid in a test), then the guild
function K.WinnerMenu(records, done)
    local entries = { { title = L.LCH_CHANGE_WINNER } }
    local seen = {}
    local function add(key, name, class)
        if not key or seen[key] then return end
        seen[key] = true
        entries[#entries + 1] = { text = ns.ColorName(Names.Display(name or key), class), func = function()
            local n = 0
            for _, r in ipairs(records) do if Council.ChangeRecord(r, key, name) then n = n + 1 end end
            if n > 0 then ns.Print(L.LCH_CHANGED_N:format(n, Names.Display(name or key))) end
            if done then done() end
        end }
    end
    local anyTest = false
    for _, r in ipairs(records) do if r.testOnly then anyTest = true end end
    if anyTest then
        for _, f in ipairs(Council.testFakes or {}) do add(f.key, f.name, f.class) end
        for k = 1, 10 do local n = Council.TEST_NAMES[k]; add(Names.Key(n), n, Council.TEST_CLASSES[(k - 1) % 9 + 1]) end
    end
    for unit, key, name in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        add(key, name, class)
    end
    if #entries == 1 then entries[2] = { text = L.LCH_NOBODY, disabled = true } end
    UI.ContextMenu(entries)
end

---------------------------------------------------------------------------
-- The History tab
---------------------------------------------------------------------------
local hfilter = { query = "", raid = "all", answer = "all", class = "all" }
K.historyFilter = hfilter

function ns.CouncilTabs.History(holder, ctx)
    local tab = CreateFrame("Frame", nil, holder)
    tab:SetAllPoints()
    local SIDE_W = 230
    local rows = {}
    local current   -- the player shown on the card
    local currentRow
    local sel
    local list

    -- filters: search, raid, answer, class – Export on the right
    local search = UI.EditBox(tab, 200, 26, L.LCS_SEARCH)
    search:SetPoint("TOPLEFT", 0, 0)
    search.icon = UI.Icon(search, "search", 12, "muted")
    search.icon:SetPoint("LEFT", 9, 0)
    search:SetTextInsets(26, 8, 0, 0)
    if search.placeholder then search.placeholder:SetPoint("LEFT", 26, 0) end
    search.onChange = function(_, text)
        hfilter.query = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        ns.Debounce("lc-hist-search", 0.15, function() tab.Refresh() end)
    end
    local evDD = UI.Dropdown(tab, 150, function()
        local items = { { value = "all", text = L.LCH_ALL_RAIDS } }
        for k, e in ipairs((ctx.nights())) do
            if k > 40 then break end
            items[#items + 1] = { value = e.key, text = date("%a %d %b", e.t) .. (e.title and (" · " .. e.title) or "") }
            -- several raids that evening: each one alone as well
            for _, x in ipairs(e.raids or {}) do
                items[#items + 1] = { value = x.key, text = "      " .. (x.title or "?") .. Theme.HexColor("muted", "  " .. x.n) }
            end
        end
        return items
    end, function() return hfilter.raid end, function(v) hfilter.raid = v; tab.Refresh() end)
    evDD:SetPoint("LEFT", search, "RIGHT", 10, 0)
    local ansDD = UI.Dropdown(tab, 130, function()
        local items, seen = { { value = "all", text = L.LCH_EVERY_ANSWER } }, {}
        for _, r in ipairs(ctx.allRecords()) do
            if r.r and r.r ~= "" and not seen[r.r] then seen[r.r] = true; items[#items + 1] = { value = r.r, text = r.r } end
        end
        return items
    end, function() return hfilter.answer end, function(v) hfilter.answer = v; tab.Refresh() end)
    ansDD:SetPoint("LEFT", evDD, "RIGHT", 10, 0)
    local classDD = UI.Dropdown(tab, 130, function()
        local items = { { value = "all", text = L.LCH_EVERY_CLASS } }
        for _, c in ipairs(Council.TEST_CLASSES) do
            items[#items + 1] = { value = c, text = ns.ColorName((LOCALIZED_CLASS_NAMES_MALE or {})[c] or c, c) }
        end
        return items
    end, function() return hfilter.class end, function(v) hfilter.class = v; tab.Refresh() end)
    classDD:SetPoint("LEFT", ansDD, "RIGHT", 10, 0)
    local export = UI.Button(tab, L.LC_EXPORT, 84, 26, function() ctx.exportMenu(function() return tab.Shown() end) end)
    export:SetPoint("TOPRIGHT", 0, 0)
    export.tip = { L.LCS_EXPORT_TIP }

    local function classOf(r)
        local g = r.to and ns.Guild.Find(r.to)
        if g and g.class then return g.class end
        for _, f in ipairs(Council.testFakes or {}) do if Names.Same(f.key, r.to or "") then return f.class end end
    end
    local function match(r)
        if hfilter.raid ~= "all" then
            local _, of = ctx.raids()
            local key = of[r.id]
            local _, night = ctx.nights()
            if key ~= hfilter.raid and night[key or ""] ~= hfilter.raid then return false end
        end
        if hfilter.answer ~= "all" and r.r ~= hfilter.answer then return false end
        if hfilter.class ~= "all" and classOf(r) ~= hfilter.class then return false end
        return ctx.matches(r, hfilter.query)
    end
    function tab.Shown()
        local out = {}
        for _, row in ipairs(rows) do if not row.r.testOnly then out[#out + 1] = row.r end end
        return out
    end

    local function redraw() if list then list:Draw() end; tab.UpdateBar() end

    -- days (sorted by date): the date stands on the first row of a day, a rule above it
    local dayFirst, dayStamp = {}, nil
    local function dayKey(r) return date("%Y-%m-%d", r.t or 0) end
    local function firstOfDay(row)
        if not list or list.sortKey ~= "date" then return nil end
        local rs = list.rows or {}
        local stamp = tostring(rs) .. ":" .. #rs .. ":" .. tostring(list.sortDesc) .. ":" .. tostring(rs[1] and rs[1].key) .. ":" .. tostring(rs[#rs] and rs[#rs].key)
        if stamp ~= dayStamp then
            dayStamp = stamp
            wipe(dayFirst)
            local last
            for i, x in ipairs(rs) do
                local k = x.r and dayKey(x.r)
                if k ~= last then dayFirst[x] = i end
                last = k
            end
        end
        return dayFirst[row] ~= nil, dayFirst[row]
    end
    local function dayDecorate(line, row)
        if not line.dayRule then
            line.dayRule = UI.Fill(line, "accent", "OVERLAY")
            line.dayRule:SetHeight(1)
            line.dayRule:SetPoint("TOPLEFT", 6, 0); line.dayRule:SetPoint("TOPRIGHT", -6, 0)
            line.dayRule:SetAlpha(0.45)
        end
        local first, index = false, nil
        if row and row.r then first, index = firstOfDay(row) end
        line.dayRule:SetShown(first == true and (index or 1) > 1)
    end
    sel = K.Selection(function() redraw() end)

    -- the ticked entries
    local bar = K.SelectionBar(tab)
    bar:SetPoint("TOPLEFT", 0, -38); bar:SetPoint("TOPRIGHT", -(SIDE_W + 12), -38)
    bar.onAll = function() sel:All(rows, false) end
    bar.onClose = function() sel:Clear() end
    function tab.UpdateBar()
        local n = sel:Count()
        bar:SetShown(n > 0)
        if n == 0 then K.Disarm("hist-sel"); return end
        local recs = sel:Records(rows)
        bar.count:SetText(L.LCH_N_SELECTED:format(#recs))
        local same = true
        local ek = recs[1] and ctx.eveningKey(recs[1].t)
        for _, r in ipairs(recs) do if ctx.eveningKey(r.t) ~= ek then same = false end end
        bar.note:SetText(same and recs[1] and ("· " .. L.LCH_ALL_FROM:format(date("%a %d %b", recs[1].t or 0))) or "")
        local hot = K.Armed("hist-sel")
        bar:SetButtons({
            { text = hot and L.LCH_CLICK_AGAIN:format(#recs) or L.LCH_DELETE_N:format(#recs), icon = "trash-2", danger = true, armed = hot,
              onClick = function()
                  if K.Arm("hist-sel", tab.UpdateBar) then Council.DeleteSoon(recs); sel:Clear() else tab.UpdateBar() end
              end },
        })
    end

    list = UI.List(tab, {
        rowHeight = 34, sortKey = "date", sortDesc = true,
        columns = {
            { key = "sel", title = "", width = 30, noSort = true, text = function() return "" end },
            { key = "date", title = L.LCH_COL_DATE, width = 86,
              text = function(row)
                  local first = firstOfDay(row)
                  if first == false then return "" end
                  return Theme.HexColor("text", date("%a %d %b", row.r.t or 0))
              end,
              sort = function(row) return row.r.t or 0 end },
            { key = "item", title = L.COL_ITEM, flex = true, minWidth = 160, icon = function(row) return Items.Icon(row.r.i) end, iconSize = 24,
              iconBorder = function(row) return ctx.qualityColor(row) end,
              text = function(row) local info = Items.Info(row.r.i); return info and info.link or (Items.NameText and Items.NameText(row.r.i)) or "" end,
              sort = function(row) return row.name end },
            { key = "to", title = L.LCS_COL_CHARACTER, width = 122,
              text = function(row)
                  local notes = ns.CouncilNotes and ns.CouncilNotes.Count(row.r.to) or 0
                  return ctx.winnerText(row.r) .. (notes > 0 and (" " .. UI.Glyph("pencil", "warn", 11)) or "")
              end,
              sort = function(row) return row.r.to or "" end },
            { key = "r", title = L.LCX_COL_ANSWER, width = 96, pillMin = 64,
              text = function(row) return row.r.r and row.r.r ~= "" and (Council.Dot(ctx.responseColor(row.r.rk, row.r.r), 7) .. " " .. row.r.r) or Theme.HexColor("muted", "–") end,
              pill = function(row)
                  if not row.r.r or row.r.r == "" then return nil end
                  local c = ctx.responseColor(row.r.rk, row.r.r)
                  return c[1], c[2], c[3]
              end, sort = function(row) return row.r.r or "" end },
            { key = "v", title = L.LC_VOTES, width = 60, align = "CENTER", optional = 1,
              text = function(row)
                  local r = row.r
                  if not r.v and not r.vn then return Theme.HexColor("muted", "–") end
                  return (r.vn and ("%d / %d"):format(r.v or 0, r.vn) or tostring(r.v or 0))
              end, sort = function(row) return row.r.v or 0 end },
            { key = "edit", title = "", width = 28, align = "CENTER", noSort = true,
              text = function(row)
                  local may = Council.CanDeleteRecord(row.r)
                  if not may and not row.r.eb then return "" end
                  return UI.Glyph("pencil", row.r.eb and "accent" or "textDim", 12)
              end,
              onClick = function(row) if Council.CanDeleteRecord(row.r) then ns.CouncilAlerts.EditAward(row.r) end end,
              tip = function(row)
                  local lines = {}
                  if row.r.eb then lines[1] = L.LCH_EDITED_BY:format(Names.Display(row.r.eb), date("%d %b %H:%M", tonumber(row.r.et) or 0)) end
                  if Council.CanDeleteRecord(row.r) then lines[#lines + 1] = L.LCH_EDIT_TIP end
                  if #lines > 0 then return L.LCH_EDIT, lines end
              end },
            { key = "bin", title = "", width = 30, align = "CENTER", noSort = true,
              text = function(row)
                  if not Council.CanDeleteRecord(row.r) then return "" end
                  return UI.Glyph("trash-2", K.Armed("row:" .. row.key) and "bad" or "muted", 12)
              end,
              onClick = function(row)
                  if not Council.CanDeleteRecord(row.r) then return end
                  if K.Arm("row:" .. row.key, function() list:Draw() end) then Council.DeleteSoon({ row.r }) else list:Draw() end
              end,
              tip = function(row) return K.Armed("row:" .. row.key) and L.LCH_BIN_AGAIN or L.LCH_BIN_TIP end },
        },
        decorate = K.CheckDecorate(sel, function() return rows end, dayDecorate),
        rowMark = function(row) if sel:Has(row.key) then return "accent", 0.08 end end,
        onEnter = function(frame, row) Items.ShowTooltip(frame, row.r.i) end,
        onClick = function(row, button)
            if button == "RightButton" then ctx.recordMenu(row) return end
            current = row.r.to
            currentRow = row.key
            list:Draw()
            tab.FillCard()
        end,
        isSelected = function(row) return currentRow ~= nil and row.key == currentRow end,
    })
    list:SetEmptyText(L.LC_HISTORY_EMPTY)
    tab.list = list
    local undo = K.UndoBar(tab)
    undo:SetPoint("BOTTOMLEFT", 14, 14); undo:SetPoint("BOTTOMRIGHT", -(SIDE_W + 12 + 14), 14)
    undo:SetFrameLevel(list:GetFrameLevel() + 10)

    -- right: the player card and clean up
    local card = UI.Card(tab, 3)
    card:SetWidth(SIDE_W)
    card:SetPoint("TOPRIGHT", 0, -38)
    card.cap = UI.Text(card, 10, "textDim", "LEFT", nil, true)
    card.cap:SetPoint("TOPLEFT", 14, -14)
    card.cap:SetText(ns.Upper(L.LCH_PLAYER))
    card.name = UI.Text(card, 15, "text", "LEFT", nil, true)
    card.name:SetPoint("TOPLEFT", 14, -32)
    card.info = UI.Text(card, 11, "textDim")
    card.info:SetPoint("TOPLEFT", 14, -52)
    card.tiles = {}
    for k, def in ipairs({ { "LCH_30_DAYS", "warn" }, { "LCH_BIS", "warn" }, { "LCH_OFFSPEC", "lapis" } }) do
        local t = CreateFrame("Frame", nil, card, "BackdropTemplate")
        UI.Round(t, 3, true)
        UI.Skin(t, "row", "row")
        t:SetSize((SIDE_W - 28 - 12) / 3, 50)
        t:SetPoint("TOPLEFT", 14 + (k - 1) * ((SIDE_W - 28 - 12) / 3 + 6), -72)
        t.bar = UI.Fill(t, def[2], "ARTWORK")
        t.bar:SetWidth(2); t.bar:SetPoint("TOPLEFT"); t.bar:SetPoint("BOTTOMLEFT")
        t.cap = UI.Text(t, 9.5, "textDim", "LEFT", nil, true)
        t.cap:SetPoint("TOPLEFT", 9, -8)
        t.cap:SetText(ns.Upper(L[def[1]]))
        t.value = UI.Text(t, 18, "text", "LEFT", nil, true)
        t.value:SetPoint("TOPLEFT", 9, -24)
        card.tiles[k] = t
    end
    card.latestCap = UI.Text(card, 10, "textDim", "LEFT", nil, true)
    card.latestCap:SetPoint("TOPLEFT", 14, -134)
    card.latestCap:SetText(ns.Upper(L.LCH_LATEST))
    card.latest = {}
    for k = 1, 3 do
        local l = UI.Text(card, 11, "text")
        l:SetPoint("TOPLEFT", 14, -134 - k * 19)
        l:SetPoint("TOPRIGHT", -12, -134 - k * 19)
        l:SetHeight(14); l:SetWordWrap(false)
        card.latest[k] = l
    end
    card.notes = CreateFrame("Button", nil, card, "BackdropTemplate")
    UI.Round(card.notes, 3, true)
    UI.Skin(card.notes, "row", "borderDim")
    card.notes:SetPoint("TOPLEFT", 14, -214); card.notes:SetPoint("TOPRIGHT", -14, -214)
    card.notes:SetBackdropBorderColor(Theme.Color("warn"))
    card.notes.head = UI.Text(card.notes, 11, "warn", "LEFT", nil, true)
    card.notes.head:SetPoint("TOPLEFT", 10, -9)
    card.notes.text = UI.Text(card.notes, 11, "text")
    card.notes.text:SetPoint("TOPLEFT", 10, -26); card.notes.text:SetPoint("TOPRIGHT", -10, -26)
    card.notes.text:SetWordWrap(true); card.notes.text:SetJustifyH("LEFT")
    card.notes.by = UI.Text(card.notes, 10, "textDim")
    card.notes:SetScript("OnClick", function()
        if current and ns.CouncilNotes.Allowed() then ns.CouncilAlerts.Notes(current, nil, false) end
    end)
    card.empty = UI.Text(card, 11, "muted")
    card.empty:SetPoint("TOPLEFT", 14, -32); card.empty:SetPoint("TOPRIGHT", -14, -32)
    card.empty:SetWordWrap(true); card.empty:SetJustifyH("LEFT")
    card.empty:SetText(L.LCH_PICK_PLAYER)

    function tab.FillCard()
        local key = current
        for _, region in ipairs({ card.name, card.info, card.latestCap, card.notes }) do region:SetShown(key ~= nil) end
        for _, t in ipairs(card.tiles) do t:SetShown(key ~= nil) end
        for _, l in ipairs(card.latest) do l:SetShown(key ~= nil) end
        card.empty:SetShown(key == nil)
        local h = 70
        if key then
            local g = ns.Guild.Find(key)
            local class = (g and g.class)
            for _, f in ipairs(Council.testFakes or {}) do if not class and Names.Same(f.key, key) then class = f.class end end
            card.name:SetText(ns.ColorName(g and g.name or Names.Display(key), class))
            local parts = {}
            if class then parts[#parts + 1] = (LOCALIZED_CLASS_NAMES_MALE or {})[class] or class end
            if g and g.rank then parts[#parts + 1] = g.rank end
            card.info:SetText(table.concat(parts, " · "))
            local n, won = Council.WonRecent(key, 30)
            local bis, off = 0, 0
            for _, r in ipairs(won) do
                local k2 = ctx.kind(r)
                if k2 == "main" then bis = bis + 1 elseif k2 == "off" then off = off + 1 end
            end
            card.tiles[1].value:SetText(tostring(n))
            card.tiles[2].value:SetText(tostring(bis))
            card.tiles[3].value:SetText(tostring(off))
            for k = 1, 3 do
                local r = won[k]
                card.latest[k]:SetText(r and (Theme.HexColor("textDim", date("%d %b", r.t or 0)) .. "   " .. (Items.Link(r.i) or "")) or "")
            end
            h = 214
            local N = ns.CouncilNotes
            local notes = N and N.Allowed() and N.For(key) or {}
            card.notes:SetShown(N and N.Allowed() or false)
            if N and N.Allowed() then
                card.notes.head:SetText(UI.Glyph("pencil", "warn", 11) .. " " .. L.LCX_NOTES_N:format(#notes))
                local first = notes[1]
                card.notes.text:SetText(first and first.x or Theme.HexColor("muted", L.LCH_NO_NOTES))
                card.notes.text:SetWidth(SIDE_W - 48)
                card.notes.by:ClearAllPoints()
                local th = math.ceil(card.notes.text:GetStringHeight() or 14)
                card.notes.by:SetPoint("TOPLEFT", 10, -26 - th - 4)
                card.notes.by:SetText(first and (Names.Display(first.by or "") .. " · " .. date("%d %b", first.t or 0)) or "")
                local nh = 26 + th + (first and 20 or 6)
                card.notes:SetHeight(nh)
                h = h + nh + 14
            end
        end
        card:SetHeight(h)
    end

    -- clean up: one evening, players gone from the guild, older than 90 days
    local clean = UI.Card(tab, 3)
    clean:SetWidth(SIDE_W)
    clean:SetPoint("TOPRIGHT", card, "BOTTOMRIGHT", 0, -12)
    clean.cap = UI.Text(clean, 10, "textDim", "LEFT", nil, true)
    clean.cap:SetPoint("TOPLEFT", 14, -14)
    clean.cap:SetText(ns.Upper(L.LCH_CLEAN_UP))
    local function cleanButton(y, text, onClick)
        local b = CreateFrame("Button", nil, clean, "BackdropTemplate")
        UI.Round(b, 3)
        b:SetBackdropColor(UI.LOOK.button[1], UI.LOOK.button[2], UI.LOOK.button[3], 1)
        b:SetBackdropBorderColor(UI.LOOK.btnEdge[1], UI.LOOK.btnEdge[2], UI.LOOK.btnEdge[3], 1)
        b:SetHeight(28)
        b:SetPoint("TOPLEFT", 14, y); b:SetPoint("TOPRIGHT", -14, y)
        b.text = UI.Text(b, 11.5, "text", "LEFT", nil, true)
        b.text:SetPoint("LEFT", 12, 0)
        b.text:SetText(text)
        b.count = CreateFrame("Frame", nil, b, "BackdropTemplate")
        UI.Round(b.count, 3, true)
        UI.Skin(b.count, "row", "row")
        b.count:SetSize(26, 18)
        b.count:SetPoint("RIGHT", -6, 0)
        b.count.text = UI.Text(b.count, 10, "textDim", "CENTER", nil, true)
        b.count.text:SetPoint("CENTER")
        b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
        b:SetScript("OnClick", onClick)
        return b
    end
    local function mine(list2)
        local out = {}
        for _, r in ipairs(list2) do if Council.CanDeleteRecord(r) then out[#out + 1] = r end end
        return out
    end
    local function gone()
        local out = {}
        if not next(ns.Guild.members or {}) then return out end
        for _, r in ipairs(ctx.allRecords()) do
            if r.to and not r.testOnly and not ns.Guild.Find(r.to) then out[#out + 1] = r end
        end
        return mine(out)
    end
    local function old()
        local out, since = {}, ns.Now() - 90 * 86400
        for _, r in ipairs(ctx.allRecords()) do if (r.t or 0) < since then out[#out + 1] = r end end
        return mine(out)
    end
    clean.evening = cleanButton(-34, L.LCH_CLEAN_EVENING, function()
        local entries = { { title = L.LCH_CLEAN_EVENING } }
        for k, e in ipairs(ctx.evenings()) do
            if k > 25 then break end
            local recs = {}
            for _, r in ipairs(ctx.allRecords()) do if ctx.eveningKey(r.t) == e.key then recs[#recs + 1] = r end end
            recs = mine(recs)
            entries[#entries + 1] = { text = date("%a %d %b", e.t) .. (e.zone and (" · " .. e.zone) or "") .. "  " .. Theme.HexColor("muted", "(" .. #recs .. ")"),
                disabled = #recs == 0, func = function() Council.DeleteSoon(recs) end }
        end
        UI.ContextMenu(entries)
    end)
    clean.evening.count:Hide()
    clean.evening.arrow = UI.Icon(clean.evening, "chevron-right", 10, "textDim")
    clean.evening.arrow:SetPoint("RIGHT", -10, 0)
    clean.gone = cleanButton(-68, L.LCH_CLEAN_GONE, function()
        local recs = gone()
        if #recs == 0 then return end
        if K.Arm("clean-gone", tab.Refresh) then Council.DeleteSoon(recs) else tab.Refresh() end
    end)
    clean.old = cleanButton(-102, L.LCH_CLEAN_OLD, function()
        local recs = old()
        if #recs == 0 then return end
        if K.Arm("clean-old", tab.Refresh) then Council.DeleteSoon(recs) else tab.Refresh() end
    end)
    clean.hint = UI.Text(clean, 10.5, "textDim")
    clean.hint:SetPoint("TOPLEFT", 14, -140); clean.hint:SetPoint("TOPRIGHT", -14, -140)
    clean.hint:SetWordWrap(true); clean.hint:SetJustifyH("LEFT")
    clean.hint:SetText(L.LCH_CLEAN_HINT)
    clean.hint:SetWidth(SIDE_W - 28)
    clean:SetHeight(186)

    -- the evenings as cards with the picture of their raid (newest first; several raids share
    -- the card): date, items and the answers; a click shows only them, a second one all again
    local CARD_H, CARD_MIN, CARD_GAP, LIFT = UI.RAID_CARD_H.loot, 176, 8, 5
    local strip = CreateFrame("Frame", nil, tab)
    strip:SetHeight(CARD_H)
    strip.cards = {}
    local function pick(key)
        hfilter.raid = key
        tab.Refresh()
    end
    function strip.Fill()
        local list, night = ctx.nights()
        local picked = night[hfilter.raid] or hfilter.raid
        local w = strip:GetWidth() or 0
        if w <= 0 then w = 700 end
        local per = math.max(1, math.floor((w + CARD_GAP) / (CARD_MIN + CARD_GAP)))
        local count = math.min(per, #list)
        -- (a few raids keep their size and do not stretch over the whole row)
        local slots = math.max(count, math.min(per, 4))
        local cw = (w - (slots - 1) * CARD_GAP) / slots
        -- an older raid that is picked takes the last place: it can be seen what is shown
        local show = {}
        for i = 1, count do show[i] = list[i] end
        for i = count + 1, #list do if count > 0 and list[i].key == picked then show[count] = list[i] end end
        -- the answers of each raid shown (one pass over the records)
        local tally = {}
        for k = 1, count do tally[show[k].key] = {} end
        local _, of = ctx.raids()
        for _, r in ipairs(ctx.allRecords()) do
            local key = of[r.id] or ""
            local t = tally[night[key] or key]
            if t and r.r and r.r ~= "" then
                local a = t[r.r]
                if not a then a = { text = r.r, rk = r.rk, n = 0 }; t[r.r] = a; t[#t + 1] = a end
                a.n = a.n + 1
            end
        end
        for i = 1, math.max(count, #strip.cards) do
            local e = show[i]
            local c = strip.cards[i]
            if e then
                if not c then c = UI.RaidCard(strip, "loot"); strip.cards[i] = c end
                c.key = e.key
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", (i - 1) * (cw + CARD_GAP), 0)
                c:SetWidth(cw)
                local t = tally[e.key]
                table.sort(t, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.text < y.text end)
                local parts = {}
                for k = 1, math.min(3, #t) do
                    parts[#parts + 1] = Council.Dot(ctx.responseColor(t[k].rk, t[k].text), 7) .. " " .. t[k].text .. " " .. Theme.HexColor("text", tostring(t[k].n))
                end
                local on = picked == e.key
                c:Fill({ place = e.place, places = e.places, title = e.title or date("%a %d %b", e.t),
                    sub = (e.title and (date("%a %d %b", e.t) .. "  ·  ") or "") .. L.LC_N_ITEMS:format(e.n),
                    answers = table.concat(parts, "   "), on = on, tip = on and L.LCH_CARD_ALL or L.LCH_CARD_ONLY,
                    onClick = function() pick(on and "all" or e.key) end })
                c:Show()
            elseif c then
                c:Hide()
            end
        end
        strip.count = count
    end
    strip:SetScript("OnSizeChanged", function() strip.Fill() end)
    -- (the cards rise when the tab opens)
    strip:SetScript("OnShow", function() for i = 1, strip.count or 0 do strip.cards[i]:Rise(i) end end)

    -- the raid that is picked: what is shown, all again, its raid analysis
    local one = CreateFrame("Frame", nil, tab)
    one:SetHeight(26)
    one.title = UI.Text(one, 13, "text", nil, nil, true); one.title:SetPoint("LEFT", 2, 0)
    one.info = UI.Text(one, 11.5, "textDim"); one.info:SetPoint("LEFT", one.title, "RIGHT", 10, 0)
    one.all = UI.Button(one, L.LCH_SHOW_ALL, 118, 24, function() pick("all") end)
    one.all:SetPoint("RIGHT", 0, 0)
    one.analysis = UI.Button(one, L.LCH_TO_ANALYSIS, 118, 24, function() ns.Analysis.ShowRaid(tab.one.raid) end, "chart-bar-big")
    one.analysis:SetPoint("RIGHT", one.all, "LEFT", -8, 0)
    one:Hide()
    function one.Fill()
        local e
        for _, x in ipairs((ctx.raids())) do if x.key == hfilter.raid then e = x end end
        for _, x in ipairs((ctx.nights())) do if x.key == hfilter.raid then e = x end end
        one:SetShown(e ~= nil)
        if not e then hfilter.raid = "all"; return end
        one.title:SetText(e.title or date("%a %d %b", e.t))
        one.info:SetText(date("%a %d %b", e.t) .. "  ·  " .. L.LC_N_ITEMS:format(e.n))
        -- (several raids: the first one the raid analysis has)
        one.raid = nil
        for _, x in ipairs(e.raids or { e }) do
            if not one.raid and ns.Analysis and ns.Analysis.HasRaid and ns.Analysis.HasRaid(x.key) then one.raid = x.key end
        end
        one.analysis:SetShown(one.raid ~= nil)
    end
    tab.strip, tab.one = strip, one

    local function layout()
        local evTop = -38 - LIFT
        local showStrip = (strip.count or #(ctx.raids())) > 0
        strip:ClearAllPoints()
        strip:SetPoint("TOPLEFT", 0, evTop); strip:SetPoint("TOPRIGHT", -(SIDE_W + 12), evTop)
        strip:SetShown(showStrip)
        local below = showStrip and (evTop - CARD_H - 10) or -38
        one:ClearAllPoints()
        one:SetPoint("TOPLEFT", 0, below); one:SetPoint("TOPRIGHT", -(SIDE_W + 12), below)
        if one:IsShown() then below = below - 32 end
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", 0, below); bar:SetPoint("TOPRIGHT", -(SIDE_W + 12), below)
        local top = bar:IsShown() and (below - 48) or below
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", 0, top)
        list:SetPoint("BOTTOMRIGHT", -(SIDE_W + 12), 0)
        local w = tab:GetWidth() or 900
        classDD:SetShown(w >= 860)
        ansDD:SetShown(w >= 720)
    end
    tab:HookScript("OnSizeChanged", layout)

    function tab.Refresh()
        one.Fill()
        rows = {}
        for _, r in ipairs(ctx.allRecords()) do
            if match(r) then
                local info = Items.Info(r.i)
                rows[#rows + 1] = { key = r.id, r = r, name = info and info.name or "" }
            end
        end
        list:SetRows(rows)
        strip.Fill()
        evDD:Refresh(); ansDD:Refresh(); classDD:Refresh()
        tab.UpdateBar()
        undo:Update()
        layout()
        local ng, no = #gone(), #old()
        clean.gone.count.text:SetText(tostring(ng)); clean.gone:SetAlpha(ng > 0 and 1 or 0.55)
        clean.old.count.text:SetText(tostring(no)); clean.old:SetAlpha(no > 0 and 1 or 0.55)
        if K.Armed("clean-gone") then clean.gone.text:SetText(Theme.HexColor("bad", L.LCH_CLICK_AGAIN:format(ng))) else clean.gone.text:SetText(L.LCH_CLEAN_GONE) end
        if K.Armed("clean-old") then clean.old.text:SetText(Theme.HexColor("bad", L.LCH_CLICK_AGAIN:format(no))) else clean.old.text:SetText(L.LCH_CLEAN_OLD) end
        if not current and rows[1] then current = rows[1].r.to end
        tab.FillCard()
    end
    tab.SearchHits = function(q) return list:SearchHits(q) end
    tab.SearchApply = function(q) list:ShowFirstHit(q) end
    ns.On("LG_COUNCIL_UNDO", function() if tab:IsVisible() then tab.Refresh() end end)
    return tab
end
