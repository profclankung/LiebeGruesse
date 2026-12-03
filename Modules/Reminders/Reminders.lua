-- Buffs & consumables: a row of icons for what is missing on you – buff food,
-- flask, elixir, weapon oil / stone, your own class buffs and anything you
-- add yourself (an item or a spell). An icon also shows when the buff runs
-- out soon (with the time left). A click uses the best item you carry or
-- casts the buff (secure buttons, set outside of combat). A low health
-- warning (also in combat) and an optional thank-you whisper when someone
-- buffs you. Movable ("Move elements", the padlock, Shift + drag).
--
-- Performance: nothing polls. It reads your buffs when they change
-- (UNIT_AURA player), when bags, gear, zone, group or combat change, and once
-- more when the next buff reaches its warning time. The time texts tick only
-- while an icon with a time is on screen.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit

local Rem = {}
ns.Reminders = Rem

-- best first; the first one you carry is used by a click
local FOOD = { 21023, 20452, 13931, 13928, 18254, 13927, 18045, 21217, 12218, 13810, 13813 }
local FLASKS = { 13512, 13510, 13511, 13513, 13506 }
local ELIXIRS = { 13452, 9206, 13454, 9264, 21546, 20007, 13445, 20004, 3825 }
-- oils and stones, then the rogue poisons (instant, deadly, crippling, mind-numbing, wound)
local WEAPON = { 20749, 20748, 18262, 12404, 12643, 8928, 20844, 3776, 9186, 10922 }

-- built-in reminders. kind: "food" | "flask" | "elixir" (aura class of the raid
-- check), "weapon" (temporary weapon enchant on slot 16 / 17), "spell" (one of
-- spells is on you; class = only for that class), "reagent" (fewer than min of
-- the items in your bags; needs = only when you know one of these spells),
-- "ammo" (ammo slot), "durability" (lowest gear durability), "custom" (own ones)
Rem.BUILTIN = {
    { key = "food", kind = "food", items = FOOD, icon = 133943, on = true },
    { key = "flask", kind = "flask", items = FLASKS, icon = 134821, on = true },
    { key = "elixir", kind = "elixir", items = ELIXIRS, icon = 134735, on = true },
    { key = "weaponMH", kind = "weapon", slot = 16, items = WEAPON, icon = 134421, on = true },
    { key = "weaponOH", kind = "weapon", slot = 17, items = WEAPON, icon = 134421, on = true },
    { key = "durability", kind = "durability", icon = 136241, on = true },
    -- reagents of your class
    { key = "seeds", kind = "reagent", class = "DRUID", items = { 17038, 17037, 17036, 17035, 17034 }, min = 2, needs = { 20484 }, on = true },
    { key = "thornroot", kind = "reagent", class = "DRUID", items = { 17026 }, min = 10, needs = { 21849 }, on = true },
    { key = "symbolKings", kind = "reagent", class = "PALADIN", items = { 21177 }, min = 20, needs = { 25898, 25782, 25894, 25916, 25918 }, on = true },
    { key = "symbolDivinity", kind = "reagent", class = "PALADIN", items = { 17033 }, min = 1, needs = { 19752 }, on = true },
    { key = "soulShards", kind = "reagent", class = "WARLOCK", items = { 6265 }, min = 5, on = true },
    { key = "arcanePowder", kind = "reagent", class = "MAGE", items = { 17020 }, min = 10, needs = { 23028 }, on = true },
    { key = "runeTeleport", kind = "reagent", class = "MAGE", items = { 17031 }, min = 2, needs = { 3561, 3562, 3563, 3565, 3566, 3567 }, on = false },
    { key = "runePortal", kind = "reagent", class = "MAGE", items = { 17032 }, min = 2, needs = { 10059, 11416, 11417, 11418, 11419, 11420 }, on = false },
    { key = "candles", kind = "reagent", class = "PRIEST", items = { 17029, 17028 }, min = 10, needs = { 21562 }, on = true },
    { key = "ankh", kind = "reagent", class = "SHAMAN", items = { 17030 }, min = 1, needs = { 20608 }, on = true },
    { key = "flashPowder", kind = "reagent", class = "ROGUE", items = { 5140 }, min = 5, needs = { 1856 }, on = true },
    { key = "ammo", kind = "ammo", class = "HUNTER", min = 200, icon = 132382, on = true },
    -- class buffs (off: switch on what you want)
    { key = "mageInt", kind = "spell", class = "MAGE", spells = { 1459 }, on = false },
    { key = "mageArmor", kind = "spell", class = "MAGE", spells = { 6117, 7302, 168 }, on = false },
    { key = "priestFort", kind = "spell", class = "PRIEST", spells = { 1243 }, on = false },
    { key = "priestFire", kind = "spell", class = "PRIEST", spells = { 588 }, on = false },
    { key = "druidMark", kind = "spell", class = "DRUID", spells = { 1126 }, on = false },
    { key = "druidThorns", kind = "spell", class = "DRUID", spells = { 467 }, on = false },
    { key = "lockArmor", kind = "spell", class = "WARLOCK", spells = { 706, 687 }, on = false },
    { key = "shamanShield", kind = "spell", class = "SHAMAN", spells = { 324 }, on = false },
    { key = "hunterAspect", kind = "spell", class = "HUNTER", spells = { 13165, 13163 }, on = false },
    { key = "hunterTrueshot", kind = "spell", class = "HUNTER", spells = { 19506 }, on = false },
}
local byKey = {}
for i, r in ipairs(Rem.BUILTIN) do r.order = i; byKey[r.key] = r end

