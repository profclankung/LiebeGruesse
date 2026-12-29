-- Guild auras: officers – and players they allow – put auras of ForeverAuras into a
-- list, every raider takes from it what they want. Works through the public functions
-- of ForeverAuras: its import window opens, the player decides – nothing is ever
-- installed silently, and no code from a string runs here.
-- Everything goes over the guild's own addon channel, nowhere else.
--   AUL  the list (what there is, no contents) and who may share
--   AUQ  "I am here, this is what I know" (at login); who knows more answers
--   AUG  "who has these contents?" – AUH "I do" – AUS "then you, you and you send them":
--        up to six send a share each at the same time
-- and the contents themselves on eight prefixes of their own (Wire.lua): the game lets
-- one message a second through on each. Everybody who lacks a part keeps it.
-- Nobody has to be online at the same time as the sharer: every addon keeps list and
-- contents and hands them on. The list only counts from people who may share; passed on
-- by somebody else it shows as "not confirmed". The contents are checked against the
-- list's SHA-256 (Hash.lua). Never in a fight.
local _, ns = ...
local Auras = ns.NewModule("auras")
ns.Auras = Auras
local L, Names, Comm = ns.L, ns.Names, ns.Comm

local MAX_SIZE, MAX_LIST = 150 * 1024, 60
-- eight prefixes, seven messages a second, evenly: about 2 KB a second. Measured in the game:
-- the server takes that for a minute without a word, but twenty at once made it drop some
-- ("The number of messages that can be sent is limited").
local PREFIXES, RATE, BURST, AHEAD = {}, 7, 2, 8
for i = 1, 8 do PREFIXES[i] = "LieGrA" .. i end
local MAX_SENDERS = 6          -- so many send a share each
local broken = {}              -- [sum] = true: arrived damaged once, from now on only from people who may share
local TOMBSTONE, RELAY_KEEP = 90 * 86400, 14 * 86400
local BYTES_PER_S = 2100       -- characters of an aura's text a second
local QUIET = 8                -- seconds without a part: this sender is gone
Auras.MAX_SIZE, Auras.MAX_LIST, Auras.PREFIXES = MAX_SIZE, MAX_LIST, PREFIXES

local function api() return type(ForeverAurasAPI) == "table" and ForeverAurasAPI.ImportAura and ForeverAurasAPI or nil end
function Auras.HasFA() return Auras.testing or api() ~= nil end

function Auras.Settings()
    local s = ns.Database.Settings()
    s.auras = type(s.auras) == "table" and s.auras or {}
    if s.auras.toast == nil then s.auras.toast = true end
    if s.auras.offer == nil then s.auras.offer = true end
    s.auras.got = type(s.auras.got) == "table" and s.auras.got or {}   -- [id] = { t, name in ForeverAuras, sum, version, number }
    s.auras.offered = type(s.auras.offered) == "table" and s.auras.offered or {}
    return s.auras
end

local sample   -- the test's own list
local ready
local function store()
    if sample then return sample end
    local g = ns.Database.Guild()
    g.auras = type(g.auras) == "table" and g.auras or {}
    local a = g.auras
    -- list, relay: [id] = entry; text: [sum] = contents; want: [id] = true (asked for)
    for _, k in ipairs({ "list", "relay", "text", "want" }) do a[k] = type(a[k]) == "table" and a[k] or {} end
    if ready ~= a then
        ready = a
        for id, e in pairs(a.list) do if type(e) ~= "table" or not (e.h or e.del) then a.list[id] = nil end end
        for k, v in pairs(a.text) do if type(v) ~= "string" then a.text[k] = nil end end
    end
    return a
end
local function got() return sample and sample.got or Auras.Settings().got end
local function changed() ns.Fire("LG_AURAS") end
local soon
local function changedSoon()     -- (while loading: twice a second at most)
    if soon then return end
    soon = true
    ns.After(0.5, function() soon = nil; changed() end)
end

---------------------------------------------------------------------------
-- Who may share: officers, and the players they picked
---------------------------------------------------------------------------
-- { l = { key, … }, t, by }
function Auras.Allowed() return store().may or { l = {}, t = 0 } end
function Auras.IsSharer(key)
    if ns.Guild.IsOfficer(key) then return true end
    if not ns.Guild.IsMember(key) then return false end
    for _, k in ipairs(Auras.Allowed().l) do if Names.Same(k, key) then return true end end
    return false
end
function Auras.MayShare() return sample ~= nil or IsInGuild() and Auras.IsSharer(Names.Me()) == true end
function Auras.MayAllow() return sample ~= nil or IsInGuild() and ns.Guild.IsOfficer(Names.Me()) == true end

local function cleanMay(m)
    if type(m) ~= "table" or type(m.l) ~= "table" or not ns.Num(m.t) or m.t < 1 or m.t > ns.Now() + 3600 then return nil end
    local out = { l = {}, t = math.floor(m.t), by = type(m.by) == "string" and m.by:gsub("[|%c]", ""):sub(1, 64) or nil }
    for i, k in ipairs(m.l) do
        if i > 40 then break end
        if type(k) == "string" and k ~= "" and #k <= 64 and not k:find("[|%c]") then out.l[#out.l + 1] = k end
    end
    return out
