-- "Modules" page: switch whole modules on/off. Their settings are in each
-- module's own page (tab "Settings"); the gear button opens it.
-- Modules are on by default (their windows start switched off); each player
-- decides for themselves.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

-- group: where setup step 1 lists it (raid, guild, extras); every module of
-- the addon is here, so each one can be switched off
local MODULES = {
    { key = "cooldowns", settings = true, icon = "timer", page = "cooldowns", group = "raid" },
    { key = "council", settings = true, icon = "gem", page = "council", group = "raid" },
    { key = "blessings", settings = true, icon = "sparkles", page = "blessings", group = "raid" },
    { key = "readycheck", settings = true, icon = "check", page = "readycheck", group = "raid" },
    { key = "macros", settings = true, icon = "scroll-text", page = "macros", group = "raid" },
    { key = "attune", icon = "shield", page = "attune", group = "raid" },
    { key = "community", icon = "crown", page = "community", group = "guild" },
    { key = "professions", settings = true, icon = "scroll-text", page = "professions", group = "guild" },
    { key = "feed", settings = true, icon = "newspaper", page = "feed", group = "guild" },
    { key = "stats", icon = "badge-check", page = "stats", group = "guild" },
    { key = "runs", settings = true, icon = "flag", page = "runs", group = "guild" },
    { key = "achievements", settings = true, icon = "trophy", page = "achievements", group = "guild" },
    { key = "quickbar", settings = true, icon = "zap", page = "quick", group = "extras" },
    { key = "qol", settings = true, icon = "sparkles", page = "qol", group = "extras" },
    { key = "tooltips", settings = true, icon = "message-circle", page = "tooltips", group = "extras" },
    { key = "notifylog", settings = true, icon = "bell", page = "notifications", section = "NLOG_SECTION", group = "extras" },
    { key = "greet", settings = true, icon = "message-circle", page = "quick", section = "QK_K_GREET", group = "extras" },
    { key = "bugs", icon = "bug", group = "extras" },
    { key = "features", settings = true, icon = "sparkles", page = "notifications", section = "FEAT_SECTION", group = "extras" },
}
-- the debug module: only in the development build
if ns.devBuild then MODULES[#MODULES + 1] = { key = "debug", settings = true, icon = "bug", page = "debug", group = "extras" } end
ns.MODULE_LIST = MODULES

local function settings() return ns.Database.Settings() end


UI.AddPage("modules", L.PAGE_MODULES, 89, function(content, page)
    local form = UI.Form(content)
    page.Search = function(text) return form:Filter(text) end
    page.SearchEnter = function() form:JumpFirst() end
    page.head = L.HEAD_MODULES
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    local st = settings()
    -- (the switch as set: a module switched on here loads only after the reload)
    local function isOn(key)
        return function()
            local DB, need = ns.Database, ns.Database.MODULE_NEEDS[key]
            return DB.ModuleWanted(key) and (need == nil or DB.ModuleWanted(need))
        end
    end
    -- several at once: the switches only mark the change, the bar on top
    -- reloads once for all of them (or takes them back)
    local function switch(key, v)
        ns.Database.SetModule(key, v)
    end
    local gears = {}
    local function updateGears()
        for _, g in ipairs(gears) do
            local p = ns.Window.Page(g.page)
            g:SetShown(ns.Database.ModuleOn(g.key) and p ~= nil and ns.Window.PageVisible(p))
        end
    end

    -- every module: icon, name, a short line, switch (two columns, by group); what it does in the tooltip.
    -- The settings of a module are in its own page (tab "Settings", gear button).
    -- switched in the setup (or the addon list) but not loaded / unloaded yet
    local function names(list)
        local t = {}
        for _, key in ipairs(list) do t[#t + 1] = L["PAGE_" .. key:upper()] or key end
        return table.concat(t, ", ")
    end
    local pending = form:Section(L.MOD_PENDING, { show = function() return ns.Database.ReloadNeeded() end })
    pending:Info(L.MOD_PENDING_OFF, function() local _, off = ns.Database.PendingChanges(); return names(off) end,
        { col = 0, show = function() local _, off = ns.Database.PendingChanges(); return #off > 0 end })
    pending:Info(L.MOD_PENDING_ON, function() local on = ns.Database.PendingChanges(); return names(on) end,
        { col = 0, show = function() local on = ns.Database.PendingChanges(); return #on > 0 end })
    pending:Buttons({ { L.MOD_RELOAD_NOW, function() ns.Reload() end, width = 170, icon = "rotate-ccw" },
        { L.MOD_PENDING_UNDO, function()
            local on, off = ns.Database.PendingChanges()
            for _, key in ipairs(on) do ns.Database.SetModule(key, false) end
            for _, key in ipairs(off) do ns.Database.SetModule(key, true) end
            form:Refresh()
        end, width = 140, icon = "x" } }, { col = 0 })
    local groups = {}
    for _, g in ipairs({ "guild", "raid", "extras" }) do
        groups[g] = form:Section(L["MOD_GROUP_" .. g:upper()], { wide = true, grid = true })
    end
    for _, m in ipairs(MODULES) do
      -- (loot council and professions are always on: no switch)
      if not ns.Database.ModuleRequired(m.key) then
        local mods = groups[m.group or "extras"]
        local name = L["PAGE_" .. m.key:upper()] or m.key
        local toggle, row = mods:Toggle(name, isOn(m.key), function(v) switch(m.key, v); updateGears(); form:Refresh() end,
            { tip = L["MOD_" .. m.key:upper() .. "_TEXT"], height = 44 })
        -- the same icon as the page in the menu
        row.icon = UI.Icon(row, Theme.PageIcon(m.key) or m.icon, 19, "textDim")
        row.icon:SetPoint("LEFT", 20, 0)
        row.labelLeft = 48
        local sub = L["MOD_" .. m.key:upper() .. "_SUB"]
        if sub then
            -- (placed with the name by the row's Fit: both centred as one block)
            row.sub = UI.Text(row, 10.5, "textDim", "LEFT")
            row.sub:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
            row.sub:SetWordWrap(false)
            row.sub:SetText(sub)
        else
            row.label:SetPoint("LEFT", 48, 0)
        end
        row.searchText = L["MOD_" .. m.key:upper() .. "_TEXT"] or ""
        if m.settings then
            local gear = UI.IconButton(row, "settings", 24, function() ns.Window.ShowSettings(m.page, m.section and L[m.section]) end)
            gear:SetPoint("RIGHT", toggle, "LEFT", -10, 0)
            gear.tip = L.MOD_OPEN_SETTINGS
            gear.key, gear.page = m.key, m.page
            gears[#gears + 1] = gear
        end
      end
    end

    -- who sees the loot council page (stays here: a hidden page cannot switch itself back on)
    local council = form:Section(L.PAGE_COUNCIL, { show = isOn("council") })
    council:Toggle(L.SET_COUNCIL_ONLY, function() return st.modules.councilOnlyMembers end, function(v)
        st.modules.councilOnlyMembers = v
        ns.Window.BuildNav()
        ns.Fire("LG_MODULES")
        updateGears()
    end, { tip = L.SET_COUNCIL_ONLY_TIP })
    -- the page is hidden for you: your popup option lives here
    council:Toggle(L.LC_AUTOPASS, function() return st.lcAutoPass end, function(v) st.lcAutoPass = v end,
        { col = 2, tip = L.LC_AUTOPASS_TIP, show = function() return ns.Council ~= nil and not ns.Council.PageAllowed() end })

    page.OnShow = function()
        updateGears()
        form:Refresh()
    end
    -- switched elsewhere (power button in the menu, guide): the switches follow
    ns.On("LG_MODULES", function()
        if content:IsVisible() then updateGears(); form:Refresh() end
    end)
end, { section = "settings", icon = "badge-check", group = "general" })

---------------------------------------------------------------------------
-- A module switched off is not loaded, so its page is not there either. Its menu
-- entry stays anyway – under "Inactive", dimmed, with the power button that
-- switches it back on (asks, then reloads). Loaded, the module's own page
-- replaces this stand-in.
---------------------------------------------------------------------------
local STAND_INS = {
    { "feed", 20, "guild", "newspaper" }, { "community", 25, "guild", "crown" },
    { "blessings", 33, "raid", "sparkles" }, { "attune", 45, "raid", "shield" }, { "readycheck", 47, "raid", "check" },
    { "cooldowns", 50, "raid", "timer" }, { "runs", 52, "raid", "flag" }, { "qol", 55, "raid", "zap" },
    { "macros", 57, "raid", "scroll-text" }, { "stats", 70, "me", "badge-check" }, { "achievements", 72, "me", "trophy" },
}
ns.On("PLAYER_LOGIN", function()
    for _, s in ipairs(STAND_INS) do
        local key = s[1]
        if not ns.Database.ModuleLoaded(key) and not (ns.Window.Page and ns.Window.Page(key)) then
            UI.AddPage(key, L["PAGE_" .. key:upper()] or key, s[2], function(content)
                local note = UI.Text(content, 13, "muted", "CENTER")
                note:SetPoint("CENTER")
                note:SetText(L.MOD_OFF_PAGE)
            end, { section = s[3], icon = s[4], module = key })
        end
    end
    if ns.Window.BuildNav then ns.Safe(ns.Window.BuildNav) end
end)
