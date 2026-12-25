-- Blessings window (/lg assign, the blessing button, the bar): every paladin ×
-- every class at a glance, nothing else around it. A cell: click = blessing
-- menu, mouse wheel cycles, right click removes; beside it how many have it,
-- below it the single blessings of that paladin ("icon Name"). Hovering a cell
-- unfolds the class for that paladin's singles, hovering or clicking a class
-- head its players (wheel = your single, click = pick a paladin's blessing).
-- Option "listPlayers" (footer, settings): every player listed by name over his
-- class instead, for single blessings without unfolding anything.
-- Header: smart assign, announce, clear (raid lead: whisper), presets, refresh,
-- undo, settings. Footer: free assignment, hint. Movable, remembers its place.
-- Nothing runs while it is closed.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local B = ns.Blessings
local P = ns.BlessPlayers
local A = {}
ns.BlessAssign = A

local PAD, NAME_W, COL_W, HEAD_H, CLASS_H = 14, 186, 90, 52, 46
local ROW_H, BADGE, CELL_TOP, FOOT_H = 58, 30, 46, 40
local CHIP_H, CHIP_GAP = 24, 3   -- the player list over the table (option)
local BADGE_X = -14            -- icon and count together sit in the middle of the column
local frame
local rowsUI, heads = {}, {}
local chips = {}               -- [class index] = { player buttons }
A.rows, A.heads, A.chips = rowsUI, heads, chips   -- (tests)
local function listed() return B.Settings().listPlayers == true end

local function isLead()
    if not ns.InGroup() then return false end
    return (ns.Call(UnitIsGroupLeader, "player") or ns.Call(UnitIsGroupAssistant, "player")) and true or false
end
local function blessIcon(b, size)
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(B.Icon(b) or 135995, size or 16, size or 16)
end
-- x of a class column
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

-- aura menu of one paladin: the auras he knows, who in his group has one already
local function auraMenu(anchor, p)
    local items = {}
    for i in ipairs(B.AURAS) do
        local note = ""
        if not B.AuraCan(p, i) then note = Theme.HexColor("muted", "  " .. L.BLESS_NOT_KNOWN)
        else
            local other = B.AuraTakenBy(p, i)
            if other then note = Theme.HexColor("muted", "  " .. L.BLESS_TAKEN_NOTE:format(ns.Names.Display(other.name or other.key))) end
        end
        items[#items + 1] = { value = i, text = ("|T%s:16:16:0:0:64:64:5:59:5:59|t  "):format(B.AuraIcon(i)) .. (B.AuraName(i) or "?") .. note }
    end
    items[#items + 1] = { value = "none", text = Theme.HexColor("muted", L.BLESS_NONE) }
    UI.OpenMenu(anchor, items, function(v) B.SetAura(p, v ~= "none" and v or nil) end, 230, p.aura or "none")
end

local function paintCell(c)
    local hover = c.hovered and c.p and B.CanEdit(c.p)
    c.badge:SetBackdropBorderColor(Theme.Color(hover and "accent" or (c.blessing and "border" or "borderDim")))
    c.hl:SetShown(hover and true or false)
end

local function cell(r, i)
    local c = r.cells[i]
    if c then return c end
    c = CreateFrame("Button", nil, r)
    c:SetWidth(COL_W - 4)
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c.hl = UI.Fill(c, "hover", "BACKGROUND"); c.hl:SetAllPoints(); c.hl:Hide()
    -- the blessing as a square badge (an empty one with a dash when none)
    c.badge = UI.Panel(c, "input", "borderDim")
    c.badge:SetSize(BADGE, BADGE)
    c.badge:SetPoint("TOP", 0, -((ROW_H - BADGE) / 2))
    c.badge:EnableMouse(false)
    c.icon = c.badge:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 2, -2); c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    Theme.Crop(c.icon)
    c.dash = UI.Text(c.badge, 12, "muted", "CENTER")
    c.dash:SetPoint("CENTER")
    c.dash:SetText("–")
    -- how many have it (3/5) right of the badge
    c.count = UI.Text(c, 11, "text", "LEFT", nil, true)
    c.count:SetPoint("LEFT", c.badge, "RIGHT", 4, 0)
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

-- the aura of a paladin: last column of his row
local function auraCell(r)
    if r.aura then return r.aura end
    local c = CreateFrame("Button", nil, r)
    c:SetWidth(COL_W - 4)
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c.hl = UI.Fill(c, "hover", "BACKGROUND"); c.hl:SetAllPoints(); c.hl:Hide()
    c.badge = UI.Panel(c, "input", "borderDim")
    c.badge:SetSize(BADGE, BADGE)
    c.badge:EnableMouse(false)
    c.icon = c.badge:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 2, -2); c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    Theme.Crop(c.icon)
    c.dash = UI.Text(c.badge, 12, "muted", "CENTER")
    c.dash:SetPoint("CENTER")
    c.dash:SetText("–")
    c:SetScript("OnClick", function(self, button)
        if not self.p then return end
        if not B.CanEdit(self.p) then ns.Print(L.BLESS_CANT_EDIT); return end
        if button == "RightButton" then B.SetAura(self.p, nil) else auraMenu(self, self.p) end
    end)
    c:EnableMouseWheel(true)
    c:SetScript("OnMouseWheel", function(self, delta)
        if not self.p then return end
        if not B.CanEdit(self.p) then ns.Print(L.BLESS_CANT_EDIT); return end
        B.CycleAura(self.p, delta)
        A.Draw()
    end)
    c:SetScript("OnEnter", function(self)
        if not self.p then return end
        self.hovered = true; paintCell(self)
        local lines = {}
        if ns.InRaid() or B.test then lines[#lines + 1] = L.BLESS_AURA_GROUP_TIP:format(B.Subgroup(self.p)) end
        lines[#lines + 1] = B.CanEdit(self.p) and L.BLESS_AURA_CELL_TIP or L.BLESS_CANT_EDIT
        UI.Tooltip(self, self.p.aura and B.AuraName(self.p.aura) or L.BLESS_NONE, lines)
    end)
    c:SetScript("OnLeave", function(self) self.hovered = nil; paintCell(self); GameTooltip:Hide() end)
    r.aura = c
    return c
end

-- what a paladin does in a few words: "Kings · every class", "Might + Wisdom · 3 singles"
local function role(p)
    local uses, n, present, given = {}, 0, 0, 0
    for _, class in ipairs(B.CLASSES) do
        local b = p.set and p.set[class]
        local there = B.classUnits[class] and #B.classUnits[class] > 0
        if there then present = present + 1 end
        if b and (there or not ns.InGroup()) then
            if not uses[b] then uses[b] = true; n = n + 1 end
            if there then given = given + 1 end
        end
    end
    local parts = {}
    for _, b in ipairs(B.LIST) do if uses[b.key] then parts[#parts + 1] = B.Name(b.key) end end
    local singles = #B.Singles(p)
    local text = table.concat(parts, " + ")
    if n == 1 and present > 1 and given == present then text = L.BLESS_ROLE_EVERY:format(text) end
    if singles > 0 then
        local s = singles == 1 and L.BLESS_ROLE_SINGLE or L.BLESS_ROLE_SINGLES:format(singles)
        text = text ~= "" and (text .. " · " .. s) or s
    end
    if text == "" then text = Theme.HexColor("muted", p.aura and L.BLESS_ROLE_AURA or L.BLESS_ROLE_NOTHING) end
    return text
end
A.Role = role

-- known blessings as small icons ("skills unknown" for paladins without data)
local function skills(p)
    if not p.addon then return Theme.HexColor("muted", L.BLESS_SKILLS_UNKNOWN) end
    local out = {}
    for _, b in ipairs(B.LIST) do
        local can = p.can and p.can[b.key]
        if can == nil or can > 0 then out[#out + 1] = blessIcon(b.key, 14) .. " " .. B.Name(b.key) end
    end
    return #out > 0 and table.concat(out, "  ") or Theme.HexColor("muted", "–")
end
local function stateText(p)
    return p.me and Theme.HexColor("accent", L.BLESS_YOU) or (p.addon == "lg" and L.BLESS_ADDON)
        or (p.addon == "pp" and L.BLESS_PP_GUEST) or Theme.HexColor("muted", L.BLESS_NO_ADDON)
end

local function paladinRow(i)
    local r = rowsUI[i]
    if r then return r end
    r = CreateFrame("Frame", nil, frame.card)
    r:SetHeight(ROW_H)
    -- your own row a little lighter
    r.own = UI.Fill(r, "rowAlt", "BACKGROUND"); r.own:SetAllPoints()
    r.rule = UI.Fill(r, "borderDim", "ARTWORK")
    r.rule:SetPoint("TOPLEFT"); r.rule:SetPoint("TOPRIGHT")
    UI.Hair(r.rule)
    r.name = UI.Text(r, 14, "text", nil, nil, true)
    r.name:SetPoint("TOPLEFT", PAD, -8)
    r.name:SetWidth(NAME_W - 10); r.name:SetWordWrap(false)
    r.role = UI.Text(r, 11, "text", nil, nil, true)
    r.role:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.role:SetWidth(NAME_W - 10); r.role:SetWordWrap(false)
    r.sub = UI.Text(r, 10, "muted")
    r.sub:SetPoint("TOPLEFT", r.role, "BOTTOMLEFT", 0, -2)
    r.sub:SetWidth(NAME_W - 10); r.sub:SetWordWrap(false)
    -- the name part: what he can give, his whole role line when it is cut
    r.who = CreateFrame("Frame", nil, r)
    r.who:SetPoint("TOPLEFT"); r.who:SetPoint("BOTTOMLEFT"); r.who:SetWidth(PAD + NAME_W - 4)
    r.who:EnableMouse(true)
    r.who:SetScript("OnEnter", function(self)
        local p = r.p
        if p then UI.Tooltip(self, ns.ColorName(p.name or p.key, "PALADIN"), { role(p), skills(p), stateText(p) }) end
    end)
    r.who:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.cells = {}
    rowsUI[i] = r
    return r
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    frame:SetSize(PAD * 2 + NAME_W + (#B.CLASSES + 1) * COL_W, 300)   -- (+1: auras)
    frame.lgTitleH = HEAD_H   -- the steel line under the header, not through the title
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

    -- header strip: icon, title, state; actions on the right
    frame.icon = UI.Icon(frame, "sparkles", 18, "accent")
    frame.icon:SetPoint("LEFT", frame, "TOPLEFT", PAD, -HEAD_H / 2)
    frame.title = UI.Text(frame, 20, "text", nil, nil, true)
    frame.title:SetPoint("LEFT", frame.icon, "RIGHT", 10, 0)
    frame.title:SetText(L.PAGE_BLESSINGS)
    frame.info = UI.Text(frame, 12, "muted")
    frame.info:SetPoint("LEFT", frame.title, "RIGHT", 12, -1)
    frame.info:SetWordWrap(false)
    frame.infoHit = CreateFrame("Frame", nil, frame)
    frame.infoHit:SetPoint("TOPLEFT", frame.info, "TOPLEFT", 0, 6); frame.infoHit:SetPoint("BOTTOMRIGHT", frame.info, "BOTTOMRIGHT", 0, -6)
    frame.infoHit:EnableMouse(true)
    frame.infoHit:SetScript("OnEnter", function(self) UI.Tooltip(self, L.BLESS_SYNC, { self.text or "" }) end)
    frame.infoHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.lead = UI.Panel(frame, "accentDim", "accentDim")
    frame.lead:SetSize(76, 18)
    frame.lead:SetPoint("LEFT", frame.info, "RIGHT", 10, 1)
    frame.lead.text = UI.Text(frame.lead, 9, "accent", "CENTER", nil, true)
    frame.lead.text:SetPoint("CENTER")
    frame.lead.text:SetText(ns.Upper(L.BLESS_RAID_LEAD))

    frame.close = UI.IconButton(frame, "x", 22, function() frame:Hide() end)
    frame.close:SetPoint("RIGHT", frame, "TOPRIGHT", -12, -HEAD_H / 2)
    frame.gear = UI.IconButton(frame, "settings", 22, function() ns.Window.ShowSettings("blessings") end)
    frame.gear:SetPoint("RIGHT", frame.close, "LEFT", -4, 0)
    frame.gear.tip = L.SETTINGS_TAB
    frame.refresh = UI.IconButton(frame, "rotate-ccw", 22, function() B.Rebuild(); B.Request(); B.Scan(); A.Draw() end)
    frame.refresh:SetPoint("RIGHT", frame.gear, "LEFT", -4, 0)
    frame.refresh.tip, frame.refresh.tipLines = L.BLESS_REFRESH, { L.BLESS_REFRESH_TIP }
    -- presets: load a saved plan, save this one, delete
    frame.presets = UI.IconButton(frame, "layers", 22, function(self) B.PresetMenu(self) end)
    frame.presets:SetPoint("RIGHT", frame.refresh, "LEFT", -4, 0)
    frame.presets.tip, frame.presets.tipLines = L.BLESS_PRESETS, { L.BLESS_PRESETS_TIP }
    frame.sep = UI.Fill(frame, "border", "ARTWORK")
    frame.sep:SetSize(1, 20)
    -- undo: the plan as it was before Smart assign, Clear or a preset
    frame.undo = UI.IconButton(frame, "undo-2", 22, function(self)
        if B.Undo() then A.Draw() end
        if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
    end)
    frame.undo:SetPoint("RIGHT", frame.presets, "LEFT", -4, 0)
    frame.undo.tip = L.BLESS_UNDO
    frame.sep:SetPoint("RIGHT", frame.undo, "LEFT", -9, 0)
    -- clear every assignment you may edit; a raid lead who is no paladin whispers them instead
    frame.second = UI.Button(frame, L.BLESS_CLEAR, 90, 28, function()
        if frame.second.whisper then B.WhisperAll(); return end
        if B.ClearAll() == 0 then ns.Print(L.BLESS_CANT_EDIT) end
    end, "x")
    frame.second:SetPoint("RIGHT", frame.sep, "LEFT", -9, 0)
    frame.announce = UI.Button(frame, L.BLESS_ANNOUNCE, 100, 28, function() B.Announce() end, "megaphone")
    frame.announce:SetPoint("RIGHT", frame.second, "LEFT", -6, 0)
    frame.smart = UI.Button(frame, L.BLESS_SMART, 122, 28, function() B.SmartAssign() end, "sparkles")
    frame.smart:SetPoint("RIGHT", frame.announce, "LEFT", -6, 0)
    frame.smart.tip = { L.BLESS_SMART_TIP }
    UI.AccentButton(frame.smart)

    -- the table: head line (counts, class names), then one row per paladin
    frame.card = CreateFrame("Frame", nil, frame)
    frame.card:SetPoint("TOPLEFT", 1, -HEAD_H); frame.card:SetPoint("TOPRIGHT", -1, -HEAD_H)
    frame.card.head = UI.Fill(frame.card, "rowAlt", "BORDER")
    frame.card.head:SetPoint("TOPLEFT"); frame.card.head:SetPoint("TOPRIGHT"); frame.card.head:SetHeight(CLASS_H)
    frame.card.head:SetAlpha(0.6)
    frame.palHead = UI.Text(frame.card, 11, "textDim")
    frame.palHead:SetPoint("LEFT", frame.card, "TOPLEFT", PAD, -CLASS_H / 2)
    for i, class in ipairs(B.CLASSES) do
        local h = CreateFrame("Button", nil, frame.card)
        h.class = class
        h.hl = UI.Fill(h, "hover", "HIGHLIGHT"); h.hl:SetAllPoints()
        h:SetSize(COL_W - 4, CLASS_H)
        h:SetPoint("TOPLEFT", colX(i), 0)
        local cr, cg, cb = ns.ClassColor(class)
        h.name = UI.Text(h, 13, "text", "CENTER", nil, true)
        h.name:SetPoint("CENTER", 0, 6)
        h.name:SetWidth(COL_W - 6); h.name:SetWordWrap(false)
        h.name:SetText(ns.Hex(cr, cg, cb, ns.ClassName(class)))
        h.count = UI.Text(h, 10, "muted", "CENTER")
        h.count:SetPoint("TOP", h.name, "BOTTOM", -5, -2)
        h.chevron = UI.Icon(h, "chevron-down", 9, "muted")
        h.chevron:SetPoint("LEFT", h.count, "RIGHT", 2, 0)
        -- hovering or a click: the players of the class (singles)
        -- (not while the names are listed above anyway)
        local function unfold(self) if not listed() then P.ShowClass(self) end end
        h:SetScript("OnEnter", unfold)
        h:SetScript("OnClick", unfold)
        heads[i] = h
    end
    -- last column: the aura of each paladin
    frame.auraHead = UI.Text(frame.card, 13, "text", "CENTER", nil, true)
    frame.auraHead:SetPoint("CENTER", frame.card, "TOPLEFT", colX(#B.CLASSES + 1) + (COL_W - 4) / 2, -CLASS_H / 2 + 6)
    frame.auraHead:SetText(L.BLESS_AURA_HEAD)
    frame.auraSub = UI.Text(frame.card, 10, "muted", "CENTER")
    frame.auraSub:SetPoint("TOP", frame.auraHead, "BOTTOM", 0, -2)
    frame.auraSub:SetText(L.BLESS_AURA_HEAD_SUB)

    -- over the table (option): the players of every class by name
    frame.plHead = UI.Text(frame, 13, "text", nil, nil, true)
    frame.plHead:SetPoint("TOPLEFT", PAD + 1, -(HEAD_H + 12))
    frame.plHead:SetText(L.BLESS_PLAYERS_HEAD)
    frame.plHint = UI.Text(frame, 10, "muted")
    frame.plHint:SetPoint("TOPLEFT", frame.plHead, "BOTTOMLEFT", 0, -4)
    frame.plHint:SetWidth(NAME_W - 14)
    frame.plHint:SetWordWrap(true)
    frame.plHint:SetText(L.BLESS_PLAYERS_HINT)

    -- footer: free assignment, the player list, the hint
    frame.footBg = UI.Fill(frame, "panel", "BACKGROUND")
    frame.footBg:SetPoint("BOTTOMLEFT", 1, 1); frame.footBg:SetPoint("BOTTOMRIGHT", -1, 1); frame.footBg:SetHeight(FOOT_H - 1)
    frame.footRule = UI.Fill(frame, "borderDim", "ARTWORK")
    UI.Hair(frame.footRule)
    frame.footRule:SetPoint("BOTTOMLEFT", 1, FOOT_H); frame.footRule:SetPoint("BOTTOMRIGHT", -1, FOOT_H)
    local free = UI.Check(frame, L.BLESS_FREE, function() return B.Settings().freeAssign end,
        function(v) B.Settings().freeAssign = v; B.Share(B.Me()) end, L.BLESS_FREE_TIP)
    free:SetPoint("BOTTOMLEFT", PAD, 9)
    frame.free = free
    local list = UI.Check(frame, L.BLESS_LIST_PLAYERS, listed,
        function(v) B.Settings().listPlayers = v; P.HideFlies(); A.Draw() end, L.BLESS_LIST_PLAYERS_TIP)
    list:SetPoint("LEFT", free, "RIGHT", 18, 0)
    frame.list = list
    frame.hint = UI.Text(frame, 11, "muted", "RIGHT")
    frame.hint:SetPoint("BOTTOMRIGHT", -PAD, 14)
    frame.hint:SetText(L.BLESS_ASSIGN_HINT)
    frame.empty = UI.Empty(frame.card)
    frame:HookScript("OnShow", function() A.Draw() end)
    -- while it is open: talents of players nobody knows yet (their spec icon, and what
    -- Smart assign plans for them), and who died or went offline in the player list
    frame.elapsed = 0
    ns.OnUpdate(frame, "Assign.lua:look", function(self, el)
        self.elapsed = self.elapsed + el
        if self.elapsed < 2.2 then return end
        self.elapsed = 0
        if B.test then return end
        A.LookUpSpecs()
        if listed() and A.AwaySig() ~= self.awaySig then A.Draw() end
    end)
    frame:Hide()
end

-- one inspect at a time, twice per player at most (Inspect.Request has the rules: range, no combat)
local asked = {}
function A.LookUpSpecs()
    if ns.InCombat() then return false end
    for key, m in pairs(B.members) do
        if key ~= ns.Names.Me() and (asked[key] or 0) < 2 and not B.SpecPoints(key, m.class) and ns.Inspect.Request(m.unit, true) then
            asked[key] = (asked[key] or 0) + 1
            return true
        end
    end
    return false
end
ns.On("LG_PROFILE", function(_, key)
    if frame and frame:IsShown() and key and B.members[key] then ns.Debounce("bless-assign-draw", 0.2, A.Draw) end
end)
function A.AwaySig()
    local out = {}
    for key, m in pairs(B.members) do local a = B.Away(m.unit); if a then out[#out + 1] = key .. a end end
    table.sort(out)
    return table.concat(out, ",")
end

-- the players of every class by name, each column over its class; returns the
-- height it takes (0: switched off or nobody there)
local function drawPlayers()
    local on, most = listed(), 0
    for i, class in ipairs(B.CLASSES) do
        local keys = on and P.ClassPlayers(class) or {}
        chips[i] = chips[i] or {}
        for j, key in ipairs(keys) do
            local b = chips[i][j]
            if not b then
                b = P.Button(frame)
                b.short = true
                b.bg = UI.Fill(b, "rowAlt", "BACKGROUND"); b.bg:SetAllPoints()
                b:SetSize(COL_W - 4, CHIP_H)
                b:SetPoint("TOPLEFT", colX(i) + 1, -(HEAD_H + 10 + (j - 1) * (CHIP_H + CHIP_GAP)))
                chips[i][j] = b
            end
            b:Set(key)
        end
        for j = #keys + 1, #chips[i] do chips[i][j]:Hide(); chips[i][j].key = nil end
        most = math.max(most, #keys)
    end
    frame.plHead:SetShown(most > 0); frame.plHint:SetShown(most > 0)
    if most == 0 then return 0 end
    -- (at least as high as the heading and its hint on the left)
    local text = 12 + 16 + 4 + math.max(12, frame.plHint:GetStringHeight() or 0) + 10
    return math.max(text, 10 + most * (CHIP_H + CHIP_GAP) - CHIP_GAP + 10)
end

function A.Draw()
    if not frame or not frame:IsShown() then return end
    if not B.test then B.Rebuild() end
    local zone = ns.Call(GetInstanceInfo)
    local where = B.test and (L.TEST_TAG .. " " .. L.BLESS_RAID)
        or (ns.InGroup() and zone and zone ~= "") and zone or (ns.InRaid() and L.BLESS_RAID or ns.InGroup() and L.BLESS_GROUP or L.BLESS_SOLO_TITLE)
    local sum = B.Summary()
    frame.info:SetText(where .. "  ·  " .. L.BLESS_INFO_SYNCED:format(sum.synced, sum.paladins)
        .. "  ·  " .. (sum.missing > 0 and Theme.HexColor("bad", L.BLESS_OV_MISSING_SHORT:format(sum.missing)) or Theme.HexColor("good", L.BLESS_OV_ALL_UP_SHORT)))
    frame.infoHit.text = (L.BLESS_STRIP_SYNC:format(sum.synced, sum.paladins, sum.pallyPower or 0))
    -- a raid lead / assist without paladin powers: whisper instead of clear
    local lead = (isLead() or B.test) and not B.IsPaladin()
    frame.lead:SetShown(lead)
    frame.second.whisper = lead
    frame.second:SetText(lead and L.BLESS_WHISPER_BTN or L.BLESS_CLEAR)
    frame.second.tip = { lead and L.BLESS_WHISPER_TIP or L.BLESS_CLEAR_TIP }
    frame.free.toggle:Refresh()
    frame.list.toggle:Refresh()
    local step = B.UndoLabel()
    frame.undo:SetEnabled(step ~= nil)
    frame.undo:SetAlpha(step and 1 or 0.35)
    frame.undo.tipLines = { step and L.BLESS_UNDO_TIP:format(step) or L.BLESS_UNDO_NONE }
    frame.awaySig = listed() and A.AwaySig() or nil
    local top = HEAD_H + drawPlayers()
    frame.card:ClearAllPoints()
    frame.card:SetPoint("TOPLEFT", 1, -top); frame.card:SetPoint("TOPRIGHT", -1, -top)
    local solo = not ns.InGroup() and not B.test
    local players, singles = 0, 0
    for i, class in ipairs(B.CLASSES) do
        local n = #(B.classUnits[class] or {})
        heads[i].count:SetText(n > 0 and (n == 1 and L.BLESS_ONE_PLAYER or L.BLESS_N_PLAYERS:format(n)) or "–")
        heads[i].chevron:SetShown(n > 0 and not listed())
        players = players + n
        heads[i]:SetAlpha((n > 0 or solo) and 1 or 0.35)
    end

    -- paladin rows inside the card
    local pals = B.PaladinList()
    for _, p in ipairs(pals) do singles = singles + #B.Singles(p) end
    frame.palHead:SetText((players == 1 and L.BLESS_ONE_PLAYER or L.BLESS_N_PLAYERS:format(players))
        .. (singles > 0 and (" · " .. (singles == 1 and L.BLESS_ROLE_SINGLE or L.BLESS_ROLE_SINGLES:format(singles))) or ""))
    local y = CLASS_H
    for i, p in ipairs(pals) do
        local r = paladinRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", frame.card, "TOPLEFT", 0, -y)
        r:SetPoint("TOPRIGHT", frame.card, "TOPRIGHT", 0, -y)
        r.p = p
        r.own:SetShown(p.me and true or false)
        r.name:SetText(ns.ColorName(p.name or p.key, "PALADIN"))
        r.role:SetText(role(p))
        -- in a raid: his group (auras reach only that one)
        r.sub:SetText(stateText(p) .. ((ns.InRaid() or B.test) and (" · " .. L.BLESS_GROUP_SHORT:format(B.Subgroup(p))) or ""))
        -- the row grows with the most single blessings in one of its cells
        local lines = 0
        for _, class in ipairs(B.CLASSES) do lines = math.max(lines, #P.SinglesIn(p, class)) end
        local h = lines > 0 and (CELL_TOP + lines * P.LINE_H + 6) or ROW_H
        r:SetHeight(h)
        for c, class in ipairs(B.CLASSES) do
            local cl = cell(r, c)
            cl:ClearAllPoints()
            cl:SetPoint("TOPLEFT", r, "TOPLEFT", colX(c), -1)
            cl:SetHeight(h - 2)
            cl.badge:ClearAllPoints()
            cl.badge:SetPoint("TOP", BADGE_X, -10)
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
        local ac = auraCell(r)
        ac:ClearAllPoints()
        ac:SetPoint("TOPLEFT", r, "TOPLEFT", colX(#B.CLASSES + 1), -1)
        ac:SetHeight(h - 2)
        ac.badge:ClearAllPoints()
        ac.badge:SetPoint("TOP", 0, -10)
        ac.p, ac.blessing = p, p.aura
        if p.aura then ac.icon:SetTexture(B.AuraIcon(p.aura)); ac.icon:Show(); ac.dash:Hide()
        else ac.icon:Hide(); ac.dash:Show() end
        paintCell(ac)
        ac:Show()
        r:Show()
        y = y + h
    end
    for i = #pals + 1, #rowsUI do rowsUI[i]:Hide() end
    frame.empty:SetShown(#pals == 0)
    if #pals == 0 then
        frame.empty:ClearAllPoints()
        frame.empty:SetPoint("TOP", 0, -(y + 8))
        frame.empty:Set("users", ns.InGroup() and L.BLESS_NO_PALADINS or L.BLESS_NO_GROUP)
        y = y + 96
    end
    frame.card:SetHeight(y)
    frame:SetHeight(top + y + FOOT_H + 1)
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
