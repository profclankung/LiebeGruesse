-- Item manager (trinket menu / trinket menu style): one icon per chosen equipment
-- slot with its cooldown. Left-click uses the item (secure button), hovering
-- opens a swap menu with the bag items that fit the slot. Swaps that cannot
-- happen now (combat, dead, item on the cursor) are queued – saved over a
-- /reload – and run as soon as they can; right-click on a waiting icon
-- cancels it. Optional: one trinket menu-style menu for both trinkets and a
-- trinket auto-queue from a priority list. Slots per character profile
-- Everything is per character (1.3.3; the effect catalogue is shared). Movable
-- ("Move elements"); the optional cooldown bar has its own mover.
--
-- Easy to extend: IM.SLOTS (which items fit a slot) and IM.OPTIONS (settings
-- with their defaults – the settings tab builds its rows from it) are plain
-- tables; a new slot rule or option is one entry.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local IM = {}
ns.QoLItems = IM

local plain = Q.Plain

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------
-- id: inventory slot, inv: its name (empty-slot texture), fits: equip
-- locations that go there, also: equip locations that fit only sometimes,
-- combat: the game swaps it in combat too (weapons), trinket: auto-queue slot
IM.SLOTS = {
    { id = 1, inv = "HeadSlot", fits = { "INVTYPE_HEAD" } },
    { id = 2, inv = "NeckSlot", fits = { "INVTYPE_NECK" } },
    { id = 3, inv = "ShoulderSlot", fits = { "INVTYPE_SHOULDER" } },
    { id = 4, inv = "ShirtSlot", fits = { "INVTYPE_BODY" } },
    { id = 5, inv = "ChestSlot", fits = { "INVTYPE_CHEST", "INVTYPE_ROBE" } },
    { id = 6, inv = "WaistSlot", fits = { "INVTYPE_WAIST" } },
    { id = 7, inv = "LegsSlot", fits = { "INVTYPE_LEGS" } },
    { id = 8, inv = "FeetSlot", fits = { "INVTYPE_FEET" } },
    { id = 9, inv = "WristSlot", fits = { "INVTYPE_WRIST" } },
    { id = 10, inv = "HandsSlot", fits = { "INVTYPE_HAND" } },
    { id = 11, inv = "Finger0Slot", fits = { "INVTYPE_FINGER" } },
    { id = 12, inv = "Finger1Slot", fits = { "INVTYPE_FINGER" } },
    { id = 13, inv = "Trinket0Slot", fits = { "INVTYPE_TRINKET" }, trinket = true },
    { id = 14, inv = "Trinket1Slot", fits = { "INVTYPE_TRINKET" }, trinket = true },
    { id = 15, inv = "BackSlot", fits = { "INVTYPE_CLOAK" } },
    { id = 16, inv = "MainHandSlot", fits = { "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND" }, combat = true },
    { id = 17, inv = "SecondaryHandSlot", fits = { "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD", "INVTYPE_HOLDABLE" }, combat = true,
      also = { INVTYPE_WEAPON = function() return CanDualWield ~= nil and ns.Call(CanDualWield) == true end } },
    { id = 18, inv = "RangedSlot", fits = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" }, combat = true },
    { id = 19, inv = "TabardSlot", fits = { "INVTYPE_TABARD" } },
}
local byId = {}
for _, d in ipairs(IM.SLOTS) do byId[d.id] = d end
function IM.Slot(id) return byId[id] end
function IM.SlotName(id) return L["QOL_IT_SLOT_" .. tostring(id)] or ("#" .. tostring(id)) end

-- settings (key, default) and their row on the settings tab:
-- kind toggle / slider / dropdown / segment, section basics / look / menu / auto,
-- label and tip: locale keys, items: { value, locale key }, fmt: "pct" / "secs",
-- show(settings): row shown only then, text: prefix of a text with its "⋮" options
IM.OPTIONS = {
    { key = "tooltips", default = false, kind = "toggle", section = "basics", label = "QOL_IT_TOOLTIPS" },
    { key = "chat", default = false, kind = "toggle", section = "basics", label = "QOL_IT_CHAT" },

    { key = "size", default = 36, kind = "slider", section = "layout", label = "QOL_ICON_SIZE", min = 16, max = 64, step = 1 },
    { key = "gap", default = 0, kind = "slider", section = "layout", label = "QOL_GAP", min = 0, max = 16, step = 1 },
    { key = "perRow", default = 6, kind = "slider", section = "layout", label = "QOL_PER_LINE", min = 1, max = 19, step = 1 },
    { key = "grow", default = "RIGHT", kind = "segment", section = "layout", label = "QOL_IT_GROW",
      items = { { "RIGHT", "QOL_POS_RIGHT" }, { "LEFT", "QOL_POS_LEFT" }, { "DOWN", "QOL_IT_DOWN" }, { "UP", "QOL_IT_UP" } } },
    { key = "showEmpty", default = true, kind = "toggle", section = "layout", label = "QOL_IT_EMPTY", tip = "QOL_IT_EMPTY_TIP" },
    { key = "showTime", default = true, kind = "toggle", section = "look", label = "QOL_DB_TIME", text = "time" },
    { key = "readyFlash", default = true, kind = "toggle", section = "look", label = "QOL_IT_FLASH", tip = "QOL_IT_FLASH_TIP" },
    { key = "fadeMouseover", default = false, kind = "toggle", section = "fade", label = "QOL_IT_FADE_HOVER" },
    { key = "fadeCombat", default = false, kind = "toggle", section = "fade", label = "QOL_IT_FADE_COMBAT" },
    { key = "fadeAlpha", default = 0.35, kind = "slider", section = "fade", label = "QOL_IT_FADE_ALPHA", min = 0, max = 1, step = 0.05,
      fmt = "pct", show = function(s) return s.fadeMouseover or s.fadeCombat end },

    { key = "menuPos", default = "ABOVE", kind = "segment", section = "menu", label = "QOL_IT_MENU_POS",
      items = { { "ABOVE", "QOL_POS_ABOVE" }, { "BELOW", "QOL_POS_BELOW" }, { "LEFT", "QOL_POS_LEFT" }, { "RIGHT", "QOL_POS_RIGHT" } } },
    { key = "menuDir", default = "VERTICAL", kind = "segment", section = "menu", label = "QOL_IT_MENU_DIR",
      items = { { "VERTICAL", "QOL_IT_VERTICAL" }, { "HORIZONTAL", "QOL_IT_HORIZONTAL" } } },
    { key = "menuSize", default = 30, kind = "slider", section = "menu", label = "QOL_IT_MENU_SIZE", min = 16, max = 56, step = 1 },
    { key = "menuPerRow", default = 3, kind = "slider", section = "menu", label = "QOL_IT_MENU_PER_LINE", min = 1, max = 12, step = 1 },
    { key = "trinketMenu", default = false, kind = "toggle", section = "menu", label = "QOL_IT_TRINKET_MENU", tip = "QOL_IT_TRINKET_MENU_TIP" },

    -- text alerts next to the bar (one entry in IM.ALERTS each)
    { key = "alertCooldown", default = true, kind = "toggle", section = "alerts", label = "QOL_IT_ALERT_CD", tip = "QOL_IT_ALERT_CD_TIP", text = "alert" },

    { key = "autoQueue", default = false, kind = "toggle", section = "autoMain", label = "QOL_IT_AUTO", tip = "QOL_IT_AUTO_TIP" },
    { key = "autoThreshold", default = 30, kind = "slider", section = "auto", label = "QOL_IT_THRESHOLD", min = 0, max = 300, step = 5,
      fmt = "secs", tip = "QOL_IT_THRESHOLD_TIP" },
    { key = "autoMounted", default = true, kind = "toggle", section = "auto", label = "QOL_IT_AUTO_MOUNTED", tip = "QOL_IT_AUTO_MOUNTED_TIP" },

    -- cooldown bar: the queued trinkets in the bags that are cooling down
    { key = "cdBar", default = false, kind = "toggle", section = "cdbar", label = "QOL_IT_CDBAR", tip = "QOL_IT_CDBAR_TIP" },
    { key = "cdReady", default = false, kind = "toggle", section = "cdbar", label = "QOL_IT_CDBAR_READY", tip = "QOL_IT_CDBAR_READY_TIP",
      show = function(s) return s.cdBar end },
    { key = "cdSize", default = 30, kind = "slider", section = "cdbar", label = "QOL_ICON_SIZE", min = 16, max = 64, step = 1,
      show = function(s) return s.cdBar end },
    { key = "cdGap", default = 2, kind = "slider", section = "cdbar", label = "QOL_GAP", min = 0, max = 16, step = 1,
      show = function(s) return s.cdBar end },
    { key = "cdPerRow", default = 2, kind = "slider", section = "cdbar", label = "QOL_PER_LINE", min = 1, max = 12, step = 1,
      show = function(s) return s.cdBar end },
    { key = "cdGrow", default = "LEFT", kind = "segment", section = "cdbar", label = "QOL_IT_GROW",
      items = { { "LEFT", "QOL_POS_LEFT" }, { "RIGHT", "QOL_POS_RIGHT" } },
      show = function(s) return s.cdBar end },
    { key = "cdRows", default = "UP", kind = "segment", section = "cdbar", label = "QOL_IT_CD_ROWS",
      items = { { "UP", "QOL_IT_UP" }, { "DOWN", "QOL_IT_DOWN" } },
      show = function(s) return s.cdBar end },
    { key = "cdTime", default = true, kind = "toggle", section = "cdbar", label = "QOL_DB_TIME", show = function(s) return s.cdBar end },
    { key = "cdAlpha", default = 0.45, kind = "slider", section = "cdbar", label = "QOL_IT_CDBAR_ALPHA", min = 0.1, max = 1, step = 0.05,
      fmt = "pct", show = function(s) return s.cdBar end },
}

local DEFAULTS = { enabled = false,
    -- the slots on the bar, in order
    slots = { 13, 14 },
    -- waiting swaps: [slot as text] = { id = item id, link = item link }
    queue = {},
    -- trinket auto-queue: item ids, top first; [id] = { keep, stop, slot } per trinket
    priority = {}, prioOpts = {},
    timePos = "CENTER", timeSize = 0, timeX = 0, timeY = 0,
    alertPos = "ABOVE", alertSize = 14, alertX = 0, alertY = 6,
    -- the glow of the icons ("glow" is the spec, made by IM.GlowGet): while the effect runs, when ready, or both
    glowWhen = "effect" }
for _, o in ipairs(IM.OPTIONS) do DEFAULTS[o.key] = o.default end
-- shared by every character: what an item does (the effect catalogue)
local SHARED = { learned = true, customBuffs = true, hiddenBuffs = true, chars = true }
local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = deepCopy(x) end
    return o
end
IM.DeepCopy = deepCopy
-- the account part: the effect catalogue and every character's settings
function IM.Shared()
    local a = Q.Settings("items", {})
    if type(a.learned) ~= "table" then a.learned = {} end
    if type(a.customBuffs) ~= "table" then a.customBuffs = {} end
    if type(a.hiddenBuffs) ~= "table" then a.hiddenBuffs = {} end
    if type(a.chars) ~= "table" then a.chars = {} end
    return a
end
-- 1.3.3: one set of settings per character. A character seen for the first
-- time starts from what the account had before (its own slot profile, else
-- the default one; its own waiting swaps).
local function fromOld(a, key)
    local s = {}
    for k, v in pairs(a) do
        if not SHARED[k] and k ~= "profiles" and k ~= "queue" then s[k] = deepCopy(v) end
    end
    local prof = type(a.profiles) == "table" and (a.profiles[key] or a.profiles.DEFAULT)
    if type(prof) == "table" and type(prof.slots) == "table" then s.slots = deepCopy(prof.slots) end
    local q = type(a.queue) == "table" and a.queue[key]
    s.queue = type(q) == "table" and deepCopy(q) or {}
    return s
end
local function fill(s)
    for k, v in pairs(DEFAULTS) do if s[k] == nil then s[k] = deepCopy(v) end end
    if type(s.slots) ~= "table" then s.slots = { 13, 14 } end
    if type(s.queue) ~= "table" then s.queue = {} end
    if type(s.priority) ~= "table" then s.priority = {} end
    if type(s.prioOpts) ~= "table" then s.prioOpts = {} end
    -- the icons sit side by side without a gap by default (was 4)
    if not s.gapV2 then
        s.gapV2 = true
        if s.gap == 4 then s.gap = 0 end
    end
    -- cooldown bar: 2 per line, soonest in the corner, lines grow up (1.3.3 look)
    if not s.cdV2 then
        s.cdV2 = true
        if s.cdPerRow == 4 then s.cdPerRow = 2 end
        s.cdGrow = "LEFT"
    end
    -- the menu grows in columns (3 per column) by default
    if not s.menuV2 then
        s.menuV2 = true
        if s.menuPerRow == 5 then s.menuPerRow = 3 end
    end
    return s
end
function IM.Settings()
    local a = IM.Shared()
    local key = IM.CharKey()
    local s = a.chars[key]
    if type(s) ~= "table" then
        s = fromOld(a, key)
        a.chars[key] = s
    end
    return fill(s)
end
function IM.DefaultOf(k) return DEFAULTS[k] end
-- the other characters with settings (for "Copy from")
function IM.OtherChars()
    local out, me = {}, IM.CharKey()
    for k, v in pairs(IM.Shared().chars) do if k ~= me and type(v) == "table" then out[#out + 1] = k end end
    table.sort(out)
    return out
end
-- takes over every setting of another character (not its waiting swaps)
function IM.CopyFrom(key)
    local a = IM.Shared()
    local src = a.chars[key]
    if type(src) ~= "table" or key == IM.CharKey() then return false end
    local s = deepCopy(src)
    s.queue = {}
    a.chars[IM.CharKey()] = fill(s)
    if IM.Update then IM.Update() end
    return true
end

---------------------------------------------------------------------------
-- Text alerts: a line next to the bar. One entry each – check() returns the
-- text to show (nil: nothing); popups show for a moment after an event.
---------------------------------------------------------------------------
-- riding gear: items that should not stay on in a fight or an instance
IM.RIDE_GEAR = { [11122] = true,    -- Carrot on a Stick
    [25653] = true,                 -- Riding Crop
    [32481] = true }                -- Charm of Swift Flight
-- (more lines next to the bar: { key = setting, check = function() return text or nil end })
IM.ALERTS = {}
-- a riding item is on (any slot it can sit in)
function IM.RideGearOn()
    for _, slot in ipairs({ 13, 14, 10, 8, 1, 6 }) do
        local id = IM.EquippedID(slot)
        if id and IM.RIDE_GEAR[id] then return true end
    end
    return false
end
-- (the riding gear warning is a line of the Texts helper since 1.3.2)
local popupText, popupUntil
function IM.Popup(text, secs)
    popupText, popupUntil = text, GetTime() + (secs or 2.5)
    if IM.PaintAlerts then IM.PaintAlerts() end
end

---------------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------------
function IM.CharKey()
    local n = plain(ns.Call(UnitName, "player")) or "?"
    local realm = GetRealmName and plain(ns.Call(GetRealmName))
    if type(realm) == "string" and realm ~= "" then return n .. "-" .. realm end
    return n
end
-- the slot list of this character (kept as "profile" for the callers)
function IM.ProfileKey() return IM.CharKey() end
function IM.Profile() return IM.Settings() end

function IM.IsTicked(p, id)
    for _, x in ipairs(p.slots) do if x == id then return true end end
    return false
end
-- (the ticked slots keep the order they were put in: the bar shows them so)
function IM.SetTicked(p, id, on)
    for i = #p.slots, 1, -1 do if p.slots[i] == id then table.remove(p.slots, i) end end
    if on then p.slots[#p.slots + 1] = id end
    IM.Refresh()
end
-- every slot for the settings: the ticked ones in their order, then the others
function IM.SlotView(p)
    local out, seen = {}, {}
    for _, id in ipairs(p.slots) do
        for _, d in ipairs(IM.SLOTS) do if d.id == id and not seen[id] then out[#out + 1] = id; seen[id] = true end end
    end
    for _, d in ipairs(IM.SLOTS) do if not seen[d.id] then out[#out + 1] = d.id end end
    return out
end
-- a slot dragged from place "from" to "to" (places in IM.SlotView): a slot
-- dropped among the ticked ones is ticked; the ticked ones take the new order
function IM.MoveSlot(p, from, to)
    local view = IM.SlotView(p)
    local id = table.remove(view, from)
    if not id then return end
    table.insert(view, math.max(1, math.min(#view + 1, to)), id)
    local ticked = {}
    for _, x in ipairs(p.slots) do ticked[x] = true end
    if not ticked[id] and to <= #p.slots + 1 then ticked[id] = true end
    local slots = {}
    for _, x in ipairs(view) do if ticked[x] then slots[#slots + 1] = x end end
    p.slots = slots
    IM.Refresh()
end

---------------------------------------------------------------------------
-- Game: equipment, bags, cooldowns (modern C_ APIs with old fallbacks)
---------------------------------------------------------------------------
local function equippedLink(slot) return plain(ns.Call(GetInventoryItemLink, "player", slot)) end
function IM.EquippedID(slot)
    local id = GetInventoryItemID and plain(ns.Call(GetInventoryItemID, "player", slot))
    if type(id) == "number" then return id end
    return ns.Items.ID(ns.Items.String(equippedLink(slot)))
end
local function equippedIcon(slot)
    local t = GetInventoryItemTexture and plain(ns.Call(GetInventoryItemTexture, "player", slot))
    if t then return t end
    local link = equippedLink(slot)
    return link and ns.Items.Icon(link) or nil
end
local function emptyIcon(slot)
    local d = byId[slot]
    if d and GetInventorySlotInfo then
        local _, tex = ns.Call(GetInventorySlotInfo, d.inv)
        if tex then return tex end
    end
    return 134400
end

local function numSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return tonumber(ns.Call(C_Container.GetContainerNumSlots, bag)) or 0 end
    return tonumber(ns.Call(GetContainerNumSlots, bag)) or 0
end
local function bagLink(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then return plain(ns.Call(C_Container.GetContainerItemLink, bag, slot)) end
    if GetContainerItemLink then return plain(ns.Call(GetContainerItemLink, bag, slot)) end
    if C_Container and C_Container.GetContainerItemInfo then
        local info = ns.Call(C_Container.GetContainerItemInfo, bag, slot)
        return type(info) == "table" and plain(info.hyperlink) or nil
    end
end
local function equipLoc(item)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if instant then
        local _, _, _, loc = ns.Call(instant, item)
        if type(loc) == "string" and loc ~= "" then return loc end
    end
    local info = ns.Items.Info(item)
    return info and info.equipLoc
end
function IM.Fits(slot, loc)
    local d = byId[slot]
    if not d or type(loc) ~= "string" then return false end
    for _, x in ipairs(d.fits) do if x == loc then return true end end
    local also = d.also and d.also[loc]
    return also ~= nil and also() == true
end

-- the items in the bags that fit a slot: { id, link, bag, slot, icon, trinket }
function IM.BagItems(slot)
    local out, seen = {}, {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for i = 1, numSlots(bag) do
            local link = bagLink(bag, i)
            if link and not seen[link] then
                local loc = equipLoc(link)
                if IM.Fits(slot, loc) then
                    seen[link] = true
                    out[#out + 1] = { id = ns.Items.ID(ns.Items.String(link)), link = link, bag = bag, slot = i,
                        icon = ns.Items.Icon(link), trinket = loc == "INVTYPE_TRINKET" }
                end
            end
        end
    end
    return out
end
local function findInBags(id, link)
    local byIdHit
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for i = 1, numSlots(bag) do
            local l = bagLink(bag, i)
            if l then
                if link and l == link then return bag, i end
                if not byIdHit and ns.Items.ID(ns.Items.String(l)) == id then byIdHit = { bag, i } end
            end
        end
    end
    if byIdHit then return byIdHit[1], byIdHit[2] end
end

local function fmtLeftOf(left) return IM.FormatLeft and IM.FormatLeft(left) or tostring(math.floor(left)) end
-- seconds left of a plain cooldown (GCD and the like count as ready)
local function leftOf(start, dur)
    if not ns.Num(start) or not ns.Num(dur) or start <= 0 or dur <= 1.5 then return 0 end
    return math.max(0, start + dur - GetTime())
end
local function invCooldown(slot)
    if not GetInventoryItemCooldown then return nil end
    local ok, start, dur, enable = pcall(GetInventoryItemCooldown, "player", slot)
    if not ok then return nil end
    return start, dur, enable
end
local function itemCooldown(id)
    local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if not fn or not id then return 0, 0 end
    local start, dur = ns.Call(fn, id)
    if type(start) == "table" then start, dur = start.startTime, start.duration end
    return start, dur
end

---------------------------------------------------------------------------
-- Swaps and the queue
---------------------------------------------------------------------------
local function queueOf() return IM.Settings().queue end
function IM.Queued(slot) return queueOf()[tostring(slot)] end
function IM.Queue() return queueOf() end

local function say(fmt, link, slot)
    if IM.Settings().chat then ns.Print(fmt:format(tostring(link or "?"), IM.SlotName(slot))) end
end

-- can the item of this slot be swapped right now? (false, why)
function IM.CanSwap(slot)
    local d = byId[slot]
    if Q.InCombat() and not (d and d.combat) then return false, "combat" end
    if plain(ns.Call(UnitIsDeadOrGhost, "player")) == true then return false, "dead" end
    if GetCursorInfo and ns.Call(GetCursorInfo) ~= nil then return false, "cursor" end
    return true
end

local function doSwap(slot, id, link)
    local bag, bs = findInBags(id, link)
    local pickup = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    if bag and pickup and (EquipCursorItem or PickupInventoryItem) then
        ns.Call(pickup, bag, bs)
        if EquipCursorItem then ns.Call(EquipCursorItem, slot) else ns.Call(PickupInventoryItem, slot) end
        -- refused (wrong slot, item locked): back into the bag
        if GetCursorInfo and ns.Call(GetCursorInfo) ~= nil and ClearCursor then ns.Call(ClearCursor) end
        return true
    end
    -- not in the bags (the other ring / trinket slot …): by name
    if EquipItemByName then ns.Call(EquipItemByName, link or id, slot); return true end
    return false
end

local paint, layout   -- set below
-- equip an item into a slot now, or queue it. Returns "swapped", "queued" or "equipped"
function IM.Swap(slot, id, link)
    if not slot or not id then return nil end
    local q = queueOf()
    if IM.EquippedID(slot) == id then
        q[tostring(slot)] = nil
        if paint then paint() end
        return "equipped"
    end
    if not IM.CanSwap(slot) then
        q[tostring(slot)] = { id = id, link = link }
        say(L.QOL_IT_QUEUED, link, slot)
        if paint then paint() end
        return "queued"
    end
    q[tostring(slot)] = nil
    if doSwap(slot, id, link) then say(L.QOL_IT_SWAPPED, link, slot) end
    if paint then paint() end
    return "swapped"
end

-- takes the item off into the first free bag place ("empty" spot of the menu)
function IM.Unequip(slot)
    if not slot or not IM.EquippedID(slot) then return false end
    if InCombatLockdown() or (CursorHasItem and CursorHasItem()) then return false end
    local free = function(bag)
        local n = C_Container and C_Container.GetContainerNumFreeSlots and C_Container.GetContainerNumFreeSlots(bag)
            or (GetContainerNumFreeSlots and GetContainerNumFreeSlots(bag))
        return (tonumber(n) or 0) > 0
    end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        if free(bag) then
            PickupInventoryItem(slot)
            if bag == 0 then PutItemInBackpack()
            else PutItemInBag((C_Container and C_Container.ContainerIDToInventoryID or ContainerIDToInventoryID)(bag)) end
            if paint then paint() end
            return true
        end
    end
    return false
end

function IM.Cancel(slot)
    local q = queueOf()
    if not q[tostring(slot)] then return false end
    q[tostring(slot)] = nil
    if IM.Settings().chat then ns.Print(L.QOL_IT_CANCELLED:format(IM.SlotName(slot))) end
    if paint then paint() end
    ns.Fire("LG_QOL", "itemsQueue")
    return true
end
function IM.CancelAll()
    local q = queueOf()
    for k in pairs(q) do q[k] = nil end
    if paint then paint() end
    ns.Fire("LG_QOL", "itemsQueue")
end

-- one waiting swap per call: the bags settle before the next one
function IM.RunQueue()
    local q = queueOf()
    local keys = {}
    for k in pairs(q) do keys[#keys + 1] = k end
    table.sort(keys)
    local did = false
    for _, k in ipairs(keys) do
        local slot, e = tonumber(k), q[k]
        if not slot or type(e) ~= "table" or not e.id then
            q[k] = nil
        elseif IM.CanSwap(slot) then
            q[k] = nil
            if not did and IM.EquippedID(slot) ~= e.id then
                if doSwap(slot, e.id, e.link) then say(L.QOL_IT_SWAPPED, e.link, slot) end
                did = true
            end
        end
    end
    if did and next(q) then ns.Debounce("qol-items-queue", 0.4, IM.RunQueue) end
    if paint then paint() end
    ns.Fire("LG_QOL", "itemsQueue")
end
local function runSoon() if next(queueOf()) then ns.Debounce("qol-items-queue", 0.2, IM.RunQueue) end end

---------------------------------------------------------------------------
-- Trinket auto-queue
---------------------------------------------------------------------------
local function rank(id)
    for i, x in ipairs(IM.Settings().priority) do if x == id then return i end end
end
function IM.InPriority(id) return rank(id) end
function IM.TogglePriority(id)
    if not id then return end
    local list = IM.Settings().priority
    local i = rank(id)
    if i then table.remove(list, i) else list[#list + 1] = id end
    ns.Fire("LG_QOL", "itemsPriority")
end
function IM.MovePriority(from, to)
    local list = IM.Settings().priority
    local v = table.remove(list, from)
    if v then table.insert(list, math.max(1, math.min(#list + 1, to)), v) end
end
-- the list of one trinket slot (13 / 14): the trinkets of the priority that go there, in order
function IM.SlotPriority(slot)
    local out = {}
    for _, id in ipairs(IM.Settings().priority) do
        if IM.PrioOpts(id).slot == slot then out[#out + 1] = id end
    end
    return out
end
-- writes a new order of one slot's list back: the other slot's trinkets keep their places
local function writeSlot(slot, ids)
    local list, k = IM.Settings().priority, 0
    for i, id in ipairs(list) do
        if IM.PrioOpts(id).slot == slot then k = k + 1; list[i] = ids[k] end
    end
    for j = k + 1, #ids do list[#list + 1] = ids[j] end
end
function IM.MovePriorityInSlot(slot, from, to)
    local ids = IM.SlotPriority(slot)
    local v = table.remove(ids, from)
    if not v then return end
    table.insert(ids, math.max(1, math.min(#ids + 1, to)), v)
    writeSlot(slot, ids)
end
-- puts a trinket on a slot's list (at = place in that list, nil = the end); from the
-- other list it moves over
function IM.AddToSlot(id, slot, at)
    if not id then return nil end
    local list = IM.Settings().priority
    local had = rank(id)
    if had then table.remove(list, had) end
    IM.PrioOpts(id).slot = slot
    local ids = IM.SlotPriority(slot)
    table.insert(ids, math.max(1, math.min(#ids + 1, at or #ids + 1)), id)
    -- the new one needs a place in the whole list: at the end, then the slot's order is written
    list[#list + 1] = id
    writeSlot(slot, ids)
    ns.Fire("LG_QOL", "itemsPriority")
    return id
end
---------------------------------------------------------------------------
-- Effect catalogue: which buffs an item gives (built-in list in ItemBuffs.lua,
-- own entries and switched-off built-in ones in the settings)
---------------------------------------------------------------------------
function IM.BuffEntry(id)
    local s = IM.Shared()
    local own = s.customBuffs[id]
    if own then return own, "own" end
    if s.hiddenBuffs[id] then return nil end
    local b = ns.ITEM_BUFFS and ns.ITEM_BUFFS[id]
    return b, b and "builtin" or nil
end
-- "[Item link] 1291097, 1291098" or "272437 1291097" (also spell links): adds or replaces an entry
function IM.AddBuffEntry(text)
    text = tostring(text or "")
    local itemPart = text:match("|Hitem:[^|]+|h%[.-%]|h") or text:match("^%s*(%d+)")
    local id = itemPart and (ns.Items.ID(ns.Items.String(itemPart)) or tonumber(itemPart))
    if not id then return nil, "item" end
    local rest = text:gsub("|Hitem:[^|]+|h%[.-%]|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if not text:match("|Hitem:") then rest = rest:gsub("^%s*%d+", "", 1) end
    local buffs = {}
    for sid in rest:gmatch("|Hspell:(%d+)") do buffs[#buffs + 1] = tonumber(sid) end
    rest = rest:gsub("|Hspell:[^|]+|h%[.-%]|h", "")
    for n in rest:gmatch("%d+") do buffs[#buffs + 1] = tonumber(n) end
    if #buffs == 0 then return nil, "buffs" end
    local s = IM.Shared()
    s.customBuffs[id] = { buffs = buffs }
    s.hiddenBuffs[id] = nil
    return id, buffs
end
function IM.RemoveBuffEntry(id)
    local s = IM.Shared()
    if s.customBuffs[id] then s.customBuffs[id] = nil; s.learned[id] = nil; return true end
    if ns.ITEM_BUFFS and ns.ITEM_BUFFS[id] then s.hiddenBuffs[id] = true; return true end
    return false
end
function IM.RestoreBuiltin(id) IM.Shared().hiddenBuffs[id] = nil end
-- the newest buff on you (the one a use just gave) becomes the entry of the item in a slot
function IM.TakeNewestBuff(slot)
    local id = IM.EquippedID(slot)
    if not id then return nil, "item" end
    local CU = C_UnitAuras
    if not (CU and CU.GetAuraDataByIndex) then return nil, "api" end
    local best, bestAt
    for i = 1, 40 do
        local ok, a = pcall(CU.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or type(a) ~= "table" then break end
        local dur, exp, sid = a.duration, a.expirationTime, a.spellId
        if not ns.IsSecret(dur) and not ns.IsSecret(exp) and not ns.IsSecret(sid) and ns.Num(dur) and ns.Num(exp) and dur > 0 then
            local at = exp - dur
            if not bestAt or at > bestAt then best, bestAt = sid, at end
        end
    end
    -- the buff must have come with the item's last use (its cooldown started then)
    local cs = GetInventoryItemCooldown and select(1, GetInventoryItemCooldown("player", slot))
    if not best or ns.IsSecret(cs) or not ns.Num(cs) or cs <= 0 or math.abs(bestAt - cs) > 3 then return nil, "buff" end
    IM.Shared().customBuffs[id] = { buffs = { best } }
    return id, best
end

-- every buff / debuff id an item may give: own entry, built-in one, learned one, the item's own spell
function IM.BuffIDs(id)
    local out, seen = {}, {}
    local function add(x) if x and not seen[x] then seen[x] = true; out[#out + 1] = x end end
    local s = IM.Shared()
    local own = s.customBuffs[id]
    for _, x in ipairs(own and (own.buffs or own) or {}) do add(x) end
    local b = not s.hiddenBuffs[id] and ns.ITEM_BUFFS and ns.ITEM_BUFFS[id]
    for _, x in ipairs(b and (b.buffs or b) or {}) do add(x) end
    if s.learned[id] then add(s.learned[id].id) end
    local getSpell = GetItemSpell or (C_Item and C_Item.GetItemSpell)
    if getSpell then
        local ok, _, sid = pcall(getSpell, id)
        if ok and sid and not ns.IsSecret(sid) then add(sid) end
    end
    return out
end
function IM.DebuffIDs(id)
    local s = IM.Shared()
    local out = {}
    local own = s.customBuffs[id]
    for _, x in ipairs(own and own.debuffs or {}) do out[#out + 1] = x end
    local b = not s.hiddenBuffs[id] and ns.ITEM_BUFFS and ns.ITEM_BUFFS[id]
    for _, x in ipairs(b and b.debuffs or {}) do out[#out + 1] = x end
    return out
end
-- the aura overlay (when installed) draws a running item effect over an icon by itself –
-- swipe, countdown and edge, also while the game hides aura times
function IM.UsesOverlay()
    return type(ForeverAuras) == "table" and type(ForeverAuras.AuraOverlay) == "function"
end
function IM.SyncOverlay(b, itemID, icon)
    if not b then return end
    local ov = b.lgOverlay
    if ov and ov.released then ov = nil; b.lgOverlay = nil end
    local want = IM.UsesOverlay() and itemID ~= nil
    if not ov then
        if not want then return end
        local ok, o = pcall(ForeverAuras.AuraOverlay, b, {
            spellIDs = IM.BuffIDs(itemID), debuffSpellIDs = IM.DebuffIDs(itemID), texture = icon,
            textureCoords = { 0.08, 0.92, 0.08, 0.92 }, swipe = true, swipeVisible = true,
            countdownFont = STANDARD_TEXT_FONT, countdownSize = 12, countdownFlags = "OUTLINE", countdownColor = { 0.35, 1, 0.35, 1 },
            border = { 1, 0.85, 0.1, 1 }, borderSize = 1 })
        if not ok or not o then return end
        b.lgOverlay, b.lgOverlayItem, b.lgOverlayIcon = o, itemID, icon
        return
    end
    if ov.SetEnabled then pcall(ov.SetEnabled, ov, want) end
    if want and b.lgOverlayItem ~= itemID and ov.SetSpellIDs then
        pcall(ov.SetSpellIDs, ov, IM.BuffIDs(itemID), IM.DebuffIDs(itemID))
        b.lgOverlayItem = itemID
    end
    if want and b.lgOverlayIcon ~= icon and ov.SetTexture then
        pcall(ov.SetTexture, ov, icon, { 0.08, 0.92, 0.08, 0.92 })
        b.lgOverlayIcon = icon
    end
end
-- true while the overlay shows a running effect (then our own time and grey step aside)
function IM.OverlayActive(b)
    local ov = b and b.lgOverlay
    if not ov or ov.released then return false end
    for _, m in ipairs({ "IsActive", "IsShown", "IsVisible" }) do
        if type(ov[m]) == "function" then
            local ok, v = pcall(ov[m], ov)
            if ok and type(v) == "boolean" then return v end
        end
    end
    return false
end

-- text: link, "item:…" or an ID (or the ID itself); at: position (default: the end).
-- An item already in the list moves to `at` when one is given.
function IM.AddPriority(text, at)
    local id = type(text) == "number" and text or ns.Items.ID(ns.Items.String(text)) or tonumber(text)
    if not id then return nil, "unknown" end
    local list = IM.Settings().priority
    local had = rank(id)
    if had and not at then return nil, "exists" end
    if had then table.remove(list, had); if at > had then at = at - 1 end end
    table.insert(list, math.max(1, math.min(#list + 1, at or #list + 1)), id)
    ns.Fire("LG_QOL", "itemsPriority")
    return id
end

function IM.IsTrinket(item) return equipLoc(item) == "INVTYPE_TRINKET" end

-- your trinkets: worn ones first, then the ones in the bags (one entry per item ID)
function IM.OwnTrinkets()
    local out, seen = {}, {}
    for _, slot in ipairs({ 13, 14 }) do
        local link = equippedLink(slot)
        local id = link and ns.Items.ID(ns.Items.String(link))
        if id and not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, link = link, icon = ns.Items.Icon(link), worn = slot }
        end
    end
    for _, it in ipairs(IM.BagItems(13)) do
        if it.id and it.trinket and not seen[it.id] then
            seen[it.id] = true
            out[#out + 1] = { id = it.id, link = it.link, icon = it.icon }
        end
    end
    return out
end

-- the options of one trinket of the list: keep (not taken off while its
-- effect runs, default on), stop (stays on once worn), slot (13 or 14: the
-- queue puts it only there, a trinket never changes its slot)
local function defaultSlot(id)
    if IM.EquippedID(14) == id then return 14 end
    if IM.EquippedID(13) == id then return 13 end
    -- not worn: the slot with fewer trinkets in the list
    local s, n = IM.Settings(), { [13] = 0, [14] = 0 }
    for _, other in ipairs(s.priority) do
        local e = other ~= id and s.prioOpts[other]
        if type(e) == "table" and n[e.slot] then n[e.slot] = n[e.slot] + 1 end
    end
    return n[14] < n[13] and 14 or 13
end
function IM.PrioOpts(id)
    local o = IM.Settings().prioOpts
    local e = o[id]
    if type(e) ~= "table" then e = { keep = true }; o[id] = e end
    if e.slot ~= 13 and e.slot ~= 14 then e.slot = defaultSlot(id) end
    return e
end
function IM.ItemLeft(id) return leftOf(itemCooldown(id)) end
function IM.SlotLeft(slot)
    local start, dur = invCooldown(slot)
    if ns.IsSecret(start) or ns.IsSecret(dur) then return nil end
    return leftOf(start, dur), dur
end

-- a trinket of the list: where it is (short line) and its state on the right
-- -> sub, state text, colour role
function IM.PrioState(id)
    local worn = (IM.EquippedID(13) == id and 13) or (IM.EquippedID(14) == id and 14)
    local left
    if worn then
        left = IM.SlotLeft(worn) or 0
    else
        local inBags = false
        for _, it in ipairs(IM.BagItems(13)) do if it.id == id then inBags = true; break end end
        if not inBags then return L.QOL_IT_PRIO_MISSING, nil end
        left = IM.ItemLeft(id)
    end
    local sub = worn and (L.QOL_IT_WORN .. " · " .. IM.SlotName(worn)) or L.QOL_IT_IN_BAGS
    if left > 0 then return sub, L.QOL_IT_PRIO_CD:format(IM.FormatLeft(left)), "warn" end
    return sub, L.QOL_IT_PRIO_READY, "good"
end
-- the line under a trinket of the list: place, state and its options
function IM.PrioSub(i, id)
    local parts = { L.QOL_IT_IN_PRIO:format(i) }
    local worn = (IM.EquippedID(13) == id and 13) or (IM.EquippedID(14) == id and 14)
    if worn then
        parts[#parts + 1] = L.QOL_IT_WORN .. " · " .. IM.SlotName(worn)
    else
        local inBags = false
        for _, it in ipairs(IM.BagItems(13)) do if it.id == id then inBags = true; break end end
        if not inBags then parts[#parts + 1] = L.QOL_IT_PRIO_MISSING
        else
            local left = IM.ItemLeft(id)
            parts[#parts + 1] = left > 0 and L.QOL_IT_PRIO_CD:format(IM.FormatLeft(left)) or L.QOL_IT_PRIO_READY
        end
    end
    local o = IM.PrioOpts(id)
    if o.stop then parts[#parts + 1] = L.QOL_IT_PRIO_STOP end
    parts[#parts + 1] = IM.SlotName(o.slot)
    return table.concat(parts, " · ")
end
-- what the auto-queue would do now: { { slot, id, link, why } }, and per slot why it waits
function IM.AutoPlan()
    local s = IM.Settings()
    local plan, waits = {}, {}
    if #s.priority == 0 then return plan, waits end
    if s.autoMounted and IsMounted and plain(ns.Call(IsMounted)) == true then waits.all = "mounted"; return plan, waits end
    local q = queueOf()
    local taken = {}
    for _, e in pairs(q) do if type(e) == "table" and e.id then taken[e.id] = true end end
    for _, slot in ipairs({ 13, 14 }) do
        local cur = IM.EquippedID(slot)
        if cur then taken[cur] = true end
    end
    local bag
    for _, slot in ipairs({ 13, 14 }) do
        if not q[tostring(slot)] then
            local cur = IM.EquippedID(slot)
            local curRank = cur and rank(cur)
            local opt = cur and curRank and IM.PrioOpts(cur)
            local left, dur = IM.SlotLeft(slot)
            if opt and opt.stop then
                waits[slot] = "stop"
            elseif opt and opt.keep ~= false and (IM.EffectLeft(slot, GetTime()) or 0) > 0 then
                waits[slot] = "active"
            elseif left then
                -- the 30 s lock after equipping is no reason to swap
                local busy = ns.Num(dur) and dur > 30 and left > (tonumber(s.autoThreshold) or 30)
                if not bag then
                    bag = IM.BagItems(slot)
                    table.sort(bag, function(a, b) return (rank(a.id) or 9999) < (rank(b.id) or 9999) end)
                end
                for _, it in ipairs(bag) do
                    local r = rank(it.id)
                    local o = r and IM.PrioOpts(it.id)
                    local fits = o and o.slot == slot
                    -- better: higher in the list (or the worn one is not in it at all and cooling down)
                    if r and fits and not taken[it.id] and (busy or not cur or (curRank and r < curRank and left <= 0))
                        and IM.ItemLeft(it.id) <= 0 then
                        taken[it.id] = true
                        plan[#plan + 1] = { slot = slot, id = it.id, link = it.link, why = busy and "cooldown" or "better" }
                        break
                    end
                end
            end
        end
    end
    return plan, waits
end

function IM.AutoCheck()
    local s = IM.Settings()
    if not (s.enabled and s.autoQueue) then return end
    local plan = IM.AutoPlan()
    for _, p in ipairs(plan) do IM.Swap(p.slot, p.id, p.link) end
end

-- the "Now" card: one line per trinket slot (or one line when the queue is off,
-- empty or mounted) -> { { slot = 13 | nil, text } }
function IM.AutoStatusLines()
    local s = IM.Settings()
    if not s.autoQueue then return { { text = L.QOL_IT_STATUS_OFF } } end
    if #s.priority == 0 then return { { text = L.QOL_IT_STATUS_EMPTY } } end
    local _, waits = IM.AutoPlan()
    if waits.all == "mounted" then return { { text = L.QOL_IT_STATUS_MOUNTED } } end
    local q, out = queueOf(), {}
    for _, slot in ipairs({ 13, 14 }) do
        local name = IM.EquippedName(slot) or L.QOL_IT_EMPTY_SLOT
        local e = q[tostring(slot)]
        local text
        if type(e) == "table" then
            local info = ns.Items.Info(e.id)
            text = L.QOL_IT_NOW_QUEUED:format(info and info.name or tostring(e.link or e.id))
        elseif waits[slot] == "active" then
            text = L.QOL_IT_STATUS_ACTIVE:format(name)
        elseif waits[slot] == "stop" then
            text = L.QOL_IT_STATUS_STOP:format(name)
        else
            -- the next trinket of this slot's list in the bags that is ready or cools down
            local nextId, nextLeft
            for _, id in ipairs(IM.SlotPriority(slot)) do
                if IM.EquippedID(13) ~= id and IM.EquippedID(14) ~= id then
                    local l = IM.ItemLeft(id)
                    if not nextLeft or l < nextLeft then nextId, nextLeft = id, l end
                    if l <= 0 then break end
                end
            end
            local left = IM.SlotLeft(slot) or 0
            local info = nextId and ns.Items.Info(nextId)
            local nn = nextId and (info and info.name or ("#" .. nextId))
            if left > 0 and nn then
                text = nextLeft > 0 and L.QOL_IT_NOW_CD_WAIT:format(name, fmtLeftOf(left), nn, fmtLeftOf(nextLeft))
                    or L.QOL_IT_NOW_CD_NEXT:format(name, fmtLeftOf(left), nn)
            elseif left > 0 then
                text = L.QOL_IT_NOW_CD:format(name, fmtLeftOf(left))
            else
                text = L.QOL_IT_NOW_READY:format(name)
            end
        end
        out[#out + 1] = { slot = slot, text = text }
    end
    return out
end

-- one line for the settings: the waiting swaps, else what the queue waits for
function IM.AutoStatus()
    local s = IM.Settings()
    if not s.autoQueue then return L.QOL_IT_STATUS_OFF end
    if #s.priority == 0 then return L.QOL_IT_STATUS_EMPTY end
    local parts = {}
    for k, e in pairs(queueOf()) do
        if type(e) == "table" then parts[#parts + 1] = L.QOL_IT_STATUS_QUEUED:format(tostring(e.link or e.id), IM.SlotName(tonumber(k))) end
    end
    if #parts > 0 then table.sort(parts); return table.concat(parts, "  ·  ") end
    local _, waits = IM.AutoPlan()
    if waits.all == "mounted" then return L.QOL_IT_STATUS_MOUNTED end
    -- the next trinket of the list in the bags that cools down
    local soon, soonLeft
    for _, id in ipairs(s.priority) do
        if IM.EquippedID(13) ~= id and IM.EquippedID(14) ~= id then
            local l = IM.ItemLeft(id)
            if l > 0 and (not soonLeft or l < soonLeft) then soon, soonLeft = id, l end
        end
    end
    for _, slot in ipairs({ 13, 14 }) do
        if waits[slot] == "active" then parts[#parts + 1] = L.QOL_IT_STATUS_ACTIVE:format(IM.EquippedName(slot) or IM.SlotName(slot)) end
        if waits[slot] == "stop" then parts[#parts + 1] = L.QOL_IT_STATUS_STOP:format(IM.EquippedName(slot) or IM.SlotName(slot)) end
    end
    if soon then
        local info = ns.Items.Info(soon)
        parts[#parts + 1] = L.QOL_IT_STATUS_SOON:format(info and info.name or ("#" .. soon), fmtLeftOf(soonLeft))
    end
    return #parts > 0 and table.concat(parts, "  ·  ") or L.QOL_IT_STATUS_IDLE
end

---------------------------------------------------------------------------
-- Icons (also used by the preview on the settings tab)
---------------------------------------------------------------------------
local SAMPLE_ICONS = { "Interface\\Icons\\INV_Jewelry_Talisman_10", "Interface\\Icons\\INV_Misc_Rune_06",
    "Interface\\Icons\\INV_Misc_StoneTablet_11", "Interface\\Icons\\INV_Jewelry_Ring_15", "Interface\\Icons\\INV_Misc_Orb_02" }
IM.SAMPLE_ICONS = SAMPLE_ICONS
local SAMPLE_CD = 12

-- an icon: border, item texture, cooldown swipe, time, queued mark, ready flash
function IM.NewIcon(parent, name, secure)
    local b = CreateFrame("Button", name, parent, secure and "SecureActionButtonTemplate" or nil)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.border:SetColorTexture(0, 0, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    ns.Theme.Crop(b.icon)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.icon)
    if b.cd.SetDrawEdge then b.cd:SetDrawEdge(false) end
    if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
    b.texts = CreateFrame("Frame", nil, b)
    b.texts:SetAllPoints()
    b.texts:SetFrameLevel((b:GetFrameLevel() or 1) + 4)
    b.time = b.texts:CreateFontString(nil, "OVERLAY")
    -- queued: the waiting item small in the corner, with a gold edge
    b.queued = CreateFrame("Frame", nil, b.texts)
    b.queued.edge = b.queued:CreateTexture(nil, "BACKGROUND")
    b.queued.edge:SetAllPoints()
    b.queued.edge:SetColorTexture(1, 0.82, 0.2, 1)
    b.queued.tex = b.queued:CreateTexture(nil, "ARTWORK")
    b.queued.tex:SetPoint("TOPLEFT", 1, -1)
    b.queued.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    ns.Theme.Crop(b.queued.tex)
    b.queued:SetPoint("BOTTOMRIGHT", -1, 1)
    b.queued:Hide()
    -- ready flash: a small one-shot fade on the icon (no loop)
    b.flash = b.texts:CreateTexture(nil, "OVERLAY")
    b.flash:SetAllPoints(b.icon)
    b.flash:SetColorTexture(1, 1, 1, 1)
    if b.flash.SetBlendMode then b.flash:SetBlendMode("ADD") end
    b.flash:SetAlpha(0)
    b.flashAnim = b.flash:CreateAnimationGroup()
    local a = b.flashAnim:CreateAnimation("Alpha")
    a:SetFromAlpha(0.85); a:SetToAlpha(0); a:SetDuration(0.6)
    -- a light hover
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints(b.icon)
    b.hl:SetColorTexture(1, 1, 1, 0.15)
    ns.Glows.Host(b)
    return b
end

function IM.StyleIcon(b, size)
    local s = IM.Settings()
    b:SetSize(size, size)
    local auto = math.max(9, math.floor(size * 0.38))
    if not Q.Font(b.time, s, "time", (tonumber(s.timeSize) or 0) > 0 and s.timeSize or auto) then b.time:SetTextColor(1, 1, 1) end
    Q.PlaceText(b.time, b, s.timePos, s.timeX, s.timeY, 2)
    local qs = math.max(10, math.floor(size * 0.42))
    b.queued:SetSize(qs, qs)
end

-- the time left while the cooldown runs: 1:02:05, 9:31, 45, 3.2
local fmtLeft
function IM.FormatLeft(left) return fmtLeft(left) end
fmtLeft = function(left)
    local own = ns.Theme.FormatTime(left); if own then return own end
    if left >= 3600 then
        local h = math.floor(left / 3600)
        return ("%d:%02d:%02d"):format(h, math.floor((left - h * 3600) / 60), math.floor(left % 60))
    end
    if left >= 60 then return ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)) end
    if left >= 10 then return ("%d"):format(math.floor(left)) end
    return ("%.1f"):format(left)
end
function IM.Flash(b)
    if not IM.Settings().readyFlash then return end
    b.lastFlash = GetTime()
    b.flashAnim:Stop()
    b.flashAnim:Play()
end
-- time text of a plain cooldown; the flash when it ends
-- the item's own effect while it runs (the buff its use gives): seconds left or nil
local itemSpell = {}
local buffs, buffsAt = {}, -1
local function keep(name, exp, spellId)
    if ns.IsSecret(exp) or not ns.Num(exp) or exp <= 0 then return end
    if name and not ns.IsSecret(name) then buffs[name] = exp end
    if spellId and not ns.IsSecret(spellId) then buffs[spellId] = exp end
end
-- every buff of the player with its end time, once per tick (C_UnitAuras, else UnitBuff / UnitAura)
local function scanBuffs(now)
    if buffsAt == now then return buffs end
    buffsAt = now
    wipe(buffs)
    local CU = C_UnitAuras
    for i = 1, 40 do
        if CU and CU.GetAuraDataByIndex then
            local ok, a = pcall(CU.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or type(a) ~= "table" then break end
            keep(a.name, a.expirationTime, a.spellId)
        else
            local fn = UnitBuff or (UnitAura and function(u, n) return UnitAura(u, n, "HELPFUL") end)
            if not fn then break end
            local ok, name, _, _, _, _, exp, _, _, _, spellId = pcall(fn, "player", i)
            if not ok or not name then break end
            keep(name, exp, spellId)
        end
    end
    return buffs
end
local durations = {}
function IM.EffectLeft(slot, now)
    local id = IM.EquippedID(slot)
    if not id then return nil end
    -- (kept once known; asked again while the game has not loaded the item yet)
    local sp = itemSpell[id]
    if not sp then
        local getSpell = GetItemSpell or (C_Item and C_Item.GetItemSpell)
        if getSpell then
            local ok, name, spellId = pcall(getSpell, id)
            if ok and name and not ns.IsSecret(name) then sp = { name = name, id = spellId }; itemSpell[id] = sp end
        end
    end
    local entry = IM.BuffEntry(id)
    if not sp and not IM.Shared().learned[id] and not entry then return nil end
    sp = sp or {}
    -- the game's direct lookup for the player's own aura; while the game keeps
    -- aura times hidden: a duration object the cooldown widget draws by itself
    local CU = C_UnitAuras
    -- the buffs the item gives: the catalogue (ItemBuffs.lua), the one learned at a use, the item's own spell
    local candidates = IM.BuffIDs(id)
    for _, spellId in ipairs(candidates) do
        if spellId and CU then
            local get = CU.GetPlayerAuraBySpellID or (CU.GetUnitAuraBySpellID and function(x) return CU.GetUnitAuraBySpellID("player", x) end)
            local ok, a = false, nil
            if get then ok, a = pcall(get, spellId) end
            if ok and a ~= nil and not ns.IsSecret(a) and type(a) == "table" then
                local okE, exp = pcall(function() return a.expirationTime end)
                if okE and not ns.IsSecret(exp) and ns.Num(exp) and exp > 0 then
                    local left = exp - now
                    if left > 0 then return left end
                end
                local okI, inst = pcall(function() return a.auraInstanceID end)
                if okI and inst ~= nil and not ns.IsSecret(inst) and CU.GetAuraDuration then
                    local okD, d = pcall(CU.GetAuraDuration, "player", inst)
                    if okD and d ~= nil and not ns.IsSecret(d) then return nil, d, inst end
                end
                -- a duration object of our own, set from the (hidden) end and length
                if C_DurationUtil and C_DurationUtil.CreateDuration then
                    local okT, dur = pcall(function() return a.duration end)
                    if okE and okT then
                        durations[slot] = durations[slot] or C_DurationUtil.CreateDuration()
                        local o = durations[slot]
                        if o and o.SetTimeFromEnd and pcall(o.SetTimeFromEnd, o, exp, dur) then return nil, o, "own" .. slot end
                    end
                end
            end
        end
    end
    local list = scanBuffs(now)
    local learned = IM.Shared().learned[id]
    local exp = (learned and ((learned.id and list[learned.id]) or (learned.name and list[learned.name])))
        or (sp.id and list[sp.id]) or list[sp.name]
    local left = exp and exp - now
    return left and left > 0 and left or nil
end
-- a use just happened (its cooldown started): the buff that appears in the next
-- moment belongs to the item – remembered for next time (also after /reload)
-- own spells cast a moment ago (Sprint, Evasion …): never the item's effect
local ownCasts = {}
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit == "player" and not ns.IsSecret(spellID) and ns.Num(spellID) then ownCasts[spellID] = GetTime() end
end)
local function itemSpell(id)
    local fn = GetItemSpell or (C_Item and C_Item.GetItemSpell)
    if not (fn and id) then return nil end
    local ok, name, sid = pcall(fn, id)
    if not ok then return nil end
    return (not ns.IsSecret(name)) and name or nil, (not ns.IsSecret(sid)) and sid or nil
end
-- a spell of your own class (known to you): not an item effect
local function ownSpell(sid)
    if not ns.Num(sid) then return false end
    if IsPlayerSpell and plain(ns.Call(IsPlayerSpell, sid)) == true then return true end
    if IsSpellKnown and plain(ns.Call(IsSpellKnown, sid)) == true then return true end
    return false
end
IM.OwnSpell = ownSpell
-- learned by mistake: a buff of one of your own spells (e.g. Sprint) – forgotten
-- (a few seconds after login, when the spellbook is there)
function IM.ForgetOwnSpells()
    local a = IM.Shared()
    local n = 0
    for item, l in pairs(a.learned) do
        if type(l) == "table" and ownSpell(l.id) then
            a.learned[item] = nil
            local c = a.customBuffs[item]
            if type(c) == "table" and c.learned then a.customBuffs[item] = nil end
            n = n + 1
        end
    end
    return n
end
ns.On("LG_READY", function() ns.After(5, function() IM.ForgetOwnSpells() end) end)
function IM.LearnEffect(slot, useTime)
    local id = IM.EquippedID(slot)
    if not id then return end
    -- a buff of an own spell (cast just now, or one you know) never counts
    local useName, useId = itemSpell(id)
    local function look()
        local CU = C_UnitAuras
        if not (CU and CU.GetAuraDataByIndex) then return end
        for i = 1, 40 do
            local ok, a = pcall(CU.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or type(a) ~= "table" then break end
            local dur, exp = a.duration, a.expirationTime
            if not ns.IsSecret(dur) and not ns.IsSecret(exp) and ns.Num(dur) and ns.Num(exp) and dur > 0 and dur <= 120 then
                local applied = exp - dur
                local sid = a.spellId
                local same = (useId and sid == useId) or (useName and not ns.IsSecret(a.name) and a.name == useName)
                local cast = ownCasts[sid]
                local mine = not same and ((cast and math.abs(cast - useTime) < 2.5) or ownSpell(sid))
                if applied >= useTime - 0.6 and applied <= useTime + 1.6 and not ns.IsSecret(sid) and not mine then
                    IM.Shared().learned[id] = { id = a.spellId, name = not ns.IsSecret(a.name) and a.name or nil }
                    -- (into the catalogue as an own entry unless it already knows the item)
                    if not IM.BuffEntry(id) then IM.Shared().customBuffs[id] = { buffs = { a.spellId }, learned = true } end
                    return true
                end
            end
        end
    end
    for _, delay in ipairs({ 0.2, 0.6, 1.2 }) do
        ns.After(delay, function() if not IM.Shared().learned[id] then look() end end)
    end
end

-- greyed while the item cools down (and not running)
local function dim(b, on)
    if b.dimmed == on then return end
    b.dimmed = on
    b.icon:SetDesaturated(on)
    b.icon:SetVertexColor(on and 0.75 or 1, on and 0.75 or 1, on and 0.75 or 1)
end
IM.Dim = dim
local function tickIcon(b, now)
    local s = IM.Settings()
    -- the item's effect runs: its time left in green, the icon bright
    local eff, durObj, inst
    -- the aura overlay draws the effect: our time and grey step aside while it runs
    if b.lgOverlay and IM.OverlayActive(b) then
        dim(b, false)
        b.time:SetText("")
        b.effect = true
        return
    end
    if b.slot and not b.isMenu then eff, durObj, inst = IM.EffectLeft(b.slot, now) end
    -- hidden times: the game draws the countdown of the effect (green) over the icon
    if durObj then
        if not b.effCd then
            b.effCd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
            b.effCd:SetAllPoints(b.icon)
            if b.effCd.SetDrawSwipe then b.effCd:SetDrawSwipe(false) end
            if b.effCd.SetDrawEdge then b.effCd:SetDrawEdge(false) end
            if b.effCd.SetHideCountdownNumbers then b.effCd:SetHideCountdownNumbers(false) end
            b.effCd:SetFrameLevel(b.texts:GetFrameLevel() + 1)
        end
        if b.effInst ~= inst or not b.effCd:IsShown() then
            if b.effCd.SetCooldownFromDurationObject and pcall(b.effCd.SetCooldownFromDurationObject, b.effCd, durObj) then
                b.effInst = inst
                b.effCd:Show()
                local fs = b.effCd.GetCountdownFontString and b.effCd:GetCountdownFontString()
                if fs then fs:SetTextColor(0.35, 1, 0.35) end
            end
        end
        dim(b, false)
        b.time:SetText("")
        b.effect = true
        return
    elseif b.effCd and b.effCd:IsShown() then
        b.effCd:Hide()
        b.effInst = nil
    end
    if eff then
        dim(b, false)
        b.time:SetText(s.showTime and fmtLeft(eff) or "")
        b.time:SetTextColor(0.35, 1, 0.35)
        b.effect = true
        return
    end
    if b.effect then b.effect = nil; b.time:SetTextColor(1, 1, 1); b.time:SetText("") end
    if not b.cdEnd then dim(b, false); return end
    local left = b.cdEnd - now
    if left <= 0 then
        b.cdEnd = nil
        b.time:SetText("")
        dim(b, false)
        IM.Flash(b)
        return
    end
    dim(b, true)
    b.time:SetText(s.showTime and fmtLeft(left) or "")
end

-- the glow of an icon: while the item's effect runs, or while a usable item is ready
local useSpell = {}   -- item id -> true / false (has a "Use:")
local function usable(id)
    if not id then return false end
    if useSpell[id] == nil then
        local getSpell = GetItemSpell or (C_Item and C_Item.GetItemSpell)
        local ok, name, sid = false, nil, nil
        if getSpell then ok, name, sid = pcall(getSpell, id) end
        if not ok then return false end
        if name == nil and sid == nil then return false end   -- (maybe not loaded yet: asked again)
        useSpell[id] = true
    end
    return useSpell[id]
end
IM.GlowGet, IM.GlowSet = ns.Glows.Store(function() return IM.Settings() end, "glow")
function IM.PaintGlow(b)
    if b.isMenu then return end
    local s = IM.Settings()
    local spec = IM.GlowGet()
    local want = false
    if spec.style ~= "none" then
        local when = s.glowWhen or "effect"
        if b.effect and when ~= "ready" then want = true
        elseif not b.effect and when ~= "effect" and not b.cdEnd and not b.cdSecret and not b.dimmed
            and (b.sampleReady or usable(b.slot and IM.EquippedID(b.slot))) then want = true end
    end
    if not want and not b.lgGlowHost then return end
    ns.Glows.Show(ns.Glows.Host(b), want and spec or nil)
end
function IM.TickIcon(b, now)
    tickIcon(b, now)
    IM.PaintGlow(b)
end
-- start / duration as the game gives them (hidden values go to the swipe as they are)
function IM.SetCooldown(b, start, dur, enable)
    local s = IM.Settings()
    if ns.IsSecret(start) or ns.IsSecret(dur) then
        pcall(b.cd.SetCooldown, b.cd, start, dur)
        b.cdSecret = true
        if b.cd.SetHideCountdownNumbers then pcall(b.cd.SetHideCountdownNumbers, b.cd, not s.showTime) end
        b.cdEnd = nil
        b.time:SetText("")
        return
    end
    if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
    b.cdSecret = nil
    if ns.Num(start) and ns.Num(dur) and start > 0 and dur > 1.5 and enable ~= 0 then
        local stop = start + dur
        if b.cdEnd ~= stop then
            b.cd:SetCooldown(start, dur)
            -- just used (a bar icon): learn which buff it gives
            -- (the 30 s lock after equipping is no use)
            if b.slot and not b.isMenu and dur > 31 and math.abs(GetTime() - start) < 2 then IM.LearnEffect(b.slot, start) end
        end
        b.cdEnd = stop
        IM.TickIcon(b, GetTime())
    else
        if b.cdEnd then
            -- ended between two ticks
            if GetTime() >= b.cdEnd - 0.5 then IM.Flash(b) end
            b.cdEnd = nil
            if b.cd.Clear then b.cd:Clear() else b.cd:SetCooldown(0, 0) end
        end
        b.time:SetText("")
    end
end

---------------------------------------------------------------------------
-- The bar of icons
---------------------------------------------------------------------------
local frame, holder, menu
local buttons, order = {}, {}
local pendingLayout = false
local hovered = false
function IM.Buttons() return buttons end
function IM.Order() return order end
function IM.Frame() return frame end

-- x, y of the n-th icon (0-based) and the size of the whole block
function IM.Grid(n, count, size, gap, per, grow)
    per = math.max(1, per)
    local step = size + gap
    local lines = math.ceil(math.max(1, count) / per)
    local along = math.min(per, math.max(1, count))
    local a, l = n % per, math.floor(n / per)
    local x, y, w, h
    if grow == "DOWN" or grow == "UP" then
        w, h = lines * step - gap, along * step - gap
        x = l * step
        y = (grow == "DOWN") and a * step or (along - 1 - a) * step
    else
        w, h = along * step - gap, lines * step - gap
        x = (grow == "LEFT") and (along - 1 - a) * step or a * step
        y = l * step
    end
    return x, -y, w, h
end

local function sampleOn() return Q.Sample("items") end

local function updateFade()
    if not frame then return end
    local s = IM.Settings()
    local a = 1
    if not hovered and not (menu and menu:IsShown()) and not sampleOn() then
        if s.fadeMouseover then a = s.fadeAlpha
        elseif s.fadeCombat and not Q.InCombat() then a = s.fadeAlpha end
    end
    ns.FadeAlpha(frame, tonumber(a) or 1)
end
IM.UpdateFade = updateFade

local function paintButton(b, i)
    local s = IM.Settings()
    local slot = b.slot
    local tex = equippedIcon(slot)
    local sample = sampleOn()
    b.sampleReady = sample or nil
    if tex then
        b.icon:SetTexture(tex)
        b.icon:SetDesaturated(false)
        b.icon:SetAlpha(1)
        b.dimmed = false
        if not sample then IM.SyncOverlay(b, IM.EquippedID(slot), tex) end
    elseif sample then
        b.icon:SetTexture(SAMPLE_ICONS[(i - 1) % #SAMPLE_ICONS + 1])
        b.icon:SetDesaturated(false)
        b.icon:SetAlpha(1)
        b.dimmed = false
    else
        b.icon:SetTexture(emptyIcon(slot))
        b.icon:SetDesaturated(true)
        b.icon:SetAlpha(0.6)
        b.dimmed = false
    end
    -- queued mark
    local e = IM.Queued(slot)
    if e then
        b.queued.tex:SetTexture(ns.Items.Icon(e.link or e.id))
        b.queued:Show()
    elseif sample and i == 2 then
        b.queued.tex:SetTexture(SAMPLE_ICONS[5])
        b.queued:Show()
    else
        b.queued:Hide()
    end
    -- cooldown (the sample runs a short one on the first icon)
    if sample and i == 1 then
        if not b.cdEnd then local now = GetTime(); IM.SetCooldown(b, now, SAMPLE_CD, 1) end
    else
        IM.SetCooldown(b, invCooldown(slot))
    end
end

paint = function()
    if not frame then return end
    for i, slot in ipairs(order) do
        local b = buttons[slot]
        if b then paintButton(b, i) end
    end
end
IM.Paint = function() paint() end

local function arm(b, on)
    if InCombatLockdown() then return end
    -- open padlock: grabbing the icon moves the bar, it does not use the item
    on = on and not IM.Settings().unlocked
    b:SetAttribute("type1", on and "item" or nil)
    b:SetAttribute("item", on and tostring(b.slot) or nil)
    b.armed = on
end

local onEnter, onLeave
local function newButton(slot)
    local b = IM.NewIcon(frame, "LiebeGruesseItemSlot" .. slot, true)
    b.slot = slot
    -- (the game fires action buttons on key down by default – a button that
    -- only listened to "up" never used the item)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:HookScript("OnEnter", onEnter)
    b:HookScript("OnLeave", onLeave)
    b:HookScript("PostClick", function(self, mouse, down)
        if mouse == "RightButton" and not down then IM.Cancel(self.slot) end
        if mouse == "LeftButton" and down then IM.UsedWhileCooling(self.slot) end
    end)
    -- unlocked (padlock): drag moves the whole bar, snapping to other elements
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() if IM.Settings().unlocked then IM.StartMove() end end)
    b:SetScript("OnDragStop", function() IM.StopMove() end)
    return b
end

layout = function()
    if not frame then return end
    if InCombatLockdown() then pendingLayout = true; return end
    pendingLayout = false
    local s = IM.Settings()
    local sample = sampleOn()
    wipe(order)
    if s.enabled or sample then
        for _, id in ipairs(IM.Profile().slots) do
            if byId[id] and (sample or s.showEmpty or IM.EquippedID(id)) then order[#order + 1] = id end
        end
        if sample and #order == 0 then order[1], order[2] = 13, 14 end
    end
    local used = {}
    local size, gap = s.size, s.gap
    local w, h = size, size
    for i, slot in ipairs(order) do
        local b = buttons[slot]
        if not b then b = newButton(slot); buttons[slot] = b end
        used[slot] = true
        IM.StyleIcon(b, size)
        local x, y, bw, bh = IM.Grid(i - 1, #order, size, gap, s.perRow, s.grow)
        w, h = bw, bh
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        arm(b, s.enabled)
        b:Show()
    end
    for slot, b in pairs(buttons) do
        if not used[slot] then arm(b, false); b:Hide() end
    end
    frame:SetSize(w, h)
    if holder then holder:SetSize(w, h) end
    frame:SetShown(#order > 0)
    paint()
    updateFade()
end
IM.Layout = function() layout() end

function IM.Refresh()
    layout()
    paint()
    ns.Fire("LG_QOL", "itemsView")
end

---------------------------------------------------------------------------
-- Swap menu
---------------------------------------------------------------------------
-- the tooltip of an icon beside the whole group (menu, cooldown bar), on the side
-- with more room, so it never covers the other icons of the group
local function tipBeside(owner, group)
    local l, r, bt, tp = group and group.GetLeft and group:GetLeft(), group and group.GetRight and group:GetRight(),
        group and group.GetBottom and group:GetBottom(), group and group.GetTop and group:GetTop()
    if not (ns.Num(l) and ns.Num(r) and ns.Num(bt) and ns.Num(tp)) then ns.TipOwner(owner, "ANCHOR_RIGHT", true); return end
    ns.TipOwner(owner, "ANCHOR_NONE", true)
    local scale = group:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local v = (bt + tp) / 2 * scale < h / 2 and "BOTTOM" or "TOP"
    GameTooltip:ClearAllPoints()
    if w - r * scale >= l * scale then
        GameTooltip:SetPoint(v .. "LEFT", group, v .. "RIGHT", 4, 0)
    else
        GameTooltip:SetPoint(v .. "RIGHT", group, v .. "LEFT", -4, 0)
    end
end
IM.TipBeside = tipBeside

local function menuButton(i)
    menu.buttons = menu.buttons or {}
    local b = menu.buttons[i]
    if b then return b end
    b = IM.NewIcon(menu, nil, false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.isMenu = true
    b.rank = b.texts:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(b.rank, Theme.Font(true), 10, "OUTLINE")
    b.rank:SetPoint("TOPLEFT", 2, -2)
    b.rank:SetTextColor(1, 0.82, 0.2)
    b:SetScript("OnClick", function(self, mouse) IM.MenuClick(self, mouse) end)
    b:SetScript("OnEnter", function(self)
        hovered = true
        if not IM.Settings().tooltips or not self.item then return end
        tipBeside(self, menu)
        local it = self.item
        -- (the game reports a bad bag call as an error even inside pcall: only real bag places)
        if it.empty then
            GameTooltip:SetText(L.QOL_IT_TAKE_OFF)
        elseif type(it.bag) == "number" and type(it.slot) == "number" then
            pcall(GameTooltip.SetBagItem, GameTooltip, it.bag, it.slot)
        elseif it.link then
            pcall(GameTooltip.SetHyperlink, GameTooltip, it.link)
        end
        GameTooltip:AddLine(menu.trinket and L.QOL_IT_TIP_TRINKET or L.QOL_IT_TIP_MENU, 0.6, 0.6, 0.6, true)
        if self.item.trinket then GameTooltip:AddLine(L.QOL_IT_TIP_PRIO, 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide(); onLeave() end)
    menu.buttons[i] = b
    return b
end

function IM.MenuClick(b, mouse)
    local it = b.item
    if not it or not menu then return end
    if it.empty then
        local slot = menu.slot
        if menu.trinket then slot = (mouse == "RightButton") and 14 or 13 end
        menu:Hide()
        IM.Unequip(slot)
        updateFade()
        return
    end
    if IsAltKeyDown and IsAltKeyDown() and it.trinket then
        IM.TogglePriority(it.id)
        IM.OpenMenu(menu.owner)
        return
    end
    local slot = menu.slot
    if menu.trinket then slot = (mouse == "RightButton") and 14 or 13 end
    menu:Hide()
    IM.Swap(slot, it.id, it.link)
    updateFade()
end

local SIDES = {
    ABOVE = { "BOTTOMLEFT", "TOPLEFT", 0, 1 }, BELOW = { "TOPLEFT", "BOTTOMLEFT", 0, -1 },
    LEFT = { "TOPRIGHT", "TOPLEFT", -1, 0 }, RIGHT = { "TOPLEFT", "TOPRIGHT", 1, 0 },
}
function IM.OpenMenu(owner)
    if not menu or not owner or not owner.slot then return end
    local s = IM.Settings()
    local slot = owner.slot
    local trinket = s.trinketMenu and byId[slot] and byId[slot].trinket or false
    local list = IM.BagItems(slot)
    if #list == 0 and not IM.EquippedID(slot) then menu:Hide(); return 0 end
    menu.owner, menu.slot, menu.trinket = owner, slot, trinket
    -- the first spot takes the item off (when one is on)
    if IM.EquippedID(slot) then table.insert(list, 1, { empty = true, icon = emptyIcon(slot) }) end
    local size, gap, per = s.menuSize, 3, math.max(1, s.menuPerRow)
    -- the lines filled evenly: 5 items with 4 per line make 3 + 2, not 4 + 1
    local lines = math.ceil(#list / per)
    per = math.max(1, math.ceil(#list / lines))
    local up = s.menuPos == "ABOVE"
    -- vertical: columns, the first item next to the bar
    local vertical = (s.menuDir or "VERTICAL") == "VERTICAL"
    local grow = vertical and (up and "UP" or "DOWN") or "RIGHT"
    local PAD = 3
    for i, it in ipairs(list) do
        local b = menuButton(i)
        b.item = it
        IM.StyleIcon(b, size)
        local x, y = IM.Grid(i - 1, #list, size, gap, per, grow)
        b:ClearAllPoints()
        if vertical or not up then b:SetPoint("TOPLEFT", menu, "TOPLEFT", PAD + x, y - PAD)
        else b:SetPoint("BOTTOMLEFT", menu, "BOTTOMLEFT", PAD + x, PAD - y) end
        b.icon:SetTexture(it.icon or 134400)
        b.dimmed = nil
        IM.Dim(b, false)
        -- the edge in the item's quality colour; the empty spot dark with a red cross
        local q = not it.empty and (it.quality or (ns.Items and ns.Items.Info and ns.Items.Info(it.link or it.id) or {}).quality)
        local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        if qc then b.border:SetColorTexture(qc.r, qc.g, qc.b, 1) else b.border:SetColorTexture(0.15, 0.15, 0.15, 1) end
        if it.empty then b.icon:SetDesaturated(true); b.icon:SetVertexColor(0.45, 0.45, 0.45) end
        if not b.cross then
            b.cross = b.texts:CreateTexture(nil, "OVERLAY")
            b.cross:SetTexture(Theme.Icon("x", 12))
            b.cross:SetVertexColor(1, 0.2, 0.2)
            b.cross:SetSize(12, 12)
            b.cross:SetPoint("BOTTOMRIGHT", -1, 1)
        end
        b.cross:SetShown(it.empty == true)
        b.queued:Hide()
        local r = it.trinket and rank(it.id)
        b.rank:SetText(r and tostring(r) or "")
        if it.empty then
            b.cdEnd = nil
            if b.cd.Clear then b.cd:Clear() end
            b.time:SetText("")
        else
            local start, dur = itemCooldown(it.id)
            IM.SetCooldown(b, start, dur, 1)
        end
        b:Show()
    end
    for i = #list + 1, #(menu.buttons or {}) do menu.buttons[i]:Hide(); menu.buttons[i].item = nil end
    local _, _, w, h = IM.Grid(#list - 1, #list, size, gap, per, grow)
    menu:SetSize(w + 2 * PAD, h + 2 * PAD)
    local side = SIDES[s.menuPos] or SIDES.ABOVE
    menu:ClearAllPoints()
    menu:SetPoint(side[1], owner, side[2], side[3] * 4, side[4] * 4)
    menu:Show()
    updateFade()
    return #list
end
function IM.Menu() return menu end

local lockBtn   -- the padlock (built in IM.ShowLock)
local function stillOver()
    if menu and menu:IsShown() and menu:IsMouseOver() then return true end
    if menu and menu.owner and menu.owner:IsMouseOver() then return true end
    for _, b in pairs(buttons) do if b:IsShown() and b:IsMouseOver() then return true end end
    return false
end
function IM.CheckMenu()
    if stillOver() or (lockBtn and lockBtn:IsShown() and lockBtn:IsMouseOver()) then return end
    local ab = IM.AutoButton and IM.AutoButton()
    if ab and ab:IsShown() and ab:IsMouseOver() then return end
    hovered = false
    if menu then menu:Hide() end
    IM.ShowLock(false)
    updateFade()
end

-- the padlock in the corner of the bar: open = drag the bar (snaps to other elements)
local function moveBorder(on)
    if not frame then return end
    -- the shared look (every element with a padlock): sparkles, else running dashes
    local shine = ns.Movers.MoveShine(frame, on)
    frame.edge:SetShown(on and not shine)
end
function IM.StartMove()
    if InCombatLockdown() then return end
    if IM.menuHide then IM.menuHide() elseif menu then menu:Hide() end
    if ns.Movers.StartDrag("qolItems") then moveBorder(true) end
end
function IM.StopMove()
    ns.Movers.StopDrag("qolItems")
    moveBorder(false)
end
local function paintLock()
    if not lockBtn then return end
    local open = IM.Settings().unlocked
    ns.Movers.PaintPadlock(lockBtn, open)
end
function IM.ShowLock(on)
    if not frame then return end
    -- (the border shows only while the bar is being moved)
    if not lockBtn then
        lockBtn = CreateFrame("Button", nil, frame)
        ns.Movers.PadlockLook(lockBtn)
        lockBtn:SetPoint("CENTER", frame, "BOTTOMRIGHT", 0, 0)
        -- above everything around it (other elements must not take its clicks)
        lockBtn:SetFrameStrata("HIGH")
        lockBtn:SetToplevel(true)
        lockBtn:EnableMouse(true)
        lockBtn:RegisterForClicks("LeftButtonUp")
        lockBtn:SetScript("OnClick", function()
            if InCombatLockdown() then ns.Print(L.MOVE_ALT_COMBAT); return end
            local st = IM.Settings()
            st.unlocked = not st.unlocked
            paintLock()
            IM.Layout()
        end)
        lockBtn:SetScript("OnEnter", function(self)
            hovered = true
            UI.Tooltip(self, L.QOL_IT_LOCK, { IM.Settings().unlocked and L.QOL_IT_LOCK_OPEN or L.QOL_IT_LOCK_SHUT })
        end)
        lockBtn:SetScript("OnLeave", function() GameTooltip:Hide(); ns.After(0.2, IM.CheckMenu) end)
    end
    paintLock()
    lockBtn:SetShown(on or IM.Settings().unlocked)
    IM.ShowAutoButton(on)
end

-- the auto-queue switch in the opposite corner (same round look as the
-- padlock): pause the auto queue to swap by hand, without the settings.
-- Only on hover and only when the bar has a trinket slot.
local autoBtn
local function paintAuto()
    if not autoBtn then return end
    local on = IM.Settings().autoQueue and true or false
    autoBtn.icon:SetTexture(Theme.Icon("arrow-left-right", 11))
    local r, g, b = Theme.Color(on and "good" or "bad")
    autoBtn.icon:SetVertexColor(r, g, b, on and 1 or 0.8)
    autoBtn.ring:SetVertexColor(r, g, b, 0.55)
end
function IM.ToggleAuto()
    local s = IM.Settings()
    s.autoQueue = not s.autoQueue
    IM.Update()
    paintAuto()
    ns.Print(s.autoQueue and L.QOL_IT_AUTO_ON or L.QOL_IT_AUTO_OFF)
    ns.Fire("LG_QOL", "itemsAuto")   -- an open settings page follows
end
function IM.ShowAutoButton(on)
    if not frame then return end
    local trinket = buttons[13] and buttons[13]:IsShown() or buttons[14] and buttons[14]:IsShown()
    if not autoBtn then
        if not (on and trinket) then return end
        autoBtn = CreateFrame("Button", nil, frame)
        ns.Movers.PadlockLook(autoBtn)
        autoBtn:SetPoint("CENTER", frame, "BOTTOMLEFT", 0, 0)
        autoBtn:SetFrameStrata("HIGH")
        autoBtn:SetToplevel(true)
        autoBtn:EnableMouse(true)
        autoBtn:RegisterForClicks("LeftButtonUp")
        autoBtn:SetScript("OnClick", function(self)
            IM.ToggleAuto()
            if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
        end)
        autoBtn:SetScript("OnEnter", function(self)
            hovered = true
            UI.Tooltip(self, L.QOL_IT_AUTO_HEAD, { IM.Settings().autoQueue and L.QOL_IT_AUTO_BTN_ON or L.QOL_IT_AUTO_BTN_OFF })
        end)
        autoBtn:SetScript("OnLeave", function() GameTooltip:Hide(); ns.After(0.2, IM.CheckMenu) end)
    end
    paintAuto()
    autoBtn:SetShown(on and trinket and true or false)
end
IM.AutoButton = function() return autoBtn end

onEnter = function(self)
    hovered = true
    IM.ShowLock(true)
    local s = IM.Settings()
    if s.enabled or sampleOn() then IM.OpenMenu(self) end
    updateFade()
    if not s.tooltips then return end
    ns.TipOwner(self, "ANCHOR_RIGHT", true)
    if not (equippedLink(self.slot) and pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", self.slot)) then
        GameTooltip:SetText(IM.SlotName(self.slot))
        GameTooltip:AddLine(L.QOL_IT_EMPTY_SLOT, 0.6, 0.6, 0.6)
    end
    local e = IM.Queued(self.slot)
    if e then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.QOL_IT_TIP_QUEUED:format(tostring(e.link or e.id)), 1, 0.82, 0.2)
        GameTooltip:AddLine(L.QOL_IT_TIP_CANCEL, 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end
onLeave = function()
    GameTooltip:Hide()
    ns.After(0.2, IM.CheckMenu)
end

---------------------------------------------------------------------------
-- Settings tab helpers and its live preview
---------------------------------------------------------------------------
function IM.SlotIcon(slot) return equippedIcon(slot) or emptyIcon(slot) end
function IM.EquippedName(slot)
    local link = equippedLink(slot)
    if not link then return nil end
    local info = ns.Items.Info(link)
    return info and info.name or link:match("%[(.-)%]")
end

-- the icons of a profile with a running sample cooldown, a queued mark and
-- the swap menu at its side. Returns width, height.
function IM.PaintPreview(stage, now, key)
    local s = IM.Settings()
    stage.icons = stage.icons or {}
    local list = {}
    for _, id in ipairs(IM.Profile(key).slots) do if byId[id] then list[#list + 1] = id end end
    if #list == 0 then list = { 13, 14 } end
    local size, gap = s.size, s.gap
    -- only the item buttons (the pick menu is left out: it only opens on hover)
    local _, _, w, h = IM.Grid(#list - 1, #list, size, gap, s.perRow, s.grow)
    local function put(f, x, y) f:ClearAllPoints(); f:SetPoint("TOPLEFT", stage, "TOPLEFT", x, y) end
    for i, slot in ipairs(list) do
        local b = stage.icons[i]
        if not b then b = IM.NewIcon(stage); b:EnableMouse(false); stage.icons[i] = b end
        IM.StyleIcon(b, size)
        put(b, IM.Grid(i - 1, #list, size, gap, s.perRow, s.grow))
        local tex = equippedIcon(slot)
        if tex then b.icon:SetTexture(tex); b.icon:SetDesaturated(false); b.icon:SetAlpha(1)
        elseif s.showEmpty and i > 2 then b.icon:SetTexture(emptyIcon(slot)); b.icon:SetDesaturated(true); b.icon:SetAlpha(0.6)
        else b.icon:SetTexture(SAMPLE_ICONS[(i - 1) % #SAMPLE_ICONS + 1]); b.icon:SetDesaturated(false); b.icon:SetAlpha(1) end
        if i == 1 then
            -- runs for SAMPLE_CD s, then ready for a moment (flash)
            local cycle = SAMPLE_CD + 3
            local start = now - (now % cycle)
            if b.cdStart ~= start then b.cdStart = start; b.cdEnd = nil; IM.SetCooldown(b, start, SAMPLE_CD, 1) end
            IM.TickIcon(b, now)
        else
            IM.SetCooldown(b, 0, 0, 1)
        end
        b.queued.tex:SetTexture(SAMPLE_ICONS[5])
        b.queued:SetShown(i == 2)
        b:Show()
    end
    for i = #list + 1, #stage.icons do stage.icons[i]:Hide() end
    return w, h
end

---------------------------------------------------------------------------
-- Setup, events
---------------------------------------------------------------------------
local autoTicker
local function updateAuto()
    local s = IM.Settings()
    local want = s.enabled and s.autoQueue
    if want and not autoTicker then
        autoTicker = ns.NewTicker("Items.lua: auto-queue", 1, function() ns.Safe(IM.AutoCheck) end)
    elseif not want and autoTicker then
        autoTicker:Cancel()
        autoTicker = nil
    end
end

function IM.AlertText()
    local s = IM.Settings()
    local lines = {}
    if popupText and popupUntil and GetTime() < popupUntil and s.alertCooldown then lines[#lines + 1] = popupText end
    for _, a in ipairs(IM.ALERTS) do
        if s[a.key] then
            local ok, t = pcall(a.check)
            if ok and t then lines[#lines + 1] = t end
        end
    end

    return table.concat(lines, "\n")
end
function IM.PaintAlerts()
    if not frame or not frame.alert then return end
    local s = IM.Settings()
    if not Q.Font(frame.alert, s, "alert", s.alertSize or 14) then frame.alert:SetTextColor(1, 0.82, 0.2) end
    Q.PlaceText(frame.alert, frame, s.alertPos, s.alertX, s.alertY, 2)
    frame.alert:SetText(IM.AlertText())
end
-- a click on an icon whose item is still cooling down: "<item> on cooldown (1:23)"
function IM.UsedWhileCooling(slot)
    if not GetInventoryItemCooldown then return end
    local start, dur = GetInventoryItemCooldown("player", slot)
    if ns.IsSecret(start) or ns.IsSecret(dur) or not start or not dur or dur <= 1.5 or start <= 0 then return end
    local left = start + dur - GetTime()
    if left <= 0.5 then return end
    local name = IM.EquippedName(slot) or IM.SlotName(slot)
    IM.Popup(L.QOL_IT_ON_CD:format(name, IM.FormatLeft(left)), 2.5)
end

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseItems", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:SetSize(80, 36)
    frame.alert = frame:CreateFontString(nil, "OVERLAY")
    frame.alert:SetJustifyH("CENTER")
    -- the bar's edge while the mouse is on it or the padlock is open
    frame.edge = ns.Movers.DashedEdge(frame)
    local alertAcc = 0
    -- time texts and the ready flash: a few times a second while shown
    local acc = 0
    ns.OnUpdate(frame, "Items.lua: cooldowns", function(_, elapsed)
        acc = acc + (elapsed or 0)
        alertAcc = alertAcc + (elapsed or 0)
        if menu and menu:IsShown() and menu.buttons and acc >= 0.1 then
            local t = GetTime()
            for _, mb in ipairs(menu.buttons) do if mb:IsShown() and mb.item and not mb.item.empty then IM.TickIcon(mb, t) end end
        end
        if alertAcc >= 0.5 then alertAcc = 0; IM.PaintAlerts() end
        if acc < 0.1 then return end
        acc = 0
        local now = GetTime()
        local sample = sampleOn()
        for i, slot in ipairs(order) do
            local b = buttons[slot]
            if b then
                IM.TickIcon(b, now)
                -- the sample cooldown starts again
                if sample and i == 1 and not b.cdEnd then IM.SetCooldown(b, now, SAMPLE_CD, 1) end
            end
        end
    end)
    frame:Hide()
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("qolItems", frame) end
    -- the HUD fade-in on show ends at full alpha: back to the faded one after it
    frame:HookScript("OnShow", function() ns.After(0.5, updateFade) end)
    menu = CreateFrame("Frame", "LiebeGruesseItemsMenu", UIParent, "BackdropTemplate")
    menu:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    menu:SetBackdropColor(0, 0, 0, 0.82)
    menu:SetBackdropBorderColor(0.8, 0.62, 0.2, 0.9)
    menu:SetFrameStrata("DIALOG")
    menu:EnableMouse(true)
    menu:SetScript("OnLeave", function() onLeave() end)
    menu:SetScript("OnHide", function() updateFade() end)
    menu:Hide()
end

function IM.Update()
    updateAuto()
    IM.Refresh()
    if IM.PaintCooldownBar then IM.PaintCooldownBar() end
end

ns.On("PLAYER_EQUIPMENT_CHANGED", function()
    if not frame then return end
    IM.Refresh()
    if menu and menu:IsShown() and menu.owner then IM.OpenMenu(menu.owner) end
end)
for _, e in ipairs({ "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_COOLDOWN" }) do
    ns.On(e, function() if frame and frame:IsShown() then ns.Debounce("qol-items-cd", 0.05, paint) end end)
end
ns.On("BAG_UPDATE_DELAYED", function()
    if menu and menu:IsShown() and menu.owner then IM.OpenMenu(menu.owner) end
    runSoon()
end)
ns.On("PLAYER_REGEN_DISABLED", function() updateFade() end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if pendingLayout then IM.Refresh() end
    updateFade()
    IM.RunQueue()
end)
for _, e in ipairs({ "PLAYER_UNGHOST", "PLAYER_ALIVE" }) do ns.On(e, function() IM.RunQueue() end) end
for _, e in ipairs({ "CURSOR_CHANGED", "CURSOR_UPDATE" }) do ns.On(e, runSoon) end
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(2, function() IM.Refresh(); runSoon() end) end)
ns.On("LG_MOVERS", function() IM.Refresh() end)
ns.On("LG_QOL", function(_, key) if key == "items" then IM.Update() end end)

ns.On("LG_READY", function()
    local s = IM.Settings()
    holder = ns.Movers.Anchor("qolItems", L.QOL_IT_MOVER, { "CENTER", "CENTER", 0, -190 }, s.size * 2 + s.gap, s.size, nil,
        { icon = "arrow-left-right", scalable = true, padlock = false,   -- (its own padlock, the same look)
          settings = function() ns.Window.ShowSettings("qol", L.QOL_IT) end,
          preview = function(kit)
              local st = IM.Settings()
              local sz = math.min(kit.h, st.size)
              for i = 0, 1 do kit:Rect(i * (sz + st.gap), 0, sz, sz, "accentDim", 1) end
          end })
    -- dragged with the padlock: stays on the screen
    if holder and holder.SetClampedToScreen then holder:SetClampedToScreen(true) end
    create()
    -- the cooldown bar (its own mover); an error shows once in the chat
    local ok, err = pcall(IM.SetupCooldownBar)
    if not ok then ns.Print("Item manager: cooldown bar – " .. tostring(err)) end
    IM.Update()
end)

---------------------------------------------------------------------------
-- Cooldown bar (optional, off by default): the trinkets of the auto-queue list
-- that sit in the bags and cool down – grey with the time left, no menu.
-- "Also ready ones" shows the ready ones in colour too. Own mover.
---------------------------------------------------------------------------
local cdFrame, cdHolder
local cdIcons = {}
-- the trinkets in the bags: the bar paints several times a second, the bags are
-- only gone through again when something in them or on you changed
local bagTrinkets, bagTrinketsAt
local function cdBags()
    local now = GetTime()
    if not bagTrinkets or now - bagTrinketsAt > 10 then bagTrinkets, bagTrinketsAt = IM.BagItems(13), now end
    return bagTrinkets
end
function IM.BagsChanged() bagTrinkets = nil end
for _, e in ipairs({ "BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    ns.On(e, function() bagTrinkets = nil end)
end
function IM.CooldownIcons() return cdIcons end
-- { id, link, icon, left } of the trinkets in your bags (worn ones never) that
-- cool down – the ones of the auto-queue list first, in its order
function IM.CooldownList()
    local s = IM.Settings()
    local out, seen = {}, {}
    local w13, w14 = IM.EquippedID(13), IM.EquippedID(14)
    local bag = cdBags()
    table.sort(bag, function(a, b)
        local ra, rb = rank(a.id) or 9999, rank(b.id) or 9999
        if ra ~= rb then return ra < rb end
        return (a.id or 0) < (b.id or 0)
    end)
    for _, it in ipairs(bag) do
        local id = it.id
        if id and it.trinket and not seen[id] and id ~= w13 and id ~= w14 then
            seen[id] = true
            -- only a real cooldown: the 30 s lock of a trinket that was just
            -- swapped (in and out again) is no cooldown
            local _, dur = itemCooldown(id)
            local left = (ns.Num(dur) and dur > 30) and IM.ItemLeft(id) or 0
            if left > 0 or s.cdReady then
                out[#out + 1] = { id = id, link = it.link, icon = it.icon or ns.Items.Icon(id), left = left }
            end
        end
    end
    return out
end
local function cdSampleList()
    local out = {}
    for i = 1, 3 do out[i] = { icon = SAMPLE_ICONS[i + 1], left = i == 3 and 0 or (i * 47) } end
    return out
end
local function cdIcon(i)
    local b = cdIcons[i]
    if b then return b end
    b = IM.NewIcon(cdFrame)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)
        if not self.entry or not self.entry.id then return end
        tipBeside(self, cdFrame)
        if not pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.entry.id) then GameTooltip:SetText("#" .. self.entry.id) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cdIcons[i] = b
    return b
end
local paintCD
local cdErr
function IM.PaintCooldownBar()
    if not cdFrame then return end
    local ok, err = pcall(paintCD)
    if not ok and not cdErr then
        cdErr = true
        ns.Print("Item manager: cooldown bar – " .. tostring(err))
    end
end
paintCD = function()
    local s = IM.Settings()
    -- no placeholder in unlock mode while the bar is off
    if ns.Movers.SetDisabled then ns.Movers.SetDisabled("qolItemsCD", not (s.enabled and s.cdBar)) end
    -- unlock mode or "Preview": a sample when nothing cools down (so it can be placed)
    local sample = Q.Sample("itemsCD") or Q.Sample("items") or (ns.Movers and ns.Movers.active == true)
    local list = (s.enabled and s.cdBar) and IM.CooldownList() or {}
    if #list == 0 and sample and s.cdBar then list = cdSampleList() end
    if #list == 0 then cdFrame:Hide(); return end
    -- the soonest one sits in the corner (the mover's spot); a line fills toward
    -- cdGrow (left / right), further lines toward cdRows (up / down)
    table.sort(list, function(a, b) return (a.left or 0) < (b.left or 0) end)
    local size, gap, per = s.cdSize, s.cdGap, math.max(1, tonumber(s.cdPerRow) or 2)
    local step = size + gap
    local left, up = s.cdGrow == "LEFT", s.cdRows ~= "DOWN"
    local corner = (up and "BOTTOM" or "TOP") .. (left and "RIGHT" or "LEFT")
    for i, e in ipairs(list) do
        local b = cdIcon(i)
        IM.StyleIcon(b, size)
        local c, r = (i - 1) % per, math.floor((i - 1) / per)
        b:ClearAllPoints()
        b:SetPoint(corner, cdFrame, corner, (left and -1 or 1) * c * step, (up and 1 or -1) * r * step)
        b.entry = e
        b.icon:SetTexture(e.icon)
        local cooling = (e.left or 0) > 0
        b.icon:SetDesaturated(cooling)
        b.icon:SetAlpha(cooling and (tonumber(s.cdAlpha) or 0.45) or 1)
        b.time:SetText((cooling and s.cdTime) and IM.FormatLeft(e.left) or "")
        b.queued:Hide()
        b:Show()
    end
    for i = #list + 1, #cdIcons do cdIcons[i]:Hide(); cdIcons[i].entry = nil end
    -- the frame (and the mover) is the corner icon; the others reach out from it
    cdFrame:SetSize(size, size)
    if cdHolder then cdHolder:SetSize(size, size) end
    cdFrame:Show()
end
local function createCooldownBar()
    cdFrame = CreateFrame("Frame", "LiebeGruesseItemsCD", UIParent)
    cdFrame:SetFrameStrata("MEDIUM")
    cdFrame:SetSize(60, 30)
    cdFrame:Hide()
    local acc = 0
    -- the times: a few times a second; the list itself once a second
    ns.OnUpdate(cdFrame, "Items.lua: cooldown bar", function(_, elapsed)
        acc = acc + (elapsed or 0)
        if acc < 0.25 then return end
        acc = 0
        IM.PaintCooldownBar()
    end)
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("qolItemsCD", cdFrame) end
end
local function cdWanted()
    local s = IM.Settings()
    return s.enabled and s.cdBar
end
-- (the bar paints itself while shown; out of sight it is looked at when bags and cooldowns change)
for _, e in ipairs({ "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "SPELL_UPDATE_COOLDOWN" }) do
    ns.On(e, function() if cdFrame and (cdWanted() or cdFrame:IsShown()) then ns.Debounce("qol-items-cdbar", 0.1, IM.PaintCooldownBar) end end)
end
ns.On("LG_MOVERS", function() if cdFrame then IM.PaintCooldownBar() end end)
function IM.SetupCooldownBar()
    if cdFrame then return end
    local s = IM.Settings()
    -- first time: hung on the right of the item manager bar (where you look anyway);
    -- dragged away it keeps its own place
    if not s.cdPlaced2 then
        s.cdPlaced2 = true
        local M = ns.Movers
        local l = M.Links and M.Links()["qolItemsCD"]
        local old = l and l.to == "a:qolItems" and l.side == "RIGHT" and l.x == 6 and l.y == 0
        if M.Links and not (M.HasPosition and M.HasPosition("qolItemsCD")) and (not l or old) then
            -- the corner icon left of the item bar's first icon, one line lower
            M.Links()["qolItemsCD"] = { to = "a:qolItems", side = "BOTTOM", x = -(s.cdSize + 6), y = -10 }
        end
    end
    cdHolder = ns.Movers.Anchor("qolItemsCD", L.QOL_IT_CDBAR_MOVER, { "CENTER", "CENTER", 0, -240 }, s.cdSize * 3 + s.cdGap * 2, s.cdSize, nil,
        { icon = "timer", scalable = true,
          settings = function() ns.Window.ShowSettings("qol", L.QOL_IT) end,
          preview = function(kit)
              local st = IM.Settings()
              local sz = math.min(kit.h, st.cdSize)
              for i = 0, 2 do kit:Rect(i * (sz + st.cdGap), 0, sz, sz, i == 2 and "accentDim" or "muted", 1) end
          end })
    createCooldownBar()
    IM.PaintCooldownBar()
end

-- /lg test items: what the item manager knows about the equipped items and the
-- player's buffs (for when the time of a running effect does not show)
function IM.Report()
    local now = GetTime()
    for _, slot in ipairs({ 13, 14 }) do
        local id = IM.EquippedID(slot)
        local getSpell = GetItemSpell or (C_Item and C_Item.GetItemSpell)
        local sn, sid
        if id and getSpell then local ok, a, b = pcall(getSpell, id); if ok then sn, sid = a, b end end
        local l = id and IM.Shared().learned[id]
        ns.Print(("slot %d: item %s, item spell %s (%s), learned %s, effect left %s"):format(slot, tostring(id), tostring(sn),
            tostring(sid), l and (tostring(l.name) .. " " .. tostring(l.id)) or "-", tostring(IM.EffectLeft(slot, now))))
    end
    do
        local s = IM.Settings()
        local parts = {}
        for _, e in ipairs(IM.CooldownList()) do parts[#parts + 1] = ("%s %.0fs"):format(tostring(e.id), e.left or 0) end
        local l, tp = cdFrame and cdFrame:GetLeft(), cdFrame and cdFrame:GetTop()
        ns.Print(("cooldown bar: on %s, list %s, frame %s at %s/%s"):format(tostring(s.cdBar),
            #parts > 0 and table.concat(parts, ", ") or "empty", tostring(cdFrame and cdFrame:IsShown()), tostring(l and math.floor(l)), tostring(tp and math.floor(tp))))
    end
    local CU = C_UnitAuras
    ns.Print(("buff API: C_UnitAuras.GetAuraDataByIndex %s, GetPlayerAuraBySpellID %s, UnitBuff %s"):format(
        tostring(CU and CU.GetAuraDataByIndex ~= nil), tostring(CU and CU.GetPlayerAuraBySpellID ~= nil), tostring(UnitBuff ~= nil)))
    if CU and CU.GetAuraDataByIndex then
        for i = 1, 12 do
            local ok, a = pcall(CU.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or type(a) ~= "table" then break end
            local function v(x) return ns.IsSecret(x) and "secret" or tostring(x) end
            local left = (not ns.IsSecret(a.expirationTime) and ns.Num(a.expirationTime) and a.expirationTime > 0) and ("%.0f s"):format(a.expirationTime - now) or v(a.expirationTime)
            ns.Print(("  buff %d: %s (%s), duration %s, left %s"):format(i, v(a.name), v(a.spellId), v(a.duration), left))
        end
    end
end

-- Appearance › Glows
ns.Glows.RegisterSite({
    id = "items", card = "qol", cardTitle = L.PAGE_QOL, order = 20,
    label = L.QOL_IT_GLOW, sub = L.QOL_TAB_IT, page = "qol", tab = "items",
    get = function() return IM.GlowGet() end,
    set = function(field, v) IM.GlowSet(field, v) end,
})
