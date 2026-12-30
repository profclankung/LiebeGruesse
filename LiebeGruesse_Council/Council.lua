-- Loot council: configuration, sessions, responses, votes, awards, history
local _, ns = ...
local Council = ns.NewModule("lootcouncil")
ns.Council = Council
local L, Names, Comm, Items = ns.L, ns.Names, ns.Comm, ns.Items

Council.session = nil
Council.pending = {}      -- items queued by the loot master before a session

---------------------------------------------------------------------------
-- Configuration (per guild, editable in game, shareable with the guild)
---------------------------------------------------------------------------
local DEFAULT_RESPONSES = {
    { k = "bis",   t = "BiS",      c = { 0.95, 0.55, 0.15 } },
    { k = "up",    t = "Upgrade",  c = { 0.35, 0.80, 0.35 } },
    { k = "os",    t = "Offspec",  c = { 0.35, 0.65, 0.95 } },
    { k = "pass",  t = "Pass",     c = { 0.50, 0.50, 0.50 } },
}

function Council.Config()
    local gdb = ns.Database.Guild()
    if not gdb.lc then
        gdb.lc = {
            minRank = 1, names = {}, lootMaster = "", quality = 4, timeout = 300,
            announce = true, multiVote = false, selfVote = true, t = 0,
            responses = CopyTable and CopyTable(DEFAULT_RESPONSES) or ns.Serialize.Unpack(ns.Serialize.Pack(DEFAULT_RESPONSES)),
        }
    end
    -- 1.0.81 (Ben): the council may vote for themselves by default – switched on once
    -- for existing setups; a setup shared later (also "off") is kept as it is
    if not gdb.lcSelfVoteOn then
        gdb.lcSelfVoteOn = true
        gdb.lc.selfVote = true
    end
    return Council.Upgrade(gdb.lc)
end

local DEFAULT_REASONS = { en = { "Disenchant", "Guild bank", "Free roll" } }
local EXTRA_COLORS = { { 0.9, 0.3, 0.6 }, { 0.6, 0.4, 0.9 }, { 0.3, 0.8, 0.8 } }

