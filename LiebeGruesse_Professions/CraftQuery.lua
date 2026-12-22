-- Guild chat craft lookup: "!lg brawlers leather" (or an item link) is
-- answered by exactly one addon user in guild chat.
--   * fuzzy search: apostrophes, case, plural and small typos do not matter
--   * answers stay short: best match plus "+N more", recipe families in one line
--   * nothing found: "Did you mean …?"
--   * the answering client is elected: clients out of combat and with recipe
--     data win; nobody answers from combat (the game may block chat there)
--   * answers are English only: clients in another language never answer
--     (their recipe names would be in that language), and current versions
--     always win the election against older ones
local _, ns = ...
local Craft = {}
ns.CraftQuery = Craft
local L, Names, Comm, Crafts = ns.L, ns.Names, ns.Comm, ns.Crafts

local recent = {}       -- [query] = time of the last answer
local pending = {}      -- [query] = { token, timer }
local claims = {}       -- [query] = lowest token seen
local REPEAT = 30
local lastAnswer = -1   -- GetTime() of the last "[LG] …" line in guild chat (any client)
local BACKUP_WAIT = 5   -- no answer this long after a question: one more round
local MAX_CHAT = 250

local function settings() return ns.Database.Settings().craft end

-- only English clients answer: recipe and item names come from the client
local function englishClient()
    local locale = GetLocale and ns.Call(GetLocale)
    return locale == nil or locale == "enUS" or locale == "enGB"
end
Craft.EnglishClient = englishClient
-- claims below every older version's token (those are 1 or higher)
local CLAIM_BASE = -10000000

