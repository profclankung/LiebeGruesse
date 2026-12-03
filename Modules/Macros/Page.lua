-- Page "Macros": one card per smart macro – what it uses right now (and what
-- comes next), a switch, the icon to drag onto a bar. Click a card: on the
-- right its macro text as it is written (live preview) and what can be
-- changed: the item order (your own items in front), per class lists, the
-- spell or mount of your own macros, trinkets. "New macro"
-- makes your own one (items, mouseover spell, burst, mount); export / import
-- passes your own macros on as text.
-- Built the first time the page is opened; it reads only while visible.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local M = ns.Macros

local CARD_H, GAP, SIDE_W, MIN_CARD = 150, 10, 300, 250
local LIST_KINDS = { items = true, food = true, drink = true, bandage = true }

local function itemLine(parent)
    local l = CreateFrame("Frame", nil, parent)
    l:SetHeight(22)
    l.head = UI.Text(l, 11, "muted")
    l.head:SetPoint("LEFT", 0, 0)
    l.head:SetWidth(40)
    l.icon = l:CreateTexture(nil, "ARTWORK")
    l.icon:SetSize(18, 18)
    l.icon:SetPoint("LEFT", 44, 0)
    l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    l.right = UI.Text(l, 11, "muted", "RIGHT")
    l.right:SetPoint("RIGHT", 0, 0)
    l.text = UI.Text(l, 12, "text")
    l.text:SetPoint("LEFT", l.icon, "RIGHT", 8, 0)
    l.text:SetPoint("RIGHT", l.right, "LEFT", -6, 0)
    l.text:SetWordWrap(false)
    return l
end

-- fills the two "uses / then" lines of a card
local function paintUses(card, d, r)
    local lines = card.lines
    for _, l in ipairs(lines) do l:Hide() end
    local function put(i, head, tex, text, right)
        local l = lines[i]
        l.head:SetText(head)
        l.icon:SetTexture(tex)
        l.text:SetText(text)
        l.right:SetText(right or "")
        l:Show()
    end
    local none = Theme.HexColor("muted", L.MAC_NOT_SET)
    if d.kind == "slot" then
        put(1, L.MAC_USES, r.icon, r.equipped and (M.ItemName(r.equipped) or ("#" .. r.equipped)) or Theme.HexColor("muted", L.MAC_EMPTY_SLOT),
            L.MAC_SLOT:format(d.slot))
    elseif d.kind == "text" then
        put(1, L.MAC_USES, r.icon, L["MAC_" .. d.key:upper() .. "_USES"] or "")
    elseif d.kind == "spell" or d.kind == "mouseover" then
        put(1, L.MAC_USES, r.icon, r.spell or none, d.kind == "mouseover" and L.MAC_MOUSEOVER or nil)
    elseif d.kind == "burst" then
        put(1, L.MAC_USES, r.icon, r.spell or L.MAC_TRINKETS_ONLY, L.MAC_PLUS_TRINKETS)
    elseif d.kind == "mount" then
        put(1, L.MAC_USES, r.icon, r.mount or none, d.data.carrot and L.MAC_CARROT_SHORT or nil)
    elseif #r.items == 0 then
        put(1, L.MAC_USES, 134400, Theme.HexColor("muted", L.MAC_NOTHING))
    else
        for i = 1, math.min(2, #r.items) do
            local it = r.items[i]
            put(i, i == 1 and L.MAC_USES or L.MAC_THEN, M.ItemIcon(it.id), M.ItemName(it.id) or ("#" .. it.id), "×" .. it.count)
        end
    end
end

local function newCard(parent, page)
    local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
    c:SetHeight(CARD_H)
    UI.Skin(c, "panel", "borderDim")
    c.hl = UI.Fill(c, "hover", "HIGHLIGHT"); c.hl:SetAllPoints()
    -- the icon: drag it onto a bar
    c.drag = CreateFrame("Button", nil, c)
    c.drag:SetSize(36, 36)
    c.drag:SetPoint("TOPLEFT", 12, -12)
    c.drag.tex = c.drag:CreateTexture(nil, "ARTWORK")
    c.drag.tex:SetAllPoints()
    c.drag.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.drag:RegisterForDrag("LeftButton")
    c.drag:SetScript("OnDragStart", function(self) if self:GetParent().d then M.Pickup(self:GetParent().d) end end)
    c.drag:SetScript("OnClick", function(self) page.Select(self:GetParent().d) end)
    c.drag:SetScript("OnEnter", function(self) UI.Tooltip(self, M.MacroName(self:GetParent().d), { L.MAC_DRAG_TIP }) end)
    c.drag:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c.title = UI.Text(c, 15, "text", nil, nil, true)
    c.title:SetPoint("TOPLEFT", c.drag, "TOPRIGHT", 10, 0)
    c.title:SetPoint("RIGHT", c, "RIGHT", -60, 0)
    c.sub = UI.Text(c, 11, "muted")
    c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3)
    c.sub:SetPoint("RIGHT", c, "RIGHT", -60, 0)
    c.toggle = UI.Toggle(c, function() return c.d and M.IsOn(c.d) end, function(v) if c.d then M.SetOn(c.d, v); page.Refresh() end end)
    c.toggle:SetPoint("TOPRIGHT", -12, -14)
    c.lines = {}
    for i = 1, 2 do
        local l = itemLine(c)
        l:SetPoint("TOPLEFT", 12, -58 - (i - 1) * 24)
        l:SetPoint("RIGHT", c, "RIGHT", -12, 0)
        c.lines[i] = l
    end
    c.hint = UI.Text(c, 11, "muted", "RIGHT")
    c.hint:SetPoint("BOTTOMRIGHT", -12, 10)
    c.hint:SetText(L.MAC_DRAG_HINT)
    c:SetScript("OnClick", function(self) page.Select(self.d) end)
    return c
