-- Page "Quality of life" (raid tools), one tab each: Righteous Fury warning, debuffs on the
-- target, lava jump bar, healer mana, auto need and the item manager – each with "Preview" (sample content on
-- screen for 20 s) and "Place" (unlock mode, where they show samples as well).
local _, ns = ...
local UI, Theme, L, Items = ns.UI, ns.Theme, ns.L, ns.Items
local Q = ns.QoLKit
local RF, DB, Lava, Need, Mana, IM = ns.RF, ns.QoLDebuffs, ns.QoLLava, ns.QoLNeed, ns.QoLMana, ns.QoLItems

local ROW_H = 28

-- a list of rows (icon, text, optional switch, remove cross) inside a form
local function listFrame(form, fill, onMove)
    local f = CreateFrame("Frame")
    f.rows = {}
    f.onMove = onMove
    -- drag & drop: a line shows where the row lands
    f.drop = UI.Fill(f, "accent", "OVERLAY")
    f.drop:SetHeight(2)
    f.drop:Hide()
    local function track()
        local top = f:GetTop()
        if not top or not GetCursorPosition then return end
        local _, y = GetCursorPosition()
        y = y / f:GetEffectiveScale()
        local n = 0
        for _, r in ipairs(f.rows) do if r:IsShown() then n = n + 1 end end
        local slot = math.floor((top - y) / (ROW_H + 2) + 0.5) + 1
        slot = math.max(1, math.min(n + 1, slot))
        f.dropAt = slot
        f.drop:ClearAllPoints()
        f.drop:SetPoint("TOPLEFT", 0, -(slot - 1) * (ROW_H + 2) + 1)
        f.drop:SetPoint("TOPRIGHT", 0, -(slot - 1) * (ROW_H + 2) + 1)
        f.drop:Show()
    end
    function f.Drop(from, slot)
        if not (f.onMove and from and slot) then return end
        local to = slot > from and slot - 1 or slot
        if to ~= from then f.onMove(from, to); f.Rebuild() end
    end
    f.empty = UI.Text(f, 11, "muted")
    f.empty:SetPoint("TOPLEFT", 16, -6)
    function f.Rebuild()
        local data = fill()
        for i, d in ipairs(data) do
            local r = f.rows[i]
            if not r then
                r = CreateFrame("Frame", nil, f)
                r:SetHeight(ROW_H)
                r.bg = UI.Fill(r, "rowAlt", "BACKGROUND")
                r.bg:SetAllPoints()
                r.icon = r:CreateTexture(nil, "ARTWORK")
                r.icon:SetSize(20, 20)
                r.icon:SetPoint("LEFT", 14, 0)
                r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                r.text = UI.Text(r, 12, "text")
                r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
                r.text:SetWordWrap(false)
                r.sub = UI.Text(r, 10, "muted")
                r.sub:SetPoint("LEFT", r.text, "RIGHT", 8, 0)
                r.sub:SetWordWrap(false)
                r.toggle = UI.Toggle(r, function() return r.data and r.data.get and r.data.get() end,
                    function(v) if r.data and r.data.set then r.data.set(v) end end)
                r.remove = UI.IconButton(r, "x", 18, function() if r.data and r.data.remove then r.data.remove(); f.Rebuild() end end, true)
                r.remove:SetPoint("RIGHT", -14, 0)
                r:EnableMouse(true)
                r:SetScript("OnEnter", function(self)
                    if self.data and self.data.tip then UI.Tooltip(self, self.data.title or "", self.data.tip()) end
                end)
                r:SetScript("OnLeave", function() GameTooltip:Hide() end)
                if f.onMove then
                    r.grip = UI.Icon(r, "move", 10, "muted", "OVERLAY")
                    r.grip:SetPoint("LEFT", 2, 0)
                    r:RegisterForDrag("LeftButton")
                    r:SetScript("OnDragStart", function(self)
                        GameTooltip:Hide()
                        f.dragFrom, f.dropAt = self.index, nil
                        self:SetAlpha(0.5)
                        ns.OnUpdate(f, "Page.lua:78", track)
                    end)
                    r:SetScript("OnDragStop", function(self)
                        self:SetAlpha(1)
                        ns.OnUpdate(f, "Page.lua:82", nil)
                        f.drop:Hide()
                        local from, slot = f.dragFrom, f.dropAt
                        f.dragFrom, f.dropAt = nil, nil
                        f.Drop(from, slot)
                    end)
                end
                f.rows[i] = r
            end
            r.data = d
            r.index = i
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + 2))
            r:SetPoint("TOPRIGHT", 0, -(i - 1) * (ROW_H + 2))
            r.bg:SetShown(i % 2 == 0)
            r.icon:SetTexture(d.icon or 134400)
            r.text:SetText(d.title or "")
            r.sub:SetText(d.sub or "")
            -- a right column (e.g. the ids), left of the switch / cross
            if not r.right then
                r.right = UI.Text(r, 11, "textDim", "RIGHT")
                r.right:SetWordWrap(false)
            end
            r.right:ClearAllPoints()
            r.right:SetPoint("RIGHT", (d.get and r.toggle) or (d.remove and r.remove) or r, "LEFT", (d.get or d.remove) and -12 or -14, 0)
            r.right:SetText(d.right or "")
            r.right:SetShown(d.right ~= nil)
            r.toggle:ClearAllPoints()
            r.toggle:SetPoint("RIGHT", d.remove and r.remove or r, d.remove and "LEFT" or "RIGHT", d.remove and -10 or -14, 0)
            r.toggle:SetShown(d.get ~= nil)
            if r.toggle.Refresh then r.toggle:Refresh() end
            r.remove:SetShown(d.remove ~= nil)
            if d.remove then r.remove.tip = { d.removeTip or L.QOL_REMOVE } end
            r:Show()
        end
        for i = #data + 1, #f.rows do f.rows[i]:Hide(); f.rows[i].data = nil end
        f.empty:SetText(#data == 0 and (f.emptyText or "") or "")
        local h = math.max(1, #data) * (ROW_H + 2) + 6
        if f:GetHeight() ~= h then
            f:SetHeight(h)
            if form.built then form:Layout() end
        end
    end
    return f
end

---------------------------------------------------------------------------
-- Live previews at the top of the tabs: the element as it looks with the
-- current settings, animated with sample content
---------------------------------------------------------------------------
local textMore
local function livePreview(form, paint)
    local f = CreateFrame("Frame")
    f.bg = UI.Fill(f, "input", "BACKGROUND")
    f.bg:SetAllPoints()
    f.stage = CreateFrame("Frame", nil, f)
    f.stage:SetPoint("CENTER", 0, -6)
    f.stage:SetSize(10, 10)
    f:EnableMouse(false)
    function f.Paint()
        local w, h = paint(f.stage, GetTime())
        w, h = w or 10, h or 10
        f.stage:SetSize(math.max(1, w), math.max(1, h))
        local room = (f:GetWidth() or 0) - 24
        local scale = (room > 0 and w > room) and room / w or 1
        f.stage:SetScale(scale)
        local want = math.floor(h * scale + 40)
        if math.abs((f:GetHeight() or 0) - want) > 1 then
            f:SetHeight(want)
        end
    end
    local acc = 0
    ns.OnUpdate(f, "Page.lua:145", function(_, elapsed)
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

local function font(fs, size) Theme.SetFont(fs, Theme.Font(true), size, "OUTLINE") end

-- the preview stays at the top of the tab (above the scrolling settings): every
-- change can be watched while it is made
local function sticky(form, live)
    local pane = form.scroll:GetParent()
    live:SetParent(pane)
    live:ClearAllPoints()
    live:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    live:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -8, 0)
    live.title = UI.Text(live, 10, "muted", nil, nil, true)
    live.title:SetPoint("TOPLEFT", 10, -7)
    live.title:SetText(ns.Upper(L.QOL_LIVE))
    form.scroll:ClearAllPoints()
    form.scroll:SetPoint("TOPLEFT", live, "BOTTOMLEFT", 0, -8)
    form.scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -8, 0)
end

-- "⋮" of a text: where it sits, its size and a fine offset
textMore = Q.TextOptions

-- the warning text
local function paintRF(stage)
    local s = RF.Settings()
    if not stage.text then stage.text = stage:CreateFontString(nil, "OVERLAY"); stage.text:SetPoint("CENTER") end
    local c = s.color or { 1, 0.6, 0.1 }
    font(stage.text, s.size or 22)
    stage.text:SetTextColor(c[1] or 1, c[2] or 0.6, c[3] or 0.1)
    stage.text:SetText(L.QOL_RF_LINE:format(UnitName and UnitName("player") or "Paladin"))
    return math.max(100, (stage.text:GetStringWidth() or 200) + 10), (s.size or 22) + 6
end

-- the debuff icons: some on (one running out), some missing
local function paintDebuffs(stage, now)
    local s = DB.Settings()
    stage.cells = stage.cells or {}
    local per = math.max(1, s.perLine)
    local lineH = s.size
    local shown, idx = 0, 0
    for _, g in ipairs(DB.List()) do
        if DB.IsOn(g) then
            idx = idx + 1
            -- the samples restart every 30 s
            local st = DB.SampleState(idx)
            local left = st and st.exp and (st.exp - GetTime())
            if left then left = (left - now) % (st.dur or 30) end
            if st or s.showMissing then
                shown = shown + 1
                local c = stage.cells[shown]
                if not c then
                    c = CreateFrame("Frame", nil, stage)
                    c.border = c:CreateTexture(nil, "BACKGROUND")
                    c.border:SetAllPoints()
                    c.border:SetColorTexture(0, 0, 0, 1)
                    c.tex = c:CreateTexture(nil, "ARTWORK")
                    c.tex:SetPoint("TOPLEFT", 1, -1)
                    c.tex:SetPoint("BOTTOMRIGHT", -1, 1)
                    c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    c.glow = CreateFrame("Frame", nil, c, "BackdropTemplate")
                    c.glow:SetAllPoints()
                    c.glow:SetFrameLevel(c:GetFrameLevel() + 3)
                    c.glow:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = 2 })
                    c.glow:SetBackdropBorderColor(1, 0.8, 0.2, 1)
                    c.time = c:CreateFontString(nil, "OVERLAY")
                    c.time:SetPoint("CENTER")
                    c.count = c:CreateFontString(nil, "OVERLAY")
                    stage.cells[shown] = c
                end
                local col, row = (shown - 1) % per, math.floor((shown - 1) / per)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", stage, "TOPLEFT", col * (s.size + s.gap), -row * (lineH + s.gap))
                c:SetSize(s.size, s.size)
                c.tex:SetTexture(g.icon)
                c.tex:SetDesaturated(st == nil)
                c:SetAlpha(st and 1 or s.missingAlpha)
                DB.PlaceTexts(c.time, c.count, c)
                local low = left and s.warn > 0 and left <= s.warn
                if st and s.showTime and left then
                    c.time:SetText(left >= 60 and ("%dm"):format(math.floor(left / 60 + 0.5))
                        or left >= 10 and ("%d"):format(math.floor(left + 0.5)) or ("%.1f"):format(left))
                    if low then c.time:SetTextColor(1, 0.3, 0.2) else c.time:SetTextColor(1, 1, 1) end
                else
                    c.time:SetText("")
                end
                c.count:SetText(st and st.count and st.count > 1 and st.count or "")
                c.glow:SetShown(low and s.glow or false)
                if low and s.glow then c.glow:SetAlpha(0.35 + 0.65 * math.abs(math.sin(now * 3.5))) end
                c:Show()
            end
        end
    end
    for i = shown + 1, #stage.cells do stage.cells[i]:Hide() end
    local n = math.max(1, shown)
    local cols = math.min(per, n)
    local rows = math.ceil(n / per)
    return cols * s.size + (cols - 1) * s.gap, rows * lineH + (rows - 1) * s.gap
