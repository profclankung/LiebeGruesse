-- "What's new": after an update the points of the newest version, once (out of
-- combat), skipped versions named with a link to the full patch notes.
-- /lg changelog shows it any time.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local WN = {}
ns.WhatsNew = WN

-- tag of a commit line -> badge label and theme colour role
local TAGS = {
    feat = { "WN_NEW", "good" }, fix = { "WN_FIXED", "warn" }, change = { "WN_CHANGED", "accent" },
    perf = { "WN_PERF", "lapis" }, style = { "WN_STYLE", "tier7" }, docs = { "WN_DOCS", "muted" },
}
WN.TAGS = TAGS

-- tag badge (New / Changed / Speed / Look …): the addon's badge look – dark
-- fill, edge and text in the tag's colour. WN.PaintBadge sets tag and colour.
WN.BADGE_W = 62
function WN.Badge(parent)
    local b = UI.Panel(parent, "input", "accent")
    b:SetSize(WN.BADGE_W, 15)
    b.text = UI.Text(b, 9, "accent", "CENTER", nil, true)
    b.text:SetPoint("CENTER", 0, 0)
    return b
end
function WN.PaintBadge(b, tag)
    local role = TAGS[tag][2]
    -- re-register the roles so a theme change keeps the tag colour
    UI.Skin(b, "input", role)
    b.text:SetTextColor(Theme.Color(role))
    Theme.RegisterText(b.text, 9, role, nil, true)
    b.text:SetText(ns.Upper(L[TAGS[tag][1]]))
end

local function parse(line)
    local tag, scope, rest = line:match("^(%a+)%(([^)]*)%):%s*(.*)$")
    if not tag then tag, rest = line:match("^(%a+):%s*(.*)$") end
    if not tag or not TAGS[tag] then return nil, nil, line end
    return tag, scope, rest
end
WN.Parse = parse

