-- Loot council › BiS & Prio (officers and council; read-only for everybody else):
-- the lists from the website (version, who has them in the guild, the raid tonight),
-- every item with who in the raid has it as P1, the tiers of one item with the raiders
-- in each, and the suggestions inbox. The lists are edited on the website only.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council
ns.CouncilTabs = ns.CouncilTabs or {}

local state = { item = nil, search = "", raid = nil, showDone = false, mode = "specs", spec = nil, open = {} }

-- BiS per spec: classes in the game's order, an icon per website spec
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local function specIcon(spec, size) return ns.Bis.SpecIcon(spec, size) end
-- the specs of a class that have a list (weight 0: left out, like on the website)
local function classSpecs(class)
    local Bis, d = ns.Bis, ns.Bis.Data()
    local out = {}
    if not d then return out end
    local seen = {}
    local function add(k)
        local x = Bis.SpecInfo(k)
        if not seen[k] and x and x.class == class and d.lists[k] and #d.lists[k] > 0 and x.weight ~= 0 then
            seen[k] = true; out[#out + 1] = k
        end
    end
    for _, k in ipairs(d.order or {}) do add(k) end
    for _, e in ipairs(Bis.DEFAULT_SPECS) do add(e[1]) end
    local rest = {}
    for k in pairs(d.lists) do if not seen[k] then rest[#rest + 1] = k end end
    table.sort(rest)
    for _, k in ipairs(rest) do add(k) end
    return out
end

local function seen() return ns.Bis.Seen() end

-- an item's name without asking the server for it (the search runs over every item of
-- the lists): known, else from the list that comes with the addon
local shipped
local function plainName(id)
    local name = Items.KnownName(id)
    if name then return name end
    if not shipped then
        shipped = {}
        local d = ns.Bis.Data()
        for i, n in (ns.ItemNames or ""):gmatch("(%d+)\t([^\n]+)") do
            i = tonumber(i)
            if d and d.items and d.items[i] then shipped[i] = n end
        end
    end
    return shipped[id]
end
-- coloured, for the rows on screen (these are loaded)
local function itemText(id)
    local info = Items.Info(id)
    local q = info and info.quality
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    local name = (info and info.name) or plainName(id) or Items.NameText(id)
    return c and (ns.QHex(c) .. name .. "|r") or name
end

-- the group: { key, class, spec, gear }
local function group()
    local out = {}
    local s = Council.session
    if s and s.test then
        out[#out + 1] = { key = Names.Me(), class = ns.Bis.ClassOf(Names.Me()) }
        for _, f in ipairs(Council.testFakes or {}) do out[#out + 1] = { key = f.key, class = f.class } end
    elseif IsInGroup() then
        for unit, key in ns.GroupUnits() do
            local _, class = ns.Call(UnitClass, unit)
            out[#out + 1] = { key = key, class = class }
        end
    end
    for _, r in ipairs(out) do
        r.spec = ns.Bis.SpecOf(r.key, r.class)
        r.gear = ns.Bis.GearOf(r.key)
    end
    return out
end

local function kpiCard(parent)
    local c = UI.Panel(parent, "panel", "borderDim")
    c:SetHeight(74)
    c.cap = UI.Text(c, 10, "textDim", "LEFT", nil, true); c.cap:SetPoint("TOPLEFT", 14, -12)
    c.big = UI.Text(c, 17, "text", "LEFT", nil, true); c.big:SetPoint("TOPLEFT", 14, -28)
    c.sub = UI.Text(c, 10.5, "textDim", "LEFT"); c.sub:SetPoint("TOPLEFT", 14, -52)
    c.sub:SetPoint("RIGHT", -10, 0); c.sub:SetWordWrap(false)
    -- a low window: one line less (it shows on mouse over)
    function c:Compact(on)
        self:SetHeight(on and 46 or 74)
        self.cap:ClearAllPoints(); self.cap:SetPoint("TOPLEFT", 14, on and -7 or -12)
        self.big:ClearAllPoints(); self.big:SetPoint("TOPLEFT", 14, on and -21 or -28)
        self.sub:SetShown(not on)
        self:EnableMouse(on)
    end
    c:SetScript("OnEnter", function(self)
        local t = self.sub:GetText()
        if self.sub:IsShown() or not t or t == "" then return end
        ns.TipOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.cap:GetText() or "")
        GameTooltip:AddLine(t, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

function ns.CouncilTabs.Bis(holder)
    local Bis = ns.Bis
    local tab = CreateFrame("Frame", nil, holder)
    tab:SetAllPoints()

    -- top: three numbers, the exchange and the gear buttons
    tab.k1, tab.k2, tab.k3 = kpiCard(tab), kpiCard(tab), kpiCard(tab)
    tab.k1.cap:SetText(ns.Upper(L.BIS_K_LISTS)); tab.k2.cap:SetText(ns.Upper(L.BIS_K_GUILD)); tab.k3.cap:SetText(ns.Upper(L.BIS_K_RAID))
    tab.exchange = UI.Button(tab, L.BIS_EXCHANGE, 210, 30, function() ns.BisDialogs.Exchange() end, "arrow-left-right")
    UI.AccentButton(tab.exchange)
    tab.gear = UI.Button(tab, "", 210, 30, function()
        local _, _, units = Council.RaidGearStatus()
        if #units > 0 and not ns.InCombat() then Council.UpdateRaidGear(units, function() tab.Refresh() end) end
    end, "rotate-ccw")
    tab.k1:SetPoint("TOPLEFT", 0, 0)
    tab.k2:SetPoint("LEFT", tab.k1, "RIGHT", 12, 0)
    tab.k3:SetPoint("LEFT", tab.k2, "RIGHT", 12, 0)

    -- left: search, raid, the items
    local left = UI.Panel(tab, "panel", "borderDim")
    left:SetWidth(300)
    tab.search = UI.EditBox(left, 180, 24, L.BIS_SEARCH)
    tab.search:SetPoint("TOPLEFT", 10, -10)
    tab.search:HookScript("OnTextChanged", function(self) state.search = (self:GetText() or ""):lower(); ns.Debounce("bis-tab", 0.2, tab.Refresh) end)
    tab.raidBtn = UI.Button(left, "", 96, 24, function()
        local raids, have = {}, {}
        local d = Bis.Data()
        -- only raids; everything else (dungeons, quests, vendors, crafted) is one entry
        for _, s in pairs(d and d.src or {}) do
            if s[2] and not have[s[2]] and Bis.IsRaid(s[2]) then have[s[2]] = true; raids[#raids + 1] = s[2] end
        end
        table.sort(raids)
        local entries = { { text = L.BIS_ALL_ITEMS, func = function() state.raid = nil; tab.Refresh() end } }
        for _, r in ipairs(raids) do entries[#entries + 1] = { text = r, func = function() state.raid = r; tab.Refresh() end } end
        entries[#entries + 1] = { text = L.BIS_NOT_RAID, func = function() state.raid = false; tab.Refresh() end }
        UI.ContextMenu(entries)
    end)
    tab.raidBtn:SetPoint("TOPRIGHT", left, "TOPRIGHT", -10, -10)
    tab.itemsCap = UI.Text(left, 10, "textDim", "LEFT", nil, true)
    tab.itemsCap:SetPoint("TOPLEFT", 12, -44)
    tab.itemsCap:SetText(ns.Upper(L.BIS_ITEMS_CAP))
    tab.items = UI.List(left, {
        rowHeight = 40, noSort = true, noHeader = true,
        columns = {
            { key = "name", flex = true, icon = function(r) return Items.Icon(r.id) end, text = function(r)
                  return itemText(r.id) .. (r.boss and ("\n" .. Theme.HexColor("textDim", r.boss)) or "")
              end },
            { key = "p1", width = 46, align = "RIGHT", text = function(r)
                  return r.p1 > 0 and ("|c" .. Bis.TIER_HEX.p1 .. L.BIS_ITEM_P1:format(r.p1) .. "|r") or Theme.HexColor("muted", "–")
              end },
        },
        isSelected = function(r) return r.id == state.item end,
        onEnter = function(line, r) ns.Items.ShowTooltip(line, "item:" .. r.id) end,
        onClick = function(r)
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                local link = Items.Link("item:" .. r.id)
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                return
            end
            state.item = r.id
            tab.Refresh()
        end,
    })
    tab.items:SetPoint("TOPLEFT", 4, -60)
    tab.items:SetPoint("BOTTOMRIGHT", -4, 4)
    tab.items:SetEmptyText(L.BIS_NO_ITEMS)

    -- right: suggestions
    local right = UI.Panel(tab, "panel", "borderDim")
    tab.suggHead = UI.Text(right, 13, "text", "LEFT", nil, true)
    tab.suggHead:SetPoint("TOPLEFT", 14, -12)
    tab.suggDone = UI.Button(right, L.BIS_SUG_SHOW_DONE, 110, 22, function() state.showDone = not state.showDone; tab.Refresh() end)
    tab.suggDone:SetPoint("TOPRIGHT", -10, -9)
    tab.suggScroll, tab.suggBody = UI.ScrollArea(right)
    tab.suggScroll:SetPoint("TOPLEFT", 8, -40)
    tab.suggScroll:SetPoint("BOTTOMRIGHT", -8, 8)
    tab.cards = {}
    tab.suggEmpty = UI.Text(right, 11, "muted", "LEFT")
    tab.suggEmpty:SetPoint("TOPLEFT", 14, -44)
    tab.suggEmpty:SetText(L.BIS_SUGGESTIONS_NONE)

    -- middle: the item
    local mid = UI.Panel(tab, "panel", "borderDim")
    tab.icon = UI.ItemIcon(mid, 40)
    tab.icon:SetPoint("TOPLEFT", 14, -14)
    tab.name = UI.Text(mid, 15, "text", "LEFT", nil, true)
    tab.name:SetPoint("TOPLEFT", tab.icon, "TOPRIGHT", 12, -2)
    tab.name:SetPoint("RIGHT", -150, 0)
    tab.name:SetWordWrap(false)
    tab.info = UI.Text(mid, 11, "textDim", "LEFT")
    tab.info:SetPoint("TOPLEFT", tab.icon, "TOPRIGHT", 12, -24)
    tab.info:SetPoint("RIGHT", -14, 0)
    tab.info:SetWordWrap(false)
    tab.ov = UI.Text(mid, 10, "warn", "RIGHT", nil, true)
    tab.ov:SetPoint("TOPRIGHT", -14, -18)
    tab.ov:SetText(L.BIS_OVERRIDE)
    -- the tiers scroll: an item can be on the list of many specs
    tab.midScroll, tab.midBody = UI.ScrollArea(mid)
    tab.midScroll:SetPoint("TOPLEFT", 14, -68)
    tab.midScroll:SetPoint("BOTTOMRIGHT", -8, 44)
    tab.tiers = {}
    for k, t in ipairs(Bis.TIERS) do
        local box = CreateFrame("Frame", nil, tab.midBody)
        box.head = UI.Text(box, 12, "text", "LEFT", nil, true)
        box.head:SetPoint("TOPLEFT", 0, 0)
        box.rows = {}
        function box:Row(j)
            local r = self.rows[j]
            if r then return r end
            r = CreateFrame("Frame", nil, self)
            r:SetHeight(22)
            r:SetPoint("TOPLEFT", 0, -22 - (j - 1) * 22); r:SetPoint("TOPRIGHT", 0, -22 - (j - 1) * 22)
            r.spec = UI.Text(r, 11.5, "text", "LEFT"); r.spec:SetPoint("LEFT", 10, 0); r.spec:SetWidth(120); r.spec:SetWordWrap(false)
            r.state = UI.Text(r, 11, "text", "RIGHT"); r.state:SetPoint("RIGHT", -6, 0); r.state:SetWidth(110); r.state:SetWordWrap(false)
            r.who = UI.Text(r, 11.5, "textDim", "LEFT"); r.who:SetPoint("LEFT", 136, 0); r.who:SetPoint("RIGHT", r.state, "LEFT", -8, 0)
            r.who:SetWordWrap(false)
            self.rows[j] = r
            return r
        end
        box.t = t
        tab.tiers[k] = box
    end
    tab.readOnly = UI.Text(mid, 10, "muted", "LEFT")
    tab.readOnly:SetPoint("BOTTOMLEFT", 14, 12)
    tab.readOnly:SetPoint("BOTTOMRIGHT", -14, 12)
    tab.readOnly:SetWordWrap(true)
    tab.readOnly:SetText(L.BIS_READ_ONLY)
    tab.pick = UI.Text(mid, 12, "muted", "CENTER")
    tab.pick:SetPoint("CENTER")

    -- items or specs: "BiS per spec" is a character sheet of one spec's list,
    -- picked with class and spec icons on top
    local function modeChip(text, mode)
        local b = UI.Button(tab, text, 130, 28, function() state.mode = mode; tab.Refresh() end)
        b:SetFrameLevel(tab:GetFrameLevel() + 10)
        return b
    end
    tab.modeSpecs = modeChip(L.BIS_MODE_SPECS, "specs")
    tab.modeItems = modeChip(L.BIS_MODE_ITEMS, "items")
    -- officers: the suggestions inbox as a view of its own (whole width)
    tab.modeSugg = modeChip(L.BIS_MODE_SUGG, "sugg")

    local sv = CreateFrame("Frame", nil, tab)
    sv:SetAllPoints()
    sv:Hide()
    tab.specView = sv
    -- class icons, then the specs of the class
    sv.classes, sv.specBtns = {}, {}
    for k, class in ipairs(CLASSES) do
        local b = UI.Button(sv, "", 30, 30, function()
            state.specClass = class
            local first = classSpecs(class)[1]
            if first then state.spec = first end
            tab.Refresh()
        end)
        b:SetSize(30, 30)
        b.ico = b:CreateTexture(nil, "ARTWORK")
        b.ico:SetPoint("TOPLEFT", 4, -4); b.ico:SetPoint("BOTTOMRIGHT", -4, 4)
        ns.SetClassIcon(b.ico, class)
        b.class = class
        b.tipTitle = (LOCALIZED_CLASS_NAMES_MALE or {})[class] or class
        b.tip = L.BIS_CLASS_TIP
        sv.classes[k] = b
    end
    for k = 1, 5 do
        local b = UI.Button(sv, "", 130, 28, function(self) if self.spec then state.spec = self.spec; tab.Refresh() end end)
        sv.specBtns[k] = b
    end
    -- the sheet (it scrolls in a low window) and, on the right, the clicked slot's list
    sv.scroll, sv.body = UI.ScrollArea(sv)
    sv.pane = ns.MyBis.NewPane(sv.body, {
        onClick = function(b) state.specSlot = b.id; tab.Refresh() end,
        selected = function(id) return state.specSlot == id end,
    })
    sv.pane:SetPoint("TOPLEFT", 0, 0)
    sv.pane.head = UI.Text(sv.pane, 15, "text", "LEFT", nil, true)
    sv.pane.head:SetPoint("TOPLEFT", 16, -14)
    sv.pane.sub = UI.Text(sv.pane, 10.5, "textDim", "LEFT")
    sv.pane.sub:SetPoint("TOPLEFT", 16, -34)
    sv.pane.empty = UI.Text(sv.pane, 12, "muted", "CENTER")
    sv.pane.empty:SetPoint("CENTER")
    sv.side = UI.Panel(sv, "panel", "borderDim")
    sv.side:SetPoint("TOPLEFT", sv.scroll, "TOPRIGHT", 12, 0)
    sv.side:SetPoint("BOTTOMRIGHT", 0, 0)
    sv.side.cap = UI.Text(sv.side, 10, "textDim", "LEFT", nil, true)
    sv.side.cap:SetPoint("TOPLEFT", 16, -16)
    tab.specTable = UI.List(sv.side, {
        rowHeight = 40, noSort = true,
        columns = {
            { key = "p", title = L.BIS_MY_COL_PRIO, width = 40, text = function(r) return Bis.TierText(r.tier) end },
            { key = "item", title = L.BIS_COL_ITEM, flex = true, icon = function(r) return Items.Icon(r.e.i) end,
              text = function(r)
                  local boss, raid = Bis.Source(r.e.i)
                  local from = (raid and boss) and (boss .. " · " .. raid) or (boss or raid or "")
                  local ench = ns.Enchants.Line(state.spec, r.e)
                  local sub = (ench or "") .. (from ~= "" and Theme.HexColor("textDim", (ench and " · " or "") .. from) or "")
                  return itemText(r.e.i) .. (sub ~= "" and ("\n" .. sub) or "")
              end },
            { key = "d", title = L.BIS_MY_COL_VS, width = 52, align = "CENTER",
              text = function(r) return Theme.HexColor(r.e.a and "textDim" or "good", Bis.DeltaText(r.e)) end },
        },
        rowMark = function(r) if not r.e.a then return "good", 0.06 end end,
        onEnter = function(line, r) Items.ShowTooltip(line, "item:" .. r.e.i); ns.Enchants.AddTip(state.spec, r.e) end,
        onClick = function(r, button)
            if button == "RightButton" then ns.Enchants.Menu(state.spec, r.e); return end
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                local link = Items.Link("item:" .. r.e.i)
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                return
            end
            -- to the item: who else wants it
            state.mode, state.item = "items", r.e.i
            tab.Refresh()
        end,
    })
    tab.specTable:SetPoint("TOPLEFT", 6, -36)
    tab.specTable:SetPoint("BOTTOMRIGHT", -6, 30)
    tab.specTable:SetEmptyText(L.BIS_PICK_SPEC)
    sv.side.hint = UI.Text(sv.side, 10, "muted", "LEFT")
    sv.side.hint:SetPoint("BOTTOMLEFT", 16, 10)
    sv.side.hint:SetPoint("BOTTOMRIGHT", -16, 10)
    sv.side.hint:SetText(L.BIS_SPEC_HINT)

    -- where everything goes: numbers, then one row with the views (in "BiS per spec" also
    -- the classes and specs, on rows of their own where the window is narrow), then the panels
    local PANE_MIN = 470   -- the sheet needs this height; lower windows scroll it
    function tab.Layout()
        local w, h = tab:GetWidth() or 0, tab:GetHeight() or 0
        if w < 200 or h < 100 then return end
        local compact = h < 600
        for _, c in ipairs({ tab.k1, tab.k2, tab.k3 }) do c:Compact(compact) end
        tab.exchange:ClearAllPoints(); tab.gear:ClearAllPoints()
        local side = 210
        if compact then
            tab.exchange:SetHeight(22); tab.gear:SetHeight(22)
            tab.exchange:SetPoint("TOPRIGHT", 0, 0)
            tab.gear:SetPoint("TOPRIGHT", tab.exchange, "BOTTOMRIGHT", 0, -2)
        else
            tab.exchange:SetHeight(30); tab.gear:SetHeight(30)
            tab.exchange:SetPoint("TOPRIGHT", 0, -3)
            tab.gear:SetPoint("TOPRIGHT", tab.exchange, "BOTTOMRIGHT", 0, -8)
        end
        local cw = math.floor((w - side - 16 - 24) / 3)
        tab.k1:SetWidth(cw); tab.k2:SetWidth(cw); tab.k3:SetWidth(cw)

        local x, y = 0, compact and 56 or 86
        local function put(b, bx, dy) b:ClearAllPoints(); b:SetPoint("TOPLEFT", bx, -(y + (dy or 0))) end
        for _, b in ipairs({ tab.modeSpecs, tab.modeItems, tab.modeSugg }) do
            b:SetWidth(w < 780 and 110 or 130)
            if b:IsShown() then put(b, x, 1); x = x + b:GetWidth() + 6 end
        end
        if state.mode == "specs" then
            local need = #sv.classes * 34
            if x + 10 + need > w then x, y = 0, y + 36 else x = x + 10 end
            for _, b in ipairs(sv.classes) do put(b, x); x = x + 34 end
            need = 0
            for _, b in ipairs(sv.specBtns) do if b:IsShown() then need = need + b:GetWidth() + 6 end end
            if x + 10 + need > w then x, y = 0, y + 36 else x = x + 10 end
            for _, b in ipairs(sv.specBtns) do
                if b:IsShown() then put(b, x, 1); x = x + b:GetWidth() + 6 end
            end
        end
        y = y + 38

        left:ClearAllPoints(); mid:ClearAllPoints(); right:ClearAllPoints()
        left:SetPoint("TOPLEFT", 0, -y); left:SetPoint("BOTTOMLEFT", 0, 0)
        mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
        -- beside an item the inbox only shows where there is plenty of room (it has its own view)
        tab.wide = w >= 1250
        if state.mode == "sugg" then
            right:SetPoint("TOPLEFT", 0, -y); right:SetPoint("BOTTOMRIGHT", 0, 0)
        else
            right:SetPoint("TOPRIGHT", 0, -y); right:SetPoint("BOTTOMRIGHT", 0, 0); right:SetWidth(330)
        end
        if state.mode == "items" and tab.wide and Bis.MayImport() then
            mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -12, 0)
        else
            mid:SetPoint("BOTTOMRIGHT", 0, 0)
        end

        sv.scroll:ClearAllPoints()
        sv.scroll:SetPoint("TOPLEFT", 0, -y); sv.scroll:SetPoint("BOTTOMLEFT", 0, 0)
        local pw, ph = math.floor(w * 0.6), h - y
        sv.scroll:SetWidth(pw)
        local full = math.max(PANE_MIN, ph)
        sv.pane:SetSize(full > ph and pw - 12 or pw, full)
        sv.body:SetHeight(full)
        ns.MyBis.LayoutPane(sv.pane, 56)
        if sv.scroll.UpdateBar then sv.scroll.UpdateBar() end
        if tab.midScroll.UpdateBar then tab.midScroll.UpdateBar() end
    end
    tab:SetScript("OnSizeChanged", function(_, w)
        if not tab:IsShown() then return end
        tab.Layout()
        -- (shorter slot texts, the inbox beside an item: these change with the width)
        local step = (w or 0) < 950 and 1 or ((w or 0) < 1250 and 2 or 3)
        if tab.step and tab.step ~= step then ns.Debounce("bis-tab", 0.2, tab.Refresh) end
        tab.step = step
    end)

    -- one suggestion card
    local function card(k)
        local c = tab.cards[k]
        if c then return c end
        c = CreateFrame("Frame", nil, tab.suggBody, "BackdropTemplate")
        UI.Round(c, 3, true)
        UI.Skin(c, "row", "row")
        c:SetHeight(112)
        c.who = UI.Text(c, 11.5, "text", "LEFT"); c.who:SetPoint("TOPLEFT", 10, -9); c.who:SetPoint("RIGHT", -10, 0); c.who:SetWordWrap(false)
        c.what = UI.Text(c, 11, "text", "LEFT"); c.what:SetPoint("TOPLEFT", 10, -27); c.what:SetPoint("RIGHT", -10, 0)
        c.what:SetWordWrap(true); c.what:SetHeight(28); c.what:SetJustifyV("TOP")
        c.why = UI.Text(c, 10.5, "textDim", "LEFT"); c.why:SetPoint("TOPLEFT", 10, -56); c.why:SetPoint("RIGHT", -10, 0); c.why:SetWordWrap(false)
        c.copy = UI.Button(c, L.BIS_SUG_COPY, 120, 22, function(self)
            local x = self:GetParent().x
            if x then ns.Share.ShowText(L.BIS_SUG_COPY_TITLE, L.BIS_SUG_COPY_HINT, Bis.SuggestionText(x)) end
        end)
        c.copy:SetPoint("BOTTOMLEFT", 10, 9)
        c.done = UI.Button(c, L.BIS_SUG_DONE, 60, 22, function(self)
            local x = self:GetParent().x
            if x then Bis.SetSuggestionState(x.id, x.st == "open" and "done" or "open") end
        end)
        c.done:SetPoint("LEFT", c.copy, "RIGHT", 6, 0)
        c.whisper = UI.Button(c, L.BIS_SUG_WHISPER, 70, 22, function(self)
            local x = self:GetParent().x
            if x and ChatFrame_SendTell then ChatFrame_SendTell(Names.Display(x.author)) end
        end)
        c.whisper:SetPoint("LEFT", c.done, "RIGHT", 6, 0)
        tab.cards[k] = c
        return c
    end

    -- BiS per spec: class and spec buttons, the sheet, the clicked slot's list
    function tab.DrawSpec(d)
        local sv = tab.specView
        if not state.spec or not (d and d.lists[state.spec]) then
            local mine = Bis.SpecOf and (Bis.SpecOf(Names.Me())) or nil
            state.spec = (d and mine and d.lists[mine]) and mine or nil
            if not state.spec then
                for _, c in ipairs(CLASSES) do local s = classSpecs(c)[1]; if s then state.spec = s; break end end
            end
        end
        local spec = state.spec
        local info = spec and Bis.SpecInfo(spec)
        state.specClass = info and info.class or state.specClass
        for _, b in ipairs(sv.classes) do
            local any = classSpecs(b.class)[1] ~= nil
            b:SetEnabled(any)
            b:SetAlpha(any and 1 or 0.35)
            if b.SetBackdropBorderColor then b:SetBackdropBorderColor(Theme.Color(b.class == state.specClass and "accent" or "border")) end
        end
        local specs = state.specClass and classSpecs(state.specClass) or {}
        for k, b in ipairs(sv.specBtns) do
            local s = specs[k]
            b.spec = s
            b:SetShown(s ~= nil)
            if s then
                b:SetText(specIcon(s, 16) .. "  " .. Bis.SpecName(s))
                b:SetWidth(math.max(110, (b.label and b.label:GetStringWidth() or 90) + 32))
                if b.SetBackdropBorderColor then b:SetBackdropBorderColor(Theme.Color(s == spec and "accent" or "border")) end
            end
        end
        local pane = sv.pane
        local has = spec and d and d.lists[spec] and #d.lists[spec] > 0
        pane.empty:SetShown(not has)
        pane.empty:SetText(d and L.BIS_PICK_SPEC or L.BIS_NO_ITEMS)
        pane.model:SetShown(has or false)
        pane.Each(function(b) b:SetShown(has or false) end)
        sv.side:SetShown(has or false)
        if not has then pane.head:SetText(""); pane.sub:SetText(""); return end
        pane.head:SetText(specIcon(spec, 18) .. "  |c" .. Bis.SpecHex(spec) .. Bis.SpecName(spec, true) .. "|r")
        pane.sub:SetText(L.BIS_SPEC_SUB:format(d.phaseName or d.phase or "?", d.rev or 0, info and info.weight or 1))
        -- the sheet: the spec's BiS in every slot, the spec's icon in the middle
        pane.Each(function(b)
            local st = ns.MyBis.SlotState(spec, {}, b.id)
            st.plain = true
            st.short = (tab:GetWidth() or 0) < 950
            st.alts = 0
            for _, e in ipairs(st.entries) do if e.a then st.alts = st.alts + 1 end end
            b:Set(st)
        end)
        if pane.model.ShowPicture then
            pane.model.ShowPicture(Bis.SpecIconFile(spec), "|c" .. Bis.SpecHex(spec) .. Bis.SpecName(spec, true) .. "|r", info and info.class)
        end
        -- the slot: BiS and every alternative
        state.specSlot = state.specSlot or 15
        local slotName = ns.MyBis.SlotName(state.specSlot)
        sv.side.cap:SetText(ns.Upper(slotName .. " · " .. Bis.SpecName(spec, true)))
        local rows = {}
        for _, e in ipairs(ns.MyBis.SlotEntries(spec, state.specSlot)) do
            rows[#rows + 1] = { key = tostring(e.i), e = e, tier = Bis.TierFor(e.i, spec) }
        end
        tab.specTable:SetRows(rows)
    end

    function tab.Refresh()
        if not tab:IsShown() then return end
        local d = Bis.Data()
        local may = Bis.MayImport()
        -- lists
        if d then
            tab.k1.big:SetText(L.BIS_PHASE_V:format(d.phaseName or d.phase or "?", d.rev or 0))
            tab.k1.sub:SetText(L.BIS_FROM_WEB:format(Bis.When(d.ex), Names.Display(d.by or "?")))
        else
            tab.k1.big:SetText(Theme.HexColor("muted", L.BIS_NONE_YET))
            tab.k1.sub:SetText(L.BIS_NONE_YET_TIP)
        end
        -- in the guild: who answered the login question with which version (two weeks)
        local have, total, older = 0, 0, 0
        local cut = ns.Now() - 14 * 86400
        for _, x in pairs(seen()) do
            if (x.t or 0) >= cut then
                total = total + 1
                if d and x.rev == d.rev then have = have + 1 elseif d then older = older + 1 end
            end
        end
        tab.k2.big:SetText(d and L.BIS_K_GUILD_SUM:format(have, total) or Theme.HexColor("muted", "–"))
        tab.k2.sub:SetText(not d and L.BIS_NONE_YET or (older > 0 and L.BIS_K_GUILD_SUB:format(older) or L.BIS_K_GUILD_SUB_OK))
        -- the raid tonight
        local raiders = group()
        if #raiders > 0 then
            local bis, slots, noSpec = 0, 0, 0
            for _, r in ipairs(raiders) do
                local set = Bis.Specs()[Names.Key(r.key) or ""]
                if not set then noSpec = noSpec + 1 end
                if r.spec and r.gear and Bis.HasList(r.spec) and ns.MyBis then
                    for _, id in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }) do
                        local st = ns.MyBis.SlotState(r.spec, r.gear, id)
                        if #st.entries > 0 then
                            slots = slots + 1
                            if st.kind == "bis" then bis = bis + 1 end
                        end
                    end
                end
            end
            tab.k3.big:SetText(L.BIS_K_RAID_SUM:format(slots > 0 and math.floor(100 * bis / slots + 0.5) or 0))
            tab.k3.sub:SetText(L.BIS_K_RAID_SUB:format(#raiders, noSpec))
        else
            tab.k3.big:SetText(Theme.HexColor("muted", "–"))
            tab.k3.sub:SetText(L.BIS_K_RAID_NONE)
        end
        local old, none = Council.RaidGearStatus()
        local stale = (old or 0) + (none or 0)
        tab.gear:SetText(stale > 0 and L.BIS_GEAR_OLD:format(stale) or L.BIS_GEAR_OK)
        tab.gear:SetEnabled(stale > 0)
        tab.gear:SetShown(#raiders > 0)
        tab.exchange:SetShown(true)
        tab.raidBtn:SetText(((state.raid == false and L.BIS_NOT_RAID) or state.raid or L.BIS_ALL_ITEMS) .. " " .. UI.Glyph("chevron-down", "textDim", 9))

        -- the view: only what is on screen is worked out
        if state.mode == "sugg" and not may then state.mode = "specs" end
        local mode = state.mode
        local open = may and #Bis.OpenSuggestions() or 0
        tab.modeSugg:SetShown(may)
        tab.modeSugg:SetText(open > 0 and L.BIS_MODE_SUGG_N:format(open) or L.BIS_MODE_SUGG)
        if tab.modeItems.SetBackdropBorderColor then
            tab.modeItems:SetBackdropBorderColor(Theme.Color(mode == "items" and "accent" or "border"))
            tab.modeSpecs:SetBackdropBorderColor(Theme.Color(mode == "specs" and "accent" or "border"))
            tab.modeSugg:SetBackdropBorderColor(Theme.Color(mode == "sugg" and "accent" or (open > 0 and "warn" or "border")))
        end
        tab.specView:SetShown(mode == "specs")
        if mode == "specs" then tab.DrawSpec(d) end
        tab.Layout()
        left:SetShown(mode == "items"); mid:SetShown(mode == "items")
        local inbox = may and (mode == "sugg" or (mode == "items" and tab.wide)) or false
        right:SetShown(inbox)
        if mode == "items" then tab.DrawItems(d, raiders) end
        if inbox then tab.DrawSuggestions(open) end
    end

    -- the item list and the clicked item with the raiders per tier
    function tab.DrawItems(d, raiders)
        local rows = {}
        local counts = #raiders > 0 and Bis.P1Counts(raiders) or nil
        local q = state.search
        for id, it in pairs(d and d.items or {}) do
            local boss, raid = Bis.Source(id)
            local fits = state.raid == nil or (state.raid == false and not Bis.IsRaid(raid)) or (state.raid and raid == state.raid)
            local hit = fits and (q == "" or (boss and boss:lower():find(q, 1, true)) or (plainName(id) or ""):lower():find(q, 1, true))
            if hit then
                rows[#rows + 1] = { key = tostring(id), id = id, boss = boss, raid = raid, p1 = counts and (counts[id] or 0) or (not counts and #(it.p1 or {})) or 0 }
            end
        end
        table.sort(rows, function(a, b)
            if (a.raid or "~") ~= (b.raid or "~") then return (a.raid or "~") < (b.raid or "~") end
            if (a.boss or "~") ~= (b.boss or "~") then return (a.boss or "~") < (b.boss or "~") end
            return a.id < b.id
        end)
        tab.items:SetRows(rows)
        if not state.item and rows[1] then state.item = rows[1].id end

        -- the item
        local id = state.item
        local tiers = id and Bis.ItemTiers(id)
        local showItem = tiers ~= nil
        tab.pick:SetShown(not showItem)
        tab.pick:SetText(d and L.BIS_PICK_ITEM or L.BIS_NO_ITEMS)
        for _, r in ipairs({ tab.icon, tab.name, tab.info }) do r:SetShown(showItem) end
        tab.ov:SetShown(showItem and tiers.ov or false)
        local bw = math.max(1, (tab.midScroll:GetWidth() or 300) - 10)
        local y = 0
        for _, box in ipairs(tab.tiers) do
            local list = showItem and tiers[box.t] or {}
            box:SetShown(showItem and #list > 0)
            if box:IsShown() then
                local rule = box.t == "p1" and L.BIS_RULE_P1 or (box.t == "p2" and L.BIS_RULE_P2 or L.BIS_RULE_P3)
                if tiers.ov then rule = L.BIS_RULE_OV end
                box.head:SetText(Bis.TierText(box.t) .. "  " .. Theme.HexColor("textDim", rule))
                for j, spec in ipairs(list) do
                    local r = box:Row(j)
                    r:Show()
                    r.spec:SetText("|c" .. Bis.SpecHex(spec) .. Bis.SpecName(spec) .. "|r")
                    local names, need, has = {}, 0, 0
                    for _, x in ipairs(raiders) do
                        if x.spec == spec then
                            names[#names + 1] = Names.Display(x.key)
                            local ev = Bis.Evaluate(id, spec, Bis.WornFor(id, spec, x.gear))
                            if ev and (ev.status == "has" or ev.status == "better") then has = has + 1 else need = need + 1 end
                        end
                    end
                    r.who:SetText(#names > 0 and table.concat(names, ", ") or Theme.HexColor("muted", L.BIS_NOBODY))
                    if #names == 0 then r.state:SetText("")
                    elseif need == 0 then r.state:SetText(Theme.HexColor("good", L.BIS_STATUS_HAS))
                    elseif need == 1 then r.state:SetText(L.BIS_STATUS_NEED)
                    elseif need == 2 then r.state:SetText(L.BIS_STATUS_BOTH)
                    else r.state:SetText(L.BIS_STATUS_ALL:format(need)) end
                end
                for j = #list + 1, #box.rows do box.rows[j]:Hide() end
                box:ClearAllPoints()
                box:SetPoint("TOPLEFT", 0, -y); box:SetSize(bw, 22 + #list * 22)
                y = y + 22 + #list * 22 + 14
            end
        end
        tab.midBody:SetHeight(math.max(1, y))
        -- another item starts at the top again
        if tab.midItem ~= id then tab.midItem = id; tab.midScroll:SetVerticalScroll(0) end
        if tab.midScroll.UpdateBar then tab.midScroll.UpdateBar() end
        if showItem then
            tab.icon:SetItem("item:" .. id)
            tab.name:SetText(itemText(id))
            local info = Items.Info(id)
            local boss, raid = Bis.Source(id)
            local slot = info and info.equipLoc and _G[info.equipLoc]
            local parts = {}
            for _, v in ipairs({ slot or "", boss or "", raid or "" }) do if v ~= "" then parts[#parts + 1] = v end end
            tab.info:SetText(table.concat(parts, " · "))
        end
    end

    -- suggestions (officers and council)
    function tab.DrawSuggestions(open)
        local list = Bis.OpenSuggestions(state.showDone)
        tab.suggHead:SetText(L.BIS_SUGGESTIONS .. (open > 0 and Theme.HexColor("warn", " " .. L.BIS_SUGGESTIONS_NEW:format(open)) or ""))
        tab.suggEmpty:SetShown(#list == 0)
        local cy = 0
        for k, x in ipairs(list) do
            local c = card(k)
            c.x = x
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, cy); c:SetPoint("TOPRIGHT", tab.suggScroll, "TOPRIGHT", -10, cy)
            c.who:SetText(ns.ColorName(Names.Display(x.author), x.class) .. Theme.HexColor("textDim", " · " .. Bis.SpecName(x.spec) .. " · " .. Bis.Ago(x.t)))
            local function nm(i) return i and ((Items.NameText(i)) or ("#" .. i)) or "" end
            local kind = ({ bis = L.BIS_SUG_AS_BIS, alt = L.BIS_SUG_AS_ALT, order = L.BIS_SUG_ORDER, new = L.BIS_SUG_NEW })[x.kind] or ""
            local what = (x.slot or "") .. ": " .. Theme.HexColor("accent", nm(x.item)) .. " " .. Theme.HexColor("textDim", kind)
            if x.replaces then what = what .. Theme.HexColor("textDim", " · " .. L.BIS_SUG_INSTEAD:format(nm(x.replaces))) end
            if x.kind == "order" and x.order then
                local names = {}
                for j, i in ipairs(x.order) do if j <= 4 then names[#names + 1] = nm(i) end end
                what = (x.slot or "") .. ": " .. table.concat(names, " > ")
            end
            c.what:SetText(what)
            c.why:SetText(x.note and ("\"" .. x.note .. "\"") or "")
            c.done:SetText(x.st == "open" and L.BIS_SUG_DONE or (x.st == "done" and Theme.HexColor("good", L.BIS_MY_DONE) or L.BIS_MY_DISMISSED))
            c:SetAlpha(x.st == "open" and 1 or 0.6)
            c:Show()
            cy = cy - 120
        end
        for k = #list + 1, #tab.cards do tab.cards[k]:Hide() end
        tab.suggBody:SetHeight(math.max(1, -cy))
        tab.suggBody:SetWidth(math.max(1, (tab.suggScroll:GetWidth() or 300) - 10))
        if tab.suggScroll.UpdateBar then tab.suggScroll.UpdateBar() end
    end
    -- (the page refreshes the tab when it opens and when item data arrives)
    ns.On("LG_BIS", function() shipped = nil; if tab:IsShown() then ns.Debounce("bis-tab", 0.3, tab.Refresh) end end)
    tab.SearchHits = function() return 0 end
    tab.SearchApply = function() end
    ns.CouncilTabs.bisTab = tab
    return tab
end
