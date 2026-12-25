-- Ready check window: when a ready check starts, every group member shows as
-- a row – ready state, food, flask, weapon oil,
-- raid buffs, durability and consumables in the bags – with a summary row
-- on top (does everyone have it?).
-- Auras are read here (outside of combat, UNIT_AURA throttled while a check
-- runs and the window is open). Durability and weapon oil only
-- exist on each player's own client: addon users send them once per check
-- (kind "RK", group channel, only taken from group members).
-- Cost: nothing while no ready check runs (no ticker, no aura events).
local _, ns = ...
local RC = ns.NewModule("readycheck")
ns.ReadyCheck = RC
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names

local AUTO_TAG_DELAY = 4   -- seconds after the start before "Not installed" shows
local AURA_THROTTLE = 0.5  -- at most one aura read per unit every 0.5 s (throttle, never debounce)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
function RC.Settings()
    local s = ns.Database.Settings()
    s.readycheck = s.readycheck or {}
    local o = s.readycheck
    if o.show ~= "lead" and o.show ~= "always" and o.show ~= "never" then o.show = "lead" end
    if o.autoClose == nil then o.autoClose = true end
    o.closeDelay = tonumber(o.closeDelay) or 10
    o.scale = tonumber(o.scale) or 1
    -- header texts ("⋮" on the page): the window's look is a soft shadow, no outline
    if o.countOutline == nil then o.countOutline = "SHADOW" end
    if o.clockOutline == nil then o.clockOutline = "SHADOW" end
    return o
end

function RC.On() return ns.Database.Settings().modules.readycheck ~= false end

---------------------------------------------------------------------------
-- What is checked
---------------------------------------------------------------------------
-- raid buffs: spell IDs of every rank plus names (enUS/deDE) as a fallback
RC.BUFFS = {
    { key = "fort", label = "RK_BUFF_FORT", by = "PRIEST", icon = 21562,
      ids = { 1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564 }, words = { "fortitude", "seelenstärke" } },
    { key = "mark", label = "RK_BUFF_MARK", by = "DRUID", icon = 21849,
      ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850 },
      words = { "mark of the wild", "gift of the wild", "mal der wildnis", "gabe der wildnis" } },
    { key = "int", label = "RK_BUFF_INT", by = "MAGE", icon = 23028, mana = true,
      ids = { 1459, 1460, 1461, 10156, 10157, 23028 },
      words = { "arcane intellect", "arcane brilliance", "arkane intelligenz", "arkane brillanz" } },
    { key = "spirit", label = "RK_BUFF_SPIRIT", by = "PRIEST", icon = 27681, mana = true,
      ids = { 14752, 14818, 14819, 27841, 27681 },
      words = { "divine spirit", "prayer of spirit", "göttlicher willen", "gebet der willenskraft" } },
    { key = "shadow", label = "RK_BUFF_SHADOW", by = "PRIEST", icon = 27683,
      ids = { 976, 10957, 10958, 27683 }, words = { "shadow protection", "schattenschutz" } },
    { key = "kings", label = "RK_BUFF_KINGS", by = "PALADIN", icon = 25898,
      ids = { 20217, 25898 }, words = { "blessing of kings", "segen der könige" } },
    { key = "might", label = "RK_BUFF_MIGHT", by = "PALADIN", icon = 25916, phys = true,
      ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916 }, words = { "blessing of might", "segen der macht" } },
    { key = "wisdom", label = "RK_BUFF_WISDOM", by = "PALADIN", icon = 25918, mana = true,
      ids = { 19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918 }, words = { "blessing of wisdom", "segen der weisheit" } },
}
local BUFF_BY_ID = {}
for _, b in ipairs(RC.BUFFS) do for _, id in ipairs(b.ids) do BUFF_BY_ID[id] = b end end
local MANA = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true, PALADIN = true, SHAMAN = true, HUNTER = true }
local PHYS = { WARRIOR = true, ROGUE = true, HUNTER = true, PALADIN = true, DRUID = true, SHAMAN = true }


local function buffOf(a)
    if a.id and BUFF_BY_ID[a.id] then return BUFF_BY_ID[a.id] end
    local name = a.name and a.name:lower()
    if not name then return nil end
    for _, b in ipairs(RC.BUFFS) do
        for _, w in ipairs(b.words) do if name:find(w, 1, true) then return b end end
    end
end

-- does this class need the buff at all?
function RC.Relevant(buff, class)
    if not class then return true end
    if buff.mana and not MANA[class] then return false end
    if buff.phys and not PHYS[class] then return false end
    return true
end

---------------------------------------------------------------------------
-- State of the current (or last) ready check
---------------------------------------------------------------------------
-- RC.state = { active, test, snapshot, startedAt, endsAt, finishedAt, initiator,
--              rows = { [key] = row }, rk = { [key] = data }, classes = { [class] = true } }
-- row = { key, name, class, unit, status, online, scanned, food, flask, elixirs, buffs }
RC.state = nil
local win, page, ticker
local lists = {}

local function busy()
    return InCombatLockdown() or ns.Call(UnitAffectingCombat, "player") == true
end

-- own event frame: aura/roster events only during a check, combat end only when a read waits
local events = CreateFrame("Frame")
RC.events = events
local waiting = {}
-- reads that met a fight run after it (event based, no polling)
local function afterFight(key, fn)
    waiting[key] = fn
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function now() return GetTime() end
-- the time remaining times are measured against: frozen once the check ended
local function refTime()
    local st = RC.state
    if st and not st.active and st.finishedAt then return st.finishedAt end
    return now()
end

-- remaining seconds of an aura (nil: unknown, false: no end)
local function remaining(exp)
    if not ns.Num(exp) then return nil end
    if exp <= 0 then return false end
    return math.max(0, exp - refTime())
end

local function readStatus(unit)
    local s = unit and ns.Call(GetReadyCheckStatus, unit)
    if s == "ready" or s == "notready" or s == "waiting" then return s end
end

local function newState(active)
    return { active = active, startedAt = now(), rows = {}, rk = {}, classes = {} }
end

-- group members -> rows (keeps what was read already)
local function refreshRoster()
    local st = RC.state
    if not st or st.test then return end
    local seen = {}
    wipe(st.classes)
    for unit, key, name in ns.GroupUnits() do
        seen[key] = true
        local row = st.rows[key]
        if not row then
            row = { key = key, status = st.active and "waiting" or "none", elixirs = {}, buffs = {} }
            st.rows[key] = row
        end
        row.unit, row.name = unit, name
        local _, class = ns.Call(UnitClass, unit)
        if type(class) == "string" then row.class = class end
        if row.class then st.classes[row.class] = true end
        row.online = ns.Call(UnitIsConnected, unit) ~= false
        if st.active then
            local s = readStatus(unit)
            if s then row.status = s end
        end
    end
    for key in pairs(st.rows) do if not seen[key] then st.rows[key] = nil end end
end

