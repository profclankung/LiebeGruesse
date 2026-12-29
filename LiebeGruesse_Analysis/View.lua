-- Raid analysis: the views of one pull and of the raid night, and what all views
-- share (tiles, chips, head). The page builds them all.
local _, ns = ...
local A = ns.Analysis
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local RA = ns.RaidAnalysis

local ICON = 18
local views = {}

---------------------------------------------------------------------------
-- Names and icons
---------------------------------------------------------------------------
local cache = {}
local function spellIcon(v)
    if type(v) ~= "number" then return 134400 end
    local k = "s" .. v
    if cache[k] == nil then cache[k] = ns.Call(C_Spell and C_Spell.GetSpellTexture or GetSpellTexture, v) or false end
    return cache[k] or 134400
end
-- food, scrolls, alcohol: what was used, not the picture of its buff
local function buffItemIcon(v, food)
    local item = RA.BUFF_ITEM[v]
    local tex = item and ns.Items.Icon(item)
    if tex and tex ~= 134400 then return tex end
    return food and "Interface\\Icons\\Spell_Misc_Food" or spellIcon(v)
end
local function spellName(v)
    if type(v) == "string" then return v end
    local name = ns.Call(C_Spell and C_Spell.GetSpellName or GetSpellInfo, v)
    return type(name) == "string" and name or L.AN_UNKNOWN
end
local function itemIcon(id) return ns.Items.Icon(id) end
-- an icon inside a text (tooltips)
local function inlineIcon(tex) return ("|T%s:16:16:0:0:64:64:5:59:5:59|t"):format(tostring(tex or 134400)) end
-- a spell icon inside a text (grey: not scored)
local function cdIcon(id, grey)
    local tex = spellIcon(id) or 134400
    return ("|T%s:18:18:0:0:64:64:5:59:5:59%s|t"):format(tostring(tex), grey and ":140:140:140" or "")
end
local function itemName(id) return ns.Items.NameText(id) end

local function role(r) return r == "t" and L.AN_ROLE_TANK or r == "h" and L.AN_ROLE_HEALER or L.AN_ROLE_DAMAGE end
local function x(role_) return { { glyph = "x", role = role_ or "bad", size = 12 } } end
local function tintFor(v)
    if v == nil then return nil end
    if v <= 0 then return "bad", 0.16 elseif v < 1 then return "warn", 0.13 end
end
local function potCount(r)
    local n = 0
    for _, c in pairs(r.p or {}) do n = n + c end
    return n
end

---------------------------------------------------------------------------
-- Small parts: pills (a word on a rounded tag) and the pull chips on top
---------------------------------------------------------------------------
local function selected()
    local list = A.Shown()
    local p = A.selected and A.ByID(A.selected)
    local key = A.RaidShown()
    if p and (key == "all" or A.RaidKey(p) == key) then return p end
    return list[1]
end
A.Selected = selected

