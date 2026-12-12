-- Visibility per element: where each element on the screen shows – alone, in a
-- party, in a raid – and when: always, only in combat or only out of combat.
--
-- Elements placed with Movers.Anchor/Attach get a "gate": an invisible frame
-- over the whole screen that their frames sit in. The game itself shows and
-- hides the gate by macro conditions (state driver), so it works in combat and
-- for protected frames too, and the element keeps its own show/hide logic.
-- Cooldown displays already have these switches (whenSolo / whenParty /
-- whenRaid / combat): the table here writes those.
--
-- In unlock mode every gate is open (everything can be placed).
-- Ids: a mover key ("qolMana") or "cd:<display key>" ("cd:raid").
-- Stored: settings().visibility[key] = { solo, party, raid, combat, preset }
-- (no entry: everywhere, always). preset = set by a role preset (the dot on
-- the page); a value changed by hand drops it and later presets leave it.
local _, ns = ...
local L = ns.L

local V = {}
ns.Visibility = V

-- elements that are not worth a switch (pop-ups and test helpers)
V.SKIP = { testPopup = true, lcPopup = true, bugButton = true, toasts = true }
-- the heading an element is listed under (Profiles & Presets › Visibility)
local GROUP_OF = {
    cdBuffs = "cooldowns",
    qolMana = "qol", qolTexts = "qol", qolDebuffs = "qol", qolTTK = "qol", qolRF = "qol", qolItems = "qol",
    qolItemsCD = "qol", qolLava = "qol",
    blessingsBar = "raid", blessOverview = "raid", raidMenu = "raid", lcBar = "raid", tradeTimers = "raid",
    runTimer = "raid", quickBar = "other", notifyBell = "other",
}
V.GROUPS = { "cooldowns", "qol", "raid", "other" }

local function store()
    local s = ns.Database.Settings()
    if type(s.visibility) ~= "table" then s.visibility = {} end
    return s.visibility
end
V.Store = store

local function cdKey(id) return type(id) == "string" and id:match("^cd:(.+)$") end
local function cdDisplay(key)
    if ns.CooldownBars and ns.CooldownBars.Display then return ns.CooldownBars.Display(key) end
    local cd = ns.Database.Settings().cd
    return cd and cd.displays and cd.displays[key]
end
local COMBAT = { any = true, combat = true, nocombat = true }

-- solo, party, raid, combat ("any" | "combat" | "nocombat"), preset
function V.Get(id)
    local key = cdKey(id)
    if key then
        local d = cdDisplay(key)
        if not d then return true, true, true, "any", false end
        return d.whenSolo and true or false, d.whenParty and true or false, d.whenRaid and true or false,
            COMBAT[d.combat or "any"] and (d.combat or "any") or "any", d.visPreset == true
    end
    local e = store()[id]
    if type(e) ~= "table" then return true, true, true, "any", false end
    return e.solo ~= false, e.party ~= false, e.raid ~= false, COMBAT[e.combat or "any"] and (e.combat or "any") or "any", e.preset == true
end

-- chosen by hand (a preset leaves it as it is)
function V.Own(id)
    local key = cdKey(id)
    if key then
        local d = cdDisplay(key)
        if not d or d.visPreset then return false end
        if d.visUser then return true end
        -- (a cooldown display set up on the cooldowns page before: its own switches count as chosen)
        local B = ns.CooldownBars
        if not (B and B.DefaultOf) then return false end
        for _, f in ipairs({ "whenSolo", "whenParty", "whenRaid", "combat" }) do
            local dv = B.DefaultOf(key, f)
            if dv == nil and f == "combat" then dv = "any" end
            local v = d[f]
            if v == nil and f == "combat" then v = "any" end
            if dv ~= nil and v ~= nil and v ~= dv then return true end
        end
        return false
    end
    local e = store()[id]
    return type(e) == "table" and e.preset ~= true
end

local CD_FIELD = { solo = "whenSolo", party = "whenParty", raid = "whenRaid", combat = "combat" }

-- set one switch; byPreset: from a role preset (keeps the dot)
function V.Set(id, field, value, byPreset)
    if field == "combat" and not COMBAT[value or ""] then value = "any" end
    local key = cdKey(id)
    if key then
        local d = cdDisplay(key)
        if not d then return end
        d[CD_FIELD[field]] = value
        d.visPreset = byPreset and true or nil
        d.visUser = (not byPreset) and true or nil
        if ns.CooldownBars and ns.CooldownBars.Layout then ns.Safe(ns.CooldownBars.Layout) end
        return
    end
    local all = store()
    local e = all[id]
    if type(e) ~= "table" then e = { solo = true, party = true, raid = true, combat = "any" }; all[id] = e end
    e[field] = value
    e.preset = byPreset and true or nil
    if not e.preset and e.solo ~= false and e.party ~= false and e.raid ~= false and (e.combat or "any") == "any" then
        all[id] = nil   -- (back to everywhere, always: nothing to keep)
    end
    V.Apply(id)
end

-- everything at once (a preset, "Show everything always")
function V.SetAll(id, solo, party, raid, combat, byPreset)
    local key = cdKey(id)
    if key then
        local d = cdDisplay(key)
        if not d then return end
        d.whenSolo, d.whenParty, d.whenRaid, d.combat = solo and true or false, party and true or false, raid and true or false, combat or "any"
        d.visPreset = byPreset and true or nil
        d.visUser = (not byPreset) and true or nil
        if ns.CooldownBars and ns.CooldownBars.Layout then ns.Safe(ns.CooldownBars.Layout) end
        return
    end
    local all = store()
    if not byPreset and solo and party and raid and (combat or "any") == "any" then
        all[id] = nil
    else
        all[id] = { solo = solo and true or false, party = party and true or false, raid = raid and true or false,
            combat = combat or "any", preset = byPreset and true or nil }
    end
    V.Apply(id)
