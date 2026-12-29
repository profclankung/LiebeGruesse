-- Enchants of the BiS lists: which one counts for a spec, a slot and an item.
--   1. the guild's own change in the addon   (Guild().bisEnch[phase][spec][slot] = id)
--   2. the value from the website's code     (lists.ench[spec][slot] = id)
--   3. the default: the first of EnchantData.defaults[spec][slot] that fits the item
-- An id is the effect id (the enchant field of an item link); 0 = no enchant on purpose.
-- Own changes are made by whoever may edit the BiS lists, kept apart from the imported
-- data and shared with the guild like the lists.
local _, ns = ...
local Names = ns.Names
local En = {}
ns.Enchants = En
local DATA = ns.EnchantData
local NO_SLOT = "off hand option"   -- never enchanted

-- the lists' other names for the weapon slots
local CANON = { ["one hand"] = "weapon", ["main hand"] = "weapon", ["two hand"] = "weapon",
    ["held in off-hand"] = "off hand", shield = "off hand" }
local function canon(slot) return CANON[slot] or slot end
En.Slot = canon

-- id -> its entries (the same effect has another name per slot); slot -> its entries
local byId, bySlot = {}, {}
for _, e in ipairs(DATA.list) do
    byId[e.id] = byId[e.id] or {}
    table.insert(byId[e.id], e)
    e.slotSet = {}
    for _, s in ipairs(e.slots) do
        e.slotSet[s] = true
        bySlot[s] = bySlot[s] or {}
        table.insert(bySlot[s], e)
    end
end

---------------------------------------------------------------------------
-- Does an enchant fit an item?
---------------------------------------------------------------------------
local WEAPON, BOW, GUN, STAFF, CROSSBOW = 2, 2, 3, 10, 18
-- equip location, class and subclass of an item; nil: the game has not loaded it yet
-- (then it is asked for, the views draw again when it arrives)
local function kindOf(item)
    local id = ns.Bis.ItemId(item)
    if not id then return nil end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, _, _, loc, _, class, sub = ns.Call(instant, id)
    if loc and loc ~= "" then return loc, class, sub end
    if C_Item and C_Item.RequestLoadItemDataByID then ns.Call(C_Item.RequestLoadItemDataByID, id) end
    return nil
end

-- true / false, nil: not known yet (the item is still loading)
function En.Fits(e, slot, item, class)
    slot = canon(slot)
    if slot == NO_SLOT or not e.slotSet[slot] then return false end
    if e.classes then
        local mine = false
        for _, c in ipairs(e.classes) do if c == class then mine = true end end
        if not mine then return false end
    end
    if slot ~= "weapon" and slot ~= "off hand" and slot ~= "ranged" then return true end
    if slot == "weapon" and not e.kind then return true end
    local loc, itemClass, sub = kindOf(item)
    if not loc then return nil end
    if slot == "weapon" then
        if e.kind == "two-hand" then return loc == "INVTYPE_2HWEAPON" end
        if e.kind == "staff" then return itemClass == WEAPON and sub == STAFF end
        return false
    elseif slot == "off hand" then
        if e.kind == "shield" then return loc == "INVTYPE_SHIELD" end
        if e.kind == "held" then return loc == "INVTYPE_HOLDABLE" end
        return not e.kind and itemClass == WEAPON
    end
    return itemClass == WEAPON and (sub == BOW or sub == GUN or sub == CROSSBOW)
end

-- the entry of an id for this slot and item: fits (true / false / nil = still loading), entry
local function find(id, slot, item, class)
    local loading
    for _, e in ipairs(byId[id] or {}) do
        local f = En.Fits(e, slot, item, class)
        if f then return true, e end
        if f == nil then loading = loading or e end
    end
    if loading then return nil, loading end
    -- an id this version does not know (a newer website): taken as it is
    if not byId[id] then return true, nil end
    return false, nil
end

