-- Feature requests: every member can suggest an idea for the addon (title,
-- kind, area, what it should do, why it helps, how important). The request
-- goes to the guild master and officers exactly like a bug report: addon
-- whisper to every online officer, a queue (SavedVariables) while nobody of
-- them is online, officers hand it on to the other officers (relay) – every
-- officer's inbox ends up with every request.
--   RQ   request → officer (WHISPER, split into pieces by Comm); r.from on relays
--   RQA  "got it" → sender (WHISPER): out of the queue once every officer has it
-- No screen button of its own: the main window's footer ("Suggest a feature"),
-- Help › Problems?, Settings › Notifications and /lg idea open the dialog.
-- Once per account a toast says that ideas can be sent now.
-- The officers' inbox: Modules/FeatureInbox.lua (Guild admin › Feature requests).
local _, ns = ...
local Features = ns.NewModule("features")
ns.Features = Features
local UI, Theme, L, Names, Comm = ns.UI, ns.Theme, ns.L, ns.Names, ns.Comm

local MAX_TITLE, MAX_TEXT, MAX_WHY = 80, 600, 300
local MIN_TEXT = 15
local MAX_QUEUE, MAX_MINE = 30, 20
local RESEND, MAX_AGE = 180, 30 * 86400
local MAX_TRIES = 3   -- sends to one officer without an answer
Features.MAX_TITLE, Features.MAX_TEXT, Features.MAX_WHY = MAX_TITLE, MAX_TEXT, MAX_WHY

-- kinds, areas and importance (values are what is sent; texts come from Locale)
Features.KINDS = { "new", "improve", "other" }
Features.PRIOS = { 1, 2, 3 }
Features.AREAS = { "general", "roster", "community", "feed", "admin", "coguild", "versions", "council", "blessings",
    "cooldowns", "runs", "attune", "professions", "stats", "achievements", "notifications", "look", "new" }
local AREA_TEXT = { general = "FEAT_AREA_GENERAL", look = "FEAT_AREA_LOOK", new = "FEAT_AREA_NEW" }

function Features.AreaText(key)
    if AREA_TEXT[key] then return L[AREA_TEXT[key]] end
    local t = key and L["PAGE_" .. key:upper()]
    return (t and t ~= "PAGE_" .. key:upper()) and t or tostring(key or "?")
end
function Features.KindText(k) return L["FEAT_KIND_" .. tostring(k or "other"):upper()] or tostring(k) end
function Features.PrioText(p) return L["FEAT_PRIO_" .. (tonumber(p) or 1)] or tostring(p) end

function Features.Settings()
    local s = ns.Database.Settings()
    s.features = s.features or {}
    local f = s.features
    if f.inboxToast == nil then f.inboxToast = true end
    f.queue = f.queue or {}
    f.mine = f.mine or {}
    f.draft = f.draft or {}
    return f
end

local function on() return ns.Database.Settings().modules.features ~= false end
Features.On = on

---------------------------------------------------------------------------
-- Receivers (the same officers who get bug reports)
---------------------------------------------------------------------------
function Features.IsReceiver(key) return ns.Bugs.IsReceiver(key) end

local function hasAck(r, key)
    if type(r.acked) ~= "table" then return false end
    for k in pairs(r.acked) do if Names.Same(k, key) then return true end end
    return false
end

