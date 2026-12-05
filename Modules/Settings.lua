-- Settings page "General" (Appearance: Modules/Appearance.lua)
local _, ns = ...
local UI, Theme, L, Items = ns.UI, ns.Theme, ns.L, ns.Items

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
