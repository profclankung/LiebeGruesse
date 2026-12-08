-- Main window: brand and grouped navigation on the left, page header with
-- opacity/scale controls, page area and a footer with Reload UI / Close.
local _, ns = ...
local UI, Theme = ns.UI, ns.Theme
local L = ns.L

local Window = {}
ns.Window = Window
local pages, pageList = {}, {}
local frame, current

local SIDEBAR_W, HEADER_H, FOOTER_H = 240, 104, 64
local SEARCH_STRIP_H = 44
local HEADER_SLIDER_W = 96
-- page search: top right of the page area; pages keep this corner free
Window.SEARCH_W, Window.SEARCH_H = 220, 26
Window.SEARCH_RESERVE = 220 + 14

Window.SECTIONS = {
    { key = "guild", title = "SECTION_GUILD" },
    { key = "raid", title = "SECTION_RAID" },
    { key = "forever", title = "SECTION_FOREVER" },
    { key = "me", title = "SECTION_ME" },
    { key = "settings", title = "SECTION_SETTINGS" },
}

-- builder(content, page) runs the first time the page is shown; page.OnShow()
-- runs every time. opts: section, icon
function UI.AddPage(key, title, order, builder, opts)
    opts = opts or {}
    local page = { key = key, title = title, order = order or 50, builder = builder,
        section = opts.section or "guild", icon = Theme.PageIcon(key) or opts.icon or "sparkles", hidden = opts.hidden, module = opts.module,
        visible = opts.visible, badge = opts.badge, newIn = opts.new }
    -- "NEW" next to the entry until the page is opened (opts.new = the version
    -- that brought or changed it; a later version can show it again)
    if opts.new then
        local own = opts.badge
        page.badge = function()
            local b = own and own()
            if b then return b end
            local seen = ns.db and ns.Database.Settings().seenNew
            if seen and seen[key] == opts.new then return nil end
            return ns.L.PAGE_BADGE_NEW
        end
    end
    pages[key] = page
    pageList[#pageList + 1] = page
    table.sort(pageList, function(a, b) return a.order < b.order end)
    if frame then Window.BuildNav() end
    return page
end

function Window.Page(key) return pages[key] end
function Window.Frame() return frame end
-- keys of the pages a player can open, in sidebar order (performance test)
function Window.PageKeys()
    local out = {}
    for _, p in ipairs(pageList) do if Window.PageVisible(p) then out[#out + 1] = p.key end end
    return out
end

-- newer addon version confirmed (nil: none): chip next to the version
local pendingUpdate
-- the addon's CPU time (the game's profiler; nil where the game has none)
function Window.CPUAvailable()
    return C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric and Enum and Enum.AddOnProfilerMetric
        and Enum.AddOnProfilerMetric.RecentAverageTime and true or false
end
function Window.CPU()
    if not Window.CPUAvailable() then return nil end
    local ok, ms = pcall(C_AddOnProfiler.GetAddOnMetric, ns.name, Enum.AddOnProfilerMetric.RecentAverageTime)
    if not ok or not ns.Num(ms) then return nil end
    local fps = GetFramerate and GetFramerate() or 0
    local pct = (ns.Num(fps) and fps > 0) and ms / (1000 / fps) * 100 or 0
    return ms, pct
end
function Window.UpdateCPU()
    if not frame or not frame.cpuText then return end
    local ms, pct = Window.CPU()
    frame.cpuText:SetText(ms and ("CPU %.2f ms · %.1f%%"):format(ms, pct) or "")
end

function Window.SetUpdate(v)
    pendingUpdate = v
    if not frame or not frame.updChip then return end
    local chip = frame.updChip
    chip.v = v
    if v then
        chip.text:SetText(v)
        chip:SetWidth(4 + 10 + 3 + math.max(20, chip.text:GetStringWidth() or 30) + 5)
    end
    chip:SetShown(v ~= nil and not frame.compact)
    frame.updDot:SetShown(v ~= nil and frame.compact == true)
end

function UI.RemovePage(key)
    pages[key] = nil
    for i, p in ipairs(pageList) do if p.key == key then table.remove(pageList, i) break end end
end

local function settings() return ns.Database.Settings() end

-- Pages can be switched off in the settings (modules) or limited by a rule
-- in the menu: also pages of switched-off modules (dimmed, with the power button)
function Window.InNav(page)
    if page.hidden then return false end
    if page.visible and not page.visible() then return false end
    return true
end
function Window.ModuleOn(page)
    return not (page and page.module and ns.db and not ns.Database.ModuleOn(page.module))
end
-- power button: switches the page's module on or off
function Window.ToggleModule(page)
    if not (page and page.module and ns.db) then return end
    local on = ns.Database.ModuleOn(page.module)
    if on and current == page then
        if page.frame then page.frame:Hide() end
        current = nil
        for _, p in ipairs(pageList) do
            if p ~= page and p.section ~= "top" and Window.PageVisible(p) then Window.Show(p.key); break end
        end
    end
    ns.Database.SetModule(page.module, not on)
end

function Window.PageVisible(page)
    if page.hidden then return false end
    if page.module and ns.db and not ns.Database.ModuleOn(page.module) then return false end
    if page.visible and not page.visible() then return false end
    return true
end

-- Window scale (like the UI addon's panel scale): every change glides for a
-- moment about a pin – the slider that changed it (so it stays under the
-- cursor), the cursor (Shift + mouse wheel) or the window's centre. Each step
-- of the glide re-lays the whole window: when one step costs more than a
-- frame, the glide jumps to its end instead of stuttering.
local SCALE_DUR, STEP_BUDGET_MS = 0.12, 12
local scaler, glide
local function pinPoint(pin)
    local cx, cy
    if pin == "cursor" then
        local s = frame:GetEffectiveScale()
        local x, y = GetCursorPosition()
        cx, cy = x / s, y / s
    elseif pin and pin.GetCenter then
        cx, cy = pin:GetCenter()
    end
    if not cx or not cy then cx, cy = frame:GetCenter() end
    return cx, cy
end
-- the pin's screen spot back where it was at the window's current scale;
-- final: kept as "centre of the screen + offset" like a dragged window
local function holdPin(g, final)
    local s = frame:GetEffectiveScale()
    local x, y = g.px / s - g.ox, g.py / s - g.oy
    frame:ClearAllPoints()
    if final then
        local k = UIParent:GetEffectiveScale() / s
        x = x + (frame:GetWidth() - UIParent:GetWidth() * k) / 2
        y = y + (frame:GetHeight() - UIParent:GetHeight() * k) / 2
        frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
        local win = settings().window
        win.point, win.x, win.y = "CENTER", x, y
    else
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    end
end
local function setScale(to, pin)
    local from = frame:GetScale() or 1
    if math.abs(to - from) < 0.001 and not glide then return end
    local g = { from = from, to = to, t = 0 }
    local cx, cy = pinPoint(pin)
    local l, b = frame:GetLeft(), frame:GetBottom()
    if cx and cy and l and b then
        local s = frame:GetEffectiveScale()
        g.ox, g.oy, g.px, g.py = cx - l, cy - b, cx * s, cy * s
    end
    local function step(s, final)
        frame:SetScale(s)
        if g.px then holdPin(g, final) end
    end
    if not frame:IsShown() or not (UI.Motion and UI.Motion.On and UI.Motion.On()) then
        glide = nil
        if scaler then ns.OnUpdate(scaler, "Window.lua: scale", nil) end
        step(to, true)
        return
    end
    -- a new target mid-glide carries on from where the window is now
    glide = g
    scaler = scaler or CreateFrame("Frame")
    ns.OnUpdate(scaler, "Window.lua: scale", function(self, elapsed)
        g.t = g.t + elapsed
        local p = math.min(1, g.t / SCALE_DUR)
        local done = p >= 1
        local t0 = debugprofilestop and debugprofilestop()
        step(done and g.to or (g.from + (g.to - g.from) * p * (2 - p)), done)
        -- too heavy for a glide: straight to the end
        if not done and t0 and debugprofilestop() - t0 > STEP_BUDGET_MS then
            step(g.to, true)
            done = true
        end
        if done then
            ns.OnUpdate(self, "Window.lua: scale", nil)
            glide = nil
        end
    end)
end

-- the header's scale control lights up (Shift + wheel elsewhere changed it)
local function flashScale()
    local f = frame and frame.scaleFlash
    if not f then return end
    local r, g, b = Theme.Color("accent")
    f:SetBackdropBorderColor(r, g, b, 1)
    f:Show()
    f.anim:Stop(); f.anim:Play()
end

local function applyLook(pin)
    if not frame then return end
    local theme = settings().theme
    setScale(theme.windowScale or 1, pin)
    frame:SetAlpha(theme.windowAlpha or 1)
end
-- pin: the slider that changed the scale, "cursor" or nil (the centre)
function Window.ApplyLook(pin) applyLook(pin) end

-- one 5 % step of the window scale (delta > 0 grows) about pin; true when it changed
function Window.StepScale(delta, pin)
    local theme = settings().theme
    local cur = (theme.windowScale or 1) * 100
    local v = delta > 0 and (math.floor(cur / 5 + 1e-6) * 5 + 5) or (math.ceil(cur / 5 - 1e-6) * 5 - 5)
    v = math.max(75, math.min(Window.MaxScale() * 100, v))
    if math.abs(v - cur) < 0.01 then return false end
    theme.windowScale = v / 100
    applyLook(pin)
    if frame and frame.scaleSlider then frame.scaleSlider:Refresh() end
    return true
end

-- Shift + mouse wheel anywhere in the window: one step about the cursor
-- (the scroll areas ask this first; true = the wheel was used here)
function Window.ShiftWheel(region, delta)
    if not (frame and frame:IsShown() and IsShiftKeyDown and IsShiftKeyDown()) then return false end
    local p, n = region, 0
    while p and p ~= frame and n < 40 do p = p:GetParent(); n = n + 1 end
    if p ~= frame then return false end
    if Window.StepScale(delta, "cursor") then flashScale() end
    return true
end

local function create()
    local win = settings().window
    frame = UI.Panel(UIParent, "bg", "borderDim")
    frame:SetSize(win.w or 1160, win.h or 760)
    frame:SetPoint(win.point or "CENTER", UIParent, win.point or "CENTER", win.x or 0, win.y or 0)
    -- above most HUD elements; addon popups (DIALOG) still open on top
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetClampedToScreen(true)
    -- it may be dragged mostly off the screen: the header and 140 px of it stay in reach
    local function clampLoose()
        local w, h = frame:GetWidth() or 1160, frame:GetHeight() or 760
        frame:SetClampRectInsets(math.max(0, w - 140), -math.max(0, w - 140), 0, math.max(0, h - 70))
    end
    clampLoose()
    frame:HookScript("OnSizeChanged", clampLoose)
    frame:EnableMouse(true)
    -- Shift + wheel over parts without a scroll area (header, sidebar, footer)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(self, delta) Window.ShiftWheel(self, delta) end)
    if frame.SetResizeBounds then frame:SetResizeBounds(760, 480, 1900, 1300) end
    frame:Hide()
    tinsert(UISpecialFrames, "LiebeGruesseMainWindow")
    _G.LiebeGruesseMainWindow = frame
    applyLook()

    local function save()
        local point, _, _, x, y = frame:GetPoint()
        win.point, win.x, win.y = point, x, y
        if not frame.collapsed then win.w, win.h = frame:GetWidth(), frame:GetHeight() end
    end
    local function drag(region)
        region:EnableMouse(true)
        region:RegisterForDrag("LeftButton")
        region:SetScript("OnDragStart", function() frame:StartMoving() end)
        region:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); save() end)
    end

    -------------------------------------------------------------------
    -- sidebar
    -------------------------------------------------------------------
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", 1, -1)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDEBAR_W)
    local sbg = UI.Fill(side, "sidebar")
    sbg:SetAllPoints()
    local sline = UI.Fill(side, "borderDim", "ARTWORK")
    sline:SetPoint("TOPRIGHT"); sline:SetPoint("BOTTOMRIGHT"); sline:SetWidth(1)
    frame.side = side

    local brand = CreateFrame("Frame", nil, side)
    brand:SetPoint("TOPLEFT")
    brand:SetPoint("TOPRIGHT", -1, 0)
    brand:SetHeight(HEADER_H)
    drag(brand)
    -- faint light from the top
    local glow = UI.VGradient(brand, { 1, 1, 1, 0.035 }, { 1, 1, 1, 0 })
    glow:SetAllPoints()
    local crest = brand:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "logo")
    crest:SetSize(60, 60)
    crest:SetPoint("LEFT", 14, 0)
    frame.crest = crest
    -- name block centered next to the crest: "Liebe" / "Grüße" stacked tight, version below
    local name1 = UI.Text(brand, 22, "text", "LEFT")
    name1:SetPoint("TOPLEFT", crest, "TOPRIGHT", 12, 6)
    name1:SetText("Liebe")
    local name2 = UI.Text(brand, 22, "gold", "LEFT")
    name2:SetPoint("TOPLEFT", name1, "BOTTOMLEFT", 0, 1)
    name2:SetText("Grüße")
    local ver = UI.Text(brand, 11, "muted")
    ver:SetPoint("TOPLEFT", name2, "BOTTOMLEFT", 0, 0)
    -- the dev build shows when it was copied into the game (which code runs)
    ver:SetText("v" .. ns.version .. (ns.devBuild and ns.devStamp and ("  ·  dev " .. ns.devStamp) or ""))
    -- the addon's CPU time under the version (the game's own profiler: the recent
    -- average per frame and its share of the frame time); read every 5 s, only
    -- while the window is open; not shown where the game has no profiler
    local cpu = UI.Text(brand, 10, "muted", "LEFT")
    cpu:SetPoint("TOPLEFT", ver, "BOTTOMLEFT", 0, -1)
    cpu:SetAlpha(0.75)
    frame.cpuText = cpu
    frame.brandTexts = { name1, name2, ver, cpu }
    -- small "update available" chip next to the version (Window.SetUpdate)
    local upd = CreateFrame("Button", nil, brand, "BackdropTemplate")
    UI.Skin(upd, "selected", "accent")
    upd:SetHeight(15)
    upd:SetPoint("LEFT", ver, "RIGHT", 6, 0)
    upd.icon = UI.Icon(upd, "circle-arrow-up", 10, "accent")
    upd.icon:SetPoint("LEFT", 4, 0)
    upd.text = UI.Text(upd, 11, "accent", "LEFT", nil, true)
    upd.text:SetPoint("LEFT", upd.icon, "RIGHT", 3, 0)
    upd:SetScript("OnClick", function() Window.Show("versions") end)
    upd:SetScript("OnEnter", function(self) if self.v then UI.Tooltip(self, ns.L.UPDATE_KICKER, { ns.L.UPDATE_CHIP_TIP:format(self.v, ns.version) }) end end)
    upd:SetScript("OnLeave", function() GameTooltip:Hide() end)
    upd:Hide()
    frame.updChip = upd
    -- compact sidebar: a small dot on the crest instead
    local updDot = UI.Icon(brand, "dot", 9, "accent", "OVERLAY")
    updDot:SetPoint("TOPRIGHT", crest, "TOPRIGHT", 2, 2)
    updDot:Hide()
    frame.updDot = updDot
    local bline = UI.Fill(brand, "bronzeDim", "ARTWORK")
    bline:SetPoint("BOTTOMLEFT"); bline:SetPoint("BOTTOMRIGHT"); bline:SetHeight(1)
    -- light flash that keeps running along the line while the window is open
    local flashClip = CreateFrame("Frame", nil, brand)
    flashClip:SetPoint("BOTTOMLEFT"); flashClip:SetPoint("BOTTOMRIGHT"); flashClip:SetHeight(1)
    if flashClip.SetClipsChildren then flashClip:SetClipsChildren(true) end
    local spark = CreateFrame("Frame", nil, flashClip)
    spark:SetSize(80, 1)
    spark:SetPoint("RIGHT", flashClip, "LEFT", 0, 0)
    for i, a in ipairs({ { 0, 1 }, { 1, 0 } }) do
        local t = spark:CreateTexture(nil, "OVERLAY")
        t:SetTexture(Theme.WHITE)
        t:SetSize(40, 1)
        t:SetPoint("LEFT", (i - 1) * 40, 0)
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(1, 0.89, 0.76, a[1]), CreateColor(1, 0.89, 0.76, a[2]))
        else
            t:SetVertexColor(1, 0.89, 0.76, 0.6)
        end
    end
    local flash = spark:CreateAnimationGroup()
    local move = flash:CreateAnimation("Translation")
    move:SetOffset(SIDEBAR_W + 80, 0)
    move:SetDuration(1.6)
    move:SetStartDelay(1.8)
    if move.SetSmoothing then move:SetSmoothing("IN_OUT") end
    ns.Loop(flash, "REPEAT", "Window.lua:249")
    frame.flashAnim = flash

    -- status buttons below the brand: guild online, partner guild, new feed entries
    local status = CreateFrame("Frame", nil, side)
    status:SetPoint("TOPLEFT", brand, "BOTTOMLEFT", 0, 0)
    status:SetPoint("TOPRIGHT", brand, "BOTTOMRIGHT", 0, 0)
    status:SetHeight(40)
    frame.status = status
    local function chip(icon, role, onClick)
        local b = UI.Button(status, "", 56, 22, onClick, icon)
        -- the three share the sidebar's width: a long text is cut, the chip never grows over its neighbour
        b.noFit = true
        b.label:SetWordWrap(false)
        UI.Skin(b, "bg", "borderDim")
        b:HookScript("OnLeave", function(self) self:SetBackdropColor(Theme.Color("bg")); self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
        Theme.SetFont(b.label, Theme.Font(), Theme.FontSize(11), "")
        Theme.RegisterText(b.label, 11, "textDim")
        b.label:SetTextColor(Theme.Color("textDim"))
        b.icon:SetSize(11, 11)
        b.icon:SetVertexColor(Theme.Color(role))
        Theme.RegisterFill(b.icon, role)
        return b
    end
    frame.chips = {
        chip(Theme.PageIcon("roster"), "good", function() Window.Show("roster") end),
        chip(Theme.PageIcon("coguild"), "lapis", function() Window.Show("coguild") end),
        chip(Theme.PageIcon("feed"), "accent", function() Window.Show("feed") end),
    }
    -- online share of the guild as a thin bar; fills once when the window opens
    local rail = UI.Fill(side, "borderDim", "ARTWORK")
    rail:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, 0)
    rail:SetPoint("TOPRIGHT", status, "BOTTOMRIGHT", 0, 0)
    rail:SetHeight(2)
    local railFill = UI.Fill(side, "accent", "OVERLAY")
    railFill:SetPoint("TOPLEFT", rail, "TOPLEFT")
    railFill:SetHeight(2)
    railFill:SetWidth(1)
    local grow = railFill:CreateAnimationGroup()
    local scaleAnim = grow:CreateAnimation("Scale")
    if scaleAnim.SetScaleFrom then scaleAnim:SetScaleFrom(0.01, 1); scaleAnim:SetScaleTo(1, 1)
    elseif scaleAnim.SetFromScale then scaleAnim:SetFromScale(0.01, 1); scaleAnim:SetToScale(1, 1) end
    if scaleAnim.SetOrigin then scaleAnim:SetOrigin("LEFT", 0, 0) end
    scaleAnim:SetDuration(1.0)
    if scaleAnim.SetSmoothing then scaleAnim:SetSmoothing("OUT") end
    frame.rail, frame.railFill, frame.railGrow = rail, railFill, grow
    -- shine that keeps running to the right through the filled part
    local glintClip = CreateFrame("Frame", nil, side)
    glintClip:SetPoint("TOPLEFT", railFill, "TOPLEFT")
    glintClip:SetPoint("BOTTOMRIGHT", railFill, "BOTTOMRIGHT")
    if glintClip.SetClipsChildren then glintClip:SetClipsChildren(true) end
    glintClip:SetFrameLevel(side:GetFrameLevel() + 5)
    local glint = CreateFrame("Frame", nil, glintClip)
    glint:SetSize(40, 2)
    glint:SetPoint("RIGHT", glintClip, "LEFT", 0, 0)
    for i, a in ipairs({ { 0, 0.9 }, { 0.9, 0 } }) do
        local t = glint:CreateTexture(nil, "OVERLAY")
        t:SetTexture(Theme.WHITE)
        t:SetSize(20, 2)
        t:SetPoint("LEFT", (i - 1) * 20, 0)
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(1, 0.89, 0.76, a[1]), CreateColor(1, 0.89, 0.76, a[2]))
        else
            t:SetVertexColor(1, 0.89, 0.76, 0.5)
        end
    end
    local shine = glint:CreateAnimationGroup()
    local shineMove = shine:CreateAnimation("Translation")
    shineMove:SetDuration(1.4)
    shineMove:SetStartDelay(1.2)
    shineMove:SetOffset(SIDEBAR_W, 0)
    ns.Loop(shine, "REPEAT", "Window.lua:317")
    frame.shineAnim, frame.shineMove = shine, shineMove

    -- fixed entries below the online bar: Unlock mode, then the pages of section
    -- "top" (General settings, Patch notes); built in Window.BuildNav
    local topNav = CreateFrame("Frame", nil, side)
    topNav:SetPoint("TOPLEFT", rail, "BOTTOMLEFT", 0, -8)
    topNav:SetPoint("TOPRIGHT", rail, "BOTTOMRIGHT", 0, -8)
    topNav:SetHeight(1)
    topNav.items = {}
    frame.topNav = topNav

    -- search everything (pages, settings, guide, commands, members, recipes):
    -- below the fixed entries, above the page groups
    local searchStrip = CreateFrame("Frame", nil, side)
    searchStrip:SetPoint("TOPLEFT", topNav, "BOTTOMLEFT", 0, -4)
    searchStrip:SetPoint("TOPRIGHT", topNav, "BOTTOMRIGHT", 0, -4)
    searchStrip:SetHeight(SEARCH_STRIP_H)
    frame.searchStrip = searchStrip
    local gs = CreateFrame("Button", nil, searchStrip, "BackdropTemplate")
    UI.Skin(gs, "input", "borderDim")
    gs:SetHeight(26)
    gs.icon = UI.Icon(gs, "search", 12, "textDim")
    gs.icon:SetPoint("LEFT", 9, 0)
    gs.text = UI.Text(gs, 12, "muted", "LEFT")
    gs.text:SetPoint("LEFT", gs.icon, "RIGHT", 7, 0)
    gs.text:SetPoint("RIGHT", -8, 0)
    gs.text:SetText(L.SEARCH_ALL)
    gs:SetScript("OnClick", function() Window.OpenSearch() end)
    gs:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(Theme.Color("accent"))
        UI.Tooltip(self, L.SEARCH_ALL_TITLE, { L.SEARCH_ALL_TIP })
    end)
    gs:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")); GameTooltip:Hide() end)
    frame.globalSearch = gs
    local function placeSearch(compact)
        gs:ClearAllPoints()
        gs:SetPoint("LEFT", searchStrip, "LEFT", compact and 12 or 12, 0)
        gs:SetPoint("RIGHT", searchStrip, "RIGHT", compact and -12 or -12, 0)
        gs.text:SetShown(not compact)
        gs.icon:ClearAllPoints()
        if compact then gs.icon:SetPoint("CENTER") else gs.icon:SetPoint("LEFT", 9, 0) end
    end
    frame.placeSearch = placeSearch
    placeSearch(false)

    -- the page list tightens when the window is short and scrolls as a last resort
    frame.navScroll = CreateFrame("ScrollFrame", nil, side)
    frame.navScroll:SetPoint("TOPLEFT", searchStrip, "BOTTOMLEFT", 0, -2)
    frame.navScroll:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 22)
    frame.nav = CreateFrame("Frame", nil, frame.navScroll)
    frame.nav:SetSize(SIDEBAR_W, 1)
    frame.navScroll:SetScrollChild(frame.nav)
    -- thin scrollbar on the right edge and a chevron below when more follows
    frame.navBar = UI.ScrollBar(frame.navScroll, frame.nav, -3)
    frame.navMore = CreateFrame("Button", nil, side)
    frame.navMore:SetSize(40, 18)
    frame.navMore:SetPoint("TOP", frame.navScroll, "BOTTOM", 0, -2)
    frame.navMore.icon = UI.Icon(frame.navMore, "chevron-down", 14, "textDim")
    frame.navMore.icon:SetPoint("CENTER")
    frame.navMore:SetScript("OnClick", function()
        local s = frame.navScroll
        local max = math.max(0, frame.nav:GetHeight() - s:GetHeight())
        s:SetVerticalScroll(math.min(max, s:GetVerticalScroll() + 120))
        frame.navBar.Update()
    end)
    frame.navMore:Hide()
    frame.navBar.onUpdate = function(atEnd, scrollable) frame.navMore:SetShown(scrollable and not atEnd) end
    frame.navScroll:SetScript("OnSizeChanged", function(self, w, h)
        frame.nav:SetWidth(w)
        frame.navBar.Update()
        if math.abs((frame.navBuiltH or 0) - (h or 0)) > 1 then ns.Debounce("lg-nav-fit", 0.05, Window.BuildNav) end
    end)
    frame.navItems, frame.navHeads, frame.navLines = {}, {}, {}

    -------------------------------------------------------------------
    -- header
    -------------------------------------------------------------------
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_H)
    drag(header)
    local hbg = UI.Fill(header, "header")
    hbg:SetAllPoints()
    hbg:SetDrawLayer("BACKGROUND", -8)
    -- map strip behind the page title, fading out to the right
    local map = header:CreateTexture(nil, "BACKGROUND", nil, -4)
    map:SetPoint("TOPLEFT"); map:SetPoint("BOTTOMLEFT")
    -- the strip files carry their own fade to the right (alpha channel)
    local mapShade = UI.Gradient(header, "header", 0.55)
    mapShade:SetDrawLayer("BACKGROUND", 0)
    mapShade:SetPoint("TOPLEFT"); mapShade:SetPoint("BOTTOMLEFT")
    mapShade:SetWidth(260)
    frame.map, frame.mapShade = map, mapShade
    -- the map runs on under the controls; a long, soft shade keeps the sliders readable
    local ctrlBg = header:CreateTexture(nil, "BACKGROUND", nil, 2)
    ctrlBg:SetTexture(Theme.WHITE)
    ctrlBg:SetPoint("TOPRIGHT"); ctrlBg:SetPoint("BOTTOMRIGHT")
    local ctrlFade = header:CreateTexture(nil, "BACKGROUND", nil, 2)
    ctrlFade:SetTexture(Theme.WHITE)
    ctrlFade:SetPoint("TOPRIGHT", ctrlBg, "TOPLEFT"); ctrlFade:SetPoint("BOTTOMRIGHT", ctrlBg, "BOTTOMLEFT")
    ctrlFade:SetWidth(220)
    local function fadeColors()
        local r, g, b = Theme.Color("header")
        if ctrlFade.SetGradient and CreateColor then
            ctrlFade:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 0.45))
            ctrlBg:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.45), CreateColor(r, g, b, 0.8))
        else
            ctrlFade:SetVertexColor(r, g, b, 0.25)
            ctrlBg:SetVertexColor(r, g, b, 0.6)
        end
    end
    fadeColors()
    Theme.OnApply(fadeColors)
    frame.ctrlBg, frame.ctrlFade = ctrlBg, ctrlFade
    frame.mapCredit = UI.Text(header, 9, "muted")
    frame.mapCredit:SetPoint("BOTTOMLEFT", 22, 5)
    frame.mapCredit:SetAlpha(0.7)
    -- big page title, below it what the page is for
    frame.title = UI.Text(header, 32, "text", nil, nil, true)
    frame.title:SetPoint("TOPLEFT", 32, -26)
    frame.sub = UI.Text(header, 13, "textDim")
    frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 1, -8)
    frame.sub:SetPoint("RIGHT", header, "RIGHT", -24, 0)
    -- search in this page only (pages that offer page.Search): placed in the page area, see below
    local ps = UI.EditBox(frame, Window.SEARCH_W, Window.SEARCH_H, "")
    ps:SetTextInsets(28, 26, 0, 0)
    ps.icon = UI.Icon(ps, "search", 12, "textDim")
    ps.icon:SetPoint("LEFT", 10, 0)
    ps.placeholder:ClearAllPoints()
    ps.placeholder:SetPoint("LEFT", 28, 0)
    ps.placeholder:SetPoint("RIGHT", -26, 0)
    -- number of hits, right inside the field
    ps.count = UI.Text(ps, 10, "muted", "RIGHT", nil, true)
    ps.count:SetPoint("RIGHT", -26, 0)
    ps.clear = UI.IconButton(ps, "x", 20, function() ps:SetText(""); ps:ClearFocus() end)
    ps.clear:SetPoint("RIGHT", -3, 0)
    ps.clear.tip = L.SEARCH_CLEAR
    ps.clear:Hide()
    -- Enter: jump to the first match and mark it
    ps.onEnter = function()
        local page = current
        if not page then return end
        if page.SearchEnter then ns.Safe(page.SearchEnter)
        elseif page.searchList and page.searchList.rows[1] then page.searchList:JumpTo(page.searchList.rows[1].key) end
    end
    ps:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") end
        self:ClearFocus()
    end)
    ps.onChange = function(self, text)
        self.clear:SetShown(text ~= "")
        local page = current
        if not page or not page.Search or text == (page.query or "") then return end
        page.query = text
        ns.Debounce("lg-page-search", 0.12, function() if current == page then Window.RunPageSearch(page) end end)
    end
    frame.pageSearch = ps
    -- the light edge under the header (the addon's own border: accent light rising from a thin line)
    frame.headerEdge = UI.GlowEdge(header, "BOTTOM", 0.3)

    -- window buttons in the top right corner (Unlock mode lives in the sidebar)
    local close = UI.IconButton(header, "x", 34, function() Window.Close() end, true)
    close:SetPoint("TOPRIGHT", -14, -14)
    close.tip = L.CLOSE
    frame.closeBtn = close
    local minimize = UI.IconButton(header, "arrow-down-left", 34, function() Window.Collapse(not frame.collapsed) end)
    minimize:SetPoint("RIGHT", close, "LEFT", -6, 0)
    minimize.tip = L.WIN_COLLAPSE
    -- refresh: asks the guild for fresh data (profiles, versions, roster) and redraws
    local refreshBtn = UI.IconButton(header, "rotate-ccw", 34, function() if ns.RefreshData then ns.RefreshData() end end)
    refreshBtn:SetPoint("RIGHT", minimize, "LEFT", -6, 0)
    refreshBtn.tip = L.REFRESH
    refreshBtn.tipLines = { L.REFRESH_TIP }
    frame.refresh = refreshBtn
    -- the sliders sit left of the window buttons
    frame.headerMore = refreshBtn

    -- three slim sliders: opacity, window scale, font size of every addon text
    local theme = settings().theme
    local function pct(v) return ("%d%%"):format(v * 100 + 0.5) end
    local function headerSlider(labelText, minV, maxV, get, set)
        local sld = UI.Slider(header, nil, minV, maxV, 0.05, get, set, pct)
        sld:SetSize(HEADER_SLIDER_W, 16)
        Theme.RegisterText(sld.value, 10, "text")
        Theme.SetFont(sld.value, Theme.Font(), Theme.FontSize(10), "")
        sld.value:SetWidth(32)
        local lbl = UI.Text(header, 10, "textDim", "RIGHT")
        lbl:SetText(labelText)
        return sld, lbl
    end
    local fontS, fontL = headerSlider(L.HEADER_FONT, 0.8, 1.4, function() return theme.fontScale or 1 end, function(v)
        theme.fontScale = v
        ns.Debounce("theme-font", 0.3, function() Theme.Apply(true) end)
    end)
    fontS.defer = true
    -- window scale (as the UI addon does it): a drag shows its value and
    -- applies on release, every wheel notch is a 5 % step at once, each change
    -- glides with the slider pinned so it stays under the cursor
    local scale, scaleLabel
    scale, scaleLabel = headerSlider(L.HEADER_SCALE, 0.75, 2, function() return theme.windowScale or 1 end, function(v)
        theme.windowScale = v
        applyLook(scale)
    end)
    scale.defer = "drag"
    frame.scaleSlider = scale
    -- an accent outline round it lights up and fades (Shift + wheel elsewhere)
    local flash = CreateFrame("Frame", nil, scale, "BackdropTemplate")
    flash:SetPoint("TOPLEFT", scaleLabel, "TOPLEFT", -8, 6)
    flash:SetPoint("BOTTOMRIGHT", scale, "BOTTOMRIGHT", 6, -6)
    flash:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = 1 })
    flash:EnableMouse(false)
    flash:Hide()
    flash.anim = flash:CreateAnimationGroup()
    local fa = flash.anim:CreateAnimation("Alpha")
    fa:SetFromAlpha(1); fa:SetToAlpha(0); fa:SetDuration(0.9); fa:SetStartDelay(0.3)
    flash.anim:SetScript("OnFinished", function() flash:Hide() end)
    frame.scaleFlash = flash
    local alpha, alphaLabel = headerSlider(L.OPACITY, 0.3, 1, function() return theme.windowAlpha or 1 end, function(v)
        theme.windowAlpha = v
        applyLook()
    end)
    -- right to left: font size, scale, opacity (Window.Responsive places them)
    frame.headerSliders = { fontS, scale, alpha }
    frame.headerParts = { { fontS, fontL }, { scale, scaleLabel }, { alpha, alphaLabel } }
    -- texts change width with the font size: lay the header out again
    Theme.OnApply(function() if frame and frame:IsShown() then Window.Responsive() end end)
    -- a new accent: the active entry's glow takes it
    Theme.OnApply(function() if frame then Window.BuildNav(); Window.UpdateNav() end end)

    -------------------------------------------------------------------
    -- footer
    -------------------------------------------------------------------
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", -1, 1)
    footer:SetHeight(FOOTER_H)
    local fbg = UI.Fill(footer, "header")
    fbg:SetAllPoints()
    frame.footerEdge = UI.GlowEdge(footer, "TOP", 0.7)
    -- Reload UI on the left, Close (accent edge and text) on the right, the hint between
    local reload = UI.Button(footer, L.RELOAD_UI, 170, 34, function() ReloadUI() end)
    reload:SetPoint("LEFT", 24, 0)
    local closeBtn = UI.Button(footer, L.CLOSE, 160, 34, function() Window.Close() end)
    closeBtn:SetPoint("RIGHT", -24, 0)
    UI.AccentButton(closeBtn)
    -- "Suggest a feature" next to Reload UI (module "features"; hidden when it is off)
    local idea = UI.Button(footer, L.FEAT_FOOTER, 170, 34, function() if ns.Features then ns.Features.ShowDialog() end end, "sparkles")
    idea:SetPoint("LEFT", reload, "RIGHT", 8, 0)
    idea.tip = { L.FEAT_FOOTER_TIP }
    -- the links (Guide · Commands · What's new) right of the hint, centred together
    local links = CreateFrame("Frame", nil, footer)
    links:SetHeight(20)
    local linkDefs = {
        { L.FOOT_GUIDE, function() if ns.Guide then ns.Guide.Open() end end },
        { L.FOOT_COMMANDS, function() Window.Show("help") end },
        { L.FOOT_NEWS, function() Window.Show("patchnotes") end },
    }
    local lx = 0
    for i, d in ipairs(linkDefs) do
        if i > 1 then
            local dot = UI.Text(links, 11, "muted", "LEFT")
            dot:SetPoint("LEFT", lx, 0)
            dot:SetText("·")
            lx = lx + 12
        end
        local b = CreateFrame("Button", nil, links)
        b.text = UI.Text(b, 11, "accent", "LEFT", nil, true)
        b.text:SetPoint("LEFT")
        b.text:SetText(d[1])
        local w = math.max(30, (b.text:GetStringWidth() or 40) + 2)
        b:SetSize(w, 20)
        b:SetPoint("LEFT", lx, 0)
        b:SetScript("OnEnter", function(self) self.text:SetTextColor(Theme.Color("text")) end)
        b:SetScript("OnLeave", function(self) self.text:SetTextColor(Theme.Color("accent")) end)
        b:SetScript("OnClick", function() ns.Safe(d[2]) end)
        lx = lx + w + 12
    end
    links:SetWidth(lx - 12)
    local hint = UI.Text(footer, 11, "muted", "RIGHT")
    hint:SetText(L.FOOTER_HINT .. "  ·")
    -- the hint gives way first when the footer gets narrow, then the idea button; the links stay
    local function fitFooter()
        local w = footer:GetWidth() or 0
        local lw = links:GetWidth() or 160
        local showIdea = ns.Features and ns.Features.On() and w >= 24 + 170 + 8 + 170 + 16 + lw + 16 + 160 + 24
        idea:SetShown(showIdea and true or false)
        local left = showIdea and idea or reload
        local room = w - 24 - 170 - (showIdea and 178 or 0) - 32 - 160 - 24
        local hw = (hint:GetStringWidth() or 180) + 8
        local withHint = room >= lw + hw + 20
        hint:SetShown(withHint)
        links:ClearAllPoints()
        if withHint then
            -- centred as one line between the buttons
            local x = (room - lw - hw) / 2
            hint:ClearAllPoints()
            hint:SetPoint("LEFT", left, "RIGHT", 16 + x, 0)
            hint:SetWidth(hw)
            links:SetPoint("LEFT", hint, "RIGHT", 4, 0)
        else
            links:SetPoint("LEFT", left, "RIGHT", 16 + math.max(0, (room - lw) / 2), 0)
        end
    end
    -- hooked, not set: the light edge above listens to the size as well
    footer:HookScript("OnSizeChanged", fitFooter)
    footer:HookScript("OnShow", fitFooter)
    ns.On("LG_MODULES", fitFooter)
    fitFooter()
    frame.FitFooter = fitFooter
    frame.footer = footer
    frame.footerIdea = idea

    -------------------------------------------------------------------
    -- content
    -------------------------------------------------------------------
    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 30, -10)
    content:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -28, 12)
    -- pages never draw outside their area when the window gets small
    if content.SetClipsChildren then content:SetClipsChildren(true) end
    frame.content = content
    ps:SetParent(content)
    ps:SetFrameLevel(content:GetFrameLevel() + 200)

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    local gt = grip:CreateTexture(nil, "OVERLAY")
    gt:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    gt:SetAllPoints()
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() frame:StopMovingOrSizing(); save(); Window.FitScale() end)
    frame.grip = grip

    frame:HookScript("OnSizeChanged", function() Window.Responsive() end)
    -- the looping animations only run while the window is open
    frame:HookScript("OnHide", function()
        frame.flashAnim:Stop(); frame.shineAnim:Stop(); Window.ClearMark()
        if frame.cpuTicker then frame.cpuTicker:Cancel(); frame.cpuTicker = nil end
    end)
    frame:SetScript("OnShow", function()
        -- the UI addon colours (UI addon theme) are looked at again whenever the window opens
        if Theme.EUI and Theme.EUIAvailable() then ns.Safe(Theme.EUI.Refresh) end
        for _, s in ipairs(frame.headerSliders) do s:Refresh() end
        Window.UpdateStatus(true)
        frame.flashAnim:Play()
        frame.shineAnim:Play()
        Window.UpdateMoveButton()
        -- CPU under the version: now and every 5 s while open
        Window.UpdateCPU()
        if not frame.cpuTicker and Window.CPUAvailable() then
            frame.cpuTicker = ns.NewTicker("Window.lua: cpu", 5, Window.UpdateCPU)
        end
        -- the window rises and fades in (Appearance › Motion)
        UI.Motion.Open(frame)
        if current and current.OnShow then ns.Safe(current.OnShow, current) end
    end)
    Window.BuildNav()
    Window.Responsive()
    Window.SetUpdate(pendingUpdate)
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------
-- Layout: fixed entries at the top (icon + label: Unlock mode, then the pages
-- of section "top"), below the search the groups: heading in the accent
-- colour, pages indented with their icon. Open page: accent bar on the left and
-- a soft accent fade. Compact sidebar: icons only.
-- (rows a little taller, like the UI addon's menu; they shrink to fit a short window)
local NAV_ITEM_MAX, NAV_ITEM_MIN, NAV_HEAD_H, NAV_GAP, NAV_INDENT = 30, 27, 30, 12, 22
local TOP_ITEM_H = 38

local function selectable(b)
    b.sel = UI.Gradient(b, "accent", 0.15, "BACKGROUND")
    b.sel:SetAllPoints()
    b.bar = UI.Fill(b, "accent", "ARTWORK")
    b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(3)
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT")
    b.hl:SetAllPoints()
    -- the icon's halo in the accent colour while the entry is active (paintItem)
    b.glow = b:CreateTexture(nil, "BORDER")
    b.glow:SetBlendMode("ADD")
    b.glow:Hide()
    -- small badge on the right (e.g. NEW for a page not opened yet) or a dot
    b.badge = CreateFrame("Frame", nil, b, "BackdropTemplate")
    UI.Skin(b.badge, "sidebar", "accentDim")
    b.badge:SetHeight(14)
    b.badge:SetPoint("RIGHT", -12, 0)
    b.badge.text = UI.Text(b.badge, 9, "accent", "CENTER", nil, true)
    b.badge.text:SetPoint("CENTER", 0, 0)
    b.badge:Hide()
    b.dot = UI.Icon(b, "dot", 8, "accent", "OVERLAY")
    b.dot:SetPoint("RIGHT", -16, 0)
    b.dot:Hide()
    b:SetScript("OnEnter", function(self)
        if not self.on then self.text:SetTextColor(Theme.Color("text")) end
        if frame.compact and self.tipTitle then UI.Tooltip(self, self.tipTitle, self.tipLines) end
        if not frame.compact and self.tipLines then UI.Tooltip(self, self.tipTitle, self.tipLines) end
    end)
    b:SetScript("OnLeave", function(self)
        if not self.on then self.text:SetTextColor(Theme.Color("textDim")) end
        GameTooltip:Hide()
    end)
end

-- badge of a page: a string shows as a small badge, "dot" as an accent dot
local function setBadge(b, page)
    local badge = page and page.badge and ns.Call(page.badge)
    local show = not frame.compact
    b.dot:SetShown(show and badge == "dot")
    if show and type(badge) == "string" and badge ~= "" and badge ~= "dot" then
        b.badge.text:SetText(badge)
        b.badge:SetWidth(math.max(20, (b.badge.text:GetStringWidth() or 18) + 8))
        b.badge:Show()
    else
        b.badge:Hide()
    end
end

local function navItem(i)
    local b = frame.navItems[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.nav)
    b:SetHeight(NAV_ITEM_MAX)
    selectable(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.text = UI.Text(b, 14, "textDim")
    b.text:SetPoint("LEFT", NAV_INDENT + 25, 0)
    b.text:SetPoint("RIGHT", -34, 0)
    -- power button (the UI addon's menu): module on = white, off = the row dims
    b.power = CreateFrame("Button", nil, b)
    b.power:SetSize(18, 18)
    b.power:SetPoint("RIGHT", -10, 0)
    b.power.icon = UI.Icon(b.power, "power", 13)
    b.power.icon:SetPoint("CENTER")
    b.power.icon:SetVertexColor(1, 1, 1)
    b.power:SetScript("OnEnter", function(self)
        self.icon:SetAlpha(1)
        local on = Window.ModuleOn(b.page)
        UI.Tooltip(self, b.page and b.page.title or "", { on and L.NAV_POWER_OFF or L.NAV_POWER_ON })
    end)
    b.power:SetScript("OnLeave", function(self) self.icon:SetAlpha(self.rest or 0.5); GameTooltip:Hide() end)
    b.power:SetScript("OnClick", function() Window.ToggleModule(b.page) end)
    b.power:Hide()
    b:SetScript("OnEnter", function(self)
        if self.page and not Window.ModuleOn(self.page) then
            UI.Tooltip(self, self.page.title, { L.NAV_MODULE_OFF })
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.navItems[i] = b
    return b
end

local function topItem(i)
    local items = frame.topNav.items
    local b = items[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.topNav)
    b:SetHeight(TOP_ITEM_H)
    selectable(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.text = UI.Text(b, 14, "textDim", nil, nil, true)
    b.text:SetPoint("LEFT", 50, 0)
    b.text:SetPoint("RIGHT", -30, 0)
    -- Unlock mode: a ring on the right that fills while elements are unlocked
    b.state = UI.Icon(b, "ring", 14, "accent")
    b.state:SetPoint("RIGHT", -14, 0)
    b.state:Hide()
    items[i] = b
    return b
end

-- title case for the group headings ("RAID TOOLS" -> "Raid Tools")
local function titleCase(s)
    return (tostring(s or ""):lower():gsub("(%a)([%w']*)", function(a, rest) return a:upper() .. rest end))
end

function Window.BuildNav()
    if not frame then return end
    for _, b in ipairs(frame.navItems) do b:Hide() end
    for _, h in ipairs(frame.navHeads) do h:Hide() end
    for _, l in ipairs(frame.navLines) do l:Hide() end
    local compact = frame.compact

    -- fixed entries: Unlock mode + pages of section "top"
    local ty, k = 0, 0
    local function top(b)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -ty)
        b:SetPoint("TOPRIGHT", -1, -ty)
        b.icon:ClearAllPoints()
        if compact then b.icon:SetPoint("CENTER", 1, 0) else b.icon:SetPoint("LEFT", 22, 0) end
        b.text:SetShown(not compact)
        b:Show()
        ty = ty + TOP_ITEM_H
    end
    k = k + 1
    local unlock = topItem(k)
    unlock.page = nil
    unlock.isUnlock = true
    unlock.text:SetText(L.NAV_UNLOCK)
    unlock.tipTitle, unlock.tipLines = L.NAV_UNLOCK, { L.NAV_UNLOCK_TIP }
    Theme.SetIcon(unlock.icon, "move")
    unlock:SetScript("OnClick", function() Window.ToggleMovers() end)
    setBadge(unlock, nil)
    top(unlock)
    frame.unlockItem = unlock
    for _, page in ipairs(pageList) do
        if page.section == "top" and Window.PageVisible(page) then
            k = k + 1
            local b = topItem(k)
            b.page, b.isUnlock = page, nil
            b.text:SetText(page.title)
            b.tipTitle, b.tipLines = page.title, nil
            b.state:Hide()
            Theme.SetIcon(b.icon, page.icon)
            b:SetScript("OnClick", function() Window.Show(page.key) end)
            setBadge(b, page)
            top(b)
        end
    end
    for j = k + 1, #frame.topNav.items do frame.topNav.items[j]:Hide() end
    frame.topNav:SetHeight(math.max(1, ty))

    -- groups; density: full size when it fits, tighter rows (down to 21 px) when the window is short
    local avail = frame.navScroll:GetHeight() or 0
    frame.navBuiltH = avail
    local count, groups = 0, 0
    for _, section in ipairs(Window.SECTIONS) do
        local n = 0
        for _, page in ipairs(pageList) do if page.section == section.key and Window.InNav(page) then n = n + 1 end end
        if n > 0 then count = count + n; groups = groups + 1 end
    end
    -- bigger text (header "Font size"): taller rows and headings
    local grow = UI.FontGrow()
    local itemMax, itemMin = math.floor(NAV_ITEM_MAX * grow + 0.5), math.floor(NAV_ITEM_MIN * grow + 0.5)
    local headH = compact and 0 or math.floor(NAV_HEAD_H * grow + 0.5)
    local gap = compact and 8 or NAV_GAP
    local fixed = 4 + groups * headH + math.max(0, groups - 1) * gap
    local itemH = itemMax
    if avail > 50 and count > 0 then
        local fit = math.floor((avail - fixed) / count)
        itemH = math.max(itemMin, math.min(itemMax, fit))
    end
    local y, n, heads = 4, 0, 0
    for _, section in ipairs(Window.SECTIONS) do
        local any = false
        for _, page in ipairs(pageList) do if page.section == section.key and Window.InNav(page) then any = true end end
        if any then
            if heads > 0 then
                y = y + gap
                -- compact sidebar: a thin line between the groups instead of headings
                if compact then
                    local line = frame.navLines[heads]
                    if not line then
                        line = UI.Fill(frame.nav, "borderDim", "ARTWORK")
                        line:SetHeight(1)
                        frame.navLines[heads] = line
                    end
                    line:ClearAllPoints()
                    line:SetPoint("TOPLEFT", 14, -y + math.floor(gap / 2))
                    line:SetPoint("TOPRIGHT", -14, -y + math.floor(gap / 2))
                    line:Show()
                end
            end
            heads = heads + 1
            local head = frame.navHeads[heads]
            if not head then
                head = UI.Text(frame.nav, 15, "accent", nil, nil, true)
                frame.navHeads[heads] = head
            end
            head:ClearAllPoints()
            head:SetPoint("LEFT", frame.nav, "TOPLEFT", 20, -y - headH / 2)
            head:SetText(titleCase(L[section.title]))
            head:SetShown(not compact)
            y = y + headH
            for _, page in ipairs(pageList) do
                if page.section == section.key and Window.InNav(page) then
                    n = n + 1
                    local b = navItem(n)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 0, -y)
                    b:SetPoint("TOPRIGHT", -1, -y)
                    b.text:SetText(page.title)
                    b.text:SetShown(not compact)
                    b.tipTitle, b.tipLines = page.title, nil
                    setBadge(b, page)
                    b.icon:ClearAllPoints()
                    if compact then b.icon:SetPoint("CENTER", 1, 0) else b.icon:SetPoint("LEFT", NAV_INDENT, 0) end
                    Theme.SetIcon(b.icon, page.icon)
                    b.page = page
                    b:SetScript("OnClick", function()
                        if Window.ModuleOn(page) then Window.Show(page.key) end
                    end)
                    -- modules that can be switched off: power button on the right
                    b.power:SetShown(page.module ~= nil and not compact)
                    if page.module and not compact then
                        b.badge:ClearAllPoints()
                        b.badge:SetPoint("RIGHT", b.power, "LEFT", -6, 0)
                    else
                        b.badge:ClearAllPoints()
                        b.badge:SetPoint("RIGHT", -12, 0)
                    end
                    b:SetHeight(itemH)
                    b:Show()
                    y = y + itemH
                end
            end
        end
    end
    y = y + 6
    frame.nav:SetHeight(math.max(1, y))
    if y <= avail then frame.navScroll:SetVerticalScroll(0) end
    if frame.navBar then frame.navBar.Update() end
    Window.UpdateNav()
end

local function paintItem(b, on)
    b.on = on
    b.sel:SetShown(on)
    b.bar:SetShown(on)
    b.text:SetTextColor(Theme.Color(on and "text" or "textDim"))
    -- active: the icon in the accent colour
    if on then
        b.icon:SetVertexColor(Theme.Color("accent"))
    else
        b.icon:SetVertexColor(Theme.Color(on and "text" or "textDim"))
    end
    b.icon:SetAlpha(on and 1 or 0.7)
    -- no halo: the accent icon with the row fade and the bar is enough (like the UI addon)
    b.glow:Hide()
    -- switched-off module: the row dims, the power button stays clickable
    local modOn = Window.ModuleOn(b.page)
    b.text:SetAlpha(modOn and 1 or 0.35)
    if not modOn then b.icon:SetAlpha(0.3) end
    if b.power then
        b.power.rest = modOn and 0.55 or 0.3
        b.power.icon:SetAlpha(b.power:IsMouseOver() and 1 or b.power.rest)
    end
end

function Window.UpdateNav()
    if not frame then return end
    for _, b in ipairs(frame.navItems) do
        if b.page then paintItem(b, b.page == current) end
    end
    for _, b in ipairs(frame.topNav.items) do
        if b.isUnlock then
            local active = Window.MoversActive()
            paintItem(b, false)
            b.state:SetShown(active)
            if active then b.icon:SetVertexColor(Theme.Color("accent")); b.icon:SetAlpha(1) end
        elseif b.page then
            paintItem(b, b.page == current)
        end
    end
    if current then
        frame.title:SetText(current.title)
        frame.sub:SetText(Window.Subtitle(current))
    end
    Window.UpdateMap()
    Window.LayoutPageSearch()
end

-- a page changed its line under the title (e.g. per tab): shown at once
function Window.SetSubtitle(page, text)
    page.head = text
    if frame and current == page then frame.sub:SetText(text or "") end
end

-- the line under the page title: the page's own text, else what the module does
function Window.Subtitle(page)
    if type(page.head) == "string" then return page.head end
    local key = page.key:upper()
    return page.desc or rawget(L, "HEAD_" .. key) or rawget(L, "MOD_" .. key .. "_TEXT") or ""
end

---------------------------------------------------------------------------
-- Collapse and movers
---------------------------------------------------------------------------
-- Collapsed: the window itself shrinks to a small piece in its top right
-- corner – crest, "Expand" and the cross, the cross exactly where the
-- window's cross was (same distance from the corner); all else in it is
-- hidden. "Expand" puts the window back exactly where it was (moved only by
-- as much as the piece was dragged). One window, nothing new.
local CREST = 64
local function miniLayer()
    if frame.mini then return frame.mini end
    local m = CreateFrame("Frame", nil, frame)
    m:SetAllPoints()
    m:SetFrameLevel(frame:GetFrameLevel() + 20)
    -- the piece is dragged like the window
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    m:SetScript("OnDragStart", function() frame:StartMoving() end)
    m:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    -- the crest sits half outside the piece on its left, like a badge
    local ring = CreateFrame("Button", nil, m)
    ring:SetSize(CREST, CREST)
    ring:SetPoint("RIGHT", m, "LEFT", 22, 0)
    ring:RegisterForDrag("LeftButton")
    ring:SetScript("OnDragStart", function() frame:StartMoving() end)
    ring:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    ring:SetScript("OnClick", function() Window.Show() end)
    local crest = ring:CreateTexture(nil, "ARTWORK")
    crest:SetTexture(ns.media .. "logo")
    crest:SetAllPoints()
    ring:SetScript("OnEnter", function(self) UI.Tooltip(self, ns.title, { L.WIN_EXPAND }) end)
    ring:SetScript("OnLeave", function() GameTooltip:Hide() end)
    m.ring = ring
    local close = UI.IconButton(m, "x", 34, function() Window.Collapse(false, true) end, true)
    close.tip = L.CLOSE
    local open = UI.IconButton(m, "arrow-up-right", 34, function() Window.Show() end)
    open:SetPoint("RIGHT", close, "LEFT", -6, 0)
    open.tip = L.WIN_EXPAND
    m.open, m.close = open, close
    m:Hide()
    frame.mini = m
    return m
end
function Window.MiniPiece() return frame and miniLayer() end

-- on: shrink into the small piece; off: grow back (close: and close it). At once.
function Window.Collapse(on, close, key)
    if not frame then return end
    local m = miniLayer()
    local win = settings().window
    if on then
        if frame.collapsed then return end
        frame.collapsed = true
        if not frame:IsShown() then frame:Show() end
        -- where the window's cross sits, from the top right corner
        local cb = frame.closeBtn
        local dx = math.floor((frame:GetRight() or 0) - (cb:GetRight() or 0) + 0.5)
        local dy = math.floor((frame:GetTop() or 0) - (cb:GetTop() or 0) + 0.5)
        local cw = cb:GetWidth() or 34
        m.close:ClearAllPoints()
        m.close:SetPoint("TOPRIGHT", m, "TOPRIGHT", -dx, -dy)
        -- the window as it is (to come back exactly there)
        local point, rel, relPoint, x, y = frame:GetPoint(1)
        frame.restore = { point = point, rel = rel, relPoint = relPoint, x = x, y = y,
            right = frame:GetRight(), top = frame:GetTop(), w = frame:GetWidth(), h = frame:GetHeight() }
        win.w, win.h = frame:GetWidth(), frame:GetHeight()
        -- everything of the window goes, the piece stays
        frame.hiddenParts = {}
        for _, child in ipairs({ frame:GetChildren() }) do
            if child ~= m and child:IsShown() then child:Hide(); frame.hiddenParts[#frame.hiddenParts + 1] = child end
        end
        local r, t = frame.restore.right or 0, frame.restore.top or 0
        if frame.SetResizeBounds then frame:SetResizeBounds(1, 1, 1900, 1300) end
        frame:ClearAllPoints()
        frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", r, t)
        -- as high as the cross with the same room above and below, as wide as both buttons plus the crest
        frame:SetSize(dx + cw + 6 + cw + dx, dy + cw + dy)
        m:Show()
        return
    end
    if not frame.collapsed then
        if close then Window.Close() end
        return
    end
    frame.collapsed = false
    m:Hide()
    local rs = frame.restore or {}
    -- moved by as much as the piece was dragged
    local mx = (frame:GetRight() or rs.right or 0) - (rs.right or 0)
    local my = (frame:GetTop() or rs.top or 0) - (rs.top or 0)
    if frame.SetResizeBounds then frame:SetResizeBounds(760, 480, 1900, 1300) end
    frame:SetSize(rs.w or win.w or 1160, rs.h or win.h or 760)
    frame:ClearAllPoints()
    frame:SetPoint(rs.point or "CENTER", rs.rel or UIParent, rs.relPoint or rs.point or "CENTER", (rs.x or 0) + mx, (rs.y or 0) + my)
    local point, _, relPoint, x, y = frame:GetPoint(1)
    win.point, win.x, win.y = point, x, y
    for _, child in ipairs(frame.hiddenParts or {}) do child:Show() end
    frame.hiddenParts, frame.restore = nil, nil
    Window.Responsive()
    if close then frame:Hide() end
end

-- Responsive layout: narrow windows get an icon sidebar and a slimmer header
local COMPACT_SIDEBAR = 60
function Window.Responsive()
    if not frame or frame.collapsed then return end
    -- sidebar list follows the window height (tighter rows before it scrolls)
    local navH = frame.navScroll and frame.navScroll:GetHeight() or 0
    if navH > 0 and math.abs((frame.navBuiltH or 0) - navH) > 1 then Window.BuildNav() end
    local w = frame:GetWidth() or 1160
    local compact = w < 1040
    if compact ~= frame.compact then
        frame.compact = compact
        frame.side:SetWidth(compact and COMPACT_SIDEBAR or SIDEBAR_W)
        for _, t in ipairs(frame.brandTexts) do t:SetShown(not compact) end
        Window.SetUpdate(pendingUpdate)
        frame.status:SetHeight(compact and 0.1 or 40)
        for _, b in ipairs(frame.chips) do b:SetShown(not compact) end
        frame.crest:SetSize(compact and 40 or 60, compact and 40 or 60)
        frame.crest:ClearAllPoints()
        if compact then frame.crest:SetPoint("CENTER", 0, 0) else frame.crest:SetPoint("LEFT", 14, 0) end
        frame.placeSearch(compact)
        Window.BuildNav()
    end
    local headerW = w - (compact and COMPACT_SIDEBAR or SIDEBAR_W)
    Window.LayoutStatus()
    Window.CropMap(headerW)
    Window.UpdateStatus()
    local function lw(fs) return ((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 60) end
    local small = headerW < 640
    local ctrlW = 14 + 34 * 3 + 12
    -- room left of the controls: title and page search come first, then the sliders (full, slim, or hidden)
    local titleW = (frame.title.GetUnboundedStringWidth and frame.title:GetUnboundedStringWidth()) or frame.title:GetStringWidth() or 120
    local wantSearch = 0
    local room = headerW - 22 - titleW - 18 - ctrlW - (wantSearch > 0 and (wantSearch + 22) or 0)
    -- as many sliders as fit (font size first, opacity last), each 96 px, else 72 px
    local parts = frame.headerParts
    local shown, sliderW = 0, HEADER_SLIDER_W
    for _, sw in ipairs({ HEADER_SLIDER_W, 72 }) do
        local need, n = 0, 0
        for _, p in ipairs(parts) do
            local add = 14 + sw + 6 + lw(p[2])
            if room >= need + add then need, n = need + add, n + 1 else break end
        end
        if n > shown then shown, sliderW = n, sw end
        if n == #parts then break end
    end
    local anchor = frame.headerMore
    for i, p in ipairs(parts) do
        local on = i <= shown
        p[1]:SetShown(on); p[2]:SetShown(on)
        if on then
            if math.abs((p[1]:GetWidth() or 0) - sliderW) > 0.5 then p[1]:SetWidth(sliderW); p[1]:Refresh() end
            p[1]:ClearAllPoints()
            p[1]:SetPoint("RIGHT", anchor, "LEFT", -14, 0)
            p[2]:ClearAllPoints()
            p[2]:SetPoint("RIGHT", p[1], "LEFT", -6, 0)
            anchor = p[2]
            ctrlW = ctrlW + 14 + sliderW + 6 + lw(p[2])
        end
    end
    frame.ctrlBg:SetWidth(math.min(headerW - 120, ctrlW + 12))
    frame.headerW, frame.ctrlW = headerW, ctrlW
    Window.LayoutPageSearch()
end

---------------------------------------------------------------------------
-- Header map strips (one per page, chosen by page key, else by section)
---------------------------------------------------------------------------
Window.MAPS = {
    drowned = "The Drowned City", wetlands = "Excavation Site: Wetlands", lordaeron = "Ruins of Lordaeron",
    thanes = "Hall of Thanes", kroldok = "Krol'dok Stronghold", shaper = "Shaper's Terrace",
    blackmaw = "Blackmaw Hold", dalaran = "City of Dalaran",
}
Window.PAGE_MAPS = {
    roster = "drowned", versions = "drowned", guide = "dalaran", feed = "wetlands", community = "wetlands", coguild = "lordaeron",
    blessings = "kroldok", cooldowns = "kroldok", council = "thanes", attune = "thanes",
    professions = "shaper", stats = "blackmaw",
}
Window.SECTION_MAPS = { guild = "drowned", raid = "thanes", forever = "shaper", me = "blackmaw", settings = "dalaran" }
local MAP_ASPECT = 1024 / 128

function Window.MapFor(page)
    if not page then return nil end
    return page.map or Window.PAGE_MAPS[page.key] or Window.SECTION_MAPS[page.section]
end

function Window.UpdateMap()
    if not frame then return end
    local key = settings().theme.headerMaps ~= false and Window.MapFor(current) or nil
    local name = key and Window.MAPS[key]
    if name then
        frame.map:SetTexture(ns.media .. "Maps\\" .. key)
        frame.map:Show()
        frame.mapShade:Show()
        frame.mapCredit:Hide()
    else
        frame.map:Hide()
        frame.mapShade:Hide()
        frame.mapCredit:Hide()
    end
end

-- the strip keeps (roughly) its proportions: wide headers show a thinner slice, narrow ones less of the width
function Window.CropMap(headerW)
    -- full header width: the strip's own alpha fade then runs out under the controls
    local mw = math.max(200, headerW or 900)
    frame.map:SetWidth(mw)
    local aspect = mw / HEADER_H
    if aspect >= MAP_ASPECT then
        local vh = math.max(0.7, MAP_ASPECT / aspect) -- slight stretch instead of a too thin slice
        frame.map:SetTexCoord(0, 1, (1 - vh) / 2, (1 + vh) / 2)
    else
        frame.map:SetTexCoord(0, aspect / MAP_ASPECT, 0, 1)
    end
end

---------------------------------------------------------------------------
-- Sidebar status: online members, partner guild, new feed entries
---------------------------------------------------------------------------
function Window.LayoutStatus()
    if not frame or frame.compact then return end
    local w = frame.side:GetWidth() - 1
    local gap, pad = 4, 10
    local bw = math.floor((w - pad * 2 - gap * 2) / 3)
    for i, b in ipairs(frame.chips) do
        b:ClearAllPoints()
        b:SetWidth(bw)
        b:SetPoint("LEFT", frame.status, "LEFT", pad + (i - 1) * (bw + gap), 0)
        -- label + icon stay inside: the label is cut ("…") when it is too long
        local room = bw - 10 - (b.icon and 17 or 0)
        b.label:SetWidth(0)
        local tw = b.label:GetStringWidth() or 0
        b.label:SetWidth(math.min(tw + 1, room))
    end
end

function Window.UpdateStatus(animate)
    if not frame or not frame:IsShown() then return end
    local total, online = 0, 0
    for _, m in pairs(ns.Guild and ns.Guild.members or {}) do
        total = total + 1
        if m.online then online = online + 1 end
    end
    local c1, c2, c3 = frame.chips[1], frame.chips[2], frame.chips[3]
    c1:SetText(("%d/%d"):format(online, total))
    c1.tipTitle, c1.tip = L.PAGE_ROSTER, { L.STATUS_ONLINE_TIP:format(online, total) }
    local partner = ns.CoGuild and ns.CoGuild.OnlineCount and ns.CoGuild.OnlineCount() or 0
    c2:SetText(partner > 0 and tostring(partner) or L.STATUS_PARTNER)
    c2.tipTitle, c2.tip = L.PAGE_COGUILD, { L.STATUS_PARTNER_TIP:format(partner) }
    local new = ns.Feed and ns.Feed.NewCount and ns.Feed.NewCount() or 0
    c3:SetText(L.STATUS_NEW:format(new))
    c3.tipTitle, c3.tip = L.PAGE_FEED, { L.STATUS_NEW_TIP }
    Window.LayoutStatus()
    local w = frame.rail:GetWidth() or 0
    local frac = total > 0 and online / total or 0
    local fillW = math.max(1, w * frac)
    frame.railFill:SetShown(online > 0)
    -- opening: the bar grows in once; later changes glide (Motion; off = no animation)
    if animate then
        UI.Motion.Stop(frame.railFill, "glide")
        frame.railFill.lgFrac = frac
        frame.railFill:SetWidth(fillW)
        frame.railGrow:Stop()
        if UI.Motion.Time("glide") then frame.railGrow:Play() end
    else
        UI.Motion.GlideWidth(frame.railFill, frac, w, 1)
    end
    frame.shineMove:SetOffset(fillW + 40, 0)
end

ns.On("LG_ROSTER", function() ns.Debounce("lg-status", 1, Window.UpdateStatus) end)
ns.On("LG_COGUILD", function() ns.Debounce("lg-status", 1, Window.UpdateStatus) end)

-- "Move elements": unlocks the cooldown displays and shows the preview
function Window.ToggleMovers()
    local cd = settings().cd
    local unlocking = not (ns.Movers and ns.Movers.active)
    if unlocking then
        cd.locked = false
        -- sample entries only with "Previews" on (unlock bar); a running
        -- preview (/lg test cd) is left alone
        if settings().movers ~= nil and settings().movers.previews == true then ns.Cooldowns.SetPreview(true) end
    else
        cd.locked = true
        ns.Cooldowns.SetPreview(false)
    end
    if ns.Movers then ns.Movers.SetActive(unlocking) end
    ns.Fire("LG_COOLDOWNS")
    Window.UpdateMoveButton()
end

-- Unlock mode: the window steps aside while elements are placed and comes
-- back (on the same page) when they are locked again
local reopenAfterMovers
local moversWere = false
ns.On("LG_MOVERS", function(_, active)
    active = active and true or false
    if active == moversWere then return end   -- only when unlock mode starts or ends
    moversWere = active
    if active then
        if frame and frame:IsShown() then
            reopenAfterMovers = current and current.key or true
            frame:Hide()
        end
    elseif reopenAfterMovers then
        local key = reopenAfterMovers
        reopenAfterMovers = nil
        Window.Show(key ~= true and key or nil)
    end
end)

-- elements unlocked (sidebar "Unlock mode" shows it with an accent icon and a ring)
function Window.MoversActive()
    return ns.Movers and ns.Movers.active == true or false
end

function Window.UpdateMoveButton()
    if not frame then return end
    if frame.unlockItem then
        frame.unlockItem.text:SetText(Window.MoversActive() and L.MOVE_DONE or L.NAV_UNLOCK)
    end
    Window.UpdateNav()
end

---------------------------------------------------------------------------
-- Page search (header): filters the current page
---------------------------------------------------------------------------
function Window.LayoutPageSearch()
    if not frame or not frame.pageSearch then return end
    local ps = frame.pageSearch
    local page = current
    if not page or not page.Search or frame.collapsed then ps:Hide(); return end
    -- always the same width, so the pages can keep exactly this corner free
    ps:SetWidth(Window.SEARCH_W)
    ps:ClearAllPoints()
    ps:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", 0, -(page.searchY or 1))
    ps:Show()
end

-- room a page leaves free in its top right corner for the page search
function Window.SearchReserve()
    return Window.SEARCH_RESERVE
end

function Window.UpdatePageSearch()
    if not frame or not frame.pageSearch then return end
    local ps, page = frame.pageSearch, current
    if page and page.Search then
        ps.placeholder:SetText(page.searchHint or L.SEARCH_PAGE:format(page.title))
        if ps:GetText() ~= (page.query or "") then ps:SetText(page.query or "") end
        ps.count:SetText("")
    end
    Window.LayoutPageSearch()
end

-- runs the page's search and shows its number of hits in the field
function Window.RunPageSearch(page)
    local n = ns.Try(page.Search, page.query or "")
    if not frame or current ~= page then return end
    local ps = frame.pageSearch
    local q = page.query or ""
    if q:find("%S") and type(n) == "number" then
        ps.count:SetText(n > 0 and L.SEARCH_HITS:format(n) or Theme.HexColor("warn", L.SEARCH_NO_HITS))
        ps:SetTextInsets(28, 26 + math.max(30, (ps.count:GetStringWidth() or 30) + 8), 0, 0)
    else
        ps.count:SetText("")
        ps:SetTextInsets(28, 26, 0, 0)
    end
end

-- fills the page search (e.g. from the global search) and runs it right away
function Window.SetPageSearch(text)
    local page = current
    if not page or not page.Search or not frame then return end
    page.query = text or ""
    frame.pageSearch:SetText(page.query)
    Window.RunPageSearch(page)
end

---------------------------------------------------------------------------
-- Search mark ("jump to"): one at a time; the next click in the window, a page
-- change or closing the window removes it
---------------------------------------------------------------------------
local clearMark
function Window.SetMark(fn)
    if clearMark then ns.Safe(clearMark) end
    clearMark = fn
    -- the click that picked the result must not remove the new mark
    Window.markSince = GetTime()
end
function Window.ClearMark()
    if clearMark then local fn = clearMark; clearMark = nil; ns.Safe(fn) end
end
ns.On("GLOBAL_MOUSE_DOWN", function()
    if not clearMark or not frame or not frame:IsShown() then return end
    if GetTime() - (Window.markSince or 0) < 0.3 then return end
    if frame:IsMouseOver() then Window.ClearMark() end
end)

---------------------------------------------------------------------------
-- Global search (sidebar): pages, settings, guide, commands, members, recipes
---------------------------------------------------------------------------
local LIMIT = 6
local CRUMB = "  ›  "   -- breadcrumb separator in the second line

-- 0 = starts with, 1 = word starts with, 2 = contains, nil = no match
local function score(text, q)
    text = (text or ""):lower()
    if q == "" then return 2 end
    local i = text:find(q, 1, true)
    if not i then return nil end
    if i == 1 then return 0 end
    -- word starts: also later in the text ("auto role" → "role")
    local pos = i
    while pos do
        if pos == 1 or text:sub(pos - 1, pos - 1):find("[%s%p]") then return 1 end
        pos = text:find(q, pos + 1, true)
    end
    -- in the middle of a word only from three letters on (short queries stay precise)
    return #q >= 3 and 2 or nil
end

local function sorted(list)
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        return (a.sort or "") < (b.sort or "")
    end)
    return list
end

local function iconSetter(name, role)
    return function(tex)
        Theme.SetIcon(tex, name)
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetVertexColor(Theme.Color(role or "bronze"))
    end
end

function Window.SearchEntries(q)
    q = (q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local out = {}
    local function add(title, list, limit)
        if #list == 0 then return end
        out[#out + 1] = { head = title }
        for i = 1, math.min(#list, limit or LIMIT) do out[#out + 1] = list[i] end
    end
    local sectionTitle = {}
    for _, sec in ipairs(Window.SECTIONS) do sectionTitle[sec.key] = L[sec.title] end

    -- pages (all of them when nothing is typed: quick navigation)
    local list = {}
    for _, page in ipairs(pageList) do
        if Window.PageVisible(page) then
            local sc = score(page.title, q) or (q ~= "" and score(page.key, q))
            if sc then
                list[#list + 1] = { score = sc, sort = string.format("%03d", page.order), text = page.title,
                    sub = L.SEARCH_CRUMB_PAGE .. (sectionTitle[page.section] and (CRUMB .. sectionTitle[page.section]) or ""),
                    value = { kind = "page", key = page.key }, setIcon = iconSetter(page.icon) }
            end
        end
    end
    add(L.SEARCH_PAGES, sorted(list), q == "" and 99 or LIMIT)
    if q == "" then return out end

    -- settings (rows of every settings form): the same label in several places
    -- is one entry ("3 places: …") that opens to its places
    list = {}
    local groups, seen = {}, {}
    for _, form in ipairs(UI.forms or {}) do
        local page = form.page and pages[form.page]
        if page and not form.noIndex and Window.PageVisible(page) then
            local function offer(label, sc, card, isSection)
                if not sc then return end
                local id = page.key .. "\1" .. (card or "") .. "\1" .. label .. (isSection and "\1s" or "")
                if seen[id] then return end
                seen[id] = true
                local gk = (isSection and "s\1" or "r\1") .. label:lower()
                local g = groups[gk]
                if not g then
                    g = { label = label, isSection = isSection, score = sc, places = {} }
                    groups[gk] = g
                    list[#list + 1] = g
                end
                g.score = math.min(g.score, sc)
                local crumb = page.title .. ((not isSection and card and card ~= "") and (CRUMB .. card) or "")
                g.places[#g.places + 1] = { page = page, card = card, crumb = crumb,
                    value = { kind = "setting", key = page.key, label = label, form = form } }
            end
            for _, section in ipairs(form.sections) do
                -- the card itself ("Import / export", "Sound" …)
                if section.title ~= "" then offer(section.title, score(section.title, q), section.title, true) end
                for _, row in ipairs(section.rows) do
                    local label = row.label and row.label:GetText() or row.searchTitle
                    -- rows that are switched off for you (show = false) are not offered
                    if row.opts and row.opts.show and not row.opts.show() then label = nil end
                    if label and label ~= "" then
                        local sc = score(label, q)
                        if not sc and #q >= 3 and form.RowText(row):lower():find(q, 1, true) then sc = 3 end
                        offer(label, sc, section.title)
                    end
                    -- buttons are settings, too ("Export", "Test sound" …)
                    for _, btn in ipairs(row.buttons or {}) do
                        local t = btn.label and btn.label:GetText()
                        if t and t ~= "" then offer(t, score(t, q), section.title) end
                    end
                end
            end
        end
    end
    for i, g in ipairs(list) do
        local prefix = g.isSection and L.SEARCH_SECTION or nil
        local icon = iconSetter(g.isSection and "layout-grid" or "settings", "muted")
        local e = { score = g.score, sort = g.label, text = g.label, prefix = prefix, setIcon = icon }
        if #g.places == 1 then
            e.sub, e.value = g.places[1].crumb, g.places[1].value
        else
            -- "3 places: Unit Frames, Raid" – pages, or the cards when it is one page
            local names, have, pagesN = {}, {}, {}
            for _, pl in ipairs(g.places) do if not pagesN[pl.page.key] then pagesN[pl.page.key] = true; pagesN[#pagesN + 1] = pl.page.title end end
            local byCard = #pagesN == 1
            for _, pl in ipairs(g.places) do
                local n = byCard and (pl.card ~= "" and pl.card or pl.page.title) or pl.page.title
                if not have[n] then have[n] = true; names[#names + 1] = n end
            end
            e.sub = L.SEARCH_PLACES:format(#g.places, table.concat(names, ", "))
            e.children = {}
            for _, pl in ipairs(g.places) do
                e.children[#e.children + 1] = { text = g.label, prefix = prefix, sub = pl.crumb, value = pl.value, setIcon = icon }
            end
        end
        list[i] = e
    end
    add(L.SEARCH_SETTINGS, sorted(list), 6)

    -- (guide topics and the test suite are not searched here: the Guide and
    -- Test suite pages have their own search)

    -- members of the guild
    list = {}
    for key, m in pairs(ns.Guild and ns.Guild.members or {}) do
        local name = ns.Names.Display(m.name or key)
        local sc = score(name, q)
        if sc then
            local r, g, b = ns.ClassColor(m.class)
            local info = {}
            if m.level then info[#info + 1] = L.SEARCH_LEVEL:format(m.level) end
            if m.class then info[#info + 1] = ns.ClassName and ns.ClassName(m.class) or m.class end
            if m.rank then info[#info + 1] = m.rank end
            list[#list + 1] = { score = sc + (m.online and 0 or 0.5), sort = name, text = ns.ColorName(name, m.class),
                sub = L.SEARCH_CRUMB_MEMBER .. (#info > 0 and (CRUMB .. table.concat(info, " · ")) or ""),
                tag = m.online and L.SEARCH_ONLINE or nil,
                value = { kind = "member", key = key },
                setIcon = function(tex)
                    tex:SetVertexColor(1, 1, 1)
                    if not ns.SetSpecIcon(tex, m.class, ns.SpecPoints(ns.Database.Member(key))) then tex:SetTexture(nil) end
                end, border = { r * 0.6, g * 0.6, b * 0.6 } }
        end
    end
    add(L.SEARCH_MEMBERS, sorted(list), 5)

    -- commands
    list = {}
    for _, g in ipairs(ns.Commands or {}) do
        for _, c in ipairs(g.key == "test" and {} or g.commands) do
            local text = ns.CommandText(c, g)
            local sc = score(c.cmd, q) or score(text, q)
            if not sc and #q >= 3 and (c.desc or ""):lower():find(q, 1, true) then sc = 3 end
            if g.key == "test" and sc and not q:find("test", 1, true) then sc = sc + 1 end
            if sc then
                list[#list + 1] = { score = sc, sort = text, hlRole = "text", text = Theme.HexColor("accent", text), sub = c.desc,
                    value = { kind = "command", c = c, g = g }, setIcon = iconSetter("chevron-right", "accent") }
            end
        end
    end
    add(L.SEARCH_COMMANDS, sorted(list), 5)

    -- recipes: hands the text to the crafting search
    if #q >= 3 and Window.PageVisible(pages.professions or { hidden = true }) then
        add(L.SEARCH_RECIPES, { { text = L.SEARCH_RECIPES_FOR:format(q), sub = L.PAGE_PROFESSIONS .. CRUMB .. L.SEARCH_CRUMB_CRAFT,
            value = { kind = "recipe", q = q }, setIcon = iconSetter("hammer") } })
    end
    if #out == 0 then
        out[1] = { head = L.SEARCH_NOTHING:format(q) }
    end
    return out
end

function Window.PickSearch(v)
    if type(v) ~= "table" then return end
    if v.kind == "page" then
        Window.Show(v.key)
    elseif v.kind == "setting" then
        -- jump there: the whole page stays visible, the setting is scrolled into view and flashes
        Window.Show(v.key)
        if (pages[v.key].query or "") ~= "" then Window.SetPageSearch("") end
        if v.form and v.form.reveal then ns.Safe(v.form.reveal) end
        if not (v.form and v.form.JumpTo and v.form:JumpTo(v.label)) then Window.SetPageSearch(v.label) end
    elseif v.kind == "guide" then
        ns.Guide.Open(v.key)
    elseif v.kind == "member" then
        Window.Show("roster")
        if (pages.roster.query or "") ~= "" then Window.SetPageSearch("") end
        if ns.Roster and ns.Roster.JumpTo then ns.Roster.JumpTo(v.key) end
    elseif v.kind == "command" then
        local c, g = v.c, v.g
        if g.chat or (c.args and c.args:sub(1, 1) == "<") then
            local text = ns.CommandText(c, g):gsub("%s*[<%[].*$", "")
            if ChatFrame_OpenChat then ChatFrame_OpenChat(text .. " ") end
        elseif g.runnable and c.run then
            ns.Safe(c.run, "")
        else
            ns.HandleSlash(c.cmd)
        end
    elseif v.kind == "recipe" then
        ns.HandleSlash("craft " .. v.q)
    end
end

function Window.OpenSearch(text)
    if not frame or not frame:IsShown() then Window.Show() end
    if frame.collapsed then Window.Collapse(false) end
    Window.BuildAll()
    local gs = frame.globalSearch
    UI.SearchMenu(gs, {
        width = 440, twoLine = true, placeholder = L.SEARCH_ALL, text = text, hint = L.SEARCH_KEYS,
        point = { "TOPLEFT", "TOPLEFT", -8, 8 },
        build = Window.SearchEntries, onPick = Window.PickSearch,
    })
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
-- pages with a description (page.head) and no tabs of their own get a tab bar
-- with just the page name, like the pages with tabs; the page search sits on its right
Window.TAB_ROW_H = 40
function Window.PageTabs(page)
    local bar = UI.SubTabs(frame.content, { { key = page.key, title = page.title } }, function() end)
    bar:Select(page.key)
    return bar
end

local function build(page)
    if page.frame then return end
    page.frame = CreateFrame("Frame", nil, frame.content)
    page.frame:SetAllPoints()
    Window.building, Window.buildingFrame, Window.ownTabs = page.key, page.frame, nil
    ns.Safe(page.builder, page.frame, page)
    local own = Window.ownTabs
    Window.building, Window.buildingFrame, Window.ownTabs = nil, nil, nil
    -- (only a tab row at the very top is the page's top row)
    if own then
        local _, _, _, _, y = own:GetPoint(1)
        if not y or math.abs(y) > 1 then own = nil end
    end
    if own then
        -- the page's own tabs are the top row (the page search on its right, one line under both)
        page.tabBar = own
        if own.divider then
            own.divider:ClearAllPoints()
            own.divider:SetPoint("BOTTOMLEFT", own, "BOTTOMLEFT")
            own.divider:SetPoint("RIGHT", frame.content, "RIGHT")
        end
    elseif page.head then
        local bar = Window.PageTabs(page)
        page.frame:ClearAllPoints()
        page.frame:SetPoint("TOPLEFT", 0, -Window.TAB_ROW_H)
        page.frame:SetPoint("BOTTOMRIGHT")
        bar:SetParent(page.frame)
        bar:SetPoint("TOPLEFT", frame.content, "TOPLEFT")
        bar:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", -Window.SearchReserve(), 0)
        page.tabBar = bar
    -- pages without a top row of their own give the page search a row above them
    elseif page.searchRow then
        page.frame:ClearAllPoints()
        page.frame:SetPoint("TOPLEFT", 0, -(Window.SEARCH_H + 10))
        page.frame:SetPoint("BOTTOMRIGHT")
    end
end

-- builds every visible page once (hidden), so the search knows all settings
function Window.BuildAll()
    if not frame then create() end
    if frame.allBuilt then return end
    frame.allBuilt = true
    for _, page in ipairs(pageList) do
        if not page.frame and Window.PageVisible(page) then
            build(page)
            if page ~= current then page.frame:Hide() end
        end
    end
end

-- the largest window scale at which the window still fits the screen (5 % steps, 100 %–200 %)
function Window.MaxScale()
    local win = settings().window
    local w, h = win.w or (frame and frame:GetWidth()) or 1160, win.h or (frame and frame:GetHeight()) or 760
    local fit = math.min((UIParent:GetWidth() or 1920) / w, (UIParent:GetHeight() or 1080) / h)
    return math.max(1, math.min(2, math.floor(fit * 20) / 20))
end
function Window.FitScale()
    if not frame or not frame.scaleSlider then return end
    local maxS = Window.MaxScale()
    frame.scaleSlider:SetRange(0.75, maxS)
    local theme = settings().theme
    if (theme.windowScale or 1) > maxS + 0.001 or (theme.windowScale or 1) < 0.75 - 0.001 then
        theme.windowScale = math.max(0.75, math.min(maxS, theme.windowScale or 1))
        applyLook()
    end
end

function Window.Show(key)
    if not frame then create() end
    Window.FitScale()
    UI.Motion.CancelClose(frame)
    local first
    for _, p in ipairs(pageList) do if p.section ~= "top" and Window.PageVisible(p) then first = p break end end
    local page = pages[key or (current and current.key) or ""] or current or first or pageList[1]
    if not page then return end
    -- folded into the small piece: unfold first (then this page opens)
    if frame.collapsed then Window.Collapse(false, nil, key) end
    local switching = current and current ~= page and frame:IsShown()
    if current and current ~= page and current.frame then current.frame:Hide(); Window.ClearMark() end
    current = page
    if page.newIn and ns.db then
        local st = settings()
        st.seenNew = st.seenNew or {}
        st.seenNew[page.key] = page.newIn
    end
    ns.Prof.Run("build", "page " .. tostring(page.key), build, page)
    -- (a page opened while this one was built has taken over)
    if current ~= page then return end
    -- only this page shows: every other built page goes (also one left
    -- standing by a module switched off or a page opened while another was built)
    for _, p in pairs(pages) do
        if p ~= page and p.frame and p.frame:IsShown() then p.frame:Hide() end
    end
    page.frame:Show()
    if switching then UI.Motion.FadeIn(page.frame, "page") end
    Window.UpdateNav()
    Window.Responsive()
    Window.UpdatePageSearch()
    if frame.FitFooter then frame.FitFooter() end
    if frame:IsShown() then
        if page.OnShow then ns.Safe(page.OnShow, page) end
    else
        frame:Show()
    end
end

-- a module page with its "Settings" tab open
-- opens a page's settings (its "Settings" tab, wherever it was left);
-- label: a section title or setting – scrolled into view and flashed
-- ("Element options" of the elements in Unlock mode)
function Window.ShowSettings(key, label)
    Window.Show(key)
    local page = pages[key]
    if not page then return end
    if page.ShowSettings then ns.Safe(page.ShowSettings) end
    if not label then return end
    if (page.query or "") ~= "" then Window.SetPageSearch("") end
    for _, form in ipairs(ns.UI.forms) do
        if form.page == key and form.JumpTo then
            if form.reveal then ns.Safe(form.reveal) end
            if form:JumpTo(label) then return true end
        end
    end
end

-- closes the window with a short fade (Escape still closes it at once)
function Window.Close()
    if frame then UI.Motion.Close(frame) end
end

function Window.Toggle(key)
    -- collapsed to the small piece: /lg and the minimap button expand it
    if frame and frame.collapsed and frame:IsShown() then Window.Show(key); return end
    if frame and frame:IsShown() and (not key or (current and current.key == key)) then
        Window.Close()
    else
        Window.Show(key)
    end
end

function Window.IsShown(key)
    return frame and frame:IsShown() and (not key or (current and current.key == key))
end

-- key of the page that is open (nil while the window is closed)
function Window.CurrentKey()
    return frame and frame:IsShown() and current and current.key or nil
end

function Window.Refresh(key)
    if Window.IsShown(key) and current.OnShow then ns.Safe(current.OnShow, current) end
end

ns.On("LG_THEME", function()
    if not frame then return end
    applyLook()
    Window.UpdateNav()
    Window.UpdateMoveButton()
    if frame:IsShown() and current and current.OnShow then ns.Safe(current.OnShow, current) end
end)
ns.On("LG_COOLDOWNS", function() Window.UpdateMoveButton() end)

-- Addon compartment (retail-style addon menu)
function LiebeGruesse_OnCompartmentClick() Window.Toggle() end
function LiebeGruesse_OnCompartmentEnter(_, button)
    UI.Tooltip(button or UIParent, ns.title, { L.MINIMAP_TIP })
end
function LiebeGruesse_OnCompartmentLeave() GameTooltip:Hide() end

-- timed while /lg perf records
do
    local P = ns.Prof
    for _, name in ipairs({ "BuildNav", "UpdateNav", "Responsive", "Refresh", "Show", "Close", "Toggle", "Collapse" }) do
        local raw = Window[name]
        if raw then Window[name] = function(...) return P.Run("window", "Window." .. name, raw, ...) end end
    end
end

-- another screen size or UI scale: the largest window scale follows
ns.On("DISPLAY_SIZE_CHANGED", function() if Window.FitScale then Window.FitScale() end end)
ns.On("UI_SCALE_CHANGED", function() if Window.FitScale then Window.FitScale() end end)
