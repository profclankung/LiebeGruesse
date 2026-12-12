-- Guild roster cache
local _, ns = ...
local Guild = {}
ns.Guild = Guild

Guild.members = {}   -- [key] = { key, name, rank, rankIndex, level, class, online, zone, note, officerNote }
Guild.order = {}
Guild.ranks = {}     -- [rankIndex] = name (0 = guild master)

function Guild.Request()
    if not IsInGuild() then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then ns.Call(C_GuildInfo.GuildRoster)
    elseif GuildRoster then ns.Call(GuildRoster) end
end

local function readRanks()
    wipe(Guild.ranks)
    local count = ns.Call(GuildControlGetNumRanks)
    if type(count) == "number" then
        for i = 1, count do
            Guild.ranks[i - 1] = ns.Call(GuildControlGetRankName, i) or ("Rank " .. i)
        end
    end
end

function Guild.Scan()
    if not IsInGuild() then
        wipe(Guild.members); wipe(Guild.order)
        return
    end
    local total = ns.Call(GetNumGuildMembers) or 0
    if total == 0 then return end
    local seen = {}
    wipe(Guild.order)
    for i = 1, total do
        local name, rank, rankIndex, level, _, zone, note, officerNote, online, _, classFile =
            ns.Call(GetGuildRosterInfo, i)
        local key = name and ns.Names.Key(name)
        if key then
            local m = Guild.members[key] or {}
            m.key, m.name, m.index = key, name, i
            m.rank, m.rankIndex, m.level, m.class = rank, rankIndex, level, classFile
            m.online, m.zone, m.note, m.officerNote = online and true or false, zone, note, officerNote
            if not m.online then
                local y, mo, d, h = ns.Call(GetGuildRosterLastOnline, i)
                if y then m.offlineHours = (((y * 12 + mo) * 30 + d) * 24) + h else m.offlineHours = nil end
            else
                m.offlineHours = 0
            end
            Guild.members[key] = m
            seen[key] = true
            Guild.order[#Guild.order + 1] = key
        end
    end
    for key in pairs(Guild.members) do
        if not seen[key] then Guild.members[key] = nil end
    end
    Guild.byFirst = nil
    readRanks()
    -- listeners (roster page, feed, crafts …) run in their own script run: a big
    -- roster scan plus every refresh in one run hit the client's script time limit
    ns.After(0, function() ns.Fire("LG_ROSTER") end)
end

-- first name -> { keys } of the roster (built on demand, reset by every scan)
local function byFirst()
    local idx = Guild.byFirst
    if idx and idx.n == Guild.byFirstN then return idx.map end
    local map, n = {}, 0
    for k in pairs(Guild.members) do
        n = n + 1
        local f = k:match("^(%S+)")
        if f then map[f] = map[f] or {}; table.insert(map[f], k) end
    end
    Guild.byFirst, Guild.byFirstN = { map = map, n = n }, n
    return map
end

-- Finds a roster entry by key, tolerating a missing surname on either side.
-- Misses (players who left, strangers) only look at the same first name.
function Guild.Find(key)
    if not key then return nil end
    local m = Guild.members[key]
    if m then return m end
    local f = type(key) == "string" and key:match("^(%S+)")
    if not f then return nil end
    -- a plain count keeps the index honest when entries are added outside a scan
    local n = 0
    for _ in pairs(Guild.members) do n = n + 1 end
    Guild.byFirstN = n
    for _, k in ipairs(byFirst()[f] or {}) do
        local entry = Guild.members[k]
        if entry and ns.Names.Same(k, key) then return entry end
    end
end

function Guild.IsMember(key) return Guild.Find(key) ~= nil end

-- Officer ranks: set by the guild master for the whole guild (Admin page,
-- synced with "GS"); without a setting rank 0 (guild master) and 1.
-- The guild master's rank always counts.
Guild.DEFAULT_OFFICER_RANKS = { [0] = true, [1] = true }
function Guild.OfficerRanks()
    local rules = ns.Database and ns.db and ns.Database.Guild().rules
    local set = rules and rules.ranks
    if type(set) ~= "table" then return Guild.DEFAULT_OFFICER_RANKS end
    return set
end

function Guild.IsOfficerRank(index)
    if type(index) ~= "number" then return false end
    return index == 0 or Guild.OfficerRanks()[index] == true
end

-- our own rank comes from the game directly
function Guild.RankIndexOf(key)
    if not key then return nil end
    if ns.Names.Same(key, ns.Names.Me()) then return Guild.MyRankIndex() end
    local g = Guild.Find(key)
    return g and g.rankIndex
end

function Guild.IsOfficer(key)
    return Guild.IsOfficerRank(Guild.RankIndexOf(key))
end

function Guild.IsGuildMaster(key)
    return Guild.RankIndexOf(key) == 0
end

-- key of the guild master (from the roster), or nil
function Guild.MasterKey()
    if Guild.MyRankIndex() == 0 then return ns.Names.Me() end
    for key, m in pairs(Guild.members) do
        if m.rankIndex == 0 then return key end
    end
end

function Guild.MyRankIndex()
    local _, _, index = ns.Call(GetGuildInfo, "player")
    return index
end

ns.On("GUILD_ROSTER_UPDATE", function() ns.Debounce("guild-scan", 1, Guild.Scan) end)
ns.On("PLAYER_GUILD_UPDATE", function() ns.Debounce("guild-req", 2, Guild.Request) end)
ns.On("LG_READY", function()
    Guild.Request()
    -- every minute; one skipped in a fight is made up right after it
    -- (dungeons: otherwise level-ups of players without the addon waited for minutes)
    ns.NewTicker("Guild.lua:148", 60, function()
        if ns.InCombat() then Guild.missed = true else Guild.Request() end
    end)
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if not Guild.missed then return end
    Guild.missed = nil
    ns.After(2, function() if not ns.InCombat() then Guild.Request() end end)
end)
