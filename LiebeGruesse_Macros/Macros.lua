-- Smart macros: account macros that keep themselves current. Each one uses the
-- best item you carry from a priority list (healthstone, potions, food,
-- drink, bandage …) or a fixed action (trinket slots, accept pop-ups). Put it
-- on a bar once; when you loot a better potion or run out, the macro text
-- is rewritten (outside of combat – the game does not let macros change
-- during a fight, a change waits for its end).
--
-- Modular: every macro is a definition { key, kind, lists, … }. The built-in
-- ones can get your own items in front of their list; your own macros are a
-- name and a list of items. Nothing runs unless at least one macro is on:
-- then only bag changes, the end of a fight and entering the world rewrite.
local _, ns = ...
local L = ns.L

local M = {}
ns.Macros = M

local PREFIX = "LG "
local HEALTHSTONES = { 19013, 19012, 9421, 19011, 19010, 5510, 19009, 19008, 5509, 19007, 19006, 5511, 19005, 19004, 5512 }
local HEAL_POTS = { 13446, 3928, 1710, 929, 858, 118 }
local MANA_POTS = { 13444, 13443, 6149, 3827, 3385, 2455, 20520, 12662 }
local CONJ_FOOD = { 22895, 8076, 8075, 1487, 1114, 1113, 5349 }
local CONJ_DRINK = { 8079, 8078, 8077, 3772, 2136, 2288, 5350 }
-- (spell names that mark food, drink and bandages in the bags, read from the game)
local FOOD_SPELL, DRINK_SPELL, BANDAGE_SPELL = 433, 430, 746

-- kind: "items" (lists in order), "food" / "drink" / "bandage" (conjured list first,
-- then the best of the kind in your bags), "slot" (an equipment slot), "text" (fixed)
M.DEFS = {
    { key = "health", kind = "items", lists = { HEALTHSTONES, HEAL_POTS }, icon = 135928 },
    { key = "healthstone", kind = "items", lists = { HEALTHSTONES }, icon = 135230 },
    { key = "healpot", kind = "items", lists = { HEAL_POTS }, icon = 134833 },
    { key = "manapot", kind = "items", lists = { MANA_POTS }, icon = 134851 },
    { key = "food", kind = "food", lists = { CONJ_FOOD }, icon = 133952 },
    { key = "drink", kind = "drink", lists = { CONJ_DRINK }, icon = 132794 },
    { key = "bandage", kind = "bandage", lists = {}, icon = 133690, self = true },
    { key = "trinket1", kind = "slot", slot = 13, icon = 134430 },
    { key = "trinket2", kind = "slot", slot = 14, icon = 134430 },
    { key = "accept", kind = "text", icon = 132048,
      body = "/click ReadyCheckFrameYesButton\n/click StaticPopup1Button1" },
    -- pets (only the classes that have one)
    { key = "petAttack", kind = "text", classes = { HUNTER = true, WARLOCK = true }, body = "/petattack",
      icon = "Interface\\Icons\\Ability_GhoulFrenzy" },
    { key = "petFollow", kind = "text", classes = { HUNTER = true, WARLOCK = true }, body = "/petfollow",
      icon = "Interface\\Icons\\Ability_Tracking" },
    { key = "mendPet", kind = "spell", classes = { HUNTER = true }, spell = 136, target = "[@pet]" },
}
-- the kinds of your own macros
M.TYPES = { "items", "mouseover", "burst", "mount" }
local CARROT = 11122   -- Carrot on a Stick
local byKey = {}
for i, d in ipairs(M.DEFS) do d.order = i; byKey[d.key] = d end
M.byKey = byKey

local function settings()
    local st = ns.Database.Settings()
    st.macros = st.macros or {}
    local s = st.macros
    s.on = s.on or {}            -- [key] = true
    s.extra = s.extra or {}      -- [key] = { item ids in front of the built-in list }
    s.custom = s.custom or {}    -- { { name, items = { ids }, self = bool, on = bool } }
    s.names = s.names or {}      -- [key] = own macro name (without the prefix)
    s.perClass = s.perClass or {}     -- [key] = true: own items kept per class
    s.extraClass = s.extraClass or {} -- [class][key] = { ids }
    return s
