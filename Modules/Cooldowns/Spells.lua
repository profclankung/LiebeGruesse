-- Tracked cooldowns (World of Warcraft: Forever spell ids and base cooldowns;
-- checked 2026-12-03 against the game data azeroth.wiki lists for Forever).
-- group: default bar group ("raid", "kick" or "off"); the player can change it.
local _, ns = ...
local Spells = {}
ns.CooldownSpells = Spells

Spells.CATEGORIES = { "util", "immune", "external", "tank", "raid", "defensive", "offensive", "cc", "interrupt" }

-- { id, class, cooldown (s), category, default group, English fallback name }
local LIST = {
    -- Utility
    { 20707, "WARLOCK", 1800, "util", "raid", "Soulstone Resurrection" },
    { 6346, "PRIEST", 180, "util", "raid", "Fear Ward" },
    { 633, "PALADIN", 1200, "util", "raid", "Lay on Hands" },
    { 19752, "PALADIN", 3600, "util", "raid", "Divine Intervention" },
    -- Immunities
    { 11958, "MAGE", 300, "immune", "raid", "Ice Block" },
    { 642, "PALADIN", 300, "immune", "raid", "Divine Shield" },
    { 1044, "PALADIN", 20, "immune", "raid", "Blessing of Freedom" },
    { 1022, "PALADIN", 300, "immune", "raid", "Blessing of Protection" },
    -- Externals
    { 29166, "DRUID", 360, "external", "raid", "Innervate" },
    { 16190, "SHAMAN", 300, "external", "raid", "Mana Tide Totem" },
    { 10060, "PRIEST", 180, "external", "raid", "Power Infusion" },
    -- Tank cooldowns
    { 871, "WARRIOR", 900, "tank", "raid", "Shield Wall" },
    { 12975, "WARRIOR", 180, "tank", "raid", "Last Stand" },
    { 22812, "DRUID", 60, "tank", "raid", "Barkskin" },
    { 22842, "DRUID", 180, "tank", "raid", "Frenzied Regeneration" },
    { 6940, "PALADIN", 30, "tank", "raid", "Blessing of Sacrifice" },
    { 1311015, "PALADIN", 300, "tank", "raid", "Templar's Bulwark" },
    { 5209, "DRUID", 600, "tank", "off", "Challenging Roar" },
    { 1161, "WARRIOR", 600, "tank", "off", "Challenging Shout" },
    -- Raid cooldowns
    { 20484, "DRUID", 1800, "raid", "raid", "Rebirth" },
    { 740, "DRUID", 300, "raid", "raid", "Tranquility" },
    -- Interrupts
    { 1766, "ROGUE", 10, "interrupt", "kick", "Kick" },
    { 6552, "WARRIOR", 10, "interrupt", "kick", "Pummel" },
    { 72, "WARRIOR", 12, "interrupt", "kick", "Shield Bash" },
    { 2139, "MAGE", 30, "interrupt", "kick", "Counterspell" },
    { 15487, "PRIEST", 45, "interrupt", "kick", "Silence" },
    { 8042, "SHAMAN", 6, "interrupt", "kick", "Earth Shock" },
    -- Personal defensives
    { 19263, "HUNTER", 300, "defensive", "off", "Deterrence" },
    { 5384, "HUNTER", 30, "defensive", "off", "Feign Death" },
    { 11426, "MAGE", 30, "defensive", "off", "Ice Barrier" },
    { 13908, "PRIEST", 600, "defensive", "off", "Desperate Prayer" },
    { 5277, "ROGUE", 300, "defensive", "off", "Evasion" },
    { 1856, "ROGUE", 300, "defensive", "off", "Vanish" },
    { 20230, "WARRIOR", 900, "defensive", "off", "Retaliation" },
    -- Offensive
    { 17116, "DRUID", 180, "offensive", "off", "Nature's Swiftness" },
    { 3045, "HUNTER", 300, "offensive", "off", "Rapid Fire" },
    { 19574, "HUNTER", 120, "offensive", "off", "Bestial Wrath" },
    { 12042, "MAGE", 180, "offensive", "off", "Arcane Power" },
    { 11129, "MAGE", 180, "offensive", "off", "Combustion" },
    { 12043, "MAGE", 180, "offensive", "off", "Presence of Mind" },
    { 1310994, "PALADIN", 60, "offensive", "off", "Swift Judgement" },
    { 14751, "PRIEST", 180, "offensive", "off", "Inner Focus" },
    { 13750, "ROGUE", 300, "offensive", "off", "Adrenaline Rush" },
    { 13877, "ROGUE", 120, "offensive", "off", "Blade Flurry" },
    { 14177, "ROGUE", 180, "offensive", "off", "Cold Blood" },
    { 401977, "PRIEST", 300, "offensive", "off", "Shadowfiend" },
    { 16188, "SHAMAN", 180, "offensive", "off", "Nature's Swiftness" },
    { 16166, "SHAMAN", 180, "offensive", "off", "Elemental Mastery" },
    { 425336, "SHAMAN", 180, "offensive", "off", "Rage of the Farseer" },
    { 18288, "WARLOCK", 180, "offensive", "off", "Amplify Curse" },
    { 17877, "WARLOCK", 15, "offensive", "off", "Shadowburn" },
    { 17962, "WARLOCK", 10, "offensive", "off", "Conflagrate" },
    { 1719, "WARRIOR", 1800, "offensive", "off", "Recklessness" },
    { 12328, "WARRIOR", 180, "offensive", "off", "Death Wish" },
    -- Utility (more)
    { 12472, "MAGE", 600, "util", "off", "Cold Snap" },
    { 12051, "MAGE", 480, "util", "off", "Evocation" },
    { 1277370, "PRIEST", 600, "util", "off", "Divine Grace" },
    { 1277462, "PRIEST", 600, "util", "off", "Contingency Plan" },
    { 1277326, "PRIEST", 600, "util", "off", "Dark Sacrifice" },
    { 2983, "ROGUE", 300, "util", "off", "Sprint" },
    { 14185, "ROGUE", 600, "util", "off", "Preparation" },
    { 8177, "SHAMAN", 15, "util", "off", "Grounding Totem" },
    { 437009, "SHAMAN", 30, "util", "off", "Totemic Call" },
    { 18708, "WARLOCK", 300, "util", "off", "Fel Domination" },
    -- Crowd control
    { 5211, "DRUID", 60, "cc", "off", "Bash" },
    { 19577, "HUNTER", 60, "cc", "off", "Intimidation" },
    { 1499, "HUNTER", 30, "cc", "off", "Freezing Trap" },
    { 13809, "HUNTER", 30, "cc", "off", "Frost Trap" },
    { 122, "MAGE", 25, "cc", "off", "Frost Nova" },
    { 853, "PALADIN", 60, "cc", "off", "Hammer of Justice" },
    { 8122, "PRIEST", 30, "cc", "off", "Psychic Scream" },
    { 1277455, "PRIEST", 120, "cc", "off", "Confounding Flash" },
    { 2094, "ROGUE", 300, "cc", "off", "Blind" },
    { 408, "ROGUE", 20, "cc", "off", "Kidney Shot" },
    { 6789, "WARLOCK", 120, "cc", "off", "Death Coil" },
    { 5484, "WARLOCK", 40, "cc", "off", "Howl of Terror" },
    { 5246, "WARRIOR", 180, "cc", "off", "Intimidating Shout" },
    -- Added for the display templates. Group "none": not placed in any built-in
    -- display by default (taunts every few seconds would flood the group icons).
    { 1238122, "DRUID", 15, "interrupt", "kick", "Feral Charge" },   -- (WoW: Forever id; classic 16979 is not used there)
    { 355, "WARRIOR", 8, "tank", "none", "Taunt" },
    { 694, "WARRIOR", 120, "tank", "none", "Mocking Blow" },
    { 6795, "DRUID", 8, "tank", "none", "Growl" },
    { 20216, "PALADIN", 120, "util", "none", "Divine Favor" },
    { 20608, "SHAMAN", 3600, "util", "none", "Reincarnation" },
    { 498, "PALADIN", 300, "defensive", "off", "Divine Protection" },
}

