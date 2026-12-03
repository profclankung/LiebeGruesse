-- Auto need: items on the list are rolled "Need" as soon as the roll starts,
-- and the "binds when picked up" question is answered by itself (only for
-- these rolls). Items: link (shift-click into the box), item ID or name.
local _, ns = ...
local L, Items = ns.L, ns.Items
local Q = ns.QoLKit
local Need = {}
ns.QoLNeed = Need

local NEED = 1
local DEFAULTS = { enabled = false, confirm = true, announce = true, items = {} }
function Need.Settings() return Q.Settings("need", DEFAULTS) end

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
    return it ~= nil, link or name
end

ns.On("START_LOOT_ROLL", function(_, rollID)
    if ns.IsSecret(rollID) or not rollID then return end
    local s = Need.Settings()
    if not s.enabled or #s.items == 0 then return end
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