end

-- the lava bar: runs through again and again, "JUMP!" at the mark
local function paintLava(stage, now)
    local s = Lava.Settings()
    if not stage.bar then
        stage.bg = stage:CreateTexture(nil, "BACKGROUND")
        stage.bar = CreateFrame("StatusBar", nil, stage)
        stage.bar:SetStatusBarTexture(Theme.WHITE)
        stage.mark = stage.bar:CreateTexture(nil, "OVERLAY", nil, 7)
        stage.text = stage.bar:CreateFontString(nil, "OVERLAY")
        stage.time = stage.bar:CreateFontString(nil, "OVERLAY")
        stage.jump = stage:CreateFontString(nil, "OVERLAY")
        stage.arrow = UI.Icon(stage, "circle-arrow-up", 26, "good", "OVERLAY")
        stage.arrow:SetPoint("RIGHT", stage.jump, "LEFT", -6, 0)
    end
    local interval = math.max(0.5, s.interval)
    local jumpH = s.jumpAnim and (s.jumpSize or 26) + 14 or 0
    stage.bg:ClearAllPoints()
    stage.bg:SetPoint("BOTTOMLEFT")
    stage.bg:SetSize(s.width, s.height)
    stage.bg:SetColorTexture(0, 0, 0, 0.6)
    stage.bar:ClearAllPoints()
    stage.bar:SetPoint("BOTTOMLEFT", 1, 1)
    stage.bar:SetSize(s.width - 2, s.height - 2)
    stage.bar:SetStatusBarColor(s.color[1], s.color[2], s.color[3], 1)
    stage.bar:SetMinMaxValues(0, interval)
    local left = interval - (now % interval)
    stage.bar:SetValue(left)
    local mc = s.markColor
    stage.mark:SetColorTexture(mc[1], mc[2], mc[3], 1)
    stage.mark:SetSize(3, s.height - 2)
    stage.mark:ClearAllPoints()
    stage.mark:SetPoint("LEFT", stage.bar, "LEFT", (s.width - 2) * math.min(1, s.mark / interval) - 1, 0)
    Lava.PlaceTexts(stage.text, stage.time, stage.bar)
    stage.text:SetText(L.QOL_LAVA_TEXT)
    stage.text:SetShown(s.label)
    stage.time:SetText(("%.1f"):format(left))
    stage.time:SetShown(s.showTime)
    local jumping = s.jumpAnim and left <= s.mark
    local jc = s.jumpColor or { 0.3, 1, 0.3 }
    font(stage.jump, s.jumpSize or 26)
    stage.jump:SetTextColor(jc[1], jc[2], jc[3])
    stage.jump:SetText(L.QOL_LAVA_JUMP_TEXT)
    stage.arrow:SetSize(s.jumpSize or 26, s.jumpSize or 26)
    stage.arrow:SetVertexColor(jc[1], jc[2], jc[3])
    local bounce = jumping and math.abs(math.sin(now * math.pi / 0.32)) * 8 or 0
    stage.jump:ClearAllPoints()
    stage.jump:SetPoint("BOTTOM", stage, "BOTTOMLEFT", s.width / 2 + 10, s.height + 6 + bounce)
    stage.jump:SetShown(jumping or false)
    stage.arrow:SetShown(jumping or false)
    return s.width, s.height + jumpH
