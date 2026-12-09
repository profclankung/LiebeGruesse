-- Page "Patch notes": the whole changelog, one card per version, newest first.
-- A card's head: the scroll icon, "Liebe Grüße x" with Latest / Installed,
-- below the date and how much is new / changed / fixed. Open, the points
-- follow grouped by kind: new ones with title and line, changed and fixed
-- ones as bullet lines. A point with a page opens it on click. The page
-- search opens matching versions. A switch over the cards turns the sidebar
-- dot for unseen versions on or off.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local WN = ns.WhatsNew

local PN = {}
ns.PatchNotes = PN

-- measures (mockup px x 0.8)
local HEAD_H = 53      -- the head of a card, open or closed
local PAD_X = 14       -- left and right inside a card
local BODY_T, BODY_B = 10, 13
local ITEM_GAP = 8     -- between two points
local CAP_H = 18       -- a kind's caption with its line
local CARD_GAP = 11    -- between two cards
local TOP_H = 18       -- the switch row over the cards

local CARD = { 0.114, 0.106, 0.102 }   -- #1d1b1a
local EDGE = { 0.188, 0.173, 0.165 }   -- #302c2a
local MUTED = { 0.667, 0.651, 0.639 }  -- #aaa6a3
local CAPC = { 0.725, 0.714, 0.702 }   -- #b9b6b3
local CHEV = { 0.604, 0.588, 0.576 }   -- #9a9693

-- an entry's area -> the page it opens on click (areas without a page: none)
local PAGE_OF = { qol = "qol", cd = "cooldowns", cooldowns = "cooldowns", bless = "blessings",
    blessings = "blessings", lc = "council", council = "council", runs = "runs", macros = "macros",
    notify = "notifications", toast = "notifications", crafts = "professions", prof = "professions", professions = "professions",
    roster = "roster", feed = "feed", stats = "stats", life = "stats", achievements = "achievements", community = "community",
    tooltip = "tooltips", tooltips = "tooltips", settings = "settings", greet = "greet", versions = "versions", attune = "attune",
    attunements = "attune" }

-- unseen versions: a dot at "Patch notes" in the sidebar until the page was opened
function PN.Latest() return ns.CHANGELOG and ns.CHANGELOG[1] and ns.CHANGELOG[1].v or nil end
function PN.Unseen()
    local latest = PN.Latest()
    local s = WN.Settings()
    return latest ~= nil and s.patchDot ~= false and s.patchSeen ~= latest
end

local function hex(c) return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end