-- reads food, flask, elixirs and raid buffs of one row (outside of combat)
local function scanRow(row)
    local unit = row.unit
    if not unit or not UnitExists(unit) then return end
    if ns.Call(UnitIsConnected, unit) == false then row.scanned = false; return end
    local food, flask, elixirs, buffs = false, false, {}, {}
    local auras, whole = ns.RaidCheck.Auras(unit)
    -- (the game hides buffs, e.g. right at a pull: what was read before stays)
    if not whole and row.scanned then return end
    for _, a in ipairs(auras) do
        local kind = ns.RaidCheck.Kind(a)
        local info = { name = a.name, icon = a.icon, exp = a.exp, id = a.id }
        if kind == "food" then food = info
        elseif kind == "flask" then flask = info
        elseif kind == "elixir" then elixirs[#elixirs + 1] = info
        else
            local b = buffOf(a)
            if b then buffs[b.key] = info end
        end
    end
    row.food, row.flask, row.elixirs, row.buffs = food, flask, elixirs, buffs
    row.scanned = true
end

local function scanAll()
    local st = RC.state
    -- only for a running check (or the manual snapshot); a finished check stays as it was
    if not st or st.test or not (st.active or st.snapshot) then return end
    if busy() then afterFight("scan", scanAll); return end
    st.read = true
    refreshRoster()
    for _, row in pairs(st.rows) do scanRow(row) end
    RC.Redraw()
end
RC.ScanAll = scanAll

---------------------------------------------------------------------------
-- Own data for the group ("RK"): durability and weapon oil (bag counts were
-- dropped in 1.0.98; older clients may still send cf/cp – kept, not shown)
---------------------------------------------------------------------------

-- temporary weapon enchants (enchant ids) of the items that count as weapon
-- consumables: sharpening stones, weightstones, oils
RC.WEAPON_CONSUMABLES = {
    [40] = true, [13] = true, [14] = true, [483] = true, [1643] = true,   -- sharpening stones: rough, coarse, heavy, solid, dense
    [2506] = true, [2684] = true,                                         -- elemental, consecrated sharpening stone
    [19] = true, [20] = true, [21] = true, [484] = true, [1703] = true,   -- weightstones: rough, coarse, heavy, solid, dense
    [2623] = true, [2626] = true, [2627] = true, [2628] = true, [2685] = true, -- wizard oils: minor, lesser, normal, brilliant, blessed
    [2624] = true, [2625] = true, [2629] = true,                          -- mana oils: minor, lesser, brilliant
    [25] = true, [26] = true,                                             -- shadow oil, frost oil
}
-- Every other class has no temporary weapon enchant of its own: whatever is on
-- the weapon is a stone or an oil (new ones of WoW: Forever count too). Shamans
-- (weapon imbues) and rogues (poisons): only the stones and oils above.
local OWN_WEAPON_BUFFS = { SHAMAN = true, ROGUE = true }
function RC.IsWeaponConsumable(id, class)
    if ns.Num(id) and RC.WEAPON_CONSUMABLES[id] then return true end
    if class == nil then class = select(2, ns.Call(UnitClass, "player")) end
    if OWN_WEAPON_BUFFS[class] then return false end
    return true
end

function RC.OwnData()
    local d = {}
    local cur, max, low = 0, 0, nil
    for slot = 1, 18 do
        local c, m = ns.Call(GetInventoryItemDurability, slot)
        if ns.Num(c) and ns.Num(m) and m > 0 then
            cur, max = cur + c, max + m
            local p = c / m
            if not low or p < low then low = p end
        end
    end
    if max > 0 then
        d.d = math.floor(cur / max * 100 + 0.5)
        d.dl = math.floor(low * 100 + 0.5)
    end
    local hasMH, mhExp, _, mhId, hasOH, ohExp, _, ohId = ns.Call(GetWeaponEnchantInfo)
    if hasMH ~= nil then
        -- only sharpening stones, weightstones and oils count – not a shaman's
        -- weapon imbue or a rogue's poison (a client without the enchant id: any)
        -- (a poison or imbue with a stone or oil on top: the game names only one
        -- enchant – the weapon's tooltip tells, see RaidAnalysis)
        local RA = ns.RaidAnalysis
        local function stone(on, id, slot)
            if not on then return false end
            if RC.IsWeaponConsumable(id) then return true end
            local t = RA and RA.WeaponTooltipStone and RA.WeaponTooltipStone(slot)
            return (t or 0) ~= 0
        end
        hasMH = stone(hasMH, mhId, 16)
        hasOH = stone(hasOH, ohId, 17)
        d.w = (hasMH and ns.Num(mhExp)) and math.max(1, math.floor(mhExp / 1000)) or 0
        if hasOH and ns.Num(ohExp) then d.wo = math.max(1, math.floor(ohExp / 1000)) end
    end
    return d
end

local function num(v, lo, hi)
    if not ns.Num(v) then return nil end
    return math.floor(math.max(lo, math.min(hi, v)))
end
-- copies only the known fields, numbers clamped
function RC.CleanData(data)
    local d = ns.Clean(data, 1)
    if type(d) ~= "table" then return nil end
    return { d = num(d.d, 0, 100), dl = num(d.dl, 0, 100), w = num(d.w, 0, 7200), wo = num(d.wo, 0, 7200),
        cf = num(d.cf, 0, 999), cp = num(d.cp, 0, 999), at = now(),
        v = type(d.v) == "string" and #d.v <= 12 and d.v:match("^%d+[%d%.]*$") or nil }
end

local function sendOwn(st)
    ns.After(0.2 + math.random() * 1.0, function()
        if RC.state ~= st or not RC.On() or not IsInGroup() then return end
        local d = RC.OwnData()
        d.v = ns.sharedVersion or ns.version   -- (for the addon line of the raid lead)
        st.rk[Names.Key(Names.Me())] = RC.CleanData(d)
        ns.Comm.Send("RK", d, "GROUP")
        RC.Redraw()
    end)
end

local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }
ns.Comm.Register("RK", function(data, sender, channel)
    if not GROUP_CHANNELS[channel] or not RC.On() then return end
    local st = RC.state
    -- only for the check that runs (or just ended), only from group members
    if not st or st.test or st.snapshot then return end
    if not st.active and now() - (st.finishedAt or 0) > 30 then return end
    if not ns.UnitForKey(sender) then return end
    local d = RC.CleanData(data)
    if not d then return end
    st.rk[Names.Key(sender)] = d
    if d.v and ns.Versions and ns.Versions.Heard then ns.Versions.Heard(Names.Key(sender), d.v) end
    RC.Redraw()
end)

---------------------------------------------------------------------------
-- Aura and roster events: only while a check runs and the window is open
---------------------------------------------------------------------------
local dirty, pending = {}, false
local function flushAuras()
    pending = false
    local st = RC.state
    if not st or st.test or not st.active then wipe(dirty); return end
    if busy() then afterFight("auras", flushAuras); pending = true; return end
    for unit in pairs(dirty) do
        local name = Names.Unit(unit)
        local row = name and st.rows[Names.Key(name)]
        if row then row.unit = unit; scanRow(row) end
    end
    wipe(dirty)
    RC.Redraw()
end
events:SetScript("OnEvent", ns.Timed("event", "auras/roster > ReadyCheck", function(_, event, unit)
    if event == "UNIT_AURA" then
        if type(unit) ~= "string" or not (unit == "player" or unit:find("^raid%d") or unit:find("^party%d")) then return end
        dirty[unit] = true
        -- throttle: the first change schedules one read, later ones join it
        if not pending then pending = true; ns.After(AURA_THROTTLE, flushAuras) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
        ns.After(0.5, function()
            local list = waiting
            waiting = {}
            for _, fn in pairs(list) do ns.Safe(fn) end
        end)
    elseif event == "GROUP_ROSTER_UPDATE" then
        ns.Debounce("readycheck-roster", 0.5, function() refreshRoster(); RC.Redraw() end)
    end
end))
local listening = false
local function updateListening()
    local st = RC.state
    local want = st and st.active and not st.test and win and win:IsShown() or false
    if want == listening then return end
    listening = want
    if want then
        events:RegisterEvent("UNIT_AURA")
        events:RegisterEvent("GROUP_ROSTER_UPDATE")
    else
        events:UnregisterEvent("UNIT_AURA")
        events:UnregisterEvent("GROUP_ROSTER_UPDATE")
    end
end

-- one-second countdown while a check runs and the window is open
local function updateTicker()
    local st = RC.state
    local want = st and st.active and win and win:IsShown()
    if want and not ticker then
        ticker = ns.NewTicker("ReadyCheck.lua:310", 1, ns.Guard(function()
            local s = RC.state
            if s and s.test and s.active then RC.TestStep() end
            if s and s.active and not s.test and s.endsAt and now() > s.endsAt + 5 then RC.Finish() end
            RC.Redraw()
        end))
    elseif not want and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local function updateRuntime()
    updateListening()
    updateTicker()
end

---------------------------------------------------------------------------
-- Ready check events
---------------------------------------------------------------------------
local function shouldShow(st)
    local mode = RC.Settings().show
    if mode == "never" then return false end
    if mode == "always" then return true end
    if ns.IsGroupLead("player") then return true end
    return st.initiator ~= nil and Names.Same(st.initiator, Names.Me())
end

function RC.Start(initiator, timeLeft)
    if not RC.On() or not IsInGroup() then return end
    if RC.state and RC.state.test then RC.StopTest(true) end
    local st = newState(true)
    st.initiator = type(initiator) == "string" and initiator or nil
    st.endsAt = now() + ((ns.Num(timeLeft) and timeLeft > 0) and timeLeft or 30)
    RC.state = st
    refreshRoster()
    if st.initiator then
        local row = st.rows[Names.Key(st.initiator)]
        if row then row.status = "ready" end
    end
    sendOwn(st)
    -- auras are read only when the window shows (RC.Show reads them once, then UNIT_AURA throttled)
    if shouldShow(st) then RC.Show() end
    RC.Redraw()
end

function RC.Confirm(unit, isReady)
    local st = RC.state
    if not st or not st.active or st.test or type(unit) ~= "string" then return end
    local name = Names.Unit(unit)
    local row = name and st.rows[Names.Key(name)]
    if not row then refreshRoster(); row = name and st.rows[Names.Key(name)] end
    if row then row.status = isReady and "ready" or "notready" end
    RC.Redraw()
end

function RC.Finish()
    local st = RC.state
    if not st or not st.active then return end
    if not st.test then
        for _, row in pairs(st.rows) do
            local s = readStatus(row.unit)
            if s and s ~= "waiting" then row.status = s end
        end
    end
    -- no answer until the end: away
    for _, row in pairs(st.rows) do
        if row.status == "waiting" then row.status = row.online == false and "offline" or "afk" end
    end
    st.active = false
    st.finishedAt = now()
    updateRuntime()
    RC.Redraw()
    local o = RC.Settings()
    if o.autoClose and win and win:IsShown() then
        local function tryClose()
            if RC.state ~= st or st.active or not win:IsShown() then return end
            -- not while the mouse is over the window
            if win:IsMouseOver() then ns.After(2, tryClose); return end
            win:Hide()
        end
        ns.After(math.max(1, o.closeDelay), tryClose)
    end
end

ns.On("READY_CHECK", function(_, initiator, timeLeft) RC.Start(initiator, timeLeft) end)
ns.On("READY_CHECK_CONFIRM", function(_, unit, isReady) RC.Confirm(unit, isReady) end)
ns.On("READY_CHECK_FINISHED", function() RC.Finish() end)
ns.On("LG_MODULES", function()
    if not RC.On() and win and win:IsShown() then win:Hide() end
end)

---------------------------------------------------------------------------
-- Cell texts
---------------------------------------------------------------------------
local iconCache = {}
local function spellIcon(id)
    local key = "s" .. id
    if iconCache[key] == nil then
        local tex = ns.Call(C_Spell and C_Spell.GetSpellTexture or GetSpellTexture, id)
        iconCache[key] = tex or false
    end
    return iconCache[key] or 134400
end
local function itemIcon(id)
    local key = "i" .. id
    if iconCache[key] == nil then
        local tex = ns.Call(C_Item and C_Item.GetItemIconByID or GetItemIcon, id)
        iconCache[key] = tex or false
    end
    return iconCache[key] or 134400
end
RC.SpellIcon = spellIcon

local ICON = 18
-- inline game icon, greyed when dim
local function tex(icon, dim, size)
    size = size or ICON
    if not icon then return "" end
    if dim then return ("|T%s:%d:%d:0:0:64:64:5:59:5:59:70:70:70|t"):format(tostring(icon), size, size) end
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(tostring(icon), size, size)
end
RC.Tex = tex

local function dash() return Theme.HexColor("muted", "–") end
local function missing() return UI.Glyph("x", "muted", 14) end

-- "23m" / "2h" coloured by what is left
function RC.FormatTime(sec)
    if sec == false then return "" end
    if not sec then return "" end
    local text
    if sec >= 3600 then text = ("%dh"):format(math.floor(sec / 3600))
    elseif sec >= 60 then text = ("%dm"):format(math.floor(sec / 60))
    else text = "<1m" end
    local role = sec < 300 and "bad" or sec < 600 and "warn" or "textDim"
    return Theme.HexColor(role, text)
end
local function timed(icon, exp)
    local t = RC.FormatTime(remaining(exp))
    return tex(icon) .. (t ~= "" and (" " .. t) or "")
end

local function data(row) return RC.state and RC.state.rk[row.key] end

local function isMe(row) return Names.Same(row.key, Names.Me()) end

-- addon on this client? (true / false / nil = still waiting for the answer)
function RC.Installed(row)
    local st = RC.state
    if not st then return nil end
    if data(row) or (isMe(row) and not st.test) then return true end
    if st.snapshot then return nil end
    if st.active and now() - st.startedAt < AUTO_TAG_DELAY then return nil end
    return false
end


local function buffAvailable(b)
    local st = RC.state
    return not st or not next(st.classes) or st.classes[b.by] == true
end

local STATUS_RANK = { notready = 1, afk = 2, waiting = 3, offline = 4, ready = 5, none = 6 }

local function statusText(row)
    local s = row.status
    if s == "ready" then return UI.Glyph("check", "good", 16) end
    if s == "notready" then return UI.Glyph("x", "bad", 16) end
    if s == "waiting" then return Theme.HexColor("warn", "?") end
    if s == "afk" then return Theme.HexColor("warn", L.RK_AFK) end
    if s == "offline" then return dash() end
    return dash()
end

-- no answer from the addon: "noreply" (it is known to have the addon) or "missing"
function RC.AddonTag(row)
    if RC.Installed(row) ~= false then return nil end
    local m = ns.Database.Member(row.key)
    local known = (m and m.v) or (ns.Versions and ns.Versions.heard and ns.Versions.heard[row.key])
    return known and "noreply" or "missing"
end

---------------------------------------------------------------------------
-- The addon line under the list (leader, assist, officers): who has no Liebe
-- Grüße, an old version, or did not answer – with a button that whispers them
---------------------------------------------------------------------------
function RC.SeesAddons()
    local st = RC.state
    if not st or st.snapshot then return false end
    return st.test == true or ns.IsGroupLead("player") or (ns.Versions and ns.Versions.CanNudge() or false)
end

-- { none = {}, old = {}, quiet = {}, waiting = n, newest = v }; entries: { row, v }
function RC.AddonState()
    local st = RC.state
    local out = { none = {}, old = {}, quiet = {}, waiting = 0 }
    if not st then return out end
    local Versions = ns.Versions
    out.newest = st.newest or (Versions and Versions.Newest()) or ns.version
    for _, row in pairs(st.rows) do
        if row.online ~= false and not isMe(row) then
            local has, tag = RC.Installed(row), RC.AddonTag(row)
            if has == nil then out.waiting = out.waiting + 1
            elseif tag == "missing" then out.none[#out.none + 1] = { row = row }
            elseif tag then out.quiet[#out.quiet + 1] = { row = row }
            else
                -- the version sent with this check; older versions do not send it: the last one heard
                local h, m = Versions and Versions.heard[row.key], ns.Database.Member(row.key)
                local v = data(row).v or (h and h.v) or (m and m.v)
                if v and ns.CompareVersions(v, out.newest) < 0 then out.old[#out.old + 1] = { row = row, v = v } end
            end
        end
    end
    for _, k in ipairs({ "none", "old", "quiet" }) do
        table.sort(out[k], function(a, b) return Names.Display(a.row.name or a.row.key) < Names.Display(b.row.name or b.row.key) end)
    end
    return out
end

local function addonNames(list)
    local o = {}
    for _, e in ipairs(list) do
        o[#o + 1] = ns.ColorName(e.row.name or e.row.key, e.row.class) .. (e.v and Theme.HexColor("muted", " " .. e.v) or "")
    end
    return table.concat(o, ", ")
end

-- the line's text, and the lines of its tooltip
function RC.AddonLine(s)
    s = s or RC.AddonState()
    local parts, tip = {}, {}
    local function part(list, role, short, long)
        if #list == 0 then return end
        local names = addonNames(list)
        parts[#parts + 1] = Theme.HexColor(role, short:format(#list)) .. " " .. names
        tip[#tip + 1] = Theme.HexColor(role, long) .. " " .. names
    end
    part(s.none, "warn", L.RK_AD_NONE, L.RK_AD_NONE_TIP)
    part(s.old, "warn", L.RK_AD_OLD, L.RK_AD_OLD_TIP:format(s.newest))
    part(s.quiet, "muted", L.RK_AD_QUIET, L.RK_AD_QUIET_TIP)
    if #parts == 0 then
        if s.waiting > 0 then return Theme.HexColor("muted", L.RK_AD_WAIT), nil end
        return Theme.HexColor("good", L.RK_AD_FINE), nil
    end
    return table.concat(parts, "  ·  "), tip
end

-- whispered today already? (one whisper per player and day)
local function remindedAt()
    local o = RC.Settings()
    o.reminded = type(o.reminded) == "table" and o.reminded or {}
    return o.reminded
end
local function today(t) return date("%Y%m%d", t or ns.Now()) end
-- who the button would whisper: guild members only, nobody twice a day
function RC.ToRemind(s)
    s = s or RC.AddonState()
    local out, at = {}, remindedAt()
    for _, list in ipairs({ s.none, s.old }) do
        for _, e in ipairs(list) do
            if RC.state.test or (ns.Guild.IsMember(e.row.key) and not (at[e.row.key] and today(at[e.row.key]) == today())) then
                out[#out + 1] = { row = e.row, text = e.v and L.RK_AD_SAY_OLD:format(e.v, s.newest) or L.RK_AD_SAY_NONE }
            end
        end
    end
    return out
end
function RC.Remind()
    if not RC.SeesAddons() then return 0 end
    local list = RC.ToRemind()
    if #list == 0 then return 0 end
    if RC.state.test then ns.Print(L.TEST_TAG .. " " .. L.RK_AD_SENT:format(#list)); return 0 end
    if ns.EncounterInProgress() then ns.Print(L.CD_CHAT_LOCKED); return 0 end
    local at, n = remindedAt(), 0
    for key, t in pairs(at) do if today(t) ~= today() then at[key] = nil end end
    for _, e in ipairs(list) do
        if ns.SendChat(e.text, "WHISPER", e.row.name or Names.Display(e.row.key)) then at[e.row.key] = ns.Now(); n = n + 1 end
    end
    ns.Print(L.RK_AD_SENT:format(n))
    RC.Redraw()
    return n
end

local function nameText(row)
    local o, text = RC.Settings(), nil
    -- class colour (default) or one colour for every name
    if o.nameClass == false then
        local c = type(o.nameColor) == "table" and o.nameColor or { Theme.Color("text") }
        text = ns.Hex(c[1] or 1, c[2] or 1, c[3] or 1, Names.Display(row.name or row.key))
    else
        text = ns.ColorName(row.name or row.key, row.class)
    end
    if row.online == false then return text .. "  " .. Theme.HexColor("muted", L.RK_OFFLINE) end
    -- no addon answer: a small icon (the name's tooltip says which)
    local tag = RC.AddonTag(row)
    if tag then text = text .. " " .. UI.Glyph(tag == "noreply" and "timer" or "power", "muted", 13) end
    return text
end

local function foodText(row)
    if not row.scanned then return dash() end
    if not row.food then return missing() end
    return timed(row.food.icon or spellIcon(19705), row.food.exp)
end

-- only flasks (Flask of the Titans …): elixirs are not a flask
local function flaskText(row)
    if not row.scanned then return dash() end
    if row.flask then return timed(row.flask.icon or itemIcon(13510), row.flask.exp) end
    return missing()
end

local function weaponLeft(d)
    if not d or d.w == nil then return nil end
    if d.w == 0 then return 0 end
    return math.max(0, d.w - (refTime() - (d.at or refTime())))
end

local function weaponText(row)
    local left = weaponLeft(data(row))
    if left == nil then return dash() end
    if left <= 0 then return missing() end
    return UI.Glyph("zap", "good", 14) .. " " .. RC.FormatTime(left)
end


local function buffIcons(row)
    if not row.scanned then return nil end
    local out = {}
    for _, b in ipairs(RC.BUFFS) do
        if not RC.Relevant(b, row.class) then
            out[#out + 1] = { glyph = "minus", role = "borderDim" }
        else
            local have = row.buffs and row.buffs[b.key]
            out[#out + 1] = { texture = have and (have.icon or spellIcon(b.icon)) or spellIcon(b.icon), dim = not have }
        end
    end
    return out
end
local function buffsText(row)
    if not row.scanned then return dash() end
    local out = {}
    for _, b in ipairs(RC.BUFFS) do
        if not RC.Relevant(b, row.class) then
            out[#out + 1] = UI.Glyph("minus", "borderDim", ICON)
        else
            local have = row.buffs and row.buffs[b.key]
            out[#out + 1] = have and tex(have.icon or spellIcon(b.icon)) or tex(spellIcon(b.icon), true)
        end
    end
    return table.concat(out)
end

local function durColor(p) return p >= 60 and "good" or p >= 30 and "warn" or "bad" end
local function durText(row)
    local d = data(row)
    if not d or not d.d then return dash() end
    return Theme.HexColor(durColor(d.dl or d.d), d.d .. "%")
end


---------------------------------------------------------------------------
-- Summary row: does everyone have it?
---------------------------------------------------------------------------
local function verdict(total, miss)
    if total == 0 then return dash() end
    if miss == 0 then return UI.Glyph("check", "good", 16) end
    return UI.Glyph("x", "bad", 16) .. " " .. Theme.HexColor("bad", miss)
end

-- per column: { total, missing names }
function RC.Summary()
    local st = RC.state
    local sum = { food = { 0, {} }, flask = { 0, {} }, weapon = { 0, {} }, dur = { 0, {} }, buffs = {} }
    for _, b in ipairs(RC.BUFFS) do sum.buffs[b.key] = { 0, {} } end
    if not st then return sum end
    local function count(col, ok, row)
        col[1] = col[1] + 1
        if not ok then col[2][#col[2] + 1] = Names.Display(row.name or row.key) end
    end
    for _, row in pairs(st.rows) do
        if row.online ~= false then
            if row.scanned then
                count(sum.food, row.food, row)
                -- only a real flask counts (an elixir – Noggenfogger too – does not)
                count(sum.flask, row.flask, row)
                for _, b in ipairs(RC.BUFFS) do
                    if RC.Relevant(b, row.class) and buffAvailable(b) then count(sum.buffs[b.key], row.buffs and row.buffs[b.key], row) end
                end
            end
            local left = weaponLeft(data(row))
            if left ~= nil then count(sum.weapon, left > 0, row) end
            local d = data(row)
            if d and d.d then count(sum.dur, (d.dl or d.d) >= 30, row) end
        end
    end
    for _, col in pairs(sum) do if col[2] then table.sort(col[2]) end end
    for _, col in pairs(sum.buffs) do table.sort(col[2]) end
    return sum
end

local SUMMARY = { key = "__summary", summary = true }

local function summaryIcons(sum)
    local out = {}
    for _, b in ipairs(RC.BUFFS) do
        local c = sum.buffs[b.key]
        if c[1] == 0 then out[#out + 1] = { glyph = "minus", role = "borderDim" }
        elseif #c[2] == 0 then out[#out + 1] = { glyph = "check", role = "good" }
        else out[#out + 1] = { glyph = "x", role = "bad" } end
    end
    return out
end
local function summaryBuffs(sum)
    local out = {}
    for _, b in ipairs(RC.BUFFS) do
        local c = sum.buffs[b.key]
        if c[1] == 0 then out[#out + 1] = UI.Glyph("minus", "borderDim", ICON)
        elseif #c[2] == 0 then out[#out + 1] = UI.Glyph("check", "good", ICON)
        else out[#out + 1] = UI.Glyph("x", "bad", ICON) end
    end
    return table.concat(out)
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
local STATUS_LABEL = { ready = "RK_ST_READY", notready = "RK_ST_NOTREADY", waiting = "RK_ST_WAITING", afk = "RK_ST_AFK",
    offline = "RK_ST_OFFLINE", none = "RK_ST_NONE" }

local function line(label, value) return Theme.HexColor("muted", label .. ": ") .. (value or "") end
local function auraLine(info)
    if not info then return Theme.HexColor("bad", L.RK_TIP_NONE) end
    local t = RC.FormatTime(remaining(info.exp))
    return (info.name or "?") .. (t ~= "" and ("  " .. t) or "")
end

local function summaryTip(title, col)
    if not col or col[1] == 0 then return title, { L.RK_TIP_UNKNOWN } end
    if #col[2] == 0 then return title, { Theme.HexColor("good", L.RK_TIP_SUMMARY:format(col[1])) } end
    return title, { Theme.HexColor("bad", L.RK_TIP_SUMMARY_MISS:format(table.concat(col[2], ", "))) }
end

-- tooltip parts per column (Ben: a cell shows only what it is about)
-- returns title, { [section] = { lines } }
local function tipParts(row)
    local P = {}
    if row.summary then
        local sum = RC.Summary()
        local function add(sec, label, col)
            if col[1] == 0 then return end
            P[sec] = P[sec] or {}
            table.insert(P[sec], line(label, #col[2] == 0 and UI.Glyph("check", "good", 12) or Theme.HexColor("bad", table.concat(col[2], ", "))))
        end
        add("food", L.RK_TIP_FOOD, sum.food); add("flask", L.RK_TIP_FLASK, sum.flask); add("weapon", L.RK_TIP_WEAPON, sum.weapon)
        for _, b in ipairs(RC.BUFFS) do add("buffs", L[b.label], sum.buffs[b.key]) end
        add("dur", L.RK_TIP_DUR, sum.dur)
        P.status = { L.RK_TIP_ADDON }
        return L.RK_EVERYONE, P
    end
    local inst = RC.Installed(row)
    P.status = { line(L.COL_STATUS, L[STATUS_LABEL[row.status] or "RK_ST_NONE"]) }
    if inst == false then
        local tag = RC.AddonTag(row)
        table.insert(P.status, UI.Glyph(tag == "noreply" and "timer" or "power", "warn", 12) .. " "
            .. Theme.HexColor("warn", tag == "noreply" and L.RK_NO_REPLY or L.RK_NOT_INSTALLED)
            .. Theme.HexColor("muted", " – " .. (tag == "noreply" and L.RK_NO_REPLY_TIP or L.RK_NOT_INSTALLED_TIP)))
        table.insert(P.status, L.RK_TIP_ADDON)
    end
    if row.scanned then
        P.food = { line(L.RK_TIP_FOOD, auraLine(row.food)) }
        P.flask = {}
        P.flask[1] = line(L.RK_TIP_FLASK, auraLine(row.flask or nil))
        P.buffs = {}
        for _, b in ipairs(RC.BUFFS) do
            local have = row.buffs and row.buffs[b.key]
            local value
            if not RC.Relevant(b, row.class) then value = Theme.HexColor("muted", L.RK_TIP_BUFF_NA)
            elseif have then
                local t = RC.FormatTime(remaining(have.exp))
                value = UI.Glyph("check", "good", 12) .. (t ~= "" and ("  " .. t) or "")
            elseif not buffAvailable(b) then value = Theme.HexColor("muted", L.RK_TIP_BUFF_NOBODY)
            else value = Theme.HexColor("bad", L.RK_TIP_NONE) end
            P.buffs[#P.buffs + 1] = line(L[b.label], value)
        end
    else
        local none = { Theme.HexColor("muted", L.RK_NOT_SCANNED) }
        P.food, P.flask, P.buffs = none, none, none
    end
    local d = data(row)
    local left = weaponLeft(d)
    P.weapon = { line(L.RK_TIP_WEAPON, left == nil and Theme.HexColor("muted", L.RK_TIP_UNKNOWN)
        or left <= 0 and Theme.HexColor("bad", L.RK_TIP_NONE) or RC.FormatTime(left)) }
    P.dur = { (d and d.d) and line(L.RK_TIP_DUR, Theme.HexColor(durColor(d.dl or d.d), L.RK_TIP_DUR_LOW:format(d.d, d.dl or d.d)))
        or line(L.RK_TIP_DUR, Theme.HexColor("muted", L.RK_TIP_UNKNOWN)) }
    return ns.ColorName(row.name or row.key, row.class), P
end
RC.TipParts = tipParts

-- tip of one column (UI.List cellTips): only that column's lines
local function cellTip(section)
    return function(row)
        local title, P = tipParts(row)
        local lines = P[section]
        if not lines or #lines == 0 then return nil end
        return title, lines
    end
end
RC.CellTip = cellTip

---------------------------------------------------------------------------
-- The list (window and page share it)
---------------------------------------------------------------------------
local function makeList(parent)
    local sum
    local list = UI.List(parent, {
        rowHeight = 26, noSort = true, cellTips = true,
        columns = {
            { key = "st", title = "", width = 34, align = "CENTER", tip = cellTip("status"),
              text = function(r) return r.summary and "" or statusText(r) end },
            { key = "name", title = L.RK_COL_NAME, flex = true, minWidth = 120, tip = cellTip("status"),
              text = function(r) return r.summary and Theme.HexColor("muted", ns.Upper(L.RK_EVERYONE)) or nameText(r) end },
            { key = "food", title = L.RK_COL_FOOD, width = 62, tip = cellTip("food"),
              text = function(r) return r.summary and verdict(sum.food[1], #sum.food[2]) or foodText(r) end },
            { key = "flask", title = L.RK_COL_FLASK, width = 84, tip = cellTip("flask"),
              text = function(r) return r.summary and verdict(sum.flask[1], #sum.flask[2]) or flaskText(r) end },
            { key = "weapon", title = L.RK_COL_WEAPON, width = 66, optional = 3, tip = cellTip("weapon"),
              text = function(r) return r.summary and verdict(sum.weapon[1], #sum.weapon[2]) or weaponText(r) end },
            { key = "buffs", title = L.RK_COL_BUFFS, width = #RC.BUFFS * (ICON + 1) + 12, tip = cellTip("buffs"),
              iconRow = function(r) if r.summary then return sum and summaryIcons(sum) end return buffIcons(r) end,
              iconRowSize = ICON, iconRowGap = 1,
              text = function(r) return r.summary and summaryBuffs(sum) or buffsText(r) end },
            { key = "dur", title = L.RK_COL_DUR, width = 52, optional = 1, align = "RIGHT", tip = cellTip("dur"),
              text = function(r) return r.summary and verdict(sum.dur[1], #sum.dur[2]) or durText(r) end },
        },
        rowMark = function(r) if r.summary then return "accent", 0.10, true end end,
    })
    list:SetEmptyText(L.RK_EMPTY, L.RK_EMPTY_HINT, "check")
    function list:Fill(rows, summary)
        sum = summary
        self:SetRows(rows)
    end
    lists[#lists + 1] = list
    return list
end

-- rows in display order: summary first, then by name
function RC.Rows()
    local st = RC.state
    local rows = {}
    if not st then return rows end
    for _, row in pairs(st.rows) do rows[#rows + 1] = row end
    table.sort(rows, function(a, b)
        local an, bn = Names.Display(a.name or a.key):lower(), Names.Display(b.name or b.key):lower()
        if an == bn then return tostring(a.key) < tostring(b.key) end
        return an < bn
    end)
    if #rows > 0 then table.insert(rows, 1, SUMMARY) end
    return rows
end

function RC.Counts()
    local st = RC.state
    local ready, total = 0, 0
    for _, row in pairs(st and st.rows or {}) do
        total = total + 1
        if row.status == "ready" then ready = ready + 1 end
    end
    return ready, total
end

local function headerTexts()
    local st = RC.state
    if not st then return "", "", "" end
    local ready, total = RC.Counts()
    local count = st.snapshot and "" or L.RK_READY_N:format(ready, total)
    local clock
    local plain
    if st.active then
        plain = L.RK_SECONDS:format(math.max(0, math.ceil((st.endsAt or now()) - now())))
        clock = Theme.HexColor("accent", plain)
    elseif st.snapshot then clock = Theme.HexColor("muted", L.RK_SNAPSHOT)
    else clock = Theme.HexColor("muted", L.RK_FINISHED) end
    local by = (st.initiator and not st.snapshot) and L.RK_BY:format(Names.Display(st.initiator)) or ""
    if st.test then by = L.TEST_TAG .. " " .. by end
    -- plain: the running countdown without colour code (the window colours it itself)
    return count, clock, by, plain
end

-- header texts of the window: size, outline and colour from the "⋮" on the
-- page; untouched they look like the UI.Text they are (Theme refonts them,
-- so this runs again after every Theme.Apply)
local function styleText(fs, prefix, base, role)
    local o = RC.Settings()
    local size = tonumber(o[prefix .. "Size"]) or 0
    local outline = Theme.TextOutline(o[prefix .. "Outline"], "SHADOW")
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    Theme.SetFont(fs, Theme.Font(true), Theme.FontSize(size > 0 and size or base), flags, true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.8)
    else fs:SetShadowOffset(0, 0) end
    local c = o[prefix .. "Color"]
    if type(c) == "table" then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1) else fs:SetTextColor(Theme.Color(role)) end
end
local function styleHeader()
    if not win then return end
    styleText(win.count, "count", 17, "text")
    styleText(win.clock, "clock", 15, "accent")
end
Theme.OnApply(styleHeader)

local function draw()
    local rows = RC.Rows()
    local sum = RC.Summary()
    -- the window fits the group first (so its list shows everyone)
    if win and win:IsShown() then RC.Fit() end
    for _, list in ipairs(lists) do
        if list:IsVisible() then list:Fill(rows, sum) end
    end
    local count, clock, by, plain = headerTexts()
    if win and win:IsShown() then
        styleHeader()
        win.count:SetText(count)
        win.clock:SetText(plain or clock)
        win.by:SetText(by)
        RC.PaintAddons()
    end
    if page and page.info then
        local st = RC.state
        page.info:SetText(st and st.startedAt and not st.active and not st.snapshot
            and L.RK_AGO:format(count .. " · " .. ns.Ago(ns.Now() - math.floor(now() - (st.finishedAt or st.startedAt)))) or (count .. "  " .. clock))
    end
end

-- several changes in a row (confirms, messages) draw once
local drawPending = false
function RC.Redraw()
    if drawPending then return end
    drawPending = true
    ns.After(0.05, function() drawPending = false; draw() end)
end
RC.DrawNow = draw

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function applyScale()
    if win then ns.UI.Motion.GlideScale(win, math.max(0.5, math.min(2, RC.Settings().scale))); if win.list then RC.Fit() end end
end

local function createWindow()
    win = UI.Panel(UIParent, "bg", "border")
    win:SetSize(880, 480)
    win.defaultSize = { 880, 480 }
    UI.Float(win)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    -- locked (lock button in the header): the window stays where it is
    win:SetScript("OnDragStart", function(self) if not RC.Settings().locked then self:StartMoving() end end)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    UI.RememberPosition(win, "readyCheck", { "CENTER", "CENTER", 0, 120 })
    -- (no resize grip: the window fits itself to the group, see RC.Fit)
    _G.LiebeGruesseReadyCheck = win
    tinsert(UISpecialFrames, "LiebeGruesseReadyCheck")

    -- header: small upper-case title, "x/y ready", countdown
    win.head = UI.Fill(win, "header", "BACKGROUND")
    win.head:SetPoint("TOPLEFT", 1, -1); win.head:SetPoint("TOPRIGHT", -1, -1); win.head:SetHeight(44)
    win.glow = UI.Gradient(win, "accent", 0.10, "BORDER")
    win.glow:SetPoint("TOPLEFT", 1, -1); win.glow:SetPoint("BOTTOMLEFT", win.head, "BOTTOMLEFT", 0, 0); win.glow:SetWidth(320)
    win.icon = UI.Icon(win, "check", 16, "accent"); win.icon:SetPoint("TOPLEFT", 14, -15)
    win.title = UI.Text(win, 11, "muted", nil, nil, true); win.title:SetPoint("LEFT", win.icon, "RIGHT", 8, 0)
    win.title:SetText(ns.Upper(L.RK_TITLE))
    win.count = UI.Text(win, 17, "text", nil, nil, true); win.count:SetPoint("LEFT", win.title, "RIGHT", 14, 0)
    win.clock = UI.Text(win, 15, "accent", nil, nil, true); win.clock:SetPoint("LEFT", win.count, "RIGHT", 12, 0)
    UI.CloseX(win, function() win:Hide() end, 20, -12, -12)
    -- lock and minimise next to the cross (like the other elements' control strips)
    win.lockBtn = UI.IconButton(win, "lock-open", 20, function() RC.SetLocked(not RC.Settings().locked) end)
    win.lockBtn:SetPoint("RIGHT", win.moreX, "LEFT", -4, 0)
    win.minBtn = UI.IconButton(win, "minus", 20, function() RC.SetMinimized(not RC.Settings().minimized) end)
    win.minBtn:SetPoint("RIGHT", win.lockBtn, "LEFT", -6, 0)
    win.by = UI.Text(win, 11, "muted", "RIGHT"); win.by:SetPoint("RIGHT", win.minBtn, "LEFT", -10, 0)

    win.list = makeList(win)
    win.list:SetPoint("TOPLEFT", 8, -50)
    win.list:SetPoint("BOTTOMRIGHT", -8, 40)

    -- the addon line (leader, assist, officers) between the list and the footer
    win.addons = CreateFrame("Frame", nil, win)
    win.addons:SetHeight(22)
    win.addons:SetPoint("BOTTOMLEFT", 14, 40); win.addons:SetPoint("BOTTOMRIGHT", -14, 40)
    win.addons:EnableMouse(true)
    win.addons.remind = UI.Button(win.addons, L.RK_AD_REMIND, 84, 18, function() RC.Remind() end)
    win.addons.remind:SetPoint("RIGHT", 0, 0)
    win.addons.text = UI.Text(win.addons, 11, "textDim")
    win.addons.text:SetPoint("LEFT", 0, 0)
    win.addons.text:SetWordWrap(false)
    win.addons.text:SetJustifyH("LEFT")
    win.addons:SetScript("OnEnter", function(self) if self.tip then UI.Tooltip(self, L.RK_AD_TITLE, self.tip) end end)
    win.addons:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.addons:Hide()

    -- footer: scale and Close
    win.foot = UI.Fill(win, "header", "BACKGROUND")
    win.foot:SetPoint("BOTTOMLEFT", 1, 1); win.foot:SetPoint("BOTTOMRIGHT", -1, 1); win.foot:SetHeight(36)
    win.footLine = UI.Fill(win, "borderDim", "BORDER")
    win.footLine:SetPoint("BOTTOMLEFT", 1, 37); win.footLine:SetPoint("BOTTOMRIGHT", -1, 37); ns.UI.Hair(win.footLine)
    win.scaleLabel = UI.Text(win, 11, "muted", nil, nil, true); win.scaleLabel:SetPoint("BOTTOMLEFT", 14, 13)
    win.scaleLabel:SetText(ns.Upper(L.RK_SCALE))
    win.scale = UI.Slider(win, nil, 0.6, 1.6, 0.05, function() return RC.Settings().scale end, function(v)
        RC.Settings().scale = v
        applyScale()
    end, function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end)
    win.scale.defer = true
    win.scale:SetWidth(190)
    win.scale:SetPoint("LEFT", win.scaleLabel, "RIGHT", 12, 0)
    win.close = UI.AccentButton(UI.Button(win, L.RK_CLOSE, 110, 24, function() win:Hide() end))
    win.close:SetPoint("BOTTOMRIGHT", -26, 6)
    -- your own answer (instead of the game's ready check window): while you still
    -- have to answer, in place of the scale
    win.ready = UI.AccentButton(UI.Button(win, L.RK_ANSWER_READY, 120, 24, function() RC.Answer(true) end, "check"))
    win.ready:SetPoint("BOTTOMLEFT", 14, 6)
    win.notReady = UI.Button(win, L.RK_ANSWER_NOT, 120, 24, function() RC.Answer(false) end, "x")
    win.notReady:SetPoint("LEFT", win.ready, "RIGHT", 8, 0)

    win:SetScript("OnShow", function(self) self:Raise(); RC.PaintControls(); RC.PaintAnswer(); updateRuntime(); draw() end)
    win:SetScript("OnHide", function() updateRuntime(); RC.GameWindowBack() end)
    applyScale()
    win:Hide()
end

---------------------------------------------------------------------------
-- Size: as big as the group needs, no bigger. Every player in view (rows
-- get lower down to 18 px before the list scrolls, only when even that
-- does not fit the screen); the name column as wide as the longest name.
---------------------------------------------------------------------------
local FIT_TOP, FIT_FOOT, FIT_SIDE = 50, 40, 8      -- list inset in the window
local ROW_H, ROW_MIN, MIN_W, MIN_ROWS = 24, 18, 560, 3
local measure
local function nameWidth(rows)
    if not measure then
        measure = win:CreateFontString(nil, "BACKGROUND")
        measure:Hide()
    end
    Theme.SetFont(measure, Theme.Font(false), Theme.FontSize(13), "")
    -- the names without their tag, plus room for the widest tag right away: the tags
    -- (offline, no reply, not installed) come seconds later and must not widen the window
    local w, any = 0, false
    for _, r in ipairs(rows) do
        if not r.summary then
            any = true
            measure:SetText(Names.Display(r.name or r.key))
            w = math.max(w, measure:GetStringWidth() or 0)
        end
    end
    if any then
        local tag = 0
        for _, s in ipairs({ L.RK_OFFLINE, "WWW" }) do
            measure:SetText("  " .. tostring(s))
            tag = math.max(tag, measure:GetStringWidth() or 0)
        end
        w = w + tag
    end
    measure:SetText(ns.Upper(L.RK_EVERYONE))
    w = math.max(w, measure:GetStringWidth() or 0)
    return math.max(130, math.min(300, math.ceil(w) + 14))   -- the name column wants 120 at least
end
local ADDON_H = 24     -- the addon line (its room is there from the start: nothing jumps when answers come)
function RC.PaintAddons()
    local f = win and win.addons
    if not f then return end
    local show = RC.SeesAddons() and RC.Settings().minimized ~= true
    f:SetShown(show)
    local bottom = RC.SeesAddons() and FIT_FOOT + ADDON_H or FIT_FOOT
    if win.listBottom ~= bottom then
        win.listBottom = bottom
        win.list:SetPoint("BOTTOMRIGHT", -FIT_SIDE, bottom)
    end
    if not show then return end
    local s = RC.AddonState()
    local text, tip = RC.AddonLine(s)
    f.text:SetText(text)
    f.tip = tip
    local list = RC.ToRemind(s)
    f.remind:SetShown(#list > 0)
    f.text:SetPoint("RIGHT", #list > 0 and -92 or 0, 0)
    if #list > 0 then
        local lines, seen = { L.RK_AD_REMIND_TIP }, {}
        for _, e in ipairs(list) do
            if not seen[e.text] then seen[e.text] = true; lines[#lines + 1] = Theme.HexColor("muted", "“" .. e.text .. "”") end
        end
        f.remind.tip = lines
    end
end
function RC.FitSize(rows)
    local n = math.max(MIN_ROWS, #rows)
    local scale = math.max(0.5, math.min(2, tonumber(RC.Settings().scale) or 1))
    local screenH = (UIParent and UIParent:GetHeight()) or 768
    local maxH = math.max(220, (screenH - 60) / math.max(0.1, scale))
    local chrome = FIT_TOP + FIT_FOOT + (RC.SeesAddons() and ADDON_H or 0) + win.list:HeaderHeight() + 2
    local rowH = ROW_H
    if chrome + n * rowH > maxH then rowH = math.max(ROW_MIN, math.floor((maxH - chrome) / n)) end
    local h = math.min(maxH, chrome + n * rowH)
    -- the columns as they are set (fixed ones and the name), the scrollbar gutter and the insets
    local fixed = 0
    for _, col in ipairs(win.list.opts.columns) do
        if not col.flex then fixed = fixed + (col.width or 80) end
    end
    local w = math.max(MIN_W, 2 * FIT_SIDE + 4 + 2 + 10 + fixed + nameWidth(rows))
    return math.floor(w + 0.5), math.floor(h + 0.5), rowH
end
function RC.Fit()
    if not win then return end
    local w, h, rowH = RC.FitSize(RC.Rows())
    win.list:SetRowHeight(rowH)
    if RC.Settings().minimized then
        win.fullH = h
        if math.abs((win:GetWidth() or 0) - w) > 0.5 then win:SetWidth(w) end
    elseif math.abs((win:GetWidth() or 0) - w) > 0.5 or math.abs((win:GetHeight() or 0) - h) > 0.5 then
        win:SetSize(w, h)
    end
end

function RC.Show()
    if not RC.On() then return end
    if not win then createWindow() end
    win.scale:Refresh()
    win:Show()
    local st = RC.state
    if st and st.active and not st.test and not st.read then scanAll() end
    updateRuntime()
    draw()
end

function RC.Hide() if win then win:Hide() end end

---------------------------------------------------------------------------
-- Your own answer in this window: while it shows a ready check you still have
-- to answer, the game's ready check window stays closed and Ready / Not ready
-- sit in the footer. Closed before you answered: the game's window comes back.
---------------------------------------------------------------------------
function RC.MustAnswer()
    local st = RC.state
    if not st or not st.active or st.test then return false end
    if st.initiator and Names.Same(st.initiator, Names.Me()) then return false end
    return readStatus("player") == "waiting"
end
local function gameFrames()
    return _G.ReadyCheckFrame, _G.ReadyCheckListenerFrame
end
local gameHidden = false   -- the game's frames closed here (shown again when needed)
function RC.HideGameWindow()
    if not (win and win:IsShown() and RC.MustAnswer()) or RC.Settings().minimized then return end
    for _, f in ipairs({ gameFrames() }) do
        if f and f:IsShown() then
            f:Hide()
            gameHidden = gameHidden or {}
            gameHidden[#gameHidden + 1] = f
        end
    end
end
function RC.GameWindowBack()
    local list = gameHidden
    if not list then return end
    gameHidden = false
    if not RC.MustAnswer() then return end
    for _, f in ipairs(list) do f:Show() end
end
function RC.Answer(ready)
    if not RC.MustAnswer() then return end
    ns.Call(ConfirmReadyCheck, ready and true or false)
    gameHidden = false
    local st = RC.state
    local row = st and st.rows[Names.Key(Names.Me() or "")]
    if row then row.status = ready and "ready" or "notready" end
    RC.PaintAnswer()
    RC.Redraw()
end
function RC.PaintAnswer()
    if not win then return end
    local min = RC.Settings().minimized == true
    local ask = RC.MustAnswer() and not min
    win.ready:SetShown(ask)
    win.notReady:SetShown(ask)
    win.scaleLabel:SetShown(not ask and not min)
    win.scale:SetShown(not ask and not min)
    -- minimised: no buttons – the game's window answers again
    if min then RC.GameWindowBack() else RC.HideGameWindow() end
end
-- the game shows its window on the same event: closed right after it
local hooked = false
local function hookGame()
    if hooked then return end
    for _, f in ipairs({ gameFrames() }) do
        if f and f.HookScript then
            hooked = true
            f:HookScript("OnShow", function() ns.After(0, RC.HideGameWindow) end)
        end
    end
end
ns.On("READY_CHECK", function()
    hookGame()
    ns.After(0, function() RC.PaintAnswer(); RC.HideGameWindow() end)
end)
ns.On("READY_CHECK_CONFIRM", function() RC.PaintAnswer() end)
ns.On("READY_CHECK_FINISHED", function() gameHidden = false; RC.PaintAnswer() end)

-- lock: no dragging; minimise: only the header ("x/y ready" and the countdown stay)
function RC.PaintControls()
    if not win then return end
    local o = RC.Settings()
    Theme.SetIcon(win.lockBtn.icon, o.locked and "lock" or "lock-open")
    -- locked red, open green (like every padlock of the addon)
    win.lockBtn.iconColor = o.locked and "bad" or "good"
    UI.PaintButton(win.lockBtn, win.lockBtn:IsMouseOver())
    win.lockBtn.tip = o.locked and L.RK_UNLOCK or L.RK_LOCK
    win.minBtn.tip = o.minimized and L.RK_EXPAND or L.RK_MINIMIZE
    local min = o.minimized == true
    win.list:SetShown(not min)
    for _, k in ipairs({ "foot", "footLine", "scaleLabel", "scale", "close" }) do if win[k] then win[k]:SetShown(not min) end end
    RC.PaintAddons()
    if win.grip then win.grip:SetShown(not min) end
    if win.ready then RC.PaintAnswer() end
    if min then
        if not win.fullH then win.fullH = win:GetHeight() end
        win:SetHeight(46)
    elseif win.fullH then
        win:SetHeight(win.fullH)
        win.fullH = nil
        RC.Fit()
    end
end
function RC.SetLocked(v) RC.Settings().locked = v and true or nil; RC.PaintControls() end
function RC.SetMinimized(v) RC.Settings().minimized = v and true or nil; RC.PaintControls() end
function RC.Window() return win end

-- /lg ready: the last state; without one (in a group) the group as it is now
function RC.Open()
    if not RC.On() then ns.Print(L.RK_MODULE_OFF); return end
    if not RC.state and IsInGroup() then
        local st = newState(false)
        st.snapshot = true
        st.finishedAt = now()
        RC.state = st
        refreshRoster()
        scanAll()
    end
    if win and win:IsShown() then win:Hide(); return end
    RC.Show()
end

---------------------------------------------------------------------------
-- Test: sample raid, answers come in during 20 s (nothing is sent)
---------------------------------------------------------------------------
local SAMPLE = {
    { "Aldwin", "WARRIOR" }, { "Brisana", "PRIEST" }, { "Corvin", "MAGE" }, { "Dalia", "DRUID" },
    { "Eldric", "PALADIN" }, { "Fenna", "ROGUE" }, { "Garrick", "HUNTER" }, { "Helka", "WARLOCK" },
    { "Ivo", "PRIEST" }, { "Junia", "MAGE" }, { "Kael", "WARRIOR" }, { "Lysa", "PALADIN" },
}
function RC.TestActive() return RC.state ~= nil and RC.state.test == true and win ~= nil and win:IsShown() end

function RC.StopTest(keepWindow)
    if RC.state and RC.state.test then
        RC.state = nil
        if win and not keepWindow then win:Hide() end
        if not keepWindow and ns.Analysis and ns.Analysis.EndTestBoard then ns.Analysis.EndTestBoard() end
        updateRuntime()
        draw()
    end
end

-- a small copy of the window for the settings band (design 3): the head with
-- "x/y ready" and the countdown in their own look, six sample rows with their
-- ready state, food, flask and buffs. Returns its size (scaled like the window)
function RC.PaintPreview(stage)
    local p = stage.rcPreview
    local W, ROW = 230, 20
    if not p then
        p = UI.Panel(stage, "bg", "borderDim")
        p:SetPoint("TOPLEFT")
        p.count = UI.Text(p, 17, "text")
        p.count:SetPoint("TOPLEFT", 10, -8)
        p.clock = UI.Text(p, 15, "accent")
        p.clock:SetPoint("TOPRIGHT", -10, -9)
        p.rows = {}
        for i = 1, 6 do
            local r = CreateFrame("Frame", nil, p)
            r:SetSize(W - 16, ROW)
            r:SetPoint("TOPLEFT", 8, -34 - (i - 1) * (ROW + 2))
            r.bg = UI.Fill(r, "rowAlt", "BACKGROUND")
            r.state = UI.Icon(r, "check", 12, "good")
            r.state:SetPoint("LEFT", 4, 0)
            r.name = UI.Text(r, 12, "text")
            r.name:SetPoint("LEFT", 22, 0)
            r.dots = {}
            for j = 1, 4 do
                local d = r:CreateTexture(nil, "ARTWORK")
                d:SetColorTexture(1, 1, 1, 1)
                d:SetSize(10, 10)
                d:SetPoint("RIGHT", r, "RIGHT", -6 - (4 - j) * 14, 0)
                r.dots[j] = d
            end
            p.rows[i] = r
        end
        stage.rcPreview = p
    end
    local o = RC.Settings()
    styleText(p.count, "count", 17, "text")
    styleText(p.clock, "clock", 15, "accent")
    p.count:SetText(L.RK_PREVIEW_COUNT or "3/6 Ready")
    p.clock:SetText("0:24")
    for i, r in ipairs(p.rows) do
        local s = SAMPLE[i]
        local ready = i == 1 or i == 3 or i == 5
        Theme.SetIcon(r.state, ready and "check" or "timer")
        r.state:SetVertexColor(Theme.Color(ready and "good" or "muted"))
        styleText(r.name, "name", 12, "text")
        if o.nameClass ~= false then r.name:SetTextColor(ns.ClassColor(s[2])) end
        r.name:SetText(s[1])
        for j, d in ipairs(r.dots) do
            local ok = (i + j) % 4 ~= 0
            d:SetColorTexture(Theme.Color(ok and "good" or "bad"))
        end
    end
    local h = 34 + #p.rows * (ROW + 2) + 8
    p:SetSize(W, h)
    local sc = tonumber(o.scale) or 1
    p:SetScale(sc)
    return W * sc, h * sc
end

function RC.Test()
    if not RC.On() then ns.Print(L.RK_MODULE_OFF); return end
    local st = newState(true)
    st.test = true
    st.endsAt = now() + 20
    st.initiator = SAMPLE[5][1]
    st.newest = ns.releasedVersion or ns.version
    local t = now()
    for i, s in ipairs(SAMPLE) do
        local key = s[1]:lower()
        local row = { key = key, name = s[1], class = s[2], online = i ~= 12, scanned = i ~= 12, buffs = {}, elixirs = {},
            status = (i == 5 or i == 1 or i == 3) and "ready" or (i == 12 and "offline" or "waiting") }
        st.classes[s[2]] = true
        if i % 4 ~= 0 then row.food = { name = "Well Fed", icon = spellIcon(19705), exp = t + 300 + i * 260 } end
        if i % 3 == 0 then row.flask = { name = "Flask of Supreme Power", icon = itemIcon(13512), exp = t + 3600 + i * 400 }
        elseif i % 3 == 1 then row.elixirs = { { name = "Elixir of the Mongoose", icon = itemIcon(13452), exp = t + 900 + i * 120 } } end
        for j, b in ipairs(RC.BUFFS) do
            if (i + j) % 5 ~= 0 then row.buffs[b.key] = { name = L[b.label], icon = spellIcon(b.icon), exp = t + 1200 + j * 300 } end
        end
        st.rows[key] = row
        if i % 5 ~= 2 then
            st.rk[key] = { d = 100 - (i * 9) % 85, dl = 100 - (i * 13) % 95, w = (i % 3 == 0) and 0 or 600 + i * 120,
                cf = i % 4, cp = (i * 3) % 17, at = t, v = i == 6 and "1.0.9" or st.newest }
        end
    end
    RC.state = st
    RC.Show()
    ns.Print(L.TEST_TAG .. " " .. L.RK_TEST_NOTE)
    -- the raid analysis board of cooldowns not ready, as at a real check
    if ns.Analysis and ns.Analysis.TestBoard then ns.Safe(ns.Analysis.TestBoard) end
end

-- one test second: some sample players answer
function RC.TestStep()
    local st = RC.state
    if not st or not st.test or not st.active then return end
    local left = (st.endsAt or now()) - now()
    if left <= 0 then RC.Finish(); return end
    local i = 0
    for _, s in ipairs(SAMPLE) do
        local row = st.rows[s[1]:lower()]
        i = i + 1
        if row and row.status == "waiting" and (math.floor(left) + i) % 7 == 0 and i ~= 8 then
            row.status = (i == 6) and "notready" or "ready"
        end
    end
end

---------------------------------------------------------------------------
-- Page: the last check and the settings
---------------------------------------------------------------------------
UI.AddPage("readycheck", L.PAGE_READYCHECK, 47, function(root, p)
    page = p
    local content, tabs = UI.PageWithSettings(root, p, L.RK_TAB, function(form)
        -- (no preview band any more, 12-16: Test and Open sit with the window buttons)
        local s = form:Section(L.RK_SECTION)
        s:Segment(L.RK_OPT_SHOW, { { value = "lead", text = L.RK_SHOW_LEAD }, { value = "always", text = L.RK_SHOW_ALWAYS },
            { value = "never", text = L.RK_SHOW_NEVER } }, function() return RC.Settings().show end,
            function(v) RC.Settings().show = v end, { tip = L.RK_OPT_SHOW_TIP, width = 300 })
        s:Toggle(L.RK_OPT_AUTOCLOSE, function() return RC.Settings().autoClose end, function(v) RC.Settings().autoClose = v end,
            { tip = L.RK_OPT_AUTOCLOSE_TIP })
        s:Slider(L.RK_OPT_DELAY, 3, 60, 1, function() return RC.Settings().closeDelay end, function(v) RC.Settings().closeDelay = v end,
            { fmt = function(v) return L.RK_SECONDS:format(v) end })
        s:Buttons({
            { L.RK_TEST, function() RC.Test() end, icon = "sparkles", width = 150 },
            { L.RK_OPEN, function() RC.Open() end, icon = "eye", width = 150 },
            { L.RK_RESET_POS, function()
                if win then UI.ResetWindowPosition(win, "readyCheck", { "CENTER", "CENTER", 0, 120 }) end
            end, width = 150, icon = "rotate-ccw" },
        })
        s:Note(L.RK_NOTE)
        -- the look of the window: its own card (design 3)
        s = form:Section(L.RK_SEC_LOOK)
        s:Slider(L.RK_OPT_SCALE, 0.6, 1.6, 0.05, function() return RC.Settings().scale end, function(v)
            RC.Settings().scale = v
            applyScale()
            if win then win.scale:Refresh() end
        end, { fmt = function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end })
        -- texts of the window: names, "x/y ready" and the countdown
        local function redraw() styleHeader(); draw() end
        local function colorGet(key, role)
            return function()
                local c = RC.Settings()[key]
                if type(c) == "table" then return c[1], c[2], c[3], nil, c.m end
                -- unset follows the theme: the accent shows as "accent colour" (not as an own colour)
                local r, g, b = Theme.Color(role)
                return r, g, b, nil, role == "accent" and "accent" or nil
            end
        end
        local function colorSet(key) return function(r, g, b, _, m) RC.Settings()[key] = UI.ColorTable(r, g, b, nil, m); redraw() end end
        local Q = ns.QoLKit
        s:Toggle(L.RK_OPT_NAME_CLASS, function() return RC.Settings().nameClass ~= false end,
            function(v) RC.Settings().nameClass = v; redraw() end,
            { tip = L.RK_OPT_NAME_CLASS_TIP, more = Q.TextOptions(RC.Settings, "name", nil, redraw, true,
                { noOutline = true, color = { Theme.Color("text") } }), moreTitle = L.RK_OPT_NAME_TEXT })
        s:Color(L.RK_OPT_COUNT, colorGet("countColor", "text"), colorSet("countColor"),
            { more = Q.TextOptions(RC.Settings, "count", nil, redraw, false, { noColor = true }), moreTitle = L.RK_OPT_COUNT })
        s:Color(L.RK_OPT_CLOCK, colorGet("clockColor", "accent"), colorSet("clockColor"),
            { tip = L.RK_OPT_CLOCK_TIP, more = Q.TextOptions(RC.Settings, "clock", nil, redraw, false, { noColor = true }), moreTitle = L.RK_OPT_CLOCK })
    end)
    local open = UI.Button(content, L.RK_OPEN, 160, 26, function() RC.Open() end, "eye")
    open:SetPoint("TOPLEFT", 0, -2)
    local test = UI.Button(content, L.RK_TEST, 100, 26, function() RC.Test() end, "sparkles")
    test:SetPoint("LEFT", open, "RIGHT", 8, 0)
    p.info = UI.Text(content, 12, "textDim")
    p.info:SetPoint("LEFT", test, "RIGHT", 14, 0)
    local list = makeList(content)
    list:SetPoint("TOPLEFT", 0, -36)
    list:SetPoint("BOTTOMRIGHT")
    p.Search = function(text) p.query = text; draw(); return list:ShowFirstHit(text) end
    p.OnShow = function() draw() end
    tabs.Finish()
end, { section = "raid", icon = "check", module = "readycheck" })
