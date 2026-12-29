-- Raid analysis, the overview: every raid as a card with its picture – the last
-- one big, the others below. A click opens the raid.
local _, ns = ...
local A = ns.Analysis
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local GAP, PAD = 10, 5      -- between the cards; above the first (a card lifts by 4)

local function times(e) return ("%s · %s – %s"):format(e.day, date("%H:%M", e.at), date("%H:%M", e.stop)) end
A.RaidTimes = times

local function stats(e, hero)
    local out = { { (e.kills == e.n and Theme.HexColor("good", tostring(e.kills)) or tostring(e.kills)) .. Theme.HexColor("textDim", "/" .. e.n), L.AN_O_KILLS },
        { L.AN_MIN:format(math.floor(e.secs / 60 + 0.5)), L.AN_O_FIGHTS } }
    if hero then
        if e.score then out[#out + 1] = { Theme.HexColor(A.ScoreRole(e.score), tostring(e.score)), L.AN_O_SCORE } end
        out[#out + 1] = { e.sent .. Theme.HexColor("textDim", "/" .. e.total), L.AN_O_DATA }
    end
    return out
end
local function weak(e)
    if not e.weak then return Theme.HexColor("good", L.AN_O_ALL_GOOD) end
    return Theme.HexColor(A.ScoreRole(e.weakPct), ("%s %d%%"):format(e.weak, e.weakPct))
end

-- opts.go(tab): the other views of the same window or page
function A.OverviewView(parent, opts)
    local v = CreateFrame("Frame", nil, parent)
    v.filter = "all"
    v.count = UI.Text(v, 11.5, "muted")
    v.more = UI.Button(v, L.AN_MORE, 90, 24, function() UI.ContextMenu(A.MenuItems(opts)) end, "sliders-horizontal")
    v.more:SetPoint("TOPRIGHT", 0, 0)
    v.test = UI.Button(v, L.AN_TEST_END, 96, 24, function() A.Test() end, "x")
    v.test:SetPoint("RIGHT", v.more, "LEFT", -8, 0)
    v.scroll, v.child = UI.ScrollArea(v)
    v.scroll:SetPoint("TOPLEFT", 0, -30); v.scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    v.empty = UI.Text(v, 15, "textDim", "CENTER", nil, true)
    v.empty:SetPoint("CENTER", 0, 24); v.empty:SetText(L.AN_EMPTY)
    v.hint = UI.Text(v, 12, "muted", "CENTER")
    v.hint:SetPoint("TOP", v.empty, "BOTTOM", 0, -8); v.hint:SetWidth(460); v.hint:SetWordWrap(true)
    v.hint:SetText(L.AN_EMPTY_HINT_SHARE)
    v.cards = {}

    local function open(e, tab)
        A.PickRaid(e.key)
        opts.go(tab or "night")
        A.Redraw()
    end
    -- the chips: the raids there are, the last one first
    v.bars = {}
    local function chips(list)
        local items, seen = { { value = "all", text = L.AN_ALL_RAIDS, icon = false } }, {}
        for _, e in ipairs(list) do
            if not seen[e.place] and #items < 7 then
                seen[e.place] = true
                items[#items + 1] = { value = e.place, text = UI.RaidArt(e.place).pic and UI.RaidArt(e.place).short or e.title, icon = false }
            end
        end
        if not seen[v.filter] then v.filter = "all" end
        local sig = {}
        for i, it in ipairs(items) do sig[i] = it.text end
        sig = table.concat(sig, "|")
        for k, bar in pairs(v.bars) do bar:SetShown(k == sig) end
        if not v.bars[sig] then
            local bar = UI.FilterChips(v, items, function() return v.filter end, function(value) v.filter = value; v.fresh = true; v:Draw() end)
            bar:SetPoint("TOPLEFT", 0, 0)
            bar:SetPoint("RIGHT", v.test, "LEFT", -80, 0)
            v.bars[sig] = bar
        end
        v.bars[sig]:Refresh()
        local last = v.bars[sig].chips[#items]
        v.count:ClearAllPoints(); v.count:SetPoint("LEFT", last, "RIGHT", 10, 0)
    end

    function v:Layout()
        local w = (self.scroll:GetWidth() or 0) - 12
        if w <= 0 then return end
        local per = w >= 660 and 3 or 2
        local cw = (w - (per - 1) * GAP) / per
        local y, n = PAD, 0
        for i, c in ipairs(self.cards) do
            if c:IsShown() then
                c:ClearAllPoints()
                if i == 1 then
                    c:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -y); c:SetWidth(w)
                    y = y + c:GetHeight() + GAP
                else
                    local col, row = n % per, math.floor(n / per)
                    c:SetPoint("TOPLEFT", self.child, "TOPLEFT", col * (cw + GAP), -(y + row * (UI.RAID_CARD_H.mini + GAP)))
                    c:SetWidth(cw)
                    n = n + 1
                end
            end
        end
        self.child:SetHeight(math.max(1, y + math.ceil(n / per) * (UI.RAID_CARD_H.mini + GAP)))
        if self.scroll.UpdateBar then self.scroll.UpdateBar() end
    end
    function v:Draw()
        local all = {}
        for _, r in ipairs(A.Raids()) do all[#all + 1] = A.RaidInfo(r.key) end
        self.test:SetShown(A.testing == true)
        self.empty:SetShown(#all == 0); self.hint:SetShown(#all == 0)
        self.count:SetShown(#all > 0); self.scroll:SetShown(#all > 0)
        chips(all)
        for _, bar in pairs(self.bars) do if #all == 0 then bar:Hide() end end
        local list = {}
        for _, e in ipairs(all) do if self.filter == "all" or e.place == self.filter then list[#list + 1] = e end end
        self.count:SetText(L.AN_O_COUNT:format(#list))
        for i, e in ipairs(list) do
            local c = self.cards[i]
            if not c then
                c = UI.RaidCard(self.child, i == 1 and "hero" or "mini")
                if i == 1 then
                    c:SetButtons({ { L.AN_TAB_TIMELINE, function(card) open(card.raid, "timeline") end },
                        { L.AN_TAB_PULLS, function(card) open(card.raid, "pulls") end } })
                end
                self.cards[i] = c
            end
            c.raid = e
            -- (the picture of the big card carries the name of the raid)
            local art = UI.RaidArt(e.place)
            c:Fill({ place = e.place, title = (i == 1 and self.filter == "all" and art.pic) and L.AN_O_LAST or e.title, sub = times(e),
                stats = stats(e, i == 1), weak = weak(e), score = i > 1 and e.score or nil, scoreRole = e.score and A.ScoreRole(e.score),
                scoreLabel = L.AN_O_SCORE, onClick = function() open(e) end })
            c:Show()
        end
        for i = #list + 1, #self.cards do self.cards[i]:Hide() end
        self:Layout()
        if self.fresh then
            self.fresh = nil
            for i = 1, #list do self.cards[i]:Rise(i) end
        end
    end
    v.scroll:HookScript("OnSizeChanged", function() v:Layout() end)
    v:SetScript("OnShow", function(self) self.fresh = true; self:Draw() end)
    A.views[#A.views + 1] = v
    return v
end
