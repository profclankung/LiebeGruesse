-- Module settings live in the module's own page, in a tab "Settings".
--   UI.SettingsPane(parent, fill)                 -- a settings form as tab content (pages with tabs)
--   local content, tabs = UI.PageWithSettings(root, page, mainTitle, fill)
--   ... build the page in content ... ; tabs.Finish()   -- pages without tabs
-- fill(form) adds the sections. The page search covers both tabs, the global
-- search jumps into the settings tab, ns.Window.ShowSettings(key) opens it.
local _, ns = ...
local UI, L = ns.UI, ns.L
local Theme = ns.Theme

---------------------------------------------------------------------------
-- Live previews: the element as it looks with the current settings, drawn
-- with sample content by paint(stage, now) → width, height. It repaints 20×
-- a second, but only while it is on screen (OnUpdate stops with the tab).
--   UI.LivePreview(paint)                       -- grows to the height it needs
--   UI.LivePreview(paint, { fixed = true })     -- keeps its height (section:Custom), shrinks to fit
--   UI.LivePreview(paint, { smooth = true })    -- something moves: drawn every frame (no stutter)
--   UI.StickyPreview(form, live)                -- stays above the scrolling settings
---------------------------------------------------------------------------
function UI.LivePreview(paint, o)
    o = o or {}
    local f = CreateFrame("Frame")
    -- no box: the element stands free above the settings, a thin line under it
    f.line = UI.Fill(f, "borderDim", "ARTWORK")
    f.line:SetPoint("BOTTOMLEFT", 0, 0)
    f.line:SetPoint("BOTTOMRIGHT", 0, 0)
    ns.UI.Hair(f.line)
    f.stage = CreateFrame("Frame", nil, f)
    f.stage:SetPoint("CENTER", 0, -6)
    f.stage:SetSize(10, 10)
    f.stage.lgSample = true   -- (the look check: texts cut here are cut the same on the real element)
    f:EnableMouse(false)
    if o.title then
        f.title = UI.Text(f, 10, "muted", nil, nil, true)
        f.title:SetPoint("TOPLEFT", 10, -7)
        f.title:SetText(ns.Upper(o.title))
    end
    function f.Paint()
        local w, h = paint(f.stage, GetTime())
        w, h = w or 10, h or 10
        -- a fixed box keeps the biggest size it has shown: content that comes
        -- and goes (running cooldowns) must not rescale and shift it every frame
        if o.fixed then
            f.maxW, f.maxH = math.max(f.maxW or 0, w), math.max(f.maxH or 0, h)
            w, h = f.maxW, f.maxH
        end
        f.stage:SetSize(math.max(1, w), math.max(1, h))
        if f.Band then f.Band() end
        local room = (f:GetWidth() or 0) - 24 - (f.leftPad or 0)
        local scale = (room > 0 and w > room) and room / w or 1
        if o.fixed then
            local roomH = (f:GetHeight() or 0) - 40
            if roomH > 0 and h * scale > roomH then scale = roomH / h end
        end
        f.stage:SetScale(math.max(0.2, scale))
        if o.fixed then return end
        local want = math.floor(h * scale + 40)
        if f.band then want = math.max(f.minH or 120, want) end
        if math.abs((f:GetHeight() or 0) - want) > 1 then
            f:SetHeight(want)
        end
    end
    local acc = 0
    ns.OnUpdate(f, "SettingsTab.lua: live preview", function(_, elapsed)
        acc = acc + elapsed
        -- moving previews (o.smooth: a running bar) are drawn every frame, still ones 20× a second
        if not o.smooth and acc < 0.05 then return end
        acc = 0
        f.Paint()
    end)
    -- shown again (settings may have changed): measured anew
    f:SetScript("OnShow", function() f.maxW, f.maxH = nil, nil; f.Paint() end)
    f.Paint()
    f.ready = true
    return f
end

