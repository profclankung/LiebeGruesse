-- Righteous Fury warning: "Name: no Righteous Fury!" on screen when a tanking
-- paladin of the group has no Righteous Fury. Which paladins: tank role or
-- Main Tank (default), every paladin, or names. When the game hides other
-- players' buffs (combat), the last known state stays – no false warnings;
-- a buff seen before the pull is checked by its aura ID, casts and drops come
-- through UNIT_AURA where the game shows them. Movable ("Move elements").
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local RF = {}
ns.RF = RF

local RF_IDS = { 25780 }
local DEFAULTS = { enabled = false, who = "tanks", names = "", onlyCombat = false, delay = 0, size = 22,
    color = { 1, 0.6, 0.1 }, sound = "none", speak = false }
function RF.Settings() return Q.Settings("rf", DEFAULTS) end

local plain, hidden = Q.Plain, Q.Hidden
local learned, seen, known = {}, {}, {}   -- spell ids found by name | name -> aura id | name -> true/false
local answered = {}                       -- name -> the aura id that answered in this fight
local missingSince, warned = {}, {}
local names

local function buffNames()
    if names then return names end
    names = { ["righteous fury"] = true }
    for _, id in ipairs(RF_IDS) do
        local n = Q.SpellName(id)
        if n then names[n:lower()] = true end
    end
    return names
end

local function unitName(unit) return plain(ns.Call(UnitName, unit)) end

local function isTank(unit)
    if plain(ns.Call(UnitGroupRolesAssigned, unit)) == "TANK" then return true end
    if GetPartyAssignment and plain(ns.Call(GetPartyAssignment, "MAINTANK", unit)) then return true end
    return false
end

