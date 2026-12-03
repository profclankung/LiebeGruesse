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
--   UI.StickyPreview(form, live)                -- stays above the scrolling settings
---------------------------------------------------------------------------
function UI.LivePreview(paint, o)
    o = o or {}
    local f = CreateFrame("Frame")
    f.bg = UI.Fill(f, "input", "BACKGROUND")
    f.bg:SetAllPoints()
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
        if acc < 0.05 then return end
        acc = 0
        f.Paint()
    end)
    f:SetScript("OnShow", function() f.Paint() end)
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

function UI.SettingsPane(parent, fill)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local form = UI.Form(pane)
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    ns.Safe(fill, form)
    form:Layout()
    pane.form = form
    pane.Refresh = function() form:Refresh() end
    pane.SearchHits = function(q) return form:Filter(q) end
    pane.SearchApply = function(q) form:Filter(q) end
    pane:Hide()
    return pane
end

local TAB_H = 34

function UI.PageWithSettings(root, page, mainTitle, fill)
    local holder = CreateFrame("Frame", nil, root)
    holder:SetPoint("TOPLEFT", 0, -TAB_H)
    holder:SetPoint("BOTTOMRIGHT")
    local main = CreateFrame("Frame", nil, holder)
    main:SetAllPoints()
    local pane = UI.SettingsPane(holder, fill)
    local tabs = { main = main, settings = pane }
    local ctl = { main = main, settings = pane }
    local bar = UI.SubTabs(root, { { key = "main", title = mainTitle }, { key = "settings", title = L.SETTINGS_TAB } }, function(key)
        main:SetShown(key == "main")
        pane:SetShown(key == "settings")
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
