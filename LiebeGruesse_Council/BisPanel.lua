-- The suggestion next to the council window: one ranking per item from the guild's BiS
-- lists, with the website's raid night rules (prio → needs it → fewer items tonight →
-- spec weight). Docked to the window's right edge; raiders without an answer or with
-- Pass are left out. A personal setting turns it off.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council
local BisPanel = {}
ns.BisPanel = BisPanel

local W, ROW_H, MAX_ROWS = 340, 58, 8
local MISSED_H, MISSED_NAMES = 46, 3
local panel

function BisPanel.Enabled() return ns.Database.Settings().lcSuggest ~= false end

local function makeRow(parent)
    local r = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Round(r, 3, true)
    UI.Skin(r, "row", "row")
    r:SetHeight(ROW_H - 4)
    r.n = UI.Text(r, 13, "text", "CENTER", nil, true)
    r.n:SetPoint("TOPLEFT", 8, -8)
    r.n:SetWidth(20)
    r.name = UI.Text(r, 12, "text", "LEFT", nil, true)
    -- (top corners on both sides: a "RIGHT" point would also pull the height to the row's middle)
    r.name:SetPoint("TOPLEFT", 36, -7)
    r.name:SetPoint("TOPRIGHT", -8, -7)
    r.name:SetWordWrap(false); r.name:SetHeight(15)
    r.status = UI.Text(r, 10.5, "text", "LEFT")
    r.status:SetPoint("TOPLEFT", 36, -24)
    r.status:SetPoint("TOPRIGHT", -8, -24)
    r.status:SetWordWrap(false); r.status:SetHeight(13)
    r.extra = UI.Text(r, 10, "textDim", "LEFT")
    r.extra:SetPoint("TOPLEFT", 36, -38)
    r.extra:SetPoint("TOPRIGHT", -8, -38)
    r.extra:SetWordWrap(false); r.extra:SetHeight(12)
    r.mark = UI.Fill(r, "accent", "BACKGROUND")
    r.mark:SetAllPoints()
    r.mark:SetAlpha(0.10)
    r:SetScript("OnEnter", function(self)
        if not self.worn then return end
        ns.TipOwner(self, "ANCHOR_RIGHT")
        if ns.Items.ShowTooltip then ns.Items.ShowTooltip(self.worn) end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- a click: this one gets the vote (and is picked in the council window)
    r:SetScript("OnClick", function(self)
        if not self.key or self.out then return end
        panel.pick = self.key
        local cw = ns.CouncilWindow
        if cw then
            local st = cw.State()
            st.selected = self.key
            cw.Refresh()
        end
    end)
    return r
end

-- where the panel sits: next to the council window on the side with room
-- (right first), or where it was dragged to (saved; the pin docks it again)
local function savedPos() return ns.Database.Settings().lcSuggestPos end
local function dock(host)
    local pos = savedPos()
    local side
    if type(pos) == "table" then
        side = "free"
    else
        local scale = (host:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        local right, left = (host:GetRight() or 0) * scale, (host:GetLeft() or 0) * scale
        local screen = UIParent:GetWidth() or 1920
        if screen - right >= W + 12 then side = "right"
        elseif left >= W + 12 then side = "left"
        else side = "inside" end
    end
    if panel.side == side and panel.host == host and side ~= "free" then return end
    panel.side, panel.host = side, host
    panel:ClearAllPoints()
    if side == "free" then
        panel:SetPoint(pos[1] or "CENTER", UIParent, pos[1] or "CENTER", pos[2] or 0, pos[3] or 0)
        panel:SetHeight(pos[4] or (host:GetHeight() or 600))
    elseif side == "right" then
        panel:SetPoint("TOPLEFT", host, "TOPRIGHT", 8, 0)
        panel:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 8, 0)
    elseif side == "left" then
        panel:SetPoint("TOPRIGHT", host, "TOPLEFT", -8, 0)
        panel:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", -8, 0)
    else
        -- no room on either side: over the right edge of the window, below its head
        panel:SetPoint("TOPRIGHT", host, "TOPRIGHT", -8, -60)
        panel:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -8, 8)
    end
    if panel.pin then
        panel.pin:SetShown(side == "free")
        panel.same:ClearAllPoints()
        panel.same:SetPoint("TOPRIGHT", side == "free" and -36 or -16, -18)
    end
end
BisPanel.Dock = dock

local function create(host)
    panel = UI.Panel(UIParent, "bg", "border")
    panel:SetWidth(W)
    panel:SetFrameStrata(host:GetFrameStrata())
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        ns.Database.Settings().lcSuggestPos = { "CENTER", math.floor(x * s - cx + 0.5), math.floor(y * s - cy + 0.5), math.floor(self:GetHeight() + 0.5) }
        self.side = nil
        dock(self.host or host)
    end)
    panel.pin = UI.IconButton(panel, "magnet", 18, function()
        ns.Database.Settings().lcSuggestPos = nil
        panel.side = nil
        dock(panel.host or host)
    end)
    panel.pin:SetPoint("TOPRIGHT", -10, -10)
    panel.pin:Hide()
    panel.pin.tip = L.BIS_SUGG_DOCK
    panel.title = UI.Text(panel, 16, "text", "LEFT", nil, true)
    panel.title:SetPoint("TOPLEFT", 16, -14)
    panel.title:SetText(L.BIS_SUGG)
    panel.same = UI.Text(panel, 10, "textDim", "RIGHT")
    panel.same:SetPoint("TOPRIGHT", -16, -18)
    panel.same:SetText(L.BIS_SUGG_SAME)
    panel.sub = UI.Text(panel, 10.5, "textDim", "LEFT")
    panel.sub:SetPoint("TOPLEFT", 16, -40)
    panel.sub:SetPoint("TOPRIGHT", -16, -40)
    panel.sub:SetWordWrap(true)
    panel.sub:SetHeight(28)
    panel.sub:SetJustifyV("TOP")
    panel.rows = {}
    for k = 1, MAX_ROWS do
        local r = makeRow(panel)
        r:SetPoint("TOPLEFT", 12, -74 - (k - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", -12, -74 - (k - 1) * ROW_H)
        r:Hide()
        panel.rows[k] = r
    end
    panel.empty = UI.Text(panel, 11, "muted", "LEFT")
    panel.empty:SetPoint("TOPLEFT", 16, -80)
    panel.empty:SetPoint("TOPRIGHT", -16, -80)
    panel.empty:SetWordWrap(true)
    -- the votes: agree or not, then the two buttons
    panel.foot = UI.Text(panel, 9.5, "muted", "LEFT")
    panel.foot:SetPoint("BOTTOMLEFT", 16, 12)
    panel.foot:SetPoint("BOTTOMRIGHT", -16, 12)
    panel.foot:SetWordWrap(true)
    panel.foot:SetText(L.BIS_SUGG_FOOT)
    panel.vote = UI.Button(panel, "", 150, 28, function()
        local cw = ns.CouncilWindow
        local s = Council.session
        if not cw or not s or not panel.target then return end
        Council.Vote(cw.State().item, panel.target, true)
    end)
    -- (awarding goes through the council window's own button)
    UI.AccentButton(panel.vote)
    panel.vote:SetPoint("BOTTOMLEFT", 12, 44); panel.vote:SetPoint("BOTTOMRIGHT", -12, 44)
    panel.agree = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    UI.Round(panel.agree, 3, true)
    UI.Skin(panel.agree, "row", "row")
    panel.agree:SetHeight(34)
    panel.agree:SetPoint("BOTTOMLEFT", 12, 80)
    panel.agree:SetPoint("BOTTOMRIGHT", -12, 80)
    panel.agree.text = UI.Text(panel.agree, 10.5, "text", "LEFT")
    panel.agree.text:SetPoint("LEFT", 10, 0)
    panel.agree.text:SetPoint("RIGHT", -10, 0)
    panel.agree.text:SetWordWrap(true)
    -- above it: for whom it is BiS without having pressed BiS (all names in the tooltip)
    panel.missed = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    UI.Round(panel.missed, 3, true)
    UI.Skin(panel.missed, "row", "row")
    panel.missed:SetHeight(MISSED_H)
    panel.missed:SetPoint("BOTTOMLEFT", 12, 118)
    panel.missed:SetPoint("BOTTOMRIGHT", -12, 118)
    panel.missed.bar = UI.Fill(panel.missed, "warn", "ARTWORK")
    panel.missed.bar:SetWidth(2)
    panel.missed.bar:SetPoint("TOPLEFT", 0, 0); panel.missed.bar:SetPoint("BOTTOMLEFT", 0, 0)
    panel.missed.text = UI.Text(panel.missed, 10.5, "text", "LEFT")
    panel.missed.text:SetPoint("LEFT", 10, 0)
    panel.missed.text:SetPoint("RIGHT", -10, 0)
    panel.missed.text:SetWordWrap(true)
    panel.missed:EnableMouse(true)
    panel.missed:SetScript("OnEnter", function(self) if self.lines then UI.Tooltip(self, L.BIS_SUGG_MISSED_CAP, self.lines) end end)
    panel.missed:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.missed:Hide()
    host:HookScript("OnHide", function() panel:Hide() end)
end

-- the line under the name: why it is (or is not) for them
local function statusText(ev, s)
    local Bis = ns.Bis
    local function wornName(g)
        if not g then return "" end
        local info = Items.Info(g)
        local name = info and info.name or Items.NameText(g) or "?"
        local e = Bis.Best(ev.spec, Bis.ItemId(g))
        if e then return L.BIS_SUGG_LISTED:format(name, Bis.TierText(Bis.TierOf(e))) end
        return L.BIS_SUGG_UNLISTED:format(name)
    end
    if ev.status == "has" then return Theme.HexColor("good", L.BIS_SUGG_WEARS_IT) end
    if ev.status == "better" then
        local e = ev.wornEntry
        return Theme.HexColor("textDim", L.BIS_SUGG_BETTER:format(e and Bis.TierText(Bis.TierOf(e)) or "?"))
    end
    if ev.status == "nogear" then
        local info = Council.ResponseInfo(ev.answer, s)
        return L.BIS_SUGG_NEEDS_NOGEAR:format(info and info.t or "?")
    end
    if ev.worn then return L.BIS_SUGG_NEEDS_WEARS:format(wornName(ev.worn)) end
    return L.BIS_SUGG_NEEDS_EMPTY
end

-- "Didn't press BiS: Bela (Upgrade), Yu (no answer yet)"; true when there is somebody
local function drawMissed(s, i)
    local list = s.items[i].awarded and {} or ns.Bis.NotPressed(s, i)
    local box = panel.missed
    box:SetShown(#list > 0)
    if #list == 0 then return false end
    local names, lines = {}, {}
    for k, x in ipairs(list) do
        local info = x.answer and Council.ResponseInfo(x.answer, s)
        local text = ns.ColorName(Names.Display(x.name), x.class) .. Theme.HexColor("textDim", " (" .. (info and info.t or L.BIS_SUGG_NO_ANSWER) .. ")")
        lines[k] = text
        if k <= MISSED_NAMES then names[k] = text end
    end
    if #list > MISSED_NAMES then names[#names + 1] = Theme.HexColor("textDim", "+" .. (#list - MISSED_NAMES)) end
    box.lines = lines
    box.text:SetText(L.BIS_SUGG_MISSED:format(table.concat(names, ", ")))
    return true
end

-- draws the panel for item i (hide = prep view, outsider, no session)
function BisPanel.Update(host, s, i, hide)
    local Bis = ns.Bis
    local show = host and host:IsShown() and not hide and s and i and s.items[i] and BisPanel.Enabled()
        and Council.AmCouncil(s) and Bis and Bis.HasData()
    if not show then
        if panel then panel:Hide() end
        return
    end
    if not panel then create(host) end
    dock(host)
    local was = panel:IsShown()
    panel:Show()
    if not was and ns.CouncilPopup and ns.CouncilPopup.AvoidCouncil then ns.CouncilPopup.AvoidCouncil() end
    local item = s.items[i]
    local info = Items.Info(item.s)
    panel.sub:SetText(Theme.HexColor("text", info and info.name or L.LOADING) .. " · " .. L.BIS_SUGG_ORDER)
    local list = Bis.Ranking(s, i)
    local missed = drawMissed(s, i)
    -- the pick holds for this item only
    if panel.pickItem ~= i or panel.pickSession ~= s then panel.pick, panel.pickItem, panel.pickSession = nil, i, s end
    local picked
    for _, ev in ipairs(list) do if panel.pick and not ev.out and Names.Same(ev.key, panel.pick) then picked = ev end end
    local n = 0
    for k, r in ipairs(panel.rows) do
        local ev = list[k]
        if ev then
            n = n + 1
            r.key, r.worn, r.out = ev.key, ev.worn, ev.out
            r.n:SetText(ev.out and "–" or tostring(n))
            r.n:SetTextColor(Theme.Color(ev.out and "muted" or (n == 1 and "accent" or "text")))
            local spec = ev.spec and Bis.SpecName(ev.spec) or "?"
            r.name:SetText(ns.ColorName(Names.Display(ev.name or ev.key), ev.class) .. "  " .. Bis.TierText(ev.tier) .. "  " ..
                Theme.HexColor("textDim", spec .. (ev.hasList and "" or (" " .. L.BIS_NO_LIST))))
            r.status:SetText(statusText(ev, s))
            if ev.out then
                r.extra:SetText(L.BIS_SUGG_LEFT_OUT)
            else
                r.extra:SetText((ev.tonight == 1 and L.BIS_SUGG_COUNT1 or L.BIS_SUGG_COUNTS):format(ev.tonight or 0, ev.won30 or 0))
            end
            r.mark:SetShown(not ev.out and ((picked and ev == picked) or (not picked and k == 1)))
            r.mark:SetAlpha(picked and ev == picked and 0.22 or 0.10)
            r:SetAlpha(ev.out and 0.62 or 1)
            -- (only the rows that fit above the vote box)
            local room = (panel:GetHeight() or 600) - 74 - 130 - (missed and MISSED_H + 4 or 0)
            r:SetShown(k * ROW_H <= room)
        else
            r:Hide()
        end
    end
    panel.empty:SetShown(#list == 0)
    panel.empty:SetText(L.BIS_SUGG_EMPTY)
    -- the top suggestion against the votes
    local top = list[1] and not list[1].out and list[1] or nil
    panel.top = top and top.key or nil
    local most, mostN, total = nil, 0, 0
    for cand, voters in pairs(s.votes[i] or {}) do
        local c = 0
        for _ in pairs(voters) do c = c + 1 end
        total = total + c
        if c > mostN then most, mostN = cand, c end
    end
    local hidden = Council.VotesHidden(s, i)
    if not top then
        panel.agree.text:SetText(Theme.HexColor("muted", L.BIS_SUGG_EMPTY))
    elseif hidden or total == 0 then
        panel.agree.text:SetText(Theme.HexColor("muted", L.BIS_SUGG_NO_VOTES))
    elseif most and Names.Same(most, top.key) then
        panel.agree.text:SetText(UI.Glyph("check", "good", 11) .. " " .. L.BIS_SUGG_AGREE:format(
            Theme.HexColor("accent", Names.Display(top.name or top.key)), mostN, total))
    else
        local c = most and s.cand[i] and s.cand[i][most]
        panel.agree.text:SetText(Theme.HexColor("warn", L.BIS_SUGG_DIFFER:format(Names.Display(c and c.name or most or "?"))))
    end
    -- the vote: for the clicked one, else for the top suggestion
    local target = picked or top
    panel.target = target and target.key or nil
    local name = target and Names.Display(target.name or target.key) or ""
    local open = not item.awarded and not s.ended
    panel.vote:SetText(L.BIS_SUGG_VOTE:format(name))
    panel.vote:SetShown(target ~= nil and open and Council.AmCouncil(s))
    panel.vote:SetEnabled(target ~= nil and (s.selfVote or not Names.Same(target.key, Names.Me())))
end

function BisPanel.Frame() return panel end
