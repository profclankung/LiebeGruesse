-- Page "Patch notes": the whole changelog, one folding card per version
-- (newest open). Head: version, "Latest", the kind of update and how much is
-- new / changed / fixed. Inside, by section: new things and changes with a
-- short title (area in the accent colour) and a line describing them, fixes
-- as one line each. The page search opens matching versions.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local WN = ns.WhatsNew

local PN = {}
ns.PatchNotes = PN

-- measures of a card (pixels at scale 1)
local HEAD_H = 44      -- the head of a card (version, kind, counts)
local SEC_X = 12       -- section headings from the card's left edge
local ENTRY_X = 18     -- new / changed entries
local DOT_X = 16       -- the dot of a fix; its text at DOT_X + 12
local CARD_GAP = 14    -- between two cards
local BOTTOM = 16      -- room under the last line of an open card
local MARGIN = 20      -- room left and right of the cards (they fill the page's width)

-- an entry's area -> the page it opens on click (areas without a page: none)
local PAGE_OF = { reminders = "reminders", qol = "qol", cd = "cooldowns", cooldowns = "cooldowns", bless = "blessings",
    blessings = "blessings", lc = "lootcouncil", council = "lootcouncil", runs = "runs", macros = "macros",
    notify = "notifications", toast = "notifications", crafts = "professions", prof = "professions", professions = "professions",
    roster = "roster", feed = "feed", stats = "stats", life = "stats", achievements = "achievements", community = "community",
    tooltip = "tooltips", tooltips = "tooltips", settings = "settings", greet = "greet", versions = "versions", attune = "attune" }

-- unseen versions: a dot at "Patch notes" in the sidebar until the page was opened
function PN.Latest() return ns.CHANGELOG and ns.CHANGELOG[1] and ns.CHANGELOG[1].v or nil end
function PN.Unseen()
    local latest = PN.Latest()
    return latest ~= nil and WN.Settings().patchSeen ~= latest
end

-- the three parts of a version: what is new, what changed, what was fixed
local SECTIONS = {
    { key = "new", label = "PN_SEC_NEW", color = "good", tags = { feat = true } },
    { key = "changed", label = "PN_SEC_CHANGED", color = "accent", tags = { change = true, perf = true, style = true, docs = true } },
    { key = "fixed", label = "PN_SEC_FIXED", color = "warn", tags = { fix = true } },
}
local function sectionOf(tag)
    for _, sec in ipairs(SECTIONS) do if sec.tags[tag or ""] then return sec.key end end
    return "changed"
end
-- "Small update" / "Feature update" / "Big update" (from the version number
-- against the one before it)
local function kind(i)
    local list = ns.CHANGELOG or {}
    local a, b = list[i] and list[i].v, list[i + 1] and list[i + 1].v
    if not (a and b) then return L.PN_KIND_FEATURE end
    local A = { a:match("^(%d+)%.(%d+)") }
    local B = { b:match("^(%d+)%.(%d+)") }
    if A[1] ~= B[1] then return L.PN_KIND_BIG end
    if A[2] ~= B[2] then return L.PN_KIND_FEATURE end
    return L.PN_KIND_SMALL
end
local function counts(i, e)
    local n = {}
    for _, line in ipairs(e) do
        local key = sectionOf((WN.Parse(line)))
        n[key] = (n[key] or 0) + 1
    end
    local parts = { kind(i) }
    for _, sec in ipairs(SECTIONS) do
        if n[sec.key] then parts[#parts + 1] = L[sec.label] .. ": " .. n[sec.key] end
    end
    return table.concat(parts, "     ")
end
-- a line: area, short title and the description after the first " – "
local function split(line)
    local tag, scope, rest = WN.Parse(line)
    rest = (rest or line):gsub("^%l", string.upper)
    local title, desc = rest:match("^(.-)%s+–%s+(.+)$")
    if desc then desc = desc:gsub("^%l", string.upper) end
    return tag, WN.Area(scope), title or rest, desc, scope and PAGE_OF[scope:lower()] or nil
end

local function lineText(line, q)
    local tag, scope, rest = WN.Parse(line)
    rest = (rest or line):gsub("^%l", string.upper)
    local area = WN.Area(scope)
    if q then rest = ns.Highlight(rest, q); area = area and ns.Highlight(area, q) end
    return tag, (area and (Theme.HexColor("accent", area) .. Theme.HexColor("muted", "  –  ")) or "") .. rest
end

UI.AddPage("patchnotes", L.PAGE_PATCHNOTES, 2, function(content, page)
    page.head = L.HEAD_PATCHNOTES
    local scroll, body = UI.ScrollArea(content)
    scroll:SetPoint("TOPLEFT", 0, -40)
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    -- top row: hint in the middle, a small box "what's new after updates" on the right
    local hint = UI.Text(content, 11, "textDim", "CENTER")
    hint:SetText(L.PN_HINT)
    hint:SetWordWrap(false)
    local check = CreateFrame("Button", nil, content)
    check:SetHeight(16)
    check:SetPoint("TOPRIGHT", -16, -8)
    check.box = UI.Panel(check, "input", "border")
    check.box:SetSize(10, 10)
    check.box:SetPoint("LEFT", 0, 0)
    check.tick = UI.Fill(check.box, "accent", "ARTWORK")
    check.tick:SetPoint("TOPLEFT", 2, -2); check.tick:SetPoint("BOTTOMRIGHT", -2, 2)
    check.label = UI.Text(check, 10, "textDim", "LEFT")
    check.label:SetPoint("LEFT", check.box, "RIGHT", 6, 0)
    check.label:SetText(L.WN_SETTING)
    -- the hint stays centred on the page and never runs into the box (narrow window: shortened);
    -- measured again when the font size changes
    local function fitCheck()
        check:SetWidth(16 + math.max(20, check.label:GetStringWidth() or 100))
        hint:SetPoint("TOPLEFT", check:GetWidth() + 28, -10)
        hint:SetPoint("TOPRIGHT", -(check:GetWidth() + 28), -10)
    end
    fitCheck()
    Theme.OnApply(fitCheck)
    function check:Refresh() self.tick:SetShown(WN.Settings().whatsNew and true or false) end
    check:SetScript("OnClick", function(self)
        WN.Settings().whatsNew = not WN.Settings().whatsNew
        self:Refresh()
    end)
    check:SetScript("OnEnter", function(self)
        self.label:SetTextColor(Theme.Color("text"))
        UI.Tooltip(self, L.WN_SETTING, { L.WN_SETTING_TIP })
    end)
    check:SetScript("OnLeave", function(self) self.label:SetTextColor(Theme.Color("textDim")); GameTooltip:Hide() end)
    check:Refresh()

    local cards, query = {}, nil

    local function card(i, e)
        local c = cards[i]
        if c then return c end
        c = UI.Panel(body, "panel", "borderDim")
        c.e = e
        c.open = (i == 1)
        c.lines = {}
        local head = CreateFrame("Button", nil, c)
        head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
        head:SetHeight(HEAD_H)
        head.hover = UI.Fill(head, "hover", "BACKGROUND")
        head.hover:SetAllPoints(); head.hover:Hide()
        head:SetScript("OnEnter", function(self) self.hover:Show() end)
        head:SetScript("OnLeave", function(self) self.hover:Hide() end)
        head:SetScript("OnClick", function() c.open = not c.open; PN.Layout() end)
        -- every card: accent bar along its whole left edge
        c.bar = UI.Fill(c, "accent", "OVERLAY")
        c.bar:SetPoint("TOPLEFT"); c.bar:SetPoint("BOTTOMLEFT"); c.bar:SetWidth(2)
        head.icon = UI.Icon(head, "scroll-text", 12, "muted")
        head.icon:SetPoint("LEFT", 18, 0)
        head.title = UI.Text(head, 12, "text", "LEFT", nil, true)
        head.title:SetPoint("TOPLEFT", 43, -10)
        head.title:SetText(L.PN_VERSION:format(e.v))
        head.latest = UI.Text(head, 9, "accent", "LEFT", nil, true)
        head.latest:SetPoint("LEFT", head.title, "RIGHT", 10, 0)
        head.latest:SetText(i == 1 and L.PN_LATEST or "")
        head.sub = UI.Text(head, 9, "muted", "LEFT")
        head.sub:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -3)
        head.sub:SetText(counts(i, e) .. (e.d ~= "" and ("     " .. e.d) or ""))
        -- arrow: down while closed, up while open (the same icon turned)
        head.chevron = UI.Icon(head, "chevron-down", 10, "muted")
        head.chevron:SetPoint("RIGHT", -20, 0)
        -- narrow window: the lines are shortened before the arrow
        head.sub:SetPoint("RIGHT", head.chevron, "LEFT", -10, 0)
        head.sub:SetWordWrap(false)
        head.sub:SetJustifyH("LEFT")
        head.line = UI.Fill(c, "borderDim", "ARTWORK")
        head.line:SetHeight(1)
        head.line:SetPoint("TOPLEFT", 0, -HEAD_H); head.line:SetPoint("TOPRIGHT", 0, -HEAD_H)
        c.head = head
        cards[i] = c
        return c
    end

    -- a section heading: a badge in the section's colour (NEW green, CHANGED
    -- accent, FIXED orange) with how many, a thin line under it across the card
    local function secRow(c, k)
        c.secs = c.secs or {}
        local r = c.secs[k]
        if r then return r end
        r = CreateFrame("Frame", nil, c)
        r.badge = CreateFrame("Frame", nil, r)
        UI.Round(r.badge, 3)
        r.badge:SetPoint("TOPLEFT", 0, 0)
        r.badge:SetHeight(16)
        r.text = UI.Text(r.badge, 9, "text", "CENTER", nil, true)
        r.text:SetPoint("CENTER", 0, 0)
        -- paints the badge: label, count and colour
        function r:Set(label, n, color)
            self.text:SetText(n and (label .. "  " .. n) or label)
            local cr, cg, cb = Theme.Color(color)
            self.badge:SetBackdropColor(cr, cg, cb, 0.14)
            self.badge:SetBackdropBorderColor(cr, cg, cb, 0.55)
            self.text:SetTextColor(cr, cg, cb)
            self.badge:SetWidth(math.ceil((self.text:GetStringWidth() or 30) + 14))
        end
        r.line = UI.Fill(r, "borderDim", "ARTWORK")
        r.line:SetHeight(1)
        r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
        c.secs[k] = r
        return r
    end
    -- an entry: "Area - Title" (area in the accent colour) and a small
    -- description below; fixes: a dot and one line "Area: what was fixed"
    local function lineRow(c, k)
        local r = c.lines[k]
        if r then return r end
        r = CreateFrame("Button", nil, c)
        r.hover = UI.Fill(r, "hover", "BACKGROUND")
        r.hover:SetPoint("TOPLEFT", -8, 3); r.hover:SetPoint("BOTTOMRIGHT", 8, -3)
        r.hover:Hide()
        r:SetScript("OnEnter", function(self)
            if not self.pageKey then return end
            self.hover:Show()
            UI.Tooltip(self, self.titleText or "", { Theme.HexColor("muted", L.PN_GO) })
        end)
        r:SetScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self) if self.pageKey then ns.Window.Show(self.pageKey) end end)
        r.dot = UI.Fill(r, "muted", "ARTWORK")
        r.dot:SetSize(3, 3)
        r.title = UI.Text(r, 11, "text", "LEFT")
        r.title:SetWordWrap(true)
        r.title:SetJustifyH("LEFT")
        r.desc = UI.Text(r, 9, "muted", "LEFT")
        r.desc:SetWordWrap(true)
        r.desc:SetJustifyH("LEFT")
        c.lines[k] = r
        return r
    end

    -- lines of a version that match the search (all without a search)
    local function matches(e, q)
        if not q then return #e end
        local n = 0
        for _, line in ipairs(e) do if ns.SearchMatch(line .. " " .. (WN.Area(select(2, WN.Parse(line))) or ""), q) then n = n + 1 end end
        if ns.SearchMatch(e.v, q) then n = math.max(n, 1) end
        return n
    end

    function PN.Layout()
        -- the cards follow the page's width (window size and scale)
        local w = math.max(260, (scroll:GetWidth() or 800) - 14 - MARGIN * 2)
        local x0 = MARGIN
        local y = 0
        for i, e in ipairs(ns.CHANGELOG or {}) do
            local hits = matches(e, query)
            local c = (hits > 0 or cards[i]) and card(i, e) or nil
            if c then
                c:SetShown(hits > 0)
                if hits > 0 then
                    local open = c.open or (query ~= nil)
                    c.head.chevron:SetRotation(open and math.pi or 0)
                    c.head.title:SetText(query and ns.Highlight(L.PN_VERSION:format(e.v), query) or L.PN_VERSION:format(e.v))
                    local h = HEAD_H
                    local k, ks, lastGap = 0, 0, 0
                    if open then
                        h = h + 18
                        local inner = w - SEC_X * 2
                        local function isHit(line, area)
                            return not query or ns.SearchMatch(line .. " " .. (area or ""), query) or ns.SearchMatch(e.v, query)
                        end
                        for _, sec in ipairs(SECTIONS) do
                            local first = true
                            -- how many entries the section shows (on its badge)
                            local n = 0
                            for _, line in ipairs(e) do
                                local tag, area = split(line)
                                if sectionOf(tag) == sec.key and isHit(line, area) then n = n + 1 end
                            end
                            for _, line in ipairs(e) do
                                local tag, area, title, desc, pageKey = split(line)
                                if sectionOf(tag) == sec.key and isHit(line, area) then
                                    if first then
                                        first = false
                                        ks = ks + 1
                                        local sr = secRow(c, ks)
                                        sr:Set(ns.Upper(L[sec.label]), n, sec.color)
                                        sr:ClearAllPoints()
                                        sr:SetPoint("TOPLEFT", c, "TOPLEFT", SEC_X, -h)
                                        sr:SetSize(inner, 22)
                                        sr:Show()
                                        h = h + 22 + 12
                                    end
                                    k = k + 1
                                    local r = lineRow(c, k)
                                    if query then title = ns.Highlight(title, query); desc = desc and ns.Highlight(desc, query) end
                                    local areaShown = area and (query and ns.Highlight(area, query) or area) or nil
                                    r.pageKey = (pageKey and ns.Window.Page and ns.Window.Page(pageKey)) and pageKey or nil
                                    r.titleText = title
                                    local fix = sec.key == "fixed"
                                    r.dot:SetShown(fix)
                                    r.dot:ClearAllPoints()
                                    r.dot:SetPoint("TOPLEFT", 0, -5)
                                    -- the row starts at the dot (fixes) or the title (new / changed)
                                    local rowX = fix and DOT_X or ENTRY_X
                                    local x = fix and 12 or 0
                                    local rowW = w - rowX - SEC_X
                                    r.title:ClearAllPoints()
                                    r.title:SetPoint("TOPLEFT", x, 0)
                                    r.title:SetWidth(rowW - x)
                                    if fix then
                                        -- one line in one colour: "Area: what was fixed"
                                        local text = title .. (desc and (" – " .. desc) or "")
                                        Theme.SetFont(r.title, Theme.Font(), Theme.FontSize(10), "")
                                        r.title:SetText((areaShown and (areaShown .. ": ") or "") .. text)
                                        r.title:SetTextColor(Theme.Color("textDim"))
                                        r.desc:Hide()
                                    else
                                        -- "Area - Title": the area in the accent colour, the title bright and bold
                                        Theme.SetFont(r.title, Theme.Font(true), Theme.FontSize(11), "")
                                        r.title:SetText((areaShown and (Theme.HexColor("accent", areaShown) .. Theme.HexColor("text", " - ")) or "") .. title)
                                        r.title:SetTextColor(Theme.Color("text"))
                                        r.desc:SetShown(desc ~= nil)
                                        r.desc:SetText(desc or "")
                                        r.desc:ClearAllPoints()
                                        r.desc:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2)
                                        r.desc:SetWidth(rowW - x)
                                    end
                                    local th = math.max(12, r.title:GetStringHeight() or 12)
                                    if not fix and desc then th = th + 2 + math.max(10, r.desc:GetStringHeight() or 10) end
                                    r:ClearAllPoints()
                                    r:SetPoint("TOPLEFT", c, "TOPLEFT", rowX, -h)
                                    r:SetSize(rowW, th)
                                    r:Show()
                                    lastGap = fix and 6 or 10
                                    h = h + th + lastGap
                                end
                            end
                            -- room before the next section
                            if not first then h = h + 14 end
                        end
                        -- the last section's room becomes the card's bottom room
                        if k > 0 then h = h - 14 - lastGap end
                        h = h + BOTTOM
                    end
                    for j = ks + 1, #(c.secs or {}) do c.secs[j]:Hide() end
                    for j = k + 1, #c.lines do c.lines[j]:Hide() end
                    c.head.line:SetShown(open)
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", body, "TOPLEFT", x0, -y)
                    c:SetSize(w, h)
                    y = y + h + CARD_GAP
                end
            end
        end
        body:SetHeight(math.max(1, y))
        scroll.UpdateBar()
        return y
    end

    page.Search = function(q)
        q = (q or ""):gsub("^%s+", ""):gsub("%s+$", "")
        query = q ~= "" and q or nil
        PN.Layout()
        local n = 0
        for _, e in ipairs(ns.CHANGELOG or {}) do if query then n = n + matches(e, query) end end
        scroll:SetVerticalScroll(0)
        scroll.UpdateBar()
        return n
    end
    page.searchHint = L.PN_SEARCH

    scroll:HookScript("OnSizeChanged", function() ns.Debounce("lg-patchnotes", 0.05, PN.Layout) end)
    page.OnShow = function()
        check:Refresh()
        PN.Layout()
        ns.After(0, PN.Layout)   -- string heights are final one frame later
        if PN.Unseen() then
            WN.Settings().patchSeen = PN.Latest()
            if ns.Window.BuildNav then ns.Window.BuildNav() end
        end
    end
end, { section = "top", icon = "scroll-text", badge = function() return PN.Unseen() and "dot" or nil end })