local function allOfficers(skip)
    local out = {}
    for key in pairs(ns.Guild.members or {}) do
        if not Names.Same(key, Names.Me()) and not (skip and Names.Same(key, skip)) and ns.Guild.IsOfficer(key) then
            out[#out + 1] = key
        end
    end
    return out
end

-- done when every officer of the roster confirmed it (unknown roster: never)
local function delivered(r)
    if not next(ns.Guild.members or {}) then return false end
    for _, key in ipairs(allOfficers(r.from)) do
        if not hasAck(r, key) then return false end
    end
    return true
end
Features.Delivered = delivered

---------------------------------------------------------------------------
-- Building and sending
---------------------------------------------------------------------------
local function clean(v, n, keepLines)
    v = tostring(v or ""):gsub("|", "")
    if keepLines then v = v:gsub("\r", ""):gsub("\n\n\n+", "\n\n") else v = v:gsub("[\r\n]+", " ") end
    v = v:gsub("^%s+", ""):gsub("%s+$", "")
    return v:sub(1, n)
end

-- what is wrong with a draft (nil = fine)
function Features.Problem(d)
    if clean(d.title, MAX_TITLE) == "" then return L.FEAT_ERR_TITLE end
    if #clean(d.text, MAX_TEXT, true) < MIN_TEXT then return L.FEAT_ERR_TEXT:format(MIN_TEXT) end
    return nil
end

function Features.Build(d)
    local _, class = ns.Call(UnitClass, "player")
    local me = Names.Me() or "?"
    local kind = d.kind
    local okKind = false
    for _, k in ipairs(Features.KINDS) do if k == kind then okKind = true end end
    local area = d.area
    local okArea = false
    for _, a in ipairs(Features.AREAS) do if a == area then okArea = true end end
    local why = clean(d.why, MAX_WHY, true)
    local t = ns.Now()
    return { id = ("fr:%s:%d"):format(me, t), ti = clean(d.title, MAX_TITLE), x = clean(d.text, MAX_TEXT, true),
        w = why ~= "" and why or nil, kd = okKind and kind or "new", ar = okArea and area or "general",
        p = math.max(1, math.min(3, tonumber(d.prio) or 1)), v = ns.version, c = class,
        lv = ns.Call(UnitLevel, "player"), t = t }
end

local function enqueue(r)
    local q = Features.Settings().queue
    for _, x in ipairs(q) do if x.id == r.id then return x end end
    q[#q + 1] = r
    while #q > MAX_QUEUE do table.remove(q, 1) end
    return r
end

-- an officer who got a request (or filed his own) hands it on to the other officers
function Features.Relay(r, fromKey, got)
    if type(r) ~= "table" or type(r.id) ~= "string" then return end
    local copy = {}
    for k, v in pairs(r) do if k ~= "sentAt" and k ~= "acked" then copy[k] = v end end
    copy.from = fromKey
    copy.relay = true
    copy.queuedAt = ns.Now()
    copy.acked = {}
    if got then copy.acked[got] = true end
    if delivered(copy) then return end
    enqueue(copy)
    Features.Flush(true)
end

-- the own list ("You sent …"): title, time, delivered
local function remember(r)
    local mine = Features.Settings().mine
    table.insert(mine, 1, { id = r.id, ti = r.ti, t = r.t })
    while #mine > MAX_MINE do table.remove(mine) end
end

function Features.Submit(d)
    if not on() then ns.Print(L.FEAT_MODULE_OFF); return false end
    if not IsInGuild() then ns.Print(L.FEAT_NO_GUILD); return false end
    if Features.Problem(d) then return false end
    local r = Features.Build(d)
    if Features.testing then
        ns.Print(L.TEST_TAG .. " " .. L.FEAT_TEST_NOT_SENT)
        return true
    end
    remember(r)
    wipe(Features.Settings().draft)
    if Features.IsReceiver() and ns.FeatureInbox then
        ns.FeatureInbox.Receive(r, Names.Me())
        Features.Settings().mine[1].done = true
        ns.Print(L.FEAT_FILED_SELF)
        Features.Relay(r, Names.Me())
        return true
    end
    r.queuedAt = ns.Now()
    enqueue(r)
    Features.Flush(true)
    ns.Print(#ns.Bugs.Targets() > 0 and L.FEAT_SENT or L.FEAT_QUEUED)
    return true
end

function Features.Flush(force)
    local q = Features.Settings().queue
    if #q == 0 or not IsInGuild() then return 0 end
    for i = #q, 1, -1 do
        local t = q[i].queuedAt or q[i].t
        if (type(t) == "number" and ns.Now() - t > MAX_AGE) or delivered(q[i]) then table.remove(q, i) end
    end
    local names, keys = ns.Bugs.Targets()
    if #names == 0 then return 0 end
    local sent = 0
    for _, r in ipairs(q) do
        if force or not r.sentAt or ns.Now() - r.sentAt > RESEND then
            local any = false
            r.tries = type(r.tries) == "table" and r.tries or {}
            for i, name in ipairs(names) do
                local key = keys[i]
                -- an officer who never answers (no addon, an old one) gets it MAX_TRIES
                -- times, then no more – it used to go out every 3 minutes for 30 days
                local n = tonumber(r.tries[key]) or 0
                if not hasAck(r, key) and not (r.from and Names.Same(key, r.from)) and n < MAX_TRIES then
                    local out = {}
                    for k, v in pairs(r) do if k ~= "sentAt" and k ~= "acked" and k ~= "queuedAt" and k ~= "tries" then out[k] = v end end
                    Comm.Send("RQ", { r = out }, "WHISPER", { target = name, priority = "normal" })
                    r.tries[key] = n + 1
                    any = true
                end
            end
            if any then r.sentAt = ns.Now(); sent = sent + 1 end
        end
    end
    return sent
end

-- receipt of an officer
Comm.Register("RQA", function(data, sender, channel)
    if channel ~= "WHISPER" or type(data.id) ~= "string" or not ns.Guild.IsOfficer(sender) then return end
    local q = Features.Settings().queue
    for i = #q, 1, -1 do
        local r = q[i]
        if r.id == data.id then
            r.acked = type(r.acked) == "table" and r.acked or {}
            local first = next(r.acked) == nil
            r.acked[sender] = true
            if first and not r.relay then
                ns.Print(L.FEAT_DELIVERED:format(Names.Display(sender)))
                for _, m in ipairs(Features.Settings().mine) do if m.id == r.id then m.done = true end end
            end
            if delivered(r) then table.remove(q, i) end
        end
    end
end)

-- an officer comes online: waiting ideas go out right away (Ben: instant)
local officersOnline = {}
ns.On("LG_ROSTER", function()
    local fresh = ns.Bugs and ns.Bugs.NewOfficerOnline(officersOnline)
    if fresh and #Features.Settings().queue > 0 then
        ns.Debounce("feature-flush", 4, function() Features.Flush(true) end)
    end
end)

---------------------------------------------------------------------------
-- Dialog
---------------------------------------------------------------------------
-- multi-line input with placeholder and letter count
local function textArea(parent, height, maxLetters, placeholder)
    local box = UI.Panel(parent, "input", "border")
    box:SetHeight(height)
    box:EnableMouse(true)
    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", 8, -6); scroll:SetPoint("BOTTOMRIGHT", -8, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetWidth(300)
    if edit.SetMaxLetters then edit:SetMaxLetters(maxLetters) end
    Theme.SetFont(edit, Theme.Font(), Theme.FontSize(12), "")
    edit:SetTextColor(Theme.Color("text"))
    scroll:SetScrollChild(edit)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, (edit:GetHeight() or 0) - (self:GetHeight() or 0))
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 20)))
    end)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    box:SetScript("OnSizeChanged", function(_, w) edit:SetWidth(math.max(50, (w or 316) - 16)) end)
    box.placeholder = UI.Text(box, 12, "muted"); box.placeholder:SetPoint("TOPLEFT", 9, -7); box.placeholder:SetPoint("RIGHT", -9, 0)
    box.placeholder:SetWordWrap(true); box.placeholder:SetJustifyV("TOP")
    box.placeholder:SetText(placeholder or "")
    box.count = UI.Text(box, 10, "muted", "RIGHT"); box.count:SetPoint("BOTTOMRIGHT", -6, 4)
    local function counter()
        local n = #(edit:GetText() or "")
        box.count:SetText(n > 0 and ("%d / %d"):format(n, maxLetters) or "")
        box.placeholder:SetShown(n == 0)
    end
    edit:SetScript("OnTextChanged", function(self, user) counter(); if box.onChange then box.onChange(self:GetText(), user) end end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(Theme.Color("accent")) end)
    edit:SetScript("OnEditFocusLost", function() box:SetBackdropBorderColor(Theme.Color("border")) end)
    -- keep the cursor in view while typing
    edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
        y = -(y or 0); h = h or 14
        local top, view = scroll:GetVerticalScroll() or 0, scroll:GetHeight() or height
        if y < top then scroll:SetVerticalScroll(y) elseif y + h > top + view then scroll:SetVerticalScroll(y + h - view) end
    end)
    box.edit = edit
    function box:Get() return edit:GetText() or "" end
    function box:Set(v) edit:SetText(v or ""); counter() end
    counter()
    return box
