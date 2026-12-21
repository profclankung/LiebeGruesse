-- Feature request inbox for the guild master and officers (Guild admin ›
-- Feature requests): one entry per request with title, kind, area,
-- importance, the player (class, level, version), what it should do and why.
-- Status New / Seen / Planned / Done / Declined; "Copy" gives a Markdown text
-- (GitHub issue, chat with the agent). Entries are kept (SavedVariables, per
-- guild) until an officer deletes them – nothing is removed automatically.
local _, ns = ...
local Inbox = {}
ns.FeatureInbox = Inbox
local UI, Theme, L, Names, Comm = ns.UI, ns.Theme, ns.L, ns.Names, ns.Comm

local STATUSES = { "new", "seen", "planned", "done", "declined" }
local STATUS_COLOR = { new = "accent", seen = "lapis", planned = "bronze", done = "good", declined = "muted" }
local PRIO_COLOR = { "textDim", "text", "accent" }
local state = { filter = "open", selected = nil }
Inbox.state = state
Inbox.STATUSES = STATUSES

local function store()
    local g = ns.Database.Guild()
    g.features = g.features or {}
    return g.features
end
Inbox.Store = store

local function isOpen(s) return s == "new" or s == "seen" or s == "planned" end

function Inbox.Count(status)
    local n = 0
    for _, e in pairs(store()) do
        if type(e) == "table" and (not status or e.status == status or (status == "open" and isOpen(e.status))) then n = n + 1 end
    end
    return n
end

local function clip(v, n, keepLines)
    if type(v) ~= "string" then return nil end
    v = v:gsub("|", "")
    if not keepLines then v = v:gsub("[\r\n]+", " ") end
    return v:sub(1, n)
end
local function oneOf(v, list, default)
    for _, x in ipairs(list) do if x == v then return v end end
    return default
end

-- a request from `sender` (key); returns the entry and whether it was known
function Inbox.Receive(r, sender)
    if type(r) ~= "table" or type(r.id) ~= "string" or type(r.ti) ~= "string" or type(r.x) ~= "string" then return nil end
    local F = ns.Features
    local id = r.id:sub(1, 80)
    local list = store()
    if list[id] then return list[id], true end
    -- deleted here before: confirmed (the sender stops), not shown again
    local g = ns.Database.Guild()
    if g.featuresGone and g.featuresGone[id] then return { id = id, gone = true }, true end
    local title = clip(r.ti, F.MAX_TITLE)
    if not title or title == "" then return nil end
    local t = tonumber(r.t)
    if not t or t > ns.Now() + 120 then t = ns.Now() end
    local e = { id = id, ti = title, x = clip(r.x, F.MAX_TEXT, true) or "", w = clip(r.w, F.MAX_WHY, true),
        kd = oneOf(r.kd, F.KINDS, "new"), ar = oneOf(r.ar, F.AREAS, "general"), p = math.max(1, math.min(3, tonumber(r.p) or 1)),
        v = clip(r.v, 12) or "?", c = clip(r.c, 12), lv = tonumber(r.lv), t = t, got = ns.Now(), by = sender, status = "new",
        test = r.test and true or nil }
    list[id] = e
    if F.Settings().inboxToast and not Names.Same(sender, Names.Me()) then
        UI.Toast(L.FEAT_INBOX_KICKER, title, nil, { kicker = L.FEAT_INBOX_KICKER,
            lines = { L.FEAT_INBOX_FROM:format(Names.Display(sender), F.AreaText(e.ar)) },
            page = "admin", action = function() Inbox.Open(id) end, actionText = L.FEAT_INBOX_CLICK })
    end
    ns.Fire("LG_FEATURES")
    return e, false
end

function Inbox.SetStatus(id, status)
    local e = store()[id]
    if not e or not oneOf(status, STATUSES) then return end
    e.status = status
    e.st = ns.Now()
    e.stBy = Names.Me()
    ns.Fire("LG_FEATURES")
end

-- deleted requests are remembered (id -> time, 60 days): one sent again by an
-- older sender is confirmed but not taken in again (no new toast)
local GONE_KEEP = 60 * 86400
local function gone()
    local g = ns.Database.Guild()
    g.featuresGone = g.featuresGone or {}
    local now = ns.Now()
    for id, t in pairs(g.featuresGone) do if type(t) ~= "number" or now - t > GONE_KEEP then g.featuresGone[id] = nil end end
    return g.featuresGone
