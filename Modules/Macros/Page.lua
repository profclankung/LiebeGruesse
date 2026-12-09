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

local GAP, SIDE_W = 8, 300
local LIST_KINDS = { items = true, food = true, drink = true, bandage = true }

-- a smart macro as a small tile: icon (drag it onto a bar), name, short line, its state on the right
local TILE_H = 48
local function newTile(parent, page)
    local c = CreateFrame("Button", nil, parent)
    c:SetHeight(TILE_H)
    UI.Round(c, 3)
    UI.Skin(c, "panel", "borderDim")
    c.hl = UI.Fill(c, "hover", "HIGHLIGHT"); c.hl:SetAllPoints(); c.hl:SetAlpha(0.6)
    c.drag = CreateFrame("Button", nil, c)
    c.drag:SetSize(30, 30)
    c.drag:SetPoint("LEFT", 9, 0)
    c.drag.tex = c.drag:CreateTexture(nil, "ARTWORK")
    c.drag.tex:SetAllPoints()
    ns.Theme.Crop(c.drag.tex)
    c.drag:RegisterForDrag("LeftButton")
    c.drag:SetScript("OnDragStart", function(self) if self:GetParent().d then M.Pickup(self:GetParent().d) end end)
    c.drag:SetScript("OnClick", function(self) page.Select(self:GetParent().d) end)
    c.drag:SetScript("OnEnter", function(self) UI.Tooltip(self, M.MacroName(self:GetParent().d), { L.MAC_DRAG_TIP }) end)
    c.drag:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c.state = UI.Text(c, 10, "textDim", "RIGHT", nil, true)
    c.state:SetPoint("RIGHT", -10, 0)
    c.title = UI.Text(c, 12, "text", nil, nil, true)
    c.title:SetPoint("TOPLEFT", c.drag, "TOPRIGHT", 9, -1)
    c.title:SetPoint("TOPRIGHT", c, "TOPRIGHT", -70, -10)
    c.title:SetHeight(15)
    c.title:SetWordWrap(false)
    c.sub = UI.Text(c, 10, "textDim")
    c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -2)
    c.sub:SetPoint("TOPRIGHT", c.title, "BOTTOMRIGHT", 0, -2)
    c.sub:SetHeight(13)
    c.sub:SetWordWrap(false)
    c:SetScript("OnClick", function(self) page.Select(self.d) end)
    return c
end

-- what the tile says on the right: not used, how many are left, or on
local function stateText(d, r)
    if not M.IsOn(d) then return Theme.HexColor("muted", L.MAC_STATE_OFF) end
    if LIST_KINDS[d.kind] then
        local n = 0
        for _, it in ipairs(r.items or {}) do n = n + (it.count or 0) end
        return n > 0 and Theme.HexColor("textDim", L.MAC_STATE_LEFT:format(n)) or Theme.HexColor("warn", L.MAC_STATE_EMPTY)
    end
    return Theme.HexColor("good", L.MAC_STATE_ON)
end

local function paintTile(c, d, selected)
    c.d = d
    local r = M.Resolve(d)
    local on = M.IsOn(d)
    c.drag.tex:SetTexture(r.icon or d.icon or 134400)
    c.title:SetText(M.Title(d))
    c.sub:SetText(M.Sub(d))
    c.state:SetText(stateText(d, r))
    for _, f in ipairs({ c.title, c.sub, c.drag }) do f:SetAlpha(on and 1 or 0.6) end
    local ar, ag, ab = Theme.Color("accent")
    if selected then
        c:SetBackdropColor(ar, ag, ab, 0.12)
        c:SetBackdropBorderColor(ar, ag, ab, 0.9)
    else
        c:SetBackdropColor(Theme.SkinColor(c, "panel"))
        c:SetBackdropBorderColor(Theme.Color("borderDim"))
    end
end

