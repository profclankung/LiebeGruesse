-- Buff scan for the consumables tracker of the community page: at ready checks
-- it reads flasks, elixirs and food of the group (silently, outside of combat).
local _, ns = ...
local RaidCheck = ns.NewModule("raidcheck")
ns.RaidCheck = RaidCheck
local Names = ns.Names

-- what an aura is (flask, elixir, food) and the aura read: the raid analysis of
-- the main addon keeps both
local RA = ns.RaidAnalysis
RaidCheck.Auras = RA.Auras
local auras = RA.Auras
RaidCheck.Kind = RA.AuraKind

-- { flask = name|nil, elixirs = { names }, food = bool, scanned = bool }
function RaidCheck.ScanUnit(unit)
    local out = { elixirs = {}, food = false, scanned = false }
    if not UnitExists(unit) or ns.Call(UnitIsConnected, unit) == false then return out end
    out.scanned = true
    for _, a in ipairs(auras(unit)) do
        local kind = RaidCheck.Kind(a)
        if kind == "flask" then
            out.flask = a.name or tostring(a.id)
        elseif kind == "elixir" then
            out.elixirs[#out.elixirs + 1] = a.name or tostring(a.id)
        elseif kind == "food" then
            out.food = true
        end
    end
    return out
end

function RaidCheck.Scan()
    if InCombatLockdown() then return {} end
    local rows = {}
    for unit, key, name in ns.GroupUnits() do
        local scan = RaidCheck.ScanUnit(unit)
        rows[#rows + 1] = { key = key, name = name, flask = scan.flask, elixirs = scan.elixirs, food = scan.food, scanned = scan.scanned }
    end
    return rows
end

ns.On("READY_CHECK", function()
    if not IsInRaid() or ns.Database.Settings().modules.community == false then return end
    ns.After(1.5, function()
        if ns.Community then ns.Community.RecordConsumables(RaidCheck.Scan()) end
    end)
end)
