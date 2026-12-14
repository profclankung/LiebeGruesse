-- Cooldown displays: freely configurable bar or icon groups. Spells are
-- placed by column and row ; every display has its
-- own style (size, texture, font, colors, text, growth, sorting).
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Spells, Cooldowns = ns.CooldownSpells, ns.Cooldowns

local Bars = {}
ns.CooldownBars = Bars
local frames = {}

local function settings() return ns.Database.Settings().cd end

---------------------------------------------------------------------------
-- Display definitions
---------------------------------------------------------------------------
-- Default look of the bars:
-- Expressway with outline, white text, class-coloured bars that fill from the
-- right while on cooldown, icon left (zoom 30 %), 1 px black borders,
-- remaining time on the right (hidden when ready), ready bars fade in boss fights.
local STYLE_DEFAULTS = {
    enabled = true, mode = "bars", width = 110, height = 15, spacing = 0, colSpacing = 0, scale = 1,
    showIcon = true, iconSide = "LEFT", iconZoom = 0.3, texture = "Flat", font = "Expressway", fontSize = 10,
    outline = "OUTLINE", labelOffset = 2, textFormat = "name", showTime = true, readyText = "", hideReadyTime = true,
    colorMode = "wa", barColor = { 0.376, 0.376, 0.376, 1 },
    cdColorMode = "same", cdColor = { 0.3, 0.3, 0.3, 1 }, bgColor = { 0, 0, 0, 0.5 }, textColorMode = "white",
    textColor = { 1, 1, 1, 1 }, readyColor = { 1, 1, 1, 1 }, fill = "fill", reverse = true, grow = "DOWN", sort = "name",
    hideReady = false, hideRunning = false, excludeSelf = false, collapse = true, showTitle = true, nameAbove = false, iconSize = 32, iconsPerRow = 5,
    iconWidth = 30, iconHeight = 26, iconBorder = "none",
    -- icons: where time and name sit (and their size, 0 = by the icon)
    iconTimePos = "CENTER", iconTimeSize = 0, iconTimeX = 0, iconTimeY = 0,
    iconNamePos = "BELOW", iconNameSize = 0, iconNameX = 0, iconNameY = 0,
    showNames = true, border = true, fadeReady = true, fadeAlpha = 0.5, deadAlpha = 0.35,
    -- fades glide (entries dimming / brightening, the display showing / hiding)
    smoothFade = true,
    -- icons: darken the icon while on cooldown (ready = bright)
    iconDimCd = false,
    -- other players' entries fade while the game blocks addon messages (no fresh data);
    -- off by default: in dungeons with addon restrictions everyone else stayed faded
    fadeStale = true, staleAlpha = 0.45,
    -- attached to the group's unit frames : side, offset, alignment
    attach = false, attachSide = "LEFT", attachX = 2, attachY = 0, attachAlign = "TOP",
    -- conditions: where the display is shown (solo off by default: nobody's cooldowns to watch)
    whenSolo = false, whenParty = true, whenRaid = true, where = "any", combat = "any",
    -- hide the whole display while nothing in it is on cooldown
    hideIdle = false,
    -- at most this many entries (0 = all)
    maxEntries = 0,
    -- icons: one row per player (name in class colour, then their icons)
    byPlayer = false, nameWidth = 64,
    -- icons: "H" = lines side by side (wrap after "icons per line" into the next row),
    -- "V" = stacked (wrap into the next column)
    orient = "H",
}

-- Bar colours (slightly different from the default class colours)
local WA_CLASS = {
    DRUID = { 0.902, 0.494, 0.133 }, HUNTER = { 0.659, 0.788, 0.486 }, MAGE = { 0.314, 0.741, 0.855 },
    PALADIN = { 0.918, 0.588, 0.733 }, PRIEST = { 0.8, 0.8, 0.8 }, ROGUE = { 0.941, 0.906, 0.467 },
    SHAMAN = { 0.086, 0.439, 0.780 }, WARLOCK = { 0.569, 0.573, 0.894 }, WARRIOR = { 0.741, 0.608, 0.463 },
}
Bars.WA_CLASS = WA_CLASS

-- (1.5: sizes, fill and layout columns of the author's displays)
local BUILTIN_DISPLAYS = {
    raid = { name = "CD_GROUP_RAID", order = 1, enabled = false, scale = 1.35, reverse = false, colSpacing = 0,
        maxEntries = 40, boardCols = 4 },
    kick = { name = "CD_GROUP_KICK", order = 2, enabled = false, width = 127, height = 26, fontSize = 15, texture = "Flat",
        bgColor = { 0, 0, 0, 0.75 }, labelOffset = 3, scale = 0.85, reverse = false, boardCols = 1 },
    -- one row per player (name + icons), larger square icons; on cooldown the
    -- swipe and the seconds show, the icon keeps its colours (as before 1.0.98)
    party = { name = "CD_GROUP_PARTY", order = 3, mode = "icons", enabled = false, attach = true, showNames = false,
        whenSolo = false, whenRaid = false, byPlayer = true,
        iconWidth = 30, iconHeight = 25, iconSize = 26, iconBorder = "black", iconDimCd = false, iconsPerRow = 4, spacing = 2,
        nameWidth = 72, boardCols = 9 },
}
-- the group icons' look before 1.0.97 (kept when changed by the player)
local OLD_PARTY_LOOK = { iconWidth = 30, iconHeight = 26, iconBorder = "none", spacing = 1 }

-- Default spots (nothing saved = default; dragging saves a position):
-- raid cooldowns in the top-left corner (below where the player frame usually sits),
-- group icons left-middle where party frames usually are, interrupts right above them.
local DEFAULT_POS = {
    raid = { "TOPLEFT", "TOPLEFT", 20, -125 },
    kick = { "BOTTOMLEFT", "LEFT", 20, 20 },
    party = { "TOPLEFT", "LEFT", 20, -10 },
}
Bars.DEFAULT_POS = DEFAULT_POS

-- Style keys reset by "classic look" (layout, spells and position stay)
local LOOK_KEYS = { "width", "height", "colSpacing", "spacing", "showIcon", "iconSide", "iconZoom", "texture", "font",
    "fontSize", "outline", "labelOffset", "textFormat", "showTime", "readyText", "hideReadyTime", "colorMode", "barColor",
    "cdColorMode", "bgColor", "textColorMode", "textColor", "readyColor", "fill", "reverse", "border", "fadeReady",
    "fadeAlpha", "deadAlpha", "smoothFade" }

local function copyValue(v) return type(v) == "table" and { v[1], v[2], v[3], v[4] } or v end

function Bars.ApplyWALook(key)
    local d = settings().displays[key]
    if not d then return end
    local builtin = BUILTIN_DISPLAYS[key] or {}
    for _, k in ipairs(LOOK_KEYS) do
        local v = builtin[k]
        if v == nil then v = STYLE_DEFAULTS[k] end
        d[k] = copyValue(v)
    end
end

-- "Apply this look to…": the look of one display onto others (bars and icons
-- look, sizes, texts, colours, fades); spells, players, conditions, mode and
-- position stay their own
local COPY_EXTRA = { "scale", "iconSize", "iconsPerRow", "iconWidth", "iconHeight", "iconBorder", "iconTimePos", "iconTimeSize",
    "iconTimeX", "iconTimeY", "iconNamePos", "iconNameSize", "iconNameX", "iconNameY", "showNames", "iconDimCd", "nameWidth",
    "sort", "staleAlpha", "glowReady" }
function Bars.CopyLook(from, to)
    local src, dst = settings().displays[from], settings().displays[to]
    if not src or not dst or from == to then return false end
    for _, list in ipairs({ LOOK_KEYS, COPY_EXTRA }) do
        for _, k in ipairs(list) do
            if src[k] ~= nil then dst[k] = copyValue(src[k]) end
        end
    end
    return true
end

Bars.STYLE_DEFAULTS = STYLE_DEFAULTS
-- the value a field of a display starts with (the settings mark changed ones)
function Bars.DefaultOf(key, field)
    local builtin = BUILTIN_DISPLAYS[key]
    local v = builtin and builtin[field]
    if v == nil then v = STYLE_DEFAULTS[field] end
    return v
end

function Bars.Display(key)
    local all = settings().displays
    local d = all[key]
    if not d then
        local builtin = BUILTIN_DISPLAYS[key]
        if not builtin then return nil end
        d = { name = L[builtin.name], order = builtin.order }
        for k, v in pairs(builtin) do if k ~= "name" then d[k] = v end end
        all[key] = d
    end
    for k, v in pairs(STYLE_DEFAULTS) do
        if d[k] == nil then d[k] = type(v) == "table" and { v[1], v[2], v[3], v[4] } or v end
    end
    return d
end

local mergePicks   -- defined with the templates below
function Bars.Keys()
    local cd = settings()
    if (cd.styleVersion or 0) < 2 then
        -- v0.6.6: existing displays get the classic look once
        for key in pairs(cd.displays) do if cd.displays[key].mode ~= "icons" then Bars.ApplyWALook(key) end end
        cd.styleVersion = 2
    end
    for key in pairs(BUILTIN_DISPLAYS) do Bars.Display(key) end
    mergePicks()
    if not Bars.tempCleaned then
        -- a test display left over from a /reload during the test
        Bars.tempCleaned = true
        for key, d in pairs(cd.displays) do
            if d.temp then cd.displays[key] = nil; cd.pos[key] = nil end
        end
    end
    if not cd.partyOnlyMigrated then
        -- v1.0.44: the group icons only show in a 5-man party
        cd.partyOnlyMigrated = true
        local p = cd.displays.party
        if p then p.whenSolo, p.whenRaid = false, false end
    end
    if not cd.defaultsHidden then
        -- v1.0.41: the built-in raid cooldown and interrupt displays start hidden
        cd.defaultsHidden = true
        if cd.displays.raid then cd.displays.raid.enabled = false end
        if cd.displays.kick then cd.displays.kick.enabled = false end
    end
    for _, d in pairs(cd.displays) do
        -- v1.0.41: English texture names
        local tex = d.texture and ns.Theme.LEGACY_TEXTURE[d.texture]
        if tex and (tex == "Flat" or tex == "Gloss") then d.texture = tex end
    end
    if not cd.attachMigrated then
        -- v0.8.7: the party icons hang at the party frames
        cd.attachMigrated = true
        local p = cd.displays.party
        if p then p.attach, p.showNames = true, false end
    end
    if not cd.soloPerDisplay then
        -- v1.0.97: "show solo" is a condition of each display, no longer a global
        -- switch; with the old switch off no display showed solo
        cd.soloPerDisplay = true
        if not cd.showSolo then for _, d in pairs(cd.displays) do d.whenSolo = false end end
    end
    if not cd.partyLookV2 then
        -- v1.0.97: group icons one row per player; the new look only if the old one was unchanged
        cd.partyLookV2 = true
        local p = cd.displays.party
        if p then
            p.byPlayer = true
            local same = true
            for k, v in pairs(OLD_PARTY_LOOK) do if p[k] ~= v then same = false end end
            if same then
                for k in pairs(OLD_PARTY_LOOK) do p[k] = BUILTIN_DISPLAYS.party[k] end
            end
        end
    end
    if not cd.lookV3 then
        -- v1.0.98: back to the 1.0.97 behaviour – group icons are not greyed out
        -- on cooldown, other players' entries do not fade while messages are blocked
        cd.lookV3 = true
        if cd.displays.party then cd.displays.party.iconDimCd = false end
        for _, d in pairs(cd.displays) do d.fadeStale = false end
    end
    if not cd.staleReadyV7 then
        -- 1.5: the fade is back, but only for "ready" entries of others while the
        -- game blocks messages (boss fights) – a running cooldown is known exactly
        cd.staleReadyV7 = true
        for _, d in pairs(cd.displays) do d.fadeStale = true end
    end
    if not cd.barsSharedV6 then
        -- 1.5: bars touch and share one thin border – the old default gap of 1
        -- between bars and columns goes (a gap someone chose stays)
        cd.barsSharedV6 = true
        for _, d in pairs(cd.displays) do
            if d.mode ~= "icons" then
                if d.spacing == 1 then d.spacing = 0 end
                if d.colSpacing == 1 then d.colSpacing = 0 end
            end
        end
    end
    if not cd.fadeV4 then
        -- v1.1.1: ready bars in boss fights fade to 50 % instead of 10 % (the
        -- old default only; an opacity someone chose stays)
        cd.fadeV4 = true
        for _, d in pairs(cd.displays) do
            if d.fadeAlpha and math.abs(d.fadeAlpha - 0.1) < 0.001 then d.fadeAlpha = 0.5 end
        end
    end
    local keys = {}
    for key in pairs(settings().displays) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local da, db = settings().displays[a], settings().displays[b]
        if (da.order or 99) ~= (db.order or 99) then return (da.order or 99) < (db.order or 99) end
        return a < b
    end)
    return keys
end

-- Templates for own bars: { ids = {...} and/or pick = function(spell, class) -> bool,
-- onlyMe, mySubgroup, style = { display settings }, kind = how the picker previews it }
-- Only spells of Spells.lua can be picked; ids that are missing are skipped.
local INTERRUPT = function(spell) return spell.cat == "interrupt" end
-- party frame interrupts: each member's kick right next to their frame; ready = bright,
-- on cooldown = dark with the seconds left
local PARTY_ICONS = { mode = "icons", attach = true, attachSide = "LEFT", attachX = 2, attachY = 0, attachAlign = "TOP",
    iconWidth = 28, iconHeight = 28, iconsPerRow = 4, spacing = 2, iconBorder = "black", showNames = false,
    iconDimCd = true, sort = "name", whenSolo = false, whenParty = true, whenRaid = false, byPlayer = true }
local TEMPLATES = {
    partykicks = { kind = "attach", pick = INTERRUPT, style = PARTY_ICONS },
    kicks = { mySubgroup = true, pick = INTERRUPT },
    raiddef = { ids = { 1022, 6940, 1044, 10060, 29166, 16190, 740, 633, 6346 } },
    bres = { ids = { 20484, 20707, 19752, 20608 }, style = { sort = "ready" } },
    tanks = { ids = { 871, 12975, 22812, 22842, 6940, 1022, 633, 1311015, 5209, 1161 } },
    healing = { ids = { 29166, 16190, 10060, 740, 20484, 633, 19752, 20707, 17116, 16188, 14751, 20216 } },
    cc = { kind = "icons", pick = function(spell) return spell.cat == "cc" end,
        style = { mode = "icons", iconsPerRow = 6, iconWidth = 28, iconHeight = 28, showNames = false, byPlayer = true,
            spacing = 2, iconBorder = "black", iconDimCd = true } },
    taunts = { ids = { 355, 6795, 694, 1161, 5209 } },
    immunities = { ids = { 11958, 642, 1022, 1044 } },
    -- your own cooldowns are worth watching solo, too
    mine = { onlyMe = true, pick = function(spell, class) return spell.class == class or spell.class == "ALL" end,
        style = { whenSolo = true } },
    empty = { kind = "empty" },
}
Bars.TEMPLATES = TEMPLATES
Bars.TEMPLATE_ORDER = { "partykicks", "kicks", "raiddef", "bres", "tanks", "healing", "cc", "taunts", "immunities", "mine", "empty" }

-- spells a template starts with (in list order)
function Bars.TemplateSpells(template)
    local t = TEMPLATES[template or "empty"] or TEMPLATES.empty
    local _, class = ns.Call(UnitClass, "player")
    local out = {}
    for _, spell in ipairs(Spells.list) do
        local on = false
        if t.ids then for _, id in ipairs(t.ids) do if id == spell.id then on = true end end end
        if t.pick and t.pick(spell, class) then on = true end
        if on then out[#out + 1] = spell end
    end
    return out
end

-- how the picker draws a template: "bars", "icons", "attach" or "empty"
function Bars.TemplateKind(template)
    local t = TEMPLATES[template or "empty"] or TEMPLATES.empty
    return t.kind or "bars"
end

-- Creates a display with the template's spells in one column (arranged like
-- any other display on the cooldowns page). template: a key, or a list of
-- keys to combine – each template gets a column of its own named after it
-- (a spell already in an earlier column stays there); the look comes from
-- the first one that has its own, "only me" / "my group" only when every
-- picked template has it.
-- key (optional): a fixed key, e.g. for the test display
function Bars.AddDisplay(template, key)
    local list = type(template) == "table" and template or { template }
    local picked = {}
    for _, t in ipairs(list) do if TEMPLATES[t] and t ~= "empty" then picked[#picked + 1] = t end end
    local n = 1
    while settings().displays["custom" .. n] do n = n + 1 end
    key = key or ("custom" .. n)
    local names, onlyMe, mySubgroup, style = {}, #picked > 0, #picked > 0, nil
    for _, t in ipairs(picked) do
        local def = TEMPLATES[t]
        names[#names + 1] = L["CD_TPL_" .. t]
        onlyMe = onlyMe and def.onlyMe == true
        mySubgroup = mySubgroup and def.mySubgroup == true
        style = style or def.style
    end
    local d = { name = #names > 0 and table.concat(names, " + ") or L.CD_NEW_DISPLAY:format(n),
        order = 10 + n, onlyMe = onlyMe, mySubgroup = mySubgroup,
        players = "", width = 150, height = 18, fontSize = 11, template = picked[1] or "empty" }
    if #picked > 1 then d.templates = picked end
    for k, v in pairs(style or {}) do d[k] = copyValue(v) end
    settings().displays[key] = d
    local placed = {}
    for col, t in ipairs(picked) do
        local row = 0
        for _, spell in ipairs(Bars.TemplateSpells(t)) do
            if not placed[spell] then
                placed[spell] = true
                row = row + 1
                Spells.SetPlace(spell, key, col, row)
            end
        end
        if #picked > 1 then d.colNames = d.colNames or {}; d.colNames[col] = L["CD_TPL_" .. t] end
    end
    if #picked > 1 then d.boardCols = #picked end
    Bars.Display(key)
    Bars.Layout()
    return key
end

function Bars.IsBuiltin(key) return BUILTIN_DISPLAYS[key] ~= nil end

-- Before 1.1 own displays had their own spell list ("pick"): now their spells
-- are placed like in every other display (column 1, in list order; "Columns"
-- keeps spreading them as before).
function mergePicks()
    local cd = settings()
    if cd.picksMerged or #Spells.list == 0 then return end
    cd.picksMerged = true
    for key, d in pairs(cd.displays) do
        if d.pick then
            local row = 0
            for _, spell in ipairs(Spells.list) do
                if d.picks and d.picks[spell.id] then row = row + 1; Spells.SetPlace(spell, key, 1, row) end
            end
            if d.pickColumns == nil then d.pickColumns = 1 end
        end
        d.pick, d.picks = nil, nil
    end
end
Bars.MergePicks = mergePicks

function Bars.RemoveDisplay(key)
    if BUILTIN_DISPLAYS[key] then return false end
    settings().displays[key] = nil
    settings().pos[key] = nil
    for _, o in pairs(settings().spells) do if o.places then o.places[key] = nil end end
    if frames[key] then frames[key]:Hide() end
    Bars.Layout()
    return true
end

function Bars.ResetDisplay(key)
    local d = settings().displays[key]
    if not d then return end
    local name, order = d.name, d.order
    settings().displays[key] = nil
    if BUILTIN_DISPLAYS[key] then
        Bars.Display(key)
    else
        settings().displays[key] = { name = name, order = order }
        Bars.Display(key)
    end
    settings().displays[key].name = name
    settings().pos[key] = nil
    if frames[key] then frames[key].positioned = false end
    Bars.Layout()
end

---------------------------------------------------------------------------
-- Entries: which bars a display shows, grouped by column
---------------------------------------------------------------------------
local ROLE_FIELD = { TANK = "tank", HEALER = "healer", DAMAGER = "damage" }

local function passesFilter(cfg, m)
    if cfg.filter and cfg.filter ~= "" then
        local ok = false
        for part in cfg.filter:gmatch("[^,;]+") do
            if Names.Same(Names.Key(part), m.key) then ok = true end
        end
        if not ok then return false end
    end
    local field = m.role and ROLE_FIELD[m.role]
    if field and cfg[field] == false then return false end
    return true
end

local function remaining(m, id, now)
    local cd = m.cds[id]
    if cd and cd.expires > now then return cd.expires - now, cd end
    return 0
end

local function subgroupOf(unit)
    if not unit or not GetRaidRosterInfo then return nil end
    local index = unit == "player" and UnitInRaid and ns.Call(UnitInRaid, "player") or tonumber(tostring(unit):match("^raid(%d+)$"))
    if not index then return nil end
    local _, _, sub = ns.Call(GetRaidRosterInfo, index)
    return sub
end

-- Player filters of a display (own bars): only me, only my raid group, names
local function memberAllowed(style, mkey, m, me)
    -- own cooldowns off for every display (Tracker settings); they are still sent to the group
    if ns.Database.Settings().cd.hideOwn and Names.Same(mkey, me) then return false end
    if style.onlyMe and not Names.Same(mkey, me) then return false end
    if style.players and style.players ~= "" then
        local ok = false
        for part in style.players:gmatch("[^,;]+") do
            part = part:gsub("^%s+", ""):gsub("%s+$", "")
            if Names.Same(Names.Key(part), mkey) or Names.Same(Names.First(part) or "", Names.First(mkey) or "") then ok = true end
        end
        if not ok then return false end
    end
    if style.mySubgroup and IsInRaid() and not m.fake then
        local mine = subgroupOf("player")
        local theirs = subgroupOf(m.unit)
        if mine and theirs and mine ~= theirs then return false end
    end
    return true
end
Bars.MemberAllowed = memberAllowed

-- hidden running cooldowns ("only ready"): when the next one is ready (the ticker relays then)
local nextReady
local function collectEntries(key, style)
    local columns = {}
    local me, now = Names.Me(), GetTime()
    local spells = {}
    for _, spell in ipairs(Spells.list) do
        local col, row, hidden = Spells.Place(spell, key)
        if col and not hidden then
            local cfg = Spells.Config(spell)
            cfg.col, cfg.row = col, row
            spells[#spells + 1] = { spell = spell, cfg = cfg }
        end
    end
    table.sort(spells, function(a, b)
        if a.cfg.col ~= b.cfg.col then return a.cfg.col < b.cfg.col end
        if a.cfg.row ~= b.cfg.row then return a.cfg.row < b.cfg.row end
        return a.spell.order < b.spell.order
    end)
    for _, s in ipairs(spells) do
        local list = {}
        for mkey, m in pairs(Cooldowns.members) do
            local skip = (style.excludeSelf and Names.Same(mkey, me)) or not memberAllowed(style, mkey, m, me)
            if not skip and m.known[s.spell.id] and (s.spell.class == "ALL" or not m.class or m.class == s.spell.class)
                and passesFilter(s.cfg, m) then
                local left = remaining(m, s.spell.id, now)
                if style.hideRunning and left > 0 then
                    nextReady = math.min(nextReady or math.huge, now + left)
                elseif not (style.hideReady and left <= 0) then
                    list[#list + 1] = { member = m, spell = s.spell, left = left, cfg = s.cfg }
                end
            end
        end
        table.sort(list, function(a, b)
            if style.sort == "ready" and (a.left > 0) ~= (b.left > 0) then return a.left <= 0 end
            if style.sort == "remaining" and a.left ~= b.left then return a.left < b.left end
            if style.sort == "class" and (a.member.class or "") ~= (b.member.class or "") then
                return (a.member.class or "") < (b.member.class or "")
            end
            return a.member.key < b.member.key
        end)
        local col = columns[s.cfg.col] or {}
        columns[s.cfg.col] = col
        for _, e in ipairs(list) do col[#col + 1] = e end
    end
    -- "Columns" setting: spread all entries evenly over n columns
    -- (own bars default 1; built-in displays default 0 = columns from the arrangement)
    local n = math.floor(style.pickColumns or 0)
    if n >= 1 then
        local all, spread = {}, {}
        local keys = {}
        for c in pairs(columns) do keys[#keys + 1] = c end
        table.sort(keys)
        for _, c in ipairs(keys) do for _, e in ipairs(columns[c]) do all[#all + 1] = e end end
        if #all == 0 then return columns end
        local per = math.ceil(#all / n)
        for i, e in ipairs(all) do
            local c = math.floor((i - 1) / per) + 1
            spread[c] = spread[c] or {}
            table.insert(spread[c], e)
        end
        return spread
    end
    return columns
end

-- "Max entries": keeps the first n entries (column by column, in display order)
local function entriesFor(key, style)
    local columns = collectEntries(key, style)
    local limit = math.floor(tonumber(style.maxEntries) or 0)
    if limit < 1 then return columns end
    local keys, out, n = {}, {}, 0
    for c in pairs(columns) do keys[#keys + 1] = c end
    table.sort(keys)
    for _, c in ipairs(keys) do
        for _, e in ipairs(columns[c]) do
            if n < limit then
                n = n + 1
                out[c] = out[c] or {}
                table.insert(out[c], e)
            end
        end
    end
    return out
end
Bars.EntriesFor = entriesFor

-- nothing in the display is on cooldown (for "hide while nothing is on cooldown")
local function anyRunning(columns)
    for _, list in pairs(columns) do
        for _, e in ipairs(list) do if e.left > 0 then return true end end
    end
    return false
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function savePosition(f)
    if ns.Movers then
        settings().pos[f.key] = ns.Movers.Snap(f)
        return
    end
    local point, _, rel, x, y = f:GetPoint()
    settings().pos[f.key] = { point, rel, x, y }
end

-- Default spot of a display (nothing saved). Own displays follow their kind:
-- attached icons below the group icons, interrupt bars right of the interrupts,
-- everything else in a row right of the interrupt/group column, below the raid cooldowns.
local function defaultKind(d)
    if d.temp or (d.mode == "icons" and d.attach) then return "party" end
    if d.template == "kicks" or d.template == "partykicks" then return "kick" end
    return "raid"
end
function Bars.DefaultPosition(key)
    local fixed = DEFAULT_POS[key]
    if fixed then return { fixed[1], fixed[2], fixed[3], fixed[4] } end
    local all = settings().displays
    local d = all[key]
    if not d then return { "TOPLEFT", "TOPLEFT", 20, -125 } end
    local kind = defaultKind(d)
    -- slot = how many own displays of this kind come before it
    local slot = 0
    for _, other in ipairs(Bars.Keys()) do
        if other == key then break end
        local o = all[other]
        if o and not BUILTIN_DISPLAYS[other] and not o.temp and defaultKind(o) == kind then slot = slot + 1 end
    end
    if d.temp then return { "TOPLEFT", "LEFT", 20, -10 } end
    if kind == "party" then return { "TOPLEFT", "LEFT", 20, -100 - 90 * slot } end
    if kind == "kick" then return { "BOTTOMLEFT", "LEFT", 220 + 190 * slot, 20 } end
    return { "TOPLEFT", "TOPLEFT", 220 + 180 * (slot % 4), -260 - 240 * math.floor(slot / 4) }
end

-- v1.0.97: positions that only matched the old default spot (40, -180 - (n-1) * 220
-- below the top-left corner) move to the new defaults once
local function migrateOldDefaults()
    local cd = settings()
    if cd.posDefaultsV2 then return end
    cd.posDefaultsV2 = true
    local height = UIParent.GetHeight and UIParent:GetHeight() or 0
    for index, key in ipairs(Bars.Keys()) do
        local pos = cd.pos[key]
        local oldY = -180 - (index - 1) * 220
        if type(pos) == "table" then
            local x, y = tonumber(pos[3]) or 0, tonumber(pos[4]) or 0
            local old = (pos[1] == "TOPLEFT" and pos[2] == "TOPLEFT" and math.abs(x - 40) < 1 and math.abs(y - oldY) < 1)
                or (pos[1] == "TOPLEFT" and pos[2] == "BOTTOMLEFT" and height > 0
                    and math.abs(x - 40) < 1 and math.abs(y - (height + oldY)) < 1)
            if old then cd.pos[key] = nil end
        end
    end
end
Bars.MigrateOldDefaults = migrateOldDefaults

local function placeAnchor(f)
    if f.positioned then return end
    f:ClearAllPoints()
    local pos = settings().pos[f.key] or Bars.DefaultPosition(f.key)
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    f.positioned = true
end

local function createDisplay(key)
    local f = CreateFrame("Frame", "LiebeGruesseCD_" .. key, UIParent)
    f.key = key
    f:SetSize(150, 18)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(20)
    f.title = UI.Panel(f, "bg", "border")
    f.title:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
    f.title:SetHeight(18)
    f.title.text = UI.Text(f.title, 11, "gold")
    f.title.text:SetPoint("LEFT", 6, 0)
    f.title:EnableMouse(true)
    f.title:RegisterForDrag("LeftButton")
    f.title:SetScript("OnDragStart", function() f:StartMoving() end)
    f.title:SetScript("OnDragStop", function() f:StopMovingOrSizing(); savePosition(f) end)
    -- mover: covers title and bars while "move elements" is on, so the whole
    -- display can be dragged (also at the screen edge); right-click = menu
    f.mover = ns.Movers.NewOverlay(f)
    f.mover.targetId = "cd:" .. key   -- an anchor target in unlock mode
    f.mover:SetFrameLevel(f:GetFrameLevel() + 40)
    f.mover:SetScript("OnDragStart", function(self) ns.Movers.Select(self); f:StartMoving() end)
    f.mover:SetScript("OnDragStop", function() f:StopMovingOrSizing(); savePosition(f) end)
    f.mover.nudge = function(dx, dy)
        local left, top = f:GetLeft(), f:GetTop()
        if not left or not top then return end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + dx, top + dy)
        settings().pos[f.key] = ns.Movers.Snap(f, true)
    end
    f.mover.menu = function(self)
        local d = Bars.Display(key)
        local function set(field) return function(v) d[field] = v; Bars.Layout() end end
        local sizes = { { label = L.CD_SCALE, min = 0.5, max = 2, step = 0.05, pct = true, get = function() return d.scale or 1 end, set = set("scale") } }
        if d.mode == "icons" then
            sizes[#sizes + 1] = { label = L.CD_ICON_WIDTH, min = 12, max = 80, step = 1, get = function() return d.iconWidth end, set = set("iconWidth") }
            sizes[#sizes + 1] = { label = L.CD_ICON_HEIGHT, min = 12, max = 80, step = 1, get = function() return d.iconHeight end, set = set("iconHeight") }
        else
            sizes[#sizes + 1] = { label = L.CD_BAR_WIDTH, min = 40, max = 400, step = 1, get = function() return d.width end, set = set("width") }
            sizes[#sizes + 1] = { label = L.CD_BAR_HEIGHT, min = 8, max = 48, step = 1, get = function() return d.height end, set = set("height") }
            sizes[#sizes + 1] = { label = L.FONT_SIZE, min = 6, max = 24, step = 1, get = function() return d.fontSize end, set = set("fontSize") }
        end
        ns.Movers.Menu(d.name, { sizes = sizes, vis = "cd:" .. key,
            settings = function() if ns.CooldownsPage then ns.CooldownsPage.Open(key) else ns.Window.Show("cooldowns") end end,
            extra = { { text = L.MOVE_CLICK_THROUGH, checked = d.clickThrough == true, tip = L.MOVE_CLICK_THROUGH_TIP,
                        func = function() d.clickThrough = not d.clickThrough or nil; Bars.Layout()
                            ns.Print((d.clickThrough and L.MOVE_CT_ON or L.MOVE_CT_OFF):format(d.name or key)) end },
                      { text = L.CD_HIDE_DISPLAY, func = function() d.enabled = false; Bars.Layout(); ns.Window.Refresh("cooldowns") end } },
        }, function() Bars.ResetPosition(key) end, self)
    end
    f.mover:HookScript("OnEnter", function(self)
        local d = Bars.Display(key)
        local lines = { L.CD_MOVER_TIP }
        if d.attach and d.mode == "icons" then table.insert(lines, 1, L.CD_ATTACH_BOX_TIP) end
        UI.Tooltip(self, d.name, lines)
    end)
    f.mover:HookScript("OnLeave", function() GameTooltip:Hide() end)
    f.mover:Hide()
    -- Alt + drag moves the display without "move elements" (not the icons at the unit frames)
    if ns.Movers.AltTarget then
        ns.Movers.AltTarget(f, {
            label = function() local d = Bars.Display(key); return d and d.name end,
            when = function() local d = Bars.Display(key); return d ~= nil and not (d.mode == "icons" and d.attach) end,
            save = function() settings().pos[f.key] = ns.Movers.Snap(f, true) end,
            menu = function(grab) f.mover.menu(grab) end,
        })
    end
    f.items = {}
    frames[key] = f
    return f
end

-- Click actions: ask the player to use the cooldown (whisper) or call it in
-- group chat. Templates use {spell}, {name} and {target}.
local lastCall = {}
local ACTIONS = { LeftButton = "clickLeft", RightButton = "clickRight" }

local function fill(template, e)
    local target = ns.Names.Unit("target")
    local values = {
        spell = Spells.Name(e.spell),
        name = Names.Display(e.member.name):match("^(%S+)") or "",
        target = target and (Names.Display(target):match("^(%S+)") or target) or "",
    }
    return (tostring(template):gsub("{(%a+)}", function(k) return values[k] or ("{" .. k .. "}") end))
end

function Bars.RunAction(e, action)
    local s = settings()
    if not e or action == "none" or not action then return end
    local now = GetTime()
    local key = e.member.key .. ":" .. e.spell.id .. ":" .. action
    if lastCall[key] and now - lastCall[key] < 3 then return end
    lastCall[key] = now
    local cd = e.member.cds[e.spell.id]
    if s.onlyReady and cd and cd.expires > now then
        ns.Print(L.CD_NOT_READY:format(Names.Display(e.member.name), Spells.Name(e.spell)))
        return
    end
    -- a notification on their screen (Requests.lua); preview players show it here
    if action == "request" then
        if ns.CooldownRequests then ns.CooldownRequests.Send(e, fill) end
        return
    end
    if e.member.fake then
        UI.Toast(L.CD_PREVIEW_SHORT, L.CD_ACTION_TEST:format(fill(action == "whisper" and (s.whisperText or L.CD_WHISPER_DEFAULT) or (s.callText or L.CD_CALL_DEFAULT), e)))
        ns.Print(L.CD_ACTION_TEST:format(fill(action == "whisper" and (s.whisperText or L.CD_WHISPER_DEFAULT) or (s.callText or L.CD_CALL_DEFAULT), e)))
        return
    end
    if action == "whisper" then
        if Names.Same(e.member.key, Names.Me()) then ns.Print(L.CD_SELF_CLICK); return end
        local target = e.member.name
        if e.member.unit and UnitExists(e.member.unit) then target = Names.Unit(e.member.unit) or target end
        ns.SendChat(fill(s.whisperText or L.CD_WHISPER_DEFAULT, e), "WHISPER", target)
        -- their addon answers with the real cooldown; shown only when it is not ready
        if ns.Cooldowns and ns.Cooldowns.AskReady then ns.Cooldowns.AskReady(e.member, e.spell) end
    elseif action == "call" then
        local channel = ns.GroupChannel()
        if channel then ns.SendChat(fill(s.callText or L.CD_CALL_DEFAULT, e), channel) else ns.Print(L.NOT_IN_GROUP) end
    end
end

local function onClick(self, button)
    local s = settings()
    local action = s[ACTIONS[button] or "clickLeft"]
    if button == "LeftButton" and IsShiftKeyDown() then action = s.clickShift end
    Bars.RunAction(self.entry, action)
    if action and action ~= "none" then
        self.flash = GetTime()
        Bars.UpdateTicker()
    end
end

local function onEnter(self)
    local e = self.entry
    if not e then return end
    ns.TipOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetSpellByID, GameTooltip, e.spell.id)
    GameTooltip:AddLine(ns.ColorName(e.member.name, e.member.class))
    if self.stale then GameTooltip:AddLine(L.CD_STALE_LINE, 1, 0.72, 0.3, true) end
    local s = settings()
    local names = { whisper = L.CD_ACTION_WHISPER, call = L.CD_ACTION_CALL, request = L.CD_ACTION_REQUEST }
    for _, pair in ipairs({ { "clickLeft", L.CD_KEY_LEFT }, { "clickShift", L.CD_KEY_SHIFT }, { "clickRight", L.CD_KEY_RIGHT } }) do
        local action = s[pair[1]]
        if names[action] then GameTooltip:AddDoubleLine(pair[2], names[action], 0.6, 0.6, 0.6, 1, 0.56, 0.2) end
    end
    GameTooltip:Show()
end

local function createBar(parent)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:EnableMouse(true)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    ns.Theme.Crop(b.icon)
    b.sep = b:CreateTexture(nil, "OVERLAY")
    b.sep:SetColorTexture(0, 0, 0, 1)
    ns.UI.Hair(b.sep, "v")
    b.bar = CreateFrame("StatusBar", nil, b)
    b.bar:EnableMouse(false)
    b.bar:SetMinMaxValues(0, 1)
    b.bar.bg = b.bar:CreateTexture(nil, "BACKGROUND")
    b.bar.bg:SetAllPoints()
    b.left = b.bar:CreateFontString(nil, "OVERLAY")
    b.right = b.bar:CreateFontString(nil, "OVERLAY")
    b.left:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", onEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function createIcon(parent)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = 1 })
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    ns.Theme.Crop(b.icon)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:EnableMouse(false)
    b.cooldown:SetAllPoints(b.icon)
    if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(true) end
    b:EnableMouse(true)
    b.overlay = CreateFrame("Frame", nil, b)
    b.overlay:EnableMouse(false)
    b.overlay:SetAllPoints()
    b.overlay:SetFrameLevel(b.cooldown:GetFrameLevel() + 2)
    b.right = b.overlay:CreateFontString(nil, "OVERLAY")
    b.right:SetPoint("CENTER")
    b.left = b.overlay:CreateFontString(nil, "OVERLAY")
    b.left:SetPoint("TOP", b, "BOTTOM", 0, -1)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", onEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function labelText(style, e)
    local first = Names.Display(e.member.name):match("^(%S+)") or "?"
    local spell = (e.cfg and e.cfg.label and e.cfg.label ~= "") and e.cfg.label or Spells.Name(e.spell)
    local fmt = style.textFormat
    if fmt == "spell" then return spell
    elseif fmt == "name_spell" then return first .. " - " .. spell
    elseif fmt == "spell_name" then return spell .. " - " .. first
    elseif fmt == "fullname" then return Names.Display(e.member.name)
    elseif fmt == "none" then return ""
    end
    return first
end

local function stateOf(m)
    if m.fake or not m.unit or not UnitExists(m.unit) then return nil end
    if ns.Call(UnitIsConnected, m.unit) == false then return "offline" end
    if ns.Call(UnitIsDeadOrGhost, m.unit) == true then return "dead" end
end

local function readyLabel(style, st)
    if st == "dead" then return L.CD_DEAD end
    if st == "offline" then return L.OFFLINE end
    if style.readyText and style.readyText ~= "" then return style.readyText end
    return L.CD_READY
end

-- Applies size/font/texture to one bar
-- Font, outline, texture and icon zoom: what was changed for this display wins,
-- else Appearance › On screen (and the addon's font), else the display's default.
local keyCache = setmetatable({}, { __mode = "k" })
local function keyOf(style)
    local k = keyCache[style]
    if k == nil then
        k = false
        for key, d in pairs(settings().displays) do if d == style then k = key; break end end
        keyCache[style] = k
    end
    return k or ""
end
-- the value only when it differs from the display's default (changed in the settings)
local function ownValue(style, field)
    local v = style[field]
    if v == nil or v == Bars.DefaultOf(keyOf(style), field) then return nil end
    return v
end
Bars.OwnValue = ownValue
local function barFont(style) return Theme.ModuleFont(ownValue(style, "font")) end
local function barOutline(style) return Theme.TextOutline(ownValue(style, "outline"), style.outline) end
local function barFlags(style)
    local o = barOutline(style)
    return (o == "OUTLINE" or o == "THICKOUTLINE") and o or ""
end
local function barShadow(fs, style)
    if barOutline(style) == "SHADOW" then fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1) end
end
local function barTexture(style) return Theme.BarTexture(ownValue(style, "texture"), style.texture) end
local function iconCut(style)
    local own = ownValue(style, "iconZoom")
    local global = Theme.IconCropSet and Theme.IconCropSet()
    if own == nil and global then return global end
    return math.max(0, math.min(0.9, style.iconZoom or 0.3)) * 0.25 + 0.04
end
Bars.BarFont, Bars.BarFlags, Bars.BarTexture = barFont, barFlags, barTexture

-- one screen pixel of a frame (its own scale included)
local function onePixel(f)
    local eff = (f.GetEffectiveScale and f:GetEffectiveScale()) or 1
    local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize()) or 768
    if not (ph and ph > 0 and eff > 0) then return 1 end
    return 768 / ph / eff
end

-- w, h: the bar's size on whole screen pixels (from the layout; else as set)
local function styleBar(b, style, w, h)
    h, w = h or style.height, w or style.width
    local icon = style.showIcon and h or 0
    b:SetSize(w + icon, h)
    b.icon:SetShown(style.showIcon)
    b.icon:ClearAllPoints()
    b.bar:ClearAllPoints()
    -- with a border, icon and bar sit inside it (one screen pixel): drawn over it,
    -- they covered it, so the icon looked framed differently from the bar
    local px = style.border and onePixel(b) or 0
    local ih = h - 2 * px
    b.icon:SetSize(ih, ih)
    local z = iconCut(style)
    b.icon:SetTexCoord(z, 1 - z, z, 1 - z)
    b.sep:ClearAllPoints()
    b.sep:SetShown(style.showIcon and style.border)
    -- (the separator between icon and bar: one pixel, the bar starts after it)
    local gap = (style.showIcon and px > 0) and px or 0
    if style.iconSide == "RIGHT" then
        b.icon:SetPoint("RIGHT", -px, 0)
        b.bar:SetPoint("TOPLEFT", px, -px); b.bar:SetPoint("BOTTOMRIGHT", -(px + (style.showIcon and ih or 0) + gap), px)
        b.sep:SetPoint("TOPRIGHT", b.icon, "TOPLEFT"); b.sep:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMLEFT")
    else
        b.icon:SetPoint("LEFT", px, 0)
        b.bar:SetPoint("TOPLEFT", px + (style.showIcon and ih or 0) + gap, -px); b.bar:SetPoint("BOTTOMRIGHT", -px, px)
        b.sep:SetPoint("TOPLEFT", b.icon, "TOPRIGHT"); b.sep:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT")
    end
    b.bar:SetStatusBarTexture(barTexture(style))
    if b.bar.SetReverseFill then b.bar:SetReverseFill(style.reverse == true) end
    b.bar.bg:SetTexture(barTexture(style))
    local bg = style.bgColor
    b.bar.bg:SetVertexColor(bg[1], bg[2], bg[3], bg[4])
    local font, size, flags = barFont(style), style.fontSize, barFlags(style)
    Theme.SetFont(b.left, font, size, flags, true)
    Theme.SetFont(b.right, font, size, flags, true)
    for _, fs in ipairs({ b.left, b.right }) do
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(0, 0)
        barShadow(fs, style)
    end
    b.left:ClearAllPoints(); b.right:ClearAllPoints()
    b.left:SetPoint("LEFT", style.labelOffset or 4, 0)
    b.right:SetPoint("RIGHT", -2, 0)
    b.left:SetPoint("RIGHT", b.right, "LEFT", -2, 0)
    b.left:SetJustifyH("LEFT")
    if style.border then
        b:SetBackdrop({ edgeFile = Theme.WHITE, edgeSize = px })
        b:SetBackdropBorderColor(0, 0, 0, 1)
    else
        b:SetBackdrop(nil)
    end
end

-- icon width/height (non-square icons are cropped, not squashed) and border: none / black / class colour
-- icon sizes, gaps and steps on whole screen pixels (set by the layouts): a
-- size or gap of 23.4 px made the gaps between icons 1 px here and 2 px there
local curSnap
local function pixelSnap(parent, scale)
    local eff = ((parent and parent.GetEffectiveScale and parent:GetEffectiveScale()) or 1) * (scale or 1)
    local ph = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize()) or 768
    local k = eff * ((ph and ph > 0) and ph / 768 or 1)
    if not k or k <= 0 then return function(v) return v end end
    return function(v) return math.max(v > 0 and 1 / k or 0, math.floor((v or 0) * k + 0.5) / k) end
end
local function styleIcon(b, style)
    local w, h = style.iconWidth or style.iconSize, style.iconHeight or style.iconSize
    if curSnap then w, h = curSnap(w), curSnap(h) end
    b:SetSize(w, h)
    local inset = style.iconBorder == "none" and 0 or 1
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", inset, -inset)
    b.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    local l, r, t, bt = 0.08, 0.92, 0.08, 0.92
    if w > h then
        local span = 0.84 * h / w
        t, bt = 0.5 - span / 2, 0.5 + span / 2
    elseif h > w then
        local span = 0.84 * w / h
        l, r = 0.5 - span / 2, 0.5 + span / 2
    end
    b.icon:SetTexCoord(l, r, t, bt)
    if style.iconBorder == "none" then b:SetBackdropBorderColor(0, 0, 0, 0)
    elseif style.iconBorder == "black" then b:SetBackdropBorderColor(0, 0, 0, 1) end
    local size = math.min(w, h)
    local font, flags = barFont(style), barFlags(style)
    local ts, nsz = tonumber(style.iconTimeSize) or 0, tonumber(style.iconNameSize) or 0
    Theme.SetFont(b.right, font, ts > 0 and ts or math.max(8, math.floor(size * 0.42)), flags, true)
    Theme.SetFont(b.left, font, nsz > 0 and nsz or math.max(7, style.fontSize - 2), flags, true)
    if ns.QoLKit then
        ns.QoLKit.PlaceText(b.right, b.icon, style.iconTimePos or "CENTER", style.iconTimeX, style.iconTimeY, 1)
        ns.QoLKit.PlaceText(b.left, b, style.iconNamePos or "BELOW", style.iconNameX, style.iconNameY, 1)
    end
    b.left:SetShown(style.showNames)
end

local function classColor(style, e)
    local own = e.cfg and e.cfg.color
    if own then return own[1], own[2], own[3], own[4] or 1 end
    if style.colorMode == "custom" then
        local c = style.barColor
        return c[1], c[2], c[3], c[4] or 1
    end
    if style.colorMode == "wa" then
        local c = WA_CLASS[e.member.class or ""]
        if c then return c[1], c[2], c[3], 1 end
        return 0.753, 0.753, 0.753, 1
    end
    local r, g, b = ns.ClassColor(e.member.class)
    return r, g, b, 1
end

---------------------------------------------------------------------------
-- Stale data: while the game blocks addon messages (boss encounters and
-- other lockdowns, ns.AddonMessagesBlocked) nobody can send their
-- cooldowns. Running timers keep counting down from what we knew; other
-- players' entries fade until fresh information arrives (a cast the game
-- shows during the block counts as fresh). Checked at most twice a second,
-- only while displays are on screen.
---------------------------------------------------------------------------
local blockCheckAt, blocked, blockedSince = -1, false, nil
local function commsBlocked()
    local now = GetTime()
    if now - blockCheckAt >= 0.5 then
        blockCheckAt = now
        local on = (Bars.simBlockedUntil and now < Bars.simBlockedUntil)
            or (ns.AddonMessagesBlocked and ns.AddonMessagesBlocked()) or false
        if on and not blocked then blockedSince = now end
        blocked = on and true or false
    end
    return blocked, blockedSince
end
function Bars.ResetBlockCheck() blockCheckAt = -1 end

-- "ready" of someone else while the game blocks addon messages (boss fights):
-- they may have used it meanwhile – their message only comes after the fight.
-- A running cooldown is known to the second and stays as it is.
local function isStale(style, m, cd, left)
    if left and left > 0 then return false end
    -- the fade test shows the effect on test players, whatever the setting
    if m.fake then return Bars.simBlockedUntil ~= nil and commsBlocked() end
    if style.fadeStale == false then return false end
    local on, since = commsBlocked()
    if not on then return false end
    if Names.Same(m.key, Names.Me()) then return false end
    if cd and cd.at and since and cd.at >= since then return false end
    return true
end
Bars.IsStale = isStale

-- the display's glow while a cooldown is ready (alive, fresh data); "none" by default
local function readyGlow(b, style, left, st, stale)
    local spec = type(style.readyGlow) == "table" and style.readyGlow or nil
    local want = spec and spec.style ~= "none" and left <= 0 and st == nil and not stale
    if not want and not b.lgGlowHost then return end
    ns.Glows.Show(ns.Glows.Host(b), want and spec or nil)
end
Bars.ReadyGlow = readyGlow

local function update(b, style)
    local e = b.entry
    local now = GetTime()
    local cd = e.member.cds[e.spell.id]
    local left = (cd and cd.expires > now) and (cd.expires - now) or 0
    local st = stateOf(e.member)
    local stale = isStale(style, e.member, cd, left)
    b.stale = stale
    local r, g, bl, a = classColor(style, e)
    if style.mode == "icons" then
        if style.iconBorder == "class" or style.iconBorder == nil then b:SetBackdropBorderColor(r, g, bl, 1) end
        if left > 0 then
            if b.cdStart ~= cd.expires then
                b.cdStart = cd.expires
                b.cooldown:SetCooldown(cd.expires - (cd.dur or left), cd.dur or left)
            end
            b.right:SetText(ns.Duration(left))
        else
            if b.cdStart then b.cooldown:SetCooldown(0, 0); b.cdStart = nil end
            b.right:SetText("")
        end
        -- ready = bright; on cooldown dark (optional) with the seconds on top
        -- (and grey, so ready and cooldown never look alike)
        local dim = style.iconDimCd and left > 0
        local shade = dim and 0.4 or 1
        b.icon:SetVertexColor(shade, shade, shade, 1)
        b.icon:SetDesaturated(st ~= nil or dim)
        local alpha = st and 0.5 or 1
        if stale then alpha = math.min(alpha, style.staleAlpha or 0.45) end
        if style.smoothFade ~= false then ns.FadeAlpha(b, alpha) else ns.SetAlphaNow(b, alpha) end
        readyGlow(b, style, left, st, stale)
        return left
    end
    local dur = cd and cd.dur or 1
    local value
    if left > 0 then
        local frac = math.min(1, math.max(0, left / math.max(dur, 1)))
        value = style.fill == "drain" and frac or (1 - frac)
        if style.cdColorMode == "custom" then
            local c = style.cdColor
            b.bar:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
        elseif style.cdColorMode == "grey" then
            b.bar:SetStatusBarColor(0.35, 0.35, 0.35, 1)
        elseif style.cdColorMode == "same" then
            b.bar:SetStatusBarColor(r, g, bl, a)
        else
            b.bar:SetStatusBarColor(r * 0.5, g * 0.5, bl * 0.5, a)
        end
        b.right:SetText(style.showTime and ns.Duration(left) or "")
        local tc = style.textColor
        b.right:SetTextColor(tc[1], tc[2], tc[3], tc[4] or 1)
    else
        value = 1
        b.bar:SetStatusBarColor(r, g, bl, a)
        local showReady = style.showTime and (not style.hideReadyTime or st ~= nil or (style.readyText or "") ~= "")
        b.right:SetText(showReady and readyLabel(style, st) or "")
        local rc = st and Theme.colors.bad or style.readyColor
        b.right:SetTextColor(rc[1], rc[2], rc[3], rc[4] or 1)
    end
    b.bar:SetValue(value)
    if style.textColorMode == "class" then
        local cr, cg, cb = ns.ClassColor(e.member.class)
        b.left:SetTextColor(cr, cg, cb, 1)
    else
        local tc = style.textColor
        b.left:SetTextColor(tc[1], tc[2], tc[3], tc[4] or 1)
    end
    local alpha = 1
    if st then alpha = style.deadAlpha or 0.35
    elseif left <= 0 and style.fadeReady and ns.EncounterInProgress() then alpha = style.fadeAlpha or 0.5 end
    if stale then alpha = math.min(alpha, style.staleAlpha or 0.45) end
    if b.flash and GetTime() - b.flash < 0.6 then
        ns.SetAlphaNow(b, 0.4 + 0.6 * ((GetTime() - b.flash) / 0.6))
    elseif style.smoothFade ~= false then
        ns.FadeAlpha(b, alpha)
    else
        ns.SetAlphaNow(b, alpha)
    end
    readyGlow(b, style, left, st, stale)
    return left
end

-- solo / party / raid is a condition of each display (Bars.ConditionsMet)
local function visible()
    local s = settings()
    if not s.enabled or ns.Database.Settings().modules.cooldowns == false then return false end
    return true
end

---------------------------------------------------------------------------
-- Unit frames of the group (any frame with a unit)
---------------------------------------------------------------------------
local frameCache, frameCacheTime = {}, 0
-- works with any unit frame addon: every visible frame
-- whose "unit" attribute is a group unit counts; group/party/raid frames win over the player frame.
-- An optional name hint (settings) lets one addon's frames win when several show the same player.
local function frameScore(f, hint)
    local name = f.GetName and f:GetName() or ""
    if name:find("NamePlate") or name:find("Target") or name:find("Focus") or name:find("Pet") then return nil end
    local alpha = f.GetEffectiveAlpha and f:GetEffectiveAlpha()
    if ns.Num(alpha) and alpha < 0.05 then return nil end
    local score = 1
    local lower = name:lower()
    if lower:find("party") or lower:find("group") or lower:find("raid") or lower:find("compact") then score = 3 end
    if hint and hint ~= "" and lower:find(hint, 1, true) then score = score + 10 end
    return score
end
-- the unit of a visible frame (no new function per frame: the scan walks every frame)
local function frameUnitOf(f)
    if f.IsForbidden and f:IsForbidden() then return nil end
    if not f:IsVisible() then return nil end
    local u = f.GetAttribute and f:GetAttribute("unit") or f.unit
    return type(u) == "string" and not ns.IsSecret(u) and u or nil
end
local function scanUnitFrames()
    frameCache = {}
    frameCacheTime = GetTime()
    if not EnumerateFrames then return end
    local hint = (settings().frameHint or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local f = EnumerateFrames()
    local count = 0
    while f and count < 20000 do
        count = count + 1
        local ok, unit = pcall(frameUnitOf, f)
        if ok and unit and (unit == "player" or unit:find("^party%d") or unit:find("^raid%d")) then
            local score = frameScore(f, hint)
            if score then
                local guid = ns.Call(UnitGUID, unit)
                if guid then
                    local best = frameCache[guid]
                    -- other addons' frames can have secret sizes (no arithmetic on them)
                    local w, h = f:GetWidth(), f:GetHeight()
                    local area = (ns.Num(w) and ns.Num(h)) and w * h or 0
                    if not best or score > best.score or (score == best.score and area > best.area) then
                        frameCache[guid] = { frame = f, score = score, area = area }
                    end
                end
            end
        end
        f = EnumerateFrames(f)
    end
end
-- cached; the expensive scan over all frames runs only after a roster change,
-- a loading screen, or when a cached frame no longer shows that player.
-- Frames are matched by GUID (unit tokens shift when the roster changes).
local function stillValid(e, guid)
    local f = e.frame
    if not f:IsVisible() then return false end
    local u = (f.GetAttribute and f:GetAttribute("unit")) or f.unit
    return type(u) == "string" and ns.Call(UnitGUID, u) == guid
end
local frameRetries, frameRetryPending = 0, false
local FRAME_RESCAN, FRAME_RETRIES = 10, 3
function Bars.UnitFrame(unit, guid)
    guid = guid or (unit and ns.Call(UnitGUID, unit))
    if not guid then return nil end
    if frameCacheTime == 0 then scanUnitFrames() end
    local e = frameCache[guid]
    if e and stillValid(e, guid) then return e.frame end
    -- missing or moved: rescan, but at most every 10 s
    if GetTime() - frameCacheTime > FRAME_RESCAN then
        scanUnitFrames()
        e = frameCache[guid]
        if e and stillValid(e, guid) then return e.frame end
    end
    -- unit frames are often built a moment after a roster change or loading
    -- screen: look again once the rescan is allowed (a few times, then stop)
    if not frameRetryPending and frameRetries < FRAME_RETRIES then
        frameRetries = frameRetries + 1
        frameRetryPending = true
        ns.After(math.max(0.5, frameCacheTime + FRAME_RESCAN + 0.1 - GetTime()), function()
            frameRetryPending = false
            Bars.RequestLayout(0)
        end)
    end
    return nil
end
function Bars.RescanFrames() frameCacheTime = 0; frameRetries = 0 end
-- which frame was found for each group member (for the settings check)
function Bars.FoundFrames()
    scanUnitFrames()
    local out = {}
    local units = { "player" }
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do units[#units + 1] = (raid and "raid" or "party") .. i end
    for _, unit in ipairs(units) do
        local guid = ns.Call(UnitGUID, unit)
        if guid and not out[guid] then
            local e = frameCache[guid]
            out[guid] = true
            out[#out + 1] = { name = ns.Call(UnitName, unit), frame = e and (e.frame:GetName() or "?") or nil }
        end
    end
    return out
end

local ATTACH_POINTS = {
    -- side = { holder point, frame point, x sign, y sign }
    LEFT = { "RIGHT", "LEFT", -1, 0 }, RIGHT = { "LEFT", "RIGHT", 1, 0 },
    TOP = { "BOTTOM", "TOP", 0, 1 }, BOTTOM = { "TOP", "BOTTOM", 0, -1 },
}

-- grid spot of the slot-th icon (0-based): column, row; and the block size in icons
local function gridSpot(slot, per, vertical)
    if vertical then return math.floor(slot / per), slot % per end
    return slot % per, math.floor(slot / per)
end
local function gridSize(count, per, vertical)
    local along, across = math.min(per, count), math.ceil(count / per)
    if vertical then return across, along end
    return along, across
end
Bars.GridSpot, Bars.GridSize = gridSpot, gridSize

-- Icons of one member next to that member's unit frame
-- stack: [frame][side] = space already taken by earlier displays at that frame
-- (screen units), so two attached displays sit side by side instead of on top
local function layoutHolder(f, holder, uf, style, list, stack)
    local side = ATTACH_POINTS[style.attachSide] and style.attachSide or "LEFT"
    local iw, ih, gap = style.iconWidth or style.iconSize, style.iconHeight or style.iconSize, style.spacing
    local perRow = math.max(1, style.iconsPerRow)
    local horizontal = side == "LEFT" or side == "RIGHT"
    local scale = style.scale or 1
    curSnap = pixelSnap(holder:GetParent(), scale)
    iw, ih, gap = curSnap(iw), curSnap(ih), curSnap(gap or 0)
    stack = stack or {}
    stack[uf] = stack[uf] or {}
    local taken = stack[uf][side] or 0
    local align = style.attachAlign or "TOP"
    holder:ClearAllPoints()
    holder:SetFrameStrata(uf:GetFrameStrata() or "MEDIUM")
    holder:SetFrameLevel((uf:GetFrameLevel() or 1) + 5)
    ns.UI.Motion.GlideScale(holder, style.scale or 1)
    local hp, fp = ATTACH_POINTS[side][1], ATTACH_POINTS[side][2]
    if horizontal then
        local v = align == "BOTTOM" and "BOTTOM" or (align == "CENTER" and "" or "TOP")
        hp, fp = v .. hp, v .. fp
    else
        local h = align == "BOTTOM" and "RIGHT" or (align == "CENTER" and "" or "LEFT")
        hp, fp = hp .. h, fp .. h
    end
    -- attachX = gap to the frame, attachY = shift along the frame
    local gapX, shift = (style.attachX or 0) + taken / scale, style.attachY or 0
    if horizontal then holder:SetPoint(hp, uf, fp, gapX * ATTACH_POINTS[side][3], shift)
    else holder:SetPoint(hp, uf, fp, shift, gapX * ATTACH_POINTS[side][4]) end
    local vertical = style.orient == "V"
    local cols, rows = gridSize(#list, perRow, vertical)
    local w, h = math.max(1, cols * (iw + gap) - gap), math.max(1, rows * (ih + gap) - gap)
    holder:SetSize(w, h)
    stack[uf][side] = taken + ((style.attachX or 0) + (horizontal and w or h) + gap) * scale
    holder.items = holder.items or {}
    for i, e in ipairs(list) do
        local item = holder.items[i]
        if not item then item = createIcon(holder); item.mode = "icons"; holder.items[i] = item end
        styleIcon(item, style)
        item.left:SetShown(false)
        local c, r = gridSpot(i - 1, perRow, vertical)
        item:ClearAllPoints()
        -- the first icon sits next to the frame, the rest grow away from it
        if side == "LEFT" then item:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -c * (iw + gap), -r * (ih + gap))
        elseif side == "RIGHT" then item:SetPoint("TOPLEFT", holder, "TOPLEFT", c * (iw + gap), -r * (ih + gap))
        elseif side == "TOP" then item:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", c * (iw + gap), r * (ih + gap))
        else item:SetPoint("TOPLEFT", holder, "TOPLEFT", c * (iw + gap), -r * (ih + gap)) end
        item.entry = e
        item.icon:SetTexture(Spells.Icon(e.spell))
        item.left:SetText("")
        update(item, style)
        item:Show()
        f.attachedItems[#f.attachedItems + 1] = item
    end
    for i = #list + 1, #holder.items do holder.items[i]:Hide(); holder.items[i].entry = nil end
    holder:Show()
end

-- Splits entries: members with a unit frame get their icons there, the rest stay in the display
-- Previews (preview button, "move elements", setup) show only a few sample
-- entries per display – enough to judge the look, not every test player's spells.
local PREVIEW_MAX = 4
Bars.PREVIEW_MAX = PREVIEW_MAX
-- keeps at most `limit` entries, different players first, in their original order
local function sampleList(list, limit)
    if #list <= limit then return list end
    local pick, used, n = {}, {}, 0
    for i, e in ipairs(list) do
        if n < limit and not used[e.member.key] then used[e.member.key] = true; pick[i] = true; n = n + 1 end
    end
    for i = 1, #list do
        if n >= limit then break end
        if not pick[i] then pick[i] = true; n = n + 1 end
    end
    local out = {}
    for i, e in ipairs(list) do if pick[i] then out[#out + 1] = e end end
    return out
end
local function sampleColumns(columns, limit)
    local count = 0
    for _, list in pairs(columns) do if #list > 0 then count = count + 1 end end
    if count == 0 then return columns end
    local per = math.max(1, math.ceil(limit / count))
    local out = {}
    for c, list in pairs(columns) do out[c] = sampleList(list, per) end
    return out
end
Bars.SampleColumns = sampleColumns

-- mock party frames of the party frame test (fake members only)
local testFrames = {}

local function attachEntries(f, style, columns, stack)
    f.holders = f.holders or {}
    f.attachedItems = {}
    local perMember, rest, used = {}, {}, {}
    local keys = {}
    for c in pairs(columns) do keys[#keys + 1] = c end
    table.sort(keys)
    for _, c in ipairs(keys) do
        for _, e in ipairs(columns[c]) do
            local uf = (e.member.fake and testFrames[e.member.key])
                or (e.member.unit and Bars.UnitFrame(e.member.unit, e.member.guid))
            if uf then
                local k = e.member.key
                perMember[k] = perMember[k] or { frame = uf, list = {} }
                table.insert(perMember[k].list, e)
            else
                rest[c] = rest[c] or {}
                table.insert(rest[c], e)
            end
        end
    end
    local preview = Cooldowns.IsPreview()
    for k, data in pairs(perMember) do
        local holder = f.holders[k]
        if not holder then
            holder = CreateFrame("Frame", nil, UIParent)
            f.holders[k] = holder
        end
        local list = data.list
        if preview and #list > PREVIEW_MAX then
            list = {}
            for i = 1, PREVIEW_MAX do list[i] = data.list[i] end
        end
        layoutHolder(f, holder, data.frame, style, list, stack)
        used[k] = true
    end
    if preview then rest = sampleColumns(rest, PREVIEW_MAX) end
    for k, holder in pairs(f.holders) do if not used[k] then holder:Hide() end end
    return rest
end

local function hideHolders(f)
    for _, holder in pairs(f.holders or {}) do holder:Hide() end
    f.attachedItems = {}
end

-- Display conditions (group type, instance type, combat). Preview ignores them.
function Bars.ConditionsMet(style)
    -- previews and unlock mode: every display can be seen and placed
    if Cooldowns.IsPreview() or not settings().locked then return true end
    local raid, party = IsInRaid(), IsInGroup()
    -- icons on the group frames: only in a 5-man party – never in a raid, never solo
    -- (the solo / party / raid switches are hidden for them on the settings
    -- page, so an old saved value must not hide them in a party)
    if style.attach and (raid or not party) then return false end
    if style.attach then
        -- a 5-man party: the group type is settled
    elseif raid then
        if not style.whenRaid then return false end
    elseif party then
        if not style.whenParty then return false end
    elseif not style.whenSolo then
        return false
    end
    if style.where and style.where ~= "any" then
        local inside, kind = IsInInstance()
        if style.where == "instance" and not inside then return false end
        if style.where == "dungeon" and kind ~= "party" then return false end
        if style.where == "raid" and kind ~= "raid" then return false end
        if style.where == "world" and inside then return false end
    end
    local fighting = InCombatLockdown() or UnitAffectingCombat("player")
    if style.combat == "combat" and not fighting then return false end
    if style.combat == "nocombat" and fighting then return false end
    return true
end

---------------------------------------------------------------------------
-- Icons one row per player: the name in class colour on the left, then that
-- player's icons (wrapping after "icons per row"). Labels never overlap icons.
---------------------------------------------------------------------------
local ROWS_PREVIEW = 3   -- previews / unlock mode: at most 3 players with 3 icons each
Bars.ROWS_PREVIEW = ROWS_PREVIEW

local function playerRows(style, columns)
    local keys, byKey, order = {}, {}, {}
    for c in pairs(columns) do keys[#keys + 1] = c end
    table.sort(keys)
    for _, c in ipairs(keys) do
        for _, e in ipairs(columns[c]) do
            local k = e.member.key
            local row = byKey[k]
            if not row then
                row = { member = e.member, list = {}, soonest = math.huge, ready = 0 }
                byKey[k] = row
                order[#order + 1] = row
            end
            row.list[#row.list + 1] = e
            if e.left > 0 then row.soonest = math.min(row.soonest, e.left) else row.ready = row.ready + 1 end
        end
    end
    table.sort(order, function(a, b)
        local ma, mb = a.member, b.member
        if style.sort == "class" and (ma.class or "") ~= (mb.class or "") then return (ma.class or "") < (mb.class or "") end
        if style.sort == "ready" and a.ready ~= b.ready then return a.ready > b.ready end
        if style.sort == "remaining" and a.soonest ~= b.soonest then return a.soonest < b.soonest end
        return ma.key < mb.key
    end)
    return order
end
Bars.PlayerRows = playerRows

local function nameLabel(f, used, style)
    local label = f.rowNames[used]
    if not label then
        label = f:CreateFontString(nil, "OVERLAY")
        label:SetWordWrap(false)
        f.rowNames[used] = label
    end
    local font, flags = barFont(style), barFlags(style)
    Theme.SetFont(label, font, math.max(8, style.fontSize or 10), flags, true)
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    return label
end

local function placeIcon(f, n, style, e)
    local item = f.items[n]
    if item and item.mode ~= "icons" then item:Hide(); item = nil end
    if not item then item = createIcon(f); item.mode = "icons"; f.items[n] = item end
    styleIcon(item, style)
    item.left:SetShown(false)
    item:ClearAllPoints()
    item.entry = e
    item.icon:SetTexture(Spells.Icon(e.spell))
    item.left:SetText("")
    return item
end

-- vertical: one column per player – the name on top (below when growing up),
-- that player's icons stacked under it (wrapping into the next column)
local function layoutColumns(f, style, columns, maxPlayers, maxIcons)
    local iw, ih, gap = style.iconWidth or style.iconSize, style.iconHeight or style.iconSize, style.spacing or 2
    curSnap = pixelSnap(f:GetParent(), style.scale)
    iw, ih, gap = curSnap(iw), curSnap(ih), curSnap(gap)
    local per = math.max(1, style.iconsPerRow or 4)
    local nameH = math.max(8, style.fontSize or 10) + 4
    f.rowNames = f.rowNames or {}
    local n, x, height, used = 0, 0, 0, 0
    local up = style.grow == "UP"
    for _, row in ipairs(playerRows(style, columns)) do
        if maxPlayers and used >= maxPlayers then break end
        used = used + 1
        local count = #row.list
        if maxIcons then count = math.min(count, maxIcons) end
        local cols, lines = gridSize(count, per, true)
        local blockW = math.max(iw, cols * (iw + gap) - gap)
        local colW = math.max(blockW, math.min(math.max(30, style.nameWidth or 64), blockW + 2 * (iw + gap)))
        local label = nameLabel(f, used, style)
        label:SetJustifyH("CENTER")
        label:SetWidth(colW)
        local r, g, b = ns.ClassColor(row.member.class)
        label:SetTextColor(r or 1, g or 1, b or 1, 1)
        label:SetText(Names.Display(row.member.name):match("^(%S+)") or "?")
        label:ClearAllPoints()
        if up then label:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 0)
        else label:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0) end
        label:Show()
        local ox = x + math.floor((colW - blockW) / 2)
        for i = 1, count do
            n = n + 1
            local item = placeIcon(f, n, style, row.list[i])
            local c, rr = gridSpot(i - 1, per, true)
            local cx, cy = ox + c * (iw + gap), nameH + rr * (ih + gap)
            if up then item:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", cx, cy)
            else item:SetPoint("TOPLEFT", f, "TOPLEFT", cx, -cy) end
            update(item, style)
            item:Show()
        end
        height = math.max(height, nameH + lines * (ih + gap) - gap)
        x = x + colW + gap + 4   -- a little air between players
    end
    for i = n + 1, #f.items do f.items[i]:Hide(); f.items[i].entry = nil end
    f.rowsUsed = used
    return n, math.max(iw, x - gap - 4), height
end

local function layoutRows(f, style, columns, maxPlayers, maxIcons)
    if style.orient == "V" then return layoutColumns(f, style, columns, maxPlayers, maxIcons) end
    local iw, ih, gap = style.iconWidth or style.iconSize, style.iconHeight or style.iconSize, style.spacing or 2
    curSnap = pixelSnap(f:GetParent(), style.scale)
    iw, ih, gap = curSnap(iw), curSnap(ih), curSnap(gap)
    local perRow = math.max(1, style.iconsPerRow or 4)
    local nameW = math.max(30, style.nameWidth or 64)
    local textX = nameW + 6
    f.rowNames = f.rowNames or {}
    local font, flags = barFont(style), barFlags(style)
    local n, y, width = 0, 0, 0
    local rows = playerRows(style, columns)
    local used = 0
    for _, row in ipairs(rows) do
        if maxPlayers and used >= maxPlayers then break end
        used = used + 1
        local label = f.rowNames[used]
        if not label then
            label = f:CreateFontString(nil, "OVERLAY")
            label:SetWordWrap(false)
            f.rowNames[used] = label
        end
        label:SetJustifyH("RIGHT")
        Theme.SetFont(label, font, math.max(8, style.fontSize or 10), flags, true)
        label:SetShadowColor(0, 0, 0, 1)
        label:SetShadowOffset(1, -1)
        label:SetWidth(nameW)
        local r, g, b = ns.ClassColor(row.member.class)
        label:SetTextColor(r or 1, g or 1, b or 1, 1)
        label:SetText(Names.Display(row.member.name):match("^(%S+)") or "?")
        local count = #row.list
        if maxIcons then count = math.min(count, maxIcons) end
        local lines = math.ceil(count / perRow)
        local rowH = lines * (ih + gap) - gap
        label:ClearAllPoints()
        -- the name sits centred on the first line of icons
        if style.grow == "UP" then label:SetPoint("LEFT", f, "BOTTOMLEFT", 0, y + rowH - ih / 2)
        else label:SetPoint("LEFT", f, "TOPLEFT", 0, -(y + ih / 2)) end
        label:Show()
        for i = 1, count do
            local e = row.list[i]
            n = n + 1
            local item = f.items[n]
            if item and item.mode ~= "icons" then item:Hide(); item = nil end
            if not item then item = createIcon(f); item.mode = "icons"; f.items[n] = item end
            styleIcon(item, style)
            item.left:SetShown(false)
            local slot = i - 1
            local cx = textX + (slot % perRow) * (iw + gap)
            local cy = y + math.floor(slot / perRow) * (ih + gap)
            item:ClearAllPoints()
            if style.grow == "UP" then item:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", cx, y + rowH - ih - (cy - y))
            else item:SetPoint("TOPLEFT", f, "TOPLEFT", cx, -cy) end
            width = math.max(width, cx + iw)
            item.entry = e
            item.icon:SetTexture(Spells.Icon(e.spell))
            item.left:SetText("")
            update(item, style)
            item:Show()
        end
        y = y + rowH + gap + 2   -- a little air between players
    end
    for i = n + 1, #f.items do f.items[i]:Hide(); f.items[i].entry = nil end
    f.rowsUsed = used
    return n, math.max(width, textX + iw), math.max(0, y - gap - 2)
end
Bars.LayoutRows = layoutRows

-- bars or icons in columns (the usual look): returns count, width, height
local function layoutPlain(f, style, columns)
    -- bars on whole screen pixels too: at a scale like 1.35 a bar of 20.25 px put
    -- every border on a different fraction – one line thick, the next thin or gone
    local snap = style.mode ~= "icons" and pixelSnap(f:GetParent(), style.scale) or function(v) return v end
    local barW, barH = snap(style.width), snap(style.height)
    local spacing, colSpacing = snap(style.spacing or 0), snap(style.colSpacing or 0)
    if style.mode == "icons" then spacing, colSpacing = style.spacing, style.colSpacing
    elseif style.border then
        -- bars touching share their border: one thin line between them, no gap
        -- (a spacing set adds its gap on top of that)
        local px = snap(1e-6)
        spacing, colSpacing = spacing - px, colSpacing - px
    end
    local itemW = style.mode == "icons" and (style.iconWidth or style.iconSize) or (barW + (style.showIcon and barH or 0))
    local itemH = style.mode == "icons" and ((style.iconHeight or style.iconSize) + (style.showNames and style.fontSize + 2 or 0)) or barH
    local perRow = style.mode == "icons" and math.max(1, style.iconsPerRow) or 1
    local vertical = style.mode == "icons" and style.orient == "V"
    local colWidth = style.mode == "icons" and (perRow * (itemW + spacing) - spacing) or itemW
    local maxCol = 0
    for c in pairs(columns) do maxCol = math.max(maxCol, c) end
    local x, n, maxHeight = 0, 0, 0
    for c = 1, maxCol do
        local list = columns[c]
        if list and #list > 0 or not style.collapse then
            -- vertical: as wide as the columns of icons it needs
            if vertical then
                local cols = gridSize(math.max(1, #(list or {})), perRow, true)
                colWidth = cols * (itemW + spacing) - spacing
            end
            for i, e in ipairs(list or {}) do
                n = n + 1
                local item = f.items[n]
                if item and item.mode ~= style.mode then item:Hide(); item = nil end
                if not item then
                    item = style.mode == "icons" and createIcon(f) or createBar(f)
                    item.mode = style.mode
                    if f.preview then item:EnableMouse(false) end
                    f.items[n] = item
                end
                if style.mode == "icons" then styleIcon(item, style) else styleBar(item, style, barW, barH) end
                local gc, gr = gridSpot(i - 1, perRow, vertical)
                local cx = x + gc * (itemW + spacing)
                local cy = gr * (itemH + spacing)
                item:ClearAllPoints()
                if style.grow == "UP" then item:SetPoint("BOTTOMLEFT", f, "TOPLEFT", cx, cy)
                else item:SetPoint("TOPLEFT", f, "TOPLEFT", cx, -cy) end
                maxHeight = math.max(maxHeight, cy + itemH)
                item.entry = e
                item.icon:SetTexture(Spells.Icon(e.spell))
                item.left:SetText(style.mode == "icons" and (Names.Display(e.member.name):match("^(%S+)") or "") or labelText(style, e))
                update(item, style)
                item:Show()
            end
            x = x + colWidth + colSpacing
        end
    end
    for i = n + 1, #f.items do f.items[i]:Hide(); f.items[i].entry = nil end
    f.rowsUsed = 0
    return n, math.max(colWidth, x - colSpacing), maxHeight
end

---------------------------------------------------------------------------
-- Live preview in the Cooldowns page: the display drawn with its real look
-- (the same code as on screen) and made-up players whose cooldowns run in a
-- loop. Nothing is sent, the bars cannot be clicked.
---------------------------------------------------------------------------
local PREVIEW_CAST = {}   -- [spell id] = sample member
local function previewMember(class, n)
    local fake = ns.Cooldowns and ns.Cooldowns.FAKE or {}
    local pick
    for _, f in ipairs(fake) do if f[2] == class then pick = f; break end end
    pick = pick or fake[(n % math.max(1, #fake)) + 1] or { "Salty", "WARRIOR" }
    return { key = "~preview~" .. pick[1], name = pick[1], class = class ~= "ALL" and class or pick[2], known = {}, cds = {}, fake = true }
end
local function previewColumns(key, style, now)
    local columns, i = {}, 0
    for _, spell in ipairs(Spells.list) do
        local col, row, hidden = Spells.Place(spell, key)
        if col and not hidden then
            i = i + 1
            local m = PREVIEW_CAST[spell.id]
            if not m then m = previewMember(spell.class, i); PREVIEW_CAST[spell.id] = m end
            -- a loop of 24 s: ready for 6 s, then the last 18 s of its cooldown run
            -- down in real time (the end stays put: timers and swipes run smoothly)
            local dur = math.max(20, Spells.Cooldown(spell) or 60)
            local t = (now + i * 5.3) % 24
            if t < 6 then m.cds[spell.id] = nil
            else m.cds[spell.id] = { expires = now - t + 24, dur = dur } end
            local cfg = Spells.Config(spell)
            local list = columns[col] or {}
            columns[col] = list
            list[#list + 1] = { member = m, spell = spell, left = 0, cfg = cfg, row = row }
        end
    end
    for c, list in pairs(columns) do
        table.sort(list, function(a, b) if a.row ~= b.row then return (a.row or 0) < (b.row or 0) end; return a.spell.order < b.spell.order end)
        for _, e in ipairs(list) do
            local cd = e.member.cds[e.spell.id]
            e.left = cd and math.max(0, cd.expires - now) or 0
        end
        columns[c] = list
    end
    return sampleColumns(columns, 8)
end

-- draws display key into stage; returns its width and height (for UI.LivePreview)
function Bars.PaintPreview(stage, key, now)
    local style = Bars.Display(key)
    stage.cdPreview = stage.cdPreview or {}
    local f = stage.cdPreview[key]
    if not f then
        f = CreateFrame("Frame", nil, stage)
        f.items, f.rowNames, f.preview = {}, {}, true
        f:SetPoint("TOPLEFT")
        stage.cdPreview[key] = f
    end
    for k, other in pairs(stage.cdPreview) do other:SetShown(k == key) end
    if not style then return 10, 10 end
    -- always drawn downwards in the preview (growing up would leave the box)
    local look = setmetatable({ grow = "DOWN" }, { __index = style })
    local columns = previewColumns(key, look, now or GetTime())
    local n, w, h
    if look.mode == "icons" and look.byPlayer then
        n, w, h = layoutRows(f, look, columns, ROWS_PREVIEW, ROWS_PREVIEW)
        for _, item in ipairs(f.items) do item:EnableMouse(false) end
    else
        n, w, h = layoutPlain(f, look, columns)
    end
    for i = (f.rowsUsed or 0) + 1, #f.rowNames do f.rowNames[i]:Hide() end
    if n == 0 then return 10, 10 end
    f:SetSize(math.max(1, w), math.max(1, h))
    return w, h
end

-- size, title, visibility and mover of a display after its entries are placed
local function finishDisplay(f, style, s, active, n, width, height)
    for i = (f.rowsUsed or 0) + 1, #(f.rowNames or {}) do f.rowNames[i]:Hide() end
    f:SetSize(math.max(1, width), math.max(1, height))
    f.style = style
    f.title:SetWidth(math.max(120, width))
    -- the name sits inside the placeholder while moving (so the frame's real
    -- edge is what snaps); above the bars only if wanted, and click-through
    f.title:SetShown(s.locked and style.nameAbove and active and n > 0 or false)
    f.title:EnableMouse(false)
    local show = active and (n > 0 or not s.locked)
    if style.smoothFade ~= false and s.locked then ns.FadeShown(f, show) else ns.FadeShown(f, show, 1, 0) end
    local moving = not s.locked and active and not f.noMover
    f.mover:SetShown(moving)
    -- the placeholder is exactly the boxes on screen; only an empty display
    -- gets room for its label (as wide as one bar would be)
    if moving and n == 0 then
        local w = style.mode == "icons" and 150 or (tonumber(style.width) or 150)
        f:SetSize(math.max(60, w), math.max(24, f:GetHeight() or 0))
    end
    if moving then
        f.mover:ClearAllPoints()
        f.mover:SetPoint("TOPLEFT", f, "TOPLEFT", -1, 1)
        f.mover:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 1, -1)
        f.mover.fillAlpha = 0.55
        -- short label (the tooltip explains what the box of attached icons is for)
        ns.Movers.StyleOverlay(f.mover, style.name, nil, "timer")
    end
end

function Bars.Layout()
    migrateOldDefaults()
    nextReady = nil   -- the displays below note it again
    local show = visible()
    Bars.ResetBlockCheck()   -- a layout always sees the current message block state
    local s = settings()
    local seen = {}
    local stack = {}   -- space taken next to each unit frame by attached displays
    local preview = Cooldowns.IsPreview()
    for index, key in ipairs(Bars.Keys()) do
        seen[key] = true
        local style = Bars.Display(key)
        local f = frames[key] or createDisplay(key)
        placeAnchor(f, index)
        ns.UI.Motion.GlideScale(f, style.scale or 1)
        f.mode = style.mode
        f.title.text:SetText(style.name)
        local active = show and style.enabled and Bars.ConditionsMet(style)
        local columns = active and entriesFor(key, style) or {}
        -- "hide while nothing is on cooldown" (never while moving or in the preview)
        if active and style.hideIdle and s.locked and not preview and not anyRunning(columns) then columns = {} end
        local attached = active and style.mode == "icons" and style.attach
        local rows = style.mode == "icons" and style.byPlayer
        if preview and not attached and not rows then columns = sampleColumns(columns, PREVIEW_MAX) end
        f.noMover = nil
        if attached then
            columns = attachEntries(f, style, columns, stack)
            -- icons that sit at unit frames follow them: no box to move then (only
            -- players without a visible frame would land in it)
            f.noMover = #(f.attachedItems or {}) > 0 or next(columns) == nil
            -- while moving, the box only stands for players without a visible frame:
            -- a compact sample (two rows) instead of everyone's icons in a long strip
            if not s.locked and not rows then
                local sample, limit = {}, math.max(1, style.iconsPerRow or 4) * 2
                local keys = {}
                for c in pairs(columns) do keys[#keys + 1] = c end
                table.sort(keys)
                for _, c in ipairs(keys) do
                    for _, e in ipairs(columns[c]) do
                        if #sample < limit then sample[#sample + 1] = e end
                    end
                end
                columns = #sample > 0 and { sample } or {}
            end
        else
            hideHolders(f)
        end
        if rows then
            -- one row per player; previews and the unlock mode show only a few
            local few = preview or not s.locked
            local n, w, h = layoutRows(f, style, columns, few and ROWS_PREVIEW or nil, few and ROWS_PREVIEW or nil)
            finishDisplay(f, style, s, active, n, w, h)
        else
            local n, w, h = layoutPlain(f, style, columns)
            finishDisplay(f, style, s, active, n, w, h)
        end
    end
    for key, f in pairs(frames) do if not seen[key] then f:Hide() end end
    -- click-through displays (and back): walks only the ones switched on or just off
    if not InCombatLockdown() then
        for key, f in pairs(frames) do
            local d = seen[key] and Bars.Display(key)
            local on = d and d.clickThrough == true or false
            if on or f.lgCtWas then ns.Movers.SetClickThrough(f, on); f.lgCtWas = on or nil end
        end
    end
    -- the timer only runs while something on screen is on cooldown (see Bars.UpdateTicker)
    Bars.UpdateTicker()
end

-- Timer: hidden (no OnUpdate at all) while every entry on screen is ready.
-- Icons only change their number once a second (the swipe is drawn by the
-- game's Cooldown frame) until the last 10 seconds, which count down in
-- tenths; bars refresh 10x a second while one is running.
local ticker = CreateFrame("Frame")
ticker:Hide()
Bars.ticker = ticker
local function running(item)
    local e = item.entry
    if not e then return false end
    if item.flash and GetTime() - item.flash < 0.6 then return true, 0.1 end
    local cd = e.member.cds[e.spell.id]
    local left = cd and cd.expires - GetTime() or 0
    if left <= 0 then return false end
    if left < 10 then return true, 0.1 end
    return true
end
function Bars.UpdateTicker()
    local rate
    for _, f in pairs(frames) do
        if f.style then
            for _, item in ipairs(f.attachedItems or {}) do
                local on, fast = running(item)
                if on and item:IsShown() then rate = math.min(rate or 1, fast or 1) end
            end
            if f:IsShown() then
                local each = f.style.mode == "icons" and 1 or 0.1
                for _, item in ipairs(f.items) do
                    local on, fast = running(item)
                    if on and item:IsShown() then rate = math.min(rate or 1, fast or each) end
                end
            end
        end
    end
    -- a hidden running cooldown ("only ready") comes back when it is ready
    if nextReady then rate = math.min(rate or 1, 1) end
    ticker.rate = rate
    ticker:SetShown(rate ~= nil)
end
local acc = 0
ns.OnUpdate(ticker, "Bars.lua:1611", function(self, elapsed)
    acc = acc + elapsed
    if acc < (self.rate or 1) then return end
    acc = 0
    local relayout = false
    for _, f in pairs(frames) do
        for _, item in ipairs(f.attachedItems or {}) do
            if item:IsShown() and item.entry and f.style then
                local left = update(item, f.style)
                if left <= 0 and item.entry.left > 0 and f.style.hideIdle then relayout = true end
            end
        end
        if f:IsShown() and f.style then
            for _, item in ipairs(f.items) do
                if item:IsShown() and item.entry then
                    local left = update(item, f.style)
                    -- an expiring bar changes the order or disappears
                    if left <= 0 and item.entry.left > 0 and (f.style.hideReady or f.style.hideIdle or f.style.sort ~= "name") then relayout = true end
                end
            end
        end
    end
    if nextReady and GetTime() >= nextReady then nextReady = nil; relayout = true end
    if relayout then Bars.RequestLayout(0.2) end
    Bars.UpdateTicker()   -- stops once the last cooldown on screen is over
end)

-- every display back to its saved spot (unlock mode "Discard")
function Bars.Replace()
    for _, f in pairs(frames) do f.positioned = false end
    Bars.Layout()
end

function Bars.ResetPosition(key)
    settings().pos[key] = nil
    if frames[key] then frames[key].positioned = false end
    Bars.Layout()
end

-- Throttled, not debounced: casts, roster and combat events can come in
-- faster than any debounce delay in a raid, which used to hold the layout back
-- until things calmed down (bars appeared late or all at once). A request
-- runs at most `delay` seconds later; an earlier pending run covers it.
local layoutTimer, layoutAt = nil, nil
function Bars.RequestLayout(delay)
    local at = GetTime() + (delay or 0.15)
    if layoutTimer and layoutAt <= at then return end
    if layoutTimer then layoutTimer:Cancel() end
    layoutAt = at
    layoutTimer = C_Timer.NewTimer(math.max(0, at - GetTime()), function()
        layoutTimer, layoutAt = nil, nil
        ns.Safe(Bars.Layout)
    end)
end

ns.On("LG_COOLDOWNS", function() Bars.RequestLayout(0.25) end)
ns.On("LG_THEME", function() Bars.RequestLayout(0.15) end)
ns.On("LG_READY", function() ns.After(4, Bars.Layout) end)
-- conditions depend on combat and group changes
ns.On("PLAYER_REGEN_DISABLED", function() Bars.RequestLayout(0.05) end)
ns.On("PLAYER_REGEN_ENABLED", function() Bars.RequestLayout(0.3) end)
-- message blocks and "fade ready in boss fights" change with encounters: no polling
ns.On("ENCOUNTER_START", function() Bars.RequestLayout(0.1) end)
ns.On("ENCOUNTER_END", function() Bars.RequestLayout(0.5) end)
-- the roster itself is rebuilt by the tracker, which then fires LG_COOLDOWNS
ns.On("GROUP_ROSTER_UPDATE", function() Bars.RescanFrames(); Bars.RequestLayout(1) end)
-- unit frames are rebuilt after loading screens and roster changes
ns.On("PLAYER_ENTERING_WORLD", function() Bars.RescanFrames(); Bars.RequestLayout(1) end)
ns.On("ZONE_CHANGED_NEW_AREA", function() Bars.RequestLayout(1) end)

---------------------------------------------------------------------------
-- Tests (/lg test cdkicks, /lg test cdfade): nothing is sent
---------------------------------------------------------------------------
local TEST_KEY = "lgtest"
local partyTestUntil, fadeTestUntil
local TEST_CLASSES = { "WARRIOR", "ROGUE", "MAGE", "SHAMAN", "PRIEST" }

local function mockFrame()
    local f = UI.Panel(UIParent, "bg", "border")
    f:SetSize(130, 42)
    f:SetFrameStrata("MEDIUM")
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 1, -1)
    f.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    f.name = UI.Text(f, 11, "text", "CENTER", "OUTLINE")
    f.name:SetPoint("CENTER")
    return f
end

function Bars.PartyTestActive() return partyTestUntil ~= nil and GetTime() < partyTestUntil end
function Bars.FadeTestActive() return fadeTestUntil ~= nil and GetTime() < fadeTestUntil end

function Bars.StopPartyTest()
    partyTestUntil = nil
    for _, f in pairs(testFrames) do f:Hide() end
    wipe(testFrames)
    if settings().displays[TEST_KEY] then
        settings().displays[TEST_KEY] = nil
        settings().pos[TEST_KEY] = nil
        if frames[TEST_KEY] then hideHolders(frames[TEST_KEY]); frames[TEST_KEY]:Hide() end
    end
    if Cooldowns.IsPreview() and not Bars.FadeTestActive() then Cooldowns.SetPreview(false) end
    Bars.Layout()
end

-- Interrupts at the party frames, on five mock party frames with test players
function Bars.TestPartyInterrupts(seconds)
    seconds = seconds or 30
    Bars.tempCleaned = true
    Bars.StopPartyTest()
    Cooldowns.SetPreview(true, seconds)
    partyTestUntil = GetTime() + seconds
    local names, done = {}, {}
    Bars.testFramesList = Bars.testFramesList or {}
    local i = 0
    for _, class in ipairs(TEST_CLASSES) do
        for _, fake in ipairs(Cooldowns.FAKE or {}) do
            if fake[2] == class and not done[class] then
                done[class] = true
                i = i + 1
                local key = Names.Key(fake[1])
                local m = Cooldowns.members[key]
                local f = Bars.testFramesList[i] or mockFrame()
                Bars.testFramesList[i] = f
                f:ClearAllPoints()
                f:SetPoint("CENTER", UIParent, "CENTER", -60, 110 - (i - 1) * 46)
                local c = WA_CLASS[class] or { 0.5, 0.5, 0.5 }
                f.fill:SetColorTexture(c[1], c[2], c[3], 0.55)
                f.name:SetText(Names.Display(fake[1]):match("^(%S+)") or fake[1])
                f:Show()
                testFrames[key] = f
                names[#names + 1] = fake[1]
                -- a fixed mix: some kicks just used, the rest ready
                if m then
                    for id in pairs(m.known) do
                        local spell = Spells.byId[id]
                        m.cds[id] = nil
                        if spell and spell.cat == "interrupt" and (i % 2 == 0) then
                            local cd = Spells.Cooldown(spell)
                            m.cds[id] = { expires = GetTime() + cd * 0.7, dur = cd }
                        end
                    end
                end
            end
        end
    end
    Bars.AddDisplay("partykicks", TEST_KEY)
    local d = settings().displays[TEST_KEY]
    d.temp, d.players, d.order = true, table.concat(names, ","), 0
    d.name = L.CD_TPL_partykicks
    Bars.Layout()
    ns.Print(L.CD_TEST_KICKS_STARTED)
    ns.After(seconds, function()
        if partyTestUntil and GetTime() >= partyTestUntil - 0.5 then Bars.StopPartyTest() end
    end)
end

function Bars.StopFadeTest()
    fadeTestUntil, Bars.simBlockedUntil = nil, nil
    Bars.ResetBlockCheck()
    if Cooldowns.IsPreview() and not Bars.PartyTestActive() then Cooldowns.SetPreview(false) end
    Bars.Layout()
end

-- /lg test cdinfo: what the tracker knows about each group member and why each
-- display shows what it shows (nothing is sent)
function Bars.Report()
    local s = settings()
    local p = function(fmt, ...) ns.Print("[CD] " .. fmt:format(...)) end
    local restricted, why = ns.AddonMessagesBlocked()
    p("group %s, raid %s, locked %s, preview %s, module %s, blocked %s%s",
        tostring(IsInGroup()), tostring(IsInRaid()), tostring(s.locked), tostring(Cooldowns.IsPreview()),
        tostring(visible()), tostring(restricted and true or false), why and (" (" .. why .. ")") or "")
    local now = GetTime()
    for key, m in pairs(Cooldowns.members) do
        if not m.fake then
            local known, running = 0, 0
            for _ in pairs(m.known or {}) do known = known + 1 end
            for _, cd in pairs(m.cds or {}) do if cd.expires > now then running = running + 1 end end
            local uf = m.unit and Bars.UnitFrame(m.unit, m.guid)
            p("%s: unit %s, class %s, known %d, on cd %d, addon %s, seen casts %s, frame %s", key, tostring(m.unit),
                tostring(m.class), known, running, tostring(m.speaks or false), tostring(m.observed or false),
                uf and (uf:GetName() or "?") or "-")
        end
    end
    local c = Cooldowns.castDiag or {}
    p("casts since login: own %d (tracked %d, last id %s), others %d, hidden by the game %d · reset checks %d (hidden %d)",
        c.own or 0, c.tracked or 0, tostring(c.last), c.other or 0, c.secret or 0, c.scans or 0, c.hiddenCd or 0)
    p("game events: own casts (player event) %d, own casts (all units event) %d, cooldown changes %d",
        c.unitEvents or 0, c.globalOwn or 0, c.cdEvents or 0)
    -- addon messages: what we sent and what arrived (dungeon problems show here)
    local inside, kind = ns.Call(IsInInstance)
    local lock = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and ns.Call(C_ChatInfo.InChatMessagingLockdown)
    local active = {}
    for _, r in ipairs(ns.Restrictions()) do if r.on then active[#active + 1] = r.name end end
    p("place: instance %s (%s), encounter %s, chat lockdown %s, restrictions on: %s, channel %s",
        tostring(inside or false), tostring(kind), tostring(ns.EncounterInProgress()), tostring(lock),
        #active > 0 and table.concat(active, ", ") or "none", tostring(ns.GroupChannel()))
    local st = ns.Comm.stats
    p("messages: cast messages sent %d (held for a boss fight %d, too late %d, last result %s), received %d · queue %d, sent %d, refused by the game %d, dropped %d, hidden incoming %d, last send result %s on %s",
        c.sent or 0, c.held or 0, c.sendLate or 0, tostring(c.lastResult), c.got or 0, ns.Comm.QueueSize(), st.sent or 0, st.locked or 0, st.dropped or 0,
        st.secretIn or 0, tostring(st.lastResult), tostring(st.lastChannel))
    for prefix, h in pairs(ns.Comm.heardFrom or {}) do
        p("heard %s: %d messages, last %ds ago on %s", prefix, h.n, math.floor(GetTime() - (h.at or 0)), tostring(h.channel))
    end
    local me = Cooldowns.members[Names.Me() or ""]
    if me then
        local ids = {}
        for id in pairs(me.known or {}) do
            local spell = Spells.byId[id]
            local cd = me.cds[id]
            local left = cd and cd.expires > now and math.floor(cd.expires - now) or 0
            ids[#ids + 1] = ("%s %s%s"):format(spell and Spells.Name(spell) or id, spell and table.concat(Spells.Displays(spell), "+") or "off",
                left > 0 and (" " .. left .. "s") or "")
        end
        table.sort(ids)
        p("your spells (display, time left): %s", table.concat(ids, ", "))
        local st = me.unit and (ns.Call(UnitIsDeadOrGhost, me.unit) and "dead" or "") or "?"
        p("you: state '%s', stale %s", st, tostring(isStale(Bars.Display("party") or STYLE_DEFAULTS, me, nil)))
    end
    local parked = 0
    for _ in pairs(Cooldowns.parked or {}) do parked = parked + 1 end
    if parked > 0 then p("parked (not in the roster): %d", parked) end
    for _, key in ipairs(Bars.Keys()) do
        local d = Bars.Display(key)
        if d.enabled then
            local n, players = 0, {}
            for _, list in pairs(entriesFor(key, d)) do
                for _, e in ipairs(list) do n = n + 1; players[e.member.key] = true end
            end
            local who = 0
            for _ in pairs(players) do who = who + 1 end
            local f = frames[key]
            p("display %s: conditions %s, entries %d (%d players), shown %s, onlyMe %s, excludeSelf %s, players '%s', mySubgroup %s, hideIdle %s, hideReady %s, max %s, attach %s, solo/party/raid %s/%s/%s, where %s, combat %s",
                tostring(d.name), tostring(Bars.ConditionsMet(d)), n, who, tostring(f and f:IsShown() or false),
                tostring(d.onlyMe or false), tostring(d.excludeSelf or false), tostring(d.players or ""),
                tostring(d.mySubgroup or false), tostring(d.hideIdle or false), tostring(d.hideReady or false),
                tostring(d.maxEntries or 0), tostring(d.attach or false), tostring(d.whenSolo), tostring(d.whenParty),
                tostring(d.whenRaid), tostring(d.where), tostring(d.combat))
        end
    end
end

-- pretends the game blocks addon messages: the test players' entries fade
function Bars.TestFade(seconds)
    seconds = seconds or 20
    Cooldowns.SetPreview(true, seconds)
    fadeTestUntil = GetTime() + seconds
    Bars.simBlockedUntil = fadeTestUntil
    Bars.ResetBlockCheck()
    Bars.Layout()
    ns.Print(L.CD_TEST_FADE_STARTED)
    ns.After(seconds, function()
        if fadeTestUntil and GetTime() >= fadeTestUntil - 0.5 then Bars.StopFadeTest() end
    end)
end

-- Appearance › Glows: the ready glow of every display
ns.Glows.RegisterSite({
    id = "cooldowns", card = "cooldowns", cardTitle = L.PAGE_COOLDOWNS, order = 30, page = "cooldowns",
    list = function()
        local out = {}
        if not (ns.db and settings() and settings().displays) then return out end
        local keys = {}
        for key in pairs(settings().displays) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b)
            local da, db2 = settings().displays[a], settings().displays[b]
            return (da.order or 99) < (db2.order or 99)
        end)
        for _, key in ipairs(keys) do
            local get, set = ns.Glows.Store(function() return Bars.Display(key) end, "readyGlow")
            out[#out + 1] = { id = "cd:" .. key, label = L.CD_READY_GLOW, sub = Bars.Display(key).name or key,
                get = get, set = function(field, v) set(field, v); Bars.Layout() end }
        end
        return out
    end,
})

---------------------------------------------------------------------------
-- (debug build) Is this player's cooldown on screen in display `key` – and if
-- not, why? Only reads; the debug log asks a moment after each use.
-- Returns nil when the spell is not part of that display at all, else
-- shown (true/false) and a short reason.
---------------------------------------------------------------------------
local function drawn(f, m, id)
    local function match(item)
        local e = item.entry
        return e and e.member == m and e.spell and e.spell.id == id and item:IsVisible()
    end
    for _, item in ipairs(f.items or {}) do if match(item) then return item end end
    for _, holder in pairs(f.holders or {}) do
        for _, item in ipairs(holder.items or {}) do if match(item) then return item end end
    end
end
function Bars.Explain(key, m, id)
    local spell = Spells.byId[id]
    local style = Bars.Display(key)
    if not spell or not style or type(m) ~= "table" then return nil end
    local col, _, hiddenHere = Spells.Place(spell, key)
    if not col or hiddenHere then return nil end
    if not visible() then return false, "cooldown displays off" end
    if not style.enabled then return false, "display switched off" end
    if not Bars.ConditionsMet(style) then
        return false, ("hidden by its conditions (raid %s, party %s, where %s, combat %s)"):format(tostring(style.whenRaid),
            tostring(style.whenParty), tostring(style.where or "any"), tostring(style.combat or "any"))
    end
    local me = Names.Me()
    if style.excludeSelf and Names.Same(m.key, me) then return false, "own cooldowns excluded" end
    if not memberAllowed(style, m.key, m, me) then return false, "player filter (only me / players / my group / hide own)" end
    if not m.known[id] then return false, "spell not known for this player (talent / not learned yet)" end
    if not (spell.class == "ALL" or not m.class or m.class == spell.class) then return false, "other class" end
    local cfg = Spells.Config(spell)
    if not passesFilter(cfg, m) then return false, "spell filter (names / role)" end
    local left = remaining(m, id, GetTime())
    if style.hideRunning and left > 0 then return false, "display shows only ready ones" end
    local f = frames[key]
    if not f then return false, "display not built yet" end
    local item = drawn(f, m, id)
    if item then
        local where = item:GetParent() ~= f and "at the unit frame" or "in the display"
        return true, left > 0 and ("%s, %d s left"):format(where, math.floor(left + 0.5)) or (where .. ", ready")
    end
    if not f:IsVisible() then return false, "display frame hidden (nothing on cooldown / faded)" end
    if (tonumber(style.maxEntries) or 0) >= 1 then return false, "cut by max entries" end
    return false, "not drawn (layout pending?)"
end

-- (debug build) the displays and whether each one is on screen
function Bars.ShownDisplays()
    local out = {}
    for key, f in pairs(frames) do
        local n = 0
        for _, item in ipairs(f.items or {}) do if item.entry and item:IsVisible() then n = n + 1 end end
        for _, holder in pairs(f.holders or {}) do
            for _, item in ipairs(holder.items or {}) do if item.entry and item:IsVisible() then n = n + 1 end end
        end
        out[key] = { shown = f:IsVisible() or n > 0, n = n, name = f.style and f.style.name or key }
    end
    return out
end