---------------------------------------------------------------------------
-- Own changes: [phase][spec][slot] = id, and beside it when and by whom
-- (kept after a reset too, so the reset reaches everybody)
---------------------------------------------------------------------------
local function store(name)
    local g = ns.Database.Guild()
    if type(g[name]) ~= "table" then g[name] = {} end
    return g[name]
end
local function phaseOf(d) return ns.Bis.PhaseNumber(d) or 0 end
local function ownValue(ph, spec, slot)
    local p = store("bisEnch")[ph]
    return p and p[spec] and p[spec][slot]
end
local function stamp(ph, spec, slot)
    local p = store("bisEnchT")[ph]
    return p and p[spec .. ":" .. slot]
end
local function putOwn(ph, spec, slot, id, t, by)
    local ids, times = store("bisEnch"), store("bisEnchT")
    if id then
        ids[ph] = ids[ph] or {}
        ids[ph][spec] = ids[ph][spec] or {}
        ids[ph][spec][slot] = id
    elseif ids[ph] and ids[ph][spec] then
        ids[ph][spec][slot] = nil
        if not next(ids[ph][spec]) then ids[ph][spec] = nil end
    end
    times[ph] = times[ph] or {}
    times[ph][spec .. ":" .. slot] = { t = t, by = by }
end
-- the newest own change known here (asked for at login)
function En.Newest()
    local t = 0
    for _, p in pairs(store("bisEnchT")) do for _, x in pairs(p) do t = math.max(t, x.t or 0) end end
    return t