-- Talents that shorten a cooldown in WoW Forever:
-- [spell id] = { talent name (English), cooldown at rank 1, rank 2, ... }
-- Only used for our own casts while the game hides the real cooldown; other
-- players' addons send their exact value.
local TALENTS = {
    [122] = { "Improved Frost Nova", 23, 21 },
    [498] = { "Sacred Duty", 270, 240 },
    [642] = { "Sacred Duty", 270, 240 },
    [740] = { "Improved Tranquility", 210, 120 },
    [853] = { "Improved Hammer of Justice", 55, 50, 45 },
    [871] = { "Improved Shield Wall", 570, 240 },
    [1022] = { "Guardian's Favor", 240, 180 },
    [1311015] = { "Sacred Duty", 270, 240 },
    [1499] = { "Survivalist's Discipline", 24, 18 },
    [13809] = { "Survivalist's Discipline", 24, 18 },
    [19263] = { "Survivalist's Discipline", 240, 180 },
    [1856] = { "Elusiveness", 255, 210 },
    [2094] = { "Elusiveness", 255, 210 },
    [2983] = { "Endurance", 210, 120 },
    [5277] = { "Endurance", 210, 120 },
    [3045] = { "Rapid Killing", 240, 180 },
    [5211] = { "Brutal Impact", 45, 30 },
    [8042] = { "Reverberation", 5.8, 5.6, 5.4, 5.2, 5 },
    [8122] = { "Improved Psychic Scream", 28, 26 },
    [8177] = { "Guardian Totems", 14, 13 },
}
Spells.TALENTS = TALENTS
-- the talents' spell ids on WoW: Forever (found by id first, so every client
-- language works; the name stays as the fallback). Values above and ids
-- checked 2026-12-03 against the game data azeroth.wiki lists for Forever.
local TALENT_IDS = {
    ["Improved Frost Nova"] = 11165, ["Sacred Duty"] = 1224697, ["Improved Tranquility"] = 17123,
    ["Improved Hammer of Justice"] = 20487, ["Improved Shield Wall"] = 12312, ["Guardian's Favor"] = 20174,
    ["Survivalist's Discipline"] = 1310496, ["Elusiveness"] = 13981, ["Endurance"] = 13742, ["Rapid Killing"] = 415405,
    ["Brutal Impact"] = 16940, ["Reverberation"] = 16040, ["Improved Psychic Scream"] = 15392, ["Guardian Totems"] = 16258,
}
Spells.TALENT_IDS = TALENT_IDS

