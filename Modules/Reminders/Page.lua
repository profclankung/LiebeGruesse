-- Page "Buffs & consumables" in three tabs, each with the live preview on top:
--   General   – on, where (places), combat, warning time, click, tooltips
--   Reminders – the reminders as tiles by group (consumables & gear, your
--               class, your own ones) with quick adding (field, your buffs,
--               your bags), and text reminders on what you wear
--   Look      – icons, texts, low health warning, thank-you whisper
-- Built the first time the page is opened; the previews draw only while shown.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local Rem = ns.Reminders

-- the live preview: sample icons with the current look, a text reminder and
-- the low health warning (when switched on)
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
    local y = h + 10
    -- a text reminder below the icons
    stage.cond = stage.cond or stage:CreateFontString(nil, "OVERLAY")
    local tc = s.textColor or { 1, 0.82, 0.25 }
    Theme.SetFont(stage.cond, Theme.Font(true), s.textSize or 18, "OUTLINE")
    stage.cond:SetTextColor(tc[1], tc[2], tc[3])
    stage.cond:SetText(L.REM_COND_SAMPLE)
    stage.cond:ClearAllPoints()
    stage.cond:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -y)
    w = math.max(w, stage.cond:GetStringWidth() or 120)
    y = y + (s.textSize or 18) + 8
    stage.low = stage.low or stage:CreateFontString(nil, "OVERLAY")
    if s.lowHealth then
        local c = s.lowColor
        Theme.SetFont(stage.low, Theme.Font(true), s.lowSize or 22, "OUTLINE")
        stage.low:SetTextColor(c[1], c[2], c[3])
        stage.low:SetText(L.REM_LOW_TEXT:format(20))
        stage.low:ClearAllPoints()
        stage.low:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -y)
        stage.low:Show()
        w = math.max(w, stage.low:GetStringWidth() or 120)
        y = y + (s.lowSize or 22)
    else
        stage.low:Hide()
    end
    return w, y
end