-- versions newer than `since` (all when nil), newest first
function WN.Since(since, limit)
    local list = {}
    for _, e in ipairs(ns.CHANGELOG or {}) do
        -- (an unreleased entry has no number: always newer)
        if since and e.v:find("%d") and ns.CompareVersions(e.v, since) <= 0 then break end
        list[#list + 1] = e
        if limit and #list >= limit then break end
    end
    return list
end

-- readable area names for the commit scopes ("fix(ui): …" -> "Interface: …")
local AREAS = {
    ui = "Interface", admin = "Guild admin", roster = "Roster", armory = "Armory", compare = "Compare", partner = "Partner guild",
    feed = "Guild feed", toast = "Notifications", notify = "Notifications", quick = "Quick actions", help = "Help", credits = "Credits",
    lc = "Loot Council", council = "Loot Council", cd = "Cooldowns", cooldowns = "Cooldowns", bless = "Blessings",
    blessings = "Blessings", crafts = "Professions", prof = "Professions", professions = "Professions", profsync = "Profession sync", trade = "Trade timer", test = "Test commands",
    attune = "Attunements", stats = "Statistics", life = "Statistics", tooltip = "Tooltips", tooltips = "Tooltips",
    settings = "Settings", greet = "Login greeting", badges = "Badges", community = "Community", versions = "Versions", inspect = "Inspect", profile = "Profile sync",
    runs = "Speedruns", achievements = "Achievements", bugs = "Bug reports",
}
function WN.Area(scope)
    if not scope or scope == "" then return nil end
    return AREAS[scope:lower()] or (scope:sub(1, 1):upper() .. scope:sub(2))
end

-- the three kinds of a point: new (feat), fixed (fix), changed (everything else)
-- fg: label and symbol, bg: the symbol's square
WN.KINDS = {
    new = { label = "WN_NEW", icon = "sparkles", fg = { 0.247, 0.878, 0.690 }, bg = { 0.075, 0.212, 0.169 } },
    changed = { label = "WN_CHANGED", icon = "rotate-ccw", fg = { 0.416, 0.706, 1.000 }, bg = { 0.078, 0.165, 0.239 } },
    fixed = { label = "WN_FIXED", icon = "check", fg = { 0.788, 0.706, 0.541 }, bg = { 0.165, 0.149, 0.125 } },
}
WN.KIND_ORDER = { "new", "changed", "fixed" }
function WN.KindOf(tag)
    if tag == "feat" then return "new" elseif tag == "fix" then return "fixed" end
    return "changed"
end

-- a line: kind, area, short title, the description after the first " – ", the scope
function WN.Split(line)
    local tag, scope, rest = parse(line)
    rest = (rest or line):gsub("^%l", string.upper)
    local title, desc = rest:match("^(.-)%s+–%s+(.+)$")
    if desc then desc = desc:gsub("^%l", string.upper) end
    return WN.KindOf(tag), WN.Area(scope), title or rest, desc, scope
end

-- "2026-12-07" -> "7 Dec 2026"
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
function WN.Date(d)
    local y, m, day = tostring(d or ""):match("^(%d+)%-(%d+)%-(%d+)$")
    if not y then return d ~= "" and d or nil end
    return tonumber(day) .. " " .. (MONTHS[tonumber(m)] or m) .. " " .. y
end

-- the titles of a version in one line: "New guide window · smarter trinket auto-queue · …"
function WN.Summary(e, n)
    local parts = {}
    for i, line in ipairs(e) do
        if i > (n or 3) then break end
        local _, _, title = WN.Split(line)
        if i > 1 and not title:match("^%u%u") then title = title:gsub("^%u", string.lower) end
        parts[#parts + 1] = title
    end
    return table.concat(parts, "  ·  ")
end

-- a point card: the kind's symbol in a coloured square, a small label in the
-- kind's colour (the area or the kind), the title and its line below.
-- p:Paint(line, width, opts) -> height.  opts: cap ("area" / "kind"), query, sizes
function WN.Point(parent, opts)
    opts = opts or {}
    local s = opts.icon or 28
    local p = CreateFrame("Button", nil, parent)
    UI.Round(p, 3)
    p:SetBackdropColor(1, 1, 1, 0.025)
    p:SetBackdropBorderColor(1, 1, 1, 0.045)
    p.square = UI.RoundFill(p, 3)
    p.square:SetSize(s, s)
    p.square:SetPoint("TOPLEFT", 12, -10)
    p.icon = UI.Icon(p.square, "sparkles", math.floor(s * 0.5))
    p.icon:SetPoint("CENTER", 0, 0)
    local x = 12 + s + 12
    p.cap = UI.Text(p, 9, "accent", "LEFT", nil, true)
    p.cap:SetPoint("TOPLEFT", x, -9)
    p.title = UI.Text(p, opts.titleSize or 12, "text", "LEFT", nil, true)
    p.title:SetPoint("TOPLEFT", p.cap, "BOTTOMLEFT", 0, -2)
    p.title:SetWordWrap(true); p.title:SetJustifyH("LEFT")
    p.desc = UI.Text(p, opts.descSize or 10, "textDim", "LEFT")
    p.desc:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -2)
    p.desc:SetWordWrap(true); p.desc:SetJustifyH("LEFT")
    p:SetScript("OnEnter", function(self)
        if not self.pageKey then return end
        self:SetBackdropColor(1, 1, 1, 0.06)
        UI.Tooltip(self, self.titleText or "", { Theme.HexColor("muted", L.PN_GO) })
    end)
    p:SetScript("OnLeave", function(self) self:SetBackdropColor(1, 1, 1, 0.025); GameTooltip:Hide() end)
    p:SetScript("OnClick", function(self) if self.pageKey then ns.Window.Show(self.pageKey) end end)
    function p:Paint(line, width, o)
        o = o or {}
        local kind, area, title, desc = WN.Split(line)
        local k = WN.KINDS[kind]
        self.kind = kind
        self.square:SetBackdropColor(k.bg[1], k.bg[2], k.bg[3], 1)
        self.square:SetBackdropBorderColor(k.bg[1], k.bg[2], k.bg[3], 1)
        Theme.SetIcon(self.icon, k.icon)
        self.icon:SetVertexColor(k.fg[1], k.fg[2], k.fg[3])
        local cap = o.cap == "area" and (area or L[k.label]) or L[k.label]
        local q = o.query
        if q then title = ns.Highlight(title, q); desc = desc and ns.Highlight(desc, q); cap = ns.Highlight(cap, q) end
        self.cap:SetText(ns.Upper(cap))
        self.cap:SetTextColor(k.fg[1], k.fg[2], k.fg[3])
        self.titleText = title
        local tw = math.max(60, width - (12 + s + 12) - 12)
        self.title:SetWidth(tw); self.desc:SetWidth(tw)
        self.title:SetText(title)
        self.desc:SetText(desc or "")
        self.desc:SetShown(desc ~= nil)
        local h = 9 + (self.cap:GetStringHeight() or 10) + 2 + math.max(12, self.title:GetStringHeight() or 12)
        if desc then h = h + 2 + math.max(10, self.desc:GetStringHeight() or 10) end
        h = math.max(s + 20, h + 10)
        self:SetSize(width, h)
        return h
    end
    return p
end

local W, MAX_H = 560, 600
local frame
local function create()
    frame = UI.Panel(UIParent, "panel", "borderDim")
    UI.Round(frame, 3)
    UI.Skin(frame, "panel", "borderDim")
    frame:SetSize(W, 300)
    frame:SetPoint("CENTER", 0, 80)
    UI.Float(frame)
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    -- header: logo, "What's new", the version, its date and since when
    frame.logo = frame:CreateTexture(nil, "ARTWORK")
    frame.logo:SetTexture(ns.media .. "logo")
    frame.logo:SetSize(46, 46)
    frame.logo:SetPoint("TOPLEFT", 24, -20)
    frame.kicker = UI.Text(frame, 10, "accent", "LEFT", nil, true)
    frame.kicker:SetPoint("TOPLEFT", frame.logo, "TOPRIGHT", 16, -2)
    frame.title = UI.Text(frame, 20, "text", "LEFT", nil, true)
    frame.title:SetPoint("TOPLEFT", frame.kicker, "BOTTOMLEFT", 0, -3)
    frame.sub = UI.Text(frame, 11, "muted", "LEFT")
    frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -4)
    UI.CloseX(frame)
    frame.rule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.rule)
    frame.rule:SetPoint("TOPLEFT", 0, -86); frame.rule:SetPoint("TOPRIGHT", 0, -86)
    -- the steel line of the window frame runs where the head ends (it takes the rule's place)
    frame.lgTitleH = 86
    frame.rule:Hide()
    local scroll, body = UI.ScrollArea(frame)
    scroll:SetPoint("TOPLEFT", 26, -102)
    scroll:SetPoint("BOTTOMRIGHT", -14, 72)
    frame.scroll, frame.body = scroll, body
    frame.points = {}
    -- skipped versions: a quiet note under the points
    frame.note = CreateFrame("Frame", nil, frame)
    UI.Round(frame.note, 3)
    UI.Skin(frame.note, "input", "borderDim")
    frame.note:SetPoint("BOTTOMLEFT", 26, 72); frame.note:SetPoint("BOTTOMRIGHT", -26, 72)
    frame.note:SetHeight(32)
    frame.note.text = UI.Text(frame.note, 11, "textDim", "LEFT")
    frame.note.text:SetPoint("LEFT", 14, 0); frame.note.text:SetPoint("RIGHT", -14, 0)
    frame.note.text:SetWordWrap(false)
    -- footer: full patch notes · don't show after updates · got it
    frame.all = CreateFrame("Button", nil, frame)
    frame.all:SetHeight(24)
    frame.all:SetPoint("BOTTOMLEFT", 26, 22)
    frame.all.text = UI.Text(frame.all, 12, "accent", "LEFT", nil, true)
    frame.all.text:SetPoint("LEFT", 0, 0)
    frame.all.text:SetText(L.WN_FULL)
    frame.all:SetScript("OnClick", function() frame:Hide(); ns.Window.Show("patchnotes") end)
    frame.all:SetScript("OnEnter", function(self) self.text:SetTextColor(Theme.Color("text")) end)
    frame.all:SetScript("OnLeave", function(self) self.text:SetTextColor(Theme.Color("accent")) end)
    local check = CreateFrame("Button", nil, frame)
    check:SetHeight(20)
    check:SetPoint("LEFT", frame.all, "RIGHT", 16, 0)
    check.box = UI.Panel(check, "input", "border")
    check.box:SetSize(12, 12)
    check.box:SetPoint("LEFT", 0, 0)
    check.tick = UI.Fill(check.box, "accent", "ARTWORK")
    check.tick:SetPoint("TOPLEFT", 3, -3); check.tick:SetPoint("BOTTOMRIGHT", -3, 3)
    check.label = UI.Text(check, 11, "muted", "LEFT")
    check.label:SetPoint("LEFT", check.box, "RIGHT", 7, 0)
    check.label:SetText(L.WN_DONT_SHOW)
    function check:Refresh() self.tick:SetShown(not WN.Settings().whatsNew) end
    check:SetScript("OnClick", function(self) WN.Settings().whatsNew = not WN.Settings().whatsNew; self:Refresh() end)
    check:SetScript("OnEnter", function(self) self.label:SetTextColor(Theme.Color("text")); UI.Tooltip(self, L.WN_SETTING, { L.WN_SETTING_TIP }) end)
    check:SetScript("OnLeave", function(self) self.label:SetTextColor(Theme.Color("muted")); GameTooltip:Hide() end)
    frame.check = check
    frame.ok = UI.Button(frame, L.WN_OK, 110, 32, function() frame:Hide() end)
    frame.ok:SetPoint("BOTTOMRIGHT", -26, 20)
    UI.Skin(frame.ok, "accentDim", "accent")
    frame.ok:SetScript("OnLeave", function(self)
        self:SetBackdropColor(Theme.Color("accentDim")); self:SetBackdropBorderColor(Theme.Color("accent")); GameTooltip:Hide()
    end)
    local function fit()
        frame.all:SetWidth((frame.all.text:GetStringWidth() or 120) + 4)
        check:SetWidth(19 + (check.label:GetStringWidth() or 140))
    end
    fit()
    Theme.OnApply(fit)
    _G.LiebeGruesseWhatsNew = frame
    tinsert(UISpecialFrames, "LiebeGruesseWhatsNew")
end

-- the points of the version shown, one card each; the window grows with them
function WN.Layout()
    if not frame then return end
    local Wb = math.max(200, (frame.scroll:GetWidth() or (W - 40)) - 12)
    local y = 0
    local e = frame.entry or {}
    for i, line in ipairs(e) do
        local p = frame.points[i] or WN.Point(frame.body)
        frame.points[i] = p
        local h = p:Paint(line, Wb, { cap = "kind" })
        p.pageKey = nil
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 0, -y)
        p:Show()
        y = y + h + 8
    end
    for i = #e + 1, #frame.points do frame.points[i]:Hide() end
    y = math.max(0, y - 8)
    frame.body:SetHeight(math.max(1, y))
    local noteH = frame.note:IsShown() and (32 + 14) or 0
    frame.scroll:SetPoint("BOTTOMRIGHT", -14, 72 + noteH)
    -- the window grows with its content up to MAX_H, then scrolls
    frame:SetHeight(math.min(MAX_H, math.max(220, 102 + y + 16 + noteH + 72)))
    frame.scroll.UpdateBar()
