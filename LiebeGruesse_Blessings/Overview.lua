-- The button and the read-only bar.
-- Button (like the notification bell): sparkles, green when everything is up,
-- with a red badge counting the missing blessings. A click opens the Blessings
-- window, right click the menu. Paladins see it while their bar is minimised,
-- closed or off; raid leads / assists (or everyone, Settings) in its place.
-- Read-only bar for players who are no paladin: the look of the blessing bar,
-- one line per class with every planned blessing and how many have it. No
-- secure buttons.
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local B = ns.Blessings
local Ov = {}
ns.BlessOverview = Ov

-- STEP: one blessing with its count / time ("55m", "1/2") – the next icon never covers it
local WIDTH, HEAD_H, ROW_H, ICON, BADGE, STEP = 214, 26, 26, 18, 32, 52

local frame, badge
local rows = {}

-- compact: smaller lines and icons, the class icon without its name
local function sizes()
    if B.Settings().ovCompact then return { row = 20, icon = 14, step = 42, left = 26, width = 150 } end
    return { row = ROW_H, icon = ICON, step = STEP, left = 96, width = WIDTH }
end

local function opt()
    local o = B.Settings()
    -- 1.2.10: the icon became the default look – who used the full list keeps it
    if not o.ovIcon then
        o.ovIcon = true
        if o.overviewMin == nil and (o.overview or "off") ~= "off" then o.overviewMin = false end
    end
    -- 1.5: the full list took too much room for raid leads – everyone back on the
    -- icon once (the list stays in the right-click menu and the settings)
    if not o.ovIcon15 then o.ovIcon15 = true; o.overviewMin = nil end
    return o
end
function Ov.Mode() return opt().overview or "off" end
-- paladins have their own bar; with the bar switched off they may use the full list
local function palBar() return B.IsPaladin() and opt().bar ~= false end
-- paladins: the button while their bar is not on screen (a minimised bar always leaves it)
local function palWants() return B.IsPaladin() and (opt().palIcon ~= false or (palBar() and ns.Movers.IsMinimized("blessingsBar"))) end
local function palIcon()
    local Bar = ns.BlessingsBar
    return palWants() and not (Bar and Bar.Shown())
end

-- the icon is the default look (overviewMin false = the full list); a paladin
-- with the bar on only gets the icon
function Ov.Minimized() return opt().overviewMin ~= false or palBar() end

local function isLead()
    if not ns.InGroup() then return false end
    return (ns.Call(UnitIsGroupLeader, "player") or ns.Call(UnitIsGroupAssistant, "player")) and true or false
end

-- shown at all? (paladins have their own bar; the test mode shows it to everyone)
function Ov.ShouldShow()
    if Ov.preview then return true end
    if not B.Enabled() then return false end
    -- closed with the cross: back with the next group or zone (tests still show it)
    if Ov.closed and not (B.test and Ov.testing) then return false end
    if B.test and Ov.testing then return true end
    if palIcon() then return true end
    if palBar() or not ns.InGroup() then return false end
    -- without a paladin in the group there is nothing to plan
    local pals = B.classUnits.PALADIN
    if not pals or #pals == 0 then return false end
    local mode = Ov.Mode()
    if mode == "always" then return true end
    if mode == "lead" then return isLead() end
    return false
end

