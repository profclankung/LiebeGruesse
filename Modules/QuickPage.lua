-- Page "Quick actions" (Settings section): everything the quick actions bar
-- delivers, configurable – the bar as a whole (on/off, ask first or send,
-- time, combat, look, the spot shared with the notifications) and each kind of
-- line on its own (on/off, time, sound, one click or a confirming second
-- click, how many suggestions). The card "Login greetings" also holds the list of
-- greetings (characters, message, on/off, delete, add, reset). A live preview on top shows real quick action
-- lines with sample data ("Salty …") in the current settings; it is rebuilt
-- only on a change (debounced) and only while the page is on screen, and its
-- time lines (AnimationGroups) stop when the page hides.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local QB = ns.QuickBar

local QP = {}
ns.QuickPage = QP
local PV_H, PV_HEAD = 220, 34

local function buildPreview(content, onToggle)
    local box = UI.Panel(content, "rowAlt", "borderDim")
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetPoint("TOPRIGHT", -8, 0)
    box:SetHeight(PV_H)
    local icon = UI.Icon(box, "eye", 14, "accent")
    icon:SetPoint("TOPLEFT", 12, -11)
    box.caption = UI.Text(box, 12, "muted", nil, nil, true)
    box.caption:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    box.caption:SetText(ns.Upper(L.NTF_PREVIEW))
    box.sub = UI.Text(box, 11, "textDim")
    box.sub:SetPoint("LEFT", box.caption, "RIGHT", 10, 0)
    box.toggle = UI.IconButton(box, "chevron-down", 22, function() onToggle() end)
    box.toggle:SetPoint("TOPRIGHT", -8, -6)
    box.toggle.tip = L.NTF_PREVIEW_TOGGLE
    box.place = UI.Button(box, L.NTF_PLACE, 110, 24, function() ns.Window.ToggleMovers() end, "move")
    box.place:SetPoint("RIGHT", box.toggle, "LEFT", -8, 0)
    box.place.tip = { L.QK_PLACE_TIP }
    box.show = UI.Button(box, L.NTF_SHOW_SAMPLES, 170, 24, function() QB.ShowSamples() end, "sparkles")
    box.show:SetPoint("RIGHT", box.place, "LEFT", -6, 0)
    box.show.tip = { L.QK_SHOW_SAMPLES_TIP }
    -- the "screen": the lines (and, sharing the spot, a sample notification) as they will stack
    box.screen = UI.Panel(box, "bg", "borderDim")
    box.screen:SetPoint("TOPLEFT", 10, -PV_HEAD)
    box.screen:SetPoint("BOTTOMRIGHT", -10, 10)
    box.stack = UI.StackPreview(box.screen)
    box.stack:SetAllPoints()
    box.empty = UI.Text(box.screen, 11, "muted", "CENTER")
    box.empty:SetPoint("CENTER")
    return box
end

