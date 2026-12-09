-- Personal statistics per character: dungeon and raid runs, boss kills and
-- wipes, epics seen and received, deaths, quests and gold.
local _, ns = ...
local Stats = ns.NewModule("stats")
ns.Stats = Stats
local UI, Theme, L, Names, Items = ns.UI, ns.Theme, ns.L, ns.Names, ns.Items

local function data(char)
    char = char or ns.Database.Char()
    char.stats = char.stats or {}
    local s = char.stats
    s.bosses = s.bosses or {}
    s.instances = s.instances or {}
    for _, k in ipairs({ "epicsSeen", "epicsLooted", "legendary", "deaths", "quests", "goldIn", "goldOut", "kills" }) do
        s[k] = s[k] or 0
    end
    s.since = s.since or ns.Now()
    return s
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
local current      -- { name, id, type, entered }
local lastLeft = {}

local function checkInstance()
    local inside, kind = IsInInstance()
    local name, _, _, _, _, _, _, mapID = ns.Call(GetInstanceInfo)
    if inside and name and (kind == "party" or kind == "raid") then
        -- ten-player dungeons in a raid group count as dungeon
        if kind == "raid" and not ns.RaidInstance() then kind = "party" end
        if current and current.id == mapID then return end
        local s = data()
        local entry = s.instances[name] or { runs = 0, kind = kind }
        -- a new run unless we were inside the same instance in the last 30 minutes
        if not lastLeft[mapID] or ns.Now() - lastLeft[mapID] > 1800 then
            entry.runs = entry.runs + 1
            entry.last = ns.Now()
            Stats.NewRun()
        end
        entry.kind = kind
        s.instances[name] = entry
        current = { name = name, id = mapID, kind = kind }
    elseif current then
        lastLeft[current.id] = ns.Now()
        current = nil
    end
end
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(2, checkInstance) end)
ns.On("ZONE_CHANGED_NEW_AREA", function() ns.After(2, checkInstance) end)

-- pulls, wipes, kills, fastest kill and first-try kills per boss. A first try is
-- a kill on the first pull of that boss since entering the instance (a new run).
local pullStart, runPulls = nil, {}
ns.On("ENCOUNTER_START", function(_, encounterID, name)
    if ns.IsSecret(name) or type(name) ~= "string" then return end
    pullStart = GetTime()
    local s = data()
    local b = s.bosses[name] or { k = 0, w = 0 }
    b.p = (b.p or 0) + 1
    b.where = current and current.name or b.where
    b.kind = current and current.kind or b.kind
    if ns.Num(encounterID) then b.id = encounterID end
    s.bosses[name] = b
    runPulls[name] = (runPulls[name] or 0) + 1
end)
ns.On("ENCOUNTER_END", function(_, _, name, _, _, success)
    if ns.IsSecret(name) or ns.IsSecret(success) or type(name) ~= "string" then return end
    local s = data()
    local b = s.bosses[name] or { k = 0, w = 0 }
    if success == 1 then
        b.k = b.k + 1; b.last = ns.Now()
        local dur = pullStart and math.floor(GetTime() - pullStart + 0.5)
        if dur and dur > 0 and (not b.best or dur < b.best) then b.best = dur end
        if (runPulls[name] or 1) <= 1 then
            b.ft = (b.ft or 0) + 1
            if ns.Achievements then ns.Achievements.Bump((b.kind == "raid") and "firstTryRaid" or "firstTryDungeon") end
        end
    else
        b.w = b.w + 1
    end
    pullStart = nil
    b.where = current and current.name or b.where
    b.kind = current and current.kind or b.kind
    s.bosses[name] = b
end)
-- a new instance visit starts the "first try" count again
function Stats.NewRun() wipe(runPulls) end

local seenSources = {}
ns.On("LOOT_OPENED", function()
    local s = data()
    for slot = 1, (ns.Call(GetNumLootItems) or 0) do
        local link = ns.Call(GetLootSlotLink, slot)
        local item = Items.String(link)
        local info = item and Items.Info(item)
        if info and (info.quality or 0) >= 4 then
            local source = GetLootSourceInfo and ns.Call(GetLootSourceInfo, slot) or tostring(slot)
            local key = tostring(source) .. ":" .. item
            if not seenSources[key] then
                seenSources[key] = true
                s.epicsSeen = s.epicsSeen + 1
            end
        end
    end
end)

