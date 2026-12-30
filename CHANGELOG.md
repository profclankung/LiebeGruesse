# Changelog

All notable changes to Liebe Grüße – Guild Tools. Newest first.

## [1.5.23] – 2026-12-30

- feat(loot council): Council window – a raider's note stands out: a light bar of its own under the player with the whole text, a speech bubble with the number of notes at every item on the left, and the note of whoever gets the item once more beside the award button
- feat(loot council): History – kept the same in the whole guild by itself: the addons compare it raid day by raid day after login, after a raid and every few minutes, and send each other only what is missing; nothing is overwritten or doubled, never in a fight or a raid group
- fix(loot council): History – gaps are filled: so far the addon only asked for awards newer than its newest one, so an award missed in between never arrived; long answers are no longer cut off after three minutes
- feat(loot council): History – several raids in one evening share one card: the picture is split at a slant between them, with all their names; a click shows the whole evening, the raid list has each raid alone as well
- fix(loot council): History – loot handed out on the way to the next raid counts for the raid it dropped in, not for the next one
- fix(blessings): Bar – tooltips no longer lie over the bar and the players popped out of it: they stand beside both, also with the bar at the edge of the screen

## [1.5.22] – 2026-12-30

- feat(guild auras): Import, Update and Get are real buttons – filled when there is something to import or update; the status next to them is plain text and says "Outdated" when the guild has a newer version

## [1.5.21] – 2026-12-29

- fix(guild auras): Your version – also known when ForeverAuras has no version on the pack itself: from its parts, its link or your last import here; otherwise it says "unknown"

## [1.5.20] – 2026-12-29

- feat(guild auras): New module – officers share auras and groups of ForeverAuras with the guild; everyone sees icon, version and what is new, loads it with a click and decides in ForeverAuras' import window
- feat(guild auras): Works offline – every addon keeps list and auras and hands them on; whoever comes online later gets them from anybody who has them, checked against the sharer's list
- feat(guild auras): Loads fast – about 2 KB a second, and up to six players who have it send a share each at the same time; evenly, so the server never complains, and slower by itself if it does; in the background, so an import rarely needs a wait; never in a fight
- feat(guild auras): Your version – next to the guild's, red when yours is older; while an aura is loading, its row shows how far it is
- feat(guild auras): Who may share – officers pick players in the settings who can share as well
- feat(guild auras): A newer version of a shared aura on your side – a message offers to replace the guild's version with yours
- feat(guild auras): Import test (/lg test auraimport) – sends a small aura through the server back to you and imports it in ForeverAuras, then a second version
- feat(raid analysis): Overview – every raid as a card with its picture: kills, minutes in fights, score and what was weakest; a click opens the raid
- feat(raid analysis): Performance – damage, healing, damage taken, avoidable damage, interrupts and dispels of a pull or the whole raid, from the game's own damage meter; shown, not scored
- feat(raid analysis): Timeline – when each pull was, how long the pauses between them were, and the same raid of the week before next to it
- feat(raid analysis): Gear – who wears something without an enchant or with one for low levels, as worn at the last pull of the raid
- feat(raid analysis): A click on a name opens the raider's card – score of the last raids, the sums of this raid and the whole gear
- feat(raid analysis): Extras – scrolls, alcohol and camp buffs at the pull; shown, not scored
- feat(raid analysis): Enchants can count in the score – off until you give them a weight in the settings
- feat(loot council): The History shows a card with a picture per raid – two raids in one evening are two cards – and leads to the raid analysis of that raid and back
- feat(raid analysis): Raid buffs – a new column shows which raid buffs and blessings a raider did not have at the pull; shown, not scored
- feat(raid analysis): More cooldowns count – Inner Focus, Amplify Curse and Swift Judgement, and the racials Blood Fury and Berserking
- feat(raid analysis): More potions and items known – Mender's and smaller Frenzy potions, mana gems, more bombs and protection potions, low-level elixirs, firestones, spellstones and mage scrolls
- change(raid analysis): No window of its own any more – the key, /lg analysis and the message after a pull open the page in the main window
- change(raid analysis): Pulls table tidied up – even icons, small marks instead of coloured blocks, and lines between before the pull, in the fight and result
- change(raid analysis): Gear – enchants by their name, the weak ones as well; the effect is in the tooltip
- change(raid analysis): Food, scrolls and drinks show the item instead of the picture of their buff; missing raid buffs are grey
- change(raid analysis): Raid Night – the average stands next to the name; alcohol no longer counts as an elixir
- change(raid analysis): Fairer score – defensive trinkets and those with 10 minutes or more show in grey and do not count, a low-level elixir counts half; older pulls are scored the same way
- fix(raid analysis): Possible trinket uses – with two on-use trinkets the short lock they share could be taken for the cooldown, so far too many uses were expected
- fix(cooldowns): Lightning Mastery has a cooldown of 2 minutes

## [1.5.19] – 2026-12-29

