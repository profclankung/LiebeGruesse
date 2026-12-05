-- Quality of life › Reactive: Overpower, Revenge, Riposte, Execute … as an icon
-- on the nameplate (Overpower: of the mob that dodged) and / or on the screen,
-- with a proc texture round the middle of the screen, glow, countdown, text and
-- sound. Each of the three is switched and set on its own, per spell too.
--
-- When a spell is up, worked out from:
--   * "usable": the game's own answer (C_Spell.IsSpellUsable – readable in
--     combat on Forever); Victory Rush, Riposte, Counterattack, Mongoose Bite,
--     any spell added by hand
--   * "overpower": the warrior's Overpower opening is his combo point (1 for
--     5 s after a dodge). UNIT_COMBAT reports "DODGE" on the dodging mob's
--     nameplate a moment before or after the point (seen in game: up to
--     ~0.5 s before, up to ~1 s after); the dodge nearest the point names the
--     mob, the target wins a tie, the target is the guess until one comes
--   * "revenge": the player's own block, dodge or parry (UNIT_COMBAT player)
--   * "below20": Execute, Hammer of Wrath – the target's health is hidden, so
--     the game draws it: the icon's opacity comes from a "below 20 %" curve
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local SP = {}
ns.QoLReactive = SP
local KEY = "reactive"

local OVERLAY_DIR = "Interface\\SpellActivationOverlay\\"
-- proc textures of the game (pick one per entry; the preview shows how it looks)
SP.TEXTURES = { "GenericArc_01", "GenericArc_02", "GenericArc_03", "GenericArc_04", "GenericArc_05", "GenericArc_06",
    "GenericTop_01", "GenericTop_02", "Arcane_Missiles", "Art_of_War", "Backlash", "Blood_Surge", "Brain_Freeze",
    "Daybreak", "Feral_OmenOfClarity", "Frozen_Fingers", "Hot_Streak", "Imp_Empowerment", "Killing_Machine",
    "Lock_and_Load", "Maelstrom_Weapon", "Molten_Core", "Natures_Grace", "Nightfall", "Rime", "Serendipity",
    "Shooting_Stars", "Sudden_Death", "Sudden_Doom", "Surge_of_Light", "Sword_and_Board" }
SP.OVERLAY_POS = { "LEFT", "RIGHT", "SIDES", "TOP", "BOTTOM" }
function SP.TexturePath(name)
    if type(name) == "number" then return name end
    name = tostring(name or "")
    if name:find("[\\/]") then return name end
    return OVERLAY_DIR .. name
end

---------------------------------------------------------------------------
-- The suggestions per class: ids are the ranks of the ability (highest first)
---------------------------------------------------------------------------
SP.CATALOG = {
    { key = "overpower", class = "WARRIOR", ids = { 11585, 11584, 7887, 7384 }, trigger = "overpower", dur = 5,
      stances = { battle = true, berserker = true }, overlay = { tex = "Sudden_Death", pos = "SIDES" } },
    { key = "revenge", class = "WARRIOR", ids = { 25288, 11601, 11600, 7379, 6574, 6572 }, trigger = "revenge", dur = 5,
      stances = { defensive = true }, overlay = { tex = "Sword_and_Board", pos = "SIDES" } },
    { key = "victoryrush", class = "WARRIOR", ids = { 402927 }, trigger = "usable", dur = 20,
      overlay = { tex = "Blood_Surge", pos = "TOP" } },
    { key = "execute", class = "WARRIOR", ids = { 20662, 20661, 20660, 20658, 5308 }, trigger = "below20", on = false,
      stances = { battle = true, berserker = true }, overlay = { tex = "GenericTop_01", pos = "TOP", on = false } },
    { key = "riposte", class = "ROGUE", ids = { 14251 }, trigger = "usable", dur = 5,
      overlay = { tex = "GenericArc_02", pos = "SIDES" } },
    { key = "counterattack", class = "HUNTER", ids = { 20910, 20909, 1242634, 19306 }, trigger = "usable", dur = 5,
      overlay = { tex = "GenericArc_06", pos = "SIDES" } },
    { key = "mongoose", class = "HUNTER", ids = { 14271, 14270, 14269, 1495 }, trigger = "usable", dur = 5,
      overlay = { tex = "Lock_and_Load", pos = "SIDES" } },
    { key = "hammerofwrath", class = "PALADIN", ids = { 24239, 24274, 24275 }, trigger = "below20",
      overlay = { tex = "Daybreak", pos = "TOP", on = false } },
}
SP.BY_KEY = {}
for _, c in ipairs(SP.CATALOG) do SP.BY_KEY[c.key] = c end
SP.STANCES = { { key = "battle", spell = 2457 }, { key = "defensive", spell = 71 }, { key = "berserker", spell = 2458 } }
local STANCE_OF = { [2457] = "battle", [71] = "defensive", [2458] = "berserker" }

