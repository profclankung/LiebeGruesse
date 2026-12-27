-- Response popup: every raider answers for each item of a session.
-- Head: who distributes, a sound switch, the time left, a draining bar.
-- Items your class can never use are passed for you and hidden. One card per
-- open item: kind and item level, your worn item with the difference, the
-- answer buttons in a row (a button may need a note first), the note and –
-- when the loot master asked – a roll. Answered items fold into one line;
-- the popup closes by itself when everything is answered.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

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

local frame
-- compact by default; width and list height follow the corner grip (saved)
local W, HEAD_H, FOOT_H, PAD = 440, 44, 48, 12
local MAX_BODY = 380

local function dot(c, size)
    if Council.Dot then return Council.Dot(c, size) end
    return ""
end

local function qualityHex(info)
    local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    return c and ns.QHex(c) or "|cffffffff"
end

-- your worn item for the drop's slot (the lowest of two): string, level
local function worn(info)
    local slots = info and Items.EQUIP_SLOTS[info.equipLoc] or {}
    local best, bl
    for e = 1, math.min(2, #slots) do
        local s = Items.String(ns.Call(GetInventoryItemLink, "player", slots[e]))
        local lvl = s and Items.Level(s)
        if s and (not bl or (lvl or 0) < bl) then best, bl = s, lvl or 0 end
    end
    return best, bl, #slots > 0
end

-- "Two-hand sword · not on your list", "Tier token · Warrior, Rogue"; an upgrade of
-- your list (P1, P2) comes back as second and third value: tier, "P1 · BiS for you"
local function kindLine(item, info)
    local tok = ns.Bis and ns.Bis.Becomes(item.s)
    local word = ns.Bis and ns.Bis.Rewards(item.s) and L.LCX_QUEST or L.LCX_TOKEN
    if item.ty == "token" and not (tok and ns.Bis.HasData()) then
        local cls = Council.ClassNames(item.s)
        return word .. (cls and (" · " .. cls) or "")
    end
    local slot = info and info.equipLoc and _G[info.equipLoc] or ""
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, _, subType, _, _, classID = ns.Call(instant, item.s)
    if classID == 2 and type(subType) == "string" and subType ~= "" and slot ~= subType then slot = slot .. " " .. subType:lower() end
    local parts, tier, tag = {}, nil, nil
    if tok then slot = word end
    if slot ~= "" then parts[#parts + 1] = slot end
    -- (no item level: room for the prio hint)
    -- the guild's list: "P1 BiS for you", "P2 close to BiS (−0.6)", "– not on your list"
    local Bis = ns.Bis
    if Bis and Bis.HasData() then
        local spec = Bis.SpecOf(ns.Names.Me())
        if spec and Bis.HasList(spec) then
            local gear = ns.Profile and ns.Profile.ReadGear("player") or {}
            local ev = Bis.Evaluate(item.s, spec, Bis.WornFor(item.s, spec, gear))
            -- a token or quest drop: what it becomes for your spec
            if ev.piece then parts = { L.BIS_POP_PIECE:format(Items.NameText("item:" .. ev.piece)) } end
            local hint
            if ev.status == "has" then hint = L.BIS_POP_HAS
            elseif ev.tier == "p1" then hint = L.BIS_POP_P1
            elseif ev.tier == "p2" then hint = L.BIS_POP_P2:format(Bis.DeltaText(ev.entry))
            elseif ev.tier == "p3" then hint = L.BIS_POP_P3:format(Bis.DeltaText(ev.entry))
            else hint = L.BIS_POP_NONE end
            if ev.status == "better" and ev.tier ~= "none" then hint = L.BIS_POP_BETTER end
            if (ev.tier == "p1" or ev.tier == "p2") and ev.status ~= "has" and ev.status ~= "better" then
                tier, tag = ev.tier, ev.tier:upper() .. " · " .. hint
            else parts[#parts + 1] = Bis.TierText(ev.tier) .. " " .. Theme.HexColor("textDim", hint) end
        end
    end
    return table.concat(parts, " · "), tier, tag
end

-- P1 / P2 on a card: a bar down its left side, its edge and a filled tag in the tier's colour
local function markTier(c, tier, tag)
    c.bar:SetShown(tier ~= nil)
    c.tag:SetShown(tier ~= nil)
    c.kind:ClearAllPoints()
    if tier then
        local hex = ns.Bis.TIER_HEX[tier]
        local r, g, b = tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
        c.bar:SetVertexColor(r, g, b, 1)
        c:SetBackdropBorderColor(r, g, b, 1)
        c.tag:SetBackdropColor(r, g, b, 0.2)
        c.tag.text:SetTextColor(r, g, b)
        c.tag.text:SetText(tag)
        c.tag:SetWidth(math.ceil(c.tag.text:GetStringWidth() or 80) + 12)
        c.kind:SetPoint("LEFT", c.tag, "RIGHT", 7, 0)
    else
        c:SetBackdropBorderColor(Theme.Color("borderDim"))
        c.kind:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, -16)
    end
    c.kind:SetPoint("RIGHT", c.worn, "LEFT", -8, 0)
end

local refresh, giveBack
local previewing   -- building / drawing the preview instance of the settings

local function respond(i, key)
    local card = frame and frame.cards[i]
    Council.Respond(i, key, card and card.note:GetText() or "")
    if card then card.need = nil end
    if frame and frame:IsShown() then refresh() end
end

-- the answer button that needs a note: waits for the note, else sends
local function press(i, resp)
    local card = frame.cards[i]
    local note = card and card.note:GetText() or ""
    if resp.note and note:gsub("%s", "") == "" then
        card.need = resp.k
        refresh()
        card.note:SetFocus()
        return
    end
    respond(i, resp.k)
end

local function buildCard(parent, i)
    local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Round(c, 3, true)
    UI.Skin(c, "panel", "borderDim")
    c.icon = UI.ItemIcon(c, 28)
    c.icon:SetPoint("TOPLEFT", 8, -8)
    c.name = UI.Text(c, 12.5, "text", nil, nil, true)
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 0)
    c.name:SetHeight(15); c.name:SetWordWrap(false)
    c.kind = UI.Text(c, 10, "textDim")
    c.kind:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, -16)
    c.kind:SetHeight(12); c.kind:SetWordWrap(false)
    c.bar = UI.Fill(c, "accent", "ARTWORK")
    c.bar:SetWidth(4)
    c.bar:SetPoint("TOPLEFT", 0, 0); c.bar:SetPoint("BOTTOMLEFT", 0, 0)
    c.tag = UI.RoundFill(c, 3)
    c.tag:SetHeight(15)
    c.tag:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, -15)
    c.tag.text = UI.Text(c.tag, 10.5, "text", "CENTER", nil, true)
    c.tag.text:SetPoint("CENTER", 0, 0)
    c.icon:EnableMouse(true)
    c.icon:SetScript("OnEnter", function(self) local s = Council.session; local it = s and s.items[i]; if it then Items.ShowTooltip(self, it.s) end end)
    c.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- the wheel over a card (buttons, note, chip) scrolls the list of items
    c:EnableMouseWheel(true)
    c:SetScript("OnMouseWheel", function(_, delta)
        local sc = parent and parent:GetParent()
        local fn = sc and sc:GetScript("OnMouseWheel")
        if fn then fn(sc, delta) end
    end)
    -- worn item (or the token chip) on the right
    c.worn = CreateFrame("Frame", nil, c, "BackdropTemplate")
    UI.Round(c.worn, 3, true)
    UI.Skin(c.worn, "row", "row")
    c.worn:SetHeight(22)
    c.worn:SetPoint("TOPRIGHT", -8, -11)
    c.worn.icon = c.worn:CreateTexture(nil, "ARTWORK")
    c.worn.icon:SetSize(16, 16); c.worn.icon:SetPoint("LEFT", 4, 0)
    ns.Theme.Crop(c.worn.icon)
    c.worn.text = UI.Text(c.worn, 10.5, "textDim")
    c.worn.text:SetPoint("LEFT", c.worn.icon, "RIGHT", 6, 0)
    c.worn:EnableMouse(true)
    c.worn:SetScript("OnEnter", function(self)
        if not self.s then return end
        Items.ShowTooltip(self, self.s)
        if self.tipD and GameTooltip:IsShown() then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.LCP_DIFF_TIP, 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
        end
    end)
    c.worn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c.name:SetPoint("RIGHT", c.worn, "LEFT", -8, 0)
    c.kind:SetPoint("RIGHT", c.worn, "LEFT", -8, 0)
    c.buttons = {}
    c.needText = UI.Text(c, 10.5, "warn", nil, nil, true)
    c.note = UI.EditBox(c, 200, 26, L.LCP_NOTE_PH)
    c.note.onEnter = function()
        local s = Council.session
        if not s then return end
        local key = c.need or s.mine[i]
        if key and not s.items[i].awarded then respond(i, key) end
    end
    c.roll = UI.Button(c, L.LC_ROLL, 50, 24, function() ns.CouncilPopup.Roll(i) end)
    -- the note: a pencil at the end of the buttons opens the field (a required note opens it by itself)
    c.pencil = UI.IconButton(c, "pencil", 24, function()
        c.showNote = not c.showNote
        refresh()
        if c.showNote then c.note:SetFocus() end
    end)
    c.pencil.tip = L.LCP_NOTE_PH
    c.done = UI.Text(c, 11, "good")
    return c
