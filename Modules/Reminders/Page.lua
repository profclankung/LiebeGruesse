-- Page "Buffs & consumables": the reminders with a live preview on top,
-- one switch per reminder, own ones added by item or spell, the look, the
-- low health warning and the thank-you whisper. Built the first time the
-- page is opened; the preview draws only while it is on screen.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local Rem = ns.Reminders

-- the live preview: sample icons with the current look
local function paint(stage)
    local s = Rem.Settings()
    stage.icons = stage.icons or {}
    local list = Rem.Samples()
    local n = #list
    for i, e in ipairs(list) do
        local b = stage.icons[i]
        if not b then b = Rem.NewIcon(stage, false); stage.icons[i] = b end
        Rem.PaintIcon(b, e, s)
        local x, y = Rem.Spot(i - 1, n, s)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", stage, "TOPLEFT", x, y)
        b:Show()
    end
    local _, _, w, h = Rem.Spot(0, n, s)
    -- the low health warning beside it, when switched on
    if not stage.low then
        stage.low = stage:CreateFontString(nil, "OVERLAY")
    end
    if s.lowHealth then
        local c = s.lowColor
        Theme.SetFont(stage.low, Theme.Font(true), s.lowSize or 22, "OUTLINE")
        stage.low:SetTextColor(c[1], c[2], c[3])
        stage.low:SetText(L.REM_LOW_TEXT:format(20))
        stage.low:ClearAllPoints()
        stage.low:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -(h + 12))
        stage.low:Show()
        local lw = stage.low:GetStringWidth() or 120
        return math.max(w, lw), h + 12 + (s.lowSize or 22)
    end
    stage.low:Hide()
    return w, h
end