end
function Inbox.Delete(id)
    if store()[id] then gone()[id] = ns.Now() end
    store()[id] = nil
    if state.selected == id then state.selected = nil end
    ns.Fire("LG_FEATURES")
end
function Inbox.DeleteAll()
    local g, now = gone(), ns.Now()
    for id in pairs(store()) do g[id] = now end
    wipe(store()); state.selected = nil; ns.Fire("LG_FEATURES")
end

-- requests: only to officers, only from guild members, at most 5 per player
-- in 10 minutes (officers handing them on are not limited). No receipt while
-- guild or roster are not known yet: the sender tries again.
local recent = {}
Comm.Register("RQ", function(data, sender, channel, raw)
    if channel ~= "WHISPER" or not ns.Database.GuildKey() or not ns.Features.IsReceiver() or not ns.Guild.IsMember(sender) then return end
    local r = type(data.r) == "table" and data.r
    if not r or type(r.id) ~= "string" or #r.id > 80 then return end
    local officer = ns.Guild.IsOfficer(sender)
    local from = sender
    if officer and type(r.from) == "string" and r.from ~= "" then
        local key = Names.Key(r.from)
        if key and (ns.Guild.IsMember(key) or Names.Same(key, Names.Me())) then from = key end
    end
    if not officer then
        local now = GetTime()
        local list = recent[sender] or {}
        for i = #list, 1, -1 do if now - list[i] > 600 then table.remove(list, i) end end
        if #list >= 5 then return end
        list[#list + 1] = now
        recent[sender] = list
    end
    local e, dup = Inbox.Receive(r, from)
    if not e then return end
    Comm.Send("RQA", { id = r.id }, "WHISPER", { target = raw, priority = "normal" })
    if not dup then ns.Features.Relay(r, from, sender) end
end)

function Inbox.Open(id)
    if id then state.selected = id end
    ns.Window.Show("admin")
    if Inbox.ShowTab then Inbox.ShowTab() end
end

---------------------------------------------------------------------------
-- The tab (built by Modules/Admin.lua)
---------------------------------------------------------------------------
local function classColored(name, class)
    if not class then return name end
    local r, g, b = ns.ClassColor(class)
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), name)
end

local function statusText(s) return L["FEAT_STATUS_" .. tostring(s):upper()] or tostring(s) end
Inbox.StatusText = statusText

