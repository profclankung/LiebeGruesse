-- Response popup: every raider answers for each item of a session.
-- Head: who distributes, the instance, time left, items and answers in big
-- numbers, a draining time bar. Per item: slot and item level, your equipped
-- item(s) with the difference, the answer buttons (colour dot, accent line
-- under your answer), a note and – when the session allows it – a roll.
local _, ns = ...
local UI, Theme, L, Items, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Council

local frame
local ROW_H = 78
local HEAD_H, HERO_H, FOOT_H = 34, 70, 42
local MAX_VISIBLE = 5

local function dot(c, size)
    if Council.Dot then return Council.Dot(c, size) end
    return ""
end

local function iconText(item, size)
    if not item then return "" end
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(Items.Icon(item), size or 14, size or 14)
end

local function qualityHex(info)
    local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    return c and ns.QHex(c) or "|cffffffff"
end

-- your equipped item(s) for the drop's slot: icon, item level and the difference
local function equippedText(info)
    local slots = info and Items.EQUIP_SLOTS[info.equipLoc] or {}
    local parts, lowest = {}, nil
    for e = 1, math.min(2, #slots) do
        local s = Items.String(ns.Call(GetInventoryItemLink, "player", slots[e]))
        if s then
            local lvl = Items.Level(s)
            local ei = Items.Info(s)
            parts[#parts + 1] = iconText(s, 14) .. " " .. qualityHex(ei) .. tostring(lvl or "?") .. "|r"
            if lvl and (not lowest or lvl < lowest) then lowest = lvl end
        end
    end
    if #parts == 0 then
        return #slots > 0 and Theme.HexColor("muted", L.LCP_NOTHING_EQUIPPED) or ""
    end
    local text = table.concat(parts, "   ")
    if lowest and info.level then
        local d = info.level - lowest
        text = text .. "   " .. Theme.HexColor(d > 0 and "good" or (d < 0 and "bad" or "muted"), (d > 0 and "+" or "") .. math.floor(d))
    end
    return text
end

-- Own look of a council text, picked in its "⋮" (settings page): size (0 = the
-- window's own), outline (default "SHADOW" = the window's usual drop shadow)
-- and an own colour. Registered again with the theme, so a theme change keeps it.
-- Untouched it looks exactly like the window's UI.Text.
local Text = {}
ns.CouncilText = Text
function Text.Apply(fs, o, prefix, size, head, role)
    local own = tonumber(o[prefix .. "Size"]) or 0
    if own > 0 then size = own end
    local outline = Theme.TextOutline(o[prefix .. "Outline"], "SHADOW")
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    local c = o[prefix .. "Color"]
    if type(c) ~= "table" then c = nil end
    Theme.RegisterText(fs, size, not c and role or nil, flags, head, true)
    Theme.SetFont(fs, Theme.Font(head), Theme.FontSize(size), flags, true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.8)
    else fs:SetShadowOffset(0, 0) end
    if c then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1)
    elseif role then fs:SetTextColor(Theme.Color(role)) end
end
-- the settings table for ns.QoLKit.TextOptions: unset outlines read as "SHADOW"
function Text.Store(tbl)
    return setmetatable({}, { __newindex = tbl, __index = function(_, k)
        local v = tbl[k]
        if v == nil and type(k) == "string" and k:find("Outline$") then return "SHADOW" end
        return v
    end })
end

local refresh

local function respond(i, key)
    local row = frame and frame.rows[i]
    Council.Respond(i, key, row and row.note:GetText() or "")
end

local function buildRow(parent, i)
    local row = UI.Panel(parent, "panel", "borderDim")
    row:SetHeight(ROW_H - 6)
    row.stripe = UI.Fill(row, "accent", "ARTWORK")
    row.stripe:SetWidth(2)
    row.stripe:SetPoint("TOPLEFT", 1, -1); row.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    row.icon = UI.ItemIcon(row, 40)
    row.icon:SetPoint("TOPLEFT", 12, -10)
    row.name = UI.Text(row, 13, "text")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, 0)
    row.slotText = UI.Text(row, 10, "muted", nil, nil, true)
    row.slotText:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.equipped = UI.Text(row, 11, "textDim")
    row.equipped:SetPoint("TOPLEFT", row.slotText, "BOTTOMLEFT", 0, -5)
    row.equippedHit = CreateFrame("Frame", nil, row)
    row.equippedHit:SetPoint("TOPLEFT", row.equipped, "TOPLEFT")
    row.equippedHit:SetPoint("BOTTOMRIGHT", row.equipped, "BOTTOMRIGHT")
    row.equippedHit:EnableMouse(true)
    row.equippedHit:SetScript("OnEnter", function(self)
        local info = row.info
        local slots = info and Items.EQUIP_SLOTS[info.equipLoc] or {}
        ns.TipOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.LC_EQUIPPED, 1, 1, 1)
        for e = 1, math.min(2, #slots) do
            local s = Items.String(ns.Call(GetInventoryItemLink, "player", slots[e]))
            local ei = s and Items.Info(s)
            if ei then GameTooltip:AddDoubleLine(iconText(s, 14) .. " " .. (ei.link or s), tostring(Items.Level(s) or ""), 1, 1, 1, 0.7, 0.7, 0.7) end
        end
        GameTooltip:Show()
    end)
    row.equippedHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- answer buttons in one strip; the chosen one gets the accent line
    row.strip = UI.Panel(row, "input", "borderDim")
    row.strip:SetHeight(26)
    row.buttons = {}
    row.note = UI.EditBox(row, 150, 22, L.LC_NOTE)
    row.note.onEnter = function(self)
        local s = Council.session
        if s and s.mine[i] and not s.items[i].awarded then respond(i, s.mine[i]) end
    end
    row.roll = UI.Button(row, L.LC_ROLL, 80, 22, function() ns.CouncilPopup.Roll(i) end, "sparkles")
    UI.AccentButton(row.roll)
    row.done = UI.Text(row, 12, "good")
    return row
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    frame:SetSize(700, 220)
    frame.defaultSize = { 700, 220 }
    -- width is free; the height follows the number of items
    UI.Resizable(frame, "lcPopup", 560, 160, 1400, 900, function() if frame:IsShown() then refresh() end end)
    frame.lgTitleH = HEAD_H   -- the steel line under the header, not through the title
    UI.Float(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetClampedToScreen(true)
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    ns.Movers.Attach("lcPopup", frame)
    _G.LiebeGruesseCouncilPopup = frame

    -- head: crest, "LOOT COUNCIL", who distributes
    local crest = frame:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "icon")
    crest:SetSize(20, 20)
    crest:SetPoint("TOPLEFT", 10, -7)
    frame.kicker = UI.Text(frame, 12, "text", nil, nil, true)
    frame.kicker:SetPoint("LEFT", crest, "RIGHT", 8, 0)
    frame.kicker:SetText(ns.Upper(L.LCT_KICKER))
    frame.sep = UI.Fill(frame, "borderDim", "ARTWORK")
    frame.sep:SetSize(1, 12)
    frame.sep:SetPoint("LEFT", frame.kicker, "RIGHT", 9, 0)
    frame.title = UI.Text(frame, 11, "muted")
    frame.title:SetPoint("LEFT", frame.sep, "RIGHT", 9, 0)
    UI.CloseX(frame, nil, 18, -8, -8)
    frame.headRule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.headRule)
    frame.headRule:SetPoint("TOPLEFT", 0, -HEAD_H); frame.headRule:SetPoint("TOPRIGHT", 0, -HEAD_H)

    -- hero: instance, time / items / answered
    frame.heroLine = UI.Fill(frame, "accent", "ARTWORK")
    frame.heroLine:SetSize(18, 1)
    frame.heroLine:SetPoint("TOPLEFT", 14, -HEAD_H - 16)
    frame.heroKicker = UI.Text(frame, 10, "muted", nil, nil, true)
    frame.heroKicker:SetPoint("LEFT", frame.heroLine, "RIGHT", 8, 0)
    frame.heroTitle = UI.Text(frame, 24, "text", nil, nil, true)
    frame.heroTitle:SetPoint("TOPLEFT", 14, -HEAD_H - 26)
    frame.stats = {}
    for k, key in ipairs({ "answered", "items", "time" }) do
        local c = CreateFrame("Frame", nil, frame)
        c:SetSize(86, 44)
        if k == 1 then c:SetPoint("TOPRIGHT", -14, -HEAD_H - 10) else c:SetPoint("RIGHT", frame.stats[k - 1], "LEFT", -10, 0) end
        c.value = UI.Text(c, 20, "text", "CENTER", nil, true)
        c.value:SetPoint("TOP", 0, 0)
        c.label = UI.Text(c, 10, "muted", "CENTER", nil, true)
        c.label:SetPoint("TOP", c.value, "BOTTOM", 0, -3)
        c.label:SetText(ns.Upper(L["LCP_STAT_" .. key:upper()]))
        frame.stats[k], frame.stats[key] = c, c
    end
    frame.heroTitle:SetPoint("RIGHT", frame.stats.time, "LEFT", -12, 0)
    frame.heroTitle:SetWordWrap(false)
    -- time bar: drains while the session waits for answers
    frame.track = UI.Fill(frame, "borderDim", "ARTWORK")
    frame.track:SetHeight(3)
    frame.track:SetPoint("TOPLEFT", 14, -HEAD_H - HERO_H)
    frame.track:SetPoint("TOPRIGHT", -14, -HEAD_H - HERO_H)
    frame.bar = UI.Fill(frame, "accent", "OVERLAY")
    frame.bar:SetHeight(3)
    frame.bar:SetPoint("TOPLEFT", frame.track, "TOPLEFT")

    frame.scroll, frame.body = UI.ScrollArea(frame)
    frame.scroll:SetPoint("TOPLEFT", 10, -HEAD_H - HERO_H - 10)
    frame.scroll:SetPoint("BOTTOMRIGHT", -10, FOOT_H + 4)
    frame.rows = {}

    -- foot: answers, pass all, close
    frame.footRule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.footRule)
    frame.footRule:SetPoint("BOTTOMLEFT", 0, FOOT_H); frame.footRule:SetPoint("BOTTOMRIGHT", 0, FOOT_H)
    frame.answered = UI.Text(frame, 11, "textDim")
    frame.answered:SetPoint("BOTTOMLEFT", 14, 14)
    frame.close = UI.Button(frame, L.CLOSE, 90, 24, function() frame:Hide() end)
    frame.close:SetPoint("BOTTOMRIGHT", -10, 9)
    UI.AccentButton(frame.close)
    frame.passAll = UI.Button(frame, L.LCP_PASS_ALL, 100, 24, function() ns.CouncilPopup.PassAll() end)
    frame.passAll:SetPoint("RIGHT", frame.close, "LEFT", -8, 0)
    frame.passAll.tip = { L.LCP_PASS_ALL_TIP }

    ns.OnUpdate(frame, "Popup.lua:219", function(self, elapsed)
        self.acc = (self.acc or 0) + elapsed
        if self.acc < 0.5 then return end
        self.acc = 0
        local s = Council.session
        if not s or s.ended then self:Hide(); return end
        local left = s.timeout - (GetTime() - s.receivedAt)
        if left <= 0 then
            for i in ipairs(s.items) do
                if not s.mine[i] then Council.Respond(i, "none", "") end
            end
            self:Hide()
            return
        end
        self.stats.time.value:SetText(ns.Duration(left))
        local w = self.track:GetWidth() or 0
        self.bar:SetWidth(math.max(1, w * math.min(1, left / math.max(1, s.timeout))))
        self.bar:SetVertexColor(Theme.Color(left < 20 and "warn" or "accent"))
    end)
