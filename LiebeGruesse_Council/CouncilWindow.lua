-- Council window: the items on the left (least trade time first), the players
-- of the chosen item in two groups (not answered yet on top, then answered),
-- a Vote button on every row, the award at the bottom – after an award the
-- window jumps to the next item nobody got yet.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

local CouncilWindow = {}
ns.CouncilWindow = CouncilWindow

local frame, list
local state = { item = 1, selected = nil, prep = false }
local previewing   -- building / drawing the preview instance of the settings
local NAV_W, HEAD_H, BAND_H = 216, 40, 44

local function voteCount(s, i, key)
    local n = 0
    for _ in pairs(s.votes[i] and s.votes[i][key] or {}) do n = n + 1 end
    return n
end

local function myVote(s, i, key)
    return s.votes[i] and s.votes[i][key] and s.votes[i][key][Names.Me()] or false
end

local function filter()
    local st = ns.Database.Settings()
    st.lcFilter = st.lcFilter or { pass = false, waiting = true, removed = true }
    return st.lcFilter
end

local function qualityHex(s)
    local info = Items.Info(s)
    local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    return c and ns.QHex(c) or "|cffffffff", info
end

-- "0:12 h" (red under 15 minutes)
local function leftText(sec, plain)
    if not sec then return nil end
    local t = ("%d:%02d h"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60))
    if plain then return t end
    return Theme.HexColor(sec < 900 and "bad" or "textDim", t)
end

-- "Two-hand sword", "Neck", "Tier token · Warrior, Rogue"
local function kindText(s)
    local info = Items.Info(s)
    local item = Council.session and Council.session.items[state.item]
    if item and item.ty == "token" then
        local cls = Council.ClassNames(s)
        return L.LCX_TOKEN .. (cls and (" · " .. cls) or "")
    end
    local slot = info and info.equipLoc and _G[info.equipLoc] or ""
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, itemType, subType, _, _, classID = ns.Call(instant, s)
    if classID == 2 and type(subType) == "string" and subType ~= "" then
        if slot ~= "" and slot ~= subType then return slot .. " " .. subType:lower() end
        return subType
    end
    if slot == "" and type(itemType) == "string" then slot = itemType end
    return slot
end

