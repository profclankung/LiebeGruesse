-- Blessing bar for paladins, one button per class you bless:
--   class icon, blessing, buffed/total and time left, tinted green / yellow /
--   red (all / some / nobody buffed). buffed/total counts every player of the
--   class who gets something from you – your class blessing or his single one.
--   Left click: greater blessing on the class, right click: normal blessing on
--   the next one missing it (also a single blessing).
-- Hovering a class button pops out its players: what you give each of them,
-- time left; left click greater, right click normal, mouse wheel sets a single.
-- On top: the header with page, quick window, smart assign, compact view and
-- lock, a row of small state icons (aura, seal, Righteous Fury, Oath of Light –
-- each optional, green while on) and "Cast next" (the next missing blessing).
-- Compact view: half as wide, class and blessing icons with counts only. Every cast is one click (secure buttons); the pop-outs open in
-- combat too (secure snippets), their content is set outside of combat.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local B = ns.Blessings
local Bar = {}
ns.BlessingsBar = Bar

local WIDTH, ROW_H, HEAD_H = 168, 30, 24
local COMPACT_W, ICON_S, ICON_S_COMPACT = 84, 24, 17
local FLY_W, PROW_H, MAX_PLAYERS = 170, 26, 15
local frame, auto, rows = nil, nil, {}
local selfButtons = {}                     -- aura / seal / fury
local flies = {}                           -- [row index] = pop-out frame with player buttons

local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function opt() return B.Settings() end
local function compact() return opt().compact == true end
function Bar.Width() return compact() and COMPACT_W or WIDTH end
-- the glow of "Cast next" while a blessing is missing (none by default)
Bar.GlowGet, Bar.GlowSet = ns.Glows.Store(function() return opt() end, "nextGlow")
-- side the pop-outs open to: "auto" = toward the middle of the screen
function Bar.Side()
    local side = opt().side
    if side == "left" or side == "right" then return side end
    if frame and frame.GetCenter and UIParent.GetCenter then
        local x = frame:GetCenter()
        local mid = UIParent:GetCenter()
        local s1, s2 = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
        if x and mid and s1 and s2 and s2 > 0 then
            return (x * s1 / s2 < mid) and "right" or "left"
        end
    end
    return "left"
end

local function inRange(spellName, unit)
    -- too far away to be seen: the range checks below answer nil then (not "no")
    if ns.Call(UnitIsVisible, unit) == false then return false end
    if C_Spell and C_Spell.IsSpellInRange then
        local r = ns.Call(C_Spell.IsSpellInRange, spellName, unit)
        if r ~= nil then return r == true or r == 1 end
    end
    if IsSpellInRange then
        local r = ns.Call(IsSpellInRange, spellName, unit)
        if r ~= nil then return r == 1 end
    end
    return true
end
local function usable(unit)
    return ns.Call(UnitExists, unit) and not ns.Call(UnitIsDeadOrGhost, unit) and ns.Call(UnitIsConnected, unit) ~= false
end

-- units sorted by the time blessing b has left on them, shortest first
local function byLeft(pool, b)
    local list = {}
    for i, u in ipairs(pool or {}) do list[i] = u end
    if not b then return list end
    local function left(u)
        local k = B.unitKey[u]
        local h = k and B.unitHas[k]
        return h and h.has[b] or 0
    end
    table.sort(list, function(x, y) return left(x) < left(y) end)
    return list
end
Bar.ByLeft = byLeft

-- a unit of that class to cast on: someone who misses it and is in range first
-- (pool: who may get it at all, default the whole class). Nobody missing it:
-- the one whose blessing runs out first, so each click renews the next one.
local function pickUnit(class, spellName, needList, pool, blessing)
    pool = pool or B.classUnits[class] or {}
    for _, unit in ipairs(needList or {}) do
        if usable(unit) and inRange(spellName, unit) then return unit end
    end
    pool = byLeft(pool, blessing)
    for _, unit in ipairs(pool) do
        if usable(unit) and inRange(spellName, unit) then return unit end
    end
    return pool[1]
end

local function setSecure(button, attrs)
    if inCombat() then return false end
    if B.test then attrs = { type1 = false, type2 = false } end   -- test raiders: clicks cast nothing
    button.lgAttrs = button.lgAttrs or {}
    for k, v in pairs(attrs) do
        button:SetAttribute(k, v or nil)
        button.lgAttrs[k] = v or nil
    end
    return true
end
-- current value of a secure attribute (the combat snippet below can change unit1/unit2)
local function attr(button, key)
    local v = button:GetAttribute(key)
    if v == nil and button.lgAttrs then v = button.lgAttrs[key] end
    return v
end