end

local function paintCard(c, d, selected)
    c.d = d
    local r = M.Resolve(d)
    local on = M.IsOn(d)
    c.drag.tex:SetTexture(r.icon or d.icon or 134400)
    c.title:SetText(M.Title(d))
    c.sub:SetText(M.Sub(d))
    c.toggle:Refresh()
    paintUses(c, d, r)
    for _, f in ipairs({ c.title, c.sub, c.lines[1], c.lines[2], c.hint, c.drag }) do f:SetAlpha(on and 1 or 0.55) end
    c:SetBackdropBorderColor(Theme.Color(selected and "accent" or "borderDim"))
end

UI.AddPage("macros", L.PAGE_MACROS, 57, function(content, page)
    page.head = L.HEAD_MACROS
    local selected
    local function current() return selected and M.Get(selected) end

    -- top: how full your macro slots are, export / import, new macro
    local counts = UI.Text(content, 12, "textDim")
    counts:SetPoint("TOPLEFT", 2, -6)
    local newBtn = UI.Button(content, L.MAC_NEW, 130, 26, nil, "sparkles")
    newBtn:SetPoint("TOPRIGHT", 0, 0)
    local newName = UI.EditBox(content, 160, 26, L.MAC_NEW_PH)
    newName:SetPoint("RIGHT", newBtn, "LEFT", -8, 0)
    local importBtn = UI.Button(content, L.MAC_IMPORT, 90, 26, function() ns.Share.ShowImport() end, "copy")
    importBtn:SetPoint("RIGHT", newName, "LEFT", -16, 0)
    local exportBtn = UI.Button(content, L.MAC_EXPORT, 90, 26, function() ns.Share.ShowExport({ "macros" }) end, "share-2")
    exportBtn:SetPoint("RIGHT", importBtn, "LEFT", -8, 0)
    exportBtn.tip = { L.MAC_EXPORT_TIP }
    local function create()
        local d, why = M.NewCustom(newName:GetText())
        if not d then ns.Print(why); return end
        newName:SetText("")
        newName:ClearFocus()
        selected = d.key
        page.Refresh()
    end
    newBtn:SetScript("OnClick", create)
    newName.onEnter = create

    -- right: details of the picked macro (or how they work)
    local side = UI.Panel(content, "panel", "borderDim")
    side:SetPoint("TOPRIGHT", 0, -38)
    side:SetPoint("BOTTOMRIGHT")
    side:SetWidth(SIDE_W)
    local sideTitle = UI.Text(side, 10, "accent", nil, nil, true)
    sideTitle:SetPoint("TOPLEFT", 14, -12)
    local sideName = UI.Text(side, 16, "text", nil, nil, true)
    sideName:SetPoint("TOPLEFT", sideTitle, "BOTTOMLEFT", 0, -6)
    sideName:SetPoint("RIGHT", side, "RIGHT", -14, 0)
    local howText = UI.Text(side, 12, "textDim")
    howText:SetPoint("TOPLEFT", 14, -36)
    howText:SetPoint("RIGHT", side, "RIGHT", -14, 0)
    howText:SetWordWrap(true)
    howText:SetJustifyV("TOP")
    -- macro text as it is written (live preview)
    local codeHead = UI.Text(side, 10, "muted", nil, nil, true)
    codeHead:SetText(ns.Upper(L.MAC_TEXT))
    local code = CreateFrame("Frame", nil, side, "BackdropTemplate")
    UI.Skin(code, "input", "borderDim")
    code:SetHeight(64)
    code.text = UI.Text(code, 11, "text")
    code.text:SetPoint("TOPLEFT", 8, -8)
    code.text:SetPoint("RIGHT", code, "RIGHT", -8, 0)
    code.text:SetWordWrap(true)
    code.text:SetJustifyV("TOP")

    -- options (shown by what the macro is)
    local typeLabel = UI.Text(side, 11, "textDim")
    typeLabel:SetText(L.MAC_TYPE)
    local typeDrop = UI.Dropdown(side, 170, function()
        local out = {}
        for _, t in ipairs(M.TYPES) do out[#out + 1] = { value = t, text = L["MAC_TYPE_" .. t:upper()] } end
        return out
    end, function() local d = current(); return d and d.data and (d.data.type or "items") or "items" end,
        function(v) local d = current(); if d and d.custom then M.SetField(d, "type", v ~= "items" and v or nil); page.Refresh() end end)
    local fieldLabel = UI.Text(side, 11, "textDim")
    local fieldBox = UI.EditBox(side, 180, 24, L.MAC_SPELL_PH)
    local fieldBtn = UI.Button(side, L.MAC_SET, 80, 24, nil, "check")
    local function setField()
        local d = current()
        if not d or not d.custom then return end
        local v = M.ParseName(fieldBox:GetText())
        M.SetField(d, d.kind == "mount" and "mount" or "spell", v)
        fieldBox:ClearFocus()
        page.Refresh()
    end
    fieldBtn:SetScript("OnClick", setField)
    fieldBox.onEnter = setField
    local function check(label, get, set, tip)
        return UI.Check(side, label, function() local d = current(); return d and get(d) end,
            function(v) local d = current(); if d then set(d, v); page.Refresh() end end, tip)
    end
    local t13 = check(L.MAC_T13, function(d) return d.data and d.data.t13 ~= false end, function(d, v) M.SetField(d, "t13", v) end)
    local t14 = check(L.MAC_T14, function(d) return d.data and d.data.t14 ~= false end, function(d, v) M.SetField(d, "t14", v) end)
    local carrot = check(L.MAC_CARROT, function(d) return d.data and d.data.carrot == true end, function(d, v) M.SetField(d, "carrot", v or nil) end, L.MAC_CARROT_TIP)
    local selfCheck = check(L.MAC_SELF, function(d) return d.self end, function(d, v) M.SetSelf(d, v) end)
    local perClass = check(L.MAC_PER_CLASS, function(d) return M.PerClass(d) end, function(d, v) M.SetPerClass(d, v) end, L.MAC_PER_CLASS_TIP)

    local listHead = UI.Text(side, 10, "muted", nil, nil, true)
    listHead:SetText(ns.Upper(L.MAC_ORDER))
    local listNote = UI.Text(side, 10, "muted")
    listNote:SetWordWrap(true)
    local rowsUI = {}
    local addBox = UI.EditBox(side, 180, 24, L.MAC_ADD_PH)
    local addBtn = UI.Button(side, L.MAC_ADD, 80, 24, nil, "check")
    local delBtn = UI.Button(side, L.MAC_DELETE, 150, 24, nil, "trash-2")
    delBtn.danger = true
    local detail = { codeHead, code, typeLabel, typeDrop, fieldLabel, fieldBox, fieldBtn, t13, t14, carrot, selfCheck, perClass,
        listHead, listNote, addBox, addBtn, delBtn }

    local function addItem()
        local d = current()
        if not d then return end
        local ok, why = M.AddItem(d, addBox:GetText())
        if not ok then ns.Print(why); return end
        addBox:SetText("")
        page.Refresh()
    end
    addBtn:SetScript("OnClick", addItem)
    addBox.onEnter = addItem
    delBtn:SetScript("OnClick", function()
        local d = current()
        if d then M.DeleteCustom(d); selected = nil; page.Refresh() end
    end)
    -- shift-click on an item or a spell while a field has the focus
    if ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", function(link)
            if not content:IsVisible() or type(link) ~= "string" then return end
            if addBox:HasFocus() then addBox:Insert(link) elseif fieldBox:HasFocus() then fieldBox:Insert(link) end
        end)
    end

    local function row(i)
        local r = rowsUI[i]
        if r then return r end
        r = CreateFrame("Frame", nil, side)
        r:SetHeight(22)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 0, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.del = UI.IconButton(r, "x", 18, function() local d = current(); if d and r.own then M.RemoveItem(d, r.own); page.Refresh() end end, true)
        r.del:SetPoint("RIGHT", 0, 0)
        r.up = UI.IconButton(r, "circle-arrow-up", 18, function() local d = current(); if d and r.own then M.MoveItem(d, r.own, -1); page.Refresh() end end)
        r.up:SetPoint("RIGHT", r.del, "LEFT", -3, 0)
        r.count = UI.Text(r, 11, "muted", "RIGHT")
        r.count:SetPoint("RIGHT", r.up, "LEFT", -6, 0)
        r.text = UI.Text(r, 11, "text")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.text:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
        r.text:SetWordWrap(false)
        rowsUI[i] = r
        return r
    end

    local function paintSide()
        local d = current()
        for _, f in ipairs(detail) do f:Hide() end
        for _, r in ipairs(rowsUI) do r:Hide() end
        howText:SetShown(d == nil)
        if not d then
            sideTitle:SetText(ns.Upper(L.MAC_HOW_TITLE))
            sideName:SetText("")
            local n, all = 0, 0
            for _, x in ipairs(M.List()) do all = all + 1; if M.IsOn(x) then n = n + 1 end end
            howText:SetText(L.MAC_HOW:format(n, all))
            return
        end
        sideTitle:SetText(ns.Upper(L.MAC_DETAIL))
        sideName:SetText(M.MacroName(d))
        -- everything stacks from the top, only what this macro has
        local last, gap = sideName, 14
        local function put(f, h, dx)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", last, "BOTTOMLEFT", dx or 0, -gap)
            if h then f:SetHeight(h) end
            f:Show()
            last, gap = f, 8
        end
        local function putRight(f, of)
            f:ClearAllPoints()
            f:SetPoint("LEFT", of, "RIGHT", 6, 0)
            f:Show()
        end
        local res = M.Resolve(d)
        put(codeHead); gap = 6
        code.text:SetText(res.body or "")
        put(code, math.max(40, (code.text:GetStringHeight() or 30) + 16))
        code:SetPoint("RIGHT", side, "RIGHT", -14, 0)
        gap = 14
        if d.custom then
            put(typeLabel)
            put(typeDrop, nil); gap = 12
        end
        if d.kind == "mouseover" or d.kind == "burst" or d.kind == "mount" then
            fieldLabel:SetText(d.kind == "mount" and L.MAC_MOUNT or L.MAC_SPELL)
            fieldBox.placeholder:SetText(d.kind == "mount" and L.MAC_MOUNT_PH or L.MAC_SPELL_PH)
            if not fieldBox:HasFocus() then fieldBox:SetText(d.data[d.kind == "mount" and "mount" or "spell"] or "") end
            put(fieldLabel)
            put(fieldBox); putRight(fieldBtn, fieldBox)
        end
        if d.kind == "burst" then put(t13); put(t14) end
        if d.kind == "mount" then put(carrot) end
        if LIST_KINDS[d.kind] then
            if d.custom then put(selfCheck) end
            put(perClass)
            gap = 14
            put(listHead); gap = 4
            listNote:SetText(d.custom and L.MAC_ORDER_OWN or L.MAC_ORDER_NOTE)
            put(listNote)
            listNote:SetPoint("RIGHT", side, "RIGHT", -14, 0)
            local own = M.OwnItems(d)
            local ownAt = {}
            for i, id in ipairs(own) do ownAt[id] = i end
            local n = 0
            for _, id in ipairs(M.Priority(d)) do
                n = n + 1
                if n > 10 then break end
                local r = row(n)
                local c = M.ItemCount(id)
                r.icon:SetTexture(M.ItemIcon(id))
                r.icon:SetDesaturated(c == 0)
                r.text:SetText((ownAt[id] and Theme.HexColor("accent", "• ") or "") .. (M.ItemName(id) or ("#" .. id)))
                r.text:SetTextColor(Theme.Color(c > 0 and "text" or "muted"))
                r.count:SetText(c > 0 and ("×" .. c) or "")
                r.own = ownAt[id]
                r.del:SetShown(r.own ~= nil)
                r.up:SetShown(r.own ~= nil and r.own > 1)
                put(r)
                r:SetPoint("RIGHT", side, "RIGHT", -14, 0)
                gap = 2
            end
            gap = 10
            put(addBox); putRight(addBtn, addBox)
        end
        for _, c in ipairs({ t13, t14, carrot, selfCheck, perClass }) do if c.Refresh then c:Refresh() end end
        if typeDrop.Refresh then typeDrop:Refresh() end
        if d.custom then gap = 16; put(delBtn) end
    end

    -- left: the cards
    local scroll, body = UI.ScrollArea(content)
    scroll:SetPoint("TOPLEFT", 0, -38)
    scroll:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -12, 0)
    local cards = {}

    function page.Select(d)
        selected = d and d.key or nil
        page.Refresh()
    end

    function page.Refresh()
        if not content:IsVisible() then return end
        local acc, char, maxAcc, maxChar = M.Counts()
        counts:SetText(L.MAC_COUNTS:format(acc, maxAcc, char, maxChar))
        local list = M.List()
        local w = math.max(MIN_CARD, (scroll:GetWidth() or 600) - 12)
        local cols = math.max(1, math.floor((w + GAP) / (MIN_CARD + GAP)))
        local cw = math.floor((w - (cols - 1) * GAP) / cols)
        for i, d in ipairs(list) do
            local c = cards[i] or newCard(body, page)
            cards[i] = c
            local col, rowN = (i - 1) % cols, math.floor((i - 1) / cols)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", body, "TOPLEFT", col * (cw + GAP), -rowN * (CARD_H + GAP))
            c:SetWidth(cw)
            paintCard(c, d, selected == d.key)
            c:Show()
        end
        for i = #list + 1, #cards do cards[i]:Hide() end
        body:SetHeight(math.ceil(#list / cols) * (CARD_H + GAP))
        if scroll.UpdateBar then scroll.UpdateBar() end
        if selected and not M.Get(selected) then selected = nil end
        paintSide()
    end
    scroll:HookScript("OnSizeChanged", function() page.Refresh() end)
    page.OnShow = function() page.Refresh() end
    -- bags and macros change: only while the page is open
    ns.On("LG_MACROS", function() page.Refresh() end)
    ns.On("BAG_UPDATE_DELAYED", function() if content:IsVisible() then ns.Debounce("macros-page", 0.5, page.Refresh) end end)
    page.Search = function(q)
        q = tostring(q or ""):lower()
        if q == "" then return 0 end
        local hits = 0
        for _, d in ipairs(M.List()) do if M.Title(d):lower():find(q, 1, true) then hits = hits + 1 end end
        return hits
    end
end, { section = "raid", icon = "scroll-text", module = "macros", new = "1.1.4" })