Spells.list = {}
Spells.byId = {}
Spells.byName = {}
Spells.builtin = {}

local DEFAULT_COLUMN = { util = 1, immune = 2, external = 3, tank = 4, raid = 5 }
local CLASS_COLUMN = { WARRIOR = 1, PALADIN = 2, DRUID = 3, PRIEST = 4, SHAMAN = 5, MAGE = 6, WARLOCK = 7, ROGUE = 8, HUNTER = 9 }
Spells.CLASS_COLUMN = CLASS_COLUMN

-- Default layout of the three built-in displays (1.5: the layout of the addon's
-- author): [spell] = { raid / kick / party = { column, row [, hidden] } }, and who
-- a spell shows for when that is not everybody (tank / healer / damage = false).
-- Group icons: one column per class (CLASS_COLUMN). A spell listed with no place
-- is in no display by default. Spells not listed here at all (added later) go by
-- the rule below: interrupts at the end of the interrupts column, raid and class
-- spells by RAID / PARTY.
local LAYOUT = {
    [20707] = { party = { 7, 1 } },   -- WARLOCK
    [6346] = { raid = { 3, 3 }, party = { 4, 3 } },   -- PRIEST
    [633] = { raid = { 4, 3 }, party = { 2, 6 } },   -- PALADIN
    [19752] = { party = { 2, 7, true } },   -- PALADIN
    [11958] = { party = { 6, 2 } },   -- MAGE
    [642] = { raid = { 1, 4 }, party = { 2, 1 } },   -- PALADIN
    [1044] = { party = { 2, 8 } },   -- PALADIN
    [1022] = { raid = { 2, 1 }, party = { 2, 3 } },   -- PALADIN
    [29166] = { raid = { 3, 1 }, party = { 3, 4 } },   -- DRUID
    [16190] = { raid = { 3, 2 }, party = { 5, 2 } },   -- SHAMAN
    [10060] = { raid = { 3, 4 }, party = { 4, 1 } },   -- PRIEST
    [871] = { raid = { 1, 1 }, party = { 1, 1 } },   -- WARRIOR
    [12975] = { raid = { 1, 2 }, party = { 1, 3 } },   -- WARRIOR
    [22812] = { raid = { 1, 6 }, party = { 3, 2 }, healer = false, damage = false },   -- DRUID
    [22842] = { raid = { 1, 5 }, party = { 3, 6 }, healer = false, damage = false },   -- DRUID
    [6940] = {  },   -- PALADIN
    [1311015] = { raid = { 1, 3 }, party = { 2, 5 } },   -- PALADIN
    [5209] = { raid = { 2, 3 }, party = { 3, 1 }, healer = false, damage = false },   -- DRUID
    [1161] = { raid = { 2, 2 }, party = { 1, 2 } },   -- WARRIOR
    [20484] = { raid = { 4, 1 }, party = { 3, 8 } },   -- DRUID
    [740] = { raid = { 4, 2 }, party = { 3, 7 }, tank = false, damage = false },   -- DRUID
    [1766] = { kick = { 1, 1 }, party = { 8, 6, true } },   -- ROGUE
    [6552] = { kick = { 1, 2 }, party = { 1, 8, true } },   -- WARRIOR
    [72] = { kick = { 1, 3 } },   -- WARRIOR
    [2139] = { kick = { 1, 4 } },   -- MAGE
    [15487] = { kick = { 1, 5 }, party = { 4, 7 } },   -- PRIEST
    [8042] = { kick = { 1, 6 } },   -- SHAMAN
    [19263] = { party = { 9, 1 } },   -- HUNTER
    [5384] = { party = { 9, 2 } },   -- HUNTER
    [11426] = { party = { 6, 1 } },   -- MAGE
    [13908] = { party = { 4, 2, true } },   -- PRIEST
    [5277] = { party = { 8, 1 } },   -- ROGUE
    [1856] = { party = { 8, 2 } },   -- ROGUE
    [20230] = { party = { 1, 4 } },   -- WARRIOR
    [17116] = { party = { 3, 3 } },   -- DRUID
    [3045] = { party = { 9, 3 } },   -- HUNTER
    [19574] = { party = { 9, 4 } },   -- HUNTER
    [12042] = { party = { 6, 3 } },   -- MAGE
    [11129] = { party = { 6, 4 } },   -- MAGE
    [12043] = { party = { 6, 5 } },   -- MAGE
    [1310994] = { party = { 2, 2, true } },   -- PALADIN
    [14751] = { party = { 4, 4 } },   -- PRIEST
    [13750] = { party = { 8, 3 } },   -- ROGUE
    [13877] = { party = { 8, 4 } },   -- ROGUE
    [16188] = { party = { 5, 1 } },   -- SHAMAN
    [16166] = { party = { 5, 3 } },   -- SHAMAN
    [425336] = { party = { 5, 4 } },   -- SHAMAN
    [18288] = { party = { 7, 2 } },   -- WARLOCK
    [17877] = { party = { 7, 3 } },   -- WARLOCK
    [17962] = { party = { 7, 4 } },   -- WARLOCK
    [1719] = { party = { 1, 5, true } },   -- WARRIOR
    [12328] = { party = { 1, 6, true } },   -- WARRIOR
    [12472] = { party = { 6, 6 } },   -- MAGE
    [12051] = { party = { 6, 7 } },   -- MAGE
    [1277370] = { party = { 4, 5 } },   -- PRIEST
    [1277462] = { party = { 4, 6 } },   -- PRIEST
    [1277326] = { party = { 4, 8 } },   -- PRIEST
    [2983] = { party = { 8, 5 } },   -- ROGUE
    [14185] = { party = { 8, 7 } },   -- ROGUE
    [8177] = { party = { 5, 5 } },   -- SHAMAN
    [437009] = { party = { 5, 6 } },   -- SHAMAN
    [18708] = { party = { 7, 5 } },   -- WARLOCK
    [5211] = { party = { 3, 5 } },   -- DRUID
    [19577] = { party = { 9, 5 } },   -- HUNTER
    [1499] = { party = { 9, 6 } },   -- HUNTER
    [13809] = { party = { 9, 7 } },   -- HUNTER
    [122] = { party = { 6, 8 } },   -- MAGE
    [853] = { party = { 2, 4 } },   -- PALADIN
    [8122] = { party = { 4, 9 } },   -- PRIEST
    [1277455] = { party = { 4, 10 } },   -- PRIEST
    [2094] = { party = { 8, 8 } },   -- ROGUE
    [408] = { party = { 8, 9 } },   -- ROGUE
    [6789] = { party = { 7, 6 } },   -- WARLOCK
    [5484] = { party = { 7, 7 } },   -- WARLOCK
    [5246] = { party = { 1, 7 } },   -- WARRIOR
    [1238122] = { kick = { 1, 7 } },   -- DRUID
    [355] = {  },   -- WARRIOR
    [694] = {  },   -- WARRIOR
    [6795] = {  },   -- DRUID
    [20216] = {  },   -- PALADIN
    [20608] = {  },   -- SHAMAN
    [498] = {  },   -- PALADIN
}