local lootPatterns
ns.On("CHAT_MSG_LOOT", function(_, text)
    if ns.IsSecret(text) or type(text) ~= "string" then return end
    if not lootPatterns then
        lootPatterns = {}
        for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF" }) do
            local fmt = _G[name]
            if type(fmt) == "string" then
                lootPatterns[#lootPatterns + 1] = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)") .. "$"
            end
        end
    end
    for _, p in ipairs(lootPatterns) do
        local link = text:match(p)
        if link then
            if ns.FromMail() then return end
            local info = Items.Info(Items.String(link))
            if info and (info.quality or 0) >= 4 then
                local s = data()
                s.epicsLooted = s.epicsLooted + 1
                if info.quality >= 5 then s.legendary = s.legendary + 1 end
                s.lastEpic = Items.String(link)
            end
            return
        end
    end
end)

ns.On("PLAYER_DEAD", function() local s = data(); s.deaths = s.deaths + 1 end)
ns.On("QUEST_TURNED_IN", function() local s = data(); s.quests = s.quests + 1 end)

local lastMoney
ns.On("PLAYER_MONEY", function()
    local money = ns.Call(GetMoney)
    if not money then return end
    if lastMoney then
        local s = data()
        local diff = money - lastMoney
        if diff > 0 then s.goldIn = s.goldIn + diff else s.goldOut = s.goldOut - diff end
    end
    lastMoney = money
end)
function Stats:OnLogin() lastMoney = ns.Call(GetMoney); ns.After(3, checkInstance) end

---------------------------------------------------------------------------
-- Aggregation (one character or all characters of the account)
---------------------------------------------------------------------------
function Stats.Collect(which)
    local chars = {}
    if which == "all" then
        for _, char in pairs(ns.db.chars) do if char.stats then chars[#chars + 1] = char end end
    else
        chars[1] = ns.Database.Char()
    end
    local out = { bosses = {}, instances = {}, epicsSeen = 0, epicsLooted = 0, legendary = 0, deaths = 0, quests = 0,
        goldIn = 0, goldOut = 0, dungeons = 0, raids = 0, kills = 0, wipes = 0 }
    for _, char in ipairs(chars) do
        local s = data(char)
        for _, k in ipairs({ "epicsSeen", "epicsLooted", "legendary", "deaths", "quests", "goldIn", "goldOut" }) do out[k] = out[k] + s[k] end
        for name, b in pairs(s.bosses) do
            local o = out.bosses[name] or { name = name, k = 0, w = 0, p = 0, ft = 0, where = b.where, kind = b.kind }
            o.k, o.w = o.k + b.k, o.w + b.w
            o.p, o.ft = o.p + (b.p or (b.k + b.w)), o.ft + (b.ft or 0)
            if b.best and (not o.best or b.best < o.best) then o.best = b.best end
            o.kind = o.kind or b.kind
            o.last = math.max(o.last or 0, b.last or 0)
            out.bosses[name] = o
            out.kills, out.wipes = out.kills + b.k, out.wipes + b.w
        end
        for name, inst in pairs(s.instances) do
            local o = out.instances[name] or { name = name, runs = 0, kind = inst.kind }
            o.runs = o.runs + inst.runs
            o.last = math.max(o.last or 0, inst.last or 0)
            out.instances[name] = o
            if inst.kind == "raid" then out.raids = out.raids + inst.runs else out.dungeons = out.dungeons + inst.runs end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
local which = "char"

UI.AddPage("stats", L.PAGE_STATS, 70, function(root, page)
    local tabs = {}
    local holder = CreateFrame("Frame", nil, root)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
    holder:SetPoint("BOTTOMRIGHT")

    ---------------------------------------------------------------------
    -- Life statistics (own sheet)
    ---------------------------------------------------------------------
    local Life = ns.LifeStats
    local lifeTab = CreateFrame("Frame", nil, holder)
    lifeTab:SetAllPoints()
    local part = "overview"
    local KPI_H, CHAR_W = 74, 260
    -- top row: Overview | Characters | Dungeons & raids | Skills, the buttons on the right
    local lifeSeg = UI.Segmented(lifeTab, 340, { { value = "overview", text = L.LIFE_PART_OVERVIEW }, { value = "chars", text = L.LIFE_PART_CHARS },
        { value = "dungeons", text = L.LIFE_PART_DUNGEONS }, { value = "skills", text = L.LIFE_PART_SKILLS } },
        function() return part end, function(v) part = v; lifeTab.Refresh() end)
    lifeSeg:SetHeight(24)
    lifeSeg:SetPoint("TOPLEFT", 0, 0)
    local refresh = UI.Button(lifeTab, L.LIFE_REFRESH, 100, 24, function()
        if not Life.Capture(true) then ns.Print(L.LIFE_CANNOT_READ) end
        Life.AskPlayed()
        lifeTab.Refresh()
    end, "rotate-ccw")
    refresh:SetPoint("TOPRIGHT", 0, 0)
    local openWin = UI.Button(lifeTab, L.LIFE_OPEN_WINDOW, 130, 24, function() ns.LifeWindow.Show(ns.Names.Me()) end, "book-open")
    openWin:SetPoint("RIGHT", refresh, "LEFT", -6, 0)
    local targetBtn = UI.Button(lifeTab, L.LIFE_TARGET, 76, 24, function() ns.LifeStats.Inspect("target") end)
    targetBtn:SetPoint("RIGHT", openWin, "LEFT", -6, 0)

    -- five counts over all your characters
    local kpis = {}
    local KPIS = { "played", "gold", "bosses", "deaths", "quests" }
    for i, key in ipairs(KPIS) do
        local c = UI.Card(lifeTab, 3)
        c.key = key
        c.label = UI.Text(c, 10, "textDim", "LEFT", nil, true)
        c.label:SetPoint("TOPLEFT", 14, -12)
        c.label:SetText(ns.Upper(L["LIFE_KPI_" .. key:upper()]))
        c.value = UI.Text(c, 22, "text", "LEFT", nil, true)
        c.value:SetPoint("TOPLEFT", 14, -27)
        c.sub = UI.Text(c, 10.5, "textDim", "LEFT")
        c.sub:SetPoint("TOPLEFT", 14, -54)
        c.sub:SetPoint("TOPRIGHT", -10, -54)
        c.sub:SetWordWrap(false)
        kpis[i] = c
    end

    -- hours played per week (the last 12, this week in the accent colour)
    local chart = UI.Card(lifeTab, 3)
    chart:SetHeight(196)
    chart.cap = UI.Text(chart, 10, "textDim", "LEFT", nil, true)
    chart.cap:SetPoint("TOPLEFT", 16, -14)
    chart.cap:SetText(ns.Upper(L.LIFE_WEEKS))
    chart.note = UI.Text(chart, 10.5, "muted", "RIGHT")
    chart.note:SetPoint("TOPRIGHT", -16, -14)
    chart.base = UI.Fill(chart, "borderDim", "ARTWORK")
    UI.Hair(chart.base)
    chart.bars = {}
    local function paintChart()
        local list = Life.WeekList(12)
        local most, any = 0, false
        for _, wk in ipairs(list) do most = math.max(most, wk.s); if wk.s > 0 then any = true end end
        chart.note:SetText(any and L.LIFE_WEEKS_NOTE or L.LIFE_WEEKS_EMPTY)
        local w = (chart:GetWidth() or 600) - 32
        local gap = 10
        local bw = (w - (#list - 1) * gap) / #list
        local top, bottom = 40, 26
        local h = 196 - top - bottom - 16
        chart.base:ClearAllPoints()
        chart.base:SetPoint("BOTTOMLEFT", 16, bottom); chart.base:SetPoint("BOTTOMRIGHT", -16, bottom)
        for i, wk in ipairs(list) do
            local b = chart.bars[i]
            if not b then
                b = {}
                b.bar = UI.Fill(chart, "accent", "ARTWORK")
                b.val = UI.Text(chart, 10, "textDim", "CENTER", nil, true)
                b.label = UI.Text(chart, 10, "muted", "CENTER")
                chart.bars[i] = b
            end
            local x = 16 + (i - 1) * (bw + gap)
            local bh = most > 0 and math.max(wk.s > 0 and 2 or 0, h * wk.s / most) or 0
            b.bar:ClearAllPoints()
            b.bar:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, bottom + 1)
            b.bar:SetSize(math.max(1, bw), math.max(1, bh))
            b.bar:SetShown(bh > 0)
            local r, g, bl = Theme.Color("accent")
            if i == #list then b.bar:SetVertexColor(r, g, bl, 1) else b.bar:SetVertexColor(r, g, bl, 0.4) end
            b.val:ClearAllPoints()
            b.val:SetPoint("BOTTOM", chart, "BOTTOMLEFT", x + bw / 2, bottom + bh + 5)
            b.val:SetText(wk.s >= 3600 and tostring(math.floor(wk.s / 3600 + 0.5)) or (wk.s > 0 and "<1" or ""))
            b.label:ClearAllPoints()
            b.label:SetPoint("TOP", chart, "BOTTOMLEFT", x + bw / 2, bottom - 6)
            b.label:SetText(wk.label)
        end
    end

    -- the sheet below (only the section cards)
    local lifeView = Life.BuildSheet(lifeTab)
    lifeView.bare = true
    page.lifeView = lifeView

    -- right: your characters with their time played
    local chars = UI.Card(lifeTab, 3)
    chars:SetWidth(CHAR_W)
    chars.cap = UI.Text(chars, 10, "textDim", "LEFT", nil, true)
    chars.cap:SetPoint("TOPLEFT", 14, -14)
    chars.cap:SetText(ns.Upper(L.LIFE_YOUR_CHARS))
    chars.foot = UI.Text(chars, 10.5, "textDim", "LEFT")
    chars.foot:SetPoint("BOTTOMLEFT", 14, 12); chars.foot:SetPoint("BOTTOMRIGHT", -14, 12)
    chars.foot:SetWordWrap(true); chars.foot:SetJustifyV("BOTTOM"); chars.foot:SetHeight(28)
    chars.foot:SetText(L.LIFE_CHARS_FOOT)
    chars.rows = {}
    local function charRow(i)
        local r = chars.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, chars)
        r:SetHeight(34)
        r.name = UI.Text(r, 12, "text", "LEFT", nil, true)
        r.name:SetPoint("TOPLEFT", 0, 0)
        r.time = UI.Text(r, 11, "textDim", "RIGHT")
        r.time:SetPoint("TOPRIGHT", 0, 0)
        r.meter = UI.Meter(r, 4, "accent")
        r.meter:SetPoint("TOPLEFT", 0, -19); r.meter:SetPoint("TOPRIGHT", 0, -19)
        chars.rows[i] = r
        return r
    end

    -- Characters: every character of yours as a table
    local charList = UI.List(lifeTab, {
        sortKey = "played", sortDesc = true,
        columns = {
            { key = "name", title = L.COL_NAME, flex = true, text = function(r) return ns.ColorName(ns.Names.Display(r.n or r.key), r.c) end,
              sort = function(r) return r.key end },
            { key = "level", title = L.COL_LEVEL, width = 50, align = "CENTER", text = function(r) return tostring(r.l or "") end,
              sort = function(r) return r.l or 0 end, defaultDesc = true },
            { key = "played", title = L.LIFE_KPI_PLAYED, width = 100, align = "RIGHT", text = function(r) return r.played and Life.Played(r.played) or Theme.HexColor("muted", "–") end,
              sort = function(r) return r.played or 0 end, defaultDesc = true },
            { key = "kills", title = Life.BY_KEY.kills.label, width = 100, align = "RIGHT",
              text = function(r) return r.sheet and Life.Format("kills", Life.Value(r.sheet, "kills")) or "" end,
              sort = function(r) return r.sheet and Life.Value(r.sheet, "kills") or 0 end, defaultDesc = true },
            { key = "quests", title = L.STATS_QUESTS, width = 80, align = "RIGHT",
              text = function(r) return r.sheet and Life.Format("quests", Life.Value(r.sheet, "quests")) or "" end,
              sort = function(r) return r.sheet and Life.Value(r.sheet, "quests") or 0 end, defaultDesc = true },
            { key = "deaths", title = L.STATS_DEATHS, width = 70, align = "RIGHT",
              text = function(r) return r.sheet and Life.Format("deaths", Life.Value(r.sheet, "deaths")) or "" end,
              sort = function(r) return r.sheet and Life.Value(r.sheet, "deaths") or 0 end, defaultDesc = true },
            { key = "gold", title = Life.BY_KEY.peakGold.label, width = 110, align = "RIGHT",
              text = function(r) return r.sheet and Life.Format("peakGold", Life.Value(r.sheet, "peakGold")) or "" end,
              sort = function(r) return r.sheet and Life.Value(r.sheet, "peakGold") or 0 end, defaultDesc = true },
            { key = "t", title = L.COL_LAST_SEEN, width = 90, text = function(r) return Theme.HexColor("muted", ns.Ago(r.t)) end,
              sort = function(r) return r.t or 0 end, defaultDesc = true },
        },
        onClick = function(row) ns.LifeWindow.Show(row.key) end,
    })
    charList:SetEmptyText(L.LIFE_NO_CHARS)

    local function sum(list, key)
        local n, any = 0, false
        for _, c in ipairs(list) do
            local v = c.sheet and Life.Value(c.sheet, key)
            if type(v) == "number" then n = n + v; any = true end
        end
        return any and n or nil
    end
    local function paintKpis(list)
        local played, withTime = 0, 0
        for _, c in ipairs(list) do if c.played then played = played + c.played; withTime = withTime + 1 end end
        local mine = Life.Sheet(ns.Names.Me())
        for _, c in ipairs(kpis) do
            local v, sub
            if c.key == "played" then
                v = withTime > 0 and Life.Played(played, true) or "–"
                local wk = Life.ThisWeek()
                sub = wk >= 60 and Theme.HexColor("good", L.LIFE_KPI_WEEK:format(Life.Played(wk, true))) or L.LIFE_KPI_PLAYED_SUB:format(#list)
            elseif c.key == "gold" then
                local g = sum(list, "acquired")
                v = g and (BreakUpLargeNumbers and BreakUpLargeNumbers(math.floor(g / 10000)) or tostring(math.floor(g / 10000))) .. "|cffffd100g|r" or "–"
                sub = L.LIFE_KPI_GOLD_SUB
            elseif c.key == "bosses" then
                if mine then
                    local n, total = Life.BossesKilled(mine)
                    v, sub = ("%d / %d"):format(n, total), L.LIFE_KPI_BOSSES_SUB
                else v, sub = "–", "" end
            elseif c.key == "deaths" then
                local d, f = sum(list, "deaths"), sum(list, "falling")
                v = d and Life.Compact("deaths", d, true) or "–"
                sub = f and L.LIFE_KPI_FALLING:format(f) or ""
            else
                local q = sum(list, "quests")
                v = q and Life.Compact("quests", q, true) or "–"
                sub = L.LIFE_KPI_ALL_CHARS
            end
            c.value:SetText(v)
            c.sub:SetText(sub)
        end
    end
    local function paintChars(list)
        local most = 0
        for _, c in ipairs(list) do most = math.max(most, c.played or 0) end
        local room = math.max(1, math.floor(((chars:GetHeight() or 300) - 40 - 44) / 40))
        local shown = 0
        for i, c in ipairs(list) do
            if i > room then break end
            shown = i
            local r = charRow(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 14, -36 - (i - 1) * 40)
            r:SetPoint("TOPRIGHT", -14, -36 - (i - 1) * 40)
            r.name:SetText(ns.ColorName(ns.Names.Display(c.n or c.key), c.c))
            r.time:SetText(c.played and Life.Played(c.played) or Theme.HexColor("muted", "–"))
            r.meter:SetValue(most > 0 and (c.played or 0) / most or 0)
            if c.c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.c] then
                local cc = RAID_CLASS_COLORS[c.c]
                r.meter.fill:SetVertexColor(cc.r, cc.g, cc.b)
            end
            r:Show()
        end
        for i = shown + 1, #chars.rows do chars.rows[i]:Hide() end
    end

    local function layoutLife()
        local w = lifeTab:GetWidth() or 900
        local top = 24 + 12
        local overview = part == "overview"
        local kw = (w - 4 * 10) / 5
        for i, c in ipairs(kpis) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", (i - 1) * (kw + 10), -top)
            c:SetSize(kw, KPI_H)
            c:SetShown(overview)
        end
        if overview then top = top + KPI_H + 10 end
        chars:ClearAllPoints()
        chars:SetPoint("TOPRIGHT", 0, -top)
        chars:SetPoint("BOTTOMRIGHT")
        chars:SetShown(overview)
        chart:ClearAllPoints()
        chart:SetShown(overview)
        if overview then
            chart:SetPoint("TOPLEFT", 0, -top)
            chart:SetPoint("TOPRIGHT", chars, "TOPLEFT", -10, 0)
            top = top + 196 + 10
        end
        lifeView:ClearAllPoints()
        lifeView:SetPoint("TOPLEFT", 0, -top)
        if overview then lifeView:SetPoint("BOTTOMRIGHT", chars, "BOTTOMLEFT", -10, 0) else lifeView:SetPoint("BOTTOMRIGHT") end
        lifeView:SetShown(part ~= "chars")
        charList:ClearAllPoints()
        charList:SetPoint("TOPLEFT", 0, -top)
        charList:SetPoint("BOTTOMRIGHT")
        charList:SetShown(part == "chars")
    end
    function lifeTab.Refresh()
        lifeSeg:Refresh()
        layoutLife()
        local list = Life.MyCharacters()
        if part == "chars" then
            charList:SetRows(list)
            return
        end
        if part == "overview" then paintKpis(list); paintChars(list); paintChart() end
        lifeView.part = part
        lifeView:Show_(Life.Sheet(ns.Names.Me()))
    end
    lifeTab:HookScript("OnSizeChanged", function() if lifeTab:IsVisible() then lifeTab.Refresh() end end)
    tabs.life = lifeTab

    ---------------------------------------------------------------------
    -- Guild: everybody's sheet
    ---------------------------------------------------------------------
    local guildTab = CreateFrame("Frame", nil, holder)
    guildTab:SetAllPoints()
    local selected, compare = nil, true
    local guildList = UI.List(guildTab, {
        sortKey = "kills", sortDesc = true,
        columns = {
            { key = "name", title = L.COL_NAME, flex = true,
              text = function(r) return ns.ColorName(ns.Names.Display(r.sheet.n or r.key), r.sheet.c) end, sort = function(r) return r.key end },
            { key = "level", title = L.COL_LEVEL, width = 40, align = "CENTER", text = function(r) return tostring(r.sheet.l or "") end,
              sort = function(r) return r.sheet.l or 0 end, defaultDesc = true },
            { key = "kills", title = Life.BY_KEY.kills.label, width = 100, align = "RIGHT",
              text = function(r) return Life.Format("kills", Life.Value(r.sheet, "kills")) end,
              sort = function(r) return Life.Value(r.sheet, "kills") or 0 end, defaultDesc = true },
            { key = "quests", title = L.STATS_QUESTS, width = 70, align = "RIGHT",
              text = function(r) return Life.Format("quests", Life.Value(r.sheet, "quests")) end,
              sort = function(r) return Life.Value(r.sheet, "quests") or 0 end, defaultDesc = true },
            { key = "deaths", title = L.STATS_DEATHS, width = 60, align = "RIGHT",
              text = function(r) return Life.Format("deaths", Life.Value(r.sheet, "deaths")) end,
              sort = function(r) return Life.Value(r.sheet, "deaths") or 0 end, defaultDesc = true },
            { key = "dungeons", title = L.STATS_DUNGEONS, width = 80, align = "RIGHT",
              text = function(r) return Life.Format("dungeons", Life.Value(r.sheet, "dungeons")) end,
              sort = function(r) return Life.Value(r.sheet, "dungeons") or 0 end, defaultDesc = true },
            { key = "bosses", title = L.LIFE_BOSSES, width = 70, align = "RIGHT", text = function(r) return tostring(r.bosses) end,
              sort = function(r) return r.bosses end, defaultDesc = true },
            { key = "hk", title = Life.BY_KEY.honorKills.label, width = 90, align = "RIGHT",
              text = function(r) return Life.Format("honorKills", Life.Value(r.sheet, "honorKills")) end,
              sort = function(r) return Life.Value(r.sheet, "honorKills") or 0 end, defaultDesc = true },
            { key = "gold", title = Life.BY_KEY.peakGold.label, width = 110, align = "RIGHT",
              text = function(r) return Life.Format("peakGold", Life.Value(r.sheet, "peakGold")) end,
              sort = function(r) return Life.Value(r.sheet, "peakGold") or 0 end, defaultDesc = true },
            { key = "t", title = L.COL_LAST_SEEN, width = 80, text = function(r) return Theme.HexColor("muted", ns.Ago(r.sheet.t)) end,
              sort = function(r) return r.sheet.t or 0 end, defaultDesc = true },
        },
        onClick = function(row) selected = row.key; guildTab.Refresh() end,
    })
    guildList:SetPoint("TOPLEFT", 0, -34)
    guildList:SetPoint("BOTTOMRIGHT")
    guildList:SetEmptyText(L.LIFE_GUILD_EMPTY)
    local guildHint = UI.Text(guildTab, 11, "muted")
    guildHint:SetPoint("TOPLEFT", 2, -8)
    guildHint:SetText(L.LIFE_GUILD_HINT)
    local detail = CreateFrame("Frame", nil, guildTab)
    detail:SetAllPoints()
    local back = UI.Button(detail, L.LIFE_BACK, 110, 24, function() selected = nil; guildTab.Refresh() end, "chevron-right")
    back:SetPoint("TOPLEFT")
    local cmpCheck = UI.Check(detail, L.LIFE_COMPARE, function() return compare end, function(v) compare = v; guildTab.Refresh() end)
    cmpCheck:SetPoint("LEFT", back, "RIGHT", 14, 0)
    local inWindow = UI.Button(detail, L.LIFE_OPEN_WINDOW, 150, 24, function() if selected then ns.LifeWindow.Show(selected) end end, "book-open")
    inWindow:SetPoint("TOPRIGHT", 0, 0)
    local otherView = Life.BuildSheet(detail)
    otherView:SetPoint("TOPLEFT", 0, -34)
    otherView:SetPoint("BOTTOMRIGHT")
    function guildTab.Refresh()
        local sheet = selected and Life.Sheet(selected)
        detail:SetShown(sheet ~= nil)
        guildList:SetShown(sheet == nil)
        guildHint:SetShown(sheet == nil)
        if sheet then
            cmpCheck:Refresh()
            local mine = Life.Sheet(ns.Names.Me())
            otherView:Show_(sheet, compare and mine ~= sheet and mine or nil)
        else
            guildList:SetRows(Life.GuildRows())
        end
    end
    tabs.guild = guildTab

    ---------------------------------------------------------------------
    -- Addon statistics (recorded by this addon)
    ---------------------------------------------------------------------
    local content = CreateFrame("Frame", nil, holder)
    content:SetAllPoints()
    tabs.addon = content

    local bar = UI.SubTabs(root, { { key = "life", title = L.LIFE_TAB_MINE }, { key = "guild", title = L.LIFE_TAB_GUILD },
        { key = "addon", title = L.LIFE_TAB_ADDON } }, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        if key == "addon" then content.Refresh() else tabs[key].Refresh() end
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", root, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), 0)
    Life.ShowGuildMember = function(key) selected = key; bar:Select("guild") end

    local seg = UI.Segmented(content, 260, { { value = "char", text = L.STATS_THIS_CHAR }, { value = "all", text = L.STATS_ALL_CHARS } },
        function() return which end, function(v) which = v; content.Refresh() end)
    seg:SetPoint("TOPLEFT")

    local tiles = {}
    local TILES = {
        { "dungeons", "STATS_DUNGEONS", "book-open" }, { "raids", "STATS_RAIDS", "crown" }, { "kills", "STATS_KILLS", "swords" },
        { "wipes", "STATS_WIPES", "x" }, { "epicsSeen", "STATS_EPICS_SEEN", "gem" }, { "epicsLooted", "STATS_EPICS_LOOTED", "sparkles" },
        { "deaths", "STATS_DEATHS", "minus" }, { "quests", "STATS_QUESTS", "scroll-text" },
    }
    for i, def in ipairs(TILES) do
        local t = UI.StatTile(content, def[3], L[def[2]])
        t.key = def[1]
        tiles[i] = t
    end
    local gold = UI.Text(content, 12, "textDim")
    local function layout()
        local w = content:GetWidth() or 900
        local tw = (w - 3 * 10) / 4
        for i, t in ipairs(tiles) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", ((i - 1) % 4) * (tw + 10), -36 - math.floor((i - 1) / 4) * 82)
            t:SetSize(tw, 72)
        end
    end
    content:HookScript("OnSizeChanged", layout)
    gold:SetPoint("TOPLEFT", 2, -206)

    local bosses = UI.List(content, {
        sortKey = "k", sortDesc = true,
        columns = {
            { key = "name", title = L.STATS_BOSS, flex = true, text = function(r) return r.name end },
            { key = "where", title = L.STATS_WHERE, width = 150, text = function(r) return Theme.HexColor("muted", r.where or "") end },
            { key = "k", title = L.STATS_KILLS, width = 70, align = "CENTER", text = function(r) return Theme.HexColor("good", r.k) end,
              sort = function(r) return r.k end, defaultDesc = true },
            { key = "w", title = L.STATS_WIPES, width = 70, align = "CENTER", text = function(r) return Theme.HexColor("bad", r.w) end,
              sort = function(r) return r.w end, defaultDesc = true },
        },
    })
    local instances = UI.List(content, {
        sortKey = "runs", sortDesc = true,
        columns = {
            { key = "name", title = L.STATS_INSTANCE, flex = true, text = function(r) return r.name end },
            { key = "kind", title = "", width = 60, text = function(r) return Theme.HexColor("muted", r.kind == "raid" and "Raid" or L.STATS_DUNGEON) end },
            { key = "runs", title = L.STATS_RUNS, width = 60, align = "CENTER", text = function(r) return tostring(r.runs) end,
              sort = function(r) return r.runs end, defaultDesc = true },
            { key = "last", title = L.COL_LAST_SEEN, width = 90, text = function(r) return Theme.HexColor("muted", ns.Ago(r.last)) end,
              sort = function(r) return -(r.last or 0) end },
        },
    })
    instances:SetPoint("TOPLEFT", 0, -232)
    instances:SetPoint("BOTTOMLEFT")
    bosses:SetPoint("TOPLEFT", instances, "TOPRIGHT", 14, 0)
    bosses:SetPoint("BOTTOMRIGHT")
    instances:SetEmptyText(L.STATS_EMPTY)
    bosses:SetEmptyText(L.STATS_EMPTY)

    function content.Refresh()
        seg:Refresh()
        layout()
        instances:SetWidth(math.max(300, ((content:GetWidth() or 900) - 14) * 0.45))
        local s = Stats.Collect(which)
        for _, t in ipairs(tiles) do t.value:SetText(tostring(s[t.key] or 0)) end
        gold:SetText(L.STATS_GOLD:format(ns.Professions.Money(s.goldIn), ns.Professions.Money(s.goldOut), s.legendary))
        local b, i = {}, {}
        for _, v in pairs(s.bosses) do v.key = v.name; b[#b + 1] = v end
        for _, v in pairs(s.instances) do v.key = v.name; i[#i + 1] = v end
        bosses:SetRows(b)
        instances:SetRows(i)
    end
    bar:Select("life")
    -- header search: lines of the life sheet, members (guild tab), bosses and instances
    page.searchHint = L.STATS_SEARCH
    -- every tab is searched; the tab with hits opens
    lifeTab.SearchHits = function(q) lifeView.query = q; lifeTab.Refresh(); return lifeView.hits or 0 end
    lifeTab.SearchApply = function() lifeTab.Refresh() end
    guildTab.SearchHits = function(q)
        otherView.query = q
        if selected then guildTab.Refresh(); return otherView.hits or 0 end
        guildList:SetRows(Life.GuildRows())
        return guildList:SearchHits(q)
    end
    guildTab.SearchApply = function(q) guildTab.Refresh(); if not selected then guildList:ShowFirstHit(q) end end
    content.SearchHits = function(q) content.Refresh(); return bosses:SearchHits(q) + instances:SearchHits(q) end
    content.SearchApply = function(q) content.Refresh(); bosses:ShowFirstHit(q); instances:ShowFirstHit(q) end
    page.Search = function(text)
        page.query = text
        lifeView.query, otherView.query = text, text
        return UI.TabSearch(bar, tabs, text)
    end
    page.OnShow = function()
        if bar.current == "addon" then content.Refresh() else tabs[bar.current].Refresh() end
    end
end, { section = "me", icon = "badge-check", module = "stats" })
