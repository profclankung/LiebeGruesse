-- Loot council hand-over: which awards of the loot master still have to be
-- traded, a small popup next to the trade window ("Add to trade" per item)
-- and optionally putting the won items into the trade by themselves.
-- Only official API: pick the item up from its bag slot (checked right
-- before) and drop it on a free trade slot; never in combat, never more than
-- six items, the cursor is cleared whenever something does not fit.
local _, ns = ...
local UI, Theme, L, Items, Names, Comm, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Comm, ns.Council

local H = {}
ns.CouncilTrade = H

local WINDOW = 6 * 3600     -- awards older than this cannot be tradeable any more
local MAX_ITEMS = 6

function H.Options()
    local st = ns.Database.Settings()
    st.lcTrade = st.lcTrade or {}
    local o = st.lcTrade
    if o.autoAdd == nil then o.autoAdd = true end
    if o.popup == nil then o.popup = true end
    return o
end

---------------------------------------------------------------------------
-- Records: the guild's loot history plus in-memory test records
---------------------------------------------------------------------------
H.testRecords = {}
function Council.AllRecords()
    local out = {}
    local gone = Council.softDeleted or {}
    for _, r in ipairs(ns.Database.Guild().lootHistory) do if not gone[r.id] then out[#out + 1] = r end end
    for _, r in ipairs(Council.testHistory or {}) do if not gone[r.id] then out[#out + 1] = r end end
    for _, r in ipairs(H.testRecords) do if not gone[r.id] then out[#out + 1] = r end end
    return out
end

function H.IsTraded(r) return r ~= nil and r.tr ~= nil end

-- an award that goes over the table: not to the loot master himself (award later, kept)
local function handedOver(r) return type(r.to) == "string" and not Names.Same(r.to, r.by or "") end

-- my awards that still wait for the trade (oldest first); partner = only for that player
function H.Due(partner)
    local me, now, out = Names.Me(), ns.Now(), {}
    local function take(r)
        if type(r) == "table" and not r.tr and Names.Same(r.by or "", me) and handedOver(r) and (r.t or 0) > now - WINDOW
            and (not partner or Names.Same(r.to, partner)) then out[#out + 1] = r end
    end
    local hist = ns.Database.Guild().lootHistory
    for i = #hist, 1, -1 do
        local r = hist[i]
        if (r.t or 0) < now - WINDOW then break end
        if not r.test then take(r) end
    end
    for _, r in ipairs(H.testRecords) do take(r) end
    table.sort(out, function(a, b) return (a.t or 0) < (b.t or 0) end)
    return out
end

-- the trade timers read the bags also while their display is off when something waits
function H.WantsBags()
    if H.test then return true end
    local hist, now = ns.Database.Guild().lootHistory, ns.Now()
    local me = Names.Me()
    for i = #hist, 1, -1 do
        local r = hist[i]
        if (r.t or 0) < now - WINDOW then return false end
        if not r.tr and not r.test and Names.Same(r.by or "", me) and handedOver(r) then return true end
    end
    return false
end

-- tradeable bag items: the trade timers' last reading, or a fresh one
function H.Holdings(fresh)
    local TT = ns.TradeTimers
    if not TT then return {} end
    if fresh or not TT.allAt then
        local q = math.min(TT.Settings().minQuality or 2, Council.Config().quality or 4)
        TT.all, TT.allAt = TT.ReadBags(q), GetTime()
    end
    return TT.all or {}
end

-- Pairs the due records with bag items: the same item string first, then the
-- same item ID; every bag item belongs to one record at most.
function H.Match(records, holdings)
    local byRecord, used = {}, {}
    for pass = 1, 2 do
        for _, r in ipairs(records) do
            if not byRecord[r.id] then
                local id = Items.ID(r.i)
                for hi, h in ipairs(holdings) do
                    if not used[hi] and (pass == 1 and h.s == r.i or pass == 2 and (h.id or Items.ID(h.s)) == id) then
                        used[hi] = true
                        byRecord[r.id] = h
                        break
                    end
                end
            end
        end
    end
    return byRecord
end

-- records due (all players, so one bag item never counts twice) and where they are
function H.Plan(fresh)
    local due = H.Due()
    return due, H.Match(due, H.Holdings(fresh))
end

-- "3:09 h left" / "22 min left"
function H.LeftText(sec)
    if not sec then return nil end
    sec = math.max(0, sec)
    if sec >= 3600 then return L.LCT_LEFT_H:format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
    return L.LCT_LEFT_M:format(math.max(1, math.ceil(sec / 60)))
end

---------------------------------------------------------------------------
-- Traded marks (shared with the guild: LMT, only from the loot master of the record)
---------------------------------------------------------------------------
local function redraw()
    ns.Fire("LG_COUNCIL")
    ns.Debounce("lc-history-redraw", 0.3, function() ns.Window.Refresh("council") end)
end

function H.SetTraded(records, on)
    local ids, now = {}, ns.Now()
    for _, r in ipairs(records or {}) do
        if type(r) == "table" and ((on and not r.tr) or (not on and r.tr)) then
            r.tr = on and now or nil
            if not r.testOnly and not r.test and Names.Same(r.by or "", Names.Me()) then ids[#ids + 1] = r.id end
        end
    end
    if #ids > 0 and IsInGuild() then
        for i = 1, #ids, 20 do
            local part = {}
            for j = i, math.min(i + 19, #ids) do part[#part + 1] = ids[j] end
            Comm.Send("LMT", { ids = part, on = on and true or nil }, "GUILD", { priority = "normal" })
        end
    end
    redraw()
end

Comm.Register("LMT", function(data, sender, channel)
    if channel ~= "GUILD" or type(data.ids) ~= "table" or not ns.Guild.IsMember(sender) then return end
    local want = {}
    for i, id in ipairs(data.ids) do
        if i > 40 then break end
        if type(id) == "string" and #id <= 120 then want[id] = true end
    end
    local changedAny = false
    for _, r in ipairs(ns.Database.Guild().lootHistory) do
        if want[r.id] and Names.Same(r.by or "", sender) then
            if data.on and not r.tr then r.tr = ns.Now(); changedAny = true
            elseif not data.on and r.tr then r.tr = nil; changedAny = true end
        end
    end
    if changedAny then redraw() end
end)

---------------------------------------------------------------------------
-- Trade window: state, adding items, completion
---------------------------------------------------------------------------
H.trade = nil      -- { partner, slots = { [i] = itemID }, before = { [itemID] = count } }

local function inCombat()
    return InCombatLockdown() or ns.Call(UnitAffectingCombat, "player") == true
end

local function itemCount(id)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = fn and ns.Call(fn, id)
    return ns.Num(n) and n or 0
end

local function slotState(bag, slot)
    local C = C_Container
    if C and C.GetContainerItemInfo then
        local info = ns.Call(C.GetContainerItemInfo, bag, slot)
        if type(info) == "table" then return info.hyperlink, info.isLocked == true, info.itemID end
        return nil
    end
    if GetContainerItemInfo then
        local _, _, locked, _, _, _, link, _, _, id = ns.Call(GetContainerItemInfo, bag, slot)
        return link, locked == true, id
    end
end

local function tradeSlots()
    local out = {}
    for i = 1, MAX_ITEMS do
        local link = GetTradePlayerItemLink and ns.Call(GetTradePlayerItemLink, i)
        local id = Items.ID(Items.String(link))
        if id then out[i] = id end
    end
    return out
end

local function freeSlot(slots)
    for i = 1, MAX_ITEMS do if not slots[i] then return i end end
end

-- which of the partner's due records lie in the trade window
local function inTradeMap(due, slots)
    local map, used = {}, {}
    for _, r in ipairs(due) do
        local id = Items.ID(r.i)
        for i = 1, MAX_ITEMS do
            if not used[i] and slots[i] == id then used[i] = true; map[r.id] = i; break end
        end
    end
    return map
end

function H.PartnerDue()
    local t = H.trade
    if not t then return {} end
    return H.Due(t.partner)
end

-- Puts one record's item into the trade. Returns true, or false and a reason.
function H.AddToTrade(r)
    local t = H.trade
    if not t then return false, L.LCT_NO_TRADE end
    if t.test then
        t.fake = t.fake or {}
        local n = 0
        for _ in pairs(t.fake) do n = n + 1 end
        if n >= MAX_ITEMS then return false, L.LCT_FULL end
        t.fake[r.id] = n + 1
        local _, where = H.Plan()
        local h = where[r.id]
        ns.Print(L.TEST_TAG .. " " .. L.LCT_TEST_ADD:format(Items.Link(r.i) or r.i, h and h.bag or -1, h and h.slot or -1))
        H.Refresh()
        return true
    end
    if inCombat() then return false, L.LCT_COMBAT end
    if GetCursorInfo and ns.Call(GetCursorInfo) then return false, L.LCT_CURSOR end
    local slots = tradeSlots()
    local free = freeSlot(slots)
    if not free then return false, L.LCT_FULL end
    local _, where = H.Plan(true)
    local h = where[r.id]
    if not h then return false, L.LCT_NOT_IN_BAGS end
    -- the bag slot must still hold this very item (bags can change at any time)
    local link, locked, id = slotState(h.bag, h.slot)
    id = id or Items.ID(Items.String(link))
    if id ~= Items.ID(r.i) then return false, L.LCT_MOVED end
    if locked then return false, L.LCT_LOCKED end
    local pickup = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    if not pickup or not ClickTradeButton then return false, L.LCT_NO_API end
    ns.Call(pickup, h.bag, h.slot)
    local kind, cursorID = ns.Call(GetCursorInfo)
    if kind ~= "item" or cursorID ~= id then ClearCursor(); return false, L.LCT_MOVED end
    ns.Call(ClickTradeButton, free)
    if ns.Call(GetCursorInfo) then ClearCursor(); return false, L.LCT_FAILED end
    t.slots = tradeSlots()
    H.Refresh()
    return true
end

-- every won item of the partner that is not in the trade yet, one after another
function H.AddAll(auto)
    local t = H.trade
    if not t or t.adding then return end
    local due = H.PartnerDue()
    local map = t.test and (t.fake or {}) or inTradeMap(due, t.slots or tradeSlots())
    local queue = {}
    for _, r in ipairs(due) do if not map[r.id] then queue[#queue + 1] = r end end
    if #queue == 0 then return end
    t.adding = true
    local added, step = 0, nil
    step = function(k)
        local r = queue[k]
        if not r or H.trade ~= t or added >= MAX_ITEMS then
            t.adding = nil
            if added > 0 then ns.Print(L.LCT_ADDED:format(added, Names.Display(t.partner))) end
            H.Refresh()
            return
        end
        local ok, why = H.AddToTrade(r)
        if ok then
            added = added + 1
            ns.After(0.25, function() step(k + 1) end)
        else
            t.adding = nil
            if ns.Call(GetCursorInfo) and not t.test then ClearCursor() end
            if added > 0 then ns.Print(L.LCT_ADDED:format(added, Names.Display(t.partner))) end
            ns.Print(L.LCT_STOPPED:format(Items.Link(r.i) or r.i, why or "?"))
            if auto and H.Options().popup and not t.test then H.Show() end
            H.Refresh()
        end
    end
    step(1)
    return auto
end

local function partnerKey()
    local name = Names.Unit("NPC")
    return name and Names.Key(name)
end

ns.On("TRADE_SHOW", function()
    if ns.Database.Settings().modules.council == false then return end
    local partner = partnerKey()
    if not partner then return end
    local due = H.Due(partner)
    -- the bags as they are now (the trade timers may have read them a while ago)
    H.Holdings(true)
    local before = {}
    for _, r in ipairs(due) do
        local id = Items.ID(r.i)
        if id and not before[id] then before[id] = itemCount(id) end
    end
    H.trade = { partner = partner, slots = tradeSlots(), before = before }
    if #due == 0 then return end
    -- items go in by themselves: the list only comes up when that is not possible
    -- (in combat) or when it stopped (H.AddAll) – no window on every trade
    local auto = H.Options().autoAdd and not inCombat()
    if H.Options().popup and not auto then H.Show() end
    if auto then
        ns.After(0.4, function() if H.trade and H.trade.partner == partner then H.AddAll(true) end end)
    end
end)

ns.On("TRADE_PLAYER_ITEM_CHANGED", function()
    local t = H.trade
    if not t or t.test then return end
    t.slots = tradeSlots()
    H.Refresh()
end)

-- trade complete: the items that lay in the trade and left the bags count as traded
local function completed(t)
    if not t or t.done or t.test then return end
    t.done = true
    local due = H.Due(t.partner)
    local map = inTradeMap(due, t.slots or {})
    ns.After(1, function()
        local byId = {}
        for _, r in ipairs(due) do
            if map[r.id] then
                local id = Items.ID(r.i)
                byId[id] = byId[id] or {}
                table.insert(byId[id], r)
            end
        end
        local marked = {}
        for id, list in pairs(byId) do
            local gone = (t.before[id] or 0) - itemCount(id)
            for k = 1, math.min(gone, #list) do marked[#marked + 1] = list[k] end
        end
        if #marked > 0 then
            H.SetTraded(marked, true)
            ns.Print(L.LCT_DONE:format(#marked, Names.Display(t.partner)))
        end
    end)
end
H.Completed = completed

ns.On("UI_INFO_MESSAGE", function(_, a, b)
    local text = type(b) == "string" and b or a
    if type(text) ~= "string" or ns.IsSecret(text) then return end
    if ERR_TRADE_COMPLETE and text == ERR_TRADE_COMPLETE then completed(H.trade or H.last) end
end)

ns.On("TRADE_CLOSED", function()
    local t = H.trade
    if t and t.test then return end
    H.trade = nil
    if t then
        H.last = t
        ns.After(5, function() if H.last == t then H.last = nil end end)
    end
    H.Hide()
end)

---------------------------------------------------------------------------
-- Popup next to the trade window
---------------------------------------------------------------------------
local frame
local ROW_H = 40

local function qualityHex(s)
    local info = Items.Info(s)
    local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    return (c and ns.QHex(c) or "|cffffffff"), info
end

local function buildRow(i)
    local r = CreateFrame("Frame", nil, frame.body)
    r:SetHeight(ROW_H - 4)
    r.bg = UI.Fill(r, "rowAlt", "BACKGROUND"); r.bg:SetAllPoints()
    r.icon = UI.ItemIcon(r, 28)
    r.icon:SetPoint("LEFT", 6, 0)
    r.name = UI.Text(r, 12, "text")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 0)
    r.name:SetWordWrap(false)
    r.sub = UI.Text(r, 11, "muted")
    r.sub:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -16)
    r.sub:SetHeight(13)
    r.add = UI.Button(r, L.LCT_ADD, 104, 22, function(self)
        if not self.rec then return end
        local ok, why = H.AddToTrade(self.rec)
        if not ok then ns.Print(L.LCT_STOPPED:format(Items.Link(self.rec.i) or self.rec.i, why or "?")) end
    end, "chevron-right")
    r.add:SetPoint("RIGHT", -6, 0)
    r.state = UI.Panel(r, "panel", "border")
    r.state:SetSize(86, 20)
    r.state:SetPoint("RIGHT", -6, 0)
    r.state.text = UI.Text(r.state, 10, "good", "CENTER", nil, true)
    r.state.text:SetPoint("CENTER")
    frame.rows[i] = r
    return r
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    frame:SetSize(330, 120)
    frame.lgTitleH = 34
    UI.Float(frame, "HIGH")
    frame:EnableMouse(true)
    _G.LiebeGruesseLootHandover = frame
    local crest = frame:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "icon")
    crest:SetSize(18, 18)
    crest:SetPoint("TOPLEFT", 10, -9)
    frame.kicker = UI.Text(frame, 12, "text", nil, nil, true)
    frame.kicker:SetPoint("LEFT", crest, "RIGHT", 7, 0)
    frame.kicker:SetText(ns.Upper(L.LCT_KICKER))
    frame.sep = UI.Fill(frame, "borderDim", "ARTWORK")
    frame.sep:SetSize(1, 12)
    frame.sep:SetPoint("LEFT", frame.kicker, "RIGHT", 8, 0)
    frame.forText = UI.Text(frame, 11, "muted")
    frame.forText:SetPoint("LEFT", frame.sep, "RIGHT", 8, 0)
    UI.CloseX(frame, function() frame:Hide() end, 18, -6, -6)
    frame.rule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.rule)
    frame.rule:SetPoint("TOPLEFT", 0, -34); frame.rule:SetPoint("TOPRIGHT", 0, -34)
    frame.accent = UI.Fill(frame, "accent", "OVERLAY")
    frame.accent:SetHeight(2)
    frame.accent:SetPoint("TOPLEFT", 0, -33)
    frame.accent:SetWidth(90)
    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("TOPLEFT", 8, -42)
    frame.body:SetPoint("TOPRIGHT", -8, -42)
    ns.UI.Hair(frame.body)
    frame.rows = {}
    frame.footRule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.footRule)
    frame.count = UI.Text(frame, 11, "muted")
    frame.count:SetPoint("BOTTOMLEFT", 12, 12)
    frame.all = UI.Button(frame, L.LCT_ADD_ALL, 110, 22, function() H.AddAll(false) end)
    frame.all:SetPoint("BOTTOMRIGHT", -8, 8)
    frame.auto = UI.Text(frame, 10, "muted", "RIGHT")
    frame.auto:SetPoint("RIGHT", frame.all, "LEFT", -8, 0)
end

function H.Refresh()
    if not frame or not frame:IsShown() then return end
    local t = H.trade
    if not t then frame:Hide(); return end
    local due = H.PartnerDue()
    local _, where = H.Plan()
    local map = t.test and (t.fake or {}) or inTradeMap(due, t.slots or {})
    frame.forText:SetText(L.LCT_FOR:format(Names.Display(t.partner)) .. (t.test and (" " .. Theme.HexColor("warn", L.LC_TEST_TAG)) or ""))
    local open, n = 0, 0
    for _, r in ipairs(due) do
        n = n + 1
        local row = frame.rows[n] or buildRow(n)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", 0, -(n - 1) * ROW_H)
        row.icon:SetItem(r.i)
        local hex, info = qualityHex(r.i)
        row.name:SetText(hex .. (info and info.name or (Items.Link(r.i) or r.i)) .. "|r")
        local h = where[r.id]
        if h then
            row.sub:SetText(H.LeftText(h.expires - GetTime()))
            row.sub:SetTextColor(Theme.Color((h.expires - GetTime()) < 900 and "warn" or "muted"))
        else
            row.sub:SetText(L.LCT_NOT_IN_BAGS)
            row.sub:SetTextColor(Theme.Color("bad"))
        end
        local inTrade = map[r.id] ~= nil
        row.add.rec = r
        row.add:SetShown(not inTrade)
        row.add:SetEnabled(h ~= nil or t.test == true)
        row.add.tip = h and { L.LCT_ADD_TIP } or { L.LCT_NOT_IN_BAGS_TIP }
        row.state:SetShown(inTrade)
        row.state.text:SetText(UI.Glyph("check", "good", 10) .. " " .. ns.Upper(L.LCT_IN_TRADE))
        row.state:SetBackdropBorderColor(Theme.Color("good"))
        row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -118, -((ROW_H - 4) / 2 - 14))
        row.name:SetHeight(14)
        if not inTrade then open = open + 1 end
        row:Show()
    end
    for i = n + 1, #frame.rows do frame.rows[i]:Hide() end
    frame.body:SetHeight(math.max(1, n * ROW_H))
    frame.count:SetText(L.LCT_N_ITEMS:format(n))
    frame.all:SetShown(open > 0)
    frame.auto:SetText(H.Options().autoAdd and L.LCT_AUTO_ON or "")
    frame.footRule:ClearAllPoints()
    frame.footRule:SetPoint("BOTTOMLEFT", 0, 38); frame.footRule:SetPoint("BOTTOMRIGHT", 0, 38)
    frame:SetHeight(42 + math.max(1, n) * ROW_H + 42)
    if n == 0 then frame:Hide() end
end

function H.Show()
    if not frame then create() end
    frame:ClearAllPoints()
    local tf = _G.TradeFrame
    if tf and tf.IsShown and tf:IsShown() and not (H.trade and H.trade.test) then
        frame:SetPoint("TOPLEFT", tf, "TOPRIGHT", 6, 0)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 260, 60)
    end
    frame:Show()
    H.Refresh()
end

function H.Hide() if frame then frame:Hide() end end
function H.Frame() return frame end

ns.On("LG_TRADE_ITEMS", function() H.Refresh() end)
ns.On("LG_COUNCIL", function() if frame and frame:IsShown() then ns.Debounce("lc-handover", 0.2, H.Refresh) end end)

---------------------------------------------------------------------------
-- /lg test handover: two sample awards for a sample raider and the popup
-- (no trade window; "Add to trade" only says which bag slot it would take)
---------------------------------------------------------------------------
function H.Test(off)
    wipe(H.testRecords)
    if H.trade and H.trade.test then H.trade = nil end
    H.test = nil
    if off then H.Hide(); ns.Fire("LG_COUNCIL"); return end
    local partner = "arwen silverleaf"
    local items = {}
    -- tradeable items from your bags first (shows real times), else samples
    for _, h in ipairs(H.Holdings(true)) do if #items < 2 then items[#items + 1] = h.s end end
    local samples = { "item:16800", "item:18814", "item:17069" }
    for _, s in ipairs(samples) do if #items < 3 then items[#items + 1] = s end end
    local now = ns.Now()
    for i, s in ipairs(items) do
        H.testRecords[#H.testRecords + 1] = { id = Names.Me() .. ":handover:" .. i, t = now - 600 + i * 60, i = s, to = partner,
            r = "BiS", rk = "bis", by = Names.Me(), v = 2, b = L.TEST_BOSS, testOnly = true }
    end
    H.test = { untilTime = GetTime() + 120 }
    H.trade = { partner = partner, slots = {}, before = {}, test = true }
    H.Show()
    ns.Fire("LG_COUNCIL")
    ns.Print(L.TEST_TAG .. " " .. L.LCT_TEST_STARTED)
    ns.After(120, function() if H.test and GetTime() >= H.test.untilTime - 1 then H.Test(true) end end)
end
function H.TestActive() return H.test ~= nil end
