-- Raid analysis: tables from the game data of WoW: Forever (spell effects,
-- cooldowns and ranks as listed by the WoWSims project, MIT licence, 2026-12-29)
local _, ns = ...
local RA = ns.RaidAnalysis

-- cooldown of the on-use trinkets in seconds → items. The game often tells only
-- the short cooldown two trinkets share (20 s), so this goes first.
local TRINKETS = {
    [60] = {
        22678,
    },
    [90] = {
        13171, 18820, 20636,
    },
    [120] = {
        19336, 19948, 19949, 19950, 21180, 22954, 23001, 23040, 23041, 23042, 23046, 23047, 23558, 23570,
    },
    [180] = {
        4130, 11905, 19951, 19952, 19953, 19954, 19955, 19956, 19957, 19958, 19959, 20071, 20072, 20525, 21115,
        21116, 21117, 21118, 21119, 21120, 21473, 21488, 21579, 21625, 21647, 21670, 21685, 21891, 23027, 278939,
    },
    [300] = {
        744, 1713, 13382, 13515, 13544, 13965, 13966, 13968, 15867, 17744, 17759, 18634, 18637, 18638, 18639, 18834,
        18845, 18846, 18849, 18850, 18851, 18852, 18853, 18854, 18856, 18857, 18858, 18859, 18862, 18863, 18864,
        19141, 19337, 19339, 19340, 19341, 19342, 19343, 19344, 19345, 19990, 19991, 20036, 20512, 21181, 21326,
        209611, 209612, 209613, 209614, 209615, 209616, 209617, 209618, 209619, 209620, 209621, 209622, 209623,
        209624, 209625, 209626, 219345, 249469, 249470, 260824, 268873, 269741, 270226, 272437, 273643, 274152,
        274386, 274444, 274445, 274759, 274760, 274761, 275347, 276337, 278419, 278975, 280060, 280065, 280071,
        280074, 282778, 286014, 286556,
    },
    [360] = {
        2820, 11811, 11832, 14022, 14023, 18370, 20130, 272438, 272439, 272440, 278208,
    },
    [420] = {
        5079, 18371, 274641, 277559,
    },
    [480] = {
        833, 13213, 18537,
    },
    [540] = {
        19024,
    },
    [600] = {
        2802, 3456, 10418, 10455, 15873, 19992, 20503, 277844,
    },
    [900] = {
        1404, 1490, 11819, 20534, 275009, 276744, 284231,
    },
    [1800] = {
        7734, 10725, 13164,
    },
    [3600] = {
        16022,
    },
}

local SITUATIONAL = {
    833, 1404, 1490, 1713, 2802, 2820, 5079, 10418, 11811, 13164, 13213, 13515, 13966, 15867, 17744, 17759, 18370,
    18634, 18637, 18638, 18639, 18834, 18845, 18846, 18849, 18850, 18851, 18852, 18853, 18854, 18856, 18857, 18858,
    18859, 18862, 18863, 18864, 19024, 19141, 19341, 19345, 20071, 20072, 20512, 21115, 21116, 21117, 21118, 21119,
    21120, 21181, 21647, 21685, 23001, 23040, 23042, 23558, 209611, 209612, 209613, 209614, 209615, 209616, 209617,
    209618, 209619, 209620, 209621, 209622, 209623, 209624, 209625, 209626, 260819, 260820, 260821, 260824, 269741,
    272437, 272440, 273643, 274152, 274386, 274444, 274445, 274641, 275009, 275347, 276337, 276744, 277844, 278419,
    278939, 278975, 280060, 280065, 280074, 282778, 284231, 286556,
}
-- (SITUATIONAL: trinkets that are kept for the right moment – immunity, absorb, resistance,
-- dodge, armor, threat, stun, own heal, dispel …: shown, not scored)
RA.TRINKET_CD, RA.SITUATIONAL_TRINKET = {}, {}
for cd, items in pairs(TRINKETS) do for _, item in ipairs(items) do RA.TRINKET_CD[item] = cd end end
for _, item in ipairs(SITUATIONAL) do RA.SITUATIONAL_TRINKET[item] = true end

-- low-level elixirs: less than half of what the strongest one of that kind gives
-- (all "Minor" and "Lesser" ones too); they count half
RA.WEAK_ELIXIR = {}
for _, id in ipairs({
    2367, 3164, 8212, 1250984,            -- minor strength, ogre strength, giant growth, strength
    2374, 3160,                           -- minor, lesser agility
    2378, 3593,                           -- minor, lesser fortitude
    673, 3220,                            -- minor, lesser defense
    3219, 3222,                           -- minor, lesser troll's blood
    3166, 1250988, 1250989,               -- wisdom, lesser intellect, intellect
    1250974, 1250976, 1250978,            -- minor, lesser spirit, spirit
    1250942, 1250944,                     -- minor, lesser mageblood
    1250922, 1250924,                     -- minor, lesser cleric's
    1245244, 1250971, 1245249,            -- minor, lesser arcane; minor force
}) do RA.WEAK_ELIXIR[id] = true end

