-- Cooldown requests: a click on someone's cooldown (click action "request")
-- asks them for it – always for yourself ("Thornbark asks you for Innervate").
-- Their addon shows the request in one of three looks and marks your raid /
-- party frame with the spell's icon and a glow:
--   line   one slim line (icon, spell, who asks, a draining bar)
--   tag    a big glowing icon with the seconds left and two short lines
--   flash  icon and text in the middle of the screen, no background (like a proc)
-- The request has its own place on screen (unlock mode: "Cooldown requests").
-- Players without the addon get the whisper text instead.
--   CDR  { i = spell id }   whisper, our own addon only
-- Requests are never put into the notification history.
-- The game holds addon messages back in boss fights: a request is not sent
-- there (and one still queued is dropped after 15 s – a late one only confuses).
-- Settings: Cooldowns › Requests (own tab with a live preview).
local _, ns = ...
local L, Names, UI, Comm, Theme = ns.L, ns.Names, ns.UI, ns.Comm, ns.Theme
local Spells = ns.CooldownSpells

local Req = {}
ns.CooldownRequests = Req

local EXPIRES = 15          -- seconds a request may wait in the send queue
local MAX_SHOWN = 3         -- requests on screen at once (newest on top)
local GOLD = { 1, 0.79, 0.29 }

