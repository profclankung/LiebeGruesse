-- Main window: brand and grouped navigation on the left, page header with
-- opacity/scale controls, page area and a footer with Reload UI / Close.
local _, ns = ...
local UI, Theme = ns.UI, ns.Theme
local L = ns.L

local Window = {}
ns.Window = Window
local pages, pageList = {}, {}
local frame, current

-- sizes of the window design 2.0 (the mockup at 1440 px wide, times 0.8)
local SIDEBAR_W, HEADER_H, FOOTER_H = 264, 107, 77
local BRAND_H, TOP_NAV_Y, SEARCH_GAP, SEARCH_STRIP_H, NAV_TOP_GAP, NAV_BOTTOM = 74, 84, 16, 24, 13, 82
local TAB_GAP, CONTENT_L, CONTENT_R, MAP_H = 5, 37, 32, 106
local HEADER_SLIDER_W = 96
local SHAPES = "Interface\\AddOns\\LiebeGruesse\\Media\\Shapes\\"
-- page search: right end of the page's tab row; pages keep this corner free
Window.SEARCH_W, Window.SEARCH_H = 184, 24
-- (design 3: the page search waits as a magnifier button and opens over the tab row)
Window.SEARCH_BTN = 34
Window.SEARCH_RESERVE = 34 + 14

-- "#rrggbb" -> { r, g, b, 1 } (the frame's own fixed tones)
local function C(h)
    h = h:gsub("#", "")
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, 1 }
end
-- title case for headings ("RAID TOOLS" -> "Raid Tools")
local function titleCase(s)
    return (tostring(s or ""):lower():gsub("(%a)([%w']*)", function(a, rest) return a:upper() .. rest end))
end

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
    local page = { key = key, title = UI.TitleCase and UI.TitleCase(title) or title, order = order or 50, builder = builder,
        section = opts.section or "guild", icon = Theme.PageIcon(key) or opts.icon or "sparkles", hidden = opts.hidden, module = opts.module,
        visible = opts.visible, badge = opts.badge, newIn = opts.new, active = opts.active,
        -- group: pages shown as tabs of one entry (the page whose key is the group is the entry)
        group = opts.group, tab = opts.tab and (UI.TitleCase and UI.TitleCase(opts.tab) or opts.tab) }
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
    frame.cpuText:SetText(ms and L.CPU_BLOCK:format(ms, pct) or "")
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
    if page.group and page.group ~= page.key then return false end
    if page.visible and not page.visible() then return false end
    return true
end
function Window.ModuleOn(page)
    return not (page and page.module and ns.db and not ns.Database.ModuleOn(page.module))
end
-- power button: switches the page's module on or off
function Window.ToggleModule(page)
    if not (page and page.module and ns.db) or ns.Database.ModuleRequired(page.module) then return end
    local on = ns.Database.ModuleOn(page.module)
    -- a module in its own folder: on = its folder is loaded; always asked, then
    -- the click reloads and switches the folder
    local own = ns.Database.MODULE_ADDON[page.module] ~= nil and page.module ~= "greet"
    if own then
        UI.ConfirmModule(page.module, not ns.Database.ModuleLoaded(page.module))
        return
    end
    if on and current == page then
        if page.frame then page.frame:Hide() end
        current = nil
        for _, p in ipairs(pageList) do
            if p ~= page and p.section ~= "top" and Window.PageVisible(p) then Window.Show(p.key); break end
        end
    end
    ns.Database.SetModule(page.module, not on)
end

