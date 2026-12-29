-- /lg test meter: what the game's own damage meter tells an addon – in a fight and
-- 0, 1, 3 and 6 seconds after it. Works on a training dummy. Only reads (the meter
-- is never reset), nothing is stored or sent; the report opens in a window to copy.
local _, ns = ...

local M = {}
ns.MeterTest = M

local TYPES = { "DamageDone", "HealingDone", "DamageTaken", "AvoidableDamageTaken", "Interrupts", "Dispels", "Deaths" }
local AFTER = { 0, 1, 3, 6 }     -- seconds after the fight
local MAX_FIGHTS = 3             -- then the report opens by itself

local lines, armed, fights, run = nil, false, 0, 0

local function add(text) lines[#lines + 1] = text end
local function show(v)
    if ns.IsSecret(v) then return "HIDDEN" end
    if v == nil then return "nil" end
    if type(v) == "number" and v ~= math.floor(v) then return ("%.1f"):format(v) end
    if type(v) == "table" then return "table" end
    return tostring(v)
end
-- fn(...) without hiding errors or hidden values
local function call(name, ...)
    local fn = C_DamageMeter and C_DamageMeter[name]
    if type(fn) ~= "function" then return false, "missing" end
    return pcall(fn, ...)
end
local function fields(t)
    if ns.IsSecret(t) then return "HIDDEN" end
    if type(t) ~= "table" then return show(t) end
    local out = {}
    pcall(function()
        for k, v in pairs(t) do out[#out + 1] = (ns.IsSecret(k) and "HIDDEN" or tostring(k)) .. "=" .. show(v) end
    end)
    table.sort(out)
    return table.concat(out, " ")
end
local function count(t)
    if ns.IsSecret(t) then return "HIDDEN" end
    return type(t) == "table" and tostring(#t) or show(t)
end

local function snapshot(when)
    add("")
    add(("== fight %d, %s · in combat: %s"):format(fights, when, tostring(InCombatLockdown() and true or false)))
    local ok, list = call("GetAvailableCombatSessions")
    add("sessions: " .. (ok and count(list) or ("error " .. show(list))))
    if ok and type(list) == "table" and not ns.IsSecret(list) and #list > 0 then add("  newest: " .. fields(list[#list])) end
    local cur = Enum and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current
    local dok, dur = call("GetSessionDurationSeconds", cur)
    add("duration: " .. (dok and show(dur) or ("error " .. show(dur))))
    for _, name in ipairs(TYPES) do
        local id = Enum and Enum.DamageMeterType and Enum.DamageMeterType[name]
        if id == nil then add(name .. ": no such type")
        else
            local sok, s = call("GetCombatSessionFromType", cur, id)
            if not sok then add(name .. ": error " .. show(s))
            elseif type(s) ~= "table" or ns.IsSecret(s) then add(name .. ": " .. show(s))
            else
                local src = s.combatSources
                add(("%s: total %s · sources %s"):format(name, show(s.totalAmount), count(src)))
                if type(src) == "table" and not ns.IsSecret(src) then
                    for i = 1, math.min(3, #src) do
                        add("  " .. fields(src[i]))
                    end
                    -- the spells of the first one (own spells, avoidable damage by spell)
                    local one = src[1]
                    if type(one) == "table" and not ns.IsSecret(one) then
                        local pok, d = call("GetCombatSessionSourceFromType", cur, id, one.sourceGUID, one.sourceCreatureID)
                        local spells = pok and type(d) == "table" and not ns.IsSecret(d) and d.combatSpells
                        if type(spells) == "table" and not ns.IsSecret(spells) then
                            add(("  spells of the first: %d · %s"):format(#spells, spells[1] and fields(spells[1]) or "none"))
                        else add("  spells of the first: " .. (pok and fields(d) or ("error " .. show(d)))) end
                    end
                end
            end
        end
    end
end

function M.Active() return armed end

function M.Stop()
    if not armed then return end
    armed = false
    run = run + 1
    if fights == 0 then add("") add("no fight while the test ran") end
    ns.Share.ShowText("Damage meter report", "Select all, copy and send it – nothing was changed or sent.", table.concat(lines, "\n"))
end

function M.Start()
    armed, fights, lines = true, 0, {}
    run = run + 1
    local _, build, _, toc = GetBuildInfo()
    add(("Damage meter report · build %s · %s"):format(show(build), show(toc)))
    add("C_DamageMeter: " .. (C_DamageMeter and "there" or "missing") .. " · types: " .. (Enum and Enum.DamageMeterType and "there" or "missing"))
    local _, on = pcall(function() return GetCVar and GetCVar("damageMeterEnabled") end)
    add("own window of the game (damageMeterEnabled): " .. show(on))
    if C_DamageMeter then
        local names = {}
        for k, v in pairs(C_DamageMeter) do if type(v) == "function" then names[#names + 1] = k end end
        table.sort(names)
        add("functions: " .. table.concat(names, " "))
        local aok, avail, why = call("IsDamageMeterAvailable")
        add("available: " .. show(aok and avail or avail) .. (why and (" · " .. show(why)) or ""))
    end
    if not C_DamageMeter then M.Stop(); return end
    ns.Print(ns.L.METER_TEST_ON:format(MAX_FIGHTS))
end

local function soon(sec, no, fn)
    local mine = run
    ns.After(sec, function() if armed and run == mine and fights == no then fn() end end)
end
ns.On("PLAYER_REGEN_DISABLED", function()
    if not armed then return end
    fights = fights + 1
    local no = fights
    soon(4, no, function() if InCombatLockdown() then snapshot("4 s into the fight") end end)
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if not armed or fights == 0 then return end
    local no = fights
    for _, sec in ipairs(AFTER) do soon(sec, no, function()
        if not InCombatLockdown() then snapshot(sec .. " s after the fight") end
    end) end
    if no >= MAX_FIGHTS then soon(AFTER[#AFTER] + 0.5, no, M.Stop)
    else soon(AFTER[#AFTER] + 0.5, no, function() ns.Print(ns.L.METER_TEST_FIGHT:format(no)) end) end
end)
ns.On("ENCOUNTER_START", function(_, id, name) if armed then add(""); add(("boss fight starts: %s (%s)"):format(show(name), show(id))) end end)
ns.On("ENCOUNTER_END", function(_, _, name) if armed then add(""); add("boss fight ends: " .. show(name)) end end)
