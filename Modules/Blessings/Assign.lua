-- Assignment window (/lg assign, the blessing button, grid button on the bar):
-- every paladin × every class at a glance. Click a cell for the blessing menu,
-- mouse wheel cycles, right click removes. Under every class head its players:
-- mouse wheel = your single blessing for him, click = every paladin's
-- blessings as icons (one click), right click = no single blessing. Each cell
-- lists the single blessings of that paladin there ("icon Name").
-- Header: smart assign, clear (raid lead: whisper), announce, refresh,
-- settings. Footer: free assignment, hint, sync state. Movable, remembers its
-- place. Nothing runs while it is closed.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local B = ns.Blessings
local P = ns.BlessPlayers
local A = {}
ns.BlessAssign = A

local PAD, NAME_W, COL_W, HEAD_H, CLASS_H = 14, 176, 100, 54, 58
local ROW_H, CELL_TOP, FOOT_H = 64, 46, 40
local frame
local rowsUI, heads = {}, {}
local playerUI = {}            -- [class index] = { player buttons }
A.rows = rowsUI                -- (tests)

local function isLead()
    if not IsInGroup() then return false end
    return (ns.Call(UnitIsGroupLeader, "player") or ns.Call(UnitIsGroupAssistant, "player")) and true or false
end
local function blessIcon(b, size)
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(B.Icon(b) or 135995, size or 16, size or 16)
end
local function colX(i) return PAD + NAME_W + (i - 1) * COL_W end

