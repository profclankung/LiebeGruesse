-- Raid analysis, the timeline: when each pull was, the pauses between them and
-- the same raid of the week before.
local _, ns = ...
local A = ns.Analysis
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Kit = A.Kit

local LONG, SLOW = 720, 420     -- a pause from 12 min red, from 7 min yellow

local function mins(sec) return L.AN_MIN:format(math.floor(sec / 60 + 0.5)) end

-- { info, pulls = { { p, i, at, l, ok, gap } }, pause, longest, wipes, bosses }
function A.TimelineData(key)
    local e = A.RaidInfo(key)
    if not e then return nil end
    local d = { info = e, pulls = {}, wipes = 0, bosses = 0, longest = nil }
    local before, wiped = nil, {}
    for i, p in ipairs(A.PullsOf(key)) do
        local q = { p = p, i = i, at = p.at or 0, l = A.Length(p), ok = A.Killed(p) }
        q.gap = before and math.max(0, q.at - before.at - before.l) or nil
        if q.gap and (not d.longest or q.gap > d.longest.gap) then d.longest = q end
        if not q.ok then
            d.wipes = d.wipes + 1
            local id = p.e or p.n
            if not wiped[id] then wiped[id] = true; d.bosses = d.bosses + 1 end
        end
        d.pulls[#d.pulls + 1] = q
        before = q
    end
    d.span = math.max(1, e.stop - e.at)
    d.pause = math.max(0, d.span - e.secs)
    return d
end

local function openPull(q, opts)
    A.selected = q.p.id
    opts.go("pulls")
    A.Redraw()
end

-- one line of bars: the raid's evening from left to right
local function makeLine(parent, opts, dim)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(28)
    f.day = UI.Text(f, 11, dim and "textDim" or "text", nil, nil, true); f.day:SetPoint("TOPLEFT", 0, -1)
    f.time = UI.Text(f, 10.5, "textDim"); f.time:SetPoint("TOPLEFT", 0, -15)
    f.track = CreateFrame("Frame", nil, f)
    f.track:SetPoint("TOPLEFT", 92, 0); f.track:SetPoint("BOTTOMRIGHT", 0, 0)
    local bg = f.track:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.45)
    f.bars = {}
    function f:Fill(d, span)
        self.data, self.span = d, span
        self.day:SetText(d.info.day)
        self.time:SetText(("%s – %s"):format(date("%H:%M", d.info.at), date("%H:%M", d.info.stop)))
        self:Place()
    end
    function f:Place()
        local d = self.data
        if not d then return end
        local w = self.track:GetWidth() or 0
        for i = 1, math.max(#d.pulls, #self.bars) do
            local q, b = d.pulls[i], self.bars[i]
            if q and not b then
                b = CreateFrame("Button", nil, self.track)
                b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetAllPoints()
                b:SetScript("OnEnter", function(s)
                    s:SetAlpha(1)
                    UI.Tooltip(s, ("#%d %s"):format(s.q.i, s.q.p.n or L.AN_UNKNOWN), { ("%s · %s · %s"):format(date("%H:%M", s.q.at),
                        Theme.HexColor(s.q.ok and "good" or "bad", s.q.ok and L.AN_KILL or L.AN_WIPE), A.Clock(s.q.l)) })
                end)
                b:SetScript("OnLeave", function(s) s:SetAlpha(s.base); GameTooltip:Hide() end)
                b:SetScript("OnClick", function(s)
                    if A.RaidKey(s.q.p) ~= A.RaidShown() and A.RaidShown() ~= "all" then A.PickRaid(A.RaidKey(s.q.p)) end
                    openPull(s.q, opts)
                end)
                self.bars[i] = b
            end
            if b then b:SetShown(q ~= nil) end
            if q then
                b.q, b.base = q, dim and 0.6 or 0.9
                b:SetAlpha(b.base)
                local r, g, bl = Theme.Color(q.ok and "good" or "bad")
                b.fill:SetColorTexture(r * 0.8, g * 0.8, bl * 0.8, 1)
                local x = (q.at - d.info.at) / self.span * w
                local bw = math.max(4, q.l / self.span * w)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", self.track, "TOPLEFT", math.max(0, math.min(x, w - bw)), 0)
                b:SetSize(bw, 28)
            end
        end
    end
    f.track:SetScript("OnSizeChanged", function() f:Place() end)
    return f
end

function A.TimelineView(parent, opts)
    local v = CreateFrame("Frame", nil, parent)
    A.AddBanner(v, opts)
    v.tiles = {}
    for i = 1, 5 do
        local t = Kit.makeTile(v)
        if i == 1 then t:SetPoint("TOPLEFT", 0, -A.BANNER) else t:SetPoint("LEFT", v.tiles[i - 1], "RIGHT", 8, 0) end
        v.tiles[i] = t
    end
    local y = -A.BANNER - 74
    v.compare = UI.Check(v, L.AN_L_COMPARE:format(""), function() return A.Settings().compare end,
        function(on) A.Settings().compare = on; v:Draw() end)
    v.compare:SetPoint("TOPLEFT", 0, y)
    v.none = UI.Text(v, 11.5, "muted"); v.none:SetPoint("TOPLEFT", 0, y - 4); v.none:SetText(L.AN_L_NO_PREV)
    v.legend = UI.Text(v, 11.5, "text", "RIGHT"); v.legend:SetPoint("TOPRIGHT", 0, y - 4)
    v.legend:SetText(Theme.HexColor("good", "● ") .. L.AN_KILL .. "    " .. Theme.HexColor("bad", "● ") .. L.AN_WIPE)
    v.box = UI.Card(v, 3)
    v.box:SetPoint("TOPLEFT", 0, y - 28); v.box:SetPoint("TOPRIGHT", 0, y - 28)
    v.now, v.prev = makeLine(v.box, opts), makeLine(v.box, opts, true)
    v.now:SetPoint("TOPLEFT", 12, -10); v.now:SetPoint("TOPRIGHT", -12, -10)
    v.prev:SetPoint("TOPLEFT", 12, -46); v.prev:SetPoint("TOPRIGHT", -12, -46)
    v.table = UI.List(v, { rowHeight = 26, noSort = true, columns = {
        { key = "pull", title = L.AN_L_PULL, flex = true, minWidth = 160, text = function(q) return ("#%d %s"):format(q.i, q.p.n or L.AN_UNKNOWN) end },
        { key = "start", title = L.AN_L_START, width = 76, text = function(q) return date("%H:%M", q.at) end },
        { key = "gap", title = L.AN_L_PAUSE, width = 108, text = function(q)
            if not q.gap then return Theme.HexColor("muted", "–") end
            return Theme.HexColor(q.gap > LONG and "bad" or q.gap > SLOW and "warn" or "text", A.Clock(q.gap))
        end },
        { key = "result", title = L.AN_L_RESULT, width = 76, text = function(q)
            return Theme.HexColor(q.ok and "good" or "bad", q.ok and L.AN_KILL or L.AN_WIPE)
        end },
        { key = "len", title = L.AN_L_LENGTH, width = 76, text = function(q) return A.Clock(q.l) end },
        { key = "diff", title = L.AN_L_DIFF, width = 150, shown = function() return v.other ~= nil end, text = function(q)
            local was = q.ok and v.killTime and v.killTime[q.p.e or q.p.n]
            if not was then return Theme.HexColor("muted", "–") end
            local diff = q.l - was
            if diff == 0 then return "±0:00" end
            return Theme.HexColor(diff < 0 and "good" or "bad", (diff < 0 and "−" or "+") .. A.Clock(math.abs(diff)))
        end },
    }, onClick = function(q) openPull(q, opts) end })
    v.table:SetEmptyText(L.AN_EMPTY, L.AN_EMPTY_HINT, "chart-bar-big")
    v.foot = UI.Text(v, 11, "muted"); v.foot:SetPoint("BOTTOMLEFT", 0, 4); v.foot:SetText(L.AN_L_FOOT)
    v:SetScript("OnSizeChanged", function(self, w) Kit.layoutTiles(self.tiles, w or self:GetWidth()) end)

    function v:Draw()
        Kit.layoutTiles(self.tiles, self:GetWidth())
        local p = A.Selected()
        self:Head(p)
        local d = p and A.TimelineData(A.RaidKey(p))
        for _, t in ipairs(self.tiles) do t:SetShown(d ~= nil) end
        self.box:SetShown(d ~= nil); self.legend:SetShown(d ~= nil); self.foot:SetShown(d ~= nil)
        self.table:ClearAllPoints()
        self.table:SetPoint("BOTTOMRIGHT", 0, 22)
        if not d then
            self.compare:Hide(); self.none:Hide()
            self.table:SetPoint("TOPLEFT", 0, 0)
            self.table:SetRows({})
            return
        end
        local before = A.RaidBefore(d.info.key)
        self.compare:SetShown(before ~= nil); self.none:SetShown(before == nil)
        if before then self.compare.label:SetText(L.AN_L_COMPARE:format(before.day)); self.compare:Fit(); self.compare:Refresh() end
        local o = before and A.Settings().compare and A.TimelineData(before.key) or nil
        self.other = o
        self.killTime = {}
        if o then for _, q in ipairs(o.pulls) do if q.ok then self.killTime[q.p.e or q.p.n] = q.l end end end
        local span = math.max(d.span, o and o.span or 0)
        self.now:Fill(d, span)
        self.prev:SetShown(o ~= nil)
        if o then self.prev:Fill(o, span) end
        self.box:SetHeight(o and 84 or 48)
        local t = self.tiles
        local dt = o and d.span - o.span
        t[1]:Set(L.AN_L_RAID, mins(d.span), o and L.AN_L_TO:format((dt < 0 and "−" or "+") .. mins(math.abs(dt)), o.info.day) or L.AN_L_RAID_SUB,
            o and (dt <= 0 and "good" or "warn") or "muted", "clock")
        t[2]:Set(L.AN_L_FIGHTS, mins(d.info.secs), L.AN_L_FIGHTS_SUB:format(math.floor(math.min(1, d.info.secs / d.span) * 100 + 0.5)), "good", "swords")
        t[3]:Set(L.AN_L_BETWEEN, mins(d.pause), L.AN_L_BETWEEN_SUB, "warn", "hourglass")
        local lg = d.longest
        t[4]:Set(L.AN_L_LONGEST, lg and mins(lg.gap) or "–", lg and L.AN_L_BEFORE:format(lg.i) or L.AN_L_ONE,
            lg and (lg.gap > LONG and "bad" or lg.gap > SLOW and "warn") or "muted", "timer")
        t[5]:Set(L.AN_L_WIPES, tostring(d.wipes), d.wipes > 0 and L.AN_L_WIPES_SUB:format(d.bosses) or L.AN_T_NONE, d.wipes == 0 and "good" or "bad", "skull")
        self.table:SetPoint("TOPLEFT", 0, y - 28 - self.box:GetHeight() - 8)
        self.table:SetRows(d.pulls)
        self.table:Draw()
    end
    v:SetScript("OnShow", function(self) self:Draw() end)
    A.views[#A.views + 1] = v
    return v
end
