-- Speedruns page (Raid tools): guild records / personal bests per dungeon,
-- own runs, boss statistics (pulls, wipes, first try) and the settings.
-- Leaderboard: the instances on the left (record right in the row), one
-- instance in the middle (record on top, top 10 with the group as class tiles),
-- the picked run on the right (splits as pace bars, group with DPS/HPS).
-- Every record has a share button: guild or party chat, or a copy box for Discord.
local _, ns = ...
local Page = {}
ns.RunsPage = Page
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Runs, Data = ns.Runs, ns.RunsData
local Motion = UI.Motion

local state = { kind = "party", wing = "all", which = "guild", selected = nil, bossKind = "all", bossWhich = "char", invalid = false }
Page.state = state

local function shareMenu(anchor, rec)
    local items = {
        { value = "GUILD", text = L.RUN_SHARE_GUILD },
        { value = "PARTY", text = L.RUN_SHARE_PARTY },
        { value = "discord", text = L.RUN_SHARE_DISCORD },
    }
    -- the timer compares against a pinned run (only runs that count)
    if rec and rec.w and not Runs.Invalid(rec) then
        items[#items + 1] = { value = "pin", text = Runs.IsPinned(rec) and L.RUN_UNPIN or L.RUN_PIN }
    end
    UI.OpenMenu(anchor, items, function(v)
        if v == "pin" then Runs.Pin(rec)
        elseif v == "discord" then Runs.ShowDiscord(rec) else Runs.Post(rec, v) end
    end, 200)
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

local function wingName(rec)
    return rec.w and Data.Name(rec.w) or (Data.InstanceName(rec.i) or tostring(rec.i or "?"))
end

-- verified records of every wing in one pass: wing -> { best first }
local function byWing(which)
    local out = {}
    for _, r in ipairs(Runs.Records(nil, which)) do
        local t = out[r.w]
        if not t then t = {}; out[r.w] = t end
        t[#t + 1] = r
    end
    return out
end

---------------------------------------------------------------------------
-- Class tiles: every member as a small square with the first two letters of
-- the name in class colour (guests grey). Pooled on the frame that holds them.
---------------------------------------------------------------------------
local TILE_W, TILE_H, TILE_GAP = 22, 18, 3
-- the first two characters (UTF-8 safe: "Krümel" -> "Kr", "Ümit" -> "Üm")
local function initials(name)
    local out, n = {}, 0
    for ch in tostring(name or "?"):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        out[n] = ch
        if n == 2 then break end
    end
    return table.concat(out)
end
local function newTile(parent)
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(TILE_W, TILE_H)
    t.edge = t:CreateTexture(nil, "BORDER")
    t.edge:SetTexture(Theme.WHITE); t.edge:SetAllPoints()
    t.fill = t:CreateTexture(nil, "ARTWORK")
    t.fill:SetTexture(Theme.WHITE); t.fill:SetPoint("TOPLEFT", 1, -1); t.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    t.text = UI.Text(t, 10, "text", "CENTER", nil, true)
    t.text:SetPoint("CENTER", 0, 0)
    return t
end
local function paintTile(t, m, kind)
    local r, g, b
    if kind == "guest" then r, g, b = Theme.Color("muted") else r, g, b = ns.ClassColor(memberClass(m)) end
    t.edge:SetVertexColor(r, g, b, 0.55)
    t.fill:SetVertexColor(r * 0.22, g * 0.22, b * 0.22, 1)
    -- colour in the text itself: a theme change re-tints font strings
    local first = Names.Display(m.k):match("^(%S+)") or Names.Display(m.k)
    t.text:SetText(("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), initials(first)))
    t:Show()
end
-- the group of a record as tiles in holder (from x on, at most maxW wide);
-- a star after the tiles when you were in the group
local function drawTiles(holder, rec, maxW)
    holder.tiles = holder.tiles or {}
    local list = rec and sortedMembers(rec) or {}
    local fit = math.max(0, math.floor(((maxW or 120) - 14 + TILE_GAP) / (TILE_W + TILE_GAP)))
    local n, me = 0, false
    for i, e in ipairs(list) do
        if e.kind == "me" then me = true end
        if i <= fit then
            local t = holder.tiles[i]
            if not t then t = newTile(holder); holder.tiles[i] = t end
            t:ClearAllPoints()
            t:SetPoint("LEFT", holder, "LEFT", (i - 1) * (TILE_W + TILE_GAP), 0)
            paintTile(t, e.m, e.kind)
            n = i
        end
    end
    for i = n + 1, #holder.tiles do holder.tiles[i]:Hide() end
    if not holder.star then holder.star = UI.Icon(holder, "star-filled", 10, "accent") end
    holder.star:ClearAllPoints()
    holder.star:SetPoint("LEFT", holder, "LEFT", n * (TILE_W + TILE_GAP) + 1, 0)
    holder.star:SetShown(me and n > 0)
end
local function hideTiles(holder)
    for _, t in ipairs(holder.tiles or {}) do t:Hide() end
    if holder.star then holder.star:Hide() end
end

---------------------------------------------------------------------------
-- Detail card (right side): time, chips, splits as pace bars, group, share
---------------------------------------------------------------------------
local PACE_W, DELTA_W, PART_W = 72, 46, 42
local function buildDetail(parent)
    local d = UI.Panel(parent, "panel", "borderDim")
    UI.Corners(d)
    local scroll, body = UI.ScrollArea(d)
    scroll:SetPoint("TOPLEFT", 14, -14)
    scroll:SetPoint("BOTTOMRIGHT", -12, 12)
    d.kicker = UI.Text(body, 11, "accent", nil, nil, true); d.kicker:SetPoint("TOPLEFT", 0, -4)
    d.kicker:SetWordWrap(false)
    d.share = UI.Button(body, L.RUN_SHARE, 84, 24, function(self) if d.rec then shareMenu(self, d.rec) end end, "share-2")
    d.share:SetPoint("TOPRIGHT", 0, 0)
    d.share.tip = { L.RUN_SHARE_TIP }
    d.pin = UI.IconButton(body, "map-pin", 24, function() if d.rec then Runs.Pin(d.rec) end end)
    d.pin:SetPoint("RIGHT", d.share, "LEFT", -6, 0)
    d.pin.tip, d.pin.tipLines = L.RUN_PIN, { L.RUN_PIN_TIP }
    d.time = UI.Text(body, 32, "text", nil, nil, true); d.time:SetPoint("TOPLEFT", 0, -26)
    -- gap to the record (or lead over #2) next to the big time
    d.gap = UI.Text(body, 12, "muted", nil, nil, true); d.gap:SetPoint("BOTTOMLEFT", d.time, "BOTTOMRIGHT", 10, 5)
    d.gap:SetWordWrap(false)
    d.sub = UI.Text(body, 11, "muted"); d.sub:SetPoint("TOPLEFT", 0, -64); d.sub:SetWordWrap(false)
    -- chips: full clear (or why not), flawless, you were there
    d.chips = {}
    for i = 1, 3 do
        local c = UI.Panel(body, "input", "borderDim")
        c:SetHeight(20)
        c.text = UI.Text(c, 11, "text", nil, nil, true); c.text:SetPoint("LEFT", 8, 0); c.text:SetWordWrap(false)
        d.chips[i] = c
    end
    d.why = UI.Text(body, 11, "muted"); d.why:SetWordWrap(false)
    d.splitsTitle = UI.Text(body, 11, "bronze", nil, nil, true)
    d.splitsTitle:SetWordWrap(false)
    d.splitsHead = UI.Text(body, 10, "muted", "RIGHT", nil, true)
    d.splitsHead:SetWordWrap(false)
    d.legend = UI.Text(body, 10, "muted", "RIGHT")
    d.legend:SetWordWrap(false)
    d.lines = {}
    d.empty = UI.Empty(d, 240)
    d.empty:SetPoint("CENTER")
    local function line(i)
        local l = d.lines[i]
        if l then return l end
        l = CreateFrame("Frame", nil, body)
        l:SetHeight(20)
        l.left = UI.Text(l, 12, "text"); l.left:SetWordWrap(false)
        l.right = UI.Text(l, 12, "text", "RIGHT", nil, true); l.right:SetPoint("TOPRIGHT", 0, -3)
        l.mid = UI.Text(l, 12, "text", "RIGHT", nil, true)
        -- pace bar: a centre line, faster grows to the left (green), slower to the right (red)
        l.track = UI.Fill(l, "rowAlt", "BACKGROUND"); l.track:SetHeight(6)
        l.tick = UI.Fill(l, "borderDim", "BORDER"); l.tick:SetSize(1, 10)
        l.bar = UI.Fill(l, "good", "ARTWORK"); l.bar:SetHeight(6)
        d.lines[i] = l
        return l
    end
    local function place(l, y, w, h)
        l:ClearAllPoints(); l:SetPoint("TOPLEFT", 0, y); l:SetWidth(w); l:SetHeight(h or 20)
        l.mid:SetText(""); l.right:SetText("")
        l.mid:ClearAllPoints(); l.mid:SetPoint("TOPRIGHT", -58, -3); l.mid:SetWidth(54)
        l.left:ClearAllPoints(); l.left:SetPoint("TOPLEFT", 0, -3)
        l.left:SetWordWrap(false)
        l.track:Hide(); l.tick:Hide(); l.bar:Hide()
        if l.tile then l.tile:Hide() end
        l:Show()
    end
    local function chipSet(c, x, y, role, text)
        c.text:SetText(Theme.HexColor(role, text))
        local cw = math.max(30, (c.text:GetStringWidth() or 40) + 16)
        c:SetWidth(cw)
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", x, y)
        c:SetBackdropBorderColor(Theme.Color(role))
        c:Show()
        return x + cw + 6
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
        d.kicker:SetText(ns.Upper(kick))
        d.kicker:SetWidth(w - 92)
        local final = Runs.Final(rec)
        d.time:SetText(Theme.HexColor(badge and "muted" or (rank == 1 and "tier3" or "text"), Runs.Format(final)))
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
        d.share:SetShown(rec.w ~= nil)
        local canPin = rec.w ~= nil and not Runs.Invalid(rec)
        d.pin:SetShown(canPin)
        if canPin and d.pin.SetActive then d.pin:SetActive(Runs.IsPinned(rec)) end
        if canPin and d.pin.icon then d.pin.icon:SetVertexColor(Theme.Color(Runs.IsPinned(rec) and "accent" or "textDim")) end
        d.pin.tip = Runs.IsPinned(rec) and L.RUN_UNPIN or L.RUN_PIN

        -- chips
        local x, y = 0, -84
        local head = Runs.Invalid(rec)
        x = chipSet(d.chips[1], x, y, head and "bad" or "good",
            head and (UI.Glyph("x", "bad", 10) .. " " .. head) or (UI.Glyph("check", "good", 10) .. " " .. L.RUN_CHIP_FULL))
        if (rec.d or 0) == 0 then x = chipSet(d.chips[2], x, y, "good", L.RUN_TAG_FLAWLESS) else d.chips[2]:Hide() end
        if hasMe(rec) and x + 90 < w then chipSet(d.chips[3], x, y, "accent", UI.Glyph("star-filled", "accent", 10) .. " " .. L.RUN_MEMBER_YOU)
        else d.chips[3]:Hide() end
        y = y - 26
        d.why:ClearAllPoints(); d.why:SetPoint("TOPLEFT", 0, y)
        d.why:SetText(why and Theme.HexColor("bad", why) or ""); d.why:SetWidth(w)
        if why then y = y - 18 end
        y = y - 10

        -- splits against the next better run (the record against #2; other runs against the record)
        local cmp, cmpRank
        for i, o in ipairs(list) do
            if o.id == rec.id then
                cmp = list[i - 1] or list[i + 1]
                cmpRank = list[i - 1] and i - 1 or (list[i + 1] and i + 1)
                break
            end
        end
        if not cmp and list[1] and list[1].id ~= rec.id then cmp, cmpRank = list[1], 1 end
        d.splitsTitle:ClearAllPoints(); d.splitsTitle:SetPoint("TOPLEFT", 0, y)
        d.splitsTitle:SetText(ns.Upper(L.RUN_SPLITS) .. (cmp and Theme.HexColor("muted", "  " .. L.RUN_SPLITS_VS:format(cmpRank, Runs.Format(Runs.Final(cmp)))) or ""))
        d.splitsTitle:SetWidth(w - 90)
        d.splitsHead:ClearAllPoints(); d.splitsHead:SetPoint("TOPRIGHT", 0, y)
        d.splitsHead:SetText(ns.Upper(L.RUN_PACE_COLS))
        d.splitsHead:SetWidth(90)
        d.legend:ClearAllPoints(); d.legend:SetPoint("TOPRIGHT", 0, y - 14)
        d.legend:SetText(cmp and (Theme.HexColor("good", L.RUN_PACE_FASTER) .. Theme.HexColor("muted", "  ·  ") .. Theme.HexColor("bad", L.RUN_PACE_SLOWER)) or "")
        d.legend:SetWidth(w)
        y = y - (cmp and 32 or 20)
        -- the biggest difference of a part sets the scale of the pace bars
        local parts, maxAbs, prev, prevCmp = {}, 1, 0, 0
        for i, sp in ipairs(rec.s or {}) do
            local s = sp.s or 0
            local other = cmp and Runs.SplitOf(cmp, sp.b)
            local dv
            if other then
                dv = (s - prev) - (other - prevCmp)
                prevCmp = other
                maxAbs = math.max(maxAbs, math.abs(dv))
            end
            parts[i] = { part = s - prev, dv = dv, at = s }
            prev = s
        end
        local n = 0
        local cx = w - DELTA_W - 4 - PACE_W / 2
        for i, sp in ipairs(rec.s or {}) do
            n = n + 1
            local p = parts[i]
            local l = line(n)
            place(l, y, w, 20)
            l.left:SetText(Data.BossName(sp.b or "?")); l.left:SetWidth(w - DELTA_W - PACE_W - PART_W - 16)
            l.mid:ClearAllPoints(); l.mid:SetPoint("TOPRIGHT", -(DELTA_W + PACE_W + 10), -3); l.mid:SetWidth(PART_W)
            l.mid:SetText(Theme.HexColor("textDim", Runs.Format(p.part)))
            if p.dv then
                l.right:SetText(Theme.HexColor(p.dv <= 0 and "good" or "bad", Runs.Delta(p.dv)))
                l.track:ClearAllPoints(); l.track:SetPoint("TOPLEFT", cx - PACE_W / 2, -7); l.track:SetWidth(PACE_W); l.track:Show()
                l.tick:ClearAllPoints(); l.tick:SetPoint("TOPLEFT", cx, -5); l.tick:Show()
                local len = math.max(2, math.abs(p.dv) / maxAbs * (PACE_W / 2 - 2))
                l.bar:ClearAllPoints()
                if p.dv <= 0 then l.bar:SetPoint("TOPLEFT", cx - len, -7) else l.bar:SetPoint("TOPLEFT", cx + 1, -7) end
                l.bar:SetWidth(len)
                l.bar:SetVertexColor(Theme.Color(p.dv <= 0 and "good" or "bad"))
                l.bar:Show()
            else
                -- nothing to compare with: the split itself
                l.right:SetText(Theme.HexColor("muted", Runs.Format(p.at)))
            end
            y = y - 22
        end
        -- required bosses still missing
        for _, b in ipairs(rec.w and Data.Missing(rec.w, rec.s) or {}) do
            n = n + 1
            local l = line(n)
            place(l, y, w)
            l.left:SetText(UI.Glyph("x", "bad", 12) .. " " .. Theme.HexColor("muted", Data.BossName(b))); l.left:SetWidth(w - 70)
            l.right:SetText(Theme.HexColor("muted", "–"))
            y = y - 21
        end
        y = y - 12
        n = n + 1
        local guildies, size = guildCount(rec)
        local gh = line(n)
        place(gh, y, w)
        gh.left:SetText(Theme.HexColor("bronze", ns.Upper(L.RUN_GROUP)) .. Theme.HexColor("muted", "  ·  " .. ns.Upper(L.RUN_TAG_GUILD:format(guildies, size))))
        gh.left:SetWidth(w - 120)
        gh.mid:SetText(Theme.HexColor("muted", L.RUN_COL_DPS))
        gh.right:SetText(Theme.HexColor("muted", L.RUN_COL_HPS))
        y = y - 24
        local anyMeter = false
        for _, e in ipairs(sortedMembers(rec)) do
            local m, kind = e.m, e.kind
            n = n + 1
            local l = line(n)
            place(l, y, w, 22)
            if not l.tile then l.tile = newTile(l) end
            l.tile:ClearAllPoints(); l.tile:SetPoint("TOPLEFT", 0, -2)
            paintTile(l.tile, m, kind)
            local g = ns.Guild.Find(m.k)
            local name = g and g.name or Names.Display(m.k)
            name = kind == "guest" and Theme.HexColor("muted", Names.Display(name)) or ns.ColorName(name, memberClass(m))
            l.left:ClearAllPoints(); l.left:SetPoint("TOPLEFT", TILE_W + 8, -4)
            l.left:SetText(name .. "  " .. memberTag(kind))
            l.left:SetWidth(w - TILE_W - 8 - 116)
            local function num(v)
                if not v then return Theme.HexColor("muted", "–") end
                anyMeter = true
                return Theme.HexColor(v > 0 and "text" or "muted", tostring(math.floor(v)))
            end
            l.mid:SetText(num(m.dps))
            l.right:SetText(num(m.hps))
            y = y - 24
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
    d:SetScript("OnSizeChanged", function() if d.rec and d:IsShown() then d.Show_(d.rec) end end)
    return d
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
UI.AddPage("runs", L.PAGE_RUNS, 52, function(content, page)
    local tabs = {}
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
    holder:SetPoint("BOTTOMRIGHT")

    ---------------------------------------------------------------------
    -- Leaderboard: instances | one instance | the picked run
    ---------------------------------------------------------------------
    local lb = CreateFrame("Frame", nil, holder)
    lb:SetAllPoints()

    -- left: Dungeons | Raids, every instance by level band with its record
    local side = UI.Panel(lb, "panel", "borderDim")
    side:SetPoint("TOPLEFT"); side:SetPoint("BOTTOMLEFT")
    side:SetWidth(250)
    local kindSeg = UI.Segmented(side, 190, { { value = "party", text = L.RUN_DUNGEONS }, { value = "raid", text = L.RUN_RAIDS } },
        function() return state.kind end, function(v) state.kind = v; state.wing = "all"; page.OnShow() end)
    kindSeg:SetPoint("TOPLEFT", 8, -8); kindSeg:SetPoint("TOPRIGHT", -8, -8)

    local center = CreateFrame("Frame", nil, lb)
    center:SetPoint("TOPLEFT", side, "TOPRIGHT", 14, 0)
    center:SetPoint("BOTTOMRIGHT")
    -- the picked run: splits over the right side, closed with its cross
    local detail = buildDetail(lb)
    detail:SetPoint("TOPRIGHT"); detail:SetPoint("BOTTOMRIGHT")
    detail:SetWidth(320)
    detail:SetFrameLevel(lb:GetFrameLevel() + 30)
    detail:Hide()
    detail.share:ClearAllPoints(); detail.share:SetPoint("TOPRIGHT", -28, 0)
    local podium, paintPodium = {}, nil
    local lbList, wingList
    -- open splits: the middle gets narrower (on a narrow window they lie on top)
    local function placeCenter()
        local W = lb:GetWidth() or 0
        local dw = math.max(260, math.min(330, math.floor(W * 0.3)))
        detail:SetWidth(dw)
        local room = W - side:GetWidth() - 14 - dw - 12
        local beside = room >= 440
        center:ClearAllPoints()
        center:SetPoint("TOPLEFT", side, "TOPRIGHT", 14, 0)
        if detail:IsShown() and beside then center:SetPoint("BOTTOMRIGHT", detail, "BOTTOMLEFT", -12, 0)
        else center:SetPoint("BOTTOMRIGHT") end
        -- narrow: the splits take the whole middle (nothing half covered)
        detail:ClearAllPoints()
        detail:SetPoint("TOPRIGHT"); detail:SetPoint("BOTTOMRIGHT")
        if not beside then detail:SetPoint("TOPLEFT", side, "TOPRIGHT", 14, 0) end
        center:SetShown(beside or not detail:IsShown())
    end
    local function closeDetail()
        state.selected = nil
        detail:Hide()
        placeCenter()
        if lbList then lbList:Draw() end
        if paintPodium then paintPodium() end
    end
    detail.close = UI.IconButton(detail, "x", 20, closeDetail)
    detail.close:SetPoint("TOPRIGHT", -8, -12)
    detail.close:SetFrameLevel(detail:GetFrameLevel() + 10)
    detail.close.tip = L.CLOSE

    -- a click opens the run, the same click again closes it
    local function select(rec)
        if not rec or state.selected == rec.id then closeDetail(); return end
        state.selected = rec.id
        detail:Show()
        placeCenter()
        detail.Show_(rec)
        if lbList then lbList:Draw() end
        if paintPodium then paintPodium() end
    end

    -- one row per instance: name, the record on the right (grey without runs)
    wingList = UI.List(side, {
        rowHeight = 30, noSort = true, noHeader = true,
        columns = {
            { key = "name", flex = true, minWidth = 80,
              text = function(r)
                  if r.kind == "head" then return Theme.HexColor("muted", ns.Upper(r.name)) end
                  return Theme.HexColor(r.best and "text" or "muted", r.name)
              end },
            { key = "rec", width = 62, align = "RIGHT", noHighlight = true,
              text = function(r)
                  if r.kind == "head" then return "" end
                  if not r.best then return Theme.HexColor("muted", "–") end
                  local t = Runs.Format(Runs.Final(r.best))
                  return state.wing == r.key and Theme.HexColor("tier3", t) or Theme.HexColor("textDim", t)
              end },
        },
        onClick = function(r)
            if r.kind ~= "wing" then return end
            state.wing = r.key
            state.selected = nil
            detail:Hide()
            lb.Refresh()
        end,
        onEnter = function(frame, r)
            if r.kind ~= "wing" then return end
            local lines = {}
            if r.best then lines[1] = L.RUN_KICK_RECORD .. ": " .. Theme.HexColor("tier3", Runs.Format(Runs.Final(r.best))) end
            if r.pb then lines[#lines + 1] = L.RUN_YOUR_BEST .. ": " .. Theme.HexColor("accent", Runs.Format(Runs.Final(r.pb))) end
            lines[#lines + 1] = Theme.HexColor("muted", (r.count == 1 and L.RUN_HEAD_ONE or L.RUN_HEAD_COUNT):format(r.count))
            UI.Tooltip(frame, r.name, lines)
        end,
        isSelected = function(r) return r.kind == "wing" and state.wing == r.key end,
        searchText = function(r)
            if r.kind ~= "wing" then return "" end
            local parts = { r.name }
            for i, rec in ipairs(r.recs or {}) do
                if i > 10 then break end
                for _, m in ipairs(rec.g or {}) do parts[#parts + 1] = Names.Display(m.k) end
            end
            return table.concat(parts, " ")
        end,
    })
    wingList:SetPoint("TOPLEFT", 0, -40)
    wingList:SetPoint("BOTTOMRIGHT", 0, 4)

    -- head: the instance with its map strip (Forever dungeons), your best on the right
    local head = UI.Panel(center, "panel", "borderDim")
    UI.Corners(head)
    head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
    head:SetHeight(72)
    head.map = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    head.map:SetPoint("TOPLEFT", 1, -1); head.map:SetPoint("BOTTOMRIGHT", -1, 1)
    head.shade = head:CreateTexture(nil, "BACKGROUND", nil, 2)
    head.shade:SetTexture(Theme.WHITE)
    head.shade:SetAllPoints(head.map)
    if head.shade.SetGradient and CreateColor then pcall(head.shade.SetGradient, head.shade, "HORIZONTAL", CreateColor(0.05, 0.05, 0.06, 0.92), CreateColor(0.05, 0.05, 0.06, 0.45)) else head.shade:SetVertexColor(0.05, 0.05, 0.06, 0.7) end
    head.kicker = UI.Text(head, 11, "accent", nil, nil, true); head.kicker:SetPoint("TOPLEFT", 16, -14)
    head.name = UI.Text(head, 22, "text", nil, nil, true); head.name:SetPoint("TOPLEFT", 16, -32)
    for _, fs in ipairs({ head.kicker, head.name }) do fs:SetWordWrap(false); fs:SetJustifyH("LEFT") end
    head.l1 = UI.Text(head, 11, "muted", "RIGHT", nil, true); head.l1:SetPoint("TOPRIGHT", -16, -14)
    head.v1 = UI.Text(head, 20, "text", "RIGHT", nil, true); head.v1:SetPoint("TOPRIGHT", -16, -30)
    head.r1 = UI.Text(head, 11, "accent", "RIGHT", nil, true); head.r1:SetPoint("TOPRIGHT", head.v1, "TOPLEFT", -10, -6)
    -- the dungeon's picture strip (Modules/Runs/Art.lua)
    local function fitMap()
        local on = head.key and ns.RunsArt.Paint(head.map, head.key, head:GetWidth() - 2, head:GetHeight() - 2)
        head.shade:SetShown(on and true or false)
    end

    -- toolbar: Guild | With me, Show invalid runs
    local whichSeg = UI.Segmented(center, 170, { { value = "guild", text = L.RUN_WHICH_GUILD }, { value = "pb", text = L.RUN_WHICH_MINE } },
        function() return state.which end, function(v) state.which = v; state.selected = nil; detail:Hide(); page.OnShow() end)
    whichSeg:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -10)
    local showInvalid = UI.Check(center, L.RUN_SHOW_INVALID_RUNS, function() return state.invalid end,
        function(v) state.invalid = v; page.OnShow() end, L.RUN_SHOW_INVALID_TIP)
    showInvalid:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -12)

    -- podium: 2 · 1 · 3, the record in the middle and higher
    local POD_H, POD_LOW = 148, 22
    local pod = CreateFrame("Frame", nil, center)
    -- (top corners only: a RIGHT point would also pin the middle and stretch it)
    local function placePod()
        local y = -(10 + (whichSeg:GetHeight() or 26) + 12)
        pod:ClearAllPoints()
        pod:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, y)
        pod:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, y)
        pod:SetHeight(POD_H)
    end
    placePod()
    local MEDAL = { "tier3", "tier2", "tier1" }
    for slot, rank in ipairs({ 2, 1, 3 }) do
        local c = CreateFrame("Button", nil, pod, "BackdropTemplate")
        c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        UI.Skin(c, "panel", rank == 1 and "accent" or "borderDim")
        c.rank, c.slot = rank, slot
        c.medal = UI.Icon(c, "trophy", rank == 1 and 20 or 16, MEDAL[rank])
        c.medal:SetPoint("TOPLEFT", 14, -14)
        c.label = UI.Text(c, 12, "textDim", nil, nil, true)
        c.label:SetPoint("LEFT", c.medal, "RIGHT", 7, 0)
        c.date = UI.Text(c, 11, "muted", "RIGHT")
        c.date:SetPoint("TOPRIGHT", -14, -16)
        c.time = UI.Text(c, rank == 1 and 34 or 26, rank == 1 and "tier3" or "text", nil, nil, true)
        c.time:SetPoint("TOPLEFT", 14, rank == 1 and -44 or -40)
        c.gap = UI.Text(c, 12, "muted", nil, nil, true)
        c.gap:SetPoint("TOPLEFT", c.time, "BOTTOMLEFT", 0, -6)
        c.tiles = CreateFrame("Frame", nil, c)
        c.tiles:SetPoint("BOTTOMLEFT", 14, 14); c.tiles:SetPoint("BOTTOMRIGHT", -14, 14)
        c.tiles:SetHeight(TILE_H)
        c:SetScript("OnClick", function(self, button)
            if not self.rec then return end
            if button == "RightButton" then shareMenu(self, self.rec) else select(self.rec) end
        end)
        c:SetScript("OnEnter", function(self)
            if not self.rec then return end
            if state.selected ~= self.rec.id then self:SetBackdropBorderColor(Theme.Color("accentDim")) end
            local lines = groupTip(self.rec)
            lines[#lines + 1] = Theme.HexColor("muted", L.RUN_ROW_TIP)
            UI.Tooltip(self, Data.Name(self.rec.w) .. "  ·  " .. Runs.Format(Runs.Final(self.rec)), lines)
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide(); paintPodium() end)
        podium[rank] = c
    end
    function paintPodium()
        for rank, c in pairs(podium) do
            local on = c.rec and state.selected == c.rec.id
            c:SetBackdropBorderColor(Theme.Color(on and "accent" or (rank == 1 and "accentDim" or "borderDim")))
            c:SetBackdropColor(Theme.Color(on and "selected" or "panel"))
        end
    end
    local function layoutPodium()
        local w = pod:GetWidth() or 0
        if w <= 0 then return end
        local gap = 12
        local cw = math.floor((w - 2 * gap) / 3)
        for rank, c in pairs(podium) do
            c:ClearAllPoints()
            c:SetPoint("BOTTOMLEFT", pod, "BOTTOMLEFT", (c.slot - 1) * (cw + gap), 0)
            c:SetSize(cw, rank == 1 and POD_H or POD_H - POD_LOW)
            c.label:SetWidth(math.max(40, cw - 14 - 27 - 80))
            if c.rec then drawTiles(c.tiles, c.rec, cw - 28) end
        end
    end
    pod:SetScript("OnSizeChanged", layoutPodium)
    local function fillPodium(list, which)
        local best = list[1]
        for rank, c in pairs(podium) do
            local rec = list[rank]
            c.rec = rec
            c.label:SetText((rank == 1 and (which == "pb" and L.RUN_YOUR_BEST or L.RUN_GUILD_RECORD) or L["RUN_PLACE_" .. rank])
                .. ((rec and Runs.IsPinned(rec)) and ("  " .. UI.Glyph("map-pin", "accent", 11)) or ""))
            c:SetAlpha(rec and 1 or 0.45)
            if rec then
                c.time:SetText(Runs.Format(Runs.Final(rec)))
                c.gap:SetText(rank == 1 and Theme.HexColor((rec.d or 0) == 0 and "good" or "warn", L.RUN_DEATHS_N:format(rec.d or 0))
                    or Theme.HexColor("muted", "+" .. Runs.Format(Runs.Final(rec) - Runs.Final(best))))
                c.date:SetText(date("%d.%m.%y", rec.t or 0))
                drawTiles(c.tiles, rec, (c:GetWidth() or 200) - 28)
            else
                c.time:SetText(Theme.HexColor("muted", "–"))
                c.gap:SetText(Theme.HexColor("muted", L.RUN_PLACE_FREE))
                c.date:SetText("")
                hideTiles(c.tiles)
            end
        end
        paintPodium()
    end

    local foot = UI.Text(center, 11, "muted")
    foot:SetPoint("BOTTOMLEFT", 2, 2); foot:SetPoint("BOTTOMRIGHT", -2, 2)
    foot:SetWordWrap(false)

    -- places 4 and on: rank, time, gap to the record, the group as class tiles, deaths, date
    local GROUP_COL = 4
    lbList = UI.List(center, {
        rowHeight = 30, noSort = true,
        columns = {
            { key = "rank", title = "#", width = 34, align = "CENTER",
              text = function(r)
                  if r.invalid then return UI.Glyph("x", "bad", 12) end
                  if Runs.IsPinned(r.rec) then return UI.Glyph("map-pin", "accent", 12) end
                  return Theme.HexColor("muted", r.rank .. ".")
              end },
            { key = "time", title = L.RUN_COL_TIME, width = 62, align = "RIGHT",
              text = function(r) return Theme.HexColor(r.invalid and "muted" or "text", Runs.Format(Runs.Final(r.rec))) end },
            { key = "gap", title = L.RUN_COL_GAP, width = 70, align = "RIGHT", optional = 1,
              text = function(r)
                  if r.invalid then return Theme.HexColor("bad", (Runs.Invalid(r.rec))) end
                  if not r.best then return "" end
                  return Theme.HexColor("muted", "+" .. Runs.Format(Runs.Final(r.rec) - Runs.Final(r.best)))
              end },
            { key = "group", title = L.RUN_COL_GROUP, flex = true, minWidth = 110, noHighlight = true,
              text = function() return "" end },
            { key = "deaths", title = L.RUN_COL_DEATHS, width = 56, align = "CENTER", optional = 2,
              text = function(r) return Theme.HexColor((r.rec.d or 0) == 0 and "good" or "warn", tostring(r.rec.d or 0)) end },
            { key = "date", title = L.RUN_COL_DATE, width = 64, align = "CENTER", optional = 3,
              text = function(r) return Theme.HexColor("muted", date("%d.%m.", r.rec.t or 0)) end },
        },
        -- left click: the run's splits; right click: share
        onClick = function(r, button, frame)
            if button == "RightButton" then
                if r.rec.w then shareMenu(frame, r.rec) end
                return
            end
            select(r.rec)
        end,
        onEnter = function(frame, r)
            local h, why = Runs.Invalid(r.rec)
            local lines = groupTip(r.rec)
            if h then table.insert(lines, 1, Theme.HexColor("bad", h) .. "  " .. Theme.HexColor("muted", why or "")) end
            lines[#lines + 1] = Theme.HexColor("muted", L.RUN_ROW_TIP)
            UI.Tooltip(frame, Data.Name(r.rec.w) .. "  ·  " .. Runs.Format(Runs.Final(r.rec)), lines)
        end,
        isSelected = function(r) return state.selected == r.rec.id end,
        searchText = function(r)
            local parts = { Data.Name(r.rec.w) }
            for _, m in ipairs(r.rec.g or {}) do parts[#parts + 1] = Names.Display(m.k) end
            return table.concat(parts, " ")
        end,
    })
    lbList:SetPoint("TOPLEFT", pod, "BOTTOMLEFT", 0, -14)
    lbList:SetPoint("BOTTOMRIGHT", 0, 20)
    lbList:SetEmptyText(L.RUN_EMPTY, L.RUN_EMPTY_HINT, "flag")
    -- the group cell draws class tiles instead of text (pooled with the rows)
    local listDraw = lbList.Draw
    function lbList:Draw()
        listDraw(self)
        for _, line in ipairs(self.lines) do
            local cell = line.cells[GROUP_COL]
            if line:IsShown() and line.row and cell:IsShown() then drawTiles(cell, line.row.rec, cell:GetWidth())
            else hideTiles(cell) end
        end
    end

    -- narrow: a slimmer instance column; low: no podium dates, a smaller head
    local function layout()
        local W = lb:GetWidth() or 0
        if W <= 0 then return end
        local sideW = W < 1000 and 220 or 250
        side:SetWidth(sideW)
        detail:SetWidth(math.max(260, math.min(330, math.floor(W * 0.3))))
        placeCenter()
        local cw = (center:GetWidth() and center:GetWidth() > 0) and center:GetWidth() or (W - sideW - 14)
        showInvalid:SetShown(cw >= 170 + 16 + showInvalid:GetWidth())
        local nameRoom = cw - 32 - math.max(head.v1:GetStringWidth() + head.r1:GetStringWidth() + 20, head.l1:GetStringWidth())
        head.name:SetWidth(math.max(80, nameRoom)); head.kicker:SetWidth(math.max(80, nameRoom))
        fitMap()
    end
    lb:SetScript("OnSizeChanged", layout)
    head:SetScript("OnSizeChanged", fitMap)

    -- level bands of the dungeon list
    local BANDS = { { 0, 30 }, { 31, 45 }, { 46, 60 } }
    local function bandOf(d)
        if d.kind == "raid" then return 1 end
        for i, b in ipairs(BANDS) do if (d.level or 60) <= b[2] then return i end end
        return #BANDS
    end

    function lb.Refresh()
        kindSeg:Refresh(); whichSeg:Refresh(); showInvalid:Refresh()
        local guild, pb = byWing("guild"), byWing("pb")
        local recs = state.which == "pb" and pb or guild
        local inst = {}
        for _, d in ipairs(Data.LIST) do if d.kind == state.kind then inst[#inst + 1] = d end end
        -- level 60 on top, down to the low ones
        table.sort(inst, function(a, b)
            if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
            return a.name < b.name
        end)
        -- one instance is always open: the one picked before, else the first with records
        local ok = Data.BY_KEY[state.wing] and Data.BY_KEY[state.wing].kind == state.kind
        if not ok then
            state.wing = nil
            for _, d in ipairs(inst) do if recs[d.key] then state.wing = d.key; break end end
            state.wing = state.wing or (inst[1] or {}).key or "all"
        end
        local rows, band = {}, nil
        for _, d in ipairs(inst) do
            local b = bandOf(d)
            if b ~= band then
                band = b
                local name = state.kind == "raid" and L.RUN_RAIDS or L.RUN_BAND:format(math.max(BANDS[b][1], 10), BANDS[b][2])
                rows[#rows + 1] = { kind = "head", key = "h:" .. b, name = name }
            end
            local list, mine = recs[d.key], pb[d.key]
            rows[#rows + 1] = { kind = "wing", key = d.key, name = d.name, count = list and #list or 0,
                best = list and list[1], recs = list, pb = mine and mine[1] }
        end
        wingList:SetRows(rows)
        if lb.reveal ~= state.wing then lb.reveal = state.wing; wingList:Reveal(state.wing) end

        -- the open instance
        local d = Data.BY_KEY[state.wing]
        local list = d and recs[d.key] or {}
        local gl = d and guild[d.key] or {}
        head:SetShown(d ~= nil)
        if d then
            head.key = d.key
            fitMap()
            head.kicker:SetText(ns.Upper(L.RUN_HEAD_KICK:format(d.level or 0, #(d.required or {}), #gl)))
            head.name:SetText(d.name)
            -- your best and its place in the guild (or the guild record in "With me")
            local mineBest = (pb[d.key] or {})[1]
            local place
            for i, rec in ipairs(gl) do if hasMe(rec) then place = i; break end end
            -- a guild run with you counts as your best too
            if place and (not mineBest or Runs.Final(gl[place]) < Runs.Final(mineBest)) then mineBest = gl[place] end
            if state.which == "pb" then
                head.l1:SetText(ns.Upper(L.RUN_GUILD_RECORD))
                head.v1:SetText(gl[1] and Theme.HexColor("tier3", Runs.Format(Runs.Final(gl[1]))) or Theme.HexColor("muted", "–"))
                head.r1:SetText("")
            else
                head.l1:SetText(ns.Upper(L.RUN_YOUR_BEST))
                head.v1:SetText(mineBest and Runs.Format(Runs.Final(mineBest)) or Theme.HexColor("muted", "–"))
                head.r1:SetText(place and L.RUN_RANK_GUILD:format(place) or (mineBest and "" or L.RUN_NO_RUN))
            end
        end
        fillPodium(list, state.which)
        pod:SetShown(d ~= nil)
        layout()
        layoutPodium()
        local tableRows, sel = {}, nil
        for i, rec in ipairs(list) do
            if i > 10 then break end
            if i > 3 then tableRows[#tableRows + 1] = { key = rec.id, rank = i, rec = rec, best = list[1] } end
            if rec.id == state.selected then sel = rec end
        end
        -- runs that do not count: below the ranked ones, without a rank
        if state.invalid and d then
            for i, rec in ipairs(Runs.Invalids(d.key, state.which)) do
                if i > 10 then break end
                tableRows[#tableRows + 1] = { key = "x:" .. tostring(rec.id), rec = rec, invalid = true }
                if rec.id == state.selected then sel = rec end
            end
        end
        lbList:SetEmptyText(#list > 0 and L.RUN_TOP3_ONLY or L.RUN_EMPTY, #list > 0 and "" or L.RUN_EMPTY_HINT, "flag")
        lbList:SetRows(tableRows)
        local pen = Runs.Penalty()
        foot:SetText(L.RUN_LB_FOOT:format(pen > 0 and L.RUN_FOOT_PEN:format(pen) or L.RUN_FOOT_NOPEN, UI.Glyph("star-filled", "accent", 10)))
        if sel then detail:Show() else state.selected = nil; detail:Hide() end
        placeCenter()
        if sel then detail.Show_(sel) end
        paintPodium()
    end
    tabs.lb = lb

    ---------------------------------------------------------------------
    -- My runs: the run in progress, four tiles, own runs by week
    ---------------------------------------------------------------------
    local mine = CreateFrame("Frame", nil, holder)
    mine:SetAllPoints()

    local banner = UI.Panel(mine, "panel", "good")
    banner:SetPoint("TOPLEFT"); banner:SetPoint("TOPRIGHT")
    banner:SetHeight(58)
    banner.tint = UI.Fill(banner, "good", "BORDER"); banner.tint:SetAllPoints(); banner.tint:SetAlpha(0.12)
    banner.dot = UI.Fill(banner, "good", "ARTWORK"); banner.dot:SetSize(8, 8); banner.dot:SetPoint("LEFT", 16, 0)
    banner.kicker = UI.Text(banner, 11, "good", nil, nil, true); banner.kicker:SetPoint("TOPLEFT", 36, -14)
    banner.sub = UI.Text(banner, 11, "textDim"); banner.sub:SetPoint("TOPLEFT", 36, -32)
    banner.time = UI.Text(banner, 26, "text", "RIGHT", nil, true); banner.time:SetPoint("TOPRIGHT", -16, -8)
    banner.vs = UI.Text(banner, 11, "good", "RIGHT"); banner.vs:SetPoint("TOPRIGHT", -16, -38)
    for _, fs in ipairs({ banner.kicker, banner.sub, banner.vs }) do fs:SetWordWrap(false) end
    -- the live time: only while a run goes on and this tab is visible (hidden frames get no OnUpdate)
    local function liveTick(self, elapsed)
        self.acc = (self.acc or 0) + elapsed
        if self.acc < 0.25 then return end
        self.acc = 0
        local run = Runs.Active()
        if not Runs.Live(run) then ns.OnUpdate(self, "Page.lua:792", nil); mine.Refresh(); return end
        self.time:SetText(Runs.Format(Runs.Elapsed(run)))
    end

    local tiles = {}
    for i, def in ipairs({ { "check", L.RUN_ST_CLEARS }, { "star", L.RUN_ST_PB }, { "trophy", L.RUN_ST_GUILD }, { "sparkles", L.RUN_ST_FLAWLESS } }) do
        local t = UI.StatTile(mine, def[1], def[2])
        t.sub = UI.Text(t, 11, "muted"); t.sub:SetPoint("BOTTOMLEFT", 14, 10); t.sub:SetWordWrap(false)
        tiles[i] = t
    end
    local mineList
    -- banner, tiles, list from the top; a low window gets slim tiles (number only)
    local function layoutMine()
        local W = mine:GetWidth() or 0
        if W <= 0 or not mineList then return end
        local top = banner:IsShown() and -(58 + 10) or 0
        local compact = (mine:GetHeight() or 600) - (-top) < 360
        local th = compact and 54 or 80
        local gap = 10
        local tw = (W - gap * 3) / 4
        for i, t in ipairs(tiles) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", (i - 1) * (tw + gap), top)
            t:SetSize(tw, th)
            t.value:ClearAllPoints(); t.value:SetPoint("TOPLEFT", 14, compact and -28 or -32)
            t.sub:SetWidth(math.max(20, tw - 24))
            t.sub:SetShown(not compact)
        end
        mineList:ClearAllPoints()
        mineList:SetPoint("TOPLEFT", 0, top - th - 10)
        mineList:SetPoint("BOTTOMRIGHT")
    end
    mine:SetScript("OnSizeChanged", layoutMine)

    local function openRun(rec)
        if not rec.w or not Data.BY_KEY[rec.w] then return end
        state.kind = Data.BY_KEY[rec.w].kind
        state.wing, state.which, state.selected = rec.w, "pb", rec.id
        if not Runs.Valid(rec) then state.invalid = true end
        Page.ShowTab("lb")
    end
    mineList = UI.List(mine, {
        rowHeight = 28, noSort = true,
        columns = {
            { key = "date", title = L.RUN_COL_DATE, width = 62,
              text = function(r) return r.kind == "head" and "" or Theme.HexColor("muted", date("%d.%m.", r.rec.t or 0)) end },
            { key = "wing", title = L.RUN_COL_DUNGEON, flex = true, minWidth = 120,
              text = function(r) return r.kind == "head" and "" or Theme.HexColor("text", wingName(r.rec)) end },
            { key = "time", title = L.RUN_COL_TIME, width = 66, align = "RIGHT",
              text = function(r)
                  if r.kind == "head" then return "" end
                  local role = not r.valid and "muted" or (r.rank == 1 and "tier3" or "text")
                  return Theme.HexColor(role, Runs.Format(Runs.Final(r.rec)))
              end },
            { key = "vs", title = L.RUN_COL_VSBEST, width = 92, align = "RIGHT", optional = 1, noHighlight = true,
              text = function(r)
                  if r.kind == "head" then return "" end
                  if not r.valid then return Theme.HexColor("muted", "–") end
                  if r.newBest then return UI.Glyph("star-filled", "accent", 10) .. " " .. Theme.HexColor("accent", L.RUN_NEW_BEST) end
                  return Theme.HexColor("muted", "+" .. Runs.Format(r.delta or 0))
              end },
            { key = "deaths", title = L.RUN_COL_DEATHS, width = 58, align = "CENTER", optional = 3,
              text = function(r)
                  if r.kind == "head" then return "" end
                  return Theme.HexColor((r.rec.d or 0) == 0 and "good" or "warn", tostring(r.rec.d or 0))
              end },
            { key = "status", title = L.RUN_COL_STATUS, width = 170, optional = 2,
              text = function(r)
                  if r.kind == "head" then return "" end
                  if not r.valid then
                      local head, why = Runs.Invalid(r.rec)
                      return Theme.HexColor("bad", (head or "") .. (why and (" · " .. why) or ""))
                  end
                  if r.rank == 1 then return Theme.HexColor("tier3", L.RUN_GUILD_RECORD) end
                  if r.rank then return Theme.HexColor("good", L.RUN_ST_RANK:format(r.rank)) end
                  return Theme.HexColor("good", L.RUN_CHIP_FULL)
              end },
            { key = "share", title = "", width = 30, align = "CENTER", noHighlight = true,
              text = function(r) return (r.kind == "run" and r.rec.w) and UI.Glyph("share-2", "textDim", 12) or "" end,
              onClick = function(r, _, cell) if r.kind == "run" and r.rec.w then shareMenu(cell, r.rec) end end,
              tip = function(r) if r.kind == "run" and r.rec.w then return L.RUN_SHARE, { L.RUN_SHARE_TIP } end end },
        },
        onClick = function(r) if r.kind == "run" then openRun(r.rec) end end,
        onEnter = function(frame, r)
            if r.kind ~= "run" then return end
            local head, why = Runs.Invalid(r.rec)
            local lines = groupTip(r.rec)
            if head then table.insert(lines, 1, Theme.HexColor("bad", head) .. "  " .. Theme.HexColor("muted", why or "")) end
            if r.rec.w then lines[#lines + 1] = Theme.HexColor("muted", L.RUN_MINE_CLICK) end
            UI.Tooltip(frame, wingName(r.rec) .. "  ·  " .. Runs.Format(Runs.Final(r.rec)), lines)
        end,
        searchText = function(r)
            if r.kind == "head" then return "" end
            local parts = { wingName(r.rec) }
            for _, sp in ipairs(r.rec.s or {}) do parts[#parts + 1] = Data.BossName(sp.b or "") end
            for _, m in ipairs(r.rec.g or {}) do parts[#parts + 1] = Names.Display(m.k) end
            return table.concat(parts, " ")
        end,
    })
    mineList:SetPoint("BOTTOMRIGHT")
    mineList:SetEmptyText(L.RUN_MINE_EMPTY, L.RUN_MINE_HINT, "timer")
    -- week rows: one label across the row (the date column is too narrow for it)
    local mineDraw = mineList.Draw
    function mineList:Draw()
        mineDraw(self)
        for _, line in ipairs(self.lines) do
            if not line.week then
                line.week = UI.Text(line, 11, "accent", nil, nil, true)
                line.week:SetPoint("LEFT", 12, 0); line.week:SetPoint("RIGHT", -12, 0)
                line.week:SetWordWrap(false)
            end
            local row = line:IsShown() and line.row
            local isHead = row and row.kind == "head"
            line.week:SetText(isHead and ns.Upper(row.label) or "")
            line.week:SetShown(isHead and true or false)
        end
    end

    -- Monday 00:00 of this week (local time)
    local WEEK = 7 * 86400
    local function weekStart()
        local t = date("*t", ns.Now())
        local back = (t.wday + 5) % 7
        return time({ year = t.year, month = t.month, day = t.day - back, hour = 0, min = 0, sec = 0 })
    end

    local function bannerShow()
        local run = Runs.Active()
        -- only while a run really goes on (started, inside its instance)
        local live = Runs.Live(run)
        banner:SetShown(live)
        if not live then ns.OnUpdate(banner, "Page.lua:923", nil); return end
        -- the wing: known after the first kill (wings of one instance share the ID)
        local d = run.w and Data.BY_KEY[run.w]
        if not d and #(Data.BY_INST[run.i] or {}) == 1 then d = Data.BY_INST[run.i][1] end
        banner.kicker:SetText(ns.Upper(L.RUN_LIVE_KICK:format(d and d.name or run.n or "?")))
        local deaths = L.RUN_DEATHS_N:format(run.d or 0)
        local sub
        if d then
            local missing = Data.Missing(d.key, run.s)
            local done = #d.required - #missing
            sub = missing[1] and L.RUN_LIVE_SUB:format(done, #d.required, Data.BossName(missing[1]), deaths)
                or L.RUN_LIVE_SUB_N:format(done, deaths)
        else
            sub = L.RUN_LIVE_SUB_N:format(#(run.s or {}), deaths)
        end
        banner.sub:SetText(sub)
        banner.time:SetText(Runs.Format(Runs.Elapsed(run)))
        -- against your best at the last split
        local vs = ""
        local last = run.s and run.s[#run.s]
        local ref = d and last and Runs.Best(d.key, "pb")
        local at = ref and Runs.SplitOf(ref, last.b)
        if at then
            local dv = last.s - at
            vs = Theme.HexColor(dv <= 0 and "good" or "bad", L.RUN_LIVE_VS:format(Runs.Delta(dv)))
        end
        banner.vs:SetText(vs)
        local w = banner:GetWidth() or 600
        banner.kicker:SetWidth(math.max(60, w - 170)); banner.sub:SetWidth(math.max(60, w - 170)); banner.vs:SetWidth(150)
        ns.OnUpdate(banner, "Page.lua:952", liveTick)
    end

    function mine.Refresh()
        bannerShow()
        layoutMine()
        -- personal bests as they happened: every valid run of the account in time order
        local all = {}
        for _, char in pairs(ns.db.chars or {}) do
            for _, r in ipairs(type(char.runs) == "table" and char.runs.history or {}) do
                if Runs.Valid(r) then all[#all + 1] = r end
            end
        end
        table.sort(all, function(a, b) return (a.t or 0) < (b.t or 0) end)
        local bestSoFar, info = {}, {}
        for _, r in ipairs(all) do
            local before = bestSoFar[r.w]
            local f = Runs.Final(r)
            info[r] = { newBest = not before or f < before, delta = before and f - before }
            if not before or f < before then bestSoFar[r.w] = f end
        end
        -- guild rank of own runs (top 10)
        local ranks = {}
        for _, list in pairs(byWing("guild")) do
            for i, r in ipairs(list) do
                if i > 10 then break end
                ranks[r.id] = i
            end
        end
        local history = Runs.Store().history
        local sorted = {}
        for _, rec in ipairs(history) do sorted[#sorted + 1] = rec end
        table.sort(sorted, function(a, b) return (a.t or 0) > (b.t or 0) end)
        local start = weekStart()
        local rows, lastWeek = {}, nil
        local clears, wings, pbs, pbsWeek, records, recordName, flawless = 0, {}, 0, 0, 0, nil, 0
        local nWings = 0
        for _, rec in ipairs(sorted) do
            local t = rec.t or 0
            local wk = t >= start and 0 or (math.floor((start - t - 1) / WEEK) + 1)
            if wk ~= lastWeek then
                lastWeek = wk
                local label = wk == 0 and L.RUN_WEEK_THIS or (wk == 1 and L.RUN_WEEK_LAST or L.RUN_WEEK_OF:format(date("%d.%m.", start - wk * WEEK)))
                rows[#rows + 1] = { kind = "head", key = "wk:" .. wk, label = label }
            end
            local valid = Runs.Valid(rec)
            local pi = info[rec] or {}
            local rank = valid and ranks[rec.id] or nil
            rows[#rows + 1] = { kind = "run", key = rec.id, rec = rec, valid = valid, newBest = pi.newBest, delta = pi.delta, rank = rank }
            if valid then
                clears = clears + 1
                if not wings[rec.w] then wings[rec.w] = true; nWings = nWings + 1 end
                if pi.newBest then pbs = pbs + 1; if t >= start then pbsWeek = pbsWeek + 1 end end
                if rank == 1 then records = records + 1; recordName = recordName or Data.Name(rec.w) end
                if (rec.d or 0) == 0 then flawless = flawless + 1 end
            end
        end
        mineList:SetRows(rows)
        tiles[1].value:SetText(tostring(clears)); tiles[1].sub:SetText(L.RUN_ST_CLEARS_SUB:format(nWings))
        tiles[2].value:SetText(tostring(pbs)); tiles[2].sub:SetText(L.RUN_ST_PB_SUB:format(pbsWeek))
        tiles[3].value:SetText(tostring(records))
        tiles[3].sub:SetText(recordName and (records > 1 and L.RUN_ST_GUILD_MORE:format(recordName, records - 1) or recordName) or L.RUN_ST_GUILD_NONE)
        tiles[4].value:SetText(tostring(flawless)); tiles[4].sub:SetText(L.RUN_ST_FLAWLESS_SUB)
    end
    tabs.mine = mine

    ---------------------------------------------------------------------
    -- Bosses: per instance – kill rate, pulls, wipes, fastest, first try
    ---------------------------------------------------------------------
    local boss = CreateFrame("Frame", nil, holder)
    boss:SetAllPoints()
    local bSeg = UI.Segmented(boss, 240, { { value = "char", text = L.STATS_THIS_CHAR }, { value = "all", text = L.STATS_ALL_CHARS } },
        function() return state.bossWhich end, function(v) state.bossWhich = v; boss.Refresh() end)
    bSeg:SetPoint("TOPRIGHT")
    local bChips = UI.FilterChips(boss, {
        { value = "all", text = L.RUN_ALL, icon = "skull" },
        { value = "party", text = L.RUN_DUNGEONS, icon = "castle" },
        { value = "raid", text = L.RUN_RAIDS, icon = "crown" },
    }, function() return state.bossKind end, function(v) state.bossKind = v; boss.Refresh() end)
    bChips:SetPoint("TOPLEFT")
    bChips:SetPoint("RIGHT", bSeg, "LEFT", -12, 0)
    -- fight order of the known bosses (English and German names)
    local ORDER = {}
    for _, d in ipairs(Data.LIST) do
        for i, b in ipairs(d.bosses) do
            ORDER[b.n] = ORDER[b.n] or i
            if b.de then ORDER[b.de] = ORDER[b.de] or i end
        end
    end
    local RATE_COL = 2
    local bossList = UI.List(boss, {
        noSort = true,
        columns = {
            { key = "name", title = L.RUN_COL_BOSS, flex = true, minWidth = 130,
              text = function(r)
                  if r.kind == "head" then return Theme.HexColor("accent", ns.Upper(r.name)) end
                  return Theme.HexColor("text", r.name)
              end },
            { key = "rate", title = L.RUN_COL_RATE, width = 170, align = "RIGHT", noHighlight = true,
              text = function(r)
                  if r.kind == "head" then return "" end
                  local pct = math.floor(r.rate * 100 + 0.5)
                  return Theme.HexColor(pct >= 100 and "good" or "warn", pct .. " %")
              end },
            { key = "p", title = L.RUN_COL_PULLS, width = 56, align = "RIGHT",
              text = function(r) return r.kind == "head" and "" or tostring(r.p or 0) end },
            { key = "w", title = L.RUN_COL_WIPES, width = 56, align = "RIGHT",
              text = function(r)
                  if r.kind == "head" then return "" end
                  return Theme.HexColor((r.w or 0) > 0 and "warn" or "muted", tostring(r.w or 0))
              end },
            { key = "best", title = L.RUN_COL_FASTEST, width = 66, align = "RIGHT", optional = 2,
              text = function(r)
                  if r.kind == "head" then return "" end
                  return r.best and Runs.Format(r.best) or Theme.HexColor("muted", "–")
              end },
            { key = "ft", title = L.RUN_COL_FIRSTTRY, width = 74, align = "CENTER", optional = 1,
              text = function(r)
                  if r.kind == "head" then return "" end
                  return (r.ft or 0) > 0 and (UI.Glyph("check", "good", 11) .. " " .. Theme.HexColor("good", tostring(r.ft))) or Theme.HexColor("muted", "–")
              end },
        },
        searchText = function(r) return r.kind == "head" and r.name or (r.name .. " " .. (r.where or "")) end,
    })
    bossList:SetPoint("TOPLEFT", 0, -32)
    bossList:SetPoint("BOTTOMRIGHT")
    bossList:SetEmptyText(L.STATS_EMPTY)
    -- the kill rate as a bar left of the percent; instance rows carry runs and wipes on the right
    local bossDraw = bossList.Draw
    function bossList:Draw()
        bossDraw(self)
        for _, line in ipairs(self.lines) do
            local cell, row = line.cells[RATE_COL], line:IsShown() and line.row
            if not cell.track then
                cell.track = UI.Fill(cell, "rowAlt", "BORDER"); cell.track:SetHeight(6)
                cell.track:SetPoint("LEFT", 0, 0)
                cell.bar = UI.Fill(cell, "good", "ARTWORK"); cell.bar:SetHeight(6)
                cell.bar:SetPoint("LEFT", 0, 0)
                line.headRight = UI.Text(line, 11, "muted", "RIGHT")
                line.headRight:SetPoint("RIGHT", -10, 0)
            end
            local isBoss = row and row.kind == "boss" and cell:IsShown()
            if isBoss then
                local full = math.max(10, (cell:GetWidth() or 160) - 52)
                cell.track:SetWidth(full); cell.track:Show()
                cell.bar:SetVertexColor(Theme.Color(row.rate >= 1 and "good" or ((row.k or 0) > 0 and "warn" or "bad")))
                Motion.GlideWidth(cell.bar, row.rate, full, 1, row.key)
                cell.bar:Show()
            else
                cell.track:Hide(); cell.bar:Hide()
            end
            local isHead = row and row.kind == "head"
            line.headRight:SetText(isHead and L.RUN_BOSS_HEAD:format(row.runs or 0, row.wipes or 0) or "")
            line.headRight:SetShown(isHead and true or false)
        end
    end
    function boss.Refresh()
        bChips:Refresh(); bSeg:Refresh()
        -- (boss numbers come from the statistics module; switched off: none)
        local s = ns.Stats and ns.Stats.Collect(state.bossWhich) or { bosses = {}, instances = {} }
        local groups, counts = {}, { all = 0, party = 0, raid = 0 }
        for _, b in pairs(s.bosses) do
            local kind = b.kind or "party"
            counts.all = counts.all + 1
            counts[kind] = (counts[kind] or 0) + 1
            if state.bossKind == "all" or state.bossKind == kind then
                local where = b.where or L.RUN_BOSS_OTHER
                local g = groups[where]
                if not g then g = { name = where, bosses = {}, wipes = 0 }; groups[where] = g end
                local pulls = math.max(b.p or 0, (b.k or 0) + (b.w or 0))
                g.bosses[#g.bosses + 1] = { kind = "boss", key = b.name, name = b.name, where = b.where, p = pulls, w = b.w, k = b.k,
                    best = b.best, ft = b.ft, rate = pulls > 0 and (b.k or 0) / pulls or 0 }
                g.wipes = g.wipes + (b.w or 0)
            end
        end
        for k, n in pairs(counts) do bChips:SetCount(k, n) end
        local list = {}
        for _, g in pairs(groups) do list[#list + 1] = g end
        table.sort(list, function(a, b) return a.name < b.name end)
        local rows = {}
        for _, g in ipairs(list) do
            local inst = s.instances[g.name]
            rows[#rows + 1] = { kind = "head", key = "h:" .. g.name, name = g.name, runs = inst and inst.runs or 0, wipes = g.wipes }
            table.sort(g.bosses, function(a, b)
                local oa, ob = ORDER[a.name] or 99, ORDER[b.name] or 99
                if oa ~= ob then return oa < ob end
                return a.name < b.name
            end)
            for _, r in ipairs(g.bosses) do rows[#rows + 1] = r end
        end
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
        timer:Toggle(L.RUN_SET_TIMER_SHOW, get("timer"), set("timer"), { tip = L.RUN_SET_TIMER_SHOW_TIP,
            more = ns.QoLKit.TextOptions(o, "time", nil, function() ns.Fire("LG_RUNS") end, nil, { color = { 1, 1, 1 } }),
            moreTitle = L.RUN_TIMER_TIME_TEXT })
        timer:Toggle(L.RUN_SET_SPLITS, get("splits"), set("splits"))
        timer:Segment(L.RUN_SET_COMPARE, { { value = "pb", text = L.RUN_PERSONAL }, { value = "guild", text = L.RUN_GUILD_RECORD } },
            get("compare"), set("compare"), { width = 220, tip = L.RUN_SET_COMPARE_TIP })
        timer:Toggle(L.RUN_SET_HIDECOMBAT, get("hideCombat"), set("hideCombat"), { tip = L.RUN_SET_HIDECOMBAT_TIP })
        timer:Slider(L.RUN_SET_ROWS, 3, 12, 1, get("rows"), set("rows"))
        timer:Slider(L.CD_SCALE, 0.6, 1.6, 0.05, get("scale"), set("scale"), { fmt = function(v) return ("%d %%"):format(v * 100 + 0.5) end })
        timer:Buttons({ { L.MOVE_ELEMENTS, function() ns.Window.ToggleMovers() end, width = 160, icon = "move" },
            { L.RUN_SET_PREVIEW, function() ns.RunsTimer.Test() end, width = 160, icon = "flag" } }, { col = 0 })
        UI.ClickThroughRow(timer, "runTimer")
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

    ---------------------------------------------------------------------
    -- Overview: the latest run big, a few numbers, recent runs, fresh records
    ---------------------------------------------------------------------
    local home = CreateFrame("Frame", nil, holder)
    home:SetAllPoints()
    home:Hide()

    -- a run opens on the leaderboard with its splits
    local function openRun(rec)
        if not rec or not rec.w then return end
        local d = Data.BY_KEY[rec.w]
        state.kind = d and d.kind or state.kind
        state.wing, state.which = rec.w, "guild"
        state.selected = rec.id
        Page.ShowTab("lb")
    end

    -- what a run is: guild record, personal best, place in the guild
    local function standing(rec, guild, pb)
        local list = guild[rec.w] or {}
        local place
        for i, r in ipairs(list) do if r.id == rec.id then place = i; break end end
        if place == 1 then return Theme.HexColor("tier3", UI.Glyph("trophy", "tier3", 11) .. " " .. L.RUN_KICK_RECORD), place end
        local mine = (pb[rec.w] or {})[1]
        if mine and mine.id == rec.id then return Theme.HexColor("accent", UI.Glyph("star-filled", "accent", 10) .. " " .. L.RUN_PB), place end
        if place and list[1] then
            return Theme.HexColor("muted", L.RUN_RANK_GUILD:format(place) .. "  ·  +" .. Runs.Format(Runs.Final(rec) - Runs.Final(list[1]))), place
        end
        return "", place
    end

    -- latest run: the dungeon's picture behind it
    local latest = CreateFrame("Button", nil, home, "BackdropTemplate")
    UI.Skin(latest, "panel", "borderDim")
    latest:SetPoint("TOPLEFT"); latest:SetPoint("TOPRIGHT")
    latest:SetHeight(150)
    latest.art = latest:CreateTexture(nil, "BACKGROUND", nil, 1)
    latest.art:SetPoint("TOPLEFT", 1, -1); latest.art:SetPoint("BOTTOMRIGHT", -1, 1)
    latest.shade = latest:CreateTexture(nil, "BACKGROUND", nil, 2)
    latest.shade:SetTexture(Theme.WHITE); latest.shade:SetAllPoints(latest.art)
    if latest.shade.SetGradient and CreateColor then
        pcall(latest.shade.SetGradient, latest.shade, "HORIZONTAL", CreateColor(0.05, 0.05, 0.06, 0.95), CreateColor(0.05, 0.05, 0.06, 0.35))
    else latest.shade:SetVertexColor(0.05, 0.05, 0.06, 0.7) end
    latest.kicker = UI.Text(latest, 11, "accent", nil, nil, true); latest.kicker:SetPoint("TOPLEFT", 20, -18)
    latest.name = UI.Text(latest, 22, "text", nil, nil, true); latest.name:SetPoint("TOPLEFT", 20, -36)
    latest.time = UI.Text(latest, 40, "text", nil, nil, true); latest.time:SetPoint("TOPLEFT", 20, -70)
    latest.badge = UI.Text(latest, 13, "text", nil, nil, true); latest.badge:SetPoint("BOTTOMLEFT", latest.time, "BOTTOMRIGHT", 14, 6)
    latest.tiles = CreateFrame("Frame", nil, latest)
    latest.tiles:SetSize(5 * (TILE_W + TILE_GAP) + 14, TILE_H)
    latest.tiles:SetPoint("BOTTOMRIGHT", -20, 20)
    latest.deaths = UI.Text(latest, 12, "muted", "RIGHT", nil, true); latest.deaths:SetPoint("BOTTOMRIGHT", latest.tiles, "TOPRIGHT", 0, 8)
    latest.empty = UI.Empty(latest); latest.empty:SetPoint("CENTER")
    for _, fs in ipairs({ latest.kicker, latest.name }) do fs:SetWordWrap(false) end
    latest:SetScript("OnClick", function(self) openRun(self.rec) end)
    latest:SetScript("OnEnter", function(self)
        if not self.rec then return end
        self:SetBackdropBorderColor(Theme.Color("accentDim"))
        local lines = groupTip(self.rec)
        lines[#lines + 1] = Theme.HexColor("muted", L.RUN_OPEN_TIP)
        UI.Tooltip(self, Data.Name(self.rec.w), lines)
    end)
    latest:SetScript("OnLeave", function(self) GameTooltip:Hide(); self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
    latest:SetScript("OnSizeChanged", function(self)
        local on = self.rec and ns.RunsArt.Paint(self.art, self.rec.w, self:GetWidth() - 2, self:GetHeight() - 2)
        self.shade:SetShown(on and true or false)
    end)

    -- four numbers
    local stats = {}
    for i = 1, 4 do
        local s = UI.Panel(home, "panel", "borderDim")
        s:SetHeight(62)
        s.value = UI.Text(s, 22, "text", nil, nil, true); s.value:SetPoint("TOPLEFT", 14, -10)
        s.label = UI.Text(s, 11, "muted", nil, nil, true); s.label:SetPoint("TOPLEFT", 14, -40)
        s.label:SetWordWrap(false)
        stats[i] = s
    end

    -- recent runs (left) and fresh records (right)
    local recentHead = UI.Text(home, 11, "muted", nil, nil, true)
    local freshHead = UI.Text(home, 11, "muted", nil, nil, true)
    recentHead:SetText(ns.Upper(L.RUN_RECENT)); freshHead:SetText(ns.Upper(L.RUN_FRESH))
    local recentBox = CreateFrame("Frame", nil, home)
    local freshBox = UI.Panel(home, "panel", "borderDim")
    local ROW_H, ROW_GAP, THUMB_W = 48, 6, 112
    local recentRows, freshRows = {}, {}
    local function recentRow(i)
        local r = recentRows[i]
        if r then return r end
        r = CreateFrame("Button", nil, recentBox, "BackdropTemplate")
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        UI.Skin(r, "panel", "borderDim")
        r:SetHeight(ROW_H)
        r.thumbBg = UI.Fill(r, "input", "BACKGROUND")
        r.thumbBg:SetPoint("TOPLEFT", 1, -1); r.thumbBg:SetPoint("BOTTOMLEFT", 1, 1); r.thumbBg:SetWidth(THUMB_W)
        r.thumb = r:CreateTexture(nil, "ARTWORK")
        r.thumb:SetAllPoints(r.thumbBg)
        r.name = UI.Text(r, 13, "text", nil, nil, true); r.name:SetPoint("TOPLEFT", THUMB_W + 12, -8)
        r.sub = UI.Text(r, 11, "muted"); r.sub:SetPoint("TOPLEFT", THUMB_W + 12, -27)
        r.time = UI.Text(r, 17, "text", "RIGHT", nil, true); r.time:SetPoint("TOPRIGHT", -12, -7)
        r.badge = UI.Text(r, 11, "text", "RIGHT", nil, true); r.badge:SetPoint("TOPRIGHT", -12, -28)
        r.tiles = CreateFrame("Frame", nil, r)
        r.tiles:SetSize(5 * (TILE_W + TILE_GAP) + 14, TILE_H)
        for _, fs in ipairs({ r.name, r.sub }) do fs:SetWordWrap(false); fs:SetJustifyH("LEFT") end
        r:SetScript("OnClick", function(self, button)
            if not self.rec then return end
            if button == "RightButton" then shareMenu(self, self.rec) else openRun(self.rec) end
        end)
        r:SetScript("OnEnter", function(self)
            if not self.rec then return end
            self:SetBackdropBorderColor(Theme.Color("accentDim"))
            local lines = groupTip(self.rec)
            lines[#lines + 1] = Theme.HexColor("muted", L.RUN_ROW_TIP)
            UI.Tooltip(self, Data.Name(self.rec.w) .. "  ·  " .. Runs.Format(Runs.Final(self.rec)), lines)
        end)
        r:SetScript("OnLeave", function(self) GameTooltip:Hide(); self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
        recentRows[i] = r
        return r
    end
    local function freshRow(i)
        local r = freshRows[i]
        if r then return r end
        r = CreateFrame("Button", nil, freshBox)
        r:SetHeight(40)
        r.hl = UI.Fill(r, "hover", "BACKGROUND"); r.hl:SetAllPoints(); r.hl:Hide()
        r.icon = UI.Icon(r, "trophy", 14, "tier3"); r.icon:SetPoint("LEFT", 12, 0)
        r.name = UI.Text(r, 12, "text", nil, nil, true); r.name:SetPoint("TOPLEFT", 34, -6)
        r.sub = UI.Text(r, 11, "muted"); r.sub:SetPoint("TOPLEFT", 34, -22)
        r.time = UI.Text(r, 13, "tier3", "RIGHT", nil, true); r.time:SetPoint("RIGHT", -12, 0)
        for _, fs in ipairs({ r.name, r.sub }) do fs:SetWordWrap(false); fs:SetJustifyH("LEFT") end
        r:SetScript("OnClick", function(self) openRun(self.rec) end)
        r:SetScript("OnEnter", function(self) self.hl:Show() end)
        r:SetScript("OnLeave", function(self) self.hl:Hide() end)
        freshRows[i] = r
        return r
    end
    local recentEmpty = UI.Empty(recentBox); recentEmpty:SetPoint("CENTER")
    local freshEmpty = UI.Text(freshBox, 11, "muted", "CENTER"); freshEmpty:SetPoint("CENTER")

    local data = { recent = {}, fresh = {} }
    local function drawLists()
        local guild, pb = data.guild or {}, data.pb or {}
        -- recent: as many as fit
        local h = recentBox:GetHeight() or 0
        local w = recentBox:GetWidth() or 0
        local fit = math.max(0, math.floor((h + ROW_GAP) / (ROW_H + ROW_GAP)))
        local n = 0
        for i, rec in ipairs(data.recent) do
            if i > fit then break end
            local r = recentRow(i)
            r.rec = rec
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + ROW_GAP)); r:SetPoint("TOPRIGHT", 0, -(i - 1) * (ROW_H + ROW_GAP))
            r.name:SetText(Data.Name(rec.w))
            local died = (rec.d or 0) > 0 and ("  ·  " .. Theme.HexColor("warn", L.RUN_DEATHS_N:format(rec.d))) or ""
            r.sub:SetText(ns.Ago(rec.t or 0) .. died)
            r.time:SetText(Runs.Format(Runs.Final(rec)))
            r.badge:SetText((standing(rec, guild, pb)))
            -- tiles between the name and the time when there is room
            local NAME_W = 190
            local room = w - (THUMB_W + 12 + NAME_W) - 130
            local tw = r.tiles:GetWidth()
            r.tiles:ClearAllPoints()
            r.tiles:SetPoint("LEFT", r, "LEFT", THUMB_W + 12 + NAME_W, 0)
            if room >= tw then drawTiles(r.tiles, rec, tw); r.tiles:Show() else r.tiles:Hide() end
            r.name:SetWidth(room >= tw and NAME_W - 10 or math.max(60, w - THUMB_W - 140))
            r.sub:SetWidth(r.name:GetWidth())
            ns.RunsArt.Paint(r.thumb, rec.w, THUMB_W, ROW_H - 2)
            r:Show()
            n = i
        end
        for i = n + 1, #recentRows do recentRows[i]:Hide() end
        recentEmpty:SetShown(#data.recent == 0)
        if #data.recent == 0 then recentEmpty:Set("flag", L.RUN_EMPTY, L.RUN_EMPTY_HINT) end
        -- fresh records
        local fh = freshBox:GetHeight() or 0
        local ffit = math.max(0, math.floor((fh - 8) / 40))
        local m = 0
        for i, rec in ipairs(data.fresh) do
            if i > ffit then break end
            local r = freshRow(i)
            r.rec = rec
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -4 - (i - 1) * 40); r:SetPoint("TOPRIGHT", 0, -4 - (i - 1) * 40)
            r.name:SetText(Data.Name(rec.w))
            r.sub:SetText(ns.Ago(rec.t or 0))
            r.time:SetText(Runs.Format(Runs.Final(rec)))
            local fw = (freshBox:GetWidth() or 280) - 34 - 70
            r.name:SetWidth(math.max(40, fw)); r.sub:SetWidth(math.max(40, fw))
            r:Show()
            m = i
        end
        for i = m + 1, #freshRows do freshRows[i]:Hide() end
        freshEmpty:SetShown(#data.fresh == 0)
        freshEmpty:SetText(L.RUN_FRESH_NONE)
    end

    local function layoutHome()
        local W, H = home:GetWidth() or 0, home:GetHeight() or 0
        if W <= 0 then return end
        local gap = 12
        local sw = math.floor((W - 3 * gap) / 4)
        for i, s in ipairs(stats) do
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", latest, "BOTTOMLEFT", (i - 1) * (sw + gap), -gap)
            s:SetWidth(sw)
        end
        local fw = W >= 820 and math.min(320, math.floor(W * 0.32)) or 0
        freshBox:SetShown(fw > 0); freshHead:SetShown(fw > 0)
        recentHead:ClearAllPoints(); recentHead:SetPoint("TOPLEFT", stats[1], "BOTTOMLEFT", 2, -18)
        recentBox:ClearAllPoints()
        recentBox:SetPoint("TOPLEFT", stats[1], "BOTTOMLEFT", 0, -38)
        recentBox:SetPoint("BOTTOMRIGHT", home, "BOTTOMRIGHT", fw > 0 and -(fw + 14) or 0, 0)
        freshHead:ClearAllPoints(); freshHead:SetPoint("TOPLEFT", recentBox, "TOPRIGHT", 16, 20)
        freshBox:ClearAllPoints()
        freshBox:SetPoint("TOPLEFT", recentBox, "TOPRIGHT", 14, 0)
        freshBox:SetPoint("BOTTOMRIGHT", home, "BOTTOMRIGHT")
        latest:SetHeight(H < 520 and 116 or 150)
        latest.time:SetPoint("TOPLEFT", 20, H < 520 and -62 or -70)
        drawLists()
    end
    home:SetScript("OnSizeChanged", layoutHome)
    recentBox:SetScript("OnSizeChanged", drawLists)
    freshBox:SetScript("OnSizeChanged", drawLists)

    function home.Refresh()
        local guild, pb = byWing("guild"), byWing("pb")
        data.guild, data.pb = guild, pb
        local all = {}
        for _, list in pairs(guild) do for _, r in ipairs(list) do all[#all + 1] = r end end
        table.sort(all, function(a, b) return (a.t or 0) > (b.t or 0) end)
        data.recent = all
        -- records: every dungeon's #1, newest first
        local fresh, now = {}, ns.Now()
        local week, month, mine, withRec = 0, 0, 0, 0
        for _, list in pairs(guild) do
            if list[1] then
                fresh[#fresh + 1] = list[1]
                withRec = withRec + 1
                if (list[1].t or 0) >= now - 30 * 86400 then month = month + 1 end
                if hasMe(list[1]) then mine = mine + 1 end
            end
        end
        for _, r in ipairs(all) do if (r.t or 0) >= now - 7 * 86400 then week = week + 1 end end
        table.sort(fresh, function(a, b) return (a.t or 0) > (b.t or 0) end)
        data.fresh = fresh
        local total = 0
        for _, d in ipairs(Data.LIST) do if d.kind == "party" then total = total + 1 end end
        local V = {
            { tostring(week), L.RUN_STAT_WEEK },
            { tostring(month), L.RUN_STAT_RECORDS },
            { withRec .. Theme.HexColor("muted", " / " .. total), L.RUN_STAT_DUNGEONS },
            { tostring(mine), L.RUN_STAT_MINE },
        }
        for i, s in ipairs(stats) do s.value:SetText(V[i][1]); s.label:SetText(ns.Upper(V[i][2])) end

        -- the latest run
        local rec = all[1]
        latest.rec = rec
        local has = rec ~= nil
        for _, k in ipairs({ "kicker", "name", "time", "badge", "tiles", "deaths" }) do latest[k]:SetShown(has) end
        latest.empty:SetShown(not has)
        if has then
            latest.kicker:SetText(ns.Upper(L.RUN_LATEST:format(ns.Ago(rec.t or 0))))
            latest.name:SetText(Data.Name(rec.w))
            latest.time:SetText(Runs.Format(Runs.Final(rec)))
            local badge, place = standing(rec, guild, pb)
            latest.time:SetTextColor(Theme.Color(place == 1 and "tier3" or "text"))
            latest.badge:SetText(badge)
            latest.deaths:SetText(Theme.HexColor((rec.d or 0) == 0 and "good" or "warn", L.RUN_DEATHS_N:format(rec.d or 0)))
            drawTiles(latest.tiles, rec, latest.tiles:GetWidth())
            local on = ns.RunsArt.Paint(latest.art, rec.w, (latest:GetWidth() or 600) - 2, (latest:GetHeight() or 150) - 2)
            latest.shade:SetShown(on and true or false)
        else
            latest.art:Hide(); latest.shade:Hide()
            latest.empty:Set("flag", L.RUN_EMPTY, L.RUN_EMPTY_HINT)
        end
        layoutHome()
    end
    tabs.home = home

    local bar = UI.SubTabs(content, {
        { key = "home", title = L.RUN_TAB_HOME }, { key = "lb", title = L.RUN_TAB_LEADERBOARD }, { key = "mine", title = L.RUN_TAB_MINE },
        { key = "boss", title = L.RUN_TAB_BOSSES }, { key = "settings", title = L.SETTINGS_TAB, icon = "settings", iconOnly = true },
    }, function(key)
        home:SetShown(key == "home"); lb:SetShown(key == "lb"); mine:SetShown(key == "mine")
        boss:SetShown(key == "boss"); settingsTab:SetShown(key == "settings")
        tabs[key].Refresh()
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("home")
    Page.ShowTab = function(key) bar:Select(key == "settings" and "settings" or key) end
    page.ShowSettings = function() bar:Select("settings") end
    settingsTab.form.reveal = page.ShowSettings

    page.searchHint = L.RUN_SEARCH
    -- leaderboard: instances are found by name or by a player of their top 10;
    -- the first hit opens when the open instance has none
    lb.SearchHits = function(q)
        lb.Refresh()
        return wingList:SearchHits(q)
    end
    lb.SearchApply = function(q)
        if q and q:find("%S") then
            local here, firstKey
            for _, r in ipairs(wingList.rows) do
                if r.kind == "wing" and wingList:RowMatches(r, q) then
                    firstKey = firstKey or r.key
                    if r.key == state.wing then here = true end
                end
            end
            if firstKey and not here then state.wing = firstKey; state.selected = nil; lb.Refresh() end
        end
        wingList:ShowFirstHit(q)
        lbList:ShowFirstHit(q)
    end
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
