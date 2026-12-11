-- Profiles: several looks of the addon – window and colours, where elements
-- sit, cooldown displays, blessing bar, quality of life, notifications, raid
-- menu and keys – kept side by side; each character uses one, a click
-- switches (no reload), and they can switch by themselves by group and role.
-- Profiles are your own: nobody sees them unless you share one, as a text to
-- copy or sent to a guild mate (who gets it as a new profile of their own).
-- What is not part of a profile (twinks, guild data, modules on/off, ...)
-- stays the same for every profile.
--
-- How: ns.db.settings holds the values of one profile (layouts.loaded); the
-- others are copies in ns.db.layouts.list. A switch saves the current values
-- into their copy and writes the new ones into the same tables (in place: the
-- modules keep their tables), then everything lays itself out again.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local P = {}
ns.Profiles = P

-- the parts of a profile (top-level keys of the settings); "keys" are the game's key bindings
P.PARTS = {
    { key = "look", keys = { "theme", "window", "windowPos", "sizes", "minimap" } },
    { key = "pos", keys = { "movers" } },
    { key = "cd", keys = { "cd" } },
    { key = "bless", keys = { "blessings" } },
    { key = "qol", keys = { "qol", "readycheck", "quick", "tooltips", "lcBar" } },
    { key = "notify", keys = { "notify", "toasts" } },
    { key = "raidmenu", keys = { "raidmenu" } },
    { key = "keys", binds = true },
}
local DEFAULT = "Default"
local MAX_SLOTS, MAX_BACKUPS = 5, 5
P.DEFAULT, P.MAX_SLOTS = DEFAULT, MAX_SLOTS

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
-- makes dst equal to src, keeping dst's own tables (the modules hold them)
local function into(dst, src)
    for k in pairs(dst) do if src[k] == nil then dst[k] = nil end end
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            into(dst[k], v)
        else
            dst[k] = v
        end
    end
end
P.Copy, P.Into = copy, into

