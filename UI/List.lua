-- Virtual list with sortable column headers
local _, ns = ...
local UI, Theme = ns.UI, ns.Theme
-- striped rows: their shade follows the theme (Classic: leather brown)
local stripes = setmetatable({}, { __mode = "k" })
Theme.OnApply(function()
    for line in pairs(stripes) do
        if line.lgStripe then line.bg:SetVertexColor(Theme.Warm(0.129, 0.122, 0.118)); line.bg:SetAlpha(1) end
    end
end)

--[[ opts:
  columns = { { key=, title=, width= (or flex=true), align=, text=fn(row)->string,
                sort=fn(row)->value, icon=fn(row)->texture } }
  column extras: onClick=fn(row, button, cell) makes the cell its own button,
                 pill=fn(row) -> r, g, b (text on a rounded tag), pillMin = min width,
                 meter=fn(row) -> 0..1 (short bar before the text), meterWidth,
                 button=fn(row) -> text [, look] (a real button in the cell, nil = none;
                 look "filled" or "accent", else grey; col.onClick(row) is its click),
                 tip=fn(row) -> title, lines   (tooltip for clickable cells)
                 onEnter=fn(row, cell)   (clickable cells: an own hover instead of the tooltip)
  rowHeight, onClick(row, button, frame), onEnter(frame, row), isSelected(row), noHeader,
  onDragRow(fromRow, toRow) (rows can be dragged onto each other)
  rowMark(row) -> role [, alpha, noBar]
  column.tint(row) -> role [, alpha]: a light colour behind one cell
  card (rounded panel-coloured frame), plainRows (no stripes, a faint line per row), decorate(line, row)
  sortKey, sortDesc, noSort (rows keep their order, e.g. grouped lists; column.noSort for one column)
]]
function UI.List(parent, opts)
    local list = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    -- nothing may draw outside the list (narrow windows)
    if list.SetClipsChildren then list:SetClipsChildren(true) end
    -- (it scrolls: the look check may find rows cut at its edges)
    list.lgScrolls = true
    list.opts = opts
    -- the page this list was built on: its page search marks matches and explains an empty result
    list.page = ns.Window and ns.Window.building
    list.rows, list.offset = {}, 0
    list.rowHeight = opts.rowHeight or 28
    list.sortKey, list.sortDesc = opts.sortKey, opts.sortDesc
    local headerHeight = opts.noHeader and 0 or 28
    -- tables get their own dark frame, unless they already sit inside a card
    local framed = opts.frame
    if framed == nil then framed = not (parent.GetBackdrop and parent:GetBackdrop()) end
    local inset = framed and 1 or 0
    list.inset = inset
    local pad = framed and 13 or 4
    -- a framed table is a card of the design 2.0: #222020, #2e2a29 edge, 3 px corners
    if framed then UI.Round(list, 3); UI.Skin(list, "panel", "borderDim") end

    list.header = CreateFrame("Frame", nil, list)
    list.header:SetPoint("TOPLEFT", inset, -inset)
    list.header:SetPoint("TOPRIGHT", -10 - inset, -inset)
    list.header:SetHeight(headerHeight)
    list.header.cells = {}
    if headerHeight == 0 then list.header:Hide() end
    if headerHeight > 0 then
        -- the head ends in a line of the card edge colour
        local hl = UI.Fill(list.header, "borderDim", "ARTWORK")
        hl:SetPoint("BOTTOMLEFT", -inset, 0); hl:SetPoint("BOTTOMRIGHT", 10 + inset, 0); ns.UI.Hair(hl)
    end

    list.body = CreateFrame("Frame", nil, list)
    list.body:SetPoint("TOPLEFT", inset, -headerHeight - inset)
    list.body:SetPoint("BOTTOMRIGHT", -10 - inset, inset)
    list.body:EnableMouseWheel(true)
    list.lines = {}

    list.bar = CreateFrame("Slider", nil, list, "BackdropTemplate")
    list.bar:SetPoint("TOPRIGHT", -inset - 2, -headerHeight - inset)
    list.bar:SetPoint("BOTTOMRIGHT", -inset - 2, inset)
    list.bar:SetWidth(4)
    -- slim scrollbar: faint track, light thumb (same as UI.ScrollBar)
    local track = list.bar:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(Theme.WHITE); track:SetVertexColor(1, 1, 1, 0.03); track:SetAllPoints()
    list.bar:SetOrientation("VERTICAL")
    list.bar:SetThumbTexture(Theme.WHITE)
    local thumb = list.bar:GetThumbTexture()
    thumb:SetVertexColor(1, 1, 1, 0.27)
    thumb:SetSize(4, 40)
    list.bar:SetMinMaxValues(0, 0)
    list.bar:SetValueStep(1)
    list.bar:SetObeyStepOnDrag(true)
    list.bar:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value ~= list.offset then list.offset = value; list:Draw() end
    end)

    list.body:SetScript("OnMouseWheel", function(self, delta)
        if ns.Window and ns.Window.ShiftWheel and ns.Window.ShiftWheel(self, delta) then return end
        local max = math.max(0, #list.rows - list:Visible())
        list.offset = math.min(max, math.max(0, list.offset - delta * 3))
        list.bar:SetValue(list.offset)
        list:Draw()
    end)

    -- divider = true: a faint line in front of the column (starts a group of columns);
    -- opts.fairFlex: every flexible column gets its minWidth first, the rest by weight
    -- flex = true (weight 1) or a number (weight); minWidth keeps a flexible column readable.
    -- optional = n: when the list is too narrow, optional columns disappear (highest n first);
    -- shown = function: the column is left out while it returns false
    local DIVIDER = 12
    local function visibleColumns(total)
        local hidden = {}
        for i, col in ipairs(opts.columns) do
            if col.shown and not col.shown() then hidden[i] = true end
        end
        local function need()
            local sum = pad + 2
            for i, col in ipairs(opts.columns) do
                if not hidden[i] then sum = sum + (col.flex and (col.minWidth or 40) or (col.width or 80)) + (col.divider and DIVIDER or 0) end
            end
            return sum
        end
        while need() > total do
            local best, bestPrio
            for i, col in ipairs(opts.columns) do
                if col.optional and not hidden[i] and (not bestPrio or col.optional > bestPrio) then best, bestPrio = i, col.optional end
            end
            if not best then break end
            hidden[best] = true
        end
        return hidden
    end
    local function layoutCells(cells, parentFrame)
        local total = parentFrame:GetWidth()
        if not total or total <= 0 then return end
        local hidden = visibleColumns(total)
        local fixed, weights, mins = 0, 0, 0
        for i, col in ipairs(opts.columns) do
            if not hidden[i] then
                if col.divider then fixed = fixed + DIVIDER end
                if col.flex then mins = mins + (col.minWidth or 40) end
                if col.flex then weights = weights + (col.flex == true and 1 or col.flex) else fixed = fixed + (col.width or 80) end
            end
        end
        local room = math.max(0, total - fixed - 2 - pad)
        local x = pad
        for i, col in ipairs(opts.columns) do
            local cell = cells[i]
            if hidden[i] then
                cell:Hide()
                if cell.divider then cell.divider:Hide() end
            else
                if col.divider then
                    if not cell.divider then
                        cell.divider = parentFrame:CreateTexture(nil, "BORDER")
                        cell.divider:SetColorTexture(1, 1, 1, 0.07)
                    end
                    cell.divider:ClearAllPoints()
                    cell.divider:SetPoint("TOPLEFT", parentFrame, "TOPLEFT", x + 1, 0)
                    cell.divider:SetPoint("BOTTOMLEFT", parentFrame, "BOTTOMLEFT", x + 1, 0)
                    cell.divider:SetWidth(1)
                    cell.divider:Show()
                    x = x + DIVIDER
                end
                local w = col.width or 80
                if col.flex then
                    local weight = col.flex == true and 1 or col.flex
                    if opts.fairFlex then w = (col.minWidth or 40) + math.max(0, room - mins) * weight / weights
                    else w = math.max(col.minWidth or 40, weights > 0 and room * weight / weights or 0) end
                end
                cell:ClearAllPoints()
                cell:SetPoint("LEFT", parentFrame, "LEFT", x, 0)
                cell:SetWidth(math.max(1, w - 6))
                cell:Show()
                x = x + w
            end
        end
    end

    for i, col in ipairs(opts.columns) do
        local h = CreateFrame("Button", nil, list.header)
        h:SetHeight(headerHeight)
        h.text = UI.Text(h, 10, "text", col.align or "LEFT", nil, true)
        h.text:SetTextColor(0.725, 0.714, 0.702)   -- #b9b6b3, the captions colour
        h.text:SetAllPoints()
        h.text:SetText((col.title or ""):upper())
        -- sort direction next to the active column title
        h.sort = UI.Icon(h, "chevron-down", 9, "accent")
        h.sort:Hide()
        h:SetScript("OnClick", function()
            if list.opts.noSort or col.noSort or (not col.sort and not col.text) then return end
            if list.sortKey == col.key then list.sortDesc = not list.sortDesc
            else list.sortKey, list.sortDesc = col.key, col.defaultDesc or false end
            list:Sort(); list:Draw()
        end)
        h:SetScript("OnSizeChanged", function(self) if list.UpdateHeader then list:UpdateHeader() end end)
        list.header.cells[i] = h
    end

    function list:UpdateHeader()
        for i, col in ipairs(opts.columns) do
            local h = self.header.cells[i]
            if h then
                local active = self.sortKey == col.key and (col.sort or col.text) and (col.title or "") ~= ""
                h.text:SetTextColor(Theme.Color(active and "accent" or "muted"))
                h.sort:SetShown(active and true or false)
                if active then
                    local w = h.text:GetStringWidth() or 0
                    h.sort:ClearAllPoints()
                    if col.align == "RIGHT" then h.sort:SetPoint("RIGHT", h, "RIGHT", -w - 4, 0)
                    elseif col.align == "CENTER" then h.sort:SetPoint("LEFT", h, "CENTER", w / 2 + 3, 0)
                    else h.sort:SetPoint("LEFT", h, "LEFT", w + 4, 0) end
                    if self.sortDesc then h.sort:SetTexCoord(0, 1, 0, 1) else h.sort:SetTexCoord(0, 1, 1, 0) end
                end
            end
        end
    end

    function list:Visible()
        return math.max(1, math.floor((self.body:GetHeight() or 0) / self.rowHeight))
    end
    -- a new row height (lines made already move to it; draw again after)
    function list:SetRowHeight(h)
        if not h or h == self.rowHeight then return end
        self.rowHeight = h
        for i, line in ipairs(self.lines) do
            line:SetHeight(h)
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", 0, -(i - 1) * h)
            line:SetPoint("TOPRIGHT", 0, -(i - 1) * h)
            for _, cell in ipairs(line.cells) do cell:SetHeight(h) end
        end
    end
    function list:HeaderHeight() return headerHeight end

    -- the shown line under the mouse (drag and drop)
    function list:LineUnderMouse()
        for _, l in ipairs(self.lines) do
            if l:IsShown() and l.row and l:IsMouseOver() then return l end
        end
    end
    function list:Line(i)
        local line = self.lines[i]
        if line then return line end
        line = CreateFrame("Button", nil, self.body)
        line:SetHeight(self.rowHeight)
        line:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowHeight)
        line:SetPoint("TOPRIGHT", 0, -(i - 1) * self.rowHeight)
        line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        -- every second row a shade darker (#211f1e on the #222020 card)
        line.bg = line:CreateTexture(nil, "BACKGROUND")
        line.bg:SetTexture(Theme.WHITE)
        if i % 2 == 0 then
            line.bg:SetVertexColor(Theme.Warm(0.129, 0.122, 0.118)); line.bg:SetAlpha(1)
            line.lgStripe = true
            stripes[line] = true
        else line.bg:SetVertexColor(0, 0, 0, 0) end
        line.bg:SetAllPoints()
        -- opts.plainRows: no stripes, a faint line under each row (lists inside a card)
        if opts.plainRows then
            line.lgStripe = false
            line.bg:SetVertexColor(0, 0, 0, 0)
            line.div = line:CreateTexture(nil, "BORDER")
            line.div:SetColorTexture(1, 1, 1, 0.035)
            line.div:SetPoint("BOTTOMLEFT", 12, 0); line.div:SetPoint("BOTTOMRIGHT", -12, 0)
            ns.UI.Hair(line.div)
        end
        -- the picked row: 14 % accent over the card
        line.sel = UI.Fill(line, "accent", "BORDER")
        line.sel:SetAlpha(0.14)
        line.sel:SetAllPoints()
        line.selBar = UI.Fill(line, "accent", "ARTWORK")
        line.selBar:SetPoint("TOPLEFT"); line.selBar:SetPoint("BOTTOMLEFT"); line.selBar:SetWidth(2)
        line.hl = UI.Fill(line, "hover", "HIGHLIGHT")
        line.hl:SetAllPoints()
        -- opts.cellTips: tooltip and hover tint per cell (col.tip), not for the whole row
        if opts.cellTips then line.hl:SetAlpha(0) end
        -- opts.rowMark(row) -> colour role: light tint and a bar on the left (e.g. own characters)
        line.mark = UI.Fill(line, "lapis", "BORDER")
        line.mark:SetAllPoints()
        line.mark:Hide()
        line.markBar = UI.Fill(line, "lapis", "ARTWORK")
        line.markBar:SetPoint("TOPLEFT"); line.markBar:SetPoint("BOTTOMLEFT"); line.markBar:SetWidth(2)
        line.markBar:Hide()
        -- search hit: accent bar on the left edge
        line.hitBar = UI.Fill(line, "accent", "OVERLAY")
        line.hitBar:SetPoint("TOPLEFT", 0, -1); line.hitBar:SetPoint("BOTTOMLEFT", 0, 1); line.hitBar:SetWidth(3)
        line.hitBar:Hide()
        -- flash after "jump to": accent frame that fades out
        line.flash = CreateFrame("Frame", nil, line, "BackdropTemplate")
        line.flash:SetAllPoints()
        line.flash:SetFrameLevel(line:GetFrameLevel() + 6)
        UI.Skin(line.flash, "selected", "accent")
        line.flash:SetBackdropColor(0, 0, 0, 0)
        line.flash:Hide()
        line.cells = {}
        for c, col in ipairs(opts.columns) do
            local cell = CreateFrame(col.onClick and not col.button and "Button" or "Frame", nil, line)
            cell:SetHeight(self.rowHeight)
            if col.button then
                local b = UI.Button(cell, "", (col.width or 80) - 10, 24, function(f, button)
                    if line.row and col.onClick then col.onClick(line.row, button, f) end
                end)
                b.noFit = true
                b:SetPoint("LEFT")
                b:HookScript("OnEnter", function(f)
                    if not line.row or not col.tip then return end
                    local title, lines = col.tip(line.row)
                    if title then UI.Tooltip(f, title, lines) end
                end)
                cell.button = b
            elseif col.onClick then
                cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                cell:SetScript("OnClick", function(f, button)
                    if line.row then ns.Safe(col.onClick, line.row, button, f) end
                end)
                cell:SetScript("OnEnter", function(f)
                    if not line.row then return end
                    if col.onEnter then ns.Safe(col.onEnter, line.row, f)
                    elseif col.tip then
                        local title, lines = col.tip(line.row)
                        if title then UI.Tooltip(f, title, lines) end
                    elseif opts.onEnter then ns.Safe(opts.onEnter, line, line.row) end
                end)
                cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
            elseif opts.cellTips and col.tip then
                cell:EnableMouse(true)
                cell.chl = UI.Fill(cell, "hover", "ARTWORK")
                cell.chl:SetPoint("TOPLEFT", -4, 0); cell.chl:SetPoint("BOTTOMRIGHT", 2, 0)
                cell.chl:Hide()
                cell:SetScript("OnEnter", function(f)
                    if not line.row then return end
                    f.chl:Show()
                    local title, lines = col.tip(line.row)
                    if title then UI.Tooltip(f, title, lines) end
                end)
                cell:SetScript("OnLeave", function(f) f.chl:Hide(); GameTooltip:Hide() end)
            end
            -- search hit: soft accent tint behind the cell
            cell.hit = UI.Fill(cell, "accent", "BACKGROUND")
            cell.hit:SetPoint("TOPLEFT", -4, -3); cell.hit:SetPoint("BOTTOMRIGHT", 2, 3)
            cell.hit:SetAlpha(0.16)
            cell.hit:Hide()
            cell.text = UI.Text(cell, 12, "textDim", col.align or "LEFT", nil, true)
            if col.wrap then
                cell.text:SetWordWrap(true)
                cell.text:SetJustifyV("MIDDLE")
                if cell.text.SetMaxLines then cell.text:SetMaxLines(math.max(2, math.floor(self.rowHeight / 14))) end
            end
            cell.text:SetPoint("TOPLEFT")
            cell.text:SetPoint("BOTTOMRIGHT")
            if col.icon or col.iconSet then
                local size = col.iconSize or (self.rowHeight - 4)
                cell.icon = cell:CreateTexture(nil, "ARTWORK")
                cell.icon:SetSize(size, size)
                cell.icon:SetPoint("LEFT", col.iconBorder and 1 or 0, 0)
                ns.Theme.Crop(cell.icon)
                if col.iconBorder then
                    -- 1px frame around the icon (e.g. class color)
                    cell.iconBorder = cell:CreateTexture(nil, "BORDER")
                    cell.iconBorder:SetTexture(Theme.WHITE)
                    cell.iconBorder:SetPoint("TOPLEFT", cell.icon, "TOPLEFT", -1, 1)
                    cell.iconBorder:SetPoint("BOTTOMRIGHT", cell.icon, "BOTTOMRIGHT", 1, -1)
                end
                cell.text:SetPoint("TOPLEFT", size + (col.iconBorder and 8 or 4), 0)
            end
            -- a switch in the cell: col.toggle = { get = fn(row), set = fn(row, value), tip = text }
            if col.toggle then
                cell.toggle = UI.Toggle(cell, function() return line.row and col.toggle.get(line.row) end,
                    function(v) if line.row then ns.Safe(col.toggle.set, line.row, v) end end)
                cell.toggle:SetPoint("CENTER")
                if col.toggle.tip then
                    cell.toggle:HookScript("OnEnter", function(f) UI.Tooltip(f, col.toggle.tip) end)
                    cell.toggle:HookScript("OnLeave", function() GameTooltip:Hide() end)
                end
            end
            line.cells[c] = cell
        end
        layoutCells(line.cells, line)
        line:SetScript("OnSizeChanged", function(f) layoutCells(f.cells, f) end)
        line:SetScript("OnClick", function(f, button)
            if f.row and opts.onClick and not (self.dragEnd and GetTime() - self.dragEnd < 0.2) then ns.Safe(opts.onClick, f.row, button, f) end
        end)
        -- opts.onDragRow(fromRow, toRow): drag a row onto another one (a thin
        -- accent line shows where it lands; OnUpdate only while dragging)
        if opts.onDragRow then
            line:RegisterForDrag("LeftButton")
            line:SetScript("OnDragStart", function(f)
                if not f.row then return end
                self.dragRow = f.row
                f:SetAlpha(0.45)
                if not self.dropMark then
                    self.dropMark = self.body:CreateTexture(nil, "OVERLAY")
                    self.dropMark:SetTexture(Theme.WHITE)
                    self.dropMark:SetVertexColor(Theme.Color("accent"))
                    self.dropMark:SetHeight(2)
                end
                f:SetScript("OnUpdate", function()
                    local over = self:LineUnderMouse()
                    self.dropMark:ClearAllPoints()
                    if over and over.row and over ~= f then
                        local below = (over.row.k or 0) > (f.row.k or 0)
                        self.dropMark:SetPoint(below and "BOTTOMLEFT" or "TOPLEFT", over, below and "BOTTOMLEFT" or "TOPLEFT", 0, 0)
                        self.dropMark:SetPoint(below and "BOTTOMRIGHT" or "TOPRIGHT", over, below and "BOTTOMRIGHT" or "TOPRIGHT", 0, 0)
                        self.dropMark:Show()
                    else
                        self.dropMark:Hide()
                    end
                end)
            end)
            line:SetScript("OnDragStop", function(f)
                f:SetScript("OnUpdate", nil)
                f:SetAlpha(1)
                if self.dropMark then self.dropMark:Hide() end
                self.dragEnd = GetTime()
                local from = self.dragRow
                self.dragRow = nil
                local over = self:LineUnderMouse()
                if from and over and over.row and over.row ~= from then ns.Safe(opts.onDragRow, from, over.row) end
            end)
        end
        line:SetScript("OnEnter", function(f) if f.row and opts.onEnter then ns.Safe(opts.onEnter, f, f.row) end end)
        line:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.lines[i] = line
        return line
    end

    function list:Sort()
        if not self.sortKey then return end
        local col
        for _, c in ipairs(opts.columns) do if c.key == self.sortKey then col = c end end
        if not col then return end
        local getter = col.sort or col.text
        local desc = self.sortDesc
        local cache = {}
        for _, row in ipairs(self.rows) do
            local v = getter(row)
            if type(v) == "string" then v = v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""):lower() end
            cache[row] = v
        end
        table.sort(self.rows, function(a, b)
            local x, y = cache[a], cache[b]
            if x == y then return tostring(a.key or "") < tostring(b.key or "") end
            if x == nil then return false end
            if y == nil then return true end
            if type(x) ~= type(y) then x, y = tostring(x), tostring(y) end
            if desc then return x > y end
            return x < y
        end)
    end

    -- scrolls to the row with that key and marks it for a moment ("jump to")
    function list:JumpTo(key)
        local index
        for i, row in ipairs(self.rows) do if row.key == key then index = i; break end end
        if not index then return false end
        local visible = self:Visible()
        local max = math.max(0, #self.rows - visible)
        self.offset = math.max(0, math.min(max, index - math.floor(visible / 2)))
        self.bar:SetValue(self.offset)
        -- marked for about 5 s, then only a small pin until the next click in the window
        self.flashKey, self.pinKey = key, nil
        self:Draw()
        ns.After(UI.FLASH_TIME, function()
            if self.flashKey == key then self.flashKey = nil; self.pinKey = key; self:Draw() end
        end)
        if ns.Window.SetMark then
            ns.Window.SetMark(function() self.flashKey, self.pinKey = nil, nil; self:Draw() end)
        end
        return true
    end

    -- text a row is found by: opts.searchText(row), else all its column texts
    function list:RowText(row)
        if opts.searchText then
            local ok, t = pcall(opts.searchText, row)
            if ok and t then return t end
        end
        local parts = {}
        for _, col in ipairs(opts.columns) do
            if col.text and not col.noHighlight then
                local ok, t = pcall(col.text, row)
                if ok and type(t) == "string" then parts[#parts + 1] = t end
            end
        end
        return table.concat(parts, " ")
    end
    function list:RowMatches(row, q)
        return ns.SearchMatch(self:RowText(row), q)
    end
    -- page search: number of matching rows; scrolls to the first one (rows stay, nothing is hidden)
    function list:SearchHits(q)
        if not q or not q:find("%S") then return 0 end
        local n, first = 0, nil
        for i, row in ipairs(self.rows) do
            if self:RowMatches(row, q) then n = n + 1; first = first or i end
        end
        self.firstHit = first and self.rows[first].key
        return n
    end
    function list:ShowFirstHit(q)
        local n = self:SearchHits(q)
        if self.firstHit then
            local index
            for i, row in ipairs(self.rows) do if row.key == self.firstHit then index = i end end
            local visible = self:Visible()
            local max = math.max(0, #self.rows - visible)
            -- only scroll when the hit is not visible yet
            if index and (index <= self.offset or index > self.offset + visible) then
                self.offset = math.max(0, math.min(max, index - 2))
                self.bar:SetValue(self.offset)
            end
        elseif not q or not q:find("%S") then
            self.offset = 0
            self.bar:SetValue(0)
        end
        self:Draw()
        return n
    end

    -- scrolls a row into view (only when it is not visible yet)
    function list:Reveal(key)
        local index
        for i, row in ipairs(self.rows) do if row.key == key then index = i end end
        local visible = self:Visible()
        if index and visible > 0 and (index <= self.offset or index > self.offset + visible) then
            self.offset = math.max(0, math.min(math.max(0, #self.rows - visible), index - 2))
            self.bar:SetValue(self.offset)
            self:Draw()
        end
    end

    function list:SetRows(rows)
        self.rows = rows or {}
        self:Sort()
        local max = math.max(0, #self.rows - self:Visible())
        if self.offset > max then self.offset = max end
        self:Draw()
    end

    function list:Draw()
        local hw = self.header:GetWidth() or 0
        if hw > 0 and hw ~= self.headerW then self.headerW = hw; layoutCells(self.header.cells, self.header) end
        self:UpdateHeader()
        local visible = self:Visible()
        local max = math.max(0, #self.rows - visible)
        self.bar:SetMinMaxValues(0, max)
        self.bar:SetShown(max > 0)
        -- (opts.fullWidth: no room kept for the scrollbar while it is not needed)
        if self.opts.fullWidth and self.barRoom ~= (max > 0) then
            self.barRoom = max > 0
            self.body:SetPoint("BOTTOMRIGHT", (max > 0 and -10 or 0) - self.inset, self.inset)
        end
        for i = 1, visible do
            local line = self:Line(i)
            -- lines follow the header layout even when their own size event comes late
            local lw = line:GetWidth() or 0
            if lw > 0 and line.layoutW ~= lw then line.layoutW = lw; layoutCells(line.cells, line) end
            local row = self.rows[self.offset + i]
            line.row = row
            if row then
                local q = self:Query()
                for c, col in ipairs(opts.columns) do
                    local cell = line.cells[c]
                    local text = col.text and col.text(row) or ""
                    local hit = q and not col.noHighlight and ns.SearchAny(text, q)
                    if hit then text = ns.Highlight(text, q) end
                    -- (no tint box behind the cell: across a wide column it looked like a second selection)
                    cell.hit:Hide()
                    -- col.tint(row) -> role [, alpha]: a light colour behind the cell (e.g. a missing value)
                    if col.tint or cell.tint then
                        local role, alpha
                        if col.tint then role, alpha = col.tint(row) end
                        if role and not cell.tint then
                            cell.tint = cell:CreateTexture(nil, "BACKGROUND")
                            cell.tint:SetTexture(Theme.WHITE)
                            if self.opts.tintGap then
                                cell.tint:SetPoint("TOPLEFT", -4, -2); cell.tint:SetPoint("BOTTOMRIGHT", -2, 2)
                            else
                                cell.tint:SetPoint("TOPLEFT", -6, 0); cell.tint:SetPoint("BOTTOMRIGHT", 0, 0)
                            end
                        end
                        if cell.tint then
                            if role then local r, g, b = Theme.Color(role); cell.tint:SetVertexColor(r, g, b, alpha or 0.12) end
                            cell.tint:SetShown(role ~= nil)
                        end
                    end
                    -- col.iconRow(row) -> { { texture, dim } | { glyph, role } }: a row of real
                    -- textures (inline |T icons get cut to a raw "|T…" when the cell is too narrow)
                    local icons = col.iconRow and col.iconRow(row)
                    if icons then text = "" end
                    cell.text:SetText(text)
                    -- col.pill(row) -> r, g, b: the text on a small rounded tag in that colour
                    if col.pill then
                        if not cell.pill then
                            cell.pill = UI.RoundFill(cell, 3)
                            cell.pill:SetHeight(18)
                            cell.pill:SetPoint("LEFT", 0, 0)
                            cell.pill.text = UI.Text(cell.pill, 10, "text", "CENTER", nil, true)
                            cell.pill.text:SetPoint("CENTER", 0, 0)
                        end
                        local pr, pg, pb = col.pill(row)
                        cell.pill:SetShown(pr ~= nil)
                        if pr then
                            cell.pill:SetBackdropColor(pr, pg, pb, 0.16)
                            cell.pill.text:SetText(text)
                            cell.pill.text:SetTextColor(pr, pg, pb)
                            cell.pill:SetWidth(math.max(col.pillMin or 0, math.ceil((cell.pill.text:GetStringWidth() or 40) + 16)))
                            cell.text:SetText("")
                        end
                    end
                    -- col.meter(row) -> 0..1: a short bar in front of the text
                    if col.meter then
                        if not cell.meter then
                            cell.meter = UI.Meter(cell, 5, "accent")
                            cell.meter:SetPoint("LEFT", 0, 0)
                            cell.meter:SetWidth(col.meterWidth or 60)
                            cell.text:ClearAllPoints()
                            cell.text:SetPoint("LEFT", cell.meter, "RIGHT", 8, 0)
                            cell.text:SetPoint("RIGHT", cell, "RIGHT", 0, 0)
                        end
                        local v = col.meter(row)
                        cell.meter:SetShown(v ~= nil)
                        if v then cell.meter:SetValue(v) end
                    end
                    if col.iconRow then
                        cell.row = cell.row or {}
                        -- (col.iconRowStep: distance from icon to icon, room for e.text next to each)
                        local size, gap = col.iconRowSize or 18, col.iconRowGap or 1
                        if col.iconRowStep then gap = col.iconRowStep - size end
                        -- more icons than fit: the first ones and "+n" for the rest
                        local cw = cell:GetWidth() or 0
                        if cw <= 0 then cw = col.width or 0 end
                        local fit = cw > 0 and math.max(1, math.floor((cw + gap) / (size + gap))) or 99
                        local all = icons or {}
                        icons = all
                        if #all > fit then
                            local shown = {}
                            -- (always at least one icon: a bare "+2" says nothing)
                            for k = 1, math.max(1, fit - 1) do shown[k] = all[k] end
                            icons = shown
                        end
                        if not cell.more then
                            cell.more = UI.Text(cell, 11, "textDim", "LEFT", nil, true)
                        end
                        cell.more:ClearAllPoints()
                        cell.more:SetPoint("LEFT", cell, "LEFT", #icons * (size + gap) + 2, 0)
                        -- (an entry's label: a word after the icons, e.g. "none" next to an x)
                        local last = icons[#icons]
                        if last and last.label then
                            cell.more:SetText(Theme.HexColor(last.labelRole or last.role or "textDim", last.label))
                            cell.more:SetShown(true)
                        else
                            cell.more:SetText(#all > #icons and ("+" .. (#all - #icons)) or "")
                            cell.more:SetShown(#all > #icons)
                        end
                        cell.counts = cell.counts or {}
                        for k, e in ipairs(icons or {}) do
                            local tx = cell.row[k]
                            if not tx then
                                tx = cell:CreateTexture(nil, "ARTWORK")
                                cell.row[k] = tx
                            end
                            tx:ClearAllPoints()
                            local s = e.size or size
                            tx:SetSize(s, s)
                            tx:SetPoint("LEFT", cell, "LEFT", (k - 1) * (size + gap) + (size - s) / 2, 0)
                            -- e.count > 1: a small number at the icon's lower right corner
                            local cnt = cell.counts[k]
                            if e.count and e.count > 1 then
                                if not cnt then
                                    cnt = cell:CreateFontString(nil, "OVERLAY")
                                    Theme.SetFont(cnt, Theme.TextFont(true, 10), Theme.FontSize(10), "OUTLINE")
                                    cnt:SetTextColor(1, 1, 1)
                                    cell.counts[k] = cnt
                                end
                                cnt:ClearAllPoints()
                                cnt:SetPoint("BOTTOMRIGHT", tx, "BOTTOMRIGHT", 3, -3)
                                cnt:SetText(e.count)
                                cnt:Show()
                            elseif cnt then cnt:Hide() end
                            if e.glyph then
                                tx:SetTexture(Theme.Icon(e.glyph, size))
                                tx:SetTexCoord(0, 1, 0, 1)
                                tx:SetDesaturated(false)
                                tx:SetVertexColor(Theme.Color(e.role or "textDim"))
                            else
                                tx:SetTexture(e.texture)
                                tx:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                                tx:SetDesaturated(e.dim and true or false)
                                local v = e.dim and 0.45 or 1
                                tx:SetVertexColor(v, v, v)
                            end
                            tx:Show()
                            -- e.item: hovering the icon shows that item (Shift-click links it)
                            cell.hits = cell.hits or {}
                            local hit = cell.hits[k]
                            if e.item and not hit then
                                hit = CreateFrame("Button", nil, cell)
                                hit:SetFrameLevel(cell:GetFrameLevel() + 3)
                                hit:SetScript("OnEnter", function(b) if b.item then ns.Items.ShowTooltip(b, b.item) end end)
                                hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
                                hit:SetScript("OnClick", function(b)
                                    if IsShiftKeyDown() and ChatEdit_InsertLink and b.item then ChatEdit_InsertLink(ns.Items.Link(b.item) or "") end
                                end)
                                cell.hits[k] = hit
                            end
                            if hit then
                                hit.item = e.item
                                hit:ClearAllPoints(); hit:SetAllPoints(tx)
                                hit:SetShown(e.item ~= nil)
                            end
                        end
                        if col.iconRowStep then
                            cell.texts = cell.texts or {}
                            for k = 1, math.max(#icons, #cell.texts) do
                                local e, t = icons[k], cell.texts[k]
                                if e and e.text and not t then
                                    t = UI.Text(cell, 11, "text", "LEFT", nil, true)
                                    t:SetPoint("LEFT", cell, "LEFT", (k - 1) * (size + gap) + size + 4, 0)
                                    cell.texts[k] = t
                                end
                                if t then t:SetText(e and e.text or ""); t:SetShown(e ~= nil and e.text ~= nil) end
                            end
                        end
                        -- opts.tintHug: the tint is a box round the content, not the whole cell
                        if self.opts.tintHug and cell.tint then
                            local w = #icons * (size + gap) - gap
                            if cell.more:IsShown() then w = w + 4 + (cell.more:GetStringWidth() or 0) end
                            cell.tint:ClearAllPoints()
                            cell.tint:SetPoint("LEFT", -5, 0)
                            cell.tint:SetSize(math.max(size, w) + 10, size + 8)
                        end
                        for k = #(icons or {}) + 1, #cell.row do
                            cell.row[k]:Hide()
                            if cell.counts[k] then cell.counts[k]:Hide() end
                            if cell.hits and cell.hits[k] then cell.hits[k]:Hide() end
                        end
                    end
                    if cell.toggle then cell.toggle:Refresh() end
                    if cell.button then
                        local b = cell.button
                        local label, look = col.button(row)
                        b:SetShown(label ~= nil)
                        if label then
                            b.lgFilled, b.lgAccent = look == "filled", look == "accent"
                            b.label:SetText(label)
                            UI.PaintButton(b, b:IsMouseOver())
                        end
                    end
                    if cell.icon then
                        local shown
                        if col.iconSet then
                            shown = col.iconSet(cell.icon, row) and true or false
                        else
                            local tex = col.icon(row)
                            cell.icon:SetTexture(tex)
                            shown = tex ~= nil
                        end
                        cell.icon:SetShown(shown)
                        if cell.iconBorder then
                            local r, g, b = col.iconBorder(row)
                            cell.iconBorder:SetVertexColor(r or 0.3, g or 0.3, b or 0.3, 1)
                            cell.iconBorder:SetShown(shown)
                        end
                    end
                end
                local selected = opts.isSelected and opts.isSelected(row) or false
                line.sel:SetShown(selected)
                line.selBar:SetShown(selected)
                -- rowMark(row) -> role [, alpha [, noBar]]: alpha 0.12 and a bar by default;
                -- section rows use a stronger tint without the bar
                local mark, markAlpha, noBar
                if opts.rowMark then mark, markAlpha, noBar = opts.rowMark(row) end
                if mark then
                    local r, g, b = Theme.Color(mark)
                    line.mark:SetVertexColor(r, g, b)
                    line.mark:SetAlpha(markAlpha or 0.12)
                    line.markBar:SetVertexColor(r, g, b)
                end
                line.mark:SetShown(mark ~= nil and not selected)
                line.markBar:SetShown(mark ~= nil and not selected and not noBar)
                -- search: rows without a hit fade back, the hits stay bright (no bar: it looked like the selection)
                line.hitBar:Hide()
                line:SetAlpha((q ~= nil and not self:RowMatches(row, q)) and 0.35 or 1)
                local flash = self.flashKey ~= nil and row.key == self.flashKey
                line.flash:SetShown(flash)
                if flash then UI.Flash(line.flash) end
                local pinned = self.pinKey ~= nil and row.key == self.pinKey
                if pinned or line.searchPin then UI.Pin(line):SetShown(pinned) end
                line:Show()
                -- opts.decorate(line, row): extra drawing of a page (rules, marks)
                if opts.decorate then ns.Safe(opts.decorate, line, row) end
            else
                line:Hide()
            end
        end
        for i = visible + 1, #self.lines do self.lines[i]:Hide() end
        self:UpdateEmpty()
    end

    -- the current page search (nil when empty or the list belongs to no page)
    function list:Query()
        local page = self.page and ns.Window.Page(self.page)
        local q = page and page.query
        if q and not q:find("^%s*$") then return q end
    end

    function list:EmptyFrame()
        if not self.empty then
            self.empty = UI.Empty(self.body, 420)
            self.empty:SetPoint("TOP", 0, -36)
            self.empty:Hide()
        end
        return self.empty
    end

    function list:UpdateEmpty()
        if not self.empty and not self:Query() then return end
        local e = self:EmptyFrame()
        local none = #self.rows == 0
        e:SetShown(none)
        if not none then return end
        e:SetTextWidth(math.max(160, math.min(420, (self.body:GetWidth() or 420) - 40)))
        local compact = (self.body:GetHeight() or 400) < 160
        e:SetCompact(compact)
        e:ClearAllPoints()
        e:SetPoint("TOP", 0, compact and -24 or -36)
        local q = self:Query()
        if q and not opts.keepEmptyText then
            UI.EmptySearch(e, q)
        else
            local page = self.page and ns.Window.Page(self.page)
            e:Set(self.emptyIcon or opts.emptyIcon or (page and page.icon) or "dot", self.emptyText or "", self.emptyHint)
        end
    end

    -- text (and optional hint / icon) when there are no rows
    function list:SetEmptyText(text, hint, icon)
        self.emptyText, self.emptyHint, self.emptyIcon = text, hint, icon
        self:EmptyFrame()
        self:UpdateEmpty()
    end

    -- columns with "shown": lay out again when it changes
    function list:Relayout()
        local sig = {}
        for i, col in ipairs(opts.columns) do sig[i] = (not col.shown or col.shown()) and "1" or "0" end
        sig = table.concat(sig)
        if sig == self.shownSig then return end
        self.shownSig, self.headerW = sig, nil
        for _, line in ipairs(self.lines or {}) do line.layoutW = nil end
        layoutCells(self.header.cells, self.header)
    end

    list:SetScript("OnSizeChanged", function(self)
        layoutCells(self.header.cells, self.header)
        self:Draw()
    end)
    list:SetScript("OnShow", function(self) layoutCells(self.header.cells, self.header); self:Draw() end)
    -- timed while /lg perf records
    local rawSet = list.SetRows
    function list.SetRows(self, ...)
        return ns.Prof.Run("layout", "list " .. tostring(ns.Window and ns.Window.CurrentKey and ns.Window.CurrentKey() or "?"), rawSet, self, ...)
    end
    return list
end
