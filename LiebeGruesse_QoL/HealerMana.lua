-- Healer mana: one line per healer of the group – class icon, name, mana bar
-- and percent. Dead and offline healers are marked, healers out of range fade,
-- a drink icon with a slowly running border shows who drinks. Works while the game hides the values:
-- bar and percent take them as they are (the game draws them), states use the
-- game's "alpha from a hidden yes/no". Movable ("Move elements").
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local Mana = {}
ns.QoLMana = Mana

local DEFAULTS = { enabled = false, who = "role", names = "", onlyCombat = false,
    width = 230, rowH = 22, gap = 1, grow = "DOWN",
    barColor = { 0.105, 0.34, 0.66 }, classIcon = true, showName = true, showPct = true,
    drink = true, rangeFade = true, fadeAlpha = 0.6,
    -- drinking: border around the drink icon ("moving" = short lines running
    -- around the edge, "pulse" = a pulsing frame, "none" = the icon only)
    drinkStyle = "moving", drinkColor = { 1, 0.82, 0.25 }, drinkSpeed = 0.25, drinkLines = 8, drinkThick = 2,
    -- transparency of the bar and of the background (0 = invisible)
    barAlpha = 1, bgAlpha = 1,
    -- texts: place on the bar, size (0 = by the line height), offset
    namePos = "LEFT", nameSize = 0, nameX = 0, nameY = 0,
    pctPos = "RIGHT", pctSize = 0, pctX = 0, pctY = 0,
    -- a click on a line: a small menu that posts the healer's mana state to the group
    clickPost = true }
function Mana.Settings() return Q.Settings("mana", DEFAULTS) end