-- A greater blessing reaches only who is in sight. Option "waitAll" (on by
-- default, like PallyPower): it waits until every player of the class who
-- gets it is in sight – dead and offline ones do not count. Returns the names
-- of those out of sight, nil when nobody is missing.
function Bar.OutOfSight(units)
    if opt().waitAll == false or B.test then return nil end
    local out
    for _, u in ipairs(units or {}) do
        if ns.Call(UnitExists, u) and not ns.Call(UnitIsDeadOrGhost, u) and ns.Call(UnitIsConnected, u) ~= false
            and ns.Call(UnitIsVisible, u) == false then
            local k = B.unitKey[u]
            local m = k and B.members[k]
            out = out or {}
            out[#out + 1] = m and (ns.Names.Display(m.name) or m.name) or u
        end
    end
    return out
end
-- right before a left click (out of combat): a waiting greater blessing casts
-- nothing and says who is missing; once everyone is there it casts again.
-- Returns false when the click casts nothing.
function Bar.WaitCheck(button, mouse)
    local w = button.lgWait
    if not w or mouse ~= "LeftButton" then return true end
    local away = Bar.OutOfSight(w.units)
    if away then
        setSecure(button, { type1 = false })
        if GetTime() - (button.lgWaitSaid or 0) > 1 then   -- (down and up both come here)
            button.lgWaitSaid = GetTime()
            ns.Print(L.BLESS_WAITING:format(w.spell, table.concat(away, ", ")))
        end
        return false
    end
    if not attr(button, "type1") then setSecure(button, { type1 = "spell", spell1 = w.spell, unit1 = w.unit }) end
    return true
end

-- after a click: remember whom the blessing went to (auras are hidden in combat)
local function noteClick(button, mouse)
    local which = (mouse == "RightButton") and "2" or "1"
    if attr(button, "type" .. which) ~= "spell" then return end
    local unit, spell = attr(button, "unit" .. which), attr(button, "spell" .. which)
    if unit and spell then B.NoteCastTarget(unit, spell) end
end

-- The bar picks its targets when it redraws; the player may have walked out of
-- range since. Right before the cast (outside of combat): the chosen one out of
-- range → the first of the class list who is in range. button.lgPick1/2: who
-- may get the spell of that mouse button (nil: only the chosen one).
local function rangeFix(button, mouse)
    if inCombat() or B.test then return end
    if not Bar.WaitCheck(button, mouse) then return end
    local which = (mouse == "RightButton") and "2" or "1"
    local spell, unit = attr(button, "spell" .. which), attr(button, "unit" .. which)
    if not (spell and unit) or (usable(unit) and inRange(spell, unit)) then return end
    for _, u in ipairs(button["lgPick" .. which] or {}) do
        if u ~= unit and usable(u) and inRange(spell, u) then
            setSecure(button, { ["unit" .. which] = u })
            return
        end
    end
end
-- the class list for rangeFix: who misses the blessing first, then the rest
local function pickList(need, pool)
    local list, seen = {}, {}
    for _, t in ipairs({ need or {}, pool or {} }) do
        for _, u in ipairs(t) do if not seen[u] then seen[u] = true; list[#list + 1] = u end end
    end
    return list
end

-- In combat the attributes are frozen, so a right-click would always hit the
-- same player (and nothing at all once he is dead). This secure snippet runs
-- before each click in combat: right-click steps through the class (players
-- missing the blessing first), left-click only skips a dead target. Outside
-- of combat it does nothing – the bar picks the target itself.
local ROTATE = [[
    if button ~= "LeftButton" and button ~= "RightButton" then return end
    if not SecureCmdOptionParse("[combat] 1") then return end
    local n = self:GetAttribute("lg-n") or 0
    if n == 0 then return end
    local which = (button == "RightButton") and "2" or "1"
    if not self:GetAttribute("spell" .. which) then return end
    local current = self:GetAttribute("unit" .. which)
    if which == "1" and current and SecureCmdOptionParse("[@" .. current .. ",help,nodead] 1") then return end
    local step = (which == "2") and (self:GetAttribute("lg-step") or 1) or 1
    for i = 0, n - 1 do
        local idx = (step - 1 + i) % n + 1
        local unit = self:GetAttribute("lg-u" .. idx)
        if unit and SecureCmdOptionParse("[@" .. unit .. ",help,nodead] 1") then
            self:SetAttribute("unit" .. which, unit)
            if which == "2" and not down then self:SetAttribute("lg-step", idx % n + 1) end
            return
        end
    end
]]
-- pop-outs: the row shows its own and hides the others; leaving hides it unless
-- the mouse is over the pop-out (restricted code, so it works in combat)
local FLY_ENTER = [[
    local mine = self:GetFrameRef("lg-fly")
    for i = 1, 10 do
        local o = self:GetFrameRef("lg-fly" .. i)
        if o and o ~= mine then o:Hide() end
    end
    if mine and self:GetAttribute("lg-hasfly") then mine:Show() end
]]
local FLY_LEAVE = [[
    local mine = self:GetFrameRef("lg-fly")
    if mine and mine:IsShown() and not mine:IsUnderMouse(true) and not self:IsUnderMouse(true) then mine:Hide() end
]]
local PLAYER_LEAVE = [[
    local f = self:GetParent()
    if f and not f:IsUnderMouse(true) then f:Hide() end
]]
local header
local function secureHeader()
    if header then return header end
    if not (SecureHandlerWrapScript and SecureCmdOptionParse) then return nil end
    local ok, f = pcall(CreateFrame, "Frame", "LiebeGruesseBlessHeader", UIParent, "SecureHandlerBaseTemplate")
    if ok and f then header = f end
    return header
end
local function setRef(frame, label, ref)
    if not SecureHandlerSetFrameRef then return false end
    return pcall(SecureHandlerSetFrameRef, frame, label, ref)
end
local function wrap(button, script, body)
    local h = secureHeader()
    if not h then return false end
    return pcall(SecureHandlerWrapScript, button, script, h, body)
end
-- the order for the combat snippet: the chosen target, then whoever misses
-- the blessing, then the rest of the class
local function rotation(button, class, first, needList, pool)
    local list, seen = {}, {}
    local function add(u) if u and not seen[u] then seen[u] = true; list[#list + 1] = u end end
    add(first)
    for _, u in ipairs(needList or {}) do add(u) end
    for _, u in ipairs(pool or B.classUnits[class] or {}) do add(u) end
    local old = button.lgRotation or 0
    local attrs = { ["lg-n"] = #list, ["lg-step"] = 1 }
    for i = 1, math.max(#list, old) do attrs["lg-u" .. i] = list[i] or false end
    button.lgRotation = #list
    setSecure(button, attrs)
end

-- Mouse wheel in combat. Secure attributes cannot follow a Lua change there,
-- so every choice of a button is prepared outside of combat (lg-wg<i> = left
-- spell, lg-ws<i> = right spell, lg-wu<i> = target) and this snippet steps
-- through them in combat. A class row also hands its new class blessing to
-- the players of its pop-out who have no single one (lg-kid<i>, choice 1 =
-- "his class blessing"). LGWheel then lets the plan follow (texts, counts,
-- the sync after the fight). Outside of combat the Lua wheel does it all.
local WHEEL = [[
    if not SecureCmdOptionParse("[combat] 1") then return end
    local n = self:GetAttribute("lg-wn") or 0
    if n < 2 then return end
    local i = ((self:GetAttribute("lg-wcur") or 1) - 1 + (offset < 0 and 1 or -1)) % n + 1
    self:SetAttribute("lg-wcur", i)
    local g, s, u = self:GetAttribute("lg-wg" .. i), self:GetAttribute("lg-ws" .. i), self:GetAttribute("lg-wu" .. i)
    if g then self:SetAttribute("spell1", g) end
    if s and self:GetAttribute("lg-wright") then self:SetAttribute("spell2", s) end
    if u then self:SetAttribute("unit1", u) end
    for k = 1, self:GetAttribute("lg-kids") or 0 do
        local kid = self:GetFrameRef("lg-kid" .. k)
        if kid and kid:GetAttribute("lg-wclass") then
            kid:SetAttribute("lg-wg1", g)
            kid:SetAttribute("lg-ws1", s)
            if (kid:GetAttribute("lg-wcur") or 1) == 1 and kid:GetAttribute("type1") then
                kid:SetAttribute("spell1", g)
                kid:SetAttribute("spell2", s)
            end
        end
    end
    self:CallMethod("LGWheel", i)
]]
-- the insecure half: the choice's apply() (plan, texts)
local function wheelChanged(self, i)
    local o = self.lgWheel and self.lgWheel[i]
    if o and o.apply then ns.Safe(o.apply) end
end
-- options: { { g = left spell, s = right spell, u = target, apply = function } }, current: index
-- right: the right click follows the choice (spell2)
local function prepWheel(button, options, current, right)
    if button.lgWheelWrapped == nil then
        button.lgWheelWrapped = wrap(button, "OnMouseWheel", WHEEL) and true or false
        button.LGWheel = wheelChanged
    end
    if not button.lgWheelWrapped then return end
    local old = button.lgWheelN or 0
    local attrs = { ["lg-wn"] = #options, ["lg-wcur"] = current or 1, ["lg-wright"] = right and true or false }
    for i = 1, math.max(#options, old) do
        local o = options[i]
        attrs["lg-wg" .. i] = o and o.g or false
        attrs["lg-ws" .. i] = o and o.s or false
        attrs["lg-wu" .. i] = o and o.u or false
    end
    button.lgWheelN = #options
    button.lgWheel = options
    setSecure(button, attrs)
end
-- the Lua wheel in combat: the snippet above did it (without it: say why nothing happens)
local function wheelInCombat(button)
    if not inCombat() then return false end
    if not button.lgWheelWrapped then ns.Print(L.BLESS_WHEEL_COMBAT) end
    return true
end

local function fmtLeft(sec)
    local own = ns.Theme.FormatTime(sec); if own then return own end
    if not sec or sec == math.huge then return "" end
    if sec >= 60 then return ("%dm"):format(math.floor(sec / 60)) end
    return ("%ds"):format(math.max(0, math.floor(sec)))
end
local function showTimes() return opt().times ~= false end

-- own look of a text from the "⋮" of its settings row (size, outline, colour).
-- Untouched a text keeps the look it was made with (theme font and size, no
-- outline, soft shadow – "SHADOW" stands for that); nothing is called then.
-- base: its size before Theme.FontSize. Returns true when it set a colour.
-- (also used by the blessing overview)
function Bar.TextLook(fs, s, prefix, base, force)
    local size = tonumber(s[prefix .. "Size"]) or 0
    local outline = Theme.TextOutline(s[prefix .. "Outline"], "SHADOW")
    local c = s[prefix .. "Color"]
    if type(c) ~= "table" then c = nil end
    local key = size .. outline .. (c and table.concat(c, ",") or "")
    if not fs.lgLook and key == "0SHADOW" then return false end
    if fs.lgLook == key and not force then
        -- font unchanged; the colour again (callers may have painted over it)
        if c then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1) end
        return c ~= nil
    end
    fs.lgLook = key
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    Theme.SetFont(fs, Theme.Font(fs.isHead), size > 0 and size or Theme.FontSize(base), flags, true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.8)
    else fs:SetShadowOffset(0, 0) end
    if c then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1); return true end
    return false
end
-- settings as the "⋮" sees them: an unset outline reads "SHADOW" (the default look of these texts)
function Bar.LookStore(settings)
    return function()
        return setmetatable({}, { __index = function(_, k)
            local v = settings()[k]
            if v == nil and type(k) == "string" and k:find("Outline$") then return "SHADOW" end
            return v
        end, __newindex = function(_, k, v) settings()[k] = v end })
    end
end
local function num(v) return tonumber(v) or 0 end

local function blessIcon(b, size)
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(B.Icon(b) or 135995, size or 14, size or 14)
end

-- tint: all buffed = good, some = warn, nobody = bad
local function tint(tex, have, total, present)
    if not present or total == 0 then tex:SetVertexColor(Theme.Color("rowAlt")); tex:SetAlpha(1); return end
    local role = (have >= total) and "good" or (have == 0 and "bad" or "warn")
    local r, g, b = Theme.Color(role)
    tex:SetVertexColor(r, g, b)
    tex:SetAlpha(0.2)
end
Bar.Tint = tint   -- (the read-only bar of the raid lead looks the same)
local function countText(have, total, estimated)
    local role = (have >= total) and "good" or (have == 0 and "bad" or "warn")
    return Theme.HexColor(role, ((estimated and "~" or "") .. "%d/%d"):format(have, total))
end

---------------------------------------------------------------------------
-- Menus: single blessing for a player, add one for someone new
---------------------------------------------------------------------------
-- blessing menu for one player (singles of paladin p, default you); "class blessing" removes the single
function Bar.SingleMenu(anchor, key, p)
    local me = p or B.Me()
    if not me then return end
    if inCombat() then ns.Print(L.BLESS_WHEEL_COMBAT); return end
    if not B.CanEdit(me) then ns.Print(L.BLESS_CANT_EDIT); return end
    local m = B.members[key]
    local items = {}
    for _, b in ipairs(B.LIST) do
        if B.CanCast(me, b.key) then
            items[#items + 1] = { value = b.key, text = blessIcon(b.key, 16) .. "  " .. B.Name(b.key) }
        end
    end
    local classB = m and me.set and me.set[m.class]
    items[#items + 1] = { value = "none", text = Theme.HexColor("muted", classB and L.BLESS_SINGLE_CLASS:format(B.Name(classB)) or L.BLESS_SINGLE_REMOVE) }
    UI.OpenMenu(anchor, items, function(v)
        B.SetSingle(me, key, v ~= "none" and v or nil)
    end, 200, me.single and me.single[key] or "none")
end

-- pick a group member (grouped by class, optionally one class), then his blessing
function Bar.AddSingle(anchor, after, p, onlyClass)
    if inCombat() then ns.Print(L.BLESS_WHEEL_COMBAT); return end
    local me = p or B.Me()
    if not me then return end
    if not B.CanEdit(me) then ns.Print(L.BLESS_CANT_EDIT); return end
    UI.SearchMenu(anchor, {
        width = 260, placeholder = L.BLESS_SINGLE_SEARCH, hint = L.BLESS_SINGLE_HINT,
        build = function(q)
            local out = {}
            for _, class in ipairs(B.CLASSES) do
                local list = {}
                if not onlyClass or onlyClass == class then
                    for _, m in pairs(B.members) do
                        if m.class == class and (q == "" or (m.name or ""):lower():find(q, 1, true) or ns.ClassName(class):lower():find(q, 1, true)) then
                            list[#list + 1] = m
                        end
                    end
                end
                table.sort(list, function(a, b) return a.key < b.key end)
                if #list > 0 then
                    out[#out + 1] = { head = ns.ClassName(class) }
                    for _, m in ipairs(list) do
                        local single = me.single and me.single[m.key]
                        local kind = B.UnitType(m.unit, m.key, class)
                        out[#out + 1] = { value = m.key, text = ns.ColorName(m.name, class),
                            right = single and blessIcon(single, 14) or "", tag = L["BLESS_TYPE_" .. kind:upper()],
                            setIcon = function(tex) ns.SetSpecIcon(tex, class, B.SpecPoints(m.key, class)) end }
                    end
                end
            end
            return out
        end,
        onPick = function(key) Bar.SingleMenu(after or anchor, key, me) end,
    })
end

---------------------------------------------------------------------------
-- Self buffs: aura, seal, Righteous Fury (cast on yourself, shown green while on)
---------------------------------------------------------------------------
Bar.AURAS = B.AURAS   -- (Blessings.lua: shared with the aura assignments)
-- Seal of Fury (WoW: Forever): 1311656 is rank 2; rank 1 is found by name in the spell book
Bar.SEALS = { { 21084, 20154 }, { 21082 }, { 20165 }, { 20166 }, { 20164 }, { 20375 }, { 1311656 } }
Bar.FURY = { 25780 }
-- Oath of Light (WoW: Forever, holy talent): one player at a time, on top of
-- his blessing. The button casts it on the player you chose (wheel / right
-- click); without a choice on your target.
Bar.OATH = { 1328548 }
local OATH_NAMES = { "Oath of Light", "Eid des Lichts" }
function Bar.OathSpell()
    local name = B.SpellName(Bar.OATH[1])
    if B.Known(Bar.OATH[1]) then return name or OATH_NAMES[1], Bar.OATH[1], true end
    local names = { name }
    for _, n in ipairs(OATH_NAMES) do names[#names + 1] = n end
    for _, n in ipairs(names) do
        if type(n) == "string" and n ~= "" and C_Spell and C_Spell.GetSpellInfo then
            local info = ns.Call(C_Spell.GetSpellInfo, n)
            if type(info) == "table" and info.spellID then return info.name or n, info.spellID, true end
        end
    end
    return name or OATH_NAMES[1], Bar.OATH[1], false
end
-- group members for the oath: tanks first, then healers, then the rest, by name
local OATH_ORDER = { tank = 1, healer = 2 }
function Bar.OathTargets()
    local out = {}
    for key, m in pairs(B.members or {}) do
        local kind = B.UnitType(m.unit, key, m.class)
        out[#out + 1] = { key = key, m = m, order = OATH_ORDER[kind] or 3, kind = kind }
    end
    table.sort(out, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.key < b.key end)
    return out
end
local oathSeen = {}
function Bar.OathReport()
    local name, id, known = Bar.OathSpell()
    local key = opt().oathTarget
    local m = key and B.members[key]
    ns.Print(("%s (%s): %s · button %s · target: %s%s"):format(tostring(name), tostring(id), known and "known" or "not known",
        opt().oath == false and "off" or "on", m and m.name or L.BLESS_OATH_YOUR_TARGET,
        m and (" · " .. (oathSeen[key] and L.BLESS_SELF_ON or L.BLESS_SELF_OFF)) or ""))
end
-- does the chosen player have it (last readable state; hidden in combat)
local function readOath(unit, key, name)
    if not unit or not key or not name or not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return oathSeen[key] end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok or ns.IsSecret(a) then return oathSeen[key] end
        if type(a) ~= "table" then break end
        if ns.IsSecret(a.name) then return oathSeen[key] end
        if a.name == name then oathSeen[key] = true; return true end
    end
    if ns.InCombat() then return oathSeen[key] end   -- (left out in a fight is no proof)
    oathSeen[key] = false
    return false
end
local knownByName = B.KnownByName
-- first known id of an entry, else the first id (for its name); casting goes by
-- name, so the game takes the highest rank you have
local function knownId(ids)
    for _, id in ipairs(ids) do if B.Known(id) then return id, true end end
    if knownByName(ids[1]) then return ids[1], true end
    return ids[1], false
end
function Bar.SelfChoices(list)
    local out = {}
    for _, ids in ipairs(list) do
        local id, known = knownId(ids)
        local name = B.SpellName(id)
        if name and (known or B.test) then out[#out + 1] = { value = ids[1], text = name, id = id } end
    end
    return out
end
local function choice(kind)
    local o = opt()
    if kind == "fury" then return Bar.FURY end
    local want = o[kind .. "Spell"]
    local list = kind == "aura" and Bar.AURAS or Bar.SEALS
    for _, ids in ipairs(list) do if ids[1] == want then return ids end end
    -- nothing chosen: the first one you know
    for _, ids in ipairs(list) do local _, k = knownId(ids); if k then return ids end end
end

-- pick an aura or seal for the bar; your aura is your aura assignment too:
-- the other paladins see it (sync)
function Bar.SetSelfSpell(kind, v)
    opt()[kind .. "Spell"] = v
    local me = B.Me()
    if kind == "aura" and me then
        me.aura = B.OwnAura()
        B.Share(me)
        ns.Fire("LG_BLESSINGS")
    end
    Bar.Update()
end

-- the chosen (or first known) aura / seal: its first id
function Bar.SelfChoice(kind)
    local ids = choice(kind)
    return ids and ids[1]
end

-- names of your own buffs (last readable state is kept: hidden in combat)
local ownBuffs = {}
local function readOwnBuffs()
    local seen, reliable = {}, true
    for i = 1, 40 do
        local name
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or ns.IsSecret(a) then reliable = false; break end
            if type(a) ~= "table" then break end
            name = a.name
        elseif UnitBuff then
            local ok, n = pcall(UnitBuff, "player", i)
            if not ok then reliable = false; break end
            if not n then break end
            name = n
        else
            break
        end
        if ns.IsSecret(name) then reliable = false elseif name then seen[name] = true end
    end
    if reliable then ownBuffs = seen end
    return ownBuffs
end
-- in combat your buffs are hidden: your own cast of a seal or Righteous Fury
-- turns its icon green (a new seal replaces the old one)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellId)
    if unit ~= "player" or not inCombat() or ns.IsSecret(spellId) or type(spellId) ~= "number" then return end
    local name = B.SpellName(spellId)
    if not name then return end
    local hit
    for kind, b in pairs(selfButtons) do
        if (kind == "seal" or kind == "fury") and b.spell == name then hit = kind end
    end
    if not hit then return end
    if hit == "seal" then
        for _, ids in ipairs(Bar.SEALS) do
            local n = B.SpellName(ids[1])
            if n and n ~= name then ownBuffs[n] = nil end
        end
    end
    ownBuffs[name] = true
    Bar.Update()
end)

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
local function rowTexts(r, withClass)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetTexture(Theme.WHITE); r.bg:SetAllPoints()
    r.base = UI.Fill(r, "rowAlt", "BACKGROUND"); r.base:SetAllPoints(); r.base:SetDrawLayer("BACKGROUND", -1)
    r.hl = UI.Fill(r, "hover", "HIGHLIGHT"); r.hl:SetAllPoints()
    r.mark = UI.Fill(r, "bad", "ARTWORK")
    r.mark:SetPoint("TOPLEFT"); r.mark:SetPoint("BOTTOMLEFT"); r.mark:SetWidth(2)
    r.class = r:CreateTexture(nil, "ARTWORK")
    r.class:SetSize(20, 20)
    r.class:SetPoint("LEFT", 6, 0)
    r.bless = r:CreateTexture(nil, "ARTWORK")
    r.bless:SetSize(20, 20)
    r.bless:SetPoint("LEFT", r.class, "RIGHT", 4, 0)
    ns.Theme.Crop(r.bless)
    r.count = UI.Text(r, 13, "text")
    r.count:SetPoint("LEFT", r.bless, "RIGHT", 8, 0)
    r.left = UI.Text(r, 13, "good", "RIGHT")
    r.left:SetPoint("RIGHT", -6, 0)
end
-- full: class · blessing · count … time; compact: class · blessing · count
local function layoutRow(r)
    local c = compact()
    r:SetWidth(Bar.Width() - 8)
    local s = c and 16 or 20
    r.class:SetSize(s, s)
    r.bless:SetSize(s, s)
    r.class:ClearAllPoints(); r.class:SetPoint("LEFT", c and 3 or 6, 0)
    r.bless:ClearAllPoints(); r.bless:SetPoint("LEFT", r.class, "RIGHT", c and 2 or 4, 0)
    -- counts and times: offsets from their "⋮" (outside of combat only, like the rest)
    local o = opt()
    local cx, cy = num(o.barCountX), num(o.barCountY)
    r.count:ClearAllPoints()
    if c then r.count:SetPoint("RIGHT", -4 + cx, cy) else r.count:SetPoint("LEFT", r.bless, "RIGHT", 8 + cx, cy) end
    r.left:ClearAllPoints(); r.left:SetPoint("RIGHT", -6 + num(o.barTimeX), num(o.barTimeY))
    r.left:SetShown(not c)
end

-- fonts of counts, times and player names (Settings › Bar, "⋮"); anchors outside of combat only
local function textLooks(force)
    if not frame then return end
    local o, place = opt(), not inCombat()
    local tx, ty = num(o.barTimeX), num(o.barTimeY)
    for _, r in ipairs(rows) do
        Bar.TextLook(r.count, o, "barCount", 13, force)
        Bar.TextLook(r.left, o, "barTime", 13, force)
        for _, b in ipairs(r.fly and r.fly.buttons or {}) do
            Bar.TextLook(b.left, o, "barTime", 12, force)
            Bar.TextLook(b.name, o, "barName", 12, force)
            if place then b.left:ClearAllPoints(); b.left:SetPoint("RIGHT", -5 + tx, ty) end
        end
    end
    Bar.TextLook(auto.left, o, "barTime", 12, force)
    if place then auto.left:ClearAllPoints(); auto.left:SetPoint("RIGHT", -8 + tx, ty) end
end

-- player buttons of one pop-out (created on demand, outside of combat)
local function playerButton(fly, i)
    local b = fly.buttons[i]
    if b then return b end
    b = CreateFrame("Button", fly.lgName .. "P" .. i, fly, "SecureActionButtonTemplate")
    b:SetSize(FLY_W - 4, PROW_H - 2)
    b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * PROW_H)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:HookScript("PreClick", function(self, mouse) rangeFix(self, mouse) end)
    b:HookScript("PostClick", function(self, mouse) noteClick(self, mouse) end)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetTexture(Theme.WHITE); b.bg:SetAllPoints()
    b.base = UI.Fill(b, "row", "BACKGROUND"); b.base:SetAllPoints(); b.base:SetDrawLayer("BACKGROUND", -1)
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
    b.mark = UI.Fill(b, "accent", "ARTWORK")
    b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:SetWidth(2)
    b.spec = b:CreateTexture(nil, "ARTWORK"); b.spec:SetSize(16, 16); b.spec:SetPoint("LEFT", 5, 0)
    b.bless = b:CreateTexture(nil, "ARTWORK"); b.bless:SetSize(18, 18); b.bless:SetPoint("LEFT", b.spec, "RIGHT", 4, 0)
    ns.Theme.Crop(b.bless)
    b.left = UI.Text(b, 12, "good", "RIGHT"); b.left:SetPoint("RIGHT", -5, 0)
    b.name = UI.Text(b, 12, "text"); b.name:SetPoint("LEFT", b.bless, "RIGHT", 6, 0); b.name:SetPoint("RIGHT", b.left, "LEFT", -4, 0)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        local m = self.key and B.members[self.key]
        if not m then return end
        ns.TipOwner(self)
        local cr, cg, cb = ns.ClassColor(m.class)
        GameTooltip:SetText(m.name, cr, cg, cb)
        if self.blessing then
            local has, left = B.SingleState(self.key, self.blessing)
            local state = has and Theme.HexColor("good", showTimes() and fmtLeft(left) or L.BLESS_SINGLE_HAS) or Theme.HexColor("bad", L.BLESS_SINGLE_MISSING)
            GameTooltip:AddLine(blessIcon(self.blessing, 14) .. " " .. (B.Name(self.blessing) or "")
                .. (self.single and Theme.HexColor("accent", " · " .. L.BLESS_SINGLE_HEAD) or "") .. "  " .. state, 1, 0.82, 0)
        end
        GameTooltip:AddLine(self.single and L.BLESS_PLAYER_TIP_SINGLE or L.BLESS_PLAYER_TIP, 0.5, 0.5, 0.5, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(self, delta)
        if not self.key then return end
        if wheelInCombat(self) then return end
        B.CycleSingle(B.Me(), self.key, delta)
    end)
    if not wrap(b, "OnLeave", PLAYER_LEAVE) then
        b:HookScript("OnLeave", function(self)
            local f = self:GetParent()
            if not inCombat() and f and not f:IsMouseOver() then f:Hide() end
        end)
    end
    b:Hide()
    fly.buttons[i] = b
    return b
end

local function makeFly(i, row)
    local ok, fly = pcall(CreateFrame, "Frame", "LiebeGruesseBlessFly" .. i, frame, "SecureHandlerEnterLeaveTemplate, BackdropTemplate")
    if not ok or not fly then fly = CreateFrame("Frame", "LiebeGruesseBlessFly" .. i, frame, "BackdropTemplate") end
    fly.lgName = "LiebeGruesseBlessFly" .. i
    fly:SetSize(FLY_W, PROW_H)
    fly:SetFrameStrata("MEDIUM")
    fly:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
    fly:EnableMouse(true)
    UI.Skin(fly, "bg", "border")
    fly.buttons = {}
    if fly.SetAttribute then pcall(fly.SetAttribute, fly, "_onleave", [[ if not self:IsUnderMouse(true) then self:Hide() end ]]) end
    -- without the secure handlers (outside of combat only)
    fly:HookScript("OnLeave", function(self) if not inCombat() and not self:IsMouseOver() then self:Hide() end end)
    fly:Hide()
    flies[i] = fly
    return fly
end

local function makeRow(i)
    local r = CreateFrame("Button", "LiebeGruesseBlessRow" .. i, frame, "SecureActionButtonTemplate")
    r:SetSize(WIDTH - 8, ROW_H - 2)
    r:RegisterForClicks("AnyUp", "AnyDown")
    rowTexts(r)
    do
        -- down and up: the cast follows the key-down setting, noting twice is harmless
        r:HookScript("PreClick", function(self, mouse) rangeFix(self, mouse) end)
        r:HookScript("PostClick", function(self, mouse) noteClick(self, mouse) end)
        wrap(r, "OnClick", ROTATE)
        r:SetScript("OnEnter", function(self)
            if not self.cls then return end
            ns.TipOwner(self)
            local cr, cg, cb = ns.ClassColor(self.cls)
            GameTooltip:SetText(ns.ClassName(self.cls), cr, cg, cb)
            local rs = Bar.RowState(self.cls)
            if self.blessing and B.Me() and B.Me().set and B.Me().set[self.cls] then
                -- compact view: count and time only here
                local extra = compact() and rs.total > 0 and ("  " .. countText(rs.have, rs.total, rs.estimated) .. "  " .. fmtLeft(rs.left)) or ""
                GameTooltip:AddLine(blessIcon(self.blessing, 14) .. " " .. (B.Name(self.blessing) or "") .. extra, 1, 0.82, 0)
            end
            if self.absent then
                GameTooltip:AddLine(L.BLESS_ROW_ABSENT, 0.6, 0.6, 0.6)
            else
                local miss, singles = {}, {}
                for _, e in ipairs(rs.players) do
                    local name = ns.Names.Display(e.name) or e.name
                    if not e.has then miss[#miss + 1] = name end
                    if e.single then singles[#singles + 1] = blessIcon(e.blessing, 12) .. " " .. name end
                end
                if #singles > 0 then GameTooltip:AddLine(L.BLESS_TIP_SINGLES:format(table.concat(singles, ", ")), 0.55, 0.75, 1, true) end
                if #miss > 0 then GameTooltip:AddLine(L.BLESS_TIP_MISSING:format(table.concat(miss, ", ")), 1, 0.4, 0.4, true) end
                local away = self.lgWait and Bar.OutOfSight(self.lgWait.units)
                if away then GameTooltip:AddLine(L.BLESS_WAITING_TIP:format(table.concat(away, ", ")), 1, 0.7, 0.2, true) end
            end
            GameTooltip:AddLine(L.BLESS_ROW_TIP, 0.5, 0.5, 0.5, true)
            GameTooltip:Show()
        end)
        -- wheel: change the blessing for this class (in combat: the prepared
        -- choices of the WHEEL snippet, without shift)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(self, delta)
            if not self.cls then return end
            if wheelInCombat(self) then return end
            if B.WheelClass(B.Me(), self.cls, delta, true) then
                self.blessing = B.Me().set[self.cls]
                if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
            end
        end)
    end
    r:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- pop-out with the players
    local fly = makeFly(i, r)
    r.fly = fly
    if header and setRef(r, "lg-fly", fly) then
        r.secureFly = true
        wrap(r, "OnEnter", FLY_ENTER)
        wrap(r, "OnLeave", FLY_LEAVE)
    else
        r:HookScript("OnEnter", function(self)
            if inCombat() then return end
            for _, f in pairs(flies) do if f ~= self.fly then f:Hide() end end
            if self.hasFly then self.fly:Show() end
        end)
        r:HookScript("OnLeave", function(self)
            if not inCombat() and not self.fly:IsMouseOver() then self.fly:Hide() end
        end)
    end
    r:Hide()
    rows[i] = r
    return r
end

-- aura / seal / fury / oath: one small secure icon each, in one row
local function makeSelfButton(kind)
    local b = CreateFrame("Button", "LiebeGruesseBless" .. kind:sub(1, 1):upper() .. kind:sub(2), frame, "SecureActionButtonTemplate, BackdropTemplate")
    b:SetSize(ICON_S, ICON_S)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.kind = kind
    UI.Skin(b, "rowAlt", "border")
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    ns.Theme.Crop(b.icon)
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
    -- time left (seal, Righteous Fury, oath): the game writes it here, also in combat
    b.time = UI.Text(b, 9, "good", "CENTER")
    b.time:SetPoint("BOTTOMLEFT", 0, 1); b.time:SetPoint("BOTTOMRIGHT", 0, 1); b.time:SetHeight(10)
    b:SetScript("OnEnter", function(self)
        local state = self.active and Theme.HexColor("good", L.BLESS_SELF_ON) or Theme.HexColor("bad", L.BLESS_SELF_OFF)
        if kind == "oath" then state = (self.target or Theme.HexColor("muted", L.BLESS_OATH_YOUR_TARGET)) .. (self.target and ("  " .. state) or "") end
        UI.Tooltip(self, self.spell or L["BLESS_SELF_" .. kind:upper()], {
            state, kind == "fury" and L.BLESS_SELF_FURY_TIP or kind == "oath" and L.BLESS_SELF_OATH_TIP or L.BLESS_SELF_WHEEL_TIP })
    end)
    -- oath: wheel = next player (tanks first)
    if kind == "oath" then
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel", function(self, delta)
            if wheelInCombat(self) then return end
            local list = Bar.OathTargets()
            if #list == 0 then return end
            local pos = 0
            for i, t in ipairs(list) do if t.key == opt().oathTarget then pos = i end end
            pos = ((pos - 1 + (delta < 0 and 1 or -1)) % #list) + 1
            opt().oathTarget = list[pos].key
            Bar.Update()
            if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
        end)
    end
    -- mouse wheel: next / previous aura or seal you know (secure attributes: outside of combat)
    if kind == "aura" or kind == "seal" then
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel", function(self, delta)
            if wheelInCombat(self) then return end
            local items = Bar.SelfChoices(kind == "aura" and Bar.AURAS or Bar.SEALS)
            if #items == 0 then return end
            local current = Bar.SelfChoice(kind)
            local pos = 0
            for i, it in ipairs(items) do if it.value == current then pos = i end end
            pos = ((pos - 1 + (delta < 0 and 1 or -1)) % #items) + 1
            Bar.SetSelfSpell(kind, items[pos].value)
            if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
        end)
    end
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("PostClick", function(self, mouse, down)
        if down or mouse ~= "RightButton" or inCombat() then return end
        if kind == "fury" then return end
        if kind == "oath" then
            local items = { { value = "target", text = Theme.HexColor("muted", L.BLESS_OATH_YOUR_TARGET) } }
            for _, t in ipairs(Bar.OathTargets()) do
                items[#items + 1] = { value = t.key, text = ns.ColorName(t.m.name, t.m.class) .. Theme.HexColor("muted", "  " .. (L["BLESS_TYPE_" .. t.kind:upper()] or t.kind)) }
            end
            UI.OpenMenu(self, items, function(v) opt().oathTarget = v ~= "target" and v or nil; Bar.Update() end, 220, opt().oathTarget or "target")
            return
        end
        local items = Bar.SelfChoices(kind == "aura" and Bar.AURAS or Bar.SEALS)
        UI.OpenMenu(self, items, function(v) Bar.SetSelfSpell(kind, v) end, 200, opt()[kind .. "Spell"])
    end)
    b:Hide()
    selfButtons[kind] = b
    return b
end

local function smartAssign()
    if inCombat() then ns.Print(L.BLESS_WHEEL_COMBAT); return end
    B.SmartAssign()
end

local function create()
    if frame or inCombat() then return frame end
    frame = UI.Panel(UIParent, "bg", "border")
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetWidth(WIDTH)
    frame:Hide()
    -- tooltips never over the bar or the players popped out of it (at the edge of the
    -- screen the players open right where a tooltip at the mouse would be)
    frame.lgTipBeside = function(owner)
        local keep = { frame }
        for _, f in pairs(flies) do
            -- (the pop-out of the row under the mouse opens only after its tooltip)
            if f:IsShown() or (owner.fly == f and owner.hasFly) then keep[#keep + 1] = f end
        end
        return keep, Bar.Side() == "right" and "left" or "right"
    end

    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT", 4, -4)
    head:SetPoint("TOPRIGHT", -4, -4)
    head:SetHeight(HEAD_H - 2)
    local quick = UI.IconButton(head, "layout-grid", 22, function() if ns.BlessAssign then ns.BlessAssign.Toggle(frame) end end)
    quick:SetPoint("LEFT")
    quick.tip = L.BLESS_OPEN_STRIP
    local smart = UI.IconButton(head, "sparkles", 22, smartAssign)
    smart:SetPoint("LEFT", quick, "RIGHT", 3, 0)
    smart.tip, smart.tipLines = L.BLESS_SMART, { L.BLESS_SMART_TIP_SHORT }
    frame.smart = smart
    -- how many of your blessings are missing
    frame.missing = UI.Text(head, 12, "bad", "CENTER", nil, true)
    frame.missing:SetPoint("LEFT", smart, "RIGHT", 6, 0)
    -- control strip just above the bar while the mouse is over it: minimise, lock, close.
    -- Secure bar: no strip and no changes during combat.
    frame.ctl = ns.Movers.Controls("blessingsBar", frame, { size = 18, secure = true,
        close = function()
            if inCombat() then ns.Print(L.BLESS_CLOSE_COMBAT); return end
            Bar.closed = true
            frame:Hide()
            ns.Print(L.BLESS_CLOSED)
        end, closeTip = { L.BLESS_CLOSE_TIP },
        minimize = function() Bar.Update() end, minTip = { L.BLESS_BAR_MIN_TIP } })
    frame.ctl:Hover(head)
    local narrow = UI.IconButton(head, "arrow-left-right", 22, function()
        if inCombat() then ns.Print(L.BLESS_WHEEL_COMBAT); return end
        opt().compact = not compact()
        Bar.Update()
    end)
    narrow:SetPoint("RIGHT")
    narrow.tip, narrow.tipLines = L.BLESS_COMPACT, { L.BLESS_COMPACT_TIP }
    frame.missing:SetPoint("RIGHT", narrow, "LEFT", -6, 0)
    frame.head, frame.quick, frame.narrow = head, quick, narrow
    frame.ctl:Hover(narrow)

    for _, kind in ipairs({ "aura", "seal", "fury", "oath" }) do makeSelfButton(kind) end

    -- cast the next missing blessing (secure); right click: smart assign
    auto = CreateFrame("Button", "LiebeGruesseBlessAuto", frame, "SecureActionButtonTemplate, BackdropTemplate")
    auto:SetSize(WIDTH - 8, 26)
    auto:RegisterForClicks("AnyUp", "AnyDown")
    UI.Skin(auto, "button", "border")
    auto.icon = UI.Icon(auto, "zap", 14, "accent")
    auto.icon:SetPoint("LEFT", 8, 0)
    auto.left = UI.Text(auto, 12, "good", "RIGHT")
    auto.left:SetPoint("RIGHT", -8, 0)
    auto.label = UI.Text(auto, 12, "text")
    auto.label:SetPoint("LEFT", auto.icon, "RIGHT", 8, 0)
    auto.label:SetText(L.BLESS_AUTO)
    -- registered for down and up (the cast follows the key-down setting):
    -- PostClick runs for both, the assignment only once on release
    auto:SetScript("PreClick", function(self, button) if button == "LeftButton" then rangeFix(self, button) end end)
    auto:SetScript("PostClick", function(_, button, down)
        if button == "LeftButton" then noteClick(auto, button) end
        if down then return end
        if button == "RightButton" and not inCombat() then
            B.SmartAssign()
        end
    end)
    auto:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(Theme.Color("accent"))
        UI.Tooltip(self, L.BLESS_AUTO, { L.BLESS_AUTO_TIP_SHORT })
    end)
    auto:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("border")); GameTooltip:Hide() end)
    -- the second key: the next missing NORMAL blessing (no button of its own on
    -- the bar; the key clicks it, see applyKeys)
    local normalBtn = CreateFrame("Button", "LiebeGruesseBlessNormal", frame, "SecureActionButtonTemplate")
    normalBtn:SetSize(1, 1)
    normalBtn:SetPoint("TOPLEFT")
    normalBtn:SetAlpha(0)
    normalBtn:EnableMouse(false)
    normalBtn:RegisterForClicks("AnyUp", "AnyDown")
    normalBtn:SetScript("PreClick", function(self, button) rangeFix(self, button) end)
    normalBtn:SetScript("PostClick", function(self, button) noteClick(self, button) end)
    frame.normalBtn = normalBtn
    frame:HookScript("OnHide", function() if not inCombat() and ClearOverrideBindings then ClearOverrideBindings(frame); frame.keySig = nil end end)

    secureHeader()
    for i = 1, #B.CLASSES do makeRow(i) end
    -- every row knows every pop-out (to hide the others)
    for _, r in ipairs(rows) do
        if r.secureFly then
            for j, f in pairs(flies) do setRef(r, "lg-fly" .. j, f) end
        end
    end
    frame.empty = UI.Text(frame, 11, "muted", "CENTER")
    frame.empty:SetWordWrap(true)
    frame.empty:SetText(L.BLESS_BAR_EMPTY)
    -- the control strip comes out over the whole bar: the panel and its (secure) buttons count as
    -- "over the bar" (insecure post-hooks only show our own strip, and not during combat)
    frame:EnableMouse(true)
    frame.ctl:Hover(auto)
    for _, r in ipairs(rows) do frame.ctl:Hover(r) end
    for _, b in pairs(selfButtons) do frame.ctl:Hover(b) end
    ns.Movers.Attach("blessingsBar", frame)
    -- the button (Overview.lua) stands in while the bar is away
    local function button() if ns.BlessOverview then ns.Debounce("bless-overview", 0.2, ns.BlessOverview.Update) end end
    frame:HookScript("OnShow", button)
    frame:HookScript("OnHide", button)
    -- the live strip lives outside the bar frame: hide it with the bar
    frame:HookScript("OnHide", function()
        if ns.BlessNative and not inCombat() then ns.Safe(ns.BlessNative.Layout, {}) end
    end)
    return frame
end

---------------------------------------------------------------------------
-- Update: texts every time, secure attributes only out of combat
---------------------------------------------------------------------------
local function shouldShow()
    if B.test then return true end
    if not B.Enabled() or not B.IsPaladin() then return false end
    if ns.Movers.ShowSamples() then return true end
    if Bar.closed then return false end
    local o = opt()
    if not o.bar then return false end
    if not ns.InGroup() then return o.solo end
    if o.raidOnly then return ns.InRaid() end
    return true
end

-- what you give the players of a class and whether they have it. Counts
-- every player who gets something from you: your class blessing, or his
-- single one instead. { total, have, left, estimated, players = { { key, unit,
-- name, blessing, single, has, left } }, classUnits, classNeed }
function Bar.RowState(class)
    local me = B.Me()
    local classB = me and me.set and me.set[class]
    local out = { total = 0, have = 0, players = {}, classUnits = {}, classNeed = {} }
    for _, unit in ipairs(B.classUnits[class] or {}) do
        local key = B.unitKey[unit]
        local single = key and me and me.single and me.single[key]
        local b = single or classB
        if b then
            local has, left, est = false, nil, false
            if key then has, left, est = B.SingleState(key, b) end
            if est then out.estimated = true end
            out.total = out.total + 1
            if has then
                out.have = out.have + 1
                if left and (not out.left or left < out.left) then out.left = left end
            end
            local m = key and B.members[key]
            out.players[#out.players + 1] = { key = key, unit = unit, name = m and m.name or unit, blessing = b, single = single ~= nil, has = has, left = left }
            if not single then
                out.classUnits[#out.classUnits + 1] = unit
                if not has then out.classNeed[#out.classNeed + 1] = unit end
            end
        end
    end
    return out
end

-- texts of one class row; safe in combat
local function paintRow(r)
    local class, present = r.cls, not r.absent
    local rs = Bar.RowState(class)
    ns.SetClassIcon(r.class, class)
    r.bless:SetTexture(B.Icon(r.blessing))
    local have, total, left = rs.have, rs.total, rs.left
    if present and total > 0 then
        -- "~": aura data hidden (combat), the numbers are the last known state
        r.count:SetText(opt().counts ~= false and countText(have, total, rs.estimated) or "")
        r.left:SetText(showTimes() and fmtLeft(left) or "")
        r.left:SetTextColor(Theme.Color(left and left < 300 and "warn" or "good"))
    else
        r.count:SetText(Theme.HexColor("muted", "—"))
        r.left:SetText("")
    end
    present = present and total > 0
    tint(r.bg, have, total, present)
    r.mark:SetShown(present and have < total)
    r:SetAlpha(present and 1 or 0.55)
    return rs
end

-- your singles: done (on the player), total (players in the group)
function Bar.SingleCount()
    local done, total = 0, 0
    for _, s in ipairs(B.Singles(B.Me())) do
        total = total + 1
        if B.SingleState(s.key, s.blessing) then done = done + 1 end
    end
    return done, total
end

-- one player in a pop-out: what you give him and whether he has it
local function paintPlayer(b)
    local m = B.members[b.key]
    if not m then return end
    if not ns.SetSpecIcon(b.spec, m.class, B.SpecPoints(b.key, m.class)) then ns.SetClassIcon(b.spec, m.class) end
    b.bless:SetTexture(b.blessing and B.Icon(b.blessing) or nil)
    local name = ns.Names.Display(m.name) or m.name   -- full name (two "Salty"s stay apart)
    local cr, cg, cb = ns.ClassColor(m.class)
    local has, left, est = false, nil, false
    if b.blessing then has, left, est = B.SingleState(b.key, b.blessing) end
    local dead = ns.Call(UnitIsDeadOrGhost, m.unit) or ns.Call(UnitIsConnected, m.unit) == false
    -- class colour unless switched off in its "⋮", then its own colour (or the text colour)
    local o = opt()
    if o.barNameClass ~= false then b.name:SetText(ns.Hex(cr, cg, cb, (est and "~" or "") .. name))
    else
        b.name:SetText((est and "~" or "") .. name)
        local c = o.barNameColor
        if type(c) == "table" then b.name:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1) else b.name:SetTextColor(Theme.Color("text")) end
    end
    -- in combat the game writes the real time over it (Native timers): ours would only be a guess
    local native = has and inCombat() and ns.BlessNative and ns.BlessNative.TimerActive(b.left)
    b.left:SetText(not b.blessing and "" or (has and ((showTimes() and not native) and fmtLeft(left) or "") or Theme.HexColor("bad", L.BLESS_SINGLE_MISSING)))
    if has then b.left:SetTextColor(Theme.Color(left and left < 300 and "warn" or "good")) end
    tint(b.bg, has and 1 or 0, b.blessing and 1 or 0, b.blessing ~= nil)
    b.mark:SetShown(b.single or false)
    b:SetAlpha(dead and 0.5 or 1)
end

-- the wheel of a player button in combat: his class blessing (choice 1, it
-- follows the row), then every blessing you know as his single one (also the
-- class blessing of now: the row may change it in the same fight)
local function playerWheel(b, e, m, class, usableSpell)
    local me = B.Me()
    if not (me and m and usableSpell) or B.test then prepWheel(b, {}); return end
    local key = e.key
    local classB = me.set and me.set[class]
    local options, current = {}, 1
    if classB then
        local normal = B.SpellName(B.SpellFor(classB, "single"))
        local greater = B.SpellName(B.SpellFor(classB, "greater"))
        options[1] = { value = false, g = greater or normal, s = normal, apply = function()
            b.blessing, b.single = (me.set and me.set[class]) or classB, false
            B.CombatSingle(me, key, nil)
        end }
    end
    for _, x in ipairs(B.LIST) do
        if B.CanCast(me, x.key) then
            local spell = B.SpellName(B.SpellFor(x.key, "single"))
            if spell then
                local bk = x.key
                options[#options + 1] = { value = bk, g = spell, s = spell, apply = function()
                    b.blessing, b.single = bk, true
                    B.CombatSingle(me, key, bk)
                end }
                if e.single and e.blessing == bk then current = #options end
            end
        end
    end
    setSecure(b, { ["lg-wclass"] = classB ~= nil })
    prepWheel(b, options, current, true)
end

-- fills a pop-out with players (outside of combat): list of { key, blessing, single, pinned }
local function fillFly(i, row, list)
    local fly = flies[i]
    if not fly then return end
    local n = math.min(#list, MAX_PLAYERS)
    local hasFly = opt().players ~= false and n > 0
    fly:ClearAllPoints()
    if Bar.Side() == "right" then fly:SetPoint("TOPLEFT", row, "TOPRIGHT", 0, 2)
    else fly:SetPoint("TOPRIGHT", row, "TOPLEFT", 0, 2) end
    fly:SetHeight(math.max(1, n) * PROW_H + 4)
    for j = 1, n do
        local e, b = list[j], playerButton(fly, j)
        b.key, b.blessing, b.single, b.pinned = e.key, e.blessing, e.single, e.pinned
        paintPlayer(b)
        local m = B.members[e.key]
        -- left: greater (his class blessing), right: normal; a single is always the normal one
        local spell = e.blessing and B.SpellName(B.SpellFor(e.blessing, "single"))
        local greater = e.blessing and not e.single and B.SpellName(B.SpellFor(e.blessing, "greater"))
        local ok = (spell or greater) and m and usable(m.unit)
        -- a greater blessing reaches the whole class: he is out of range at the
        -- click → someone of his class in range gets it (the normal one stays his)
        b.lgPick1 = (ok and greater and row.cls) and B.classUnits[row.cls] or nil
        setSecure(b, { type1 = ok and "spell" or nil, spell1 = ok and (greater or spell) or nil, unit1 = ok and m.unit or nil,
            type2 = (ok and spell) and "spell" or nil, spell2 = ok and spell or nil, unit2 = (ok and spell) and m.unit or nil })
        playerWheel(b, e, m, row.cls, ok and spell)
        b:Show()
    end
    for j = n + 1, #fly.buttons do fly.buttons[j]:Hide(); fly.buttons[j].key = nil end
    -- the row hands a class blessing picked in combat to these buttons
    local kids = {}
    for j = 1, n do kids[#kids + 1] = fly.buttons[j] end
    for j, kid in ipairs(kids) do setRef(row, "lg-kid" .. j, kid) end
    setSecure(row, { ["lg-kids"] = #kids })
    row.hasFly = hasFly
    row.flyList = list
    setSecure(row, { ["lg-hasfly"] = hasFly or false })
    if B.test then row:SetAttribute("lg-hasfly", hasFly or nil) end
    if not hasFly then fly:Hide() end
end

-- players of a class with what you give each of them
local function classPlayers(class)
    local me = B.Me()
    local out = {}
    for _, unit in ipairs(B.classUnits[class] or {}) do
        local key = B.unitKey[unit]
        if key then
            local single = me and me.single and me.single[key]
            out[#out + 1] = { key = key, blessing = me and B.Gives(me, key, class), single = single ~= nil,
                pinned = me and me.pinned and me.pinned[key] or false }
        end
    end
    return out
end

-- Righteous Fury by name when the client has no name for the id (other id on WoW: Forever)
local FURY_NAMES = { "Righteous Fury", "Zorn der Gerechtigkeit" }
local function furyName()
    local name = B.SpellName(Bar.FURY[1])
    if type(name) == "string" and name ~= "" then return name end
    for _, n in ipairs(FURY_NAMES) do
        if C_Spell and C_Spell.GetSpellInfo then
            local info = ns.Call(C_Spell.GetSpellInfo, n)
            if type(info) == "table" and info.spellID then return info.name or n, info.spellID end
        end
    end
    return FURY_NAMES[1]
end
-- state of a self icon: green border while on, red while off, grey without a target
local function paintState(b, active, known)
    local role = not known and "border" or (active and "good" or "bad")
    b:SetBackdropBorderColor(Theme.Color(role))
    b.icon:SetDesaturated(known and not active or false)
    b.icon:SetAlpha((known and not active) and 0.6 or 1)
end
-- self buff buttons (aura / seal / fury): which one, cast attributes, green while on
local function paintOath(b, combat)
    local name, id, known = Bar.OathSpell()
    if not known and not B.test then return false end
    local key = opt().oathTarget
    local m = key and B.members[key]
    local unit = m and m.unit or "target"
    b.spell = name
    b.active = m and readOath(not combat and m.unit or nil, key, name) or false
    b.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and ns.Call(C_Spell.GetSpellTexture, id)) or (GetSpellTexture and ns.Call(GetSpellTexture, id)) or 135981)
    b.target = m and ns.ColorName(m.name, m.class) or nil
    paintState(b, b.active, m ~= nil)
    b.timerIds, b.timerUnit = { Bar.OATH[1], id }, m and m.unit or nil
    if not combat then
        setSecure(b, { type1 = "spell", spell1 = name, unit1 = unit })
        -- wheel in combat: the next player (same order as outside of combat)
        local options, current = {}, 1
        for i, t in ipairs(Bar.OathTargets()) do
            local tkey = t.key
            options[#options + 1] = { u = t.m.unit, apply = function() opt().oathTarget = tkey; Bar.Update() end }
            if tkey == key then current = i end
        end
        prepWheel(b, options, current)
    end
    return true
end
local function paintSelf(kind, b, combat)
    if kind == "oath" then return paintOath(b, combat) end
    local ids = choice(kind)
    local id = ids and knownId(ids)
    local name = id and B.SpellName(id)
    if kind == "fury" then
        local n, fid = furyName()
        name, id = n, fid or id
    end
    b.spell = name
    local buffs = ownBuffs
    b.active = name and buffs[name] or false
    b.icon:SetTexture(id and ((C_Spell and C_Spell.GetSpellTexture and ns.Call(C_Spell.GetSpellTexture, id)) or (GetSpellTexture and ns.Call(GetSpellTexture, id))) or (kind == "fury" and 135962) or nil)
    paintState(b, b.active, name ~= nil)
    -- time left: seal and Righteous Fury (an aura has none)
    b.timerIds, b.timerUnit = nil, nil
    if kind ~= "aura" and name then
        local list = {}
        for _, v in ipairs(ids or {}) do list[#list + 1] = v end
        if id then list[#list + 1] = id end
        b.timerIds, b.timerUnit = list, "player"
    end
    if not combat then
        setSecure(b, { type1 = name and "spell" or nil, spell1 = name, unit1 = "player" })
        -- wheel in combat: the next aura / seal you know
        if kind == "aura" or kind == "seal" then
            local options, current = {}, 1
            local now = Bar.SelfChoice(kind)
            for i, it in ipairs(Bar.SelfChoices(kind == "aura" and Bar.AURAS or Bar.SEALS)) do
                local v = it.value
                options[#options + 1] = { g = B.SpellName(it.id) or it.text, apply = function() Bar.CombatSelfSpell(kind, v) end }
                if v == now then current = i end
            end
            prepWheel(b, options, current)
        end
    end
    return name ~= nil
end

-- aura / seal picked with the wheel in combat: the bar follows now, your aura
-- reaches the other paladins after the fight
function Bar.CombatSelfSpell(kind, v)
    opt()[kind .. "Spell"] = v
    if kind == "aura" then
        local me = B.Me()
        if me then me.aura = B.OwnAura() end
        ns.AfterCombat("bless-aura-share", function()
            local p = B.Me()
            if p then B.Share(p) end
            ns.Fire("LG_BLESSINGS")
        end)
    end
    Bar.Update()
end

-- red number in the header: your blessings that are missing right now
local function paintMissing()
    local n = 0
    for _, r in ipairs(rows) do
        if r:IsShown() and r.cls and not r.absent then
            local rs = Bar.RowState(r.cls)
            n = n + rs.total - rs.have
        end
    end
    frame.missing:SetText(n > 0 and opt().counts ~= false and not compact() and tostring(n) or "")
end

local function combatRefresh()
    for _, r in ipairs(rows) do
        if r:IsShown() then
            if r.cls and r.blessing then paintRow(r) end
            for _, b in ipairs(r.fly and r.fly.buttons or {}) do if b:IsShown() and b.key then paintPlayer(b) end end
        end
    end
    for kind, b in pairs(selfButtons) do if b:IsShown() then paintSelf(kind, b, true) end end
    paintMissing()
end

-- minimised (control strip): the bar goes away and the button stands in; its
-- secure buttons keep their setup, so the keys still cast the next blessing
function Bar.Minimized()
    return ns.Movers.IsMinimized("blessingsBar") and not ns.Movers.active and not B.test
end

-- a class blessing picked with the wheel in combat: the row and the players of
-- its pop-out without a single one show it now, the plan follows
function Bar.CombatClass(row, class, blessing)
    local me = B.Me()
    if not me then return end
    row.blessing = blessing
    for _, b in ipairs(row.fly and row.fly.buttons or {}) do
        if b.key and not b.single then b.blessing = blessing end
    end
    B.CombatSet(me, class, blessing)
end

-- "Cast next": shown, top or bottom, renew below how many minutes, singles too
function Bar.AutoOpts()
    local o = opt()
    return { shown = o.autoBtn ~= false, bottom = o.autoPos == "bottom",
        renew = math.max(1, math.min(15, tonumber(o.autoRenew) or 5)) * 60, singles = o.autoSingles ~= false }
end

function Bar.Update()
    if frame and inCombat() then
        if frame:IsShown() then readOwnBuffs(); combatRefresh() end
        return
    end
    if not shouldShow() then
        if frame and frame:IsShown() and not inCombat() then frame:Hide() end
        Bar.ApplyKeys()   -- (a minimised bar holds keys without being shown)
        return
    end
    if not create() then return end
    if not B.Me() then B.Rebuild() end
    local me = B.Me()
    -- first time on this character: fill in your own blessings right away,
    -- so the bar works without a click on Smart assign
    local char = ns.Database.Char()
    -- (done once something was assigned: right after login the spells can be unknown yet)
    if me and not B.test and not char.blessingsAuto and not Bar.autoRunning and not inCombat() and not next(me.set or {}) then
        me.can = B.OwnSkills()
        local any = false
        for _, v in pairs(me.can) do if v > 0 then any = true end end
        Bar.autoRunning = true   -- Suggest calls Update again
        local ok = any and B.Suggest(true)
        Bar.autoRunning = false
        if ok and next(me.set or {}) then
            char.blessingsAuto = true
            ns.Print(L.BLESS_AUTO_FIRST)
            return   -- Suggest has updated the bar
        end
    end
    readOwnBuffs()
    local o = opt()
    local set = me and me.set or {}
    -- solo every assigned class gets a row, so you can see and change your plan
    local solo = not ns.InGroup() and not B.test
    local c = compact()
    local width = Bar.Width()
    frame:SetWidth(width)
    -- compact: window and view switch (smart assign: right click on "Cast next")
    frame.smart:SetShown(not c)
    local y = HEAD_H + 4
    -- self buffs on top: one row of icons, hidden when none is switched on
    local size = c and ICON_S_COMPACT or ICON_S
    local x, icons = 4, 0
    for _, kind in ipairs({ "aura", "seal", "fury", "oath" }) do
        local b = selfButtons[kind]
        local want = o[kind] == true
        if kind == "oath" then want = o.oath ~= false end   -- on by default, shown only when known
        local on = want and B.IsPaladin() or (B.test and want)
        if on and paintSelf(kind, b, false) then
            b:SetSize(size, size)
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y); b:Show()
            x = x + size + 3
            icons = icons + 1
        else
            b:Hide()
        end
    end
    if icons > 0 then y = y + size + 4 end
    auto:SetWidth(width - 8)
    auto.label:SetShown(not c)
    local ao = Bar.AutoOpts()
    local autoShown = ao.shown
    auto:SetShown(autoShown)
    if autoShown and not ao.bottom then
        auto:ClearAllPoints(); auto:SetPoint("TOPLEFT", 4, -y)
        y = y + 26 + 4
    end
    local n = 0
    local nextCast, nextNormal
    local shortest
    local function candidate(score, spell, unit, blessing, pick, wait)
        if not nextCast or score > nextCast.score then
            nextCast = { score = score, spell = spell, unit = unit, blessing = blessing, pick = pick, wait = wait }
        end
    end
    -- the same for the second key: normal blessings only
    local function candidateNormal(score, spell, unit, pick)
        if not nextNormal or score > nextNormal.score then
            nextNormal = { score = score, spell = spell, unit = unit, pick = pick }
        end
    end
    for _, class in ipairs(B.CLASSES) do
        local classB = set[class]
        local units = B.classUnits[class]
        local present = units and #units > 0
        local rs = present and Bar.RowState(class) or nil
        -- a row for every class you bless, and for classes where you only give singles
        local singleB
        for _, e in ipairs(rs and rs.players or {}) do if e.single and not singleB then singleB = e.blessing end end
        -- everyone of the class present gets a single from you: the row is about
        -- the singles (icon and click), not the class blessing nobody takes
        local classUsed = classB ~= nil and (not present or (rs and #rs.classUnits > 0))
        local blessing = (classUsed and classB) or singleB or classB
        if blessing and (present or (solo and classB)) then
            n = n + 1
            local r = rows[n]
            r.cls, r.blessing, r.absent = class, blessing, not present
            layoutRow(r)
            rs = paintRow(r)
            local left = rs.left
            if present and left and (not shortest or left < shortest) then shortest = left end
            if not present then
                setSecure(r, { type1 = false, spell1 = false, unit1 = false, type2 = false, spell2 = false, unit2 = false })
                prepWheel(r, {})
                fillFly(n, r, {})
            else
                local greater = classUsed and B.SpellName(B.SpellFor(classB, "greater")) or nil
                local normal = classUsed and B.SpellName(B.SpellFor(classB, "single")) or nil
                -- right click: normal blessing on the next one missing it (class blessing
                -- first, then a single); nobody missing: someone with the class blessing
                local sSpell, sUnit, sPool
                if normal and #rs.classNeed > 0 then
                    sSpell, sPool = normal, rs.classUnits
                    sUnit = pickUnit(class, normal, rs.classNeed, rs.classUnits, classB)
                else
                    for _, e in ipairs(rs.players) do
                        if e.single and not e.has and usable(e.unit) then
                            sSpell = B.SpellName(B.SpellFor(e.blessing, "single")); sUnit, sPool = e.unit, { e.unit }
                            if sSpell then break end
                        end
                    end
                    if not sSpell and normal and #rs.classUnits > 0 then
                        sSpell, sPool = normal, rs.classUnits
                        sUnit = pickUnit(class, normal, nil, rs.classUnits, classB)
                    end
                end
                local gUnit = greater and pickUnit(class, greater, rs.classNeed, nil, classB)
                -- a greater blessing waits until everyone of the class is in sight (option)
                local away = greater and Bar.OutOfSight(rs.classUnits)
                -- who else may get it when the chosen one is out of range at the click
                local classList = pickList(rs.classNeed, rs.classUnits)
                local sList = (sPool == rs.classUnits) and classList or nil
                -- left click: always the blessing the row shows – the class blessing
                -- (greater, else the normal one on someone of the class who gets it);
                -- only a row of singles casts the next single. Singles of a class
                -- row: right click, pop-out, "Cast next".
                local lSpell, lUnit, lPick
                if greater then lSpell, lUnit, lPick = greater, gUnit, classList
                elseif normal and #rs.classUnits > 0 then
                    lSpell, lUnit, lPick = normal, pickUnit(class, normal, rs.classNeed, rs.classUnits, classB), classList
                elseif not classUsed then lSpell, lUnit, lPick = sSpell, sUnit, sList end
                r.lgPick1 = lPick
                r.lgPick2 = sList
                r.lgWait = (greater and opt().waitAll ~= false) and { units = rs.classUnits, spell = greater, unit = gUnit } or nil
                setSecure(r, {
                    type1 = (lSpell and lUnit and not away) and "spell" or nil, spell1 = lUnit and lSpell or nil, unit1 = lUnit,
                    type2 = (sSpell and sUnit) and "spell" or nil, spell2 = sUnit and sSpell or nil, unit2 = sUnit,
                })
                rotation(r, class, sUnit, sPool == rs.classUnits and rs.classNeed or nil, byLeft(sPool or {}, classB))
                -- wheel in combat: every blessing you may give this class
                local wopts, wcur = {}, 1
                if classUsed and me and not B.test then
                    for _, x in ipairs(B.LIST) do
                        if B.CanCast(me, x.key) and (x.key == classB or not B.TakenBy(me, class, x.key)) then
                            local nrm = B.SpellName(B.SpellFor(x.key, "single"))
                            if nrm then
                                local bk, row = x.key, r
                                wopts[#wopts + 1] = { value = bk, g = B.SpellName(B.SpellFor(bk, "greater")) or nrm, s = nrm,
                                    apply = function() Bar.CombatClass(row, class, bk) end }
                                if bk == classB then wcur = #wopts end
                            end
                        end
                    end
                end
                prepWheel(r, wopts, wcur, normal ~= nil and sSpell == normal)
                fillFly(n, r, classPlayers(class))
                -- the next cast: the class with the most missing, then the shortest time left;
                -- class blessings first (a greater one replaces your single on that class)
                -- (a waiting greater blessing is skipped: the next class comes first)
                if (#rs.classNeed > 0 or (left and left < ao.renew)) and classUsed and lSpell and lUnit and not away then
                    candidate(1000000 + #rs.classNeed * 10000 - (left or 0), lSpell, lUnit, classB, lPick, r.lgWait)
                end
                if classUsed and normal and #rs.classUnits > 0 and (#rs.classNeed > 0 or (left and left < ao.renew)) then
                    local nUnit = pickUnit(class, normal, rs.classNeed, rs.classUnits, classB)
                    if nUnit then candidateNormal(1000000 + #rs.classNeed * 10000 - (left or 0), normal, nUnit, classList) end
                end
                for _, e in ipairs(rs.players) do
                    local spell = e.single and B.SpellName(B.SpellFor(e.blessing, "single"))
                    if ao.singles and spell and usable(e.unit) and (not e.has or (e.left and e.left < ao.renew)) then
                        candidate(e.has and -(e.left or 0) or 5000, spell, e.unit, e.blessing)
                        candidateNormal(e.has and -(e.left or 0) or 5000, spell, e.unit)
                    end
                end
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 4, -y)
            r:Show()
            y = y + ROW_H
        end
    end
    local mini = Bar.Minimized()
    if mini then n = 0 end
    for i = n + 1, #B.CLASSES do rows[i]:Hide(); if flies[i] then flies[i]:Hide() end end
    -- live status strip (drawn by the game, also in combat)
    if ns.BlessNative then
        local live = {}
        if not B.test then
            for i = 1, n do
                local r = rows[i]
                local classB = B.Me() and B.Me().set and B.Me().set[r.cls]
                if not r.absent and classB then
                    live[#live + 1] = { row = r, units = Bar.RowState(r.cls).classUnits, blessing = classB }
                end
            end
        end
        ns.Safe(ns.BlessNative.Layout, live)
    end
    -- times drawn by the game: players of the pop-outs (in combat), seal / Righteous Fury / oath
    if ns.BlessNative and ns.BlessNative.Timers then
        local list = {}
        if not B.test and not mini then
            local tx, ty = num(o.barTimeX), num(o.barTimeY)
            for i = 1, n do
                local r = rows[i]
                for _, b in ipairs((showTimes() and r.fly and r.fly.buttons) or {}) do
                    local m = b.key and b.blessing and b:IsShown() and B.members[b.key]
                    if m then
                        list[#list + 1] = { source = b.left, owner = b, unit = m.unit, ids = Bar.BlessIds(b.blessing), combatOnly = true,
                            place = function(a) a:SetPoint("RIGHT", b, "RIGHT", -5 + tx, ty); a:SetSize(48, 14) end }
                    end
                end
            end
            for _, b in pairs(selfButtons) do
                if b:IsShown() and b.timerIds and b.timerUnit then
                    list[#list + 1] = { source = b.time, owner = b, unit = b.timerUnit, ids = b.timerIds }
                end
            end
        end
        ns.Safe(ns.BlessNative.Timers, list)
    end
    local nb = frame.normalBtn
    nb.lgPick1 = nextNormal and nextNormal.pick or nil
    setSecure(nb, { type1 = nextNormal and "spell" or nil, spell1 = nextNormal and nextNormal.spell, unit1 = nextNormal and nextNormal.unit })
    auto.lgPick1 = nextCast and nextCast.pick or nil
    auto.lgWait = nextCast and nextCast.wait or nil
    setSecure(auto, { type1 = nextCast and "spell" or nil, spell1 = nextCast and nextCast.spell, unit1 = nextCast and nextCast.unit })
    auto.left:SetText(showTimes() and shortest and fmtLeft(shortest) or "")
    auto.left:SetTextColor(Theme.Color(shortest and shortest < ao.renew and "warn" or "good"))
    textLooks()
    -- glow on "Cast next" while a blessing is missing
    ns.Glows.Show(ns.Glows.Host(auto), nextCast and Bar.GlowGet() or nil)
    if autoShown and ao.bottom then
        auto:ClearAllPoints(); auto:SetPoint("TOPLEFT", 4, -(y + 2))
        y = y + 26 + 4
    end
    local empty = n == 0 and not mini
    frame.empty:SetShown(empty)
    if empty then
        frame.empty:ClearAllPoints()
        frame.empty:SetPoint("TOPLEFT", 6, -y)
        frame.empty:SetPoint("TOPRIGHT", -6, -y)
        y = y + 44
    end
    frame:SetHeight(y + 2)
    -- "Move elements" shows the bar's real size
    if Bar.holder then Bar.holder:SetSize(width, y + 2) end
    paintMissing()
    if mini then frame:Hide() else frame:Show() end
    Bar.ApplyKeys()
end

-- every spell id of a blessing (ranks, single and greater): the game's filter for its timer
function Bar.BlessIds(key)
    local b = B.BY_KEY[key]
    local out = {}
    for _, kind in ipairs({ "single", "greater" }) do
        for _, id in ipairs(b and b[kind] or {}) do out[#out + 1] = id end
    end
    return out
end

-- The keys "Cast next" and "Next normal blessing" (Key bindings, LG_BLESSNEXT /
-- LG_BLESSNORMAL) click the secure buttons of the bar while it is shown or minimised; only
-- set again when the keys changed (setting them fires UPDATE_BINDINGS too).
local KEY_BUTTONS = { { "LG_BLESSNEXT", "LiebeGruesseBlessAuto" }, { "LG_BLESSNORMAL", "LiebeGruesseBlessNormal" } }
function Bar.ApplyKeys()
    if inCombat() or not frame or not (SetOverrideBindingClick and ClearOverrideBindings and GetBindingKey) then return end
    local keys, sig = {}, {}
    if (frame:IsShown() or (shouldShow() and Bar.Minimized())) and not B.test then
        for _, kb in ipairs(KEY_BUTTONS) do
            for _, k in ipairs({ GetBindingKey(kb[1]) }) do
                keys[#keys + 1] = { k, kb[2] }
                sig[#sig + 1] = k .. "=" .. kb[2]
            end
        end
    end
    local s = table.concat(sig, ";")
    if frame.keySig == s then return end
    frame.keySig = s
    ClearOverrideBindings(frame)
    for _, e in ipairs(keys) do SetOverrideBindingClick(frame, true, e[1], e[2], "LeftButton") end
end
ns.On("UPDATE_BINDINGS", function() ns.AfterCombat("bless-keys", Bar.ApplyKeys) end)

function Bar.Shown() return frame ~= nil and frame:IsShown() end

-- /lg pp: blessings on screen for anyone – a paladin's own bar, for everyone
-- else (raid lead, assists) the overview as a full list; again: off
function Bar.ToggleShown()
    if ns.InCombat() then ns.Print(L.BLESS_WHEEL_COMBAT); return end
    if not B.Enabled() then ns.Database.SetModule("blessings", true) end
    local o = opt()
    if B.IsPaladin() then
        -- (minimised or closed: the bar comes back instead of going off)
        if not (o.bar and (Bar.Minimized() or Bar.closed)) then o.bar = not o.bar end
        ns.Movers.SetMinimized("blessingsBar", false)
        Bar.closed = nil
        Bar.Update()
        ns.Print(o.bar and L.BLESS_PP_BAR_ON or L.BLESS_PP_BAR_OFF)
    else
        local on = (o.overview or "off") == "off"
        o.overview = on and "always" or "off"
        local Ov = ns.BlessOverview
        if Ov then
            Ov.closed = nil
            Ov.Update()
            if on and Ov.ShouldShow() and B.RosterChanged then B.RosterChanged() end
        end
        ns.Print(on and (ns.InGroup() and L.BLESS_PP_OV_ON or L.BLESS_PP_OV_SOLO) or L.BLESS_PP_OV_OFF)
    end
    ns.Fire("LG_BLESSINGS")
end

-- scale of the bar (also in "Move elements")
function Bar.Scale() return ns.Movers.Scale and ns.Movers.Scale("blessingsBar") or 1 end
function Bar.SetScale(v)
    if inCombat() then return end
    if ns.Movers.SetScale then ns.Movers.SetScale("blessingsBar", v) end
end

---------------------------------------------------------------------------
-- Live preview (settings tab): the bar with sample classes as it looks with
-- the current settings. Plain frames, no secure buttons; drawn only while the
-- settings are on screen (the preview's OnUpdate stops when it is hidden).
---------------------------------------------------------------------------
local SAMPLE_ROWS = {
    { class = "WARRIOR", b = "might", have = 5, total = 5, left = 812,
      players = { { "Thorgar", "might", true, 812 }, { "Brunhild", "kings", true, 1240, single = true }, { "Grimbar", "might", false } } },
    { class = "ROGUE", b = "might", have = 2, total = 3, left = 245 },
    { class = "PRIEST", b = "wisdom", have = 0, total = 3 },
    { class = "MAGE", b = "wisdom", have = 4, total = 4, left = 1490 },
}
local SAMPLE_SELF = { aura = { "Interface\\Icons\\Spell_Holy_DevotionAura", true }, seal = { "Interface\\Icons\\Ability_ThunderBolt", false },
    fury = { 135962, true }, oath = { 135981, true } }

function Bar.PaintPreview(stage, now)
    local o = opt()
    local c = compact()
    local width = Bar.Width()
    local p = stage.bar
    if not p then
        p = {}
        stage.bar = p
        p.box = CreateFrame("Frame", nil, stage)
        p.box:SetPoint("TOPLEFT")
        p.panel = UI.Panel(p.box, "bg", "border")
        p.head = {}
        for i, icon in ipairs({ "layout-grid", "sparkles", "arrow-left-right" }) do
            local h = CreateFrame("Frame", nil, p.panel, "BackdropTemplate")
            h:SetSize(22, 22)
            UI.Round(h)
            h:SetBackdropColor(1, 1, 1, 0.04); h:SetBackdropBorderColor(1, 1, 1, 0.12)
            h.icon = UI.Icon(h, icon, 12, "textDim"); h.icon:SetPoint("CENTER")
            p.head[i] = h
        end
        p.self = {}
        for _, kind in ipairs({ "aura", "seal", "fury", "oath" }) do
            local b = CreateFrame("Frame", nil, p.panel, "BackdropTemplate")
            UI.Skin(b, "rowAlt", "border")
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            ns.Theme.Crop(b.icon)
            b.icon:SetTexture(SAMPLE_SELF[kind][1])
            p.self[kind] = b
        end
        p.auto = CreateFrame("Frame", nil, p.panel, "BackdropTemplate")
        p.auto:SetHeight(26)
        UI.Skin(p.auto, "button", "border")
        p.auto.icon = UI.Icon(p.auto, "zap", 14, "accent"); p.auto.icon:SetPoint("LEFT", 8, 0)
        p.auto.left = UI.Text(p.auto, 12, "good", "RIGHT"); p.auto.left:SetPoint("RIGHT", -8, 0)
        p.auto.label = UI.Text(p.auto, 12, "text"); p.auto.label:SetPoint("LEFT", p.auto.icon, "RIGHT", 8, 0)
        p.auto.label:SetText(L.BLESS_AUTO)
        p.rows = {}
        for i = 1, #SAMPLE_ROWS do
            local r = CreateFrame("Frame", nil, p.panel)
            r:SetHeight(ROW_H - 2)
            rowTexts(r)
            p.rows[i] = r
        end
        p.fly = CreateFrame("Frame", nil, p.box, "BackdropTemplate")
        UI.Skin(p.fly, "bg", "border")
        p.fly:SetSize(FLY_W, #SAMPLE_ROWS[1].players * PROW_H + 4)
        p.fly.buttons = {}
        for j = 1, #SAMPLE_ROWS[1].players do
            local b = CreateFrame("Frame", nil, p.fly)
            b:SetSize(FLY_W - 4, PROW_H - 2)
            b:SetPoint("TOPLEFT", 2, -2 - (j - 1) * PROW_H)
            b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetTexture(Theme.WHITE); b.bg:SetAllPoints()
            b.base = UI.Fill(b, "row", "BACKGROUND"); b.base:SetAllPoints(); b.base:SetDrawLayer("BACKGROUND", -1)
            b.mark = UI.Fill(b, "accent", "ARTWORK")
            b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:SetWidth(2)
            b.spec = b:CreateTexture(nil, "ARTWORK"); b.spec:SetSize(16, 16); b.spec:SetPoint("LEFT", 5, 0)
            b.bless = b:CreateTexture(nil, "ARTWORK"); b.bless:SetSize(18, 18); b.bless:SetPoint("LEFT", b.spec, "RIGHT", 4, 0)
            ns.Theme.Crop(b.bless)
            b.left = UI.Text(b, 12, "good", "RIGHT"); b.left:SetPoint("RIGHT", -5, 0)
            b.name = UI.Text(b, 12, "text"); b.name:SetPoint("LEFT", b.bless, "RIGHT", 6, 0); b.name:SetPoint("RIGHT", b.left, "LEFT", -4, 0)
            b.name:SetWordWrap(false)
            p.fly.buttons[j] = b
        end
    end
    local tick = now % 60   -- the times run down a little
    local function timeText(fs, left)
        left = left and math.max(0, left - tick)
        fs:SetText(showTimes() and left and fmtLeft(left) or "")
        fs:SetTextColor(Theme.Color(left and left < 300 and "warn" or "good"))
    end
    -- header: window, smart assign … compact view (no smart assign when narrow)
    local hx = 4
    for i, h in ipairs(p.head) do
        local show = not c or i ~= 2
        h:SetShown(show)
        h:ClearAllPoints()
        if i == 3 then h:SetPoint("TOPRIGHT", p.panel, "TOPRIGHT", -4, -4)
        elseif show then h:SetPoint("TOPLEFT", p.panel, "TOPLEFT", hx, -4); hx = hx + 25 end
    end
    local y = HEAD_H + 4
    local size, x, icons = c and ICON_S_COMPACT or ICON_S, 4, 0
    for _, kind in ipairs({ "aura", "seal", "fury", "oath" }) do
        local b = p.self[kind]
        local want = (kind == "oath") and o.oath ~= false or o[kind] == true
        b:SetShown(want)
        if want then
            local on = SAMPLE_SELF[kind][2]
            b:SetSize(size, size)
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", p.panel, "TOPLEFT", x, -y)
            b:SetBackdropBorderColor(Theme.Color(on and "good" or "bad"))
            b.icon:SetDesaturated(not on); b.icon:SetAlpha(on and 1 or 0.6)
            x = x + size + 3
            icons = icons + 1
        end
    end
    if icons > 0 then y = y + size + 4 end
    p.auto:SetWidth(width - 8)
    p.auto:ClearAllPoints(); p.auto:SetPoint("TOPLEFT", p.panel, "TOPLEFT", 4, -y)
    p.auto.label:SetShown(not c)
    Bar.TextLook(p.auto.left, o, "barTime", 12)
    p.auto.left:ClearAllPoints(); p.auto.left:SetPoint("RIGHT", -8 + num(o.barTimeX), num(o.barTimeY))
    timeText(p.auto.left, SAMPLE_ROWS[2].left)
    y = y + 26 + 4
    local firstY = y
    for i, sr in ipairs(SAMPLE_ROWS) do
        local r = p.rows[i]
        layoutRow(r)
        ns.SetClassIcon(r.class, sr.class)
        r.bless:SetTexture(B.Icon(sr.b))
        Bar.TextLook(r.count, o, "barCount", 13)
        Bar.TextLook(r.left, o, "barTime", 13)
        r.count:SetText(o.counts ~= false and countText(sr.have, sr.total) or "")
        timeText(r.left, sr.left)
        tint(r.bg, sr.have, sr.total, true)
        r.mark:SetShown(sr.have < sr.total)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", p.panel, "TOPLEFT", 4, -y)
        r:Show()
        y = y + ROW_H
    end
    p.panel:SetSize(width, y + 2)
    p.panel:ClearAllPoints()
    -- pop-out of the first class (player buttons), on the side the bar opens to
    local fly = o.players ~= false
    local right = Bar.Side() == "right"
    p.fly:SetShown(fly)
    local flyW = fly and FLY_W or 0
    if fly then
        for j, e in ipairs(SAMPLE_ROWS[1].players) do
            local b = p.fly.buttons[j]
            ns.SetClassIcon(b.spec, SAMPLE_ROWS[1].class)
            b.bless:SetTexture(B.Icon(e[2]))
            Bar.TextLook(b.name, o, "barName", 12)
            Bar.TextLook(b.left, o, "barTime", 12)
            b.left:ClearAllPoints(); b.left:SetPoint("RIGHT", -5 + num(o.barTimeX), num(o.barTimeY))
            if o.barNameClass ~= false then
                local cr, cg, cb = ns.ClassColor(SAMPLE_ROWS[1].class)
                b.name:SetText(ns.Hex(cr, cg, cb, e[1]))
            else
                b.name:SetText(e[1])
                local col = o.barNameColor
                if type(col) == "table" then b.name:SetTextColor(col[1] or 1, col[2] or 1, col[3] or 1) else b.name:SetTextColor(Theme.Color("text")) end
            end
            if e[3] then timeText(b.left, e[4]) else b.left:SetText(Theme.HexColor("bad", L.BLESS_SINGLE_MISSING)) end
            tint(b.bg, e[3] and 1 or 0, 1, true)
            b.mark:SetShown(e.single or false)
        end
    end
    if right then p.panel:SetPoint("TOPLEFT", p.box, "TOPLEFT", 0, 0) else p.panel:SetPoint("TOPLEFT", p.box, "TOPLEFT", flyW + 4, 0) end
    p.fly:ClearAllPoints()
    if right then p.fly:SetPoint("TOPLEFT", p.rows[1], "TOPRIGHT", 4, 2) else p.fly:SetPoint("TOPRIGHT", p.rows[1], "TOPLEFT", -4, 2) end
    local w = width + (fly and flyW + 4 or 0)
    local h = math.max(y + 2, fly and firstY + p.fly:GetHeight() or 0)
    p.box:SetSize(w, h)
    local scale = Bar.Scale()
    p.box:SetScale(scale)
    return w * scale, h * scale
end

ns.On("LG_BLESSINGS", function() Bar.Update() end)
-- a theme change resets every font: put the own looks back on
if Theme.OnApply then Theme.OnApply(function() textLooks(true) end) end
-- closed with the cross: back after a zone change, when joining a group or from the page
local function reopen() if Bar.closed then Bar.closed = nil; ns.After(1, Bar.Update) end end
ns.On("PLAYER_ENTERING_WORLD", reopen)
ns.On("GROUP_JOINED", reopen)
function Bar.Reopen() reopen() end
ns.On("LG_MOVERS", function() ns.AfterCombat("bless-bar", Bar.Update) end)
ns.On("LG_MODULES", function() ns.AfterCombat("bless-bar", Bar.Update) end)
ns.On("PLAYER_REGEN_ENABLED", function() ns.After(0.5, Bar.Update) end)
ns.On("LG_READY", function()
    Bar.holder = ns.Movers.Anchor("blessingsBar", L.BLESS_BAR, { "RIGHT", "RIGHT", -40, 120 }, WIDTH, 120, nil, { icon = "sparkles", scalable = true,
        preview = function(kit)
            for i = 1, 2 do kit:Rect(4 + (i - 1) * 25, 4, 22, 22, i == 2 and "accentDim" or "button", 1) end
            kit:Rect(4, 30, nil, 26, "button", 1, 4)
            kit:Icon("zap", 12, 36, 14, "accent")
            kit:Rows(6, 60, ROW_H - 2, { icon = true, bar = true, right = 26, gap = 2 })
        end,
        settings = function() ns.Window.ShowSettings("blessings", L.BLESS_BAR) end,
        -- dragged: "auto" may open the pop-outs to the other side now
        onFollow = function() if frame and frame:IsShown() then ns.AfterCombat("bless-bar", Bar.Update) end end })
    if B.IsPaladin() then ns.After(5, Bar.Update) end
end)

-- Appearance › Glows
ns.Glows.RegisterSite({
    id = "blessings", card = "blessings", cardTitle = L.PAGE_BLESSINGS, order = 40,
    label = L.BLESS_NEXT_GLOW, page = "blessings",
    get = function() return Bar.GlowGet() end,
    set = function(field, v) Bar.GlowSet(field, v); if Bar.Update then Bar.Update() end end,
})
