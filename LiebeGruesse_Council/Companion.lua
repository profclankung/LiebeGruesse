-- Loot master list: every item of the session and of tonight's awards with
-- its state – open (answers), going to a winner (trade time left), traded,
-- no award – a box per item to tick it off, and the most used council
-- actions in the footer. Only for the real master looter; docked onto the
-- trade expiration timers by default.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council
local Bar = {}
ns.CouncilBar = Bar

local function running() local s = Council.session; return s and not s.ended and s end
local function testing()
    local s = Council.session
    return (s and s.test and not s.ended) or (Bar.testUntil and GetTime() < Bar.testUntil) or not IsInGroup()
end
Bar.Testing = testing

-- every button stays clickable; when an action is not possible it says why
Bar.BUTTONS = {
    { key = "queue", icon = "scroll-text", text = function() return L.LCB_QUEUE:format(#Council.pending) end,
      tip = function() return L.LCB_TIP_QUEUE end,
      run = function() ns.CouncilWindow.ShowQueue() end },
    { key = "addAll", icon = "search", text = function() return L.LCB_ADD_ALL end,
      tip = function() return L.LCB_TIP_ADD_ALL end,
      run = function() ns.CouncilQueue.AddAll() end },
    { key = "start", icon = "chevron-right", text = function() return L.LCB_START end,
      tip = function()
          if running() then return L.LC_ALREADY_RUNNING end
          if #Council.pending == 0 then return L.LCB_TIP_START_EMPTY end
          return L.LCB_TIP_START:format(#Council.pending) .. (testing() and ("\n" .. L.LCB_TIP_TEST) or "")
      end,
      run = function()
          if running() then ns.Print(L.LC_ALREADY_RUNNING); ns.CouncilWindow.Toggle(); return end
          if #Council.pending == 0 then ns.CouncilQueue.AddAll() end
          if #Council.pending == 0 then ns.Print(L.LCB_NOTHING_QUEUED); ns.CouncilWindow.ShowQueue(); return end
          if testing() then Council.Start(Council.pending, true)
          elseif not Council.MayStart() then ns.Print(L.LC_START_NEED_ML)
          else Council.Start(Council.pending, false) end
      end },
    { key = "stop", icon = "x", text = function() return L.LCB_END end,
      tip = function() return running() and L.LCB_TIP_END or L.LCB_NO_SESSION end,
      run = function() if running() then Council.End() else ns.Print(L.LCB_NO_SESSION) end end },
    { key = "window", icon = "scale", text = function() return L.LCB_WINDOW end,
      tip = function() return L.LCB_TIP_WINDOW end,
      run = function() ns.CouncilWindow.Toggle() end },
    { key = "reannounce", icon = "rotate-ccw", text = function() return L.LC_REANNOUNCE end,
      tip = function() return running() and L.LCB_TIP_REANNOUNCE or L.LCB_NO_SESSION end,
      run = function() if running() then Council.Reannounce() else ns.Print(L.LCB_NO_SESSION) end end },
    { key = "test", icon = "sparkles", text = function() return L.LC_TEST end,
      tip = function() return L.LCB_TIP_TEST_BUTTON end,
      run = function() Council.Test() end },
}

function Bar.Settings()
    local st = ns.Database.Settings()
    st.lcBar = st.lcBar or {}
    local o = st.lcBar
    local d = { enabled = true, onlyML = true, onlyRaid = false, vertical = false, labels = false, width = 96, height = 22, spacing = 2,
        scale = 1, alpha = 1, listWidth = 270, maxRows = 8 }
    for k, v in pairs(d) do if o[k] == nil then o[k] = v end end
    if o.dock == nil then o.dock = true end
    -- 0.7.5: slim by default (icons only, 22 px)
    if not o.slim then
        o.slim = true
        o.labels, o.width, o.height, o.spacing = false, 96, 22, 2
    end
    o.buttons = o.buttons or { queue = true, addAll = true, start = true, stop = true, window = true, reannounce = false, test = false }
    return o
end

---------------------------------------------------------------------------
-- Rows: { s = item, state = "open"|"trade"|"traded"|"kept"|"noaward", to, class,
--         answered, total, left (seconds or nil), inBags, rec, sessionIndex, item (live) }
---------------------------------------------------------------------------
local RECENT = 12 * 3600

local function myRecent()
    local me, now, out = Names.Me(), ns.Now(), {}
    local hist = ns.Database.Guild().lootHistory
    for i = #hist, 1, -1 do
        local r = hist[i]
        if (r.t or 0) < now - RECENT then break end
        if not r.test and Names.Same(r.by or "", me) then out[r.id] = r end
    end
    for _, r in ipairs(ns.CouncilTrade and ns.CouncilTrade.testRecords or {}) do out[r.id] = r end
    return out
end

local function groupSize()
    local n = ns.Call(GetNumGroupMembers) or 0
    return math.max(n, IsInGroup() and 1 or 0)
end

local function recState(r, where)
    if r.tr then return "traded" end
    if Names.Same(r.to or "", r.by or "") then return "kept" end
    local h = where[r.id]
    return "trade", h and (h.expires - GetTime()) or nil, h ~= nil
end

function Bar.Rows()
    local rows, seen = {}, {}
    local H = ns.CouncilTrade
    local _, where = H.Plan()
    local recent = myRecent()
    local s = Council.session
    if s and Council.AmML(s) then
        for i, item in ipairs(s.items) do
            local rid = tostring(s.id) .. ":" .. i
            seen[rid] = true
            local row = { s = item.s, sessionIndex = i, item = item }
            local rec = recent[rid]
            if item.awarded then
                local g = ns.Guild.Find(item.awarded)
                row.to, row.class = item.awarded, g and g.class
                if not row.class then
                    local c = s.cand[i] and s.cand[i][item.awarded]
                    row.class = c and c.c
                end
                if rec then
                    row.rec = rec
                    row.state, row.left, row.inBags = recState(rec, where)
                elseif Names.Same(item.awarded, s.ml) then
                    row.state = "kept"
                else
                    row.state = item.lmTraded and "traded" or "trade"
                end
            elseif s.ended then
                row.state = "noaward"
            else
                local n = 0
                for _ in pairs(s.cand[i] or {}) do n = n + 1 end
                row.state, row.answered = "open", n
                row.total = math.max(n, s.test and 7 or groupSize())
            end
            rows[#rows + 1] = row
        end
    end
    -- tonight's other awards (earlier sessions)
    local tonight = Council.EveningKey and Council.EveningKey(ns.Now())
    local extra = {}
    for id, r in pairs(recent) do
        if not seen[id] and (not tonight or Council.EveningKey(r.t) == tonight or (not r.tr and where[id])) then extra[#extra + 1] = r end
    end
    table.sort(extra, function(a, b) return (a.t or 0) > (b.t or 0) end)
    for _, r in ipairs(extra) do
        local g = ns.Guild.Find(r.to)
        local row = { s = r.i, rec = r, to = r.to, class = g and g.class }
        row.state, row.left, row.inBags = recState(r, where)
        rows[#rows + 1] = row
    end
    if #rows == 0 and Bar.testUntil and GetTime() < Bar.testUntil then rows = Bar.SampleRows() end
    return rows
end

-- /lg test bar: what the list looks like during a raid (nothing real)
function Bar.SampleRows()
    if not Bar.sample then
        Bar.sample = {
            { s = "item:18814", state = "trade", to = "arwen silverleaf", class = "PRIEST", left = 3 * 3600 + 9 * 60, inBags = true, test = true },
            { s = "item:17068", state = "traded", to = "borin ironfist", class = "WARRIOR", test = true },
            { s = "item:19019", state = "noaward", test = true },
            { s = "item:18820", state = "trade", to = "celia morningdew", class = "MAGE", left = 22 * 60, inBags = true, test = true },
            { s = "item:18203", state = "open", answered = 0, total = 12, test = true },
        }
    end
    return Bar.sample
end

function Bar.Given(rows)
    local done = 0
    for _, r in ipairs(rows) do if r.state == "traded" or r.state == "noaward" or r.state == "kept" then done = done + 1 end end
    return done, #rows
end

local function statusText(r)
    if r.state == "open" then
        return UI.Glyph("timer", "muted", 11) .. " " .. Theme.HexColor("muted", L.LMB_OPEN:format(r.answered or 0, r.total or 0))
    elseif r.state == "noaward" then
        return UI.Glyph("x", "muted", 11) .. " " .. Theme.HexColor("muted", L.LMB_NO_AWARD)
    end
    local who = r.to and ns.ColorName(r.to, r.class) or "?"
    if r.state == "traded" then
        return UI.Glyph("check", "good", 11) .. " " .. who .. " " .. Theme.HexColor("muted", L.LMB_TRADED)
    elseif r.state == "kept" then
        return UI.Glyph("check", "good", 11) .. " " .. who .. " " .. Theme.HexColor("muted", L.LMB_KEPT)
    end
    local tail
    if r.left then
        tail = Theme.HexColor(r.left < 900 and "warn" or "textDim", L.LMB_TRADE_LEFT:format(ns.CouncilTrade.LeftText(r.left)))
    elseif r.inBags == false and r.rec then
        tail = Theme.HexColor("bad", L.LMB_TRADE_NOT_IN_BAGS)
    else
        tail = Theme.HexColor("textDim", L.LMB_TRADE)
    end
    return UI.Glyph("arrow-left-right", "accent", 11) .. " " .. who .. " " .. tail
end
Bar.StatusText = statusText

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local frame
local ROW_H, HEAD_H, FOOT_H = 36, 30, 30

local function toggleRow(r)
    if r.test then
        r.state = (r.state == "traded") and "trade" or (r.state == "trade" and "traded" or r.state)
    elseif r.rec then
        ns.CouncilTrade.SetTraded({ r.rec }, not r.rec.tr)
    elseif r.item and r.item.awarded then
        r.item.lmTraded = not r.item.lmTraded or nil
    end
    Bar.Layout()
end

local function buildRow(i)
    local r = CreateFrame("Button", nil, frame)
    r:SetHeight(ROW_H - 2)
    r.hl = UI.Fill(r, "hover", "HIGHLIGHT"); r.hl:SetAllPoints()
    r.mark = UI.Fill(r, "accent", "ARTWORK")
    r.mark:SetWidth(2)
    r.mark:SetPoint("TOPLEFT"); r.mark:SetPoint("BOTTOMLEFT")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", 6, 0)
    ns.Theme.Crop(r.icon)
    r.name = UI.Text(r, 12, "text")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 7, 1)
    r.name:SetWordWrap(false)
    r.status = UI.Text(r, 11, "textDim")
    r.status:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 7, -1)
    r.status:SetWordWrap(false)
    -- the state box on the right: ticked = done
    r.box = CreateFrame("Button", nil, r, "BackdropTemplate")
    r.box:SetSize(16, 16)
    r.box:SetPoint("RIGHT", -8, 0)
    UI.Skin(r.box, "input", "border")
    r.box.glyph = r.box:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(r.box.glyph, Theme.Font(), 10, "")
    r.box.glyph:SetPoint("CENTER", 1, 0)
    r.box:SetScript("OnClick", function(self) if self.row then ns.Safe(toggleRow, self.row) end end)
    r.box:SetScript("OnEnter", function(self)
        local row = self.row
        if not row then return end
        local lines = {}
        if row.state == "trade" then lines[1] = L.LMB_BOX_MARK
        elseif row.state == "traded" then lines[1] = L.LMB_BOX_UNMARK end
        UI.Tooltip(self, L["LMB_STATE_" .. row.state] or row.state, lines)
    end)
    r.box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnEnter", function(self)
        if not self.row then return end
        Items.ShowTooltip(self, self.row.s, "ANCHOR_LEFT")
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(statusText(self.row), 1, 1, 1, true)
        if self.row.sessionIndex then GameTooltip:AddLine(L.LMB_CLICK_SESSION, 0.6, 0.6, 0.6, true)
        else GameTooltip:AddLine(L.LMB_CLICK_PAGE, 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        local row = self.row
        if not row then return end
        if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(Items.Link(row.s) or row.s); return end
        if row.sessionIndex and ns.CouncilWindow.ShowItem then ns.CouncilWindow.ShowItem(row.sessionIndex)
        else ns.Window.Show("council"); if ns.CouncilPage and ns.CouncilPage.ShowView then ns.CouncilPage.ShowView("looted") end end
    end)
    frame.rows[i] = r
    return r
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame.rows, frame.buttons = {}, {}
    frame.items = frame.buttons     -- older name of the button list (tools look for it)
    ns.Movers.Attach("lcBar", frame)
    local crest = frame:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "icon")
    crest:SetSize(16, 16)
    crest:SetPoint("TOPLEFT", 8, -7)
    frame.title = UI.Text(frame, 12, "text", nil, nil, true)
    frame.title:SetPoint("LEFT", crest, "RIGHT", 6, 0)
    frame.title:SetText(ns.Upper(L.LMB_TITLE))
    frame.sep = UI.Fill(frame, "borderDim", "ARTWORK")
    frame.sep:SetSize(1, 12)
    frame.sep:SetPoint("LEFT", frame.title, "RIGHT", 8, 0)
    frame.given = UI.Text(frame, 11, "muted")
    frame.given:SetPoint("LEFT", frame.sep, "RIGHT", 8, 0)
    -- control strip in the header while the mouse is over the bar: minimise, lock (not while
    -- docked to the trade timers – move those), close (back with the next loot method change or zone)
    frame.ctl = ns.Movers.Controls("lcBar", frame, { inside = true, size = 16, point = { "TOPRIGHT", frame, "TOPRIGHT", -6, -6 },
        close = function()
            Bar.closed = true
            frame:Hide()
            ns.Print(L.LCB_CLOSED)
        end, closeTip = { L.LCB_CLOSE_TIP },
        minimize = function() Bar.Layout() end, minTip = { L.LCB_MIN_TIP },
        lockShown = function() return not Bar.docked end })
    frame.closeX = frame.ctl.close
    frame.rule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.rule)
    frame.rule:SetPoint("TOPLEFT", 0, -HEAD_H); frame.rule:SetPoint("TOPRIGHT", 0, -HEAD_H)
    frame.progress = UI.Fill(frame, "accent", "OVERLAY")
    frame.progress:SetHeight(2)
    frame.progress:SetPoint("TOPLEFT", 0, -HEAD_H + 1)
    frame.grip = frame.progress
    frame.empty = UI.Text(frame, 11, "muted", "CENTER")
    frame.empty:SetWordWrap(true)
    frame.empty:SetText(L.LMB_EMPTY)
    frame.more = UI.Text(frame, 10, "muted", "RIGHT")
    -- more items than rows: the mouse wheel scrolls the list, a thin bar on the right shows where
    frame.scrollTrack = UI.Fill(frame, "borderDim", "ARTWORK")
    frame.scrollTrack:SetWidth(2)
    frame.scrollThumb = UI.Fill(frame, "accent", "OVERLAY")
    frame.scrollThumb:SetWidth(2)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        if ns.Movers.IsMinimized("lcBar") and not ns.Movers.active then return end
        local before = Bar.offset or 0
        Bar.offset = math.max(0, before - delta)
        Bar.Layout()
        if (Bar.offset or 0) ~= before then GameTooltip:Hide() end
    end)
    frame.footRule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.footRule)
    frame.footRule:SetPoint("BOTTOMLEFT", 0, FOOT_H); frame.footRule:SetPoint("BOTTOMRIGHT", 0, FOOT_H)
    frame.council = UI.Button(frame, L.LMB_COUNCIL, 100, 22, function() ns.CouncilWindow.Toggle() end, "scale")
    frame.council:SetPoint("BOTTOMLEFT", 6, 4)
    frame.council.tipTitle = L.LCB_WINDOW
    frame.council.tip = { L.LCB_TIP_WINDOW }
