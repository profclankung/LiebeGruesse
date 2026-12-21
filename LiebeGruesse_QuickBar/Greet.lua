-- Login greetings: when a listed character comes online, a line waits in the
-- quick actions bar 5 s later ("Salty Brown is online – click: “glaun hs”");
-- your click writes the greeting into guild chat (a click is your own action,
-- nothing is sent automatically). Once a day per greeting and account – a click
-- or the greeting typed by hand counts. The greeted player (and his own
-- characters) get no line. The list is configurable: Settings › Quick actions
-- › Login greetings (settings.greet.list). Nothing runs while idle: one system
-- chat line is parsed, a one-shot 5 s timer per greeting, the bar's own timer.
local _, ns = ...
local L, Names = ns.L, ns.Names
local Greet = ns.NewModule("greet")
ns.Greet = Greet

Greet.DELAY = 5          -- seconds after the online message, so the player surely sees it
Greet.MAX_TEXT = 200
Greet.MAX_NAMES = 10
-- defaults (guild tradition): the first two were the fixed list before 1.0.98; ids stay
-- the same, so "done today" and the "Fastest greeter" entries carry over
Greet.DEFAULTS = {
    { id = "salty", names = { "Salty Brown", "Salty Yellow" }, text = "glaun hs" },
    { id = "marcha", names = { "Mar Cha" }, text = "marcha hs" },
    { id = "rogslay", names = { "Rogslay Rog" }, text = "ich liebe die oma" },
    { id = "liebe", names = { "Liebe Grüße" }, text = "LG" },
}

local function enabled() return ns.Database.ModuleOn("greet") end
Greet.Enabled = enabled

local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- a message: no "|", one line, at most 200 characters
function Greet.CleanText(text)
    text = trim(tostring(text or ""):gsub("|", ""):gsub("[\r\n]+", " "))
    if #text > Greet.MAX_TEXT then text = trim(text:sub(1, Greet.MAX_TEXT)) end
    return text
end