-- Fills fields added after the first version
function Council.Upgrade(cfg)
    if type(cfg.reasons) ~= "table" then
        cfg.reasons = CopyTable and CopyTable(DEFAULT_REASONS.en)
            or { "Disenchant", "Guild bank", "Free roll" }
    end
    if cfg.rolls == nil then cfg.rolls = true end
    if cfg.whispers == nil then cfg.whispers = true end
    -- 2.0: votes hidden until you voted, answer sets per item type, reminders,
    -- the loot-mode question, council notes and the version check
    if cfg.hideVotes == nil then cfg.hideVotes = false end
    -- 1.5.8: everyone who sees the council window sees the votes (hiding them
    -- until your own vote left council members without them) – off once
    if not cfg.votesOpen then cfg.votesOpen = true; cfg.hideVotes = false end
    -- 1.5.8: 5 minutes to answer, buttons BiS · Upgrade · Offspec · Pass (an untouched
    -- old setup moves over once; one changed by hand stays)
    if not cfg.defaults158 then
        cfg.defaults158 = true
        if cfg.timeout == 120 then cfg.timeout = 300 end
        local keys = {}
        for _, r in ipairs(type(cfg.responses) == "table" and cfg.responses or {}) do keys[#keys + 1] = r.k end
        if table.concat(keys, ",") == "bis,up,os,greed,pass" then table.remove(cfg.responses, 4) end
    end
    -- 1.5.8: the loot is announced as raid warning (plain raid chat without
    -- lead or assist) – an untouched setup moves over once
    if not cfg.warn158 then
        cfg.warn158 = true
        if cfg.announceChannel == nil or cfg.announceChannel == "RAID" then cfg.announceChannel = "RAID_WARNING" end
    end
    if type(cfg.sets) ~= "table" then cfg.sets = {} end
    -- 1.5.8: tier tokens answer with the normal buttons (BiS, Upgrade, Offspec, Pass);
    -- the old default set ("Need for set", "Off set", Pass) goes once, an own one stays
    if not cfg.token158 then
        cfg.token158 = true
        local t = cfg.sets.token
        if t == nil then cfg.sets.token = false
        elseif type(t) == "table" and #t == 3 and t[1].k == "tset" and t[2].k == "toff" and t[3].k == "pass" then cfg.sets.token = false end
    end
    if cfg.remind == nil then cfg.remind = 20 end
    -- the loot master's loot goes into the queue by itself (prepared, not started)
    if cfg.autoSession == nil then cfg.autoSession = true end
    if cfg.askMode == nil then cfg.askMode = true end
    if cfg.notes == nil then cfg.notes = true end
    if cfg.versionCheck == nil then cfg.versionCheck = true end
    if cfg.jumpNext == nil then cfg.jumpNext = true end
    return cfg
end

-- an own answer set for tier tokens (made in the settings; none by default)
Council.TOKEN_RESPONSES = {
    { k = "tset",  t = "Need for set", c = { 0.95, 0.55, 0.15 } },
    { k = "toff",  t = "Off set",      c = { 0.35, 0.65, 0.95 } },
    { k = "pass",  t = "Pass",         c = { 0.50, 0.50, 0.50 } },
}
function Council.CopySet(list)
    local out = {}
    for i, r in ipairs(list or {}) do out[i] = { k = r.k, t = r.t, c = { r.c[1], r.c[2], r.c[3] }, note = r.note } end
    return out
end
-- the item types with their own answer buttons (gear = the normal buttons)
Council.ITEM_TYPES = { "gear", "token", "weapon", "set" }

-- the buttons of one item type in a setup: its own set, else the normal buttons
function Council.SetFor(cfg, ty)
    cfg = cfg or Council.Config()
    local own = ty and ty ~= "gear" and type(cfg.sets) == "table" and cfg.sets[ty]
    if type(own) == "table" and #own >= 2 then return own, true end
    return cfg.responses, false
end

-- the editable list of an item type (gear = the normal buttons); own = make it its own set
function Council.EditSet(ty, own)
    local cfg = Council.Config()
    if not ty or ty == "gear" then return cfg.responses end
    if own and not (type(cfg.sets[ty]) == "table" and #cfg.sets[ty] >= 2) then
        cfg.sets[ty] = Council.CopySet(cfg.responses)
        for _, r in ipairs(cfg.sets[ty]) do if r.k ~= "pass" then r.k = ty .. "_" .. r.k end end
    end
    return (Council.SetFor(cfg, ty))
end

-- back to the normal buttons for this type
function Council.DropSet(ty)
    local cfg = Council.Config()
    if not ty or ty == "gear" then return end
    cfg.sets[ty] = false
    Council.ConfigChanged()
end

function Council.AddResponse(ty)
    local list = Council.EditSet(ty, true)
    if #list >= 8 then return end
    local n = #list + 1
    local color = EXTRA_COLORS[(n % #EXTRA_COLORS) + 1]
    table.insert(list, #list, { k = "r" .. ns.Now() .. n, t = L.LC_NEW_BUTTON, c = { color[1], color[2], color[3] } })
    Council.ConfigChanged()
end

function Council.RemoveResponse(index, ty)
    local list = Council.EditSet(ty, true)
    if #list <= 2 or not list[index] then return end
    table.remove(list, index)
    Council.ConfigChanged()
end

-- a button needs a note before the answer goes out
function Council.SetNoteNeeded(index, ty, on)
    local list = Council.EditSet(ty, true)
    if not list[index] then return end
    list[index].note = on and true or nil
    Council.ConfigChanged()
end

-- Every change of the shared setup goes to the whole guild (a few seconds
-- after the last change). Only the guild master, officers and the council
-- may change it (the settings are read-only for everyone else).
function Council.ConfigChanged()
    local cfg = Council.Config()
    cfg.t, cfg.by = ns.Now(), Names.Me()
    ns.Fire("LG_COUNCIL")
    if ns.Admin and ns.Admin.CanEditLC() then
        ns.Debounce("lc-config-push", 3, function() Council.ShareConfig(true) end)
    end
end

-- Is this the guild's loot council rank ("LC", "Loot Council", "Plünderrat")?
local function isCouncilRank(name)
    if type(name) ~= "string" then return false end
    local n = name:lower()
    return n:find("%f[%w]lc%f[%W]") ~= nil or n:find("council", 1, true) ~= nil
        or n:find("lootrat", 1, true) ~= nil or n:find("plünderrat", 1, true) ~= nil
end
-- the council rank of the guild: name (nil: there is none)
local councilRank   -- { name = } while known
ns.On("LG_ROSTER", function() councilRank = nil end)
function Council.CouncilRank()
    if councilRank then return councilRank.name or nil end
    local found, any
    for _, name in pairs(ns.Guild.ranks or {}) do any = true; if isCouncilRank(name) then found = name end end
    if not any then
        for _, m in pairs(ns.Guild.members or {}) do any = true; if isCouncilRank(m.rank) then found = m.rank; break end end
    end
    if any then councilRank = { name = found or false } end
    return found
end
-- who is council by rank: "lc" = the council rank and the guild master (the default as
-- soon as the guild has such a rank), "rank" = cfg.minRank and above
function Council.RankMode(cfg)
    cfg = cfg or Council.Config()
    return cfg.council ~= "rank" and Council.CouncilRank() and "lc" or "rank"
end
-- who sees the council's pages, notes and settings: the council and the guild master
-- (officers too, as long as the council goes by "rank and above")
function Council.IsStaff(key, cfg)
    if not key then return false end
    return Council.IsCouncilMember(key, cfg) or ns.Guild.IsGuildMaster(key)
        or (Council.RankMode(cfg) == "rank" and ns.Guild.IsOfficer(key) == true)
end

-- Is `key` a council member under `cfg`?
function Council.IsCouncilMember(key, cfg)
    cfg = cfg or Council.Config()
    if not key then return false end
    for _, name in ipairs(cfg.names or {}) do
        if Names.Same(Names.Key(name), key) then return true end
    end
    if cfg.lootMaster and cfg.lootMaster ~= "" and Names.Same(Names.Key(cfg.lootMaster), key) then return true end
    local g = ns.Guild.Find(key)
    if Council.RankMode(cfg) == "lc" then
        return ns.Guild.IsGuildMaster(key) or (g ~= nil and isCouncilRank(g.rank))
    end
    return g ~= nil and g.rankIndex ~= nil and g.rankIndex <= (cfg.minRank or 1)
end

-- Who distributes loot: configured loot master, master looter, or raid leader
-- loot method of the group: isMaster, partyID, raidID of the master looter.
-- Unknown values never count as master loot.
local function lootMethod()
    if GetLootMethod then
        local m, p, r = ns.Call(GetLootMethod)
        if m ~= nil then return m == "master", p, r end
    end
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        local m, p, r = ns.Call(C_PartyInfo.GetLootMethod)
        if m == nil then return false end
        local E = Enum and Enum.LootMethod
        local master = E and (E.Masterlooter or E.MasterLooter or E.Master)
        if master == nil then master = 2 end   -- Enum.LootMethod.Masterlooter
        return m == master or m == "master", p, r
    end
    return false
end
Council.LootMethod = lootMethod

-- the group's master looter (as the game says), or nil
local function masterLooterKey()
    local isMaster, partyID, raidID = lootMethod()
    if not isMaster then return nil end
    local unit = (raidID and raidID > 0 and "raid" .. raidID) or (partyID == 0 and "player") or (partyID and "party" .. partyID)
    local name = unit and Names.Unit(unit)
    return name and Names.Key(name) or nil
end

function Council.LootMasterKey()
    local cfg = Council.Config()
    if cfg.lootMaster and cfg.lootMaster ~= "" then
        local key = Names.Key(cfg.lootMaster)
        if ns.UnitForKey(key) then return key end
    end
    local master = masterLooterKey()
    if master then return master end
    for unit, key in ns.GroupUnits() do
        if ns.Call(UnitIsGroupLeader, unit) then return key end
    end
    return Names.Me()
end

-- true only when the group uses master loot and I am the master looter
function Council.IsMasterLooter()
    if not IsInGroup() then return false end
    local isMaster, partyID, raidID = lootMethod()
    if not isMaster then return false end
    local me = Names.Me()
    -- in a raid the roster says directly who is master looter
    if IsInRaid() and GetRaidRosterInfo then
        for i = 1, (GetNumGroupMembers() or 0) do
            local name, _, _, _, _, _, _, _, _, _, isML = ns.Call(GetRaidRosterInfo, i)
            if name and Names.Same(Names.Key(name), me) and type(isML) == "boolean" then return isML end
        end
    end
    if partyID == 0 then return true end
    local unit = (raidID and raidID > 0 and "raid" .. raidID) or (partyID and partyID > 0 and "party" .. partyID)
    local name = unit and Names.Unit(unit)
    return name ~= nil and Names.Same(Names.Key(name), me)
end

function Council.IAmLootMaster()
    if not IsInGroup() then return false end
    return Names.Same(Council.LootMasterKey(), Names.Me())
end

-- who may start a session: the loot master, and in a raid also the leader and
-- the assistants (everybody takes a session from them, see senderMayLead)
function Council.MayStart()
    if not IsInGroup() then return false end
    return Council.IAmLootMaster() or (IsInRaid() and ns.IsGroupLead("player"))
end

function Council.ResponseInfo(key, session)
    local list = (session and session.responses) or Council.Config().responses
    for i, r in ipairs(list) do
        if r.k == key then return r, i end
    end
    -- the buttons of the other item types (tokens, weapons, set pieces)
    local sets = (session and session.sets) or Council.Config().sets
    for _, ty in ipairs(Council.ITEM_TYPES) do
        local own = type(sets) == "table" and sets[ty]
        if type(own) == "table" then
            for i, r in ipairs(own) do if r.k == key then return r, i end end
        end
    end
    if key == "none" then return { k = "none", t = L.LC_NO_RESPONSE, c = { 0.5, 0.5, 0.5 } }, 99 end
    if key == "wait" then return { k = "wait", t = L.LC_WAITING, c = { 0.6, 0.6, 0.6 } }, 98 end
    if key == "autopass" then return { k = key, t = L.LC_AUTOPASSED, c = { 0.45, 0.45, 0.45 } }, 96 end
    local reason = type(key) == "string" and key:match("^reason:(.+)$")
    if reason then return { k = key, t = reason, c = { 0.75, 0.6, 0.9 } }, 95 end
    return { k = key, t = key, c = { 0.7, 0.7, 0.7 } }, 97
end

---------------------------------------------------------------------------
-- Sending helpers
---------------------------------------------------------------------------
local function channel(session)
    session = session or Council.session
    return session and session.test and "LOCAL" or "GROUP"
end

local function send(kind, data, session)
    return Comm.Send(kind, data, channel(session), { priority = "now", loopback = true })
end

---------------------------------------------------------------------------
-- Session state
---------------------------------------------------------------------------
local function newSession(data, test)
    local s = {
        id = data.id, ml = data.ml, items = {}, council = data.council or {}, responses = data.responses or Council.Config().responses,
        timeout = data.timeout or 300, started = data.started or ns.Now(), test = test, multiVote = data.multiVote,
        selfVote = data.selfVote, rolls = data.rolls, cand = {}, votes = {}, mine = {}, receivedAt = GetTime(),
        hideVotes = data.hideVotes, sets = type(data.sets) == "table" and data.sets or nil, view = test and data.view or nil,
        zone = type(data.z) == "string" and data.z or nil, boss = type(data.b) == "string" and data.b or nil,
    }
    -- joined later: the loot master's clock, not the full time
    if tonumber(data.l) then s.receivedAt = GetTime() - s.timeout + tonumber(data.l) end
    for i, item in ipairs(data.items or {}) do
        -- ty: item type (own answer buttons), x: trade time left in seconds when sent
        local left = tonumber(item.x)
        s.items[i] = { s = item.s, awarded = item.awarded, ar = item.ar, ty = item.ty, tradeUntil = left and (GetTime() + left) or nil }
        s.cand[i] = {}
        s.votes[i] = {}
    end
    return s
end

function Council.AmCouncil(session)
    session = session or Council.session
    if not session then return false end
    -- a test seen as a raider: no council window, only the answer popup
    if session.test and session.view == "raider" then return false end
    local me = Names.Me()
    if Names.Same(session.ml, me) then return true end
    for _, key in ipairs(session.council) do
        if Names.Same(key, me) then return true end
    end
    return false
end

function Council.AmML(session)
    session = session or Council.session
    if session and session.test and session.view and session.view ~= "ml" then return false end
    return session ~= nil and Names.Same(session.ml, Names.Me())
end

-- who gives the loot out, as shown (a test seen as raider or council: a simulated loot master)
Council.TEST_ML = "Benny Blaster"
function Council.MLName(s)
    if s and s.test and s.view and s.view ~= "ml" then return Council.TEST_ML end
    return Names.Display(s and s.ml or "")
end

-- the answer buttons of item i (its type's own set, else the session's buttons)
function Council.ItemResponses(s, i)
    local item = s and s.items[i]
    local ty = item and item.ty
    local own = ty and ty ~= "gear" and type(s.sets) == "table" and s.sets[ty]
    if type(own) == "table" and #own >= 2 then return own end
    return s and s.responses or Council.Config().responses
end

-- the trade time left of item i in seconds (nil when unknown)
function Council.TradeLeft(s, i)
    local item = s and s.items[i]
    if not item or not item.tradeUntil then return nil end
    return math.max(0, item.tradeUntil - GetTime())
end

-- the items of a session in the order of their trade time (least first; unknown last)
function Council.ItemOrder(s)
    local order = {}
    for i in ipairs(s and s.items or {}) do order[#order + 1] = i end
    table.sort(order, function(a, b)
        local ia, ib = s.items[a], s.items[b]
        if (ia.awarded ~= nil) ~= (ib.awarded ~= nil) then return ib.awarded ~= nil end
        local ta, tb = ia.tradeUntil or 1e12, ib.tradeUntil or 1e12
        if ta ~= tb then return ta < tb end
        return a < b
    end)
    return order
end

-- the next item nobody got yet after item i (in trade-time order), or nil
function Council.NextOpen(s, i)
    for _, k in ipairs(Council.ItemOrder(s)) do
        if k ~= i and not s.items[k].awarded then return k end
    end
end

-- the session as sent to the group (start, re-announce, late join)
local function sessionData(s, extra)
    local items = {}
    for i, item in ipairs(s.items) do
        local left = Council.TradeLeft(s, i)
        items[i] = { s = item.s, awarded = item.awarded, ar = item.ar, ty = item.ty, x = left and math.floor(left) or nil }
    end
    local d = { id = s.id, ml = s.ml, items = items, council = s.council, responses = s.responses, timeout = s.timeout,
        started = s.started, multiVote = s.multiVote, selfVote = s.selfVote, rolls = s.rolls, hideVotes = s.hideVotes, sets = s.sets }
    for k, v in pairs(extra or {}) do d[k] = v end
    return d
end
Council.SessionData = sessionData

local function changed()
    ns.Fire("LG_COUNCIL")
end

-- the last session (ended or a test) put away: the window and the queue forget it
function Council.DropSession()
    local s = Council.session
    if not s or not (s.ended or s.test) then return false end
    Council.session = nil
    changed()
    return true
end

-- Starts a session with the given item strings/links (loot master only).
-- opts (tests): view = "raider" | "council" | "ml", council = extra council keys
function Council.Start(itemList, test, opts)
    opts = opts or {}
    if Council.session and not Council.session.ended then
        ns.Print(L.LC_ALREADY_RUNNING)
        return
    end
    if not test then
        if not IsInGroup() then ns.Print(L.NOT_IN_GROUP); return end
        if not Council.MayStart() then ns.Print(L.LC_NOT_ML); return end
        -- raid warning set, but no lead or assist: it would only reach raid chat
        if Council.Config().announceChannel == "RAID_WARNING" and IsInRaid()
            and not (ns.Call(UnitIsGroupLeader, "player") or ns.Call(UnitIsGroupAssistant, "player")) then
            ns.Print(L.LC_RW_NO_ASSIST)
            if ns.UI and ns.UI.Toast then ns.UI.Toast(L.LC_RW_NO_ASSIST_TITLE, L.LC_RW_NO_ASSIST) end
        end
    end
    -- each item with its type (own answer buttons) and its trade time left
    local holdings = (not test and ns.CouncilTrade) and ns.CouncilTrade.Holdings(true) or {}
    local used = {}
    local items = {}
    for k, item in ipairs(itemList) do
        local s = Items.String(item) or item
        if s then
            local x
            for hi, h in ipairs(holdings) do
                if not used[hi] and (h.s == s or (h.id or Items.ID(h.s)) == Items.ID(s)) then
                    used[hi] = true
                    x = math.floor(math.max(0, h.expires - GetTime()))
                    break
                end
            end
            if test and opts.left then x = opts.left[k] end
            items[#items + 1] = { s = s, ty = Council.ItemType(s), x = x }
        end
    end
    if #items == 0 then ns.Print(L.LC_NO_ITEMS); return end
    local cfg = Council.Config()
    local council = {}
    local me = Names.Me()
    if test then
        council[1] = me
        for _, key in ipairs(opts.council or {}) do council[#council + 1] = key end
    else
        for _, key in ns.GroupUnits() do
            if Council.IsCouncilMember(key, cfg) then council[#council + 1] = key end
        end
        local found = false
        for _, key in ipairs(council) do if Names.Same(key, me) then found = true end end
        if not found then council[#council + 1] = me end
    end
    local zone, kind = ns.Call(GetInstanceInfo)
    if kind ~= "raid" and kind ~= "party" then zone = nil end
    local data = {
        id = me .. ":" .. ns.Now(), ml = me, items = items, council = council, responses = cfg.responses,
        timeout = opts.timeout or cfg.timeout, started = ns.Now(), multiVote = cfg.multiVote, selfVote = cfg.selfVote, rolls = cfg.rolls,
        hideVotes = cfg.hideVotes, sets = Council.SessionSets(cfg), view = test and opts.view or nil,
        -- where and after which boss (the website export)
        z = zone, b = Council.LastBoss(),
    }
    if not test then wipe(Council.pending) end
    send("LS", { s = data }, { test = test })
    return data
end

-- More items for the running session (later loot of the evening): the loot master
-- sends them, every client appends them; the session ends only by hand
function Council.AddItems(itemList)
    local s = Council.session
    if not s or s.ended or not Council.AmML(s) then return 0 end
    local holdings = (not s.test and ns.CouncilTrade) and ns.CouncilTrade.Holdings(true) or {}
    local items = {}
    for _, item in ipairs(itemList or {}) do
        local str = Items.String(item) or item
        if type(str) == "string" then
            local x
            for _, h in ipairs(holdings) do
                if h.s == str or (h.id or Items.ID(h.s)) == Items.ID(str) then x = math.floor(math.max(0, h.expires - GetTime())); break end
            end
            items[#items + 1] = { s = str, ty = Council.ItemType(str), x = x }
        end
    end
    if #items == 0 then return 0 end
    -- o: how many items were there before – who already has the new ones does not add them twice
    local before = math.max(#s.items, s.sentItems or 0)
    if send("LI", { id = s.id, items = items, o = before, b = Council.LastBoss() }, s) == false then return 0 end
    s.sentItems = before + #items
    return #items
end

function Council.End()
    local s = Council.session
    if not s then return end
    if Council.AmML(s) then send("LE", { id = s.id }, s) end
    s.ended = true
    changed()
    -- the loot master shares this session's awards with the whole guild (also members outside the raid)
    if Council.AmML(s) and not s.test and IsInGuild() then
        local batch = {}
        for _, r in ipairs(ns.Database.Guild().lootHistory) do
            if type(r.id) == "string" and r.id:sub(1, #tostring(s.id) + 1) == tostring(s.id) .. ":" then batch[#batch + 1] = r end
        end
        if #batch > 0 then
            ns.After(3, function() Comm.Send("HB", { list = batch }, "GUILD", { priority = "bulk" }) end)
        end
    end
end

-- the equipment slots an item is compared with: from the item itself (read at
-- once, also when the item is not cached yet), tier tokens by their name
local TOKEN_WORDS = {
    { 1, { "helm", "crown", "circlet", "headpiece", "kopf", "krone", "reif" } },
    { 3, { "pauldron", "mantle", "shoulder", "spaulder", "schulter" } },
    { 5, { "chest", "breastplate", "tunic", "robe", "brust", "robe" } },
    { 10, { "glove", "gauntlet", "handguard", "hand" } },
    { 7, { "legging", "legguard", "leg", "bein", "gamasche", "hose" } },
    { 9, { "bracer", "wrist", "bindings", "armschiene", "handgelenk" } },
    { 6, { "belt", "girdle", "waist", "gürtel", "taille" } },
    { 8, { "boot", "feet", "sabaton", "stiefel", "füße" } },
}
function Council.CompareSlots(itemString)
    local tok = ns.Bis and ns.Bis.Token(itemString)
    if tok then return Items.EQUIP_SLOTS[tok.loc] end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    -- a quest drop: the slot of the reward your spec would take
    if ns.Bis and ns.Bis.Rewards(itemString) then
        local piece = ns.Bis.HasData() and ns.Bis.Piece(itemString, ns.Bis.SpecOf(Names.Me()))
        local loc = piece and select(4, ns.Call(instant, piece))
        return loc and Items.EQUIP_SLOTS[loc] or nil
    end
    local _, _, _, equipLoc = ns.Call(instant, itemString)
    if type(equipLoc) ~= "string" or equipLoc == "" then
        local info = Items.Info(itemString)
        equipLoc = info and info.equipLoc
    end
    if equipLoc and Items.EQUIP_SLOTS[equipLoc] then return Items.EQUIP_SLOTS[equipLoc] end
    if Council.ItemType(itemString) ~= "token" then return nil end
    local info = Items.Info(itemString)
    local name = info and info.name and info.name:lower()
    if not name then return nil end
    for _, entry in ipairs(TOKEN_WORDS) do
        for _, w in ipairs(entry[2]) do
            if name:find(w, 1, true) then return { entry[1] } end
        end
    end
end

-- Our answer for item i
-- again: an answer sent once more (only taken by who does not have it yet); to: only to this player
function Council.Respond(i, response, note, again, to)
    local s = Council.session
    if not s or not s.items[i] or s.ended then return end
    local item = s.items[i]
    -- gear our class can never wear: a pass, whatever was pressed
    if response ~= "pass" and response ~= "none" and response ~= "autopass" and Council.Locked(item.s) then response = "autopass" end
    local equipped = {}
    for _, slot in ipairs(Council.CompareSlots(item.s) or {}) do
        local link = ns.Call(GetInventoryItemLink, "player", slot)
        local str = Items.String(link)
        if str then equipped[#equipped + 1] = str end
    end
    local me = ns.Database.Member(Names.Me())
    local _, class = ns.Call(UnitClass, "player")
    s.mine[i] = response
    s.myNotes = s.myNotes or {}
    s.myNotes[i] = note ~= "" and note or nil
    s.myRolls = s.myRolls or {}
    s.myRolls[i] = s.myRolls[i] or math.random(1, 100)
    local data = { id = s.id, i = i, r = response, n = note ~= "" and note or nil, g = equipped,
        il = me and me.il, c = class, name = Names.Unit("player"), roll = s.myRolls[i], re = again and true or nil }
    if to then Comm.Send("LR", data, "WHISPER", { target = to, priority = "now", expires = 30 }); return end
    send("LR", data, s)
    changed()
end

function Council.Vote(i, candidate, on)
    local s = Council.session
    if not s or s.ended or not Council.AmCouncil(s) then return end
    send("LV", { id = s.id, i = i, c = candidate, on = on and true or false }, s)
end

function Council.Award(i, candidate, reason)
    local s = Council.session
    if not s or not (Council.AmML(s) or (s.test and Names.Same(s.ml, Names.Me()))) then return end
    local cand = s.cand[i] and s.cand[i][candidate]
    local r = reason and ("reason:" .. reason) or (cand and cand.r or "none")
    -- an item already given: the award changes (announced, old trade off, new one planned)
    local ch = s.items[i] and s.items[i].awarded ~= nil or nil
    local left = Council.TradeLeft(s, i)
    send("LA", { id = s.id, i = i, c = candidate, r = r, name = cand and cand.name, ch = ch, tl = left and math.floor(left) or nil }, s)
end
-- the same, said as what it is
function Council.ChangeAward(i, candidate, reason) return Council.Award(i, candidate, reason) end

-- Clears the votes of an item (council can vote again)
function Council.ResetVotes(i)
    local s = Council.session
    if not s or not Council.AmML(s) then return end
    send("LX", { id = s.id, i = i }, s)
end

-- Asked again: the full answer time from now, and items the time ran out on
-- ("no answer") are open again (i = only that item)
local function reopen(s, i)
    s.receivedAt = GetTime()
    for idx, item in ipairs(s.items) do
        if (not i or idx == i) and s.mine[idx] == "none" and not item.awarded then s.mine[idx] = nil end
    end
end
-- opens our answer window when something is still to answer
local function showOpen(s)
    if ns.Database.Settings().modules.council == false or not ns.CouncilPopup then return end
    for idx, item in ipairs(s.items) do
        if not s.mine[idx] and not item.awarded then ns.CouncilPopup.Show(); return end
    end
end

-- how many really answered item i (running out of time is no answer)
function Council.AnswerCount(s, i)
    local n = 0
    for _, c in pairs(s and s.cand[i] or {}) do
        if type(c) ~= "table" or (c.r ~= "none" and c.r ~= "wait") then n = n + 1 end
    end
    return n
end

-- Re-sends the session to the group (for people who missed it)
function Council.Reannounce()
    local s = Council.session
    if not s or s.ended or not Council.AmML(s) then return end
    if s.test then ns.Print(L.TEST_TAG .. " " .. L.LC_REANNOUNCED); return end
    -- everybody's answer window opens again where an answer is missing. Only the session
    -- itself is sent (a few messages): the raiders send their answers once more and the
    -- council its votes – all lists from here were up to 30 messages, one per second
    Comm.Send("LS", { s = sessionData(s), pop = true }, "GROUP", { priority = "now" })
    reopen(s)
    Council.Beat(s, true)
    changed()
    showOpen(s)
    ns.Print(L.LC_REANNOUNCED)
end

-- More time to answer (loot master): everybody's clock goes up; when the time was
-- already over, the answer windows with something open come back
function Council.AddTime(seconds)
    local s = Council.session
    if not s or s.ended or not Council.AmML(s) then return end
    send("LT", { id = s.id, x = seconds or 30 }, s)
end
Comm.Register("LT", function(data, sender)
    local s = Council.session
    local x = tonumber(data.x)
    if not s or s.id ~= data.id or s.ended or not x or x <= 0 or x > 600 or not Names.Same(s.ml, sender) then return end
    local left = s.timeout - (GetTime() - s.receivedAt)
    if left <= 0 then
        reopen(s)
        s.receivedAt = GetTime() - s.timeout + x
    else
        s.receivedAt = s.receivedAt + x
    end
    changed()
    if left <= 0 then showOpen(s) end
end)

---------------------------------------------------------------------------
-- Loot master tools (right-click menu in the council window, like RCLC)
---------------------------------------------------------------------------
local function mlSession()
    local s = Council.session
    if s and not s.ended and Council.AmML(s) then return s end
end

-- Sets a candidate's response (e.g. after a whisper or a misclick)
function Council.ChangeResponse(i, candidate, response, name, class)
    -- the loot master and every council member (not only the loot master)
    local s = Council.session
    if not s or s.ended or not Council.AmCouncil(s) or not s.items[i] then return end
    send("LCR", { id = s.id, i = i, c = candidate, r = response, name = name, cl = class }, s)
end

-- Asks candidates to answer again: one item or all (i = nil), one candidate or everybody (to = nil)
function Council.Reask(i, to)
    local s = mlSession()
    if not s then return end
    send("LN", { id = s.id, i = i, to = to }, s)
    ns.Print(L.LC_REASKED)
end

-- Removes a candidate from consideration (or brings them back)
function Council.SetRemoved(i, candidate, removed)
    local s = mlSession()
    if not s or not s.items[i] then return end
    send("LD", { id = s.id, i = i, c = candidate, on = removed and true or false }, s)
end

-- Gives the item to the loot master to hand out later
function Council.AwardLater(i)
    local s = mlSession()
    if not s then return end
    Council.Award(i, s.ml, L.LC_AWARD_LATER)
end

-- Random rolls 1-100 for every candidate without one
function Council.AddRolls(i)
    local s = mlSession()
    if not s or not s.cand[i] then return end
    local rolls = {}
    for key, c in pairs(s.cand[i]) do if not c.roll then rolls[key] = math.random(1, 100) end end
    send("LRL", { id = s.id, i = i, rolls = rolls }, s)
end

-- Asks candidates to /roll; the results from the chat are recorded
function Council.RequestRoll(i, to)
    local s = mlSession()
    if not s or not s.cand[i] then return end
    s.rollRequests = s.rollRequests or {}
    local wanted = {}
    if to then wanted[to] = true else for key in pairs(s.cand[i]) do wanted[key] = true end end
    s.rollRequests[i] = { keys = wanted, untilTime = GetTime() + 60 }
    send("LRR", { id = s.id, i = i, to = to }, s)
    if not s.test then
        local link = Items.Link(s.items[i].s) or "?"
        local chatType = IsInRaid() and "RAID" or (IsInGroup() and "PARTY" or nil)
        local rollText = ns.Messages.Format("lcRoll", { item = link })
        if chatType and not to then ns.SendChat(rollText, chatType) end
        if to then ns.SendChat(rollText, "WHISPER", (ns.Guild.Find(to) or {}).name or to) end
    end
end

-- Posts the item and the current standings to raid chat
function Council.PostStandings(i)
    local s = Council.session
    if not s or not s.items[i] then return end
    local link = Items.Link(s.items[i].s) or "?"
    local list = {}
    for key, c in pairs(s.cand[i]) do
        local info, order = Council.ResponseInfo(c.r, s)
        if not c.removed and order < 90 and c.r ~= "pass" then list[#list + 1] = { name = Names.Display(c.name or key), t = info.t, o = order } end
    end
    table.sort(list, function(a, b) if a.o ~= b.o then return a.o < b.o end return a.name < b.name end)
    local parts = {}
    for j, e in ipairs(list) do if j <= 8 then parts[#parts + 1] = e.name .. " (" .. e.t .. ")" end end
    local chatType = IsInRaid() and "RAID" or (IsInGroup() and "PARTY" or nil)
    if chatType then ns.SendChat(link .. ": " .. (#parts > 0 and table.concat(parts, ", ") or L.LC_NO_ANSWERS), chatType) end
end

---------------------------------------------------------------------------
-- Can the player use this item? (armor and weapon proficiencies)
---------------------------------------------------------------------------
local ARMOR = { -- highest armor subclass per class: 1 cloth, 2 leather, 3 mail, 4 plate
    WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local RELIC = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
-- (WoW: Forever's own tables, client 1.60.1: druids may learn polearms, rogues one-handed axes)
local WEAPONS = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }, PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }, ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST = { 4, 10, 15, 19 }, SHAMAN = { 0, 1, 4, 5, 10, 13, 15 }, MAGE = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 }, DRUID = { 4, 5, 6, 10, 13, 15 },
}
local weaponSet = {}
for class, list in pairs(WEAPONS) do
    weaponSet[class] = {}
    for _, id in ipairs(list) do weaponSet[class][id] = true end
end

-- the own answer sets a session takes along (only sets with at least two buttons)
function Council.SessionSets(cfg)
    local out
    for _, ty in ipairs(Council.ITEM_TYPES) do
        local own = type(cfg.sets) == "table" and cfg.sets[ty]
        if ty ~= "gear" and type(own) == "table" and #own >= 2 then
            out = out or {}
            out[ty] = own
        end
    end
    return out
end

-- The classes an item is made for ("Classes: Warrior, Rogue" in its tooltip):
-- { WARRIOR = true, ... } or nil when every class may use it. Read once per item.
local classCache = {}
local classByName
local function classTokens()
    if classByName then return classByName end
    classByName = {}
    for token, name in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do classByName[name:lower()] = token end
    for token, name in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do classByName[name:lower()] = token end
    return classByName
end
local scanTip
local function tooltipLines(item)
    local link = Items.Link(item) or item
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local data = ns.Call(C_TooltipInfo.GetHyperlink, link)
        for _, line in ipairs(type(data) == "table" and data.lines or {}) do
            if type(line.leftText) == "string" then out[#out + 1] = line.leftText end
        end
        if #out > 0 then return out end
    end
    if not CreateFrame or not GameTooltip then return out end
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "LiebeGruesseCouncilScan", nil, "GameTooltipTemplate")
        scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    end
    scanTip:ClearLines()
    if not pcall(scanTip.SetHyperlink, scanTip, link) then return out end
    for k = 1, math.min(30, scanTip:NumLines() or 0) do
        local fs = _G["LiebeGruesseCouncilScanTextLeft" .. k]
        local t = fs and fs:GetText()
        if type(t) == "string" then out[#out + 1] = t end
    end
    return out
end
function Council.ItemClasses(item)
    local id = Items.ID(item)
    if not id then return nil end
    if classCache[id] ~= nil then return classCache[id] or nil end
    local fmt = type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"
    local pattern = "^" .. fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
    local lines = tooltipLines(item)
    -- (tier tokens and set pieces: their classes are known, also before the item is loaded)
    local known = ns.Bis and ns.Bis.KnownClasses(id)
    if #lines == 0 then return known end   -- not loaded yet: ask again later
    -- (a tooltip without the item's data has a line too, but no classes: not kept)
    local loaded = Items.Info(item) ~= nil
    local found = false
    for _, text in ipairs(lines) do
        local list = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match(pattern)
        if list then
            found = {}
            local names = classTokens()
            for part in list:gmatch("[^,]+") do
                local token = names[part:gsub("^%s+", ""):gsub("%s+$", ""):lower()]
                if token then found[token] = true end
            end
            if not next(found) then found = false end
            break
        end
    end
    if not found and known then return known end
    if found or loaded then classCache[id] = found end
    return found or nil
end
-- "Warrior, Hunter, Rogue, Priest" (the classes of a token or set piece)
function Council.ClassNames(item)
    local cls = Council.ItemClasses(item)
    if not cls then return nil end
    local out = {}
    for token in pairs(cls) do out[#out + 1] = (LOCALIZED_CLASS_NAMES_MALE or {})[token] or token end
    table.sort(out)
    return table.concat(out, ", ")
end

-- gear (normal buttons), token (tier token), weapon or set (a piece of a class set)
function Council.ItemType(item)
    if ns.Bis and ns.Bis.Token(item) then return "token" end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, _, _, equipLoc, _, classID = ns.Call(instant, item)
    local equippable = type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
    if classID == 2 then return "weapon" end
    local cls = Council.ItemClasses(item)
    -- quest items and other non-gear drops of a boss (tokens, bindings): token buttons
    if not equippable and (cls or classID == 12 or classID == 15) then return "token" end
    if equippable then
        local setID = select(16, ns.Call((C_Item and C_Item.GetItemInfo) or GetItemInfo, item))
        if (tonumber(setID) or 0) > 0 or cls then return "set" end
    end
    return "gear"
end

function Council.CanUse(item, class)
    if not class then class = select(2, ns.Call(UnitClass, "player")) end
    -- tier tokens and set pieces of other classes
    local cls = class and Council.ItemClasses(item)
    if cls and not cls[class] then return false end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, _, _, equipLoc, _, classID, subclassID = ns.Call(instant, item)
    if not classID or not class or not ARMOR[class] then return true end
    if classID == 4 then
        if equipLoc == "INVTYPE_CLOAK" or subclassID == 0 then return true end
        if subclassID == 6 then return SHIELD[class] == true end
        if RELIC[subclassID] then return RELIC[subclassID] == class end
        if subclassID >= 1 and subclassID <= 4 then return subclassID <= ARMOR[class] end
        return true
    elseif classID == 2 then
        if subclassID == 14 or subclassID == 20 then return true end -- misc, fishing poles
        return weaponSet[class][subclassID] == true
    end
    return true
end

-- Armour of a heavier type, shields, relics, tokens and set pieces of other classes:
-- there is no answer but Pass (weapons are only passed, the raider can change that)
function Council.Locked(item, class)
    if Council.CanUse(item, class) then return false end
    local cls = Council.ItemClasses(item)
    class = class or select(2, ns.Call(UnitClass, "player"))
    if cls and not cls[class] then return true end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    return select(6, ns.Call(instant, item)) == 4
end

---------------------------------------------------------------------------
-- Handlers
---------------------------------------------------------------------------
local function senderMayLead(sender, channelName)
    if channelName == "LOCAL" then return true end
    local unit = ns.UnitForKey(sender)
    if not unit then return false end
    if ns.IsGroupLead(unit) then return true end
    if Names.Same(Council.LootMasterKey(), sender) then return true end
    -- the loot master may only be set in his own setup: the game's master looter
    -- and the guild's officers are taken too (else the window never opened)
    local master = masterLooterKey()
    return (master ~= nil and Names.Same(master, sender)) or ns.Guild.IsOfficer(sender) == true
end

Comm.Register("LS", function(data, sender, ch)
    local d = data.s
    if type(d) ~= "table" or type(d.items) ~= "table" or not d.id then return end
    if Council.session and Council.session.id == d.id then
        if data.pop then Council.CatchUp(Council.session, data, sender)
        elseif data.sync then Council.TakeState(Council.session, data, sender) end
        return
    end
    if not senderMayLead(sender, ch) then return end
    -- (a sync somebody else asked for never replaces another running session)
    local cur = Council.session
    if data.sync and cur and not cur.ended and not Names.Same(cur.ml, sender) then return end
    Council.session = newSession(d, ch == "LOCAL")
    Council.session.ml = sender
    Council.session.mlRaw = sender
    changed()
    ns.Fire("LG_COUNCIL_START", Council.session)
    if ch ~= "LOCAL" then
        if Council.AmML(Council.session) then Council.Beat(Council.session, true) end
        -- joined a running session as council: the answers so far
        if data.sync then Council.AskAnswers(Council.session) end
    end
end)

local function current(id)
    local s = Council.session
    if s and s.id == id then return s end
end

-- the loot master re-announced a session we already have: new items, awards and
-- votes taken over; our answers he never got are sent again; the answer window
-- opens when something is still to answer; council members missing answers ask
-- him for the full state (LQ)
function Council.CatchUp(s, data, sender)
    if not s or s.test or not Names.Same(s.ml, sender) then return end
    -- (he only re-announces a running session: ours ended by itself, e.g. the group was gone for a moment)
    s.ended = nil
    reopen(s)
    local d = data.s
    for i, item in ipairs(d.items or {}) do
        if type(item) == "table" and type(item.s) == "string" then
            if not s.items[i] and i <= 80 then
                local left = tonumber(item.x)
                s.items[i] = { s = item.s, ty = item.ty, tradeUntil = left and (GetTime() + left) or nil }
                s.cand[i], s.votes[i] = {}, {}
            end
            if s.items[i] and item.awarded then s.items[i].awarded, s.items[i].ar = item.awarded, item.ar end
        end
    end
    if type(data.votes) == "table" then
        for i, v in pairs(data.votes) do
            i = tonumber(i)
            if i and s.votes[i] and type(v) == "table" then s.votes[i] = v end
        end
    end
    local me, missing = Names.Me(), false
    for i, item in ipairs(s.items) do
        local got = {}
        for _, key in ipairs(type(data.a) == "table" and type(data.a[i]) == "table" and data.a[i] or {}) do
            if type(key) == "string" then got[key] = true end
        end
        local mineThere = false
        for key in pairs(got) do
            if Names.Same(key, me) then mineThere = true end
            if not (s.cand[i] and s.cand[i][key]) then missing = true end
        end
        if not item.awarded then
            if s.mine[i] and not mineThere then Council.Respond(i, s.mine[i], s.myNotes and s.myNotes[i], true) end
        end
    end
    if missing and Council.AmCouncil(s) then Council.AskAnswers(s) end
    if type(data.votes) ~= "table" then Council.ResendVotes(s) end
    changed()
    showOpen(s)
end

---------------------------------------------------------------------------
-- In step with the loot master: while the session runs his client sends one small
-- message now and then (id, time left, number of items, awards). Who misses the
-- session, an item or an award asks, and he sends the session once for all of them
---------------------------------------------------------------------------
local BEAT = 10
local beatToken = 0
local function awardedText(s)
    local out = {}
    for i, item in ipairs(s.items) do if item.awarded then out[#out + 1] = i .. "=" .. tostring(item.awarded) end end
    return table.concat(out, ",")
end
-- a short checksum of the awards (the names would make the message long)
local function awardSum(s)
    local t, h = awardedText(s):lower(), 7
    for k = 1, #t do h = (h * 31 + t:byte(k)) % 1000003 end
    return h
end
local function timeLeft(s) return s.timeout - (GetTime() - s.receivedAt) end
local function sendBeat(s)
    Comm.Send("LB", { id = s.id, l = math.floor(math.max(0, timeLeft(s))), n = #s.items, a = awardSum(s) }, "GROUP", { priority = "now", expires = 5 })
end
function Council.Beat(s, soon)
    if s.test then return end
    beatToken = beatToken + 1
    local token = beatToken
    local function step()
        if token ~= beatToken or Council.session ~= s or s.ended or not IsInGroup() then return end
        sendBeat(s)
        ns.After(BEAT, step)
    end
    ns.After(soon and 1.5 or BEAT, step)
end

local asked = {}
local function askState(id, to)
    local a = asked[id] or { n = 0, at = -100 }
    asked[id] = a
    -- (his answer takes a moment; not for ever when it is never taken)
    if GetTime() - a.at < 4 or a.n >= 8 then return end
    a.n, a.at = a.n + 1, GetTime()
    Comm.Send("LQ", { v = 2, id = id }, "WHISPER", { target = to, priority = "now", expires = 5 })
end
Comm.Register("LB", function(data, sender, ch, raw)
    if type(data.id) ~= "string" or Names.Same(sender, Names.Me()) then return end
    local s = Council.session
    if not s or s.id ~= data.id then
        if s and not s.ended and (s.test or not Names.Same(s.ml, sender)) then return end
        if senderMayLead(sender, ch) then askState(data.id, raw) end
        return
    end
    if s.test or not Names.Same(s.ml, sender) then return end
    local back = s.ended
    s.ended = nil
    local l = tonumber(data.l)
    if l and l >= 0 and l <= 86400 and math.abs(math.max(0, timeLeft(s)) - l) > 3 then
        -- (we missed "+30 s" or the re-announce: what ran out is open again)
        local over = timeLeft(s) <= 0 and l > 3
        if over then reopen(s) end
        s.receivedAt = GetTime() - s.timeout + l
        if over then showOpen(s) end
        back = true
    end
    if (tonumber(data.n) or 0) > #s.items or (tonumber(data.a) and tonumber(data.a) ~= awardSum(s)) then askState(data.id, raw) end
    if back then changed() end
end)

-- the loot master's session as it is now: missed items and awards taken over
function Council.TakeState(s, data, sender)
    if s.test or not Names.Same(s.ml, sender) then return end
    local d, added = data.s, false
    for i, item in ipairs(d.items or {}) do
        if type(item) == "table" and type(item.s) == "string" and i <= 80 then
            if not s.items[i] then
                local left = tonumber(item.x)
                s.items[i] = { s = item.s, ty = item.ty, tradeUntil = left and (GetTime() + left) or nil }
                s.cand[i], s.votes[i], added = {}, {}, true
            end
            s.items[i].awarded, s.items[i].ar = item.awarded, item.ar
        end
    end
    if tonumber(d.l) then s.receivedAt = GetTime() - s.timeout + tonumber(d.l) end
    s.ended = nil
    changed()
    if added then showOpen(s) end
end

-- the council asks for the answers and votes: every raider whispers his own (at once,
-- instead of a hundred messages from the loot master); from raiders with an older
-- addon they come from the loot master a moment later
function Council.AskAnswers(s)
    if not s or s.test or not Council.AmCouncil(s) or Council.AmML(s) then return end
    Comm.Send("LAQ", { id = s.id }, "GROUP", { priority = "now", expires = 10 })
    ns.After(6, function()
        if Council.session ~= s or s.ended then return end
        local have = {}
        for i in ipairs(s.items) do
            local list = {}
            for key in pairs(s.cand[i] or {}) do list[#list + 1] = key end
            have[i] = #list
        end
        for unit, key in ns.GroupUnits() do
            if key and Names.Same(key, s.ml) then
                Comm.Send("LAR", { id = s.id, n = have }, "WHISPER", { target = Names.Unit(unit), priority = "normal", expires = 30 })
                break
            end
        end
    end)
end
function Council.ResendVotes(s, to)
    if not Council.AmCouncil(s) then return end
    local me = Names.Me()
    for i in ipairs(s.items) do
        for cand, voters in pairs(s.votes[i] or {}) do
            for who in pairs(voters) do
                if Names.Same(who, me) then
                    local d = { id = s.id, i = i, c = cand, on = true }
                    if to then Comm.Send("LV", d, "WHISPER", { target = to, priority = "now", expires = 30 })
                    else Comm.Send("LV", d, "GROUP", { priority = "now", expires = 30 }) end
                    break
                end
            end
        end
    end
end
Comm.Register("LAQ", function(data, sender, _, raw)
    local s = Council.session
    if not s or s.id ~= data.id or s.ended or s.test or Names.Same(sender, Names.Me()) then return end
    ns.After(math.random() * 0.5, function()
        if Council.session ~= s or s.ended then return end
        for i in ipairs(s.items) do
            if s.mine[i] then Council.Respond(i, s.mine[i], s.myNotes and s.myNotes[i], true, raw) end
        end
        Council.ResendVotes(s, raw)
    end)
end)
-- the rest from the loot master, item by item (only where he has more)
Comm.Register("LAR", function(data, sender, _, raw)
    local s = Council.session
    if not s or s.id ~= data.id or s.ended or not Council.AmML(s) or type(data.n) ~= "table" then return end
    for i in ipairs(s.items) do
        local n = 0
        for _ in pairs(s.cand[i] or {}) do n = n + 1 end
        if n > (tonumber(data.n[i]) or 0) then
            Comm.Send("LFI", { id = s.id, i = i, c = s.cand[i] }, "WHISPER", { target = raw, priority = "bulk", expires = 180 })
        end
    end
end)
Comm.Register("LFI", function(data, sender)
    local s = Council.session
    local i = tonumber(data.i)
    if not s or s.id ~= data.id or not i or not s.cand[i] or not Names.Same(s.ml, sender) or type(data.c) ~= "table" then return end
    for key, c in pairs(data.c) do
        if type(key) == "string" and type(c) == "table" and not s.cand[i][key] then s.cand[i][key] = c end
    end
    changed()
end)

-- items added to the running session (Council.AddItems)
Comm.Register("LI", function(data, sender)
    local s = current(data.id)
    if not s or s.ended or not Names.Same(s.ml, sender) or type(data.items) ~= "table" then return end
    local added = 0
    local before = tonumber(data.o)
    for k, item in ipairs(data.items) do
        local i = #s.items + 1
        -- (there already: it came with the loot master's state; a gap: the next beat asks for it)
        local fits = not before or before + k == i
        if fits and type(item) == "table" and type(item.s) == "string" and i <= 80 then
            local left = tonumber(item.x)
            s.items[i] = { s = item.s, ty = item.ty, tradeUntil = left and (GetTime() + left) or nil }
            s.cand[i] = {}
            s.votes[i] = {}
            added = added + 1
        end
    end
    if added == 0 then return end
    if type(data.b) == "string" then s.boss = data.b end
    -- the new items get the full answer time
    s.receivedAt = GetTime()
    changed()
    if ns.Database.Settings().modules.council ~= false and ns.CouncilPopup and ns.CouncilPopup.Show then ns.CouncilPopup.Show() end
    ns.Fire("LG_COUNCIL_ITEMS", s, added)
end)

Comm.Register("LR", function(data, sender, ch)
    local s = current(data.id)
    local i = tonumber(data.i)
    if not s or not i or not s.cand[i] then return end
    local key = (ch == "LOCAL" and data.fake) or sender
    -- answers whispered to the loot master by players without the addon
    if data.relay and Names.Same(sender, s.ml) then key = Names.Key(data.relay) or key end
    -- sent once more: we have it already (maybe changed by the council since)
    local old = s.cand[i][key]
    if data.re and old and old.r ~= "none" and old.r ~= "wait" then return end
    s.cand[i][key] = {
        r = tostring(data.r or "none"), n = data.n, g = type(data.g) == "table" and data.g or {},
        il = tonumber(data.il), c = data.c, name = data.name or key, t = ns.Now(), roll = tonumber(data.roll),
        whisper = data.relay and true or nil,
    }
    if s.test and data.fake then
        local info = Council.ResponseInfo(s.cand[i][key].r, s)
        Council.TestLog(L.LCT2_LOG_ANSWER, Names.Display(data.name or key), info.t, Items.Link(s.items[i].s) or "?")
    end
    changed()
end)

Comm.Register("LV", function(data, sender, ch)
    local s = current(data.id)
    local i = tonumber(data.i)
    if not s or not i or not s.votes[i] or type(data.c) ~= "string" then return end
    -- tests: the other council members are simulated
    if ch == "LOCAL" and type(data.fv) == "string" then sender = data.fv end
    local isCouncil = Names.Same(s.ml, sender)
    for _, key in ipairs(s.council) do if Names.Same(key, sender) then isCouncil = true end end
    if not isCouncil then return end
    if not s.selfVote and Names.Same(data.c, sender) then return end
    local votes = s.votes[i]
    if data.on and not s.multiVote then
        for _, voters in pairs(votes) do voters[sender] = nil end
    end
    votes[data.c] = votes[data.c] or {}
    votes[data.c][sender] = data.on and true or nil
    if s.test and data.on then
        local c = s.cand[i] and s.cand[i][data.c]
        Council.TestLog(L.LCT2_LOG_VOTE, Names.Display(sender), Names.Display(c and c.name or data.c), Items.Link(s.items[i].s) or "?")
    end
    changed()
end)

-- have I voted on item i already? (votes stay hidden until then when the setup says so)
function Council.HaveVoted(s, i)
    for _, voters in pairs(s and s.votes[i] or {}) do
        if voters[Names.Me()] then return true end
    end
    return false
end
function Council.VotesHidden(s, i)
    if not s or not s.hideVotes or not s.items[i] or s.items[i].awarded or s.ended then return false end
    return not Council.HaveVoted(s, i)
end

-- last killed boss (for the export's boss column); counts for 15 minutes
local lastBoss, lastBossTime = nil, 0
ns.On("ENCOUNTER_END", function(_, _, name, _, _, success)
    if success == 1 or success == true then lastBoss, lastBossTime = name, ns.Now() end
end)
function Council.LastBoss()
    return (lastBoss and ns.Now() - lastBossTime < 900) and lastBoss or nil
end

-- Deleted history entries: [record id] = { t = when, by = who deleted it }.
-- Valid when an officer or the council deleted it, or the loot master who gave the item out.
-- (longer than the days the clients compare with each other, HistorySync.lua: a deleted
-- entry must never come back from somebody who was away)
Council.HISTORY_DAYS, Council.HISTORY_MAX = 700, 1500
local REMOVED_KEEP = 730 * 86400
local function removedStore()
    local g = ns.Database.Guild()
    g.lootRemoved = g.lootRemoved or {}
    return g.lootRemoved
end
local function deleteValid(by, record)
    if type(by) ~= "string" then return false end
    if ns.Guild.IsOfficer(by) or Council.IsCouncilMember(by) then return true end
    return record ~= nil and type(record.by) == "string" and Names.Same(record.by, by)
end

local function historyAdd(record)
    if type(record) ~= "table" or not record.id or not record.i then return false end
    local tomb = removedStore()[record.id]
    if type(tomb) == "table" and deleteValid(tomb.by, record) then return false end
    local list = ns.Database.Guild().lootHistory
    for _, r in ipairs(list) do if r.id == record.id then return false end end
    list[#list + 1] = record
    table.sort(list, function(a, b) return (a.t or 0) < (b.t or 0) end)
    while #list > Council.HISTORY_MAX do table.remove(list, 1) end
    ns.Debounce("lc-history-redraw", 0.5, function() if Council.ForgetEvenings then Council.ForgetEvenings() end; ns.Window.Refresh("council") end)
    return true
end
Council.HistoryAdd = historyAdd

-- test records of items Forever does not have (the old test items): they only ever showed "…"
local GONE_TEST_ITEMS = { [16800] = true, [17069] = true, [16802] = true, [16916] = true }
ns.On("PLAYER_ENTERING_WORLD", function()
    ns.After(5, function()
        local ok, g = pcall(ns.Database.Guild)
        local list = ok and g and g.lootHistory
        if type(list) ~= "table" then return end
        for k = #list, 1, -1 do
            local r = list[k]
            if type(r) == "table" and r.testOnly and GONE_TEST_ITEMS[ns.Items.ID(r.i) or tonumber(r.i) or 0] then table.remove(list, k) end
        end
    end)
end)

-- test records of /lg test lchistory: only in memory, never stored or sent
Council.testHistory = {}

-- a record of the history (or the test history) by its id
function Council.FindRecord(id)
    for _, r in ipairs(ns.Database.Guild().lootHistory) do if r.id == id then return r end end
    for _, r in ipairs(Council.testHistory) do if r.id == id then return r end end
    if ns.CouncilTrade then for _, r in ipairs(ns.CouncilTrade.testRecords or {}) do if r.id == id then return r end end end
end

-- the winner (and answer) of a record changed: the old trade is off, the new one planned
-- (corrected: the entry was wrong – new.tr counts, nothing is traded anew)
function Council.ReplaceRecord(old, new, corrected)
    old.to, old.r, old.rk = new.to, new.r or old.r, new.rk or old.rk
    old.v, old.vo, old.vn = new.v or old.v, new.vo or old.vo, new.vn or old.vn
    old.tr = corrected and new.tr or nil
    old.ch = (tonumber(old.ch) or 0) + 1
    if corrected then
        old.eb, old.et = new.eb, new.et
        -- the session it came from, while it is still open
        local s, sid, i = Council.session, tostring(old.id):match("^(.*):(%d+)$")
        local item = s and s.id == sid and s.items[tonumber(i)]
        if item and item.awarded then item.awarded, item.ar = old.to, old.rk end
    end
    -- the guild feed names the new winner too
    for _, e in ipairs(ns.Database.Guild().feed or {}) do
        if e.id == "lc:" .. tostring(old.id) then
            e.a = old.to
            if type(e.d) == "table" then e.d.r = old.r end
        end
    end
    if Council.ForgetEvenings then Council.ForgetEvenings() end
    ns.Debounce("lc-history-redraw", 0.2, function() ns.Window.Refresh("council") end)
    ns.Fire("LG_COUNCIL")
end

-- Change the winner of a record given out earlier (loot master of it, or an officer):
-- the guild gets the new record, the raid hears it, the trade follows the new winner
function Council.ChangeRecord(r, newKey, newName)
    if not r or not newKey or not Council.CanDeleteRecord(r) then return false end
    local before = r.to
    if Names.Same(before or "", newKey) then return false end
    local copy = {}
    for k, v in pairs(r) do copy[k] = v end
    copy.to = newKey
    Council.ReplaceRecord(r, copy)
    if r.testOnly or r.test then return true end
    if IsInGuild() then Comm.Send("LH", { h = r, ch = true }, "GUILD", { priority = "normal" }) end
    local chatType = Council.Config().announce and Council.AnnounceChannel()
    if chatType then
        ns.SendChat(L.LC_AWARD_CHANGED_CHAT:format(Items.Link(r.i) or "?", Names.Display(newName or newKey), Names.Display(before or "?")), chatType)
    end
    return true
end

-- Correct an entry later, whatever its age: who really got the item and with which
-- answer. Only the entry changes (for the whole guild) – no announcement, no trade.
function Council.EditRecord(r, newKey, rk)
    if not r or not Council.CanDeleteRecord(r) then return false end
    newKey, rk = newKey or r.to, rk or r.rk
    local moved = not Names.Same(r.to or "", newKey)
    if not moved and rk == r.rk then return false end
    local new = {}
    for k, v in pairs(r) do new[k] = v end
    new.to, new.rk = newKey, rk
    if rk ~= r.rk then new.r = Council.ResponseInfo(rk).t end
    if moved then new.tr = r.tr or ns.Now() end
    new.eb, new.et = Names.Me(), ns.Now()
    Council.ReplaceRecord(r, new, true)
    if not r.testOnly and not r.test and IsInGuild() then
        Comm.Send("LH", { h = r, ch = true, ed = true }, "GUILD", { priority = "normal" })
    end
    return true
end

-- What a player won in the last days: count and the records (newest first)
function Council.WonRecent(key, days)
    local since = ns.Now() - (days or 30) * 86400
    local out = {}
    local all = Council.AllRecords and Council.AllRecords() or ns.Database.Guild().lootHistory
    for _, r in ipairs(all) do
        if (r.t or 0) >= since and r.to and Names.Same(r.to, key) and not Names.Same(r.to, r.by or "")
            and not (type(r.rk) == "string" and r.rk:find("^reason:")) then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return #out, out
end

-- the guild rank of a player ("Officer"), or nil
function Council.RankName(key)
    local g = key and ns.Guild.Find(key)
    return g and g.rank or nil
end

-- what happened in the running test (Test tab), newest last
Council.testLog = {}
function Council.TestLog(fmt, ...)
    local ok, text = pcall(string.format, fmt or "%s", ...)
    table.insert(Council.testLog, { t = ns.Now(), text = ok and text or tostring(fmt) })
    while #Council.testLog > 60 do table.remove(Council.testLog, 1) end
    ns.Fire("LG_COUNCIL_TESTLOG")
end

-- may I delete this record (for the whole guild)?
function Council.CanDeleteRecord(r)
    if not r then return false end
    if r.testOnly then return true end
    if not IsInGuild() then return false end
    return deleteValid(Names.Me(), r)
end

-- deletes records here: ids, by = who deleted them; returns how many went
local function applyRemove(ids, by, t)
    local store, list = removedStore(), ns.Database.Guild().lootHistory
    local drop, n = {}, 0
    for _, id in ipairs(ids) do
        if type(id) == "string" and #id <= 120 then
            if not store[id] then store[id] = { t = t or ns.Now(), by = by } end
            drop[id] = true
        end
    end
    for i = #list, 1, -1 do
        local r = list[i]
        if drop[r.id] and deleteValid(by, r) then table.remove(list, i); n = n + 1 end
    end
    ns.Debounce("lc-history-redraw", 0.2, function() if Council.ForgetEvenings then Council.ForgetEvenings() end; ns.Window.Refresh("council") end)
    return n
end

-- officers (everything) and loot masters (their own awards): delete for the whole guild
function Council.RemoveHistory(records)
    local ids, shared, n = {}, {}, 0
    for _, r in ipairs(records or {}) do
        if r.testOnly then
            for i = #Council.testHistory, 1, -1 do
                if Council.testHistory[i] == r then table.remove(Council.testHistory, i); n = n + 1 end
            end
        elseif Council.CanDeleteRecord(r) then
            ids[#ids + 1] = r.id
            shared[#shared + 1] = r.id
        end
    end
    if #ids > 0 then n = n + applyRemove(ids, Names.Me()) end
    for i = 1, #shared, 30 do
        local part = {}
        for j = i, math.min(i + 29, #shared) do part[#part + 1] = shared[j] end
        Comm.Send("HD", { r = part }, "GUILD", { priority = "normal" })
    end
    ns.Debounce("lc-history-redraw", 0.2, function() if Council.ForgetEvenings then Council.ForgetEvenings() end; ns.Window.Refresh("council") end)
    return n
end

-- Deleting with an undo: the entries leave the lists at once, the real delete
-- (for the whole guild) follows after 10 seconds unless undone.
Council.softDeleted = {}
Council.softStamp = 0
local soft
local function softRedraw()
    Council.softStamp = Council.softStamp + 1
    if Council.ForgetEvenings then Council.ForgetEvenings() end
    ns.Fire("LG_COUNCIL_UNDO")
    ns.Window.Refresh("council")
end
function Council.FlushDelete()
    local p = soft
    soft = nil
    wipe(Council.softDeleted)
    local n = p and Council.RemoveHistory(p.list) or 0
    softRedraw()
    return n
end
function Council.DeleteSoon(records)
    if soft then Council.FlushDelete() end
    local ok = {}
    for _, r in ipairs(records or {}) do
        if Council.CanDeleteRecord(r) and not Council.softDeleted[r.id] then
            ok[#ok + 1] = r
            Council.softDeleted[r.id] = true
        end
    end
    if #ok == 0 then
        ns.Print(L.LC_DELETE_NOT_ALLOWED)
        return 0
    end
    local mine = { list = ok, untilT = GetTime() + 10, n = #ok, guild = false }
    for _, r in ipairs(ok) do if not r.testOnly then mine.guild = true end end
    soft = mine
    ns.After(10.05, function() if soft == mine then Council.FlushDelete() end end)
    softRedraw()
    return #ok
end
function Council.UndoDelete()
    soft = nil
    wipe(Council.softDeleted)
    softRedraw()
end
-- the delete waiting for its undo: { n, untilT, guild } or nil
function Council.PendingDelete() return soft end
ns.On("PLAYER_LOGOUT", function() if soft then pcall(Council.FlushDelete) end end)

-- deletions from the guild: each record checks who deleted it
Comm.Register("HD", function(data, sender, channel)
    if channel ~= "GUILD" or type(data.r) ~= "table" or not ns.Guild.IsMember(sender) then return end
    local ids = {}
    for i, id in ipairs(data.r) do
        if i > 60 then break end
        if type(id) == "string" then ids[#ids + 1] = id end
    end
    applyRemove(ids, sender)
end)

-- deletions passed on with the history at login (only from the member answering our request)
Comm.Register("HR", function(data, sender, channel)
    if channel ~= "WHISPER" or type(data.r) ~= "table" or not ns.Guild.IsMember(sender) then return end
    if not Comm.Expected("lc-history-sync", sender) then return end
    for i, x in ipairs(data.r) do
        if i > 200 then break end
        if type(x) == "table" and type(x.k) == "string" and type(x.by) == "string" then
            local t = tonumber(x.t)
            applyRemove({ x.k }, x.by, t and math.min(t, ns.Now()) or nil)
        end
    end
end)

Comm.Register("LA", function(data, sender)
    local s = current(data.id)
    local i = tonumber(data.i)
    if not s or not i or not s.items[i] or not Names.Same(s.ml, sender) then return end
    local item = s.items[i]
    local before = item.awarded
    item.awarded, item.ar = data.c, data.r
    local votes, others = 0, 0
    for _ in pairs(s.votes[i] and s.votes[i][data.c] or {}) do votes = votes + 1 end
    -- votes for the other candidates and the council size (the history's vote pips)
    for cand, list in pairs(s.votes[i] or {}) do
        if cand ~= data.c then for _ in pairs(list) do others = others + 1 end end
    end
    local seats = 0
    for _ in pairs(type(s.council) == "table" and s.council or {}) do seats = seats + 1 end
    local info = Council.ResponseInfo(data.r, s)
    local zone, _, diff, _, size, _, _, mapID = ns.Call(GetInstanceInfo)
    local record = { id = s.id .. ":" .. i, t = ns.Now(), i = item.s, to = data.c, r = info.t, rk = data.r, by = s.ml, v = votes, vo = others, vn = seats > 0 and seats or nil, test = s.test,
        z = zone, d = diff, m = mapID, gs = size, b = Council.LastBoss() }
    local changedAward = data.ch and before and not Names.Same(before, data.c)
    if not s.test then
        if data.ch and before then
            local old = Council.FindRecord(record.id)
            if old then
                record.t, record.z, record.d, record.m, record.gs, record.b = old.t, old.z, old.d, old.m, old.gs, old.b
                Council.ReplaceRecord(old, record)
            else
                historyAdd(record)
            end
        else
            historyAdd(record)
        end
    end
    if s.test then
        Council.TestLog(changedAward and L.LCT2_LOG_CHANGED or L.LCT2_LOG_AWARD, Items.Link(item.s) or "?", Names.Display(data.name or data.c))
    end
    item.tradeUntil = item.tradeUntil or (tonumber(data.tl) and GetTime() + tonumber(data.tl)) or nil
    if Names.Same(data.c, Names.Me()) then
        ns.Fire("LG_COUNCIL_WON", s, i, { left = tonumber(data.tl), response = info.t, votes = votes })
    elseif changedAward and Names.Same(before, Names.Me()) then
        ns.UI.Toast(L.LC_AWARD_TAKEN, Items.Link(item.s), Items.Icon(item.s))
    end
    if Council.AmML(s) and not s.test then
        if IsInGuild() then
            Comm.Send("LH", { h = record, ch = (data.ch and before) and true or nil }, "GUILD", { priority = "bulk" })
            if ns.Feed then ns.Feed.Add({ id = "lc:" .. record.id, t = record.t, k = "lc", a = data.c,
                d = { i = item.s, r = info.t, m = record.b, ins = type(zone) == "string" and zone ~= "" and zone or nil, v = votes } },
                { broadcast = true, priority = "bulk" }) end   -- (bulk: right behind the LH record the others check it against)
        end
        if Council.Config().announce then
            local text = ns.Messages.Format("lcAward", { item = Items.Link(item.s) or "?", player = Names.Display(data.name or data.c), response = info.t })
            if changedAward then text = L.LC_AWARD_CHANGED_CHAT:format(Items.Link(item.s) or "?", Names.Display(data.name or data.c), Names.Display(before)) end
            ns.AfterCombat("lc-announce-" .. record.id, function()
                local chatType = Council.AnnounceChannel()
                if chatType then ns.SendChat(text, chatType) end
            end)
        end
    elseif s.test and Council.AmML(s) then
        ns.Print(L.LC_TEST_AWARD:format(Items.Link(item.s) or "?", Names.Display(data.name or data.c), info.t))
    end
    changed()
end)

Comm.Register("LX", function(data, sender)
    local s = current(data.id)
    local i = tonumber(data.i)
    if not s or not i or not s.votes[i] or not Names.Same(s.ml, sender) then return end
    s.votes[i] = {}
    changed()
end)

-- a sender of the loot master's or the council's messages of a session
local function councilOf(s, who)
    if Names.Same(s.ml, who) then return true end
    for _, key in ipairs(s.council or {}) do if Names.Same(key, who) then return true end end
    return false
end

Comm.Register("LCR", function(data, sender)
    local s = current(data.id)
    local i = tonumber(data.i)
    if not s or not i or not s.cand[i] or not councilOf(s, sender) or type(data.c) ~= "string" then return end
    local c = s.cand[i][data.c]
    if not c then
        c = { g = {}, name = data.name or data.c, c = data.cl, t = ns.Now() }
        s.cand[i][data.c] = c
    end
    c.r = tostring(data.r or "none")
    c.changed = true
    changed()
end)

Comm.Register("LN", function(data, sender)
    local s = current(data.id)
    if not s or not Names.Same(s.ml, sender) then return end
    local i = tonumber(data.i)
    local me = Names.Me()
    for idx in ipairs(s.items) do
        if (not i or idx == i) and not s.items[idx].awarded then
            if data.to then s.cand[idx][data.to] = nil else s.cand[idx] = {} end
            if not data.to or Names.Same(data.to, me) then s.mine[idx] = nil end
        end
    end
    -- (asked after the time was up: the window would close again at once)
    if not data.to or Names.Same(data.to, me) then reopen(s, i) end
    changed()
    if (not data.to or Names.Same(data.to, me)) and ns.CouncilPopup then ns.CouncilPopup.Show() end
end)

Comm.Register("LD", function(data, sender)
    local s = current(data.id)
    local i = tonumber(data.i)
    if not s or not i or not s.cand[i] or not Names.Same(s.ml, sender) then return end
    local c = s.cand[i][data.c]
    if c then c.removed = data.on or nil; changed() end
end)

Comm.Register("LRL", function(data, sender)
    local s = current(data.id)
    local i = tonumber(data.i)
    if not s or not i or not s.cand[i] or not Names.Same(s.ml, sender) or type(data.rolls) ~= "table" then return end
    for key, roll in pairs(data.rolls) do
        local c = s.cand[i][key]
        if c and tonumber(roll) then c.roll = tonumber(roll) end
    end
    changed()
end)

-- Roll request: our client rolls (the loot master reads the result from the chat)
Comm.Register("LRR", function(data, sender)
    local s = current(data.id)
    if not s or not Names.Same(s.ml, sender) then return end
    if data.to and not Names.Same(data.to, Names.Me()) then return end
    local i = tonumber(data.i)
    if not data.to and i and s.cand[i] and not s.cand[i][Names.Me()] then return end
    if not i or not s.items[i] then return end
    -- no automatic /roll any more (Ben): the popup shows a Roll button for
    -- this item for 2 minutes, the roll is your click
    s.rollAsked = s.rollAsked or {}
    s.rollAsked[i] = GetTime() + 120
    ns.UI.Toast(L.LC_ROLL_REQUESTED, Items.Link(s.items[i].s or "") or "", Items.Icon(s.items[i].s), { lines = { L.LCP_ROLL_ASKED } })
    if ns.CouncilPopup then ns.CouncilPopup.Show() end
    ns.Fire("LG_COUNCIL")
    ns.After(121, function() ns.Fire("LG_COUNCIL") end)
end)

local rollPattern, rollOrder
ns.On("CHAT_MSG_SYSTEM", function(_, text)
    local s = Council.session
    if not s or not s.rollRequests or ns.IsSecret(text) or type(text) ~= "string" or not Council.AmML(s) then return end
    if rollPattern == nil then
        rollPattern = false
        local fmt = RANDOM_ROLL_RESULT
        -- positional tokens on deDE ("%1$s würfelt …"): ns.FormatPattern
        if type(fmt) == "string" then rollPattern, rollOrder = ns.FormatPattern(fmt) end
    end
    if not rollPattern then return end
    local who, roll, low, high = ns.MatchFormat(text, rollPattern, rollOrder)
    roll, low, high = tonumber(roll), tonumber(low), tonumber(high)
    if not who or not roll or low ~= 1 or high ~= 100 then return end
    local key = Names.Key(who)
    for i, req in pairs(s.rollRequests) do
        if GetTime() < req.untilTime and s.cand[i] then
            for wanted in pairs(req.keys) do
                if Names.Same(wanted, key) or Names.Same(Names.First(wanted) or "", key) then
                    local c = s.cand[i][wanted]
                    if c and not c.rolled then
                        c.roll, c.rolled = roll, true
                        send("LRL", { id = s.id, i = i, rolls = { [wanted] = roll } }, s)
                    end
                end
            end
        end
    end
end)

Comm.Register("LE", function(data, sender)
    local s = current(data.id)
    if not s or not Names.Same(s.ml, sender) then return end
    s.ended = true
    changed()
end)

-- Records from other players: cleaned, and only accepted from the loot master
-- who gave the item (the record id starts with the session id = loot master key)
local FUTURE, LIVE_AGE = 120, 1800
local function cleanRecord(raw)
    if type(raw) ~= "table" then return nil end
    local r = ns.Clean(raw, 2)
    if type(r.id) ~= "string" or #r.id > 120 or type(r.i) ~= "string" or type(r.t) ~= "number"
        or type(r.by) ~= "string" or type(r.to) ~= "string" then return nil end
    if r.id:sub(1, #r.by + 1) ~= r.by .. ":" then return nil end
    if r.t > ns.Now() + FUTURE then return nil end
    r.test = nil
    return r
end
Council.CleanRecord = cleanRecord

-- One award from another client (HistorySync.lua): new here, or a newer state of the one we
-- have. Returns whether something changed, and the deletion when it was deleted here.
function Council.MergeRecord(raw, sender)
    local r = cleanRecord(raw)
    if not r then return false end
    local tomb = removedStore()[r.id]
    if type(tomb) == "table" and deleteValid(tomb.by, r) then return false, { k = r.id, by = tomb.by, t = tomb.t } end
    local old
    for _, x in ipairs(ns.Database.Guild().lootHistory) do if x.id == r.id then old = x; break end end
    if not old then return historyAdd(r) end
    local et, oet = tonumber(r.et) or 0, tonumber(old.et) or 0
    local ch, och = tonumber(r.ch) or 0, tonumber(old.ch) or 0
    if et > ns.Now() + FUTURE then return false end
    if et > oet then
        if not deleteValid(r.eb, old) then return false end
    elseif et < oet or ch <= och or r.to == old.to or not deleteValid(sender, old) then return false end
    Council.ReplaceRecord(old, r, true)
    old.ch = r.ch
    return true
end
-- a deletion another client knows of
function Council.MergeRemoved(id, by, t)
    if type(id) ~= "string" or type(by) ~= "string" then return false end
    for _, x in ipairs(ns.Database.Guild().lootHistory) do
        if x.id == id then
            if not deleteValid(by, x) then return false end
            -- (a mark of somebody without the right must not stand in the way)
            removedStore()[id] = nil
            return applyRemove({ id }, by, math.min(t or ns.Now(), ns.Now())) > 0
        end
    end
    return false
end

Comm.Register("LH", function(data, sender, channel)
    if channel ~= "GUILD" then return end
    local r = cleanRecord(data.h)
    if not r then return end
    -- a changed award: the record is replaced (by its loot master or an officer, within a week)
    if data.ch then
        local old = Council.FindRecord(r.id)
        if data.ed then
            -- corrected in the history: any age
            if not deleteValid(sender, old or r) then return end
            r.eb, r.et = sender, math.min(tonumber(r.et) or ns.Now(), ns.Now())
            if old then Council.ReplaceRecord(old, r, true) else historyAdd(r) end
            return
        end
        if old and deleteValid(sender, old) and (old.t or 0) >= ns.Now() - 7 * 86400 then
            Council.ReplaceRecord(old, r)
            return
        end
    end
    if Names.Same(r.by, sender) and r.t >= ns.Now() - LIVE_AGE then historyAdd(r) end
end)

-- Late joiners and /reload: ask the loot master for the full state
local syncDue, syncAt
Comm.Register("LQ", function(data, sender, _, raw)
    local s = Council.session
    if not s or s.ended or s.test or not Council.AmML(s) then return end
    if tonumber(data.v) then
        -- several ask at the same moment: the session goes out once for all of them
        if syncDue then return end
        syncDue = true
        ns.After(math.max(0.3, (syncAt or -10) + 3 - GetTime()), function()
            syncDue = nil
            if Council.session ~= s or s.ended then return end
            syncAt = GetTime()
            Comm.Send("LS", { s = sessionData(s, { l = math.floor(math.max(1, s.timeout - (GetTime() - s.receivedAt))) }), sync = true }, "GROUP", { priority = "now", expires = 20 })
        end)
        return
    end
    -- an older addon: the session at once; all answers only for the council
    local council = false
    for _, key in ipairs(s.council or {}) do if Names.Same(key, sender) then council = true end end
    if council then Comm.Send("LF", { s = sessionData(s), cand = s.cand, votes = s.votes }, "WHISPER", { target = raw, priority = "bulk" })
    else Comm.Send("LF", { s = sessionData(s) }, "WHISPER", { target = raw, priority = "now", expires = 60 }) end
end)

Comm.Register("LF", function(data, sender)
    local d = data.s
    if type(d) ~= "table" or not d.id then return end
    -- the same session (a re-announce asked for it): our own answers stay
    local old = Council.session
    local same = old and old.id == d.id and not old.test and Names.Same(old.ml, sender)
    if not same and not senderMayLead(sender, "GROUP") then return end
    local s = newSession(d, false)
    s.ml = sender
    if same then
        s.mine, s.myRolls, s.myNotes, s.rollAsked = old.mine, old.myRolls, old.myNotes, old.rollAsked
    end
    if type(data.cand) == "table" then for i, c in pairs(data.cand) do if s.cand[i] then s.cand[i] = c end end end
    if type(data.votes) == "table" then for i, v in pairs(data.votes) do if s.votes[i] then s.votes[i] = v end end end
    Council.session = s
    changed()
    if not same then ns.Fire("LG_COUNCIL_START", s) end
end)

-- Config sharing with the guild: sent by the guild master, officers or the
-- council; taken from officers (rank) or council members (own setup) when newer.
-- silent: automatic (after a change, answer to a login query)
function Council.ShareConfig(silent)
    local cfg = Council.Config()
    if not (ns.Admin and ns.Admin.CanEditLC()) then
        if not silent then ns.Print(L.LC_SHARE_DENIED) end
        return false
    end
    if not IsInGuild() then return false end
    if cfg.t == 0 then cfg.t = ns.Now() end
    cfg.by = cfg.by or Names.Me()
    Comm.Answered("lcc")
    Comm.Send("LCC", { cfg = cfg }, "GUILD", { priority = "normal" })
    if not silent then ns.Print(L.LC_SHARED) end
    return true
end

local CHANNELS = { RAID = true, RAID_WARNING = true, NONE = true }
local function str(v, max)
    if type(v) ~= "string" then return nil end
    v = v:gsub("|", "")
    if #v > max then v = v:sub(1, max) end
    return v
end
local function num(v, lo, hi, default)
    v = tonumber(v)
    if not v or v ~= v then return default end
    return math.max(lo, math.min(hi, math.floor(v)))
end
local function flag(v, default) if v == nil then return default end return v == true end

-- A received setup: only known fields, checked types and sizes (nil when unusable)
function Council.CleanConfig(cfg)
    if type(cfg) ~= "table" or type(cfg.responses) ~= "table" then return nil end
    local out = {
        council = cfg.council == "rank" and "rank" or nil, minRank = num(cfg.minRank, -1, 9, 1), quality = num(cfg.quality, 0, 5, 4), timeout = num(cfg.timeout, 30, 600, 300), defaults158 = cfg.defaults158 == true or nil, warn158 = cfg.warn158 == true or nil,
        lootMaster = str(cfg.lootMaster, 60) or "", announce = flag(cfg.announce, true), multiVote = flag(cfg.multiVote, false),
        selfVote = flag(cfg.selfVote, true), rolls = flag(cfg.rolls, true), whispers = flag(cfg.whispers, true),
        announceChannel = CHANNELS[cfg.announceChannel] and cfg.announceChannel or nil,
        t = tonumber(cfg.t) or 0, by = str(cfg.by, 60), names = {}, reasons = {}, responses = {},
        hideVotes = cfg.votesOpen == true and flag(cfg.hideVotes, false) or false, votesOpen = true, remind = num(cfg.remind, 0, 120, 20), askMode = flag(cfg.askMode, true),
        notes = flag(cfg.notes, true), versionCheck = flag(cfg.versionCheck, true), jumpNext = flag(cfg.jumpNext, true), autoSession = flag(cfg.autoSession, true), sets = {},
    }
    if type(cfg.names) == "table" then
        for _, n in ipairs(cfg.names) do
            local key = str(n, 60)
            if key and key ~= "" and #out.names < 40 then out.names[#out.names + 1] = key end
        end
    end
    if type(cfg.reasons) == "table" then
        for _, r in ipairs(cfg.reasons) do
            local text = str(r, 40)
            if text and text ~= "" and #out.reasons < 10 then out.reasons[#out.reasons + 1] = text end
        end
    end
    local function cleanList(list)
        local keys, res = {}, {}
        for _, r in ipairs(type(list) == "table" and list or {}) do
            if type(r) == "table" and #res < 8 then
                local k, text = str(r.k, 40), str(r.t, 30)
                if k and k ~= "" and text and not keys[k] then
                    keys[k] = true
                    local c = type(r.c) == "table" and r.c or {}
                    local function ch(v) v = tonumber(v) or 1; return math.max(0, math.min(1, v)) end
                    res[#res + 1] = { k = k, t = text, c = { ch(c[1]), ch(c[2]), ch(c[3]) }, note = r.note == true or nil }
                end
            end
        end
        return res
    end
    out.responses = cleanList(cfg.responses)
    if #out.responses < 2 then return nil end
    if type(cfg.sets) == "table" then
        for _, ty in ipairs(Council.ITEM_TYPES) do
            if ty ~= "gear" then
                if cfg.sets[ty] == false then out.sets[ty] = false
                elseif type(cfg.sets[ty]) == "table" then
                    local list = cleanList(cfg.sets[ty])
                    if #list >= 2 then out.sets[ty] = list end
                end
            end
        end
    end
    return out
end

Comm.Register("LCC", function(data, sender, channel)
    if channel ~= "GUILD" then return end
    local mine = Council.Config()
    local t = tonumber(type(data.cfg) == "table" and data.cfg.t) or 0
    -- somebody else already answered the login query with this (or a newer) setup
    if t >= (mine.t or 0) then Comm.Answered("lcc") end
    if t <= (mine.t or 0) or t > ns.Now() + 120 then return end
    if not ns.Guild.IsOfficer(sender) and not Council.IsCouncilMember(sender, mine) then return end
    local cfg = Council.CleanConfig(data.cfg)
    if not cfg then return end
    cfg.by = cfg.by or sender
    local gdb = ns.Database.Guild()
    gdb.lc = Council.Upgrade(cfg)
    ns.Print(L.LC_CONFIG_RECEIVED:format(Names.Display(sender)))
    ns.Fire("LG_COUNCIL")
    ns.Window.Refresh("council")
end)

ns.On("GROUP_ROSTER_UPDATE", function()
    if not IsInGroup() and Council.session and not Council.session.test then
        Council.session.ended = true
        changed()
    end
end)

function Council:OnLogin()
    ns.After(3, function()
        if IsInGroup() and not Council.session then Comm.Send("LQ", { v = 2 }, "GROUP", { priority = "now", expires = 20 }) end
    end)
end

---------------------------------------------------------------------------
-- Loot window: offer to start a session with the epic items
---------------------------------------------------------------------------
local lootButton
-- Where awards are announced: raid warning needs lead or assist, else raid chat
function Council.AnnounceChannel()
    local want = Council.Config().announceChannel or "RAID_WARNING"
    if want == "NONE" then return nil end
    if not IsInGroup() then return nil end
    if not IsInRaid() then return "PARTY" end
    if want == "RAID_WARNING" then
        local lead = ns.Call(UnitIsGroupLeader, "player") == true or ns.Call(UnitIsGroupAssistant, "player") == true
        return lead and "RAID_WARNING" or "RAID"
    end
    return "RAID"
end

---------------------------------------------------------------------------
-- Loot master options (personal): ignore rules and automatic assignment
---------------------------------------------------------------------------
function Council.MLOptions()
    local st = ns.Database.Settings()
    st.lcML = st.lcML or {}
    local o = st.lcML
    if o.ignoreLegendary == nil then o.ignoreLegendary = true end
    if o.ignoreBoP == nil then o.ignoreBoP = false end
    if o.ignoreBoE == nil then o.ignoreBoE = false end
    o.ignore = o.ignore or ""        -- item ids or names, comma separated
    o.assign = o.assign or {}        -- [quality] = "" | "me" | player name
    if o.autoAssign == nil then o.autoAssign = false end
    return o
end

local function bindType(s)
    return select(14, ns.Call((C_Item and C_Item.GetItemInfo) or GetItemInfo, s))
end

-- true when the item must not go into a council session
function Council.IsIgnored(s, info)
    local o = Council.MLOptions()
    info = info or Items.Info(s)
    if not info then return false end
    if o.ignoreLegendary and (info.quality or 0) >= 5 then return true end
    local bind = bindType(s)
    if o.ignoreBoP and bind == 1 then return true end
    if o.ignoreBoE and bind == 2 then return true end
    local id = Items.ID(s)
    for part in o.ignore:gmatch("[^,;]+") do
        part = part:gsub("^%s+", ""):gsub("%s+$", "")
        if part ~= "" and (tonumber(part) == id or (info.name and info.name:lower() == part:lower())) then return true end
    end
    return false
end

-- target name for an item of this quality ("me" = yourself), or nil
local function assignTarget(quality)
    local o = Council.MLOptions()
    local t = o.autoAssign and o.assign[quality] or nil
    -- loot mode "everything to the loot master" (raid start question)
    if (not t or t == "") and o.lootAll and quality >= 2 and quality < 5 then t = "me" end
    if not t or t == "" then return nil end
    if t == "me" then return Names.Unit("player") end
    return t
end

-- a loot slot: item string, { quality, name }. The slot itself says the quality – an item
-- seen for the first time (new set pieces, tokens) is not loaded yet when the loot opens
local function slotItem(slot)
    local s = Items.String(ns.Call(GetLootSlotLink, slot))
    if not s then return nil end
    local info = Items.Info(s)
    if info then return s, info end
    local _, name, _, _, quality = ns.Call(GetLootSlotInfo, slot)
    if type(quality) ~= "number" then return nil end
    return s, { quality = quality, name = type(name) == "string" and name or nil }
end
local function forCouncil(s, info)
    return (info.quality or 0) >= (Council.Config().quality or 4) and not Council.IsIgnored(s, info)
end
-- an item, whatever level and spec its link was made with: id and random suffix
function Council.LootKey(item)
    local s = Items.String(item) or tostring(item)
    local id, rest = s:match("^item:(%-?%d+)(.*)$")
    if not id then return s end
    local n, suffix = 0, ""
    for field in rest:gmatch(":([^:]*)") do
        n = n + 1
        if n == 6 then suffix = field; break end
    end
    if suffix == "0" then suffix = "" end
    return id .. ":" .. suffix
end

-- Items put into the queue from a corpse whose loot message is still to come: that message
-- must not add them a second time (ItemQueue.lua)
local EXPECT = 2 * 3600
local expected = {}   -- [key] = { time, … }
local function expect(s)
    local key = Council.LootKey(s)
    expected[key] = expected[key] or {}
    table.insert(expected[key], ns.Now())
end
function Council.TakeExpected(item)
    local list = expected[Council.LootKey(item)]
    while list and list[1] do
        if ns.Now() - table.remove(list, 1) < EXPECT then return true end
    end
    return false
end

-- puts an item into the queue once per corpse. Counted, not by slot: a corpse opened again
-- has its slots moved up. Two of the same item in one loot are two. state: this opening
local openLoot
local function queueOnce(slot, s)
    Council.lootSeen = Council.lootSeen or {}
    local state = openLoot or {}
    state.slots, state.count = state.slots or {}, state.count or {}
    if state.slots[slot] == s then return false end
    state.slots[slot] = s
    local src = GetLootSourceInfo and ns.Call(GetLootSourceInfo, slot) or ns.Call(UnitGUID, "target")
        or ("?" .. math.floor(GetTime() / 600))
    local key = tostring(src) .. ":" .. Council.LootKey(s)
    state.count[key] = (state.count[key] or 0) + 1
    if state.count[key] <= (Council.lootSeen[key] or 0) then return false end
    Council.lootSeen[key] = state.count[key]
    table.insert(Council.pending, s)
    expect(s)
    return true
end

-- Gives loot slots to the configured players (master loot only). done: the slots handed
-- out while this loot is open ([slot] = how often); one that still holds its item was
-- refused by the game and is tried again. Returns how many were given, how many are left over
function Council.AutoAssign(done)
    if not GiveMasterLoot or not GetMasterLootCandidate then return 0, 0 end
    local method = GetLootMethod and ns.Call(GetLootMethod)
    if method and method ~= "master" then return 0, 0 end
    done = done or {}
    local given, left = 0, 0
    local o = Council.MLOptions()
    for slot = 1, (ns.Call(GetNumLootItems) or 0) do
        local s, info = slotItem(slot)
        local target = info and assignTarget(info.quality or 0)
        if not s then
            -- (no link yet: coins, or an item still loading)
            local _, _, _, _, quality = ns.Call(GetLootSlotInfo, slot)
            if type(quality) == "number" and quality >= 2 then left = left + 1 end
        elseif target and (done[slot] or 0) < 3
            and not (o.ignoreLegendary and (info.quality or 0) >= 5) then
            for i = 1, 40 do
                local cand = ns.Call(GetMasterLootCandidate, slot, i)
                if cand and Names.Same(Names.Key(cand), Names.Key(target)) then
                    ns.Call(GiveMasterLoot, slot, i)
                    done[slot] = (done[slot] or 0) + 1
                    given = given + 1
                    -- everything to the loot master: what the council votes on goes into the queue
                    if o.lootAll and forCouncil(s, info) then queueOnce(slot, s) end
                    break
                end
            end
            if not done[slot] then left = left + 1 end
        end
    end
    return given, left
end

local function lootItems()
    local items = {}
    for slot = 1, (ns.Call(GetNumLootItems) or 0) do
        local s, info = slotItem(slot)
        if s and forCouncil(s, info) and not assignTarget(info.quality or 0) then items[#items + 1] = s end
    end
    return items
end
Council.LootItems = lootItems

-- the loot is open: hand out, and again a moment later for what was not ready yet;
-- what still can't be given to the loot master goes into the queue all the same
local function assignPass(state, try)
    if openLoot ~= state then return end
    local before = #Council.pending
    local given, left = Council.AutoAssign(state.done)
    if left + given > 0 and try < 4 then
        ns.After(0.5, function() ns.Safe(assignPass, state, try + 1) end)
    elseif left + given > 0 and Council.MLOptions().lootAll then
        -- still lying there: say which and why
        local none, refused = {}, {}
        for slot = 1, (ns.Call(GetNumLootItems) or 0) do
            local s, info = slotItem(slot)
            if s and forCouncil(s, info) and assignTarget(info.quality or 0) then
                queueOnce(slot, s)
                local list = state.done[slot] and refused or none
                list[#list + 1] = Items.Link(s) or info.name or "?"
            end
        end
        if #none > 0 then ns.Print(L.LC_ASSIGN_NONE:format(table.concat(none, ", "))) end
        if #refused > 0 then ns.Print(L.LC_ASSIGN_REFUSED:format(table.concat(refused, ", "))) end
    end
    if #Council.pending > before then ns.Fire("LG_COUNCIL") end
end
ns.On("LOOT_CLOSED", function() openLoot = nil end)

ns.On("LOOT_OPENED", function()
    if ns.Database.Settings().modules.council == false then return end
    -- "No council tonight"
    if ns.CouncilMode and ns.CouncilMode.Off() then return end
    if not Council.IsMasterLooter() then return end
    openLoot = { done = {} }
    ns.Safe(assignPass, openLoot, 1)
    local items = lootItems()
    if #items == 0 then return end
    -- the loot goes into the queue by itself (each corpse's items once): there it can be
    -- removed, exported for the website, and started (or added to a running session) by hand
    if Council.Config().autoSession ~= false and IsInRaid() and Council.MayStart() then
        local fresh = {}
        for slot = 1, (ns.Call(GetNumLootItems) or 0) do
            local s, info = slotItem(slot)
            if s and forCouncil(s, info) and not assignTarget(info.quality or 0) and queueOnce(slot, s) then fresh[#fresh + 1] = s end
        end
        if #fresh > 0 then
            ns.Print(L.LC_AUTO_QUEUED:format(#fresh, #Council.pending))
            ns.Fire("LG_COUNCIL")
            if ns.CouncilWindow and ns.CouncilWindow.ShowQueue then ns.CouncilWindow.ShowQueue() end
        end
        if lootButton then lootButton:Hide() end
        return
    end
    if not lootButton then
        lootButton = ns.UI.Button(UIParent, "", 220, 26, function()
            for slot = 1, (ns.Call(GetNumLootItems) or 0) do
                local s, info = slotItem(slot)
                if s and forCouncil(s, info) and not assignTarget(info.quality or 0) then queueOnce(slot, s) end
            end
            lootButton:Hide()
            ns.Fire("LG_COUNCIL")
            ns.CouncilWindow.ShowQueue()
        end)
        lootButton:SetFrameStrata("DIALOG")
    end
    lootButton:ClearAllPoints()
    if LootFrame and LootFrame:IsShown() then
        lootButton:SetPoint("BOTTOMLEFT", LootFrame, "TOPLEFT", 0, 4)
    else
        lootButton:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
    end
    lootButton:SetText(L.LC_ADD_LOOT:format(#items))
    lootButton:Show()
end)
ns.On("LOOT_CLOSED", function() if lootButton then lootButton:Hide() end end)

---------------------------------------------------------------------------
-- The loot master's queue for everyone (officers export it for the website
-- before the loot goes out): sent when it changes, and on request
---------------------------------------------------------------------------
local function shareQueue()
    if not IsInGroup() or not Council.MayStart() then return end
    local list = {}
    for i, it in ipairs(Council.pending) do
        if i > 40 then break end
        local s = Items.String(it) or it
        if type(s) == "string" then list[#list + 1] = s end
    end
    Comm.Send("LP", { q = list }, "GROUP", { priority = "bulk" })
end
Council.ShareQueue = shareQueue
ns.On("LG_COUNCIL", function()
    if not IsInGroup() or not Council.MayStart() then return end
    local sig = table.concat(Council.pending, ";")
    if sig == Council.sharedSig then return end
    Council.sharedSig = sig
    ns.Debounce("lc-share-queue", 1, shareQueue)
end)
Comm.Register("LP", function(data, sender, ch)
    if type(data.q) ~= "table" or not senderMayLead(sender, ch) then return end
    local items = {}
    for i, s in ipairs(data.q) do
        if i > 40 then break end
        if type(s) == "string" and s:match("^item:") then items[#items + 1] = s end
    end
    Council.remoteQueue = { from = sender, items = items, at = GetTime() }
end)
Comm.Register("LPQ", function(_, sender)
    if Names.Same(sender, Names.Me()) then return end
    ns.Debounce("lc-share-queue", 0.3, shareQueue)
end)

---------------------------------------------------------------------------
-- Test mode: a local session with fake raiders
---------------------------------------------------------------------------
local FAKE = {
    { "Arwen Silverleaf", "PRIEST" }, { "Borin Ironfist", "WARRIOR" }, { "Celia Morningdew", "MAGE" },
    { "Dorn Shadowpath", "ROGUE" }, { "Elara Stormcall", "SHAMAN" }, { "Finn Greengrove", "DRUID" },
}

-- /lg test lchistory: sample awards of two raid evenings (three sessions), only in
-- memory – never stored or sent; try the evening filter and deleting on them
function Council.TestHistory(off)
    wipe(Council.testHistory)
    if not off then
        local names = { Names.Me() }
        for key in pairs(ns.Database.Guild().members or {}) do
            if #names < 5 and not Names.Same(key, Names.Me()) then names[#names + 1] = key end
        end
        local items = { 18820, 18813, 17068, 18814, 19019, 18203, 19138, 18821 }
        local now = ns.Now()
        local function evening(daysAgo, hour)
            local base = now - daysAgo * 86400
            return base - (tonumber(date("%H", base)) or 0) * 3600 + hour * 3600
        end
        local plan = {
            { t = evening(2, 20), zone = "Molten Core", n = 4 },
            { t = evening(2, 22), zone = "Onyxia's Lair", n = 2 },
            { t = evening(1, 20), zone = "Blackwing Lair", n = 3 },
        }
        local k = 0
        for si, p in ipairs(plan) do
            local sid = Names.Me() .. ":test" .. si
            for i = 1, p.n do
                k = k + 1
                Council.testHistory[#Council.testHistory + 1] = {
                    id = sid .. ":" .. i, t = p.t + i * 300, i = "item:" .. items[(k - 1) % #items + 1], to = names[(k - 1) % #names + 1],
                    r = (k % 3 == 0) and "Offspec" or "Need", by = Names.Me(), v = (k % 3) + 1, vo = k % 2, vn = 5, z = p.zone, testOnly = true,
                }
            end
        end
        ns.Print(L.TEST_TAG .. " " .. L.LC_TEST_HISTORY:format(#Council.testHistory))
    end
    ns.Window.Refresh("council")
end

-- Test sessions (Test tab): a local session with simulated raiders – nothing is
-- sent to the raid, nothing goes into the history. opts:
--   view = "ml" | "council" | "raider", size (20 raiders at most), items = 4 | 12 | 20,
--   speed = "now" | "raid" | "slow", silent (some never answer), unusable,
--   token (tier token + set piece), votes (other council members vote)
Council.TEST_NAMES = {
    "Nia Storm", "Ida Fern", "Oskar Brand", "Benny Blaster", "Jora Pike", "Sven Hollow", "Bullimon Bright", "Tomas Reed",
    "Lina Gale", "Kira Vale", "Lev Ash", "Revo Dark", "Ali Frost", "Mily Moon", "Arwen Silverleaf", "Borin Ironfist",
    "Celia Morningdew", "Dorn Shadowpath", "Elara Stormcall", "Finn Greengrove", "Greta Hale", "Hagen Stone", "Ilse Brook",
    "Jonas Vey", "Karla Wynd", "Lars Embers", "Maren Holt", "Nils Rook", "Olga Thorn", "Piet Marsh", "Rina Cole",
    "Sora Quill", "Tilda Ash", "Ulf Grim", "Vera Lake", "Wim Rowe", "Xena Frost", "Yann Pike", "Zora Bell",
}
Council.TEST_CLASSES = { "WARRIOR", "PRIEST", "ROGUE", "MAGE", "HUNTER", "PALADIN", "DRUID", "WARLOCK", "SHAMAN" }
Council.TEST_COUNCIL = { "Mily Moon", "Ali Frost", "Bullimon Bright" }
-- items of the tests: gear, a weapon, a ring, a tier token and a class set piece
-- (ones Forever delivers: several classic items exist in the client but never load there)
local TEST_ITEMS = { "item:17068", "item:18814", "item:17075", "item:18820", "item:19019", "item:19138", "item:18203" }
-- the slot of an item, chest and robe alike
local function slotOf(it)
    local tok = ns.Bis and ns.Bis.Token(it)
    if tok then return tok.loc end
    local loc = select(4, ns.Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, it))
    return loc == "INVTYPE_ROBE" and "INVTYPE_CHEST" or loc
end
-- the spec a simulated raider of this class plays in the lists
local function testSpec(class) return ns.Bis and (ns.Bis.SpecFromTalents(class, nil)) or nil end

-- what a test shows for yourself: upgrades of your spec's list (BiS first, one per slot,
-- not worn), then its P2; tokens = tier tokens that become such a piece
local function mySpec()
    local me = Names.Me()
    local class = select(2, ns.Call(UnitClass, "player"))
    return ns.Bis and me and ns.Bis.SpecOf(me, class) or testSpec(class), class
end
local function forMe(tier, count, taken, tokens)
    local Bis = ns.Bis
    local out, slots = {}, {}
    local spec = Bis and Bis.HasData() and mySpec()
    if not spec or count < 1 then return out end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local gear = ns.Profile and ns.Profile.ReadGear("player") or {}
    local list = {}
    local function add(id, slot, rank)
        if taken[id] or not ns.Call(instant, "item:" .. id) or Bis.TierFor(id, spec) ~= tier then return end
        local ev = Bis.Evaluate("item:" .. id, spec, Bis.WornFor("item:" .. id, spec, gear))
        if ev and ev.status == "need" then list[#list + 1] = { id = id, slot = slot, no = Items.Info("item:" .. id) and 0 or 1, rank = rank } end
    end
    if tokens then for id, t in pairs(Bis.TOKENS) do add(id, t.slot, id) end
    else for k, e in ipairs(Bis.Data().lists[spec] or {}) do add(e.i, e.slot, k) end end
    table.sort(list, function(a, b) if a.no ~= b.no then return a.no < b.no end; return a.rank < b.rank end)
    for _, x in ipairs(list) do
        if #out >= count then break end
        if not taken[x.id] and not slots[x.slot] then
            taken[x.id], slots[x.slot] = true, true
            out[#out + 1] = "item:" .. x.id
            if x.no == 1 and C_Item and C_Item.RequestLoadItemDataByID then ns.Call(C_Item.RequestLoadItemDataByID, x.id) end
        end
    end
    return out
end

-- the test items this client can show. With the guild's BiS lists: most are BiS (P1) for
-- classes of the test raid, some only listed, a few not on the lists; loaded ones first.
-- Without lists: the fixed ones, then your own gear
-- (a server without an item leaves it "loading" forever), the rest last
function Council.TestItems(want)
    want = want or 4
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ready, later, seen = {}, {}, {}
    local d = ns.Bis and ns.Bis.HasData() and ns.Bis.Data()
    if d and d.items then
        local specs = {}
        for _, class in ipairs(Council.TEST_CLASSES) do local sp = testSpec(class); if sp then specs[sp] = true end end
        local p1, listed = {}, {}
        for id in pairs(d.items) do
            id = tonumber(id)
            if id and ns.Call(instant, "item:" .. id) then
                local hit = false
                for sp in pairs(specs) do if ns.Bis.TierFor(id, sp) == "p1" then hit = true; break end end
                table.insert(hit and p1 or listed, { id = id, no = Items.Info("item:" .. id) and 0 or 1, mix = (id * 7919) % 1009 })
            end
        end
        local function fill(list, upTo)
            table.sort(list, function(a, b)
                if a.no ~= b.no then return a.no < b.no end
                if a.mix ~= b.mix then return a.mix < b.mix end
                return a.id < b.id
            end)
            for _, x in ipairs(list) do
                if #ready >= upTo then return end
                if not seen[x.id] then
                    seen[x.id] = true
                    ready[#ready + 1] = "item:" .. x.id
                    if x.no == 1 and C_Item and C_Item.RequestLoadItemDataByID then ns.Call(C_Item.RequestLoadItemDataByID, x.id) end
                end
            end
        end
        -- first some for yourself, so the answer window shows its P1 and P2 cards
        for _, it in ipairs(forMe("p1", want >= 12 and 3 or 1, seen)) do ready[#ready + 1] = it end
        for _, it in ipairs(forMe("p2", want >= 12 and 1 or 0, seen)) do ready[#ready + 1] = it end
        local off = math.max(1, math.floor(want / 6))
        fill(p1, want - off - math.floor(want / 4))
        fill(listed, want - off)
        fill(p1, want - off)
    end
    for _, it in ipairs(TEST_ITEMS) do
        local id = Items.ID(it)
        local known = ns.Call(instant, it)
        if known and not seen[id] and #ready < math.max(want, 4) then
            if Items.Info(it) then ready[#ready + 1] = it else later[#later + 1] = it end
            seen[id] = true
        end
    end
    if #ready < 4 then
        for slot = 1, 18 do
            local link = ns.Call(GetInventoryItemLink, "player", slot)
            local s = link and Items.String(link)
            local id = s and Items.ID(s)
            if s and id and not seen[id] and slot ~= 4 and Items.Info(s) then seen[id] = true; ready[#ready + 1] = "item:" .. id end
            if #ready >= 6 then break end
        end
    end
    -- not loaded (yet): asked for, used only when nothing else is there
    for _, it in ipairs(later) do
        if C_Item and C_Item.RequestLoadItemDataByID then ns.Call(C_Item.RequestLoadItemDataByID, Items.ID(it)) end
        if #ready < 3 then ready[#ready + 1] = it end
    end
    if #ready == 0 then return TEST_ITEMS end
    return ready
end
-- several of each: the first one this server knows is taken
local TEST_TOKENS = { "item:20928", "item:20932", "item:19716", "item:19717" }
local TEST_SETS = { "item:16954", "item:16921", "item:16905", "item:16963", "item:16939" }
local function firstKnown(list, fallback)
    for _, it in ipairs(list) do if Items.Info(it) then return it end end
    -- none loaded: all asked for (the next test has them), a loaded item meanwhile
    for _, it in ipairs(list) do
        if C_Item and C_Item.RequestLoadItemDataByID then ns.Call(C_Item.RequestLoadItemDataByID, Items.ID(it)) end
    end
    if fallback and Items.Info(fallback) then return fallback end
    for _, it in ipairs(list) do
        if ns.Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, it) then return it end
    end
    return list[1]
end
-- the token of a test: one that becomes a BiS piece for you, else P2, P3
local function testToken(fallback)
    for _, t in ipairs({ "p1", "p2", "p3" }) do
        local it = forMe(t, 1, {}, true)[1]
        if it then return it end
    end
    return firstKnown(TEST_TOKENS, fallback)
end
-- the set piece of a test: of another class (you can only pass) or of your own
local function testSet(foreign, fallback)
    local Bis = ns.Bis
    local d = Bis and Bis.HasData() and Bis.Data()
    local _, class = mySpec()
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    for _, c in ipairs(d and Council.TEST_CLASSES or {}) do
        local range = Bis.SET_IDS[c]
        if range and (c ~= class) == (foreign and true or false) then
            for id = range[1], range[2] do
                if d.items[id] and ns.Call(instant, "item:" .. id) then
                    if not Items.Info("item:" .. id) and C_Item and C_Item.RequestLoadItemDataByID then ns.Call(C_Item.RequestLoadItemDataByID, id) end
                    return "item:" .. id
                end
            end
        end
    end
    return firstKnown(TEST_SETS, fallback)
end
local TEST_LEFT = { 2880, 720, 3900, 6700, 6720, 5100, 4400, 7000 }
Council.testFakes = {}

function Council.TestOptions()
    local st = ns.Database.Settings()
    st.lcTest = type(st.lcTest) == "table" and st.lcTest or {}
    local o = st.lcTest
    o.view = o.view or "ml"
    -- (always a raid of 20; enough items to scroll)
    if o.v ~= 2 then o.v, o.size, o.items = 2, 20, 12 end
    o.size = o.size or 20
    o.items = o.items or 12
    o.speed = o.speed or "raid"
    if o.silent == nil then o.silent = true end
    if o.unusable == nil then o.unusable = true end
    if o.token == nil then o.token = true end
    if o.votes == nil then o.votes = true end
    return o
end

local testRun = 0
function Council.TestSession(opts)
    opts = opts or Council.TestOptions()
    if Council.session and not Council.session.ended then Council.session.ended = true end
    testRun = testRun + 1
    local run = testRun
    wipe(Council.testLog)
    wipe(Council.testFakes)
    local items, left = {}, {}
    local n = math.max(1, math.min(20, tonumber(opts.items) or 12))
    local pool = Council.TestItems(n)
    for k = 1, n do
        local it = pool[(k - 1) % #pool + 1]
        if opts.token and n >= 3 and k == math.min(n - 1, 5) then it = testToken(it) end
        if opts.token and n >= 2 and k == n then it = testSet(opts.unusable, it) end
        items[#items + 1] = it
        left[#left + 1] = TEST_LEFT[(k - 1) % #TEST_LEFT + 1]
    end
    -- unusable for you: a set piece of a class that is not yours stays in the list
    if opts.unusable and n == 1 then items[1] = testSet(true) end
    local council = {}
    for _, name in ipairs(Council.TEST_COUNCIL) do council[#council + 1] = Names.Key(name) end
    local data = Council.Start(items, true, { view = opts.view, council = council, left = left, timeout = Council.Config().timeout })
    if not data then return end
    Council.TestLog(L.LCT2_LOG_START, #items, (tonumber(opts.size) or 20) - 1)
    -- the loot master bar is shown during the test (5 min)
    if ns.CouncilBar and opts.view == "ml" then
        ns.CouncilBar.testUntil = GetTime() + 300
        ns.CouncilBar.Layout()
        ns.After(301, ns.CouncilBar.Layout)
    end
    local size = math.max(2, math.min(20, tonumber(opts.size) or 20))
    local spread = opts.speed == "now" and 1 or (opts.speed == "slow" and 70 or 25)
    local cfg = Council.Config()
    -- worn items of the same slot from the lists; who has the item as P1: every third
    -- presses BiS, every third something else ("Didn't press BiS"), the rest at random
    local bySlot, p1Seen = {}, {}
    local d = ns.Bis and ns.Bis.HasData() and ns.Bis.Data()
    for id in pairs(d and d.items or {}) do
        local loc = slotOf("item:" .. id)
        if loc then bySlot[loc] = bySlot[loc] or {}; table.insert(bySlot[loc], tonumber(id)) end
    end
    for _, l in pairs(bySlot) do table.sort(l) end
    local function worn(i, it, spec, f)
        local l = bySlot[slotOf(it) or ""] or {}
        for k = 1, #l do
            local id = l[(f * 5 + k) % #l + 1]
            if id ~= Items.ID(it) and not (spec and ns.Bis.TierFor(id, spec) == "p1") then return "item:" .. id end
        end
        return TEST_ITEMS[(i % #TEST_ITEMS) + 1]
    end
    for f = 1, size - 1 do
        local name = Council.TEST_NAMES[(f - 1) % #Council.TEST_NAMES + 1]
        local class = Council.TEST_CLASSES[(f - 1) % #Council.TEST_CLASSES + 1]
        local key = Names.Key(name)
        local silent = opts.silent and (f % 7 == 3)
        Council.testFakes[#Council.testFakes + 1] = { key = key, name = name, class = class, silent = silent }
        if not silent then
            local spec = testSpec(class)
            for i, it in ipairs(items) do
                local turn
                if spec and ns.Bis.HasData() and ns.Bis.TierFor(it, spec) == "p1" then
                    p1Seen[i] = (p1Seen[i] or 0) + 1
                    turn = p1Seen[i] % 3
                end
                local g = worn(i, it, spec, f)
                ns.After(0.6 + math.random() * spread + i * 0.2, function()
                    local s = Council.session
                    if testRun ~= run or not s or s.id ~= data.id or s.ended then return end
                    local list = Council.ItemResponses(s, i)
                    local r
                    if not Council.CanUse(it, class) then r = { k = "autopass" }
                    else
                        r = list[math.random(1, #list)]
                        if turn == 1 then r = list[math.min(#list, 2 + i % 2)] elseif turn == 2 then r = list[1] end
                    end
                    local note = (r.note or math.random() < 0.25) and L.LC_TEST_NOTE or nil
                    Comm.Send("LR", { id = data.id, i = i, r = r.k, fake = key, name = name, c = class,
                        il = math.random(60, 75) + 0.1 * math.random(0, 9), g = { g }, n = note,
                        roll = math.random(1, 100) }, "LOCAL")
                end)
            end
        end
    end
    -- the other council members vote for the best answer
    if opts.votes then
        for v, voter in ipairs(council) do
            for i in ipairs(items) do
                ns.After(spread + 3 + v * 2 + i, function()
                    local s = Council.session
                    if testRun ~= run or not s or s.id ~= data.id or s.ended or s.items[i].awarded then return end
                    local best, bo
                    for key, c in pairs(s.cand[i] or {}) do
                        local _, order = Council.ResponseInfo(c.r, s)
                        if c.r ~= "pass" and c.r ~= "autopass" and (not bo or order < bo or (order == bo and math.random() < 0.4)) then best, bo = key, order end
                    end
                    if best then Comm.Send("LV", { id = data.id, i = i, c = best, on = true, fv = voter }, "LOCAL") end
                end)
            end
        end
    end
    -- seen as a raider or council: the (simulated) loot master gives the items out
    if opts.view ~= "ml" then
        for i in ipairs(items) do
            ns.After(spread + 25 + i * 6, function()
                local s = Council.session
                if testRun ~= run or not s or s.id ~= data.id or s.ended or s.items[i].awarded then return end
                local best, bv = nil, -1
                for key in pairs(s.cand[i] or {}) do
                    local nv = 0
                    for _ in pairs(s.votes[i][key] or {}) do nv = nv + 1 end
                    if nv > bv and s.cand[i][key].r ~= "pass" and s.cand[i][key].r ~= "autopass" then best, bv = key, nv end
                end
                -- the raider view: now and then you win (winner popup)
                if opts.view == "raider" and i == 1 and s.mine[1] and s.mine[1] ~= "pass" then best = Names.Me() end
                if best then
                    local c = s.cand[i][best]
                    Comm.Send("LA", { id = data.id, i = i, c = best, r = c and c.r or "none", name = c and c.name, tl = TEST_LEFT[i] }, "LOCAL")
                end
            end)
        end
    end
    -- a test ends by itself after 10 minutes
    ns.After(600, function()
        local s = Council.session
        if testRun == run and s and s.id == data.id and not s.ended then Council.StopTest() end
    end)
    ns.Fire("LG_COUNCIL_TESTLOG")
    return data
end

function Council.StopTest()
    testRun = testRun + 1
    local s = Council.session
    if s and s.test then
        s.ended = true
        Council.TestLog(L.LCT2_LOG_STOP)
        changed()
    end
end

function Council.TestRunning()
    local s = Council.session
    return s ~= nil and s.test and not s.ended or false
end

-- the old test button: a session as the loot master with the settings of the Test tab
function Council.Test()
    local o = Council.TestOptions()
    local copy = {}
    for k, v in pairs(o) do copy[k] = v end
    copy.view = "ml"
    local data = Council.TestSession(copy)
    if data then ns.Print(L.LC_TEST_STARTED) end
    return data
end

---------------------------------------------------------------------------
-- Whisper answers for raiders without the addon: "!lc 1 bis"
---------------------------------------------------------------------------
local function responseFromWord(s, word)
    if not word or word == "" then return s.responses[1] and s.responses[1].k end
    local n = tonumber(word)
    if n and s.responses[n] then return s.responses[n].k end
    word = word:lower()
    for _, r in ipairs(s.responses) do
        if r.k == word or r.t:lower() == word or r.t:lower():find(word, 1, true) == 1 then return r.k end
    end
end

ns.On("CHAT_MSG_WHISPER", function(_, text, sender)
    if ns.IsSecret(text) or type(text) ~= "string" then return end
    local s = Council.session
    if not s or s.ended or s.test or not Council.AmML(s) or not Council.Config().whispers then return end
    local rest = text:match("^!lc%s*(.-)%s*$")
    if not rest then return end
    if rest == "" or rest == "help" then
        local items = {}
        for i, item in ipairs(s.items) do if not item.awarded then items[#items + 1] = i .. " = " .. (Items.Link(item.s) or "?") end end
        local buttons = {}
        for i, r in ipairs(s.responses) do buttons[#buttons + 1] = i .. "/" .. r.t end
        ns.SendChat(L.LC_WHISPER_HELP:format(table.concat(buttons, ", ")), "WHISPER", sender)
        if #items > 0 then ns.SendChat(table.concat(items, " · "), "WHISPER", sender) end
        return
    end
    local index, word = rest:match("^(%d+)%s*(.*)$")
    index = tonumber(index) or 1
    if not s.items[index] then ns.SendChat(L.LC_WHISPER_BAD, "WHISPER", sender); return end
    local response = responseFromWord(s, word ~= "" and word or nil)
    if not response then ns.SendChat(L.LC_WHISPER_BAD, "WHISPER", sender); return end
    local unit = ns.UnitForKey(Names.Key(sender))
    local _, class = ns.Call(UnitClass, unit or "")
    send("LR", { id = s.id, i = index, r = response, relay = sender, name = Names.Strip(sender), c = class, g = {},
        roll = math.random(1, 100) }, s)
    local info = Council.ResponseInfo(response, s)
    ns.SendChat(L.LC_WHISPER_OK:format(info.t, Items.Link(s.items[index].s) or "?"), "WHISPER", sender)
end)

---------------------------------------------------------------------------
-- Recently looted epics (to start a session from the bags)
---------------------------------------------------------------------------
Council.recent = {}
ns.On("CHAT_MSG_LOOT", function(_, text)
    if ns.IsSecret(text) or type(text) ~= "string" then return end
    local link = text:match("|H(item:[^|]+)|h")
    if not link or not text:find(LOOT_ITEM_SELF and LOOT_ITEM_SELF:match("^(.-)%%s") or "\0", 1, true) then return end
    local info = Items.Info(link)
    if info and (info.quality or 0) >= (Council.Config().quality or 4) then
        table.insert(Council.recent, { s = Items.String(link), t = ns.Now() })
        while #Council.recent > 30 do table.remove(Council.recent, 1) end
    end
end)

-- Council.AddRecent / adding from the bags: see ItemQueue.lua

-- Trade reminder: which awarded items still go to the trade partner
ns.On("TRADE_SHOW", function()
    local s = Council.session
    if not s or s.test or not Council.AmML(s) then return end
    -- the hand-over popup next to the trade window lists the items (Handover.lua)
    if ns.CouncilTrade and ns.CouncilTrade.Options().popup then return end
    local partner = Names.Key(Names.Unit("NPC") or "")
    if not partner then return end
    local due = {}
    for _, item in ipairs(s.items) do
        if item.awarded and Names.Same(item.awarded, partner) then due[#due + 1] = Items.Link(item.s) or item.s end
    end
    if #due > 0 then
        ns.Print(L.LC_TRADE_REMINDER:format(Names.Display(partner), table.concat(due, ", ")))
        ns.UI.Toast(L.LC_TRADE_TITLE, table.concat(due, ", "))
    end
end)

---------------------------------------------------------------------------
-- Loot history: export and guild sync
---------------------------------------------------------------------------
-- days: the last n days (0 = all) – or a list of records (one raid evening)
local function historyRange(days)
    if type(days) == "table" then
        local out = {}
        for _, r in ipairs(days) do if not r.test and not r.testOnly then out[#out + 1] = r end end
        return out
    end
    local since = days and days > 0 and (ns.Now() - days * 86400) or 0
    local out = {}
    for _, r in ipairs(ns.Database.Guild().lootHistory) do
        if (r.t or 0) >= since and not r.test then out[#out + 1] = r end
    end
    return out
end

local function csvCell(v, sep)
    v = tostring(v or "")
    if v:find('[' .. sep .. '"\n]') then v = '"' .. v:gsub('"', '""') .. '"' end
    return v
end

Council.EXPORT_FORMATS = { "rclc", "gargul", "nota", "csv", "tsv", "excel", "sheets", "discord", "bbcode", "bbsmf", "eqxml", "json" }

-- full name with realm, as the import formats expect it
local function fullName(name)
    name = tostring(name or "")
    if name == "" or name:find("-", 1, true) then return name end
    local realm = ns.Call(GetNormalizedRealmName) or (GetRealmName and GetRealmName() or ""):gsub("[%s%-]", "")
    return realm ~= "" and (name .. "-" .. realm) or name
end
-- offspec / greed-like answers (for the OS column of Gargul and Nota)
local function isOffspec(r)
    local t = tostring(r.rk or r.r or ""):lower()
    return (t:find("os") == 1 or t:find("off") or t:find("greed") or t:find("transmog")) and true or false
end

function Council.HistoryExport(format, days)
    local list = historyRange(days)
    local lines = {}
    local function row(r)
        local info = Items.Info(r.i)
        local g = ns.Guild.Find(r.to)
        local _, _, _, equipLoc, _, _, subType = nil, nil, nil, nil, nil, nil, nil
        local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if instant then
            local ok, _, _, st, el = pcall(instant, Items.ID(r.i) or 0)
            if ok then subType, equipLoc = st, el end
        end
        return {
            full = fullName(r.to), owner = fullName(r.by), instance = r.z or "", boss = r.b or "", difficultyID = r.d or "",
            mapID = r.m or "", groupSize = r.gs or "", responseID = r.rk or "", subType = subType or "", equipLoc = equipLoc or "",
            link = info and info.link or r.i, os = isOffspec(r), id = r.id or "", t = r.t,
            player = Names.Display(g and g.name or r.to), class = g and g.class or "", date = date("%Y-%m-%d", r.t), time = date("%H:%M:%S", r.t),
            item = info and info.name or r.i, itemID = Items.ID(r.i) or "", itemString = r.i, response = r.r or "",
            votes = r.v or 0, by = Names.Display(r.by or ""),
        }
    end
    if format == "rclc" then
        -- "rclc" CSV export layout
        local cols = { "player", "date", "time", "id", "item", "itemID", "itemString", "response", "votes", "class", "instance", "boss",
            "difficultyID", "mapID", "groupSize", "gear1", "gear2", "responseID", "isAwardReason", "subType", "equipLoc", "note", "owner" }
        lines[1] = table.concat(cols, ",")
        for _, r in ipairs(list) do
            local x = row(r)
            local v = { x.full, date("%d/%m/%y", x.t), x.time, x.id, "[" .. tostring(x.item) .. "]", x.itemID, x.itemString, x.response,
                x.votes, x.class, x.instance, x.boss, x.difficultyID, x.mapID, x.groupSize, "", "", x.responseID, "false",
                x.subType, x.equipLoc, "", x.owner }
            for i = 1, #v do v[i] = csvCell(v[i], ",") end
            lines[#lines + 1] = table.concat(v, ",")
        end
    elseif format == "gargul" then
        -- Gargul award history (comma separated)
        lines[1] = "dateTime,character,itemID,offspec,id"
        for _, r in ipairs(list) do
            local x = row(r)
            lines[#lines + 1] = table.concat({ x.date .. " " .. x.time, csvCell(x.full, ","), x.itemID, x.os and 1 or 0, csvCell(x.id, ",") }, ",")
        end
    elseif format == "nota" then
        -- Nota Loot (semicolon separated)
        lines[1] = "date;time;player;class;item;itemID;response;offspec;instance;boss;votes;owner"
        for _, r in ipairs(list) do
            local x = row(r)
            local v = { x.date, x.time, x.full, x.class, x.item, x.itemID, x.response, x.os and 1 or 0, x.instance, x.boss, x.votes, x.owner }
            for i = 1, #v do v[i] = csvCell(v[i], ";") end
            lines[#lines + 1] = table.concat(v, ";")
        end
    elseif format == "csv" or format == "tsv" then
        local sep = format == "csv" and "," or "\t"
        local cols = { "player", "date", "time", "item", "itemID", "itemString", "response", "votes", "class", "by" }
        lines[1] = table.concat(cols, sep)
        for _, r in ipairs(list) do
            local x = row(r)
            local cells = {}
            for i, c in ipairs(cols) do cells[i] = csvCell(x[c], sep) end
            lines[#lines + 1] = table.concat(cells, sep)
        end
    elseif format == "excel" or format == "sheets" then
        -- as RCLootCouncil's TSV: the item as a wowhead link formula (Excel takes "," in formulas,
        -- Google Sheets and German Excel ";")
        local d = format == "sheets" and ";" or ","
        lines[1] = table.concat({ "player", "date", "time", "item", "itemID", "itemString", "response", "votes", "class", "instance",
            "boss", "gear1", "gear2", "responseID", "isAwardReason", "rollType", "subType", "equipLoc", "note", "owner" }, "\t")
        for _, r in ipairs(list) do
            local x = row(r)
            local formula = ('=HYPERLINK("https://www.wowhead.com/forever/item=%s"%s"%s")'):format(x.itemID, d, tostring(x.item):gsub('"', "'"))
            local v = { x.full, x.date, x.time, formula, x.itemID, x.itemString, x.response, x.votes, x.class, x.instance, x.boss,
                "", "", x.responseID, "false", "normal", x.subType, x.equipLoc, "", x.owner }
            for i = 1, #v do v[i] = tostring(v[i]):gsub("[\t\r\n]", " ") end
            lines[#lines + 1] = table.concat(v, "\t")
        end
    elseif format == "bbsmf" then
        -- BBCode for SMF forums: grouped by player
        local byPlayer, order = {}, {}
        for _, r in ipairs(list) do
            local x = row(r)
            if not byPlayer[x.player] then byPlayer[x.player] = {}; order[#order + 1] = x.player end
            table.insert(byPlayer[x.player], x)
        end
        table.sort(order)
        for _, p in ipairs(order) do
            lines[#lines + 1] = "[b]" .. p .. ":[/b]"
            lines[#lines + 1] = "[list]"
            for _, x in ipairs(byPlayer[p]) do
                lines[#lines + 1] = ("[*][url=https://www.wowhead.com/forever/item=%s]%s[/url] Response: %s."):format(x.itemID, x.item, x.response)
            end
            lines[#lines + 1] = "[/list]"
            lines[#lines + 1] = ""
        end
    elseif format == "eqxml" then
        -- EQdkp-Plus XML (also read by Enjin), as RCLootCouncil writes it
        local function esc(v) return (tostring(v or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
        local items, members, bosses, zones, bossSeen, zoneSeen = {}, {}, {}, {}, {}, {}
        local first, last = math.huge, 0
        for _, r in ipairs(list) do
            local x = row(r)
            local t = x.t or 0
            first, last = math.min(first, t), math.max(last, t)
            local boss, zone = esc(x.boss:gsub(",", "")), esc(x.instance:gsub(",", ""))
            items[#items + 1] = ("\t\t<item>\n\t\t\t<itemid>%s</itemid>\n\t\t\t<name>%s</name>\n\t\t\t<member>%s</member>\n\t\t\t<time>%d</time>\n\t\t\t<count>1</count>\n\t\t\t<cost>%s</cost>\n\t\t\t<note>%s</note>\n\t\t\t%s\n\t\t\t%s\n\t\t</item>"):format(
                esc(x.itemString), esc(x.item), esc(x.player), t, x.votes or 0, esc(x.response),
                boss ~= "" and ("<boss>" .. boss .. "</boss>") or "<boss />", zone ~= "" and ("<zone>" .. zone .. "</zone>") or "<zone />")
            members[x.player] = true
            if boss ~= "" and not bossSeen[boss] then
                bossSeen[boss] = true
                bosses[#bosses + 1] = ("\t\t<bosskill>\n\t\t\t<name>%s</name>\n\t\t\t<time>%d</time>\n\t\t</bosskill>"):format(boss, t)
            end
            if zone ~= "" and not zoneSeen[zone] then
                zoneSeen[zone] = true
                zones[#zones + 1] = ("\t\t<zone>\n\t\t\t<enter>%d</enter>\n\t\t\t<leave>%d</leave>\n\t\t\t<name>%s</name>\n\t\t</zone>"):format(t, t, zone)
            end
        end
        if first == math.huge then first = 0 end
        local mem = {}
        for name in pairs(members) do mem[#mem + 1] = ("\t\t<member>\n\t\t\t<name>%s</name>\n\t\t\t<times>\n\t\t\t\t<time type=\"join\">%d</time>\n\t\t\t\t<time type=\"leave\">%d</time>\n\t\t\t</times>\n\t\t</member>"):format(name, first, last) end
        table.sort(mem)
        lines[#lines + 1] = "<raidlog><head><export><name>EQdkp Plus XML</name><version>1.0</version></export>"
            .. "<tracker><name>Liebe Gruesse</name><version>" .. esc(ns.version) .. "</version></tracker>"
            .. "<gameinfo><game>World of Warcraft</game><language>" .. esc(GetLocale and GetLocale() or "enUS") .. "</language><charactername>"
            .. esc(Names.Display(Names.Me())) .. "</charactername></gameinfo></head>"
        lines[#lines + 1] = "<raiddata>"
        lines[#lines + 1] = "\t<zones>"; for _, z in ipairs(zones) do lines[#lines + 1] = z end; lines[#lines + 1] = "\t</zones>"
        lines[#lines + 1] = "\t<bosskills>"; for _, b in ipairs(bosses) do lines[#lines + 1] = b end; lines[#lines + 1] = "\t</bosskills>"
        lines[#lines + 1] = "\t<members>"; for _, m in ipairs(mem) do lines[#lines + 1] = m end; lines[#lines + 1] = "\t</members>"
        lines[#lines + 1] = "\t<items>"; for _, it in ipairs(items) do lines[#lines + 1] = it end; lines[#lines + 1] = "\t</items>"
        lines[#lines + 1] = "</raiddata></raidlog>"
    elseif format == "discord" then
        lines[1] = "**" .. L.LC_HISTORY .. "**"
        for _, r in ipairs(list) do
            local x = row(r)
            lines[#lines + 1] = ("%s %s – **%s** – %s (%s)"):format(x.date, x.time:sub(1, 5), x.item, x.player, x.response)
        end
    elseif format == "bbcode" then
        lines[1] = "[b]" .. L.LC_HISTORY .. "[/b][list]"
        for _, r in ipairs(list) do
            local x = row(r)
            lines[#lines + 1] = ("[*]%s – [url=https://www.wowhead.com/forever/item=%s]%s[/url] – %s (%s)"):format(x.date, x.itemID, x.item, x.player, x.response)
        end
        lines[#lines + 1] = "[/list]"
    else -- json: the fields of RCLootCouncil's JSON export (and the player without realm)
        local items = {}
        for _, r in ipairs(list) do
            local x = row(r)
            items[#items + 1] = Council.JsonObject("player", x.full, "playerName", x.player, "date", x.date, "time", x.time,
                "id", x.id, "itemID", tonumber(x.itemID) or 0, "itemString", x.itemString, "itemName", tostring(x.item),
                "response", tostring(x.response), "responseID", tostring(x.responseID), "votes", tonumber(x.votes) or 0,
                "class", x.class, "instance", x.instance, "boss", x.boss, "subType", x.subType, "equipLoc", x.equipLoc,
                "owner", x.owner, "servertime", x.t)
        end
        lines[1] = Council.JsonEncode(Council.JsonArray(items))
    end
    return table.concat(lines, "\n"), #list
end

---------------------------------------------------------------------------
-- Website export (lglc-raid): the raid as one JSON text for the loot
-- council website – every raider with gear, the queue and the session
---------------------------------------------------------------------------
-- A small JSON encoder. Objects keep their key order: Council.JsonObject("k1", v1,
-- "k2", v2 …) (a nil value is written as null); arrays: Council.JsonArray(list).
-- A plain table is an object with its keys sorted (numbers as text keys).
local JSON_ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function jsonString(s)
    return '"' .. s:gsub('[%c"\\]', function(c) return JSON_ESC[c] or ("\\u%04x"):format(c:byte()) end) .. '"'
end
function Council.JsonObject(...) return { jsonObj = { n = select("#", ...), ... } } end
function Council.JsonArray(list) return { jsonArr = list or {} } end

local function jsonEncode(v, out)
    local ty = type(v)
    if v == nil then
        out[#out + 1] = "null"
    elseif ty == "boolean" then
        out[#out + 1] = v and "true" or "false"
    elseif ty == "number" then
        -- NaN and infinity have no JSON form
        if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "null"
        elseif v == math.floor(v) and math.abs(v) < 2 ^ 53 then out[#out + 1] = ("%.0f"):format(v)
        else out[#out + 1] = ("%.14g"):format(v) end
    elseif ty == "string" then
        out[#out + 1] = jsonString(v)
    elseif ty == "table" and v.jsonObj then
        local o = v.jsonObj
        out[#out + 1] = "{"
        for k = 1, o.n, 2 do
            if k > 1 then out[#out + 1] = "," end
            out[#out + 1] = jsonString(tostring(o[k])) .. ":"
            jsonEncode(o[k + 1], out)
        end
        out[#out + 1] = "}"
    elseif ty == "table" and v.jsonArr then
        out[#out + 1] = "["
        for i, x in ipairs(v.jsonArr) do
            if i > 1 then out[#out + 1] = "," end
            jsonEncode(x, out)
        end
        out[#out + 1] = "]"
    elseif ty == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            local na, nb = tonumber(a), tonumber(b)
            if na and nb then return na < nb end
            return tostring(a) < tostring(b)
        end)
        out[#out + 1] = "{"
        for i, k in ipairs(keys) do
            if i > 1 then out[#out + 1] = "," end
            out[#out + 1] = jsonString(tostring(k)) .. ":"
            jsonEncode(v[k], out)
        end
        out[#out + 1] = "}"
    else
        out[#out + 1] = "null"
    end
    return out
end
function Council.JsonEncode(v) return table.concat(jsonEncode(v, {})) end

local function textOrNil(v) return type(v) == "string" and v ~= "" and v or nil end
local function numOrNil(v) return type(v) == "number" and v or tonumber(v) end
-- unix seconds, whole
local function timeOrNil(v) v = numOrNil(v); return v and math.floor(v) end

-- "Name Surname-Realm": the name as the player writes it (answer, profile), else from the key
local function webName(key, raw)
    local m = key and ns.Database.Guild().members[Names.Key(key) or ""]
    local name = Names.Strip(raw) or Names.Strip(m and m.name)
    if not name or Names.Key(name) ~= Names.Key(key or name) then name = Names.Display(key or raw) end
    if name == "?" then return nil end
    return fullName(name)
end
Council.WebName = function(key, raw) return webName(key, raw) end
local function classOf(key)
    key = Names.Key(key)
    if not key then return nil end
    local g = ns.Guild.members[key]
    local m = ns.Database.Guild().members[key]
    return textOrNil(g and g.class) or textOrNil(m and m.c)
end

-- answers that are no answer (still waiting, timed out): not exported
local NO_ANSWER = { wait = true, none = true }
-- gear older than this counts as old (the export asks to update it first)
Council.GEAR_FRESH = 1800

-- the worn items by slot ("1"–"18", no shirt and tabard), itemStrings unchanged
local function slotMap(g)
    if type(g) ~= "table" then return nil end
    local out, any = {}, false
    for _, slot in ipairs(Items.SLOTS) do
        local s = g[slot.id] or g[tostring(slot.id)]
        if type(s) == "string" and s ~= "" then out[tostring(slot.id)] = s; any = true end
    end
    return any and out or nil
end

-- a test raid is exported while a test session is shown (and outside a group after it)
local function testRaid()
    local s = Council.session
    return s and s.test and (not s.ended or not IsInGroup()) and s or nil
end

-- The raid as the export sees it: { key, name, unit, class, spec, gear, source, t }
-- (yourself read live, the others from the synced profile or an inspect, the newer one)
function Council.RaidMembers()
    local list = {}
    local function add(key, name, unit, class)
        local m = ns.Database.Member(key)
        local x = { key = key, name = name, unit = unit, class = class or classOf(key) }
        if Names.Same(key, Names.Me()) then
            x.gear, x.source, x.t = ns.Profile.ReadGear("player"), "live", ns.Now()
            x.spec = m and m.sp
        elseif m and ns.Inspect then
            local g, _, source, t = ns.Inspect.Gear(m)
            if g and next(g) then x.gear, x.source, x.t = g, source, t end
            x.spec = (source == "inspect" and m.insp and m.insp.sp) or m.sp or (m.insp and m.insp.sp)
        end
        list[#list + 1] = x
    end
    if testRaid() then
        local _, class = ns.Call(UnitClass, "player")
        add(Names.Me(), Names.Unit("player"), "player", class)
        for _, f in ipairs(Council.testFakes) do add(f.key, f.name, nil, f.class) end
    else
        for unit, key, name in ns.GroupUnits() do
            local _, class = ns.Call(UnitClass, unit)
            add(key, name, unit, class)
        end
    end
    return list
end

-- How many raiders have old gear (older than GEAR_FRESH) or none; units = the ones to inspect
function Council.RaidGearStatus()
    local old, none, units = 0, 0, {}
    for _, x in ipairs(Council.RaidMembers()) do
        if x.source ~= "live" then
            if not x.gear then none = none + 1 elseif ns.Now() - (x.t or 0) > Council.GEAR_FRESH then old = old + 1 end
            if (not x.gear or ns.Now() - (x.t or 0) > Council.GEAR_FRESH) and x.unit then units[#units + 1] = x.unit end
        end
    end
    return old, none, units
end

-- Inspects the given raiders one after another (the inspect cooldown and the no-combat
-- rule of Inspect.Request apply; out of range is skipped), then calls done
local gearRun = 0
function Council.UpdateRaidGear(units, done)
    gearRun = gearRun + 1
    local run, k, tries = gearRun, 1, 0
    local function step()
        if run ~= gearRun then return end
        if k > #units or ns.InCombat() then
            -- the last inspect answer needs a moment
            ns.After(#units > 0 and 2 or 0, function() if run == gearRun and done then done() end end)
            return
        end
        if ns.Try(ns.Inspect.Request, units[k], true) or tries >= 2 then k, tries = k + 1, 0 else tries = tries + 1 end
        ns.After(1.2, step)
    end
    step()
end

-- The raid as JSON for the loot council website: every raider with spec, won items and
-- full gear, the loot master's queue and the session. nil outside a group (and no test).
function Council.RaidExport()
    local test = testRaid()
    if not test and not IsInGroup() then return nil end
    local zone, kind, _, _, _, _, _, mapID = ns.Call(GetInstanceInfo)
    if kind ~= "raid" and kind ~= "party" then zone, mapID = nil, nil end
    local raiders = {}
    for _, x in ipairs(Council.RaidMembers()) do
        local gear = slotMap(x.gear)
        raiders[#raiders + 1] = Council.JsonObject(
            "name", webName(x.key, x.name), "class", textOrNil(x.class), "spec", textOrNil(x.spec),
            "won30", (Council.WonRecent(x.key, 30)), "gearSource", gear and x.source or nil,
            "gearUpdated", gear and timeOrNil(x.t) or nil, "gear", gear)
    end
    local queue = {}
    local source = Council.pending
    if #source == 0 and Council.remoteQueue and (GetTime() - Council.remoteQueue.at) < 6 * 3600 then source = Council.remoteQueue.items end
    for _, it in ipairs(source) do
        local s = Items.String(it) or it
        if type(s) == "string" then queue[#queue + 1] = s end
    end
    local s = Council.session
    if s and s.test and not test then s = nil end
    local session
    if s then
        local items = {}
        for i, item in ipairs(s.items) do
            local list = {}
            for key, c in pairs(s.cand and s.cand[i] or {}) do
                if type(c) == "table" and not NO_ANSWER[c.r or "none"] then
                    local info, order = Council.ResponseInfo(c.r, s)
                    list[#list + 1] = { key = key, c = c, info = info, order = order or 99 }
                end
            end
            -- the answer buttons' order, then by name
            table.sort(list, function(a, b)
                if a.order ~= b.order then return a.order < b.order end
                return a.key < b.key
            end)
            local responses = {}
            for _, x in ipairs(list) do
                local gear = {}
                for _, g in ipairs(type(x.c.g) == "table" and x.c.g or {}) do
                    if type(g) == "string" and g ~= "" then gear[#gear + 1] = g end
                end
                responses[#responses + 1] = Council.JsonObject("name", webName(x.key, x.c.name), "response", textOrNil(x.info.t),
                    "responseKey", textOrNil(x.c.r), "note", type(x.c.n) == "string" and x.c.n or "", "gear", Council.JsonArray(gear))
            end
            local won = item.awarded and s.cand and s.cand[i] and s.cand[i][item.awarded]
            items[#items + 1] = Council.JsonObject("item", item.s,
                "awarded", item.awarded and webName(item.awarded, won and won.name) or nil, "responses", Council.JsonArray(responses))
        end
        session = Council.JsonObject("id", tostring(s.id), "started", timeOrNil(s.started), "items", Council.JsonArray(items))
    end
    local mode = ns.CouncilMode and ns.CouncilMode.Get()
    local obj = Council.JsonObject(
        "format", "lglc-raid", "v", 1, "addon", ns.version, "exported", timeOrNil(ns.Now()), "test", test and true or false,
        "zone", textOrNil(zone) or textOrNil(s and s.zone), "mapID", numOrNil(mapID),
        "lootMode", textOrNil(mode) or (test and "ml" or nil),
        "ml", webName(test and test.ml or Council.LootMasterKey()), "lastBoss", Council.LastBoss() or textOrNil(s and s.boss),
        "raiders", Council.JsonArray(raiders), "queue", Council.JsonArray(queue), "session", session)
    return Council.JsonEncode(obj), obj
end

-- may I export? the loot master, the raid lead and assistants, council members; a test always
function Council.MayExportRaid()
    if testRaid() then return true end
    if not IsInGroup() then return false end
    return Council.MayStart() or Council.IsCouncilMember(Names.Me(), Council.Config())
        or ns.Guild.IsOfficer(Names.Me()) == true
end

-- The button: asks to update old gear first (out of combat), then shows the text to copy
function Council.ExportForWebsite(asked)
    if not testRaid() and not IsInGroup() then ns.Print(L.LCW2_NO_GROUP); return end
    if not Council.MayExportRaid() then ns.Print(L.LCW2_NOT_ALLOWED); return end
    -- not the loot master: ask for the loot master's queue first (answer within a moment)
    if not asked and not testRaid() and not Council.MayStart() then
        Comm.Send("LPQ", {}, "GROUP", { priority = "alert" })
        ns.After(1.5, function() Council.ExportForWebsite(true) end)
        return
    end
    local function show()
        local text = Council.RaidExport()
        if not text then ns.Print(L.LCW2_NO_GROUP); return end
        local old, none = Council.RaidGearStatus()
        local hint = L.LCW2_HINT
        if old + none > 0 then hint = hint .. " " .. L.LCW2_HINT_OLD:format(old, none) end
        ns.Share.ShowText(L.LCW2_TITLE, hint, text)
    end
    local old, none, units = Council.RaidGearStatus()
    if #units == 0 or ns.InCombat() or not ns.Inspect then return show() end
    ns.UI.Confirm({
        title = L.LCW2_TITLE, text = L.LCW2_ASK:format(old, none, #units),
        confirmText = L.LCW2_UPDATE, cancelText = L.LCW2_NOW, onCancel = show,
        onConfirm = function()
            ns.Print(L.LCW2_UPDATING:format(#units))
            Council.UpdateRaidGear(units, show)
        end,
    })
end

-- Manual share: send the history of the last days to the guild
function Council.ShareHistory(days)
    if not IsInGuild() then return 0 end
    local list = historyRange(days or 30)
    -- others only take records we gave out ourselves, unless we are an officer
    if not ns.Guild.IsOfficer(Names.Me()) then
        local mine = {}
        for _, r in ipairs(list) do if Names.Same(r.by, Names.Me()) then mine[#mine + 1] = r end end
        list = mine
    end
    local batch = {}
    for _, r in ipairs(list) do
        batch[#batch + 1] = r
        if #batch == 20 then Comm.Send("HB", { list = batch }, "GUILD", { priority = "bulk" }); batch = {} end
    end
    if #batch > 0 then Comm.Send("HB", { list = batch }, "GUILD", { priority = "bulk" }) end
    ns.Print(L.LC_HISTORY_SHARED:format(#list))
    return #list
end

-- History batches: in the guild channel only records the sender gave out as
-- loot master (officers may share everything); by whisper only as the answer
-- to our own request, from the one member who answered it.
Comm.Register("HB", function(data, sender, channel)
    if type(data.list) ~= "table" then return end
    local req, officer
    if channel == "GUILD" then
        officer = ns.Guild.IsOfficer(sender)
    elseif channel == "WHISPER" then
        if not ns.Guild.IsMember(sender) then return end
        req = Comm.Expected("lc-history-sync", sender)
        if not req then return end
        Comm.StillExpect("lc-history-sync", 120)
    else
        return
    end
    local added = 0
    for i, raw in ipairs(data.list) do
        if i > 20 then break end
        local r = cleanRecord(raw)
        local ok = r ~= nil
        if ok and channel == "GUILD" then ok = officer or Names.Same(r.by, sender) end
        if ok and req then
            ok = r.t > (req.since or 0) and (req.count or 0) < 400
            if ok then req.count = (req.count or 0) + 1 end
        end
        -- an entry we have, corrected since
        local old = r and type(r.et) == "number" and (req or ok) and Council.FindRecord(r.id)
        if old and r.et > (tonumber(old.et) or 0) and r.et <= ns.Now() + FUTURE and deleteValid(r.eb, old) then
            Council.ReplaceRecord(old, r, true)
            ok = false
        end
        if ok and historyAdd(r) then added = added + 1 end
    end
    if added > 0 then ns.Debounce("lc-history-redraw", 0.5, function() if Council.ForgetEvenings then Council.ForgetEvenings() end; ns.Window.Refresh("council") end) end
end)

-- when the newest correction we know was made
function Council.LastEdit()
    local t = 0
    for _, r in ipairs(ns.Database.Guild().lootHistory) do t = math.max(t, tonumber(r.et) or 0) end
    return t
end

-- What versions before the comparison by days (HistorySync.lua) ask after login: entries newer
-- than theirs; one member answers
Comm.Register("HQ", function(data, sender, channel, raw)
    if not IsInGuild() or channel ~= "GUILD" or not ns.CouncilSync.Idle() then return end
    local since = tonumber(data.since) or 0
    local newer = {}
    for _, r in ipairs(ns.Database.Guild().lootHistory) do if (r.t or 0) > since then newer[#newer + 1] = r end end
    -- older entries corrected since the newest correction they know (addons that ask for it)
    local known, fixed = tonumber(data.et), 0
    for _, r in ipairs(known and ns.Database.Guild().lootHistory or {}) do
        if (r.t or 0) <= since and (tonumber(r.et) or 0) > known and fixed < 60 then fixed = fixed + 1; newer[#newer + 1] = r end
    end
    if #newer == 0 then return end
    Comm.ReplyOnce("lchist:" .. sender, 4, 14, function()
        Comm.Send("HA", { to = sender }, "GUILD", { priority = "alert" })
        -- deletions first, so the records that follow are already filtered
        local rm = {}
        for k, x in pairs(removedStore()) do
            if type(x) == "table" and x.by and (x.t or 0) > since - 30 * 86400 and #rm < 200 then rm[#rm + 1] = { k = k, by = x.by, t = x.t } end
        end
        if #rm > 0 then Comm.Send("HR", { r = rm }, "WHISPER", { target = raw, priority = "bulk" }) end
        local batch = {}
        for i, r in ipairs(newer) do
            if i > 400 then break end
            batch[#batch + 1] = r
            if #batch == 20 then Comm.Send("HB", { list = batch }, "WHISPER", { target = raw, priority = "bulk" }); batch = {} end
        end
        if #batch > 0 then Comm.Send("HB", { list = batch }, "WHISPER", { target = raw, priority = "bulk" }) end
    end)
end)
Comm.Register("HA", function(data, sender)
    if not data.to then return end
    Comm.Answered("lchist:" .. data.to)
    if Names.Same(data.to, Names.Me()) then Comm.Expected("lc-history-sync", sender) end
end)

ns.On("LG_READY", function()
    local store, now = removedStore(), ns.Now()
    for k, x in pairs(store) do
        if type(x) ~= "table" or (x.t or 0) < now - REMOVED_KEEP then store[k] = nil end
    end
end)
function Council.AskNewer()
    if not IsInGuild() then return end
    local newest = 0
    for _, r in ipairs(ns.Database.Guild().lootHistory) do newest = math.max(newest, r.t or 0) end
    Comm.Expect("lc-history-sync", 180, { since = newest })
    Comm.Send("HQ", { since = newest, et = Council.LastEdit() }, "GUILD", { priority = "bulk" })
end

---------------------------------------------------------------------------
-- A session with sample answers for the previews in the settings (never sent,
-- never Council.session): the real windows draw it with the current settings
---------------------------------------------------------------------------
function Council.SampleSession(view, answered)
    local cfg = Council.Config()
    local me = Names.Me()
    local s = newSession({
        id = "preview", ml = me, council = { me, Names.Key(Council.TEST_COUNCIL[1]), Names.Key(Council.TEST_COUNCIL[2]) },
        responses = cfg.responses, timeout = cfg.timeout or 300, multiVote = cfg.multiVote, selfVote = cfg.selfVote,
        hideVotes = cfg.hideVotes, sets = Council.SessionSets(cfg), view = view,
        items = {
            { s = Council.TestItems()[1], ty = Council.ItemType(Council.TestItems()[1]), x = 6720 },
            { s = Council.TestItems()[2] or TEST_ITEMS[2], ty = "gear", x = 720 },
            { s = Council.TestItems()[3] or TEST_ITEMS[3], ty = "gear", x = 3900 },
        },
    }, true)
    s.preview = true
    s.receivedAt = GetTime() - 11
    -- six players with answers in the order of the buttons, two votes on the first
    for i = 1, #s.items do
        local list = Council.ItemResponses(s, i)
        for f = 1, 6 do
            local name = Council.TEST_NAMES[f]
            local r = list[math.min(#list, ((f + i) % #list) + 1)]
            s.cand[i][Names.Key(name)] = { r = r.k, name = name, c = Council.TEST_CLASSES[f], il = 62 + f, g = { TEST_ITEMS[(f % #TEST_ITEMS) + 1] },
                n = f == 2 and L.LC_TEST_NOTE or nil, t = ns.Now(), roll = 10 + f * 13 }
        end
        local first = Names.Key(Council.TEST_NAMES[1])
        s.votes[i][first] = { [Names.Key(Council.TEST_COUNCIL[1])] = true, [Names.Key(Council.TEST_COUNCIL[2])] = true }
    end
    if answered then s.mine[2] = (Council.ItemResponses(s, 2)[2] or {}).k end
    return s
end

---------------------------------------------------------------------------
-- The raid's loading screen (Loot tab banner): the game's own picture, found
-- by name; a raid without one falls back to the raid map strip of the window.
---------------------------------------------------------------------------
local LS_DIR = "Interface\\Glues\\LoadingScreens\\"
local LS_KNOWN = {
    ["onyxia's lair"] = { "LoadScreenOnyxiasLair", "LoadScreenOnyxiaLair", "LoadScreenOnyxia" },
    ["molten core"] = { "LoadScreenMoltenCore" },
    ["blackwing lair"] = { "LoadScreenBlackwingLair", "LoadScreenBlackWingLair" },
    ["zul'gurub"] = { "LoadScreenZulGurub" },
    ["naxxramas"] = { "LoadScreenNaxxramas" },
    ["hyjal summit"] = { "LoadScreenHyjal", "LoadScreenHyjalSummit", "LoadScreenCavernsOfTime" },
    ["mount hyjal"] = { "LoadScreenHyjal", "LoadScreenMountHyjal", "LoadScreenCavernsOfTime" },
    ["the barrow deeps"] = { "LoadScreenBarrowDeeps", "LoadScreenTheBarrowDeeps", "LoadScreenBarrowDens" },
}
local lsCache = {}
function Council.LoadScreenCandidates(zone)
    local key = type(zone) == "string" and zone:lower() or ""
    local out = {}
    for _, n in ipairs(LS_KNOWN[key] or LS_KNOWN["the " .. key] or {}) do out[#out + 1] = n end
    -- from the name: "Onyxia's Lair" -> OnyxiasLair (with and without "The")
    local camel = (zone or ""):gsub("[^%w%s]", ""):gsub("(%w)(%w*)", function(a, b) return a:upper() .. b end):gsub("%s+", "")
    if camel ~= "" then
        out[#out + 1] = "LoadScreen" .. camel
        if camel:find("^The") then out[#out + 1] = "LoadScreen" .. camel:sub(4) end
        out[#out + 1] = "LoadScreen" .. camel .. "Wide"
    end
    return out
end
-- the path that the game knows (tested on `tex`), or nil; remembered per zone
function Council.LoadScreen(zone, tex)
    if not zone or not tex then return nil end
    if lsCache[zone] ~= nil then return lsCache[zone] or nil end
    for _, name in ipairs(Council.LoadScreenCandidates(zone)) do
        local path = LS_DIR .. name
        local ok, set = pcall(tex.SetTexture, tex, path)
        local id = ok and tex.GetTextureFileID and tex:GetTextureFileID() or nil
        if ok and set ~= false and (id == nil and not tex.GetTextureFileID or (id and id ~= 0)) then
            lsCache[zone] = path
            return path
        end
    end
    lsCache[zone] = false
    return nil
end
