-- "Profiles & Presets": its own entry at the top of the menu (after Patch
-- notes) with five tabs – Profiles, Presets, Visibility, Backups, Share & Export.
-- Look: action cards with an accent top line, boxes with a title and a grey
-- line, tables with a bold name and a description under it.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local P = ns.Profiles

local GAP, PAD = 12, 16

---------------------------------------------------------------------------
-- Kit
---------------------------------------------------------------------------
local Kit = {}
ns.PPKit = Kit

-- a page that stacks blocks and scrolls; block = { frame, height = function(w) }
function Kit.Stack(content)
    local scroll, body = UI.ScrollArea(content)
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    local st = { scroll = scroll, body = body, blocks = {} }
    function st:Add(frame, height)
        frame:SetParent(body)
        self.blocks[#self.blocks + 1] = { frame = frame, height = height }
        return frame
    end
    function st:Layout()
        local w = math.floor(scroll:GetWidth() or 0)
        if w < 50 then return end
        local y = 0
        for _, b in ipairs(self.blocks) do
            local f = b.frame
            if f:IsShown() then
                local h = math.ceil(b.height(w) or 0)
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
                f:SetSize(w, h)
                if f.Place then f:Place(w, h) end
                y = y + h + GAP
            end
        end
        body:SetSize(w, math.max(1, y))
        if scroll.UpdateBar then scroll.UpdateBar() end
    end
    scroll:HookScript("OnSizeChanged", function() st:Layout() end)
    return st
end

function Kit.Box(parent)
    local f = UI.Panel(parent, "panel", "borderDim")
    UI.Round(f, 3)
    return f
end

function Kit.Title(parent, text, size)
    local t = UI.Text(parent, size or 13, "text", "LEFT", nil, true)
    t:SetText(text or "")
    return t
end
function Kit.Desc(parent, text, size)
    local t = UI.Text(parent, size or 10.5, "muted")
    t:SetText(text or "")
    return t
end

-- an action card: icon, title, one line; the accent line on top
function Kit.Card(parent, icon, title, desc, onClick)
    local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Skin(c, "panel", "borderDim")
    UI.Round(c, 3)
    c.top = UI.Fill(c, "accent", "ARTWORK")
    c.top:SetPoint("TOPLEFT", 1, -1); c.top:SetPoint("TOPRIGHT", -1, -1); c.top:SetHeight(2); c.top:SetAlpha(0.6)
    c.icon = UI.Icon(c, icon, 20, "accent")
    c.icon:SetPoint("LEFT", 18, 0)
    c.title = Kit.Title(c, title, 12.5)
    c.title:SetPoint("BOTTOMLEFT", c, "LEFT", 50, 1)
    c.title:SetPoint("BOTTOMRIGHT", c, "RIGHT", -10, 1)
    c.desc = Kit.Desc(c, desc, 10.5)
    c.desc:SetPoint("TOPLEFT", c, "LEFT", 50, -2)
    c.desc:SetPoint("TOPRIGHT", c, "RIGHT", -10, -2)
    c.hl = UI.Fill(c, "hover", "HIGHLIGHT"); c.hl:SetAllPoints()
    c:SetScript("OnClick", function() if onClick then ns.Safe(onClick) end end)
    return c
end

-- a check box (square, accent when on)
function Kit.Check(parent, get, set, size)
    size = size or 14
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(size, size)
    UI.Skin(b, "input", "border")
    b.mark = UI.Icon(b, "check", size - 2, "bg")
    b.mark:SetPoint("CENTER")
    function b:Refresh()
        local on = get() and true or false
        local enabled = not self.off
        if on and enabled then
            self:SetBackdropColor(Theme.Color("accent")); self:SetBackdropBorderColor(Theme.Color("accent"))
        else
            self:SetBackdropColor(Theme.Color("input")); self:SetBackdropBorderColor(Theme.Color("border"))
        end
        self.mark:SetShown(on and enabled)
        self:SetAlpha(enabled and 1 or 0.4)
    end
    b:SetScript("OnClick", function(self) if self.off then return end; set(not get()); self:Refresh() end)
    b:Refresh()
    return b
end

-- a small tag ("ON" / "OFF" / "NEW BAR")
local TAG_COLOR = { on = "accent", off = "muted", new = "warn" }
function Kit.Tag(parent)
    local t = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(t, 3)
    t:SetHeight(16)
    t.text = UI.Text(t, 9.5, "text", "CENTER", nil, true)
    t.text:SetPoint("CENTER")
    function t:Set(state)
        local role = TAG_COLOR[state] or "muted"
        self.text:SetText(ns.Upper(L["PP_TAG_" .. state:upper()] or state))
        self.text:SetTextColor(Theme.Color(role))
        local r, g, b = Theme.Color(role)
        self:SetBackdropColor(r, g, b, state == "off" and 0.08 or 0.15)
        self:SetBackdropBorderColor(r, g, b, 0)
        self:SetWidth(math.ceil((self.text:GetStringWidth() or 20) + 14))
    end
    return t
end

-- table columns: { { width } … } – width nil = shares the rest
function Kit.Columns(cols, w, x0)
    local fixed, flex = 0, 0
    for _, c in ipairs(cols) do if c[1] then fixed = fixed + c[1] else flex = flex + 1 end end
    local rest = math.max(40, (w - fixed) / math.max(1, flex))
    local out, x = {}, x0 or 0
    for i, c in ipairs(cols) do
        local cw = c[1] or rest
        out[i] = { x = x, w = cw }
        x = x + cw
    end
    return out
end

local function when(t) return P.When(t) end

---------------------------------------------------------------------------
-- Tab 1: Profiles
---------------------------------------------------------------------------
local PROFILE_COLS = { { nil }, { 130 }, { 170 }, { 104 } }

UI.AddPage("profiles", L.PAGE_PP, 2.5, function(content, page)
    local st = Kit.Stack(content)
    local refresh

    -- cards
    local cards = CreateFrame("Frame")
    cards.list = {
        Kit.Card(cards, "arrow-down-left", L.PP_CARD_IMPORT, L.PP_CARD_IMPORT_TEXT, function() ns.Window.Show("share") end),
        Kit.Card(cards, "layers", L.PP_CARD_PRESETS, L.PP_CARD_PRESETS_TEXT, function() ns.Window.Show("presets") end),
        Kit.Card(cards, "rotate-ccw", L.PP_CARD_BACKUPS, L.PP_CARD_BACKUPS_TEXT, function() ns.Window.Show("backups") end),
    }
    function cards:Place(w, h)
        local n = #self.list
        local cw = (w - (n - 1) * GAP) / n
        for i, c in ipairs(self.list) do
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", (i - 1) * (cw + GAP), 0); c:SetSize(cw, h)
        end
    end
    st:Add(cards, function() return 56 end)

    -- active profile, switch automatically, new profile
    local bar = Kit.Box(content)
    local function label(text, accent)
        local t = UI.Text(bar, 11, accent and "accent" or "text", "LEFT", nil, true)
        t:SetText(text)
        return t
    end
    bar.l1, bar.l2, bar.l3 = label(L.PP_ACTIVE, true), label(L.PROF_SEC_AUTO), label(L.PROF_NEW)
    bar.active = UI.Dropdown(bar, 200, function()
        local out = {}
        for _, n in ipairs(P.Names()) do out[#out + 1] = { value = n, text = n } end
        return out
    end, function() return P.Active() end, function(v) P.Switch(v); refresh() end)
    bar.auto = UI.Button(bar, "", 200, 26, function(self)
        local A = function() return P.Store().auto end
        local function items()
            local out = { { value = "", text = L.PROF_NO_CHANGE } }
            for _, n in ipairs(P.Names()) do out[#out + 1] = { value = n, text = n } end
            return out
        end
        UI.Popover(self, L.PROF_SEC_AUTO, function(api)
            api:Toggle(L.PROF_AUTO_ON, function() return A().on end, function(v) A().on = v; P.Auto() end)
            for _, k in ipairs({ "solo", "party", "raid", "healer", "tank", "damage" }) do
                api:Dropdown(L["PROF_AUTO_" .. k:upper()], items, function() return A()[k] or "" end,
                    function(v) A()[k] = (v ~= "" and v) or nil; P.Auto() end)
            end
        end, function() refresh() end)
    end)
    bar.new = UI.Button(bar, L.PP_CREATE_NEW, 100, 26, function()
        ns.Share.Prompt(L.PROF_NEW, L.PROF_NAME_HINT, L.PROF_CREATE, function(text)
            local n = P.New(text ~= "" and text or nil)
            ns.Print(L.PROF_CREATED:format(n)); refresh(); return true
        end, P.FreeName())
    end)
    bar.copy = UI.Button(bar, L.PP_COPY_ACTIVE, 100, 26, function()
        local n = P.New(P.Active() .. " " .. L.PROF_COPY_SUFFIX, P.Active())
        ns.Print(L.PROF_CREATED:format(n)); refresh()
    end)
    function bar:Place(w, h)
        local inner = w - 2 * 24
        local cw = (inner - 2 * 24) / 3
        local x = 24
        for i, l in ipairs({ self.l1, self.l2, self.l3 }) do
            l:ClearAllPoints(); l:SetPoint("TOPLEFT", x + (i - 1) * (cw + 24), -16)
        end
        self.active:ClearAllPoints(); self.active:SetPoint("TOPLEFT", x, -34); self.active:SetWidth(cw)
        self.auto:ClearAllPoints(); self.auto:SetPoint("TOPLEFT", x + cw + 24, -34); self.auto:SetWidth(cw)
        local bw = (cw - 8) / 2
        self.new:ClearAllPoints(); self.new:SetPoint("TOPLEFT", x + 2 * (cw + 24), -34); self.new:SetWidth(bw)
        self.copy:ClearAllPoints(); self.copy:SetPoint("LEFT", self.new, "RIGHT", 8, 0); self.copy:SetWidth(bw)
        if self.active.Layout then self.active:Layout() end
    end
    st:Add(bar, function() return 76 end)

    -- my profiles
    local list = Kit.Box(content)
    list.title = Kit.Title(list, L.PP_MY_PROFILES, 13)
    list.title:SetPoint("TOPLEFT", 20, -16)
    list.desc = Kit.Desc(list, L.PP_MY_PROFILES_TEXT)
    list.desc:SetPoint("TOPLEFT", 20, -34)
    list.count = UI.Text(list, 10.5, "textDim", "RIGHT")
    list.count:SetPoint("TOPRIGHT", -20, -18)
    list.head = {}
    for i, key in ipairs({ "PP_COL_PROFILE", "PROF_COL_USED", "PROF_COL_AUTO", "PP_COL_ACTIONS" }) do
        list.head[i] = UI.Text(list, 10, "textDim", i == 4 and "RIGHT" or "LEFT")
        list.head[i]:SetText(L[key])
    end
    list.line = UI.Fill(list, "borderDim", "ARTWORK"); list.line:SetHeight(1)
    list.rows = {}
    list.note = Kit.Desc(list, L.PP_PROFILES_NOTE)
    list.share = UI.Button(list, L.PP_SHARE_PROFILE, 130, 26, function() ns.Window.Show("share") end)
    if UI.AccentButton then UI.AccentButton(list.share) end
    local ROW = 44
    local function rowFor(i)
        local r = list.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, list)
        r:SetHeight(ROW)
        r.sep = UI.Fill(r, "borderDim", "ARTWORK"); r.sep:SetPoint("BOTTOMLEFT"); r.sep:SetPoint("BOTTOMRIGHT"); r.sep:SetHeight(1); r.sep:SetAlpha(0.6)
        r.hl = UI.Fill(r, "hover", "HIGHLIGHT"); r.hl:SetAllPoints()
        r.name = UI.Text(r, 12.5, "text", "LEFT", nil, true)
        r.desc = Kit.Desc(r, "", 10)
        r.used = UI.Text(r, 11, "text")
        r.auto = UI.Text(r, 11, "text")
        local function act(icon, tip, fn, danger)
            local b = UI.IconButton(r, icon, 22, fn, danger)
            b.tip = tip
            return b
        end
        r.del = act("trash-2", L.PROF_DELETE, function()
            if not r.armed or GetTime() - r.armed > 4 then r.armed = GetTime(); ns.Print(L.PROF_DELETE_AGAIN:format(r.profile)); return end
            r.armed = nil
            if P.Delete(r.profile) then ns.Print(L.PROF_DELETED:format(r.profile)) end
            refresh()
        end, true)
        r.copyB = act("copy", L.PROF_COPY, function() local n = P.New(r.profile .. " " .. L.PROF_COPY_SUFFIX, r.profile); ns.Print(L.PROF_CREATED:format(n)); refresh() end)
        r.ren = act("sliders-horizontal", L.PROF_RENAME, function()
            ns.Share.Prompt(L.PROF_RENAME, L.PROF_NAME_HINT, L.PROF_RENAME_DO, function(text)
                if not P.Rename(r.profile, text) then ns.Print(L.PROF_NAME_TAKEN); return false end
                refresh(); return true
            end, r.profile)
        end)
        r.key = act("key-round", L.PROF_KEY_TIP, function() ns.Window.Show("keys") end)
        r:SetScript("OnClick", function(self) P.Switch(self.profile); refresh() end)
        list.rows[i] = r
        return r
    end
    function list:Fill()
        local names, active = P.Names(), P.Active()
        for _, r in ipairs(self.rows) do r:Hide() end
        for i, n in ipairs(names) do
            local r = rowFor(i)
            r.profile = n
            local on = n == active
            r.name:SetText(n)
            r.name:SetTextColor(Theme.Color(on and "accent" or "text"))
            local p = P.Store().list[n]
            local d = on and L.PP_ACTIVE_NOW or ""
            if p and p.preset then d = (d ~= "" and (d .. " · ") or "") .. L.PP_FROM_PRESET:format(L["PRE_" .. p.preset:upper()] or p.preset) end
            if n == P.DEFAULT and d == "" then d = L.PP_DEFAULT_DESC end
            r.desc:SetText(d)
            r.noDesc = d == ""
            local used = P.UsedBy(n)
            local shown = {}
            for k = 1, math.min(2, #used) do shown[#shown + 1] = ns.Names.Display and ns.Names.Display(used[k]) or used[k] end
            r.used:SetText(#used > 2 and L.PROF_CHARS:format(#used) or (#used > 0 and table.concat(shown, ", ") or "–"))
            local slot = P.Slot(n)
            local key = slot and ns.Keys and ns.Keys.Text("PROF" .. slot)
            r.auto:SetText(P.AutoText(n) .. (key and ("  ·  " .. Theme.HexColor("textDim", key)) or ""))
            local own = n ~= P.DEFAULT
            r.ren:SetShown(own); r.del:SetShown(own)
            r:Show()
        end
        self.count:SetText(L.PP_N_PROFILES:format(#names))
    end
    function list:Place(w, h)
        local cols = Kit.Columns(PROFILE_COLS, w - 40, 20)
        for i, t in ipairs(self.head) do
            t:ClearAllPoints()
            if i == 4 then t:SetPoint("TOPRIGHT", -20, -62) else t:SetPoint("TOPLEFT", cols[i].x, -62) end
        end
        self.line:ClearAllPoints(); self.line:SetPoint("TOPLEFT", 20, -78); self.line:SetPoint("TOPRIGHT", -20, -78)
        local y = 79
        for _, r in ipairs(self.rows) do
            if r:IsShown() then
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 20, -y); r:SetPoint("TOPRIGHT", -20, -y)
                r.name:ClearAllPoints(); r.name:SetPoint(r.noDesc and "LEFT" or "BOTTOMLEFT", r, "LEFT", 0, r.noDesc and 0 or 1); r.name:SetWidth(cols[1].w - 10)
                r.desc:ClearAllPoints(); r.desc:SetPoint("TOPLEFT", r, "LEFT", 0, -2); r.desc:SetWidth(cols[1].w - 10)
                r.used:ClearAllPoints(); r.used:SetPoint("LEFT", cols[2].x - 20, 0); r.used:SetWidth(cols[2].w - 8)
                r.auto:ClearAllPoints(); r.auto:SetPoint("LEFT", cols[3].x - 20, 0); r.auto:SetWidth(cols[3].w - 8)
                r.del:ClearAllPoints(); r.del:SetPoint("RIGHT", 0, 0)
                local right = r.del
                if not r.del:IsShown() then right = nil end
                r.copyB:ClearAllPoints()
                if right then r.copyB:SetPoint("RIGHT", right, "LEFT", -2, 0) else r.copyB:SetPoint("RIGHT", 0, 0) end
                r.ren:ClearAllPoints(); r.ren:SetPoint("RIGHT", r.copyB, "LEFT", -2, 0)
                r.key:ClearAllPoints(); r.key:SetPoint("RIGHT", r.ren:IsShown() and r.ren or r.copyB, "LEFT", -2, 0)
                y = y + ROW
            end
        end
        self.note:ClearAllPoints(); self.note:SetPoint("BOTTOMLEFT", 20, 22); self.note:SetPoint("RIGHT", self.share, "LEFT", -12, 0)
        self.share:ClearAllPoints(); self.share:SetPoint("BOTTOMRIGHT", -20, 16)
    end
    st:Add(list, function() return 79 + #P.Names() * ROW + 58 end)

    refresh = function()
        list:Fill()
        bar.active:Refresh()
        bar.auto:SetText(P.Store().auto.on and P.AutoText(P.Active()) or L.PP_AUTO_OFF)
        st:Layout()
    end
    page.OnShow = refresh
    page.Refresh = refresh
    refresh()
end, { section = "top", icon = "layout-grid", group = "profiles", tab = L.PP_TAB_PROFILES })

---------------------------------------------------------------------------
-- Tab 2: Presets
---------------------------------------------------------------------------
local Pre = ns.Presets

UI.AddPage("presets", L.PP_TAB_PRESETS, 2.51, function(content, page)
    local st = Kit.Stack(content)
    local sel = Pre.Settings().key or Pre.TalentRole() or "tank"
    local refresh

    local info = CreateFrame("Frame")
    info.a = Kit.Desc(info, L.PP_PRESETS_INTRO, 11)
    info.a:SetPoint("TOPLEFT"); info.a:SetPoint("TOPRIGHT")
    info.a:SetWordWrap(true)
    info.b = UI.Text(info, 10.5, "textDim")
    info.b:SetPoint("TOPLEFT", info.a, "BOTTOMLEFT", 0, -4)
    st:Add(info, function(w) info.a:SetWidth(w); return (info.a:GetStringHeight() or 14) + 30 end)

    -- the four cards
    local grid = CreateFrame("Frame")
    grid.cards = {}
    for i, key in ipairs(Pre.ORDER) do
        local c = CreateFrame("Button", nil, grid, "BackdropTemplate")
        UI.Skin(c, "panel", "borderDim"); UI.Round(c, 3)
        c.key = key
        c.icon = UI.Icon(c, Pre.ICON[key], 18, "textDim"); c.icon:SetPoint("TOPLEFT", 14, -12)
        c.name = UI.Text(c, 13, "text", "LEFT", nil, true); c.name:SetPoint("LEFT", c.icon, "RIGHT", 9, 0)
        c.name:SetText(L["PRE_" .. key:upper()])
        c.tag = UI.Text(c, 9, "accent", "RIGHT", nil, true); c.tag:SetPoint("TOPRIGHT", -10, -14); c.tag:SetWidth(110)
        c.sub = Kit.Desc(c, L["PRE_SUB_" .. key:upper()], 10)
        c.sub:SetPoint("TOPLEFT", 14, -38); c.sub:SetPoint("TOPRIGHT", -12, -38); c.sub:SetWordWrap(true); c.sub:SetJustifyV("TOP")
        c.hl = UI.Fill(c, "hover", "HIGHLIGHT"); c.hl:SetAllPoints()
        c:SetScript("OnClick", function(self) sel = self.key; refresh() end)
        grid.cards[i] = c
    end
    function grid:Place(w, h)
        local per = w >= 640 and 4 or 2
        local cw = (w - (per - 1) * 10) / per
        for i, c in ipairs(self.cards) do
            local col, row = (i - 1) % per, math.floor((i - 1) / per)
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", col * (cw + 10), -row * 86); c:SetSize(cw, 76)
            c.sub:SetHeight(32)
        end
    end
    st:Add(grid, function(w) return w >= 640 and 76 or 162 end)

    -- what the preset sets  |  extras + last switches
    local two = CreateFrame("Frame")
    local what = Kit.Box(two)
    what.title = Kit.Title(what, "", 13); what.title:SetPoint("TOPLEFT", 20, -16)
    what.link = UI.Button(what, L.PP_VISIBILITY_LINK, 100, 20, function() ns.Window.Show("visibility") end)
    what.link:SetPoint("TOPRIGHT", -16, -12)
    what.line = UI.Fill(what, "borderDim", "ARTWORK"); what.line:SetHeight(1)
    what.line:SetPoint("TOPLEFT", 20, -40); what.line:SetPoint("TOPRIGHT", -20, -40)
    what.rows = {}
    what.save = UI.Button(what, L.PP_SAVE_AS_PROFILE, 150, 26, function()
        ns.Share.Prompt(L.PROF_NEW, L.PROF_NAME_HINT, L.PROF_CREATE, function(text)
            local n = P.New(text ~= "" and text or nil)
            local p = P.Store().list[n]
            if p then p.preset = sel end
            ns.Print(L.PROF_CREATED:format(n)); return true
        end, P.FreeName(L["PRE_" .. sel:upper()]))
    end)
    what.apply = UI.Button(what, "", 150, 26, function() Pre.ShowPreview(sel) end)
    if UI.AccentButton then UI.AccentButton(what.apply) end
    local WROW = 24
    local function wrow(i)
        local r = what.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, what)
        r:SetHeight(WROW)
        r.sep = UI.Fill(r, "borderDim", "ARTWORK"); r.sep:SetPoint("BOTTOMLEFT"); r.sep:SetPoint("BOTTOMRIGHT"); r.sep:SetHeight(1); r.sep:SetAlpha(0.4)
        r.label = UI.Text(r, 11.5, "text"); r.label:SetPoint("LEFT")
        r.tag = Kit.Tag(r); r.tag:SetPoint("RIGHT")
        r.note = UI.Text(r, 10.5, "muted", "RIGHT"); r.note:SetPoint("RIGHT", r.tag, "LEFT", -10, 0)
        what.rows[i] = r
        return r
    end

    local side = CreateFrame("Frame", nil, two)
    local extras = Kit.Box(side)
    extras.title = Kit.Title(extras, L.PP_EXTRAS, 13); extras.title:SetPoint("TOPLEFT", 20, -16)
    extras.line = UI.Fill(extras, "borderDim", "ARTWORK"); extras.line:SetHeight(1)
    extras.line:SetPoint("TOPLEFT", 20, -40); extras.line:SetPoint("TOPRIGHT", -20, -40)
    extras.rows = {}
    for i, k in ipairs({ "suggest", "classExtras", "groupSize" }) do
        local r = CreateFrame("Frame", nil, extras)
        r:SetHeight(42)
        r:SetPoint("TOPLEFT", 20, -(44 + (i - 1) * 42)); r:SetPoint("TOPRIGHT", -20, -(44 + (i - 1) * 42))
        r.t = UI.Text(r, 11.5, "text"); r.t:SetPoint("TOPLEFT", 0, -6); r.t:SetText(L["PP_X_" .. k:upper()])
        r.d = Kit.Desc(r, L["PP_X_" .. k:upper() .. "_TEXT"], 10); r.d:SetPoint("TOPLEFT", 0, -22); r.d:SetPoint("TOPRIGHT", -50, -22)
        UI.FullTextOnHover(r.d)
        r.toggle = UI.Toggle(r, function() return Pre.Settings()[k] end, function(v) Pre.Settings()[k] = v and true or false end)
        r.toggle:SetPoint("RIGHT", 0, 0)
        extras.rows[i] = r
    end
    local last = Kit.Box(side)
    last.title = Kit.Title(last, L.PP_LAST_SWITCHES, 13); last.title:SetPoint("TOPLEFT", 20, -16)
    last.all = UI.Button(last, L.PP_ALL_BACKUPS, 90, 20, function() ns.Window.Show("backups") end)
    last.all:SetPoint("TOPRIGHT", -16, -12)
    last.line = UI.Fill(last, "borderDim", "ARTWORK"); last.line:SetHeight(1)
    last.line:SetPoint("TOPLEFT", 20, -40); last.line:SetPoint("TOPRIGHT", -20, -40)
    last.rows = {}
    for i = 1, 2 do
        local r = CreateFrame("Frame", nil, last)
        r:SetHeight(42)
        r:SetPoint("TOPLEFT", 20, -(44 + (i - 1) * 42)); r:SetPoint("TOPRIGHT", -20, -(44 + (i - 1) * 42))
        r.t = UI.Text(r, 11.5, "text"); r.t:SetPoint("TOPLEFT", 0, -6)
        r.d = Kit.Desc(r, "", 10); r.d:SetPoint("TOPLEFT", 0, -22)
        r.restore = UI.Button(r, L.PROF_RESTORE, 80, 22, function() if r.index then P.FullRestore(r.index); refresh() end end)
        r.restore:SetPoint("RIGHT", 0, 0)
        last.rows[i] = r
    end
    last.none = Kit.Desc(last, L.PP_NO_SWITCHES, 10.5); last.none:SetPoint("TOPLEFT", 20, -52)

    local function rows() return Pre.ROWS[sel] or {} end
    function two:Place(w, h)
        local wide = w >= 720
        local lw = wide and math.floor((w - GAP) * 0.57) or w
        local lh = 52 + #rows() * WROW + 50
        what:ClearAllPoints(); what:SetPoint("TOPLEFT"); what:SetSize(lw, wide and math.max(lh, 300) or lh)
        side:ClearAllPoints()
        if wide then side:SetPoint("TOPLEFT", lw + GAP, 0); side:SetSize(w - lw - GAP, h)
        else side:SetPoint("TOPLEFT", 0, -(lh + GAP)); side:SetSize(w, 300) end
        extras:ClearAllPoints(); extras:SetPoint("TOPLEFT"); extras:SetPoint("TOPRIGHT"); extras:SetHeight(52 + 3 * 42)
        last:ClearAllPoints(); last:SetPoint("TOPLEFT", extras, "BOTTOMLEFT", 0, -GAP); last:SetPoint("TOPRIGHT", extras, "BOTTOMRIGHT", 0, -GAP)
        last:SetHeight(52 + 2 * 42)
        local y = 44
        for i, r in ipairs(what.rows) do
            if r:IsShown() then
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 20, -y); r:SetPoint("TOPRIGHT", -20, -y)
                y = y + WROW
            end
        end
        what.apply:ClearAllPoints(); what.apply:SetPoint("BOTTOMRIGHT", -16, 14)
        what.save:ClearAllPoints(); what.save:SetPoint("RIGHT", what.apply, "LEFT", -8, 0)
    end
    st:Add(two, function(w)
        local lh = 52 + #rows() * WROW + 50
        if w >= 720 then return math.max(lh, 52 + 3 * 42 + GAP + 52 + 2 * 42) end
        return lh + GAP + 52 + 3 * 42 + GAP + 52 + 2 * 42
    end)

    refresh = function()
        local s = Pre.Settings()
        local talent = Pre.TalentRole()
        local lastKey = s.key and L["PRE_" .. s.key:upper()]
        info.b:SetText(L.PP_FROM_TALENTS:format(talent and L["PRE_" .. talent:upper()] or "–")
            .. (lastKey and ("   ·   " .. L.PP_LAST_APPLIED:format(lastKey, when(s.at))) or ""))
        for _, c in ipairs(grid.cards) do
            local on = c.key == sel
            c:SetBackdropBorderColor(Theme.Color(on and "accent" or "borderDim"))
            c.icon:SetVertexColor(Theme.Color(on and "accent" or "textDim"))
            c.tag:SetText(c.key == talent and ns.Upper(L.PP_FROM_TALENTS_TAG) or "")
        end
        what.title:SetText(L.PP_WHAT_SETS:format(L["PRE_" .. sel:upper()]))
        what.apply:SetText(L.PP_APPLY:format(L["PRE_" .. sel:upper()]))
        for _, r in ipairs(what.rows) do r:Hide() end
        for i, row in ipairs(rows()) do
            local r = wrow(i)
            r.label:SetText(L[row[1]] or row[1])
            r.note:SetText(row[3] and (L[row[3]] or row[3]) or "")
            r.tag:Set(row[2])
            r:Show()
        end
        -- the newest preset backups
        local n = 0
        for i, b in ipairs(P.Backups()) do
            if b.kind == "preset" and n < 2 then
                n = n + 1
                local r = last.rows[n]
                r.index = i
                r.t:SetText(b.title or "")
                r.d:SetText(when(b.at) .. "  ·  " .. L.PP_EVERYTHING)
                r:Show()
            end
        end
        for k = n + 1, 2 do last.rows[k]:Hide() end
        last.none:SetShown(n == 0)
        for _, r in ipairs(extras.rows) do r.toggle:Refresh() end
        st:Layout()
    end
    page.OnShow = refresh
    page.Refresh = refresh
    refresh()
end, { section = "settings", icon = "layers", group = "profiles" })

---------------------------------------------------------------------------
-- Tab 3: Visibility
---------------------------------------------------------------------------
local V = ns.Visibility

UI.AddPage("visibility", L.PP_TAB_VISIBILITY, 2.52, function(content, page)
    local st = Kit.Stack(content)
    local refresh

    local top = CreateFrame("Frame")
    top.text = Kit.Desc(top, L.PP_VIS_INTRO, 11)
    top.text:SetPoint("LEFT"); top.text:SetWordWrap(true)
    top.all = UI.Button(top, L.PP_VIS_ALL, 170, 24, function()
        for _, e in ipairs(V.Elements()) do V.SetAll(e.id, true, true, true, "any", false) end
        refresh()
    end)
    top.preset = UI.Button(top, "", 170, 24, function()
        local key = Pre.Settings().key
        if not key then ns.Print(L.PP_VIS_NO_PRESET); return end
        Pre.ResetVisibility(key)
        refresh()
    end)
    function top:Place(w, h)
        self.all:ClearAllPoints(); self.all:SetPoint("RIGHT", 0, 0)
        self.preset:ClearAllPoints(); self.preset:SetPoint("RIGHT", self.all, "LEFT", -8, 0)
        self.text:SetPoint("RIGHT", self.preset, "LEFT", -12, 0)
    end
    st:Add(top, function() return 30 end)

    local tbl = Kit.Box(content)
    tbl.head = {}
    for i, k in ipairs({ "PP_VIS_ELEMENT", "VIS_SOLO", "VIS_GROUP", "VIS_RAID", "PP_VIS_SHOW" }) do
        tbl.head[i] = UI.Text(tbl, 10, "textDim", (i >= 2 and i <= 4) and "CENTER" or "LEFT")
        tbl.head[i]:SetText(L[k])
    end
    tbl.line = UI.Fill(tbl, "borderDim", "ARTWORK"); tbl.line:SetHeight(1)
    tbl.items = {}
    local VROW, VHEAD = 30, 26
    local SEG_W = 250
    local function item(i)
        local r = tbl.items[i]
        if r then return r end
        r = CreateFrame("Frame", nil, tbl)
        r.heading = UI.Text(r, 11.5, "accent", "LEFT", nil, true)
        r.sep = UI.Fill(r, "borderDim", "ARTWORK"); r.sep:SetPoint("BOTTOMLEFT"); r.sep:SetPoint("BOTTOMRIGHT"); r.sep:SetHeight(1); r.sep:SetAlpha(0.4)
        r.dot = UI.Fill(r, "accent", "ARTWORK"); r.dot:SetSize(5, 5)
        r.name = UI.Text(r, 11.5, "text")
        r.checks = {}
        for j, field in ipairs({ "solo", "party", "raid" }) do
            r.checks[j] = Kit.Check(r, function() local v = { V.Get(r.id) }; return v[j] end,
                function(v) V.Set(r.id, field, v); refresh() end, 15)
        end
        r.seg = UI.Segmented(r, SEG_W, { { value = "any", text = L.VIS_ALWAYS }, { value = "combat", text = L.VIS_COMBAT },
            { value = "nocombat", text = L.VIS_NOCOMBAT } }, function() local _, _, _, c = V.Get(r.id); return c end,
            function(v) V.Set(r.id, "combat", v); refresh() end)
        tbl.items[i] = r
        return r
    end
    local list = {}
    function tbl:Fill()
        wipe(list)
        local last
        for _, e in ipairs(V.Elements()) do
            if e.group ~= last then list[#list + 1] = { heading = L["PP_VIS_G_" .. e.group:upper()] or e.group }; last = e.group end
            list[#list + 1] = e
        end
        for _, r in ipairs(self.items) do r:Hide() end
        for i, e in ipairs(list) do
            local r = item(i)
            r.id = e.id
            local isHead = e.heading ~= nil
            r.heading:SetShown(isHead); r.heading:SetText(e.heading or "")
            r.sep:SetShown(not isHead); r.name:SetShown(not isHead); r.seg:SetShown(not isHead)
            for _, c in ipairs(r.checks) do c:SetShown(not isHead) end
            if not isHead then
                r.name:SetText(e.name)
                local _, _, _, _, preset = V.Get(e.id)
                r.dot:SetShown(preset)
                for _, c in ipairs(r.checks) do c:Refresh() end
                r.seg:Refresh()
            else
                r.dot:Hide()
            end
            r:SetHeight(isHead and VHEAD or VROW)
            r:Show()
        end
        self.empty = #list == 0
    end
    function tbl:Place(w, h)
        local cols = Kit.Columns({ { nil }, { 56 }, { 56 }, { 56 }, { SEG_W + 10 } }, w - 40, 20)
        for i, t in ipairs(self.head) do
            t:ClearAllPoints()
            if i >= 2 and i <= 4 then t:SetPoint("TOP", self, "TOPLEFT", cols[i].x + cols[i].w / 2, -14)
            elseif i == 5 then t:SetPoint("TOPLEFT", w - 20 - SEG_W, -14)
            else t:SetPoint("TOPLEFT", cols[i].x, -14) end
        end
        self.line:ClearAllPoints(); self.line:SetPoint("TOPLEFT", 20, -30); self.line:SetPoint("TOPRIGHT", -20, -30)
        local y = 31
        for _, r in ipairs(self.items) do
            if r:IsShown() then
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 20, -y); r:SetPoint("TOPRIGHT", -20, -y)
                r.heading:ClearAllPoints(); r.heading:SetPoint("BOTTOMLEFT", 0, 4)
                r.dot:ClearAllPoints(); r.dot:SetPoint("LEFT", 0, 0)
                r.name:ClearAllPoints(); r.name:SetPoint("LEFT", 12, 0); r.name:SetWidth(cols[1].w - 16)
                for j, c in ipairs(r.checks) do
                    c:ClearAllPoints(); c:SetPoint("CENTER", r, "LEFT", cols[j + 1].x - 20 + cols[j + 1].w / 2, 0)
                end
                r.seg:ClearAllPoints(); r.seg:SetPoint("RIGHT", r, "RIGHT", 0, 0)
                y = y + r:GetHeight()
            end
        end
    end
    st:Add(tbl, function()
        local h = 31 + 12
        for _, e in ipairs(list) do h = h + (e.heading and VHEAD or VROW) end
        return h
    end)

    local how = Kit.Box(content)
    how.title = Kit.Title(how, L.PP_VIS_HOW, 12.5); how.title:SetPoint("TOPLEFT", 20, -14)
    how.text = Kit.Desc(how, L.PP_VIS_HOW_TEXT, 10.5)
    how.text:SetPoint("TOPLEFT", 20, -34); how.text:SetPoint("TOPRIGHT", -20, -34); how.text:SetWordWrap(true); how.text:SetJustifyV("TOP")
    st:Add(how, function(w) how.text:SetWidth(w - 40); return 46 + (how.text:GetStringHeight() or 30) end)

    refresh = function()
        local key = Pre.Settings().key
        top.preset:SetText(key and L.PP_VIS_BACK:format(L["PRE_" .. key:upper()]) or L.PP_VIS_BACK_NONE)
        top.preset:SetEnabled(key ~= nil)
        tbl:Fill()
        st:Layout()
    end
    page.OnShow = refresh
    page.Refresh = refresh
    refresh()
end, { section = "settings", icon = "eye", group = "profiles" })

---------------------------------------------------------------------------
-- Tab 4: Backups
---------------------------------------------------------------------------
UI.AddPage("backups", L.PP_TAB_BACKUPS, 2.53, function(content, page)
    local st = Kit.Stack(content)
    local refresh

    local head = Kit.Box(content)
    head.title = Kit.Title(head, L.PP_TAB_BACKUPS, 13); head.title:SetPoint("TOPLEFT", 20, -16)
    head.text = Kit.Desc(head, L.PP_BK_TEXT, 10.5)
    head.text:SetPoint("TOPLEFT", 20, -36); head.text:SetWordWrap(true); head.text:SetJustifyV("TOP")
    head.keepL = UI.Text(head, 11, "text", "LEFT", nil, true); head.keepL:SetText(L.PP_BK_KEEP)
    head.keep = UI.Dropdown(head, 170, function()
        local out = {}
        for _, n in ipairs({ 5, 10, 20 }) do out[#out + 1] = { value = n, text = L.PP_BK_KEEP_N:format(n) } end
        return out
    end, function() return P.Store().keepFull or 10 end, function(v) P.Store().keepFull = v; P.MAX_FULL = v; refresh() end)
    head.now = UI.Button(head, L.PP_BK_NOW, 130, 26, function()
        P.FullBackup("manual", L.PP_BK_MANUAL, nil)
        ns.Print(L.PP_BK_MADE)
        refresh()
    end)
    if UI.AccentButton then UI.AccentButton(head.now) end
    function head:Place(w, h)
        self.now:ClearAllPoints(); self.now:SetPoint("BOTTOMRIGHT", -20, 16)
        self.keep:ClearAllPoints(); self.keep:SetPoint("RIGHT", self.now, "LEFT", -16, 0)
        self.keepL:ClearAllPoints(); self.keepL:SetPoint("BOTTOMLEFT", self.keep, "TOPLEFT", 0, 5)
        self.text:SetPoint("RIGHT", self.keep, "LEFT", -24, 0)
    end
    st:Add(head, function() return 84 end)

    local tbl = Kit.Box(content)
    tbl.head = {}
    for i, k in ipairs({ "PP_BK_COL_BACKUP", "PP_BK_COL_MADE", "PP_BK_COL_WHEN", "PP_BK_COL_PROFILE", "PP_COL_ACTIONS" }) do
        tbl.head[i] = UI.Text(tbl, 10, "textDim", i == 5 and "RIGHT" or "LEFT"); tbl.head[i]:SetText(L[k])
    end
    tbl.line = UI.Fill(tbl, "borderDim", "ARTWORK"); tbl.line:SetHeight(1)
    tbl.rows = {}
    tbl.foot = Kit.Desc(tbl, L.PP_BK_FOOT, 10.5)
    tbl.none = Kit.Desc(tbl, L.PP_BK_NONE, 11)
    local ROW = 44
    local function rowFor(i)
        local r = tbl.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, tbl)
        r:SetHeight(ROW)
        r.sep = UI.Fill(r, "borderDim", "ARTWORK"); r.sep:SetPoint("BOTTOMLEFT"); r.sep:SetPoint("BOTTOMRIGHT"); r.sep:SetHeight(1); r.sep:SetAlpha(0.6)
        r.name = UI.Text(r, 12, "text", "LEFT", nil, true)
        r.desc = Kit.Desc(r, "", 10)
        r.kind = UI.Text(r, 11, "text"); r.at = UI.Text(r, 11, "text"); r.prof = UI.Text(r, 11, "text")
        r.restore = UI.Button(r, L.PROF_RESTORE, 74, 22, function()
            if P.FullRestore(r.index) then ns.Print(L.PP_BK_RESTORED:format(r.name:GetText() or "")) end
            refresh()
        end)
        r.pin = UI.Button(r, "", 64, 22, function() P.Pin(r.index); refresh() end)
        tbl.rows[i] = r
        return r
    end
    local function count() return #P.Backups() end
    function tbl:Fill()
        for _, r in ipairs(self.rows) do r:Hide() end
        for i, b in ipairs(P.Backups()) do
            local r = rowFor(i)
            r.index = i
            r.name:SetText(b.title or L["PP_BK_KIND_" .. (b.kind or "manual"):upper()] or "")
            r.desc:SetText(b.note or "")
            r.kind:SetText(L["PP_BK_KIND_" .. (b.kind or "manual"):upper()] or b.kind or "")
            r.at:SetText(when(b.at))
            r.prof:SetText(b.profile or b.profileName or "–")
            r.pin:SetText(b.pinned and L.PP_BK_PINNED or L.PP_BK_PIN)
            if b.pinned then r.pin.label:SetTextColor(Theme.Color("accent")) else r.pin.label:SetTextColor(Theme.Color("text")) end
            r:Show()
        end
        self.none:SetShown(count() == 0)
    end
    function tbl:Place(w, h)
        local cols = Kit.Columns({ { nil }, { 120 }, { 110 }, { 110 }, { 150 } }, w - 40, 20)
        for i, t in ipairs(self.head) do
            t:ClearAllPoints()
            if i == 5 then t:SetPoint("TOPRIGHT", -20, -14) else t:SetPoint("TOPLEFT", cols[i].x, -14) end
        end
        self.line:ClearAllPoints(); self.line:SetPoint("TOPLEFT", 20, -30); self.line:SetPoint("TOPRIGHT", -20, -30)
        local y = 31
        for _, r in ipairs(self.rows) do
            if r:IsShown() then
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 20, -y); r:SetPoint("TOPRIGHT", -20, -y)
                r.name:ClearAllPoints(); r.name:SetPoint("BOTTOMLEFT", r, "LEFT", 0, 1); r.name:SetWidth(cols[1].w - 10)
                r.desc:ClearAllPoints(); r.desc:SetPoint("TOPLEFT", r, "LEFT", 0, -2); r.desc:SetWidth(cols[1].w - 10)
                r.kind:ClearAllPoints(); r.kind:SetPoint("LEFT", cols[2].x - 20, 0); r.kind:SetWidth(cols[2].w - 8)
                r.at:ClearAllPoints(); r.at:SetPoint("LEFT", cols[3].x - 20, 0); r.at:SetWidth(cols[3].w - 8)
                r.prof:ClearAllPoints(); r.prof:SetPoint("LEFT", cols[4].x - 20, 0); r.prof:SetWidth(cols[4].w - 8)
                r.restore:ClearAllPoints(); r.restore:SetPoint("RIGHT", 0, 0)
                r.pin:ClearAllPoints(); r.pin:SetPoint("RIGHT", r.restore, "LEFT", -6, 0)
                y = y + ROW
            end
        end
        self.none:ClearAllPoints(); self.none:SetPoint("TOPLEFT", 20, -44)
        self.foot:ClearAllPoints(); self.foot:SetPoint("BOTTOMLEFT", 20, 14)
    end
    st:Add(tbl, function() return 31 + math.max(1, count()) * ROW + 40 end)

    refresh = function()
        head.keep:Refresh()
        tbl:Fill()
        st:Layout()
    end
    page.OnShow = refresh
    page.Refresh = refresh
    refresh()
end, { section = "settings", icon = "rotate-ccw", group = "profiles" })

---------------------------------------------------------------------------
-- Tab 5: Share & Export
---------------------------------------------------------------------------
-- the module a part belongs to (switched off: "Not loaded", not shared)
local PART_MODULE = { cd = "cooldowns", bless = "blessings", qol = "qol" }

UI.AddPage("share", L.PP_TAB_SHARE, 2.54, function(content, page)
    local st = Kit.Stack(content)
    local refresh

    local imp = Kit.Box(content)
    imp.label = UI.Text(imp, 11, "accent", "LEFT", nil, true); imp.label:SetText(L.PP_CARD_IMPORT); imp.label:SetPoint("TOPLEFT", 24, -16)
    imp.box = UI.EditBox(imp, 300, 26, L.PP_IMPORT_PH)
    imp.go = UI.Button(imp, L.PROF_IMPORT_DO, 100, 26, function()
        local name, err = P.Import(imp.box:GetText() or "")
        if not name then ns.Print(err or L.PROF_BAD); return end
        imp.box:SetText("")
        ns.Print(L.PROF_ADDED:format(name))
        if ns.Window.Refresh then ns.Window.Refresh("profiles") end
    end)
    if UI.AccentButton then UI.AccentButton(imp.go) end
    function imp:Place(w, h)
        self.go:ClearAllPoints(); self.go:SetPoint("BOTTOMRIGHT", -24, 16)
        self.box:ClearAllPoints(); self.box:SetPoint("BOTTOMLEFT", 24, 16); self.box:SetPoint("RIGHT", self.go, "LEFT", -12, 0)
    end
    st:Add(imp, function() return 74 end)

    local tbl = Kit.Box(content)
    tbl.title = Kit.Title(tbl, L.PP_SHARE_TITLE, 13); tbl.title:SetPoint("TOPLEFT", 20, -16)
    tbl.desc = Kit.Desc(tbl, L.PP_SHARE_TEXT, 10.5); tbl.desc:SetPoint("TOPLEFT", 20, -34)
    tbl.allB = UI.Button(tbl, L.PP_SELECT_ALL, 80, 20, function()
        for _, part in ipairs(P.PARTS) do P.Store().share[part.key] = true end; refresh()
    end)
    tbl.noneB = UI.Button(tbl, L.PP_DESELECT_ALL, 90, 20, function()
        for _, part in ipairs(P.PARTS) do P.Store().share[part.key] = false end; refresh()
    end)
    tbl.allB:SetPoint("TOPRIGHT", -116, -16); tbl.noneB:SetPoint("TOPRIGHT", -20, -16)
    tbl.head = {}
    for i, k in ipairs({ "PP_COL_PART", "PP_COL_INCLUDE", "PP_COL_STATUS" }) do
        tbl.head[i] = UI.Text(tbl, 10, "textDim", i == 1 and "LEFT" or (i == 2 and "CENTER" or "RIGHT")); tbl.head[i]:SetText(L[k])
    end
    tbl.line = UI.Fill(tbl, "borderDim", "ARTWORK"); tbl.line:SetHeight(1)
    tbl.rows = {}
    local ROW = 40
    local function loadedPart(key)
        local m = PART_MODULE[key]
        return not m or ns.Database.ModuleLoaded(m)
    end
    for i, part in ipairs(P.PARTS) do
        local r = CreateFrame("Frame", nil, tbl)
        r:SetHeight(ROW)
        r.part = part.key
        r.sep = UI.Fill(r, "borderDim", "ARTWORK"); r.sep:SetPoint("BOTTOMLEFT"); r.sep:SetPoint("BOTTOMRIGHT"); r.sep:SetHeight(1); r.sep:SetAlpha(0.4)
        r.name = UI.Text(r, 12, "text", "LEFT", nil, true); r.name:SetText(L[P.PART_TEXT[part.key]] or part.key)
        r.name:SetPoint("BOTTOMLEFT", r, "LEFT", 0, 1)
        r.desc = Kit.Desc(r, L["PP_PART_" .. part.key:upper() .. "_TEXT"] or "", 10); r.desc:SetPoint("TOPLEFT", r, "LEFT", 0, -2)
        r.check = Kit.Check(r, function() return P.Store().share[part.key] and loadedPart(part.key) end,
            function(v) P.Store().share[part.key] = v; refresh() end, 15)
        r.status = UI.Text(r, 11, "good", "RIGHT", nil, true); r.status:SetPoint("RIGHT", 0, 0)
        tbl.rows[i] = r
    end
    tbl.count = Kit.Desc(tbl, "", 10.5)
    local function chosen()
        local out, any = {}, false
        for _, part in ipairs(P.PARTS) do
            if P.Store().share[part.key] and loadedPart(part.key) then out[part.key] = true; any = true end
        end
        return any and out or nil
    end
    tbl.copy = UI.Button(tbl, L.PROF_COPY_STRING, 140, 26, function()
        local parts = chosen()
        if not parts then ns.Print(L.PROF_PICK_PARTS); return end
        ns.Share.ShowText(L.PROF_COPY_STRING, L.PROF_COPY_HINT:format(P.Active()), P.Export(P.Active(), parts))
    end)
    if UI.AccentButton then UI.AccentButton(tbl.copy) end
    tbl.send = UI.Button(tbl, L.PP_SEND, 160, 26, function()
        local parts = chosen()
        if not parts then ns.Print(L.PROF_PICK_PARTS); return end
        ns.Share.Prompt(L.PROF_SEND, L.PROF_SEND_HINT:format(P.Active()), L.PROF_SEND_DO, function(text)
            local target = text:gsub("[\r\n]", "")
            if target == "" then return false end
            P.Send(P.Active(), target, parts)
            ns.Print(L.PROF_SENT:format(P.Active(), target))
            return true
        end)
    end)
    function tbl:Place(w, h)
        local cols = Kit.Columns({ { nil }, { 80 }, { 100 } }, w - 40, 20)
        self.head[1]:ClearAllPoints(); self.head[1]:SetPoint("TOPLEFT", 20, -62)
        self.head[2]:ClearAllPoints(); self.head[2]:SetPoint("TOP", self, "TOPLEFT", cols[2].x + cols[2].w / 2, -62)
        self.head[3]:ClearAllPoints(); self.head[3]:SetPoint("TOPRIGHT", -20, -62)
        self.line:ClearAllPoints(); self.line:SetPoint("TOPLEFT", 20, -78); self.line:SetPoint("TOPRIGHT", -20, -78)
        for i, r in ipairs(self.rows) do
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 20, -(79 + (i - 1) * ROW)); r:SetPoint("TOPRIGHT", -20, -(79 + (i - 1) * ROW))
            r.check:ClearAllPoints(); r.check:SetPoint("CENTER", r, "LEFT", cols[2].x - 20 + cols[2].w / 2, 0)
        end
        self.copy:ClearAllPoints(); self.copy:SetPoint("BOTTOMRIGHT", -20, 14)
        self.send:ClearAllPoints(); self.send:SetPoint("RIGHT", self.copy, "LEFT", -8, 0)
        self.count:ClearAllPoints(); self.count:SetPoint("BOTTOMLEFT", 20, 20)
    end
    st:Add(tbl, function() return 79 + #P.PARTS * ROW + 56 end)

    refresh = function()
        local n = 0
        for _, r in ipairs(tbl.rows) do
            local ok = loadedPart(r.part)
            r.check.off = not ok
            r.check:Refresh()
            r.name:SetAlpha(ok and 1 or 0.45); r.desc:SetAlpha(ok and 1 or 0.45)
            r.status:SetText(ok and L.PP_READY or L.PP_NOT_LOADED)
            r.status:SetTextColor(Theme.Color(ok and "good" or "muted"))
            if ok and P.Store().share[r.part] then n = n + 1 end
        end
        tbl.count:SetText(L.PP_SHARE_COUNT:format(n, #P.PARTS))
        st:Layout()
    end
    page.OnShow = refresh
    page.Refresh = refresh
    refresh()
end, { section = "settings", icon = "share-2", group = "profiles" })

-- data changed elsewhere: the open tab follows
for _, e in ipairs({ "LG_LAYOUT", "LG_BACKUPS", "LG_PRESET" }) do
    ns.On(e, function()
        if not (ns.Window and ns.Window.Page) then return end
        for _, k in ipairs({ "profiles", "presets", "visibility", "backups", "share" }) do
            local p = ns.Window.Page(k)
            if p and p.frame and p.frame:IsVisible() and p.Refresh then ns.Safe(p.Refresh) end
        end
    end)
end

---------------------------------------------------------------------------
-- The preview before a preset is applied: what changes, the backup first
---------------------------------------------------------------------------
local preview
local function movedNames()
    local out, own = {}, {}
    local st = ns.Database.Settings()
    local cd = st.cd
    if cd and type(cd.displays) == "table" then
        for key, d in pairs(cd.displays) do
            if type(d) == "table" and d.enabled ~= false and not d.preset then
                if cd.pos and cd.pos[key] then out[#out + 1] = d.name or key end
                if not (ns.CooldownBars and ns.CooldownBars.IsBuiltin and ns.CooldownBars.IsBuiltin(key)) and key ~= "presetBar" and key ~= "presetCC" then
                    own[#own + 1] = d.name or key
                end
            end
        end
    end
    local mpos = st.movers and st.movers.pos
    if type(mpos) == "table" and ns.Movers and ns.Movers.AnchorList then
        for _, a in ipairs(ns.Movers.AnchorList()) do
            if mpos[a.key] and not (ns.Visibility and ns.Visibility.SKIP[a.key]) then out[#out + 1] = a.label or a.key end
        end
    end
    table.sort(out); table.sort(own)
    return out, own
end
local function shortList(list, max)
    if #list <= max then return table.concat(list, " · ") end
    local first = {}
    for i = 1, max do first[i] = list[i] end
    return table.concat(first, " · ") .. " " .. L.PP_PV_MORE:format(#list - max)
end

local function createPreview()
    local d = UI.Panel(UIParent, "bg", "border")
    d:SetSize(520, 400)
    d:SetPoint("CENTER", 0, 40)
    UI.Float(d, "FULLSCREEN_DIALOG")
    d:EnableMouse(true); d:SetMovable(true); d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving); d:SetScript("OnDragStop", d.StopMovingOrSizing)
    _G.LiebeGruessePresetPreview = d
    tinsert(UISpecialFrames, "LiebeGruessePresetPreview")
    d.title = UI.Text(d, 15, "text"); d.title:SetPoint("TOPLEFT", 18, -14)
    d.sub = Kit.Desc(d, L.PP_PV_SUB, 11); d.sub:SetPoint("TOPLEFT", 18, -36)
    local close = UI.IconButton(d, "x", 22, function() d:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -11)
    d.line = UI.Fill(d, "borderDim", "ARTWORK"); d.line:SetHeight(1)
    d.line:SetPoint("TOPLEFT", 0, -58); d.line:SetPoint("TOPRIGHT", 0, -58)
    -- the backup note
    d.bk = CreateFrame("Frame", nil, d, "BackdropTemplate")
    UI.Round(d.bk, 3)
    local r, g, b = Theme.Color("accent")
    d.bk:SetBackdropColor(r, g, b, 0.08); d.bk:SetBackdropBorderColor(r, g, b, 0.4)
    d.bk:SetPoint("TOPLEFT", 16, -70); d.bk:SetPoint("TOPRIGHT", -16, -70)
    d.bk.icon = UI.Icon(d.bk, "rotate-ccw", 16, "accent"); d.bk.icon:SetPoint("TOPLEFT", 10, -10)
    d.bk.text = UI.Text(d.bk, 11, "text"); d.bk.text:SetPoint("TOPLEFT", 34, -9); d.bk.text:SetWidth(520 - 32 - 44)
    d.bk.text:SetWordWrap(true); d.bk.text:SetJustifyV("TOP")
    d.lines = {}
    d.cancel = UI.Button(d, L.RM_CANCEL, 100, 28, function() d:Hide() end)
    d.cancel:SetPoint("BOTTOMRIGHT", -150, 14)
    d.ok = UI.Button(d, L.PP_PV_APPLY, 130, 28, function()
        local key = d.key
        -- (a reload, if any, is asked for first in this click: Presets.Apply does that, then the popup closes)
        if key then ns.Presets.Apply(key) end
        d:Hide()
    end)
    d.ok:SetPoint("BOTTOMRIGHT", -16, 14)
    if UI.AccentButton then UI.AccentButton(d.ok) end
    d.cancel:ClearAllPoints(); d.cancel:SetPoint("RIGHT", d.ok, "LEFT", -8, 0)
    d.back = UI.Button(d, L.PP_PV_BACK, 120, 22, function() d:Hide(); ns.Window.Show("presets") end)
    d.back:SetPoint("BOTTOMLEFT", 16, 17)
    return d
end

function ns.Presets.ShowPreview(key)
    local Pre = ns.Presets
    if not Pre.DEFS[key] then return end
    preview = preview or createPreview()
    local d = preview
    d.key = key
    local name = L["PRE_" .. key:upper()]
    d.title:SetText(L.PP_PV_TITLE:format(name))
    d.bk.text:SetText(L.PP_PV_BACKUP:format(L.PRE_BEFORE:format(name) .. " · " .. date("%d.%m. %H:%M")))
    d.bk:SetHeight((d.bk.text:GetStringHeight() or 28) + 18)
    for _, l in ipairs(d.lines) do l:Hide() end
    local n = 0
    local function line(text, role, size, head)
        n = n + 1
        local l = d.lines[n]
        if not l then l = UI.Text(d, 11, "text"); l:SetWordWrap(true); l:SetJustifyV("TOP"); d.lines[n] = l end
        Theme.SetFont(l, Theme.TextFont(head, size or 11), Theme.FontSize(size or 11), "")
        l:SetText(text); l:SetTextColor(Theme.Color(role or "text"))
        l:Show()
        return l
    end
    local sections = { { "on", "PP_PV_ON", "accent" }, { "off", "PP_PV_OFF", "muted" }, { "new", "PP_PV_NEW", "warn" } }
    local items = {}
    for _, sec in ipairs(sections) do
        local texts = {}
        for _, row in ipairs(Pre.ROWS[key] or {}) do
            if row[2] == sec[1] then
                texts[#texts + 1] = (L[row[1]] or row[1]) .. (row[3] and Theme.HexColor("muted", "  " .. (L[row[3]] or row[3])) or "")
            end
        end
        if #texts > 0 then
            items[#items + 1] = { ns.Upper(L[sec[2]]), sec[3], 10, true }
            for _, t in ipairs(texts) do items[#items + 1] = { t, "text", 11 } end
        end
    end
    local moved, own = movedNames()
    if #moved > 0 or #own > 0 then
        items[#items + 1] = { ns.Upper(L.PP_PV_STAYS), "textDim", 10, true }
        if #moved > 0 then items[#items + 1] = { shortList(moved, 4) .. Theme.HexColor("muted", "  " .. L.PP_PV_MOVED), "text", 11 } end
        if #own > 0 then items[#items + 1] = { shortList(own, 3) .. Theme.HexColor("muted", "  " .. L.PP_PV_OWN), "text", 11 } end
    end
    local missing = Pre.MissingModules(key)
    if #missing > 0 then
        local names = {}
        for _, m in ipairs(missing) do names[#names + 1] = L["PAGE_" .. m:upper()] or m end
        items[#items + 1] = { ns.Upper(L.PP_PV_RELOAD), "warn", 10, true }
        items[#items + 1] = { L.PP_PV_RELOAD_TEXT:format(table.concat(names, ", ")), "text", 11 }
    end
    local y = 70 + d.bk:GetHeight() + 10
    for _, it in ipairs(items) do
        local l = line(it[1], it[2], it[3], it[4])
        l:ClearAllPoints()
        if it[4] then y = y + 6 end
        l:SetPoint("TOPLEFT", 18, -y); l:SetWidth(520 - 36)
        y = y + (l:GetStringHeight() or 14) + (it[4] and 4 or 3)
    end
    d.ok:SetText(#missing > 0 and L.PP_PV_APPLY_RELOAD or L.PP_PV_APPLY)
    d:SetHeight(y + 60)
    d:Show(); d:Raise()
end
