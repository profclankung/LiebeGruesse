-- Debuffs on the target: one icon per kind of debuff on a hostile target –
-- bright with its time while it is on, grey while it is missing, a pulsing
-- border when it is about to run out. Debuffs that do the same on Forever share
-- one icon (Sunder Armor and Expose Armor; Curse of Weakness, Demoralizing
-- Roar and Shout …). Any debuff can be added by spell ID or name, as an own
-- icon or into one of the groups. Movable ("Move elements").
-- When the game hides the target's debuffs (secret values), the icons show a
-- "?" instead of claiming "missing".
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local DB = {}
ns.QoLDebuffs = DB

-- spell ids: every rank (names are matched as well, in the client's language)
-- classes: who can put it on (missing icons show only when one of them is in the group)
-- off: not tracked until switched on in the list
-- faces: a shared icon looks like the spell of the class that is in the group
-- (only a warlock: Curse of Recklessness, not Faerie Fire); the order of
-- "classes" decides when several are there
DB.GROUPS = {
    -- raid
    { key = "armor", classes = { "WARRIOR", "ROGUE" }, faces = { WARRIOR = 7386, ROGUE = 8647 }, ids = { 7386, 7405, 8380, 11596, 11597, 8647, 8649, 8650, 11197, 11198,
        11971, 13444, 15502, 15572, 16145, 21081, 24317, 25051, 27991, 365663 } },
    -- Faerie Fire and Curse of Recklessness lower armor the same way: one icon
    { key = "ff", classes = { "DRUID", "WARLOCK" }, faces = { DRUID = 770, WARLOCK = 704 }, ids = { 770, 778, 9749, 9907, 16857, 17390, 17391, 17392,
        6950, 13424, 13752, 16498, 20656, 21670, 1288561, 1289452, 704, 7658, 7659, 11717, 16231, 1225841 } },
    { key = "dust", off = true, classes = { "HUNTER" }, ids = { 7272, 26072, 1265899, 1265901, 1265902, 1265903, 1265904, 1265907,
        1265908, 1265909, 1265911, 1265913 } },
    { key = "coe", classes = { "WARLOCK" }, ids = { 402792, 440892, 1311676, 1311677, 1311680 } },
    { key = "mark", off = true, classes = { "HUNTER" }, ids = { 1130, 14323, 14324, 14325, 1213268 } },
    { key = "jow", classes = { "PALADIN" }, ids = { 20186, 20354, 20355, 25757 } },
    { key = "jol", off = true, classes = { "PALADIN" }, ids = { 20185, 20267, 20341, 20342, 20343, 20344, 20345, 20346, 25752, 25753, 28775 } },
    { key = "jotc", off = true, classes = { "PALADIN" }, ids = { 20188, 20300, 20301, 20302, 20303, 21183, 25942, 25943, 456496 } },
    -- tanks
    { key = "ap", classes = { "DRUID", "WARRIOR" }, faces = { DRUID = 99, WARRIOR = 1160 }, ids = { 99, 1735, 9490, 9747, 9898,
        1160, 6190, 11554, 11555, 11556, 13730, 16244, 19778, 23511, 27579, 10968, 15727, 15971, 20753, 27551 } },
    { key = "as", classes = { "WARRIOR" }, ids = { 6343, 8198, 8204, 8205, 11580, 11581, 21992, 27648,
        13532, 413589, 461810, 461826, 461827, 461828, 461829, 461830 } },
    { key = "swarm", off = true, classes = { "DRUID" }, ids = { 5570, 24974, 24975, 24976, 24977 } },
    -- the casting class only
    { key = "weaving", off = true, classes = { "PRIEST" }, ids = { 15257, 15258 } },
    { key = "scorch", off = true, classes = { "MAGE" }, ids = { 22959 } },
    { key = "chill", off = true, classes = { "MAGE" }, ids = { 11180, 12579 } },
    { key = "isb", off = true, classes = { "WARLOCK" }, ids = { 17794 } },
    { key = "storm", off = true, classes = { "SHAMAN" }, ids = { 17364, 410156 } },
    { key = "scorpid", off = true, classes = { "HUNTER" }, ids = { 3043, 14275, 14276, 14277 } },
}

local DEFAULTS = { enabled = false, off = {}, extra = {}, custom = {}, order = {}, size = 32, gap = 3, perLine = 8,
    onlyHostile = true, onlyCombat = false, showMissing = true, missingAlpha = 0.5, showTime = true,
    warn = 5, glow = true, groupOnly = true, showCount = true,
    tooltips = true,        -- the debuff's tooltip while the mouse is over its icon
    -- texts: where on the icon, size (0 = by the icon size), offset
    timePos = "CENTER", timeSize = 0, timeX = 0, timeY = 0,
    countPos = "BOTTOMRIGHT", countSize = 10, countX = 4, countY = 0,
    -- clamped to the target frame (Blizzard's or another unit frame addon's)
    attach = true, side = "above", offX = 0, offY = 4, frameName = "" }
function DB.Settings()
    local s = Q.Settings("debuffs", DEFAULTS)
    -- above the target frame by default (the first version sat below it)
    -- stacks: size 10 and 4 px to the right by default (was automatic size, no offset)
    if not s.countV2 then
        s.countV2 = true
        if (s.countSize or 0) == 0 and (s.countX or 0) == 0 then s.countSize, s.countX = 10, 4 end
    end
    if not s.sideV2 then
        s.sideV2 = true
        if s.side == "below" and s.offY == -4 then s.side, s.offY = "above", 4 end
    end
    -- Curse of Recklessness shares the Faerie Fire icon now
    if not s.groupsV3 then
        s.groupsV3 = true
        if type(s.extra.cor) == "table" then
            s.extra.ff = s.extra.ff or {}
            for _, x in ipairs(s.extra.cor) do table.insert(s.extra.ff, x) end
            s.extra.cor = nil
        end
        s.off.cor = nil
        s.names = nil
    end
    return s
end

-- the glow while a debuff runs out, as a spec (UI/Glows.lua); "off" is the
-- old switch (glow = false)
local GLOW_KEYS = { mode = "glowMode", color = "glowColor", lines = "glowLines", thickness = "glowSize",
    speed = "glowPixelSpeed", bg = "glowBg", bgColor = "glowBgColor", breathe = "glowSpeed" }
function DB.GlowSpec()
    local s = DB.Settings()
    local spec = { style = s.glow and (s.glowStyle or "pulse") or "none" }
    for field, k in pairs(GLOW_KEYS) do spec[field] = s[k] end
    spec.mode = spec.mode or "custom"
    spec.color = spec.color or { 1, 0.8, 0.2 }
    return spec
end
function DB.SetGlow(field, v)
    local s = DB.Settings()
    if field == "style" then
        s.glow = v ~= "none"
        if v ~= "none" then s.glowStyle = v end
    elseif GLOW_KEYS[field] then
        s[GLOW_KEYS[field]] = v
    end
    ns.Glows.Changed()
    if DB.Update then DB.Update() end
end
-- a cell's glow on or off (redrawn only when it changes)
function DB.ShowGlow(holder, spec)
    local key = spec and (spec.style .. ns.Glows.rev) or nil
    if key == holder.glowKey then return end
    holder.glowKey = key
    if spec then ns.Glows.ApplySpec(holder, spec) else ns.Glows.Stop(holder) end
end
ns.Glows.RegisterSite({
    id = "debuffs", card = "qol", cardTitle = L.PAGE_QOL, order = 20,
    label = L.GLOW_SITE_DB, sub = L.QOL_TAB_DB, page = "qol", tab = "debuffs",
    get = function() return DB.GlowSpec() end,
    set = function(field, v) DB.SetGlow(field, v) end,
})

-- the time and stack texts of an icon: size and place from the settings
function DB.TextSizes()
    local s = DB.Settings()
    local auto = math.max(8, math.floor(s.size * 0.38))
    local ts = (tonumber(s.timeSize) or 0) > 0 and s.timeSize or auto
    local cs = (tonumber(s.countSize) or 0) > 0 and s.countSize or math.max(8, auto - 2)
    return ts, cs
end
function DB.PlaceTexts(time, count, parent)
    local s = DB.Settings()
    local ts, cs = DB.TextSizes()
    if time then
        if not Q.Font(time, s, "time", ts) then time:SetTextColor(1, 1, 1) end
        Q.PlaceText(time, parent, s.timePos, s.timeX, s.timeY, 1)
    end
    if count then
        if not Q.Font(count, s, "count", cs) then count:SetTextColor(1, 1, 1) end
        Q.PlaceText(count, parent, s.countPos, s.countX, s.countY, 2)
        count:SetShown(s.showCount ~= false)
    end
end

local plain, hidden = Q.Plain, Q.Hidden

---------------------------------------------------------------------------
-- The list: built-in groups (+ added spells) and own icons
---------------------------------------------------------------------------
local list, byId, byName

-- the spell a shared icon shows: of the first class in "classes" that is in
-- the group – only when not every one of them is there (then the shared name)
function DB.Face(g)
    if not g.faces or not g.classes then return nil end
    local have = DB.GroupClasses()
    local pick, all = nil, true
    for _, c in ipairs(g.classes) do
        if have[c] then pick = pick or g.faces[c] else all = false end
    end
    if all then return nil end
    return pick
end
-- the icon of a group (missing): its face, else its first spell
function DB.IconOf(g)
    local face = DB.Face(g)
    return face and Q.SpellIcon(face) or g.icon
end

function DB.Name(g)
    if g.name then return g.name end
    local face = DB.Face(g)
    if face and Q.SpellName(face) then return Q.SpellName(face) end
    local own = rawget(L, "QOL_DB_" .. g.key:upper())
    if own then return own end
    for _, id in ipairs(g.ids or {}) do
        local n = Q.SpellName(id)
        if n then return n end
    end
    return g.text or "?"
end

function DB.Rebuild()
    local s = DB.Settings()
    list, byId, byName = {}, {}, {}
    local function add(g)
        list[#list + 1] = g
        for _, id in ipairs(g.ids or {}) do
            byId[id] = byId[id] or g
            local n = Q.SpellName(id)
            if n and not byName[n:lower()] then byName[n:lower()] = g end
        end
        for _, n in ipairs(g.names or {}) do
            if not byName[n:lower()] then byName[n:lower()] = g end
        end
    end
    for _, base in ipairs(DB.GROUPS) do
        local g = { key = base.key, ids = {}, names = {}, builtin = true, classes = base.classes, defaultOff = base.off, faces = base.faces }
        for _, id in ipairs(base.ids) do g.ids[#g.ids + 1] = id end
        local extra = s.extra[base.key]
        if type(extra) == "table" then
            for _, x in ipairs(extra) do
                if type(x) == "number" then g.ids[#g.ids + 1] = x elseif type(x) == "string" then g.names[#g.names + 1] = x end
            end
        end
        add(g)
    end
    for _, c in ipairs(s.custom) do
        if type(c) == "table" and c.key then
            local g = { key = c.key, ids = {}, names = {}, custom = true, text = c.text }
            for _, x in ipairs(c.ids or {}) do g.ids[#g.ids + 1] = x end
            for _, x in ipairs(c.names or {}) do g.names[#g.names + 1] = x end
            add(g)
        end
    end
    -- the order the player dragged them into (new ones at the end)
    local pos, base = {}, {}
    for i, k in ipairs(type(s.order) == "table" and s.order or {}) do pos[k] = pos[k] or i end
    for i, g in ipairs(list) do base[g] = i end
    table.sort(list, function(a, b)
        local pa, pb = pos[a.key], pos[b.key]
        if pa and pb then return pa < pb end
        if pa or pb then return pa ~= nil end
        return base[a] < base[b]
    end)
    for _, g in ipairs(list) do
        local first = g.ids[1]
        g.icon = (first and Q.SpellIcon(first)) or 136122
    end
    return list
end

function DB.List() return list or DB.Rebuild() end

-- moves the icon at position "from" to position "to"
function DB.Move(from, to)
    local l = DB.List()
    if not l[from] then return end
    to = math.max(1, math.min(#l, to))
    if to == from then return end
    local g = table.remove(l, from)
    table.insert(l, to, g)
    local order = {}
    for i, x in ipairs(l) do order[i] = x.key end
    DB.Settings().order = order
    DB.Rebuild()
    DB.Update()
end

-- classes in the group (you included); kept until the roster changes
local present
function DB.GroupClasses()
    if present then return present end
    present = {}
    for unit in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        if type(class) == "string" then present[class] = true end
    end
    local _, mine = ns.Call(UnitClass, "player")
    if type(mine) == "string" then present[mine] = true end
    return present
end
-- can anyone in the group put it on? (own icons: always)
function DB.InGroup(g)
    if not g.classes then return true end
    local have = DB.GroupClasses()
    for _, c in ipairs(g.classes) do if have[c] then return true end end
    return false
end
ns.On("GROUP_ROSTER_UPDATE", function() present = nil; if DB.Update then DB.Update() end end)
ns.On("PLAYER_ENTERING_WORLD", function() present = nil end)

-- the game may hand out "target exists / hostile" as hidden values: unknown counts as yes
local function targetExists()
    local ok, v = pcall(UnitExists, "target")
    if not ok then return false end
    if hidden(v) then return true end
    return v and true or false
end
DB.TargetExists = targetExists
function DB.IsOn(g)
    local v = DB.Settings().off[g.key]
    if v == nil then return not g.defaultOff end
    return v ~= true
end
function DB.SetOn(g, on)
    DB.Settings().off[g.key] = not on
    DB.Update()
end

-- "12345", "Sunder Armor" or a spell link -> id, name
local function parse(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local id = tonumber(text:match("|Hspell:(%d+)") or text:match("^#?(%d+)$"))
    if id then
        local n = Q.SpellName(id)
        if not n then return nil, nil, "unknown" end
        return id, n
    end
    local name = text:match("|h%[(.-)%]|h") or text
    local _, _, _, _, _, _, found = ns.Call(GetSpellInfo, name)
    if type(found) == "number" then return found, Q.SpellName(found) or name end
    return nil, name
end

-- into: nil = own icon, or a group key. Returns the group or nil, reason
function DB.Add(text, into)
    local id, name, err = parse(text)
    if err then return nil, err end
    if not id and not name then return nil, "unknown" end
    DB.Rebuild()
    if (id and byId[id]) or (name and byName[name:lower()]) then return nil, "exists" end
    local s = DB.Settings()
    local builtin, target = false, nil
    if into then
        for _, g in ipairs(DB.GROUPS) do if g.key == into then builtin = true end end
        for _, c in ipairs(s.custom) do if c.key == into then target = c end end
    end
    if builtin then
        -- built-in group: remembered as an addition
        s.extra[into] = s.extra[into] or {}
        table.insert(s.extra[into], id or name)
    elseif target then
        if id then target.ids = target.ids or {}; table.insert(target.ids, id)
        else target.names = target.names or {}; table.insert(target.names, name) end
    else
        local c = { key = "c" .. (id or name:lower():gsub("%W", "")), text = name }
        if id then c.ids = { id } else c.ids = {}; c.names = { name } end
        table.insert(s.custom, c)
    end
    DB.Rebuild()
    DB.Update()
    return id or name
end

-- own icons go away, built-in groups lose their additions
function DB.Remove(key)
    local s = DB.Settings()
    for i, c in ipairs(s.custom) do
        if c.key == key then table.remove(s.custom, i); break end
    end
    s.extra[key] = nil
    s.off[key] = nil
    DB.Rebuild()
    DB.Update()
end
function DB.HasAdditions(g)
    local x = DB.Settings().extra[g.key]
    return type(x) == "table" and #x > 0
end

---------------------------------------------------------------------------
-- Reading the target
---------------------------------------------------------------------------
-- state[key] = { exp, dur, icon, stacks } for what is on; DB.blind when hidden
local state = {}
DB.blind = false

local function note(g, exp, dur, icon, count, index, inst, spell)
    local cur = state[g.key]
    if cur and (cur.exp or math.huge) >= (exp or math.huge) then return end
    state[g.key] = { exp = exp, dur = dur, icon = icon, count = count, index = index, inst = inst, spell = spell }
end

-- one debuff of the target: name, icon, count, duration, expiration, spell id
-- (each may be hidden), or false at the end of the list, nil when unreadable
local function readC(i)
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
    if not ok then return nil end
    if a == nil then return false end
    if hidden(a) then return nil end
    local okF, name, icon, count, dur, exp, id = pcall(function()
        return a.name, a.icon, a.applications, a.duration, a.expirationTime, a.spellId
    end)
    if not okF then return nil end
    return true, name, icon, count, dur, exp, id
end
local function readOld(i)
    local ok, name, icon, count, _, dur, exp, _, _, _, id = pcall(UnitDebuff, "target", i)
    if not ok then return nil end
    if name == nil then return false end
    return true, name, icon, count, dur, exp, id
end
-- the newer call first; when it gives nothing at all the older one is asked
local function reader()
    local hasC = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if hasC and UnitDebuff then
        local first = readC(1)
        if first == false and readOld(1) then return readOld end
    end
    if hasC then return readC end
    if UnitDebuff then return readOld end
end
DB.reader = reader

-- While the game keeps auras secret the list cannot be gone through (every
-- entry hidden), but each tracked spell can be asked for by its ID – the
-- answer is readable. (Several auras with the same ID: one of them.)
local function aurasSecret()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and not hidden(v) then return v == true end
    end
    return false
end
DB.AurasSecret = aurasSecret

local function scanBySpell()
    local get = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
    if not get then return false end
    local any = false
    for id, g in pairs(byId) do
        local ok, a = pcall(get, "target", id)
        if ok and a ~= nil and not hidden(a) then
            local okF, harmful, exp, dur, icon, count, inst = pcall(function()
                return a.isHarmful, a.expirationTime, a.duration, a.icon, a.applications, a.auraInstanceID
            end)
            if okF and plain(harmful) ~= false then
                any = true
                note(g, ns.Num(exp) and exp > 0 and exp or nil, ns.Num(dur) and dur or nil, plain(icon),
                    ns.Num(count) and count or nil, nil, plain(inst), id)
            end
        end
    end
    return true, any
end

function DB.Scan()
    wipe(state)
    DB.blind = false
    if not targetExists() then return end
    DB.List()
    if aurasSecret() then
        local done = scanBySpell()
        if done then return end
    end
    local read = reader()
    if not read then return end
    for i = 1, 40 do
        local found, name, icon, count, dur, exp, id = read(i)
        if found == false then break end
        if found == nil then
            -- hidden list: ask for each tracked spell instead
            wipe(state)
            if not scanBySpell() then DB.blind = true end
            return
        end
        if hidden(name) and hidden(id) then
            wipe(state)
            if not scanBySpell() then DB.blind = true end
            return
        else
            id, name = plain(id), plain(name)
            local g = (id and byId[id]) or (type(name) == "string" and byName[name:lower()])
            if g then
                note(g, ns.Num(exp) and exp > 0 and exp or nil, ns.Num(dur) and dur or nil, plain(icon), ns.Num(count) and count or nil, i)
            end
        end
    end
end

local function shouldShow()
    local s = DB.Settings()
    if not s.enabled then return false end
    if not targetExists() then return false end
    if plain(ns.Call(UnitIsDeadOrGhost, "target")) then return false end
    if s.onlyHostile then
        local can = plain(ns.Call(UnitCanAttack, "player", "target"))
        if can == nil then can = plain(ns.Call(UnitIsEnemy, "player", "target")) end
        if can == nil then can = plain(ns.Call(UnitIsFriend, "player", "target")) == false or nil end
        -- hidden by the game: shown rather than left out
        if can == false then return false end
    end
    if s.onlyCombat and not Q.InCombat() then return false end
    return true
end

---------------------------------------------------------------------------
-- The icons
---------------------------------------------------------------------------
local frame, holder
local cells = {}

-- the frame of a cell: thickness and colour (Appearance › On screen)
local function frameCell(c)
    local bw = Theme.IconBorder(1)
    if c.bw ~= bw then
        c.bw = bw
        c.tex:ClearAllPoints()
        c.tex:SetPoint("TOPLEFT", bw, -bw)
        c.tex:SetPoint("BOTTOMRIGHT", -bw, bw)
    end
    c.border:SetVertexColor(Theme.IconBorderColor(0, 0, 0, 1))
    ns.Theme.Crop(c.tex)
end
local function cell(i)
    local c = cells[i]
    if c then frameCell(c); return c end
    c = CreateFrame("Frame", nil, frame)
    c.tex = c:CreateTexture(nil, "ARTWORK")
    c.tex:SetPoint("TOPLEFT", 1, -1)
    c.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    ns.Theme.Crop(c.tex)
    c.border = c:CreateTexture(nil, "BACKGROUND")
    c.border:SetAllPoints()
    c.border:SetTexture(Theme.WHITE)
    c.border:SetVertexColor(0, 0, 0, 1)
    -- the glow while it runs out: a frame of its own above the icon (UI/Glows.lua)
    c.glow = CreateFrame("Frame", nil, c)
    c.glow:SetAllPoints()
    c.glow:SetFrameLevel(c:GetFrameLevel() + 6)
    c.glow:EnableMouse(false)
    -- hidden times: the game's own cooldown widget counts them down (it may
    -- show what the addon may not read)
    c.cd = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
    c.cd:SetAllPoints(c.tex)
    if c.cd.SetDrawSwipe then c.cd:SetDrawSwipe(false) end
    if c.cd.SetDrawEdge then c.cd:SetDrawEdge(false) end
    if c.cd.SetHideCountdownNumbers then c.cd:SetHideCountdownNumbers(false) end
    c.cd:Hide()
    c.time = c:CreateFontString(nil, "OVERLAY")
    c.time:SetPoint("CENTER", 0, 0)
    c.count = c:CreateFontString(nil, "OVERLAY")
    c.count:SetPoint("BOTTOMRIGHT", -1, 2)
    c:EnableMouse(false)
    -- the tooltip of the debuff that is on the target; missing ones have none
    c:SetScript("OnEnter", function(self)
        local st = self.st
        if not st or not (st.index or st.inst or st.spell) or Q.Sample("debuffs") then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        local ok = false
        if st.inst and GameTooltip.SetUnitDebuffByAuraInstanceID then
            ok = pcall(GameTooltip.SetUnitDebuffByAuraInstanceID, GameTooltip, "target", st.inst)
        end
        if not ok and st.index then
            if GameTooltip.SetUnitDebuff then ok = pcall(GameTooltip.SetUnitDebuff, GameTooltip, "target", st.index)
            elseif GameTooltip.SetUnitAura then ok = pcall(GameTooltip.SetUnitAura, GameTooltip, "target", st.index, "HARMFUL") end
        end
        if not ok and st.spell and GameTooltip.SetSpellByID then ok = pcall(GameTooltip.SetSpellByID, GameTooltip, st.spell) end
        if ok then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frameCell(c)
    cells[i] = c
    return c
end

function DB.Cells() return cells end

---------------------------------------------------------------------------
-- Native aura lists: the game itself finds the tracked debuffs on the target
-- and draws icon, timer and stacks – also while every aura value is hidden
-- from addons. One list per debuff group, laid over the group's cell.
---------------------------------------------------------------------------
local natives = {}       -- [group key] = { container, cd, numbers, count, ids }
DB.nativeFailed = nil    -- why the game refused, for /lg test debuffs

local function nativeAvailable()
    return CustomAuraContainerAuraProcessingPolicy ~= nil and C_UnitAuras ~= nil and not DB.nativeOff
end
function DB.NativeOn() return nativeAvailable() and DB.nativeFailed == nil end

local function idMap(g)
    local m = {}
    for _, id in ipairs(g.ids) do m[id] = true end
    return m
end

local function styleNative(n)
    local s = DB.Settings()
    if n.cd then pcall(n.cd.SetHideCountdownNumbers, n.cd, not s.showTime) end
    -- (the game may refuse changes while the icon is restricted: tried again next time)
    if n.button then pcall(DB.PlaceTexts, n.numbers, n.count, n.button) end
end

local function buildButton(n, button)
    pcall(button.SetAllPoints, button, n.container)
    pcall(button.EnableMouse, button, false)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    ns.Theme.Crop(icon)
    button:SetIcon(icon)
    local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cd:SetAllPoints(button)
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetDrawBling then cd:SetDrawBling(false) end
    if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
    if cd.SetReverse then cd:SetReverse(true) end
    if cd.SetUseAuraDisplayTime then pcall(cd.SetUseAuraDisplayTime, cd, true) end
    button:SetDurationCooldown(cd)
    n.cd = cd
    n.numbers = cd.GetCountdownFontString and cd:GetCountdownFontString() or nil
    n.button = button
    local count = button:CreateFontString(nil, "OVERLAY")
    count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 2)
    Theme.SetFont(count, Theme.Font(true), 10, "OUTLINE")
    if button.SetApplicationCount then pcall(button.SetApplicationCount, button, count) end
    n.count = count
    styleNative(n)
end

-- the list of one group (made once; out of combat when the game insists)
local function native(g)
    if not nativeAvailable() or not frame then return nil end
    local n = natives[g.key]
    if n then
        local key = table.concat(g.ids, ",")
        if n.ids ~= key then
            n.ids = key
            pcall(n.container.SetAuraSlotCandidateFilters, n.container, "Debuff", { includeSpellIDs = idMap(g) })
        end
        return n
    end
    if #g.ids == 0 then return nil end
    local ok, container = pcall(CreateFrame, "AuraContainer", nil, frame, "CustomAuraContainerTemplate")
    if not ok or not container then
        if Q.InCombat() then ns.AfterCombat("qol-debuff-native", DB.Update)
        else DB.nativeFailed = tostring(container) end
        return nil
    end
    n = { container = container, ids = table.concat(g.ids, ",") }
    pcall(container.SetEnabled, container, false)
    pcall(container.SetAuraProcessingPolicy, container, CustomAuraContainerAuraProcessingPolicy.None)
    pcall(container.EnableMouse, container, false)
    local okSlot, err = pcall(container.AddAuraSlot, container, "Debuff", "HARMFUL", {
        candidateFilters = { includeSpellIDs = idMap(g) },
        initializeFrame = function(button) buildButton(n, button) end,
    })
    if not okSlot then
        container:Hide()
        DB.nativeFailed = tostring(err)
        return nil
    end
    pcall(container.SetUnit, container, "target")
    natives[g.key] = n
    return n
end
DB.Native = native
function DB.Natives() return natives end

-- a new target: the lists are cleared and filled again
local function refreshNatives()
    for _, n in pairs(natives) do
        if n.on then
            pcall(n.container.SetEnabled, n.container, false)
            pcall(n.container.SetUnit, n.container, "target")
            pcall(n.container.SetEnabled, n.container, true)
            pcall(n.container.UpdateAllAuras, n.container)
        end
    end
end
DB.RefreshNatives = refreshNatives

local function placeNative(n, c, on)
    if not n then return end
    if on then
        n.container:ClearAllPoints()
        n.container:SetAllPoints(c.tex)
        n.container:SetFrameLevel(c:GetFrameLevel() + 2)
        n.container:Show()
        styleNative(n)
        if not n.on then
            n.on = true
            pcall(n.container.SetEnabled, n.container, true)
            pcall(n.container.UpdateAllAuras, n.container)
        end
    else
        if n.on then n.on = false; pcall(n.container.SetEnabled, n.container, false) end
        n.container:Hide()
    end
end

local function fmtTime(left)
    local own = ns.Theme.FormatTime(left); if own then return own end
    if left >= 60 then return ("%dm"):format(math.floor(left / 60 + 0.5)) end
    if left >= 10 then return ("%d"):format(math.floor(left + 0.5)) end
    return ("%.1f"):format(left)
end

-- sample states: some on (one about to run out), some missing
local function sampleState(i)
    local now = GetTime()
    if i == 1 then return { exp = now + 22, dur = 30 } end
    if i == 2 then return { exp = now + 3.4, dur = 30 } end
    if i == 3 then return { exp = now + 14, dur = 30, count = 5 } end
    if i == 5 then return { exp = now + 95, dur = 120 } end
    return nil
end

DB.SampleState = sampleState

local function sizeHolder()
    if not holder then return end
    local s = DB.Settings()
    local n = 0
    for _, g in ipairs(DB.List()) do if DB.IsOn(g) then n = n + 1 end end
    n = math.max(1, n)
    local per = math.max(1, math.min(s.perLine, n))
    local rows = math.ceil(n / per)
    local lineH = s.size
    local w, h = per * s.size + (per - 1) * s.gap, rows * lineH + (rows - 1) * s.gap
    holder:SetSize(w, h)
    if frame then frame:SetSize(w, h) end
end

---------------------------------------------------------------------------
-- Clamped to the target frame: any visible frame whose unit is "target"
-- (Blizzard, the UI addon or another unit frame addon; a name typed in the
-- settings wins). Found once and kept while it still shows the target.
---------------------------------------------------------------------------
local targetFrame
local function frameUnit(f)
    local ok, u = pcall(function()
        if f.IsForbidden and f:IsForbidden() then return nil end
        return (f.GetAttribute and f:GetAttribute("unit")) or f.unit
    end)
    if ok and type(u) == "string" and not ns.IsSecret(u) then return u end
end
local function frameName(f)
    local ok, n = pcall(function() return f.GetName and f:GetName() end)
    if ok and type(n) == "string" and not ns.IsSecret(n) then return n end
end

local lastScan = -1e9
function DB.FindTargetFrame(force)
    if targetFrame and not force and frameUnit(targetFrame) == "target" then return targetFrame end
    -- the full scan below walks every frame: never twice within a minute unless asked
    -- (a frame found before stays in use until then)
    if not force and GetTime() - lastScan < 60 then return targetFrame end
    targetFrame = nil
    local want = (DB.Settings().frameName or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if want ~= "" then
        local f = _G[want]
        if type(f) == "table" and f.GetObjectType then targetFrame = f; return f end
    end
    -- target frames of the common unit frame addons, by name (the full scan
    -- below can miss them: such addons create many thousand frames)
    for _, n in ipairs(DB.KNOWN_FRAMES) do
        local f = _G[n]
        if type(f) == "table" and f.GetObjectType and frameUnit(f) == "target" then targetFrame = f; return f end
    end
    for _, n in ipairs(DB.KNOWN_FRAMES) do
        local f = _G[n]
        if type(f) == "table" and f.GetObjectType then targetFrame = f; return f end
    end
    if not EnumerateFrames then return _G.TargetFrame end
    lastScan = GetTime()
    local best, bestScore = nil, -1
    local f = EnumerateFrames()
    local count = 0
    while f and count < 200000 do
        count = count + 1
        -- forbidden frames (the game's own, e.g. nameplates in restricted
        -- content) refuse every call from an addon: left out
        local okF, forbidden = true, false
        if f.IsForbidden then okF, forbidden = pcall(f.IsForbidden, f) end
        -- the outermost frame only (bars and icons inside carry the unit as well)
        local isTarget = okF and not forbidden and frameUnit(f) == "target"
        local parent
        if isTarget then
            local okP, p = pcall(f.GetParent, f)
            parent = okP and p or nil
        end
        if isTarget and not (parent and frameUnit(parent) == "target") then
            local name = frameName(f) or ""
            local lower = name:lower()
            if not lower:find("nameplate") then
                local score = 1
                local okV, vis = pcall(f.IsVisible, f)
                if okV and vis == true then score = score + 10 end
                if name ~= "TargetFrame" and name ~= "" then score = score + 2 end
                local okS, w, h = pcall(function() return f:GetWidth(), f:GetHeight() end)
                if okS and ns.Num(w) and ns.Num(h) and w * h > 2000 then score = score + 1 end
                if score > bestScore then best, bestScore = f, score end
            end
        end
        f = EnumerateFrames(f)
    end
    targetFrame = best or _G.TargetFrame
    return targetFrame
end
function DB.TargetFrame() return targetFrame end
DB.KNOWN_FRAMES = { "EllesmereUIUnitFrames_Target", "ElvUF_Target", "SUFUnittarget", "PitBull4_Frames_Target",
    "UUF_Target", "oUF_Target", "XPerl_Target", "LUFUnittarget" }

local SIDES = {
    below = { "TOPLEFT", "BOTTOMLEFT" }, above = { "BOTTOMLEFT", "TOPLEFT" },
    right = { "TOPLEFT", "TOPRIGHT" }, left = { "TOPRIGHT", "TOPLEFT" },
}
-- clamped: at the target frame, no placeholder of its own in unlock mode
function DB.Place()
    if not frame or not holder then return end
    local s = DB.Settings()
    local tf = s.attach and DB.FindTargetFrame() or nil
    frame:ClearAllPoints()
    if tf then
        local p = SIDES[s.side] or SIDES.below
        frame:SetPoint(p[1], tf, p[2], s.offX or 0, s.offY or 0)
    else
        frame:SetPoint("TOPLEFT", holder, "TOPLEFT")
    end
    if ns.Movers and ns.Movers.SetDisabled then ns.Movers.SetDisabled("qolDebuffs", tf ~= nil) end
end

-- rounds a length to whole screen pixels of the debuff frame
function DB.PixelSnap()
    local eff = frame and frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
    local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize()) or 768
    local k = eff * ((ph and ph > 0) and ph / 768 or 1)
    if not k or k <= 0 then return function(v) return v end end
    return function(v) return math.max(v > 0 and 1 / k or 0, math.floor((v or 0) * k + 0.5) / k) end
end

function DB.Layout()
    if not frame then return end
    local s = DB.Settings()
    local sample = Q.Sample("debuffs")
    if not sample and not shouldShow() then
        frame:Hide()
        for _, n in pairs(natives) do placeNative(n, nil, false) end
        return
    end
    if not sample then DB.Scan() end
    DB.Place()
    local now = GetTime()
    local shown, idx = 0, 0
    local useNative = not sample and DB.NativeOn()
    local used = {}
    local lineH = s.size
    for _, g in ipairs(DB.List()) do
        if DB.IsOn(g) then
            idx = idx + 1
            local st
            if sample then st = sampleState(idx) else st = state[g.key] end
            -- missing: only when someone in the group can put it on
            local possible = sample or not s.groupOnly or DB.InGroup(g)
            -- native lists: every possible group gets its place, the game
            -- fills it when the debuff is on
            local n = useNative and possible and native(g) or nil
            if st or n or ((s.showMissing or (DB.blind and not sample)) and possible) then
                shown = shown + 1
                local c = cell(shown)
                c.group = g
                local per = math.max(1, s.perLine)
                local col, row = (shown - 1) % per, math.floor((shown - 1) / per)
                c:ClearAllPoints()
                -- whole screen pixels: equal gaps between all icons
                local px = DB.PixelSnap()
                local sz, gp = px(s.size), px(s.gap)
                c:SetPoint("TOPLEFT", frame, "TOPLEFT", col * (sz + gp), -row * (px(lineH) + gp))
                c:SetSize(sz, sz)
                c.tex:SetTexture((st and st.icon) or DB.IconOf(g))
                DB.PlaceTexts(c.time, c.count, c)
                c.st = st
                c:EnableMouse(st ~= nil and (st.index or st.inst or st.spell) ~= nil and not sample and DB.Settings().tooltips ~= false)
                local durObj
                if st and not st.exp and st.inst and s.showTime and C_UnitAuras and C_UnitAuras.GetAuraDuration then
                    local okD, d = pcall(C_UnitAuras.GetAuraDuration, "target", st.inst)
                    if okD and d ~= nil then durObj = d end
                end
                if durObj and c.cd.SetCooldownFromDurationObject and pcall(c.cd.SetCooldownFromDurationObject, c.cd, durObj) then
                    c.cd:Show()
                else
                    c.cd:Hide()
                end
                c.native = n ~= nil
                if n then
                    used[g.key] = true
                    placeNative(n, c, true)
                    -- the grey icon underneath shows through when it is missing
                    c.cd:Hide()
                    c.tex:SetTexture(DB.IconOf(g))
                    c.tex:SetDesaturated(true)
                    c.tex:SetAlpha(s.showMissing and s.missingAlpha or 0)
                    c.border:SetAlpha(s.showMissing and 1 or 0)
                    c:SetAlpha(1)
                    c.count:SetText("")
                    c.time:SetText("")
                elseif st then
                    c.tex:SetAlpha(1); c.border:SetAlpha(1)
                    c.tex:SetDesaturated(false)
                    c:SetAlpha(1)
                    c.count:SetText(st.count and st.count > 1 and st.count or "")
                elseif DB.blind and not sample then
                    c.tex:SetAlpha(1); c.border:SetAlpha(1)
                    c.tex:SetDesaturated(true)
                    c:SetAlpha(0.8)
                    c.count:SetText("")
                    c.time:SetText("?")
                    c.time:SetTextColor(1, 1, 1)
                else
                    c.tex:SetAlpha(1); c.border:SetAlpha(1)
                    c.tex:SetDesaturated(true)
                    c:SetAlpha(s.missingAlpha)
                    c.count:SetText("")
                    c.time:SetText("")
                end
                c:Show()
            end
        end
    end
    for i = shown + 1, #cells do cells[i]:Hide(); cells[i].st = nil; cells[i].native = nil end
    for key, n in pairs(natives) do if not used[key] then placeNative(n, nil, false) end end
    frame:SetShown(shown > 0)
    DB.Tick(now)
end

-- the seconds and the glow (every 0.1 s while shown)
function DB.Tick(now)
    local spec = DB.GlowSpec()
    local s = DB.Settings()
    now = now or GetTime()
    for _, c in ipairs(cells) do
        if c:IsShown() then
            local st = c.st
            local left = st and st.exp and (st.exp - now)
            local low = left and left > 0 and s.warn > 0 and left <= s.warn
            if st and not c.native then
                if s.showTime and left and left > 0 then
                    c.time:SetText(fmtTime(left))
                    if low then c.time:SetTextColor(1, 0.3, 0.2) else c.time:SetTextColor(1, 1, 1) end
                else
                    c.time:SetText("")
                end
            end
            -- the glow of "runs out soon" (its style, colour … in DB.GlowSpec)
            local want = low and spec.style ~= "none"
            DB.ShowGlow(c.glow, want and spec or nil)
        end
    end
end

local pending = false
function DB.Update()
    -- target aura events come in bursts: sizing and layout once after them
    if pending then return end
    pending = true
    ns.After(0.05, function() pending = false; sizeHolder(); DB.Layout() end)
end

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseTargetDebuffs", UIParent)
    frame:SetSize(200, 40)
    frame:SetFrameStrata("MEDIUM")
    frame:Hide()
    local acc = 0
    ns.OnUpdate(frame, "Debuffs.lua:845", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.1 then return end
        acc = 0
        -- sample states run out: start them again
        if Q.Sample("debuffs") then
            for _, c in ipairs(cells) do if c.st and c.st.exp and c.st.exp < GetTime() then DB.Layout(); return end end
        end
        DB.Tick()
    end)
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("qolDebuffs", frame) end
end

-- a target frame found earlier may be the wrong one (e.g. found while nothing was
-- targeted). Searching again walks every frame of the game (tens of thousands with
-- big UI addons, a visible hitch): only when there is a target and the frame still
-- does not show a moment later, never in a fight, at most once a minute
local lastSearch = -1e9
local function checkTargetFrame()
    if not (frame and DB.Settings().attach and targetFrame) then return end
    if not UnitExists("target") or targetFrame:IsVisible() then return end
    if InCombatLockdown() or GetTime() - lastSearch < 60 then return end
    lastSearch = GetTime()
    DB.FindTargetFrame(true)
    DB.Place()
end
ns.On("PLAYER_TARGET_CHANGED", function()
    if DB.Settings().attach and targetFrame and UnitExists("target") and not targetFrame:IsVisible() then
        ns.Debounce("qol-debuff-frame", 0.5, checkTargetFrame)
    end
    refreshNatives()
    DB.Update()
end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(3, function() if frame then DB.FindTargetFrame(true); DB.Place() end end) end)
ns.On("UNIT_AURA", function(_, unit) if unit == "target" then DB.Update() end end)
ns.On("PLAYER_REGEN_ENABLED", function() DB.Update() end)
ns.On("PLAYER_REGEN_DISABLED", function() DB.Update() end)
ns.On("UNIT_FLAGS", function(_, unit) if unit == "target" then DB.Update() end end)
ns.On("LG_MOVERS", function() DB.Update() end)
ns.On("LG_QOL", function(_, key) if key == "debuffs" then DB.Update() end end)
ns.On("SPELLS_CHANGED", function() if list then ns.Debounce("qol-debuff-names", 2, DB.Rebuild) end end)

ns.On("LG_READY", function()
    holder = ns.Movers.Anchor("qolDebuffs", L.QOL_DB_MOVER, { "TOPLEFT", "TOPLEFT", 270, -110 }, 200, 34, nil,
        { icon = "skull", scalable = true, settings = function() ns.Window.ShowSettings("qol", L.QOL_DB) end,
          onFollow = function() if ns.db then sizeHolder(); DB.Place() end end,
          preview = function(kit)
              local s = DB.Settings()
              local x = 0
              while x + s.size <= kit.w + 1 do
                  kit:Rect(x, 0, s.size, math.min(s.size, kit.h), "accentDim", 1)
                  x = x + s.size + s.gap
              end
          end })
    DB.Rebuild()
    create()
    sizeHolder()
    DB.Place()
    DB.Update()
end)

---------------------------------------------------------------------------
-- /lg test debuffs: what the game hands out about the target's debuffs
---------------------------------------------------------------------------
function DB.Diag()
    local function show(v)
        if hidden(v) then return "|cffff6060hidden|r" end
        return tostring(v)
    end
    local ok, ex = pcall(UnitExists, "target")
    ns.Print(("Target debuffs: exists %s, can attack %s, combat %s, reading with %s"):format(show(ok and ex),
        show(select(2, pcall(UnitCanAttack, "player", "target"))), tostring(Q.InCombat()),
        (reader() == readC and "C_UnitAuras") or (reader() == readOld and "UnitDebuff") or "nothing"))
    local read = reader()
    if not read then return end
    local n = 0
    for i = 1, 40 do
        local found, name, _, _, dur, exp, id = read(i)
        if found == false then break end
        n = n + 1
        if found == nil then ns.Print(("  %d: unreadable"):format(i)); break end
        local nm, sid = plain(name), plain(id)
        local g = (sid and byId and byId[sid]) or (type(nm) == "string" and byName and byName[nm:lower()])
        ns.Print(("  %d: %s (id %s) duration %s ends %s -> %s"):format(i, show(name), show(id), show(dur), show(exp),
            g and DB.Name(g) or "not tracked"))
    end
    if n == 0 then ns.Print("  no debuffs") end
    ns.Print("  auras secret now: " .. tostring(aurasSecret()))
    if C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID then
        DB.List()
        for id, g in pairs(byId) do
            local ok, a = pcall(C_UnitAuras.GetUnitAuraBySpellID, "target", id)
            if ok and a ~= nil then
                local e = (not hidden(a)) and a.expirationTime or nil
                ns.Print(("  by spell %d (%s): found, ends %s"):format(id, DB.Name(g), show(e)))
            end
        end
    end
    local nn = 0
    for _ in pairs(natives) do nn = nn + 1 end
    ns.Print(("  native lists: %s, %d made%s"):format(nativeAvailable() and "available" or "not available", nn,
        DB.nativeFailed and (", refused: " .. DB.nativeFailed) or ""))
    local tf = DB.TargetFrame()
    ns.Print("  target frame: " .. tostring(tf and tf.GetName and tf:GetName() or "none"))
end
