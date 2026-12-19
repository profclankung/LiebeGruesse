-- Blessings page: the three parts on top as cards – the button (like the
-- bell), the assignment strip and the blessing bar – each with a small picture
-- and its switch; a click on a card shows its settings below. Then who sees
-- button and strip, sync with PallyPower, smart assign and the whisper text.
-- Assigning itself happens in the strip (Modules/Blessings/Assign.lua).
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local B = ns.Blessings

local CARD_H, PIC_H = 172, 104
local function blessTex(t, key) t:SetTexture(B.Icon(key)); Theme.Crop(t) end

---------------------------------------------------------------------------
-- Card pictures (static, drawn once)
---------------------------------------------------------------------------
local function picButton(pic)
    local b = UI.Panel(pic, "bg", "accent")
    b:SetSize(40, 40)
    b:SetPoint("CENTER")
    local ic = UI.Icon(b, "sparkles", 18, "accent")
    ic:SetPoint("CENTER")
    local badge = UI.Panel(b, "bad", "bg")
    badge:SetSize(17, 17)
    badge:SetPoint("TOPRIGHT", 8, 8)
    local n = UI.Text(badge, 10, "text", "CENTER", nil, true)
    n:SetPoint("CENTER")
    n:SetText("4")
end

local function picStrip(pic)
    local grid = CreateFrame("Frame", nil, pic)
    grid:SetSize(8 * 21 - 3, 3 * 21 - 3)
    grid:SetPoint("CENTER")
    local plan = { "kings", "might", "wisdom" }
    for r = 1, 3 do
        for c = 1, 8 do
            local key = (r == 1) and "kings" or ((r == 2) and (c <= 3 and "might" or "wisdom") or (c % 3 == 0 and nil or plan[(c % 2) + 2]))
            local cell = UI.Panel(grid, "input", "borderDim")
            cell:SetSize(18, 18)
            cell:SetPoint("TOPLEFT", (c - 1) * 21, -(r - 1) * 21)
            if key then
                local t = cell:CreateTexture(nil, "ARTWORK")
                t:SetPoint("TOPLEFT", 2, -2); t:SetPoint("BOTTOMRIGHT", -2, 2)
                blessTex(t, key)
            end
        end
    end
end

local function picBar(pic)
    local rows = { { "WARRIOR", "6/6", "good" }, { "HUNTER", "2/3", "warn" }, { "MAGE", "4/4", "good" }, { "WARLOCK", "0/3", "bad" } }
    for i, r in ipairs(rows) do
        local row = UI.Panel(pic, "panel", "borderDim")
        row:SetSize(150, 19)
        row:SetPoint("TOP", 0, -10 - (i - 1) * 22)
        local cr, cg, cb = ns.ClassColor(r[1])
        local stripe = row:CreateTexture(nil, "ARTWORK")
        stripe:SetColorTexture(cr, cg, cb, 1)
        stripe:SetSize(2, 11); stripe:SetPoint("LEFT", 5, 0)
        local name = UI.Text(row, 10, "text")
        name:SetPoint("LEFT", 12, 0)
        name:SetText(ns.Hex(cr, cg, cb, ns.ClassName(r[1])))
        local count = UI.Text(row, 10, r[3], "RIGHT", nil, true)
        count:SetPoint("RIGHT", -6, 0)
        count:SetText(r[2])
        local t = row:CreateTexture(nil, "ARTWORK")
        t:SetSize(13, 13); t:SetPoint("RIGHT", count, "LEFT", -4, 0)
        blessTex(t, "kings")
    end
end

