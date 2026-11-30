-- Speedruns page (Raid tools): guild records / personal bests per dungeon,
-- own runs, boss statistics (pulls, wipes, first try) and the settings.
-- Every record has a share button: guild or party chat, or a copy box for Discord.
local _, ns = ...
local Page = {}
ns.RunsPage = Page
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Runs, Data = ns.Runs, ns.RunsData

local state = { kind = "party", wing = "all", which = "guild", selected = nil, bossKind = "all", bossWhich = "char", invalid = false }
Page.state = state

local function shareMenu(anchor, rec)
    UI.OpenMenu(anchor, {
        { value = "GUILD", text = L.RUN_SHARE_GUILD },
        { value = "PARTY", text = L.RUN_SHARE_PARTY },
        { value = "discord", text = L.RUN_SHARE_DISCORD },
    }, function(v)
        if v == "discord" then Runs.ShowDiscord(rec) else Runs.Post(rec, v) end
    end, 180)
end
Page.ShareMenu = shareMenu

-- badge for runs that do not count; second value: why (tooltip)
local function invalidBadge(rec, size)
    local head, why = Runs.Invalid(rec)
    if not head then return nil end
    return UI.Glyph("x", "bad", size or 11) .. " " .. Theme.HexColor("bad", head), why
end
Page.InvalidBadge = invalidBadge

-- who a group member is for us: "me", "guild" or "guest"
local function memberKind(m)
    if Names.Same(m.k, Names.Me()) then return "me" end
    if ns.Guild.IsMember(m.k) then return "guild" end
    return "guest"
end
Page.MemberKind = memberKind

local function memberClass(m)
    local g = ns.Guild.Find(m.k)
    return m.c or (g and g.class)
end

local function hasMe(rec)
    for _, m in ipairs(rec.g or {}) do if memberKind(m) == "me" then return true end end
    return false
end

local function guildCount(rec)
    local n = 0
    for _, m in ipairs(rec.g or {}) do if memberKind(m) ~= "guest" then n = n + 1 end end
    return n, #(rec.g or {})
end

