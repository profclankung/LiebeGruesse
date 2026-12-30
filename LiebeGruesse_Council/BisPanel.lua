-- The players of the council window, drawn as suggestions, two lines each: rank, spec
-- icon, name and P1 / P2 / P3 tag, under it why it is (or is not) for them; beside it the
-- answer, what they wear, items won in 30 days, the roll, the votes and the Vote button.
-- Under them the folded parts "not answered yet" and "passed". The order comes from the
-- guild's BiS lists with the website's raid night rules (prio → needs it → fewer items
-- tonight → spec weight). Rows of different height in a scroll area (UI.List knows only one).
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council
local Players = {}
ns.CouncilPlayers = Players

local ROW_H, SMALL_H, HEAD_H = 44, 28, 26
local VOTE_W, COUNT_W, PILL_W, WORN_W, WON_W, ROLL_W = 74, 40, 100, 60, 56, 40
local TIGHT = 600         -- below: smaller columns, the roll moves into the second line (Wears always stays)

-- personal setting: the suggestion's order (off: by answer and votes)
function Players.Suggest()
    return ns.Database.Settings().lcSuggest ~= false and ns.Bis ~= nil and ns.Bis.HasData() and true or false
end

---------------------------------------------------------------------------
-- Texts
---------------------------------------------------------------------------
-- the reason: "Needs it · close to BiS" (what they wear has its own column)
local WHY = { p1 = "BIS_WHY_P1", p2 = "BIS_WHY_P2", p3 = "BIS_WHY_P3" }
function Players.Reason(ev, c, s)
    local Bis = ns.Bis
    if not ev then
        return not (c and c.g and c.g[1]) and Theme.HexColor("muted", L.LCX_GEAR_UNKNOWN) or nil
    end
    local text
    if ev.status == "has" then text = Theme.HexColor("good", L.BIS_SUGG_WEARS_IT)
    elseif ev.status == "better" then
        local e = ev.wornEntry
        text = Theme.HexColor("textDim", L.BIS_SUGG_BETTER:format(e and Bis.TierText(Bis.TierOf(e)) or "?"))
    elseif ev.status == "nogear" then
        local info = Council.ResponseInfo(ev.answer, s)
        text = L.BIS_SUGG_NEEDS_NOGEAR:format(info and info.t or "?")
    elseif ev.worn then
        local e = Bis.Best(ev.spec, Bis.ItemId(ev.worn))
        text = e and L.BIS_SUGG_NEEDS_WEARS:format(Bis.TierText(Bis.TierOf(e))) or L.BIS_SUGG_NEEDS
    else text = L.BIS_SUGG_NEEDS_EMPTY end
    local why
    if not ev.hasList then why = L.BIS_WHY_NO_LIST
    elseif WHY[ev.tier] then why = L[WHY[ev.tier]]
    else why = L.BIS_NOT_ON_LIST end
    -- (a quest drop: which reward this is about)
    if ev.reward then why = L.BIS_POP_PIECE:format(ns.Items.NameText("item:" .. ev.reward)) .. " · " .. why end
    return text .. Theme.HexColor("muted", " · ") .. Theme.HexColor("textDim", why)
end

-- what the player wrote with the answer: a light bar of its own under the row, a speech
-- bubble with the number in the item list, and once more beside the award button. Its
-- yellow is its own: the theme's colours already mean answers, tiers and warnings here.
local NOTE_R, NOTE_G, NOTE_B, NOTE_TEXT = 0.96, 0.81, 0.35, "|cfffff3c9"
function Players.Note(c)
    local n = c and type(c.n) == "string" and c.n:gsub("|", "||"):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "") or ""
    return n ~= "" and n or nil
end
function Players.NoteText(text) return NOTE_TEXT .. text .. "|r" end
function Players.NoteGlyph(size)
    local path, dim = Theme.IconFile("message-circle", size)
    return ("|T%s.tga:%d:%d:0:0:%d:%d:0:%d:0:%d:%d:%d:%d|t"):format(path, size, size, dim, dim, dim, dim,
        math.floor(NOTE_R * 255), math.floor(NOTE_G * 255), math.floor(NOTE_B * 255))