end

-- answer buttons of one row: share the room of the right block
local function layoutButtons(row, s, i, answered, rightW)
    local n = #s.responses
    local bw = math.floor((rightW - 4) / math.max(1, n))
    for b, resp in ipairs(s.responses) do
        local btn = row.buttons[b]
        if not btn then
            btn = CreateFrame("Button", nil, row.strip)
            btn.hl = UI.Fill(btn, "hover", "HIGHLIGHT"); btn.hl:SetAllPoints()
            btn.text = UI.Text(btn, 12, "textDim", "CENTER")
            btn.text:SetPoint("CENTER", 0, 1)
            btn.line = UI.Fill(btn, "accent", "OVERLAY")
            btn.line:SetHeight(2)
            btn.line:SetPoint("BOTTOMLEFT", 6, 1); btn.line:SetPoint("BOTTOMRIGHT", -6, 1)
            btn:SetScript("OnEnter", function(self) if self.resp then UI.Tooltip(self, self.resp.t, { L.LCP_ANSWER_TIP }) end end)
            btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.buttons[b] = btn
        end
        btn.resp = resp
        btn:ClearAllPoints()
        btn:SetSize(bw, 24)
        btn:SetPoint("LEFT", 2 + (b - 1) * bw, 0)
        local on = answered == resp.k
        btn.text:SetText(dot(resp.c, 9) .. " " .. resp.t)
        btn.text:SetTextColor(Theme.Color(on and "text" or "textDim"))
        btn.text:SetWidth(bw - 4)
        btn.line:SetShown(on)
        btn:SetScript("OnClick", function() respond(i, resp.k) end)
        btn:Show()
    end
    for b = n + 1, #row.buttons do row.buttons[b]:Hide() end