---------------------------------------------------------------------------
-- The three cards; sel() / pick(key) is the card whose settings show
---------------------------------------------------------------------------
local function makeCards(defs, sel, pick)
    local f = CreateFrame("Frame")
    f.cards = {}
    for i, d in ipairs(defs) do
        local c = CreateFrame("Button", nil, f, "BackdropTemplate")
        UI.Round(c, 3)
        UI.Skin(c, "panel", "borderDim")
        c.pic = CreateFrame("Frame", nil, c)
        c.pic:SetPoint("TOPLEFT", 1, -1); c.pic:SetPoint("TOPRIGHT", -1, -1)
        c.pic:SetHeight(PIC_H)
        c.picBg = UI.Fill(c.pic, "input", "BACKGROUND"); c.picBg:SetAllPoints()
        c.rule = UI.Fill(c, "borderDim", "ARTWORK")
        ns.UI.Hair(c.rule); c.rule:SetPoint("TOPLEFT", c.pic, "BOTTOMLEFT"); c.rule:SetPoint("TOPRIGHT", c.pic, "BOTTOMRIGHT")
        ns.Safe(d.draw, c.pic)
        c.title = UI.Text(c, 14, "text", nil, nil, true)
        c.title:SetPoint("TOPLEFT", c.pic, "BOTTOMLEFT", 12, -10)
        c.title:SetText(d.title)
        c.desc = UI.Text(c, 11, "textDim")
        c.desc:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4)
        c.desc:SetPoint("RIGHT", c, "RIGHT", d.get and -60 or -12, 0)
        c.desc:SetWordWrap(true)
        c.desc:SetJustifyH("LEFT")
        c.desc:SetText(d.desc)
        if d.get then
            c.toggle = UI.Toggle(c, d.get, d.set)
            c.toggle:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -(PIC_H + 12))
            c.toggle:SetFrameLevel(c:GetFrameLevel() + 3)
        elseif d.button then
            c.button = UI.Button(c, d.button, 70, 22, d.click)
            c.button:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -(PIC_H + 10))
            c.button:SetFrameLevel(c:GetFrameLevel() + 3)
            c.desc:SetPoint("RIGHT", c, "RIGHT", -92, 0)
        end
        c.key = d.key
        c:SetScript("OnClick", function() pick(d.key) end)
        c:SetScript("OnEnter", function(self) if sel() ~= self.key then self:SetBackdropBorderColor(Theme.Color("accentDim")) end end)
        c:SetScript("OnLeave", function() f.Paint() end)
        f.cards[i] = c
    end
    function f.Paint()
        for _, c in ipairs(f.cards) do
            local on = sel() == c.key
            c:SetBackdropBorderColor(Theme.Color(on and "accent" or "borderDim"))
            if c.toggle then c.toggle:Refresh() end
        end
    end
    local function layout()
        local w = f:GetWidth() or 0
        if w <= 0 then return end
        local gap = 12
        local cw = math.floor((w - 2 * gap) / 3)
        for i, c in ipairs(f.cards) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", (i - 1) * (cw + gap), 0)
            c:SetSize(cw, CARD_H)
        end
    end
    f:SetScript("OnSizeChanged", layout)
    f:SetScript("OnShow", function() layout(); f.Paint() end)
    Theme.OnApply(function() f.Paint() end)
    return f
end

