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
-- since 1.2.1 every reminder starts off – you switch on what you want (the
-- module stays on). r.wasOn: the default before, kept for who had it already.
for i, r in ipairs(Rem.BUILTIN) do r.order = i; byKey[r.key] = r; r.wasOn = r.on; r.on = false end

local DEFAULTS = {
    enabled = true,
    where = "instance",     -- always | group | instance | raid
    noCombat = true,        -- hidden in combat (secure icons can't change there)
    warn = 0,               -- minutes left that count as "runs out soon" (0 = only missing)
    click = true,           -- a click uses the item / casts the buff
    onlyCarried = true,     -- item reminders only when you carry one
    size = 36, gap = 4, names = true, times = true, grow = "RIGHT",
    on = {},                -- [key] = true / false (unset: the built-in default)
    custom = {},            -- { { name = buff name, item = id or nil, spell = id or nil, on = true } }
    durPct = 30,            -- durability below this (percent) shows the repair icon
    lowHealth = false, lowPct = 35, lowSize = 22, lowColor = { 1, 0.25, 0.2 },
    thanks = false,
    tooltips = true,        -- the icon's tooltip while the mouse is over it
    -- where they show: open world, dungeons, raids, battlegrounds / arenas
    zones = { world = false, dungeon = true, raid = true, pvp = false },
    -- text reminders on what you wear: { type = "shield" | "item", item = id,
    -- when = "on" | "off", text = "…", on = true }
    conditions = {},
    textSize = 18, textColor = { 1, 0.82, 0.25 },
    -- the icons glow: "none" | "pulse" (the edge pulses) | "dashes" (dashes run around it)
    glow = "pulse", glowColor = { 1, 0.8, 0.2 },
    glowSize = 2,           -- thickness of the pulsing edge
    glowSpeed = 1,          -- how fast pulse and light breathe (1 = normal)
    glowLines = 8,          -- pixel glow: number of lines
    glowPixelSpeed = 5,     -- pixel glow: 1–8 (higher = faster)
    -- weapon oil / poison: also when it runs out within this many minutes (0: only missing)
    weaponWarn = 1,
    -- [key] = item id a click uses first (food, flask, elixir, oil per hand; unset: the best you carry)
    pick = {},
}
function Rem.Settings()
    local s = Q.Settings("reminders", DEFAULTS)
    -- (an older install: its settings went through the earlier steps already)
    local existing = s.v4 ~= nil
    -- the first version showed items you don't carry: from now on only carried ones (once)
    if not s.v2 then s.v2 = true; s.onlyCarried = true end
    -- "where" became a choice of places (once, from the old setting)
    if not s.v3 then
        s.v3 = true
        local w = s.where
        if w == "always" then s.zones = { world = true, dungeon = true, raid = true, pvp = true }
        elseif w == "raid" then s.zones = { world = false, dungeon = false, raid = true, pvp = false }
        elseif w == "group" then s.zones = { world = true, dungeon = true, raid = true, pvp = false }
        else s.zones = { world = false, dungeon = true, raid = true, pvp = false } end
    end
    -- buffs remind only when missing (the old default was 5 minutes before they run out);
    -- weapon oil / poison has its own time (1 minute)
    if not s.v4 then
        s.v4 = true
        if s.warn == 5 then s.warn = 0 end
    end
    -- reminders start off now: who had the addon keeps what was on for him (once)
    if not s.v5 then
        s.v5 = true
        if existing then
            s.on = s.on or {}
            for _, r in ipairs(Rem.BUILTIN) do
                if s.on[r.key] == nil and r.wasOn then s.on[r.key] = true end
            end
        end
    end
    -- 1.2.3: every reminder off once for everyone (built-in, own ones and gear
    -- texts) – switch on again what you want
    if not s.v6 then
        s.v6 = true
        s.on = {}
        for _, c in ipairs(s.custom or {}) do c.on = false end
        for _, c in ipairs(s.conditions or {}) do c.on = false end
    end
    s.per = s.per or {}
    return s
end

---------------------------------------------------------------------------
-- One reminder's own settings (right-click on its tile): glow and colour,
-- warning time, places, only before a pull. Unset: the settings of all.
---------------------------------------------------------------------------
-- the reminder's own table (create: make it when there is none)
function Rem.Per(r, create)
    if r.custom then
        if create and not r.data.per then r.data.per = {} end
        return r.data.per
    end
    local s = Rem.Settings()
    if create and not s.per[r.key] then s.per[r.key] = {} end
    return s.per[r.key]
end
function Rem.SetPer(r, k, v)
    local p = Rem.Per(r, true)
    p[k] = v
    if next(p) == nil and not r.custom then Rem.Settings().per[r.key] = nil end
    Rem.Refresh()
end
-- the glow of a reminder as a spec (UI/Glows.lua): its own values > the
-- Reminders look. r nil: the module's look itself.
local GLOW_KEYS = { style = "glow", mode = "glowMode", color = "glowColor", lines = "glowLines",
    thickness = "glowSize", speed = "glowPixelSpeed", bg = "glowBg", bgColor = "glowBgColor", breathe = "glowSpeed" }
Rem.GLOW_KEYS = GLOW_KEYS
local function glowField(s, p, field)
    local k = GLOW_KEYS[field]
    local v = p and p[k]
    if v == nil then v = s[k] end
    return v
end
function Rem.GlowOf(r)
    local s, p = Rem.Settings(), r and Rem.Per(r)
    local spec = {}
    for field in pairs(GLOW_KEYS) do spec[field] = glowField(s, p, field) end
    -- older settings have no mode: a colour from your class is "class", else "custom"
    if not spec.mode then spec.mode = (type(spec.color) == "table" and spec.color.m == "class") and "class" or "custom" end
    return spec
end
-- does this reminder have a glow of its own (style set on it)?
function Rem.HasOwnGlow(r)
    local p = Rem.Per(r)
    return p ~= nil and p.glow ~= nil
end
-- one field of a glow: r nil = the module's look, else the reminder's own
function Rem.SetGlow(r, field, v)
    local k = GLOW_KEYS[field]
    if not k then return end
    if r then
        Rem.SetPer(r, k, v)
    else
        Rem.Settings()[k] = v
        Rem.Refresh()
    end
end
-- a reminder's own glow taken away (it follows the module's look again)
function Rem.ClearOwnGlow(r)
    local p = Rem.Per(r)
    if not p then return end
    for _, k in pairs(GLOW_KEYS) do p[k] = nil end
    if next(p) == nil and not r.custom then Rem.Settings().per[r.key] = nil end
    Rem.Refresh()
