-- Attunements and dungeon keys: who may enter which raid, how far each member
-- got in the quest chain, who carries which key. Each member reads their own
-- status (quest / item / level / reputation checks, only when one of those
-- changes) and shares it with the profile – no timers, no scanning of others.
-- The data lives in AttuneData.lua; a new attunement is one more entry there.
-- Members without LiebeGrüße show up when the other attunement addon is
-- installed: its saved progress is read (never sent, never written).
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Attune = ns.NewModule("attune")
ns.Attune = Attune

Attune.LIST = ns.AttuneData
Attune.BY_KEY = {}
for _, e in ipairs(Attune.LIST) do Attune.BY_KEY[e.key] = e end

---------------------------------------------------------------------------
-- Own status
---------------------------------------------------------------------------
local function questDone(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return ns.Call(C_QuestLog.IsQuestFlaggedCompleted, id) and true or false end
    if IsQuestFlaggedCompleted then return ns.Call(IsQuestFlaggedCompleted, id) and true or false end
    return false
end

local function owned(id)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return false end
    local n = ns.Call(fn, id, true)
    return ns.Num(n) and n > 0 or false
end

local function anyOwned(items)
    for _, i in ipairs(items or {}) do if owned(i) then return true end end
    return false
end

local function standing(factionID)
    if not GetFactionInfoByID then return 0 end
    local _, _, s = ns.Call(GetFactionInfoByID, factionID)
    return ns.Num(s) and s or 0
end

-- the chain for a faction ("Horde" / "Alliance"; default: your own)
function Attune.Chain(e, faction)
    local c = e and e.chain
    if type(c) ~= "table" then return nil end
    if c[1] then return c end
    faction = faction or (UnitFactionGroup and ns.Call(UnitFactionGroup, "player")) or "Horde"
    return c[faction]
end

function Attune.StepDone(s)
    if s.q then
        if type(s.q) == "table" then
            for _, q in ipairs(s.q) do if questDone(q) then return true end end
            return false
        end
        return questDone(s.q)
    end
    if s.item then return owned(s.item) end
    if s.level then
        local lvl = UnitLevel and ns.Call(UnitLevel, "player")
        return ns.Num(lvl) and lvl >= s.level or false
    end
    if s.rep then return standing(s.rep) >= (s.standing or 8) end
    return false
end

-- done, steps done, steps in total. The last step done counts every earlier
-- one as done (quests that vanish from the log, items handed in).
function Attune.Progress(e)
    local chain = Attune.Chain(e)
    local n = chain and #chain or 0
    if anyOwned(e.items) then return true, n, n end
    local h = 0
    for i = n, 1, -1 do
        if Attune.StepDone(chain[i]) then h = i; break end
    end
    return n > 0 and h == n, h, n
end

-- own status as a short string: keys that are done, chains begun as key:done/total,
-- e.g. "mc,ony:6/14,ubrs". Older versions read only the plain keys.
function Attune.ReadOwn()
    local out = {}
    for _, e in ipairs(Attune.LIST) do
        local done, h, n = Attune.Progress(e)
        if done then out[#out + 1] = e.key
        elseif h > 0 then out[#out + 1] = ("%s:%d/%d"):format(e.key, h, n) end
    end
    return table.concat(out, ",")
end

-- set of keys that are done, and { key = { h = done, n = total } } for begun chains
function Attune.Parse(text)
    if type(text) ~= "string" then return nil end
    local set, prog = {}, {}
    for part in text:gmatch("[^,]+") do
        local k, h, n = part:match("^([%w_]+):(%d+)/(%d+)$")
        if k then prog[k] = { h = tonumber(h), n = tonumber(n) }
        else set[part] = true end
    end
    return set, prog
end

-- /lg test attune: what the addon reads for you right now (nothing is sent)
function Attune.Test()
    local done, prog = Attune.Parse(Attune.ReadOwn())
    local have, miss = {}, {}
    for _, e in ipairs(Attune.LIST) do
        local t = e.short or e.key
        local p = prog[e.key]
        if done[e.key] then have[#have + 1] = t
        elseif p then miss[#miss + 1] = ("%s %d/%d"):format(t, p.h, p.n)
        else miss[#miss + 1] = t end
    end
    ns.Print(ns.L.TEST_TAG .. " " .. ns.L.ATT_TEST:format(#have > 0 and table.concat(have, ", ") or "–",
        #miss > 0 and table.concat(miss, ", ") or "–"))
    ns.Window.Show("attune")
end

-- re-read only when something relevant happened; the profile sends it on if it changed
local function changed()
    if not ns.Database.ModuleOn("attune") then return end
    ns.Debounce("attune-read", 5, function() if ns.Profile then ns.Profile.Update(false) end end)
end
ns.On("QUEST_TURNED_IN", changed)
ns.On("PLAYER_LEVEL_UP", changed)
ns.On("BAG_UPDATE_DELAYED", function() ns.Debounce("attune-bags", 30, changed) end)
ns.On("UPDATE_FACTION", function() ns.Debounce("attune-rep", 30, changed) end)

---------------------------------------------------------------------------
-- The other attunement addon: its saved progress in percent per character.
-- Read-only, checked type by type – if its format changes we simply see nothing.
---------------------------------------------------------------------------
local foreignIndex, foreignAt
local function foreignToons()
    local db = rawget(_G, "Attune_DB")
    local toons = type(db) == "table" and db.toons
    if type(toons) ~= "table" then return nil end
    local now = GetTime and GetTime() or 0
    if foreignIndex and now - foreignAt < 10 then return foreignIndex end
    foreignIndex, foreignAt = {}, now
    for name, t in pairs(toons) do
        if type(name) == "string" and type(t) == "table" and type(t.attuned) == "table" then
            local k = Names.Key(name)
            if k then foreignIndex[k] = t.attuned end
        end
    end
    return foreignIndex
end
function Attune.ForgetForeign() foreignIndex = nil end

-- { key = percent } for one member, or nil
function Attune.Foreign(memberKey)
    local idx = foreignToons()
    local attuned = idx and memberKey and idx[memberKey]
    if not attuned then return nil end
    local out
    for _, e in ipairs(Attune.LIST) do
        for _, id in ipairs(e.foreign or {}) do
            local v = tonumber(attuned[id])
            if v and v > 0 then
                out = out or {}
                out[e.key] = math.min(100, math.max(out[e.key] or 0, v))
            end
        end
    end
    return out
end

function Attune.HasForeign() return foreignToons() ~= nil end
-- asks the guild through the other addon (it whispers its answers to it)
function Attune.CanAskForeign() return type(rawget(_G, "Attune_SendSilentGuildRequest")) == "function" end
function Attune.AskForeign()
    if not Attune.CanAskForeign() then return false end
    ns.Safe(rawget(_G, "Attune_SendSilentGuildRequest"))
    -- answers come in over a few seconds
    ns.After(8, function() Attune.ForgetForeign(); if ns.Window then ns.Window.Refresh("attune") end end)
    return true
end

---------------------------------------------------------------------------
-- Status of a member for one entry
--   "done" | "progress" (pct, next step) | "none" (next step) | "unknown"
---------------------------------------------------------------------------
function Attune.Status(row, e)
    local f = row.foreign and row.foreign[e.key]
    if (row.at and row.at[e.key]) or (f and f >= 100) then return "done", 100 end
    local chain = Attune.Chain(e)
    local pct, nextStep = 0, nil
    local p = row.prog and row.prog[e.key]
    if p and p.n > 0 then
        pct = math.floor(100 * p.h / p.n)
        -- the step name only when both sides know the same chain
        if chain and #chain == p.n and chain[p.h + 1] then nextStep = chain[p.h + 1].n end
    end
    if f and f > pct then pct = math.floor(f); nextStep = nil end
    if pct > 0 then return "progress", pct, nextStep end
    if row.at or (row.foreign and e.foreign) then
        return "none", 0, chain and chain[1] and chain[1].n
    end
    return "unknown"
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
local state = { view = "raids", raid = "ony", filter = "all", search = "" }
Attune.state = state

function Attune.Rows()
    local rows = {}
    for key, g in pairs(ns.Guild.members) do
        local m = ns.Database.Member(key) or {}
        local keep = true
        if state.filter == "online" and not g.online then keep = false end
        -- only max-level characters count (twinks and levelling alts would flood the lists)
        if (g.level or m.l or 0) < 60 then keep = false end
        if keep then
            local at, prog = Attune.Parse(m.at)
            rows[#rows + 1] = { key = key, name = g.name, class = g.class or m.c, level = g.level or m.l, online = g.online,
                at = at, prog = prog, foreign = Attune.Foreign(key), main = m.m }
        end
    end
    return rows
end

-- per entry: done, progress, none, unknown
function Attune.Counts(rows, e)
    local c = { done = 0, progress = 0, none = 0, unknown = 0 }
    for _, r in ipairs(rows) do
        local s = Attune.Status(r, e)
        c[s] = c[s] + 1
    end
    c.known = c.done + c.progress + c.none
    return c
end

local function nameText(r)
    local dot = r.online and UI.Glyph("dot", "good", 9) .. " " or ""
    local alt = r.main and not Names.Same(r.main, r.key) and Theme.HexColor("muted", " (" .. L.ALT .. ")") or ""
    return dot .. ns.ColorName(r.name, r.class) .. alt
end

local function cell(e)
    return function(r)
        local s, pct = Attune.Status(r, e)
        if s == "unknown" then return Theme.HexColor("muted", "?") end
        if s == "done" then return UI.Glyph("badge-check", "good", 13) end
        if s == "progress" and e.kind == "attune" then return Theme.HexColor("textDim", pct .. "%") end
        return UI.Glyph("x", e.kind == "attune" and "bad" or "muted", 11)
    end
end

local function statusSort(r, e)
    local s, pct = Attune.Status(r, e)
    if s == "done" then return 200 end
    if s == "unknown" then return -1 end
    return pct or 0
end

-- tooltip: every entry of the member
local function memberTip(frame, row)
    ns.TipOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ns.ColorName(row.name, row.class))
    if not row.at and not row.foreign then
        GameTooltip:AddLine(L.ATT_NO_ADDON, 0.6, 0.6, 0.6, true)
    else
        for _, e in ipairs(Attune.LIST) do
            local s, pct, nextStep = Attune.Status(row, e)
            local right, r, g, b = L.ATT_NO, 0.6, 0.6, 0.6
            if s == "done" then right, r, g, b = L.ATT_YES, 0.3, 0.85, 0.4
            elseif s == "progress" then right, r, g, b = pct .. "%", 0.9, 0.8, 0.4
            elseif s == "unknown" then right = "?" end
            GameTooltip:AddDoubleLine(e.name, right, 0.8, 0.8, 0.8, r, g, b)
            if nextStep and s == "progress" then GameTooltip:AddLine("   " .. L.ATT_NEXT:format(nextStep), 0.55, 0.55, 0.55) end
        end
        if not row.at then GameTooltip:AddLine(L.ATT_FROM_OTHER, 0.6, 0.6, 0.6, true) end
    end
    GameTooltip:Show()
end

local function tell(row, button)
    if button == "RightButton" and ChatFrame_SendTell then ChatFrame_SendTell(row.name) end
end

-- a ring of dots: the track in a dim colour, the share in the accent (clockwise from the top)
local RING_DOTS = 72
local function ring(parent, size, thick)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.dots = {}
    local rad = (size - thick) / 2
    for i = 1, RING_DOTS do
        local a = math.pi / 2 - (i - 1) / RING_DOTS * 2 * math.pi
        local d = UI.Shape(f:CreateTexture(nil, "ARTWORK"), "circle")
        d:SetSize(thick, thick)
        d:SetPoint("CENTER", f, "CENTER", math.cos(a) * rad, math.sin(a) * rad)
        f.dots[i] = d
    end
    f.text = UI.Text(f, 17, "text", "CENTER", nil, true)
    f.text:SetPoint("CENTER", 0, 0)
    function f:SetValue(p)
        self.value = p
        local n = math.floor(p * RING_DOTS + 0.5)
        local tr, tg, tb = Theme.Color("borderDim")
        local ar, ag, ab = Theme.Color("accent")
        for i, d in ipairs(self.dots) do
            if i <= n then d:SetVertexColor(ar, ag, ab, 1) else d:SetVertexColor(tr, tg, tb, 1) end
        end
        self.text:SetText(math.floor(p * 100 + 0.5) .. "%")
    end
    return f
end

local function hoverable(b)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", function(self) if self.row then memberTip(self, self.row) end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, button) if self.row then tell(self.row, button) end end)
end

-- a member as a small name tag (class colour, level behind it when asked for)
local function pill(parent)
    local b = CreateFrame("Button", nil, parent)
    UI.Round(b, 4)
    UI.Skin(b, "input", "borderDim")
    b:SetHeight(24)
    -- name on the left (shortened when long), the level on the right
    b.sub = UI.Text(b, 11, "muted", "RIGHT")
    b.sub:SetPoint("RIGHT", -9, 0)
    b.text = UI.Text(b, 12, "text", "LEFT")
    b.text:SetPoint("LEFT", 9, 0)
    b.text:SetPoint("RIGHT", -34, 0)
    hoverable(b)
    return b
end

-- a member in progress: name and percent, a bar, the next step
local function progRow(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetHeight(50)
    f.name = UI.Text(f, 12, "text", "LEFT", nil, true)
    f.pct = UI.Text(f, 12, "accent", "RIGHT", nil, true)
    f.pct:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -6)
    f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -6)
    f.name:SetPoint("TOPRIGHT", f, "TOPRIGHT", -50, -6)
    f.meter = UI.Meter(f, 4, "accent")
    f.meter:SetPoint("TOPLEFT", 4, -24); f.meter:SetPoint("TOPRIGHT", -4, -24)
    f.next = UI.Text(f, 11, "muted", "LEFT")
    f.next:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -33); f.next:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -33)
    f.line = f:CreateTexture(nil, "BACKGROUND")
    f.line:SetColorTexture(1, 1, 1, 0.04)
    f.line:SetPoint("BOTTOMLEFT"); f.line:SetPoint("BOTTOMRIGHT"); f.line:SetHeight(1)
    hoverable(f)
    return f
end

-- one of the three columns: a dot, the title with the count, a scrolling body
local function column(parent, role, icon)
    local c = UI.Card(parent, 6)
    c.dot = UI.Icon(c, icon or "dot", 14, role)
    c.dot:SetPoint("TOPLEFT", 14, -14)
    c.title = UI.Text(c, 11, "text", "LEFT", nil, true)
    c.title:SetPoint("LEFT", c.dot, "RIGHT", 8, 0)
    c.scroll, c.body = UI.ScrollArea(c)
    c.scroll:SetPoint("TOPLEFT", 14, -36)
    c.scroll:SetPoint("BOTTOMRIGHT", -8, 12)
    c.empty = UI.Text(c, 11, "muted", "LEFT")
    c.empty:SetPoint("TOPLEFT", 16, -40)
    c.empty:SetText(L.ATT_NOBODY)
    c.items = {}
    return c
end

-- the names in two even columns (one when narrow); the card scrolls when they do not fit
local CELL_H, CELL_GAP = 24, 6
local function flow(c, rows, withLevel)
    local w = (c.scroll:GetWidth() or 200) - 12
    if w < 40 then w = 200 end
    local cols = w >= 220 and 2 or 1
    local cw = math.floor((w - (cols - 1) * CELL_GAP) / cols)
    for i, r in ipairs(rows) do
        local b = c.items[i] or pill(c.body)
        c.items[i] = b
        b.row = r
        b.text:SetText(ns.ColorName(r.name, r.class))
        b.sub:SetText(withLevel and r.level and tostring(r.level) or "")
        b.text:SetPoint("RIGHT", withLevel and r.level and -34 or -9, 0)
        local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", col * (cw + CELL_GAP), -line * (CELL_H + CELL_GAP))
        b:SetSize(cw, CELL_H)
        b:Show()
    end
    for i = #rows + 1, #c.items do c.items[i]:Hide() end
    c.empty:SetShown(#rows == 0)
    local lines = math.ceil(#rows / cols)
    c.body:SetSize(math.max(1, w), lines > 0 and (lines * (CELL_H + CELL_GAP) - CELL_GAP) or 1)
    c.scroll.UpdateBar()
end

UI.AddPage("attune", L.PAGE_ATTUNE, 45, function(content, page)
    page.head = L.HEAD_ATTUNE
    page.searchHint = L.ATT_SEARCH
    local TOP = ns.Window.TAB_ROW_H + 8

    -- top row: raids, keys, overview – the filter (and asking the guild) on the right, before the search
    local filter = UI.Segmented(content, 160, { { value = "all", text = L.ATT_ALL }, { value = "online", text = L.ONLINE } }, function() return state.filter end, function(v) state.filter = v; page.OnShow() end)
    filter:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), -2)
    local ask = UI.Button(content, L.ATT_ASK, 140, 24, function()
        if Attune.AskForeign() then ns.Print(L.ATT_ASKED) end
    end, "rotate-ccw")
    ask.tip = { L.ATT_ASK_TIP }
    ask:SetPoint("RIGHT", filter, "LEFT", -8, 0)
    local bar = UI.SubTabs(content, { { key = "raids", title = L.ATT_RAIDS }, { key = "keys", title = L.ATT_KEYS },
        { key = "overview", title = L.ATT_OVERVIEW } }, function(key) page.SelectView(key) end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(ns.Window.SearchReserve() + 12 + 160 + 8 + 140 + 8), 0)
    page.tabs = bar

    ---------------------------------------------------------------------
    -- Raids: a tile per raid, the selected one as a big card, the members in three columns
    ---------------------------------------------------------------------
    local raids = CreateFrame("Frame", nil, content)
    raids:SetPoint("TOPLEFT", 0, -TOP)
    raids:SetPoint("BOTTOMRIGHT")
    local tiles = {}
    local function paintTile(t)
        local on = t.e.key == state.raid
        local r, g, b = Theme.Color("accent")
        if on then
            t:SetBackdropColor(r, g, b, 0.12)
            t:SetBackdropBorderColor(r, g, b, 0.55)
        else
            local pr, pg, pb = Theme.Color("panel")
            t:SetBackdropColor(pr, pg, pb, 1)
            if t.hot then t:SetBackdropBorderColor(1, 1, 1, 0.25) else t:SetBackdropBorderColor(Theme.Color("borderDim")) end
        end
        t.meter.fill:SetAlpha(on and 1 or 0.55)
    end
    for _, e in ipairs(Attune.LIST) do
        if e.kind == "attune" then
            local t = CreateFrame("Button", nil, raids)
            UI.Round(t, 6)
            UI.Skin(t, "panel", "borderDim")
            t:SetHeight(52)
            t.e = e
            t.count = UI.Text(t, 12, "textDim", "RIGHT")
            t.count:SetPoint("TOPRIGHT", t, "TOPRIGHT", -14, -12)
            t.name = UI.Text(t, 13, "text", "LEFT", nil, true)
            t.name:SetPoint("TOPLEFT", t, "TOPLEFT", 14, -11)
            t.name:SetPoint("TOPRIGHT", t, "TOPRIGHT", -64, -11)
            t.name:SetText(e.name)
            t.meter = UI.Meter(t, 4, "accent")
            t.meter:SetPoint("BOTTOMLEFT", 14, 12); t.meter:SetPoint("BOTTOMRIGHT", -14, 12)
            t:SetScript("OnClick", function() page.SelectRaid(e.key) end)
            t:SetScript("OnEnter", function(self) self.hot = true; paintTile(self) end)
            t:SetScript("OnLeave", function(self) self.hot = nil; paintTile(self) end)
            tiles[#tiles + 1] = t
        end
    end
    page.raidTiles = tiles

    -- the selected raid: ring with the share attuned, name, how to start, the counts
    local card = UI.Card(raids, 6)
    card:SetHeight(104)
    card.ring = ring(card, 76, 6)
    card.ring:SetPoint("LEFT", 22, 0)
    card.stats = {}
    local STATS = { { "done", "text", 26 }, { "none", "bad", 20 }, { "progress", "accent", 20 } }
    local prev
    for _, s in ipairs(STATS) do
        local f = CreateFrame("Frame", nil, card)
        f:SetSize(s[1] == "done" and 110 or 84, 44)
        f.n = UI.Text(f, s[3], s[2], "RIGHT", nil, true)
        f.n:SetPoint("TOPRIGHT", 0, 0)
        f.t = UI.Text(f, 11, "muted", "RIGHT")
        f.t:SetPoint("TOPRIGHT", f.n, "BOTTOMRIGHT", 0, -3)
        f.t:SetText(L["ATT_STAT_" .. s[1]])
        if prev then f:SetPoint("RIGHT", prev, "LEFT", -18, 0) else f:SetPoint("RIGHT", card, "RIGHT", -24, 2) end
        prev = f
        card.stats[s[1]] = f
    end
    card.cap = UI.Text(card, 10, "accent", "LEFT", nil, true)
    card.cap:SetText(ns.Upper(L.ATT_SELECTED))
    card.title = UI.Text(card, 20, "text", "LEFT", nil, true)
    card.desc = UI.Text(card, 12, "muted", "LEFT")
    local function cardText(right)
        for i, fs in ipairs({ card.cap, card.title, card.desc }) do
            local y = ({ -22, -36, -63 })[i]
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", card, "TOPLEFT", 120, y)
            fs:SetPoint("TOPRIGHT", card, "TOPRIGHT", -right, y)
        end
    end
    -- narrow: the counts on the right go away before they cover the name
    card:SetScript("OnSizeChanged", function(self, w)
        local room = (w or 0) - 120 - 200
        local need = 0
        for i, k in ipairs({ "done", "none", "progress" }) do
            local s = self.stats[k]
            need = need + s:GetWidth() + (i > 1 and 18 or 24)
            s:SetShown(room >= need)
        end
        local right = 24
        for _, k in ipairs({ "done", "none", "progress" }) do
            if self.stats[k]:IsShown() then right = right + self.stats[k]:GetWidth() + 18 end
        end
        cardText(right)
    end)
    cardText(24)

    local cols = { done = column(raids, "accent", "circle-check-big"), progress = column(raids, "tier3", "hourglass"),
        none = column(raids, "bad", "circle-dashed") }
    page.attuneCols = cols
    -- no data: one line at the foot of "not started" (all names in the tooltip)
    local foot = CreateFrame("Button", nil, cols.none)
    foot:SetHeight(26)
    foot:SetPoint("BOTTOMLEFT", 14, 8); foot:SetPoint("BOTTOMRIGHT", -14, 8)
    foot.rule = foot:CreateTexture(nil, "ARTWORK")
    foot.rule:SetColorTexture(1, 1, 1, 0.06)
    foot.rule:SetPoint("TOPLEFT"); foot.rule:SetPoint("TOPRIGHT"); foot.rule:SetHeight(1)
    foot.dot = UI.Shape(foot:CreateTexture(nil, "ARTWORK"), "circle")
    foot.dot:SetSize(8, 8); foot.dot:SetPoint("LEFT", 2, -2)
    foot.dot:SetVertexColor(Theme.Color("muted"))
    foot.text = UI.Text(foot, 11, "muted", "LEFT")
    foot.text:SetPoint("LEFT", foot.dot, "RIGHT", 8, 0); foot.text:SetPoint("RIGHT", 0, -2)
    foot:SetScript("OnEnter", function(self)
        if not self.rows or #self.rows == 0 then return end
        local lines = {}
        for i, r in ipairs(self.rows) do if i <= 30 then lines[#lines + 1] = ns.ColorName(r.name, r.class) end end
        if #self.rows > 30 then lines[#lines + 1] = L.ATT_MORE:format(#self.rows - 30) end
        lines[#lines + 1] = " "
        lines[#lines + 1] = L.ATT_NO_ADDON
        UI.Tooltip(self, L.ATT_NO_DATA, lines)
    end)
    foot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    page.attuneFoot = foot

    local function fillProgress(c, rows)
        local w = (c.scroll:GetWidth() or 200) - 12
        if w < 40 then w = 200 end
        for i, r in ipairs(rows) do
            local f = c.items[i] or progRow(c.body)
            c.items[i] = f
            f.row = r
            f.name:SetText(ns.ColorName(r.name, r.class))
            f.pct:SetText(r.pct .. "%")
            f.meter:SetValue(r.pct / 100)
            f.next:SetText(r.nextStep and L.ATT_NEXT:format(r.nextStep) or "")
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", 0, -(i - 1) * 54)
            f:SetWidth(w)
            f:Show()
        end
        for i = #rows + 1, #c.items do c.items[i]:Hide() end
        c.empty:SetShown(#rows == 0)
        c.body:SetSize(math.max(1, w), math.max(1, #rows * 54))
        c.scroll.UpdateBar()
    end

    local function layoutRaids()
        local W = raids:GetWidth() or 900
        local H = raids:GetHeight() or 600
        if W <= 0 then W = 900 end
        local n = #tiles
        local tw = (W - (n - 1) * 10) / n
        for i, t in ipairs(tiles) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", (i - 1) * (tw + 10), 0)
            t:SetWidth(tw)
        end
        -- low window: the big card gives its room to the members
        local withCard = H >= 380
        card:SetShown(withCard)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 0, -(52 + 14)); card:SetPoint("TOPRIGHT", 0, -(52 + 14))
        local y = 52 + 14 + (withCard and (104 + 14) or 0)
        local unit = (W - 2 * 14) / 3.25
        local x = 0
        for _, k in ipairs({ "done", "progress", "none" }) do
            local c = cols[k]
            local cw = k == "progress" and unit * 1.25 or unit
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", x, -y)
            c:SetPoint("BOTTOMLEFT", x, 0)
            c:SetWidth(cw)
            x = x + cw + 14
        end
    end
    raids:SetScript("OnSizeChanged", function() layoutRaids(); if page.raidRows then page.FillRaid() end end)

    ---------------------------------------------------------------------
    -- Keys and overview: one line per member, a column per key / entry
    ---------------------------------------------------------------------
    local lists = {}
    local desc = UI.Text(content, 12, "muted", "LEFT")
    desc:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -(TOP + 2))
    desc:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -(TOP + 2))
    local function gridList(kindFilter)
        local cols2 = {
            { key = "name", title = L.COL_NAME, flex = 1, minWidth = 130, text = nameText, sort = function(r) return r.key end },
            { key = "level", title = L.COL_LEVEL, width = 44, align = "CENTER", text = function(r) return tostring(r.level or "") end,
              sort = function(r) return r.level or 0 end, defaultDesc = true },
        }
        local i = 0
        for _, e in ipairs(Attune.LIST) do
            if not kindFilter or e.kind == kindFilter then
                i = i + 1
                cols2[#cols2 + 1] = { key = e.key, title = e.short, width = 54, align = "CENTER", text = cell(e), optional = 100 - i,
                    sort = function(r) return statusSort(r, e) end, defaultDesc = true }
            end
        end
        local l = UI.List(content, { sortKey = "level", sortDesc = true, columns = cols2, onClick = tell, onEnter = memberTip })
        l.page = "attune"
        l:SetEmptyText(L.ROSTER_EMPTY)
        l:SetPoint("TOPLEFT", 0, -(TOP + 26))
        l:SetPoint("BOTTOMRIGHT", -4, 0)
        l:Hide()
        return l
    end
    local function listFor(view)
        if not lists[view] then lists[view] = gridList(view == "keys" and "key" or nil) end
        return lists[view]
    end

    ---------------------------------------------------------------------
    local function matches(r)
        local q = state.search or ""
        return not q:find("%S") or ns.SearchAny(r.name or r.key or "", q)
    end

    -- the selected raid: tiles, card and columns
    function page.FillRaid()
        local rows = page.raidRows or {}
        local e = Attune.BY_KEY[state.raid]
        for _, t in ipairs(tiles) do
            local c = Attune.Counts(rows, t.e)
            t.count:SetText(c.done .. Theme.HexColor("muted", " / " .. c.known))
            t.meter:SetValue(c.known > 0 and c.done / c.known or 0)
            paintTile(t)
        end
        local groups = { done = {}, progress = {}, none = {}, unknown = {} }
        local hits = 0
        for _, r in ipairs(rows) do
            if matches(r) then
                local s, pct, nextStep = Attune.Status(r, e)
                if s == "progress" then r.pct, r.nextStep = pct, nextStep end
                table.insert(groups[s], r)
                hits = hits + 1
            end
        end
        local byName = function(a, b) return (a.name or a.key) < (b.name or b.key) end
        table.sort(groups.done, byName); table.sort(groups.none, byName); table.sort(groups.unknown, byName)
        table.sort(groups.progress, function(a, b) if a.pct ~= b.pct then return a.pct > b.pct end return byName(a, b) end)
        local c = Attune.Counts(rows, e)
        card.ring:SetValue(c.known > 0 and c.done / c.known or 0)
        card.title:SetText(e.name)
        card.desc:SetText(e.level and L.ATT_HOW:format(e.how or "", e.level) or (e.how or ""))
        card.stats.done.n:SetText(c.done .. Theme.HexColor("muted", " / " .. c.known))
        card.stats.none.n:SetText(tostring(c.none))
        card.stats.progress.n:SetText(tostring(c.progress))
        cols.done.title:SetText(ns.Upper(L.ATT_DONE) .. Theme.HexColor("muted", "  ·  " .. #groups.done))
        cols.progress.title:SetText(ns.Upper(L.ATT_IN_PROGRESS) .. Theme.HexColor("muted", "  ·  " .. #groups.progress))
        cols.none.title:SetText(ns.Upper(L.ATT_NOT_STARTED) .. Theme.HexColor("muted", "  ·  " .. #groups.none))
        flow(cols.done, groups.done)
        fillProgress(cols.progress, groups.progress)
        -- no data at the foot of "not started"
        local unknown = groups.unknown
        foot.rows = unknown
        foot:SetShown(#unknown > 0)
        cols.none.scroll:SetPoint("BOTTOMRIGHT", -8, #unknown > 0 and 40 or 12)
        if #unknown > 0 then
            local names = {}
            for i = 1, math.min(3, #unknown) do names[i] = unknown[i].name or unknown[i].key end
            local s = table.concat(names, ", ")
            if #unknown > 3 then s = s .. "  " .. L.ATT_MORE:format(#unknown - 3) end
            foot.text:SetText(L.ATT_NO_DATA_LIST:format(s))
        end
        flow(cols.none, groups.none, true)
        return hits
    end

    function page.SelectRaid(key)
        state.raid = key
        page.FillRaid()
    end

    function page.SelectView(key)
        state.view = key
        raids:SetShown(key == "raids")
        desc:SetShown(key ~= "raids")
        for _, l in pairs(lists) do l:Hide() end
        if key ~= "raids" then
            listFor(key):Show()
            desc:SetText(key == "keys" and L.ATT_KEYS_DESC or L.ATT_OVERVIEW_DESC)
        else
            layoutRaids()
        end
        page.OnShow()
    end

    page.Search = function(text)
        state.search = text or ""
        page.OnShow()
        if state.view == "raids" then return state.search:find("%S") and page.lastHits or 0 end
        local l = lists[state.view]
        return l and l:ShowFirstHit(state.search) or 0
    end

    page.OnShow = function()
        filter:Refresh()
        ask:SetShown(Attune.CanAskForeign())
        local rows = Attune.Rows()
        if state.view == "raids" then
            page.raidRows = rows
            page.lastHits = page.FillRaid()
        else
            local l = lists[state.view]
            if l then l:SetRows(rows) end
        end
    end
    bar:Select(state.view)
end, { section = "raid", icon = "shield", module = "attune" })

ns.On("LG_PROFILE", function() ns.Debounce("attune-redraw", 1, function() ns.Window.Refresh("attune") end) end)
