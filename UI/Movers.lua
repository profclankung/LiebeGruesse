-- "Move elements" mode: screen grid, snapping and a small control bar.
-- Movable elements call Movers.Snap(frame) after dragging; the position is
-- returned as { point, relPoint, x, y } relative to UIParent.
-- Holding Alt while dropping an element skips the grid snapping.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Movers = {}
ns.Movers = Movers
local controls = {}   -- [key] = { control strips of that element } (Movers.Controls)

-- Alt held: free placement, no snapping
-- Shift: move freely (no snapping) and grab elements outside unlock mode
function Movers.FreeKey() return IsShiftKeyDown and IsShiftKeyDown() and true or false end

local function settings()
    local s = ns.Database.Settings()
    s.movers = s.movers or {}
    local m = s.movers
    if m.grid == nil then m.grid = true end
    if m.snap == nil then m.snap = true end
    -- faint previews in the placeholders: off unless switched on in the unlock bar (Ben)
    if m.previews == nil then m.previews = false end
    -- magnet: edges and centres of other elements (ours and the UI addon's) pull a dropped element
    if m.magnet == nil then m.magnet = true end
    m.size = m.size or 16
    return m
end
Movers.Settings = settings

---------------------------------------------------------------------------
-- Grid overlay
---------------------------------------------------------------------------
local grid
local function drawGrid()
    if not grid then
        grid = CreateFrame("Frame", nil, UIParent)
        grid:SetAllPoints(UIParent)
        grid:SetFrameStrata("BACKGROUND")
        grid:EnableMouse(false)
        grid.lines = {}
        -- the screen dims a little while unlock mode is on
        grid.dim = grid:CreateTexture(nil, "BACKGROUND", nil, -8)
        grid.dim:SetAllPoints()
        grid.dim:SetColorTexture(0.030, 0.023, 0.018, 0.2)
    end
    for _, l in ipairs(grid.lines) do l:Hide() end
    local size = settings().size
    local w, h = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
    local n = 0
    local function line(vertical, offset, center)
        n = n + 1
        local t = grid.lines[n]
        if not t then t = grid:CreateTexture(nil, "BACKGROUND"); grid.lines[n] = t end
        t:ClearAllPoints()
        -- the UI addon's grid: lines in the accent colour, the centre lines a little stronger
        local r, g, b = Theme.Color("accent")
        t:SetColorTexture(r, g, b, center and 0.3 or 0.15)
        if vertical then
            t:SetPoint("TOP", grid, "TOP", offset, 0)
            t:SetPoint("BOTTOM", grid, "BOTTOM", offset, 0)
            ns.UI.Hair(t, "v")
        else
            t:SetPoint("LEFT", grid, "LEFT", 0, offset)
            t:SetPoint("RIGHT", grid, "RIGHT", 0, offset)
            ns.UI.Hair(t)
        end
        t:Show()
    end
    -- lines start at the screen centre so the middle is always on the grid
    for x = 0, w / 2, size do
        line(true, x, x == 0)
        if x > 0 then line(true, -x) end
    end
    for y = 0, h / 2, size do
        line(false, y, y == 0)
        if y > 0 then line(false, -y) end
    end
end

---------------------------------------------------------------------------
-- Control bar (grid on/off, size, snap, done)
---------------------------------------------------------------------------
local bar
-- the UI addon's unlock bar: a dark band across the top of the screen with
-- slanted ends and an accent line, the guild crest hanging in the middle;
-- left of it Exit and the switches (icon, name, state), right of it the grid
-- size, reset, info and Done
local BAR_H, END_W = 58, 64
local function barToggle(parent, icon, name, value, onClick, labelLeft)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(28)
    b.icon = UI.Icon(b, icon, 22, nil, "ARTWORK")
    b.icon:SetVertexColor(1, 1, 1)
    b.text = UI.Text(b, 10, "text", labelLeft and "RIGHT" or "LEFT", "OUTLINE")
    b.text:SetTextColor(1, 1, 1)
    b.text:SetWordWrap(true)
    b.measure = UI.Text(b, 10, "text", nil, "OUTLINE")
    b.measure:Hide()
    b.text:SetSpacing(1)
    if labelLeft then
        b.icon:SetPoint("RIGHT", 0, 0)
        b.text:SetPoint("RIGHT", b.icon, "LEFT", -5, 0)
    else
        b.icon:SetPoint("LEFT", 0, 0)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
    end
    function b:Refresh()
        local v, on = value()
        self.text:SetText(name .. "\n" .. v)
        self.on = on ~= false
        -- the wider of both lines (a two-line text measures as one long line)
        self.measure:SetText(name)
        local w1 = self.measure:GetStringWidth() or 40
        self.measure:SetText(v)
        local w = math.max(w1, self.measure:GetStringWidth() or 0, 30) + 2
        self.text:SetWidth(w)
        self:SetWidth(w + 5 + 22)
        local a = self:IsMouseOver() and 0.9 or (self.on and 0.6 or 0.3)
        self.icon:SetAlpha(a); self.text:SetAlpha(a)
    end
    b:SetScript("OnEnter", function(self)
        self.icon:SetAlpha(0.9); self.text:SetAlpha(0.9)
        if self.tip then UI.Tooltip(self, name, { self.tip }) end
    end)
    b:SetScript("OnLeave", function(self) self:Refresh(); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self) ns.Safe(onClick); self:Refresh(); if bar and bar.Fit then bar.Fit() end end)
    return b
end

