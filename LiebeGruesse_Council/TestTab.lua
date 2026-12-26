-- Loot council page: the Test tab. A session with simulated raiders – seen as a
-- raider, the council or the loot master – every window with test data, and
-- what happened. Nothing goes to the raid and nothing into the history.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

ns.CouncilTabs = ns.CouncilTabs or {}

local LEFT_W = 370

local function card(parent, title)
    local c = UI.Card(parent, 3)
    c.cap = UI.Text(c, 10, "textDim", "LEFT", nil, true)
    c.cap:SetPoint("TOPLEFT", 16, -14)
    c.cap:SetText(ns.Upper(title or ""))
    return c
end

-- a big button: title + small line, picked = accent edge and tint
local function choice(parent, title, sub, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Round(b, 3, true)
    UI.Skin(b, "row", "borderDim")
    b.tint = UI.Fill(b, "accent", "BACKGROUND")
    b.tint:SetPoint("TOPLEFT", 1, -1); b.tint:SetPoint("BOTTOMRIGHT", -1, 1)
    b.tint:SetAlpha(0.12)
    b.title = UI.Text(b, 12, "text", "LEFT", nil, true)
    b.sub = UI.Text(b, 10, "textDim", "LEFT")
    b.title:SetText(title); b.sub:SetText(sub)
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
    function b:Center(on)
        self.title:ClearAllPoints(); self.sub:ClearAllPoints()
        if on then
            self.title:SetJustifyH("CENTER"); self.sub:SetJustifyH("CENTER")
            self.title:SetPoint("TOP", 0, -13); self.sub:SetPoint("TOP", 0, -31)
        else
            self.title:SetPoint("TOPLEFT", 12, -10); self.sub:SetPoint("TOPLEFT", 12, -27)
        end
        self.sub:SetHeight(12)
    end
    function b:SetPicked(on)
        self.tint:SetShown(on)
        if on then self:SetBackdropBorderColor(Theme.Color("accent"))
        else local c = { Theme.Color("borderDim") }; self:SetBackdropBorderColor(c[1], c[2], c[3], 1) end
    end
    b:SetScript("OnClick", onClick)
    b:Center(false)
    b:SetPicked(false)
    return b
end

function ns.CouncilTabs.Test(holder)
    -- a low window: the tab scrolls (scenario, windows and the raid need about 700)
    local MIN_H = 700
    local outer = CreateFrame("Frame", nil, holder)
    outer:SetAllPoints()
    local scroll, tab = UI.ScrollArea(outer)
    scroll:SetAllPoints()
    local function fit()
        local h = outer:GetHeight() or 0
        -- what the content needs: the scenario card, and the window buttons plus room for the raid list
        local need = MIN_H
        local top = tab:GetTop()
        if top and tab.sc and tab.sc:GetBottom() then need = math.max(need, top - tab.sc:GetBottom() + 8) end
        if top and tab.win and tab.win:GetBottom() then
            need = math.max(need, top - tab.win:GetBottom() + 12 + 260 + (tab.stacked and (12 + 220) or 0))
        end
        local tall = h < need
        tab:SetWidth((outer:GetWidth() or 0) - (tall and 14 or 0))
        if tab.placeCols then
            local was = tab.stacked
            tab.placeCols()
            if was ~= tab.stacked then ns.After(0, fit) end
        end
        tab:SetHeight(math.max(h, need))
        if not tall and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
        if scroll.UpdateBar then scroll.UpdateBar() end
    end
    tab.fit = fit
    outer:HookScript("OnSizeChanged", fit)
    outer:HookScript("OnShow", function() ns.After(0, fit) end)
    scroll:HookScript("OnSizeChanged", fit)
    local O = Council.TestOptions

    -- the band: test mode, running time, stop
    local band = CreateFrame("Frame", nil, tab, "BackdropTemplate")
    UI.Round(band, 3, true)
    UI.Skin(band, "panel", "borderDim")
    band:SetHeight(48)
    band:SetPoint("TOPLEFT", 0, 0); band:SetPoint("TOPRIGHT", 0, 0)
    band:SetBackdropBorderColor(Theme.Color("warn"))
    band.tint = UI.Fill(band, "warn", "BACKGROUND")
    band.tint:SetPoint("TOPLEFT", 1, -1); band.tint:SetPoint("BOTTOMRIGHT", -1, 1)
    band.tint:SetAlpha(0.06)
    band.icon = UI.Icon(band, "flask-conical", 13, "warn")
    band.icon:SetPoint("LEFT", 16, 0)
    band.text = UI.Text(band, 11.5, "textDim")
    band.text:SetPoint("LEFT", band.icon, "RIGHT", 10, 0)
    band.text:SetText(Theme.HexColor("text", L.LCT_MODE) .. " · " .. L.LCT_MODE_TEXT)
    band.stop = UI.Button(band, L.LCT_STOP, 64, 28, function() Council.StopTest(); tab.Refresh() end)
    band.stop:SetPoint("RIGHT", -10, 0)
    band.chip = CreateFrame("Frame", nil, band, "BackdropTemplate")
    UI.Round(band.chip, 3, true)
    UI.Skin(band.chip, "row", "row")
    band.chip:SetBackdropBorderColor(Theme.Color("warn"))
    band.chip:SetHeight(20)
    band.chip:SetPoint("RIGHT", band.stop, "LEFT", -10, 0)
    band.chip.text = UI.Text(band.chip, 10, "warn", "CENTER", nil, true)
    band.chip.text:SetPoint("CENTER")
    band.text:SetPoint("RIGHT", band.chip, "LEFT", -12, 0)
    band.text:SetWordWrap(false)

    -- left: see it as
    local see = card(tab, L.LCT_SEE_AS)
    see:SetPoint("TOPLEFT", 0, -60)
    see:SetSize(LEFT_W, 108)
    see.opts = {}
    local views = { { "raider", L.LCT_V_RAIDER, L.LCT_V_RAIDER_SUB }, { "council", L.LCT_V_COUNCIL, L.LCT_V_COUNCIL_SUB }, { "ml", L.LCT_V_ML, L.LCT_V_ML_SUB } }
    local vw = (LEFT_W - 32 - 16) / 3
    for k, v in ipairs(views) do
        local b = choice(see, v[2], v[3], function() O().view = v[1]; tab.Refresh() end)
        b:Center(true)
        b:SetSize(vw, 56)
        b:SetPoint("TOPLEFT", 16 + (k - 1) * (vw + 8), -36)
        b.view = v[1]
        see.opts[k] = b
    end

    -- left: the scenario
    local sc = card(tab, L.LCT_SCENARIO)
    sc:SetPoint("TOPLEFT", see, "BOTTOMLEFT", 0, -12)
    sc:SetWidth(LEFT_W)
    local y = -34
    local function row(label, sub, h)
        local r = CreateFrame("Frame", nil, sc)
        r:SetPoint("TOPLEFT", 0, y); r:SetPoint("TOPRIGHT", 0, y)
        r:SetHeight(h or 46)
        r.bg = UI.Fill(r, "row", "BACKGROUND")
        r.bg:SetAllPoints(); r.bg:SetAlpha(((-y - 34) / 46) % 2 == 0 and 0.5 or 0)
        r.label = UI.Text(r, 12, "text", "LEFT", nil, true)
        r.label:SetText(label)
        if sub then
            r.label:SetPoint("TOPLEFT", 16, -9)
            r.sub = UI.Text(r, 10, "textDim", "LEFT")
            r.sub:SetPoint("TOPLEFT", 16, -25); r.sub:SetHeight(12)
            r.sub:SetText(sub)
        else
            r.label:SetPoint("LEFT", 16, 0)
        end
        y = y - (h or 46)
        return r
    end
    local controls = {}
    local function seg(label, w, options, key)
        local r = row(label)
        local s = UI.Segmented(r, w, options, function() return O()[key] end, function(v) O()[key] = v; tab.Refresh() end)
        s:SetPoint("RIGHT", -16, 0)
        controls[#controls + 1] = s
    end
    seg(L.LCT_ITEMS, 98, { { value = 4, text = "4" }, { value = 12, text = "12" }, { value = 20, text = "20" } }, "items")
    seg(L.LCT_SPEED, 222, { { value = "now", text = L.LCT_SPEED_NOW }, { value = "raid", text = L.LCT_SPEED_RAID }, { value = "slow", text = L.LCT_SPEED_SLOW } }, "speed")
    local function toggle(label, sub, key)
        local r = row(label, sub)
        local t = UI.Toggle(r, function() return O()[key] end, function(v) O()[key] = v end)
        t:SetPoint("RIGHT", -16, 0)
        controls[#controls + 1] = t
    end
    toggle(L.LCT_SILENT, nil, "silent")
    toggle(L.LCT_UNUSABLE, L.LCT_UNUSABLE_SUB, "unusable")
    toggle(L.LCT_TOKEN, nil, "token")
    toggle(L.LCT_VOTES, nil, "votes")
    local start = UI.Button(sc, UI.Glyph("play", "accent", 10) .. "  " .. L.LCT_START, 250, 30, function()
        Council.TestSession(); tab.Refresh()
        if O().view == "council" or O().view == "ml" then ns.CouncilWindow.Show() end
    end)
    UI.AccentButton(start)
    start:SetPoint("TOPLEFT", 16, y - 14)
    local restart = UI.Button(sc, L.LCT_RESTART, LEFT_W - 32 - 250 - 8, 30, function()
        Council.StopTest(); Council.TestSession(); tab.Refresh()
    end)
    restart:SetPoint("LEFT", start, "RIGHT", 8, 0)
    sc:SetHeight(-y + 14 + 30 + 16)
    tab.sc = sc

    -- right: open a window with test data
    local win = card(tab, L.LCT_WINDOWS)
    win:SetPoint("TOPLEFT", see, "TOPRIGHT", 14, 0)
    win:SetPoint("TOPRIGHT", tab, "TOPRIGHT", 0, -60)
    win:SetHeight(160)
    local function asView(view, then_)
        return function()
            local o = Council.TestOptions()
            local copy = {}
            for k, v in pairs(o) do copy[k] = v end
            copy.view = view
            if not Council.TestRunning() or (Council.session and Council.session.view ~= view) then Council.TestSession(copy) end
            if then_ then then_() end
            tab.Refresh()
        end
    end
    local WINDOWS = {
        { L.LCT_W_POPUP, L.LCT_W_POPUP_SUB, asView("raider", function() if ns.CouncilPopup then ns.CouncilPopup.Show(true) end end) },
        { L.LCT_W_WINDOW, L.LCT_W_WINDOW_SUB, asView("council", function() ns.CouncilWindow.Show() end), hot = true },
        { L.LCT_W_BAR, L.LCT_W_BAR_SUB, function()
            if ns.CouncilBar.WindowOpen() then ns.CouncilWindow.Frame():Hide() end
            if ns.CouncilBar then ns.CouncilBar.testUntil = GetTime() + 300; ns.CouncilBar.Layout(); ns.After(301, ns.CouncilBar.Layout) end
        end },
        { L.LCT_W_TRADE, L.LCT_W_TRADE_SUB, function() if ns.CouncilTrade then ns.CouncilTrade.Test() end end },
        { L.LCT_W_WINNER, L.LCT_W_WINNER_SUB, function() ns.CouncilAlerts.Test("winner") end },
        { L.LCT_W_EXPIRY, L.LCT_W_EXPIRY_SUB, function() ns.CouncilAlerts.Test("expiry") end },
        { L.LCT_W_ASSIGN, L.LCT_W_ASSIGN_SUB, function() if ns.CouncilAssign then ns.CouncilAssign.Test() end end },
    }
    win.buttons = {}
    for k, d in ipairs(WINDOWS) do
        local b = choice(win, d[1], d[2], d[3])
        b:SetHeight(50)
        win.buttons[k] = b
        b.hot = d.hot
    end
    local function layoutWindows()
        local w = (win:GetWidth() or 600) - 32
        local cols = w >= 560 and 4 or 2
        local bw = (w - (cols - 1) * 8) / cols
        for k, b in ipairs(win.buttons) do
            local c, r = (k - 1) % cols, math.floor((k - 1) / cols)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 16 + c * (bw + 8), -36 - r * 58)
            b:SetWidth(bw)
        end
        win:SetHeight(36 + math.ceil(#win.buttons / cols) * 58 + 8)
        tab.win = win
        if tab.fit then ns.After(0, tab.fit) end
    end
    win:HookScript("OnSizeChanged", function() layoutWindows(); if tab.placeCols then tab.placeCols() end end)

    -- right, below: the simulated raiders of the first item
    local LOG_W = 255
    local raid = card(tab, "")
    raid:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 0, -12)
    raid:SetPoint("BOTTOMRIGHT", -(LOG_W + 14), 0)
    raid.cap:Hide()
    raid.icon = UI.ItemIcon(raid, 30)
    raid.icon:SetPoint("TOPLEFT", 12, -10)
    raid.name = UI.Text(raid, 13, "text", "LEFT", nil, true)
    raid.name:SetPoint("TOPLEFT", raid.icon, "TOPRIGHT", 10, -1)
    raid.name:SetHeight(16)
    raid.name:SetWordWrap(false)
    raid.info = UI.Text(raid, 10.5, "textDim", "RIGHT")
    raid.info:SetPoint("TOPRIGHT", -14, -12)
    raid.info:SetWidth(170); raid.info:SetWordWrap(true)
    -- (a narrow card: the name ends before the info, the info gets less room)
    raid.name:SetPoint("RIGHT", raid.info, "LEFT", -8, 0)
    raid:HookScript("OnSizeChanged", function(self, w)
        raid.info:SetWidth(math.max(60, math.min(170, math.floor((w or 300) * 0.4))))
    end)
    local list = UI.List(raid, {
        noSort = true, rowHeight = 30,
        columns = {
            { key = "p", title = L.LCT_COL_RAIDER, flex = true, text = function(r) return ns.ColorName(r.name, r.class) end },
            { key = "a", title = L.LCX_COL_ANSWER, width = 110, pillMin = 60,
              text = function(r) return Council.Dot(r.c, 7) .. " " .. r.t end,
              pill = function(r) return r.c[1], r.c[2], r.c[3] end },
            { key = "v", title = L.LC_VOTES, width = 60, align = "CENTER",
              text = function(r)
                  if r.waiting or r.pass then return Theme.HexColor("muted", "–") end
                  local out = ""
                  for k = 1, r.of do out = out .. Council.Dot({ Theme.Color(k <= r.votes and "accent" or "borderDim") }, 7) .. " " end
                  return out
              end },
        },
    })
    list:SetPoint("TOPLEFT", 1, -50); list:SetPoint("BOTTOMRIGHT", -1, 1)
    list:SetEmptyText(L.LCT_NO_RAID)

    -- right: what happened
    local log = card(tab, L.LCT_LOG)
    -- side by side; a narrow right column: the log under the raiders (both its whole width)
    local STACK_W, RAID_H = 600, 260
    function tab.placeCols()
        local stacked = (win:GetWidth() or 800) < STACK_W
        if tab.stacked == stacked then return end
        tab.stacked = stacked
        raid:ClearAllPoints(); log:ClearAllPoints()
        raid:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 0, -12)
        if stacked then
            raid:SetPoint("TOPRIGHT", win, "BOTTOMRIGHT", 0, -12)
            raid:SetHeight(RAID_H)
            log:SetPoint("TOPLEFT", raid, "BOTTOMLEFT", 0, -12)
            log:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
        else
            raid:SetPoint("BOTTOMRIGHT", -(LOG_W + 14), 0)
            log:SetWidth(LOG_W)
            log:SetPoint("TOPRIGHT", win, "BOTTOMRIGHT", 0, -12)
            log:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
        end
    end
    tab.placeCols()
    log.lines = {}
    log.clear = UI.Button(log, L.LCT_CLEAR, LOG_W - 28, 26, function()
        Council.StopTest()
        wipe(Council.testLog); wipe(Council.testFakes)
        if Council.testHistory then wipe(Council.testHistory) end
        if ns.CouncilTrade and ns.CouncilTrade.testRecords then wipe(ns.CouncilTrade.testRecords) end
        if ns.CouncilNotes and ns.CouncilNotes.test then wipe(ns.CouncilNotes.test) end
        ns.Window.Refresh("council")
        tab.Refresh()
    end)
    log.clear:SetPoint("BOTTOMLEFT", 14, 12)

    local function fillLog()
        local entries = Council.testLog
        local t0 = entries[1] and entries[1].t or ns.Now()
        local y2 = -36
        local maxY = (log:GetHeight() or 400) - 56
        local shown = 0
        for k = #entries, 1, -1 do
            local e = entries[k]
            shown = shown + 1
            local l = log.lines[shown]
            if not l then
                l = {}
                l.time = UI.Text(log, 10.5, "textDim", "LEFT")
                l.time:SetWidth(36)
                l.text = UI.Text(log, 10.5, "text", "LEFT")
                l.text:SetWordWrap(true); l.text:SetJustifyH("LEFT")
                log.lines[shown] = l
            end
            local d = math.max(0, (e.t or t0) - t0)
            l.time:SetText(("%d:%02d"):format(math.floor(d / 60), d % 60))
            e.text = (ns.Items.MendText(e.text))
            l.text:SetText(e.text)
            l.text:SetWidth(LOG_W - 14 - 40 - 14)
            l.text:SetHeight(0)
            if l.text.SetMaxLines then l.text:SetMaxLines(3) end
            local h = math.max(13, math.ceil(l.text:GetStringHeight() or 13)) + 2
            if -y2 + h > maxY then shown = shown - 1; break end
            l.time:ClearAllPoints(); l.time:SetPoint("TOPLEFT", 14, y2)
            l.text:ClearAllPoints(); l.text:SetPoint("TOPLEFT", 54, y2); l.text:SetHeight(h)
            l.time:Show(); l.text:Show()
            y2 = y2 - h - 8
        end
        for k = shown + 1, #log.lines do log.lines[k].time:Hide(); log.lines[k].text:Hide() end
    end

    local function fillRaid()
        local s = Council.session
        local test = s and s.test
        local rows = {}
        if test and s.items[1] then
            local it = s.items[1]
            raid.icon:SetItem(it.s)
            raid.icon:Show()
            local info = Items.Info(it.s)
            local q = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
            raid.name:SetText(info and ((q and ns.QHex(q) or "") .. info.name .. "|r") or L.LOADING)
            local nv = #(s.council or {})
            local answered = 0
            local fakes = { { key = Names.Me(), name = Names.Display(Names.Me()), class = select(2, ns.Call(UnitClass, "player")) } }
            for _, f in ipairs(Council.testFakes) do fakes[#fakes + 1] = f end
            for _, f in ipairs(fakes) do
                local c = s.cand[1] and s.cand[1][f.key]
                local r = { name = Names.Display(f.name), class = f.class, of = math.max(1, nv) }
                if c then
                    answered = answered + 1
                    local info2 = Council.ResponseInfo(c.r, s)
                    r.t, r.c = info2 and info2.t or c.r, info2 and info2.c or { Theme.Color("muted") }
                    r.pass = c.r == "pass" or c.r == "autopass"
                    r.votes = 0
                    for _ in pairs(s.votes[1] and s.votes[1][f.key] or {}) do r.votes = r.votes + 1 end
                else
                    r.waiting = true
                    r.t, r.c = L.LCX_WAITING, { Theme.Color("warn") }
                end
                rows[#rows + 1] = r
            end
            -- answered first by their order, waiting after
            table.sort(rows, function(a, b)
                if (a.waiting or false) ~= (b.waiting or false) then return not a.waiting end
                if (a.pass or false) ~= (b.pass or false) then return not a.pass end
                return (a.votes or 0) > (b.votes or 0)
            end)
            raid.info:SetText(L.LCT_RAIDERS_INFO:format(answered, #fakes))
            -- the item name ends before the line on the right; a narrow card: the line under the name
            local rw = raid:GetWidth() or 400
            raid.info:ClearAllPoints()
            if rw >= 440 then
                raid.info:SetJustifyH("RIGHT"); raid.info:SetWidth(170)
                raid.info:SetPoint("TOPRIGHT", -14, -12)
                local iw = math.min(170, math.ceil(raid.info:GetStringWidth() or 170))
                raid.name:SetWidth(math.max(60, rw - 52 - iw - 24))
                list:SetPoint("TOPLEFT", 1, -50)
            else
                raid.info:SetJustifyH("LEFT"); raid.info:SetWidth(math.max(60, rw - 66))
                raid.info:SetPoint("TOPLEFT", 52, -28)
                raid.name:SetWidth(math.max(60, rw - 66))
                list:SetPoint("TOPLEFT", 1, -62)
            end
        else
            raid.icon:Hide()
            raid.name:SetText(Theme.HexColor("muted", L.LCT_NO_SESSION))
            raid.info:SetText("")
        end
        list:SetRows(rows)
    end

    function tab.Refresh()
        local o = O()
        for _, b in ipairs(see.opts) do b:SetPicked(o.view == b.view) end
        for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end
        local running = Council.TestRunning()
        band.stop:SetShown(running)
        band.chip:SetShown(running)
        for _, b in ipairs(win.buttons) do b:SetPicked(b.hot and running and o.view ~= "raider" or false) end
        layoutWindows()
        fillRaid()
        fillLog()
    end
    tab:SetScript("OnShow", function(self)
        ns.OnUpdate(self, "TestTab.lua:clock", function(f, elapsed)
            f.acc = (f.acc or 0) + elapsed
            if f.acc < 0.5 then return end
            f.acc = 0
            local s = Council.session
            if Council.TestRunning() then
                local d = math.max(0, ns.Now() - (Council.testLog[1] and Council.testLog[1].t or ns.Now()))
                band.chip.text:SetText(L.LCT_RUNNING:format(math.floor(d / 60), d % 60))
                band.chip:SetWidth((band.chip.text:GetStringWidth() or 80) + 16)
            end
            if s and s.test and (f.stamp ~= #Council.testLog) then f.stamp = #Council.testLog; fillRaid() end
        end)
    end)
    tab:SetScript("OnHide", function(self) ns.OnUpdate(self, "TestTab.lua:clock", nil) end)
    tab:HookScript("OnSizeChanged", function() if tab:IsVisible() then fillLog() end end)
    ns.On("LG_COUNCIL_TESTLOG", function() if tab:IsVisible() then tab.Refresh() end end)
    ns.On("LG_COUNCIL", function() if tab:IsVisible() then fillRaid() end end)
    outer.Refresh = tab.Refresh
    outer.tab = tab
    return outer
end

---------------------------------------------------------------------------
-- Open a test session seen as raider / council / loot master
---------------------------------------------------------------------------
function ns.CouncilTabs.OpenAs(view)
    local o = Council.TestOptions()
    local copy = {}
    for k, v in pairs(o) do copy[k] = v end
    copy.view = view
    if not Council.TestRunning() or (Council.session and Council.session.view ~= view) then Council.TestSession(copy) end
    if view == "raider" then
        if ns.CouncilPopup then ns.CouncilPopup.Show(true) end
    else
        ns.CouncilWindow.Show()
    end
end

---------------------------------------------------------------------------
-- The settings band: the real windows (popup, council window, winner popup,
-- expiry warning) drawn small with a sample session and the current settings,
-- the role switch and "Open as …" – a click on a preview opens it in full
---------------------------------------------------------------------------
local BUTTONS_W = 190
local FIELD_H = 270

function ns.CouncilTabs.SettingsBand(setup, form)
    local band = CreateFrame("Frame", nil, setup)
    UI.Round(band, 3)
    UI.Skin(band, "panel", "borderDim")
    band:SetPoint("TOPLEFT", 0, 0)
    band:SetPoint("TOPRIGHT", -8, 0)
    band:SetHeight(48 + FIELD_H + 34)
    form.scroll:ClearAllPoints()
    form.scroll:SetPoint("TOPLEFT", band, "BOTTOMLEFT", 0, -12)
    form.scroll:SetPoint("BOTTOMRIGHT", setup, "BOTTOMRIGHT", -8, 0)
    local role = "council"

    band.cap = UI.Text(band, 10, "textDim", "LEFT", nil, true)
    band.cap:SetPoint("TOPLEFT", 18, -22)
    band.cap:SetText(ns.Upper(L.LCS2_PREVIEW))
    band.note = UI.Text(band, 11, "muted", "LEFT")
    band.note:SetPoint("LEFT", band.cap, "RIGHT", 10, 0)
    band.note:SetText(L.LCS2_PREVIEW_NOTE)

    -- the buttons on the right
    local opens = {}
    local OPEN = {
        { "raider", L.LCS2_OPEN_RAIDER }, { "council", L.LCS2_OPEN_COUNCIL }, { "ml", L.LCS2_OPEN_ML },
        { "full", UI.Glyph("flask-conical", "text", 12) .. " " .. L.LCS2_OPEN_FULL },
    }
    for k, d in ipairs(OPEN) do
        local b = UI.Button(band, d[2], BUTTONS_W, 32, function()
            if d[1] == "full" then
                ns.CouncilPage.ShowTest()
                Council.TestSession()
                ns.CouncilWindow.Show()
            else
                ns.CouncilTabs.OpenAs(d[1])
            end
        end)
        b:SetPoint("TOPRIGHT", -16, -48 - (k - 1) * 40)
        b.role = d[1]
        opens[k] = b
    end
    band.seg = UI.Segmented(band, 232, { { value = "raider", text = L.LCT_V_RAIDER }, { value = "council", text = L.LCT_V_COUNCIL },
        { value = "ml", text = L.LCT_V_ML } }, function() return role end, function(v) role = v; band.Refresh() end)
    band.seg:SetPoint("TOPRIGHT", -(16 + BUTTONS_W + 16), -14)

    -- four fields, each with the real window inside (built when first shown)
    local minis = {}
    local function mini(title, weight, roles, onClick)
        local m = CreateFrame("Frame", nil, band, "BackdropTemplate")
        UI.Round(m, 3, true)
        UI.Skin(m, "row", "borderDim")
        if m.SetClipsChildren then m:SetClipsChildren(true) end
        m.field = UI.Fill(m, "bg", "BACKGROUND")
        m.field:SetPoint("TOPLEFT", 1, -1); m.field:SetPoint("BOTTOMRIGHT", -1, 1)
        m.field:SetAlpha(0.55)
        m.label = UI.Text(band, 11, "text", "LEFT", nil, true)
        m.label:SetPoint("TOPLEFT", m, "BOTTOMLEFT", 0, -8)
        m.label:SetText(title)
        m.weight, m.roles = weight, roles
        -- a click anywhere opens it in full (the preview itself takes no mouse)
        m.hit = CreateFrame("Button", nil, m)
        m.hit:SetAllPoints()
        m.hit.hl = UI.Fill(m.hit, "hover", "HIGHLIGHT"); m.hit.hl:SetAllPoints(); m.hit.hl:SetAlpha(0.35)
        m.hit:SetScript("OnClick", onClick)
        m.hit:SetScript("OnEnter", function(self) UI.Tooltip(self, title, { L.LCS2_PREVIEW_CLICK }) end)
        m.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        minis[#minis + 1] = m
        return m
    end
    band.minis = minis
    local pop = mini(L.LCT_W_POPUP, 1.1, { raider = true }, function() ns.CouncilTabs.OpenAs("raider") end)
    local cw = mini(L.LCT_W_WINDOW, 1.6, { council = true, ml = true }, function() ns.CouncilTabs.OpenAs(role == "ml" and "ml" or "council") end)
    local win = mini(L.LCT_W_WINNER, 0.8, { raider = true }, function() ns.CouncilAlerts.Test("winner") end)
    local exp = mini(L.LCT_W_EXPIRY, 0.9, { ml = true, council = true }, function() ns.CouncilAlerts.Test("expiry") end)

    -- the window inside a field: as big as fits, centred, never above the settings
    local function fit(m, f)
        if not f then return end
        f.lgPreview = true
        local w, h = f:GetWidth() or 1, f:GetHeight() or 1
        local mw, mh = (m:GetWidth() or 100) - 12, (m:GetHeight() or 100) - 12
        local sc = math.max(0.15, math.min(mw / math.max(1, w), mh / math.max(1, h), 1))
        f:SetScale(sc)
        f:ClearAllPoints()
        f:SetPoint("CENTER", m, "CENTER", 0, 0)
        f:SetFrameStrata(band:GetFrameStrata())
        f:SetFrameLevel(m:GetFrameLevel() + 1)
        m.hit:SetFrameLevel(math.min(9000, m:GetFrameLevel() + 400))
    end
    local function build()
        if band.built then return end
        band.built = true
        local ok
        ok, pop.pv = pcall(ns.CouncilPopup.Preview, pop)
        if not ok then pop.pv = nil end
        local okW, pv = pcall(ns.CouncilWindow.Preview, cw, 860, 470)
        cw.pv = okW and pv or nil
        ok, win.pv = pcall(ns.CouncilAlerts.Preview, "winner", win)
        if not ok then win.pv = nil end
        ok, exp.pv = pcall(ns.CouncilAlerts.Preview, "expiry", exp)
        if not ok then exp.pv = nil end
    end
    local function paint()
        build()
        if pop.pv then pcall(ns.CouncilPopup.PaintPreview, pop.pv, Council.SampleSession("raider", true)) end
        if cw.pv then pcall(ns.CouncilWindow.PaintPreview, cw.pv, Council.SampleSession(role == "ml" and "ml" or "council")) end
        if win.pv then pcall(ns.CouncilAlerts.PaintPreview, "winner", win.pv) end
        if exp.pv then pcall(ns.CouncilAlerts.PaintPreview, "expiry", exp.pv) end
        fit(pop, pop.pv); fit(cw, cw.pv and cw.pv.frame); fit(win, win.pv); fit(exp, exp.pv)
    end

    local function layout()
        local w = (band:GetWidth() or 900) - 32 - BUTTONS_W - 16
        -- the two windows of the role you look at, as big as the band allows
        local total, n = 0, 0
        for _, m in ipairs(minis) do if m.roles[role] then total = total + m.weight; n = n + 1 end end
        local room = w - (n - 1) * 12
        local x = 16
        for _, m in ipairs(minis) do
            local on = m.roles[role] or false
            m:SetShown(on); m.label:SetShown(on)
            if on then
                local mw = math.floor(room * m.weight / total)
                m:ClearAllPoints()
                m:SetPoint("TOPLEFT", x, -48)
                m:SetSize(mw, FIELD_H)
                x = x + mw + 12
            end
        end
        band.note:SetShown(w > 560)
    end
    band:HookScript("OnSizeChanged", function() layout(); if band:IsVisible() and band.built then paint() end end)

    function band.Refresh()
        if not band:IsVisible() then return end
        layout()
        paint()
        for _, b in ipairs(opens) do
            if b.role == role then UI.AccentButton(b) elseif b.lgAccent then b.lgAccent = nil; if UI.PaintButton then UI.PaintButton(b) end end
        end
        band.seg:Refresh()
    end
    band:SetScript("OnShow", function() band.Refresh() end)
    return band
end

---------------------------------------------------------------------------
-- Screenshots of the whole loot council (debug tool, /lg test shots lc):
-- every tab of the page with test data, every window and popup
---------------------------------------------------------------------------
if ns.Shoot then
    local function closeAll()
        for _, f in ipairs({ ns.CouncilWindow.Frame(), ns.CouncilPopup and ns.CouncilPopup.Frame(),
            ns.CouncilTrade and ns.CouncilTrade.Frame(), ns.CouncilAssign and ns.CouncilAssign.Frame() }) do
            if f and f:IsShown() then f:Hide() end
        end
        for _, w in pairs(ns.CouncilAlerts and ns.CouncilAlerts.windows or {}) do if w:IsShown() then w:Hide() end end
    end
    local function alertShown()
        for _, w in pairs(ns.CouncilAlerts.windows) do if w:IsShown() then return w end end
    end
    local function tab(key, extra)
        return function()
            closeAll()
            if extra then extra() end
            closeAll()
            ns.CouncilPage.bar:Select(key)
        end
    end
    local function session(view)
        local o = Council.TestOptions()
        local copy = {}
        for k, v in pairs(o) do copy[k] = v end
        copy.view, copy.speed = view, "now"
        Council.TestSession(copy)
    end
    ns.Shoot.AddSet("lc", "Loot council", function()
        local list = {
            { name = "lc-loot", page = "council", wait = 2, setup = tab("history", function()
                if ns.CouncilTrade and not ns.CouncilTrade.TestActive() then ns.CouncilTrade.Test() end
            end) },
            { name = "lc-queue", page = "council", setup = tab("queue") },
            { name = "lc-history", page = "council", setup = tab("archive") },
            { name = "lc-test", page = "council", wait = 4, setup = tab("test", function() session("council") end) },
            { name = "lc-settings", page = "council", setup = tab("setup") },
            { name = "lc-window-ml", wait = 4, setup = function() closeAll(); session("ml"); ns.CouncilWindow.Show() end,
              target = function() return ns.CouncilWindow.Frame() end, cleanup = closeAll },
            { name = "lc-window-council", wait = 4, setup = function() closeAll(); session("council"); ns.CouncilWindow.Show() end,
              target = function() return ns.CouncilWindow.Frame() end, cleanup = closeAll },
            -- folded up into the loot bar; the answer window docked to the council window
            { name = "lc-collapsed", wait = 4, setup = function() closeAll(); session("council"); ns.After(1, ns.CouncilWindow.Collapse) end,
              target = function() return ns.CouncilBar.Frame() end, cleanup = closeAll },
            { name = "lc-popup-docked", wait = 4, setup = function() closeAll(); session("ml"); ns.CouncilWindow.Show(); ns.CouncilPopup.Show(true) end,
              target = function() return ns.CouncilPopup.Frame() end, cleanup = closeAll },
            { name = "lc-queue-window", setup = function() closeAll(); Council.StopTest(); ns.CouncilWindow.ShowQueue() end,
              target = function() return ns.CouncilWindow.Frame() end, cleanup = closeAll },
            { name = "lc-popup", wait = 2, setup = function() closeAll(); Council.StopTest(); session("raider"); ns.CouncilPopup.Show(true) end,
              target = function() return ns.CouncilPopup.Frame() end, cleanup = closeAll },
        }
        for _, which in ipairs({ "winner", "expiry", "versions" }) do
            list[#list + 1] = { name = "lc-" .. which, setup = function() closeAll(); ns.CouncilAlerts.Test(which) end,
                target = alertShown, cleanup = closeAll }
        end
        list[#list + 1] = { name = "lc-notes", setup = function() closeAll(); ns.CouncilAlerts.Notes(Names.Key(Council.TEST_NAMES[2]), Council.TEST_NAMES[2], true) end,
            target = alertShown, cleanup = closeAll }
        if ns.CouncilTrade then
            list[#list + 1] = { name = "lc-handover", setup = function() closeAll(); ns.CouncilTrade.Test() end,
                target = function() return ns.CouncilTrade.Frame() end, cleanup = closeAll }
        end
        if ns.CouncilAssign then
            list[#list + 1] = { name = "lc-assign", setup = function() closeAll(); ns.CouncilAssign.Test() end,
                target = function() return ns.CouncilAssign.Frame() end, cleanup = closeAll }
        end
        if ns.CouncilBar then
            list[#list + 1] = { name = "lc-bar", setup = function()
                closeAll(); ns.CouncilBar.testUntil = GetTime() + 30; ns.CouncilBar.Layout()
            end, target = function() return ns.CouncilBar.Frame() end,
              cleanup = function() ns.CouncilBar.testUntil = nil; ns.CouncilBar.Layout() end }
            local was
            list[#list + 1] = { name = "lc-bar-compact", wait = 4, setup = function()
                closeAll(); was = ns.CouncilBar.Settings().compact or false
                ns.CouncilBar.Settings().compact = true
                session("ml"); ns.After(1, ns.CouncilWindow.Collapse)
            end, target = function() return ns.CouncilBar.Frame() end,
              cleanup = function() ns.CouncilBar.Settings().compact = was; ns.CouncilBar.testUntil = nil; closeAll(); ns.CouncilBar.Layout() end }
        end
        list.done = function() closeAll(); Council.StopTest() end
        return list
    end)
end
