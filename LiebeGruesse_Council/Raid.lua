-- Loot council around the raid: council notes about players (council only),
-- the loot-mode question when the raid forms, the addon versions in the raid
-- and the warning when loot is about to leave its trade window.
local _, ns = ...
local L, Names, Comm, Items, Council = ns.L, ns.Names, ns.Comm, ns.Items, ns.Council

---------------------------------------------------------------------------
-- Council notes: short notes about a player, only for the council, shared
-- between council members (whispered to the ones online, synced at login)
---------------------------------------------------------------------------
local Notes = {}
ns.CouncilNotes = Notes
Notes.test = {}   -- notes of the test data (memory only)

local function store()
    local g = ns.Database.Guild()
    if type(g.lcNotes) ~= "table" then g.lcNotes = {} end
    if type(g.lcNotesDel) ~= "table" then g.lcNotesDel = {} end
    return g.lcNotes, g.lcNotesDel
end

function Notes.Allowed()
    return Council.IsCouncilMember(Names.Me()) == true or ns.Guild.IsOfficer(Names.Me()) == true
end

local function canonical(key)
    local g = ns.Guild.Find(key)
    return g and g.key or Names.Key(key) or key
end

-- the notes about a player, newest first
function Notes.For(key)
    if not key then return {} end
    local out = {}
    local list = store()[canonical(key)]
    for _, n in ipairs(type(list) == "table" and list or {}) do out[#out + 1] = n end
    for _, n in ipairs(Notes.test[canonical(key)] or {}) do out[#out + 1] = n end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

function Notes.Count(key)
    if not Notes.Allowed() then return 0 end
    return #Notes.For(key)
end

-- the council members online (whisper targets), without me
local function councilOnline()
    local out = {}
    for key, m in pairs(ns.Guild.members or {}) do
        if m.online and not Names.Same(key, Names.Me()) and (Council.IsCouncilMember(key) or ns.Guild.IsOfficer(key)) then
            out[#out + 1] = m.name or key
        end
    end
    return out
end

local function put(key, n)
    local notes, dels = store()
    if type(n) ~= "table" or type(n.id) ~= "string" or dels[n.id] then return false end
    key = canonical(key)
    notes[key] = type(notes[key]) == "table" and notes[key] or {}
    for _, x in ipairs(notes[key]) do
        if x.id == n.id then
            if (tonumber(n.e) or 0) > (tonumber(x.e) or 0) then x.x, x.e = n.x, n.e; return true end
            return false
        end
    end
    table.insert(notes[key], { id = n.id, t = tonumber(n.t) or ns.Now(), by = n.by, x = n.x, e = n.e })
    while #notes[key] > 20 do table.remove(notes[key], 1) end
    return true
end

local function drop(key, id, t)
    local notes, dels = store()
    dels[id] = t or ns.Now()
    local list = notes[canonical(key)]
    for i = #(list or {}), 1, -1 do if list[i].id == id then table.remove(list, i) end end
end

local function share(kind, data)
    for _, name in ipairs(councilOnline()) do
        Comm.Send(kind, data, "WHISPER", { target = name, priority = "normal" })
    end
end

function Notes.Add(key, text, test)
    text = tostring(text or ""):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" or not key or not Notes.Allowed() then return false end
    if #text > 240 then text = text:sub(1, 240) end
    local n = { id = Names.Me() .. ":" .. ns.Now() .. ":" .. math.random(100, 999), t = ns.Now(), by = Names.Me(), x = text }
    if test then
        local k = canonical(key)
        Notes.test[k] = Notes.test[k] or {}
        table.insert(Notes.test[k], n)
    else
        put(key, n)
        share("CNA", { p = canonical(key), n = n })
    end
    ns.Fire("LG_COUNCIL")
    return true
end

function Notes.Edit(key, id, text)
    text = tostring(text or ""):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return false end
    for _, n in ipairs(Notes.For(key)) do
        if n.id == id and Names.Same(n.by or "", Names.Me()) then
            n.x, n.e = text, ns.Now()
            if not n.test then share("CNA", { p = canonical(key), n = n }) end
            ns.Fire("LG_COUNCIL")
            return true
        end
    end
    return false
end

function Notes.CanDelete(n)
    return n ~= nil and (Names.Same(n.by or "", Names.Me()) or ns.Guild.IsOfficer(Names.Me()) == true)
end

function Notes.Delete(key, id)
    local k = canonical(key)
    for i = #(Notes.test[k] or {}), 1, -1 do
        if Notes.test[k][i].id == id then table.remove(Notes.test[k], i); ns.Fire("LG_COUNCIL"); return true end
    end
    for _, n in ipairs(Notes.For(key)) do
        if n.id == id and Notes.CanDelete(n) then
            drop(key, id)
            share("CND", { p = k, id = id })
            ns.Fire("LG_COUNCIL")
            return true
        end
    end
    return false
end

local function fromCouncil(sender, channel)
    return channel == "WHISPER" and ns.Guild.IsMember(sender) and (Council.IsCouncilMember(sender) or ns.Guild.IsOfficer(sender))
end
local function cleanNote(n)
    if type(n) ~= "table" or type(n.id) ~= "string" or #n.id > 80 or type(n.x) ~= "string" or type(n.by) ~= "string" then return nil end
    local t = tonumber(n.t)
    if not t or t > ns.Now() + 120 then return nil end
    return { id = n.id, t = t, by = n.by:sub(1, 60), x = n.x:gsub("|", ""):sub(1, 240), e = tonumber(n.e) }
end

Comm.Register("CNA", function(data, sender, channel)
    if not fromCouncil(sender, channel) or type(data.p) ~= "string" then return end
    local n = cleanNote(data.n)
    if n and put(data.p, n) then ns.Fire("LG_COUNCIL") end
end)
Comm.Register("CND", function(data, sender, channel)
    if not fromCouncil(sender, channel) or type(data.p) ~= "string" or type(data.id) ~= "string" then return end
    local by = data.id:match("^(.-):%d+:%d+$")
    if not (ns.Guild.IsOfficer(sender) or (by and Names.Same(by, sender))) then return end
    drop(data.p, data.id)
    ns.Fire("LG_COUNCIL")
end)
-- login: ask the council online for notes newer than ours
Comm.Register("CNQ", function(data, sender, channel, raw)
    if not fromCouncil(sender, channel) or not Notes.Allowed() then return end
    local since = tonumber(data.since) or 0
    local notes, dels = store()
    local list, gone = {}, {}
    for key, ns_ in pairs(notes) do
        for _, n in ipairs(type(ns_) == "table" and ns_ or {}) do
            if math.max(n.t or 0, n.e or 0) > since and #list < 120 then list[#list + 1] = { p = key, n = n } end
        end
    end
    for id, t in pairs(dels) do if (tonumber(t) or 0) > since and #gone < 120 then gone[#gone + 1] = id end end
    for i = 1, #list, 15 do
        local part = {}
        for j = i, math.min(i + 14, #list) do part[#part + 1] = list[j] end
        Comm.Send("CNB", { l = part }, "WHISPER", { target = raw, priority = "bulk" })
    end
    if #gone > 0 then Comm.Send("CNB", { d = gone }, "WHISPER", { target = raw, priority = "bulk" }) end
end)
Comm.Register("CNB", function(data, sender, channel)
    if not fromCouncil(sender, channel) then return end
    local any = false
    for i, x in ipairs(type(data.l) == "table" and data.l or {}) do
        if i > 15 then break end
        local n = type(x) == "table" and type(x.p) == "string" and cleanNote(x.n)
        if n and put(x.p, n) then any = true end
    end
    for i, id in ipairs(type(data.d) == "table" and data.d or {}) do
        if i > 120 then break end
        if type(id) == "string" then
            local _, dels = store()
            if not dels[id] then
                for key in pairs(store()) do drop(key, id) end
                any = true
            end
        end
    end
    if any then ns.Fire("LG_COUNCIL") end
end)

ns.On("LG_READY", function()
    local _, dels = store()
    for id, t in pairs(dels) do if (tonumber(t) or 0) < ns.Now() - 180 * 86400 then dels[id] = nil end end
    ns.After(75, function()
        if not IsInGuild() or not Notes.Allowed() or not Council.Config().notes then return end
        local newest = 0
        for _, list in pairs(store()) do
            for _, n in ipairs(type(list) == "table" and list or {}) do newest = math.max(newest, n.t or 0, n.e or 0) end
        end
        local targets = councilOnline()
        for i = 1, math.min(2, #targets) do
            Comm.Send("CNQ", { since = newest }, "WHISPER", { target = targets[i], priority = "bulk" })
        end
    end)
end)

---------------------------------------------------------------------------
-- Loot mode: the raid leader says how loot is handed out tonight
---------------------------------------------------------------------------
local Mode = {}
ns.CouncilMode = Mode
Mode.MODES = { "ml", "mule", "off" }
Mode.current = nil     -- { m = "ml" | "mule" | "off", by = key, all, greens }

function Mode.Get() return Mode.current and Mode.current.m or nil end
function Mode.Off() return Mode.Get() == "off" end

-- the choice of the raid leader: tell the raid. Master loot is never set here – the
-- raid leader sets it (and who loots) in the game, so it can always be changed there;
-- loot mule and no council switch to group loot
function Mode.Send(m, all, greens)
    if m ~= "ml" and m ~= "mule" and m ~= "off" then return end
    if m ~= "ml" and IsInRaid() and ns.IsGroupLead("player") and SetLootMethod then
        ns.Call(SetLootMethod, "group")
    end
    local o = Council.MLOptions()
    o.lootAll = (m == "ml" and all) and true or false
    if greens and greens ~= "" then o.assign[2] = greens; o.autoAssign = true
    elseif o.assign then o.assign[2] = "" end
    local data = { m = m, a = all and true or nil, g = greens ~= "" and greens or nil }
    ns.Database.Settings().lcModeAsked = ns.Now()
    if IsInGroup() then Comm.Send("LMO", data, "GROUP", { priority = "alert" }) end
    Mode.current = { m = m, by = Names.Me(), all = all, greens = greens }
    ns.Fire("LG_COUNCIL")
end

Comm.Register("LMO", function(data, sender)
    local unit = ns.UnitForKey(sender)
    if not unit or not ns.IsGroupLead(unit) then return end
    if data.m ~= "ml" and data.m ~= "mule" and data.m ~= "off" then return end
    Mode.current = { m = data.m, by = sender, all = data.a == true, greens = type(data.g) == "string" and data.g or nil }
    ns.Print(L["LCM_HEARD_" .. data.m:upper()]:format(Names.Display(sender)))
    ns.Fire("LG_COUNCIL")
end)

-- loot mule: everybody but the mule passes on group loot by themselves
ns.On("START_LOOT_ROLL", function(_, rollID)
    local c = Mode.current
    if not c or c.m ~= "mule" or Names.Same(c.by or "", Names.Me()) or not RollOnLoot then return end
    ns.Call(RollOnLoot, rollID, 0)
end)

ns.On("GROUP_ROSTER_UPDATE", function()
    if not IsInGroup() then asked = false; Mode.current = nil; return end
    ns.Debounce("lc-version-ask", 8, function() if Mode.AskVersions then Mode.AskVersions() end end)
end)

---------------------------------------------------------------------------
-- Addon versions in the raid (loot master, raid leader and council)
---------------------------------------------------------------------------
local versionAskedAt = 0
function Mode.AskVersions(force)
    if not IsInRaid() or not ns.Versions then return end
    if not force and not Council.Config().versionCheck then return end
    if not force and not (ns.IsGroupLead("player") or Council.IsCouncilMember(Names.Me())) then return end
    if not force and GetTime() - versionAskedAt < 300 then return end
    versionAskedAt = GetTime()
    Comm.Send("VQ", { v = ns.sharedVersion or ns.version }, "GROUP", { priority = "normal" })
end

-- the raid's addon versions: { current = n, older = { rows }, missing = { rows }, all = { rows }, newest }
-- (test: the simulated raid of the Test tab)
function Mode.Versions(test)
    local newest = ns.Versions and ns.Versions.Newest() or ns.version
    local out = { current = 0, older = {}, missing = {}, all = {}, newest = newest }
    local function add(key, name, class, v)
        local row = { key = key, name = name, class = class, v = v }
        out.all[#out.all + 1] = row
        if not v then out.missing[#out.missing + 1] = row
        elseif ns.CompareVersions(v, newest) < 0 then out.older[#out.older + 1] = row
        else out.current = out.current + 1 end
    end
    if test then
        -- two a step behind, one a bit more, one without the addon
        local p = {}
        for d in tostring(newest):gmatch("%d+") do p[#p + 1] = tonumber(d) end
        local function older(back)
            local a, b, c = p[1] or 1, p[2] or 0, (p[3] or 0) - back
            if c < 0 then b, c = math.max(0, b - 1), 9 + c end
            return ("%d.%d.%d"):format(a, b, c)
        end
        for i, f in ipairs(Council.testFakes or {}) do
            local v = newest
            if i == 6 then v = older(1) elseif i == 3 then v = older(3) elseif i == 9 then v = nil end
            add(f.key, f.name, f.class, v)
        end
        return out
    end
    for unit, key, name in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        local v
        if Names.Same(key, Names.Me()) then v = ns.sharedVersion or ns.version
        else
            local h = ns.Versions and ns.Versions.heard[key]
            v = h and h.v or nil
        end
        add(key, name, class, v)
    end
    return out
end

-- whisper the players on an older version or without the addon
function Mode.WhisperOutdated(test)
    local list = Mode.Versions(test)
    local n = 0
    for _, group in ipairs({ list.older, list.missing }) do
        for _, r in ipairs(group) do
            n = n + 1
            if not test then
                ns.SendChat(r.v and L.LCV_WHISPER_OLD:format(r.v, list.newest) or L.LCV_WHISPER_NONE, "WHISPER", r.name)
            end
        end
    end
    ns.Print((test and (L.TEST_TAG .. " ") or "") .. L.LCV_WHISPERED:format(n))
    return n
end

---------------------------------------------------------------------------
-- Trade time warning: the loot master's items that soon leave their trade
-- window; the loot master sees it and tells the council (LW)
---------------------------------------------------------------------------
local warned = {}
-- what still has to happen with the loot master's tradeable items
function Mode.Expiring(minutes)
    local H = ns.CouncilTrade
    if not H then return {} end
    local due, where = H.Plan(true)
    local byHolding = {}
    for _, r in ipairs(due) do if where[r.id] then byHolding[where[r.id]] = r end end
    local s = Council.session
    local out = {}
    local limit = (minutes or Council.Config().remind or 20) * 60
    for _, h in ipairs(H.Holdings()) do
        local left = h.expires - GetTime()
        local info = Items.Info(h.s)
        if left > 0 and left <= limit and info and (info.quality or 0) >= (Council.Config().quality or 4) then
            local r = byHolding[h]
            local state, to = "novote", nil
            if r then state, to = "given", r.to
            elseif s and not s.ended then
                for _, item in ipairs(s.items) do
                    if item.s == h.s and not item.awarded then state = "voting" end
                end
            end
            out[#out + 1] = { s = h.s, left = left, st = state, to = to, key = tostring(h.bag) .. ":" .. tostring(h.slot) .. ":" .. h.s }
        end
    end
    table.sort(out, function(a, b) return a.left < b.left end)
    return out
end

-- the winner of a given item that is still in the loot master's bags: a whisper
-- (works without the addon) when the warning starts and again at 5 min
local whispered = {}
local function whisperWinner(x, tier)
    if x.st ~= "given" or not x.to then return end
    local k = x.key .. ":" .. tier
    if whispered[k] then return end
    whispered[k] = true
    local g = ns.Guild.Find(x.to)
    local name = g and g.name or Names.Display(x.to)
    local mins = math.max(1, math.ceil((x.left or 0) / 60))
    ns.SendChat(L.LCE_WHISPER_WINNER:format(Items.Link(x.s) or "?", mins), "WHISPER", name)
end

local warned5 = {}
local function checkExpiry()
    local cfg = Council.Config()
    if (cfg.remind or 0) <= 0 or ns.Database.Settings().modules.council == false then return end
    if not (Council.IsMasterLooter() or Council.IAmLootMaster()) then return end
    local list = Mode.Expiring(cfg.remind)
    local fresh = false
    for _, x in ipairs(list) do
        if not warned[x.key] then warned[x.key] = true; fresh = true; whisperWinner(x, 1) end
        -- 5 min left: once more (popup, sound, whisper)
        if (x.left or 0) <= 300 and not warned5[x.key] then warned5[x.key] = true; fresh = true; whisperWinner(x, 2) end
    end
    if not fresh then return end
    if ns.CouncilAlerts then ns.CouncilAlerts.Expiry(list, Names.Me()) end
    local send = {}
    for i, x in ipairs(list) do if i <= 6 then send[i] = { s = x.s, l = math.floor(x.left), st = x.st, to = x.to } end end
    if IsInGroup() then Comm.Send("LW", { l = send }, "GROUP", { priority = "normal" }) end
end
ns.NewTicker("lc-expiry", 30, function() ns.Safe(checkExpiry) end)

Comm.Register("LW", function(data, sender)
    if Names.Same(sender, Names.Me()) or type(data.l) ~= "table" then return end
    if not Names.Same(Council.LootMasterKey(), sender) and not Council.IsCouncilMember(sender) then return end
    if not Council.IsCouncilMember(Names.Me()) then return end
    local list = {}
    for i, x in ipairs(data.l) do
        if i > 6 then break end
        if type(x) == "table" and type(x.s) == "string" and tonumber(x.l) then
            list[#list + 1] = { s = x.s, left = tonumber(x.l), st = (x.st == "given" or x.st == "voting") and x.st or "novote",
                to = type(x.to) == "string" and x.to or nil }
        end
    end
    if #list > 0 and ns.CouncilAlerts then ns.CouncilAlerts.Expiry(list, sender) end
end)
