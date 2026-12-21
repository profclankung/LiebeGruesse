-- "Help & commands" page: search, area tabs, quick start tiles, one grouped
-- command table (run / put into chat) and side cards with chat commands,
-- tips and support. Built from the registry in Core/Slash.lua (ns.Commands).
-- The "/lg test …" commands have their own page (Modules/TestSuite.lua).
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local Help = {}
ns.Help = Help
local state = { area = "main", query = "" }

-- area tabs → command groups
local AREAS = {
    { key = "main", main = true }, { key = "all" }, { key = "general", groups = { general = true } },
    { key = "guild", groups = { roster = true, community = true } }, { key = "raid", groups = { lc = true, raid = true } },
    { key = "cd", groups = { cd = true } }, { key = "crafts", groups = { crafts = true } },
    { key = "chat", groups = { chat = true } },
}
local AREA_TITLE = { main = "HELP_AREA_MAIN", all = "HELP_AREA_ALL", general = "HELP_AREA_GENERAL", guild = "HELP_AREA_GUILD", raid = "HELP_AREA_RAID",
    cd = "HELP_AREA_CD", crafts = "HELP_AREA_CRAFTS", chat = "HELP_AREA_CHAT" }

-- the three cards on top: the guide, a bug, an idea
local QUICK = {
    { icon = "book-open", title = "HELP_CARD_GUIDE", sub = "HELP_CARD_GUIDE_SUB", go = function() if ns.Guide and ns.Guide.Open then ns.Guide.Open() end end },
    { icon = "bug", title = "HELP_CARD_BUG", sub = "HELP_CARD_BUG_SUB", go = function() if ns.Bugs and ns.Bugs.ShowDialog then ns.Bugs.ShowDialog() end end },
    { icon = "sparkles", title = "HELP_CARD_IDEA", sub = "HELP_CARD_IDEA_SUB", go = function() ns.Features.ShowDialog() end,
      shown = function() return ns.Features ~= nil and ns.Features.On() end },
}

local ROW_H = 32

-- commands that run without extra input get a "run" button
local function runnable(c, group)
    if group.chat then return false end
    if group.runnable and c.run then return true end
    return not c.args or c.args:sub(1, 1) == "["
end
local function run(c, group)
    if group.runnable and c.run then ns.Safe(c.run, ""); return end
    if SlashCmdList and SlashCmdList.LIEBEGRUESSE then SlashCmdList.LIEBEGRUESSE(c.cmd) end
end
local function toChat(c, group)
    local text = ns.CommandText(c, group):gsub("%s*[<%[].*$", "")
    if ChatFrame_OpenChat then ChatFrame_OpenChat(text .. ((c.args and " ") or "")) end
end