end

---------------------------------------------------------------------------
-- The gates
---------------------------------------------------------------------------
local gates = {}
V.gates = gates

-- the macro condition for the state driver (nil: always shown)
function V.Condition(solo, party, raid, combat)
    local c = (combat == "combat" and "combat") or (combat == "nocombat" and "nocombat") or nil
    local groups
    if solo and party and raid then groups = { false }
    elseif not (solo or party or raid) then return "hide"
    elseif party and raid then groups = { "group" }
    elseif solo and party then groups = { "nogroup:raid" }
    else
        groups = {}
        if solo then groups[#groups + 1] = "nogroup" end
        if party then groups[#groups + 1] = "group,nogroup:raid" end
        if raid then groups[#groups + 1] = "group:raid" end
    end
    if not c and groups[1] == false then return nil end
    local out = {}
    for _, g in ipairs(groups) do
        local parts = {}
        if g then parts[#parts + 1] = g end
        if c then parts[#parts + 1] = c end
        out[#out + 1] = "[" .. table.concat(parts, ",") .. "] show"
    end
    out[#out + 1] = "hide"
    return table.concat(out, "; ")
end

local function gateFor(key)
    local g = gates[key]
    if g then return g end
    g = CreateFrame("Frame", "LiebeGruesseVis_" .. key, UIParent, "SecureHandlerStateTemplate")
    g:SetAllPoints(UIParent)
    g:EnableMouse(false)
    gates[key] = g
    return g
end

function V.Apply(key)
    if cdKey(key) then return end
    local g = gates[key]
    if not g then return end
    if InCombatLockdown() then
        ns.AfterCombat("lg-visibility", V.ApplyAll)
        return
    end
    local cond = nil
    if not (ns.Movers and ns.Movers.active) then cond = V.Condition(V.Get(key)) end
    if g.lgCond == cond then return end
    g.lgCond = cond
    if cond then
        RegisterStateDriver(g, "visibility", cond)
    else
        UnregisterStateDriver(g, "visibility")
        g:Show()
    end
end
function V.ApplyAll()
    for key in pairs(gates) do V.Apply(key) end
end

-- Movers.Attach hands every element frame over: it moves into its gate
-- (same screen, same scale; strata and level stay as the element set them)
function V.Adopt(key, frame)
    if V.SKIP[key] or not frame or not frame.SetParent then return end
    if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
        ns.AfterCombat("lg-vis-adopt-" .. key .. tostring(frame), function() V.Adopt(key, frame) end)
        return
    end
    local g = gateFor(key)
    if frame:GetParent() == g then return end
    local strata, level = frame:GetFrameStrata(), frame:GetFrameLevel()
    frame:SetParent(g)
    if strata then frame:SetFrameStrata(strata) end
    if level then frame:SetFrameLevel(level) end
    V.Apply(key)
end

-- unlock mode opens every gate, the end of it closes them again
ns.On("LG_MOVERS", function() V.ApplyAll() end)
ns.On("LG_LAYOUT", function() V.ApplyAll() end)

---------------------------------------------------------------------------
-- The elements (for the table and the presets)
---------------------------------------------------------------------------
-- { id, name, group } in list order: movable elements, then the cooldown displays
function V.Elements()
    local out = {}
    local byGroup = {}
    for _, g in ipairs(V.GROUPS) do byGroup[g] = {} end
    -- cooldown displays first (they lead the cooldowns group)
    local cd = ns.Database.Settings().cd
    if cd and type(cd.displays) == "table" and ns.Database.ModuleLoaded and ns.Database.ModuleLoaded("cooldowns") then
        local keys = (ns.CooldownBars and ns.CooldownBars.Keys) and ns.CooldownBars.Keys() or {}
        for _, k in ipairs(keys) do
            local d = cd.displays[k]
            if type(d) == "table" and d.enabled ~= false and not d.attach then
                table.insert(byGroup.cooldowns, { id = "cd:" .. k, name = d.name or k, group = "cooldowns" })
            end
        end
    end
    for _, a in ipairs(ns.Movers and ns.Movers.AnchorList and ns.Movers.AnchorList() or {}) do
        if not V.SKIP[a.key] then
            local g = GROUP_OF[a.key] or "other"
            table.insert(byGroup[g], { id = a.key, name = a.label or a.key, group = g })
        end
    end
    for _, g in ipairs(V.GROUPS) do for _, e in ipairs(byGroup[g]) do out[#out + 1] = e end end
    return out
end

-- the entries of an element's menu in unlock mode (Movers.MenuEntries)
function V.MenuEntries(id)
    local solo, party, raid, combat = V.Get(id)
    local function flip(field, now) return function() V.Set(id, field, not now) end end
    local function pick(v) return function() V.Set(id, "combat", v) end end
    return {
        { divider = true },
        { title = L.VIS_SHOW_IN },
        { text = L.VIS_SOLO, checked = solo, func = flip("solo", solo) },
        { text = L.VIS_GROUP, checked = party, func = flip("party", party) },
        { text = L.VIS_RAID, checked = raid, func = flip("raid", raid) },
        { title = L.VIS_WHEN },
        { text = L.VIS_ALWAYS, checked = combat == "any", func = pick("any") },
        { text = L.VIS_COMBAT, checked = combat == "combat", func = pick("combat") },
        { text = L.VIS_NOCOMBAT, checked = combat == "nocombat", func = pick("nocombat") },
    }
end
