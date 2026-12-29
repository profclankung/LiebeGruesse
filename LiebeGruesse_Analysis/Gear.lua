-- Raid analysis, the gear: who wears something without an enchant or with one for
-- low levels – and the card of a raider (last raids, this raid, the whole gear).
local _, ns = ...
local A = ns.Analysis
local UI, Theme, L, Names, Items = ns.UI, ns.Theme, ns.L, ns.Names, ns.Items
local Kit = A.Kit

local function slotName(slot) return L["SLOT_" .. slot.key] end

-- "Chest: Minor Stats"
local function weakSlots(list, gear)
    if #list == 0 then return Theme.HexColor("muted", "–") end
    local out = {}
    for i, slot in ipairs(list) do
        out[i] = slotName(slot) .. ": " .. Theme.HexColor("warn", A.EnchantName(gear[slot.id], slot.key:lower()) or L.AN_G_WEAK)
    end
    return table.concat(out, Theme.HexColor("muted", "  ·  "))
end

-- the raiders of the raid of p: { rows = { { key, class, gear, from, miss, weak, n } }, known, fine, miss, weak, top, topN }
function A.GearData(p)
    local d = { rows = {}, known = 0, fine = 0, miss = 0, weak = 0 }
    local there = {}
    for _, q in ipairs(A.PullsOf(A.RaidKey(p))) do
        for key, class in pairs(q.roster or {}) do there[key] = there[key] or class end
        for key, r in pairs(q.p) do there[key] = r.c or there[key] or "?" end
    end
    local often = {}
    for key, class in pairs(there) do
        local gear, from = A.Gear(p, key)
        local row = { key = key, class = class ~= "?" and class or nil, gear = gear, from = from, miss = {}, weak = {}, n = 0 }
        if gear then
            row.miss, row.weak, row.n = A.EnchantGaps(gear, row.class)
            d.known = d.known + 1
            if #row.miss + #row.weak == 0 then d.fine = d.fine + 1 end
            d.miss, d.weak = d.miss + #row.miss, d.weak + #row.weak
            for _, slot in ipairs(row.miss) do often[slot] = (often[slot] or 0) + 1 end
        end
        d.rows[#d.rows + 1] = row
    end
    for _, slot in ipairs(Items.SLOTS) do
        if often[slot] and often[slot] > (d.topN or 0) then d.top, d.topN = slotName(slot), often[slot] end
    end
    table.sort(d.rows, function(a, b)
        if #a.miss ~= #b.miss then return #a.miss > #b.miss end
        if #a.weak ~= #b.weak then return #a.weak > #b.weak end
        if (a.gear ~= nil) ~= (b.gear ~= nil) then return a.gear ~= nil end
        return a.key < b.key
    end)
    return d
end

local function slots(list, role)
    if #list == 0 then return Theme.HexColor("muted", "–") end
    local out = {}
    for i, slot in ipairs(list) do out[i] = Theme.HexColor(role, slotName(slot)) end
    return table.concat(out, Theme.HexColor("muted", "  ·  "))
end
local function slotTip(list, gear)
    local lines = {}
    for i, slot in ipairs(list) do
        local item = gear[slot.id]
        local _, name, info = A.EnchantName(item, slot.key:lower())
        lines[#lines + 1] = { slotName(slot), Kit.inlineIcon(Items.Icon(item)) .. " " .. Items.LinkText(item):gsub("|h%[(.-)%]|h", "|h%1|h") }
        if name then lines[#lines + 1] = { " ", Theme.HexColor("warn", name) .. (info and info ~= name and Theme.HexColor("muted", "  " .. info) or "") } end
    end
    return lines
end

function A.GearView(parent, opts)
    local v = CreateFrame("Frame", nil, parent)
    v.all = false
    A.AddBanner(v, opts)
    v.tiles = {}
    for i = 1, 4 do
        local t = Kit.makeTile(v)
        if i == 1 then t:SetPoint("TOPLEFT", 0, -A.BANNER) else t:SetPoint("LEFT", v.tiles[i - 1], "RIGHT", 8, 0) end
        v.tiles[i] = t
    end
    local y = -A.BANNER - 74
    v.pick = UI.Segmented(v, 220, { { value = false, text = L.AN_G_GAPS }, { value = true, text = L.AN_G_ALL } },
        function() return v.all end, function(on) v.all = on; v:Draw() end)
    v.pick:SetPoint("TOPLEFT", 0, y)
    v.note = UI.Text(v, 11.5, "muted"); v.note:SetPoint("LEFT", v.pick, "RIGHT", 12, 0)
    v.table = UI.List(v, { rowHeight = 28, noSort = true, cellTips = true, columns = {
        { key = "name", title = L.AN_COL_PLAYER, flex = true, minWidth = 120, iconSize = 16, iconSet = function(tex, row)
            local m = ns.Database.Member and ns.Database.Member(row.key)
            return ns.SetSpecIcon(tex, row.class, ns.SpecPoints(m))
        end, text = function(row)
            local name = ns.ColorName(Names.Display(row.key), row.class)
            if row.from == "guild" then name = name .. Theme.HexColor("muted", "  " .. L.AN_G_NOW) end
            return name
        end, tip = function(row) return Names.Display(row.key), { L.AN_TIP_RAIDER, row.from == "guild" and L.AN_G_NOW_TIP or nil } end,
          onClick = function(row) A.ShowRaider(row.key, A.Selected()) end },
        { key = "miss", title = L.AN_G_MISS, flex = 1.3, minWidth = 150, text = function(row)
            if not row.gear then return Theme.HexColor("muted", L.AN_G_UNKNOWN) end
            return slots(row.miss, "bad")
        end, tip = function(row) if #row.miss > 0 then return L.AN_G_MISS, slotTip(row.miss, row.gear) end end },
        { key = "weak", title = L.AN_G_WEAK, flex = 1.9, minWidth = 190, text = function(row)
            return row.gear and weakSlots(row.weak, row.gear) or Theme.HexColor("muted", "–")
        end, tip = function(row) if #row.weak > 0 then return L.AN_G_WEAK, slotTip(row.weak, row.gear) end end },
        { key = "items", title = "", width = 74, text = function() return Theme.HexColor("accent", L.AN_G_ITEMS) end,
          onClick = function(row) A.ShowRaider(row.key, A.Selected()) end },
    } })
    v.table:SetPoint("BOTTOMRIGHT", 0, 0)
    v:SetScript("OnSizeChanged", function(self, w) Kit.layoutTiles(self.tiles, w or self:GetWidth()) end)
    function v:Draw()
        Kit.layoutTiles(self.tiles, self:GetWidth())
        local p = A.Selected()
        self:Head(p)
        for _, t in ipairs(self.tiles) do t:SetShown(p ~= nil) end
        self.pick:SetShown(p ~= nil); self.note:SetShown(p ~= nil)
        self.table:SetPoint("TOPLEFT", 0, p and y - 32 or 0)
        if not p then
            self.table:SetEmptyText(L.AN_EMPTY, L.AN_EMPTY_HINT, "chart-bar-big")
            self.table:SetRows({})
            return
        end
        self.pick:Refresh()
        local d = A.GearData(p)
        self.data = d
        local guild = 0
        for _, row in ipairs(d.rows) do if row.from == "guild" then guild = guild + 1 end end
        self.note:SetText(guild > 0 and L.AN_G_NOTE_GUILD or L.AN_G_NOTE)
        local t = self.tiles
        local none = d.known == 0
        t[1]:Set(L.AN_G_FINE, d.fine .. Theme.HexColor("muted", " / " .. d.known), L.AN_G_RAIDERS,
            none and "muted" or A.ScoreRole(d.fine / d.known * 100), "sparkles")
        t[2]:Set(L.AN_G_MISS, tostring(d.miss), L.AN_G_SLOTS, none and "muted" or d.miss > 0 and "bad" or "good", "x")
        t[3]:Set(L.AN_G_WEAK, tostring(d.weak), L.AN_G_SLOTS, none and "muted" or d.weak > 0 and "warn" or "good", "triangle-alert")
        t[4]:Set(L.AN_G_OFTEN, d.top or "–", d.top and L.AN_G_N_RAIDERS:format(d.topN) or L.AN_T_NONE, "muted", "users")
        local rows = {}
        for _, row in ipairs(d.rows) do if self.all or #row.miss + #row.weak > 0 then rows[#rows + 1] = row end end
        self.table:SetEmptyText(none and L.AN_G_NONE_KNOWN or L.AN_G_ALL_FINE, none and L.AN_G_HINT or nil, "sparkles")
        self.table:SetRows(rows)
    end
    v:SetScript("OnShow", function(self) self:Draw() end)
    A.views[#A.views + 1] = v
    return v
end

---------------------------------------------------------------------------
-- The card of a raider
---------------------------------------------------------------------------
local card
local BARS, BAR_H = 8, 56
local function create()
    -- (part of the main window: stands in its middle, moves and closes with it)
    local main = ns.Window.Frame() or UIParent
    local f = UI.Panel(main, "bg", "border")
    f:SetSize(800, 470)
    f:SetPoint("CENTER", main, "CENTER", 0, -10)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    _G.LiebeGruesseAnalysisRaider = f
    tinsert(UISpecialFrames, "LiebeGruesseAnalysisRaider")
    f.head = UI.Fill(f, "header", "BACKGROUND")
    f.head:SetPoint("TOPLEFT", 1, -1); f.head:SetPoint("TOPRIGHT", -1, -1); f.head:SetHeight(44)
    f.title = UI.Text(f, 17, "text", nil, nil, true); f.title:SetPoint("TOPLEFT", 16, -14)
    f.role = UI.Text(f, 11.5, "textDim"); f.role:SetPoint("LEFT", f.title, "RIGHT", 10, -1)
    UI.CloseX(f, function() f:Hide() end, 20, -12, -12)
    local function cap(text, x, y)
        local t = UI.Text(f, 13, "text", nil, nil, true); t:SetPoint("TOPLEFT", x, y); t:SetText(text)
        return t
    end
    cap(L.AN_R_LAST, 16, -56)
    f.none = UI.Text(f, 11.5, "muted"); f.none:SetPoint("TOPLEFT", 16, -96); f.none:SetText(L.AN_R_NOTHING)
    -- the last raids: a bar per raid, a click opens it
    f.bars = {}
    for i = 1, BARS do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(34, BAR_H + 34)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 40, -74)
        b.day = UI.Text(b, 10, "textDim", "CENTER"); b.day:SetPoint("BOTTOM", 0, 0)
        b.bar = b:CreateTexture(nil, "ARTWORK"); b.bar:SetPoint("BOTTOM", 0, 15); b.bar:SetWidth(34)
        b.val = UI.Text(b, 12, "text", "CENTER", nil, true); b.val:SetPoint("BOTTOM", b.bar, "TOP", 0, 3)
        b:SetScript("OnEnter", function(self)
            self.bar:SetAlpha(1)
            UI.Tooltip(self, self.raid.title, { A.RaidTimes(self.raid), L.AN_R_OPEN })
        end)
        b:SetScript("OnLeave", function(self) self.bar:SetAlpha(0.8); GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            A.PickRaid(self.raid.key)
            A.Redraw()
            A.ShowRaider(f.key, A.Selected())
        end)
        f.bars[i] = b
    end
    f.raid = cap("", 16, -176)
    f.raid:SetWidth(318); f.raid:SetWordWrap(false)
    f.lines = {}
    for i = 1, 9 do
        local l = CreateFrame("Frame", nil, f)
        l:SetSize(318, 24); l:SetPoint("TOPLEFT", 16, -196 - (i - 1) * 25)
        l.name = UI.Text(l, 12, "text"); l.name:SetPoint("LEFT", 0, 0)
        l.value = UI.Text(l, 12, "text", "RIGHT", nil, true); l.value:SetPoint("RIGHT", 0, 0)
        local hair = UI.Fill(l, "borderDim", "ARTWORK"); hair:SetPoint("BOTTOMLEFT"); hair:SetPoint("BOTTOMRIGHT"); UI.Hair(hair)
        f.lines[i] = l
    end
    f.gearCap = cap(L.AN_TAB_GEAR, 366, -56)
    f.gearNote = UI.Text(f, 11, "muted", "RIGHT"); f.gearNote:SetPoint("TOPRIGHT", -16, -58)
    f.slots = {}
    for i, slot in ipairs(Items.SLOTS) do
        local l = CreateFrame("Frame", nil, f)
        l:SetSize(418, 22); l:SetPoint("TOPLEFT", 366, -76 - (i - 1) * 22)
        l.slot = slot
        l.name = UI.Text(l, 11, "textDim"); l.name:SetPoint("LEFT", 0, 0); l.name:SetText(slotName(slot))
        l.icon = l:CreateTexture(nil, "ARTWORK"); l.icon:SetSize(16, 16); l.icon:SetPoint("LEFT", 70, 0); Theme.Crop(l.icon)
        l.state = UI.Text(l, 11, "text", "RIGHT", nil, true); l.state:SetPoint("RIGHT", 0, 0); l.state:SetWidth(165); l.state:SetWordWrap(false)
        l.item = UI.Text(l, 11.5, "text"); l.item:SetPoint("LEFT", 92, 0); l.item:SetPoint("RIGHT", -172, 0); l.item:SetWordWrap(false)
        local hair = UI.Fill(l, "borderDim", "ARTWORK"); hair:SetPoint("BOTTOMLEFT"); hair:SetPoint("BOTTOMRIGHT"); UI.Hair(hair)
        l:EnableMouse(true)
        l:SetScript("OnEnter", function(self) if self.link then Items.ShowTooltip(self, self.link) end end)
        l:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.slots[i] = l
    end
    f:Hide()
    f:SetScript("OnShow", function(self) self:Raise() end)
    return f
end

local STATE = { miss = { "AN_G_MISS", "bad" }, weak = { "AN_G_WEAK", "warn" }, ok = { "AN_G_OK", "good" } }
local function draw()
    local f = card
    if not f or not f.key then return end
    local key, p = f.key, f.pull and A.ByID(f.pull)
    if not p then f:Hide(); return end
    local raidKey = A.RaidKey(p)
    local class, roleKey
    -- the last raids with a record of this raider, the oldest left
    local list = {}
    for _, r in ipairs(A.Raids()) do
        local s = #list < BARS and A.RaiderScore(r.key, key)
        if s then table.insert(list, 1, { A.RaidInfo(r.key), s }) end
    end
    for i, b in ipairs(f.bars) do
        local e = list[i]
        b:SetShown(e ~= nil)
        if e then
            b.raid = e[1]
            local role = A.ScoreRole(e[2])
            b.val:SetText(Theme.HexColor(role, tostring(e[2])))
            b.bar:SetColorTexture(Theme.Color(role)); b.bar:SetAlpha(0.8)
            b.bar:SetHeight(math.max(2, e[2] / 100 * BAR_H))
            b.day:SetText(date("%d.%m.", e[1].at))
            b.day:SetTextColor(Theme.Color(e[1].key == raidKey and "text" or "textDim"))
        end
    end
    f.none:SetShown(#list == 0)
    local sum, extra = A.NewSum(), 0
    for _, q in ipairs(A.PullsOf(raidKey)) do
        class = class or (q.roster and q.roster[key] ~= "?" and q.roster[key]) or nil
        local r = q.p[key]
        if r then
            class, roleKey = r.c or class, r.r
            A.AddSum(sum, r)
            local ex = A.Extras(r)
            if ex and #ex > 0 then extra = extra + 1 end
        end
    end
    f.title:SetText(ns.ColorName(Names.Display(key), class))
    f.role:SetText(roleKey and Kit.role(roleKey) or "")
    local e = A.RaidInfo(raidKey)
    f.raid:SetText(e.title .. " · " .. e.day)
    local rows = {}
    for _, part in ipairs(A.SUM_PARTS) do
        local s = sum[part[1]]
        if s[2] > 0 then rows[#rows + 1] = { L[part[2]], Theme.HexColor(A.ScoreRole(A.Percent(s)), s[1] .. " / " .. s[2]) } end
    end
    if sum.n > 0 then
        local dps, hps = A.PerSecond(raidKey, key)
        if dps then rows[#rows + 1] = { L.AN_R_PER_S, dps .. " / " .. hps } end
        rows[#rows + 1] = { L.AN_R_EXTRAS, extra .. " / " .. sum.n }
        rows[#rows + 1] = { L.AN_T_DEATHS, Theme.HexColor(sum.deaths > 0 and "warn" or "good", tostring(sum.deaths)) }
    else rows[1] = { L.AN_R_NOTHING, "" } end
    for i, l in ipairs(f.lines) do
        l:SetShown(rows[i] ~= nil)
        if rows[i] then l.name:SetText(rows[i][1]); l.value:SetText(rows[i][2]) end
    end
    local gear, from = A.Gear(p, key)
    f.gearNote:SetText(not gear and L.AN_G_UNKNOWN or from == "guild" and L.AN_G_NOW or L.AN_R_WORN)
    for _, l in ipairs(f.slots) do
        local item = gear and gear[l.slot.id]
        l.link = item
        l.icon:SetShown(item ~= nil)
        if item then
            l.icon:SetTexture(Items.Icon(item))
            l.item:SetText((Items.LinkText(item):gsub("|h%[(.-)%]|h", "|h%1|h")))
        else l.item:SetText(Theme.HexColor("muted", "–")) end
        local st = STATE[item and A.EnchantState(l.slot.id, item, class) or ""]
        local ench = item and A.EnchantName(item, l.slot.key:lower())
        l.state:SetText(ench and Theme.HexColor(st and st[2] or "good", ench) or st and Theme.HexColor(st[2], L[st[1]]) or Theme.HexColor("muted", "–"))
    end
end

-- the card of a raider for the raid of pull p (the one shown); a second click closes it
function A.ShowRaider(key, p)
    if not key or not p then return end
    card = card or create()
    if card:IsShown() and card.key == key and card.pull == p.id then card:Hide(); return end
    card.key, card.pull = key, p.id
    draw()
    if not card:IsShown() then card:Show(); UI.Motion.Open(card) end
end
function A.RaiderCard() return card end
ns.On("LG_ANALYSIS", function() if card and card:IsShown() then draw() end end)
-- item names the game loaded meanwhile
ns.On("LG_ITEMS", function()
    ns.Debounce("analysis-items", 0.3, function()
        if card and card:IsShown() then draw() end
        for _, v in ipairs(A.views) do if v.pick and v:IsVisible() then v:Draw() end end
    end)
end)
