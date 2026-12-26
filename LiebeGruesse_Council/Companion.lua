-- The loot bar: the council window folded up. Every item of the session and of tonight's
-- awards in the same three parts as in the window (open, to trade, done – they fold),
-- a box per item to tick it off, the time left and the most used council actions in the
-- footer. For the master looter it is there whenever the council window is closed;
-- council members get it with the window's "–". Docked onto the trade expiration timers
-- by default. It scrolls; the corner grip changes width and height.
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
    local cur = Council.session
    -- council members: only what is open and what is given
    if cur and not Council.AmML(cur) and Council.AmCouncil(cur) then
        for _, i in ipairs(Council.ItemOrder(cur)) do
            local item = cur.items[i]
            local row = { s = item.s, sessionIndex = i, item = item }
            if item.awarded then
                local c, g = cur.cand[i] and cur.cand[i][item.awarded], ns.Guild.Find(item.awarded)
                row.state, row.to, row.class = "given", item.awarded, (g and g.class) or (c and c.c)
            elseif cur.ended then row.state = "noaward"
            else
                local n = 0
                for _ in pairs(cur.cand[i] or {}) do n = n + 1 end
                row.state, row.answered, row.total = "open", n, math.max(n, cur.test and #(Council.testFakes or {}) or groupSize())
            end
            rows[#rows + 1] = row
        end
        return rows
    end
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
                row.total = math.max(n, s.test and #(Council.testFakes or {}) or groupSize())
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
    for _, r in ipairs(rows) do if r.state == "traded" or r.state == "noaward" or r.state == "kept" or r.state == "given" then done = done + 1 end end
    return done, #rows
end

local function statusText(r)
    if r.state == "open" then
        return UI.Glyph("timer", "muted", 11) .. " " .. Theme.HexColor("muted", L.LMB_OPEN:format(r.answered or 0, r.total or 0))
    elseif r.state == "noaward" then
        return UI.Glyph("x", "muted", 11) .. " " .. Theme.HexColor("muted", L.LMB_NO_AWARD)
    end
    local who = r.to and ns.ColorName(r.to, r.class) or "?"
    if r.state == "given" then return UI.Glyph("check", "good", 11) .. " " .. who end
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
-- compact: only the winner, or how many answered; the time once it gets short
local function shortStatus(r)
    if r.state == "open" then return Theme.HexColor("muted", (r.answered or 0) .. "/" .. (r.total or 0)) end
    if r.state == "noaward" then return Theme.HexColor("muted", L.LMB_NO_AWARD) end
    local who = r.to and ns.ColorName(Names.Display(r.to), r.class) or "?"
    if r.state ~= "trade" then return who end
    if r.left and r.left < 1800 then return Theme.HexColor("warn", ns.CouncilTrade.LeftText(r.left)) .. " " .. who end
    if not r.left and r.inBags == false and r.rec then return UI.Glyph("triangle-alert", "bad", 11) .. " " .. who end
    return who
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local frame
local ROW_H, HEAD_H, FOOT_H = 36, 30, 30
-- compact: one line per item, a slim head, no footer (its actions are in the "⋮" menu)
local function sizes(o)
    if not o.compact then return ROW_H, HEAD_H, FOOT_H end
    return math.max(22, (o.nameSize or 0) + 8, (o.statusSize or 0) + 8), 26, 0
end
function Bar.SetCompact(on)
    Bar.Settings().compact = on and true or false
    if frame then frame.scroll:SetVerticalScroll(0) end
    GameTooltip:Hide()
    Bar.Layout()
end

function Bar.WindowOpen()
    local cw = ns.CouncilWindow and ns.CouncilWindow.Frame()
    return cw ~= nil and cw:IsShown() and true or false
end
-- the window's "–": the bar takes its place, for the session that runs
function Bar.Collapse()
    local s = Council.session
    Bar.collapsed, Bar.closed = s and s.id or nil, nil
    -- (its own key: answers coming in all the time would put it off again and again)
    ns.Debounce("lc-bar-now", 0.05, Bar.Layout)
end
local function collapsedNow()
    local s = Council.session
    return Bar.collapsed ~= nil and s ~= nil and s.id == Bar.collapsed and not s.ended
end

local function toggleRow(r)
    if r.state == "given" then return end      -- (council members: only the loot master ticks off)
    if r.test then
        r.state = (r.state == "traded") and "trade" or (r.state == "trade" and "traded" or r.state)
    elseif r.rec then
        ns.CouncilTrade.SetTraded({ r.rec }, not r.rec.tr)
    elseif r.item and r.item.awarded then
        r.item.lmTraded = not r.item.lmTraded or nil
    end
    Bar.Layout()
    ns.CouncilWindow.Refresh()
end

-- the state box of an item (ticked = done), here and in the council window's list
function Bar.Box(parent)
    local box = CreateFrame("Button", nil, parent, "BackdropTemplate")
    box:SetSize(16, 16)
    box:SetFrameLevel(parent:GetFrameLevel() + 3)
    UI.Skin(box, "input", "border")
    box.glyph = box:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(box.glyph, Theme.Font(), 10, "")
    box.glyph:SetPoint("CENTER", 1, 0)
    box:SetScript("OnClick", function(self) if self.row then ns.Safe(toggleRow, self.row) end end)
    box:SetScript("OnEnter", function(self)
        local row = self.row
        if not row then return end
        local lines = {}
        if row.state == "trade" then lines[1] = L.LMB_BOX_MARK
        elseif row.state == "traded" then lines[1] = L.LMB_BOX_UNMARK end
        UI.Tooltip(self, L["LMB_STATE_" .. row.state] or row.state, lines)
    end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return box
end
-- "Trade" on an item that still has to go to its winner: opens the trade (the item goes in
-- by itself, a finished trade ticks it off). Right click: only mark it as traded.
function Bar.OpenTrade(row)
    if row.test or (row.item and Council.session and Council.session.test) then return toggleRow(row) end
    local unit = row.to and ns.UnitForKey(row.to)
    if not unit then return ns.Print(L.LMB_TRADE_NO_UNIT:format(Names.Display(row.to or "?"))) end
    if InitiateTrade then ns.Call(InitiateTrade, unit) end
end
Bar.Toggle = toggleRow
function Bar.TradeButton(parent)
    local b
    b = UI.Button(parent, L.LMB_TRADE, 50, 22, function(_, button)
        if not b.row then return end
        if button == "RightButton" then toggleRow(b.row) else Bar.OpenTrade(b.row) end
    end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetFrameLevel(parent:GetFrameLevel() + 3)
    UI.AccentButton(b)
    b.tip = { L.LMB_TRADE_TIP, L.LMB_TRADE_TIP2 }
    return b
end
-- ticked (traded / kept / given), dim tick (no award), dot (open), empty (to trade)
function Bar.PaintBox(box, row)
    box.row = row
    local st = row.state
    local done = st == "traded" or st == "kept" or st == "given"
    box:SetBackdropColor(Theme.Color(done and "good" or "input"))
    box:SetBackdropBorderColor(Theme.Color(done and "good" or "border"))
    if done then box.glyph:SetText(UI.Glyph("check", "text", 11))
    elseif st == "noaward" then box.glyph:SetText(UI.Glyph("check", "muted", 11))
    elseif st == "open" then box.glyph:SetText(UI.Glyph("dot", "muted", 11))
    else box.glyph:SetText("") end
    if done then box:SetBackdropColor(0.25, 0.6, 0.35, 0.9) end
end

local function buildRow(i)
    local r = CreateFrame("Button", nil, frame.body)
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
    r.box = Bar.Box(r)
    r.box:SetPoint("RIGHT", -10, 0)
    r.trade = Bar.TradeButton(r)
    r.trade:SetPoint("RIGHT", -10, 0)
    -- compact: the same button as an icon
    r.swap = UI.IconButton(r, "arrow-left-right", 18)
    r.swap:SetFrameLevel(r:GetFrameLevel() + 3)
    r.swap:SetPoint("RIGHT", -9, 0)
    r.swap:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.swap.tip, r.swap.tipLines = L.LMB_TRADE, { L.LMB_TRADE_TIP, L.LMB_TRADE_TIP2 }
    r.swap:SetScript("OnClick", function(_, button)
        if not r.row then return end
        if button == "RightButton" then ns.Safe(toggleRow, r.row) else ns.Safe(Bar.OpenTrade, r.row) end
    end)
    UI.AccentButton(r.swap)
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
    frame.rows, frame.buttons, frame.heads = {}, {}, {}
    frame.items = frame.buttons     -- older name of the button list (tools look for it)
    ns.Movers.Attach("lcBar", frame)
    local crest = frame:CreateTexture(nil, "OVERLAY")
    frame.crest = crest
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
    frame.time = UI.Text(frame, 13, "warn", "RIGHT", nil, true)
    frame.time:SetPoint("TOPRIGHT", -10, -8)
    -- control strip in the header while the mouse is over the bar: minimise, lock (not while
    -- docked to the trade timers – move those), close (back with the next loot method change or zone)
    frame.ctl = ns.Movers.Controls("lcBar", frame, { inside = true, size = 16, point = { "TOPRIGHT", frame, "TOPRIGHT", -6, -6 },
        close = function()
            Bar.closed, Bar.collapsed = true, nil
            frame:Hide()
            ns.Print(L.LCB_CLOSED)
        end, closeTip = { L.LCB_CLOSE_TIP },
        minimize = function() Bar.Layout() end, minTip = { L.LCB_MIN_TIP },
        lockShown = function() return not Bar.docked end })
    frame.closeX = frame.ctl.close
    -- (the strip takes the place of the time while the mouse is there)
    if frame.ctl.strip then
        frame.ctl.strip:HookScript("OnShow", function() frame.time:SetAlpha(0) end)
        frame.ctl.strip:HookScript("OnHide", function() frame.time:SetAlpha(1) end)
    end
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
    -- the items scroll (wheel or the slim bar)
    frame.scroll, frame.body = UI.ScrollArea(frame)
    frame.scroll:SetPoint("TOPLEFT", 1, -HEAD_H - 1)
    frame.scroll:SetPoint("BOTTOMRIGHT", -1, FOOT_H + 1)
    if frame.scroll.SetClipsChildren then frame.scroll:SetClipsChildren(true) end
    local track = frame.scroll.bar.track
    track:ClearAllPoints()
    track:SetPoint("TOPRIGHT", frame.scroll, "TOPRIGHT", -1, 0)
    track:SetPoint("BOTTOMRIGHT", frame.scroll, "BOTTOMRIGHT", -1, 0)
    -- the corner grip: width, and how many rows show at once
    frame.corner = UI.Resizable(frame, "lcBarGrip", 200, 120, 420, 900)
    frame.corner:SetScript("OnMouseUp", function() Bar.TakeSize() end)
    frame.corner:SetScript("OnDoubleClick", nil)
    frame.footRule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.footRule)
    frame.footRule:SetPoint("BOTTOMLEFT", 0, FOOT_H); frame.footRule:SetPoint("BOTTOMRIGHT", 0, FOOT_H)
    ns.OnUpdate(frame, "Companion.lua:time", function(self, elapsed)
        self.acc = (self.acc or 0) + elapsed
        if self.acc < 1 then return end
        self.acc = 0
        Bar.DrawTime()
    end)
    frame.council = UI.Button(frame, L.LMB_COUNCIL, 100, 22, function() ns.CouncilWindow.Toggle() end, "scale")
    frame.council:SetPoint("BOTTOMLEFT", 6, 4)
    frame.council.tipTitle = L.LCB_WINDOW
    frame.council.tip = { L.LCB_TIP_WINDOW }
    -- the council window as an icon: compact, or when the footer has no room for the button
    frame.councilIcon = UI.IconButton(frame, "scale", 22, function() ns.CouncilWindow.Toggle() end)
    frame.councilIcon.tip, frame.councilIcon.tipLines = L.LCB_WINDOW, { L.LCB_TIP_WINDOW }
    -- compact on / off
    frame.compact = UI.IconButton(frame, "arrow-down-left", 22, function() Bar.SetCompact(not Bar.Settings().compact) end)
end

-- the head: compact it is slimmer, without the title, with the two buttons at its right
local function layoutHead(slim, headH, footH)
    frame.crest:ClearAllPoints()
    frame.crest:SetPoint("TOPLEFT", 8, slim and -5 or -7)
    frame.title:SetShown(not slim); frame.sep:SetShown(not slim)
    frame.given:ClearAllPoints()
    if slim then frame.given:SetPoint("LEFT", frame.crest, "RIGHT", 7, 0) else frame.given:SetPoint("LEFT", frame.sep, "RIGHT", 8, 0) end
    local right = slim and -52 or -10
    frame.time:ClearAllPoints()
    frame.time:SetPoint("TOPRIGHT", right, slim and -6 or -8)
    if frame.ctl.strip then
        frame.ctl.strip:ClearAllPoints()
        frame.ctl.strip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", slim and -52 or -6, slim and -5 or -6)
    end
    frame.rule:ClearAllPoints()
    frame.rule:SetPoint("TOPLEFT", 0, -headH); frame.rule:SetPoint("TOPRIGHT", 0, -headH)
    frame.progress:ClearAllPoints()
    frame.progress:SetPoint("TOPLEFT", 0, -headH + 1)
    frame.scroll:ClearAllPoints()
    frame.scroll:SetPoint("TOPLEFT", 1, -headH - 1)
    frame.scroll:SetPoint("BOTTOMRIGHT", -1, footH + 1)
    local size = slim and 20 or 22
    Theme.SetIcon(frame.compact.icon, slim and "arrow-up-right" or "arrow-down-left")
    frame.compact.tip = slim and L.LMB_FULL or L.LMB_COMPACT
    frame.compact.tipLines = { slim and L.LMB_FULL_TIP or L.LMB_COMPACT_TIP }
    frame.compact:SetSize(size, size); frame.councilIcon:SetSize(size, size)
    frame.compact:ClearAllPoints(); frame.councilIcon:ClearAllPoints()
    if slim then
        frame.compact:SetPoint("TOPRIGHT", -5, -3)
        frame.councilIcon:SetPoint("RIGHT", frame.compact, "LEFT", -2, 0)
    else
        frame.compact:SetPoint("BOTTOMRIGHT", -20, 4)
        frame.councilIcon:SetPoint("BOTTOMLEFT", 6, 4)
    end
end

-- the "⋮" menu: compact on / off, and in compact mode what the footer had
local function menuExtra(o, ml)
    local a = ns.Movers.anchors and ns.Movers.anchors.lcBar
    if not a then return end
    local list = { { text = L.LMB_COMPACT, checked = o.compact and true or false, tip = L.LMB_COMPACT_TIP,
        func = function() Bar.SetCompact(not Bar.Settings().compact) end } }
    if o.compact and ml then
        for _, def in ipairs(Bar.BUTTONS) do
            if def.key ~= "window" and o.buttons[def.key] then
                list[#list + 1] = { text = def.text(), func = function() ns.Safe(def.run); ns.After(0.2, Bar.Layout) end }
            end
        end
    end
    a.opts.extra = list
end

-- the time left to answer, in the head
function Bar.DrawTime()
    local s = running()
    local left = s and s.timeout and s.receivedAt and math.max(0, s.timeout - (GetTime() - s.receivedAt)) or 0
    frame.time:SetShown(left > 0)
    if left <= 0 then return end
    frame.time:SetText(("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)))
    frame.time:SetTextColor(Theme.Color(left < 20 and "bad" or "warn"))
end

-- after the corner grip: the width (docked: of the trade timers, they share it) and the rows
function Bar.TakeSize()
    frame:StopMovingOrSizing()
    local o = Bar.Settings()
    local w, h = frame:GetWidth(), frame:GetHeight()
    ns.Database.Settings().sizes.lcBarGrip = nil
    w = math.floor(math.max(200, math.min(420, w)) + 0.5)
    local tt = Bar.docked and ns.TradeTimers and ns.TradeTimers.Settings()
    if tt then tt.width = math.floor(math.max(160, math.min(420, w * (o.scale or 1) / (tt.scale or 1))) + 0.5); ns.TradeTimers.Layout()
    else o.listWidth = w end
    local rowH, headH, footH = sizes(o)
    o.maxRows = math.max(3, math.min(15, math.floor((h - headH - footH - 2) / rowH + 0.5)))
    Bar.Layout()
end

local function shouldShow(o)
    if ns.Database.Settings().modules.council == false then return false end
    if ns.Movers.ShowSamples() then return o.enabled end
    -- the open council window shows all of it
    if Bar.WindowOpen() then return false end
    if collapsedNow() then return true end
    if not o.enabled then return false end
    if Bar.closed then return false end
    -- tests show the bar for a few minutes, so it can be tried without being loot master
    -- (a test session left open does not keep it on screen)
    if Bar.testUntil and GetTime() < Bar.testUntil then return true end
    -- only for the master looter of a group or raid (master loot must be on)
    if o.onlyRaid and not IsInRaid() then return false end
    return Council.IsMasterLooter()
end
Bar.ShouldShow = function() return shouldShow(Bar.Settings()) end

-- the placeholders of the bar and of the trade timers (docked it hangs on theirs) know how
-- big the two really are, so a small or folded bar reaches every edge of the screen
function Bar.FitEdges()
    local M = ns.Movers
    if not M.SetVisible then return end
    local bar = frame and frame:IsShown() and not M.active
    local sc = Bar.Settings().scale or 1
    local w, h = bar and frame:GetWidth() * sc or 0, bar and frame:GetHeight() * sc or 0
    if bar and not Bar.docked then M.SetVisible("lcBar", 0, 0, w, -h) else M.SetVisible("lcBar") end
    local tt = ns.TradeTimers and ns.TradeTimers.Frame()
    local ts = ns.TradeTimers and ns.TradeTimers.Settings().scale or 1
    local list = tt and tt:IsShown() and not M.active
    local tw, th = list and tt:GetWidth() * ts or 0, list and tt:GetHeight() * ts or 0
    if bar and Bar.docked then
        local low = (Bar.dockY or 2) * sc
        M.SetVisible("tradeTimers", 0, low + h, math.max(w, tw), list and -th or low)
    elseif list then M.SetVisible("tradeTimers", 0, 0, tw, -th)
    else M.SetVisible("tradeTimers") end
end

local tickToken = 0
function Bar.Layout()
    local o = Bar.Settings()
    if not frame then
        if not shouldShow(o) then Bar.FitEdges(); return end
        create()
    end
    if not shouldShow(o) then
        if frame:IsShown() then
            frame:Hide()
            if ns.CouncilPopup then ns.CouncilPopup.Dock() end
        end
        Bar.FitEdges()
        return
    end
    local wasShown = frame:IsShown()
    local ml = not (Council.session and not Council.session.ended) or Council.AmML(Council.session)
    frame.title:SetText(ns.Upper(ml and L.LMB_TITLE or L.LCX_TITLE))
    -- docked: sits on top of the trade expiration timers and takes their width
    local tt = ns.TradeTimers and ns.TradeTimers.Settings()
    local ttAnchor = ns.Movers.anchors and ns.Movers.anchors.tradeTimers
    local docked = o.dock and tt and tt.enabled and ttAnchor ~= nil
    Bar.docked = docked and true or false
    local w = o.listWidth or 270
    if docked then w = math.max(200, math.floor(tt.width * (tt.scale or 1) / (o.scale or 1))) end
    frame:SetWidth(w)
    -- minimised (control strip): the title with "given x / y" only
    local mini = ns.Movers.IsMinimized("lcBar") and not ns.Movers.active
    local compact = o.compact and true or false
    local rowH, headH, footH = sizes(o)
    layoutHead(compact and not mini, mini and HEAD_H or headH, footH)
    menuExtra(o, ml)

    local rows = Bar.Rows()
    frame.list = rows
    local given, total = Bar.Given(rows)
    frame.given:SetText(L.LMB_GIVEN:format(given, total))
    frame.progress:SetWidth(math.max(1, w * (total > 0 and given / total or 0)))
    frame.progress:SetShown(total > 0 and given > 0)
    -- the three parts, each with a head line that folds it
    local Fold = ns.CouncilFold
    local parts = { open = {}, trade = {}, done = {} }
    for _, row in ipairs(rows) do table.insert(parts[Fold.PartOf(row.state)], row) end
    local n, nh, y, timed, first = 0, 0, 0, false, false
    for _, part in ipairs(Fold.PARTS) do
        if #parts[part] > 0 then
            nh = nh + 1
            local head = frame.heads[nh]
            if not head then head = Fold.Head(frame.body); frame.heads[nh] = head end
            head:Set(part, Fold.PartText(part), #parts[part])
            head:SetHeight(compact and 20 or 26)
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", 0, -y); head:SetPoint("TOPRIGHT", 0, -y)
            head:Show()
            y = y + head:GetHeight()
            for _, row in ipairs(parts[part]) do if row.left then timed = true end end
            for _, row in ipairs(Fold.Is(part) and {} or parts[part]) do
                n = n + 1
                local r = frame.rows[n] or buildRow(n)
                r.row = row
                r:SetHeight(rowH - 2)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -y - 1)
                r:SetPoint("TOPRIGHT", 0, -y - 1)
                r.icon:SetTexture(Items.Icon(row.s) or 134400)
                local info = Items.Info(row.s)
                local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
                -- own look of item name and state line (settings page "⋮")
                ns.CouncilText.Apply(r.name, o, "name", 12, false, "text")
                ns.CouncilText.Apply(r.status, o, "status", 11, false, "textDim")
                r.name:SetText((c and ns.QHex(c) or "|cffffffff") .. (info and info.name or (Items.Link(row.s) or row.s)) .. "|r")
                local size = compact and 16 or 26
                r.icon:SetSize(size, size)
                r.name:ClearAllPoints(); r.status:ClearAllPoints()
                r.status:SetJustifyH(compact and "RIGHT" or "LEFT")
                if compact then
                    -- one line: the name, at the right the winner or the answers
                    r.status:SetText(shortStatus(row))
                    local room = w - 6 - size - 6 - 40
                    local sw = math.min(math.ceil((r.status:GetStringWidth() or 40) + 2), math.floor(room * 0.5))
                    r.status:SetWidth(sw)
                    r.status:SetPoint("RIGHT", -34, 0)
                    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
                    r.name:SetWidth(math.max(40, room - sw - 6))
                else
                    local right = row.state == "trade" and (r.trade:GetWidth() + 20) or 38
                    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 7, 1)
                    r.name:SetWidth(math.max(40, w - 26 - 6 - 7 - right))
                    r.status:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 7, -1)
                    r.status:SetText(statusText(row))
                    r.status:SetWidth(math.max(40, w - 26 - 6 - 7 - right))
                end
                Bar.PaintBox(r.box, row)
                r.trade.row = row
                r.trade:SetShown(row.state == "trade" and not compact); r.swap:SetShown(row.state == "trade" and compact)
                r.box:SetShown(row.state ~= "trade")
                r:SetAlpha((row.state == "noaward" or row.state == "kept") and 0.75 or 1)
                r.mark:SetShown(not first and part ~= "done")
                first = first or part ~= "done"
                r:Show()
                y = y + rowH
            end
        end
    end
    for i = n + 1, #frame.rows do frame.rows[i]:Hide() end
    for i = nh + 1, #frame.heads do frame.heads[i]:Hide() end
    frame.empty:ClearAllPoints()
    frame.empty:SetPoint("TOPLEFT", 10, -headH - 10)
    frame.empty:SetPoint("TOPRIGHT", -10, -headH - 10)
    frame.empty:SetShown(#rows == 0)

    -- footer: the council button and the chosen actions as small icon buttons
    local k = 0
    local x = -44      -- (the compact button and the corner grip sit right of them)
    for i = #Bar.BUTTONS, 1, -1 do
        local def = Bar.BUTTONS[i]
        if ml and not compact and def.key ~= "window" and o.buttons[def.key] then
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
    local council = o.buttons.window ~= false or not ml
    local fits = w + x - 6 >= 86
    frame.council:SetWidth(math.max(86, math.min(100, w + x - 6)))
    frame.council:SetShown(council and not compact and fits)
    frame.councilIcon:SetShown(council and (compact or not fits))
    frame.compact:Show()
    -- as high as its items, at most the chosen number of rows and never higher than the screen
    frame.body:SetHeight(math.max(1, y))
    local most = math.max(3, o.maxRows or 8) * rowH
    local screen = (UIParent:GetHeight() or 768) / math.max(0.1, o.scale or 1) - headH - footH - 40
    local bodyH = (#rows == 0) and 40 or math.max(26, math.min(y, most, screen)) + 2
    frame.scroll:SetShown(not mini)
    frame.scroll.bar.track:SetAlpha(mini and 0 or 1)
    frame.corner:SetShown(not mini and not compact)      -- (compact: width and rows in the "⋮" menu)
    if mini then
        for i = 1, #frame.buttons do frame.buttons[i]:Hide() end
        frame.council:Hide(); frame.councilIcon:Hide(); frame.compact:Hide(); frame.empty:Hide()
    end
    frame.footRule:SetShown(not mini and not compact)
    local fullH = headH + bodyH + footH + 2
    local h = mini and (HEAD_H + 2) or fullH
    frame:SetHeight(h)
    ns.UI.Motion.GlideScale(frame, o.scale)
    frame:SetAlpha(o.alpha)
    frame:ClearAllPoints()
    if docked then
        -- minimised it folds up into its head: the head (with the controls) stays where it was
        Bar.dockY = 2 + (fullH - h)
        frame:SetPoint("BOTTOMLEFT", ttAnchor.holder, "TOPLEFT", 0, Bar.dockY)
    else
        frame:SetPoint("TOPLEFT", ns.Movers.anchors.lcBar and ns.Movers.anchors.lcBar.holder or UIParent, "TOPLEFT")
    end
    if ns.Movers.SetDisabled then ns.Movers.SetDisabled("lcBar", docked) end
    frame:Show()
    Bar.FitEdges()
    Bar.DrawTime()
    local max = math.max(0, y - bodyH)
    if (frame.scroll:GetVerticalScroll() or 0) > max then frame.scroll:SetVerticalScroll(max) end
    frame.scroll.UpdateBar()
    if not wasShown and ns.CouncilPopup then ns.CouncilPopup.Dock() end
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