local plain = Q.Plain
local secret = function(v) return ns.IsSecret(v) end
-- the game's answer as it is (hidden values stay hidden: bars and alphas take them)
local function raw(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local HEALER_CLASSES = { PRIEST = true, DRUID = true, PALADIN = true, SHAMAN = true }
-- food and drink auras
Mana.DRINKS = { 430, 431, 432, 1133, 1135, 1137, 10250, 22734, 24355, 25696, 29007, 468767, 1226808, 1330734 }
local DRINK_ICON = 132794

---------------------------------------------------------------------------
-- Lines (also used by the preview in the settings)
---------------------------------------------------------------------------
local function interp(smooth)
    local e = Enum and Enum.StatusBarInterpolation
    if not e then return nil end
    return smooth and e.ExponentialEaseOut or e.Immediate
end
local function setBar(bar, minV, maxV, v, smooth)
    local i = interp(smooth)
    if not (i and pcall(bar.SetMinMaxValues, bar, minV, maxV, i)) then bar:SetMinMaxValues(minV, maxV) end
    if not (i and pcall(bar.SetValue, bar, v, i)) then bar:SetValue(v) end
end

-- running border: n short lines travel around the edge of the frame
-- (a line crossing a corner is drawn in two parts)
local function edgePart(tex, edge, s, e, w, h, th)
    tex:ClearAllPoints()
    local len = e - s
    if len <= 0.01 then tex:Hide(); return end
    if edge == 1 then tex:SetPoint("TOPLEFT", s, 0); tex:SetSize(len, th)
    elseif edge == 2 then tex:SetPoint("TOPRIGHT", 0, -s); tex:SetSize(th, len)
    elseif edge == 3 then tex:SetPoint("BOTTOMRIGHT", -s, 0); tex:SetSize(len, th)
    else tex:SetPoint("BOTTOMLEFT", 0, s); tex:SetSize(th, len) end
    tex:Show()
end
local function segment(a, b, pos, len, w, h, th)
    local edges = { w, h, w, h }
    local start = 0
    for i = 1, 4 do
        local stop = start + edges[i]
        if pos < stop or i == 4 then
            local e1 = math.min(pos + len, stop)
            edgePart(a, i, pos - start, e1 - start, w, h, th)
            local rest = pos + len - stop
            if rest > 0 then edgePart(b, i % 4 + 1, 0, math.min(rest, edges[i % 4 + 1]), w, h, th) else b:Hide() end
            return
        end
        start = stop
    end
end
local function runBorder(f, elapsed)
    local s = Mana.Settings()
    local w, h = f:GetWidth(), f:GetHeight()
    if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then return end
    f.phase = ((f.phase or 0) + (elapsed or 0) * (tonumber(s.drinkSpeed) or 0.25)) % 1
    local per = 2 * (w + h)
    local n = #f.lines
    local len = per / n * 0.45
    local th = math.max(1, tonumber(s.drinkThick) or 2)
    for i, l in ipairs(f.lines) do
        local pos = ((f.phase + (i - 1) / n) % 1) * per
        segment(l[1], l[2], pos, len, w, h, th)
    end
end
function Mana.StyleBorder(f)
    local s = Mana.Settings()
    local n = math.max(1, math.min(16, math.floor(tonumber(s.drinkLines) or 8)))
    local c = s.drinkColor or DEFAULTS.drinkColor
    for i = 1, math.max(n, #f.pool) do
        local l = f.pool[i]
        if not l and i <= n then
            l = { f:CreateTexture(nil, "OVERLAY"), f:CreateTexture(nil, "OVERLAY") }
            for _, t in ipairs(l) do t:SetTexture(Theme.WHITE) end
            f.pool[i] = l
        end
        if l then for _, t in ipairs(l) do t:SetVertexColor(c[1], c[2], c[3], 1); if i > n then t:Hide() end end end
    end
    f.lines = {}
    for i = 1, n do f.lines[i] = f.pool[i] end
    runBorder(f, 0)
end

local function cover(row, r, g, b, text, tr, tg, tb)
    local f = CreateFrame("Frame", nil, row)
    f:SetAllPoints()
    f:SetFrameLevel(row:GetFrameLevel() + 8)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetPoint("TOPLEFT", row.field, "TOPLEFT")
    f.bg:SetPoint("BOTTOMRIGHT", row.field, "BOTTOMRIGHT")
    f.bg:SetColorTexture(r, g, b, 1)
    f.name = f:CreateFontString(nil, "OVERLAY")
    f.text = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(f.text, Theme.Font(true), 12, "OUTLINE")
    Theme.SetFont(f.name, Theme.Font(true), 12, "OUTLINE")
    f.text:SetText(text)
    f.text:SetTextColor(tr, tg, tb, 1)
    f:SetAlpha(0)
    return f
end

function Mana.NewRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(0.015, 0.019, 0.026, 1)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.field = CreateFrame("Frame", nil, row)
    row.fieldBg = row.field:CreateTexture(nil, "BACKGROUND")
    row.fieldBg:SetAllPoints()
    row.fieldBg:SetColorTexture(0.035, 0.055, 0.084, 1)
    row.bar = CreateFrame("StatusBar", nil, row.field)
    row.bar:SetAllPoints()
    row.bar:SetStatusBarTexture(Theme.BarTexture())
    row.texts = CreateFrame("Frame", nil, row.field)
    row.texts:SetAllPoints()
    row.texts:SetFrameLevel(row.bar:GetFrameLevel() + 3)
    row.name = row.texts:CreateFontString(nil, "OVERLAY")
    row.name:SetWordWrap(false)
    row.pct = row.texts:CreateFontString(nil, "OVERLAY")
    row.pct:SetWordWrap(false)
    -- drinking: a drink icon over the class icon, with a running or pulsing border
    row.drink = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.drink:SetFrameLevel(row:GetFrameLevel() + 5)
    row.drink.tex = row.drink:CreateTexture(nil, "ARTWORK")
    row.drink.tex:SetAllPoints()
    row.drink.tex:SetTexture(DRINK_ICON)
    row.drink.tex:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    row.drink.run = CreateFrame("Frame", nil, row.drink)
    row.drink.run:SetAllPoints()
    row.drink.run.pool, row.drink.run.lines = {}, {}
    ns.OnUpdate(row.drink.run, "HealerMana.lua:162", runBorder)
    row.drink.anim = row.drink:CreateAnimationGroup()
    ns.Loop(row.drink.anim, "BOUNCE", "HealerMana.lua:164")
    local a = row.drink.anim:CreateAnimation("Alpha")
    a:SetFromAlpha(1); a:SetToAlpha(0.45); a:SetDuration(0.5)
    row.drink:Hide()
    -- click: post "mana low / good / drinking / OOM" or the percent to the group
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and Mana.Settings().clickPost and self.unit then Mana.PostMenu(self) end
    end)
    row:SetScript("OnEnter", function(self)
        if not Mana.Settings().clickPost or not self.who then return end
        UI.Tooltip(self, self.who, { L.QOL_MANA_CLICK_TIP })
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.dead = cover(row, 0, 0, 0, DEAD or "Dead", 1, 0.25, 0.25)
    row.offline = cover(row, 0.21, 0.23, 0.25, PLAYER_OFFLINE or "Offline", 0.94, 0.96, 0.99)
    return row
end

-- size, colours, texts of a line from the settings
function Mana.StyleRow(row)
    local s = Mana.Settings()
    local h = s.rowH
    row:SetHeight(h)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", 1, 0)
    row.icon:SetSize(h, h)
    row.icon:SetShown(s.classIcon)
    row.field:ClearAllPoints()
    if s.classIcon then row.field:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 2, 0) else row.field:SetPoint("TOPLEFT", 1, 0) end
    row.field:SetPoint("BOTTOMRIGHT", -1, 0)
    local c = s.barColor
    local ba, bga = tonumber(s.barAlpha) or 1, tonumber(s.bgAlpha) or 1
    row.bar:SetStatusBarColor(c[1], c[2], c[3], ba)
    row.bg:SetColorTexture(0.015, 0.019, 0.026, bga)
    row.fieldBg:SetColorTexture(0.035, 0.055, 0.084, bga)
    local auto = math.max(9, math.floor(h * 0.6))
    local ns1 = (tonumber(s.nameSize) or 0) > 0 and s.nameSize or auto
    local ps = (tonumber(s.pctSize) or 0) > 0 and s.pctSize or math.max(9, auto - 1)
    Q.Font(row.name, s, "name", ns1, Mana.NameColor(row))
    if not Q.Font(row.pct, s, "pct", ps) then row.pct:SetTextColor(1, 1, 1) end
    Q.PlaceText(row.name, row.field, s.namePos, s.nameX, s.nameY, 6)
    Q.PlaceText(row.pct, row.field, s.pctPos, s.pctX, s.pctY, 6)
    row.name:SetShown(s.showName)
    row.pct:SetShown(s.showPct)
    row.drink:ClearAllPoints()
    if s.classIcon then row.drink:SetAllPoints(row.icon) else row.drink:SetPoint("LEFT", row.field, "LEFT", 1, 0); row.drink:SetSize(h, h) end
    -- border of the drink icon
    local style, dc = s.drinkStyle or "moving", s.drinkColor or DEFAULTS.drinkColor
    if style == "pulse" then
        row.drink:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = math.max(1, tonumber(s.drinkThick) or 2) })
        row.drink:SetBackdropBorderColor(dc[1], dc[2], dc[3], 1)
    else
        row.drink:SetBackdrop(nil)
    end
    row.drink.run:SetShown(style == "moving")
    if style == "moving" then Mana.StyleBorder(row.drink.run) end
    if row.drinking then
        if style == "pulse" then row.drink.anim:Play() else row.drink.anim:Stop(); row.drink:SetAlpha(1) end
    end
    for _, f in ipairs({ row.dead, row.offline }) do
        Q.Font(f.text, s, "pct", ps)
        Q.PlaceText(f.text, row.field, s.pctPos, s.pctX, s.pctY, 6)
        Q.Font(f.name, s, "name", ns1, Mana.NameColor(row))
        Q.PlaceText(f.name, row.field, s.namePos, s.nameX, s.nameY, 6)
        f.name:SetShown(s.showName)
    end
