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
    -- twinks on another account: name the main once, he confirms
    local Acc = ns.Account
    chars:Edit(L.ALTLINK_MAIN, function() return Acc.Settings().linkMain end, function(v) Acc.SetLinkMain(v) end,
        { placeholder = L.ALTLINK_MAIN_PH, tip = L.ALTLINK_MAIN_TIP })
    chars:Info(L.ALTLINK_STATE, function()
        local state, main = Acc.LinkState(), ns.Names.Display(Acc.Settings().linkMain or "")
        if state == "ok" then return ns.Theme.HexColor("good", L.ALTLINK_STATE_OK:format(main)) end
        if state == "no" then return ns.Theme.HexColor("bad", L.ALTLINK_STATE_NO:format(main)) end
        return ns.Theme.HexColor("warn", L.ALTLINK_STATE_WAIT:format(main))
    end, { show = function() return Acc.LinkState() ~= nil end })
    chars:Buttons({ { L.ALTLINK_RESEND, function() if Acc.SendLink() then ns.Print(L.ALTLINK_SENT) end end, width = 170, icon = "rotate-ccw" } },
        { show = function() return Acc.LinkState() == "wait" end })

    -- main side: other accounts that asked to be your alts
    local req = form:Section(L.ALTLINK_SECTION)
    req:Note(L.ALTLINK_SECTION_NOTE, { height = 30 })
    req:Note(L.ALTLINK_NONE, { height = 24, show = function() return #Acc.LinkList() == 0 end })
    local function entry(i) return Acc.LinkList()[i] end
    for i = 1, 4 do
        req:Info(L.ALTLINK_ACCOUNT, function()
            local e = entry(i)
            if not e then return "" end
            local names = {}
            for _, c in ipairs(e.chars) do names[#names + 1] = ns.ColorName(c.name, c.c) end
            local state = e.state == "ok" and ns.Theme.HexColor("good", L.ALTLINK_LINKED) or ns.Theme.HexColor("warn", L.ALTLINK_ASKS)
            return state .. "  " .. table.concat(names, ", ")
        end, { show = function() return entry(i) ~= nil end, labelWidth = 90,
               tipFn = function() local e = entry(i); return e and L.ALTLINK_FROM:format(e.name) or "" end })
        req:Buttons({
            { L.ALTLINK_CONFIRM, function() local e = entry(i); if e then Acc.AnswerLink(e.key, true) end end, width = 140, icon = "check" },
            { L.ALTLINK_DECLINE, function() local e = entry(i); if e then Acc.AnswerLink(e.key, false) end end, width = 120, icon = "x" } },
            { show = function() local e = entry(i); return e ~= nil and e.state == "wait" end })
        req:Buttons({ { L.ALTLINK_REMOVE, function() local e = entry(i); if e then Acc.RemoveLink(e.key) end end, width = 140, icon = "x" } },
            { show = function() local e = entry(i); return e ~= nil and e.state == "ok" end })
    end
    ns.On("LG_ALT_LINKS", function() if content:IsVisible() then form:Refresh() end end)
    -- group role (was its own one-line "Group" section)
    chars:Dropdown(L.ROLE_AUTO, function()
        return { { value = "auto", text = L.ROLE_FROM_TALENTS }, { value = "TANK", text = L.ROLE_TANK },
            { value = "HEALER", text = L.ROLE_HEALER }, { value = "DAMAGER", text = L.ROLE_DAMAGE }, { value = "off", text = L.OFF } }
    end, function() return ns.QoL and ns.QoL.Setting() or ns.Database.Char().role or "off" end, function(v)
        ns.Database.Char().role = v
        if ns.QoL then ns.QoL.Resume(); ns.QoL.ApplyRole(true) end
    end, { tip = L.ROLE_AUTO_TIP })

    local s = form:Section(L.SET_INTERFACE)
    s:Toggle(L.SET_MINIMAP, function() return not settings.minimap.hide end,
        function(v) settings.minimap.hide = not v; UI.UpdateMinimap() end)
    s:Toggle(L.WN_SETTING, function() return ns.WhatsNew.Settings().whatsNew end,
        function(v) ns.WhatsNew.Settings().whatsNew = v end, { tip = L.WN_SETTING_TIP })
    s:Toggle(L.SETUP_AUTO, function() return ns.Setup.AutoEnabled() end,
        function(v) ns.Database.Settings().setupHint = v end, { tip = L.SETUP_AUTO_TIP })
    s:Buttons({ { L.SETUP_TITLE, function() ns.Setup.Show() end, width = 170, icon = "badge-check", tip = L.SETUP_BUTTON_TIP },
        { L.NAV_RESET_ORDER, function() ns.Window.ResetNavOrder() end, width = 190, icon = "rotate-ccw", tip = L.NAV_RESET_ORDER_TIP } })
    s:Buttons({ { L.WN_OPEN, function() ns.Window.Show("patchnotes") end, width = 170, icon = "scroll-text" },
        { L.PAGE_MODULES, function() ns.Window.Show("modules") end, width = 150, icon = "badge-check", tip = L.SET_MODULES_MOVED },
        { L.TIPS_OPEN, function() ns.Window.Show("tooltips") end, width = 170, icon = "message-circle" } })

    -- the clown when you die in a raid
    local ds = form:Section(L.DS_SECTION)
    local function dsSet(field) return function(v) ns.DeathScreensaver.Settings()[field] = v; ns.DeathScreensaver.Refresh() end end
    local function dsGet(field) return function() return ns.DeathScreensaver.Settings()[field] end end
    local function dsOn() return ns.DeathScreensaver.Settings().enabled end
    ds:Toggle(L.DS_ENABLED, dsGet("enabled"), dsSet("enabled"), { tip = L.DS_ENABLED_TIP })
    ds:Toggle(L.DS_RAID_ONLY, dsGet("raidOnly"), dsSet("raidOnly"), { show = dsOn })
    ds:Toggle(L.DS_GHOST, dsGet("showAsGhost"), dsSet("showAsGhost"), { show = dsOn })
    ds:Toggle(L.DS_COLORS, dsGet("colorSwap"), dsSet("colorSwap"), { show = dsOn })
    ds:Toggle(L.DS_SOUND, dsGet("sound"), dsSet("sound"), { show = dsOn })
    ds:Slider(L.DS_OPACITY, 0.2, 1, 0.05, dsGet("opacity"), dsSet("opacity"), { show = dsOn, percent = true })
    ds:Slider(L.DS_SIZE, 80, 260, 10, dsGet("size"), dsSet("size"), { show = dsOn })
    ds:Slider(L.DS_SPEED, 50, 400, 10, dsGet("speed"), dsSet("speed"), { show = dsOn })
    ds:Buttons({ { L.DS_TEST, function() ns.DeathScreensaver.Test(15) end, width = 170, icon = "sparkles" } }, { show = dsOn })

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
end, { section = "top", icon = "settings", group = "general", tab = L.PAGE_GENERAL_TAB })
