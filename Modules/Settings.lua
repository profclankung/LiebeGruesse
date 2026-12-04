-- Settings pages: "General" and "Appearance"
local _, ns = ...
local UI, Theme, L, Items = ns.UI, ns.Theme, ns.L, ns.Items

local ROLE_LABELS = {
    { "accent", "COLOR_ACCENT" }, { "text", "COLOR_TEXT" }, { "textDim", "COLOR_TEXT_DIM" }, { "muted", "COLOR_MUTED" },
    { "bg", "COLOR_BG" }, { "sidebar", "COLOR_SIDEBAR" }, { "header", "COLOR_HEADER" }, { "panel", "COLOR_PANEL" },
    { "rowAlt", "COLOR_ROW_ALT" }, { "input", "COLOR_INPUT" }, { "border", "COLOR_BORDER" }, { "borderDim", "COLOR_BORDER_DIM" },
    { "button", "COLOR_BUTTON" }, { "buttonHot", "COLOR_BUTTON_HOT" }, { "accentDim", "COLOR_ACCENT_DIM" },
    { "good", "COLOR_GOOD" }, { "warn", "COLOR_WARN" }, { "bad", "COLOR_BAD" },
}

UI.AddPage("general", L.PAGE_GENERAL, 1, function(content, page)
    local settings = ns.Database.Settings()
    local form = UI.Form(content)
    page.Search = function(text) return form:Filter(text) end
    page.SearchEnter = function() form:JumpFirst() end
    page.head = L.HEAD_GENERAL
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    -- most important first: who you are (main, alts, guild, role), then the
    -- interface switches, then sharing settings
    -- (title kept: the setup assistant jumps here by it)
    local chars = form:Section(L.SET_CHARACTERS)
    chars:Edit(L.SET_MAIN_SHORT, function() return ns.Database.Char().main end, function(v)
        local old = ns.Database.Char().main
        ns.Database.Char().main = v ~= "" and v or nil
        if old ~= ns.Database.Char().main then ns.Profile.Update(true) end
    end, { placeholder = L.SET_MAIN_PLACEHOLDER, tip = L.SET_MAIN })
    chars:Toggle(L.SET_AUTO_ALTS, function() return ns.Account.Settings().autoAlts end,
        function(v) ns.Account.Settings().autoAlts = v; ns.Profile.Update(true) end, { tip = L.SET_AUTO_ALTS_TIP })
    chars:Edit(L.SET_HOME_GUILD, function() return ns.Account.Settings().homeGuild end, function(v)
        ns.Account.Settings().homeGuild = (v ~= "" and v) or "Liebe Grüße"
        ns.Profile.Update(true)
    end, { tip = L.SET_HOME_GUILD_TIP })
    chars:Note(L.SET_ACCOUNT_CHARS:format(#ns.Account.Alts() + 1, ns.Names.Display(ns.Account.Main() or ns.Names.Me())),
        { height = 26, show = function() return ns.Account.Settings().autoAlts end })
    -- group role (was its own one-line "Group" section)
    chars:Dropdown(L.ROLE_AUTO, function()
        return { { value = "auto", text = L.ROLE_FROM_TALENTS }, { value = "TANK", text = L.ROLE_TANK },
            { value = "HEALER", text = L.ROLE_HEALER }, { value = "DAMAGER", text = L.ROLE_DAMAGE }, { value = "off", text = L.OFF } }
    end, function() return ns.QoL.Setting() end, function(v) ns.Database.Char().role = v; ns.QoL.Resume(); ns.QoL.ApplyRole(true) end,
        { tip = L.ROLE_AUTO_TIP })

    local s = form:Section(L.SET_INTERFACE)
    s:Toggle(L.SET_MINIMAP, function() return not settings.minimap.hide end,
        function(v) settings.minimap.hide = not v; UI.UpdateMinimap() end)
    s:Toggle(L.WN_SETTING, function() return ns.WhatsNew.Settings().whatsNew end,
        function(v) ns.WhatsNew.Settings().whatsNew = v end, { tip = L.WN_SETTING_TIP })
    s:Toggle(L.SETUP_AUTO, function() return ns.Setup.AutoEnabled() end,
        function(v) ns.Database.Settings().setupHint = v end, { tip = L.SETUP_AUTO_TIP })
    s:Buttons({ { L.SETUP_TITLE, function() ns.Setup.Show() end, width = 170, icon = "badge-check", tip = L.SETUP_BUTTON_TIP } })
    s:Buttons({ { L.WN_OPEN, function() ns.Window.Show("patchnotes") end, width = 170, icon = "scroll-text" },
        { L.PAGE_MODULES, function() ns.Window.Show("modules") end, width = 150, icon = "badge-check", tip = L.SET_MODULES_MOVED },
        { L.TIPS_OPEN, function() ns.Window.Show("tooltips") end, width = 170, icon = "message-circle" } })

    local share = form:Section(L.SET_SHARE)
    share:Note(L.SET_SHARE_HINT)
    share:Buttons({
        { L.SHARE_PART_cooldowns, function() ns.Share.ShowExport({ "cooldowns" }) end, width = 150, icon = "timer" },
        { L.SHARE_PART_council, function() ns.Share.ShowExport({ "council" }) end, width = 150, icon = "gem" },
        { L.SHARE_PART_look, function() ns.Share.ShowExport({ "look" }) end, width = 130, icon = "palette" },
        { L.SHARE_ALL, function() ns.Share.ShowExport(ns.Share.ORDER) end, width = 130, icon = "scroll-text" },
    })
    share:Buttons({ { L.SHARE_IMPORT, function() ns.Share.ShowImport() end, width = 180, icon = "rotate-ccw" } })

    form:Layout()
    page.OnShow = function() form:Refresh() end
end, { section = "top", icon = "settings" })

UI.AddPage("appearance", L.PAGE_APPEARANCE, 1.5, function(content, page)
    local theme = ns.Database.Settings().theme
    local TD = ns.Database.DEFAULTS and ns.Database.DEFAULTS.settings.theme or {}
    page.head = L.HEAD_APPEARANCE
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -38)
    holder:SetPoint("BOTTOMRIGHT")
    local tabs = {}
    local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end
    -- the rows know their default (a dot marks changed ones)
    local function tget(key, fallback)
        return UI.WithDefault(function() local v = theme[key]; if v == nil then v = fallback end; return v end,
            function() local d = TD[key]; if d == nil then d = fallback end; return d end)
    end

    -- style: theme and font
    tabs.style = UI.SettingsPane(holder, function(form)
        local w = form:Section(L.SET_LOOK)
        w:Dropdown(L.SET_THEME, function()
            local list = {}
            for _, p in ipairs(Theme.Presets()) do list[#list + 1] = { value = p.key, text = Theme.PresetLabel(p) } end
            return list
        end, function() return Theme.ActiveKey() end, function(v) Theme.SetPreset(v) end,
            { width = 260, tip = Theme.EUIAvailable() and L.SET_THEME_EUI_TIP or nil })
        w:Segment(L.SET_TONE, { { value = "warm", text = L.SET_TONE_WARM }, { value = "neutral", text = L.SET_TONE_NEUTRAL },
                { value = "theme", text = L.SET_TONE_THEME } },
            tget("tone", Theme.TONE_DEFAULT), function(v) theme.tone = v; Theme.Apply() end, { tip = L.SET_TONE_TIP, width = 260 })
        w:Dropdown(L.FONT, function() return Theme.Fonts() end, tget("font"),
            function(v) theme.font = v; Theme.Apply() end)
        w:Segment(L.SET_FONT_WEIGHT, { { value = "normal", text = L.SET_WEIGHT_NORMAL }, { value = "strong", text = L.SET_WEIGHT_STRONG }, { value = "bold", text = L.SET_WEIGHT_BOLD } },
            tget("weight", "strong"), function(v) theme.weight = v; Theme.Apply() end,   -- weights exist for Barlow only
            { tip = L.SET_WEIGHT_TIP, show = function() return theme.font == "Barlow" or (theme.font == "Expressway" and not Theme.HasExpressway()) end })
        w:Slider(L.SET_FONT_SCALE, 0.8, 1.4, 0.05, tget("fontScale"),
            function(v) theme.fontScale = v; ns.Debounce("theme-font", 0.25, function() Theme.Apply(true) end) end,
            { defer = true, fmt = pct })
    end)

    -- window: size, transparency, header
    tabs.window = UI.SettingsPane(holder, function(form)
        local w = form:Section(L.APP_TAB_WINDOW)
        w:Slider(L.SCALE, 0.6, 1.4, 0.05, tget("windowScale"),
            function(v) theme.windowScale = v; if ns.Window and ns.Window.ApplyLook then ns.Window.ApplyLook() end end,
            { defer = true, fmt = pct })
        w:Slider(L.OPACITY, 0.3, 1, 0.05, tget("windowAlpha"),
            function(v) theme.windowAlpha = v; ns.Debounce("theme-apply", 0.1, Theme.Apply) end, { fmt = pct })
        w:Toggle(L.SET_HEADER_MAPS, UI.WithDefault(function() return theme.headerMaps ~= false end, function() return true end),
            function(v) theme.headerMaps = v; ns.Window.UpdateMap() end, { tip = L.SET_HEADER_MAPS_TIP })
    end)

    -- motion: one card per pace, each playing its own motion
    local cards = {}
    local function refreshCards() for _, c in ipairs(cards) do c.Refresh() end end
    local function choose(v)
        theme.motion = v
        refreshCards()
        if tabs.motion then tabs.motion.Refresh() end
    end
    tabs.motion = UI.SettingsPane(holder, function(form)
        local mo = form:Section(L.SET_MOTION)
        mo:Note(L.MOTION_CHOOSE .. " – " .. L.SET_MOTION_TIP, { height = 44 })
        -- the cards side by side (the UI addon's look): "IN USE" above the one in
        -- use, title and pace, a preview that plays the pace, what it does, a button
        local row = CreateFrame("Frame", nil, form.scroll)
        local CARD_H = 22 + 64 + UI.MOTION_GRID_H + 70 + 52
        for _, key in ipairs({ "off", "relaxed", "snappy" }) do
            local up = key:upper()
            local card = CreateFrame("Frame", nil, row, "BackdropTemplate")
            UI.Round(card, 4)
            card.inUse = UI.Text(row, 11, "accent", "CENTER", nil, true)
            card.inUse:SetPoint("BOTTOM", card, "TOP", 0, 6)
            card.inUse:SetText(ns.Upper(L.MOTION_IN_USE))
            card.topLine = card:CreateTexture(nil, "OVERLAY")
            card.topLine:SetColorTexture(1, 1, 1, 0.35)
            card.topLine:SetPoint("TOPLEFT", 3, 0); card.topLine:SetPoint("TOPRIGHT", -3, 0); card.topLine:SetHeight(2)
            card.title = UI.Text(card, 17, "text", "CENTER", nil, true)
            card.title:SetPoint("TOP", 0, -16)
            card.title:SetText(L["MOTION_" .. up])
            card.sub = UI.Text(card, 10, "muted", "CENTER", nil, true)
            card.sub:SetPoint("TOP", card.title, "BOTTOM", 0, -4)
            card.sub:SetText(ns.Upper(L["MOTION_" .. up .. "_SUB"]))
            local stage = CreateFrame("Frame", nil, card, "BackdropTemplate")
            UI.Round(stage, 3)
            stage:SetBackdropColor(0, 0, 0, 0.45)
            stage:SetBackdropBorderColor(1, 1, 1, 0.06)
            stage:SetPoint("TOPLEFT", 14, -64)
            stage:SetPoint("TOPRIGHT", -14, -64)
            stage:SetHeight(UI.MOTION_GRID_H)
            card.preview = UI.MotionPreview(stage, key, true)
            card.preview:SetPoint("TOPLEFT", 0, -4)
            card.preview:SetPoint("TOPRIGHT", 0, -4)
            card.desc = UI.Text(card, 11, "textDim", "CENTER")
            card.desc:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 6, -12)
            card.desc:SetPoint("TOPRIGHT", stage, "BOTTOMRIGHT", -6, -12)
            card.desc:SetWordWrap(true)
            if card.desc.SetMaxLines then card.desc:SetMaxLines(3) end
            card.desc:SetText(L["MOTION_" .. up .. "_DESC"])
            card.use = UI.Button(card, L.MOTION_USE, 120, 32, function() choose(key) end)
            card.use:SetPoint("BOTTOMLEFT", 14, 14)
            card.use:SetPoint("BOTTOMRIGHT", -14, 14)
            function card.Refresh()
                local on = UI.Motion.Preset() == key
                local r, g, b = Theme.Color("accent")
                card:SetBackdropColor(UI.LOOK.dark[1], UI.LOOK.dark[2], UI.LOOK.dark[3], 0.9)
                if on then card:SetBackdropBorderColor(r, g, b, 1) else card:SetBackdropBorderColor(1, 1, 1, 0.12) end
                card.inUse:SetShown(on)
                card.topLine:SetShown(not on)
                card.title:SetTextColor(Theme.Color(on and "accent" or "text"))
                card.sub:SetTextColor(Theme.Color(on and "accent" or "muted"))
                card.use:SetText(on and L.MOTION_IN_USE or L.MOTION_USE)
                card.use.lgAccent = on
                card.use:SetEnabled(not on)
                UI.PaintButton(card.use, false)
            end
            card.Refresh()
            cards[#cards + 1] = card
        end
        local function place()
            local w = row:GetWidth() or 0
            if w <= 0 then return end
            local cw = (w - 2 * 14) / 3
            for i, card in ipairs(cards) do
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * (cw + 14), -22)
                card:SetSize(cw, CARD_H - 22)
            end
        end
        row:SetScript("OnSizeChanged", place)
        mo:Custom(row, CARD_H + 8)
    end)

    -- on screen: one look for everything the addon puts on the screen
    -- (reminders, cooldowns, buffs, helpers); "own" keeps each element's look
    tabs.hud = UI.SettingsPane(holder, function(form)
        local function hset(key) return function(v) theme[key] = v; ns.Debounce("theme-hud", 0.15, Theme.RefreshHud) end end
        local texts = form:Section(L.HUD_TEXTS)
        texts:Segment(L.HUD_OUTLINE, { { value = "auto", text = L.HUD_OWN }, { value = "OUTLINE", text = L.HUD_OUTLINE_THIN }, { value = "THICKOUTLINE", text = L.HUD_OUTLINE_THICK },
                { value = "SHADOW", text = L.HUD_OUTLINE_SHADOW }, { value = "NONE", text = L.HUD_OUTLINE_NONE } },
            tget("hudOutline", "auto"), hset("hudOutline"), { tip = L.HUD_OUTLINE_TIP, width = 380 })
        texts:Segment(L.HUD_TIME, { { value = "auto", text = L.HUD_OWN }, { value = "short", text = "5m · 42s" },
                { value = "clock", text = "5:03" }, { value = "long", text = "5m 3s" } },
            tget("timeFormat", "auto"), hset("timeFormat"), { tip = L.HUD_TIME_TIP, width = 320 })
        local icons = form:Section(L.HUD_ICONS)
        icons:Slider(L.HUD_ICON_CROP, 0, 0.3, 0.01, tget("iconCrop", 0.08), hset("iconCrop"),
            { fmt = function(v) return ("%d%%"):format(v * 100 + 0.5) end, tip = L.HUD_ICON_CROP_TIP })
        icons:Slider(L.HUD_ICON_BORDER, -1, 4, 1, UI.WithDefault(function() return theme.iconBorder or -1 end, function() return -1 end),
            function(v) theme.iconBorder = v >= 0 and v or nil; ns.Debounce("theme-hud", 0.15, Theme.RefreshHud) end,
            { fmt = function(v) return v < 0 and L.HUD_OWN or ("%d px"):format(v) end })
        icons:Segment(L.HUD_ICON_COLOR, { { value = "auto", text = L.HUD_OWN }, { value = "black", text = L.HUD_BLACK },
                { value = "accent", text = L.HUD_ACCENT }, { value = "class", text = L.HUD_CLASS } },
            tget("iconBorderColor", "auto"), hset("iconBorderColor"), { tip = L.HUD_ICON_COLOR_TIP, width = 320 })
        local glow = form:Section(L.HUD_GLOW)
        glow:Dropdown(L.HUD_GLOW_STYLE, function()
            local out = { { value = "", text = L.HUD_OWN } }
            for _, c in ipairs(ns.Glows.Choices()) do out[#out + 1] = c end
            return out
        end, tget("glow", ""), function(v) theme.glow = v ~= "" and v or nil; ns.Debounce("theme-hud", 0.15, Theme.RefreshHud) end,
            { tip = L.HUD_GLOW_TIP, swatch = {
                function() local c = theme.glowColor or { 1, 0.8, 0.2 }; return c[1], c[2], c[3], nil, c.m end,
                function(r, g, b, _, m) theme.glowColor = UI.ColorTable(r, g, b, nil, m); ns.Debounce("theme-hud", 0.15, Theme.RefreshHud) end } })
        local bars = form:Section(L.HUD_BARS)
        bars:Dropdown(L.HUD_BAR_TEXTURE, function()
            local out = { { value = "", text = L.HUD_OWN } }
            for _, t in ipairs(Theme.Textures()) do out[#out + 1] = t end
            return out
        end, tget("barTexture", ""), function(v) theme.barTexture = v ~= "" and v or nil; ns.Debounce("theme-hud", 0.15, Theme.RefreshHud) end,
            { tip = L.HUD_BAR_TIP })
        form:Section(L.HUD_NOTE_TITLE):Note(L.HUD_NOTE)
    end)

    -- colors of the theme
    tabs.colors = UI.SettingsPane(holder, function(form)
        local c = form:Section(L.SET_COLORS)
        c:Note(L.SET_COLORS_HINT)
        for i, entry in ipairs(ROLE_LABELS) do
            local role = entry[1]
            c:Color(L[entry[2]], function() return Theme.Color(role) end,
                function(r, g, b, a) Theme.SetColor(role, r, g, b, a) end, { col = (i % 2 == 1) and 1 or 2, alpha = true })
        end
        c:Buttons({ { L.SET_RESET_COLORS, function() Theme.SetPreset(Theme.ActiveKey()) end, width = 220, icon = "rotate-ccw" } })
    end)

    local bar = UI.SubTabs(content, {
        { key = "style", title = L.APP_TAB_STYLE, icon = "palette" }, { key = "window", title = L.APP_TAB_WINDOW, icon = "layout-grid" },
        { key = "motion", title = L.APP_TAB_MOTION, icon = "zap" }, { key = "hud", title = L.APP_TAB_HUD, icon = "eye" },
        { key = "colors", title = L.APP_TAB_COLORS, icon = "gem" },
    }, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        tabs[key].Refresh()
        if key == "motion" then refreshCards() end
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("style")
    for key, t in pairs(tabs) do t.form.reveal = function() bar:Select(key) end end
    page.ShowTab = function(key) if tabs[key] then bar:Select(key) end end
    page.Search = function(text)
        page.query = text
        return UI.TabSearch(bar, tabs, text)
    end
    page.OnShow = function() tabs[bar.current].Refresh(); refreshCards() end
end, { section = "top", icon = "palette" })
