-- Page "Auras" (Raid tools): the auras of the guild, what is new, one click to get
-- and import them; officers share, renew and remove. Built when first opened.
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Auras = ns.Auras

local function className(token)
    return token and ns.ColorName(LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token] or token, token) or L.AU_FOR_ALL
end
-- (tooltip lines without the empty ones)
local function lines(t)
    local out = {}
    for _, l in ipairs(t) do if l then out[#out + 1] = l end end
    return out
end
-- (one line in the table; the whole note is in the tooltip)
local function short(s, max)
    local n, out = 0, {}
    for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        if n > max then return table.concat(out):gsub("%s+$", "") .. "…" end
        out[n] = c
    end
    return s
end
-- (never in the accent colour: that is what can be clicked)
local STATE = { new = { "AU_ST_NEW", "text" }, update = { "AU_ST_UPDATE", "warn" }, got = { "AU_ST_GOT", "textDim" }, gone = { "AU_ST_GONE", "muted" },
    ask = { "AU_ST_ASK", "textDim" }, load = { "AU_ST_LOAD", "textDim" }, wait = { "AU_ST_WAIT", "warn" } }

---------------------------------------------------------------------------
-- Sharing: the own auras on the left, what goes with it on the right
---------------------------------------------------------------------------
local dialog
local function createDialog()
    local main = ns.Window.Frame() or UIParent
    local d = UI.Panel(main, "bg", "border")
    dialog = d
    _G.LiebeGruesseAuraShare = d
    d:SetSize(720, 440); d:SetPoint("CENTER", main, "CENTER", 0, -10)
    d:SetFrameStrata("DIALOG"); d:EnableMouse(true)
    tinsert(UISpecialFrames, "LiebeGruesseAuraShare")
    d.title = UI.Text(d, 17, "text", nil, nil, true); d.title:SetPoint("TOPLEFT", 16, -14); d.title:SetText(L.AU_ADD)
    UI.CloseX(d, function() d:Hide() end, 20, -12, -12)
    d.search = UI.EditBox(d, 330, 26, L.AU_PICK_SEARCH); d.search:SetPoint("TOPLEFT", 16, -48)
    d.search.onChange = function() d:Fill() end
    d.list = UI.List(d, { rowHeight = 26, noSort = true, noHeader = true, columns = {
        { key = "id", title = "", flex = true, minWidth = 120, iconSize = 18, iconSet = function(tex, m) Auras.SetIcon(tex, m.icon); return true end,
          text = function(m) return (m.id:gsub("|", "||")) .. (m.pack and Theme.HexColor("muted", "  " .. m.pack:gsub("|", "||")) or "") end,
          tip = function(m) if m.pack then return m.id, { L.AU_PICK_IN:format(m.pack) } end end },
        { key = "n", title = "", width = 66, align = "RIGHT", text = function(m) return m.group and Theme.HexColor("muted", L.AU_N_AURAS:format(m.n)) or "" end },
        { key = "ver", title = "", width = 48, align = "RIGHT", text = function(m) return Theme.HexColor("textDim", Auras.VersionText(m) or "") end },
    }, isSelected = function(m) return d.pick ~= nil and d.pick.id == m.id end, onClick = function(m) d:Pick(m) end })
    d.list:SetPoint("TOPLEFT", 16, -82); d.list:SetSize(330, 342)
    local x = 366
    d.name = UI.Text(d, 15, "text", nil, nil, true); d.name:SetPoint("TOPLEFT", x, -52); d.name:SetWidth(336); d.name:SetWordWrap(false)
    d.info = UI.Text(d, 11.5, "textDim"); d.info:SetPoint("TOPLEFT", x, -74); d.info:SetWidth(336); d.info:SetWordWrap(true)
    local function cap(text, y) local t = UI.Text(d, 12, "textDim"); t:SetPoint("TOPLEFT", x, y); t:SetText(text); return t end
    cap(L.AU_FOR, -126)
    d.who = UI.Dropdown(d, 336, function()
        local out = { { value = "ALL", text = L.AU_FOR_ALL } }
        for _, c in ipairs(CLASS_SORT_ORDER or {}) do
            if RAID_CLASS_COLORS and RAID_CLASS_COLORS[c] then out[#out + 1] = { value = c, text = className(c) } end
        end
        return out
    end, function() return d.whoValue or "ALL" end, function(v) d.whoValue = v ~= "ALL" and v or nil end)
    d.who:SetPoint("TOPLEFT", x, -144)
    cap(L.AU_NOTE, -184)
    d.note = UI.EditBox(d, 336, 28, L.AU_NOTE_PH); d.note:SetPoint("TOPLEFT", x, -202)
    if d.note.SetMaxLetters then d.note:SetMaxLetters(150) end
    d.warn = UI.Text(d, 11.5, "warn"); d.warn:SetPoint("TOPLEFT", x, -244); d.warn:SetWidth(336); d.warn:SetWordWrap(true)
    d.ok = UI.Button(d, L.AU_SHARE, 160, 28, function()
        if not d.pick or not d.export then return end
        local ok, why = Auras.Share(d.pick, d.export, d.note:GetText(), d.whoValue)
        if ok then d:Hide() else d.warn:SetText(why) end
    end)
    UI.AccentButton(d.ok); d.ok:SetPoint("BOTTOMRIGHT", -16, 16)
    d.cancel = UI.Button(d, L.AU_CANCEL, 100, 28, function() d:Hide() end); d.cancel:SetPoint("RIGHT", d.ok, "LEFT", -8, 0)
    function d:Fill()
        -- packs and auras without a group; what is inside a pack only comes with the search
        local q, rows, inside = (self.search:GetText() or ""):lower(), {}, {}
        for _, m in ipairs(self.mine or {}) do
            if q == "" and m.depth == 0 then rows[#rows + 1] = m
            elseif q ~= "" and m.id:lower():find(q, 1, true) then
                if m.depth == 0 then rows[#rows + 1] = m else inside[#inside + 1] = m end
            end
        end
        for _, m in ipairs(inside) do rows[#rows + 1] = m end
        self.list:SetEmptyText(L.AU_PICK_EMPTY)
        self.list:SetRows(rows)
    end
    function d:Pick(m)
        self.pick, self.export = m, nil
        self.name:SetText(m and m.id:gsub("|", "||") or L.AU_PICK_NONE)
        self.info:SetText(""); self.warn:SetText("")
        if m then
            local x_, why = Auras.Export(m.id)
            self.export = x_
            if x_ then
                self.info:SetText((m.group and L.AU_N_AURAS:format(m.n) .. " · " or "")
                    .. L.AU_INFO:format(Auras.SizeText(x_.size), Auras.TimeText(x_.size)) .. (x_.code and " · " .. L.AU_CODE or ""))
                local e = Auras.Entry(m.id)
                if e and not e.del then
                    self.warn:SetText(L.AU_IS_SHARED)
                    if self.note:GetText() == "" then self.note:SetText(e.note or "") end
                    self.whoValue = e.who
                end
            else self.warn:SetText(why) end
        end
        self.ok:SetEnabled(self.export ~= nil); self.ok:SetAlpha(self.export and 1 or 0.4)
        self.who:Refresh()
        self.list:Draw()
    end
    d:Hide()
    return d
end
function Auras.ShowShare()
    if not Auras.MayShare() then ns.Print(L.AU_ERR_OFFICER); return end
    if not Auras.HasFA() then ns.Print(L.AU_NO_FA); return end
    local d = dialog or createDialog()
    d.mine = Auras.Mine()
    d.whoValue = nil
    d.search:SetText(""); d.note:SetText("")
    d:Fill(); d:Pick(nil)
    d:Show(); d:Raise()
    UI.Motion.Open(d)
end

-- a player of the guild who may share as well
function Auras.PickPlayer(anchor)
    if not Auras.MayAllow() then ns.Print(L.AU_MAY_LOCK); return end
    UI.SearchMenu(anchor, { width = 300, placeholder = L.AU_MAY_SEARCH, hint = L.AU_MAY_KEYS,
        build = function(q)
            local out = {}
            q = (q or ""):lower()
            for _, k in ipairs(ns.Guild.order) do
                local m = ns.Guild.members[k]
                if m and not Auras.IsSharer(k) and (q == "" or k:lower():find(q, 1, true)) then
                    out[#out + 1] = { value = k, text = ns.ColorName(Names.Display(k), m.class), right = Theme.HexColor("muted", m.rank or "") }
                end
            end
            table.sort(out, function(a, b) return a.value < b.value end)
            return out
        end,
        onPick = function(k) Auras.Allow(k, true) end })
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
UI.AddPage("auras", L.PAGE_AURAS, 49, function(root, page)
    local main, tabs = UI.PageWithSettings(root, page, L.AU_TAB, function(form)
        local s = form:Section(L.AU_SEC)
        s:Toggle(L.AU_OPT_TOAST, function() return Auras.Settings().toast end, function(v) Auras.Settings().toast = v end, { tip = L.AU_OPT_TOAST_TIP })
        s:Toggle(L.AU_OPT_OFFER, function() return Auras.Settings().offer end, function(v) Auras.Settings().offer = v end, { tip = L.AU_OPT_OFFER_TIP })
        s:Note(L.AU_NOTE_HOW, { height = 34 })
        local may = form:Section(L.AU_SEC_MAY, { locked = function() return not Auras.MayAllow() end, lockTip = L.AU_MAY_LOCK })
        may:Note(L.AU_MAY_NOTE)
        local list = UI.List(root, { rowHeight = 28, noSort = true, columns = {
            { key = "name", title = L.AU_COL_PLAYER, flex = true, minWidth = 120, text = function(k)
                local m = ns.Guild.Find(k)
                return m and ns.ColorName(Names.Display(k), m.class) or Theme.HexColor("muted", Names.Display(k)) end },
            { key = "rank", title = L.AU_COL_RANK, width = 140, text = function(k)
                local m = ns.Guild.Find(k)
                return Theme.HexColor("muted", m and (m.rank or "") or L.AU_MAY_LEFT) end },
            { key = "x", title = "", width = 30, iconRowSize = 14, iconRow = function() return Auras.MayAllow() and { { glyph = "x", role = "textDim" } } or nil end,
              text = function() return "" end, tip = function() if Auras.MayAllow() then return L.AU_MAY_REMOVE end end,
              onClick = function(k) if Auras.MayAllow() then Auras.Allow(k, false) end end },
        } })
        page.may = list
        may:Custom(list, 150)
        may:Buttons({ { L.AU_MAY_ADD, function() Auras.PickPlayer(page.mayAdd) end, width = 140, icon = "user-plus" } })
        function page.DrawMay()
            list:SetEmptyText(L.AU_MAY_NONE)
            local rows = {}
            for _, k in ipairs(Auras.Allowed().l) do rows[#rows + 1] = k end
            table.sort(rows)
            list:SetRows(rows)
        end
        page.mayAdd = list
        page.DrawMay()
        local t = form:Section(L.AU_SEC_TEST)
        t:Buttons({ { L.AU_TEST, function() Auras.Test() end, width = 120, icon = "sparkles" },
            { L.AU_IT, function() Auras.ImportTest() end, width = 130, icon = "check" } })
        t:Note(L.AU_TEST_NOTE_FORM, { height = 34 })
    end)
    page.filter = "all"
    page.pick = UI.Segmented(main, 230, { { value = "all", text = L.AU_FILTER_ALL }, { value = "new", text = L.AU_FILTER_NEW } },
        function() return page.filter end, function(v) page.filter = v; page.Draw() end)
    page.pick:SetPoint("TOPLEFT", 0, 0)
    page.search = UI.EditBox(main, 210, 26, L.AU_SEARCH); page.search:SetPoint("LEFT", page.pick, "RIGHT", 10, 0)
    page.search.onChange = function() page.Draw() end
    page.add = UI.Button(main, L.AU_ADD, 150, 28, Auras.ShowShare, "plus")
    page.add.tip = { L.AU_ADD_TIP }
    UI.AccentButton(page.add); page.add:SetPoint("TOPRIGHT", 0, 0)
    page.endTest = UI.Button(main, L.AU_TEST_END, 100, 28, function() Auras.EndTest() end, "x")
    page.endTest:SetPoint("RIGHT", page.add, "LEFT", -8, 0)
    page.warn = UI.Text(main, 12, "warn"); page.warn:SetPoint("TOPLEFT", 0, -38); page.warn:SetPoint("TOPRIGHT", 0, -38); page.warn:SetWordWrap(false)
    page.warn:SetText(L.AU_NO_FA)

    local function act(e)
        local st = Auras.State(e)
        if st == "ask" or st == "load" or st == "wait" then return nil end
        if not Auras.HasText(e) then
            if Auras.Comes(e) then return nil end
            return L.AU_ACT_GET, "get"
        end
        return st == "got" and L.AU_ACT_AGAIN or st == "update" and L.AU_ACT_UPDATE or L.AU_ACT_IMPORT, "import"
    end
    page.table = UI.List(main, { rowHeight = 40, noSort = true, cellTips = true, fairFlex = true, columns = {
        { key = "name", title = L.AU_COL_NAME, flex = 2, minWidth = 264, wrap = true, iconSize = 26, iconSet = function(tex, e) Auras.SetIcon(tex, e.icon); return true end,
          text = function(e)
            local more = (e.n > 1 and L.AU_N_AURAS:format(e.n) or "") .. (e.code and (e.n > 1 and " · " or "") .. L.AU_CODE or "")
            -- (the name has the first line for itself)
            local room = 44 - #more - (e.via and #L.AU_VIA + 3 or 0)
            local second = {}
            if e.via then second[1] = Theme.HexColor("warn", L.AU_VIA) end
            if more ~= "" then second[#second + 1] = Theme.HexColor("muted", more) end
            if e.note and room > 10 then second[#second + 1] = Theme.HexColor("textDim", short(e.note, room)) end
            return Theme.HexColor("text", e.id) .. (#second > 0 and "\n" .. table.concat(second, Theme.HexColor("muted", " · ")) or "")
          end, tip = function(e) return e.id, lines { e.note or false, e.n > 1 and L.AU_N_AURAS:format(e.n) or false, e.code and L.AU_CODE_TIP or false, e.via and L.AU_VIA_TIP:format(Names.Display(e.via)) or false,
                Auras.MissingAddon(e.icon) and L.AU_ICON_TIP:format(Auras.MissingAddon(e.icon)) or nil } end },
        { key = "ver", title = L.AU_COL_VER, width = 66, text = function(e)
            return Theme.HexColor(Auras.NewerHere(e) and "warn" or "text", Auras.VersionText(e) or "–") end,
          tip = function(e)
            local v = Auras.NewerHere(e)
            if v then return L.AU_COL_VER, { L.AU_VER_NEWER:format(v), L.AU_REFRESH_TIP } end
          end },
        { key = "own", title = L.AU_COL_OWN, width = 92, text = function(e)
            local v, d = Auras.OwnVersion(e)
            return Theme.HexColor(not v and "muted" or d and d < 0 and "bad" or d and d > 0 and "good" or "text", v or v == false and L.AU_OWN_UNKNOWN or "–") end,
          tip = function(e)
            local v, d = Auras.OwnVersion(e)
            if not v then return L.AU_COL_OWN, { v == false and L.AU_OWN_UNKNOWN_TIP or L.AU_OWN_NONE } end
            if d and d < 0 then return L.AU_COL_OWN, { L.AU_OWN_OLD:format(v, Auras.VersionText(e) or "?") } end
          end },
        { key = "who", title = L.AU_COL_FOR, width = 78, optional = 2, text = function(e) return className(e.who) end },
        { key = "by", title = L.AU_COL_BY, width = 130, optional = 1, wrap = true, text = function(e)
            return Names.Display(e.by or "?") .. "\n" .. Theme.HexColor("muted", ns.Ago(e.t)) end },
        { key = "size", title = L.AU_COL_SIZE, width = 58, optional = 3, text = function(e) return Theme.HexColor("textDim", Auras.SizeText(e.size)) end },
        { key = "state", title = L.AU_COL_STATE, width = 98, text = function(e)
            local st, pct = Auras.State(e)
            local d = STATE[st]
            return Theme.HexColor(d[2], st == "load" and L[d[1]]:format(pct) or L[d[1]] .. (st == "wait" and pct and "  " .. pct .. "%" or ""))
        end, tip = function(e) if Auras.State(e) == "wait" then return L.AU_ST_WAIT, { L.AU_WAIT_TIP } end end },
        { key = "act", title = "", width = 104, button = function(e)
            -- filled: import or update it now; accent edge: load it first; grey: nothing to do here
            local t, k = act(e)
            if not t then return nil end
            local st = Auras.State(e)
            local idle = not Auras.HasFA() or st == "got" or st == "gone"
            return t, not idle and (k == "import" and "filled" or "accent") or nil
        end, tip = function(e)
            local t, k = act(e)
            if t then return t, { k == "get" and L.AU_GET_TIP:format(Auras.TimeText(e.size)) or Auras.HasFA() and L.AU_IMPORT_TIP or L.AU_NO_FA } end
        end, onClick = function(e)
            local _, k = act(e)
            if k == "get" then Auras.Get(e) elseif k == "import" then Auras.Import(e) end
        end },
        { key = "renew", title = "", width = 30, iconRowSize = 15, iconRow = function(e)
            return Auras.CanRenew(e) and { { glyph = "rotate-ccw", role = Auras.NewerHere(e) and "accent" or "textDim" } } or nil
        end, text = function() return "" end, tip = function(e) if Auras.CanRenew(e) then return L.AU_ACT_REFRESH, { L.AU_REFRESH_TIP } end end,
          onClick = function(e) if Auras.CanRenew(e) then Auras.ShareAgain(e) end end },
        { key = "del", title = "", width = 30, iconRowSize = 15, iconRow = function()
            return Auras.MayShare() and { { glyph = "trash-2", role = "textDim" } } or nil
        end, text = function() return "" end, tip = function() if Auras.MayShare() then return L.AU_ACT_REMOVE end end,
          onClick = function(e)
            if not Auras.MayShare() then return end
            UI.Confirm({ title = L.AU_ACT_REMOVE, text = L.AU_REMOVE_ASK:format(e.id), confirmText = L.AU_ACT_REMOVE, onConfirm = function() Auras.Remove(e) end })
          end },
    } })
    page.table:SetPoint("BOTTOMRIGHT", 0, 22)
    local foot = UI.Text(main, 11, "muted"); foot:SetPoint("BOTTOMLEFT", 0, 4); foot:SetText(L.AU_FOOT)

    function page.Draw()
        local q, rows, all = (page.search:GetText() or ""):lower(), {}, Auras.List()
        for _, e in ipairs(all) do
            local st = Auras.State(e)
            local fits = page.filter == "all" or (st ~= "got" and st ~= "gone" and Auras.ForMe(e))
            if fits and (q == "" or (e.id .. " " .. (e.note or "")):lower():find(q, 1, true)) then rows[#rows + 1] = e end
        end
        page.pick:Refresh()
        page.add:SetShown(Auras.MayShare() and Auras.HasFA())
        page.endTest:SetShown(Auras.testing == true)
        local fa = Auras.HasFA()
        page.warn:SetShown(not fa)
        page.table:SetPoint("TOPLEFT", 0, fa and -40 or -60)
        page.table:SetEmptyText(#all == 0 and L.AU_EMPTY or L.AU_EMPTY_FILTER, #all == 0 and L.AU_EMPTY_HINT or nil, "sparkles")
        page.table:SetRows(rows)
        if page.DrawMay then page.DrawMay() end
    end
    root:HookScript("OnHide", function() if dialog then dialog:Hide() end end)
    page.OnShow = function() page.Draw(); Auras.Look() end
    ns.On("LG_AURAS", function() if root:IsVisible() then page.Draw() end end)
    page.tabs = tabs
    tabs.Finish()
end, { section = "raid", icon = "lg-auras", module = "auras", badge = function()
    local n = Auras.NewCount()
    return n > 0 and tostring(n) or nil
end })
-- the number at the page's entry
local shown
ns.On("LG_AURAS", function()
    ns.Debounce("auras-badge", 0.5, function()
        local n = Auras.NewCount()
        if n ~= shown then shown = n; ns.Window.BuildNav() end
    end)
end)