local DEFAULTS = {
    enabled = true,
    where = "instance",     -- always | group | instance | raid
    noCombat = true,        -- hidden in combat (secure icons can't change there)
    warn = 5,               -- minutes left that count as "runs out soon" (0 = only missing)
    click = true,           -- a click uses the item / casts the buff
    onlyCarried = true,     -- item reminders only when you carry one
    size = 36, gap = 4, names = true, times = true, grow = "RIGHT",
    on = {},                -- [key] = true / false (unset: the built-in default)
    custom = {},            -- { { name = buff name, item = id or nil, spell = id or nil, on = true } }
    durPct = 30,            -- durability below this (percent) shows the repair icon
    lowHealth = false, lowPct = 35, lowSize = 22, lowColor = { 1, 0.25, 0.2 },
    thanks = false,
}
function Rem.Settings()
    local s = Q.Settings("reminders", DEFAULTS)
    -- the first version showed items you don't carry: from now on only carried ones (once)
    if not s.v2 then s.v2 = true; s.onlyCarried = true end
    return s
end
-- how many of a reagent / how much ammo is enough (own value in the settings)
function Rem.Min(r)
    local own = Rem.Settings().min
    return tonumber(own and own[r.key]) or r.min or 1
end
-- middle click on an icon: hidden until you log out or reload
Rem.sessionHidden = false
function Rem.HideForSession()
    Rem.sessionHidden = true
    ns.Print(L.REM_HIDDEN_SESSION)
    Rem.Update()
end
local function moduleOn()
    local st = ns.Database.Settings()
    return not (st.modules and st.modules.reminders == false)
end

---------------------------------------------------------------------------
-- Items and spells
---------------------------------------------------------------------------
local function itemCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = f and ns.Call(f, id) or 0
    return ns.Num(n) and n or 0
end
local function itemIcon(id)
    local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    return (f and ns.Call(f, id)) or 134400
end
local function itemName(id)
    local f = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
    local n = f and ns.Call(f, id)
    return type(n) == "string" and n or nil
end
Rem.ItemIcon, Rem.ItemName, Rem.ItemCount = itemIcon, itemName, itemCount

-- the first item of a list you carry: id, count
function Rem.BestItem(list)
    for _, id in ipairs(list or {}) do
        local n = itemCount(id)
        if n > 0 then return id, n end
    end
end

-- a spell you know (by name: ranks share it): name, id
local function known(id)
    local name = Q.SpellName(id)
    if not name then return nil end
    if IsPlayerSpell and ns.Call(IsPlayerSpell, id) then return name, id end
    if GetSpellInfo and ns.Call(GetSpellInfo, name) then return name, id end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = ns.Call(C_Spell.GetSpellInfo, name)
        if type(info) == "table" and info.spellID then return name, id end
    end
end

---------------------------------------------------------------------------
-- The list: built-in (for your class) and your own, with their switches
---------------------------------------------------------------------------
local function playerClass()
    local _, c = ns.Call(UnitClass, "player")
    return c
end

function Rem.IsOn(r)
    if r.custom then return r.data.on ~= false end
    local v = Rem.Settings().on[r.key]
    if v == nil then return r.on end
    return v
end
function Rem.SetOn(r, v)
    if r.custom then r.data.on = v and true or false
    else
        local s = Rem.Settings()
        if v == r.on then s.on[r.key] = nil else s.on[r.key] = v and true or false end
    end
    Rem.Update()
end

-- every reminder that applies to you: built-in ones of your class (or for all)
-- and your own ones; each { key, kind, … , custom, data }
function Rem.List(allClasses)
    local out, class = {}, playerClass()
    for _, r in ipairs(Rem.BUILTIN) do
        if allClasses or not r.class or r.class == class then out[#out + 1] = r end
    end
    for i, c in ipairs(Rem.Settings().custom) do
        out[#out + 1] = { key = "custom" .. i, kind = "custom", custom = true, data = c, index = i,
            items = c.item and { c.item } or nil, spells = c.spell and { c.spell } or nil, buff = c.name }
    end
    return out
end

function Rem.Title(r)
    if r.custom then return r.data.label or r.data.name or "?" end
    if r.kind == "spell" then
        local names = {}
        for _, id in ipairs(r.spells) do names[#names + 1] = Q.SpellName(id) or ("#" .. id) end
        return table.concat(names, " / ")
    end
    if r.kind == "reagent" then return itemName(r.items[1]) or L["REM_" .. r.key:upper()] or r.key end
    return L["REM_" .. r.key:upper()] or r.key
end
function Rem.Icon(r)
    if r.custom then
        if r.data.item then return itemIcon(r.data.item) end
        if r.data.spell then return Q.SpellIcon(r.data.spell) or 134400 end
        return 134400
    end
    if r.kind == "spell" then return Q.SpellIcon(r.spells[1]) or 134400 end
    if r.kind == "reagent" then return itemIcon(r.items[1]) end
    local best = Rem.BestItem(r.items)
    return best and itemIcon(best) or r.icon or 134400
end

-- Adds an own reminder from "item:…" links, item ids, spell ids or names.
-- Returns the entry or nil, reason.
function Rem.AddCustom(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, L.REM_ADD_EMPTY end
    local item = tonumber(text:match("item:(%d+)"))
    local spell = tonumber(text:match("spell:(%d+)"))
    local num = tonumber(text)
    local entry
    if item or (num and itemName(num)) then
        item = item or num
        local spellName = GetItemSpell and ns.Call(GetItemSpell, item)
        if C_Item and C_Item.GetItemSpell and not spellName then spellName = ns.Call(C_Item.GetItemSpell, item) end
        local name = type(spellName) == "string" and spellName or itemName(item)
        if not name then return nil, L.REM_ADD_UNKNOWN end
        entry = { name = name, item = item, label = itemName(item) or name, on = true }
    else
        spell = spell or num
        local name = spell and Q.SpellName(spell) or nil
        if not name and not spell then
            -- a plain name: the buff you want to see on you
            name = text
            local info = C_Spell and C_Spell.GetSpellInfo and ns.Call(C_Spell.GetSpellInfo, text)
            if type(info) == "table" and info.spellID then spell = info.spellID end
        end
        if not name then return nil, L.REM_ADD_UNKNOWN end
        entry = { name = name, spell = spell, on = true }
    end
    for _, c in ipairs(Rem.Settings().custom) do
        if c.name == entry.name then return nil, L.REM_ADD_DUP end
    end
    table.insert(Rem.Settings().custom, entry)
    Rem.Update()
    return entry
end
function Rem.RemoveCustom(index)
    table.remove(Rem.Settings().custom, index)
    Rem.Update()
end

-- class buff names for /lg test spellids (name -> first id)
function Rem.ScanNames()
    local out = {}
    for _, r in ipairs(Rem.BUILTIN) do
        for _, id in ipairs(r.spells or {}) do
            local n = Q.SpellName(id)
            if n then out[n] = out[n] or id end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- State: what is missing or runs out soon
---------------------------------------------------------------------------
local function auraMap()
    local byName, byKind = {}, {}
    local RC = ns.RaidCheck
    for _, a in ipairs(RC and RC.Auras("player") or {}) do
        if a.name then byName[a.name] = a end
        local kind = RC and RC.Kind(a)
        if kind and not byKind[kind] then byKind[kind] = a end
    end
    return byName, byKind
end

-- the temporary enchant of one hand: nil when there is no weapon in it (a
-- shield or an off-hand item counts as none), else has, seconds left
local function weaponState(slot)
    local id = ns.Call(GetInventoryItemID, "player", slot)
    if not id then return nil end
    if slot == 17 and C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, _, _, classID = ns.Call(C_Item.GetItemInfoInstant, id)
        if classID ~= 2 then return nil end
    end
    local hasMH, mhExp, _, _, hasOH, ohExp = ns.Call(GetWeaponEnchantInfo)
    local has, exp
    if slot == 16 then has, exp = hasMH, mhExp else has, exp = hasOH, ohExp end
    return has and true or false, (has and ns.Num(exp)) and exp / 1000 or nil
end

-- lowest durability of your gear in percent (nil: nothing with durability)
local function durability()
    local low
    for slot = 1, 18 do
        local cur, max = ns.Call(GetInventoryItemDurability, slot)
        if ns.Num(cur) and ns.Num(max) and max > 0 then
            local p = cur / max * 100
            if not low or p < low then low = p end
        end
    end
    return low
end
Rem.Durability = durability

local function knowsAny(ids)
    if not ids then return true end
    for _, id in ipairs(ids) do if known(id) then return true end end
    return false
end

-- one reminder: { r, missing, left (seconds) or nil, item, count, spell }
local function evaluate(r, byName, byKind, warnS)
    local e = { r = r }
    local has, left
    -- reagents, ammo, durability: a number below its limit (nothing to click)
    if r.kind == "reagent" then
        if not knowsAny(r.needs) then return nil end
        local total = 0
        for _, id in ipairs(r.items) do total = total + itemCount(id) end
        if total >= Rem.Min(r) then return nil end
        e.missing, e.plain, e.count = true, true, total
        e.label = ("%d/%d"):format(total, Rem.Min(r))
        return e
    elseif r.kind == "ammo" then
        if not ns.Call(GetInventoryItemID, "player", 18) then return nil end
        local n = ns.Call(GetInventoryItemCount, "player", 0)
        n = ns.Num(n) and n or 0
        if n >= Rem.Min(r) then return nil end
        e.missing, e.plain, e.label = true, true, tostring(n)
        return e
    elseif r.kind == "durability" then
        local low = durability()
        if not low or low >= (tonumber(Rem.Settings().durPct) or 30) then return nil end
        e.missing, e.plain, e.label = true, true, ("%d%%"):format(math.floor(low + 0.5))
        return e
    end
    if r.kind == "food" or r.kind == "flask" or r.kind == "elixir" then
        local a = byKind[r.kind]
        has = a ~= nil
        if a and ns.Num(a.exp) and a.exp > 0 then left = a.exp - GetTime() end
    elseif r.kind == "weapon" then
        has, left = weaponState(r.slot)
        if has == nil then return nil end   -- no weapon in that hand
    elseif r.kind == "spell" then
        local any = false
        for _, id in ipairs(r.spells) do
            local name, kid = known(id)
            if name then
                any = true
                e.spell = e.spell or name
                local a = byName[name]
                if a then has = true; if ns.Num(a.exp) and a.exp > 0 then left = a.exp - GetTime() end end
            end
        end
        if not any then return nil end   -- you don't know it (yet)
    elseif r.kind == "custom" then
        local a = byName[r.buff]
        has = a ~= nil
        if a and ns.Num(a.exp) and a.exp > 0 then left = a.exp - GetTime() end
        if r.data.spell and not r.data.item then
            local name = known(r.data.spell)
            e.spell = name
        end
    end
    if r.items then e.item, e.count = Rem.BestItem(r.items) end
    e.left = left
    e.missing = not has
    e.soon = has and left ~= nil and warnS > 0 and left <= warnS
    if not e.missing and not e.soon then return nil end
    if Rem.Settings().onlyCarried and r.items and not r.spells and not e.item then return nil end
    return e
end

-- where the reminders may show at all
function Rem.Allowed()
    local s = Rem.Settings()
    if not s.enabled or not moduleOn() then return false end
    if s.noCombat and ns.InCombat() then return false end
    local where = s.where
    if where == "always" then return true end
    local inInstance, kind = ns.Call(IsInInstance)
    if where == "group" then return IsInGroup() or inInstance == true end
    if where == "raid" then return kind == "raid" end
    return inInstance == true and (kind == "party" or kind == "raid")
end

-- what shows now: list of entries (also used by the page)
function Rem.Missing()
    local s = Rem.Settings()
    local byName, byKind = auraMap()
    local warnS = (tonumber(s.warn) or 0) * 60
    local out = {}
    for _, r in ipairs(Rem.List()) do
        if Rem.IsOn(r) then
            local e = evaluate(r, byName, byKind, warnS)
            if e then out[#out + 1] = e end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
local frame, holder
local buttons = {}

local function fmtLeft(sec)
    if not sec then return "" end
    if sec >= 60 then return ("%dm"):format(math.floor(sec / 60 + 0.5)) end
    return ("%ds"):format(math.max(0, math.floor(sec)))
end

-- looks of one icon (also the page's preview: plain frames with the same parts)
function Rem.NewIcon(parent, secure)
    local b
    if secure then
        b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate, BackdropTemplate")
        -- left / right use the item; the middle button is not a click here (it hides them)
        b:RegisterForClicks("LeftButtonUp", "LeftButtonDown", "RightButtonUp", "RightButtonDown")
        b:HookScript("OnMouseUp", function(_, button) if button == "MiddleButton" then Rem.HideForSession() end end)
    else
        b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    end
    b:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    b:SetBackdropColor(0, 0, 0, 0.7)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1); b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.time = b:CreateFontString(nil, "OVERLAY")
    b.time:SetPoint("CENTER", 0, 0)
    b.count = b:CreateFontString(nil, "OVERLAY")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.name = b:CreateFontString(nil, "OVERLAY")
    b.name:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.name:SetJustifyH("CENTER")
    b.name:SetWordWrap(false)
    return b
end

-- e = { r, missing, soon, left, item, count, spell }
function Rem.PaintIcon(b, e, s)
    s = s or Rem.Settings()
    b:SetSize(s.size, s.size)
    local r = e.r
    b.icon:SetTexture(e.item and itemIcon(e.item) or Rem.Icon(r))
    -- missing: red edge; runs out soon: yellow edge and the time; nothing to use: grey
    local role = e.missing and "bad" or "warn"
    b:SetBackdropBorderColor(Theme.Color(role))
    local usable = e.plain or e.item or e.spell or not (r.items or r.spells)
    b.icon:SetDesaturated(not usable)
    b.icon:SetAlpha(usable and 1 or 0.55)
    Theme.SetFont(b.time, Theme.Font(true), math.max(10, math.floor(s.size * 0.34)), "OUTLINE")
    b.time:SetText(e.label or ((s.times and e.soon and e.left) and fmtLeft(e.left) or ""))
    b.time:SetTextColor(1, 0.85, 0.3)
    Theme.SetFont(b.count, Theme.Font(), math.max(8, math.floor(s.size * 0.28)), "OUTLINE")
    b.count:SetText((not e.plain and e.count and e.count > 1) and e.count or "")
    Theme.SetFont(b.name, Theme.Font(), 10, "OUTLINE")
    b.name:SetWidth(Rem.CellWidth and Rem.CellWidth(s) or s.size)
    b.name:SetText(s.names and Rem.Title(r) or "")
    b.name:SetTextColor(Theme.Color(e.missing and "text" or "warn"))
end

-- x, y of icon i (0-based) and the block size
-- width of one cell: the icon, or with names the room the name needs (names never run into each other)
local NAME_W = 64
local function cellW(s) return s.names and math.max(s.size, NAME_W) or s.size end
Rem.CellWidth = cellW
local function spot(i, n, s)
    local cw = cellW(s)
    local step = cw + s.gap
    local inset = (cw - s.size) / 2   -- the icon sits in the middle of its cell
    local lineH = s.size + (s.names and 14 or 0)
    if s.grow == "DOWN" then return inset, -i * (lineH + s.gap), cw, n * (lineH + s.gap) - s.gap end
    if s.grow == "LEFT" then return (n - 1 - i) * step + inset, 0, n * step - s.gap, lineH end
    return i * step + inset, 0, n * step - s.gap, lineH
end
Rem.Spot = spot

local function setAction(b, e)
    if InCombatLockdown() then return end
    local s = Rem.Settings()
    local a = {}
    if s.click then
        if e.r.kind == "weapon" and e.item then
            a.type, a.macrotext = "macro", ("/use item:%d\n/use %d"):format(e.item, e.r.slot or 16)
        elseif e.plain then
            a.type = nil   -- reagents, ammo, repair: nothing to click
        elseif e.item then
            a.type, a.item = "item", "item:" .. e.item
        elseif e.spell then
            a.type, a.spell, a.unit = "spell", e.spell, "player"
        end
    end
    for _, k in ipairs({ "type", "item", "spell", "unit", "macrotext" }) do b:SetAttribute(k, a[k]) end
end

local function iconTip(self)
    local e = self.entry
    if not e then return end
    local lines = {}
    if e.plain then
        local k = e.r.kind
        lines[#lines + 1] = Theme.HexColor("bad", k == "durability" and L.REM_TIP_REPAIR:format(e.label)
            or k == "ammo" and L.REM_TIP_AMMO:format(e.label) or L.REM_TIP_REAGENT:format(e.count or 0, Rem.Min(e.r)))
    elseif e.missing then lines[#lines + 1] = Theme.HexColor("bad", L.REM_TIP_MISSING)
    elseif e.left then lines[#lines + 1] = Theme.HexColor("warn", L.REM_TIP_SOON:format(fmtLeft(e.left))) end
    if e.item then lines[#lines + 1] = L.REM_TIP_USE:format(itemName(e.item) or ("#" .. e.item), e.count or 0)
    elseif e.spell then lines[#lines + 1] = L.REM_TIP_CAST:format(e.spell)
    elseif e.r.items and not e.plain then lines[#lines + 1] = Theme.HexColor("muted", L.REM_TIP_NONE) end
    lines[#lines + 1] = Theme.HexColor("muted", L.REM_TIP_MIDDLE)
    UI.Tooltip(self, Rem.Title(e.r), lines)
end

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseReminders", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:SetSize(40, 40)
    frame:EnableMouse(true)   -- (the padlock: the element is reached with the mouse)
    frame:Hide()
    -- time texts: once a second, only while an icon with a time shows
    local acc = 0
    ns.OnUpdate(frame, "Reminders.lua: times", function(_, elapsed)
        if not frame.timed then return end
        acc = acc + elapsed
        if acc < 1 then return end
        acc = 0
        local s = Rem.Settings()
        for _, b in ipairs(buttons) do
            local e = b.entry
            if b:IsShown() and e and e.left then
                e.left = e.left - 1
                b.time:SetText(e.label or (s.times and e.soon and fmtLeft(e.left) or ""))
            end
        end
    end)
    ns.Movers.Attach("reminders", frame)
end

function Rem.Samples()
    return {
        { r = byKey.food, missing = true, item = FOOD[2], count = 6 },
        { r = byKey.flask, soon = true, left = 240, item = FLASKS[1], count = 2 },
        { r = byKey.weaponMH, missing = true, item = WEAPON[1], count = 3 },
        { r = byKey.durability, missing = true, plain = true, label = "23%" },
    }
end

local nextCheck
function Rem.Update()
    if InCombatLockdown() then
        -- (secure icons: no new layout in combat; it follows when the fight ends)
        Rem.pending = true
        Rem.UpdateHealth()
        return
    end
    Rem.pending = nil
    local sample = Q.Sample("reminders")
    local list
    if sample then list = Rem.Samples()
    elseif Rem.Allowed() and not Rem.sessionHidden then list = Rem.Missing()
    else list = {} end
    if #list == 0 then
        if frame then frame:Hide() end
        Rem.UpdateHealth()
        return
    end
    if not frame then create() end
    local s = Rem.Settings()
    local n = #list
    local timed = false
    for i, e in ipairs(list) do
        local b = buttons[i]
        if not b then
            b = Rem.NewIcon(frame, true)
            b:SetScript("OnEnter", iconTip)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            buttons[i] = b
        end
        b.entry = e
        Rem.PaintIcon(b, e, s)
        setAction(b, e)
        local x, y = spot(i - 1, n, s)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        b:Show()
        if e.soon and e.left then timed = true end
    end
    for i = n + 1, #buttons do buttons[i]:Hide(); buttons[i].entry = nil end
    local _, _, w, h = spot(0, n, s)
    frame:SetSize(math.max(1, w), math.max(1, h))
    if holder then holder:SetSize(math.max(1, w), math.max(1, h)) end
    frame.timed = timed
    frame:Show()
    Rem.UpdateHealth()
end

-- the next buff that reaches its warning time: read again then (one timer, no polling)
local function planNext()
    if nextCheck then nextCheck:Cancel(); nextCheck = nil end
    local s = Rem.Settings()
    local warnS = (tonumber(s.warn) or 0) * 60
    if warnS <= 0 or not s.enabled or not moduleOn() then return end
    local soonest
    for _, a in ipairs(ns.RaidCheck and ns.RaidCheck.Auras("player") or {}) do
        if ns.Num(a.exp) and a.exp > 0 then
            local t = a.exp - GetTime() - warnS
            if t > 0 and (not soonest or t < soonest) then soonest = t end
        end
    end
    if soonest and C_Timer and C_Timer.NewTimer then
        nextCheck = C_Timer.NewTimer(soonest + 0.5, function() nextCheck = nil; Rem.Refresh() end)
    end
end

function Rem.Refresh()
    ns.Debounce("reminders", 0.3, function()
        Rem.Update()
        planNext()
    end)
end

---------------------------------------------------------------------------
-- Low health (also in combat: a plain text, nothing secure)
---------------------------------------------------------------------------
local health
function Rem.UpdateHealth(forceSample)
    local s = Rem.Settings()
    local want = (s.lowHealth and moduleOn()) or forceSample
    if not want then if health then health:Hide() end return end
    local pct
    if forceSample or Q.Sample("reminders") then pct = 20
    else
        local hp, max = ns.Call(UnitHealth, "player"), ns.Call(UnitHealthMax, "player")
        if not ns.Num(hp) or not ns.Num(max) or max <= 0 then if health then health:Hide() end return end
        if ns.Call(UnitIsDeadOrGhost, "player") then if health then health:Hide() end return end
        pct = hp / max * 100
    end
    if pct > (tonumber(s.lowPct) or 35) then if health then health:Hide() end return end
    if not health then
        health = CreateFrame("Frame", "LiebeGruesseLowHealth", UIParent)
        health:SetFrameStrata("HIGH")
        health:SetSize(240, 30)
        health.text = health:CreateFontString(nil, "OVERLAY")
        health.text:SetPoint("CENTER")
        ns.Movers.Attach("remindHealth", health)
    end
    local c = s.lowColor or DEFAULTS.lowColor
    Theme.SetFont(health.text, Theme.Font(true), s.lowSize or 22, "OUTLINE")
    health.text:SetTextColor(c[1], c[2], c[3])
    health.text:SetText(L.REM_LOW_TEXT:format(math.floor(pct + 0.5)))
    health:SetWidth(math.max(120, (health.text:GetStringWidth() or 200) + 20))
    health:Show()
end
ns.On("UNIT_HEALTH", function(_, unit)
    if unit ~= "player" or not Rem.Settings().lowHealth then return end
    Rem.UpdateHealth()
end)

---------------------------------------------------------------------------
-- Thank-you whisper: someone else gave you a long buff (out of combat,
-- once per player and minute)
---------------------------------------------------------------------------
local thanked = {}
local function thanks(info)
    local s = Rem.Settings()
    if not s.thanks or not moduleOn() or ns.InCombat() then return end
    if ns.IsSecret(info) or type(info) ~= "table" or ns.IsSecret(info.addedAuras) or type(info.addedAuras) ~= "table" then return end
    for _, a in ipairs(info.addedAuras) do
        if type(a) == "table" and not ns.IsSecret(a) then
            local src, name, dur = a.sourceUnit, a.name, a.duration
            if type(src) == "string" and not ns.IsSecret(src) and src ~= "player" and type(name) == "string" and not ns.IsSecret(name)
                and ns.Num(dur) and dur >= 60 and not ns.Call(UnitIsUnit, src, "player") and ns.Call(UnitIsPlayer, src) then
                local who = ns.Call(UnitName, src)
                if type(who) == "string" and (not thanked[who] or GetTime() - thanked[who] > 60) then
                    thanked[who] = GetTime()
                    local msg = ns.Messages.Format("buffThanks", { player = who, buff = name })
                    pcall(SendChatMessage, msg, "WHISPER", nil, who)
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.On("UNIT_AURA", function(_, unit, info)
    if unit ~= "player" then return end
    if Rem.Settings().thanks then thanks(info) end
    if Rem.Settings().enabled then Rem.Refresh() end
end)
for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "UPDATE_INVENTORY_DURABILITY",
    "GROUP_ROSTER_UPDATE", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
    ns.On(ev, function() if Rem.Settings().enabled or Rem.pending then Rem.Refresh() end end)
end
ns.On("UNIT_INVENTORY_CHANGED", function(_, unit) if unit == "player" and Rem.Settings().enabled then Rem.Refresh() end end)
-- the fight starts (still allowed here): out of sight when they hide in combat
ns.On("PLAYER_REGEN_DISABLED", function()
    if frame and frame:IsShown() and Rem.Settings().noCombat and not Q.Sample("reminders") then frame:Hide() end
end)
ns.On("LG_MOVERS", function() Rem.Update() end)
ns.On("LG_QOL", function(_, key) if key == "reminders" then Rem.Update(); Rem.UpdateHealth() end end)
ns.On("LG_MODULES", function() Rem.Refresh() end)

ns.On("LG_READY", function()
    local s = Rem.Settings()
    holder = ns.Movers.Anchor("reminders", L.REM_MOVER, { "CENTER", "CENTER", 0, 160 }, s.size * 3, s.size, nil,
        { icon = "bell", scalable = true, settings = function() ns.Window.ShowSettings("reminders") end,
          preview = function(kit)
              for i = 0, 2 do kit:Rect(i * (kit.h + 4), 0, kit.h, kit.h, i == 1 and "warn" or "bad", 0.6) end
          end })
    ns.Movers.Anchor("remindHealth", L.REM_LOW_MOVER, { "CENTER", "CENTER", 0, 220 }, 240, 30, nil,
        { icon = "info", settings = function() ns.Window.ShowSettings("reminders") end,
          preview = function(kit) kit:Rect(kit.w * 0.15, kit.h / 2 - 5, kit.w * 0.7, 10, "bad", 0.8) end })
    Rem.Refresh()
end)
