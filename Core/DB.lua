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
            stats = true, features = true, councilOnlyMembers = false },
        craft = { answer = true, prefix = "!lg" },
        community = {},
        lcAutoPass = true,
        enchantSlots = { [2] = true, [1] = true, [3] = true, [15] = true, [5] = true, [9] = true, [10] = true, [7] = true,
            [8] = true, [16] = true, [17] = true },
        cd = {
            enabled = true, locked = true, showSolo = false, observe = true, clickWhisper = true, preview = false,
            clickLeft = "whisper", clickShift = "call", clickRight = "none", onlyReady = false,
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
    -- 1.0.84 (Ben): the fail-pull vote after a wipe is off by default (once for everyone)
    if not st.failVoteOff then st.failVoteOff = true; st.community = st.community or {}; st.community.failVote = false end
    if not st.cd.clickMigrated then
        st.cd.clickMigrated = true
        if st.cd.clickWhisper == false then st.cd.clickLeft = "none" end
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
    if fresh then Database.AllOff() end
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
        if sw then pcall(sw.set, false) else st.modules[m.key] = false end
    end
    st.toasts = false
    st.craft.answer = false
    st.tooltips.unit, st.tooltips.crafters = false, false
end

function Database.Settings() return ns.db.settings end

-- Module switches (Modules page, setup step 1): settings.modules[key], on
-- unless switched off. A module that keeps its switch in its own settings
-- registers get/set here (Database.MODULE_SWITCH[key]), so every place reads
-- and writes the same value.
-- A module that only works through another one (MODULE_NEEDS) counts as off
-- while that one is off; switching it on switches that one on too.
Database.MODULE_SWITCH = {}
Database.MODULE_NEEDS = { greet = "quickbar" }   -- greetings wait as quick action lines
function Database.ModuleOn(key)
    local need = Database.MODULE_NEEDS[key]
    if need and not Database.ModuleOn(need) then return false end
    local sw = Database.MODULE_SWITCH[key]
    if sw then return sw.get() and true or false end
    return not (ns.db and ns.db.settings.modules[key] == false)
end
function Database.SetModule(key, on)
    on = on and true or false
    local need = Database.MODULE_NEEDS[key]
    if on and need and not Database.ModuleOn(need) then Database.SetModule(need, true) end
    local sw = Database.MODULE_SWITCH[key]
    if sw then sw.set(on) else ns.db.settings.modules[key] = on end
    if ns.Window and ns.Window.BuildNav then ns.Window.BuildNav() end
    ns.Fire("LG_COOLDOWNS")
    ns.Fire("LG_MODULES")
end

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