UI.AddPage("blessings", L.PAGE_BLESSINGS, 33, function(root, page)
    page.head = L.MOD_BLESSINGS_TEXT
    local sel = "bar"
    local form
    local function o() return B.Settings() end
    local function barUpdate()
        ns.AfterCombat("bless-bar", ns.BlessingsBar.Update)
        if ns.BlessOverview then ns.BlessOverview.Update() end   -- a paladin without the bar may use the overview icon
    end
    local ovUpdate = function() if ns.BlessOverview then ns.BlessOverview.Update(); if ns.BlessOverview.ShouldShow() then B.RosterChanged() end end end
    local function ovLook() if ns.BlessOverview then ns.BlessOverview.Update() end end   -- text looks: no roster scan
    local function is(key) return function() return sel == key end end
    local cards

    local pane = UI.SettingsPane(root, function(f)
        form = f
        local Q, store = ns.QoLKit, ns.BlessingsBar.LookStore(o)
        local function textMore(prefix, opts, after) return Q and Q.TextOptions(store, prefix, nil, after or barUpdate, nil, opts) or nil end

        -- (no preview band any more, 12-16: Open and Move sit under the three parts)
        -- the three parts
        local parts = form:Section(L.BLESS_PARTS, { bare = true })
        cards = makeCards({
            { key = "button", title = L.BLESS_CARD_BUTTON, desc = L.BLESS_CARD_BUTTON_DESC, draw = picButton,
              get = function() if B.IsPaladin() then return o().palIcon ~= false end; return (o().overview or "off") ~= "off" end,
              set = function(v)
                  if B.IsPaladin() then o().palIcon = v else o().overview = v and "lead" or "off" end
                  ovUpdate(); if form then form:Refresh() end
              end },
            { key = "strip", title = L.BLESS_CARD_STRIP, desc = L.BLESS_CARD_STRIP_DESC, draw = picStrip,
              button = L.BLESS_OPEN, click = function() ns.BlessAssign.Toggle() end },
            { key = "bar", title = L.BLESS_CARD_BAR, desc = L.BLESS_CARD_BAR_DESC, draw = picBar,
              get = function() return o().bar and true or false end, set = function(v) o().bar = v; barUpdate() end },
        }, function() return sel end, function(key)
            sel = key
            cards.Paint()
            form:Refresh()
        end)
        parts:Custom(cards, CARD_H)
        parts:Buttons({
            { L.BLESS_OPEN, function() ns.BlessAssign.Toggle() end, icon = "sparkles", width = 150 },
            { L.MOVE_ELEMENTS, function() ns.Window.ToggleMovers() end, icon = "move", width = 150 },
        })

        -- who sees button and strip (no module of its own for the raid lead)
        local who = form:Section(L.BLESS_WHO_SECTION)
        who:Segment(L.BLESS_WHO, { { value = "off", text = L.BLESS_WHO_PALADINS }, { value = "lead", text = L.BLESS_WHO_LEAD },
            { value = "always", text = L.BLESS_WHO_ALL } },
            function() return o().overview or "off" end, function(v) o().overview = v; ovUpdate(); cards.Paint() end,
            { width = 330, col = 0, tip = L.BLESS_WHO_TIP,
              more = textMore("ovName", { class = true, color = { Theme.Color("text") } }, ovLook), moreTitle = L.BLESS_OV_LOOK_NAMES })
        who:Toggle(L.BLESS_OV_MIN, function() return o().overviewMin ~= false end, function(v) o().overviewMin = v and true or false; ovUpdate() end,
            { col = 0, tip = L.BLESS_OV_MIN_TIP, more = textMore("ovBadge", { color = { 1, 1, 1 } }, ovLook), moreTitle = L.BLESS_OV_LOOK_BADGE })
        who:Toggle(L.BLESS_OV_COMPACT, function() return o().ovCompact == true end, function(v) o().ovCompact = v; ovUpdate() end,
            { col = 0, tip = L.BLESS_OV_COMPACT_TIP })

        -- button
        local btn = form:Section(L.BLESS_CARD_BUTTON, { show = is("button") })
        btn:Toggle(L.BLESS_PAL_ICON, function() return o().palIcon ~= false end, function(v) o().palIcon = v; ovUpdate(); cards.Paint() end,
            { tip = L.BLESS_PAL_ICON_TIP, show = B.IsPaladin })
        btn:Slider(L.BLESS_OPT_SCALE, 0.6, 1.6, 0.05, function() return ns.Movers.Scale("blessOverview") end,
            function(v) ns.Movers.SetScale("blessOverview", v) end, { fmt = function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end,
            more = textMore("ovCount", { noColor = true, offsets = true }, ovLook), moreTitle = L.BLESS_OV_LOOK_COUNTS })
        btn:Buttons({ { L.BLESS_OV_TRY, function() ns.BlessOverview.Test() end, width = 170, icon = "eye" } })

        -- assignment strip
        local strip = form:Section(L.BLESS_CARD_STRIP, { show = is("strip") })
        strip:Note(L.BLESS_STRIP_NOTE, { col = 0 })
        strip:Toggle(L.BLESS_FREE, function() return o().freeAssign end, function(v) o().freeAssign = v; B.Share(B.Me()) end, { tip = L.BLESS_FREE_TIP })
        strip:Toggle(L.BLESS_AUTO_NEW, function() return o().autoNew ~= false end, function(v) o().autoNew = v end, { tip = L.BLESS_AUTO_NEW_TIP })
        strip:Toggle(L.BLESS_MA_TANK, function() return o().mainAssistTank == true end, function(v) o().mainAssistTank = v; B.RosterChanged() end,
            { tip = L.BLESS_MA_TANK_TIP })
        -- the bench: raid groups from … on are not blessed
        local benchItems = { { value = 0, text = L.BLESS_BENCH_OFF } }
        for g = 8, 2, -1 do benchItems[#benchItems + 1] = { value = g, text = g == 8 and L.BLESS_BENCH_ONE:format(8) or L.BLESS_BENCH_FROM:format(g) } end
        strip:Dropdown(L.BLESS_BENCH, benchItems, function() return tonumber(o().bench) or 0 end,
            function(v) o().bench = tonumber(v) or 0; B.RosterChanged() end, { width = 160, tip = L.BLESS_BENCH_TIP })
        strip:Segment(L.BLESS_ANNOUNCE_TO, { { value = "group", text = L.BLESS_ANNOUNCE_GROUP }, { value = "rw", text = L.BLESS_ANNOUNCE_RW },
            { value = "channel", text = L.BLESS_ANNOUNCE_CHANNEL } },
            function() return o().announce or "group" end, function(v) o().announce = v; if form then form:Refresh() end end,
            { width = 270, tip = L.BLESS_ANNOUNCE_TO_TIP })
        strip:Edit(L.BLESS_ANNOUNCE_CHANNEL_NAME, function() return o().announceChannel or "" end, function(v) o().announceChannel = v end,
            { width = 160, placeholder = L.BLESS_ANNOUNCE_CHANNEL_PH, show = function() return o().announce == "channel" end })
        strip:Buttons({
            { L.BLESS_OPEN_STRIP, function() ns.BlessAssign.Show() end, width = 190, icon = "layout-grid" },
            { L.BLESS_SMART, function() B.SmartAssign() end, width = 150, icon = "sparkles", tip = L.BLESS_SMART_TIP },
            { L.BLESS_ANNOUNCE, function() B.Announce() end, width = 130, icon = "megaphone" },
            { L.BLESS_PRESETS, function(self) B.PresetMenu(self) end, width = 130, icon = "layers", tip = L.BLESS_PRESETS_TIP },
        })

        -- blessing bar: the bar with sample classes, as it looks with these settings
        local bar = form:Section(L.BLESS_BAR, { show = is("bar") })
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
        -- the "Cast next" button
        local nxt = form:Section(L.BLESS_AUTO, { show = is("bar") })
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
        local selfB = form:Section(L.BLESS_SELF_SECTION, { show = is("bar") })
        local function choices(list) return function() return ns.BlessingsBar.SelfChoices(list) end end
        selfB:Toggle(L.BLESS_SELF_AURA, function() return o().aura == true end, function(v) o().aura = v; barUpdate() end, { tip = L.BLESS_SELF_TIP })
        selfB:Dropdown(L.BLESS_SELF_AURA_PICK, choices(ns.BlessingsBar.AURAS), function() return o().auraSpell or ns.BlessingsBar.SelfChoice("aura") end,
            function(v) ns.BlessingsBar.SetSelfSpell("aura", v) end, { show = function() return o().aura == true end })
        selfB:Toggle(L.BLESS_SELF_SEAL, function() return o().seal == true end, function(v) o().seal = v; barUpdate() end, { tip = L.BLESS_SELF_TIP })
        selfB:Dropdown(L.BLESS_SELF_SEAL_PICK, choices(ns.BlessingsBar.SEALS), function() return o().sealSpell or ns.BlessingsBar.SelfChoice("seal") end,
            function(v) o().sealSpell = v; barUpdate() end, { show = function() return o().seal == true end })
        selfB:Toggle(L.BLESS_SELF_FURY, function() return o().fury == true end, function(v) o().fury = v; barUpdate() end, { tip = L.BLESS_SELF_FURY_TIP_OPT })
        selfB:Toggle(L.BLESS_SELF_OATH_OPT, function() return o().oath ~= false end, function(v) o().oath = v; barUpdate() end, { tip = L.BLESS_SELF_OATH_OPT_TIP })

        -- sync with paladins without this addon
        local sync = form:Section(L.BLESS_SYNC)
        sync:Toggle(L.BLESS_WHISPER_GUESTS, function() return o().whisperGuests ~= false end, function(v) o().whisperGuests = v end, { tip = L.BLESS_WHISPER_GUESTS_TIP })
        sync:Toggle(L.BLESS_PP_READ, function() return o().ppRead end, function(v) o().ppRead = v; if v then B.Request() end end, { tip = L.BLESS_PP_READ_TIP })
        sync:Toggle(L.BLESS_PP_SYNC, function() return o().ppSync end, function(v) o().ppSync = v; if v then B.Share(B.Me()) end end, { tip = L.BLESS_PP_SYNC_TIP })

        -- smart assign: what each kind of player wants, best first; shareable
        local Prios = ns.BlessPrios
        local prio = form:Section(L.BLESS_PRIO_SECTION, { grid = true })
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
        local msgs = form:Section(L.MSG_SECTION, { wide = true })
        ns.Messages.Rows(msgs, { "blessWhisper" })
    end)
    pane:SetAllPoints(root)
    pane:Show()

    -- jumping to a section (bar ⋮ › Options, the button's ⋮) picks its card first
    local jump = form.JumpTo
    function form:JumpTo(label)
        if label == L.BLESS_BAR or label == L.BLESS_SELF_SECTION then sel = "bar"
        elseif label == L.BLESS_CARD_BUTTON or label == L.BLESS_OV_SECTION then sel = "button"; label = L.BLESS_CARD_BUTTON
        elseif label == L.BLESS_CARD_STRIP then sel = "strip" end
        cards.Paint()
        self:Refresh()
        return jump(self, label)
    end
    page.Search = function(text) page.query = text; return form:Filter(text or "") end
    page.SearchEnter = function() form:JumpFirst() end
    page.ShowSettings = function() end
    page.ShowMain = function() end
    page.OnShow = function()
        -- the bar was closed with its cross: opening the page brings it back
        if ns.BlessingsBar and ns.BlessingsBar.Reopen then ns.BlessingsBar.Reopen() end
        cards.Paint()
        pane.Refresh()
    end
end, { section = "raid", icon = "sparkles", module = "blessings" })
