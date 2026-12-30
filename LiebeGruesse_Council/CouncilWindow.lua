-- Council window: the items on the left in three parts that fold (open, to trade,
-- done; least trade time first), the players of the chosen item as suggestions with
-- the reason per player (BisPanel.lua), a Vote button on every row, the award at the
-- bottom – after an award the window jumps to the next item nobody got yet. "–" folds
-- it into the small loot bar (Companion.lua); the answer window docks to its side.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

local CouncilWindow = {}
ns.CouncilWindow = CouncilWindow

local frame, list
local state = { item = 1, selected = nil, prep = false }
local previewing   -- building / drawing the preview instance of the settings
local NAV_W, NAV_SMALL, HEAD_H, BAND_H = 236, 64, 40, 44
local NARROW = 880      -- below: the items as icons, fewer buttons in the head
local MIN_W, MIN_H = 760, 420      -- never smaller: every column has room

---------------------------------------------------------------------------
-- Folded parts, the same in the window and in the loot bar (saved)
---------------------------------------------------------------------------
local Fold = {}
ns.CouncilFold = Fold
local function folds()
    local st = ns.Database.Settings()
    st.lcFold = st.lcFold or { done = true, wait = true, pass = true }
    return st.lcFold
end
function Fold.Is(key) return folds()[key] and true or false end
function Fold.Toggle(key)
    folds()[key] = not folds()[key]
    CouncilWindow.Refresh()
    if ns.CouncilBar then ns.CouncilBar.Layout() end
