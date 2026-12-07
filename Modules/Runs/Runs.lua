-- Speedruns: dungeon (and raid) runs from the first pull to the end boss.
-- A run is armed when you enter a known instance and starts with the first
-- fight (option: when entering). Every boss kill is a split; the end boss
-- (Modules/Runs/Data.lua) finishes it. Deaths in the group are counted
-- (Modules/DeathWatch.lua) and can add a penalty to the time (setting).
-- The run survives /reload and short trips outside (30 min).
--   char.runs.active   the run in progress
--   char.runs.history  own finished runs (newest last, 100)
-- Guild records, plausibility and sync: Modules/Runs/Sync.lua.
local _, ns = ...
local Runs = ns.NewModule("runs")
ns.Runs = Runs
local L, Names, Data = ns.L, ns.Names, ns.RunsData

local CONTINUE = 1800     -- back inside within 30 min: the same run
local MAX_RUN = 6 * 3600  -- still going after 6 hours: nobody runs it any more
local MAX_HISTORY = 100

function Runs.Settings()
    local s = ns.Database.Settings()
    s.runs = s.runs or {}
    local r = s.runs
    local defaults = { enabled = true, raids = true, startOn = "pull", penalty = 0, compare = "guild", timer = false,
        splits = true, hideCombat = false, share = true, announce = false, accept = true, scale = 1, rows = 6 }
    for k, v in pairs(defaults) do if r[k] == nil then r[k] = v end end
    r.learned = nil
    -- 1.0.90 (Ben): the timer is off by default (once for everyone)
    if not r.timerOff then r.timerOff = true; r.timer = false end
    -- 1.1.7: record toasts off by default (once for everyone); on, they only come for a new best time
    if not r.announceOff then r.announceOff = true; r.announce = false end
    return r
end

local function on() return ns.Database.Settings().modules.runs ~= false and Runs.Settings().enabled end

function Runs.Store()
    local char = ns.Database.Char()
    char.runs = char.runs or {}
    char.runs.history = char.runs.history or {}
    return char.runs
end
function Runs.Active() return Runs.Store().active end
-- a run really going on: started (first pull), not over and we are inside its instance
function Runs.Live(run)
    run = run or Runs.Active()
    return run ~= nil and run.start ~= nil and not run.fin and not run.out and Runs.Here() == run.i
end

-- the penalty that counts for displayed times (own setting, same for every record)
function Runs.Penalty() return math.max(0, math.min(60, tonumber(Runs.Settings().penalty) or 0)) end
-- final time of a record: raw time plus penalty per death
function Runs.Final(r) return (r.raw or 0) + (r.d or 0) * Runs.Penalty() end

function Runs.Format(sec)
    sec = math.max(0, math.floor((sec or 0) + 0.5))
    local h, m, s = math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
    return ("%d:%02d"):format(m, s)
end
-- "-0:14" / "+0:08"
function Runs.Delta(sec)
    if not sec then return "" end
    local sign = sec < 0 and "-" or "+"
    return sign .. Runs.Format(math.abs(sec))
end

