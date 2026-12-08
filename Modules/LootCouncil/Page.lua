-- Loot council page: the raid's loot by session, what was looted and still
-- waits for the trade, the guild's loot history, and the setup (council roles in game)
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

local search = ""

-- Raid evenings and council sessions: a record belongs to the evening of its
-- date until 6 in the morning; its session is the council session it came from.
-- evening: "last" (the newest evening), "all" or an evening key
local filter = { evening = "last", session = "all", view = "history", query = "", pick = nil }
local function eveningKey(t) return date("%Y-%m-%d", (t or 0) - 6 * 3600) end
local function sessionKey(r) return (tostring(r.id):match("^(.*):%d+$")) or tostring(r.id) end
Council.EveningKey, Council.SessionKey = eveningKey, sessionKey

local function allRecords()
    if Council.AllRecords then return Council.AllRecords() end
    local out = {}
    for _, r in ipairs(ns.Database.Guild().lootHistory) do out[#out + 1] = r end
    for _, r in ipairs(Council.testHistory or {}) do out[#out + 1] = r end
    return out
end

-- evenings, newest first: { key, t, n, zone, sessions = { { key, t, n } } }
-- Kept until the history changes: every redraw asked for it two or three times,
-- each time over up to 1500 records with a date() per record.
local evCache
local function historyStamp()
    local h, test = ns.Database.Guild().lootHistory, Council.testHistory or {}
    local extra = ns.CouncilTrade and ns.CouncilTrade.testRecords or {}
    local first, last = h[1], h[#h]
    return tostring(h) .. ":" .. #h .. ":" .. tostring(first and first.id) .. ":" .. tostring(last and last.id)
        .. ":" .. tostring(last and last.t) .. ":" .. tostring(test) .. ":" .. #test .. ":" .. #extra
end
local function evenings()
    local stamp = historyStamp()
    if evCache and evCache.stamp == stamp then return evCache.list, evCache.byKey end
    local byKey, list = {}, {}
    for _, r in ipairs(allRecords()) do
        local k = eveningKey(r.t)
        local e = byKey[k]
        if not e then
            e = { key = k, t = r.t or 0, n = 0, zones = {}, sessions = {}, byS = {} }
            byKey[k] = e
            list[#list + 1] = e
        end
        e.n = e.n + 1
        e.t = math.min(e.t, r.t or e.t)
        if type(r.z) == "string" and r.z ~= "" then e.zones[r.z] = (e.zones[r.z] or 0) + 1 end
        local sk = sessionKey(r)
        local s = e.byS[sk]
        if not s then s = { key = sk, t = r.t or 0, n = 0, zone = r.z }; e.byS[sk] = s; e.sessions[#e.sessions + 1] = s end
        s.n = s.n + 1
        s.t = math.min(s.t, r.t or s.t)
    end
    for _, e in ipairs(list) do
        local best, bn = nil, 0
        for z, n in pairs(e.zones) do if n > bn then best, bn = z, n end end
        e.zone = best
        table.sort(e.sessions, function(a, b) return a.t < b.t end)
    end
    table.sort(list, function(a, b) return a.t > b.t end)
    evCache = { stamp = stamp, list = list, byKey = byKey }
    return list, byKey
end
Council.Evenings = evenings
-- after edits inside a record (zone, winner …) the next call builds anew
function Council.ForgetEvenings() evCache = nil end

-- the evening the filter stands on ("all" for every evening)
local function shownEvening()
    if filter.evening == "last" then
        local list = evenings()
        return list[1] and list[1].key or "all"
    end
    return filter.evening
end

-- search: item name or character
local function matches(r, q)
    if q == "" then return true end
    local info = Items.Info(r.i)
    local name = (info and info.name or tostring(r.i or "")):lower()
    if name:find(q, 1, true) then return true end
    local g = r.to and ns.Guild.Find(r.to)
    local who = Names.Display(g and g.name or r.to or ""):lower()
    return who:find(q, 1, true) ~= nil
end

local function inFilter(r)
    local ev = shownEvening()
    if ev ~= "all" and eveningKey(r.t) ~= ev then return false end
    if filter.session ~= "all" and sessionKey(r) ~= filter.session then return false end
    return matches(r, filter.query)
end

local function historyRows()
    local rows = {}
    for _, r in ipairs(allRecords()) do
        if inFilter(r) then
            local info = Items.Info(r.i)
            rows[#rows + 1] = { key = r.id, r = r, name = info and info.name or "" }
        end
    end
    return rows
end
-- the records currently shown (export / share of one evening)
local function shownRecords()
    local out = {}
    for _, row in ipairs(historyRows()) do if not row.r.testOnly then out[#out + 1] = row.r end end
    return out
end
Council.ShownRecords = shownRecords

---------------------------------------------------------------------------
-- Look: response colours, badges, trade state
---------------------------------------------------------------------------
-- an inline dot in any colour (the response colours are not theme roles)
local function dot(c, size)
    size = size or 10
    local path, dim = Theme.IconFile("dot", size)
    return ("|T%s.tga:%d:%d:0:0:%d:%d:0:%d:0:%d:%d:%d:%d|t"):format(path, size, size, dim, dim, dim, dim,
        math.floor((c[1] or 0.6) * 255), math.floor((c[2] or 0.6) * 255), math.floor((c[3] or 0.6) * 255))
end
Council.Dot = dot

-- colour of an awarded answer: the answer key of the setup, else by its text
local function responseColor(rk, text)
    if type(rk) == "string" and rk:find("^reason:") then return { 0.75, 0.6, 0.9 } end
    for _, x in ipairs(Council.Config().responses or {}) do
        if x.k == rk or (text and x.t == text) then return x.c end
    end
    return { 0.6, 0.6, 0.6 }
end
Council.ResponseColor = responseColor

-- "● BIS" in the answer's colour
local function badge(rk, text)
    if not text or text == "" then return Theme.HexColor("muted", "–") end
    local c = responseColor(rk, text)
    return dot(c, 9) .. " " .. ns.Hex(c[1], c[2], c[3], ns.Upper(text))
end
Council.ResponseBadge = badge

local function winnerText(r)
    if not r.to then return Theme.HexColor("muted", L.LMB_NO_AWARD) end
    local g = ns.Guild.Find(r.to)
    return ns.ColorName(g and g.name or r.to, g and g.class)
end

-- trade state of a record: "TRADED", "TRADE · 3:09 h left", "TRADE" or ""
local function tradeText(r, where)
    if r.tr then return Theme.HexColor("good", ns.Upper(L.LMB_TRADED)) end
    if not r.to or Names.Same(r.to, r.by or "") then return "" end
    if ns.Now() - (r.t or 0) > 6 * 3600 then return "" end
    local h = where and where[r.id]
    if h then
        local left = h.expires - GetTime()
        return Theme.HexColor(left < 900 and "warn" or "accent", ns.Upper(L.LMB_TRADE)) .. "  " .. Theme.HexColor("textDim", ns.CouncilTrade.LeftText(left))
    end
    return Theme.HexColor("muted", ns.Upper(L.LMB_TRADE))
end

local function tradePlan()
    if not ns.CouncilTrade then return {} end
    local _, where = ns.CouncilTrade.Plan()
    return where
end

---------------------------------------------------------------------------
-- Session view: the items of one session and their state
---------------------------------------------------------------------------
local function sessionChoices()
    local out = {}
    local s = Council.session
    if s then
        out[#out + 1] = { value = "live", text = (s.ended and L.LCS_LAST_SESSION or L.LCS_LIVE_SESSION) .. "  ·  " .. L.LC_N_ITEMS:format(#s.items)
            .. (s.test and ("  ·  " .. L.LC_TEST_TAG) or "") }
    end
    local ev = shownEvening()
    local list = evenings()
    for _, e in ipairs(list) do
        if ev == "all" or e.key == ev then
            for k = #e.sessions, 1, -1 do
                local x = e.sessions[k]
                if not (s and x.key == tostring(s.id)) and #out < 40 then
                    out[#out + 1] = { value = x.key, text = date("%d.%m. %H:%M", x.t) .. (x.zone and ("  ·  " .. x.zone) or "")
                        .. "  ·  " .. L.LC_N_ITEMS:format(x.n) }
                end
            end
        end
    end
    return out
end

local function currentPick()
    local choices = sessionChoices()
    for _, c in ipairs(choices) do if c.value == filter.pick then return filter.pick end end
    return choices[1] and choices[1].value or nil
end

local function liveRows(s, where)
    local rows, recs = {}, {}
    for _, r in ipairs(allRecords()) do
        if sessionKey(r) == tostring(s.id) then recs[r.id] = r end
    end
    local members = 0
    for _ in ns.GroupUnits() do members = members + 1 end
    for i, item in ipairs(s.items) do
        local row = { key = "live:" .. i, live = true, i = i, s = item.s }
        local rec = recs[tostring(s.id) .. ":" .. i]
        row.r = rec
        local votes, answered = 0, 0
        for _ in pairs(s.cand[i] or {}) do answered = answered + 1 end
        if item.awarded then
            for _ in pairs(s.votes[i] and s.votes[i][item.awarded] or {}) do votes = votes + 1 end
            local info = Council.ResponseInfo(item.ar, s)
            row.state, row.order = "awarded", 2
            row.to, row.rk, row.rt = item.awarded, item.ar, info.t
            local c = s.cand[i] and s.cand[i][item.awarded]
            row.class = c and c.c
        elseif s.ended then
            row.state, row.order = "noaward", 3
        else
            row.state, row.order = "voting", 1
            row.answered, row.total = answered, math.max(answered, members, s.test and 7 or 0)
        end
        row.votes = votes
        row.trade = rec and tradeText(rec, where) or ((item.awarded and item.lmTraded) and Theme.HexColor("good", ns.Upper(L.LMB_TRADED)) or "")
        local info = Items.Info(item.s)
        row.name = info and info.name or ""
        if matches({ i = item.s, to = item.awarded }, filter.query) then rows[#rows + 1] = row end
    end
    return rows
end

local function sessionRows()
    local where = tradePlan()
    local pick = currentPick()
    if not pick then return {} end
    if pick == "live" and Council.session then return liveRows(Council.session, where) end
    local rows = {}
    for _, r in ipairs(allRecords()) do
        if sessionKey(r) == pick and matches(r, filter.query) then
            local info = Items.Info(r.i)
            rows[#rows + 1] = { key = r.id, r = r, s = r.i, state = "awarded", order = 2, to = r.to, rk = r.rk, rt = r.r, votes = r.v or 0,
                trade = tradeText(r, where), name = info and info.name or "" }
        end
    end
    return rows
end

---------------------------------------------------------------------------
-- Looted view: tonight's loot – handed over, waiting for the trade, still in the bags
---------------------------------------------------------------------------
local function lootedRows()
    local rows = {}
    local H = ns.CouncilTrade
    local due, where = {}, {}
    if H then due, where = H.Plan() end
    local ev = shownEvening()
    local me = Names.Me()
    for _, r in ipairs(allRecords()) do
        if (ev == "all" or eveningKey(r.t) == ev) and matches(r, filter.query) then
            local row = { key = r.id, r = r, s = r.i, to = r.to, t = r.t }
            local h = where[r.id]
            if r.tr then row.state, row.order = "traded", 4
            elseif not r.to or Names.Same(r.to, r.by or "") then row.state, row.order = "kept", 5
            elseif h then row.state, row.order, row.left = "waiting", 1, h.expires - GetTime()
            elseif Names.Same(r.by or "", me) and ns.Now() - (r.t or 0) < 6 * 3600 then row.state, row.order = "missing", 2
            elseif ns.Now() - (r.t or 0) < 6 * 3600 then row.state, row.order = "waiting", 1
            else row.state, row.order = "old", 6 end
            local info = Items.Info(r.i)
            row.name = info and info.name or ""
            rows[#rows + 1] = row
        end
    end
    -- the loot master's tradeable items nobody got yet, and the queue
    local tonight = ev == "all" or ev == eveningKey(ns.Now())
    if H and tonight then
        local matched = {}
        for _, h in pairs(where) do matched[h] = true end
        for k, h in ipairs(H.Holdings()) do
            local info = Items.Info(h.s)
            if not matched[h] and (info and (info.quality or 0) >= (Council.Config().quality or 4)) and matches({ i = h.s }, filter.query) then
                rows[#rows + 1] = { key = "bag:" .. k, s = h.s, bag = h, state = "bags", order = 3, left = h.expires - GetTime(),
                    name = info and info.name or "" }
            end
        end
        for k, s in ipairs(Council.pending) do
            if matches({ i = s }, filter.query) then
                local info = Items.Info(s)
                rows[#rows + 1] = { key = "queue:" .. k, s = s, state = "queued", order = 0, name = info and info.name or "" }
            end
        end
    end
    return rows
end

local LOOTED_STATE = {
    traded = { "good", "LMB_TRADED" }, kept = { "muted", "LMB_KEPT" }, waiting = { "accent", "LCS_WAITING" },
    missing = { "warn", "LMB_TRADE_NOT_IN_BAGS" }, old = { "muted", "LCS_OLD" }, bags = { "textDim", "LCS_IN_BAGS" },
    queued = { "gold", "LCS_QUEUED" },
}

local function namesText(cfg)
    local out = {}
    for _, n in ipairs(cfg.names or {}) do out[#out + 1] = Names.Display(n) end
    return table.concat(out, ", ")
end

local function parseNames(text)
    local list = {}
    for part in (text or ""):gmatch("[^,;]+") do
        local key = Names.Key(part)
        if key then list[#list + 1] = key end
    end
    return list
end

local function changed() Council.ConfigChanged() end
local exportFormat, exportDays = "rclc", -1

-- accent underline under the chosen part of a segmented control
local function underline(seg)
    for _, b in ipairs(seg.buttons) do
        b.line = UI.Fill(b, "accent", "ARTWORK")
        b.line:SetHeight(2)
        b.line:SetPoint("BOTTOMLEFT", 6, 1); b.line:SetPoint("BOTTOMRIGHT", -6, 1)
        b.bg:SetAlpha(0.45)
    end
    hooksecurefunc(seg, "Refresh", function(self)
        for _, b in ipairs(self.buttons) do if b.line then b.line:SetShown(b.bg:IsShown()) end end
    end)
    seg:Refresh()
end

UI.AddPage("council", L.PAGE_COUNCIL, 40, function(content, page)
    -- top row: Loot | Settings on the left, the actions on the right (before the page search)
    local toolbar = UI.Toolbar(content, {
        { text = L.LC_OPEN_WINDOW, width = 140, icon = "gem", onClick = function() ns.CouncilWindow.Show() end },
        { text = L.LC_PREPARE, width = 150, icon = "chevron-right", onClick = function() ns.CouncilWindow.ShowQueue() end, tip = L.LC_PREPARE_TIP },
        { text = L.LC_TEST, width = 110, icon = "sparkles", onClick = function() Council.Test() end, tip = L.LC_TEST_TIP },
        { text = "", width = 34, icon = "users", onClick = function() Council.ShareConfig() end, tip = L.LC_SHARE_TIP },
    })
    toolbar.right = true
    toolbar:SetPoint("TOPLEFT", content, "TOPLEFT", 190, -6)
    toolbar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), -6)
    toolbar:Fit()
    page.toolbar = toolbar

    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.TAB_ROW_H + 8))
    holder:SetPoint("BOTTOMRIGHT")
    local tabs = {}

    -- loot: session / looted / history
    local history = CreateFrame("Frame", nil, holder)
    history:SetAllPoints()
    local lists = {}
    local layoutTop

    -- row 1: views (with their counts), search, last raid / all – export and share on the right
    local views = UI.Segmented(history, 330, {
        { value = "session", text = L.LCS_VIEW_SESSION }, { value = "looted", text = L.LCS_VIEW_LOOTED },
        { value = "history", text = L.LC_HISTORY },
    }, function() return filter.view end, function(v) filter.view = v; history.Refresh() end)
    views:SetHeight(26)
    underline(views)
    page.councilViews = views
    local searchBox = UI.EditBox(history, 220, 26, L.LCS_SEARCH)
    searchBox.onChange = function(_, text)
        filter.query = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        ns.Debounce("lc-page-search", 0.15, function() history.Refresh() end)
    end
    local scope = UI.Segmented(history, 170, { { value = "last", text = L.LCS_LAST_RAID }, { value = "all", text = L.LCS_ALL } },
        function() return filter.evening end, function(v)
            filter.evening, filter.session = v, "all"
            if v ~= "all" then exportDays = -1 elseif exportDays == -1 then exportDays = 7 end
            history.Refresh()
        end)
    scope:SetHeight(26)
    underline(scope)
    scope.tip = { L.LCS_SCOPE_TIP }
    local share = UI.Button(history, L.LC_SHARE_HISTORY, 150, 26, function()
        if exportDays == -1 then Council.ShareHistory(shownRecords()) else Council.ShareHistory(exportDays > 0 and exportDays or 3650) end
    end, "users")
    share.tip = { L.LC_SHARE_HISTORY_TIP }
    -- export: range and format in one menu (picking a format exports)
    local export
    local function rangeItems()
        local items = { { value = 1, text = L.LC_RANGE_TODAY }, { value = 7, text = L.PERIOD_WEEK }, { value = 30, text = L.PERIOD_MONTH },
            { value = 0, text = L.PERIOD_ALL } }
        if filter.evening ~= "all" then table.insert(items, 1, { value = -1, text = L.LC_RANGE_SHOWN }) end
        return items
    end
    local function doExport(f)
        exportFormat = f
        local text, n = Council.HistoryExport(exportFormat, exportDays == -1 and shownRecords() or exportDays)
        ns.Share.ShowText(L.LC_EXPORT_TITLE:format(n), L.LC_EXPORT_HINT, text)
    end
    export = UI.Button(history, L.LC_EXPORT, 100, 26, function()
        local range = {}
        for _, it in ipairs(rangeItems()) do
            range[#range + 1] = { text = it.text, checked = exportDays == it.value, func = function() exportDays = it.value end }
        end
        local entries = { { title = L.LC_EXPORT }, { text = L.LCS_EXPORT_RANGE, submenu = range }, { divider = true } }
        for _, f in ipairs(Council.EXPORT_FORMATS) do
            entries[#entries + 1] = { text = L["LC_FMT_" .. f] or f:upper(), checked = f == exportFormat, func = function() doExport(f) end }
        end
        UI.ContextMenu(entries)
    end, "scroll-text")
    export.tip = { L.LCS_EXPORT_TIP }
    export:SetPoint("RIGHT", share, "LEFT", -8, 0)

    -- row 2: the numbers of the raid shown
    local KPIS = { { "items", "textDim", "package" }, { "main", "good", "star" }, { "off", "lapis", "shield" }, { "other", "muted", "layers" } }
    local kpis = {}
    for i, k in ipairs(KPIS) do
        local c = UI.Card(history, 6)
        c:SetHeight(62)
        c.cap = UI.Text(c, 10, k[2], "LEFT", nil, true)
        c.cap:SetPoint("TOPLEFT", c, "TOPLEFT", 16, -12); c.cap:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -12)
        c.cap:SetText(ns.Upper(L["LCS_KPI_" .. k[1]:upper()]))
        c.value = UI.Text(c, 24, "text", "LEFT", nil, true)
        c.value:SetPoint("TOPLEFT", 16, -27)
        -- the kind as an icon on the right
        c.icon = UI.Icon(c, k[3], 22, k[2])
        c.icon:SetPoint("RIGHT", -16, 0)
        c.icon:SetAlpha(0.8)
        kpis[i] = c
        kpis[k[1]] = c
    end
    page.councilKpis = kpis

    -- row 3: the evening shown as a heading – zone, date, items – and a link to pick another
    local eveningHead = CreateFrame("Frame", nil, history)
    eveningHead:SetHeight(24)
    eveningHead.title = UI.Text(eveningHead, 16, "text", "LEFT", nil, true)
    eveningHead.title:SetPoint("LEFT", 0, 0)
    eveningHead.info = UI.Text(eveningHead, 12, "muted", "LEFT")
    eveningHead.info:SetPoint("LEFT", eveningHead.title, "RIGHT", 10, 0)
    local change = CreateFrame("Button", nil, eveningHead)
    change:SetHeight(20)
    change.text = UI.Text(change, 12, "accent", "LEFT")
    change.text:SetPoint("LEFT", 0, 0)
    change.text:SetText(L.LCS_CHANGE_EVENING)
    change.arrow = UI.Icon(change, "chevron-down", 9, "accent")
    change.arrow:SetPoint("LEFT", change.text, "RIGHT", 4, -1)
    local function fitChange() change:SetWidth((change.text:GetStringWidth() or 90) + 17) end
    fitChange()
    Theme.OnApply(fitChange)
    change:SetPoint("LEFT", eveningHead.info, "RIGHT", 12, 0)
    change:SetScript("OnEnter", function(self) self.text:SetTextColor(Theme.Color("text")) end)
    change:SetScript("OnLeave", function(self) self.text:SetTextColor(Theme.Color("accent")) end)
    eveningHead.rule = UI.Fill(eveningHead, "borderDim", "ARTWORK")
    eveningHead.rule:SetHeight(1)
    eveningHead.rule:SetPoint("LEFT", change, "RIGHT", 12, 0)
    eveningHead.rule:SetPoint("RIGHT", eveningHead, "RIGHT", 0, 0)
    page.eveningHead = eveningHead

    local eveningDD, sessionDD
    local function eveningLabel(e)
        return date("%a %d.%m.", e.t) .. (e.zone and ("  ·  " .. e.zone) or "") .. "  ·  " .. L.LC_N_ITEMS:format(e.n)
    end
    local function currentEvening()
        local ev = shownEvening()
        if ev == "all" then return nil end
        local _, byKey = evenings()
        return byKey[ev]
    end
    local function pickEvening(v)
        filter.evening, filter.session = v, "all"
        if v ~= "all" then exportDays = -1 elseif exportDays == -1 then exportDays = 7 end
        history.Refresh()
    end
    -- (kept as a dropdown for keyboard and tests; shown as the link above)
    eveningDD = UI.Dropdown(history, 250, function()
        local items = { { value = "last", text = L.LCS_LAST_RAID }, { value = "all", text = L.LC_ALL_EVENINGS } }
        for _, e in ipairs(evenings()) do items[#items + 1] = { value = e.key, text = eveningLabel(e) } end
        return items
    end, function() return filter.evening end, pickEvening)
    eveningDD:Hide()
    change:SetScript("OnClick", function()
        local entries = { { title = L.LC_EVENING_TIP } }
        entries[#entries + 1] = { text = L.LCS_LAST_RAID, checked = filter.evening == "last", func = function() pickEvening("last") end }
        entries[#entries + 1] = { text = L.LC_ALL_EVENINGS, checked = filter.evening == "all", func = function() pickEvening("all") end }
        entries[#entries + 1] = { divider = true }
        for i, e in ipairs(evenings()) do
            if i > 30 then break end
            entries[#entries + 1] = { text = eveningLabel(e), checked = filter.evening == e.key, func = function() pickEvening(e.key) end }
        end
        UI.ContextMenu(entries)
    end)
    sessionDD = UI.Dropdown(history, 170, function()
        local items = { { value = "all", text = L.LC_ALL_SESSIONS } }
        local e = currentEvening()
        for _, s in ipairs(e and e.sessions or {}) do
            items[#items + 1] = { value = s.key, text = date("%H:%M", s.t) .. "  ·  " .. L.LC_N_ITEMS:format(s.n) }
        end
        return items
    end, function() return filter.session end, function(v) filter.session = v; history.Refresh() end)
    sessionDD.tip = { L.LC_SESSION_TIP }
    -- row 2 (session): which session
    local pickDD = UI.Dropdown(history, 330, function()
        local items = sessionChoices()
        if #items == 0 then items[1] = { value = "none", text = L.LCS_NO_SESSIONS } end
        return items
    end, function() return currentPick() or "none" end, function(v) if v ~= "none" then filter.pick = v; history.Refresh() end end)
    pickDD.tip = { L.LCS_PICK_TIP }
    local sessionInfo = UI.Text(history, 11, "muted")
    sessionInfo:SetPoint("LEFT", pickDD, "RIGHT", 12, 0)
    local openWindow = UI.Button(history, L.LC_OPEN_WINDOW, 150, 24, function() ns.CouncilWindow.Show() end, "scale")
    local lootedInfo = UI.Text(history, 11, "muted")

    -- click on an entry: delete it, its session or its whole evening (for the guild)
    local function deleteMenu(row)
        local r = row.r
        local info = Items.Info(r.i)
        local entries = { { title = info and info.link or r.i } }
        local function mine(records)
            local out = {}
            for _, x in ipairs(records) do if Council.CanDeleteRecord(x) then out[#out + 1] = x end end
            return out
        end
        local function run(records)
            local n = Council.RemoveHistory(records)
            if n > 0 then ns.Print(L.LC_DELETED:format(n)) end
        end
        -- the loot master ticks an award off as traded (or not)
        if ns.CouncilTrade and Names.Same(r.by or "", Names.Me()) and r.to and not Names.Same(r.to, r.by or "") then
            entries[#entries + 1] = { text = r.tr and L.LCS_MARK_UNTRADED or L.LCS_MARK_TRADED,
                func = function() ns.CouncilTrade.SetTraded({ r }, not r.tr) end }
        end
        local can = Council.CanDeleteRecord(r)
        entries[#entries + 1] = { text = L.LC_DELETE_ENTRY, disabled = not can,
            tip = can and L.LC_DELETE_TIP or L.LC_DELETE_NOT_ALLOWED, func = function() run({ r }) end }
        local ek, sk = eveningKey(r.t), sessionKey(r)
        local sameEvening, sameSession = {}, {}
        for _, x in ipairs(allRecords()) do
            if eveningKey(x.t) == ek then
                sameEvening[#sameEvening + 1] = x
                if sessionKey(x) == sk then sameSession[#sameSession + 1] = x end
            end
        end
        if #sameSession > 1 and #sameSession < #sameEvening then
            local ok = mine(sameSession)
            entries[#entries + 1] = { text = L.LC_DELETE_SESSION:format(#ok), disabled = #ok == 0,
                tip = #ok > 0 and L.LC_DELETE_TIP or L.LC_DELETE_NOT_ALLOWED, func = function() run(ok) end }
        end
        if #sameEvening > 1 then
            local ok = mine(sameEvening)
            entries[#entries + 1] = { text = L.LC_DELETE_EVENING:format(date("%d.%m.", (r.t or 0) - 6 * 3600), #ok), disabled = #ok == 0,
                tip = #ok > 0 and L.LC_DELETE_TIP or L.LC_DELETE_NOT_ALLOWED, func = function() run(ok) end }
        end
        entries[#entries + 1] = { divider = true }
        entries[#entries + 1] = { text = L.LCS_SHOW_SESSION, func = function()
            filter.view, filter.pick = "session", sk
            filter.evening, filter.session = ek, "all"
            history.Refresh()
        end }
        entries[#entries + 1] = { text = L.LC_SHOW_EVENING, func = function()
            filter.view, filter.evening, filter.session = "history", ek, "all"
            exportDays = -1
            history.Refresh()
        end }
        UI.ContextMenu(entries)
    end

    local function itemCell(row)
        local info = Items.Info(row.s or (row.r and row.r.i))
        return info and info.link or (row.s or (row.r and row.r.i) or "")
    end
    local function itemIcon(row) return Items.Icon(row.s or (row.r and row.r.i)) end

    -- the loot history: item with its boss below, who got it, the answer as a tag, the votes as a bar, the trade
    local function qualityColor(row)
        local info = Items.Info(row.s or (row.r and row.r.i))
        local qc = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
        if qc then return qc.r, qc.g, qc.b end
        return 0.4, 0.4, 0.4
    end
    lists.history = UI.List(history, {
        sortKey = "t", sortDesc = true, rowHeight = 46, noHeader = true,
        columns = {
            { key = "item", title = L.COL_ITEM, flex = true, minWidth = 180, icon = itemIcon, iconSize = 34, iconBorder = qualityColor, wrap = true,
              text = function(row)
                  local r = row.r
                  local where = r.b or r.z or ""
                  if filter.evening == "all" then where = date("%a %d.%m.", r.t or 0) .. (where ~= "" and ("  ·  " .. where) or "") end
                  return itemCell(row) .. "\n" .. Theme.HexColor("muted", where)
              end,
              sort = function(row) return row.r.t or 0 end },
            { key = "to", title = L.LCS_COL_CHARACTER, width = 170, text = function(row) return winnerText(row.r) end,
              sort = function(row) return row.r.to or "" end },
            { key = "r", title = L.LCS_COL_NEED, width = 104, pillMin = 76,
              text = function(row) return row.r.r and row.r.r ~= "" and ns.Upper(row.r.r) or Theme.HexColor("muted", "–") end,
              pill = function(row)
                  if not row.r.r or row.r.r == "" then return nil end
                  local c = responseColor(row.r.rk, row.r.r)
                  return c[1], c[2], c[3]
              end,
              sort = function(row) return row.r.r or "" end },
            { key = "v", title = L.LC_VOTES, width = 104, optional = 2, meterWidth = 70,
              meter = function(row) return (row.r.v or 0) / math.max(1, history.maxVotes or 1) end,
              text = function(row) return Theme.HexColor("textDim", tostring(row.r.v or 0)) end,
              sort = function(row) return row.r.v or 0 end },
            { key = "trade", title = L.LCS_COL_TRADE, width = 130, align = "RIGHT", optional = 1, text = function(row) return tradeText(row.r, history.where) end,
              sort = function(row) return row.r.tr and 2 or 1 end },
        },
        onEnter = function(frame, row) Items.ShowTooltip(frame, row.r.i) end,
        onClick = function(row) deleteMenu(row) end,
    })
    lists.history:SetEmptyText(L.LC_HISTORY_EMPTY)

    -- one session
    local STATE = { voting = { "accent", "LCS_STATE_VOTING" }, awarded = { "good", "LCS_STATE_AWARDED" }, noaward = { "muted", "LMB_NO_AWARD" } }
    lists.session = UI.List(history, {
        sortKey = "order",
        columns = {
            { key = "item", title = L.COL_ITEM, flex = true, minWidth = 160, text = itemCell, icon = itemIcon, sort = function(row) return row.name end },
            { key = "order", title = L.LCS_COL_STATE, width = 150,
              text = function(row)
                  local st = STATE[row.state] or STATE.awarded
                  local t = L[st[2]]
                  if row.state == "voting" then t = L.LCS_STATE_VOTING:format(row.answered or 0, row.total or 0) end
                  return Theme.HexColor(st[1], t)
              end, sort = function(row) return (row.order or 0) * 100 + (row.i or 0) end },
            { key = "to", title = L.LC_WINNER, width = 140,
              text = function(row)
                  if not row.to then return Theme.HexColor("muted", "–") end
                  local g = ns.Guild.Find(row.to)
                  return ns.ColorName(g and g.name or row.to, (g and g.class) or row.class)
              end, sort = function(row) return row.to or "" end },
            { key = "r", title = L.LCS_COL_NEED, width = 104, text = function(row) return row.to and badge(row.rk, row.rt) or "" end },
            { key = "v", title = L.LC_VOTES, width = 50, align = "CENTER", optional = 2, text = function(row) return tostring(row.votes or 0) end,
              sort = function(row) return row.votes or 0 end },
            { key = "trade", title = L.LCS_COL_TRADE, width = 150, optional = 1, text = function(row) return row.trade or "" end },
        },
        onEnter = function(frame, row) Items.ShowTooltip(frame, row.s) end,
        onClick = function(row)
            if row.live then ns.CouncilWindow.ShowItem(row.i)
            elseif row.r then deleteMenu(row) end
        end,
    })
    lists.session:SetEmptyText(L.LCS_SESSION_EMPTY, L.LCS_SESSION_EMPTY_HINT)

    -- tonight's loot
    lists.looted = UI.List(history, {
        sortKey = "state",
        columns = {
            { key = "item", title = L.COL_ITEM, flex = true, minWidth = 160, text = itemCell, icon = itemIcon, sort = function(row) return row.name end },
            { key = "to", title = L.LCS_COL_CHARACTER, width = 140,
              text = function(row) return row.r and winnerText(row.r) or Theme.HexColor("muted", "–") end, sort = function(row) return row.to or "" end },
            { key = "state", title = L.LCS_COL_STATE, width = 170,
              text = function(row)
                  local st = LOOTED_STATE[row.state]
                  return st and Theme.HexColor(st[1], L[st[2]]) or ""
              end, sort = function(row) return (row.order or 0) * 1e10 + (row.left or 0) end },
            { key = "left", title = L.LCS_COL_LEFT, width = 110, optional = 1,
              text = function(row) return row.left and Theme.HexColor(row.left < 900 and "warn" or "textDim", ns.CouncilTrade.LeftText(row.left)) or "" end,
              sort = function(row) return row.left or 1e9 end },
        },
        onEnter = function(frame, row) Items.ShowTooltip(frame, row.s) end,
        onClick = function(row)
            if row.r then deleteMenu(row)
            elseif row.state == "bags" then
                UI.ContextMenu({ { title = Items.Link(row.s) or row.s },
                    { text = L.TT_ADD_LC, func = function() ns.CouncilQueue.Add(row.s) end } })
            elseif row.state == "queued" then ns.CouncilWindow.ShowQueue() end
        end,
    })
    lists.looted:SetEmptyText(L.LCS_LOOTED_EMPTY, L.LCS_LOOTED_EMPTY_HINT)

    local function currentList() return lists[filter.view] or lists.history end

    -- responsive: one row when it fits, else the search moves to a row of its own
    layoutTop = function()
        local w = history:GetWidth() or 900
        if w <= 0 then w = 900 end
        local v = filter.view
        local hist, sess, loot = v == "history", v == "session", v == "looted"
        share:SetShown(hist); export:SetShown(hist)
        local viewsW = w < 700 and 250 or (w < 960 and 280 or 330)
        local scopeW = w < 960 and 150 or 170
        scope:SetWidth(scopeW)
        views:SetWidth(viewsW)
        views:ClearAllPoints(); views:SetPoint("TOPLEFT", 0, 0)
        scope:ClearAllPoints(); searchBox:ClearAllPoints(); share:ClearAllPoints()
        local buttonsW = hist and (100 + 8 + 150) or 0
        local oneRow = w >= viewsW + 10 + 140 + 10 + scopeW + 16 + buttonsW
        local y
        if oneRow then
            searchBox:SetPoint("LEFT", views, "RIGHT", 10, 0)
            searchBox:SetWidth(math.min(240, w - viewsW - 10 - 10 - scopeW - 16 - buttonsW))
            scope:SetPoint("LEFT", searchBox, "RIGHT", 10, 0)
            share:SetPoint("TOPRIGHT", 0, 0)
            y = -40
        elseif w >= viewsW + 10 + scopeW + 16 + buttonsW then
            scope:SetPoint("LEFT", views, "RIGHT", 10, 0)
            share:SetPoint("TOPRIGHT", 0, 0)
            searchBox:SetPoint("TOPLEFT", 0, -34)
            searchBox:SetWidth(math.min(320, w))
            y = -74
        else
            scope:SetPoint("LEFT", views, "RIGHT", 10, 0)
            searchBox:SetPoint("TOPLEFT", 0, -34)
            searchBox:SetWidth(math.max(120, w - buttonsW - 16))
            share:SetPoint("TOPRIGHT", 0, -34)
            y = -74
        end

        -- history: the numbers of the raid, the evening as a heading
        local withKpis = hist and (history:GetHeight() or 600) >= 420
        local kw = (w - 3 * 12) / 4
        for i, c in ipairs(kpis) do
            c:SetShown(withKpis)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", (i - 1) * (kw + 12), y)
            c:SetWidth(kw)
        end
        if withKpis then y = y - 62 - 16 end
        eveningHead:SetShown(hist)
        eveningHead:ClearAllPoints()
        local e = currentEvening()
        sessionDD:SetShown(hist and e ~= nil and #e.sessions > 1)
        sessionDD:ClearAllPoints()
        if sessionDD:IsShown() then
            sessionDD:SetPoint("TOPRIGHT", 0, y)
            eveningHead:SetPoint("TOPLEFT", 0, y); eveningHead:SetPoint("TOPRIGHT", sessionDD, "TOPLEFT", -12, 0)
        else
            eveningHead:SetPoint("TOPLEFT", 0, y); eveningHead:SetPoint("TOPRIGHT", 0, y)
        end

        pickDD:SetShown(sess); sessionInfo:SetShown(sess and w >= 760); openWindow:SetShown(sess and Council.session ~= nil)
        lootedInfo:SetShown(loot)
        pickDD:ClearAllPoints(); lootedInfo:ClearAllPoints(); openWindow:ClearAllPoints()
        local listTop
        if hist then
            listTop = y - 34
        elseif sess then
            pickDD:SetPoint("TOPLEFT", 0, y)
            pickDD:SetWidth(math.min(330, math.max(180, w - 170)))
            openWindow:SetPoint("TOPRIGHT", 0, y)
            sessionInfo:SetPoint("RIGHT", openWindow, "LEFT", -12, 0)
            listTop = y - 34
        else
            lootedInfo:SetPoint("TOPLEFT", 2, y - 4)
            lootedInfo:SetPoint("TOPRIGHT", -2, y - 4)
            listTop = y - 26
        end
        for key, list in pairs(lists) do
            list:SetShown(key == v)
            list:ClearAllPoints()
            list:SetPoint("TOPLEFT", 0, listTop)
            list:SetPoint("BOTTOMRIGHT")
        end
    end
    history:HookScript("OnSizeChanged", function() layoutTop() end)

    local lootedCount = 0
    -- the numbers of the raid shown: items, main spec, off spec, the rest
    -- by the answer key, else by its text (imported history has only the text)
    local MAIN = { bis = true, up = true, need = true, ms = true, main = true, upgrade = true, mainspec = true }
    local OFF = { os = true, off = true, offspec = true }
    local function kind(r)
        local k = type(r.rk) == "string" and r.rk:lower() or nil
        local t = type(r.r) == "string" and r.r:lower():gsub("[^%a]", "") or ""
        if MAIN[k] or MAIN[t] then return "main" end
        if OFF[k] or OFF[t] then return "off" end
        return "other"
    end
    local function refreshStats()
        local n, main, off, other = 0, 0, 0, 0
        local votes = 1
        for _, r in ipairs(allRecords()) do
            if inFilter(r) then
                n = n + 1
                local k = kind(r)
                if k == "main" then main = main + 1 elseif k == "off" then off = off + 1 else other = other + 1 end
                votes = math.max(votes, r.v or 0)
            end
        end
        history.maxVotes = votes
        kpis.items.value:SetText(tostring(n))
        kpis.main.value:SetText(tostring(main))
        kpis.off.value:SetText(tostring(off))
        kpis.other.value:SetText(tostring(other))
        -- the heading: zone, date and items of the evening (or every evening)
        local e = currentEvening()
        if e then
            eveningHead.title:SetText(e.zone or date("%A", e.t))
            eveningHead.info:SetText(date("%a %d.%m.", e.t) .. "  ·  " .. L.LC_N_ITEMS:format(e.n))
        else
            local total = 0
            for _, x in ipairs(evenings()) do total = total + x.n end
            eveningHead.title:SetText(L.LC_ALL_EVENINGS)
            eveningHead.info:SetText(L.LC_N_ITEMS:format(total))
        end
        -- the views with their counts
        local nAll = 0
        for _, x in ipairs(evenings()) do nAll = nAll + x.n end
        local counts = { session = Council.session and #Council.session.items or 0, looted = lootedCount or 0, history = nAll }
        for _, b in ipairs(views.buttons) do
            local name = b.value == "session" and L.LCS_VIEW_SESSION or (b.value == "looted" and L.LCS_VIEW_LOOTED or L.LC_HISTORY)
            b.text:SetText(name .. "  " .. Theme.HexColor("muted", tostring(counts[b.value] or 0)))
        end
    end

    function history.Refresh()
        -- a deleted evening or session disappears from the filter
        local e = currentEvening()
        if filter.evening ~= "all" and filter.evening ~= "last" and not e then
            filter.evening, filter.session = "last", "all"
            e = currentEvening()
        end
        if e and filter.session ~= "all" and not e.byS[filter.session] then filter.session = "all" end
        if not e and filter.session ~= "all" then filter.session = "all" end
        history.where = tradePlan()
        views:Refresh(); scope:Refresh()
        eveningDD:Refresh(); sessionDD:Refresh(); pickDD:Refresh()
        -- what still waits for the trade (the count on "Looted")
        local looted = lootedRows()
        lootedCount = 0
        for _, r in ipairs(looted) do
            if r.state == "waiting" or r.state == "missing" or r.state == "bags" or r.state == "queued" then lootedCount = lootedCount + 1 end
        end
        refreshStats()
        layoutTop()
        if filter.view == "session" then
            local s = Council.session
            if currentPick() == "live" and s then
                local given = 0
                for _, item in ipairs(s.items) do if item.awarded then given = given + 1 end end
                sessionInfo:SetText(L.LCS_SESSION_INFO:format(given, #s.items, Names.Display(s.ml)))
            else
                sessionInfo:SetText("")
            end
            lists.session:SetRows(sessionRows())
        elseif filter.view == "looted" then
            local rows = looted
            local waiting, traded = 0, 0
            for _, r in ipairs(rows) do
                if r.state == "waiting" or r.state == "missing" then waiting = waiting + 1 elseif r.state == "traded" then traded = traded + 1 end
            end
            lootedInfo:SetText(L.LCS_LOOTED_INFO:format(waiting, traded))
            lists.looted:SetRows(rows)
        else
            lists.history:SetRows(historyRows())
        end
    end
    layoutTop()
    tabs.history = history

    -- setup
    local setup = CreateFrame("Frame", nil, holder)
    setup:SetAllPoints()
    local form = UI.Form(setup)
    page.searchHint = L.LC_SEARCH_PAGE
    -- history and setup are both searched; the tab with hits opens
    history.SearchHits = function(q)
        local list = currentList()
        if list == lists.history then list:SetRows(historyRows()) end
        return list:SearchHits(q)
    end
    history.SearchApply = function(q) currentList():ShowFirstHit(q) end
    page.Search = function(text)
        search = text or ""
        if not ns.CouncilPage or not ns.CouncilPage.bar then return end
        return UI.TabSearch(ns.CouncilPage.bar, tabs, search)
    end
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    local function cfg() return Council.Config() end
    -- the shared setup is the same for the whole guild: read-only unless officer or council
    local readOnly = function() return not ns.Admin.CanEditLC() end
    local LOCK = { locked = readOnly, lockTip = L.ADM_LC_ONLY }

    -- shared setup: who changed it last, read-only notice, send again
    local shared = form:Section(L.ADM_LC_SHARED, { wide = true })
    shared:Note(L.ADM_LC_SHARED_HINT, { height = 30 })
    shared:Info(L.ADM_LAST_CHANGE, function() return ns.Admin.ChangedBy(cfg().t, cfg().by, L.ADM_LC_NEVER) end)
    shared:Info(L.ADM_LC_YOU, function()
        return readOnly() and Theme.HexColor("muted", L.ADM_LC_READONLY) or Theme.HexColor("good", L.ADM_LC_EDITABLE)
    end, { col = 2 })
    shared:Buttons({
        { L.ADM_LC_RESEND, function() Council.ShareConfig() end, width = 190, icon = "users", tip = L.ADM_LC_RESEND_TIP },
        { L.PAGE_ADMIN, function() ns.Window.Show("admin") end, width = 150, icon = "shield", tip = L.ADM_OPEN_TIP },
    }, { locked = readOnly, lockTip = L.ADM_LC_ONLY })

    -- shared guild setup first, then what is only for you
    local who = form:Section(L.LC_ROLES, LOCK)
    who:Dropdown(L.LC_COUNCIL_RANK, function()
        local items = {}
        for i = 0, 9 do
            local name = ns.Guild.ranks[i]
            if name then items[#items + 1] = { value = i, text = L.LC_RANK_AND_ABOVE:format(name) } end
        end
        items[#items + 1] = { value = -1, text = L.LC_ONLY_NAMES }
        return items
    end, function() return cfg().minRank end, function(v) cfg().minRank = v; changed() end)
    who:Edit(L.LC_EXTRA_NAMES_SHORT, function() return namesText(cfg()) end,
        function(v) cfg().names = parseNames(v); changed() end, { placeholder = L.LC_NAMES_PLACEHOLDER, tip = L.LC_EXTRA_NAMES })
    who:Edit(L.LC_LOOT_MASTER_SHORT, function() return cfg().lootMaster end,
        function(v) cfg().lootMaster = v or ""; changed() end, { col = 2, placeholder = L.LC_LOOT_MASTER_PLACEHOLDER, tip = L.LC_LOOT_MASTER })
    local _, statusRow = who:Note("", { height = 34, unlocked = true })

    local rules = form:Section(L.LC_RULES, LOCK)
    rules:Dropdown(L.LC_QUALITY, function()
        local items = {}
        for q = 2, 5 do
            local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            local name = _G["ITEM_QUALITY" .. q .. "_DESC"] or tostring(q)
            items[#items + 1] = { value = q, text = (c and ns.QHex(c) or "") .. name .. "|r" }
        end
        return items
    end, function() return cfg().quality end, function(v) cfg().quality = v; changed() end)
    rules:Segment(L.LC_TIMEOUT, {
        { value = 60, text = "60s" }, { value = 90, text = "90s" }, { value = 120, text = "2m" },
        { value = 180, text = "3m" }, { value = 300, text = "5m" },
    }, function() return cfg().timeout end, function(v) cfg().timeout = v; changed() end, { width = 220 })
    rules:Toggle(L.LC_ANNOUNCE_OPT, function() return cfg().announce end, function(v) cfg().announce = v; changed() end, { col = 2 })
    rules:Toggle(L.LC_MULTI_VOTE, function() return cfg().multiVote end, function(v) cfg().multiVote = v; changed() end,
        { col = 2, tip = L.LC_MULTI_VOTE_TIP })
    rules:Toggle(L.LC_SELF_VOTE, function() return cfg().selfVote end, function(v) cfg().selfVote = v; changed() end, { col = 2 })

    rules:Toggle(L.LC_ROLLS, function() return cfg().rolls end, function(v) cfg().rolls = v; changed() end, { tip = L.LC_ROLLS_TIP })
    rules:Toggle(L.LC_WHISPERS, function() return cfg().whispers end, function(v) cfg().whispers = v; changed() end,
        { col = 2, tip = L.LC_WHISPERS_TIP })
    rules:Edit(L.LC_REASONS, function() return table.concat(cfg().reasons or {}, ", ") end, function(v)
        local list = {}
        for part in v:gmatch("[^,;]+") do
            part = part:gsub("^%s+", ""):gsub("%s+$", "")
            if part ~= "" then list[#list + 1] = part end
        end
        cfg().reasons = list
        changed()
    end, { col = 0, width = 360, tip = L.LC_REASONS_TIP })

    local answers = form:Section(L.LC_RESPONSES, LOCK)
    answers:Note(L.LC_RESPONSES_HINT, { unlocked = true })
    for i = 1, 8 do
        local exists = function() return cfg().responses[i] ~= nil end
        local row = CreateFrame("Frame", nil, form.body)
        row.bg = UI.Fill(row, "panel", "BACKGROUND"); row.bg:SetAllPoints()
        row.label = UI.Text(row, 12, "text"); row.label:SetPoint("LEFT", 14, 0); row.label:SetText(L.LC_BUTTON_N:format(i))
        row.edit = UI.EditBox(row, 220, 24)
        row.edit:SetPoint("LEFT", 140, 0)
        row.edit.onCommit = function(self)
            local r = cfg().responses[i]
            local v = self:GetText()
            if r and v ~= "" and v ~= r.t then r.t = v; changed() end
        end
        row.edit.onEnter = row.edit.onCommit
        row.color = UI.ColorSwatch(row, nil, function()
            local r = cfg().responses[i]
            local c = r and r.c or { 1, 1, 1 }
            return c[1], c[2], c[3], 1
        end, function(r, g, b)
            local resp = cfg().responses[i]
            if resp then resp.c = { r, g, b }; changed() end
        end)
        row.color:SetPoint("LEFT", row.edit, "RIGHT", 14, 0)
        row.del = UI.IconButton(row, "x", 24, function()
            Council.RemoveResponse(i)
            setup.Refresh()
        end, true)
        row.del:SetPoint("RIGHT", -12, 0)
        row.del.tip = L.LC_DELETE_BUTTON
        function row:Refresh()
            local r = cfg().responses[i]
            if r then self.edit:SetText(r.t or "") end
            self.color:Refresh()
            -- at least two buttons stay; "pass" cannot be deleted
            self.del:SetShown(r ~= nil and #cfg().responses > 2 and r.k ~= "pass")
        end
        row.control = row
        answers:Custom(row, 36, { col = 0, show = exists })
    end
    answers:Buttons({
        { L.LC_ADD_BUTTON, function() Council.AddResponse(); setup.Refresh() end, width = 170, icon = "sparkles" },
    })

    -- announcing awards
    local ann = form:Section(L.LC_ANNOUNCE_SECTION)
    ann:Segment(L.LC_ANNOUNCE_CHANNEL, { { value = "RAID", text = L.LC_CH_RAID }, { value = "RAID_WARNING", text = L.LC_CH_RW },
        { value = "NONE", text = L.LC_CH_NONE } }, function() return cfg().announce == false and "NONE" or (cfg().announceChannel or "RAID") end,
        function(v) cfg().announce = v ~= "NONE"; cfg().announceChannel = v; changed() end, { col = 0, width = 330, tip = L.LC_ANNOUNCE_CHANNEL_TIP,
            locked = readOnly, lockTip = L.ADM_LC_ONLY })
    ns.Messages.Rows(ann, { "lcAward", "lcRoll" })

    -- only for you (every raider): your answer popup and how items get into the queue
    local mine = form:Section(L.LC_PERSONAL_SECTION)
    mine:Toggle(L.LC_AUTOPASS, function() return ns.Database.Settings().lcAutoPass end,
        function(v) ns.Database.Settings().lcAutoPass = v end, { tip = L.LC_AUTOPASS_TIP })
    local q = ns.CouncilQueue.Options
    mine:Dropdown(L.LC_CLICK_MOD, function()
        local items = {}
        for _, m in ipairs(ns.CouncilQueue.MODS) do items[#items + 1] = { value = m, text = L["LC_MOD_" .. m] } end
        return items
    end, function() return q().clickMod end, function(v) q().clickMod = v end, { tip = L.LC_CLICK_MOD_TIP })
    mine:Toggle(L.LC_AUTO_ADD, function() return q().autoAdd end, function(v) q().autoAdd = v end, { col = 2, tip = L.LC_AUTO_ADD_TIP })
    mine:Toggle(L.LC_BAG_BOE, function() return q().boe end, function(v) q().boe = v end, { tip = L.LC_BAG_BOE_TIP })
    mine:Buttons({ { L.LC_OPEN_QUEUE, function() ns.CouncilWindow.ShowQueue() end } }, { col = 2 })
    -- popup texts: size here (0 = as before), outline / colour in the "⋮"
    local P = function() return ns.CouncilPopup.Options() end
    local PS = function() return ns.CouncilText.Store(P()) end
    local popRedraw = function() ns.CouncilPopup.Refresh() end
    local autoFmt = function(v) return v == 0 and L.QOL_AUTO or tostring(v) end
    mine:Slider(L.LCX_POPUP_ITEM, 0, 40, 1, function() return P().itemSize or 0 end, function(v) P().itemSize = v; popRedraw() end,
        { fmt = autoFmt, more = function(pop) ns.QoLKit.TextOptions(PS, "item", nil, popRedraw, true, { noColor = true })(pop) end,
          moreTitle = L.LCX_POPUP_ITEM })
    mine:Slider(L.LCX_POPUP_TIME, 0, 40, 1, function() return P().timeSize or 0 end, function(v) P().timeSize = v; popRedraw() end,
        { col = 2, fmt = autoFmt, more = function(pop)
            ns.QoLKit.TextOptions(PS, "time", nil, popRedraw, true, { color = { Theme.Color("text") } })(pop)
        end, moreTitle = L.LCX_POPUP_TIME })

    -- loot master options (personal)
    local ml = form:Section(L.LC_ML_SECTION)
    local o = Council.MLOptions
    ml:Note(L.LC_ML_HINT, { col = 0, height = 30 })
    ml:Toggle(L.LCA_OPTION, function() return ns.CouncilAssign.Enabled() end, function(v) o().ownPicker = v end, { tip = L.LCA_OPTION_TIP })
    ml:Buttons({ { L.LCA_TEST_BUTTON, function() ns.CouncilAssign.Test() end, width = 190, icon = "sparkles" } }, { col = 2 })
    ml:Toggle(L.LC_IGNORE_LEGENDARY, function() return o().ignoreLegendary end, function(v) o().ignoreLegendary = v end)
    ml:Toggle(L.LC_IGNORE_BOP, function() return o().ignoreBoP end, function(v) o().ignoreBoP = v end, { col = 2, tip = L.LC_IGNORE_BOP_TIP })
    ml:Toggle(L.LC_IGNORE_BOE, function() return o().ignoreBoE end, function(v) o().ignoreBoE = v end)
    ml:Edit(L.LC_IGNORE_LIST, function() return o().ignore end, function(v) o().ignore = v or "" end,
        { col = 2, width = 220, placeholder = L.LC_IGNORE_LIST_PH, tip = L.LC_IGNORE_LIST_TIP })
    ml:Toggle(L.LC_AUTO_ASSIGN, function() return o().autoAssign end, function(v) o().autoAssign = v end, { col = 0, tip = L.LC_AUTO_ASSIGN_TIP })
    for q = 0, 5 do
        local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        local qname = (c and ns.QHex(c) or "") .. (_G["ITEM_QUALITY" .. q .. "_DESC"] or tostring(q)) .. "|r"
        ml:Edit(L.LC_ASSIGN_QUALITY:format(qname), function() return o().assign[q] or "" end, function(v)
            v = (v or ""):gsub("^%s+", ""):gsub("%s+$", "")
            local lower = v:lower()
            if lower == "ich" or lower == "me" or lower == "mir" then v = "me" end
            o().assign[q] = v
        end, { col = (q % 2 == 0) and 1 or 2, width = 160, placeholder = L.LC_ASSIGN_PH,
            show = function() return o().autoAssign end, tip = L.LC_ASSIGN_TIP })
    end

    -- handing won items over in the trade window
    local ho = form:Section(L.LCT_SECTION)
    local HO = function() return ns.CouncilTrade.Options() end
    ho:Note(L.LCT_HINT, { col = 0, height = 30 })
    ho:Toggle(L.LCT_AUTO_OPT, function() return HO().autoAdd end, function(v) HO().autoAdd = v end, { tip = L.LCT_AUTO_OPT_TIP })
    ho:Toggle(L.LCT_POPUP_OPT, function() return HO().popup end, function(v) HO().popup = v end, { col = 2, tip = L.LCT_POPUP_OPT_TIP })
    ho:Buttons({ { L.LCT_TEST_BUTTON, function() ns.CouncilTrade.Test() end, width = 190, icon = "sparkles" } }, { col = 0 })

    -- companion bar for the loot master
    local cb = form:Section(L.LCB_TITLE)
    local B = function() return ns.CouncilBar.Settings() end
    local relayout = function() ns.CouncilBar.Layout() end
    cb:Note(L.LMB_HINT, { col = 0, height = 30 })
    cb:Toggle(L.LCB_ENABLED, function() return B().enabled end, function(v) B().enabled = v; relayout() end)
    cb:Note(L.LCB_ONLY_ML_NOTE, { col = 2, height = 36 })
    cb:Toggle(L.LCB_DOCK, function() return B().dock end, function(v) B().dock = v; relayout() end, { col = 0, tip = L.LCB_DOCK_TIP })
    cb:Toggle(L.LCB_ONLY_RAID, function() return B().onlyRaid end, function(v) B().onlyRaid = v; relayout() end)
    cb:Slider(L.CD_SCALE, 0.5, 2, 0.05, function() return B().scale end, function(v) B().scale = v; relayout() end,
        { col = 2, fmt = function(v) return ("%d%%"):format(v * 100 + 0.5) end })
    cb:Slider(L.LMB_WIDTH, 200, 420, 2, function() return B().listWidth end, function(v) B().listWidth = v; relayout() end,
        { tip = L.LMB_WIDTH_TIP })
    cb:Slider(L.LMB_ROWS, 3, 15, 1, function() return B().maxRows end, function(v) B().maxRows = v; relayout() end, { col = 2 })
    cb:Slider(OPACITY or L.OPACITY, 0.2, 1, 0.05, function() return B().alpha end, function(v) B().alpha = v; relayout() end,
        { fmt = function(v) return ("%d%%"):format(v * 100 + 0.5) end })
    for i, def in ipairs(ns.CouncilBar.BUTTONS) do
        local label = def.key == "window" and L.LMB_COUNCIL or def.text():gsub(" %(%d+%)", "")
        cb:Toggle(L.LCB_SHOW:format(label), function() return B().buttons[def.key] end,
            function(v) B().buttons[def.key] = v; relayout() end, { col = (i % 2 == 0) and 1 or 2 })
    end
    -- list texts: size here (0 = as before), outline in the "⋮"
    local BS = function() return ns.CouncilText.Store(B()) end
    local sizeFmt = function(v) return v == 0 and L.QOL_AUTO or tostring(v) end
    cb:Slider(L.LCX_LIST_NAME, 0, 40, 1, function() return B().nameSize or 0 end, function(v) B().nameSize = v; relayout() end,
        { fmt = sizeFmt, more = function(pop) ns.QoLKit.TextOptions(BS, "name", nil, relayout, true, { noColor = true })(pop) end,
          moreTitle = L.LCX_LIST_NAME })
    cb:Slider(L.LCX_LIST_STATUS, 0, 40, 1, function() return B().statusSize or 0 end, function(v) B().statusSize = v; relayout() end,
        { col = 2, fmt = sizeFmt, more = function(pop) ns.QoLKit.TextOptions(BS, "status", nil, relayout, true, { noColor = true })(pop) end,
          moreTitle = L.LCX_LIST_STATUS })
    cb:Buttons({ { L.MOVE_ELEMENTS, function() ns.Window.ToggleMovers() end, width = 170, icon = "move" },
        { L.LMB_TEST, function() ns.Test.Bar() end, width = 170, icon = "sparkles" } }, { col = 0 })

    -- trade expiration timers
    local tt = form:Section(L.TT_TITLE)
    local T = function() return ns.TradeTimers.Settings() end
    local function ttRelayout() ns.TradeTimers.Layout() end
    tt:Note(L.TT_HINT, { col = 0, height = 30 })
    tt:Toggle(L.TT_ENABLED, function() return T().enabled end, function(v) T().enabled = v; ttRelayout() end,
        { more = ns.TradeTimers.TitleMore(), moreTitle = L.TT_LOOK_TITLE })
    tt:Toggle(L.TT_ONLY_ML, function() return T().onlyML end, function(v) T().onlyML = v; ttRelayout() end, { tip = L.TT_ONLY_ML_TIP })
    tt:Toggle(L.TT_WARN_OPT, function() return T().warn end, function(v) T().warn = v end, { col = 2 })
    tt:Dropdown(L.TT_MIN_QUALITY, function()
        local list = {}
        for q = 2, 5 do
            local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            list[#list + 1] = { value = q, text = (c and ns.QHex(c) or "") .. (_G["ITEM_QUALITY" .. q .. "_DESC"] or tostring(q)) .. "|r" }
        end
        return list
    end, function() return T().minQuality end, function(v) T().minQuality = v; ns.TradeTimers.Scan() end,
        { more = ns.TradeTimers.NameMore(), moreTitle = L.TT_LOOK_NAMES })
    tt:Slider(L.TT_WIDTH, 160, 420, 2, function() return T().width end, function(v) T().width = v; ttRelayout() end,
        { col = 2, more = ns.TradeTimers.TimeMore(), moreTitle = L.TT_LOOK_TIMES })
    tt:Buttons({ { L.TT_TEST, function() ns.TradeTimers.Test() end, width = 170 },
        { L.MOVE_ELEMENTS, function() ns.Window.ToggleMovers() end, width = 170, icon = "move" } }, { col = 0 })

    function setup.Refresh()
        local members = {}
        for _, key in ns.GroupUnits() do
            if Council.IsCouncilMember(key, cfg()) then members[#members + 1] = Names.Display(key) end
        end
        local me = Council.IsCouncilMember(Names.Me(), cfg())
        statusRow.text:SetText(Theme.HexColor(me and "good" or "muted", me and L.LC_YOU_ARE_COUNCIL or L.LC_YOU_ARE_NOT_COUNCIL) ..
            (#members > 0 and ("\n" .. L.LC_COUNCIL_IN_GROUP .. ": " .. table.concat(members, ", ")) or ""))
        form:Refresh()
    end
    tabs.setup = setup

    local bar = UI.SubTabs(content, { { key = "history", title = L.LCS_TAB_LOOT }, { key = "setup", title = L.SETTINGS_TAB } }, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        tabs[key].Refresh()
    end)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", content, "TOPLEFT", 182, 0)
    bar:Select("history")
    ns.CouncilPage = { ShowSetup = function() bar:Select("setup") end, ShowHistory = function() bar:Select("history") end, bar = bar,
        -- one of the loot views: "session", "looted", "history"
        ShowView = function(view)
            filter.view = view
            if bar.current ~= "history" then bar:Select("history") else history.Refresh() end
        end,
        View = function() return filter.view end, Filter = filter,
        Rows = function()
            if filter.view == "session" then return sessionRows() elseif filter.view == "looted" then return lootedRows() end
            return historyRows()
        end }
    setup.SearchHits = function(q) return form:Filter(q) end
    setup.SearchApply = function(q) form:Filter(q) end
    form.reveal = ns.CouncilPage.ShowSetup
    page.ShowSettings = ns.CouncilPage.ShowSetup
    page.OnShow = function()
        -- only the council (rank, names, loot master) may send the setup to the guild
        toolbar.buttons[4]:SetShown(ns.Admin.CanEditLC())
        toolbar:Fit()
        tabs[bar.current].Refresh()
    end
end, { section = "raid", icon = "gem", module = "council", visible = function() return Council.PageAllowed() end })

-- Who sees the page: everyone by default (1.0.84) – members get the history and
-- the shared setup read-only. Modules › Loot council can hide it for anyone but
-- the guild master, officers and the council (auto pass moves to Modules then).
function Council.PageAllowed()
    if ns.Database.Settings().modules.councilOnlyMembers == false then return true end
    local me = Names.Me()
    return ns.Guild.IsOfficer(me) == true or Council.IsCouncilMember(me) == true
end

-- the roster or the council setup can change who sees it: rebuild the sidebar only then
local lastAllowed
local function recheck()
    local now = Council.PageAllowed()
    if lastAllowed ~= nil and now ~= lastAllowed and ns.Window.BuildNav then ns.Window.BuildNav() end
    lastAllowed = now
end
ns.On("LG_ROSTER", recheck)
ns.On("LG_COUNCIL", recheck)
ns.On("LG_ADMIN", recheck)
ns.On("LG_READY", recheck)

ns.On("LG_ITEMS", function() ns.Window.Refresh("council") end)
-- a new session: the page shows it (when it is open)
ns.On("LG_COUNCIL_START", function()
    filter.view, filter.pick = "session", "live"
    ns.Debounce("lc-page-session", 0.3, function() ns.Window.Refresh("council") end)
end)
ns.On("LG_COUNCIL", function()
    if filter.view ~= "history" then ns.Debounce("lc-page-session", 0.5, function() ns.Window.Refresh("council") end) end
end)
ns.On("LG_TRADE_ITEMS", function()
    if filter.view ~= "history" then ns.Debounce("lc-page-session", 0.5, function() ns.Window.Refresh("council") end) end
end)