end
M.Settings = settings
local function moduleOn()
    local st = ns.Database.Settings()
    return not (st.modules and st.modules.macros == false)
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
local function count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = f and ns.Call(f, id) or 0
    return ns.Num(n) and n or 0
end
local function icon(id)
    local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    return (f and ns.Call(f, id)) or 134400
end
local function name(id)
    local f = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
    local n = f and ns.Call(f, id)
    return type(n) == "string" and n or nil
end
local function spellName(id)
    local n = C_Spell and C_Spell.GetSpellName and ns.Call(C_Spell.GetSpellName, id)
    if type(n) ~= "string" and GetSpellInfo then n = ns.Call(GetSpellInfo, id) end
    return type(n) == "string" and n or nil
end
local function itemSpell(id)
    local n = C_Item and C_Item.GetItemSpell and ns.Call(C_Item.GetItemSpell, id)
    if type(n) ~= "string" and GetItemSpell then n = ns.Call(GetItemSpell, id) end
    return type(n) == "string" and n or nil
end
local function minLevel(id)
    if not GetItemInfo then return 0 end
    local r = { ns.Call(GetItemInfo, id) }
    return tonumber(r[5]) or 0, tonumber(r[4]) or 0
end
M.ItemIcon, M.ItemName, M.ItemCount = icon, name, count

