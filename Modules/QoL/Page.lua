-- Page "Quality of life" (raid tools), one tab each: Righteous Fury warning, debuffs on the
-- target, lava jump bar, healer mana, time to kill, auto need and the item manager – each with "Preview" (sample content on
-- screen for 20 s) and "Place" (unlock mode, where they show samples as well).
local _, ns = ...
local UI, Theme, L, Items = ns.UI, ns.Theme, ns.L, ns.Items
local Q = ns.QoLKit
local RF, DB, Lava, Need, Mana, IM = ns.RF, ns.QoLDebuffs, ns.QoLLava, ns.QoLNeed, ns.QoLMana, ns.QoLItems
local TTK = ns.QoLTTK
local TX = ns.Texts

-- A list as a grid of tiles (icon, name, a short line below) inside a form –
-- several per line instead of one long line each.
--   click: on / off (entries with get/set; off: grey, faded)
--   drag: order (lists with onMove; a line shows where it lands)
--   the small cross (on hover): remove (entries with remove)
--   the tooltip: name, the short line, the right column (e.g. ids) and the entry's tip
-- fill() returns { { icon, title, sub, right, get, set, remove, removeTip, tip }, ... }
local TILE_W, TILE_H, GAP = 112, 70, 6
local function listFrame(form, fill, onMove)
    local f = CreateFrame("Frame")
    f.rows = {}
    f.onMove = onMove
    f.cols = 1
    -- tiles share the width of the line (at least TILE_W, more with bigger text)
    f.tileW, f.tileH = TILE_W, TILE_H
    -- drag & drop: a line shows where the tile lands
    f.drop = UI.Fill(f, "accent", "OVERLAY")
    f.drop:SetWidth(2)
    f.drop:Hide()
    local function slotAt()
        local left, top = f:GetLeft(), f:GetTop()
        if not left or not GetCursorPosition then return nil end
        local x, y = GetCursorPosition()
        local sc = f:GetEffectiveScale()
        x, y = x / sc - left, top - y / sc
        local col = math.max(0, math.min(f.cols, math.floor(x / (f.tileW + GAP) + 0.5)))
        local line = math.max(0, math.floor(y / (f.tileH + GAP)))
        local n = 0
        for _, r in ipairs(f.rows) do if r:IsShown() then n = n + 1 end end
        return math.max(1, math.min(n + 1, line * f.cols + col + 1)), col, line
    end
    local function track()
        local slot, col, line = slotAt()
        if not slot then return end
        f.dropAt = slot
        f.drop:ClearAllPoints()
        f.drop:SetPoint("TOPLEFT", col * (f.tileW + GAP) - 4, -line * (f.tileH + GAP))
        f.drop:SetHeight(f.tileH)
        f.drop:Show()
    end
    function f.Drop(from, slot)
        if not (f.onMove and from and slot) then return end
        local to = slot > from and slot - 1 or slot
        if to ~= from then f.onMove(from, to); f.Rebuild() end
    end
    f.Track = track
    -- items picked up in the bags (or on the character) can be dropped on the list:
    -- take(id, link, slot) -> true when taken. The list and its tiles accept them.
    function f.AcceptItems(take)
        f.TakeCursor = function(slot)
            local id, link = Q.CursorItem()
            if not id then return false end
            if take(id, link, slot) then
                if ClearCursor then ClearCursor() end
                f.Rebuild()
                return true
            end
            return false
        end
        f:EnableMouse(true)
        f:SetScript("OnReceiveDrag", function() f.TakeCursor(nil) end)
        f:SetScript("OnMouseUp", function() f.TakeCursor(nil) end)
    end
    f.empty = UI.Text(f, 11, "muted")
    f.empty:SetPoint("TOPLEFT", 16, -6)

    local function paint(r)
        local d = r.data
        if not d then return end
        local on = not d.get or d.get() and true or false
        local switch = d.get ~= nil
        local active = switch and on
        r.icon:SetDesaturated(not on)
        r.icon:SetAlpha(on and 1 or 0.4)
        if d.glyph then r.icon:SetVertexColor(Theme.Color(on and (d.glyphColor or "text") or "muted")) end
        r.text:SetTextColor(Theme.Color(on and "text" or "muted"))
        r.sub:SetAlpha(on and 1 or 0.6)
        -- switched on: accent frame, a light accent fill, a tick in the corner;
        -- off: dark and grey
        local ar, ag, ab = Theme.Color("accent")
        if active then
            r:SetBackdropColor(ar, ag, ab, r.hot and 0.22 or 0.14)
            r:SetBackdropBorderColor(ar, ag, ab, 0.9)
        else
            r:SetBackdropColor(1, 1, 1, r.hot and 0.07 or 0.03)
            r:SetBackdropBorderColor(1, 1, 1, r.hot and 0.25 or 0.08)
        end
        r.check:SetShown(active)
        r.remove:SetShown(d.remove ~= nil and r.hot == true)
    end

    local function newTile()
        local r = CreateFrame("Button", nil, f, "BackdropTemplate")
        r:SetSize(TILE_W, TILE_H)
        UI.Round(r)
        r.check = UI.Icon(r, "check", 12, "accent", "OVERLAY")
        r.check:SetPoint("TOPLEFT", 6, -6)
        r.mark = r.check   -- (older name)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(30, 30)
        r.icon:SetPoint("TOP", 0, -7)
        ns.Theme.Crop(r.icon)
        r.text = UI.Text(r, 11, "text", "CENTER")
        r.text:SetPoint("TOP", r.icon, "BOTTOM", 0, -4)
        r.text:SetWidth(TILE_W - 8)
        r.text:SetWordWrap(true)
        r.sub = UI.Text(r, 9, "muted", "CENTER")
        r.sub:SetPoint("TOP", r.text, "BOTTOM", 0, -2)
        r.sub:SetWidth(TILE_W - 8)
        r.sub:SetWordWrap(false)
        r.remove = UI.IconButton(r, "x", 16, function() if r.data and r.data.remove then r.data.remove(); f.Rebuild() end end, true)
        r.remove:SetPoint("TOPRIGHT", -2, -2)
        r.remove:SetFrameLevel(r:GetFrameLevel() + 3)
        r.remove:HookScript("OnEnter", function() r.hot = true; paint(r) end)
        r.remove:HookScript("OnLeave", function() r.hot = r:IsMouseOver(); paint(r) end)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        -- an item from the bags dropped on a tile: lands at its place
        r:SetScript("OnReceiveDrag", function(self) if f.TakeCursor then f.TakeCursor(self.index) end end)
        r:SetScript("OnClick", function(self, button)
            local d = self.data
            if f.TakeCursor and f.TakeCursor(self.index) then return end
            -- right-click: edit the entry (entries with edit = fn(tile))
            if button == "RightButton" then
                if d and d.edit then GameTooltip:Hide(); d.edit(self) end
                return
            end
            -- a click action of its own (entries with click = fn)
            if d and d.click then
                d.click()
                f.Rebuild()
                if UI.Sound then UI.Sound("toggle") end
                return
            end
            if d and d.get and d.set then
                d.set(not d.get())
                paint(self)
                if UI.Sound then UI.Sound("toggle") end
            end
        end)
        r:SetScript("OnEnter", function(self)
            self.hot = true
            paint(self)
            local d = self.data
            if not d then return end
            -- items: the game's own tooltip, the hints under it
            if d.link and GameTooltip.SetHyperlink then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, d.link)
                if d.hint then GameTooltip:AddLine(d.hint, 0.6, 0.6, 0.6, true) end
                GameTooltip:Show()
                return
            end
            local lines = {}
            if d.sub and d.sub ~= "" then lines[#lines + 1] = d.sub end
            if d.right and d.right ~= "" then lines[#lines + 1] = Theme.HexColor("muted", d.right) end
            if d.tip then for _, l in ipairs(d.tip() or {}) do lines[#lines + 1] = l end end
            local how = {}
            if d.get then how[#how + 1] = L.QOL_TILE_CLICK end
            if d.edit then how[#how + 1] = L.QOL_TILE_EDIT end
            if f.onMove then how[#how + 1] = L.QOL_TILE_DRAG end
            if #how > 0 then lines[#lines + 1] = Theme.HexColor("muted", table.concat(how, " · ")) end
            UI.Tooltip(self, d.title or "", lines)
        end)
        r:SetScript("OnLeave", function(self)
            self.hot = self.remove:IsMouseOver()
            paint(self)
            GameTooltip:Hide()
        end)
        if f.dragTo then
            -- drag into another list (f.dragTo): an icon follows the cursor, the
            -- other list shows where it lands
            local to = f.dragTo
            r:RegisterForDrag("LeftButton")
            r:SetScript("OnDragStart", function(self)
                GameTooltip:Hide()
                local g = Q.DragGhost()
                g.icon:SetTexture(self.data and self.data.icon or 134400)
                g:Show()
                self:SetAlpha(0.5)
                ns.OnUpdate(g, "Page.lua: tile drag out", function()
                    local x, y = GetCursorPosition()
                    local sc = UIParent:GetEffectiveScale()
                    g:ClearAllPoints()
                    g:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / sc, y / sc)
                    if to:IsMouseOver() then to.Track() else to.drop:Hide(); to.dropAt = nil end
                end)
            end)
            r:SetScript("OnDragStop", function(self)
                self:SetAlpha(1)
                local g = Q.DragGhost()
                ns.OnUpdate(g, "Page.lua: tile drag out", nil)
                g:Hide()
                to.drop:Hide()
                local slot = to:IsMouseOver() and (to.dropAt or 1e9) or nil
                to.dropAt = nil
                if slot and self.data and to.onDropIn then to.onDropIn(self.data, slot) end
            end)
        elseif f.onMove then
            r:RegisterForDrag("LeftButton")
            r:SetScript("OnDragStart", function(self)
                GameTooltip:Hide()
                f.dragFrom, f.dropAt = self.index, nil
                self:SetAlpha(0.5)
                ns.OnUpdate(f, "Page.lua: tile drag", track)
            end)
            r:SetScript("OnDragStop", function(self)
                self:SetAlpha(1)
                ns.OnUpdate(f, "Page.lua: tile drag", nil)
                f.drop:Hide()
                local from, slot = f.dragFrom, f.dropAt
                f.dragFrom, f.dropAt = nil, nil
                f.Drop(from, slot)
            end)
        end
        return r
    end

    -- tiles in lines as wide as the form allows
    local function place()
        local w = f:GetWidth() or 0
        local grow = UI.FontGrow and UI.FontGrow() or 1
        local minW = math.floor(TILE_W * grow + 0.5)
        local cols = math.max(1, math.floor((w + GAP) / (minW + GAP)))
        f.cols = cols
        f.tileW = math.max(minW, math.floor((w - (cols - 1) * GAP) / cols))
        f.tileH = math.floor(TILE_H * grow + 0.5)
        local tw, th = f.tileW, f.tileH
        local n = 0
        for i, r in ipairs(f.rows) do
            if r:IsShown() then
                n = n + 1
                local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
                r:SetSize(tw, th)
                r.text:SetWidth(tw - 10)
                r.sub:SetWidth(tw - 10)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", col * (tw + GAP), -line * (th + GAP) - 4)
            end
        end
        local lines = math.max(1, math.ceil(n / cols))
        local h = n == 0 and 30 or lines * (th + GAP) + 8
        if math.abs((f:GetHeight() or 0) - h) > 0.5 then
            f:SetHeight(h)
            if form.built then form:Layout() end
        end
    end
    -- another font size: tiles grow with their text
    Theme.OnApply(function() f.lastW = nil; place() end)
    f:SetScript("OnSizeChanged", function(_, w)
        if f.lastW and math.abs(f.lastW - w) < 1 then return end
        f.lastW = w
        place()
    end)

    function f.Rebuild()
        local data = fill()
        for i, d in ipairs(data) do
            local r = f.rows[i] or newTile()
            f.rows[i] = r
            r.data = d
            r.index = i
            -- a game texture (icon) or one of the addon's own line icons (glyph, in the accent colour)
            -- (line icons smaller than game icons: same weight on the tile)
            if d.glyph then
                r.icon:SetTexture(Theme.Icon(d.glyph, 20))
                r.icon:SetTexCoord(0, 1, 0, 1)
                r.icon:SetSize(20, 20)
                r.icon:SetPoint("TOP", 0, -11)
            else
                r.icon:SetTexture(d.icon or 134400)
                ns.Theme.Crop(r.icon)
                r.icon:SetVertexColor(1, 1, 1)
                r.icon:SetSize(30, 30)
                r.icon:SetPoint("TOP", 0, -7)
            end
            -- a long title takes a second line when there is no short line under it
            if r.text.SetMaxLines then r.text:SetMaxLines((d.sub and d.sub ~= "") and 1 or 2) end
            r.text:SetText(d.title or "")
            r.sub:SetText(d.sub or "")
            r:Show()
            paint(r)
        end
        for i = #data + 1, #f.rows do f.rows[i]:Hide(); f.rows[i].data = nil end
        f.empty:SetText(#data == 0 and (f.emptyText or "") or "")
        place()
    end
    return f
end
-- (shared: the reminders page lists its entries the same way)
Q.ListFrame = listFrame


---------------------------------------------------------------------------
-- Live previews at the top of the tabs: the element as it looks with the
-- current settings, animated with sample content
---------------------------------------------------------------------------
local textMore
-- (UI.LivePreview / UI.StickyPreview, shared with other pages)
local function livePreview(form, paint, o) return UI.LivePreview(paint, o) end
local function sticky(form, live, key)
    UI.StickyPreview(form, live)
    -- the element's own buttons sit in the preview's corner (no line of their own)
    if key then
        UI.PreviewActions(live, {
            { L.QOL_PREVIEW, function() Q.TogglePreview(key) end, width = 110, icon = "eye", tip = L.QOL_PREVIEW_TIP },
            { L.QOL_PLACE, function() ns.Window.ToggleMovers() end, width = 130, icon = "move", tip = L.QOL_PLACE_TIP },
        })
    end
end

local function font(fs, size) Theme.SetFont(fs, Theme.Font(true), size, "OUTLINE") end

-- "⋮" of a text: where it sits, its size and a fine offset
textMore = Q.TextOptions

-- the warning text
local function paintRF(stage)
    local s = RF.Settings()
    if not stage.text then stage.text = stage:CreateFontString(nil, "OVERLAY"); stage.text:SetPoint("CENTER") end
    local c = s.color or { 1, 0.6, 0.1 }
    font(stage.text, s.size or 22)
    stage.text:SetTextColor(c[1] or 1, c[2] or 0.6, c[3] or 0.1)
    stage.text:SetText(L.QOL_RF_LINE:format(UnitName and UnitName("player") or "Paladin"))
    return math.max(100, (stage.text:GetStringWidth() or 200) + 10), (s.size or 22) + 6
end

-- the texts: the picked one first, then the next ones that are on
local function paintTexts(stage, sel)
    local s = TX.Settings()
    stage.rows = stage.rows or {}
    local list = { sel }
    for _, d in ipairs(TX.DEFS) do
        if #list < 3 and d.key ~= sel and TX.Get(d.key).on then list[#list + 1] = d.key end
    end
    local size = s.size or 24
    local isz = math.floor(size * 1.15 + 0.5)
    local step = isz + 10
    local maxW = 0
    for i, key in ipairs(list) do
        local r = stage.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, stage)
            r.icon = r:CreateTexture(nil, "ARTWORK"); Theme.Crop(r.icon)
            r.text = r:CreateFontString(nil, "OVERLAY")
            stage.rows[i] = r
        end
        Q.Font(r.text, s, "", size)
        r.text:SetTextColor(TX.Color(key))
        r.text:SetText(TX.Fill(TX.Template(key), TX.SampleVarsFull(key)))
        local iconOn = s.icons ~= false
        r.icon:SetShown(iconOn)
        r.icon:SetTexture(TX.BY_KEY[key].icon)
        r.icon:SetSize(isz, isz)
        r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT")
        r.text:ClearAllPoints()
        if iconOn then r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0) else r.text:SetPoint("LEFT") end
        local w = (r.text:GetStringWidth() or 100) + (iconOn and isz + 8 or 0)
        r:SetSize(w, isz)
        r:SetAlpha(i == 1 and 1 or 0.55)
        r:ClearAllPoints()
        r:SetPoint("TOP", stage, "TOP", 0, -(i - 1) * step)
        r:Show()
        maxW = math.max(maxW, w)
    end
    for i = #list + 1, #stage.rows do stage.rows[i]:Hide() end
    return math.max(120, maxW + 10), #list * step
end

-- the debuff icons: some on (one running out), some missing
local function paintDebuffs(stage, now)
    local s = DB.Settings()
    stage.cells = stage.cells or {}
    local per = math.max(1, s.perLine)
    local lineH = s.size
    local shown, idx = 0, 0
    for _, g in ipairs(DB.List()) do
        if DB.IsOn(g) then
            idx = idx + 1
            -- the samples restart every 30 s
            local st = DB.SampleState(idx)
            local left = st and st.exp and (st.exp - GetTime())
            if left then left = (left - now) % (st.dur or 30) end
            if st or s.showMissing then
                shown = shown + 1
                local c = stage.cells[shown]
                if not c then
                    c = CreateFrame("Frame", nil, stage)
                    c.border = c:CreateTexture(nil, "BACKGROUND")
                    c.border:SetAllPoints()
                    c.border:SetColorTexture(0, 0, 0, 1)
                    c.tex = c:CreateTexture(nil, "ARTWORK")
                    c.tex:SetPoint("TOPLEFT", 1, -1)
                    c.tex:SetPoint("BOTTOMRIGHT", -1, 1)
                    ns.Theme.Crop(c.tex)
                    c.glow = CreateFrame("Frame", nil, c)
                    c.glow:SetAllPoints()
                    c.glow:SetFrameLevel(c:GetFrameLevel() + 3)
                    c.time = c:CreateFontString(nil, "OVERLAY")
                    c.time:SetPoint("CENTER")
                    c.count = c:CreateFontString(nil, "OVERLAY")
                    stage.cells[shown] = c
                end
                local col, row = (shown - 1) % per, math.floor((shown - 1) / per)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", stage, "TOPLEFT", col * (s.size + s.gap), -row * (lineH + s.gap))
                c:SetSize(s.size, s.size)
                c.tex:SetTexture(DB.IconOf(g))
                c.tex:SetDesaturated(st == nil)
                c:SetAlpha(st and 1 or s.missingAlpha)
                DB.PlaceTexts(c.time, c.count, c)
                local low = left and s.warn > 0 and left <= s.warn
                if st and s.showTime and left then
                    c.time:SetText(left >= 60 and ("%dm"):format(math.floor(left / 60 + 0.5))
                        or left >= 10 and ("%d"):format(math.floor(left + 0.5)) or ("%.1f"):format(left))
                    if low then c.time:SetTextColor(1, 0.3, 0.2) else c.time:SetTextColor(1, 1, 1) end
                else
                    c.time:SetText("")
                end
                c.count:SetText(st and st.count and st.count > 1 and st.count or "")
                local spec = DB.GlowSpec()
                DB.ShowGlow(c.glow, (low and spec.style ~= "none") and spec or nil)
                c:Show()
            end
        end
    end
    for i = shown + 1, #stage.cells do stage.cells[i]:Hide() end
    local n = math.max(1, shown)
    local cols = math.min(per, n)
    local rows = math.ceil(n / per)
    return cols * s.size + (cols - 1) * s.gap, rows * lineH + (rows - 1) * s.gap
end

-- the lava bar: runs through again and again, "JUMP!" at the mark
local function paintLava(stage, now)
    local s = Lava.Settings()
    if not stage.bar then
        stage.bg = stage:CreateTexture(nil, "BACKGROUND")
        stage.bar = CreateFrame("StatusBar", nil, stage)
        stage.bar:SetStatusBarTexture(Theme.BarTexture())
        stage.mark = stage.bar:CreateTexture(nil, "OVERLAY", nil, 7)
        stage.text = stage.bar:CreateFontString(nil, "OVERLAY")
        stage.time = stage.bar:CreateFontString(nil, "OVERLAY")
        stage.jump = stage:CreateFontString(nil, "OVERLAY")
        stage.arrow = UI.Icon(stage, "circle-arrow-up", 26, "good", "OVERLAY")
        stage.arrow:SetPoint("RIGHT", stage.jump, "LEFT", -6, 0)
    end
    local interval = math.max(0.5, s.interval)
    local jumpH = s.jumpAnim and (s.jumpSize or 26) + 14 or 0
    stage.bg:ClearAllPoints()
    stage.bg:SetPoint("BOTTOMLEFT")
    stage.bg:SetSize(s.width, s.height)
    stage.bg:SetColorTexture(0, 0, 0, 0.6)
    stage.bar:ClearAllPoints()
    stage.bar:SetPoint("BOTTOMLEFT", 1, 1)
    stage.bar:SetSize(s.width - 2, s.height - 2)
    stage.bar:SetStatusBarColor(s.color[1], s.color[2], s.color[3], 1)
    stage.bar:SetMinMaxValues(0, interval)
    local left = interval - (now % interval)
    stage.bar:SetValue(left)
    local mc = s.markColor
    stage.mark:SetColorTexture(mc[1], mc[2], mc[3], 1)
    stage.mark:SetSize(3, s.height - 2)
    stage.mark:ClearAllPoints()
    stage.mark:SetPoint("LEFT", stage.bar, "LEFT", (s.width - 2) * math.min(1, s.mark / interval) - 1, 0)
    Lava.PlaceTexts(stage.text, stage.time, stage.bar)
    stage.text:SetText(L.QOL_LAVA_TEXT)
    stage.text:SetShown(s.label)
    stage.time:SetText(("%.1f"):format(left))
    stage.time:SetShown(s.showTime)
    local jumping = s.jumpAnim and left <= s.mark
    local jc = s.jumpColor or { 0.3, 1, 0.3 }
    font(stage.jump, s.jumpSize or 26)
    stage.jump:SetTextColor(jc[1], jc[2], jc[3])
    stage.jump:SetText(L.QOL_LAVA_JUMP_TEXT)
    stage.arrow:SetSize(s.jumpSize or 26, s.jumpSize or 26)
    stage.arrow:SetVertexColor(jc[1], jc[2], jc[3])
    local bounce = jumping and math.abs(math.sin(now * math.pi / 0.32)) * 8 or 0
    stage.jump:ClearAllPoints()
    stage.jump:SetPoint("BOTTOM", stage, "BOTTOMLEFT", s.width / 2 + 10, s.height + 6 + bounce)
    stage.jump:SetShown(jumping or false)
    stage.arrow:SetShown(jumping or false)
    return s.width, s.height + jumpH
end

-- healer lines with sample healers
local function paintMana(stage)
    local s = Mana.Settings()
    stage.rows = stage.rows or {}
    for i, sample in ipairs(Mana.SAMPLES) do
        local r = stage.rows[i]
        if not r then r = Mana.NewRow(stage); stage.rows[i] = r end
        Mana.PaintSample(r, sample)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -(i - 1) * (s.rowH + s.gap))
        r:SetWidth(s.width)
        r:Show()
    end
    return s.width, Mana.Height(#Mana.SAMPLES)
end

-- time to kill: a sample fight that counts down from the test length again and
-- again, with the alerts (colour, text, pulse) and the phase timer line
local function rgbOf(c) c = type(c) == "table" and c or {}; return c[1] or 1, c[2] or 1, c[3] or 1 end
local function mss(v) v = math.floor(v + 0.5); return ("%d:%02d"):format(math.floor(v / 60), v % 60) end
local function paintTTK(stage, now)
    local s = TTK.Settings()
    if not stage.num then
        stage.bg = stage:CreateTexture(nil, "BACKGROUND")
        stage.box = CreateFrame("Frame", nil, stage)
        stage.num = stage.box:CreateFontString(nil, "OVERLAY")
        stage.num:SetPoint("CENTER")
        stage.glow = stage.box:CreateFontString(nil, "OVERLAY")
        stage.glow:SetDrawLayer("OVERLAY", 2)
        stage.glow:SetPoint("CENTER")
        stage.label = stage.box:CreateFontString(nil, "OVERLAY")
        stage.label:SetPoint("BOTTOM", stage.box, "TOP", 0, 2)
        stage.mark = stage.box:CreateFontString(nil, "OVERLAY")
        stage.mark:SetPoint("TOPRIGHT", stage.box, "BOTTOM", -3, -2)
        stage.markTime = stage.box:CreateFontString(nil, "OVERLAY")
        stage.markTime:SetPoint("TOPLEFT", stage.box, "BOTTOM", 3, -2)
        stage.measure = stage.box:CreateFontString(nil, "OVERLAY")
        stage.measure:Hide()
    end
    local length = math.max(5, s.testSeconds)
    local v = length - (now % length)
    local st = TTK.SampleState(v, length)
    TTK.StyleText(stage.measure)
    stage.measure:SetText(s.format == "sec" and "888" or "88:88")
    local w = (stage.measure:GetStringWidth() or s.size * 3) + s.size * 0.6
    local h = (stage.measure:GetStringHeight() or s.size) + s.size * 0.35
    local labelH, markH = TTK.LabelSize() + 4, TTK.MarkSize() + 4
    stage.box:ClearAllPoints()
    stage.box:SetPoint("TOP", stage, "TOP", 0, -labelH)
    stage.box:SetSize(w, h)
    stage.bg:ClearAllPoints()
    stage.bg:SetAllPoints(stage.box)
    stage.bg:SetColorTexture(0, 0, 0, s.bgAlpha)
    stage.bg:SetShown(s.background)
    TTK.StyleText(stage.num, nil, st.r, st.g, st.b)
    stage.num:SetText(st.text)
    -- the pulse: a lighter copy fades in and out
    if st.pulse then
        TTK.StyleText(stage.glow, nil, TTK.GlowColor(st.r, st.g, st.b))
        stage.glow:SetShadowOffset(0, 0)
        stage.glow:SetText(st.text)
        stage.glow:SetAlpha(0.85 * (0.5 - 0.5 * math.cos(now * math.pi / 0.8)))
        stage.glow:Show()
    else
        stage.glow:Hide()
    end
    if st.label then
        TTK.StyleText(stage.label, TTK.LabelSize(), st.lr, st.lg, st.lb)
        stage.label:SetText(st.label)
        stage.label:Show()
    else
        stage.label:Hide()
    end
    if st.mark then
        TTK.StyleText(stage.mark, TTK.MarkSize(), st.mr, st.mg, st.mb)
        stage.mark:SetText(st.mark)
        TTK.StyleText(stage.markTime, TTK.MarkSize(), 0.9, 0.9, 0.9)
        stage.markTime:SetText(st.markTime)
        stage.mark:Show(); stage.markTime:Show()
    else
        stage.mark:Hide(); stage.markTime:Hide()
    end
    -- as wide as the widest of number, alert text and phase timer line
    local lw = st.label and (stage.label:GetStringWidth() or 0) or 0
    local mw = st.mark and 2 * math.max(stage.mark:GetStringWidth() or 0, stage.markTime:GetStringWidth() or 0) + 6 or 0
    return math.max(w, lw, mw, 120), labelH + h + markH
end

UI.AddPage("qol", L.PAGE_QOL, 55, function(content, page)
    page.head = L.HEAD_QOL
    -- left: every helper with its switch; right: name, what it does, then its settings
    local railHolder = CreateFrame("Frame", nil, content)
    railHolder:SetPoint("TOPLEFT", 0, 0)
    railHolder:SetPoint("BOTTOMLEFT", 0, 0)
    railHolder:SetWidth(UI.SIDE_TABS_W)
    local head = CreateFrame("Frame", nil, content)
    head:SetPoint("TOPLEFT", railHolder, "TOPRIGHT", 20, -6)
    head:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -6)
    head:SetHeight(64)
    head.title = UI.Text(head, 20, "text", "LEFT", nil, true)
    head.title:SetPoint("TOPLEFT", 0, 0)
    head.desc = UI.Text(head, 12, "textDim", "LEFT")
    head.desc:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -5)
    head.desc:SetPoint("RIGHT", head, "RIGHT", 0, 0)
    head.desc:SetWordWrap(true)
    if head.desc.SetMaxLines then head.desc:SetMaxLines(2) end
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", head, "BOTTOMLEFT", -4, -4)
    holder:SetPoint("BOTTOMRIGHT")
    local tabs, lists = {}, {}
    local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end
    local secs = function(v) return ("%d s"):format(math.floor(v + 0.5)) end
    local secs1 = function(v) return ("%.1f s"):format(v) end
    local pct100 = function(v) return ("%d %%"):format(v) end
    -- (two functions each: a call returning both would be cut to one in the middle of an argument list)
    local function def(settings, key) return function() return Q.DefaultOf(settings(), key) end end
    local function get(settings, key) return UI.WithDefault(function() return settings()[key] end, def(settings, key)) end
    local function set(settings, key, after) return function(v)
        settings()[key] = v
        if after then after() end
        if key == "enabled" and page.rail then page.rail.Refresh() end   -- the switch in the list follows
    end end
    local function cget(settings, key) return UI.WithDefault(function() local c = settings()[key]; return c[1], c[2], c[3], nil, c.m end, def(settings, key)) end
    local function cset(settings, key, after) return function(r, g, b, _, m) settings()[key] = UI.ColorTable(r, g, b, nil, m); if after then after() end end end

    -- Righteous Fury
    tabs.rf = UI.SettingsPane(holder, function(form)
        local rfUpdate = function() RF.Update() end
        local live = livePreview(form, paintRF)
        sticky(form, live, "rf")
        local basics = form:Section(L.QOL_RF)
        basics:Toggle(L.QOL_ON, get(RF.Settings, "enabled"), set(RF.Settings, "enabled", rfUpdate), { tip = L.QOL_RF_NOTE })
        basics:Segment(L.QOL_RF_WHO, { { value = "tanks", text = L.QOL_RF_TANKS }, { value = "all", text = L.QOL_RF_ALL },
            { value = "names", text = L.QOL_RF_NAMES } }, get(RF.Settings, "who"), set(RF.Settings, "who", rfUpdate))
        basics:Edit(L.QOL_RF_NAMES_EDIT, get(RF.Settings, "names"), set(RF.Settings, "names", rfUpdate), { placeholder = L.QOL_RF_NAMES_PH, tip = L.QOL_RF_NAMES_TIP })
        basics:Toggle(L.QOL_ONLY_COMBAT, get(RF.Settings, "onlyCombat"), set(RF.Settings, "onlyCombat", rfUpdate))
        basics:Slider(L.QOL_RF_DELAY, 0, 10, 1, get(RF.Settings, "delay"), set(RF.Settings, "delay", rfUpdate), { fmt = secs, tip = L.QOL_RF_DELAY_TIP })
        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_TEXT_SIZE, 12, 40, 1, get(RF.Settings, "size"), set(RF.Settings, "size", rfUpdate),
            { more = textMore(RF.Settings, "", nil, rfUpdate, true, { noColor = true }), moreTitle = L.QOL_TEXT_SIZE,
              swatch = { cget(RF.Settings, "color"), cset(RF.Settings, "color", rfUpdate) } })
        look:Dropdown(L.QOL_SOUND, Q.SoundItems, get(RF.Settings, "sound"), set(RF.Settings, "sound"))
        look:Toggle(L.QOL_RF_SPEAK_OPT, get(RF.Settings, "speak"), set(RF.Settings, "speak"), { tip = L.QOL_RF_SPEAK_TIP })
    end)

    -- Texts: the general look, which texts, then one text at a time
    tabs.texts = UI.SettingsPane(holder, function(form)
        local txUp = function() TX.ShowSamples() end
        local sel = TX.DEFS[1].key
        local live = livePreview(form, function(stage) return paintTexts(stage, sel) end)
        sticky(form, live, "texts")
        local basics = form:Section(L.QOL_TX_GENERAL)
        basics:Toggle(L.QOL_ON, get(TX.Settings, "enabled"), set(TX.Settings, "enabled", txUp), { tip = L.QOL_TX_NOTE })
        basics:Slider(L.QOL_TEXT_SIZE, 12, 48, 1, get(TX.Settings, "size"), set(TX.Settings, "size", txUp),
            { more = textMore(TX.Settings, "", nil, txUp, true, { noColor = true }), moreTitle = L.QOL_TEXT_SIZE })
        basics:Dropdown(L.QOL_TX_ANIM, { { value = "slide", text = L.QOL_TX_ANIM_SLIDE }, { value = "pop", text = L.QOL_TX_ANIM_POP },
            { value = "bounce", text = L.QOL_TX_ANIM_BOUNCE }, { value = "pulse", text = L.QOL_TX_ANIM_PULSE }, { value = "fade", text = L.QOL_TX_ANIM_FADE } },
            get(TX.Settings, "anim"), set(TX.Settings, "anim", txUp))
        basics:Slider(L.QOL_TX_DUR, 1, 10, 0.5, get(TX.Settings, "dur"), set(TX.Settings, "dur"), { fmt = secs1 })
        basics:Slider(L.QOL_TX_LINES, 1, 8, 1, get(TX.Settings, "lines"), set(TX.Settings, "lines", txUp))
        basics:Segment(L.QOL_TX_GROW, { { value = "down", text = L.QOL_TX_GROW_DOWN }, { value = "up", text = L.QOL_TX_GROW_UP } },
            get(TX.Settings, "grow"), set(TX.Settings, "grow", txUp), { width = 220 })
        basics:Toggle(L.QOL_TX_ICONS, get(TX.Settings, "icons"), set(TX.Settings, "icons", txUp))

        -- speech: the game's text to speech for every text with "Read aloud"
        local speech = form:Section(L.QOL_TX_SPEECH)
        speech:Note(L.QOL_TX_SPEECH_NOTE, { height = 28 })
        speech:Dropdown(L.QOL_TX_VOICE, function()
            local list = { { value = "default", text = L.QOL_TX_VOICE_GAME } }
            for _, v in ipairs(TX.Voices()) do list[#list + 1] = { value = v.id, text = v.name } end
            return list
        end, function() return TX.Settings().ttsVoice or "default" end,
            function(v) TX.Settings().ttsVoice = v ~= "default" and v or nil; TX.Speak(L.QOL_TX_SPEECH_SAMPLE) end)
        speech:Slider(L.QOL_TX_RATE, -10, 10, 1, get(TX.Settings, "ttsRate"), set(TX.Settings, "ttsRate"),
            { fmt = function(v) return v == 0 and L.QOL_TX_RATE_NORMAL or ((v > 0 and "+" or "") .. v) end })
        speech:Slider(L.QOL_TX_VOLUME, 0, 100, 5, get(TX.Settings, "ttsVolume"), set(TX.Settings, "ttsVolume"), { fmt = pct100 })
        speech:Buttons({ { L.QOL_TX_SPEECH_TEST, function() TX.Speak(L.QOL_TX_SPEECH_SAMPLE) end, width = 150, icon = "message-circle" } })

        -- every text as a tile: click on / off, right-click its settings (a popover)
        local all = form:Section(L.QOL_TX_ALL)
        all:Note(L.QOL_TX_TILES_TIP, { height = 16 })
        local tiles
        local editTile
        tiles = listFrame(form, function()
            local out = {}
            for _, d in ipairs(TX.DEFS) do
                local key = d.key
                out[#out + 1] = { icon = d.icon, title = TX.Title(key), sub = TX.CondText(key),
                    get = function() return TX.Get(key).on end,
                    set = function(v) TX.Get(key).on = v and true or false; txUp(); TX.RefreshSticky() end,
                    tip = function() return { L["QOL_TX_" .. key:upper() .. "_HINT"] } end,
                    edit = function(tile) editTile(tile, key) end }
            end
            return out
        end)
        lists.texts = tiles
        all:Custom(tiles, 100)

        -- one text: picked in the first row
        local one = form:Section(L.QOL_TX_ONE:format(TX.Title(sel)))
        local function cur() return TX.Get(sel) end
        local items = {}
        for _, d in ipairs(TX.DEFS) do items[#items + 1] = { value = d.key, text = TX.Title(d.key) } end
        one:Dropdown(L.QOL_TX_EDIT, items, function() return sel end, function(v)
            sel = v
            one.head.text:SetText(ns.Upper(L.QOL_TX_ONE:format(TX.Title(sel))))
            if live.Paint then live.Paint() end
        end, { tip = L.QOL_TX_EDIT_TIP })
        for _, d in ipairs(TX.DEFS) do
            local key = d.key
            local K = "QOL_TX_" .. key:upper()
            local only = function() return sel == key end
            one:Note(L[K .. "_HINT"], { show = only, height = 28 })
            one:Edit(L.QOL_TX_TEXT, function() return TX.Get(key).text or "" end,
                function(v) TX.Get(key).text = v ~= "" and v or nil; txUp(); if live.Paint then live.Paint() end end,
                { show = only, placeholder = L[K .. "_TEXT"], tip = L.QOL_TX_TEXT_TIP:format(d.vars or "") })
            if d.value then
                one:Slider(L[K .. "_VALUE"] or L.QOL_TX_DURA_VALUE, d.min, d.max, d.step,
                    function() return TX.Get(key).value end, function(v) TX.Get(key).value = v end,
                    { show = only, fmt = d.pct and pct100 or nil })
            end
            if d.mobs then
                one:Segment(L.QOL_TX_MOBS, { { value = "boss", text = L.QOL_TX_MOBS_BOSS }, { value = "elite", text = L.QOL_TX_MOBS_ELITE },
                    { value = "all", text = L.QOL_TX_MOBS_ALL } }, function() return TX.Get(key).mobs end,
                    function(v) TX.Get(key).mobs = v end, { show = only, width = 240 })
                one:Toggle(L.QOL_TX_SELF, function() return TX.Get(key).self and true or false end,
                    function(v) TX.Get(key).self = v and true or nil end, { show = only })
            end
        end
        for _, d in ipairs(TX.DEFS) do
            if d.sticky then
                local key = d.key
                one:Toggle(L.QOL_TX_STAY, function() return TX.Get(key).stay ~= false end,
                    function(v) TX.Get(key).stay = v and true or false; TX.Remove(key); TX.RefreshSticky() end,
                    { show = function() return sel == key end, tip = L.QOL_TX_STAY_TIP })
            end
        end
        one:Toggle(L.QOL_ON, function() return cur().on end, function(v) cur().on = v and true or false; txUp() end)
        one:Color(L.QOL_COLOR, function() return TX.Color(sel) end,
            function(r, g, b) cur().color = { r, g, b }; txUp(); if live.Paint then live.Paint() end end, { plain = true })
        one:Dropdown(L.QOL_SOUND, TX.SoundItems, function() return cur().sound end, function(v) cur().sound = v; TX.PlaySound(v) end)
        one:Toggle(L.QOL_TX_SPEAK, function() return cur().speak and true or false end, function(v) cur().speak = v and true or false end,
            { tip = L.QOL_TX_SPEAK_TIP })
        one:Edit(L.QOL_TX_SAY, function() return cur().say or "" end, function(v) cur().say = v ~= "" and v or nil end,
            { placeholder = L.QOL_TX_SAY_PH, tip = L.QOL_TX_SAY_TIP, show = function() return cur().speak and true or false end })
        one:Dropdown(L.QOL_TX_CHAT, { { value = "none", text = L.QOL_TX_CHAT_NONE }, { value = "self", text = L.QOL_TX_CHAT_SELF },
            { value = "group", text = L.QOL_TX_CHAT_GROUP }, { value = "say", text = L.QOL_TX_CHAT_SAY } },
            function() return cur().chat end, function(v) cur().chat = v end, { tip = L.QOL_TX_CHAT_TIP })
        -- conditions: when the text counts (all must hold; nothing ticked = every one)
        local function cond() return cur().cond end
        one:Segment(L.QOL_TX_C_COMBAT, { { value = "any", text = L.QOL_TX_C_ANY }, { value = "yes", text = L.QOL_TX_C_IN_COMBAT },
            { value = "no", text = L.QOL_TX_C_NO_COMBAT } }, function() return cond().combat or "any" end,
            function(v) cond().combat = v ~= "any" and v or nil; TX.RefreshSticky() end, { width = 300 })
        one:Segment(L.QOL_TX_C_GROUP, { { value = "any", text = L.QOL_TX_C_ANY }, { value = "solo", text = L.QOL_TX_C_SOLO },
            { value = "group", text = L.QOL_TX_C_IN_GROUP }, { value = "raid", text = L.QOL_TX_C_RAID } }, function() return cond().group or "any" end,
            function(v) cond().group = v ~= "any" and v or nil; TX.RefreshSticky() end, { width = 300 })
        one:Segment(L.QOL_TX_C_PLACE, { { value = "any", text = L.QOL_TX_C_ANYWHERE }, { value = "instance", text = L.QOL_TX_C_INSTANCE },
            { value = "outside", text = L.QOL_TX_C_OUTSIDE } }, function() return cond().place or "any" end,
            function(v) cond().place = v ~= "any" and v or nil; TX.RefreshSticky() end, { width = 300 })
        -- several roles / classes: an empty choice means every one
        local function multi(field, list, names)
            local items = {}
            for _, k in ipairs(list) do items[#items + 1] = { value = k, text = names(k) } end
            return items, function(v)
                local set = cond()[field]
                if type(set) ~= "table" or not next(set) then return true end
                return set[v] and true or false
            end, function(v, on)
                local set = cond()[field]
                if type(set) ~= "table" or not next(set) then
                    set = {}
                    for _, k in ipairs(list) do set[k] = true end
                end
                set[v] = on and true or nil
                local all = true
                for _, k in ipairs(list) do if not set[k] then all = false end end
                cond()[field] = (not all and next(set)) and set or nil
                TX.RefreshSticky()
            end
        end
        local rItems, rGet, rSet = multi("roles", TX.ROLES, function(k) return L["QOL_TX_R_" .. k] end)
        one:Multi(L.QOL_TX_C_ROLES, rItems, rGet, rSet, { tip = L.QOL_TX_C_ROLES_TIP })
        local cItems, cGet, cSet = multi("classes", TX.CLASSES, function(k)
            return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[k]) or (k:sub(1, 1) .. k:sub(2):lower())
        end)
        one:Multi(L.QOL_TX_C_CLASSES, cItems, cGet, cSet)
        one:Buttons({
            { L.QOL_TX_TEST, function() TX.Test(sel) end, width = 120, icon = "eye" },
            { L.QOL_TX_C_RESET, function() TX.ResetCond(sel); form:Refresh(); TX.RefreshSticky() end, width = 170, icon = "rotate-ccw" },
            { L.QOL_TX_RESET, function() cur().text = nil; cur().color = nil; form:Refresh(); txUp() end, width = 140, icon = "rotate-ccw" },
        })

        -- right-click on a tile: the text's settings in a popover (and it is the one below as well)
        editTile = function(tile, key)
            sel = key
            one.head.text:SetText(ns.Upper(L.QOL_TX_ONE:format(TX.Title(sel))))
            local d = TX.BY_KEY[key]
            local K = "QOL_TX_" .. key:upper()
            local function t() return TX.Get(key) end
            local function c() return t().cond end
            UI.Popover(tile, TX.Title(key), function(pop)
                pop:Toggle(L.QOL_ON, function() return t().on end, function(v) t().on = v and true or false end)
                pop:Edit(L.QOL_TX_TEXT, function() return t().text or "" end, function(v) t().text = v ~= "" and v or nil end, L[K .. "_TEXT"])
                if d.sticky then
                    pop:Toggle(L.QOL_TX_STAY, function() return t().stay ~= false end,
                        function(v) t().stay = v and true or false; TX.Remove(key) end)
                end
                if d.value then
                    pop:Slider(L[K .. "_VALUE"] or L.QOL_TX_DURA_VALUE, d.min, d.max, d.step, function() return t().value end,
                        function(v) t().value = v end, d.pct and pct100 or nil)
                end
                pop:Color(L.QOL_COLOR, function() return TX.Color(key) end, function(r, g, b) t().color = { r, g, b } end, nil,
                    function() t().color = nil end)
                pop:Dropdown(L.QOL_SOUND, TX.SoundItems(), function() return t().sound end, function(v) t().sound = v; TX.PlaySound(v) end)
                pop:Toggle(L.QOL_TX_SPEAK, function() return t().speak and true or false end, function(v) t().speak = v and true or false end)
                pop:Dropdown(L.QOL_TX_CHAT, { { value = "none", text = L.QOL_TX_CHAT_NONE }, { value = "self", text = L.QOL_TX_CHAT_SELF },
                    { value = "group", text = L.QOL_TX_CHAT_GROUP }, { value = "say", text = L.QOL_TX_CHAT_SAY } },
                    function() return t().chat end, function(v) t().chat = v end)
                pop:Heading(L.QOL_TX_CONDITIONS)
                pop:Dropdown(L.QOL_TX_C_COMBAT, { { value = "any", text = L.QOL_TX_C_ANY }, { value = "yes", text = L.QOL_TX_C_IN_COMBAT },
                    { value = "no", text = L.QOL_TX_C_NO_COMBAT } }, function() return c().combat or "any" end,
                    function(v) c().combat = v ~= "any" and v or nil end)
                pop:Dropdown(L.QOL_TX_C_GROUP, { { value = "any", text = L.QOL_TX_C_ANY }, { value = "solo", text = L.QOL_TX_C_SOLO },
                    { value = "group", text = L.QOL_TX_C_IN_GROUP }, { value = "raid", text = L.QOL_TX_C_RAID } },
                    function() return c().group or "any" end, function(v) c().group = v ~= "any" and v or nil end)
                pop:Dropdown(L.QOL_TX_C_PLACE, { { value = "any", text = L.QOL_TX_C_ANYWHERE }, { value = "instance", text = L.QOL_TX_C_INSTANCE },
                    { value = "outside", text = L.QOL_TX_C_OUTSIDE } }, function() return c().place or "any" end,
                    function(v) c().place = v ~= "any" and v or nil end)
                pop:Button(L.QOL_TX_TEST, L.QOL_TX_TEST, function() TX.Test(key) end, "eye")
            end, function()
                txUp(); TX.RefreshSticky()
                if live.Paint then live.Paint() end
                form:Refresh()
                tiles.Rebuild()
            end)
        end
    end)

    -- debuffs on the target
    tabs.debuffs = UI.SettingsPane(holder, function(form)
        local dbUpdate = function() DB.Update() end
        local live = livePreview(form, paintDebuffs)
        sticky(form, live, "debuffs")
        local basics = form:Section(L.QOL_DB)
        basics:Toggle(L.QOL_ON, get(DB.Settings, "enabled"), set(DB.Settings, "enabled", dbUpdate), { tip = L.QOL_DB_NOTE })
        basics:Toggle(L.QOL_DB_HOSTILE, get(DB.Settings, "onlyHostile"), set(DB.Settings, "onlyHostile", dbUpdate))
        basics:Toggle(L.QOL_DB_GROUP_ONLY, get(DB.Settings, "groupOnly"), set(DB.Settings, "groupOnly", dbUpdate), { tip = L.QOL_DB_GROUP_ONLY_TIP })
        basics:Toggle(L.QOL_ONLY_COMBAT, get(DB.Settings, "onlyCombat"), set(DB.Settings, "onlyCombat", dbUpdate))
        basics:Toggle(L.QOL_DB_MISSING, get(DB.Settings, "showMissing"), set(DB.Settings, "showMissing", dbUpdate), { tip = L.QOL_DB_MISSING_TIP,
            more = function(pop)
                pop:Slider(L.QOL_DB_MISSING_ALPHA, 0.1, 1, 0.05, get(DB.Settings, "missingAlpha"), set(DB.Settings, "missingAlpha", dbUpdate), pct)
            end, moreTitle = L.QOL_DB_MISSING })
        basics:Slider(L.QOL_DB_WARN, 0, 15, 1, get(DB.Settings, "warn"), set(DB.Settings, "warn", dbUpdate), { fmt = secs, tip = L.QOL_DB_WARN_TIP })

        local pos = form:Section(L.QOL_DB_POSITION)
        pos:Toggle(L.QOL_DB_ATTACH, get(DB.Settings, "attach"), set(DB.Settings, "attach", dbUpdate), { tip = L.QOL_DB_ATTACH_TIP })
        local attached = function() return DB.Settings().attach end
        pos:Segment(L.QOL_DB_SIDE, { { value = "below", text = L.QOL_DB_BELOW }, { value = "above", text = L.QOL_DB_ABOVE },
            { value = "right", text = L.QOL_DB_RIGHT }, { value = "left", text = L.QOL_DB_LEFT } },
            get(DB.Settings, "side"), set(DB.Settings, "side", dbUpdate), { show = attached })
        pos:Slider(L.QOL_DB_OFFSET_X, -100, 100, 1, get(DB.Settings, "offX"), set(DB.Settings, "offX", dbUpdate), { show = attached })
        pos:Slider(L.QOL_DB_OFFSET_Y, -100, 100, 1, get(DB.Settings, "offY"), set(DB.Settings, "offY", dbUpdate), { show = attached })
        pos:Edit(L.QOL_DB_FRAME, get(DB.Settings, "frameName"), set(DB.Settings, "frameName", function() DB.FindTargetFrame(true); DB.Update() end),
            { placeholder = L.QOL_DB_FRAME_PH, tip = L.QOL_DB_FRAME_TIP, show = attached })
        pos:Info(L.QOL_DB_FOUND, function()
            local f = DB.TargetFrame()
            return f and (f.GetName and f:GetName() or "?") or Theme.HexColor("warn", L.QOL_DB_NOT_FOUND)
        end, { show = attached })

        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_ICON_SIZE, 16, 64, 1, get(DB.Settings, "size"), set(DB.Settings, "size", dbUpdate))
        look:Slider(L.QOL_GAP, 0, 12, 1, get(DB.Settings, "gap"), set(DB.Settings, "gap", dbUpdate))
        look:Slider(L.QOL_PER_LINE, 1, 12, 1, get(DB.Settings, "perLine"), set(DB.Settings, "perLine", dbUpdate))
        look:Toggle(L.QOL_DB_TIME, get(DB.Settings, "showTime"), set(DB.Settings, "showTime", dbUpdate),
            { more = textMore(DB.Settings, "time", Q.POS_ICON, dbUpdate), moreTitle = L.QOL_DB_TIME })
        look:Toggle(L.QOL_DB_COUNT, function() return DB.Settings().showCount ~= false end, set(DB.Settings, "showCount", dbUpdate),
            { more = textMore(DB.Settings, "count", Q.POS_ICON, dbUpdate), moreTitle = L.QOL_DB_COUNT })
        -- the glow while running out: style, colour, cog – as on Appearance › Glows
        look:Control(L.QOL_DB_GLOW, function(row, changed)
            return UI.GlowControl(row, { get = DB.GlowSpec, set = DB.SetGlow }, changed)
        end, { width = UI.GLOW_CONTROL_W, tip = L.GLOW_ROW_TIP })
        look:Toggle(L.QOL_TOOLTIPS, get(DB.Settings, "tooltips"), set(DB.Settings, "tooltips", dbUpdate), { tip = L.QOL_TOOLTIPS_TIP })

        local dbl = form:Section(L.QOL_DB_LIST)
        local into = nil
        local debuffList = listFrame(form, function()
            local out = {}
            for _, g in ipairs(DB.List()) do
                local n = #(g.ids or {}) + #(g.names or {})
                local d = { icon = DB.IconOf(g), title = DB.Name(g), sub = L.QOL_DB_SPELLS:format(n),
                    get = function() return DB.IsOn(g) end, set = function(v) DB.SetOn(g, v) end,
                    tip = function()
                        local lines = {}
                        for _, id in ipairs(g.ids or {}) do
                            lines[#lines + 1] = ("%s |cff888888(%d)|r"):format(Q.SpellName(id) or "?", id)
                        end
                        for _, x in ipairs(g.names or {}) do lines[#lines + 1] = x end
                        lines[#lines + 1] = " "
                        lines[#lines + 1] = "|cff888888" .. L.QOL_DB_ORDER_TIP .. "|r"
                        return lines
                    end }
                if g.custom then
                    d.remove = function() DB.Remove(g.key) end
                    d.removeTip = L.QOL_DB_REMOVE
                elseif DB.HasAdditions(g) then
                    d.remove = function() DB.Remove(g.key) end
                    d.removeTip = L.QOL_DB_REMOVE_ADDED
                end
                out[#out + 1] = d
            end
            return out
        end, function(from, to) DB.Move(from, to) end)
        lists.debuffs = debuffList
        dbl:Custom(debuffList, 100)
        dbl:Dropdown(L.QOL_DB_INTO, function()
            local items = { { value = "", text = L.QOL_DB_OWN_ICON } }
            for _, g in ipairs(DB.List()) do items[#items + 1] = { value = g.key, text = DB.Name(g) } end
            return items
        end, function() return into or "" end, function(v) into = (v ~= "" and v) or nil end, { tip = L.QOL_DB_INTO_TIP })
        lists.dbAdd = dbl:Edit(L.QOL_DB_ADD, function() return "" end, function(text)
            if text == "" then return end
            local r, err = DB.Add(text, into)
            if r then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "exists" and L.QOL_DB_EXISTS or L.QOL_DB_UNKNOWN) end
            debuffList.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_DB_ADD_PH, tip = L.QOL_DB_ADD_TIP })
        debuffList.Rebuild()
        form.built = true
    end)

    -- lava jump
    tabs.lava = UI.SettingsPane(holder, function(form)
        local lavaUpdate = function() Lava.Refresh() end
        local live = livePreview(form, paintLava, { smooth = true })
        sticky(form, live, "lava")
        local basics = form:Section(L.QOL_LAVA)
        basics:Toggle(L.QOL_ON, get(Lava.Settings, "enabled"), set(Lava.Settings, "enabled", lavaUpdate), { tip = L.QOL_LAVA_NOTE })
        basics:Slider(L.QOL_LAVA_INTERVAL, 1, 4, 0.1, get(Lava.Settings, "interval"), set(Lava.Settings, "interval", lavaUpdate), { fmt = secs1, tip = L.QOL_LAVA_INTERVAL_TIP })
        basics:Slider(L.QOL_LAVA_MARK, 0.1, 2, 0.05, get(Lava.Settings, "mark"), set(Lava.Settings, "mark", lavaUpdate),
            { fmt = function(v) return ("%.2f s"):format(v) end, tip = L.QOL_LAVA_MARK_TIP,
              swatch = { cget(Lava.Settings, "markColor"), cset(Lava.Settings, "markColor", lavaUpdate) } })
        basics:Toggle(L.QOL_LAVA_LOOP, get(Lava.Settings, "loop"), set(Lava.Settings, "loop"), { tip = L.QOL_LAVA_LOOP_TIP })
        basics:Edit(L.QOL_LAVA_IGNORE, function() return table.concat(Lava.Settings().ignore or {}, ", ") end, function(text)
            local ids = {}
            for n in tostring(text):gmatch("%d+") do ids[#ids + 1] = tonumber(n) end
            Lava.Settings().ignore = ids
        end, { placeholder = "23379", tip = L.QOL_LAVA_IGNORE_TIP })
        local jump = form:Section(L.QOL_LAVA_JUMP)
        jump:Toggle(L.QOL_LAVA_JUMP_ANIM, get(Lava.Settings, "jumpAnim"), set(Lava.Settings, "jumpAnim"), { tip = L.QOL_LAVA_JUMP_ANIM_TIP,
            more = function(pop)
                pop:Slider(L.QOL_TEXT_SIZE, 12, 48, 1, get(Lava.Settings, "jumpSize"), set(Lava.Settings, "jumpSize", lavaUpdate))
                pop:Color(L.QOL_COLOR, cget(Lava.Settings, "jumpColor"), cset(Lava.Settings, "jumpColor", lavaUpdate))
                pop:Dropdown(L.TEXT_OUTLINE, Q.OutlineItems, function() return Lava.Settings().jumpOutline or "OUTLINE" end,
                    set(Lava.Settings, "jumpOutline", lavaUpdate))
            end, moreTitle = L.QOL_LAVA_JUMP_ANIM })
        jump:Dropdown(L.QOL_SOUND, Q.SoundItems, get(Lava.Settings, "jumpSound"), set(Lava.Settings, "jumpSound"))
        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_WIDTH, 100, 500, 5, get(Lava.Settings, "width"), set(Lava.Settings, "width", lavaUpdate))
        look:Slider(L.QOL_HEIGHT, 10, 50, 1, get(Lava.Settings, "height"), set(Lava.Settings, "height", lavaUpdate),
            { swatch = { cget(Lava.Settings, "color"), cset(Lava.Settings, "color", lavaUpdate) } })
        look:Toggle(L.QOL_LAVA_LABEL, get(Lava.Settings, "label"), set(Lava.Settings, "label", lavaUpdate),
            { more = textMore(Lava.Settings, "label", Q.POS_BAR, lavaUpdate), moreTitle = L.QOL_LAVA_LABEL })
        look:Toggle(L.QOL_DB_TIME, get(Lava.Settings, "showTime"), set(Lava.Settings, "showTime", lavaUpdate),
            { more = textMore(Lava.Settings, "time", Q.POS_BAR, lavaUpdate), moreTitle = L.QOL_DB_TIME })
    end)

    -- healer mana
    tabs.mana = UI.SettingsPane(holder, function(form)
        local up = function() Mana.Refresh() end
        sticky(form, livePreview(form, paintMana), "mana")
        local basics = form:Section(L.QOL_MANA)
        basics:Toggle(L.QOL_ON, get(Mana.Settings, "enabled"), set(Mana.Settings, "enabled", up), { tip = L.QOL_MANA_NOTE })
        basics:Segment(L.QOL_MANA_WHO, { { value = "role", text = L.QOL_MANA_ROLE }, { value = "classes", text = L.QOL_MANA_CLASSES },
            { value = "names", text = L.QOL_RF_NAMES } }, get(Mana.Settings, "who"), set(Mana.Settings, "who", up), { tip = L.QOL_MANA_WHO_TIP })
        basics:Edit(L.QOL_RF_NAMES_EDIT, get(Mana.Settings, "names"), set(Mana.Settings, "names", up),
            { placeholder = L.QOL_RF_NAMES_PH, show = function() return Mana.Settings().who == "names" end })
        basics:Toggle(L.QOL_ONLY_COMBAT, get(Mana.Settings, "onlyCombat"), set(Mana.Settings, "onlyCombat", up))
        basics:Toggle(L.QOL_MANA_DRINK, get(Mana.Settings, "drink"), set(Mana.Settings, "drink", up), { tip = L.QOL_MANA_DRINK_TIP,
            more = function(pop)
                pop:Dropdown(L.QOL_MANA_BORDER, { { value = "moving", text = L.QOL_MANA_BORDER_MOVING },
                    { value = "pulse", text = L.QOL_MANA_BORDER_PULSE }, { value = "none", text = L.QOL_MANA_BORDER_NONE } },
                    get(Mana.Settings, "drinkStyle"), set(Mana.Settings, "drinkStyle", up))
                pop:Color(L.QOL_COLOR, cget(Mana.Settings, "drinkColor"), cset(Mana.Settings, "drinkColor", up))
                pop:Slider(L.QOL_MANA_SPEED, 0.05, 1, 0.05, get(Mana.Settings, "drinkSpeed"), set(Mana.Settings, "drinkSpeed", up),
                    function(v) return ("%.2f/s"):format(v) end)
                pop:Slider(L.QOL_MANA_LINES, 1, 16, 1, get(Mana.Settings, "drinkLines"), set(Mana.Settings, "drinkLines", up))
                pop:Slider(L.QOL_MANA_THICK, 1, 4, 1, get(Mana.Settings, "drinkThick"), set(Mana.Settings, "drinkThick", up))
            end, moreTitle = L.QOL_MANA_DRINK })
        basics:Toggle(L.QOL_MANA_RANGE, get(Mana.Settings, "rangeFade"), set(Mana.Settings, "rangeFade", up), {
            more = function(pop)
                pop:Slider(L.QOL_MANA_FADE, 0.1, 1, 0.05, get(Mana.Settings, "fadeAlpha"), set(Mana.Settings, "fadeAlpha", up), pct)
            end, moreTitle = L.QOL_MANA_RANGE })
        basics:Toggle(L.QOL_MANA_CLICK, get(Mana.Settings, "clickPost"), set(Mana.Settings, "clickPost", up), { tip = L.QOL_MANA_CLICK_TIP })
        local look = form:Section(L.QOL_LOOK)
        look:Slider(L.QOL_WIDTH, 120, 400, 5, get(Mana.Settings, "width"), set(Mana.Settings, "width", up))
        look:Slider(L.QOL_MANA_ROW_H, 14, 40, 1, get(Mana.Settings, "rowH"), set(Mana.Settings, "rowH", up))
        look:Slider(L.QOL_GAP, 0, 10, 1, get(Mana.Settings, "gap"), set(Mana.Settings, "gap", up))
        look:Segment(L.QOL_MANA_GROW, { { value = "DOWN", text = L.QOL_MANA_DOWN }, { value = "UP", text = L.QOL_MANA_UP } },
            get(Mana.Settings, "grow"), set(Mana.Settings, "grow", up), { width = 180 })
        look:Slider(L.QOL_MANA_BAR_ALPHA, 0, 1, 0.05, get(Mana.Settings, "barAlpha"), set(Mana.Settings, "barAlpha", up),
            { fmt = pct, swatch = { cget(Mana.Settings, "barColor"), cset(Mana.Settings, "barColor", up) } })
        look:Slider(L.QOL_MANA_BG_ALPHA, 0, 1, 0.05, get(Mana.Settings, "bgAlpha"), set(Mana.Settings, "bgAlpha", up), { fmt = pct })
        look:Toggle(L.QOL_MANA_ICON, get(Mana.Settings, "classIcon"), set(Mana.Settings, "classIcon", up))
        look:Toggle(L.QOL_MANA_NAME, get(Mana.Settings, "showName"), set(Mana.Settings, "showName", up),
            { more = textMore(Mana.Settings, "name", Q.POS_BAR, up, nil, { class = true }), moreTitle = L.QOL_MANA_NAME })
        look:Toggle(L.QOL_MANA_PCT, get(Mana.Settings, "showPct"), set(Mana.Settings, "showPct", up),
            { more = textMore(Mana.Settings, "pct", Q.POS_BAR, up), moreTitle = L.QOL_MANA_PCT })
        -- what a click on a line posts (editable, placeholders)
        local msgs = form:Section(L.MSG_SECTION, { wide = true })
        msgs:Note(L.QOL_MANA_MSG_HINT, { col = 0, height = 30 })
        ns.Messages.Rows(msgs, Mana.MESSAGES)
    end)

    -- time to kill
    tabs.ttk = UI.SettingsPane(holder, function(form)
        local up = function() TTK.ApplyStyle() end
        local onOff = function() TTK.Update() end
        sticky(form, livePreview(form, paintTTK), "ttk")
        local basics = form:Section(L.QOL_TTK)
        basics:Toggle(L.QOL_ON, get(TTK.Settings, "enabled"), set(TTK.Settings, "enabled", onOff), { tip = L.QOL_TTK_NOTE })
        basics:Info(L.QOL_TTK_CLIENT, function() return Theme.HexColor("warn", L.QOL_TTK_UNSUPPORTED) end,
            { show = function() return TTK.Unsupported() end })
        local places = { { value = "openWorld", text = L.QOL_TTK_WORLD }, { value = "dungeons", text = L.QOL_TTK_DUNGEONS },
            { value = "raids", text = L.QOL_TTK_RAIDS }, { value = "pvp", text = L.QOL_TTK_PVP } }
        basics:Multi(L.QOL_TTK_WHERE, places, function(v) return TTK.Settings()[v] end,
            function(v, on) TTK.Settings()[v] = on and true or false; up() end, { none = L.QOL_TTK_NOWHERE })
        basics:Toggle(L.QOL_TTK_GROUP, get(TTK.Settings, "groupOnly"), set(TTK.Settings, "groupOnly", up))
        basics:Toggle(L.QOL_TTK_ELITE, get(TTK.Settings, "eliteOnly"), set(TTK.Settings, "eliteOnly", up), { tip = L.QOL_TTK_ELITE_TIP })
        basics:Slider(L.QOL_TTK_MAXSHOW, 10, 900, 10, get(TTK.Settings, "maxShow"), set(TTK.Settings, "maxShow", up),
            { fmt = mss, tip = L.QOL_TTK_MAXSHOW_TIP })

        local look = form:Section(L.QOL_LOOK)
        look:Dropdown(L.QOL_TTK_FONT, function()
            local items = { { value = "", text = L.QOL_TTK_FONT_ADDON } }
            for _, f in ipairs(Theme.Fonts()) do items[#items + 1] = { value = f.value, text = f.text } end
            return items
        end, get(TTK.Settings, "font"), set(TTK.Settings, "font", up))
        look:Slider(L.QOL_TEXT_SIZE, 8, 80, 1, get(TTK.Settings, "size"), set(TTK.Settings, "size", up),
            { swatch = { cget(TTK.Settings, "color"), cset(TTK.Settings, "color", up), plain = true },
              more = function(pop)
                  pop:Dropdown(L.TEXT_OUTLINE, Q.OutlineItems, function() return TTK.Settings().outline or "OUTLINE" end,
                      set(TTK.Settings, "outline", up))
                  pop:Slider(L.QOL_TTK_LABEL_SIZE, 0.3, 1.2, 0.05, get(TTK.Settings, "labelScale"), set(TTK.Settings, "labelScale", up), pct)
                  pop:Slider(L.QOL_TTK_MARK_SIZE, 0.3, 1.2, 0.05, get(TTK.Settings, "markScale"), set(TTK.Settings, "markScale", up), pct)
              end, moreTitle = L.QOL_TTK_TEXT })
        look:Segment(L.QOL_TTK_FORMAT, { { value = "mss", text = "1:23" }, { value = "sec", text = "83" } },
            get(TTK.Settings, "format"), set(TTK.Settings, "format", up), { width = 160 })
        look:Toggle(L.QOL_TTK_BG, get(TTK.Settings, "background"), set(TTK.Settings, "background", up), {
            more = function(pop)
                pop:Slider(L.QOL_TTK_BG_ALPHA, 0.1, 1, 0.05, get(TTK.Settings, "bgAlpha"), set(TTK.Settings, "bgAlpha", up), pct)
            end, moreTitle = L.QOL_TTK_BG })

        -- alerts: one line each (on / off, colour, "⋮" with the rest), up to six
        local alerts = form:Section(L.QOL_TTK_ALERTS)
        alerts:Note(L.QOL_TTK_ALERTS_NOTE, { height = 44 })
        local function alert(i) return TTK.Settings().alerts[i] end
        local function alertLine(i)
            local a = alert(i)
            if not a then return "" end
            local parts = { mss(a.at) }
            if a.recolor then parts[#parts + 1] = L.QOL_TTK_A_RECOLOR_SHORT end
            if a.pulse then parts[#parts + 1] = L.QOL_TTK_A_PULSE_SHORT end
            if a.text ~= "" then parts[#parts + 1] = "\"" .. a.text .. "\"" end
            return L.QOL_TTK_ALERT_LINE:format(i, table.concat(parts, " · "))
        end
        for i = 1, TTK.MAX_ALERTS do
            local function aget(k) return function() local a = alert(i); return a and a[k] end end
            local function aset(k) return function(v) local a = alert(i); if a then a[k] = v; up() end end end
            local t, row = alerts:Toggle(L.QOL_TTK_ALERT:format(i), aget("on"), aset("on"), {
                show = function() return alert(i) ~= nil end,
                swatch = { function() local a = alert(i); return rgbOf(a and a.color) end,
                    function(r, g, b) local a = alert(i); if a then a.color = { r, g, b }; up() end end, plain = true },
                more = function(pop)
                    pop:Slider(L.QOL_TTK_A_AT, 1, 300, 1, aget("at"), aset("at"), mss)
                    pop:Toggle(L.QOL_TTK_A_RECOLOR, aget("recolor"), aset("recolor"))
                    pop:Toggle(L.QOL_TTK_A_PULSE, aget("pulse"), aset("pulse"))
                    pop:Edit(L.QOL_TTK_A_TEXT, aget("text"), function(v) local a = alert(i); if a then a.text = (v or ""):sub(1, 40); up() end end,
                        L.QOL_TTK_A_TEXT_PH)
                    pop:Button("", L.QOL_TTK_A_REMOVE, function() TTK.RemoveAlert(i) end, "trash-2")
                end, moreTitle = L.QOL_TTK_ALERT:format(i) })
            -- the line says what the alert does
            local inner = t.Refresh
            t.Refresh = function(self, ...)
                if inner then inner(self, ...) end
                if row.label then row.label:SetText(alertLine(i)) end
            end
            t:Refresh()
        end
        alerts:Buttons({ { L.QOL_TTK_ADD_ALERT, function() TTK.AddAlert(); form:Refresh() end, width = 170, icon = "bell" } },
            { show = function() return #TTK.Settings().alerts < TTK.MAX_ALERTS end })

        -- phase timers: three health marks
        local marks = form:Section(L.QOL_TTK_MARKS)
        marks:Note(L.QOL_TTK_MARKS_NOTE, { height = 30 })
        local function mark(i) return TTK.Settings().marks[i] end
        for i = 1, TTK.MARKS do
            local function mget(k) return function() return mark(i)[k] end end
            local function mset(k) return function(v) mark(i)[k] = v; up() end end
            local t, row = marks:Toggle(L.QOL_TTK_MARK:format(i), mget("on"), mset("on"), {
                swatch = { function() return rgbOf(mark(i).color) end, function(r, g, b) mark(i).color = { r, g, b }; up() end, plain = true },
                more = function(pop)
                    pop:Slider(L.QOL_TTK_M_PCT, 1, 99, 1, mget("pct"), mset("pct"), function(v) return ("%d%%"):format(v) end)
                    pop:Edit(L.QOL_TTK_M_NAME, mget("name"), function(v) if v ~= "" then mark(i).name = v:sub(1, 20); up() end end)
                end, moreTitle = L.QOL_TTK_MARK:format(i) })
            local inner = t.Refresh
            t.Refresh = function(self, ...)
                if inner then inner(self, ...) end
                local m = mark(i)
                if row.label then row.label:SetText(L.QOL_TTK_MARK_LINE:format(m.name, m.pct)) end
            end
            t:Refresh()
        end

        local more = form:Section(L.QOL_TTK_MORE)
        more:Slider(L.QOL_TTK_TEST, 5, 300, 5, get(TTK.Settings, "testSeconds"), set(TTK.Settings, "testSeconds", up),
            { fmt = mss, tip = L.QOL_TTK_TEST_TIP })
        more:Buttons({ { L.QOL_TTK_PRESET, function() TTK.WarriorPreset(); form:Refresh() end, width = 230, icon = "swords",
            tip = L.QOL_TTK_PRESET_TIP } })
        more:Note(L.QOL_TTK_HOW, { height = 88 })
    end)

    -- auto need
    tabs.need = UI.SettingsPane(holder, function(form)
        local basics = form:Section(L.QOL_NEED)
        basics:Toggle(L.QOL_ON, get(Need.Settings, "enabled"), set(Need.Settings, "enabled"), { tip = L.QOL_NEED_NOTE })
        basics:Toggle(L.QOL_NEED_CONFIRM, get(Need.Settings, "confirm"), set(Need.Settings, "confirm"), { tip = L.QOL_NEED_CONFIRM_TIP })
        basics:Toggle(L.QOL_NEED_ANNOUNCE, get(Need.Settings, "announce"), set(Need.Settings, "announce"))
        local items = form:Section(L.QOL_NEED_LIST)
        local needList = listFrame(form, function()
            local out = {}
            for i, it in ipairs(Need.Settings().items) do
                out[#out + 1] = { icon = it.id and Items.Icon(it.id) or 134400, title = Need.Label(it),
                    sub = it.id and ("#" .. it.id) or L.QOL_NEED_BY_NAME,
                    remove = function() Need.Remove(i) end }
            end
            return out
        end)
        needList.emptyText = L.QOL_NEED_EMPTY
        lists.need = needList
        items:Custom(needList, 40)
        lists.needAdd = items:Edit(L.QOL_NEED_ADD, function() return "" end, function(text)
            if text == "" then return end
            local r, err = Need.Add(text)
            if r then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "exists" and L.QOL_NEED_EXISTS or L.QOL_NEED_UNKNOWN) end
            needList.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_NEED_ADD_PH, tip = L.QOL_NEED_ADD_TIP })
        -- known items as groups: each one on or off as a whole
        local groups = form:Section(L.QOL_NEED_GROUPS)
        for _, p in ipairs(Need.PRESETS) do
            groups:Toggle(L["QOL_NEED_G_" .. p.key], function() return Need.GroupOn(p.key) end,
                function(v) Need.SetGroup(p.key, v) end, { tip = table.concat(Need.GroupItems(p.key), "\n") })
        end
        needList.Rebuild()
        form.built = true
    end)

    -- item manager: the rows come from IM.OPTIONS (one entry = one row)
    local fmts = { pct = pct, secs = secs }
    local function optionRows(sec, section, settings, after)
        for _, o in ipairs(IM.OPTIONS) do
            if o.section == section then
                local label = L[o.label] or o.label
                local opts = { tip = o.tip and L[o.tip] or nil, fmt = o.fmt and fmts[o.fmt] or nil,
                    show = o.show and function() return o.show(settings()) and true or false end or nil }
                if o.text then opts.more = textMore(settings, o.text, Q.POS_ICON, after); opts.moreTitle = label end
                if o.kind == "toggle" then
                    sec:Toggle(label, get(settings, o.key), set(settings, o.key, after), opts)
                elseif o.kind == "slider" then
                    sec:Slider(label, o.min, o.max, o.step, get(settings, o.key), set(settings, o.key, after), opts)
                elseif o.kind == "segment" or o.kind == "dropdown" then
                    local items = {}
                    for _, it in ipairs(o.items or {}) do items[#items + 1] = { value = it[1], text = L[it[2]] or it[2] } end
                    if o.kind == "segment" then sec:Segment(label, items, get(settings, o.key), set(settings, o.key, after), opts)
                    else sec:Dropdown(label, items, get(settings, o.key), set(settings, o.key, after), opts) end
                end
            end
        end
    end
    local itEdit   -- profile shown in the slot list: nil = the one this character uses
    local function itKey() return itEdit or IM.ProfileKey() end
    tabs.items = UI.SettingsPane(holder, function(form)
        local up = function() IM.Update() end
        sticky(form, livePreview(form, function(stage, now) return IM.PaintPreview(stage, now, itKey()) end), "items")
        local basics = form:Section(L.QOL_IT)
        basics:Toggle(L.QOL_ON, get(IM.Settings, "enabled"), set(IM.Settings, "enabled", up), { tip = L.QOL_IT_NOTE })
        optionRows(basics, "basics", IM.Settings, up)

        -- slots of a profile
        local slots = form:Section(L.QOL_IT_SLOTS)
        local slotList
        slots:Dropdown(L.QOL_IT_PROFILE, function()
            return { { value = "char", text = L.QOL_IT_PROFILE_CHAR:format(IM.CharKey()) }, { value = "DEFAULT", text = L.QOL_IT_PROFILE_DEFAULT } }
        end, function() return itKey() == "DEFAULT" and "DEFAULT" or "char" end, function(v)
            if v == "char" then itEdit = IM.CreateCharProfile() else itEdit = "DEFAULT" end
            if slotList then slotList.Rebuild() end
        end, { tip = L.QOL_IT_PROFILE_TIP })
        slots:Info(L.QOL_IT_PROFILE_USED, function()
            return IM.HasCharProfile() and L.QOL_IT_PROFILE_CHAR:format(IM.CharKey()) or L.QOL_IT_PROFILE_DEFAULT
        end)
        -- ticked slots first, in the order the bar shows them (drag to sort)
        slotList = listFrame(form, function()
            local out = {}
            for _, id in ipairs(IM.SlotView(IM.Profile(itKey()))) do
                out[#out + 1] = { icon = IM.SlotIcon(id), title = IM.SlotName(id), sub = IM.EquippedName(id) or L.QOL_IT_EMPTY_SLOT,
                    get = function() return IM.IsTicked(IM.Profile(itKey()), id) end,
                    set = function(v) IM.SetTicked(IM.Profile(itKey()), id, v); if slotList then slotList.Rebuild() end end }
            end
            return out
        end, function(from, to) IM.MoveSlot(IM.Profile(itKey()), from, to) end)
        lists.itSlots = slotList
        slotList.itemsList = true
        slots:Custom(slotList, 200)
        slots:Buttons({ { L.QOL_IT_PROFILE_DELETE, function()
            IM.DeleteCharProfile(); itEdit = nil; slotList.Rebuild(); form:Refresh()
        end, width = 220, icon = "x", tip = L.QOL_IT_PROFILE_DELETE_TIP } }, { show = function() return IM.HasCharProfile() end })

        local look = form:Section(L.QOL_LOOK)
        optionRows(look, "look", IM.Settings, up)
        look:Control(L.QOL_IT_GLOW, function(row, changed)
            return UI.GlowControl(row, { get = IM.GlowGet, set = IM.GlowSet }, function() up(); changed() end)
        end, { width = UI.GLOW_CONTROL_W, tip = L.QOL_IT_GLOW_TIP })
        look:Segment(L.QOL_IT_GLOW_WHEN, { { value = "effect", text = L.QOL_IT_GLOW_EFFECT }, { value = "ready", text = L.QOL_IT_GLOW_READY },
            { value = "both", text = L.QOL_IT_GLOW_BOTH } }, get(IM.Settings, "glowWhen"), set(IM.Settings, "glowWhen", up),
            { width = 260, show = function() return IM.GlowGet().style ~= "none" end })
        local menu = form:Section(L.QOL_IT_MENU)
        optionRows(menu, "menu", IM.Settings, up)

        local queue = form:Section(L.QOL_IT_QUEUE)
        queue:Note(L.QOL_IT_QUEUE_NOTE, { height = 30 })
        queue:Info(L.QOL_IT_QUEUE_NOW, function()
            local parts = {}
            for k, e in pairs(IM.Queue()) do
                if type(e) == "table" then parts[#parts + 1] = IM.SlotName(tonumber(k)) .. ": " .. tostring(e.link or e.id) end
            end
            table.sort(parts)
            return #parts > 0 and table.concat(parts, ", ") or L.QOL_IT_QUEUE_EMPTY
        end)
        queue:Buttons({ { L.QOL_IT_QUEUE_CLEAR, function() IM.CancelAll(); form:Refresh() end, width = 140, icon = "x" } })

        local alerts = form:Section(L.QOL_IT_ALERTS)
        optionRows(alerts, "alerts", IM.Settings, function() IM.PaintAlerts() end)

        -- effect catalogue: own entries (added, taken from a running buff or learned) and the built-in ones
        local cat = form:Section(L.QOL_IT_CAT)
        cat:Note(L.QOL_IT_CAT_NOTE, { height = 44 })
        local function spellText(e)
            local out = {}
            for _, sid in ipairs(e and (e.buffs or e) or {}) do out[#out + 1] = tostring(sid) end
            return #out > 0 and table.concat(out, ", ") or L.QOL_IT_CAT_NONE
        end
        local showBuiltin, catQuery = false, ""
        local function itemName(id)
            local info = Items.Info(id)
            if not info and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
            return info and info.name or (GetItemInfo and GetItemInfo(id)) or ("#" .. id)
        end
        local function matches(id, name, e)
            if catQuery == "" then return true end
            local q = catQuery:lower()
            if tostring(name):lower():find(q, 1, true) or tostring(id):find(q, 1, true) then return true end
            for _, sid in ipairs(e and (e.buffs or e) or {}) do if tostring(sid):find(q, 1, true) then return true end end
            return false
        end
        local catList = listFrame(form, function()
            local out = {}
            local s = IM.Settings()
            local ids = {}
            for id in pairs(s.customBuffs) do ids[#ids + 1] = id end
            table.sort(ids)
            for _, id in ipairs(ids) do
                local e = s.customBuffs[id]
                local name = itemName(id)
                if matches(id, name, e) then
                    out[#out + 1] = { icon = Items.Icon(id), title = name,
                        sub = e.learned and L.QOL_IT_CAT_LEARNED or L.QOL_IT_CAT_OWN,
                        right = ("#%d  ›  %s"):format(id, spellText(e)),
                        remove = function() IM.RemoveBuffEntry(id) end }
                end
            end
            if showBuiltin then
                local b = {}
                for id in pairs(ns.ITEM_BUFFS or {}) do if not s.customBuffs[id] then b[#b + 1] = id end end
                table.sort(b)
                for _, id in ipairs(b) do
                    local off = s.hiddenBuffs[id]
                    local name = itemName(id)
                    if matches(id, name, ns.ITEM_BUFFS[id]) then
                        out[#out + 1] = { icon = Items.Icon(id), title = name,
                            sub = off and L.QOL_IT_CAT_OFF or L.QOL_IT_CAT_BUILTIN,
                            right = ("#%d  ›  %s"):format(id, spellText(ns.ITEM_BUFFS[id])),
                            get = function() return not IM.Settings().hiddenBuffs[id] end,
                            set = function(v) IM.Settings().hiddenBuffs[id] = (not v) and true or nil end }
                    end
                end
            end
            return out
        end)
        catList.emptyText = L.QOL_IT_CAT_EMPTY
        cat:Edit(L.QOL_IT_CAT_SEARCH, function() return catQuery end, function(text)
            catQuery = text or ""
            catList.Rebuild()
            form:Layout()
        end, { live = true, placeholder = L.QOL_IT_CAT_SEARCH_PH })
        catList.itemsList = true
        lists.itCat = catList
        cat:Custom(catList, 40)
        lists.itCatAdd = cat:Edit(L.QOL_IT_CAT_ADD, function() return "" end, function(text)
            if text == "" then return end
            local id, err = IM.AddBuffEntry(text)
            if id then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "buffs" and L.QOL_IT_CAT_NEED_BUFF or L.QOL_IT_CAT_UNKNOWN) end
            catList.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_IT_CAT_ADD_PH, tip = L.QOL_IT_CAT_ADD_TIP })
        local function take(slot)
            local id, r = IM.TakeNewestBuff(slot)
            if id then ns.Print(L.QOL_IT_CAT_TAKEN:format(IM.EquippedName(slot) or ("#" .. id), tostring(r)))
            else ns.Print(L.QOL_IT_CAT_NO_BUFF) end
            catList.Rebuild()
            form:Refresh()
        end
        cat:Buttons({ { L.QOL_IT_CAT_TAKE13, function() take(13) end, width = 200, icon = "sparkles", tip = L.QOL_IT_CAT_TAKE_TIP },
            { L.QOL_IT_CAT_TAKE14, function() take(14) end, width = 200, icon = "sparkles", tip = L.QOL_IT_CAT_TAKE_TIP } })
        cat:Toggle(L.QOL_IT_CAT_SHOW_BUILTIN, function() return showBuiltin end, function(v) showBuiltin = v; catList.Rebuild(); form:Layout() end)
        catList.Rebuild()

        local auto = form:Section(L.QOL_IT_AUTO_HEAD)
        optionRows(auto, "auto", IM.Settings, up)
        auto:Note(L.QOL_IT_PRIO_HOW, { height = 30 })
        local function addTrinket(id, slot)
            if not IM.IsTrinket(id) then ns.Print(L.QOL_IT_NOT_TRINKET); return false end
            IM.AddPriority(id, slot)
            return true
        end
        -- the priority: top first, drag to sort, x removes, items from the bags can be dropped on it
        local prio = listFrame(form, function()
            local out = {}
            for i, id in ipairs(IM.Settings().priority) do
                local info = Items.Info(id)
                out[#out + 1] = { icon = Items.Icon(id), title = info and info.name or ("#" .. id),
                    sub = L.QOL_IT_IN_PRIO:format(i), link = info and info.link or ("item:" .. id), id = id,
                    hint = L.QOL_IT_PRIO_HINT,
                    remove = function() table.remove(IM.Settings().priority, i); ns.Fire("LG_QOL", "itemsPriority") end }
            end
            return out
        end, function(from, to) IM.MovePriority(from, to) end)
        prio.emptyText = L.QOL_IT_PRIORITY_EMPTY
        prio.itemsList = true
        prio.AcceptItems(function(id, _, slot) return addTrinket(id, slot) end)
        prio.onDropIn = function(d, slot) addTrinket(d.id, slot) end
        lists.itPrio = prio
        auto:Custom(prio, 40)
        -- your trinkets (worn and in the bags) that are not in the priority yet: click adds, drag puts it at a place
        local own = listFrame(form, function()
            local out = {}
            for _, it in ipairs(IM.OwnTrinkets()) do
                if not IM.InPriority(it.id) then
                    local info = Items.Info(it.id)
                    out[#out + 1] = { icon = it.icon or Items.Icon(it.id), title = info and info.name or ("#" .. it.id),
                        sub = it.worn and L.QOL_IT_WORN or L.QOL_IT_IN_BAGS, link = it.link, id = it.id,
                        hint = L.QOL_IT_OWN_HINT,
                        click = function() addTrinket(it.id) end }
                end
            end
            return out
        end)
        own.emptyText = L.QOL_IT_OWN_EMPTY
        own.itemsList = true
        own.dragTo = prio
        lists.itOwn = own
        auto:Note(Theme.HexColor("text", L.QOL_IT_OWN), { height = 14 })
        auto:Custom(own, 40)
        lists.itAdd = auto:Edit(L.QOL_IT_PRIO_ADD, function() return "" end, function(text)
            if text == "" then return end
            local r, err = IM.AddPriority(text)
            if r then ns.Print(L.QOL_ADDED:format(tostring(text)))
            else ns.Print(err == "exists" and L.QOL_IT_PRIO_EXISTS or L.QOL_IT_PRIO_UNKNOWN) end
            prio.Rebuild()
            form:Refresh()
        end, { placeholder = L.QOL_IT_PRIO_ADD_PH, tip = L.QOL_IT_PRIO_ADD_TIP })
        slotList.Rebuild()
        prio.Rebuild()
        own.Rebuild()
        form.built = true
    end)


    -- on / off of a helper from the list: the same switch as "On" in its settings
    local function onOff(settings, update)
        return function()
            local v = settings().enabled
            if v == nil then v = Q.DefaultOf(settings(), "enabled") end
            return v and true or false
        end, function(v)
            settings().enabled = v and true or false
            if update then ns.Safe(update) end
            for _, t in pairs(tabs) do if t:IsVisible() then t.Refresh() end end
        end
    end
    local DEFS = {
        { key = "items", title = L.QOL_TAB_IT, sub = L.QOL_SUB_IT, note = L.QOL_IT_NOTE, icon = "arrow-left-right", s = IM.Settings, up = function() IM.Update() end },
        { key = "need", title = L.QOL_TAB_NEED, sub = L.QOL_SUB_NEED, note = L.QOL_NEED_NOTE, icon = "gem", s = Need.Settings },
        { key = "ttk", title = L.QOL_TAB_TTK, sub = L.QOL_SUB_TTK, note = L.QOL_TTK_NOTE, icon = "timer", s = TTK.Settings, up = function() TTK.Update() end },
        { key = "mana", title = L.QOL_TAB_MANA, sub = L.QOL_SUB_MANA, note = L.QOL_MANA_NOTE, icon = "sparkles", s = Mana.Settings, up = function() Mana.Refresh() end },
        { key = "debuffs", title = L.QOL_TAB_DB, sub = L.QOL_SUB_DB, note = L.QOL_DB_NOTE, icon = "skull", s = DB.Settings, up = function() DB.Update() end },
        { key = "texts", title = L.QOL_TAB_TX, sub = L.QOL_SUB_TX, note = L.QOL_TX_NOTE, icon = "message-circle", s = TX.Settings, up = function() TX.ShowSamples() end },
        { key = "rf", title = L.QOL_TAB_RF, sub = L.QOL_SUB_RF, note = L.QOL_RF_NOTE, icon = "shield", s = RF.Settings, up = function() RF.Update() end },
        { key = "lava", title = L.QOL_TAB_LAVA, sub = L.QOL_SUB_LAVA, note = L.QOL_LAVA_NOTE, icon = "mountain", s = Lava.Settings, up = function() Lava.Refresh() end },
    }
    local byKey = {}
    for _, d in ipairs(DEFS) do
        d.get, d.set = onOff(d.s, d.up)
        byKey[d.key] = d
    end
    local bar = UI.SideTabs(railHolder, DEFS, function(key)
        local d = byKey[key]
        head.title:SetText(d and d.title or "")
        head.desc:SetText(d and d.note or "")
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        if key == "debuffs" and lists.debuffs then lists.debuffs.Rebuild() end
        if key == "need" and lists.need then lists.need.Rebuild() end
        if key == "texts" and lists.texts then lists.texts.Rebuild() end
        if key == "items" then
            if lists.itSlots then lists.itSlots.Rebuild() end
            if lists.itPrio then lists.itPrio.Rebuild() end
            if lists.itOwn then lists.itOwn.Rebuild() end
        end
        tabs[key].Refresh()
    end)
    bar:SetPoint("TOPLEFT", railHolder, "TOPLEFT")
    bar:SetPoint("BOTTOMRIGHT", railHolder, "BOTTOMRIGHT")
    page.rail = bar
    local function fitTabs() bar.Refresh() end
    bar:Select("items")
    for key, t in pairs(tabs) do t.form.reveal = function() bar:Select(key) end end
    page.ShowTab = function(key) if tabs[key] then bar:Select(key) end end
    ns.QoLPageTab = page.ShowTab

    -- shift-click an item or spell into the boxes
    for _, box in ipairs({ lists.needAdd, lists.dbAdd, lists.itAdd }) do UI.AcceptLinks(box) end

    ns.On("LG_QOL", function(_, key)
        if key == "need" and lists.need then lists.need.Rebuild() end
        if key == "itemsPriority" and lists.itPrio then lists.itPrio.Rebuild() end
        if key == "itemsPriority" and lists.itOwn then lists.itOwn.Rebuild() end
        if key == "itemsView" and lists.itSlots and bar.current == "items" then lists.itSlots.Rebuild() end
        local t = tabs[bar.current]
        if t and t:IsVisible() then t.Refresh() end
    end)
    ns.On("GET_ITEM_INFO_RECEIVED", function()
        if lists.need then ns.Debounce("qol-need-list", 0.5, lists.need.Rebuild) end
        if lists.itCat then ns.Debounce("qol-itcat-list", 0.5, lists.itCat.Rebuild) end
        if lists.itPrio then ns.Debounce("qol-itprio-list", 0.5, lists.itPrio.Rebuild) end
    end)
    -- your trinkets follow the bags and what you wear (only while the tab is open)
    local function ownChanged()
        if lists.itOwn and bar.current == "items" and lists.itOwn:IsVisible() then
            ns.Debounce("qol-itown-list", 0.3, lists.itOwn.Rebuild)
        end
    end
    ns.On("BAG_UPDATE_DELAYED", ownChanged)
    ns.On("PLAYER_EQUIPMENT_CHANGED", ownChanged)
    page.Search = function(text)
        page.query = text
        return UI.TabSearch(bar, tabs, text)
    end
    page.OnShow = function() fitTabs(); tabs[bar.current].Refresh() end
end, { section = "raid", icon = "zap", new = "1.1.3" })
