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
function Movers.FreeKey() return IsAltKeyDown and IsAltKeyDown() and true or false end

local function settings()
    local s = ns.Database.Settings()
    s.movers = s.movers or {}
    local m = s.movers
    if m.grid == nil then m.grid = true end
    if m.snap == nil then m.snap = true end
    -- faint previews in the placeholders: off unless switched on in the unlock bar (Ben)
    if m.previews == nil then m.previews = false end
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
        if center then
            local r, g, b = Theme.Color("accent")
            t:SetColorTexture(r, g, b, 0.55)
        else
            t:SetColorTexture(1, 1, 1, 0.07)
        end
        if vertical then
            t:SetPoint("TOP", grid, "TOP", offset, 0)
            t:SetPoint("BOTTOM", grid, "BOTTOM", offset, 0)
            t:SetWidth(1)
        else
            t:SetPoint("LEFT", grid, "LEFT", 0, offset)
            t:SetPoint("RIGHT", grid, "RIGHT", 0, offset)
            t:SetHeight(1)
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
local function buildBar()
    bar = UI.Panel(UIParent, "bg", "border")
    UI.Float(bar)
    bar:SetSize(980, 60)
    bar:SetPoint("TOP", UIParent, "TOP", 0, -40)
    bar:EnableMouse(true)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
    local icon = UI.Icon(bar, "move", 16, "accent")
    icon:SetPoint("TOPLEFT", 14, -10)
    local title = UI.Text(bar, 14, "text")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText(L.MOVE_ELEMENTS)
    bar.alt = UI.Text(bar, 11, "muted")
    bar.alt:SetPoint("LEFT", title, "RIGHT", 12, 0)
    bar.alt:SetText(Theme.HexColor("accent", "Alt") .. "  " .. L.MOVE_ALT_HINT)
    bar.hint = UI.Text(bar, 11, "muted")
    bar.hint:SetPoint("BOTTOMLEFT", 14, 9)
    bar.hint:SetPoint("RIGHT", bar, "RIGHT", -270, 0)
    bar.hint:SetJustifyH("LEFT")
    bar.hint:SetWordWrap(false)
    local lock = UI.Button(bar, L.MOVE_LOCK, 96, 28, function() ns.Window.ToggleMovers() end, "x")
    lock:SetPoint("RIGHT", -8, 0)
    if lock.SetBackdropColor then
        local r, g, b = Theme.Color("accent")
        lock:SetBackdropColor(r * 0.55, g * 0.55, b * 0.55, 1)
        lock:SetBackdropBorderColor(r, g, b, 1)
    end
    local reset = UI.Button(bar, L.MOVE_RESET_ALL, 120, 28, function()
        Movers.ResetAll()
        if ns.CooldownBars then for _, key in ipairs(ns.CooldownBars.Keys()) do ns.CooldownBars.ResetPosition(key) end end
    end, "rotate-ccw")
    reset:SetPoint("RIGHT", lock, "LEFT", -6, 0)
    local sizes = UI.Segmented(bar, 96, { { value = 8, text = "8" }, { value = 16, text = "16" }, { value = 32, text = "32" } },
        function() return settings().size end, function(v) settings().size = v; Movers.Refresh() end)
    sizes:SetPoint("TOPRIGHT", reset, "TOPLEFT", -10, 8)
    local snapCheck = UI.Check(bar, L.MOVE_SNAP, function() return settings().snap end,
        function(v) settings().snap = v end, L.MOVE_SNAP_TIP)
    snapCheck:SetPoint("RIGHT", sizes, "LEFT", -14, 0)
    local gridCheck = UI.Check(bar, L.MOVE_GRID, function() return settings().grid end,
        function(v) settings().grid = v; Movers.Refresh() end)
    gridCheck:SetPoint("RIGHT", snapCheck, "LEFT", -14, 0)
    local previewCheck = UI.Check(bar, L.MOVE_PREVIEWS, function() return settings().previews end,
        function(v)
            settings().previews = v and true or false
            Movers.Refresh()
            -- the elements' own samples follow the switch
            if Movers.active then
                if ns.Cooldowns and ns.Cooldowns.SetPreview then ns.Cooldowns.SetPreview(settings().previews) end
                ns.Fire("LG_MOVERS", true)
                ns.Fire("LG_COOLDOWNS")
            end
        end, L.MOVE_PREVIEWS_TIP)
    previewCheck:SetPoint("RIGHT", gridCheck, "LEFT", -14, 0)
    bar.checks = { previewCheck, gridCheck, snapCheck, sizes }

    -- arrow keys move the picked element (Shift: one grid step)
    bar:EnableKeyboard(true)
    bar:SetScript("OnKeyDown", function(self, key)
        local o = Movers.selected
        local dx = (key == "LEFT" and -1) or (key == "RIGHT" and 1) or 0
        local dy = (key == "DOWN" and -1) or (key == "UP" and 1) or 0
        local handled = o and o:IsShown() and (dx ~= 0 or dy ~= 0)
        if key == "ESCAPE" and o then Movers.Select(nil); handled = true end
        if not InCombatLockdown() and self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, not handled) end
        if handled and o.nudge then
            local step = IsShiftKeyDown() and settings().size or 1
            o.nudge(dx * step, dy * step)
        end
    end)