-- the preview stays at the top of the tab (above the scrolling settings): every
-- change can be watched while it is made. Design 3: a band over the whole width –
-- "IN GAME · LIVE" and a line on the left, the element on a dark field on the right
-- (narrow windows: only the field).  note: the line (default L.LIVE_NOTE)
local BAND_LEFT = 250
-- the band look on its own (pages that place their preview themselves: Cooldowns)
function UI.BandLook(live, note)
    live.band = true
    UI.Round(live, 3)
    UI.Skin(live, "panel", "borderDim")
    if live.line then live.line:Hide() end
    live.field = UI.Fill(live, "bg", "BORDER")
    live.field:SetAlpha(0.55)
    if not live.title then
        live.title = UI.Text(live, 10, "muted", nil, nil, true)
        live.title:SetText(ns.Upper(L.QOL_LIVE_BAND or L.QOL_LIVE))
    end
    live.note = UI.Text(live, 11, "textDim", "LEFT")
    live.note:SetWordWrap(true)
    live.note:SetJustifyV("TOP")
    live.note:SetText(note or L.LIVE_NOTE or "")
    live.note:SetWidth(BAND_LEFT - 34)
    function live.Band()
        local pad = (live:GetWidth() or 0) >= 620 and BAND_LEFT or 0
        if pad == live.lastPad then return end
        live.lastPad = pad
        live.leftPad = pad
        live.title:ClearAllPoints()
        live.title:SetPoint("TOPLEFT", 18, -16)
        live.title:SetShown(pad > 0)
        live.note:ClearAllPoints()
        live.note:SetPoint("TOPLEFT", live.title, "BOTTOMLEFT", 0, -8)
        live.note:SetShown(pad > 0)
        live.field:ClearAllPoints()
        live.field:SetPoint("TOPLEFT", pad > 0 and pad or 10, -10)
        live.field:SetPoint("BOTTOMRIGHT", -10, 10)
        live.stage:ClearAllPoints()
        live.stage:SetPoint("CENTER", live, "CENTER", pad / 2, 0)
        -- room in the left column for its line and the buttons below each other
        local n = live.actions and #live.actions or 0
        live.minH = pad > 0 and math.max(120, 76 + n * 30 + (live.extraH or 0)) or 120
        if live.actions then UI.PlaceActions(live) end
        if live.OnBand then live.OnBand(pad) end
    end
    live.Band()
    return live
end

function UI.StickyPreview(form, live, note)
    local pane = form.scroll:GetParent()
    live:SetParent(pane)
    live:ClearAllPoints()
    live:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    live:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -8, 0)
    UI.BandLook(live, note)
    form.sticky = live
    form.scroll:ClearAllPoints()
    form.scroll:SetPoint("TOPLEFT", live, "BOTTOMLEFT", 0, -12)
    form.scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -8, 0)
    -- the tab row came first: it moves under the band (the cards follow it)
    if form.areaBar then form:PlaceAreas(live) end
end

-- a preview box of its own (Notifications, Quick actions) in the band look:
-- wide and open = "IN GAME · LIVE", its line and the buttons (top to bottom) in a
-- left column; narrow or folded = one head row (caption · line · buttons on the
-- right, before box.toggle). box needs caption, sub, toggle (eye optional).
-- Returns where the field(s) start: left, top
function UI.PreviewBandParts(box, buttons, open, head)
    local w = box:GetWidth() or 0
    local band = open and w >= 760
    box.caption:ClearAllPoints()
    box.sub:ClearAllPoints()
    if box.eye then box.eye:SetShown(not band) end
    for _, b in ipairs(buttons) do b.baseW = b.baseW or b:GetWidth() end
    if band then
        box.caption:SetText(ns.Upper(L.QOL_LIVE_BAND or L.QOL_LIVE))
        box.caption:SetPoint("TOPLEFT", 18, -16)
        box.sub:SetPoint("TOPLEFT", box.caption, "BOTTOMLEFT", 0, -8)
        box.sub:SetWidth(BAND_LEFT - 36)
        box.sub:SetWordWrap(true)
        box.sub:SetJustifyH("LEFT")
        box.sub:Show()
        local y = 14
        for i = #buttons, 1, -1 do
            local b = buttons[i]
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 18, y)
            b:SetWidth(BAND_LEFT - 36)
            b:Show()
            y = y + (b:GetHeight() or 24) + 6
        end
        return BAND_LEFT, 10
    end
    box.caption:SetText(ns.Upper(box.headText or L.NTF_PREVIEW))
    box.caption:SetPoint("TOPLEFT", box.eye and 34 or 12, -11)
    box.sub:SetPoint("LEFT", box.caption, "RIGHT", 10, 0)
    box.sub:SetWordWrap(false)
    local prev = box.toggle
    for i = #buttons, 1, -1 do
        local b = buttons[i]
        b:ClearAllPoints()
        b:SetPoint("RIGHT", prev, "LEFT", prev == box.toggle and -8 or -6, 0)
        b:SetWidth(b.baseW)
        prev = b
    end
    box.sub:SetPoint("RIGHT", prev, "LEFT", -10, 0)
    return 10, head