end

-- the name's class colour (r, g, b) of a row
function Mana.NameColor(row)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class or ""]
    return c and c.r or 0.86, c and c.g or 0.88, c and c.b or 0.9
end
-- the group channel (raid, party; nothing alone)
local function groupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end
-- msgKey: one of the editable texts (Messages: manaPct, manaLow …); without {player} / {first}
-- in it the healer's name goes in front (not for yourself)
function Mana.Post(row, msgKey)
    local ch = groupChannel()
    local me = row.unit == "player" or plain(ns.Call(UnitIsUnit, row.unit, "player"))
    local template = ns.Messages.Get(msgKey)
    local named = template:find("{player}", 1, true) or template:find("{first}", 1, true)
    local text = ns.Messages.Fill(template, { mana = row.pctValue and math.floor(row.pctValue + 0.5) or "?", player = row.who or "?" })
    local msg = (me or named) and text or ((row.who or "?") .. ": " .. text)
    if not ch then ns.Print(msg); return end
    local ok = pcall(SendChatMessage, msg, ch)
    if not ok then ns.Print(msg) end
end
Mana.MESSAGES = { "manaPct", "manaLow", "manaGood", "manaDrink", "manaOom" }
function Mana.PostMenu(row)
    local entries = { { title = row.who or "" } }
    if row.pctValue then
        entries[#entries + 1] = { text = L.QOL_MANA_POST_PCT:format(row.pctValue), func = function() Mana.Post(row, "manaPct") end }
    end
    for _, key in ipairs({ "LOW", "GOOD", "DRINK", "OOM" }) do
        local msgKey = "mana" .. key:sub(1, 1) .. key:sub(2):lower()
        entries[#entries + 1] = { text = L["QOL_MANA_POST_" .. key], func = function() Mana.Post(row, msgKey) end }
    end
    UI.ContextMenu(entries)
end

function Mana.Identify(row, name, class)
    row.class = class
    row.who = name
    local s = Mana.Settings()
    for _, fs in ipairs({ row.name, row.dead.name, row.offline.name }) do
        fs:SetText(name or "")
        -- class colour unless switched off in the name's "⋮" (then its own colour)
        if s.nameClass ~= false then fs:SetTextColor(Mana.NameColor(row))
        else local c = s.nameColor or { 1, 1, 1 }; fs:SetTextColor(c[1], c[2], c[3]) end
    end
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class or ""]
    if coords then
        row.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        local l, rr, t, bt = coords[1], coords[2], coords[3], coords[4]
        local dx, dy = (rr - l) * 0.115, (bt - t) * 0.115
        row.icon:SetTexCoord(l + dx, rr - dx, t + dy, bt - dy)
    else
        row.icon:SetTexture(134400)
        ns.Theme.Crop(row.icon)
    end
end

function Mana.SetDrink(row, on)
    on = on and Mana.Settings().drink or false
    if on == (row.drinking or false) then return end
    row.drinking = on
    if on then
        row.drink:Show()
        if (Mana.Settings().drinkStyle or "moving") == "pulse" then row.drink.anim:Play() end
    else
        row.drink.anim:Stop(); row.drink:Hide()
    end
end

-- yes / no that may be hidden: the game sets the alpha from it
local function alphaFrom(frame, flag, yes, no, unknown)
    if (secret(flag) or type(flag) == "boolean") and frame.SetAlphaFromBoolean then
        frame:SetAlphaFromBoolean(flag, yes, no)
    elseif type(flag) == "boolean" then
        frame:SetAlpha(flag and yes or no)
    else
        frame:SetAlpha(unknown)
    end
end

-- sample lines: full, drinking, out of range, offline, dead
Mana.SAMPLES = {
    { "Lumina", "DRUID", 82 }, { "Brakka", "PRIEST", 34, "drink" }, { "Seraphel", "SHAMAN", 61, "range" },
    { "Torvin", "PALADIN", 0, "offline" }, { "Mirela", "PRIEST", 0, "dead" },
}
function Mana.PaintSample(row, sample)
    local s = Mana.Settings()
    Mana.StyleRow(row)
    Mana.Identify(row, sample[1], sample[2])
    setBar(row.bar, 0, 100, sample[3], false)
    row.pct:SetText(("%d%%"):format(sample[3]))
    row:SetAlpha(sample[4] == "range" and s.rangeFade and s.fadeAlpha or 1)
    row.dead:SetAlpha(sample[4] == "dead" and 1 or 0)
    row.offline:SetAlpha(sample[4] == "offline" and 1 or 0)
    Mana.SetDrink(row, sample[4] == "drink")
end

-- height of n lines
function Mana.Height(n)
    local s = Mana.Settings()
    n = math.max(1, n)
    return n * s.rowH + (n - 1) * s.gap
end

---------------------------------------------------------------------------
-- The group
---------------------------------------------------------------------------
local frame, holder
local rows, byUnit = {}, {}
local last = {}   -- [guid or name] = { name, class }: healers stay listed while offline

local function row(i)
    if not rows[i] then rows[i] = Mana.NewRow(frame) end
    return rows[i]
end
function Mana.Rows() return rows end

local function isHealer(unit, key)
    local s = Mana.Settings()
    if s.who == "names" then
        local n = plain(ns.Call(UnitName, unit))
        local set = Q.NameSet(s.names)
        return n ~= nil and set ~= nil and set[n:lower()] == true
    end
    if s.who == "classes" then
        local _, class = ns.Call(UnitClass, unit)
        class = plain(class)
        if class then return HEALER_CLASSES[class] == true end
        return key ~= nil and last[key] ~= nil
    end
    local role = plain(ns.Call(UnitGroupRolesAssigned, unit))
    if role == "HEALER" then return true end
    -- a healer who went offline keeps the line
    if key and last[key] and role ~= nil and role ~= "NONE" then return false end
    return key ~= nil and last[key] ~= nil and plain(ns.Call(UnitIsConnected, unit)) == false
end

local function updatePower(r)
    local unit = r.unit
    local max, cur = raw(UnitPowerMax, unit, MANA), raw(UnitPower, unit, MANA)
    -- the game may hand both out hidden: the bar takes them as they are
    if not secret(max) and (type(max) ~= "number" or max <= 0) or not secret(cur) and type(cur) ~= "number" then
        setBar(r.bar, 0, 1, 0, false)
        r.hasPower = false
        r.pct:SetText("")
        return
    end
    setBar(r.bar, 0, max, cur, r.hasPower)
    r.hasPower = true
    local pct
    if UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100 then
        local ok, p = pcall(UnitPowerPercent, unit, MANA, false, CurveConstants.ScaleTo100)
        if ok then pct = p end
    end
    if pct == nil and ns.Num(max) and ns.Num(cur) then pct = cur / max * 100 end
    if pct ~= nil and (secret(pct) or type(pct) == "number") then
        r.pctValue = not secret(pct) and math.floor(pct + 0.5) or nil
        if not secret(pct) then r.pct:SetText(("%.0f%%"):format(pct))
        elseif not pcall(r.pct.SetFormattedText, r.pct, "%.0f%%", pct) then r.pct:SetText("") end
    else
        r.pct:SetText("")
    end
end

local function updateStatus(r)
    alphaFrom(r.dead, raw(UnitIsDeadOrGhost, r.unit), 1, 0, 0)
    alphaFrom(r.offline, raw(UnitIsConnected, r.unit), 0, 1, 0)
end

local function updateRange(r)
    local s = Mana.Settings()
    local unit = r.unit
    if not s.rangeFade or unit == "player" or plain(ns.Call(UnitIsUnit, unit, "player")) then r:SetAlpha(1); return end
    local fade = s.fadeAlpha
    local visible = raw(UnitIsVisible, unit)
    if not secret(visible) and visible == false then r:SetAlpha(fade); return end
    if not UnitInRange then r:SetAlpha(1); return end
    local ok, inside, checked = pcall(UnitInRange, unit)
    if not ok then r:SetAlpha(1); return end
    if not secret(checked) and checked ~= true then r:SetAlpha(fade); return end
    if secret(checked) and r.SetAlphaFromBoolean then
        local alpha = fade
        if (secret(inside) or type(inside) == "boolean") and C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean then
            local okE, v = pcall(C_CurveUtil.EvaluateColorValueFromBoolean, inside, 1, fade)
            if okE then alpha = v end
        end
        r:SetAlphaFromBoolean(checked, alpha, fade)
        return
    end
    alphaFrom(r, inside, 1, fade, fade)
end

local function readable(a)
    return a ~= nil and not secret(a) and type(a) == "table" and not (issecrettable and issecrettable(a))
end
local function drinking(unit)
    local get = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
    if not get then return false end
    for _, id in ipairs(Mana.DRINKS) do
        local hiddenSpell = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret and ns.Call(C_Secrets.ShouldSpellAuraBeSecret, id)
        if hiddenSpell ~= true then
            local ok, a = pcall(get, unit, id)
            if ok and readable(a) then return true end
        end
    end
    return false
end

local function shown()
    local s = Mana.Settings()
    if Q.Sample("mana") then return true end
    if not s.enabled or not IsInGroup() then return false end
    if s.onlyCombat and not Q.InCombat() then return false end
    return true
end

local function sizeFrame(n)
    local s = Mana.Settings()
    frame:SetSize(s.width, Mana.Height(n))
    if holder then holder:SetSize(s.width, Mana.Height(math.max(n, 3))) end
end

local function place(r, i)
    local s = Mana.Settings()
    r:ClearAllPoints()
    local off = (i - 1) * (s.rowH + s.gap)
    if s.grow == "UP" then
        r:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, off)
        r:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, off)
    else
        r:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -off)
        r:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -off)
    end
