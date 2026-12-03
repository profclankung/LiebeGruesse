-- Item manager: which buffs (and debuffs) the use of an item gives, by item id –
-- the time of a running effect is read from these (the buff often has another
-- spell id than the item itself, e.g. the Forever items). Item ids are keys,
-- spell ids inside buffs / debuffs. Add new items here.
local _, ns = ...

ns.ITEM_BUFFS = {

    ------------------------------------------------------------------------
    -- FOREVER: DEFENSIVE AND HEALING
    ------------------------------------------------------------------------
    -- Adaptive Combat Assistant
    -- Damage Sigmoid absorb
    [272437] = {buffs = {1291097}},
    -- Defender's Grip Stabilizer
    -- Stabilized
    [272440] = {buffs = {1291105}},
    -- Mark of the Red Flight
    -- Renewing Flame
    [282778] = {buffs = {1314412}},
    -- Mysticbloom Seed
    -- Self-stun/heal. Separate terrain Stamina buff ID unverified.
    [277910] = {buffs = {}, debuffs = {1302874}},
    -- Serenity Field
    -- Serenity
    [272439] = {buffs = {1291103}},
    -- Toy Soldier
    -- Dodge
    [274386] = {buffs = {1293820}},
    -- Transformative Cocoon
    -- Absorb, movement speed; self-stun is a debuff.
    [276895] = {buffs = {1316048, 1301168}, debuffs = {1301167}},

    ------------------------------------------------------------------------
    -- FOREVER: OFFENSIVE AND ATTRIBUTE BUFFS
    ------------------------------------------------------------------------
    -- Defender of the Barkskin
    -- Two-piece set proc. Summon 1294063; driver 1294087. Intellect proc ID unverified.
    [268873] = {buffs = {1294071}},
    -- Dormant Heart of the Mountain
    -- Eternal Power buff; passive driver 1249118.
    [249473] = {buffs = {1249119}},
    -- Frozen Heart of the Mountain
    -- Chthonic Power
    [249469] = {buffs = {1249110}},
    -- Golden Banana
    -- Monkey Business
    [270226] = {buffs = {1287571}},
    -- Molten Heart of the Mountain
    -- Molten Fury
    [249470] = {buffs = {1249113}},
    -- Weakness Analyzer
    -- Analyzing Weaknesses
    [272438] = {buffs = {1291101}},

    ------------------------------------------------------------------------
    -- FOREVER: MOVEMENT AND UTILITY BUFFS
    ------------------------------------------------------------------------
    -- Emergency Field Cloak
    -- Cloaking
    [260806] = {buffs = {4079}},
    -- Lookie's Spyglass
    -- Longsight
    [273298] = {buffs = {12883}},
    -- Mirage Mirror
    -- Movement speed and invisibility
    [277844] = {buffs = {1302833, 1302834}},
    -- Satchel of Potions
    -- Speed. Use 1309685; instant healing 1309725; mana 1309726.
    [280766] = {buffs = {1309728}},

    ------------------------------------------------------------------------
    -- FOREVER: PASSIVE EQUIP EFFECTS AND PROC DRIVERS
    ------------------------------------------------------------------------
    -- Cleansed Vilebranch Icon
    -- Stolen Power
    [270276] = {buffs = {1318004}},
    -- Cleansed Vilebranch Medallion
    -- Authority
    [270275] = {buffs = {1318001}},
    -- Cursed Murloc Eye
    -- Damage proc driver
    [273840] = {buffs = {1292674}},
    -- Darkspear Voodoo Seal (item level 38)
    -- Mana regeneration
    [272059] = {buffs = {1316055}},
    -- Darkspear Voodoo Seal (item level 53)
    -- Mana regeneration
    [272061] = {buffs = {1318124}},
    -- Enriched Seal (item level 38)
    -- Mana regeneration
    [271905] = {buffs = {1316053}},
    -- Enriched Seal (item level 53)
    -- Mana regeneration
    [271903] = {buffs = {1318131}},
    -- Highborne Research Tablet
    -- Ancient Power damage proc driver
    [260205] = {buffs = {1318159}},
    -- Hyjal Postal Clasp
    -- Movement and swimming speed
    [260308] = {buffs = {1284734}},
    -- Jewel of the Guard Captain
    -- Stolen Power
    [270225] = {buffs = {1287561}},
    -- Relentless Raider's Seal (item level 38)
    -- Resistances
    [272062] = {buffs = {1316051}},
    -- Relentless Raider's Seal (item level 53)
    -- Resistances
    [272060] = {buffs = {1318129}},
    -- Scented Runewood Brooch
    -- Damage proc driver. Target charm: 1296664.
    [269741] = {buffs = {1318323}},
    -- The Desert Rose
    -- Mounted speed in deserts
    [274648] = {buffs = {1294646}},
    -- Volunteer's Lucky Seal (item level 38)
    -- Resistances
    [271904] = {buffs = {1316057}},
    -- Volunteer's Lucky Seal (item level 53)
    -- Resistances
    [271906] = {buffs = {1318102}},
    -- Wastewanderer Rations
    -- Extends Well Fed
    [277950] = {buffs = {1302968}},

    ------------------------------------------------------------------------
    -- FOREVER: OTHER TRINKETS - NO VERIFIED PLAYER BUFF
    ------------------------------------------------------------------------
    -- Everlook Delivery Bot
    -- 1295271: target mark/damage
    [274760] = {buffs = {}},
    -- Everlook Pathcarver
    -- 1295270: damage
    [274759] = {buffs = {}},
    -- EZ and SAF Field Transporter: Mt. Hyjal
    -- 1269339: teleport
    [260821] = {buffs = {}},
    -- EZ-Thro Bronze Mortar
    -- 1269268: damage/stun
    [260802] = {buffs = {}},
    -- EZ-Thro Field Transporter: Gadgetzan
    -- 23453: teleport
    [260819] = {buffs = {}},
    -- Gnomish Poultryizer
    -- 1270941: transformation driver; backfire aura ID unverified.
    [260824] = {buffs = {}},
    -- Greater Insignia of the Alliance
    -- 438273: CC removal
    [274445] = {buffs = {}},
    -- Greater Insignia of the Horde
    -- 438273: CC removal
    [274444] = {buffs = {}},
    -- Lichbane
    -- 1296564: target stun
    [275347] = {buffs = {}},
    -- Parachute-Priest Pager
    -- 1295272: healing summon
    [274761] = {buffs = {}},
    -- Roogug's Severed Head
    -- 1293306: target effect
    [274152] = {buffs = {}},
    -- SAF-T Emergency Ripper: Everlook
    -- 23442: teleport
    [260820] = {buffs = {}},
    -- Thaelemaches' Talisman
    -- 1299440: target fear
    [276337] = {buffs = {}},
    -- Theka's Last Breath
    -- 1294617: target transformation/slow
    [274641] = {buffs = {}},
    -- Tyler's Balanced Bobble
    -- No effect spell listed
    [231877] = {buffs = {}},
    -- Winds of Tanaris
    -- 1320579: target slow
    [286556] = {buffs = {}},
    -- Worgenbane Talisman
    -- 1292252: target stun
    [273643] = {buffs = {}},

    ------------------------------------------------------------------------
    -- VANILLA IN FOREVER: OFFENSIVE AND ATTRIBUTE BUFFS
    ------------------------------------------------------------------------
    -- Arcane Infused Gem
    [19336] = {buffs = {23721}},
    -- Badge of the Swarmguard
    -- Activation and stacks
    [21670] = {buffs = {26480, 26481}},
    -- Defender of the Timbermaw
    -- Two-piece Furbolg set proc. Summon 26066; Intellect proc ID unverified.
    [21326] = {buffs = {1294071}},
    -- Earthstrike
    [21180] = {buffs = {25891}},
    -- Eye of Moam
    [21473] = {buffs = {26166}},
    -- Gnomish Battle Chicken
    -- Battle Squawk
    [10725] = {buffs = {23060}},
    -- Gri'lek's Charm of Valor
    [19952] = {buffs = {24498}},
    -- Hazza'rah's Charm of Destruction
    [19957] = {buffs = {24543}},
    -- Hazza'rah's Charm of Magic
    [19959] = {buffs = {24544}},
    -- Jom Gabbar
    -- Stacking Attack Power
    [23570] = {buffs = {29604}},
    -- Kiss of the Spider
    [22954] = {buffs = {28866}},
    -- Mark of the Chosen
    -- Actual proc buff
    [17774] = {buffs = {21970}},
    -- Mind Quickening Gem
    [19339] = {buffs = {23723}},
    -- Natural Alignment Crystal
    [19344] = {buffs = {23734}},
    -- Rune of Metamorphosis
    [19340] = {buffs = {23724}},
    -- Scrolls of Blinding Light
    [19343] = {buffs = {23733}},
    -- Slayer's Crest
    [23041] = {buffs = {28777}},
    -- Talisman of Ascendance
    -- Activation and stacks
    [22678] = {buffs = {28200, 28204}},
    -- Talisman of Ephemeral Power
    [18820] = {buffs = {23271}},
    -- The Restrained Essence of Sapphiron
    [23046] = {buffs = {28779}},
    -- Venomous Totem
    [19342] = {buffs = {23726}},
    -- Wushoolay's Charm of Spirits
    [19956] = {buffs = {24499}},
    -- Zandalarian Hero Charm
    -- Unstable Power stacks
    [19950] = {buffs = {24659}},
    -- Zandalarian Hero Medallion
    -- Restless Strength stacks
    [19949] = {buffs = {24662}},

    ------------------------------------------------------------------------
    -- VANILLA IN FOREVER: HEALING AND MANA BUFFS
    ------------------------------------------------------------------------
    -- Darkmoon Card: Blue Dragon
    -- Actual proc buff
    [19288] = {buffs = {23684}},
    -- Earthen Sigil
    [20525] = {buffs = {24884}},
    -- Eye of the Dead
    [23047] = {buffs = {28780}},
    -- Hazza'rah's Charm of Healing
    [19958] = {buffs = {24546}},
    -- Hibernation Crystal
    [20636] = {buffs = {24998}},
    -- Scarab Brooch
    -- Activation; resulting shield tracks only when applied to YOU.
    [21625] = {buffs = {26467, 26470}},
    -- Wushoolay's Charm of Nature
    [19955] = {buffs = {24542}},

    ------------------------------------------------------------------------
    -- VANILLA IN FOREVER: DEFENSIVE BUFFS
    ------------------------------------------------------------------------
    -- Aegis of Preservation
    [19345] = {buffs = {23780}},
    -- Arena Grand Master
    -- Absorb and passive arena reduction
    [19024] = {buffs = {23506, 1318318}},
    -- Blazing Emblem
    [2802] = {buffs = {13744}},
    -- Defiler's Talisman (version 1)
    [21120] = {buffs = {25750}},
    -- Defiler's Talisman (version 2)
    [21116] = {buffs = {25747}},
    -- Defiler's Talisman (version 3)
    [21115] = {buffs = {25746}},
    -- Defiler's Talisman (version 4)
    [20072] = {buffs = {23991}},
    -- Fetish of Chitinous Spikes
    [21488] = {buffs = {26168}},
    -- Glimmering Mithril Insignia
    [10418] = {buffs = {12733}},
    -- Glyph of Deflection
    [23040] = {buffs = {28773}},
    -- Gyrofreeze Ice Reflector
    [18634] = {buffs = {23131}},
    -- Heart of the Scale
    [13164] = {buffs = {17275}},
    -- Hyper-Radiant Flame Reflector
    [18638] = {buffs = {23097}},
    -- Lifegiving Gem
    [19341] = {buffs = {23725}},
    -- Loatheb's Reflection
    [23042] = {buffs = {28778}},
    -- Mark of Resolution
    -- Physical Protection
    [17759] = {buffs = {21956}},
    -- Onyxia Blood Talisman
    -- Blood of the Broodmother
    [18406] = {buffs = {1287808}},
    -- Petrified Scarab
    -- Mercurial Shield stacks
    [21685] = {buffs = {26464}},
    -- Smoking Heart of the Mountain
    -- Armour use effect
    [11811] = {buffs = {1300752}},
    -- Talisman of Arathor (version 1)
    [21119] = {buffs = {25750}},
    -- Talisman of Arathor (version 2)
    [21118] = {buffs = {25747}},
    -- Talisman of Arathor (version 3)
    [21117] = {buffs = {25746}},
    -- Talisman of Arathor (version 4)
    [20071] = {buffs = {23991}},
    -- The Burrower's Shell
    [23558] = {buffs = {29506}},
    -- Ultra-Flash Shadow Reflector
    [18639] = {buffs = {23132}},
    -- Uther's Strength
    -- Actual shield proc
    [11302] = {buffs = {10368}},
    -- Zandalarian Hero Badge
    -- Brittle Armor stacks
    [19948] = {buffs = {24575}},

    ------------------------------------------------------------------------
    -- VANILLA IN FOREVER: MOVEMENT AND UTILITY BUFFS
    ------------------------------------------------------------------------
    -- Carved Ogre Idol
    [23716] = {buffs = {30167}},
    -- Eye of Diminution
    [23001] = {buffs = {28862}},
    -- Fetish of the Sand Reaver
    [21647] = {buffs = {26400}},
    -- Gnomish Cloaking Device
    [4397] = {buffs = {4079}},
    -- Guardian Talisman
    -- Guarded
    [1490] = {buffs = {1300364}},
    -- Hook of the Master Angler
    [19979] = {buffs = {24347}},
    -- Nifty Stopwatch
    [2820] = {buffs = {14530}},

    ------------------------------------------------------------------------
    -- VANILLA IN FOREVER: PASSIVE EQUIP EFFECTS AND PROC DRIVERS
    ------------------------------------------------------------------------
    -- Arena Master
    [18706] = {buffs = {1317285}},
    -- Carrot on a Stick
    [11122] = {buffs = {13587}},
    -- Darkmoon Card: Heroism
    -- Instant-heal proc driver
    [19287] = {buffs = {23689}},
    -- Darkmoon Card: Maelstrom
    -- Damage proc driver
    [19289] = {buffs = {23686}},
    -- Darkmoon Card: Twisting Nether
    -- Resurrection driver
    [19290] = {buffs = {23701}},
    -- Essence of the Pure Flame
    [18815] = {buffs = {23266}},
    -- Orb of Fire
    -- Damage proc driver
    [12805] = {buffs = {16982}},
    -- Rune of Duty (higher version)
    [21567] = {buffs = {1317441}},
    -- Rune of Duty (lower version)
    [21568] = {buffs = {1315989}},
    -- Rune of Perfection (higher version)
    [21565] = {buffs = {1317443}},
    -- Rune of Perfection (lower version)
    [21566] = {buffs = {1315969}},
    -- Rune of the Guard Captain
    -- Authority
    [19120] = {buffs = {1318000}},

    ------------------------------------------------------------------------
    -- VANILLA IN FOREVER: OTHER TRINKETS - NO VERIFIED PLAYER BUFF
    ------------------------------------------------------------------------
    -- Abyss Shard
    -- 25112: summon
    [20534] = {buffs = {}},
    -- Ankh of Life
    -- 1317424: instant heal
    [1713] = {buffs = {}},
    -- Arcanite Dragonling
    -- 19804: summon
    [16022] = {buffs = {}},
    -- Argent Dawn Commission
    -- No timed buff verified
    [12846] = {buffs = {}},
    -- Cold Basilisk Eye
    -- 1139: target slow
    [5079] = {buffs = {}},
    -- Crystal of Zin-Malor
    -- 19307: harmful equip effect
    [13347] = {buffs = {}},
    -- Dog Whistle
    -- 9515: summon
    [3456] = {buffs = {}},
    -- Drake Fang Talisman
    -- Passive stats
    [19406] = {buffs = {}},
    -- Gnomish Death Ray
    -- 13278: charge/damage; aura unverified
    [10645] = {buffs = {}},
    -- Gnomish Net-o-Matic Projector
    -- 13120: root/backfire driver
    [10720] = {buffs = {}},
    -- Gnomish Shrink Ray
    -- 13006: random-effect driver
    [10716] = {buffs = {}},
    -- Gnomish Universal Remote
    -- 8344: target control
    [7506] = {buffs = {}},
    -- Goblin Bomb Dispenser
    -- 23134: summon
    [10587] = {buffs = {}},
    -- Goblin Dragon Gun
    -- 13183: damage
    [10727] = {buffs = {}},
    -- Goblin Jumper Cables
    -- 8342: resurrection
    [7148] = {buffs = {}},
    -- Goblin Jumper Cables XL
    -- 22999: resurrection
    [18587] = {buffs = {}},
    -- Goblin Mortar
    -- 13237: damage/stun
    [10577] = {buffs = {}},
    -- Grace of Earth
    -- 25892: instant threat reduction
    [21181] = {buffs = {}},
    -- Gri'lek's Charm of Might
    -- 24571: instant rage
    [19951] = {buffs = {}},
    -- Linken's Boomerang
    -- 15712: target effect
    [11905] = {buffs = {}},
    -- Luffa
    -- 23595: dispel
    [19141] = {buffs = {}},
    -- Major Recombobulator
    -- 23064: dispel/heal
    [18637] = {buffs = {}},
    -- Mark of the Champion (caster)
    -- Passive stats
    [23207] = {buffs = {}},
    -- Mark of the Champion (physical)
    -- Passive stats
    [23206] = {buffs = {}},
    -- Mechanical Dragonling
    -- 4073: summon
    [4396] = {buffs = {}},
    -- Minor Recombobulator
    -- 18805: dispel/heal
    [4381] = {buffs = {}},
    -- Mithril Mechanical Dragonling
    -- 23075: summon
    [10576] = {buffs = {}},
    -- Neltharion's Tear
    -- Passive stats
    [19379] = {buffs = {}},
    -- Rejuvenating Gem
    -- Passive stats
    [19395] = {buffs = {}},
    -- Renataki's Charm of Beasts
    -- 24531: cooldown reset
    [19953] = {buffs = {}},
    -- Renataki's Charm of Trickery
    -- 24532: instant energy
    [19954] = {buffs = {}},
    -- Shard of the Fallen Star
    -- 26789: damage
    [21891] = {buffs = {}},
    -- Signet of Expertise
    -- 11209: creates hammer
    [8703] = {buffs = {}},
    -- Six Demon Bag
    -- 14537: random-effect driver
    [7734] = {buffs = {}},
    -- Smokey's Lighter
    -- 17283: damage
    [13171] = {buffs = {}},
    -- Smotts' Compass
    -- 1317740: treasure detection
    [4130] = {buffs = {}},
    -- Styleen's Impeding Scarab
    -- Passive stats
    [19431] = {buffs = {}},
    -- The Black Book
    -- 23720: buff is on PET
    [19337] = {buffs = {}},
    -- The Eye of Divinity
    -- No timed buff verified
    [18646] = {buffs = {}},
    -- The Eye of Shadow
    -- No timed buff verified
    [18665] = {buffs = {}},
    -- Thunderbrew's Boot Flask
    -- 12257: damage
    [744] = {buffs = {}},
    -- Tidal Charm
    -- 835: target stun
    [1404] = {buffs = {}},
    -- Vanquished Tentacle of C'Thun
    -- 26391: summon
    [21579] = {buffs = {}},
    -- Warmth of Forgiveness
    -- 28760: instant mana
    [23027] = {buffs = {}},

    ------------------------------------------------------------------------
    -- CLASSIC FALLBACK: CURRENT FOREVER ITEM MAPPING UNCONFIRMED
    ------------------------------------------------------------------------
    -- Blessed Prayer Beads
    [19990] = {buffs = {24354}},
    -- Burst of Knowledge
    [11832] = {buffs = {15646}},
    -- Devilsaur Eye
    [19991] = {buffs = {24352}},
    -- Devilsaur Tooth
    -- 24353: buff is on PET
    [19992] = {buffs = {}},
    -- Diamond Flask
    [20130] = {buffs = {24427}},
    -- Draconic Infused Emblem
    [22268] = {buffs = {27675}},
    -- Enamored Water Spirit
    -- 24854: summons mana totem
    [20503] = {buffs = {}},
    -- Fire Ruby
    [20036] = {buffs = {24389}},
    -- Force of Will
    -- Actual proc buff
    [11810] = {buffs = {15595}},
    -- Heart of Noxxion
    -- 21954: instant poison removal
    [17744] = {buffs = {}},
    -- Mar'li's Eye
    [19930] = {buffs = {24268}},
    -- Orb of Deception
    [1973] = {buffs = {16739}},
    -- Sanctified Orb
    [20512] = {buffs = {24865}},
    -- Second Wind
    [11819] = {buffs = {15604}},
    -- Chained Essence of Eranikus
    [10455] = {buffs = {12766}},
}