Req.STYLES = { "line", "tag", "flash" }
Req.POINTS = { "CENTER", "LEFT", "RIGHT", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
Req.GLOW_DEFAULT = { style = "shine", mode = "default", lines = 8, thickness = 2, speed = 5 }

local DEFAULTS = {
    enabled = true, style = "flash", duration = 10, iconSize = 0, grow = "LEFT", sound = true, whisper = true,
    marker = true, size = 22, point = "RIGHT", x = -4, y = 0, frameGlow = false,
}
function Req.Settings()
    local cd = ns.Database.Settings().cd
    local r = cd.req
    if type(r) ~= "table" then r = {}; cd.req = r end
    for k, v in pairs(DEFAULTS) do if r[k] == nil then r[k] = v end end
    -- the first version kept the switch as a notification type
    if cd.reqPopup == false and not r.popupMigrated then r.enabled = false end
    r.popupMigrated = true
    local ok = false
    for _, s in ipairs(Req.STYLES) do if r.style == s then ok = true end end
    if not ok then r.style = "flash" end
    -- center flash and a shining glow by default (once, also for the first testers)
    if not r.v2 then
        r.v2 = true
        r.style = "flash"
        r.glow = nil
    end
    return r
end
local function S() return Req.Settings() end
Req.GlowGet, Req.GlowSet = ns.Glows.Store(S, "glow", Req.GLOW_DEFAULT)

local function unitFor(name)
    if not name or name == "" then return nil end
    local key = Names.Key(name)
    if Names.Same(key, Names.Me()) then return "player" end
    return ns.UnitForKey and ns.UnitForKey(key) or nil
end

local function colored(name, class)
    local shown = Names.Display(name)
    return class and ns.ColorName(shown, class) or shown
end

local function boltIcon(spell) return (spell and Spells.Icon(spell)) or 134400 end

---------------------------------------------------------------------------
-- One request in one of the three looks. Used on screen and in the preview.
-- item:Fill(style, data) data = { spell, from, class, left, total }
---------------------------------------------------------------------------
local function makeItem(parent)
    local f = CreateFrame("Button", nil, parent)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetTexture(Theme.WHITE)
    f.edge = {}
    for i = 1, 4 do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetTexture(Theme.WHITE)
        f.edge[i] = t
    end
    f.iconBox = CreateFrame("Frame", nil, f)
    f.iconBorder = f.iconBox:CreateTexture(nil, "BORDER")
    f.iconBorder:SetTexture(Theme.WHITE)
    f.iconBorder:SetAllPoints()
    f.icon = f.iconBox:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    Theme.Crop(f.icon)
    f.badge = UI.Text(f.iconBox, 10, "gold", "CENTER", nil, true)
    f.badgeBg = f.iconBox:CreateTexture(nil, "OVERLAY")
    f.badgeBg:SetTexture(Theme.WHITE)
    f.title = UI.Text(f, 13, "gold", nil, nil, true)
    f.title:SetWordWrap(false)
    f.sub = UI.Text(f, 11, "muted", nil, nil, true)
    f.sub:SetWordWrap(false)
    f.bar = f:CreateTexture(nil, "ARTWORK")
    f.bar:SetTexture(Theme.WHITE)
    f.bar:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    return f
end

local function edges(f, on, r, g, b)
    local e = f.edge
    if not on then for i = 1, 4 do e[i]:Hide() end; return end
    for i = 1, 4 do e[i]:ClearAllPoints(); e[i]:SetVertexColor(r, g, b, 1); e[i]:Show() end
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
end

local function textWidth(fs)
    local w = fs:GetStringWidth()
    return ns.Num(w) and w or 0
end

local function fill(f, style, d)
    f.style = style
    f.icon:SetTexture(boltIcon(d.spell))
    f.iconBorder:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    local spellName = Spells.Name(d.spell) or "?"
    local who = colored(d.from, d.class)
    local forWho = who
    local asks = L.CD_REQ_ASKS:format(who)
    for _, x in ipairs({ f.iconBox, f.title, f.sub, f.bar, f.badge, f.badgeBg }) do x:ClearAllPoints() end
    f.title:SetJustifyH("LEFT"); f.sub:SetJustifyH("LEFT")
    if style == "line" then
        f:SetSize(300, 34)
        f.bg:SetAllPoints(); f.bg:SetVertexColor(0.114, 0.106, 0.102, 0.95); f.bg:Show()
        edges(f, true, GOLD[1], GOLD[2], GOLD[3])
        f.iconBox:SetSize(26, 26); f.iconBox:SetPoint("LEFT", 4, 0)
        Theme.SetFont(f.title, Theme.Font(true), 13, "", true)
        f.title:SetText(spellName)
        f.title:SetPoint("LEFT", f.iconBox, "RIGHT", 8, 0)
        f.sub:SetText(L.CD_REQ_BY:format(forWho))
        f.sub:SetPoint("RIGHT", -10, 0)
        f.sub:SetJustifyH("RIGHT")
        f.title:SetPoint("RIGHT", f.sub, "LEFT", -8, 0)
        f.bar:SetPoint("BOTTOMLEFT", 1, 1); f.bar:SetHeight(2); f.bar:Show()
        f.badge:Hide(); f.badgeBg:Hide()
        f.barW = 298
    elseif style == "flash" then
        f.bg:Hide()
        edges(f, false)
        f.iconBox:SetSize(52, 52); f.iconBox:SetPoint("TOP", 0, -4)
        Theme.SetFont(f.title, Theme.Font(true), 16, "OUTLINE", true)
        f.title:SetText(spellName)
        f.title:SetJustifyH("CENTER")
        f.title:SetPoint("TOP", f.iconBox, "BOTTOM", 0, -6)
        -- only the name under the spell: side by side the icons stay close
        f.sub:SetText(who)
        f.sub:SetJustifyH("CENTER")
        f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -2)
        f.bar:Hide(); f.badge:Hide(); f.badgeBg:Hide()
        -- as wide as its widest line (at least the icon)
        local w = math.ceil(math.max(56, textWidth(f.title), textWidth(f.sub)) + 4)
        f.title:SetWidth(w); f.sub:SetWidth(w)
        f:SetSize(w, 100)
    else   -- tag
        f.bg:ClearAllPoints()
        f.bg:SetPoint("TOPLEFT", 54, -4); f.bg:SetPoint("BOTTOMRIGHT", 0, 4)
        f.bg:SetVertexColor(0.07, 0.067, 0.063, 0.85); f.bg:Show()
        edges(f, false)
        f.iconBox:SetSize(44, 44); f.iconBox:SetPoint("LEFT", 2, 0)
        Theme.SetFont(f.title, Theme.Font(true), 14, "", true)
        f.title:SetText(spellName)
        f.title:SetPoint("TOPLEFT", f.bg, "TOPLEFT", 8, -5)
        f.title:SetPoint("RIGHT", -6, 0)
        f.sub:SetText(asks)
        f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -2)
        f.sub:SetPoint("RIGHT", -6, 0)
        f.bar:SetPoint("TOPLEFT", f.bg, "TOPLEFT", 0, 0); f.bar:SetPoint("BOTTOMLEFT", f.bg, "BOTTOMLEFT", 0, 0); f.bar:SetWidth(2); f.bar:Show()
        f.badgeBg:SetPoint("BOTTOMRIGHT", f.iconBox, "BOTTOMRIGHT", 4, -4); f.badgeBg:SetSize(18, 13)
        f.badgeBg:SetVertexColor(0.07, 0.067, 0.063, 1); f.badgeBg:Show()
        f.badge:SetPoint("CENTER", f.badgeBg, "CENTER", 0, 0); f.badge:Show()
        f.barW = nil
        -- as wide as its text
        f:SetSize(math.ceil(54 + 8 + math.max(textWidth(f.title), textWidth(f.sub)) + 10), 48)
    end
    -- the icon glows in the tag and flash looks (the request's own glow)
    if style ~= "line" then ns.Glows.ApplySpec(f.iconBox, Req.GlowGet()) else ns.Glows.Stop(f.iconBox) end
    f.total, f.left = d.total or 10, d.left or d.total or 10
    Req.Tick(f, f.left)
end

-- the time left: the line's bar, the tag's seconds
function Req.Tick(f, left)
    left = math.max(0, left)
    if f.style == "line" and f.barW then
        f.bar:SetWidth(math.max(0.5, f.barW * math.min(1, left / math.max(0.1, f.total))))
    elseif f.style == "tag" then
        f.badge:SetText(tostring(math.ceil(left)))
    end
end

---------------------------------------------------------------------------
-- On screen: up to three requests under the "Cooldown requests" anchor
---------------------------------------------------------------------------
local shown, pool = {}, {}
Req.shown = shown

local function holder() return _G.LiebeGruesseAnchor_cdRequest or UIParent end

-- the icon of each look at its own size; with "Icon size" 0 as big as the active buffs' icons
local STYLE_ICON = { line = 26, tag = 44, flash = 52 }
function Req.IconSize()
    local own = tonumber(S().iconSize) or 0
    if own > 0 then return own end
    local B = ns.CooldownBuffs
    local size = B and B.Settings and tonumber(B.Settings().size)
    return size or 41
end
function Req.Scale(style)
    return math.max(0.3, math.min(3, Req.IconSize() / (STYLE_ICON[style or S().style] or 44)))
end

-- side by side like the active buffs: the first at the anchor, each new one
-- further left (or right); the oldest goes when there are more than three
local GAP = 4
local function layout()
    local h = holder()
    local left = S().grow ~= "RIGHT"
    local x = 0
    for _, f in ipairs(shown) do
        local sc = Req.Scale(f.style)
        f:SetScale(sc)
        f:ClearAllPoints()
        local w = (f:GetWidth() or 100)
        if h == UIParent then
            f:SetPoint("TOP", UIParent, "CENTER", (left and -x or x) / sc, 220 / sc)
        elseif left then
            f:SetPoint("TOPRIGHT", h, "TOPRIGHT", -x / sc, 0)
        else
            f:SetPoint("TOPLEFT", h, "TOPLEFT", x / sc, 0)
        end
        x = x + w * sc + GAP
    end
end

local function remove(f)
    for i, o in ipairs(shown) do if o == f then table.remove(shown, i) break end end
    ns.Glows.Stop(f.iconBox)
    ns.OnUpdate(f, "Requests.lua:item", nil)
    f:Hide()
    pool[#pool + 1] = f
    layout()
end

local function onUpdate(f)
    local left = f.ends - GetTime()
    if left <= 0 then remove(f); return end
    Req.Tick(f, left)
    if left < 0.6 then f:SetAlpha(left / 0.6) end
end

-- (safety net: also gone when the frame was hidden and its timer did not run)
local function expireLater(f, dur)
    local ends = f.ends
    ns.After(dur + 0.1, function() if f.ends == ends and f:IsShown() then remove(f) end end)
end

local lastSound = 0
function Req.ShowRequest(spell, from, class, sample)
    local dur = math.max(3, math.min(30, tonumber(S().duration) or 10))
    -- asked again (same player, same spell): the shown one starts again, no second one
    local key = Names.Key(from or "") or tostring(from)
    for _, o in ipairs(shown) do
        if o.spell == spell.id and o.fromKey == key then
            o.ends = GetTime() + dur
            o.total = dur
            o:SetAlpha(1)
            expireLater(o, dur)
            return o
        end
    end
    local f = table.remove(pool)
    if not f then
        f = makeItem(UIParent)
        f:SetFrameStrata("HIGH")
        f:RegisterForClicks("AnyUp")
        f:SetScript("OnClick", function(self) remove(self) end)
    end
    fill(f, S().style, { spell = spell, from = from, class = class, total = dur, left = dur })
    f.spell, f.fromKey = spell.id, key
    f.ends = GetTime() + dur
    f:SetAlpha(1)
    f:Show()
    shown[#shown + 1] = f
    while #shown > MAX_SHOWN do remove(shown[1]) end
    layout()
    ns.OnUpdate(f, "Requests.lua:item", onUpdate)
    expireLater(f, dur)
    -- the sound at most every 3 s (several requests at once ring once)
    if S().sound and not sample and GetTime() - lastSound > 3 then lastSound = GetTime(); ns.Sound("ping") end
    return f
end

function Req.HideRequests(spellId)
    for i = #shown, 1, -1 do
        if not spellId or shown[i].spell == spellId then remove(shown[i]) end
    end
end

---------------------------------------------------------------------------
-- The frame icon: the spell's icon on the asking player's unit frame, at the
-- chosen point; optionally the whole frame glows
---------------------------------------------------------------------------
local markers = {}   -- [unit frame] = marker
Req.markers = markers

local function makeMarker(parent)
    local f = CreateFrame("Frame", nil, parent or UIParent)
    f:EnableMouse(false)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetPoint("TOPLEFT", -1, 1)
    f.bg:SetPoint("BOTTOMRIGHT", 1, -1)
    f.bg:SetTexture(Theme.WHITE)
    f.bg:SetVertexColor(0, 0, 0, 0.85)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    Theme.Crop(f.icon)
    -- a frame over the whole unit frame for "the frame glows"
    f.cover = CreateFrame("Frame", nil, parent or UIParent)
    f.cover:EnableMouse(false)
    f:Hide()
    return f
end

-- places a marker on a frame with the settings (screen and preview)
local function placeMarker(f, frame, spell)
    local s = S()
    f:SetSize(s.size, s.size)
    f:ClearAllPoints()
    f:SetPoint(s.point, frame, s.point, s.x or 0, s.y or 0)
    f:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    f.icon:SetTexture(boltIcon(spell))
    f:SetShown(s.marker ~= false)
    if s.marker ~= false then ns.Glows.ApplySpec(f, Req.GlowGet()) else ns.Glows.Stop(f) end
    f.cover:ClearAllPoints()
    f.cover:SetAllPoints(frame)
    f.cover:SetFrameLevel((frame:GetFrameLevel() or 1) + 19)
    if s.frameGlow then
        f.cover:Show()
        ns.Glows.ApplySpec(f.cover, Req.GlowGet())
    else
        ns.Glows.Stop(f.cover)
        f.cover:Hide()
    end
end

local function hideMarker(f)
    if not f then return end
    ns.Glows.Stop(f); ns.Glows.Stop(f.cover)
    f.spell, f.till = nil, nil
    f:Hide(); f.cover:Hide()
end

function Req.HideMarkers(spellId)
    for _, f in pairs(markers) do
        if not spellId or f.spell == spellId then hideMarker(f) end
    end
end

function Req.ShowMarker(unit, spell, seconds)
    local s = S()
    if s.marker == false and not s.frameGlow then return nil end
    local Bars = ns.CooldownBars
    local frame = Bars and Bars.UnitFrame and Bars.UnitFrame(unit)
    if not frame then return nil end
    local f = markers[frame]
    if not f then f = makeMarker(); f:SetFrameStrata("HIGH"); f.cover:SetFrameStrata("HIGH"); markers[frame] = f end
    placeMarker(f, frame, spell)
    f.spell = spell.id
    local till = GetTime() + seconds
    f.till = till
    ns.After(seconds, function() if f.till == till then hideMarker(f) end end)
    return f
end

---------------------------------------------------------------------------
-- A request arrives (or a sample)
---------------------------------------------------------------------------
-- from: the asking player's name; sample: preview (shown even when switched off)
function Req.Show(spell, from, class, sample)
    if not sample and not S().enabled then return nil end
    local f = Req.ShowRequest(spell, from, class, sample)
    -- the icon goes on the asking player's frame
    local unit = unitFor(from) or (sample and "player") or nil
    local marker = unit and Req.ShowMarker(unit, spell, math.max(3, tonumber(S().duration) or 10)) or nil
    return f, marker
end

-- Preview on screen (settings): a request from a sample druid, the icon on your own frame
function Req.Preview()
    local spell = Spells.byId[29166] or Spells.list[1]
    local _, marker = Req.Show(spell, "Salty Green", "DRUID", true)
    -- (on your frame: the sample asks "for you")
    if not marker then
        marker = Req.ShowMarker("player", spell, math.max(3, tonumber(S().duration) or 10))
        if not marker and (S().marker ~= false or S().frameGlow) then ns.Print(L.CD_REQ_NO_FRAME) end
    end
end

---------------------------------------------------------------------------
-- Live preview in the Requests tab: the look and three sample raid frames,
-- the asking one with its icon where the settings put it
---------------------------------------------------------------------------
local PREVIEW_FRAMES = { { "Thornbark", "DRUID" }, { "Rainsong", "SHAMAN" }, { "Brightmoor", "PRIEST" } }
function Req.PaintPreview(stage, now)
    local p = stage.reqPreview
    if not p then
        p = CreateFrame("Frame", nil, stage)
        p:SetPoint("TOPLEFT")
        p.item = makeItem(p)
        p.item:EnableMouse(false)
        p.frames = {}
        for i, def in ipairs(PREVIEW_FRAMES) do
            local uf = CreateFrame("Frame", nil, p)
            uf:SetSize(110, 40)
            uf.bg = uf:CreateTexture(nil, "BACKGROUND")
            uf.bg:SetAllPoints()
            uf.bg:SetTexture(Theme.WHITE)
            local r, g, b = ns.ClassColor(def[2])
            uf.bg:SetVertexColor(r * 0.35, g * 0.35, b * 0.35, 1)
            uf.name = UI.Text(uf, 10, "text", nil, nil, true)
            uf.name:SetPoint("TOPLEFT", 5, -5)
            uf.name:SetText(def[1])
            p.frames[i] = uf
        end
        p.marker = makeMarker(p)
        stage.reqPreview = p
    end
    p:Show()
    local spell = Spells.byId[29166] or Spells.list[1]
    local s = S()
    local dur = math.max(3, tonumber(s.duration) or 10)
    -- the timer runs in a loop, so the bar and seconds can be seen moving
    local left = dur - ((now or GetTime()) % dur)
    if p.item.style ~= s.style or p.fillRev ~= ns.Glows.rev then
        fill(p.item, s.style, { spell = spell, from = "Thornbark", class = "DRUID", total = dur, left = left })
        p.fillRev = ns.Glows.rev
    end
    p.item.total = dur
    Req.Tick(p.item, left)
    local sc = Req.Scale(s.style)
    p.item:SetScale(sc)
    local iw, ih = (p.item:GetWidth() or 200) * sc, (p.item:GetHeight() or 40) * sc
    local framesW = #p.frames * 110 + (#p.frames - 1) * 6
    local w = math.max(iw, framesW)
    p.item:ClearAllPoints()
    p.item:SetPoint("TOP", p, "TOPLEFT", w / 2 / sc, 0)
    for i, uf in ipairs(p.frames) do
        uf:ClearAllPoints()
        uf:SetPoint("TOPLEFT", p, "TOPLEFT", (w - framesW) / 2 + (i - 1) * 116, -(ih + 18))
    end
    -- the marker settings or the glow changed: placed again
    local sig = table.concat({ tostring(s.marker), s.size, s.point, s.x, s.y, tostring(s.frameGlow), ns.Glows.rev }, ":")
    if p.markerSig ~= sig then
        p.markerSig = sig
        placeMarker(p.marker, p.frames[1], spell)
    end
    local h = ih + 18 + 40
    p:SetSize(w, h)
    return w, h
end

---------------------------------------------------------------------------
-- Sending (the click action "request"): always for yourself
---------------------------------------------------------------------------
-- e: a bar entry { member, spell }; fill: the bars' template filler
local ASK_AGAIN = 10   -- seconds before the same player can be asked for the same spell again
local askedAt = {}
function Req.Send(e, fillText)
    local m, spell = e.member, e.spell
    local askKey = tostring(m.key) .. ":" .. spell.id
    if askedAt[askKey] and GetTime() - askedAt[askKey] < ASK_AGAIN then
        ns.Print(L.CD_REQ_WAIT:format(colored(m.name, m.class), math.ceil(ASK_AGAIN - (GetTime() - askedAt[askKey]))))
        return
    end
    askedAt[askKey] = GetTime()
    if m.fake or Names.Same(m.key, Names.Me()) then
        -- preview players and yourself: shown here, nothing is sent
        local _, class = ns.Call(UnitClass, "player")
        Req.Show(spell, Names.Unit("player") or "", class, true)
        return
    end
    local to = m.name
    if m.unit and UnitExists(m.unit) then to = Names.Unit(m.unit) or to end
    if m.speaks then
        if ns.AddonMessagesBlocked() then ns.Print(L.CD_REQ_BLOCKED); return end
        Comm.Send("CDR", { i = spell.id }, "WHISPER", { target = to, priority = "alert", expires = EXPIRES })
        ns.Print(L.CD_REQ_SENT:format(colored(m.name, m.class), Spells.Name(spell) or "?"))
    elseif S().whisper then
        -- no addon: the whisper text
        local s = ns.Database.Settings().cd
        ns.SendChat(fillText(s.whisperText or L.CD_WHISPER_DEFAULT, e), "WHISPER", to)
    else
        ns.Print(L.CD_REQ_NO_ADDON:format(colored(m.name, m.class)))
    end
end

Comm.Register("CDR", function(data, senderKey, channel, raw)
    if channel ~= "WHISPER" and channel ~= "LOCAL" then return end
    local spell = Spells.byId[Spells.Resolve(tonumber(data.i)) or 0]
    if not spell or not raw then return end
    -- only from the own group: strangers cannot ring the alarm
    local fromUnit = unitFor(raw)
    if not fromUnit and channel ~= "LOCAL" then return end
    local class = fromUnit and select(2, ns.Call(UnitClass, fromUnit)) or nil
    Req.Show(spell, raw, class)
end)

-- cast: the request is answered – its line and the frame icon go
local function onCast(_, unit, _, spellID)
    if ns.IsSecret(unit) or ns.IsSecret(spellID) or unit ~= "player" then return end
    if not next(markers) and #shown == 0 then return end
    local id = Spells.Resolve(spellID)
    if id then Req.HideMarkers(id); Req.HideRequests(id) end
end
local castFrame = CreateFrame("Frame")
if castFrame.RegisterUnitEvent and pcall(castFrame.RegisterUnitEvent, castFrame, "UNIT_SPELLCAST_SUCCEEDED", "player") then
    castFrame:SetScript("OnEvent", function(_, event, ...) ns.Safe(onCast, event, ...) end)
else
    ns.On("UNIT_SPELLCAST_SUCCEEDED", onCast)
end

-- its own place on screen (unlock mode); requests of the first version that
-- went into the notification history are taken out of it (once)
ns.On("LG_READY", function()
    local Log = ns.NotifyLog
    if Log and Log.Settings and not S().logPurged then
        S().logPurged = true
        local list = Log.Settings().list or {}
        for i = #list, 1, -1 do
            local e = list[i]
            if type(e) == "table" and (e.n == "cdreq" or tostring(e.k or ""):lower() == "cooldown request") then table.remove(list, i) end
        end
        ns.Fire("LG_NOTIFYLOG")
    end
    if not (ns.Movers and ns.Movers.Anchor) then return end
    ns.Movers.Anchor("cdRequest", L.CD_REQ_MOVER, { "CENTER", "CENTER", 0, 220 }, 300, 100, nil, {
        icon = "zap", scalable = false,
        settings = function() if ns.CooldownsPage and ns.CooldownsPage.OpenRequests then ns.CooldownsPage.OpenRequests() end end,
        onFollow = function() layout() end,
    })
end)