end

-- mana / energy changes are the most frequent events of a raid: they are only
-- listened to while a line is shown (not at all with the display off)
local powerFrame = CreateFrame("Frame")
local POWER_EVENTS = { "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local powerOn = false
local function watchPower()
    local want = next(byUnit) ~= nil
    if want == powerOn then return end
    powerOn = want
    for _, e in ipairs(POWER_EVENTS) do
        if want then powerFrame:RegisterEvent(e) else powerFrame:UnregisterEvent(e) end
    end
end
Mana.PowerWatched = function() return powerOn end   -- (tests)
Mana.powerFrame = powerFrame

function Mana.Roster()
    if not frame then return end
    wipe(byUnit)
    if not shown() then
        for _, r in ipairs(rows) do Mana.SetDrink(r, false); r:Hide(); r.unit = nil end
        frame:Hide()
        watchPower()
        return
    end
    local used = 0
    if Q.Sample("mana") then
        for i, sample in ipairs(Mana.SAMPLES) do
            local r = row(i)
            r.unit = nil
            Mana.PaintSample(r, sample)
            place(r, i)
            r:Show()
        end
        used = #Mana.SAMPLES
    else
        local now = {}
        local function add(unit)
            local guid, name = ns.Call(UnitGUID, unit), ns.Call(UnitName, unit)
            local key = plain(guid) or plain(name)
            if not isHealer(unit, key) then return end
            used = used + 1
            local r = row(used)
            if r.unit ~= unit or r.key ~= key then r.hasPower = false end
            r.unit, r.key = unit, key
            byUnit[unit] = r
            local _, class = ns.Call(UnitClass, unit)
            class = plain(class) or (key and last[key] and last[key].class)
            name = plain(name) or (key and last[key] and last[key].name) or UNKNOWNOBJECT or "?"
            if key then now[key] = { name = name, class = class } end
            Mana.StyleRow(r)
            Mana.Identify(r, name, class)
            updateStatus(r)
            updateRange(r)
            updatePower(r)
            Mana.SetDrink(r, drinking(unit))
            place(r, used)
            r:Show()
        end
        if IsInRaid() then
            for i = 1, GetNumGroupMembers() do add("raid" .. i) end
        else
            add("player")
            for i = 1, GetNumSubgroupMembers() do add("party" .. i) end
        end
        last = now
    end
    for i = used + 1, #rows do Mana.SetDrink(rows[i], false); rows[i]:Hide(); rows[i].unit = nil end
    sizeFrame(used)
    frame:SetShown(used > 0)
    watchPower()
end

local function refresh() ns.Debounce("qol-mana", 0.1, Mana.Roster) end
Mana.Refresh = refresh

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseHealerMana", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:Hide()
    -- range every half second while lines are shown
    local acc = 0
    ns.OnUpdate(frame, "HealerMana.lua:490", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.5 then return end
        acc = 0
        for _, r in pairs(byUnit) do updateRange(r) end
    end)
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("qolMana", frame) end
end

for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END", "ZONE_CHANGED_NEW_AREA", "UNIT_NAME_UPDATE" }) do
    ns.On(e, refresh)
end
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(1, refresh) end)
local function unitEvent(fn)
    return function(_, unit)
        if secret(unit) or type(unit) ~= "string" then return end
        local r = byUnit[unit]
        if r then fn(r, unit) end
    end
