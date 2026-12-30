-- Addon messages: serialization, chunking, throttling, restriction-aware queue
local _, ns = ...
local Comm = {}
ns.Comm = Comm

Comm.PREFIX = "LieGrue"
local MAX_CHUNK = 248          -- bytes per message after the 3-byte header (kind + 2-char id)
local ID_CHARS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
local nextId = math.random(0, 3843)
local function newId()
    nextId = (nextId + 1) % 3844
    local a, b = math.floor(nextId / 62) + 1, nextId % 62 + 1
    return ID_CHARS:sub(a, a) .. ID_CHARS:sub(b, b)
end
-- token bucket: burst size, seconds per token (the game allows about one message
-- a second per prefix after a burst of ten: faster only ran into its throttle)
local BURST, RATE = 10, 1.05
local BUFFER_TTL = 120

local handlers = {}
-- "now" (loot council) goes before everything else
local CLASSES = { "now", "alert", "normal", "bulk" }
local queue = { now = {}, alert = {}, normal = {}, bulk = {} }
-- in a raid the others leave this many messages of the burst free, so that a loot
-- session or an award never waits behind a sync (their rate stays the same)
local RESERVE = { now = 0, alert = 2, normal = 5, bulk = 6 }
-- the game counts per prefix: one bucket each
local buckets = {}
local function bucketOf(prefix)
    local b = buckets[prefix]
    if not b then b = { tokens = BURST, last = GetTime(), paused = 0 }; buckets[prefix] = b end
    return b
end
local pausedUntil = 0       -- the game blocks addon messages (boss fight)
local buffers = {}
local stats = { sent = 0, received = 0, dropped = 0 }
Comm.stats = stats

-- handler(data, senderKey, channel, senderName)
function Comm.Register(kind, handler, opts)
    -- two modules must never share a message kind (the second would silently replace the first)
    if handlers[kind] then error("LiebeGruesse: message kind '" .. kind .. "' registered twice", 2) end
    handlers[kind] = handler
end

-- Remembers that we asked for something (e.g. history sync), so whispered
-- answers are only taken while we wait for them – and only from one player.
local expecting = {}
function Comm.Expect(topic, seconds, data)
    expecting[topic] = { untilT = GetTime() + (seconds or 120), data = data or {} }
end
-- Returns the request's data if an answer from sender is welcome; the first
-- answering player is locked in (later answers from others are ignored).
function Comm.Expected(topic, sender)
    local e = expecting[topic]
    if not e then return nil end
    if GetTime() > e.untilT then expecting[topic] = nil; return nil end
    if sender then
        if e.from and not ns.Names.Same(e.from, sender) then return nil end
        e.from = e.from or sender
    end
    return e.data
end

-- A long answer is still coming in: go on waiting for it.
function Comm.StillExpect(topic, seconds)
    local e = expecting[topic]
    if e then e.untilT = math.max(e.untilT, GetTime() + seconds) end
end

local function dispatch(data, sender, channel)
    if type(data) ~= "table" or type(data.k) ~= "string" then return end
    local handler = handlers[data.k]
    if not handler then return end
    if channel == "CHANNEL" then return end   -- (no custom chat channels)
    local key = ns.Names.Key(sender)
    if not key then return end
    ns.Safe(handler, data, key, channel, sender)
end