---------------------------------------------------------------------------
-- The group: key, class, role (T/H/D)
---------------------------------------------------------------------------
local ROLE = { TANK = "T", HEALER = "H", DAMAGER = "D" }
function Runs.Group()
    local list = {}
    for unit, key in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        local role = ROLE[ns.Call(UnitGroupRolesAssigned, unit) or ""]
        if not role and Names.Same(key, Names.Me()) and ns.QoL and ns.QoL.WantedRole then role = ROLE[ns.QoL.WantedRole() or ""] end
        list[#list + 1] = { k = key, c = type(class) == "string" and class or nil, r = role or "D" }
    end
    if #list == 0 then
        local _, class = ns.Call(UnitClass, "player")
        list[1] = { k = Names.Me(), c = class, r = "D" }
    end
    table.sort(list, function(a, b) return a.k < b.k end)
    return list
end

---------------------------------------------------------------------------
-- Instance tracking
---------------------------------------------------------------------------
local function here()
    local inside, kind = ns.Call(IsInInstance)
    if inside ~= true or (kind ~= "party" and kind ~= "raid") then return nil end
    local name, _, _, _, _, _, _, inst = ns.Call(GetInstanceInfo)
    if not ns.Num(inst) then return nil end
    return inst, kind, type(name) == "string" and name or nil
end
Runs.Here = here

local function closeLeftover(run)
    -- unfinished runs with kills stay in the history (not on any leaderboard)
    if run then run.eng, run.reset = nil, nil end
    if run and not run.fin and #(run.s or {}) > 0 and run.start then
        run.raw = (run.last or ns.Now()) - run.start
        run.t = run.last or ns.Now()
        run.ok = false
        Runs.AddHistory(run)
        -- the guild sees invalid runs too (leaderboard › Show invalid)
        if run.w then ns.RunsSync.ShareInvalid(Runs.Record(run)) end
    end
end

function Runs.AddHistory(rec)
    local h = Runs.Store().history
    h[#h + 1] = rec
    while #h > MAX_HISTORY do table.remove(h, 1) end
    ns.Fire("LG_RUNS")
end

-- a run stops counting (once; it still runs and lands in the history):
-- "joined" someone joined the group, "left" we left the instance alive,
-- "reset" creatures of another copy of the instance (it was reset)
function Runs.Void(run, why, who)
    if not run or run.fin or run.x then return end
    run.x, run.xn = why, who
    ns.Print(L.RUN_VOID:format(Runs.WhyText(why, who, run.w)))
    ns.Fire("LG_RUNS")
end
function Runs.WhyText(why, who, wing)
    if why == "joined" then return L.RUN_WHY_JOINED:format(who and Names.Display(who) or "?") end
    if why == "level" then return L.RUN_WHY_LEVEL:format(Runs.LevelCap(wing) or 0, who or "?") end
    if why == "left" then return L.RUN_WHY_LEFT end
    if why == "reset" then return L.RUN_WHY_RESET end
    return tostring(why)
end

function Runs.Check()
    local store = Runs.Store()
    local run = store.active
    local inst, kind, name = here()
    -- six hours: closed (in the history, on no leaderboard)
    if run and run.start and not run.fin and ns.Now() - run.start > MAX_RUN then
        closeLeftover(run); store.active = nil; run = nil
    end
    -- only instances with known bosses (Modules/Runs/Data.lua)
    if not on() or not inst or not Data.BY_INST[inst] or (kind == "raid" and not Runs.Settings().raids) then
        if run and run.reset then
            -- the dungeon was reset while we were inside: leaving ends the run
            closeLeftover(run); store.active = nil
            ns.Fire("LG_RUNS")
            return
        end
        if run then
            -- out of the instance while alive (hearthstone, portal, walked out): the run
            -- no longer counts; dead (released, corpse run) is fine
            if on() and run.start and not run.fin and not run.out and ns.Call(UnitIsDeadOrGhost, "player") ~= true then
                Runs.Void(run, "left")
            end
            run.out = run.out or ns.Now()
            if run.fin or ns.Now() - run.out > CONTINUE then closeLeftover(run); store.active = nil end
        end
        ns.Fire("LG_RUNS")
        return
    end
    if run and run.i == inst and not run.fin and (not run.out or ns.Now() - run.out < CONTINUE) then
        run.out = nil
        ns.Fire("LG_RUNS")
        return
    end
    closeLeftover(run)
    run = { id = ("%s:%d:%d"):format(Names.Me() or "?", inst, ns.Now()), i = inst, k = kind, n = name or Data.InstanceName(inst),
        s = {}, d = 0, dk = {}, entered = ns.Now(), v = ns.version }
    store.active = run
    -- walked in on a fight (mobs from outside still on someone): that is no pull,
    -- the clock starts with the next one
    run.calm = not Runs.Fighting()
    -- damage meter totals before the first pull (DPS/HPS of the run: Modules/Runs/Sync.lua)
    if ns.RunsMeter and not ns.InCombat() then ns.RunsMeter.Snapshot(run) end
    if ns.Stats and ns.Stats.NewRun then ns.Stats.NewRun() end
    Runs.OnRoom()
    if Runs.Settings().startOn == "enter" then Runs.Start() end
    ns.Fire("LG_RUNS")
end

function Runs.Start()
    local run = Runs.Active()
    if not run or run.start or run.fin then return end
    run.start = ns.Now()
    run.startGT = GetTime()
    run.g = Runs.Group()
    run.calm = nil
    -- the levels at the start (a level-up during the run is fine)
    run.lv = {}
    for unit, key in ns.GroupUnits() do
        local lv = ns.Call(UnitLevel, unit)
        if ns.Num(lv) and lv ~= 0 then run.lv[key] = lv end
    end
    Runs.CheckLevels(run)
    ns.Fire("LG_RUNS")
end

---------------------------------------------------------------------------
-- Level limit: a run counts while nobody of the group was more than 3 levels
-- above the dungeon's level at the start (a 60 in Ragefire Chasm is no record)
---------------------------------------------------------------------------
local LEVEL_GRACE = 3
function Runs.LevelCap(wing)
    local d = wing and Data.BY_KEY[wing]
    return d and d.level and d.level + LEVEL_GRACE or nil
end
-- the wing a run is in for sure (its first boss, a room only it has, or the
-- only one of the instance)
local function wingOf(run)
    if run.w then return run.w end
    local list = Data.BY_INST[run.i] or {}
    return #list == 1 and list[1].key or nil
end
function Runs.CheckLevels(run)
    if not run or run.fin or not run.lv then return end
    -- the wing changed (a room guessed it, the first boss tells): judged again
    if run.x == "level" then run.x, run.xn = nil, nil end
    local cap = Runs.LevelCap(wingOf(run))
    if not cap then return end
    local over = {}
    for key, lv in pairs(run.lv) do
        -- -1: far above (shown as "??")
        if lv == -1 or lv > cap then over[#over + 1] = ("%s (%s)"):format(Names.Display(key):match("^(%S+)") or key, lv == -1 and "??" or lv) end
    end
    if #over == 0 then return end
    table.sort(over)
    local who = table.concat(over, ", ")
    if #who > 40 then who = who:sub(1, 37) .. "..." end
    Runs.Void(run, "level", who)
end

---------------------------------------------------------------------------
-- Wings of one instance (Scarlet Monastery, Dire Maul, Stratholme, Blackrock
-- Spire) by the room the group is in: a room only one wing has tells the wing
-- before the first boss (timer, reference, level limit). The first boss still
-- decides. Rooms are the game's subzone texts: English ones known here, every
-- client also learns its own (German too) from finished runs.
---------------------------------------------------------------------------
local ROOMS = {
    smgy = { "Chamber of Atonement", "Forlorn Cloister", "Honor's Tomb" },
    smlib = { "Huntsman's Cloister", "Gallery of Treasures", "Athenaeum" },
    smarm = { "Training Grounds", "Footman's Armory", "Crusader's Armory", "Hall of Champions" },
    smcath = { "Chapel Gardens", "Crusader's Chapel" },
    dme = { "Warpwood Quarter" }, dmw = { "Capital Gardens" }, dmn = { "Gordok Commons" },
}
local function norm(s) return type(s) == "string" and s:lower():gsub("[^%w]", "") or "" end
local roomWing
local function learnedRooms()
    ns.db.runRooms = type(ns.db.runRooms) == "table" and ns.db.runRooms or {}
    return ns.db.runRooms
end
function Runs.WingByRoom(inst, room)
    local n = norm(room)
    if n == "" or #(Data.BY_INST[inst] or {}) < 2 then return nil end
    if not roomWing then
        roomWing = {}
        for key, list in pairs(ROOMS) do for _, r in ipairs(list) do roomWing[norm(r)] = key end end
    end
    local key = roomWing[n]
    if not key then
        local own = learnedRooms()[inst]
        key = own and own[n] or nil
        if key == false then key = nil end
    end
    local d = key and Data.BY_KEY[key]
    return d and d.inst == inst and key or nil
end
-- a finished run: its rooms belong to its wing (a room seen in two wings belongs to none)
local function learnRooms(run)
    if not run.rooms or not run.w or #(Data.BY_INST[run.i] or {}) < 2 then return end
    local all = learnedRooms()
    all[run.i] = all[run.i] or {}
    local own = all[run.i]
    for n in pairs(run.rooms) do
        if own[n] == nil then own[n] = run.w
        elseif own[n] ~= run.w then own[n] = false end
    end
end
function Runs.OnRoom()
    local run = Runs.Active()
    if not run or run.fin or here() ~= run.i then return end
    local room = ns.Call(GetSubZoneText)
    if type(room) ~= "string" or room == "" or ns.IsSecret(room) then return end
    run.rooms = run.rooms or {}
    run.rooms[norm(room)] = true
    -- a wing told by a boss stays
    if run.w and not run.wRoom then return end
    local key = Runs.WingByRoom(run.i, room)
    if not key or key == run.w then return end
    run.w, run.wRoom = key, true
    Runs.CheckLevels(run)
    ns.Fire("LG_RUNS")
end
ns.On("ZONE_CHANGED", function() ns.Safe(Runs.OnRoom) end)
ns.On("ZONE_CHANGED_INDOORS", function() ns.Safe(Runs.OnRoom) end)

-- anyone of the group fighting in here (members far away – still outside –
-- do not count: their fight is no pull)
function Runs.Fighting()
    if ns.Call(UnitAffectingCombat, "player") == true then return true end
    for unit in ns.GroupUnits() do
        if unit ~= "player" and ns.Call(UnitIsVisible, unit) == true and ns.Call(UnitAffectingCombat, unit) == true then return true end
    end
    return false
end

-- waiting for the first pull: the clock starts the moment anyone of the group
-- (not only we) gets into a fight here – checked 5× a second, only then
local armed = CreateFrame("Frame")
local armedAcc = 0
armed:Hide()
armed:SetScript("OnUpdate", ns.Timed("update", "pull watch > Runs", function(self, elapsed)
    armedAcc = armedAcc + elapsed
    if armedAcc < 0.2 then return end
    armedAcc = 0
    local run = Runs.Active()
    if not run or run.start or run.fin or here() ~= run.i then self:Hide(); return end
    local fighting = Runs.Fighting()
    if not run.calm then
        if not fighting then run.calm = true end
    elseif fighting then
        Runs.Start()
        self:Hide()
    end
end))

-- seconds since the start (GetTime precision within the session)
function Runs.Elapsed(run)
    run = run or Runs.Active()
    if not run or not run.start then return 0 end
    if run.fin then return run.raw or 0 end
    if run.startGT and run.startGT <= GetTime() then
        local sess = GetTime() - run.startGT
        -- after a /reload startGT is gone; server time is the truth then
        if math.abs(sess - (ns.Now() - run.start)) < 5 then return sess end
    end
    return ns.Now() - run.start
end

ns.On("PLAYER_ENTERING_WORLD", function() ns.After(2, Runs.Check) end)
ns.On("ZONE_CHANGED_NEW_AREA", function() ns.After(2, Runs.Check) end)
ns.On("PLAYER_REGEN_DISABLED", function()
    local run = Runs.Active()
    if run and not run.start and run.calm and here() == run.i then Runs.Start() end
end)

---------------------------------------------------------------------------
-- Bosses and deaths
---------------------------------------------------------------------------
-- a new copy of the dungeon while a run goes on (a boss it already killed is
-- pulled again): the old run is over, a new one starts with this pull
function Runs.NewCopy()
    local store = Runs.Store()
    local run = store.active
    if not run then return end
    if not run.fin then run.x = run.x or "reset" end
    closeLeftover(run)
    store.active = nil
    ns.Print(L.RUN_NEW_COPY)
    Runs.Check()
end

ns.On("ENCOUNTER_START", function(_, encounterID)
    local run = Runs.Active()
    if not run or ns.IsSecret(encounterID) then return end
    if run.start and ns.Num(encounterID) then
        for _, sp in ipairs(run.s or {}) do
            if sp.e == encounterID then Runs.NewCopy(); run = Runs.Active(); break end
        end
    end
    if not run or run.fin then return end
    -- a boss pull always starts the clock
    if not run.start then Runs.Start() end
    run.p = run.p or {}
    local key = tostring(encounterID)
    run.p[key] = (run.p[key] or 0) + 1
    -- the boss in fight: highlighted in the timer with its pull time
    run.eng = { e = encounterID, at = GetTime() }
    ns.Fire("LG_RUNS")
end)

-- "<dungeon> has been reset." (or "Cannot reset <dungeon>. There are players
-- still inside", which resets it for everyone outside): outside the run is
-- over now (back in: a fresh run); inside it ends when we leave
local function resetPattern(fmt)
    if type(fmt) ~= "string" or not fmt:find("%%s") then return nil end
    local p = fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0")
    return "^" .. p:gsub("%%%%s", "(.+)") .. "$"
end
local RESET_LINES
ns.On("CHAT_MSG_SYSTEM", function(_, msg)
    if type(msg) ~= "string" or ns.IsSecret(msg) then return end
    local run = Runs.Active()
    if not run or not run.start then return end
    if not RESET_LINES then
        RESET_LINES = {}
        for _, f in ipairs({ _G.INSTANCE_RESET_SUCCESS or "%s has been reset.", _G.INSTANCE_RESET_FAILED or "Cannot reset %s.  There are players still inside the instance.",
            _G.INSTANCE_RESET_FAILED_OFFLINE }) do
            local p = resetPattern(f)
            if p then RESET_LINES[#RESET_LINES + 1] = p end
        end
    end
    local name
    for _, p in ipairs(RESET_LINES) do name = msg:match(p); if name then break end end
    if not name or (name ~= run.n and name ~= Data.InstanceName(run.i)) then return end
    if here() == run.i then
        run.reset = true
    else
        local store = Runs.Store()
        if not run.fin then run.x = run.x or "reset" end
        closeLeftover(run)
        store.active = nil
        ns.Print(L.RUN_RESET_SEEN)
        ns.Fire("LG_RUNS")
    end
end)

-- a boss died: by its encounter (ENCOUNTER_END) or seen dead (NPC ID). Splits use
-- the English boss name of the data, the same on every client.
function Runs.Kill(encounterID, name, npcID)
    local run = Runs.Active()
    if not run or run.fin or not run.start then return end
    local boss = Data.Boss(run.i, encounterID, name, npcID)
    if not boss then return end
    for _, sp in ipairs(run.s) do if sp.b == boss.n then return end end
    local t = math.floor(Runs.Elapsed(run) + 0.5)
    run.s[#run.s + 1] = { e = ns.Num(encounterID) and encounterID or 0, b = boss.n, s = t }
    run.last = ns.Now()
    -- the wing: the one of the first boss (wings of one instance share no boss);
    -- it wins over a wing guessed from a room
    if not run.w or run.wRoom then
        local changed = run.w ~= boss.wing.key
        run.w, run.wRoom = boss.wing.key, nil
        if changed or run.x == nil then Runs.CheckLevels(run) end
    end
    -- the run ends with the last required boss (full clear, rares not needed): The
    -- Deadmines end with Cookie when he dies after VanCleef
    if Data.Complete(run.w, run.s) then Runs.Finish(Data.BY_KEY[run.w]); return end
    if boss.final and not run.toldMissing then
        run.toldMissing = true
        ns.Print(L.RUN_MISSING:format(table.concat(Runs.MissingNames(run), ", ")))
    end
    ns.Fire("LG_RUNS")
end

-- required bosses not killed yet, shown in the client's language
function Runs.MissingNames(rec)
    local out = {}
    for _, n in ipairs(Data.Missing(rec.w, rec.s)) do out[#out + 1] = Data.BossName(n) end
    return out
end

-- verified, checked again on every read: old records with only the end boss
-- still carry ok = true in the history
function Runs.Valid(rec)
    return rec.ok ~= false and rec.x == nil and rec.w ~= nil and Data.Complete(rec.w, rec.s)
end

-- why a run does not count (nil = verified): left early, bosses missing or a failed check
function Runs.Invalid(rec)
    if Runs.Valid(rec) then return nil end
    local missing = rec.w and Runs.MissingNames(rec) or {}
    local head = rec.entered and L.RUN_TAG_UNFINISHED or L.RUN_TAG_INVALID
    if rec.x then return L.RUN_TAG_INVALID, Runs.WhyText(rec.x, rec.xn, rec.w) end
    if #missing > 0 then return head, L.RUN_WHY_MISSING:format(table.concat(missing, ", ")) end
    local _, why = ns.RunsSync.Valid(rec)
    if why == "time" then return head, L.RUN_WHY_TIME end
    return head, L.RUN_WHY_CHECK:format(tostring(why or "?"))
end

---------------------------------------------------------------------------
-- Bosses without ENCOUNTER_END: seen dead as target, focus or boss frame, a
-- kill of the group (PARTY_KILL) or a corpse we loot. The unit events are
-- registered only while a run goes on inside its instance.
---------------------------------------------------------------------------
local watch = CreateFrame("Frame")
local watching = false
local UNITS = { { "target", "focus" }, { "boss1", "boss2" }, { "boss3", "boss4" }, { "boss5", "mouseover" } }
local unitFrames = {}
for i = 1, #UNITS do unitFrames[i] = CreateFrame("Frame") end

-- the copy of the instance: creature GUIDs carry it ("Creature-0-server-
-- instance-copy-npc-spawn"). Creatures of another copy during the run: the
-- instance was reset (or the group swapped copies) – the run does not count.
function Runs.SeeGuid(guid)
    local run = Runs.Active()
    if not run or run.fin or not run.start then return end
    local inst, copy = Data.CopyFromGuid(guid)
    if not inst or inst ~= run.i then return end
    if not run.zu then run.zu = copy
    elseif run.zu ~= copy then Runs.Void(run, "reset") end
end

local function checkUnit(unit)
    local guid = ns.Call(UnitGUID, unit)
    Runs.SeeGuid(guid)
    if ns.Call(UnitIsDead, unit) ~= true then return end
    local npc = Data.NpcFromGuid(guid)
    if npc then Runs.Kill(nil, nil, npc) end
end
local timedCheck = ns.Timed("event", "boss units > Runs", function(_, _, unit) ns.Safe(checkUnit, unit) end)
for _, f in ipairs(unitFrames) do f:SetScript("OnEvent", timedCheck) end
watch:SetScript("OnEvent", ns.Timed("event", "kills/target > Runs", function(_, event, ...)
    if event == "PARTY_KILL" then
        local _, guid = ...
        ns.Safe(Runs.SeeGuid, guid)
        local npc = Data.NpcFromGuid(guid)
        if npc then ns.Safe(Runs.Kill, nil, nil, npc) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        ns.Safe(checkUnit, "target")
    end
end))

function Runs.Watch(on)
    if on == watching then return end
    watching = on
    if on then
        for i, pair in ipairs(UNITS) do
            if unitFrames[i].RegisterUnitEvent then pcall(unitFrames[i].RegisterUnitEvent, unitFrames[i], "UNIT_HEALTH", pair[1], pair[2]) end
        end
        pcall(watch.RegisterEvent, watch, "PARTY_KILL")
        watch:RegisterEvent("PLAYER_TARGET_CHANGED")
    else
        for _, f in ipairs(unitFrames) do f:UnregisterAllEvents() end
        watch:UnregisterAllEvents()
    end
end

-- loot from a corpse: whose corpse (only during a run)
ns.On("LOOT_OPENED", function()
    if not watching or not GetLootSourceInfo then return end
    for slot = 1, (ns.Call(GetNumLootItems) or 0) do
        local src = { ns.Call(GetLootSourceInfo, slot) }
        for i = 1, #src, 2 do
            local npc = Data.NpcFromGuid(src[i])
            if npc then Runs.Kill(nil, nil, npc) end
        end
    end
end)

ns.On("LG_RUNS", function()
    local run = Runs.Active()
    local inside = run ~= nil and not run.fin and Runs.Here() == run.i
    Runs.Watch(inside and run.start ~= nil)
    armed:SetShown(inside and not run.start and Runs.Settings().startOn ~= "enter")
end)

-- nobody may join during a run (leaving is fine): a new player voids it
ns.On("GROUP_ROSTER_UPDATE", function()
    local run = Runs.Active()
    if not run or run.fin or not run.start or run.x or not run.g then return end
    local start = {}
    for _, m in ipairs(run.g) do start[m.k] = true end
    for _, key in ns.GroupUnits() do
        local known = start[key]
        if not known then for k in pairs(start) do if Names.Same(k, key) then known = true; break end end end
        if not known then Runs.Void(run, "joined", key); return end
    end
end)

ns.On("ENCOUNTER_END", function(_, encounterID, name, _, _, success)
    local run = Runs.Active()
    if run and run.eng then run.eng = nil; ns.Fire("LG_RUNS") end
    if ns.IsSecret(success) or ns.IsSecret(name) or success ~= 1 then return end
    Runs.Kill(encounterID, name)
end)

function Runs.Died(key)
    local run = Runs.Active()
    if not run or run.fin or not run.start or not key then return end
    if here() ~= run.i then return end
    run.d = (run.d or 0) + 1
    run.dk[key] = (run.dk[key] or 0) + 1
    ns.Fire("LG_RUNS")
end
ns.On("LG_DEATH", function(_, key) Runs.Died(key) end)
-- alone there is no group to watch
ns.On("PLAYER_DEAD", function() if not IsInGroup() then Runs.Died(Names.Me()) end end)

---------------------------------------------------------------------------
-- Finish
---------------------------------------------------------------------------
-- the record that is shared and stored (no session fields)
function Runs.Record(run)
    return { id = run.id, w = run.w, i = run.i, k = run.k, t = run.t, raw = run.raw, d = run.d or 0, s = run.s, g = run.g,
        by = Names.Me(), v = run.v or ns.version, ok = run.ok, x = run.x, xn = run.xn }
end

function Runs.Finish(wing)
    local run = Runs.Active()
    if not run or run.fin then return end
    -- the time is the end boss split (the same second for everyone in the group)
    local last = run.s[#run.s]
    run.raw = last and last.s or math.floor(Runs.Elapsed(run) + 0.5)
    run.fin = true
    run.w = wing.key
    run.t = ns.Now()
    -- the group of the start (nobody joined: else the run does not count); roles
    -- picked during the run are kept
    if not run.g or #run.g == 0 then run.g = Runs.Group() end
    learnRooms(run)
    local rec = Runs.Record(run)
    rec.ok = ns.RunsSync.Valid(rec) == true
    run.ok = rec.ok
    local pbBefore = Runs.Best(rec.w, "pb")
    Runs.AddHistory(rec)
    Runs.Store().active = nil
    if rec.ok then
        local guildBefore = Runs.Best(rec.w, "guild")
        ns.RunsSync.AddRecord(rec, true)
        Runs.Celebrate(rec, pbBefore, guildBefore)
        if ns.Achievements then ns.Achievements.RunFinished(rec, pbBefore) end
    else
        ns.RunsSync.ShareInvalid(rec)
    end
    -- DPS/HPS from the client's meter once combat is over (shared records get them later)
    if ns.RunsMeter then ns.RunsMeter.After(rec, run.m0) end
    ns.Fire("LG_RUNS")
    return rec
end

-- toast for a new best time (the guild's record; a personal best alone stays quiet)
function Runs.Celebrate(rec, pb, guild)
    if not Runs.Settings().announce then return end
    local final = Runs.Final(rec)
    local isGuild = not guild or final < Runs.Final(guild)
    if not isGuild then return end
    local ref = guild
    local kicker = L.RUN_NEW_GUILD
    local lines = { L.RUN_TOAST_DEATHS:format(rec.d or 0) }
    if ref then lines[#lines + 1] = L.RUN_TOAST_BEAT:format(Runs.Format(Runs.Final(ref) - final)) end
    ns.UI.Toast(kicker, L.RUN_TOAST_TEXT:format(Data.Name(rec.w), Runs.Format(final)), nil,
        { kicker = kicker, big = true, lines = lines, sound = "milestone",
          action = function() ns.Window.Show("runs") end, actionText = L.RUN_TOAST_CLICK, page = "runs" })
end

---------------------------------------------------------------------------
-- Records: own history and guild list
---------------------------------------------------------------------------
-- verified records of a wing: "pb" (own, all characters of the account) or "guild"
function Runs.Records(wing, which)
    local out = {}
    if which == "pb" then
        for _, char in pairs(ns.db.chars or {}) do
            for _, r in ipairs(type(char.runs) == "table" and char.runs.history or {}) do
                if Runs.Valid(r) and (not wing or r.w == wing) then out[#out + 1] = r end
            end
        end
    else
        for _, r in ipairs(ns.RunsSync.List()) do
            if (not wing or r.w == wing) and Runs.Valid(r) then out[#out + 1] = r end
        end
    end
    table.sort(out, function(a, b)
        local fa, fb = Runs.Final(a), Runs.Final(b)
        if fa ~= fb then return fa < fb end
        return (a.t or 0) < (b.t or 0)
    end)
    return out
end

function Runs.Best(wing, which) return Runs.Records(wing, which)[1] end

-- runs that do not count, newest first: "pb" = own (all characters), "guild" =
-- shared invalid runs of the guild plus the own ones
function Runs.Invalids(wing, which)
    local out, seen = {}, {}
    local function add(r)
        if r.w and (not wing or r.w == wing) and not seen[r.id or r] and not Runs.Valid(r) then
            seen[r.id or r] = true
            out[#out + 1] = r
        end
    end
    for _, char in pairs(ns.db.chars or {}) do
        for _, r in ipairs(type(char.runs) == "table" and char.runs.history or {}) do add(r) end
    end
    if which ~= "pb" then
        for _, r in ipairs(ns.RunsSync.InvalidList()) do add(r) end
    end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

-- the run to compare splits with: the best record of the same instance that
-- has every boss we killed so far (wing still unknown in shared instances)
-- a pinned run per wing: the timer compares against it instead of the best
function Runs.Pins()
    local o = Runs.Settings()
    o.pins = o.pins or {}
    return o.pins
end
function Runs.Pinned(wing)
    local id = wing and Runs.Pins()[wing]
    if not id then return nil end
    for _, which in ipairs({ "guild", "pb" }) do
        for _, r in ipairs(Runs.Records(wing, which)) do if r.id == id then return r end end
    end
    return nil
end
function Runs.IsPinned(rec) return rec ~= nil and rec.w ~= nil and Runs.Pins()[rec.w] == rec.id end
function Runs.Pin(rec)
    if not rec or not rec.w then return end
    local pins = Runs.Pins()
    if pins[rec.w] == rec.id then pins[rec.w] = nil; ns.Print(L.RUN_UNPINNED:format(Data.Name(rec.w)))
    else pins[rec.w] = rec.id; ns.Print(L.RUN_PINNED:format(Runs.Format(Runs.Final(rec)), Data.Name(rec.w))) end
    ns.Fire("LG_RUNS")
end

function Runs.Reference(run)
    run = run or Runs.Active()
    if not run then return nil end
    local best
    local which = Runs.Settings().compare
    local function fits(r)
        local has = {}
        for _, sp in ipairs(r.s or {}) do has[sp.b] = sp.s end
        for _, sp in ipairs(run.s or {}) do if not has[sp.b] then return false end end
        return true
    end
    -- the wing when known (a room or the first boss), else every wing of the instance
    local wings = run.w and Data.BY_KEY[run.w] and { Data.BY_KEY[run.w] } or Data.BY_INST[run.i] or {}
    for _, w in ipairs(wings) do
        local pin = Runs.Pinned(w.key)
        if pin and fits(pin) then return pin end
    end
    for _, w in ipairs(wings) do
        for _, r in ipairs(Runs.Records(w.key, which)) do
            local ok = fits(r)
            if ok and (not best or Runs.Final(r) < Runs.Final(best)) then best = r end
            if ok then break end
        end
    end
    return best
end

-- split time of a boss (English name) in a record
function Runs.SplitOf(rec, boss)
    for _, sp in ipairs(rec and rec.s or {}) do if sp.b == boss then return sp.s end end
end

---------------------------------------------------------------------------
-- Sharing a record in chat and for Discord (click only)
---------------------------------------------------------------------------
local function members(rec)
    local by = { T = {}, H = {}, D = {} }
    for _, m in ipairs(rec.g or {}) do table.insert(by[m.r] or by.D, Names.Display(m.k)) end
    return by
end

function Runs.ChatLine(rec)
    local by = members(rec)
    local list = {}
    for _, r in ipairs({ "T", "H", "D" }) do for _, n in ipairs(by[r]) do list[#list + 1] = (n:match("^(%S+)") or n) end end
    local line = L.RUN_CHAT:format(Data.Name(rec.w), Runs.Format(Runs.Final(rec)), rec.d or 0, table.concat(list, ", "))
    if #line > 250 then
        -- never cut inside a UTF-8 character (the game drops such a line)
        local cut = 247
        while cut > 1 and line:byte(cut + 1) and line:byte(cut + 1) >= 0x80 and line:byte(cut + 1) < 0xC0 do cut = cut - 1 end
        line = line:sub(1, cut) .. "..."
    end
    return (line:gsub("|", "/"))
end

-- a click posts right away; while the game locks the chat (boss fight, chat
-- lockdown after a kill) the line waits and goes out as soon as chat is free
function Runs.Post(rec, chatType)
    if chatType == "PARTY" and not IsInGroup() then ns.Print(L.NOT_IN_GROUP); return false end
    if chatType == "GUILD" and not IsInGuild() then return false end
    local line = Runs.ChatLine(rec)
    local function send() return ns.SendChat(line, chatType) end
    if ns.CommsRestricted() or (ns.blockedAt and GetTime() - ns.blockedAt < 120) then
        ns.Print(L.RUN_POST_LATER)
        ns.AutoChat("runs-post:" .. chatType, send)
        return true
    end
    return send()
end

function Runs.DiscordText(rec, plain)
    local by = members(rec)
    local b = plain and "" or "**"
    local lines = {
        ("%s%s – %s%s"):format(b, ns.title or "Liebe Grüße", L.RUN_DISCORD_HEAD, b),
        ("%s%s%s in %s%s%s (%s)"):format(b, Data.Name(rec.w), b, b, Runs.Format(Runs.Final(rec)), b,
            L.RUN_DISCORD_DEATHS:format(rec.d or 0, Runs.Penalty())),
        date("%d.%m.%Y %H:%M", rec.t or 0),
        "",
        L.RUN_SPLITS,
    }
    if not plain then lines[#lines + 1] = "```" end
    for _, sp in ipairs(rec.s or {}) do
        local name = sp.b or "?"
        lines[#lines + 1] = ("%-26s %8s"):format(name:sub(1, 26), Runs.Format(sp.s))
    end
    if not plain then lines[#lines + 1] = "```" end
    local roles = {}
    for _, r in ipairs({ { "T", L.ROLE_TANK }, { "H", L.ROLE_HEAL }, { "D", L.ROLE_DPS } }) do
        if #by[r[1]] > 0 then roles[#roles + 1] = r[2] .. " " .. table.concat(by[r[1]], ", ") end
    end
    lines[#lines + 1] = table.concat(roles, " · ")
    return table.concat(lines, "\n")
end

function Runs.ShowDiscord(rec)
    ns.Share.ShowText(L.RUN_DISCORD_TITLE, L.COPY_HINT, Runs.DiscordText(rec))
end

---------------------------------------------------------------------------
-- /lg test runs [ids]
---------------------------------------------------------------------------
-- test: a made-up run in Ragefire Chasm that ended after two bosses (stays in the history)
function Runs.TestInvalid()
    local d = Data.BY_KEY.rfc
    local now = ns.Now()
    Runs.AddHistory({ id = ("%s:test:%d"):format(Names.Me() or "?", now), w = d.key, i = d.inst, k = d.kind, t = now, raw = 512, d = 1,
        s = { { e = 0, b = d.bosses[1].n, s = 180 }, { e = 0, b = d.bosses[2].n, s = 512 } },
        g = { { k = Names.Me() or "?", r = "D" } }, by = Names.Me(), v = ns.version, ok = false, entered = now - 600 })
    ns.RunsPage.state.invalid = true
    ns.Window.Show("runs")
end

function Runs.Report(what)
    local run = Runs.Active()
    ns.Print(L.TEST_TAG .. " " .. L.RUN_REPORT)
    local inst, kind, name = here()
    print(("  here: %s %s (%s) · known: %s"):format(tostring(inst), tostring(name), tostring(kind), tostring(inst and Data.BY_INST[inst] ~= nil)))
    if run then
        print(("  run: %s · started %s · %s · %d splits · %d deaths"):format(tostring(run.n), tostring(run.start ~= nil),
            Runs.Format(Runs.Elapsed(run)), #run.s, run.d or 0))
        for _, sp in ipairs(run.s) do print(("    %s  [%s]  %s"):format(sp.b, tostring(sp.e), Runs.Format(sp.s))) end
    else
        print("  no run active")
    end
    if (what or ""):find("id") then
        local stats = ns.Database.Char().stats
        print("  encounter IDs seen (boss stats):")
        for bname, b in pairs(stats and stats.bosses or {}) do
            if b.id then print(("    %s = %d  (%s)"):format(bname, b.id, tostring(b.where))) end
        end
        print(("  fallback watch (NPC deaths): %s"):format(tostring(watching)))
    end
    if ns.RunsMeter then ns.RunsMeter.Report() end
end