-- the classes in the group and, per class, the planned blessings with counts:
-- { { class, list = { { b, have, want } … }, missing } … }, total missing, anything planned
function Ov.Data()
    local out, missing, planned = {}, 0, false
    for _, class in ipairs(B.CLASSES) do
        local units = B.classUnits[class]
        local st = B.status[class]
        if units and #units > 0 then
            local line = { class = class, list = {}, missing = 0, total = st and st.total or #units }
            for _, info in ipairs(B.LIST) do
                local want = st and st.want[info.key] or 0
                if want > 0 then
                    local have = st.have[info.key] or 0
                    line.list[#line.list + 1] = { b = info.key, have = have, want = want, left = st.left[info.key] }
                    line.missing = line.missing + (want - have)
                    planned = true
                end
            end
            missing = missing + line.missing
            out[#out + 1] = line
        end
    end
    return out, missing, planned
end

local function fmtLeft(sec)
    local own = ns.Theme.FormatTime(sec); if own then return own end
    if not sec or sec == math.huge then return "" end
    if sec >= 60 then return ("%dm"):format(math.floor(sec / 60)) end
    return ("%ds"):format(math.max(0, math.floor(sec)))
end

-- tooltip of a class line: who gives what, who misses what
local function classTip(owner, line)
    local lines = {}
    for _, e in ipairs(line.list) do
        local givers = {}
        for _, p in pairs(B.paladins) do
            if p.set and p.set[line.class] == e.b then givers[#givers + 1] = Names.Display(p.name or p.key) end
        end
        local col = e.have >= e.want and "good" or (e.have > 0 and "warn" or "bad")
        lines[#lines + 1] = ("%s  %s  %s"):format(B.Name(e.b), Theme.HexColor(col, e.have .. "/" .. e.want),
            Theme.HexColor("muted", #givers > 0 and table.concat(givers, ", ") or L.BLESS_OV_SINGLES))
    end
    local miss = {}
    for _, m in ipairs(B.missing) do
        if m.class == line.class then
            local names = {}
            for _, b in ipairs(m.list) do names[#names + 1] = B.Name(b) end
            miss[#miss + 1] = ns.ColorName(m.name, m.class) .. Theme.HexColor("muted", ": " .. table.concat(names, ", "))
        end
    end
    if #miss > 0 then
        lines[#lines + 1] = " "
        lines[#lines + 1] = Theme.HexColor("bad", L.BLESS_OV_MISSING_HEAD)
        for i = 1, math.min(#miss, 12) do lines[#lines + 1] = miss[i] end
        if #miss > 12 then lines[#lines + 1] = Theme.HexColor("muted", ("+%d"):format(#miss - 12)) end
    end
    if #line.list == 0 then lines[#lines + 1] = Theme.HexColor("muted", L.BLESS_OV_NONE_CLASS) end
    UI.Tooltip(owner, ns.ColorName(ns.ClassName(line.class), line.class), lines)
end

local function summaryTip(owner)
    local _, missing, planned = Ov.Data()
    local lines = {}
    if not planned then lines[1] = L.BLESS_OV_NOTHING
    elseif missing == 0 then lines[1] = Theme.HexColor("good", L.BLESS_OV_ALL_UP)
    else
        lines[1] = Theme.HexColor("bad", L.BLESS_OV_MISSING_N:format(missing))
        -- per blessing: who misses it (a raid lead reads "Kings: 4 – …" at a glance)
        local byB, order = {}, {}
        for _, m in ipairs(B.missing) do
            for _, b in ipairs(m.list) do
                if not byB[b] then byB[b] = {}; order[#order + 1] = b end
                local t = byB[b]
                t[#t + 1] = ns.ColorName(m.name, m.class)
            end
        end
        table.sort(order, function(a, b) return #byB[a] > #byB[b] end)
        for _, b in ipairs(order) do
            local who = byB[b]
            local shown = {}
            for i = 1, math.min(#who, 6) do shown[i] = who[i] end
            if #who > 6 then shown[#shown + 1] = Theme.HexColor("muted", ("+%d"):format(#who - 6)) end
            lines[#lines + 1] = " "
            lines[#lines + 1] = ("%s  %s"):format(B.Name(b), Theme.HexColor("bad", tostring(#who)))
            lines[#lines + 1] = table.concat(shown, Theme.HexColor("muted", ", "))
        end
        lines[#lines + 1] = " "
    end
    if Ov.Minimized() then
        lines[#lines + 1] = Theme.HexColor("muted", L.BLESS_OV_CLICK_QUICK)
        lines[#lines + 1] = Theme.HexColor("muted", L.BLESS_OV_RCLICK_MENU)
    else
        lines[#lines + 1] = Theme.HexColor("muted", L.BLESS_OV_CLICK_MIN)
    end
    UI.Tooltip(owner, L.BLESS_OV_TITLE, lines)
end

local function setMin(v)
    opt().overviewMin = v and true or false
    Ov.Update()
end

-- right click on the icon: every part of the blessings in one menu
function Ov.Menu()
    local Bar = ns.BlessingsBar
    local o = opt()
    UI.ContextMenu({
        { title = L.BLESS_OV_TITLE },
        { text = L.BLESS_ASSIGNMENTS, checked = ns.BlessAssign and ns.BlessAssign.Shown() or false,
          func = function() if ns.BlessAssign then ns.BlessAssign.Toggle(badge) end end },
        { text = L.BLESS_OV_MENU_LIST, checked = not Ov.Minimized(), func = function() setMin(false) end, disabled = palBar(), tip = palBar() and L.BLESS_OV_MENU_LIST_PAL or nil },
        { text = L.BLESS_OV_COMPACT, checked = o.ovCompact == true, func = function() o.ovCompact = not o.ovCompact; Ov.Update() end },
        { text = L.BLESS_BAR, checked = Bar and Bar.Shown and Bar.Shown() or false, disabled = not B.IsPaladin(),
          func = function() if Bar then Bar.ToggleShown() end end },
        { divider = true },
        { text = L.BLESS_OV_MENU_SETTINGS, func = function() ns.Window.Show("blessings") end },
        { text = L.BLESS_OV_TRY, func = function() Ov.Test() end },
    })
end

local function makeRow(i)
    local r = CreateFrame("Frame", nil, frame)
    r:SetSize(WIDTH - 8, ROW_H)
    r:EnableMouse(true)
    -- the look of the bar's rows: tinted by how many have it, a red edge while some miss it
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetTexture(Theme.WHITE); r.bg:SetAllPoints()
    r.base = UI.Fill(r, "rowAlt", "BACKGROUND"); r.base:SetAllPoints(); r.base:SetDrawLayer("BACKGROUND", -1)
    r.mark = UI.Fill(r, "bad", "ARTWORK")
    r.mark:SetPoint("TOPLEFT"); r.mark:SetPoint("BOTTOMLEFT"); r.mark:SetWidth(2)
    r.class = r:CreateTexture(nil, "ARTWORK")
    r.class:SetSize(16, 16)
    r.class:SetPoint("LEFT", 6, 0)
    r.name = UI.Text(r, 12, "text")
    r.name:SetPoint("LEFT", r.class, "RIGHT", 6, 0)
    r.name:SetWidth(70)
    r.icons = {}
    for k = 1, #B.LIST do
        local holder = CreateFrame("Frame", nil, r)
        holder:SetSize(STEP - 4, ROW_H)
        holder.icon = holder:CreateTexture(nil, "ARTWORK")
        holder.icon:SetSize(ICON, ICON)
        holder.icon:SetPoint("LEFT")
        ns.Theme.Crop(holder.icon)
        holder.count = UI.Text(holder, 10, "muted", "LEFT", nil, true)
        holder.count:SetPoint("LEFT", holder.icon, "RIGHT", 2, 0)
        holder:SetPoint("LEFT", r, "LEFT", 96 + (k - 1) * STEP, 0)
        holder:EnableMouse(false)
        r.icons[k] = holder
    end
    r.none = UI.Text(r, 11, "muted")
    r.none:SetPoint("LEFT", 96, 0)
    r:SetScript("OnEnter", function(self) if self.line then classTip(self, self.line) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    frame:SetSize(WIDTH, HEAD_H + ROW_H)
    _G.LiebeGruesseBlessReadBar = frame
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    -- header like the bar's: window, missing blessings, compact view
    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT", 4, -4)
    head:SetPoint("TOPRIGHT", -4, -4)
    head:SetHeight(HEAD_H - 4)
    head:EnableMouse(true)
    head:SetScript("OnEnter", summaryTip)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.window = UI.IconButton(head, "layout-grid", 22, function() if ns.BlessAssign then ns.BlessAssign.Toggle(frame) end end)
    frame.window:SetPoint("LEFT")
    frame.window.tip = L.BLESS_OPEN_STRIP
    frame.narrow = UI.IconButton(head, "arrow-left-right", 22, function()
        opt().ovCompact = not opt().ovCompact
        Ov.Update()
    end)
    frame.narrow:SetPoint("RIGHT")
    frame.narrow.tip, frame.narrow.tipLines = L.BLESS_OV_COMPACT, { L.BLESS_OV_COMPACT_TIP }
    frame.state = UI.Text(head, 12, "muted", "CENTER", nil, true)
    frame.state:SetPoint("LEFT", frame.window, "RIGHT", 4, 0)
    frame.state:SetPoint("RIGHT", frame.narrow, "LEFT", -4, 0)
    frame.state:SetWordWrap(false)
    -- control strip above it while the mouse is over it: minimise (to the button), lock, close
    frame.ctl = ns.Movers.Controls("blessOverview", frame, { size = 18,
        close = function() Ov.Close() end, closeTip = { L.BLESS_OV_CLOSE_TIP },
        minimize = function() setMin(true) end, minimized = function() return false end, minTip = { L.BLESS_OV_MINIMIZE } })
    frame.ctl:Hover(head)
    frame.min = frame.ctl.min
    frame.empty = UI.Text(frame, 11, "muted")
    frame.empty:SetPoint("TOPLEFT", 8, -HEAD_H - 8)
    frame.empty:SetText(L.BLESS_OV_NOTHING)
    ns.Movers.Attach("blessOverview", frame)

    -- minimised: an icon like the notification bell – sparkles, a red badge with
    -- the number of missing blessings (green sparkles when everything is up)
    badge = CreateFrame("Button", "LiebeGruesseBlessOverviewBadge", UIParent, "BackdropTemplate")
    badge:SetSize(BADGE, BADGE)
    badge:SetFrameStrata("MEDIUM")
    badge:SetClampedToScreen(true)
    UI.Skin(badge, "bg", "bronzeDim")
    badge.icon = UI.Icon(badge, "sparkles", 16, "bronze")
    badge.icon:SetPoint("CENTER")
    badge.count = UI.Panel(badge, "bad", "bg")
    badge.count:SetSize(16, 16)
    badge.count:SetPoint("TOPRIGHT", 7, 7)
    badge.count:SetFrameLevel(badge:GetFrameLevel() + 5)
    badge.num = UI.Text(badge.count, 10, "text", "CENTER", nil, true)
    badge.num:SetPoint("CENTER", 0, 0)
    badge:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    badge:SetScript("OnClick", function(_, button)
        if button ~= "RightButton" then
            if ns.BlessAssign then ns.BlessAssign.Toggle(badge) end
        else
            Ov.Menu()
        end
    end)
    badge:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(Theme.Color("accent"))
        summaryTip(self)
    end)
    badge:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(Theme.Color("bronzeDim")); GameTooltip:Hide()
    end)
    badge:Hide()
    ns.Movers.Attach("blessOverview", badge)
    -- the icon: just a cross above it (a click on it expands it, the lock is on the full view)
    badge.ctl = ns.Movers.Controls("blessOverview", badge, { lock = false, size = 14,
        point = { "BOTTOMLEFT", badge, "TOPLEFT", -4, 9 },
        close = function() Ov.Close() end, closeTip = { L.BLESS_OV_CLOSE_TIP } })
end

-- own looks from the "⋮" of the overview settings (class names, counts, badge number);
-- untouched they keep their look (ns.BlessingsBar.TextLook does nothing then)
local function look(fs, prefix, base, force)
    local Bar = ns.BlessingsBar
    return Bar and Bar.TextLook and Bar.TextLook(fs, opt(), prefix, base, force) or false
end

local function paintBadge(missing, planned)
    if not planned then
        badge.count:Hide()
        badge.icon:SetVertexColor(Theme.Color("muted"))
    elseif missing == 0 then
        badge.count:Hide()
        badge.icon:SetVertexColor(Theme.Color("good"))
    else
        badge.icon:SetVertexColor(Theme.Color("bronze"))
        badge.num:SetText(missing > 99 and "99+" or tostring(missing))
        if not look(badge.num, "ovBadge", 10) then badge.num:SetTextColor(Theme.Color("text")) end
        badge.count:SetWidth(missing > 9 and 22 or 16)
        badge.count:Show()
    end
end

function Ov.Update()
    -- unlock mode: a placeholder only where the overview can show at all
    ns.Movers.SetDisabled("blessOverview", not Ov.preview and not palWants() and (Ov.Mode() == "off" or palBar()) and not Ov.testing)
    if not Ov.ShouldShow() then
        if frame then frame:Hide(); badge:Hide() end
        return
    end
    if not frame then create() end
    local data, missing, planned = Ov.Data()
    if Ov.Minimized() then
        frame:Hide()
        paintBadge(missing, planned)
        badge:Show()
        return
    end
    badge:Hide()
    if not planned then frame.state:SetText(Theme.HexColor("muted", "–"))
    elseif missing == 0 then frame.state:SetText(Theme.HexColor("good", L.BLESS_OV_ALL_UP_SHORT))
    else frame.state:SetText(Theme.HexColor("bad", L.BLESS_OV_MISSING_SHORT:format(missing))) end
    -- as wide as the class with the most blessings needs (at least the old width)
    local most = 2
    for _, line in ipairs(data) do most = math.max(most, #line.list) end
    local z = sizes()
    local width = math.max(z.width, z.left + most * z.step + 8)
    frame:SetWidth(width)
    local y = HEAD_H + 4
    for i, line in ipairs(data) do
        local r = rows[i] or makeRow(i)
        rows[i] = r
        r.line = line
        r:SetWidth(width - 8)
        r:SetHeight(z.row)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 4, -y)
        r.class:SetSize(z.row - 6, z.row - 6)
        local want, have = 0, 0
        for _, e in ipairs(line.list) do want, have = want + e.want, have + e.have end
        if ns.BlessingsBar then ns.BlessingsBar.Tint(r.bg, have, want, want > 0) end
        r.mark:SetShown(have < want)
        r.name:SetShown(not B.Settings().ovCompact)
        r.none:ClearAllPoints(); r.none:SetPoint("LEFT", z.left, 0)
        ns.SetClassIcon(r.class, line.class)
        -- class colour unless switched off in its "⋮", then its own colour (or the text colour)
        local o = opt()
        local own = look(r.name, "ovName", 12)
        if o.ovNameClass ~= false then r.name:SetText(ns.ColorName(ns.ClassName(line.class), line.class))
        else
            r.name:SetText(ns.ClassName(line.class))
            if not own then r.name:SetTextColor(Theme.Color("text")) end
        end
        for k, holder in ipairs(r.icons) do
            local e = line.list[k]
            holder:ClearAllPoints()
            holder:SetPoint("LEFT", r, "LEFT", z.left + (k - 1) * z.step, 0)
            holder:SetSize(z.step - 4, z.row)
            holder.icon:SetSize(z.icon, z.icon)
            if e then
                look(holder.count, "ovCount", 10)
                holder.count:ClearAllPoints()
                holder.count:SetPoint("LEFT", holder.icon, "RIGHT", 2 + (tonumber(o.ovCountX) or 0), tonumber(o.ovCountY) or 0)
                holder.icon:SetTexture(B.Icon(e.b))
                local full, none = e.have >= e.want, e.have == 0
                holder.icon:SetDesaturated(none)
                holder.icon:SetAlpha(none and 0.55 or 1)
                if full then holder.icon:SetVertexColor(1, 1, 1)
                else holder.icon:SetVertexColor(1, none and 0.45 or 0.8, none and 0.45 or 0.5) end
                if full then holder.count:SetText(Theme.HexColor("muted", fmtLeft(e.left)))
                else holder.count:SetText(Theme.HexColor(none and "bad" or "warn", ("%d/%d"):format(e.have, e.want))) end
                holder:Show()
            else
                holder:Hide()
            end
        end
        r.none:SetText(#line.list == 0 and L.BLESS_OV_NONE_SHORT or "")
        r:Show()
        y = y + z.row + 2
    end
    for i = #data + 1, #rows do rows[i]:Hide(); rows[i].line = nil end
    frame.empty:SetShown(#data == 0)
    if #data == 0 then y = y + 22 end
    frame:SetHeight(y + 2)
    frame:Show()
end

-- /lg test blessoverview: the overview with made-up paladins and raiders
function Ov.Test(off)
    if off then
        Ov.testing = nil
        if B.test then B.StopTest() end
        Ov.Update()
        return
    end
    Ov.testing = true
    B.Test(120)
    Ov.Update()
    ns.After(121, function() Ov.testing = nil; Ov.Update() end)
end

-- the cross (overview or badge): hidden until the next group or zone
function Ov.Close()
    Ov.closed = true
    Ov.Update()
    ns.Print(L.BLESS_OV_CLOSED)
end
local function reopen() if Ov.closed then Ov.closed = nil; ns.After(1, Ov.Update) end end
ns.On("PLAYER_ENTERING_WORLD", reopen)
ns.On("GROUP_JOINED", reopen)

local function refresh() ns.Debounce("bless-overview", 0.2, Ov.Update) end
-- a theme change resets every font: put the own looks back on
if Theme.OnApply then Theme.OnApply(function()
    if not frame then return end
    for _, r in ipairs(rows) do
        look(r.name, "ovName", 12, true)
        for _, holder in ipairs(r.icons) do look(holder.count, "ovCount", 10, true) end
    end
    look(badge.num, "ovBadge", 10, true)
    refresh()
end) end
ns.On("LG_BLESSINGS", refresh)
ns.On("LG_MODULES", refresh)
ns.On("PARTY_LEADER_CHANGED", function()
    refresh()
    if Ov.ShouldShow() and B.RosterChanged then ns.Debounce("bless-ov-roster", 1, B.RosterChanged) end
end)
ns.On("GROUP_ROSTER_UPDATE", refresh)
ns.On("LG_READY", function()
    ns.Movers.Anchor("blessOverview", L.BLESS_OV_MOVER, { "RIGHT", "RIGHT", -260, 120 }, WIDTH, 120, nil,
        { icon = "sparkles", scalable = true, settings = function() ns.Window.ShowSettings("blessings", L.BLESS_OV_SECTION) end,
          preview = function(kit)
              local y = HEAD_H
              kit:Rect(4, 4, 22, 22, "button", 1)
              for i = 1, 6 do
                  local top = y + 4 + (i - 1) * ROW_H
                  if top + ROW_H > kit.h then break end
                  kit:Rect(6, top + 3, ICON, ICON, "accentDim", 1)
                  kit:Rect(30, top + ROW_H / 2 - 2, 54, 4, "text", 0.8)
                  for k = 1, 2 do kit:Rect(96 + (k - 1) * STEP, top + 3, ICON, ICON, k == 2 and i % 2 == 0 and "bad" or "good", 0.8) end
              end
          end })
    -- non-paladins do not scan by themselves: start once when the overview is wanted
    ns.After(5, function()
        if Ov.ShouldShow() and B.RosterChanged then B.RosterChanged() end
        Ov.Update()
    end)
end)