end
-- minutes before it runs out that count as "soon" (0: only when missing)
function Rem.WarnOf(r)
    local s, p = Rem.Settings(), Rem.Per(r)
    if p and p.warn ~= nil then return tonumber(p.warn) or 0 end
    if r.kind == "weapon" then return tonumber(s.weaponWarn) or 0 end
    return tonumber(s.warn) or 0
end
-- may it show in this place?
function Rem.ZoneOK(r, place)
    local s, p = Rem.Settings(), Rem.Per(r)
    local zones = (p and p.zones) or s.zones or {}
    return zones[place or Rem.Place()] == true
end
function Rem.PrepullOnly(r)
    local p = Rem.Per(r)
    return p and p.prepull == true or false
end

-- Before a pull: from a ready check or a pull countdown until it ends (the
-- game's countdown, and the pull timers of the usual boss addons)
Rem.prepullUntil = 0
function Rem.InPrepull() return GetTime() < (Rem.prepullUntil or 0) end
local prepullTimer
local function prepull(seconds)
    Rem.prepullUntil = seconds > 0 and (GetTime() + seconds) or 0
    if prepullTimer then prepullTimer:Cancel(); prepullTimer = nil end
    if seconds > 0 and C_Timer and C_Timer.NewTimer then
        prepullTimer = C_Timer.NewTimer(seconds + 0.2, function() prepullTimer = nil; Rem.Refresh() end)
    end
    Rem.Refresh()
end
Rem.Prepull = prepull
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

-- Your choice of which one a click uses (buff food, flask, elixir, oil per hand):
-- picked by a right-click on the icon or in the tile's menu on the page
Rem.PICK_KINDS = { food = true, flask = true, elixir = true, weapon = true }
function Rem.Picked(r)
    if not (r and Rem.PICK_KINDS[r.kind]) then return nil end
    local p = Rem.Settings().pick
    return p and tonumber(p[r.key]) or nil
end
-- the reminder's items, your choice first
function Rem.Order(r)
    local list = r.items or {}
    local p = Rem.Picked(r)
    if not p then return list end
    local out = { p }
    for _, id in ipairs(list) do if id ~= p then out[#out + 1] = id end end
    return out
end
-- the one a click uses now: id, count
function Rem.BestFor(r) return Rem.BestItem(Rem.Order(r)) end
-- the ones you carry, in the reminder's order: { { item, count } }
function Rem.Carried(r)
    local out = {}
    for _, id in ipairs(r.items or {}) do
        local n = itemCount(id)
        if n > 0 then out[#out + 1] = { item = id, count = n } end
    end
    return out
end
-- id: the item to use first (nil: the best one you carry)
function Rem.SetPick(r, id)
    local s = Rem.Settings()
    s.pick = s.pick or {}
    s.pick[r.key] = tonumber(id)
    Rem.Refresh()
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
    local best = Rem.BestFor(r)
    return best and itemIcon(best) or r.icon or 134400
end

-- What a text means as an own reminder: "item:…" / "spell:…" links, item
-- ids, spell ids or a buff name. Returns the entry or nil, reason.
function Rem.ParseCustom(text)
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
    return entry
end
-- Adds an own reminder (see Rem.ParseCustom). Returns the entry or nil, reason.
function Rem.AddCustom(text)
    local entry, why = Rem.ParseCustom(text)
    if not entry then return nil, why end
    for _, c in ipairs(Rem.Settings().custom) do
        if c.name == entry.name then return nil, L.REM_ADD_DUP end
    end
    table.insert(Rem.Settings().custom, entry)
    Rem.Update()
    return entry
end
-- Changes an own reminder: what it watches (text as for adding, "" keeps it)
-- and the name it shows ("" = the item's or buff's own name)
function Rem.EditCustom(index, what, label)
    local c = Rem.Settings().custom[index]
    if not c then return nil end
    if what and what ~= "" then
        local entry, why = Rem.ParseCustom(what)
        if not entry then return nil, why end
        c.name, c.item, c.spell = entry.name, entry.item, entry.spell
        if not c.ownLabel then c.label = entry.label end
    end
    if label ~= nil then
        if label == "" then c.label, c.ownLabel = c.item and itemName(c.item) or nil, nil
        else c.label, c.ownLabel = label, true end
    end
    Rem.Update()
    return c
end
-- the limit of a reagent / ammo reminder (nil: back to its default)
function Rem.SetMin(r, v)
    local s = Rem.Settings()
    s.min = s.min or {}
    s.min[r.key] = (v and v ~= r.min) and v or nil
    Rem.Update()
end
function Rem.RemoveCustom(index)
    table.remove(Rem.Settings().custom, index)
    Rem.Update()
end

---------------------------------------------------------------------------
-- Text reminders on what you wear: "shield on" (a tank piece left on), an
-- item worn or not worn (riding gear in a raid, the trinket you forgot …)
---------------------------------------------------------------------------
local function shieldOn()
    local id = ns.Call(GetInventoryItemID, "player", 17)
    if not id or not (C_Item and C_Item.GetItemInfoInstant) then return false end
    local _, _, _, _, _, classID, subID = ns.Call(C_Item.GetItemInfoInstant, id)
    return classID == 4 and subID == 6
end
local function worn(item)
    if not item then return false end
    if IsEquippedItem then return ns.Call(IsEquippedItem, item) == true end
    for slot = 1, 19 do if ns.Call(GetInventoryItemID, "player", slot) == item then return true end end
    return false
end
Rem.ShieldOn, Rem.Worn = shieldOn, worn
-- is condition c true now (switched on, the right place, the gear as it says)?
function Rem.ConditionTrue(c)
    if c.on == false then return false end
    local where = c.where or "always"
    local place = Rem.Place()
    if where == "instance" and place == "world" then return false end
    if where == "raid" and place ~= "raid" then return false end
    local has = c.type == "shield" and shieldOn() or (c.type == "item" and worn(c.item))
    if c.when == "off" then return not has end
    return has
end
function Rem.ConditionTitle(c)
    if c.type == "shield" then return L.REM_COND_SHIELD end
    local n = c.item and itemName(c.item) or (c.item and ("#" .. c.item)) or "?"
    return (c.when == "off" and L.REM_COND_ITEM_OFF or L.REM_COND_ITEM_ON):format(n)
end
function Rem.ConditionIcon(c)
    if c.type == "shield" then return 134955 end
    return c.item and itemIcon(c.item) or 134400
end
function Rem.AddCondition(c)
    if not c or (c.type == "item" and not c.item) then return nil, L.REM_ADD_UNKNOWN end
    c.text = (c.text and c.text ~= "") and c.text or Rem.ConditionTitle(c)
    c.on = true
    table.insert(Rem.Settings().conditions, c)
    Rem.Refresh()
    return c
end
function Rem.RemoveCondition(i)
    table.remove(Rem.Settings().conditions, i)
    Rem.Refresh()
end
-- the texts that show now
function Rem.ActiveTexts(sample)
    if sample then return { L.REM_COND_SAMPLE } end
    local s = Rem.Settings()
    local out = {}
    if not s.enabled or not moduleOn() then return out end
    for _, c in ipairs(s.conditions or {}) do
        if Rem.ConditionTrue(c) then out[#out + 1] = c.text end
    end
    return out
end

-- adding by picking: the buffs you have on you now and the consumables in your bags
function Rem.CurrentBuffs()
    local out, seen = {}, {}
    for _, a in ipairs(ns.RaidCheck and ns.RaidCheck.Auras("player") or {}) do
        if a.name and not seen[a.name] then
            seen[a.name] = true
            out[#out + 1] = { name = a.name, icon = a.icon, spell = a.spellId or a.id }
        end
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    return out
end
function Rem.BagConsumables()
    local out, seen = {}, {}
    local C = C_Container
    local slots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local itemAt = (C and C.GetContainerItemID) or GetContainerItemID
    if not (slots and itemAt) then return out end
    for bag = 0, 4 do
        for slot = 1, (ns.Call(slots, bag) or 0) do
            local id = ns.Call(itemAt, bag, slot)
            if id and not seen[id] then
                seen[id] = true
                local classID
                if C_Item and C_Item.GetItemInfoInstant then classID = select(6, ns.Call(C_Item.GetItemInfoInstant, id)) end
                local useSpell = (GetItemSpell and ns.Call(GetItemSpell, id)) or (C_Item and C_Item.GetItemSpell and ns.Call(C_Item.GetItemSpell, id))
                if classID == 0 and useSpell then
                    out[#out + 1] = { item = id, name = itemName(id) or ("#" .. id), icon = itemIcon(id) }
                end
            end
        end
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    return out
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
    if r.items then e.item, e.count = Rem.BestFor(r) end
    e.left = left
    e.missing = not has
    warnS = Rem.WarnOf(r) * 60
    e.soon = has and left ~= nil and warnS > 0 and left <= warnS
    if not e.missing and not e.soon then return nil end
    if Rem.Settings().onlyCarried and r.items and not r.spells and not e.item then return nil end
    return e
end

-- where the reminders may show at all
-- the place you are in: "world" | "dungeon" | "raid" | "pvp"
function Rem.Place()
    local inInstance, kind = ns.Call(IsInInstance)
    if inInstance ~= true then return "world" end
    if kind == "party" then return "dungeon" end
    if kind == "raid" then return "raid" end
    if kind == "pvp" or kind == "arena" then return "pvp" end
    return "world"
end
Rem.PLACES = { "world", "dungeon", "raid", "pvp" }
function Rem.Allowed()
    local s = Rem.Settings()
    if not s.enabled or not moduleOn() then return false end
    if s.noCombat and ns.InCombat() then return false end
    -- (the places: each reminder its own or the ones of all, see Rem.Missing)
    return true
end

-- what shows now: list of entries (also used by the page)
function Rem.Missing()
    local s = Rem.Settings()
    local byName, byKind = auraMap()
    local warnS = (tonumber(s.warn) or 0) * 60
    local out = {}
    local place, before = Rem.Place(), Rem.InPrepull()
    for _, r in ipairs(Rem.List()) do
        if Rem.IsOn(r) and Rem.ZoneOK(r, place) and (before or not Rem.PrepullOnly(r)) then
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
    local own = ns.Theme.FormatTime(sec); if own then return own end
    if not sec then return "" end
    if sec >= 60 then return ("%dm"):format(math.floor(sec / 60 + 0.5)) end
    return ("%ds"):format(math.max(0, math.floor(sec)))
end

-- looks of one icon (also the page's preview: plain frames with the same parts)
function Rem.NewIcon(parent, secure)
    local b
    if secure then
        b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate, BackdropTemplate")
        -- left uses the item; right opens the choice (food, flask, oil …: which one);
        -- the middle button is not a click here (it hides them)
        b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        b:HookScript("OnMouseUp", function(self, button)
            if button == "MiddleButton" then Rem.HideForSession()
            elseif button == "RightButton" then Rem.TogglePicker(self) end
        end)
    else
        b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    end
    b:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    b:SetBackdropColor(0, 0, 0, 0.7)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1); b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    ns.Theme.Crop(b.icon)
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

-- the frame around an icon: thickness and colour (Appearance › On screen)
local function frameIcon(b, r, g, bl)
    local bw = Theme.IconBorder(1)
    if b.bw ~= bw then
        b.bw = bw
        b:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = math.max(1, bw) })
        b:SetBackdropColor(0, 0, 0, 0.7)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("TOPLEFT", bw, -bw); b.icon:SetPoint("BOTTOMRIGHT", -bw, bw)
    end
    local cr, cg, cb, ca = Theme.IconBorderColor(r, g, bl, 1)
    b:SetBackdropBorderColor(cr, cg, cb, bw == 0 and 0 or (ca or 1))
    ns.Theme.Crop(b.icon)
end
Rem.FrameIcon = frameIcon

-- e = { r, missing, soon, left, item, count, spell }
function Rem.PaintIcon(b, e, s)
    s = s or Rem.Settings()
    b:SetSize(s.size, s.size)
    local r = e.r
    b.icon:SetTexture(e.item and itemIcon(e.item) or Rem.Icon(r))
    -- missing: red edge; runs out soon: yellow edge and the time; nothing to use: grey
    local role = e.missing and "bad" or "warn"
    frameIcon(b, Theme.Color(role))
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
    local spec = Rem.GlowOf(r)
    ns.Glows.ApplySpec(b, spec)
end

-- the glow of an icon: one of the shared styles (UI/Glows.lua)
Rem.GLOWS = ns.Glows.STYLES
function Rem.Glow(b, spec) ns.Glows.ApplySpec(b, spec) end

-- Appearance › Glows: the module's glow and every reminder with a glow of its own
ns.Glows.RegisterSite({
    id = "reminders", card = "reminders", cardTitle = L.PAGE_REMINDERS, order = 10,
    label = L.GLOW_SITE_REM, page = "reminders",
    get = function() return Rem.GlowOf(nil) end,
    set = function(field, v) Rem.SetGlow(nil, field, v) end,
})
ns.Glows.RegisterSite({
    id = "reminders-own", card = "reminders", cardTitle = L.PAGE_REMINDERS, order = 10,
    page = "reminders",
    list = function()
        local out = {}
        for _, r in ipairs(Rem.List(true)) do
            if Rem.HasOwnGlow(r) then
                out[#out + 1] = { id = "rem:" .. r.key, label = Rem.Title(r), sub = L.GLOW_SUB_REM_OWN,
                    get = function() return Rem.GlowOf(r) end,
                    set = function(field, v) Rem.SetGlow(r, field, v) end }
            end
        end
        return out
    end,
})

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
    if not e or Rem.Settings().tooltips == false then return end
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
    if Rem.PICK_KINDS[e.r.kind] then lines[#lines + 1] = Theme.HexColor("muted", L.REM_TIP_RIGHT) end
    lines[#lines + 1] = Theme.HexColor("muted", L.REM_TIP_MIDDLE)
    UI.Tooltip(self, Rem.Title(e.r), lines)
end

---------------------------------------------------------------------------
-- The choice: a right-click on a food / flask / elixir / oil icon opens a row
-- of what you carry of it. A click on one uses it right away and is
-- remembered as the one the icon uses from then on. (Secure buttons: opened
-- and closed only outside of combat.)
---------------------------------------------------------------------------
local picker
local function pickerHide()
    if picker and picker:IsShown() and not InCombatLockdown() then picker:Hide() end
end
Rem.HidePicker = pickerHide

local function pickerButton(i)
    local pb = picker.buttons[i]
    if pb then return pb end
    pb = Rem.NewIcon(picker, true)
    -- (Rem.NewIcon's right / middle click are for the reminder icons: none here)
    pb.inPicker = true
    -- only the icon and its count here: no time, no name
    pb.time:Hide(); pb.name:Hide()
    pb:SetScript("OnEnter", function(self)
        if not self.item then return end
        local lines = { L.REM_TIP_USE:format(itemName(self.item) or ("#" .. self.item), self.n or 0),
            Theme.HexColor("muted", L.REM_PICK_TIP) }
        UI.Tooltip(self, itemName(self.item) or ("#" .. self.item), lines)
    end)
    pb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- after the item is used: remember it, the row goes a moment later
    -- (not at once: with "use on key down" the button must still be there for the up)
    pb:HookScript("OnClick", function(self)
        if picker.r and self.item then Rem.SetPick(picker.r, self.item) end
        ns.After(0.25, pickerHide)
    end)
    picker.buttons[i] = pb
    return pb
end

function Rem.TogglePicker(owner)
    if InCombatLockdown() then return end
    local e = owner and owner.entry
    if owner.inPicker or not e or not Rem.PICK_KINDS[e.r.kind] then return end
    if picker and picker:IsShown() and picker.owner == owner then pickerHide(); return end
    if not picker then
        picker = CreateFrame("Frame", "LiebeGruesseReminderPick", UIParent, "BackdropTemplate")
        picker:SetFrameStrata("DIALOG")
        picker:SetClampedToScreen(true)
        UI.Skin(picker, "bg", "border")
        picker.title = UI.Text(picker, 11, "muted")
        picker.title:SetPoint("TOPLEFT", 8, -6)
        picker.empty = UI.Text(picker, 11, "muted")
        picker.empty:SetPoint("TOPLEFT", picker.title, "BOTTOMLEFT", 0, -8)
        picker.buttons = {}
        picker:Hide()
        -- closes once the mouse has left it (and its icon) for a moment
        local away = 0
        ns.OnUpdate(picker, "Reminders.lua: pick", function(self, elapsed)
            if self:IsMouseOver() or (self.owner and self.owner:IsMouseOver()) then away = 0; return end
            away = away + elapsed
            if away > 1.2 then away = 0; pickerHide() end
        end)
    end
    local s = Rem.Settings()
    local r = e.r
    picker.r, picker.owner = r, owner
    picker.title:SetText(L.REM_PICK_TITLE:format(Rem.Title(r)))
    local list = Rem.Carried(r)
    local chosen = Rem.Picked(r) or e.item
    local size, gap = s.size, 4
    for i, c in ipairs(list) do
        local pb = pickerButton(i)
        pb.item, pb.n = c.item, c.count
        pb:SetSize(size, size)
        pb.icon:SetTexture(itemIcon(c.item))
        pb.icon:SetDesaturated(false); pb.icon:SetAlpha(1)
        pb:SetBackdropBorderColor(Theme.Color(c.item == chosen and "accent" or "borderDim"))
        Theme.SetFont(pb.count, Theme.Font(), math.max(8, math.floor(size * 0.28)), "OUTLINE")
        pb.count:SetText(c.count > 1 and c.count or "")
        if r.kind == "weapon" then
            pb:SetAttribute("type", "macro")
            pb:SetAttribute("macrotext", ("/use item:%d\n/use %d"):format(c.item, r.slot or 16))
            pb:SetAttribute("item", nil)
        else
            pb:SetAttribute("type", "item")
            pb:SetAttribute("item", "item:" .. c.item)
            pb:SetAttribute("macrotext", nil)
        end
        pb:ClearAllPoints()
        pb:SetPoint("TOPLEFT", picker, "TOPLEFT", 8 + (i - 1) * (size + gap), -24)
        pb:Show()
    end
    for i = #list + 1, #picker.buttons do picker.buttons[i]:Hide(); picker.buttons[i].item = nil end
    picker.empty:SetShown(#list == 0)
    picker.empty:SetText(L.REM_PICK_NONE)
    local w = math.max(#list * (size + gap) - gap + 16, (picker.title:GetStringWidth() or 100) + 16)
    if #list == 0 then w = math.max(w, (picker.empty:GetStringWidth() or 120) + 16) end
    picker:SetSize(w, 24 + (#list > 0 and size or 14) + 10)
    picker:ClearAllPoints()
    picker:SetPoint("BOTTOM", owner, "TOP", 0, 6)
    picker:Show()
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
        pickerHide()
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
    if not s.enabled or not moduleOn() then return end
    -- every warning time in use: the one of all and the reminders' own ones
    local warns, seen = {}, {}
    local function addWarn(m)
        local v = (tonumber(m) or 0) * 60
        if v > 0 and not seen[v] then seen[v] = true; warns[#warns + 1] = v end
    end
    addWarn(s.warn)
    for _, p in pairs(s.per or {}) do if type(p) == "table" then addWarn(p.warn) end end
    for _, c in ipairs(s.custom or {}) do if type(c.per) == "table" then addWarn(c.per.warn) end end
    local weapons = {}
    for _, k in ipairs({ "weaponMH", "weaponOH" }) do
        local v = Rem.WarnOf(byKey[k]) * 60
        if v > 0 then weapons[#weapons + 1] = v end
    end
    if #warns == 0 and #weapons == 0 then return end
    local soonest
    local function consider(t) if t > 0 and (not soonest or t < soonest) then soonest = t end end
    if #warns > 0 then
        for _, a in ipairs(ns.RaidCheck and ns.RaidCheck.Auras("player") or {}) do
            if ns.Num(a.exp) and a.exp > 0 then
                for _, w in ipairs(warns) do consider(a.exp - GetTime() - w) end
            end
        end
    end
    -- weapon oil / poison: its own warning time
    if #weapons > 0 then
        local hasMH, mhExp, _, _, hasOH, ohExp = ns.Call(GetWeaponEnchantInfo)
        for _, x in ipairs({ hasMH and mhExp, hasOH and ohExp }) do
            if ns.Num(x) then for _, w in ipairs(weapons) do consider(x / 1000 - w) end end
        end
    end
    if soonest and C_Timer and C_Timer.NewTimer then
        nextCheck = C_Timer.NewTimer(soonest + 0.5, function() nextCheck = nil; Rem.Refresh() end)
    end
end

function Rem.Refresh()
    ns.Debounce("reminders", 0.3, function()
        Rem.Update()
        Rem.UpdateTexts()
        planNext()
    end)
end

---------------------------------------------------------------------------
-- Text reminders (also in combat: plain text)
---------------------------------------------------------------------------
local texts
function Rem.UpdateTexts()
    local s = Rem.Settings()
    local list = Rem.ActiveTexts(Q.Sample("reminders"))
    if #list == 0 then if texts then texts:Hide() end return end
    if not texts then
        texts = CreateFrame("Frame", "LiebeGruesseReminderTexts", UIParent)
        texts:SetFrameStrata("HIGH")
        texts:SetSize(300, 30)
        texts.lines = {}
        ns.Movers.Attach("remindTexts", texts)
    end
    local c = s.textColor or DEFAULTS.textColor
    local size = s.textSize or 18
    local w, y = 120, 0
    for i, t in ipairs(list) do
        local fs = texts.lines[i]
        if not fs then fs = texts:CreateFontString(nil, "OVERLAY"); texts.lines[i] = fs end
        Theme.SetFont(fs, Theme.Font(true), size, "OUTLINE")
        fs:SetTextColor(c[1], c[2], c[3])
        fs:SetText(t)
        fs:ClearAllPoints()
        fs:SetPoint("TOP", texts, "TOP", 0, -y)
        fs:Show()
        y = y + size + 4
        w = math.max(w, (fs:GetStringWidth() or 100) + 20)
    end
    for i = #list + 1, #texts.lines do texts.lines[i]:Hide() end
    texts:SetSize(w, math.max(20, y))
    texts:Show()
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
    if picker and picker:IsShown() then picker:Hide() end
end)
-- before a pull (reminders set to "only before a pull"): a ready check, the
-- game's countdown and the pull timers of the usual boss addons
ns.On("READY_CHECK", function(_, _, timeLeft) prepull((ns.Num(timeLeft) and timeLeft or 35) + 5) end)
ns.On("START_PLAYER_COUNTDOWN", function(_, _, timeLeft) prepull((ns.Num(timeLeft) and timeLeft or 10) + 2) end)
ns.On("CANCEL_PLAYER_COUNTDOWN", function() prepull(0) end)
-- (their messages reach us only when the prefix is registered on this client)
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    for _, p in ipairs({ "D5", "D4", "BigWigs" }) do pcall(C_ChatInfo.RegisterAddonMessagePrefix, p) end
end
ns.On("CHAT_MSG_ADDON", function(_, prefix, text)
    if type(prefix) ~= "string" or type(text) ~= "string" or ns.IsSecret(text) then return end
    local sec
    if prefix == "D5" or prefix == "D4" then sec = tonumber(text:match("^PT\t(%d+)") or text:match("\tPT\t(%d+)"))
    elseif prefix == "BigWigs" then sec = tonumber(text:match("^P%^Pull%^(%d+)")) end
    if sec then prepull(sec > 0 and sec + 2 or 0) end
end)
ns.On("LG_MOVERS", function() Rem.Update(); Rem.UpdateTexts() end)
ns.On("LG_QOL", function(_, key) if key == "reminders" then Rem.Update(); Rem.UpdateHealth(); Rem.UpdateTexts() end end)
ns.On("LG_MODULES", function() Rem.Refresh() end)

ns.On("LG_READY", function()
    local s = Rem.Settings()
    holder = ns.Movers.Anchor("reminders", L.REM_MOVER, { "CENTER", "CENTER", 0, 160 }, s.size * 3, s.size, nil,
        { icon = "bell", scalable = true, settings = function() ns.Window.ShowSettings("reminders") end,
          preview = function(kit)
              for i = 0, 2 do kit:Rect(i * (kit.h + 4), 0, kit.h, kit.h, i == 1 and "warn" or "bad", 0.6) end
          end })
    ns.Movers.Anchor("remindTexts", L.REM_TEXTS_MOVER, { "CENTER", "CENTER", 0, 260 }, 300, 30, nil,
        { icon = "info", settings = function() ns.Window.ShowSettings("reminders") end,
          preview = function(kit) kit:Rect(kit.w * 0.1, kit.h / 2 - 5, kit.w * 0.8, 10, "warn", 0.8) end })
    ns.Movers.Anchor("remindHealth", L.REM_LOW_MOVER, { "CENTER", "CENTER", 0, 220 }, 240, 30, nil,
        { icon = "info", settings = function() ns.Window.ShowSettings("reminders") end,
          preview = function(kit) kit:Rect(kit.w * 0.15, kit.h / 2 - 5, kit.w * 0.7, 10, "bad", 0.8) end })
    Rem.Refresh()
end)
