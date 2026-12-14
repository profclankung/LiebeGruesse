-- "Test suite" page: every "/lg test …" command as a row, grouped by module
-- (the guide's topics), with a Run button – or a switch for tests that keep
-- running (registry fields toggle/active/stop/duration in Core/Slash.lua).
-- Built from the registry, so new tests show up here without changes.
-- Opens on "Most important": the tests marked important = true in the
-- registry (one or two per area, with a short "brief" line); "All tests" and
-- the area tabs show every test.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local Suite = {}
ns.TestSuite = Suite

local ROW_MIN, CONTROL_W = 44, 96

-- area of a test without a guide entry of its own: the word after "test"
local AREA_RULES = {
    { "^bless", "blessings" }, { "^lc", "council" }, { "^bar$", "council" }, { "^trade", "trade" },
    { "^cd$", "cooldowns" }, { "^feed", "feed" }, { "^toast$", "feed" },
    { "^craft", "professions" }, { "^price", "professions" }, { "^shop", "professions" }, { "^prof", "professions" },
    { "^quick", "professions" },
    { "^mispull", "raidnight" }, { "^death", "raidnight" }, { "^consum", "raidnight" },
    { "^notify", "notify" }, { "^announce", "notify" }, { "^messages", "notify" },
    { "^armory", "roster" }, { "^model", "roster" }, { "^compare", "roster" },
    { "^changelog", "versions" }, { "^update", "versions" },
    { "^font", "look" }, { "^move", "look" }, { "^board", "community" }, { "^badge", "community" },
}

-- the test group of the command registry
local function testGroup()
    for _, g in ipairs(ns.Commands or {}) do if g.key == "test" then return g end end
end

-- guide topic of a test: own field, the guide's test/commands, the rules, else "start"
local function areaOf(c, guide)
    if c.area and guide[c.area] then return c.area end
    local cmd = "/lg " .. c.cmd
    for _, e in ipairs(ns.Guide and ns.Guide.LIST or {}) do
        if e.test == c.cmd then return e.key end
        for _, x in ipairs(e.cmds or {}) do
            if x == cmd or x:sub(1, #cmd + 1) == cmd .. " " then return e.key end
        end
    end
    local word = c.cmd:match("^test%s+(%S+)") or ""
    for _, r in ipairs(AREA_RULES) do
        if word:find(r[1]) and guide[r[2]] then return r[2] end
    end
    return "start"
end

-- running state of a switch test (errors count as "not running")
function Suite.IsActive(c)
    return c.toggle and c.active and ns.Try(c.active) and true or false
end

-- every switch test that is running is stopped; returns how many
function Suite.StopAll()
    local g, n = testGroup(), 0
    for _, c in ipairs(g and g.commands or {}) do
        if Suite.IsActive(c) and c.stop then ns.Safe(c.stop); n = n + 1 end
    end
    if Suite.Refresh then Suite.Refresh() end
    return n
end

UI.AddPage("tests", L.PAGE_TESTS, 97.5, function(content, page)
    page.head = L.HEAD_TESTS
    page.searchHint = L.TESTS_SEARCH
    local group = testGroup() or { commands = {} }

    -- top row: how many tests (and running ones), "Stop all tests"
    local top = CreateFrame("Frame", nil, content)
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", -8, 0)
    top:SetHeight(28)
    top.icon = UI.Icon(top, "badge-check", 14, "bronze")
    top.icon:SetPoint("LEFT", 2, 0)
    top.text = UI.Text(top, 12, "textDim", "LEFT")
    top.text:SetPoint("LEFT", top.icon, "RIGHT", 8, 0)
    top.stop = UI.Button(top, L.TESTS_STOP_ALL, 140, 26, function()
        local n = Suite.StopAll()
        ns.Print(L.TEST_TAG .. " " .. (n > 0 and L.TESTS_STOPPED:format(n) or L.TESTS_NONE_RUNNING))
    end, "x")
    top.stop:SetPoint("RIGHT", 0, 0)
    top.stop.tip = { L.TESTS_STOP_ALL_TIP }
    top.text:SetPoint("RIGHT", top.stop, "LEFT", -12, 0)
    top.text:SetWordWrap(false)

    local form = UI.Form(content)
    form.noIndex = true   -- the global search finds the tests as commands
    form.scroll:SetPoint("TOPLEFT", 0, -44)
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    -- area tabs below the top row (built after the sections, see below);
    -- a search looks through every area and counts the hits per tab
    local area, query, bar = "important", nil, nil
    local function importantView() return area == "important" and query == nil end
    Suite.areaCards = {}
    page.Search = function(text)
        query = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if query == "" then query = nil end
        local r = form:Filter(text)
        if bar then
            local all = 0
            for _, ac in ipairs(Suite.areaCards) do
                local n = 0
                if query then
                    for _, row in ipairs(ac.section.rows) do
                        if ns.SearchMatch(row.searchText or "", query) then n = n + 1 end
                    end
                end
                all = all + n
                bar:SetHits(ac.key, query and n or nil)
            end
            bar:SetHits("all", query and all or nil)
            local imp = 0
            if query then
                for _, ac in ipairs(Suite.areaCards) do
                    for _, row in ipairs(ac.section.rows) do
                        if row.important and ns.SearchMatch(row.searchText or "", query) then imp = imp + 1 end
                    end
                end
            end
            bar:SetHits("important", query and imp or nil)
        end
        return r
    end
    page.SearchEnter = function() form:JumpFirst() end

    -- sections in guide order ("start" = general & diagnostics first)
    local guide, order, byArea = {}, {}, {}
    for _, e in ipairs(ns.Guide and ns.Guide.LIST or {}) do guide[e.key] = e end
    for _, c in ipairs(group.commands) do
        if c.suite ~= false then
            local key = areaOf(c, guide)
            if not byArea[key] then byArea[key] = {} end
            table.insert(byArea[key], c)
        end
    end
    for _, e in ipairs(ns.Guide and ns.Guide.LIST or {}) do
        if byArea[e.key] then order[#order + 1] = e.key end
    end

    local switches, total, important = {}, 0, 0
    local function refreshTop()
        local running = 0
        for _, c in ipairs(switches) do if Suite.IsActive(c) then running = running + 1 end end
        local count = area == "important" and L.TESTS_IMPORTANT_COUNT:format(important, total) or L.TESTS_COUNT:format(total)
        top.text:SetText(count .. "  ·  "
            .. (running > 0 and Theme.HexColor("accent", L.TESTS_RUNNING_N:format(running)) or L.TESTS_NONE_RUNNING))
    end
    function Suite.Refresh()
        if not ns.Window.IsShown("tests") then return end
        form:Refresh()
        refreshTop()
    end
    -- timed tests end by themselves: look again once they are over
    local function later(c)
        if c.duration then ns.After(c.duration + 1, Suite.Refresh) end
        ns.After(0.3, Suite.Refresh)
    end

    local function row(section, c)
        local f = CreateFrame("Frame")
        local text = ns.CommandText(c, group)
        local needsInput = c.args and c.args:sub(1, 1) == "<"
        f.hover = UI.Fill(f, "hover", "BACKGROUND")
        f.hover:SetPoint("TOPLEFT", 1, 0); f.hover:SetPoint("BOTTOMRIGHT", -1, 0)
        f.hover:Hide()
        f.name = UI.Text(f, 12, "accent", "LEFT")
        f.name:SetPoint("TOPLEFT", 16, -8)
        f.name:SetWordWrap(false)
        f.desc = UI.Text(f, 11, "textDim", "LEFT")
        f.desc:SetPoint("TOPLEFT", 16, -25)
        f.desc:SetWordWrap(true)
        f.desc:SetJustifyV("TOP")
        local function desc() return importantView() and c.brief or c.desc or "" end
        f.desc:SetText(desc())
        f.name:SetText(text)
        local control
        if c.toggle then
            control = UI.Toggle(f, function() return Suite.IsActive(c) end, function(v)
                if v then ns.Safe(c.run, "") elseif c.stop then ns.Safe(c.stop) end
                later(c)
            end)
            control:SetPoint("RIGHT", -16, 0)
            f.state = UI.Text(f, 10, "accent", "RIGHT")
            f.state:SetPoint("RIGHT", control, "LEFT", -8, 0)
            f.state:SetText(L.TESTS_RUNNING)
            local refresh = control.Refresh
            function control:Refresh() refresh(self); f.state:SetShown(self.on) end
            control:Refresh()
            switches[#switches + 1] = c
            -- like a settings switch: a click on the row flips it
            f:SetScript("OnMouseUp", function() control:Click() end)
        else
            control = UI.Button(f, L.TESTS_RUN, 70, 24, function()
                if needsInput then
                    if ChatFrame_OpenChat then ChatFrame_OpenChat(text:gsub("%s*[<%[].*$", "") .. " ") end
                else
                    ns.Safe(c.run, "")
                    later(c)
                end
            end, "chevron-right")
            control:SetPoint("RIGHT", -14, 0)
            control.tip = { needsInput and L.TESTS_TIP_INPUT or L.TESTS_TIP_RUN }
        end
        -- options ("[recipe]", "[raw]"): into the chat box to type them ("[off]" is the switch)
        if c.args and not (c.toggle and c.args == "[off]") then
            f.chat = UI.IconButton(f, "message-circle", 22, function()
                if ChatFrame_OpenChat then ChatFrame_OpenChat(text:gsub("%s*[<%[].*$", "") .. " ") end
            end)
            f.chat:SetPoint("RIGHT", f, "RIGHT", -(14 + CONTROL_W - 4), 0)
            f.chat.tip = L.TESTS_CHAT
            f.chat.tipLines = { text }
        end
        f:EnableMouse(true)
        f:SetScript("OnEnter", function(self)
            self.hover:Show()
            local lines = { c.desc or "", " " }
            if c.toggle then lines[#lines + 1] = Suite.IsActive(c) and L.TESTS_TIP_STOP or L.TESTS_TIP_START
            else lines[#lines + 1] = needsInput and L.TESTS_TIP_INPUT or L.TESTS_TIP_RUN end
            UI.Tooltip(self, text, lines)
        end)
        f:SetScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
        -- name and description wrap to the card width (called by the form layout)
        function f:Flow(width)
            self.desc:SetText(desc())
            local w = math.max(60, width - 16 - CONTROL_W - 14 - (self.chat and 30 or 0))
            self.name:SetWidth(w)
            self.desc:SetWidth(w)
            self:SetHeight(math.max(ROW_MIN, 25 + (self.desc:GetStringHeight() or 12) + 9))
        end
        function f:Highlight(q)
            self.name:SetText(q and ns.Highlight(text, q, "text") or text)
            self.desc:SetText(q and ns.Highlight(c.desc or "", q) or desc())
        end
        -- "Most important" shows only the marked tests (a search shows all)
        local _, r = section:Custom(f, ROW_MIN, { show = function() return not importantView() or c.important == true end })
        r.important = c.important == true
        if r.important then important = important + 1 end
        r.searchTitle = text
        r.searchText = text .. " " .. (c.desc or "")
        r.control = control
        total = total + 1
    end

    -- performance: what the addon holds now, compare with the last look, stress test
    -- (measuring lives in /lg perf now: a recording to copy and paste)
    if ns.Perf and false then
        local P = ns.Perf
        local perf = form:Section(L.PERF_SECTION)
        -- shows the last measurement only; measuring is a click ("Compare")
        local function value(k) return function()
            local cur = P.LastLines()
            return cur and cur[k] or Theme.HexColor("muted", L.PERF_NOT_MEASURED)
        end end
        perf:Note(L.PERF_NOTE, { col = 0 })
        perf:Info(L.PERF_MEM, value("mem"), { tipFn = function() return L.PERF_MEM, { L.PERF_MEM_TIP } end })
        perf:Info(L.PERF_FRAMES, value("frames"))
        perf:Info(L.PERF_MOTION, value("motion"))
        perf:Info(L.PERF_THEME, value("theme"))
        perf:Info(L.PERF_TOASTS, value("toasts"))
        perf:Info(L.PERF_STRESS_LAST, function()
            local r = P.lastStress
            if not r then return Theme.HexColor("muted", L.PERF_STRESS_NONE) end
            local slower = r.last > r.first * 1.5 + 20
            return Theme.HexColor(slower and "bad" or "good", ("%.0f → %.0f ms"):format(r.first, r.last))
                .. Theme.HexColor("muted", ("  ·  %+d KB  ·  %+d frames"):format(math.floor(r.mem or 0), r.frames or 0))
        end, { tipFn = function()
            local r = P.lastStress
            return L.PERF_STRESS_LAST, { L.PERF_STRESS_TIP, r and (L.PERF_SLOWEST .. ": " .. r.slow) or nil }
        end })
        local function refresh() form:Refresh() end
        perf:Buttons({
            -- measured on the next frame, apart from the click and the card's refresh
            { L.PERF_SNAPSHOT, function() ns.After(0, function() P.Report(); ns.After(0, refresh) end) end, width = 170, icon = "rotate-ccw", tip = L.PERF_SNAPSHOT_TIP },
            { L.PERF_STRESS, function() P.Stress(3, function() ns.Window.Show("tests"); refresh() end) end, width = 170,
              icon = "timer", tip = L.PERF_STRESS_TIP },
        })
        perf.show = function() return query ~= nil or area == "all" or area == "perf" end
        Suite.areaCards[#Suite.areaCards + 1] = { key = "perf", section = perf, title = L.PERF_SECTION, icon = "timer" }
    end

    for _, key in ipairs(order) do
        local e = guide[key]
        local section = form:Section(key == "start" and L.TESTS_AREA_GENERAL or e.name)
        for _, c in ipairs(byArea[key]) do row(section, c) end
        -- cards may sit in two columns when the window is wide
        section.wide = nil
        local hasImportant = false
        for _, c in ipairs(byArea[key]) do if c.important then hasImportant = true end end
        section.show = function() return query ~= nil or area == "all" or area == key or (area == "important" and hasImportant) end
        Suite.areaCards[#Suite.areaCards + 1] = { key = key, section = section,
            title = key == "start" and L.TESTS_TAB_GENERAL or e.name, icon = e.icon }
    end

    -- tabs: All · one per area
    -- tabs: Most important · All tests · one per area
    local tabs = { { key = "important", title = L.TESTS_TAB_IMPORTANT, icon = "star" }, { key = "all", title = L.TESTS_TAB_ALL } }
    for _, ac in ipairs(Suite.areaCards) do tabs[#tabs + 1] = { key = ac.key, title = ac.title, icon = ac.icon } end
    bar = UI.SubTabs(content, tabs, function(key)
        area = key
        form:Layout()
        refreshTop()
        form.scroll:SetVerticalScroll(0)
    end)
    bar:SetPoint("TOPLEFT", 0, -36)
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -8, -36)
    if bar.SetClipsChildren then bar:SetClipsChildren(true) end
    bar:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then self:Fit(w) end end)
    -- one module test per row, no area tabs (the detailed tests are typed by hand)
    bar:Select("all")
    bar:Hide()
    Suite.tabs = bar

    -- switches follow tests started elsewhere (chat, other pages)
    for _, event in ipairs({ "LG_BLESSINGS", "LG_COOLDOWNS", "LG_MOVERS", "LG_COUNCIL" }) do
        ns.On(event, function()
            if ns.Window.IsShown("tests") then ns.Debounce("test-suite", 0.3, Suite.Refresh) end
        end)
    end

    form:Layout()
    refreshTop()
    page.OnShow = function() form:Refresh(); refreshTop() end
end, { section = "settings", icon = "badge-check", visible = function() return ns.CanTest() end, group = "help" })

---------------------------------------------------------------------------
-- Small popup while a test keeps running: which tests, "Stop tests" (no
-- /reload needed). The cross hides it until every test has ended. It looks
-- once a second only while a test runs (nothing at all otherwise).
---------------------------------------------------------------------------
local Popup = {}
ns.TestPopup = Popup
local frame, ticker

function Popup.Frame() return frame end

function Popup.Running()
    local list = {}
    for _, g in ipairs(ns.Commands or {}) do
        if g.key == "test" then
            for _, c in ipairs(g.commands) do if Suite.IsActive(c) then list[#list + 1] = c end end
        end
    end
    return list
end

local function create()
    frame = UI.Panel(UIParent, "bg", "accent")
    -- head (icon, how many, close) above the steel line; below: the tests and Stop
    frame.lgTitleH = 36
    UI.Float(frame, "DIALOG")
    frame:SetSize(320, 84)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame.stripe = UI.Fill(frame, "accent", "ARTWORK")
    frame.stripe:SetPoint("TOPLEFT"); frame.stripe:SetPoint("BOTTOMLEFT"); frame.stripe:SetWidth(3)
    frame.icon = UI.Icon(frame, "zap", 14, "accent"); frame.icon:SetPoint("LEFT", frame, "TOPLEFT", 14, -18)
    frame.kicker = UI.Text(frame, 11, "accent", nil, nil, true); frame.kicker:SetPoint("LEFT", frame.icon, "RIGHT", 8, 0)
    frame.names = UI.Text(frame, 12, "textDim"); frame.names:SetPoint("LEFT", frame, "BOTTOMLEFT", 14, 24)
    frame.names:SetWidth(180); frame.names:SetWordWrap(false)
    frame.stop = UI.Button(frame, L.TESTPOP_STOP, 104, 24, function()
        local n = Suite.StopAll()
        ns.Print(L.TESTS_STOPPED:format(n))
        Popup.Check()
    end, "x")
    frame.stop:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -12, 24)
    frame.stop.tip = { L.TESTPOP_STOP_TIP }
    UI.CloseX(frame, function() Popup.dismissed = true; frame:Hide() end, 16, -9, -9)
    frame.closeX.tip = L.TESTPOP_HIDE
    ns.Movers.Attach("testPopup", frame)
end

function Popup.Check()
    local list = Popup.Running()
    if #list == 0 then
        Popup.dismissed = nil
        if frame then frame:Hide() end
        if ticker then ticker:Cancel(); ticker = nil end
        return
    end
    if not ticker then ticker = ns.NewTicker("TestSuite.lua:380", 1, function() ns.Safe(Popup.Check) end) end
    if Popup.dismissed then if frame then frame:Hide() end return end
    if not frame then create() end
    local names = {}
    for _, c in ipairs(list) do names[#names + 1] = (c.cmd:gsub("^test%s*", "")) end
    frame.kicker:SetText(ns.Upper(#list == 1 and L.TESTPOP_ONE or L.TESTPOP_N:format(#list)))
    frame.names:SetText(table.concat(names, ", "))
    frame:Show()
end

ns.On("LG_READY", function()
    ns.Movers.Anchor("testPopup", L.TESTPOP_MOVER, { "TOP", "TOP", 0, -64 }, 320, 84, nil, { icon = "zap", placeholder = false, padlock = false,
        preview = function(kit)
            kit:Icon("zap", 12, 9, 13, "accent")
            kit:Rect(32, 13, 90, 5, "accent", 0.85)
            kit:Rect(14, kit.h - 26, 160, 4, "text", 0.8)
            kit:Button(kit.w - 116, kit.h - 36, 104, 24)
        end })
end)

-- /lg test shots (screenshots and pixel record for checking the look)
do
-- /lg test shots: the addon looks at itself in the game. Opens every page of
-- the window (or the popups), takes a lossless screenshot of each and writes a
-- record to the saved data: where the window sat in screen pixels, the scales,
-- and a pixel check of every hairline and rounded-corner piece (pieces whose
-- size is not a whole number of screen pixels come out soft). The screenshots
-- land in the game's Screenshots folder, the record in the saved variables
-- after a /reload – both can then be read without guessing.
local UI = ns.UI
local Shoot = {}
ns.Shoot = Shoot

local running
local WAIT_OPEN, WAIT_SHOT = 0.9, 1.1

local function physPixel()
    local _, ph = GetPhysicalScreenSize()
    return 768 / ph
end

-- a frame's rect in screen pixels (left, top from the top left of the screen, width, height)
local function rectOf(f)
    if not f or not f.GetLeft or not f:GetLeft() then return nil end
    local es = f:GetEffectiveScale()
    local p = physPixel()
    local _, ph = GetPhysicalScreenSize()
    local function P(v) return math.floor(v * es / p * 100 + 0.5) / 100 end
    return { x = P(f:GetLeft()), y = ph - P(f:GetTop()), w = P(f:GetWidth()), h = P(f:GetHeight()) }
end

-- every texture under a frame: the pixel pieces (rounded boxes, hairlines) are
-- checked for whole-pixel sizes
local function audit(root)
    local out = { pieces = 0, soft = 0, examples = {} }
    local p = physPixel()
    local function checkTex(t)
        if not t:IsVisible() or not t:GetLeft() then return end
        if t.lgCov == nil and not (t.GetObjectType and t.lgHair) then return end
        out.pieces = out.pieces + 1
        local es = t:GetEffectiveScale()
        local w, h = t:GetWidth() * es / p, t:GetHeight() * es / p
        local function frac(v) return math.abs(v - math.floor(v + 0.5)) end
        if (w < 3 and frac(w) > 0.02) or (h < 3 and frac(h) > 0.02) then
            out.soft = out.soft + 1
            if #out.examples < 25 then
                local par = t:GetParent()
                out.examples[#out.examples + 1] = ("%s w=%.2f h=%.2f px"):format(
                    tostring(par and par.GetDebugName and par:GetDebugName() or "?"), w, h)
            end
        end
    end
    local seen = {}
    local function walk(f, depth)
        if not f or seen[f] or depth > 40 then return end
        seen[f] = true
        if f.GetRegions then
            for _, r in ipairs({ f:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "Texture" then checkTex(r) end
            end
        end
        if f.GetChildren then
            for _, c in ipairs({ f:GetChildren() }) do
                if c.IsVisible and c:IsVisible() then walk(c, depth + 1) end
            end
        end
    end
    walk(root, 0)
    return out
end

-- the layout check: what a picture alone may hide. Every visible text of the
-- window is checked – cut off ("..."), sticking out of the window or out of the
-- part that clips it, lying over another text – and buttons outside the window.
local function plain(t)
    t = tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "#"):gsub("\n", " ")
    if #t > 34 then t = t:sub(1, 32) .. ".." end
    return t
end
local function box(r)
    if not r.GetLeft then return nil end
    local l, t = r:GetLeft(), r:GetTop()
    local rr = l and (r.GetRight and r:GetRight() or (l + (r:GetWidth() or 0)))
    local b = t and (r.GetBottom and r:GetBottom() or (t - (r:GetHeight() or 0)))
    if not (l and rr and t and b) then return nil end
    local es = r:GetEffectiveScale() or 1
    return { l = l * es, r = rr * es, t = t * es, b = b * es }
end
local function nameOf(r)
    local n = r.GetDebugName and r:GetDebugName() or nil
    if not n or n == "" then n = "?" end
    return (n:gsub("^.*%.", ""))
end
-- the part of a text that is ink: the string inside its region, by its justify
local function inkBox(fs, b)
    local w = math.min(b.r - b.l, (fs:GetStringWidth() or 0) * fs:GetEffectiveScale())
    local h = math.min(b.t - b.b, (fs:GetStringHeight() or 0) * fs:GetEffectiveScale())
    if w <= 0 or h <= 0 then return nil end
    local jh = fs.GetJustifyH and fs:GetJustifyH() or "CENTER"
    local jv = fs.GetJustifyV and fs:GetJustifyV() or "MIDDLE"
    local l = jh == "LEFT" and b.l or (jh == "RIGHT" and b.r - w or (b.l + b.r - w) / 2)
    local t = jv == "TOP" and b.t or (jv == "BOTTOM" and b.b + h or (b.t + b.b + h) / 2)
    return { l = l, r = l + w, t = t, b = t - h }
end
local function cross(a, c) return math.min(a.r, c.r) - math.max(a.l, c.l), math.min(a.t, c.t) - math.max(a.b, c.b) end
function Shoot.Layout(root)
    local out = { texts = 0, buttons = 0, problems = {}, n = 0 }
    local rb = box(root)
    if not rb then out.problems[1] = "window not placed"; out.n = 1; return out end
    local function add(kind, what)
        out.n = out.n + 1
        if #out.problems < 40 then out.problems[#out.problems + 1] = kind .. ": " .. what end
    end
    local inks = {}
    local seen = {}
    local function walk(f, clip, depth)
        if not f or seen[f] or depth > 40 or not (f.IsVisible and f:IsVisible()) then return end
        -- a small preview of another window (settings band): checked in its own step
        if depth > 0 and f.lgPreview then return end
        seen[f] = true
        local fb = box(f)
        -- a scroll frame (or a frame that clips) limits what its children show
        local scroller = f.GetObjectType and f:GetObjectType() == "ScrollFrame"
        if fb and (scroller or (f.DoesClipChildren and f:DoesClipChildren())) then
            -- a list that scrolls cuts its rows on purpose: no "clipped" for those
            clip = { l = math.max(clip.l, fb.l), r = math.min(clip.r, fb.r), t = math.min(clip.t, fb.t), b = math.max(clip.b, fb.b),
                scroll = clip.scroll or scroller }
        end
        if fb and depth > 0 and f.GetObjectType and f:GetObjectType() == "Button" and (fb.r - fb.l) > 4 then
            out.buttons = out.buttons + 1
            local w, h = cross(fb, clip)
            if w > 0 and h > 0 and (fb.l < rb.l - 2 or fb.r > rb.r + 2 or fb.t > rb.t + 2 or fb.b < rb.b - 2) then
                add("button out of window", nameOf(f))
            end
        end
        if f.GetRegions then
            for _, r in ipairs({ f:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "FontString" and r:IsVisible() then
                    local text = r:GetText()
                    if text and text ~= "" and not text:match("^%s+$") then
                        local b = box(r)
                        if not b then add("text without place", plain(text))
                        else
                            local ink = inkBox(r, b)
                            if ink then
                                local w, h = cross(ink, clip)
                                -- scrolled out of sight: not shown, nothing to check
                                if w > 0 and h > 0 then
                                    out.texts = out.texts + 1
                                    if r.IsTruncated and r:IsTruncated() then add("cut off", plain(text)) end
                                    if not clip.scroll and (w < (ink.r - ink.l) - 2 or h < (ink.t - ink.b) - 3) then add("clipped at an edge", plain(text)) end
                                    if ink.l < rb.l - 2 or ink.r > rb.r + 2 or ink.t > rb.t + 2 or ink.b < rb.b - 2 then add("outside the window", plain(text)) end
                                    inks[#inks + 1] = { box = ink, text = text, r = r }
                                end
                            end
                        end
                    end
                end
            end
        end
        if f.GetChildren then for _, c in ipairs({ f:GetChildren() }) do walk(c, clip, depth + 1) end end
    end
    walk(root, rb, 0)
    -- texts on top of each other (not the same text drawn twice for a shadow)
    for i = 1, #inks do
        local a = inks[i]
        for j = i + 1, #inks do
            local c = inks[j]
            if a.text ~= c.text then
                local w, h = cross(a.box, c.box)
                if w > 3 and h > 4 then
                    local function at(b) return ("%d,%d %dx%d"):format(b.l - rb.l, rb.t - b.t, b.r - b.l, b.t - b.b) end
                    add("overlap", plain(a.text) .. " [" .. at(a.box) .. "]  ×  " .. plain(c.text) .. " [" .. at(c.box) .. "]")
                end
            end
        end
    end
    return out
end

-- shot sets of the modules: Shoot.AddSet(key, title, steps()) – a step is
-- { name, page = key, setup(), target() → frame, cleanup(), wait }
Shoot.sets = Shoot.sets or {}
Shoot.setOrder = Shoot.setOrder or {}
function Shoot.AddSet(key, title, steps)
    if not Shoot.sets[key] then Shoot.setOrder[#Shoot.setOrder + 1] = key end
    Shoot.sets[key] = { key = key, title = title, steps = steps }
end
function Shoot.Running() return running ~= nil end
function Shoot.Current() return running end
function Shoot.Last() return ns.db and ns.db.devShots end

local function shownChrome()
    local set = {}
    for f in pairs(UI.chromeFrames or {}) do
        local on = f.IsVisible and f:IsVisible() or (not f.IsVisible and f:IsShown())
        if on then set[f] = true end
    end
    return set
end

-- the popups that can be opened without a group or loot (each in a pcall)
local POPUPS = {
    { "whatsnew", function() ns.WhatsNew.Show("1.3.4") end },
    { "bug", function() ns.Bugs.ShowDialog() end },
    { "idea", function() ns.Features.ShowDialog() end },
    { "notifylog", function() ns.NotifyLog.Show() end },
    { "life", function() ns.LifeWindow.Show() end },
    { "council", function() ns.CouncilWindow.Show() end },
    { "blessassign", function() ns.BlessAssign.Show() end },
    { "readycheck", function() ns.ReadyCheck.Show() end },
    { "setup", function() ns.Setup.Show(true); ns.Setup.Go("modules") end },
    { "setupstep", function() ns.Setup.Show(true); ns.Setup.Go("cds") end },
    { "setupdone", function() ns.Setup.Show(true); ns.Setup.Go("done") end },
}

local function steps(arg)
    local list = {}
    arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local set = Shoot.sets[arg]
    if set then
        local ok, l = pcall(set.steps)
        return ok and l or { { name = arg, error = tostring(l) } }
    end
    local W = ns.Window
    if arg == "" or arg == "pages" or arg == "all" then
        for _, p in ipairs(W.PageList()) do
            if not W.PageVisible or W.PageVisible(p) or p.group then
                list[#list + 1] = { name = "page-" .. p.key, page = p.key }
            end
        end
    end
    if arg == "popups" or arg == "all" then
        for _, pp in ipairs(POPUPS) do list[#list + 1] = { name = "popup-" .. pp[1], popup = pp[2] } end
    end
    if #list == 0 then
        for _, p in ipairs(W.PageList()) do
            if p.key:lower() == arg then list[1] = { name = "page-" .. p.key, page = p.key } end
        end
        for _, pp in ipairs(POPUPS) do
            -- a key that is a page and a popup (council): both pictures
            if pp[1] == arg then list[#list + 1] = { name = "popup-" .. pp[1], popup = pp[2] } end
        end
    end
    return list
end

function Shoot.Run(arg)
    if running then ns.Print("shots: already running"); return end
    if InCombatLockdown() then ns.Print("shots: not in combat"); return end
    -- "small" / "mid": the window at its smallest / a middle size for the pictures
    local size
    arg = (arg or ""):lower()
    if arg:find("small") then size = { 1040, 680 } elseif arg:find("mid") then size = { 1280, 800 } end
    arg = arg:gsub("small", ""):gsub("mid", "")
    local list = steps(arg)
    if #list == 0 then ns.Print("shots: nothing to take (pages, popups, all or a page key)"); return end
    local oldFormat, oldQuality = GetCVar("screenshotFormat"), GetCVar("screenshotQuality")
    SetCVar("screenshotFormat", "png")
    if GetCVar("screenshotFormat") ~= "png" then SetCVar("screenshotFormat", "tga") end
    SetCVar("screenshotQuality", "10")
    local pw, ph = GetPhysicalScreenSize()
    local rec = {
        at = date("%Y-%m-%d %H:%M:%S"), format = GetCVar("screenshotFormat"),
        physW = pw, physH = ph, uiScale = UIParent:GetScale(),
        windowScale = ns.db and ns.db.theme and ns.db.theme.windowScale,
        steps = {},
    }
    rec.set = arg ~= "" and arg or "pages"
    running = rec
    ns.Print(("shots: %d pictures, about %d s – please do not move the mouse over the window"):format(#list, math.ceil(#list * (WAIT_OPEN + WAIT_SHOT))))
    if size and not ns.Window.Frame() then pcall(ns.Window.Show) end
    local win = ns.Window.Frame()
    local oldW, oldH
    if size and win then
        oldW, oldH = win:GetSize()
        win:SetSize(size[1], size[2])
        rec.size = size[1] .. "x" .. size[2]
    end
    local i = 0
    local before
    local function finish()
        if oldW and win then win:SetSize(oldW, oldH) end
        SetCVar("screenshotFormat", oldFormat)
        SetCVar("screenshotQuality", oldQuality)
        if ns.db then ns.db.devShots = rec end
        rec.current = nil
        if list.done then pcall(list.done) end
        running = nil
        ns.Fire("LG_SHOTS")
        ns.Print(("shots: done – %d layout problems – /reload so the record is saved"):format(rec.problems or 0))
    end
    local nextStep
    local function shoot(st)
        local target
        if st.target then local ok, t = pcall(st.target); target = ok and t or nil end
        if target then
        elseif st.page then target = ns.Window.Frame()
        else
            -- the biggest new window – never the running-tests strip (it shows up during the shots)
            local strip, best = ns.TestPopup.Frame(), 0
            for f in pairs(shownChrome()) do
                if not before[f] and f ~= strip then
                    local a = (f:GetWidth() or 0) * (f:GetHeight() or 0)
                    if a > best then target, best = f, a end
                end
            end
        end
        local r = { name = st.name, time = date("%H%M%S"), rect = rectOf(target) }
        if target then
            local ok, a = pcall(audit, target)
            r.audit = ok and a or { error = tostring(a) }
            r.scale = target:GetEffectiveScale()
            local ok2, lay = pcall(Shoot.Layout, target)
            r.layout = ok2 and lay or { n = 1, problems = { "check failed: " .. tostring(lay) } }
            rec.problems = (rec.problems or 0) + (r.layout.n or 0)
        else
            r.error = "no window found"
        end
        rec.steps[#rec.steps + 1] = r
        if Screenshot then Screenshot() end
        ns.After(WAIT_SHOT, function()
            if st.cleanup then pcall(st.cleanup) end
            if st.popup or st.closeNew then
                local strip = ns.TestPopup.Frame()
                for f in pairs(shownChrome()) do if not before[f] and f ~= strip then if f.lgClose then f.lgClose() else f:Hide() end end end
            end
            nextStep()
        end)
    end
    function nextStep()
        i = i + 1
        local st = list[i]
        if not st then finish(); return end
        before = shownChrome()
        local ok, err = true, nil
        if st.error then
            rec.steps[#rec.steps + 1] = { name = st.name, error = st.error }
            nextStep()
            return
        end
        if st.page then
            ok, err = pcall(ns.Window.Show, st.page)
            if ok and st.setup then ok, err = pcall(st.setup) end
        elseif st.setup then
            if not st.keepWindow and ns.Window.Frame() and ns.Window.Frame():IsShown() then pcall(ns.Window.Close) end
            ok, err = pcall(st.setup)
        else
            if ns.Window.Frame() and ns.Window.Frame():IsShown() then pcall(ns.Window.Close) end
            ok, err = pcall(st.popup)
        end
        if not ok then
            rec.steps[#rec.steps + 1] = { name = st.name, error = tostring(err) }
            nextStep()
            return
        end
        rec.current = st.name
        ns.Fire("LG_SHOTS")
        ns.After(st.wait or WAIT_OPEN, function() shoot(st) end)
    end
    nextStep()
end
end