-- the players of the item shown: not answered yet (top until the item is given),
-- answered, then the ones who passed (folded)
local function rows()
    local s = Council.session
    local result = {}
    if not s or not s.items[state.item] then return result end
    local i = state.item
    local item = s.items[i]
    local f = filter()
    local seen, waiting, answered, passed = {}, {}, {}, {}
    local nPass, nAuto = 0, 0
    for key, c in pairs(s.cand[i]) do
        seen[key] = true
        local info, order = Council.ResponseInfo(c.r, s)
        local row = { key = key, c = c, info = info, order = order, votes = voteCount(s, i, key) }
        if ns.Bis and ns.Bis.HasData() then row.ev = ns.Bis.Candidate(s, i, key, c) end
        if c.r == "pass" or c.r == "autopass" then
            if c.r == "pass" then nPass = nPass + 1 else nAuto = nAuto + 1 end
            passed[#passed + 1] = row
        elseif not (c.removed and not f.removed) then
            if c.removed then row.order = row.order + 200 end
            answered[#answered + 1] = row
        end
    end
    local function waitRow(key, name, class)
        local info = Council.ResponseInfo("wait", s)
        waiting[#waiting + 1] = { key = key, c = { name = name, c = class, g = {} }, info = info, order = 98, votes = 0, waiting = true }
    end
    if s.test then
        for _, fk in ipairs(Council.testFakes or {}) do
            if not seen[fk.key] then waitRow(fk.key, fk.name, fk.class) end
        end
    else
        for unit, key, name in ns.GroupUnits() do
            if not seen[key] then
                local _, class = ns.Call(UnitClass, unit)
                waitRow(key, name, class)
            end
        end
    end
    local TO = ns.Bis and ns.Bis.TIER_ORDER or {}
    table.sort(answered, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        local ta, tb = a.ev and TO[a.ev.tier] or 3, b.ev and TO[b.ev.tier] or 3
        if ta ~= tb then return ta < tb end
        if a.votes ~= b.votes then return a.votes > b.votes end
        return (a.c.il or 0) > (b.c.il or 0)
    end)
    table.sort(waiting, function(a, b) return tostring(a.c.name) < tostring(b.c.name) end)
    local function add(list) for _, r in ipairs(list) do result[#result + 1] = r end end
    local open = not item.awarded and not s.ended
    if open and #waiting > 0 and f.waiting then
        result[#result + 1] = { key = "h:wait", head = L.LCX_NOT_ANSWERED:format(#waiting), role = "warn" }
        add(waiting)
    end
    result[#result + 1] = { key = "h:answered", head = L.LCX_ANSWERED:format(#answered), role = "muted" }
    add(answered)
    if nPass + nAuto > 0 then
        result[#result + 1] = { key = "fold", fold = true, nPass = nPass, nAuto = nAuto }
        if f.pass then add(passed) end
    end
    if not open and #waiting > 0 and f.waiting then
        result[#result + 1] = { key = "h:never", head = L.LCX_NEVER_ANSWERED:format(#waiting), role = "muted" }
        add(waiting)
    end
    return result
end

-- the player the award button gives to: the one picked, else the most votes
local function awardTarget()
    local s = Council.session
    if not s or not s.items[state.item] then return nil end
    local i = state.item
    if state.selected and s.cand[i][state.selected] then return state.selected end
    local best, bv, bo
    for key, c in pairs(s.cand[i]) do
        if c.r ~= "pass" and c.r ~= "autopass" and not c.removed then
            local v = voteCount(s, i, key)
            local _, order = Council.ResponseInfo(c.r, s)
            if not best or v > bv or (v == bv and order < bo) then best, bv, bo = key, v, order end
        end
    end
    return best
end

local function display(key, c)
    local g = ns.Guild.Find(key)
    return ns.ColorName(g and g.name or (c and c.name) or Names.Display(key), (g and g.class) or (c and c.c))
end

---------------------------------------------------------------------------
-- Right-click menus
---------------------------------------------------------------------------
local function candidateMenu(row)
    local s = Council.session
    if not s or row.head or row.fold then return end
    local i = state.item
    local item = s.items[i]
    local key = row.key
    local ml = Council.AmML(s) and not s.ended
    local open = item and not item.awarded and not s.ended
    local name = row.c.name or key
    local entries = { { title = ns.Upper(Names.Display(name)) } }
    if Council.AmCouncil(s) and open and not row.waiting then
        local mine = myVote(s, i, key)
        entries[#entries + 1] = { text = mine and L.LC_UNVOTE or L.LC_VOTE, func = function() Council.Vote(i, key, not mine) end,
            disabled = not s.selfVote and Names.Same(key, Names.Me()) }
    end
    if ml and item then
        local reasons = {}
        for _, r in ipairs(Council.Config().reasons or {}) do
            reasons[#reasons + 1] = { text = r, func = function() CouncilWindow.ConfirmAward(i, key, r) end }
        end
        if #reasons == 0 then reasons[1] = { text = L.LC_NO_REASONS, disabled = true } end
        if item.awarded and not Names.Same(item.awarded, key) and not row.waiting then
            entries[#entries + 1] = { text = UI.Glyph("arrow-left-right", "accent", 12) .. " " .. L.LCX_CHANGE_TO:format(Names.Display(name):match("^(%S+)") or Names.Display(name)),
                func = function() CouncilWindow.ConfirmAward(i, key) end, tip = L.LCX_CHANGE_TIP }
        elseif not item.awarded and not row.waiting then
            entries[#entries + 1] = { text = L.LC_AWARD, func = function() CouncilWindow.ConfirmAward(i, key) end }
        end
        if not row.waiting then
            entries[#entries + 1] = { text = item.awarded and Names.Same(item.awarded, key) and L.LCX_CHANGE_REASON or L.LC_AWARD_FOR, submenu = reasons }
        end
        entries[#entries + 1] = { divider = true }
        local responses = {}
        for _, r in ipairs(Council.ItemResponses(s, i)) do
            responses[#responses + 1] = { text = ns.Hex(r.c[1], r.c[2], r.c[3], r.t), checked = row.c.r == r.k,
                func = function() Council.ChangeResponse(i, key, r.k, row.c.name, row.c.c) end }
        end
        entries[#entries + 1] = { text = L.LCX_CHANGE_ANSWER, submenu = responses }
        if open then
            entries[#entries + 1] = { text = L.LCX_ASK_AGAIN, func = function() Council.Reask(i, key) end }
            entries[#entries + 1] = { text = L.LC_REASK_ALL_ITEMS, func = function() Council.Reask(nil, key) end }
        end
        if not row.waiting then
            entries[#entries + 1] = { text = row.c.removed and L.LC_RESTORE or L.LCX_LEAVE_OUT,
                func = function() Council.SetRemoved(i, key, not row.c.removed) end }
        end
    end
    -- council members (not the loot master): change a player's answer too
    if not ml and Council.AmCouncil(s) and item and not s.ended and not row.waiting then
        local responses = {}
        for _, r in ipairs(Council.ItemResponses(s, i)) do
            responses[#responses + 1] = { text = ns.Hex(r.c[1], r.c[2], r.c[3], r.t), checked = row.c.r == r.k,
                func = function() Council.ChangeResponse(i, key, r.k, row.c.name, row.c.c) end }
        end
        entries[#entries + 1] = { text = L.LCX_CHANGE_ANSWER, submenu = responses }
    end
    entries[#entries + 1] = { divider = true }
    if ns.CouncilNotes and ns.CouncilNotes.Allowed() then
        entries[#entries + 1] = { text = UI.Glyph("pencil", "warn", 12) .. " " .. L.LCN_MENU:format(ns.CouncilNotes.Count(key)),
            func = function() ns.CouncilAlerts.Notes(key, name, s.test) end }
    end
    entries[#entries + 1] = { text = L.LC_WHISPER_CAND, func = function()
        local g = ns.Guild.Find(key)
        if ChatFrame_SendTell then ChatFrame_SendTell(g and g.name or Names.Display(name)) end
    end }
    ns.UI.ContextMenu(entries)
end

local function itemMenu(i)
    local s = Council.session
    if not s or not s.items[i] then return end
    local item = s.items[i]
    local ml = Council.AmML(s) and not s.ended
    local open = not item.awarded
    local f = filter()
    local function toggle(k) return function() f[k] = not f[k]; CouncilWindow.Refresh() end end
    local entries = { { title = Items.Link(item.s) or Items.NameText and Items.NameText(item.s) or "" } }
    if ml and open then
        entries[#entries + 1] = { text = L.LC_REASK_EVERYONE, func = function() Council.Reask(i, nil) end }
        if not s.test then entries[#entries + 1] = { text = L.LCX_REOPEN_ALL, tip = L.LCX_REANNOUNCE_TIP, func = function() Council.Reannounce() end } end
        entries[#entries + 1] = { text = L.LC_ADD_ROLLS, tip = L.LC_ADD_ROLLS_TIP, func = function() Council.AddRolls(i) end }
        entries[#entries + 1] = { text = L.LC_RESET_VOTES, func = function() Council.ResetVotes(i) end }
        entries[#entries + 1] = { divider = true }
    end
    entries[#entries + 1] = { text = L.LC_POST_STANDINGS, func = function() Council.PostStandings(i) end, disabled = not IsInGroup() }
    entries[#entries + 1] = { text = L.LC_LINK_ITEM, func = function()
        if ChatEdit_InsertLink then ChatEdit_InsertLink(Items.Link(item.s) or "") end
    end }
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { text = L.LC_FILTER_PASS, checked = f.pass, func = toggle("pass") }
    entries[#entries + 1] = { text = L.LC_FILTER_WAITING, checked = f.waiting, func = toggle("waiting") }
    entries[#entries + 1] = { text = L.LC_FILTER_REMOVED, checked = f.removed, func = toggle("removed") }
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { text = L.LC_QUEUE_BUTTON:format(#Council.pending), func = function() state.prep = true; CouncilWindow.Refresh() end }
    if ml then entries[#entries + 1] = { text = L.LC_END_SESSION, func = function() Council.End() end } end
    if s.test then entries[#entries + 1] = { text = L.LCT2_STOP, func = function() Council.StopTest() end } end
    ns.UI.ContextMenu(entries)
end

local bagCache = {}
local function prepVisible()
    local s = Council.session
    return not s or state.prep
end

local function updatePrepButtons()
    local prep = prepVisible()
    local s = Council.session
    local running = s and not s.ended
    for _, b in ipairs({ frame.start, frame.recent, frame.clear, frame.back }) do b:SetShown(prep) end
    local joins = running and Council.AmML(s)
    frame.start:SetShown(prep and (not running or joins) or false)
    frame.start:SetText((joins and L.LC_ADD_PENDING or L.LC_START_PENDING):format(#Council.pending))
    local mayStart = #Council.pending > 0 and (Council.MayStart() or not IsInGroup())
    frame.start:SetEnabled(mayStart)
    frame.start.tip = { mayStart and L.LC_START_TIP or (#Council.pending == 0 and L.LC_START_NEED_ITEMS or L.LC_START_NEED_ML) }
    local open = 0
    for _, b in ipairs(bagCache) do if not b.queued then open = open + 1 end end
    frame.recent:SetText(L.LC_ADD_ALL:format(open))
    frame.recent:SetEnabled(open > 0)
    frame.clear:SetShown(prep and #Council.pending > 0)
    frame.back:SetShown(prep and s ~= nil)
    if prep then
        local after = (frame.back:IsShown() and frame.back) or (frame.clear:IsShown() and frame.clear) or nil
        frame.webExport:ClearAllPoints()
        if after then frame.webExport:SetPoint("LEFT", after, "RIGHT", 8, 0) else frame.webExport:SetPoint("BOTTOMLEFT", 16, 12) end
        frame.webExport:SetShown(Council.MayExportRaid())
    end
end

local function refreshPrep()
    bagCache = ns.CouncilQueue.BagItems()
    local r = {}
    for i, str in ipairs(Council.pending) do r[#r + 1] = { key = i, index = i, s = str } end
    frame.prep.queue:SetRows(r)
    local bags = {}
    for i, b in ipairs(bagCache) do b.key = i; bags[#bags + 1] = b end
    frame.prep.bags:SetRows(bags)
    frame.prep.queueTitle:SetText(L.LC_QUEUE_TITLE:format(#Council.pending))
    frame.prep.bagTitle:SetText(L.LC_BAGS_TITLE:format(#bagCache))
end

---------------------------------------------------------------------------
-- The item column (nav) on the left
---------------------------------------------------------------------------
local function navRow(i)
    local b = frame.navRows[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.navBody)
    b:SetHeight(46)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.sel = UI.Fill(b, "accent", "BACKGROUND")
    b.sel:SetAllPoints(); b.sel:SetAlpha(0.12)
    b.bar = UI.Fill(b, "accent", "ARTWORK")
    b.bar:SetWidth(2); b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT")
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
    b.icon = UI.ItemIcon(b, 30)
    b.icon:SetPoint("LEFT", 12, 0)
    b.icon:EnableMouse(false)
    b.name = UI.Text(b, 12, "text", nil, nil, true)
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 9, -1)
    b.name:SetPoint("RIGHT", -8, 0)
    b.name:SetHeight(15); b.name:SetWordWrap(false)
    b.sub = UI.Text(b, 10.5, "textDim")
    b.sub:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 9, -17)
    b.sub:SetPoint("RIGHT", -8, 0)
    b.sub:SetHeight(13); b.sub:SetWordWrap(false)
    b:SetScript("OnEnter", function(self) if self.s then Items.ShowTooltip(self, self.s) end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.navRows[i] = b
    return b
end

local function refreshNav(s)
    local order = Council.ItemOrder(s)
    local y = 0
    for k, i in ipairs(order) do
        local item = s.items[i]
        local b = navRow(k)
        b.s = item.s
        b.icon:SetItem(item.s)
        local hex, info = qualityHex(item.s)
        b.name:SetText(hex .. (info and info.name or L.LOADING) .. "|r")
        local left = Council.TradeLeft(s, i)
        local parts = {}
        if left then parts[#parts + 1] = leftText(left) end
        if item.awarded then
            parts[#parts + 1] = UI.Glyph("check", "good", 10) .. " " .. display(item.awarded, s.cand[i][item.awarded])
        else
            local want, answered = 0, 0
            for _, c in pairs(s.cand[i] or {}) do
                answered = answered + 1
                if c.r ~= "pass" and c.r ~= "autopass" then want = want + 1 end
            end
            if item.ty == "set" or item.ty == "token" then
                parts[#parts + 1] = L.LCX_SET_CAN:format(want)
            elseif i == state.item then
                local total = math.max(answered, CouncilWindow.GroupSize(s))
                parts[#parts + 1] = L.LCX_N_OF_ANSWERED:format(answered, total)
            else
                parts[#parts + 1] = L.LCX_WANT:format(want)
            end
            if ns.Bis and ns.Bis.HasData() and item.ty ~= "token" then
                local n = ns.Bis.P1InGroup(item.s)
                parts[#parts + 1] = n > 0 and ("|c" .. ns.Bis.TIER_HEX.p1 .. L.BIS_NAV_P1:format(n) .. "|r") or Theme.HexColor("muted", L.BIS_NAV_NO_P1)
            end
        end
        b.sub:SetText(table.concat(parts, Theme.HexColor("muted", " · ")))
        local on = i == state.item
        b.sel:SetShown(on); b.bar:SetShown(on)
        b:SetAlpha((item.awarded and not on) and 0.62 or 1)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, y); b:SetPoint("TOPRIGHT", 0, y)
        b:SetScript("OnClick", function(_, button)
            state.item = i; state.selected = nil; CouncilWindow.Refresh()
            if button == "RightButton" then itemMenu(i) end
        end)
        b:Show()
        y = y - 46
    end
    for k = #order + 1, #frame.navRows do frame.navRows[k]:Hide() end
    -- the list scrolls when the items do not fit; the chosen one stays in view
    frame.navBody:SetHeight(math.max(1, -y))
    local sc = frame.navScroll
    local selK
    for k, i in ipairs(order) do if i == state.item then selK = k end end
    local h = sc:GetHeight() or 0
    if h > 46 then
        local max = math.max(0, -y - h)
        local cur = math.min(max, sc:GetVerticalScroll() or 0)
        if selK and state.navShown ~= state.item then
            local top = (selK - 1) * 46
            if top < cur then cur = top elseif top + 46 > cur + h then cur = math.min(max, top + 46 - h) end
            state.navShown = state.item
        end
        sc:SetVerticalScroll(cur)
    end
    sc.UpdateBar()
end

-- the group the answers are counted against (the simulated raid in a test)
function CouncilWindow.GroupSize(s)
    if s and s.test then return #(Council.testFakes or {}) end
    local n = 0
    for _ in ns.GroupUnits() do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function refresh()
    if not frame or not frame:IsShown() then return end
    local s = Council.session
    local prep = prepVisible()
    frame.prep:SetShown(prep)
    frame.nav:SetShown(not prep)
    for _, region in ipairs({ frame.itemIcon, frame.itemName, frame.itemInfo, frame.later, frame.itemMore, frame.band, list }) do
        region:SetShown(not prep)
    end
    local ticking = s and not s.ended and not prep
    ns.OnUpdate(frame, "CouncilWindow.lua:tick", ticking and CouncilWindow.Tick or nil)
    updatePrepButtons()
    if prep then
        frame.strip:Hide()
        if ns.BisPanel and not previewing then ns.BisPanel.Update(frame, s, nil, true) end
        frame.titleText:SetText(L.LC_PREP_TITLE)
        frame.sub:SetText("")
        for _, c in ipairs({ frame.chipHidden, frame.chipAnswered, frame.timer, frame.reannounce, frame.moreTime }) do c:Hide() end
        refreshPrep()
        return
    end
    if not s then return end
    if not s.items[state.item] then state.item = Council.ItemOrder(s)[1] or 1 end
    local i = state.item
    local item = s.items[i]
    frame.titleText:SetText(L.LCX_TITLE)
    local zone = ns.Call(GetInstanceInfo)
    local where = type(zone) == "string" and zone ~= "" and zone or nil
    local mlName = Council.MLName(s)
    local g = ns.Guild.Find(s.ml)
    local mlText = ns.ColorName(mlName, s.view and s.view ~= "ml" and "WARRIOR" or (g and g.class))
    frame.sub:SetText((where and (where .. " · ") or "") .. L.LCX_FROM:format(mlText) .. (s.test and ("  " .. Theme.HexColor("warn", L.LC_TEST_TAG)) or ""))
    refreshNav(s)
    -- the item: icon, name, kind · item level · trade time
    frame.itemIcon:SetItem(item.s)
    local hex, info = qualityHex(item.s)
    frame.itemName:SetText(hex .. (info and info.name or L.LOADING) .. "|r")
    local parts = {}
    local kind = kindText(item.s)
    if kind and kind ~= "" then parts[#parts + 1] = kind end
    if info and info.level then parts[#parts + 1] = L.LCX_ILVL:format(info.level) end
    local left = Council.TradeLeft(s, i)
    if left then parts[#parts + 1] = L.LCX_TRADE_LEFT:format(leftText(left, true)) end
    if item.awarded then parts[#parts + 1] = Theme.HexColor("good", L.LC_AWARDED_TO:format(Names.Display((s.cand[i][item.awarded] or {}).name or item.awarded))) end
    if s.ended and not item.awarded then parts[#parts + 1] = Theme.HexColor("muted", L.LC_SESSION_ENDED) end
    frame.itemInfo:SetText(table.concat(parts, " · "))
    local ml = Council.AmML(s) and not s.ended
    frame.later:SetShown(ml and not item.awarded)
    frame.webExport:SetShown(Council.AmCouncil(s) or Council.MayExportRaid())
    frame.webExport:ClearAllPoints()
    frame.webExport:SetPoint("RIGHT", frame.itemMore, "LEFT", -8, 0)
    local right = frame.webExport:IsShown() and frame.webExport or frame.itemMore
    frame.later:ClearAllPoints()
    frame.later:SetPoint("RIGHT", right, "LEFT", -8, 0)
    CouncilWindow.UpdateStats()
    -- raiders outside the council: only their own answer
    local outsider = not Council.AmCouncil(s)
    list:SetShown(not outsider)
    frame.band:SetShown(not outsider)
    frame.outsider:SetShown(outsider)
    CouncilWindow.UpdateStrip(s, i, outsider)
    if ns.BisPanel and not previewing then ns.BisPanel.Update(frame, s, i, outsider or prep) end
    if outsider then
        local mine = s.mine and s.mine[i]
        local r = mine and Council.ResponseInfo(mine, s)
        frame.outsider:SetText(L.LC_ONLY_COUNCIL .. "\n\n" .. (r and L.LC_YOUR_ANSWER:format(ns.Hex(r.c[1], r.c[2], r.c[3], r.t))
            or L.LC_NO_ANSWER_YET))
        list:SetRows({})
        return
    end
    list:Relayout()
    list:SetRows(rows())
    -- the band: where the window goes after the award, and the award
    local target = awardTarget()
    local nextI = Council.NextOpen(s, i)
    local nextName = nextI and Items.Info(s.items[nextI].s)
    if item.awarded then
        frame.band.text:SetText(UI.Glyph("check", "good", 11) .. "  " .. L.LCX_GIVEN_BAND:format(display(item.awarded, s.cand[i][item.awarded])))
    elseif ml and nextName and Council.Config().jumpNext ~= false then
        frame.band.text:SetText(UI.Glyph("chevron-right", "textDim", 10) .. "  " .. L.LCX_JUMP:format(Theme.HexColor("text", nextName.name)))
    elseif ml then
        frame.band.text:SetText(UI.Glyph("chevron-right", "textDim", 10) .. "  " .. L.LCX_LAST_ITEM)
    else
        frame.band.text:SetText(UI.Glyph("chevron-right", "textDim", 10) .. "  " .. L.LCX_COUNCIL_BAND:format(Theme.HexColor("text", mlName)))
    end
    if not item.awarded then CouncilWindow.BandPrio(s, i, target) end
    frame.award:SetShown(ml and not item.awarded and target ~= nil)
    if target then
        local c = s.cand[i][target]
        frame.award:SetText(L.LCX_AWARD_TO:format(Names.Display(c and c.name or target)))
    end
end
CouncilWindow.Refresh = refresh

---------------------------------------------------------------------------
-- BiS & Prio: the prio cell, the strip under the item, the band
---------------------------------------------------------------------------
-- "P1  Fury  has BiS" – the raider's loot spec on the guild's list
function CouncilWindow.PrioCell(r)
    local Bis = ns.Bis
    local ev = r.ev
    if not Bis or not ev then return Theme.HexColor("muted", "–") end
    local spec = ev.spec and Bis.SpecName(ev.spec) or "?"
    if not ev.hasList then return Theme.HexColor("muted", "–  " .. spec .. " " .. L.BIS_NO_LIST) end
    local tag = ""
    if ev.status == "has" then tag = "  " .. Theme.HexColor("good", ev.tier == "p1" and L.BIS_STATUS_HAS or L.BIS_STATUS_HAS_IT)
    elseif ev.status == "better" then tag = "  " .. Theme.HexColor("muted", L.BIS_STATUS_BETTER) end
    return Bis.TierText(ev.tier) .. "  " .. Theme.HexColor("textDim", spec) .. tag
end

-- the strip: "PRIO · PHASE 3   P1 Fury · Arms   P2 …   P3 …        from the website, 20 Dec 18:40 · 1 override"
function CouncilWindow.UpdateStrip(s, i, outsider)
    local Bis = ns.Bis
    local item = s and s.items[i]
    local show = Bis and Bis.HasData() and item and not outsider and not prepVisible() or false
    frame.strip:SetShown(show)
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", NAV_W + 14, -HEAD_H - (show and 94 or 66))
    list:SetPoint("BOTTOMRIGHT", -14, BAND_H + 24)
    frame.nav.hint:SetText((Bis and Bis.HasData()) and L.BIS_NAV_HINT or L.LCX_NAV_HINT)
    if not show then return end
    local d = Bis.Data()
    local tiers = Bis.ItemTiers(item.s)
    local parts = { Theme.HexColor("textDim", ns.Upper(L.BIS_STRIP:format(d.phaseName or d.phase or "?"))) }
    local any = false
    for _, t in ipairs(Bis.TIERS) do
        local list = tiers and tiers[t] or {}
        if #list > 0 then
            any = true
            parts[#parts + 1] = Bis.TierText(t) .. " " .. Theme.HexColor("text", Bis.SpecNames(list, 3))
        end
    end
    if not any then parts[#parts + 1] = Theme.HexColor("muted", L.BIS_NOT_ON_LIST) end
    frame.strip.text:SetText(table.concat(parts, "     "))
    local right = L.BIS_STRIP_FROM:format(Bis.When(d.ex))
    if tiers and tiers.ov then right = right .. " · " .. Theme.HexColor("warn", L.BIS_STRIP_ITEM_OV) end
    frame.strip.right:SetText(right)
end

-- the band before the award: "Most votes: Yu Yu · P1 Fury · not worn yet · 0 won in 30 days · <where it jumps>"
function CouncilWindow.BandPrio(s, i, target)
    local Bis = ns.Bis
    if not Bis or not Bis.HasData() or not target then return end
    local c = s.cand[i] and s.cand[i][target]
    if not c then return end
    local ev = Bis.Candidate(s, i, target, c)
    local parts = { L.BIS_BAND_MOST:format(Theme.HexColor("accent", Names.Display(c.name or target))) }
    if ev.hasList then
        parts[#parts + 1] = Bis.TierText(ev.tier) .. " " .. Bis.SpecName(ev.spec)
        if ev.status == "has" then parts[#parts + 1] = Theme.HexColor("good", L.BIS_STATUS_HAS_IT)
        elseif ev.status == "better" then parts[#parts + 1] = Theme.HexColor("muted", L.BIS_STATUS_BETTER)
        elseif ev.status == "need" then parts[#parts + 1] = L.BIS_BAND_NOT_WORN end
    end
    parts[#parts + 1] = L.BIS_BAND_WON:format(ev.won30 or 0)
    local rest = frame.band.text:GetText() or ""
    rest = rest:gsub("^.-  ", "", 1)
    frame.band.text:SetText(Theme.HexColor("textDim", table.concat(parts, " · ")) .. (rest ~= "" and (Theme.HexColor("muted", " · ") .. rest) or ""))
end

-- head: answers of this item, the time left
function CouncilWindow.UpdateStats()
    if not frame then return end
    local s = Council.session
    if not s then return end
    local answers = 0
    for _ in pairs(s.cand[state.item] or {}) do answers = answers + 1 end
    local total = math.max(answers, CouncilWindow.GroupSize(s))
    frame.chipAnswered.text:SetText(L.LCX_N_OF_ANSWERED:format(answers, total))
    frame.chipAnswered:SetWidth(math.ceil(frame.chipAnswered.text:GetStringWidth() or 80) + 18)
    frame.chipAnswered:Show()
    -- not everybody answered: send it again (only those without the window or
    -- an answer get it again – nobody sees it twice)
    frame.reannounce:SetShown(Council.AmML(s) and not s.ended and Council.AnswerCount(s, state.item) < total)
    frame.chipHidden:ClearAllPoints()
    -- (more time stands left of Re-announce, or in its place)
    frame.moreTime:SetShown(Council.AmML(s) and not s.ended)
    frame.moreTime:ClearAllPoints()
    frame.moreTime:SetPoint("RIGHT", frame.reannounce:IsShown() and frame.reannounce or frame.chipAnswered, "LEFT", -8, 0)
    frame.chipHidden:SetPoint("RIGHT", (frame.moreTime:IsShown() and frame.moreTime) or (frame.reannounce:IsShown() and frame.reannounce) or frame.chipAnswered, "LEFT", -8, 0)
    frame.chipHidden:SetShown(s.hideVotes and not s.ended or false)
    -- the line in the head ends before the first of them
    frame.sub:SetWordWrap(false)
    frame.sub:SetPoint("RIGHT", (frame.chipHidden:IsShown() and frame.chipHidden) or (frame.moreTime:IsShown() and frame.moreTime)
        or (frame.reannounce:IsShown() and frame.reannounce) or frame.chipAnswered, "LEFT", -8, 0)
    local left = s.ended and 0 or math.max(0, s.timeout - (GetTime() - s.receivedAt))
    frame.timer:SetShown(not s.ended)
    frame.timer:SetText(("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)))
    frame.timer:SetTextColor(Theme.Color(left < 20 and "bad" or "warn"))
end

function CouncilWindow.Tick(self, elapsed)
    self.acc = (self.acc or 0) + elapsed
    if self.acc < 1 then return end
    self.acc = 0
    local s = Council.session
    if not s or s.ended then ns.OnUpdate(self, "CouncilWindow.lua:tick", nil) end
    CouncilWindow.UpdateStats()
end

-- the award (after a yes): the window jumps to the next item nobody got yet
function CouncilWindow.ConfirmAward(i, key, reason)
    local s = Council.session
    if not s or not s.items[i] then return end
    local c = s.cand[i][key]
    local name = Names.Display(c and c.name or key)
    local changing = s.items[i].awarded ~= nil
    StaticPopupDialogs.LIEBEGRUESSE_AWARD = {
        text = changing and L.LCX_CONFIRM_CHANGE or L.LC_CONFIRM_AWARD, button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function(_, data)
            Council.Award(data.i, data.key, data.reason)
            local cur = Council.session
            if cur and not data.changing and Council.Config().jumpNext ~= false then
                local nextI = Council.NextOpen(cur, data.i)
                if nextI then state.item, state.selected = nextI, nil end
            end
            ns.After(0.2, refresh)
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    local reasonText = reason and (" (" .. reason .. ")") or ""
    StaticPopup_Show("LIEBEGRUESSE_AWARD", Items.Link(s.items[i].s) or "?", name .. reasonText, { i = i, key = key, reason = reason, changing = changing })
end

---------------------------------------------------------------------------
-- Player tooltip: rank, answer, note, won in 30 days, council notes, voters
---------------------------------------------------------------------------
local function playerTip(line, row)
    local s = Council.session
    if not s or row.head or row.fold then return end
    ns.TipOwner(line, "ANCHOR_RIGHT")
    local key = row.key
    GameTooltip:SetText(display(key, row.c))
    local rank = Council.RankName(key) or (s.test and L.LCX_RANK_TEST) or nil
    local class = row.c.c and (LOCALIZED_CLASS_NAMES_MALE or {})[row.c.c]
    if rank or class then GameTooltip:AddLine(table.concat({ rank, class }, " · "), 0.7, 0.7, 0.7) end
    if not row.waiting then
        GameTooltip:AddLine(Council.Dot(row.info.c, 9) .. " " .. ns.Hex(row.info.c[1], row.info.c[2], row.info.c[3], row.info.t))
        if row.c.n then GameTooltip:AddLine("\"" .. row.c.n .. "\"", 1, 1, 1, true) end
    end
    local n, won = Council.WonRecent(key, 30)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.LCX_WON_30:format(n), 0.91, 0.76, 0.48)
    for k = 1, math.min(3, #won) do
        local r = won[k]
        GameTooltip:AddLine(date("%d %b", r.t or 0) .. "  " .. (Items.Link(r.i) or ""), 0.7, 0.7, 0.7)
    end
    local N = ns.CouncilNotes
    if N and N.Allowed() then
        local notes = N.For(key)
        if #notes > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(UI.Glyph("pencil", "warn", 11) .. " " .. L.LCX_NOTES_N:format(#notes), 0.91, 0.76, 0.48)
            GameTooltip:AddLine(notes[1].x, 1, 1, 1, true)
            GameTooltip:AddLine(Names.Display(notes[1].by or "") .. " · " .. date("%d %b", notes[1].t or 0), 0.55, 0.55, 0.55)
        end
    end
    local voters = s.votes[state.item] and s.votes[state.item][key]
    if voters and next(voters) and not Council.VotesHidden(s, state.item) then
        local names = {}
        for v in pairs(voters) do names[#names + 1] = Names.Same(v, Names.Me()) and L.LCX_YOU or Names.Display(v) end
        table.sort(names)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.LC_VOTED_BY:format(table.concat(names, ", ")), 0.55, 0.75, 0.95, true)
    end
    GameTooltip:AddLine(L.LCX_RIGHT_CLICK, 0.55, 0.55, 0.55, true)
    GameTooltip:Show()
end

local function cell(fn)
    return function(row)
        if row.head or row.fold then return "" end
        return fn(row)
    end
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    -- compact by default; narrow, the list drops its optional columns
    frame:SetSize(860, 520)
    frame.defaultSize = { 860, 520 }
    if not previewing then UI.Resizable(frame, "council", 600, 340, 1800, 1200, function() if frame:IsShown() then refresh() end end) end
    frame.lgTitleH = HEAD_H
    UI.Float(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if not previewing then
        UI.RememberPosition(frame, "councilWindow", { "CENTER", "CENTER", 0, 40 })
        tinsert(UISpecialFrames, "LiebeGruesseCouncilWindow")
        _G.LiebeGruesseCouncilWindow = frame
    end

    -- head: crest, "Council", zone · from the loot master; chips, time, close
    local crest = frame:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "icon")
    crest:SetSize(18, 18)
    crest:SetPoint("TOPLEFT", 14, -11)
    frame.titleText = UI.Text(frame, 16, "text", nil, nil, true)
    frame.titleText:SetPoint("LEFT", crest, "RIGHT", 8, 0)
    frame.sub = UI.Text(frame, 11, "textDim")
    frame.sub:SetPoint("LEFT", frame.titleText, "RIGHT", 10, -1)
    local close = UI.CloseX(frame, nil, 18, -10, -11)
    if frame.moreX then frame.moreX:Hide() end
    frame.timer = UI.Text(frame, 17, "warn", "RIGHT", nil, true)
    frame.timer:SetPoint("RIGHT", close, "LEFT", -14, 0)
    local function chip(icon, role)
        local c = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        UI.Round(c, 3, true)
        UI.Skin(c, "row", "row")
        c:SetHeight(22)
        c.text = UI.Text(c, 10.5, role, "LEFT", nil, true)
        if icon then
            c.icon = UI.Icon(c, icon, 12, "textDim")
            c.icon:SetPoint("LEFT", 9, 0)
            c.text:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
        else
            c.text:SetPoint("LEFT", 9, 0)
        end
        return c
    end
    frame.chipAnswered = chip(nil, "good")
    frame.chipAnswered.tint = UI.Fill(frame.chipAnswered, "good", "BACKGROUND")
    frame.chipAnswered.tint:SetAllPoints(); frame.chipAnswered.tint:SetAlpha(0.1)
    frame.chipAnswered:SetPoint("RIGHT", frame.timer, "LEFT", -12, 0)
    frame.chipHidden = chip("eye-off", "text")
    frame.chipHidden.text:SetText(L.LCX_VOTES_HIDDEN)
    frame.chipHidden:SetWidth(math.ceil(frame.chipHidden.text:GetStringWidth() or 160) + 36)
    frame.chipHidden:SetPoint("RIGHT", frame.chipAnswered, "LEFT", -8, 0)
    -- send it again (in the head, beside the answers)
    frame.reannounce = UI.Button(frame, L.LCX_REANNOUNCE, 100, 24, function() Council.Reannounce() end, "rotate-ccw")
    frame.reannounce:SetPoint("RIGHT", frame.chipAnswered, "LEFT", -8, 0)
    frame.reannounce.tip = { L.LCX_REANNOUNCE_TIP }
    frame.reannounce:Hide()
    frame.moreTime = UI.Button(frame, L.LCX_MORE_TIME, 58, 24, function() Council.AddTime(30) end)
    frame.moreTime.tip = { L.LCX_MORE_TIME_TIP }
    frame.moreTime:Hide()
    frame.headRule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.headRule)
    frame.headRule:SetPoint("TOPLEFT", 0, -HEAD_H); frame.headRule:SetPoint("TOPRIGHT", 0, -HEAD_H)

    -- left: the items, least trade time first
    frame.nav = CreateFrame("Frame", nil, frame)
    frame.nav:SetPoint("TOPLEFT", 0, -HEAD_H - 1)
    frame.nav:SetPoint("BOTTOMLEFT", 0, 0)
    frame.nav:SetWidth(NAV_W)
    frame.nav.edge = UI.Fill(frame.nav, "borderDim", "ARTWORK")
    frame.nav.edge:SetWidth(1); frame.nav.edge:SetPoint("TOPRIGHT"); frame.nav.edge:SetPoint("BOTTOMRIGHT")
    frame.nav.cap = UI.Text(frame.nav, 10, "textDim", "LEFT", nil, true)
    frame.nav.cap:SetPoint("TOPLEFT", 14, -12)
    frame.nav.cap:SetText(ns.Upper(L.LCX_ITEMS_CAP))
    frame.nav.hintRule = UI.Fill(frame.nav, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.nav.hintRule)
    frame.nav.hintRule:SetPoint("BOTTOMLEFT", 0, 50); frame.nav.hintRule:SetPoint("BOTTOMRIGHT", -1, 50)
    frame.nav.hint = UI.Text(frame.nav, 10, "textDim")
    frame.nav.hint:SetPoint("TOPLEFT", frame.nav, "BOTTOMLEFT", 14, 42)
    frame.nav.hint:SetPoint("RIGHT", -12, 0)
    frame.nav.hint:SetWordWrap(true); frame.nav.hint:SetJustifyH("LEFT")
    frame.nav.hint:SetWidth(NAV_W - 26); frame.nav.hint:SetHeight(30); frame.nav.hint:SetJustifyV("TOP")
    frame.nav.hint:SetText(L.LCX_NAV_HINT)
    -- the items scroll (wheel or the slim bar) above the hint
    frame.navScroll, frame.navBody = UI.ScrollArea(frame.nav)
    frame.navScroll:SetPoint("TOPLEFT", 0, -32)
    frame.navScroll:SetPoint("BOTTOMRIGHT", frame.nav, "BOTTOMRIGHT", -1, 51)
    if frame.navScroll.SetClipsChildren then frame.navScroll:SetClipsChildren(true) end
    local track = frame.navScroll.bar.track
    track:ClearAllPoints()
    track:SetPoint("TOPRIGHT", frame.navScroll, "TOPRIGHT", -2, 0)
    track:SetPoint("BOTTOMRIGHT", frame.navScroll, "BOTTOMRIGHT", -2, 0)
    frame.navRows = {}

    -- the item: icon, name, kind · item level · trade time; award later, re-announce, more
    frame.itemIcon = UI.ItemIcon(frame, 40)
    frame.itemIcon:SetPoint("TOPLEFT", NAV_W + 14, -HEAD_H - 12)
    frame.itemMore = UI.MoreButton(frame, function() itemMenu(state.item) end, L.LC_ITEM_MENU, 26)
    frame.itemMore:SetPoint("TOPRIGHT", -16, -HEAD_H - 19)
    frame.later = UI.Button(frame, L.LCX_AWARD_LATER, 96, 26, function() Council.AwardLater(state.item) end)
    frame.later:SetPoint("RIGHT", frame.itemMore, "LEFT", -8, 0)
    frame.later.tip = { L.LC_AWARD_LATER_TIP }
    frame.itemName = UI.Text(frame, 16, "text", nil, nil, true)
    frame.itemName:SetPoint("TOPLEFT", frame.itemIcon, "TOPRIGHT", 12, -2)
    frame.itemName:SetPoint("RIGHT", frame.later, "LEFT", -12, 0)
    frame.itemName:SetHeight(19); frame.itemName:SetWordWrap(false)
    frame.itemInfo = UI.Text(frame, 11, "textDim")
    frame.itemInfo:SetPoint("TOPLEFT", frame.itemIcon, "TOPRIGHT", 12, -24)
    frame.itemInfo:SetPoint("RIGHT", frame.later, "LEFT", -12, 0)
    frame.itemInfo:SetHeight(14); frame.itemInfo:SetWordWrap(false)

    -- the prio of the item from the guild's lists (only with lists)
    frame.strip = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    UI.Round(frame.strip, 3, true)
    UI.Skin(frame.strip, "row", "row")
    frame.strip:SetHeight(26)
    frame.strip:SetPoint("TOPLEFT", NAV_W + 14, -HEAD_H - 60)
    frame.strip:SetPoint("TOPRIGHT", -14, -HEAD_H - 60)
    frame.strip.right = UI.Text(frame.strip, 10, "textDim", "RIGHT")
    frame.strip.right:SetPoint("RIGHT", -10, 0)
    frame.strip.right:SetWordWrap(false)
    frame.strip.text = UI.Text(frame.strip, 11, "text", "LEFT")
    frame.strip.text:SetPoint("LEFT", 10, 0)
    frame.strip.text:SetPoint("RIGHT", frame.strip.right, "LEFT", -12, 0)
    frame.strip.text:SetWordWrap(false)
    frame.strip:Hide()

    -- bottom band: where the window jumps after the award, and the award
    frame.band = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    UI.Round(frame.band, 3, true)
    UI.Skin(frame.band, "panel", "borderDim")
    frame.band:SetHeight(BAND_H)
    frame.band:SetPoint("BOTTOMLEFT", NAV_W + 14, 12)
    frame.band:SetPoint("BOTTOMRIGHT", -14, 12)
    frame.award = UI.Button(frame.band, "", 170, 28, function()
        local target = awardTarget()
        if target then CouncilWindow.ConfirmAward(state.item, target) end
    end)
    UI.AccentButton(frame.award)
    frame.award:SetPoint("RIGHT", -8, 0)
    frame.band.text = UI.Text(frame.band, 11, "textDim")
    frame.band.text:SetPoint("LEFT", 14, 0)
    frame.band.text:SetPoint("RIGHT", frame.award, "LEFT", -12, 0)
    -- (two lines: the prio, then where it jumps – one line cut the names off)
    frame.band.text:SetWordWrap(true); frame.band.text:SetHeight(30); frame.band.text:SetJustifyH("LEFT")
    if frame.band.text.SetMaxLines then frame.band.text:SetMaxLines(2) end

    -- preparation: queue + tradeable bag items, drag & drop target
    local prep = CreateFrame("Frame", nil, frame)
    prep:SetPoint("TOPLEFT", 16, -HEAD_H - 8)
    prep:SetPoint("BOTTOMRIGHT", -12, 48)
    frame.prep = prep
    prep.hint = UI.Text(prep, 11, "muted")
    prep.hint:SetPoint("TOPLEFT", 2, -2)
    prep.hint:SetPoint("TOPRIGHT", -2, -2)
    prep.hint:SetWordWrap(true)
    prep.hint:SetText(L.LC_PREP_HINT)
    prep.queueTitle = UI.Text(prep, 13, "warn")
    prep.queueTitle:SetPoint("TOPLEFT", 2, -40)
    prep.bagTitle = UI.Text(prep, 13, "warn")
    prep.bagTitle:SetPoint("TOPLEFT", prep, "TOP", 8, -40)
    local function itemName(row)
        local info = Items.Info(row.s)
        return info and info.link or (Items.NameText and Items.NameText(row.s)) or ""
    end
    prep.queue = UI.List(prep, {
        rowHeight = 26, noHeader = true,
        columns = {
            { key = "name", flex = true, icon = function(r) return Items.Icon(r.s) end, text = itemName },
            { key = "il", width = 50, align = "CENTER",
              text = function(r) local l = Items.Level(r.s); return l and Theme.HexColor("muted", tostring(l)) or "" end },
            { key = "remove", width = 30, align = "CENTER", text = function() return UI.Glyph("x", "bad", 12) end,
              onClick = function(r) ns.CouncilQueue.Remove(r.index) end, tip = function() return L.LC_REMOVE_ITEM end },
        },
        onEnter = function(line, r) Items.ShowTooltip(line, r.s) end,
        onClick = function(r) if IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(Items.Link(r.s) or "") end end,
    })
    prep.queue:SetPoint("TOPLEFT", 0, -62)
    prep.queue:SetPoint("BOTTOMRIGHT", prep, "BOTTOM", -8, 0)
    prep.queue:SetEmptyText(L.LC_QUEUE_EMPTY)
    prep.bags = UI.List(prep, {
        rowHeight = 26, noHeader = true,
        columns = {
            { key = "add", width = 30, align = "CENTER",
              text = function(r) return r.queued and UI.Glyph("badge-check", "good", 13) or UI.Glyph("chevron-right", "accent", 13) end,
              onClick = function(r) if not r.queued then ns.CouncilQueue.Add(r.s) end end,
              tip = function(r) return r.queued and L.LC_ALREADY_QUEUED or L.LC_ADD_ITEM end },
            { key = "name", flex = true, icon = function(r) return Items.Icon(r.s) end, text = itemName },
            { key = "why", width = 110, align = "RIGHT",
              text = function(r)
                  local t = L["LC_WHY_" .. r.why] or r.why
                  if r.left and r.left > 0 then t = t .. " " .. L.LC_TIME_LEFT:format(math.ceil(r.left / 60)) end
                  return Theme.HexColor(r.queued and "muted" or "textDim", t)
              end },
        },
        onEnter = function(line, r) Items.ShowTooltip(line, r.s) end,
        onClick = function(r) if not r.queued then ns.CouncilQueue.Add(r.s) end end,
    })
    prep.bags:SetPoint("TOPLEFT", prep, "TOP", 8, -62)
    prep.bags:SetPoint("BOTTOMRIGHT")
    prep.bags:SetEmptyText(L.LC_BAGS_EMPTY)
    local function drop() if ns.CouncilQueue.DropCursor() then refresh() end end
    for _, target in ipairs({ frame, prep, prep.queue.body, prep.bags.body }) do
        target:EnableMouse(true)
        target:SetScript("OnReceiveDrag", drop)
        target:HookScript("OnMouseUp", function() if GetCursorInfo and GetCursorInfo() == "item" then drop() end end)
    end
    frame.start = UI.Button(frame, "", 200, 26, function()
        local s = Council.session
        -- a session runs: the queue joins it
        if s and not s.ended and Council.AmML(s) then
            local n = Council.AddItems(Council.pending)
            if n > 0 then wipe(Council.pending); ns.Fire("LG_COUNCIL"); ns.Print(L.LC_AUTO_ADDED:format(n)) end
            return
        end
        Council.Start(Council.pending, false)
    end)
    UI.AccentButton(frame.start)
    frame.start:SetPoint("BOTTOMRIGHT", -12, 12)
    frame.recent = UI.Button(frame, "", 220, 26, function() ns.CouncilQueue.AddAll(); refresh() end)
    frame.recent:SetPoint("RIGHT", frame.start, "LEFT", -8, 0)
    frame.clear = UI.Button(frame, L.LC_CLEAR_QUEUE, 110, 26, function() ns.CouncilQueue.Clear() end)
    frame.clear:SetPoint("BOTTOMLEFT", 16, 12)
    frame.back = UI.Button(frame, L.LC_BACK_TO_SESSION, 150, 26, function() state.prep = false; refresh() end)
    frame.back:SetPoint("LEFT", frame.clear, "RIGHT", 8, 0)
    -- the raid for the loot council website (also before a session)
    frame.webExport = UI.Button(frame, L.LCW2_BTN, 150, 26, function() Council.ExportForWebsite() end, "link")
    frame.webExport.tip = { L.LCW2_TIP }

    -- the wheel anywhere over the window (item head, band, foot) scrolls the players
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        local body = list and list.body
        local fn = body and body:GetScript("OnMouseWheel")
        if fn then fn(body, delta) end
    end)
    -- the players
    list = UI.List(frame, {
        rowHeight = 28, noSort = true,
        columns = {
            { key = "name", title = L.LCX_COL_PLAYER, width = 140,
              text = function(r)
                  if r.head then return Theme.HexColor(r.role or "muted", ns.Upper(r.head)) end
                  if r.fold then
                      local f = filter()
                      return UI.Glyph(f.pass and "chevron-down" or "chevron-right", "textDim", 10) .. "  " ..
                          Theme.HexColor("textDim", L.LCX_PASSED:format(r.nPass, r.nAuto) .. " – " .. (f.pass and L.LCX_HIDE or L.LCX_SHOW))
                  end
                  local name
                  if r.c.removed then name = Theme.HexColor("muted", Names.Display(r.c.name or r.key) .. " " .. L.LC_REMOVED_TAG)
                  else name = display(r.key, r.c) end
                  local notes = ns.CouncilNotes and ns.CouncilNotes.Count(r.key) or 0
                  return name .. (notes > 0 and (" " .. UI.Glyph("pencil", "warn", 11)) or "")
                      .. (r.c.whisper and Theme.HexColor("muted", " (w)") or "") .. (r.c.changed and Theme.HexColor("muted", " *") or "")
              end },
            { key = "rank", title = L.LCX_COL_RANK, width = 62, optional = 2,
              text = cell(function(r)
                  local s = Council.session
                  local rank = Council.RankName(r.key)
                  if not rank and s and s.test then
                      rank = L.LCX_RANK_TEST
                      for _, k in ipairs(s.council or {}) do if Names.Same(k, r.key) then rank = L.LCX_RANK_OFFICER end end
                  end
                  return Theme.HexColor("textDim", rank or "–")
              end) },
            { key = "resp", title = L.LCX_COL_ANSWER, width = 96, pillMin = 70,
              text = cell(function(r) return Council.Dot(r.info.c, 7) .. " " .. (r.waiting and L.LCX_WAITING or r.info.t) end),
              pill = function(r)
                  if r.head or r.fold then return nil end
                  if r.waiting then return Theme.Color("warn") end
                  return r.info.c[1], r.info.c[2], r.info.c[3]
              end },
            { key = "prio", title = L.BIS_COL_PRIO, width = 150, optional = 1,
              shown = function() return ns.Bis and ns.Bis.HasData() or false end,
              text = cell(function(r) return CouncilWindow.PrioCell(r) end) },
            { key = "il", title = L.COL_ILVL, width = 42, align = "CENTER", optional = 3,
              text = cell(function(r) return r.c.il and ("%.1f"):format(r.c.il) or Theme.HexColor("muted", "–") end) },
            { key = "diff", title = L.LCX_COL_DIFF, width = 42, align = "CENTER", optional = 4,
              text = cell(function(r)
                  local s = Council.session
                  local item = s and s.items[state.item]
                  local level = item and Items.Level(item.s)
                  local worst
                  for _, g in ipairs(r.c.g or {}) do
                      local l = Items.Level(g)
                      if l and (not worst or l < worst) then worst = l end
                  end
                  if not level or not worst then return Theme.HexColor("muted", "–") end
                  local d = level - worst
                  return Theme.HexColor(d > 0 and "good" or (d < 0 and "bad" or "muted"), (d > 0 and "+" or "") .. math.floor(d))
              end) },
            { key = "gear", title = L.LCX_COL_WEARS, width = 54, optional = 1,
              text = cell(function(r) return (#(r.c.g or {}) == 0) and Theme.HexColor("muted", "–") or "" end),
              iconRow = function(r)
                  if r.head or r.fold or #(r.c.g or {}) == 0 then return nil end
                  local out = {}
                  for k, g in ipairs(r.c.g) do if k <= 2 then out[k] = { texture = Items.Icon(g), item = g } end end
                  return out
              end, iconRowSize = 20, iconRowGap = 3 },
            { key = "roll", title = L.LC_ROLL, width = 40, align = "CENTER", optional = 5,
              text = cell(function(r) return r.c.roll and tostring(r.c.roll) or Theme.HexColor("muted", "–") end) },
            { key = "won", title = L.LCX_COL_WON, width = 58, align = "CENTER",
              text = cell(function(r)
                  local n = Council.WonRecent(r.key, 30)
                  return Theme.HexColor(n >= 3 and "warn" or "text", tostring(n))
              end) },
            { key = "note", title = L.LC_NOTE, flex = true, minWidth = 90,
              text = cell(function(r) return r.c.n and Theme.HexColor("text", r.c.n) or "" end) },
            { key = "votes", title = L.LC_VOTES, width = 44, align = "CENTER",
              text = cell(function(r)
                  if r.waiting then return "" end
                  local s = Council.session
                  if s and Council.VotesHidden(s, state.item) then return Theme.HexColor("muted", "?") end
                  local mine = s and myVote(s, state.item, r.key)
                  if r.votes == 0 then return Theme.HexColor("textDim", "0") end
                  return Theme.HexColor(mine and "warn" or "text", tostring(r.votes))
              end) },
            { key = "vbtn", title = "", width = 76, text = function() return "" end },
        },
        -- the Vote button on every answered row
        decorate = function(line, r)
            local s = Council.session
            local show = s and r and not r.head and not r.fold and not r.waiting and Council.AmCouncil(s)
                and not s.ended and not s.items[state.item].awarded
            if not line.voteBtn then
                if not show then return end
                line.voteBtn = UI.Button(line, L.LC_VOTE, 66, 22, function(self)
                    local cur = Council.session
                    local row = self.row
                    if not cur or not row then return end
                    Council.Vote(state.item, row.key, not myVote(cur, state.item, row.key))
                end)
                line.voteBtn:SetPoint("RIGHT", -8, 0)
                line.voteBtn:SetFrameLevel(line:GetFrameLevel() + 5)
            end
            line.voteBtn:SetShown(show or false)
            if not show then return end
            line.voteBtn.row = r
            local mine = myVote(s, state.item, r.key)
            line.voteBtn:SetText(mine and (UI.Glyph("check", "accent", 11) .. " " .. L.LCX_VOTED) or L.LC_VOTE)
            if line.voteBtn.SetBackdropBorderColor then line.voteBtn:SetBackdropBorderColor(Theme.Color(mine and "accent" or "border")) end
            line.voteBtn:SetEnabled(s.selfVote or not Names.Same(r.key, Names.Me()))
        end,
        rowMark = function(r)
            if r.key == state.selected and not r.head and not r.fold then return "accent", 0.1 end
        end,
        onClick = function(row, button)
            if row.fold then
                local f = filter()
                f.pass = not f.pass
                refresh()
                return
            end
            if row.head then return end
            state.selected = row.key
            refresh()
            if button == "RightButton" then candidateMenu(row) end
        end,
        isSelected = function(row) return row.key == state.selected and not row.head end,
        onEnter = playerTip,
    })
    list:SetPoint("TOPLEFT", NAV_W + 14, -HEAD_H - 66)
    list:SetPoint("BOTTOMRIGHT", -14, BAND_H + 24)
    list:SetEmptyText(L.LC_NO_ANSWERS)

    frame.outsider = UI.Text(frame, 13, "textDim", "CENTER")
    frame.outsider:SetPoint("CENTER", NAV_W / 2, 0)
    frame.outsider:SetWidth(560)
    frame.outsider:SetWordWrap(true)
    frame.outsider:Hide()
    local answerAgain = UI.Button(frame, L.LC_OPEN_POPUP, 160, 26, function() if ns.CouncilPopup then ns.CouncilPopup.Show() end end)
    answerAgain:SetPoint("TOP", frame.outsider, "BOTTOM", 0, -12)
    frame.outsider:HookScript("OnShow", function() answerAgain:Show() end)
    frame.outsider:HookScript("OnHide", function() answerAgain:Hide() end)
    answerAgain:Hide()
    frame:HookScript("OnShow", refresh)
end

function CouncilWindow.Show()
    if not frame then create() end
    frame:Show()
    refresh()
end

-- Opens the window on the queue (after Alt-click or drag & drop)
function CouncilWindow.ShowQueue()
    if Council.session and not Council.session.ended then
        if not frame or not frame:IsShown() then return end
    end
    state.prep = true
    CouncilWindow.Show()
end

-- Opens the window on one item of the session (loot master list, page)
function CouncilWindow.ShowItem(i)
    local s = Council.session
    if s and s.items[i] then state.item, state.selected, state.prep = i, nil, false end
    CouncilWindow.Show()
end

function CouncilWindow.Frame() return frame end

-- the real window as a preview (settings): its own instance, drawn with a sample session
function CouncilWindow.Preview(parent, w, h)
    local sf, sl, ss = frame, list, state
    frame, list, state, previewing = nil, nil, { item = 2, selected = nil, prep = false }, true
    local ok, err = pcall(create)
    local pv = { frame = frame, list = list, state = state }
    frame, list, state, previewing = sf, sl, ss, false
    if not ok then error(err) end
    local f = pv.frame
    f:SetParent(parent)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    f:SetSize(w or 860, h or 460)
    f:EnableMouse(false)
    f:Show()
    return pv
end
function CouncilWindow.PaintPreview(pv, s)
    local sf, sl, ss, sS = frame, list, state, Council.session
    frame, list, state, Council.session, previewing = pv.frame, pv.list, pv.state, s, true
    local ok, err = pcall(refresh)
    ns.OnUpdate(pv.frame, "CouncilWindow.lua:tick", nil)
    frame, list, state, Council.session, previewing = sf, sl, ss, sS, false
    if not ok then error(err) end
end
function CouncilWindow.State() return state end

function CouncilWindow.Toggle()
    if frame and frame:IsShown() then frame:Hide() else CouncilWindow.Show() end
end

ns.On("LG_COUNCIL_START", function(_, s)
    state.selected, state.prep = nil, false
    state.item = Council.ItemOrder(s)[1] or 1
    if ns.Database.Settings().modules.council == false then return end
    if Council.AmCouncil(s) then CouncilWindow.Show() end
end)
-- (once per 0.1 s at most: a whole raid answers at the same moment; never put off further)
local refreshDue
ns.On("LG_COUNCIL", function()
    if refreshDue then return end
    refreshDue = true
    ns.After(0.1, function() refreshDue = nil; refresh() end)
end)
ns.On("LG_ITEMS", function() refresh() end)
ns.On("GROUP_ROSTER_UPDATE", function() ns.Debounce("council-window", 0.5, refresh) end)
ns.On("BAG_UPDATE_DELAYED", function()
    if frame and frame:IsShown() and prepVisible() then ns.Debounce("council-bags", 0.5, refresh) end
end)