-- Extras at the pull: shown in the analysis, never scored. By buff id (the scrolls'
-- buffs are named like a stat): "scroll" | "alcohol" | "camp" (the camp's structures:
-- lodestone, sharpening wheel, first aid kit, incense candle, faction banner,
-- enchanted lute, fish bowl, mana well, chair)
RA.EXTRA = {}
for kind, ids in pairs({
    scroll = { 8118, 8119, 8120, 12179, 8115, 8116, 8117, 12174, 8099, 8100, 8101, 12178, 8096, 8097, 8098, 12176,
        8112, 8113, 8114, 12177, 8091, 8094, 8095, 12175, 1302303 },
    alcohol = { 20875, 25037, 25722, 25804, 22789, 22790 },
    camp = { 1230164, 1230172, 1230124, 1229513, 1229718, 1230653, 1230098, 1230587, 1229519 },
}) do for _, id in ipairs(ids) do RA.EXTRA[id] = kind end end
-- The game's icon of some buffs says nothing about what was eaten or used (a squid
-- shows gloves, a stamina scroll Power Word: Fortitude): the item's icon instead.
-- [buff] = item; every other food buff shows the plain food icon
RA.BUFF_ITEM = {
    [18192] = 13928, [18193] = 13929, [18194] = 13931, [18222] = 13932, [22730] = 18254,   -- squid, smoked grouper, nightfin, salmon, tuber
    [24799] = 20452, [25661] = 21023,                                                     -- desert dumplings, chimaerok chops
    [25804] = 21151, [25722] = 21114, [25037] = 20709, [22789] = 18269, [22790] = 18284,  -- rumsey rums, gordok grog, stout beatdown
}
for item, ids in pairs({ [10310] = { 8118, 8119, 8120, 12179 }, [10309] = { 8115, 8116, 8117, 12174 }, [10307] = { 8099, 8100, 8101, 12178 },
    [10308] = { 8096, 8097, 8098, 12176 }, [10306] = { 8112, 8113, 8114, 12177 }, [10305] = { 8091, 8094, 8095, 12175 },
}) do for _, id in ipairs(ids) do RA.BUFF_ITEM[id] = item end end
RA.EXTRA_ORDER = { scroll = 1, alcohol = 2, camp = 3 }

-- Enchants far below what the slot can carry (ranks for low levels), or without any
-- use in a raid (professions, riding, fishing). Effect ids, the enchant of an item link.
RA.WEAK_ENCHANT = {}
for _, id in ipairs({
    15, 8481, 8482, 8483, 8484, 8485, 8486, 8487, 8488, 8489,           -- armor kits: light to thick
    65, 256, 247, 744, 783, 804, 848,                                   -- cloak: minor and lesser ranks
    24, 41, 44, 63, 242, 246, 254, 847, 866,                            -- chest (some also bracer, boots)
    66, 243, 248, 823, 924, 8203, 8204, 8208, 8209, 8734,               -- bracer, boots
    255, 863,                                                           -- shield
    30, 32, 33,                                                         -- scopes: crude, standard, accurate
    241, 249, 250, 723, 853, 854, 943,                                  -- weapon: minor and lesser ranks, slayer
    844, 845, 846, 865, 906, 909, 930, 2603, 8210,                      -- professions, riding, fishing line
}) do RA.WEAK_ENCHANT[id] = true end

-- Raid buffs a raider can have at the pull: key (one letter, sent in the record),
-- the class that gives it, every rank and the group version; icon = the spell shown for it.
RA.RAID_BUFFS = {
    { key = "f", class = "PRIEST", icon = 10938, ids = { 1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564 } },
    { key = "m", class = "DRUID", icon = 9885, ids = { 1126, 5232, 5234, 6756, 8907, 9884, 9885, 21849, 21850 } },
    { key = "i", class = "MAGE", icon = 10157, ids = { 1459, 1460, 1461, 10156, 10157, 23028 } },
    -- (a talent: only expected when somebody in the raid has it)
    { key = "s", class = "PRIEST", talent = true, icon = 27841, ids = { 14752, 14818, 14819, 27841, 27681 } },
    -- blessings: one of each paladin, whichever they chose
    { key = "k", bless = true, icon = 20217, ids = { 20217, 25898 } },                                                    -- kings
    { key = "g", bless = true, icon = 19838, ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916 } },   -- might
    { key = "w", bless = true, icon = 19854, ids = { 19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918 } },          -- wisdom
    { key = "v", bless = true, icon = 1038, ids = { 1038, 25895 } },                                                      -- salvation
    { key = "l", bless = true, icon = 19979, ids = { 19977, 19978, 19979, 25890 } },                                      -- light
    { key = "n", bless = true, icon = 20914, ids = { 20911, 20912, 20913, 20914, 25899 } },                               -- sanctuary
}
RA.BUFF_KEY, RA.BUFF_ICON = {}, {}
for _, b in ipairs(RA.RAID_BUFFS) do
    for _, id in ipairs(b.ids) do RA.BUFF_KEY[id] = b.key end
    RA.BUFF_ICON[b.key] = b.icon
end
