-- Raid analysis, the recording half. It is part of the main addon (no switch):
-- every raider records, the results are only shown to officers and the raid
-- lead (module folder LiebeGruesse_Analysis).
--
-- Each raider's client notes only itself – nothing of other players is read:
--   before the pull (out of combat, in a raid, at most every 2 s): own flask,
--     elixirs, food, raid buffs, scrolls, alcohol and camp buffs (own auras), weapon oil or stone, potions and other
--     consumables in the bags, on-use trinkets
--   in the boss fight: one counter per own cast (spell id) and the own death –
--     no reads, no frames updated, no messages
--   after the fight (out of combat): potions used = bags before − after, the
--     uses of trinkets and own cooldowns against how often they were possible;
--     the own gear with its enchants; one message to the group (kind "RAP")
local _, ns = ...
local RA = {}
ns.RaidAnalysis = RA
local Names = ns.Names

RA.GRACE = 20        -- a cooldown counts as possible once more only with 20 s of the fight left
RA.MIN_CD = 60       -- shorter cooldowns are rotation, not cooldown management
-- the damage cooldowns of WoW: Forever that are scored (talents included);
-- other own cooldowns only show. Rage of the Farseer is the enhancement
-- shaman's haste, Lightning Mastery the elemental one's, Shadowfiend the
-- shadow priest's.
RA.DPS_CDS = {
    [12328] = true, [1719] = true,                    -- Death Wish, Recklessness
    [13750] = true, [13877] = true, [14177] = true,   -- Adrenaline Rush, Blade Flurry, Cold Blood
    [12042] = true, [11129] = true, [12043] = true,   -- Arcane Power, Combustion, Presence of Mind
    [3045] = true, [19574] = true,                    -- Rapid Fire, Bestial Wrath
    [425336] = true, [16166] = true,                  -- Rage of the Farseer, Lightning Mastery
    [401977] = true, [14751] = true,                  -- Shadowfiend, Inner Focus
    [18288] = true, [1310994] = true,                 -- Amplify Curse, Swift Judgement
}
-- racials with a damage bonus (not in the cooldown list): Blood Fury, Berserking
RA.RACIALS = {
    { ids = { 20572, 24571 }, cd = 120 },
    { ids = { 20554, 26296, 26297 }, cd = 180 },
}

---------------------------------------------------------------------------
-- Consumables: what an aura is (the ready check uses this, too)
---------------------------------------------------------------------------
-- titans, distilled wisdom, supreme power, chromatic resistance, petrification;
-- WoW: Forever natural accuracy, aggression, precision, swiftness (ids from wowhead/forever, 12-16;
-- the swiftness buff is named "Flask of Natural Accuracy" in the game data)
local FLASK_IDS = { [17626] = true, [17627] = true, [17628] = true, [17629] = true, [17624] = true,
    [1293740] = true, [1293741] = true, [1293742] = true, [1293743] = true }
