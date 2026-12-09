-- Module settings live in the module's own page, in a tab "Settings".
--   UI.SettingsPane(parent, fill)                 -- a settings form as tab content (pages with tabs)
--   local content, tabs = UI.PageWithSettings(root, page, mainTitle, fill)
--   ... build the page in content ... ; tabs.Finish()   -- pages without tabs
-- fill(form) adds the sections. The page search covers both tabs, the global
-- search jumps into the settings tab, ns.Window.ShowSettings(key) opens it.
local _, ns = ...
local UI, L = ns.UI, ns.L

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
        local room = (f:GetWidth() or 0) - 24
        local scale = (room > 0 and w > room) and room / w or 1
        if o.fixed then
            local roomH = (f:GetHeight() or 0) - 40
            if roomH > 0 and h * scale > roomH then scale = roomH / h end
        end
        f.stage:SetScale(math.max(0.2, scale))
        if o.fixed then return end
        local want = math.floor(h * scale + 40)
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
-- change can be watched while it is made
function UI.StickyPreview(form, live)
    local pane = form.scroll:GetParent()
    live:SetParent(pane)
    live:ClearAllPoints()
    live:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    live:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -8, 0)
    if not live.title then
        live.title = UI.Text(live, 10, "muted", nil, nil, true)
        live.title:SetPoint("TOPLEFT", 10, -7)
        live.title:SetText(ns.Upper(L.QOL_LIVE))
    end
    form.scroll:ClearAllPoints()
    form.scroll:SetPoint("TOPLEFT", live, "BOTTOMLEFT", 0, -8)
    form.scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -8, 0)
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
    local prev
    for i = #list, 1, -1 do
        local d = list[i]
        local b = UI.Button(live, d[1], d.width or 110, 24, d[2], d.icon)
        if d.tip then b.tip = { d.tip } end
        b:SetFrameLevel(live:GetFrameLevel() + 5)
        if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("TOPRIGHT", live, "TOPRIGHT", -6, -6) end
        prev = b
        live.actions[#live.actions + 1] = b
    end
    return live.actions
end
