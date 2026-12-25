-- Blessings page: two tabs. Settings: a line to open the window, move things and
-- switch the bar, below it one card per part – who sees it, assigning, bar,
-- "Cast next", state icons, sync – that says what is set while it is closed.
-- Priorities: what each kind of player wants (smart assign), shareable.
-- Assigning itself happens in the Blessings window (Assign.lua).
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local B = ns.Blessings

local TOP_H = 44   -- the line above the cards
local function dots(...)
    local out = {}
    for i = 1, select("#", ...) do
        local t = select(i, ...)
        if t and t ~= "" then out[#out + 1] = t end
    end
    return table.concat(out, " · ")
end

UI.AddPage("blessings", L.PAGE_BLESSINGS, 33, function(root, page)
    page.head = L.MOD_BLESSINGS_TEXT
    local top
    local function o() return B.Settings() end
    local function barUpdate()
        ns.AfterCombat("bless-bar", ns.BlessingsBar.Update)
        if ns.BlessOverview then ns.BlessOverview.Update() end   -- the button stands in for a bar that is off
    end
    local ovUpdate = function() if ns.BlessOverview then ns.BlessOverview.Update(); if ns.BlessOverview.ShouldShow() then B.RosterChanged() end end end
    local function ovLook() if ns.BlessOverview then ns.BlessOverview.Update() end end   -- text looks: no roster scan
    local function percent(v) return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end

    local holder = CreateFrame("Frame", nil, root)
    holder:SetPoint("TOPLEFT", 0, -ns.Window.CONTENT_Y)
    holder:SetPoint("BOTTOMRIGHT")

    -----------------------------------------------------------------------
    -- Settings
    -----------------------------------------------------------------------
    local main = CreateFrame("Frame", nil, holder)
    main:SetAllPoints()
    top = UI.Panel(main, "panel", "borderDim")
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT", -8, 0)
    top:SetHeight(TOP_H)
    local open = UI.Button(top, L.BLESS_OPEN_WINDOW, 130, 26, function() ns.BlessAssign.Toggle() end, "layout-grid")
    open:SetPoint("LEFT", 10, 0)
    UI.AccentButton(open)
    local move = UI.Button(top, L.MOVE_ELEMENTS, 140, 26, function() ns.Window.ToggleMovers() end, "move")
    move:SetPoint("LEFT", open, "RIGHT", 8, 0)
    top.toggle = UI.Toggle(top, function() return o().bar and true or false end, function(v) o().bar = v; barUpdate() end)
    top.toggle:SetPoint("RIGHT", -18, 0)
    top.label = UI.Text(top, 12, "text", "RIGHT", nil, true)
    top.label:SetPoint("RIGHT", top.toggle, "LEFT", -10, 0)
    top.label:SetText(L.BLESS_BAR)

    local below = CreateFrame("Frame", nil, main)
    below:SetPoint("TOPLEFT", 0, -(TOP_H + 12)); below:SetPoint("BOTTOMRIGHT")
    local pane = UI.FormPane(below)
    do
        local form = pane.form
        local Q, store = ns.QoLKit, ns.BlessingsBar.LookStore(o)
        local function textMore(prefix, opts, after) return Q and Q.TextOptions(store, prefix, nil, after or barUpdate, nil, opts) or nil end

        -- who sees the bar / button (no module of its own for the raid lead)
        local WHO = { off = L.BLESS_WHO_PALADINS, lead = L.BLESS_WHO_LEAD, always = L.BLESS_WHO_ALL }
        local who = form:Section(L.BLESS_WHO_SECTION, { open = true, summary = function()
            return dots(WHO[o().overview or "off"], o().overviewMin ~= false and L.BLESS_SUM_BUTTON or L.BLESS_SUM_READONLY)
        end })
        who:Segment(L.BLESS_WHO, { { value = "off", text = L.BLESS_WHO_PALADINS }, { value = "lead", text = L.BLESS_WHO_LEAD },
            { value = "always", text = L.BLESS_WHO_ALL } },
            function() return o().overview or "off" end, function(v) o().overview = v; ovUpdate() end,
            { width = 270, tip = L.BLESS_WHO_TIP,
              more = textMore("ovName", { class = true, color = { Theme.Color("text") } }, ovLook), moreTitle = L.BLESS_OV_LOOK_NAMES })
        who:Toggle(L.BLESS_OV_MIN, function() return o().overviewMin ~= false end, function(v) o().overviewMin = v and true or false; ovUpdate() end,
            { tip = L.BLESS_OV_MIN_TIP, more = textMore("ovBadge", { color = { 1, 1, 1 } }, ovLook), moreTitle = L.BLESS_OV_LOOK_BADGE })
        who:Toggle(L.BLESS_OV_COMPACT, function() return o().ovCompact == true end, function(v) o().ovCompact = v; ovUpdate() end,
            { tip = L.BLESS_OV_COMPACT_TIP, more = textMore("ovCount", { noColor = true, offsets = true }, ovLook), moreTitle = L.BLESS_OV_LOOK_COUNTS })
        who:Toggle(L.BLESS_PAL_ICON, function() return o().palIcon ~= false end, function(v) o().palIcon = v; ovUpdate() end,
            { tip = L.BLESS_PAL_ICON_TIP, show = B.IsPaladin })
        who:Slider(L.BLESS_OV_SCALE, 0.6, 1.6, 0.05, function() return ns.Movers.Scale("blessOverview") end,
            function(v) ns.Movers.SetScale("blessOverview", v) end, { fmt = percent })
        who:Buttons({ { L.BLESS_OV_TRY, function() ns.BlessOverview.Test() end, width = 120, icon = "eye" } })

        -- the bar
        local bar = form:Section(L.BLESS_BAR, { open = true, summary = function()
            return dots(not o().bar and L.BLESS_SUM_OFF or o().raidOnly and L.BLESS_SUM_RAIDS or L.BLESS_SUM_GROUPS,
                percent(ns.BlessingsBar.Scale()), o().compact and L.BLESS_SUM_COMPACT)
        end })
        bar:Toggle(L.BLESS_RAID_ONLY, function() return o().raidOnly end, function(v) o().raidOnly = v; barUpdate() end)
        bar:Toggle(L.BLESS_SOLO, function() return o().solo end, function(v) o().solo = v; barUpdate() end, { tip = L.BLESS_SOLO_TIP })
        bar:Toggle(L.BLESS_LIVE, function() return o().live ~= false end, function(v) o().live = v; barUpdate() end, { tip = L.BLESS_LIVE_TIP })
        bar:Toggle(L.BLESS_COMPACT, function() return o().compact == true end, function(v) o().compact = v; barUpdate() end, { tip = L.BLESS_COMPACT_TIP })
        bar:Toggle(L.BLESS_OPT_PLAYERS, function() return o().players ~= false end, function(v) o().players = v; barUpdate() end, { tip = L.BLESS_OPT_PLAYERS_TIP,
            more = textMore("barName", { class = true, color = { Theme.Color("text") } }), moreTitle = L.BLESS_LOOK_NAMES })
        bar:Segment(L.BLESS_OPT_SIDE, { { value = "auto", text = L.BLESS_SIDE_AUTO }, { value = "left", text = L.BLESS_SIDE_LEFT }, { value = "right", text = L.BLESS_SIDE_RIGHT } },
            function() return o().side or "auto" end, function(v) o().side = v; barUpdate() end, { width = 210, tip = L.BLESS_OPT_SIDE_TIP })
        bar:Toggle(L.BLESS_OPT_TIMES, function() return o().times ~= false end, function(v) o().times = v; barUpdate() end, { tip = L.BLESS_OPT_TIMES_TIP,
            more = textMore("barTime", { noColor = true, offsets = true }), moreTitle = L.BLESS_LOOK_TIMES })
        bar:Toggle(L.BLESS_OPT_COUNTS, function() return o().counts ~= false end, function(v) o().counts = v; barUpdate() end,
            { more = textMore("barCount", { noColor = true, offsets = true }), moreTitle = L.BLESS_LOOK_COUNTS })
        bar:Slider(L.BLESS_OPT_SCALE, 0.6, 1.6, 0.05, function() return ns.BlessingsBar.Scale() end,
            function(v) ns.BlessingsBar.SetScale(v) end, { fmt = function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end })

        -- assigning
        local ANNOUNCE = { group = L.BLESS_ANNOUNCE_GROUP, rw = L.BLESS_ANNOUNCE_RW, channel = L.BLESS_ANNOUNCE_CHANNEL }
        local plan = form:Section(L.BLESS_SEC_ASSIGN, { open = true, summary = function()
            return dots(o().freeAssign and L.BLESS_SUM_FREE, L.BLESS_SUM_ANNOUNCE:format(UI.SummaryWord(ANNOUNCE[o().announce or "group"])))
        end })
        plan:Toggle(L.BLESS_FREE, function() return o().freeAssign end, function(v) o().freeAssign = v; B.Share(B.Me()) end, { tip = L.BLESS_FREE_TIP })
        plan:Toggle(L.BLESS_TAKE_SMART, function() return o().takeSmart ~= false end, function(v) o().takeSmart = v; B.Share(B.Me()) end, { tip = L.BLESS_TAKE_SMART_TIP })
        plan:Toggle(L.BLESS_AUTO_SMART, function() return o().autoSmart ~= false end, function(v) o().autoSmart = v; B.Share(B.Me()); if v then B.AutoSoon() end end, { tip = L.BLESS_AUTO_SMART_TIP })
        plan:Toggle(L.BLESS_LIST_PLAYERS, function() return o().listPlayers == true end, function(v)
            o().listPlayers = v
            if ns.BlessAssign then ns.BlessAssign.Draw() end
        end, { tip = L.BLESS_LIST_PLAYERS_TIP })
        plan:Toggle(L.BLESS_AUTO_NEW, function() return o().autoNew ~= false end, function(v) o().autoNew = v end, { tip = L.BLESS_AUTO_NEW_TIP })
        plan:Toggle(L.BLESS_MA_TANK, function() return o().mainAssistTank == true end, function(v) o().mainAssistTank = v; B.RosterChanged() end,
            { tip = L.BLESS_MA_TANK_TIP })
        -- the bench: raid groups from … on are not blessed
        local benchItems = { { value = 0, text = L.BLESS_BENCH_OFF } }
        for g = 8, 2, -1 do benchItems[#benchItems + 1] = { value = g, text = g == 8 and L.BLESS_BENCH_ONE:format(8) or L.BLESS_BENCH_FROM:format(g) } end
        plan:Dropdown(L.BLESS_BENCH, benchItems, function() return tonumber(o().bench) or 0 end,
            function(v) o().bench = tonumber(v) or 0; B.RosterChanged() end, { width = 160, tip = L.BLESS_BENCH_TIP })
        plan:Segment(L.BLESS_ANNOUNCE_TO, { { value = "group", text = L.BLESS_ANNOUNCE_GROUP }, { value = "rw", text = L.BLESS_ANNOUNCE_RW },
            { value = "channel", text = L.BLESS_ANNOUNCE_CHANNEL } },
            function() return o().announce or "group" end, function(v) o().announce = v; if form then form:Refresh() end end,
            { width = 270, tip = L.BLESS_ANNOUNCE_TO_TIP })
        plan:Edit(L.BLESS_ANNOUNCE_CHANNEL_NAME, function() return o().announceChannel or "" end, function(v) o().announceChannel = v end,
            { width = 160, placeholder = L.BLESS_ANNOUNCE_CHANNEL_PH, show = function() return o().announce == "channel" end })

        -- the "Cast next" button
        local nxt = form:Section(L.BLESS_AUTO, { collapsed = true, summary = function()
            return dots(o().autoBtn ~= false and L.BLESS_SUM_SHOWN or L.BLESS_SUM_OFF, L.BLESS_SUM_RENEW:format(tonumber(o().autoRenew) or 5))
        end })
        nxt:Toggle(L.BLESS_AUTO_SHOW, function() return o().autoBtn ~= false end, function(v) o().autoBtn = v; barUpdate() end, { tip = L.BLESS_AUTO_SHOW_TIP })
        nxt:Segment(L.BLESS_AUTO_POS, { { value = "top", text = L.BLESS_AUTO_TOP }, { value = "bottom", text = L.BLESS_AUTO_BOTTOM } },
            function() return o().autoPos or "top" end, function(v) o().autoPos = v; barUpdate() end,
            { width = 160, show = function() return o().autoBtn ~= false end })
        nxt:Slider(L.BLESS_AUTO_RENEW, 1, 15, 1, function() return tonumber(o().autoRenew) or 5 end, function(v) o().autoRenew = v; barUpdate() end,
            { fmt = function(v) return L.BLESS_AUTO_RENEW_FMT:format(v) end, tip = L.BLESS_AUTO_RENEW_TIP })
        nxt:Toggle(L.BLESS_AUTO_SINGLES, function() return o().autoSingles ~= false end, function(v) o().autoSingles = v; barUpdate() end, { tip = L.BLESS_AUTO_SINGLES_TIP })
        nxt:Toggle(L.BLESS_WAIT_ALL, function() return o().waitAll ~= false end, function(v) o().waitAll = v; barUpdate() end, { tip = L.BLESS_WAIT_ALL_TIP })
        nxt:Info(L.BLESS_KEYS, function()
            local a, b = ns.Keys and ns.Keys.Text("BLESSNEXT"), ns.Keys and ns.Keys.Text("BLESSNORMAL")
            return L.BLESS_KEYS_VALUE:format(a or L.BLESS_KEY_NONE, b or L.BLESS_KEY_NONE)
        end, { tipFn = function() return L.BLESS_KEYS_TIP end })
        nxt:Control(L.BLESS_NEXT_GLOW, function(row, changed)
            return UI.GlowControl(row, { get = ns.BlessingsBar.GlowGet, set = ns.BlessingsBar.GlowSet }, function() barUpdate(); changed() end)
        end, { width = UI.GLOW_CONTROL_W, tip = L.BLESS_NEXT_GLOW_TIP })

        -- aura, seal, Righteous Fury, Oath of Light
        local selfB = form:Section(L.BLESS_SELF_SECTION, { collapsed = true, summary = function()
            local t = dots(o().aura == true and L.BLESS_SELF_AURA_PICK, o().seal == true and L.BLESS_SELF_SEAL_PICK,
                o().fury == true and L.BLESS_SUM_FURY, o().oath ~= false and L.BLESS_SELF_OATH)
            return t ~= "" and t or L.BLESS_SUM_OFF
        end })
        local function choices(list) return function() return ns.BlessingsBar.SelfChoices(list) end end
        selfB:Toggle(L.BLESS_SELF_AURA, function() return o().aura == true end, function(v) o().aura = v; barUpdate() end, { tip = L.BLESS_SELF_TIP })
        selfB:Dropdown(L.BLESS_SELF_AURA_PICK, choices(ns.BlessingsBar.AURAS), function() return o().auraSpell or ns.BlessingsBar.SelfChoice("aura") end,
            function(v) ns.BlessingsBar.SetSelfSpell("aura", v) end, { show = function() return o().aura == true end })
        selfB:Toggle(L.BLESS_SELF_SEAL, function() return o().seal == true end, function(v) o().seal = v; barUpdate() end, { tip = L.BLESS_SELF_TIP })
        selfB:Dropdown(L.BLESS_SELF_SEAL_PICK, choices(ns.BlessingsBar.SEALS), function() return o().sealSpell or ns.BlessingsBar.SelfChoice("seal") end,
            function(v) o().sealSpell = v; barUpdate() end, { show = function() return o().seal == true end })
        selfB:Toggle(L.BLESS_SELF_FURY, function() return o().fury == true end, function(v) o().fury = v; barUpdate() end, { tip = L.BLESS_SELF_FURY_TIP_OPT })
        selfB:Toggle(L.BLESS_SELF_OATH_OPT, function() return o().oath ~= false end, function(v) o().oath = v; barUpdate() end, { tip = L.BLESS_SELF_OATH_OPT_TIP })


        -- paladins without this addon
        local sync = form:Section(L.BLESS_SYNC, { collapsed = true, summary = function()
            return dots(o().ppSync and L.BLESS_SUM_PP, o().whisperGuests ~= false and L.BLESS_SUM_GUESTS)
        end })
        sync:Toggle(L.BLESS_WHISPER_GUESTS, function() return o().whisperGuests ~= false end, function(v) o().whisperGuests = v end, { tip = L.BLESS_WHISPER_GUESTS_TIP })
        sync:Toggle(L.BLESS_PP_READ, function() return o().ppRead end, function(v) o().ppRead = v; if v then B.Request() end end, { tip = L.BLESS_PP_READ_TIP })
        sync:Toggle(L.BLESS_PP_SYNC, function() return o().ppSync end, function(v) o().ppSync = v; if v then B.Share(B.Me()) end end, { tip = L.BLESS_PP_SYNC_TIP })
        ns.Messages.Rows(sync, { "blessWhisper" })
        form:Layout()
    end
    pane:Show()

    -----------------------------------------------------------------------
    -- Priorities: what each kind of player wants, best first; shareable
    -----------------------------------------------------------------------
    local prioPane = UI.FormPane(holder)
    do
        local form = prioPane.form
        local Prios = ns.BlessPrios
        local prio = form:Section(L.BLESS_PRIO_SECTION, { grid = true, wide = true, open = true, summary = function() return "" end })
        prio:Note(L.BLESS_PRIO_NOTE, { col = 0, height = 30 })
        -- one dropdown per place (1st › 2nd › 3rd), set one after the other
        local DW, GAP = 58, 22
        for _, r in ipairs(Prios.ROWS) do
            local key = r.key
            -- icon-only label, names in the menu and the tooltip
            local function dress(d, i)
                d.menuWidth = 190
                -- room for the 16 px icon (a narrower label would cut it to "|…")
                d.label:ClearAllPoints()
                d.label:SetPoint("LEFT", 9, 0)
                d.label:SetPoint("RIGHT", -22, 0)
                function d:Refresh() self.label:SetText(Prios.SlotLabel(key, i)) end
                d:Refresh()
                local enter = d:GetScript("OnEnter")
                d:SetScript("OnEnter", function(self)
                    enter(self)
                    local b = Prios.Get(key)[i]
                    UI.Tooltip(self, L.BLESS_PRIO_PLACE:format(i), { b and B.Name(b) or "–", L.BLESS_PRIO_ROW_TIP })
                end)
                d:HookScript("OnLeave", function() GameTooltip:Hide() end)
                return d
            end
            local n = Prios.SLOTS
            local last, row = prio:Dropdown(Prios.Label(key), function() return Prios.SlotItems(key, n) end,
                function() return Prios.Get(key)[n] or "" end, function(v) Prios.SetSlot(key, n, v) end,
                { width = DW, labelRight = n * DW + (n - 1) * GAP + 24, tip = L.BLESS_PRIO_ROW_TIP })
            local slots = { dress(last, n) }
            for i = n - 1, 1, -1 do
                local d = dress(UI.Dropdown(row, DW, function() return Prios.SlotItems(key, i) end,
                    function() return Prios.Get(key)[i] or "" end,
                    function(v) Prios.SetSlot(key, i, v); form:Refresh() end), i)
                d:SetPoint("RIGHT", slots[1], "LEFT", -GAP, 0)
                local sep = UI.Icon(row, "chevron-right", 16, "muted")
                sep:SetPoint("CENTER", slots[1], "LEFT", -GAP / 2, 0)
                table.insert(slots, 1, d)
            end
            row.control = {
                Refresh = function() for _, d in ipairs(slots) do d:Refresh() end end,
                SetAlpha = function(_, a) for _, d in ipairs(slots) do d:SetAlpha(a) end end,
            }
        end
        prio:Toggle(L.BLESS_PRIO_ACCEPT_OPT, function() return o().acceptPrios ~= false end, function(v) o().acceptPrios = v end,
            { tip = L.BLESS_PRIO_ACCEPT_OPT_TIP })
        prio:Buttons({
            { L.BLESS_PRIO_SHARE, function(self) Prios.ShareMenu(self) end, width = 150, icon = "share-2", tip = L.BLESS_PRIO_SHARE_TIP },
            { L.BLESS_PRIO_RESET, function() Prios.Reset(); form:Refresh() end, width = 160, icon = "rotate-ccw", tip = L.BLESS_PRIO_RESET_TIP },
        })
        form:Layout()
    end

    -----------------------------------------------------------------------
    -- Tabs, search, jumps
    -----------------------------------------------------------------------
    local tabs = { settings = main, prio = prioPane }
    main.SearchHits, main.SearchApply = pane.SearchHits, pane.SearchApply
    local bar = UI.SubTabs(root, { { key = "settings", title = L.SETTINGS_TAB }, { key = "prio", title = L.BLESS_TAB_PRIO } }, function(key)
        main:SetShown(key == "settings")
        prioPane:SetShown(key == "prio")
        if key == "prio" then prioPane.Refresh() else pane.Refresh(); top.toggle:Refresh() end
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", root, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("settings")
    pane.form.reveal = function() bar:Select("settings") end
    prioPane.form.reveal = function() bar:Select("prio") end

    -- old names of the parts (⋮ of button and bar, setup) lead to their cards
    local ALIAS = { [L.BLESS_CARD_BUTTON] = L.BLESS_WHO_SECTION, [L.BLESS_OV_SECTION] = L.BLESS_WHO_SECTION, [L.BLESS_CARD_STRIP] = L.BLESS_SEC_ASSIGN }
    local jump = pane.form.JumpTo
    function pane.form:JumpTo(label) return jump(self, ALIAS[label] or label) end

    page.Search = function(text)
        page.query = text
        if not (text or ""):find("%S") then
            pane.form:Filter(""); prioPane.form:Filter("")
            bar:SetHits("settings", nil); bar:SetHits("prio", nil)
            return 0
        end
        return UI.TabSearch(bar, tabs, text)
    end
    page.SearchEnter = function() (bar.current == "prio" and prioPane or pane).form:JumpFirst() end
    page.ShowSettings = function() bar:Select("settings") end
    page.ShowMain = function() end
    page.OnShow = function()
        -- the bar was closed with its cross: opening the page brings it back
        if ns.BlessingsBar and ns.BlessingsBar.Reopen then ns.BlessingsBar.Reopen() end
        top.toggle:Refresh()
        if bar.current == "prio" then prioPane.Refresh() else pane.Refresh() end
    end
end, { section = "raid", icon = "sparkles", module = "blessings" })