local ELIXIR_IDS = {
    [11405] = true, [17538] = true, [17539] = true, [11474] = true, [26276] = true, [21920] = true, [11334] = true,
    [3593] = true, [11348] = true, [24361] = true, [24363] = true, [16323] = true, [16329] = true, [17038] = true,
    [24382] = true, [25804] = true, [11390] = true, [11396] = true, [3166] = true, [7844] = true, [17535] = true,
    [10668] = true, [10692] = true, [10693] = true, [10669] = true, [15233] = true, [16321] = true, [16322] = true,
    [16325] = true, [16326] = true, [16327] = true,
    [11371] = true, [1310077] = true,                 -- Gift of Arthas; Elixir of Holy Power (Forever: own id)
    -- WoW: Forever elixirs: cunning, phalanx, greater cleric's, greater fortitude, wicked regeneration,
    -- owl, sages, greater mageblood, nature power, greater spirit, whale, ferocity, grizzly
    [1250918] = true, [1250920] = true, [1250926] = true, [1250931] = true, [1250932] = true,
    [1250940] = true, [1250941] = true, [1250948] = true, [1250972] = true, [1250979] = true,
    [1250981] = true, [1250985] = true, [1250986] = true,
    [1250928] = true, [1250944] = true,               -- elixir of fortitude, lesser mageblood (forever.warcraftlogs, 12-19)
    [1250925] = true, [1245249] = true,               -- cleric's elixir, elixir of minor force (Forever ids)
    [3223] = true, [27652] = true,                    -- troll's blood, elixir of resistance
    [10667] = true, [10671] = true, [10672] = true, [10690] = true,   -- rage of ages; second auras of boar, scorpok, infallible mind
    -- low-level ones and the ranks between (RaidAnalysisData.lua says which count half)
    [2367] = true, [2374] = true, [2378] = true, [3219] = true, [3222] = true, [3220] = true, [3160] = true,
    [3164] = true, [673] = true, [8212] = true, [11328] = true, [11349] = true, [17537] = true, [27653] = true,
    [1245244] = true, [1250922] = true, [1250924] = true, [1250942] = true, [1250971] = true, [1250974] = true,
    [1250976] = true, [1250978] = true, [1250984] = true, [1250988] = true, [1250989] = true,
    [22789] = true, [20875] = true, [25037] = true, [25722] = true,   -- gordok green grog, rumsey rums
    [22790] = true,                                   -- kreeg's stout beatdown (like rumsey rum)
}
-- named "elixir", but no raid elixir: Noggenfogger (its three forms)
local NOT_ELIXIR = { [16591] = true, [16593] = true, [16595] = true }
RA.NOT_ELIXIR = NOT_ELIXIR
local NOT_ELIXIR_WORDS = { "noggenfogger" }
local FOOD_IDS = { [19705] = true, [19706] = true, [19708] = true, [19709] = true, [19710] = true, [19711] = true,
    [24799] = true, [25661] = true, [18192] = true, [18193] = true, [18194] = true, [18222] = true, [22730] = true,
    [25694] = true, [25941] = true, [24870] = true,
    -- WoW: Forever "Well Fed" (forever.warcraftlogs, 12-19)
    [1248406] = true, [1248420] = true, [1248421] = true, [1248422] = true,
    [1249519] = true, [1249520] = true, [1249523] = true, [1249926] = true, [1249927] = true,
    [15852] = true,                                   -- dragonbreath chili
    [27720] = true, [27721] = true, [27722] = true, [27723] = true, [29332] = true, [29333] = true }  -- sweets, festival food
-- WoW: Forever gives everybody "Well Fed XP Boost" (1243969) – that is no food
local NOT_FOOD = { [1243969] = true }
local NOT_FOOD_WORDS = { "xp", "erfahrung" }
-- the buffs of the flasks are named without "Flask" (Distilled Wisdom …); WoW: Forever
-- adds four natural flasks
local FLASK_WORDS = { "flask", "fläschchen", "distilled wisdom", "supreme power", "chromatic resistance",
    "petrification", "natural accuracy", "natural aggression", "natural precision", "natural swiftness" }
local ELIXIR_WORDS = { "elixir", "elixier", "juju", "firewater", "feuerwasser", "zanza", "rumsey" }
local FOOD_WORDS = { "well fed", "satt", "gut gesättigt" }

local function has(name, words)
    if type(name) ~= "string" then return false end
    local lower = name:lower()
    for _, w in ipairs(words) do if lower:find(w, 1, true) then return true end end
    return false
end

-- "flask" | "elixir" | "food" | nil for an aura { id, name }
function RA.AuraKind(a)
    if (a.id and FLASK_IDS[a.id]) or has(a.name, FLASK_WORDS) then return "flask" end
    if (a.id and NOT_ELIXIR[a.id]) or has(a.name, NOT_ELIXIR_WORDS) then return nil end
    if (a.id and ELIXIR_IDS[a.id]) or has(a.name, ELIXIR_WORDS) then return "elixir" end
    if (a.id and NOT_FOOD[a.id]) or has(a.name, NOT_FOOD_WORDS) then return nil end
    if (a.id and FOOD_IDS[a.id]) or has(a.name, FOOD_WORDS) then return "food" end
end
-- the same for a stored value (a spell id, or the name when the id was hidden)
function RA.KindOf(v)
    if type(v) == "number" then
        local name = ns.Call(C_Spell and C_Spell.GetSpellName or GetSpellInfo, v)
        return RA.AuraKind({ id = v, name = type(name) == "string" and name or nil })
    end
    return RA.AuraKind({ name = v })