local GLOW_DEFAULT = { style = "pixel", mode = "default" }
local DEFAULTS = { enabled = false, onlyCombat = false, sound = "none",
    -- the icon on the nameplate (and the screen when the mob has none)
    plateSize = 32, plateSide = "TOP", plateX = 0, plateY = 4, fallback = true,
    -- icons on the screen (spells with "Screen icon" on)
    size = 44, gap = 6, grow = "RIGHT",
    -- on every icon
    countdown = true, timeSize = 0, names = false,
    -- proc textures: how far from the middle, how big, how strong, pulsing
    overlayDist = 150, overlayScale = 1, overlayAlpha = 0.85, overlayPulse = true,
    entries = {}, seeded = {} }

local function copy(v)
    if type(v) ~= "table" then return v end
    local c = {}
    for k, x in pairs(v) do c[k] = copy(x) end
    return c
end

function SP.MyClass()
    local _, c = ns.Call(UnitClass, "player")
    return c
end

-- a new entry from the catalogue
-- plate / screen: its icon on the nameplate, on the screen; overlay: its proc texture
function SP.FromCatalog(c)
    return { key = c.key, preset = c.key, ids = copy(c.ids), trigger = c.trigger or "usable", dur = c.dur,
        on = c.on ~= false, plate = true, screen = false, stances = copy(c.stances),
        overlay = c.overlay and copy(c.overlay) or { tex = "GenericArc_01", pos = "SIDES", on = false },
        text = "", sound = nil }
end

