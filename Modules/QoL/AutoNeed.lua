-- Auto need: items on the list are rolled "Need" as soon as the roll starts,
-- and the "binds when picked up" question is answered by itself (only for
-- these rolls). Items: link (shift-click into the box), item ID or name.
-- Besides the own list: groups of known items (scourgestones, ZG coins, …),
-- each one switched on or off as a whole; only the scourgestones start on.
local _, ns = ...
local L, Items = ns.L, ns.Items
local Q = ns.QoLKit
local Need = {}
ns.QoLNeed = Need

local NEED = 1
local DEFAULTS = { enabled = false, confirm = true, announce = true, items = {}, groups = { scourgestones = true } }

-- the items everybody rolls Need on (checked with Wowhead's classic data, 2026-12-05):
-- scourgestones, Zul'Gurub coins and bijous, Ahn'Qiraj scarabs and idols
Need.PRESETS = {
    { key = "scourgestones", ids = {
        { 12840, "Minion's Scourgestone" }, { 12841, "Invader's Scourgestone" }, { 12843, "Corruptor's Scourgestone" } } },
    { key = "zgCoins", ids = {
        { 19698, "Zulian Coin" }, { 19699, "Razzashi Coin" }, { 19700, "Hakkari Coin" }, { 19701, "Gurubashi Coin" },
        { 19702, "Vilebranch Coin" }, { 19703, "Witherbark Coin" }, { 19704, "Sandfury Coin" }, { 19705, "Skullsplitter Coin" },
        { 19706, "Bloodscalp Coin" } } },
    { key = "zgBijous", ids = {
        { 19707, "Red Hakkari Bijou" }, { 19708, "Blue Hakkari Bijou" }, { 19709, "Yellow Hakkari Bijou" },
        { 19710, "Orange Hakkari Bijou" }, { 19711, "Green Hakkari Bijou" }, { 19712, "Purple Hakkari Bijou" },
        { 19713, "Bronze Hakkari Bijou" }, { 19714, "Silver Hakkari Bijou" }, { 19715, "Gold Hakkari Bijou" } } },
    { key = "aqScarabs", ids = {
        { 20858, "Stone Scarab" }, { 20859, "Gold Scarab" }, { 20860, "Silver Scarab" }, { 20861, "Bronze Scarab" },
        { 20862, "Crystal Scarab" }, { 20863, "Clay Scarab" }, { 20864, "Bone Scarab" }, { 20865, "Ivory Scarab" } } },
    { key = "aqIdols", ids = {
        { 20866, "Azure Idol" }, { 20867, "Onyx Idol" }, { 20868, "Lambent Idol" }, { 20869, "Amber Idol" },
        { 20870, "Jasper Idol" }, { 20871, "Obsidian Idol" }, { 20872, "Vermillion Idol" }, { 20873, "Alabaster Idol" },
        { 20874, "Idol of the Sun" }, { 20875, "Idol of Night" }, { 20876, "Idol of Death" }, { 20877, "Idol of the Sage" },
        { 20878, "Idol of Rebirth" }, { 20879, "Idol of Life" }, { 20881, "Idol of Strife" }, { 20882, "Idol of War" } } },
}

local byKey, groupOf = {}, {}   -- [group key] = preset, [item id] = group key
for _, p in ipairs(Need.PRESETS) do
    byKey[p.key] = p
    for _, e in ipairs(p.ids) do groupOf[e[1]] = p.key end
end

function Need.Settings()
    local s = Q.Settings("need", DEFAULTS)
    if type(s.groups) ~= "table" then s.groups = { scourgestones = true } end
    -- 1.x: the ZG and AQ items were put on the own list for everyone; they are
    -- groups now (off unless switched on) – off the list with them
    if s.presetsAdded and not s.presetsGrouped then
        for i = #s.items, 1, -1 do
            local id = s.items[i].id
            if id and groupOf[id] then table.remove(s.items, i) end
        end
    end
    s.presetsAdded, s.presetsGrouped = nil, true
    return s
end

function Need.GroupOn(key) return Need.Settings().groups[key] == true end
function Need.SetGroup(key, on)
    if not byKey[key] then return end
    Need.Settings().groups[key] = on and true or false
    ns.Fire("LG_QOL", "need")
end
-- the item names of a group (tooltip)
function Need.GroupItems(key)
    local out = {}
    for _, e in ipairs(byKey[key] and byKey[key].ids or {}) do
        out[#out + 1] = Items.Link(e[1], e[2])
    end
    return out
end

local plain = Q.Plain
local ours = {}   -- rollID -> true for the rolls we made

-- "item:123", a link, "123" or a name -> id, name
local function parse(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local s = Items.String(text)
    local id = (s and Items.ID(s)) or tonumber(text:match("^#?(%d+)$"))
    local name = text:match("|h%[(.-)%]|h")
    if id then
        local info = Items.Info(id)
        return id, (info and info.name) or name
    end
    local info = Items.Info(text)
    if info and info.link then
        local lid = Items.ID(Items.String(info.link))
        return lid, info.name
    end
    return nil, text
end

function Need.Find(id, name)
    for i, it in ipairs(Need.Settings().items) do
        if id and it.id == id then return i, it end
        if name and it.name and it.name:lower() == name:lower() and (not it.id or not id) then return i, it end
    end
end

function Need.Add(text)
    local id, name = parse(text)
    if not id and not name then return nil, "unknown" end
    if Need.Find(id, name) then return nil, "exists" end
    table.insert(Need.Settings().items, { id = id, name = name })
    ns.Fire("LG_QOL", "need")
    return id or name
end

function Need.Remove(i)
    table.remove(Need.Settings().items, i)
    ns.Fire("LG_QOL", "need")
end

-- names of items added by ID become known once the client loaded them
function Need.Label(it)
    if it.id then
        local info = Items.Info(it.id)
        if info and info.name and not it.name then it.name = info.name end
        return Items.Link(it.id, it.name)
    end
    return it.name or "?"
end

function Need.Listed(rollID)
    local link = plain(ns.Call(GetLootRollItemLink, rollID))
    local id = link and Items.ID(Items.String(link))
    local _, name = ns.Call(GetLootRollItemInfo, rollID)
    name = plain(name)
    local _, it = Need.Find(id, type(name) == "string" and name or nil)
    local group = id and groupOf[id]
    return it ~= nil or (group ~= nil and Need.GroupOn(group)), link or name
end

ns.On("START_LOOT_ROLL", function(_, rollID)
    if ns.IsSecret(rollID) or not rollID then return end
    local s = Need.Settings()
    if not s.enabled then return end
    local listed, what = Need.Listed(rollID)
    if not listed then return end
    local _, _, _, _, _, canNeed = ns.Call(GetLootRollItemInfo, rollID)
    if canNeed == false then
        if s.announce then ns.Print(L.QOL_NEED_CANT:format(tostring(what))) end
        return
    end
    ours[rollID] = true
    ns.After(300, function() ours[rollID] = nil end)
    ns.Call(RollOnLoot, rollID, NEED)
    if s.announce then ns.Print(L.QOL_NEED_ROLLED:format(tostring(what))) end
end)

-- "binds when picked up – roll anyway?": yes, for our rolls only
ns.On("CONFIRM_LOOT_ROLL", function(_, rollID, rollType)
    if ns.IsSecret(rollID) or not ours[rollID] then return end
    if not Need.Settings().confirm then return end
    ns.Call(ConfirmLootRoll, rollID, rollType or NEED)
    if StaticPopup_Hide then StaticPopup_Hide("CONFIRM_LOOT_ROLL") end
end)