end

-- since: last version seen (nil = just the newest). Shows the newest version only;
-- versions skipped in between are named with a link to the full patch notes.
function WN.Show(since)
    if not frame then create() end
    local list = since and WN.Since(since) or {}
    if #list == 0 then list = WN.Since(nil, 1) end
    local e = list[1] or { v = ns.version, d = "" }
    frame.entry = e
    frame.kicker:SetText(ns.Upper(L.WN_HEAD))
    frame.title:SetText(tostring(e.v):find("%d") and L.WN_VERSION:format(e.v) or L.WN_UPCOMING)
    local sub = {}
    if WN.Date(e.d) then sub[#sub + 1] = WN.Date(e.d) end
    if since and since ~= e.v then sub[#sub + 1] = L.WN_SINCE:format(since) end
    frame.sub:SetText(table.concat(sub, "  ·  "))
    -- the versions between the last one seen and the newest
    local skipped = {}
    for i = #list, 2, -1 do skipped[#skipped + 1] = list[i].v end
    if #skipped > 0 then
        local names = #skipped == 1 and skipped[1] or (table.concat(skipped, ", ", 1, #skipped - 1) .. " " .. L.WN_AND .. " " .. skipped[#skipped])
        if #skipped > 3 then names = L.WN_N_VERSIONS:format(#skipped) end
        frame.note.text:SetText((#skipped == 1 and L.WN_SKIPPED1 or L.WN_SKIPPED):format(names))
    end
    frame.note:SetShown(#skipped > 0)
    frame.check:Refresh()
    frame:Show()
    frame.scroll:SetVerticalScroll(0)
    WN.Layout()
    ns.After(0, WN.Layout)   -- string heights are final one frame later
    -- right after login a font may still be loading: draw all texts again
    ns.After(0.3, function() if frame:IsShown() then Theme.Refont(frame); WN.Layout() end end)
end

function WN.Settings()
    local s = ns.Database.Settings()
    if s.whatsNew == nil then s.whatsNew = true end
    return s
end

-- fingerprint of the current version's changelog lines: the version number stays
-- the same until a release is committed, but its lines grow with every build
function WN.Signature()
    local e = ns.CHANGELOG and ns.CHANGELOG[1]
    -- (the dev build: the unreleased lines on top count as this version's – each new build shows them once)
    if not e or (e.v ~= ns.version and tostring(e.v):find("%d")) then return ns.version end
    local h = 5381
    for _, line in ipairs(e) do
        for i = 1, #line do h = (h * 33 + line:byte(i)) % 4294967296 end
    end
    return ns.version .. "#" .. #e .. "#" .. h
end

-- after login: once per new version, and again when the changelog of the same
-- version grew (a newer build of it); not on the very first install
ns.On("LG_READY", function()
    local s = WN.Settings()
    local seen, seenSig = s.lastSeenVersion, s.lastSeenSig
    if ns.version == "dev" then return end
    local sig = WN.Signature()
    s.lastSeenVersion, s.lastSeenSig = ns.version, sig
    if not seen or not s.whatsNew then return end
    local since
    if ns.CompareVersions(ns.version, seen) > 0 then
        since = seen
    elseif ns.CompareVersions(ns.version, seen) == 0 and seenSig ~= sig then
        -- same version, new build: its own lines (the previous version as the start)
        local prev = ns.CHANGELOG and ns.CHANGELOG[2]
        since = prev and prev.v or nil
    else
        return
    end
    -- fix-only releases have no in-game lines: nothing new to show
    if #WN.Since(since, 1) == 0 then return end
    WN.pending = true
    ns.After(6, function() ns.AfterCombat("whatsnew", function() WN.pending = nil; WN.Show(since) end) end)
end)

function WN.Test() WN.Show(ns.CHANGELOG and ns.CHANGELOG[4] and ns.CHANGELOG[4].v or nil) end
