-- Small loot council windows: you won an item (open the trade), loot about to
-- leave its trade window, how loot is handed out tonight (raid leader), the
-- council notes about a player and the addon versions in the raid.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

local A = {}
ns.CouncilAlerts = A
local HEAD_H, PAD = 44, 16

local function qualityHex(s)
    local info = Items.Info(s)
    local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    return c and ns.QHex(c) or "|cffffffff", info
end
local function itemName(s)
    local hex, info = qualityHex(s)
    return hex .. (info and info.name or L.LOADING) .. "|r"
end
local function who(key, name)
    local g = key and ns.Guild.Find(key)
    return ns.ColorName(g and g.name or name or Names.Display(key or "?"), g and g.class)
end
local function firstName(key)
    return (Names.Display(key or "") or ""):match("^(%S+)") or Names.Display(key or "")
end

-- a small window: icon + title in the head, close, a line under the head
local windows = {}
local function window(key, w, title, icon, iconRole)
    local f = UI.Panel(UIParent, "bg", "border")
    f:SetSize(w, 200)
    f.lgTitleH = HEAD_H
    UI.Float(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local x = 20
    if icon then
        f.icon = UI.Icon(f, icon, 16, iconRole or "text")
        f.icon:SetPoint("TOPLEFT", 18, -14)
        x = 44
    end
    f.title = UI.Text(f, 15, "text", nil, nil, true)
    f.title:SetPoint("TOPLEFT", x, -14)
    f.title:SetText(title)
    f.sub = UI.Text(f, 11, "textDim")
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
    UI.CloseX(f, nil, 18, -12, -13)
    if f.moreX then f.moreX:Hide() end
    f.rule = UI.Fill(f, "borderDim", "ARTWORK")
    ns.UI.Hair(f.rule)
    f.rule:SetPoint("TOPLEFT", 0, -HEAD_H); f.rule:SetPoint("TOPRIGHT", 0, -HEAD_H)
    if not A.previewing then UI.RememberPosition(f, "lcAlert:" .. key, { "TOP", "TOP", 0, -170 }) end
    windows[key] = f
    return f
end
A.windows = windows

-- a row box: item icon, name, a line below, a value on the right
local function itemBox(parent)
    local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(b, 3, true)
    UI.Skin(b, "row", "row")
    b:SetHeight(40)
    b.icon = UI.ItemIcon(b, 30)
    b.icon:SetPoint("LEFT", 6, 0)
    b.name = UI.Text(b, 12, "text", nil, nil, true)
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, -1)
    b.name:SetHeight(15); b.name:SetWordWrap(false)
    b.line = UI.Text(b, 10.5, "textDim")
    b.line:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, -18)
    b.line:SetPoint("RIGHT", -60, 0); b.line:SetWordWrap(false); b.line:SetHeight(13)
    b.value = UI.Text(b, 12, "warn", "RIGHT", nil, true)
    b.value:SetPoint("RIGHT", -12, 0)
    b.name:SetPoint("RIGHT", b.value, "LEFT", -8, 0)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self) if self.s then Items.ShowTooltip(self, self.s) end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

