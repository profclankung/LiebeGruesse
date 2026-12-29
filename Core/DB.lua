-- SavedVariables: account settings, per-character settings, per-guild data
local _, ns = ...
local Database = {}
ns.Database = Database

local DEFAULTS = {
    settings = {
        minimap = { angle = 200, hide = false },
        toasts = true,
        tooltips = { unit = true, crafters = true },
        window = {},
        -- font: Expressway (Barlow when the client has no copy); only the addon's own texts use it
        theme = { preset = "tide", colors = {}, font = "Expressway", weight = "strong", fontScale = 0.95, windowScale = 1, windowAlpha = 1, tone = "warm" },
        modules = { feed = true, community = true, council = true, cooldowns = true, professions = true,
            stats = true, features = true, councilOnlyMembers = true },
        craft = { answer = true, prefix = "!lg" },
        community = {},
        lcAutoPass = true,
        enchantSlots = { [2] = true, [1] = true, [3] = true, [15] = true, [5] = true, [9] = true, [10] = true, [7] = true,
            [8] = true, [16] = true, [17] = true },
        cd = {
            enabled = true, locked = true, showSolo = false, observe = true, clickWhisper = true, preview = false,
            clickLeft = "request", clickShift = "call", clickRight = "none", onlyReady = false,
            displays = {}, spells = {}, custom = {}, pos = {},
        },
    },
    chars = {},
    guilds = {},
}

Database.DEFAULTS = DEFAULTS

local GUILD_DEFAULTS = {
    members = {},   -- [key] = synced profile + inspect data
    feed = {},      -- list of feed entries (newest last)
    lootHistory = {},
    lc = nil,       -- loot council config (see Council.lua)
}