end

-- the answer buttons of a card in one row
local function layoutButtons(c, s, i, answered, y, width)
    local list = Council.ItemResponses(s, i)
    -- your class can never wear it: only Pass
    if not previewing and Council.Locked(s.items[i].s) then
        local pass
        for _, r in ipairs(list) do if r.k == "pass" then pass = r end end
        list = { pass or { k = "pass", t = L.LC_AUTOPASSED, c = { 0.5, 0.5, 0.5 } } }
    end
    local n = #list
    local gap = 5
    local bw = math.floor((width - (n - 1) * gap) / math.max(1, n))
    for b, resp in ipairs(list) do
        local btn = c.buttons[b]
        if not btn then
            btn = CreateFrame("Button", nil, c, "BackdropTemplate")
            UI.Round(btn, 3)
            btn.text = UI.Text(btn, 11, "text", "CENTER", nil, true)
            btn.text:SetPoint("CENTER", 0, 0)
            btn.line = UI.Fill(btn, "accent", "OVERLAY")
            btn.line:SetHeight(2)
            btn.line:SetPoint("BOTTOMLEFT", 6, 1); btn.line:SetPoint("BOTTOMRIGHT", -6, 1)
            btn:SetScript("OnEnter", function(self)
                if not self.on then self:SetBackdropBorderColor(Theme.Color("textDim")) end
                if self.resp then UI.Tooltip(self, self.resp.t, { self.resp.note and L.LCP_NEEDS_NOTE_TIP or L.LCP_ANSWER_TIP }) end
            end)
            btn:SetScript("OnLeave", function(self)
                if not self.on then self:SetBackdropBorderColor(UI.LOOK.btnEdge[1], UI.LOOK.btnEdge[2], UI.LOOK.btnEdge[3], 1) end
                GameTooltip:Hide()
            end)
            c.buttons[b] = btn
        end
        btn.resp = resp
        local on = answered == resp.k or c.need == resp.k
        btn.on = on
        btn:ClearAllPoints()
        btn:SetSize(bw, 24)
        btn:SetPoint("TOPLEFT", 8 + (b - 1) * (bw + gap), y)
        btn.text:SetText(dot(resp.c, 8) .. " " .. resp.t)
        btn.text:SetWidth(bw - 6)
        if on then
            btn:SetBackdropColor(resp.c[1] * 0.35, resp.c[2] * 0.35, resp.c[3] * 0.35, 1)
            btn:SetBackdropBorderColor(math.min(1, resp.c[1] + 0.2), math.min(1, resp.c[2] + 0.2), math.min(1, resp.c[3] + 0.2), 1)
        else
            local B = UI.LOOK.button
            btn:SetBackdropColor(B[1], B[2], B[3], 1)
            btn:SetBackdropBorderColor(UI.LOOK.btnEdge[1], UI.LOOK.btnEdge[2], UI.LOOK.btnEdge[3], 1)
        end
        btn.line:SetShown(on)
        btn.line:SetVertexColor(resp.c[1], resp.c[2], resp.c[3], 1)
        btn:SetScript("OnClick", function() press(i, resp) end)
        btn:Show()
    end
    for b = n + 1, #c.buttons do c.buttons[b]:Hide() end
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    -- the size from the corner grip: width, and the list's height (MAX_BODY)
    local sz = ns.Database.Settings().sizes and ns.Database.Settings().sizes.lcPopup
    if type(sz) == "table" and tonumber(sz[1]) and tonumber(sz[2]) then
        W = math.max(380, math.min(900, sz[1]))
        MAX_BODY = math.max(160, math.min(900, sz[2] - HEAD_H - FOOT_H - 60))
    end
    frame:SetSize(W, 300)
    frame.defaultSize = { 440, 500 }
    local grip = UI.Resizable(frame, "lcPopup", 380, 220, 900, 1100)
    local function takeSize()
        W = math.floor(frame:GetWidth() + 0.5)
        MAX_BODY = math.max(160, math.floor(frame:GetHeight() + 0.5) - HEAD_H - FOOT_H - 60)
        if refresh then refresh() end
    end
    grip:HookScript("OnMouseUp", function() takeSize(); if ns.CouncilPopup then ns.CouncilPopup.Dock() end end)
    grip:HookScript("OnDoubleClick", function() W, MAX_BODY = 440, 380; frame:SetWidth(W); if refresh then refresh() end end)
    frame.lgTitleH = HEAD_H
    UI.Float(frame)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetClampedToScreen(true)
    -- (council: dragged away it stays there until "Dock" brings it back beside the council window)
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); ns.CouncilPopup.Dragged() end)
    if not previewing then
        ns.Movers.Attach("lcPopup", frame)
        _G.LiebeGruesseCouncilPopup = frame
        frame:HookScript("OnHide", function() giveBack() end)
    end

    -- head: crest, "Loot Council", from the loot master; sound, time left, close
    local crest = frame:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "icon")
    crest:SetSize(18, 18)
    crest:SetPoint("TOPLEFT", 14, -13)
    frame.kicker = UI.Text(frame, 16, "text", nil, nil, true)
    frame.kicker:SetPoint("LEFT", crest, "RIGHT", 8, 0)
    frame.kicker:SetText(L.PAGE_COUNCIL)
    frame.title = UI.Text(frame, 11, "textDim")
    frame.title:SetPoint("LEFT", frame.kicker, "RIGHT", 8, -1)
    local close = UI.CloseX(frame, nil, 18, -10, -13)
    if frame.moreX then frame.moreX:Hide() end
    frame.time = UI.Text(frame, 17, "warn", "RIGHT", nil, true)
    frame.time:SetPoint("RIGHT", close, "LEFT", -14, 0)
    frame.sound = UI.IconButton(frame, "volume-2", 18, function()
        local st = ns.Database.Settings()
        st.lcSound = st.lcSound == false
        refresh()
    end)
    frame.sound:SetPoint("RIGHT", frame.time, "LEFT", -12, 0)
    -- dragged away: back beside the council window
    frame.pin = UI.IconButton(frame, "magnet", 18, function() ns.CouncilPopup.DockAgain() end)
    frame.pin:SetPoint("RIGHT", frame.sound, "LEFT", -6, 0)
    frame.pin.tip = L.LCP_DOCK
    -- (the line ends before the buttons instead of running under them)
    function frame.ShowPin(on)
        frame.pin:SetShown(on)
        frame.title:SetPoint("RIGHT", frame.sound, "LEFT", on and -30 or -8, 0)
    end
    frame.ShowPin(false)
    frame.title:SetWordWrap(false)
    -- time bar: drains while the session waits for answers
    frame.track = UI.Fill(frame, "accent", "ARTWORK")
    frame.track:SetHeight(2)
    frame.track:SetPoint("TOPLEFT", 1, -HEAD_H); frame.track:SetPoint("TOPRIGHT", -1, -HEAD_H)
    frame.track:SetAlpha(0.45)
    frame.bar = UI.Fill(frame, "warn", "OVERLAY")
    frame.bar:SetHeight(2)
    frame.bar:SetPoint("TOPLEFT", frame.track, "TOPLEFT")

    -- hidden items (your class can never use them)
    frame.hidden = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    UI.Round(frame.hidden, 3, true)
    UI.Skin(frame.hidden, "panel", "borderDim")
    frame.hidden:SetHeight(36)
    frame.hidden:SetPoint("TOPLEFT", PAD, -HEAD_H - 12); frame.hidden:SetPoint("TOPRIGHT", -PAD, -HEAD_H - 12)
    frame.hidden.icon = UI.Icon(frame.hidden, "eye-off", 13, "textDim")
    frame.hidden.icon:SetPoint("LEFT", 12, 0)
    frame.hidden.show = UI.Button(frame.hidden, L.LCX_SHOW_BTN, 54, 24, function()
        frame.showHidden = not frame.showHidden
        refresh()
    end)
    frame.hidden.show:SetPoint("RIGHT", -6, 0)
    frame.hidden.text = UI.Text(frame.hidden, 11, "textDim")
    frame.hidden.text:SetPoint("LEFT", frame.hidden.icon, "RIGHT", 10, 0)
    frame.hidden.text:SetPoint("RIGHT", frame.hidden.show, "LEFT", -8, 0)
    frame.hidden.text:SetWordWrap(false)

    frame.scroll, frame.body = UI.ScrollArea(frame)
    -- the wheel anywhere over the popup scrolls its items
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        local fn = frame.scroll:GetScript("OnMouseWheel")
        if fn then fn(frame.scroll, delta) end
    end)
    frame.cards = {}

    -- answered items, folded
    frame.answeredRow = CreateFrame("Button", nil, frame, "BackdropTemplate")
    UI.Round(frame.answeredRow, 3, true)
    UI.Skin(frame.answeredRow, "panel", "borderDim")
    frame.answeredRow:SetHeight(36)
    frame.answeredRow.icon = UI.Icon(frame.answeredRow, "check", 12, "good")
    frame.answeredRow.icon:SetPoint("LEFT", 14, 0)
    frame.answeredRow.arrow = UI.Icon(frame.answeredRow, "chevron-right", 11, "textDim")
    frame.answeredRow.arrow:SetPoint("RIGHT", -14, 0)
    frame.answeredRow.text = UI.Text(frame.answeredRow, 11, "textDim")
    frame.answeredRow.text:SetPoint("LEFT", frame.answeredRow.icon, "RIGHT", 10, 0)
    frame.answeredRow.text:SetPoint("RIGHT", frame.answeredRow.arrow, "LEFT", -8, 0)
    frame.answeredRow.text:SetWordWrap(false)
    frame.answeredRow.hl = UI.Fill(frame.answeredRow, "hover", "HIGHLIGHT"); frame.answeredRow.hl:SetAllPoints()
    frame.answeredRow:SetScript("OnClick", function() frame.showAnswered = not frame.showAnswered; refresh() end)

    -- foot: pass all, what is left
    frame.footRule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.footRule)
    frame.footRule:SetPoint("BOTTOMLEFT", 0, FOOT_H); frame.footRule:SetPoint("BOTTOMRIGHT", 0, FOOT_H)
    frame.passAll = UI.Button(frame, L.LCP_PASS_ALL, 76, 28, function() ns.CouncilPopup.PassAll() end)
    frame.passAll:SetPoint("BOTTOMLEFT", PAD, 10)
    frame.passAll.tip = { L.LCP_PASS_ALL_TIP }
    frame.answered = UI.Text(frame, 11, "textDim")
    frame.answered:SetPoint("LEFT", frame.passAll, "RIGHT", 12, 0)

    ns.OnUpdate(frame, "Popup.lua:tick", function(self, elapsed)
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
        self.time:SetText(("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)))
        self.time:SetTextColor(Theme.Color(left < 20 and "bad" or "warn"))
        local w = self.track:GetWidth() or 0
        self.bar:SetWidth(math.max(1, w * math.min(1, left / math.max(1, s.timeout))))
    end)
end

-- can never use it (tokens and set pieces of other classes, armour, weapons)
local function unusable(item)
    return not Council.CanUse(item.s)
end

function refresh()
    local s = Council.session
    if not frame or not s then return end
    local g = ns.Guild.Find(s.ml)
    local mlName = Council.MLName(s)
    local spec = ns.Bis and ns.Bis.HasData() and ns.Bis.SpecOf(ns.Names.Me()) or nil
    frame.title:SetText(L.LCX_FROM:format(ns.ColorName(mlName, s.view and s.view ~= "ml" and "WARRIOR" or (g and g.class)))
        .. (s.test and ("  " .. Theme.HexColor("warn", L.LC_TEST_TAG)) or "")
        .. (spec and (Theme.HexColor("muted", " · ") .. Theme.HexColor("textDim", L.BIS_POP_SPEC:format(Theme.HexColor("accent", ns.Bis.SpecName(spec))))) or ""))
    local st = ns.Database.Settings()
    frame.sound.icon:SetTexture(Theme.Icon(st.lcSound == false and "volume-x" or "volume-2", 10))
    frame.sound.tip = st.lcSound == false and L.LCP_SOUND_OFF or L.LCP_SOUND_ON
    -- which items: hidden (never usable), answered (folded), open
    local hideUnusable = st.lcHideUnusable ~= false
    local open, answeredList, hidden = {}, {}, 0
    for i, item in ipairs(s.items) do
        local info = Items.Info(item.s)
        local answered = s.mine[i]
        local never = unusable(item)
        -- (hiding them passes them too: it needs no auto-pass)
        if not answered and not item.awarded and never and (st.lcAutoPass ~= false or hideUnusable) and not previewing then
            s.mine[i] = "autopass"
            answered = "autopass"
            ns.After(0.1, function() Council.Respond(i, "autopass", "") end)
        end
        if never and hideUnusable and answered == "autopass" then
            hidden = hidden + 1
            if frame.showHidden then answeredList[#answeredList + 1] = i end
        elseif answered or item.awarded then
            answeredList[#answeredList + 1] = i
        else
            open[#open + 1] = i
        end
    end
    local y = -HEAD_H - 12
    frame.hidden:SetShown(hidden > 0)
    if hidden > 0 then
        frame.hidden.text:SetText(Theme.HexColor("text", hidden == 1 and L.LCP_HIDDEN_ONE or L.LCP_HIDDEN_N:format(hidden)) .. " – " .. L.LCP_HIDDEN_WHY)
        frame.hidden.show:SetText(frame.showHidden and L.LCX_HIDE_BTN or L.LCX_SHOW_BTN)
        y = y - 36 - 10
    end
    -- the cards: open items, then the answered ones when unfolded
    local shown = {}
    for _, i in ipairs(open) do shown[#shown + 1] = i end
    if frame.showAnswered then for _, i in ipairs(answeredList) do shown[#shown + 1] = i end end
    -- (what is not shown any more goes first: no old card may lie under the new ones)
    local keep = {}
    for _, i in ipairs(shown) do keep[i] = true end
    for i, c in pairs(frame.cards) do if not keep[i] then c:Hide() end end
    local cy = 0
    frame:SetWidth(W)
    local width = W - 2 * PAD - 12
    for k, i in ipairs(shown) do
        local item = s.items[i]
        local c = frame.cards[i] or buildCard(frame.body, i)
        frame.cards[i] = c
        local info = Items.Info(item.s)
        c.icon:SetItem(item.s)
        Text.Apply(c.name, ns.CouncilPopup.Options(), "item", 12.5, true, "text")
        c.name:SetText(info and (qualityHex(info) .. info.name .. "|r") or L.LOADING)
        local kind, tier, tag = kindLine(item, info)
        c.kind:SetText(kind)
        markTier(c, tier, tag)
        -- right: your worn item and the difference, or the token chip
        local s0 = Council.session
        local ownSet = item.ty == "token" and s0 and type(s0.sets) == "table" and type(s0.sets.token) == "table"
        local tok = ns.Bis and ns.Bis.Token(item.s)
        -- (a quest drop: the slot of the reward on your list)
        if not tok and ns.Bis and ns.Bis.Rewards(item.s) and ns.Bis.HasData() then
            local piece = ns.Bis.Piece(item.s, ns.Bis.SpecOf(Names.Me()))
            local loc = piece and select(4, ns.Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, piece))
            if loc then tok = { loc = loc } end
        end
        if item.ty == "token" and not ownSet and not tok then
            -- (a token: nothing worn to show, the normal buttons)
            c.worn.s = nil
            c.worn:Hide()
        elseif item.ty == "token" and ownSet then
            c.worn.s = nil
            c.worn.icon:Hide()
            c.worn.text:ClearAllPoints(); c.worn.text:SetPoint("LEFT", 10, 0)
            c.worn.text:SetText(L.LCP_TOKEN_BUTTONS)
            c.worn:SetWidth(math.ceil(c.worn.text:GetStringWidth() or 80) + 20)
            c.worn:Show()
        else
            local ws, wl, hasSlot = worn(tok and { equipLoc = tok.loc } or info)
            c.worn.s = ws
            c.worn.icon:Show()
            c.worn.text:ClearAllPoints(); c.worn.text:SetPoint("LEFT", c.worn.icon, "RIGHT", 6, 0)
            if ws then
                local wi = Items.Info(ws)
                c.worn.icon:SetTexture(Items.Icon(ws))
                -- "You wear name" (no item level: room for the name; it is in the tooltip)
                -- (tokens: the icon only, the line names the set piece)
                c.worn.text:SetText(Theme.HexColor("muted", L.LCP_YOU_WEAR .. " ") .. (not tok and wi and wi.name or ""))
                c.worn.tipD = nil
            else
                c.worn.icon:Hide()
                c.worn.text:ClearAllPoints(); c.worn.text:SetPoint("LEFT", 10, 0)
                c.worn.text:SetText(hasSlot and L.LCP_NOTHING_EQUIPPED or "")
            end
            c.worn:SetWidth(math.min(260, math.ceil(c.worn.text:GetStringWidth() or 60) + (ws and 38 or 20)))
            c.worn:SetShown(hasSlot or false)
        end
        local answered = s.mine[i]
        local awarded = item.awarded ~= nil
        local by = -42
        local needResp = c.need and Council.ResponseInfo(c.need, s)
        local rolls = ns.CouncilPopup.RollAsked(s, i) and not awarded
        local withNote = item.ty ~= "token" or not ownSet or needResp ~= nil
        local noteText = c.note:GetText() or ""
        local noteOpen = withNote and not awarded and (c.showNote or needResp ~= nil or noteText ~= "")
        -- one row: the answers, the roll when asked, the pencil
        local tail = (withNote and 29 or 0) + (rolls and 55 or 0)
        layoutButtons(c, s, i, answered, by, width - 16 - tail)
        for _, b in ipairs(c.buttons) do b:SetShown(b:IsShown() and not awarded) end
        c.pencil:ClearAllPoints()
        c.pencil:SetPoint("TOPRIGHT", -8, by)
        c.pencil:SetShown(withNote and not awarded)
        c.pencil.icon:SetVertexColor(Theme.Color((noteOpen or noteText ~= "") and "accent" or "textDim"))
        c.roll:ClearAllPoints()
        c.roll:SetPoint("TOPRIGHT", -8 - (withNote and 29 or 0), by)
        c.roll:SetShown(rolls or false)
        local myRoll = s.myRolled and s.myRolled[i] and s.myRolls and s.myRolls[i]
        c.roll:SetText(myRoll and tostring(myRoll) or L.LC_ROLL)
        c.roll.tip = { myRoll and L.LCP_ROLLED_TIP or L.LCP_ROLL_TIP }
        by = by - 24 - 6
        -- a button that needs a note: say so, open the note
        c.needText:ClearAllPoints()
        c.needText:SetPoint("TOPLEFT", 8, by)
        c.needText:SetShown(needResp ~= nil and not awarded)
        if needResp and not awarded then
            c.needText:SetText(L.LCP_NEEDS_NOTE:format(needResp.t))
            by = by - 16
        end
        c.note:SetShown(noteOpen or false)
        c.note:ClearAllPoints()
        c.note:SetPoint("TOPLEFT", 8, by)
        c.note:SetWidth(width - 16)
        c.note:SetHeight(24)
        if needResp then c.note:SetBackdropBorderColor(Theme.Color("warn")) end
        if noteOpen then by = by - 24 - 6 end
        c.done:ClearAllPoints()
        c.done:SetPoint("TOPLEFT", 8, -44)
        c.done:SetShown(awarded)
        if awarded then
            c.done:SetText(UI.Glyph("check", "good", 12) .. " " .. L.LC_AWARDED_TO:format(Names.Display(item.awarded)))
            by = -44 - 18
        end
        local h = -by + 2
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 0, -cy); c:SetWidth(width)
        c:SetHeight(h)
        c:SetAlpha(awarded and 0.7 or 1)
        c:Show()
        cy = cy + h + 6
    end
    frame.body:SetWidth(width)
    frame.body:SetHeight(math.max(1, cy))
    -- (never higher than the screen: the items scroll)
    local screen = (UIParent:GetHeight() or 768) * (UIParent:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1)
    local bodyH = math.min(MAX_BODY, math.max(120, screen + y - FOOT_H - 80), math.max(1, cy - 6))
    frame.scroll:ClearAllPoints()
    frame.scroll:SetPoint("TOPLEFT", PAD, y)
    frame.scroll:SetPoint("TOPRIGHT", -PAD, y)
    frame.scroll:SetHeight(bodyH)
    if frame.scroll.UpdateBar then frame.scroll.UpdateBar() end
    y = y - bodyH - (#shown > 0 and 12 or 0)
    -- the answered ones in one line
    local nAnswered = 0
    local firstA
    for _, i in ipairs(answeredList) do nAnswered = nAnswered + 1; firstA = firstA or i end
    frame.answeredRow:SetShown(nAnswered > 0)
    if nAnswered > 0 then
        local item = s.items[firstA]
        local info = Items.Info(item.s)
        local r = s.mine[firstA] and Council.ResponseInfo(s.mine[firstA], s)
        local what = (info and info.name or "") .. (r and (" – " .. r.t) or "")
        frame.answeredRow.text:SetText(Theme.HexColor("text", L.LCP_ANSWERED_N:format(nAnswered)) .. "   " .. what
            .. (nAnswered > 1 and Theme.HexColor("muted", " …") or "") .. Theme.HexColor("muted", " " .. L.LCP_CHANGE_UNTIL))
        frame.answeredRow.arrow:SetTexture(Theme.Icon(frame.showAnswered and "chevron-down" or "chevron-right", 11))
        frame.answeredRow:ClearAllPoints()
        frame.answeredRow:SetPoint("TOPLEFT", PAD, y); frame.answeredRow:SetPoint("TOPRIGHT", -PAD, y)
        y = y - 36 - 12
    end
    frame.passAll:SetShown(#open > 0)
    frame.answered:ClearAllPoints()
    if #open > 0 then frame.answered:SetPoint("LEFT", frame.passAll, "RIGHT", 12, 0)
    else frame.answered:SetPoint("BOTTOMLEFT", PAD, 18) end
    frame.answered:SetText(#open > 0 and L.LCP_LEFT_N:format(#open) or Theme.HexColor("good", L.LCP_ALL_ANSWERED))
    local left = s.timeout - (GetTime() - s.receivedAt)
    Text.Apply(frame.time, ns.CouncilPopup.Options(), "time", 17, true, "warn")
    frame.time:SetText(("%d:%02d"):format(math.floor(math.max(0, left) / 60), math.floor(math.max(0, left) % 60)))
    frame:SetHeight(-y + FOOT_H)
    return #open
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

function Popup.Show(quiet)
    if not frame then create(); frame:Hide() end      -- (a new frame counts as shown)
    local was = frame:IsShown()
    frame:Show()
    refresh()
    if not was then Popup.Dock() end
    -- a sound when it opens (switch it off with the speaker in its head)
    if not was and not quiet and ns.Database.Settings().lcSound ~= false then
        if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959) end
    end
end

function Popup.Frame() return frame end

-- For council members the answer window belongs to the council window: docked right of
-- it, else left of it; with room on neither side the council window makes room (it moves,
-- on a small screen it gets narrower) and goes back afterwards. With the council window
-- folded up it docks to the loot bar. Dragged away it stays there (saved) until "Dock".
-- Raiders outside the council keep the place from the move-elements mode.
local GAP = 8
local function rect(f)
    local s = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
    if not l or not b or not w or not h then return nil end
    return l * s, b * s, (l + w) * s, (b + h) * s, s
end
local function hostFrame()
    local s = Council.session
    local cw = ns.CouncilWindow and ns.CouncilWindow.Frame()
    if cw and cw:IsShown() then return cw, true end
    local bar = ns.CouncilBar and ns.CouncilBar.Frame()
    if bar and bar:IsShown() and s and Council.AmCouncil(s) then return bar, false end
end
local function savedPos()
    local pos = ns.Database.Settings().lcPopupPos
    return type(pos) == "table" and tonumber(pos[1]) and tonumber(pos[2]) and pos or nil
end
-- the council window back to where (and as wide as) it was
function giveBack()
    local cw = ns.CouncilWindow and ns.CouncilWindow.Frame()
    local back = cw and cw.lgBack
    if not back then return end
    cw.lgBack = nil
    cw:SetWidth(back.w)
    cw:ClearAllPoints()
    cw:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", back.x, back.y)
end
local function makeRoom(cw, need)
    local l, _, r, t, s = rect(cw)
    if not cw.lgBack then cw.lgBack = { w = cw:GetWidth(), x = l / s, y = t / s } end
    local free = (UIParent:GetWidth() or 1920) - need - 2 * GAP
    local w = math.min(r - l, math.max(ns.CouncilWindow.MinWidth() * s, free))
    if w < r - l then cw:SetWidth(w / s) end
    cw:ClearAllPoints()
    cw:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.max(0, free - w) / s, t / s)
end
function Popup.GiveBack() giveBack() end
function Popup.Dock()
    if not frame or previewing or not frame:IsShown() then return end
    local host, isWindow = hostFrame()
    if not host then
        frame.ShowPin(false)
        if frame.side then
            frame.side = nil
            if ns.Movers and ns.Movers.Rehome then pcall(ns.Movers.Rehome, "lcPopup", frame) end
        end
        return
    end
    local s = (frame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local pos = savedPos()
    frame.ShowPin(pos ~= nil)
    if pos then
        giveBack()
        frame.side = "free"
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1] / s, pos[2] / s)
        return
    end
    local l, _, r = rect(host)
    if not l then return end
    local need = (frame:GetWidth() or 440) * s
    local W = UIParent:GetWidth() or 1920
    local side
    if W - r >= need + GAP then side = "right"
    elseif l >= need + GAP then side = "left"
    elseif isWindow then makeRoom(host, need); side = "right"
    else side = (W - r >= l) and "right" or "left" end
    frame.side = side
    frame:ClearAllPoints()
    if side == "right" then frame:SetPoint("TOPLEFT", host, "TOPRIGHT", GAP, 0)
    else frame:SetPoint("TOPRIGHT", host, "TOPLEFT", -GAP, 0) end
end
-- after a drag of the answer window
function Popup.Dragged()
    if not hostFrame() then return end
    local l, _, _, t = rect(frame)
    if not l then return end
    ns.Database.Settings().lcPopupPos = { math.floor(l + 0.5), math.floor(t + 0.5) }
    Popup.Dock()
end
function Popup.DockAgain()
    ns.Database.Settings().lcPopupPos = nil
    Popup.Dock()
end
-- the council window was dragged or resized: that is its place now; look for a side again
function Popup.HostMoved()
    local cw = ns.CouncilWindow and ns.CouncilWindow.Frame()
    if cw then cw.lgBack = nil end
    Popup.Dock()
end

-- the real popup as a preview (settings): its own instance, drawn with a sample session
function Popup.Preview(parent)
    local saved = frame
    frame, previewing = nil, true
    local ok, err = pcall(create)
    local pv = frame
    frame, previewing = saved, false
    if not ok then error(err) end
    ns.OnUpdate(pv, "Popup.lua:tick", nil)
    pv:SetParent(parent)
    pv:ClearAllPoints()
    pv:SetPoint("TOP", parent, "TOP", 0, 0)
    pv:EnableMouse(false)
    pv:Show()
    return pv
end
function Popup.PaintPreview(pv, s)
    local savedF, savedS = frame, Council.session
    frame, Council.session, previewing = pv, s, true
    local ok, err = pcall(refresh)
    frame, Council.session, previewing = savedF, savedS, false
    pv.time:SetText("1:49")
    if not ok then error(err) end
end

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
-- answers of the whole raid come in at the same moment: drawn once per 0.1 s at most
local redrawDue
local function redraw()
    if frame and frame:IsShown() then
        local open = refresh()
        if open == 0 then ns.After(4, function()
            local s = Council.session
            local still = 0
            if s then for i, item in ipairs(s.items) do if not s.mine[i] and not item.awarded then still = still + 1 end end end
            if still == 0 and frame then frame:Hide() end
        end) end
    end
end
ns.On("LG_COUNCIL", function()
    if redrawDue then return end
    redrawDue = true
    ns.After(0.1, function() redrawDue = nil; redraw() end)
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
