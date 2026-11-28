-- Page "Patch notes": the whole changelog, one folding card per version
-- (newest open), every line with its tag badge (New / Changed / Speed / Look)
-- and the area in the accent colour. The page search opens matching versions.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local WN = ns.WhatsNew

local PN = {}
ns.PatchNotes = PN

local HEAD_H, LINE_GAP, PAD = 54, 10, 18

-- unseen versions: a dot at "Patch notes" in the sidebar until the page was opened
function PN.Latest() return ns.CHANGELOG and ns.CHANGELOG[1] and ns.CHANGELOG[1].v or nil end
function PN.Unseen()
    local latest = PN.Latest()
    return latest ~= nil and WN.Settings().patchSeen ~= latest
end

-- counts per tag of one version: "New 3 · Changed 2"
local ORDER = { "feat", "change", "perf", "style", "docs", "fix" }
local function counts(e)
    local n = {}
    for _, line in ipairs(e) do
        local tag = WN.Parse(line)
        if tag then n[tag] = (n[tag] or 0) + 1 end
    end
    local parts = {}
    for _, tag in ipairs(ORDER) do
        if n[tag] then parts[#parts + 1] = L[WN.TAGS[tag][1]] .. ": " .. n[tag] end
    end
    return table.concat(parts, "     ")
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
    scroll:SetPoint("TOPLEFT", 0, -36)
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    -- top row: hint in the middle, the "what's new after updates" switch on the right
    local hint = UI.Text(content, 13, "textDim", "CENTER")
    hint:SetPoint("TOPLEFT", 0, -6)
    hint:SetPoint("TOPRIGHT", -260, -6)
    hint:SetText(L.PN_HINT)
    local check = UI.Check(content, L.WN_SETTING, function() return WN.Settings().whatsNew end,
        function(v) WN.Settings().whatsNew = v end, L.WN_SETTING_TIP)
    check:SetPoint("TOPRIGHT", -12, -2)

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
        -- open card: accent bar on the left of its head
        head.bar = UI.Fill(head, "accent", "ARTWORK")
        head.bar:SetPoint("TOPLEFT"); head.bar:SetPoint("BOTTOMLEFT"); head.bar:SetWidth(2)
        head.icon = UI.Icon(head, "scroll-text", 16, "textDim")
        head.icon:SetPoint("LEFT", 18, 0)
        head.title = UI.Text(head, 15, "text", "LEFT", nil, true)
        head.title:SetPoint("TOPLEFT", 48, -11)
        head.title:SetText(L.PN_VERSION:format(e.v))
        head.latest = UI.Text(head, 11, "accent", "LEFT", nil, true)
        head.latest:SetPoint("LEFT", head.title, "RIGHT", 8, 0)
        head.latest:SetText(i == 1 and L.PN_LATEST or "")
        head.sub = UI.Text(head, 11, "muted", "LEFT")
        head.sub:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -4)
        head.sub:SetText((e.d ~= "" and (e.d .. "     ") or "") .. counts(e))
        head.chevron = UI.Icon(head, "chevron-down", 12, "muted")
        head.chevron:SetPoint("RIGHT", -18, 0)
        head.line = UI.Fill(c, "borderDim", "ARTWORK")
        head.line:SetHeight(1)
        head.line:SetPoint("TOPLEFT", 0, -HEAD_H); head.line:SetPoint("TOPRIGHT", 0, -HEAD_H)
        c.head = head
        cards[i] = c
        return c
    end

    local function lineRow(c, k)
        local r = c.lines[k]
        if r then return r end
        r = CreateFrame("Frame", nil, c)
        r.badge = WN.Badge(r)
        r.badge:SetPoint("TOPLEFT", 0, -1)
        r.dot = UI.Fill(r, "muted", "ARTWORK")
        r.dot:SetSize(5, 5)
        r.dot:SetPoint("TOPLEFT", 4, -6)
        r.text = UI.Text(r, 13, "text")
        r.text:SetWordWrap(true)
        r.text:SetJustifyH("LEFT")
        r.text:SetPoint("TOPLEFT", WN.BADGE_W + 12, 0)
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
        local w = math.max(300, (scroll:GetWidth() or 800) - 14)
        local y = 0
        for i, e in ipairs(ns.CHANGELOG or {}) do
            local hits = matches(e, query)
            local c = (hits > 0 or cards[i]) and card(i, e) or nil
            if c then
                c:SetShown(hits > 0)
                if hits > 0 then
                    local open = c.open or (query ~= nil)
                    c.head.bar:SetShown(open)
                    Theme.SetIcon(c.head.chevron, open and "chevron-down" or "chevron-right")
                    c.head.title:SetText(query and ns.Highlight(L.PN_VERSION:format(e.v), query) or L.PN_VERSION:format(e.v))
                    local h = HEAD_H
                    local k = 0
                    if open then
                        h = h + 14
                        for _, line in ipairs(e) do
                            if not query or ns.SearchMatch(line .. " " .. (WN.Area(select(2, WN.Parse(line))) or ""), query) or ns.SearchMatch(e.v, query) then
                                k = k + 1
                                local r = lineRow(c, k)
                                local tag, text = lineText(line, query)
                                if tag then WN.PaintBadge(r.badge, tag) end
                                r.badge:SetShown(tag ~= nil)
                                r.dot:SetShown(tag == nil)
                                r.text:SetWidth(w - PAD * 2 - WN.BADGE_W - 12)
                                r.text:SetText(text)
                                local th = math.max(16, r.text:GetStringHeight() or 16)
                                r:ClearAllPoints()
                                r:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -h)
                                r:SetSize(w - PAD * 2, th)
                                r:Show()
                                h = h + th + LINE_GAP
                            end
                        end
                        h = h + 6
                    end
                    for j = k + 1, #c.lines do c.lines[j]:Hide() end
                    c.head.line:SetShown(open)
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
                    c:SetSize(w, h)
                    y = y + h + 10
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
