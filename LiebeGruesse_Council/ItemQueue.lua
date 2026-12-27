-- Loot Council item queue: which items go into the next session.
-- Ways to add items (no chat command needed):
--   * "Add all": every tradeable loot in your bags (trade timer, like "/rc add all")
--     plus recently looted epics; BoE items optionally
--   * the loot window button / automatic queueing when you loot as loot master
--   * modifier-click (default Ctrl, configurable) an item in your bags or a chat
--     link – only as master looter; Alt stays free for other loot tools
--   * drag an item onto the council window
local _, ns = ...
local L, Items, Names, Council = ns.L, ns.Items, ns.Names, ns.Council
local Queue = {}
ns.CouncilQueue = Queue

local function opts()
    local s = ns.Database.Settings()
    s.lcItems = s.lcItems or {}
    local o = s.lcItems
    -- click modifier: "ctrl" (default), "alt", "ctrlalt" or "off". The old
    -- on/off "altClick" switch only survives as "off"; Alt is left to other tools.
    if o.clickMod == nil then o.clickMod = (o.altClick == false) and "off" or "ctrl" end
    o.altClick = nil
    -- 1.5.8: your own loot goes into the queue by itself (on once for everybody)
    if not o.autoAdd158 then o.autoAdd158 = true; o.autoAdd = true end
    if o.boe == nil then o.boe = false end
    return o
end
Queue.Options = opts

local function changed() ns.Fire("LG_COUNCIL") end