-- short summary next to the caption: "3 kinds on · 15 s · shares the notifications' spot"
local function summary()
    local q = QB.Settings()
    if not q.enabled then return Theme.HexColor("bad", L.QK_OFF) end
    local n = 0
    for _, d in ipairs(QB.KINDS) do
        if QB.KindOn(d.key) and not (d.ask and q.auto ~= "ask") then n = n + 1 end
    end
    local parts = { L.QK_SUMMARY_KINDS:format(n, #QB.KINDS), ("%d s"):format(q.ttl) }
    if QB.Docked() then parts[#parts + 1] = L.QK_SUMMARY_DOCKED end
    if not q.combat then parts[#parts + 1] = L.QK_SUMMARY_NO_COMBAT end
    return table.concat(parts, "  ·  ")
end

---------------------------------------------------------------------------
-- Login greetings: one line per greeting – on/off, characters (comma-separated
-- or picked from the guild roster), message (≤ 200 characters, no "|"), delete;
-- below "Add greeting" and "Reset to defaults". Rebuilt only on a change.
---------------------------------------------------------------------------
local GL_WIDE, GL_ONE, GL_TWO = 620, 44, 80

-- guild members for the character picker (class colour, level), filtered by the query
local function rosterEntries(q, have)
    local out = {}
    local G = ns.Guild
    for key, m in pairs(G and G.members or {}) do
        local name = ns.Names.Display(m.name or key)
        if (q == "" or name:lower():find(q, 1, true)) and not have[ns.Names.Key(name)] then
            out[#out + 1] = { value = name, text = ns.ColorName(name, m.class), sort = name,
                right = m.level and Theme.HexColor("muted", tostring(m.level)) or nil }
        end
    end
    table.sort(out, function(a, b) return a.sort < b.sort end)
    if #out == 0 then out[1] = { head = L.GREET_PICK_NONE } end
    return out
end
QP.RosterEntries = rosterEntries

function QP.GreetList(form, section, changed, show)
    local Greet = ns.Greet
    local box = CreateFrame("Frame")
    box.rows = {}
    box.searchText = L.GREET_NAMES .. " " .. L.GREET_TEXT .. " " .. L.GREET_ADD .. " " .. L.GREET_RESET
    box.empty = UI.Text(box, 12, "muted")
    box.empty:SetPoint("TOPLEFT", 20, -14)
    box.empty:SetText(L.GREET_EMPTY)

    local function layoutRow(r, w)
        local wide = w >= GL_WIDE
        r:SetHeight(wide and GL_ONE or GL_TWO)
        r.toggle:ClearAllPoints(); r.toggle:SetPoint("TOPLEFT", 16, -12)
        r.del:ClearAllPoints(); r.del:SetPoint("TOPRIGHT", -16, -11)
        r.names:ClearAllPoints(); r.pick:ClearAllPoints(); r.text:ClearAllPoints()
        local x0 = 68
        if wide then
            local avail = w - x0 - 16 - 22 - 10 - 22 - 6 - 12
            local nw = math.floor(avail * 0.42)
            r.names:SetWidth(nw)
            r.names:SetPoint("TOPLEFT", x0, -8)
            r.pick:SetPoint("LEFT", r.names, "RIGHT", 6, 0)
            r.text:SetWidth(math.max(80, avail - nw))
            r.text:SetPoint("LEFT", r.pick, "RIGHT", 12, 0)
        else
            r.names:SetWidth(math.max(80, w - x0 - 16 - 22 - 10 - 22 - 6))
            r.names:SetPoint("TOPLEFT", x0, -8)
            r.pick:SetPoint("LEFT", r.names, "RIGHT", 6, 0)
            r.text:SetWidth(math.max(80, w - x0 - 16))
            r.text:SetPoint("TOPLEFT", x0, -44)
        end
    end

    local function makeRow(i)
        local r = CreateFrame("Frame", nil, box)
        r.hover = UI.Fill(r, "hover", "BACKGROUND")
        r.hover:SetAllPoints(); r.hover:Hide()
        r.toggle = UI.Toggle(r, function() return r.entry ~= nil and r.entry.on ~= false end,
            function(v) if r.entry then r.entry.on = v and true or false; changed() end end)
        r.names = UI.EditBox(r, 200, 28, L.GREET_NAMES_PH)
        local function commitNames(self)
            if not r.entry then return end
            r.entry.names = Greet.ParseNames(self:GetText() or "")
            self:SetText(table.concat(r.entry.names, ", "))
            changed()
        end
        r.names.onEnter, r.names.onCommit = commitNames, commitNames
        r.pick = UI.IconButton(r, "users", 22, function(self)
            local e = r.entry
            if not e then return end
            local have = {}
            for _, n in ipairs(e.names) do have[ns.Names.Key(n)] = true end
            UI.SearchMenu(self, { width = 300, placeholder = L.GREET_PICK_PH, hint = L.GREET_PICK_HINT,
                build = function(q) return rosterEntries(q, have) end,
                onPick = function(name)
                    local list = {}
                    for _, n in ipairs(e.names) do list[#list + 1] = n end
                    list[#list + 1] = name
                    e.names = Greet.ParseNames(list)
                    r.names:SetText(table.concat(e.names, ", "))
                    changed()
                end })
        end)
        r.pick.tip = L.GREET_PICK
        r.pick.tipLines = { L.GREET_PICK_TIP }
        r.text = UI.EditBox(r, 200, 28, L.GREET_TEXT_PH)
        if r.text.SetMaxLetters then r.text:SetMaxLetters(Greet.MAX_TEXT) end
        local function commitText(self)
            if not r.entry then return end
            local t = Greet.CleanText(self:GetText() or "")
            -- an empty message keeps the old one (a greeting always says something)
            if t ~= "" then r.entry.text = t end
            self:SetText(r.entry.text or "")
            changed()
        end
        r.text.onEnter, r.text.onCommit = commitText, commitText
        r.del = UI.IconButton(r, "trash-2", 22, function()
            if r.entry then Greet.Delete(r.entry.id); box.Rebuild(); changed() end
        end, true)
        r.del.tip = L.GREET_DELETE
        r.del.tipLines = { L.GREET_DELETE_TIP }
        for _, f in ipairs({ r.names, r.text }) do
            f:HookScript("OnEnter", function(self)
                r.hover:Show()
                local isNames = self == r.names
                UI.Tooltip(self, isNames and L.GREET_NAMES or L.GREET_TEXT, { isNames and L.GREET_NAMES_TIP or L.GREET_TEXT_TIP })
            end)
            f:HookScript("OnLeave", function() r.hover:Hide(); GameTooltip:Hide() end)
        end
        box.rows[i] = r
        return r
    end

    function box.Rebuild()
        local list = Greet.List()
        local w = box:GetWidth() or 0
        if w < 100 then w = 900 end
        local y = 0
        for i, e in ipairs(list) do
            local r = box.rows[i] or makeRow(i)
            r.entry = e
            layoutRow(r, w)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetPoint("RIGHT", box, "RIGHT", 0, 0)
            if r.toggle.Refresh then r.toggle:Refresh() end
            if not r.names:HasFocus() then r.names:SetText(table.concat(e.names, ", ")) end
            if not r.text:HasFocus() then r.text:SetText(e.text or "") end
            r:Show()
            y = y + ((w >= GL_WIDE) and GL_ONE or GL_TWO)
        end
        for i = #list + 1, #box.rows do box.rows[i]:Hide(); box.rows[i].entry = nil end
        box.empty:SetShown(#list == 0)
        local h = (#list == 0) and 40 or y
        box.width = w
        box.renders = (box.renders or 0) + 1
        if math.abs((box:GetHeight() or 0) - h) > 0.5 then
            box:SetHeight(h)
            if not box.inLayout then box.inLayout = true; form:Layout(); box.inLayout = nil end
        end
    end
    -- a narrower card: one line per greeting becomes two
    box:SetScript("OnSizeChanged", function(self, w)
        if not (w and self.width) or math.abs(w - self.width) < 0.5 then return end
        if (w >= GL_WIDE) ~= (self.width >= GL_WIDE) then self.Rebuild()
        else
            for _, r in ipairs(self.rows) do if r:IsShown() then layoutRow(r, w) end end
            self.width = w
        end
    end)
    section:Custom(box, 40, { show = show })
    -- the form's refresh (page shown, a switch changed) also refreshes the list
    box.control = { Refresh = function() box.Rebuild() end }
    section:Note(L.GREET_MODULE_OFF, { col = 0, height = 16, show = function() return show() and not Greet.Enabled() end })
    section:Buttons({
        { L.GREET_ADD, function() Greet.Add(); box.Rebuild(); changed() end, width = 170, icon = "message-circle", tip = L.GREET_ADD_TIP },
        { L.GREET_RESET, function() Greet.Reset(); box.Rebuild(); changed() end, width = 190, icon = "rotate-ccw", tip = L.GREET_RESET_TIP },
    }, { col = 0, show = show })
    QP.greetBox = box
    box.Rebuild()
    return box
end

UI.AddPage("quick", L.QB_TITLE, 91.5, function(content, page)
    local q = QB.Settings
    page.head = L.HEAD_QUICK
    -- tabs as on the Quality of life page; the live preview stays above all of
    -- them (every tab changes what it shows)
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -38)
    holder:SetPoint("BOTTOMRIGHT")
    local panes = CreateFrame("Frame", nil, holder)
    local tabs = { lines = UI.FormPane(panes), look = UI.FormPane(panes), test = UI.FormPane(panes) }
    local form, fLook, fTest = tabs.lines.form, tabs.look.form, tabs.test.form

    local pv
    local function layoutPreview()
        local open = q().previewOpen ~= false
        pv:SetHeight(open and PV_H or PV_HEAD)
        pv.screen:SetShown(open)
        Theme.SetIcon(pv.toggle.icon or pv.toggle, open and "chevron-down" or "chevron-right")
        local w = pv:GetWidth() or 900
        pv.show:SetShown(w >= 480)
        pv.sub:SetShown(w >= 680)
        if not open then QB.StopPreview(pv.stack.qbRows) end
    end
    pv = buildPreview(holder, function()
        q().previewOpen = not (q().previewOpen ~= false)
        layoutPreview()
        pv.Update()
    end)
    panes:SetPoint("TOPLEFT", pv, "BOTTOMLEFT", 0, -8)
    panes:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT")

    -- rebuilt only on a change (debounced) and only while the page is open
    function pv.Update()
        ns.Debounce("quick-preview", 0.05, function()
            if pv:IsVisible() and content:IsVisible() then pv.Render() end
        end)
    end
    function pv.Render()
        pv.renders = (pv.renders or 0) + 1
        pv.sub:SetText(summary())
        if q().previewOpen == false then return end
        local list = QB.PreviewList()
        local on = q().enabled and #list > 0
        local docked = UI.ToastStackDocked()
        -- sharing the spot: one sample notification shows how both stack (order, gap)
        pv.stack:Update({ "lvl" }, { max = 1, noToasts = not docked, qb = on, qbAlways = true, qbList = list, qbLayout = true })
        pv.lines = on and list or {}
        pv.empty:SetShown(not pv.stack.qbShown)
        pv.empty:SetText(not q().enabled and L.QK_PREVIEW_OFF or L.QK_PREVIEW_NONE)
    end
    -- the page went off screen: the preview's time lines stop
    local function stop() QB.StopPreview(pv.stack.qbRows); ns.CancelDebounce("quick-preview") end
    pv:HookScript("OnSizeChanged", function() layoutPreview(); pv.Update() end)
    pv:HookScript("OnShow", function() layoutPreview(); pv.Update() end)
    pv:HookScript("OnHide", stop)
    content:HookScript("OnHide", stop)
    QB.RefreshPreview = function() if pv:IsVisible() and content:IsVisible() then pv.Update() end end
    QP.preview = pv
    local function changed() UI.ToastAnchor(); pv.Update() end
    local function get(k) return function() return q()[k] end end
    local function set(k) return function(v) q()[k] = v; changed() end end
    local function on() return q().enabled end
    local function pct(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end
    local function px(v) return ("%d px"):format(v) end
    local function secs(v) return ("%d s"):format(v) end

    -- General
    local general = form:Section(L.NOTIFY_GENERAL)
    general:Note(L.QB_HINT, { col = 0, height = 44 })
    general:Toggle(L.QB_ENABLED, get("enabled"), set("enabled"))
    general:Segment(L.QB_AUTO, { { value = "ask", text = L.QB_AUTO_ASK }, { value = "send", text = L.QB_AUTO_SEND } },
        get("auto"), set("auto"), { width = 220, tip = L.QB_AUTO_TIP, show = on })
    general:Slider(L.QB_TTL, 10, 120, 5, get("ttl"), set("ttl"), { fmt = secs, tip = L.QK_TTL_TIP, show = on })
    general:Toggle(L.QK_COMBAT, get("combat"), set("combat"), { tip = L.QK_COMBAT_TIP, show = on })
    general:Buttons({ { L.NTF_SHOW_SAMPLES, function() QB.ShowSamples() end, width = 190, icon = "sparkles", tip = L.QK_SHOW_SAMPLES_TIP },
        { L.NTF_PLACE, function() ns.Window.ToggleMovers() end, width = 130, icon = "move", tip = L.QK_PLACE_TIP },
        { L.QK_CLEAR, function() QB.Clear() end, width = 150, icon = "x", tip = L.QK_CLEAR_TIP } }, { col = 0 })

    -- one card per kind of line
    local sounds = function()
        local list = {}
        for _, s in ipairs(QB.SOUNDS) do list[#list + 1] = { value = s, text = L["NTF_SOUND_" .. s] } end
        return list
    end
    for _, d in ipairs(QB.KINDS) do
        local key = d.key
        local function k() return QB.Kind(key) end
        local function kget(f) return function() return k()[f] end end
        local function kset(f) return function(v) k()[f] = v; changed() end end
        -- "ask first" kinds only exist while answers for players without the addon wait in the bar
        local function usable() return q().enabled and not (d.ask and q().auto ~= "ask") end
        local function kon() return usable() and QB.KindOn(key) end
        local s = form:Section(L[d.title], { show = on })
        s:Note(L["QK_K_" .. key:upper() .. "_NOTE"], { col = 0, height = 30 })
        if d.ask then s:Note(L.QK_ASK_ONLY, { col = 0, height = 16, show = function() return q().enabled and q().auto ~= "ask" end }) end
        s:Toggle(L[d.label], function() return QB.KindOn(key) end, function(v) QB.SetKindOn(key, v); changed() end,
            { tip = L[d.tip], show = usable })
        s:Slider(L.QK_KIND_TTL, 0, 120, 5, kget("ttl"), kset("ttl"), { tip = L.QK_KIND_TTL_TIP, show = kon,
            fmt = function(v) return v == 0 and L.QK_TTL_DEFAULT:format(QB.KindTTL(key)) or secs(v) end })
        s:Dropdown(L.NTF_K_SOUND, sounds, kget("sound"), function(v)
            k().sound = v
            -- hear it right away
            if v ~= "none" then ns.Sound(v) end
            changed()
        end, { width = 200, tip = L.QK_SOUND_TIP, show = kon })
        s:Segment(L.QK_CLICK, { { value = "send", text = L.QK_CLICK_send }, { value = "confirm", text = L.QK_CLICK_confirm } },
            kget("click"), kset("click"), { width = 260, tip = L.QK_CLICK_TIP, show = kon })
        if d.picks then
            s:Slider(L.QK_PICKS_MAX, 1, 5, 1, kget("max"), kset("max"),
                { tip = L.QK_PICKS_MAX_TIP, show = kon, fmt = function(v) return ("%d"):format(v) end })
        end
        s:Buttons({ { L.QK_SHOW_KIND, function() QB.ShowSamples(key) end, width = 170, icon = "sparkles", tip = L.QK_SHOW_KIND_TIP } },
            { col = 0, show = kon })
        if key == "greet" then QP.GreetList(form, s, changed, usable) end
    end

    -- Spot (where the lines appear) comes before the look: shared with the
    -- notifications (the same values as Notifications › Notifications & quick actions)
    local spot = fLook:Section(L.NTF_STACK, { show = on })
    local function st() return ns.Notify.Settings().stack end
    local function docked() return st().docked == true end
    spot:Note(L.NTF_STACK_NOTE, { col = 0, height = 30 })
    spot:Toggle(L.NTF_DOCK, docked, function(v) ns.Notify.SetDocked(v); pv.Update() end, { tip = L.NTF_DOCK_TIP })
    spot:Segment(L.NTF_ORDER, { { value = "above", text = L.NTF_ORDER_ABOVE }, { value = "below", text = L.NTF_ORDER_BELOW } },
        function() return st().order end, function(v) st().order = v; changed() end,
        { width = 260, tip = L.NTF_ORDER_TIP, show = docked })
    spot:Slider(L.NTF_STACK_GAP, 0, 40, 1, function() return st().gap end, function(v) st().gap = v; changed() end,
        { fmt = px, show = docked })
    spot:Note(L.NTF_QB_DOCK_NOTE, { col = 0, height = 16, show = docked })
    spot:Buttons({ { L.NTF_PLACE, function() ns.Window.ToggleMovers() end, width = 150, icon = "move", tip = L.QK_PLACE_TIP },
        { L.QK_NOTIFY_OPTIONS, function() ns.Window.ShowSettings("notifications", L.NTF_STACK) end, width = 210, icon = "newspaper" } },
        { col = 0 })

    -- "⋮" of a line text: size (0 = its own), outline (unset = soft shadow), colour
    -- (unset = the theme's) and an X / Y offset; UI/QuickBar.lua applies them on every layout
    local function textMore(prefix, color)
        local Q = ns.QoLKit
        local size = Q.TextOptions(q, prefix, nil, changed, nil, { noOutline = true, noColor = true })
        local rest = Q.TextOptions(q, prefix, nil, changed, true, { noOutline = true, color = color, offsets = true })
        return function(pop)
            size(pop)
            pop:Dropdown(L.TEXT_OUTLINE, Q.OutlineItems, function() return q()[prefix .. "Outline"] or "SHADOW" end,
                function(v) q()[prefix .. "Outline"] = v; changed() end)
            rest(pop)
        end
    end
    -- own colours: unset follows the theme; picking the theme's colour (or the reset dot) unsets it
    local function themeColor(role) return function() return { Theme.Color(role) } end end
    local function colorGet(k, fn)
        return function()
            local r, g, b, a = fn(q())
            local c = q()[k]
            return r, g, b, a, type(c) == "table" and c.m or nil
        end
    end
    local function colorSet(k, role)
        return function(r, g, b, a, m)
            local tr, tg, tb, ta = Theme.Color(role)
            local same = not m and math.abs(r - tr) < 0.002 and math.abs(g - tg) < 0.002 and math.abs(b - tb) < 0.002
                and math.abs((a or 1) - (ta or 1)) < 0.002
            q()[k] = (not same) and UI.ColorTable(r, g, b, a, m) or nil
            changed()
        end
    end

    -- Look: style, size and how many first; then direction, order, spacing and extras
    local look = fLook:Section(L.QB_LOOK, { grid = true, show = on })
    look:Segment(L.QB_STYLE, { { value = "full", text = L.QB_STYLE_full }, { value = "text", text = L.QB_STYLE_text },
        { value = "icons", text = L.QB_STYLE_icons } }, get("style"), set("style"), { width = 240, tip = L.QB_STYLE_TIP })
    look:Segment(L.QK_SIZE, { { value = "normal", text = L.QK_SIZE_normal }, { value = "compact", text = L.QK_SIZE_compact } },
        get("size"), set("size"), { width = 220, tip = L.QK_SIZE_TIP,
            more = textMore("sub", { Theme.Color("muted") }), moreTitle = L.QK_TEXT_SUB })
    look:Slider(L.QB_MAX, 1, 8, 1, get("max"), set("max"), { tip = L.QK_MAX_TIP, fmt = function(v) return ("%d"):format(v) end })
    look:Slider(L.CD_SCALE, 0.6, 1.6, 0.05, get("scale"), set("scale"), { fmt = pct })
    look:Slider(L.QB_WIDTH, QB.MIN_W, QB.MAX_W, 10, get("width"), set("width"),
        { fmt = px, show = function() return q().style ~= "icons" end,
          more = textMore("text", { Theme.Color("text") }), moreTitle = L.QK_TEXT_TITLE })
    look:Dropdown(L.QB_GROW, function()
        local list = {}
        for _, g in ipairs({ "auto", "down", "up", "right", "left" }) do list[#list + 1] = { value = g, text = L["QB_GROW_" .. g] } end
        return list
    end, get("grow"), set("grow"), { tip = L.QB_GROW_TIP })
    look:Segment(L.QB_ORDER, { { value = "newest", text = L.QB_ORDER_NEWEST }, { value = "oldest", text = L.QB_ORDER_OLDEST } },
        get("order"), set("order"), { width = 220, tip = L.QB_ORDER_TIP })
    look:Slider(L.CD_SPACING, 0, 16, 1, get("gap"), set("gap"), { fmt = px })
    look:Toggle(L.QB_SHOW_TIMER, get("timer"), set("timer"), { tip = L.QB_SHOW_TIMER_TIP })
    look:Toggle(L.QB_SHOW_CLOSE, get("close"), set("close"),
        { tip = L.QB_SHOW_CLOSE_TIP, show = function() return q().style ~= "icons" end })
    look:Toggle(L.QB_SHOW_MORE, get("more"), set("more"), { tip = L.QB_SHOW_MORE_TIP })
    look:Color(L.QK_ACCENT_COLOR, colorGet("accentColor", QB.Accent), colorSet("accentColor", "accent"),
        { tip = L.QK_ACCENT_COLOR_TIP, default = themeColor("accent") })
    look:Color(L.QK_BG_COLOR, colorGet("bgColor", QB.Background), colorSet("bgColor", "bg"),
        { alpha = true, tip = L.QK_BG_COLOR_TIP, default = themeColor("bg") })

    -- Test
    local test = fTest:Section(L.NOTIFY_TEST)
    test:Note(L.QK_TEST_NOTE, { col = 0, height = 16 })
    test:Buttons({ { L.QK_TEST_QUICK, function() QB.Test() end, width = 170, icon = "sparkles" },
        { L.QK_TEST_LAYOUT, function() QB.TestLayout() end, width = 170, icon = "layout-grid" },
        { L.QK_TEST_KINDS, function() QB.TestKinds() end, width = 170, icon = "info" },
        { L.QK_TEST_COMBAT, function() QB.TestCombat() end, width = 170, icon = "swords" } }, { col = 0 })

    -- every change (also sliders, which do not refresh the form) updates the preview
    for _, f in ipairs({ form, fLook, fTest }) do
        local baseRefresh = f.Refresh
        function f:Refresh() baseRefresh(self); pv.Update() end
    end
    for _, t in pairs(tabs) do t.form:Layout() end

    local bar = UI.SubTabs(content, {
        { key = "lines", title = L.QK_TAB_LINES, icon = "zap" },
        { key = "look", title = L.QK_TAB_LOOK, icon = "palette" },
        { key = "test", title = L.QK_TAB_TEST, icon = "sparkles" },
    }, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        tabs[key].Refresh()
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("lines")
    for key, t in pairs(tabs) do t.form.reveal = function() bar:Select(key) end end
    page.Search = function(text) return UI.TabSearch(bar, tabs, text) end
    page.SearchEnter = function() tabs[bar.current].form:JumpFirst() end
    page.OnShow = function() tabs[bar.current].Refresh(); layoutPreview() end
    page.preview = pv
    layoutPreview()
end, { section = "settings", icon = "zap" })