local function crafterText(list, max)
    local parts = {}
    for i, key in ipairs(list) do
        if i > max then parts[#parts + 1] = L.CRAFT_MORE:format(#list - max); break end
        local name = Crafts.DisplayName(key)
        parts[#parts + 1] = name .. (Crafts.Online(key) and " (online)" or "")
    end
    return table.concat(parts, ", ")
end

-- longest common word prefix of several names ("Brawler's Leather")
local function commonPrefix(names)
    local first = {}
    for w in names[1]:gmatch("%S+") do first[#first + 1] = w end
    local n = #first
    for i = 2, #names do
        local j = 0
        for w in names[i]:gmatch("%S+") do
            j = j + 1
            if j > n or w ~= first[j] then j = j - 1; break end
        end
        n = math.min(n, j)
    end
    if n <= 0 then return nil end
    return table.concat(first, " ", 1, n)
end

local function trim(text)
    if #text <= MAX_CHAT then return text end
    return text:sub(1, MAX_CHAT - 3) .. "..."
end

-- "Enchanting: Enchant Cloak - Agility", "Formula: …" → "Enchant Cloak - Agility"
local RECIPE_WORDS = { formula = true, pattern = true, plans = true, recipe = true, schematic = true, manual = true }
local function stripPrefix(text)
    local head, rest = tostring(text or ""):match("^%s*([^:]+):%s*(.+)$")
    if head and (Crafts.ProfKey(head) or RECIPE_WORDS[head:lower()]) then return rest end
    return text
end
Craft.StripPrefix = stripPrefix

-- exact recipe name (after the prefix) → id
local function byExactName(name)
    name = stripPrefix(name)
    local id = Crafts.ForRecipeName("x: " .. name)
    if id then return id end
    return Crafts.ByExactName(name)
end

-- recipe ids for a link in the query: crafted item, recipe item, or the
-- recipe itself (enchant, spell and profession links from the recipe window)
local function idsFromLink(raw)
    raw = tostring(raw or "")
    local recipes = Crafts.Index().recipes
    local itemID = tonumber(raw:match("|Hitem:(%d+)"))
    if itemID then
        local ids = Crafts.ForItem(itemID)
        if ids and #ids > 0 then return ids end
        local info = ns.Items.Info(itemID)
        local id = info and Crafts.ForRecipeName(info.name)
        if id then return { id } end
    end
    for kind, data in raw:gmatch("|H(%a+):([^|]+)|h") do
        if kind == "enchant" or kind == "spell" or kind == "trade" then
            for num in data:gmatch("%d+") do
                local id = tonumber(num)
                if id and recipes[id] then return { id } end
            end
        end
    end
    -- unknown id (other client, other rank): the link's text
    for text in raw:gmatch("|h%[(.-)%]|h") do
        local id = byExactName(text)
        if id then return { id } end
    end
    return nil
end

-- Answers stay short (one chat line, no walls of text): at most two crafters,
-- several matches become the best one plus "+N more".
local COMPACT = 180

-- One recipe: "[Arcanite Rod]: crafters" – the recipe as link: its tooltip
-- lists the materials (the crafted item only when the recipe has no link).
-- Links must never be cut, so the crafter list and extras shrink instead.
local function single(hit, suffix)
    suffix = suffix or ""
    local list = Crafts.Crafters(hit.id)
    local tries = {
        { Crafts.RecipeLink(hit.id) or Crafts.ItemLink(hit.id) or hit.name, "" },
        { hit.name, "" },
    }
    -- the material cost, short, at the very end (" · mats ~64g")
    local price = Craft.ShortPrice and Craft.ShortPrice(hit.id) or ""
    for _, limit in ipairs({ COMPACT, MAX_CHAT }) do
        for _, withPrice in ipairs({ true, false }) do
            for _, t in ipairs(tries) do
                for max = 2, 1, -1 do
                    local text = L.CRAFT_ANSWER_LIST:format(t[1], crafterText(list, max)) .. t[2] .. suffix .. (withPrice and price or "")
                    if #text <= limit then return text end
                end
            end
        end
    end
    return trim(L.CRAFT_ANSWER_LIST:format(hit.name, crafterText(list, 1)) .. suffix)
end

-- hits for a query: { { id, name, score } }, plus near misses
function Craft.Lookup(query, raw)
    local ids = raw and idsFromLink(raw)
    if ids then
        local hits = {}
        for _, id in ipairs(ids) do hits[#hits + 1] = { id = id, name = Crafts.Name(id), score = 99 } end
        return hits
    end
    local text = stripPrefix(query)
    local exact = byExactName(text)
    if exact then return { { id = exact, name = Crafts.Name(exact), score = 99 } } end
    local hits, near = Crafts.Search(text, true)
    -- an exact name wins over longer names
    if hits[1] and hits[1].score >= 10 then hits = { hits[1] } end
    return hits, near
end

local function sameCrafters(a, b)
    if #a ~= #b then return false end
    local set = {}
    for _, k in ipairs(a) do set[k] = true end
    for _, k in ipairs(b) do if not set[k] then return false end end
    return true
end

-- Builds the answer text for a query (raw text may contain an item link)
function Craft.Answer(query, raw)
    local hits, near = Craft.Lookup(query, raw)
    if #hits == 0 then
        if near and #near > 0 then
            local names = {}
            for i = 1, math.min(2, #near) do names[i] = near[i].name end
            return trim(L.CRAFT_DID_YOU_MEAN:format(query, table.concat(names, ", "))), nil, true
        end
        return L.CRAFT_NONE:format(query), nil, true
    end
    if #hits == 1 then return single(hits[1]), hits[1].id end
    if #hits > 8 then
        return trim(L.CRAFT_TOO_MANY:format(#hits, query, hits[1].name .. ", " .. hits[2].name))
    end
    -- all matches made by the same people: one short line for the family
    -- ("5 recipes – Brawler's Leather (Armor, Belt, …): Other Person")
    local crafters = Crafts.Crafters(hits[1].id)
    local same = true
    for i = 2, #hits do
        if not sameCrafters(crafters, Crafts.Crafters(hits[i].id)) then same = false; break end
    end
    if same then
        local names = {}
        for i, h in ipairs(hits) do names[i] = h.name end
        table.sort(names)
        local prefix = commonPrefix(names)
        if prefix then
            local tails = {}
            for i, n in ipairs(names) do
                local tail = n:sub(#prefix + 2)
                tails[i] = tail ~= "" and tail or n
            end
            local text = L.CRAFT_ANSWER_GROUP:format(#hits, prefix .. " (" .. table.concat(tails, ", ") .. ")",
                crafterText(crafters, 2))
            if #text <= COMPACT then return text end
        end
    end
    -- different crafters: the best match, the rest only counted
    return single(hits[1], " · " .. L.CRAFT_MORE_MATCHES:format(#hits - 1)), hits[1].id
end

-- old name kept for other modules
function Craft.Find(query)
    local hits = Crafts.Search(query)
    if not hits[1] then return nil end
    return { name = hits[1].name, crafters = Crafts.Crafters(hits[1].id), matches = #hits }
end

local function clean(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""):gsub("|H[^|]+|h", ""):gsub("|h", "")
    text = text:gsub("[%[%]]", "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

---------------------------------------------------------------------------
-- Price to craft: "!lg price <item>", "!lg cost <item>", "!lg mats <item>"
-- (or the word at the end). The election key stays the whole question, so
-- older versions compete for the same question and lose as always.
---------------------------------------------------------------------------
local PRICE_WORDS = { price = true, prices = true, cost = true, costs = true, mats = true, materials = true }
Craft.PRICE_WORDS = PRICE_WORDS

-- returns isPrice, query without the word, raw without the word
function Craft.ParsePrice(query, raw)
    query, raw = tostring(query or ""), tostring(raw or query or "")
    local first, rest = query:match("^(%S+)%s+(.+)$")
    if first and PRICE_WORDS[first:lower()] then
        local r = raw:match("^%s*%S+%s+(.+)$") or rest
        return true, rest, r
    end
    local head, last = query:match("^(.+)%s+(%S+)$")
    if last and PRICE_WORDS[last:lower()] then
        local r = raw:match("^(.-)%s+%S+%s*$") or head
        return true, head, r
    end
    return false, query, raw
end

local function plainMoney(copper) return ns.Shopping.PlainMoney(copper) end

-- the item's name, or nil while the game has not loaded it yet (asking for
-- it loads it – a chat line never shows "item 12804")
local function itemName(id)
    local info = ns.Items.Info(id)
    if info and info.name then return info.name end
    return (ns.Items.Name(id))
end

-- price facts for a recipe: cost, missing, value, mats { {name, qty, cost} } or nil
function Craft.PriceInfo(id)
    local reagents = ns.Shopping.Reagents(id)
    if not reagents then return nil end
    local P = ns.Professions
    local info = { cost = 0, missing = 0, mats = {}, unnamed = 0 }
    for item, qty in pairs(reagents) do
        local price = P.Price(item) or ns.Shopping.VendorCost(item)
        if price then info.cost = info.cost + price * qty
        elseif not ns.Shopping.IsVendor(item) then info.missing = info.missing + 1 end
        local name = itemName(item)
        if name then info.mats[#info.mats + 1] = { name = name, qty = qty, cost = price and price * qty or -1 }
        else info.unnamed = info.unnamed + 1 end
    end
    table.sort(info.mats, function(a, b) if a.cost ~= b.cost then return a.cost > b.cost end return a.name < b.name end)
    local meta = ns.Crafts.Meta(id) or {}
    local out = meta.o and P.Price(meta.o)
    if out then info.value = out * (meta.y or 1) end
    info.priced = info.cost > 0
    return info
end

-- " · mats ~64g" (or "" without prices) for normal answers
function Craft.ShortPrice(id)
    local ok, p = pcall(Craft.PriceInfo, id)
    if not ok or not p or not p.priced then return "" end
    return " · " .. L.CRAFT_PRICE_MATS:format(plainMoney(p.cost)) .. (p.missing > 0 and "+" or "")
end

-- "[Lionheart Helm]: mats ~120g 40s (2x Arcanite Bar, …) · AH ~300g · Ben Lienert (online)"
local function priceLine(hit, suffix)
    suffix = suffix or ""
    local item = Crafts.RecipeLink(hit.id) or Crafts.ItemLink(hit.id)
    local p = Craft.PriceInfo(hit.id)
    if not p then return trim(L.CRAFT_PRICE_NO_REAGENTS:format(item or hit.name)) end
    if not p.priced then return trim(L.CRAFT_PRICE_NONE:format(item or hit.name)) end
    local head = L.CRAFT_PRICE_MATS:format(plainMoney(p.cost)) .. (p.missing > 0 and L.CRAFT_PRICE_UNPRICED:format(p.missing) or "")
    local sells = p.value and (" · " .. L.CRAFT_PRICE_SELLS:format(plainMoney(p.value))) or ""
    local list = Crafts.Crafters(hit.id)
    -- shrink step by step: mats list, crafters, AH value, link → name
    for _, name in ipairs({ item or hit.name, hit.name }) do
        for _, withSells in ipairs({ true, false }) do
            -- the price matters most: crafters go before the materials do
            for maxMats = math.min(4, #p.mats), 0, -1 do
                for maxCrafters = 2, 0, -1 do
                    local mats = {}
                    for i = 1, maxMats do mats[i] = ("%dx %s"):format(p.mats[i].qty, p.mats[i].name) end
                    local more = #p.mats - maxMats + (p.unnamed or 0)
                    if maxMats > 0 and more > 0 then mats[#mats + 1] = L.CRAFT_MORE:format(more) end
                    local text = name .. ": " .. head .. (#mats > 0 and (" (" .. table.concat(mats, ", ") .. ")") or "")
                        .. (withSells and sells or "")
                        .. (maxCrafters > 0 and #list > 0 and (" · " .. crafterText(list, maxCrafters)) or "")
                        .. suffix
                    if #text <= COMPACT or (maxMats == 0 and maxCrafters == 0 and not withSells and #text <= MAX_CHAT) then return text end
                end
            end
        end
    end
    return trim(hit.name .. ": " .. head .. suffix)
end

-- answer to a price question (query already without the word)
function Craft.PriceAnswer(query, raw)
    local hits = Craft.Lookup(query, raw)
    if #hits == 0 then return Craft.Answer(query, raw) end
    if #hits > 1 then return priceLine(hits[1], " · " .. L.CRAFT_MORE_MATCHES:format(#hits - 1)), hits[1].id end
    return priceLine(hits[1]), hits[1].id
end

-- any question: price questions get the price line (second value: the recipe id, if one)
function Craft.Reply(query, raw)
    local isPrice, q, r = Craft.ParsePrice(query, raw)
    if isPrice and #q >= 3 then return Craft.PriceAnswer(q, r) end
    return Craft.Answer(query, raw)
end

-- /lg test price <item>: the answer only in your chat window
function Craft.TestPrice(text)
    text = tostring(text or "")
    if #text < 3 then ns.Print(L.CRAFT_TEST_PRICE_USAGE); return end
    ns.Print("[Test] [LG] %s", Craft.Reply("price " .. text))
end

-- the first link of an answer ("[Lionheart Helm]") for the quick actions line
local function firstLink(text)
    text = tostring(text or "")
    return text:match("|c%x+|H.-|h%[.-%]|h|r") or text:match("|cn[^:|]*:|H.-|h%[.-%]|h|r") or text:match("^(.-):%s") or text:match("^(.-):") or text
end
Craft.FirstLink = firstLink

-- the link a quick actions line shows for a recipe: the recipe (its tooltip
-- lists the materials), else the crafted item, else the coloured name
function Craft.DisplayLink(id)
    if type(id) ~= "number" then return nil end
    return Crafts.RecipeLink(id) or Crafts.ItemLink(id) or Crafts.ColoredName(id)
end

-- small second line: "Ben Lienert (online), Mar Cha · mats ~64g"
local function pickInfo(id)
    return crafterText(Crafts.Crafters(id), 2) .. Craft.ShortPrice(id)
end
Craft.PickInfo = pickInfo

local function say(text, channel, target, asked, asker, id, none)
    -- ask first: the line waits in the quick actions bar (guild/whisper questions can be switched off there), a click sends it
    -- (the quick actions module may be switched off: then like a switched-off bar)
    if ns.QuickBar and ns.QuickBar.AskFirst(channel) then
        -- no recipe found: no line in the bar
        if none then return end
        local who = asker and Names.Display(asker) or (target and Names.Display(target)) or "?"
        local whisper = channel == "WHISPER"
        local link = Craft.DisplayLink(id) or firstLink(text)
        ns.QuickBar.Add({ key = "craft-q-" .. (target or channel) .. "-" .. tostring(asked or GetTime()), group = "craft",
            kind = whisper and "whisper" or "guild",
            icon = id and Crafts.Icon(id) or "hammer", text = link, link = link,
            sub = (whisper and L.QB_CRAFT_WHISPERED or L.QB_CRAFT_ASKED):format(who),
            tip = { L.QB_CRAFT_NO_ADDON:format(who) },
            send = { "[LG] " .. text, channel, target }, answer = text,
            check = function()
                if channel == "GUILD" and asked and lastAnswer > asked then return false, L.QB_ALREADY_ANSWERED end
                return true
            end,
            onClick = function(_, done) if done and channel == "GUILD" then lastAnswer = GetTime() end end })
        return
    end
    text = "[LG] " .. text
    -- automatic answers never go out from combat or a chat lockdown: the game blocks them
    if channel ~= "GUILD" or not asked then
        ns.SendChatAuto("craft-answer-" .. (target or channel), text, channel, target)
        return
    end
    -- guild: a late answer only if nobody else answered meanwhile (and not older than a minute)
    ns.AutoChat("craft-answer-GUILD", function()
        if lastAnswer > asked or GetTime() - asked > 60 then return end
        if ns.SendChat(text, "GUILD") then lastAnswer = GetTime(); ns.MarkAutoSent() end
    end)
end

---------------------------------------------------------------------------
-- Answers as addon message: Forever lets an addon send only a few automatic
-- chat lines, so a question from an addon user (1.0.80+) is answered through
-- the addon channel – every addon user of the guild sees it in their chat
-- window, links stay clickable. Players without the addon still get guild chat.
--   QA  { t = answer text } – GUILD (or WHISPER for whispered questions)
---------------------------------------------------------------------------
Craft.ADDON_ANSWER = "1.0.80"   -- first version that shows answers sent as addon message

function Craft.HasAddonAnswers(key)
    if not key then return false end
    if Names.Same(key, Names.Me()) then return true end
    local h = ns.Versions and ns.Versions.heard[key]
    local v = (h and h.v) or (ns.Database.Member(key) or {}).v
    return type(v) == "string" and ns.CompareVersions(v, Craft.ADDON_ANSWER) >= 0
end

-- text of someone else: only item / spell / enchant links survive, every other escape goes
-- colour as hex (|cffRRGGBB) or by name (|cnIQ1: – the game's item quality colours)
local LINK = "|c%x%x%x%x%x%x%x%x|H[^|]+|h%[[^%]|]*%]|h|r"
local LINK_NAMED = "|cn[^:|]*:|H[^|]+|h%[[^%]|]*%]|h|r"
local function findLink(text, pos)
    local a, b = text:find(LINK, pos)
    local c, d = text:find(LINK_NAMED, pos)
    if c and (not a or c < a) then return c, d end
    return a, b
end
function Craft.SafeText(text)
    text = tostring(text or "")
    local out, pos = {}, 1
    while pos <= #text do
        local a, b = findLink(text, pos)
        local plain = text:sub(pos, (a or (#text + 1)) - 1):gsub("|", "")
        out[#out + 1] = plain
        if not a then break end
        local link = text:sub(a, b)
        if link:find("|Hitem:", 1, true) or link:find("|Hspell:", 1, true) or link:find("|Henchant:", 1, true) then
            out[#out + 1] = link
        else
            out[#out + 1] = (link:match("%[([^%]]*)%]") or "")
        end
        pos = b + 1
    end
    local t = table.concat(out)
    if #t > 500 then t = t:sub(1, 500) end
    return t
end

-- answers shown in the chat window can be posted to guild chat by hand: the
-- "[Post]" link in the line or /lg post (a click / typed command – the game allows that)
Craft.answers = {}      -- [id] = { text, posted }
local answerId = 0
local function remember(text)
    answerId = answerId + 1
    Craft.answers[answerId] = { text = text }
    Craft.answers[answerId - 20] = nil
    return answerId
end

function Craft.PostAnswer(id)
    if not id then
        for i = answerId, math.max(1, answerId - 19), -1 do
            local a = Craft.answers[i]
            if a and not a.posted then id = i; break end
        end
    end
    local a = id and Craft.answers[id]
    if not a then ns.Print(L.CRAFT_POST_NONE); return false end
    if a.posted then ns.Print(L.CRAFT_POST_DONE); return false end
    if not IsInGuild() then return false end
    if ns.SendChat("[LG] " .. a.text, "GUILD") then a.posted = true; lastAnswer = GetTime(); return true end
    return false
end

local POST_LINK = "addon:LiebeGruesse:post:"
local function onLink(link)
    if type(link) ~= "string" then return end
    local id = link:match("^" .. POST_LINK:gsub("%p", "%%%0") .. "(%d+)")
    if id then Craft.PostAnswer(tonumber(id)) end
end
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("SetItemRef", function(_, link) onLink(link) end, Craft)
elseif hooksecurefunc and SetItemRef then
    hooksecurefunc("SetItemRef", function(link) onLink(link) end)
end

-- An answer between addon users: a line in the quick actions bar (recipe link
-- on top, who asked below, a click posts it for players without the addon).
-- No chat line any more – only when the bar is off (or for whispers), so the
-- answer is not lost.
function Craft.ShowAnswer(text, whisper, asker, recipe, none)
    local id = remember(text)
    local q = ns.QuickBar and ns.QuickBar.Settings() or {}
    local toBar = q.enabled and q.craft and not whisper
    if toBar then
        -- no recipe found: no line in the bar
        if none then return end
        -- your own question: the suggestions are in the bar already
        if asker and Names.Same(asker, Names.Me()) and q.picks and Craft.picksShown then return end
        local who = asker and Names.Display(asker)
        local link = Craft.DisplayLink(recipe) or firstLink(text)
        ns.QuickBar.Add({ key = "craft-a-" .. id, group = "craft", kind = "answer", icon = recipe and Crafts.Icon(recipe) or "hammer",
            text = link, link = link, sub = who and L.QB_CRAFT_ASKED:format(who) or L.QB_CRAFT_ANSWER,
            tip = { L.QB_CRAFT_POST_TIP }, sends = "[LG] " .. text, answer = text,
            onClick = function() return Craft.PostAnswer(id) end })
        return
    end
    local info = ChatTypeInfo and ChatTypeInfo[whisper and "WHISPER" or "GUILD"]
    local r, g, b = (info and info.r) or 0.25, (info and info.g) or 1, (info and info.b) or 0.25
    local line = "[LG] " .. text .. "  |cffe8c27a|H" .. POST_LINK .. id .. "|h[" .. L.CRAFT_POST .. "]|h|r"
    local contains = (ChatFrameUtil and ChatFrameUtil.ContainsMessageGroup) or ChatFrame_ContainsMessageGroup
    local shown = false
    if contains then
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            local f = _G["ChatFrame" .. i]
            if f and f.AddMessage then
                local ok, has = pcall(contains, f, whisper and "WHISPER" or "GUILD")
                if ok and has then f:AddMessage(line, r, g, b); shown = true end
            end
        end
    end
    if not shown and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line, r, g, b) end
end

Comm.Register("QA", function(data, sender, channel)
    if channel ~= "GUILD" and channel ~= "WHISPER" then return end
    if next(ns.Guild.members) and not ns.Guild.IsMember(sender) then return end
    if type(data.t) ~= "string" or data.t == "" then return end
    lastAnswer = GetTime()
    -- who asked (only shown, a guild member's key)
    local asker = type(data.a) == "string" and Names.Key(data.a:gsub("|", ""):sub(1, 60)) or nil
    if asker and next(ns.Guild.members) and not ns.Guild.IsMember(asker) then asker = nil end
    local recipe = type(data.i) == "number" and Crafts.Index().recipes[data.i] and data.i or nil
    Craft.ShowAnswer(Craft.SafeText(data.t), channel == "WHISPER", asker, recipe, data.n == true)
end)

-- the winner answers: addon users through the addon channel, others in guild chat
local function deliver(text, asked, asker, id, none)
    if Craft.HasAddonAnswers(asker) and IsInGuild() then
        Comm.Send("QA", { t = text, a = asker, i = id, n = none or nil }, "GUILD", { priority = "alert" })
        lastAnswer = GetTime()
        Craft.ShowAnswer(text, nil, asker, id, none)
        return
    end
    say(text, "GUILD", nil, asked, asker, id, none)
end
Craft.Deliver = deliver

-- election token: lower wins. Out of combat and with recipe data first.
-- Returns the claim (always below older versions' claims) and the delay.
local function drawToken(query, raw)
    local token = math.random(1, 100000)
    if ns.ChatBlocked() then token = token + 2000000 end
    -- sent automatic lines lately: the game may block the next one – another client first
    local recent = ns.AutoSentSince(60)
    if recent > 0 then token = token + math.min(recent, 3) * 300000 end
    -- the client that knows the recipe answers (others may miss a profile)
    local isPrice, q, r = Craft.ParsePrice(query, raw)
    local ok, hits = pcall(Craft.Lookup, q, r)
    if not ok or not hits or #hits == 0 then token = token + 1000000
    elseif not isPrice then
        -- normal questions end with the price: a client with prices first
        local okP, p = pcall(Craft.PriceInfo, hits[1].id)
        if not okP or not p or not p.priced then token = token + 500000 end
    elseif isPrice then
        -- price questions: a client with prices for every material first
        local okP, p = pcall(Craft.PriceInfo, hits[1].id)
        if not okP or not p or not p.priced then token = token + 1000000
        elseif p.missing > 0 then token = token + 500000 end
    end
    -- every claim goes out within 1 s – older versions answer 1.4 s at the earliest,
    -- so this version always wins; better tokens claim sooner
    local delay = 0.05 + (token % 100000) / 100000 * 0.5 + math.floor(token / 1000000) * 0.15
    return CLAIM_BASE + token, delay
end

local function parseQuery(text)
    local prefix = ns.Admin and ns.Admin.CraftPrefix() or "!lg"
    local raw = text:match("^%s*" .. prefix:gsub("%p", "%%%0") .. "%s+(.+)$")
    if not raw then return nil end
    return clean(raw), raw
end

---------------------------------------------------------------------------
-- Price check: "!pc <item>", "!ah <item>" or "!lg pc <item>" in guild chat –
-- every addon with an auction price for the item (the price source of
-- Professions: TSM, Auctionator, the price graph or own searches) shows a
-- quick actions line; one click posts the price with the age of the scan.
-- A posted price takes the line away for everyone else. No automatic answer.
---------------------------------------------------------------------------
local PC_WORDS = { pc = true, ah = true }
Craft.PC_WORDS = PC_WORDS

-- "scanned 3 h ago" (TSM gives no scan time: nothing)
local function scanAge(t, src)
    if src == "tsm" or not t then return nil end
    local s = math.max(0, ns.Now() - t)
    if src == "auctionator" and s < 86400 then return L.PC_AGE_TODAY end
    if s < 3600 then return L.PC_AGE_MIN:format(math.max(1, math.floor(s / 60))) end
    if s < 2 * 86400 then return L.PC_AGE_H:format(math.floor(s / 3600)) end
    return L.PC_AGE_D:format(math.floor(s / 86400))
end
Craft.ScanAge = scanAge

-- item names the addon already knows (seen this session or remembered across
-- sessions – recipe materials, prices and links end up there once seen).
-- Every guild member's client runs this on each "!pc": it must never ask the
-- game for items it has not loaded (that loaded thousands from the server at
-- once and made everybody lag). New names go straight in; what the game has
-- loaded since is read again after 10 minutes – in small steps in the
-- background, so a question in the chat never waits for it.
local nameIndex, nameIndexAt = nil, -999
local indexing = false
-- pause: called now and then, may yield (nil: everything at once)
local function buildIndex(pause)
    local idx, n = {}, 0
    local function tick()
        n = n + 1
        if pause and n % 25 == 0 then pause() end
    end
    local function add(id, entry)
        local name = type(entry) == "table" and entry[1]
        if type(id) == "number" and type(name) == "string" and name ~= "" then idx[name:lower()] = id end
    end
    -- the ids first: the tables may grow between two steps
    local ids = {}
    local remembered = type(ns.db and ns.db.itemNames) == "table" and ns.db.itemNames or {}
    for id in pairs(remembered) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do add(id, remembered[id]); tick() end
    for id, e in pairs(ns.Items.names) do add(id, e) end
    -- recipe materials, results and priced items: only those the game has loaded
    -- already (asking for the others would load them from the server)
    local cached = C_Item and C_Item.IsItemDataCachedByID
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if cached and getInfo then
        local seen, items = {}, {}
        local function want(id)
            if type(id) == "number" and not seen[id] then seen[id] = true; items[#items + 1] = id end
        end
        for _, e in pairs(ns.db and ns.db.catalog or {}) do
            if type(e) == "table" then
                want(e.o)
                for item in pairs(e.r or {}) do want(item) end
            end
        end
        for id in pairs(ns.db and ns.db.prices or {}) do want(id) end
        for _, id in ipairs(items) do
            if ns.Call(cached, id) == true then
                local name = ns.Call(getInfo, id)
                if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then idx[name:lower()] = id end
            end
            tick()
        end
    end
    return idx
end
local function indexSoon()
    if indexing then return end
    indexing = true
    local clock = debugprofilestop or function() return 0 end
    local t0
    local co = coroutine.create(function()
        return buildIndex(function() if clock() - t0 > 2 or not debugprofilestop then coroutine.yield() end end)
    end)
    local function step()
        if ns.InCombat() then ns.After(5, step); return end
        t0 = clock()
        local ok, idx = coroutine.resume(co)
        if not ok then indexing = false; nameIndexAt = GetTime(); return end
        if coroutine.status(co) ~= "dead" then ns.After(0.05, step); return end
        -- names learned while it was built
        for id, e in pairs(ns.Items.names) do if type(e[1]) == "string" then idx[e[1]:lower()] = id end end
        nameIndex, nameIndexAt, indexing = idx, GetTime(), false
    end
    ns.After(0.05, step)
end
function ns.Items.OnNewName(id, name)
    if nameIndex and type(id) == "number" and type(name) == "string" and name ~= "" then nameIndex[name:lower()] = id end
end
local function itemIndex()
    if not nameIndex then nameIndex, nameIndexAt = buildIndex(), GetTime()
    elseif GetTime() - nameIndexAt >= 600 then indexSoon() end
    return nameIndex
end
-- ready before the first question of a session
ns.On("PLAYER_LOGIN", function() ns.After(35, function() if not nameIndex then indexSoon() end end) end)
Craft.ItemIndex = itemIndex

-- the item a price check means: a link, a name the game knows, or a known name
function Craft.FindItem(raw)
    raw = tostring(raw or "")
    local id = ns.Items.ID(ns.Items.String(raw))
    if id then return id end
    local text = clean(raw):lower()
    if #text < 3 then return nil end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, link = ns.Call(getInfo, text)
    id = link and ns.Items.ID(ns.Items.String(link))
    if id then return id end
    local idx = itemIndex()
    if idx[text] then return idx[text] end
    -- one name that starts with the text (or contains it)
    local found, n = nil, 0
    for name, iid in pairs(idx) do
        if name:sub(1, #text) == text then found, n = iid, n + 1 end
    end
    if n == 1 then return found end
    if n == 0 then
        for name, iid in pairs(idx) do if name:find(text, 1, true) then found, n = iid, n + 1 end end
        if n == 1 then return found end
    end
    return nil
end

-- "[Arcane Crystal]: AH ~12g 50s · scanned 3 h ago" (nil without a price), the item id
function Craft.PriceCheckLine(raw)
    local id = Craft.FindItem(raw)
    if not id then return nil end
    local p, t, src = ns.Professions.Price(id)
    if not p then return nil, id end
    local age = scanAge(t, src)
    local line = L.PC_LINE:format(ns.Items.Link(id), plainMoney(p)) .. (age and (" · " .. age) or "")
    return line, id, p, age
end

function Craft.ShowPriceCheck(raw)
    local QB = ns.QuickBar
    if not (QB and QB.Settings().enabled) then return end
    local function try(n)
        local line, id, p, age = Craft.PriceCheckLine(raw)
        -- names load a moment after they were first asked for: once more
        if not line then
            if n < 3 then ns.After(1.5, function() try(n + 1) end) end
            return
        end
        local name = itemName(id) or ""
        QB.RemoveGroup("pc")
        QB.Add({ key = "pc-" .. id, group = "pc", kind = "answer", icon = ns.Items.Icon(id), pcName = name,
            text = ns.Items.Link(id), link = ns.Items.Link(id),
            sub = L.PC_SUB:format(plainMoney(p)) .. (age and (" · " .. age) or ""),
            sends = "[LG] " .. line, answer = line,
            onClick = function()
                if not IsInGuild() then return false end
                local now = Craft.PriceCheckLine(raw) or line
                if not ns.SendChat("[LG] " .. now, "GUILD") then return false end
                QB.RemoveGroup("pc")
                return true
            end })
    end
    try(1)
end

-- "!pc …" / "!ah …" / "!lg pc …": the item text, else nil
function Craft.ParsePriceCheck(text)
    text = tostring(text or "")
    local rest = text:match("^%s*![Pp][Cc]%s+(.+)$") or text:match("^%s*![Aa][Hh]%s+(.+)$")
    if rest then return rest end
    local prefix = ns.Admin and ns.Admin.CraftPrefix() or "!lg"
    local raw = text:match("^%s*" .. prefix:gsub("%p", "%%%0") .. "%s+(.+)$")
    if not raw then return nil end
    local word, item = raw:match("^(%S+)%s+(.+)$")
    if word and PC_WORDS[word:lower()] then return item end
    return nil
end

-- asks the game for the materials of the recipes a question finds, so their
-- names are loaded by the time the answer is written
function Craft.Prefetch(query, raw)
    local _, q, r = Craft.ParsePrice(query, raw)
    local hits = Craft.Lookup(q, r)
    for i = 1, math.min(#hits, 4) do
        local reagents = ns.Shopping.Reagents(hits[i].id)
        for item in pairs(reagents or {}) do itemName(item) end
    end
end

-- one election: the lowest claim answers (CQ), the others stay quiet
local function elect(key, query, raw, asked, asker)
    if pending[key] then return end
    ns.Try(Craft.Prefetch, query, raw)
    -- the game blocked a chat line of this client (this session, 30 min): the others answer
    if ns.blockedAt and GetTime() - ns.blockedAt < 120 then return end
    local token, delay = drawToken(query, raw)
    pending[key] = { token = token }
    pending[key].timer = C_Timer.NewTimer(delay, function()
        local p = pending[key]
        if not p then return end
        if claims[key] and claims[key] < p.token then pending[key] = nil; return end
        Comm.Send("CQ", { q = key, n = p.token }, "GUILD", { priority = "alert" })
        C_Timer.After(1.2, function()
            local still = pending[key]
            pending[key] = nil
            if not still or (claims[key] and claims[key] < still.token) then return end
            recent[key] = GetTime()
            local text, id, none = Craft.Reply(query, raw)
            deliver(text, asked, asker, id, none)
        end)
    end)
end
Craft.Elect = elect

---------------------------------------------------------------------------
-- Suggestions for your own "!lg" question: every matching recipe as its own
-- line in the quick actions bar – the link on top (the enchant / item you
-- mean, its tooltip on hover), crafters and price below. One click posts that
-- recipe's answer in guild chat; the other suggestions go away.
---------------------------------------------------------------------------
Craft.picksShown = false

function Craft.ShowPicks(query, raw)
    local QB = ns.QuickBar
    if not QB then return end
    local qs = QB.Settings()
    QB.RemoveGroup("craft-pick")
    Craft.picksShown = false
    if not (qs.enabled and qs.picks) then return end
    local isPrice, q, r = Craft.ParsePrice(query, raw)
    local hits, near = Craft.Lookup(q, r)
    local guess = false
    if #hits == 0 and near and #near > 0 then hits, guess = near, true end
    local ttl = QB.KindTTL("picks")
    -- nothing found: no line in the bar
    if #hits == 0 then return end
    local list = {}
    for i = 1, math.min(#hits, QB.MaxPicks()) do list[i] = hits[i] end
    -- the best match next to the bar's spot (Add puts the newest first)
    local first, last, step = #list, 1, -1
    if qs.order == "oldest" then first, last, step = 1, #list, 1 end
    for i = first, last, step do
        local hit = list[i]
        local id = hit.id
        local link = Craft.DisplayLink(id) or hit.name
        ns.Try(Craft.Prefetch, q, r)
        local answer = isPrice and priceLine(hit) or single(hit)
        local sub = pickInfo(id)
        if guess then sub = L.QB_PICK_GUESS .. " · " .. sub end
        if i == #list and #hits > #list then sub = L.QB_PICK_MORE:format(#hits - #list) .. " · " .. sub end
        QB.Add({ key = "craft-pick-" .. id, group = "craft-pick", kind = "picks", pick = true, icon = Crafts.Icon(id), ttl = ttl,
            text = link, link = link, sub = sub, sends = "[LG] " .. answer, answer = answer,
            onClick = function()
                if not IsInGuild() then return false end
                -- written again now: materials loaded since the line came up get their names
                local ok, now = pcall(function() return isPrice and priceLine(hit) or single(hit) end)
                if ok and now then answer = now end
                if not ns.SendChat("[LG] " .. answer, "GUILD") then return false end
                lastAnswer = GetTime()
                QB.RemoveGroup("craft-pick")
                return true
            end })
    end
    Craft.picksShown = true
end

ns.On("CHAT_MSG_GUILD", function(_, text, sender)
    if ns.IsSecret(text) or type(text) ~= "string" then return end
    -- someone posted an answer: the post prompts are done
    if text:find("^%[LG%] ") then
        lastAnswer = GetTime()
        -- that answer is in guild chat now: its post prompt is done
        local posted = text:sub(6)
        for i = #(ns.QuickBar and ns.QuickBar.entries or {}), 1, -1 do
            local e = ns.QuickBar.entries[i]
            if e.group == "craft" and e.answer == posted then ns.QuickBar.Remove(e.key) end
            -- someone posted a price for the item: the price check is answered
            if e.group == "pc" and e.pcName and e.pcName ~= "" and posted:find(e.pcName, 1, true) then ns.QuickBar.Remove(e.key) end
        end
        return
    end
    -- a price check: a line in the bar of everyone with a price, no automatic answer
    local pcItem = Craft.ParsePriceCheck(text)
    if pcItem then ns.Try(Craft.ShowPriceCheck, pcItem); return end
    local query, raw = parseQuery(text)
    if not query or #query < 3 then return end
    -- your own question: the matching recipes wait in the bar, one click posts the one you mean
    if Names.Same(Names.Key(sender), Names.Me()) then ns.Try(Craft.ShowPicks, query, raw) end
    if not settings().answer or not englishClient() or not ns.Database.ModuleOn("professions") then return end
    local key = Crafts.Normalize(query)
    if recent[key] and GetTime() - recent[key] < REPEAT then return end
    if pending[key] then return end
    local asked = GetTime()
    local asker = Names.Key(sender)
    elect(key, query, raw, asked, asker)
    -- the winner did not answer (the game blocked it, combat, offline): one more round without it
    C_Timer.After(BACKUP_WAIT, function()
        if lastAnswer >= asked then return end
        elect(key .. "#2", query, raw, asked, asker)
    end)
end)

Comm.Register("CQ", function(data)
    if type(data.q) ~= "string" or type(data.n) ~= "number" then return end
    if not claims[data.q] or data.n < claims[data.q] then claims[data.q] = data.n end
    recent[data.q] = GetTime()
    local p = pending[data.q]
    if p and data.n < p.token then
        if p.timer then p.timer:Cancel() end
        pending[data.q] = nil
    end
    C_Timer.After(REPEAT, function() claims[data.q] = nil end)
end)

-- Whispered queries are answered directly
ns.On("CHAT_MSG_WHISPER", function(_, text, sender)
    if ns.IsSecret(text) or type(text) ~= "string" or not settings().answer or not englishClient() then return end
    if not ns.Database.ModuleOn("professions") then return end
    local query, raw = parseQuery(text)
    if not query or #query < 3 then return end
    local key = Names.Key(sender)
    -- an addon user gets the answer as addon message (no chat line, no limit)
    local text, id, none = Craft.Reply(query, raw)
    if key and Craft.HasAddonAnswers(key) and not Names.Same(key, Names.Me()) then
        Comm.Send("QA", { t = text, i = id, n = none or nil }, "WHISPER", { target = sender, priority = "alert" })
        return
    end
    say(text, "WHISPER", sender, nil, key, id, none)
end)