end

local dialog
local W, H = 600, 620

local function label(parent, text, optional, y)
    local t = UI.Text(parent, 12, "text")
    t:SetPoint("TOPLEFT", 18, y)
    t:SetText(text .. (optional and Theme.HexColor("muted", "  " .. L.FEAT_OPTIONAL) or ""))
    return t
end

local function createDialog()
    local d = UI.Panel(UIParent, "bg", "border")
    dialog = d
    d.draft = {}   -- the widgets read it while being built (ShowDialog sets the real one)
    d.lgTitleH = 58   -- below the kicker and title
    UI.Float(d, "DIALOG")
    d:SetSize(W, H)
    d:SetPoint("CENTER")
    d:SetClampedToScreen(true)
    d:EnableMouse(true)
    d:SetMovable(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    d.tile = UI.Panel(d, "input", "accent"); d.tile:SetSize(34, 34); d.tile:SetPoint("TOPLEFT", 18, -16)
    d.icon = UI.Icon(d.tile, "sparkles", 18, "accent"); d.icon:SetPoint("CENTER")
    d.kicker = UI.Text(d, 11, "accent", nil, nil, true); d.kicker:SetPoint("TOPLEFT", 62, -16)
    d.kicker:SetText(ns.Upper(L.FEAT_KICKER))
    d.title = UI.Text(d, 18, "text", nil, nil, true); d.title:SetPoint("TOPLEFT", 62, -30)
    d.title:SetText(L.FEAT_TITLE)
    d.close = UI.IconButton(d, "x", 18, function() d:Hide() end); d.close:SetPoint("TOPRIGHT", -10, -10)
    local inner = W - 36

    label(d, L.FEAT_F_TITLE, false, -66)
    d.name = UI.EditBox(d, inner, 28, L.FEAT_F_TITLE_PH)
    d.name:SetPoint("TOPLEFT", 18, -84)
    if d.name.SetMaxLetters then d.name:SetMaxLetters(MAX_TITLE) end

    -- kind (segmented) and area (dropdown) side by side
    label(d, L.FEAT_F_KIND, false, -124)
    local kinds = {}
    for _, k in ipairs(Features.KINDS) do kinds[#kinds + 1] = { value = k, text = Features.KindText(k) } end
    d.kind = UI.Segmented(d, 300, kinds, function() return d.draft.kind end, function(v) d.draft.kind = v end)
    d.kind:SetPoint("TOPLEFT", 18, -144)
    local areaLabel = UI.Text(d, 12, "text"); areaLabel:SetPoint("TOPLEFT", 336, -124); areaLabel:SetText(L.FEAT_F_AREA)
    d.area = UI.Dropdown(d, inner - 318, function()
        local items = {}
        for _, a in ipairs(Features.AREAS) do items[#items + 1] = { value = a, text = Features.AreaText(a) } end
        return items
    end, function() return d.draft.area end, function(v) d.draft.area = v end)
    d.area:SetPoint("TOPLEFT", 336, -142)
    d.area.menuWidth = inner - 318

    label(d, L.FEAT_F_TEXT, false, -184)
    d.text = textArea(d, 150, MAX_TEXT, L.FEAT_F_TEXT_PH)
    d.text:SetPoint("TOPLEFT", 18, -202); d.text:SetWidth(inner)

    label(d, L.FEAT_F_WHY, true, -366)
    d.why = textArea(d, 76, MAX_WHY, L.FEAT_F_WHY_PH)
    d.why:SetPoint("TOPLEFT", 18, -384); d.why:SetWidth(inner)

    label(d, L.FEAT_F_PRIO, false, -474)
    local prios = {}
    for _, p in ipairs(Features.PRIOS) do prios[#prios + 1] = { value = p, text = Features.PrioText(p) } end
    d.prio = UI.Segmented(d, inner, prios, function() return d.draft.prio end, function(v) d.draft.prio = v end)
    d.prio:SetPoint("TOPLEFT", 18, -494)

    -- who gets it / what is sent; the reason when something is missing
    d.status = UI.Text(d, 11, "textDim"); d.status:SetPoint("TOPLEFT", 18, -530); d.status:SetWidth(inner)
    d.status:SetWordWrap(true); d.status:SetJustifyV("TOP")

    d.send = UI.Button(d, L.FEAT_SEND, 150, 28, function() Features.SendFromDialog() end, "sparkles")
    d.send:SetPoint("BOTTOMRIGHT", -18, 16)
    UI.AccentButton(d.send)
    d.cancel = UI.Button(d, L.FEAT_LATER, 110, 28, function() d:Hide() end)
    d.cancel:SetPoint("RIGHT", d.send, "LEFT", -8, 0)
    d.cancel.tip = { L.FEAT_LATER_TIP }
    d.sends = UI.Text(d, 11, "muted"); d.sends:SetPoint("BOTTOMLEFT", 18, 24)
    d.sends:SetPoint("RIGHT", d.cancel, "LEFT", -12, 0); d.sends:SetWordWrap(false)
    d.sends:SetText(L.FEAT_SENDS)

    -- the draft survives closing the dialog and a reload
    d.name.onChange = function(_, v) if d.draft then d.draft.title = v end end
    d.text.onChange = function(v) if d.draft then d.draft.text = v end end
    d.why.onChange = function(v) if d.draft then d.draft.why = v end end
    d:SetScript("OnHide", function()
        d.name:ClearFocus(); d.text.edit:ClearFocus(); d.why.edit:ClearFocus()
        -- a test form closed without sending: the next form is a real one again
        if Features.testing then Features.testing = false; d.testDraft = nil end
    end)
    d:Hide()
end

local function statusText()
    local f = Features.Settings()
    local waiting = 0
    for _, r in ipairs(f.queue) do if not r.relay then waiting = waiting + 1 end end
    local who
    if Features.IsReceiver() then who = L.FEAT_STATUS_SELF
    elseif #ns.Bugs.Targets() > 0 then who = L.FEAT_STATUS_ONLINE:format(#ns.Bugs.Targets())
    else who = L.FEAT_STATUS_QUEUE end
    local mine = #f.mine > 0 and ("  " .. Theme.HexColor("muted", L.FEAT_STATUS_MINE:format(#f.mine, waiting))) or ""
    return who .. mine
end

-- area: the page that is open in the main window (when it is one of ours)
local function openArea()
    local cur = ns.Window.CurrentKey and ns.Window.CurrentKey()
    if cur == "appearance" or cur == "general" then return "look" end
    for _, a in ipairs(Features.AREAS) do if a == cur then return a end end
    return nil
end

-- first: opened by itself once (the announcement) – adds where to find it later
function Features.ShowDialog(area, first)
    if not on() then ns.Print(L.FEAT_MODULE_OFF); return end
    if not dialog then createDialog() end
    local d = dialog
    -- a test uses its own draft (the real one stays as it is)
    d.draft = Features.testing and (d.testDraft or {}) or Features.Settings().draft
    if Features.testing then d.testDraft = d.draft end
    local dr = d.draft
    dr.kind = dr.kind or "new"
    dr.prio = dr.prio or 2
    dr.area = area or dr.area or openArea() or "general"
    d.name:SetText(dr.title or "")
    d.text:Set(dr.text)
    d.why:Set(dr.why)
    d.kind:Refresh(); d.prio:Refresh(); d.area:Refresh()
    d.kicker:SetText(ns.Upper(L.FEAT_KICKER) .. (Features.testing and ("  " .. L.TEST_TAG) or ""))
    d.status:SetTextColor(Theme.Color("textDim"))
    d.status:SetText(statusText() .. (first and ("  " .. Theme.HexColor("muted", L.FEAT_ANNOUNCE_LINE)) or ""))
    d:Show()
    d:Raise()
    if (dr.title or "") == "" then d.name:SetFocus() end
end

function Features.SendFromDialog()
    local d = dialog
    if not d then return end
    local problem = Features.Problem(d.draft)
    if problem then
        d.status:SetTextColor(Theme.Color("bad"))
        d.status:SetText(problem)
        if clean(d.draft.title, MAX_TITLE) == "" then d.name:SetFocus() else d.text.edit:SetFocus() end
        return
    end
    if Features.Submit(d.draft) then
        if Features.testing then Features.testing = false; d.testDraft = nil end
        d:Hide()
    end
end

-- the draft as a copy text (also for the inbox: GitHub-ready Markdown)
function Features.CopyText(r, fromName)
    local lines = {
        "## " .. (r.ti or "?"),
        ("**%s** · %s · %s"):format(Features.KindText(r.kd), Features.AreaText(r.ar), Features.PrioText(r.p)),
        ("From %s (%s, level %s) · v%s · %s"):format(fromName or "?", r.c and ns.ClassName(r.c) or "?", tostring(r.lv or "?"),
            tostring(r.v or "?"), ns.Date(r.t)),
        "",
        "### What should it do?",
        r.x or "",
    }
    if r.w and r.w ~= "" then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "### Why would it help?"
        lines[#lines + 1] = r.w
    end
    return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Once per account: the form opens by itself a single time ("you can send
-- ideas now"); afterwards only the buttons and /lg idea open it
---------------------------------------------------------------------------
function Features.Announce(force)
    local f = Features.Settings()
    if (f.announced and not force) or not on() or not IsInGuild() then return end
    f.announced = ns.Now()
    ns.Print(L.FEAT_ANNOUNCE_CHAT)
    Features.ShowDialog(nil, true)
end

ns.On("LG_READY", function()
    -- after the login noise (what's new, setup hint): 45 s, never in combat
    ns.After(45, function() ns.AfterCombat("feature-announce", function() Features.Announce() end) end)
    ns.After(10, function() Features.Flush() end)
end)

---------------------------------------------------------------------------
-- Tests (nothing sent or stored)
---------------------------------------------------------------------------
function Features.Test()
    Features.testing = true
    Features.ShowDialog()
end

function Features.TestAnnounce()
    local f = Features.Settings()
    local was = f.announced
    Features.testing = true
    Features.Announce(true)
    f.announced = was
end

function Features.Report()
    local f = Features.Settings()
    local inbox = ns.FeatureInbox and ns.FeatureInbox.Count() or 0
    ns.Print(L.TEST_TAG .. " " .. L.FEAT_DIAG:format(#f.mine, #f.queue, #ns.Bugs.Targets(), tostring(Features.IsReceiver()),
        inbox, f.announced and ns.Date(f.announced) or "–"))
end
