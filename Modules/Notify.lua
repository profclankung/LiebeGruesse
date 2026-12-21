-- Notifications for guild milestones: level 10/20/…/60, epic loot, boss kills,
-- profession milestones, guild firsts, new members – and every other toast of
-- the addon (achievements, records, updates …). Each type has its own
-- settings: on/off, toast, chat line, sound, duration, look (compact line,
-- card, highlight with effects), colour, "click congratulates" and filters.
-- A reaction (congratulate, welcome) runs with a click on the toast (UI/Toast.lua).
-- The settings page shows a live preview of the real toasts with sample data.
-- The guild master and officers can also pop an announcement for the whole
-- guild (AN).
local _, ns = ...
local Notify = {}
ns.Notify = Notify
local UI, L, Names, Items, Theme, Comm = ns.UI, ns.L, ns.Names, ns.Items, ns.Theme, ns.Comm

local ICONS = { lvl = 136064, join = 136116, leave = 136116, boss = 135966, loot = 133784, prof = 136249, first = 236685, lc = 133785 }

---------------------------------------------------------------------------
-- Notification types. on = the old switch in settings.notify (kept, other
-- modules read some of them), get/set = the switch lives in another module.
-- style "auto": highlight for milestones (max level, 300, opts.big), else base.
---------------------------------------------------------------------------
local KINDS = {
    { key = "lvl", label = "NOTIFY_LEVEL", icon = "circle-arrow-up", on = "level", style = "auto", base = "compact", color = "orange",
      sound = "milestone", gz = true, group = true, feed = true, celebrate = true },
    { key = "prof", label = "NOTIFY_PROF", icon = "hammer", on = "prof", style = "auto", base = "card", color = "orange",
      sound = "milestone", gz = true, group = true, feed = true, celebrate = true },
    { key = "first", label = "NOTIFY_FIRSTS", icon = "trophy", on = "first", style = "highlight", color = "gold",
      sound = "milestone", gz = true, feed = true, celebrate = true },
    { key = "boss", label = "NOTIFY_BOSSES", icon = "skull", on = "boss", style = "card", color = "accent", sound = "none",
      group = true, feed = true },
    { key = "loot", label = "NOTIFY_LOOT", icon = "gem", on = "loot", style = "card", color = "epic", sound = "epic",
      gz = true, group = true, feed = true },
    { key = "join", label = "NOTIFY_JOINS", icon = "users", on = "join", style = "compact", color = "green", sound = "none",
      gz = true, group = true, feed = true },
    { key = "leave", label = "NOTIFY_LEAVES", icon = "users", on = "leave", style = "compact", color = "accent", sound = "none",
      group = true, feed = true },
    { key = "lc", label = "NOTIFY_LC", icon = "crown", on = "lc", style = "card", color = "epic", sound = "none",
      group = true, feed = true },
    { key = "announce", label = "NOTIFY_ANNOUNCE", icon = "megaphone", on = "announce", style = "highlight", color = "accent", badge = "!",
      sound = "milestone", chat = true },
    { key = "ach", label = "NTF_K_ACH", icon = "star", style = "card", color = "gold", sound = "default", group = true,
      get = function() return ns.Badges and ns.Badges.Settings().toast end,
      set = function(v) if ns.Badges then ns.Badges.Settings().toast = v end end },
    { key = "awards", label = "NOTIFY_AWARDS", icon = "crown", style = "highlight", color = "gold", sound = "default", celebrate = true,
      get = function() return ns.Database.Settings().community.awards ~= false end,
      set = function(v) ns.Database.Settings().community.awards = v end },
    { key = "update", label = "NOTIFY_UPDATE", icon = "circle-arrow-up", on = "update", style = "card", color = "accent", sound = "default" },
    { key = "other", label = "NTF_K_OTHER", icon = "bell", style = "card", color = "accent", sound = "default" },
}
local DEF = {}
for i, d in ipairs(KINDS) do d.order = i; DEF[d.key] = d end
Notify.KINDS, Notify.DEF = KINDS, DEF
Notify.SOUNDS = { "milestone", "epic", "ping" }
Notify.STYLES = { "auto", "compact", "card", "highlight" }

function Notify.Settings()
    local s = ns.Database.Settings()
    s.notify = s.notify or {}
    local n = s.notify
    local defaults = { level = true, levelMin = 10, levelStep = 10, loot = true, lootQuality = 4, boss = true, dungeonBoss = false,
        prof = true, first = true, join = true, leave = false, lc = false, sound = true, chat = false, gratz = true,
        announce = true, annSound = true, update = false,
        -- 1.0.97: layout and behaviour of the toasts
        max = 3, grow = "down", spacing = 6, width = 360, pause = true, combat = "hold", instance = "show", raidQuiet = true,
        group = true, fx = true, chatFmt = "tag", editKind = "lvl", previewOpen = true,
        -- 1.0.98: portraits square unless switched to round
        roundIcons = false }
    for k, v in pairs(defaults) do if n[k] == nil then n[k] = v end end
    -- 1.3.2: update notices off for everyone (once) – switch them on under Notifications
    if not n.updateOff132 then n.updateOff132 = true; n.update = false end
    if n.grow ~= "up" then n.grow = "down" end
    n.stack = n.stack or {}
    -- the quick actions bar and the notifications are two elements (each moved on its own)
    if n.stack.docked == nil then n.stack.docked = false end
    if n.stack.order ~= "below" then n.stack.order = "above" end
    n.stack.gap = tonumber(n.stack.gap) or 8
    n.kinds = n.kinds or {}
    -- 1.0.97: one set of options per type; the old global switches become the start values (once)
    local first = not n.kindsMigrated
    for _, d in ipairs(KINDS) do
        local k = n.kinds[d.key]
        if type(k) ~= "table" then k = {}; n.kinds[d.key] = k end
        if k.toast == nil then k.toast = true end
        if k.chat == nil then k.chat = d.chat or (first and d.feed and n.chat == true) or false end
        if k.sound == nil then
            if d.key == "announce" and first and n.annSound == false then k.sound = "none" else k.sound = d.sound end
        end
        if k.style == nil then k.style = d.style end
        if k.color == nil then k.color = d.color end
        if k.duration == nil then k.duration = 0 end
        if d.gz and k.gz == nil then k.gz = n.gratz ~= false end
    end
    n.kindsMigrated = true
    return n
end

function Notify.Def(key) return DEF[key] or DEF.other end
function Notify.Kind(key)
    local n = Notify.Settings()
    return n.kinds[key] or n.kinds.other
end
function Notify.KindLabel(key) return L[Notify.Def(key).label] end

-- is the type switched on at all (off = no toast, no chat line, not in the history)
function Notify.KindOn(key)
    local d = Notify.Def(key)
    if d.on then return Notify.Settings()[d.on] ~= false end
    if d.get then
        local ok, v = pcall(d.get)
        return not ok or v ~= false
    end
    return Notify.Kind(key).on ~= false
end
function Notify.SetKindOn(key, v)
    local d = Notify.Def(key)
    if d.on then Notify.Settings()[d.on] = v
    elseif d.set then pcall(d.set, v)
    else Notify.Kind(key).on = v end
end

function Notify.ResetKind(key)
    local n = Notify.Settings()
    local d = Notify.Def(key)
    n.kinds[key] = { toast = true, chat = d.chat or false, sound = d.sound, style = d.style, color = d.color, duration = 0,
        gz = d.gz and true or nil }
end

-- the type of a toast from another module: opts.kind, else its kicker
local kickerMap
local function strip(text)
    text = tostring(text or "")
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""))
end
function Notify.KindOf(title, opts)
    if opts and opts.kind and DEF[opts.kind] then return opts.kind end
    if not kickerMap then
        kickerMap = {}
        local map = { ACH_NEW = "ach", BADGE_NEW = "ach", AWARDS_KICKER = "awards",
            UPDATE_KICKER = "update", ANNOUNCE_KICKER = "announce", NOTIFY_MAX_LEVEL = "lvl",
            NOTIFY_MILESTONE = "lvl", NTF_LEVEL_UP = "lvl", NTF_ARTISAN = "prof", NOTIFY_EPIC = "loot", NOTIFY_BOSS = "boss",
            NOTIFY_FIRST = "first", NOTIFY_JOIN = "join" }
        for lk, kind in pairs(map) do
            local s = rawget(L, lk) or L[lk]
            if type(s) == "string" and s ~= lk then kickerMap[s:lower()] = kind end
        end
    end
    local k = strip((opts and opts.kicker) or title)
    for _, tag in ipairs({ L.TEST_TAG, "[Test]", "[TEST]" }) do
        if k:sub(1, #tag + 1) == tag .. " " then k = k:sub(#tag + 2) end
    end
    return kickerMap[k:lower()] or "other"
end
function Notify.KindOff(title, opts)
    if opts and opts.sample then return false end
    return not Notify.KindOn(Notify.KindOf(title, opts))
end

-- look of a toast from the type's settings (no side effects; previews use it too)
function Notify.Style(kind, opts)
    local n, d, k = Notify.Settings(), Notify.Def(kind), Notify.Kind(kind)
    opts.kind = kind
    local style = k.style or d.style
    if style == "auto" then style = (opts.milestone or opts.big) and "highlight" or (d.base or "card") end
    opts.style = style
    opts.color = k.color or d.color
    opts.glyph = opts.glyph or d.icon
    -- a sign instead of a picture (announcements: "!")
    if opts.badge == nil then opts.badge = d.badge end
    opts.celebrate = style == "highlight" and n.fx ~= false and (opts.milestone or d.celebrate) and true or false
    if k.sound == "none" then opts.sound = nil
    elseif k.sound and k.sound ~= "default" then opts.sound = k.sound end
    if n.sound == false then opts.sound = nil end
    if (tonumber(k.duration) or 0) > 0 then opts.duration = k.duration end
    if d.group and not opts.group then opts.group = kind end
    -- "click congratulates" only where the type offers it (saved key stays gz)
    if d.gz and k.gz == false then opts.action, opts.reaction, opts.button, opts.actionText, opts.react = nil, nil, nil, nil, nil end
    return opts
end

-- chat line in the chosen format
function Notify.ChatText(kind, kicker, text)
    local n = Notify.Settings()
    local fmt = n.chatFmt
    text = tostring(text or "")
    kicker = strip(kicker or "")
    if fmt == "kicker" then
        return Theme.HexColor("accent", "[" .. kicker .. "]") .. " " .. text
    elseif fmt == "icon" then
        local d, k = Notify.Def(kind), Notify.Kind(kind)
        local r, g, b = UI.ToastColor(k.color or d.color)
        local file = (Theme.ICONS or "") .. d.icon
        local tex = ("|T%s:14:14:0:0:64:64:0:64:0:64:%d:%d:%d|t"):format(file, math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
        return tex .. " " .. ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), kicker) .. Theme.HexColor("muted", " · ") .. text
    end
    return "|cffe8c27aLiebe Grüße|r: " .. text
