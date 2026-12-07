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
    for unit in ns.GroupUnits() do
        local n = unitName(unit)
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

-- in combat a short or empty buff list proves nothing about other players
local function restricted(unit)
    if plain(ns.Call(UnitIsUnit, unit, "player")) then return false end
    if InCombatLockdown() then return true end
    if plain(ns.Call(UnitAffectingCombat, "player")) or plain(ns.Call(UnitAffectingCombat, unit)) then return true end
    return false
end

-- true: has it | false: has not | nil: the game won't say
function RF.HasRF(unit)
    local set = buffNames()
    local n = unitName(unit)
    local limited = restricted(unit)
    -- seen before: the aura id still answers (its fields hidden) while it is up
    if limited and n and seen[n] and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, seen[n])
        if ok then
            if hidden(a) or a ~= nil then return true end
            seen[n] = nil
            return false
        end
    end
    local function found(a)
        local inst = a and plain(a.auraInstanceID)
        if n and inst then seen[n] = inst end
        return true
    end
    local getBuff = C_UnitAuras and C_UnitAuras.GetBuffDataByIndex
    if getBuff then
        local complete = true
        for i = 1, 40 do
            local ok, a = pcall(getBuff, unit, i)
            if not ok or hidden(a) then complete = false; break end
            if a == nil then break end
            local okF, name, id = pcall(function() return plain(a.name), plain(a.spellId) end)
            if not okF or type(name) ~= "string" then complete = false; break end
            if set[name:lower()] then
                if id then learned[id] = true end
                return found(a)
            end
        end
        if complete and not limited then return false end
    elseif UnitBuff then
        local complete = true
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
        if complete and not limited then return false end
    end
    local unknown = limited
    if C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID then
        local list = {}
        for _, id in ipairs(RF_IDS) do list[#list + 1] = id end
        for id in pairs(learned) do list[#list + 1] = id end
        for _, id in ipairs(list) do
            local ok, a = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, id)
            if not ok or hidden(a) then unknown = true
            elseif a ~= nil then return found(a) end
        end
    end
    if unknown then return nil end
    return false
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
    if type(added) == "table" and not hidden(added) then
        local set = buffNames()
        for _, a in ipairs(added) do
            if not hidden(a) then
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
            local has = RF.HasRF(unit)
            if has == nil then has = known[n] end   -- hidden: keep what we knew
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