end
local onPower = unitEvent(function(r) updatePower(r) end)
powerFrame:SetScript("OnEvent", function(_, event, unit) ns.Safe(onPower, event, unit) end)
ns.On("UNIT_AURA", unitEvent(function(r, unit) Mana.SetDrink(r, drinking(unit)) end))
ns.On("UNIT_HEALTH", unitEvent(function(r) updateStatus(r) end))
ns.On("UNIT_CONNECTION", unitEvent(function(r, unit) updateStatus(r); updateRange(r); updatePower(r); Mana.SetDrink(r, drinking(unit)) end))
ns.On("UNIT_FLAGS", unitEvent(function(r) updateStatus(r); updateRange(r) end))
ns.On("UNIT_IN_RANGE_UPDATE", unitEvent(function(r) updateRange(r) end))
ns.On("UNIT_PHASE", unitEvent(function(r) updateRange(r) end))
ns.On("LG_MOVERS", refresh)
ns.On("LG_QOL", function(_, key) if key == "mana" then Mana.Roster() end end)

ns.On("LG_READY", function()
    local s = Mana.Settings()
    holder = ns.Movers.Anchor("qolMana", L.QOL_MANA_MOVER, { "TOPLEFT", "TOPLEFT", 20, -320 }, s.width, Mana.Height(3), nil,
        { icon = "sparkles", scalable = true, settings = function() ns.Window.ShowSettings("qol", L.QOL_MANA) end,
          preview = function(kit)
              local st = Mana.Settings()
              local h = math.min(kit.h / 3, st.rowH)
              for i = 0, 2 do kit:Rect(0, i * (h + 1), kit.w * (0.85 - i * 0.25), h, "accentDim", 1) end
          end })
    create()
    refresh()
end)