local checked
function SP.Settings()
    local s = Q.Settings(KEY, DEFAULTS)
    if checked ~= s then
        checked = s
        if type(s.entries) ~= "table" then s.entries = {} end
        for i = #s.entries, 1, -1 do
            local e = s.entries[i]
            if type(e) ~= "table" or type(e.ids) ~= "table" or not e.key then table.remove(s.entries, i) end
        end
        if type(s.seeded) ~= "table" then s.seeded = {} end
    end
    -- the presets of the class, once per class (deleted ones stay deleted)
    local class = SP.MyClass()
    if class and not s.seeded[class] then
        s.seeded[class] = true
        for _, c in ipairs(SP.CATALOG) do
            if c.class == class and not SP.Entry(c.key, s) then s.entries[#s.entries + 1] = SP.FromCatalog(c) end
        end
    end
    return s
end
SP.GlowGet, SP.GlowSet = ns.Glows.Store(function() return SP.Settings() end, "glow", GLOW_DEFAULT)

function SP.Entry(key, s)
    for _, e in ipairs((s or SP.Settings()).entries) do if e.key == key then return e end end
end
function SP.Entries() return SP.Settings().entries end
-- the presets of the class not in the list (deleted ones), to put back
function SP.Missing()
    local out = {}
    local class = SP.MyClass()
    for _, c in ipairs(SP.CATALOG) do
        if c.class == class and not SP.Entry(c.key) then out[#out + 1] = c end
    end
    return out
end
function SP.Restore(key)
    local c = SP.BY_KEY[key]
    if not c or SP.Entry(key) then return false end
    local s = SP.Settings()
    s.entries[#s.entries + 1] = SP.FromCatalog(c)
    SP.Changed()
    return true
end
function SP.Remove(key)
    local s = SP.Settings()
    for i, e in ipairs(s.entries) do
        if e.key == key then table.remove(s.entries, i); SP.Changed(); return true end
    end
    return false
end
function SP.Move(from, to)
    local list = SP.Settings().entries
    local e = table.remove(list, from)
    if e then table.insert(list, math.max(1, math.min(#list + 1, to)), e); SP.Changed() end
end

-- the spell id behind a text: a spell link, an id, or a name the game knows
function SP.ParseSpell(text)
    if type(text) == "number" then return text end
    text = tostring(text or "")
    local id = tonumber(text:match("|Hspell:(%d+)")) or tonumber(text:match("^%s*(%d+)%s*$"))
    if id then return id end
    local name = text:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = ns.Call(C_Spell.GetSpellInfo, name)
        if type(info) == "table" and ns.Num(info.spellID) then return info.spellID end
    end
    if GetSpellInfo then
        local id2 = select(7, ns.Call(GetSpellInfo, name))
        if ns.Num(id2) then return id2 end
    end
    return nil
end
-- an own entry: shows while the game calls it usable
function SP.Add(text)
    local id = SP.ParseSpell(text)
    if not id then return nil, L.RX_ADD_UNKNOWN end
    local s = SP.Settings()
    local key = "r" .. id
    if SP.Entry(key) then return nil, L.RX_ADD_EXISTS end
    s.entries[#s.entries + 1] = { key = key, ids = { id }, name = Q.SpellName(id), trigger = "usable", dur = 5,
        on = true, plate = true, screen = false, overlay = { tex = "GenericArc_01", pos = "SIDES", on = false }, text = "" }
    SP.Changed()
    return key
end
-- the spell on the cursor (picked up in the spellbook)
function SP.CursorSpell()
    local kind, a, b, c = ns.Call(GetCursorInfo)
    if kind ~= "spell" then return nil end
    -- (slot, book, spell id) in the classic API; the id is the last number
    for _, v in ipairs({ c, b, a }) do if ns.Num(v) and v > 0 and Q.SpellName(v) then return v end end
    return nil
end

function SP.Title(e)
    if e.name and e.name ~= "" then return e.name end
    for _, id in ipairs(e.ids or {}) do
        local n = Q.SpellName(id)
        if n then return n end
    end
    -- the game does not know it (yet): the suggestion's own name
    if e.preset and L["RX_N_" .. e.preset:upper()] then return L["RX_N_" .. e.preset:upper()] end
    return "#" .. tostring(e.ids and e.ids[1] or "?")
end
function SP.Icon(e)
    for _, id in ipairs(e.ids or {}) do
        local icon = Q.SpellIcon(id)
        if icon then return icon end
    end
    return 134400
end

---------------------------------------------------------------------------
-- Game answers (never a secret value)
---------------------------------------------------------------------------
local function known(id)
    if IsPlayerSpell and ns.Call(IsPlayerSpell, id) == true then return true end
    if IsSpellKnown and ns.Call(IsSpellKnown, id) == true then return true end
    return false
end
-- the highest rank the player knows (cached until the spells change)
local rankOf = {}
function SP.KnownID(e)
    local c = rankOf[e]
    if c ~= nil then return c or nil end
    for _, id in ipairs(e.ids or {}) do
        if known(id) then rankOf[e] = id; return id end
    end
    rankOf[e] = false
    return nil
end
-- usable, short on power only (the game's own answer – action buttons turn blue)
function SP.Usable(id)
    if not id then return false, false end
    local usable, noPower
    if C_Spell and C_Spell.IsSpellUsable then usable, noPower = ns.Call(C_Spell.IsSpellUsable, id)
    elseif IsUsableSpell then usable, noPower = ns.Call(IsUsableSpell, id) end
    return usable == true, noPower == true
end
-- start, duration of the spell's own cooldown (not the global one); nil when ready or unknown
function SP.Cooldown(id)
    if not (id and C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local info = ns.Call(C_Spell.GetSpellCooldown, id)
    if type(info) ~= "table" then return nil end
    if info.isOnGCD == true then return nil end
    local st, dur = info.startTime, info.duration
    if ns.Num(st) and ns.Num(dur) and dur > 1.6 and st > 0 then return st, dur end
    return nil
end
function SP.Stance()
    if not GetNumShapeshiftForms then return nil end
    for i = 1, (ns.Call(GetNumShapeshiftForms) or 0) do
        local _, active, _, spell = ns.Call(GetShapeshiftFormInfo, i)
        if active == true then return STANCE_OF[spell or 0] end
    end
    return nil
end
local function stanceOK(e)
    if type(e.stances) ~= "table" or next(e.stances) == nil then return true end
    if SP.MyClass() ~= "WARRIOR" then return true end
    local st = SP.Stance()
    return st == nil or e.stances[st] == true
end
SP.StanceOK = stanceOK
local function readCP()
    local v = ns.Call(UnitPower, "player", 4)
    return ns.Num(v) and v or nil
end
SP.ReadCP = readCP
local function plain(fn, ...) return Q.Plain(ns.Call(fn, ...)) end
local function guidOf(unit) local g = plain(UnitGUID, unit); return type(g) == "string" and g or nil end
SP.GuidOf = guidOf
-- the nameplate frame of a unit (nil when it has none or the game locks it)
function SP.Plate(unit)
    if not (unit and C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or type(plate) ~= "table" then return nil end
    if plate.IsForbidden and plate:IsForbidden() then return nil end
    return plate
end
-- the visible health bar of a nameplate (the game's or a nameplate addon's): the
-- widest shown status bar inside it. Icons and points sit on it, not on the
-- invisible frame round it; the page's preview copies its look.
local barOf = setmetatable({}, { __mode = "k" })
function SP.PlateBar(plate)
    if not plate then return nil end
    local c = barOf[plate]
    if c then
        local ok, vis = pcall(c.IsVisible, c)
        if ok and vis == true then return c end
    end
    local best, bestW = nil, 0
    local function walk(fr, depth)
        if depth > 6 or not fr.GetChildren then return end
        for _, ch in ipairs({ fr:GetChildren() }) do
            local okT, kind = pcall(ch.GetObjectType, ch)
            if okT and kind == "StatusBar" then
                local okV, vis = pcall(ch.IsVisible, ch)
                local okW, w = pcall(ch.GetWidth, ch)
                if okV and vis == true and okW and ns.Num(w) and w > bestW then best, bestW = ch, w end
            end
            walk(ch, depth + 1)
        end
    end
    pcall(walk, plate, 0)
    barOf[plate] = best
    return best
end
-- where on a nameplate things are placed: its health bar, else the plate
function SP.PlateAnchor(plate) return SP.PlateBar(plate) or plate end
-- the look of your target's nameplate: { w, h, tex, r, g, b } or nil (no target / no bar)
function SP.PlateLook()
    local bar = SP.PlateBar(SP.Plate("target"))
    if not bar then return nil end
    local look = {}
    local okW, w = pcall(bar.GetWidth, bar)
    local okH, h = pcall(bar.GetHeight, bar)
    if okW and ns.Num(w) then look.w = math.max(60, math.min(220, w)) end
    if okH and ns.Num(h) then look.h = math.max(4, math.min(30, h)) end
    local tex = bar.GetStatusBarTexture and select(2, pcall(bar.GetStatusBarTexture, bar))
    if type(tex) == "table" and tex.GetTexture then
        local ok, path = pcall(tex.GetTexture, tex)
        if ok and path ~= nil and not ns.IsSecret(path) then look.tex = path end
    end
    local ok, r, g, b = pcall(bar.GetStatusBarColor, bar)
    if ok and ns.Num(r) and ns.Num(g) and ns.Num(b) then look.r, look.g, look.b = r, g, b end
    return look
end

-- the nameplate unit of a guid (nameplate1..40)
function SP.TokenOf(guid)
    if not guid then return nil end
    for i = 1, 40 do
        local t = "nameplate" .. i
        if guidOf(t) == guid then return t end
    end
    return nil
end

---------------------------------------------------------------------------
-- State per entry: st[key] = { active, untilT, unit (nameplate unit), since }
---------------------------------------------------------------------------
local st = {}
SP.state = st
local function S(e) local x = st[e.key]; if not x then x = {}; st[e.key] = x end; return x end
local paint   -- (below)

local function open(e, dur, unit)
    local x = S(e)
    local now = GetTime()
    local was = x.active
    x.active, x.since = true, was and x.since or now
    x.untilT = dur and (now + dur) or nil
    if unit ~= nil then x.unit = unit end
    if not was then x.fresh = true end
end
local function close(e)
    local x = S(e)
    x.active, x.untilT, x.unit, x.fresh = false, nil, nil, nil
end
SP.Open, SP.Close = open, close

-- Overpower: which mob dodged (only the last one counts)
local OP_BEFORE, OP_AFTER = 0.5, 1.0
local dodges = {}         -- { t, guid, unit, target }
local op = { gained = -math.huge, guid = nil, unit = nil, sure = false, cp = 0, hiddenAt = -math.huge, targetDodge = -math.huge }
SP.op = op
local function opEntries(fn)
    for _, e in ipairs(SP.Entries()) do if e.on and e.trigger == "overpower" then fn(e) end end
end
local function useDodge(d)
    op.guid, op.unit, op.sure = d.guid, d.unit, d.target
    opEntries(function(e) if S(e).active then S(e).unit = d.unit end end)
end
local function opGained()
    local now = GetTime()
    op.gained = now
    op.sure = false
    op.guid = guidOf("target")
    op.unit = op.guid and (SP.TokenOf(op.guid)) or nil
    local match
    for _, d in ipairs(dodges) do
        if now - d.t <= OP_BEFORE and (not match or d.target or not match.target) then match = d end
    end
    if match then useDodge(match) end
    opEntries(function(e) open(e, e.dur or 5, op.unit or false) end)
end
function SP.OnDodge(unit)
    local now = GetTime()
    local isTarget = unit == "target" or ns.Call(UnitIsUnit, unit, "target") == true
    local g = guidOf(unit)
    local token = unit ~= "target" and unit or (g and SP.TokenOf(g)) or nil
    local d = { t = now, guid = g, unit = token, target = isTarget }
    while dodges[1] and now - dodges[1].t > OP_BEFORE do table.remove(dodges, 1) end
    dodges[#dodges + 1] = d
    if now - op.gained <= OP_AFTER and not op.sure then useDodge(d) end
    if isTarget then
        op.targetDodge = now
        -- combo points hidden: a change shortly before counts with this dodge
        if now - op.hiddenAt <= OP_AFTER then opGained() end
    end
    paint()
end
function SP.OnComboChange()
    local v = readCP()
    if v == nil then
        op.hiddenAt = GetTime()
        if GetTime() - op.targetDodge <= OP_AFTER then opGained(); paint() end
        return
    end
    local gained = v > (op.cp or 0)
    op.cp = v
    if gained then opGained()
    elseif v == 0 then opEntries(close); op.guid, op.unit = nil, nil end
    paint()
end
function SP.OnPlateAdded(unit)
    if op.guid and guidOf(unit) == op.guid then
        op.unit = unit
        opEntries(function(e) if S(e).active then S(e).unit = unit end end)
        paint()
    end
end
function SP.OnPlateRemoved(unit)
    local any = false
    if op.unit == unit then op.unit = nil; any = true end
    for _, x in pairs(st) do if x.unit == unit then x.unit = false; any = true end end
    if any then paint() end
end

-- Revenge: your own block, dodge or parry (a partly blocked hit comes as WOUND with BLOCK_REDUCED)
function SP.OnPlayerCombat(action, flag)
    if not (action == "BLOCK" or action == "DODGE" or action == "PARRY" or flag == "BLOCK_REDUCED" or flag == "BLOCK") then return end
    local any = false
    for _, e in ipairs(SP.Entries()) do
        if e.on and e.trigger == "revenge" then open(e, e.dur or 5); any = true end
    end
    if any then paint() end
end
-- the player cast one of the ranks: its opening is used up
function SP.OnCast(id)
    if not ns.Num(id) then return end
    for _, e in ipairs(SP.Entries()) do
        if S(e).active and e.trigger ~= "below20" then
            for _, x in ipairs(e.ids) do if x == id then close(e) end end
        end
    end
    paint()
end

-- the game's "usable" answers: reactive entries open and close with them
local wasUsable = {}
function SP.CheckUsable()
    for _, e in ipairs(SP.Entries()) do
        if e.on then
            local id = SP.KnownID(e)
            local usable, noPower = SP.Usable(id)
            local up = usable or noPower
            local x = S(e)
            x.noPower = noPower and not usable
            if e.trigger == "usable" then
                if up and not x.active then open(e, e.dur, "target")
                elseif not up and x.active then close(e) end
            elseif e.trigger == "revenge" then
                -- usable without a report (a block missed): an opening too; not
                -- usable in Defensive Stance: the game closed it
                if up and not x.active and not wasUsable[e.key] and SP.Stance() == "defensive" then open(e, e.dur or 5) end
                if not up and x.active and wasUsable[e.key] and SP.Stance() == "defensive" then close(e) end
            elseif e.trigger == "overpower" then
                if up and not x.active and not wasUsable[e.key] and readCP() ~= 0 then open(e, e.dur or 5, op.unit or false) end
            end
            wasUsable[e.key] = up
        end
    end
end

---------------------------------------------------------------------------
-- Health curve (Execute, Hammer of Wrath): opacity 1 below 20 %, 0 above
---------------------------------------------------------------------------
local below20
local function curve()
    if below20 ~= nil then return below20 or nil end
    below20 = false
    local make = C_CurveUtil and C_CurveUtil.CreateColorCurve
    if type(make) ~= "function" or not CreateColor or type(UnitHealthPercent) ~= "function" then return nil end
    local ok, c = pcall(make)
    if not ok or not c then return nil end
    if Enum and Enum.LuaCurveType then pcall(c.SetType, c, Enum.LuaCurveType.Step) end
    pcall(c.AddPoint, c, 0, CreateColor(1, 1, 1, 1))
    pcall(c.AddPoint, c, 0.2, CreateColor(1, 1, 1, 0))
    below20 = c
    return c
end
-- the target's health below 20 % as the frame's opacity (false: the game would not say)
function SP.HealthAlpha(frame)
    local c = curve()
    if not c then return false end
    local ok, colour = pcall(UnitHealthPercent, "target", false, c)
    if not ok or type(colour) ~= "table" then return false end
    local okA, _, _, _, a = pcall(colour.GetRGBA, colour)
    if not okA then return false end
    return (pcall(frame.SetAlpha, frame, a))
end
local function targetAttackable()
    if plain(UnitExists, "target") ~= true then return false end
    if plain(UnitIsDeadOrGhost, "target") == true then return false end
    return plain(UnitCanAttack, "player", "target") ~= false
end
function SP.CheckHealth()
    for _, e in ipairs(SP.Entries()) do
        if e.on and e.trigger == "below20" then
            local x = S(e)
            local up = targetAttackable() and SP.KnownID(e) ~= nil
            if up and not x.active then open(e, nil, "target"); x.fresh = nil
            elseif not up and x.active then close(e) end
        end
    end
end

---------------------------------------------------------------------------
-- Display: screen icons (a mover), nameplate icons, proc textures
---------------------------------------------------------------------------
local holder, overlayAnchor
local screenIcons, plateIcons = {}, {}
SP.screenIcons, SP.plateIcons = screenIcons, plateIcons

-- an icon: border, texture, cooldown swipe with the countdown, text above, glow
function SP.NewIcon(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(40, 40)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.border:SetColorTexture(0, 0, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    Theme.Crop(b.icon)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.icon)
    if b.cd.SetDrawEdge then b.cd:SetDrawEdge(false) end
    if b.cd.SetReverse then b.cd:SetReverse(true) end
    b.label = b:CreateFontString(nil, "OVERLAY")
    b.label:SetPoint("BOTTOM", b, "TOP", 0, 3)
    b.name = b:CreateFontString(nil, "OVERLAY")
    b.name:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b:Hide()
    return b
end
-- an entry's look on an icon (size, texture, countdown, texts, glow)
function SP.PaintIcon(b, e, size, x, sample)
    local s = SP.Settings()
    b:SetSize(size, size)
    b.icon:SetTexture(SP.Icon(e))
    local blue = x and x.noPower
    b.icon:SetVertexColor(blue and 0.5 or 1, blue and 0.5 or 1, 1)
    local cdStart, cdDur = nil, nil
    if x and x.active and x.untilT and s.countdown then
        local dur = (x.untilT - (x.since or GetTime()))
        if dur > 0 then cdStart, cdDur = x.untilT - dur, dur end
    end
    if sample then cdStart, cdDur = GetTime() - 1.5, 5 end
    if cdStart then
        if b.cdKey ~= cdStart then b.cdKey = cdStart; b.cd:SetCooldown(cdStart, cdDur) end
        if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(false) end
        local fs = b.cd.GetCountdownFontString and b.cd:GetCountdownFontString()
        if fs then
            local ts = (tonumber(s.timeSize) or 0) > 0 and s.timeSize or math.max(10, math.floor(size * 0.4))
            if not Q.Font(fs, s, "time", ts) then fs:SetTextColor(1, 1, 1) end
        end
    elseif b.cdKey then
        b.cdKey = nil
        if b.cd.Clear then b.cd:Clear() else b.cd:SetCooldown(0, 0) end
    end
    local text = e.text or ""
    if text ~= "" then
        if not Q.Font(b.label, s, "label", math.max(10, math.floor(size * 0.36))) then b.label:SetTextColor(1, 0.82, 0.25) end
        b.label:SetText(text)
        b.label:Show()
    else
        b.label:Hide()
    end
    if s.names then
        if not Q.Font(b.name, s, "name", math.max(9, math.floor(size * 0.26))) then b.name:SetTextColor(1, 1, 1) end
        b.name:SetText(SP.Title(e))
        b.name:Show()
    else
        b.name:Hide()
    end
    ns.Glows.Show(ns.Glows.Host(b), SP.GlowOf(e))
end
-- the glow of an entry: its own, or the module's
function SP.GlowOf(e)
    if e and type(e.glow) == "table" then return e.glow end
    return SP.GlowGet()
end
function SP.SetOwnGlow(e, field, v)
    if field == "style" and v == "" then e.glow = nil; ns.Glows.Changed(); return end
    if type(e.glow) ~= "table" then
        local g = SP.GlowGet()
        e.glow = { style = g.style, mode = g.mode, color = g.color and { g.color[1], g.color[2], g.color[3] } or nil,
            lines = g.lines, thickness = g.thickness, speed = g.speed, breathe = g.breathe }
    end
    e.glow[field] = v
    ns.Glows.Changed()
end

-- proc textures round the anchor in the middle: one frame per entry
local overlays = {}
SP.overlays = overlays
function SP.NewOverlay(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameStrata("BACKGROUND")
    f.a = f:CreateTexture(nil, "ARTWORK")
    f.b = f:CreateTexture(nil, "ARTWORK")
    if f.a.SetBlendMode then f.a:SetBlendMode("ADD"); f.b:SetBlendMode("ADD") end
    f.anim = f:CreateAnimationGroup()
    ns.Loop(f.anim, "BOUNCE", "Reactive.lua: proc texture pulse")
    local a = f.anim:CreateAnimation("Alpha")
    a:SetFromAlpha(1); a:SetToAlpha(0.55); a:SetDuration(0.7)
    f:Hide()
    return f
end
-- place and colour a proc texture (anchor = the middle it sits round; scale = preview size)
function SP.PaintOverlay(f, ov, anchor, scale)
    local s = SP.Settings()
    scale = scale or 1
    local path = SP.TexturePath(ov.tex or "GenericArc_01")
    local c = ov.color or { 1, 1, 1 }
    local sz = (ov.scale or 1) * (s.overlayScale or 1) * scale
    local dist = (s.overlayDist or 150) * scale
    local alpha = s.overlayAlpha or 0.85
    local pos = ov.pos or "SIDES"
    for _, t in ipairs({ f.a, f.b }) do
        t:ClearAllPoints()
        pcall(t.SetTexture, t, path)
        t:SetVertexColor(c[1] or 1, c[2] or 1, c[3] or 1, alpha)
        t:Hide()
    end
    local W, H = 128 * sz, 256 * sz
    local function side(t, which)
        t:SetSize(W, H)
        if which == "LEFT" then
            t:SetPoint("RIGHT", anchor, "CENTER", -dist, 0); t:SetTexCoord(0, 1, 0, 1)
        else
            t:SetPoint("LEFT", anchor, "CENTER", dist, 0); t:SetTexCoord(1, 0, 0, 1)
        end
        t:Show()
    end
    if pos == "LEFT" or pos == "SIDES" then side(f.a, "LEFT") end
    if pos == "RIGHT" then side(f.a, "RIGHT") end
    if pos == "SIDES" then side(f.b, "RIGHT") end
    if pos == "TOP" or pos == "BOTTOM" then
        f.a:SetSize(H, W)
        if pos == "TOP" then f.a:SetPoint("BOTTOM", anchor, "CENTER", 0, dist); f.a:SetTexCoord(0, 1, 0, 1)
        else f.a:SetPoint("TOP", anchor, "CENTER", 0, -dist); f.a:SetTexCoord(0, 1, 1, 0) end
        f.a:Show()
    end
    f:SetAllPoints(anchor)
end
function SP.OverlayAnchor() return overlayAnchor end
function SP.OverlayOn(e) return type(e.overlay) == "table" and e.overlay.on ~= false end

local function inPlace()
    local s = SP.Settings()
    if ns.Database.Settings().modules.qol == false then return false end
    -- the page's "Preview" button shows it also while it is off
    if Q.PreviewOn(KEY) then return true end
    if not s.enabled then return false end
    if s.onlyCombat and not Q.InCombat() and not Q.Sample(KEY) then return false end
    return true
end
SP.Active = inPlace

local function grow(i, size, gap, dir)
    local d = (i - 1) * (size + gap)
    if dir == "LEFT" then return -d, 0 elseif dir == "DOWN" then return 0, -d elseif dir == "UP" then return 0, d end
    return d, 0
end

-- what shows now: entries that are up (or all of them as a sample)
local function shownEntries()
    local out = {}
    local sample = Q.Sample(KEY)
    for _, e in ipairs(SP.Entries()) do
        if e.on then
            local x = S(e)
            local up = x.active and stanceOK(e)
            if x.active and x.untilT and GetTime() > x.untilT then close(e); up = false end
            if up or sample then out[#out + 1] = e end
        end
    end
    return out
end

paint = function()
    if not holder then return end
    local s = SP.Settings()
    local on = inPlace()
    local sample = Q.Sample(KEY)
    local list = on and shownEntries() or {}
    local nScreen, used = 0, {}
    for _, e in ipairs(list) do
        local x = S(e)
        local wantPlate = e.plate ~= false
        local wantScreen = e.screen == true
        -- nameplate: the mob's (Overpower) or the target's
        if wantPlate then
            local unit = x.unit
            if unit == nil or unit == true then unit = "target" end
            local plate = unit and SP.Plate(unit) or (sample and SP.Plate("target"))
            if plate then
                local b = plateIcons[e.key]
                if not b then b = SP.NewIcon(UIParent); plateIcons[e.key] = b end
                b:SetParent(UIParent)
                b:SetFrameStrata("MEDIUM")
                b:ClearAllPoints()
                local side = s.plateSide or "TOP"
                local opp = ({ TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" })[side] or "BOTTOM"
                if pcall(b.SetPoint, b, opp, SP.PlateAnchor(plate), side, s.plateX or 0, s.plateY or 0) then
                    SP.PaintIcon(b, e, s.plateSize, x, sample and not x.active)
                    if e.trigger == "below20" and not sample then SP.HealthAlpha(b) else b:SetAlpha(1) end
                    b:Show()
                    used[b] = true
                else
                    wantScreen = wantScreen or s.fallback
                end
            elseif s.fallback then
                wantScreen = true
            end
        end
        if wantScreen then
            nScreen = nScreen + 1
            local b = screenIcons[nScreen]
            if not b then b = SP.NewIcon(holder); screenIcons[nScreen] = b end
            local px, py = grow(nScreen, s.size, s.gap, s.grow)
            b:ClearAllPoints()
            b:SetPoint("CENTER", holder, "CENTER", px, py)
            SP.PaintIcon(b, e, s.size, x, sample and not x.active)
            if e.trigger == "below20" and not sample then SP.HealthAlpha(b) else b:SetAlpha(1) end
            b:Show()
            used[b] = true
        end
        -- a fresh opening: sound once
        if x.fresh then
            x.fresh = nil
            Q.Play(e.sound or s.sound)
        end
    end
    for i = nScreen + 1, #screenIcons do screenIcons[i]:Hide() end
    for _, b in pairs(plateIcons) do if not used[b] then b:Hide() end end
    -- proc textures of reactive entries
    for _, e in ipairs(SP.Entries()) do
        local f = overlays[e.key]
        local want = SP.OverlayOn(e) and e.on and overlayAnchor
        local up = false
        if want then
            for _, y in ipairs(list) do if y == e then up = true end end
        end
        if up then
            if not f then f = SP.NewOverlay(UIParent); overlays[e.key] = f end
            SP.PaintOverlay(f, e.overlay, overlayAnchor)
            f:Show()
            if e.trigger == "below20" and not sample then SP.HealthAlpha(f) else f:SetAlpha(1) end
            if s.overlayPulse then if not f.anim:IsPlaying() then f.anim:Play() end else f.anim:Stop() end
        elseif f then
            f.anim:Stop()
            f:Hide()
        end
    end
    SP.UpdateTicker()
end
SP.Paint = function() paint() end

-- the ticker: 10x a second while something is up or in combat (countdowns end,
-- missed events); nothing at all otherwise
local ticker = CreateFrame("Frame")
ticker:Hide()
SP.ticker = ticker
local acc = 0
ns.OnUpdate(ticker, "Reactive.lua: ticker", function(_, el)
    acc = acc + el
    if acc < 0.1 then return end
    acc = 0
    SP.CheckUsable()
    SP.CheckHealth()
    paint()
end)
function SP.UpdateTicker()
    local need = false
    if inPlace() then
        if Q.InCombat() or Q.Sample(KEY) then need = true end
        for _, x in pairs(st) do if x.active then need = true end end
    end
    ticker:SetShown(need)
end

function SP.Changed()
    rankOf = {}
    for k in pairs(st) do if not SP.Entry(k) then st[k] = nil end end
    paint()
    ns.Fire("LG_REACTIVE")
end
function SP.Refresh() paint() end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function enabled() return holder ~= nil and inPlace() end
ns.On("UNIT_COMBAT", function(_, unit, action, flag)
    if not enabled() or ns.IsSecret(unit) or ns.IsSecret(action) or type(unit) ~= "string" then return end
    if unit == "player" then
        SP.OnPlayerCombat(action, not ns.IsSecret(flag) and flag or nil)
    elseif action == "DODGE" and (unit == "target" or unit:find("^nameplate%d")) then
        SP.OnDodge(unit)
    end
end)
ns.On("UNIT_POWER_UPDATE", function(_, unit, kind)
    if unit ~= "player" or not enabled() then return end
    if kind ~= nil and not ns.IsSecret(kind) and kind ~= "COMBO_POINTS" then return end
    SP.OnComboChange()
end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, id)
    if unit == "player" and enabled() then SP.OnCast(Q.Plain(id)) end
end)
ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) if enabled() and not ns.IsSecret(unit) then SP.OnPlateAdded(unit) end end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) if enabled() and not ns.IsSecret(unit) then SP.OnPlateRemoved(unit) end end)
for _, ev in ipairs({ "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN", "UPDATE_SHAPESHIFT_FORM" }) do
    ns.On(ev, function() if enabled() then SP.CheckUsable(); paint() end end)
end
ns.On("PLAYER_TARGET_CHANGED", function() if enabled() then SP.CheckUsable(); SP.CheckHealth(); paint() end end)
ns.On("UNIT_HEALTH", function(_, unit) if unit == "target" and enabled() then paint() end end)
ns.On("SPELLS_CHANGED", function() rankOf = {}; if holder then paint() end end)
ns.On("PLAYER_REGEN_DISABLED", function() if holder then SP.CheckUsable(); paint() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if holder then paint() end end)
ns.On("LG_QOL", function(_, key)
    if key ~= KEY or not holder then return end
    -- the preview goes on your target's nameplate: say so when there is none
    if Q.PreviewOn(KEY) and not SP.Plate("target") then ns.Print(L.RX_PREVIEW_TARGET) end
    paint()
end)
ns.On("LG_MOVERS", function() if holder then paint() end end)
ns.On("LG_MODULES", function() if holder then paint() end end)
Theme.OnApply(function() if holder then ns.Glows.Changed(); paint() end end)

ns.On("LG_READY", function()
    SP.Settings()
    holder = ns.Movers.Anchor("qolReactive", L.RX_MOVER_ICONS, { "CENTER", "CENTER", 0, -120 }, 44, 44, nil,
        { icon = "swords", scalable = true, settings = function() ns.Window.ShowSettings("qol", L.RX_SECTION_SCREEN) end,
          preview = function(kit) kit:Rect(0, 0, kit.w, kit.h, "accent", 0.4) end })
    overlayAnchor = ns.Movers.Anchor("qolReactiveOverlay", L.RX_MOVER_OVERLAY, { "CENTER", "CENTER", 0, 40 }, 40, 40, nil,
        { icon = "sparkles", settings = function() ns.Window.ShowSettings("qol", L.RX_SECTION_OVERLAY) end,
          preview = function(kit) kit:Rect(kit.w * 0.3, kit.h * 0.3, kit.w * 0.4, kit.h * 0.4, "text", 0.5) end })
    op.cp = readCP() or 0
    paint()
end)

-- sample states for tests and the preview: every entry up
function SP.TestAll(on)
    for _, e in ipairs(SP.Entries()) do
        if on then open(e, e.dur or 5, "target") else close(e) end
    end
    paint()
end

-- Appearance › Glows: the module's glow and every spell with its own
ns.Glows.RegisterSite({
    id = "reactive", card = "qol", cardTitle = L.PAGE_QOL, order = 21,
    label = L.RX_GLOW_SITE, sub = L.QOL_TAB_RX, page = "qol", tab = "reactive",
    get = function() return SP.GlowGet() end,
    set = function(field, v) SP.GlowSet(field, v); paint() end,
})
ns.Glows.RegisterSite({
    id = "reactive-own", card = "qol", cardTitle = L.PAGE_QOL, order = 21, page = "qol", tab = "reactive",
    list = function()
        local out = {}
        if not ns.db then return out end
        for _, e in ipairs(SP.Entries()) do
            if type(e.glow) == "table" then
                out[#out + 1] = { id = "rx:" .. e.key, label = SP.Title(e), sub = L.RX_GLOW_OWN,
                    get = function() return e.glow end,
                    set = function(field, v) SP.SetOwnGlow(e, field, v); paint() end }
            end
        end
        return out
    end,
})

-- /lg test reactive: what the game answers right now (in a fight too) – raw, in the chat
function SP.Report()
    local p = function(...) ns.Print(string.format(...)) end
    local function show(v) if ns.IsSecret(v) then return "HIDDEN" end return tostring(v) end
    local s = SP.Settings()
    p("Reactive: on %s, module %s, class %s, stance %s, in combat %s", tostring(s.enabled),
        tostring(ns.Database.Settings().modules.qol ~= false), tostring(SP.MyClass()), tostring(SP.Stance()), tostring(Q.InCombat()))
    local okP, cp = pcall(UnitPower, "player", 4)
    p("combo points (Overpower opening): %s", okP and show(cp) or "error")
    local okG, g = pcall(UnitGUID, "target")
    p("target guid: %s, nameplate: %s", okG and show(g) or "error", tostring(SP.Plate("target") ~= nil))
    for _, e in ipairs(SP.Entries()) do
        do
            local id = SP.KnownID(e)
            local u, np = "-", "-"
            if id and C_Spell and C_Spell.IsSpellUsable then
                local ok, a, b = pcall(C_Spell.IsSpellUsable, id)
                if ok then u, np = show(a), show(b) end
            end
            local x = st[e.key] or {}
            p("  %s [%s]: known %s, usable %s, no power %s, up %s, plate %s", SP.Title(e), e.trigger or "?", tostring(id),
                u, np, tostring(x.active == true), tostring(x.unit))
        end
    end
    p("health curve: %s", tostring(curve() ~= nil))
end