UI.AddPage("reminders", L.PAGE_REMINDERS, 56, function(content, page)
    page.head = L.HEAD_REMINDERS
    local pane = UI.SettingsPane(content, function(form)
        local function s() return Rem.Settings() end
        local up = function() Rem.Refresh(); Rem.UpdateHealth() end
        local function def(key) return function() return Q.DefaultOf(s(), key) end end
        local function get(key) return UI.WithDefault(function() return s()[key] end, def(key)) end
        local function set(key) return function(v) s()[key] = v; up() end end
        UI.StickyPreview(form, UI.LivePreview(paint))

        local basics = form:Section(L.REM_SECTION)
        basics:Note(L.REM_NOTE, { height = 44 })
        basics:Toggle(L.QOL_ON, get("enabled"), set("enabled"))
        basics:Segment(L.REM_WHERE, { { value = "always", text = L.REM_WHERE_ALWAYS }, { value = "group", text = L.REM_WHERE_GROUP },
            { value = "instance", text = L.REM_WHERE_INSTANCE }, { value = "raid", text = L.REM_WHERE_RAID } },
            get("where"), set("where"), { width = 300, tip = L.REM_WHERE_TIP })
        basics:Toggle(L.REM_NO_COMBAT, get("noCombat"), set("noCombat"), { tip = L.REM_NO_COMBAT_TIP })
        basics:Slider(L.REM_WARN, 0, 15, 1, get("warn"), set("warn"),
            { fmt = function(v) return v == 0 and L.OFF or ("%d min"):format(v) end, tip = L.REM_WARN_TIP })
        basics:Slider(L.REM_DUR, 5, 90, 5, get("durPct"), set("durPct"),
            { fmt = function(v) return ("%d%%"):format(v) end, tip = L.REM_DUR_TIP })
        basics:Toggle(L.REM_CLICK, get("click"), set("click"), { tip = L.REM_CLICK_TIP })
        basics:Toggle(L.REM_ONLY_CARRIED, get("onlyCarried"), set("onlyCarried"), { tip = L.REM_ONLY_CARRIED_TIP })
        basics:Buttons({
            { L.QOL_PREVIEW, function() Q.TogglePreview("reminders") end, width = 130, icon = "eye", tip = L.QOL_PREVIEW_TIP },
            { L.QOL_PLACE, function() ns.Window.ToggleMovers() end, width = 160, icon = "move", tip = L.QOL_PLACE_TIP },
        })

        -- every reminder of your class, then your own ones
        local list = form:Section(L.REM_LIST)
        list:Note(L.REM_LIST_NOTE, { height = 30 })
        local rows
        rows = Q.ListFrame(form, function()
            local out = {}
            for _, r in ipairs(Rem.List()) do
                local sub
                if r.kind == "reagent" or r.kind == "ammo" then
                    sub = L.REM_SUB_BELOW:format(Rem.Min(r))
                elseif r.kind == "durability" then
                    sub = L.REM_SUB_BELOW:format(s().durPct or 30) .. "%"
                elseif r.items then
                    local best, n = Rem.BestItem(r.items)
                    sub = best and L.REM_SUB_CARRY:format(Rem.ItemName(best) or ("#" .. best), n) or L.REM_TIP_NONE
                elseif r.custom then
                    sub = L.REM_SUB_OWN
                end
                out[#out + 1] = { icon = Rem.Icon(r), title = Rem.Title(r), sub = sub,
                    get = function() return Rem.IsOn(r) end, set = function(v) Rem.SetOn(r, v) end,
                    remove = r.custom and function() Rem.RemoveCustom(r.index) end or nil, removeTip = L.REM_REMOVE }
            end
            return out
        end)
        rows.emptyText = L.REM_LIST_EMPTY
        rows.Rebuild()
        list:Custom(rows, 200)
        local addText = ""
        local addEdit = list:Edit(L.REM_ADD, function() return addText end, function(v) addText = v end,
            { placeholder = L.REM_ADD_PH, width = 260, tip = L.REM_ADD_TIP, live = true })
        if addEdit then addEdit.lgRemAdd = true end
        list:Buttons({ { L.REM_ADD_BTN, function()
            local ok, why = Rem.AddCustom(addText)
            if ok then addText = ""; rows.Rebuild(); form:Refresh() else ns.Print(why) end
        end, width = 150, icon = "check" } })
        -- shift-click on an item while the field has the focus puts its link in
        if ChatEdit_InsertLink then
            hooksecurefunc("ChatEdit_InsertLink", function(link)
                if not content:IsVisible() or type(link) ~= "string" then return end
                local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
                if focus and focus.lgRemAdd then focus:Insert(link) end
            end)
        end
        page.remRows = rows

        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.REM_SIZE, 20, 64, 1, get("size"), set("size"))
        look:Slider(L.QOL_GAP, 0, 16, 1, get("gap"), set("gap"))
        look:Segment(L.REM_GROW, { { value = "RIGHT", text = L.REM_GROW_RIGHT }, { value = "LEFT", text = L.REM_GROW_LEFT },
            { value = "DOWN", text = L.REM_GROW_DOWN } }, get("grow"), set("grow"), { width = 240 })
        look:Toggle(L.REM_NAMES, get("names"), set("names"))
        look:Toggle(L.REM_TIMES, get("times"), set("times"))

        local low = form:Section(L.REM_LOW)
        low:Note(L.REM_LOW_NOTE, { height = 30 })
        low:Toggle(L.QOL_ON, get("lowHealth"), set("lowHealth"))
        low:Slider(L.REM_LOW_PCT, 10, 80, 5, get("lowPct"), set("lowPct"), { fmt = function(v) return ("%d%%"):format(v) end })
        low:Slider(L.REM_LOW_SIZE, 12, 40, 1, get("lowSize"), set("lowSize"))
        low:Color(L.QOL_COLOR, UI.WithDefault(function() local c = s().lowColor; return c[1], c[2], c[3] end, def("lowColor")),
            function(r, g, b) s().lowColor = { r, g, b }; up() end)

        local thanks = form:Section(L.REM_THANKS, { wide = true })
        thanks:Note(L.REM_THANKS_NOTE, { col = 0, height = 30 })
        thanks:Toggle(L.QOL_ON, get("thanks"), set("thanks"), { col = 0 })
        ns.Messages.Rows(thanks, { "buffThanks" })
    end)
    pane:Show()
    page.Search = function(q) return pane.SearchHits(q) end
    page.OnShow = function()
        pane.Refresh()
        if page.remRows then page.remRows.Rebuild() end
    end
end, { section = "raid", icon = "bell", module = "reminders", new = "1.1.4" })
