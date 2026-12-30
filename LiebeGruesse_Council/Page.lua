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
        .. ":" .. tostring(last and last.t) .. ":" .. tostring(test) .. ":" .. #test .. ":" .. #extra .. ":" .. (Council.softStamp or 0)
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

-- the raids, newest first: an evening and the instance (two raids in one evening are
-- two cards). { key, evening, place, title, t, last, n }. The key is the one the raid
-- analysis has for the same raid (evening | picture of the raid).
-- A record without a raid of its own (handed out outside, only the continent known)
-- goes to the raid its boss belongs to (known from every other record of that boss), else to
-- the raid of that evening that came last before it (loot is handed out after its raid).
local OUTSIDE = { ["eastern kingdoms"] = true, kalimdor = true, ["östliche königreiche"] = true, azeroth = true }
local raidCache
local function raids()
    local stamp = historyStamp()
    if raidCache and raidCache.stamp == stamp then return raidCache.list, raidCache.of end
    local list, byKey, of, loose, byEvening = {}, {}, {}, {}, {}
    local home = {}      -- boss -> its raid
    local function put(r, evening, place)
        local key = evening .. "|" .. (place and UI.RaidArt(place).key or "?")
        local e = byKey[key]
        if not e then
            e = { key = key, evening = evening, place = place, title = place, t = r.t or 0, last = r.t or 0, n = 0, bosses = {}, times = {} }
            byKey[key] = e
            list[#list + 1] = e
            byEvening[evening] = byEvening[evening] or {}
            table.insert(byEvening[evening], e)
        end
        e.n = e.n + 1
        e.t, e.last = math.min(e.t, r.t or e.t), math.max(e.last, r.t or e.last)
        if r.b then e.bosses[r.b] = true end
        e.times[#e.times + 1] = r.t or 0
        of[r.id] = key
        return e
    end
    for _, r in ipairs(allRecords()) do
        local z = type(r.z) == "string" and r.z ~= "" and r.z or nil
        if z and not OUTSIDE[z:lower()] then
            put(r, eveningKey(r.t), z)
            if r.b then home[r.b] = z end
        else loose[#loose + 1] = r end
    end
    -- (first find the raid of each one: what is added must not change the choice)
    local want = {}
    for i, r in ipairs(loose) do
        local best, bd
        for _, e in ipairs(byEvening[eveningKey(r.t)] or {}) do
            local d = r.b and e.bosses[r.b] and -1 or math.huge
            -- (a raid that began only later: behind all others)
            if d > 0 then
                for _, t in ipairs(e.times) do
                    local gap = (r.t or 0) - t
                    d = math.min(d, gap >= 0 and gap or 86400 - gap)
                end
            end
            if not bd or d < bd then best, bd = e, d end
        end
        want[i] = r.b and home[r.b] or best and best.place or false
    end
    for i, r in ipairs(loose) do put(r, eveningKey(r.t), want[i] or nil) end
    table.sort(list, function(a, b) return a.t > b.t end)
    raidCache = { stamp = stamp, list = list, of = of }
    return list, of
end
Council.Raids = raids
-- the evenings of the History tab, newest first: one raid as it is, several of one evening
-- together: { key = evening, raids = { … in their order }, places, title, t, last, n }
local nightCache
local function nights()
    local list = raids()
    if nightCache and nightCache.from == list then return nightCache.list, nightCache.of end
    local out, byEvening, of = {}, {}, {}
    for i = #list, 1, -1 do
        local e = list[i]
        local x = byEvening[e.evening]
        if not x then x = { raids = {} }; byEvening[e.evening] = x; out[#out + 1] = x end
        x.raids[#x.raids + 1] = e
    end
    for i, x in ipairs(out) do
        if #x.raids == 1 then out[i] = x.raids[1]
        else
            x.key, x.t, x.last, x.n, x.places = x.raids[1].evening, x.raids[1].t, 0, 0, {}
            for _, e in ipairs(x.raids) do
                x.n, x.last = x.n + e.n, math.max(x.last, e.last)
                if e.place then x.places[#x.places + 1] = e.place end
                of[e.key] = x.key
            end
            x.title = #x.places > 0 and UI.RaidNames(x.places) or nil
        end
    end
    table.sort(out, function(a, b) return a.t > b.t end)
    nightCache = { from = list, list = out, of = of }
    return out, of
end
Council.RaidNights = nights
-- how many items the history has of a raid (the raid analysis asks)
function Council.RaidLoot(key)
    for _, e in ipairs((raids())) do if e.key == key then return e.n end end
    return 0
end
-- after edits inside a record (zone, winner …) the next call builds anew
function Council.ForgetEvenings() evCache, raidCache, nightCache = nil, nil, nil end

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
    if ev == "week" then
        if (r.t or 0) < ns.Now() - 7 * 86400 then return false end
    elseif ev ~= "all" and eveningKey(r.t) ~= ev then return false end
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

-- votes as small bars: green for the winner, red for the others, grey seats left ("5 : 1")
local function pip(role)
    local r, g, b = Theme.Color(role)
    return ("|T%s:14:6:0:0:1:1:0:1:0:1:%d:%d:%d|t"):format(Theme.WHITE, math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end
local function votePips(rec)
    local v, o = tonumber(rec.v) or 0, tonumber(rec.vo) or 0
    local n = math.min(8, math.max(v + o, tonumber(rec.vn) or 0))
    if n == 0 then return Theme.HexColor("muted", "–") end
    local out = {}
    for k = 1, n do out[k] = pip(k <= v and "good" or (k <= v + o and "bad" or "borderDim")) end
    return table.concat(out, " ") .. "  " .. Theme.HexColor("muted", rec.vo and ("%d : %d"):format(v, o) or tostring(v))
end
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

-- the trade of an entry: "✓ Traded", "0:12 h left" (red under 15 min), "Kept · Guild bank"
local function tradeState(r, where)
    if r.tr then return Theme.HexColor("good", UI.Glyph("check", "good", 11) .. " " .. L.LCL_TRADED) end
    if not r.to or Names.Same(r.to, r.by or "") then
        local why = type(r.rk) == "string" and r.rk:match("^reason:(.+)$")
        return Theme.HexColor("muted", L.LCL_KEPT .. (why and (" · " .. why) or ""))
    end
    if ns.Now() - (r.t or 0) > 6 * 3600 then return "" end
    local h = where and where[r.id]
    if h then
        local left = h.expires - GetTime()
        return Theme.HexColor(left < 900 and "bad" or "text", L.LCL_LEFT:format(("%d:%02d h"):format(math.floor(left / 3600), math.floor(left % 3600 / 60))))
    end
    if r.testOnly and r.left then
        local left = r.left - (GetTime() - (r.leftAt or GetTime()))
        return Theme.HexColor(left < 900 and "bad" or "text", L.LCL_LEFT:format(("%d:%02d h"):format(math.floor(left / 3600), math.floor(left % 3600 / 60))))
    end
    return Theme.HexColor("muted", "–")
end
Council.TradeState = tradeState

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
        -- labelled; on a narrow window the last ones shrink to their icon (name in the tooltip)
        { text = L.LC_BTN_WINDOW, width = 40, icon = "gem", onClick = function() ns.CouncilWindow.Show() end, tip = L.LC_OPEN_WINDOW },
        { text = L.LC_BTN_PREPARE, width = 40, icon = "package", onClick = function() ns.CouncilWindow.ShowQueue() end, tip = L.LC_PREPARE .. " – " .. L.LC_PREPARE_TIP },
        { text = L.LC_BTN_TEST, width = 40, icon = "sparkles", onClick = function() ns.CouncilPage.ShowTest() end, tip = L.LC_TEST .. " – " .. L.LC_TEST_TIP },
        { text = L.LC_BTN_SHARE, width = 40, icon = "share-2", onClick = function() Council.ShareConfig() end, tip = L.LC_SHARE .. " – " .. L.LC_SHARE_TIP },
        { text = L.LCW2_BTN, width = 40, icon = "link", onClick = function() Council.ExportForWebsite() end, tip = L.LCW2_BTN .. " – " .. L.LCW2_TIP },
    })
    toolbar.right = true
    toolbar:SetPoint("TOPLEFT", content, "TOPLEFT", 330, -9)
    toolbar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), -9)
    toolbar:Fit()
    page.toolbar = toolbar

    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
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
    local scope = UI.Segmented(history, 190, { { value = "last", text = L.LCS_THIS_RAID }, { value = "week", text = L.LCS_WEEK }, { value = "all", text = L.LCS_ALL } },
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
    local shownFn = shownRecords
    local function doExport(f)
        exportFormat = f
        local text, n = Council.HistoryExport(exportFormat, exportDays == -1 and shownFn() or exportDays)
        ns.Share.ShowText(L.LC_EXPORT_TITLE:format(n), L.LC_EXPORT_HINT, text)
    end
    local function exportMenu(fn)
        shownFn = fn or shownRecords
        local range = {}
        for _, it in ipairs(rangeItems()) do
            range[#range + 1] = { text = it.text, checked = exportDays == it.value, func = function() exportDays = it.value end }
        end
        local entries = { { title = L.LC_EXPORT }, { text = L.LCS_EXPORT_RANGE, submenu = range }, { divider = true } }
        for _, f in ipairs(Council.EXPORT_FORMATS) do
            entries[#entries + 1] = { text = L["LC_FMT_" .. f] or f:upper(), checked = f == exportFormat, func = function() doExport(f) end }
        end
        UI.ContextMenu(entries)
    end
    export = UI.Button(history, L.LC_EXPORT, 100, 26, function() exportMenu() end, "scroll-text")
    export.tip = { L.LCS_EXPORT_TIP }
    export:SetPoint("RIGHT", share, "LEFT", -8, 0)

    -- row 2: the numbers of the raid shown
    local BANNER_H = 92
    local KPIS = { { "items", "accent", "package", "LCS_KPI_ITEMS" }, { "main", "warn", "star", "LCS_KPI_MAIN" },
        { "off", "lapis", "shield", "LCL_KPI_OFF" }, { "trade", "bad", "clock", "LCL_KPI_TRADE" } }
    local kpis = {}
    for i, k in ipairs(KPIS) do
        local c = UI.Card(history, 3)
        -- compact: caption on top, the number with its note beside it below
        c:SetHeight(50)
        c.cap = UI.Text(c, 10, k[2], "LEFT", nil, true)
        c.cap:SetPoint("TOPLEFT", c, "TOPLEFT", 14, -8); c.cap:SetPoint("TOPRIGHT", c, "TOPRIGHT", -34, -8)
        c.cap:SetText(ns.Upper(L[k[4]]))
        c.value = UI.Text(c, 18, k[1] == "trade" and "bad" or "text", "LEFT", nil, true)
        c.value:SetPoint("BOTTOMLEFT", 14, 7)
        c.sub = UI.Text(c, 10.5, "textDim", "LEFT")
        c.sub:SetPoint("BOTTOMLEFT", c.value, "BOTTOMRIGHT", 8, 2); c.sub:SetPoint("RIGHT", c, "RIGHT", -10, 0)
        c.sub:SetHeight(13); c.sub:SetWordWrap(false)
        c.bar = UI.Fill(c, k[2], "ARTWORK")
        c.bar:SetWidth(2); c.bar:SetPoint("TOPLEFT", 1, -1); c.bar:SetPoint("BOTTOMLEFT", 1, 1)
        -- the kind as an icon on the right
        c.icon = UI.Icon(c, k[3], 16, k[2])
        c.icon:SetPoint("TOPRIGHT", -12, -8)
        c.icon:SetAlpha(0.5)
        kpis[i] = c
        kpis[k[1]] = c
    end
    page.councilKpis = kpis

    -- the four numbers sit on a strip with the raid's loading screen, its
    -- name and the evening above them: which raid and which night at a glance
    local banner = CreateFrame("Frame", nil, history)
    banner:SetHeight(BANNER_H)
    banner:SetFrameLevel(history:GetFrameLevel() + 1)
    banner.art = banner:CreateTexture(nil, "BACKGROUND")
    banner.art:SetAllPoints()
    banner.shade = banner:CreateTexture(nil, "BORDER")
    banner.shade:SetAllPoints()
    banner.shade:SetTexture(Theme.WHITE)
    banner.shade:SetVertexColor(0, 0, 0)
    banner.shade:SetAlpha(0.45)
    banner.fade = banner:CreateTexture(nil, "BORDER", nil, 1)
    banner.fade:SetPoint("TOPLEFT"); banner.fade:SetPoint("BOTTOMLEFT")
    banner.fade:SetWidth(420)
    banner.fade:SetTexture(Theme.WHITE)
    if banner.fade.SetGradient and CreateColor then
        pcall(banner.fade.SetGradient, banner.fade, "HORIZONTAL", CreateColor(0, 0, 0, 0.55), CreateColor(0, 0, 0, 0))
    else
        banner.fade:SetVertexColor(0, 0, 0); banner.fade:SetAlpha(0.3)
    end
    banner.line = UI.Fill(banner, "borderDim", "ARTWORK")
    UI.Hair(banner.line)
    banner.line:SetPoint("BOTTOMLEFT"); banner.line:SetPoint("BOTTOMRIGHT")
    banner.title = UI.Text(banner, 18, "text", "LEFT", nil, true)
    banner.title:SetPoint("TOPLEFT", 14, -9)
    banner.info = UI.Text(banner, 12, "textDim", "LEFT")
    banner.info:SetPoint("LEFT", banner.title, "RIGHT", 12, -1)
    for _, c in ipairs(kpis) do c:SetFrameLevel(banner:GetFrameLevel() + 2) end
    history.banner = banner
    page.councilBanner = banner
    banner:SetScript("OnSizeChanged", function() if banner.drawn then banner.Draw(banner.zone) end end)
    history:HookScript("OnHide", function() banner:Hide() end)
    -- the picture: a slice from the middle, as wide as the strip
    function banner.Draw(zone)
        local path = zone and Council.LoadScreen(zone, banner.art)
        if path then
            banner.art:SetTexture(path)
            local w, h = banner:GetWidth() or 900, banner:GetHeight() or BANNER_H
            local frac = math.min(1, (4 / 3) / math.max(1, w / h))   -- loading screens are 4:3
            banner.art:SetTexCoord(0, 1, 0.42 - frac / 2, 0.42 + frac / 2)
            banner.shade:SetAlpha(0.45)
        else
            banner.art:SetTexture(ns.media .. "Maps\\thanes")
            banner.art:SetTexCoord(0, 1, 0, 1)
            banner.shade:SetAlpha(0.35)
        end
        banner.zone, banner.path, banner.drawn = zone, path, true
    end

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
    ns.UI.Hair(eveningHead.rule)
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
    -- the evening as a chip in the filter row (opens the same menu as the link)
    local raidChip = CreateFrame("Button", nil, history)
    UI.Round(raidChip, 3)
    UI.Skin(raidChip, "input", "border")
    raidChip:SetHeight(24)
    raidChip.text = UI.Text(raidChip, 11, "text", "LEFT", nil, true)
    raidChip.text:SetPoint("LEFT", 9, 0)
    raidChip.arrow = UI.Icon(raidChip, "chevron-down", 9, "textDim")
    raidChip.arrow:SetPoint("RIGHT", -8, 0)
    raidChip:SetScript("OnClick", function() change:Click() end)
    raidChip:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(Theme.Color("textDim")) end)
    raidChip:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("border")) end)
    page.raidChip = raidChip
    local mlHint = UI.Text(history, 11, "textDim", "RIGHT")
    mlHint:SetText(L.LCS_ML_HINT)

    -- on the right: what is queued next, start the vote, the council tonight
    local SIDE_W = 214
    local side = UI.Card(history, 3)
    side:SetWidth(SIDE_W)
    side.cap = UI.Text(side, 10, "textDim", "LEFT", nil, true)
    side.cap:SetPoint("TOPLEFT", 12, -14)
    side.cap:SetText(ns.Upper(L.LCS_QUEUED_NEXT))
    side.count = UI.Text(side, 10, "textDim", "RIGHT", nil, true)
    side.count:SetPoint("TOPRIGHT", -12, -14)
    side.items = {}
    side.empty = UI.Text(side, 10.5, "muted", "LEFT")
    side.empty:SetWordWrap(true)
    side.empty:SetPoint("TOPLEFT", 12, -34); side.empty:SetPoint("TOPRIGHT", -12, -34)
    side.empty:SetHeight(30); side.empty:SetJustifyV("TOP")
    side.empty:SetText(L.LCS_QUEUE_EMPTY)
    side.start = UI.Button(side, L.LCS_START_VOTE, SIDE_W - 24, 24, function() ns.CouncilWindow.ShowQueue() end)
    UI.AccentButton(side.start)
    side.start.tip = { L.LC_PREPARE_TIP }
    -- (the old "council tonight" card: kept empty and hidden so the layout code stays simple)
    local side2 = UI.Card(history, 3)
    side2:SetWidth(SIDE_W)
    side.card2 = side2
    side.council = UI.Text(side2, 10, "textDim", "LEFT", nil, true)
    side.council:SetPoint("TOPLEFT", 14, -14)
    side.council:SetText(ns.Upper(L.LCS_COUNCIL_TONIGHT))
    side.chips = {}
    -- the addon in the raid: current / older / missing, the names, whisper them
    local side3 = UI.Card(history, 3)
    side3:SetWidth(SIDE_W)
    side.card3 = side3
    side3.cap = UI.Text(side3, 10, "textDim", "LEFT", nil, true)
    side3.cap:SetPoint("TOPLEFT", 14, -14)
    side3.cap:SetText(ns.Upper(L.LCL_ADDON))
    side3.ver = UI.Text(side3, 10, "textDim", "RIGHT", nil, true)
    side3.ver:SetPoint("TOPRIGHT", -14, -14)
    side3.track = UI.Fill(side3, "borderDim", "ARTWORK")
    side3.track:SetHeight(5)
    side3.track:SetPoint("TOPLEFT", 14, -34); side3.track:SetPoint("TOPRIGHT", -14, -34)
    side3.seg = {}
    for k, role in ipairs({ "good", "warn", "bad" }) do
        side3.seg[k] = UI.Fill(side3, role, "OVERLAY")
        side3.seg[k]:SetHeight(5)
    end
    side3.legend = {}
    for k, role in ipairs({ "good", "warn", "bad" }) do
        local t = UI.Text(side3, 10.5, role, k == 1 and "LEFT" or (k == 2 and "CENTER" or "RIGHT"), nil, true)
        local third = (SIDE_W - 28) / 3
        t:SetPoint("TOPLEFT", side3, "TOPLEFT", 14 + (k - 1) * third, -46)
        t:SetSize(third, 13)
        t:SetWordWrap(false)
        side3.legend[k] = t
    end
    side3.names = UI.Text(side3, 10.5, "textDim")
    side3.names:SetPoint("TOPLEFT", 14, -64); side3.names:SetPoint("TOPRIGHT", -14, -64)
    side3.names:SetWordWrap(true); side3.names:SetJustifyH("LEFT"); side3.names:SetJustifyV("TOP")
    side3.whisper = UI.Button(side3, L.LCL_V_WHISPER, SIDE_W - 28, 26, function()
        if ns.CouncilAlerts then ns.CouncilAlerts.Versions(not IsInRaid()) end
    end)
    side.hint = UI.Text(side, 10, "textDim")
    side.hint:Hide()
    local function fillAddon(test)
        local V = ns.CouncilMode and ns.CouncilMode.Versions(test)
        side3.ver:SetText(V and ("v" .. V.newest) or "")
        local total = V and #V.all or 0
        local w = SIDE_W - 28
        local x = 14
        local parts = V and { V.current, #V.older, #V.missing } or { 0, 0, 0 }
        for k = 1, 3 do
            local sw = total > 0 and math.floor(w * parts[k] / total + 0.5) or 0
            side3.seg[k]:ClearAllPoints()
            side3.seg[k]:SetPoint("TOPLEFT", x, -34)
            side3.seg[k]:SetWidth(math.max(1, sw))
            side3.seg[k]:SetShown(sw > 0)
            x = x + sw
        end
        side3.legend[1]:SetText(L.LCL_V_CURRENT:format(parts[1]))
        side3.legend[2]:SetText(L.LCL_V_OLDER:format(parts[2]))
        side3.legend[3]:SetText(L.LCL_V_MISSING:format(parts[3]))
        local names = {}
        for _, r in ipairs(V and V.older or {}) do names[#names + 1] = ns.ColorName(Names.Display(r.name), r.class) .. " " .. Theme.HexColor("textDim", "v" .. r.v) end
        for _, r in ipairs(V and V.missing or {}) do names[#names + 1] = ns.ColorName(Names.Display(r.name), r.class) .. " " .. Theme.HexColor("textDim", L.LCL_NO_ADDON_SHORT) end
        if total == 0 then names = { L.LCL_V_NO_RAID } end
        side3.names:SetText(table.concat(names, Theme.HexColor("muted", " · ")))
        side3.names:SetWidth(SIDE_W - 28)
        local nh = math.ceil(side3.names:GetStringHeight() or 13)
        side3.names:SetHeight(nh)
        local y = -64 - nh - 10
        side3.whisper:ClearAllPoints()
        side3.whisper:SetPoint("TOPLEFT", 14, y)
        side3.whisper:SetShown(#(V and V.older or {}) + #(V and V.missing or {}) > 0)
        if side3.whisper:IsShown() then y = y - 26 end
        side3:SetHeight(-y + 14)
    end
    local function fillSide()
        local pending = Council.pending or {}
        side.count:SetText(#pending > 0 and tostring(#pending) or "")
        local y = -32
        for i = 1, math.min(6, #pending) do
            local it = side.items[i]
            if not it then
                it = CreateFrame("Button", nil, side)
                UI.Round(it, 3, true)
                UI.Skin(it, "row", "row")
                it:SetHeight(40)
                it.icon = UI.ItemIcon(it, 28)
                it.icon:SetPoint("LEFT", 5, 0)
                it.icon:EnableMouse(false)
                it.text = UI.Text(it, 11.5, "text", "LEFT", nil, true)
                it.text:SetPoint("TOPLEFT", it.icon, "TOPRIGHT", 8, -1); it.text:SetWidth(SIDE_W - 24 - 47)
                it.text:SetHeight(14); it.text:SetWordWrap(false)
                it.sub = UI.Text(it, 10, "textDim", "LEFT")
                it.sub:SetPoint("TOPLEFT", it.icon, "TOPRIGHT", 8, -16); it.sub:SetWidth(SIDE_W - 24 - 47)
                it.sub:SetHeight(12); it.sub:SetWordWrap(false)
                it:SetScript("OnEnter", function(self) if self.s then Items.ShowTooltip(self, self.s) end end)
                it:SetScript("OnLeave", function() GameTooltip:Hide() end)
                it:SetScript("OnClick", function() ns.CouncilWindow.ShowQueue() end)
                side.items[i] = it
            end
            it.s = pending[i]
            it.icon:SetItem(pending[i])
            local info = Items.Info(pending[i])
            local q = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
            it.text:SetText(info and ((q and ns.QHex(q) or "") .. info.name .. "|r") or L.LOADING)
            local ty = Council.ItemType(pending[i])
            it.sub:SetText(ty == "token" and (ns.Bis and ns.Bis.Rewards(pending[i]) and L.LCX_QUEST or L.LCX_TOKEN) or (ty == "set" and (Council.ClassNames(pending[i]) or "") or (info and info.level and L.LCX_ILVL:format(info.level) or "")))
            it:ClearAllPoints()
            it:SetPoint("TOPLEFT", 12, y); it:SetPoint("TOPRIGHT", -12, y)
            it:Show()
            y = y - 44
        end
        for i = math.min(6, #pending) + 1, #side.items do side.items[i]:Hide() end
        side.empty:SetShown(#pending == 0)
        if #pending == 0 then y = y - 30 - 8 end
        side.start:ClearAllPoints(); side.start:SetPoint("TOPLEFT", 12, y - 4)
        side:SetHeight(-(y - 4 - 26) + 14)
        -- (no "council tonight" card: the addon card shows who is in the raid)
        side2:Hide()
        fillAddon(Council.TestRunning() or (not IsInRaid() and #(Council.testFakes or {}) > 0))
    end
    page.councilSide = side

    -- the Item Queue tab: the session and what was looted
    local qviews = UI.Segmented(history, 200, { { value = "session", text = L.LCS_VIEW_SESSION }, { value = "looted", text = L.LCS_VIEW_LOOTED } },
        function() return filter.view end, function(v) filter.view = v; history.Refresh() end)
    qviews:SetHeight(24)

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
    -- delete the session picked (its awards for the guild; the live one only once ended)
    local pickDel = UI.IconButton(history, "trash-2", 24, function()
        local pick = currentPick()
        if not pick or pick == "none" then return end
        local live = pick == "live" and Council.session
        local key = live and tostring(live.id) or pick
        local recs = {}
        for _, x in ipairs(allRecords()) do if sessionKey(x) == key and Council.CanDeleteRecord(x) then recs[#recs + 1] = x end end
        if live and not (live.ended or live.test) then ns.Print(L.LCS_DELETE_RUNNING); return end
        if not live and #recs == 0 then ns.Print(L.LC_DELETE_NOT_ALLOWED); return end
        UI.Confirm({ title = L.LCS_DELETE_TITLE, confirmText = L.LCS_DELETE_OK,
            text = L.LCS_DELETE_TEXT:format(#recs),
            onConfirm = function()
                local n = #recs > 0 and Council.RemoveHistory(recs) or 0
                if live then Council.DropSession() end
                filter.pick = nil
                if n > 0 then ns.Print(L.LC_DELETED:format(n)) end
                if Council.ForgetEvenings then Council.ForgetEvenings() end
                history.Refresh()
            end })
    end, true)
    pickDel.tip, pickDel.tipLines = L.LCS_DELETE_TITLE, { L.LCS_DELETE_TIP }
    page.councilPickDel = pickDel   -- (tests)
    pickDel:SetPoint("LEFT", pickDD, "RIGHT", 6, 0)
    local sessionInfo = UI.Text(history, 11, "muted")
    UI.FullTextOnHover(sessionInfo)
    sessionInfo:SetPoint("LEFT", pickDel, "RIGHT", 12, 0)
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
        entries[#entries + 1] = { text = L.LCH_EDIT .. "…", disabled = not can,
            tip = can and L.LCH_EDIT_TIP or L.LC_DELETE_NOT_ALLOWED, func = function() ns.CouncilAlerts.EditAward(r) end }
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
    local K = ns.CouncilKit
    local lootRows = {}
    local function lootRowsSet(r) lootRows = r end
    local lootSel
    lootSel = K.Selection(function() if lists.history then lists.history:Draw() end; if history.UpdateSel then history.UpdateSel() end end)
    -- not handed over yet: a new winner gets it by trade; later only the entry is corrected
    local function maySwap(r) return not r.tr and ns.Now() - (r.t or 0) <= 7 * 86400 end
    lists.history = UI.List(history, {
        sortKey = "t", sortDesc = true, rowHeight = 40,
        columns = {
            { key = "sel", title = "", width = 30, noSort = true, text = function() return "" end },
            { key = "item", title = L.COL_ITEM, flex = true, minWidth = 170, icon = itemIcon, iconSize = 30, iconBorder = qualityColor, wrap = true,
              text = function(row)
                  local r = row.r
                  local where = r.b or r.z or ""
                  if filter.evening == "all" or filter.evening == "week" then where = date("%a %d %b", r.t or 0) .. (where ~= "" and (" · " .. where) or "") end
                  return itemCell(row) .. "\n" .. Theme.HexColor("textDim", where)
              end,
              sort = function(row) return row.r.t or 0 end },
            { key = "to", title = L.LC_WINNER, width = 124, text = function(row) return winnerText(row.r) end,
              sort = function(row) return row.r.to or "" end },
            { key = "r", title = L.LCX_COL_ANSWER, width = 100, pillMin = 64,
              text = function(row) return row.r.r and row.r.r ~= "" and (dot(responseColor(row.r.rk, row.r.r), 7) .. " " .. row.r.r) or Theme.HexColor("muted", "–") end,
              pill = function(row)
                  if not row.r.r or row.r.r == "" then return nil end
                  local c = responseColor(row.r.rk, row.r.r)
                  return c[1], c[2], c[3]
              end,
              sort = function(row) return row.r.r or "" end },
            { key = "v", title = L.LC_VOTES, width = 56, align = "CENTER", optional = 2,
              text = function(row) return (row.r.v or row.r.vn) and tostring(row.r.v or 0) or Theme.HexColor("muted", "–") end,
              sort = function(row) return row.r.v or 0 end },
            { key = "trade", title = L.LCS_COL_TRADE, width = 110, optional = 1, text = function(row) return tradeState(row.r, history.where) end,
              sort = function(row) return row.r.tr and 2 or 1 end },
            { key = "swap", title = "", width = 26, align = "CENTER", noSort = true,
              text = function(row)
                  if not Council.CanDeleteRecord(row.r) then return "" end
                  return UI.Glyph(maySwap(row.r) and "arrow-left-right" or "pencil", "textDim", 12)
              end,
              onClick = function(row)
                  if not Council.CanDeleteRecord(row.r) then return end
                  if not maySwap(row.r) then ns.CouncilAlerts.EditAward(row.r) return end
                  K.WinnerMenu({ row.r }, function() history.Refresh() end)
              end,
              tip = function(row)
                  if not Council.CanDeleteRecord(row.r) then return end
                  if not maySwap(row.r) then return L.LCH_EDIT, { L.LCH_EDIT_TIP } end
                  return L.LCH_CHANGE_WINNER, { L.LCL_SWAP_TIP }
              end },
            { key = "bin", title = "", width = 28, align = "CENTER", noSort = true,
              text = function(row)
                  if not Council.CanDeleteRecord(row.r) then return "" end
                  return UI.Glyph("trash-2", K.Armed("loot:" .. row.key) and "bad" or "muted", 12)
              end,
              onClick = function(row)
                  if not Council.CanDeleteRecord(row.r) then return end
                  if K.Arm("loot:" .. row.key, function() lists.history:Draw() end) then Council.DeleteSoon({ row.r }) else lists.history:Draw() end
              end,
              tip = function(row) return K.Armed("loot:" .. row.key) and L.LCH_BIN_AGAIN or L.LCH_BIN_TIP end },
        },
        decorate = K.CheckDecorate(lootSel, function() return lootRows end),
        rowMark = function(row) if lootSel:Has(row.key) then return "accent", 0.1 end end,
        onEnter = function(frame, row) Items.ShowTooltip(frame, row.r.i) end,
        onClick = function(row, button) if button == "RightButton" then deleteMenu(row) end end,
    })
    lists.history:SetEmptyText(L.LC_HISTORY_EMPTY)
    -- the ticked entries: mark traded, change winner, delete
    local lootBar = K.SelectionBar(history)
    lootBar.onAll = function() lootSel:All(lootRows, false) end
    lootBar.onClose = function() lootSel:Clear() end
    function history.UpdateSel()
        local n = lootSel:Count()
        local show = n > 0 and filter.view == "history"
        local was = lootBar:IsShown()
        lootBar:SetShown(show)
        if show then
            local recs = lootSel:Records(lootRows)
            lootBar.count:SetText(L.LCH_N_SELECTED:format(#recs))
            lootBar.note:SetText("")
            local hot = K.Armed("loot-sel")
            local buttons = {}
            if ns.CouncilTrade then
                buttons[#buttons + 1] = { text = L.LCL_MARK_TRADED, icon = "check", onClick = function()
                    ns.CouncilTrade.SetTraded(recs, true); lootSel:Clear(); history.Refresh()
                end }
            end
            buttons[#buttons + 1] = { text = L.LCH_CHANGE_WINNER, icon = "arrow-left-right", onClick = function()
                K.WinnerMenu(recs, function() lootSel:Clear(); history.Refresh() end)
            end }
            buttons[#buttons + 1] = { text = hot and L.LCH_CLICK_AGAIN:format(#recs) or L.LCH_DELETE_N:format(#recs), icon = "trash-2", danger = true, armed = hot,
                onClick = function()
                    if K.Arm("loot-sel", history.UpdateSel) then Council.DeleteSoon(recs); lootSel:Clear() else history.UpdateSel() end
                end }
            lootBar:SetButtons(buttons)
        else
            K.Disarm("loot-sel")
        end
        if was ~= show and layoutTop then layoutTop() end
    end
    -- the line under the table, and the undo
    local lootHint = CreateFrame("Frame", nil, history)
    lootHint:SetHeight(36)
    lootHint.icon = UI.Icon(lootHint, "trash-2", 11, "muted")
    lootHint.icon:SetPoint("LEFT", 14, 0)
    lootHint.text = UI.Text(lootHint, 10.5, "textDim")
    lootHint.text:SetPoint("LEFT", lootHint.icon, "RIGHT", 10, 0); lootHint.text:SetPoint("RIGHT", -12, 0)
    lootHint.text:SetWordWrap(true); lootHint.text:SetJustifyH("LEFT")
    lootHint.text:SetText(L.LCL_HINT)
    lootHint.rule = UI.Fill(lootHint, "borderDim", "ARTWORK")
    ns.UI.Hair(lootHint.rule)
    lootHint.rule:SetPoint("TOPLEFT"); lootHint.rule:SetPoint("TOPRIGHT")
    local lootUndo = K.UndoBar(history)
    history.lootBar, history.lootHint, history.lootUndo, history.lootSel = lootBar, lootHint, lootUndo, lootSel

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
        -- (the views live in the tabs now: Loot = history, Item Queue = session / looted;
        -- the three-way switch stays for its counts, hidden)
        views:Hide()
        eveningHead:Hide()
        qviews:SetShown(not hist)
        -- (search, export and share live in the History tab now)
        share:Hide(); export:Hide(); searchBox:Hide()
        scope:SetShown(hist); raidChip:SetShown(hist)
        for _, c in ipairs(kpis) do c:SetShown(hist) end
        history.banner:SetShown(hist)
        side:SetShown(hist); side.card2:SetShown(false); side.card3:SetShown(hist)
        history.lootHint:SetShown(hist); history.lootUndo:Update()
        if not hist then history.lootUndo:Hide() end
        if not hist then history.lootBar:Hide() end
        scope:ClearAllPoints(); raidChip:ClearAllPoints(); searchBox:ClearAllPoints(); share:ClearAllPoints()
        mlHint:ClearAllPoints(); sessionDD:ClearAllPoints(); qviews:ClearAllPoints()
        local listTop, listRight, listBottom = -36, 0, 0
        if hist then
            scope:SetPoint("TOPLEFT", 0, 0)
            scope:SetHeight(26)
            raidChip:SetPoint("LEFT", scope, "RIGHT", 10, 0)
            raidChip:SetHeight(26)
            raidChip:SetWidth(math.max(170, math.min(240, (raidChip.text:GetStringWidth() or 80) + 40)))
            local e = currentEvening()
            sessionDD:SetShown(e ~= nil and #e.sessions > 1)
            if sessionDD:IsShown() then sessionDD:SetPoint("LEFT", raidChip, "RIGHT", 8, 0) end
            local used = 190 + 10 + raidChip:GetWidth() + (sessionDD:IsShown() and 178 or 0) + 20
            mlHint:SetShown(Council.IsMasterLooter and Council.IsMasterLooter() and w - used > 160 or false)
            mlHint:SetPoint("TOPRIGHT", 0, -6)
            mlHint:SetWidth(math.max(10, w - used))
            -- the numbers: four tiles on the raid strip
            local gap = 10
            local tw = (w - 28 - 3 * gap) / 4
            history.banner:ClearAllPoints()
            history.banner:SetPoint("TOPLEFT", 0, -38); history.banner:SetPoint("TOPRIGHT", 0, -38)
            for k, c in ipairs(kpis) do
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", history.banner, "TOPLEFT", 14 + (k - 1) * (tw + gap), -32)
                c:SetWidth(tw)
            end
            listTop = -38 - BANNER_H - 10
            side:ClearAllPoints(); side:SetPoint("TOPRIGHT", 0, listTop)
            side.card2:ClearAllPoints(); side.card2:SetPoint("TOPRIGHT", side, "BOTTOMRIGHT", 0, -10)
            side.card3:ClearAllPoints()
            side.card3:SetPoint("TOPRIGHT", side.card2:IsShown() and side.card2 or side, "BOTTOMRIGHT", 0, -10)
            listRight = -(SIDE_W + 10)
            if history.lootBar:IsShown() then
                history.lootBar:ClearAllPoints()
                history.lootBar:SetPoint("TOPLEFT", 0, listTop); history.lootBar:SetPoint("TOPRIGHT", listRight, listTop)
                listTop = listTop - 40 - 8
            end
            listBottom = 38
            history.lootHint:ClearAllPoints()
            history.lootHint:SetPoint("BOTTOMLEFT", 0, 0); history.lootHint:SetPoint("BOTTOMRIGHT", listRight, 0)
            history.lootUndo:ClearAllPoints()
            history.lootUndo:SetPoint("BOTTOMLEFT", 0, 0); history.lootUndo:SetPoint("BOTTOMRIGHT", listRight, 0)
            history.lootUndo:SetFrameLevel(history.lootHint:GetFrameLevel() + 5)
        else
            sessionDD:Hide(); mlHint:Hide()
            qviews:SetPoint("TOPLEFT", 0, 0)
        end
        pickDD:SetShown(sess); pickDel:SetShown(sess and currentPick() ~= nil); sessionInfo:SetShown(sess and w >= 760); openWindow:SetShown(sess and Council.session ~= nil)
        lootedInfo:SetShown(loot)
        pickDD:ClearAllPoints(); lootedInfo:ClearAllPoints(); openWindow:ClearAllPoints()
        if sess then
            pickDD:SetPoint("LEFT", qviews, "RIGHT", 10, 0)
            pickDD:SetWidth(math.min(330, math.max(180, w - 200 - 170 - 30)))
            openWindow:SetPoint("TOPRIGHT", 0, 0)
            sessionInfo:SetPoint("RIGHT", openWindow, "LEFT", -12, 0)
        elseif loot then
            lootedInfo:SetPoint("LEFT", qviews, "RIGHT", 12, 0)
            lootedInfo:SetPoint("RIGHT", history, "TOPRIGHT", -2, -12)
        end
        for key, list in pairs(lists) do
            list:SetShown(key == v)
            list:ClearAllPoints()
            list:SetPoint("TOPLEFT", 0, listTop)
            list:SetPoint("BOTTOMRIGHT", listRight, key == "history" and listBottom or 0)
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
        local votes, awarded, bank = 1, 0, 0
        local players = {}
        local waiting, first = 0, nil
        local where = history.where or {}
        for _, r in ipairs(allRecords()) do
            if inFilter(r) then
                n = n + 1
                local k = kind(r)
                if k == "main" then main = main + 1; if r.to then players[r.to] = true end
                elseif k == "off" then off = off + 1 else other = other + 1 end
                if type(r.rk) == "string" and r.rk:lower():find("bank") then bank = bank + 1 end
                if r.to and not Names.Same(r.to, r.by or "") then awarded = awarded + 1 end
                votes = math.max(votes, r.v or 0)
                if not r.tr and r.to and not Names.Same(r.to, r.by or "") and ns.Now() - (r.t or 0) < 6 * 3600 then
                    local h = where[r.id]
                    local left = h and (h.expires - GetTime()) or (r.testOnly and r.left) or nil
                    if left then
                        waiting = waiting + 1
                        if not first or left < first then first = left end
                    end
                end
            end
        end
        local np = 0
        for _ in pairs(players) do np = np + 1 end
        history.maxVotes = votes
        kpis.items.value:SetText(tostring(n + #(Council.pending or {})))
        kpis.items.sub:SetText(L.LCL_SUB_ITEMS:format(awarded, #(Council.pending or {})))
        kpis.main.value:SetText(tostring(main))
        kpis.main.sub:SetText((np == 1 and L.LCL_SUB_PLAYER or L.LCL_SUB_PLAYERS):format(np))
        kpis.off.value:SetText(tostring(off + other))
        kpis.off.sub:SetText(L.LCL_SUB_BANK:format(bank))
        kpis.trade.value:SetText(tostring(waiting))
        kpis.trade.sub:SetText(first and L.LCL_SUB_FIRST:format(math.max(1, math.ceil(first / 60))) or L.LCL_SUB_NONE)
        kpis.trade.value:SetTextColor(Theme.Color(waiting > 0 and "bad" or "text"))
        -- the heading: zone, date and items of the evening (or every evening)
        local e = currentEvening()
        if e then
            eveningHead.title:SetText(e.zone or date("%A", e.t))
            eveningHead.info:SetText(date("%a %d.%m.", e.t) .. "  ·  " .. L.LC_N_ITEMS:format(e.n))
            history.banner.title:SetText(e.zone or date("%A", e.t))
            history.banner.info:SetText(date("%A, %d.%m.%Y", e.t) .. "  ·  " .. L.LC_N_ITEMS:format(e.n))
            history.banner.Draw(e.zone)
        else
            local total = 0
            for _, x in ipairs(evenings()) do total = total + x.n end
            eveningHead.title:SetText(L.LC_ALL_EVENINGS)
            eveningHead.info:SetText(L.LC_N_ITEMS:format(total))
            history.banner.title:SetText(filter.evening == "week" and L.LCS_LAST_7 or L.LC_ALL_EVENINGS)
            history.banner.info:SetText(L.LC_N_ITEMS:format(total))
            history.banner.Draw(nil)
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
        if filter.evening ~= "all" and filter.evening ~= "last" and filter.evening ~= "week" and not e then
            filter.evening, filter.session = "last", "all"
            e = currentEvening()
        end
        if e and filter.session ~= "all" and not e.byS[filter.session] then filter.session = "all" end
        if not e and filter.session ~= "all" then filter.session = "all" end
        history.where = tradePlan()
        views:Refresh(); scope:Refresh(); qviews:Refresh()
        raidChip.text:SetText(e and (e.zone or date("%a %d.%m.", e.t)) or (filter.evening == "week" and L.LCS_LAST_7 or L.LC_ALL_EVENINGS))
        fillSide()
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
            local rows = historyRows()
            -- the newest raid evening: the loot of tonight
            lists.history:SetRows(rows)
            lootRowsSet(lists.history.rows)
            history.UpdateSel()
        end
    end
    layoutTop()
    tabs.history = history

    -- History: every evening, filters, the player's card, clean up
    local archive = ns.CouncilTabs.History(holder, {
        evenings = evenings, raids = raids, nights = nights, allRecords = allRecords, eveningKey = eveningKey, matches = matches,
        qualityColor = qualityColor, winnerText = winnerText, responseColor = responseColor,
        recordMenu = deleteMenu, kind = kind, exportMenu = exportMenu,
    })
    archive:Hide()
    tabs.archive = archive
    -- Test: sessions with test data, every window, never into the history
    local testTab = ns.CouncilTabs.Test(holder)
    testTab:Hide()
    tabs.test = testTab
    -- Sync: what is shared, and one click to send, fetch or copy it
    local syncTab = ns.CouncilTabs.Sync(holder)
    syncTab:Hide()
    tabs.sync = syncTab
    -- BiS & Prio: the lists from the website, prio per item, suggestions
    -- (built when it is opened for the first time: the page opens faster)
    local function buildBis()
        if tabs.bis then return end
        tabs.bis = ns.CouncilTabs.Bis(holder)
        tabs.bis:Hide()
    end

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


    local function word(on) return on and L.LCS2_ON or L.LCS2_OFF end
    local S = function() return ns.Database.Settings() end

    -- 1 the council: who votes, who is loot master
    local who = form:Section(L.LCS2_COUNCIL, { locked = readOnly, lockTip = L.ADM_LC_ONLY, open = true })
    who:Dropdown(L.LC_COUNCIL_RANK, function()
        local items = {}
        if Council.CouncilRank() then items[1] = { value = "lc", text = L.LC_RANK_AND_GM:format(Council.CouncilRank()) } end
        for i = 0, 9 do
            local name = ns.Guild.ranks[i]
            if name then items[#items + 1] = { value = i, text = L.LC_RANK_AND_ABOVE:format(name) } end
        end
        items[#items + 1] = { value = -1, text = L.LC_ONLY_NAMES }
        return items
    end, function() return Council.RankMode(cfg()) == "lc" and "lc" or cfg().minRank end, function(v)
        if v == "lc" then cfg().council = nil else cfg().council, cfg().minRank = "rank", v end
        changed()
    end)
    who:Edit(L.LC_EXTRA_NAMES_SHORT, function() return namesText(cfg()) end,
        function(v) cfg().names = parseNames(v); changed() end, { placeholder = L.LC_NAMES_PLACEHOLDER, tip = L.LC_EXTRA_NAMES })
    who:Edit(L.LC_LOOT_MASTER_SHORT, function() return cfg().lootMaster end,
        function(v) cfg().lootMaster = v or ""; changed() end, { placeholder = L.LC_LOOT_MASTER_PLACEHOLDER, tip = L.LC_LOOT_MASTER })
    local _, statusRow = who:Note("", { height = 34, unlocked = true })

    -- 2 the answer buttons, per item type
    local answers = form:Section(L.LCS2_ANSWERS, { locked = readOnly, lockTip = L.ADM_LC_ONLY, open = true, summary = function()
        local names = {}
        for _, r in ipairs(cfg().responses or {}) do names[#names + 1] = r.t end
        return table.concat(names, " · ")
    end })
    local editType = "gear"
    local function shown() return (Council.SetFor(cfg(), editType)) end
    local function own() return editType == "gear" or select(2, Council.SetFor(cfg(), editType)) end
    local typeRow = CreateFrame("Frame", nil, form.body)
    typeRow.seg = UI.Segmented(typeRow, 290, {
        { value = "gear", text = L.LCS2_T_GEAR }, { value = "token", text = L.LCS2_T_TOKEN },
        { value = "weapon", text = L.LCS2_T_WEAPON }, { value = "set", text = L.LCS2_T_SET },
    }, function() return editType end, function(v) editType = v; setup.Refresh() end)
    typeRow.seg:SetPoint("LEFT", 14, 0)
    typeRow.add = UI.Button(typeRow, UI.Glyph("plus", "text", 11) .. " " .. L.LCS2_ADD, 96, 24, function()
        Council.AddResponse(editType); setup.Refresh()
    end)
    typeRow.add:SetPoint("RIGHT", -14, 0)
    function typeRow:Refresh()
        self.seg:Refresh()
        self.add:SetShown(#shown() < 8)
    end
    answers:Custom(typeRow, 40, { col = 0 })
    -- (Custom leaves the row without a control: refreshed with the form all the same)
    typeRow.control = typeRow
    answers:Note(L.LCS2_SHARED_SET, { col = 0, height = 22, unlocked = true, show = function() return not own() end })
    for i = 1, 8 do
        local exists = function() return shown()[i] ~= nil end
        local row = CreateFrame("Frame", nil, form.body)
        row.bg = UI.Fill(row, "panel", "BACKGROUND"); row.bg:SetAllPoints()
        row.swatch = UI.ColorSwatch(row, nil, function()
            local r = shown()[i]
            local c = r and r.c or { 1, 1, 1 }
            return c[1], c[2], c[3], 1
        end, function(r, g, b)
            local resp = Council.EditSet(editType, true)[i]
            if resp then resp.c = { r, g, b }; changed() end
        end)
        row.swatch:SetPoint("LEFT", 14, 0)
        row.edit = UI.EditBox(row, 200, 24)
        row.edit:SetPoint("LEFT", row.swatch, "RIGHT", 10, 0)
        row.edit.onCommit = function(self)
            local r = Council.EditSet(editType, true)[i]
            local v = self:GetText()
            if r and v ~= "" and v ~= r.t then r.t = v; changed() end
        end
        row.edit.onEnter = row.edit.onCommit
        -- NOTE: this answer asks for a note first (click to switch)
        row.note = CreateFrame("Button", nil, row, "BackdropTemplate")
        UI.Round(row.note, 3, true)
        UI.Skin(row.note, "row", "borderDim")
        row.note:SetSize(54, 20)
        row.note:SetPoint("LEFT", row.edit, "RIGHT", 10, 0)
        row.note.text = UI.Text(row.note, 9.5, "muted", "CENTER", nil, true)
        row.note.text:SetPoint("CENTER")
        row.note.text:SetText(ns.Upper(L.LCS2_NOTE))
        row.note:SetScript("OnClick", function()
            local r = shown()[i]
            if r and not readOnly() then Council.SetNoteNeeded(i, editType, not r.note); setup.Refresh() end
        end)
        row.note:SetScript("OnEnter", function(self) UI.Tooltip(self, L.LCS2_NOTE_NEEDED, { L.LCS2_NOTE_TIP }) end)
        row.note:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.del = UI.IconButton(row, "x", 24, function()
            Council.RemoveResponse(i, editType)
            setup.Refresh()
        end, true)
        row.del:SetPoint("RIGHT", -12, 0)
        row.del.tip = L.LC_DELETE_BUTTON
        function row:Refresh()
            local r = shown()[i]
            if r then self.edit:SetText(r.t or "") end
            self.swatch:Refresh()
            local on = r and r.note
            self.note.text:SetTextColor(Theme.Color(on and "warn" or "muted"))
            if on then self.note:SetBackdropBorderColor(Theme.Color("warn")) else local c = { Theme.Color("borderDim") }; self.note:SetBackdropBorderColor(c[1], c[2], c[3], 1) end
            self.note:SetShown(r ~= nil and r.k ~= "pass")
            -- at least two buttons stay; "pass" cannot be deleted
            self.del:SetShown(r ~= nil and #shown() > 2 and r.k ~= "pass")
        end
        answers:Custom(row, 34, { col = 0, show = exists })
        row.control = row
    end
    answers:Dropdown(L.LCS2_NOTE_NEEDED, function()
        local items = { { value = 0, text = L.LCS2_NO_NOTE } }
        for k, r in ipairs(shown()) do
            if r.k ~= "pass" then items[#items + 1] = { value = k, text = ns.Hex(r.c[1], r.c[2], r.c[3], r.t) } end
        end
        return items
    end, function()
        for k, r in ipairs(shown()) do if r.note then return k end end
        return 0
    end, function(v)
        for k, r in ipairs(shown()) do
            if (k == v) ~= (r.note == true) then Council.SetNoteNeeded(k, editType, k == v) end
        end
        setup.Refresh()
    end, { col = 0, tip = L.LCS2_NOTE_TIP })
    -- a card in one of the two columns (Custom makes a card wide)
    answers.wide = nil
    answers:Buttons({ { L.LCS2_USE_GEAR, function() Council.DropSet(editType); setup.Refresh() end, width = 220, icon = "rotate-ccw" } },
        { col = 0, show = function() return editType ~= "gear" and own() end })

    -- 3 voting
    local vote = form:Section(L.LCS2_VOTING, { locked = readOnly, lockTip = L.ADM_LC_ONLY, collapsed = true, summary = function()
        local c = cfg()
        return table.concat({ c.hideVotes and L.LCS2_SUM_HIDDEN or L.LCS2_SUM_OPEN, c.multiVote and L.LCS2_SUM_MULTI or L.LCS2_SUM_ONE,
            c.selfVote and L.LCS2_SUM_SELF or L.LCS2_SUM_NOSELF }, " · ")
    end })
    vote:Toggle(L.LCS2_HIDE_VOTES, function() return cfg().hideVotes end, function(v) cfg().hideVotes = v; changed() end, { tip = L.LCS2_HIDE_VOTES_TIP })
    vote:Toggle(L.LC_MULTI_VOTE, function() return cfg().multiVote end, function(v) cfg().multiVote = v; changed() end, { tip = L.LC_MULTI_VOTE_TIP })
    vote:Toggle(L.LC_SELF_VOTE, function() return cfg().selfVote end, function(v) cfg().selfVote = v; changed() end)
    vote:Toggle(L.LC_ROLLS, function() return cfg().rolls end, function(v) cfg().rolls = v; changed() end, { tip = L.LC_ROLLS_TIP })
    vote:Edit(L.LC_REASONS, function() return table.concat(cfg().reasons or {}, ", ") end, function(v)
        local list = {}
        for part in v:gmatch("[^,;]+") do
            part = part:gsub("^%s+", ""):gsub("%s+$", "")
            if part ~= "" then list[#list + 1] = part end
        end
        cfg().reasons = list
        changed()
    end, { col = 0, width = 300, tip = L.LC_REASONS_TIP })

    -- 4 the session
    local sess = form:Section(L.LCS2_SESSION, { locked = readOnly, lockTip = L.ADM_LC_ONLY, collapsed = true, summary = function()
        local c = cfg()
        local t = c.timeout or 120
        return table.concat({ L.LCS2_SUM_TIME:format(t >= 120 and ((t / 60) .. " min") or (t .. " s")), L.LCS2_SUM_ORDER,
            c.jumpNext and L.LCS2_SUM_JUMP or nil }, " · ")
    end })
    sess:Dropdown(L.LC_QUALITY, function()
        local items = {}
        for q = 2, 5 do
            local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            local name = _G["ITEM_QUALITY" .. q .. "_DESC"] or tostring(q)
            items[#items + 1] = { value = q, text = (c and ns.QHex(c) or "") .. name .. "|r" }
        end
        return items
    end, function() return cfg().quality end, function(v) cfg().quality = v; changed() end)
    sess:Segment(L.LC_TIMEOUT, {
        { value = 60, text = "60s" }, { value = 90, text = "90s" }, { value = 120, text = "2m" },
        { value = 180, text = "3m" }, { value = 300, text = "5m" },
    }, function() return cfg().timeout end, function(v) cfg().timeout = v; changed() end, { width = 220 })
    sess:Toggle(L.LC_AUTO_SESSION, function() return cfg().autoSession ~= false end, function(v) cfg().autoSession = v; changed() end, { tip = L.LC_AUTO_SESSION_TIP })
    sess:Toggle(L.LCS2_JUMP, function() return cfg().jumpNext end, function(v) cfg().jumpNext = v; changed() end, { tip = L.LCS2_JUMP_TIP })
    sess:Toggle(L.LC_WHISPERS, function() return cfg().whispers end, function(v) cfg().whispers = v; changed() end, { tip = L.LC_WHISPERS_TIP })
    sess:Toggle(L.LC_ANNOUNCE_OPT, function() return cfg().announce end, function(v) cfg().announce = v; changed() end)

    -- 5 raiders: the answer popup (only for you)
    local mine = form:Section(L.LCS2_RAIDERS, { collapsed = true, summary = function()
        local st = S()
        return table.concat({ st.lcHideUnusable ~= false and L.LCS2_SUM_HIDE or L.LCS2_SUM_SHOWALL, L.LCS2_SUM_LEAVE,
            L.LCS2_SUM_SOUND:format(word(st.lcSound ~= false)) }, " · ")
    end })
    mine:Toggle(L.LCS2_HIDE_UNUSABLE, function() return S().lcHideUnusable ~= false end, function(v) S().lcHideUnusable = v end, { tip = L.LCS2_HIDE_UNUSABLE_TIP })
    mine:Toggle(L.LC_AUTOPASS, function() return S().lcAutoPass end, function(v) S().lcAutoPass = v end, { tip = L.LC_AUTOPASS_TIP })
    mine:Toggle(L.BIS_SUGG_OPT, function() return S().lcSuggest ~= false end, function(v)
        S().lcSuggest = v
        if ns.CouncilWindow then ns.CouncilWindow.Refresh() end
    end, { tip = L.BIS_SUGG_OPT_TIP })
    mine:Toggle(L.LCS2_SOUND, function() return S().lcSound ~= false end, function(v) S().lcSound = v end)
    mine:Toggle(L.LCI_OPT, function() return S().lcItemTip ~= false end, function(v) S().lcItemTip = v end, { tip = L.LCI_OPT_TIP })
    local q = ns.CouncilQueue.Options
    mine:Dropdown(L.LC_CLICK_MOD, function()
        local items = {}
        for _, m in ipairs(ns.CouncilQueue.MODS) do items[#items + 1] = { value = m, text = L["LC_MOD_" .. m] } end
        return items
    end, function() return q().clickMod end, function(v) q().clickMod = v end, { tip = L.LC_CLICK_MOD_TIP })
    mine:Toggle(L.LC_AUTO_ADD, function() return q().autoAdd end, function(v) q().autoAdd = v end, { tip = L.LC_AUTO_ADD_TIP })
    mine:Toggle(L.LC_BAG_BOE, function() return q().boe end, function(v) q().boe = v end, { tip = L.LC_BAG_BOE_TIP })
    -- popup texts: size here (0 = as before), outline / colour in the "⋮"
    local P = function() return ns.CouncilPopup.Options() end
    local PS = function() return ns.CouncilText.Store(P()) end
    local popRedraw = function() ns.CouncilPopup.Refresh() end
    local autoFmt = function(v) return v == 0 and L.QOL_AUTO or tostring(v) end
    mine:Slider(L.LCX_POPUP_ITEM, 0, 40, 1, function() return P().itemSize or 0 end, function(v) P().itemSize = v; popRedraw() end,
        { fmt = autoFmt, more = function(pop) ns.QoLKit.TextOptions(PS, "item", nil, popRedraw, true, { noColor = true })(pop) end,
          moreTitle = L.LCX_POPUP_ITEM })
    mine:Slider(L.LCX_POPUP_TIME, 0, 40, 1, function() return P().timeSize or 0 end, function(v) P().timeSize = v; popRedraw() end,
        { fmt = autoFmt, more = function(pop)
            ns.QoLKit.TextOptions(PS, "time", nil, popRedraw, true, { color = { Theme.Color("text") } })(pop)
        end, moreTitle = L.LCX_POPUP_TIME })
    mine:Buttons({ { L.LC_OPEN_QUEUE, function() ns.CouncilWindow.ShowQueue() end } }, { col = 0 })

    -- 7 reminders: trade time
    local rem = form:Section(L.LCS2_REMIND, { collapsed = true, summary = function()
        local m = cfg().remind or 0
        return table.concat({ m > 0 and L.LCS2_SUM_WARN:format(m) or L.LCS2_SUM_NOWARN, S().lcWinnerPopup ~= false and L.LCS2_SUM_WINNER or nil }, " · ")
    end })
    rem:Segment(L.LCS2_REMIND_AT, { { value = 0, text = L.LCS2_OFF }, { value = 10, text = "10m" }, { value = 20, text = "20m" }, { value = 30, text = "30m" } },
        function() return cfg().remind or 0 end, function(v) cfg().remind = v; changed() end,
        { width = 220, tip = L.LCS2_REMIND_TIP, locked = readOnly, lockTip = L.ADM_LC_ONLY })
    rem:Toggle(L.LCS2_WINNER_POPUP, function() return S().lcWinnerPopup ~= false end, function(v) S().lcWinnerPopup = v end, { tip = L.LCS2_WINNER_POPUP_TIP })

    -- 8 notes and versions
    local nv = form:Section(L.LCS2_NOTES, { locked = readOnly, lockTip = L.ADM_LC_ONLY, collapsed = true, summary = function()
        return table.concat({ L.LCS2_SUM_NOTES:format(word(cfg().notes)), cfg().versionCheck and L.LCS2_SUM_VERSIONS or L.LCS2_SUM_NOVERSIONS }, " · ")
    end })
    nv:Toggle(L.LCS2_NOTES_OPT, function() return cfg().notes end, function(v) cfg().notes = v; changed() end, { tip = L.LCS2_NOTES_TIP })
    nv:Toggle(L.LCS2_VERSIONS_OPT, function() return cfg().versionCheck end, function(v) cfg().versionCheck = v; changed() end, { tip = L.LCS2_VERSIONS_TIP })
    nv:Buttons({ { L.LCS2_VERSIONS_NOW, function() ns.CouncilAlerts.Versions(not (IsInRaid and IsInRaid())) end, width = 190, icon = "users" } },
        { col = 0, unlocked = true })

    -- announcing awards
    local ann = form:Section(L.LC_ANNOUNCE_SECTION, { collapsed = true })
    ann:Segment(L.LC_ANNOUNCE_CHANNEL, { { value = "RAID", text = L.LC_CH_RAID }, { value = "RAID_WARNING", text = L.LC_CH_RW },
        { value = "NONE", text = L.LC_CH_NONE } }, function() return cfg().announce == false and "NONE" or (cfg().announceChannel or "RAID_WARNING") end,
        function(v) cfg().announce = v ~= "NONE"; cfg().announceChannel = v; changed() end, { col = 0, width = 330, tip = L.LC_ANNOUNCE_CHANNEL_TIP,
            locked = readOnly, lockTip = L.ADM_LC_ONLY })
    ns.Messages.Rows(ann, { "lcAward", "lcRoll" })

    -- loot master options (personal)
    local ml = form:Section(L.LC_ML_SECTION, { collapsed = true })
    local o = Council.MLOptions
    ml:Note(L.LC_ML_HINT, { col = 0, height = 30 })
    ml:Toggle(L.LCA_OPTION, function() return ns.CouncilAssign.Enabled() end, function(v) o().ownPicker = v end, { tip = L.LCA_OPTION_TIP })
    ml:Buttons({ { L.LCA_TEST_BUTTON, function() ns.CouncilAssign.Test() end, width = 190, icon = "sparkles" } }, { col = 2 })
    ml:Toggle(L.LC_IGNORE_LEGENDARY, function() return o().ignoreLegendary end, function(v) o().ignoreLegendary = v end)
    ml:Toggle(L.LC_IGNORE_BOP, function() return o().ignoreBoP end, function(v) o().ignoreBoP = v end, { col = 2, tip = L.LC_IGNORE_BOP_TIP })
    ml:Toggle(L.LC_IGNORE_BOE, function() return o().ignoreBoE end, function(v) o().ignoreBoE = v end)
    ml:Edit(L.LC_IGNORE_LIST, function() return o().ignore end, function(v) o().ignore = v or "" end,
        { col = 2, width = 220, placeholder = L.LC_IGNORE_LIST_PH, tip = L.LC_IGNORE_LIST_TIP })
    ml:Toggle(L.LC_LOOT_ALL, function() return o().lootAll == true end, function(v) o().lootAll = v and true or false end,
        { col = 0, tip = L.LC_LOOT_ALL_TIP })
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
    local ho = form:Section(L.LCT_SECTION, { collapsed = true })
    local HO = function() return ns.CouncilTrade.Options() end
    ho:Note(L.LCT_HINT, { col = 0, height = 30 })
    ho:Toggle(L.LCT_AUTO_OPT, function() return HO().autoAdd end, function(v) HO().autoAdd = v end, { tip = L.LCT_AUTO_OPT_TIP })
    ho:Toggle(L.LCT_POPUP_OPT, function() return HO().popup end, function(v) HO().popup = v end, { col = 2, tip = L.LCT_POPUP_OPT_TIP })
    ho:Buttons({ { L.LCT_TEST_BUTTON, function() ns.CouncilTrade.Test() end, width = 190, icon = "sparkles" } }, { col = 0 })

    -- companion bar for the loot master
    local cb = form:Section(L.LCB_TITLE, { collapsed = true })
    local B = function() return ns.CouncilBar.Settings() end
    local relayout = function() ns.CouncilBar.Layout() end
    cb:Note(L.LMB_HINT, { col = 0, height = 30 })
    cb:Toggle(L.LCB_ENABLED, function() return B().enabled end, function(v) B().enabled = v; relayout() end)
    cb:Note(L.LCB_ONLY_ML_NOTE, { col = 2, height = 36 })
    cb:Toggle(L.LCB_DOCK, function() return B().dock end, function(v) B().dock = v; relayout() end, { col = 0, tip = L.LCB_DOCK_TIP })
    cb:Toggle(L.LMB_COMPACT, function() return B().compact end, function(v) ns.CouncilBar.SetCompact(v) end, { col = 0, tip = L.LMB_COMPACT_TIP })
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
    local tt = form:Section(L.TT_TITLE, { collapsed = true })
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
    UI.ClickThroughRow(tt, "tradeTimers")

    -- shared setup: who changed it last, read-only notice, send again
    local shared = form:Section(L.ADM_LC_SHARED, { wide = true, collapsed = true, summary = function() return ns.Admin.ChangedBy(cfg().t, cfg().by, L.ADM_LC_NEVER) end })
    shared:Note(L.ADM_LC_SHARED_HINT, { height = 30 })
    shared:Info(L.ADM_LAST_CHANGE, function() return ns.Admin.ChangedBy(cfg().t, cfg().by, L.ADM_LC_NEVER) end)
    shared:Info(L.ADM_LC_YOU, function()
        return readOnly() and Theme.HexColor("muted", L.ADM_LC_READONLY) or Theme.HexColor("good", L.ADM_LC_EDITABLE)
    end, { col = 2 })
    shared:Buttons({
        { L.ADM_LC_RESEND, function() Council.ShareConfig() end, width = 190, icon = "users", tip = L.ADM_LC_RESEND_TIP },
        { L.PAGE_ADMIN, function() ns.Window.Show("admin") end, width = 150, icon = "shield", tip = L.ADM_OPEN_TIP },
    }, { locked = readOnly, lockTip = L.ADM_LC_ONLY })

    -- tabs above the cards: Simple (Ben's picks, 12-16), All, one per card
    form:Areas(setup, {
        L.LC_COUNCIL_RANK, L.LC_EXTRA_NAMES_SHORT, L.LC_LOOT_MASTER_SHORT,
        L.LCS2_NOTE_NEEDED, L.LC_TIMEOUT, L.LC_QUALITY, L.LC_AUTO_SESSION,
        L.LC_IGNORE_BOE, L.LC_ANNOUNCE_CHANNEL,
        L.LCS2_HIDE_UNUSABLE, L.LC_AUTOPASS, L.LCS2_SOUND, L.LCI_OPT,
    })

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

    local bar = UI.SubTabs(content, { { key = "history", title = L.LCS_TAB_LOOT }, { key = "queue", title = L.LCS_TAB_QUEUE },
        { key = "bis", title = L.BIS_TITLE }, { key = "archive", title = L.LCH_TAB }, { key = "test", title = L.LCH_TEST_TAB },
        { key = "sync", title = L.LCY_TAB }, { key = "setup", title = L.SETTINGS_TAB } }, function(key)
        -- Loot and Item Queue are the same frame with a different view
        if key == "history" then filter.view = "history"
        elseif key == "queue" and filter.view == "history" then filter.view = "session" end
        local frameKey = key == "queue" and "history" or key
        if key == "bis" then buildBis() end
        for k, t in pairs(tabs) do t:SetShown(k == frameKey) end
        tabs[frameKey].Refresh()
    end)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", content, "TOPLEFT", 560, 0)
    bar:Select("history")
    -- the buttons start right after the last tab (more room for their names)
    local lastTab = bar.buttons[#bar.buttons]
    if lastTab then
        toolbar:ClearAllPoints()
        toolbar:SetPoint("TOPLEFT", lastTab, "TOPRIGHT", 16, -9)  -- centred in the 45 high row, like the magnifier
        toolbar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), -9)
    end
    ns.CouncilPage = { ShowSetup = function() bar:Select("setup") end, ShowHistory = function() bar:Select("history") end, bar = bar,
        ShowArchive = function() bar:Select("archive") end,
        archive = archive,
        -- one raid in the history (key of Council.Raids)
        ShowRaid = function(key)
            ns.CouncilKit.historyFilter.raid = key
            bar:Select("archive")
            tabs.archive.Refresh()
        end, ShowTest = function() bar:Select("test") end,
        ShowSync = function() bar:Select("sync") end,
        ShowBis = function() bar:Select("bis") end,
        -- one of the loot views: "session", "looted", "history"
        ShowView = function(view)
            filter.view = view
            local want = view == "history" and "history" or "queue"
            if bar.current ~= want then bar:Select(want) else history.Refresh() end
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
        tabs[bar.current == "queue" and "history" or bar.current].Refresh()
    end
end, { section = "raid", icon = "gem", module = "council", visible = function() return Council.NavAllowed() end })

-- Who sees the page: the council and the guild master (auto pass is in Modules for
-- everyone else). Modules › Loot council can show it to every member, read-only.
function Council.PageAllowed()
    if ns.Database.Settings().modules.councilOnlyMembers == false then return true end
    return Council.IsStaff(Names.Me()) == true
end

-- the roster or the council setup can change who sees it: rebuild the sidebar only then
local lastAllowed
function Council.NavAllowed()
    lastAllowed = Council.PageAllowed()
    return lastAllowed
end
local function recheck()
    local now = Council.PageAllowed()
    if lastAllowed ~= nil and now ~= lastAllowed and ns.Window.BuildNav then ns.Window.BuildNav() end
    lastAllowed = now
end
ns.On("LG_ROSTER", recheck)
ns.On("LG_COUNCIL", recheck)
ns.On("LG_ADMIN", recheck)
ns.On("LG_READY", recheck)

ns.On("LG_ITEMS", function() ns.Debounce("lc-page-items", 0.3, function() ns.Window.Refresh("council") end) end)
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