local function buildBar()
    bar = CreateFrame("Frame", "LiebeGruesseUnlockBar", UIParent)
    bar:SetFrameStrata("FULLSCREEN_DIALOG")
    bar:SetFrameLevel(50)
    bar:SetSize(math.min(1144, (UIParent:GetWidth() or 1400) - 20), 120)
    bar:SetPoint("TOP", UIParent, "TOP", 0, 0)
    bar:EnableMouse(false)
    bar:Hide()
    local band = CreateFrame("Frame", nil, bar)
    band:SetPoint("TOPLEFT"); band:SetPoint("TOPRIGHT")
    band:SetHeight(BAR_H)
    band:EnableMouse(true)
    bar.band = band
    -- dark band 0.8 with slanted ends and an accent line along its lower edge
    local function endPiece(right)
        local fill = UI.Shape(band:CreateTexture(nil, "BACKGROUND"), "unlock-end-fill")
        fill:SetSize(END_W, END_W)
        fill:SetVertexColor(0, 0, 0, 0.8)
        local edge = UI.Shape(band:CreateTexture(nil, "BORDER"), "unlock-end-edge")
        edge:SetSize(END_W, END_W)
        if right then
            fill:SetTexCoord(1, 0, 0, 1); edge:SetTexCoord(1, 0, 0, 1)
            fill:SetPoint("TOPRIGHT"); edge:SetPoint("TOPRIGHT")
        else
            fill:SetPoint("TOPLEFT"); edge:SetPoint("TOPLEFT")
        end
        return edge
    end
    local edgeL, edgeR = endPiece(false), endPiece(true)
    local mid = band:CreateTexture(nil, "BACKGROUND")
    mid:SetColorTexture(0, 0, 0, 0.8)
    mid:SetPoint("TOPLEFT", END_W, 0); mid:SetPoint("BOTTOMRIGHT", -END_W, 1)
    local line = band:CreateTexture(nil, "BORDER")
    ns.UI.Hair(line)
    line:SetPoint("BOTTOMLEFT", END_W - 6, 0); line:SetPoint("BOTTOMRIGHT", -(END_W - 6), 0)
    local function accent()
        local r, g, b = Theme.Color("accent")
        edgeL:SetVertexColor(r, g, b, 1); edgeR:SetVertexColor(r, g, b, 1)
        line:SetColorTexture(r, g, b, 1)
    end
    accent()
    Theme.OnApply(accent)
    -- the crest hangs in the middle, over the lower edge
    -- (own frame above the band, so the band does not cover it)
    local crestHit = CreateFrame("Frame", nil, bar)
    crestHit:SetSize(100, 100)
    crestHit:SetPoint("TOP", bar, "TOP", 0, -4)
    crestHit:EnableMouse(true)
    crestHit:SetFrameLevel(band:GetFrameLevel() + 10)
    local crest = crestHit:CreateTexture(nil, "ARTWORK")
    crest:SetTexture("Interface\\AddOns\\LiebeGruesse\\Media\\logo")
    crest:SetAllPoints()
    crest:SetAlpha(0.92)
    bar.crest = crest

    local function on(v) return v and L.MOVE_ON or L.MOVE_OFF, v and true or false end
    local s = settings
    local previews = barToggle(band, "eye", L.MOVE_PREVIEWS, function() return on(s().previews) end, function()
        s().previews = not s().previews
        Movers.Refresh()
        if Movers.active then
            if ns.Cooldowns and ns.Cooldowns.SetPreview then ns.Cooldowns.SetPreview(s().previews) end
            ns.Fire("LG_MOVERS", true)
            ns.Fire("LG_COOLDOWNS")
        end
    end, true)
    previews.tip = L.MOVE_PREVIEWS_TIP
    local gridT = barToggle(band, "grid-3x3", L.MOVE_GRID_LINES, function() return on(s().grid) end,
        function() s().grid = not s().grid; Movers.Refresh() end, true)
    local snap = barToggle(band, "scan", L.MOVE_SNAP_GRID, function() return on(s().snap) end,
        function() s().snap = not s().snap end, true)
    snap.tip = L.MOVE_SNAP_TIP
    local magnet = barToggle(band, "magnet", L.MOVE_MAGNET, function() return on(s().magnet) end, function()
        s().magnet = not s().magnet
        if not s().magnet then Movers.HideGuides() end
    end, true)
    magnet.tip = L.MOVE_MAGNET_TIP
    local euiT = barToggle(band, "layout-grid", L.MOVE_EUI, function() return on(s().euiShow) end, function()
        s().euiShow = not s().euiShow
        Movers.UpdateEUI()
    end, true)
    euiT.tip = L.MOVE_EUI_TIP
    local sizeT = barToggle(band, "ruler", L.MOVE_GRID_SIZE, function() return (s().size or 16) .. " px", true end, function()
        local nextSize = { [8] = 16, [16] = 32, [32] = 8 }
        s().size = nextSize[s().size or 16] or 16
        Movers.Refresh()
    end)
    sizeT.tip = L.MOVE_GRID_SIZE_TIP
    local reset = barToggle(band, "rotate-ccw", L.MOVE_RESET_ALL, function() return L.MOVE_POSITIONS, true end, function()
        Movers.ResetAll()
        if ns.CooldownBars then for _, key in ipairs(ns.CooldownBars.Keys()) do ns.CooldownBars.ResetPosition(key) end end
    end)
    local info = CreateFrame("Button", nil, band)
    info:SetSize(20, 20)
    info.icon = UI.Icon(info, "info", 20)
    info.icon:SetVertexColor(1, 1, 1); info.icon:SetAlpha(0.6)
    info.icon:SetAllPoints()
    info:SetScript("OnEnter", function(self)
        self.icon:SetAlpha(0.9)
        UI.Tooltip(self, L.MOVE_ELEMENTS, { L.MOVE_HINT_BAR, Theme.HexColor("accent", "Shift") .. "  " .. L.MOVE_ALT_HINT })
    end)
    info:SetScript("OnLeave", function(self) self.icon:SetAlpha(0.6); GameTooltip:Hide() end)

    local exit = UI.Button(band, L.MOVE_DISCARD, 60, 26, function() Movers.Discard(); ns.Window.ToggleMovers() end)
    exit.tip, exit.tipLines = L.MOVE_DISCARD, { L.MOVE_DISCARD_TIP }
    local done = UI.AccentButton(UI.Button(band, L.MOVE_DONE, 90, 26, function() ns.Window.ToggleMovers() end))
    done.tip, done.tipLines = L.MOVE_DONE, { L.MOVE_DONE_TIP }
    exit:SetPoint("LEFT", band, "TOPLEFT", 85, -BAR_H / 2 + 1)
    done:SetPoint("RIGHT", band, "TOPRIGHT", -85, -BAR_H / 2 + 1)
    -- left chain ends next to the crest, right chain starts next to it
    local left, right = { magnet, snap, gridT, previews }, { sizeT, reset, info }
    -- the UI addon's elements: a switch only when it is installed
    if Movers.HasEUI() then table.insert(right, 1, euiT) else euiT:Hide() end
    local y = -BAR_H / 2 + 1
    local function place(t, i, list, side)
        t:ClearAllPoints()
        if i == 1 then
            if side == "left" then t:SetPoint("RIGHT", band, "TOP", -66, y) else t:SetPoint("LEFT", band, "TOP", 62, y) end
        else
            local prev = list[i - 1]
            if side == "left" then t:SetPoint("RIGHT", prev, "LEFT", -20, 0) else t:SetPoint("LEFT", prev, "RIGHT", 20, 0) end
        end
    end
    for i, t in ipairs(left) do place(t, i, left, "left") end
    for i, t in ipairs(right) do place(t, i, right, "right") end
    bar.checks = { previews, gridT, snap, magnet, sizeT, reset, euiT }
    -- the band is as wide as its contents need (both halves from the crest
    -- outwards: switches, gap, Exit / Done, inset), at least 1144, at most the screen
    function bar.Fit()
        local function chain(list)
            local w = 0
            for i, t in ipairs(list) do w = w + (t:GetWidth() or 0) + (i > 1 and 20 or 0) end
            return w
        end
        local half = math.max(66 + chain(left) + 24 + 60 + 70, 62 + chain(right) + 24 + 90 + 70)
        local want = math.max(1144, half * 2)
        local room = (UIParent:GetWidth() or want) - 10
        bar:SetWidth(math.min(want, room))
        local inset = want > room and math.max(40, 85 - (want - room) / 2) or 85
        exit:ClearAllPoints(); exit:SetPoint("LEFT", band, "TOPLEFT", inset, -BAR_H / 2 + 1)
        done:ClearAllPoints(); done:SetPoint("RIGHT", band, "TOPRIGHT", -inset, -BAR_H / 2 + 1)
        -- the switches spread evenly between Exit and the crest, and between the crest and Done
        local W = bar:GetWidth() or want
        local function spread(list, x0, x1)
            local total = 0
            for _, t in ipairs(list) do total = total + (t:GetWidth() or 0) end
            local gap = math.max(14, (x1 - x0 - total) / (#list + 1))
            local x = x0 + gap
            for _, t in ipairs(list) do
                t:ClearAllPoints()
                t:SetPoint("LEFT", band, "TOPLEFT", x, -BAR_H / 2 + 1)
                x = x + (t:GetWidth() or 0) + gap
            end
        end
        spread({ previews, gridT, snap, magnet }, inset + 60, W / 2 - 56)
        spread(right, W / 2 + 56, W - inset - 90)
    end

    -- the picked element and its keys: a line under the crest
    bar.hint = UI.Text(bar, 11, "text", "CENTER", "OUTLINE")
    bar.hint:SetPoint("TOP", crest, "BOTTOM", 0, -4)
    bar.hint:SetAlpha(0.85)
    bar.alt = bar.hint

    -- the band slides down from above the screen and fades in
    function bar.Enter()
        local Motion = UI.Motion
        local dur = Motion and Motion.Time("open")
        if not dur then return end
        Motion.Tween(bar, "enter", 0, 1, dur * 2, function(f, v, last)
            f:ClearAllPoints()
            f:SetPoint("TOP", UIParent, "TOP", 0, last and 0 or (1 - v) * 130)
            f:SetAlpha(last and 1 or v)
        end, nil, Motion.Ease())
    end

    -- arrow keys move the picked element (Shift: one grid step)
    bar:EnableKeyboard(true)
    bar:SetScript("OnKeyDown", function(self, key)
        local o = Movers.selected
        local dx = (key == "LEFT" and -1) or (key == "RIGHT" and 1) or 0
        local dy = (key == "DOWN" and -1) or (key == "UP" and 1) or 0
        local handled = o and o:IsShown() and (dx ~= 0 or dy ~= 0)
        -- Escape: cancel the pick, else let go of the picked one, else save and leave
        local leave = false
        if key == "ESCAPE" then
            handled = true
            if Movers.picking then Movers.CancelPick()
            elseif o then Movers.Select(nil); o = nil
            else leave = true end
        end
        if not InCombatLockdown() and self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, not handled) end
        if handled and o and o.nudge and (dx ~= 0 or dy ~= 0) then
            local step = IsShiftKeyDown() and settings().size or 1
            o.nudge(dx * step, dy * step)
        end
        if leave then ns.After(0, function() if Movers.active then ns.Window.ToggleMovers() end end) end
    end)
end

function Movers.UpdateHint()
    if not bar then return end
    local o = Movers.selected
    if Movers.picking then
        local a = Movers.anchors[Movers.picking]
        bar.hint:SetText(Theme.HexColor("accent", a and a.label or "") .. "  " .. L.MOVE_PICK_HINT)
    elseif o and o:IsShown() then
        bar.hint:SetText(Theme.HexColor("accent", o.labelText or "") .. "  " .. L.MOVE_HINT_PICKED)
    else
        bar.hint:SetText("")
    end
end

function Movers.Refresh()
    local active = Movers.active
    if active and not bar then buildBar() end
    if bar then
        local was = bar:IsShown()
        bar:SetShown(active)
        if active and not was then bar.Enter() end
        if active then
            for _, c in ipairs(bar.checks) do c:Refresh() end
            if bar.Fit then bar.Fit() end
        end
        if not active then Movers.selected = nil end
        Movers.UpdateHint()
    end
    if active and settings().grid then
        local was = grid and grid:IsShown()
        drawGrid(); grid:Show()
        if not was and ns.UI.Motion then ns.UI.Motion.FadeIn(grid, "open") end
    elseif grid then grid:Hide() end
end

-- Unlock mode with "Previews" on: elements show their sample content (cooldown
-- displays, run timer, quick actions …). Off: only the placeholders show.
function Movers.ShowSamples()
    return Movers.active == true and settings().previews == true
end

function Movers.SetActive(on)
    if on and not Movers.active then Movers.Snapshot() end
    if not on then Movers.picking = nil end
    Movers.active = on and true or false
    if Movers.active then Movers.guideWatch:Show() else Movers.HideGuides() end
    Movers.Refresh()
    ns.Fire("LG_MOVERS", Movers.active)
end

---------------------------------------------------------------------------
-- Magnet (like the UI addon's unlock mode): a dropped element is pulled to
-- the nearest other element – left / centre / right against left / centre /
-- right, the same for top / middle / bottom – when an edge pair is closer
-- than MAGNET px. Targets: our placeholders (and the shown elements outside
-- unlock mode), frames handed to Movers.SnapTarget and every shown element
-- of an installed the UI addon (its unlock registry, else its frame names).
-- While a placeholder is dragged, accent guide lines show where it snaps.
---------------------------------------------------------------------------
local MAGNET = 8
local overlays = setmetatable({}, { __mode = "k" })   -- every placeholder (NewOverlay)
local extraTargets = setmetatable({}, { __mode = "k" })
function Movers.SnapTarget(frame, label) if frame then extraTargets[frame] = label or true end end

-- the UI addon frames by name, when its registry can't be read
local EUI_FRAMES = {
    "EllesmereUIUnitFrames_Player", "EllesmereUIUnitFrames_Target", "EllesmereUIUnitFrames_Focus",
    "EllesmereUIUnitFrames_Pet", "EllesmereUIUnitFrames_TargetTarget", "EllesmereUIUnitFrames_FocusTarget",
    "EllesmereUIUnitFrames_Boss1", "EllesmereUIRaidFrameContainer", "ERF_PlayerGroup",
    "EllesmereUIResourceBarsFrame", "ERB_SecondaryFrame", "ERB_CastBarFrame", "ERB_GCDBarFrame", "ERB_TotemBarFrame",
    "EABBar_MainBar", "EABBar_Bar2", "EABBar_Bar3", "EABBar_Bar4", "EABBar_Bar5", "EABBar_Bar6", "EABBar_Bar7",
    "EABBar_Bar8", "EABBar_StanceBar", "EABBar_PetBar", "ECME_CDMBar_cooldowns", "ECME_CDMBar_utility",
    "ECME_CDMBar_buffs", "EllesmereUIDMFrame1", "EllesmereUIDMFrame2", "EllesmereUIMicroMenu",
}

-- a frame's rect in UIParent units (nil while it has none or the game keeps it secret)
local function rectOf(f)
    if not f or not f.GetLeft then return nil end
    local ok, l, r, t, b = pcall(function() return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom() end)
    if not ok then return nil end
    l, r, t, b = tonumber(l), tonumber(r), tonumber(t), tonumber(b)
    if not (l and r and t and b) or r - l < 2 or t - b < 2 then return nil end
    local okS, es = pcall(f.GetEffectiveScale, f)
    local ratio = ((okS and tonumber(es)) or 1) / (UIParent:GetEffectiveScale() or 1)
    return { l = l * ratio, r = r * ratio, t = t * ratio, b = b * ratio }
end
Movers.RectOf = rectOf

local function shown(f)
    local ok, v = pcall(f.IsVisible, f)
    return ok and v and (f:GetAlpha() or 0) > 0.05
end

local function eachTarget(moving, fn)
    local seen = {}
    local function add(f, label)
        if not f or seen[f] or f == moving or not shown(f) then return end
        if f.GetParent and f:GetParent() == moving then return end
        -- frames hung on the moving one move with it (an element on its anchor)
        local okP, _, rel = pcall(f.GetPoint, f, 1)
        if okP and rel == moving then return end
        seen[f] = true
        local rect = rectOf(f)
        if rect then rect.frame, rect.label = f, label; fn(rect) end
    end
    for o in pairs(overlays) do
        if o:IsShown() then add(o, o.labelText) end
    end
    if not Movers.active then
        for _, a in pairs(Movers.anchors) do
            for _, f in ipairs(a.frames or {}) do add(f, a.label) end
        end
    end
    for f, label in pairs(extraTargets) do add(f, type(label) == "string" and label or nil) end
    -- the UI addon: its unlock registry (getFrame per element), else the known names
    local eui = _G.EllesmereUI
    local reg = eui and type(eui._unlockRegisteredElements) == "table" and eui._unlockRegisteredElements
    if reg then
        for key, elem in pairs(reg) do
            if type(elem) == "table" and type(elem.getFrame) == "function" then
                local hidden = false
                if type(elem.isHidden) == "function" then
                    local ok, v = pcall(elem.isHidden, key); hidden = ok and v
                end
                if not hidden then
                    local ok, f = pcall(elem.getFrame, key)
                    if ok and type(f) == "table" then add(f, type(elem.label) == "string" and elem.label or nil) end
                end
            end
        end
    elseif eui then
        for _, name in ipairs(EUI_FRAMES) do add(_G[name], nil) end
    end
end

-- the pull for a rect: dx, dy (nil per axis without a pull) and the guide spots.
-- The screen's centre lines pull too (an element's centre or edge onto them).
function Movers.Magnet(moving, rect)
    local cx, cy = (rect.l + rect.r) / 2, (rect.t + rect.b) / 2
    local function pick(mine, theirs, d, at)
        for _, m in ipairs(mine) do
            for _, t in ipairs(theirs) do
                local diff = t - m
                if math.abs(diff) < MAGNET and (not d or math.abs(diff) < math.abs(d)) then d, at = diff, t end
            end
        end
        return d, at
    end
    local best, bestD
    eachTarget(moving, function(o)
        local gx = rect.r < o.l and o.l - rect.r or (rect.l > o.r and rect.l - o.r or 0)
        local gy = rect.b > o.t and rect.b - o.t or (rect.t < o.b and o.b - rect.t or 0)
        local d = gx * gx + gy * gy
        if not bestD or d < bestD then best, bestD = o, d end
    end)
    if best and bestD > (MAGNET * 6) ^ 2 then best = nil end
    local dx, gx, dy, gy
    if best then
        local ocx, ocy = (best.l + best.r) / 2, (best.t + best.b) / 2
        dx, gx = pick({ rect.l, cx, rect.r }, { best.l, ocx, best.r })
        dy, gy = pick({ rect.t, cy, rect.b }, { best.t, ocy, best.b })
    end
    -- the screen's centre lines (UIParent units), closer pull wins
    local sx, sy = (UIParent:GetWidth() or 0) / 2, (UIParent:GetHeight() or 0) / 2
    local cdx, cgx = pick({ rect.l, cx, rect.r }, { sx })
    local cdy, cgy = pick({ rect.t, cy, rect.b }, { sy })
    local screenX = cdx and (not dx or math.abs(cdx) <= math.abs(dx))
    local screenY = cdy and (not dy or math.abs(cdy) <= math.abs(dy))
    if screenX then dx, gx = cdx, cgx end
    if screenY then dy, gy = cdy, cgy end
    if not dx and not dy then return nil end
    -- the outline goes round the element only while it pulls
    local target = best and ((dx and not screenX) or (dy and not screenY)) and best or nil
    return { dx = dx, dy = dy, guideX = gx, guideY = gy, target = target }
end

-- guide lines and the target's outline while a placeholder is dragged
local guides
local function guideFrame()
    if guides then return guides end
    guides = CreateFrame("Frame", nil, UIParent)
    guides:SetAllPoints(UIParent)
    guides:SetFrameStrata("FULLSCREEN")
    guides.v = guides:CreateTexture(nil, "OVERLAY"); guides.v:SetTexture(Theme.WHITE); ns.UI.Hair(guides.v, "v")
    guides.h = guides:CreateTexture(nil, "OVERLAY"); guides.h:SetTexture(Theme.WHITE); ns.UI.Hair(guides.h)
    guides.box = CreateFrame("Frame", nil, guides, "BackdropTemplate")
    guides.box:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = 1 })
    guides:Hide()
    return guides
