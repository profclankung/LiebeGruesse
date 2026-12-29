-- Raid analysis, performance: damage, healing, damage taken, avoidable damage,
-- interrupts and dispels of a pull or of the whole raid (the game's own meter).
local _, ns = ...
local A = ns.Analysis
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Kit = A.Kit

function A.PerformanceView(parent, opts)
    local v = CreateFrame("Frame", nil, parent)
    v.whole = false
    A.AddBanner(v, opts)
    v.chips = Kit.makeChips(v)
    v.chips:SetPoint("TOPLEFT", 0, -A.BANNER); v.chips:SetPoint("TOPRIGHT", 0, -A.BANNER)
    v.title = UI.Text(v, 20, "text", nil, nil, true)
    v.pill = Kit.makePill(v); v.pill:SetPoint("LEFT", v.title, "RIGHT", 12, 0)
    v.pick = UI.Segmented(v, 210, { { value = false, text = L.AN_P_PULL }, { value = true, text = L.AN_P_RAID } },
        function() return v.whole end, function(on) v.whole = on; v:Draw() end)
    v.tiles = {}
    for i = 1, 6 do
        v.tiles[i] = Kit.makeTile(v)
        if i > 1 then v.tiles[i]:SetPoint("LEFT", v.tiles[i - 1], "RIGHT", 8, 0) end
    end
    v:SetScript("OnSizeChanged", function(self, w) Kit.layoutTiles(self.tiles, w or self:GetWidth()) end)

    local function sort(i) return function(row) return row.v[i] end end
    -- a bar against the best, the amount and what it is per second
    local function big(key, title, i)
        return { key = key, title = title, flex = 1.4, minWidth = 150, meterWidth = 54, defaultDesc = true, sort = sort(i),
            meter = function(row) return v.data.max[i] > 0 and row.v[i] / v.data.max[i] or 0 end,
            text = function(row)
                if row.v[i] == 0 then return Theme.HexColor("muted", "–") end
                return A.Short(row.v[i]) .. Theme.HexColor("muted", "  " .. A.Short(row.v[i] / math.max(1, row.secs)) .. "/s")
            end }
    end
    local function small(key, title, i, width, role, optional)
        return { key = key, title = title, width = width, defaultDesc = true, sort = sort(i), optional = optional, text = function(row)
            if row.v[i] == 0 then return Theme.HexColor("muted", "–") end
            return Theme.HexColor(role, A.Short(row.v[i]))
        end }
    end
    v.table = UI.List(v, { rowHeight = 28, sortKey = "dmg", sortDesc = true, fairFlex = true, columns = {
        { key = "name", title = L.AN_COL_PLAYER, flex = 1, minWidth = 120, iconSize = 16, iconSet = function(tex, row)
            local m = ns.Database.Member and ns.Database.Member(row.key)
            return ns.SetSpecIcon(tex, row.class, ns.SpecPoints(m))
        end, text = function(row) return ns.ColorName(Names.Display(row.key), row.class) end, sort = function(row) return row.key end },
        big("dmg", L.AN_P_DAMAGE, 1), big("heal", L.AN_P_HEALING, 2),
        small("taken", L.AN_P_COL_TAKEN, 3, 70, "text", 2),
        small("avoid", L.AN_P_AVOID, 4, 76, "warn"),
        small("kicks", L.AN_P_COL_KICKS, 5, 56, "text"),
        small("dispels", L.AN_P_DISPELS, 6, 62, "text", 1),
    }, decorate = function(line)
        local h = line.cells[3]
        if h and h.meter then h.meter:SetRole("good") end
    end, onClick = function(row) A.ShowRaider(row.key, A.Selected()) end })
    v.foot = UI.Text(v, 11, "muted"); v.foot:SetPoint("BOTTOMLEFT", 0, 4); v.foot:SetText(L.AN_P_FOOT)

    -- who has the most of i, and how many have any
    local function most(d, i)
        local best, n
        n = 0
        for _, row in ipairs(d.rows) do
            if row.v[i] > 0 then n = n + 1 end
            if row.v[i] > 0 and (not best or row.v[i] > best.v[i]) then best = row end
        end
        return best and L.AN_P_MOST:format(ns.ColorName(Names.Display(best.key), best.class)) or L.AN_T_NONE, n
    end
    function v:Draw()
        Kit.layoutTiles(self.tiles, self:GetWidth())
        local p = A.Selected()
        self:Head(p)
        for _, f in ipairs({ self.title, self.pill, self.pick, self.foot }) do f:SetShown(p ~= nil) end
        self.chips:SetShown(p ~= nil and not self.whole)
        local y = -A.BANNER - ((p and not self.whole) and 58 or 0)
        self.title:SetPoint("TOPLEFT", 0, y - 4)
        self.pick:SetPoint("TOPRIGHT", 0, y)
        self.tiles[1]:SetPoint("TOPLEFT", 0, y - 36)
        self.table:ClearAllPoints()
        self.table:SetPoint("BOTTOMRIGHT", 0, 22)
        local pulls = not p and {} or self.whole and A.RaidPulls(p) or { p }
        local d = A.Performance(pulls)
        self.data = d
        for _, t in ipairs(self.tiles) do t:SetShown(d.n > 0) end
        self.table:SetPoint("TOPLEFT", 0, not p and 0 or d.n > 0 and y - 110 or y - 36)
        if not p then
            self.table:SetEmptyText(L.AN_EMPTY, L.AN_EMPTY_HINT, "chart-bar-big")
            self.table:SetRows({})
            return
        end
        self.pick:Refresh(); self.chips:Draw()
        if self.whole then
            self.title:SetText(A.RaidInfo(A.RaidKey(p)).title)
            self.pill:Set(L.AN_P_PULLS:format(d.n, #pulls))
        else
            local kill = A.Killed(p)
            self.title:SetText(p.n or L.AN_UNKNOWN)
            self.pill:Set((kill and L.AN_KILL or L.AN_WIPE) .. " · " .. A.Clock(A.Length(p)), kill and "good" or "bad")
        end
        if d.n > 0 then
            local t, s, secs = self.tiles, d.sum, math.max(1, d.secs)
            t[1]:Set(L.AN_P_DAMAGE, A.Short(s[1]), L.AN_P_PER_S:format(A.Short(s[1] / secs)), "accent", "swords")
            t[2]:Set(L.AN_P_HEALING, A.Short(s[2]), L.AN_P_PER_S:format(A.Short(s[2] / secs)), "good", "droplet")
            t[3]:Set(L.AN_P_TAKEN, A.Short(s[3]), (most(d, 3)), "muted", "shield")
            local who, n = most(d, 4)
            t[4]:Set(L.AN_P_AVOID, A.Short(s[4]), n > 0 and L.AN_P_AVOID_SUB:format(n) or who, n > 0 and "warn" or "good", "triangle-alert")
            who, n = most(d, 5)
            t[5]:Set(L.AN_P_KICKS, tostring(s[5]), n > 0 and L.AN_P_BY:format(n) or who, "muted", "zap")
            who, n = most(d, 6)
            t[6]:Set(L.AN_P_DISPELS, tostring(s[6]), n > 0 and L.AN_P_BY:format(n) or who, "muted", "sparkles")
        end
        self.table:SetEmptyText(L.AN_P_EMPTY, L.AN_P_HINT, "chart-bar-big")
        self.table:SetRows(d.rows)
    end
    v:SetScript("OnShow", function(self) self:Draw() end)
    A.views[#A.views + 1] = v
    return v
end