-- the on / off dots next to the tabs of the page shown (after a switch changed)
function Window.RefreshDots()
    local p = current
    if not p then return end
    if p.groupDots then ns.Safe(p.groupDots) end
    if p.RefreshDots then ns.Safe(p.RefreshDots) end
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
        if final and Window.LayoutFrame then Window.LayoutFrame() end   -- lines stay one screen pixel
        if final and UI.RoundRefresh then UI.RoundRefresh() end          -- rounded boxes redraw their pixels
        if final and frame.tileGrain then frame.tileGrain() end          -- grain stays one texel per pixel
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
    -- the window keeps its edge, but no fill of its own: its fill sits on the
    -- same frame level as the background art (frame.back) and in game hides it
    do
        local setColor = frame.SetBackdropColor
        frame.SetBackdropColor = function(self, r, g, b) setColor(self, r, g, b, 0) end
        frame:SetBackdropColor(Theme.Color("bg"))
        frame.lgCoverColor = function() return 0.067, 0.059, 0.059 end
    end
    frame:SetSize(math.max(1040, win.w or 1160), math.max(680, win.h or 760))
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
    if frame.SetResizeBounds then frame:SetResizeBounds(1040, 680, 1900, 1300) end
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
        region:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); save(); if Window.LayoutFrame then Window.LayoutFrame() end end)   -- (kinks on whole pixels again)
    end

    -------------------------------------------------------------------
    -- background (design 2.0): dark umber with a cool light top right, a warm
    -- one in the middle, soft dark patches, fine grain and a vignette. On a
    -- layer of its own, so the folded piece (Window.Collapse) does not show it.
    -------------------------------------------------------------------
    local back = CreateFrame("Frame", nil, frame)
    back:SetAllPoints()
    back:SetFrameLevel(frame:GetFrameLevel())
    frame.back = back
    -- #121010 at the top to #0d0b0b at the bottom: the bottom colour, the top one fading out over it
    local base = back:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetColorTexture(0.051, 0.043, 0.043, 1)
    base:SetAllPoints()
    local baseTop = UI.VGradient(back, { 0.071, 0.063, 0.063, 1 }, { 0.071, 0.063, 0.063, 0 }, "BACKGROUND")
    baseTop:SetDrawLayer("BACKGROUND", -7)
    baseTop:SetAllPoints()
    local function shape(file, layer, sub, color)
        local t = back:CreateTexture(nil, layer, nil, sub)
        t:SetTexture(SHAPES .. file)
        t:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
        return t
    end
    frame.glowCool = shape("soft-radial", "BACKGROUND", -6, { 0.122, 0.141, 0.169, 0.45 })   -- (the mockup has it under an opaque map: only a hint shows)
    frame.glowWarm = shape("soft-radial", "BACKGROUND", -6, C("#1a1514"))
    -- (the blotch picture holds the final alpha: .35 n - .12 of the mockup)
    local mottle = shape("mottle", "BACKGROUND", -5, { 0, 0, 0, 1 })
    mottle:SetAllPoints()
    -- grain: one texel per screen pixel, tiled (stretched it turned into blots)
    local grain = back:CreateTexture(nil, "BACKGROUND", nil, -4)
    grain:SetTexture(SHAPES .. "grain", "REPEAT", "REPEAT")
    grain:SetVertexColor(1, 0.9, 0.8, 0.06)
    grain:SetAllPoints()
    local function tileGrain()
        local w, h = back:GetWidth() or 0, back:GetHeight() or 0
        if w <= 0 or h <= 0 then return end
        local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
        local px = (ph and ph > 0) and (ph / 768 * (back:GetEffectiveScale() or 1)) or 1
        grain:SetTexCoord(0, w * px / 256, 0, h * px / 256)
    end
    back:HookScript("OnSizeChanged", tileGrain)
    back:HookScript("OnShow", tileGrain)
    tileGrain()
    frame.tileGrain = tileGrain
    local vignette = shape("vignette", "BORDER", -8, { 0, 0, 0, 0.3 })
    vignette:SetAllPoints()

    -------------------------------------------------------------------
    -- sidebar
    -------------------------------------------------------------------
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", 0, 0)
    side:SetPoint("BOTTOMLEFT", 0, 0)
    side:SetWidth(SIDEBAR_W)
    -- a faint light at the top, darker towards the bottom
    -- (two ramps: a white light fading out and a shade fading in, as the CSS gradient mixes them)
    local sTop = UI.VGradient(side, { 0, 0, 0, 0 }, { 0, 0, 0, 0.19 })
    sTop:SetPoint("TOPLEFT"); sTop:SetPoint("TOPRIGHT")
    local sLight = UI.VGradient(side, { 1, 1, 1, 0.024 }, { 1, 1, 1, 0 })
    sLight:SetAllPoints(sTop)
    local sBottom = UI.VGradient(side, { 0, 0, 0, 0.19 }, { 0, 0, 0, 0.33 })
    sBottom:SetPoint("TOPLEFT", sTop, "BOTTOMLEFT"); sBottom:SetPoint("BOTTOMRIGHT")
    side.shadeTop = sTop
    side:SetScript("OnSizeChanged", function(self, _, h) sTop:SetHeight(math.max(1, (h or 0) * 0.55)) end)
    frame.side = side

    local brand = CreateFrame("Frame", nil, side)
    brand:SetPoint("TOPLEFT")
    brand:SetPoint("TOPRIGHT")
    brand:SetHeight(BRAND_H)
    drag(brand)
    local bshade = UI.VGradient(brand, { 0.047, 0.039, 0.039, 0.8 }, { 0, 0, 0, 0.25 })
    bshade:SetAllPoints()
    local crest = brand:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "logo")
    crest:SetSize(46, 46)
    crest:SetPoint("LEFT", 18, 0)
    frame.crest = crest
    -- the name on one line, the two status chips below it
    local name = UI.Text(brand, 18, "text", "LEFT", nil, true)
    name:SetPoint("TOPLEFT", crest, "TOPRIGHT", 10, -1)
    name:SetText(ns.title or "Liebe Grüße")
    frame.brandName = name

    -- status chips: guild online, new feed entries
    local status = CreateFrame("Frame", nil, brand)
    status:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -5)
    status:SetPoint("RIGHT", brand, "RIGHT", -10, 0)
    status:SetHeight(18)
    frame.status = status
    -- tint: the chip's own colour (online green) for the edge, icon and a hint of the fill
    local function chip(icon, onClick, isNew, tint)
        local b = CreateFrame("Button", nil, status)
        b:SetHeight(18)
        UI.Round(b, 3)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(10, 10)
        b.icon:SetPoint("LEFT", 5, 0)
        Theme.SetIcon(b.icon, icon)
        b.label = UI.Text(b, 10, "text", "LEFT", nil, true)
        b.label:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
        b.isNew = isNew
        function b:Paint(hot)
            UI.painting = true
            if self.isNew and self.hasNew then
                local r, g, bl = Theme.Color("accent")
                local d = C("#161312")
                self:SetBackdropColor(d[1] + (r - d[1]) * 0.22, d[2] + (g - d[2]) * 0.22, d[3] + (bl - d[3]) * 0.22, 1)
                self:SetBackdropBorderColor(r * 0.55, g * 0.55, bl * 0.55, 1)
                self.label:SetTextColor(1, 1, 1)
            elseif tint then
                local r, g, bl = tint()
                local d = C("#161312")
                local k = hot and 0.26 or 0.16
                self:SetBackdropColor(d[1] + (r - d[1]) * k, d[2] + (g - d[2]) * k, d[3] + (bl - d[3]) * k, 1)
                self:SetBackdropBorderColor(r * 0.6, g * 0.6, bl * 0.6, 1)
                self.label:SetTextColor(1, 1, 1)
            else
                local f, e = C(hot and "#1f1b1a" or "#161312"), C(hot and "#6b6563" or "#3a3432")
                self:SetBackdropColor(f[1], f[2], f[3], 1)
                self:SetBackdropBorderColor(e[1], e[2], e[3], 1)
                local t = C("#d6d3d0")
                self.label:SetTextColor(t[1], t[2], t[3])
            end
            UI.painting = false
            if tint and not (self.isNew and self.hasNew) then
                local r, g, bl = tint()
                self.icon:SetVertexColor(r, g, bl, 1)
            else
                self.icon:SetVertexColor(1, 1, 1, 0.9)
            end
        end
        b:SetScript("OnEnter", function(self)
            self:Paint(true)
            if self.tip then UI.Tooltip(self, self.tipTitle, self.tip) end
        end)
        b:SetScript("OnLeave", function(self) self:Paint(false); GameTooltip:Hide() end)
        b:SetScript("OnClick", function() ns.Safe(onClick) end)
        function b:SetText(t) self.label:SetText(t) end
        if isNew then
            -- new entries: the chip glows softly in the accent colour (a small frame of its own)
            local pulse = CreateFrame("Frame", nil, b)
            pulse:SetPoint("TOPLEFT", -8, 8); pulse:SetPoint("BOTTOMRIGHT", 8, -8)
            pulse:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
            local light = pulse:CreateTexture(nil, "BACKGROUND")
            light:SetTexture(SHAPES .. "soft-radial")
            light:SetBlendMode("ADD")
            light:SetAllPoints()
            local function tint() light:SetVertexColor(Theme.Color("accent")) end
            tint()
            Theme.OnApply(tint)
            pulse:SetAlpha(0)
            local ag = pulse:CreateAnimationGroup()
            local up = ag:CreateAnimation("Alpha")
            up:SetFromAlpha(0); up:SetToAlpha(0.55); up:SetDuration(1.3)
            if up.SetSmoothing then up:SetSmoothing("IN_OUT") end
            ns.Loop(ag, "BOUNCE", "Window.lua: new chip")
            b.pulse, b.pulseAnim = pulse, ag
            pulse:Hide()
        end
        Theme.OnApply(function() b:Paint(false) end)
        b:Paint(false)
        return b
    end
    frame.chips = {
        chip("users", function() Window.Show("roster") end, nil, function() return Theme.Color("good") end),
        chip(Theme.PageIcon("feed"), function() Window.Show("feed") end, true),
    }

    -- fixed entries below the brand: Unlock mode, the pages of section "top"
    -- (General settings, Appearance, Patch notes) and the Guide; built in Window.BuildNav
    local topNav = CreateFrame("Frame", nil, side)
    topNav:SetPoint("TOPLEFT", side, "TOPLEFT", 0, -TOP_NAV_Y)
    topNav:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, -TOP_NAV_Y)
    ns.UI.Hair(topNav)
    topNav.items = {}
    frame.topNav = topNav

    -- search everything (pages, settings, guide, commands, members, recipes):
    -- below the fixed entries, above the page groups
    local searchStrip = CreateFrame("Frame", nil, side)
    searchStrip:SetPoint("TOPLEFT", topNav, "BOTTOMLEFT", 0, -SEARCH_GAP)
    searchStrip:SetPoint("TOPRIGHT", topNav, "BOTTOMRIGHT", 0, -SEARCH_GAP)
    searchStrip:SetHeight(SEARCH_STRIP_H)
    frame.searchStrip = searchStrip
    local gs = CreateFrame("Button", nil, searchStrip)
    UI.Round(gs, 3)
    gs:SetHeight(SEARCH_STRIP_H)
    local function paintSearch(hot)
        UI.painting = true
        local f, e = C("#191818"), hot and { Theme.Color("accent") } or C("#353231")
        gs:SetBackdropColor(f[1], f[2], f[3], 1)
        gs:SetBackdropBorderColor(e[1], e[2], e[3], 1)
        UI.painting = false
    end
    paintSearch(false)
    Theme.OnApply(function() paintSearch(false) end)
    gs.icon = UI.Icon(gs, "search", 12, "muted")
    gs.icon:SetPoint("CENTER")
    gs.text = UI.Text(gs, 10, "muted", "LEFT")
    gs.text:SetPoint("LEFT", 8, 0)
    gs.text:SetPoint("RIGHT", -8, 0)
    gs.text:SetText(L.SEARCH_ALL)
    gs:SetScript("OnClick", function() Window.OpenSearch() end)
    gs:SetScript("OnEnter", function(self)
        paintSearch(true)
        UI.Tooltip(self, L.SEARCH_ALL_TITLE, { L.SEARCH_ALL_TIP })
    end)
    gs:SetScript("OnLeave", function() paintSearch(false); GameTooltip:Hide() end)
    frame.globalSearch = gs
    -- the field shows its text; the icon sidebar shows the magnifier instead
    local function placeSearch(compact)
        gs:ClearAllPoints()
        gs:SetPoint("LEFT", searchStrip, "LEFT", compact and 12 or 22, 0)
        gs:SetPoint("RIGHT", searchStrip, "RIGHT", compact and -12 or -20, 0)
        gs.text:SetShown(not compact)
        gs.icon:SetShown(compact)
    end
    frame.placeSearch = placeSearch
    placeSearch(false)

    -- the page list tightens when the window is short and scrolls as a last resort
    frame.navScroll = CreateFrame("ScrollFrame", nil, side)
    frame.navScroll:SetPoint("TOPLEFT", searchStrip, "BOTTOMLEFT", 0, -NAV_TOP_GAP)
    frame.navScroll:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", -6, NAV_BOTTOM)
    frame.nav = CreateFrame("Frame", nil, frame.navScroll)
    frame.nav:SetSize(SIDEBAR_W, 1)
    frame.navScroll:SetScrollChild(frame.nav)
    -- thin scrollbar on the right edge, a soft fade and a chevron below when more follows
    frame.navBar = UI.ScrollBar(frame.navScroll, frame.nav, 3)
    local navFade = UI.VGradient(side, { 0.04, 0.035, 0.035, 0 }, { 0.04, 0.035, 0.035, 0.95 }, "ARTWORK")
    navFade:SetPoint("BOTTOMLEFT", frame.navScroll, "BOTTOMLEFT")
    navFade:SetPoint("BOTTOMRIGHT", frame.navScroll, "BOTTOMRIGHT")
    navFade:SetHeight(36)
    navFade:Hide()
    frame.navFade = navFade
    frame.navMore = CreateFrame("Button", nil, side)
    frame.navMore:SetSize(40, 18)
    frame.navMore:SetPoint("TOP", frame.navScroll, "BOTTOM", 0, -4)
    frame.navMore.icon = UI.Icon(frame.navMore, "chevron-down", 14, "textDim")
    frame.navMore.icon:SetPoint("CENTER")
    frame.navMore:SetScript("OnClick", function()
        local s = frame.navScroll
        local max = math.max(0, frame.nav:GetHeight() - s:GetHeight())
        s:SetVerticalScroll(math.min(max, s:GetVerticalScroll() + 120))
        frame.navBar.Update()
    end)
    frame.navMore:Hide()
    frame.navBar.onUpdate = function(atEnd, scrollable)
        frame.navMore:SetShown(scrollable and not atEnd)
        navFade:SetShown(scrollable and not atEnd)
    end
    frame.navScroll:SetScript("OnSizeChanged", function(self, w, h)
        frame.nav:SetWidth(w)
        frame.navBar.Update()
        if math.abs((frame.navBuiltH or 0) - (h or 0)) > 1 then ns.Debounce("lg-nav-fit", 0.05, Window.BuildNav) end
    end)
    frame.navItems, frame.navHeads, frame.navLines = {}, {}, {}

    -- below the bottom line: version (dev build: when it was copied into the game)
    -- on the left, the addon's CPU time on the right (the game's own profiler:
    -- the recent average per frame and its share of the frame time; read every
    -- 5 s, only while the window is open; not shown where the game has none)
    local ver = UI.Text(side, 9, "text", "LEFT")
    ver:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 18, 21)
    ver:SetAlpha(0.72)
    ver:SetText("v" .. ns.version .. (ns.devBuild and ns.devStamp and ("  ·  dev " .. ns.devStamp) or ""))
    local cpu = UI.Text(side, 9, "text", "RIGHT")
    cpu:SetPoint("TOPRIGHT", side, "BOTTOMRIGHT", -21, 62)
    cpu:SetWordWrap(true)
    if cpu.SetSpacing then cpu:SetSpacing(6) end
    cpu:SetAlpha(0.72)
    frame.cpuText = cpu
    frame.brandTexts = { name, ver, cpu }
    -- small "update available" chip next to the version (Window.SetUpdate)
    local upd = CreateFrame("Button", nil, side, "BackdropTemplate")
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

    -------------------------------------------------------------------
    -- header
    -------------------------------------------------------------------
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    header:SetHeight(HEADER_H)
    drag(header)
    frame.header = header
    if header.SetClipsChildren then header:SetClipsChildren(true) end
    local hshade = UI.VGradient(header, { 0.043, 0.035, 0.035, 0.69 }, { 0, 0, 0, 0.125 })
    hshade:SetDrawLayer("BACKGROUND", -8)
    hshade:SetAllPoints()
    -- map strip: the files fade out to the right (alpha); here darker on the left
    -- and at the bottom, so title and line under it stay readable
    local map = header:CreateTexture(nil, "BACKGROUND", nil, -4)
    map:SetPoint("TOPLEFT")
    map:SetHeight(MAP_H)
    map:SetVertexColor(0.85, 0.85, 0.85)
    map:SetAlpha(0.7)
    local function shadeH(a1, a2)
        local t = header:CreateTexture(nil, "BACKGROUND", nil, 0)
        t:SetTexture(Theme.WHITE)
        local c = C("#0d0b0b")
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], a1), CreateColor(c[1], c[2], c[3], a2))
        else
            t:SetVertexColor(c[1], c[2], c[3], (a1 + a2) / 2)
        end
        return t
    end
    frame.mapShades = { shadeH(0.92, 0.52), shadeH(0.52, 0.1), shadeH(0.1, 0) }
    local mapBottom = UI.VGradient(header, { 0.051, 0.043, 0.043, 0 }, { 0.051, 0.043, 0.043, 0.565 })
    mapBottom:SetDrawLayer("BACKGROUND", 1)
    mapBottom:SetPoint("BOTTOMLEFT"); mapBottom:SetPoint("BOTTOMRIGHT")
    mapBottom:SetHeight(HEADER_H * 0.45)
    frame.map, frame.mapBottom = map, mapBottom
    -- big page title, below it what the page is for; both fade in on a page switch
    local titleBox = CreateFrame("Frame", nil, header)
    titleBox:SetPoint("TOPLEFT")
    titleBox:SetPoint("BOTTOMRIGHT")
    frame.titleBox = titleBox
    frame.title = UI.Text(titleBox, 33, "text", nil, nil, true)
    frame.title:SetPoint("TOPLEFT", 37, -27)
    frame.sub = UI.Text(titleBox, 12, "text")
    frame.sub:SetAlpha(0.85)
    frame.sub:SetPoint("TOPLEFT", 38, -70)
    frame.sub:SetPoint("RIGHT", header, "RIGHT", -24, 0)
    -- search in this page only (pages that offer page.Search): placed in the tab row, see below
    local ps = UI.EditBox(frame, Window.SEARCH_W, Window.SEARCH_H, "")
    ps:SetTextInsets(10, 26, 0, 0)
    ps.placeholder:ClearAllPoints()
    ps.placeholder:SetPoint("LEFT", 10, 0)
    ps.placeholder:SetPoint("RIGHT", -26, 0)
    -- number of hits, right inside the field
    ps.count = UI.Text(ps, 10, "muted", "RIGHT", nil, true)
    ps.count:SetPoint("RIGHT", -26, 0)
    ps.clear = UI.IconButton(ps, "x", 20, function() ps:SetText(""); ps:ClearFocus() end)
    ps.clear:SetPoint("RIGHT", -2, 0)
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
    -- closed: a magnifier button; a click opens the field over the tab row
    local sb = UI.Button(frame, "", Window.SEARCH_BTN, Window.SEARCH_H + 4, function()
        ps.open = true
        Window.LayoutPageSearch()
        ps:SetFocus()
    end, "search")
    -- (no label: the magnifier sits in the middle of the button)
    if sb.icon then sb.icon:ClearAllPoints(); sb.icon:SetPoint("CENTER", sb, "CENTER", 0, 0) end
    sb.noFit = true
    sb:Hide()
    frame.searchBtn = sb
    frame.searchParts = { ps, sb }   -- (the guide tour points at whichever is shown)
    ps:HookScript("OnEditFocusLost", function()
        ps.open = nil
        ns.After(0, Window.LayoutPageSearch)
    end)

    -- window buttons in the top right corner: minimise (fold) and close
    local function winButton(icon, onClick)
        local b = CreateFrame("Button", nil, header)
        b:SetSize(32, 32)
        UI.Round(b, 3)
        b.icon = UI.Icon(b, icon, 14, "text")
        b.icon:SetPoint("CENTER")
        function b:Paint(hot)
            UI.painting = true
            local f = C("#1d1b1a")
            local e = hot and { Theme.Color("accent") } or C("#6b6866")
            self:SetBackdropColor(f[1], f[2], f[3], 1)
            self:SetBackdropBorderColor(e[1], e[2], e[3], 1)
            UI.painting = false
            local t = C("#e6e3e0")
            self.icon:SetVertexColor(t[1], t[2], t[3])
        end
        b:SetScript("OnEnter", function(self) self:Paint(true); if self.tip then UI.Tooltip(self, self.tip) end end)
        b:SetScript("OnLeave", function(self) self:Paint(false); GameTooltip:Hide() end)
        b:SetScript("OnClick", function() ns.Safe(onClick) end)
        Theme.OnApply(function() b:Paint(false) end)
        b:Paint(false)
        return b
    end
    local close = winButton("x", function() Window.Close() end)
    close:SetPoint("TOPRIGHT", -18, -10)
    close.tip = L.CLOSE
    frame.closeBtn = close
    local minimize = winButton("arrow-down-left", function() Window.Collapse(not frame.collapsed) end)
    minimize:SetPoint("RIGHT", close, "LEFT", -11, 0)
    minimize.tip = L.WIN_COLLAPSE
    frame.minimizeBtn = minimize
    -- the guild under the buttons
    frame.guildText = UI.Text(header, 10, "text", "RIGHT", nil, true)
    frame.guildText:SetAlpha(0.72)
    frame.guildText:SetPoint("TOPRIGHT", -17, -50)

    -- window scale (as the UI addon does it): a drag shows its value and
    -- applies on release, every wheel notch is a 5 % step at once, each change
    -- glides with the slider pinned so it stays under the cursor. Opacity and
    -- font size live in Appearance.
    local theme = settings().theme
    local function pct(v) return ("%d%%"):format(v * 100 + 0.5) end
    local scale
    scale = UI.Slider(header, nil, 0.75, 2, 0.05, function() return theme.windowScale or 1 end, function(v)
        theme.windowScale = v
        applyLook(scale)
    end, pct)
    scale:SetSize(HEADER_SLIDER_W, 16)
    Theme.RegisterText(scale.value, 10, "text", nil, true)
    Theme.SetFont(scale.value, Theme.Font(true), Theme.FontSize(10), "")
    scale.value:SetWidth(32)
    scale.defer = "drag"
    scale:SetPoint("RIGHT", minimize, "LEFT", -12, 0)
    local scaleLabel = UI.Text(header, 10, "text", "RIGHT", nil, true)
    scaleLabel:SetText(titleCase(L.HEADER_SCALE))
    scaleLabel:SetAlpha(0.92)
    scaleLabel:SetPoint("RIGHT", scale, "LEFT", -12, 0)
    frame.scaleSlider, frame.scaleLabel = scale, scaleLabel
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
    frame.headerSliders = { scale }
    -- texts change width with the font size: lay the header out again
    Theme.OnApply(function() if frame and frame:IsShown() then Window.Responsive() end end)
    -- a new accent: the active entry and the guild name take it
    Theme.OnApply(function() if frame then Window.BuildNav(); Window.UpdateNav(); Window.UpdateGuild() end end)

    -------------------------------------------------------------------
    -- tab row: a dark strip across the page area behind the page's top tabs
    -------------------------------------------------------------------
    local strip = CreateFrame("Frame", nil, frame)
    strip:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -TAB_GAP)
    strip:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -TAB_GAP)
    strip:SetHeight(Window.TAB_ROW_H)
    local sshade = UI.VGradient(strip, { 0, 0, 0, 0.31 }, { 0, 0, 0, 0.19 })
    sshade:SetAllPoints()
    -- the gap above the strip in the same shade (it showed as a light bar under the raised line)
    local gapShade = strip:CreateTexture(nil, "BACKGROUND")
    gapShade:SetColorTexture(0, 0, 0, 0.31)
    gapShade:SetPoint("BOTTOMLEFT", strip, "TOPLEFT")
    gapShade:SetPoint("BOTTOMRIGHT", strip, "TOPRIGHT")
    gapShade:SetHeight(TAB_GAP)
    local sl1 = strip:CreateTexture(nil, "BORDER")
    sl1:SetTexture(Theme.WHITE)
    local c1 = C("#0b0a0a")
    sl1:SetVertexColor(c1[1], c1[2], c1[3], 1)
    sl1:SetPoint("BOTTOMLEFT"); sl1:SetPoint("BOTTOMRIGHT"); ns.UI.Hair(sl1)
    local sl2 = strip:CreateTexture(nil, "BORDER")
    sl2:SetTexture(Theme.WHITE)
    local c2 = C("#3a3431")
    sl2:SetVertexColor(c2[1], c2[2], c2[3], 1)
    sl2:SetPoint("TOPLEFT", sl1, "BOTTOMLEFT"); sl2:SetPoint("TOPRIGHT", sl1, "BOTTOMRIGHT"); ns.UI.Hair(sl2)
    strip:Hide()
    frame.tabStrip = strip

    -------------------------------------------------------------------
    -- footer
    -------------------------------------------------------------------
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", 0, 0)
    footer:SetHeight(FOOTER_H)
    local fshade = UI.VGradient(footer, { 0, 0, 0, 0.25 }, { 0, 0, 0, 0.46 })
    fshade:SetAllPoints()
    -- Reload UI on the left, Close (accent edge and text) on the right, the small icons before it
    local reload = UI.Button(footer, L.RELOAD_UI, 157, 32, function() ns.Reload() end)
    reload:SetPoint("TOPLEFT", 20, -19)
    local closeBtn = UI.Button(footer, L.CLOSE, 141, 32, function() Window.Close() end)
    closeBtn:SetPoint("TOPRIGHT", -27, -19)
    UI.AccentButton(closeBtn)
    local function footIcon(icon, title, tip, onClick)
        local b = CreateFrame("Button", nil, footer)
        b:SetSize(27, 27)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        Theme.SetIcon(b.icon, icon)
        b.icon:SetAlpha(0.6)
        b:SetScript("OnEnter", function(self) self.icon:SetAlpha(1); UI.Tooltip(self, title, tip and { tip } or nil) end)
        b:SetScript("OnLeave", function(self) self.icon:SetAlpha(0.6); GameTooltip:Hide() end)
        b:SetScript("OnClick", function() ns.Safe(onClick) end)
        return b
    end
    -- right to left: Commands, What's new (the popup that comes once per version),
    -- Suggest a feature (module "features"; hidden when it is off), the Guide.
    local fCommands = footIcon(Theme.PageIcon("help"), L.FOOT_COMMANDS, nil, function() Window.Show("help") end)
    fCommands:SetPoint("RIGHT", closeBtn, "LEFT", -29, 0)
    local fGuide = footIcon(Theme.PageIcon("guide") or "book-open", L.FOOT_GUIDE, nil, function() Window.Show("guide") end)
    fGuide:SetPoint("RIGHT", fCommands, "LEFT", -19, 0)
    frame.footerGuide = fGuide
    local fNews = footIcon(Theme.PageIcon("patchnotes"), L.FOOT_NEWS, L.FOOT_NEWS_TIP, function() if ns.WhatsNew then ns.WhatsNew.Show() end end)
    fNews:SetPoint("RIGHT", fGuide, "LEFT", -19, 0)
    local idea = footIcon(Theme.PageIcon("modules"), L.FEAT_FOOTER, L.FEAT_FOOTER_TIP, function() if ns.Features then ns.Features.ShowDialog() end end)
    idea:SetPoint("RIGHT", fNews, "LEFT", -19, 0)
    local function fitFooter()
        idea:SetShown(ns.Features and ns.Features.On() and true or false)
    end
    footer:HookScript("OnShow", fitFooter)
    ns.On("LG_MODULES", fitFooter)
    fitFooter()
    frame.FitFooter = fitFooter
    frame.footer = footer
    frame.footerIdea = idea

    -------------------------------------------------------------------
    -- content: the page area (its top tab row sits in the strip above)
    -------------------------------------------------------------------
    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", CONTENT_L, -TAB_GAP)
    content:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -CONTENT_R, 16)
    -- pages never draw outside their area when the window gets small
    if content.SetClipsChildren then content:SetClipsChildren(true) end
    frame.content = content
    -- the crest as a faint grey watermark in the middle of the page area
    local mark = frame.back:CreateTexture(nil, "ARTWORK")
    mark:SetTexture(ns.media .. "logo")
    if mark.SetDesaturated then mark:SetDesaturated(true) end
    mark:SetVertexColor(1, 1, 1, 0.07)
    -- (bigger and in the middle of the page area)
    mark:SetSize(280, 280)
    mark:SetPoint("CENTER", content, "CENTER", 0, 10)
    frame.watermark = mark
    ps:SetParent(content)
    ps:SetFrameLevel(content:GetFrameLevel() + 200)

    -------------------------------------------------------------------
    -- frame lines: thin steel lines with a small kink and a light that runs
    -- along them, the edge round the window (Window.LayoutFrame places them)
    -------------------------------------------------------------------
    local over = CreateFrame("Frame", nil, frame)
    over:SetAllPoints()
    over:SetFrameLevel(frame:GetFrameLevel() + 30)
    over:EnableMouse(false)
    frame.over = over
    frame.linePieces = {}
    frame.lights = {}
    local function edge(color)
        local list = {}
        for i = 1, 4 do
            local t = over:CreateTexture(nil, "OVERLAY", nil, 7)
            t:SetTexture(Theme.WHITE)
            t:SetVertexColor(color[1], color[2], color[3], 1)
            list[i] = t
        end
        return list
    end
    frame.rings = {}
    local function ring(list, inset)
        frame.rings[#frame.rings + 1] = { list = list, inset = inset }
        for _, t in ipairs(list) do if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end end
        list[1]:SetPoint("TOPLEFT", inset, -inset); list[1]:SetPoint("TOPRIGHT", -inset, -inset); ns.UI.Hair(list[1])
        list[2]:SetPoint("BOTTOMLEFT", inset, inset); list[2]:SetPoint("BOTTOMRIGHT", -inset, inset); ns.UI.Hair(list[2])
        list[3]:SetPoint("TOPLEFT", inset, -inset); list[3]:SetPoint("BOTTOMLEFT", inset, inset); ns.UI.Hair(list[3], "v")
        list[4]:SetPoint("TOPRIGHT", -inset, -inset); list[4]:SetPoint("BOTTOMRIGHT", -inset, inset); ns.UI.Hair(list[4], "v")
    end
    ring(edge({ 0, 0, 0 }), 0)
    ring(edge(C("#2a2524")), 1)
    -- the edge between sidebar and page area: a dark groove and a fine steel line
    local groove = over:CreateTexture(nil, "ARTWORK")
    groove:SetTexture(Theme.WHITE)
    local gc = C("#050404")
    groove:SetVertexColor(gc[1], gc[2], gc[3], 1)
    groove:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, 0); groove:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 0); groove:SetWidth(2)
    local steelV = over:CreateTexture(nil, "ARTWORK")
    steelV:SetTexture(Theme.WHITE)
    local vc = C("#2c3036")
    steelV:SetVertexColor(vc[1], vc[2], vc[3], 1)
    steelV:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0); steelV:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0); ns.UI.Hair(steelV, "v")
    frame.groove, frame.steelV = groove, steelV
    for _, t in ipairs({ groove, steelV }) do if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end end

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(over:GetFrameLevel() + 1)
    local gt = grip:CreateTexture(nil, "OVERLAY")
    gt:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    gt:SetAllPoints()
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() frame:StopMovingOrSizing(); save(); Window.FitScale() end)
    frame.grip = grip

    frame:HookScript("OnSizeChanged", function() Window.Responsive() end)
    -- the looping animations only run while the window is open
    frame:HookScript("OnHide", function()
        Window.Lights(false)
        Window.ClearMark()
        if frame.cpuTicker then frame.cpuTicker:Cancel(); frame.cpuTicker = nil end
    end)
    frame:SetScript("OnShow", function()
        -- the UI addon colours (UI addon theme) are looked at again whenever the window opens
        if Theme.EUI and Theme.EUIAvailable() then ns.Safe(Theme.EUI.Refresh) end
        for _, s in ipairs(frame.headerSliders) do s:Refresh() end
        Window.UpdateStatus(true)
        Window.UpdateGuild()
        Window.LayoutFrame()   -- (kinks on whole screen pixels where the window now sits)
        Window.Lights(true)
        Window.UpdateMoveButton()
        -- CPU at the bottom of the sidebar: now and every 5 s while open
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
    if ns.Classic then ns.Classic.DressWindow(frame) end
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------
-- Layout: fixed entries at the top (icon + label: Unlock mode, then the pages
-- of section "top"), below the search the groups: heading in the accent
-- colour, pages indented with their icon. Open page: accent bar on the left and
-- a soft accent fade. Compact sidebar: icons only.
-- (rows a little taller, like the UI addon's menu; they shrink to fit a short window)
local NAV_ITEM_MAX, NAV_ITEM_MIN, NAV_HEAD_H, NAV_GAP = 25, 21, 24, 10
local NAV_ICON_X, NAV_TEXT_X = 34, 54
local TOP_ITEM_MAX, TOP_ITEM_MIN = 35, 28

-- the open entry: a fade from the accent into the sidebar, a 3 px accent edge on
-- the left, faint accent lines above and below and a light that slowly pulses
local function selectable(b)
    b.sel = b:CreateTexture(nil, "BACKGROUND")
    b.sel:SetTexture(Theme.WHITE)
    b.sel:SetAllPoints()
    b.bar = UI.Fill(b, "accent", "ARTWORK")
    b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(3)
    b.lineT = UI.Fill(b, "accent", "ARTWORK")
    b.lineT:SetPoint("TOPLEFT"); b.lineT:SetPoint("TOPRIGHT"); ns.UI.Hair(b.lineT)
    b.lineB = UI.Fill(b, "accent", "ARTWORK")
    b.lineB:SetPoint("BOTTOMLEFT"); b.lineB:SetPoint("BOTTOMRIGHT"); ns.UI.Hair(b.lineB)
    -- the pulse: a small frame of its own (an alpha animation on a gradient texture would flash)
    b.pulse = CreateFrame("Frame", nil, b)
    b.pulse:SetPoint("TOPLEFT", 3, 0); b.pulse:SetPoint("BOTTOMLEFT", 3, 0); b.pulse:SetWidth(64)
    b.pulse:SetFrameLevel(b:GetFrameLevel())
    b.pulseTex = b.pulse:CreateTexture(nil, "BORDER")
    b.pulseTex:SetTexture(Theme.WHITE)
    b.pulseTex:SetBlendMode("ADD")
    b.pulseTex:SetAllPoints()
    b.pulse:SetAlpha(0)
    b.pulseAnim = b.pulse:CreateAnimationGroup()
    local up = b.pulseAnim:CreateAnimation("Alpha")
    up:SetFromAlpha(0); up:SetToAlpha(1); up:SetDuration(1.6)
    if up.SetSmoothing then up:SetSmoothing("IN_OUT") end
    ns.Loop(b.pulseAnim, "BOUNCE", "Window.lua: nav pulse")
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetTexture(Theme.WHITE)
    b.hl:SetVertexColor(1, 1, 1, 0.043)
    b.hl:SetAllPoints()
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
        if frame.compact and self.tipTitle then UI.Tooltip(self, self.tipTitle, self.tipLines) end
        if not frame.compact and self.tipLines then UI.Tooltip(self, self.tipTitle, self.tipLines) end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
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

local navDragStart, navDragStop   -- (below, with the drag and drop)
local function navItem(i)
    local b = frame.navItems[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.nav)
    b:SetHeight(NAV_ITEM_MAX)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self) navDragStart(self) end)
    b:SetScript("OnDragStop", function(self) navDragStop(self) end)
    selectable(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(13, 13)
    b.text = UI.Text(b, 12, "text", nil, nil, true)
    b.text:SetPoint("LEFT", NAV_TEXT_X, 0)
    b.text:SetPoint("RIGHT", -34, 0)
    -- power button (the UI addon's menu): module on = bright, off = the row dims
    b.power = CreateFrame("Button", nil, b)
    b.power:SetSize(18, 18)
    b.power:SetPoint("RIGHT", -9, 0)
    b.power.icon = UI.Icon(b.power, "power", 13)
    b.power.icon:SetPoint("CENTER")
    b.power.icon:SetVertexColor(1, 1, 1)
    b.power:SetScript("OnEnter", function(self)
        self.icon:SetAlpha(1)
        local on = Window.ModuleOn(b.page)
        UI.Tooltip(self, b.page and b.page.title or "", { on and L.NAV_POWER_OFF or L.NAV_POWER_ON })
    end)
    b.power:SetScript("OnLeave", function(self) self.icon:SetAlpha(self.rest or 0.95); GameTooltip:Hide() end)
    b.power:SetScript("OnClick", function() Window.ToggleModule(b.page) end)
    b.power:Hide()
    b:SetScript("OnEnter", function(self)
        if self.page and not Window.ModuleOn(self.page) then
            UI.Tooltip(self, self.page.title, { L.NAV_MODULE_OFF })
        elseif frame.compact and self.tipTitle then
            UI.Tooltip(self, self.tipTitle)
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
    b:SetHeight(TOP_ITEM_MAX)
    selectable(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(22, 22)
    b.text = UI.Text(b, 12, "text", nil, nil, true)
    b.text:SetPoint("LEFT", 69, 0)
    b.text:SetPoint("RIGHT", -20, 0)
    items[i] = b
    return b
end

-- the sidebar's own order (drag and drop, inside a group): settings().nav =
-- { order = { page keys } } – pages not in it keep their place after
local function navSettings()
    local st = settings()
    st.nav = st.nav or {}
    st.nav.order = st.nav.order or {}
    return st.nav
end
-- the pages of the list in their order (own order first, the rest as built)
local function orderedPages()
    local rank, nav = {}, ns.db and settings().nav
    for i, key in ipairs(nav and nav.order or {}) do rank[key] = i end
    local list = {}
    for i, p in ipairs(pageList) do list[#list + 1] = { p = p, r = rank[p.key] or (1000 + i) } end
    table.sort(list, function(a, b) return a.r < b.r end)
    for i, e in ipairs(list) do list[i] = e.p end
    return list
end
function Window.ResetNavOrder()
    if not ns.db then return end
    settings().nav = nil
    Window.BuildNav()
end

-- drag and drop: an entry follows the cursor, a line shows where it lands
local function navCursorY()
    local _, cy = GetCursorPosition()
    local scale = frame.nav:GetEffectiveScale() or 1
    return (frame.nav:GetTop() or 0) - cy / scale
end
-- (only inside the dragged entry's group)
local function navDropTarget(from)
    local y = navCursorY()
    local best, after
    for _, o in ipairs(frame.navItems) do
        if o:IsShown() and o.navY and o.navSection == from.navSection then
            if not best or y >= o.navY then best = o; after = y > o.navY + o.navH / 2 end
        end
    end
    return best, after
end
local function navDragUpdate()
    local b = frame.navDragging
    if not b then return end
    local ghost = frame.navGhost
    local x, cy = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale() or 1
    ghost:ClearAllPoints()
    ghost:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / scale + 8, cy / scale)
    local t, after = navDropTarget(b)
    local line = frame.navDropLine
    if t and t ~= b then
        line:ClearAllPoints()
        local yy = t.navY + (after and t.navH or 0)
        line:SetPoint("TOPLEFT", frame.nav, "TOPLEFT", 14, -yy + 1)
        line:SetPoint("TOPRIGHT", frame.nav, "TOPRIGHT", -14, -yy + 1)
        line:Show()
    else
        line:Hide()
    end
end
function navDragStart(b)
    if not (b.page and b.navSection and b.navSection ~= "_inactive") then return end
    frame.navDragging = b
    if not frame.navGhost then
        local g = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        g:SetFrameStrata("TOOLTIP")
        g:SetSize(190, 28)
        UI.Round(g, 3)
        g.icon = g:CreateTexture(nil, "ARTWORK")
        g.icon:SetSize(13, 13)
        g.icon:SetPoint("LEFT", 10, 0)
        g.text = UI.Text(g, 12, "text", "LEFT", nil, true)
        g.text:SetPoint("LEFT", 32, 0)
        g.text:SetPoint("RIGHT", -8, 0)
        g:EnableMouse(false)
        frame.navGhost = g
        local line = UI.Fill(frame.nav, "accent", "OVERLAY")
        line:SetHeight(2)
        line:Hide()
        frame.navDropLine = line
    end
    local g = frame.navGhost
    UI.painting = true
    local f, e = C("#1c1b1b"), { Theme.Color("accent") }
    g:SetBackdropColor(f[1], f[2], f[3], 0.95)
    g:SetBackdropBorderColor(e[1], e[2], e[3], 1)
    UI.painting = false
    Theme.SetIcon(g.icon, b.page.icon)
    g.text:SetText(b.page.title)
    g:Show()
    b:SetAlpha(0.35)
    frame.nav:SetScript("OnUpdate", navDragUpdate)
    navDragUpdate()
end
function navDragStop(b)
    if frame.navDragging ~= b then return end
    frame.navDragging = nil
    frame.navDragEnd = GetTime()
    frame.nav:SetScript("OnUpdate", nil)
    if frame.navGhost then frame.navGhost:Hide() end
    if frame.navDropLine then frame.navDropLine:Hide() end
    b:SetAlpha(1)
    local t, after = navDropTarget(b)
    if not t or t == b or not t.page then return end
    Window.MoveNav(b.page.key, t.page.key, after)
end
-- puts a page before (or after) another one of its group
function Window.MoveNav(key, targetKey, after)
    local target, own
    for _, p in ipairs(pageList) do
        if p.key == targetKey then target = p end
        if p.key == key then own = p end
    end
    if not target or not own or key == targetKey or target.section ~= own.section then return end
    local nav = navSettings()
    local list = {}
    for _, p in ipairs(orderedPages()) do if p.key ~= key then list[#list + 1] = p.key end end
    local at = #list + 1
    for i, k in ipairs(list) do if k == targetKey then at = after and i + 1 or i end end
    table.insert(list, at, key)
    nav.order = list
    Window.BuildNav()
end

function Window.BuildNav()
    if not frame then return end
    for _, b in ipairs(frame.navItems) do b:Hide() end
    for _, h in ipairs(frame.navHeads) do h:Hide() end
    for _, l in ipairs(frame.navLines) do l:Hide() end
    local compact = frame.compact
    local grow = UI.FontGrow()

    -- fixed entries: Unlock mode, the pages of section "top", the Guide; a
    -- short window gives them less height (down to 28)
    local topH = math.floor(TOP_ITEM_MAX * grow + 0.5)
    local winH = frame:GetHeight() or 760
    if winH < 700 then topH = math.max(math.floor(TOP_ITEM_MIN * grow + 0.5), topH - math.ceil((700 - winH) / 25)) end
    local ty, k = 0, 0
    local function top(b)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -ty)
        b:SetPoint("TOPRIGHT", 0, -ty)
        b:SetHeight(topH)
        b.icon:ClearAllPoints()
        if compact then b.icon:SetPoint("CENTER", 0, 0) else b.icon:SetPoint("LEFT", 29, 0) end
        b.text:SetShown(not compact)
        b:Show()
        ty = ty + topH
    end
    k = k + 1
    local unlock = topItem(k)
    unlock.page, unlock.action = nil, "unlock"
    unlock.text:SetText(UI.TitleCase(L.NAV_UNLOCK))
    unlock.tipTitle, unlock.tipLines = L.NAV_UNLOCK, { L.NAV_UNLOCK_TIP }
    Theme.SetIcon(unlock.icon, "lock")
    unlock:SetScript("OnClick", function() Window.ToggleMovers() end)
    setBadge(unlock, nil)
    top(unlock)
    frame.unlockItem = unlock
    for _, page in ipairs(pageList) do
        if page.section == "top" and page.key ~= "guide" and Window.PageVisible(page) then
            k = k + 1
            local b = topItem(k)
            b.page, b.action = page, nil
            b.text:SetText(page.title)
            b.tipTitle, b.tipLines = page.title, nil
            Theme.SetIcon(b.icon, page.icon)
            b:SetScript("OnClick", function() Window.Show(page.key) end)
            setBadge(b, page)
            top(b)
        end
    end
    for j = k + 1, #frame.topNav.items do frame.topNav.items[j]:Hide() end
    frame.topNav:SetHeight(math.max(1, ty))

    -- groups; density: full size when it fits, tighter rows (down to 21) when the window is short
    local avail = frame.navScroll:GetHeight() or 0
    frame.navBuiltH = avail
    -- switched-off modules: in a group of their own at the end ("Inactive")
    local sections = {}
    for _, sec in ipairs(Window.SECTIONS) do sections[#sections + 1] = sec end
    sections[#sections + 1] = { key = "_inactive", title = "SECTION_INACTIVE" }
    local function inSection(page, key)
        if not Window.InNav(page) then return false end
        if key == "_inactive" then return not Window.ModuleOn(page) end
        return page.section == key and Window.ModuleOn(page)
    end
    local count, groups = 0, 0
    for _, section in ipairs(sections) do
        local n = 0
        for _, page in ipairs(pageList) do if inSection(page, section.key) then n = n + 1 end end
        if n > 0 then count = count + n; groups = groups + 1 end
    end
    -- bigger text (Appearance › Text size): taller rows and headings
    local itemMax, itemMin = math.floor(NAV_ITEM_MAX * grow + 0.5), math.floor(NAV_ITEM_MIN * grow + 0.5)
    local headH = compact and 0 or math.floor(NAV_HEAD_H * grow + 0.5)
    local gap = compact and 8 or NAV_GAP
    -- (2 above, 6 below the list: else a few pixels over the space made it scroll)
    local fixed = 2 + 6 + groups * headH + math.max(0, groups - 1) * gap
    local itemH = itemMax
    if avail > 50 and count > 0 then
        local fit = math.floor((avail - fixed) / count)
        itemH = math.max(itemMin, math.min(itemMax, fit))
    end
    local y, n, heads = 2, 0, 0
    local pagesInOrder = orderedPages()
    for _, section in ipairs(sections) do
        local any = false
        for _, page in ipairs(pageList) do if inSection(page, section.key) then any = true end end
        if any then
            if heads > 0 then
                y = y + gap
                -- compact sidebar: a thin line between the groups instead of headings
                if compact then
                    local line = frame.navLines[heads]
                    if not line then
                        line = UI.Fill(frame.nav, "borderDim", "ARTWORK")
                        ns.UI.Hair(line)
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
                head = UI.Text(frame.nav, 14, "accent", nil, nil, true)
                frame.navHeads[heads] = head
            end
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", frame.nav, "TOPLEFT", 19, -y)
            head:SetText(titleCase(L[section.title]))
            head:SetShown(not compact)
            y = y + headH
            for _, page in ipairs(pagesInOrder) do
                if inSection(page, section.key) then
                    n = n + 1
                    local b = navItem(n)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 0, -y)
                    b:SetPoint("TOPRIGHT", 0, -y)
                    b.text:SetText(page.title)
                    b.text:SetShown(not compact)
                    b.tipTitle, b.tipLines = page.title, nil
                    setBadge(b, page)
                    b.icon:ClearAllPoints()
                    if compact then b.icon:SetPoint("CENTER", 0, 0) else b.icon:SetPoint("LEFT", NAV_ICON_X, 0) end
                    Theme.SetIcon(b.icon, page.icon)
                    b.page = page
                    b:SetScript("OnClick", function()
                        -- (the release after a drag is no click)
                        if frame.navDragEnd and GetTime() - frame.navDragEnd < 0.2 then return end
                        if Window.ModuleOn(page) then Window.Show(page.key) end
                    end)
                    -- modules that can be switched off: power button on the right
                    b.power:SetShown(page.module ~= nil and not ns.Database.ModuleRequired(page.module) and not compact)
                    b.badge:ClearAllPoints()
                    if page.module and not compact then
                        b.badge:SetPoint("RIGHT", b.power, "LEFT", -6, 0)
                    else
                        b.badge:SetPoint("RIGHT", -12, 0)
                    end
                    b:SetHeight(itemH)
                    b.navY, b.navH, b.navSection = y, itemH, section.key
                    b:Show()
                    y = y + itemH
                end
            end
        end
    end
    y = y + 6
    -- a few pixels over (rounding): no scrolling for that
    if y > avail and y - avail <= 8 and avail > 50 then y = avail end
    frame.nav:SetHeight(math.max(1, y))
    if y <= avail then frame.navScroll:SetVerticalScroll(0) end
    -- the game may settle the list's height only a frame later: measured again
    -- then, a new fit when it changed (else it scrolled for a few rows)
    if not frame.navRecheck then
        frame.navRecheck = true
        ns.After(0, function()
            frame.navRecheck = nil
            local h = frame.navScroll:GetHeight() or 0
            if h > 50 and math.abs(h - (frame.navBuiltH or 0)) > 1 then Window.BuildNav() end
        end)
    end
    if frame.navBar then frame.navBar.Update() end
    Window.UpdateNav()
end

-- colours of an entry: open (white text, full icon, accent look), normal, or a
-- switched-off module (dim; the power button stays clickable)
local function paintItem(b, on)
    b.on = on
    local modOn = Window.ModuleOn(b.page)
    local r, g, bl = Theme.Color("accent")
    if on then
        local d = C("#1c1b1b")
        local function mixA(t) return d[1] + (r - d[1]) * t, d[2] + (g - d[2]) * t, d[3] + (bl - d[3]) * t end
        local r1, g1, b1 = mixA(0.3)
        local r2, g2, b2 = mixA(0.12)
        if b.sel.SetGradient and CreateColor then
            b.sel:SetGradient("HORIZONTAL", CreateColor(r1, g1, b1, 1), CreateColor(r2, g2, b2, 1))
        else
            b.sel:SetVertexColor(r2, g2, b2, 1)
        end
        if b.pulseTex.SetGradient and CreateColor then
            b.pulseTex:SetGradient("HORIZONTAL", CreateColor(r, g, bl, 0.35), CreateColor(r, g, bl, 0))
        else
            b.pulseTex:SetVertexColor(r, g, bl, 0.15)
        end
        b.lineT:SetAlpha(0.3); b.lineB:SetAlpha(0.3)
    end
    b.sel:SetShown(on)
    b.bar:SetShown(on)
    b.lineT:SetShown(on); b.lineB:SetShown(on)
    b.pulse:SetShown(on)
    if on then
        if not b.pulseAnim:IsPlaying() and frame:IsShown() then b.pulseAnim:Play() end
    else
        b.pulseAnim:Stop()
    end
    local isTop = b.action ~= nil or (b.page and b.page.section == "top")
    b.text:SetTextColor(1, 1, 1)
    b.text:SetAlpha(on and 1 or (modOn and (isTop and 0.9 or 0.88) or 0.35))
    b.icon:SetVertexColor(1, 1, 1)
    b.icon:SetAlpha(on and 1 or (not modOn and 0.2 or (isTop and 0.72 or 0.55)))
    if b.power then
        b.power.rest = modOn and 0.95 or 0.3
        b.power.icon:SetAlpha(b.power:IsMouseOver() and 1 or b.power.rest)
    end
end

function Window.UpdateNav()
    if not frame then return end
    for _, b in ipairs(frame.navItems) do
        if b.page then paintItem(b, b.page == current or (current ~= nil and current.group == b.page.key)) end
    end
    for _, b in ipairs(frame.topNav.items) do
        if b.action then
            paintItem(b, false)
            if b.action == "unlock" and Window.MoversActive() then
                b.icon:SetVertexColor(Theme.Color("accent")); b.icon:SetAlpha(1)
            end
        elseif b.page then
            paintItem(b, b.page == current or (current ~= nil and current.group == b.page.key))
        end
    end
    if current then
        local head = current.group and pages[current.group]
        frame.title:SetText(head and head.title or current.title)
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
    -- its own fill and edge (the window has no fill of its own since design 2.0)
    local fill = m:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.067, 0.059, 0.059, 1)
    local edge = CreateFrame("Frame", nil, m, "BackdropTemplate")
    edge:SetAllPoints()
    edge:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = 1 })
    edge:SetBackdropBorderColor(Theme.Color("borderDim"))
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
    if frame.SetResizeBounds then frame:SetResizeBounds(1040, 680, 1900, 1300) end
    frame:SetSize(math.max(1040, rs.w or win.w or 1160), math.max(680, rs.h or win.h or 760))
    frame:ClearAllPoints()
    frame:SetPoint(rs.point or "CENTER", rs.rel or UIParent, rs.relPoint or rs.point or "CENTER", (rs.x or 0) + mx, (rs.y or 0) + my)
    local point, _, relPoint, x, y = frame:GetPoint(1)
    win.point, win.x, win.y = point, x, y
    for _, child in ipairs(frame.hiddenParts or {}) do child:Show() end
    frame.hiddenParts, frame.restore = nil, nil
    Window.Responsive()
    if close then frame:Hide() end
end

-- Responsive layout: narrow windows get an icon sidebar; the header drops the
-- scale control and the guild name when the title needs the room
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
        frame.status:SetShown(not compact)
        Window.SetUpdate(pendingUpdate)
        frame.crest:SetSize(compact and 40 or 46, compact and 40 or 46)
        frame.crest:ClearAllPoints()
        if compact then frame.crest:SetPoint("CENTER", 0, 0) else frame.crest:SetPoint("LEFT", 18, 0) end
        frame.placeSearch(compact)
        Window.BuildNav()
    end
    if (frame.navBuiltWinH or 0) ~= math.floor(frame:GetHeight() or 0) then
        frame.navBuiltWinH = math.floor(frame:GetHeight() or 0)
        -- a short window: the gaps round the fixed entries and the search shrink
        -- step by step (full mockup sizes from 835 high, tightest at 480)
        local t = math.max(0, math.min(1, (835 - frame.navBuiltWinH) / 355))
        local topY, gapS, bottom = TOP_NAV_Y - 6 * t, SEARCH_GAP - 6 * t, NAV_BOTTOM - 4 * t
        frame.topNav:ClearAllPoints()
        frame.topNav:SetPoint("TOPLEFT", frame.side, "TOPLEFT", 0, -topY)
        frame.topNav:SetPoint("TOPRIGHT", frame.side, "TOPRIGHT", 0, -topY)
        frame.searchStrip:ClearAllPoints()
        frame.searchStrip:SetPoint("TOPLEFT", frame.topNav, "BOTTOMLEFT", 0, -gapS)
        frame.searchStrip:SetPoint("TOPRIGHT", frame.topNav, "BOTTOMRIGHT", 0, -gapS)
        frame.navScroll:SetPoint("BOTTOMRIGHT", frame.side, "BOTTOMRIGHT", -6, bottom)
        Window.BuildNav()
    end
    local headerW = w - (compact and COMPACT_SIDEBAR or SIDEBAR_W)
    Window.LayoutStatus()
    Window.CropMap(headerW)
    Window.UpdateStatus()
    Window.LayoutFrame()
    local function lw(fs) return ((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 60) end
    -- right of the title: the two window buttons, then (if it fits) the scale control
    local titleW = lw(frame.title)
    local buttonsW = 18 + 32 + 11 + 32
    local scaleW = 12 + HEADER_SLIDER_W + 12 + lw(frame.scaleLabel)
    local showScale = headerW - CONTENT_L - titleW - 24 - buttonsW >= scaleW
    frame.scaleSlider:SetShown(showScale)
    frame.scaleLabel:SetShown(showScale)
    -- the guild line sits under the buttons, right of the title
    local gw = frame.guildText:GetText() and lw(frame.guildText) or 0
    frame.guildText:SetShown(gw > 0 and headerW - CONTENT_L - titleW - 24 - 17 >= gw)
    frame.headerW = headerW
    Window.LayoutPageSearch()
end

-- the steel lines of the frame: kinks at fixed distances from the sidebar's
-- right end and from the window's right edge, so they keep their place at any size
local STEEL_DARK, STEEL_MID, STEEL_SOFT = C("#3a4048"), C("#566676"), C("#4a5562")
local LIGHT = C("#9fb6cf")
local function lineTex(layer, sub)
    local over = frame.over
    local t = over:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(Theme.WHITE)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    return t
end
-- one screen pixel in the window's units (lines are exactly one pixel high
-- and sit on whole pixels, so they stay sharp at every window scale)
local function onePixel()
    local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
    local s = frame:GetEffectiveScale() or 1
    if not ph or ph <= 0 or s <= 0 then return 1 end
    return 768 / ph / s
end
local function snap(v, px) return math.floor(v / px + 0.5) * px end
-- a window x / y (from its top left) put on a whole screen pixel: counted from
-- the screen, so pieces line up even when the window sits at a half pixel
local function onX(v, px) local L = frame:GetLeft() or 0; return math.floor((L + v) / px + 0.5) * px - L end
local function onY(v, px) local T = frame:GetTop() or 0; return T - math.floor((T - v) / px + 0.5) * px end
-- a straight piece from x1 to x2 at y (from the top), coloured c1 -> c2 (alpha a1 -> a2), with its shadow
local function piece(i, x1, x2, y, c1, a1, c2, a2)
    local p = frame.linePieces[i]
    if not p then
        p = { shadow = lineTex("ARTWORK", 1), line = lineTex("ARTWORK", 3) }
        p.shadow:SetVertexColor(0, 0, 0, 1)
        frame.linePieces[i] = p
    end
    local wdt = math.max(0, x2 - x1)
    p.shadow:SetShown(wdt > 0); p.line:SetShown(wdt > 0)
    if wdt <= 0 then return end
    local px = onePixel()
    local yy, xa, xb = onY(y, px), onX(x1, px), onX(x2, px)
    p.shadow:ClearAllPoints(); p.shadow:SetPoint("TOPLEFT", frame, "TOPLEFT", xa, -(yy + px)); p.shadow:SetSize(math.max(px, xb - xa), px)
    p.line:ClearAllPoints(); p.line:SetPoint("TOPLEFT", frame, "TOPLEFT", xa, -yy); p.line:SetSize(math.max(px, xb - xa), px)
    if p.line.SetGradient and CreateColor then
        p.line:SetGradient("HORIZONTAL", CreateColor(c1[1], c1[2], c1[3], a1), CreateColor(c2[1], c2[2], c2[3], a2))
    else
        p.line:SetVertexColor(c1[1], c1[2], c1[3], (a1 + a2) / 2)
    end
end
-- the kink: rises from (x, yLow) to (x + 10, yLow - 6) as a clean 1-pixel
-- line, exactly one lit screen pixel per column (on the screen grid, so it
-- stays sharp wherever the window sits). kinkRuns gives the steps as runs
-- { x1, x2, y } in whole pixels; the drawing and the lights both use them
local function kinkRuns(x, yLow)
    local px = onePixel()
    local x0, y0 = onX(x, px), onY(yLow, px)
    local n = math.max(1, math.floor((onX(x + 10, px) - x0) / px + 0.5))
    local rise = math.max(1, math.floor((y0 - onY(yLow - 6, px)) / px + 0.5))
    local runs, last = {}, nil
    for col = 0, n - 1 do
        local lift = math.min(rise, math.floor(rise * (col + 0.5) / n + 0.5))
        if last and last.lift == lift then
            last.x2 = x0 + (col + 1) * px
        else
            last = { x1 = x0 + col * px, x2 = x0 + (col + 1) * px, y = y0 - lift * px, lift = lift }
            runs[#runs + 1] = last
        end
    end
    return runs
end
local function kink(i, x, yLow, c, a)
    local k = frame.linePieces["k" .. i]
    if not k then
        k = { lines = {}, shadows = {} }
        frame.linePieces["k" .. i] = k
    end
    local px = onePixel()
    local runs = x >= 0 and kinkRuns(x, yLow) or {}
    for j, r in ipairs(runs) do
        local l, sh = k.lines[j], k.shadows[j]
        if not l then
            l, sh = lineTex("ARTWORK", 3), lineTex("ARTWORK", 1)
            k.lines[j], k.shadows[j] = l, sh
        end
        l:SetVertexColor(c[1], c[2], c[3], a)
        sh:SetVertexColor(0, 0, 0, a)
        l:ClearAllPoints(); l:SetPoint("TOPLEFT", frame, "TOPLEFT", r.x1, -r.y); l:SetSize(r.x2 - r.x1, px)
        -- the shadow right under the run (the next run sits higher, so they never overlap)
        sh:ClearAllPoints(); sh:SetPoint("TOPLEFT", frame, "TOPLEFT", r.x1, -(r.y + px)); sh:SetSize(r.x2 - r.x1, px)
        l:Show(); sh:Show()
    end
    for j = #runs + 1, #k.lines do k.lines[j]:Hide(); k.shadows[j]:Hide() end
    for _, t in ipairs(k.dots or {}) do t:Hide() end
    for _, t in ipairs(k.shades or {}) do t:Hide() end
end
-- the parts a light runs along, on the same screen pixels as the drawn lines:
-- the line before the kink, the kink steps, the line after
local function withKink(x1, kx, yLow, x2, yHigh)
    local px = onePixel()
    local parts = { { x1 = onX(x1, px), x2 = onX(kx, px), y = onY(yLow, px) } }
    for _, r in ipairs(kinkRuns(kx, yLow)) do parts[#parts + 1] = r end
    parts[#parts + 1] = { x1 = onX(kx + 10, px), x2 = onX(x2, px), y = onY(yHigh, px) }
    return parts
end
local function straight(x1, x2, y)
    local px = onePixel()
    return { { x1 = onX(x1, px), x2 = onX(x2, px), y = onY(y, px) } }
end

-- a light that runs along a line: one spark per straight part (each clipped
-- to its part), all moving the same way at the same time, so they read as one
local function lights(key, parts, len, dash, alpha, dur, period, back, fade)
    local set = frame.lights[key]
    if not set then
        set = { parts = {} }
        frame.lights[key] = set
    end
    for i, part in ipairs(parts) do
        local s = set.parts[i]
        if not s then
            s = {}
            s.clip = CreateFrame("Frame", nil, frame.over)
            if s.clip.SetClipsChildren then s.clip:SetClipsChildren(true) end
            s.spark = CreateFrame("Frame", nil, s.clip)
            s.half1 = s.spark:CreateTexture(nil, "OVERLAY")
            s.half2 = s.spark:CreateTexture(nil, "OVERLAY")
            for j, t in ipairs({ s.half1, s.half2 }) do
                t:SetTexture(Theme.WHITE)
                if t.SetGradient and CreateColor then
                    local a1, a2 = j == 1 and 0 or alpha, j == 1 and alpha or 0
                    t:SetGradient("HORIZONTAL", CreateColor(LIGHT[1], LIGHT[2], LIGHT[3], a1), CreateColor(LIGHT[1], LIGHT[2], LIGHT[3], a2))
                else
                    t:SetVertexColor(LIGHT[1], LIGHT[2], LIGHT[3], alpha / 2)
                end
            end
            s.anim = s.spark:CreateAnimationGroup()
            s.move = s.anim:CreateAnimation("Translation")
            if fade then
                s.fin = s.anim:CreateAnimation("Alpha")
                s.fin:SetFromAlpha(0); s.fin:SetToAlpha(1)
                s.fout = s.anim:CreateAnimation("Alpha")
                s.fout:SetFromAlpha(1); s.fout:SetToAlpha(0)
            end
            ns.Loop(s.anim, "REPEAT", "Window.lua: frame light")
            set.parts[i] = s
        end
        -- exactly the one screen-pixel row of the drawn line (part.y is on the grid)
        local px = onePixel()
        s.clip:ClearAllPoints()
        s.clip:SetPoint("TOPLEFT", frame, "TOPLEFT", part.x1, -part.y)
        s.clip:SetSize(math.max(px, part.x2 - part.x1), px)
        s.spark:SetSize(dash, px)
        s.half1:ClearAllPoints(); s.half1:SetPoint("LEFT"); s.half1:SetSize(dash / 2, px)
        s.half2:ClearAllPoints(); s.half2:SetPoint("RIGHT"); s.half2:SetSize(dash / 2, px)
        s.spark:ClearAllPoints()
        -- the line starts at x = parts[1].x1; each spark starts left of it (right of its end when it runs back)
        local startX = back and (parts[#parts].x2 - part.x1) or (parts[1].x1 - part.x1 - dash)
        s.spark:SetPoint("TOPLEFT", s.clip, "TOPLEFT", startX, 0)
        s.move:SetOffset(back and -(len + dash) or (len + dash), 0)
        s.move:SetDuration(dur)
        local delay = math.max(0, period - dur)
        s.move:SetStartDelay(delay)
        -- fades in over the first tenth of its way, out over the last
        if s.fin then
            s.fin:SetDuration(dur * 0.1); s.fin:SetStartDelay(delay)
            s.fout:SetDuration(dur * 0.1); s.fout:SetStartDelay(delay + dur * 0.9)
        end
        s.clip:Show()
    end
    for i = #parts + 1, #set.parts do set.parts[i].clip:Hide() end
    set.count = #parts
end

function Window.LayoutFrame()
    if not frame or not frame.over then return end
    -- the edge rings and the sidebar line exactly one screen pixel (1 unit came out soft)
    do
        local px = onePixel()
        for _, r in ipairs(frame.rings or {}) do
            local l, o = r.list, r.inset * px
            l[1]:ClearAllPoints(); l[1]:SetPoint("TOPLEFT", o, -o); l[1]:SetPoint("TOPRIGHT", -o, -o); l[1]:SetHeight(px)
            l[2]:ClearAllPoints(); l[2]:SetPoint("BOTTOMLEFT", o, o); l[2]:SetPoint("BOTTOMRIGHT", -o, o); l[2]:SetHeight(px)
            l[3]:ClearAllPoints(); l[3]:SetPoint("TOPLEFT", o, -o); l[3]:SetPoint("BOTTOMLEFT", o, o); l[3]:SetWidth(px)
            l[4]:ClearAllPoints(); l[4]:SetPoint("TOPRIGHT", -o, -o); l[4]:SetPoint("BOTTOMRIGHT", -o, o); l[4]:SetWidth(px)
        end
        if frame.steelV then frame.steelV:SetWidth(px); frame.groove:SetWidth(2 * px) end
    end
    local W, H = frame:GetWidth() or 1160, frame:GetHeight() or 760
    local sw = frame.side:GetWidth() or SIDEBAR_W
    local kx = sw - 69        -- sidebar kink: 69 from the sidebar's right end
    local hk = W - 112        -- header kink: 112 from the window's right edge
    local sideKink = kx > 40
    -- sidebar, top: 75 below the top, rising to 69 before the page area
    if sideKink then
        piece(1, 0, kx, 75, STEEL_DARK, 0.4, STEEL_MID, 1)
        kink(1, kx, 75, STEEL_MID, 1)
        piece(2, kx + 10, sw, 69, STEEL_MID, 1, STEEL_SOFT, 1)
    else
        piece(1, 0, 0, 75, STEEL_DARK, 0, STEEL_DARK, 0)
        kink(1, -100, 75, STEEL_MID, 0)
        piece(2, 0, sw, 69, STEEL_DARK, 0.4, STEEL_SOFT, 1)
    end
    -- header, bottom: 109 below the top, rising to 102 at the right
    local L = W - sw
    local p30, p86 = sw + L * 0.3, math.min(hk, sw + L * 0.86)
    piece(3, sw, p30, 109, STEEL_SOFT, 1, STEEL_DARK, 0.5)
    piece(4, p30, p86, 109, STEEL_DARK, 0.5, STEEL_MID, 1)
    piece(5, p86, hk, 109, STEEL_MID, 1, STEEL_MID, 1)
    kink(2, hk, 109, STEEL_MID, 1)
    piece(6, hk + 10, W, 102, STEEL_MID, 1, STEEL_DARK, 0.5)
    -- footer, top: 78 above the bottom
    local fy = H - 78
    local p15 = sw + L * 0.15
    piece(7, sw, p15, fy, STEEL_MID, 1, STEEL_DARK, 0.6)
    piece(8, p15, W, fy, STEEL_DARK, 0.6, STEEL_DARK, 0.6)
    -- sidebar, bottom: 72 above the bottom, rising to the footer line before the page area
    if sideKink then
        local p60 = math.min(kx, sw * 0.6)
        piece(9, 0, p60, H - 72, STEEL_MID, 1, STEEL_DARK, 1)
        piece(10, p60, kx, H - 72, STEEL_DARK, 1, STEEL_DARK, 0.85)
        kink(3, kx, H - 72, STEEL_DARK, 0.85)
        piece(11, kx + 10, sw, fy, STEEL_DARK, 0.85, STEEL_DARK, 0.6)
    else
        piece(9, 0, sw, fy, STEEL_MID, 1, STEEL_DARK, 0.6)
        piece(10, 0, 0, fy, STEEL_DARK, 0, STEEL_DARK, 0)
        kink(3, -100, fy, STEEL_DARK, 0)
        piece(11, 0, 0, fy, STEEL_DARK, 0, STEEL_DARK, 0)
    end
    -- the lights: sidebar top (6 s, to the right), header (10 s, fades in and out), sidebar bottom (7 s, to the left)
    if sideKink then
        lights("sideTop", withKink(0, kx, 75, sw, 69), sw, 40, 0.5, sw / 60, 6)
        lights("sideBottom", withKink(0, kx, H - 72, sw, fy), sw, 40, 0.4, sw / 51, 7, true)
    else
        lights("sideTop", straight(0, sw, 69), sw, 40, 0.5, sw / 60, 6)
        lights("sideBottom", straight(0, sw, fy), sw, 40, 0.4, sw / 51, 7, true)
    end
    lights("header", withKink(sw, hk, 109, W, 102), L, 72, 0.55, (L + 72) / 127, 10, false, true)
    -- the background lights: a cool one top right, a warm one in the middle
    frame.glowCool:ClearAllPoints()
    frame.glowCool:SetPoint("CENTER", frame, "TOPLEFT", W * 0.88, -H * 0.05)
    frame.glowCool:SetSize(W * 0.7, H * 0.4)
    frame.glowWarm:ClearAllPoints()
    frame.glowWarm:SetPoint("CENTER", frame, "TOPLEFT", W * 0.62, -H * 0.55)
    frame.glowWarm:SetSize(W * 1.1, H * 0.9)
    -- a new size: the lights start again with their new paths
    if frame:IsShown() then Window.Lights(true) end
end

-- the running lights play only while the window is open
function Window.Lights(on)
    if not frame or not frame.lights then return end
    if Theme.classicOn then on = false end   -- (Classic: no steel lines)
    for _, set in pairs(frame.lights) do
        for i, s in ipairs(set.parts) do
            s.anim:Stop()
            if on and i <= (set.count or 0) and UI.Motion.On and UI.Motion.On() then s.anim:Play() end
        end
    end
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
    roster = "drowned", versions = "drowned", guide = "dalaran", feed = "wetlands", community = "wetlands",
    blessings = "kroldok", cooldowns = "kroldok", council = "thanes",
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
    else
        frame.map:Hide()
    end
end

-- the strip spans the whole header; it keeps (roughly) its proportions: wide
-- headers show a thinner slice, narrow ones less of the width
function Window.CropMap(headerW)
    local mw = math.max(200, headerW or 900)
    frame.map:SetWidth(mw)
    local aspect = mw / MAP_H
    if aspect >= MAP_ASPECT then
        local vh = math.max(0.7, MAP_ASPECT / aspect) -- slight stretch instead of a too thin slice
        frame.map:SetTexCoord(0, 1, (1 - vh) / 2, (1 + vh) / 2)
    else
        frame.map:SetTexCoord(0, aspect / MAP_ASPECT, 0, 1)
    end
    -- the dark fade from the left: 0–30 %, 30–60 %, 60–70 % of the header
    local x = 0
    for i, part in ipairs({ 0.3, 0.3, 0.1 }) do
        local t = frame.mapShades[i]
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", frame.map, "TOPLEFT", x, 0)
        t:SetPoint("BOTTOMLEFT", frame.map:GetParent(), "BOTTOMLEFT", x, 0)
        t:SetWidth(math.max(1, mw * part))
        x = x + mw * part
    end
end

---------------------------------------------------------------------------
-- Sidebar status: online members, new feed entries; guild and CPU
---------------------------------------------------------------------------
function Window.LayoutStatus()
    if not frame or frame.compact then return end
    local avail = (frame.status:GetWidth() or 180)
    local gap = 4
    local need, widths = 0, {}
    for i, b in ipairs(frame.chips) do
        b.label:SetWidth(0)
        widths[i] = math.ceil(5 + 10 + 4 + (b.label:GetStringWidth() or 30) + 6)
        need = need + widths[i]
    end
    need = need + gap * (#frame.chips - 1)
    -- too little room: each chip gives up the same share (its label is cut "…")
    local cut = need > avail and math.ceil((need - avail) / #frame.chips) or 0
    local x = 0
    for i, b in ipairs(frame.chips) do
        local bw = math.max(24, widths[i] - cut)
        b:ClearAllPoints()
        b:SetWidth(bw)
        b:SetPoint("LEFT", frame.status, "LEFT", x, 0)
        b.label:SetWidth(math.max(1, bw - 5 - 10 - 4 - 4))
        x = x + bw + gap
    end
end

function Window.UpdateStatus()
    if not frame or not frame:IsShown() then return end
    local total, online = 0, 0
    for _, m in pairs(ns.Guild and ns.Guild.members or {}) do
        total = total + 1
        if m.online then online = online + 1 end
    end
    local c1, c3 = frame.chips[1], frame.chips[2]
    c1:SetText(("%d/%d"):format(online, total))
    c1.tipTitle, c1.tip = L.PAGE_ROSTER, { L.STATUS_ONLINE_TIP:format(online, total) }
    local new = ns.Feed and ns.Feed.NewCount and ns.Feed.NewCount() or 0
    c3:SetText(L.STATUS_NEW:format(new))
    c3.tipTitle, c3.tip = L.PAGE_FEED, { L.STATUS_NEW_TIP }
    -- new entries: the chip in the accent colour, softly glowing
    c3.hasNew = new > 0
    c3:Paint(false)
    c3.pulse:SetShown(c3.hasNew)
    if c3.hasNew and UI.Motion.On and UI.Motion.On() then
        if not c3.pulseAnim:IsPlaying() then c3.pulseAnim:Play() end
    else
        c3.pulseAnim:Stop()
    end
    Window.LayoutStatus()
end

-- "Guild: <name>" under the window buttons (the name in the accent colour)
function Window.UpdateGuild()
    if not frame or not frame.guildText then return end
    local g = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    if g and g ~= "" then
        local r, gg, b = Theme.Color("accent")
        frame.guildText:SetText(L.HEADER_GUILD:format(("|cff%02x%02x%02x%s|r"):format(r * 255, gg * 255, b * 255, g)))
    else
        frame.guildText:SetText("")
    end
    if frame:IsShown() then Window.Responsive() end
end

ns.On("LG_ROSTER", function() ns.Debounce("lg-status", 1, Window.UpdateStatus) end)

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
    local sb = frame.searchBtn
    if not page or not page.Search or frame.collapsed then ps:Hide(); if sb then sb:Hide() end; return end
    ps:SetWidth(Window.SEARCH_W)
    ps:ClearAllPoints()
    -- in the page's top tab row: centred in it; else where the page wants it
    local y = page.tabBar and page.tabBar.topRow and math.floor((Window.TAB_ROW_H - Window.SEARCH_H) / 2) or (page.searchY or 1)
    -- the magnifier: centred on the field's row
    local bh = Window.SEARCH_H + 4
    local by = y - 2
    -- the row left of the magnifier holds the page's own tabs and controls
    -- (filters, price source …): the open field drops right below the magnifier
    -- instead of covering them; the magnifier stays above it
    local below = sb ~= nil and not page.searchInRow
    if not below then
        ps:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", 0, -y)
    else
        ps:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", 0, -(by + bh + 4))
    end
    -- open while it has the focus or holds a search; else only the magnifier
    local open = ps.open or (ps.HasFocus and ps:HasFocus()) or (ps:GetText() or "") ~= ""
    if sb then
        sb:ClearAllPoints()
        sb:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", 0, -by)
        sb:SetFrameLevel(frame.content:GetFrameLevel() + 20)
        -- the magnifier stays above its open field
        sb:SetShown(not open or below)
        sb.tip = { ps.placeholder:GetText() or "" }
    end
    -- the open field lies over everything on the page (cards, bands, lists): a
    -- stratum above the window's, so no page frame can cover it
    ps:SetFrameStrata("DIALOG")
    ps:SetFrameLevel(50)
    ps:SetShown(open or not sb)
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
        for _, c in ipairs((g.key == "test" or (ns.CommandGroupHidden and ns.CommandGroupHidden(g))) and {} or g.commands) do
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
Window.TAB_ROW_H = 45
-- the page under the tab row starts 18 below its line (22 px in the mockup)
Window.CONTENT_Y = Window.TAB_ROW_H + 18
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
    local t0 = debugprofilestop and debugprofilestop()
    ns.Safe(page.builder, page.frame, page)
    page.buildMs = t0 and debugprofilestop() - t0   -- (the debug suite lists the slow ones)
    local own = Window.ownTabs
    Window.building, Window.buildingFrame, Window.ownTabs = nil, nil, nil
    -- (only a tab row at the very top is the page's top row)
    if own then
        local _, _, _, _, y = own:GetPoint(1)
        if not y or math.abs(y) > 1 then own = nil end
    end
    if page.group then
        -- a page of a group: the group's pages are the top row, the page's own tabs a small segment below
        local list = {}
        for _, p in ipairs(pageList) do
            if p.group == page.group and Window.PageVisible(p) then
                local t = { key = p.key, title = p.tab or p.title, icon = p.icon }
                if p.key == page.group then table.insert(list, 1, t) else list[#list + 1] = t end
            end
        end
        local bar = UI.SubTabs(frame.content, list, function(k)
            if k ~= page.key then ns.After(0, function() Window.Show(k) end) end
        end)
        bar:Select(page.key)
        -- a page that can be switched off (opts.active): a dot next to its tab (green: on)
        page.groupDots = function()
            for _, t in ipairs(list) do
                local p = pages[t.key]
                if p and p.active then bar:SetNote(t.key, UI.Glyph("dot", ns.Call(p.active) and "good" or "muted", 10)) end
            end
        end
        page.groupDots()
        page.frame:ClearAllPoints()
        -- (with a segment: the page moves up a little, the segment sits where the content starts on other pages)
        local top = own and (Window.TAB_ROW_H - 9) or Window.CONTENT_Y
        page.frame:SetPoint("TOPLEFT", 0, -top)
        page.frame:SetPoint("BOTTOMRIGHT")
        bar:SetParent(page.frame)
        bar:SetPoint("TOPLEFT", frame.content, "TOPLEFT")
        bar:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", -Window.SearchReserve(), 0)
        bar:TopRow(Window.TAB_ROW_H)
        page.tabBar = bar
        if own then
            own:SegmentRow(24)
            own:ClearAllPoints()
            own:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, -(Window.CONTENT_Y - top))
            own:SetPoint("TOPRIGHT", page.frame, "TOPRIGHT", 0, -(Window.CONTENT_Y - top))
        end
    elseif own then
        -- the page's own tabs are the top row (the page search on its right, one line under both)
        page.tabBar = own
        own:TopRow(Window.TAB_ROW_H)
    elseif page.head then
        local bar = Window.PageTabs(page)
        page.frame:ClearAllPoints()
        page.frame:SetPoint("TOPLEFT", 0, -Window.CONTENT_Y)
        page.frame:SetPoint("BOTTOMRIGHT")
        bar:SetParent(page.frame)
        bar:SetPoint("TOPLEFT", frame.content, "TOPLEFT")
        bar:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", -Window.SearchReserve(), 0)
        bar:TopRow(Window.TAB_ROW_H)
        page.tabBar = bar
    -- pages without a top row of their own give the page search a row above them
    elseif page.searchRow then
        page.frame:ClearAllPoints()
        page.frame:SetPoint("TOPLEFT", 0, -(Window.SEARCH_H + 10))
        page.frame:SetPoint("BOTTOMRIGHT")
    end
end

-- builds one page (hidden) if it is not built yet; true when it was built now
function Window.BuildPage(key)
    if not frame then create() end
    local page = pages[key]
    if not page or page.frame or not Window.PageVisible(page) then return false end
    build(page)
    if page ~= current then page.frame:Hide() end
    return true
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
    -- opened without a page: the one shown last, at first the roster
    local start = pages.roster and Window.PageVisible(pages.roster) and pages.roster or nil
    local page = pages[key or (current and current.key) or ""] or current or start or first or pageList[1]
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
    -- a group's tab row: each page has its own; a click there marked the tab it
    -- went to, so coming back the row shows this page again
    if page.group and page.tabBar and page.tabBar.current ~= page.key then page.tabBar:Select(page.key) end
    Window.RefreshDots()
    -- the dark strip behind a top tab row
    frame.tabStrip:SetShown(page.tabBar ~= nil)
    if switching then UI.Motion.FadeIn(page.frame, "page"); UI.Motion.FadeIn(frame.titleBox, "page") end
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
-- the pages in nav order and the window (for /lg test shots)
function Window.PageList() return pageList end
function Window.Frame() return frame end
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
-- (rounded boxes draw screen pixels: they redraw for the new size of a pixel)
ns.On("UI_SCALE_CHANGED", function() ns.After(0.1, function() if UI.RoundRefresh then UI.RoundRefresh() end end) end)
ns.On("DISPLAY_SIZE_CHANGED", function() ns.After(0.1, function() if UI.RoundRefresh then UI.RoundRefresh() end end) end)