end

-- healer lines with sample healers
local function paintMana(stage)
    local s = Mana.Settings()
    stage.rows = stage.rows or {}
    for i, sample in ipairs(Mana.SAMPLES) do
        local r = stage.rows[i]
        if not r then r = Mana.NewRow(stage); stage.rows[i] = r end
        Mana.PaintSample(r, sample)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -(i - 1) * (s.rowH + s.gap))
        r:SetWidth(s.width)
        r:Show()
    end
    return s.width, Mana.Height(#Mana.SAMPLES)
end

UI.AddPage("qol", L.PAGE_QOL, 55, function(content, page)
    page.head = L.HEAD_QOL
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -38)
    holder:SetPoint("BOTTOMRIGHT")
    local tabs, lists = {}, {}
    local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end
    local secs = function(v) return ("%d s"):format(math.floor(v + 0.5)) end
    local secs1 = function(v) return ("%.1f s"):format(v) end
    local function buttons(key)
        return { { L.QOL_PREVIEW, function() Q.TogglePreview(key) end, width = 130, icon = "eye", tip = L.QOL_PREVIEW_TIP },
            { L.QOL_PLACE, function() ns.Window.ToggleMovers() end, width = 160, icon = "move", tip = L.QOL_PLACE_TIP } }
    end
    -- (two functions each: a call returning both would be cut to one in the middle of an argument list)
    local function def(settings, key) return function() return Q.DefaultOf(settings(), key) end end
    local function get(settings, key) return UI.WithDefault(function() return settings()[key] end, def(settings, key)) end
    local function set(settings, key, after) return function(v) settings()[key] = v; if after then after() end end end
    local function cget(settings, key) return UI.WithDefault(function() local c = settings()[key]; return c[1], c[2], c[3] end, def(settings, key)) end
    local function cset(settings, key, after) return function(r, g, b) settings()[key] = { r, g, b }; if after then after() end end end

    -- Righteous Fury
    tabs.rf = UI.SettingsPane(holder, function(form)
        local rfUpdate = function() RF.Update() end
        local live = livePreview(form, paintRF)
        sticky(form, live)
        local basics = form:Section(L.QOL_RF)
        basics:Note(L.QOL_RF_NOTE, { height = 30 })
        basics:Toggle(L.QOL_ON, get(RF.Settings, "enabled"), set(RF.Settings, "enabled", rfUpdate))
        basics:Segment(L.QOL_RF_WHO, { { value = "tanks", text = L.QOL_RF_TANKS }, { value = "all", text = L.QOL_RF_ALL },
            { value = "names", text = L.QOL_RF_NAMES } }, get(RF.Settings, "who"), set(RF.Settings, "who", rfUpdate))
        basics:Edit(L.QOL_RF_NAMES_EDIT, get(RF.Settings, "names"), set(RF.Settings, "names", rfUpdate), { placeholder = L.QOL_RF_NAMES_PH, tip = L.QOL_RF_NAMES_TIP })
        basics:Toggle(L.QOL_ONLY_COMBAT, get(RF.Settings, "onlyCombat"), set(RF.Settings, "onlyCombat", rfUpdate))
        basics:Slider(L.QOL_RF_DELAY, 0, 10, 1, get(RF.Settings, "delay"), set(RF.Settings, "delay", rfUpdate), { fmt = secs, tip = L.QOL_RF_DELAY_TIP })
        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_TEXT_SIZE, 12, 40, 1, get(RF.Settings, "size"), set(RF.Settings, "size", rfUpdate),
            { more = textMore(RF.Settings, "", nil, rfUpdate, true, { noColor = true }), moreTitle = L.QOL_TEXT_SIZE })
        look:Color(L.QOL_COLOR, cget(RF.Settings, "color"), cset(RF.Settings, "color", rfUpdate))
        look:Dropdown(L.QOL_SOUND, Q.SoundItems, get(RF.Settings, "sound"), set(RF.Settings, "sound"))
        look:Toggle(L.QOL_RF_SPEAK_OPT, get(RF.Settings, "speak"), set(RF.Settings, "speak"), { tip = L.QOL_RF_SPEAK_TIP })
        look:Buttons(buttons("rf"))
    end)

    -- debuffs on the target
    tabs.debuffs = UI.SettingsPane(holder, function(form)
        local dbUpdate = function() DB.Update() end
        local live = livePreview(form, paintDebuffs)
        sticky(form, live)
        local basics = form:Section(L.QOL_DB)
        basics:Note(L.QOL_DB_NOTE, { height = 30 })
        basics:Toggle(L.QOL_ON, get(DB.Settings, "enabled"), set(DB.Settings, "enabled", dbUpdate))
        basics:Toggle(L.QOL_DB_HOSTILE, get(DB.Settings, "onlyHostile"), set(DB.Settings, "onlyHostile", dbUpdate))
        basics:Toggle(L.QOL_DB_GROUP_ONLY, get(DB.Settings, "groupOnly"), set(DB.Settings, "groupOnly", dbUpdate), { tip = L.QOL_DB_GROUP_ONLY_TIP })
        basics:Toggle(L.QOL_ONLY_COMBAT, get(DB.Settings, "onlyCombat"), set(DB.Settings, "onlyCombat", dbUpdate))
        basics:Toggle(L.QOL_DB_MISSING, get(DB.Settings, "showMissing"), set(DB.Settings, "showMissing", dbUpdate), { tip = L.QOL_DB_MISSING_TIP,
            more = function(pop)
                pop:Slider(L.QOL_DB_MISSING_ALPHA, 0.1, 1, 0.05, get(DB.Settings, "missingAlpha"), set(DB.Settings, "missingAlpha", dbUpdate), pct)
            end, moreTitle = L.QOL_DB_MISSING })
        basics:Slider(L.QOL_DB_WARN, 0, 15, 1, get(DB.Settings, "warn"), set(DB.Settings, "warn", dbUpdate), { fmt = secs, tip = L.QOL_DB_WARN_TIP })

        local pos = form:Section(L.QOL_DB_POSITION)
        pos:Toggle(L.QOL_DB_ATTACH, get(DB.Settings, "attach"), set(DB.Settings, "attach", dbUpdate), { tip = L.QOL_DB_ATTACH_TIP })
        local attached = function() return DB.Settings().attach end
        pos:Segment(L.QOL_DB_SIDE, { { value = "below", text = L.QOL_DB_BELOW }, { value = "above", text = L.QOL_DB_ABOVE },
            { value = "right", text = L.QOL_DB_RIGHT }, { value = "left", text = L.QOL_DB_LEFT } },
            get(DB.Settings, "side"), set(DB.Settings, "side", dbUpdate), { show = attached })
        pos:Slider(L.QOL_DB_OFFSET_X, -100, 100, 1, get(DB.Settings, "offX"), set(DB.Settings, "offX", dbUpdate), { show = attached })
        pos:Slider(L.QOL_DB_OFFSET_Y, -100, 100, 1, get(DB.Settings, "offY"), set(DB.Settings, "offY", dbUpdate), { show = attached })
        pos:Edit(L.QOL_DB_FRAME, get(DB.Settings, "frameName"), set(DB.Settings, "frameName", function() DB.FindTargetFrame(true); DB.Update() end),
            { placeholder = L.QOL_DB_FRAME_PH, tip = L.QOL_DB_FRAME_TIP, show = attached })
        pos:Info(L.QOL_DB_FOUND, function()
            local f = DB.TargetFrame()
            return f and (f.GetName and f:GetName() or "?") or Theme.HexColor("warn", L.QOL_DB_NOT_FOUND)
        end, { show = attached })
        pos:Buttons(buttons("debuffs"))

        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_ICON_SIZE, 16, 64, 1, get(DB.Settings, "size"), set(DB.Settings, "size", dbUpdate))
        look:Slider(L.QOL_GAP, 0, 12, 1, get(DB.Settings, "gap"), set(DB.Settings, "gap", dbUpdate))
        look:Slider(L.QOL_PER_LINE, 1, 12, 1, get(DB.Settings, "perLine"), set(DB.Settings, "perLine", dbUpdate))
        look:Toggle(L.QOL_DB_TIME, get(DB.Settings, "showTime"), set(DB.Settings, "showTime", dbUpdate),
            { more = textMore(DB.Settings, "time", Q.POS_ICON, dbUpdate), moreTitle = L.QOL_DB_TIME })
        look:Toggle(L.QOL_DB_COUNT, function() return DB.Settings().showCount ~= false end, set(DB.Settings, "showCount", dbUpdate),
            { more = textMore(DB.Settings, "count", Q.POS_ICON, dbUpdate), moreTitle = L.QOL_DB_COUNT })
        look:Toggle(L.QOL_DB_GLOW, get(DB.Settings, "glow"), set(DB.Settings, "glow", dbUpdate))

        local dbl = form:Section(L.QOL_DB_LIST)
        local into = nil
        local debuffList = listFrame(form, function()
            local out = {}
            for _, g in ipairs(DB.List()) do
                local n = #(g.ids or {}) + #(g.names or {})
                local d = { icon = g.icon, title = DB.Name(g), sub = L.QOL_DB_SPELLS:format(n),
                    get = function() return DB.IsOn(g) end, set = function(v) DB.SetOn(g, v) end,
                    tip = function()
                        local lines = {}
                        for _, id in ipairs(g.ids or {}) do
                            lines[#lines + 1] = ("%s |cff888888(%d)|r"):format(Q.SpellName(id) or "?", id)
                        end
                        for _, x in ipairs(g.names or {}) do lines[#lines + 1] = x end
                        lines[#lines + 1] = " "
                        lines[#lines + 1] = "|cff888888" .. L.QOL_DB_ORDER_TIP .. "|r"
                        return lines
                    end }
                if g.custom then
                    d.remove = function() DB.Remove(g.key) end
                    d.removeTip = L.QOL_DB_REMOVE
                elseif DB.HasAdditions(g) then
                    d.remove = function() DB.Remove(g.key) end
                    d.removeTip = L.QOL_DB_REMOVE_ADDED
                end
                out[#out + 1] = d
            end
            return out
        end, function(from, to) DB.Move(from, to) end)
        lists.debuffs = debuffList
        dbl:Custom(debuffList, 100)
        dbl:Dropdown(L.QOL_DB_INTO, function()
            local items = { { value = "", text = L.QOL_DB_OWN_ICON } }
            for _, g in ipairs(DB.List()) do items[#items + 1] = { value = g.key, text = DB.Name(g) } end
            return items
        end, function() return into or "" end, function(v) into = (v ~= "" and v) or nil end, { tip = L.QOL_DB_INTO_TIP })
        lists.dbAdd = dbl:Edit(L.QOL_DB_ADD, function() return "" end, function(text)
            if text == "" then return end
            local r, err = DB.Add(text, into)
            if r then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "exists" and L.QOL_DB_EXISTS or L.QOL_DB_UNKNOWN) end
            debuffList.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_DB_ADD_PH, tip = L.QOL_DB_ADD_TIP })
        debuffList.Rebuild()
        form.built = true
    end)

    -- lava jump
    tabs.lava = UI.SettingsPane(holder, function(form)
        local lavaUpdate = function() Lava.Refresh() end
        local live = livePreview(form, paintLava)
        sticky(form, live)
        local basics = form:Section(L.QOL_LAVA)
        basics:Note(L.QOL_LAVA_NOTE, { height = 30 })
        basics:Toggle(L.QOL_ON, get(Lava.Settings, "enabled"), set(Lava.Settings, "enabled"))
        basics:Slider(L.QOL_LAVA_INTERVAL, 1, 4, 0.1, get(Lava.Settings, "interval"), set(Lava.Settings, "interval", lavaUpdate), { fmt = secs1, tip = L.QOL_LAVA_INTERVAL_TIP })
        basics:Slider(L.QOL_LAVA_MARK, 0.1, 2, 0.05, get(Lava.Settings, "mark"), set(Lava.Settings, "mark", lavaUpdate),
            { fmt = function(v) return ("%.2f s"):format(v) end, tip = L.QOL_LAVA_MARK_TIP })
        basics:Toggle(L.QOL_LAVA_LOOP, get(Lava.Settings, "loop"), set(Lava.Settings, "loop"), { tip = L.QOL_LAVA_LOOP_TIP })
        basics:Edit(L.QOL_LAVA_IGNORE, function() return table.concat(Lava.Settings().ignore or {}, ", ") end, function(text)
            local ids = {}
            for n in tostring(text):gmatch("%d+") do ids[#ids + 1] = tonumber(n) end
            Lava.Settings().ignore = ids
        end, { placeholder = "23379", tip = L.QOL_LAVA_IGNORE_TIP })
        local jump = form:Section(L.QOL_LAVA_JUMP)
        jump:Toggle(L.QOL_LAVA_JUMP_ANIM, get(Lava.Settings, "jumpAnim"), set(Lava.Settings, "jumpAnim"), { tip = L.QOL_LAVA_JUMP_ANIM_TIP,
            more = function(pop)
                pop:Slider(L.QOL_TEXT_SIZE, 12, 48, 1, get(Lava.Settings, "jumpSize"), set(Lava.Settings, "jumpSize", lavaUpdate))
                pop:Color(L.QOL_COLOR, cget(Lava.Settings, "jumpColor"), cset(Lava.Settings, "jumpColor", lavaUpdate))
                pop:Dropdown(L.TEXT_OUTLINE, Q.OutlineItems, function() return Lava.Settings().jumpOutline or "OUTLINE" end,
                    set(Lava.Settings, "jumpOutline", lavaUpdate))
            end, moreTitle = L.QOL_LAVA_JUMP_ANIM })
        jump:Dropdown(L.QOL_SOUND, Q.SoundItems, get(Lava.Settings, "jumpSound"), set(Lava.Settings, "jumpSound"))
        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_WIDTH, 100, 500, 5, get(Lava.Settings, "width"), set(Lava.Settings, "width", lavaUpdate))
        look:Slider(L.QOL_HEIGHT, 10, 50, 1, get(Lava.Settings, "height"), set(Lava.Settings, "height", lavaUpdate))
        look:Color(L.QOL_COLOR, cget(Lava.Settings, "color"), cset(Lava.Settings, "color", lavaUpdate))
        look:Color(L.QOL_LAVA_MARK_COLOR, cget(Lava.Settings, "markColor"), cset(Lava.Settings, "markColor", lavaUpdate))
        look:Toggle(L.QOL_LAVA_LABEL, get(Lava.Settings, "label"), set(Lava.Settings, "label", lavaUpdate),
            { more = textMore(Lava.Settings, "label", Q.POS_BAR, lavaUpdate), moreTitle = L.QOL_LAVA_LABEL })
        look:Toggle(L.QOL_DB_TIME, get(Lava.Settings, "showTime"), set(Lava.Settings, "showTime", lavaUpdate),
            { more = textMore(Lava.Settings, "time", Q.POS_BAR, lavaUpdate), moreTitle = L.QOL_DB_TIME })
        look:Buttons(buttons("lava"))
    end)

    -- healer mana
    tabs.mana = UI.SettingsPane(holder, function(form)
        local up = function() Mana.Refresh() end
        sticky(form, livePreview(form, paintMana))
        local basics = form:Section(L.QOL_MANA)
        basics:Note(L.QOL_MANA_NOTE, { height = 30 })
        basics:Toggle(L.QOL_ON, get(Mana.Settings, "enabled"), set(Mana.Settings, "enabled", up))
        basics:Segment(L.QOL_MANA_WHO, { { value = "role", text = L.QOL_MANA_ROLE }, { value = "classes", text = L.QOL_MANA_CLASSES },
            { value = "names", text = L.QOL_RF_NAMES } }, get(Mana.Settings, "who"), set(Mana.Settings, "who", up), { tip = L.QOL_MANA_WHO_TIP })
        basics:Edit(L.QOL_RF_NAMES_EDIT, get(Mana.Settings, "names"), set(Mana.Settings, "names", up),
            { placeholder = L.QOL_RF_NAMES_PH, show = function() return Mana.Settings().who == "names" end })
        basics:Toggle(L.QOL_ONLY_COMBAT, get(Mana.Settings, "onlyCombat"), set(Mana.Settings, "onlyCombat", up))
        basics:Toggle(L.QOL_MANA_DRINK, get(Mana.Settings, "drink"), set(Mana.Settings, "drink", up), { tip = L.QOL_MANA_DRINK_TIP,
            more = function(pop)
                pop:Dropdown(L.QOL_MANA_BORDER, { { value = "moving", text = L.QOL_MANA_BORDER_MOVING },
                    { value = "pulse", text = L.QOL_MANA_BORDER_PULSE }, { value = "none", text = L.QOL_MANA_BORDER_NONE } },
                    get(Mana.Settings, "drinkStyle"), set(Mana.Settings, "drinkStyle", up))
                pop:Color(L.QOL_COLOR, cget(Mana.Settings, "drinkColor"), cset(Mana.Settings, "drinkColor", up))
                pop:Slider(L.QOL_MANA_SPEED, 0.05, 1, 0.05, get(Mana.Settings, "drinkSpeed"), set(Mana.Settings, "drinkSpeed", up),
                    function(v) return ("%.2f/s"):format(v) end)
                pop:Slider(L.QOL_MANA_LINES, 1, 16, 1, get(Mana.Settings, "drinkLines"), set(Mana.Settings, "drinkLines", up))
                pop:Slider(L.QOL_MANA_THICK, 1, 4, 1, get(Mana.Settings, "drinkThick"), set(Mana.Settings, "drinkThick", up))
            end, moreTitle = L.QOL_MANA_DRINK })
        basics:Toggle(L.QOL_MANA_RANGE, get(Mana.Settings, "rangeFade"), set(Mana.Settings, "rangeFade", up), {
            more = function(pop)
                pop:Slider(L.QOL_MANA_FADE, 0.1, 1, 0.05, get(Mana.Settings, "fadeAlpha"), set(Mana.Settings, "fadeAlpha", up), pct)
            end, moreTitle = L.QOL_MANA_RANGE })
        basics:Toggle(L.QOL_MANA_CLICK, get(Mana.Settings, "clickPost"), set(Mana.Settings, "clickPost", up), { tip = L.QOL_MANA_CLICK_TIP })
        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_WIDTH, 120, 400, 5, get(Mana.Settings, "width"), set(Mana.Settings, "width", up))
        look:Slider(L.QOL_MANA_ROW_H, 14, 40, 1, get(Mana.Settings, "rowH"), set(Mana.Settings, "rowH", up))
        look:Slider(L.QOL_GAP, 0, 10, 1, get(Mana.Settings, "gap"), set(Mana.Settings, "gap", up))
        look:Segment(L.QOL_MANA_GROW, { { value = "DOWN", text = L.QOL_MANA_DOWN }, { value = "UP", text = L.QOL_MANA_UP } },
            get(Mana.Settings, "grow"), set(Mana.Settings, "grow", up), { width = 180 })
        look:Color(L.QOL_COLOR, cget(Mana.Settings, "barColor"), cset(Mana.Settings, "barColor", up))
        look:Slider(L.QOL_MANA_BAR_ALPHA, 0, 1, 0.05, get(Mana.Settings, "barAlpha"), set(Mana.Settings, "barAlpha", up), { fmt = pct })
        look:Slider(L.QOL_MANA_BG_ALPHA, 0, 1, 0.05, get(Mana.Settings, "bgAlpha"), set(Mana.Settings, "bgAlpha", up), { fmt = pct })
        look:Toggle(L.QOL_MANA_ICON, get(Mana.Settings, "classIcon"), set(Mana.Settings, "classIcon", up))
        look:Toggle(L.QOL_MANA_NAME, get(Mana.Settings, "showName"), set(Mana.Settings, "showName", up),
            { more = textMore(Mana.Settings, "name", Q.POS_BAR, up, nil, { class = true }), moreTitle = L.QOL_MANA_NAME })
        look:Toggle(L.QOL_MANA_PCT, get(Mana.Settings, "showPct"), set(Mana.Settings, "showPct", up),
            { more = textMore(Mana.Settings, "pct", Q.POS_BAR, up), moreTitle = L.QOL_MANA_PCT })
        look:Buttons(buttons("mana"))
    end)

    -- auto need
    tabs.need = UI.SettingsPane(holder, function(form)
        local basics = form:Section(L.QOL_NEED)
        basics:Note(L.QOL_NEED_NOTE, { height = 30 })
        basics:Toggle(L.QOL_ON, get(Need.Settings, "enabled"), set(Need.Settings, "enabled"))
        basics:Toggle(L.QOL_NEED_CONFIRM, get(Need.Settings, "confirm"), set(Need.Settings, "confirm"), { tip = L.QOL_NEED_CONFIRM_TIP })
        basics:Toggle(L.QOL_NEED_ANNOUNCE, get(Need.Settings, "announce"), set(Need.Settings, "announce"))
        local items = form:Section(L.QOL_NEED_LIST)
        local needList = listFrame(form, function()
            local out = {}
            for i, it in ipairs(Need.Settings().items) do
                out[#out + 1] = { icon = it.id and Items.Icon(it.id) or 134400, title = Need.Label(it),
                    sub = it.id and ("#" .. it.id) or L.QOL_NEED_BY_NAME,
                    remove = function() Need.Remove(i) end }
            end
            return out
        end)
        needList.emptyText = L.QOL_NEED_EMPTY
        lists.need = needList
        items:Custom(needList, 40)
        lists.needAdd = items:Edit(L.QOL_NEED_ADD, function() return "" end, function(text)
            if text == "" then return end
            local r, err = Need.Add(text)
            if r then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "exists" and L.QOL_NEED_EXISTS or L.QOL_NEED_UNKNOWN) end
            needList.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_NEED_ADD_PH, tip = L.QOL_NEED_ADD_TIP })
        needList.Rebuild()
        form.built = true
    end)

    -- item manager: the rows come from IM.OPTIONS (one entry = one row)
    local fmts = { pct = pct, secs = secs }
    local function optionRows(sec, section, settings, after)
        for _, o in ipairs(IM.OPTIONS) do
            if o.section == section then
                local label = L[o.label] or o.label
                local opts = { tip = o.tip and L[o.tip] or nil, fmt = o.fmt and fmts[o.fmt] or nil,
                    show = o.show and function() return o.show(settings()) and true or false end or nil }
                if o.text then opts.more = textMore(settings, o.text, Q.POS_ICON, after); opts.moreTitle = label end
                if o.kind == "toggle" then
                    sec:Toggle(label, get(settings, o.key), set(settings, o.key, after), opts)
                elseif o.kind == "slider" then
                    sec:Slider(label, o.min, o.max, o.step, get(settings, o.key), set(settings, o.key, after), opts)
                elseif o.kind == "segment" or o.kind == "dropdown" then
                    local items = {}
                    for _, it in ipairs(o.items or {}) do items[#items + 1] = { value = it[1], text = L[it[2]] or it[2] } end
                    if o.kind == "segment" then sec:Segment(label, items, get(settings, o.key), set(settings, o.key, after), opts)
                    else sec:Dropdown(label, items, get(settings, o.key), set(settings, o.key, after), opts) end
                end
            end
        end
    end
    local itEdit   -- profile shown in the slot list: nil = the one this character uses
    local function itKey() return itEdit or IM.ProfileKey() end
    tabs.items = UI.SettingsPane(holder, function(form)
        local up = function() IM.Update() end
        sticky(form, livePreview(form, function(stage, now) return IM.PaintPreview(stage, now, itKey()) end))
        local basics = form:Section(L.QOL_IT)
        basics:Note(L.QOL_IT_NOTE, { height = 56 })
        basics:Toggle(L.QOL_ON, get(IM.Settings, "enabled"), set(IM.Settings, "enabled", up))
        optionRows(basics, "basics", IM.Settings, up)
        basics:Buttons(buttons("items"))

        -- slots of a profile
        local slots = form:Section(L.QOL_IT_SLOTS)
        local slotList
        slots:Dropdown(L.QOL_IT_PROFILE, function()
            return { { value = "char", text = L.QOL_IT_PROFILE_CHAR:format(IM.CharKey()) }, { value = "DEFAULT", text = L.QOL_IT_PROFILE_DEFAULT } }
        end, function() return itKey() == "DEFAULT" and "DEFAULT" or "char" end, function(v)
            if v == "char" then itEdit = IM.CreateCharProfile() else itEdit = "DEFAULT" end
            if slotList then slotList.Rebuild() end
        end, { tip = L.QOL_IT_PROFILE_TIP })
        slots:Info(L.QOL_IT_PROFILE_USED, function()
            return IM.HasCharProfile() and L.QOL_IT_PROFILE_CHAR:format(IM.CharKey()) or L.QOL_IT_PROFILE_DEFAULT
        end)
        slotList = listFrame(form, function()
            local out = {}
            for _, d in ipairs(IM.SLOTS) do
                out[#out + 1] = { icon = IM.SlotIcon(d.id), title = IM.SlotName(d.id), sub = IM.EquippedName(d.id) or L.QOL_IT_EMPTY_SLOT,
                    get = function() return IM.IsTicked(IM.Profile(itKey()), d.id) end,
                    set = function(v) IM.SetTicked(IM.Profile(itKey()), d.id, v) end }
            end
            return out
        end)
        lists.itSlots = slotList
        slots:Custom(slotList, 200)
        slots:Buttons({ { L.QOL_IT_PROFILE_DELETE, function()
            IM.DeleteCharProfile(); itEdit = nil; slotList.Rebuild(); form:Refresh()
        end, width = 220, icon = "x", tip = L.QOL_IT_PROFILE_DELETE_TIP } }, { show = function() return IM.HasCharProfile() end })

        local look = form:Section(L.QOL_LOOK)
        optionRows(look, "look", IM.Settings, up)
        local menu = form:Section(L.QOL_IT_MENU)
        optionRows(menu, "menu", IM.Settings, up)

        local queue = form:Section(L.QOL_IT_QUEUE)
        queue:Note(L.QOL_IT_QUEUE_NOTE, { height = 30 })
        queue:Info(L.QOL_IT_QUEUE_NOW, function()
            local parts = {}
            for k, e in pairs(IM.Queue()) do
                if type(e) == "table" then parts[#parts + 1] = IM.SlotName(tonumber(k)) .. ": " .. tostring(e.link or e.id) end
            end
            table.sort(parts)
            return #parts > 0 and table.concat(parts, ", ") or L.QOL_IT_QUEUE_EMPTY
        end)
        queue:Buttons({ { L.QOL_IT_QUEUE_CLEAR, function() IM.CancelAll(); form:Refresh() end, width = 140, icon = "x" } })

        local alerts = form:Section(L.QOL_IT_ALERTS)
        optionRows(alerts, "alerts", IM.Settings, function() IM.PaintAlerts(); IM.UpdateRide() end)
        alerts:Edit(L.QOL_IT_RIDE_TEXT, function() return IM.RideText() end, function(text)
            IM.Settings().rideText = (text ~= "" and text ~= L.QOL_IT_RIDE_ON) and text or nil
            IM.UpdateRide()
        end, { placeholder = L.QOL_IT_RIDE_ON, tip = L.QOL_IT_RIDE_TEXT_TIP })

        -- effect catalogue: own entries (added, taken from a running buff or learned) and the built-in ones
        local cat = form:Section(L.QOL_IT_CAT)
        cat:Note(L.QOL_IT_CAT_NOTE, { height = 44 })
        local function spellText(e)
            local out = {}
            for _, sid in ipairs(e and (e.buffs or e) or {}) do out[#out + 1] = tostring(sid) end
            return #out > 0 and table.concat(out, ", ") or L.QOL_IT_CAT_NONE
        end
        local showBuiltin, catQuery = false, ""
        local function itemName(id)
            local info = Items.Info(id)
            if not info and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
            return info and info.name or (GetItemInfo and GetItemInfo(id)) or ("#" .. id)
        end
        local function matches(id, name, e)
            if catQuery == "" then return true end
            local q = catQuery:lower()
            if tostring(name):lower():find(q, 1, true) or tostring(id):find(q, 1, true) then return true end
            for _, sid in ipairs(e and (e.buffs or e) or {}) do if tostring(sid):find(q, 1, true) then return true end end
            return false
        end
        local catList = listFrame(form, function()
            local out = {}
            local s = IM.Settings()
            local ids = {}
            for id in pairs(s.customBuffs) do ids[#ids + 1] = id end
            table.sort(ids)
            for _, id in ipairs(ids) do
                local e = s.customBuffs[id]
                local name = itemName(id)
                if matches(id, name, e) then
                    out[#out + 1] = { icon = Items.Icon(id), title = name,
                        sub = e.learned and L.QOL_IT_CAT_LEARNED or L.QOL_IT_CAT_OWN,
                        right = ("#%d  ›  %s"):format(id, spellText(e)),
                        remove = function() IM.RemoveBuffEntry(id) end }
                end
            end
            if showBuiltin then
                local b = {}
                for id in pairs(ns.ITEM_BUFFS or {}) do if not s.customBuffs[id] then b[#b + 1] = id end end
                table.sort(b)
                for _, id in ipairs(b) do
                    local off = s.hiddenBuffs[id]
                    local name = itemName(id)
                    if matches(id, name, ns.ITEM_BUFFS[id]) then
                        out[#out + 1] = { icon = Items.Icon(id), title = name,
                            sub = off and L.QOL_IT_CAT_OFF or L.QOL_IT_CAT_BUILTIN,
                            right = ("#%d  ›  %s"):format(id, spellText(ns.ITEM_BUFFS[id])),
                            get = function() return not IM.Settings().hiddenBuffs[id] end,
                            set = function(v) IM.Settings().hiddenBuffs[id] = (not v) and true or nil end }
                    end
                end
            end
            return out
        end)
        catList.emptyText = L.QOL_IT_CAT_EMPTY
        cat:Edit(L.QOL_IT_CAT_SEARCH, function() return catQuery end, function(text)
            catQuery = text or ""
            catList.Rebuild()
            form:Layout()
        end, { live = true, placeholder = L.QOL_IT_CAT_SEARCH_PH })
        catList.itemsList = true
        lists.itCat = catList
        cat:Custom(catList, 40)
        lists.itCatAdd = cat:Edit(L.QOL_IT_CAT_ADD, function() return "" end, function(text)
            if text == "" then return end
            local id, err = IM.AddBuffEntry(text)
            if id then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "buffs" and L.QOL_IT_CAT_NEED_BUFF or L.QOL_IT_CAT_UNKNOWN) end
            catList.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_IT_CAT_ADD_PH, tip = L.QOL_IT_CAT_ADD_TIP })
        local function take(slot)
            local id, r = IM.TakeNewestBuff(slot)
            if id then ns.Print(L.QOL_IT_CAT_TAKEN:format(IM.EquippedName(slot) or ("#" .. id), tostring(r)))
            else ns.Print(L.QOL_IT_CAT_NO_BUFF) end
            catList.Rebuild()
            form:Refresh()
        end
        cat:Buttons({ { L.QOL_IT_CAT_TAKE13, function() take(13) end, width = 200, icon = "sparkles", tip = L.QOL_IT_CAT_TAKE_TIP },
            { L.QOL_IT_CAT_TAKE14, function() take(14) end, width = 200, icon = "sparkles", tip = L.QOL_IT_CAT_TAKE_TIP } })
        cat:Toggle(L.QOL_IT_CAT_SHOW_BUILTIN, function() return showBuiltin end, function(v) showBuiltin = v; catList.Rebuild(); form:Layout() end)
        catList.Rebuild()

        local auto = form:Section(L.QOL_IT_AUTO_HEAD)
        optionRows(auto, "auto", IM.Settings, up)
        local prio = listFrame(form, function()
            local out = {}
            for i, id in ipairs(IM.Settings().priority) do
                local info = Items.Info(id)
                out[#out + 1] = { icon = Items.Icon(id), title = info and info.name or ("#" .. id), sub = "#" .. id,
                    remove = function() table.remove(IM.Settings().priority, i) end }
            end
            return out
        end, function(from, to) IM.MovePriority(from, to) end)
        prio.emptyText = L.QOL_IT_PRIORITY_EMPTY
        prio.itemsList = true
        lists.itPrio = prio
        auto:Custom(prio, 40)
        lists.itAdd = auto:Edit(L.QOL_IT_PRIO_ADD, function() return "" end, function(text)
            if text == "" then return end
            local r, err = IM.AddPriority(text)
            if r then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "exists" and L.QOL_IT_PRIO_EXISTS or L.QOL_IT_PRIO_UNKNOWN) end
            prio.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_IT_PRIO_ADD_PH, tip = L.QOL_IT_PRIO_ADD_TIP })
        slotList.Rebuild()
        prio.Rebuild()
        form.built = true
    end)

    local bar = UI.SubTabs(content, {
        { key = "rf", title = L.QOL_TAB_RF, icon = "shield" }, { key = "debuffs", title = L.QOL_TAB_DB, icon = "skull" },
        { key = "lava", title = L.QOL_TAB_LAVA, icon = "mountain" }, { key = "mana", title = L.QOL_TAB_MANA, icon = "sparkles" },
        { key = "need", title = L.QOL_TAB_NEED, icon = "gem" }, { key = "items", title = L.QOL_TAB_IT, icon = "arrow-left-right" },
    }, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        if key == "debuffs" and lists.debuffs then lists.debuffs.Rebuild() end
        if key == "need" and lists.need then lists.need.Rebuild() end
        if key == "items" then
            if lists.itSlots then lists.itSlots.Rebuild() end
            if lists.itPrio then lists.itPrio.Rebuild() end
        end
        tabs[key].Refresh()
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("rf")
    for key, t in pairs(tabs) do t.form.reveal = function() bar:Select(key) end end
    page.ShowTab = function(key) if tabs[key] then bar:Select(key) end end
    ns.QoLPageTab = page.ShowTab

    -- shift-click an item or spell into the boxes
    if hooksecurefunc and ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", function(link)
            if type(link) ~= "string" then return end
            for _, box in ipairs({ lists.needAdd, lists.dbAdd, lists.itAdd }) do
                if box and box.HasFocus and box:HasFocus() then box:Insert(link) end
            end
        end)
    end

    ns.On("LG_QOL", function(_, key)
        if key == "need" and lists.need then lists.need.Rebuild() end
        if key == "itemsPriority" and lists.itPrio then lists.itPrio.Rebuild() end
        if key == "itemsView" and lists.itSlots and bar.current == "items" then lists.itSlots.Rebuild() end
        local t = tabs[bar.current]
        if t and t:IsVisible() then t.Refresh() end
    end)
    ns.On("GET_ITEM_INFO_RECEIVED", function()
        if lists.need then ns.Debounce("qol-need-list", 0.5, lists.need.Rebuild) end
        if lists.itCat then ns.Debounce("qol-itcat-list", 0.5, lists.itCat.Rebuild) end
    end)
    page.Search = function(text)
        page.query = text
        return UI.TabSearch(bar, tabs, text)
    end
    page.OnShow = function() tabs[bar.current].Refresh() end
end, { section = "raid", icon = "zap", new = "1.1.3" })
