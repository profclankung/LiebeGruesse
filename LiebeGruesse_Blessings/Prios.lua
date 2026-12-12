-- Blessing priorities for smart assign: which blessings each kind of player
-- wants, best first (tank, melee, survival hunter, ranged hunter, caster, …).
-- Own orders live in blessings.prios; nothing set = the defaults of
-- Blessings.lua. They can be shared with the guild, the group or one player –
-- the receiver sees both orders side by side and accepts or declines.
--   BPR  priorities offered: GUILD, PARTY/RAID or WHISPER
local _, ns = ...
local UI, Theme, L, Names, Comm = ns.UI, ns.Theme, ns.L, ns.Names, ns.Comm
local B = ns.Blessings
local P = {}
ns.BlessPrios = P

-- one row per kind of player; class = a class of that kind (for the defaults)
P.ROWS = {
    { key = "tank", kind = "tank", class = "WARRIOR" },
    { key = "tankMana", kind = "tank", class = "PALADIN" },
    { key = "melee", kind = "melee", class = "ROGUE" },
    { key = "meleeMana", kind = "melee", class = "PALADIN" },
    { key = "hunterMelee", kind = "melee", class = "HUNTER" },
    { key = "hunter", kind = "ranged", class = "HUNTER" },
    { key = "caster", kind = "caster", class = "MAGE" },
    { key = "healer", kind = "healer", class = "PRIEST" },
}
P.BY_KEY = {}
for _, r in ipairs(P.ROWS) do P.BY_KEY[r.key] = r end

local MANA_MELEE = { PALADIN = true, SHAMAN = true }
-- the row of a kind of player
function P.Row(kind, class)
    if kind == "tank" then return MANA_MELEE[class] and "tankMana" or "tank" end
    if kind == "melee" then
        if class == "HUNTER" then return "hunterMelee" end
        return MANA_MELEE[class] and "meleeMana" or "melee"
    end
    if kind == "ranged" then return "hunter" end
    if kind == "caster" or kind == "healer" then return kind end
    return "melee"
end

function P.Label(key) return L["BLESS_PRIO_" .. key:upper()] end