end
-- the head line of a part: arrow, name, number; h:Set(key, text, n [, small])
function Fold.Head(parent, onClick)
    local h = CreateFrame("Button", nil, parent)
    h:SetHeight(26)
    local bg = UI.Fill(h, "input", "BACKGROUND"); bg:SetAllPoints()
    h.hl = UI.Fill(h, "hover", "HIGHLIGHT"); h.hl:SetAllPoints()
    local rule = UI.Fill(h, "borderDim", "BORDER")
    UI.Hair(rule); rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT")
    h.arrow = UI.Icon(h, "chevron-down", 10, "textDim")
    h.arrow:SetPoint("LEFT", 10, 0)
    h.text = UI.Text(h, 10.5, "textDim", "LEFT", nil, true)
    h.text:SetPoint("LEFT", 26, 0); h.text:SetPoint("RIGHT", -8, 0)
    h.text:SetWordWrap(false)
    h:SetScript("OnClick", function(self) ns.Safe(onClick or Fold.Toggle, self.key) end)
    h:SetScript("OnEnter", function(self)
        if self.small then UI.Tooltip(self, self.label .. " · " .. self.n) end
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function h:Set(key, text, n, small)
        self.key, self.label, self.n, self.small = key, text, n, small
        Theme.SetIcon(self.arrow, Fold.Is(key) and "chevron-right" or "chevron-down")
        self.text:SetText((small and "" or (text .. "  ")) .. Theme.HexColor("muted", tostring(n)))
    end
    return h
end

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
    st.lcFilter = st.lcFilter or { removed = true }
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
        return (ns.Bis and ns.Bis.Rewards(s) and L.LCX_QUEST or L.LCX_TOKEN) .. (cls and (" · " .. cls) or "")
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

local function display(key, c)
    local g = ns.Guild.Find(key)
    return ns.ColorName(g and g.name or (c and c.name) or Names.Display(key), (g and g.class) or (c and c.c))
end

-- the waiting raiders of an item: { key, name, class }
local function waitingOf(s, i)
    local out, seen = {}, s.cand[i] or {}
    local function add(key, name, class) if not seen[key] then out[#out + 1] = { key = key, name = name, class = class } end end
    if s.test then
        for _, f in ipairs(Council.testFakes or {}) do add(f.key, f.name, f.class) end
    else
        for unit, key, name in ns.GroupUnits() do
            local _, class = ns.Call(UnitClass, unit)
            add(key, name, class)
        end
    end
    table.sort(out, function(a, b) return tostring(a.name) < tostring(b.name) end)
    return out
end

-- the names, for the list: class colour, removed, council notes, whispered, changed
local function rowName(key, c)
    local name
    if c.removed then name = Theme.HexColor("muted", Names.Display(c.name or key) .. " " .. L.LC_REMOVED_TAG)
    else name = display(key, c) end
    local notes = ns.CouncilNotes and ns.CouncilNotes.Count(key) or 0
    return name .. (notes > 0 and (" " .. UI.Glyph("pencil", "warn", 11)) or "")
        .. (c.whisper and Theme.HexColor("muted", " (w)") or "") .. (c.changed and Theme.HexColor("muted", " *") or "")
end

-- the players of the item shown, best first: the suggestion's order (guild lists), or by
-- answer and votes. Who wears it already, has better, was left out or let the time run
-- out comes last without a number. Then the folded parts: not answered yet, passed.
local function rows()
    local s = Council.session
    local result = {}
    if not s or not s.items[state.item] then return result end
    local i = state.item
    local item = s.items[i]
    local open = not item.awarded and not s.ended
    local suggest, hasLists = ns.CouncilPlayers.Suggest(), ns.Bis and ns.Bis.HasData()
    local hidden, member = Council.VotesHidden(s, i), Council.AmCouncil(s)
    local missed = {}
    if hasLists and not item.awarded then for _, x in ipairs(ns.Bis.NotPressed(s, i)) do missed[x.key] = true end end
    -- (one look per player: the ranking has done it for most)
    local place, evs = {}, {}
    if suggest then for k, ev in ipairs(ns.Bis.Ranking(s, i)) do place[ev.key], evs[ev.key] = k, ev end end
    local cands, passed = {}, {}
    for key, c in pairs(s.cand[i]) do
        local info, order = Council.ResponseInfo(c.r, s)
        local row = { kind = "cand", key = key, c = c, info = info, order = order, votes = voteCount(s, i, key), name = rowName(key, c) }
        if c.r == "pass" or c.r == "autopass" then
            row.kind = "pass"
            passed[#passed + 1] = row
        elseif not c.removed or filter().removed then
            if hasLists then row.ev = evs[key] or ns.Bis.Candidate(s, i, key, c) end
            row.last = c.removed or c.r == "none" or (suggest and row.ev and row.ev.out) or false
            row.dim, row.hidden, row.mine = row.last, hidden, myVote(s, i, key)
            row.missed = missed[key]
            row.mayVote = member and open
            row.voteOk = s.selfVote or not Names.Same(key, Names.Me())
            row.selected = key == state.selected
            cands[#cands + 1] = row
        end
    end
    local TO = ns.Bis and ns.Bis.TIER_ORDER or {}
    table.sort(cands, function(a, b)
        if a.last ~= b.last then return not a.last end
        local pa, pb = place[a.key] or 999, place[b.key] or 999
        if pa ~= pb then return pa < pb end
        if a.order ~= b.order then return a.order < b.order end
        local ta, tb = a.ev and TO[a.ev.tier] or 3, b.ev and TO[b.ev.tier] or 3
        if ta ~= tb then return ta < tb end
        if a.votes ~= b.votes and not hidden then return a.votes > b.votes end
        if (a.c.il or 0) ~= (b.c.il or 0) then return (a.c.il or 0) > (b.c.il or 0) end
        return tostring(a.key) < tostring(b.key)
    end)
    for k, row in ipairs(cands) do
        if suggest and not row.last then row.n = k end
        result[#result + 1] = row
    end
    local waiting = waitingOf(s, i)
    if #waiting > 0 then
        result[#result + 1] = { kind = "fold", fold = "wait", n = #waiting, text = open and L.LCX_WAIT_CAP or L.LCX_NEVER_CAP }
        if not Fold.Is("wait") then
            local info = Council.ResponseInfo("wait", s)
            for _, x in ipairs(waiting) do
                local c = { name = x.name, c = x.class, g = {} }
                result[#result + 1] = { kind = "wait", key = x.key, c = c, info = info, votes = 0, waiting = true, name = rowName(x.key, c) }
            end
        end
    end
    if #passed > 0 then
        table.sort(passed, function(a, b)
            if a.c.r ~= b.c.r then return a.c.r == "pass" end
            return tostring(a.c.name or a.key) < tostring(b.c.name or b.key)
        end)
        result[#result + 1] = { kind = "fold", fold = "pass", n = #passed, text = L.LCX_PASS_CAP }
        if not Fold.Is("pass") then for _, row in ipairs(passed) do result[#result + 1] = row end end
    end
    return result
end

-- the player the award button gives to: the one picked, else the most votes; without
-- votes or with a tie the first of the list
local function awardTarget(all)
    local s = Council.session
    if not s or not s.items[state.item] then return nil end
    local i = state.item
    if state.selected and s.cand[i][state.selected] then return state.selected end
    local best, bv
    for _, row in ipairs(all or rows()) do
        if row.kind == "cand" and not row.c.removed and (not best or row.votes > bv) then best, bv = row.key, row.votes end
    end
    return best
end

---------------------------------------------------------------------------
-- Right-click menus
---------------------------------------------------------------------------
local function candidateMenu(row)
    local s = Council.session
    if not s or row.fold then return end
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
    local entries = { { title = Items.Link(item.s) or Items.NameText and Items.NameText(item.s) or "" } }
    -- given, still to hand over (the "Trade" button has no room in a narrow window)
    if ml and item.awarded and ns.CouncilBar then
        for _, r in ipairs(ns.CouncilBar.Rows()) do
            if r.sessionIndex == i and r.state == "trade" then
                entries[#entries + 1] = { text = L.LCW_OPEN_TRADE:format(Names.Display(r.to)), func = function() ns.CouncilBar.OpenTrade(r) end }
                entries[#entries + 1] = { text = L.LCS_MARK_TRADED, func = function() ns.CouncilBar.Toggle(r) end }
                entries[#entries + 1] = { divider = true }
            end
        end
    end
    -- your own answers: the window opens again
    if not s.ended and ns.CouncilPopup then
        entries[#entries + 1] = { text = L.LC_OPEN_POPUP, func = function() ns.CouncilPopup.Show(true) end }
        entries[#entries + 1] = { divider = true }
    end
    -- (a narrow window has no room for these in its head)
    if frame and frame.narrow then
        if ml then
            entries[#entries + 1] = { text = L.LCX_MORE_TIME, tip = L.LCX_MORE_TIME_TIP, func = function() Council.AddTime(30) end }
            entries[#entries + 1] = { text = L.LCB_ADD_ALL, tip = L.LCB_TIP_ADD_ALL, func = function() CouncilWindow.AddAll() end }
        end
        if Council.AmCouncil(s) or Council.MayExportRaid() then
            entries[#entries + 1] = { text = L.LCW2_BTN, tip = L.LCW2_TIP, func = function() Council.ExportForWebsite() end }
        end
    end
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
    entries[#entries + 1] = { text = L.LC_FILTER_PASS, checked = not Fold.Is("pass"), func = function() Fold.Toggle("pass") end }
    entries[#entries + 1] = { text = L.LC_FILTER_WAITING, checked = not Fold.Is("wait"), func = function() Fold.Toggle("wait") end }
    entries[#entries + 1] = { text = L.LC_FILTER_REMOVED, checked = f.removed, func = function() f.removed = not f.removed; CouncilWindow.Refresh() end }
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
local NAV_ROW = 46
local function navRow(k)
    local b = frame.navRows[k]
    if b then return b end
    b = CreateFrame("Button", nil, frame.navBody)
    b:SetHeight(NAV_ROW)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.sel = UI.Fill(b, "accent", "BACKGROUND")
    b.sel:SetAllPoints(); b.sel:SetAlpha(0.12)
    b.bar = UI.Fill(b, "accent", "ARTWORK")
    b.bar:SetWidth(2); b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT")
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
    b.icon = UI.ItemIcon(b, 30)
    b.icon:EnableMouse(false)
    b.name = UI.Text(b, 12, "text", nil, nil, true)
    b.name:SetHeight(15); b.name:SetWordWrap(false)
    b.sub = UI.Text(b, 10.5, "textDim")
    b.sub:SetHeight(13); b.sub:SetWordWrap(false)
    -- how many didn't press BiS although it is BiS for them
    b.warn = UI.Text(b, 10.5, "warn", "RIGHT", nil, true)
    b.warn:SetPoint("BOTTOMRIGHT", -12, 8)
    b.warnHit = CreateFrame("Button", nil, b)
    b.warnHit:SetFrameLevel(b:GetFrameLevel() + 4)
    b.warnHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.warnHit:SetScript("OnEnter", function(self) if CouncilWindow.MissedTip then ns.Safe(CouncilWindow.MissedTip, self, b.i) end end)
    b.warnHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.warnHit:SetScript("OnClick", function(_, button) local fn = b:GetScript("OnClick"); if fn then fn(b, button) end end)
    -- what the guild's lists say: "P1 ×3" = BiS for three here, else its best tier
    b.tag = UI.RoundFill(b, 3)
    b.tag:SetHeight(15)
    b.tag:SetFrameLevel(b:GetFrameLevel() + 3)
    b.tag.text = UI.Text(b.tag, 10, "text", "CENTER", nil, true)
    b.tag.text:SetPoint("CENTER", 0, 0)
    b:SetScript("OnEnter", function(self)
        if not self.s then return end
        Items.ShowTooltip(self, self.s)
        if self.tips and #self.tips > 0 and GameTooltip:IsShown() then
            GameTooltip:AddLine(" ")
            for _, line in ipairs(self.tips) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.navRows[k] = b
    return b
end

-- numbers of an item that cost a look at every raider (P1 in the group, who didn't press
-- BiS): kept until its answers change, at most 15 s
local counted = setmetatable({}, { __mode = "k" })
local function bisCounts(s, i)
    local item = s.items[i]
    if not ns.Bis or not ns.Bis.HasData() or item.awarded or (item.ty == "token" and not ns.Bis.Becomes(item.s)) then return 0, nil end
    local n, sum = 0, 0
    for _, c in pairs(s.cand[i] or {}) do
        local _, order = Council.ResponseInfo(c.r, s)
        n, sum = n + 1, sum + (order or 0) * (order or 0) + (c.removed and 1000 or 0)
    end
    local sig = n .. ":" .. sum .. ":" .. tostring(item.s)
    counted[s] = counted[s] or {}
    local have = counted[s][i]
    if not have or have.sig ~= sig or GetTime() - have.at > 15 then
        have = { sig = sig, at = GetTime(), missed = #ns.Bis.NotPressed(s, i), p1 = ns.Bis.P1InGroup(item.s) }
        counted[s][i] = have
    end
    return have.missed, have.p1
end

-- the badge of an item: its text, the tier (its colour); nil: not on the lists
local function itemBadge(item, p1)
    if (p1 or 0) > 0 then return "P1 ×" .. p1, "p1" end
    local tiers = p1 and ns.Bis.ItemTiers(item.s)
    for _, t in ipairs({ "p2", "p3" }) do if tiers and #(tiers[t] or {}) > 0 then return t:upper(), t end end
    if tiers and #(tiers.p1 or {}) > 0 then return "P1", "none" end      -- (for nobody here)
end

-- the items in their parts: open, to trade, done (the loot master knows what was handed over)
local PARTS = { "open", "trade", "done" }
local PART_TEXT = { open = "LCX_PART_OPEN", trade = "LCX_PART_TRADE", done = "LCX_PART_DONE" }
function Fold.PartText(key) return L[PART_TEXT[key]] end
function Fold.PartOf(st) return (st == "open" or st == "trade") and st or "done" end
Fold.PARTS = PARTS

local function refreshNav(s)
    local small = frame.narrow
    local byItem = {}
    if not previewing and Council.AmML(s) and ns.CouncilBar then
        for _, row in ipairs(ns.CouncilBar.Rows()) do if row.sessionIndex then byItem[row.sessionIndex] = row end end
    end
    local parts = { open = {}, trade = {}, done = {} }
    for _, i in ipairs(Council.ItemOrder(s)) do
        local item = s.items[i]
        local part = byItem[i] and Fold.PartOf(byItem[i].state) or ((item.awarded or s.ended) and "done" or "open")
        table.insert(parts[part], i)
    end
    local y, k, h, selTop = 0, 0, 0, nil
    local rowH = small and 52 or NAV_ROW
    local group = CouncilWindow.GroupSize(s)
    for _, part in ipairs(PARTS) do
        if #parts[part] > 0 then
            h = h + 1
            local head = frame.navHeads[h]
            if not head then head = Fold.Head(frame.navBody); frame.navHeads[h] = head end
            head:Set(part, Fold.PartText(part), #parts[part], small)
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", 0, -y); head:SetPoint("TOPRIGHT", 0, -y)
            head:Show()
            y = y + head:GetHeight()
            for _, i in ipairs(Fold.Is(part) and {} or parts[part]) do
                k = k + 1
                local item = s.items[i]
                local b = navRow(k)
                b.s, b.i = item.s, i
                b.icon:SetItem(item.s)
                local hex, info = qualityHex(item.s)
                b.name:SetText(hex .. (info and info.name or L.LOADING) .. "|r")
                local left = Council.TradeLeft(s, i)
                local bits, tips, missed, badge, tier = {}, {}, 0, nil, nil
                if left and part ~= "done" then bits[#bits + 1] = leftText(left) end
                if item.awarded then
                    bits[#bits + 1] = UI.Glyph(part == "trade" and "arrow-left-right" or "check", part == "trade" and "accent" or "good", 10)
                        .. " " .. display(item.awarded, s.cand[i][item.awarded])
                else
                    local want, answered = 0, 0
                    for _, c in pairs(s.cand[i] or {}) do
                        answered = answered + 1
                        if c.r ~= "pass" and c.r ~= "autopass" and c.r ~= "none" then want = want + 1 end
                    end
                    bits[#bits + 1] = (item.ty == "set" or item.ty == "token") and L.LCX_SET_CAN:format(want) or L.LCX_WANT:format(want)
                    local notes = Council.AmCouncil(s) and ns.CouncilPlayers.NoteCount(s, i) or 0
                    if notes > 0 then
                        bits[#bits + 1] = ns.CouncilPlayers.NoteGlyph(11) .. " " .. ns.CouncilPlayers.NoteText(tostring(notes))
                        tips[#tips + 1] = notes == 1 and L.LCX_NAV_NOTE or L.LCX_NAV_NOTES:format(notes)
                    end
                    if not s.ended and group > answered then bits[#bits + 1] = L.LCX_WAITING_N:format(group - answered) end
                    local p1
                    missed, p1 = bisCounts(s, i)
                    badge, tier = itemBadge(item, p1)
                    if p1 then tips[#tips + 1] = p1 > 0 and L.BIS_NAV_P1:format(p1) or L.BIS_NAV_NO_P1 end
                    if missed > 0 then tips[#tips + 1] = L.BIS_NAV_MISSED:format(missed) end
                end
                b.tips = tips
                b.warn:SetText(missed > 0 and (UI.Glyph("triangle-alert", "warn", 11) .. " " .. missed) or "")
                -- to trade: "Trade"; done: the box of the loot bar (a click takes the tick back)
                local barRow = part ~= "open" and byItem[i] or nil
                if barRow and not b.box then
                    b.box = ns.CouncilBar.Box(b)
                    b.box:SetPoint("RIGHT", -12, 0)
                end
                local toTrade = barRow ~= nil and part == "trade"
                if toTrade and not b.trade then
                    b.trade = ns.CouncilBar.TradeButton(b)
                    b.trade:SetPoint("RIGHT", -10, 0)
                end
                if b.trade then b.trade.row = barRow; b.trade:SetShown(toTrade and not small) end
                if b.box then
                    b.box:SetShown(barRow ~= nil and not toTrade and not small)
                    if barRow then ns.CouncilBar.PaintBox(b.box, barRow) end
                end
                b.tag:SetShown(badge ~= nil)
                if badge then
                    local hex = ns.Bis.TIER_HEX[tier]
                    local r, g, bl = tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
                    b.tag.text:SetText(small and badge:sub(1, 2) or badge)
                    b.tag.text:SetTextColor(r, g, bl)
                    b.tag:SetWidth(math.max(22, math.ceil(b.tag.text:GetStringWidth() or 20) + 10))
                    b.tag:ClearAllPoints()
                    -- (narrow: on the icon's corner, on a dark ground)
                    if small then b.tag:SetPoint("TOPRIGHT", b.icon, "TOPRIGHT", 9, 3); b.tag:SetBackdropColor(0.07, 0.07, 0.08, 0.95)
                    else b.tag:SetPoint("TOPRIGHT", -12, -7); b.tag:SetBackdropColor(r, g, bl, 0.2) end
                end
                b.icon:ClearAllPoints(); b.name:ClearAllPoints(); b.sub:ClearAllPoints()
                b.name:SetShown(not small)
                b.warn:SetShown(not small)
                -- (narrow: the triangle is the line under the icon)
                b.warnHit:SetShown(missed > 0)
                b.warnHit:ClearAllPoints()
                if small then b.warnHit:SetPoint("BOTTOMLEFT"); b.warnHit:SetPoint("BOTTOMRIGHT", -6, 0); b.warnHit:SetHeight(17)
                else b.warnHit:SetPoint("BOTTOMRIGHT", -6, 2); b.warnHit:SetSize(44, 22) end
                if small then
                    b.icon:SetPoint("TOP", -2, -5)
                    b.sub:SetPoint("BOTTOMLEFT", 2, 3); b.sub:SetPoint("BOTTOMRIGHT", -6, 3)
                    b.sub:SetJustifyH("CENTER")
                    b.sub:SetText(missed > 0 and (UI.Glyph("triangle-alert", "warn", 10) .. " " .. missed)
                        or (part == "done" and UI.Glyph("check", "good", 10)) or (left and leftText(left):gsub(" h", "")) or "")
                else
                    local right = (toTrade and -(b.trade:GetWidth() + 18)) or (barRow and -36) or (missed > 0 and -44) or -10
                    b.icon:SetPoint("LEFT", 12, 0)
                    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 9, -1); b.name:SetPoint("RIGHT", badge and -(b.tag:GetWidth() + 18) or (barRow and right or -10), 0)
                    b.sub:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 9, -17); b.sub:SetPoint("RIGHT", right, 0)
                    b.sub:SetJustifyH("LEFT")
                    b.sub:SetText(table.concat(bits, Theme.HexColor("muted", " · ")))
                end
                local on = i == state.item
                if on then selTop = y end
                b.sel:SetShown(on); b.bar:SetShown(on)
                b:SetAlpha((part == "done" and not on) and 0.62 or 1)
                b:SetHeight(rowH)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", 0, -y); b:SetPoint("TOPRIGHT", 0, -y)
                b:SetScript("OnClick", function(_, button)
                    state.item = i; state.selected = nil; CouncilWindow.Refresh()
                    if button == "RightButton" then itemMenu(i) end
                end)
                b:Show()
                y = y + rowH
            end
        end
    end
    for n = k + 1, #frame.navRows do frame.navRows[n]:Hide() end
    for n = h + 1, #frame.navHeads do frame.navHeads[n]:Hide() end
    -- the list scrolls when the items do not fit; the chosen one stays in view
    frame.navBody:SetHeight(math.max(1, y))
    local sc = frame.navScroll
    local room = sc:GetHeight() or 0
    if room > rowH then
        local max = math.max(0, y - room)
        local cur = math.min(max, sc:GetVerticalScroll() or 0)
        if selTop and state.navShown ~= state.item then
            if selTop < cur + 26 then cur = math.max(0, selTop - 26)
            elseif selTop + rowH > cur + room then cur = math.min(max, selTop + rowH - room) end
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
-- where everything sits: by the window's width and height
local function place(prep, foot, missed)
    local narrow = (frame:GetWidth() or 900) < NARROW
    frame.narrow = narrow
    local nav = narrow and NAV_SMALL or NAV_W
    frame.nav:SetWidth(nav)
    frame.navFoot:SetShown(foot and not narrow)
    frame.navScroll:SetPoint("BOTTOMRIGHT", frame.nav, "BOTTOMRIGHT", -1, (foot and not narrow) and 45 or 1)
    frame.itemIcon:SetPoint("TOPLEFT", nav + 14, -HEAD_H - 12)
    frame.missed:SetPoint("TOPLEFT", nav + 14, -HEAD_H - 60)
    frame.band:SetPoint("BOTTOMLEFT", nav + 14, 12)
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", nav + 14, -HEAD_H - (missed and 92 or 62))
    list:SetPoint("BOTTOMRIGHT", -14, BAND_H + 20)
    frame.outsider:SetPoint("CENTER", nav / 2, 0)
    frame.outsider:SetWidth(math.min(560, math.max(200, (frame:GetWidth() or 900) - nav - 60)))
end

local function refresh()
    if not frame or not frame:IsShown() then return end
    local s = Council.session
    local prep = prepVisible()
    frame.prep:SetShown(prep)
    frame.nav:SetShown(not prep)
    for _, region in ipairs({ frame.itemIcon, frame.itemName, frame.itemInfo, frame.later, frame.itemMore, frame.band, frame.prioTip, list }) do
        region:SetShown(not prep)
    end
    local ticking = s and not s.ended and not prep
    ns.OnUpdate(frame, "CouncilWindow.lua:tick", ticking and CouncilWindow.Tick or nil)
    updatePrepButtons()
    if prep then
        frame.missed:Hide()
        frame.min:Hide()
        frame.outsider:Hide()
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
    local outsider = not Council.AmCouncil(s)
    local ml = Council.AmML(s) and not s.ended
    frame.min:SetShown(not outsider and not s.ended)
    place(prep, ml, CouncilWindow.DrawMissed(s, i, outsider))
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
    local prio = not outsider and CouncilWindow.PrioLine(item)
    if prio then parts[#parts + 1] = prio end
    frame.itemInfo:SetText(table.concat(parts, " · "))
    frame.later:SetShown(ml and not item.awarded)
    frame.webExport:SetShown(not frame.narrow and (Council.AmCouncil(s) or Council.MayExportRaid()))
    frame.webExport:ClearAllPoints()
    frame.webExport:SetPoint("RIGHT", frame.itemMore, "LEFT", -8, 0)
    local right = frame.webExport:IsShown() and frame.webExport or frame.itemMore
    frame.later:ClearAllPoints()
    frame.later:SetPoint("RIGHT", right, "LEFT", -8, 0)
    CouncilWindow.UpdateStats()
    -- raiders outside the council: only their own answer
    list:SetShown(not outsider)
    frame.band:SetShown(not outsider)
    frame.outsider:SetShown(outsider)
    if outsider then
        local mine = s.mine and s.mine[i]
        local r = mine and Council.ResponseInfo(mine, s)
        frame.outsider:SetText(L.LC_ONLY_COUNCIL .. "\n\n" .. (r and L.LC_YOUR_ANSWER:format(ns.Hex(r.c[1], r.c[2], r.c[3], r.t))
            or L.LC_NO_ANSWER_YET))
        return
    end
    local all = rows()
    list:SetRows(all, s, i)
    -- the band: the votes against the suggestion, what happens next, and the award
    local target = awardTarget(all)
    frame.award:SetShown(ml and not item.awarded and target ~= nil)
    if target then
        local c = s.cand[i][target]
        frame.award:SetWidth(120)
        frame.award:SetText(L.LCX_AWARD_TO:format(Names.Display(c and c.name or target)))
    end
    frame.band.text:SetPoint("RIGHT", frame.award:IsShown() and frame.award or frame.band, frame.award:IsShown() and "LEFT" or "RIGHT", -12, 0)
    if item.awarded then
        frame.band.text:SetText(UI.Glyph("check", "good", 11) .. "  " .. L.LCX_GIVEN_BAND:format(display(item.awarded, s.cand[i][item.awarded])))
        return
    end
    local second
    local nextI = Council.NextOpen(s, i)
    local nextName = nextI and Items.Info(s.items[nextI].s)
    if ml and nextName and Council.Config().jumpNext ~= false then second = L.LCX_JUMP:format(Theme.HexColor("text", nextName.name))
    elseif ml then second = L.LCX_LAST_ITEM
    else second = L.LCX_COUNCIL_BAND:format(Theme.HexColor("text", mlName)) end
    second = Theme.HexColor("muted", second)
    -- (a note of the one the award goes to comes before what happens next)
    local c = target and s.cand[i][target]
    local note = ns.CouncilPlayers.Note(c)
    if note then second = ns.CouncilPlayers.NoteGlyph(11) .. " " .. display(target, c) .. ": " .. ns.CouncilPlayers.NoteText(note) end
    frame.band.text:SetText(CouncilWindow.VoteLine(s, i, all) .. "\n" .. second)
end
CouncilWindow.Refresh = refresh

---------------------------------------------------------------------------
-- BiS & Prio: the prio in the item's line, who didn't press BiS, votes against suggestion
---------------------------------------------------------------------------
-- P1 and the icons of its specs, P2 … for the item's line; its tooltip has the names and
-- says from when the list is
function CouncilWindow.PrioLine(item)
    local Bis = ns.Bis
    frame.prioTip.lines = nil
    if not Bis or not Bis.HasData() then return nil end
    local d, tiers = Bis.Data(), Bis.ItemTiers(item.s)
    local parts, tip = {}, {}
    -- as many icons as the line has room for (kind, item level and time stand before them)
    local used = 0
    for _, t in ipairs(Bis.TIERS) do if tiers and #(tiers[t] or {}) > 0 then used = used + 1 end end
    local room = (frame.itemInfo:GetWidth() or 0) - 230 - used * 45
    local most = math.max(3, math.min(10, math.floor(room / 18 / math.max(1, used))))
    for _, t in ipairs(Bis.TIERS) do
        local specs = tiers and tiers[t] or {}
        if #specs > 0 then
            parts[#parts + 1] = Bis.TierText(t) .. " " .. Bis.SpecIcons(specs, most, 14)
            tip[#tip + 1] = Bis.TierText(t) .. "  " .. Bis.SpecIcons(specs, 99, 14, true)
        end
    end
    if #parts == 0 then tip[1] = L.BIS_NOT_ON_LIST end
    tip[#tip + 1] = L.BIS_STRIP_FROM:format(Bis.When(d.ex))
    if tiers and tiers.ov then tip[#tip + 1] = Theme.HexColor("warn", L.BIS_STRIP_ITEM_OV) end
    frame.prioTip.title, frame.prioTip.lines = L.BIS_STRIP:format(d.phaseName or d.phase or "?"), tip
    if #parts == 0 then return Theme.HexColor("muted", L.BIS_NOT_ON_LIST) end
    return table.concat(parts, "  ")
end

-- "Didn't press BiS  Bela (Upgrade), Yu (no answer yet)"; true when there is somebody
-- one line per player: "Elara · Arms   pressed Upgrade" / "no answer yet"
function CouncilWindow.MissedLines(s, who)
    for _, x in ipairs(who) do
        local info = x.answer and Council.ResponseInfo(x.answer, s)
        local spec = ns.Bis.SpecOf(x.key, x.class)
        local icon = spec and ns.Bis.SpecIcon(spec, 14)
        GameTooltip:AddDoubleLine((icon and (icon .. " ") or "") .. ns.ColorName(Names.Display(x.name), x.class),
            info and L.BIS_MISSED_PRESSED:format(ns.Hex(info.c[1], info.c[2], info.c[3], info.t)) or L.BIS_SUGG_NO_ANSWER,
            1, 1, 1, 0.75, 0.75, 0.75)
    end
end
-- the triangle of an item (list on the left) and the line over the players: everybody
local function missedTip(owner, i)
    local s = Council.session
    if not s or not s.items[i] then return end
    ns.TipOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(UI.Glyph("triangle-alert", "warn", 13) .. " " .. Theme.HexColor("warn", L.BIS_MISSED))
    GameTooltip:AddLine(Items.Link(s.items[i].s) or Items.NameText(s.items[i].s) or "", 1, 1, 1)
    GameTooltip:AddLine(L.BIS_SUGG_MISSED_CAP, 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(" ")
    CouncilWindow.MissedLines(s, ns.Bis.NotPressed(s, i))
    GameTooltip:Show()
end
CouncilWindow.MissedTip = missedTip
-- the triangle beside an answer: this player
local function warnTip(owner, row)
    local s = Council.session
    if not s or not s.items[state.item] then return end
    ns.TipOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(UI.Glyph("triangle-alert", "warn", 13) .. " " .. Theme.HexColor("warn", L.BIS_MISSED))
    GameTooltip:AddLine(display(row.key, row.c), 1, 1, 1)
    local spec = row.ev and row.ev.spec or ns.Bis.SpecOf(row.key, row.c.c)
    GameTooltip:AddLine(L.BIS_MISSED_WHY:format(ns.Bis.SpecName(spec, true)), 0.9, 0.9, 0.9, true)
    local r = row.c.r
    GameTooltip:AddLine((r == "none" or r == "wait") and L.BIS_MISSED_NONE
        or L.BIS_MISSED_ANSWER:format(ns.Hex(row.info.c[1], row.info.c[2], row.info.c[3], row.info.t)), 0.9, 0.9, 0.9, true)
    GameTooltip:Show()
end

function CouncilWindow.DrawMissed(s, i, outsider)
    local box = frame.missed
    local who = not outsider and not s.items[i].awarded and ns.Bis and ns.Bis.HasData() and ns.Bis.NotPressed(s, i) or {}
    box:SetShown(#who > 0)
    if #who == 0 then return false end
    local names = {}
    for k, x in ipairs(who) do
        local info = x.answer and Council.ResponseInfo(x.answer, s)
        names[k] = ns.ColorName(Names.Display(x.name), x.class) .. Theme.HexColor("textDim", " (" .. (info and info.t or L.BIS_SUGG_NO_ANSWER) .. ")")
    end
    box.i = i
    box.text:SetText(UI.Glyph("triangle-alert", "warn", 12) .. " " .. Theme.HexColor("warn", L.BIS_MISSED) .. "   " .. table.concat(names, ", "))
    return true
end

-- "The votes agree: Ali has 3 of 4 votes." / "Most votes: Nia (3) · Suggestion: Ali"
function CouncilWindow.VoteLine(s, i, all)
    local first, most, total = nil, nil, 0
    for _, row in ipairs(all) do
        if row.kind == "cand" and not row.c.removed then
            if row.n == 1 then first = row end
            total = total + row.votes
            if row.votes > 0 and (not most or row.votes > most.votes) then most = row end
        end
    end
    local function name(row) return display(row.key, row.c) end
    if Council.VotesHidden(s, i) then most = nil end
    if most and first and most.key == first.key then
        return UI.Glyph("check", "good", 11) .. " " .. L.BIS_SUGG_AGREE:format(name(first), most.votes, total)
    end
    local parts = { most and L.LCX_MOST_VOTES:format(name(most), most.votes) or L.BIS_SUGG_NO_VOTES }
    if first then parts[#parts + 1] = L.BIS_SUGG .. ": " .. name(first) end
    return table.concat(parts, Theme.HexColor("muted", " · "))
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
    frame.moreTime:SetShown(Council.AmML(s) and not s.ended and not frame.narrow)
    frame.moreTime:ClearAllPoints()
    frame.moreTime:SetPoint("RIGHT", frame.reannounce:IsShown() and frame.reannounce or frame.chipAnswered, "LEFT", -8, 0)
    frame.chipHidden:SetPoint("RIGHT", (frame.moreTime:IsShown() and frame.moreTime) or (frame.reannounce:IsShown() and frame.reannounce) or frame.chipAnswered, "LEFT", -8, 0)
    frame.chipHidden:SetShown(s.hideVotes and not s.ended and not frame.narrow or false)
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
-- who voted, one name per line
function CouncilWindow.VoterLines(voters)
    local names = {}
    for v in pairs(voters) do names[#names + 1] = { n = Names.Display(v), t = display(v), me = Names.Same(v, Names.Me()) } end
    table.sort(names, function(a, b) return a.n < b.n end)
    GameTooltip:AddLine(L.LCX_VOTED_BY_N:format(#names), 0.55, 0.75, 0.95)
    for _, x in ipairs(names) do
        GameTooltip:AddLine(UI.Glyph("check", "good", 10) .. " " .. x.t .. (x.me and Theme.HexColor("muted", " (" .. L.LCX_YOU .. ")") or ""), 1, 1, 1)
    end
end
-- over the number of votes
local function votesTip(owner, row)
    local s = Council.session
    if not s then return end
    ns.TipOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(display(row.key, row.c))
    local voters = s.votes[state.item] and s.votes[state.item][row.key]
    if Council.VotesHidden(s, state.item) then GameTooltip:AddLine(L.LCX_VOTES_HIDDEN, 0.7, 0.7, 0.7, true)
    elseif voters and next(voters) then CouncilWindow.VoterLines(voters)
    else GameTooltip:AddLine(L.BIS_SUGG_NO_VOTES, 0.7, 0.7, 0.7) end
    GameTooltip:Show()
end

local function playerTip(line, row)
    local s = Council.session
    if not s or row.fold then return end
    ns.TipOwner(line, "ANCHOR_RIGHT")
    local key = row.key
    GameTooltip:SetText(display(key, row.c))
    local rank = Council.RankName(key) or (s.test and L.LCX_RANK_TEST) or nil
    local class = row.c.c and (LOCALIZED_CLASS_NAMES_MALE or {})[row.c.c]
    if row.ev and row.ev.spec then class = ns.Bis.SpecName(row.ev.spec, true) end
    if row.c.il then class = (class and (class .. " · ") or "") .. L.LCX_ILVL:format(math.floor(row.c.il + 0.5)) end
    if rank or class then GameTooltip:AddLine(table.concat({ rank, class }, " · "), 0.7, 0.7, 0.7) end
    if not row.waiting then
        GameTooltip:AddLine(Council.Dot(row.info.c, 9) .. " " .. ns.Hex(row.info.c[1], row.info.c[2], row.info.c[3], row.info.t))
        if row.c.n then GameTooltip:AddLine("\"" .. row.c.n .. "\"", 1, 1, 1, true) end
    end
    local n, won = Council.WonRecent(key, 30)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.LCX_WON_30:format(n), 0.91, 0.76, 0.48)
    -- which item when, and for what answer
    for k = 1, math.min(10, #won) do
        local r = won[k]
        GameTooltip:AddDoubleLine(date("%d %b", r.t or 0) .. "  " .. (Items.Link(r.i) or Items.NameText(r.i) or ""), r.r or "", 0.7, 0.7, 0.7, 0.6, 0.6, 0.6)
    end
    if #won > 10 then GameTooltip:AddLine(L.LCX_WON_MORE:format(#won - 10), 0.55, 0.55, 0.55) end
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
        GameTooltip:AddLine(" ")
        CouncilWindow.VoterLines(voters)
    end
    GameTooltip:AddLine(L.LCX_RIGHT_CLICK, 0.55, 0.55, 0.55, true)
    GameTooltip:Show()
end

-- the collapsed state: the small loot bar in place of the window
function CouncilWindow.Collapse()
    if ns.CouncilBar then ns.CouncilBar.Collapse() end
    if frame then frame:Hide() end
end
-- everything from the bags into the queue; then the queue, to add it to the session
function CouncilWindow.AddAll()
    ns.CouncilQueue.AddAll()
    if #Council.pending > 0 then CouncilWindow.ShowQueue() end
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    -- compact by default; narrow, the items on the left shrink to icons
    frame:SetSize(960, 560)
    frame.defaultSize = { 960, 560 }
    if not previewing then UI.Resizable(frame, "council", MIN_W, MIN_H, 1800, 1200, function() if frame:IsShown() then refresh() end end) end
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
    -- "–": folds the window into the small loot bar
    frame.min = UI.IconButton(frame, "minus", 18, function() CouncilWindow.Collapse() end)
    frame.min:SetPoint("RIGHT", close, "LEFT", -4, 0)
    frame.min:SetFrameLevel(close:GetFrameLevel())
    UI.SquareLook(frame.min, 18)
    frame.min.tip = L.LCX_COLLAPSE
    frame.timer = UI.Text(frame, 17, "warn", "RIGHT", nil, true)
    frame.timer:SetPoint("RIGHT", frame.min, "LEFT", -12, 0)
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
    -- the loot master's two most used buttons under the items
    frame.navFoot = CreateFrame("Frame", nil, frame.nav)
    frame.navFoot:SetPoint("BOTTOMLEFT"); frame.navFoot:SetPoint("BOTTOMRIGHT", -1, 0)
    frame.navFoot:SetHeight(44)
    local footRule = UI.Fill(frame.navFoot, "borderDim", "ARTWORK")
    ns.UI.Hair(footRule)
    footRule:SetPoint("TOPLEFT"); footRule:SetPoint("TOPRIGHT")
    frame.navFoot.add = UI.Button(frame.navFoot, L.LCB_ADD_ALL, 90, 26, function() CouncilWindow.AddAll() end)
    frame.navFoot.add:SetPoint("LEFT", 10, 0)
    frame.navFoot.add.tip = { L.LCB_TIP_ADD_ALL }
    frame.navFoot.stop = UI.Button(frame.navFoot, L.LCB_END, 112, 26, function() Council.End() end)
    frame.navFoot.stop:SetPoint("LEFT", frame.navFoot.add, "RIGHT", 6, 0)
    frame.navFoot.stop.tip = { L.LCB_TIP_END }
    -- the items scroll (wheel or the slim bar)
    frame.navScroll, frame.navBody = UI.ScrollArea(frame.nav)
    frame.navScroll:SetPoint("TOPLEFT", 0, 0)
    frame.navScroll:SetPoint("BOTTOMRIGHT", frame.nav, "BOTTOMRIGHT", -1, 1)
    if frame.navScroll.SetClipsChildren then frame.navScroll:SetClipsChildren(true) end
    local track = frame.navScroll.bar.track
    track:ClearAllPoints()
    track:SetPoint("TOPRIGHT", frame.navScroll, "TOPRIGHT", -2, 0)
    track:SetPoint("BOTTOMRIGHT", frame.navScroll, "BOTTOMRIGHT", -2, 0)
    frame.navRows, frame.navHeads = {}, {}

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

    -- over the line: the whole prio of the item, from when the list is
    frame.prioTip = CreateFrame("Frame", nil, frame)
    frame.prioTip:SetPoint("TOPLEFT", frame.itemInfo, "TOPLEFT"); frame.prioTip:SetPoint("BOTTOMRIGHT", frame.itemInfo, "BOTTOMRIGHT")
    frame.prioTip:EnableMouse(true)
    frame.prioTip:SetScript("OnEnter", function(self) if self.lines then UI.Tooltip(self, self.title, self.lines) end end)
    frame.prioTip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- for whom it is BiS without having pressed BiS (all names in the tooltip)
    frame.missed = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    UI.Round(frame.missed, 3, true)
    UI.Skin(frame.missed, "row", "row")
    frame.missed:SetHeight(26)
    frame.missed:SetPoint("TOPRIGHT", -14, -HEAD_H - 60)
    frame.missed.bar = UI.Fill(frame.missed, "warn", "ARTWORK")
    frame.missed.bar:SetWidth(2)
    frame.missed.bar:SetPoint("TOPLEFT"); frame.missed.bar:SetPoint("BOTTOMLEFT")
    frame.missed.text = UI.Text(frame.missed, 11, "text", "LEFT")
    frame.missed.text:SetPoint("LEFT", 10, 0); frame.missed.text:SetPoint("RIGHT", -10, 0)
    frame.missed.text:SetWordWrap(false)
    frame.missed:EnableMouse(true)
    frame.missed:SetScript("OnEnter", function(self) if self.i then missedTip(self, self.i) end end)
    frame.missed:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.missed:Hide()

    -- bottom band: the votes against the suggestion, where the window jumps, and the award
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
    -- (two lines: the votes, then where it jumps – one line cut the names off)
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
              onClick = function(r) if not r.queued or (r.done and IsShiftKeyDown()) then ns.CouncilQueue.Add(r.s) end end,
              tip = function(r)
                  if r.done then return r.done == "open" and L.LC_ALREADY_OPEN or L.LC_ALREADY_GIVEN, { L.LC_ADD_AGAIN } end
                  return r.queued and L.LC_ALREADY_QUEUED or L.LC_ADD_ITEM
              end },
            { key = "name", flex = true, icon = function(r) return Items.Icon(r.s) end, text = itemName },
            { key = "why", width = 110, align = "RIGHT",
              text = function(r)
                  local t = L["LC_WHY_" .. r.why] or r.why
                  if r.left and r.left > 0 then t = t .. " " .. L.LC_TIME_LEFT:format(math.ceil(r.left / 60)) end
                  return Theme.HexColor(r.queued and "muted" or "textDim", t)
              end },
        },
        onEnter = function(line, r) Items.ShowTooltip(line, r.s) end,
        onClick = function(r) if not r.queued or (r.done and IsShiftKeyDown()) then ns.CouncilQueue.Add(r.s) end end,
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
        local sc = list and list.scroll
        local fn = sc and list:IsShown() and sc:GetScript("OnMouseWheel")
        if fn then fn(sc, delta) end
    end)
    -- the players
    list = ns.CouncilPlayers.Create(frame, {
        onFold = Fold.Toggle,
        onEnter = playerTip,
        onVotes = votesTip,
        onWarn = warnTip,
        onVote = function(row)
            local s = Council.session
            if s then Council.Vote(state.item, row.key, not myVote(s, state.item, row.key)) end
        end,
        onClick = function(row, button)
            if row.kind == "cand" then state.selected = row.key; refresh() end
            if button == "RightButton" then candidateMenu(row) end
        end,
    })
    list:SetPoint("TOPLEFT", NAV_W + 14, -HEAD_H - 62)
    list:SetPoint("BOTTOMRIGHT", -14, BAND_H + 20)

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
    if not previewing then
        -- the loot bar steps aside while the window is open; the answer window docks to it
        local function others()
            ns.Debounce("lc-bar-now", 0.05, function() if ns.CouncilBar then ns.CouncilBar.Layout() end; if ns.TradeTimers then ns.TradeTimers.Layout() end end)
            if ns.CouncilPopup then ns.CouncilPopup.Dock() end
        end
        -- (moved aside for the answer window: its own place first, then away)
        frame:HookScript("OnHide", function() if ns.CouncilPopup then ns.CouncilPopup.GiveBack() end end)
        frame:HookScript("OnShow", others)
        frame:HookScript("OnHide", others)
        local function moved() if ns.CouncilPopup then ns.CouncilPopup.HostMoved() end end
        frame:HookScript("OnDragStop", moved)
        frame.grip:HookScript("OnMouseUp", moved)
        frame.grip:HookScript("OnDoubleClick", moved)
    end
end

function CouncilWindow.Show()
    if ns.CouncilBar then ns.CouncilBar.collapsed = nil end
    if not frame then create(); frame:Hide() end      -- (a new frame counts as shown)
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
function CouncilWindow.MinWidth() return MIN_W end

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
