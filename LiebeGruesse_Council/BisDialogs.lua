-- BiS & Prio dialogs: suggest a change (a raider, for one slot), change the order of a
-- slot, and the exchange with the website (both ways: paste "Export for addon", copy
-- for "Import from addon"). No web address anywhere: "the website".
local _, ns = ...
local UI, Theme, L, Items, Names = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names
local D = {}
ns.BisDialogs = D

-- inventory slot -> the slot name the website uses for a suggestion
local SLOT_NAME = { [1] = "head", [2] = "neck", [3] = "shoulder", [15] = "back", [5] = "chest", [9] = "wrist", [10] = "hands",
    [6] = "waist", [7] = "legs", [8] = "feet", [11] = "finger 1", [12] = "finger 2", [13] = "trinket 1", [14] = "trinket 2",
    [16] = "main hand", [17] = "off hand", [18] = "ranged" }
D.SLOT_NAME = SLOT_NAME

local function dialog(name, w, h)
    local d = UI.Panel(UIParent, "bg", "border")
    d:SetSize(w, h)
    d:SetPoint("CENTER")
    UI.Float(d, "FULLSCREEN_DIALOG")
    d:EnableMouse(true)
    d:SetMovable(true)
    d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    tinsert(UISpecialFrames, name)
    _G[name] = d
    d.title = UI.Text(d, 15, "text", "LEFT", nil, true)
    d.title:SetPoint("TOPLEFT", 18, -15)
    d.lgTitleH = 46
    local close = UI.IconButton(d, "x", 22, function() d:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -11)
    d.rule = UI.Fill(d, "borderDim", "ARTWORK")
    UI.Hair(d.rule)
    d.rule:SetPoint("TOPLEFT", 0, -46); d.rule:SetPoint("TOPRIGHT", 0, -46)
    return d
end
D.Dialog = dialog

local function cap(parent, text)
    local t = UI.Text(parent, 10, "textDim", "LEFT", nil, true)
    t:SetText(ns.Upper(text))
    return t
end

-- a box with an item: icon + name (+ tag)
local function itemBox(parent)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Round(b, 3, true)
    UI.Skin(b, "input", "border")
    b:SetHeight(44)
    b.icon = UI.ItemIcon(b, 32)
    b.icon:SetPoint("LEFT", 6, 0)
    b.name = UI.Text(b, 12, "text", "LEFT")
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
    b.name:SetPoint("RIGHT", -90, 0)
    b.name:SetWordWrap(false)
    b.tag = UI.Text(b, 11, "warn", "RIGHT", nil, true)
    b.tag:SetPoint("RIGHT", -12, 0)
    function b:SetItemId(id, tag, empty)
        self.id = id
        self.icon:SetItem(id and ("item:" .. id) or nil)
        if id then
            local info = Items.Info("item:" .. id)
            local q = info and info.quality
            local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            local name = (info and info.name) or Items.NameText(id) or ("#" .. id)
            self.name:SetText(c and (ns.QHex(c) .. name .. "|r") or name)
        else
            self.name:SetText(Theme.HexColor("muted", empty or ""))
        end
        self.tag:SetText(tag or "")
    end
    return b
end

-- a two-state chip button
local function chip(parent, text, w, onClick)
    local b = UI.Button(parent, text, w, 26, onClick)
    function b:SetOn(on)
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(Theme.Color(on and "accent" or "border")) end
        self:SetAlpha(on and 1 or 0.75)
    end
    return b
end