---------------------------------------------------------------------------
-- Storage
---------------------------------------------------------------------------
function P.Store()
    local db = ns.db
    db.layouts = type(db.layouts) == "table" and db.layouts or {}
    local s = db.layouts
    s.list = type(s.list) == "table" and s.list or {}
    s.order = type(s.order) == "table" and s.order or {}
    s.backups = type(s.backups) == "table" and s.backups or {}
    s.auto = type(s.auto) == "table" and s.auto or {}
    if s.auto.on == nil then s.auto.on = false end
    s.share = type(s.share) == "table" and s.share or {}
    for _, part in ipairs(P.PARTS) do
        if s.share[part.key] == nil then s.share[part.key] = part.key ~= "keys" end
    end
    -- order: every profile once, Default at the end
    local seen, order = {}, {}
    for _, n in ipairs(s.order) do
        if s.list[n] and not seen[n] and n ~= DEFAULT then seen[n] = true; order[#order + 1] = n end
    end
    for n in pairs(s.list) do if not seen[n] and n ~= DEFAULT then order[#order + 1] = n end end
    if s.list[DEFAULT] then order[#order + 1] = DEFAULT end
    s.order = order
    return s
end

function P.Names() return P.Store().order end
function P.Exists(name) return name ~= nil and P.Store().list[name] ~= nil end
function P.Active() return P.Store().loaded or DEFAULT end

-- the profile a character uses (nil: the one loaded)
local function charProfile(key)
    local c = ns.db.chars and ns.db.chars[key]
    return c and c.layout
end

-- the characters that use a profile
function P.UsedBy(name)
    local out = {}
    for key, c in pairs(ns.db.chars or {}) do
        if type(c) == "table" and c.layout == name then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

-- the current values of the parts (a copy)
local function snapshot()
    local st = ns.db.settings
    local data = {}
    for _, part in ipairs(P.PARTS) do
        for _, k in ipairs(part.keys or {}) do data[k] = copy(st[k]) end
    end
    return data
end
local function readBinds()
    if not (ns.Keys and GetBindingKey) then return nil end
    local out = {}
    for _, a in ipairs(ns.Keys.LIST) do
        local k1, k2 = GetBindingKey(ns.Keys.Command(a.key))
        if k1 then out[a.key] = { k1, k2 } end
    end
    return out
end

-- saves the current values into the loaded profile
function P.Save()
    local s = P.Store()
    local name = s.loaded or DEFAULT
    local p = s.list[name] or { made = time and time() or 0 }
    s.list[name] = p
    p.data = snapshot()
    local b = readBinds()
    if b then p.binds = b end
    return p
end

-- writes a profile's values into the settings (in place)
local function write(p)
    local st = ns.db.settings
    for _, part in ipairs(P.PARTS) do
        for _, k in ipairs(part.keys or {}) do
            local v = p.data and p.data[k]
            if type(v) == "table" then
                if type(st[k]) ~= "table" then st[k] = {} end
                into(st[k], v)
            elseif v ~= nil then
                st[k] = v
            end
            -- (nothing stored: the value stays as it is – a part the profile
            -- never had keeps the current look)
        end
    end
end

local function applyBinds(p)
    if not (p.binds and ns.Keys and SetBinding) or InCombatLockdown() then return end
    for _, a in ipairs(ns.Keys.LIST) do
        local cmd = ns.Keys.Command(a.key)
        local k1, k2 = GetBindingKey(cmd)
        if k1 then SetBinding(k1) end
        if k2 then SetBinding(k2) end
    end
    for key, ks in pairs(p.binds) do
        for _, k in ipairs(ks) do SetBinding(k, ns.Keys.Command(key)) end
    end
    if SaveBindings then SaveBindings(GetCurrentBindingSet and GetCurrentBindingSet() or 1) end
end

-- everything lays itself out with the new values
function P.Refresh()
    if ns.CooldownBuffs and ns.CooldownBuffs.SettingsChanged then ns.CooldownBuffs.SettingsChanged() end
    if ns.CooldownSpells and ns.CooldownSpells.Rebuild then ns.Safe(ns.CooldownSpells.Rebuild) end
    if ns.CooldownBars and ns.CooldownBars.Replace then ns.Safe(ns.CooldownBars.Replace) end
    ns.Safe(Theme.Apply)
    if ns.Movers and ns.Movers.PlaceAll then ns.Safe(ns.Movers.PlaceAll) end
    if UI.UpdateMinimap then ns.Safe(UI.UpdateMinimap) end
    if ns.Window and ns.Window.ApplyLook then ns.Safe(ns.Window.ApplyLook) end
    for _, e in ipairs({ "LG_COOLDOWNS", "LG_MOVERS", "LG_MODULES", "LG_QOL", "LG_BLESSINGS", "LG_LAYOUT" }) do ns.Fire(e) end
    if ns.Window and ns.Window.Refresh then ns.Safe(ns.Window.Refresh) end
end

---------------------------------------------------------------------------
-- Switching
---------------------------------------------------------------------------
local pending
-- quiet: switched by itself (one line in the chat instead of nothing)
function P.Switch(name, quiet)
    local s = P.Store()
    if not s.list[name] then return false end
    if name == s.loaded then
        ns.Database.Char().layout = name
        return true
    end
    -- elements can't move in a fight: the switch waits until it is over
    if ns.InCombat() then
        pending = name
        ns.AfterCombat("profile-switch", function() local n = pending; pending = nil; if n then P.Switch(n, quiet) end end)
        ns.Print(L.PROF_AFTER_COMBAT:format(name))
        return false
    end
    P.Save()
    s.loaded = name
    ns.Database.Char().layout = name
    write(s.list[name])
    applyBinds(s.list[name])
    P.Refresh()
    ns.Print((quiet and L.PROF_AUTO_SWITCHED or L.PROF_SWITCHED):format(name))
    return true
end
function P.Pending() return pending end

-- a free name: "Raid", "Raid 2", ...
function P.FreeName(base)
    base = (base and base ~= "") and base or L.PROF_NEW_NAME
    local s = P.Store()
    if not s.list[base] then return base end
    for i = 2, 99 do
        local n = base .. " " .. i
        if not s.list[n] then return n end
    end
    return base .. " " .. tostring(math.random(100, 999))
end

-- a new profile: a copy of the active one (fresh = the active one's values as a start too:
-- every module fills what is missing by itself)
function P.New(name, from)
    local s = P.Store()
    name = P.FreeName(name)
    local src = from and s.list[from] or P.Save()
    s.list[name] = { data = copy(src.data or {}), binds = copy(src.binds), made = time and time() or 0 }
    s.order[#s.order + 1] = name
    P.Store()
    return name
end

function P.Rename(old, new)
    local s = P.Store()
    new = (new or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if not s.list[old] or new == "" or s.list[new] or old == DEFAULT then return false end
    s.list[new], s.list[old] = s.list[old], nil
    for i, n in ipairs(s.order) do if n == old then s.order[i] = new end end
    if s.loaded == old then s.loaded = new end
    for _, c in pairs(ns.db.chars or {}) do if type(c) == "table" and c.layout == old then c.layout = new end end
    for k, v in pairs(s.auto) do if v == old then s.auto[k] = new end end
    P.Store()
    return true
end

-- a backup of a profile (before an import or a delete), the newest first
local function backup(name)
    local s = P.Store()
    local p = name == s.loaded and P.Save() or s.list[name]
    if not p then return end
    table.insert(s.backups, 1, { name = name, at = time and time() or 0, data = copy(p.data), binds = copy(p.binds) })
    while #s.backups > MAX_BACKUPS do table.remove(s.backups) end
end
P.Backup = backup

function P.Delete(name)
    local s = P.Store()
    if not s.list[name] or name == DEFAULT then return false end
    backup(name)
    if s.loaded == name then P.Switch(DEFAULT) end
    if s.loaded == name then return false end   -- (in a fight: after it)
    s.list[name] = nil
    for _, c in pairs(ns.db.chars or {}) do if type(c) == "table" and c.layout == name then c.layout = nil end end
    for k, v in pairs(s.auto) do if v == name then s.auto[k] = nil end end
    P.Store()
    return true
end

-- the newest backup back as a profile of its own
function P.Restore()
    local s = P.Store()
    local b = table.remove(s.backups, 1)
    if not b then return nil end
    local name = s.list[b.name] and P.FreeName(b.name) or b.name
    s.list[name] = { data = b.data or {}, binds = b.binds, made = time and time() or 0 }
    s.order[#s.order + 1] = name
    P.Store()
    return name
end

---------------------------------------------------------------------------
-- Login: each character gets its own profile back
---------------------------------------------------------------------------
-- (called by Database.Init, before any module reads its settings)
function P.Init()
    local s = P.Store()
    if not s.list[DEFAULT] then
        s.list[DEFAULT] = { data = snapshot(), made = time and time() or 0 }
        s.loaded = s.loaded or DEFAULT
        P.Store()
    end
    if not s.list[s.loaded or ""] then s.loaded = DEFAULT end
    local key = ns.Names and ns.Names.Me and ns.Names.Me()
    local want = key and charProfile(key)
    if want and s.list[want] and want ~= s.loaded then
        P.Save()
        s.loaded = want
        write(s.list[want])
    end
    if key then
        ns.db.chars[key] = ns.db.chars[key] or {}
        ns.db.chars[key].layout = s.loaded
    end
end
-- the profile's keys: once the game has loaded the bindings
ns.On("PLAYER_LOGIN", function()
    ns.After(2, function()
        local s = P.Store()
        local p = s.list[s.loaded or DEFAULT]
        if p and p.binds then
            local now = readBinds() or {}
            local same = true
            for k, ks in pairs(p.binds) do if not now[k] or now[k][1] ~= ks[1] then same = false end end
            for k in pairs(now) do if not p.binds[k] then same = false end end
            if not same then applyBinds(p) end
        end
    end)
end)
-- the current values go into the profile when you log out (the next
-- character on this account starts from them)
ns.On("PLAYER_LOGOUT", function() if ns.db then ns.Safe(P.Save) end end)

---------------------------------------------------------------------------
-- Switching by itself: alone, party, raid; a role beats the group size
---------------------------------------------------------------------------
function P.AutoTarget()
    local a = P.Store().auto
    if not a.on then return nil end
    local role = IsInGroup() and UnitGroupRolesAssigned and ns.Call(UnitGroupRolesAssigned, "player") or "NONE"
    local byRole = ({ HEALER = a.healer, TANK = a.tank, DAMAGER = a.damage })[role]
    if byRole and P.Exists(byRole) then return byRole end
    local size = IsInRaid() and a.raid or (IsInGroup() and a.party or a.solo)
    if size and P.Exists(size) then return size end
end
function P.Auto()
    local want = P.AutoTarget()
    if want and want ~= P.Active() then P.Switch(want, true) end
end
local function autoSoon() if ns.db then ns.Debounce("profile-auto", 1, P.Auto) end end
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_REGEN_ENABLED" }) do ns.On(e, autoSoon) end
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(3, autoSoon) end)

---------------------------------------------------------------------------
-- Sharing: a text to copy ("LGP1:..."), or sent to a guild mate
---------------------------------------------------------------------------
function P.Pack(name, parts)
    local s = P.Store()
    local p = name == s.loaded and P.Save() or s.list[name]
    if not p then return nil end
    local data = { v = 1, name = name, by = ns.Names.Me(), parts = {} }
    for _, part in ipairs(P.PARTS) do
        if parts[part.key] then
            if part.binds then
                data.binds = copy(p.binds)
            else
                local d = {}
                for _, k in ipairs(part.keys) do d[k] = copy(p.data and p.data[k]) end
                data.parts[part.key] = d
            end
        end
    end
    return data
end
function P.Export(name, parts)
    local data = P.Pack(name, parts)
    if not data then return nil end
    return "LGP1:" .. ns.Share.Encode(ns.Serialize.Pack(data))
end
function P.Read(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local body = text:match("^LGP1:(.+)$")
    if not body then return nil end
    local ok, data = pcall(ns.Serialize.Unpack, ns.Share.Decode(body))
    if not ok or type(data) ~= "table" or type(data.parts) ~= "table" then return nil end
    return data
end
-- a shared profile becomes a new one: the active profile, with the shared parts on top
function P.Add(data)
    if type(data) ~= "table" or type(data.parts) ~= "table" then return nil end
    local s = P.Store()
    backup(s.loaded or DEFAULT)
    local base = P.Save()
    local name = P.FreeName(type(data.name) == "string" and data.name:sub(1, 40) or nil)
    local p = { data = copy(base.data or {}), binds = copy(base.binds), made = time and time() or 0 }
    local known = {}
    for _, part in ipairs(P.PARTS) do known[part.key] = part end
    for key, d in pairs(data.parts) do
        local part = known[key]
        if part and part.keys and type(d) == "table" then
            for _, k in ipairs(part.keys) do if d[k] ~= nil then p.data[k] = copy(d[k]) end end
        end
    end
    if type(data.binds) == "table" then p.binds = copy(data.binds) end
    s.list[name] = p
    s.order[#s.order + 1] = name
    P.Store()
    return name
end
function P.Import(text)
    local data = P.Read(text)
    if not data then return nil, L.PROF_BAD end
    return P.Add(data)
end

-- to a guild mate (whisper; they choose to add it)
function P.Send(name, target, parts)
    local data = P.Pack(name, parts)
    if not data or not target or target == "" then return false end
    ns.Comm.Send("LPF", data, "WHISPER", { target = target, priority = "bulk" })
    return true
end
local offered = {}
ns.Comm.Register("LPF", function(data, sender, channel, senderName)
    if channel ~= "WHISPER" or type(data) ~= "table" or type(data.parts) ~= "table" then return end
    if not (ns.Guild and ns.Guild.Find and ns.Guild.Find(sender)) then return end
    local who = ns.Names.Display(senderName or sender)
    local pname = type(data.name) == "string" and data.name:sub(1, 40) or "?"
    offered[#offered + 1] = data
    UI.Toast(L.PROF_GOT_KICKER, L.PROF_GOT:format(who, pname), "layers", {
        kicker = L.PROF_GOT_KICKER, duration = 30, actionText = L.PROF_GOT_ACTION,
        action = function()
            local n = P.Add(data)
            if n then ns.Print(L.PROF_ADDED:format(n)); if ns.Window.Refresh then ns.Window.Refresh("profiles") end end
        end })
end)

---------------------------------------------------------------------------
-- General settings › Profiles
---------------------------------------------------------------------------
local PART_TEXT = { look = "PROF_PART_LOOK", pos = "PROF_PART_POS", cd = "PROF_PART_CD", bless = "PROF_PART_BLESS",
    qol = "PROF_PART_QOL", notify = "PROF_PART_NOTIFY", raidmenu = "PROF_PART_RAIDMENU", keys = "PROF_PART_KEYS" }
local ROW_H, HEAD_H = 40, 26

local function when(t)
    if not t or t == 0 then return "–" end
    local d = date and date("*t", t)
    local today = date and date("*t")
    if d and today and d.yday == today.yday and d.year == today.year then return L.PROF_TODAY:format(date("%H:%M", t)) end
    return date and date("%d.%m. %H:%M", t) or tostring(t)
end

-- profile slot of a key (Profile 1..5 = the first five in the list)
function P.Slot(name)
    for i, n in ipairs(P.Names()) do if n == name then return i <= MAX_SLOTS and i or nil end end
end
function P.SwitchSlot(i)
    local n = P.Names()[i]
    if n then P.Switch(n) end
end
function P.Next()
    local names, cur = P.Names(), P.Active()
    for i, n in ipairs(names) do
        if n == cur then P.Switch(names[i % #names + 1]); return end
    end
end

local function autoText(name)
    local a, out = P.Store().auto, {}
    if not a.on then return "–" end
    for _, k in ipairs({ "solo", "party", "raid", "healer", "tank", "damage" }) do
        if a[k] == name then out[#out + 1] = L["PROF_AUTO_" .. k:upper() .. "_SHORT"] end
    end
    return #out > 0 and table.concat(out, ", ") or "–"
end

local function card(parent, icon, title, text, button, fn)
    local c = UI.Panel(parent, "panel", "borderDim")
    c:SetHeight(72)
    c.tile = UI.Panel(c, "bg", "accent")
    c.tile:SetSize(40, 40); c.tile:SetPoint("LEFT", 12, 0)
    c.icon = UI.Icon(c.tile, icon, 18, "accent"); c.icon:SetPoint("CENTER")
    c.title = UI.Text(c, 14, "text", "LEFT", nil, true); c.title:SetPoint("TOPLEFT", 64, -12)
    c.title:SetText(title)
    c.text = UI.Text(c, 11, "muted"); c.text:SetPoint("TOPLEFT", 64, -31); c.text:SetPoint("RIGHT", -134, 0)
    c.text:SetWordWrap(true); c.text:SetJustifyV("TOP"); c.text:SetHeight(32)
    c.text:SetText(text)
    c.button = UI.Button(c, button, 110, 28, fn)
    c.button:SetPoint("RIGHT", -12, 0)
    return c
end

UI.AddPage("profiles", L.PAGE_PROFILES, 88.4, function(content, page)
    local form = UI.Form(content)
    page.Search = function(text) return form:Filter(text) end
    page.SearchEnter = function() form:JumpFirst() end
    page.head = L.HEAD_PROFILES
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    local refresh

    -- import and backups
    local cards = CreateFrame("Frame")
    cards.import = card(cards, "copy", L.PROF_IMPORT, L.PROF_IMPORT_TEXT, L.PROF_PASTE, function()
        ns.Share.Prompt(L.PROF_IMPORT, L.PROF_IMPORT_HINT, L.PROF_IMPORT_DO, function(text)
            local name, err = P.Import(text)
            if not name then ns.Print(err or L.PROF_BAD); return false end
            ns.Print(L.PROF_ADDED:format(name)); refresh()
            return true
        end)
    end)
    cards.backup = card(cards, "rotate-ccw", L.PROF_BACKUPS, "", L.PROF_RESTORE, function()
        local n = P.Restore()
        if n then ns.Print(L.PROF_RESTORED:format(n)) else ns.Print(L.PROF_NO_BACKUP) end
        refresh()
    end)
    cards.import:SetPoint("TOPLEFT"); cards.import:SetPoint("TOPRIGHT", cards, "TOP", -6, 0)
    cards.backup:SetPoint("TOPLEFT", cards, "TOP", 6, 0); cards.backup:SetPoint("TOPRIGHT")
    local top = form:Section(L.PROF_SEC_TOP, { bare = true })
    top:Custom(cards, 72)

    -- the list
    local listSec = form:Section(L.PROF_SEC_LIST, { pair = true, hint = L.PROF_CLICK_HINT })
    local list = CreateFrame("Frame")
    list.rows = {}
    list.head = CreateFrame("Frame", nil, list)
    list.head:SetHeight(HEAD_H)
    list.head:SetPoint("TOPLEFT"); list.head:SetPoint("TOPRIGHT")
    list.head.bg = UI.Fill(list.head, "sidebar", "BACKGROUND"); list.head.bg:SetAllPoints()
    local function headText(text, x)
        local t = UI.Text(list.head, 10, "textDim", "LEFT", nil, true)
        t:SetPoint("LEFT", x, 0); t:SetText(ns.Upper(text)); return t
    end
    headText(L.PROF_COL_NAME, 14); headText(L.PROF_COL_USED, 140); headText(L.PROF_COL_AUTO, 260)
    list.foot = CreateFrame("Frame", nil, list)
    list.foot:SetHeight(44)
    list.foot.bg = UI.Fill(list.foot, "sidebar", "BACKGROUND"); list.foot.bg:SetAllPoints()
    list.new = UI.Button(list.foot, L.PROF_NEW, 136, 28, function()
        ns.Share.Prompt(L.PROF_NEW, L.PROF_NAME_HINT, L.PROF_CREATE, function(text)
            local n = P.New(text ~= "" and text or nil)
            ns.Print(L.PROF_CREATED:format(n)); refresh(); return true
        end, P.FreeName())
    end, "plus")
    list.new:SetPoint("LEFT", 10, 0)
    list.copy = UI.Button(list.foot, L.PROF_COPY_ACTIVE, 170, 28, function()
        local n = P.New(P.Active() .. " " .. L.PROF_COPY_SUFFIX, P.Active())
        ns.Print(L.PROF_CREATED:format(n)); refresh()
    end, "copy")
    list.copy:SetPoint("LEFT", list.new, "RIGHT", 8, 0)

    local function rowFor(i)
        local r = list.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, list)
        r:SetHeight(ROW_H)
        r.bg = UI.Fill(r, i % 2 == 1 and "row" or "rowAlt", "BACKGROUND"); r.bg:SetAllPoints()
        r.act = UI.Fill(r, "accent", "BORDER"); r.act:SetAllPoints(); r.act:SetAlpha(0.16)
        r.bar = UI.Fill(r, "accent", "ARTWORK"); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(3)
        r.dot = UI.Icon(r, "dot", 10, "accent"); r.dot:SetPoint("LEFT", 12, 0)
        r.name = UI.Text(r, 13, "text", "LEFT", nil, true); r.name:SetPoint("LEFT", 26, 0); r.name:SetWidth(108)
        r.used = UI.Text(r, 11, "textDim"); r.used:SetPoint("LEFT", 140, 0); r.used:SetWidth(112)
        r.auto = UI.Text(r, 11, "muted"); r.auto:SetPoint("LEFT", 260, 0); r.auto:SetPoint("RIGHT", -104, 0)
        r.hl = UI.Fill(r, "hover", "HIGHLIGHT"); r.hl:SetAllPoints()
        -- small plain icons (no box), brighter under the mouse
        local function act(icon, tip, fn, danger)
            local b = CreateFrame("Button", nil, r)
            b:SetSize(22, 22)
            b.hl = UI.Fill(b, "hover", "BACKGROUND"); b.hl:SetAllPoints(); b.hl:Hide()
            b.icon = UI.Icon(b, icon, 14, danger and "bad" or "textDim"); b.icon:SetPoint("CENTER")
            b:SetScript("OnClick", fn)
            b:SetScript("OnEnter", function(self) self.hl:Show(); UI.Tooltip(self, tip) end)
            b:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
            return b
        end
        r.del = act("trash-2", L.PROF_DELETE, function()
            -- a second click within 4 seconds deletes (a backup is kept)
            if not r.armed or GetTime() - r.armed > 4 then r.armed = GetTime(); ns.Print(L.PROF_DELETE_AGAIN:format(r.profile)); return end
            r.armed = nil
            if P.Delete(r.profile) then ns.Print(L.PROF_DELETED:format(r.profile)) end
            refresh()
        end, true)
        r.del:SetPoint("RIGHT", -6, 0)
        r.copyB = act("copy", L.PROF_COPY, function() local n = P.New(r.profile .. " " .. L.PROF_COPY_SUFFIX, r.profile); ns.Print(L.PROF_CREATED:format(n)); refresh() end)
        r.copyB:SetPoint("RIGHT", r.del, "LEFT", -1, 0)
        r.ren = act("sliders-horizontal", L.PROF_RENAME, function()
            ns.Share.Prompt(L.PROF_RENAME, L.PROF_NAME_HINT, L.PROF_RENAME_DO, function(text)
                if not P.Rename(r.profile, text) then ns.Print(L.PROF_NAME_TAKEN); return false end
                refresh(); return true
            end, r.profile)
        end)
        r.ren:SetPoint("RIGHT", r.copyB, "LEFT", -1, 0)
        r.key = act("key-round", L.PROF_KEY_TIP, function() ns.Window.Show("keys") end)
        r.key:SetPoint("RIGHT", r.ren, "LEFT", -1, 0)
        r:SetScript("OnClick", function(self) P.Switch(self.profile); refresh() end)
        list.rows[i] = r
        return r
    end

    function list:Fill()
        local names = P.Names()
        local active = P.Active()
        for _, r in ipairs(self.rows) do r:Hide() end
        local y = HEAD_H
        for i, n in ipairs(names) do
            local r = rowFor(i)
            r.profile = n
            local on = n == active
            r.act:SetShown(on); r.bar:SetShown(on); r.dot:SetShown(on)
            r.name:SetText(n)
            local used = P.UsedBy(n)
            local shown = {}
            for k = 1, math.min(2, #used) do shown[#shown + 1] = ns.Names.Display and ns.Names.Display(used[k]) or used[k] end
            r.used:SetText(#used > 2 and L.PROF_CHARS:format(#used) or (#used > 0 and table.concat(shown, ", ") or "–"))
            local slot = P.Slot(n)
            local key = slot and ns.Keys and ns.Keys.Text("PROF" .. slot)
            r.auto:SetText(autoText(n) .. (key and ("  ·  " .. Theme.HexColor("text", key)) or ""))
            local own = n ~= DEFAULT
            r.ren:SetShown(own); r.del:SetShown(own)
            -- (Default: no rename, no delete – the other icons close up)
            r.copyB:ClearAllPoints()
            if own then r.copyB:SetPoint("RIGHT", r.del, "LEFT", -1, 0) else r.copyB:SetPoint("RIGHT", -6, 0) end
            r.key:ClearAllPoints()
            r.key:SetPoint("RIGHT", own and r.ren or r.copyB, "LEFT", -1, 0)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y)
            r:Show()
            y = y + ROW_H
        end
        self.foot:ClearAllPoints()
        self.foot:SetPoint("TOPLEFT", 0, -y); self.foot:SetPoint("TOPRIGHT", 0, -y)
        self.height = y + 44
        self:SetHeight(self.height)
    end
    list:Fill()
    listSec:Custom(list, list.height)

    -- switch by itself
    local auto = form:Section(L.PROF_SEC_AUTO, { pair = true })
    local A = function() return P.Store().auto end
    auto:Toggle(L.PROF_AUTO_ON, function() return A().on end, function(v) A().on = v; P.Auto(); refresh() end)
    local function items()
        local out = { { value = "", text = L.PROF_NO_CHANGE } }
        for _, n in ipairs(P.Names()) do out[#out + 1] = { value = n, text = n } end
        return out
    end
    for _, k in ipairs({ "solo", "party", "raid", "healer", "tank", "damage" }) do
        auto:Dropdown(L["PROF_AUTO_" .. k:upper()], items, function() return A()[k] or "" end,
            function(v) A()[k] = (v ~= "" and v) or nil; P.Auto(); refresh() end, { show = function() return A().on end })
    end
    auto:Note(L.PROF_AUTO_NOTE, { height = 34 })

    -- share
    local share = form:Section(L.PROF_SEC_SHARE)
    local chips = CreateFrame("Frame")
    chips.list = {}
    for _, part in ipairs(P.PARTS) do
        local c = CreateFrame("Button", nil, chips, "BackdropTemplate")
        c:SetHeight(28)
        UI.Round(c, 3)
        c.box = UI.Panel(c, "input", "border"); c.box:SetSize(14, 14); c.box:SetPoint("LEFT", 9, 0)
        c.check = UI.Icon(c.box, "check", 12, "text"); c.check:SetPoint("CENTER")
        c.text = UI.Text(c, 12, "text"); c.text:SetPoint("LEFT", 30, 0)
        c.text:SetText(L[PART_TEXT[part.key]])
        c:SetWidth(math.ceil((c.text:GetStringWidth() or 60) + 42))
        c.part = part.key
        function c:Paint()
            local on = P.Store().share[self.part]
            self.check:SetShown(on)
            self.box:SetBackdropColor(Theme.Color(on and "accent" or "input"))
            self:SetBackdropColor(Theme.Color("input"))
            self:SetBackdropBorderColor(Theme.Color(on and "accent" or "border"))
        end
        c:SetScript("OnClick", function(self) local s = P.Store().share; s[self.part] = not s[self.part]; self:Paint() end)
        chips.list[#chips.list + 1] = c
    end
    function chips:Place(w)
        local x, y = 0, 0
        for _, c in ipairs(self.list) do
            local cw = c:GetWidth()
            if x > 0 and x + cw > w then x = 0; y = y + 34 end
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", x, -y)
            c:Paint()
            x = x + cw + 6
        end
        self.rowsH = y + 28
    end
    chips:SetScript("OnSizeChanged", function(self, w) if w and w > 10 then self:Place(w) end end)
    chips:Place(900)
    local chipRow = CreateFrame("Frame")
    chips:SetParent(chipRow)
    chips:SetPoint("TOPLEFT", 14, -12); chips:SetPoint("TOPRIGHT", -14, -12); chips:SetHeight(70)
    share:Custom(chipRow, 84)
    local function chosen()
        local out, any = {}, false
        for k, v in pairs(P.Store().share) do if v then out[k] = true; any = true end end
        return any and out or nil
    end
    share:Buttons({
        { L.PROF_COPY_STRING, function()
            local parts = chosen()
            if not parts then ns.Print(L.PROF_PICK_PARTS); return end
            ns.Share.ShowText(L.PROF_COPY_STRING, L.PROF_COPY_HINT:format(P.Active()), P.Export(P.Active(), parts))
        end, width = 170, icon = "copy" },
        { L.PROF_SEND, function()
            local parts = chosen()
            if not parts then ns.Print(L.PROF_PICK_PARTS); return end
            ns.Share.Prompt(L.PROF_SEND, L.PROF_SEND_HINT:format(P.Active()), L.PROF_SEND_DO, function(text)
                local target = text:gsub("[\r\n]", "")
                if target == "" then return false end
                P.Send(P.Active(), target, parts)
                ns.Print(L.PROF_SENT:format(P.Active(), target))
                return true
            end)
        end, width = 200, icon = "share-2" },
    })
    share:Note(L.PROF_PRIVATE, { height = 22 })

    refresh = function()
        local s = P.Store()
        local last = s.backups[1]
        cards.backup.text:SetText(last and L.PROF_BACKUPS_TEXT:format(when(last.at)) or L.PROF_BACKUPS_NONE)
        cards.backup.button:SetEnabled(last ~= nil)
        local h = list.height
        list:Fill()
        if list.height ~= h then list:SetHeight(list.height); form:Layout() end
        form:Refresh()
    end
    form:Layout()
    page.OnShow = function() refresh() end
    refresh()
end, { section = "settings", icon = "layers", group = "general" })

ns.On("LG_LAYOUT", function() if ns.Window and ns.Window.Refresh then ns.Window.Refresh("profiles") end end)