UI.AddPage("patchnotes", L.PAGE_PATCHNOTES, 2, function(content, page)
    page.head = L.HEAD_PATCHNOTES

    -- the switch "Dot on new versions", right over the cards
    local top = CreateFrame("Frame", nil, content)
    top:SetPoint("TOPLEFT", 0, -8); top:SetPoint("TOPRIGHT", -8, -8)
    top:SetHeight(TOP_H)
    top.label = UI.Text(top, 11, "text", "RIGHT", nil, true)
    top.label:SetPoint("RIGHT", 0, 0)
    top.label:SetText(L.PN_DOT)
    top.toggle = UI.Toggle(top, function() return WN.Settings().patchDot ~= false end, function(v)
        WN.Settings().patchDot = v and true or false
        if ns.Window.BuildNav then ns.Window.BuildNav() end
    end)
    top.toggle:SetPoint("RIGHT", top.label, "LEFT", -8, 0)

    local scroll, body = UI.ScrollArea(content)
    scroll:SetPoint("TOPLEFT", 0, -(8 + TOP_H + 11))
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    local cards, query = {}, nil

    local function card(i, e)
        local c = cards[i]
        if c then return c end
        c = CreateFrame("Frame", nil, body, "BackdropTemplate")
        UI.Round(c, 3)
        c:SetBackdropColor(CARD[1], CARD[2], CARD[3], 1)
        c:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], 1)
        c.e, c.i = e, i
        c.items, c.caps = {}, {}
        local head = CreateFrame("Button", nil, c)
        head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
        head:SetHeight(HEAD_H)
        head:SetScript("OnClick", function() PN.Toggle(c.i) end)
        head.hover = head:CreateTexture(nil, "BACKGROUND")
        head.hover:SetColorTexture(1, 1, 1, 0.03)
        head.hover:SetPoint("TOPLEFT", 1, -1); head.hover:SetPoint("BOTTOMRIGHT", -1, 0)
        head.hover:Hide()
        head:SetScript("OnEnter", function(self) self.hover:Show() end)
        head:SetScript("OnLeave", function(self) self.hover:Hide() end)
        -- open: a 3 px accent edge on the left of the head and a line under it
        head.bar = UI.Fill(head, "accent", "ARTWORK")
        head.bar:SetPoint("TOPLEFT", 1, -1); head.bar:SetPoint("BOTTOMLEFT", 1, 0)
        head.bar:SetWidth(2)
        head.line = head:CreateTexture(nil, "ARTWORK")
        head.line:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 1)
        head.line:SetPoint("BOTTOMLEFT", 1, 0); head.line:SetPoint("BOTTOMRIGHT", -1, 0)
        ns.UI.Hair(head.line)
        head.icon = UI.Icon(head, "scroll-text", 14, "text")
        head.icon:SetPoint("LEFT", PAD_X, 0)
        head.title = UI.Text(head, 14, "text", "LEFT", nil, true)
        head.title:SetPoint("BOTTOMLEFT", head, "LEFT", PAD_X + 14 + 11, 1)
        head.tag = UI.Text(head, 11, "accent", "LEFT", nil, true)
        head.tag:SetPoint("LEFT", head.title, "RIGHT", 5, 0)
        head.sub = UI.Text(head, 10, "text", "LEFT")
        head.sub:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
        head.sub:SetPoint("TOPLEFT", head, "LEFT", PAD_X + 14 + 11, -2)
        head.sub:SetWordWrap(false)
        head.chevron = UI.Icon(head, "chevron-down", 13, "text")
        head.chevron:SetVertexColor(CHEV[1], CHEV[2], CHEV[3])
        head.chevron:SetPoint("RIGHT", -PAD_X, 0)
        head.sub:SetPoint("RIGHT", head.chevron, "LEFT", -11, 0)
        c.head = head
        cards[i] = c
        return c
    end

    -- a kind's caption: small letters over a thin line
    local function caption(c, k)
        local cap = c.caps[k]
        if cap then return cap end
        cap = CreateFrame("Frame", nil, c)
        cap:SetHeight(CAP_H)
        cap.text = UI.Text(cap, 10, "text", "LEFT", nil, true)
        cap.text:SetTextColor(CAPC[1], CAPC[2], CAPC[3])
        cap.text:SetPoint("TOPLEFT", 0, 0)
        cap.line = cap:CreateTexture(nil, "ARTWORK")
        cap.line:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 1)
        cap.line:SetPoint("BOTTOMLEFT"); cap.line:SetPoint("BOTTOMRIGHT")
        ns.UI.Hair(cap.line)
        c.caps[k] = cap
        return cap
    end

    -- a point: new ones as title and line, the others as a bullet line
    local function item(c, n)
        local p = c.items[n]
        if p then return p end
        p = CreateFrame("Button", nil, c)
        p.title = UI.Text(p, 12, "text", "LEFT", nil, true)
        p.desc = UI.Text(p, 11, "text", "LEFT")
        p.desc:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
        p.bullet = UI.Text(p, 12, "accent", "LEFT", nil, true)
        p.bullet:SetText("•")
        p.line = UI.Text(p, 12, "text", "LEFT")
        for _, t in ipairs({ p.title, p.desc, p.line }) do t:SetWordWrap(true) end
        p:SetScript("OnEnter", function(self)
            if not self.pageKey then return end
            self.title:SetAlpha(0.8); self.line:SetAlpha(0.8)
            UI.Tooltip(self, self.titleText or "", { Theme.HexColor("muted", L.PN_GO) })
        end)
        p:SetScript("OnLeave", function(self) self.title:SetAlpha(1); self.line:SetAlpha(1); GameTooltip:Hide() end)
        p:SetScript("OnClick", function(self) if self.pageKey then ns.Window.Show(self.pageKey) end end)
        c.items[n] = p
        return p
    end

    local function paint(p, kind, line, w)
        local _, area, title, desc, scope = WN.Split(line)
        local key = scope and PAGE_OF[scope:lower()]
        p.pageKey = (key and ns.Window.Page and ns.Window.Page(key)) and key or nil
        p.titleText = area and (area .. ": " .. title) or title
        local q = query
        local function hl(s) return (q and s) and ns.Highlight(s, q) or s end
        if kind == "new" then
            p.bullet:Hide(); p.line:Hide(); p.title:Show(); p.desc:SetShown(desc ~= nil)
            p.title:ClearAllPoints(); p.title:SetPoint("TOPLEFT", 0, 0); p.title:SetWidth(w)
            p.title:SetText(hl(p.titleText))
            local h = p.title:GetStringHeight() or 14
            if desc then
                p.desc:ClearAllPoints(); p.desc:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -1); p.desc:SetWidth(w)
                p.desc:SetText(hl(desc))
                h = h + 1 + (p.desc:GetStringHeight() or 13)
            end
            p:SetSize(w, math.ceil(h))
        else
            p.title:Hide(); p.desc:Hide(); p.bullet:Show(); p.line:Show()
            p.bullet:ClearAllPoints(); p.bullet:SetPoint("TOPLEFT", 0, 0)
            p.line:ClearAllPoints(); p.line:SetPoint("TOPLEFT", 8 + 6, 0); p.line:SetWidth(w - 14)
            local bold = desc and title or (area or title)
            local rest = desc or (area and title) or nil
            local text = "|cffffffff" .. hl(bold) .. (rest and ":|r " .. hex(MUTED) .. hl(rest) .. "|r" or "|r")
            p.line:SetText(text)
            p:SetSize(w, math.ceil(p.line:GetStringHeight() or 14))
        end
        p:Show()
    end

    -- lines of a version that match the search (all without a search)
    local function hit(e, line)
        if not query then return true end
        local _, area = WN.Split(line)
        return ns.SearchMatch(line .. " " .. (area or ""), query) or ns.SearchMatch(e.v, query)
    end
    local function matches(e)
        if not query then return #e end
        local n = 0
        for _, line in ipairs(e) do if hit(e, line) then n = n + 1 end end
        return n
    end

    local function paintHead(c, open)
        local e, head = c.e, c.head
        head.bar:SetShown(open)
        head.line:SetShown(open)
        head.icon:SetAlpha(open and 0.8 or 0.5)
        head.chevron:SetRotation(open and math.pi or 0)
        head.title:SetText(L.PN_VERSION:format(query and ns.Highlight(e.v, query) or e.v))
        local tag = (e.v == ns.version and L.PN_INSTALLED) or (c.i == 1 and L.PN_LATEST) or nil
        head.tag:SetText(tag or "")
        head.tag:SetShown(tag ~= nil)
        local n = {}
        for _, line in ipairs(e) do
            if hit(e, line) then local k = WN.Split(line); n[k] = (n[k] or 0) + 1 end
        end
        local parts = { WN.Date(e.d) }
        for _, k in ipairs(WN.KIND_ORDER) do
            if n[k] then parts[#parts + 1] = L[WN.KINDS[k].label] .. ": " .. n[k] end
        end
        head.sub:SetText(table.concat(parts, " · "))
    end

    -- only the cards in view (plus a margin) are built and painted: ~160 versions
    -- as frames made the page slow. A closed card is just its head (HEAD_H); an
    -- open one keeps its measured height until width, search or theme change.
    local openAt, heights = { [1] = true }, {}
    local function isOpen(i) return openAt[i] or (query ~= nil) end
    function PN.Toggle(i) openAt[i] = not openAt[i] or nil; PN.Layout() end
    function PN.Layout(force)
        local w = math.max(280, (scroll:GetWidth() or 800) - 14)
        local inner = w - 2 * PAD_X
        local top = scroll:GetVerticalScroll() or 0
        local lo, hi = top - 400, top + (scroll:GetHeight() or 600) + 400
        local y = 0
        for i, e in ipairs(ns.CHANGELOG or {}) do
            local hits = matches(e)
            local open = hits > 0 and isOpen(i)
            local key = w .. "|" .. (query or "") .. "|" .. tostring(open)
            local known = heights[i] and heights[i].key == key and heights[i].h
            local est = known or (open and nil) or HEAD_H
            -- in view (or an open card never measured): build and paint it
            local inView = hits > 0 and (est == nil or (y + est >= lo and y <= hi))
            local c = inView and card(i, e) or cards[i]
            if c and not inView then c:Hide() end
            if hits > 0 and not inView then y = y + est + CARD_GAP end
            if c and inView then
                c:Show()
                c.open = open
                if hits > 0 and (force or c.paintKey ~= key) then
                    c.paintKey = key
                    paintHead(c, open)
                    local h = HEAD_H
                    local n = 0
                    for _, cap in pairs(c.caps) do cap:Hide() end
                    if open then
                        local yy = HEAD_H + BODY_T
                        local first = true
                        for _, k in ipairs(WN.KIND_ORDER) do
                            local any = false
                            for _, line in ipairs(e) do
                                if hit(e, line) and WN.Split(line) == k then
                                    if not any then
                                        any = true
                                        local cap = caption(c, k)
                                        cap.text:SetText(ns.Upper(L[WN.KINDS[k].label]))
                                        if not first then yy = yy + 5 end
                                        cap:ClearAllPoints()
                                        cap:SetPoint("TOPLEFT", c, "TOPLEFT", PAD_X, -yy)
                                        cap:SetWidth(inner)
                                        cap:Show()
                                        yy = yy + CAP_H + ITEM_GAP
                                        first = false
                                    end
                                    n = n + 1
                                    local p = item(c, n)
                                    paint(p, k, line, inner)
                                    p:ClearAllPoints()
                                    p:SetPoint("TOPLEFT", c, "TOPLEFT", PAD_X, -yy)
                                    yy = yy + p:GetHeight() + ITEM_GAP
                                end
                            end
                        end
                        h = yy - ITEM_GAP + BODY_B
                    end
                    for j = n + 1, #c.items do c.items[j]:Hide() end
                    c:SetSize(w, h)
                    heights[i] = { key = key, h = h }
                end
                local h = heights[i] and heights[i].h or HEAD_H
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
                y = y + h + CARD_GAP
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
        for _, e in ipairs(ns.CHANGELOG or {}) do if query then n = n + matches(e) end end
        scroll:SetVerticalScroll(0)
        scroll.UpdateBar()
        return n
    end
    page.searchHint = L.PN_SEARCH

    scroll:HookScript("OnSizeChanged", function() ns.Debounce("lg-patchnotes", 0.05, PN.Layout) end)
    Theme.OnApply(function() if content:IsVisible() then PN.Layout(true) end end)
    -- scrolling brings other cards into view (cheap: built ones are not repainted)
    scroll:HookScript("OnVerticalScroll", function() if content:IsVisible() then PN.Layout() end end)
    page.OnShow = function()
        top.toggle:Refresh()
        PN.Layout()
        ns.After(0, function() PN.Layout(true) end)   -- string heights are final one frame later
        if PN.Unseen() then
            WN.Settings().patchSeen = PN.Latest()
            if ns.Window.BuildNav then ns.Window.BuildNav() end
        end
    end
end, { section = "top", icon = "scroll-text", badge = function() return PN.Unseen() and "dot" or nil end })