end
local function showGuides(snap)
    local g = guideFrame()
    if not snap then g:Hide(); return end
    local r, gg, b = Theme.Color("accent")
    local scale = UIParent:GetEffectiveScale() / (g:GetEffectiveScale() or 1)
    g.v:SetVertexColor(r, gg, b, 0.7); g.h:SetVertexColor(r, gg, b, 0.7)
    g.v:SetShown(snap.guideX ~= nil); g.h:SetShown(snap.guideY ~= nil)
    if snap.guideX then
        g.v:ClearAllPoints()
        g.v:SetPoint("TOP", g, "TOPLEFT", snap.guideX * scale, 0)
        g.v:SetPoint("BOTTOM", g, "BOTTOMLEFT", snap.guideX * scale, 0)
    end
    if snap.guideY then
        g.h:ClearAllPoints()
        g.h:SetPoint("LEFT", g, "BOTTOMLEFT", 0, snap.guideY * scale)
        g.h:SetPoint("RIGHT", g, "BOTTOMRIGHT", 0, snap.guideY * scale)
    end
    local t = snap.target
    g.box:SetShown(t ~= nil)
    if t then
        g.box:ClearAllPoints()
        g.box:SetPoint("TOPLEFT", g, "BOTTOMLEFT", t.l * scale - 1, t.t * scale + 1)
        g.box:SetPoint("BOTTOMRIGHT", g, "BOTTOMLEFT", t.r * scale + 1, t.b * scale - 1)
        g.box:SetBackdropBorderColor(1, 1, 1, 0.5 + 0.4 * math.sin(GetTime() * 9))
    end
    g:Show()
end
function Movers.HideGuides() if guides then guides:Hide() end end

-- while unlock mode is on and the left button is down, the picked
-- placeholder shows where it would snap (10 checks a second at most)
local guideWatch = CreateFrame("Frame")
guideWatch:Hide()
ns.OnUpdate(guideWatch, "Movers.lua:488", function(self, elapsed)
    self.acc = (self.acc or 0) + elapsed
    if self.acc < 0.03 then return end
    self.acc = 0
    local o = Movers.selected
    local s = settings()
    if not Movers.active or not o or not o:IsShown() or not s.magnet or Movers.FreeKey()
        or not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then
        Movers.HideGuides()
        if not Movers.active then self:Hide() end
        return
    end
    local moving = o:GetParent()
    local rect = rectOf(moving)
    showGuides(rect and Movers.Magnet(moving, rect) or nil)
end)
Movers.guideWatch = guideWatch

---------------------------------------------------------------------------
-- Snapping: re-anchors the frame TOPLEFT to UIParent BOTTOMLEFT – pulled to
-- a nearby element (magnet) or else on the grid
---------------------------------------------------------------------------
-- What is really on screen of an anchor: x1, y1, x2, y2 from the placeholder's top left
-- (UIParent units, down is negative). The placeholder has a fixed size; without this a
-- smaller element stops short of the screen's edge. No numbers: the placeholder itself.
function Movers.SetVisible(key, x1, y1, x2, y2)
    local a = Movers.anchors and Movers.anchors[key]
    if not a or not a.holder.SetClampRectInsets then return end
    local h = a.holder
    h.lgVisible = x1 and { x1, y1, x2, y2 } or nil
    if x1 then h:SetClampRectInsets(x1, x2 - (h:GetWidth() or 0), y1, y2 + (h:GetHeight() or 0))
    else h:SetClampRectInsets(0, 0, 0, 0) end
end
local function visibleRect(f)
    local r, v = rectOf(f), f.lgVisible
    if not r or not v then return r end
    return { l = r.l + v[1], r = r.l + v[3], t = r.t + v[2], b = r.t + v[4] }
end
-- close to the screen's edge: flush with it
local EDGE = 10
-- (x0, y0: where it was dropped – the edge wins over the pull of a neighbour)
local function toEdge(f, x, y, x0, y0)
    local v = f.lgVisible
    if not v then return x, y end
    local W, H = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local function near(at, now, was) return math.abs(at - now) < EDGE or math.abs(at - was) < EDGE end
    if near(-v[1], x, x0) then x = -v[1] elseif near(W - v[3], x, x0) then x = W - v[3] end
    if near(-v[4], y, y0) then y = -v[4] elseif near(H - v[2], y, y0) then y = H - v[2] end
    return x, y
end