end
function Auras.Allow(key, on)
    if not Auras.MayAllow() then return false end
    local now, list = Auras.Allowed(), {}
    for _, k in ipairs(now.l) do if not Names.Same(k, key) then list[#list + 1] = k end end
    if on and #list < 40 then list[#list + 1] = key end
    store().may = { l = list, t = math.max(ns.Now(), now.t + 1), by = Names.Me() }
    if not sample then Comm.Send("AUL", { l = {}, m = store().may }, "GUILD", { priority = "normal" }) end
    changed()
    return true
end

---------------------------------------------------------------------------
-- Entries
---------------------------------------------------------------------------
local function isString(s) return type(s) == "string" and #s <= MAX_SIZE and s:match("^![FW]A:%d+![%w%(%)]+$") ~= nil end

function Auras.SizeText(n) return n >= 10240 and ("%.0f KB"):format(n / 1024) or ("%.1f KB"):format(n / 1024) end
function Auras.TimeText(n)
    local s = math.max(1, math.ceil(n / BYTES_PER_S))
    return s >= 90 and L.AU_MIN:format(math.ceil(s / 60)) or L.AU_SEC_FMT:format(s)
end
local function whole(v, lo, hi)
    if not ns.Num(v) then return nil end
    return math.floor(math.max(lo, math.min(hi, v)))
end

-- Icons as ForeverAuras stores them: a number, a number as text, a path of the game or of
-- an addon, or the name of an atlas ("classicon-hunter")
function Auras.CleanIcon(v)
    if type(v) == "string" and v:match("^%d+$") then v = tonumber(v) end
    if ns.Num(v) then return whole(v, 1, 99999999) end
    if type(v) ~= "string" or #v > 160 then return nil end
    if v:lower():match("^interface[\\/][%w_%-\\/%. ]+$") or v:match("^[%w_%-]+$") then return v end
end
-- the addon a picture belongs to, when it is not on this computer
function Auras.MissingAddon(v)
    local addon = type(v) == "string" and v:match("^[Ii]nterface[\\/][Aa]dd[Oo]ns[\\/]([^\\/]+)")
    if addon and C_AddOns and C_AddOns.DoesAddOnExist and not ns.Call(C_AddOns.DoesAddOnExist, addon) then return addon end
end
-- draws it; false = a question mark (the picture is not on this computer)
function Auras.SetIcon(tex, v)
    v = Auras.CleanIcon(v)
    if Auras.MissingAddon(v) then v = nil end
    tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if type(v) == "string" and not v:find("[\\/]") then
        if C_Texture and ns.Call(C_Texture.GetAtlasInfo, v) then
            tex:SetTexCoord(0, 1, 0, 1)
            tex:SetAtlas(v)
            return true
        end
        v = nil
    end
    tex:SetTexture(v or 134400)
    return v ~= nil
end

-- "1.0.13" against "1.0.4": more than 0 = a is newer; nil = cannot be compared
function Auras.CompareVersions(a, an, b, bn)
    if a and b then
        local x, y = {}, {}
        for n in a:gmatch("%d+") do x[#x + 1] = tonumber(n) end
        for n in b:gmatch("%d+") do y[#y + 1] = tonumber(n) end
        for i = 1, math.max(#x, #y) do
            local d = (x[i] or 0) - (y[i] or 0)
            if d ~= 0 then return d end
        end
    end
    if an and bn then return an - bn end
    return a and b and 0 or nil
end
function Auras.VersionText(e) return e.ver or e.vn and tostring(e.vn) or nil end
local function cleanVersion(v) return type(v) == "string" and v:match("^[%w%.%-_ %+]+$") and v:sub(1, 20) or nil end
-- the version of an aura on this computer: found, text, number
local function localVersion(name)
    if sample then
        local m = sample.mine[name]
        return m ~= nil, m and m.ver, m and m.vn
    end
    local WA = WeakAuras
    if type(WA) ~= "table" or not WA.GetData then return false end
    -- (the version can be missing on the pack itself, e.g. updated without "Meta Data": then
    -- the first part that has one counts, or the number at the end of its link)
    local function look(id, depth)
        local d = ns.Call(WA.GetData, id)
        if type(d) ~= "table" then return false end
        local ver, vn = cleanVersion(d.semver), whole(d.version, 0, 1e9)
        if not vn and type(d.url) == "string" then vn = whole(tonumber(d.url:match("^https?://[^/]+/[^/]+/(%d+)")), 0, 1e9) end
        if not (ver or vn) and depth < 6 and type(d.controlledChildren) == "table" then
            for _, c in ipairs(d.controlledChildren) do
                local _, v, n = look(c, depth + 1)
                if v or n then return true, v, n end
            end
        end
        return true, ver, vn
    end
    return look(name, 0)
end
function Auras.LocalName(e) local g = got()[e.id]; return g and g[2] or e.id end

-- { id, t, by, note, who, size, h, n, code, icon, ver, vn, del; via, at (passed on) }
function Auras.CleanEntry(e)
    if type(e) ~= "table" or type(e.id) ~= "string" or e.id == "" or #e.id > 120 then return nil end
    local id = e.id:gsub("[|%c]", "")
    local t = whole(e.t, 1, ns.Now() + 3600)
    if not t or id == "" then return nil end
    local function text(v, n) return type(v) == "string" and v ~= "" and v:gsub("[|%c]", " "):sub(1, n) or nil end
    local out = { id = id, t = t, by = text(e.by, 64) }
    if e.del == true then out.del = true; return out end
    out.size = whole(e.size, 1, MAX_SIZE)
    out.h = type(e.h) == "string" and #e.h == 32 and e.h:match("^%x+$") or nil
    if not out.size or not out.h then return nil end
    out.note, out.n, out.code = text(e.note, 160), whole(e.n, 1, 999) or 1, e.code == true or nil
    out.who = type(e.who) == "string" and e.who:match("^%u+$") and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.who] and e.who or nil
    out.icon, out.ver, out.vn = Auras.CleanIcon(e.icon), cleanVersion(e.ver), whole(e.vn, 0, 1e9)
    return out
end

-- what counts for an aura: the confirmed entry, or a newer one somebody passed on
local function entry(id)
    local s = store()
    local e, r = s.list[id], s.relay and s.relay[id]
    if r and (not e or r.t > e.t) then return r end
    return e
end
Auras.Entry = entry
local function byHash(h)
    local s = store()
    for _, e in pairs(s.list) do if e.h == h then return e end end
    for _, e in pairs(s.relay or {}) do if e.h == h then return e end end
end

local function alive()
    local n = 0
    for _, e in pairs(store().list) do if not e.del then n = n + 1 end end
    return n
end
-- the shown list: newest first
function Auras.List()
    local s, out, seen = store(), {}, {}
    for _, src in ipairs({ s.list, s.relay or {} }) do
        for id in pairs(src) do
            local e = not seen[id] and entry(id)
            seen[id] = true
            if e and not e.del then out[#out + 1] = e end
        end
    end
    table.sort(out, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.id < b.id end)
    return out
end

local rx, tries = {}, {}     -- [sum] = { n, got, parts, at, check }; [sum] = { n, at } asked so far
function Auras.HasText(e) return e.h ~= nil and store().text[e.h] ~= nil end
function Auras.ForMe(e)
    local _, class = ns.Call(UnitClass, "player")
    return not e.who or e.who == class
end
-- is it on this computer, and as new as the guild's? "new" | "update" | "got" | "gone"
function Auras.Status(e)
    local g = got()[e.id]
    if not Auras.HasFA() then return g and (g[3] == e.h or g[1] >= e.t) and "got" or g and "update" or "new" end
    local found, ver, vn = localVersion(Auras.LocalName(e))
    if g and not found then return "gone" end
    if not found then return "new" end
    if g and (g[3] == e.h or g[1] >= e.t) then return "got" end
    local d = Auras.CompareVersions(ver, vn, e.ver, e.vn)
    if d and (d > 0 or d == 0 and not g) then return "got" end
    -- (there, but nobody can say how old: better once more than never)
    return "update"
end
-- does it come without a click? (asked for, or the copy everybody loads outside of instances)
function Auras.Comes(e)
    return store().want[e.id] == true or not sample and not ns.Call(IsInInstance)
end
-- … or on its way: "wait" (nobody online can send it) | "ask" | "load", percent. Until the
-- contents are complete nothing else shows, however old the version on this computer is.
function Auras.State(e)
    local r = rx[e.h]
    local pct = r and math.floor(r.got / r.n * 100) or nil
    if r and (r.check or GetTime() - r.at < QUIET) then return "load", pct end
    if not Auras.HasText(e) and Auras.Comes(e) then
        local t = tries[e.h]
        if not t or GetTime() - t.at < 6 then return r and "load" or "ask", pct end
        if r or store().want[e.id] or Auras.Status(e) ~= "got" then return "wait", pct end
    end
    return Auras.Status(e)
end
-- the version on this computer: text, false (there, but without a number) or nil, and how it compares (below 0 = older than the guild's)
function Auras.OwnVersion(e)
    if not Auras.HasFA() then return nil end
    local found, ver, vn = localVersion(Auras.LocalName(e))
    if not found then return nil end
    local g = got()[e.id]
    -- (no number in ForeverAuras: what was imported from this list is known all the same)
    if not (ver or vn) and g then
        if g[3] == e.h then ver, vn = e.ver, e.vn else ver, vn = g[4], g[5] end
    end
    if not ver and vn and vn == e.vn then ver = e.ver end
    return ver or vn and tostring(vn) or false, Auras.CompareVersions(ver, vn, e.ver, e.vn)
end
-- new ones and new versions (the number at the page's entry)
function Auras.NewCount()
    local n = 0
    for _, e in ipairs(Auras.List()) do
        if Auras.ForMe(e) then
            local st = Auras.Status(e)
            if st == "new" or st == "update" then n = n + 1 end
        end
    end
    return n
end

local function toast(list)
    if #list == 0 or not Auras.Settings().toast then return end
    local e = list[1]
    local ver = Auras.VersionText(e)
    local name = e.id .. (ver and "  " .. ver or "")
    ns.UI.Toast(L.AU_TOAST, #list > 1 and L.AU_TOAST_MANY:format(#list) or (Auras.Status(e) == "update" and L.AU_TOAST_UPD or L.AU_TOAST_NEW):format(name), nil,
        { kicker = L.AU_TOAST, style = "card", duration = 10, setIcon = #list == 1 and function(tex) return Auras.SetIcon(tex, e.icon) end or nil,
        lines = { ns.Theme.HexColor("muted", L.AU_TOAST_BY:format(Names.Display(e.by or "?"))) },
        action = function() ns.Window.Show("auras") end, actionText = L.AU_TOAST_OPEN })
end

local function prune()
    local s, used = store(), {}
    if sample then return end
    for id, e in pairs(s.list) do
        if e.del and ns.Now() - e.t > TOMBSTONE then s.list[id] = nil elseif e.h then used[e.h] = true end
    end
    for id, e in pairs(s.relay) do
        if ns.Now() - (e.at or 0) > RELAY_KEEP then s.relay[id] = nil else used[e.h] = true end
    end
    for h in pairs(s.text) do if not used[h] then s.text[h] = nil end end
    for id in pairs(s.want) do local e = entry(id); if not e or e.del or Auras.HasText(e) then s.want[id] = nil end end
end

-- entries into the own list; trusted = from somebody who may share. Returns what is new here.
function Auras.Merge(list, trusted, sender)
    local s, fresh, relays = store(), {}, 0
    for _ in pairs(s.relay) do relays = relays + 1 end
    for i, raw in ipairs(type(list) == "table" and list or {}) do
        if i > MAX_LIST * 2 then break end
        local e = Auras.CleanEntry(raw)
        local old, seen = e and s.list[e.id], e and entry(e.id)
        local r = e and s.relay[e.id]
        if e and trusted then
            if (not old or e.t > old.t) and (old and not old.del or e.del or alive() < MAX_LIST) then
                s.list[e.id] = e
                if not e.del and not (seen and seen.t == e.t) then fresh[#fresh + 1] = e end
            end
            if r and (e.t >= r.t or e.t >= (r.at or 0)) then s.relay[e.id] = nil end
        elseif e and not e.del and (not old or e.t > old.t) and (r and e.t > r.t or not r and relays < MAX_LIST)
            and not (e.by and Names.Same(e.by, Names.Me())) then
            -- passed on by a raider: shown, but marked until somebody who may share says the same
            e.via, e.at = sender, ns.Now()
            if not r then relays = relays + 1 end
            s.relay[e.id] = e
            fresh[#fresh + 1] = e
        end
    end
    prune()
    changed()
    return fresh
end

---------------------------------------------------------------------------
-- The contents: who has them? – then everybody who does sends a share of them, to all
---------------------------------------------------------------------------
local jobs, ticker = {}, nil     -- { h, p (Auras.Pack), todo = { number, … }, open = { [number] = true } }
local tokens, last, waiting = 0, GetTime(), 0
local rate, sentLately = RATE, {}     -- { { at, sum, number }, … }
Auras.Jobs = jobs
local function pump()
    local now = GetTime()
    tokens = math.min(BURST, tokens + (now - last) * rate)
    last = now
    if not jobs[1] then ticker:Cancel(); ticker = nil; return end
    if ns.InCombat() or ns.AddonMessagesBlocked() then return end
    if Comm.QueueSize() == 0 then waiting = 0 end
    while tokens >= 1 and waiting < AHEAD do
        local j = jobs[1]
        if not j then return end
        if sample or not IsInGuild() or not byHash(j.h) then table.remove(jobs, 1); return end
        j.at = j.at + 1
        local i = j.todo[j.at]
        if not i then table.remove(jobs, 1)
        elseif j.open[i] then
            j.open[i] = nil
            tokens, waiting = tokens - 1, waiting + 1
            local text, out = Auras.Message(j.p, j.h, i), false
            Auras.turn = (Auras.turn or 0) % #PREFIXES + 1
            Comm.SendRaw(PREFIXES[Auras.turn], text, "GUILD", { priority = "bulk", kind = "aura", build = function()
                if not out then
                    out = true; waiting = math.max(0, waiting - 1)
                    sentLately[#sentLately + 1] = { GetTime(), j.h, i }
                    if #sentLately > 30 then table.remove(sentLately, 1) end
                end
                return text
            end })
        end
    end
end
-- which = nil (everything) or fn(number)
local function sendText(h, which)
    local s = store().text[h]
    if not s then return end
    local j
    for _, x in ipairs(jobs) do if x.h == h then j = x end end
    if not j then j = { h = h, p = Auras.Pack(s), todo = {}, open = {}, at = 0 }; jobs[#jobs + 1] = j end
    for i = 1, j.p.n do
        if not j.open[i] and (not which or which(i, j.p.n)) then j.open[i] = true; j.todo[#j.todo + 1] = i end
    end
    ticker = ticker or ns.NewTicker("Auras.lua:send", 0.15, ns.Guard(pump))
end
-- The server says it is too much: wait, go on slower, and send again what it dropped
local slowedAt
ns.On("CHAT_MSG_SYSTEM", function(_, msg)
    if #sentLately == 0 or type(msg) ~= "string" or ns.IsSecret(msg) then return end
    if msg ~= ERR_CHAT_THROTTLED and not msg:find("number of messages that can be sent is limited", 1, true) then return end
    local now = GetTime()
    if now - sentLately[#sentLately][1] > 3 then return end
    tokens, last = -3 * rate, now
    if slowedAt and now - slowedAt < 3 then return end      -- (one line per dropped message)
    slowedAt, rate = now, math.max(2, rate * 0.75)
    store().slowed = { rate = rate, t = ns.Now() }
    local again = {}
    for _, x in ipairs(sentLately) do
        if now - x[1] < 2 then again[x[2]] = again[x[2]] or {}; again[x[2]][x[3]] = true end
    end
    for h, parts in pairs(again) do sendText(h, function(i) return parts[i] end) end
end)
-- (right after a loading screen the server is touchy)
ns.On("PLAYER_ENTERING_WORLD", function() tokens, last = -5 * RATE, GetTime() end)

-- what is missing, as hex digits of four parts each
local function missing(r)
    local out = {}
    for i = 1, r.n, 4 do
        local v = 0
        for k = 0, 3 do if i + k <= r.n and not r.parts[i + k] then v = v + 2 ^ k end end
        out[#out + 1] = ("%x"):format(v)
    end
    return table.concat(out)
end
local function isMissing(m, i)
    local v = tonumber(m:sub(math.floor((i - 1) / 4) + 1, math.floor((i - 1) / 4) + 1), 16) or 0
    return math.floor(v / 2 ^ ((i - 1) % 4)) % 2 == 1
end

local have = {}     -- [sum] = { at, names }: who said "I have it"
Comm.Register("AUG", function(data, sender, channel)
    if sample or channel ~= "GUILD" or type(data.h) ~= "string" or not ns.Guild.IsMember(sender) then return end
    -- (whoever waits for the same one gets it from this answer as well)
    if tries[data.h] then tries[data.h].at = GetTime() end
    local mine = have[data.h]
    if not mine or GetTime() - mine.at > 3 then have[data.h] = { at = GetTime(), names = {} }
    -- (two ask at the same time: the first by name says who sends, the answers count for both)
    elseif mine.me and Names.Key(sender) < Names.Me() then mine.me = nil end
    if not store().text[data.h] or not byHash(data.h) or ns.InCombat() then return end
    ns.After(math.random() * 0.8, function()
        local x = have[data.h]
        if x and #x.names < MAX_SENDERS then Comm.Send("AUH", { h = data.h, b = #jobs > 0 or nil }, "GUILD", { priority = "alert" }) end
    end)
end)
Comm.Register("AUH", function(data, sender, channel)
    local x = channel == "GUILD" and type(data.h) == "string" and have[data.h]
    if not x or not ns.Guild.IsMember(sender) or broken[data.h] and not Auras.IsSharer(sender) then return end
    for _, n in ipairs(x.names) do if n == sender then return end end
    -- (those who are sending something else already come last)
    if data.b then x.names[#x.names + 1] = sender else table.insert(x.names, 1, sender) end
end)
-- "you, you and you: send these"
Comm.Register("AUS", function(data, sender, channel)
    if sample or channel ~= "GUILD" or type(data.h) ~= "string" or type(data.w) ~= "table" or not ns.Guild.IsMember(sender) then return end
    if tries[data.h] then tries[data.h].at = GetTime() end
    local m = type(data.m) == "string" and data.m:match("^%x+$") or nil
    local n = math.min(#data.w, MAX_SENDERS)
    for k = 1, n do
        if type(data.w[k]) == "string" and Names.Same(data.w[k], Names.Me()) and byHash(data.h) then
            sendText(data.h, function(i) return i % n == k - 1 and (not m or isMissing(m, i)) end)
            return
        end
    end
end)

local function byStart(h8)
    local s = store()
    for _, e in pairs(s.list) do if e.h and e.h:sub(1, 8) == h8 then return e end end
    for _, e in pairs(s.relay) do if e.h:sub(1, 8) == h8 then return e end end
end
local function receive(raw, channel, from)
    if sample or channel ~= "GUILD" or Names.IsMe(from) then return end
    local sender = Names.Key(from)
    if not sender or not ns.Guild.IsMember(sender) then return end
    local mode, h8, i, n, piece = Auras.ReadMessage(raw)
    local e = mode and byStart(h8)
    if not e or broken[e.h] and not Auras.IsSharer(sender) then return end
    -- somebody else just sent this part: everybody has it, no need to send it again
    for _, j in ipairs(jobs) do if j.h == e.h then j.open[i] = nil end end
    if Auras.HasText(e) then return end
    local r = rx[e.h]
    if not r or not r.check and (r.n ~= n or r.mode ~= mode) then r = { n = n, mode = mode, got = 0, parts = {}, t0 = GetTime(), from = {} }; rx[e.h] = r end
    r.at, r.from[sender] = GetTime(), true
    if tries[e.h] then tries[e.h].n = 0 end
    if r.check then return end
    if not r.parts[i] then r.parts[i] = piece; r.got = r.got + 1 end
    if r.got >= n then
        r.check = true
        local text = Auras.Unpack(mode, table.concat(r.parts))
        local function done(sum)
            rx[e.h] = nil
            local now, want = byHash(e.h), store().want
            if not now then return end
            local asked = want[now.id]
            if #text == e.size and sum == e.h and isString(text) then
                store().text[e.h] = text
                want[now.id], tries[e.h] = nil, nil
                -- (how long it really took, for the next look at the speed)
                local k = 0
                for _ in pairs(r.from) do k = k + 1 end
                store().last = { size = e.size, s = math.floor((GetTime() - r.t0) * 10) / 10, from = k, t = ns.Now() }
                if asked then ns.Print(L.AU_READY:format(now.id)) end
                Auras.Plan(1)
            else
                broken[e.h] = true
                if asked then ns.Print(L.AU_ERR_BROKEN:format(now.id)) end
                Auras.Plan(10)
            end
            changed()
        end
        if #text == e.size then Auras.HashLater(text, done) else done() end
    end
    changedSoon()
end
for _, p in ipairs(PREFIXES) do Comm.Listen(p, receive) end

-- What this addon still needs: what was asked for, new versions of what is imported,
-- then a copy of everything else, so that importing needs no wait and there is always
-- somebody who can hand it on (not inside dungeons and raids). One at a time, in ever longer
-- steps; as soon as somebody comes online it asks again.
local function due(e)
    local t, r = tries[e.h], rx[e.h]
    if not t then return true end
    return GetTime() - t.at >= ((r or t.told) and t.n <= 1 and QUIET + 2 or math.min(1800, 60 * 2 ^ math.max(0, t.n - 1)))
end
local function nextWanted()
    local s, best, rank = store(), nil, 9
    local copy = not ns.Call(IsInInstance)
    for _, e in ipairs(Auras.List()) do
        if not Auras.HasText(e) then
            local r = s.want[e.id] and 1 or got()[e.id] and Auras.ForMe(e) and Auras.Status(e) == "update" and 2 or copy and 3 or nil
            if r and r < rank and due(e) then best, rank = e, r end
        end
    end
    return best
end
local function anyWanted()
    for _, e in ipairs(Auras.List()) do if not Auras.HasText(e) then return true end end
    return false
end
local planned
local function fetch()
    planned = nil
    if sample or not IsInGuild() or not anyWanted() then return end
    if ns.InCombat() or ns.AddonMessagesBlocked() then Auras.Plan(10); return end
    for _, r in pairs(rx) do if r.check or GetTime() - r.at < QUIET then Auras.Plan(4); return end end
    local e = nextWanted()
    if e then
        local t = tries[e.h] or { n = 0 }
        t.n, t.at = t.n + 1, GetTime()
        tries[e.h] = t
        local x = have[e.h]
        if not x or GetTime() - x.at > 1 then x = { at = GetTime(), names = {}, me = true } end
        have[e.h] = x
        Comm.Send("AUG", { h = e.h }, "GUILD", { priority = "alert" })
        ns.After(1.6, function()
            if have[e.h] ~= x or not x.me or #x.names == 0 or Auras.HasText(e) then changed(); return end
            t.told = true
            local w = {}
            for i = 1, math.min(#x.names, MAX_SENDERS) do w[i] = x.names[i] end
            Comm.Send("AUS", { h = e.h, w = w, m = rx[e.h] and missing(rx[e.h]) or nil }, "GUILD", { priority = "alert" })
        end)
        changed()
        ns.After(7, changed)
    end
    Auras.Plan(e and 9 or 30)
end
function Auras.Plan(delay)
    local at = GetTime() + delay
    if planned and planned <= at then return end
    planned = at
    ns.After(delay, function() if planned == at then fetch() end end)
end

function Auras.Get(e)
    if sample then
        sample.want[e.id] = true
        tries[e.h] = { n = 1, at = GetTime() }
        changed()
        local step = 0
        local function tick()
            if not sample or not entry(e.id) then return end
            step = step + 1
            sample.want[e.id] = nil
            rx[e.h] = { n = 5, got = step, at = GetTime(), parts = {} }
            if step >= 5 then rx[e.h] = nil; sample.text[e.h] = "" else ns.After(0.5, tick) end
            changed()
        end
        ns.After(0.8, tick)
        return
    end
    if Auras.HasText(e) then return end
    store().want[e.id] = true
    tries[e.h] = nil
    changed()
    Auras.Plan(0)
end

---------------------------------------------------------------------------
-- Sharing
---------------------------------------------------------------------------
-- the own auras: { { id, icon, group, n, depth, pack, ver, vn } }; depth 0 = packs and auras
-- without a group, deeper ones name the pack they are in
function Auras.Mine()
    local a = api()
    local all = sample and sample.mine or a and ns.Call(a.GetAuras, a)
    local out = {}
    if type(all) ~= "table" then return out end
    local function count(id, seen)
        local n, d = 0, all[id]
        if not d or seen[id] then return 0 end
        seen[id] = true
        if not d.children then return 1 end
        for _, c in ipairs(d.children) do n = n + count(c, seen) end
        return n
    end
    local function add(id, depth, pack)
        local d = all[id]
        if not d or depth > 6 then return end
        local _, ver, vn = localVersion(id)
        out[#out + 1] = { id = id, icon = d.icon, group = d.children ~= nil, n = count(id, {}), depth = depth, pack = pack, ver = ver, vn = vn }
        for _, c in ipairs(d.children or {}) do add(c, depth + 1, pack or id) end
    end
    local top = {}
    for id, d in pairs(all) do if not d.parent or not all[d.parent] then top[#top + 1] = id end end
    table.sort(top, function(x, y) return x:lower() < y:lower() end)
    for _, id in ipairs(top) do add(id, 0) end
    return out
end

-- does it bring code of its own? (only looks at the tables, runs nothing)
local function hasCode(t, depth)
    if type(t) ~= "table" or depth > 12 then return false end
    if t.do_custom == true or t.do_custom_load == true or t.do_custom_unload == true then return true end
    if t.type == "custom" and (type(t.custom) == "string" or type(t.customVariables) == "string") then return true end
    if type(t.customText) == "string" and t.customText:find("%S") then return true end
    for _, v in pairs(t) do if type(v) == "table" and hasCode(v, depth + 1) then return true end end
    return false
end
Auras.HasCode = hasCode

-- the import string of an own aura: { s, size, code } or nil, why
function Auras.Export(id)
    if sample then return { s = "!FA:2!" .. ("Sample"):rep(900), size = 5406 } end
    if ns.InCombat() then return nil, L.AU_ERR_COMBAT end
    local a = api()
    local s = a and ns.Call(a.ExportAura, a, id)
    if type(s) ~= "string" or not s:match("^![FW]A:%d+![%w%(%)]+$") then return nil, L.AU_ERR_EXPORT end
    if #s > MAX_SIZE then return nil, L.AU_TOO_BIG:format(Auras.SizeText(#s), Auras.SizeText(MAX_SIZE)) end
    -- (read back once: what cannot be read here cannot be imported by the others)
    local d = ns.Call(a.DecodeAuraString, a, s)
    if type(d) ~= "table" then return nil, L.AU_ERR_EXPORT end
    return { s = s, size = #s, code = hasCode(d, 0) }
end

-- m = { id, icon, n, ver, vn }, x = Auras.Export(id); returns true or false, why
function Auras.Share(m, x, note, who, as)
    if not Auras.MayShare() then return false, L.AU_ERR_OFFICER end
    local s = store()
    local id = (as or m.id):gsub("[|%c]", "")
    local old = entry(id)
    if not (s.list[id] and not s.list[id].del) and alive() >= MAX_LIST then return false, L.AU_ERR_FULL:format(MAX_LIST) end
    local e = Auras.CleanEntry({ id = id, t = math.max(ns.Now(), (old and old.t or 0) + 1), by = Names.Me(), note = note, who = who,
        size = #x.s, h = Auras.Hash(x.s), n = m.n, code = x.code, icon = m.icon, ver = m.ver, vn = m.vn })
    if not e then return false, L.AU_ERR_EXPORT end
    s.list[e.id], s.relay[e.id], s.want[e.id] = e, nil, nil
    s.text[e.h] = x.s
    got()[e.id] = { e.t, m.id, e.h }
    prune()
    if not sample then
        Comm.Send("AUL", { l = { e } }, "GUILD", { priority = "normal" })
        -- the contents right behind it: everybody online keeps a copy for those who come later
        ns.After(0.5, function() sendText(e.h) end)
    end
    ns.Print(L.AU_SHARED:format(e.id))
    changed()
    return true
end
-- the same aura as it is on this computer now, with its note
function Auras.CanRenew(e)
    return Auras.MayShare() and Auras.HasFA() and localVersion(Auras.LocalName(e)) == true
end
function Auras.ShareAgain(e)
    local name = Auras.LocalName(e)
    for _, m in ipairs(Auras.Mine()) do
        if m.id == name then
            local x, why = Auras.Export(m.id)
            if not x then ns.Print(why); return false end
            return Auras.Share(m, x, e.note, e.who, e.id)
        end
    end
    ns.Print(L.AU_ERR_EXPORT)
    return false
end
function Auras.Remove(e)
    if not Auras.MayShare() then return end
    local s = store()
    local d = { id = e.id, t = math.max(ns.Now(), e.t + 1), by = Names.Me(), del = true }
    s.list[e.id], s.relay[e.id], s.want[e.id] = d, nil, nil
    prune()
    if not sample then Comm.Send("AUL", { l = { d } }, "GUILD", { priority = "normal" }) end
    changed()
end

-- A newer version on this computer than the guild has (somebody who may share just
-- imported it): offers to share it. Once per version.
function Auras.NewerHere(e)
    if not Auras.MayShare() or not Auras.HasFA() then return nil end
    local found, ver, vn = localVersion(Auras.LocalName(e))
    local d = found and Auras.CompareVersions(ver, vn, e.ver, e.vn)
    return d and d > 0 and (ver or tostring(vn)) or nil
end
function Auras.Offer(e, ver)
    ns.UI.Toast(L.AU_TOAST, e.id .. "  " .. ver, nil, { kicker = L.AU_OFFER, style = "highlight", duration = 45, wrap = 2,
        setIcon = function(tex) return Auras.SetIcon(tex, e.icon) end,
        lines = { ns.Theme.HexColor("textDim", L.AU_OFFER_HAS:format(Auras.VersionText(e) or "?")), ns.Theme.HexColor("textDim", L.AU_OFFER_ASK) },
        buttons = { { L.AU_OFFER_YES, function()
            local now = entry(e.id)
            if now and not now.del then Auras.ShareAgain(now) end
        end, true }, { L.AU_OFFER_NO } } })
end
function Auras.CheckNewer()
    if sample or ns.InCombat() or not Auras.Settings().offer or not api() or not Auras.MayShare() then return end
    local offered = Auras.Settings().offered
    for _, e in ipairs(Auras.List()) do
        local ver = Auras.NewerHere(e)
        if ver and offered[e.id] ~= ver then
            offered[e.id] = ver
            Auras.Offer(e, ver)
            return
        end
    end
end
-- looks while the window of ForeverAuras is open (imports happen there), and once afterwards
local watching
local function watch()
    if watching then return end
    local n = 0
    watching = ns.NewTicker("Auras.lua:watch", 3, ns.Guard(function()
        n = n + 1
        Auras.CheckNewer()
        local open = type(WeakAuras) == "table" and WeakAuras.IsOptionsOpen and ns.Call(WeakAuras.IsOptionsOpen)
        if not open and n > 5 then watching:Cancel(); watching = nil; changed() end
    end))
end
Auras.Watch = watch
ns.After(20, function()
    if type(WeakAuras) == "table" and hooksecurefunc then
        for _, f in ipairs({ "OpenOptions", "Import" }) do
            if type(WeakAuras[f]) == "function" then hooksecurefunc(WeakAuras, f, function() ns.Safe(watch) end) end
        end
    end
    Auras.CheckNewer()
end)

-- opens the import window of ForeverAuras; what the player says there comes back
function Auras.Import(e)
    if sample then
        got()[e.id] = { e.t, e.id, e.h }
        sample.mine[e.id] = { icon = e.icon, ver = e.ver, vn = e.vn }
        changed()
        return true
    end
    if ns.InCombat() then ns.Print(L.AU_ERR_COMBAT); return false end
    local a, x = api(), store().text[e.h]
    if not a then ns.Print(L.AU_NO_FA); return false end
    if not x then Auras.Get(e); return false end
    local t, h, ver, vn = e.t, e.h, e.ver, e.vn
    local ok, opened, why = pcall(a.ImportAura, a, x, function(accepted, id)
        if accepted then
            Auras.Settings().got[e.id] = { t, type(id) == "string" and id or e.id, h, ver, vn }
            changed()
        end
    end)
    if not ok or not opened then
        ns.Print(L.AU_ERR_IMPORT:format(tostring(ok and why or opened)))
        return false
    end
    return true
end

---------------------------------------------------------------------------
-- Keeping the list the same everywhere
---------------------------------------------------------------------------
-- one number for "what I know" (confirmed entries and who may share)
local function digest()
    local s = store()
    local sum, n, t = (s.may and s.may.t or 0) % 2147483647, 0, 0
    for id, e in pairs(s.list) do
        local x = e.t % 2147483647
        for i = 1, #id do x = (x * 31 + id:byte(i)) % 2147483647 end
        sum, n, t = (sum + x) % 2147483647, n + 1, math.max(t, e.t)
    end
    return sum, n, t
end

local function sendList()
    local s, out = store(), {}
    for _, e in pairs(s.list) do out[#out + 1] = e end
    table.sort(out, function(a, b) return a.t > b.t end)
    if #out == 0 and s.may then Comm.Send("AUL", { l = {}, m = s.may }, "GUILD", { priority = "normal" }) end
    -- (a few entries per message: a long list does not hang on one lost piece)
    for i = 1, #out, 6 do
        local part = {}
        for k = i, math.min(#out, i + 5) do part[#part + 1] = out[k] end
        Comm.Send("AUL", { l = part, m = i == 1 and s.may or nil }, "GUILD", { priority = "normal" })
    end
end

Comm.Register("AUL", function(data, sender, channel)
    if sample or channel ~= "GUILD" or not ns.Guild.IsMember(sender) then return end
    local s = store()
    -- who may share: only from officers. Then what these people passed on before counts.
    local m = ns.Guild.IsOfficer(sender) and cleanMay(data.m)
    if m and m.t > Auras.Allowed().t then
        s.may = m
        for id, r in pairs(s.relay) do
            if r.via and Auras.IsSharer(r.via) then r.via, r.at, s.relay[id] = nil, nil, nil; s.list[id] = r end
        end
    end
    if type(data.l) == "table" and #data.l > 1 then Comm.Answered("aura-list") end
    local tell = {}
    for _, e in ipairs(Auras.Merge(data.l, Auras.IsSharer(sender), sender)) do
        if Auras.ForMe(e) and Auras.Status(e) ~= "got" then tell[#tell + 1] = e end
    end
    toast(tell)
    Auras.Plan(2 + math.random() * 2)
end)

local function ask(reply)
    if sample or not IsInGuild() then return end
    local d, n, t = digest()
    Comm.Send("AUQ", { d = d, n = n, t = t, r = reply or nil }, "GUILD", { priority = "normal" })
end
-- the page was opened: look for something newer (at most once a minute)
local lookedAt
function Auras.Look()
    if sample or lookedAt and GetTime() - lookedAt < 60 then return end
    lookedAt = GetTime()
    ask()
end
Comm.Register("AUQ", function(data, sender, channel)
    if sample or channel ~= "GUILD" or not ns.Num(data.d) or not ns.Guild.IsMember(sender) then return end
    -- somebody came online who may have what is missing here
    if not data.r and next(tries) then
        wipe(tries)
        Auras.Plan(9 + math.random() * 5)
    end
    local d, n, t = digest()
    if data.d == d then return end
    if Auras.MayShare() then
        Comm.ReplyOnce("aura-list", 0.3, 2, sendList)
    elseif n > 0 and (t > (tonumber(data.t) or 0) or n > (tonumber(data.n) or 0)) then
        -- nobody who may share answered: a raider's copy is better than nothing
        Comm.ReplyOnce("aura-list", 5, 10, sendList)
    end
    -- and the other way round (at most every 5 minutes, never as an answer to an answer)
    if not data.r and (not Auras.askedAt or GetTime() - Auras.askedAt > 300) then
        Auras.askedAt = GetTime()
        ns.After(30 + math.random() * 20, function() ask(true) end)
    end
end)
ns.After(8, function() Auras.Look() end)
ns.After(14, function() Auras.Plan(math.random() * 5) end)

---------------------------------------------------------------------------
-- Test: a sample list, only on this screen
---------------------------------------------------------------------------
function Auras.EndTest()
    if not sample then return end
    sample, Auras.testing = nil, nil
    wipe(tries); wipe(rx)
    changed()
end
function Auras.Test(quiet)
    if sample then Auras.EndTest(); if not quiet then return end end
    Auras.testing = true
    wipe(tries); wipe(rx)
    local now = ns.Now()
    sample = { list = {}, relay = {}, text = {}, want = {}, got = {}, may = { l = { Names.Key("Lunara") }, t = now }, mine = {
        ["Raid Essentials"] = { icon = 134400, ver = "1.2.0", children = { "Boss Timers", "Debuff On You", "Interrupt Helper" } },
        ["Boss Timers"] = { icon = 134376, parent = "Raid Essentials", children = { "Timer 1", "Timer 2" } },
        ["Timer 1"] = { parent = "Boss Timers" }, ["Timer 2"] = { parent = "Boss Timers" },
        ["Debuff On You"] = { icon = 136066, parent = "Raid Essentials" }, ["Interrupt Helper"] = { icon = 132219, parent = "Raid Essentials" },
        ["Trinket Cooldowns"] = { icon = 133434, ver = "1.0.3" }, ["Low Mana"] = { icon = 136222 },
        ["Interrupt Rotation"] = { icon = 132219, ver = "1.0.3" }, ["Consumables Check"] = { icon = 134877, ver = "2.1.5" },
    } }
    for i, e in ipairs({
        { "Hyjal Summit – Raid Pack", 3600, "Aldren", "Boss debuffs and warnings. Please import before Sunday.", nil, 41200, 14, true, 136066, "1.0.13" },
        { "Interrupt Rotation", 86400, "Aldren", "Shows whose turn it is.", nil, 9800, 3, true, 132219, "1.0.4" },
        { "Hunter Trap Timer", 4 * 86400, "Lunara", nil, "HUNTER", 3100, 1, nil, 135834, "1.1.0" },
        { "Consumables Check", 9 * 86400, "Lunara", "Flask, food and oil at a glance.", nil, 12600, 6, nil, 134877, "2.1.4" },
        { "Low Mana Warning", 20 * 86400, "Aldren", nil, nil, 2200, 1, nil, 136222 },
    }) do
        sample.list[e[1]] = { id = e[1], t = now - e[2], by = Names.Key(e[3]), note = e[4], who = e[5], size = e[6], h = "sample" .. i, n = e[7], code = e[8], icon = e[9], ver = e[10] }
    end
    sample.got["Interrupt Rotation"] = { now - 9 * 86400, "Interrupt Rotation" }
    sample.got["Consumables Check"] = { now - 9 * 86400, "Consumables Check" }
    sample.text.sample5 = ""
    changed()
    if quiet then return end
    ns.Window.Show("auras")
    ns.Print(L.TEST_TAG .. " " .. L.AU_TEST_NOTE)
    local e = entry("Consumables Check")
    ns.After(3, function() if sample then Auras.Offer(e, "2.1.5") end end)
end
