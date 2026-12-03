-- /lg test spellids: walks the game's spell data (id 1 … MAX_ID, a slice per
-- frame, so the game keeps running) and finds every spell id whose name is
-- one of the tracked cooldowns and active buffs. On WoW: Forever a buff or a
-- talent often has its own id besides the classic one; the game's aura lists
-- in combat only find a buff by its exact id. Found ids go straight into
-- the active buffs (learned buff ids) and into a window to copy – sent to the
-- addon author they become built-in defaults. Nothing is sent by itself.
local _, ns = ...
local L = ns.L

local Scan = {}
ns.SpellScan = Scan

local MAX_ID, PER_FRAME = 1500000, 12000
local runner

local function nameOf(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and type(n) == "string" and n ~= "" then return n end
        return nil
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
end

-- name -> { id = tracked id, buff = true when it is an active buff, kind }
function Scan.Targets()
    local t = {}
    local Spells, Buffs = ns.CooldownSpells, ns.CooldownBuffs
    for _, spell in ipairs(Spells and Spells.list or {}) do
        local n = Spells.Name(spell)
        if n then t[n] = t[n] or { id = spell.id, kind = "cooldown" } end
    end
    for _, b in ipairs(Buffs and Buffs.List() or {}) do
        local n = Buffs.Name(b.id)
        if n and n:sub(1, 1) ~= "#" then
            t[n] = t[n] or { id = b.id, kind = "buff" }
            t[n].buff = b.id
        end
    end
    -- reminders: class buffs (by name, they have many ranks)
    if ns.Reminders and ns.Reminders.ScanNames then
        for n, id in pairs(ns.Reminders.ScanNames()) do t[n] = t[n] or { id = id, kind = "reminder" } end
    end
    return t
end

function Scan.Running() return runner ~= nil end

-- results: { [name] = { id = tracked, ids = { found ids } } }
local state
function Scan.Step()
    local st = state
    if not st then return end
    local stop = math.min(st.maxId, st.id + PER_FRAME - 1)
    local targets, found = st.targets, st.found
    for i = st.id, stop do
        local n = nameOf(i)
        if n then
            local t = targets[n]
            if t then
                local f = found[n]
                if not f then f = { id = t.id, buff = t.buff, kind = t.kind, ids = {} }; found[n] = f end
                f.ids[#f.ids + 1] = i
            end
        end
    end
    st.id = stop + 1
    if st.id / st.maxId >= st.nextNote and st.id <= st.maxId then
        ns.Print(L.SPELLSCAN_PROGRESS:format(math.floor(st.id / st.maxId * 100)))
        st.nextNote = st.nextNote + 0.25
    end
    if st.id > st.maxId then
        if runner then runner:SetScript("OnUpdate", nil) end
        runner, state = nil, nil
        Scan.Finish(found)
        if st.done then st.done(found) end
    end
end

function Scan.Start(maxId, done)
    if runner then return false end
    state = { targets = Scan.Targets(), found = {}, id = 1, maxId = maxId or MAX_ID, nextNote = 0.25, done = done }
    runner = CreateFrame("Frame")
    ns.Print(L.SPELLSCAN_STARTED)
    runner:SetScript("OnUpdate", Scan.Step)
    return true
end

-- learned buff ids for the active buffs, and the report window
function Scan.Finish(found)
    local Buffs = ns.CooldownBuffs
    local learned = 0
    if Buffs and ns.db then
        local al = Buffs.Settings().aliases
        for _, f in pairs(found) do
            if f.buff then
                for _, i in ipairs(f.ids) do
                    if i ~= f.buff and al[i] ~= f.buff and not (Buffs.builtinAlias and Buffs.builtinAlias[i]) then al[i] = f.buff; learned = learned + 1 end
                end
            end
        end
        if learned > 0 and Buffs.Native and Buffs.Native.FilterChanged then Buffs.Native.FilterChanged(); Buffs.Refresh() end
    end
    ns.Print(L.SPELLSCAN_DONE:format(learned))
    local names = {}
    for n in pairs(found) do names[#names + 1] = n end
    table.sort(names)
    local lines = { ("-- spell ids by name, client %s, %s"):format(tostring((ns.Call(GetBuildInfo))), tostring(GetLocale and GetLocale())) }
    for _, n in ipairs(names) do
        local f = found[n]
        local extra = {}
        for _, i in ipairs(f.ids) do if i ~= f.id then extra[#extra + 1] = tostring(i) end end
        lines[#lines + 1] = ("[%d] = { %s }, -- %s (%s)"):format(f.id, #extra > 0 and table.concat(extra, ", ") or "", n, f.kind)
    end
    Scan.report = table.concat(lines, "\n")
    if ns.Share and ns.Share.ShowText then ns.Share.ShowText(L.SPELLSCAN_TITLE, L.SPELLSCAN_HINT, Scan.report) end
end