---------------------------------------------------------------------------
-- Splitting: pieces of the raw serialized text whose escaped size fits.
---------------------------------------------------------------------------
local function split(raw)
    local pieces, start, size = {}, 1, 0
    for i = 1, #raw do
        local c = raw:sub(i, i)
        local w = (c == "\0" or c == "\n" or c == "\r" or c == "|" or c == "~") and 2 or 1
        if size + w > MAX_CHUNK then
            pieces[#pieces + 1] = raw:sub(start, i - 1)
            start, size = i, 0
        end
        size = size + w
    end
    pieces[#pieces + 1] = raw:sub(start)
    return pieces
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local function channelReady(channel)
    if channel == "GUILD" then return IsInGuild() end
    if channel == "RAID" then return IsInRaid() end
    if channel == "PARTY" then return IsInGroup() end
    if channel == "INSTANCE_CHAT" then return LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
    return true
end

local ticker
local function refill(b)
    local now = GetTime()
    local gained = math.floor((now - b.last) / RATE)
    if gained > 0 then
        b.tokens = math.min(BURST, b.tokens + gained)
        b.last = b.last + gained * RATE
    end
    if b.tokens >= BURST then b.last = now end
end

-- the next message that may go out: by class, in order; a prefix without room is skipped
local function nextItem()
    local raid = IsInRaid()
    for _, class in ipairs(CLASSES) do
        local need = 1 + (raid and RESERVE[class] or 0)
        local full
        for i, item in ipairs(queue[class]) do
            if not (full and full[item.prefix]) then
                local b = bucketOf(item.prefix)
                refill(b)
                if b.tokens >= need and GetTime() >= b.paused then return queue[class], i, item, b end
                full = full or {}
                full[item.prefix] = true
            end
        end
    end
end

local function pump()
    if GetTime() < pausedUntil then return end
    if ns.AddonMessagesBlocked() then return end
    while true do
        local q, i, item, b = nextItem()
        if not item then
            if ticker and Comm.QueueSize() == 0 then ticker:Cancel(); ticker = nil end
            return
        end
        if item.channel ~= "WHISPER" and not channelReady(item.channel) then
            table.remove(q, i)
            stats.dropped = stats.dropped + 1
        elseif item.expires and GetTime() > item.expires then
            table.remove(q, i)
            stats.dropped = stats.dropped + 1
        else
            local text = item.text
            if item.build then text = item.build() end
            if not text or (item.channel == "WHISPER" and Comm.TargetGone(item.target)) then
                table.remove(q, i)
                if text then stats.dropped = stats.dropped + 1 end
            else
                local ok, result = pcall(C_ChatInfo.SendAddonMessage, item.prefix, text, item.channel, item.target)
                stats.lastResult, stats.lastChannel = ok and tostring(result) or ("error: " .. tostring(result)), item.channel
                -- 11 = AddOnMessageLockdown: the game blocks addon messages
                -- here (e.g. a boss fight); keep the message and try again later
                local lockdown = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.AddOnMessageLockdown or 11
                if ok and result == lockdown then
                    pausedUntil = GetTime() + 1
                    Comm.lockedUntil = pausedUntil
                    stats.locked = (stats.locked or 0) + 1
                    return
                end
                -- 3 = throttled, 8 = channel throttled (Enum.SendAddonMessageResult)
                if ok and (result == 3 or result == 8) then
                    -- the game's own bucket is empty: start ours from empty too
                    b.paused = GetTime() + RATE
                    b.tokens, b.last = 0, GetTime()
                    stats.throttled = (stats.throttled or 0) + 1
                else
                    table.remove(q, i)
                    b.tokens = b.tokens - 1
                    stats.sent = stats.sent + 1
                    if item.kind then
                        -- how long council messages waited (Debug)
                        if item.at and q == queue.now then stats.nowWait = math.max(stats.nowWait or 0, GetTime() - item.at) end
                    end
                    if item.channel == "WHISPER" then Comm.NoteWhisper(item.target) end
                end
            end
        end
    end
end

local function ensureTicker()
    if not ticker then ticker = ns.NewTicker("Comm.lua:163", 0.1, ns.Guard(pump)) end
end

-- the boss fight is over: what waited goes out at once
ns.On("ENCOUNTER_END", function()
    for _, t in ipairs({ 0.1, 0.6 }) do
        ns.After(t, function() pausedUntil, Comm.lockedUntil = 0, nil; if Comm.QueueSize() > 0 then ensureTicker(); pump() end end)
    end
end)

-- Low-level: queue one raw message (used for foreign prefixes as well).
-- opts: priority ("now"|"alert"|"normal"|"bulk"), target (whisper), expires (seconds), build (fn returning text)
function Comm.SendRaw(prefix, text, channel, opts)
    opts = opts or {}
    local q = queue[opts.priority or "normal"]
    q[#q + 1] = {
        prefix = prefix, text = text, build = opts.build, channel = channel, target = opts.target, kind = opts.kind,
        expires = opts.expires and (GetTime() + opts.expires) or nil,
        at = GetTime(),
    }
    ensureTicker()
    pump()
end

-- Sends a table. data.k must be the message kind. channel: GUILD, RAID,
-- PARTY, INSTANCE_CHAT, WHISPER (opts.target), GROUP (current group) or
-- LOCAL (only delivered to ourselves; used by test modes).
-- opts.loopback also delivers the message to our own handlers.
function Comm.Send(kind, data, channel, opts)
    data = data or {}
    data.k = kind
    opts = opts or {}
    if channel == "LOCAL" then
        local me = ns.Names.Unit("player") or "me"
        local copy = ns.Serialize.Unpack(ns.Serialize.Pack(data))
        ns.After(0.05, function() dispatch(copy, me, "LOCAL") end)
        return true
    end
    if channel == "GROUP" then
        channel = ns.GroupChannel()
        if not channel then return false end
    end
    if channel == "WHISPER" and (not opts.target or Comm.TargetGone(opts.target)) then return false end
    if not channelReady(channel) then return false end
    if opts.loopback then
        -- our own messages are not echoed back to us; deliver a copy locally
        local me = ns.Names.Unit("player") or "me"
        local copy = ns.Serialize.Unpack(ns.Serialize.Pack(data))
        local resolved = channel
        ns.After(0.05, function() dispatch(copy, me, resolved) end)
    end
    local raw = ns.Serialize.Pack(data)
    local pieces = split(raw)
    local mid = newId()
    -- (each piece knows its kind: what fills the queue can be seen)
    local o = { priority = opts.priority, target = opts.target, expires = opts.expires, kind = kind }
    for i, piece in ipairs(pieces) do
        local head
        if #pieces == 1 then head = "S"
        elseif i == 1 then head = "B"
        elseif i == #pieces then head = "E"
        else head = "C" end
        Comm.SendRaw(Comm.PREFIX, head .. mid .. ns.Serialize.Escape(piece), channel, o)
    end
    return true
end

function Comm.QueueSize()
    return #queue.now + #queue.alert + #queue.normal + #queue.bulk
end

-- what is waiting: { { kind, priority, channel, n }, … } most first
function Comm.QueueKinds()
    local by, out = {}, {}
    for _, pr in ipairs(CLASSES) do
        for _, item in ipairs(queue[pr]) do
            local key = pr .. "|" .. tostring(item.kind or item.prefix) .. "|" .. tostring(item.channel)
            local x = by[key]
            if not x then x = { kind = item.kind or item.prefix, priority = pr, channel = item.channel, n = 0 }; by[key] = x; out[#out + 1] = x end
            x.n = x.n + 1
        end
    end
    table.sort(out, function(a, b) return a.n > b.n end)
    return out
end

---------------------------------------------------------------------------
-- Offline whisper targets: an addon whisper to someone who is offline makes
-- the game print "No player named 'X' is currently playing." once per
-- message piece. We hide those lines, drop the rest of the queue for that
-- player and skip him for a while (or until he is seen again).
---------------------------------------------------------------------------
local GONE_FOR = 600      -- seconds a player stays "offline" after the error
local OWN_WINDOW = 30     -- an error within this time after our whisper is ours
local whispered, gone, heard, wasOffline = {}, {}, {}, {}
Comm.gone = gone

function Comm.NoteWhisper(target)
    local key = ns.Names.Key(target)
    if key then whispered[key] = GetTime() end
end

function Comm.Heard(name)
    local key = ns.Names.Key(name)
    if not key then return end
    heard[key] = GetTime()
    gone[key] = nil
end

function Comm.TargetGone(target)
    local key = ns.Names.Key(target)
    if not key then return false end
    local now = GetTime()
    local m = ns.Guild and ns.Guild.Find and ns.Guild.Find(key)
    if m then
        -- roster went from offline to online since the error: logged back in
        if m.online == false then wasOffline[key] = true
        elseif m.online == true and wasOffline[key] then wasOffline[key] = nil; gone[key] = nil end
    end
    if gone[key] then
        if now < gone[key] then return true end
        gone[key] = nil
    end
    -- guild roster says offline (unless he just talked to us)
    if m and m.online == false and not (heard[key] and now - heard[key] < 120) then return true end
    return false
end

local function purge(key)
    for _, q in pairs(queue) do
        for i = #q, 1, -1 do
            if q[i].channel == "WHISPER" and ns.Names.Key(q[i].target) == key then
                table.remove(q, i)
                stats.dropped = stats.dropped + 1
            end
        end
    end
end

-- The client has several wordings for "that player is not there" (chat
-- whisper, addon whisper, a misspelled or offline name: "No player named 'X'
-- is currently playing.", "Cannot find player 'X'.", "Unable to find player
-- 'X'." …). All of them are matched, from the client's own strings first.
local NOT_FOUND_GLOBALS = { "ERR_CHAT_PLAYER_NOT_FOUND_S", "ERR_BAD_PLAYER_NAME_S", "ERR_PLAYER_NOT_FOUND_S",
    "ERR_CHAT_PLAYER_NOT_FOUND", "ERR_UNIT_NOT_FOUND_S" }
local NOT_FOUND_FALLBACK = { "No player named '%s' is currently playing.", "Cannot find player '%s'.",
    "Unable to find player '%s'.", "Unable to find player %s", "Player '%s' not found." }
-- loose wording check for lines with an unknown format (any language we know)
local NOT_FOUND_WORDS = { "unable to find", "cannot find", "can't find", "not found", "no player named",
    "nicht gefunden", "kein spieler", "nicht finden", "nicht online" }
local notFound
local function toPattern(fmt)
    local pat = fmt:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    pat = pat:gsub("%%%%%d?%$?s", "(.+)")
    return "^" .. pat .. "$"
end
local function notFoundName(msg)
    if type(msg) ~= "string" or ns.IsSecret(msg) then return nil end
    if not notFound then
        notFound = {}
        local seen = {}
        local function add(fmt)
            if type(fmt) == "string" and fmt:find("%%%d?%$?s") and not seen[fmt] then
                seen[fmt] = true
                notFound[#notFound + 1] = toPattern(fmt)
            end
        end
        for _, g in ipairs(NOT_FOUND_GLOBALS) do add(_G[g]) end
        for _, fmt in ipairs(NOT_FOUND_FALLBACK) do add(fmt) end
    end
    for _, pat in ipairs(notFound) do
        local name = msg:match(pat)
        if name then return (name:gsub("^['\"]", ""):gsub("['\"]$", "")) end
    end
    return nil
end
Comm.NotFoundName = notFoundName

-- unknown wording: a "not found" line that names a player we just whispered
local function looseNotFound(msg)
    if type(msg) ~= "string" or ns.IsSecret(msg) or #msg > 160 then return nil end
    local low = msg:lower()
    local hit = false
    for _, w in ipairs(NOT_FOUND_WORDS) do if low:find(w, 1, true) then hit = true; break end end
    if not hit then return nil end
    local now = GetTime()
    for key, t in pairs(whispered) do
        if now - t <= OWN_WINDOW then
            local short = tostring(key):match("^[^%-]+") or key
            if low:find(short:lower(), 1, true) then return key end
        end
    end
    return nil
end

-- /lg test offline
function Comm.OfflineReport()
    local list, now = {}, GetTime()
    for key, untilT in pairs(gone) do
        if untilT > now then list[#list + 1] = ("%s (%d min)"):format(ns.Names.Display(key), math.ceil((untilT - now) / 60)) end
    end
    table.sort(list)
    ns.Print(("Offline whisper targets: %s · dropped messages: %d"):format(#list > 0 and table.concat(list, ", ") or "none", stats.dropped))
end

-- true if the line is about one of our own addon whispers (then it is hidden)
function Comm.OwnNotFound(msg)
    local name = notFoundName(msg)
    local key = name and ns.Names.Key(name) or looseNotFound(msg)
    if not key then return false end
    local t = whispered[key]
    if not t or GetTime() - t > OWN_WINDOW then return false end
    if not gone[key] then
        gone[key] = GetTime() + GONE_FOR
        wasOffline[key] = nil
        purge(key)
    end
    return true
end

if ChatFrame_AddMessageEventFilter then
    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
        local ok, own = pcall(Comm.OwnNotFound, msg)
        return ok and own or false
    end)
end
ns.On("CHAT_MSG_SYSTEM", function(_, msg) Comm.OwnNotFound(msg) end)

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local foreign = {}
-- Lets modules listen to other addons' prefixes: fn(text, channel, sender)
function Comm.Listen(prefix, fn)
    foreign[prefix] = fn
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(prefix)
    end
end

local function receive(text, channel, sender)
    local head, mid, body = text:sub(1, 1), text:sub(2, 3), text:sub(4)
    body = ns.Serialize.Unescape(body)
    local id = sender .. "\1" .. channel .. "\1" .. mid
    if head == "S" then
        buffers[id] = nil
        dispatch(ns.Serialize.Unpack(body), sender, channel)
    elseif head == "B" then
        buffers[id] = { parts = { body }, t = GetTime() }
    elseif head == "C" or head == "E" then
        local buf = buffers[id]
        if not buf then return end
        buf.parts[#buf.parts + 1] = body
        buf.t = GetTime()
        if #buf.parts > 400 then buffers[id] = nil; return end
        if head == "E" then
            buffers[id] = nil
            dispatch(ns.Serialize.Unpack(table.concat(buf.parts)), sender, channel)
        end
    end
end

-- what arrives per prefix (for /lg test cdinfo): [prefix] = { n, at, channel }
local heardFrom = {}
Comm.heardFrom = heardFrom

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
    if ns.IsSecret(prefix) or ns.IsSecret(text) or ns.IsSecret(sender) or ns.IsSecret(channel) then
        stats.secretIn = (stats.secretIn or 0) + 1
        return
    end
    if type(sender) ~= "string" or type(text) ~= "string" then return end
    if foreign[prefix] or prefix == Comm.PREFIX then
        local h = heardFrom[prefix] or { n = 0 }
        heardFrom[prefix] = h
        h.n, h.at, h.channel = h.n + 1, GetTime(), channel
    end
    if prefix == Comm.PREFIX then
        if ns.Names.IsMe(sender) then return end
        stats.received = stats.received + 1
        Comm.Heard(sender)
        receive(text, channel, sender)
    elseif foreign[prefix] then
        ns.Safe(foreign[prefix], text, channel, sender)
    end
end)

ns.On("ADDON_LOADED", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(Comm.PREFIX)
    end
end)

ns.NewTicker("Comm.lua:441", 30, function()
    local now = GetTime()
    for id, buf in pairs(buffers) do
        if now - buf.t > BUFFER_TTL then buffers[id] = nil end
    end
    if Comm.QueueSize() > 0 then ensureTicker() end
end)

---------------------------------------------------------------------------
-- Elected replies: when many clients could answer a request, each waits a
-- random time and cancels if someone else answered first.
---------------------------------------------------------------------------
local pendingReplies = {}
function Comm.ReplyOnce(topic, minDelay, maxDelay, fn)
    if pendingReplies[topic] then return end
    local delay = minDelay + math.random() * (maxDelay - minDelay)
    pendingReplies[topic] = C_Timer.NewTimer(delay, function()
        pendingReplies[topic] = nil
        ns.Safe(fn)
    end)
end

function Comm.Answered(topic)
    local timer = pendingReplies[topic]
    if timer then timer:Cancel(); pendingReplies[topic] = nil end
end