function Movers.Snap(f, noSnap)
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not top then
        local point, _, rel, x, y = f:GetPoint()
        return { point, rel, x, y }
    end
    Movers.HideGuides()
    local ratio = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local x, y = left * ratio, top * ratio
    local s = settings()
    local free = noSnap or Movers.FreeKey()
    local seen = visibleRect(f)
    local pull = not free and s.magnet and seen and Movers.Magnet(f, seen) or nil
    if s.snap and not free then
        -- snap relative to the screen centre (the grid's origin)
        local cx, cy = (UIParent:GetWidth() or 0) / 2, (UIParent:GetHeight() or 0) / 2
        if not (pull and pull.dx) then x = cx + math.floor((x - cx) / s.size + 0.5) * s.size end
        if not (pull and pull.dy) then y = cy + math.floor((y - cy) / s.size + 0.5) * s.size end
    end
    if pull then
        x = x + (pull.dx or 0)
        y = y + (pull.dy or 0)
    end
    x, y = toEdge(f, x, y, left * ratio, top * ratio)
    x, y = x / ratio, y / ratio
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    return { "TOPLEFT", "BOTTOMLEFT", x, y }
end

---------------------------------------------------------------------------
-- Anchors for everything else on screen (popups, toasts, windows).
--   local holder = Movers.Anchor(key, label, { point, relPoint, x, y }, w, h)
--   Movers.Attach(key, frame)   frame follows the holder (TOPLEFT to TOPLEFT);
--                               dragging the frame itself also saves the spot.
-- In unlock mode every anchor shows a labelled placeholder that can be dragged
-- even when the real element is hidden; right-click resets it.
-- opts.placeholder = false: no placeholder in unlock mode (popups that are
-- dragged where they appear); the spot and the scale are kept all the same.
---------------------------------------------------------------------------
local anchors, order = {}, {}
Movers.anchors = anchors
-- Alt + drag (see below): which holder belongs to which anchor, and the frames
-- that belong to a movable element (their tooltips get the "Alt + drag" line)
local holderKeys = {}
local altOwners = setmetatable({}, { __mode = "k" })

local function positions()
    local m = settings()
    m.pos = m.pos or {}
    return m.pos
end

---------------------------------------------------------------------------
-- Anchoring (like the UI addon's "Anchor"): an element hangs on a side of
-- another one – ours, a cooldown display or an element of the UI addon – and
-- moves with it. links[key] = { to = "a:<key>" | "cd:<key>" | "eui:<key>",
-- side = "LEFT" | "RIGHT" | "TOP" | "BOTTOM", x, y } (offset from that side).
---------------------------------------------------------------------------
local function links()
    local m = settings()
    m.links = m.links or {}
    return m.links
end
Movers.Links = links

-- the UI addon's unlock registry (nil without it)
local function euiRegistry()
    local eui = _G.EllesmereUI
    return eui and type(eui._unlockRegisteredElements) == "table" and eui._unlockRegisteredElements or nil
end
local function euiFrame(key)
    local reg = euiRegistry()
    local elem = reg and reg[key]
    if type(elem) ~= "table" or type(elem.getFrame) ~= "function" then return nil end
    local ok, f = pcall(elem.getFrame, key)
    return ok and type(f) == "table" and f.GetLeft and f or nil
end
Movers.EUIRegistry, Movers.EUIFrame = euiRegistry, euiFrame

-- side → child point, target point (the child sits outside that side, top / left edges aligned)
local SIDE_POINTS = { RIGHT = { "TOPLEFT", "TOPRIGHT" }, LEFT = { "TOPRIGHT", "TOPLEFT" },
    TOP = { "BOTTOMLEFT", "TOPLEFT" }, BOTTOM = { "TOPLEFT", "BOTTOMLEFT" } }
Movers.SIDE_POINTS = SIDE_POINTS

local function targetFrame(to)
    if type(to) ~= "string" then return nil end
    local kind, key = to:match("^(%a+):(.+)$")
    if kind == "a" then return anchors[key] and anchors[key].holder end
    if kind == "cd" then return _G["LiebeGruesseCD_" .. key] end
    if kind == "eui" then return euiFrame(key) end
end
Movers.TargetFrame = targetFrame

-- would hanging key on `to` close a circle?
local function circular(key, to)
    local seen = {}
    while type(to) == "string" and to:sub(1, 2) == "a:" do
        local k = to:sub(3)
        if k == key or seen[k] then return true end
        seen[k] = true
        to = links()[k] and links()[k].to
    end
    return false
end
Movers.Circular = circular

local function placeHolder(a)
    a.holder:ClearAllPoints()
    local l = links()[a.key]
    local target = l and not circular(a.key, l.to) and targetFrame(l.to)
    local sp = l and SIDE_POINTS[l.side]
    if target and sp then
        a.holder:SetPoint(sp[1], target, sp[2], l.x or 0, l.y or 0)
        return
    end
    local p = positions()[a.key] or a.default
    a.holder:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

-- after a drag of a hung element: the new spot as offset from the target's side
local function relink(a)
    local l = links()[a.key]
    local target = l and targetFrame(l.to)
    local sp = l and SIDE_POINTS[l.side]
    if not (target and sp) then return false end
    local function at(f, point)
        local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        local x = point:find("LEFT") and f:GetLeft() or f:GetRight()
        local y = point:find("TOP") and f:GetTop() or f:GetBottom()
        if not x or not y then return nil end
        return x * k, y * k
    end
    local cx, cy = at(a.holder, sp[1])
    local tx, ty = at(target, sp[2])
    if not (cx and tx) then return false end
    l.x, l.y = math.floor(cx - tx + 0.5), math.floor(cy - ty + 0.5)
    placeHolder(a)
    return true
end

---------------------------------------------------------------------------
-- Faint previews in the placeholders. Built once (on the first unlock) from
-- plain textures, shown only in unlock mode and only while the element itself
-- is not on screen (elements that draw their own sample keep theirs).
--   opts.preview = function(kit, holder) … end   (false = none; nil = sample bars)
-- kit.frame is the preview frame; kit:Rect / :Head / :Rows / :Icon / :Text /
-- :Button draw sample parts (x, y from the top left; w = nil stretches).
---------------------------------------------------------------------------
local PREVIEW_ALPHA = 0.32
local Kit = {}
Kit.__index = Kit
-- text bars of different lengths, so sample rows look like names
local WIDTHS = { 0.62, 0.45, 0.74, 0.52, 0.68, 0.4, 0.58, 0.5 }

function Movers.PreviewKit(frame, w, h)
    return setmetatable({ frame = frame, w = w or 200, h = h or 60 }, Kit)
end

function Kit:Rect(x, y, w, h, color, alpha, right)
    local t = self.frame:CreateTexture(nil, "ARTWORK")
    t:SetTexture(Theme.WHITE)
    local r, g, b = Theme.Color(color or "text")
    t:SetVertexColor(r, g, b, alpha or 1)
    t:SetPoint("TOPLEFT", x, -y)
    if w then
        t:SetSize(math.max(1, w), h)
    else
        t:SetPoint("TOPRIGHT", -(right or x), -y)
        t:SetHeight(h)
    end
    return t
end

function Kit:Icon(name, x, y, size, color)
    local t = self.frame:CreateTexture(nil, "ARTWORK")
    t:SetSize(size or 14, size or 14)
    t:SetPoint("TOPLEFT", x, -y)
    Theme.SetIcon(t, name)
    t:SetVertexColor(Theme.Color(color or "accent"))
    return t
end

function Kit:Text(text, x, y, size, color, justify)
    local fs = self.frame:CreateFontString(nil, "ARTWORK")
    Theme.SetFont(fs, Theme.Font(true), Theme.FontSize(size or 11), "")
    fs:SetTextColor(Theme.Color(color or "text"))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetPoint(justify == "RIGHT" and "TOPRIGHT" or "TOPLEFT", justify == "RIGHT" and -x or x, -y)
    fs:SetText(text)
    return fs
end

-- a small button outline with a text bar
function Kit:Button(x, y, w, h)
    self:Rect(x, y, w, h, "border", 0.9)
    self:Rect(x + 1, y + 1, w - 2, h - 2, "button", 1)
    self:Rect(x + w * 0.25, y + h / 2 - 2, w * 0.5, 4, "textDim", 0.8)
end

-- header strip: icon, title bar and a few control dots on the right
function Kit:Head(icon, h, buttons)
    h = h or 22
    self:Rect(1, 1, nil, h, "header", 1, 1)
    if icon then self:Icon(icon, 7, (h - 13) / 2 + 1, 13, "accent") end
    self:Rect(icon and 26 or 8, h / 2 - 2, math.min(90, self.w * 0.4), 5, "accent", 0.85)
    for i = 1, buttons or 3 do
        self:Rect(self.w - 6 - i * 18 + 4, h / 2 - 5, 12, 12, "textDim", 0.6)
    end
    self:Rect(1, h + 1, nil, 1, "border", 1, 1)
    return h + 2
end

-- sample rows: { icon = true, two = true (two text lines), right = width of a
-- value bar on the right, bar = progress bar behind the row, gap = 1 }
function Kit:Rows(n, y, h, o)
    o = o or {}
    local gap = o.gap or 1
    for i = 1, n do
        local top = y + (i - 1) * (h + gap)
        if top + h > self.h - 2 then break end
        self:Rect(1, top, nil, h, i % 2 == 0 and "rowAlt" or "panel", 0.9, 1)
        if o.bar then self:Rect(1, top, (self.w - 2) * WIDTHS[(i % #WIDTHS) + 1], h, "accent", 0.25) end
        local x = 8
        if o.icon then
            self:Rect(x - 2, top + 2, h - 4, h - 4, o.iconColor or "accentDim", 1)
            x = x + h - 2
        end
        local free = self.w - x - 10 - (o.right or 0)
        local tw = math.max(12, free * WIDTHS[(i % #WIDTHS) + 1])
        if o.two then
            self:Rect(x, top + h * 0.28 - 2, tw, 4, "text", 0.9)
            self:Rect(x, top + h * 0.68 - 2, tw * 0.7, 3, "textDim", 0.8)
        else
            self:Rect(x, top + h / 2 - 2, tw, 4, "text", 0.85)
        end
        if o.right and o.right > 0 then
            self:Rect(self.w - 8 - o.right, top + h / 2 - 2, o.right, 4, i % 3 == 0 and "bad" or "good", 0.85)
        end
    end
    return y + n * (h + gap)
end

-- fallback: a header and as many sample bars as fit
local function genericPreview(kit)
    local y = kit.h >= 46 and kit:Head(nil, 18, 2) or 2
    local n = math.max(1, math.floor((kit.h - y - 2) / 17))
    kit:Rows(n, y + 1, 16, { right = kit.w >= 140 and 30 or nil })
end

local function anyShown(a)
    for _, f in ipairs(a.frames or {}) do if f:IsShown() then return f end end
end

-- quick info under the name: does the placeholder match the element's size, does it follow
local function infoText(a, f)
    local w, h = a.holder:GetWidth() or 0, a.holder:GetHeight() or 0
    if f then
        local sc = (f.GetScale and f:GetScale()) or 1
        w, h = (f:GetWidth() or w) * sc, (f:GetHeight() or h) * sc
    end
    return Theme.HexColor("muted", ("%d × %d"):format(math.floor(w + 0.5), math.floor(h + 0.5)))
end

-- position of the placeholder's centre, relative to the screen centre (the grid's origin)
function Movers.Coords(o)
    local x, y = o:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if not x or not cx then return 0, 0 end
    local ratio = (o:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    return math.floor(x * ratio - cx + 0.5), math.floor(y * ratio - cy + 0.5)
end

local function paintCoords(o)
    if not o.coords then return end
    local show = o.picked or o.dragging
    if show then
        local x, y = Movers.Coords(o)
        local text = ("%d, %d"):format(x, y)
        if o.dragging and Movers.FreeKey() then text = text .. Theme.HexColor("gold", "  " .. L.MOVE_FREE) end
        o.coords:SetText(text)
    end
    o.coords:SetShown(show and true or false)
end
Movers.PaintCoords = paintCoords

-- placeholder look: dark panel with accent edge, name on top, icon in the middle;
-- the picked one (and the one under the mouse) is filled with the accent colour
local function paint(o)
    local r, g, b = Theme.Color("accent")
    -- the texts' layer stays above the placeholder (its level may have been raised since)
    if o.top then o.top:SetFrameLevel((o:GetFrameLevel() or 1) + 4) end
    if o.picked or o.hovered then
        o:SetBackdropColor(r, g, b, o.picked and 0.95 or 0.75)
        o:SetBackdropBorderColor(r, g, b, 1)
        o.label:SetTextColor(1, 1, 1)
        if o.icon then o.icon:SetVertexColor(0.08, 0.06, 0.04) end
    else
        o:SetBackdropColor(0.10, 0.07, 0.05, o.fillAlpha or 0.85)
        o:SetBackdropBorderColor(r, g, b, 0.9)
        -- anchors carry their name in the accent colour (like the info line), others in white
        if o.anchor then o.label:SetTextColor(r, g, b) else o.label:SetTextColor(1, 1, 1) end
        if o.icon then o.icon:SetVertexColor(r, g, b) end
    end
    paintCoords(o)
end

-- the details of an anchor's placeholder: centred name with a small icon,
-- the info line, coordinates and the gear (menu); small ones only the name
local function styleAnchor(o, a)
    local w, h = o:GetWidth() or 0, o:GetHeight() or 0
    local tall = h >= 46 and w >= 120
    local top = o.top
    top:SetFrameLevel((o:GetFrameLevel() or 1) + 4)
    if not o.info then
        o.info = top:CreateFontString(nil, "OVERLAY")
        o.info:SetWordWrap(false)
        o.coords = top:CreateFontString(nil, "OVERLAY")
        o.coords:SetTextColor(1, 1, 1)
        o.coords:Hide()
        o.gear = UI.IconButton(top, "settings", 18, function() if o.menu then o.menu(o) end end)
        o.gear.tip, o.gear.tipLines = L.MOVE_GEAR, { L.MOVE_GEAR_TIP }
        o.gear:SetPoint("TOPRIGHT", -4, -4)
    end
    Theme.SetFont(o.label, Theme.Font(true), Theme.FontSize(tall and 13 or 11), "OUTLINE")
    Theme.SetFont(o.info, Theme.Font(), Theme.FontSize(10), "OUTLINE")
    Theme.SetFont(o.coords, Theme.Font(true), Theme.FontSize(10), "OUTLINE")
    o.label:ClearAllPoints()
    o.label:SetPoint("CENTER", tall and 8 or 0, tall and 7 or 0)
    if o.icon then
        o.icon:ClearAllPoints()
        o.icon:SetSize(13, 13)
        o.icon:SetPoint("RIGHT", o.label, "LEFT", -5, 0)
        o.icon:SetShown(tall)
    end
    o.info:ClearAllPoints()
    o.info:SetPoint("TOP", o.label, "BOTTOM", tall and -8 or 0, -4)
    o.info:SetShown(tall)
    if tall then o.info:SetText(infoText(a, anyShown(a))) end
    o.coords:ClearAllPoints()
    if tall then o.coords:SetPoint("TOPLEFT", 6, -6) else o.coords:SetPoint("BOTTOMLEFT", o, "TOPLEFT", 0, 3) end
    o.gear:SetShown(tall)
    o.gear:SetFrameLevel(top:GetFrameLevel() + 2)
end

local function styleOverlay(o, label, hint, icon)
    o:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    Theme.SetFont(o.label, Theme.Font(), Theme.FontSize(11), "OUTLINE")
    o.label:SetText(label)
    o.labelText = label
    Theme.SetFont(o.hint, Theme.Font(), Theme.FontSize(10), "")
    o.hint:SetText("")
    icon = icon or o.iconName
    if icon then
        o.iconName = icon
        if not o.icon then
            o.icon = o.top:CreateTexture(nil, "OVERLAY")
            o.icon:SetPoint("CENTER", 0, -6)
        end
        Theme.SetIcon(o.icon, icon)
        local size = math.max(10, math.min(22, (o:GetHeight() or 40) - 22))
        o.icon:SetSize(size, size)
        o.icon:SetShown((o:GetHeight() or 0) >= 34)
    end
    if o.anchor then
        styleAnchor(o, o.anchor)
    else
        -- the name sits at the top of tall placeholders, centred in flat ones
        o.label:ClearAllPoints()
        if (o:GetHeight() or 0) >= 34 then o.label:SetPoint("TOP", 0, -6) else o.label:SetPoint("CENTER") end
    end
    paint(o)
end
Movers.StyleOverlay = styleOverlay

function Movers.Select(o)
    if Movers.selected and Movers.selected ~= o then
        Movers.selected.picked = false
        paint(Movers.selected)
    end
    Movers.selected = o
    if o then o.picked = true; paint(o) end
    Movers.UpdateHint()
end

function Movers.NewOverlay(parent)
    local o = CreateFrame("Button", nil, parent, "BackdropTemplate")
    overlays[o] = true   -- a magnet target
    o.lgKeepMouse = true   -- (stays clickable on a click-through element: moving it)
    -- texts on their own layer frame: above the preview
    o.top = CreateFrame("Frame", nil, o)
    o.top:SetAllPoints()
    o.label = o.top:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(o.label, Theme.Font(), Theme.FontSize(11), "OUTLINE")
    o.label:SetPoint("TOP", 0, -6)
    o.hint = o.top:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(o.hint, Theme.Font(), Theme.FontSize(10), "")
    o.hint:SetPoint("TOP", o.label, "BOTTOM", 0, -3)
    o.hint:SetTextColor(0.7, 0.7, 0.7)
    o:RegisterForDrag("LeftButton")
    o:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- left click picks it (arrow keys), right click opens its menu
    o:SetScript("OnClick", function(self, button)
        -- picking a target to anchor to: this one is it
        if Movers.picking then
            local to = (self.anchor and ("a:" .. self.anchor.key)) or self.targetId
            if to then Movers.PickTarget(to, self.labelText) end
            return
        end
        if button == "RightButton" then
            if self.menu then self.menu(self) end
        else
            Movers.Select(self)
        end
    end)
    o:HookScript("OnEnter", function(self) self.hovered = true; paint(self) end)
    o:HookScript("OnLeave", function(self) self.hovered = false; paint(self) end)
    o:HookScript("OnHide", function(self)
        self.hovered = false
        if Movers.selected == self then Movers.selected = nil; self.picked = false; Movers.UpdateHint() end
    end)
    return o
end

-- opts: { settings = fn (opens the element's options), sizes = { { label, min, max, step, get, set, pct } },
--         scalable = true (adds a scale slider for the attached frames),
--         preview = function(kit, holder) (faint sample in unlock mode; false = none) }
-- coordinates follow the mouse only while dragging (OnUpdate set for the drag, removed on drop)
local function dragTick(self, elapsed)
    self.coordsAcc = (self.coordsAcc or 0) + elapsed
    if self.coordsAcc < 0.05 then return end
    self.coordsAcc = 0
    paintCoords(self)
end

function Movers.Anchor(key, label, default, w, h, level, opts)
    local a = anchors[key]
    if a then return a.holder end
    a = { key = key, label = label, default = default, opts = opts or {} }
    a.opts.key = key
    a.holder = CreateFrame("Frame", "LiebeGruesseAnchor_" .. key, UIParent)
    a.holder:SetSize(w or 200, h or 60)
    a.holder:SetMovable(true)
    a.holder:SetClampedToScreen(true)
    placeHolder(a)
    holderKeys[a.holder] = key
    altOwners[a.holder] = true
    local o = Movers.NewOverlay(a.holder)
    o.anchor = a
    o:SetAllPoints()
    o:SetFrameStrata("DIALOG")
    o:SetFrameLevel(level or 200)
    o:SetScript("OnDragStart", function(self)
        Movers.Select(self)
        a.holder:StartMoving()
        self.dragging = true
        ns.OnUpdate(self, "Movers.lua:875", dragTick)
    end)
    o:SetScript("OnDragStop", function(self)
        ns.OnUpdate(self, "Movers.lua:878", nil)
        self.dragging = nil
        a.holder:StopMovingOrSizing()
        if not relink(a) then positions()[key] = Movers.Snap(a.holder) end
        Movers.Follow(key)
        paintCoords(self)
    end)
    o.menu = function(self) Movers.Menu(a.label, a.opts, function() Movers.Reset(key) end, self) end
    o.nudge = function(dx, dy)
        local left, top = a.holder:GetLeft(), a.holder:GetTop()
        if not left or not top then return end
        a.holder:ClearAllPoints()
        a.holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + dx, top + dy)
        if not relink(a) then positions()[key] = Movers.Snap(a.holder, true) end
        Movers.Follow(key)
        paintCoords(o)
    end
    o:HookScript("OnHide", function(self)
        if self.dragging then ns.OnUpdate(self, "Movers.lua:896", nil); self.dragging = nil; a.holder:StopMovingOrSizing() end
    end)
    o:Hide()
    a.overlay = o
    anchors[key] = a
    order[#order + 1] = key
    if Movers.active then Movers.Refresh() end
    return a.holder
end

local function scales()
    local m = settings()
    m.scale = m.scale or {}
    return m.scale
end

-- every element that can be placed: { key, label } in the order they came
function Movers.AnchorList()
    local out = {}
    for _, key in ipairs(order) do
        local a = anchors[key]
        if a then out[#out + 1] = { key = key, label = a.label } end
    end
    return out
end

function Movers.Scale(key) return scales()[key] or 1 end
function Movers.SetScale(key, v)
    scales()[key] = (v and v ~= 1) and v or nil
    Movers.Follow(key)
end

function Movers.Follow(key)
    local a = anchors[key]
    if not a then return end
    for _, f in ipairs(a.frames or {}) do
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", a.holder, "TOPLEFT")
        if a.opts.scalable then ns.UI.Motion.GlideScale(f, scales()[key] or 1) end
    end
    if a.opts.onFollow then ns.Safe(a.opts.onFollow) end
end

---------------------------------------------------------------------------
-- Right-click menu of a placeholder and the small size editor
---------------------------------------------------------------------------
local editor
local function openEditor(title, sizes, anchor)
    if not editor then
        editor = UI.Panel(UIParent, "bg", "accent")
        editor:SetFrameStrata("FULLSCREEN_DIALOG")
        editor:SetClampedToScreen(true)
        editor:EnableMouse(true)
        editor.title = UI.Text(editor, 13, "gold")
        editor.title:SetPoint("TOPLEFT", 12, -10)
        local close = UI.IconButton(editor, "x", 20, function() editor:Hide() end)
        close:SetPoint("TOPRIGHT", -6, -6)
        editor.sliders = {}
    end
    for _, sl in ipairs(editor.sliders) do sl:Hide() end
    editor.title:SetText(title)
    for i, def in ipairs(sizes) do
        local fmt = def.pct and function(v) return ("%d%%"):format(v * 100 + 0.5) end or nil
        local sl = UI.Slider(editor, def.label, def.min, def.max, def.step, def.get, def.set, fmt)
        sl:SetPoint("TOPLEFT", 12, -34 - (i - 1) * 44)
        sl:SetPoint("TOPRIGHT", -12, -34 - (i - 1) * 44)
        editor.sliders[#editor.sliders + 1] = sl
        sl:Show()
    end
    editor:SetSize(260, 44 + #sizes * 44)
    editor:ClearAllPoints()
    -- a fixed spot on the screen: anchored to the element it would move along
    -- while a width slider resizes it – the slider runs away under the mouse
    local r, t
    if anchor then r, t = anchor:GetRight(), anchor:GetTop() end
    if r and t then
        local k = (anchor:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        editor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", r * k + 8, t * k)
    else
        editor:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    end
    editor:Show()
end
Movers.OpenEditor = openEditor

-- the entries of an element's menu (right-click in unlock mode, "⋮" on its strip)
function Movers.MenuEntries(title, opts, reset, anchor)
    local entries = { { title = title } }
    local sizes = {}
    for _, s in ipairs(opts.sizes or {}) do sizes[#sizes + 1] = s end
    if opts.scalable and opts.key then
        sizes[#sizes + 1] = { label = L.MOVE_SCALE, min = 0.5, max = 1.6, step = 0.05, pct = true,
            get = function() return scales()[opts.key] or 1 end,
            set = function(v) scales()[opts.key] = v; Movers.Follow(opts.key) end }
    end
    if #sizes > 0 then entries[#entries + 1] = { text = L.MOVE_SIZE, func = function() openEditor(title, sizes, anchor) end } end
    if opts.settings then entries[#entries + 1] = { text = L.MOVE_OPTIONS, func = opts.settings } end
    -- anchoring: hang it on another element (and take it off again)
    if opts.key and anchors[opts.key] then
        entries[#entries + 1] = { text = L.MOVE_ANCHOR_TO, func = function() Movers.StartPick(opts.key) end }
        local l = links()[opts.key]
        if l then
            entries[#entries + 1] = { text = L.MOVE_ANCHOR_REMOVE:format(Movers.TargetLabel(l.to)), func = function() Movers.Unlink(opts.key) end }
        end
    end
    if opts.key and Movers.CanClickThrough(opts.key) then
        entries[#entries + 1] = { text = L.MOVE_CLICK_THROUGH, checked = Movers.ClickThrough(opts.key), tip = L.MOVE_CLICK_THROUGH_TIP,
            func = function() Movers.ToggleClickThrough(opts.key) end }
    end
    if opts.extra then for _, e in ipairs(opts.extra) do entries[#entries + 1] = e end end
    -- where and when it shows (Profiles & Presets › Visibility)
    local visId = opts.vis or (opts.key and anchors[opts.key] and not (ns.Visibility and ns.Visibility.SKIP[opts.key]) and opts.key)
    if visId and ns.Visibility then
        for _, e in ipairs(ns.Visibility.MenuEntries(visId)) do entries[#entries + 1] = e end
    end
    if reset then
        entries[#entries + 1] = { divider = true }
        entries[#entries + 1] = { text = L.MOVE_RESET, func = reset }
    end
    return entries
end
function Movers.Menu(title, opts, reset, anchor)
    UI.ContextMenu(Movers.MenuEntries(title, opts, reset, anchor))
end

-- the faint preview: only in unlock mode, only while the element itself is not shown
local function updatePreview(a)
    local o = a.overlay
    local want = Movers.active == true and settings().previews == true and not a.disabled and a.opts.preview ~= false
        and a.opts.placeholder ~= false and not anyShown(a)
    if want and not o.preview then
        local p = CreateFrame("Frame", nil, o)
        p:SetAllPoints()
        if p.SetClipsChildren then p:SetClipsChildren(true) end
        p:SetAlpha(PREVIEW_ALPHA)
        p:EnableMouse(false)
        o.preview = p
        local kit = Movers.PreviewKit(p, a.holder:GetWidth(), a.holder:GetHeight())
        ns.Safe(a.opts.preview or genericPreview, kit, a.holder)
    end
    if o.preview then
        o.preview:SetFrameLevel((o:GetFrameLevel() or 1) + 1)
        o.preview:SetShown(want)
    end
    if Movers.active and o:IsShown() and o.info and o.info:IsShown() then o.info:SetText(infoText(a, anyShown(a))) end
end
Movers.UpdatePreview = function(key) if anchors[key] then updatePreview(anchors[key]) end end

---------------------------------------------------------------------------
-- Click-through: the element takes no mouse at all (no clicks, no hover, no
-- wheel), the camera turns through it. Unlock mode, Alt + drag and the
-- element's menu there still reach it. Protected frames change only out of
-- combat; whatever the element switches on again later is taken back.
---------------------------------------------------------------------------
local function walkCT(f, on, depth)
    if depth > 14 or f.lgKeepMouse then return end
    local locked = InCombatLockdown() and f.IsProtected and f:IsProtected()
    if not locked then
        if on then
            if f.IsMouseEnabled and f:IsMouseEnabled() then f.lgCtMouse = true; f:EnableMouse(false) end
            if f.IsMouseWheelEnabled and f:IsMouseWheelEnabled() then f.lgCtWheel = true; f:EnableMouseWheel(false) end
        else
            if f.lgCtMouse then f.lgCtMouse = nil; f:EnableMouse(true) end
            if f.lgCtWheel then f.lgCtWheel = nil; f:EnableMouseWheel(true) end
        end
    end
    if f.GetChildren then
        for _, c in ipairs({ f:GetChildren() }) do walkCT(c, on, depth + 1) end
    end
end
function Movers.SetClickThrough(frame, on)
    if frame then walkCT(frame, on and true or false, 0) end
end
local function ctList()
    local s = settings()
    s.clickThrough = s.clickThrough or {}
    return s.clickThrough
end
-- only elements that are looked at, not clicked: there it makes sense (the
-- camera turns through healer mana, debuffs, timers …); a bar of buttons
-- (items, blessings, quick actions, raid menu …) keeps the mouse
local CT_KEYS = { qolMana = true, qolDebuffs = true, qolTTK = true, qolTexts = true, qolLava = true, qolRF = true,
    cdBuffs = true, tradeTimers = true }
-- (or an element that asks for it: Movers.Anchor(..., { clickThrough = true }))
local function ctAllowed(key)
    local a = key and anchors[key]
    return CT_KEYS[key] == true or (a ~= nil and a.opts ~= nil and a.opts.clickThrough == true)
end
function Movers.CanClickThrough(key) return key ~= nil and anchors[key] ~= nil and ctAllowed(key) end
-- (a key switched on before it was limited reads as off: its mouse comes back)
function Movers.ClickThrough(key) return ctAllowed(key) and ctList()[key] == true end
local ctTicker
local function applyCT(key)
    local a = anchors[key]
    if not a then return end
    local on = Movers.ClickThrough(key)
    for _, f in ipairs(a.frames or {}) do Movers.SetClickThrough(f, on) end
end
-- (elements build rows and buttons later: every 3 s out of combat it is checked again)
local function ctWatch()
    local any = false
    for _, on in pairs(ctList()) do if on then any = true end end
    if any and not ctTicker then
        ctTicker = ns.NewTicker("Movers.lua:clickthrough", 3, function()
            if InCombatLockdown() then return end
            for key, on in pairs(ctList()) do if on then applyCT(key) end end
        end)
    elseif not any and ctTicker then
        ctTicker:Cancel(); ctTicker = nil
    end
end
function Movers.ToggleClickThrough(key, on, quiet)
    if on == nil then on = not Movers.ClickThrough(key) end
    ctList()[key] = on and true or nil
    applyCT(key)
    ctWatch()
    local a = anchors[key]
    if not quiet then ns.Print((on and L.MOVE_CT_ON or L.MOVE_CT_OFF):format(a and a.label or key)) end
end

ns.On("PLAYER_REGEN_ENABLED", function()
    for key, on in pairs(ctList()) do if on then applyCT(key) end end
end)
-- keys switched on before the list was limited: mouse back on, then forgotten
ns.On("PLAYER_LOGIN", function() ns.After(3, function()
    for key in pairs(ctList()) do
        if not ctAllowed(key) then
            local a = anchors[key]
            for _, f in ipairs(a and a.frames or {}) do Movers.SetClickThrough(f, false) end
            ctList()[key] = nil
        end
    end
end) end)
ns.On("PLAYER_LOGIN", function() ns.After(2, function() ctWatch(); for key, on in pairs(ctList()) do if on then applyCT(key) end end end) end)

function Movers.Attach(key, frame)
    local a = anchors[key]
    if not a then
        if not frame:GetPoint() then frame:SetPoint("CENTER") end
        return
    end
    -- visibility per element: the frame goes into its gate (Modules/Visibility.lua)
    if ns.Visibility then ns.Visibility.Adopt(key, frame) end
    a.frames = a.frames or {}
    table.insert(a.frames, frame)
    altOwners[frame] = true
    -- motion everywhere (Ben): HUD elements fade in when they appear – not the
    -- secure ones (blessing bar), never in combat
    if not frame.lgHudFade then
        frame.lgHudFade = true
        frame:HookScript("OnShow", function(self)
            if (self.IsProtected and self:IsProtected()) or InCombatLockdown() then return end
            if UI.Motion then UI.Motion.FadeIn(self) end
        end)
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", a.holder, "TOPLEFT")
    -- unlock mode: the preview steps aside while the real element is on screen
    frame:HookScript("OnShow", function() if Movers.active then updatePreview(a) end end)
    frame:HookScript("OnHide", function() if Movers.active then updatePreview(a) end end)
    -- (a new frame is shown from the start: no OnShow for it)
    if Movers.active then ns.After(0, function() updatePreview(a) end) end
    -- the padlock in its corner (elements the mouse can reach; after the element's own setup)
    ns.After(0, function() Movers.AutoPadlock(key, frame) end)
    -- click-through: also for what the element shows later
    frame:HookScript("OnShow", function() if Movers.ClickThrough(key) then ns.After(0, function() applyCT(key) end) end end)
    if Movers.ClickThrough(key) then ns.After(0, function() applyCT(key) end) end
    if frame.IsMovable and frame:IsMovable() then
        frame:HookScript("OnDragStop", function(self)
            -- the frame was dragged itself: move the anchor there
            local left, top = self:GetLeft(), self:GetTop()
            if not left or not top then return end
            a.holder:ClearAllPoints()
            a.holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            positions()[key] = Movers.Snap(a.holder)
            Movers.Follow(key)
        end)
    end
end

-- the name of an anchor target (menus, hints)
function Movers.TargetLabel(to)
    local kind, key = tostring(to):match("^(%a+):(.+)$")
    if kind == "a" then return anchors[key] and anchors[key].label or key end
    if kind == "cd" then
        local d = ns.CooldownBars and ns.CooldownBars.Display(key)
        return d and d.name or key
    end
    if kind == "eui" then
        local reg = euiRegistry()
        local e = reg and reg[key]
        return (type(e) == "table" and type(e.label) == "string" and e.label) or key
    end
    return tostring(to)
end

-- "Anchor to…": the next click on another element picks the target, then the side
function Movers.StartPick(key)
    Movers.picking = key
    Movers.Select(nil)
    Movers.UpdateHint()
end
function Movers.CancelPick()
    Movers.picking = nil
    Movers.UpdateHint()
end
function Movers.SetLink(key, to, side)
    local a = anchors[key]
    if not a or not SIDE_POINTS[side] then return end
    local gap = 2
    links()[key] = { to = to, side = side, x = (side == "RIGHT" and gap) or (side == "LEFT" and -gap) or 0,
        y = (side == "TOP" and gap) or (side == "BOTTOM" and -gap) or 0 }
    placeHolder(a)
    Movers.Follow(key)
end
function Movers.Unlink(key)
    local a = anchors[key]
    if not a or not links()[key] then return end
    -- it stays where it is now
    links()[key] = nil
    local left, top = a.holder:GetLeft(), a.holder:GetTop()
    if left and top then
        a.holder:ClearAllPoints()
        a.holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        positions()[key] = Movers.Snap(a.holder, true)
    end
    placeHolder(a)
    Movers.Follow(key)
end
function Movers.PickTarget(to, label)
    local key = Movers.picking
    Movers.CancelPick()
    if not key or to == "a:" .. key then return end
    if circular(key, to) then ns.Print(L.MOVE_ANCHOR_LOOP); return end
    local function side(s, text) return { text = text, func = function() Movers.SetLink(key, to, s) end } end
    UI.ContextMenu({ { title = L.MOVE_ANCHOR_SIDE:format(label or Movers.TargetLabel(to)) },
        side("RIGHT", L.MOVE_SIDE_RIGHT), side("LEFT", L.MOVE_SIDE_LEFT), side("TOP", L.MOVE_SIDE_TOP), side("BOTTOM", L.MOVE_SIDE_BOTTOM) })
end

-- The UI addon's elements in our unlock mode (switch in the bar, off by
-- default): a box in its own colour over each one – a target for "Anchor
-- to…" and the magnet; they are moved in the UI addon's own unlock mode.
local euiOverlays = {}
local function euiOverlay(key)
    local o = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    o:SetFrameStrata("DIALOG")
    o:SetFrameLevel(150)
    o:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    o.label = o:CreateFontString(nil, "OVERLAY")
    o.label:SetPoint("CENTER")
    o:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    o.key = key
    local function paintEui(self)
        local r, g, b = Theme.Color("lapis")
        self:SetBackdropColor(r, g, b, self.hovered and 0.6 or 0.35)
        self:SetBackdropBorderColor(r, g, b, 1)
    end
    o.Paint = paintEui
    o:SetScript("OnClick", function(self)
        if Movers.picking then Movers.PickTarget("eui:" .. self.key, self.labelText) end
    end)
    o:SetScript("OnEnter", function(self)
        self.hovered = true; paintEui(self)
        UI.Tooltip(self, self.labelText or self.key, { L.MOVE_EUI_ELEMENT_TIP })
    end)
    o:SetScript("OnLeave", function(self) self.hovered = nil; paintEui(self); GameTooltip:Hide() end)
    euiOverlays[key] = o
    return o
end
function Movers.UpdateEUI()
    for _, o in pairs(euiOverlays) do o:Hide() end
    local reg = euiRegistry()
    if not (Movers.active and settings().euiShow and reg) then return end
    for key, elem in pairs(reg) do
        local hidden = false
        if type(elem) == "table" and type(elem.isHidden) == "function" then
            local ok, v = pcall(elem.isHidden, key); hidden = ok and v
        end
        local f = not hidden and euiFrame(key)
        if f and rectOf(f) and shown(f) then
            local o = euiOverlays[key] or euiOverlay(key)
            o:ClearAllPoints()
            o:SetAllPoints(f)
            o.labelText = (type(elem.label) == "string" and elem.label) or key
            Theme.SetFont(o.label, Theme.Font(true), Theme.FontSize(11), "OUTLINE")
            o.label:SetText(o.labelText)
            o:Paint()
            o:Show()
        end
    end
end
function Movers.HasEUI() return euiRegistry() ~= nil end

-- Unlock mode as a session: what it started with is kept, "Discard" puts it
-- back (positions, sizes, scales, anchoring, cooldown displays); Done and
-- Escape keep the changes.
local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local c = {}
    for k, x in pairs(v) do c[k] = deepCopy(x) end
    return c
end
function Movers.Snapshot()
    local m = settings()
    local snap = { pos = deepCopy(m.pos or {}), scale = deepCopy(m.scale or {}), links = deepCopy(m.links or {}), sizes = {} }
    local cd = ns.Database.Settings().cd
    if cd then snap.cdPos, snap.cdDisplays = deepCopy(cd.pos or {}), deepCopy(cd.displays or {}) end
    for _, key in ipairs(order) do
        for i, def in ipairs(anchors[key].opts.sizes or {}) do
            local ok, v = pcall(def.get)
            if ok then snap.sizes[#snap.sizes + 1] = { def = def, v = v } end
        end
    end
    Movers.snapshot = snap
end
function Movers.Discard()
    local snap = Movers.snapshot
    if not snap then return end
    local m = settings()
    m.pos, m.scale, m.links = deepCopy(snap.pos), deepCopy(snap.scale), deepCopy(snap.links)
    for _, e in ipairs(snap.sizes) do
        local ok, now = pcall(e.def.get)
        if ok and now ~= e.v then pcall(e.def.set, e.v) end
    end
    local cd = ns.Database.Settings().cd
    if cd and snap.cdPos then
        cd.pos, cd.displays = deepCopy(snap.cdPos), deepCopy(snap.cdDisplays)
        if ns.CooldownBars and ns.CooldownBars.Replace then ns.CooldownBars.Replace() end
    end
    for _, key in ipairs(order) do placeHolder(anchors[key]); Movers.Follow(key) end
    Movers.snapshot = nil
end

-- every element to its stored place again (another profile)
function Movers.PlaceAll()
    for _, key in ipairs(order) do
        local a = anchors[key]
        if a and not InCombatLockdown() then placeHolder(a); Movers.Follow(key) end
    end
end

function Movers.Reset(key)
    local a = anchors[key]
    if not a then return end
    positions()[key] = nil
    links()[key] = nil
    placeHolder(a)
    Movers.Follow(key)
end

function Movers.ResetAll()
    for _, key in ipairs(order) do Movers.Reset(key) end
end

local baseRefresh = Movers.Refresh
function Movers.Refresh()
    baseRefresh()
    for _, key in ipairs(order) do
        local a = anchors[key]
        if Movers.active then styleOverlay(a.overlay, a.label, nil, a.opts.icon or "move") end
        a.overlay:SetShown(Movers.active == true and not a.disabled and a.opts.placeholder ~= false)
        updatePreview(a)
    end
    Movers.UpdateEUI()
end

-- hung elements whose target appears later (another addon loads after us)
ns.On("LG_READY", function()
    ns.After(3, function()
        for key in pairs(links()) do
            local a = anchors[key]
            if a and not InCombatLockdown() then placeHolder(a); Movers.Follow(key) end
        end
    end)
end)

-- an element that follows another one (docked) has no placeholder of its own
function Movers.SetDisabled(key, on)
    local a = anchors[key]
    if not a or a.disabled == (on and true or false) then return end
    a.disabled = on and true or false
    if Movers.active then Movers.Refresh() end
end

function Movers.HasPosition(key) return positions()[key] ~= nil end

-- back to its own saved (or default) spot, e.g. after it followed another element
function Movers.Place(key)
    local a = anchors[key]
    if a then placeHolder(a) end
end
-- a frame that sat somewhere else for a while (docked) back on its element's place
function Movers.Rehome(key, frame)
    local a = anchors[key]
    if not a or not frame then return end
    placeHolder(a)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", a.holder, "TOPLEFT")
end


---------------------------------------------------------------------------
-- Padlock on a single element (the same everywhere, first made for the item
-- manager): while the mouse is over the element a small gold padlock sits in
-- its corner. Open it and the element can be dragged where it sits – it
-- snaps to other elements and the centre lines like in unlock mode (Shift:
-- free); while open, gold dashes run around it and its own clicks pause.
-- Combat and the "Move elements" mode lock it again.
--   Movers.LockButton(key, frame) -> padlock button (shown by its owner:
--       the control strip, or Movers.Padlock's own hover)
--   Movers.Padlock(key, frame, opts)  -> padlock for an element without a strip
--   Movers.PadlockLook(button), Movers.PaintPadlock(button, open),
--   Movers.DashedEdge(frame), Movers.MoveShine(frame, on)   (the looks, shared)
-- Elements the mouse cannot reach (warnings, icons that let clicks through)
-- keep Shift + drag and unlock mode: catching the mouse there would block
-- clicks into the world.
---------------------------------------------------------------------------
local locks = {}   -- [key] = { button, cover, unlocked, frame }
local GOLD = { 1, 0.82, 0.2 }

-- round dark plate, thin gold ring, gold padlock (button of 18 × 18)
function Movers.PadlockLook(b)
    b:SetSize(18, 18)
    b.plate = UI.Shape(b:CreateTexture(nil, "BACKGROUND"), "circle")
    b.plate:SetAllPoints()
    b.plate:SetVertexColor(0, 0, 0, 0.85)
    b.ring = UI.Shape(b:CreateTexture(nil, "BORDER"), "circle")
    b.ring:SetPoint("CENTER")
    b.ring:SetSize(18, 18)
    b.ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.35)
    b.inner = UI.Shape(b:CreateTexture(nil, "BORDER", nil, 1), "circle")
    b.inner:SetPoint("CENTER")
    b.inner:SetSize(16, 16)
    b.inner:SetVertexColor(0.04, 0.04, 0.04, 1)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetPoint("CENTER", 0, 0)
    b.icon:SetSize(11, 11)
    return b
end
-- locked: red, unlocked: green (padlock and its ring)
function Movers.PaintPadlock(b, open)
    b.icon:SetTexture(Theme.Icon(open and "lock-open" or "lock", 11))
    local r, g, bl = Theme.Color(open and "good" or "bad")
    b.icon:SetVertexColor(r, g, bl, 1)
    if b.ring then b.ring:SetVertexColor(r, g, bl, 0.55) end
end

-- gold dashes running around a frame (only while shown: the OnUpdate stops with it)
function Movers.DashedEdge(frame)
    if frame.lgEdge then return frame.lgEdge end
    local edge = CreateFrame("Frame", nil, frame)
    edge:SetPoint("TOPLEFT", -2, 2); edge:SetPoint("BOTTOMRIGHT", 2, -2)
    edge:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    edge.dashes, edge.phase = {}, 0
    local function draw(self, w, h)
        for _, d in ipairs(self.dashes) do d:Hide() end
        local n, DASH, STEP = 0, 4, 7
        local ph = self.phase or 0
        local function dash(point, x, y, horizontal)
            n = n + 1
            local d = self.dashes[n]
            local c = self.color or GOLD
            if not d then d = self:CreateTexture(nil, "OVERLAY"); self.dashes[n] = d end
            d:SetColorTexture(c[1], c[2], c[3], 0.9)
            d:ClearAllPoints()
            d:SetPoint(point, x, y)
            if horizontal then d:SetSize(DASH, 1) else d:SetSize(1, DASH) end
            d:Show()
        end
        w, h = w or 0, h or 0
        -- top to the right, right side down, bottom to the left, left side up
        for x = ph - STEP, w - DASH, STEP do if x >= 0 then dash("TOPLEFT", x, 0, true) end end
        for x = ph - STEP, w - DASH, STEP do if x >= 0 then dash("BOTTOMRIGHT", -x, 0, true) end end
        for y = ph - STEP, h - DASH, STEP do if y >= 0 then dash("TOPRIGHT", 0, -y, false) end end
        for y = ph - STEP, h - DASH, STEP do if y >= 0 then dash("BOTTOMLEFT", 0, y, false) end end
    end
    edge.Draw = draw
    -- own colour (gold by default): edge:SetColor(r, g, b)
    function edge.SetColor(self, r, g, b) self.color = { r, g, b }; draw(self, self:GetWidth(), self:GetHeight()) end
    edge:SetScript("OnSizeChanged", function(self, w, h) draw(self, w, h) end)
    local acc = 0
    ns.OnUpdate(edge, "Movers.lua: padlock edge", function(self, elapsed)
        acc = acc + (elapsed or 0)
        if acc < 0.09 then return end
        acc = 0
        self.phase = ((self.phase or 0) + 1) % 7
        draw(self, self:GetWidth(), self:GetHeight())
    end)
    edge:Hide()
    frame.lgEdge = edge
    return edge
end

-- the game's sparkling border while an element is being dragged (else the dashes)
function Movers.MoveShine(frame, on)
    if frame.lgShine == nil then
        frame.lgShine = false
        for _, tpl in ipairs({ "AutoCastShineTemplate", "AutoCastOverlayTemplate" }) do
            local ok, f = pcall(CreateFrame, "Frame", nil, frame, tpl)
            if ok and f then
                f:SetPoint("TOPLEFT", -3, 3); f:SetPoint("BOTTOMRIGHT", 3, -3)
                f:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
                frame.lgShine = f
                break
            end
        end
    end
    local sh = frame.lgShine
    if sh and AutoCastShine_AutoCastStart then
        if on then sh:Show(); pcall(AutoCastShine_AutoCastStart, sh, GOLD[1], GOLD[2], GOLD[3]) else pcall(AutoCastShine_AutoCastStop, sh); sh:Hide() end
        return true
    elseif sh and sh.ShowAutoCastEnabled then
        pcall(sh.ShowAutoCastEnabled, sh, on); sh:SetShown(on)
        return true
    end
    return false
end

local function paintLock(l)
    Movers.PaintPadlock(l.button, l.unlocked)
    if l.unlocked then
        l.button.tip, l.button.tipLines = L.MOVE_LOCK_ONE, { L.MOVE_LOCK_ONE_TIP }
    else
        l.button.tip, l.button.tipLines = L.MOVE_UNLOCK_ONE, { L.MOVE_UNLOCK_ONE_TIP }
    end
    -- in combat the cover stays away (the element's own clicks – secure buttons – keep working)
    local cover = l.unlocked and not InCombatLockdown()
    l.cover:SetShown(cover)
    l.edge:SetShown(false)   -- (the border shows only while the element is being dragged)
    if l.Apply then l.Apply() end
end

function Movers.SetUnlocked(key, on)
    local l = locks[key]
    if not l then return end
    on = on and true or false
    if on and InCombatLockdown and InCombatLockdown() then ns.Print(L.MOVE_COMBAT); return end
    if l.unlocked == on then return end
    l.unlocked = on
    paintLock(l)
    if l.button:IsMouseOver() and l.button:GetScript("OnEnter") then l.button:GetScript("OnEnter")(l.button) end
    -- the control strip stays out while the element is unlocked (to lock it again)
    if Movers.ControlsRefresh then Movers.ControlsRefresh(key) end
end

function Movers.IsUnlocked(key) return locks[key] and locks[key].unlocked or false end
function Movers.HasPadlock(key) return locks[key] ~= nil end

function Movers.LockButton(key, frame)
    if locks[key] and locks[key].frame == frame then return locks[key].button end
    local l = { unlocked = false, frame = frame }
    local b = Movers.PadlockLook(CreateFrame("Button", nil, frame))
    b:SetPoint("CENTER", frame, "BOTTOMRIGHT", 0, 0)
    -- above everything around it (other elements must not take its clicks)
    b:SetFrameStrata("HIGH")
    if b.SetToplevel then b:SetToplevel(true) end
    b:EnableMouse(true)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function() Movers.SetUnlocked(key, not l.unlocked) end)
    b:SetScript("OnEnter", function(self) UI.Tooltip(self, self.tip, self.tipLines) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    l.button = b
    -- while open: a clear cover takes the mouse (drag = move, right click = menu)
    local cover = CreateFrame("Button", nil, frame)
    cover:SetAllPoints()
    cover:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    cover:EnableMouse(true)
    cover:RegisterForDrag("LeftButton")
    cover:RegisterForClicks("RightButtonUp")
    -- no text on the cover (it would sit on the element's own texts): the hint is a tooltip
    cover:SetScript("OnEnter", function(self) UI.Tooltip(self, L.MOVE_DRAG_HINT, { L.CD_MOVER_HINT, L.MOVE_ALT_HINT }) end)
    cover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cover:SetScript("OnDragStart", function()
        if InCombatLockdown and InCombatLockdown() then return end
        GameTooltip:Hide()
        if Movers.StartDrag(key) then
            l.dragging = true
            l.edge:SetShown(not Movers.MoveShine(frame, true))
        end
    end)
    cover:SetScript("OnDragStop", function()
        if not l.dragging then return end
        l.dragging = nil
        Movers.StopDrag(key)
        Movers.MoveShine(frame, false)
        paintLock(l)
    end)
    cover:SetScript("OnHide", function(self) if l.dragging then self:GetScript("OnDragStop")(self) end end)
    cover:SetScript("OnClick", function(self, button)
        local a = anchors[key]
        if button == "RightButton" and a then Movers.Menu(a.label, a.opts, function() Movers.Reset(key) end, self) end
    end)
    cover:Hide()
    l.cover = cover
    b.cover = cover
    l.edge = Movers.DashedEdge(frame)
    -- the padlock stays clickable above the cover
    b:SetFrameLevel(cover:GetFrameLevel() + 5)
    locks[key] = l
    paintLock(l)
    return b
end

-- an element without a control strip: the padlock comes out with the mouse
-- (OnEnter / OnLeave only, a short grace to reach it; no OnUpdate)
function Movers.Padlock(key, frame, opts)
    opts = opts or {}
    if locks[key] then return locks[key].button end
    local b = Movers.LockButton(key, frame)
    local l = locks[key]
    local hooked = {}
    local function apply()
        local show = (l.hover or l.unlocked) and not Movers.active
            and not (opts.secure and InCombatLockdown()) and (not opts.when or opts.when())
        b:SetShown(show and true or false)
    end
    l.Apply = apply
    local function check()
        l.checking = nil
        if not l.hover then return end
        if frame:IsVisible() and (frame:IsMouseOver() or b:IsMouseOver()) then
            l.checking = true
            ns.After(0.4, check)
            return
        end
        l.hover = false
        apply()
    end
    local function enter() if Movers.active then return end; l.hover = true; apply() end
    local function leave() if l.checking then return end; l.checking = true; ns.After(0.25, check) end
    local function hover(f)
        if not f or not f.HookScript or hooked[f] then return end
        hooked[f] = true
        f:HookScript("OnEnter", enter)
        f:HookScript("OnLeave", leave)
    end
    local function tree(f, depth)
        if depth > 2 or not f.GetChildren then return end
        for _, child in ipairs({ f:GetChildren() }) do
            if child ~= b and not (child.IsProtected and child:IsProtected()) then
                if child.IsMouseEnabled and child:IsMouseEnabled() then hover(child) end
                tree(child, depth + 1)
            end
        end
    end
    hover(frame); hover(b); hover(l.cover)
    tree(frame, 1)
    frame:HookScript("OnHide", function() l.hover = false; apply() end)
    function b.Hover(_, f) hover(f) end
    apply()
    return b
end

-- every element the mouse can reach gets its padlock (unless it has a control
-- strip or opts.padlock == false): called after Movers.Attach
function Movers.AutoPadlock(key, frame)
    local a = anchors[key]
    if not a or a.opts.padlock == false or locks[key] or (controls[key] and #controls[key] > 0) then return end
    if not (frame.IsMouseEnabled and frame:IsMouseEnabled()) then return end
    Movers.Padlock(key, frame, { secure = frame.IsProtected and frame:IsProtected() and true or false })
end

local function lockAll()
    for key, l in pairs(locks) do
        Movers.SetUnlocked(key, false)
        if l.Apply then l.Apply() end
    end
end
ns.On("PLAYER_REGEN_DISABLED", lockAll)
ns.On("LG_MOVERS", lockAll)

---------------------------------------------------------------------------
-- Control strip on an element: lock (move it where it sits), close and
-- minimise – fades in while the mouse is over the element, nothing otherwise.
--   local ctl = Movers.Controls(key, frame, {
--       lock = true,                 -- default true (needs Movers.Anchor(key))
--       close = fn, closeTip = { lines } (how it comes back),
--       minimize = fn(minimised),    -- the element lays itself out again
--       minimized = fn() -> bool,    -- own state (default: kept per key, Movers.IsMinimized)
--       minTip = { lines }, settings = fn (gear),
--       inside = true,               -- in the element's header (default: just above it)
--       point = { point, relTo, relPoint, x, y }, size = 16,
--       secure = true,               -- secure element: no strip, no actions during combat
--       lockShown = fn() -> bool,    -- e.g. no lock while docked to another element
--       onToggle = fn(shown),        -- the strip came out / went away (e.g. hide a text under it)
--   })
-- ctl.lock / ctl.close / ctl.min / ctl.more ("⋮" menu) are the buttons; ctl.gear
-- stays hidden (its action is in the menu); ctl:Hover(f) adds
-- another part that counts as "over the element". No OnUpdate: OnEnter/OnLeave
-- and, while the mouse rests on a part without events of its own, one-shot
-- re-checks (they stop as soon as the mouse is gone).
---------------------------------------------------------------------------
local function minState(c)
    if c.opts.minimized then return c.opts.minimized() and true or false end
    return Movers.IsMinimized(c.key)
end

function Movers.IsMinimized(key)
    local m = settings()
    return (m.min and m.min[key]) and true or false
end
function Movers.SetMinimized(key, on)
    local m = settings()
    m.min = m.min or {}
    m.min[key] = on and true or nil
end

local function lockShown(c)
    if not c.lock then return false end
    if c.opts.lockShown then return c.opts.lockShown() and true or false end
    return true
end

local function ctlLayout(c)
    local list = {}
    if c.gear then c.gear:Hide() end   -- its action sits in the "⋮" menu
    -- (the padlock sits in the element's corner, not on the strip: ctlApply shows it)
    for _, b in ipairs({ c.min or false, c.more or false, c.close or false }) do
        if b then
            local show = true
            b:SetShown(show)
            if show then list[#list + 1] = b end
        end
    end
    -- right to left: close, lock, "⋮", minimise
    local pad = c.opts.inside and 0 or 2
    local x = -pad
    for i = #list, 1, -1 do
        local b = list[i]
        b:ClearAllPoints()
        b:SetPoint("RIGHT", c.strip, "RIGHT", x, 0)
        x = x - c.size - 3
    end
    c.strip:SetSize(math.max(1, #list * (c.size + 3) - 3 + pad * 2), c.size + pad * 2)
end

local function ctlPaint(c)
    if c.min then
        local mini = minState(c)
        Theme.SetIcon(c.min.icon, mini and "chevron-down" or "minus")
        c.min.tip = mini and L.MOVE_CTL_EXPAND or L.MINIMIZE
        c.min.tipLines = mini and { L.MOVE_CTL_EXPAND_TIP } or (c.opts.minTip or { L.MOVE_CTL_MIN_TIP })
    end
    ctlLayout(c)
end

-- the strip sits above the element; at the top edge of the screen it goes
-- below instead (clamping alone would push it over the element)
local FLIP_V = { TOP = "BOTTOM", BOTTOM = "TOP", TOPLEFT = "BOTTOMLEFT", TOPRIGHT = "BOTTOMRIGHT",
    BOTTOMLEFT = "TOPLEFT", BOTTOMRIGHT = "TOPRIGHT" }
local function ctlPlace(c)
    local p = c.point
    if c.opts.inside or not p then return end
    local rel = p[2] or c.frame
    local from, to = p[1], p[3] or p[1]
    local below = false
    if from:find("^BOTTOM") and to:find("^TOP") then
        local _, _, top = UI.ScreenBox(rel)
        local _, sh = UI.Extent(c.strip, 0, c.strip:GetHeight())
        below = top ~= nil and top + sh + math.abs(p[5] or 0) > UIParent:GetHeight()
    end
    c.strip:ClearAllPoints()
    if below then
        c.strip:SetPoint(FLIP_V[from] or from, rel, FLIP_V[to] or to, p[4] or 0, -(p[5] or 0))
    else
        c.strip:SetPoint(from, rel, to, p[4] or 0, p[5] or 0)
    end
end

local function ctlApply(c)
    local unlocked = c.lock ~= nil and Movers.IsUnlocked(c.key)
    local show = (c.hover or unlocked) and not Movers.active and not (c.opts.secure and InCombatLockdown())
    if c.lock then c.lock:SetShown((show and lockShown(c)) and true or false) end
    if show and not c.strip:IsShown() then
        ctlPaint(c)
        ctlPlace(c)
        c.strip:Show()
        -- fades in with the motion preset (a fixed short fade with motion off)
        if not UI.Motion.FadeIn(c.strip) and c.fade and UI.Motion.On() then c.fade:Stop(); c.fade:Play() end
        if c.opts.onToggle then ns.Safe(c.opts.onToggle, true) end
    elseif not show and c.strip:IsShown() then
        c.strip:Hide()
        if c.opts.onToggle then ns.Safe(c.opts.onToggle, false) end
    end
end

local function ctlCheck(c)
    c.checking = nil
    if not c.hover then return end
    if c.frame:IsVisible() and (c.frame:IsMouseOver() or c.strip:IsMouseOver()) then
        -- still on the element (a part without events of its own): look again shortly
        c.checking = true
        ns.After(0.4, function() ctlCheck(c) end)
        return
    end
    c.hover = false
    ctlApply(c)
end

local function ctlEnter(c)
    if Movers.active or (c.opts.secure and InCombatLockdown()) then return end
    c.hover = true
    ctlApply(c)
end
local function ctlLeave(c)
    if c.checking then return end
    c.checking = true
    -- a short grace: room to reach the strip just above the element
    ns.After(0.25, function() ctlCheck(c) end)
end

local function ctlHover(c, f)
    if not f or not f.HookScript or c.hooked[f] then return end
    c.hooked[f] = true
    f:HookScript("OnEnter", function() ctlEnter(c) end)
    f:HookScript("OnLeave", function() ctlLeave(c) end)
end

-- parts of the element with mouse events of their own (secure ones are left alone)
local function hookTree(c, f, depth)
    if depth > 2 or not f.GetChildren then return end
    for _, child in ipairs({ f:GetChildren() }) do
        if child ~= c.strip and not (child.IsProtected and child:IsProtected()) then
            if child.IsMouseEnabled and child:IsMouseEnabled() then ctlHover(c, child) end
            hookTree(c, child, depth + 1)
        end
    end
end

function Movers.Controls(key, frame, opts)
    opts = opts or {}
    local c = { key = key, frame = frame, opts = opts, size = opts.size or 16, hooked = {} }
    local strip = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    c.strip = strip
    if not opts.inside then UI.Skin(strip, "bg", "border") end
    strip:SetFrameLevel((frame:GetFrameLevel() or 1) + 25)
    strip:SetClampedToScreen(true)
    local p = opts.point or (opts.inside and { "TOPRIGHT", frame, "TOPRIGHT", -4, -4 } or { "BOTTOMRIGHT", frame, "TOPRIGHT", 0, 2 })
    c.point = p
    strip:SetPoint(p[1], p[2] or frame, p[3] or p[1], p[4] or 0, p[5] or 0)
    local function blocked()
        if opts.secure and InCombatLockdown() then ns.Print(L.MOVE_CTL_COMBAT); return true end
    end
    if opts.close then
        c.close = UI.IconButton(strip, "x", c.size, function()
            if blocked() then return end
            c.hover = false
            strip:Hide()
            ns.Safe(opts.close)
        end)
        c.close.tip, c.close.tipLines = L.CLOSE, opts.closeTip
    end
    if opts.lock ~= false then
        c.lock = Movers.LockButton(key, frame, strip, c.size)
        local cover = locks[key] and locks[key].cover
        if cover then ctlHover(c, cover) end
    end
    if opts.settings then
        c.gear = UI.IconButton(strip, "settings", c.size, function() ns.Safe(opts.settings) end)
        c.gear.tip = L.MOVE_OPTIONS
    end
    local function toggleMin()
        if blocked() then return end
        local now = not minState(c)
        if not opts.minimized then Movers.SetMinimized(key, now) end
        ns.Safe(opts.minimize, now)
        ctlPaint(c)
    end
    if opts.minimize then
        c.min = UI.IconButton(strip, "minus", c.size, toggleMin)
    end
    -- "⋮": every action of the element in one menu (options, size,
    -- minimise, reset position, close – the padlock stays in the corner)
    c.more = UI.MoreButton(strip, function(btn)
        local a = anchors[key]
        local title = (a and a.label) or opts.title or L.MORE_OPTIONS
        local entries = Movers.MenuEntries(title, a and a.opts or { settings = opts.settings }, nil, btn)
        -- the strip's own options when the anchor has none
        if a and opts.settings and not a.opts.settings then
            table.insert(entries, 2, { text = L.MOVE_OPTIONS, func = opts.settings })
        end
        -- (lock / unlock: only the padlock in the element's corner, not twice)
        if opts.minimize then
            local mini = minState(c)
            entries[#entries + 1] = { text = mini and L.MOVE_CTL_EXPAND or L.MINIMIZE, func = toggleMin }
        end
        if a then
            entries[#entries + 1] = { divider = true }
            entries[#entries + 1] = { text = L.MOVE_RESET, func = function() Movers.Reset(key) end }
        end
        if opts.close then
            entries[#entries + 1] = { divider = true }
            entries[#entries + 1] = { text = L.CLOSE, color = "bad", func = function()
                if blocked() then return end
                c.hover = false
                strip:Hide()
                ns.Safe(opts.close)
            end }
        end
        UI.ContextMenu(entries)
    end, L.MORE_OPTIONS, c.size)
    for _, b in ipairs({ c.close or false, c.lock or false, c.gear or false, c.min or false, c.more }) do
        if b then
            b:SetFrameLevel(strip:GetFrameLevel() + 2)
            ctlHover(c, b)
        end
    end
    -- fade in (an animation group: runs only for the moment it plays)
    if strip.CreateAnimationGroup then
        local g = strip:CreateAnimationGroup()
        local an = g:CreateAnimation("Alpha")
        if an.SetFromAlpha then an:SetFromAlpha(0); an:SetToAlpha(1) elseif an.SetChange then an:SetChange(1) end
        an:SetDuration(0.15)
        c.fade = g
    end
    ctlHover(c, frame)
    hookTree(c, frame, 1)
    frame:HookScript("OnHide", function() c.hover = false end)
    function c:Hover(f) ctlHover(self, f) end
    function c:Refresh() ctlPaint(self); ctlApply(self) end
    ctlPaint(c)
    strip:Hide()
    controls[key] = controls[key] or {}
    table.insert(controls[key], c)
    return c
end

function Movers.ControlsRefresh(key)
    -- (the lock shows on the strip only while unlocked: lay it out again)
    for _, c in ipairs(controls[key] or {}) do ctlPaint(c); ctlApply(c) end
end
Movers.controls = controls

-- unlock mode and combat (secure elements) put the strips away
local function stripsAway()
    for _, list in pairs(controls) do for _, c in ipairs(list) do c.hover = false; ctlApply(c) end end
end
ns.On("PLAYER_REGEN_DISABLED", stripsAway)
ns.On("LG_MOVERS", stripsAway)

---------------------------------------------------------------------------
-- Alt + drag: every visible HUD element moves without unlock mode.
-- Only while Alt is held (MODIFIER_STATE_CHANGED – nothing runs otherwise) a
-- transparent grab layer lies over each visible element. Dragging it moves the
-- element's anchor (or the anchor it is docked to) and saves the spot like
-- unlock mode, without grid snapping (Alt = free placement). Without Alt the
-- layers are hidden, so the elements' own clicks – the secure blessing
-- buttons too – stay exactly as they are. Secure elements: never in combat.
--   anchor option altFrames = fn() -> { frames }  frames placed at the holder
--                                                  without Movers.Attach (toasts)
--   Movers.AltTarget(frame, { save = fn(frame), label = text | fn, when = fn,
--                             menu = fn(grab) })   elements with a position
--                                                  of their own (cooldown displays)
--   Movers.MarkAlt(frame)   the frame's tooltips get the "Alt + drag" line
---------------------------------------------------------------------------
local extras = {}     -- Movers.AltTarget entries
local grabsShown = {} -- grab layers out right now
local altHinted = false

function Movers.MarkAlt(frame) if frame then altOwners[frame] = true end end

function Movers.AltTarget(frame, opts)
    if not frame then return end
    extras[#extras + 1] = { frame = frame, opts = opts or {} }
    altOwners[frame] = true
end

local function isSecure(f)
    if not f or not f.IsProtected then return false end
    local ok, p = pcall(f.IsProtected, f)
    return ok and p and true or false
end

local function anchorSecure(a)
    if isSecure(a.holder) then return true end
    for _, f in ipairs(a.frames or {}) do if isSecure(f) then return true end end
    return false
end

-- the anchor a frame really sits at: its own, or the one it is docked to
-- (quick actions at the notifications, loot master list at the trade timers)
local function anchorKeyOf(frame, key)
    local f = frame
    for _ = 1, 4 do
        local ok, _, rel = pcall(f.GetPoint, f, 1)
        if not ok or type(rel) ~= "table" or rel == UIParent then break end
        local k = holderKeys[rel]
        if k then return k end
        f = rel
    end
    return key
end

-- a holder that is the element itself (quick actions): it has shown children of its own
local function holderInUse(a)
    if not a.holder:IsVisible() or not a.holder.GetChildren then return false end
    for _, child in ipairs({ a.holder:GetChildren() }) do
        if child ~= a.overlay and not child.lgGrabOf and child.IsShown and child:IsShown() then return true end
    end
    return false
end

local function usable(f)
    return f and f.IsVisible and f:IsVisible() and (f:GetWidth() or 0) > 1 and (f:GetHeight() or 0) > 1
end

-- everything that can be grabbed right now: { frame, key } or { frame, extra }
function Movers.AltTargets()
    local list = {}
    for _, key in ipairs(order) do
        local a = anchors[key]
        local frames = a.frames
        if a.opts.altFrames then
            local ok, r = pcall(a.opts.altFrames)
            frames = ok and r or nil
        elseif (not frames or #frames == 0) and holderInUse(a) then
            frames = { a.holder }
        end
        for _, f in ipairs(frames or {}) do
            if usable(f) then list[#list + 1] = { frame = f, key = anchorKeyOf(f, key) } end
        end
    end
    for _, x in ipairs(extras) do
        local want = usable(x.frame)
        if want and x.opts.when then
            local ok, v = pcall(x.opts.when)
            want = ok and v and true or false
        end
        if want then list[#list + 1] = { frame = x.frame, extra = x } end
    end
    return list
end

local hideGrabs

local function grabLabel(t)
    if t.extra then
        local l = t.extra.opts.label
        if type(l) == "function" then local ok, v = pcall(l); l = ok and v or nil end
        return l or L.MOVE_ELEMENTS
    end
    local a = anchors[t.key]
    return a and a.label or L.MOVE_ELEMENTS
end

local function grabStop(self)
    local mover = self.moving
    if not mover then return end
    self.moving = nil
    mover:StopMovingOrSizing()
    local t = self.target
    if t.extra then
        if t.extra.opts.save then ns.Safe(t.extra.opts.save, mover) end
    elseif anchors[t.key] then
        positions()[t.key] = Movers.Snap(mover, true)
        Movers.Follow(t.key)
    end
    -- Alt let go during the drag: the layers go now
    if not Movers.FreeKey() then hideGrabs() end
end

local function grabStart(self)
    local t = self.target
    if not t then return end
    if self.secure and InCombatLockdown() then ns.Print(L.MOVE_ALT_COMBAT); return end
    local mover = t.extra and t.extra.frame or (anchors[t.key] and anchors[t.key].holder)
    if not mover then return end
    if mover.IsMovable and not mover:IsMovable() then mover:SetMovable(true) end
    GameTooltip:Hide()
    self.moving = mover
    mover:StartMoving()
end

local function grabFor(f)
    local g = f.lgGrab
    if g then return g end
    g = CreateFrame("Button", nil, f)
    g.lgGrabOf = f
    g.lgKeepMouse = true   -- (click-through elements are still grabbed with Alt)
    g:SetAllPoints(f)
    g:EnableMouse(true)
    g:RegisterForDrag("LeftButton")
    -- clicks land here while Alt is held (nothing of the element fires); right-click = options
    g:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    g:SetScript("OnDragStart", grabStart)
    g:SetScript("OnDragStop", grabStop)
    g:SetScript("OnClick", function(self, button)
        if button ~= "RightButton" then return end
        local t = self.target
        if t and t.extra then
            if t.extra.opts.menu then ns.Safe(t.extra.opts.menu, self) end
        elseif t and anchors[t.key] then
            local a = anchors[t.key]
            Movers.Menu(a.label, a.opts, function() Movers.Reset(t.key) end, self)
        end
    end)
    g:SetScript("OnEnter", function(self)
        if self.target then UI.Tooltip(self, grabLabel(self.target), { L.MOVE_ALT_DRAG_TIP }) end
    end)
    g:SetScript("OnLeave", function() GameTooltip:Hide() end)
    g:SetScript("OnHide", function(self) if self.moving then grabStop(self) end end)
    g:Hide()
    f.lgGrab = g
    return g
end

local function showGrabs()
    if Movers.active then return end
    local combat = InCombatLockdown()
    for _, t in ipairs(Movers.AltTargets()) do
        local secure = (t.key and anchors[t.key] and anchorSecure(anchors[t.key])) or isSecure(t.frame)
        if secure and combat then
            -- the element stays as it is; one hint per fight when Alt is pressed over it
            if not altHinted and t.frame.IsMouseOver and t.frame:IsMouseOver() then
                altHinted = true
                ns.Print(L.MOVE_ALT_COMBAT)
            end
        else
            local g = grabFor(t.frame)
            g.target, g.secure = t, secure
            g:SetFrameLevel(math.min(9000, (t.frame:GetFrameLevel() or 1) + 60))
            if not g:IsShown() then grabsShown[#grabsShown + 1] = g end
            g:Show()
        end
    end
end

hideGrabs = function(all)
    for i = #grabsShown, 1, -1 do
        local g = grabsShown[i]
        if all or not g.moving then
            if g.moving then grabStop(g) end
            g:Hide()
            table.remove(grabsShown, i)
        end
    end
end
Movers.HideGrabs = hideGrabs
Movers.ShowGrabs = showGrabs
Movers.grabs = grabsShown

ns.On("MODIFIER_STATE_CHANGED", function(_, key)
    if not tostring(key):find("SHIFT") then return end
    if Movers.FreeKey() then showGrabs() else hideGrabs() end
end)
-- the fight starts (still allowed here): secure elements are put down and lose their layer
ns.On("PLAYER_REGEN_DISABLED", function()
    altHinted = false
    for i = #grabsShown, 1, -1 do
        local g = grabsShown[i]
        if g.secure then
            if g.moving then grabStop(g) end
            g:Hide()
            table.remove(grabsShown, i)
        end
    end
end)
ns.On("LG_MOVERS", function() hideGrabs(true) end)

-- "Alt + drag: move" under the tooltips of movable elements (not in combat, not in unlock mode)
local tipBusy, tipDone = false, false
local function ownedByElement(owner)
    local f = owner
    for _ = 1, 5 do
        if type(f) ~= "table" then return false end
        if f.lgGrabOf then return false end
        if altOwners[f] then return true end
        f = f.GetParent and f:GetParent() or nil
    end
    return false
end
function Movers.TooltipHint(tip)
    if tipBusy or tipDone or Movers.active or InCombatLockdown() then return end
    local owner = tip.GetOwner and tip:GetOwner()
    if not owner or not ownedByElement(owner) then return end
    tipDone, tipBusy = true, true
    tip:AddLine(Theme.HexColor("muted", L.MOVE_ALT_LINE))
    tip:Show()
    tipBusy = false
end
if GameTooltip and hooksecurefunc then
    pcall(hooksecurefunc, GameTooltip, "Show", function(self) Movers.TooltipHint(self) end)
    pcall(hooksecurefunc, GameTooltip, "SetOwner", function() tipDone = false end)
    if GameTooltip.HookScript then pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipCleared", function() tipDone = false end) end
end

-- drag an element directly (its own lock, outside unlock mode): the
-- placeholder's holder follows the mouse, the drop snaps like in unlock mode
-- (magnet to other elements and the centre lines, grid when switched on)
function Movers.StartDrag(key)
    local a = anchors[key]
    if not a or Movers.dragging then return false end
    if InCombatLockdown() and anchorSecure(a) then ns.Print(L.MOVE_ALT_COMBAT); return false end
    if not a.holder:IsMovable() then a.holder:SetMovable(true) end
    a.holder:StartMoving()
    Movers.dragging = key
    return true
end
function Movers.StopDrag(key)
    local a = anchors[key or Movers.dragging]
    if not a or not Movers.dragging then return end
    Movers.dragging = nil
    a.holder:StopMovingOrSizing()
    positions()[a.key] = Movers.Snap(a.holder, Movers.FreeKey())
    Movers.Follow(a.key)
end