UI.AddPage("macros", L.PAGE_MACROS, 57, function(content, page)
    page.head = L.HEAD_MACROS
    local TOP = ns.Window.CONTENT_Y
    local selected
    local view = "smart"
    local function current() return selected and M.Get(selected) end

    -- tabs: Smart Macros | My Macros | Import / Export
    local bar = UI.SubTabs(content, { { key = "smart", title = L.MAC_TAB_SMART }, { key = "mine", title = L.MAC_TAB_MINE },
        { key = "share", title = L.MAC_TAB_SHARE } }, function(key)
        view = key
        selected = nil
        if page.Refresh then page.Refresh() end
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), 0)
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -TOP)
    holder:SetPoint("BOTTOMRIGHT")

    -- Import / Export: how full your macro slots are, the two buttons
    local share = UI.Card(holder, 3)
    share:SetPoint("TOPLEFT"); share:SetPoint("TOPRIGHT")
    share:SetHeight(150)
    share.cap = UI.Text(share, 10, "textDim", "LEFT", nil, true)
    share.cap:SetPoint("TOPLEFT", 14, -14)
    share.cap:SetText(ns.Upper(L.MAC_TAB_SHARE))
    local counts = UI.Text(share, 12, "text")
    counts:SetPoint("TOPLEFT", 14, -34)
    share.note = UI.Text(share, 11, "textDim", "LEFT")
    share.note:SetWordWrap(true)
    share.note:SetPoint("TOPLEFT", 14, -56); share.note:SetPoint("TOPRIGHT", -14, -56)
    share.note:SetText(L.MAC_EXPORT_TIP)
    local exportBtn = UI.Button(share, L.MAC_EXPORT, 110, 26, function() ns.Share.ShowExport({ "macros" }) end, "share-2")
    exportBtn:SetPoint("BOTTOMLEFT", 14, 14)
    exportBtn.tip = { L.MAC_EXPORT_TIP }
    local importBtn = UI.Button(share, L.MAC_IMPORT, 110, 26, function() ns.Share.ShowImport() end, "copy")
    importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 8, 0)

    -- My Macros: a name and "New macro" above your own ones
    local newBtn = UI.Button(holder, L.MAC_NEW, 120, 26, nil, "sparkles")
    local newName = UI.EditBox(holder, 180, 26, L.MAC_NEW_PH)
    newName:SetPoint("TOPLEFT", 0, 0)
    newBtn:SetPoint("LEFT", newName, "RIGHT", 8, 0)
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

    -- right: the picked macro
    local side = UI.Card(holder, 3)
    side:SetPoint("TOPRIGHT", 0, 0)
    side:SetPoint("BOTTOMRIGHT")
    side:SetWidth(SIDE_W)
    local sideIcon = CreateFrame("Button", nil, side)
    sideIcon:SetSize(36, 36)
    sideIcon:SetPoint("TOPLEFT", 14, -14)
    sideIcon.tex = sideIcon:CreateTexture(nil, "ARTWORK")
    sideIcon.tex:SetAllPoints()
    ns.Theme.Crop(sideIcon.tex)
    sideIcon:RegisterForDrag("LeftButton")
    sideIcon:SetScript("OnDragStart", function() local d = current(); if d then M.Pickup(d) end end)
    local sideName = UI.Text(side, 14, "text", nil, nil, true)
    sideName:SetPoint("TOPLEFT", sideIcon, "TOPRIGHT", 10, -2)
    sideName:SetWidth(SIDE_W - 14 - 46 - 60); sideName:SetHeight(17); sideName:SetWordWrap(false)
    local sideSub = UI.Text(side, 10.5, "textDim")
    sideSub:SetPoint("TOPLEFT", sideName, "BOTTOMLEFT", 0, -3)
    sideSub:SetWidth(SIDE_W - 14 - 46 - 60); sideSub:SetHeight(13); sideSub:SetWordWrap(false)
    local onOff = UI.Toggle(side, function() local d = current(); return d and M.IsOn(d) end,
        function(v) local d = current(); if d then M.SetOn(d, v); page.Refresh() end end)
    onOff:SetPoint("TOPRIGHT", -14, -20)
    onOff.tip = L.MAC_ON_TIP
    local dragBtn = UI.Button(side, L.MAC_DRAG_BTN, SIDE_W - 28 - 70, 26, function() local d = current(); if d then M.Pickup(d) end end)
    UI.AccentButton(dragBtn)
    dragBtn:SetPoint("TOPLEFT", 14, -60)
    dragBtn:RegisterForDrag("LeftButton")
    dragBtn:SetScript("OnDragStart", function() local d = current(); if d then M.Pickup(d) end end)
    dragBtn.tip = { L.MAC_DRAG_TIP }
    local copyBtn = UI.Button(side, L.MAC_COPY, 64, 26, function()
        local d = current()
        if d then ns.Share.ShowText(M.MacroName(d), L.MAC_COPY_HINT, M.Resolve(d).body or "") end
    end)
    copyBtn:SetPoint("LEFT", dragBtn, "RIGHT", 6, 0)
    local foot = UI.Text(side, 10.5, "textDim", "LEFT")
    foot:SetWordWrap(true); foot:SetJustifyV("BOTTOM")
    foot:SetPoint("BOTTOMLEFT", 14, 12); foot:SetPoint("BOTTOMRIGHT", -14, 12)
    foot:SetHeight(30)
    foot:SetText(L.MAC_SIDE_FOOT)
    local howText = UI.Text(side, 11.5, "textDim")
    howText:SetPoint("TOPLEFT", 14, -14)
    howText:SetWidth(SIDE_W - 28)
    howText:SetWordWrap(true)
    howText:SetJustifyV("TOP")
    -- the macro as it is written now (live)
    local codeHead = UI.Text(side, 10, "textDim", nil, nil, true)
    codeHead:SetText(ns.Upper(L.MAC_NOW))
    local code = CreateFrame("Frame", nil, side)
    UI.Round(code, 3, true)
    UI.Skin(code, "input", "input")
    code:SetHeight(64)
    code.text = UI.Text(code, 11, "text")
    code.text:SetPoint("TOPLEFT", 9, -9)
    code.text:SetWidth(SIDE_W - 28 - 18)
    code.text:SetWordWrap(true)
    code.text:SetJustifyV("TOP")
    local optHead = UI.Text(side, 10, "textDim", nil, nil, true)
    optHead:SetText(ns.Upper(L.MAC_OPTIONS))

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
    -- an option as a line with a switch (like the mockup)
    local function switch(label, get, set, tip)
        local r = CreateFrame("Frame", nil, side)
        r:SetHeight(28)
        r.label = UI.Text(r, 11.5, "text", "LEFT", nil, true)
        r.label:SetPoint("LEFT", 0, 0)
        r.label:SetText(label)
        r.toggle = UI.Toggle(r, function() local d = current(); return d and get(d) end,
            function(v) local d = current(); if d then set(d, v); page.Refresh() end end)
        r.toggle:SetPoint("RIGHT", 0, 0)
        r.label:SetPoint("RIGHT", r.toggle, "LEFT", -8, 0)
        r.rule = r:CreateTexture(nil, "BACKGROUND")
        r.rule:SetColorTexture(1, 1, 1, 0.05)
        r.rule:SetPoint("BOTTOMLEFT"); r.rule:SetPoint("BOTTOMRIGHT"); ns.UI.Hair(r.rule)
        if tip then
            r:EnableMouse(true)
            r:SetScript("OnEnter", function(self) UI.Tooltip(self, label, { tip }) end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        r.Refresh = function() r.toggle:Refresh() end
        return r
    end
    local t13 = switch(L.MAC_T13, function(d) return d.data and d.data.t13 ~= false end, function(d, v) M.SetField(d, "t13", v) end)
    local t14 = switch(L.MAC_T14, function(d) return d.data and d.data.t14 ~= false end, function(d, v) M.SetField(d, "t14", v) end)
    local carrot = switch(L.MAC_CARROT, function(d) return d.data and d.data.carrot == true end, function(d, v) M.SetField(d, "carrot", v or nil) end, L.MAC_CARROT_TIP)
    local selfCheck = switch(L.MAC_SELF, function(d) return d.self end, function(d, v) M.SetSelf(d, v) end)
    local perClass = switch(L.MAC_PER_CLASS, function(d) return M.PerClass(d) end, function(d, v) M.SetPerClass(d, v) end, L.MAC_PER_CLASS_TIP)

    local listHead = UI.Text(side, 10, "textDim", nil, nil, true)
    listHead:SetText(ns.Upper(L.MAC_ORDER))
    local listNote = UI.Text(side, 10, "muted")
    listNote:SetWordWrap(true)
    local rowsUI = {}
    local addBox = UI.EditBox(side, 180, 24, L.MAC_ADD_PH)
    local addBtn = UI.Button(side, L.MAC_ADD, 80, 24, nil, "check")
    local delBtn = UI.Button(side, L.MAC_DELETE, 150, 24, nil, "trash-2")
    delBtn.danger = true
    local detail = { sideIcon, sideName, sideSub, onOff, dragBtn, copyBtn, foot, codeHead, code, optHead, typeLabel, typeDrop, fieldLabel,
        fieldBox, fieldBtn, t13, t14, carrot, selfCheck, perClass, listHead, listNote, addBox, addBtn, delBtn }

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
    UI.AcceptLinks(addBox); UI.AcceptLinks(fieldBox)

    local function row(i)
        local r = rowsUI[i]
        if r then return r end
        r = CreateFrame("Frame", nil, side)
        r:SetHeight(22)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 0, 0)
        ns.Theme.Crop(r.icon)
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
            local n, all = 0, 0
            for _, x in ipairs(M.List()) do all = all + 1; if M.IsOn(x) then n = n + 1 end end
            howText:SetText(L.MAC_HOW:format(n, all))
            return
        end
        local res = M.Resolve(d)
        for _, f in ipairs({ sideIcon, sideName, sideSub, onOff, dragBtn, copyBtn, foot }) do f:Show() end
        sideIcon.tex:SetTexture(res.icon or d.icon or 134400)
        sideName:SetText(M.Title(d))
        sideSub:SetText(M.Sub(d))
        onOff:Refresh()
        -- everything stacks from the top, only what this macro has
        local last, gap = dragBtn, 16
        local placed = {}
        local function put(f, h, dx)
            placed[#placed + 1] = f
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", last, "BOTTOMLEFT", dx or 0, -gap)
            if h then f:SetHeight(h) end
            f:Show()
            last, gap = f, 8
        end
        local function wide(f) f:SetWidth(SIDE_W - 28) end
        local function putRight(f, of)
            f:ClearAllPoints()
            f:SetPoint("LEFT", of, "RIGHT", 6, 0)
            f:Show()
        end
        put(codeHead); gap = 6
        code.text:SetText(res.body or "")
        put(code, math.max(40, (code.text:GetStringHeight() or 30) + 18)); wide(code)
        gap = 16
        local opts = {}
        if d.kind == "burst" then opts[#opts + 1] = t13; opts[#opts + 1] = t14 end
        if d.kind == "mount" then opts[#opts + 1] = carrot end
        if LIST_KINDS[d.kind] then
            if d.custom then opts[#opts + 1] = selfCheck end
            opts[#opts + 1] = perClass
        end
        if #opts > 0 or d.custom or d.kind == "mouseover" or d.kind == "burst" or d.kind == "mount" then
            put(optHead); gap = 4
        end
        if d.custom then
            put(typeLabel); gap = 4
            put(typeDrop, nil); gap = 10
        end
        if d.kind == "mouseover" or d.kind == "burst" or d.kind == "mount" then
            fieldLabel:SetText(d.kind == "mount" and L.MAC_MOUNT or L.MAC_SPELL)
            fieldBox.placeholder:SetText(d.kind == "mount" and L.MAC_MOUNT_PH or L.MAC_SPELL_PH)
            if not fieldBox:HasFocus() then fieldBox:SetText(d.data[d.kind == "mount" and "mount" or "spell"] or "") end
            put(fieldLabel); gap = 4
            put(fieldBox); putRight(fieldBtn, fieldBox); gap = 8
        end
        for _, o in ipairs(opts) do put(o); wide(o); gap = 0; o:Refresh() end
        if LIST_KINDS[d.kind] then
            gap = 16
            put(listHead); gap = 4
            listNote:SetText(d.custom and L.MAC_ORDER_OWN or L.MAC_ORDER_NOTE)
            put(listNote); wide(listNote)
            local own = M.OwnItems(d)
            local ownAt = {}
            for i, id in ipairs(own) do ownAt[id] = i end
            local n = 0
            for _, id in ipairs(M.Priority(d)) do
                n = n + 1
                if n > 6 then break end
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
                put(r); wide(r)
                gap = 2
            end
            gap = 10
            put(addBox); putRight(addBtn, addBox)
        end
        if typeDrop.Refresh then typeDrop:Refresh() end
        if d.custom then gap = 16; put(delBtn) end
        -- a short card (small window): the foot note goes first, then whatever
        -- would run past the card's bottom (once the game has placed them)
        ns.After(0, function()
            local sb = side:GetBottom()
            if not sb or not side:IsVisible() then return end
            local lb = last:GetBottom()
            if lb and lb < (foot:GetTop() or sb) + 4 then foot:Hide() end
            for _, f in ipairs(placed) do
                local b = f:IsShown() and f:GetBottom()
                if b and b < sb + 8 then f:Hide() end
            end
            if not addBox:IsShown() then addBtn:Hide() end
            if not fieldBox:IsShown() then fieldBtn:Hide() end
        end)
    end

    -- left: the tiles in two columns
    local scroll, body = UI.ScrollArea(holder)
    scroll:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -12, 0)
    local tiles = {}

    function page.Select(d)
        selected = d and d.key or nil
        page.Refresh()
    end

    function page.Refresh()
        if not content:IsVisible() then return end
        local acc, char, maxAcc, maxChar = M.Counts()
        counts:SetText(L.MAC_COUNTS:format(acc, maxAcc, char, maxChar))
        local isShare = view == "share"
        share:SetShown(isShare)
        side:SetShown(not isShare)
        scroll:SetShown(not isShare)
        newName:SetShown(view == "mine"); newBtn:SetShown(view == "mine")
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", 0, view == "mine" and -38 or 0)
        scroll:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -12, 0)
        if isShare then return end
        -- smart = the built-in ones, mine = your own
        local list = {}
        for _, d in ipairs(M.List()) do
            if (view == "mine") == (d.custom == true) then list[#list + 1] = d end
        end
        if selected and not M.Get(selected) then selected = nil end
        if not selected and list[1] then selected = list[1].key end
        local w = math.max(200, (scroll:GetWidth() or 600) - 12)
        local cols = w >= 380 and 2 or 1
        local cw = math.floor((w - (cols - 1) * GAP) / cols)
        for i, d in ipairs(list) do
            local c = tiles[i] or newTile(body, page)
            tiles[i] = c
            local col, rowN = (i - 1) % cols, math.floor((i - 1) / cols)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", body, "TOPLEFT", col * (cw + GAP), -rowN * (TILE_H + GAP))
            c:SetWidth(cw)
            paintTile(c, d, selected == d.key)
            c:Show()
        end
        for i = #list + 1, #tiles do tiles[i]:Hide() end
        body:SetHeight(math.max(1, math.ceil(#list / cols) * (TILE_H + GAP)))
        if scroll.UpdateBar then scroll.UpdateBar() end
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
    bar:Select("smart")
end, { section = "raid", icon = "scroll-text", module = "macros", new = "1.1.4" })