-- every item id in your bags (each once)
local function bagItems()
    local out, seen = {}, {}
    local C = C_Container
    local slots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local itemId = (C and C.GetContainerItemID) or GetContainerItemID
    if not slots or not itemId then return out end
    for bag = 0, 4 do
        local n = ns.Call(slots, bag) or 0
        for slot = 1, (ns.Num(n) and n or 0) do
            local id = ns.Call(itemId, bag, slot)
            if ns.Num(id) and not seen[id] then seen[id] = true; out[#out + 1] = id end
        end
    end
    return out
end

-- the best items of a kind in your bags (highest required level first)
local function bestOfKind(kind)
    local want = spellName(kind == "food" and FOOD_SPELL or kind == "drink" and DRINK_SPELL or BANDAGE_SPELL)
    if not want then return {} end
    local list = {}
    for _, id in ipairs(bagItems()) do
        if itemSpell(id) == want then
            local lvl, ilvl = minLevel(id)
            list[#list + 1] = { id = id, lvl = lvl, ilvl = ilvl }
        end
    end
    table.sort(list, function(a, b)
        if a.lvl ~= b.lvl then return a.lvl > b.lvl end
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return a.id > b.id
    end)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = e.id end
    return out
end

---------------------------------------------------------------------------
-- Definitions: built-in and own, as one list
---------------------------------------------------------------------------
-- { key, kind, lists, slot, body, icon, self, custom, data }
local function myClass()
    local _, c = ns.Call(UnitClass, "player")
    return c or "?"
end
M.Class = myClass

function M.List()
    local s = settings()
    local out = {}
    local class = myClass()
    for _, d in ipairs(M.DEFS) do
        if not d.classes or d.classes[class] then out[#out + 1] = d end
    end
    for i, c in ipairs(s.custom) do
        out[#out + 1] = { key = "custom" .. i, kind = c.type or "items", icon = 134400,
            self = c.self, custom = true, data = c, index = i }
    end
    return out
end
function M.Get(key)
    for _, d in ipairs(M.List()) do if d.key == key then return d end end
end

function M.Title(d)
    if d.custom then return d.data.name or "?" end
    return settings().names[d.key] or L["MAC_" .. d.key:upper()] or d.key
end
function M.Sub(d)
    if d.custom then return L["MAC_TYPE_" .. (d.data.type or "items"):upper()] or L.MAC_SUB_CUSTOM end
    return L["MAC_" .. d.key:upper() .. "_SUB"] or ""
end
-- the macro's name in the game (16 letters at most)
function M.MacroName(d)
    return (PREFIX .. M.Title(d)):sub(1, 16)
end

function M.IsOn(d)
    if d.custom then return d.data.on == true end
    return settings().on[d.key] == true
end

-- the priority list of a macro: your own items first, then the built-in ones
function M.Priority(d)
    local out, seen = {}, {}
    local function add(id) if id and not seen[id] then seen[id] = true; out[#out + 1] = id end end
    for _, id in ipairs(M.OwnItems(d)) do add(id) end
    for _, list in ipairs(d.lists or {}) do for _, id in ipairs(list) do add(id) end end
    if d.kind == "food" or d.kind == "drink" or d.kind == "bandage" then
        for _, id in ipairs(bestOfKind(d.kind)) do add(id) end
    end
    return out
end

-- what the macro does now: { items = { { id, count } … carried, in order },
-- body, icon, slot }
function M.Resolve(d)
    local r = { items = {} }
    if d.kind == "slot" then
        r.slot = d.slot
        r.body = ("#showtooltip %d\n/use %d"):format(d.slot, d.slot)
        local id = ns.Call(GetInventoryItemID, "player", d.slot)
        r.equipped = ns.Num(id) and id or nil
        r.icon = r.equipped and icon(r.equipped) or d.icon
        return r
    end
    if d.kind == "text" then
        r.body = d.body
        r.icon = d.icon
        return r
    end
    if d.kind == "spell" then
        local sp = spellName(d.spell) or ("#" .. d.spell)
        r.spell = sp
        r.body = ("#showtooltip\n/cast %s%s"):format(d.target and (d.target .. " ") or "", sp)
        r.icon = (C_Spell and C_Spell.GetSpellTexture and ns.Call(C_Spell.GetSpellTexture, d.spell)) or 134400
        return r
    end
    if d.kind == "mouseover" then
        local sp = d.data.spell or ""
        r.spell = sp ~= "" and sp or nil
        r.body = sp ~= "" and ("#showtooltip %s\n/cast [@mouseover,help,nodead][] %s"):format(sp, sp) or "#showtooltip"
        r.icon = (sp ~= "" and C_Spell and C_Spell.GetSpellTexture and ns.Call(C_Spell.GetSpellTexture, sp)) or 134400
        return r
    end
    if d.kind == "burst" then
        local sp = d.data.spell or ""
        local lines = { "#showtooltip" .. (sp ~= "" and (" " .. sp) or "") }
        if d.data.t13 ~= false then lines[#lines + 1] = "/use 13" end
        if d.data.t14 ~= false then lines[#lines + 1] = "/use 14" end
        if sp ~= "" then lines[#lines + 1] = "/cast " .. sp end
        r.spell = sp ~= "" and sp or nil
        r.body = table.concat(lines, "\n")
        r.icon = (sp ~= "" and C_Spell and C_Spell.GetSpellTexture and ns.Call(C_Spell.GetSpellTexture, sp)) or icon(ns.Call(GetInventoryItemID, "player", 13) or 0)
        return r
    end
    if d.kind == "mount" then
        local mount = d.data.mount or ""
        local lines = { "#showtooltip" .. (mount ~= "" and (" " .. mount) or "") }
        if d.data.carrot and count(CARROT) > 0 then lines[#lines + 1] = ("/equip [nomounted] item:%d"):format(CARROT) end
        if mount ~= "" then lines[#lines + 1] = "/use [nomounted] " .. mount end
        lines[#lines + 1] = "/dismount [mounted]"
        r.mount = mount ~= "" and mount or nil
        r.body = table.concat(lines, "\n")
        r.icon = 132261
        return r
    end
    local first
    for _, id in ipairs(M.Priority(d)) do
        first = first or id
        local n = count(id)
        if n > 0 then r.items[#r.items + 1] = { id = id, count = n } end
    end
    local use = r.items[1] and r.items[1].id or first
    local target = d.self and "[@player] " or ""
    r.body = use and ("#showtooltip\n/use %sitem:%d"):format(target, use) or "#showtooltip"
    r.icon = r.items[1] and icon(r.items[1].id) or d.icon
    return r
end

---------------------------------------------------------------------------
-- The game's macros
---------------------------------------------------------------------------
local pending = false
local function macroIndex(n)
    local i = GetMacroIndexByName and ns.Call(GetMacroIndexByName, n)
    return ns.Num(i) and i > 0 and i or nil
end
function M.Counts()
    local acc, char = 0, 0
    if GetNumMacros then acc, char = ns.Call(GetNumMacros) end
    return tonumber(acc) or 0, tonumber(char) or 0, MAX_ACCOUNT_MACROS or 120, MAX_CHARACTER_MACROS or 18
end
function M.Exists(d) return macroIndex(M.MacroName(d)) ~= nil end

-- writes one macro (creates it when missing); false when the game refused
local function write(d)
    local n = M.MacroName(d)
    local body = M.Resolve(d).body
    local idx = macroIndex(n)
    if idx then
        local old = GetMacroBody and ns.Call(GetMacroBody, idx)
        if old ~= body and EditMacro then pcall(EditMacro, idx, nil, nil, body) end
        return true
    end
    local acc, _, maxAcc = M.Counts()
    if acc >= maxAcc then ns.Print(L.MAC_FULL); return false end
    if not CreateMacro then return false end
    local ok = pcall(CreateMacro, n, "INV_MISC_QUESTIONMARK", body, nil)
    return ok
end

-- every macro that is on: rewritten when its text changed (outside of combat)
function M.Sync()
    if not moduleOn() then return end
    if InCombatLockdown() then pending = true; return end
    pending = false
    -- the "Mark" macro is gone: its game macro goes with it (once)
    local s = settings()
    if s.on.mark then
        s.on.mark = nil
        local idx = macroIndex(PREFIX .. "Mark")
        if idx and DeleteMacro then pcall(DeleteMacro, idx) end
    end
    s.mark = nil
    for _, d in ipairs(M.List()) do
        if M.IsOn(d) then write(d) end
    end
    ns.Fire("LG_MACROS")
end
function M.SyncSoon() ns.Debounce("macros-sync", 0.8, M.Sync) end

local function anyOn()
    local s = settings()
    if next(s.on) then return true end
    for _, c in ipairs(s.custom) do if c.on then return true end end
    return false
end

-- switch a macro on (creates it) or off (deletes it – it leaves the bars too)
function M.SetOn(d, v)
    if InCombatLockdown() then ns.Print(L.MAC_COMBAT); return false end
    local s = settings()
    if v then
        if not write(d) then return false end
    else
        local idx = macroIndex(M.MacroName(d))
        if idx and DeleteMacro then pcall(DeleteMacro, idx) end
    end
    if d.custom then d.data.on = v and true or false else s.on[d.key] = v and true or nil end
    ns.Fire("LG_MACROS")
    return true
end

-- puts the macro on the cursor (made first when it is off)
function M.Pickup(d)
    if InCombatLockdown() then ns.Print(L.MAC_COMBAT); return end
    if not M.IsOn(d) and not M.SetOn(d, true) then return end
    local idx = macroIndex(M.MacroName(d))
    if idx and PickupMacro then PickupMacro(idx) end
end

---------------------------------------------------------------------------
-- Editing: own items in front, own macros
---------------------------------------------------------------------------
-- "item:123" links, ids or names of items in your bags -> id
function M.ParseItem(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local id = tonumber(text:match("item:(%d+)")) or tonumber(text)
    if id then return id end
    if text == "" then return nil end
    local lower = text:lower()
    for _, b in ipairs(bagItems()) do
        local n = name(b)
        if n and n:lower() == lower then return b end
    end
end

-- the editable list of a macro (built-in: your extra items; own: all of them)
function M.PerClass(d)
    if d.custom then return d.data.perClass == true end
    return settings().perClass[d.key] == true
end
-- own items: per class when switched on (the account macro then uses this
-- character's class list when it is rewritten on login)
function M.SetPerClass(d, v)
    if d.custom then d.data.perClass = v and true or nil else settings().perClass[d.key] = v and true or nil end
    if M.IsOn(d) then M.SyncSoon() end
end
function M.OwnItems(d)
    local s = settings()
    if M.PerClass(d) then
        local class = myClass()
        if d.custom then
            d.data.byClass = d.data.byClass or {}
            d.data.byClass[class] = d.data.byClass[class] or {}
            return d.data.byClass[class]
        end
        s.extraClass[class] = s.extraClass[class] or {}
        s.extraClass[class][d.key] = s.extraClass[class][d.key] or {}
        return s.extraClass[class][d.key]
    end
    if d.custom then d.data.items = d.data.items or {}; return d.data.items end
    s.extra[d.key] = s.extra[d.key] or {}
    return s.extra[d.key]
end
-- own macros: their type and fields (spell, mount, trinkets, carrot)
function M.SetField(d, field, value)
    if not d.custom then return end
    d.data[field] = value
    if M.IsOn(d) then M.SyncSoon() end
    ns.Fire("LG_MACROS")
end
-- a spell / mount from a link, an id or a name -> its name
function M.ParseName(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local sid = tonumber(text:match("spell:(%d+)"))
    local iid = tonumber(text:match("item:(%d+)"))
    if sid then return spellName(sid) end
    if iid then return name(iid) end
    local n = tonumber(text)
    if n then return spellName(n) end
    return text ~= "" and text or nil
end

---------------------------------------------------------------------------
-- Import / export (own macros and your items in front, as text for others)
---------------------------------------------------------------------------
if ns.Share and ns.Share.PARTS then
    ns.Share.PARTS.macros = {
        get = function()
            local s = settings()
            return { custom = s.custom, extra = s.extra, perClass = s.perClass, extraClass = s.extraClass }
        end,
        set = function(v)
            local s = settings()
            -- own macros are added (same name: replaced), their switches stay off
            for _, c in ipairs(type(v.custom) == "table" and v.custom or {}) do
                if type(c) == "table" and type(c.name) == "string" then
                    local copy = ns.Serialize.Unpack(ns.Serialize.Pack(c))
                    copy.on = false
                    local at
                    for i, own in ipairs(s.custom) do if own.name == c.name then at = i end end
                    if at then copy.on = s.custom[at].on; s.custom[at] = copy else s.custom[#s.custom + 1] = copy end
                end
            end
            for k, list in pairs(type(v.extra) == "table" and v.extra or {}) do s.extra[k] = list end
            for k, on in pairs(type(v.perClass) == "table" and v.perClass or {}) do s.perClass[k] = on end
            for class, t in pairs(type(v.extraClass) == "table" and v.extraClass or {}) do s.extraClass[class] = t end
            M.SyncSoon()
            ns.Fire("LG_MACROS")
        end,
    }
end
function M.AddItem(d, text)
    local id = M.ParseItem(text)
    if not id then return nil, L.MAC_ITEM_UNKNOWN end
    local list = M.OwnItems(d)
    for _, x in ipairs(list) do if x == id then return nil, L.MAC_ITEM_DUP end end
    list[#list + 1] = id
    if M.IsOn(d) then M.SyncSoon() end
    return id
end
function M.RemoveItem(d, i)
    table.remove(M.OwnItems(d), i)
    if M.IsOn(d) then M.SyncSoon() end
end
function M.MoveItem(d, i, delta)
    local list = M.OwnItems(d)
    local j = i + delta
    if j < 1 or j > #list then return end
    list[i], list[j] = list[j], list[i]
    if M.IsOn(d) then M.SyncSoon() end
end
function M.NewCustom(nameText)
    nameText = tostring(nameText or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if nameText == "" then return nil, L.MAC_NAME_EMPTY end
    local s = settings()
    for _, c in ipairs(s.custom) do if c.name == nameText then return nil, L.MAC_NAME_DUP end end
    for _, d in ipairs(M.DEFS) do if M.Title(d) == nameText then return nil, L.MAC_NAME_DUP end end
    local c = { name = nameText:sub(1, 13), items = {}, on = false }
    s.custom[#s.custom + 1] = c
    return M.Get("custom" .. #s.custom)
end
function M.DeleteCustom(d)
    if not d.custom then return end
    if M.IsOn(d) and not M.SetOn(d, false) then return end
    table.remove(settings().custom, d.index)
    ns.Fire("LG_MACROS")
end
function M.SetSelf(d, v)
    if d.custom then d.data.self = v and true or nil end
    if M.IsOn(d) then M.SyncSoon() end
end

---------------------------------------------------------------------------
-- Events: only while a macro is on
---------------------------------------------------------------------------
ns.On("BAG_UPDATE_DELAYED", function() if anyOn() then M.SyncSoon() end end)
ns.On("PLAYER_EQUIPMENT_CHANGED", function() if anyOn() then M.SyncSoon() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if pending then M.SyncSoon() end end)
ns.On("PLAYER_ENTERING_WORLD", function() if anyOn() or settings().on.mark then ns.After(3, M.Sync) end end)