-- the paladins this warning is about
function RF.Paladins()
    local s = RF.Settings()
    local set = Q.NameSet(s.names)
    local out = {}
    local me = unitName("player")
    for unit in ns.GroupUnits() do
        local n = unitName(unit)
        -- yourself: always "player" (a raid token's buffs are hidden more often)
        if n and n == me then unit = "player" end
        local listed = set and n and set[n:lower()]
        if listed then
            out[#out + 1] = unit
        elseif s.who ~= "names" then
            local _, class = ns.Call(UnitClass, unit)
            if class == "PALADIN" and (s.who == "all" or isTank(unit)) then out[#out + 1] = unit end
        end
    end
    return out
end

-- in combat a short or empty buff list proves nothing, about yourself neither: the game
-- refuses to read your own buffs too, and the question by spell id just says "nothing"
local function restricted(unit)
    if InCombatLockdown() then return true end
    -- a boss fight (already at the pull, before combat): the game hides other players' buffs
    if ns.EncounterInProgress and ns.EncounterInProgress() then return true end
    if plain(ns.Call(UnitAffectingCombat, "player")) or plain(ns.Call(UnitAffectingCombat, unit)) then return true end
    return false
end

-- true: has it | false: has not | nil: the game won't say; second value: how
-- it was decided (the debug log keeps it)
function RF.HasRF(unit)
    local set = buffNames()
    local n = unitName(unit)
    local limited = restricted(unit)
    -- out of sight (far away, other phase, offline): the game shows no buffs at all –
    -- that says nothing about Righteous Fury
    if unit ~= "player" then
        local visible = ns.Call(UnitIsVisible, unit)
        local online = ns.Call(UnitIsConnected, unit)
        if (not hidden(visible) and visible == false) or (not hidden(online) and online == false) then return nil, "out of sight" end
    end
    -- seen before: the aura id still answers (its fields hidden) while it is up
    if limited and n and seen[n] and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, seen[n])
        if ok then
            if hidden(a) or a ~= nil then answered[n] = seen[n]; return true, "aura id still there" end
            -- (nothing: it only counts when the same id did answer in this fight)
            if answered[n] == seen[n] then
                seen[n], answered[n] = nil, nil
                return false, "aura id gone"
            end
        end
    end
    local how = "buff list"
    local function found(a)
        local inst = a and plain(a.auraInstanceID)
        if n and inst then seen[n] = inst end
        return true, how
    end
    local getBuff = C_UnitAuras and C_UnitAuras.GetBuffDataByIndex
    local complete = true
    if getBuff then
        -- one hidden buff must not end the search: Righteous Fury may come after it
        for i = 1, 40 do
            local ok, a = pcall(getBuff, unit, i)
            if ok and a == nil then break end
            if not ok or hidden(a) then
                complete = false
            else
                local okF, name, id = pcall(function() return plain(a.name), plain(a.spellId) end)
                local byId = false
                if okF and id then
                    for _, x in ipairs(RF_IDS) do if x == id then byId = true end end
                    if learned[id] then byId = true end
                end
                if okF and ((type(name) == "string" and set[name:lower()]) or byId) then
                    if id then learned[id] = true end
                    return found(a)
                end
                if not okF or type(name) ~= "string" then complete = false end
            end
        end
        -- (no buff at all on another player: the game did not send them yet)
        if complete and not limited then return false, "buff list without it" end
    elseif UnitBuff then
        for i = 1, 40 do
            local ok, name, _, _, _, _, _, _, _, _, id = pcall(UnitBuff, unit, i)
            if not ok or hidden(name) then complete = false; break end
            if name == nil then break end
            id = plain(id)
            if type(name) == "string" and set[name:lower()] then
                if id then learned[id] = true end
                return true
            end
        end
        if complete and not limited then return false, "buff list without it" end
    end
    local unknown = false
    if C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID then
        local list = {}
        for _, id in ipairs(RF_IDS) do list[#list + 1] = id end
        for id in pairs(learned) do list[#list + 1] = id end
        how = "spell id"
        for _, id in ipairs(list) do
            local ok, a = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, id)
            if not ok or hidden(a) then unknown = true
            elseif a ~= nil then return found(a) end
        end
    else
        unknown = true
    end
    if unknown then return nil, "hidden by the game" end
    if limited then return nil, "in combat, not sure" end
    if not complete then return nil, "buff list not whole" end
    return false, "spell id says no"
end

-- UNIT_AURA: added / removed, also in combat where the game shows it
local function auraChange(unit, info)
    if type(info) ~= "table" or hidden(info) then return nil end
    local n = unitName(unit)
    if not n then return nil end
    local result
    local full = info.isFullUpdate
    if not hidden(full) and full == true then seen[n] = nil end
    local removed = info.removedAuraInstanceIDs
    if seen[n] and type(removed) == "table" and not hidden(removed) then
        for _, inst in ipairs(removed) do
            if not hidden(inst) and inst == seen[n] then seen[n] = nil; result = false; break end
        end
    end
    local added = info.addedAuras
    -- (refreshed: the old one goes and a new one comes, which the game may hide)
    if result == false and hidden(added) then result = nil end
    if type(added) == "table" and not hidden(added) then
        local set = buffNames()
        for _, a in ipairs(added) do
            if hidden(a) then
                if result == false then result = nil end
            else
                local ok, isHelp, id, name, inst = pcall(function()
                    return plain(a.isHelpful), plain(a.spellId), plain(a.name), plain(a.auraInstanceID)
                end)
                if ok and isHelp ~= false then
                    local match = (type(name) == "string" and set[name:lower()]) or (id and learned[id])
                    if not match and id then
                        for _, x in ipairs(RF_IDS) do if x == id then match = true; break end end
                    end
                    if match then
                        if inst then seen[n] = inst end
                        result = true
                    end
                end
            end
        end
    end
    return result
end

---------------------------------------------------------------------------
-- The warning lines
---------------------------------------------------------------------------
local frame, holder
local LINES = 5

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseRFWarning", UIParent)
    frame:SetSize(360, 60)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(false)
    frame.lines = {}
    for i = 1, LINES do
        local fs = frame:CreateFontString(nil, "OVERLAY")
        fs:SetJustifyH("CENTER")
        frame.lines[i] = fs
    end
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("qolRF", frame) end
end

local function paint(list)
    if not frame then create() end
    local s = RF.Settings()
    local size = s.size or 22
    local c = s.color or DEFAULTS.color
    local w = holder and holder:GetWidth() or 360
    frame:SetWidth(w)
    for i, fs in ipairs(frame.lines) do
        local text = list[i]
        if text then
            Q.Font(fs, s, "", size)
            fs:SetTextColor(c[1] or 1, c[2] or 0.6, c[3] or 0.1)
            fs:ClearAllPoints()
            fs:SetPoint("TOP", frame, "TOP", 0, -(i - 1) * (size + 6))
            fs:SetWidth(w)
            fs:SetText(text)
            fs:Show()
        else
            fs:Hide()
        end
    end
    frame:SetHeight(math.max(1, #list) * (size + 6))
    frame:SetShown(#list > 0)
end

-- (the speech of the Texts helper: voice, speed and volume from there)
local function speak(text)
    if ns.Texts and ns.Texts.Speak then ns.Texts.Speak(text) end
end

local goneSince = {}   -- [name] = since when it is not in the list any more
function RF.Update()
    local s = RF.Settings()
    if RF.Watch then RF.Watch() end
    if Q.Sample("rf") then
        paint({ L.QOL_RF_LINE:format(unitName("player") or "Paladin") })
        return
    end
    if not s.enabled or not IsInGroup() or (s.onlyCombat and not Q.InCombat()) then
        wipe(warned); wipe(missingSince)
        if frame then paint({}) end
        return
    end
    local now, show, still = GetTime(), {}, {}
    for _, unit in ipairs(RF.Paladins()) do
        local n = unitName(unit)
        local dead = plain(ns.Call(UnitIsDeadOrGhost, unit))
        if n and dead then
            known[n] = false; seen[n] = nil          -- it drops on death
        elseif n then
            local has, how = RF.HasRF(unit)
            local asked = has
            -- on a moment ago, not in the list now: only once a second look says the same
            -- (at a pull the game hides the buffs before the fight is known)
            if has == false and known[n] and how ~= "aura id gone" then
                goneSince[n] = goneSince[n] or now
                if now - goneSince[n] < 1.5 then has = nil end
            else
                goneSince[n] = nil
            end
            if has == nil then has = known[n] end   -- hidden: keep what we knew
            if has ~= known[n] and ns.DebugLog then
                ns.DebugLog("rf", ("%s: %s → %s (%s%s)"):format(n, tostring(known[n]), tostring(has), how or "?",
                    asked == nil and ", kept the last state" or ""))
            end
            if has ~= nil then known[n] = has end
            if has == false then
                missingSince[n] = missingSince[n] or now
                if now - missingSince[n] >= (s.delay or 0) then
                    show[#show + 1] = n
                    still[n] = true
                    if not warned[n] then
                        Q.Play(s.sound)
                        if s.speak then speak(L.QOL_RF_SPEAK:format(n)) end
                    end
                end
            else
                missingSince[n] = nil
            end
        end
    end
    if ns.DebugLog then
        for n in pairs(still) do if not warned[n] then ns.DebugLog("rf", ("warning on: %s – no Righteous Fury"):format(n)) end end
        for n in pairs(warned) do if not still[n] then ns.DebugLog("rf", ("warning off: %s"):format(n)) end end
    end
    warned = still
    table.sort(show)
    for i, n in ipairs(show) do show[i] = L.QOL_RF_LINE:format(n) end
    paint(show)
end

local pending = false
local function soon()
    if pending then return end
    pending = true
    ns.After(0.2, function() pending = false; RF.Update() end)
end
RF.Soon = soon

ns.On("UNIT_AURA", function(_, unit, info)
    if hidden(unit) or type(unit) ~= "string" then return end
    if not (unit == "player" or unit:find("^party") or unit:find("^raid")) then return end
    if not RF.Settings().enabled then return end
    local change = auraChange(unit, info)
    local n = unitName(unit)
    if change ~= nil and n then known[n] = change end
    soon()
end)
-- your own cast is told in a fight too: it is on, whatever the buff list hides
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellId)
    if hidden(unit) or unit ~= "player" or not RF.Settings().enabled then return end
    local id = plain(spellId)
    if not id then return end
    local match = learned[id]
    for _, x in ipairs(RF_IDS) do if x == id then match = true end end
    if not match then
        local spell = Q.SpellName(id)
        match = type(spell) == "string" and buffNames()[spell:lower()]
    end
    local n = match and unitName("player")
    if n then known[n] = true; goneSince[n] = nil; soon() end
end)
ns.On("PLAYER_REGEN_ENABLED", function() wipe(answered) end)
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ROLES_ASSIGNED", "LG_MOVERS" }) do
    ns.On(e, soon)
end
ns.On("LG_QOL", function(_, key) if key == "rf" then RF.Update() end end)

ns.On("LG_READY", function()
    holder = ns.Movers.Anchor("qolRF", L.QOL_RF_MOVER, { "TOP", "TOP", 0, -190 }, 360, 60, nil,
        { icon = "shield", scalable = true, settings = function() ns.Window.ShowSettings("qol", L.QOL_RF) end,
          preview = function(kit)
              kit:Rect(kit.w * 0.15, kit.h / 2 - 5, kit.w * 0.7, 10, "warn", 0.8)
          end })
    create()
    RF.Update()
    -- buffs of others can change without an event reaching us
    local acc = 0
    local ticker = CreateFrame("Frame")
    ns.OnUpdate(ticker, "RighteousFury.lua:293", function(_, elapsed)
        acc = acc + elapsed
        if acc < 1 then return end
        acc = 0
        if RF.Settings().enabled and IsInGroup() then RF.Update() end
    end)
    -- the check runs only while the warning is on and you are in a group
    local function watch() ticker:SetShown(RF.Settings().enabled and IsInGroup() and true or false) end
    RF.Watch = watch
    watch()
    ns.On("GROUP_ROSTER_UPDATE", watch)
    ns.On("LG_QOL", function(_, key) if key == "rf" then watch() end end)
end)

---------------------------------------------------------------------------
-- /lg test rf: what the game still tells about Righteous Fury in a fight.
-- In a fight every read of other players' buffs is refused on Forever, so a
-- paladin switching it off can't be seen – the warning keeps the last state.
-- This records for 10 minutes, per paladin of the group and in/out of combat:
-- each way of asking (aura instance, spell id, buff list), what the buff
-- events carry, and whether the game's own aura list (it draws buffs in
-- fights) lets the addon notice its icon coming and going. Nothing is sent.
---------------------------------------------------------------------------
local probe, probeTick
local function kind(ok, v)
    if not ok then return "error" end
    if hidden(v) then return "secret" end
    if v == nil then return "nil" end
    return type(v)
end
local function phase() return InCombatLockdown() and "combat" or "out" end
local function note(fmt, ...)
    if not probe then return end
    local line = ("%6.1fs %s · " .. fmt):format(GetTime() - probe.start, phase(), ...)
    probe.lines[#probe.lines + 1] = line
    if #probe.lines > 300 then table.remove(probe.lines, 1) end
end
local function tally(key)
    local p = probe.counts[phase()]
    p[key] = (p[key] or 0) + 1
end

-- the game's aura list for one paladin, looking only for Righteous Fury:
-- its icon's OnShow / OnHide tell whether the game drew or removed it
local function watchList(unit)
    if probe.lists[unit] or not (CustomAuraContainerAuraProcessingPolicy and C_UnitAuras) then return end
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    if not ok or not c then probe.listError = tostring(c); return end
    local ids = {}
    for _, id in ipairs(RF_IDS) do ids[id] = true end
    for id in pairs(learned) do ids[id] = true end
    pcall(c.SetPoint, c, "TOPLEFT", UIParent, "BOTTOMLEFT", -200, -200)   -- off screen
    pcall(c.SetSize, c, 1, 1)
    pcall(c.SetAuraProcessingPolicy, c, CustomAuraContainerAuraProcessingPolicy.None)
    pcall(c.EnableMouse, c, false)
    local okG, err = pcall(c.AddAuraGroup, c, "B", "HELPFUL", { maxFrameCount = 1, candidateFilters = { includeSpellIDs = ids },
        initializeFrame = function(button)
            pcall(button.EnableMouse, button, false)
            local t = button:CreateTexture(nil, "ARTWORK"); pcall(button.SetIcon, button, t)
            local okS = pcall(button.HookScript, button, "OnShow", function()
                if probe then tally("listShow"); note("%s: game's list icon shown", unitName(unit) or unit) end
            end)
            pcall(button.HookScript, button, "OnHide", function()
                if probe then tally("listHide"); note("%s: game's list icon hidden", unitName(unit) or unit) end
            end)
            if not okS then probe.hookError = true end
        end })
    if not okG then probe.listError = tostring(err); c:Hide(); return end
    pcall(c.SetUnit, c, unit)
    pcall(c.SetEnabled, c, true)
    pcall(c.Show, c)
    pcall(c.UpdateAllAuras, c)
    probe.lists[unit] = c
end

local function ask(unit)
    local n = unitName(unit) or unit
    local get = C_UnitAuras or {}
    local inst = n and seen[n]
    local a, b, c
    if inst and get.GetAuraDataByAuraInstanceID then a = kind(pcall(get.GetAuraDataByAuraInstanceID, unit, inst)) else a = "-" end
    if get.GetUnitAuraBySpellID then b = kind(pcall(get.GetUnitAuraBySpellID, unit, RF_IDS[1])) else b = "-" end
    if get.GetBuffDataByIndex then c = kind(pcall(get.GetBuffDataByIndex, unit, 1)) else c = "-" end
    tally("ask instance " .. a); tally("ask spell id " .. b); tally("ask buff list " .. c)
    local sig = a .. "/" .. b .. "/" .. c
    if probe.lastAsk[unit] ~= sig then
        probe.lastAsk[unit] = sig
        note("%s: by instance %s · by spell id %s · buff list %s", n, a, b, c)
    end
end

function RF.ProbeActive() return probe ~= nil end
function RF.StopProbe()
    if not probe then return end
    local p = probe
    probe = nil
    if p.ticker then p.ticker:Cancel() end
    for _, c in pairs(p.lists) do pcall(c.SetEnabled, c, false); pcall(c.Hide, c) end
    local out = { ("Liebe Gruesse %s – Righteous Fury test (%d s)"):format(ns.version or "?", math.floor(GetTime() - p.start)),
        "paladins watched: " .. (next(p.names) and table.concat((function() local t = {} for k in pairs(p.names) do t[#t + 1] = k end table.sort(t) return t end)(), ", ") or "none"),
        "game's aura list: " .. (p.listError and ("refused – " .. p.listError) or "made") .. (p.hookError and " · icon events refused" or ""), "" }
    for _, ph in ipairs({ "combat", "out" }) do
        local keys = {}
        for k in pairs(p.counts[ph]) do keys[#keys + 1] = k end
        table.sort(keys)
        out[#out + 1] = ph == "combat" and "in combat:" or "out of combat:"
        for _, k in ipairs(keys) do out[#out + 1] = ("  %-34s %d"):format(k, p.counts[ph][k]) end
    end
    out[#out + 1] = ""
    out[#out + 1] = "what happened:"
    for _, l in ipairs(p.lines) do out[#out + 1] = "  " .. l end
    local text = table.concat(out, "\n")
    ns.db.lastRFReport = text
    ns.Share.ShowText(L.RF_PROBE_TITLE, L.RF_PROBE_HINT, text)
end
function RF.StartProbe()
    probe = { start = GetTime(), lines = {}, counts = { combat = {}, out = {} }, lists = {}, lastAsk = {}, names = {} }
    probe.ticker = ns.NewTicker("RighteousFury.lua:probe", 2, probeTick)
    probeTick()
    ns.Print(L.RF_PROBE_START)
    ns.After(600, function() if probe then RF.StopProbe() end end)
end
function RF.ToggleProbe() if probe then RF.StopProbe() else RF.StartProbe() end end

ns.On("UNIT_AURA", function(_, unit, info)
    if not probe or hidden(unit) or type(unit) ~= "string" then return end
    local _, class = ns.Call(UnitClass, unit)
    if class ~= "PALADIN" then return end
    local n = unitName(unit) or unit
    local i = kind(true, info)
    local removed = i == "table" and kind(true, info.removedAuraInstanceIDs) or "-"
    local added = i == "table" and kind(true, info.addedAuras) or "-"
    tally("buff event info " .. i)
    if removed ~= "-" and removed ~= "nil" then tally("buff event removed list " .. removed) end
    if added ~= "-" and added ~= "nil" then tally("buff event added list " .. added) end
    local mine = false
    if removed == "table" and seen[n] then
        for _, x in ipairs(info.removedAuraInstanceIDs) do if not hidden(x) and x == seen[n] then mine = true end end
    end
    if mine then tally("buff event: Righteous Fury removed"); note("%s: buff event says Righteous Fury went", n) end
    if InCombatLockdown() then note("%s: buff event · info %s · removed %s · added %s", n, i, removed, added) end
end)
-- every 2 s while it runs: ask each paladin, and give each one a game's list (out of combat)
function probeTick()
    if not probe then return end
    for unit in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        if class == "PALADIN" then
            local n = unitName(unit)
            if n then probe.names[n] = true end
            -- (lists only out of combat: the game may refuse new ones in a fight)
            if not InCombatLockdown() then watchList(unit) end
            ask(unit)
        end
    end
end
ns.On("PLAYER_REGEN_DISABLED", function() note("fight starts") end)
ns.On("PLAYER_REGEN_ENABLED", function() note("fight over") end)