end

function Movers.UpdateHint()
    if not bar then return end
    local o = Movers.selected
    if o and o:IsShown() then
        bar.hint:SetText(Theme.HexColor("accent", o.labelText or "") .. "  " .. L.MOVE_HINT_PICKED)
    else
        bar.hint:SetText(L.MOVE_HINT_BAR)
    end
end

function Movers.Refresh()
    local active = Movers.active
    if active and not bar then buildBar() end
    if bar then
        bar:SetShown(active)
        if active then for _, c in ipairs(bar.checks) do c:Refresh() end end
        if not active then Movers.selected = nil end
        Movers.UpdateHint()
    end
    if active and settings().grid then drawGrid(); grid:Show() elseif grid then grid:Hide() end
end

-- Unlock mode with "Previews" on: elements show their sample content (cooldown
-- displays, run timer, quick actions …). Off: only the placeholders show.
function Movers.ShowSamples()
    return Movers.active == true and settings().previews == true
end

function Movers.SetActive(on)
    Movers.active = on and true or false
    Movers.Refresh()
    ns.Fire("LG_MOVERS", Movers.active)
end

---------------------------------------------------------------------------
-- Snapping: re-anchors the frame TOPLEFT to UIParent BOTTOMLEFT on the grid
---------------------------------------------------------------------------
function Movers.Snap(f, noSnap)
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not top then
        local point, _, rel, x, y = f:GetPoint()
        return { point, rel, x, y }
    end
    local ratio = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local x, y = left * ratio, top * ratio
    local s = settings()
    if s.snap and not noSnap and not Movers.FreeKey() then
        -- snap relative to the screen centre (the grid's origin)
        local cx, cy = (UIParent:GetWidth() or 0) / 2, (UIParent:GetHeight() or 0) / 2
        x = cx + math.floor((x - cx) / s.size + 0.5) * s.size
        y = cy + math.floor((y - cy) / s.size + 0.5) * s.size
    end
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

local function placeHolder(a)
    a.holder:ClearAllPoints()
    local p = positions()[a.key] or a.default
    a.holder:SetPoint(p[1], UIParent, p[2], p[3], p[4])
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
        self:SetScript("OnUpdate", dragTick)
    end)
    o:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.dragging = nil
        a.holder:StopMovingOrSizing()
        positions()[key] = Movers.Snap(a.holder)
        Movers.Follow(key)
        paintCoords(self)
    end)
    o.menu = function(self) Movers.Menu(a.label, a.opts, function() Movers.Reset(key) end, self) end
    o.nudge = function(dx, dy)
        local left, top = a.holder:GetLeft(), a.holder:GetTop()
        if not left or not top then return end
        a.holder:ClearAllPoints()
        a.holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + dx, top + dy)
        positions()[key] = Movers.Snap(a.holder, true)
        Movers.Follow(key)
        paintCoords(o)
    end
    o:HookScript("OnHide", function(self)
        if self.dragging then self:SetScript("OnUpdate", nil); self.dragging = nil; a.holder:StopMovingOrSizing() end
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
        if a.opts.scalable then f:SetScale(scales()[key] or 1) end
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
    editor:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    editor:Show()
end
Movers.OpenEditor = openEditor

function Movers.Menu(title, opts, reset, anchor)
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
    if opts.extra then for _, e in ipairs(opts.extra) do entries[#entries + 1] = e end end
    entries[#entries + 1] = { divider = true }
    entries[#entries + 1] = { text = L.MOVE_RESET, func = reset }
    UI.ContextMenu(entries)
end

-- the faint preview: only in unlock mode, only while the element itself is not shown
local function updatePreview(a)
    local o = a.overlay
    local want = Movers.active == true and settings().previews == true and not a.disabled and a.opts.preview ~= false and not anyShown(a)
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

function Movers.Attach(key, frame)
    local a = anchors[key]
    if not a then
        if not frame:GetPoint() then frame:SetPoint("CENTER") end
        return
    end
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

function Movers.Reset(key)
    local a = anchors[key]
    if not a then return end
    positions()[key] = nil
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
        a.overlay:SetShown(Movers.active == true and not a.disabled)
        updatePreview(a)
    end
end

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

---------------------------------------------------------------------------
-- Lock button on a single element: unlocks just this element so it can be
-- dragged where it sits, without the "Move elements" mode.
--   Movers.LockButton(key, frame, parent, size) -> icon button
-- While unlocked a tinted cover lies over the element (its own clicks pause),
-- right-click on the cover opens the element's menu. Combat and the
-- "Move elements" mode lock it again.
---------------------------------------------------------------------------
local locks = {}   -- [key] = { button, cover, unlocked }

local function paintLock(l)
    local r, g, b = Theme.Color("accent")
    Theme.SetIcon(l.button.icon, l.unlocked and "lock-open" or "lock")
    if l.unlocked then
        l.button.icon:SetVertexColor(r, g, b)
        l.cover:SetBackdropColor(r, g, b, 0.22)
        l.cover:SetBackdropBorderColor(r, g, b, 1)
        l.button.tip, l.button.tipLines = L.MOVE_LOCK_ONE, { L.MOVE_LOCK_ONE_TIP }
    else
        l.button.icon:SetVertexColor(Theme.Color("textDim"))
        l.button.tip, l.button.tipLines = L.MOVE_UNLOCK_ONE, { L.MOVE_UNLOCK_ONE_TIP }
    end
    l.cover:SetShown(l.unlocked)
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

function Movers.LockButton(key, frame, parent, size)
    local l = { unlocked = false }
    l.button = UI.IconButton(parent or frame, "lock", size or 16, function() Movers.SetUnlocked(key, not l.unlocked) end)
    local cover = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    cover:SetAllPoints()
    cover:SetFrameLevel(frame:GetFrameLevel() + 20)
    cover:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    cover:EnableMouse(true)
    cover:RegisterForDrag("LeftButton")
    -- no text on the cover (it would sit on the element's own texts): the hint is a tooltip
    cover:SetScript("OnEnter", function(self) UI.Tooltip(self, L.MOVE_DRAG_HINT, { L.CD_MOVER_HINT, L.MOVE_ALT_HINT }) end)
    cover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cover:SetScript("OnDragStart", function()
        local a = anchors[key]
        if not a or (InCombatLockdown and InCombatLockdown()) then return end
        a.holder:StartMoving()
    end)
    cover:SetScript("OnDragStop", function()
        local a = anchors[key]
        if not a then return end
        a.holder:StopMovingOrSizing()
        positions()[key] = Movers.Snap(a.holder)
        Movers.Follow(key)
    end)
    cover:SetScript("OnMouseUp", function(self, button)
        local a = anchors[key]
        if button == "RightButton" and a then Movers.Menu(a.label, a.opts, function() Movers.Reset(key) end, self) end
    end)
    cover:Hide()
    l.cover = cover
    -- the button stays clickable above the cover
    l.button:SetFrameLevel(cover:GetFrameLevel() + 5)
    locks[key] = l
    paintLock(l)
    return l.button
end

local function lockAll() for key in pairs(locks) do Movers.SetUnlocked(key, false) end end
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
-- ctl.lock / ctl.close / ctl.min / ctl.gear are the buttons; ctl:Hover(f) adds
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

local function ctlLayout(c)
    local list = {}
    for _, b in ipairs({ c.min or false, c.gear or false, c.lock or false, c.close or false }) do
        if b then
            local show = true
            if b == c.lock and c.opts.lockShown then show = c.opts.lockShown() and true or false end
            b:SetShown(show)
            if show then list[#list + 1] = b end
        end
    end
    -- right to left: close, lock, gear, minimise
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

local function ctlApply(c)
    local unlocked = c.lock ~= nil and Movers.IsUnlocked(c.key)
    local show = (c.hover or unlocked) and not Movers.active and not (c.opts.secure and InCombatLockdown())
    if show and not c.strip:IsShown() then
        ctlPaint(c)
        c.strip:Show()
        if c.fade then c.fade:Stop(); c.fade:Play() end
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
    if opts.minimize then
        c.min = UI.IconButton(strip, "minus", c.size, function()
            if blocked() then return end
            local now = not minState(c)
            if not opts.minimized then Movers.SetMinimized(key, now) end
            ns.Safe(opts.minimize, now)
            ctlPaint(c)
        end)
    end
    for _, b in ipairs({ c.close or false, c.lock or false, c.gear or false, c.min or false }) do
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
    for _, c in ipairs(controls[key] or {}) do ctlApply(c) end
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
    if not tostring(key):find("ALT") then return end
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

-- /lg test controls: the sample run timer with its strip out for a few seconds
function Movers.TestControls()
    ns.Print(L.MOVE_CTL_TEST)
    if ns.RunsTimer then ns.RunsTimer.Test() end
    ns.After(0.2, function()
        for _, c in ipairs(controls.runTimer or {}) do
            c.hover = true
            ctlApply(c)
            ns.After(5, function() ctlLeave(c) end)
        end
    end)
end