-- (for spells not in LAYOUT) Raid cooldowns display: four columns, top to bottom – tank cooldowns,
-- protection and taunts, mana and support, raid saves. Spells not listed here
-- are not in it by default (add them from the list).
local RAID = {
    { 871, 12975, 1311015, 642, 22842, 22812 },   -- Shield Wall, Last Stand, Templar's Bulwark, Divine Shield, Frenzied Regeneration, Barkskin
    { 1022, 1161, 5209 },                         -- Blessing of Protection, Challenging Shout, Challenging Roar
    { 29166, 16190, 6346, 10060 },                -- Innervate, Mana Tide Totem, Fear Ward, Power Infusion
    { 20484, 740, 633 },                          -- Rebirth, Tranquility, Lay on Hands
}

-- Group icons: every class's own cooldowns, in this order per class (one
-- column per class). Raid cooldowns and interrupts are part of it, too.
local PARTY = {
    WARRIOR = { 871, 12975, 1719, 12328, 20230, 1161, 5246, 6552 },
    PALADIN = { 642, 1022, 1044, 633, 19752, 853, 1311015, 1310994 },
    DRUID = { 5209, 22812, 29166, 22842, 740, 20484, 5211, 17116 },
    PRIEST = { 10060, 6346, 8122, 13908, 15487, 14751, 1277370, 1277462, 1277455, 1277326 },
    SHAMAN = { 16188, 16190, 16166, 8177, 425336, 437009 },
    MAGE = { 12042, 11958, 12472, 11129, 11426, 12043, 12051, 122 },
    WARLOCK = { 20707, 6789, 5484, 18708, 17877, 17962, 18288 },
    ROGUE = { 5277, 1856, 2983, 2094, 408, 1766, 13750, 13877, 14185 },
    HUNTER = { 19577, 3045, 19574, 1499, 13809, 19263, 5384 },
}