end

-- helpful auras of a unit: { name, id, icon, exp } (hidden values come back as nil),
-- and whether the list is whole: false when the game refused or hid a part of it –
-- a buff that is not in such a list is unknown, not missing
function RA.Auras(unit)
    local list, whole = {}, true
    for i = 1, 40 do
        local name, id, icon, exp
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok or ns.IsSecret(a) then whole = false; break end
            if type(a) ~= "table" then break end
            name, id, icon, exp = a.name, a.spellId, a.icon, a.expirationTime
        elseif UnitBuff then
            local r = { pcall(UnitBuff, unit, i) }
            if not r[1] then whole = false; break end
            if not r[2] then break end
            name, id, icon, exp = r[2], r[11], r[3], r[7]
        else
            whole = false
            break
        end
        if ns.IsSecret(name) or type(name) ~= "string" then name = nil end
        if not ns.Num(id) then id = nil end
        if not ns.Num(exp) then exp = nil end
        if name or id then list[#list + 1] = { name = name, id = id, icon = icon, exp = exp } else whole = false end
    end
    return list, whole
end

-- weapon enchant id of a stone or oil → its item (for name and icon)
RA.WEAPON_ITEMS = {
    [40] = 2862, [13] = 2863, [14] = 2871, [483] = 7964, [1643] = 12404,      -- sharpening stones: rough … dense
    [2506] = 18262, [2684] = 23122,                                           -- elemental, consecrated sharpening stone
    [19] = 3239, [20] = 3240, [21] = 3241, [484] = 7965, [1703] = 12643,      -- weightstones: rough … dense
    [2623] = 20744, [2626] = 20746, [2627] = 20750, [2628] = 20749, [2685] = 23123, -- wizard oils: minor … blessed
    [2624] = 20745, [2625] = 20747, [2629] = 20748,                           -- mana oils: minor, lesser, brilliant
    [25] = 3824, [26] = 3829,                                                 -- shadow oil, frost oil
    [1803] = 1254, [1823] = 13699, [1824] = 13700, [1825] = 13701,            -- firestones: lesser … major
    [8059] = 5522, [8060] = 13602, [8061] = 13603,                            -- spellstones: normal, greater, major
    -- mage scrolls: lesser flame, frost, baleflame, spark, accuracy, balefrost, flame,
    -- manablade, greater flame, greater frost, precision
    [8700] = 274947, [8709] = 277485, [8706] = 277487, [8707] = 277489, [8711] = 277494, [8714] = 277496,
    [8713] = 277497, [8715] = 277498, [8716] = 277500, [8717] = 277501, [8718] = 277502,
}
-- shamans (weapon imbues) and rogues (poisons) have own weapon buffs – in WoW:
-- Forever they take stones and oils on top, so these count for them as for
-- everyone; an imbue or a poison alone is no stone (missing)
local OWN_WEAPON_BUFFS = { SHAMAN = true, ROGUE = true }
RA.OWN_WEAPON_BUFFS = OWN_WEAPON_BUFFS

-- A rogue's poison or a shaman's imbue and a stone or oil on the same weapon:
-- the game names only one enchant id (forever.warcraftlogs 12-19: a rogue with
-- elemental stones and a shaman with shadow oil came out "none"). Their tooltip
-- shows every temporary enchant as a line with the time left ("… (29 min)"):
-- a line named like a stone or oil is that item; two such lines are a poison or
-- imbue with something on top (counted, shown without a name).
local STONE_WORDS = { "sharpened", "weighted", "critical +", "geschärft", "beschwert", "kritisch +" }
local itemNames   -- [lower item name] = item id (in the client's language)
local function stoneNames()
    if itemNames then return itemNames end
    local names, all = {}, true
    for _, item in pairs(RA.WEAPON_ITEMS) do
        local n = ns.Call(C_Item and C_Item.GetItemNameByID or GetItemInfo, item)
        if type(n) == "string" and n ~= "" then names[n:lower()] = item else all = false end
    end
    if all then itemNames = names end   -- (not cached yet: asked again next time)
    return names
end
local scanTip
-- what the tooltip of the weapon in slot 16/17 says: a stone/oil item id, 1 (an
-- unknown one on top of the class's own), 0 (nothing besides the own) or nil
function RA.WeaponTooltipStone(slot)
    if not CreateFrame or not UIParent then return nil end
    scanTip = scanTip or CreateFrame("GameTooltip", "LGWeaponStoneScan", nil, "GameTooltipTemplate")
    scanTip:SetOwner(UIParent, "ANCHOR_NONE"); scanTip:ClearLines()
    if not scanTip:SetInventoryItem("player", slot) then scanTip:Hide(); return nil end
    local names, timed, found = stoneNames(), 0, nil
    for k = 2, scanTip:NumLines() do
        local fs = _G["LGWeaponStoneScanTextLeft" .. k]
        local t = fs and fs:GetText()
        if type(t) == "string" and not ns.IsSecret(t) and t:find("%(%d+ [mMsShH]") then
            timed = timed + 1
            local name = t:gsub("%s*%(%d+ [^)]*%)%s*$", ""):lower()
            if names[name] then found = names[name]
            elseif not found and has(name, STONE_WORDS) then found = 1 end
        end
    end
    scanTip:Hide()
    if found then return found end
    return timed >= 2 and 1 or 0
end

-- consumables used in a fight, counted in the bags before and after
RA.USED_ITEMS = {
    13444, 13443, 6149, 3827,                 -- mana potions: major, superior, greater, normal
    13446, 3928, 1710, 929,                   -- healing potions: major, superior, greater, healing
    18253,                                    -- major rejuvenation potion
    12662, 20520,                             -- demonic rune, dark rune
    13442, 5633, 5631,                        -- mighty, great, normal rage potion
    5634, 20008, 3387, 9030, 2459, 13455,     -- free action, living action, limited invulnerability, restorative, swiftness, greater stoneshield
    13457, 13456, 13458, 13459, 13461, 6049,  -- greater fire, frost, nature, shadow, arcane protection; fire protection
    9421, 19012, 19013, 5510, 19010, 19011,   -- healthstones: major, greater
    11951, 11952,                             -- whipper root tuber, night dragon's breath
    10646, 18641, 15993,                      -- goblin sapper charge, dense dynamite, thorium grenade
    7676, 9036,                               -- thistle tea, magic resistance potion
    250934, 250935, 250937,                   -- WoW: Forever spellblasting potions: normal, greater, major
    13180, 16005, 19440,                      -- stratholme holy water, dark iron bomb, powerful anti-venom
    -- WoW: Forever: major discolored healing, major frenzy, dragonfire, elemental purging,
    -- beast slaying potion, potent anti-venom (item ids from warcraft.wiki.gg, 12-19)
    241650, 250943, 250953, 250954, 250955, 255715,
    260814, 9224,                             -- SAF-T clever dynamite, potion of demon slaying (Forever name; wowhead, 12-19)
    -- game data 12-29 (the low-level ranks are left out)
    250946, 250947, 250948, 250949,           -- mender's potions: normal, greater, superior, major
    250940, 250941, 250942, 250936,           -- frenzy: normal, greater, superior; superior spellblasting
    250951, 274935, 14894,                    -- caustic smog potion, tessa's tonic, lily root
    17348, 17349, 17351, 17352, 18839, 18841, -- healing and mana draughts, combat healing and mana potion
    282011, 282013,                           -- restored healing, restored mana potion
    13460, 6048, 6050, 6051, 6052, 4623, 9144, -- holy protection (greater), shadow, frost, holy, nature; lesser stoneshield; wildvine
    5513, 8007, 8008,                         -- mana gems: jade, citrine, ruby
    5509, 19008, 19009,                       -- healthstones: normal
    15723, 17747, 1322, 8956,                 -- tea with sugar, razorlash root, fishliver oil, oil of immolation
    -- bombs: solid dynamite, mithril frag, hi-explosive, the big one, big iron, ez-thro II, M73 frag, SAF-T
    -- and tru-trigger, ez-thro grenades, explosive runeshard, cryoblast scrolls, holy hand grenade, anthion's water
    10507, 10514, 10562, 10586, 4394, 18588, 10830, 260798, 260805, 260809,
    260803, 260816, 260817, 276145, 217495, 277499, 284868, 22151,
}

---------------------------------------------------------------------------
-- Own state before the pull
---------------------------------------------------------------------------
local function myClass() local _, c = ns.Call(UnitClass, "player"); return c end

local function itemCount(id)
    local n = ns.Call(C_Item and C_Item.GetItemCount or GetItemCount, id)
    return ns.Num(n) and n or 0
end

local function weaponState()
    local hasMH, _, _, mhId, hasOH, _, _, ohId = ns.Call(GetWeaponEnchantInfo)
    if hasMH == nil then return nil end
    local own = OWN_WEAPON_BUFFS[myClass() or ""]
    local function one(on, id, slot)
        if not on then return 0 end
        local item = ns.Num(id) and RA.WEAPON_ITEMS[id]
        if item then return item end
        -- something else on the weapon: a stone or oil the table does not know
        -- (counts, shown without a name) – or a shaman's imbue, a rogue's poison:
        -- then the tooltip tells whether a stone or oil is on top
        if not own then return 1 end
        return RA.WeaponTooltipStone(slot) or 0
    end
    local w = one(hasMH, mhId, 16)
    local hasOffhand = ns.Call(GetInventoryItemID, "player", 17)
    local wo = hasOffhand and ns.Call(IsDualWielding) and one(hasOH, ohId, 17) or nil
    return w, wo
end

-- the first id of a racial this character knows
local function racial(e)
    for _, id in ipairs(e.ids) do
        if (C_SpellBook and ns.Call(C_SpellBook.IsSpellKnown, id) == true) or ns.Call(IsPlayerSpell, id) == true
            or ns.Call(IsSpellKnown, id) == true then return id end
    end
end
-- racials: when a running cooldown ends (used before the pull)
local function racials()
    local out = {}
    for _, e in ipairs(RA.RACIALS) do
        local id = racial(e)
        if id then
            local t = { id = id, ids = e.ids, cd = e.cd }
            local start, duration
            if C_Spell and C_Spell.GetSpellCooldown then
                local info = ns.Call(C_Spell.GetSpellCooldown, id)
                if type(info) == "table" and not ns.IsSecret(info) then start, duration = info.startTime, info.duration end
            else start, duration = ns.Call(GetSpellCooldown, id) end
            if ns.Num(start) and ns.Num(duration) and duration > 20 and start > 0 then t.exp = start + duration end
            out[#out + 1] = t
        end
    end
    return out
end

local TRINKET_SLOTS = { 13, 14 }
-- on-use trinkets with their cooldown: the item's own spell cooldown (the game
-- knows it before the first use) and when a running cooldown ends (used before the pull)
local function trinkets()
    local out = {}
    for _, slot in ipairs(TRINKET_SLOTS) do
        local item = ns.Call(GetInventoryItemID, "player", slot)
        if ns.Num(item) then
            local _, spell = ns.Call(C_Item and C_Item.GetItemSpell or GetItemSpell, item)
            if ns.Num(spell) then
                local t = { item = item, spell = spell, slot = slot }
                local base = GetSpellBaseCooldown and ns.Call(GetSpellBaseCooldown, spell)
                if ns.Num(base) and base >= RA.MIN_CD * 1000 then t.cd = math.floor(base / 1000 + 0.5) end
                local start, duration = ns.Call(GetInventoryItemCooldown, "player", slot)
                if ns.Num(duration) and duration > 20 and ns.Num(start) and start > 0 then
                    t.exp = start + duration
                    -- (under a minute: only the lock the other trinket put on both)
                    if duration >= RA.MIN_CD then t.cd = t.cd or math.floor(duration + 0.5) end
                end
                out[#out + 1] = t
            end
        end
    end
    return out
end

local snap      -- the last state read out of combat
function RA.ReadSnapshot()
    if ns.InCombat() then return end
    local auras, whole = RA.Auras("player")
    if not whole and snap then return end   -- (hidden at the pull: the last good state stays)
    local s = { at = GetTime(), fx = {}, bags = {}, ex = {} }
    local buffs = {}
    for _, a in ipairs(auras) do
        local buff = a.id and RA.BUFF_KEY[a.id]
        if buff then buffs[buff] = true end
        local kind = RA.AuraKind(a)
        if a.id and RA.EXTRA[a.id] then s.ex[#s.ex + 1] = a.id
        elseif kind == "flask" or kind == "elixir" then s.fx[#s.fx + 1] = a.id or a.name
        elseif kind == "food" then s.food = a.id or a.name or 1 end
    end
    s.b = ""
    for _, b in ipairs(RA.RAID_BUFFS) do if buffs[b.key] then s.b = s.b .. b.key end end
    s.w, s.wo = weaponState()
    for _, id in ipairs(RA.USED_ITEMS) do
        local n = itemCount(id)
        if n > 0 then s.bags[id] = n end
    end
    s.trinkets = trinkets()
    s.racials = racials()
    snap = s
    return s
end
function RA.Snapshot() return snap end

-- a raid group counts everywhere but in a dungeon or battleground: a raid group
-- in Blackrock Spire is no raid (raids and world bosses are)
function RA.Active()
    if not IsInRaid() then return false end
    return ns.Call(IsInInstance) ~= true or ns.RaidInstance()
end

-- out of combat in a raid: read again on changes, at most every 2 s (throttle)
local readPending = false
local function readSoon()
    if readPending or not RA.Active() or ns.InCombat() then return end
    readPending = true
    ns.After(2, function() readPending = false; RA.ReadSnapshot() end)
end
RA.ReadSoon = readSoon

local watch = CreateFrame("Frame")
RA.watchFrame = watch
local watching = false
local function updateWatch()
    local want = RA.Active()
    if want == watching then return end
    watching = want
    if want then
        if watch.RegisterUnitEvent then watch:RegisterUnitEvent("UNIT_AURA", "player")
        else watch:RegisterEvent("UNIT_AURA") end
        watch:RegisterEvent("BAG_UPDATE_DELAYED")
        watch:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        if watch.RegisterUnitEvent then watch:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player") end
        readSoon()
    else
        watch:UnregisterAllEvents()
        snap = nil
    end
end
watch:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" and unit ~= "player" then return end
    readSoon()
end)
ns.On("GROUP_ROSTER_UPDATE", function() ns.Debounce("ra-watch", 1, updateWatch) end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(3, function() updateWatch(); readSoon() end) end)
ns.On("READY_CHECK", function() if RA.Active() then ns.After(0.5, RA.ReadSnapshot) end end)
ns.On("PLAYER_REGEN_ENABLED", function() if RA.Active() then readSoon() end end)

---------------------------------------------------------------------------
-- The own role: what the group says, else the talents, else damage
---------------------------------------------------------------------------
function RA.OwnRole()
    local r = UnitGroupRolesAssigned and ns.Call(UnitGroupRolesAssigned, "player")
    if r == "TANK" then return "t" elseif r == "HEALER" then return "h" elseif r == "DAMAGER" then return "d" end
    local t = ns.Presets and ns.Presets.TalentRole and ns.Presets.TalentRole()
    if t == "tank" then return "t" elseif t == "healer" then return "h" end
    return "d"
end

---------------------------------------------------------------------------
-- The fight
---------------------------------------------------------------------------
local fight
local fights = 0      -- pulls of this session (is a later one running?)
local castFrame = CreateFrame("Frame")
RA.castFrame = castFrame
castFrame:SetScript("OnEvent", function(_, event, unit, _, spellID)
    local f = fight
    if not f then return end
    if event == "PLAYER_DEAD" then
        if not f.dead then f.dead = GetTime() - f.t0 end
        return
    end
    if unit ~= "player" or ns.IsSecret(spellID) or type(spellID) ~= "number" then return end
    f.casts[spellID] = (f.casts[spellID] or 0) + 1
end)

-- how often a cooldown could be used: ready after readyIn seconds, again
-- every cd seconds, the last chance needs GRACE seconds of the fight left
function RA.Possible(len, cd, readyIn)
    if not ns.Num(cd) or cd <= 0 then return 0 end
    local avail = len - (readyIn or 0)
    if avail < RA.GRACE then return 0 end
    return 1 + math.floor((avail - RA.GRACE) / cd)
end

ns.On("ENCOUNTER_START", function(_, encounterID, name)
    if not RA.Active() or ns.IsSecret(encounterID) then return end
    -- (nothing read before the pull, e.g. a /reload in the fight: flask, food and weapon unknown)
    local base = snap or { fx = {}, bags = {}, trinkets = {}, unknown = true }
    fights = fights + 1
    fight = { e = encounterID, n = (type(name) == "string" and not ns.IsSecret(name)) and name or nil,
        at = ns.Now(), t0 = GetTime(), base = base, casts = {}, cdLeft = {}, no = fights }
    -- own cooldowns still running at the pull: from the cooldown tracking's own
    -- record (taken at each cast), not read from the game
    local me = ns.Cooldowns and ns.Cooldowns.members[Names.Me() or ""]
    for id, cd in pairs(me and me.cds or {}) do
        local left = (cd.expires or 0) - fight.t0
        if left > 1 then fight.cdLeft[id] = left end
    end
    if castFrame.RegisterUnitEvent then castFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    else castFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end
    castFrame:RegisterEvent("PLAYER_DEAD")
end)

local function trinketCooldowns()
    local c = ns.Database.Char()
    c.trinketCd = type(c.trinketCd) == "table" and c.trinketCd or {}
    return c.trinketCd
end

-- after the fight: what each trinket's cooldown really is (read out of combat)
local function learnTrinkets(list)
    local known = trinketCooldowns()
    for i, t in ipairs(list) do
        local start, duration = ns.Call(GetInventoryItemCooldown, "player", t.slot or TRINKET_SLOTS[i])
        if ns.Num(duration) and duration >= RA.MIN_CD and ns.Num(start) and start > 0 then known[t.item] = math.floor(duration + 0.5) end
    end
end

-- the record of one fight (also used by the test)
function RA.Build(f, len, kill)
    local base = f.base
    local r = { v = 1, e = f.e, n = f.n, at = f.at, l = math.floor(len + 0.5), ok = kill and 1 or 0,
        c = myClass(), r = RA.OwnRole(), fx = base.fx, fd = base.food, w = base.w, wo = base.wo,
        p = {}, t = {}, cd = {}, ci = {} }
    if not base.unknown then r.b, r.ex = base.b, base.ex end   -- raid buffs at the pull (letters, see RAID_BUFFS), extras
    if f.dead then r.d = math.floor(f.dead + 0.5) end
    if base.unknown then r.x = 1 end
    for id, n in pairs(base.bags or {}) do
        local now = f.bagsAfter and (f.bagsAfter[id] or 0) or itemCount(id)
        if now < n then r.p[id] = n - now end
    end
    local known = trinketCooldowns()
    for _, t in ipairs(base.trinkets or {}) do
        local uses = f.casts[t.spell] or 0
        -- cooldown: from the game data, else as read after an earlier fight (under a
        -- minute was the lock both trinkets share), else the item's own, else 2 min;
        -- a trinket used before the pull is ready only later
        local learned = known[t.item]
        if learned and learned < RA.MIN_CD then learned = nil end
        local cd = RA.TRINKET_CD[t.item] or learned or t.cd or 120
        local readyIn = (t.exp and f.t0) and math.max(0, t.exp - f.t0) or 0
        r.t[#r.t + 1] = { t.item, uses, math.max(uses, RA.Possible(len, cd, readyIn)) }
    end
    -- own cooldowns: offensive ones count for damage dealers (uses / possible),
    -- the others only show (situational: not scored)
    local Spells = ns.CooldownSpells
    if Spells then
        local used = {}
        for id, n in pairs(f.casts) do
            local tid = Spells.Resolve(id)
            if tid then used[tid] = (used[tid] or 0) + n end
        end
        local class = myClass()
        local me = ns.Cooldowns and ns.Cooldowns.members[Names.Me() or ""]
        for _, spell in ipairs(Spells.list) do
            local id = spell.id
            if spell.class == class then
                local cd = Spells.OwnCooldown and Spells.OwnCooldown(spell) or spell.cd
                -- the spell book as it is now (talents: not every rogue has Cold Blood);
                -- the tracker's list also keeps spells cast before a respec
                local knows = used[id]
                if not knows and ns.Cooldowns and ns.Cooldowns.KnownSpell then knows = ns.Cooldowns.KnownSpell(spell)
                elseif not knows then knows = me and me.known[id] end
                if RA.DPS_CDS[id] and knows and ns.Num(cd) and cd >= RA.MIN_CD then
                    r.cd[#r.cd + 1] = { id, used[id] or 0, RA.Possible(len, cd, f.cdLeft[id]) }
                elseif used[id] and spell.cat ~= "interrupt" and spell.cat ~= "cc" then
                    r.ci[#r.ci + 1] = { id, used[id] }
                end
            end
        end
    end
    for _, t in ipairs(base.racials or {}) do
        local uses = 0
        for _, id in ipairs(t.ids) do uses = uses + (f.casts[id] or 0) end
        local readyIn = (t.exp and f.t0) and math.max(0, t.exp - f.t0) or 0
        r.cd[#r.cd + 1] = { t.id, uses, math.max(uses, RA.Possible(len, t.cd, readyIn)) }
    end
    return r
end

-- the own gear as text "slot:item:enchant,…" (read after the fight, out of combat)
function RA.GearText()
    local out = {}
    for _, slot in ipairs(ns.Items.SLOTS) do
        local link = ns.Call(GetInventoryItemLink, "player", slot.id)
        local id, enchant
        if type(link) == "string" and not ns.IsSecret(link) then id, enchant = link:match("item:(%d+):?(%d*)") end
        if id then out[#out + 1] = ("%d:%s:%s"):format(slot.id, id, enchant ~= "" and enchant or "0") end
    end
    return #out > 0 and table.concat(out, ",") or nil
end

-- the consumables in the bags right now; nil when the game does not tell all of them
local function bagsNow()
    local out = {}
    for _, id in ipairs(RA.USED_ITEMS) do
        local n = ns.Call(C_Item and C_Item.GetItemCount or GetItemCount, id)
        if not ns.Num(n) then return nil end
        if n > 0 then out[id] = n end
    end
    return out
end

local GEAR_AGAIN = 900
local sentGear, sentGearAt = nil, 0
local function finish(f, len, kill)
    -- no later pull yet: the bags as they are now (else as they were at the end of this fight)
    if f.no == fights then f.bagsAfter = nil end
    learnTrinkets(f.base.trinkets or {})
    local r = RA.Build(f, len, kill)
    -- the gear goes along when it changed, and again after a while (an officer may have
    -- come later): most messages stay as small as they were
    local g = RA.GearText()
    if g and (g ~= sentGear or GetTime() - sentGearAt > GEAR_AGAIN) then
        r.g, sentGear, sentGearAt = g, g, GetTime()
    end
    RA.last = r
    -- spread over a few seconds: twenty raiders do not send in the same moment
    ns.After(0.5 + math.random() * 3, function()
        if IsInRaid() then ns.Comm.Send("RAP", r, "GROUP", { priority = "bulk", loopback = true }) end
    end)
    RA.ReadSoon()
end

ns.On("ENCOUNTER_END", function(_, encounterID, _, _, _, success)
    local f = fight
    if not f or ns.IsSecret(encounterID) or encounterID ~= f.e then return end
    castFrame:UnregisterAllEvents()
    local len = GetTime() - f.t0
    local kill = (not ns.IsSecret(success)) and success == 1
    fight = nil
    f.bagsAfter = bagsNow()
    -- the next boss pulled before the state was read again: its bags start here
    if f.bagsAfter and snap and snap == f.base then
        local s = {}
        for k, v in pairs(snap) do s[k] = v end
        s.bags = f.bagsAfter
        snap = s
    end
    -- the bags are counted once the fight is over (potions taken at the very end count);
    -- every fight waits on its own: the next pull does not throw this one away
    ns.AfterCombat("ra-finish-" .. f.no, function() finish(f, len, kill) end)
end)
-- left the raid in the fight: nothing is sent
ns.On("GROUP_LEFT", function() fight = nil; castFrame:UnregisterAllEvents() end)