-- blessing menu of one cell: the blessings this paladin knows, none, a single for a player
local function cellMenu(anchor, p, class)
    local items = {}
    for _, b in ipairs(B.LIST) do
        local note = B.MenuNote(p, class, b.key)
        items[#items + 1] = { value = b.key, text = blessIcon(b.key) .. "  " .. B.Name(b.key) .. note }
    end
    items[#items + 1] = { value = "none", text = Theme.HexColor("muted", L.BLESS_NONE) }
    UI.OpenMenu(anchor, items, function(v)
        B.Set(p, class, v ~= "none" and v or nil)
    end, 210, p.set and p.set[class] or "none")
end

local function paintCell(c)
    local hover = c.hovered and c.p and B.CanEdit(c.p)
    c:SetBackdropBorderColor(Theme.Color(hover and "accent" or (c.blessing and "border" or "borderDim")))
end

local function cell(r, i)
    local c = r.cells[i]
    if c then return c end
    c = CreateFrame("Button", nil, r, "BackdropTemplate")
    UI.Skin(c, "input", "borderDim")
    c:SetSize(COL_W - 6, ROW_H - 8)
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(26, 26)
    c.icon:SetPoint("TOP", 0, -5)
    Theme.Crop(c.icon)
    c.count = UI.Text(c, 10, "text", "CENTER", nil, true)
    c.count:SetPoint("TOP", c.icon, "BOTTOM", 0, -2)
    c.dash = UI.Text(c, 12, "borderDim", "CENTER")
    c.dash:SetPoint("TOP", 0, -16)
    c.dash:SetText("—")
    c:SetScript("OnClick", function(self, button)
        if not self.p then return end
        if not B.CanEdit(self.p) then ns.Print(L.BLESS_CANT_EDIT); return end
        if button == "RightButton" then B.Set(self.p, self.class, nil) else cellMenu(self, self.p, self.class) end
    end)
    c:EnableMouseWheel(true)
    c:SetScript("OnMouseWheel", function(self, delta)
        if not self.p then return end
        if not B.CanEdit(self.p) then ns.Print(L.BLESS_CANT_EDIT); return end
        B.WheelClass(self.p, self.class, delta)
        A.Draw()
        P.Retip()
    end)
    c:SetScript("OnEnter", function(self)
        if not self.p then return end
        self.hovered = true; paintCell(self)
        local lines = {}
        local b = self.p.set and self.p.set[self.class]
        if b then
            local have, total = B.Wanted(self.class, b)
            lines[#lines + 1] = L.BLESS_TIP_STATUS:format(have, total)
        end
        for _, s in ipairs(P.SinglesIn(self.p, self.class)) do
            lines[#lines + 1] = P.IconText(s.blessing, 14) .. " " .. L.BLESS_TIP_INSTEAD:format(s.member.name, B.Name(s.blessing))
        end
        lines[#lines + 1] = B.CanEdit(self.p) and L.BLESS_CELL_TIP or L.BLESS_CANT_EDIT
        P.hover = self
        P.Tip(self, (b and B.Name(b) or L.BLESS_NONE) .. " · " .. ns.ClassName(self.class), lines, "ANCHOR_TOP")
        P.ShowFly(self)
    end)
    c:SetScript("OnLeave", function(self) self.hovered = nil; paintCell(self); P.Unhover(self) end)
    r.cells[i] = c
    return c
end

local function paladinRow(i)
    local r = rowsUI[i]
    if r then return r end
    r = UI.Panel(frame, (i % 2 == 0) and "rowAlt" or "panel", "borderDim")
    r:SetHeight(ROW_H)
    local pr, pg, pb = ns.ClassColor("PALADIN")
    r.stripe = r:CreateTexture(nil, "ARTWORK")
    r.stripe:SetColorTexture(pr, pg, pb, 0.9)
    r.stripe:SetWidth(3); r.stripe:SetPoint("TOPLEFT", 1, -1); r.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    r.name = UI.Text(r, 13, "text", nil, nil, true)
    r.name:SetPoint("TOPLEFT", 14, -9)
    r.name:SetWidth(NAME_W - 22)
    r.name:SetWordWrap(false)
    r.sub = UI.Text(r, 10, "muted")
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.sub:SetWidth(NAME_W - 22); r.sub:SetWordWrap(false)
    -- known blessings below the status (never on top of it)
    r.skills = UI.Text(r, 10, "text")
    r.skills:SetPoint("TOPLEFT", r.sub, "BOTTOMLEFT", 0, -6)
    r.cells = {}
    rowsUI[i] = r
    return r
end

-- known blessings as small icons ("skills unknown" for paladins without data)
local function skills(p)
    if not p.addon then return Theme.HexColor("muted", L.BLESS_SKILLS_UNKNOWN) end
    local out = {}
    for _, b in ipairs(B.LIST) do
        local can = p.can and p.can[b.key]
        if can == nil or can > 0 then out[#out + 1] = blessIcon(b.key, 14) end
    end
    return #out > 0 and table.concat(out, " ") or Theme.HexColor("muted", "–")
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    frame:SetSize(PAD * 2 + NAME_W + #B.CLASSES * COL_W, 300)
    UI.Float(frame)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    UI.RememberPosition(frame, "blessAssign", { "CENTER", "CENTER", 0, 60 })
    _G.LiebeGruesseBlessAssign = frame
    tinsert(UISpecialFrames, "LiebeGruesseBlessAssign")

    -- header: title, state line, raid lead chip; actions on the right
    frame.headBg = UI.Fill(frame, "sidebar", "BACKGROUND")
    frame.headBg:SetPoint("TOPLEFT", 1, -1); frame.headBg:SetPoint("TOPRIGHT", -1, -1); frame.headBg:SetHeight(HEAD_H - 1)
    frame.icon = UI.Icon(frame, "sparkles", 18, "accent")
    frame.icon:SetPoint("TOPLEFT", PAD, -12)
    frame.title = UI.Text(frame, 17, "text", nil, nil, true)
    frame.title:SetPoint("TOPLEFT", PAD + 26, -10)
    frame.title:SetText(L.BLESS_ASSIGNMENTS)
    frame.info = UI.Text(frame, 11, "muted")
    frame.info:SetPoint("TOPLEFT", PAD + 26, -32)
    frame.info:SetWordWrap(false)
    frame.lead = UI.Panel(frame, "accentDim", "accentDim")
    frame.lead:SetSize(76, 18)
    frame.lead:SetPoint("LEFT", frame.title, "RIGHT", 10, 0)
    frame.lead.text = UI.Text(frame.lead, 9, "accent", "CENTER", nil, true)
    frame.lead.text:SetPoint("CENTER")
    frame.lead.text:SetText(ns.Upper(L.BLESS_RAID_LEAD))

    frame.close = UI.IconButton(frame, "x", 22, function() frame:Hide() end)
    frame.close:SetPoint("TOPRIGHT", -10, -16)
    frame.gear = UI.IconButton(frame, "settings", 22, function() ns.Window.ShowSettings("blessings") end)
    frame.gear:SetPoint("RIGHT", frame.close, "LEFT", -4, 0)
    frame.gear.tip = L.SETTINGS_TAB
    frame.refresh = UI.IconButton(frame, "rotate-ccw", 22, function() B.Rebuild(); B.Request(); B.Scan(); A.Draw() end)
    frame.refresh:SetPoint("RIGHT", frame.gear, "LEFT", -4, 0)
    frame.refresh.tip, frame.refresh.tipLines = L.BLESS_REFRESH, { L.BLESS_REFRESH_TIP }
    frame.announce = UI.Button(frame, L.BLESS_ANNOUNCE, 100, 26, function() B.Announce() end, "megaphone")
    frame.announce:SetPoint("RIGHT", frame.refresh, "LEFT", -10, 0)
    -- clear every assignment you may edit; a raid lead who is no paladin whispers them instead
    frame.second = UI.Button(frame, L.BLESS_CLEAR, 96, 26, function()
        if frame.second.whisper then B.WhisperAll(); return end
        local n = 0
        for _, p in ipairs(B.PaladinList()) do if B.CanEdit(p) and B.Clear(p) then n = n + 1 end end
        if n == 0 then ns.Print(L.BLESS_CANT_EDIT) end
    end, "x")
    frame.second:SetPoint("RIGHT", frame.announce, "LEFT", -6, 0)
    frame.smart = UI.Button(frame, L.BLESS_SMART, 126, 26, function()
        if B.Suggest() then ns.Print(L.BLESS_SUGGESTED) else ns.Print(L.BLESS_CANT_EDIT) end
    end, "sparkles")
    frame.smart:SetPoint("RIGHT", frame.second, "LEFT", -6, 0)
    frame.smart.tip = { L.BLESS_SMART_TIP }
    UI.AccentButton(frame.smart)
    frame.rule = UI.Fill(frame, "borderDim", "ARTWORK")
    frame.rule:SetHeight(1)
    frame.rule:SetPoint("TOPLEFT", 1, -HEAD_H); frame.rule:SetPoint("TOPRIGHT", -1, -HEAD_H)

    -- class heads: colour bar, icon, name and number of players
    frame.palHead = UI.Text(frame, 10, "muted", nil, nil, true)
    frame.palHead:SetPoint("TOPLEFT", PAD + 2, -(HEAD_H + CLASS_H - 18))
    frame.palHead:SetText(ns.Upper(L.BLESS_PALADIN))
    for i, class in ipairs(B.CLASSES) do
        local h = CreateFrame("Frame", nil, frame)
        h:SetSize(COL_W - 6, CLASS_H - 10)
        h:SetPoint("TOPLEFT", colX(i), -(HEAD_H + 6))
        local cr, cg, cb = ns.ClassColor(class)
        h.bar = h:CreateTexture(nil, "ARTWORK")
        h.bar:SetColorTexture(cr, cg, cb, 0.9)
        h.bar:SetSize(28, 2); h.bar:SetPoint("TOP", 0, 0)
        h.icon = h:CreateTexture(nil, "ARTWORK")
        h.icon:SetSize(18, 18)
        h.icon:SetPoint("TOP", 0, -6)
        ns.SetClassIcon(h.icon, class)
        h.name = UI.Text(h, 11, "text", "CENTER", nil, true)
        h.name:SetPoint("TOP", h.icon, "BOTTOM", 0, -2)
        h.name:SetText(ns.Hex(cr, cg, cb, ns.ClassName(class)))
        h.count = UI.Text(h, 10, "muted", "CENTER")
        h.count:SetPoint("TOP", h.name, "BOTTOM", 0, -1)
        h:EnableMouse(true)
        h:SetScript("OnEnter", function(self)
            local names = {}
            for _, unit in ipairs(B.classUnits[class] or {}) do
                local m = B.members[B.unitKey[unit] or ""]
                if m then
                    local kind = B.UnitType(unit, m.key, class)
                    names[#names + 1] = m.name .. Theme.HexColor("muted", "  " .. (L["BLESS_TYPE_" .. kind:upper()] or kind))
                end
            end
            UI.Tooltip(self, ns.ClassName(class), #names > 0 and names or { L.BLESS_ROW_ABSENT })
        end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        heads[i] = h
    end

    -- left of the player lists: what they do
    frame.plBg = UI.Fill(frame, "panel", "BACKGROUND")
    frame.plHead = UI.Text(frame, 10, "accent", nil, nil, true)
    frame.plHead:SetText(ns.Upper(L.BLESS_PLAYERS_HEAD))
    frame.plHint = UI.Text(frame, 10, "muted")
    frame.plHint:SetWidth(NAME_W - 24)
    frame.plHint:SetWordWrap(true)
    frame.plHint:SetJustifyH("LEFT")
    frame.plHint:SetText(L.BLESS_PLAYERS_HINT)

    -- footer: free assignment, the hint, the sync state
    frame.footRule = UI.Fill(frame, "borderDim", "ARTWORK")
    frame.footRule:SetHeight(1)
    frame.footRule:SetPoint("BOTTOMLEFT", 1, FOOT_H); frame.footRule:SetPoint("BOTTOMRIGHT", -1, FOOT_H)
    local free = UI.Check(frame, L.BLESS_FREE, function() return B.Settings().freeAssign end,
        function(v) B.Settings().freeAssign = v; B.Share(B.Me()) end, L.BLESS_FREE_TIP)
    free:SetPoint("BOTTOMLEFT", PAD, 9)
    frame.free = free
    frame.sync = UI.Text(frame, 11, "muted", "RIGHT")
    frame.sync:SetPoint("BOTTOMRIGHT", -PAD, 14)
    frame.hint = UI.Text(frame, 11, "muted", "CENTER")
    frame.hint:SetPoint("BOTTOM", 0, 14)
    frame.hint:SetText(L.BLESS_ASSIGN_HINT)
    frame.empty = UI.Empty(frame)
    frame:HookScript("OnShow", function() A.Draw() end)
    frame:Hide()
end

function A.Draw()
    if not frame or not frame:IsShown() then return end
    if not B.test then B.Rebuild() end
    local zone = ns.Call(GetInstanceInfo)
    local where = B.test and (L.TEST_TAG .. " " .. L.BLESS_RAID)
        or (IsInGroup() and zone and zone ~= "") and zone or (IsInRaid() and L.BLESS_RAID or IsInGroup() and L.BLESS_GROUP or L.BLESS_SOLO_TITLE)
    local sum = B.Summary()
    frame.info:SetText(where .. "  ·  " .. L.BLESS_INFO_SHORT:format(sum.synced, sum.paladins, sum.missing))
    frame.sync:SetText(L.BLESS_STRIP_SYNC:format(sum.synced, sum.paladins, sum.pallyPower or 0))
    -- a raid lead / assist without paladin powers: whisper instead of clear
    local lead = (isLead() or B.test) and not B.IsPaladin()
    frame.lead:SetShown(lead)
    frame.second.whisper = lead
    frame.second:SetText(lead and L.BLESS_WHISPER_BTN or L.BLESS_CLEAR)
    frame.second.tip = { lead and L.BLESS_WHISPER_TIP or L.BLESS_CLEAR_TIP }
    frame.free.toggle:Refresh()
    local solo = not IsInGroup() and not B.test
    for i, class in ipairs(B.CLASSES) do
        local n = #(B.classUnits[class] or {})
        heads[i].count:SetText(n > 0 and (n == 1 and L.BLESS_ONE_PLAYER or L.BLESS_N_PLAYERS:format(n)) or "–")
        heads[i]:SetAlpha((n > 0 or solo) and 1 or 0.35)
    end
    local pals = B.PaladinList()
    local y = HEAD_H + CLASS_H
    -- players under every class head
    local most = 0
    for i, class in ipairs(B.CLASSES) do
        local list = P.ClassPlayers(class)
        playerUI[i] = playerUI[i] or {}
        for j, key in ipairs(list) do
            local b = playerUI[i][j]
            if not b then b = P.Button(frame); playerUI[i][j] = b end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", frame, "TOPLEFT", colX(i), -(y + 6 + (j - 1) * P.LINE_H))
            b:SetWidth(COL_W - 6)
            b:Set(key)
        end
        for j = #list + 1, #playerUI[i] do playerUI[i][j]:Hide(); playerUI[i][j].key = nil end
        most = math.max(most, #list)
    end
    local hasPlayers = most > 0
    frame.plHead:SetShown(hasPlayers); frame.plHint:SetShown(hasPlayers); frame.plBg:SetShown(hasPlayers)
    if hasPlayers then
        local h = math.max(most * P.LINE_H, 44) + 12
        frame.plBg:ClearAllPoints()
        frame.plBg:SetPoint("TOPLEFT", 1, -y); frame.plBg:SetPoint("TOPRIGHT", -1, -y); frame.plBg:SetHeight(h)
        frame.plHead:ClearAllPoints(); frame.plHead:SetPoint("TOPLEFT", PAD + 2, -(y + 8))
        frame.plHint:ClearAllPoints(); frame.plHint:SetPoint("TOPLEFT", frame.plHead, "BOTTOMLEFT", 0, -4)
        y = y + h
    end
    y = y + 8
    for i, p in ipairs(pals) do
        local r = paladinRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", PAD - 6, -y)
        r:SetPoint("TOPRIGHT", -(PAD - 6), -y)
        r.name:SetText(ns.ColorName(p.name or p.key, "PALADIN"))
        r.sub:SetText(p.me and Theme.HexColor("accent", L.BLESS_YOU) or (p.addon == "lg" and L.BLESS_ADDON)
            or (p.addon == "pp" and L.BLESS_PP_GUEST) or Theme.HexColor("muted", L.BLESS_NO_ADDON))
        r.skills:SetText(skills(p))
        -- the row grows with the most single blessings in one of its cells
        local lines = 0
        for _, class in ipairs(B.CLASSES) do lines = math.max(lines, #P.SinglesIn(p, class)) end
        local h = math.max(ROW_H, CELL_TOP + lines * P.LINE_H + 10)
        r:SetHeight(h)
        for c, class in ipairs(B.CLASSES) do
            local cl = cell(r, c)
            cl:ClearAllPoints()
            cl:SetPoint("TOPLEFT", r, "TOPLEFT", colX(c) - (PAD - 6), -4)
            cl:SetHeight(h - 8)
            cl.p, cl.class = p, class
            local b = p.set and p.set[class]
            cl.blessing = b
            local present = (B.classUnits[class] and #B.classUnits[class] > 0) or solo
            if b then
                cl.icon:SetTexture(B.Icon(b)); cl.icon:Show(); cl.dash:Hide()
                local have, total = B.Wanted(class, b)
                cl.count:SetText(total > 0 and Theme.HexColor(have >= total and "good" or (have == 0 and "bad" or "warn"), ("%d/%d"):format(have, total)) or "")
                cl.count:Show()
            else
                cl.icon:Hide(); cl.count:Hide(); cl.dash:Show()
            end
            P.CellLines(cl, p, class, CELL_TOP)
            cl:SetAlpha(present and 1 or 0.35)
            paintCell(cl)
            cl:Show()
        end
        r:Show()
        y = y + h + 4
    end
    for i = #pals + 1, #rowsUI do rowsUI[i]:Hide() end
    frame.empty:SetShown(#pals == 0)
    if #pals == 0 then
        frame.empty:ClearAllPoints()
        frame.empty:SetPoint("TOP", 0, -(y + 4))
        frame.empty:Set("users", IsInGroup() and L.BLESS_NO_PALADINS or L.BLESS_NO_GROUP)
        y = y + 96
    end
    frame:SetHeight(y + 6 + FOOT_H)
    P.UpdateFly()
    P.Retip()
end

-- (called with the button that opened it: the window keeps its own place)
function A.Show()
    if not frame then create() end
    frame:Show()
    A.Draw()
end
function A.Toggle()
    if frame and frame:IsShown() then frame:Hide() else A.Show() end
end
function A.Shown() return frame ~= nil and frame:IsShown() end

ns.On("LG_BLESSINGS", function()
    if frame and frame:IsShown() then ns.Debounce("bless-assign-draw", 0.2, A.Draw) end
end)