end

function refresh()
    local s = Council.session
    if not frame or not s then return end
    frame.title:SetText(L.LCP_FROM:format(ns.Names.Display(s.ml)) .. (s.test and (" " .. Theme.HexColor("warn", L.LC_TEST_TAG)) or ""))
    local zone = ns.Call(GetInstanceInfo)
    frame.heroKicker:SetText(ns.Upper(L.LCP_KICKER))
    frame.heroTitle:SetText(ns.Upper(type(zone) == "string" and zone ~= "" and zone or L.PAGE_COUNCIL))
    local width = frame:GetWidth() or 700
    local rightW = math.max(280, math.min(430, math.floor(width * 0.46)))
    local open, mineCount = 0, 0
    for i, item in ipairs(s.items) do
        local row = frame.rows[i]
        if not row then
            row = buildRow(frame.body, i)
            frame.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", -10, -(i - 1) * ROW_H)
        row.icon:SetItem(item.s)
        local info = Items.Info(item.s)
        row.info = info
        Text.Apply(row.name, ns.CouncilPopup.Options(), "item", 13, false, "text")
        row.name:SetText(info and (qualityHex(info) .. info.name .. "|r") or L.LOADING)
        row.name:SetPoint("RIGHT", row, "RIGHT", -rightW - 24, 0)
        local slotName = info and info.equipLoc and _G[info.equipLoc] or ""
        local parts = {}
        if slotName ~= "" then parts[#parts + 1] = slotName end
        if info and info.level then parts[#parts + 1] = L.ITEM_LEVEL_SHORT .. " " .. info.level end
        row.slotText:SetText(ns.Upper(table.concat(parts, "  ·  ")))
        row.equipped:SetText(equippedText(info))

        local answered = s.mine[i]
        if not answered and not item.awarded and ns.Database.Settings().lcAutoPass and info and not Council.CanUse(item.s) then
            s.mine[i] = "autopass"
            answered = "autopass"
            ns.After(0.1, function() Council.Respond(i, "autopass", "") end)
        end
        if answered then mineCount = mineCount + 1 end
        local awarded = item.awarded ~= nil
        row.strip:ClearAllPoints()
        row.strip:SetPoint("TOPRIGHT", -12, -10)
        row.strip:SetWidth(rightW)
        layoutButtons(row, s, i, answered, rightW)
        row.strip:SetShown(not awarded)
        -- note, and the roll – only when the loot master asked you to roll for this item (Ben)
        local rolls = ns.CouncilPopup.RollAsked(s, i) and not awarded
        row.note:ClearAllPoints()
        row.note:SetPoint("TOPLEFT", row.strip, "BOTTOMLEFT", 0, -6)
        row.note:SetWidth(rolls and (rightW - 88) or rightW)
        row.note:SetShown(not awarded)
        row.roll:ClearAllPoints()
        row.roll:SetPoint("TOPRIGHT", row.strip, "BOTTOMRIGHT", 0, -6)
        row.roll:SetShown(rolls or false)
        local myRoll = s.myRolled and s.myRolled[i] and s.myRolls and s.myRolls[i]
        row.roll:SetText(myRoll and L.LCP_ROLLED:format(myRoll) or L.LC_ROLL)
        row.roll.tip = { myRoll and L.LCP_ROLLED_TIP or L.LCP_ROLL_TIP }
        row.done:ClearAllPoints()
        row.done:SetPoint("RIGHT", row, "RIGHT", -14, 0)
        if awarded then
            row.done:SetText(UI.Glyph("check", "good", 12) .. " " .. L.LC_AWARDED_TO:format(ns.Names.Display(item.awarded)))
        elseif answered == "autopass" or answered == "none" then
            local r = Council.ResponseInfo(answered, s)
            row.done:SetText(Theme.HexColor("muted", r.t))
        else
            row.done:SetText("")
        end
        row.done:SetShown(awarded or answered == "autopass" or answered == "none")
        if answered == "autopass" or answered == "none" then row.done:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -14, 10) end
        -- the stripe on the left: your answer's colour, accent while open, dim when given out
        local resp = answered and Council.ResponseInfo(answered, s)
        if awarded then row.stripe:SetVertexColor(Theme.Color("muted"))
        elseif resp and resp.c then row.stripe:SetVertexColor(resp.c[1], resp.c[2], resp.c[3], 1)
        else row.stripe:SetVertexColor(Theme.Color("accent")) end
        if not answered and not awarded then open = open + 1 end
        row:SetAlpha(awarded and 0.7 or 1)
        row:Show()
    end
    for i = #s.items + 1, #frame.rows do frame.rows[i]:Hide() end
    frame.body:SetHeight(math.max(1, #s.items * ROW_H))
    if frame.scroll.UpdateBar then frame.scroll.UpdateBar() end
    frame.stats.items.value:SetText(tostring(#s.items))
    frame.stats.answered.value:SetText(("%d/%d"):format(mineCount, #s.items))
    frame.answered:SetText(UI.Glyph("badge-check", mineCount == #s.items and "good" or "muted", 13) .. " " .. L.LCP_ANSWERED:format(mineCount, #s.items))
    frame.passAll:SetShown(open > 0)
    local left = s.timeout - (GetTime() - s.receivedAt)
    Text.Apply(frame.stats.time.value, ns.CouncilPopup.Options(), "time", 20, true, "text")
    frame.stats.time.value:SetText(ns.Duration(math.max(0, left)))
    local visible = math.min(MAX_VISIBLE, math.max(1, #s.items))
    local h = HEAD_H + HERO_H + 14 + visible * ROW_H + FOOT_H
    frame:SetHeight(h)
    if frame.SetResizeBounds then frame:SetResizeBounds(560, h, 1400, h) end
    return open
end

local Popup = {}
ns.CouncilPopup = Popup

-- your own look of the popup (item names, time left): Settings().lcPopup
function Popup.Options()
    local st = ns.Database.Settings()
    if type(st.lcPopup) ~= "table" then st.lcPopup = {} end
    return st.lcPopup
end

-- redraw after a change on the settings page (only while it is shown)
function Popup.Refresh()
    if frame and frame:IsShown() and Council.session then refresh() end
end

function Popup.Show()
    if not frame then create() end
    frame:Show()
    refresh()
end

function Popup.Frame() return frame end

-- Pass for every item you have not answered yet
function Popup.PassAll()
    local s = Council.session
    if not s or s.ended then return end
    for i, item in ipairs(s.items) do
        if not s.mine[i] and not item.awarded then Council.Respond(i, "pass", "") end
    end
end

-- A real /roll for an item; the result replaces the automatic tie breaker
-- (your answer is sent again with it). Only after the loot master asked you
-- to roll for this item (LRR); the roll itself is always your click.
function Popup.RollAsked(s, i)
    local t = s and s.rollAsked and s.rollAsked[i]
    -- rolled already: the button stays to show the result until the time is up
    return t ~= nil and GetTime() < t
end
local rollPattern, rollOrder
function Popup.Roll(i)
    local s = Council.session
    if not s or s.ended or not Popup.RollAsked(s, i) or not s.items[i] or s.items[i].awarded then return end
    Popup.rolling = { i = i, id = s.id, untilTime = GetTime() + 8 }
    if s.test or not RandomRoll then
        Popup.RollResult(math.random(1, 100))
        return
    end
    ns.Call(RandomRoll, 1, 100)
end

function Popup.RollResult(roll)
    local p = Popup.rolling
    local s = Council.session
    Popup.rolling = nil
    if not p or not s or s.id ~= p.id or not tonumber(roll) then return end
    s.myRolls = s.myRolls or {}
    s.myRolled = s.myRolled or {}
    s.myRolls[p.i], s.myRolled[p.i] = tonumber(roll), true
    if s.mine[p.i] and not s.items[p.i].awarded then respond(p.i, s.mine[p.i]) else ns.Fire("LG_COUNCIL") end
end

ns.On("CHAT_MSG_SYSTEM", function(_, text)
    local p = Popup.rolling
    if not p or GetTime() > p.untilTime or ns.IsSecret(text) or type(text) ~= "string" then return end
    if rollPattern == nil then
        rollPattern = false
        if type(RANDOM_ROLL_RESULT) == "string" then rollPattern, rollOrder = ns.FormatPattern(RANDOM_ROLL_RESULT) end
    end
    if not rollPattern then return end
    local who, roll, low, high = ns.MatchFormat(text, rollPattern, rollOrder)
    if not who or tonumber(low) ~= 1 or tonumber(high) ~= 100 then return end
    if not ns.Names.Same(ns.Names.Key(who), ns.Names.Me()) and who ~= ns.Call(UnitName, "player") then return end
    Popup.RollResult(roll)
end)

ns.On("LG_COUNCIL_START", function(_, s)
    if ns.Database.Settings().modules.council == false then return end
    if s and not s.ended then Popup.Show() end
end)
ns.On("LG_COUNCIL", function()
    if frame and frame:IsShown() then
        local open = refresh()
        if open == 0 then ns.After(4, function()
            local s = Council.session
            local still = 0
            if s then for i, item in ipairs(s.items) do if not s.mine[i] and not item.awarded then still = still + 1 end end end
            if still == 0 and frame then frame:Hide() end
        end) end
    end
end)
ns.On("LG_ITEMS", function() if frame and frame:IsShown() then refresh() end end)

ns.On("LG_READY", function()
    ns.Movers.Anchor("lcPopup", L.MOVER_LC_POPUP, { "TOP", "TOP", 0, -290 }, 700, 220, nil,
        { icon = "gem", scalable = true, placeholder = false, padlock = false, settings = function() ns.Window.ShowSettings("council", L.LC_PERSONAL_SECTION) end,
          preview = function(kit)
              local y = kit:Head("gem", 30, 1)
              for i = 1, 4 do
                  local top = y + 6 + (i - 1) * 44
                  if top + 40 > kit.h then break end
                  kit:Rect(10, top, 36, 36, "accentDim", 1)
                  kit:Rect(54, top + 6, 160, 5, "text", 0.85)
                  kit:Rect(54, top + 20, 100, 4, "textDim", 0.8)
                  for k = 1, 4 do kit:Button(kit.w - 10 - k * 86, top + 6, 80, 24) end
              end
          end })
end)