function Inbox.Build(parent)
    local F = ns.Features
    local f = CreateFrame("Frame", nil, parent)
    local chips = UI.FilterChips(f, {
        { value = "open", text = L.FEAT_FILTER_OPEN, icon = "sparkles" },
        { value = "new", text = L.FEAT_STATUS_NEW, icon = "dot" },
        { value = "planned", text = L.FEAT_STATUS_PLANNED, icon = "flag" },
        { value = "done", text = L.FEAT_STATUS_DONE, icon = "check" },
        { value = "declined", text = L.FEAT_STATUS_DECLINED, icon = "x" },
        { value = "all", text = L.FEAT_FILTER_ALL, icon = "layout-grid" },
    }, function() return state.filter end, function(v)
        state.filter = v
        local e = state.selected and store()[state.selected]
        if e and not Inbox.Matches(e) then state.selected = nil end
        f.Refresh()
    end)
    chips:SetPoint("TOPLEFT")
    local delAll = UI.Button(f, L.FEAT_DELETE_ALL, 120, 24, function()
        StaticPopupDialogs.LIEBEGRUESSE_FEATURES_CLEAR = {
            text = L.FEAT_DELETE_ALL_CONFIRM, button1 = YES or "Yes", button2 = NO or "No",
            OnAccept = function() Inbox.DeleteAll() end, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopup_Show("LIEBEGRUESSE_FEATURES_CLEAR")
    end, "trash-2")
    delAll:SetPoint("TOPRIGHT")
    delAll.tip = { L.FEAT_DELETE_ALL_TIP }

    -- detail on the right
    local DETAIL_W = 360
    local d = UI.Panel(f, "panel", "borderDim")
    d:SetPoint("TOPRIGHT", 0, -32)
    d:SetPoint("BOTTOMRIGHT")
    d:SetWidth(DETAIL_W)
    d.empty = UI.Empty(d, 300); d.empty:SetPoint("CENTER")
    d.status = UI.Dropdown(d, 130, function()
        local items = {}
        for _, s in ipairs(STATUSES) do items[#items + 1] = { value = s, text = statusText(s) } end
        return items
    end, function() return d.e and d.e.status end, function(v) if d.e then Inbox.SetStatus(d.e.id, v) end end)
    d.status:SetPoint("TOPRIGHT", -12, -12)
    d.tag = UI.Text(d, 11, "accent", nil, nil, true); d.tag:SetPoint("TOPLEFT", 12, -20)
    d.title = UI.Text(d, 15, "text", nil, nil, true); d.title:SetPoint("TOPLEFT", 12, -50)
    d.title:SetWordWrap(true); d.title:SetJustifyV("TOP")
    d.meta = UI.Text(d, 11, "textDim"); d.meta:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -8)
    d.meta:SetWordWrap(true); d.meta:SetJustifyV("TOP"); d.meta:SetSpacing(4)
    -- the long texts scroll (a request can be 600 + 300 letters)
    local body
    d.scroll, body = UI.ScrollArea(d)
    d.scroll:SetPoint("TOPLEFT", d.meta, "BOTTOMLEFT", 0, -14)
    d.scroll:SetPoint("BOTTOMRIGHT", -12, 46)
    d.body = body
    d.textTitle = UI.Text(body, 12, "bronze", nil, nil, true); d.textTitle:SetPoint("TOPLEFT", 0, 0)
    d.textTitle:SetText(ns.Upper(L.FEAT_F_TEXT_SHORT))
    d.text = UI.Text(body, 12, "text"); d.text:SetPoint("TOPLEFT", d.textTitle, "BOTTOMLEFT", 0, -6)
    d.text:SetWordWrap(true); d.text:SetJustifyV("TOP"); d.text:SetSpacing(3)
    d.whyTitle = UI.Text(body, 12, "bronze", nil, nil, true); d.whyTitle:SetPoint("TOPLEFT", d.text, "BOTTOMLEFT", 0, -14)
    d.whyTitle:SetText(ns.Upper(L.FEAT_F_WHY_SHORT))
    d.why = UI.Text(body, 12, "textDim"); d.why:SetPoint("TOPLEFT", d.whyTitle, "BOTTOMLEFT", 0, -6)
    d.why:SetWordWrap(true); d.why:SetJustifyV("TOP"); d.why:SetSpacing(3)
    d.copy = UI.Button(d, L.FEAT_COPY, 100, 22, function()
        if d.e then ns.Share.ShowText(L.FEAT_COPY_TITLE, L.COPY_HINT, F.CopyText(d.e, Names.Display(d.e.by))) end
    end, "copy")
    d.copy:SetPoint("BOTTOMLEFT", 12, 12)
    d.copy.tip = { L.FEAT_COPY_TIP }
    d.whisper = UI.Button(d, L.FEAT_WHISPER, 100, 22, function()
        if d.e and ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. Names.Display(d.e.by) .. " ") end
    end, "message-circle")
    d.whisper:SetPoint("LEFT", d.copy, "RIGHT", 6, 0)
    d.whisper.tip = { L.FEAT_WHISPER_TIP }
    d.delete = UI.Button(d, L.FEAT_DELETE, 90, 22, function() if d.e then Inbox.Delete(d.e.id) end end, "trash-2")
    d.delete:SetPoint("BOTTOMRIGHT", -12, 12)

    function d.Show_(e)
        d.e = e
        local has = e ~= nil
        for _, x in ipairs({ d.status, d.tag, d.title, d.meta, d.scroll, d.copy, d.whisper, d.delete }) do x:SetShown(has) end
        d.empty:SetShown(not has)
        if not has then d.empty:Set("sparkles", L.FEAT_PICK, L.FEAT_PICK_HINT); return end
        local w = (d:GetWidth() or DETAIL_W) - 24
        d.status:Refresh()
        d.tag:SetText(Theme.HexColor(STATUS_COLOR[e.status] or "accent", ns.Upper(statusText(e.status)))
            .. Theme.HexColor("muted", "  ·  " .. ns.Upper(F.KindText(e.kd))))
        d.tag:SetWidth(w - 140); d.tag:SetWordWrap(false)
        d.title:SetWidth(w); d.title:SetText(e.ti)
        local who = classColored(Names.Display(e.by), e.c)
        d.meta:SetWidth(w)
        d.meta:SetText(table.concat({
            Theme.HexColor("muted", L.FEAT_META_FROM) .. "  " .. who .. Theme.HexColor("muted", ("  ·  " .. L.FEAT_LEVEL):format(tostring(e.lv or "?"))),
            Theme.HexColor("muted", L.FEAT_META_AREA) .. "  " .. F.AreaText(e.ar),
            Theme.HexColor("muted", L.FEAT_META_PRIO) .. "  " .. Theme.HexColor(PRIO_COLOR[e.p] or "text", F.PrioText(e.p)),
            Theme.HexColor("muted", L.FEAT_META_SENT) .. "  " .. ns.Date(e.t) .. Theme.HexColor("muted", "  ·  v" .. tostring(e.v or "?")),
            e.stBy and (Theme.HexColor("muted", L.FEAT_META_STATUS) .. "  " .. L.FEAT_META_STATUS_BY:format(statusText(e.status), Names.Display(e.stBy), ns.Ago(e.st))) or nil,
        }, "\n"))
        body:SetWidth(w)
        d.text:SetWidth(w); d.text:SetText(e.x ~= "" and e.x or "–")
        local hasWhy = e.w and e.w ~= ""
        d.whyTitle:SetShown(hasWhy); d.why:SetShown(hasWhy)
        d.why:SetWidth(w); d.why:SetText(hasWhy and e.w or "")
        local h = (d.textTitle:GetStringHeight() or 14) + 6 + (d.text:GetStringHeight() or 14)
        if hasWhy then h = h + 14 + (d.whyTitle:GetStringHeight() or 14) + 6 + (d.why:GetStringHeight() or 14) end
        body:SetHeight(h + 8)
        d.scroll:SetVerticalScroll(0)
        if d.scroll.UpdateBar then d.scroll.UpdateBar() end
        -- seen once opened
        if e.status == "new" and f:IsVisible() then e.status = "seen"; d.status:Refresh(); ns.Fire("LG_FEATURES") end
    end

    local list = UI.List(f, {
        sortKey = "t", sortDesc = true,
        columns = {
            { key = "status", title = "", width = 18, align = "CENTER", noHighlight = true,
              text = function(r) return UI.Glyph("dot", STATUS_COLOR[r.e.status] or "muted", 8) end, sort = function(r) return r.e.status end },
            { key = "ti", title = L.FEAT_COL_TITLE, flex = true, minWidth = 160,
              text = function(r) return Theme.HexColor(r.e.status == "new" and "text" or "textDim", r.e.ti) end, sort = function(r) return r.e.ti:lower() end },
            { key = "ar", title = L.FEAT_COL_AREA, width = 120, optional = 2,
              text = function(r) return Theme.HexColor("muted", F.AreaText(r.e.ar)) end, sort = function(r) return F.AreaText(r.e.ar) end },
            { key = "p", title = L.FEAT_COL_PRIO, width = 110, optional = 3, defaultDesc = true,
              text = function(r) return Theme.HexColor(PRIO_COLOR[r.e.p] or "text", F.PrioText(r.e.p)) end, sort = function(r) return r.e.p end },
            { key = "by", title = L.FEAT_COL_FROM, width = 120, optional = 1,
              text = function(r) return classColored(Names.Display(r.e.by), r.e.c) end,
              sort = function(r) return Names.Display(r.e.by) end },
            { key = "t", title = L.FEAT_COL_DATE, width = 90, optional = 4, defaultDesc = true,
              text = function(r) return Theme.HexColor("muted", ns.Ago(r.e.t)) end, sort = function(r) return r.e.t or 0 end },
        },
        onClick = function(r) state.selected = r.e.id; d.Show_(r.e); f.Refresh() end,
        isSelected = function(r) return state.selected == r.e.id end,
        searchText = function(r)
            return table.concat({ r.e.ti, r.e.x or "", r.e.w or "", F.AreaText(r.e.ar), Names.Display(r.e.by) }, " ")
        end,
    })
    list:SetPoint("TOPLEFT", 0, -32)
    list:SetPoint("BOTTOMRIGHT", d, "BOTTOMLEFT", -12, 0)
    list:SetEmptyText(L.FEAT_EMPTY, L.FEAT_EMPTY_HINT, "sparkles")
    f.list, f.detail = list, d
    Inbox.frame = f
    f:SetScript("OnSizeChanged", function(_, w) d:SetWidth((w or 900) < 760 and 280 or DETAIL_W); if d.e then d.Show_(d.e) end end)
    function f.Refresh()
        chips:Refresh()
        local rows, counts = {}, { open = 0, all = 0 }
        local sel
        for id, e in pairs(store()) do
            if type(e) == "table" then
                counts.all = counts.all + 1
                counts[e.status] = (counts[e.status] or 0) + 1
                if isOpen(e.status) then counts.open = counts.open + 1 end
                if Inbox.Matches(e) or id == state.selected then
                    rows[#rows + 1] = { key = id, e = e }
                    if id == state.selected then sel = e end
                end
            end
        end
        for _, k in ipairs({ "open", "new", "planned", "done", "declined", "all" }) do chips:SetCount(k, counts[k] or 0) end
        list:SetRows(rows)
        d.Show_(sel)
    end
    return f
end

function Inbox.Matches(e)
    local fl = state.filter
    if fl == "all" then return true end
    if fl == "open" then return isOpen(e.status) end
    return e.status == fl
end

-- the guild admin page shows the number of new requests in the sidebar
ns.On("LG_FEATURES", function()
    ns.Debounce("feature-inbox", 0.2, function()
        if ns.Window.BuildNav then ns.Window.BuildNav() end
        ns.Window.Refresh("admin")
    end)
end)

-- /lg test featureinbox: three sample requests in the inbox (only here, removed after 2 min)
function Inbox.Test()
    if not ns.Features.IsReceiver() then ns.Print(L.FEAT_INBOX_ONLY_OFFICERS); return end
    local now = ns.Now()
    local samples = {
        { id = "fr:test:1", ti = "Raid sign-up with roles", kd = "new", ar = "new", p = 3, c = "PRIEST", lv = 60, v = ns.version, t = now - 3600,
          x = "Officers create a raid evening (date, time, raid). Members sign up as tank, healer or damage – or say they cannot come.\nThe list shows who signed up last time.",
          w = "We collect sign-ups in Discord right now and always forget someone.", test = true },
        { id = "fr:test:2", ti = "Sort the roster by item level", kd = "improve", ar = "roster", p = 1, c = "WARRIOR", lv = 58, v = ns.version, t = now - 86400,
          x = "A column with the equipped item level so I can sort by it before a raid.", test = true },
        { id = "fr:test:3", ti = "World buff alarm", kd = "new", ar = "notifications", p = 2, c = "MAGE", lv = 60, v = ns.version, t = now - 300,
          x = "A toast when someone turns in the Onyxia head or Rend is dropped – with the city and a countdown.",
          w = "Saves logging in early and waiting in Orgrimmar.", test = true },
    }
    local others = {}
    for key in pairs(ns.Guild.members or {}) do if not Names.Same(key, Names.Me()) then others[#others + 1] = key end end
    table.sort(others)
    for i, r in ipairs(samples) do Inbox.Receive(r, others[i] or Names.Me()) end
    Inbox.Open("fr:test:1")
    ns.After(120, function() Inbox.ClearTest() end)
end

function Inbox.HasTest()
    for _, e in pairs(store()) do if type(e) == "table" and e.test then return true end end
    return false
end
function Inbox.ClearTest()
    for id, e in pairs(store()) do if type(e) == "table" and e.test then store()[id] = nil end end
    if state.selected and not store()[state.selected] then state.selected = nil end
    ns.Fire("LG_FEATURES")
end

-- test entries never survive a login
ns.On("LG_READY", function()
    for id, e in pairs(store()) do if type(e) ~= "table" or e.test then store()[id] = nil end end
end)