end

-- called by UI.Toast once per toast: type, chat line, look; false = no toast
-- Quiet in the raid: what has nothing to do with the raid waits (it is in the
-- history); after the raid one message says what came in meanwhile
local QUIET = { lvl = true, prof = true, first = true, join = true, leave = true, ach = true, loot = true, boss = true }
Notify.held = {}
local function inRaidInstance() return ns.RaidInstance and ns.RaidInstance() and true or false end
function Notify.HoldInRaid(kind, opts)
    if opts and (opts.sample or opts.force) then return false end
    if not QUIET[kind] or Notify.Settings().raidQuiet == false or not inRaidInstance() then return false end
    Notify.held[kind] = (Notify.held[kind] or 0) + 1
    return true
end
-- left the raid: one message with what waited
function Notify.ShowHeld()
    local lines, n = {}, 0
    for _, d in ipairs(KINDS) do
        local c = Notify.held[d.key]
        if c and c > 0 then
            n = n + c
            lines[#lines + 1] = Theme.HexColor("muted", "● ") .. L[d.label] .. Theme.HexColor("textDim", "  ×" .. c)
        end
    end
    wipe(Notify.held)
    if n == 0 then return false end
    UI.Toast(L.NTF_QUIET_KICKER, L.NTF_QUIET_TEXT:format(n), nil, { kind = "other", kicker = L.NTF_QUIET_KICKER, lines = lines,
        force = true, action = function() if ns.NotifyLog and ns.NotifyLog.Show then ns.NotifyLog.Show() end end,
        actionText = L.NTF_QUIET_CLICK })
    return true
end
local wasRaid = false
local function raidZone()
    local now = inRaidInstance()
    if wasRaid and not now then ns.After(5, Notify.ShowHeld) end
    wasRaid = now
end
ns.On("ZONE_CHANGED_NEW_AREA", function() ns.After(2, raidZone) end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(2, raidZone) end)

function Notify.Prepare(title, text, icon, opts)
    local kind = Notify.KindOf(title, opts)
    local bypass = opts.sample or opts.force
    if not bypass and not Notify.KindOn(kind) then return false end
    if Notify.HoldInRaid(kind, opts) then return false end
    local k = Notify.Kind(kind)
    if k.chat and not opts.noChat and not opts.sample then
        print(Notify.ChatText(kind, opts.chatKicker or opts.kicker or title, opts.chatText or text))
    end
    Notify.Style(kind, opts)
    if k.toast == false and not bypass then return false end
    return true
end

local function display(key)
    local g = ns.Guild.Find(key)
    local m = ns.Database.Member(key)
    return Names.Display(g and g.name or (m and m.name) or key)
end

local function congratulate(text) ns.SendChat(text, "GUILD") end

local function whisperTarget(key)
    local g = ns.Guild.Find(key)
    return g and g.name or display(key)
end

-- Called by the feed for every new entry that should notify
function Notify.Feed(e, test)
    local s = Notify.Settings()
    if not test then
        if ns.Database.Settings().modules.feed == false then return end
        if Names.Same(e.a, Names.Me()) or ns.Now() - (e.t or 0) > 600 then return end
    end
    local kind = e.k
    local d = e.d or {}
    if not DEF[kind] or not DEF[kind].feed or not Notify.KindOn(kind) then return end
    local gz = Notify.Kind(kind).gz ~= false
    local text = ns.Feed.Text(e)
    local title, opts, icon = L.FEED_TOAST_TITLE, { kind = kind }, ICONS[e.k]
    if kind == "lvl" then
        local lvl = d.l or 0
        if lvl < (s.levelMin or 10) then return end
        -- every 20 levels: 20, 40, 60 (the max level always)
        if (tonumber(s.levelStep) or 10) >= 20 and lvl % 20 ~= 0 and lvl < 60 then return end
        title = lvl >= 60 and L.NOTIFY_MAX_LEVEL or L.NTF_LEVEL_UP
        opts.milestone = lvl >= 60
        if gz then
            local msg = ns.Messages.Format("gratzLevel", { player = display(e.a), level = lvl })
            opts.actionText = L.NOTIFY_CLICK_GRATZ
            opts.reaction = true
            opts.action = function() congratulate(msg) end
            opts.react = { m = msg, c = "GUILD", b = L.NLOG_GRATZ }
        end
    elseif kind == "loot" then
        local info = Items.Info(d.i)
        if info and (info.quality or 0) < s.lootQuality then return end
        title = L.NOTIFY_EPIC
        icon = Items.Icon(d.i) or icon
        if info and info.quality and GetItemQualityColor then
            local ok, r, g, b = pcall(GetItemQualityColor, info.quality)
            if ok and type(r) == "number" then opts.iconColor = { r, g, b } end
        end
        if gz then
            opts.actionText = L.NOTIFY_CLICK_WHISPER_GRATZ
            opts.reaction = true
            local msg = ns.Messages.Format("gratzLoot", { player = display(e.a), item = Items.Link(d.i) or "?" })
            opts.action = function() ns.SendChat(msg, "WHISPER", whisperTarget(e.a)) end
            opts.react = { m = msg, c = "WHISPER", to = whisperTarget(e.a), b = L.NLOG_GRATZ }
        end
    elseif kind == "boss" then
        -- dungeon bosses only when wanted: raid instance, or a group larger than ten
        local raid = d.r == 2 or (tonumber(d.s) or 0) > 10
        if not raid and not s.dungeonBoss then return end
        -- you were there: you know already
        if not test then
            for _, who in ipairs(type(d.g) == "table" and d.g or {}) do if Names.Same(who, Names.Me()) then return end end
            if ns.Call(IsInRaid) == true and ns.GroupUnits then
                for _, key in ns.GroupUnits() do if Names.Same(key, e.a) then return end end
            end
        end
        title = L.NOTIFY_BOSS
        text = L.NOTIFY_BOSS_TEXT:format(Theme.HexColor("gold", d.b or "?"))
    elseif kind == "prof" then
        local skill = tonumber(d.s) or 0
        title = skill >= 300 and L.NTF_ARTISAN or L.NOTIFY_MILESTONE
        opts.milestone = skill >= 300
        if gz then
            local msg = ns.Messages.Format("gratzProf", { player = display(e.a), profession = ns.Feed.ProfLabel(d.p), skill = d.s or 0 })
            opts.actionText = L.NOTIFY_CLICK_GRATZ
            opts.reaction = true
            opts.action = function() congratulate(msg) end
            opts.react = { m = msg, c = "GUILD", b = L.NLOG_GRATZ }
        end
    elseif kind == "first" then
        title = L.NOTIFY_FIRST
        opts.milestone = true
        if gz then
            local msg = d.w == "lvl" and ns.Messages.Format("gratzLevel", { player = display(e.a), level = d.l or 60 })
                or ns.Messages.Format("gratzProf", { player = display(e.a), profession = ns.Feed.ProfLabel(d.p), skill = d.s or 0 })
            opts.actionText = L.NOTIFY_CLICK_GRATZ
            opts.reaction = true
            opts.action = function() congratulate(msg) end
            opts.react = { m = msg, c = "GUILD", b = L.NLOG_GRATZ }
        end
    elseif kind == "join" then
        title = L.NOTIFY_JOIN
        if gz then
            local msg = ns.Messages.Format("welcome", { player = display(e.a) })
            opts.actionText = L.NOTIFY_CLICK_WELCOME
            opts.reaction = true
            opts.action = function() congratulate(msg) end
            opts.react = { m = msg, c = "GUILD", b = L.NLOG_WELCOME }
        end
    elseif kind == "leave" then
        title = L.NTF_K_LEAVE
    elseif kind == "lc" then
        title = L.NTF_K_LC
    end
    if test then title = L.TEST_TAG .. " " .. title end
    -- answer later from the notification log: only for what happened while we
    -- were online (not for entries that came in with the login sync), never for tests
    if opts.react and (test or not Notify.onlineSince or (e.t or 0) < Notify.onlineSince) then opts.react = nil end
    -- details on the toast; everything else on hover
    opts.kicker = title
    opts.lines, opts.classes = ns.Feed.ToastInfo(e)
    if kind == "lvl" or kind == "first" or kind == "join" then
        local class = ns.Guild.Find(e.a) and ns.Guild.Find(e.a).class or (ns.Database.Member(e.a) or {}).c
        if class then opts.iconColor = { ns.ClassColor(class) } end
    end
    opts.page = "feed"
    opts.onEnter = function(owner) ns.Feed.ShowTooltip(owner, e, opts.actionText) end
    -- (debug build) how late it came: from the event to here, and whether it waits for the fight to end
    if ns.DebugLog and not test then
        ns.DebugLog("notify", ("%s %s: %d s after it happened%s"):format(kind, tostring(e.a or "?"), math.max(0, math.floor(ns.Now() - (e.t or ns.Now()))),
            (s.combat == "hold" and ns.InCombat()) and ", waits for the end of the fight" or ""))
    end
    UI.Toast(title, text, icon, opts)
end

ns.On("LG_READY", function() Notify.onlineSince = Notify.onlineSince or ns.Now() end)

---------------------------------------------------------------------------
-- Samples (previews, "Show samples on screen", unlock mode): made-up names
---------------------------------------------------------------------------
local SAMPLE = {
    { name = "Salty Orange", class = "MAGE" }, { name = "Salty Pink", class = "PALADIN" },
    { name = "Salty Blue", class = "SHAMAN" }, { name = "Salty Green", class = "HUNTER" },
}
Notify.SAMPLE = SAMPLE
local function sampleName(i) local s = SAMPLE[i]; return "|c" .. ns.ClassHex(s.class) .. s.name .. "|r" end
local function sampleClass(i) local r, g, b = ns.ClassColor(SAMPLE[i].class); return ns.Hex(r, g, b, ns.ClassName(SAMPLE[i].class) or SAMPLE[i].class) end
local function itemIcon(id, fallback) local t = ns.Call(GetItemIcon, id); return t or fallback end

-- kind or "kind:variant" (lvl:60 = the max level) → title, text, icon, opts (look resolved)
function Notify.SampleToast(spec)
    local kind, variant = tostring(spec or "lvl"):match("^([^:]+):?(.*)$")
    if not DEF[kind] then kind = "other" end
    local dot = Theme.HexColor("muted", "  ·  ")
    local title, text, icon
    local o = { sample = true, kind = kind }
    local gzMsg = nil
    if kind == "lvl" then
        local lvl = variant == "60" and 60 or 40
        title = lvl >= 60 and L.NOTIFY_MAX_LEVEL or L.NTF_LEVEL_UP
        text = L.FEED_LEVEL:format(sampleName(1), lvl)
        icon = ICONS.lvl
        o.milestone = lvl >= 60
        o.lines = { sampleClass(1) .. dot .. L.NTF_SAMPLE_ZONE }
        o.iconColor = { ns.ClassColor(SAMPLE[1].class) }
        o.reaction, o.actionText, gzMsg = true, L.NOTIFY_CLICK_GRATZ, true
    elseif kind == "prof" then
        title, text, icon = L.NTF_ARTISAN, L.FEED_PROF:format(sampleName(2), L.NTF_SAMPLE_PROF, 300), ICONS.prof
        o.milestone = true
        o.lines = { sampleClass(2) .. dot .. L.NTF_SAMPLE_PROF .. " 300" }
        o.reaction, o.actionText, gzMsg = true, L.NOTIFY_CLICK_GRATZ, true
    elseif kind == "first" then
        title, text, icon = L.NOTIFY_FIRST, L.FEED_FIRST:format(sampleName(3), L.FIRST_LEVEL:format(60)), ICONS.first
        o.milestone = true
        o.lines = { sampleClass(3) .. dot .. L.NTF_SAMPLE_ZONE }
        o.iconColor = { ns.ClassColor(SAMPLE[3].class) }
        o.reaction, o.actionText, gzMsg = true, L.NOTIFY_CLICK_GRATZ, true
    elseif kind == "boss" then
        title, text, icon = L.NOTIFY_BOSS, L.NOTIFY_BOSS_TEXT:format(Theme.HexColor("gold", L.NTF_SAMPLE_BOSS)), ICONS.boss
        o.lines = { L.NTF_SAMPLE_INSTANCE .. dot .. "4:12" }
        o.classes = { "MAGE", "PALADIN", "SHAMAN", "HUNTER", "PRIEST" }
    elseif kind == "loot" then
        title, text = L.NOTIFY_EPIC, L.FEED_LOOT:format(sampleName(4), "|cffa335ee[Lionheart Helm]|r")
        icon = itemIcon(12640, 133073)
        o.iconColor = { 0.64, 0.21, 0.93 }
        o.lines = { L.NTF_SAMPLE_INSTANCE }
        o.reaction, o.actionText, gzMsg = true, L.NOTIFY_CLICK_WHISPER_GRATZ, true
    elseif kind == "join" then
        title, text, icon = L.NOTIFY_JOIN, L.FEED_JOIN:format(sampleName(2)), ICONS.join
        o.lines = { sampleClass(2) }
        o.reaction, o.actionText, gzMsg = true, L.NOTIFY_CLICK_WELCOME, true
    elseif kind == "leave" then
        title, text, icon = L.NTF_K_LEAVE, L.FEED_LEAVE:format(sampleName(4)), ICONS.leave
    elseif kind == "lc" then
        title, text, icon = L.NTF_K_LC, L.FEED_LC:format(sampleName(1), "|cffa335ee[Lionheart Helm]|r", "BiS"), ICONS.lc
        o.lines = { L.NTF_SAMPLE_INSTANCE }
    elseif kind == "announce" then
        title, text = L.ANNOUNCE_KICKER, L.ANNOUNCE_TEST_TEXT
        o.lines = { L.ANNOUNCE_FROM:format(sampleName(2)) }
        o.big, o.wrap = true, 6
    elseif kind == "ach" then
        title, text = L.ACH_NEW, L.NTF_SAMPLE_ACH
        o.lines = { L.NTF_SAMPLE_ACH_DESC }
    elseif kind == "awards" then
        title, text = L.AWARDS_KICKER, L.AWARDS_TITLE
        o.big = true
        o.lines = { Theme.HexColor("muted", L.NTF_SAMPLE_AWARD .. ": ") .. sampleName(4) }
    elseif kind == "update" then
        title, text, icon = L.UPDATE_KICKER, L.UPDATE_TEXT:format("9.9.9", ns.version or "1.0"), ns.media .. "icon"
        o.big = true
    else
        title, text, icon = ns.title, L.NTF_SAMPLE_OTHER, ns.media .. "icon"
    end
    o.kicker = title
    if gzMsg then o.action = function() ns.Print(L.TEST_TAG .. " " .. L.NTF_SAMPLE_CLICKED) end end
    Notify.Style(kind, o)
    return title, text, icon, o
end

-- real toasts with sample data at the real anchor (and a quick actions line when they share it)
function Notify.ShowSamples(kinds)
    kinds = kinds or { "lvl", "prof:300", "first" }
    for i, spec in ipairs(kinds) do
        ns.After((i - 1) * 0.6, function()
            local title, text, icon, o = Notify.SampleToast(spec)
            o.kicker = L.TEST_TAG .. " " .. (o.kicker or title)
            o.group = nil
            UI.Toast(o.kicker, text, icon, o)
        end)
    end
end

-- Test: one of each, nothing is saved
function Notify.Test(kind)
    kind = kind and kind:lower() or nil
    if kind == "samples" or kind == "stack" then return Notify.ShowSamples() end
    if kind == "all" then
        local list = {}
        for _, d in ipairs(KINDS) do list[#list + 1] = d.key end
        return Notify.ShowSamples(list)
    end
    if kind == "group" then
        -- three level-ups in a row: one toast that counts up (when "Group similar" is on)
        for i = 1, 3 do
            ns.After((i - 1) * 0.5, function()
                local title, text, icon, o = Notify.SampleToast("lvl")
                o.kicker = L.TEST_TAG .. " " .. title
                UI.Toast(o.kicker, text, icon, o)
            end)
        end
        return
    end
    if kind == "chat" then
        for _, d in ipairs(KINDS) do
            local title, text = Notify.SampleToast(d.key)
            print(Notify.ChatText(d.key, title, text))
        end
        return
    end
    if kind and DEF[kind] and not DEF[kind].feed then return Notify.ShowSamples({ kind }) end
    local me = Names.Me()
    local item = "item:19019"
    -- a mixed test group from the roster (the own character when alone)
    local group = {}
    for _, key in ipairs(ns.Guild.order or {}) do if #group < 18 then group[#group + 1] = key end end
    if #group == 0 then for i = 1, 12 do group[i] = me end end
    local samples = {
        lvl = { k = "lvl", a = me, d = { l = 60, z = L.TEST_ZONE } },
        loot = { k = "loot", a = me, d = { i = item, m = L.TEST_BOSS, ins = L.TEST_INSTANCE } },
        boss = { k = "boss", a = me, d = { b = L.TEST_BOSS, n = 12, s = 40, dur = 154, ins = L.TEST_INSTANCE, r = true,
            g = group } },
        prof = { k = "prof", a = me, d = { p = L.PROFESSION, s = 300 } },
        first = { k = "first", a = me, d = { w = "lvl", l = 60 } },
        join = { k = "join", a = me },
    }
    local list = kind and { kind } or { "lvl", "loot", "boss", "join" }
    for i, k in ipairs(list) do
        local e = samples[k]
        if e then
            e.t, e.id = ns.Now(), "test:" .. k
            ns.After((i - 1) * 0.8, function() Notify.Feed(e, true) end)
        end
    end
end

-- /lg test stack: what the shared anchor does (direction, order, sizes)
function Notify.TestStack()
    local n = Notify.Settings()
    local q = ns.QuickBar and ns.QuickBar.Settings()
    ns.Print(L.NTF_STACK_REPORT:format(n.stack.docked and L.YES or L.NO,
        n.stack.order == "below" and L.NTF_ORDER_BELOW or L.NTF_ORDER_ABOVE, n.stack.gap,
        n.grow == "up" and L.NTF_GROW_UP or L.NTF_GROW_DOWN, UI.ToastMax(), UI.ToastWidth(), n.spacing,
        math.floor(UI.ToastScale() * 100 + 0.5), q and q.width or 0))
    Notify.ShowSamples()
end

---------------------------------------------------------------------------
-- One-time move to the shared anchor: the toast position stays the anchor;
-- a quick actions bar placed on its own keeps its spot (not docked).
---------------------------------------------------------------------------
function Notify.MigrateStack()
    local n = Notify.Settings()
    if not n.stack.migrated then
        n.stack.migrated = true
        n.stack.docked = not (ns.Movers and ns.Movers.HasPosition("quickBar"))
    end
    -- 1.3.5: the bar and the notifications are always apart – each its own spot in Unlock mode
    if not n.stack.split135 then
        n.stack.split135 = true
        if n.stack.docked then Notify.SetDocked(false) end
    end
end

function Notify.SetDocked(on)
    local n = Notify.Settings()
    n.stack.docked = on and true or false
    if not on and ns.Movers.Place then ns.Movers.Place("quickBar") end
    UI.ToastAnchor()
end

---------------------------------------------------------------------------
-- Announcements: the guild master and officers (rank 0/1) pop a notification
-- for everyone in the guild who has the addon. Guild channel only, checked
-- against the sender's rank; shown as a toast and printed to chat.
---------------------------------------------------------------------------
local ANNOUNCE_MAX, ANNOUNCE_TITLE_MAX, ANNOUNCE_GAP = 200, 40, 10
local lastAnnounce, announceSeen = -ANNOUNCE_GAP, {}
Notify.ANNOUNCE_MAX = ANNOUNCE_MAX

function Notify.CanAnnounce()
    return IsInGuild() and ns.Guild.IsOfficer(Names.Me()) == true
end

local function tidy(text, max)
    text = tostring(text or ""):gsub("|", ""):gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #text > max then text = text:sub(1, max) end
    return text
end

local function senderName(key)
    local g = ns.Guild.Find(key)
    local class = (g and g.class) or (ns.Database.Member(key) or {}).c
    return class and ns.ColorName(g and g.name or key, class) or display(key)
end

-- the last announcements of the guild (sent and received), for Guild admin › Announcement
local HISTORY_MAX = 20
local function announceHistory()
    local g = ns.Database.Guild and ns.Database.Guild()
    if type(g) ~= "table" then return {} end
    g.announces = g.announces or {}
    return g.announces
end
Notify.AnnounceHistory = announceHistory

local function showAnnouncement(title, text, from, sound, test)
    if not test then
        local h = announceHistory()
        table.insert(h, 1, { h = title ~= "" and title or nil, x = text, f = from, t = ns.Now() })
        while #h > HISTORY_MAX do table.remove(h) end
        ns.Fire("LG_ANNOUNCE")
    end
    if not test and not Notify.KindOn("announce") then return end
    local kicker = title ~= "" and title or L.ANNOUNCE_KICKER
    if test then kicker = L.TEST_TAG .. " " .. kicker end
    local who = senderName(from)
    -- also in chat (the type's chat line; on by default): a toast is easy to miss and waits during combat
    UI.Toast(kicker, text, nil, {
        kind = "announce", kicker = kicker, big = true, duration = 20, wrap = 6, badge = "!",
        lines = { L.ANNOUNCE_FROM:format(who) },
        sound = sound and "milestone" or nil,
        chatKicker = L.ANNOUNCE_KICKER,
        chatText = L.NTF_ANNOUNCE_CHAT:format((test and (L.TEST_TAG .. " ") or "") .. who, text),
        force = test or nil,
    })
end

-- sends an announcement to the guild; returns true when it went out
function Notify.Announce(text, title, sound)
    if not Notify.CanAnnounce() then ns.Print(L.ANNOUNCE_ONLY_OFFICERS); return false end
    text, title = tidy(text, ANNOUNCE_MAX), tidy(title, ANNOUNCE_TITLE_MAX)
    if text == "" then ns.Print(L.ANNOUNCE_EMPTY); return false end
    local wait = ANNOUNCE_GAP - (GetTime() - lastAnnounce)
    if wait > 0 then ns.Print(L.ANNOUNCE_WAIT:format(math.ceil(wait))); return false end
    lastAnnounce = GetTime()
    local id = ("%d%04d"):format(ns.Now(), math.random(0, 9999))
    announceSeen[id] = true
    Comm.Send("AN", { x = text, h = title ~= "" and title or nil, s = sound and 1 or nil, t = ns.Now(), id = id },
        "GUILD", { priority = "alert" })
    -- our own guild messages are not echoed back: show it here as well
    showAnnouncement(title, text, Names.Me(), sound)
    return true
end

Comm.Register("AN", function(data, sender, channel)
    if channel ~= "GUILD" or not ns.Guild.IsOfficer(sender) then return end
    if type(data.x) ~= "string" or (data.h ~= nil and type(data.h) ~= "string") then return end
    local t = tonumber(data.t)
    -- live only: not from the future, not older than 10 minutes
    if not t or t > ns.Now() + 120 or ns.Now() - t > 600 then return end
    local id = tostring(data.id or (sender .. t))
    if announceSeen[id] then return end
    announceSeen[id] = true
    local text, title = tidy(data.x, ANNOUNCE_MAX), tidy(data.h, ANNOUNCE_TITLE_MAX)
    if text == "" then return end
    showAnnouncement(title, text, sender, data.s == 1)
end)

-- /lg test announce: how an announcement looks (nothing sent)
function Notify.TestAnnounce(text)
    showAnnouncement(L.ANNOUNCE_TEST_TITLE, (text and text ~= "") and tidy(text, ANNOUNCE_MAX) or L.ANNOUNCE_TEST_TEXT,
        Names.Me(), true, true)
end

---------------------------------------------------------------------------
-- Guild admin › Announcement: write it, see it live as everyone will, send
-- it; below, the last announcements of the guild. Built by Modules/Admin.lua.
---------------------------------------------------------------------------
local function announceDraft()
    local s = ns.Database.Settings()
    s.announceDraft = s.announceDraft or { sound = true }
    return s.announceDraft
end

-- opens Guild admin › Announcement
function Notify.OpenAnnounce()
    if not Notify.CanAnnounce() then ns.Print(L.ANNOUNCE_ONLY_OFFICERS); return end
    ns.Window.Show("admin")
    if ns.Admin and ns.Admin.ShowAnnounce then ns.Admin.ShowAnnounce() end
end

function Notify.BuildAnnounceTab(parent)
    local f = CreateFrame("Frame", nil, parent)
    local GAP, PAD = 12, 16

    local function card(title)
        local c = UI.Panel(f, "panel", "borderDim")
        c.title = UI.CardTitle(c, title)
        return c
    end
    local function label(p, text)
        local fs = UI.Text(p, 12, "textDim")
        fs:SetText(text)
        return fs
    end

    -- compose ------------------------------------------------------------
    local comp = card(L.ANNOUNCE_COMPOSE)
    comp.hint = UI.Text(comp, 12, "muted"); comp.hint:SetWordWrap(true); comp.hint:SetJustifyH("LEFT")
    comp.hint:SetText(L.ANNOUNCE_HINT)
    comp.hint:SetPoint("TOPLEFT", PAD, -34); comp.hint:SetPoint("TOPRIGHT", -PAD, -34)

    comp.titleLabel = label(comp, L.ANNOUNCE_TITLE)
    comp.titleLabel:SetPoint("TOPLEFT", comp.hint, "BOTTOMLEFT", 0, -14)
    comp.titleEdit = UI.EditBox(comp, 200, 30, L.ANNOUNCE_KICKER)
    comp.titleEdit:SetPoint("TOPLEFT", comp.titleLabel, "BOTTOMLEFT", 0, -6)
    comp.titleEdit:SetPoint("RIGHT", comp, "RIGHT", -PAD, 0)
    if comp.titleEdit.SetMaxLetters then comp.titleEdit:SetMaxLetters(ANNOUNCE_TITLE_MAX) end

    comp.textLabel = label(comp, L.ANNOUNCE_TEXT)
    comp.textLabel:SetPoint("TOPLEFT", comp.titleEdit, "BOTTOMLEFT", 0, -14)
    comp.counter = UI.Text(comp, 11, "muted", "RIGHT")
    comp.counter:SetPoint("BOTTOMRIGHT", comp.textLabel, "BOTTOMRIGHT", 0, 0)
    comp.counter:SetPoint("RIGHT", comp, "RIGHT", -PAD, 0)
    -- message: a multi-line box (wraps instead of running out of the field)
    local box = UI.Panel(comp, "input", "border")
    box:SetPoint("TOPLEFT", comp.textLabel, "BOTTOMLEFT", 0, -6)
    box:SetPoint("RIGHT", comp, "RIGHT", -PAD, 0)
    box:SetHeight(96)
    local text = CreateFrame("EditBox", nil, box)
    text:SetMultiLine(true); text:SetAutoFocus(false)
    text:SetPoint("TOPLEFT", 10, -8); text:SetPoint("BOTTOMRIGHT", -10, 8)
    Theme.SetFont(text, Theme.Font(), Theme.FontSize(13), "")
    Theme.RegisterText(text, 13, nil, "")
    text:SetTextColor(Theme.Color("text"))
    text:SetMaxLetters(ANNOUNCE_MAX)
    text.placeholder = UI.Text(box, 13, "muted"); text.placeholder:SetPoint("TOPLEFT", 10, -9)
    text.placeholder:SetText(L.ANNOUNCE_TEXT_PH)
    text:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    text:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(Theme.Color("accent")) end)
    text:SetScript("OnEditFocusLost", function() box:SetBackdropBorderColor(Theme.Color("border")) end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() text:SetFocus() end)
    comp.text = text

    comp.sound = UI.Toggle(comp, function() return announceDraft().sound ~= false end,
        function(v) announceDraft().sound = v; f.UpdatePreview() end)
    comp.sound:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -14)
    comp.soundLabel = label(comp, L.ANNOUNCE_SOUND)
    comp.soundLabel:SetPoint("LEFT", comp.sound, "RIGHT", 10, 0)

    comp.send = UI.Button(comp, L.ANNOUNCE_SEND, 170, 30, function() f.Send() end, "megaphone")
    comp.send:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    comp.send.tip = { L.ANNOUNCE_SEND_TIP }
    comp.test = UI.Button(comp, L.ANNOUNCE_PREVIEW, 150, 30, function() f.ShowOnScreen() end, "sparkles")
    comp.test:SetPoint("RIGHT", comp.send, "LEFT", -8, 0)
    comp.test.tip = { L.ANNOUNCE_PREVIEW_TIP }
    comp.status = UI.Text(comp, 11, "muted"); comp.status:SetPoint("BOTTOMLEFT", PAD, PAD + 8)
    comp.status:SetPoint("RIGHT", comp.test, "LEFT", -10, 0); comp.status:SetJustifyH("LEFT")

    comp.locked = UI.Text(comp, 13, "textDim"); comp.locked:SetWordWrap(true)
    comp.locked:SetPoint("TOPLEFT", PAD, -40); comp.locked:SetPoint("TOPRIGHT", -PAD, -40)
    comp.locked:SetText(L.ANNOUNCE_NOT_OFFICER)

    -- live preview -------------------------------------------------------
    local prev = card(L.ANNOUNCE_LIVE)
    prev.note = UI.Text(prev, 11, "muted"); prev.note:SetWordWrap(true)
    prev.note:SetPoint("BOTTOMLEFT", PAD, PAD); prev.note:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    prev.note:SetText(L.ANNOUNCE_LIVE_NOTE)
    prev.toast = UI.ToastPreview(prev)

    -- recent announcements -----------------------------------------------
    local hist = card(L.ANNOUNCE_HISTORY)
    hist.rows = {}
    hist.empty = UI.Text(hist, 12, "muted"); hist.empty:SetPoint("TOPLEFT", PAD, -40)
    hist.empty:SetText(L.ANNOUNCE_HISTORY_EMPTY)

    local function current()
        local d = announceDraft()
        d.title, d.text = comp.titleEdit:GetText() or "", text:GetText() or ""
        return d
    end

    function f.UpdatePreview()
        local d = current()
        local body = tidy(d.text, ANNOUNCE_MAX)
        local title = tidy(d.title, ANNOUNCE_TITLE_MAX)
        local kicker = title ~= "" and title or L.ANNOUNCE_KICKER
        local w = math.floor(math.max(260, math.min(UI.ToastWidth(), (prev:GetWidth() or 400) - 2 * PAD)))
        local opts = Notify.Style("announce", { kicker = kicker, big = true, wrap = 6, width = w, badge = "!",
            lines = { L.ANNOUNCE_FROM:format(senderName(Names.Me())) } })
        UI.ToastFill(prev.toast, kicker, body ~= "" and body or L.ANNOUNCE_TEXT_PH, nil, opts)
        prev.toast:ClearAllPoints()
        prev.toast:SetPoint("CENTER", prev, "CENTER", 0, 4)
        prev.toast:Show()
        text.placeholder:SetShown(text:GetText() == "")
        comp.counter:SetText(("%d / %d"):format(#(text:GetText() or ""), ANNOUNCE_MAX))
        local wait = ANNOUNCE_GAP - (GetTime() - lastAnnounce)
        comp.send:SetEnabled(body ~= "" and wait <= 0)
        comp.status:SetText(wait > 0 and L.ANNOUNCE_WAIT:format(math.ceil(wait)) or "")
    end

    function f.ShowOnScreen()
        local d = current()
        local body = tidy(d.text, ANNOUNCE_MAX)
        showAnnouncement(tidy(d.title, ANNOUNCE_TITLE_MAX), body ~= "" and body or L.ANNOUNCE_TEST_TEXT,
            Names.Me(), d.sound ~= false, true)
    end

    function f.Send()
        local d = current()
        if Notify.Announce(d.text, d.title, d.sound ~= false) then
            d.text = ""
            text:SetText("")
            text:ClearFocus()
            comp.status:SetText(L.ANNOUNCE_SENT)
            f.Refresh()
            -- the send button waits out the gap between two announcements
            ns.After(ANNOUNCE_GAP + 0.1, function() if f:IsVisible() then f.UpdatePreview() end end)
        end
    end

    text:SetScript("OnTextChanged", function() f.UpdatePreview() end)
    comp.titleEdit.onChange = function() f.UpdatePreview() end

    local function historyRow(i)
        local r = hist.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, hist)
        r:SetHeight(44)
        r.bg = UI.Fill(r, "input", "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetAlpha(i % 2 == 0 and 0.35 or 0)
        r.icon = UI.Icon(r, "megaphone", 14, "accent"); r.icon:SetPoint("TOPLEFT", 10, -8)
        r.head = UI.Text(r, 12, "text", nil, nil, true); r.head:SetPoint("TOPLEFT", 34, -6)
        r.when = UI.Text(r, 11, "muted", "RIGHT"); r.when:SetPoint("TOPRIGHT", -10, -7)
        r.head:SetPoint("RIGHT", r.when, "LEFT", -10, 0); r.head:SetWordWrap(false)
        r.body = UI.Text(r, 12, "textDim"); r.body:SetPoint("TOPLEFT", 34, -24); r.body:SetPoint("RIGHT", -10, 0)
        r.body:SetWordWrap(false)
        hist.rows[i] = r
        return r
    end

    local function layout()
        local w = f:GetWidth() or 800
        local wide = w >= 760
        local top = 8
        local compH = 22 + 34 + (comp.hint:GetStringHeight() or 14) + 14 + 18 + 30 + 14 + 18 + 96 + 14 + 20 + 16 + 30 + PAD
        comp:ClearAllPoints(); prev:ClearAllPoints()
        if wide then
            local half = math.floor((w - GAP) / 2)
            comp:SetPoint("TOPLEFT", 0, -top); comp:SetSize(half, compH)
            prev:SetPoint("TOPLEFT", comp, "TOPRIGHT", GAP, 0); prev:SetSize(w - half - GAP, compH)
        else
            comp:SetPoint("TOPLEFT", 0, -top); comp:SetSize(w, compH)
            prev:SetPoint("TOPLEFT", comp, "BOTTOMLEFT", 0, -GAP); prev:SetSize(w, 220)
        end
        hist:ClearAllPoints()
        hist:SetPoint("TOPLEFT", wide and comp or prev, "BOTTOMLEFT", 0, -GAP)
        hist:SetPoint("RIGHT", f, "RIGHT", 0, 0)
        hist:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
    end

    function f.Refresh()
        local officer = Notify.CanAnnounce()
        for _, e in ipairs({ comp.hint, comp.titleLabel, comp.titleEdit, comp.textLabel, comp.counter, box, comp.sound,
            comp.soundLabel, comp.send, comp.test, comp.status }) do e:SetShown(officer) end
        comp.locked:SetShown(not officer)
        local d = announceDraft()
        if not comp.titleEdit:HasFocus() then comp.titleEdit:SetText(d.title or "") end
        if not text:HasFocus() then text:SetText(d.text or "") end
        comp.sound:Refresh()
        layout()
        f.UpdatePreview()
        -- history
        local list = announceHistory()
        local avail = math.max(0, (hist:GetHeight() or 200) - 40)
        local fit = math.max(1, math.floor(avail / 44))
        for i, r in ipairs(hist.rows) do r:Hide() end
        for i = 1, math.min(#list, fit) do
            local e = list[i]
            local r = historyRow(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", hist, "TOPLEFT", 6, -34 - (i - 1) * 44)
            r:SetPoint("RIGHT", hist, "RIGHT", -6, 0)
            r.head:SetText((e.h or L.ANNOUNCE_KICKER) .. Theme.HexColor("muted", "  ·  " .. L.ANNOUNCE_FROM:format(senderName(e.f or "?"))))
            r.when:SetText(e.t and date("%d.%m. %H:%M", e.t) or "")
            r.body:SetText(e.x or "")
            r:Show()
        end
        hist.empty:SetShown(#list == 0)
    end

    f:SetScript("OnSizeChanged", function() if f:IsVisible() then f.Refresh() end end)
    ns.On("LG_ANNOUNCE", function() if f:IsVisible() then f.Refresh() end end)
    return f
end

---------------------------------------------------------------------------
-- Settings page: live preview on top, the options below
---------------------------------------------------------------------------
local PV_H, PV_HEAD = 236, 34

local function colorText(c, text)
    local r, g, b = UI.ToastColor(c)
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), text)
end

-- the toasts the preview shows for the type being edited
function Notify.PreviewKinds(sel)
    sel = sel or Notify.Settings().editKind or "lvl"
    local list = { sel }
    if sel == "lvl" then list[2] = "lvl:60" end
    for _, k in ipairs({ "prof", "first", "lvl", "loot" }) do
        if #list >= 3 then break end
        if k ~= sel then list[#list + 1] = k end
    end
    return list
end

local function buildPreview(content, onToggle)
    local box = UI.Panel(content, "panel", "borderDim")
    UI.Round(box, 3)
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetPoint("TOPRIGHT", -8, 0)
    box:SetHeight(PV_H)
    box.eye = UI.Icon(box, "eye", 14, "accent")
    box.eye:SetPoint("TOPLEFT", 12, -11)
    box.caption = UI.Text(box, 10, "muted", nil, nil, true)
    box.caption:SetText(ns.Upper(L.NTF_PREVIEW))
    box.sub = UI.Text(box, 11, "textDim")
    box.sub:SetPoint("LEFT", box.caption, "RIGHT", 10, 0)
    box.toggle = UI.IconButton(box, "chevron-down", 22, function() onToggle() end)
    box.toggle:SetPoint("TOPRIGHT", -8, -6)
    box.toggle.tip = L.NTF_PREVIEW_TOGGLE
    box.place = UI.Button(box, L.NTF_PLACE, 110, 24, function() ns.Window.ToggleMovers() end, "move")
    box.place:SetPoint("RIGHT", box.toggle, "LEFT", -8, 0)
    box.place.tip = { L.NTF_PLACE_TIP }
    box.show = UI.Button(box, L.NTF_SHOW_SAMPLES, 170, 24, function() Notify.ShowSamples(Notify.PreviewKinds()) end, "sparkles")
    box.show:SetPoint("RIGHT", box.place, "LEFT", -6, 0)
    box.show.tip = { L.NTF_SHOW_SAMPLES_TIP }
    box.replay = UI.Button(box, L.NTF_REPLAY, 96, 24, function() if box.Update then box.Update(true) end end, "rotate-ccw")
    box.replay:SetPoint("RIGHT", box.show, "LEFT", -6, 0)
    box.replay.tip = { L.NTF_REPLAY_TIP }
    -- the "screen": toasts and quick actions as they will stack
    box.screen = UI.Panel(box, "bg", "borderDim")
    box.screen:SetPoint("TOPLEFT", 10, -PV_HEAD)
    box.screen:SetPoint("BOTTOMLEFT", 10, 10)
    box.stack = UI.StackPreview(box.screen)
    box.stack:SetAllPoints()
    box.empty = UI.Text(box.screen, 11, "muted", "CENTER")
    box.empty:SetPoint("CENTER")
    -- chat lines in the chosen format
    box.chat = UI.Panel(box, "input", "borderDim")
    box.chat:SetPoint("TOPRIGHT", -10, -PV_HEAD)
    box.chat:SetPoint("BOTTOMRIGHT", -10, 10)
    box.chat:SetWidth(330)
    box.chatHead = UI.Text(box.chat, 10, "muted", nil, nil, true)
    box.chatHead:SetPoint("TOPLEFT", 10, -8)
    box.chatHead:SetText(ns.Upper(L.NTF_CHAT_PREVIEW))
    box.lines = {}
    -- each line under the one before (a long one wraps instead of running into the next);
    -- what does not fit is cut at the box
    if box.chat.SetClipsChildren then box.chat:SetClipsChildren(true) end
    box.chat.lgScrolls = true   -- (the look check: cut here on purpose)
    for i = 1, 6 do
        local fs = UI.Text(box.chat, 12, "text")
        fs:SetJustifyH("LEFT"); fs:SetWordWrap(true)
        if i == 1 then
            fs:SetPoint("TOPLEFT", 10, -26); fs:SetPoint("TOPRIGHT", -8, -26)
        else
            fs:SetPoint("TOPLEFT", box.lines[i - 1], "BOTTOMLEFT", 0, -5); fs:SetPoint("TOPRIGHT", box.lines[i - 1], "BOTTOMRIGHT", 0, -5)
        end
        box.lines[i] = fs
    end
    return box
end

UI.AddPage("notifications", L.PAGE_NOTIFY, 91, function(content, page)
    local n = Notify.Settings
    page.head = L.HEAD_NOTIFY
    -- the page in tabs (as on the Quality of life page): the notifications with
    -- their live preview, the congratulation messages, the history, bug reports & ideas
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
    holder:SetPoint("BOTTOMRIGHT")
    local function newPane() return UI.FormPane(holder) end
    local tabs = { toasts = newPane(), messages = newPane(), history = newPane(), more = newPane() }
    local form = tabs.toasts.form
    local fMsg, fLog, fMore = tabs.messages.form, tabs.history.form, tabs.more.form

    local pv
    local function layoutPreview()
        local open = n().previewOpen ~= false
        pv:SetHeight(open and PV_H or PV_HEAD)
        pv.screen:SetShown(open); pv.chat:SetShown(open)
        pv.replay:SetShown(open)
        Theme.SetIcon(pv.toggle.icon or pv.toggle, open and "chevron-down" or "chevron-right")
        local w = pv:GetWidth() or 900
        local left, top = UI.PreviewBandParts(pv, { pv.replay, pv.show, pv.place }, open, PV_HEAD)
        local band = left > 10
        local chat = open and w >= 720
        pv.chat:SetShown(chat)
        pv.chat:ClearAllPoints()
        pv.chat:SetPoint("TOPRIGHT", -10, -top)
        pv.chat:SetPoint("BOTTOMRIGHT", -10, 10)
        pv.chat:SetWidth(band and math.max(240, math.min(330, math.floor((w - left) * 0.4))) or 330)
        pv.screen:ClearAllPoints()
        pv.screen:SetPoint("TOPLEFT", left, -top)
        pv.screen:SetPoint("BOTTOMRIGHT", chat and pv.chat or pv, chat and "BOTTOMLEFT" or "BOTTOMRIGHT", chat and -10 or -10, chat and 0 or 10)
        if not band then
            pv.show:SetShown(w >= 520)
            pv.replay:SetShown(open and w >= 640)
            pv.sub:SetShown(w >= 760)
        end
        UI.PreviewBandToggle(pv, left)
    end
    -- the preview stays above the scrolling settings of the first tab
    pv = buildPreview(tabs.toasts, function()
        n().previewOpen = not (n().previewOpen ~= false)
        layoutPreview()
        if pv.Update then pv.Update() end
    end)
    form.scroll:ClearAllPoints()
    form.scroll:SetPoint("TOPLEFT", pv, "BOTTOMLEFT", 0, -8)
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    local function sel() return n().editKind or "lvl" end
    -- rebuilt only on a change (debounced) and only while the page is open
    function pv.Update(replay)
        pv.replayPending = pv.replayPending or replay
        ns.Debounce("notify-preview", 0.05, function()
            local r = pv.replayPending
            pv.replayPending = nil
            if pv:IsVisible() then pv.Render(r) end
        end)
    end
    function pv.Render(replay)
        if n().previewOpen == false then return end
        -- notifications only: quick action lines have their own preview on their page
        local count = pv.stack:Update(Notify.PreviewKinds(sel()), { replay = replay, qb = false })
        local qbShown = pv.stack.qbShown
        pv.empty:SetShown(count == 0 and not qbShown)
        pv.empty:SetText(not ns.Database.Settings().toasts and L.NTF_PREVIEW_OFF or "")
        local k = Notify.Kind(sel())
        local tags = {}
        if not Notify.KindOn(sel()) then tags[#tags + 1] = Theme.HexColor("bad", L.NTF_OFF) end
        if k.toast == false then tags[#tags + 1] = L.NTF_NO_TOAST end
        pv.sub:SetText(L.NTF_PREVIEW_SUB:format(Notify.KindLabel(sel())) .. (#tags > 0 and ("  ·  " .. table.concat(tags, " · ")) or ""))
        -- chat: a guild line for context, then the types with a chat line (the edited one first)
        local lines = { "|cff40ff40[Guild] [" .. SAMPLE[2].name .. "]: " .. L.NTF_SAMPLE_GUILDCHAT .. "|r" }
        local order = { sel() }
        for _, d in ipairs(KINDS) do if d.key ~= sel() then order[#order + 1] = d.key end end
        for _, key in ipairs(order) do
            if #lines >= #pv.lines then break end
            if Notify.Kind(key).chat and Notify.KindOn(key) then
                local title, text = Notify.SampleToast(key)
                lines[#lines + 1] = Notify.ChatText(key, title, text)
            end
        end
        if #lines == 1 then lines[2] = Theme.HexColor("muted", L.NTF_CHAT_NONE) end
        for i, fs in ipairs(pv.lines) do fs:SetText(lines[i] or "") end
    end
    pv:HookScript("OnSizeChanged", function() layoutPreview(); pv.Update() end)
    pv:HookScript("OnShow", function() layoutPreview(); pv.Update() end)
    Notify.PreviewChanged = function() if pv:IsVisible() then pv.Update() end end
    local function changed() UI.ToastAnchor(); pv.Update() end
    local function get(k) return function() return n()[k] end end
    local function set(k) return function(v) n()[k] = v; changed() end end

    -- 1. General: on/off, sound, when
    local general = form:Section(L.NOTIFY_GENERAL)
    general:Note(L.NOTIFY_HINT, { col = 0, height = 30 })
    general:Toggle(L.NOTIFY_ENABLED, function() return ns.Database.Settings().toasts end,
        function(v) ns.Database.Settings().toasts = v; changed(); ns.Window.RefreshDots() end, { tip = L.SET_TOASTS_TIP })
    general:Toggle(L.NTF_SOUNDS, get("sound"), set("sound"), { col = 2, tip = L.NTF_SOUNDS_TIP })
    general:Slider(L.SOUND_VOLUME, 0, 100, 5, function() return ns.SoundVolume() end,
        function(v) ns.Database.Settings().soundVolume = v end,
        { tip = L.SOUND_VOLUME_TIP, fmt = function(v) return v == 0 and L.SOUND_OFF or (v .. " %") end })
    general:Buttons({ { L.SOUND_TEST, function() ns.Sound("milestone") end } }, { col = 2 })
    general:Segment(L.NTF_COMBAT, { { value = "hold", text = L.NTF_COMBAT_HOLD }, { value = "show", text = L.NTF_COMBAT_SHOW } },
        get("combat"), set("combat"), { width = 220, tip = L.NTF_COMBAT_TIP })
    general:Segment(L.NTF_INSTANCE, { { value = "show", text = L.NTF_INSTANCE_SHOW }, { value = "important", text = L.NTF_INSTANCE_IMPORTANT },
        { value = "hide", text = L.NTF_INSTANCE_HIDE } }, get("instance"), set("instance"), { width = 300, tip = L.NTF_INSTANCE_TIP })
    general:Toggle(L.NTF_QUIET, get("raidQuiet"), set("raidQuiet"), { tip = L.NTF_QUIET_TIP })

    -- 2. every type as a line (design 3): switch · name · sample · what it does;
    -- a click opens its settings in three columns (pop-up · chat · sound) and the
    -- preview at the top shows it
    local function kindTip(key)
        return key == "announce" and L.NOTIFY_ANNOUNCE_TIP or key == "update" and L.NOTIFY_UPDATE_TIP
            or key == "awards" and L.NOTIFY_AWARDS_TIP or key == "loot" and L.NOTIFY_LOOT_TIP or L.NTF_GLANCE_TIP
    end
    local STYLES = { { value = "auto", text = L.NTF_STYLE_auto }, { value = "compact", text = L.NTF_STYLE_compact },
        { value = "card", text = L.NTF_STYLE_card }, { value = "highlight", text = L.NTF_STYLE_highlight } }
    local function styleText(v) for _, s in ipairs(STYLES) do if s.value == v then return s.text end end; return v end
    local function soundItems(key)
        local list = {}
        if not Notify.Def(key).feed then list[#list + 1] = { value = "default", text = L.NTF_SOUND_default } end
        for _, s in ipairs(Notify.SOUNDS) do list[#list + 1] = { value = s, text = L["NTF_SOUND_" .. s] } end
        list[#list + 1] = { value = "none", text = L.NTF_SOUND_none }
        return list
    end
    local kinds = form:Section(L.NOTIFY_WHAT, { wide = true, summary = function()
        local on = 0
        for _, def in ipairs(KINDS) do if Notify.KindOn(def.key) then on = on + 1 end end
        return (L.QOL_OV_COUNT or "%d of %d on"):format(on, #KINDS)
    end })
    kinds:Note(L.NTF_KINDS_NOTE, { col = 0, height = 22 })
    local kindList
    kindList = UI.FoldList(form, function()
        local out = {}
        for _, def in ipairs(KINDS) do
            local key = def.key
            local k = Notify.Kind(key)
            local title = Notify.SampleToast(key == "lvl" and "lvl:60" or key)
            local bits = {}
            if k.toast then bits[#bits + 1] = styleText(k.style) end
            if k.chat then bits[#bits + 1] = L.NTF_K_CHAT end
            if k.sound and k.sound ~= "none" then bits[#bits + 1] = L["NTF_SOUND_" .. k.sound] or k.sound end
            out[#out + 1] = {
                key = key, title = L[def.label], glyph = def.icon,
                sample = title and tostring(title):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or "",
                sampleColor = { Theme.Color(def.color == "accent" and "accent" or "textDim") },
                when = #bits > 0 and table.concat(bits, " · ") or L.NTF_OFF,
                get = function() return Notify.KindOn(key) end,
                set = function(v) Notify.SetKindOn(key, v); changed() end,
                tip = function() return { kindTip(key) } end,
                changed = function() form:Refresh() end,
                onOpen = function() if n().editKind ~= key then n().editKind = key; pv.Update(true) end end,
                build = function(pop)
                    local d = Notify.Def(key)
                    local function kg(f) return function() return Notify.Kind(key)[f] end end
                    local function ks(f) return function(v) Notify.Kind(key)[f] = v; changed() end end
                    pop:Heading(L.NTF_K_TOAST)
                    pop:Toggle(L.NTF_K_TOAST, kg("toast"), ks("toast"))
                    pop:Dropdown(L.NTF_K_STYLE, STYLES, kg("style"), ks("style"))
                    local colors = {}
                    for _, c in ipairs(UI.TOAST_COLORS) do colors[#colors + 1] = { value = c, text = colorText(c, L["NTF_COLOR_" .. c]) } end
                    pop:Dropdown(L.NTF_K_COLOR, colors, kg("color"), ks("color"))
                    pop:Slider(L.NTF_K_DURATION, 0, 30, 1, kg("duration"), ks("duration"),
                        function(v) return v == 0 and L.NTF_DEFAULT or ("%d s"):format(v) end)
                    pop:Heading(L.NTF_K_CHAT)
                    pop:Toggle(L.NTF_K_CHAT, kg("chat"), ks("chat"))
                    if d.gz then pop:Toggle(L.NTF_K_GZ, kg("gz"), ks("gz")) end
                    -- filters of the type
                    if key == "lvl" then
                        pop:Slider(L.NOTIFY_LEVEL_FROM, 10, 60, 10, get("levelMin"), set("levelMin"),
                            function(v) return v >= 60 and "60" or (v .. "+") end)
                        pop:Dropdown(L.NTF_LEVEL_STEP, { { value = 10, text = L.NTF_EVERY_10 }, { value = 20, text = L.NTF_EVERY_20 } },
                            get("levelStep"), set("levelStep"))
                    elseif key == "loot" then
                        pop:Dropdown(L.NOTIFY_LOOT_FROM, { { value = 3, text = L.QUALITY_RARE }, { value = 4, text = L.QUALITY_EPIC },
                            { value = 5, text = L.QUALITY_LEGENDARY } }, get("lootQuality"), set("lootQuality"))
                    elseif key == "boss" then
                        pop:Toggle(L.NTF_RAID_ONLY, function() return not n().dungeonBoss end, function(v) n().dungeonBoss = not v; changed() end)
                    end
                    pop:Heading(L.NTF_K_SOUND)
                    pop:Dropdown(L.NTF_K_SOUND, soundItems(key), kg("sound"), function(v)
                        Notify.Kind(key).sound = v
                        -- hear it right away
                        if v ~= "none" and v ~= "default" then ns.Sound(v) end
                        changed()
                    end)
                    if key == "ach" then pop:Info("", L.NTF_ACH_SOUND_NOTE) end
                    pop:Button(nil, L.NTF_SHOW_ONE, function() Notify.ShowSamples({ key == "lvl" and "lvl:60" or key }) end, "sparkles")
                    pop:Button(nil, L.NTF_RESET_KIND, function() Notify.ResetKind(key); form:Refresh(); changed(); if kindList then kindList.Rebuild() end end, "rotate-ccw")
                end,
            }
        end
        return out
    end)
    kinds:Custom(kindList, 100, { plain = true })
    Notify.kindList = kindList
    kindList.Rebuild()

    -- 4. Chat lines: format, all types at once
    local chat = form:Section(L.NTF_CHAT)
    chat:Segment(L.NTF_CHAT_FMT, { { value = "tag", text = L.NTF_CHAT_FMT_tag }, { value = "kicker", text = L.NTF_CHAT_FMT_kicker },
        { value = "icon", text = L.NTF_CHAT_FMT_icon } }, get("chatFmt"), set("chatFmt"), { width = 300, tip = L.NTF_CHAT_FMT_TIP })
    chat:Info(L.NTF_CHAT_EXAMPLE, function()
        local title, text = Notify.SampleToast(sel())
        return Notify.ChatText(sel(), title, text)
    end, { labelWidth = 110, col = 0 })
    chat:Buttons({
        { L.NTF_CHAT_ALL_ON, function() for _, def in ipairs(KINDS) do Notify.Kind(def.key).chat = true end; form:Refresh(); changed() end, width = 150 },
        { L.NTF_CHAT_ALL_OFF, function() for _, def in ipairs(KINDS) do Notify.Kind(def.key).chat = def.chat or false end; form:Refresh(); changed() end, width = 150 },
    }, { col = 0 })

    -- 5. Look & layout of the stack, and how notifications behave
    -- "⋮" of a toast text: size (0 = the look's own), outline (unset = soft shadow) and
    -- colour (unset = the look's colour); UI/Toast.lua applies them on every fill
    local function textMore(prefix, color)
        local Q = ns.QoLKit
        local size = Q.TextOptions(n, prefix, nil, changed, nil, { noOutline = true, noColor = true })
        local col = Q.TextOptions(n, prefix, nil, changed, true, { noOutline = true, color = color })
        return function(pop)
            size(pop)
            pop:Dropdown(L.TEXT_OUTLINE, Q.OutlineItems, function() return n()[prefix .. "Outline"] or "SHADOW" end,
                function(v) n()[prefix .. "Outline"] = v; changed() end)
            col(pop)
        end
    end
    local lay = form:Section(L.NTF_LOOK_LAYOUT, { grid = true })
    lay:Slider(L.NTF_MAX, 1, 6, 1, get("max"), set("max"), { fmt = function(v) return ("%d"):format(v) end, tip = L.NTF_MAX_TIP })
    lay:Segment(L.NTF_GROW, { { value = "down", text = L.NTF_GROW_DOWN }, { value = "up", text = L.NTF_GROW_UP } },
        get("grow"), set("grow"), { width = 180, tip = L.NTF_GROW_TIP })
    lay:Slider(L.NTF_SPACING, 0, 24, 1, get("spacing"), set("spacing"), { fmt = function(v) return ("%d px"):format(v) end })
    lay:Slider(L.NTF_WIDTH, 280, 520, 10, get("width"), set("width"), { fmt = function(v) return ("%d px"):format(v) end,
        more = textMore("title", { Theme.Color("accent") }), moreTitle = L.NTF_TEXT_TITLE })
    lay:Slider(L.MOVE_SCALE, 0.6, 1.6, 0.05, UI.ToastScale, function(v) ns.Database.Settings().movers.toastScale = v; changed() end,
        { fmt = function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end,
          more = textMore("text", { Theme.Color("text") }), moreTitle = L.NTF_TEXT_MAIN })
    lay:Toggle(L.NTF_ROUND_ICONS, get("roundIcons"), set("roundIcons"), { tip = L.NTF_ROUND_ICONS_TIP })
    lay:Toggle(L.NTF_PAUSE, get("pause"), set("pause"), { tip = L.NTF_PAUSE_TIP })
    lay:Toggle(L.NTF_GROUP, get("group"), set("group"), { tip = L.NTF_GROUP_TIP })
    lay:Toggle(L.NTF_FX, get("fx"), set("fx"), { tip = L.NTF_FX_TIP })

    -- 6. Notifications & quick actions: one anchor
    local stack = form:Section(L.NTF_STACK)
    stack:Note(L.NTF_APART_NOTE, { col = 0, height = 30 })
    stack:Buttons({ { L.NTF_PLACE, function() ns.Window.ToggleMovers() end, width = 150, icon = "move", tip = L.NTF_PLACE_TIP },
        { L.NTF_QB_OPTIONS, function() ns.Window.ShowSettings("quick") end, width = 190, icon = ns.Theme.PageIcon("quick") } }, { col = 0 })

    -- 7. samples and tests
    local test = form:Section(L.NOTIFY_TEST)
    test:Buttons({
        { L.NTF_SHOW_SAMPLES, function() Notify.ShowSamples() end, width = 170, icon = "sparkles" },
        { L.NOTIFY_TEST_LEVEL, function() Notify.Test("lvl") end, width = 170 },
        { L.NOTIFY_TEST_LOOT, function() Notify.Test("loot") end, width = 170 },
        { L.NOTIFY_TEST_JOIN, function() Notify.Test("join") end, width = 170 },
        { L.NTF_TEST_GROUP, function() Notify.Test("group") end, width = 170 },
        { L.NOTIFY_TEST_ANNOUNCE, function() Notify.TestAnnounce() end, width = 170 },
        { L.MOVE_ELEMENTS, function() ns.Window.ToggleMovers() end, width = 170, icon = "move" },
    }, { col = 0 })

    -- 8. what the congratulation clicks write (placeholders)
    local msgs = fMsg:Section(L.MSG_SECTION, { wide = true })
    msgs:Note(L.MSG_HINT, { col = 0, height = 30 })
    ns.Messages.Rows(msgs, { "gratzLevel", "gratzLoot", "gratzProf", "welcome" })

    -- 9. history of every notification, the bell on screen
    -- (the log is a module of its own: switched off, its card hides)
    local logCard = fLog:Section(L.NLOG_SECTION, { show = function() return ns.NotifyLog ~= nil and ns.NotifyLog.ModuleOn() end })
    local function lg() return ns.NotifyLog and ns.NotifyLog.Settings() or {} end
    logCard:Toggle(L.NLOG_ENABLED, function() return lg().enabled end, function(v) lg().enabled = v; ns.NotifyLog.Layout() end,
        { tip = L.NLOG_ENABLED_TIP })
    logCard:Slider(L.NLOG_MAX, 20, 200, 10, function() return lg().max end, function(v) lg().max = v end, { col = 2 })
    logCard:Toggle(L.NLOG_BELL, function() return lg().bell end, function(v) lg().bell = v; ns.NotifyLog.Layout() end,
        { tip = L.NLOG_BELL_OPT_TIP })
    logCard:Toggle(L.NLOG_BADGE, function() return lg().badge end, function(v) lg().badge = v; ns.NotifyLog.Refresh() end, { col = 2,
        more = function(pop)
            local up = function() ns.NotifyLog.Refresh() end
            ns.QoLKit.TextOptions(lg, "badgeText", nil, up, nil, { color = { 1, 1, 1 } })(pop)
            pop:Color(L.NLOG_BADGE_BG, function()
                local c = lg().badgeBg
                if type(c) == "table" then return c[1], c[2], c[3], nil, c.m end
                return Theme.Color("bad")
            end, function(r, g, b, _, m) lg().badgeBg = UI.ColorTable(r, g, b, nil, m); up() end, nil, function() lg().badgeBg = nil; up() end)
        end, moreTitle = L.NLOG_BADGE })
    logCard:Buttons({ { L.NLOG_OPEN, function() ns.NotifyLog.Show() end, width = 150, icon = "bell" },
        { L.NLOG_CLEAR, function() ns.NotifyLog.Clear() end, width = 150, icon = "trash-2" } }, { col = 0 })

    -- 10. not about notifications themselves: bug reports, ideas, update reminders, announcements
    -- bug reports (errors of this addon)
    local bugs = fMore:Section(L.BUG_SECTION)
    local function bg() return ns.Bugs.Settings() end
    bugs:Toggle(L.BUG_SET_ENABLED, function() return bg().enabled end, function(v) bg().enabled = v end, { tip = L.BUG_SET_ENABLED_TIP })
    bugs:Toggle(L.BUG_SET_BUTTON, function() return bg().button end, function(v)
        bg().button = v
        if not v and ns.Bugs.button then ns.Bugs.button:Hide() end   -- an offered button goes at once
    end, { col = 2, tip = L.BUG_SET_BUTTON_TIP,
        more = function(pop)
            local up = function() if ns.Bugs.StyleButton then ns.Bugs.StyleButton() end end
            ns.QoLKit.TextOptions(bg, "btnText", nil, up, nil, { color = { 1, 1, 1 } })(pop)
            pop:Color(L.BUG_BUTTON_EDGE, function()
                local c = bg().btnEdge
                if type(c) == "table" then return c[1], c[2], c[3], nil, c.m end
                return Theme.Color("bad")
            end, function(r, g, b, _, m) bg().btnEdge = UI.ColorTable(r, g, b, nil, m); up() end, nil, function() bg().btnEdge = nil; up() end)
        end, moreTitle = L.BUG_SET_BUTTON })
    bugs:Info(L.BUG_SET_QUEUE, function() return L.BUG_SET_QUEUE_N:format(#bg().queue) end)
    bugs:Toggle(L.BUG_SET_INBOX_TOAST, function() return bg().inboxToast end, function(v) bg().inboxToast = v end,
        { show = function() return ns.Bugs.IsReceiver() end, tip = L.BUG_SET_INBOX_TOAST_TIP })
    bugs:Buttons({ { L.BUG_SET_CLEAR_QUEUE, function() wipe(bg().queue); fMore:Refresh() end, width = 170, icon = "trash-2" },
        { L.BUG_SET_TEST, function() ns.Bugs.Test() end, width = 170, icon = "bug" } }, { col = 0 })
    bugs:Buttons({ { L.BUG_SET_INBOX, function() ns.BugInbox.Open() end, width = 170, icon = "bug" } },
        { col = 0, show = function() return ns.Bugs.IsReceiver() end })

    -- feature requests (ideas for the addon → officers)
    local ideas = fMore:Section(L.FEAT_SECTION, { show = function() return ns.Features ~= nil and ns.Features.On() end })
    ideas:Note(L.FEAT_SET_NOTE, { col = 0, height = 30 })
    ideas:Toggle(L.FEAT_SET_INBOX_TOAST, function() return ns.Features and ns.Features.Settings().inboxToast end,
        function(v) ns.Features.Settings().inboxToast = v end, { show = function() return ns.Features ~= nil and ns.Features.IsReceiver() end, tip = L.FEAT_SET_INBOX_TOAST_TIP })
    ideas:Info(L.FEAT_SET_SENT, function()
        local f = ns.Features and ns.Features.Settings() or { mine = {}, queue = {} }
        return L.FEAT_SET_SENT_N:format(#f.mine, #f.queue)
    end)
    ideas:Buttons({ { L.FEAT_FOOTER, function() ns.Features.ShowDialog() end, width = 170, icon = "sparkles" } }, { col = 0 })
    ideas:Buttons({ { L.FEAT_SET_INBOX, function() ns.FeatureInbox.Open() end, width = 170, icon = "shield" } },
        { col = 0, show = function() return ns.Features ~= nil and ns.Features.IsReceiver() end })

    -- update reminders from officers, and the officers' side
    local nudge = fMore:Section(L.NUDGE_SECTION)
    local function nd() return ns.Versions.NudgeSettings() end
    nudge:Toggle(L.NUDGE_SET_ACCEPT, function() return nd().accept end, function(v) nd().accept = v end, { tip = L.NUDGE_SET_ACCEPT_TIP })
    nudge:Slider(L.NUDGE_SET_COOLDOWN, 10, 120, 5, function() return nd().cooldown end, function(v) nd().cooldown = v end,
        { col = 2, fmt = function(v) return v .. " min" end, locked = function() return not ns.Versions.CanNudge() end,
          lockTip = L.NUDGE_ONLY_OFFICERS, tip = L.NUDGE_SET_COOLDOWN_TIP })

    -- announcements are written in Guild admin › Announcement (officers); here only a link
    local ann = fMore:Section(L.ANNOUNCE_SECTION)
    ann:Note(L.ANNOUNCE_MOVED, { col = 0, height = 30 })
    ann:Buttons({ { L.ANNOUNCE_OPEN, function() Notify.OpenAnnounce() end, width = 200, icon = "megaphone" } },
        { col = 0, show = function() return Notify.CanAnnounce() end })

    -- every change (also sliders, which do not refresh the form) updates the preview
    local baseRefresh = form.Refresh
    function form:Refresh() baseRefresh(self); pv.Update() end
    for _, t in pairs(tabs) do t.form:Layout() end

    local bar = UI.SubTabs(content, {
        { key = "toasts", title = L.NTF_TAB_TOASTS, icon = "bell" },
        { key = "messages", title = L.NTF_TAB_MESSAGES, icon = "message-circle" },
        { key = "history", title = L.NTF_TAB_HISTORY, icon = "scroll-text" },
        { key = "more", title = L.NTF_TAB_MORE, icon = "bug" },
    }, function(key)
        for k, t in pairs(tabs) do t:SetShown(k == key) end
        tabs[key].Refresh()
        if key == "toasts" then layoutPreview() end
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    bar:Select("toasts")
    for key, t in pairs(tabs) do t.form.reveal = function() bar:Select(key) end end
    page.ShowTab = function(key) if tabs[key] then bar:Select(key) end end

    page.Search = function(text) return UI.TabSearch(bar, tabs, text) end
    page.SearchEnter = function() tabs[bar.current].form:JumpFirst() end
    page.OnShow = function()
        tabs[bar.current].Refresh()
        if bar.current == "toasts" then layoutPreview() end
    end
    page.preview = pv
    layoutPreview()
end, { section = "settings", icon = "newspaper", group = "general", active = function() return ns.Database.Settings().toasts ~= false end })