---------------------------------------------------------------------------
-- Queue
---------------------------------------------------------------------------
function Queue.Add(item, quiet)
    local s = Items.String(item) or (type(item) == "string" and item:match("^item:") and item)
    if not s then return false end
    table.insert(Council.pending, s)
    if not quiet then
        ns.Print(L.LC_QUEUED:format(Items.Link(s) or s, #Council.pending))
        changed()
    end
    return true
end

function Queue.Remove(index)
    if Council.pending[index] then table.remove(Council.pending, index); changed() end
end

function Queue.Clear()
    wipe(Council.pending)
    changed()
end

---------------------------------------------------------------------------
-- Bag scan: tradeable loot (trade timer line in the tooltip)
---------------------------------------------------------------------------
local function escape(text) return (text:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")) end

local tradePattern
local function getTradePattern()
    if tradePattern ~= nil then return tradePattern end
    local t = BIND_TRADE_TIME_REMAINING
    tradePattern = false
    if type(t) == "string" then
        local a, b = t:match("^(.-)%%%d?%$?s(.*)$")
        if a then tradePattern = "^" .. escape(a) .. "(.+)" .. escape(b) end
    end
    return tradePattern
end

-- Two ways to read a bag item's tooltip. The rendered tooltip (hidden
-- GameTooltip + SetBagItem) shows the same text as the bag tooltip; the
-- C_TooltipInfo data can carry an older trade time, so it is only the fallback.
local scanTip
local function renderedLines(bag, slot)
    local lines = {}
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "LiebeGruesseScanTip", nil, "GameTooltipTemplate")
    end
    scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    if not pcall(scanTip.SetBagItem, scanTip, bag, slot) then return lines end
    for i = 1, (scanTip:NumLines() or 0) do
        local fs = _G["LiebeGruesseScanTipTextLeft" .. i]
        local text = fs and fs:GetText()
        if type(text) == "string" and not ns.IsSecret(text) then lines[#lines + 1] = text end
    end
    scanTip:Hide()
    return lines
end

local function dataLines(bag, slot)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local data = ns.Call(C_TooltipInfo.GetBagItem, bag, slot)
        if type(data) == "table" and type(data.lines) == "table" then
            for _, line in ipairs(data.lines) do
                if type(line) == "table" and type(line.leftText) == "string" then lines[#lines + 1] = line.leftText end
            end
        end
    end
    return lines
end

local function containerAPI()
    local C = C_Container
    return (C and C.GetContainerNumSlots) or GetContainerNumSlots, (C and C.GetContainerItemLink) or GetContainerItemLink
end

local function readLines(bag, slot)
    local lines = renderedLines(bag, slot)
    if #lines > 0 then return lines end
    return dataLines(bag, slot)
end

-- Rendering a tooltip per bag slot is costly: a full bag scan could stop with
-- "script ran too long". Only a bound item can carry a trade time, and an item
-- without one never gets it later – such slots are remembered per item link
-- and not read again. Items with a trade time are read every time (the time
-- left changes).
local lineCache = {}   -- ["bag:slot"] = { link, lines }
local function isBound(bag, slot)
    if not (ItemLocation and ItemLocation.CreateFromBagAndSlot and C_Item and C_Item.IsBound) then return nil end
    local ok, loc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if not ok or not loc then return nil end
    local bound = ns.Call(C_Item.IsBound, loc)
    if type(bound) ~= "boolean" then return nil end
    return bound
end
local function tooltipLines(bag, slot)
    local _, itemLink = containerAPI()
    local link = itemLink and ns.Call(itemLink, bag, slot)
    local key = bag .. ":" .. slot
    local cached = lineCache[key]
    if link and cached and cached.link == link then return cached.lines end
    if not link then lineCache[key] = nil; return readLines(bag, slot) end
    local lines
    if isBound(bag, slot) == false then
        lines = {}   -- not bound: no trade time, no "Soulbound" line
    else
        lines = readLines(bag, slot)
    end
    local pattern = getTradePattern()
    local trade = false
    if pattern then
        for _, text in ipairs(lines) do if text:match(pattern) then trade = true; break end end
    end
    -- an empty read (item data not loaded yet) is tried again next time
    local keep = not trade and (#lines > 0 or isBound(bag, slot) == false)
    lineCache[key] = keep and { link = link, lines = lines } or nil
    return lines
end
Queue.RenderedLines, Queue.DataLines = renderedLines, dataLines

Queue.TooltipLines = tooltipLines
Queue.TradePattern = getTradePattern

-- Copies in the bags that already had their turn: open in the running session, or given to
-- somebody and not handed over yet (6 h). "Award later" is not a turn: it comes up again.
-- { [loot key] = { open = n, given = n, last = time of the newest award } }
local GIVEN_WINDOW = 6 * 3600
local function handled()
    local out = {}
    local function of(s)
        local key = Council.LootKey(s)
        out[key] = out[key] or { open = 0, given = 0, last = 0 }
        return out[key]
    end
    local s = Council.session
    if s and not s.ended and not s.test and Council.AmML(s) then
        for _, it in ipairs(s.items) do
            if not it.awarded then local h = of(it.s); h.open = h.open + 1 end
        end
    end
    local hist, now, me = ns.Database.Guild().lootHistory, ns.Now(), Names.Me()
    local gone = Council.softDeleted or {}
    for i = #hist, 1, -1 do
        local r = hist[i]
        if (r.t or 0) < now - GIVEN_WINDOW then break end
        if type(r.i) == "string" and not r.tr and not r.test and not gone[r.id] and Names.Same(r.by or "", me)
            and r.rk ~= "reason:" .. L.LC_AWARD_LATER then
            local h = of(r.i)
            h.given, h.last = h.given + 1, math.max(h.last, r.t or 0)
        end
    end
    return out
end

-- { { s = itemString, link, bag, slot, why = "trade"|"recent"|"boe", left = seconds or nil,
--     queued = true: not added by "Add all"; done = "open"|"given": why (else it is in the queue) } }
Queue.ContainerAPI = function() return containerAPI() end

function Queue.BagItems()
    local numSlots, itemLink = containerAPI()
    if not numSlots or not itemLink then return {} end
    local o = opts()
    local minQuality = Council.Config().quality or 4
    local pattern = getTradePattern()
    local recent = {}
    for _, r in ipairs(Council.recent or {}) do
        if ns.Now() - r.t < 7200 then recent[r.s] = math.max(recent[r.s] or 0, r.t) end
    end
    local found, copies = {}, {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (ns.Call(numSlots, bag) or 0) do
            local link = ns.Call(itemLink, bag, slot)
            local s = Items.String(link)
            local info = s and Items.Info(s)
            if info and (info.quality or 0) >= minQuality and not Council.IsIgnored(s, info) then
                local why, left
                for _, text in ipairs(tooltipLines(bag, slot)) do
                    if pattern and text:match(pattern) then why = "trade"; break end
                    if text == ITEM_SOULBOUND then why = why or "bound" end
                end
                if why ~= "trade" and why ~= "bound" and recent[s] then why = "recent" end
                if not why and o.boe then
                    local bind = select(14, ns.Call((C_Item and C_Item.GetItemInfo) or GetItemInfo, s))
                    if bind == 2 then why = "boe" end
                end
                if why == "trade" or why == "recent" or why == "boe" then
                    if recent[s] then left = 7200 - (ns.Now() - recent[s]) end
                    local key = Council.LootKey(s)
                    copies[key] = (copies[key] or 0) + 1
                    found[#found + 1] = { s = s, link = info.link or link, bag = bag, slot = slot, why = why, left = left,
                        key = key, nth = copies[key] }
                end
            end
        end
    end
    -- which copies are in the queue, in the session or given away already
    local waiting, had = {}, #found > 0 and handled() or {}
    for _, s in ipairs(Council.pending) do local key = Council.LootKey(s); waiting[key] = (waiting[key] or 0) + 1 end
    for _, f in ipairs(found) do
        local h = had[f.key]
        local inQueue = waiting[f.key] or 0
        local known = inQueue + (h and h.open + h.given or 0)
        if h and h.given > 0 then
            -- looted after the last award: another drop, whatever is still to be handed over
            local newer = 0
            for _, r in ipairs(Council.recent or {}) do
                if r.t > h.last and Council.LootKey(r.s) == f.key then newer = newer + 1 end
            end
            known = math.min(known, copies[f.key] - math.max(0, newer - inQueue - h.open))
        end
        f.queued = f.nth <= known
        if f.queued and f.nth > inQueue then f.done = h and f.nth <= inQueue + h.open and "open" or "given" end
    end
    return found
end

-- Adds every tradeable item from the bags that is not queued yet
function Queue.AddAll()
    local added = 0
    for _, item in ipairs(Queue.BagItems()) do
        if not item.queued then
            table.insert(Council.pending, item.s)
            added = added + 1
        end
    end
    ns.Print(L.LC_ADDED_ALL:format(added, #Council.pending))
    changed()
    return added
end
Council.AddRecent = Queue.AddAll

---------------------------------------------------------------------------
-- Drag & drop and modifier-click
---------------------------------------------------------------------------
function Queue.DropCursor()
    local kind, _, link = ns.Call(GetCursorInfo)
    if kind ~= "item" or type(link) ~= "string" then return false end
    ClearCursor()
    Queue.Add(link)
    if ns.CouncilWindow then ns.CouncilWindow.ShowQueue() end
    return true
end

-- only the real master looter queues by click (and gets the window for it)
local function mayQueue()
    return Council.IsMasterLooter()
end
Queue.MayQueue = mayQueue

Queue.MODS = { "ctrl", "alt", "ctrlalt", "off" }
local function modDown(mod)
    local ctrl, alt = IsControlKeyDown(), IsAltKeyDown()
    if IsShiftKeyDown() then return false end   -- Shift = chat link
    if mod == "ctrl" then return ctrl and not alt end
    if mod == "alt" then return alt and not ctrl end
    if mod == "ctrlalt" then return ctrl and alt end
    return false
end
Queue.ModDown = modDown

-- Ctrl-click also opens the dressing room (DRESSUP). When that click queued the
-- item, a dressing room opened by the same click is closed again.
local dressShown = {}
local function hookDressUp()
    for _, name in ipairs({ "DressUpFrame", "SideDressUpFrame" }) do
        local f = _G[name]
        if f and f.HookScript then f:HookScript("OnShow", function() dressShown[name] = GetTime() end) end
    end
end
local function closeDressUp()
    local now = GetTime()
    for name, t in pairs(dressShown) do
        local f = _G[name]
        if t == now and f and f:IsShown() then
            if HideUIPanel then HideUIPanel(f) else f:Hide() end
        end
    end
end

ns.On("LG_READY", function()
    if not hooksecurefunc or not HandleModifiedItemClick then return end
    hookDressUp()
    hooksecurefunc("HandleModifiedItemClick", function(link)
        if ns.IsSecret(link) or type(link) ~= "string" then return end
        local mod = opts().clickMod
        if mod == "off" or not modDown(mod) then return end
        local button = GetMouseButtonClicked and GetMouseButtonClicked()
        if button and button ~= "LeftButton" then return end
        if not link:find("|Hitem:") or not mayQueue() then return end
        if ns.Database.Settings().modules.council == false then return end
        Queue.Add(link)
        if mod ~= "alt" then closeDressUp() end
        if ns.CouncilWindow then ns.CouncilWindow.ShowQueue() end
    end)
end)

---------------------------------------------------------------------------
-- Automatic queueing of own loot as loot master
---------------------------------------------------------------------------
-- "… receives loot: ": the fixed text between the name and the item
local function othersLoot(text)
    local mid = type(LOOT_ITEM) == "string" and LOOT_ITEM:match("^%%%d?%$?s(.-)%%%d?%$?s")
    return mid and #mid > 3 and text:find(mid, 1, true) ~= nil
end
ns.On("CHAT_MSG_LOOT", function(_, text)
    if ns.IsSecret(text) or type(text) ~= "string" then return end
    if not IsInRaid() or not Council.IsMasterLooter() or ns.FromMail() then return end
    local link = text:match("|H(item:[^|]+)|h")
    local self = LOOT_ITEM_SELF and LOOT_ITEM_SELF:match("^(.-)%%s")
    if not link or not self then return end
    local mine = text:find(self, 1, true)
    if not mine and not othersLoot(text) then return end
    -- already in the queue from its corpse: this is the same item, not a second one
    if Council.TakeExpected(link) or not mine or not opts().autoAdd then return end
    local info = Items.Info(link)
    if info and (info.quality or 0) >= (Council.Config().quality or 4) and not Council.IsIgnored(link, info) then
        Queue.Add(link)
    end
end)
