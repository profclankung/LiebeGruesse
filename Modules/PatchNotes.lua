-- Page "Patch notes": the whole changelog, one card per version, newest first.
-- An open card: a version box, "Version x", Installed / Latest, the date with
-- a summary, how much is new / changed / fixed, then the points as cards in
-- two columns (symbol, area, title, one line). Closed cards are one line:
-- version, date, summary, how many points. The page search opens matching versions.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local WN = ns.WhatsNew

local PN = {}
ns.PatchNotes = PN

-- measures of a card (pixels at scale 1)
local OPEN_H = 78      -- the head of an open card
local CLOSED_H = 44    -- a closed card
local PAD_L, PAD_R = 22, 20
local GAP = 8          -- between points
local CARD_GAP = 10    -- between two cards
local TWO_COLS = 560   -- narrower cards: one column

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
    return latest ~= nil and WN.Settings().patchSeen ~= latest
end

local function hgradient(parent, c, a1, a2, layer)
    local t = parent:CreateTexture(nil, layer or "BORDER")
    t:SetColorTexture(1, 1, 1, 1)
    if t.SetGradient and CreateColor then
        t:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], a1), CreateColor(c[1], c[2], c[3], a2))
    elseif t.SetGradientAlpha then
        t:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], a1, c[1], c[2], c[3], a2)
    else
        t:SetVertexColor(c[1], c[2], c[3], a1)
    end
    return t
end

-- a count chip: dot and "2 new" in the kind's colours
local function chip(parent)
    local c = UI.RoundFill(parent, 8)
    c:SetHeight(18)
    c.dot = UI.RoundFill(c, 3)
    c.dot:SetSize(6, 6)
    c.dot:SetPoint("LEFT", 9, 0)
    c.text = UI.Text(c, 10, "text", "LEFT", nil, true)
    c.text:SetPoint("LEFT", c.dot, "RIGHT", 5, 0)
    function c:Set(text, fg, bg)
        self.text:SetText(text)
        self.text:SetTextColor(fg[1], fg[2], fg[3])
        self:SetBackdropColor(bg[1], bg[2], bg[3], 1); self:SetBackdropBorderColor(bg[1], bg[2], bg[3], 1)
        self.dot:SetBackdropColor(fg[1], fg[2], fg[3], 1); self.dot:SetBackdropBorderColor(fg[1], fg[2], fg[3], 1)
        self:SetWidth(math.ceil((self.text:GetStringWidth() or 30) + 29))
    end
    return c
end