-- a command as an accent "code chip"
local function chip(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetHeight(22)
    UI.Skin(f, "input", "borderDim")
    f.text = UI.Text(f, 12, "accent", "LEFT")
    f.text:SetPoint("LEFT", 8, 0)
    function f:Set(text, maxW, display)
        self.text:SetWidth(0)
        self.text:SetText(display or text)
        local tw = (self.text.GetUnboundedStringWidth and self.text:GetUnboundedStringWidth()) or self.text:GetStringWidth() or 40
        local w = math.min(maxW or 300, math.max(tw, #text * 6.4) + 18)
        self.text:SetWidth(w - 14)
        self:SetWidth(w)
    end
    return f
end

-- the same, as plain accent text (the rows of the command list)
local function plainChip(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(22)
    f.text = UI.Text(f, 12, "accent", "LEFT")
    f.text:SetPoint("LEFT", 8, 0)
    f.text:SetWordWrap(false)
    function f:Set(text, maxW, display)
        self.text:SetText(display or text)
        self:SetWidth(maxW or 200)
        self.text:SetWidth((maxW or 200) - 10)
    end
    return f
end

local function card(parent, title, right)
    local c = UI.Panel(parent, "panel", "borderDim")
    c.right = UI.Text(c, 10, "muted", "RIGHT")
    c.right:SetPoint("TOPRIGHT", -12, -11)
    c.right:SetText(right or "")
    c.title = UI.CardTitle(c, title, c.right)
    return c
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
UI.AddPage("help", L.PAGE_HELP, 97, function(content, page)
    -- toolbar: search · area tabs
    -- the search sits in the page header
    page.searchHint = L.HELP_SEARCH
    local tabs = {}
    for _, a in ipairs(AREAS) do tabs[#tabs + 1] = { key = a.key, title = L[AREA_TITLE[a.key]] } end
    local bar = UI.SubTabs(content, tabs, function(key) state.area = key; if Help.Fill then Help.Fill() end end)
    if bar.SetClipsChildren then bar:SetClipsChildren(true) end
    local scroll, body = UI.ScrollArea(content)
    -- area tabs next to the page search when they fit, otherwise in their own row below it
    -- (in the help group: a small segment below the group's tabs – the window places it)
    local barRow
    local function placeTop()
        if bar.segRow then
            if barRow ~= "seg" then
                barRow = "seg"
                scroll:ClearAllPoints()
                scroll:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
                scroll:SetPoint("BOTTOMRIGHT", -8, 0)
            end
            return
        end
        local tabsW = 0
        for _, b in ipairs(bar.buttons) do tabsW = tabsW + (b:GetWidth() or 80) + 6 end
        local fits = tabsW <= (content:GetWidth() or 900) - ns.Window.SearchReserve()
        if fits == barRow then return end
        barRow = fits
        bar:ClearAllPoints()
        scroll:ClearAllPoints()
        if fits then
            bar:SetPoint("TOPLEFT", 0, 0)
            bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
            scroll:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
        else
            bar:SetPoint("TOPLEFT", 0, -34)
            bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -34)
            scroll:SetPoint("TOPLEFT", 0, -(34 + ns.Window.CONTENT_Y))
        end
        scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    end
    placeTop()

    -- quick start
    local quickHead = UI.Text(body, 11, "bronze", "LEFT", nil, true)
    quickHead:SetPoint("TOPLEFT", 0, 0)
    quickHead:SetText(ns.Upper(L.HELP_QUICK))
    page.Search = function(text)
        state.query = (text or ""):lower()
        Help.Fill()
        -- nothing in this area: look in all areas
        if state.query ~= "" and Help.hits == 0 and state.area ~= "all" then bar:Select("all") end
        return Help.hits
    end
    quickHead:Hide()
    local tiles = {}
    for i, q in ipairs(QUICK) do
        local t = CreateFrame("Button", nil, body)
        UI.Round(t, 3)
        UI.Skin(t, "panel", "borderDim")
        t:SetHeight(50)
        t.icon = UI.Icon(t, q.icon, 18, "textDim")
        t.icon:SetPoint("LEFT", 14, 0)
        t.title = UI.Text(t, 12.5, "text", "LEFT", nil, true)
        t.title:SetPoint("TOPLEFT", 44, -10)
        t.title:SetText(L[q.title])
        t.sub = UI.Text(t, 10.5, "textDim", "LEFT")
        t.sub:SetPoint("TOPLEFT", 44, -27)
        t.sub:SetWordWrap(false)
        t.sub:SetText(L[q.sub])
        t.q = q
        t:SetScript("OnClick", function() ns.Safe(q.go) end)
        t:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(Theme.Color("accent")) end)
        t:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
        tiles[i] = t
    end
    local cmdHead = UI.Text(body, 10, "textDim", "LEFT", nil, true)
    cmdHead:SetText(ns.Upper(L.HELP_COMMANDS))

    -- command table
    local tableBox = UI.Panel(body, "bg", "borderDim")
    local heads, rows = {}, {}
    local function headLine(i)
        local h = heads[i]
        if h then return h end
        h = CreateFrame("Frame", nil, tableBox)
        h:SetHeight(30)
        h.diamond = UI.Fill(h, "bronze", "ARTWORK"); h.diamond:SetSize(5, 5); h.diamond:SetPoint("LEFT", 12, -3)
        h.diamond:Hide()
        h.text = UI.Text(h, 12, "muted", "LEFT", nil, true)
        h.text:SetPoint("LEFT", 12, -3)
        h.count = UI.Text(h, 11, "muted", "LEFT")
        h.count:SetPoint("LEFT", h.text, "RIGHT", 8, 0)
        h.rule = UI.Fill(h, "borderDim", "ARTWORK"); ns.UI.Hair(h.rule)
        h.rule:SetPoint("LEFT", h.count, "RIGHT", 10, 0); h.rule:SetPoint("RIGHT", h, "RIGHT", -12, -3)
        h.note = UI.Text(h, 11, "warn", "RIGHT")
        h.note:SetPoint("RIGHT", -12, -3)
        heads[i] = h
        return h
    end
    local function rowLine(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, tableBox)
        r:SetHeight(ROW_H)
        r.bg = UI.Fill(r, "row", "BACKGROUND"); r.bg:SetAllPoints()
        r.hl = UI.Fill(r, "hover", "ARTWORK"); r.hl:SetAllPoints(); r.hl:Hide()
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) self.hl:Show(); if self.tip then UI.Tooltip(self, self.tip[1], self.tip[2]) end end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        -- (the command as plain accent text, like the mockup)
        r.chip = plainChip(r)
        r.chip:SetPoint("LEFT", 6, 0)
        -- click: run it (or put it into the chat when it needs more); right-click: into the chat
        r:SetScript("OnMouseUp", function(self, button)
            if not self.c then return end
            if button == "RightButton" or not self.canRun then toChat(self.c, self.g) else run(self.c, self.g) end
        end)
        r.desc = UI.Text(r, 13, "textDim", "LEFT")
        r.chat = UI.IconButton(r, "message-circle", 22, function(self) toChat(self.c, self.g) end)
        r.chat:SetPoint("RIGHT", -10, 0)
        r.chat.tip = L.HELP_CLICK
        r.run = UI.IconButton(r, "chevron-right", 22, function(self) run(self.c, self.g) end)
        r.run:SetPoint("RIGHT", r.chat, "LEFT", -4, 0)
        r.run.tip = L.HELP_CLICK_RUN
        rows[i] = r
        return r
    end

    -- side cards
    local chatCard = card(body, L.HELP_CHAT_TITLE, L.HELP_CHAT_SUB)
    chatCard.items = {}
    for _, g in ipairs(ns.Commands) do
        if g.chat then
            for _, c in ipairs(g.commands) do
                local it = { chip = chip(chatCard), text = UI.Text(chatCard, 12, "textDim") }
                it.chip:Set(ns.CommandText(c, g), 280)
                it.text:SetWordWrap(true)
                it.text:SetJustifyV("TOP")
                it.text:SetText(c.desc or "")
                chatCard.items[#chatCard.items + 1] = it
            end
        end
    end
    local tipsCard = card(body, L.HELP_TIPS)
    tipsCard.lines = {}
    for i = 1, 4 do
        local d = UI.Fill(tipsCard, "bronze", "ARTWORK"); d:SetSize(4, 4)
        if d.SetRotation then d:SetRotation(math.rad(45)) end
        local t = UI.Text(tipsCard, 12, "textDim"); t:SetWordWrap(true); t:SetJustifyV("TOP")
        t:SetText(L["HELP_TIP" .. i])
        tipsCard.lines[i] = { dot = d, text = t }
    end
    local supportCard = card(body, L.HELP_SUPPORT)
    supportCard.text = UI.Text(supportCard, 12, "textDim"); supportCard.text:SetWordWrap(true); supportCard.text:SetJustifyV("TOP")
    supportCard.text:SetText(L.HELP_SUPPORT_TEXT)
    supportCard.test = UI.Button(supportCard, L.PAGE_TESTS, 130, 26, function() ns.Window.Show("tests") end, "badge-check")
    supportCard.credits = UI.Button(supportCard, L.PAGE_CREDITS, 110, 26, function() ns.Window.Show("credits") end, "star")
    supportCard.idea = UI.Button(supportCard, L.FEAT_FOOTER, 170, 26, function() ns.Features.ShowDialog() end, "sparkles")
    supportCard.idea.tip = { L.FEAT_FOOTER_TIP }

    local function placeText(fs, x, y, w)
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", x, y); fs:SetWidth(w)
        return (fs:GetStringHeight() or 14)
    end

    function Help.Fill()
        placeTop()
        local W = math.max(400, (scroll:GetWidth() or 900) - 4)
        local mainW = W
        -- (design 2.0: no side cards – the tips and links moved into the cards on top and the tabs)
        for _, c in ipairs({ chatCard, tipsCard, supportCard }) do c:Hide() end

        -- the three cards on top
        local shownTiles = {}
        for _, t in ipairs(tiles) do
            local on = not t.q.shown or t.q.shown()
            t:SetShown(on)
            if on then shownTiles[#shownTiles + 1] = t end
        end
        local perRow = #shownTiles
        local tw = math.floor((mainW - (perRow - 1) * 10) / math.max(1, perRow))
        for i, t in ipairs(shownTiles) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", body, "TOPLEFT", (i - 1) * (tw + 10), 0)
            t:SetSize(tw, 50)
            t.title:SetWidth(tw - 56); t.sub:SetWidth(tw - 56)
        end
        cmdHead:ClearAllPoints()
        cmdHead:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -66)
        local y = 84

        -- table
        tableBox:ClearAllPoints()
        tableBox:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
        tableBox:SetWidth(mainW)
        local area
        for _, a in ipairs(AREAS) do if a.key == state.area then area = a end end
        local q = state.query
        Help.hits, Help.firstY = 0, nil
        local ty, nh, nr = 4, 0, 0
        for _, g in ipairs(ns.Commands) do
            -- the tests are on their own page (test suite)
            local showGroup = g.key ~= "test" and not (ns.CommandGroupHidden and ns.CommandGroupHidden(g))
                and (not area or not area.groups or area.groups[g.key])
            if showGroup then
                local list = {}
                -- (the first tab: only what /lg help shows; a search looks through all)
                for _, c in ipairs(g.commands) do
                    if not (area and area.main and (q or "") == "") or c.main then list[#list + 1] = c end
                end
                if #list > 0 then
                    nh = nh + 1
                    local h = headLine(nh)
                    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, -ty); h:SetWidth(mainW)
                    h.text:SetText(ns.Upper(g.title))
                    h.count:SetText(tostring(#list))
                    local off = g.module and not ns.Database.ModuleOn(g.module)
                    h.note:SetText(off and L.HELP_MODULE_OFF or "")
                    h.rule:SetShown(not off)
                    h:Show()
                    ty = ty + 30
                    -- two columns: the command on the left, what it does on the right
                    local cols = mainW >= 720 and 2 or 1
                    local colW = math.floor((mainW - 2 - (cols - 1) * 2) / cols)
                    for i, c in ipairs(list) do
                        nr = nr + 1
                        local r = rowLine(nr)
                        local col = (i - 1) % cols
                        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 1 + col * (colW + 2), -ty); r:SetWidth(colW)
                        r.bg:SetVertexColor(Theme.SkinColor(nil, (math.floor((i - 1) / cols)) % 2 == 0 and "row" or "rowAlt"))
                        local cmdW = math.min(200, math.floor(colW * 0.42))
                        r.chip:Set(ns.CommandText(c, g), cmdW, ns.Highlight(ns.CommandText(c, g), q, "text"))
                        r.desc:ClearAllPoints()
                        r.desc:SetPoint("RIGHT", r, "RIGHT", -12, 0)
                        r.desc:SetJustifyH("RIGHT")
                        r.desc:SetWordWrap(false)
                        r.desc:SetWidth(math.max(60, colW - cmdW - 12 - 14 - 12))
                        r.desc:SetText(ns.Highlight(c.desc or "", q))
                        -- search hit: accent bar and tint (nothing is hidden)
                        local hit = q ~= "" and ns.SearchAny(ns.CommandText(c, g) .. " " .. (c.desc or ""), q)
                        if not r.hitBg then
                            r.hitBg = UI.Fill(r, "accent", "BORDER"); r.hitBg:SetAllPoints(); r.hitBg:SetAlpha(0.12)
                            r.hitBar = UI.Fill(r, "accent", "OVERLAY"); r.hitBar:SetPoint("TOPLEFT"); r.hitBar:SetPoint("BOTTOMLEFT"); r.hitBar:SetWidth(3)
                        end
                        r.hitBg:SetShown(hit and true or false); r.hitBar:SetShown(hit and true or false)
                        if hit then Help.hits = Help.hits + 1; Help.firstY = Help.firstY or (y + ty) end
                        local canRun = runnable(c, g)
                        r.run:Hide(); r.chat:Hide()
                        r.run.c, r.run.g, r.chat.c, r.chat.g = c, g, c, g
                        r.c, r.g, r.canRun = c, g, canRun
                        r.tip = { ns.CommandText(c, g), { c.desc or "", " ", canRun and L.HELP_ROW_RUN or L.HELP_CLICK } }
                        r:Show()
                        if col == cols - 1 or i == #list then ty = ty + ROW_H end
                    end
                    ty = ty + 4
                end
            end
        end
        for i = nh + 1, #heads do heads[i]:Hide() end
        for i = nr + 1, #rows do rows[i]:Hide() end
        if not tableBox.empty then
            tableBox.empty = UI.Empty(tableBox, 360)
            tableBox.empty:SetPoint("TOP", 0, -24)
        end
        tableBox.empty:SetShown(nr == 0)
        if nr == 0 then
            if q ~= "" then UI.EmptySearch(tableBox.empty, q) else tableBox.empty:Set("book-open", L.HELP_NOTHING) end
        end
        tableBox:SetHeight(math.max(nr == 0 and 170 or 60, ty + 6))
        local mainBottom = y + math.max(nr == 0 and 170 or 60, ty + 6)

        -- side cards (hidden)
        local stacked, sideW = true, W
        local sx = 0
        local sy = mainBottom + 12
        local inner = sideW - 24
        local function place(c, h)
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", body, "TOPLEFT", sx, -sy); c:SetWidth(sideW); c:SetHeight(h)
            sy = sy + h + 10
        end
        local cy = 38
        for _, it in ipairs(chatCard.items) do
            it.chip:ClearAllPoints(); it.chip:SetPoint("TOPLEFT", 12, -cy)
            cy = cy + 26 + placeText(it.text, 12, -(cy + 26), inner) + 10
        end
        place(chatCard, cy + 4)
        local ty2 = 38
        for _, l in ipairs(tipsCard.lines) do
            l.dot:ClearAllPoints(); l.dot:SetPoint("TOPLEFT", 14, -(ty2 + 6))
            ty2 = ty2 + placeText(l.text, 26, -ty2, inner - 14) + 8
        end
        place(tipsCard, ty2 + 4)
        local sh = 38 + placeText(supportCard.text, 12, -38, inner) + 10
        -- the test suite is only for officers
        local canTest = ns.CanTest()
        supportCard.test:SetShown(canTest)
        supportCard.test:ClearAllPoints(); supportCard.test:SetPoint("TOPLEFT", 12, -sh)
        supportCard.credits:ClearAllPoints()
        if canTest then supportCard.credits:SetPoint("LEFT", supportCard.test, "RIGHT", 6, 0)
        else supportCard.credits:SetPoint("TOPLEFT", 12, -sh) end
        local ideaOn = ns.Features ~= nil and ns.Features.On()
        supportCard.idea:SetShown(ideaOn)
        supportCard.idea:ClearAllPoints(); supportCard.idea:SetPoint("TOPLEFT", 12, -(sh + 32))
        place(supportCard, sh + 38 + (ideaOn and 32 or 0))

        body:SetHeight(mainBottom + 12)
        -- jump to the first hit
        if Help.firstY then
            local max = math.max(0, body:GetHeight() - (scroll:GetHeight() or 0))
            scroll:SetVerticalScroll(math.max(0, math.min(max, Help.firstY - 80)))
        elseif q == "" then
            scroll:SetVerticalScroll(0)
        end
        scroll.UpdateBar()
    end

    bar:Select("all")
    scroll:HookScript("OnSizeChanged", function() ns.Debounce("help-layout", 0.05, Help.Fill) end)
    page.OnShow = function() Help.Fill() end
end, { section = "settings", icon = "book-open", group = "help", tab = L.HELP_TAB_COMMANDS })
