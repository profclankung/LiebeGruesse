-- Roster page: guild members with item level, spec, professions and gear
local _, ns = ...
local UI, Theme, L, Names, Items = ns.UI, ns.Theme, ns.L, ns.Names, ns.Items
local Roster = ns.NewModule("roster")
ns.Roster = Roster

local state = { search = "", online = false, mains = false, missing = false, selected = nil,
    filter = { mine = false, max = false, classes = {}, ranks = {}, profs = {} } }
Roster.state = state
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local NOT_READY = "Interface\\RaidFrame\\ReadyCheck-NotReady"

local SHORT = {}  -- profession short names
-- common abbreviations, the same in every client language
local ABBR = { alchemy = "Alch", blacksmithing = "BS", enchanting = "Ench", engineering = "Engi", jewelcrafting = "JC",
    leatherworking = "LW", tailoring = "T", inscription = "Insc", mining = "M", herbalism = "H", skinning = "Skin",
    cooking = "Cook", firstaid = "FA", fishing = "Fish" }
local function short(name)
    if SHORT[name] then return SHORT[name] end
    local key = ns.Crafts and ns.Crafts.ProfKey(name)
    SHORT[name] = (key and ABBR[key]) or tostring(name):sub(1, 4)
    return SHORT[name]
end

-- Profile of a member from any guild we have data for (own guild first)
function Roster.MemberAny(key)
    local m = ns.Database.Member(key)
    if m then return m end
    for _, g in pairs(ns.db.guilds or {}) do
        if g.members and g.members[key] then return g.members[key] end
    end
    local p = ns.CoGuild and ns.CoGuild.Presence(key)
    if p then
        local pr = {}
        for entry in (p.pr or ""):gmatch("[^,]+") do
            local n, sk = entry:match("^(.-):(%d*)$")
            if n then pr[#pr + 1] = { n = n, s = tonumber(sk) } end
        end
        return { name = p.name, c = p.class, l = p.level, il = p.il, sp = p.sp, m = p.main, v = p.v, pr = pr }
    end
end

-- own characters: every character of this account, and members who named one of them as main
function Roster.IsMine(key, m)
    if not key then return false end
    if Names.Same(key, Names.Me()) or (ns.db and ns.db.chars and ns.db.chars[key]) then return true end
    local main = ns.Account and ns.Account.Main()
    m = m or ns.Database.Member(key)
    return main ~= nil and m ~= nil and m.m ~= nil and Names.Same(m.m, main)
end

-- the extra filters of the "Filter" menu
local function filterCount()
    local f, n = state.filter, 0
    if f.mine then n = n + 1 end
    if f.max then n = n + 1 end
    for _, t in ipairs({ f.classes, f.ranks, f.profs }) do if next(t) then n = n + 1 end end
    return n
end
Roster.FilterCount = filterCount

local function passFilter(row)
    local f = state.filter
    if f.mine and not Roster.IsMine(row.key, row.m) then return false end
    if f.max and (row.level or 0) < 60 then return false end
    if next(f.classes) and not f.classes[row.class or ""] then return false end
    if next(f.ranks) and not f.ranks[row.rank or ""] then return false end
    if next(f.profs) then
        local any = false
        for _, p in ipairs(row.profs or {}) do
            local pk = ns.Crafts and ns.Crafts.ProfKey(p.n) or p.n
            if f.profs[pk] then any = true end
        end
        if not any then return false end
    end
    return true
end

local function keepRow(row, search, hay)
    if not passFilter(row) then return false end
    if state.missing and not (row.enchants and #row.enchants.missing > 0) then return false end
    if state.online and not row.online then return false end
    if state.mains and row.main and not Names.Same(row.main, row.key) then return false end
    return true
end

-- Rows of another guild (partner guild, or the home guild while on an alt):
-- members with the addon (cached profiles, live presence) and /who results
function Roster.OtherRows(guild)
    local rows, seen = {}, {}
    local search = state.search:lower()
    local lower = guild:lower()
    local now = ns.Now()
    local function add(key, base)
        if seen[key] then return end
        seen[key] = true
        local m = Roster.MemberAny(key) or {}
        local p = ns.CoGuild and ns.CoGuild.Presence(key)
        local gear, ilvl = ns.Inspect.Gear(m)
        local lastSeen = (p and p.t) or base.seen or m.seen
        local row = {
            key = key, m = m, other = guild, name = base.name or m.name or key, class = base.class or m.c,
            level = base.level or m.l, rank = "", rankIndex = 99, online = ns.CoGuild and ns.CoGuild.IsOnline(key) or false,
            ilvl = (p and p.il) or ilvl, gear = gear, spec = ns.SpecName((p and p.sp) or m.sp, base.class or m.c, ns.SpecPoints(m)), main = (p and p.main) or m.m,
            version = (p and p.v) or m.v, offline = lastSeen and math.floor((now - lastSeen) / 3600) or nil, zone = (p and p.zone) or base.zone,
        }
        row.profs = {}
        for _, pr in ipairs(m.pr or {}) do row.profs[#row.profs + 1] = pr end
        row.enchants = gear and Items.EnchantStatus(gear, row.class) or nil
        if keepRow(row, search, { key, (row.zone or ""):lower(), (row.spec or ""):lower() }) then rows[#rows + 1] = row end
    end
    -- /who results and channel presence
    for key, e in pairs(ns.CoGuild and ns.CoGuild.Store() or {}) do
        if type(e.guild) == "string" and e.guild:lower() == lower then add(key, e) end
    end
    -- profiles cached while playing a character in that guild
    local g = ns.db.guilds and ns.db.guilds[lower]
    for key, m in pairs(g and g.members or {}) do
        add(key, { name = m.name, class = m.c, level = m.l, seen = m.seen })
    end
    return rows
end

-- Builds one row per guild roster member, merged with synced data
function Roster.Rows()
    if state.view and state.view ~= "own" then return Roster.OtherRows(state.view) end
    local rows = {}
    -- twinks per main (members that name a main)
    local twinks = {}
    for key in pairs(ns.Guild.members) do
        local m = ns.Database.Member(key)
        if m and m.m and not Names.Same(m.m, key) then
            local mk = Names.Key and Names.Key(m.m) or m.m
            twinks[mk] = (twinks[mk] or 0) + 1
        end
    end
    local search = state.search:lower()
    for key, g in pairs(ns.Guild.members) do
        local m = ns.Database.Member(key) or {}
        local gear, ilvl = ns.Inspect.Gear(m)
        local row = {
            key = key, g = g, m = m, name = g.name, class = g.class or m.c, level = g.level or m.l,
            rank = g.rank, rankIndex = g.rankIndex, online = g.online, ilvl = ilvl, gear = gear,
            spec = ns.SpecName(m.sp or (m.insp and m.insp.sp), g.class or m.c, ns.SpecPoints(m)), main = m.m, version = m.v, offline = g.offlineHours,
            zone = g.zone,
        }
        for mk, n in pairs(twinks) do if Names.Same(mk, key) then row.twinks = n end end
        local profs = {}
        for _, p in ipairs(m.pr or {}) do profs[#profs + 1] = p end
        row.profs = profs
        row.enchants = gear and Items.EnchantStatus(gear, row.class) or nil
        local keep = passFilter(row)
        if state.missing and not (row.enchants and #row.enchants.missing > 0) then keep = false end
        if state.online and not g.online then keep = false end
        if state.mains and m.m and not Names.Same(m.m, key) then keep = false end
        if keep then rows[#rows + 1] = row end
    end
    return rows
end

local function profText(row)
    local parts = {}
    for _, p in ipairs(row.profs) do
        parts[#parts + 1] = ("%s %s"):format(short(p.n), p.s or "?")
    end
    return table.concat(parts, " · ")
end

local function lastSeen(row)
    if row.online then return UI.Glyph("dot", "good", 10) .. " " .. Theme.HexColor("good", L.ONLINE) end
    local h = row.offline
    if not h then return Theme.HexColor("muted", "–") end
    if h < 1 then return Theme.HexColor("muted", L.LESS_HOUR) end
    if h < 48 then return Theme.HexColor("muted", L.HOURS_AGO:format(h)) end
    return Theme.HexColor("muted", L.DAYS_AGO:format(math.floor(h / 24)))
end

-- main professions of a row (no cooking, first aid, fishing), English names, highest skill first
local SECONDARY_PROFS = { cooking = true, firstaid = true, fishing = true }
function Roster.MainProfs(row)
    local out = {}
    for _, p in ipairs(row.profs or {}) do
        local pk = ns.Crafts and ns.Crafts.ProfKey(p.n)
        local info = pk and ns.Crafts.ProfInfo(pk)
        if info and not SECONDARY_PROFS[pk] then
            out[#out + 1] = { key = pk, icon = info.icon, name = ns.Crafts.ProfName(pk), s = p.s, order = info.order }
        end
    end
    table.sort(out, function(a, b)
        if (tonumber(a.s) or 0) ~= (tonumber(b.s) or 0) then return (tonumber(a.s) or 0) > (tonumber(b.s) or 0) end
        return a.order < b.order
    end)
    return out
end

-- row tooltip: who it is, which data is known (source and age), where they are
function Roster.RowTooltip(frame, row)
    local m, g = row.m or {}, row.g or {}
    ns.TipOwner(frame, "ANCHOR_RIGHT")
    local icon = ns.SpecIcon(row.class, ns.SpecPoints(m))
    local iconText = icon and ("|T%s:22:22:0:0:64:64:5:59:5:59|t "):format(icon) or ""
    local ilvl = row.ilvl and Theme.HexColor("gold", L.ARM_ILVL:format(("%.1f"):format(row.ilvl))) or ""
    GameTooltip:AddDoubleLine(iconText .. ns.ColorName(row.name or row.key, row.class), ilvl)
    local class = row.class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[row.class] or row.class) or nil
    local who = {}
    if row.level then who[#who + 1] = L.LEVEL .. " " .. row.level end
    if class then who[#who + 1] = ("|c%s%s|r"):format(ns.ClassHex(row.class), class) end
    if row.spec then who[#who + 1] = Theme.HexColor("text", row.spec) end
    if #who > 0 then GameTooltip:AddLine(Theme.HexColor("textDim", table.concat(who, Theme.HexColor("muted", " · ")))) end
    if row.rank and row.rank ~= "" then GameTooltip:AddLine(Theme.HexColor("muted", row.rank)) end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Theme.HexColor("muted", ns.Upper(L.COL_DATA)))
    local function data(glyph, label, value, source, t)
        local left = UI.Glyph(glyph, value and "textDim" or "borderDim", 12) .. " " .. Theme.HexColor("textDim", label .. ": ")
            .. (value and Theme.HexColor("text", value) or Theme.HexColor("muted", L.UNKNOWN))
            .. (source and Theme.HexColor("muted", " · " .. source) or "")
        GameTooltip:AddDoubleLine(left, t and Theme.HexColor("muted", ns.Ago(t)) or "")
    end
    local gear, _, source, gearT = ns.Inspect.Gear(m)
    data("shield", L.GEAR, gear and L.ROSTER_TIP_COMPLETE or nil,
        gear and (source == "inspect" and L.ARM_FROM_INSPECT or L.ARM_FROM_ADDON) or nil, gear and gearT or nil)
    local insp = m.insp or {}
    if tostring(m.tp or ""):find("[1-9]") then data("sparkles", L.ARM_TALENTS, tostring(m.tp), L.ARM_FROM_ADDON, m.t)
    elseif insp.tp then data("sparkles", L.ARM_TALENTS, tostring(insp.tp), L.ARM_FROM_INSPECT, insp.t)
    else data("sparkles", L.ARM_TALENTS) end
    local mains = Roster.MainProfs(row)
    if #mains > 0 then
        -- main professions only (icon, name, skill) – cooking, first aid and fishing stay in the column tip
        local names = {}
        for _, p in ipairs(mains) do
            names[#names + 1] = ("|T%s:12:12:0:0:64:64:5:59:5:59|t %s %s"):format(p.icon, p.name, Theme.HexColor("textDim", p.s or "?"))
        end
        data("hammer", L.COL_PROFESSIONS, table.concat(names, "  "), nil, m.t)
    else
        data("hammer", L.COL_PROFESSIONS)
    end
    if row.online then
        local zone = g.zone or row.zone
        GameTooltip:AddLine(UI.Glyph("dot", "good", 10) .. " " .. Theme.HexColor("good",
            zone and zone ~= "" and L.ROSTER_TIP_ZONE:format(zone) or L.ONLINE))
    elseif row.offline then
        GameTooltip:AddLine(UI.Glyph("ring", "muted", 10) .. " " .. Theme.HexColor("muted", (L.OFFLINE:gsub("^%l", string.upper)) .. " · ") .. lastSeen(row))
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Theme.HexColor("muted", L.ROSTER_ROW_TIP))
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
local list, countText, summary

local function refresh()
    if not list then return end
    if Roster.UpdateFilterButton then Roster.UpdateFilterButton() end
    list:SetRows(Roster.Rows())
    local online, total = 0, 0
    for _, g in pairs(ns.Guild.members) do total = total + 1; if g.online then online = online + 1 end end
    local ilvlSum, ilvlN, addon, missing = 0, 0, 0, 0
    for _, row in ipairs(list.rows) do
        if row.ilvl and (row.level or 0) >= 60 then ilvlSum, ilvlN = ilvlSum + row.ilvl, ilvlN + 1 end
        if row.version then addon = addon + 1 end
        if row.enchants and #row.enchants.missing > 0 then missing = missing + 1 end
    end
    if Roster.UpdateSegment then
        if state.view and state.view ~= "own" then
            local on = 0
            for _, row in ipairs(list.rows) do if row.online then on = on + 1 end end
            Roster.UpdateSegment(on, state.online and on or #list.rows)
        else
            Roster.UpdateSegment(online, total)
        end
    end
    if state.view and state.view ~= "own" then
        local on = 0
        for _, row in ipairs(list.rows) do if row.online then on = on + 1 end end
        countText:SetText(L.ROSTER_OTHER_SUMMARY:format(state.view, on, #list.rows))
        summary:Set({ { "users", "good", on .. " / " .. #list.rows, L.ROSTER_S_ONLINE } }, countText:GetText())
    else
        countText:SetText(L.ROSTER_SUMMARY:format(online, total, ilvlN > 0 and ("%.1f"):format(ilvlSum / ilvlN) or "–", addon, missing))
        summary:Set({
            { "users", "good", online .. " / " .. total, L.ROSTER_S_ONLINE },
            { "shield", "bronze", ilvlN > 0 and ("%.1f"):format(ilvlSum / ilvlN) or "–", L.ROSTER_S_ILVL },
            { "link", "lapis", tostring(addon), L.ROSTER_S_ADDON },
            { "x", missing > 0 and "warn" or "muted", tostring(missing), L.ROSTER_S_MISSING, missing > 0 and "warn" or "text" },
        })
    end
    if ns.Armory and ns.Armory.IsOpen() then ns.Armory.Fill() end
    if Roster.FillPanel then Roster.FillPanel() end
end
Roster.Refresh = refresh

-- the "Filter" menu (checked entries, sub menus per class, rank, profession)
local function rosterToggle(t, k) return function() t[k] = (not t[k]) or nil; UI.CloseContextMenu(); refresh() end end
-- the class chip: one entry per class
function Roster.ClassMenu()
    local f = state.filter
    local entries = { { title = L.ROSTER_F_CLASS } }
    for _, cls in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        local r, g, b = ns.ClassColor(cls)
        entries[#entries + 1] = { text = ns.Hex(r, g, b, ns.ClassName(cls)), checked = f.classes[cls] == true, func = rosterToggle(f.classes, cls) }
    end
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { text = L.ROSTER_ALL_CLASSES, disabled = not next(f.classes), func = function() f.classes = {}; UI.CloseContextMenu(); refresh() end }
    UI.ContextMenu(entries)
end
-- the rank chip: the guild ranks in order
function Roster.RankMenu()
    local f = state.filter
    local entries, seen, list = { { title = L.ROSTER_F_RANK } }, {}, {}
    for _, g in pairs(ns.Guild.members) do
        if g.rank and not seen[g.rank] then seen[g.rank] = true; list[#list + 1] = { g.rankIndex or 99, g.rank } end
    end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    for _, r in ipairs(list) do entries[#entries + 1] = { text = r[2], checked = f.ranks[r[2]] == true, func = rosterToggle(f.ranks, r[2]) } end
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { text = L.ROSTER_ALL_RANKS, disabled = not next(f.ranks), func = function() f.ranks = {}; UI.CloseContextMenu(); refresh() end }
    UI.ContextMenu(entries)
end
function Roster.FilterMenu()
    local f = state.filter
    local function toggle(t, k) return function() t[k] = (not t[k]) or nil; UI.CloseContextMenu(); refresh() end end
    local classes, ranks, profs, seenRank, seenProf = {}, {}, {}, {}, {}
    for _, cls in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        local r, g, b = ns.ClassColor(cls)
        classes[#classes + 1] = { text = ns.Hex(r, g, b, ns.ClassName(cls)), checked = f.classes[cls] == true, func = toggle(f.classes, cls) }
    end
    local rankList = {}
    for _, g in pairs(ns.Guild.members) do
        if g.rank and not seenRank[g.rank] then seenRank[g.rank] = true; rankList[#rankList + 1] = { g.rankIndex or 99, g.rank } end
    end
    table.sort(rankList, function(a, b) return a[1] < b[1] end)
    for _, r in ipairs(rankList) do ranks[#ranks + 1] = { text = r[2], checked = f.ranks[r[2]] == true, func = toggle(f.ranks, r[2]) } end
    local profList = {}
    for key in pairs(ns.Guild.members) do
        local m = ns.Database.Member(key)
        for _, p in ipairs(m and m.pr or {}) do
            local pk = ns.Crafts and ns.Crafts.ProfKey(p.n) or p.n
            if pk and not seenProf[pk] then
                seenProf[pk] = true
                local info = ns.Crafts and ns.Crafts.ProfInfo and ns.Crafts.ProfInfo(pk)
                profList[#profList + 1] = { pk, info and info.names and info.names[1] or p.n }
            end
        end
    end
    table.sort(profList, function(a, b) return tostring(a[2]) < tostring(b[2]) end)
    for _, p in ipairs(profList) do profs[#profs + 1] = { text = p[2], checked = f.profs[p[1]] == true, func = toggle(f.profs, p[1]) } end
    local entries = {
        { title = L.ROSTER_MORE },
        { text = L.ROSTER_F_MINE, checked = f.mine, func = function() f.mine = not f.mine; UI.CloseContextMenu(); refresh() end },
        { divider = true },
        { text = L.ROSTER_F_PROF .. (next(f.profs) and " •" or ""), submenu = #profs > 0 and profs or { { text = L.ROSTER_F_NONE, disabled = true } } },
        { divider = true },
        { text = L.ROSTER_F_RESET, disabled = filterCount() == 0, func = function()
            state.filter = { mine = false, max = false, classes = {}, ranks = {}, profs = {} }
            UI.CloseContextMenu()
            refresh()
        end },
    }
    UI.ContextMenu(entries)
end

UI.AddPage("roster", L.PAGE_ROSTER, 10, function(root, page)
    -- tabs (design 2.0): Members, Twinks, Ranks and the settings (enchant check)
    local content, tabs = UI.PageWithSettings(root, page, L.ROSTER_TAB_MEMBERS, function(form)
        local e = form:Section(L.SET_ENCHANTS, { grid = true, wide = true })
        e:Note(L.SET_ENCHANTS_HINT)
        local n = 0
        for _, slot in ipairs(ns.Items.SLOTS) do
            if not slot.key:match("^FINGER") and not slot.key:match("^TRINKET") then
                n = n + 1
                e:Toggle(L["SLOT_" .. slot.key], function() return ns.Database.Settings().enchantSlots[slot.id] end,
                    function(v) ns.Database.Settings().enchantSlots[slot.id] = v or nil; ns.Fire("LG_PROFILE") end,
                    { col = (n % 2 == 1) and 1 or 2 })
            end
        end
    end, { { "twinks", L.ROSTER_TAB_TWINKS }, { "ranks", L.ROSTER_TAB_RANKS } })

    ---------------------------------------------------------------------
    -- filter row: a segment "Online n | All n", then chips
    ---------------------------------------------------------------------
    local seg = UI.Segmented(content, 116, { { value = true, text = L.ROSTER_SEG_ONLINE:format(0) }, { value = false, text = L.ROSTER_SEG_ALL:format(0) } },
        function() return state.online and true or false end, function(v) state.online = v; refresh() end)
    seg:SetPoint("TOPLEFT", 0, -1)
    function Roster.UpdateSegment(on, all)
        seg.buttons[1].text:SetText(L.ROSTER_SEG_ONLINE:format(on))
        seg.buttons[2].text:SetText(L.ROSTER_SEG_ALL:format(all))
    end
    -- chip (mockup .chip): no fill, a #3d3a39 edge; on = faint accent fill, accent edge
    local chips = {}
    local function chip(text, icon, onClick, isOn)
        local c = CreateFrame("Button", nil, content, "BackdropTemplate")
        UI.Round(c, 3)
        c:SetHeight(20)
        c.label = UI.Text(c, 10, "text", "LEFT", nil, true)
        c.label:SetPoint("LEFT", 8, 0)
        if icon then
            c.icon = UI.Icon(c, icon, 10, "textDim")
            c.icon:SetPoint("LEFT", c.label, "RIGHT", 5, 0)
        end
        function c:SetText(t)
            self.label:SetText(t)
            self:SetWidth(math.floor((self.label:GetStringWidth() or 40) + 16 + (self.icon and 15 or 0) + 0.5))
        end
        function c:Paint()
            local on = isOn and isOn()
            local r, g, b = Theme.Color("accent")
            if on then
                self:SetBackdropColor(r, g, b, 0.16); self:SetBackdropBorderColor(r, g, b, 1)
                self.label:SetTextColor(1, 1, 1)
            else
                self:SetBackdropColor(0, 0, 0, 0)
                if self.hot then self:SetBackdropBorderColor(0.42, 0.40, 0.39, 1) else self:SetBackdropBorderColor(0.239, 0.227, 0.224, 1) end
                self.label:SetTextColor(0.816, 0.800, 0.788)
            end
        end
        c:SetScript("OnClick", function(self) GameTooltip:Hide(); onClick(self); self:Paint() end)
        c:SetScript("OnEnter", function(self) self.hot = true; self:Paint(); if self.tip then UI.Tooltip(self, self.label:GetText(), self.tip) end end)
        c:SetScript("OnLeave", function(self) self.hot = nil; self:Paint(); GameTooltip:Hide() end)
        Theme.OnApply(function() c:Paint() end)
        c:SetText(text)
        c:Paint()
        chips[#chips + 1] = c
        return c
    end
    local f = function() return state.filter end
    local classChip = chip(L.ROSTER_ALL_CLASSES, "chevron-down", function() Roster.ClassMenu() end, function() return next(f().classes) ~= nil end)
    classChip:SetPoint("LEFT", seg, "RIGHT", 10, 0)
    local rankChip = chip(L.ROSTER_ALL_RANKS, "chevron-down", function() Roster.RankMenu() end, function() return next(f().ranks) ~= nil end)
    rankChip:SetPoint("LEFT", classChip, "RIGHT", 6, 0)
    local maxChip = chip(L.ROSTER_LEVEL_MAX, nil, function() f().max = not f().max; refresh() end, function() return f().max end)
    maxChip:SetPoint("LEFT", rankChip, "RIGHT", 6, 0)
    local mains = chip(L.ONLY_MAINS, nil, function() state.mains = not state.mains; refresh() end, function() return state.mains end)
    mains:SetPoint("LEFT", maxChip, "RIGHT", 6, 0)
    local missing = chip(L.ONLY_MISSING_ENCHANTS, nil, function() state.missing = not state.missing; refresh() end, function() return state.missing end)
    missing:SetPoint("LEFT", mains, "RIGHT", 6, 0)
    local moreChip = chip(L.ROSTER_MORE, "chevron-down", function() Roster.FilterMenu() end, function() return f().mine or next(f().profs) ~= nil end)
    moreChip:SetPoint("LEFT", missing, "RIGHT", 6, 0)
    moreChip.tip = { L.ROSTER_MORE_TIP }
    -- chip labels name what is picked ("Warrior", "Officer +1")
    local function pickedLabel(t, all, name)
        local keys = {}
        for k in pairs(t) do keys[#keys + 1] = k end
        if #keys == 0 then return all end
        table.sort(keys)
        return name(keys[1]) .. (#keys > 1 and (" +" .. (#keys - 1)) or "")
    end
    Roster.UpdateFilterButton = function()
        classChip:SetText(pickedLabel(f().classes, L.ROSTER_ALL_CLASSES, function(k) return ns.ClassName(k) end))
        rankChip:SetText(pickedLabel(f().ranks, L.ROSTER_ALL_RANKS, function(k) return k end))
        for _, c in ipairs(chips) do c:Paint() end
        seg:Refresh()
    end

    ---------------------------------------------------------------------
    -- summary strip: icon, big number, label per item
    ---------------------------------------------------------------------
    countText = UI.Text(content, 12, "textDim", "LEFT")
    countText:Hide()
    summary = CreateFrame("Frame", nil, content, "BackdropTemplate")
    UI.Round(summary, 3)
    UI.Skin(summary, "panel", "borderDim")
    summary:SetPoint("TOPLEFT", 0, -32)
    summary:SetPoint("TOPRIGHT", 0, -32)
    summary:SetHeight(30)
    summary.items = {}
    function summary:Set(items, tip)
        for i, it in ipairs(items) do
            local e = self.items[i]
            if not e then
                e = {}
                e.icon = UI.Icon(self, it[1], 13, it[2])
                e.num = UI.Text(self, 16, "text")
                e.label = UI.Text(self, 12, "muted")
                e.num:SetPoint("LEFT", e.icon, "RIGHT", 6, 0)
                e.label:SetPoint("LEFT", e.num, "RIGHT", 5, 0)
                if i == 1 then e.icon:SetPoint("LEFT", 12, 0)
                else e.icon:SetPoint("LEFT", self.items[i - 1].label, "RIGHT", 24, 0) end
                self.items[i] = e
            end
            Theme.SetIcon(e.icon, it[1])
            e.icon:SetVertexColor(Theme.Color(it[2]))
            e.num:SetText(it[3])
            e.num:SetTextColor(Theme.Color(it[5] or "text"))
            e.label:SetText(it[4])
            e.icon:Show(); e.num:Show(); e.label:Show()
        end
        for i = #items + 1, #self.items do
            local e = self.items[i]
            e.icon:Hide(); e.num:Hide(); e.label:Hide()
        end
        self.tip = tip
        self.count = #items
        self:Fit()
    end
    -- narrow: labels drop out from the right (numbers stay, the tooltip has everything)
    function summary:Fit()
        local room = (self:GetWidth() or 600) - 24
        -- (the guild switch sits at the right end of the strip: its room is not ours)
        local vs = Roster.viewSwitch
        if vs and vs:IsShown() then room = room - (vs:GetWidth() or 0) - 16 end
        local function sw(fs) return fs:IsShown() and ((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0) or 0 end
        local function total()
            local w = 0
            for i = 1, self.count or 0 do
                local e = self.items[i]
                w = w + 13 + 6 + sw(e.num) + (e.label:IsShown() and (5 + sw(e.label)) or 0) + (i > 1 and 24 or 0)
            end
            return w
        end
        for i = 1, self.count or 0 do self.items[i].label:Show() end
        for i = self.count or 0, 1, -1 do
            if total() <= room then break end
            self.items[i].label:Hide()
        end
    end
    summary:HookScript("OnSizeChanged", function(self) self:Fit() end)
    summary:EnableMouse(true)
    summary:SetScript("OnEnter", function(self) UI.Tooltip(self, L.PAGE_ROSTER, { self.tip or countText:GetText() }) end)
    summary:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- which guild: the own one, or the partner/home guild (members with the addon + /who)
    local function views()
        local own = IsInGuild() and ns.Call(GetGuildInfo, "player") or L.PAGE_ROSTER
        local items = { { value = "own", text = own } }
        for _, g in ipairs(ns.CoGuild and ns.CoGuild.Guilds() or {}) do items[#items + 1] = { value = g, text = g } end
        return items
    end
    local viewSwitch = UI.Segmented(content, 220, views(), function() return state.view or "own" end, function(v)
        state.view = v
        state.selected = nil
        refresh()
    end)
    -- the guild switch sits at the right end of the summary strip
    viewSwitch:SetPoint("RIGHT", summary, "RIGHT", -4, 0)
    Roster.viewSwitch = viewSwitch

    ---------------------------------------------------------------------
    -- list (left) and the member's card (right); a click picks, Profile
    -- (or a double click) opens the armory, Back returns
    ---------------------------------------------------------------------
    local PANEL_W, GAP = 256, 11
    local listFrame = CreateFrame("Frame", nil, content)
    listFrame:SetPoint("TOPLEFT", 0, -72)
    listFrame:SetPoint("BOTTOMRIGHT", -(PANEL_W + GAP), 0)
    local panel = CreateFrame("Frame", nil, content, "BackdropTemplate")
    UI.Round(panel, 3)
    UI.Skin(panel, "panel", "borderDim")
    panel:SetPoint("TOPRIGHT", 0, -72)
    panel:SetPoint("BOTTOMRIGHT")
    panel:SetWidth(PANEL_W)
    local topParts = { seg, summary, viewSwitch, panel }
    for _, c in ipairs(chips) do topParts[#topParts + 1] = c end
    local armoryHost = CreateFrame("Frame", nil, content)
    armoryHost:SetAllPoints()
    ns.Armory.Build(armoryHost)
    local function showList(on)
        listFrame:SetShown(on)
        for _, part in ipairs(topParts) do part:SetShown(on) end
        armoryHost:SetShown(not on)
    end
    armoryHost:Hide()

    -- seen: "now", "3 h", "2 d" (mockup)
    local function seenShort(r)
        if r.online then return Theme.HexColor("good", L.ROSTER_NOW) end
        local h = r.offline
        if not h then return Theme.HexColor("muted", "–") end
        if h < 1 then return Theme.HexColor("muted", L.ROSTER_H:format(1)) end
        if h < 48 then return Theme.HexColor("muted", L.ROSTER_H:format(h)) end
        return Theme.HexColor("muted", L.ROSTER_D:format(math.floor(h / 24)))
    end
    Roster.SeenShort = seenShort
    -- professions: icon and skill (main professions, highest first)
    local function profShort(r)
        local parts = {}
        for _, p in ipairs(Roster.MainProfs(r)) do
            parts[#parts + 1] = ("|T%s:16:16:0:0:64:64:5:59:5:59|t %s"):format(p.icon, Theme.HexColor("textDim", p.s or "?"))
        end
        return #parts > 0 and table.concat(parts, "   ") or Theme.HexColor("muted", "–")
    end

    list = UI.List(listFrame, {
        sortKey = "rank",
        rowHeight = 30,
        columns = {
            { key = "name", title = L.COL_NAME, flex = 2.1, minWidth = 160,
              text = function(r)
                  local alt = r.main and not Names.Same(r.main, r.key)
                  local me = Names.Same(r.key, Names.Me())
                  return UI.Glyph("dot", r.online and "good" or "borderDim", 8) .. "  " .. ns.ColorName(r.name, r.class)
                      .. ((r.twinks or 0) > 0 and ("  " .. Theme.HexColor("muted", "+" .. r.twinks)) or "")
                      .. (r.rankIndex == 0 and ("  " .. UI.Glyph("crown", "gold", 11)) or "")
                      .. (alt and Theme.HexColor("muted", " (" .. L.ALT .. ")") or "")
                      .. (me and ("  " .. Theme.HexColor("lapis", L.ROSTER_YOU))
                          or (Roster.IsMine(r.key, r.m) and ("  " .. Theme.HexColor("lapis", L.ROSTER_MINE)) or ""))
              end,
              sort = function(r) return r.key end },
            { key = "level", title = L.COL_LEVEL, flex = 0.5, minWidth = 34,
              text = function(r) return Theme.HexColor("muted", tostring(r.level or "")) end, sort = function(r) return r.level or 0 end, defaultDesc = true },
            { key = "rank", title = L.COL_RANK, flex = 1, minWidth = 70,
              text = function(r) return r.other and Theme.HexColor("muted", "–") or Theme.HexColor("text", r.rank or "") end,
              sort = function(r) return r.rankIndex or 99 end },
            { key = "zone", title = L.COL_ZONE, flex = 1.5, minWidth = 80, optional = 2,
              text = function(r) return Theme.HexColor("muted", r.zone or (r.g and r.g.zone) or "–") end,
              sort = function(r) return r.zone or (r.g and r.g.zone) or "" end },
            { key = "profs", title = L.COL_PROFESSIONS, flex = 1.2, minWidth = 110, optional = 1, text = profShort,
              tip = function(r)
                  if #r.profs == 0 then return end
                  local lines = {}
                  for _, p in ipairs(r.profs) do lines[#lines + 1] = ("%s  %s/%s"):format(p.n, p.s or "?", p.m or "?") end
                  return L.COL_PROFESSIONS, lines
              end },
            { key = "seen", title = L.COL_SEEN, flex = 0.9, minWidth = 50, align = "RIGHT", text = seenShort,
              sort = function(r) return r.online and -1 or (r.offline or 99999) end },
        },
        onClick = function(row, button)
            if button == "RightButton" then
                if ChatFrame_SendTell then ChatFrame_SendTell(row.name) end
                return
            end
            local again = state.selected == row.key and (GetTime() - (Roster.lastClick or 0)) < 0.4
            Roster.lastClick = GetTime()
            state.selected = row.key
            list:Draw()
            Roster.FillPanel()
            if again then Roster.OpenMember(row.key) end
        end,
        onEnter = function(frame, row)
            Roster.RowTooltip(frame, row)
        end,
        isSelected = function(row) return row.key == state.selected end,
        rowMark = function(row) return Roster.IsMine(row.key, row.m) and "lapis" or nil end,
        -- the page search finds name, rank, zone, spec, note and professions (nothing is hidden)
        searchText = function(r)
            local hay = { Names.Display(r.name or r.key), r.rank or "", r.zone or (r.g and r.g.zone) or "", r.spec or "", r.g and r.g.note or "" }
            for _, p in ipairs(r.profs or {}) do hay[#hay + 1] = tostring(p.n) end
            return table.concat(hay, " ")
        end,
    })
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMRIGHT")
    list:SetEmptyText(L.ROSTER_EMPTY)
    page.searchHint = L.SEARCH_ROSTER
    page.searchList = list

    ---------------------------------------------------------------------
    -- the member's card
    ---------------------------------------------------------------------
    local P = 14
    local CAP_C = { 0.725, 0.714, 0.702 }
    local function cap(text)
        local c = UI.Text(panel, 10, "textDim", "LEFT", nil, true)
        c:SetText(ns.Upper(text))
        c:SetTextColor(CAP_C[1], CAP_C[2], CAP_C[3])
        return c
    end
    local function softChip(parent)
        local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        UI.Round(c, 3)
        c:SetBackdropColor(0.165, 0.153, 0.149, 1)
        c:SetBackdropBorderColor(0.165, 0.153, 0.149, 1)
        c:SetHeight(19)
        c.dot = UI.Shape(c:CreateTexture(nil, "ARTWORK"), "circle")
        c.dot:SetSize(6, 6)
        c.dot:SetPoint("LEFT", 7, 0)
        c.text = UI.Text(c, 10, "text", "LEFT", nil, true)
        c.text:SetTextColor(0.816, 0.800, 0.788)
        function c:Set(text, dot)
            self.text:ClearAllPoints()
            self.text:SetPoint("LEFT", dot and 17 or 7, 0)
            self.text:SetText(text)
            self.dot:SetShown(dot ~= nil)
            if dot then self.dot:SetVertexColor(Theme.Color(dot)) end
            self:SetWidth(math.floor((self.text:GetStringWidth() or 30) + (dot and 24 or 14) + 0.5))
            self:Show()
        end
        return c
    end
    local avatar = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    UI.Round(avatar, 3)
    avatar:SetSize(43, 43)
    avatar:SetPoint("TOPLEFT", P, -P)
    avatar.letter = UI.Text(avatar, 19, "text", "CENTER", nil, true)
    avatar.letter:SetPoint("CENTER", 0, 0)
    local pName = UI.Text(panel, 16, "text", "LEFT", nil, true)
    pName:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 10, -4)
    pName:SetWidth(PANEL_W - 2 * P - 53)
    local pSub = UI.Text(panel, 11, "muted", "LEFT")
    pSub:SetPoint("TOPLEFT", pName, "BOTTOMLEFT", 0, -4)
    pSub:SetWidth(PANEL_W - 2 * P - 53)
    local chipRow = {}
    for i = 1, 5 do chipRow[i] = softChip(panel) end
    local twCap = cap(L.ROSTER_P_TWINKS)
    local twRows = {}
    for i = 1, 4 do
        local r = CreateFrame("Button", nil, panel, "BackdropTemplate")
        UI.Round(r, 3)
        r:SetBackdropColor(0.165, 0.153, 0.149, 1)
        r:SetBackdropBorderColor(0.165, 0.153, 0.149, 1)
        r:SetHeight(22)
        r:SetWidth(PANEL_W - 2 * P)
        r.name = UI.Text(r, 11, "text", "LEFT", nil, true)
        r.name:SetPoint("LEFT", 8, 0)
        r.lvl = UI.Text(r, 10, "muted", "RIGHT")
        r.lvl:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnClick", function(self) if self.key then Roster.JumpTo(self.key) end end)
        twRows[i] = r
    end
    local twNone = UI.Text(panel, 11, "muted", "LEFT")
    local prCap = cap(L.ROSTER_P_PROFS)
    local prRows = {}
    for i = 1, 3 do
        local r = CreateFrame("Frame", nil, panel)
        r:SetHeight(20)
        r:SetWidth(PANEL_W - 2 * P)
        r.name = UI.Text(r, 11, "text", "LEFT", nil, true)
        r.name:SetPoint("TOPLEFT", 0, 0)
        r.val = UI.Text(r, 11, "muted", "RIGHT")
        r.val:SetPoint("TOPRIGHT", 0, 0)
        r.track = r:CreateTexture(nil, "ARTWORK")
        r.track:SetColorTexture(0.239, 0.227, 0.224, 1)
        r.track:SetPoint("BOTTOMLEFT"); r.track:SetPoint("BOTTOMRIGHT")
        r.track:SetHeight(3)
        r.fill = r:CreateTexture(nil, "OVERLAY")
        r.fill:SetPoint("BOTTOMLEFT")
        r.fill:SetHeight(3)
        prRows[i] = r
    end
    local prNone = UI.Text(panel, 11, "muted", "LEFT")
    local bdCap = cap(L.ROSTER_P_BADGES)
    local badges = {}
    for i = 1, 3 do
        -- the badge tiles as everywhere else: the badge icon in its tier colour, framed in it
        local b = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        b:SetSize(30, 30)
        UI.Skin(b, "input", "bronze")
        b.icon = UI.Icon(b, "star", 16, "bronze")
        b.icon:SetPoint("CENTER")
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if not self.b then return end
            local B = ns.Badges
            UI.Tooltip(self, B.Name(self.b.def) .. "  " .. Theme.HexColor(B.TierColor(self.b.tier), B.TierName(self.b.tier)), B.TipLines(self.b.def, self.b.tier, self.b.value))
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        badges[i] = b
    end
    local bdNone = UI.Text(panel, 11, "muted", "LEFT")
    local whisper = UI.Button(panel, L.ROSTER_WHISPER, 80, 26, function()
        local r = Roster.Selected(); if r and ChatFrame_SendTell then ChatFrame_SendTell(r.name) end
    end)
    UI.AccentButton(whisper)
    local invite = UI.Button(panel, L.ROSTER_INVITE, 80, 26, function()
        local r = Roster.Selected()
        if not r then return end
        if C_PartyInfo and C_PartyInfo.InviteUnit then ns.Call(C_PartyInfo.InviteUnit, r.name) elseif InviteUnit then ns.Call(InviteUnit, r.name) end
    end)
    local profile = UI.Button(panel, L.ROSTER_PROFILE, 70, 26, function()
        local r = Roster.Selected(); if r then Roster.OpenMember(r.key) end
    end)
    profile:SetPoint("BOTTOMRIGHT", -P, P)
    invite:SetPoint("RIGHT", profile, "LEFT", -6, 0)
    whisper:SetPoint("RIGHT", invite, "LEFT", -6, 0)
    panel:HookScript("OnSizeChanged", function(self, w)
        local inner = (w or PANEL_W) - 2 * P - 70 - 12
        whisper:SetWidth(math.floor(inner / 2)); invite:SetWidth(math.floor(inner / 2))
        if self:IsVisible() and Roster.FillPanel and list then ns.Debounce("roster-card-fit", 0.05, Roster.FillPanel) end
    end)
    local empty = UI.Text(panel, 12, "muted", "CENTER")
    empty:SetPoint("CENTER")
    empty:SetText(L.ROSTER_PICK)

    function Roster.Selected()
        if not list then return end
        for _, r in ipairs(list.rows or {}) do if r.key == state.selected then return r end end
    end
    -- the twinks of a main (members naming it as their main), highest level first
    function Roster.TwinksOf(key)
        local out = {}
        for k, g in pairs(ns.Guild.members) do
            local m = ns.Database.Member(k)
            if m and m.m and Names.Same(m.m, key) and not Names.Same(k, key) then
                out[#out + 1] = { key = k, name = g.name, class = g.class or m.c, level = g.level or m.l or 0 }
            end
        end
        table.sort(out, function(a, b) if a.level ~= b.level then return a.level > b.level end return a.key < b.key end)
        return out
    end
    function Roster.FillPanel()
        local r = Roster.Selected()
        if not r and list.rows and list.rows[1] then
            state.selected = list.rows[1].key
            r = list.rows[1]
            list:Draw()
        end
        local parts = { avatar, pName, pSub, twCap, prCap, bdCap, whisper, invite, profile }
        for _, p in ipairs(parts) do p:SetShown(r ~= nil) end
        empty:SetShown(r == nil)
        for _, c in ipairs(chipRow) do c:Hide() end
        for _, t in ipairs(twRows) do t:Hide() end
        for _, t in ipairs(prRows) do t:Hide() end
        for _, b in ipairs(badges) do b:Hide() end
        twNone:Hide(); prNone:Hide(); bdNone:Hide()
        if not r then return end
        local cr, cg, cb = ns.ClassColor(r.class)
        avatar:SetBackdropColor(0.165, 0.153, 0.149, 1)
        avatar:SetBackdropBorderColor(cr, cg, cb, 1)
        avatar.letter:SetText(Names.Display(r.name or r.key):sub(1, 1):upper())
        avatar.letter:SetTextColor(cr, cg, cb)
        pName:SetText(ns.ColorName(r.name, r.class))
        local sub = {}
        if r.class then sub[#sub + 1] = ns.ClassName(r.class) end
        if r.level then sub[#sub + 1] = tostring(r.level) end
        if r.rank and r.rank ~= "" then sub[#sub + 1] = r.rank end
        local zone = r.zone or (r.g and r.g.zone)
        if zone and zone ~= "" then sub[#sub + 1] = zone end
        pSub:SetText(table.concat(sub, " · "))
        -- chips: spec, main or twink, item level, enchants, addon version
        local list2 = {}
        if r.spec then list2[#list2 + 1] = { r.spec } end
        local alt = r.main and not Names.Same(r.main, r.key)
        list2[#list2 + 1] = { alt and L.ROSTER_TWINK or L.ROSTER_MAIN }
        if r.ilvl then list2[#list2 + 1] = { L.ROSTER_P_ILVL:format(("%.1f"):format(r.ilvl)) } end
        local e = r.enchants
        if e and e.needed > 0 then
            local miss = e.needed - e.done
            list2[#list2 + 1] = { L.ROSTER_P_ENCH:format(e.done, e.needed), miss == 0 and "good" or (miss <= 2 and "warn" or "bad") }
        end
        list2[#list2 + 1] = r.version and { L.ROSTER_P_ADDON:format(r.version), "good" } or { L.ROSTER_P_NO_ADDON, "borderDim" }
        local x, y, rowW = P, -(P + 43 + 12), PANEL_W - 2 * P
        for i, d in ipairs(list2) do
            local c = chipRow[i]
            if not c then break end
            c:Set(d[1], d[2])
            local w = c:GetWidth()
            if x > P and x - P + w > rowW then x = P; y = y - 24 end
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
            x = x + w + 5
        end
        y = y - 19 - 16
        -- twinks
        twCap:ClearAllPoints(); twCap:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
        y = y - 18
        local main = alt and r.main or r.key
        local tw = Roster.TwinksOf(main)
        if alt then
            -- a twink: its main first, the other twinks after it
            local m = ns.Guild.members[main]
            local others = {}
            if m then others[1] = { key = main, name = m.name, class = m.class, level = m.level or 0, isMain = true } end
            for _, t in ipairs(tw) do if not Names.Same(t.key, r.key) then others[#others + 1] = t end end
            tw = others
        end
        if #tw == 0 then
            twNone:ClearAllPoints(); twNone:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
            twNone:SetText(L.ROSTER_NO_TWINKS); twNone:Show()
            y = y - 18
        end
        for i, t in ipairs(tw) do
            local row = twRows[i]
            if not row then break end
            row.key = t.key
            row.name:SetText(ns.ColorName(t.name or t.key, t.class) .. (t.isMain and Theme.HexColor("muted", "  " .. L.ROSTER_MAIN) or ""))
            row.lvl:SetText(tostring(t.level or ""))
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
            row:Show()
            y = y - 26
        end
        y = y - 10
        -- professions
        prCap:ClearAllPoints(); prCap:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
        y = y - 18
        local profs = Roster.MainProfs(r)
        if #profs == 0 then
            prNone:ClearAllPoints(); prNone:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
            prNone:SetText(L.ROSTER_NO_PROFS); prNone:Show()
            y = y - 18
        end
        local ar, ag, ab = Theme.Color("accent")
        for i, p in ipairs(profs) do
            local row = prRows[i]
            if not row then break end
            row.name:SetText(p.name)
            row.val:SetText(tostring(p.s or "?"))
            row.fill:SetColorTexture(ar, ag, ab, 1)
            local ratio = math.max(0.02, math.min(1, (tonumber(p.s) or 0) / 300))
            row.fill:SetWidth(math.max(1, (PANEL_W - 2 * P) * ratio))
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
            row:Show()
            y = y - 26
        end
        y = y - 8
        -- best badges: the three highest tiers
        bdCap:ClearAllPoints(); bdCap:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
        y = y - 18
        local best = {}
        if ns.Badges and ns.Badges.Of then
            local fun = ns.Badges.Settings().fun
            for _, b in ipairs(ns.Try(ns.Badges.Of, r.key) or {}) do if (b.tier or 0) > 0 and (fun or not b.def.fun) then best[#best + 1] = b end end
            table.sort(best, function(a, b) return a.tier > b.tier end)
        end
        if #best == 0 then
            bdNone:ClearAllPoints(); bdNone:SetPoint("TOPLEFT", panel, "TOPLEFT", P, y)
            bdNone:SetText(L.ROSTER_NO_BADGES); bdNone:Show()
        end
        for i = 1, math.min(3, #best) do
            local b, d = badges[i], best[i]
            Theme.SetIcon(b.icon, d.def.icon)
            b.icon:SetVertexColor(Theme.Color(ns.Badges.TierColor(d.tier)))
            b:SetBackdropBorderColor(Theme.Color(ns.Badges.TierColor(d.tier)))
            b.b = d
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", panel, "TOPLEFT", P + (i - 1) * 36, y)
            b:Show()
        end
        -- a short card (small window): the badges give way to the buttons
        local room = (panel:GetHeight() or 0) - P - 26 - 10
        if room > 0 and -(y - 30) > room then
            bdCap:Hide(); bdNone:Hide()
            for _, b in ipairs(badges) do b:Hide() end
        else
            bdCap:SetShown(true)
        end
    end

    ---------------------------------------------------------------------
    -- Twinks tab: every main with its twinks
    ---------------------------------------------------------------------
    local twFrame = tabs.extra.twinks
    local twList = UI.List(twFrame, {
        sortKey = "name",
        rowHeight = 30,
        columns = {
            { key = "name", title = L.COL_MAIN, flex = 1.4, minWidth = 140,
              text = function(r) return UI.Glyph("dot", r.online and "good" or "borderDim", 8) .. "  " .. ns.ColorName(r.name, r.class) end,
              sort = function(r) return r.key end },
            { key = "level", title = L.COL_LEVEL, flex = 0.4, minWidth = 34,
              text = function(r) return Theme.HexColor("muted", tostring(r.level or "")) end, sort = function(r) return r.level or 0 end, defaultDesc = true },
            { key = "rank", title = L.COL_RANK, flex = 0.8, minWidth = 70, text = function(r) return r.rank or "" end, sort = function(r) return r.rankIndex or 99 end },
            { key = "twinks", title = L.ROSTER_TAB_TWINKS, flex = 2.4, minWidth = 160,
              text = function(r)
                  local out = {}
                  for _, t in ipairs(r.list) do out[#out + 1] = ns.ColorName(t.name or t.key, t.class) .. Theme.HexColor("muted", " " .. (t.level or "")) end
                  return table.concat(out, Theme.HexColor("muted", "  ·  "))
              end,
              sort = function(r) return #r.list end, defaultDesc = true },
        },
        onClick = function(row) Roster.JumpTo(row.key) end,
    })
    twList:SetPoint("TOPLEFT"); twList:SetPoint("BOTTOMRIGHT")
    twList:SetEmptyText(L.ROSTER_NO_TWINKS)
    function twFrame.OnTab()
        local rows = {}
        for key, g in pairs(ns.Guild.members) do
            local tw = Roster.TwinksOf(key)
            local m = ns.Database.Member(key)
            local isAlt = m and m.m and not Names.Same(m.m, key)
            if #tw > 0 and not isAlt then
                rows[#rows + 1] = { key = key, name = g.name, class = g.class, level = g.level, rank = g.rank, rankIndex = g.rankIndex, online = g.online, list = tw }
            end
        end
        twList:SetRows(rows)
    end

    ---------------------------------------------------------------------
    -- Ranks tab: members, online, level 60 and addon users per rank
    ---------------------------------------------------------------------
    local rkFrame = tabs.extra.ranks
    local rkList = UI.List(rkFrame, {
        sortKey = "index",
        rowHeight = 30,
        columns = {
            { key = "index", title = L.COL_RANK, flex = 1.4, minWidth = 120, text = function(r) return r.rank end, sort = function(r) return r.index end },
            { key = "n", title = L.ROSTER_COL_MEMBERS, flex = 0.7, minWidth = 60, align = "RIGHT", text = function(r) return tostring(r.n) end, sort = function(r) return r.n end, defaultDesc = true },
            { key = "on", title = L.ROSTER_COL_ONLINE, flex = 0.7, minWidth = 60, align = "RIGHT",
              text = function(r) return r.on > 0 and Theme.HexColor("good", tostring(r.on)) or Theme.HexColor("muted", "0") end, sort = function(r) return r.on end, defaultDesc = true },
            { key = "max", title = L.ROSTER_LEVEL_MAX, flex = 0.7, minWidth = 60, align = "RIGHT", text = function(r) return Theme.HexColor("muted", tostring(r.max)) end, sort = function(r) return r.max end, defaultDesc = true },
            { key = "addon", title = L.ROSTER_S_ADDON, flex = 0.8, minWidth = 70, align = "RIGHT", text = function(r) return Theme.HexColor("muted", tostring(r.addon)) end, sort = function(r) return r.addon end, defaultDesc = true },
        },
        onClick = function(row)
            state.filter.ranks = { [row.rank] = true }
            tabs.bar:Select("main")
            refresh()
        end,
    })
    rkList:SetPoint("TOPLEFT"); rkList:SetPoint("BOTTOMRIGHT")
    function rkFrame.OnTab()
        local by = {}
        for key, g in pairs(ns.Guild.members) do
            local rank = g.rank or "?"
            local e = by[rank]
            if not e then e = { rank = rank, index = g.rankIndex or 99, n = 0, on = 0, max = 0, addon = 0 }; by[rank] = e end
            e.n = e.n + 1
            if g.online then e.on = e.on + 1 end
            if (g.level or 0) >= 60 then e.max = e.max + 1 end
            local m = ns.Database.Member(key)
            if m and m.v then e.addon = e.addon + 1 end
        end
        local rows = {}
        for _, e in pairs(by) do rows[#rows + 1] = e end
        rkList:SetRows(rows)
    end

    -- jump to a member: back to the list (own guild), filters loosened if needed, row scrolled into view and flashed
    Roster.JumpTo = function(key)
        if tabs.bar.current ~= "main" then tabs.bar:Select("main") end
        if not listFrame:IsShown() then showList(true) end
        if state.view and state.view ~= "own" and ns.Guild.members[key] then state.view = "own"; viewSwitch:Refresh() end
        refresh()
        local found = false
        for _, r in ipairs(list.rows) do if r.key == key then found = true end end
        if not found then
            state.online, state.mains, state.missing = false, false, false
            state.filter = { mine = false, max = false, classes = {}, ranks = {}, profs = {} }
            refresh()
        end
        state.selected = key
        list:JumpTo(key)
        Roster.FillPanel()
    end
    page.Search = function(text)
        state.search = text or ""
        -- typing while an armory is open goes back to the list
        if not listFrame:IsShown() and state.search ~= "" then showList(true) end
        refresh()
        return list:ShowFirstHit(state.search)
    end
    Roster.OpenMember = function(key)
        showList(false)
        ns.Armory.Open(key, list.rows, function() showList(true); list:Draw() end)
    end

    local lastRequest = 0
    page.OnShow = function()
        if GetTime() - lastRequest > 30 then
            lastRequest = GetTime()
            ns.Guild.Request()
        end
        refresh()
    end
    tabs.Finish()
end, { section = "guild", icon = "users" })

ns.On("LG_ROSTER", function() ns.Window.Refresh("roster") end)
ns.On("LG_PROFILE", function() ns.Debounce("roster-redraw", 0.5, function() ns.Window.Refresh("roster") end) end)
ns.On("LG_ITEMS", function() ns.Window.Refresh("roster") end)
