-- Role presets: Tank, Healer, DPS and Raid lead switch on what helps the role –
-- cooldown displays (with a bar of their own), active buffs, healer mana,
-- texts, raid debuffs, time to kill, raid menu – and set where they show.
--
-- A preset is a start, not a mode: everything can be changed afterwards.
--   * the whole setup is backed up first (Profiles.FullBackup)
--   * an element you moved keeps its place, the look is never touched
--   * your own displays stay; the preset's own bar ("presetBar", for raid
--     lead also "presetCC") is replaced when the preset changes, at its place
--   * visibility you set by hand stays (Visibility.Own)
-- Parts of switched-off modules are applied after the reload that switches
-- them on (settings().preset.pending).
local _, ns = ...
local L = ns.L

local Pre = {}
ns.Presets = Pre

Pre.ORDER = { "tank", "healer", "dps", "lead" }
Pre.ICON = { tank = "shield", healer = "plus", dps = "swords", lead = "crown" }

function Pre.Settings()
    local st = ns.Database.Settings()
    if type(st.preset) ~= "table" then st.preset = {} end
    local s = st.preset
    if s.suggest == nil then s.suggest = true end
    if s.classExtras == nil then s.classExtras = true end
    if s.groupSize == nil then s.groupSize = true end
    return s
end

local function myClass() local _, c = ns.Call(UnitClass, "player"); return c end

-- the role of the talents (the tree with the most points), as a preset key
local TREE = {
    WARRIOR = { "dps", "dps", "tank" }, PALADIN = { "healer", "tank", "dps" }, HUNTER = { "dps", "dps", "dps" },
    ROGUE = { "dps", "dps", "dps" }, PRIEST = { "healer", "healer", "dps" }, SHAMAN = { "dps", "dps", "healer" },
    MAGE = { "dps", "dps", "dps" }, WARLOCK = { "dps", "dps", "dps" }, DRUID = { "dps", "tank", "healer" },
}
function Pre.TalentRole()
    local m = ns.Database.Member and ns.Database.Member(ns.Names.Me())
    local best, points = nil, 0
    for i, p in ipairs({ strsplit("/", m and m.tp or "") }) do
        local n = tonumber(p) or 0
        if n > points then best, points = i, n end
    end
    local t = TREE[myClass() or ""]
    return best and t and t[best] or nil
end

---------------------------------------------------------------------------
-- The preset bars (spell ids of Spells.lua; ids the game lacks are skipped)
---------------------------------------------------------------------------
local BARS = {
    tank = { name = "PRE_BAR_TANK", cols = {
        { "PRE_COL_TAUNTS", { 1161, 5209, 355, 6795, 694 } },
        { "PRE_COL_DEF", { 871, 12975, 22812, 22842, 1311015 } },
        { "PRE_COL_EXT", { 1022, 6940, 633 } } } },
    healer = { name = "PRE_BAR_HEALER", cols = {
        { "PRE_COL_MANA", { 29166, 16190, 10060 } },
        { "PRE_COL_SAVES", { 740, 20484, 20707, 633, 19752, 17116, 16188, 14751, 20216 } },
        { "PRE_COL_TANKS", { 1161, 5209, 871, 12975 } } } },
    lead = { name = "PRE_BAR_LEAD", cols = {
        { "PRE_COL_BREZ", { 20484, 20707, 19752, 20608 } },
        { "PRE_COL_RAIDSAVES", { 740, 633, 1022, 6940, 1044, 6346, 10060 } } } },
    dps = { name = "PRE_BAR_MINE", mine = true },
}
Pre.BARS = BARS
local OWN_MANA = { SHAMAN = 16190, DRUID = 29166, PRIEST = 10060 }

local function cdSettings()
    local st = ns.Database.Settings()
    if type(st.cd) ~= "table" then return nil end
    local cd = st.cd
    cd.displays = cd.displays or {}
    cd.pos = cd.pos or {}
    cd.spells = cd.spells or {}
    return cd
end
local function dropPlaces(cd, key)
    for id, o in pairs(cd.spells) do
        if type(o) == "table" and o.places then
            o.places[key] = nil
            if not next(o.places) then o.places = nil end
            if not next(o) then cd.spells[id] = nil end
        end
    end
end
-- takes a preset display away (its saved place stays for the next preset)
local function dropDisplay(key)
    local cd = cdSettings()
    if not cd then return end
    cd.displays[key] = nil
    dropPlaces(cd, key)