UI.AddPage("reminders", L.PAGE_REMINDERS, 56, function(content, page)
    page.head = L.HEAD_REMINDERS
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -38)
    holder:SetPoint("BOTTOMRIGHT")
    local tabs, lists = {}, {}
    local function s() return Rem.Settings() end
    local up = function() Rem.Refresh(); Rem.UpdateHealth() end
    local function def(key) return function() return Q.DefaultOf(s(), key) end end
    local function get(key) return UI.WithDefault(function() return s()[key] end, def(key)) end
    local function set(key) return function(v) s()[key] = v; up() end end
    local function cget(key) return UI.WithDefault(function() local c = s()[key]; return c[1], c[2], c[3], nil, c.m end, def(key)) end
    local function cset(key) return function(r, g, b, _, m) s()[key] = UI.ColorTable(r, g, b, nil, m); up() end end
    -- every tab: the preview on top, with its buttons in the corner
    local function preview(form)
        local live = UI.LivePreview(paint)
        UI.StickyPreview(form, live)
        UI.PreviewActions(live, {
            { L.QOL_PREVIEW, function() Q.TogglePreview("reminders") end, width = 110, icon = "eye", tip = L.QOL_PREVIEW_TIP },
            { L.QOL_PLACE, function() ns.Window.ToggleMovers() end, width = 130, icon = "move", tip = L.QOL_PLACE_TIP },
        })
    end

    -- General
    tabs.general = UI.SettingsPane(holder, function(form)
        preview(form)
        local basics = form:Section(L.REM_SECTION)
        basics:Toggle(L.QOL_ON, get("enabled"), set("enabled"), { tip = L.REM_NOTE })
        basics:Multi(L.REM_WHERE, function()
            local out = {}
            for _, p in ipairs(Rem.PLACES) do out[#out + 1] = { value = p, text = L["REM_PLACE_" .. p:upper()] } end
            return out
        end, function(p) return (s().zones or {})[p] == true end,
            function(p, on) s().zones = s().zones or {}; s().zones[p] = on and true or false; up() end,
            { tip = L.REM_WHERE_TIP, none = L.REM_WHERE_NONE })
        basics:Toggle(L.REM_NO_COMBAT, get("noCombat"), set("noCombat"), { tip = L.REM_NO_COMBAT_TIP })
        basics:Slider(L.REM_WARN, 0, 15, 1, get("warn"), set("warn"),
            { fmt = function(v) return v == 0 and L.OFF or ("%d min"):format(v) end, tip = L.REM_WARN_TIP })
        basics:Slider(L.REM_WEAPON_WARN, 0, 15, 1, get("weaponWarn"), set("weaponWarn"),
            { fmt = function(v) return v == 0 and L.OFF or ("%d min"):format(v) end, tip = L.REM_WEAPON_WARN_TIP })
        basics:Toggle(L.REM_CLICK, get("click"), set("click"), { tip = L.REM_CLICK_TIP })
        basics:Toggle(L.REM_ONLY_CARRIED, get("onlyCarried"), set("onlyCarried"), { tip = L.REM_ONLY_CARRIED_TIP })
        basics:Toggle(L.QOL_TOOLTIPS, get("tooltips"), set("tooltips"), { tip = L.QOL_TOOLTIPS_TIP })
        basics:Slider(L.REM_DUR, 5, 90, 5, get("durPct"), set("durPct"),
            { fmt = function(v) return ("%d%%"):format(v) end, tip = L.REM_DUR_TIP })
    end)

    -- Reminders: tiles by group, quick adding, text reminders on gear
    tabs.list = UI.SettingsPane(holder, function(form)
        preview(form)
        -- right-click on a tile: its edit menu – first what only this kind has,
        -- then the reminder's own settings (unset: the ones of all)
        local TIMED = { food = true, flask = true, elixir = true, weapon = true, spell = true, custom = true }
        local function specific(pop, r)
            if r.custom then
                local c = r.data
                pop:Edit(L.REM_EDIT_NAME, function() return c.label or c.name or "" end,
                    function(v) Rem.EditCustom(r.index, nil, v) end)
                pop:Edit(L.REM_EDIT_WHAT, function()
                    return c.item and ("item:" .. c.item) or (c.spell and tostring(c.spell)) or c.name or ""
                end, function(v)
                    local ok, why = Rem.EditCustom(r.index, v)
                    if not ok and why then ns.Print(why) end
                end, L.REM_ADD_PH)
            elseif r.kind == "reagent" or r.kind == "ammo" then
                pop:Slider(L.REM_EDIT_MIN, 1, r.kind == "ammo" and 2000 or 100, r.kind == "ammo" and 50 or 1,
                    function() return Rem.Min(r) end, function(v) Rem.SetMin(r, v) end)
            elseif Rem.PICK_KINDS[r.kind] then
                -- which one a click uses: the best you carry, or one you choose
                pop:Dropdown(L.REM_PICK, function()
                    local out = { { value = 0, text = L.REM_PICK_AUTO } }
                    for _, id in ipairs(r.items) do
                        local n = Rem.ItemCount(id)
                        local name = Rem.ItemName(id) or ("#" .. id)
                        out[#out + 1] = { value = id, text = ("|T%s:14|t %s"):format(tostring(Rem.ItemIcon(id)),
                            n > 0 and ("%s (%d)"):format(name, n) or Theme.HexColor("muted", name)) }
                    end
                    return out
                end, function() return Rem.Picked(r) or 0 end,
                function(v) Rem.SetPick(r, v ~= 0 and v or nil) end)
            elseif r.kind == "durability" then
                pop:Slider(L.REM_DUR, 5, 90, 5, function() return s().durPct end, function(v) s().durPct = v; up() end,
                    function(v) return ("%d%%"):format(v) end)
            end
        end
        local function own(pop, r)
            local function per() return Rem.Per(r) or {} end
            pop:Dropdown(L.REM_PER_GLOW, function()
                local out = { { value = "", text = L.REM_PER_SAME } }
                for _, c in ipairs(ns.Glows.Choices()) do out[#out + 1] = c end
                return out
            end, function() return per().glow or "" end, function(v) Rem.SetPer(r, "glow", v ~= "" and v or nil) end)
            pop:Color(L.REM_PER_COLOR, function() local _, c = Rem.GlowOf(r); c = c or {}; return c[1], c[2], c[3], nil, c.m end,
                function(cr, cg, cb, _, m) Rem.SetPer(r, "glowColor", UI.ColorTable(cr, cg, cb, nil, m)) end, nil,
                function() Rem.SetPer(r, "glowColor", nil) end)
            if TIMED[r.kind] then
                pop:Slider(L.REM_PER_WARN, -1, 15, 1, function() local w = per().warn; return w == nil and -1 or w end,
                    function(v) Rem.SetPer(r, "warn", v >= 0 and v or nil) end,
                    function(v) return v < 0 and L.REM_PER_SAME or (v == 0 and L.REM_PER_MISSING or ("%d min"):format(v)) end)
            end
            -- places: the ones of all, until you set its own
            pop:Toggle(L.REM_PER_OWN_PLACES, function() return per().zones ~= nil end, function(v)
                local z
                if v then z = {}; for k, on in pairs(s().zones or {}) do z[k] = on end end
                Rem.SetPer(r, "zones", z)
            end)
            for _, place in ipairs(Rem.PLACES) do
                pop:Toggle("   " .. L["REM_PLACE_" .. place:upper()], function() return Rem.ZoneOK(r, place) end, function(v)
                    local z = {}
                    for k, on in pairs(per().zones or s().zones or {}) do z[k] = on end
                    z[place] = v and true or false
                    Rem.SetPer(r, "zones", z)
                end)
            end
            pop:Toggle(L.REM_PER_PREPULL, function() return per().prepull == true end,
                function(v) Rem.SetPer(r, "prepull", v and true or nil) end)
        end
        local function editMenu(r, rebuild)
            return function(t)
                UI.Popover(t, Rem.Title(r), function(pop)
                    specific(pop, r)
                    own(pop, r)
                end, rebuild)
            end
        end
        local function tile(r, rebuild)
            local sub
            if r.kind == "reagent" or r.kind == "ammo" then
                sub = L.REM_SUB_BELOW:format(Rem.Min(r))
            elseif r.kind == "durability" then
                sub = L.REM_SUB_BELOW:format(s().durPct or 30) .. "%"
            elseif r.items then
                local best, n = Rem.BestFor(r)
                sub = best and L.REM_SUB_CARRY:format(Rem.ItemName(best) or ("#" .. best), n) or L.REM_TIP_NONE
                local p = Rem.Picked(r)
                if p and best ~= p then sub = sub .. " · " .. L.REM_SUB_PICKED_GONE:format(Rem.ItemName(p) or ("#" .. p)) end
            elseif r.custom then
                sub = L.REM_SUB_OWN
            end
            return { icon = Rem.Icon(r), title = Rem.Title(r), sub = sub,
                get = function() return Rem.IsOn(r) end, set = function(v) Rem.SetOn(r, v) end,
                remove = r.custom and function() Rem.RemoveCustom(r.index) end or nil, removeTip = L.REM_REMOVE,
                edit = editMenu(r, rebuild) }
        end
        local GROUPS = {
            { key = "gear", title = L.REM_GROUP_GEAR, hint = L.REM_GROUP_GEAR_HINT,
              kinds = { food = true, flask = true, elixir = true, weapon = true, durability = true } },
            { key = "class", title = L.REM_GROUP_CLASS, hint = L.REM_GROUP_CLASS_HINT,
              kinds = { reagent = true, ammo = true, spell = true } },
            { key = "own", title = L.REM_GROUP_OWN, hint = L.REM_GROUP_OWN_HINT, kinds = { custom = true } },
        }
        for _, g in ipairs(GROUPS) do
            local sec = form:Section(g.title, { hint = g.hint })
            local tiles
            tiles = Q.ListFrame(form, function()
                local out = {}
                local rebuild = function() if tiles then tiles.Rebuild() end end
                for _, r in ipairs(Rem.List()) do if g.kinds[r.kind] then out[#out + 1] = tile(r, rebuild) end end
                return out
            end)
            tiles.emptyText = g.key == "own" and L.REM_LIST_EMPTY or ""
            tiles.Rebuild()
            sec:Custom(tiles, 80)
            lists[g.key] = tiles
            if g.key == "own" then
                -- quick adding: the field (shift-click an item, an id or a name), your buffs, your bags
                local addText = ""
                local addEdit = sec:Edit(L.REM_ADD, function() return addText end, function(v) addText = v end,
                    { placeholder = L.REM_ADD_PH, width = 260, tip = L.REM_ADD_TIP, live = true })
                UI.AcceptLinks(addEdit)
                local function added(ok, why)
                    if ok then addText = ""; tiles.Rebuild(); form:Refresh() else ns.Print(why) end
                end
                sec:Buttons({
                    { L.REM_ADD_BTN, function() added(Rem.AddCustom(addText)) end, width = 120, icon = "check" },
                    { L.REM_FROM_BUFFS, function()
                        local entries = { { title = L.REM_FROM_BUFFS } }
                        for _, b in ipairs(Rem.CurrentBuffs()) do
                            entries[#entries + 1] = { text = ("|T%s:14|t %s"):format(tostring(b.icon or 134400), b.name),
                                func = function() added(Rem.AddCustom(b.spell and tostring(b.spell) or b.name)) end }
                        end
                        if #entries == 1 then entries[2] = { text = L.REM_FROM_NONE, disabled = true } end
                        UI.ContextMenu(entries)
                    end, width = 150, icon = "sparkles", tip = L.REM_FROM_BUFFS_TIP },
                    { L.REM_FROM_BAGS, function()
                        local entries = { { title = L.REM_FROM_BAGS } }
                        for _, it in ipairs(Rem.BagConsumables()) do
                            entries[#entries + 1] = { text = ("|T%s:14|t %s"):format(tostring(it.icon or 134400), it.name),
                                func = function() added(Rem.AddCustom("item:" .. it.item)) end }
                        end
                        if #entries == 1 then entries[2] = { text = L.REM_FROM_NONE, disabled = true } end
                        UI.ContextMenu(entries)
                    end, width = 150, icon = "shopping-cart", tip = L.REM_FROM_BAGS_TIP },
                })
            end
        end

        -- text reminders on what you wear
        local cond = form:Section(L.REM_COND, { hint = L.REM_COND_HINT })
        local condTiles = Q.ListFrame(form, function()
            local out = {}
            for i, c in ipairs(s().conditions or {}) do
                out[#out + 1] = { icon = Rem.ConditionIcon(c), title = c.text, sub = Rem.ConditionTitle(c),
                    get = function() return c.on ~= false end, set = function(v) c.on = v and true or false; Rem.Refresh() end,
                    remove = function() Rem.RemoveCondition(i) end, removeTip = L.REM_REMOVE,
                    edit = function(t)
                        UI.Popover(t, c.text, function(pop)
                            pop:Edit(L.REM_COND_TEXT, function() return c.text end, function(v) if v ~= "" then c.text = v; Rem.Refresh() end end)
                            pop:Dropdown(L.REM_COND_TYPE, function()
                                return { { value = "shield", text = L.REM_COND_T_SHIELD }, { value = "item", text = L.REM_COND_T_ITEM } }
                            end, function() return c.type end, function(v) c.type = v; Rem.Refresh() end)
                            pop:Edit(L.REM_COND_ITEM, function() return c.item and ("item:" .. c.item) or "" end, function(v)
                                local id = tonumber(tostring(v):match("item:(%d+)")) or tonumber(v)
                                if not id and v ~= "" and C_Item and C_Item.GetItemInfoInstant then id = ns.Call(C_Item.GetItemInfoInstant, v) end
                                if id then c.item = id; Rem.Refresh() end
                            end, L.REM_ADD_PH)
                            pop:Dropdown(L.REM_COND_WHEN, function()
                                return { { value = "on", text = L.REM_COND_WORN }, { value = "off", text = L.REM_COND_NOT_WORN } }
                            end, function() return c.when or "on" end, function(v) c.when = v; Rem.Refresh() end)
                            pop:Dropdown(L.REM_COND_WHERE, function()
                                return { { value = "always", text = L.REM_WHERE_ALWAYS }, { value = "instance", text = L.REM_WHERE_INSTANCE },
                                    { value = "raid", text = L.REM_WHERE_RAID } }
                            end, function() return c.where or "always" end, function(v) c.where = v; Rem.Refresh() end)
                        end, function() if lists.cond then lists.cond.Rebuild() end end)
                    end }
            end
            return out
        end)
        condTiles.emptyText = L.REM_COND_EMPTY
        condTiles.Rebuild()
        cond:Custom(condTiles, 80)
        lists.cond = condTiles
        local new = { type = "shield", when = "on", where = "instance", text = "", itemText = "" }
        cond:Segment(L.REM_COND_TYPE, { { value = "shield", text = L.REM_COND_T_SHIELD }, { value = "item", text = L.REM_COND_T_ITEM } },
            function() return new.type end, function(v) new.type = v; form:Refresh() end, { width = 240 })
        local itemEdit = cond:Edit(L.REM_COND_ITEM, function() return new.itemText end, function(v) new.itemText = v end,
            { placeholder = L.REM_ADD_PH, live = true, show = function() return new.type == "item" end })
        UI.AcceptLinks(itemEdit)
        cond:Segment(L.REM_COND_WHEN, { { value = "on", text = L.REM_COND_WORN }, { value = "off", text = L.REM_COND_NOT_WORN } },
            function() return new.when end, function(v) new.when = v end, { width = 240, show = function() return new.type == "item" end })
        cond:Edit(L.REM_COND_TEXT, function() return new.text end, function(v) new.text = v end,
            { placeholder = L.REM_COND_TEXT_PH, live = true })
        cond:Segment(L.REM_COND_WHERE, { { value = "always", text = L.REM_WHERE_ALWAYS }, { value = "instance", text = L.REM_WHERE_INSTANCE },
            { value = "raid", text = L.REM_WHERE_RAID } }, function() return new.where end, function(v) new.where = v end, { width = 300 })
        cond:Buttons({ { L.REM_COND_ADD, function()
            local item
            if new.type == "item" then
                item = tonumber(tostring(new.itemText):match("item:(%d+)")) or tonumber(new.itemText)
                if not item and new.itemText ~= "" and C_Item and C_Item.GetItemInfoInstant then
                    item = ns.Call(C_Item.GetItemInfoInstant, new.itemText)
                end
            end
            local ok, why = Rem.AddCondition({ type = new.type, item = item, when = new.type == "shield" and "on" or new.when,
                where = new.where, text = new.text })
            if ok then new.text, new.itemText = "", ""; condTiles.Rebuild(); form:Refresh() else ns.Print(why) end
        end, width = 160, icon = "check" } })
        page.remRows = lists
    end)

    -- Look
    tabs.look = UI.SettingsPane(holder, function(form)
        preview(form)
        local look = form:Section(L.REM_LOOK_ICONS)
        look:Slider(L.REM_SIZE, 20, 64, 1, get("size"), set("size"))
        look:Slider(L.QOL_GAP, 0, 16, 1, get("gap"), set("gap"))
        look:Segment(L.REM_GROW, { { value = "RIGHT", text = L.REM_GROW_RIGHT }, { value = "LEFT", text = L.REM_GROW_LEFT },
            { value = "DOWN", text = L.REM_GROW_DOWN } }, get("grow"), set("grow"), { width = 240 })
        look:Toggle(L.REM_NAMES, get("names"), set("names"))
        look:Toggle(L.REM_TIMES, get("times"), set("times"))
        -- glow: a small icon shows the chosen glow live, its colour and "⋮" (thickness, speed) beside it
        look:Dropdown(L.REM_GLOW, function()
            return ns.Glows.Choices()
        end, get("glow"), set("glow"), { tip = L.REM_GLOW_TIP, swatch = { cget("glowColor"), cset("glowColor") },
            thumb = function(holder)
                if not holder.icon then
                    holder.icon = Rem.NewIcon(holder, false)
                    holder.icon:SetAllPoints()
                    holder.icon.icon:SetTexture(134821)
                end
                local st = s()
                local g, c = Rem.GlowOf(nil)
                Rem.Glow(holder.icon, g, c, st)
            end,
            more = function(pop)
                pop:Slider(L.REM_GLOW_SIZE, 1, 4, 1, get("glowSize"), set("glowSize"))
                pop:Slider(L.REM_GLOW_SPEED, 0.5, 2, 0.25, get("glowSpeed"), set("glowSpeed"),
                    function(v) return ("%.2f×"):format(v) end)
            end, moreTitle = L.REM_GLOW })
        local texts = form:Section(L.REM_COND)
        texts:Slider(L.QOL_TEXT_SIZE, 10, 40, 1, get("textSize"), set("textSize"),
            { swatch = { cget("textColor"), cset("textColor") } })
        local low = form:Section(L.REM_LOW)
        low:Toggle(L.QOL_ON, get("lowHealth"), set("lowHealth"), { tip = L.REM_LOW_NOTE })
        low:Slider(L.REM_LOW_PCT, 10, 80, 5, get("lowPct"), set("lowPct"), { fmt = function(v) return ("%d%%"):format(v) end })
        low:Slider(L.REM_LOW_SIZE, 12, 40, 1, get("lowSize"), set("lowSize"), { swatch = { cget("lowColor"), cset("lowColor") } })
        local thanks = form:Section(L.REM_THANKS, { wide = true })
        thanks:Toggle(L.QOL_ON, get("thanks"), set("thanks"), { col = 0, tip = L.REM_THANKS_NOTE })
        ns.Messages.Rows(thanks, { "buffThanks" })
    end)

    local bar = UI.SubTabs(content, {
        { key = "general", title = L.REM_TAB_GENERAL, icon = "settings" },
        { key = "list", title = L.REM_TAB_LIST, icon = "grid-3x3" },
        { key = "look", title = L.REM_TAB_LOOK, icon = "palette" },
    }, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        if key == "list" then for _, l in pairs(lists) do l.Rebuild() end end
        tabs[key].Refresh()
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("general")
    for key, t in pairs(tabs) do t.form.reveal = function() bar:Select(key) end end
    page.Search = function(text)
        page.query = text
        return UI.TabSearch(bar, tabs, text)
    end
    page.OnShow = function()
        if bar.current == "list" then for _, l in pairs(lists) do l.Rebuild() end end
        tabs[bar.current].Refresh()
    end
end, { section = "raid", icon = "bell", module = "reminders", new = "1.1.4" })