---------------------------------------------------------------------------
-- You won an item: open the trade with the loot master, or later
---------------------------------------------------------------------------
function A.Winner(s, i, extra, test)
    extra = extra or {}
    local f = windows.winner or window("winner", 380, L.LCW_TITLE)
    if not f.item then
        f.item = UI.ItemIcon(f, 44)
        f.item:SetPoint("TOPLEFT", PAD, -HEAD_H - 14)
        f.name = UI.Text(f, 14, "text", nil, nil, true)
        f.name:SetPoint("TOPLEFT", f.item, "TOPRIGHT", 12, -4)
        f.name:SetPoint("RIGHT", -PAD, 0)
        f.name:SetHeight(18); f.name:SetWordWrap(false)
        f.from = UI.Text(f, 11, "textDim")
        f.from:SetPoint("TOPLEFT", f.item, "TOPRIGHT", 12, -26)
        f.box = CreateFrame("Frame", nil, f, "BackdropTemplate")
        UI.Round(f.box, 3, true)
        UI.Skin(f.box, "row", "borderDim")
        f.box:SetHeight(32)
        f.box:SetPoint("TOPLEFT", PAD, -HEAD_H - 70)
        f.box:SetPoint("TOPRIGHT", -PAD, -HEAD_H - 70)
        f.box.icon = UI.Icon(f.box, "clock", 12, "textDim")
        f.box.icon:SetPoint("LEFT", 12, 0)
        f.box.text = UI.Text(f.box, 11, "text")
        f.box.text:SetPoint("LEFT", f.box.icon, "RIGHT", 10, 0)
        f.box.text:SetPoint("RIGHT", -10, 0)
        f.later = UI.Button(f, L.LCW_LATER, 70, 28, function() f:Hide() end)
        f.later:SetPoint("TOPRIGHT", f.box, "BOTTOMRIGHT", 0, -10)
        f.trade = UI.Button(f, "", 100, 28, function()
            local unit = f.ml and ns.UnitForKey(f.ml)
            if unit and InitiateTrade then ns.Call(InitiateTrade, unit) end
            f:Hide()
        end, "arrow-left-right")
        UI.AccentButton(f.trade)
        f.trade:SetPoint("TOPLEFT", f.box, "BOTTOMLEFT", 0, -10)
        f.trade:SetPoint("RIGHT", f.later, "LEFT", -8, 0)
    end
    local item = s and s.items[i]
    if not item then return end
    f.ml = s.ml
    local mlName = Council.MLName and Council.MLName(s) or Names.Display(s.ml)
    f.sub:SetText(test and Theme.HexColor("warn", L.LC_TEST_TAG) or "")
    f.item:SetItem(item.s)
    f.name:SetText(itemName(item.s))
    local parts = { L.LCW_FROM:format(who(nil, mlName)) }
    if extra.response then parts[#parts + 1] = extra.response end
    if extra.votes and extra.votes > 0 then parts[#parts + 1] = L.LCW_VOTES:format(extra.votes) end
    f.from:SetText(table.concat(parts, " · "))
    local left = extra.left
    f.box.text:SetText(left and L.LCW_TRADE_WITHIN:format(Theme.HexColor("text", ns.CouncilTrade and ns.CouncilTrade.LeftText(left):gsub(" left$", "") or ns.Duration(left)))
        or L.LCW_TRADE_SOON)
    f.trade:SetText(L.LCW_OPEN_TRADE:format(firstName(mlName)))
    f:SetHeight(HEAD_H + 70 + 32 + 10 + 28 + 18)
    f:Show()
    if not test then if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960) end end
end

ns.On("LG_COUNCIL_WON", function(_, s, i, extra)
    if ns.Database.Settings().lcWinnerPopup == false then
        ns.UI.Toast(L.LC_YOU_WON, Items.Link(s.items[i].s), Items.Icon(s.items[i].s))
        return
    end
    A.Winner(s, i, extra, s.test)
end)

---------------------------------------------------------------------------
-- Loot leaves its trade window soon (loot master and council)
---------------------------------------------------------------------------
local EXP_STATE = { given = "LCE_GIVEN", voting = "LCE_VOTING", novote = "LCE_NOVOTE" }

-- the next in line for an item given to `winner` in the running session: the most
-- votes among the others who wanted it (not pass, not removed)
function A.NextInLine(itemString, winner)
    local s = Council.session
    if not s or s.ended then return nil end
    for i, item in ipairs(s.items) do
        if item.s == itemString and item.awarded and Names.Same(item.awarded, winner) then
            local best, bestV
            for key, c in pairs(s.cand[i] or {}) do
                local r = c.r
                if not Names.Same(key, winner) and not c.removed and r and r ~= "none" and r ~= "pass" and r ~= "autopass" then
                    local v = 0
                    for _ in pairs(s.votes[i] and s.votes[i][key] or {}) do v = v + 1 end
                    if not bestV or v > bestV then best, bestV = key, v end
                end
            end
            if best then return i, best, bestV end
        end
    end
end
function A.Expiry(list, holder, test)
    local f = windows.expiry or window("expiry", 420, L.LCE_TITLE, "triangle-alert", "warn")
    if not f.rows then
        f:SetBackdropBorderColor(Theme.Color("warn"))
        f.intro = UI.Text(f, 11, "textDim")
        f.intro:SetPoint("TOPLEFT", PAD, -HEAD_H - 14)
        f.intro:SetPoint("RIGHT", -PAD, 0)
        f.rows = {}
        f.vote = UI.Button(f, L.LCE_START_VOTE, 100, 30, function()
            for _, x in ipairs(f.list or {}) do
                if x.st == "novote" then table.insert(Council.pending, x.s) end
            end
            ns.Fire("LG_COUNCIL")
            f:Hide()
            ns.CouncilWindow.ShowQueue()
        end)
        UI.AccentButton(f.vote)
        f.nextBtn = UI.Button(f, "", 150, 30, function()
            if f.nextI and f.nextKey and ns.CouncilWindow and ns.CouncilWindow.ConfirmAward then
                ns.CouncilWindow.ConfirmAward(f.nextI, f.nextKey)
            end
        end)
        f.whisper = UI.Button(f, "", 110, 30, function()
            local key = f.whisperTo
            local g = key and ns.Guild.Find(key)
            if key and ChatFrame_SendTell then ChatFrame_SendTell(g and g.name or Names.Display(key)) end
        end)
    end
    f.list = list
    f.sub:SetText(test and Theme.HexColor("warn", L.LC_TEST_TAG) or "")
    f.intro:SetText(L.LCE_HOLDS:format(who(holder)))
    local y = -HEAD_H - 34
    local whisperTo
    for k = 1, math.min(5, #list) do
        local x = list[k]
        local b = f.rows[k] or itemBox(f)
        f.rows[k] = b
        b.s = x.s
        b.icon:SetItem(x.s)
        b.name:SetText(itemName(x.s))
        if x.st == "given" and x.to then
            b.line:SetText(L.LCE_GIVEN:format(who(x.to)))
            whisperTo = whisperTo or x.to
        else
            b.line:SetText(L[EXP_STATE[x.st] or "LCE_NOVOTE"])
        end
        local mins = math.max(1, math.ceil((x.left or 0) / 60))
        b.value:SetText(L.LCE_MIN:format(mins))
        b.value:SetTextColor(Theme.Color(mins < 15 and "bad" or "warn"))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", PAD, y); b:SetPoint("TOPRIGHT", -PAD, y)
        b:Show()
        y = y - 46
    end
    for k = math.min(5, #list) + 1, #f.rows do f.rows[k]:Hide() end
    f.whisperTo = whisperTo
    -- given, not picked up: give it to the next in line (the loot master only)
    local ni, nkey
    for _, x in ipairs(list) do
        if x.st == "given" and x.to and not ni and not test and Council.AmML(Council.session) then ni, nkey = A.NextInLine(x.s, x.to) end
    end
    f.nextI, f.nextKey = ni, nkey
    f.nextBtn:SetShown(ni ~= nil)
    if ni then
        f.nextBtn:SetText(L.LCE_NEXT:format(firstName(nkey)))
        f.nextBtn:ClearAllPoints()
        f.nextBtn:SetPoint("TOPLEFT", PAD, y - 6)
        y = y - 40
    end
    f.whisper:SetShown(whisperTo ~= nil)
    f.whisper:SetText(whisperTo and L.LCE_WHISPER:format(firstName(whisperTo)) or "")
    f.whisper:ClearAllPoints()
    f.whisper:SetPoint("TOPRIGHT", -PAD, y - 6)
    f.vote:ClearAllPoints()
    f.vote:SetPoint("TOPLEFT", PAD, y - 6)
    f.vote:SetPoint("RIGHT", whisperTo and f.whisper or f, whisperTo and "LEFT" or "RIGHT", whisperTo and -8 or -PAD, 0)
    local any = false
    for _, x in ipairs(list) do if x.st == "novote" then any = true end end
    f.vote:SetEnabled(any and (Council.MayStart() or test or false))
    f:SetHeight(-(y - 6) + 30 + PAD)
    f:Show()
    if not test then if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959) end end
end

---------------------------------------------------------------------------
-- Council notes about a player (council only, shared between members)
---------------------------------------------------------------------------
function A.Notes(key, name, test)
    local N = ns.CouncilNotes
    local f = windows.notes or window("notes", 340, L.LCN_TITLE, "pencil", "warn")
    if not f.cards then
        f.cards = {}
        f.input = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        UI.Round(f.input, 3)
        UI.Skin(f.input, "input", "border")
        f.input:SetMultiLine(true)
        f.input:SetMaxLetters(240)
        f.input:SetAutoFocus(false)
        f.input:SetTextInsets(10, 10, 8, 8)
        Theme.SetFont(f.input, Theme.Font(), Theme.FontSize(12), "")
        f.input:SetTextColor(Theme.Color("text"))
        f.input:SetHeight(62)
        f.input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        f.input.placeholder = UI.Text(f.input, 12, "muted")
        f.input.placeholder:SetPoint("TOPLEFT", 10, -9)
        f.input.placeholder:SetText(L.LCN_ADD)
        f.input:SetScript("OnTextChanged", function(self) self.placeholder:SetShown(self:GetText() == "") end)
        f.lock = UI.Icon(f, "lock", 11, "muted")
        f.hint = UI.Text(f, 10.5, "textDim")
        f.hint:SetWordWrap(true); f.hint:SetJustifyH("LEFT")
        f.hint:SetText(L.LCN_HINT)
        f.save = UI.Button(f, L.LCN_SAVE, 64, 26, function()
            local text = f.input:GetText()
            if f.editing then N.Edit(f.key, f.editing, text) else N.Add(f.key, text, f.test) end
            f.editing = nil
            f.input:SetText("")
            f.input:ClearFocus()
            A.Notes(f.key, f.name, f.test)
        end)
        UI.AccentButton(f.save)
    end
    f.key, f.name, f.test = key, name, test
    f.sub:SetText(who(key, name))
    local y = -HEAD_H - 12
    local list = N.For(key)
    for k = 1, math.min(5, #list) do
        local n = list[k]
        local c = f.cards[k]
        if not c then
            c = CreateFrame("Frame", nil, f, "BackdropTemplate")
            UI.Round(c, 3, true)
            UI.Skin(c, "row", "borderDim")
            c.text = UI.Text(c, 12, "text")
            c.text:SetPoint("TOPLEFT", 12, -10); c.text:SetPoint("TOPRIGHT", -12, -10)
            c.text:SetWordWrap(true); c.text:SetJustifyH("LEFT")
            c.by = UI.Text(c, 10.5, "textDim")
            c.by:SetPoint("TOPLEFT", c.text, "BOTTOMLEFT", 0, -5)
            c.del = UI.IconButton(c, "trash-2", 18, function() N.Delete(f.key, c.id); A.Notes(f.key, f.name, f.test) end, true)
            c.del:SetPoint("BOTTOMRIGHT", -8, 6)
            c.edit = UI.IconButton(c, "pencil", 18, function()
                f.editing = c.id
                f.input:SetText(c.raw or "")
                f.input:SetFocus()
            end)
            c.edit:SetPoint("RIGHT", c.del, "LEFT", -4, 0)
            f.cards[k] = c
        end
        c.id, c.raw = n.id, n.x
        c.text:SetText(n.x or "")
        c.by:SetText(who(n.by) .. Theme.HexColor("muted", " · " .. date("%d %b", n.t or 0)))
        local mine = Names.Same(n.by or "", Names.Me())
        c.edit:SetShown(mine)
        c.del:SetShown(N.CanDelete(n))
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", PAD, y); c:SetPoint("TOPRIGHT", -PAD, y)
        c:SetWidth(340 - 2 * PAD)
        local h = math.ceil((c.text:GetStringHeight() or 14) + 42)
        c:SetHeight(h)
        c:Show()
        y = y - h - 8
    end
    for k = math.min(5, #list) + 1, #f.cards do f.cards[k]:Hide() end
    if not f.none then
        f.none = UI.Text(f, 11, "muted")
        f.none:SetText(L.LCH_NO_NOTES_SHORT)
    end
    f.none:SetShown(#list == 0)
    if #list == 0 then
        f.none:ClearAllPoints(); f.none:SetPoint("TOPLEFT", PAD, y)
        y = y - 22
    end
    f.input:ClearAllPoints()
    f.input:SetPoint("TOPLEFT", PAD, y); f.input:SetPoint("TOPRIGHT", -PAD, y)
    f.input:SetHeight(50)
    y = y - 50 - 10
    f.save:ClearAllPoints(); f.save:SetPoint("TOPRIGHT", -PAD, y)
    f.lock:ClearAllPoints(); f.lock:SetPoint("TOPLEFT", PAD, y - 7)
    f.hint:ClearAllPoints(); f.hint:SetPoint("TOPLEFT", PAD + 18, y - 2)
    f.hint:SetWidth(340 - 2 * PAD - 18 - 64 - 10)
    f:SetHeight(-y + 26 + PAD)
    f:Show()
end

---------------------------------------------------------------------------
-- Correct an entry of the loot history: who got it, with which answer
---------------------------------------------------------------------------
local EDIT_W, EDIT_ROWS = 340, 8
-- who it can be: the group, whoever won something that evening, then the guild
local function editChoices(r, query)
    local out, seen = {}, {}
    query = (query or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local q = query:lower()
    local function add(key, name)
        local g = key and ns.Guild.Find(key)
        key = g and g.key or key
        if not key or seen[key] or #out >= EDIT_ROWS then return end
        name = g and g.name or name or Names.Display(key)
        if q ~= "" and not name:lower():find(q, 1, true) then return end
        seen[key] = true
        out[#out + 1] = { key = key, name = name }
    end
    if q == "" then add(r.to) end
    for _, key, name in ns.GroupUnits() do add(key, name) end
    for _, x in ipairs(Council.AllRecords and Council.AllRecords() or {}) do
        if x.to and Council.EveningKey(x.t) == Council.EveningKey(r.t) then add(x.to) end
    end
    local rest = {}
    for key, m in pairs(ns.Guild.members or {}) do rest[#rest + 1] = { key = key, name = m.name or key, on = m.online and 1 or 0 } end
    table.sort(rest, function(a, b) if a.on ~= b.on then return a.on > b.on end return a.name < b.name end)
    for _, m in ipairs(rest) do add(m.key, m.name) end
    -- a player from outside: the name as typed
    if #out == 0 and #query >= 2 then
        local key = Names.Key(query)
        if key then out[1] = { key = key, name = query, other = true } end
    end
    return out
end
A.EditChoices = editChoices
-- the answers: the buttons of every item type, then the reasons (Disenchant …)
local function editAnswers(r)
    local cfg, out, seen = Council.Config(), {}, {}
    local function add(k, t)
        if k and k ~= "" and t and not seen[k] and k ~= "pass" then seen[k] = true; out[#out + 1] = { value = k, text = t } end
    end
    for _, x in ipairs(cfg.responses or {}) do add(x.k, x.t) end
    for _, ty in ipairs(Council.ITEM_TYPES) do
        for _, x in ipairs(type(cfg.sets[ty]) == "table" and cfg.sets[ty] or {}) do add(x.k, x.t) end
    end
    for _, text in ipairs(cfg.reasons or {}) do add("reason:" .. text, text) end
    add(r.rk, r.r)
    return out
end

function A.EditAward(r)
    if not r or not Council.CanDeleteRecord(r) then return end
    local f = windows.edit or window("edit", EDIT_W, L.LCH_EDIT, "pencil", "accent")
    if not f.rows then
        f.rows = {}
        f.item = UI.Text(f, 12.5, "text", nil, nil, true)
        f.item:SetPoint("TOPLEFT", PAD, -HEAD_H - 12); f.item:SetPoint("TOPRIGHT", -PAD, -HEAD_H - 12)
        f.item:SetWordWrap(false)
        f.when = UI.Text(f, 11, "textDim")
        f.when:SetPoint("TOPLEFT", PAD, -HEAD_H - 30)
        f.whoCap = UI.Text(f, 10, "textDim", nil, nil, true)
        f.whoCap:SetPoint("TOPLEFT", PAD, -HEAD_H - 54)
        f.whoCap:SetText(ns.Upper(L.LCH_EDIT_WHO))
        f.search = UI.EditBox(f, EDIT_W - 2 * PAD, 26, L.LCH_EDIT_SEARCH)
        f.search:SetPoint("TOPLEFT", PAD, -HEAD_H - 70)
        f.search.onChange = function() f.Fill() end
        for k = 1, EDIT_ROWS do
            local b = CreateFrame("Button", nil, f)
            b:SetSize(EDIT_W - 2 * PAD, 22)
            b:SetPoint("TOPLEFT", PAD, -HEAD_H - 102 - (k - 1) * 22)
            b.sel = UI.Fill(b, "accent", "BACKGROUND"); b.sel:SetAllPoints(); b.sel:SetAlpha(0.18)
            b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
            b.text = UI.Text(b, 12, "text")
            b.text:SetPoint("LEFT", 8, 0); b.text:SetPoint("RIGHT", -8, 0)
            b.text:SetWordWrap(false)
            b:SetScript("OnClick", function(self) f.to = self.key; f.Fill() end)
            f.rows[k] = b
        end
        local y = -HEAD_H - 102 - EDIT_ROWS * 22 - 12
        f.ansCap = UI.Text(f, 10, "textDim", nil, nil, true)
        f.ansCap:SetPoint("TOPLEFT", PAD, y)
        f.ansCap:SetText(ns.Upper(L.LCH_EDIT_ANSWER))
        f.answer = UI.Dropdown(f, EDIT_W - 2 * PAD, function() return f.r and editAnswers(f.r) or {} end,
            function() return f.rk end, function(v) f.rk = v; f.Fill() end)
        f.answer:SetPoint("TOPLEFT", PAD, y - 16)
        f.hint = UI.Text(f, 10.5, "textDim")
        f.hint:SetPoint("TOPLEFT", PAD, y - 54)
        f.hint:SetWidth(EDIT_W - 2 * PAD - 90)
        f.hint:SetWordWrap(true); f.hint:SetJustifyH("LEFT")
        f.hint:SetText(L.LCH_EDIT_TIP)
        f.save = UI.Button(f, L.LCH_EDIT_SAVE, 76, 26, function()
            local rec = f.r
            if rec and Council.EditRecord(rec, f.to, f.rk) then
                ns.Print(L.LCH_EDIT_DONE:format(Items.Link(rec.i) or "?", who(rec.to), rec.r or "–"))
            end
            f:Hide()
        end)
        UI.AccentButton(f.save)
        f.save:SetPoint("TOPRIGHT", -PAD, y - 54)
        f:SetHeight(-(y - 54) + 48 + PAD)
        function f.Fill()
            local list = editChoices(f.r, f.search:GetText())
            for k, b in ipairs(f.rows) do
                local x = list[k]
                b:SetShown(x ~= nil)
                b.key = x and x.key
                if x then
                    b.text:SetText(x.other and L.LCH_EDIT_OTHER:format(x.name) or who(x.key, x.name))
                    b.sel:SetShown(Names.Same(x.key, f.to or ""))
                end
            end
            f.sub:SetText(f.to and Theme.HexColor("muted", "→ ") .. who(f.to) or "")
            f.save:SetEnabled(not Names.Same(f.to or "", f.r.to or "") or f.rk ~= f.r.rk)
        end
    end
    f.r, f.to, f.rk = r, r.to, r.rk
    f.item:SetText(itemName(r.i))
    f.when:SetText(date("%a %d %b %H:%M", r.t or 0) .. (r.b and (" · " .. tostring(r.b)) or ""))
    f.search:SetText("")
    f.answer:Refresh()
    f.Fill()
    f:Show()
end

---------------------------------------------------------------------------
-- Addon versions in the raid
---------------------------------------------------------------------------
function A.Versions(test)
    local f = windows.versions or window("versions", 340, L.LCV_TITLE)
    if not f.rows then
        f.rows = {}
        f.count = CreateFrame("Frame", nil, f, "BackdropTemplate")
        UI.Round(f.count, 3, true)
        UI.Skin(f.count, "row", "row")
        f.count:SetSize(54, 22)
        f.count:SetPoint("TOPRIGHT", -58, -12)
        f.count.text = UI.Text(f.count, 11, "textDim", "CENTER", nil, true)
        f.count.text:SetPoint("CENTER")
        f.whisper = UI.Button(f, "", 100, 26, function()
            ns.CouncilMode.WhisperOutdated(f.test)
        end)
        f.empty = UI.Text(f, 11.5, "good")
        f.empty:SetText(L.LCV_ALL_CURRENT)
    end
    f.test = test
    local v = ns.CouncilMode.Versions(test)
    f.count.text:SetText(("%d / %d"):format(v.current, #v.all))
    f.sub:SetText(test and Theme.HexColor("warn", L.LC_TEST_TAG) or "")
    local y = -HEAD_H - 10
    local rows = {}
    for _, r in ipairs(v.older) do rows[#rows + 1] = r end
    for _, r in ipairs(v.missing) do rows[#rows + 1] = r end
    for k = 1, math.min(12, #rows) do
        local r = rows[k]
        local line = f.rows[k]
        if not line then
            line = CreateFrame("Frame", nil, f)
            line:SetHeight(24)
            line.name = UI.Text(line, 12, "text", nil, nil, true)
            line.name:SetPoint("LEFT", 0, 0)
            line.v = UI.Text(line, 12, "warn", "RIGHT")
            line.v:SetPoint("RIGHT", 0, 0)
            f.rows[k] = line
        end
        line.name:SetText(ns.ColorName(Names.Display(r.name), r.class))
        line.v:SetText(r.v and ("v" .. r.v) or L.LCV_NO_ADDON)
        line.v:SetTextColor(Theme.Color(r.v and "warn" or "bad"))
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", PAD, y); line:SetPoint("TOPRIGHT", -PAD, y)
        line:Show()
        y = y - 24
    end
    for k = math.min(12, #rows) + 1, #f.rows do f.rows[k]:Hide() end
    f.empty:SetShown(#rows == 0)
    f.empty:ClearAllPoints(); f.empty:SetPoint("TOPLEFT", PAD, y - 4)
    if #rows == 0 then y = y - 26 end
    f.whisper:SetShown(#rows > 0)
    f.whisper:SetText(#rows == 3 and L.LCV_WHISPER_THREE or L.LCV_WHISPER_N:format(#rows))
    f.whisper:ClearAllPoints()
    f.whisper:SetPoint("TOPLEFT", PAD, y - 6); f.whisper:SetPoint("TOPRIGHT", -PAD, y - 6)
    f:SetHeight(-(y - 6) + (#rows > 0 and 26 or 0) + PAD)
    f:Show()
end

-- test data of each window (Test tab)
-- a window as a preview (settings): its own instance, filled with the test data
-- of A.Test – PaintPreview fills it again with the current settings
local PREVIEW_KEY = { winner = "winner", expiry = "expiry", versions = "versions" }
function A.PaintPreview(which, pv)
    local key = PREVIEW_KEY[which]
    local saved = windows[key]
    windows[key], A.previewing = pv, true
    local ok, err = pcall(A.Test, which)
    local made = windows[key]
    windows[key], A.previewing = saved, false
    if not ok then error(err) end
    return made
end
function A.Preview(which, parent)
    local pv = A.PaintPreview(which, nil)
    pv:SetParent(parent)
    pv:ClearAllPoints()
    pv:SetPoint("TOP", parent, "TOP", 0, 0)
    pv:EnableMouse(false)
    return pv
end

function A.Test(which)
    if which == "winner" then
        local s = { ml = Names.Key("Benny Blaster"), items = { { s = Council.TestItems()[1] } }, test = true }
        A.Winner(s, 1, { left = 72 * 60, response = "BiS", votes = 2 }, true)
    elseif which == "expiry" then
        A.Expiry({
            { s = Council.TestItems()[1] or "item:17068", left = 12 * 60, st = "given", to = Names.Key("Ali Frost") },
            { s = Council.TestItems()[2] or "item:17068", left = 18 * 60, st = "voting" },
            { s = Council.TestItems()[3] or "item:17068", left = 19 * 60, st = "novote" },
        }, Names.Key("Benny Blaster"), true)
    elseif which == "versions" then
        if #(Council.testFakes or {}) == 0 then
            for f = 1, 19 do
                local name = Council.TEST_NAMES[f]
                Council.testFakes[f] = { key = Names.Key(name), name = name, class = Council.TEST_CLASSES[(f - 1) % 9 + 1] }
            end
        end
        A.Versions(true)
    end
end