end
-- how many who want the item wrote something
function Players.NoteCount(s, i)
    local n = 0
    for _, c in pairs(s.cand[i] or {}) do
        if c.r ~= "pass" and c.r ~= "autopass" and not c.removed and Players.Note(c) then n = n + 1 end
    end
    return n
end

-- the second line: the reason · "+6 ilvl" · "1 item tonight"
function Players.Line(row, s, i, roll)
    local c = row.c
    local parts = { Players.Reason(row.ev, c, s) }
    local level, worst = Items.Level(s.items[i].s), nil
    for _, g in ipairs(c.g or {}) do
        local l = Items.Level(g)
        if l and (not worst or l < worst) then worst = l end
    end
    if level and worst and level ~= worst then
        local d = math.floor(level - worst)
        parts[#parts + 1] = Theme.HexColor(d > 0 and "good" or "bad", L.LCX_ILVL_DIFF:format((d > 0 and "+" or "") .. d))
    end
    local tonight = row.ev and row.ev.tonight
    if not tonight then
        tonight = 0
        for _, it in ipairs(s.items) do if it.awarded and Names.Same(it.awarded, row.key) then tonight = tonight + 1 end end
    end
    if tonight > 0 then parts[#parts + 1] = Theme.HexColor("warn", (tonight == 1 and L.BIS_SUGG_COUNT1 or L.BIS_SUGG_COUNTS):format(tonight)) end
    if roll and c.roll then parts[#parts + 1] = L.LCX_ROLLED:format(tostring(c.roll)) end
    return table.concat(parts, Theme.HexColor("muted", " · "))
end

-- when the player got this item in the loot council: "Received: 23 Dec 2026 · BiS"
function Players.Received(key, item)
    local id = Items.ID(item)
    local last
    for _, r in ipairs(id and Council.AllRecords() or {}) do
        if r.to and Names.Same(r.to, key) and Items.ID(r.i) == id and (not last or (r.t or 0) > (last.t or 0)) then last = r end
    end
    if not last then return nil end
    return L.LCX_RECEIVED:format(date("%d %b %Y", last.t or 0)) .. (last.r and last.r ~= "" and (" · " .. last.r) or "")
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
-- where the columns begin for a width: x.votes, x.roll (nil: no room), x.won, x.worn, x.answer
local function columns(w)
    local tight = w < TIGHT
    local x = { tight = tight, pill = tight and 90 or PILL_W }
    x.votes = w - VOTE_W - COUNT_W
    x.won = x.votes - WON_W
    if not tight then x.roll = x.votes - ROLL_W; x.won = x.roll - WON_W end
    x.worn = x.won - (tight and 56 or WORN_W)
    x.answer = x.worn - x.pill
    return x
end
local function tint(hex)
    return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

local function makeRow(list)
    local opts = list.opts
    local r = CreateFrame("Button", nil, list.body)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.sel = UI.Fill(r, "accent", "BACKGROUND")
    r.sel:SetAllPoints(); r.sel:SetAlpha(0.13)
    r.bar = UI.Fill(r, "accent", "ARTWORK")
    r.bar:SetWidth(2); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT")
    r.hl = UI.Fill(r, "hover", "HIGHLIGHT"); r.hl:SetAllPoints()
    r.rule = UI.Fill(r, "borderDim", "BORDER")
    UI.Hair(r.rule)
    r.rule:SetPoint("BOTTOMLEFT"); r.rule:SetPoint("BOTTOMRIGHT")
    r.n = UI.Text(r, 14, "text", "CENTER", nil, true)
    r.n:SetWidth(22)
    r.n:SetPoint("LEFT", 6, 0)
    r.spec = r:CreateTexture(nil, "ARTWORK")
    r.spec:SetSize(16, 16)
    r.name = UI.Text(r, 12.5, "text", "LEFT", nil, true)
    r.name:SetWordWrap(false); r.name:SetHeight(15)
    r.tag = UI.RoundFill(r, 3)
    r.tag:SetHeight(15)
    r.tag.text = UI.Text(r.tag, 10.5, "text", "CENTER", nil, true)
    r.tag.text:SetPoint("CENTER", 0, 0)
    r.why = UI.Text(r, 11, "text", "LEFT")
    r.why:SetWordWrap(false); r.why:SetHeight(14)
    -- the note under it all (the row grows with it)
    r.note = CreateFrame("Frame", nil, r)
    r.note.bg = r.note:CreateTexture(nil, "BACKGROUND")
    r.note.bg:SetTexture(Theme.WHITE); r.note.bg:SetVertexColor(NOTE_R, NOTE_G, NOTE_B, 0.15)
    r.note.bg:SetAllPoints()
    r.note.bar = r.note:CreateTexture(nil, "ARTWORK")
    r.note.bar:SetTexture(Theme.WHITE); r.note.bar:SetVertexColor(NOTE_R, NOTE_G, NOTE_B, 1)
    r.note.bar:SetPoint("TOPLEFT"); r.note.bar:SetPoint("BOTTOMLEFT"); r.note.bar:SetWidth(3)
    r.note.icon = UI.Text(r.note, 12, "text", "LEFT")
    r.note.icon:SetPoint("LEFT", 11, 0)
    r.note.icon:SetText(Players.NoteGlyph(13))
    r.note.text = UI.Text(r.note, 12.5, "text", "LEFT", nil, true)
    r.note.text:SetPoint("LEFT", 31, 0)
    r.note.text:SetWordWrap(true)
    if r.note.text.SetMaxLines then r.note.text:SetMaxLines(4) end
    r.won = UI.Text(r, 12, "text", "LEFT", nil, true)
    r.roll = UI.Text(r, 12, "text", "LEFT")
    r.pill = UI.RoundFill(r, 3)
    r.pill:SetHeight(18)
    r.pill.text = UI.Text(r.pill, 10, "text", "CENTER", nil, true)
    r.pill.text:SetPoint("CENTER", 0, 0)
    r.warn = UI.Icon(r, "triangle-alert", 12, "warn")
    r.warn:SetPoint("LEFT", r.pill, "RIGHT", 5, 0)
    -- over the triangle: what is wrong
    r.warnHit = CreateFrame("Button", nil, r)
    r.warnHit:SetSize(24, 26)
    r.warnHit:SetPoint("CENTER", r.warn, "CENTER", 0, 0)
    r.warnHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.warnHit:SetScript("OnEnter", function(self) if r.row and opts.onWarn then ns.Safe(opts.onWarn, self, r.row) end end)
    r.warnHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.warnHit:SetScript("OnClick", function(_, button) if r.row then ns.Safe(opts.onClick, r.row, button) end end)
    r.worn = {}
    for k = 1, 2 do
        local b = CreateFrame("Button", nil, r)
        b:SetSize(24, 24)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        Theme.Crop(b.icon)
        b:SetScript("OnEnter", function(self)
            if not self.item then return end
            Items.ShowTooltip(self, self.item)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(Players.Received(r.row.key, self.item) or L.LCX_RECEIVED_NOT, 0.91, 0.76, 0.48, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            if self.item and IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(Items.Link(self.item) or "") end
        end)
        r.worn[k] = b
    end
    r.bare = UI.Text(r, 12, "muted", "LEFT")
    r.bare:SetText("–")
    r.votes = UI.Text(r, 13, "text", "CENTER", nil, true)
    r.votes:SetWidth(COUNT_W - 4)
    -- over the number: who voted
    r.votesHit = CreateFrame("Button", nil, r)
    r.votesHit:SetSize(COUNT_W + 4, 26)
    r.votesHit:SetPoint("CENTER", r.votes, "CENTER", 0, 0)
    r.votesHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.votesHit:SetScript("OnEnter", function(self) if r.row and opts.onVotes then ns.Safe(opts.onVotes, self, r.row) end end)
    r.votesHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.votesHit:SetScript("OnClick", function(_, button) if r.row then ns.Safe(opts.onClick, r.row, button) end end)
    r.vote = UI.Button(r, L.LC_VOTE, VOTE_W - 8, 22, function() if r.row then ns.Safe(opts.onVote, r.row) end end)
    r.vote:SetPoint("RIGHT", -8, 0)
    r.vote:SetFrameLevel(r:GetFrameLevel() + 5)
    r:SetScript("OnClick", function(self, button) if self.row then ns.Safe(opts.onClick, self.row, button) end end)
    r:SetScript("OnEnter", function(self) if self.row and opts.onEnter then ns.Safe(opts.onEnter, self, self.row) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function paint(list, r, row, w)
    local s, i = list.session, list.item
    local card = row.kind == "cand"
    local at = columns(w)
    r.row = row
    -- the note first: with it the row is higher, and what stands in its middle (up) moves up
    local note, up = card and Players.Note(row.c), 0
    r.note:SetShown(note and true or false)
    if note then
        local nw = math.max(80, w - VOTE_W - 40)
        r.note.text:SetWidth(nw - 41)
        r.note.text:SetText(Players.NoteText(note))
        local nh = math.max(24, math.ceil(r.note.text:GetStringHeight() or 14) + 10)
        r.note:SetSize(nw, nh)
        r.note:ClearAllPoints(); r.note:SetPoint("TOPLEFT", 36, -ROW_H)
        up = (nh + 7) / 2
    end
    r:SetHeight((card and ROW_H or SMALL_H) + up * 2)
    r.n:ClearAllPoints(); r.n:SetPoint("LEFT", 6, up)
    r.vote:ClearAllPoints(); r.vote:SetPoint("RIGHT", -8, up)
    r.sel:SetShown(row.selected or false); r.bar:SetShown(row.selected or false)
    r.n:SetText(card and (row.n and tostring(row.n) or "–") or "")
    r.n:SetTextColor(Theme.Color(row.n == 1 and "accent" or "muted"))
    -- Vote, votes, roll, won, worn items, answer
    r.vote:SetShown(card and row.mayVote or false)
    if card and row.mayVote then
        r.vote:SetText(row.mine and (UI.Glyph("check", "accent", 11) .. " " .. L.LCX_VOTED) or L.LC_VOTE)
        if r.vote.SetBackdropBorderColor then r.vote:SetBackdropBorderColor(Theme.Color(row.mine and "accent" or "border")) end
        r.vote:SetEnabled(row.voteOk)
    end
    r.votes:ClearAllPoints(); r.votes:SetPoint("LEFT", at.votes - 2, up)
    r.votesHit:SetShown(card)
    r.votes:SetText(not card and "" or row.hidden and Theme.HexColor("muted", "?")
        or Theme.HexColor(row.mine and "warn" or (row.votes > 0 and "text" or "muted"), tostring(row.votes)))
    r.won:SetShown(card); r.roll:SetShown(card and at.roll ~= nil)
    if card then
        local won = row.ev and row.ev.won30 or Council.WonRecent(row.key, 30) or 0
        r.won:ClearAllPoints(); r.won:SetPoint("LEFT", at.won + 4, up)
        r.won:SetText(Theme.HexColor(won >= 3 and "warn" or (won > 0 and "text" or "muted"), tostring(won)))
        if at.roll then
            r.roll:ClearAllPoints(); r.roll:SetPoint("LEFT", at.roll + 2, up)
            r.roll:SetText(row.c.roll and tostring(row.c.roll) or Theme.HexColor("muted", "–"))
        end
    end
    local x = at.worn
    r.bare:ClearAllPoints(); r.bare:SetPoint("LEFT", x + 6, up)
    r.bare:SetShown(not (row.c.g and row.c.g[1]))
    for k, b in ipairs(r.worn) do
        local g = row.c.g and row.c.g[k]
        b.item = g or nil
        b:SetShown(g and true or false)
        if g then
            b.icon:SetTexture(Items.Icon(g) or 134400)
            b:ClearAllPoints(); b:SetPoint("LEFT", x + (k - 1) * 26, up)
        end
    end
    x = at.answer
    local pr, pg, pb
    if row.kind == "wait" then pr, pg, pb = Theme.Color("warn") else pr, pg, pb = row.info.c[1], row.info.c[2], row.info.c[3] end
    r.pill:ClearAllPoints(); r.pill:SetPoint("LEFT", x, up)
    r.pill:SetBackdropColor(pr, pg, pb, 0.16)
    r.pill.text:SetText(row.kind == "wait" and L.LCX_WAITING or row.info.t)
    r.pill.text:SetTextColor(pr, pg, pb)
    r.pill:SetWidth(math.min(at.pill - 24, math.max(56, math.ceil((r.pill.text:GetStringWidth() or 40) + 14))))
    r.warn:SetShown(row.missed or false); r.warnHit:SetShown(row.missed or false)
    -- the texts on the left
    local left = card and 58 or 36
    local room = math.max(60, x - left - 8)
    local top = -7
    -- the spec as an icon (its name: in the tooltip); not known: the class
    local icon = row.ev and row.ev.spec and ns.Bis.SpecIconFile(row.ev.spec)
    if icon then r.spec:SetTexture(icon); Theme.Crop(r.spec) else ns.SetClassIcon(r.spec, row.c.c) end
    r.spec:SetShown(icon ~= nil or row.c.c ~= nil)
    r.spec:ClearAllPoints(); r.spec:SetPoint("TOPLEFT", left - 22, top + 1)
    r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", left, top)
    r.name:SetText(row.name)
    r.name:SetWidth(0)
    local nameW = math.min(room - (card and 30 or 0), math.ceil(r.name:GetStringWidth() or 80) + 1)
    r.name:SetWidth(nameW)
    local after = left + nameW + 6
    local tier = row.ev and ns.Bis and ns.Bis.TIER_HEX[row.ev.tier] and row.ev.tier ~= "none" and row.ev.tier or nil
    r.tag:SetShown(tier ~= nil and after + 24 < x)
    if tier then
        local tr, tg, tb = tint(ns.Bis.TIER_HEX[tier])
        r.tag:SetBackdropColor(tr, tg, tb, 0.2)
        r.tag.text:SetTextColor(tr, tg, tb)
        r.tag.text:SetText(tier:upper())
        r.tag:SetWidth(24)
        r.tag:ClearAllPoints(); r.tag:SetPoint("TOPLEFT", after, top)
    end
    r.why:SetShown(card)
    if card then
        r.why:ClearAllPoints(); r.why:SetPoint("TOPLEFT", left - 22, -24); r.why:SetWidth(room + 22)
        r.why:SetText(Players.Line(row, s, i, at.roll == nil))
    end
    r:SetAlpha((not card or row.dim) and 0.7 or 1)
end

---------------------------------------------------------------------------
-- The list. opts: onClick(row, button), onVote(row), onEnter(frame, row), onFold(key)
---------------------------------------------------------------------------
function Players.Create(parent, opts)
    local list = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    if list.SetClipsChildren then list:SetClipsChildren(true) end
    list.lgScrolls = true
    list.opts = opts
    UI.Round(list, 3); UI.Skin(list, "panel", "borderDim")
    -- head: what the order means, the columns
    list.head = CreateFrame("Frame", nil, list)
    list.head:SetPoint("TOPLEFT", 1, -1); list.head:SetPoint("TOPRIGHT", -1, -1)
    list.head:SetHeight(HEAD_H)
    local rule = UI.Fill(list.head, "borderDim", "ARTWORK")
    UI.Hair(rule); rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT")
    local function cap(text, align)
        local t = UI.Text(list.head, 10, "muted", align or "LEFT", nil, true)
        t:SetWordWrap(false); t:SetHeight(14)
        t:SetText(text)
        return t
    end
    list.head.order, list.head.answer, list.head.wears, list.head.votes = cap(""), cap(L.LCX_COL_ANSWER), cap(L.LCX_COL_WEARS), cap(L.LC_VOTES)
    list.head.won, list.head.roll = cap(L.LCX_COL_WON), cap(L.LC_ROLL)
    list.scroll, list.body = UI.ScrollArea(list)
    list.scroll:SetPoint("TOPLEFT", 1, -HEAD_H - 1)
    list.scroll:SetPoint("BOTTOMRIGHT", -1, 1)
    if list.scroll.SetClipsChildren then list.scroll:SetClipsChildren(true) end
    local track = list.scroll.bar.track
    if track then
        track:ClearAllPoints()
        track:SetPoint("TOPRIGHT", list.scroll, "TOPRIGHT", -2, 0)
        track:SetPoint("BOTTOMRIGHT", list.scroll, "BOTTOMRIGHT", -2, 0)
    end
    list.empty = UI.Text(list, 12, "muted", "CENTER")
    list.empty:SetPoint("TOP", 0, -HEAD_H - 30)
    list.empty:SetText(L.LC_NO_ANSWERS)
    list.empty:Hide()
    list.lines, list.heads, list.rows = {}, {}, {}

    -- rows: { kind = "cand" | "wait" | "pass", … } and { kind = "fold", fold = key, text, n }
    function list:SetRows(rows, s, i)
        if self.item ~= i or self.session ~= s then self.scroll:SetVerticalScroll(0) end
        self.rows, self.session, self.item = rows, s, i
        self:Draw()
    end
    function list:Draw()
        local w = (self:GetWidth() or 0) - 2
        if w <= 0 then return end
        local cw = w - 8
        local at = columns(cw)
        for key, x in pairs({ votes = at.votes, roll = at.roll or 0, won = at.won, wears = at.worn, answer = at.answer }) do
            self.head[key]:ClearAllPoints(); self.head[key]:SetPoint("LEFT", x, 0)
        end
        self.head.roll:SetShown(at.roll ~= nil)
        local x = at.answer
        self.head.order:ClearAllPoints(); self.head.order:SetPoint("LEFT", 12, 0)
        self.head.order:SetWidth(math.max(40, x - 20))
        self.head.order:SetText(Players.Suggest() and (L.BIS_SUGG .. " · " .. L.BIS_SUGG_ORDER) or L.LCX_COL_PLAYER)
        local y, nl, nh = 0, 0, 0
        for _, row in ipairs(self.rows) do
            local f
            if row.kind == "fold" then
                nh = nh + 1
                f = self.heads[nh]
                if not f then f = ns.CouncilFold.Head(self.body, opts.onFold); self.heads[nh] = f end
                f:Set(row.fold, row.text, row.n)
            else
                nl = nl + 1
                f = self.lines[nl]
                if not f then f = makeRow(self); self.lines[nl] = f end
                paint(self, f, row, cw)
            end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", 0, -y)
            f:SetWidth(cw)
            f:Show()
            y = y + f:GetHeight()
        end
        for k = nl + 1, #self.lines do self.lines[k]:Hide() end
        for k = nh + 1, #self.heads do self.heads[k]:Hide() end
        self.empty:SetShown(#self.rows == 0)
        self.body:SetHeight(math.max(1, y))
        local max = math.max(0, y - (self.scroll:GetHeight() or 0))
        if (self.scroll:GetVerticalScroll() or 0) > max then self.scroll:SetVerticalScroll(max) end
        self.scroll.UpdateBar()
    end
    list:SetScript("OnSizeChanged", function(self) self:Draw() end)
    return list
end