-- the raid picker (page top row): applies to the views of one raid.
-- One entry per raid (instance and evening), the newest first, "All raids" last
local pickers = {}
function A.RaidPicker(parent, width)
    local dd = UI.Dropdown(parent, width or 250, function()
        local items = {}
        local raids = A.Raids()
        for _, e in ipairs(raids) do
            items[#items + 1] = { value = e.key, text = e.day .. " · " .. e.title .. Theme.HexColor("muted", "  " .. L.AN_RAID_PULLS:format(e.n)) }
        end
        if #raids ~= 1 then items[#items + 1] = { value = "all", text = L.AN_ALL_RAIDS } end
        return items
    end, function() return A.RaidShown() or "all" end, function(v)
        -- (the newest raid stays "the newest": the next raid shows by itself)
        local raids = A.Raids()
        A.raid = not (raids[1] and raids[1].key == v) and v or nil
        A.selected = nil
        A.Redraw()
    end)
    dd.menuWidth = 330
    dd.tip = { L.AN_RAID_PICK_TIP }
    pickers[#pickers + 1] = dd
    return dd
end

-- a pill: optional dot or icon, a text; :Set(text, role, icon) – role colours dot and text
local function makePill(parent)
    local f = UI.Panel(parent, "input", "borderDim")
    UI.Round(f, 3)
    f:SetHeight(22)
    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetSize(10, 10); f.dot:SetPoint("LEFT", 8, 0)
    f.text = UI.Text(f, 11, "textDim", nil, nil, true)
    function f:Set(text, roleName, icon)
        local lead = 0
        if icon or roleName then
            self.dot:SetTexture(Theme.Icon(icon or "dot", 16))
            self.dot:SetVertexColor(Theme.Color(roleName or "textDim"))
            self.dot:Show()
            lead = 14
        else
            self.dot:Hide()
        end
        self.text:ClearAllPoints()
        self.text:SetPoint("LEFT", 8 + lead, 0)
        self.text:SetText(roleName and Theme.HexColor(roleName, text) or text)
        self:SetWidth(math.ceil((self.text:GetStringWidth() or 60) + 16 + lead))
    end
    return f
end

-- the pulls as chips in one row, newest first; arrows page through older ones
local CHIP_MIN, CHIP_GAP = 116, 8
local function makeChips(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(46)
    row.page = 1
    row.chips = {}
    row.prev = UI.IconButton(row, "chevron-left", 18, function() row.page = row.page - 1; row:Draw(true) end)
    row.next = UI.IconButton(row, "chevron-right", 18, function() row.page = row.page + 1; row:Draw(true) end)
    row.prev:SetPoint("LEFT", 0, 0); row.next:SetPoint("RIGHT", 0, 0)
    local function chip(i)
        local c = row.chips[i]
        if c then return c end
        c = CreateFrame("Button", nil, row, "BackdropTemplate")
        UI.Round(c, 3)
        c.lgCustom = true
        c:SetHeight(46)
        c.sel = UI.Fill(c, "accent", "BACKGROUND")
        c.sel:SetPoint("TOPLEFT", 1, -1); c.sel:SetPoint("BOTTOMRIGHT", -1, 1)
        c.dot = c:CreateTexture(nil, "ARTWORK")
        c.dot:SetSize(10, 10); c.dot:SetPoint("TOPLEFT", 9, -9)
        c.dot:SetTexture(Theme.Icon("dot", 16))
        c.title = UI.Text(c, 12, "text", nil, nil, true)
        c.title:SetPoint("TOPLEFT", 24, -7); c.title:SetPoint("TOPRIGHT", -6, -7); c.title:SetWordWrap(false)
        c.sub = UI.Text(c, 11, "muted")
        c.sub:SetPoint("TOPLEFT", 10, -26); c.sub:SetPoint("TOPRIGHT", -6, -26); c.sub:SetWordWrap(false)
        c:SetScript("OnClick", function(self) A.selected = self.pull.id; A.Redraw() end)
        c:SetScript("OnEnter", function(self) if not self.on then self:SetBackdropBorderColor(Theme.Color("textDim")) end end)
        c:SetScript("OnLeave", function(self) row:Paint(self) end)
        row.chips[i] = c
        return c
    end
    function row:Paint(c)
        if c.on then
            c:SetBackdropColor(0.086, 0.078, 0.075, 1)
            c:SetBackdropBorderColor(Theme.Color("accent"))
            c.sel:SetAlpha(0.14); c.sel:Show()
        else
            c:SetBackdropColor(0.086, 0.078, 0.075, 1)
            c:SetBackdropBorderColor(0.227, 0.212, 0.204, 1)
            c.sel:Hide()
        end
    end
    -- keep: the page stays where the arrows put it (else it jumps to the selected pull)
    function row:Draw(keep)
        local list = A.Shown()
        local sel = selected()
        local w = self:GetWidth() or 0
        if w <= 0 then w = 900 end
        local per = math.max(1, math.floor((w + CHIP_GAP) / (CHIP_MIN + CHIP_GAP)))
        local paged = #list > per
        if paged then per = math.max(1, math.floor((w - 2 * 26 + CHIP_GAP) / (CHIP_MIN + CHIP_GAP))) end
        local pages = math.max(1, math.ceil(#list / per))
        if not keep and sel then
            for i, p in ipairs(list) do if p == sel then self.page = math.floor((i - 1) / per) + 1 end end
        end
        self.page = math.max(1, math.min(pages, self.page))
        self.prev:SetShown(paged); self.next:SetShown(paged)
        if paged then
            self.prev:SetEnabled(self.page > 1); self.next:SetEnabled(self.page < pages)
            self.prev:SetAlpha(self.page > 1 and 1 or 0.35); self.next:SetAlpha(self.page < pages and 1 or 0.35)
        end
        local left, right = paged and 26 or 0, paged and 26 or 0
        local first = (self.page - 1) * per
        local count = math.min(per, #list - first)
        -- (the chips fill the row; a night of two pulls keeps them from getting huge)
        local slots = paged and per or math.max(count, math.min(per, 5))
        local cw = count > 0 and (w - left - right - (slots - 1) * CHIP_GAP) / slots or 0
        local every = A.RaidShown() == "all"
        for i = 1, math.max(#self.chips, count) do
            local p = list[first + i]
            local c = (i <= count) and chip(i) or self.chips[i]
            if c then
                c:SetShown(p ~= nil and i <= count)
                if p and i <= count then
                    c.pull, c.on = p, p == sel
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", self, "TOPLEFT", left + (i - 1) * (cw + CHIP_GAP), 0)
                    c:SetWidth(cw)
                    local kill = A.Killed(p)
                    c.dot:SetVertexColor(Theme.Color(kill and "good" or "bad"))
                    c.title:SetText(("#%d %s"):format(A.Number(p), p.n or L.AN_UNKNOWN))
                    local res = (kill and L.AN_KILL or L.AN_WIPE) .. " " .. A.Clock(A.Length(p))
                    if every then res = date("%d.%m.", (p.at or 0)) .. " · " .. res end
                    c.sub:SetText(res)
                    self:Paint(c)
                end
            end
        end
    end
    row:SetScript("OnSizeChanged", function(self) self:Draw(true) end)
    return row
end

---------------------------------------------------------------------------
-- Tiles
---------------------------------------------------------------------------
local function makeTile(parent)
    local t = UI.Panel(parent, "panel", "borderDim")
    UI.Round(t, 3)
    t:SetHeight(66)
    t.bar = UI.Fill(t, "accent", "ARTWORK")
    t.bar:SetPoint("TOPLEFT", 1, -1); t.bar:SetPoint("BOTTOMLEFT", 1, 1); t.bar:SetWidth(3)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(14, 14); t.icon:SetPoint("TOPLEFT", 13, -9)
    t.label = UI.Text(t, 10, "textDim", nil, nil, true)
    t.label:SetPoint("TOPLEFT", 33, -10); t.label:SetPoint("TOPRIGHT", -6, -10); t.label:SetWordWrap(false)
    t.value = UI.Text(t, 20, "text", nil, nil, true)
    t.value:SetPoint("TOPLEFT", 13, -27)
    t.sub = UI.Text(t, 10, "muted")
    t.sub:SetPoint("TOPLEFT", 13, -50); t.sub:SetPoint("TOPRIGHT", -6, -50)
    t.sub:SetWordWrap(false)
    t:EnableMouse(true)
    t:SetScript("OnEnter", function(self) if self.lines then UI.Tooltip(self, self.label:GetText(), self.lines) end end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function t:Set(label, value, sub, roleName, icon)
        self.label:SetText(ns.Upper(label))
        self.value:SetText(value)
        self.sub:SetText(sub or "")
        self.bar:SetVertexColor(Theme.Color(roleName or "muted"))
        self.icon:SetTexture(Theme.Icon(icon or "dot", 16))
        self.icon:SetVertexColor(Theme.Color(roleName or "muted"))
    end
    return t
end
local function layoutTiles(tiles, w)
    local n = #tiles
    local tw = math.max(60, ((w or 600) - (n - 1) * 8) / n)
    for _, t in ipairs(tiles) do t:SetWidth(tw) end
end

-- who a tile is about: one line per player, worst first (hover a tile)
local function tileLines(p)
    local out = { {}, {}, {}, {}, {}, {} }
    local noPot, pots = {}, {}
    local keys = {}
    for key in pairs(p.p) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return Names.Display(a) < Names.Display(b) end)
    -- (two columns: the name left, what is about it right)
    local function line(key, r, text) return { ns.ColorName(Names.Display(key), r.c), text } end
    for _, key in ipairs(keys) do
        local r = p.p[key]
        if not r.x then
            local fv = A.FlaskValue(r)
            if fv < 1 then
                local weak = false
                for _, e in ipairs(r.fx) do weak = weak or RA.WEAK_ELIXIR[e] end
                out[1][#out[1] + 1] = line(key, r, Theme.HexColor(fv == 0 and "bad" or "warn",
                    fv == 0 and L.AN_TT_NOTHING or weak and L.AN_TT_WEAK_ELIXIR or L.AN_TT_ONE_ELIXIR))
            end
            if r.w == 0 then out[2][#out[2] + 1] = line(key, r, Theme.HexColor("bad", L.AN_TT_NO_STONE)) end
        end
        local n = potCount(r)
        if n > 0 then
            -- icons with their count, most used first (the potions cell names them)
            local ids = {}
            for id in pairs(r.p or {}) do ids[#ids + 1] = id end
            table.sort(ids, function(a, b) if r.p[a] ~= r.p[b] then return r.p[a] > r.p[b] end return a < b end)
            local parts = {}
            for _, id in ipairs(ids) do
                parts[#parts + 1] = inlineIcon(itemIcon(id)) .. Theme.HexColor("text", " " .. r.p[id])
            end
            pots[#pots + 1] = { n = n, line = line(key, r, table.concat(parts, "   ")) }
        else noPot[#noPot + 1] = ns.ColorName(Names.Display(key), r.c) end
        for _, t in ipairs(A.Trinkets(r)) do
            if not t[4] and t[3] > 0 and t[2] < t[3] then
                out[4][#out[4] + 1] = line(key, r, Theme.HexColor("bad", t[2] .. " / " .. t[3]) .. "  " .. Theme.HexColor("muted", itemName(t[1])))
            end
        end
        if r.r == "d" then
            for _, c in ipairs(r.cd or {}) do
                if (c[3] or 0) > 0 and c[2] < c[3] then
                    out[5][#out[5] + 1] = line(key, r, spellName(c[1]) .. " " .. Theme.HexColor("bad", c[2] .. " / " .. c[3]))
                end
            end
        end
        if r.d then out[6][#out[6] + 1] = line(key, r, Theme.HexColor("bad", L.AN_TT_DIED:format(A.Clock(r.d)))) end
    end
    table.sort(pots, function(a, b) return a.n > b.n end)
    for _, e in ipairs(pots) do out[3][#out[3] + 1] = e.line end
    if #noPot > 0 then out[3][#out[3] + 1] = Theme.HexColor("muted", L.AN_TT_NO_POT .. " ") .. table.concat(noPot, ", ") end
    for i = 1, 6 do if #out[i] == 0 then out[i][1] = Theme.HexColor("good", L.AN_TT_ALL_GOOD) end end
    out[5][#out[5] + 1] = Theme.HexColor("muted", L.AN_TT_CDS_NOTE)
    return out
end

A.Kit = { spellIcon = spellIcon, spellName = spellName, itemIcon = itemIcon, itemName = itemName, inlineIcon = inlineIcon, role = role,
    makeChips = makeChips, makeTile = makeTile, layoutTiles = layoutTiles, makePill = makePill }

-- the head of the views of one raid: its picture, back to the overview, its loot
local BANNER = 58     -- height with the gap below
A.BANNER = BANNER
local function addBanner(v, opts)
    v.banner = UI.RaidBanner(v, function() if opts.go then opts.go("overview") end end, L.AN_TAB_OVERVIEW)
    v.banner:SetPoint("TOPLEFT", 0, 0); v.banner:SetPoint("TOPRIGHT", 0, 0)
    function v:Head(p, more)
        self.banner:SetShown(p ~= nil)
        if not p then return end
        local e = A.RaidInfo(A.RaidKey(p))
        self.banner:Fill(e.place, e.title, ("%s · %s – %s%s"):format(e.day, date("%H:%M", e.at), date("%H:%M", e.stop), more and ("  ·  " .. more) or ""))
        local n = ns.Council and ns.Council.RaidLoot and ns.Council.RaidLoot(A.LootKey(p)) or 0
        self.banner:SetRight(L.AN_LOOT, n > 0 and function()
            ns.Window.Show("council")
            if ns.CouncilPage then ns.CouncilPage.ShowRaid(A.LootKey(p)) end
        end or nil)
    end
end
A.AddBanner = addBanner

local function frac(n, of) return n .. Theme.HexColor("muted", " / " .. of) end
local function fillTiles(tiles, p)
    local s = A.Summary(p)
    local n = math.max(1, s.n)
    tiles[1]:Set(L.AN_T_FLASK, frac(s.flask, s.n), L.AN_T_FLASK_SUB:format(s.n - s.flask), A.Role(s.flask / n), "flask-conical")
    tiles[2]:Set(L.AN_T_WEAPON, frac(s.weapon, s.weaponN), L.AN_T_WEAPON_SUB:format(s.weaponN - s.weapon),
        A.Role(s.weaponN > 0 and s.weapon / s.weaponN or nil), "sword")
    tiles[3]:Set(L.AN_T_POTS, tostring(s.pots), L.AN_T_POTS_SUB:format(s.potUsers, s.n), A.Role(s.potUsers / n), "droplet")
    tiles[4]:Set(L.AN_T_TRINKETS, s.trinkets and (s.trinkets .. "%") or "–", L.AN_T_OF_POSSIBLE,
        s.trinkets and A.ScoreRole(s.trinkets) or "muted", "gem")
    tiles[5]:Set(L.AN_T_CDS, s.cds and (s.cds .. "%") or "–", L.AN_T_CDS_SUB, s.cds and A.ScoreRole(s.cds) or "muted", "zap")
    tiles[6]:Set(L.AN_T_DEATHS, tostring(s.deaths), s.deaths > 0 and L.AN_T_DEATHS_SUB:format(s.early) or L.AN_T_NONE,
        s.deaths == 0 and "good" or "bad", "skull")
    local lines = tileLines(p)
    for i, t in ipairs(tiles) do t.lines = lines[i] end
end

---------------------------------------------------------------------------
-- The table of one pull
---------------------------------------------------------------------------
local function tipList(title, lines) return title, (#lines > 0) and lines or { Theme.HexColor("muted", L.AN_TIP_NONE) } end

-- what a missing raid buff looks like: its icon and name ("b": one blessing too few)
local function buffIcon(key) return spellIcon(RA.BUFF_ICON[key == "b" and "k" or key]) end
local function buffName(key, row)
    if key == "b" then return L.AN_BUFF_BLESSINGS:format(row.bless, row.blessOf) end
    return spellName(RA.BUFF_ICON[key])
end

local SCORE_COL = 11
local EXTRA_NAME = { scroll = L.AN_EXTRA_SCROLL, alcohol = L.AN_EXTRA_ALCOHOL, camp = L.AN_EXTRA_CAMP }
local function extraLines(r)
    local ex, lines = A.Extras(r), {}
    for _, id in ipairs(ex or {}) do
        lines[#lines + 1] = inlineIcon(buffItemIcon(id)) .. " " .. spellName(id) .. Theme.HexColor("muted", "  " .. EXTRA_NAME[RA.EXTRA[id]])
    end
    return ex, lines
end
A.ExtraLines = extraLines
local function makeTable(parent)
    local list
    list = UI.List(parent, {
        rowHeight = 32, noSort = true, cellTips = true, tintHug = true, fairFlex = true,
        columns = {
            { key = "name", title = L.AN_COL_PLAYER, flex = 1.2, minWidth = 97, iconSize = 16, iconSet = function(tex, row)
                local m = ns.Database.Member and ns.Database.Member(row.key)
                return ns.SetSpecIcon(tex, row.class ~= "?" and row.class or nil, ns.SpecPoints(m))
            end, text = function(row)
                local name = ns.ColorName(Names.Display(row.key), row.class ~= "?" and row.class or nil)
                if row.none then return name .. Theme.HexColor(row.lost and "warn" or "muted", "  " .. (row.lost and L.AN_LOST or L.AN_NO_ADDON)) end
                if row.r.r ~= "d" then name = name .. Theme.HexColor("muted", "  " .. role(row.r.r)) end
                return name
            end, tip = function(row)
                if row.none then return Names.Display(row.key), { row.lost and L.AN_TIP_LOST or L.AN_TIP_NO_DATA } end
                -- (raid buffs, food and death: also here, a narrow page leaves those columns out)
                local lines = { role(row.r.r) }
                if not row.r.x and not row.r.fd then lines[#lines + 1] = L.AN_COL_FOOD .. ": " .. Theme.HexColor("bad", L.AN_NONE) end
                if row.noBuff and #row.noBuff > 0 then
                    local names = {}
                    for _, key in ipairs(row.noBuff) do names[#names + 1] = buffName(key, row) end
                    lines[#lines + 1] = L.AN_TIP_NO_BUFFS:format(Theme.HexColor("warn", table.concat(names, ", ")))
                end
                if row.r.d then lines[#lines + 1] = L.AN_TT_DIED:format(A.Clock(row.r.d)) end
                local _, extra = extraLines(row.r)
                for _, text in ipairs(extra) do lines[#lines + 1] = text end
                lines[#lines + 1] = Theme.HexColor("muted", L.AN_TIP_RAIDER)
                return Names.Display(row.key), lines
            end, onClick = function(row) if not row.none then A.ShowRaider(row.key, A.Selected()) end end },
            { key = "flask", title = L.AN_COL_FLASK, divider = true, flex = 1, minWidth = 88, iconRowSize = ICON, iconRowGap = 4,
              iconRow = function(row)
                if row.none or row.r.x then return nil end
                local out = {}
                for _, v in ipairs(row.r.fx) do if not RA.EXTRA[v] then out[#out + 1] = { texture = spellIcon(v) } end end
                return #out > 0 and out or x()
              end, text = function(row) return (row.none or row.r.x) and Theme.HexColor("muted", "–") or "" end,
              tint = function(row) if not row.none then return tintFor(row.parts.flask) end end,
              tip = function(row)
                if row.none then return nil end
                local lines = {}
                for _, v in ipairs(row.r.fx) do
                    if not RA.EXTRA[v] then lines[#lines + 1] = spellName(v) .. (RA.WEAK_ELIXIR[v] and Theme.HexColor("muted", "  " .. L.AN_TIP_WEAK) or "") end
                end
                return tipList(L.AN_COL_FLASK, lines)
              end },
            { key = "food", title = L.AN_COL_FOOD, width = 46, optional = 1, iconRowSize = ICON,
              iconRow = function(row)
                if row.none or row.r.x then return nil end
                if not row.r.fd then return x() end
                return { { texture = buffItemIcon(row.r.fd, true) } }
              end, text = function(row) return (row.none or row.r.x) and Theme.HexColor("muted", "–") or "" end,
              tint = function(row) if not row.none then return tintFor(row.parts.food) end end,
              tip = function(row)
                if row.none or not row.r.fd then return nil end
                return L.AN_COL_FOOD, { spellName(row.r.fd) }
              end },
            { key = "weapon", title = L.AN_COL_WEAPON, width = 53, iconRowSize = ICON, iconRowGap = 4,
              iconRow = function(row)
                if row.none or row.r.x or not row.r.w or row.r.w < 0 then return nil end
                if row.r.w == 0 then return x() end
                local out = {}
                for _, w in ipairs({ row.r.w, row.r.wo }) do
                    if w and w > 1 then out[#out + 1] = { texture = itemIcon(w) }
                    elseif w == 1 then out[#out + 1] = { glyph = "check", role = "good" } end
                end
                return out
              end, text = function(row) return Theme.HexColor("muted", "–") end,
              tint = function(row) if not row.none then return tintFor(row.parts.weapon) end end,
              tip = function(row)
                if row.none then return nil end
                if not row.r.w or row.r.w < 0 then return L.AN_COL_WEAPON, { L.AN_TIP_WEAPON_OWN } end
                local lines = {}
                for _, w in ipairs({ row.r.w, row.r.wo }) do
                    if w and w > 1 then lines[#lines + 1] = itemName(w) elseif w == 1 then lines[#lines + 1] = L.AN_TIP_WEAPON_OTHER end
                end
                return tipList(L.AN_COL_WEAPON, lines)
              end },
            { key = "extras", title = L.AN_COL_EXTRAS, flex = 0.5, minWidth = 48, optional = 2.5, iconRowSize = ICON, iconRowGap = 4,
              iconRow = function(row)
                local ex = not row.none and A.Extras(row.r)
                if not ex or #ex == 0 then return nil end
                local out = {}
                for _, id in ipairs(ex) do out[#out + 1] = { texture = buffItemIcon(id) } end
                return out
              end, text = function(row)
                local ex = not row.none and A.Extras(row.r)
                return (not ex or #ex == 0) and Theme.HexColor("muted", "–") or ""
              end,
              tip = function(row)
                if row.none then return nil end
                local ex, lines = extraLines(row.r)
                if not ex then lines[1] = Theme.HexColor("muted", L.AN_TIP_BUFFS_OLD) elseif #lines == 0 then lines[1] = L.AN_TIP_NONE end
                lines[#lines + 1] = Theme.HexColor("muted", L.AN_TIP_EXTRAS)
                return L.AN_COL_EXTRAS, lines
              end },
            { key = "buffs", title = L.AN_COL_BUFFS_HEAD, flex = 0.5, minWidth = 56, optional = 3, iconRowSize = ICON, iconRowGap = 4,
              iconRow = function(row)
                if row.none or not row.noBuff then return nil end
                if #row.noBuff == 0 then return { { glyph = "check", role = "good", size = 13 } } end
                -- (the ones that are not there: the title says so)
                local out = {}
                for _, key in ipairs(row.noBuff) do out[#out + 1] = { texture = buffIcon(key), dim = true } end
                return out
              end, text = function(row) return (row.none or not row.noBuff) and Theme.HexColor("muted", "–") or "" end,
              tip = function(row)
                if row.none then return nil end
                if not row.noBuff then return L.AN_COL_BUFFS, { Theme.HexColor("muted", L.AN_TIP_BUFFS_OLD) } end
                local lines = {}
                for _, key in ipairs(row.noBuff) do lines[#lines + 1] = buffName(key, row) end
                if #lines == 0 then lines[1] = Theme.HexColor("good", L.AN_TIP_BUFFS_ALL) end
                lines[#lines + 1] = Theme.HexColor("muted", L.AN_TIP_BUFFS)
                return L.AN_COL_BUFFS, lines
              end },
            { key = "pots", title = L.AN_COL_POTS, divider = true, flex = 1, minWidth = 92, iconRowSize = ICON, iconRowGap = 4,
              iconRow = function(row)
                if row.none then return nil end
                local out = {}
                local ids = {}
                for id in pairs(row.r.p) do ids[#ids + 1] = id end
                table.sort(ids)
                -- one icon per item, its count in the corner; the most used first
                table.sort(ids, function(a, b) if row.r.p[a] ~= row.r.p[b] then return row.r.p[a] > row.r.p[b] end return a < b end)
                for _, id in ipairs(ids) do out[#out + 1] = { texture = itemIcon(id), count = row.r.p[id] } end
                if #out == 0 then return x(row.parts.pots == 0 and "bad" or "muted") end
                return out
              end, text = function(row) return row.none and Theme.HexColor("muted", "–") or "" end,
              tint = function(row) if not row.none then return tintFor(row.parts.pots) end end,
              tip = function(row)
                if row.none then return nil end
                local lines = {}
                for id, n in pairs(row.r.p) do lines[#lines + 1] = ("%s  ×%d"):format(itemName(id), n) end
                table.sort(lines)
                if row.parts.pots == nil then lines[#lines + 1] = Theme.HexColor("muted", L.AN_TIP_SHORT) end
                return tipList(L.AN_COL_POTS, lines)
              end },
            { key = "trinkets", title = L.AN_COL_TRINKETS, width = 58, text = function(row)
                if row.none then return Theme.HexColor("muted", "–") end
                local u, p = A.TrinketUses(row.r)
                if p == 0 then   -- only trinkets that are not scored: grey, what was used
                    local n, any = 0, false
                    for _, t in ipairs(A.Trinkets(row.r)) do if t[4] then n, any = n + t[2], true end end
                    return Theme.HexColor("muted", any and n .. "×" or "–")
                end
                return Theme.HexColor(A.Role(row.parts.trinkets), tostring(u)) .. Theme.HexColor("muted", " / " .. p)
              end,
              tip = function(row)
                if row.none then return nil end
                local lines = {}
                for _, t in ipairs(A.Trinkets(row.r)) do
                    lines[#lines + 1] = ("%s  %d / %d"):format(itemName(t[1]), t[2], t[3])
                        .. (t[4] and Theme.HexColor("muted", "  " .. (t[4] == "long" and L.AN_TIP_LONG or L.AN_NOT_SCORED)) or "")
                end
                return tipList(L.AN_COL_TRINKETS, lines)
              end },
            { key = "cds", title = L.AN_COL_CDS, flex = 1.5, minWidth = 104, iconRowSize = ICON, iconRowStep = 52, iconRow = function(row)
                if row.none then return nil end
                -- icon + uses / possible; grey: not scored (tank, healer, or a
                -- long cooldown kept in a wipe)
                local parts = {}
                local kill = row.r.ok == 1
                for _, c in ipairs(row.r.cd) do
                    -- in colour: a damage dealer's cooldown that was ready (long ones too,
                    -- though they are not scored); grey: not ready, or tank / healer
                    local shown = row.r.r == "d" and c[3] > 0
                    local text = ("%d/%d"):format(c[2], c[3])
                    parts[#parts + 1] = { texture = spellIcon(c[1]) or 134400, dim = not shown,
                        text = shown and Theme.HexColor(A.Role(math.min(c[2], c[3]) / c[3]), text) or (c[2] + c[3] > 0 and Theme.HexColor("muted", text)) or nil }
                end
                for _, c in ipairs(row.r.ci) do
                    parts[#parts + 1] = { texture = spellIcon(c[1]) or 134400, dim = true, text = Theme.HexColor("muted", c[2] .. "×") }
                end
                return #parts > 0 and parts or nil
              end, text = function() return Theme.HexColor("muted", "–") end,
              tip = function(row)
                if row.none then return nil end
                local lines = {}
                local kill = row.r.ok == 1
                for _, c in ipairs(row.r.cd) do
                    local w = A.CdWeight(c[1])
                    local note = ""
                    if row.r.r ~= "d" then note = L.AN_NOT_SCORED
                    elseif w == 0 then note = L.AN_TIP_LONG end
                    local col = (row.r.r == "d" and c[3] > 0) and A.Role(math.min(c[2], c[3]) / c[3]) or "muted"
                    lines[#lines + 1] = ("%s %s  %s%s"):format(cdIcon(c[1]), spellName(c[1]), Theme.HexColor(col, ("%d / %d"):format(c[2], c[3])),
                        note ~= "" and Theme.HexColor("muted", "  " .. note) or "")
                end
                for _, c in ipairs(row.r.ci) do
                    lines[#lines + 1] = ("%s %s  %d×  %s"):format(cdIcon(c[1]), spellName(c[1]), c[2], Theme.HexColor("muted", L.AN_NOT_SCORED))
                end
                return tipList(L.AN_COL_CDS, lines)
              end },
            { key = "death", title = L.AN_COL_DEATH, divider = true, width = 48, optional = 2, iconRowSize = 14,
              iconRow = function(row)
                if row.none or not row.r.d then return nil end
                local r_ = row.parts.death == 0 and "bad" or "muted"
                return { { glyph = "skull", role = r_, label = A.Clock(row.r.d) } }
              end, text = function(row)
                return Theme.HexColor("muted", "–")
              end },
            { key = "score", title = L.AN_COL_SCORE, width = 80, meterWidth = 44,
              meter = function(row) if not row.none then return row.score / 100 end end,
              text = function(row)
                if row.none then return "" end
                return Theme.HexColor(A.ScoreRole(row.score), tostring(row.score))
              end },
        },
        decorate = function(line, row)
            local cell = line.cells[SCORE_COL]
            if cell and cell.meter and not row.none then cell.meter:SetRole(A.ScoreRole(row.score)) end
        end,
    })
    list:SetEmptyText(L.AN_PULL_EMPTY, nil, "chart-bar-big")
    return list
end

-- everything that is not needed for reading sits in one menu ("More")
function A.MenuItems(opts)
    local p = selected()
    local items = { { title = L.AN_TITLE } }
    local function add(text, fn, tip) items[#items + 1] = { text = text, func = fn, tip = tip } end
    if p and not A.testing then add(L.AN_SHARE_RAID, function() A.ShareNight(p) end, L.AN_SHARE_TIP) end
    add(L.AN_FETCH, function() A.Fetch() end, L.AN_FETCH_TIP)
    add(A.testing and L.AN_TEST_END or L.AN_TEST_RAID, function() A.Test() end, L.AN_TEST_TIP)
    return items
end

-- opts.go(tab): switches to another view
function A.PullsView(parent, opts)
    opts = opts or {}
    local v = CreateFrame("Frame", nil, parent)
    addBanner(v, opts)
    v.chips = makeChips(v)
    v.chips:SetPoint("TOPLEFT", 0, -BANNER); v.chips:SetPoint("TOPRIGHT", 0, -BANNER)
    -- the head: name of the boss, pills, test
    v.title = UI.Text(v, 20, "text", nil, nil, true)
    v.title:SetPoint("TOPLEFT", 0, -62)
    v.pills = {}
    for i = 1, 3 do   -- result, pull, how many sent data
        local pl = makePill(v)
        if i == 1 then pl:SetPoint("LEFT", v.title, "RIGHT", 12, 0) else pl:SetPoint("LEFT", v.pills[i - 1], "RIGHT", 6, 0) end
        v.pills[i] = pl
    end
    -- a running test has its own button
    v.more = UI.Button(v, L.AN_MORE, 90, 24, function() UI.ContextMenu(v:MenuItems()) end, "sliders-horizontal")
    v.more:SetPoint("TOPRIGHT", 0, -58)
    v.test = UI.Button(v, L.AN_TEST_END, 96, 24, function() A.Test() end, "x")
    v.test:SetPoint("RIGHT", v.more, "LEFT", -8, 0)
    function v:MenuItems() return A.MenuItems(opts) end
    -- y offset of everything below the chips (with a pull: the head and the chips stand above)
    function v:Place(hasChips)
        local dy = hasChips and -BANNER or 58
        self.chips:SetShown(hasChips)
        self.title:SetPoint("TOPLEFT", 0, -62 + dy)
        self.more:SetPoint("TOPRIGHT", 0, -58 + dy)
        self.tiles[1]:SetPoint("TOPLEFT", 0, -94 + dy)
        self.table:SetPoint("TOPLEFT", 0, (hasChips and -170 - BANNER or -36))
    end
    v.tiles = {}
    for i = 1, 6 do
        local t = makeTile(v)
        if i == 1 then t:SetPoint("TOPLEFT", 0, -94) else t:SetPoint("LEFT", v.tiles[i - 1], "RIGHT", 8, 0) end
        v.tiles[i] = t
    end
    v:SetScript("OnSizeChanged", function(self, w) layoutTiles(self.tiles, w or self:GetWidth()) end)
    v.table = makeTable(v)
    v.table:SetPoint("TOPLEFT", 0, -170); v.table:SetPoint("BOTTOMRIGHT", 0, 22)
    v.foot = UI.Text(v, 11, "muted")
    v.foot:SetPoint("BOTTOMLEFT", 0, 4)
    v.note = UI.Text(v, 11, "muted", "RIGHT")
    v.note:SetPoint("BOTTOMRIGHT", 0, 4)
    v.note:SetText(L.AN_GREY_NOTE)
    v.foot:SetPoint("BOTTOMRIGHT", v.note, "BOTTOMLEFT", -16, 0)
    v.foot:SetWordWrap(false)

    function v:Draw()
        layoutTiles(self.tiles, self:GetWidth())
        self.test:SetShown(A.testing == true)
        self.chips:Draw()
        local p = selected()
        self:Place(p ~= nil)
        self:Head(p)
        self.note:SetText(p and L.AN_GREY_NOTE or "")
        if p then self.table:SetEmptyText(L.AN_PULL_EMPTY, nil, "chart-bar-big")
        else self.table:SetEmptyText(L.AN_EMPTY, L.AN_EMPTY_HINT_SHARE, "chart-bar-big") end
        for _, t in ipairs(self.tiles) do t:SetShown(p ~= nil) end
        for _, pl in ipairs(self.pills) do pl:SetShown(p ~= nil) end
        if not p then
            self.title:SetText(""); self.foot:SetText("")
            self.table:SetRows({})
            return
        end
        self.title:SetText(p.n or L.AN_UNKNOWN)
        local n, total = 0, 0
        for _ in pairs(p.p) do n = n + 1 end
        for _ in pairs(p.roster or {}) do total = total + 1 end
        local kill = A.Killed(p)
        self.pills[1]:Set((kill and L.AN_KILL or L.AN_WIPE) .. " · " .. A.Clock(A.Length(p)), kill and "good" or "bad")
        self.pills[2]:Set(L.AN_PULL_N:format(A.Number(p), date("%H:%M", p.at or 0)))
        -- records did not arrive: say so (who has no addon is no surprise)
        local lost, noAddon = A.Missing(p)
        self.pills[3]:Set(L.AN_WITH_DATA:format(n, math.max(n, total)), #lost > 0 and "warn" or nil, #lost > 0 and "triangle-alert" or nil)
        fillTiles(self.tiles, p)
        local rows = A.Rows(p)
        local isLost = {}
        for _, k in ipairs(lost) do isLost[k] = true end
        -- with data, then the missing records, then who has no addon
        local sorted, last = {}, {}
        for _, r in ipairs(rows) do
            r.lost = isLost[r.key]
            local t = (r.none and not r.lost) and last or sorted
            t[#t + 1] = r
        end
        for _, r in ipairs(last) do sorted[#sorted + 1] = r end
        rows = sorted
        self.table:SetRows(rows)
        -- who sent nothing, below the table: missing this time, or without the addon
        local function names(list)
            local o = {}
            for _, k in ipairs(list) do o[#o + 1] = ns.ColorName(Names.Display(k), p.roster[k] ~= "?" and p.roster[k] or nil) end
            return table.concat(o, ", ")
        end
        local foot = {}
        if #lost > 0 then foot[1] = Theme.HexColor("warn", L.AN_FOOT_LOST) .. " " .. names(lost) end
        if #noAddon > 0 then foot[#foot + 1] = L.AN_FOOT_NO_ADDON .. " " .. names(noAddon) end
        self.foot:SetText(table.concat(foot, "   ·   "))
    end
    v:SetScript("OnShow", function(self) self:Draw() end)
    views[#views + 1] = v
    return v
end

---------------------------------------------------------------------------
-- The raid night: every player over the night's pulls (newest first)
---------------------------------------------------------------------------
local MAX_PULLS = 10     -- columns; the arrows page through a longer raid
local WHY = { flask = "AN_WHY_FLASK", food = "AN_WHY_FOOD", weapon = "AN_WHY_WEAPON", pots = "AN_WHY_POTS",
    trinkets = "AN_WHY_TRINKETS", cds = "AN_WHY_CDS", death = "AN_WHY_DEATH", enchant = "AN_WHY_ENCHANT" }

local function nightData(p, page)
    local pulls = A.RaidPulls(p)
    local pages = math.max(1, math.ceil(#pulls / MAX_PULLS))
    page = math.max(1, math.min(pages, page or 1))
    local newest = {}
    local from = #pulls - (page - 1) * MAX_PULLS
    for i = from, math.max(1, from - MAX_PULLS + 1), -1 do newest[#newest + 1] = pulls[i] end
    local players, there = {}, {}
    for _, q in ipairs(pulls) do
        for key, class in pairs(q.roster or {}) do there[key] = class end
        for key, r in pairs(q.p) do
            local pl = players[key] or { key = key, class = r.c, scores = {}, miss = {}, n = 0 }
            players[key] = pl
            local score, parts = A.Score(r, q, key)
            pl.scores[q.id] = score
            pl.n = pl.n + 1
            for part, val in pairs(parts) do if val < 1 then pl.miss[part] = (pl.miss[part] or 0) + 1 end end
        end
    end
    local rows = {}
    for _, pl in pairs(players) do
        local sum, cnt = 0, 0
        for _, s in pairs(pl.scores) do sum, cnt = sum + s, cnt + 1 end
        pl.avg = cnt > 0 and math.floor(sum / cnt + 0.5) or 0
        local worst, worstN = nil, 0
        for _, part in ipairs(A.PARTS) do
            local m = pl.miss[part] or 0
            if m > worstN then worst, worstN = part, m end
        end
        pl.why = worst and L[WHY[worst]]:format(worstN, pl.n) or nil
        rows[#rows + 1] = pl
    end
    table.sort(rows, function(a, b)
        if a.avg ~= b.avg then return a.avg < b.avg end
        return a.key < b.key
    end)
    -- (the ones who never sent anything stand below them)
    local silent = {}
    for key, class in pairs(there) do
        if not players[key] then silent[#silent + 1] = { key = key, class = class, scores = {}, miss = {}, n = 0, none = true } end
    end
    table.sort(silent, function(a, b) return a.key < b.key end)
    -- what keeps coming back: a part missing for a player in every pull of theirs
    local always = {}
    for _, pl in ipairs(rows) do
        for part, m in pairs(pl.miss) do
            if pl.n >= 2 and m >= pl.n then
                always[part] = always[part] or {}
                table.insert(always[part], Names.Display(pl.key))
            end
        end
    end
    local recurring = {}
    for _, part in ipairs(A.PARTS) do
        local list = always[part]
        if list then
            table.sort(list)
            local who = #list <= 3 and table.concat(list, ", ") or ("%s, %s, %s +%d"):format(list[1], list[2], list[3], #list - 3)
            recurring[#recurring + 1] = { text = L["AN_ALWAYS_" .. part:upper()]:format(#list), who = who, all = table.concat(list, ", "), n = #list }
        end
    end
    table.sort(recurring, function(a, b) return a.n > b.n end)
    local withData = #rows
    for _, pl in ipairs(silent) do rows[#rows + 1] = pl end
    return { pulls = pulls, newest = newest, rows = rows, recurring = recurring, page = page, pages = pages, from = from,
        withData = withData }
end

-- the night in numbers (the tiles)
local function nightStats(d)
    local s = { kills = 0, secs = 0, pp = 0, flask = 0, weaponN = 0, weapon = 0, tu = 0, tp = 0, deaths = 0, early = 0, never = 0 }
    local weaponAny = {}
    for _, q in ipairs(d.pulls) do
        if A.Killed(q) then s.kills = s.kills + 1 end
        s.secs = s.secs + A.Length(q)
        for key, r in pairs(q.p) do
            s.pp = s.pp + 1
            if r.x or A.FlaskValue(r) >= 1 then s.flask = s.flask + 1 end
            if r.w and r.w >= 0 and not r.x then
                s.weaponN = s.weaponN + 1
                if r.w > 0 then s.weapon = s.weapon + 1; weaponAny[key] = true
                elseif weaponAny[key] == nil then weaponAny[key] = false end
            end
            local tu, tp = A.TrinketUses(r)
            s.tu, s.tp = s.tu + tu, s.tp + tp
            if r.d then
                s.deaths = s.deaths + 1
                if r.d < 60 then s.early = s.early + 1 end
            end
        end
    end
    for _, had in pairs(weaponAny) do if not had then s.never = s.never + 1 end end
    return s
end
local function pct(a, b) return b > 0 and math.floor(a / b * 100 + 0.5) or nil end

-- better or worse over the night: the newer half against the older half
local function trend(pl, pulls)
    local list = {}
    for _, q in ipairs(pulls) do if pl.scores[q.id] then list[#list + 1] = pl.scores[q.id] end end
    if #list < 3 then return "flat" end
    local half = math.floor(#list / 2)
    local old, new = 0, 0
    for i = 1, half do old = old + list[i] end
    for i = #list - half + 1, #list do new = new + list[i] end
    local diff = (new - old) / half
    if diff >= 8 then return "up" elseif diff <= -8 then return "down" end
    return "flat"
end

-- opts.go(tab): switches to another view (a click on a score opens that pull)
function A.NightView(parent, opts)
    opts = opts or {}
    local v = CreateFrame("Frame", nil, parent)
    addBanner(v, opts)
    v.tiles = {}
    for i = 1, 6 do
        local t = makeTile(v)
        if i == 1 then t:SetPoint("TOPLEFT", 0, -BANNER) else t:SetPoint("LEFT", v.tiles[i - 1], "RIGHT", 8, 0) end
        v.tiles[i] = t
    end
    -- the kills lead to the timeline, the enchants to the gear
    for i, to in pairs({ [1] = "timeline", [6] = "gear" }) do
        v.tiles[i]:SetScript("OnMouseUp", function() if opts.go then opts.go(to) end end)
        v.tiles[i]:HookScript("OnEnter", function(self) self:SetBackdropBorderColor(Theme.Color("textDim")) end)
        v.tiles[i]:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
    end
    -- a raid with more pulls than columns: arrows below the table on the right
    v.page = 1
    v.newer = UI.IconButton(v, "chevron-left", 22, function() v.page = v.page - 1; v:Draw() end)
    v.older = UI.IconButton(v, "chevron-right", 22, function() v.page = v.page + 1; v:Draw() end)
    v.older:SetPoint("BOTTOMRIGHT", 0, -2)
    v.newer:SetPoint("RIGHT", v.older, "LEFT", -4, 0)
    v.range = UI.Text(v, 11, "textDim", "RIGHT")
    v.range:SetPoint("RIGHT", v.newer, "LEFT", -8, 0)
    v:SetScript("OnSizeChanged", function(self, w) layoutTiles(self.tiles, w or self:GetWidth()); layoutTiles(self.lines, w or self:GetWidth()) end)
    v.cap = UI.Text(v, 10, "muted", nil, nil, true)
    v.cap:SetPoint("TOPLEFT", 0, -78 - BANNER)
    v.cap:SetText(ns.Upper(L.AN_RECURRING))
    v.lines = {}
    for i = 1, 3 do
        local l = UI.Panel(v, "panel", "borderDim")
        UI.Round(l, 3)
        l:SetHeight(42)
        if i == 1 then l:SetPoint("TOPLEFT", 0, -92 - BANNER) else l:SetPoint("TOPLEFT", v.lines[i - 1], "TOPRIGHT", 8, 0) end
        l.bar = UI.Fill(l, "bad", "ARTWORK"); l.bar:SetPoint("TOPLEFT", 1, -1); l.bar:SetPoint("BOTTOMLEFT", 1, 1); l.bar:SetWidth(3)
        l.text = UI.Text(l, 11, "text", nil, nil, true); l.text:SetPoint("TOPLEFT", 12, -7); l.text:SetPoint("TOPRIGHT", -6, -7)
        l.who = UI.Text(l, 10, "muted"); l.who:SetPoint("TOPLEFT", 12, -24); l.who:SetPoint("TOPRIGHT", -6, -24)
        l.text:SetWordWrap(false); l.who:SetWordWrap(false)
        l:EnableMouse(true)
        l:SetScript("OnEnter", function(self) if self.full then UI.Tooltip(self, self.text:GetText(), { self.full }) end end)
        l:SetScript("OnLeave", function() GameTooltip:Hide() end)
        v.lines[i] = l
    end
    v.foot = UI.Text(v, 11, "muted")
    v.foot:SetPoint("BOTTOMLEFT", 0, 4); v.foot:SetPoint("BOTTOMRIGHT", 0, 4)
    v.foot:SetWordWrap(false)
    v.foot:SetText(L.AN_NIGHT_FOOT)

    -- one table per number of pull columns (built when first needed)
    v.tables = {}
    local function tableFor(n)
        if v.tables[n] then return v.tables[n] end
        local cols = { { key = "name", title = L.AN_COL_PLAYER, flex = true, minWidth = 120, iconSize = 16, iconSet = function(tex, row)
                local m = ns.Database.Member and ns.Database.Member(row.key)
                return ns.SetSpecIcon(tex, row.class ~= "?" and row.class or nil, ns.SpecPoints(m))
            end,
            text = function(row)
                local name = ns.ColorName(Names.Display(row.key), row.class ~= "?" and row.class or nil)
                return row.none and name .. Theme.HexColor("muted", "  " .. L.AN_NO_ADDON) or name
            end, onClick = function(row) if not row.none then A.ShowRaider(row.key, selected()) end end } }
        -- (next to the name: a long raid does not push it out)
        cols[#cols + 1] = { key = "avg", title = L.AN_COL_AVG, width = 52, text = function(row)
            if row.none then return Theme.HexColor("muted", "–") end
            return Theme.HexColor(A.ScoreRole(row.avg), tostring(row.avg))
        end }
        for i = 1, n do
            cols[#cols + 1] = { key = "p" .. i, title = "", width = 62, pillMin = 44, text = function(row)
                local q = v.data and v.data.newest[i]
                local s = q and row.scores[q.id]
                if s then return tostring(s) end
                -- "?" was there, but the record did not arrive; "–" was not in this pull (or has no addon)
                if q and not row.none and q.roster and q.roster[row.key] then return Theme.HexColor("warn", "?") end
                return Theme.HexColor("muted", "–")
            end, pill = function(row)
                local q = v.data and v.data.newest[i]
                local s = q and row.scores[q.id]
                if s then return Theme.Color(A.ScoreRole(s)) end
            end }
        end
        -- (icons: the font has no arrow glyphs)
        cols[#cols + 1] = { key = "trend", title = L.AN_COL_TREND, width = 96, iconRowSize = 14, iconRow = function(row)
            if row.none then return nil end
            if row.trend == "up" then return { { glyph = "trending-up", role = "good", label = L.AN_TREND_UP } }
            elseif row.trend == "down" then return { { glyph = "trending-down", role = "bad", label = L.AN_TREND_DOWN } } end
            return { { glyph = "dot", role = "muted", size = 8, label = L.AN_TREND_FLAT } }
        end, text = function() return "" end }
        cols[#cols + 1] = { key = "why", title = L.AN_COL_WHY, flex = 1.4, minWidth = 140, text = function(row)
            return Theme.HexColor("muted", row.why or "–")
        end }
        local t = UI.List(v, { rowHeight = 28, noSort = true, columns = cols,
            -- a click on a score: that pull in the pulls tab
            onClick = function(row, _, line)
                if not (v.data and line and line.cells) then return end
                for i = 1, n do
                    local cell = line.cells[i + 2]
                    local q = v.data.newest[i]
                    if cell and q and cell.IsMouseOver and cell:IsMouseOver() and row.scores[q.id] then
                        A.selected = q.id
                        if opts.go then opts.go("pulls") end
                        A.Redraw()
                        return
                    end
                end
            end })
        t:SetEmptyText(L.AN_EMPTY, L.AN_EMPTY_HINT, "chart-bar-big")
        t:Hide()
        v.tables[n] = t
        return t
    end

    function v:Draw()
        layoutTiles(self.tiles, self:GetWidth()); layoutTiles(self.lines, self:GetWidth())
        local p = selected()
        -- another raid starts at its newest pulls
        local raidKey = p and A.RaidKey(p)
        if raidKey ~= self.raidKey then self.raidKey, self.page = raidKey, 1 end
        self.data = p and nightData(p, self.page) or nil
        local d = self.data
        self.page = d and d.page or 1
        local paged = d ~= nil and d.pages > 1
        self.newer:SetShown(paged); self.older:SetShown(paged)
        self.range:SetText(paged and L.AN_RANGE:format(d.from - #d.newest + 1, d.from, #d.pulls) or "")
        if paged then
            self.newer:SetEnabled(d.page > 1); self.newer:SetAlpha(d.page > 1 and 1 or 0.35)
            self.older:SetEnabled(d.page < d.pages); self.older:SetAlpha(d.page < d.pages and 1 or 0.35)
        end
        local n = d and math.max(1, #d.newest) or 1
        local tbl = tableFor(n)
        for k, t in pairs(self.tables) do t:SetShown(k == n) end
        self.table = tbl
        for i = 1, n do
            local h = tbl.header.cells[i + 2]
            local q = d and d.newest[i]
            if h then h.text:SetText(q and ns.Upper(("#%d %s"):format(A.Number(q), (q.n or "?"):gsub("^The ", ""):sub(1, 4))) or "") end
        end
        for _, t in ipairs(self.tiles) do t:SetShown(d ~= nil) end
        -- (the arrows take the right end of the line below the table)
        self.foot:SetPoint("BOTTOMRIGHT", paged and -190 or 0, 4)
        self:Head(p, d and L.AN_NIGHT_PILL:format(#d.pulls, d.withData, #d.rows))
        if not d then
            for _, l in ipairs(self.lines) do l:Hide() end
            self.cap:Hide()
            tbl:ClearAllPoints(); tbl:SetPoint("TOPLEFT", 0, 0); tbl:SetPoint("BOTTOMRIGHT", 0, 22)
            tbl:SetRows({})
            return
        end
        local s = nightStats(d)
        local wipes = #d.pulls - s.kills
        self.tiles[1]:Set(L.AN_N_KILLS, s.kills .. Theme.HexColor("muted", " / " .. #d.pulls),
            L.AN_N_KILLS_SUB:format(wipes, math.floor(s.secs / 60 + 0.5)), s.kills > 0 and "good" or "bad", "shield")
        local fp = pct(s.flask, s.pp)
        self.tiles[2]:Set(L.AN_T_FLASK, fp and (fp .. "%") or "–", L.AN_N_OF_PP, fp and A.ScoreRole(fp) or "muted", "flask-conical")
        local wp = pct(s.weapon, s.weaponN)
        self.tiles[3]:Set(L.AN_T_WEAPON, wp and (wp .. "%") or "–", s.never > 0 and L.AN_N_NEVER:format(s.never) or L.AN_TT_ALL_GOOD,
            wp and A.ScoreRole(wp) or "muted", "sword")
        local tp = pct(s.tu, s.tp)
        self.tiles[4]:Set(L.AN_T_TRINKETS, tp and (tp .. "%") or "–", L.AN_T_OF_POSSIBLE, tp and A.ScoreRole(tp) or "muted", "gem")
        self.tiles[5]:Set(L.AN_T_DEATHS, tostring(s.deaths), s.deaths > 0 and L.AN_T_DEATHS_SUB:format(s.early) or L.AN_T_NONE,
            s.deaths == 0 and "good" or "bad", "skull")
        local gaps, known = 0, 0
        for _, row in ipairs(d.rows) do
            local gear = A.Gear(p, row.key)
            if gear then
                known = known + 1
                if #(A.EnchantGaps(gear, row.class)) > 0 then gaps = gaps + 1 end
            end
        end
        self.tiles[6]:Set(L.AN_ENCHANTS, known > 0 and tostring(gaps) or "–", known > 0 and L.AN_N_GAPS or L.AN_G_NONE_KNOWN,
            known == 0 and "muted" or gaps > 0 and "bad" or "good", "sparkles")
        self.cap:SetShown(#d.recurring > 0)
        for i, l in ipairs(self.lines) do
            local r = d.recurring[i]
            l:SetShown(r ~= nil)
            if r then l.text:SetText(r.text); l.who:SetText(r.who); l.full = r.all end
        end
        for _, row in ipairs(d.rows) do row.trend = trend(row, d.pulls) end
        local top = (#d.recurring > 0 and -144 or -78) - BANNER
        tbl:ClearAllPoints()
        tbl:SetPoint("TOPLEFT", 0, top); tbl:SetPoint("BOTTOMRIGHT", 0, 22)
        tbl:SetRows(d.rows)
    end
    v:SetScript("OnShow", function(self) self:Draw() end)
    views[#views + 1] = v
    return v
end

A.views = views
function A.Redraw()
    for _, v in ipairs(views) do if v:IsVisible() then v:Draw() end end
    for _, dd in ipairs(pickers) do if dd:IsVisible() then dd:Refresh() end end
end
ns.On("LG_ANALYSIS", function() A.Redraw() end)