do
    local partyAt, raidAt = {}, {}
    for col, ids in ipairs(RAID) do
        for row, id in ipairs(ids) do raidAt[id] = { col = col, row = row } end
    end
    for class, ids in pairs(PARTY) do
        for row, id in ipairs(ids) do partyAt[id] = { col = CLASS_COLUMN[class], row = row } end
    end
    local rowsByKey, oldRows = {}, {}
    for order, e in ipairs(LIST) do
        local spell = { id = e[1], class = e[2], cd = e[3], cat = e[4], group = e[5], fallback = e[6], order = order, builtin = true }
        -- default placement: raid cooldowns as in RAID, interrupts in one
        -- column, and the group icons per class (see PARTY).
        -- A spell can be in several displays at once.
        local places = {}
        local function add(key, col)
            rowsByKey[key .. col] = (rowsByKey[key .. col] or 0) + 1
            places[key] = { col = col, row = rowsByKey[key .. col] }
        end
        local own = LAYOUT[spell.id]
        local roles = {}
        if own then
            for _, key in ipairs({ "raid", "kick", "party" }) do
                local p = own[key]
                if p then
                    places[key] = { col = p[1], row = p[2], hidden = p[3] or nil }
                    if key == "kick" then rowsByKey["kick" .. p[1]] = math.max(rowsByKey["kick" .. p[1]] or 0, p[2]) end
                end
            end
            roles.tank, roles.healer, roles.damage = own.tank, own.healer, own.damage
        else
            if raidAt[spell.id] then places.raid = { col = raidAt[spell.id].col, row = raidAt[spell.id].row } end
            if spell.group == "kick" then add("kick", 1) end
            if partyAt[spell.id] then places.party = { col = partyAt[spell.id].col, row = partyAt[spell.id].row } end
        end
        spell.defaults = { places = places, roles = roles }
        -- the single placement before 1.1 (only to carry old settings over)
        local display = (spell.group == "raid" and "raid") or (spell.group == "kick" and "kick")
            or (spell.group == "none" and "off") or "party"
        local col = display == "raid" and (DEFAULT_COLUMN[spell.cat] or 1) or (display == "party" and CLASS_COLUMN[spell.class] or 1)
        oldRows[display .. col] = (oldRows[display .. col] or 0) + 1
        spell.old = { display = display, col = col, row = oldRows[display .. col] }
        Spells.builtin[#Spells.builtin + 1] = spell
    end
end

local function settings() return ns.Database.Settings().cd end

-- Rebuilds the list from built-in spells plus the player's own spells
function Spells.Rebuild()
    wipe(Spells.list)
    wipe(Spells.byId)
    for _, spell in ipairs(Spells.builtin) do
        Spells.list[#Spells.list + 1] = spell
        Spells.byId[spell.id] = spell
    end
    local custom = ns.db and settings().custom or {}
    local order = #Spells.builtin
    for id, c in pairs(custom) do
        if not Spells.byId[id] then
            order = order + 1
            local spell = { id = id, class = c.class or "ALL", cd = c.cd or 60, cat = "custom", fallback = c.name or ("Spell " .. id),
                order = order, custom = true, defaults = { places = {} }, old = { display = "raid", col = 1, row = 99 } }
            Spells.list[#Spells.list + 1] = spell
            Spells.byId[id] = spell
        end
    end
    Spells.Index()
    if ns.db then Spells.MigratePlaces() end
end

function Spells.Name(spell)
    if not spell.name then
        local name
        if C_Spell and C_Spell.GetSpellName then name = ns.Call(C_Spell.GetSpellName, spell.id) end
        if not name and GetSpellInfo then name = ns.Call(GetSpellInfo, spell.id) end
        if name then spell.name = name end
    end
    return spell.name or spell.fallback
end

function Spells.Icon(spell)
    if not spell.icon then
        local icon
        if C_Spell and C_Spell.GetSpellTexture then icon = ns.Call(C_Spell.GetSpellTexture, spell.id) end
        if not icon and GetSpellTexture then icon = ns.Call(GetSpellTexture, spell.id) end
        spell.icon = icon
    end
    return spell.icon or 134400
end

-- Builds the localized name index (other ranks share the name)
local resolved = {}   -- [any spell id] = tracked id or false (every cast in a raid asks: one lookup per id)
function Spells.Index()
    wipe(Spells.byName)
    wipe(resolved)
    for _, spell in ipairs(Spells.list) do
        local name = Spells.Name(spell)
        if name and not Spells.byName[name] then Spells.byName[name] = spell.id end
        if spell.fallback and not Spells.byName[spell.fallback] then Spells.byName[spell.fallback] = spell.id end
    end
end

-- Maps any rank's spell id to the tracked id
function Spells.Resolve(id)
    if type(id) ~= "number" or ns.IsSecret(id) then return nil end
    if Spells.byId[id] then return id end
    local r = resolved[id]
    if r ~= nil then return r or nil end
    local name
    if C_Spell and C_Spell.GetSpellName then name = ns.Call(C_Spell.GetSpellName, id) end
    if not name and GetSpellInfo then name = ns.Call(GetSpellInfo, id) end
    -- no name yet (spell data not loaded): ask again next time
    if name then resolved[id] = Spells.byName[name] or false end
    return name and Spells.byName[name]
end

-- Before 1.1 a spell sat in one display (display/col/row, enabled = shown
-- there). Now each display has its own place (places[key] = { col, row },
-- false = taken out of a default display). Old settings are carried over once.
function Spells.MigratePlaces()
    local cd = settings()
    -- 1.4.1: every cooldown for every role again (tank, healer, damage) – a
    -- Shield Wall of a Fury warrior shows in the group icons, too
    if not cd.rolesAll141 then
        cd.rolesAll141 = true
        for id, o in pairs(cd.spells or {}) do
            o.tank, o.healer, o.damage = nil, nil, nil
            if not next(o) then cd.spells[id] = nil end
        end
    end
    if cd.placesV2 then return end
    cd.placesV2 = true
    for id, o in pairs(cd.spells) do
        local spell = Spells.byId[id]
        if spell and (o.display ~= nil or o.col ~= nil or o.row ~= nil or o.enabled == false) then
            local old = spell.old
            local display = o.display or old.display
            local places = {}
            if old.display ~= "off" and old.display ~= display then places[old.display] = false end
            if display ~= "off" then
                -- hidden before: stays in the layout, greyed out, not on screen
                places[display] = { col = o.col or old.col, row = math.min(o.row or old.row, 98), hidden = o.enabled == false or nil }
            end
            -- custom spells have no default place any more: only keep where they are
            if spell.custom then for k, v in pairs(places) do if v == false then places[k] = nil end end end
            o.display, o.col, o.row, o.enabled = nil, nil, nil, nil
            if next(places) then o.places = places end
            if not next(o) then cd.spells[id] = nil end
        elseif spell and spell.custom and not o.places then
            -- untouched custom spell: it used to show in the raid cooldowns
            o.places = { raid = { col = 1, row = 98 } }
        end
    end
    -- custom spells without any setting used to show in the raid cooldowns, too
    for id in pairs(cd.custom or {}) do
        if not cd.spells[id] then cd.spells[id] = { places = { raid = { col = 1, row = 98 } } } end
    end
    -- they sat at row 99: now right after the other spells of their column
    for id in pairs(cd.custom or {}) do
        local o, spell = cd.spells[id], Spells.byId[id]
        for key, p in pairs(spell and o and o.places or {}) do
            if p and p.row >= 98 then
                local last = 0
                for _, s in ipairs(Spells.list) do
                    local c, r = Spells.Place(s, key)
                    if c == p.col and s ~= spell and r < 98 and r > last then last = r end
                end
                p.row = last + 1
            end
        end
    end
end

-- Place of a spell in a display: col, row or nil (not in it)
function Spells.Place(spell, key)
    local o = settings().spells[spell.id]
    local p = o and o.places and o.places[key]
    if p == nil then p = spell.defaults.places[key] end
    if not p then return nil end
    return p.col, p.row, p.hidden == true
end

-- Puts a spell into a display (col, row) or takes it out (col = nil).
-- hidden: kept in the layout (greyed out) but not shown on screen; nil keeps
-- what it was.
function Spells.SetPlace(spell, key, col, row, hidden)
    local all = settings().spells
    if hidden == nil and col then
        local _, _, was = Spells.Place(spell, key)
        hidden = was
    end
    all[spell.id] = all[spell.id] or {}
    local o = all[spell.id]
    o.places = o.places or {}
    local d = spell.defaults.places[key]
    if col then
        -- (the default spot, shown or hidden as by default: nothing to store)
        if d and d.col == col and d.row == row and (hidden or false) == (d.hidden or false) then o.places[key] = nil
        else o.places[key] = { col = col, row = row, hidden = hidden or nil } end
    else
        -- a default place is switched off with false, any other is just dropped
        if d then o.places[key] = false else o.places[key] = nil end
    end
    if not next(o.places) then o.places = nil end
    if not next(o) then all[spell.id] = nil end
end

-- Hides a spell in one display (or shows it again); it keeps its place
function Spells.SetHidden(spell, key, on)
    local col, row = Spells.Place(spell, key)
    if not col then return end
    Spells.SetPlace(spell, key, col, row, on and true or false)
    ns.Fire("LG_COOLDOWNS")
end

-- Keys of the displays a spell is in
function Spells.Displays(spell)
    local out = {}
    local o = settings().spells[spell.id]
    for key in pairs(spell.defaults.places) do if Spells.Place(spell, key) then out[#out + 1] = key end end
    for key, p in pairs(o and o.places or {}) do
        if p and not spell.defaults.places[key] then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

-- Where a spell goes when it is added to a display without a target:
-- its default spot, its class column in the group icons, else column 1
function Spells.DefaultColumn(spell, key)
    local d = spell.defaults.places[key]
    if d then return d.col end
    if key == "party" then return CLASS_COLUMN[spell.class] or 1 end
    return 1
end

-- Adds a spell at the end of a column (default: see DefaultColumn)
function Spells.AddTo(spell, key, col)
    col = col or Spells.DefaultColumn(spell, key)
    local last = 0
    for _, s in ipairs(Spells.list) do
        local c, r = Spells.Place(s, key)
        if c == col and s ~= spell and r > last then last = r end
    end
    Spells.SetPlace(spell, key, col, last + 1)
    ns.Fire("LG_COOLDOWNS")
end

-- Effective configuration of a spell: defaults plus the player's overrides
function Spells.Config(spell)
    local o = settings().spells[spell.id] or {}
    local c = {
        cd = o.cd, filter = o.filter,
        tank = o.tank, healer = o.healer, damage = o.damage, color = o.color, label = o.label,
    }
    c.cd = c.cd or spell.cd
    -- (who it shows for: the player's choice, else the spell's default, else everybody)
    local roles = spell.defaults and spell.defaults.roles or {}
    if c.tank == nil then c.tank = roles.tank ~= false end
    if c.healer == nil then c.healer = roles.healer ~= false end
    if c.damage == nil then c.damage = roles.damage ~= false end
    return c
end

-- Stores one override field (nil restores the default)
function Spells.Set(spell, field, value)
    local all = settings().spells
    all[spell.id] = all[spell.id] or {}
    all[spell.id][field] = value
    if not next(all[spell.id]) then all[spell.id] = nil end
    if spell.custom and field == "cd" then settings().custom[spell.id].cd = value end
    ns.Fire("LG_COOLDOWNS")
end

-- back to the default settings; where the spell is shown stays (that is the layout)
function Spells.Reset(spell)
    local o = settings().spells[spell.id]
    settings().spells[spell.id] = o and o.places and { places = o.places } or nil
    ns.Fire("LG_COOLDOWNS")
end

function Spells.Cooldown(spell)
    return Spells.Config(spell).cd or spell.cd
end

---------------------------------------------------------------------------
-- Own cooldowns while the game hides the real value
---------------------------------------------------------------------------
-- Talent ranks by talent name (localized, as the game returns it).
-- Cached until the talents change; an empty result (talent data not loaded
-- yet) is not cached.
local talentRanks
function Spells.TalentRanks()
    if talentRanks then return talentRanks end
    local ranks = {}
    local function note(name, rank)
        if type(name) == "string" and name ~= "" and ns.Num(rank) and rank > (ranks[name] or 0) then ranks[name] = rank end
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo then
        local configID = ns.Call(C_ClassTalents.GetActiveConfigID)
        local info = ns.Num(configID) and ns.Call(C_Traits.GetConfigInfo, configID)
        local treeID = type(info) == "table" and type(info.treeIDs) == "table" and info.treeIDs[1]
        local nodes = ns.Num(treeID) and ns.Call(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(type(nodes) == "table" and nodes or {}) do
            local node = ns.Call(C_Traits.GetNodeInfo, configID, nodeID)
            if type(node) == "table" and ns.Num(node.ranksPurchased) and node.ranksPurchased > 0 then
                local entryID = type(node.activeEntry) == "table" and node.activeEntry.entryID
                if not ns.Num(entryID) and type(node.entryIDs) == "table" then entryID = node.entryIDs[1] end
                local entry = ns.Num(entryID) and ns.Call(C_Traits.GetEntryInfo, configID, entryID)
                local defID = type(entry) == "table" and entry.definitionID
                local def = ns.Num(defID) and ns.Call(C_Traits.GetDefinitionInfo, defID)
                local spellID = type(def) == "table" and def.spellID
                if ns.Num(spellID) then
                    local name = C_Spell and C_Spell.GetSpellName and ns.Call(C_Spell.GetSpellName, spellID)
                    note(name, node.ranksPurchased)
                    if node.ranksPurchased > (ranks[spellID] or 0) then ranks[spellID] = node.ranksPurchased end
                end
            end
        end
    end
    -- classic talent API
    if not next(ranks) and GetNumTalentTabs and GetNumTalents and GetTalentInfo then
        for tab = 1, ns.Call(GetNumTalentTabs) or 0 do
            for i = 1, ns.Call(GetNumTalents, tab) or 0 do
                local name, _, _, _, rank = ns.Call(GetTalentInfo, tab, i)
                note(name, rank)
            end
        end
    end
    if next(ranks) then talentRanks = ranks end
    return ranks
end

-- The talent names are English; on other client languages they do not match
-- and the learned value below (read from the game) covers the talent instead.
local function talentRank(name)
    local ranks = Spells.TalentRanks()
    local id = TALENT_IDS[name]
    if id and ranks[id] then return ranks[id] end
    if ranks[name] then return ranks[name] end
    local key = name:lower()
    for n, r in pairs(ranks) do if type(n) == "string" and n:lower() == key then return r end end
    return 0
end

-- Durations read from the game for our own spells (per character, reset when
-- the talents change): the best guess once the game hides the cooldown
-- again, and right on every client language.
local function learnedTable()
    if not ns.db then return {} end
    local char = ns.Database.Char()
    char.cdLearned = char.cdLearned or {}
    return char.cdLearned
end

function Spells.Learn(id, duration)
    if not Spells.byId[id] or not ns.Num(duration) or duration <= 2 or duration > 3600 then return end
    learnedTable()[id] = duration
end

function Spells.TalentsChanged()
    talentRanks = nil
    if ns.db then ns.Database.Char().cdLearned = nil end
end

-- Cooldown of our own cast while the game hides it: the player's own
-- setting, then the value last read from the game (exact, talents included),
-- then the talent table, then the base cooldown.
-- nil for spells added by hand (not in the table): their cooldown is read
-- from the game.
function Spells.FixedCooldown(spell)
    if not spell or not spell.builtin then return nil end
    local o = ns.db and settings().spells[spell.id]
    if o and o.cd then return o.cd end
    local learned = learnedTable()[spell.id]
    if learned then return learned end
    local t = TALENTS[spell.id]
    if t then
        local rank = math.min(talentRank(t[1]), #t - 1)
        if rank > 0 then return t[rank + 1] end
    end
    return spell.cd
end

-- Another player cast a spell again after `elapsed` seconds although its
-- cooldown was not over yet: the real cooldown is at most that long. The
-- talent value that fits (the longest one not above it) is taken. Casting
-- sooner than every talent allows means the cooldown was reset (Preparation,
-- Cold Snap, ...): nil, nothing is learned. A late recast never gets here.
function Spells.Shortened(spell, elapsed)
    local best
    local t = TALENTS[spell.id]
    for i = 2, t and #t or 1 do
        local v = t[i]
        if v <= elapsed + 2 and (not best or v > best) then best = v end
    end
    return best
end

function Spells.OwnCooldown(spell)
    return Spells.FixedCooldown(spell) or Spells.Cooldown(spell)
end

function Spells.AddCustom(id, class)
    id = tonumber(id)
    if not id then return false end
    if Spells.byId[id] then return false, "exists" end
    local name
    if C_Spell and C_Spell.GetSpellName then name = ns.Call(C_Spell.GetSpellName, id) end
    if not name and GetSpellInfo then name = ns.Call(GetSpellInfo, id) end
    if not name then return false, "unknown" end
    local _, myClass = ns.Call(UnitClass, "player")
    settings().custom[id] = { name = name, class = class or myClass or "ALL", cd = 60 }
    Spells.Rebuild()
    ns.Fire("LG_COOLDOWNS")
    return true
end

function Spells.RemoveCustom(id)
    settings().custom[id] = nil
    settings().spells[id] = nil
    Spells.Rebuild()
    ns.Fire("LG_COOLDOWNS")
end