-- "salty brown, Salty Yellow ,," -> { "Salty Brown", "Salty Yellow" } (no doubles, at most 10)
function Greet.ParseNames(input)
    local out, seen = {}, {}
    local parts = type(input) == "table" and input or {}
    if type(input) == "string" then for p in input:gmatch("[^,;]+") do parts[#parts + 1] = p end end
    for _, p in ipairs(parts) do
        local key = type(p) == "string" and Names.Key(trim(p:gsub("|", ""))) or nil
        if key and #key <= 40 and not seen[key] and #out < Greet.MAX_NAMES then
            seen[key] = true
            out[#out + 1] = Names.Display(key)
        end
    end
    return out
end

local function copyDefault(d)
    return { id = d.id, names = Greet.ParseNames(d.names), text = d.text, on = true }
end

local idCount = 0
function Greet.NewId()
    idCount = idCount + 1
    return ("g%d%d"):format(time and time() or 0, idCount)
end

-- settings.greet = { list = { { id, names, text, on } }, seen = { [default id] = true } }
-- First run (1.0.98): the old fixed list + "Rogslay Rog" become the list, all on.
-- Defaults added in later versions join once (seen), a deleted default stays deleted.
local repaired   -- the list table checked this session
function Greet.Settings()
    local s = ns.Database.Settings()
    if type(s.greet) ~= "table" then s.greet = {} end
    local g = s.greet
    if type(g.seen) ~= "table" then g.seen = {} end
    if type(g.list) ~= "table" then g.list = {} end
    for _, d in ipairs(Greet.DEFAULTS) do
        if not g.seen[d.id] then
            g.seen[d.id] = true
            local have = false
            for _, e in ipairs(g.list) do if type(e) == "table" and e.id == d.id then have = true end end
            if not have then g.list[#g.list + 1] = copyDefault(d) end
        end
    end
    if repaired == g.list then return g end
    repaired = g.list
    -- odd or hand-edited entries are repaired or dropped (once per session)
    local ids = {}
    for i = #g.list, 1, -1 do
        local e = g.list[i]
        if type(e) ~= "table" then table.remove(g.list, i)
        else
            if type(e.id) ~= "string" or e.id == "" or ids[e.id] then e.id = Greet.NewId() end
            ids[e.id] = true
            e.names = Greet.ParseNames(type(e.names) == "table" and e.names or {})
            e.text = Greet.CleanText(type(e.text) == "string" and e.text or "")
            if e.on == nil then e.on = true end
        end
    end
    return g
end

function Greet.List() return Greet.Settings().list end

function Greet.Get(id)
    for _, e in ipairs(Greet.List()) do if e.id == id then return e end end
end

-- settings page: add / remove / reset
function Greet.Add(names, text)
    local e = { id = Greet.NewId(), names = Greet.ParseNames(names or {}), text = Greet.CleanText(text or ""), on = true }
    local list = Greet.List()
    list[#list + 1] = e
    return e
end
function Greet.Delete(id)
    local list = Greet.List()
    for i, e in ipairs(list) do
        if e.id == id then
            table.remove(list, i)
            if ns.QuickBar then ns.QuickBar.Remove("greet-" .. id) end
            return true
        end
    end
end
function Greet.Reset()
    local g = Greet.Settings()
    for _, e in ipairs(g.list) do if ns.QuickBar then ns.QuickBar.Remove("greet-" .. e.id) end end
    g.list = {}
    for _, d in ipairs(Greet.DEFAULTS) do g.list[#g.list + 1] = copyDefault(d); g.seen[d.id] = true end
end

function Greet.Today() return date("%Y-%m-%d") end

-- per account: one player greets once a day, also when switching characters
local function days()
    local s = ns.Database.Settings()
    s.greetDays = s.greetDays or {}
    return s.greetDays
end
function Greet.Done(id) return days()[id] == Greet.Today() end
local function markDone(id) days()[id] = Greet.Today() end
Greet.MarkDone = markDone

local function usable(e) return e.on ~= false and e.text ~= "" and #e.names > 0 end

-- the (switched on) greeting entry for a character name, or nil
function Greet.For(name)
    if type(name) ~= "string" or name == "" then return nil end
    local key = Names.Key(name)
    if not key then return nil end
    for _, g in ipairs(Greet.List()) do
        if usable(g) then
            for _, n in ipairs(g.names) do
                if Names.Same(Names.Key(n), key) then return g end
            end
        end
    end
end

-- the greeted player himself: one of the entry's characters is you or one of your characters
function Greet.IsMine(g)
    for _, n in ipairs(g.names) do
        local key = Names.Key(n)
        if Names.Same(key, Names.Me()) then return true end
        if ns.Roster and ns.Roster.IsMine and ns.Try(ns.Roster.IsMine, key) then return true end
    end
    return false
end

-- "|Hplayer:Salty Brown|h[Salty Brown]|h has come online." -> "Salty Brown"
local onlinePattern
function Greet.OnlineName(text)
    if type(text) ~= "string" then return nil end
    if not onlinePattern then
        local fmt = ERR_FRIEND_ONLINE_SS or "|Hplayer:%s|h[%s]|h has come online."
        onlinePattern = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.-)") .. "$"
    end
    local link, shown = text:match(onlinePattern)
    return shown or link
end

local function inCombat()
    return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and ns.Call(UnitAffectingCombat, "player") == true) or false
end

-- the quick action line for a greeting; who = the character that came online.
-- test = true: a click only prints (nothing sent, nothing marked)
function Greet.Line(g, who, test)
    local text = g.text
    return {
        key = (test and "greet-test-" or "greet-") .. g.id, kind = "greet", group = test and "sample" or "greet",
        test = test or nil, icon = "message-circle",
        text = L.GREET_LINE:format(who), sub = L.GREET_LINE_SUB:format(text), sends = text,
        tip = { L.GREET_LINE_TIP:format(table.concat(g.names, ", ")) },
        onClick = function(e)
            if e.test then ns.Print("%s %s", L.TEST_TAG, text); return true end
            -- typed by hand meanwhile: nothing more to do
            if Greet.Done(g.id) then return true end
            -- never from combat: the line stays, a click after the fight sends it
            if inCombat() then ns.Print(L.GREET_COMBAT); return false end
            if ns.SendChat(text, "GUILD") then markDone(g.id); return true end
            return false
        end,
    }
end

local pending = {}

function Greet.Trigger(name)
    if not enabled() or not IsInGuild() then return end
    local g = Greet.For(name)
    if not g or Greet.Done(g.id) or pending[g.id] then return end
    -- the greeted player (and his own characters) get no line
    if Greet.IsMine(g) then return end
    if not ns.Guild.IsMember(Names.Key(name)) then return end
    if ns.QuickBar and not ns.QuickBar.KindOn("greet") then return end
    pending[g.id] = true
    local who = Names.Display(Names.Key(name))
    -- a few seconds later, so the line is surely seen (the login screen is over)
    ns.After(Greet.DELAY, function()
        pending[g.id] = nil
        if not enabled() or Greet.Done(g.id) or not usable(g) or not Greet.Get(g.id) then return end
        if ns.QuickBar then ns.QuickBar.Add(Greet.Line(g, who)) end
    end)
end

ns.On("CHAT_MSG_SYSTEM", function(_, text)
    if ns.IsSecret(text) then return end
    local name = Greet.OnlineName(text)
    if name then Greet.Trigger(name) end
end)

-- typed by hand: counts as today's greeting, its line goes away
ns.On("CHAT_MSG_GUILD", function(_, text, sender)
    if ns.IsSecret(text) or ns.IsSecret(sender) or type(text) ~= "string" or type(sender) ~= "string" then return end
    if not Names.IsMe(sender) then return end
    local lower = trim(text):lower()
    for _, g in ipairs(Greet.List()) do
        if g.text ~= "" and lower == g.text:lower() then
            markDone(g.id)
            if ns.QuickBar then ns.QuickBar.Remove("greet-" .. g.id) end
        end
    end
end)

-- sample lines for the settings preview: the switched-on greetings with their own names
function Greet.Samples(n)
    local out = {}
    if not enabled() then return out end
    for _, g in ipairs(Greet.List()) do
        if usable(g) and #out < (n or 1) then
            out[#out + 1] = Greet.Line(g, g.names[1], true)
        end
    end
    return out
end

-- /lg test greet: the greetings and whether you already wrote them today, plus a
-- sample line in the quick actions bar (a click only prints, nothing is sent)
function Greet.Test()
    local list = Greet.List()
    for _, g in ipairs(list) do
        ns.Print(L.GREET_TEST:format(#g.names > 0 and table.concat(g.names, " / ") or "–", ns.Theme.HexColor("text", g.text),
            (g.on == false and L.GREET_TEST_OFF) or (Greet.Done(g.id) and L.GREET_TEST_DONE) or L.GREET_TEST_OPEN))
    end
    local sample
    for _, g in ipairs(list) do if usable(g) then sample = g; break end end
    sample = sample or copyDefault(Greet.DEFAULTS[1])
    if not ns.QuickBar or not ns.QuickBar.Add(Greet.Line(sample, sample.names[1], true)) then
        ns.Print(L.QK_OFF_PRINT)
    end
end
