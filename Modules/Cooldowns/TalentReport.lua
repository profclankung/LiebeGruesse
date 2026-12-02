-- /lg test talents: what the game's talent and cooldown APIs return on this
-- character, raw and unchanged – to check whether talents can be read by spell
-- id before the cooldown tracker relies on it. Nothing is changed or sent.
-- Every value is printed as the game returned it: <secret> for hidden values,
-- <error: …> when the call failed, nil when nothing came back.
local _, ns = ...
local Spells = ns.CooldownSpells

local Report = {}
ns.TalentReport = Report

local function show(v)
    if ns.IsSecret(v) then return "<secret>" end
    if type(v) == "string" then return ("%q"):format(v) end
    return tostring(v)
end

-- calls fn and returns all results as one printable string, plus the raw results
local function call(fn, ...)
    if type(fn) ~= "function" then return "<missing>", {} end
    local r = { pcall(fn, ...) }
    if not r[1] then return "<error: " .. tostring(r[2]) .. ">", {} end
    local out, raw = {}, {}
    for i = 2, table.maxn(r) do out[#out + 1] = show(r[i]); raw[#raw + 1] = r[i] end
    if #out == 0 then return "nil", raw end
    return table.concat(out, ", "), raw
end

local function plain(v) return v ~= nil and not ns.IsSecret(v) end
local function field(t, k)
    if not plain(t) or type(t) ~= "table" then return nil end
    local ok, v = pcall(function() return t[k] end)
    if ok then return v end
end

-- English talent names the tracker's table uses (to mark matching rows)
local function wantedNames()
    local names = {}
    for id, t in pairs(Spells.TALENTS or {}) do
        names[t[1]] = names[t[1]] or {}
        table.insert(names[t[1]], id)
    end
    return names
end

function Report.Build()
    local lines = {}
    local function add(fmt, ...) lines[#lines + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
    local summary = {}
    local wanted = wantedNames()

    -- who and where
    local _, class = ns.Call(UnitClass, "player")
    add("Liebe Gruesse %s – talent API report", tostring(ns.version))
    add("client: %s", (call(GetBuildInfo)))
    add("locale: %s  class: %s  level: %s", tostring(GetLocale and GetLocale()), tostring(class), (call(UnitLevel, "player")))
    add("")

    -- which functions exist
    add("== API functions")
    local apis = {
        { "C_ClassTalents.GetActiveConfigID", C_ClassTalents and C_ClassTalents.GetActiveConfigID },
        { "C_Traits.GetConfigInfo", C_Traits and C_Traits.GetConfigInfo },
        { "C_Traits.GetTreeNodes", C_Traits and C_Traits.GetTreeNodes },
        { "C_Traits.GetNodeInfo", C_Traits and C_Traits.GetNodeInfo },
        { "C_Traits.GetEntryInfo", C_Traits and C_Traits.GetEntryInfo },
        { "C_Traits.GetDefinitionInfo", C_Traits and C_Traits.GetDefinitionInfo },
        { "GetNumTalentTabs", GetNumTalentTabs },
        { "GetNumTalents", GetNumTalents },
        { "GetTalentInfo", GetTalentInfo },
        { "GetSpellBaseCooldown", GetSpellBaseCooldown },
        { "C_Spell.GetSpellCooldown", C_Spell and C_Spell.GetSpellCooldown },
        { "GetSpellCooldown", GetSpellCooldown },
    }
    for _, a in ipairs(apis) do add("%s: %s", a[1], type(a[2]) == "function" and "yes" or "MISSING") end
    add("")

    -- C_Traits: the whole tree with every node, bought or not
    add("== C_Traits tree")
    local traitNodes, traitBought, traitSpells, traitSecret = 0, 0, 0, 0
    local configText, configRaw = call(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    local configID = configRaw[1]
    add("active config id: %s", configText)
    if plain(configID) and type(configID) == "number" then
        local infoText, infoRaw = call(C_Traits.GetConfigInfo, configID)
        local info = infoRaw[1]
        local treeIDs = field(info, "treeIDs")
        add("config info: %s  treeIDs: %s", infoText, plain(treeIDs) and type(treeIDs) == "table" and table.concat((function()
            local t = {} for i, v in ipairs(treeIDs) do t[i] = show(v) end return t end)(), ",") or show(treeIDs))
        local treeID = plain(treeIDs) and type(treeIDs) == "table" and treeIDs[1]
        if plain(treeID) and treeID then
            local nodesText, nodesRaw = call(C_Traits.GetTreeNodes, treeID)
            local nodes = nodesRaw[1]
            if plain(nodes) and type(nodes) == "table" then
                add("nodes in tree %s: %d", show(treeID), #nodes)
                add("node | bought/max | entry | definition | talent spell id | name")
                for _, nodeID in ipairs(nodes) do
                    traitNodes = traitNodes + 1
                    local _, nodeRaw = call(C_Traits.GetNodeInfo, configID, nodeID)
                    local node = nodeRaw[1]
                    local bought, maxRanks = field(node, "ranksPurchased"), field(node, "maxRanks")
                    if plain(bought) and type(bought) == "number" and bought > 0 then traitBought = traitBought + 1 end
                    local entryIDs = field(node, "entryIDs")
                    if not (plain(entryIDs) and type(entryIDs) == "table") then entryIDs = { field(field(node, "activeEntry"), "entryID") } end
                    for _, entryID in ipairs(entryIDs) do
                        local _, entryRaw = call(C_Traits.GetEntryInfo, configID, entryID)
                        local defID = field(entryRaw[1], "definitionID")
                        local spellID, name
                        if plain(defID) and defID then
                            local _, defRaw = call(C_Traits.GetDefinitionInfo, defID)
                            spellID = field(defRaw[1], "spellID")
                            if plain(spellID) and spellID then
                                traitSpells = traitSpells + 1
                                local _, nameRaw = call(C_Spell and C_Spell.GetSpellName or GetSpellInfo, spellID)
                                name = plain(nameRaw[1]) and type(nameRaw[1]) == "string" and nameRaw[1] or nil
                            elseif ns.IsSecret(spellID) then
                                traitSecret = traitSecret + 1
                            end
                        end
                        local mark = ""
                        for wantedName, ids in pairs(wanted) do
                            if name and name:find(wantedName, 1, true) then mark = "   <- tracker table: " .. wantedName .. " (spells " .. table.concat(ids, ",") .. ")" end
                        end
                        add("%s | %s/%s | %s | %s | %s | %s%s", show(nodeID), show(bought), show(maxRanks), show(entryID), show(defID),
                            show(spellID), name or "?", mark)
                    end
                end
            else
                add("GetTreeNodes: %s", nodesText)
            end
        end
    end
    add("")
    summary[#summary + 1] = ("C_Traits: %d nodes, %d bought, %d talent spell ids readable, %d hidden"):format(traitNodes, traitBought, traitSpells, traitSecret)

    -- classic talent API: every return value, in case one of them is a spell id
    add("== GetTalentInfo (all return values)")
    local classicCount = 0
    local tabs = tonumber((call(GetNumTalentTabs))) or 0
    for tab = 1, tabs do
        local n = tonumber((call(GetNumTalents, tab))) or 0
        for i = 1, n do
            classicCount = classicCount + 1
            local text, raw = call(GetTalentInfo, tab, i)
            local name = plain(raw[1]) and type(raw[1]) == "string" and raw[1] or ""
            local mark = wanted[name] and ("   <- tracker table (spells " .. table.concat(wanted[name], ",") .. ")") or ""
            add("tab %d #%d: %s%s", tab, i, text, mark)
        end
    end
    if classicCount == 0 then add("no talents returned") end
    add("")
    summary[#summary + 1] = ("GetTalentInfo: %d talents"):format(classicCount)

    -- the tracked cooldowns of this class: what the game says about their cooldown
    add("== tracked spells of your class")
    add("spell id | name | known | GetSpellBaseCooldown | current cooldown | learned | tracker uses")
    local baseReadable = 0
    for _, spell in ipairs(Spells.list) do
        if spell.class == class then
            local known = (call(IsPlayerSpell, spell.id))
            local baseText, baseRaw = call(GetSpellBaseCooldown, spell.id)
            if plain(baseRaw[1]) and type(baseRaw[1]) == "number" then baseReadable = baseReadable + 1 end
            local cdText = C_Spell and C_Spell.GetSpellCooldown and (function()
                local _, r = call(C_Spell.GetSpellCooldown, spell.id)
                return ("start %s, duration %s"):format(show(field(r[1], "startTime")), show(field(r[1], "duration")))
            end)() or (call(GetSpellCooldown, spell.id))
            local learned = ns.db and ns.Database.Char().cdLearned and ns.Database.Char().cdLearned[spell.id]
            add("%d | %s | %s | %s | %s | %s | %s", spell.id, Spells.Name(spell), known, baseText, cdText,
                tostring(learned), tostring(Spells.OwnCooldown(spell)))
        end
    end
    summary[#summary + 1] = ("GetSpellBaseCooldown readable for %d spells"):format(baseReadable)

    table.insert(lines, 5, "summary: " .. table.concat(summary, " · "))
    table.insert(lines, 6, "")
    return table.concat(lines, "\n"), summary
end

function Report.Show()
    local text, summary = Report.Build()
    for _, s in ipairs(summary) do ns.Print(s) end
    if ns.Share and ns.Share.ShowText then
        ns.Share.ShowText("Talent API report", "Select all, copy and send it – nothing was changed or sent.", text)
    else
        for line in text:gmatch("[^\n]+") do ns.Print(line) end
    end
end