end

-- writes the preset's bar into display "key", keeping the look and place of
-- the one there before
local function makeBar(key, def, presetKey, style)
    local cd = cdSettings()
    local S = ns.CooldownSpells
    if not (cd and S and S.byId) then return end
    local old = cd.displays[key]
    local d = {}
    if type(old) == "table" then
        for k, v in pairs(old) do d[k] = ns.Profiles.Copy(v) end
    else
        d = { players = "", width = 150, height = 18, fontSize = 11 }
        for k, v in pairs(style or {}) do d[k] = ns.Profiles.Copy(v) end
    end
    d.name = L[def.name] or def.name
    d.order, d.template, d.templates = 10, "empty", nil
    d.preset = presetKey
    d.enabled = true
    d.onlyMe, d.mySubgroup = def.mine and true or false, false
    d.colNames, d.boardCols = nil, nil
    cd.displays[key] = d
    dropPlaces(cd, key)
    local cols = def.cols
    if def.mine then
        local mine, class = {}, myClass()
        for _, spell in ipairs(S.list or {}) do
            if spell.class == class and spell.cat ~= "custom" then mine[#mine + 1] = spell.id end
        end
        cols = { { nil, mine } }
    elseif def.pick then
        local ids = {}
        for _, spell in ipairs(S.list or {}) do if def.pick(spell) then ids[#ids + 1] = spell.id end end
        cols = { { nil, ids } }
    end
    local placed = {}
    for col, c in ipairs(cols) do
        local ids = c[2]
        -- class extras: the healer's own mana cooldown first
        if presetKey == "healer" and col == 1 and Pre.Settings().classExtras then
            local own = OWN_MANA[myClass() or ""]
            if own then
                local sorted = { own }
                for _, id in ipairs(ids) do if id ~= own then sorted[#sorted + 1] = id end end
                ids = sorted
            end
        end
        local row = 0
        for _, id in ipairs(ids) do
            local spell = S.byId[id]
            if spell and not placed[spell] then
                placed[spell] = true
                row = row + 1
                S.SetPlace(spell, key, col, row)
            end
        end
        if #cols > 1 and c[1] then
            d.colNames = d.colNames or {}
            d.colNames[col] = L[c[1]] or c[1]
        end
    end
    if #cols > 1 then d.boardCols = #cols end
    if ns.CooldownBars and ns.CooldownBars.Display then ns.CooldownBars.Display(key) end
end

local CC_STYLE = { mode = "icons", iconsPerRow = 6, iconWidth = 28, iconHeight = 28, showNames = false, byPlayer = true,
    spacing = 2, iconBorder = "black", iconDimCd = true }

---------------------------------------------------------------------------
-- What each preset sets. Values: true = on, false = off, nil = left as it is.
-- vis = { solo, party, raid, combat }
---------------------------------------------------------------------------
local GR = { false, true, true, "any" }        -- group + raid
local RAID = { false, false, true, "any" }     -- raid only
local ALL = { true, true, true, "any" }

local DEFS = {
    tank = {
        modules = { "cooldowns", "qol" },
        cd = { raid = { true, RAID }, kick = { true, GR, mySubgroup = true }, party = true, buffs = { true, GR } },
        bar = "tank", cc = false,
        qol = { mana = { true, GR }, debuffs = { true, { false, true, true, "combat" } }, rf = "paladin",
            texts = { taunt = true, resist = true, aggro = false, dura = true, shield = false } },
        raidmenu = false,
    },
    healer = {
        modules = { "cooldowns", "qol" },
        cd = { raid = { false }, kick = { false }, party = true, buffs = { true, GR } },
        bar = "healer", cc = false,
        qol = { mana = { true, GR }, texts = { aggro = true, thorns = true, resist = false, dura = true } },
        raidmenu = false,
    },
    dps = {
        modules = { "cooldowns", "qol" },
        cd = { raid = { false }, kick = { false }, party = true, buffs = { true, GR } },
        bar = "dps", barVis = ALL, cc = false,
        qol = { mana = { false }, debuffs = "melee", ttk = { true, { true, true, true, "combat" } },
            texts = { aggro = true, dura = true, shield = true, resist = false, taunt = false } },
        raidmenu = false,
    },
    lead = {
        modules = { "cooldowns", "qol", "blessings", "readycheck" },
        cd = { raid = { true, RAID }, kick = { true, GR, mySubgroup = false }, party = true, buffs = { true, GR } },
        bar = "lead", cc = true,
        qol = { mana = { true, GR }, debuffs = { true, { false, true, true, "combat" } }, ttk = { true, { true, true, true, "combat" } },
            rf = true, texts = { taunt = true, dura = true } },
        raidmenu = true, readycheck = true, overview = true,
    },
}
Pre.DEFS = DEFS

-- the rows "What … sets" on the page and in the preview: { label, state, note }
-- state: "on" | "off" | "new"
Pre.ROWS = {
    tank = { { "PRE_R_RAIDCD", "on", "PRE_N_RAIDONLY" }, { "PRE_R_KICK", "on", "PRE_N_MYGROUP" }, { "PRE_R_BUFFS", "on", "PRE_N_GROUPRAID" },
        { "PRE_R_MANA", "on", "PRE_N_GROUPRAID" }, { "PRE_R_BAR_TANK", "new", "PRE_N_BAR_TANK" }, { "PRE_R_PARTY", "on", "PRE_N_5MAN" },
        { "PRE_R_RF", "on", "PRE_N_PALADINS" }, { "PRE_R_TX_TAUNT", "on" }, { "PRE_R_TX_AGGRO", "off" },
        { "PRE_R_DEBUFFS", "on", "PRE_N_DEBUFFS" }, { "PRE_R_TX_DURA", "on" }, { "PRE_R_RAIDMENU", "off" } },
    healer = { { "PRE_R_RAIDCD", "off", "PRE_N_HEALERBAR" }, { "PRE_R_KICK", "off" }, { "PRE_R_BUFFS", "on", "PRE_N_GROUPRAID" },
        { "PRE_R_MANA", "on", "PRE_N_GROUPRAID" }, { "PRE_R_BAR_HEALER", "new", "PRE_N_BAR_HEALER" }, { "PRE_R_PARTY", "on", "PRE_N_5MAN" },
        { "PRE_R_OWNMANA", "on", "PRE_N_OWNMANA" }, { "PRE_R_TX_AGGRO", "on" }, { "PRE_R_TX_THORNS", "on", "PRE_N_DRUIDS" },
        { "PRE_R_TX_DURA", "on" }, { "PRE_R_RAIDMENU", "off" } },
    dps = { { "PRE_R_RAIDCD", "off" }, { "PRE_R_KICK", "off" }, { "PRE_R_BUFFS", "on", "PRE_N_GROUPRAID" }, { "PRE_R_MANA", "off" },
        { "PRE_R_BAR_MINE", "new", "PRE_N_SOLO" }, { "PRE_R_PARTY", "on", "PRE_N_5MAN" }, { "PRE_R_TX_AGGRO", "on" },
        { "PRE_R_DEBUFFS", "on", "PRE_N_MELEE" }, { "PRE_R_TTK", "on", "PRE_N_COMBAT" }, { "PRE_R_TX_SHIELD", "on", "PRE_N_SHIELD" },
        { "PRE_R_TX_DURA", "on" }, { "PRE_R_RAIDMENU", "off" } },
    lead = { { "PRE_R_RAIDCD", "on", "PRE_N_RAIDONLY" }, { "PRE_R_KICK", "on", "PRE_N_WHOLERAID" }, { "PRE_R_BUFFS", "on", "PRE_N_GROUPRAID" },
        { "PRE_R_MANA", "on", "PRE_N_GROUPRAID" }, { "PRE_R_BAR_LEAD", "new" }, { "PRE_R_CC", "new", "PRE_N_CC" },
        { "PRE_R_RAIDMENU", "on", "PRE_N_EDGE" }, { "PRE_R_READY", "on" }, { "PRE_R_OVERVIEW", "on" }, { "PRE_R_TX_TAUNT", "on" },
        { "PRE_R_DEBUFFS", "on" }, { "PRE_R_TTK", "on", "PRE_N_COMBAT" }, { "PRE_R_TX_DURA", "on" } },
}

---------------------------------------------------------------------------
-- Applying
---------------------------------------------------------------------------
local function loaded(mod) return ns.Database.ModuleLoaded(mod) end

-- modules the preset needs that are not loaded now (they come with a reload)
function Pre.MissingModules(key)
    local out = {}
    for _, m in ipairs(DEFS[key] and DEFS[key].modules or {}) do
        if not loaded(m) then out[#out + 1] = m end
    end
    return out
end

local function setVis(id, v)
    local V = ns.Visibility
    if not (V and v) then return end
    -- (remembered: "Back to my preset" on the visibility tab sets it again)
    local s = Pre.Settings()
    s.vis = type(s.vis) == "table" and s.vis or {}
    s.vis[id] = { v[1], v[2], v[3], v[4] }
    if V.Own(id) then return end   -- chosen by hand: stays
    V.SetAll(id, v[1], v[2], v[3], v[4], true)
end

-- the cooldown part (the cooldowns module must be loaded)
local function applyCooldowns(key, def)
    local B = ns.CooldownBars
    if not (B and B.Display) then return false end
    local s = Pre.Settings()
    for dk, want in pairs(def.cd) do
        if dk == "buffs" then
            local cd = cdSettings()
            if cd then
                cd.buffs = cd.buffs or {}
                cd.buffs.enabled = want[1]
                if want[1] and s.groupSize then setVis("cdBuffs", want[2]) end
            end
        elseif dk == "party" then
            if s.groupSize then local d = B.Display("party"); if d then d.enabled = true end end
        else
            local d = B.Display(dk)
            if d then
                d.enabled = want[1]
                if want.mySubgroup ~= nil then d.mySubgroup = want.mySubgroup end
                if want[1] and want[2] and s.groupSize then setVis("cd:" .. dk, want[2]) end
            end
        end
    end
    makeBar("presetBar", BARS[def.bar], key)
    setVis("cd:presetBar", def.barVis or GR)
    if def.cc then
        makeBar("presetCC", { name = "PRE_BAR_CC", pick = function(spell) return spell.cat == "cc" end }, key, CC_STYLE)
        setVis("cd:presetCC", RAID)
    else
        dropDisplay("presetCC")
    end
    if B.Layout then ns.Safe(B.Layout) end
    if ns.CooldownBuffs and ns.CooldownBuffs.SettingsChanged then ns.Safe(ns.CooldownBuffs.SettingsChanged) end
    return true
end

-- the quality of life part (the qol module must be loaded)
local function applyQoL(key, def)
    if not (ns.Texts and ns.QoLMana) then return false end
    local q, class = def.qol, myClass()
    local extras = Pre.Settings().classExtras
    local function onOff(mod, want, visId)
        if want == nil or not mod then return end
        if want == "melee" then want = { (class == "WARRIOR" or class == "ROGUE"), { false, true, true, "combat" } } end
        if want == "paladin" then want = { extras and class == "PALADIN" or nil } end
        if want == true then want = { true } end
        if want[1] == nil then return end
        mod.Settings().enabled = want[1]
        if want[1] and want[2] then setVis(visId, want[2]) end
    end
    onOff(ns.QoLMana, q.mana, "qolMana")
    onOff(ns.QoLDebuffs, q.debuffs, "qolDebuffs")
    onOff(ns.QoLTTK, q.ttk, "qolTTK")
    onOff(ns.RF, q.rf, "qolRF")
    if q.texts then
        local T = ns.Texts
        local any = false
        for tk, on in pairs(q.texts) do
            if T.BY_KEY[tk] then T.Get(tk).on = on; any = any or on end
        end
        if any then T.Settings().enabled = true end
    end
    return true
end

local function applyCore(key, def)
    if def.raidmenu ~= nil and ns.RaidMenu then
        local o = ns.RaidMenu.Settings()
        o.enabled = def.raidmenu
        if def.raidmenu then o.style, o.show = "edge", "raid" end
        if ns.RaidMenu.Update then ns.Safe(ns.RaidMenu.Update) end
    end
end

local function applyOptional(key, def)
    local done = true
    if def.readycheck then
        if ns.ReadyCheck and ns.ReadyCheck.Settings then
            local o = ns.ReadyCheck.Settings()
            if o.show == "never" then o.show = "lead" end
        else done = false end
    end
    if def.overview then
        local b = ns.Database.Settings().blessings
        if ns.Blessings and type(b) == "table" then
            if (b.overview or "off") == "off" then b.overview = "lead" end
            if ns.BlessOverview and ns.BlessOverview.Update then ns.Safe(ns.BlessOverview.Update) end
        else done = false end
    end
    return done
end

-- applies what can be applied now; the rest stays pending for after a reload
function Pre.Run()
    local s = Pre.Settings()
    local p = s.pending
    if type(p) ~= "table" then return end
    local def = DEFS[p.key]
    if not def then s.pending = nil; return end
    if ns.InCombat() then ns.AfterCombat("lg-preset-run", Pre.Run); return end
    if not p.core then applyCore(p.key, def); p.core = true end
    if not p.cd and applyCooldowns(p.key, def) then p.cd = true end
    if not p.qol and applyQoL(p.key, def) then p.qol = true end
    if not p.opt and applyOptional(p.key, def) then p.opt = true end
    if p.cd and p.qol and p.opt then s.pending = nil end
    if ns.Profiles and ns.Profiles.Refresh then ns.Safe(ns.Profiles.Refresh) end
    if ns.Visibility then ns.Safe(ns.Visibility.ApplyAll) end
    ns.Fire("LG_PRESET")
end

-- the switch: backup, modules on, everything else (now or after the reload).
-- Call from a click: when modules come on, the reload is asked for first.
function Pre.Apply(key)
    local def = DEFS[key]
    if not def then return false end
    if ns.InCombat() then ns.Print(L.PRE_NOT_IN_COMBAT); return false end
    local missing = Pre.MissingModules(key)
    local work = function()
        ns.Profiles.FullBackup("preset", L.PRE_BEFORE:format(L["PRE_" .. key:upper()]),
            L.PRE_SWITCH_NOTE:format(Pre.Settings().key and L["PRE_" .. Pre.Settings().key:upper()] or L.PRE_NONE, L["PRE_" .. key:upper()]))
        for _, m in ipairs(missing) do ns.Database.SetModule(m, true) end
        local s = Pre.Settings()
        s.key, s.at = key, time and time() or 0
        ns.Database.Char().presetRole = Pre.TalentRole()
        s.pending = { key = key }
        s.vis = {}
        Pre.Run()
        if #missing == 0 then ns.Print(L.PRE_APPLIED:format(L["PRE_" .. key:upper()])) end
    end
    if #missing > 0 then
        ns.Reload(work)   -- (the reload first in the click, then the work)
    else
        work()
    end
    return true
end

-- "Back to my preset": every element the preset placed gets the preset's visibility again
function Pre.ResetVisibility()
    local V = ns.Visibility
    local s = Pre.Settings()
    if not V or type(s.vis) ~= "table" then return end
    for id, v in pairs(s.vis) do V.SetAll(id, v[1], v[2], v[3], v[4], true) end
end

-- after a reload: the parts of the modules that are loaded now
ns.On("PLAYER_LOGIN", function()
    ns.After(2, function()
        if ns.db and type(ns.db.settings.preset) == "table" and ns.db.settings.preset.pending then
            ns.Safe(Pre.Run)
            local p = ns.db.settings.preset
            ns.Print(L.PRE_APPLIED:format(L["PRE_" .. tostring(p.key):upper()] or tostring(p.key)))
        end
    end)
end)

---------------------------------------------------------------------------
-- A suggestion when the role of the talents changes (never switches by itself)
---------------------------------------------------------------------------
-- (the last role is kept per character: switching characters is no respec)
function Pre.CheckRole()
    if not ns.db then return end
    local s, char = Pre.Settings(), ns.Database.Char()
    local role = Pre.TalentRole()
    if not role then return end
    local was = char.presetRole
    char.presetRole = role
    if not s.suggest or was == nil or was == role or s.key == role then return end
    if ns.InCombat() then ns.AfterCombat("lg-preset-role", function() char.presetRole = was; Pre.CheckRole() end); return end
    ns.UI.Toast(L.PRE_ROLE_KICKER, L.PRE_ROLE_TEXT:format(L["PRE_" .. was:upper()], L["PRE_" .. role:upper()]), Pre.ICON[role], {
        kicker = L.PRE_ROLE_KICKER, duration = 30, actionText = L.PRE_ROLE_ACTION,
        action = function() if Pre.ShowPreview then Pre.ShowPreview(role) end end })
end
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do
    ns.On(e, function() ns.Debounce("lg-preset-role", 3, Pre.CheckRole) end)
end
ns.On("PLAYER_ENTERING_WORLD", function()
    ns.After(6, function()
        -- (login, character switch, loading screen: only remember the role – talents
        -- change only through the talent events above)
        if ns.db then
            Pre.Settings().lastRole = nil
            local role = Pre.TalentRole()
            if role then ns.Database.Char().presetRole = role end
        end
    end)
end)