-- items for the search, from 3 letters: every item of the game's item list the
-- addon carries (ItemNames.lua, English names), every item on the website's lists
-- (names as the game shows them) and an item the game knows by its exact name.
-- Items of the slot come first.
local EQUIP = {
    [1] = { INVTYPE_HEAD = 1 }, [2] = { INVTYPE_NECK = 1 }, [3] = { INVTYPE_SHOULDER = 1 }, [15] = { INVTYPE_CLOAK = 1 },
    [5] = { INVTYPE_CHEST = 1, INVTYPE_ROBE = 1 }, [9] = { INVTYPE_WRIST = 1 }, [10] = { INVTYPE_HAND = 1 },
    [6] = { INVTYPE_WAIST = 1 }, [7] = { INVTYPE_LEGS = 1 }, [8] = { INVTYPE_FEET = 1 },
    [11] = { INVTYPE_FINGER = 1 }, [12] = { INVTYPE_FINGER = 1 }, [13] = { INVTYPE_TRINKET = 1 }, [14] = { INVTYPE_TRINKET = 1 },
    [16] = { INVTYPE_WEAPON = 1, INVTYPE_2HWEAPON = 1, INVTYPE_WEAPONMAINHAND = 1 },
    [17] = { INVTYPE_WEAPON = 1, INVTYPE_WEAPONOFFHAND = 1, INVTYPE_SHIELD = 1, INVTYPE_HOLDABLE = 1 },
    [18] = { INVTYPE_RANGED = 1, INVTYPE_RANGEDRIGHT = 1, INVTYPE_THROWN = 1, INVTYPE_RELIC = 1, INVTYPE_WAND = 1 },
}
local namesLower
local MAX_HITS = 60
function D.SearchItems(q, invSlot)
    q = (q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if #q < 3 then return {} end
    local hits, seenIds = {}, {}
    local function add(id, name)
        if not id or seenIds[id] or #hits >= MAX_HITS then return end
        seenIds[id] = true
        hits[#hits + 1] = { id = id, name = name }
    end
    -- the lists (the game's own names, so a German client finds German names)
    local d = ns.Bis.Data()
    for _, list in pairs(d and d.lists or {}) do
        for _, e in ipairs(list) do
            if not seenIds[e.i] then
                local info = Items.Info("item:" .. e.i)
                local name = (info and info.name) or Items.NameText(e.i)
                if name and name:lower():find(q, 1, true) then add(e.i, name) end
            end
        end
    end
    -- the item list
    local all = ns.ItemNames
    if type(all) == "string" then
        namesLower = namesLower or all:lower()
        local pos = 1
        while #hits < MAX_HITS do
            local s, e = namesLower:find(q, pos, true)
            if not s then break end
            local ls = s
            while ls > 1 and namesLower:byte(ls - 1) ~= 10 do ls = ls - 1 end
            local le = namesLower:find("\n", e, true) or (#namesLower + 1)
            local id, name = all:sub(ls, le - 1):match("^(%d+)\t(.+)$")
            -- only a hit in the name, not in the id
            if id and s > ls + #id then
                id = tonumber(id)
                local info = Items.Info("item:" .. id)
                add(id, (info and info.name) or name)
            end
            pos = le + 1
        end
    end
    -- the exact name of an item the game has loaded
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, link = ns.Call(getInfo, q)
    if link then add(Items.ID(link), name) end
    -- the slot first, then by name
    local want = EQUIP[invSlot]
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    for _, x in ipairs(hits) do
        local _, _, _, equipLoc = ns.Call(instant, x.id)
        x.fits = want and equipLoc and want[equipLoc] and true or false
    end
    table.sort(hits, function(a, b)
        if a.fits ~= b.fits then return a.fits end
        return a.name < b.name
    end)
    return hits
end

---------------------------------------------------------------------------
-- Suggest a change for one slot
---------------------------------------------------------------------------
local sug
local function createSuggest()
    sug = dialog("LiebeGruesseBisSuggest", 560, 470)
    local y = -62
    sug.forCap = cap(sug, L.BIS_S_FOR); sug.forCap:SetPoint("TOPLEFT", 18, y)
    sug.forText = UI.Text(sug, 12, "text", "LEFT"); sug.forText:SetPoint("TOPLEFT", 18, y - 16)
    y = y - 44
    sug.nowCap = cap(sug, L.BIS_S_NOW); sug.nowCap:SetPoint("TOPLEFT", 18, y)
    sug.now = itemBox(sug)
    sug.now:SetPoint("TOPLEFT", 18, y - 16); sug.now:SetPoint("TOPRIGHT", -18, y - 16)
    sug.now:Disable()
    y = y - 72
    sug.yoursCap = cap(sug, L.BIS_S_YOURS); sug.yoursCap:SetPoint("TOPLEFT", 18, y)
    sug.yours = itemBox(sug)
    sug.yours:SetPoint("TOPLEFT", 18, y - 16); sug.yours:SetPoint("TOPRIGHT", -18, y - 16)
    sug.yours.tag:Hide()
    sug.asBis = chip(sug.yours, L.BIS_S_AS_BIS, 80, function() sug.kind = "bis"; D.SuggestRefresh() end)
    sug.asAlt = chip(sug.yours, L.BIS_S_AS_ALT, 110, function() sug.kind = "alt"; D.SuggestRefresh() end)
    sug.asAlt:SetPoint("RIGHT", -8, 0)
    sug.asBis:SetPoint("RIGHT", sug.asAlt, "LEFT", -6, 0)
    sug.yours.name:SetPoint("RIGHT", sug.asBis, "LEFT", -8, 0)
    -- an item: drop it on the box, shift-click it (link into the field), or type its name
    local function take(text)
        local id = type(text) == "number" and text or tonumber(tostring(text or ""):match("item:(%d+)"))
        if not id and type(text) == "string" and text ~= "" then
            local hits = D.SearchItems(text, sug.invSlot)
            id = hits[1] and hits[1].id
        end
        if id then sug.item = id; sug.search:SetText(""); sug.hits:Hide(); D.SuggestRefresh() end
    end
    sug.yours:SetScript("OnReceiveDrag", function()
        local kind, id, link = GetCursorInfo()
        if kind == "item" then take(link or ("item:" .. id)); ClearCursor() end
    end)
    sug.yours:SetScript("OnClick", function()
        local kind, id, link = GetCursorInfo()
        if kind == "item" then take(link or ("item:" .. id)); ClearCursor() else sug.search:SetFocus() end
    end)
    y = y - 70
    sug.search = UI.EditBox(sug, 524, 24, L.BIS_S_SEARCH)
    sug.search:SetPoint("TOPLEFT", 18, y)
    UI.AcceptLinks(sug.search)
    sug.search:HookScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        if t:find("item:%d+") then take(t); self:SetText(""); return end
        if user then ns.Debounce("bis-s-search", 0.25, D.SuggestHits) end
    end)
    sug.search:HookScript("OnEnterPressed", function(self) take(self:GetText()); self:ClearFocus() end)
    -- the hits: a list under the search field
    sug.hits = CreateFrame("Frame", nil, sug, "BackdropTemplate")
    UI.Round(sug.hits, 3, true)
    UI.Skin(sug.hits, "bg", "border")
    sug.hits:SetPoint("TOPLEFT", sug.search, "BOTTOMLEFT", 0, -2)
    sug.hits:SetPoint("TOPRIGHT", sug.search, "BOTTOMRIGHT", 0, -2)
    sug.hits:SetFrameLevel(sug:GetFrameLevel() + 20)
    sug.hits:Hide()
    sug.hits.rows = {}
    for k = 1, 8 do
        local r = itemBox(sug.hits)
        r:SetHeight(30)
        r.icon:SetSize(22, 22)
        r:SetPoint("TOPLEFT", 4, -4 - (k - 1) * 30); r:SetPoint("TOPRIGHT", -4, -4 - (k - 1) * 30)
        r:SetScript("OnClick", function(self) if self.id then take(self.id) end end)
        r:SetScript("OnEnter", function(self) if self.id then Items.ShowTooltip(self, "item:" .. self.id) end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        sug.hits.rows[k] = r
    end
    sug.hits.none = UI.Text(sug.hits, 11, "muted", "LEFT")
    sug.hits.none:SetPoint("TOPLEFT", 12, -10)
    sug.hits.none:SetText(L.BIS_S_NO_HIT)
    sug.hint = UI.Text(sug, 10, "muted", "LEFT"); sug.hint:SetPoint("TOPLEFT", 18, y - 30)
    sug.hint:SetText(L.BIS_S_DROP)
    y = y - 58
    sug.whyCap = cap(sug, L.BIS_S_WHY); sug.whyCap:SetPoint("TOPLEFT", 18, y)
    sug.why = UI.EditBox(sug, 524, 26, "")
    sug.why:SetPoint("TOPLEFT", 18, y - 16)
    sug.why:SetMaxLetters(240)
    sug.foot = UI.Text(sug, 10, "muted", "LEFT"); sug.foot:SetPoint("BOTTOMLEFT", 18, 24)
    sug.foot:SetText(L.BIS_S_FOOT)
    sug.send = UI.Button(sug, L.BIS_S_SEND, 100, 28, function()
        if not sug.item then ns.Print(L.BIS_S_NO_ITEM); return end
        local replaces = sug.kind == "bis" and sug.now.id or nil
        ns.Bis.Suggest(sug.spec, sug.slotName, sug.kind, sug.item, replaces, sug.why:GetText())
        ns.Print(L.BIS_S_SENT)
        sug:Hide()
    end)
    UI.AccentButton(sug.send)
    sug.send:SetPoint("BOTTOMRIGHT", -18, 16)
    sug.cancel = UI.Button(sug, CANCEL or "Cancel", 100, 28, function() sug:Hide() end)
    sug.cancel:SetPoint("RIGHT", sug.send, "LEFT", -8, 0)
end

function D.SuggestHits()
    if not sug or not sug:IsShown() then return end
    local q = sug.search:GetText() or ""
    if #q < 3 then sug.hits:Hide(); return end
    local hits = D.SearchItems(q, sug.invSlot)
    local n = math.min(#hits, #sug.hits.rows)
    for k, r in ipairs(sug.hits.rows) do
        local x = hits[k]
        r:SetShown(x ~= nil)
        if x then r:SetItemId(x.id) end
    end
    sug.hits.none:SetShown(n == 0 or #hits > n)
    sug.hits.none:ClearAllPoints()
    sug.hits.none:SetPoint("TOPLEFT", 12, n == 0 and -10 or (-8 - n * 30))
    sug.hits.none:SetText(n == 0 and L.BIS_S_NO_HIT or L.BIS_S_MORE:format(#hits - n))
    sug.hits:SetHeight(n == 0 and 34 or (8 + n * 30 + (#hits > n and 22 or 0)))
    sug.hits:Show()
end

function D.SuggestRefresh()
    if not sug then return end
    sug.yours:SetItemId(sug.item, nil, L.BIS_S_NOTHING)
    sug.asBis:SetOn(sug.kind == "bis")
    sug.asAlt:SetOn(sug.kind == "alt")
end

-- spec, inventory slot; item = prefilled suggestion (optional)
function D.Suggest(spec, invSlot, item, kind)
    if not spec or not invSlot then return end
    if not sug then createSuggest() end
    local Bis = ns.Bis
    local d = Bis.Data()
    local entries = ns.MyBis.SlotEntries(spec, invSlot)
    sug.spec, sug.invSlot, sug.item, sug.kind = spec, invSlot, item, kind or "bis"
    sug.slotName = (entries[1] and entries[1].slot) or SLOT_NAME[invSlot] or "?"
    sug.title:SetText(L.BIS_S_TITLE:format(ns.MyBis.SlotName(invSlot)))
    sug.forText:SetText(Theme.HexColor("accent", Bis.SpecName(spec, true)) .. Theme.HexColor("textDim", " " ..
        L.BIS_S_LIST:format(d and (d.phaseName or d.phase) or "?", d and d.rev or 0)))
    local bis = entries[1] and not entries[1].a and entries[1] or nil
    sug.now:SetItemId(bis and bis.i, bis and "BiS" or nil, L.BIS_S_NOTHING)
    sug.why:SetText("")
    sug.search:SetText("")
    sug.hits:Hide()
    D.SuggestRefresh()
    sug:Show()
end

---------------------------------------------------------------------------
-- Change the order of a slot
---------------------------------------------------------------------------
local ord
local function createOrder()
    ord = dialog("LiebeGruesseBisOrder", 560, 500)
    ord.hint = UI.Text(ord, 11, "textDim", "LEFT")
    ord.hint:SetPoint("TOPLEFT", 18, -60)
    ord.hint:SetText(L.BIS_S_ORDER_HINT)
    ord.rows = {}
    ord.body = CreateFrame("Frame", nil, ord)
    ord.body:SetPoint("TOPLEFT", 18, -84)
    ord.body:SetPoint("BOTTOMRIGHT", -18, 110)
    ord.whyCap = cap(ord, L.BIS_S_WHY); ord.whyCap:SetPoint("BOTTOMLEFT", 18, 92)
    ord.why = UI.EditBox(ord, 524, 26, "")
    ord.why:SetPoint("BOTTOMLEFT", 18, 60)
    ord.why:SetMaxLetters(240)
    ord.send = UI.Button(ord, L.BIS_S_SEND, 100, 28, function()
        local ids = {}
        for _, e in ipairs(ord.list) do ids[#ids + 1] = e.i end
        ns.Bis.Suggest(ord.spec, ord.slotName, "order", nil, nil, ord.why:GetText(), ids)
        ns.Print(L.BIS_S_SENT)
        ord:Hide()
    end)
    UI.AccentButton(ord.send)
    ord.send:SetPoint("BOTTOMRIGHT", -18, 16)
    ord.cancel = UI.Button(ord, CANCEL or "Cancel", 100, 28, function() ord:Hide() end)
    ord.cancel:SetPoint("RIGHT", ord.send, "LEFT", -8, 0)
end

local function drawOrder()
    for k, e in ipairs(ord.list) do
        local r = ord.rows[k]
        if not r then
            r = itemBox(ord.body)
            r:SetHeight(36)
            r.icon:SetSize(26, 26)
            r.up = UI.IconButton(r, "chevron-up", 20, function(self) local i = self:GetParent().k; if i > 1 then ord.list[i], ord.list[i - 1] = ord.list[i - 1], ord.list[i]; drawOrder() end end)
            r.down = UI.IconButton(r, "chevron-down", 20, function(self) local i = self:GetParent().k; if i < #ord.list then ord.list[i], ord.list[i + 1] = ord.list[i + 1], ord.list[i]; drawOrder() end end)
            r.down:SetPoint("RIGHT", -8, 0)
            r.up:SetPoint("RIGHT", r.down, "LEFT", -4, 0)
            r.tag:ClearAllPoints(); r.tag:SetPoint("RIGHT", r.up, "LEFT", -10, 0)
            ord.rows[k] = r
        end
        r.k = k
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -(k - 1) * 40); r:SetPoint("TOPRIGHT", 0, -(k - 1) * 40)
        r:SetItemId(e.i, k .. ".")
        if r.SetBackdropBorderColor then r:SetBackdropBorderColor(Theme.Color(e.i == ord.mark and "accent" or "border")) end
        r:SetShown(k <= 8)
    end
    for k = #ord.list + 1, #ord.rows do ord.rows[k]:Hide() end
end

function D.OrderList() return ord and ord.list end
function D.Order(spec, invSlot, moveId, dir, toIndex)
    if not spec or not invSlot then return end
    if not ord then createOrder() end
    local entries = ns.MyBis.SlotEntries(spec, invSlot)
    ord.spec, ord.list = spec, {}
    for k, e in ipairs(entries) do if k <= 8 then ord.list[#ord.list + 1] = e end end
    ord.slotName = (entries[1] and entries[1].slot) or SLOT_NAME[invSlot] or "?"
    ord.mark = moveId
    if moveId and toIndex then
        for k, e in ipairs(ord.list) do
            if e.i == moveId then
                table.remove(ord.list, k)
                table.insert(ord.list, math.max(1, math.min(toIndex, #ord.list + 1)), e)
                break
            end
        end
    elseif moveId and dir then
        for k, e in ipairs(ord.list) do
            if e.i == moveId then
                local j = k + dir
                if ord.list[j] then ord.list[k], ord.list[j] = ord.list[j], ord.list[k] end
                break
            end
        end
    end
    ord.title:SetText(L.BIS_S_ORDER_TITLE:format(ns.MyBis.SlotName(invSlot)))
    ord.why:SetText("")
    drawOrder()
    ord:Show()
end

---------------------------------------------------------------------------
-- Exchange with the website (both ways)
---------------------------------------------------------------------------
local ex
local function scrollEdit(parent)
    local box = UI.Panel(parent, "input", "border")
    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -8, 8)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    Theme.SetFont(edit, Theme.Font(), 10, "")
    edit:SetTextColor(Theme.Color("text"))
    edit:SetWidth(300)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(edit)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta) self:SetVerticalScroll(math.max(0, self:GetVerticalScroll() - delta * 30)) end)
    scroll:HookScript("OnSizeChanged", function(_, w) if w and w > 0 then edit:SetWidth(w - 4) end end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    box.edit = edit
    return box
end

local OUT = { "raid", "awards", "suggestions", "specs" }
local function createExchange()
    ex = dialog("LiebeGruesseBisExchange", 860, 560)
    ex.title:SetText(L.BIS_EXCHANGE)
    local colW = 400
    -- left: from the website
    local left = CreateFrame("Frame", nil, ex)
    left:SetPoint("TOPLEFT", 18, -60)
    left:SetPoint("BOTTOMLEFT", 18, 18)
    left:SetWidth(colW)
    ex.left = left
    left.head = UI.Text(left, 13, "text", "LEFT", nil, true); left.head:SetPoint("TOPLEFT", 0, 0); left.head:SetText(L.BIS_X_FROM)
    left.hint = UI.Text(left, 10.5, "textDim", "LEFT"); left.hint:SetPoint("TOPLEFT", 0, -20); left.hint:SetWidth(colW)
    left.hint:SetWordWrap(true); left.hint:SetText(L.BIS_X_FROM_HINT)
    left.codeCap = cap(left, L.BIS_X_CODE); left.codeCap:SetPoint("TOPLEFT", 0, -56)
    left.code = scrollEdit(left)
    left.code:SetPoint("TOPLEFT", 0, -72); left.code:SetPoint("TOPRIGHT", 0, -72)
    left.code:SetHeight(150)
    -- a pasted code is caught char by char and never drawn whole: the game lags on long
    -- texts in an edit box. The box keeps a short preview; ex.code holds the text.
    local edit = left.code.edit
    edit:SetMaxBytes(2500)
    local buf, n, at = {}, 0, nil
    edit:SetScript("OnChar", function(self, c)
        if at ~= GetTime() then
            buf, n, at = {}, 0, GetTime()
            self:SetScript("OnUpdate", function(s)
                s:SetScript("OnUpdate", nil)
                ex.code = table.concat(buf, "", 1, n)
                buf, at = {}, nil
                local t = ex.code
                s:SetText(#t > 400 and (t:sub(1, 400) .. " …") or t)
                s:ClearFocus()
                D.ExchangeParse()
            end)
        end
        n = n + 1
        buf[n] = c
    end)
    edit:SetScript("OnTextChanged", function(self, user)
        if user and not at and (self:GetText() or "") == "" then ex.code = ""; D.ExchangeParse() end
    end)
    left.status = CreateFrame("Frame", nil, left, "BackdropTemplate")
    UI.Round(left.status, 3, true)
    UI.Skin(left.status, "row", "row")
    left.status:SetPoint("TOPLEFT", left.code, "BOTTOMLEFT", 0, -10)
    left.status:SetPoint("TOPRIGHT", left.code, "BOTTOMRIGHT", 0, -10)
    left.status:SetHeight(64)
    left.status.text = UI.Text(left.status, 11, "text", "LEFT")
    left.status.text:SetPoint("TOPLEFT", 10, -8); left.status.text:SetPoint("TOPRIGHT", -10, -8)
    left.status.text:SetWordWrap(true); left.status.text:SetJustifyV("TOP")
    left.oneHint = UI.Text(left, 10, "muted", "LEFT"); left.oneHint:SetPoint("TOPLEFT", left.status, "BOTTOMLEFT", 0, -8)
    left.oneHint:SetText(L.BIS_X_ONE_HINT)
    ex.sendGuild = true
    left.send = UI.Check(left, L.BIS_X_SEND, function() return ex.sendGuild end, function(v) ex.sendGuild = v end)
    left.send:SetPoint("TOPLEFT", left.oneHint, "BOTTOMLEFT", 0, -14)
    left.send:SetWidth(colW)
    left.import = UI.Button(left, L.BIS_X_IMPORT_NONE, 160, 30, function() D.ExchangeImport() end)
    UI.AccentButton(left.import)
    left.import:SetPoint("BOTTOMLEFT", 0, 0)
    left.only = UI.Text(left, 10.5, "warn", "LEFT"); left.only:SetPoint("BOTTOMLEFT", 0, 40); left.only:SetWidth(colW)
    left.only:SetWordWrap(true); left.only:SetText(L.BIS_X_ONLY_OFFICERS)
    -- the line between
    local sep = UI.Fill(ex, "borderDim", "ARTWORK")
    sep:SetWidth(1); sep:SetPoint("TOP", ex, "TOPLEFT", 18 + colW + 20, -60); sep:SetPoint("BOTTOM", ex, "BOTTOMLEFT", 18 + colW + 20, 18)
    -- right: to the website
    local right = CreateFrame("Frame", nil, ex)
    right:SetPoint("TOPRIGHT", -18, -60)
    right:SetPoint("BOTTOMRIGHT", -18, 18)
    right:SetWidth(colW - 20)
    ex.right = right
    right.head = UI.Text(right, 13, "text", "LEFT", nil, true); right.head:SetPoint("TOPLEFT", 0, 0); right.head:SetText(L.BIS_X_TO)
    right.hint = UI.Text(right, 10.5, "textDim", "LEFT"); right.hint:SetPoint("TOPLEFT", 0, -20); right.hint:SetWidth(colW - 20)
    right.hint:SetWordWrap(true); right.hint:SetText(L.BIS_X_TO_HINT)
    ex.pick = { raid = true, awards = true, suggestions = true, specs = false }
    right.rows = {}
    for k, key in ipairs(OUT) do
        local r = CreateFrame("Button", nil, right, "BackdropTemplate")
        UI.Round(r, 3, true)
        UI.Skin(r, "row", "row")
        r:SetHeight(52)
        r:SetPoint("TOPLEFT", 0, -56 - (k - 1) * 60); r:SetPoint("TOPRIGHT", 0, -56 - (k - 1) * 60)
        r.box = UI.Panel(r, "input", "border"); r.box:SetSize(16, 16); r.box:SetPoint("LEFT", 12, 0)
        r.box.fill = UI.Fill(r.box, "accent", "ARTWORK"); r.box.fill:SetPoint("TOPLEFT", 3, -3); r.box.fill:SetPoint("BOTTOMRIGHT", -3, 3)
        r.t = UI.Text(r, 12, "text", "LEFT", nil, true); r.t:SetPoint("TOPLEFT", 40, -10)
        r.sub = UI.Text(r, 10.5, "textDim", "LEFT"); r.sub:SetPoint("TOPLEFT", 40, -28)
        r:SetScript("OnClick", function() ex.pick[key] = not ex.pick[key]; D.ExchangeRefresh() end)
        r.key = key
        right.rows[k] = r
    end
    right.copy = UI.Button(right, "", 160, 30, function() D.ExchangeCopy() end)
    UI.AccentButton(right.copy)
    right.copy:SetPoint("BOTTOMLEFT", 0, 0)
end

function D.ExchangeParse()
    if not ex then return end
    local Bis = ns.Bis
    local text = ex.code or ""
    local st = ex.left.status.text
    ex.parsed = nil
    if text:gsub("%s", "") == "" then
        st:SetText(Theme.HexColor("muted", L.BIS_X_FROM_HINT))
        D.ExchangeRefresh()
        return
    end
    local d, err = Bis.Parse(text)
    if not d then
        st:SetText(Theme.HexColor("bad", err or "?"))
        D.ExchangeRefresh()
        return
    end
    ex.parsed = d
    local cur = Bis.Data()
    local cmp = Bis.Compare(d)
    local scope = d.scope == "spec" and L.BIS_X_ONE:format(Bis.SpecName(next(d.lists), true)) or L.BIS_X_ALL
    local rel
    if not cur then rel = Theme.HexColor("good", L.BIS_X_FIRST)
    elseif cmp.newer then rel = Theme.HexColor("good", L.BIS_X_NEWER:format(cur.rev or 0))
    elseif cmp.same then rel = Theme.HexColor("muted", L.BIS_X_SAME)
    else rel = Theme.HexColor("bad", L.BIS_X_OLDER:format(cur.rev or 0)) end
    local ok = (cmp.older and (UI.Glyph("x", "bad", 11) .. " ")) or Theme.HexColor("good", UI.Glyph("check", "good", 11) .. " ")
    local lines = { ok .. scope .. " · v" .. d.rev .. " · " .. rel,
        Theme.HexColor("textDim", L.BIS_X_SUM:format(d.phaseName or d.phase or "?", d.nSpecs or 0, d.nItems or 0, d.nOv or 0)) }
    if cur then
        local names = {}
        for k, s in ipairs(cmp.changedSpecs) do if k <= 3 then names[#names + 1] = Bis.SpecName(s) end end
        if #cmp.changedSpecs > 3 then names[#names + 1] = "+" .. (#cmp.changedSpecs - 3) end
        lines[#lines + 1] = Theme.HexColor("textDim", (#names > 0 or cmp.changedItems > 0 or (cmp.changedEnch or 0) > 0)
            and (L.BIS_X_CHANGED:format(cmp.changedItems, #names > 0 and table.concat(names, ", ") or "–")
                .. ((cmp.changedEnch or 0) > 0 and L.BIS_X_CHANGED_ENCH:format(cmp.changedEnch) or "")) or L.BIS_X_CHANGED_NONE)
    end
    st:SetText(table.concat(lines, "\n"))
    ex.cmp = cmp
    D.ExchangeRefresh()
end

function D.ExchangeImport()
    if not ex or not ex.parsed then return end
    local d, err = ns.Bis.Import(ex.code or "", ex.sendGuild, ex.parsed)
    if not d then ns.Print(err or "?"); ex.left.status.text:SetText(Theme.HexColor("bad", err or "?")); return end
    ns.Print(L.BIS_X_IMPORTED:format(d.rev, ex.sendGuild and L.BIS_X_SENT or ""))
    ex.code = ""
    ex.left.code.edit:SetText("")
    ex.parsed = nil
    ex:Hide()
end

function D.ExchangeCopy()
    if not ex then return end
    local any = false
    for _, k in ipairs(OUT) do if ex.pick[k] then any = true end end
    if not any then return end
    local parts = { raid = ex.pick.raid, awards = ex.pick.awards, sessions = ex.pick.awards, suggestions = ex.pick.suggestions, specs = ex.pick.specs }
    local text = ns.Bis.ExportAddon(parts)
    ns.Share.ShowText(L.BIS_X_COPY_TITLE, L.BIS_X_COPY_HINT, text)
end

function D.ExchangeRefresh()
    if not ex then return end
    local Bis = ns.Bis
    local may = Bis.MayImport()
    local left = ex.left
    left.only:SetShown(not may)
    left.import:SetEnabled(may and ex.parsed ~= nil and not (ex.cmp and ex.cmp.older) or false)
    left.import:SetText(ex.parsed and L.BIS_X_IMPORT:format(ex.parsed.rev) or L.BIS_X_IMPORT_NONE)
    left.send:SetShown(may)
    if left.send.Refresh then left.send:Refresh() end
    -- right: what each part holds
    local n = 0
    for _ in ns.GroupUnits() do n = n + 1 end
    local inRaid = IsInGroup() or (ns.Council.session and ns.Council.session.test)
    local awards = #Bis.RecentAwards(16)
    local suggs = #Bis.OpenSuggestions()
    local specs = #Bis.ChangedSpecs()
    local subs = {
        raid = inRaid and L.BIS_X_RAID_SUB:format(n) or L.BIS_X_RAID_NONE,
        awards = L.BIS_X_AWARDS_SUB:format(awards),
        suggestions = L.BIS_X_SUGGS_SUB:format(suggs),
        specs = L.BIS_X_SPECS_SUB:format(specs),
    }
    local titles = { raid = L.BIS_X_RAID, awards = L.BIS_X_AWARDS, suggestions = L.BIS_X_SUGGS, specs = L.BIS_X_SPECS }
    if not inRaid then ex.pick.raid = false end
    local count = 0
    for _, r in ipairs(ex.right.rows) do
        local on = ex.pick[r.key] and true or false
        if on then count = count + 1 end
        r.t:SetText(titles[r.key])
        r.sub:SetText(subs[r.key])
        r.box.fill:SetShown(on)
        if r.SetBackdropBorderColor then r:SetBackdropBorderColor(Theme.Color(on and "accent" or "row")) end
        r:SetEnabled(r.key ~= "raid" or inRaid)
        r:SetAlpha((r.key ~= "raid" or inRaid) and 1 or 0.5)
    end
    ex.right.copy:SetText(count == 0 and L.BIS_X_COPY_NONE or (count == 1 and L.BIS_X_COPY1 or L.BIS_X_COPY:format(count)))
    ex.right.copy:SetEnabled(count > 0)
end

function D.Exchange()
    if not ex then createExchange() end
    ex.parsed, ex.cmp = nil, nil
    ex.code = ""
    ex.left.code.edit:SetText("")
    ex.left.status.text:SetText(Theme.HexColor("muted", L.BIS_X_FROM_HINT))
    D.ExchangeRefresh()
    ex:Show()
end
function D.ExchangeFrame() return ex end