end

local function shouldShow(o)
    if not o.enabled or ns.Database.Settings().modules.council == false then return false end
    if ns.Movers.ShowSamples() then return true end
    if Bar.closed then return false end
    -- tests show the bar for a few minutes, so it can be tried without being loot master
    -- (a test session left open does not keep it on screen)
    if Bar.testUntil and GetTime() < Bar.testUntil then return true end
    -- only for the master looter of a group or raid (master loot must be on)
    if o.onlyRaid and not IsInRaid() then return false end
    return Council.IsMasterLooter()
end
Bar.ShouldShow = function() return shouldShow(Bar.Settings()) end

local tickToken = 0
function Bar.Layout()
    local o = Bar.Settings()
    if not frame then
        if not shouldShow(o) then return end
        create()
    end
    if not shouldShow(o) then frame:Hide(); return end
    -- docked: sits on top of the trade expiration timers and takes their width
    local tt = ns.TradeTimers and ns.TradeTimers.Settings()
    local ttAnchor = ns.Movers.anchors and ns.Movers.anchors.tradeTimers
    local docked = o.dock and tt and tt.enabled and ttAnchor ~= nil
    Bar.docked = docked and true or false
    local w = o.listWidth or 270
    if docked then w = math.max(200, math.floor(tt.width * (tt.scale or 1) / (o.scale or 1))) end
    frame:SetWidth(w)

    local rows = Bar.Rows()
    frame.list = rows
    local given, total = Bar.Given(rows)
    frame.given:SetText(L.LMB_GIVEN:format(given, total))
    frame.progress:SetWidth(math.max(1, w * (total > 0 and given / total or 0)))
    frame.progress:SetShown(total > 0 and given > 0)
    local maxRows = math.max(1, o.maxRows or 8)
    -- scrolled list: rows offset+1 … offset+maxRows (the wheel moves offset, kept in range)
    local offset = math.max(0, math.min(Bar.offset or 0, #rows - maxRows))
    Bar.offset = offset
    local n, timed, firstOpen = 0, false, nil
    for idx = offset + 1, #rows do
        local row = rows[idx]
        if n >= maxRows then break end
        n = n + 1
        local r = frame.rows[n] or buildRow(n)
        r.row = row
        r.box.row = row
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 1, -HEAD_H - 2 - (n - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -1, -HEAD_H - 2 - (n - 1) * ROW_H)
        r.icon:SetTexture(Items.Icon(row.s) or 134400)
        local info = Items.Info(row.s)
        local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
        -- own look of item name and state line (settings page "⋮")
        ns.CouncilText.Apply(r.name, o, "name", 12, false, "text")
        ns.CouncilText.Apply(r.status, o, "status", 11, false, "textDim")
        r.name:SetText((c and ns.QHex(c) or "|cffffffff") .. (info and info.name or (Items.Link(row.s) or row.s)) .. "|r")
        r.name:SetWidth(math.max(40, w - 26 - 6 - 7 - 34))
        r.status:SetText(statusText(row))
        r.status:SetWidth(math.max(40, w - 26 - 6 - 7 - 34))
        -- state box: ticked (traded / kept), dim tick (no award), dot (open), empty (to trade)
        local st = row.state
        local done = st == "traded" or st == "kept"
        r.box:SetBackdropColor(Theme.Color(done and "good" or "input"))
        r.box:SetBackdropBorderColor(Theme.Color(done and "good" or "border"))
        if done then r.box.glyph:SetText(UI.Glyph("check", "text", 11))
        elseif st == "noaward" then r.box.glyph:SetText(UI.Glyph("check", "muted", 11))
        elseif st == "open" then r.box.glyph:SetText(UI.Glyph("dot", "muted", 11))
        else r.box.glyph:SetText("") end
        if done then r.box:SetBackdropColor(0.25, 0.6, 0.35, 0.9) end
        r:SetAlpha((st == "noaward" or st == "kept") and 0.75 or 1)
        local mark = not firstOpen and (st == "trade" or st == "open")
        if mark then firstOpen = n end
        r.mark:SetShown(mark and true or false)
        if row.left then timed = true end
        r:Show()
    end
    for i = n + 1, #frame.rows do frame.rows[i]:Hide() end
    frame.empty:ClearAllPoints()
    frame.empty:SetPoint("TOPLEFT", 10, -HEAD_H - 10)
    frame.empty:SetPoint("TOPRIGHT", -10, -HEAD_H - 10)
    frame.empty:SetShown(n == 0)

    -- footer: the council button and the chosen actions as small icon buttons
    local k = 0
    local x = -6
    for i = #Bar.BUTTONS, 1, -1 do
        local def = Bar.BUTTONS[i]
        if def.key ~= "window" and o.buttons[def.key] then
            k = k + 1
            local b = frame.buttons[k]
            if not b then
                b = UI.IconButton(frame, def.icon, 22)
                frame.buttons[k] = b
                b:HookScript("OnEnter", function(self)
                    if not self.def then return end
                    ns.TipOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(self.def.text(), 1, 1, 1)
                    local line = self.def.tip and self.def.tip()
                    if line then GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
                    GameTooltip:Show()
                end)
            end
            b.def = def
            b.tip = nil
            Theme.SetIcon(b.icon, def.icon)
            b:SetScript("OnClick", function() ns.Safe(def.run); ns.After(0.2, Bar.Layout) end)
            b:ClearAllPoints()
            b:SetPoint("BOTTOMRIGHT", x, 4)
            x = x - 24
            b:Show()
        end
    end
    for i = k + 1, #frame.buttons do frame.buttons[i]:Hide() end
    frame.council:SetShown(o.buttons.window ~= false)
    frame.more:ClearAllPoints()
    frame.more:SetPoint("BOTTOMRIGHT", -8, FOOT_H + 4)
    -- below the list: how many more come further down (scrolled: the wheel shows them)
    local below = #rows - offset - n
    frame.more:SetText(below > 0 and L.LMB_MORE:format(below) or "")
    local scrolls = #rows > maxRows
    local bodyH = (n == 0) and 40 or (n * ROW_H + 4 + (scrolls and 14 or 0))
    -- the scroll bar: track over the rows, thumb as long as the shown part
    local listH = n * ROW_H
    frame.scrollTrack:ClearAllPoints()
    frame.scrollTrack:SetPoint("TOPRIGHT", -2, -HEAD_H - 2)
    frame.scrollTrack:SetHeight(math.max(1, listH))
    frame.scrollThumb:ClearAllPoints()
    if scrolls then
        local thumbH = math.max(12, math.floor(listH * maxRows / #rows))
        local top = math.floor((listH - thumbH) * offset / math.max(1, #rows - maxRows))
        frame.scrollThumb:SetHeight(thumbH)
        frame.scrollThumb:SetPoint("TOPRIGHT", -2, -HEAD_H - 2 - top)
    end
    -- minimised (control strip): the title with "given x / y" only
    local mini = ns.Movers.IsMinimized("lcBar") and not ns.Movers.active
    frame.scrollTrack:SetShown(scrolls and not mini)
    frame.scrollThumb:SetShown(scrolls and not mini)
    if mini then
        for i = 1, #frame.rows do frame.rows[i]:Hide() end
        for i = 1, #frame.buttons do frame.buttons[i]:Hide() end
        frame.council:Hide(); frame.empty:Hide(); frame.more:SetText("")
    end
    frame.footRule:SetShown(not mini)
    local fullH = HEAD_H + bodyH + FOOT_H + 2
    local h = mini and (HEAD_H + 2) or fullH
    frame:SetHeight(h)
    ns.UI.Motion.GlideScale(frame, o.scale)
    frame:SetAlpha(o.alpha)
    frame:ClearAllPoints()
    if docked then
        -- minimised it folds up into its head: the head (with the controls) stays where it was
        frame:SetPoint("BOTTOMLEFT", ttAnchor.holder, "TOPLEFT", 0, 2 + (fullH - h))
    else
        frame:SetPoint("TOPLEFT", ns.Movers.anchors.lcBar and ns.Movers.anchors.lcBar.holder or UIParent, "TOPLEFT")
    end
    if ns.Movers.SetDisabled then ns.Movers.SetDisabled("lcBar", docked) end
    frame:Show()
    -- trade times count down: redrawn every 30 s while such a row is shown (nothing while idle)
    tickToken = tickToken + 1
    if timed then
        local token = tickToken
        ns.After(30, function() if token == tickToken and frame:IsShown() then Bar.Layout() end end)
    end
end

function Bar.Frame() return frame end

-- closed with the cross: back with the next loot method change or zone
ns.On("PARTY_LOOT_METHOD_CHANGED", function() Bar.closed = nil end)
ns.On("PLAYER_ENTERING_WORLD", function() Bar.closed = nil end)
for _, e in ipairs({ "LG_COUNCIL", "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "LG_MODULES", "PLAYER_ENTERING_WORLD", "LG_MOVERS",
    "LG_TRADE_ITEMS" }) do
    ns.On(e, function() ns.Debounce("lc-bar", 0.3, Bar.Layout) end)
end
ns.On("LG_ITEMS", function() if frame and frame:IsShown() then ns.Debounce("lc-bar", 0.3, Bar.Layout) end end)
ns.On("LG_READY", function()
    ns.Movers.Anchor("lcBar", L.LCB_TITLE, { "BOTTOM", "BOTTOM", 0, 200 }, 270, 120, nil, { icon = "gem",
        preview = function(kit)
            local y = kit:Head("gem", 28, 1)
            y = kit:Rows(4, y + 1, 34, { icon = true, two = true, right = 14 })
            kit:Button(6, kit.h - 26, 100, 22)
        end,
        onFollow = function() Bar.Layout() end,
        settings = function() ns.Window.ShowSettings("council", L.LCB_TITLE) end,
        sizes = {
            { label = L.CD_SCALE, min = 0.5, max = 2, step = 0.05, get = function() return Bar.Settings().scale end,
              set = function(v) Bar.Settings().scale = v; Bar.Layout() end, pct = true },
            { label = L.LMB_WIDTH, min = 200, max = 420, step = 2, get = function() return Bar.Settings().listWidth end,
              set = function(v) Bar.Settings().listWidth = v; Bar.Layout() end },
            { label = L.LMB_ROWS, min = 3, max = 15, step = 1, get = function() return Bar.Settings().maxRows end,
              set = function(v) Bar.Settings().maxRows = v; Bar.Layout() end },
        },
    })
    ns.After(2, Bar.Layout)
end)