-- the group in a fixed order: tank, healer, damage; guild members before
-- guests within a role, then by name (every run reads the same way)
local ROLE_ORDER = { T = 1, H = 2, D = 3 }
local KIND_ORDER = { me = 1, guild = 1, guest = 2 }
local function sortedMembers(rec)
    local list = {}
    for _, m in ipairs(rec.g or {}) do list[#list + 1] = { m = m, kind = memberKind(m) } end
    table.sort(list, function(a, b)
        local ra, rb = ROLE_ORDER[a.m.r] or 3, ROLE_ORDER[b.m.r] or 3
        if ra ~= rb then return ra < rb end
        local ka, kb = KIND_ORDER[a.kind], KIND_ORDER[b.kind]
        if ka ~= kb then return ka < kb end
        return tostring(a.m.k) < tostring(b.m.k)
    end)
    return list
end
Page.SortedMembers = sortedMembers

-- one line with the whole group: every member with class icon; guild members
-- in class colour, guests grey, you with an accent star
local function groupLine(rec)
    local out = {}
    for _, e in ipairs(sortedMembers(rec)) do
        local m, kind = e.m, e.kind
        local first = Names.Display(m.k):match("^(%S+)") or Names.Display(m.k)
        local icon = ns.ClassIcon and ns.ClassIcon(memberClass(m), 13) or ""
        local name = kind == "guest" and Theme.HexColor("muted", first) or ns.ColorName(first, memberClass(m))
        if kind == "me" then name = name .. " " .. UI.Glyph("star-filled", "accent", 10) end
        out[#out + 1] = icon .. " " .. name
    end
    return table.concat(out, "    ")
end
Page.GroupLine = groupLine

-- tooltip lines: every member with role and guild / guest mark
local ROLE_NAME = { T = "shield", H = "sparkles", D = "swords" }
local ROLE_ROLE = { T = "lapis", H = "good", D = "bad" }
local function memberTag(kind)
    if kind == "me" then return Theme.HexColor("accent", L.RUN_MEMBER_YOU) end
    if kind == "guild" then return Theme.HexColor("lapis", L.RUN_MEMBER_GUILD) end
    return Theme.HexColor("muted", L.RUN_MEMBER_GUEST)
end
local function groupTip(rec)
    local lines = {}
    for _, e in ipairs(sortedMembers(rec)) do
        local m = e.m
        local g = ns.Guild.Find(m.k)
        lines[#lines + 1] = UI.Glyph(ROLE_NAME[m.r] or "swords", ROLE_ROLE[m.r] or "bad", 12) .. "  "
            .. ns.ColorName(g and g.name or Names.Display(m.k), memberClass(m)) .. "   " .. memberTag(e.kind)
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = Theme.HexColor("muted", L.RUN_GROUP_LEGEND)
    return lines
end

-- rank as a medal: gold, silver, bronze trophy, then the number
local MEDAL = { "tier3", "tier2", "tier1" }
local function rankText(rank, size)
    if MEDAL[rank] then return UI.Glyph("trophy", MEDAL[rank], size or 13) end
    return Theme.HexColor("muted", tostring(rank))
end
Page.RankText = rankText

---------------------------------------------------------------------------
-- Detail card (right side): time, splits, group, share
---------------------------------------------------------------------------
local function buildDetail(parent)
    local d = UI.Panel(parent, "panel", "borderDim")
    UI.Corners(d)
    local scroll, body = UI.ScrollArea(d)
    scroll:SetPoint("TOPLEFT", 14, -14)
    scroll:SetPoint("BOTTOMRIGHT", -12, 12)
    d.kicker = UI.Text(body, 11, "accent", nil, nil, true); d.kicker:SetPoint("TOPLEFT", 0, 0)
    d.kicker:SetWordWrap(false)
    d.time = UI.Text(body, 32, "text", nil, nil, true); d.time:SetPoint("TOPLEFT", 0, -16)
    -- gap to the record (or lead over #2) next to the big time
    d.gap = UI.Text(body, 12, "muted", nil, nil, true); d.gap:SetPoint("BOTTOMLEFT", d.time, "BOTTOMRIGHT", 10, 5)
    d.gap:SetWordWrap(false)
    d.sub = UI.Text(body, 11, "muted"); d.sub:SetPoint("TOPLEFT", 0, -54); d.sub:SetWordWrap(false)
    d.tags = UI.Text(body, 11, "textDim"); d.tags:SetPoint("TOPLEFT", 0, -70); d.tags:SetWordWrap(false)
    d.why = UI.Text(body, 11, "muted"); d.why:SetPoint("TOPLEFT", 0, -86); d.why:SetWordWrap(false)
    d.share = UI.Button(body, L.RUN_SHARE, 96, 24, function(self) if d.rec then shareMenu(self, d.rec) end end, "share-2")
    d.share:SetPoint("TOPRIGHT", 0, 0)
    d.share.tip = { L.RUN_SHARE_TIP }
    -- four small tiles: deaths, guild members, bosses, rank
    d.tiles = {}
    for i = 1, 4 do
        local t = UI.Panel(body, "rowAlt", "borderDim")
        t:SetHeight(48)
        t.value = UI.Text(t, 17, "text", "CENTER", nil, true); t.value:SetPoint("TOP", 0, -7); t.value:SetWordWrap(false)
        t.label = UI.Text(t, 10, "muted", "CENTER", nil, true); t.label:SetPoint("BOTTOM", 0, 7); t.label:SetWordWrap(false)
        d.tiles[i] = t
    end
    d.splitsTitle = UI.Text(body, 12, "bronze", nil, nil, true)
    d.splitsTitle:SetWordWrap(false)
    d.splitsHead = UI.Text(body, 10, "muted", "RIGHT", nil, true)
    d.splitsHead:SetWordWrap(false)
    d.lines = {}
    d.empty = UI.Empty(d, 260)
    d.empty:SetPoint("CENTER")
    local function line(i)
        local l = d.lines[i]
        if l then return l end
        l = CreateFrame("Frame", nil, body)
        l:SetHeight(18)
        l.left = UI.Text(l, 12, "text"); l.left:SetPoint("TOPLEFT", 0, -2); l.left:SetWordWrap(false)
        l.right = UI.Text(l, 12, "text", "RIGHT", nil, true); l.right:SetPoint("TOPRIGHT", 0, -2)
        l.mid = UI.Text(l, 12, "text", "RIGHT", nil, true); l.mid:SetPoint("TOPRIGHT", -58, -2)
        l.seg = UI.Text(l, 11, "muted", "RIGHT"); l.seg:SetPoint("TOPRIGHT", -112, -2)
        -- timeline under a split: the whole run as a track, this boss's part filled
        l.track = UI.Fill(l, "rowAlt", "BACKGROUND")
        l.track:SetPoint("BOTTOMLEFT", 0, 2); l.track:SetPoint("BOTTOMRIGHT", 0, 2); l.track:SetHeight(3)
        l.bar = UI.Fill(l, "accent", "ARTWORK")
        l.bar:SetHeight(3)
        d.lines[i] = l
        return l
    end
    local function place(l, y, w, h)
        l:ClearAllPoints(); l:SetPoint("TOPLEFT", 0, y); l:SetWidth(w); l:SetHeight(h or 18)
        l.seg:SetText(""); l.mid:SetText(""); l.right:SetText("")
        l.left:SetWordWrap(false)
        l.track:Hide(); l.bar:Hide()
        l:Show()
    end
    function d.Show_(rec)
        d.rec = rec
        local has = rec ~= nil
        scroll:SetShown(has)
        d.empty:SetShown(not has)
        if not has then d.empty:Set("flag", L.RUN_PICK, L.RUN_PICK_HINT); return end
        local w = math.max(120, (scroll:GetWidth() or 300) - 6)
        body:SetWidth(w)
        local badge, why = invalidBadge(rec)
        local list = rec.w and Runs.Records(rec.w, "guild") or {}
        local rank = not badge and ns.RunsSync.Rank(rec)
        local kick = rank == 1 and L.RUN_KICK_RECORD or (rank and L.RUN_KICK_RANK:format(rank) or L.RUN_KICK_RUN)
        d.kicker:SetText(ns.Upper(kick .. " · " .. (rec.w and Data.Name(rec.w) or Data.InstanceName(rec.i) or "?")))
        d.kicker:SetWidth(w - 104)
        local final = Runs.Final(rec)
        d.time:SetText(Theme.HexColor(rank == 1 and "tier3" or "text", Runs.Format(final)))
        -- gap: behind the record, or the lead over the next run
        local gap = ""
        if not badge and list[1] then
            if list[1].id == rec.id then
                if list[2] then gap = Theme.HexColor("good", L.RUN_AHEAD:format(Runs.Format(Runs.Final(list[2]) - final))) end
            else
                gap = Theme.HexColor("muted", L.RUN_BEHIND:format(Runs.Format(final - Runs.Final(list[1]))))
            end
        end
        d.gap:SetText(gap)
        local pen = Runs.Penalty()
        d.sub:SetText(L.RUN_DETAIL_SUB:format(Runs.Format(rec.raw), rec.d or 0, pen, ns.Date(rec.t), rec.v or "?"))
        d.sub:SetWidth(w)
        local tags = {}
        tags[#tags + 1] = badge or (UI.Glyph("check", "good", 11) .. " " .. Theme.HexColor("good", L.RUN_TAG_VERIFIED))
        if (rec.d or 0) == 0 then tags[#tags + 1] = Theme.HexColor("good", L.RUN_TAG_FLAWLESS) end
        if hasMe(rec) then tags[#tags + 1] = UI.Glyph("star-filled", "accent", 10) .. " " .. Theme.HexColor("accent", L.RUN_TAG_YOU) end
        d.tags:SetText(table.concat(tags, Theme.HexColor("muted", "  ·  ")))
        d.tags:SetWidth(w)
        d.why:SetText(why or ""); d.why:SetWidth(w)
        d.share:SetShown(rec.w ~= nil)

        -- tiles
        local y = why and -106 or -92
        local guildies, size = guildCount(rec)
        local need = rec.w and Data.Missing(rec.w, rec.s) or {}
        local kills = #(rec.s or {})
        local tiles = {
            { Theme.HexColor((rec.d or 0) == 0 and "good" or "warn", tostring(rec.d or 0)), L.RUN_TILE_DEATHS },
            { Theme.HexColor(guildies == size and "good" or "lapis", guildies .. "/" .. size), L.RUN_TILE_GUILD },
            { Theme.HexColor(#need == 0 and "good" or "bad", kills .. "/" .. (kills + #need)), L.RUN_TILE_BOSSES },
            { rank and (rankText(rank, 12) .. " " .. Theme.HexColor(rank == 1 and "tier3" or "text", "#" .. rank)) or Theme.HexColor("muted", "–"),
              rank and L.RUN_TILE_RANK_OF:format(#list) or L.RUN_TILE_RANK },
        }
        local gapX = 6
        local tw = (w - gapX * 3) / 4
        for i, t in ipairs(d.tiles) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", (i - 1) * (tw + gapX), y)
            t:SetWidth(tw)
            t.value:SetText(tiles[i][1]); t.value:SetWidth(tw - 6)
            t.label:SetText(ns.Upper(tiles[i][2])); t.label:SetWidth(tw - 6)
        end
        y = y - 48 - 16

        -- splits against the next better run (the record against #2; other runs against the record)
        local cmp
        for i, o in ipairs(list) do if o.id == rec.id then cmp = list[i - 1] or list[i + 1]; break end end
        cmp = cmp or (list[1] ~= nil and list[1].id ~= rec.id and list[1]) or nil
        d.splitsTitle:ClearAllPoints(); d.splitsTitle:SetPoint("TOPLEFT", 0, y)
        d.splitsTitle:SetText(ns.Upper(L.RUN_SPLITS) .. (cmp and Theme.HexColor("muted", "   " .. L.RUN_VS:format(Runs.Format(Runs.Final(cmp)))) or ""))
        d.splitsTitle:SetWidth(w - 170)
        d.splitsHead:ClearAllPoints(); d.splitsHead:SetPoint("TOPRIGHT", 0, y - 1)
        d.splitsHead:SetText(ns.Upper(L.RUN_SPLIT_COLS))
        d.splitsHead:SetWidth(170)
        y = y - 22
        local total = rec.raw or 0
        for _, sp in ipairs(rec.s or {}) do total = math.max(total, sp.s or 0) end
        total = math.max(1, total)
        local n, prev, prevCmp = 0, 0, 0
        for _, sp in ipairs(rec.s or {}) do
            n = n + 1
            local l = line(n)
            place(l, y, w, 24)
            local s = sp.s or 0
            l.left:SetText(UI.Glyph("check", "good", 12) .. " " .. Data.BossName(sp.b or "?")); l.left:SetWidth(w - 170)
            l.seg:SetText("+" .. Runs.Format(s - prev))
            l.mid:SetText(Runs.Format(s))
            local other = cmp and Runs.SplitOf(cmp, sp.b)
            local role = "accent"
            if other then
                local dv = s - other
                l.right:SetText(Theme.HexColor(dv <= 0 and "good" or "bad", Runs.Delta(dv)))
                -- this boss's part faster or slower than in the other run
                role = (s - prev) <= (other - prevCmp) and "good" or "bad"
                prevCmp = other
            end
            -- timeline: this boss's part of the whole run
            local x1, x2 = prev / total * w, s / total * w
            l.track:Show()
            l.bar:ClearAllPoints()
            l.bar:SetPoint("BOTTOMLEFT", x1, 2)
            l.bar:SetWidth(math.max(2, x2 - x1))
            local r, g, b = Theme.Color(role)
            l.bar:SetVertexColor(r, g, b, 1)
            l.bar:Show()
            prev = s
            y = y - 25
        end
        -- required bosses still missing
        for _, b in ipairs(need) do
            n = n + 1
            local l = line(n)
            place(l, y, w)
            l.left:SetText(UI.Glyph("x", "bad", 12) .. " " .. Theme.HexColor("muted", Data.BossName(b))); l.left:SetWidth(w - 170)
            l.mid:SetText(Theme.HexColor("muted", "–"))
            y = y - 19
        end
        y = y - 12
        n = n + 1
        local head = line(n)
        place(head, y, w)
        head.left:SetText(Theme.HexColor("bronze", ns.Upper(L.RUN_GROUP)) .. "   "
            .. Theme.HexColor("muted", L.RUN_TAG_GUILD:format(guildies, size))); head.left:SetWidth(w - 170)
        -- own columns: who (You / Guild / Guest), Ø DPS, Ø HPS – numbers right-aligned
        head.seg:SetText("")
        head.mid:SetText(Theme.HexColor("muted", L.RUN_COL_DPS))
        head.right:SetText(Theme.HexColor("muted", L.RUN_COL_HPS))
        y = y - 22
        local anyMeter = false
        for _, e in ipairs(sortedMembers(rec)) do
            local m, kind = e.m, e.kind
            n = n + 1
            local l = line(n)
            place(l, y, w, 20)
            local g = ns.Guild.Find(m.k)
            local name = g and g.name or Names.Display(m.k)
            name = kind == "guest" and Theme.HexColor("muted", Names.Display(name)) or ns.ColorName(name, memberClass(m))
            if kind == "me" then name = name .. " " .. UI.Glyph("star-filled", "accent", 10) end
            l.left:SetText(UI.Glyph(ROLE_NAME[m.r] or "swords", ROLE_ROLE[m.r] or "bad", 12) .. "  "
                .. (ns.ClassIcon and ns.ClassIcon(memberClass(m), 13) or "") .. " " .. name)
            l.left:SetWidth(w - 170)
            l.seg:SetText(memberTag(kind))
            local function num(v)
                if not v then return Theme.HexColor("muted", "–") end
                anyMeter = true
                return Theme.HexColor(v > 0 and "text" or "muted", tostring(math.floor(v)))
            end
            l.mid:SetText(num(m.dps))
            l.right:SetText(num(m.hps))
            y = y - 21
        end
        n = n + 1
        local note = line(n)
        place(note, y - 4, w)
        local noteText = not ns.RunsMeter.Available() and not anyMeter and L.RUN_NO_METER or (anyMeter and L.RUN_METER_NOTE or "")
        -- the note may take two lines
        note:SetHeight(32)
        note.left:SetWordWrap(true)
        note.left:SetText(Theme.HexColor("muted", noteText)); note.left:SetWidth(w)
        y = y - 40
        for i = n + 1, #d.lines do d.lines[i]:Hide() end
        body:SetHeight(-y + 8)
        if scroll.UpdateBar then scroll.UpdateBar() end
    end
    d:SetScript("OnSizeChanged", function() if d.rec then d.Show_(d.rec) end end)
    return d
end

---------------------------------------------------------------------------
-- Card view of the leaderboard: one card per instance with the record (time,
-- deaths, guild share, date, group) and places 2 and 3; "All runs" opens the
-- table of that instance. h = { select = fn(rec), open = fn(wing), selected = fn() -> id }
---------------------------------------------------------------------------
local CARD_H, CARD_GAP, CARD_MIN_W = 208, 12, 270
local function buildCards(parent, h)
    local f = CreateFrame("Frame", nil, parent)
    local scroll, body = UI.ScrollArea(f)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    f.empty = UI.Empty(f, 380)
    f.empty:SetPoint("TOP", 0, -40)
    f.empty:Hide()
    local pool = {}
    local function hide() GameTooltip:Hide() end

    local function rankLine(c, i)
        local b = c.ranks[i]
        if b then return b end
        b = CreateFrame("Button", nil, c)
        b:SetHeight(20)
        b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
        b.left = UI.Text(b, 12, "text"); b.left:SetPoint("LEFT", 4, 0); b.left:SetWordWrap(false)
        b.right = UI.Text(b, 11, "muted", "RIGHT"); b.right:SetPoint("RIGHT", -4, 0); b.right:SetWordWrap(false)
        b:SetScript("OnClick", function(self) if self.rec then h.select(self.rec) end end)
        b:SetScript("OnEnter", function(self)
            if self.rec then UI.Tooltip(self, Runs.Format(Runs.Final(self.rec)) .. "  ·  " .. ns.Date(self.rec.t), groupTip(self.rec)) end
        end)
        b:SetScript("OnLeave", hide)
        c.ranks[i] = b
        return b
    end

    local function card(i)
        local c = pool[i]
        if c then return c end
        c = CreateFrame("Button", nil, body, "BackdropTemplate")
        UI.Skin(c, "rowAlt", "borderDim")
        c:SetHeight(CARD_H)
        c.hl = UI.Fill(c, "hover", "HIGHLIGHT"); c.hl:SetAllPoints()
        c.bar = UI.Fill(c, "tier3", "ARTWORK")
        c.bar:SetPoint("TOPLEFT", 1, -1); c.bar:SetPoint("TOPRIGHT", -1, -1); c.bar:SetHeight(2)
        c.title = UI.Text(c, 13, "text", nil, nil, true); c.title:SetPoint("TOPLEFT", 14, -14); c.title:SetWordWrap(false)
        c.count = UI.Text(c, 11, "muted", "RIGHT"); c.count:SetPoint("TOPRIGHT", -14, -15); c.count:SetWordWrap(false)
        -- trophy as its own texture: an inline icon in a big font grows with the font
        c.trophy = UI.Icon(c, "trophy", 22, "tier3")
        c.trophy:SetPoint("TOPLEFT", 14, -40)
        c.time = UI.Text(c, 26, "tier3", nil, nil, true); c.time:SetPoint("LEFT", c.trophy, "RIGHT", 8, 0); c.time:SetWordWrap(false)
        c.meta = UI.Text(c, 11, "muted"); c.meta:SetPoint("TOPLEFT", 14, -72); c.meta:SetWordWrap(false)
        -- the group in a fixed grid (no line break between icon and name)
        c.members = {}
        c.line = UI.Fill(c, "borderDim", "ARTWORK"); c.line:SetHeight(1)
        c.line:SetPoint("TOPLEFT", 14, -128); c.line:SetPoint("TOPRIGHT", -14, -128)
        c.none = UI.Text(c, 11, "muted"); c.none:SetPoint("TOPLEFT", 14, -140); c.none:SetWordWrap(false)
        c.more = CreateFrame("Button", nil, c)
        c.more:SetSize(150, 20); c.more:SetPoint("BOTTOMRIGHT", -12, 8)
        c.more.text = UI.Text(c.more, 11, "accent", "RIGHT"); c.more.text:SetAllPoints()
        c.more:SetScript("OnClick", function() if c.wing then h.open(c.wing) end end)
        c.more:SetScript("OnEnter", function(self) UI.Tooltip(self, c.titleText or "", { L.RUN_CARD_ALL_TIP }) end)
        c.more:SetScript("OnLeave", hide)
        c.ranks = {}
        c:SetScript("OnClick", function(self) if self.best then h.select(self.best) end end)
        c:SetScript("OnEnter", function(self)
            if self.best then UI.Tooltip(self, (self.titleText or "") .. "  ·  " .. Runs.Format(Runs.Final(self.best)), groupTip(self.best)) end
        end)
        c:SetScript("OnLeave", hide)
        pool[i] = c
        return c
    end

    -- groups: { { key, name, recs = { best first } } }
    function f.SetData(groups, emptyTitle, emptyHint)
        f.groups = groups
        local W = math.max(200, scroll:GetWidth() or 600)
        body:SetWidth(W)
        local cols = math.max(1, math.floor((W + CARD_GAP) / (CARD_MIN_W + CARD_GAP)))
        local cw = (W - CARD_GAP * (cols - 1)) / cols
        local sel = h.selected()
        for i, g in ipairs(groups) do
            local c = card(i)
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", col * (cw + CARD_GAP), -row * (CARD_H + CARD_GAP))
            c:SetWidth(cw)
            local best = g.recs[1]
            c.best, c.wing, c.titleText = best, g.key, g.name
            c.title:SetText(ns.Upper(g.name)); c.title:SetWidth(cw - 110)
            c.count:SetText((#g.recs == 1 and L.RUN_HEAD_ONE or L.RUN_HEAD_COUNT):format(#g.recs))
            c.time:SetText(Runs.Format(Runs.Final(best)))
            local n, size = guildCount(best)
            c.meta:SetText(table.concat({
                Theme.HexColor((best.d or 0) == 0 and "good" or "warn", L.RUN_DEATHS_N:format(best.d or 0)),
                Theme.HexColor(n == size and "good" or "lapis", L.RUN_TAG_GUILD:format(n, size)),
                Theme.HexColor("muted", ns.Date(best.t)),
            }, Theme.HexColor("muted", "  ·  ")))
            c.meta:SetWidth(cw - 28)
            -- group grid: 3 columns on wide cards, else 2; two rows, "+N" when more
            local gcols = cw >= 300 and 3 or 2
            local colW = (cw - 28) / gcols
            local slots = gcols * 2
            local list = sortedMembers(best)
            for k = 1, math.max(#c.members, math.min(#list, slots)) do
                local fs = c.members[k]
                if not fs then
                    fs = UI.Text(c, 12, "text"); fs:SetWordWrap(false)
                    c.members[k] = fs
                end
                if k <= slots and list[k] then
                    fs:ClearAllPoints()
                    fs:SetPoint("TOPLEFT", 14 + ((k - 1) % gcols) * colW, -92 - math.floor((k - 1) / gcols) * 18)
                    fs:SetWidth(colW - 6)
                    if k == slots and #list > slots then
                        fs:SetText(Theme.HexColor("muted", L.RUN_CARD_MORE:format(#list - slots + 1)))
                    else
                        local m, kind = list[k].m, list[k].kind
                        local first = Names.Display(m.k):match("^(%S+)") or Names.Display(m.k)
                        local name = kind == "guest" and Theme.HexColor("muted", first) or ns.ColorName(first, memberClass(m))
                        if kind == "me" then name = name .. " " .. UI.Glyph("star-filled", "accent", 10) end
                        fs:SetText((ns.ClassIcon and ns.ClassIcon(memberClass(m), 13) or "") .. " " .. name)
                    end
                    fs:Show()
                else
                    fs:Hide()
                end
            end
            local here = sel == best.id
            for k = 2, 3 do
                local r = g.recs[k]
                local b = rankLine(c, k - 1)
                if r then
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 10, -136 - (k - 2) * 22)
                    b:SetPoint("RIGHT", c, "RIGHT", -10, 0)
                    b.rec = r
                    if sel == r.id then here = true end
                    b.left:SetText(rankText(k, 12) .. "  " .. Theme.HexColor(sel == r.id and "accent" or "text", Runs.Format(Runs.Final(r)))
                        .. "   " .. Theme.HexColor("muted", "+" .. Runs.Format(Runs.Final(r) - Runs.Final(best))))
                    local gn, gs = guildCount(r)
                    b.right:SetText(Theme.HexColor(gn == gs and "good" or "lapis", gn .. "/" .. gs) .. Theme.HexColor("muted", "   " .. date("%d.%m.", r.t or 0)))
                    b:Show()
                else
                    b:Hide()
                end
            end
            c.none:SetText(L.RUN_CARD_NONE)
            c.none:SetShown(#g.recs < 2)
            c.more.text:SetText(L.RUN_CARD_ALL:format(#g.recs) .. " " .. UI.Glyph("chevron-right", "accent", 10))
            c:SetBackdropBorderColor(Theme.Color(here and "accent" or "borderDim"))
            c:Show()
        end
        for i = #groups + 1, #pool do pool[i]:Hide() end
        body:SetHeight(math.max(1, math.ceil(#groups / cols) * (CARD_H + CARD_GAP)))
        if scroll.UpdateBar then scroll.UpdateBar() end
        f.empty:SetShown(#groups == 0)
        if #groups == 0 then f.empty:Set("flag", emptyTitle or L.RUN_EMPTY, emptyHint or L.RUN_EMPTY_HINT) end
    end
    f:SetScript("OnSizeChanged", function() if f.groups and f:IsShown() then f.SetData(f.groups) end end)
    return f
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
UI.AddPage("runs", L.PAGE_RUNS, 52, function(content, page)
    local tabs = {}
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -38)
    holder:SetPoint("BOTTOMRIGHT")

    -- detail card for leaderboard and own runs
    local DETAIL_W = 340
    local main = CreateFrame("Frame", nil, holder)
    main:SetAllPoints()
    local detail = buildDetail(main)
    detail:SetPoint("TOPRIGHT", 0, -32)
    detail:SetPoint("BOTTOMRIGHT")
    detail:SetWidth(DETAIL_W)
    local area = CreateFrame("Frame", nil, main)
    area:SetPoint("TOPLEFT", 0, -32)
    area:SetPoint("BOTTOMRIGHT", detail, "BOTTOMLEFT", -12, 0)
    -- narrow: the detail gets less room
    main:SetScript("OnSizeChanged", function(self, w)
        detail:SetWidth((w or 900) < 760 and 270 or DETAIL_W)
    end)
    local function select(rec) state.selected = rec and rec.id or nil; detail.Show_(rec) end

    ---------------------------------------------------------------------
    -- Leaderboard
    ---------------------------------------------------------------------
    local lb = CreateFrame("Frame", nil, area)
    lb:SetAllPoints()
    local chips = UI.FilterChips(main, {
        { value = "party", text = L.RUN_DUNGEONS, icon = "castle" },
        { value = "raid", text = L.RUN_RAIDS, icon = "crown" },
    }, function() return state.kind end, function(v) state.kind = v; state.wing = "all"; page.OnShow() end)
    chips:SetPoint("TOPLEFT")
    chips:SetWidth(210)
    local wings = UI.Dropdown(main, 220, function()
        local items = { { value = "all", text = L.RUN_ALL_WINGS } }
        for _, d in ipairs(Data.LIST) do if d.kind == state.kind then items[#items + 1] = { value = d.key, text = d.name } end end
        return items
    end, function() return state.wing end, function(v) state.wing = v; page.OnShow() end)
    wings:SetPoint("TOPLEFT", chips, "TOPRIGHT", 10, 0)
    local whichSeg = UI.Segmented(main, 220, { { value = "guild", text = L.RUN_GUILD_RECORDS }, { value = "pb", text = L.RUN_PERSONAL } },
        function() return state.which end, function(v) state.which = v; page.OnShow() end)
    whichSeg:SetPoint("TOPLEFT", wings, "TOPRIGHT", 10, 0)
    local showInvalid = UI.Check(main, L.RUN_SHOW_INVALID, function() return state.invalid end,
        function(v) state.invalid = v; page.OnShow() end, L.RUN_SHOW_INVALID_TIP)
    showInvalid:SetPoint("LEFT", whichSeg, "RIGHT", 12, 0)
    local info = UI.Text(main, 11, "muted", "RIGHT")
    info:SetPoint("TOPRIGHT", 0, -6)
    info:SetWordWrap(false)
    -- table or cards (kept in the settings)
    local function view() return Runs.Settings().lbView == "cards" and "cards" or "table" end
    local viewSeg = UI.Segmented(main, 130, { { value = "table", text = L.RUN_VIEW_TABLE }, { value = "cards", text = L.RUN_VIEW_CARDS } },
        view, function(v) Runs.Settings().lbView = v; state.backView = nil; page.OnShow() end)
    viewSeg:SetPoint("TOPRIGHT")
    info:ClearAllPoints()
    info:SetPoint("TOPRIGHT", viewSeg, "TOPLEFT", -12, -6)

    -- one instance open (header click, "All runs" on a card or the dropdown): a way back
    local backBar = CreateFrame("Frame", nil, lb)
    backBar:SetPoint("TOPLEFT"); backBar:SetPoint("TOPRIGHT"); backBar:SetHeight(28)
    local back = UI.Button(backBar, L.RUN_BACK, 150, 26, function()
        state.wing = "all"
        if state.backView then Runs.Settings().lbView = state.backView; state.backView = nil end
        page.OnShow()
    end, "chevron-right")
    -- the chevron points left
    if back.icon then back.icon:SetTexCoord(1, 0, 0, 1) end
    back:SetPoint("LEFT")
    back.tip = { L.RUN_BACK_TIP }
    local crumb = UI.Text(backBar, 15, "text", nil, nil, true)
    crumb:SetPoint("LEFT", back, "RIGHT", 14, 0)
    crumb:SetWordWrap(false)
    local crumbSub = UI.Text(backBar, 11, "muted")
    crumbSub:SetPoint("LEFT", crumb, "RIGHT", 10, -1)
    crumbSub:SetWordWrap(false)

    local function fitTop()
        local w = main:GetWidth() or 900
        local used = 210 + 10 + 220 + 10 + 220 + 14 + 142
        local check = lb:IsShown() and w - used > showInvalid:GetWidth() + 12
        showInvalid:SetShown(check)
        if check then used = used + showInvalid:GetWidth() + 12 end
        info:SetWidth(math.max(1, w - used))
        info:SetShown(w - used > 120)
        whichSeg:SetShown(w > 560)
    end
    main:HookScript("OnSizeChanged", fitTop)

    -- grouped: a section row per instance (tinted band: name and number of runs;
    -- click opens only this instance), its runs below with a medal, the group in role
    -- order (guild members in class colour, guests grey), deaths, guild share,
    -- date, time and the gap to the record
    local lbListRefresh
    local lbList = UI.List(lb, {
        rowHeight = 30, noSort = true,
        rowMark = function(r) if r.kind == "head" then return "text", 0.06, true end end,
        columns = {
            { key = "rank", title = "#", width = 40, align = "CENTER",
              text = function(r)
                  if r.kind == "head" then return UI.Glyph(state.wing == r.wing and "chevron-down" or "chevron-right", "muted", 12) end
                  if r.invalid then return UI.Glyph("x", "bad", 12) end
                  return rankText(r.rank)
              end },
            { key = "run", title = L.RUN_COL_GROUP, flex = true, minWidth = 200,
              text = function(r)
                  if r.kind == "head" then
                      return Theme.HexColor("text", ns.Upper(r.name)) .. "    "
                          .. Theme.HexColor("muted", (r.count == 1 and L.RUN_HEAD_ONE or L.RUN_HEAD_COUNT):format(r.count))
                  end
                  local line = groupLine(r.rec)
                  if r.invalid then line = invalidBadge(r.rec, 10) .. "   " .. line end
                  return line
              end },
            { key = "deaths", title = L.RUN_COL_DEATHS, width = 62, align = "CENTER", optional = 2,
              text = function(r)
                  if r.kind == "head" then return "" end
                  return Theme.HexColor((r.rec.d or 0) == 0 and "good" or "warn", tostring(r.rec.d or 0))
              end },
            { key = "guild", title = L.RUN_COL_GUILD, width = 58, align = "CENTER", optional = 3,
              text = function(r)
                  if r.kind == "head" then return "" end
                  local n, size = guildCount(r.rec)
                  return Theme.HexColor(n == size and "good" or "lapis", n .. "/" .. size)
              end },
            { key = "date", title = L.RUN_COL_DATE, width = 64, align = "CENTER", optional = 4,
              text = function(r)
                  if r.kind == "head" then return "" end
                  return Theme.HexColor("muted", date("%d.%m.", r.rec.t or 0))
              end },
            { key = "time", title = L.RUN_COL_TIME, width = 80, align = "RIGHT",
              text = function(r)
                  if r.kind == "head" then return "" end
                  local role = r.invalid and "muted" or (r.rank == 1 and "tier3" or "text")
                  return Theme.HexColor(role, Runs.Format(Runs.Final(r.rec)))
              end },
            { key = "gap", title = L.RUN_COL_GAP, width = 78, align = "RIGHT", optional = 1,
              text = function(r)
                  if r.kind == "head" or r.invalid or not r.best then return "" end
                  if r.rank == 1 then return Theme.HexColor("tier3", L.RUN_GAP_RECORD) end
                  return Theme.HexColor("muted", "+" .. Runs.Format(Runs.Final(r.rec) - Runs.Final(r.best)))
              end },
            { key = "share", title = "", width = 40, align = "CENTER", noHighlight = true,
              text = function(r) return r.kind == "run" and UI.Glyph("share-2", "textDim", 12) or "" end,
              onClick = function(r, _, cell) if r.kind == "run" then shareMenu(cell, r.rec) end end,
              tip = function(r) if r.kind == "run" then return L.RUN_SHARE, { L.RUN_SHARE_TIP } end end },
        },
        onClick = function(r)
            if r.kind == "head" then
                -- header: only this instance (top 10), or back to all
                state.wing = state.wing == r.wing and "all" or r.wing
                state.backView = nil
                page.OnShow()
                return
            end
            select(r.rec); lbListRefresh()
        end,
        onEnter = function(frame, r)
            if r.kind == "head" then
                UI.Tooltip(frame, r.name, { state.wing == r.wing and L.RUN_HEAD_TIP_ALL or L.RUN_HEAD_TIP })
                return
            end
            local head, why = Runs.Invalid(r.rec)
            local lines = groupTip(r.rec)
            if head then table.insert(lines, 1, Theme.HexColor("bad", head) .. "  " .. Theme.HexColor("muted", why or "")) end
            UI.Tooltip(frame, Data.Name(r.rec.w) .. "  ·  " .. Runs.Format(Runs.Final(r.rec)), lines)
        end,
        isSelected = function(r) return r.kind == "run" and state.selected == r.rec.id end,
        searchText = function(r)
            if r.kind == "head" then return r.name end
            local parts = { Data.Name(r.rec.w) }
            for _, m in ipairs(r.rec.g or {}) do parts[#parts + 1] = Names.Display(m.k) end
            return table.concat(parts, " ")
        end,
    })
    lbList:SetEmptyText(L.RUN_EMPTY, L.RUN_EMPTY_HINT, "flag")
    lbListRefresh = function() lbList:Draw() end
    local cards = buildCards(lb, {
        select = function(rec) select(rec); lb.Refresh() end,
        open = function(wing)
            state.backView = view()
            Runs.Settings().lbView = "table"
            state.wing = wing
            page.OnShow()
        end,
        selected = function() return state.selected end,
    })
    local function placeBody(top)
        for _, f in ipairs({ lbList, cards }) do
            f:ClearAllPoints(); f:SetPoint("TOPLEFT", 0, top); f:SetPoint("BOTTOMRIGHT")
        end
    end
    placeBody(0)

    -- instances of the current filter with their ranked and invalid runs
    local function collect()
        local list = {}
        for _, d in ipairs(Data.LIST) do
            if d.kind == state.kind and (state.wing == "all" or state.wing == d.key) then list[#list + 1] = d end
        end
        table.sort(list, function(a, b) return Data.Name(a.key) < Data.Name(b.key) end)
        local groups = {}
        for _, d in ipairs(list) do
            local recs = Runs.Records(d.key, state.which)
            local invalids = state.invalid and Runs.Invalids(d.key, state.which) or {}
            if #recs > 0 or #invalids > 0 then
                groups[#groups + 1] = { key = d.key, name = Data.Name(d.key), recs = recs, invalids = invalids }
            end
        end
        return groups
    end
    local function cardText(g)
        local parts = { g.name }
        for i = 1, math.min(3, #g.recs) do
            for _, m in ipairs(g.recs[i].g or {}) do parts[#parts + 1] = Names.Display(m.k) end
        end
        return table.concat(parts, " ")
    end

    function lb.Refresh()
        chips:Show(); wings:Show(); whichSeg:Show(); viewSeg:Show(); fitTop()
        chips:Refresh(); wings:Refresh(); whichSeg:Refresh(); showInvalid:Refresh(); viewSeg:Refresh()
        local asCards = view() == "cards"
        -- invalid runs only in the table
        if asCards then showInvalid:Hide() end
        local one = state.wing ~= "all"
        backBar:SetShown(one)
        if one then
            crumb:SetText(ns.Upper(Data.Name(state.wing)))
            crumbSub:SetText(L.RUN_BACK_SUB)
        end
        placeBody(one and -36 or 0)
        local groups = collect()
        local pen = Runs.Penalty()
        info:SetText(pen > 0 and L.RUN_PENALTY_INFO:format(pen) or L.RUN_NO_PENALTY_INFO)
        local first, sel
        local function seen(rec)
            first = first or rec
            if rec.id == state.selected then sel = rec end
        end
        lbList:SetShown(not asCards)
        cards:SetShown(asCards)
        if asCards then
            -- page search: only matching cards
            local q = page.query
            if q and not q:find("%S") then q = nil end
            local shown = {}
            for _, g in ipairs(groups) do
                if #g.recs > 0 and (not q or ns.SearchMatch(cardText(g), q)) then
                    shown[#shown + 1] = g
                    for i = 1, math.min(3, #g.recs) do seen(g.recs[i]) end
                end
            end
            lb.cardHits = #shown
            cards.SetData(shown, q and L.RUN_CARD_NOHIT or nil, q and "" or nil)
        else
            local rows = {}
            local limit = one and 10 or 3
            for _, g in ipairs(groups) do
                rows[#rows + 1] = { kind = "head", key = "h:" .. g.key, wing = g.key, name = g.name, count = #g.recs }
                for i, rec in ipairs(g.recs) do
                    if i > limit then break end
                    rows[#rows + 1] = { kind = "run", key = rec.id, rank = i, rec = rec, best = g.recs[1] }
                    seen(rec)
                end
                -- runs that do not count: below the ranked ones, without a rank
                for i, rec in ipairs(g.invalids) do
                    if i > limit then break end
                    rows[#rows + 1] = { kind = "run", key = "x:" .. tostring(rec.id), rec = rec, invalid = true }
                    seen(rec)
                end
            end
            lbList:SetRows(rows)
        end
        detail.Show_(sel or first)
        if not sel and first then state.selected = first.id end
    end
    tabs.lb = lb

    ---------------------------------------------------------------------
    -- My runs
    ---------------------------------------------------------------------
    local mine = CreateFrame("Frame", nil, area)
    mine:SetAllPoints()
    local mineList
    mineList = UI.List(mine, {
        sortKey = "date", sortDesc = true, rowHeight = 26,
        columns = {
            { key = "date", title = L.RUN_COL_DATE, width = 110, defaultDesc = true,
              text = function(r) return Theme.HexColor("muted", ns.Date(r.rec.t)) end, sort = function(r) return r.rec.t or 0 end },
            { key = "wing", title = L.RUN_COL_DUNGEON, flex = true, minWidth = 140,
              text = function(r) return r.rec.w and Data.Name(r.rec.w) or (Data.InstanceName(r.rec.i) or tostring(r.rec.i)) end },
            { key = "time", title = L.RUN_COL_TIME, width = 74, align = "RIGHT",
              text = function(r) return Runs.Format(Runs.Final(r.rec)) end, sort = function(r) return Runs.Final(r.rec) end },
            { key = "deaths", title = L.RUN_COL_DEATHS, width = 60, align = "CENTER", optional = 2,
              text = function(r) return tostring(r.rec.d or 0) end, sort = function(r) return r.rec.d or 0 end },
            { key = "group", title = L.RUN_COL_GROUP, width = 220, optional = 3, noHighlight = true,
              text = function(r) return groupLine(r.rec) end },
            { key = "status", title = L.RUN_COL_STATUS, width = 110, optional = 1,
              text = function(r)
                  local badge = invalidBadge(r.rec)
                  if badge then return badge end
                  if r.pb then return Theme.HexColor("gold", L.RUN_TAG_PB) end
                  return Theme.HexColor("good", L.RUN_TAG_VERIFIED)
              end },
            { key = "share", title = "", width = 30, align = "CENTER", noHighlight = true,
              text = function(r) return r.rec.w and UI.Glyph("share-2", "textDim", 12) or "" end,
              onClick = function(r, _, cell) if r.rec.w then shareMenu(cell, r.rec) end end,
              tip = function(r) if r.rec.w then return L.RUN_SHARE, { L.RUN_SHARE_TIP } end end },
        },
        onClick = function(r) select(r.rec); mineList:Draw() end,
        onEnter = function(frame, r)
            local head, why = Runs.Invalid(r.rec)
            local lines = groupTip(r.rec)
            if head then table.insert(lines, 1, Theme.HexColor("bad", head) .. "  " .. Theme.HexColor("muted", why or "")) end
            UI.Tooltip(frame, (r.rec.w and Data.Name(r.rec.w) or "?") .. "  ·  " .. Runs.Format(Runs.Final(r.rec)), lines)
        end,
        isSelected = function(r) return state.selected == r.rec.id end,
    })
    mineList:SetAllPoints()
    mineList:SetEmptyText(L.RUN_MINE_EMPTY, L.RUN_MINE_HINT, "timer")
    function mine.Refresh()
        chips:Hide(); wings:Hide(); whichSeg:Hide(); showInvalid:Hide(); viewSeg:Hide()
        info:Show()
        local rows = {}
        local best = {}
        for _, rec in ipairs(Runs.Store().history) do
            if Runs.Valid(rec) and (not best[rec.w] or Runs.Final(rec) < Runs.Final(best[rec.w])) then best[rec.w] = rec end
        end
        for _, rec in ipairs(Runs.Store().history) do
            rows[#rows + 1] = { key = rec.id, rec = rec, pb = rec.w and best[rec.w] == rec }
        end
        mineList:SetRows(rows)
        local run = Runs.Active()
        info:SetText(run and L.RUN_ACTIVE_INFO:format(run.n or "?", Runs.Format(Runs.Elapsed(run))) or L.RUN_MINE_COUNT:format(#rows))
        local sel
        for _, r in ipairs(rows) do if r.rec.id == state.selected then sel = r.rec end end
        detail.Show_(sel)
    end
    tabs.mine = mine

    ---------------------------------------------------------------------
    -- Bosses: pulls, wipes, kills, first try
    ---------------------------------------------------------------------
    local boss = CreateFrame("Frame", nil, holder)
    boss:SetAllPoints()
    local bChips = UI.FilterChips(boss, {
        { value = "all", text = L.RUN_ALL, icon = "skull" },
        { value = "party", text = L.RUN_DUNGEONS, icon = "castle" },
        { value = "raid", text = L.RUN_RAIDS, icon = "crown" },
    }, function() return state.bossKind end, function(v) state.bossKind = v; boss.Refresh() end)
    bChips:SetPoint("TOPLEFT")
    bChips:SetWidth(330)
    local bSeg = UI.Segmented(boss, 240, { { value = "char", text = L.STATS_THIS_CHAR }, { value = "all", text = L.STATS_ALL_CHARS } },
        function() return state.bossWhich end, function(v) state.bossWhich = v; boss.Refresh() end)
    bSeg:SetPoint("TOPLEFT", bChips, "TOPRIGHT", 12, 0)
    local bossList = UI.List(boss, {
        sortKey = "p", sortDesc = true,
        columns = {
            { key = "name", title = L.RUN_COL_BOSS, flex = true, minWidth = 140, text = function(r) return r.name end, sort = function(r) return r.name end },
            { key = "where", title = L.RUN_COL_INSTANCE, width = 160, optional = 2,
              text = function(r) return Theme.HexColor("muted", r.where or "–") end, sort = function(r) return r.where or "" end },
            { key = "p", title = L.RUN_COL_PULLS, width = 56, align = "RIGHT", defaultDesc = true, text = function(r) return tostring(r.p or 0) end, sort = function(r) return r.p or 0 end },
            { key = "w", title = L.RUN_COL_WIPES, width = 56, align = "RIGHT", defaultDesc = true,
              text = function(r) return Theme.HexColor((r.w or 0) > 0 and "warn" or "muted", tostring(r.w or 0)) end, sort = function(r) return r.w or 0 end },
            { key = "k", title = L.RUN_COL_KILLS, width = 56, align = "RIGHT", defaultDesc = true, text = function(r) return tostring(r.k or 0) end, sort = function(r) return r.k or 0 end },
            { key = "rate", title = L.RUN_COL_RATE, width = 70, align = "RIGHT", optional = 1, defaultDesc = true,
              text = function(r)
                  local pct = math.floor(r.rate * 100 + 0.5)
                  return Theme.HexColor(pct >= 60 and "good" or (pct >= 30 and "warn" or "bad"), pct .. " %")
              end, sort = function(r) return r.rate end },
            { key = "best", title = L.RUN_COL_FASTEST, width = 70, align = "RIGHT", optional = 3,
              text = function(r) return r.best and Runs.Format(r.best) or Theme.HexColor("muted", "–") end, sort = function(r) return r.best or 1e9 end },
            { key = "ft", title = L.RUN_COL_FIRSTTRY, width = 70, align = "CENTER", defaultDesc = true,
              text = function(r) return (r.ft or 0) > 0 and Theme.HexColor("good", tostring(r.ft)) or Theme.HexColor("muted", "–") end,
              sort = function(r) return r.ft or 0 end },
            { key = "last", title = L.RUN_COL_LASTKILL, width = 90, optional = 4,
              text = function(r) return Theme.HexColor("muted", r.last and ns.Date(r.last) or "–") end, sort = function(r) return -(r.last or 0) end },
        },
    })
    bossList:SetPoint("TOPLEFT", 0, -32)
    bossList:SetPoint("BOTTOMRIGHT")
    bossList:SetEmptyText(L.STATS_EMPTY)
    function boss.Refresh()
        bChips:Refresh(); bSeg:Refresh()
        local s = ns.Stats.Collect(state.bossWhich)
        local rows, counts = {}, { all = 0, party = 0, raid = 0 }
        for _, b in pairs(s.bosses) do
            local kind = b.kind or "party"
            counts.all = counts.all + 1
            counts[kind] = (counts[kind] or 0) + 1
            if state.bossKind == "all" or state.bossKind == kind then
                local pulls = math.max(b.p or 0, (b.k or 0) + (b.w or 0))
                rows[#rows + 1] = { key = b.name, name = b.name, where = b.where, p = pulls, w = b.w, k = b.k, best = b.best,
                    ft = b.ft, last = b.last, rate = pulls > 0 and (b.k or 0) / pulls or 0 }
            end
        end
        for k, n in pairs(counts) do bChips:SetCount(k, n) end
        bossList:SetRows(rows)
    end
    tabs.boss = boss

    ---------------------------------------------------------------------
    -- Settings
    ---------------------------------------------------------------------
    local settingsTab = UI.SettingsPane(holder, function(form)
        local o = Runs.Settings
        local function get(k) return function() return o()[k] end end
        local function set(k, after) return function(v) o()[k] = v; if after then after() end; ns.Fire("LG_RUNS") end end
        local track = form:Section(L.RUN_SET_TRACKING)
        track:Toggle(L.RUN_SET_ENABLED, get("enabled"), set("enabled", Runs.Check), { tip = L.RUN_SET_ENABLED_TIP })
        track:Toggle(L.RUN_SET_RAIDS, get("raids"), set("raids", Runs.Check), { tip = L.RUN_SET_RAIDS_TIP })
        track:Segment(L.RUN_SET_START, { { value = "pull", text = L.RUN_SET_START_PULL }, { value = "enter", text = L.RUN_SET_START_ENTER } },
            get("startOn"), set("startOn"), { width = 200, tip = L.RUN_SET_START_TIP })
        track:Slider(L.RUN_SET_PENALTY, 0, 30, 1, get("penalty"), set("penalty", function() ns.Window.Refresh("runs") end),
            { tip = L.RUN_SET_PENALTY_TIP, fmt = function(v) return v == 0 and L.OFF or ("+" .. v .. " s") end })
        local timer = form:Section(L.RUN_SET_TIMER)
        timer:Toggle(L.RUN_SET_TIMER_SHOW, get("timer"), set("timer"), { tip = L.RUN_SET_TIMER_SHOW_TIP })
        timer:Toggle(L.RUN_SET_SPLITS, get("splits"), set("splits"))
        timer:Segment(L.RUN_SET_COMPARE, { { value = "pb", text = L.RUN_PERSONAL }, { value = "guild", text = L.RUN_GUILD_RECORD } },
            get("compare"), set("compare"), { width = 220, tip = L.RUN_SET_COMPARE_TIP })
        timer:Toggle(L.RUN_SET_HIDECOMBAT, get("hideCombat"), set("hideCombat"), { tip = L.RUN_SET_HIDECOMBAT_TIP })
        timer:Slider(L.RUN_SET_ROWS, 3, 12, 1, get("rows"), set("rows"))
        timer:Slider(L.CD_SCALE, 0.6, 1.6, 0.05, get("scale"), set("scale"), { fmt = function(v) return ("%d %%"):format(v * 100 + 0.5) end })
        timer:Buttons({ { L.MOVE_ELEMENTS, function() ns.Window.ToggleMovers() end, width = 160, icon = "move" },
            { L.RUN_SET_PREVIEW, function() ns.RunsTimer.Test() end, width = 160, icon = "flag" } }, { col = 0 })
        local share = form:Section(L.RUN_SET_SHARING)
        share:Toggle(L.RUN_SET_SHARE, get("share"), set("share"), { tip = L.RUN_SET_SHARE_TIP })
        share:Toggle(L.RUN_SET_ANNOUNCE, get("announce"), set("announce"), { tip = L.RUN_SET_ANNOUNCE_TIP })
        share:Toggle(L.RUN_SET_ACCEPT, get("accept"), set("accept"), { tip = L.RUN_SET_ACCEPT_TIP })
        local plaus = form:Section(L.RUN_SET_PLAUSIBLE)
        plaus:Note(L.RUN_SET_PLAUSIBLE_NOTE, { col = 0, height = 60 })
        plaus:Info(L.RUN_SET_REJECTED, function() return tostring(#ns.RunsSync.rejected) end, { tipFn = function()
            local out = {}
            for _, x in ipairs(ns.RunsSync.rejected) do out[#out + 1] = Names.Display(x.by) .. ": " .. tostring(x.why) end
            return #out > 0 and table.concat(out, "\n") or L.RUN_SET_REJECTED_NONE
        end })
    end)
    tabs.settings = settingsTab

    local bar = UI.SubTabs(content, {
        { key = "lb", title = L.RUN_TAB_LEADERBOARD }, { key = "mine", title = L.RUN_TAB_MINE },
        { key = "boss", title = L.RUN_TAB_BOSSES }, { key = "settings", title = L.SETTINGS_TAB, icon = "settings", iconOnly = true },
    }, function(key)
        main:SetShown(key == "lb" or key == "mine")
        lb:SetShown(key == "lb"); mine:SetShown(key == "mine")
        boss:SetShown(key == "boss"); settingsTab:SetShown(key == "settings")
        tabs[key].Refresh()
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("lb")
    Page.ShowTab = function(key) bar:Select(key == "settings" and "settings" or key) end
    page.ShowSettings = function() bar:Select("settings") end
    settingsTab.form.reveal = page.ShowSettings

    page.searchHint = L.RUN_SEARCH
    lb.SearchHits = function(q)
        lb.Refresh()
        if view() == "cards" then return (q and q:find("%S")) and (lb.cardHits or 0) or 0 end
        return lbList:SearchHits(q)
    end
    lb.SearchApply = function(q) if view() ~= "cards" then lbList:ShowFirstHit(q) end end
    mine.SearchHits = function(q) mine.Refresh(); return mineList:SearchHits(q) end
    mine.SearchApply = function(q) mineList:ShowFirstHit(q) end
    boss.SearchHits = function(q) boss.Refresh(); return bossList:SearchHits(q) end
    boss.SearchApply = function(q) bossList:ShowFirstHit(q) end
    page.Search = function(text)
        page.query = text
        return UI.TabSearch(bar, tabs, text)
    end
    page.OnShow = function() tabs[bar.current].Refresh() end
end, { section = "raid", icon = "flag", module = "runs" })

ns.On("LG_RUNS", function() ns.Debounce("runs-page", 0.3, function() ns.Window.Refresh("runs") end) end)