-- "might,kings" <-> { "might", "kings" }: known blessings only, each once
function P.Parse(text)
    if type(text) ~= "string" or #text > 40 then return nil end
    local out, seen = {}, {}
    for k in text:gmatch("[^,]+") do
        if B.BY_KEY[k] and not seen[k] then seen[k] = true; out[#out + 1] = k end
    end
    return #out > 0 and out or nil
end
local function encode(list) return table.concat(list, ",") end

function P.Default(key)
    local r = P.BY_KEY[key]
    return r and B.DefaultWishes(r.kind, r.class) or {}
end

local function store()
    local o = B.Settings()
    if type(o.prios) ~= "table" then o.prios = {} end
    return o.prios
end

-- the order used for a row (own or default)
function P.Get(key) return P.Parse(store()[key]) or P.Default(key) end
function P.IsDefault(key) return encode(P.Get(key)) == encode(P.Default(key)) end

function P.Set(key, text)
    if not P.BY_KEY[key] then return end
    local list = P.Parse(text)
    store()[key] = (list and encode(list) ~= encode(P.Default(key))) and encode(list) or nil
    ns.Fire("LG_BLESSINGS")
end

function P.Reset()
    wipe(store())
    ns.Fire("LG_BLESSINGS")
end

-- smart assign: own order of the row, nil = defaults
function P.Wishes(kind, class)
    local list = P.Parse(store()[P.Row(kind, class)])
    if not list then return nil end
    local out = {}
    for i, b in ipairs(list) do out[i] = b end
    return out
end

-- big "›" between blessings: the chevron icon, tinted muted
local function arrow()
    local path, dim = Theme.IconFile("chevron-right", 16)
    local r, g, b = Theme.Color("muted")
    return ("|T%s:16:16:0:0:%d:%d:0:%d:0:%d:%d:%d:%d|t"):format(path, dim, dim, dim, dim, r * 255, g * 255, b * 255)
end

-- "[icon] Might › [icon] Kings"
function P.Text(list, short)
    local parts = {}
    for _, b in ipairs(list or {}) do
        parts[#parts + 1] = ("|T%s:14:14:0:0:64:64:5:59:5:59|t"):format(B.Icon(b)) .. (short and "" or (" " .. B.Name(b)))
    end
    return table.concat(parts, short and " " or (" " .. arrow() .. " "))
end

-- one place of a row (1st, 2nd, 3rd …): each blessing; "–" from the 2nd on
-- (removes that place)
P.SLOTS = 3
function P.SlotItems(key, i)
    local def = P.Default(key)[i]
    local items = {}
    for _, b in ipairs(B.LIST) do
        items[#items + 1] = { value = b.key, text = P.Text({ b.key }) .. (b.key == def and Theme.HexColor("muted", "  " .. L.BLESS_PRIO_DEFAULT) or "") }
    end
    if i > 1 then items[#items + 1] = { value = "", text = Theme.HexColor("muted", "–  " .. L.BLESS_PRIO_NONE) } end
    return items
end

-- sets place i of a row; a blessing already at another place swaps with it
function P.SetSlot(key, i, b)
    local cur = {}
    for n, k in ipairs(P.Get(key)) do cur[n] = k end
    if b == "" or not b then
        if i <= #cur then table.remove(cur, i) end
    else
        local j
        for n, k in ipairs(cur) do if k == b then j = n end end
        if j ~= i then
            if i > #cur then
                if j then table.remove(cur, j) end
                cur[#cur + 1] = b
            elseif j then
                cur[i], cur[j] = cur[j], cur[i]
            else
                cur[i] = b
            end
        end
    end
    P.Set(key, encode(cur))
end

-- label of a place dropdown: the blessing icon only (the menu shows names)
function P.SlotLabel(key, i)
    local b = P.Get(key)[i]
    return b and ("|T%s:16:16:0:0:64:64:5:59:5:59|t"):format(B.Icon(b)) or Theme.HexColor("muted", "–")
end

---------------------------------------------------------------------------
-- Sharing
---------------------------------------------------------------------------
local function payload()
    local p = {}
    for _, r in ipairs(P.ROWS) do p[r.key] = encode(P.Get(r.key)) end
    return { p = p }
end

-- channel: "GUILD", "GROUP" or "WHISPER" (target = player name); returns true when sent
function P.Share(channel, target)
    local ok
    if channel == "WHISPER" then
        ok = target and Comm.Send("BPR", payload(), "WHISPER", { target = target })
    else
        ok = Comm.Send("BPR", payload(), channel)
    end
    if ok then
        local where = channel == "GUILD" and L.BLESS_PRIO_TO_GUILD or (channel == "GROUP" and L.BLESS_PRIO_TO_GROUP or Names.Display(target))
        ns.Print(L.BLESS_PRIO_SENT:format(where))
    else
        ns.Print(L.BLESS_PRIO_NOT_SENT)
    end
    return ok
end

-- online guild members (without you) for "Player…"
function P.Players()
    local items = {}
    for _, key in ipairs(ns.Guild.order) do
        local m = ns.Guild.members[key]
        if m and m.online and not Names.Same(key, Names.Me()) then
            items[#items + 1] = { value = m.name, text = ns.ColorName(m.name, m.class), sort = key }
        end
    end
    table.sort(items, function(a, b) return a.sort < b.sort end)
    return items
end

local function targetName()
    if not ns.Call(UnitIsPlayer, "target") or ns.Call(UnitIsUnit, "target", "player") then return nil end
    if not ns.Call(UnitIsFriend, "player", "target") then return nil end
    return Names.Unit("target")
end

-- the share menu: guild, group, target, a player from the guild list
function P.ShareMenu(anchor)
    local items = {}
    if IsInGuild() then items[#items + 1] = { value = "guild", text = L.BLESS_PRIO_SHARE_GUILD } end
    if ns.InGroup() then items[#items + 1] = { value = "group", text = L.BLESS_PRIO_SHARE_GROUP } end
    local t = targetName()
    if t then items[#items + 1] = { value = "target", text = L.BLESS_PRIO_SHARE_TARGET:format(Names.Display(t)) } end
    if IsInGuild() then items[#items + 1] = { value = "player", text = L.BLESS_PRIO_SHARE_PLAYER } end
    if #items == 0 then ns.Print(L.BLESS_PRIO_NOBODY); return end
    UI.OpenMenu(anchor, items, function(v)
        if v == "guild" then P.Share("GUILD")
        elseif v == "group" then P.Share("GROUP")
        elseif v == "target" then P.Share("WHISPER", t)
        elseif v == "player" then
            local list = P.Players()
            if #list == 0 then ns.Print(L.BLESS_PRIO_NOBODY_ONLINE); return end
            ns.After(0.05, function() UI.OpenMenu(anchor, list, function(name) P.Share("WHISPER", name) end, 220) end)
        end
    end, 220)
end

---------------------------------------------------------------------------
-- Receiving: guild members and group members; one offer at a time (the
-- newest wins), shown after combat
---------------------------------------------------------------------------
local lastFrom = {}
Comm.Register("BPR", function(data, sender, channel)
    if Names.Same(sender, Names.Me()) or B.Settings().acceptPrios == false then return end
    if not ns.Guild.IsMember(sender) and not B.members[sender] then return end
    if type(data.p) ~= "table" then return end
    local prios, any = {}, false
    for _, r in ipairs(P.ROWS) do
        local list = P.Parse(data.p[r.key])
        if list then prios[r.key] = list; any = true end
    end
    if not any then return end
    -- the same player more than once a minute: only the newest
    if lastFrom[sender] and ns.Now() - lastFrom[sender] < 60 and P.offer and P.offer.from ~= sender then return end
    lastFrom[sender] = ns.Now()
    P.offer = { from = sender, prios = prios }
    ns.AfterCombat("bless-prio-offer", function() if P.offer then P.ShowOffer(P.offer.from, P.offer.prios) end end)
end)

function P.Accept(prios)
    for _, r in ipairs(P.ROWS) do
        if prios[r.key] then P.Set(r.key, encode(prios[r.key])) end
    end
    ns.Window.Refresh("blessings")
end

local dialog
local ROW_H = 22
local function createDialog()
    dialog = UI.Panel(UIParent, "bg", "border")
    dialog.lgTitleH = 58   -- below the kicker and title
    UI.Float(dialog, "DIALOG")
    dialog:SetSize(560, 128 + #P.ROWS * ROW_H + 52)
    dialog:SetPoint("CENTER", 0, 80)
    dialog:EnableMouse(true)
    dialog:SetMovable(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetScript("OnDragStart", dialog.StartMoving)
    dialog:SetScript("OnDragStop", dialog.StopMovingOrSizing)
    dialog.tile = UI.Panel(dialog, "input", "accent"); dialog.tile:SetSize(34, 34); dialog.tile:SetPoint("TOPLEFT", 16, -16)
    dialog.icon = UI.Icon(dialog.tile, "sparkles", 18, "accent"); dialog.icon:SetPoint("CENTER")
    dialog.kicker = UI.Text(dialog, 11, "accent", nil, nil, true); dialog.kicker:SetPoint("TOPLEFT", 60, -16)
    dialog.kicker:SetText(ns.Upper(L.BLESS_PRIO_KICKER))
    dialog.title = UI.Text(dialog, 18, "text", nil, nil, true); dialog.title:SetPoint("TOPLEFT", 60, -30)
    dialog.title:SetPoint("RIGHT", -40, 0); dialog.title:SetWordWrap(false)
    UI.CloseX(dialog, function() P.offer = nil; dialog:Hide() end)
    dialog.hint = UI.Text(dialog, 12, "textDim"); dialog.hint:SetPoint("TOPLEFT", 16, -64); dialog.hint:SetWidth(528)
    dialog.hint:SetWordWrap(true)
    dialog.hint:SetText(L.BLESS_PRIO_OFFER_HINT)
    local x1, x2, x3 = 16, 200, 380
    local y = -100
    local function head(x, text)
        local h = UI.Text(dialog, 10, "bronze", nil, nil, true); h:SetPoint("TOPLEFT", x, y); h:SetText(ns.Upper(text))
    end
    head(x1, L.BLESS_PRIO_COL_KIND); head(x2, L.BLESS_PRIO_COL_THEIRS); head(x3, L.BLESS_PRIO_COL_YOURS)
    dialog.rows = {}
    for i, r in ipairs(P.ROWS) do
        local ry = y - 18 - (i - 1) * ROW_H
        local row = {}
        row.label = UI.Text(dialog, 12, "textDim"); row.label:SetPoint("TOPLEFT", x1, ry); row.label:SetWidth(x2 - x1 - 8)
        row.label:SetWordWrap(false); row.label:SetText(P.Label(r.key))
        row.theirs = UI.Text(dialog, 12, "text"); row.theirs:SetPoint("TOPLEFT", x2, ry); row.theirs:SetWidth(x3 - x2 - 8)
        row.theirs:SetWordWrap(false)
        row.yours = UI.Text(dialog, 12, "muted"); row.yours:SetPoint("TOPLEFT", x3, ry); row.yours:SetWidth(560 - x3 - 16)
        row.yours:SetWordWrap(false)
        dialog.rows[r.key] = row
    end
    dialog.accept = UI.Button(dialog, L.BLESS_PRIO_ACCEPT, 120, 26, function()
        if dialog.prios then P.Accept(dialog.prios); ns.Print(L.BLESS_PRIO_ACCEPTED:format(Names.Display(dialog.from))) end
        P.offer = nil
        dialog:Hide()
    end, "check")
    dialog.accept:SetPoint("BOTTOMRIGHT", -16, 16)
    dialog.decline = UI.Button(dialog, L.BLESS_PRIO_DECLINE, 110, 26, function() P.offer = nil; dialog:Hide() end, "x")
    dialog.decline:SetPoint("RIGHT", dialog.accept, "LEFT", -8, 0)
    dialog.changes = UI.Text(dialog, 11, "muted"); dialog.changes:SetPoint("BOTTOMLEFT", 16, 22)
    dialog:Hide()
end

function P.ShowOffer(from, prios)
    if not dialog then createDialog() end
    dialog.from, dialog.prios = from, prios
    local g = ns.Guild.Find(from)
    dialog.title:SetText(L.BLESS_PRIO_OFFER_TITLE:format(ns.ColorName(g and g.name or Names.Display(from), g and g.class)))
    local changes = 0
    for _, r in ipairs(P.ROWS) do
        local row = dialog.rows[r.key]
        local theirs, mine = prios[r.key], P.Get(r.key)
        local same = not theirs or encode(theirs) == encode(mine)
        if not same then changes = changes + 1 end
        row.theirs:SetText(theirs and P.Text(theirs, true) or Theme.HexColor("muted", "–"))
        row.yours:SetText(same and Theme.HexColor("muted", L.BLESS_PRIO_SAME) or P.Text(mine, true))
        row.label:SetTextColor(Theme.Color(same and "muted" or "text"))
    end
    dialog.changes:SetText(changes == 0 and L.BLESS_PRIO_NO_CHANGES or L.BLESS_PRIO_CHANGES:format(changes))
    dialog:Show()
    ns.Sound("ping")
end

-- test: an offer from a made-up paladin (hunters Might first, casters Kings first)
function P.Test()
    local prios = {}
    for _, r in ipairs(P.ROWS) do prios[r.key] = P.Get(r.key) end
    prios.hunter = { "might", "wisdom", "kings" }
    prios.caster = { "kings", "wisdom" }
    P.ShowOffer("Test Paladin", prios)
end