end
-- as a list for the guild: { phase, spec, slot, id (-1: reset), time, who }; since: only newer ones
function En.OwnList(since)
    local out = {}
    for ph, p in pairs(store("bisEnchT")) do
        for key, x in pairs(p) do
            local spec, slot = key:match("^(.-):(.+)$")
            if spec and (x.t or 0) > (since or 0) then
                out[#out + 1] = { ph, spec, slot, ownValue(ph, spec, slot) or -1, x.t, x.by }
            end
        end
    end
    return next(out) and out or nil
end
-- somebody's own changes: per slot the newer one stays; returns whether anything changed
function En.TakeOwn(list)
    local any = false
    for _, x in ipairs(type(list) == "table" and list or {}) do
        if type(x) == "table" then
            local ph, spec, slot, id, t = tonumber(x[1]), x[2], x[3], tonumber(x[4]), tonumber(x[5])
            if ph and type(spec) == "string" and #spec <= 12 and ns.Bis.INV[slot] and id and t and t <= ns.Now() + 86400 then
                local cur = stamp(ph, spec, slot)
                if not cur or (cur.t or 0) < t then
                    putOwn(ph, spec, slot, id >= 0 and id or nil, t, type(x[6]) == "string" and x[6]:sub(1, 60) or nil)
                    any = true
                end
            end
        end
    end
    return any
end
-- someone asked with his newest change: the council sends the later ones (once for the guild)
function En.Answer(since)
    since = tonumber(since)   -- (nil: an older version, it could not read them)
    if not since or En.Newest() <= since or not ns.Bis.MayImport() then return end
    ns.Comm.ReplyOnce("lbe", 2, 9, function()
        ns.Comm.Send("LBE", { eo = En.OwnList(since), all = true }, "GUILD", { priority = "normal" })
    end)
end

function En.MayEdit() return ns.Bis.MayImport() end
-- id: the enchant (0 = none), nil: back to the website's value or the default
function En.Set(spec, slot, id)
    if not En.MayEdit() or not spec or not slot then return false end
    slot = canon(slot)
    local d = ns.Bis.Data()
    local ph = phaseOf(d)
    local web = d and d.ench and d.ench[spec] and d.ench[spec][slot]
    if id == web then id = nil end
    if id == ownValue(ph, spec, slot) then return true end
    local old = stamp(ph, spec, slot)
    local t = math.max(ns.Now(), old and (old.t or 0) + 1 or 0)
    putOwn(ph, spec, slot, id, t, Names.Me())
    if IsInGuild() then ns.Comm.Send("LBE", { eo = { { ph, spec, slot, id or -1, t, Names.Me() } } }, "GUILD", { priority = "normal" }) end
    ns.Bis.Changed()
    return true
end
-- after an import: an own change that now equals the website's value goes. (Its time moves on
-- by one: the same on every client, and newer than the change it ends.)
function En.Prune()
    local d = ns.Bis.LiveData()
    if not d or not d.ench then return end
    local ph = phaseOf(d)
    local gone = {}
    for spec, slots in pairs(store("bisEnch")[ph] or {}) do
        for slot, id in pairs(slots) do
            if d.ench[spec] and d.ench[spec][slot] == id then gone[#gone + 1] = { spec, slot } end
        end
    end
    for _, x in ipairs(gone) do
        local old = stamp(ph, x[1], x[2]) or {}
        putOwn(ph, x[1], x[2], nil, (old.t or 0) + 1, old.by)
    end
end

---------------------------------------------------------------------------
-- The enchant that counts
---------------------------------------------------------------------------
local function classOf(spec)
    local x = ns.Bis.SpecInfo(spec)
    return x and x.class
end
-- the default for an item: its id; nil, true while the item is still loading
function En.Default(spec, slot, item)
    slot = canon(slot)
    local class = classOf(spec)
    for _, id in ipairs((DATA.defaults[spec] or {})[slot] or {}) do
        local f = find(id, slot, item, class)
        if f then return id end
        if f == nil then return nil, true end
    end
    return nil
end

-- name, effect and icon of an id for a slot and item
function En.Info(id, spec, slot, item)
    local _, e = find(id, canon(slot), item, classOf(spec))
    if e then return e.name, e.info, "Interface\\Icons\\" .. e.icon end
    local d = ns.Bis.Data()
    local x = d and d.enInfo and d.enInfo[id]
    -- (known, but not for this slot: any of its names is better than a number)
    local any = byId[id] and byId[id][1]
    local name = x and x[1] or any and any.name or ns.L.ENCH_UNKNOWN:format(id)
    return name, x and x[2] or any and any.info or name,
        "Interface\\Icons\\" .. (x and x[3] or any and any.icon or "INV_Misc_QuestionMark")
end

-- what counts: { id, from = "own" | "web" | "default", name, info, icon, by, t }; id 0: none on
-- purpose; nil: this slot has no enchant (second value true: the item is still loading)
function En.Get(spec, slot, item)
    if not spec or not slot or not item or slot == NO_SLOT then return nil end
    slot = canon(slot)
    local d = ns.Bis.Data()
    local ph = phaseOf(d)
    local own = ownValue(ph, spec, slot)
    local id, from = own, "own"
    if id == nil then id, from = d and d.ench and d.ench[spec] and d.ench[spec][slot], "web" end
    if id and id ~= 0 and find(id, slot, item, classOf(spec)) == false then id = nil end
    if not id then
        local loading
        id, loading = En.Default(spec, slot, item)
        from = "default"
        if not id then return nil, loading end
    end
    local r = { id = id, from = from }
    if from == "own" then
        local x = stamp(ph, spec, slot)
        r.by, r.t = x and x.by, x and x.t
    end
    if id ~= 0 then r.name, r.info, r.icon = En.Info(id, spec, slot, item) end
    return r
end
-- is there an own change for the slot (whether it fits this item or not)?
function En.HasOwn(spec, slot) return ownValue(phaseOf(ns.Bis.Data()), spec, canon(slot)) ~= nil end

-- the choice for a slot and item: every enchant that fits, default first, then up to the
-- phase of the lists, then later ones; within it the higher level first.
-- query: every word has to be in the name or the effect
function En.Choices(spec, slot, item, query)
    slot = canon(slot)
    local class, d = classOf(spec), ns.Bis.Data()
    local phase = d and (tonumber(tostring(d.phase or ""):match("(%d+)")) or ns.Bis.PhaseNumber(d)) or 1
    local default = En.Default(spec, slot, item)
    local _, defEntry = find(default or 0, slot, item, class)
    local words = {}
    for w in (query or ""):lower():gmatch("%S+") do words[#words + 1] = w end
    local out = {}
    for _, e in ipairs(slot ~= NO_SLOT and bySlot[slot] or {}) do
        if En.Fits(e, slot, item, class) then
            local text, hit = (e.name .. " " .. e.info):lower(), true
            for _, w in ipairs(words) do if not text:find(w, 1, true) then hit = false end end
            if hit then out[#out + 1] = { e = e, default = e == defEntry, later = e.phase > phase } end
        end
    end
    table.sort(out, function(a, b)
        if a.default ~= b.default then return a.default end
        if a.later ~= b.later then return b.later end
        if a.e.lvl ~= b.e.lvl then return a.e.lvl > b.e.lvl end
        if a.e.name ~= b.e.name then return a.e.name < b.e.name end
        return a.e.id < b.e.id
    end)
    return out
end
function En.CanEnchant(slot) return slot ~= nil and slot ~= NO_SLOT and bySlot[canon(slot)] ~= nil end

---------------------------------------------------------------------------
-- The website's code and the guild message
---------------------------------------------------------------------------
local function text(v, max) return type(v) == "string" and v ~= "" and v:sub(1, max) or nil end
-- the code's "enchants" and "enchantInfo"; nil: a code without enchants
function En.Read(enchants, info)
    if type(enchants) ~= "table" then return nil end
    local out, names = {}, {}
    for spec, slots in pairs(enchants) do
        if type(spec) == "string" and type(slots) == "table" then
            for slot, id in pairs(slots) do
                id = tonumber(id)
                if ns.Bis.INV[slot] and slot ~= NO_SLOT and id and id >= 0 and id % 1 == 0 then
                    out[spec] = out[spec] or {}
                    out[spec][canon(slot)] = id
                end
            end
        end
    end
    for id, x in pairs(type(info) == "table" and info or {}) do
        id = tonumber(id)
        -- (an icon is a plain file name)
        local icon = type(x) == "table" and text(x[3], 80)
        if id and type(x) == "table" then names[id] = { text(x[1], 80), text(x[2], 120), icon and icon:match("^[%w_%-%.' ]+$") } end
    end
    return out, names
end
-- one spec imported: its enchants replace the old ones, the other specs keep theirs
function En.TakeSpecs(cur, d)
    if not d.ench and not cur.ench then return end
    cur.ench, cur.enInfo = cur.ench or {}, cur.enInfo or {}
    for spec in pairs(d.lists) do cur.ench[spec] = d.ench and d.ench[spec] or nil end
    for id, x in pairs(d.enInfo or {}) do cur.enInfo[id] = x end
end
-- how many slots an import changes
function En.CountChanges(d, cur)
    local n = 0
    for spec in pairs(d.lists) do
        local a, b = d.ench and d.ench[spec] or {}, cur.ench and cur.ench[spec] or {}
        for slot, id in pairs(a) do if b[slot] ~= id then n = n + 1 end end
        for slot in pairs(b) do if a[slot] == nil then n = n + 1 end end
    end
    return n
end
function En.Pack(d)
    if not d.ench then return nil end
    local en, ei = {}, {}
    for spec, slots in pairs(d.ench) do
        local parts = {}
        for slot, id in pairs(slots) do
            parts[#parts + 1] = slot .. "=" .. id
            if d.enInfo and d.enInfo[id] then ei[id] = d.enInfo[id] end
        end
        table.sort(parts)
        en[spec] = table.concat(parts, ";")
    end
    return en, ei
end
function En.Unpack(en, ei)
    if type(en) ~= "table" then return nil end
    local raw = {}
    for spec, s in pairs(en) do
        raw[spec] = {}
        for slot, id in tostring(s):gmatch("([^=;]+)=(%d+)") do raw[spec][slot] = id end
    end
    return En.Read(raw, ei)
end