- feat(bis): Enchants in the BiS lists – the effect in green under every item, the full name in the tooltip; they come with the website's code, and every spec has defaults for the rest
- feat(bis): Change an enchant – officers and the loot council right-click a slot, search and pick; the change is marked with a dot, goes to the whole guild and stays through imports (Reset brings the website's enchant back)
- feat(bis): The BiS lists that come with the addon are up to date (Fury, Protection Paladin and Shockadin changed) and bring their enchants
- feat(qol): Time to kill – works from the pull on: first number after 2 s, one step a second, a ~ when the target's start is not known, 32 targets remembered, up to 20 minutes; new settings for the first number, uncertain estimates and "TTK" in front
- change(cooldowns): Active buffs removed – the tab, its icons, its tests and its part of the presets are gone; cooldown requests keep their size
- fix(bis): A newer export of the same list version reaches everybody at login

## [1.5.18] – 2026-12-27

- fix(cooldowns): Active buffs – no error any more when you cast Power Infusion, Innervate or a blessing on somebody whose class the game does not say

## [1.5.17] – 2026-12-27

- feat(loot council): Correct an entry – the pencil in the History changes winner and answer later, for the whole guild; for council, officers and the loot master
- change(loot council): Council by rank – a guild with an LC rank has it and the guild master as council, and only they see the loot council page and notes
- fix(loot council): Every drop once – items open in the session or awarded and not handed over yet are not queued again; real double drops and "Award later" still are
- change(loot council): Answers first – the suggested order goes BiS, Upgrade, Offspec, and the BiS lists sort within each answer
- feat(bis & prio): Head of Onyxia counts as its reward – ring, necklace or trinket, whichever is on your spec's list
- fix(loot council): Answer window – no overlapping cards and no error any more once an answered item is awarded
- fix(loot council): Weapons of Forever – druids no longer pass on polearms by themselves, rogues no longer on one-handed axes
- fix(quality of life): Righteous Fury – no false warning in combat while the game hides your own buffs
- fix(professions): Shopping list – emptied or deleted at the Auction House, it is empty in the addon too, and the other way round
- change(professions): Room for the recipe names – the names of the crafters left the row; hover "2 Online" for who that is, a click whispers with the recipe; the shopping list has it too

## [1.5.16] – 2026-12-26

- change(loot council): One window instead of overlapping ones – suggestions with spec icon, P1/P2/P3 badge and reason sit in the council window, beside answer, worn items, won in 30 days, roll and votes
- change(loot council): Items on the left as Open, To trade and Done – each part folds and shows per item what the BiS lists say and how many did not press BiS
- change(loot council): Your answer docks beside the council window – drag it away and it stays there until you click the magnet
- change(loot council): "–" folds the council window into the small loot bar – for council members too; bar and trade timers step aside while the window is open
- feat(loot council): Compact loot bar – one line per item, switched with the small arrow in the bar
- feat(loot council): Trade button – opens the trade with the winner, right click marks the item as traded
- feat(loot council): More in the tooltips – who voted, what a player won and when, and who did not press BiS and what they pressed instead
- feat(bis & prio): Tier tokens count as the set piece of your spec – with badge, suggestions and the piece's name in the answer window
- change(loot council): Fits every size – each list scrolls for itself, a narrow council window shows the items as icons
- fix(loot council): Loot bar at the edge – a small or folded bar can be dragged right to the edge of the screen
- fix(loot council): First answer window – it plays its sound after logging in too

## [1.5.15] – 2026-12-25

- feat(blessings): List every player – a switch in the Blessings window shows all names over their class again for single blessings; red edge = a blessing is missing, grey = dead or offline
- change(blessings): Smart assign – single blessings set by hand stay (small lock) and the rest is planned around them
- feat(blessings): Undo – a button in the Blessings window takes back Smart assign, Clear and loaded presets
- feat(blessings): Spec icons – beside single blessings and in the player lists; unknown talents are looked up while the window is open
- change(bis & prio): The lists that come with the addon are up to date – Shockadin: Cloak of the Unerring, Talons of the Iron Raven and Drazhuul are BiS; Shadow: Vest of Unshackled Beasts
- change(raid analysis): One raid at a time – pick instance and evening, the running or last raid shows by itself; Raid Night no longer mixes two raids, arrows reach every pull, and who is missing or has no addon is told apart
- fix(raid analysis): Nobody missing after a wipe – records were lost when the game reported the fight a few seconds longer, or when the next boss was pulled right away
- feat(ready check): Who has no addon – a line for raid lead, assist and officers names players without Liebe Grüße or with an old version; one click whispers the guild members among them
- feat(guild admin): Clean up bug reports – one click removes solved reports and old ones that did not come back, so new ones stand out

## [1.5.14] – 2026-12-25

- fix(reminders): No Thorns, Righteous Fury, blessings and ready check – buffs the game hides at a boss pull no longer count as missing

## [1.5.13] – 2026-12-23

- fix(blessings): Smart assign – any paladin's click now plans all paladins with the addon, not only the raid lead's; two paladins no longer both keep Kings
- feat(blessings): Smart assign by itself – when a paladin joins or leaves or a class gets a blessing twice (Settings)
- fix(loot council): Re-announce – the answer window opens again for everybody with an open item, also after the time ran out, with the full answer time
- fix(loot council): Start – raiders whose addon did not know the loot master yet get the answer window too
- fix(loot council): Armour, tokens and set pieces your class can't wear – nothing but Pass, also with auto-pass switched off
- fix(loot council): Council window – worn rings, trinkets and one-handers show both icons again instead of "+2"
- change(loot council): Answer window – P1 and P2 items stand out with a coloured tag and edge
- change(loot council): Sessions, awards, votes and answers go out at once and before all other addon messages – they could wait a minute behind the addon's own syncs
- fix(loot council): Who missed the session, an item, an award or extra time gets it by itself within seconds, and everybody's clock shows the same time
- feat(loot council): +30 s – a button beside Re-announce gives everybody more time to answer
- feat(loot council): All loot to me – a switch for the master looter, set pieces and tokens included; what the game does not hand out is tried again and then named in chat
- fix(loot council): Set pieces and other items seen for the first time are handed out and queued when the loot opens – they were left out
- feat(loot council): Suggestion – says for whom the item is BiS but who didn't press BiS

## [1.5.12] – 2026-12-22

- change(blessings): One Blessings window – paladins and classes at a glance; the players of a class unfold under its name, single blessings stand under the paladin who gives them
- change(blessings): Smart assign – two paladins: one gives Kings to everyone, the other Might or Wisdom and the single blessings; three: Kings, Might and Wisdom
- change(blessings): One bar for everyone – raid leads without a paladin see it read-only; minimised it becomes the button, and the “Cast next” key keeps working
- change(blessings): Settings page – six cards that say what is set, the priorities in their own tab
- change(bis & prio): The lists that come with the addon are up to date – Feral DPS: Bands of the Abyss and Moonsplitter Cord are BiS
- fix(bis & prio): BiS & Prio opens and switches much faster – it no longer loads every item of the lists on each click
- fix(bis & prio): BiS per spec – the picture in the middle shows the chosen spec, and the sheet scrolls in small windows
- fix(bis & prio): Items – the Suggestions button no longer covers the item, and an item shows every spec that wants it
- fix(loot council): Delete session – no more error when the mouse is over the button

## [1.5.11] – 2026-12-22

- feat(bis & prio): BiS Manager – choose the weapons of your plan beside the class: 2H, 1H+OH or 1H+1H (only what your spec's list has); a two-hander no longer comes with an off hand, and its gain counts the off hand it replaces
- change(bis & prio): BiS Manager – the biggest upgrades stand one below the other under the model, more of them in a high window, with where your BiS drops; the bar at the bottom is gone
- fix(bis & prio): BiS Manager – the character model is no longer cut off in a wide, low window
- fix(roster): Character models hold both weapons – with two one-handers (BiS Manager, armory) only one of them showed
- fix(bis & prio): BiS Manager – bows, guns and thrown weapons count with the ranged weapon DPS weight, not as a melee weapon
- fix(loot council): Export – item type and slot are filled in again
- change(bis & prio): BiS Manager – with another class the list is called "Worth the most" and shows an item's worth without a plus; the tooltip says how the numbers come about

## [1.5.10] – 2026-12-22

- change(bis & prio): The lists that come with the addon are up to date – new Elemental order for shoulders, hands, trinkets and weapon
- fix(professions): No more short stutter when somebody asks "!lg" in guild chat – the search no longer loads every recipe's item from the server, and the recipe list is only read again when recipes changed
- perf(core): Fewer small hitches – "!pc" questions, the trinket cooldown bar and the raid buff icons only do again what really changed
- fix(raid analysis): Only in raids and at world bosses – a raid group in a dungeon like Blackrock Spire no longer brings its messages, the ready check board or saved pulls

## [1.5.9] – 2026-12-21

- change(loot council): Voting – click a suggestion to vote for it; the answer window sits beside the suggestions and stays movable; "Re-announce" in the head reaches only those who did not answer; tier tokens use the normal BiS · Upgrade · Offspec · Pass buttons; the "council tonight" card is gone
- fix(loot council): The answer window's head no longer runs into the speaker and leaves out item levels for room; the prio band takes two lines instead of cutting names; the Test tab scrolls in a low window and puts the log under the raiders when narrow; test items are ones that exist on Forever
- fix(bis & prio): BiS Manager – the settings rows no longer lie on top of each other; in a slot the comparison and the hint leave room for the list; in a narrow window the tabs get tighter and the phase shows only the circles you can click; the weights scroll in a low window; the Raiders tab opens much faster
- fix(items): Item names the game loads later now show up everywhere once they arrive (no more empty brackets)
- fix(layout): Small windows – shortened texts (card summaries, QoL overview, item names, roles, awards) show in full on hover; the guild name on Professions no longer slides over the list; the notification preview stays in its box and its chat lines no longer overlap; "new since your last visit" in the feed steps aside instead of lying on the filters
- fix(blessings): The test mode no longer stops at smart assign

## [1.5.8] – 2026-12-21

- feat(bis & prio): The guild's BiS lists in game – the Phase 1 lists come with the addon; an officer pastes "Export for addon" from the website and the addon shares newer ones with the guild; an exchange code back for "Import from addon" (raid, gear, awards, answers, suggestions, loot specs)
- feat(bis & prio): BiS Manager – in the main window or its own, with a key; your plan around your model wearing the BiS, Worn · Stored · To get · Open, one strip with BiS pieces, the 3 biggest upgrades and where your BiS drops; the phase as circles 1–5 (earlier phases stay to look back at); your spec from your talents; an alert with sound when a BiS item of yours drops; Raiders tab for the loot council and officers
- feat(bis & prio): Slot view – every item with its gain and where it drops, compared stat by stat with what you wear, a search; suggest an item or drag one to a new place, suggestions reach officers who were offline
- feat(bis & prio): Stat weights for all 30 specs from WoWSims Forever – hit and crit one stat each, haste, expertise, penetration, ranged weapon DPS; the loot council sets them for the whole guild, everyone sees them
- feat(loot council): Prio in the council – a Prio column, the item's tiers, P1 count, the website's raid night rules beside the window; the answer window shows "P1 BiS for you" and opens beside the council window; Loot council › BiS & Prio with lists, who needs what and the suggestions inbox
- feat(loot council): Loot tab with the raid's loading screen as a compact strip with the evening's numbers
- change(loot council): Smoother sessions – votes visible to everybody, "Re-announce" for those who did not answer, won items go into the hand-over by themselves; new defaults: 5 minutes, BiS · Upgrade · Offspec · Pass, own loot into the queue, raid warning; unusable items passed at once
- fix(loot council): Council window – the item list scrolls, "Wears" fills in for unloaded items and tier tokens and shows the worn item on hover; history cards no longer draw the count over the date; less lag from the trade timers
- feat(raid night): Recap after the raid – kills, wipes, your loot and new BiS and the awards in a small window
- feat(tooltips): Your BiS on bosses – hovering a boss shows which of your BiS items it drops (off by default, Tooltips settings)
- change(notifications): Quiet in the raid – level-ups, joins, achievements and the like wait, one message after the raid says what came in; no boss kill message for your own raid, the raid analysis only when something is missing (at most every 5 minutes), the awards not when you run back as a ghost after a wipe
- fix(raid analysis): Trinkets count their real cooldown from the first pull, one used before the pull counts as ready later
- change(help): Help & commands shows the few you need first – the search still finds every one
- feat(greetings): "Liebe Grüße" comes online → "LG" waits as a quick action
- change(addon): Attunements and speedruns removed (saved data stays); about 580 unused texts removed
- fix(characters): "Alts from other accounts" shows each account once
- fix(blessings): No more "forbidden object" error when a fight starts with the game's blessing timers on
- fix(active buffs): A full raid no longer stops the buff lists with "script ran too long"

## [1.5.7] – 2026-12-19

- feat(blessings): Mouse wheel in combat – class rows, players, aura, seal and Oath of Light switch in a fight too; the other paladins hear of it afterwards
- feat(blessings): Real times in combat – the game draws the time left on the players of the pop-out and on seal, Righteous Fury and Oath of Light
- feat(blessings): Presets, bench and keys – save and load the whole plan, leave raid groups out, two keys for "Cast next" and the next normal blessing
- change(blessings): Raid Main Tank (optionally Main Assist) counts as tank; "Announce" can write to a raid warning or a chat channel
- fix(blessings): A player who dies in combat no longer stays green on the bar
- fix(professions): "!pc" in guild chat no longer makes everybody lag – the price check only looks at item names the game already has
- fix(raid analysis): WoW: Forever elixirs, food and potions are recognised; "Well Fed XP Boost" and Noggenfogger no longer count
- fix(ready check): A stone or oil on top of a poison or imbue counts as weapon buff
- fix(loot council): Awards no longer get lost in the guild feed when they arrive before their history record

## [1.5.6] – 2026-12-16

- feat(loot council): Loot goes into the queue by itself – as master looter every boss's loot lands in the item queue; remove what should not go to the council, then start or add it to the running session
- feat(loot council): Sync tab – which setup and loot history you have, send them to the guild, fetch the newest or copy everything as text
- feat(loot council): Item tooltips – who an item is for, how long it can still be traded, the answers so far and who got it before
- feat(loot council): History by raid evening – a card per evening with raid, items and answers, a click shows only that evening; the date stands once per day
- feat(loot council): Not picked up – the winner gets a whisper, a second warning at 5 minutes and "Give to … instead"
- feat(loot council): More export formats – TSV for Excel with item links, TSV for Google Sheets, BBCode SMF and EQdkp-Plus XML
- change(loot council): The answer popup can be resized, the council window opens bigger; a warning when announcements need a raid warning but you have no assist
- change(loot council): The loot master bar scrolls with the mouse wheel and folds up into its head when minimised
- change(settings): Long settings pages get tabs – Simple, All and one per card, the rest under "More"; no preview bands above the Loot council, Blessings, Ready check and Raid menu settings
- feat(raid analysis): Pick the raid night next to the search – Pulls and Raid Night follow it
- fix(raid analysis): Flasks and elixirs are recognised – with the item numbers of this server

## [1.5.4] – 2026-12-15

- feat(loot council): Export for website – every raider with spec, items won in 30 days and full gear (enchants and gems), the item queue and the running session as one text for the loot council website, also before the first boss; old gear can be inspected first
- fix(loot council): The loot mode question no longer sets master loot – set it in the game yourself, so it can always be changed there
- fix(blessings): Smart assign is set once – one paladin gives Kings, clicking again changes nothing, a paladin who missed the plan in a fight no longer undoes it; not in combat

## [1.5.3] – 2026-12-14

- fix(qol): No more short hitches when you change target – the debuff display searched every frame of the game for the target frame
- perf(cooldowns): Finding the group's unit frames makes no more garbage

## [1.5.2] – 2026-12-14

- feat(loot council): Council window 2.0 – items sorted by trade time left (red under 15 min), raiders without an answer on top, rank and "won in 30 days" per player, a Vote button per row, votes hidden until you voted, jumps to the next open item after an award
- feat(loot council): Answer popup 2.0 – a compact card per item with what you wear, the note behind a pencil, answered items fold away, items your class can never use are hidden and passed, a sound when it opens, a note can be required per button
- feat(loot council): Own answer buttons for tier tokens, weapons and set pieces
- feat(loot council): Change an award afterwards – announced, the trade follows the new winner, the history is updated for the guild
- feat(loot council): Winner popup with "Open trade" and the trade time; trade time warning for the loot master and the council
- feat(loot council): Loot mode question when the raid forms (master looter, loot mule, no council tonight), shared council notes, addon version check with whispers
- feat(loot council): History tab with search, filters, a player card and clean up; delete with the bin or by ticking rows (Shift for a range), undo for 10 seconds
- feat(loot council): Test tab – a simulated raid seen as raider, council or loot master, every window with test data, never in the history
- change(loot council): Settings as cards with a preview band – the real popup, council window, winner popup and expiry warning drawn small with your settings – and "Open as raider / council / loot master"
- feat(raid analysis): Raid analysis for officers and the raid lead – every pull at a glance: flask and elixirs, food, weapon oil, potions, trinkets and the big DPS cooldowns (Death Wish, Adrenaline Rush, Arcane Power, Rage of the Farseer …) as icons with uses / possible (Recklessness shown when ready, never scored), deaths and a score; pulls as chips on top; the raid night with tiles, a score per pull and a trend per player; also as an own window with a key; weighting and the potion minimum set by officers for the whole guild; pulls kept as a setting; officers share pulls with whoever missed the raid
- feat(raid analysis): Not-ready board at the ready check – only the cooldowns of your Raid Cooldowns list that are not ready, with the time left
- change(blessings): Smart assign starts fresh – only the classes in your group, higher ranks first, one paladin gives Kings in a raid, every paladin gets an aura (none twice per group)
- feat(blessings): Greater blessings wait until everyone of the class is in sight (can be switched off); renewing picks whoever runs out first
- fix(blessings): The class button of the blessing bar always casts the class blessing – no single blessing in between
- fix(presets): "Your talents changed" no longer shows when you log in on another character – only after a real respec

## [1.5.1]

- fix(qol): Righteous Fury no longer warns about a tank at every boss pull – the game hides other players' buffs in a boss fight
- fix(qol): The loot method text no longer says "Loot: Loot: Group Loot"
- fix(professions): Neck and ring enchants get their slot filter (Neck, Finger) in Guild crafting
- feat(cooldowns): Request a cooldown for yourself with a click – the player sees it as a center flash, one line or icon tag with a sound, several close side by side like the active buffs and as big, the same request again only restarts the shown one; your raid frame shows the spell icon with a glow; look, place, time and the frame icon in the new Requests tab with a live preview; never in the notification history
- change(window): The addon opens on the Roster
- fix(cooldowns): Casts held back in a boss fight are sent again every 3 s until they go out, and every minute your running cooldowns go to the group – a /reload or a lost message no longer leaves a wrong timer
- change(settings): Settings come in cards that say what is set even when closed – two columns on wide windows, the live preview as a band on top, page search behind a magnifier button
- feat(qol): Quality of life starts with an overview – every helper as a card with its switch and settings; each helper gets its icon, a line, "Where it shows" and Preview / Move in its head
- change(qol): Texts, debuffs and auto need are lines that open – switch, name, sample and when; a click opens its settings in three columns (no more right-click popups)
- change(qol): Item manager views as tabs with a "this character only" tag (a click copies another character), cards that fold and say what is set
- change(settings): Notification types are lines that open (pop-up · chat · sound); notifications, quick actions and tooltips show their preview as a band on top; ready check and raid menu settings in several cards
- fix(settings): An open line closes again on a second click; lists use two columns on wide windows; a card alone takes the full width; the page search opens below its magnifier instead of covering the page's own controls; the cooldowns preview no longer shrinks after switching displays
- feat(settings): "Click-through" also on the settings page – only for elements you look at (healer mana, debuffs, texts, time to kill, cooldown displays, active buffs, timers); bars you click keep the mouse
- change(settings): Cooldowns, blessings, ready check and raid menu show their live preview as a band on top (ready check with a sample group, raid menu with its entries)
- feat(profiles): Profiles & Presets – own entry in the menu after Patch notes: profiles, role presets, visibility, backups, share & export as tabs
- feat(presets): Role presets Tank, Healer, DPS and Raid lead – one click sets cooldowns, a new role bar, healer mana, texts and raid tools; moved elements keep their place, a preview shows what changes
- feat(presets): Full backup before every preset switch, restore, import and delete – restore any of them, pin the ones to keep
- feat(visibility): Every element on screen shows solo, in a group or in a raid – always, in combat or out of it (table in Profiles & Presets, right-click in unlock mode)
- feat(setup): Setup asks for your role and sets the preset
- change(cooldowns): In boss fights other players' "ready" cooldowns fade – the game holds their messages until the fight ends; running ones stay exact
- fix(runs): Run sync no longer floods the message queue – at most 24 runs per answer, newest first, none twice to the same player
- feat(movers): Every element on screen can be click-through – the camera turns right through it (element menu, cooldown displays too)
- change(blessings): The overview is a small icon again for everyone – hover shows per blessing who misses it
- feat(blessings): "Cast next" can be set up – on/off, top or bottom, renew below 1–15 min, single blessings too or not
- feat(council): A session can be deleted in the Item Queue tab (trash button next to it)
- change(roster): Gear shows the enchant itself ("Crusader", "Agility +15", "Defense +5, Armor +40") instead of "Enchanted", in compare too
- perf(window): Pages open faster – boxes draw their edges only once they can be seen
- change(achievements): Gravity Tester removed – it counted the wrong deaths
- fix(sync): Messages no longer run into the game's throttle – one a second after a burst, as the game allows
- feat(setup): The setup assistant asks for the look first – Modern or Classic, side by side
- fix(notifications): Guild news arrives sooner – a new event no longer waits behind someone's login sync, and the guild list check skipped in a fight is made up right after it
- fix(window): Going back to a tab of a page group marks that tab at once (not only after a second click)
- fix(colors): The ready check countdown and the quick bar show "accent colour" when they follow the theme
- perf(raid): Healer mana listens to mana changes only while it shows a healer; glows animate at 30 steps a second; measuring makes less garbage
- change(raid menu): "Move elements" and "Open LG" are no longer in the raid menu
- fix(righteous fury): No more "no Righteous Fury" warning while the paladin has it – one buff the game hides no longer ends the search, and a paladin out of sight keeps their last state
- fix(perf): The performance report (/lg perf) names the code of the module folders again instead of "?"
- change(partner guild): The partner guild module is gone – its page, the "Partner" chip in the sidebar, the guild switch in the roster, the hidden channel and key, its tooltip option and commands; its saved settings are cleaned up
- fix(raids): The raids of WoW: Forever count as raids – Barrow Deeps, Mount Hyjal and Onyxia's Lair (also small groups and without the speedrun module); raid nights, raid loot and the raid boards counted them as dungeons
- fix(blessings): In a raid the game keeps as an instance group the blessing bar and Smart assign counted you as solo – every class showed up; now only the classes in the raid
- feat(appearance): New look "Classic" (Appearance › Theme: Modern / Classic, next to the theme in use; the colour swatches are gone) – leather frame, dark parchment, gold edges with ornate corners and trims, the game's serif font for titles, red buttons with a gold bevel and gold text; for every window of the addon (main window, blessing bar, ready check, loot council, popups). The default theme stays
- fix(blessings): A class where everyone present gets a single from you (e.g. Might / Wisdom) no longer shows and casts the class blessing (Kings) – the bar row is about the singles then
- change(statistics): New look of the statistics window – more compact, tabs and Me / Target / Refresh in one row, the four figures without boxes, game icons for the sections and professions (with their skill bars), the name in the class colour
- fix(setup): A first install opens the setup by itself (before: only a chat line, pop-ups are off until the setup)
- feat(ready check): Answer in the ready check window – Ready / Not ready in its footer, the game's own ready check window stays closed (closed or minimised before you answered, the game's window comes back)
- feat(loot council): Raid assistants can start a session too (before: only the loot master and the raid lead)
- change(loot council): No "Request roll" in the menus any more – every answer already brings its own roll (1-100)
- fix(texts): "No Thorns" no longer stays in a fight – the game hides Thorns there, that is no proof any more; your own Thorns on the tank clears the line at once
- fix(quality of life): The settings no longer stick out on the left (cut off)
- fix(professions): Recipe lists sync reliably – every profile says when its recipes were read, so whoever has an older list asks the owner for it (before, a member who missed it only got what the one member answering their login had)
- fix(modules): Switching a module reloads again – the game refused the reload ("ADDON BLOCKED: Reload()"): every reload button now asks for it first in the click, then switches. The power button in the menu follows the module's folder (loaded = on) and always asks; the Modules page follows it
- change(modules): A module that is switched off keeps its entry in the menu (under Inactive) – its power button switches it back on

## [1.5.0] – 2026-12-11

- feat(modules): Every module is an addon of its own (Liebe Grüße folders in the AddOns list) – switched off, the game does not load it at all: no code, no data, no memory; switching asks for a reload (Modules page, the power button in the menu, the guide). Loot council and professions are always on; the cooldown sync of the guild always runs, even with the cooldown displays off
- feat(quality of life): Power button in the menu, like the other modules
- change(cooldowns): New defaults for a first start – layout of raid cooldowns, interrupts and group icons, sizes, scale and fill; Barkskin, Frenzied Regeneration and Challenging Roar for tanks only, Tranquility for healers; active buffs as rows of four 41 px icons, AoE taunts, Divine Protection, Evasion and Retaliation on
- fix(cooldowns): Bars with a border – icon and bar sit inside the frame and on whole screen pixels, so every border is equally thin at any scale
- change(cooldowns): Bars touch – neighbours share one thin border line instead of a gap (the old default gap of 1 goes once; a gap you chose stays)
- feat(death screensaver): Dead in a raid and out of combat, a clown flies over the screen like the old DVD screensaver – gone at once in combat (battle rez, Ankh); a click plays a horn and a line, corners are counted (General settings, /lg dvd test)
- feat(modules): Switch several modules on the Modules page at once – a bar on top lists the changes, one reload for all (or undo); the setup reloads after its first step and goes on with the modules switched on
- change(ready check): No enchant column any more – the window shows what can be fixed before the pull
- fix(ready check): The flask column counts only real flasks (Flask of the Titans …) – elixirs like Noggenfogger no longer count; weapon counts only sharpening stones, weightstones and oils – not a shaman's weapon imbue or a rogue's poison
- fix(windows): Question popups – the title line no longer runs through the close button
- perf(modules): The data of statistics, speedruns, community, loot council, achievements, feature ideas and co-guilds lives in their own saved files – switched off, none of it is loaded
- perf(guide): The guide loads when you open it
- perf(memory): Less saved data – the character sheets keep the last two visits instead of twelve (only those are shown); guild events from a sync no longer sort the whole list each time
- feat(perf): /lg perf mem – where the addon's memory goes: garbage, saved data and running parts, to copy

## [1.4.2] – 2026-12-11

- feat(keys): Own keys for the addon – new tab Keys in General settings: window, move elements, pull timer 10/15/30 and cancel, ready check, council window, blessings; also in the game's key bindings under AddOns
- feat(raid menu): Raid menu – pull timer (10/15/30 or own time, the game's countdown), ready check, role check, blessings, council and more in one small menu; as a button or a bar at a screen edge, sections fold; off by default (General settings › Raid menu, own key)
- feat(profiles): Profiles – several looks side by side (window & look, positions, cooldown displays, blessing bar, quality of life, notifications, raid menu, keys); each character uses one, a click switches without a reload, switch by itself by group or role, backups before import and delete, share as a string or send to a guild mate (General settings › Profiles, keys for next / profile 1–5)
- fix(settings): Tabs of General settings no longer run under the search field – the last ones show as icons when room is short
- fix(active buffs): Aspect of the Pack shows once, on the hunter – not on everybody in range; buffs without an end (Aspect) go to the game's lists in a fight, so switching them off shows there too
- fix(sync): No more "integer overflow" error when guild data holds very large numbers
- fix(characters): Twinks on another account – the request reaches your main even when you never play at the same time; it waits quietly with an online guild mate and is handed over at their next login
- change(characters): "Alts from other accounts" always in General settings – open requests remind you once per login

## [1.4.1] – 2026-12-10

- fix(cooldowns): Active buffs show again – read by the addon out of combat, drawn by the game's lists in every fight; every buff on every member by default (Tanks / All per buff)
- style(cooldowns): Active buffs in fights darken the other way round – the whole icon dark at first, lighter as the buff runs out
- fix(cooldowns): Every cooldown shows for every role again (tank, healer, damage) – Shield Wall of a Fury warrior in the group icons too
- change(qol): Quality of life helpers as tabs on top (a dot for on / off), the item manager's views as chips under the title
- fix(qol): Lava jump only where there is lava (Molten Core, Blackrock Depths, Ragefire, Blackrock Mountain, Searing Gorge, Burning Steppes) and in boss fights only while swimming in it
- change(blessings): Single blessings on top of the assignment window again, above the greater blessings
- feat(blessings): Compact overview (smaller lines, class icons only) and a right-click menu on the blessing icon that opens every part
- change(ui): Sidebar – switched-off modules gathered under Inactive at the bottom, the Guide moved to the footer, tighter top block, no scrolling for a few pixels
- feat(ui): Sidebar links sorted by drag and drop inside their group (Reset sidebar order under General settings)
- style(ui): A green dot next to the tabs of parts that are switched on – cooldown displays, Active buffs, Notifications, Quick actions

## [1.4.0] – 2026-12-09

- change(window): New design – dark frame with steel lines, map header, see-through panels, sharp edges, new switches, sliders and buttons; popups in the same look
- change(pages): Every page redone – roster, partner guild, versions, admin, loot council, attunements, macros, statistics, achievements, quality of life, settings and help
- feat(guide): Guide as a page with chapters per module and a tour that walks once through the window
- change(setup): New setup – everything starts off, you pick what you use, with the real displays as previews
- feat(feed): Likes on every entry, this week in numbers and the most liked entry
- feat(stats): Hours played per week as a bar chart
- feat(characters): Twinks on another account – name your main once, the main confirms
- feat(guild): Price check – ask the guild for an item's auction price, one click answers with the price and the age of the scan
- change(quick actions): Quick actions and notifications are two elements, each moved on its own
- change(blessings): Assignment window and overview in the new design
- change(appearance): Expressway as the default font for the addon's own texts
- fix(items): Items always show their name, never a number – names are remembered across logins
- fix(search): A setting found in the search scrolls to its line and flashes
- perf(patchnotes): Patch notes open fast

## [1.3.4] – 2026-12-08

- feat(attunements): Quest chain progress – who is attuned per raid, everyone's percent and next step
- change(ui): Feed, Achievements, Statistics, Community, Loot Council, Guild admin and Patch notes redesigned – cards, views as tabs on top, guild-best bars and a short what's new
- change(loot council): Ctrl + left-click queues items – configurable, only as master looter
- feat(qol): Taunt texts with target and icon – plus a button on the item bar for the trinket auto-queue
- feat(cooldowns): Active buffs as a tank spell tracker – drawn by the game, a row growing left, caster above; Contingency Plan and Aspect of the Pack

## [1.3.3] – 2026-12-07

- change(guide): New guide window – live cards with your data, one chapter per module, "Show me" and "Try it"
- change(qol): Item manager per character – settings as cards in four views, "Copy from" another character
- feat(qol): Smarter trinket auto-queue – one list per slot, "Now" says what happens next
- feat(qol): Bag trinkets on cooldown – a small bar with the trinkets in your bags that are on cooldown
- fix(qol): Item manager and ready check – wrong trinket effects, tooltip placement and buff icons fixed

## [1.3.2] – 2026-12-07

- change(blessings): Assignment window and Blessings page redesigned – same handling, cleaner look
- change(runs): New overview with a podium leaderboard – plus a smarter run timer
- feat(qol): Screen texts – short warnings such as durability low, taunts, tank died, aggro
- feat(professions): Shopping list tooltips and a slot bar – recipes sorted strongest first
- change(notify): Addon update notices are off by default

## [1.3.1] – 2026-12-06

- change(blessings): The blessing icon opens quick assign with a click – right-click for the full overview
- change(auto need): Item groups with one switch each – Scourgestones on, ZG and AQ items off
- fix(ui): Tooltip error on some buttons fixed

## [1.3.0] – 2026-12-06

- change(modules): One switch per module everywhere – off in setup means gone from the later steps
- feat(unlock mode): "Anchor to…" another element – Escape saves, "Discard" puts everything back
- feat(cooldowns): Templates combine into one display – columns removable, "Ready only" and "Apply look"
- feat(blessings): Blessing overview as an icon like the bell – plus /lg pp for everyone
- change(defaults): Fresh installs start lean – game font, optional bars off until you switch them on

## [1.2.9] – 2026-12-05

- feat(qol): Time to kill – how long until your target dies, with alerts and phase timers
- feat(qol): Reactive abilities – Overpower, Revenge, Execute and more on the nameplate
- feat(glows): Module glows – cooldowns, item manager and "Cast next" can glow
- fix(qol): Lava jump and shared debuffs react only to the right spells

## [1.2.8] – 2026-12-04

- feat(council): Own loot master list – replaces the game's broken "Assign Loot"
- feat(appearance): New Appearance – tabs with live previews, themes as cards, one glow template for all
- change(ui): Window scale – drag, mouse wheel or Shift + wheel zoom about the cursor

## [1.2.7] – 2026-12-04

- feat(achievements): AFK King – minutes in dungeons and raids doing nothing

## [1.2.6] – 2026-12-04

- fix(ui): Dropdowns in option popovers open on top

## [1.2.5] – 2026-12-04

- fix(blessings): Players out of range are skipped – the blessing goes to someone in range

## [1.2.3] – 2026-12-04

- change(reminders): Every reminder switched off once – switch on the ones you want
- change(perf): Performance bar and fight test off for everyone

## [1.2.2] – 2026-12-04

- feat(perf): Performance bar and fight test – the addon's share of frame time, a report per fight

## [1.2.1] – 2026-12-04

- feat(reminders): Each reminder its own – glow, warning time, places and "only before a pull"
- feat(ui): New glows and one look for everything on screen – outline, icon zoom, bar texture, time format
- fix(council): Loot popup settings open again

## [1.2.0] – 2026-12-04

- feat(reminders): Choose your food, flask and oil – right-click the icon, the reminder keeps using it
- fix(ui): Switching pages no longer leaves the old page showing underneath
- fix(features): Feature requests are no longer sent again and again

## [1.1.9] – 2026-12-04

- change(professions): !lg answers link the recipe – its tooltip shows the materials
- fix(cooldowns): Active buffs show first names when the full line does not fit
- fix(armory): Race and gender refresh whenever you see a member

## [1.1.8] – 2026-12-04

- fix(cooldowns): Active buffs keep their icon when the game hides auras in a fight
- fix(ui): Copy windows can no longer be typed over

## [1.1.7] – 2026-12-04

- feat(reminders): Buffs & consumables rebuilt – tiles, live preview, gear texts, glows and places
- change(ui): Compact settings and a smaller window – collapse it, scale 75–200 %, colours as accent, class or your own
- change(ui): Patch notes and setup assistant redesigned – New / Changed / Fixed, steps with Back / Next
- change(runs): Fairer speedrun rules – the first pull starts the clock, joins, resets or overlevelled groups void a run
- fix(cooldowns): Active buffs more reliable after group changes and deaths

## [1.1.6] – 2026-12-03

- fix(professions): A rogue's poisons no longer show under Enchanting

## [1.1.5] – 2026-12-03

- fix(cooldowns): Active buffs show each buff once – with whole names and class colours
- feat(cooldowns): More text settings for active buffs – where names sit, separator, lines and font size
- fix(ui): Notification history and reminder names no longer overlap

## [1.1.4] – 2026-12-03

- feat(reminders): New module Buffs & consumables – icons for what is missing, one click uses it
- feat(macros): New module Macros – smart health, mana, food and trinket macros that keep themselves current
- fix(cooldowns): Tracked spells match the WoW: Forever game data – right durations per rank, Templar's Bulwark in combat
- change(unlock): Every element gets a padlock – open it and drag the element where it sits
- feat(blessings): Live preview of the blessing bar in its settings

## [1.1.3] – 2026-12-02

- feat(qol): New page Quality of life – Righteous Fury warning, target debuffs, lava jump, healer mana, auto need
- feat(qol): Item manager – your trinkets as icons with cooldowns, a swap menu, auto-queue and effect times
- change(ui): New look and motion – controls, colour picker, page icons, windows that rise and fade, smooth scrolling
- feat(unlock mode): New bar with magnet and centre lines – "⋮" menu on every element
- fix(ui): Opening the main window no longer freezes the game – plus /lg perf to find hitches

## [1.1.2] – 2026-12-02

- feat(cooldowns): Active buffs – chosen buffs as big icons with caster › target and time left
- fix(cooldowns): Own casts send the real cooldown, talents included
- change(unlock mode): The addon window closes while elements are placed

## [1.1.1] – 2026-12-02

- change(cooldowns): One page instead of four tabs – a spell can be in several displays
- feat(cooldowns): Adding spells takes one click – horizontal or vertical icon displays
- fix(cooldowns): Icons count down in tenths in the last 10 seconds

## [1.1.0] – 2026-12-02

- fix(cooldowns): Other players' cooldowns show up again in combat
- feat(admin): Guild announcements – write one with a live preview in Guild admin
- change(bugs): Bug reports only via the "Report bug" button – old versions are asked to update
- change(tests): Tests are only for the guild master and officers

## [1.0.99] – 2026-12-02

- change(settings): Every settings page ordered by importance
- feat(cooldowns): Divine Protection tracked – own cooldowns follow your talents
- fix(cooldowns): Cast messages with impossible times are ignored

## [1.0.98] – 2026-12-01

- feat(notifications): Every notification type with its own settings – three looks, live preview, grouping
- feat(quick actions): Own settings page – shares one spot with notifications, login greetings as lines
- feat(council): Loot by session – history, loot master list and hand-over in the trade window
- feat(readycheck): Ready check window – food, flask, oil, enchants, raid buffs and durability for everyone
- feat(cooldowns): Display templates – interrupts at the party frames in one click, new tracked spells

## [1.0.97] – 2026-11-30

- feat(speedruns): Leaderboard grouped by instance – every run with its group, guild share and gap to the record
- feat(speedruns): Run details and a card view – deaths, guild members, DPS and HPS at a glance
- perf(core): Big lists load faster – item names, roster and loot history are worked out once

## [1.0.96] – 2026-11-29

- feat(features): Suggest a feature – a short form, officers see every idea in Guild admin
- fix(craft): Recipe search in big guild catalogs no longer stops

## [1.0.95] – 2026-11-29

- feat(setup): New setup assistant – steps with live previews, "Place it" and progress that is kept
- change(craft): !lg answers wait in the quick actions bar – search is more forgiving
- feat(modules): Notification history is a module of its own

## [1.0.94] – 2026-11-28

- style(window): New window look – big page titles, reworked sidebar, slim scrollbars
- feat(window): New page Patch notes – every version as a folding card
- style(settings): Settings pages, tables and stat tiles in the new flat look
- feat(appearance): New colour theme Tide – the default for new installs

## [1.0.93] – 2026-11-28

- feat(runs): Invalid runs marked – the tooltip tells why, "Show invalid" lists them
- feat(blessings): Smart assign priorities – one order per kind of player, shareable with the guild
- feat(changelog): What's new with coloured badges – features and changes only

## [1.0.92] – 2026-11-28

- change(runs): A verified run is a full clear – records are shared right at the kill
- feat(runs): DPS and HPS of every member saved with the record
- fix(community): /roll on German clients works again

## [1.0.91] – 2026-11-28

- fix(bugs): Every officer gets every bug report – also the ones who were offline

## [1.0.90] – 2026-11-28

- feat(runs): New page Speedruns – run timer with splits, guild records, boss stats
- feat(achievements): New page Achievements – eight tiers from Bronze to Challenger
- feat(community): Raid night boards and Tonight's awards – counted only in guild raids
- feat(bugs): Errors are caught and sent to the officers – bug inbox in Guild admin
- feat(notify): Notification history with a bell – plus version reminders from officers

## [1.0.89] – 2026-11-27

- change(blessings): Smarter assign – every class gets its own blessing first, compact bar view
- feat(quickbar): Quick actions bar adjustable – width, direction, style and order
- fix(cooldowns): Cooldowns stay reliable – after /reload, roster changes and in boss fights
- feat(tests): New Test suite page

## [1.0.88] – 2026-11-26

- style(blessings): Lock button of the blessing bar in the top right corner

## [1.0.87] – 2026-11-26

- feat(blessings): Players under every class – mouse wheel sets a single blessing
- change(blessings): Left click greater, right click normal blessing – full names everywhere
- feat(blessings): Oath of Light button on the bar

## [1.0.86] – 2026-11-26

- change(general): Version number raised – no changes since 1.0.84

## [1.0.85] – 2026-11-26

- change(general): Version number raised – no changes since 1.0.84

## [1.0.84] – 2026-11-26

- feat(blessings): New blessing bar – one button per class you bless, green / yellow / red
- feat(blessings): Quick assign window and single blessings – every paladin and class at a glance
- feat(blessings): Smart assign by spec – talents and role decide what a player wants

## [1.0.83] – 2026-11-26

- feat(admin): New page Guild admin – officer ranks, craft prefix and one council setup for the whole guild
- style(settings): Read-only settings dimmed with a lock – hover shows who may change them
- fix(comm): No more "No player named …" lines when someone just went offline

## [1.0.82] – 2026-11-26

- feat(window): Font size slider next to opacity and scale – new sidebar and colourways
- feat(quick): Quick actions bar for "!lg" – click a line to post the answer
- feat(notify): Editable congratulation and welcome texts with placeholders
- change(council): Loot council page only for guild master, officers and council by default

## [1.0.81] – 2026-11-26

- feat(blessings): Live status in combat – a strip per bar row shows who has your blessing
- change(settings): Every module keeps its settings on its own page – Modules only switches them
- feat(council): Loot history by raid evening – delete an entry, a session or a whole evening
- feat(setup): /lg setup – setup assistant for what is still open

## [1.0.80] – 2026-11-25

- change(craft): !lg between addon users goes through the addon channel – "[Post]" sends it to guild chat

## [1.0.79] – 2026-11-25

- fix(craft): Automatic chat lines stay under the game's limit

## [1.0.78] – 2026-11-25

- change(dungeons): Page Dungeons removed again

## [1.0.77] – 2026-11-25

- change(community): Gravity board and badge removed
- change(craft): After a blocked chat line, !lg answers pause for 2 minutes at most

## [1.0.76] – 2026-11-25

- change(dungeons): Dungeon browser fills only your own group – role filter added
- fix(dungeons): Browser comments shown the way the game shows them

## [1.0.75] – 2026-11-25

- feat(dungeons): "Dungeon browser" button – request to join a listed group with a right-click
- change(dungeons): Guild chat is always read again

## [1.0.74] – 2026-11-25

- fix(craft): A client whose chat line was blocked sits out !lg answers for a while
- feat(test): /lg test chat – shows every addon restriction and the last block

## [1.0.73] – 2026-11-25

- fix(craft): !lg questions still get an answer when one client cannot send
- fix(chat): Blocked actions pause automatic chat lines for two minutes

## [1.0.72] – 2026-11-25

- feat(dungeons): Public group posts and play styles – for filling the last spots

## [1.0.71] – 2026-11-25

- change(dungeons): Reading guild chat is off until switched on

## [1.0.70] – 2026-11-25

- feat(dungeons): Post your group – open spots per role fill and reopen by themselves
- feat(dungeons): The nine new Forever dungeons – guild chat "LFG" lines put players on the list
- feat(search): Search results in two lines – name and where it is

## [1.0.69] – 2026-11-25

- feat(dungeons): New page Dungeons – mark dungeons with role, note and wanted items, see who wants to go

## [1.0.68] – 2026-11-25

- feat(professions): Shopping list tab – materials with need, owned, price and total

## [1.0.67] – 2026-11-25

- change(professions): The shopping list is a cart – every click adds one craft
- feat(crafts): Every !lg answer ends with the material cost

## [1.0.66] – 2026-11-25

- feat(professions): Shopping list for the Auction House – plus "!lg price <item>"

## [1.0.65] – 2026-11-25

- fix(crafts): !lg answers and greetings wait until combat ends
- change(versions): One row per player – alts grouped under their main
- feat(feed): Filter buttons above the feed

## [1.0.64] – 2026-11-25

- style(settings): Settings pages with a head, cards and two columns
- style(icons): Sharp icons at every size
- change(modules): Modules page lists every module with its features

## [1.0.63] – 2026-11-25

- feat(roster): Row tooltip with spec, rank and what is known about the member
- style(professions): Guild crafting grouped – crafters online per recipe
- change(armory): Spec picture instead of a missing model

## [1.0.62] – 2026-11-25

- feat(armory): Members out of sight keep the look the game remembers

## [1.0.61] – 2026-11-25

- fix(armory): A body model instead of an empty box where the client has no models

## [1.0.60] – 2026-11-25

- fix(ui): Small windows – tabs, switches and the page search make room instead of overlapping
- fix(crafts): Recipe search lists every profession again

## [1.0.59] – 2026-11-25

- change(search): A jumped-to setting stays marked for 5 seconds

## [1.0.58] – 2026-11-25

- change(search): The page search only marks matches – tabs show their hits and open by themselves
- fix(roster): Filter menu closes after picking

## [1.0.57] – 2026-11-25

- feat(search): Picking a setting or member jumps there and flashes it
- feat(roster): Your own characters marked – filter by level, class, rank, profession

## [1.0.56] – 2026-11-25

- change(search): Page search in the top right corner of every page – matches marked everywhere
- feat(ui): Empty lists show a hint – long toolbars shrink to icons

## [1.0.55] – 2026-11-25

- feat(search): Search everything – pages, settings, guide, commands, members and recipes (/lg find)
- feat(guide): New guide topics and commands
- fix(lootcouncil): Answer popup error fixed

## [1.0.54] – 2026-11-25

- fix(qol): Auto role no longer flips in battlegrounds or spams the chat

## [1.0.53] – 2026-11-25

- feat(versions): Update notice when the guild runs a newer version – chip in the sidebar, card on Versions

## [1.0.52] – 2026-11-25

- feat(guide): New page Guide – how every module works
- fix(armory): Never shows your own character for others

## [1.0.51] – 2026-11-24

- feat(notify): Officers can pop an announcement for the whole guild
- fix(professions): Rogue poisons are no profession – sync window lists all professions

## [1.0.50] – 2026-11-24

- fix(community): No more error at login – the combat log is no longer used

## [1.0.49] – 2026-11-24

- feat(community): New boards, quote of the week and badges for guild moments
- feat(prof): Guided profession sync – hint after login, one click per profession
- feat(greet): Login greetings in guild chat
- fix(crafts): Recipes of other professions no longer land under enchanting

## [1.0.48] – 2026-11-24

- change(trade): Trade timers only for the master looter by default

## [1.0.47] – 2026-11-24

- fix(lootcouncil): Loot master bar only for the real master looter

## [1.0.46] – 2026-11-24

- feat(feed): Officers can delete feed entries for the whole guild
- fix(blessings): Bar keeps its rows and counts in combat

## [1.0.45] – 2026-11-24

- fix(sync): Shared data is checked – no forged feed, loot or guild firsts
- fix(partner): Partner channel secured with an officer key (/lg bund)

## [1.0.44] – 2026-11-24

- fix(cooldowns): Group frame icons only in a 5-man party

## [1.0.43] – 2026-11-24

- fix(crafts): !lg answers are short – best match and at most two crafters

## [1.0.42] – 2026-11-24

- fix(crafts): !lg understands recipe links and prefixes – exact names answer directly

## [1.0.41] – 2026-11-24

- change(ui): English only – texts, commands and theme names
- change(cooldowns): Raid cooldown and interrupt displays hidden by default

## [1.0.40] – 2026-11-24

- fix(armory): Other members' model shows their own race and gender

## [1.0.39] – 2026-11-24

- feat(crafts): !lg answers link the recipe – its tooltip shows the reagents

## [1.0.38] – 2026-11-24

- feat(blessings): Lock buttons on the blessing bar and trade timers – drag them where you want
- fix(blessings): The bar fills in your blessings on first use

## [1.0.37] – 2026-11-24

- feat(blessings): Blessing bar and planning also when solo
- fix(armory): Model uses the member's race and gender

## [1.0.36] – 2026-11-24

- fix(life): /lg irs opens your life statistics again

## [1.0.35] – 2026-11-24

- change(ui): English texts only, also on German clients

## [1.0.34] – 2026-11-24

- fix(ui): Sidebar fits short windows

## [1.0.33] – 2026-11-24

- fix(feed): Item names instead of raw item strings

## [1.0.32] – 2026-11-24

- fix(ui): No more blank texts right after loading

## [1.0.31] – 2026-11-24

- fix(ui): Shipped fonts used directly – fallback only when needed

## [1.0.30] – 2026-11-24

- change(ui): New "What's new" window – one line per change
- fix(ui): Barlow and all its weights load

## [1.0.29] – 2026-11-24

- fix(ui): Heavier Barlow cuts load in game – font weights switch to Barlow

## [1.0.28] – 2026-11-24

- feat(ui): Font weight "Bold" – graphite base for every theme

## [1.0.27] – 2026-11-24

- change(ui): Lighter graphite colours and a font weight setting
- change(compare): The better side tinted green, item level difference in the middle

## [1.0.26] – 2026-11-24

- fix(ui): No text outside tables in narrow windows

## [1.0.25] – 2026-11-24

- fix(ui): Narrow windows – header, help and roster controls make room

## [1.0.24] – 2026-11-24

- feat(help): New help page – search, quick start tiles, one command table
- feat(ui): Credits page

## [1.0.23] – 2026-11-24

- feat(armory): Compare two members – gear, stats, talents and professions side by side

## [1.0.22] – 2026-11-24

- change(notify): Big groups show one class bar – hover pauses the timer

## [1.0.21] – 2026-11-24

- style(ui): Addon tooltips in the window look

## [1.0.20] – 2026-11-24

- feat(ui): Barlow ships with the addon and is the default font

## [1.0.19] – 2026-11-24

- style(ui): Header map strips fade out – new logo block

## [1.0.18] – 2026-11-24

- style(ui): Framed tables and bronze corners

## [1.0.17] – 2026-11-24

- change(ui): Light flash on the logo line while the window is open

## [1.0.16] – 2026-11-24

- style(ui): New sidebar and slate colours – roster summary strip

## [1.0.15] – 2026-11-24

- style(ui): New look – bronze frame, status buttons, map strips per page
- feat(roster): Spec icons in class colour

## [1.0.14] – 2026-11-24

- feat(notify): Richer toasts – details per event, class icons, timer bar
- feat(ui): "What's new" window after updates (/lg changelog)
- change(notify): Dungeon bosses no longer notify by default

## [1.0.13] – 2026-11-24

- change: License texts moved to Licenses/ – /lg life added

## [1.0.12] – 2026-11-23

- docs: Changelog rewritten as short English lines

## [1.0.11] – 2026-11-23

- fix(trade): Trade time read from the bag tooltip

## [1.0.10] – 2026-11-23

- feat(cooldowns): Click a running cooldown to ask for the real time left
- feat(trade): Close button – times re-read every minute

## [1.0.9] – 2026-11-23

- docs: CHANGELOG.md added

## [1.0.8] – 2026-11-23

- feat(tooltips): New settings page – every line switchable, live preview, Shift-only mode

## [1.0.7] – 2026-11-23

- feat(tooltips): Main professions only

## [1.0.6] – 2026-11-23

- feat(ui): Tooltips at the mouse cursor (optional)

## [1.0.5] – 2026-11-23

- fix(feed): Tooltip errors fixed

## [1.0.4] – 2026-11-23

- feat(armory): Gear slots use the full height

## [1.0.3] – 2026-11-23

- fix(trade): Trade times re-read after login and on hover

## [1.0.2] – 2026-11-23

- feat(armory): Talents on Forever – icons per tree and a mini tree on hover
- feat(armory): Layout like the character sheet – own stats live
- feat(blessings): Mouse wheel cycles blessings

## [1.0.1] – 2026-11-23

- fix(armory): Talents and stats sync fixed

## [1.0.0] – 2026-11-23

- feat(armory): Character view from the roster – gear, model, stats, talents, professions
- feat(blessings): Paladin assignments with live status and a blessing bar
- feat(professions): Crafters on hover and click

## [0.9.2]

- feat(sound): Own quiet sounds with adjustable volume

## [0.9.1]

- feat(loot): More export formats
- feat(cooldowns): Works with any unit frames

## [0.9.0]

- feat(attune): Raid attunements and dungeon keys (/lg attune)
- perf: No idle timers or periodic scans

## [0.8.9]

- feat(cooldowns): Separate icon width and height, icon borders

## [0.8.8]

- feat(cooldowns): Switch displays on and off in the list

## [0.8.7]

- feat(cooldowns): Icons attached to group frames

## [0.8.6]

- feat(roster): Switch between own and partner guild – partner online presence

## [0.8.5]

- feat(profile): Alts found automatically per account

## [0.8.4]

- fix(crafts): Duplicate enchanting entry

## [0.8.3]

- feat(roster): Larger detail panel with gear in two columns

## [0.8.2]

- feat(professions): All transmutes and engineering cooldowns
- feat(loot): Master looter bar only for the loot master

## [0.8.1]

- feat(partner): Partner guild page

## [0.8.0]

- feat(loot): Master looter bar docks to the trade timers

## [0.7.9]

- change(ui): Main window above HUD elements, dialogs above it

## [0.7.8]

- feat(ui): All windows resizable

## [0.7.7]

- feat(loot): Master looter bar tooltips and icons

## [0.7.6]

- fix(ui): "Font not set" when unlocking elements

## [0.7.5]

- feat(trade): Trade expiration timers
- feat(ui): Redesigned unlock mode with arrow-key nudging
- feat(loot): Compact master looter bar

## [0.7.4]

- feat(loot): Master looter bar and options
- feat(cooldowns): Up to 12 columns and display conditions
- feat(professions): Profession cooldowns

## [0.7.3]

- feat(stats): Life stats for targets in their own window

## [0.7.2]

- feat(notify): Notifications page – levels, epic loot, boss kills, firsts, joins

## [0.7.1]

- feat(crafts): Fuzzy !lg recipe search

## [0.7.0]

- feat(stats): Life statistics tab
- feat: /lg test commands for every module

## [0.6.9]

- feat(ui): Unlock mode for all elements (/lg move)

## [0.6.8]

- feat(ui): Drag displays with grid and snapping – modules page

## [0.6.7]

- feat(cooldowns): Custom bars with templates

## [0.6.6]

- feat(cooldowns): Track players without the addon – classic bar look

## [0.6.5]

- feat(community): Officers can remove posts

## [0.6.4]

- feat(crafts): Material costs and price sources
- change(community): Rebuilt board

## [0.6.3]

- feat(loot): Right-click menus for players and items

## [0.6.2]

- feat(loot): Queue from bags without chat commands

## [0.6.1]

- change: Gold planner removed – command help per module

## [0.6]

- feat(crafts): Guild crafting with a shared recipe catalog

## [0.5]

- feat(community): Leaderboards and board
- feat(crafts): !lg recipe answers in guild chat
- feat: Automatic group role, import / export, modules you can switch off