end

-- the fold button: in the band at the right end of the left column, else top right
function UI.PreviewBandToggle(box, left)
    box.toggle:ClearAllPoints()
    if left > 10 then box.toggle:SetPoint("TOPRIGHT", box, "TOPLEFT", left - 14, -10)
    else box.toggle:SetPoint("TOPRIGHT", -8, -6) end
end

-- an empty tab of settings (filled by the caller, then form:Layout()): what the
-- tabbed pages (Quality of life, Notifications, …) put behind each tab
function UI.FormPane(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local form = UI.Form(pane)
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    pane.form = form
    pane.Refresh = function() form:Refresh() end
    pane.SearchHits = function(q) return form:Filter(q) end
    pane.SearchApply = function(q) form:Filter(q) end
    pane:Hide()
    return pane
end

function UI.SettingsPane(parent, fill)
    local pane = UI.FormPane(parent)
    ns.Safe(fill, pane.form)
    -- a tab per card (and "Simple" when the page names its rows in form.simpleLabels)
    if #pane.form.sections > 2 then ns.Safe(pane.form.Areas, pane.form, pane, pane.form.simpleLabels) end
    pane.form:Layout()
    return pane
end


-- extra (optional): more tabs between the main one and Settings, { { key, title }, ... };
-- their frames are ctl.extra[key] (SearchHits / SearchApply on a frame join the page search)
function UI.PageWithSettings(root, page, mainTitle, fill, extra)
    local holder = CreateFrame("Frame", nil, root)
    -- below the page's top tab row (window design 2.0: 45 high)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
    holder:SetPoint("BOTTOMRIGHT")
    local main = CreateFrame("Frame", nil, holder)
    main:SetAllPoints()
    local pane = UI.SettingsPane(holder, fill)
    local tabs = { main = main, settings = pane }
    local ctl = { main = main, settings = pane, extra = {} }
    local list = { { key = "main", title = mainTitle } }
    for _, e in ipairs(extra or {}) do
        local f = CreateFrame("Frame", nil, holder)
        f:SetAllPoints()
        f:Hide()
        tabs[e[1]], ctl.extra[e[1]] = f, f
        list[#list + 1] = { key = e[1], title = e[2] }
    end
    list[#list + 1] = { key = "settings", title = L.SETTINGS_TAB }
    local bar = UI.SubTabs(root, list, function(key)
        main:SetShown(key == "main")
        pane:SetShown(key == "settings")
        for k, f in pairs(ctl.extra) do
            f:SetShown(key == k)
            if key == k and f.OnTab then ns.Safe(f.OnTab) end
        end
        if key == "settings" then pane.Refresh() elseif ctl.mainShow then ns.Safe(ctl.mainShow, page) end
    end)
    -- the top right corner belongs to the page search
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", root, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("main")
    ctl.bar = bar

    -- after the page is built: page search and OnShow cover both tabs
    function ctl.Finish()
        local mainSearch, mainShow, mainEnter = page.Search, page.OnShow, page.SearchEnter
        ctl.mainShow = mainShow
        main.SearchHits = function(q) return mainSearch and (tonumber(mainSearch(q)) or 0) or 0 end
        main.SearchApply = function(q) if mainSearch then mainSearch(q) end end
        page.Search = function(q)
            if not (q or ""):find("%S") then
                if mainSearch then mainSearch(q or "") end
                pane.form:Filter("")
                bar:SetHits("main", nil); bar:SetHits("settings", nil)
                return 0
            end
            return UI.TabSearch(bar, tabs, q)
        end
        page.SearchEnter = function()
            if bar.current == "settings" then pane.form:JumpFirst() elseif mainEnter then mainEnter() end
        end
        -- the main tab is kept up to date also behind the settings (its search reads it)
        page.OnShow = function(...)
            if mainShow then mainShow(...) end
            if bar.current == "settings" then pane.Refresh() end
        end
        page.ShowSettings = function() bar:Select("settings") end
        page.ShowMain = function() bar:Select("main") end
        pane.form.reveal = page.ShowSettings
    end
    return main, ctl
end

-- buttons that belong to the element shown (preview, place it, …): in the
-- live preview's top right corner instead of a line of their own
--   UI.PreviewActions(live, { { text, fn, icon = , tip = , width = }, ... })
function UI.PreviewActions(live, list)
    live.actions = live.actions or {}
    for i = #list, 1, -1 do
        local d = list[i]
        local b = UI.Button(live, d[1], d.width or 110, 24, d[2], d.icon)
        if d.tip then b.tip = { d.tip } end
        b:SetFrameLevel(live:GetFrameLevel() + 5)
        live.actions[#live.actions + 1] = b
    end
    -- a band measures its left column anew (room for the buttons)
    if live.Band then live.lastPad = nil; live.Band() else UI.PlaceActions(live) end
    return live.actions
end
-- (right to left in the top right corner; in a band: left to right under its line)
function UI.PlaceActions(live)
    local prev
    local band = live.band and (live.leftPad or 0) > 0
    local n = #live.actions
    for k = 1, n do
        -- (actions are kept right to left: in the band the first one ends up on top)
        local b = live.actions[k]
        b:ClearAllPoints()
        if band then
            b.baseW = b.baseW or b:GetWidth()
            b:SetWidth(BAND_LEFT - 36)
            if prev then b:SetPoint("BOTTOMLEFT", prev, "TOPLEFT", 0, 6) else b:SetPoint("BOTTOMLEFT", live, "BOTTOMLEFT", 18, 14) end
        else
            if b.baseW then b:SetWidth(b.baseW) end
            if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("TOPRIGHT", live, "TOPRIGHT", -6, -6) end
        end
        prev = b
    end
end

---------------------------------------------------------------------------
-- A small check box (square, accent when on)
--   UI.CheckBox(parent, get, set, size)
---------------------------------------------------------------------------
function UI.CheckBox(parent, get, set, size)
    size = size or 14
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(size, size)
    UI.Skin(b, "input", "border")
    b.mark = UI.Icon(b, "check", size - 2, "bg")
    b.mark:SetPoint("CENTER")
    function b:Refresh()
        local on = get() and true or false
        if on then
            self:SetBackdropColor(Theme.Color("accent")); self:SetBackdropBorderColor(Theme.Color("accent"))
        else
            self:SetBackdropColor(Theme.Color("input")); self:SetBackdropBorderColor(Theme.Color("border"))
        end
        self.mark:SetShown(on)
    end
    b:SetScript("OnClick", function(self) ns.Safe(set, not get()); self:Refresh() end)
    b:Refresh()
    return b
end

---------------------------------------------------------------------------
-- "Where it shows": the same card on every page with an element on the screen –
-- Solo / Group / Raid and Always / In combat / Out of combat (the values of
-- Profiles & Presets › Visibility).   UI.WhereSection(form, id)
---------------------------------------------------------------------------
local function whereLists()
    return { { "solo", L.VIS_SOLO }, { "party", L.VIS_GROUP }, { "raid", L.VIS_RAID } },
        { { value = "any", text = L.VIS_ALWAYS }, { value = "combat", text = L.VIS_COMBAT }, { value = "nocombat", text = L.VIS_NOCOMBAT } }
end
-- "group + raid · always"
function UI.WhereSummary(id)
    local V = ns.Visibility
    if not V then return "" end
    local _, WHEN = whereLists()
    local solo, party, raid, combat = V.Get(id)
    local where
    if solo and party and raid then where = L.VIS_EVERYWHERE
    else
        local on = {}
        if solo then on[#on + 1] = L.VIS_SOLO end
        if party then on[#on + 1] = L.VIS_GROUP end
        if raid then on[#on + 1] = L.VIS_RAID end
        where = #on == 0 and L.VIS_NOWHERE or UI.SummaryWord(table.concat(on, " + "):lower())
    end
    for _, w in ipairs(WHEN) do if w.value == combat then return where .. " · " .. UI.SummaryWord(w.text) end end
    return where
end
-- three check boxes Solo / Group / Raid in one line (f:Refresh())
function UI.WhereShowIn(parent, id, changed)
    local V = ns.Visibility
    local FIELDS = whereLists()
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(240, 20)
    f.checks = {}
    local x = 0
    for i, fd in ipairs(FIELDS) do
        local field = fd[1]
        local c = UI.CheckBox(f, function() return (select(i, V.Get(id))) end,
            function(v) V.Set(id, field, v and true or false); if changed then changed() end end)
        c:SetPoint("LEFT", x, 0)
        local t = UI.Text(f, 12, "textDim")
        t:SetPoint("LEFT", c, "RIGHT", 7, 0)
        t:SetText(fd[2])
        x = x + 22 + math.max(44, math.ceil(t:GetStringWidth() or 40)) + 14
        f.checks[#f.checks + 1] = c
    end
    f:SetWidth(math.max(120, x - 14))
    function f:Refresh() for _, c in ipairs(self.checks) do c:Refresh() end end
    return f
end
-- Always / In combat / Out of combat
function UI.WhereWhen(parent, id, width, changed)
    local V = ns.Visibility
    local _, WHEN = whereLists()
    return UI.Segmented(parent, width or 280, WHEN, function() local _, _, _, c = V.Get(id); return c end,
        function(v) V.Set(id, "combat", v); if changed then changed() end end)
end

-- "Click-through" of a movable element as a settings row (the same switch as in
-- its unlock-mode menu); keys: one mover key or several (all switched together)
function UI.ClickThroughRow(section, keys, o)
    if type(keys) ~= "table" then keys = { keys } end
    local M = ns.Movers
    o = o or {}
    return section:Toggle(L.MOVE_CLICK_THROUGH, function()
        for _, k in ipairs(keys) do if M and M.ClickThrough(k) then return true end end
        return false
    end, function(v)
        for _, k in ipairs(keys) do if M then M.ToggleClickThrough(k, v and true or false, true) end end
    end, { tip = L.MOVE_CLICK_THROUGH_TIP, col = o.col, show = function()
        if not M then return false end
        local any = false
        for _, k in ipairs(keys) do if M.CanClickThrough(k) then any = true end end
        return any and (not o.show or o.show())
    end })
end

function UI.WhereSection(form, id, o)
    local V = ns.Visibility
    if not V then return nil end
    o = o or {}
    local _, WHEN = whereLists()
    local sec = form:Section(L.VIS_WHERE, { show = o.show, summary = function() return UI.WhereSummary(id) end })
    sec:Control(L.VIS_SHOW_IN, function(row, changed) return UI.WhereShowIn(row, id, changed) end, { width = 240, tip = L.VIS_WHERE_TIP })
    sec:Segment(L.VIS_WHEN, WHEN, function() local _, _, _, c = V.Get(id); return c end,
        function(v) V.Set(id, "combat", v) end, { width = 280 })
    UI.ClickThroughRow(sec, o.ct or id)
    return sec
end