UI.AddPage("patchnotes", L.PAGE_PATCHNOTES, 2, function(content, page)
    page.head = L.HEAD_PATCHNOTES
    local scroll, body = UI.ScrollArea(content)
    scroll:SetPoint("TOPLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    local cards, query = {}, nil

    local function card(i, e)
        local c = cards[i]
        if c then return c end
        c = UI.Card(body, 8)
        c.e, c.i = e, i
        c.open = (i == 1)
        c.points = {}
        local head = CreateFrame("Button", nil, c)
        head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
        head:SetScript("OnClick", function() c.open = not c.open; PN.Layout() end)
        head.hover = UI.Fill(head, "hover", "BACKGROUND")
        head.hover:SetAllPoints(); head.hover:Hide()
        head:SetScript("OnEnter", function(self) self.hover:Show() end)
        head:SetScript("OnLeave", function(self) self.hover:Hide() end)
        -- the accent along the left edge (teal open, grey closed)
        c.bar = c:CreateTexture(nil, "OVERLAY")
        c.bar:SetColorTexture(1, 1, 1, 1)
        c.bar:SetPoint("TOPLEFT", 1, -1); c.bar:SetPoint("BOTTOMLEFT", 1, 1); c.bar:SetWidth(3)
        -- open: a faint wash of the accent behind the head
        c.glow = hgradient(c, { Theme.Color("accent") }, 0.08, 0)
        c.glow:SetPoint("TOPLEFT", 1, -1)
        c.glow:SetHeight(OPEN_H - 2)
        -- open head: version box, title with its chip, date and summary, counts
        head.box = UI.RoundFill(head, 8)
        head.box:SetSize(46, 46)
        head.box:SetPoint("LEFT", PAD_L, 0)
        head.boxText = UI.Text(head.box, 12, "accent", "CENTER", nil, true)
        head.boxText:SetPoint("CENTER", 0, 0)
        head.title = UI.Text(head, 17, "text", "LEFT", nil, true)
        head.title:SetPoint("TOPLEFT", PAD_L + 46 + 16, -18)
        head.tag = chip(head)
        head.tag.dot:Hide()
        head.tag.text:ClearAllPoints(); head.tag.text:SetPoint("CENTER", 0, 0)
        head.tag:SetPoint("LEFT", head.title, "RIGHT", 10, 0)
        head.sub = UI.Text(head, 11, "muted", "LEFT")
        head.sub:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -4)
        head.sub:SetWordWrap(false)
        head.chips = { chip(head), chip(head), chip(head) }
        -- closed head: version, date, summary, how many points
        head.v = UI.Text(head, 13, "textDim", "LEFT", nil, true)
        head.v:SetPoint("LEFT", PAD_L, 0)
        head.v:SetWidth(52)
        head.date = UI.Text(head, 11, "muted", "LEFT")
        head.date:SetPoint("LEFT", PAD_L + 62, 0)
        head.date:SetWidth(90)
        head.sum = UI.Text(head, 12, "textDim", "LEFT")
        head.sum:SetPoint("LEFT", PAD_L + 62 + 100, 0)
        head.sum:SetWordWrap(false)
        head.n = UI.Text(head, 11, "muted", "RIGHT")
        head.chevron = UI.Icon(head, "chevron-down", 10, "muted")
        head.chevron:SetPoint("RIGHT", -PAD_R, 0)
        head.n:SetPoint("RIGHT", head.chevron, "LEFT", -12, 0)
        head.sum:SetPoint("RIGHT", head.n, "LEFT", -16, 0)
        c.head = head
        cards[i] = c
        return c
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

    -- the head of a card, open or closed
    local function paintHead(c, open, w)
        local e, head = c.e, c.head
        local ar, ag, ab = Theme.Color("accent")
        head:SetHeight(open and OPEN_H or CLOSED_H)
        c.glow:SetShown(open)
        c.glow:SetWidth(math.max(1, w * 0.6))
        if open then
            c.bar:SetColorTexture(ar, ag, ab, 1)
            c:SetBackdropBorderColor(ar, ag, ab, 0.32)
        else
            c.bar:SetColorTexture(1, 1, 1, 0.13)
            c:SetBackdropBorderColor(Theme.Color("borderDim"))
        end
        for _, r in ipairs({ head.box, head.title, head.tag, head.sub }) do r:SetShown(open) end
        for _, r in ipairs({ head.v, head.date, head.sum, head.n }) do r:SetShown(not open) end
        head.chevron:SetRotation(open and math.pi or 0)
        local version = query and ns.Highlight(e.v, query) or e.v
        local date = WN.Date(e.d)
        if open then
            head.box:SetBackdropColor(Theme.Color("accentDim"))
            head.box:SetBackdropBorderColor(ar, ag, ab, 0.45)
            head.boxText:SetText(e.v:match("^[%d%.]+$") and e.v or "new")
            head.title:SetText(L.PN_VERSION:format(version))
            local tag = (e.v == ns.version and L.PN_INSTALLED) or (c.i == 1 and L.PN_LATEST) or nil
            head.tag:SetShown(tag ~= nil)
            if tag then
                head.tag:Set(tag, { ar, ag, ab }, { Theme.Color("accentDim") })
                head.tag:SetWidth(math.ceil((head.tag.text:GetStringWidth() or 30) + 18))
            end
            head.sub:SetText((date and (date .. "  ·  ") or "") .. WN.Summary(e, 2))
            -- the counts on the right
            local n = {}
            for _, line in ipairs(e) do
                if hit(e, line) then local k = WN.Split(line); n[k] = (n[k] or 0) + 1 end
            end
            local prev
            for j = #WN.KIND_ORDER, 1, -1 do
                local k = WN.KIND_ORDER[j]
                local ch = head.chips[j]
                ch:SetShown(n[k] ~= nil)
                if n[k] then
                    local K = WN.KINDS[k]
                    ch:Set(L["PN_N_" .. k:upper()]:format(n[k]), K.fg, K.bg)
                    ch:ClearAllPoints()
                    if prev then ch:SetPoint("RIGHT", prev, "LEFT", -6, 0) else ch:SetPoint("RIGHT", head.chevron, "LEFT", -14, 0) end
                    prev = ch
                end
            end
            head.sub:SetPoint("RIGHT", prev or head.chevron, "LEFT", -16, 0)
            -- a narrow card: no counts
            local room = w - (PAD_L + 62) - 40
            local chipsW = 0
            for _, ch in ipairs(head.chips) do if ch:IsShown() then chipsW = chipsW + ch:GetWidth() + 6 end end
            if room - chipsW < 200 then
                for _, ch in ipairs(head.chips) do ch:Hide() end
                head.sub:SetPoint("RIGHT", head.chevron, "LEFT", -16, 0)
            end
        else
            for _, ch in ipairs(head.chips) do ch:Hide() end
            head.v:SetText(version)
            head.date:SetText(date or "")
            head.sum:SetText(WN.Summary(e, 3))
            local k = matches(e)
            head.n:SetText(k == 1 and L.PN_N_POINT or L.PN_N_POINTS:format(k))
            head.date:SetShown(w >= 420)
            head.sum:SetPoint("LEFT", PAD_L + 62 + (w >= 420 and 100 or 0), 0)
        end
    end

    function PN.Layout()
        -- the cards follow the page's width (window size and scale)
        local w = math.max(300, (scroll:GetWidth() or 800) - 14)
        local y = 0
        for i, e in ipairs(ns.CHANGELOG or {}) do
            local hits = matches(e)
            local c = (hits > 0 or cards[i]) and card(i, e) or nil
            if c then
                c:SetShown(hits > 0)
                if hits > 0 then
                    local open = c.open or (query ~= nil)
                    paintHead(c, open, w)
                    local h = open and OPEN_H or CLOSED_H
                    local k = 0
                    if open then
                        -- the points: two columns (one when narrow), a row as high as its taller card
                        local inner = w - PAD_L - PAD_R
                        local cols = inner >= TWO_COLS and 2 or 1
                        local cw = (inner - (cols - 1) * GAP) / cols
                        local yy = h + 4
                        local rowH, rowStart = 0, nil
                        for _, line in ipairs(e) do
                            if hit(e, line) then
                                k = k + 1
                                local p = c.points[k] or WN.Point(c, { icon = 30, titleSize = 13, descSize = 11 })
                                c.points[k] = p
                                local ph = p:Paint(line, cw, { cap = "area", query = query })
                                local _, _, _, _, scope = WN.Split(line)
                                local key = scope and PAGE_OF[scope:lower()]
                                p.pageKey = (key and ns.Window.Page and ns.Window.Page(key)) and key or nil
                                local col = (k - 1) % cols
                                if col == 0 then
                                    if rowStart then yy = yy + rowH + GAP end
                                    rowStart, rowH = k, 0
                                end
                                rowH = math.max(rowH, ph)
                                p:ClearAllPoints()
                                p:SetPoint("TOPLEFT", c, "TOPLEFT", PAD_L + col * (cw + GAP), -yy)
                                p:Show()
                                -- a row: all its cards as high as the tallest
                                for j = rowStart, k do c.points[j]:SetHeight(rowH) end
                            end
                        end
                        h = yy + rowH + 18
                    end
                    for j = k + 1, #c.points do c.points[j]:Hide() end
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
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
        for _, e in ipairs(ns.CHANGELOG or {}) do if query then n = n + matches(e) end end
        scroll:SetVerticalScroll(0)
        scroll.UpdateBar()
        return n
    end
    page.searchHint = L.PN_SEARCH

    scroll:HookScript("OnSizeChanged", function() ns.Debounce("lg-patchnotes", 0.05, PN.Layout) end)
    Theme.OnApply(function() if content:IsVisible() then PN.Layout() end end)
    page.OnShow = function()
        PN.Layout()
        ns.After(0, PN.Layout)   -- string heights are final one frame later
        if PN.Unseen() then
            WN.Settings().patchSeen = PN.Latest()
            if ns.Window.BuildNav then ns.Window.BuildNav() end
        end
    end
end, { section = "top", icon = "scroll-text", badge = function() return PN.Unseen() and "dot" or nil end })