local function fill(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then target[k] = {} end
            fill(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end
Database.Fill = fill

function Database.Init()
    -- a first start (no saved settings yet): everything starts off, the setup
    -- switches on what the player picks – only the cooldown backend runs
    local fresh = type(LiebeGruesseDB) ~= "table" or next(LiebeGruesseDB) == nil
    LiebeGruesseDB = LiebeGruesseDB or {}
    ns.db = fill(LiebeGruesseDB, DEFAULTS)
    ns.db.schema = 1
    ns.Theme.Migrate()
    ns.Theme.Migrate4()
    ns.Theme.Migrate5()
    ns.Theme.Migrate6()
    ns.Theme.Migrate7()
    ns.Theme.Migrate8()
    ns.Theme.Migrate9()
    local st = ns.db.settings
    -- 1.0.82: default font size 95 % (the old default 105 % moves along; own choices stay)
    if not st.theme.font95 then st.theme.font95 = true; if not st.theme.fontScale or math.abs(st.theme.fontScale - 1.05) < 0.001 then st.theme.fontScale = 0.95 end end
    -- 1.0.82: the loot council page is for the guild master, officers and the council
    if not st.lcPageStaffOn then st.lcPageStaffOn = true; st.modules.councilOnlyMembers = true end
    -- 1.0.84 (Ben): everyone sees the loot council page again – history and the shared setup read-only
    if not st.lcPageAllOn then st.lcPageAllOn = true; st.modules.councilOnlyMembers = false end
    -- after 1.5.16 (Ben): only the council (LC rank) and the guild master see it, once for everyone
    if not st.lcPageCouncilOn then st.lcPageCouncilOn = true; st.modules.councilOnlyMembers = true end
    -- 1.0.84 (Ben): the fail-pull vote after a wipe is off by default (once for everyone)
    if not st.failVoteOff then st.failVoteOff = true; st.community = st.community or {}; st.community.failVote = false end
    if not st.cd.clickMigrated then
        st.cd.clickMigrated = true
        if st.cd.clickWhisper == false then st.cd.clickLeft = "none" end
    end
    -- after 1.5.0: a left-click requests the cooldown (a notification on their screen;
    -- players without the addon still get the whisper) – once for everyone
    if not st.cd.requestMigrated then
        st.cd.requestMigrated = true
        if st.cd.clickLeft == "whisper" then st.cd.clickLeft = "request" end
    end
    if not st.neckMigrated then st.neckMigrated = true; st.enchantSlots[2] = true end
    -- 1.0.78: the dungeon page is gone – drop its data (marks, guild chat, posts)
    st.dungeons = nil
    if type(st.modules) == "table" then st.modules.dungeons = nil end
    for _, g in pairs(ns.db.guilds or {}) do
        if type(g) == "table" then g.dungeons, g.dungeonChat = nil, nil end
    end
    for _, c in pairs(ns.db.chars or {}) do
        if type(c) == "table" then c.dungeonPost = nil end
    end
    -- 1.5.1: the partner guild module is gone – drop its settings and data
    st.coguild = nil
    if type(st.modules) == "table" then st.modules.coguild = nil end
    if type(st.tooltips) == "table" then st.tooltips.partner = nil end
    for _, g in pairs(ns.db.guilds or {}) do
        if type(g) == "table" then g.coguild = nil end
    end
    -- (the other profiles are copies of the settings: ns.db.layouts.list)
    local layouts = type(ns.db.layouts) == "table" and type(ns.db.layouts.list) == "table" and ns.db.layouts.list or {}
    for _, p in pairs(layouts) do
        local d = type(p) == "table" and p.data
        if type(d) == "table" and type(d.tooltips) == "table" then d.tooltips.partner = nil end
    end
    if fresh then Database.AllOff(); Database.fresh = true end
    -- each character its own profile (Modules/Profiles.lua), before anything reads the settings
    if ns.Profiles and ns.Profiles.Init then ns.Safe(ns.Profiles.Init) end
    ns.Theme.Load()
end

-- every module and everything that acts by itself off (first start, before the
-- setup). The cooldown backend (tracking, sync) keeps running: it has no switch,
-- only its displays belong to the cooldowns module.
function Database.AllOff()
    local st = ns.db.settings
    st.allOffAt = time and time() or 0
    for _, m in ipairs(ns.MODULE_LIST or {}) do
        local sw = Database.MODULE_SWITCH[m.key]
        if Database.MODULE_REQUIRED[m.key] then -- (always on)
        elseif sw then pcall(sw.set, false) else st.modules[m.key] = false end
    end
    st.toasts = false
    st.craft.answer = false
    st.tooltips.unit, st.tooltips.crafters = false, false
end

function Database.Settings() return ns.db.settings end

-- Module switches (Modules page, setup step 1). Every module is an addon folder of
-- its own (LiebeGruesse_Stats …), like the parts of a UI suite: switched off, the
-- game does not load it at all – no code, no data, no time. A switch changes the
-- folder's state in the game's addon list and needs a reload; until then the
-- module stays loaded but idle (settings.modules[key] = false).
-- settings.modules[key] follows the addon list at every login.
-- A module that keeps its switch in its own settings registers get/set here
-- (Database.MODULE_SWITCH[key]), so every place reads and writes the same value.
-- A module that only works through another one (MODULE_NEEDS) counts as off
-- while that one is off; switching it on switches that one on too.
Database.MODULE_SWITCH = {}
Database.MODULE_NEEDS = { greet = "quickbar" }
-- always on: folders of their own, but without a switch (no switch on the Modules
-- page, in the setup, the guide or the menu); switched off in the addon list, the
-- next login switches them back on and asks for a reload
Database.MODULE_REQUIRED = { council = true, professions = true, analysis = true }
function Database.ModuleRequired(key) return Database.MODULE_REQUIRED[key] == true end   -- greetings wait as quick action lines
Database.MODULE_ADDON = {
    cooldowns = "LiebeGruesse_Cooldowns", council = "LiebeGruesse_Council", blessings = "LiebeGruesse_Blessings",
    readycheck = "LiebeGruesse_ReadyCheck", macros = "LiebeGruesse_Macros", auras = "LiebeGruesse_Auras",
    community = "LiebeGruesse_Community", professions = "LiebeGruesse_Professions", feed = "LiebeGruesse_Feed",
    stats = "LiebeGruesse_Stats", achievements = "LiebeGruesse_Achievements",
    quickbar = "LiebeGruesse_QuickBar", greet = "LiebeGruesse_QuickBar",
    tooltips = "LiebeGruesse_Tooltips", notifylog = "LiebeGruesse_NotifyLog", features = "LiebeGruesse_Features",
    qol = "LiebeGruesse_QoL", analysis = "LiebeGruesse_Analysis",
    -- the debug module only exists in the development build (Core/DevBuild.lua)
    debug = ns.devBuild and "LiebeGruesse_Debug" or nil,
}

local function addonLoaded(name)
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not fn then return true end
    local ok, loaded = pcall(fn, name)
    return ok and loaded and true or false
end
Database.AddonLoaded = addonLoaded

-- the folder of the module is loaded in this session
function Database.ModuleLoaded(key)
    local addon = Database.MODULE_ADDON[key]
    return addon == nil or addonLoaded(addon)
end

-- the folder's state in the game's addon list (from the next reload on);
-- (no character: for all characters, as the switches are for the account)
local function setAddon(addon, on)
    local api = C_AddOns or {}
    local fn = on and (api.EnableAddOn or EnableAddOn) or (api.DisableAddOn or DisableAddOn)
    if fn then pcall(fn, addon) end
end

-- always on (council, professions, analysis): their folders load on demand – the
-- main addon switches them on and loads them itself, right after its own start.
-- Switched off in the addon list, they come anyway: no question, no reload.
function Database.LoadRequired()
    local api = C_AddOns or {}
    local load = api.LoadAddOn or LoadAddOn
    for key in pairs(Database.MODULE_REQUIRED) do
        local addon = Database.MODULE_ADDON[key]
        if addon and not addonLoaded(addon) then
            setAddon(addon, true)
            if load then pcall(load, addon) end
        end
    end
end

-- a reload is needed when a folder's switch differs from what is loaded
function Database.ReloadNeeded()
    for key, addon in pairs(Database.MODULE_ADDON) do
        if key ~= "greet" and Database.ModuleWanted(key) ~= addonLoaded(addon) then return true end
    end
    return false
end

-- the module folders whose switch differs from what is loaded: on, off (keys)
function Database.PendingChanges()
    local on, off = {}, {}
    for key, addon in pairs(Database.MODULE_ADDON) do
        if key ~= "greet" and not Database.MODULE_REQUIRED[key] then
            local want, loaded = Database.ModuleWanted(key), addonLoaded(addon)
            if want and not loaded then on[#on + 1] = key elseif loaded and not want then off[#off + 1] = key end
        end
    end
    table.sort(on); table.sort(off)
    return on, off
end

-- the switch as set (true while switched on but not loaded yet)
function Database.ModuleWanted(key)
    if Database.MODULE_REQUIRED[key] then return true end
    local sw = Database.MODULE_SWITCH[key]
    if sw and Database.ModuleLoaded(key) then return sw.get() and true or false end
    return not (ns.db and ns.db.settings.modules[key] == false)
end

function Database.ModuleOn(key)
    local need = Database.MODULE_NEEDS[key]
    if need and not Database.ModuleOn(need) then return false end
    if not Database.ModuleLoaded(key) then return false end
    if Database.MODULE_REQUIRED[key] then return true end
    local sw = Database.MODULE_SWITCH[key]
    if sw then return sw.get() and true or false end
    return not (ns.db and ns.db.settings.modules[key] == false)
end

function Database.SetModule(key, on)
    on = on and true or false
    if Database.MODULE_REQUIRED[key] and not on then return end
    local need = Database.MODULE_NEEDS[key]
    if on and need and not Database.ModuleOn(need) then Database.SetModule(need, true) end
    local sw = Database.MODULE_SWITCH[key]
    if sw and Database.ModuleLoaded(key) then sw.set(on) end
    ns.db.settings.modules[key] = on
    local addon = Database.MODULE_ADDON[key]
    -- (greetings share the quick actions' folder: only the quick actions switch it)
    if addon and key ~= "greet" then setAddon(addon, on) end
    if ns.Window and ns.Window.BuildNav then ns.Window.BuildNav() end
    ns.Fire("LG_COOLDOWNS")
    ns.Fire("LG_MODULES")
end

-- at login: the switches follow the addon list. Once (1.5): a module switched
-- off before the split is switched off in the addon list too.
ns.On("PLAYER_LOGIN", function()
    local st = ns.db and ns.db.settings
    if not st then return end
    st.modules = st.modules or {}
    -- a first start: the module folders' own switches exist only now
    if Database.fresh then Database.AllOff() end
    for key, addon in pairs(Database.MODULE_ADDON) do
        if Database.MODULE_REQUIRED[key] then
            st.modules[key] = nil
            if not addonLoaded(addon) then Database.LoadRequired() end
            -- (only when it could not be loaded at all, e.g. the folder is missing)
            if not addonLoaded(addon) then
                setAddon(addon, true)
                Database.requiredMissing = Database.requiredMissing or {}
                table.insert(Database.requiredMissing, key)
            end
        elseif key ~= "greet" then
            local loaded = addonLoaded(addon)
            if not st.modulesSplit then
                if loaded and st.modules[key] == false then setAddon(addon, false) end
            else
                st.modules[key] = loaded
            end
        end
    end
    st.modulesSplit = true
    -- a part that is always on was switched off in the addon list: back on, after a reload
    if Database.requiredMissing then
        ns.After(3, function()
            local names = {}
            for _, key in ipairs(Database.requiredMissing) do names[#names + 1] = ns.L["PAGE_" .. key:upper()] or key end
            local text = ns.L.MOD_REQUIRED_TEXT:format(table.concat(names, ", "))
            if ns.UI and ns.UI.Confirm and not InCombatLockdown() then
                ns.UI.ConfirmReload({ title = ns.L.MOD_REQUIRED_TITLE, text = text })
            else
                ns.Print(text)
            end
        end)
    end
end)

function Database.Char()
    local key = ns.Names.Me() or "_"
    ns.db.chars[key] = ns.db.chars[key] or {}
    return ns.db.chars[key]
end

-- Key of the player's guild, or nil when not (yet) known
function Database.GuildKey()
    if not IsInGuild() then return nil end
    local name = ns.Call(GetGuildInfo, "player")
    if type(name) ~= "string" or name == "" then return nil end
    return name:lower()
end

local scratch = fill({}, GUILD_DEFAULTS)
-- Data of the current guild. Before the guild is known a scratch table is
-- returned that is never saved.
function Database.Guild()
    local key = Database.GuildKey()
    if not key then return scratch end
    local g = ns.db.guilds[key]
    if not g then
        g = {}
        ns.db.guilds[key] = g
    end
    return fill(g, GUILD_DEFAULTS)
end

function Database.Member(key, create)
    if not key then return nil end
    local members = Database.Guild().members
    local m = members[key]
    if not m and create then
        m = {}
        members[key] = m
    end
    return m
end

---------------------------------------------------------------------------
-- Module data in the module's own saved file (LiebeGruesse_StatsDB …): a module
-- switched off is not loaded, and neither is its data.
-- paths like "guilds.*.x", "chars.*.x" (* = every guild / character).
-- At the module folder's load its file's values go into ns.db (they win over values
-- still there from before the split), so every part of the addon finds them where
-- it always did; at logout (and reload) they move out of ns.db into the module's file.
---------------------------------------------------------------------------
local own = {}   -- [addon] = { sv = name, paths = { { seg … } } }

function Database.OwnData(addon, sv, paths)
    local list = {}
    for _, p in ipairs(paths) do
        local segs = {}
        for s in p:gmatch("[^%.]+") do segs[#segs + 1] = s end
        list[#list + 1] = segs
    end
    own[addon] = { sv = sv, paths = list }
end

-- walks one path in both trees: fn(ownParent, dbParent, key) at its last part
local function walk(o, d, segs, i, fn, fromDb)
    local seg = segs[i]
    if i == #segs then fn(o, d, seg); return end
    if seg == "*" then
        local keys = {}
        for k, v in pairs(d) do if type(v) == "table" then keys[k] = true end end
        if not fromDb then for k, v in pairs(o) do if type(v) == "table" then keys[k] = true end end end
        for k in pairs(keys) do
            if type(o[k]) ~= "table" then o[k] = {} end
            if type(d[k]) ~= "table" then d[k] = {} end
            walk(o[k], d[k], segs, i + 1, fn, fromDb)
        end
        return
    end
    if type(o[seg]) ~= "table" then o[seg] = {} end
    if type(d[seg]) ~= "table" then
        if fromDb then return end
        d[seg] = {}
    end
    walk(o[seg], d[seg], segs, i + 1, fn, fromDb)
end

local function detach(spec)
    local saved = _G[spec.sv]
    if type(saved) ~= "table" or not ns.db then return end
    for _, segs in ipairs(spec.paths) do
        walk(saved, ns.db, segs, 1, function(o, d, k)
            if d[k] ~= nil then o[k] = d[k]; d[k] = nil end
        end, true)
    end
end

function Database.AttachOwn(addon)
    local spec = own[addon]
    if not spec or spec.attached or not ns.db then return end
    spec.attached = true
    if type(_G[spec.sv]) ~= "table" then _G[spec.sv] = {} end
    local saved = _G[spec.sv]
    for _, segs in ipairs(spec.paths) do
        walk(saved, ns.db, segs, 1, function(o, d, k)
            if o[k] ~= nil then d[k] = o[k] end
        end)
    end
    -- (registered now: after the module's own logout work, which may still write)
    ns.On("PLAYER_LOGOUT", function() detach(spec) end)
end
Database.Detach = function(addon) if own[addon] then detach(own[addon]) end end
