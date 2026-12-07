# Changelog

All notable changes to Liebe Grüße – Guild Tools. Newest first.

## [1.3.3] – 2026-12-07

- change(guide): New guide window instead of the Guide page – an overview of live cards with your own data, then one chapter per module (steps, your data, the latest real entries, the real previews of the addon (toasts, quick actions, cooldown displays, blessing bar, quality of life elements taking turns), commands as chips, "Show me" marks the real page, "Try it" runs the test and leads back); as big as the screen allows; opened from the window footer (Guide · Commands · What's new) or /lg guide
- change(qol): Item manager per character – slots, lists, queue and look belong to each character (no shared default any more; "Copy from" takes over another character's setup); settings page rebuilt as cards in four views: Bars (slots, size, look, fading, messages, cooldown bar) · Auto queue · Swap menu (how it works, menu, waiting swaps) · Effects
- feat(qol): Smarter trinket auto-queue – one list per trinket slot (a trinket never moves to the other slot; drag a line into the other list to change it); "Now" says per slot what happens next; each line shows the trinket's state (worn, ready, cooldown) and the switches "Keep active" and "Stop here"; your other trinkets go in with T1 / T2 or by drag; no swaps while mounted
- feat(qol): Bag trinkets on cooldown (off by default) – a small bar with only the trinkets in your bags on a real cooldown (the 30 s swap lock does not count), grey with the time left, the soonest in the corner, 2 per line and new lines upward by default (left of the item bar); size, spacing, icons per line, directions, time and grey strength; ready ones with a switch; own mover
- change(qol): Texts – "No Master Loot" only at a boss pull or ready check; text to speech starts off too
- fix(qol): Item manager no longer takes one of your own spells (e.g. Sprint right after a swap) for a trinket's effect – such mix-ups are forgotten
- fix(qol): Item manager tooltips beside the swap menu and the cooldown bar – on the side with more room, no longer over the other icons
- fix(ready check): Buff icons drawn as real icons – no raw "|T…" text when the column is narrow; "Not installed" / "No reply" are now a small icon after the name (hover for which) – the window keeps its width
- fix(qol): Lava jump ignores fire damage over time – Immolate, Fireball, Pyroblast, Flamestrike, Magma Splash and your list, every rank

## [1.3.2] – 2026-12-07

- change(blessings): Assignment window redesigned – same handling as before (players under their class, single blessings in the cells), new look: class colours, paladin cards, actions in the header, sync state in the footer
- change(blessings): Blessings page as three cards – button, assignment strip and blessing bar with picture and switch, their settings below; "Who sees it" (paladins only by default) gives raid lead / assist (or everyone) the same button and strip
- change(runs): New overview and a podium leaderboard – latest run, numbers, recent runs and guild records at a glance; dungeons from level 60 down, places 1–3 as a podium, a click on a run shows its splits; every dungeon with its loading screen from the game
- feat(runs): Smarter run timer – the boss in fight is highlighted with its pull time; pin any run as the reference; a reset or a boss pulled again starts a new run
- change(qol): Quality of life as a list – every helper on the left with its own switch, its settings on the right; the riding gear warning of the item manager moved to Texts
- feat(qol): Texts – short lines on screen: durability low, riding gear and shield on (they stay while it lasts), taunts (yours and the group's, also sent between addon users), your taunt resisted, tank died, no Thorns on a tank (Balance/Restoration druids, tanks shared out between them), aggro, health low, wrong hunter aspect, no Master Loot; each with own text, colour, sound, text to speech, chat line and conditions (combat, group, place, role, class) – one tile per text, right-click for its settings; all off at first, pick them in /lg setup (new step "Screen texts")
- feat(professions): Shopping list tooltips – hover a recipe for the item it makes and its materials, a material for its item (also before the game knows it)
- feat(professions): Slot bar & best first – a row of slots (Neck, Chest, Wrist …) filters gear and enchants; recipes are sorted strongest first (item level, materials, Major > Superior > Greater)
- change(notify): Addon update notices are off by default (also for everyone who had them) – switch them on under Notifications › Addon update available
- fix(ui): Menus and the hover strip over the bell and the blessing button open toward the side with room – never off screen

## [1.3.1] – 2026-12-06

- change(blessings): The blessing icon (like the bell) opens quick assign with a click; right-click: the full overview, for paladins the blessing bar on / off. Paladins always get the icon, also with the bar on (new switch "Blessing icon" in the bar settings)
- change(auto need): Item groups with one switch each – Scourgestones (on by default), Zul'Gurub coins, Zul'Gurub bijous, Ahn'Qiraj scarabs, Ahn'Qiraj idols; the ZG / AQ items leave the own list and are off until switched on
- change(cooldowns): "Apply look from…" next to "Move elements" in the preview – another display's look onto the shown one (was "Apply this look to…" in the fine tuning)
- fix(ui): Tooltip error on buttons whose tip is a single text ("bad argument #1 to 'ipairs'")

## [1.3.0] – 2026-12-06

- change(modules): One switch per module everywhere – Modules page, setup step 1, menu power button and guide read and write the same value; new switches for Quick actions, Tooltips, Attunements and Partner guild; greetings need quick actions (on together, off together)
- change(setup): A module switched off in step 1 is gone from the later steps (quick actions, cooldowns, blessings, helpers rebuild their list); the step on screen stays while its own switch is changed
- change(defaults): Fresh installs start with the game's font (tooltips untouched) – the setup's look step offers the font and its size; blessing bar, active buffs, quick actions bar and the automatic group role start switched off
- feat(blessings): Overview as an icon like the bell (green sparkles, red badge with the missing count, click opens the list) – for raid leaders and paladins whose bar is off; off by default; new setup step "Blessings"
- feat(cooldowns): Every column of a display can be removed – its spells leave the display, the columns right of it move left
- fix(modules): Professions off stops the !lg answers; Feed off records and shares nothing; blessing bar, overview and run timer hide at once when their module goes off
- change(cooldowns): Raid cooldowns start in four columns – Shield Wall, Last Stand, Templar's Bulwark, Divine Shield, Frenzied Regeneration, Barkskin | Blessing of Protection, Challenging Shout, Challenging Roar | Innervate, Mana Tide Totem, Fear Ward, Power Infusion | Rebirth, Tranquility, Lay on Hands (Soulstone, Divine Intervention, Ice Block, Blessing of Freedom and Sacrifice can be added from the list)
- feat(unlock mode): "Anchor to…" in an element's menu – click another element (ours, a cooldown display or one of the UI addon), pick the side: it hangs there and moves along; dragging it keeps the anchor with a new offset; "Remove anchor" lets it stand alone again
- feat(unlock mode): Escape saves and leaves (a picked element is let go first); "Discard" (was Exit) puts back positions, sizes, scales, anchors and cooldown displays as they were when unlock mode opened
- feat(unlock mode): "UI addon" switch in the bar (only with EllesmereUI, off by default) – its elements show in their own colour as anchor and magnet targets
- feat(cooldowns): "Apply this look to…" – one display's look (sizes, texture, font, texts, colours, fades) onto another or all; spells, players, conditions and position stay
- fix(cooldowns): The unlock mode box of a display is exactly as wide as its bars (it was at least 150 px)
- feat(cooldowns): "+ New bar" – templates combine: click several (the number shows the order), "Create display" makes one display with a column per template, named after it; a spell in two templates sits in the first one's column
- feat(cooldowns): Show "All / Running / Ready" per display – "Ready" lists only cooldowns that can be used now, a running one comes back when it is ready
- feat(cooldowns): "Hide my own cooldowns" in Tracker settings – left out of every display, still sent to the group
- feat(cooldowns): Columns on the board can be renamed (click the title; only on the board, for the overview)
- feat(blessings): /lg pp – blessings on screen for anyone: a paladin's bar, for everyone else the overview as a list; again: off
- fix(partner guild): The addon channel waits for the game's channels and moves behind them – General keeps its number
- fix(unlock mode): Changing a width in "Size…" no longer makes the element and the slider jump (the size window stays put); the quick actions placeholder shows without previews
- fix(settings): Lava jump off stops a running bar at once; the bug button hides when switched off; the setup's window scale uses the same range and limit as Appearance

## [1.2.9] – 2026-12-05

- feat(qol): Time to kill – how long until your target dies as one number on screen, with alerts (colour, pulse, text such as "No DW"), phase timers like "Execute 12s", live preview and sample
- change(qol): Trinket auto-queue – "Your trinkets" (worn and in the bags) next to the priority: click or drag a trinket to its place, or drop it straight from your bags
- change(qol): Auto need – Zul'Gurub coins and bijous, Ahn'Qiraj scarabs and idols on the list from the start; "Add ZG and AQ items" puts deleted ones back
- feat(qol): Reactive abilities – Overpower on the nameplate of the mob that dodged, Riposte, Revenge, Counterattack, Execute and any spell you add: an icon on the nameplate and a proc texture, each switched and set on its own (a screen icon too), with glow, countdown and sound
- fix(qol): Lava jump only for lava – in a fight the bar starts only with the lava's rhythm (a second fire hit one tick after the first); a mob's fire spell no longer starts it
- fix(qol): Debuffs – a shared icon shows the spell of the class in your group: only a warlock = Curse of Recklessness instead of Faerie Fire (also Sunder / Expose Armor, Demoralizing Shout / Roar)
- change(qol): Tabs in a new order – Item manager, Auto need, Time to kill, Healer mana, Debuffs, Reactive, Righteous Fury, Lava jump
- feat(glows): Module glows – cooldown displays (ready), item manager (effect up or ready) and "Cast next" can glow; set in each module or all together in Appearance › Glows

## [1.2.8] – 2026-12-04

- feat(council): Own loot master list – replaces the game's broken "Assign Loot": full names in class colours, council winner on top, second click for good items
- feat(appearance): New Appearance – tabs Motion, Theme, Icons, Glows, Bars, Windows, Text and Colors, each with a live preview of the modules it reaches and a line per module (follows the look or keeps its own, Open Settings); themes as click-to-use cards
- feat(appearance): Glows – one glow template (style, Default / Custom / Class colour, settings, preview) applied to all active glows, a module or a single place; new glow styles incl. pixel glow; Reminders and target debuffs pick their glow the same way
- change(ui): Window scale like the UI addon – drag applies on release, wheel 5 % per notch, short glide with the slider staying under the cursor, Shift + wheel in the window zooms about the cursor

## [1.2.7] – 2026-12-04

- feat(achievements): AFK King – minutes in dungeons and raids doing nothing (no moving, casting or fighting; counts after the first minute)

## [1.2.6] – 2026-12-04

- fix(ui): Dropdowns in an option popover (e.g. right-click on a reminder) open on top of it, no longer behind it

## [1.2.5] – 2026-12-04

- fix(blessings): Bar – a player out of range or out of sight is skipped at the click: the blessing, the greater one too, goes to one of the class in range

## [1.2.3] – 2026-12-04

- change(reminders): Every reminder switched off once for everyone – switch on again the ones you want
- change(perf): Performance bar and fight test off for everyone; the fight test now ends with /reload

## [1.2.2] – 2026-12-04

- feat(perf): Performance bar – /lg perf bar shows the addon's share of the frame time, the fps and the fps without the addon, always on screen
- feat(perf): Fight test – /lg perf fight records every fight: summary after it, /lg perf last for the full report

## [1.2.1] – 2026-12-04

- feat(reminders): Each reminder its own – right-click: glow and colour, warning time, places and "only before a pull" (ready check, countdown, pull timer)
- feat(ui): Glows – sparkles, proc loop, rotation ants, classic ants, shine and blackout join pulse, dashes and soft light
- feat(ui): Appearance › On screen – one outline, glow, icon zoom and frame, bar texture and time format for everything the addon shows; what a module sets itself wins
- feat(ui): CPU use of the addon small under the version number
- change(reminders): New installs start with every reminder off – switch on the ones you want
- fix(council): The gear on the loot popup and the setup link open your own popup settings again

## [1.2.0] – 2026-12-04

- feat(reminders): Choose your food, flask and oil – right-click the icon, click the one to use; the icon keeps using it
- fix(ui): Window – switching pages or a module off no longer leaves the old page showing underneath
- fix(features): Feature requests – no longer sent again and again to officers who don't answer; deleted ones stay deleted

## [1.1.9] – 2026-12-04

- change(professions): !lg answers link the recipe – its tooltip shows the materials; no quick actions line when nothing is found
- fix(cooldowns): Active buffs – first names only when "caster > target" does not fit under the icon
- fix(armory): Race and gender refresh whenever you see a member – the model follows a change

## [1.1.8] – 2026-12-04

- fix(cooldowns): Active buffs – buffs known before or during a fight (read, own casts, reports) keep their icon when the game hides auras
- fix(ui): Copy windows can no longer be typed over by mistake; /lg test aurareport opens the last aura report again

## [1.1.7] – 2026-12-04

- feat(reminders): Buffs & consumables rebuilt – three tabs with live preview, reminders as tiles, add from your buffs or bags, right-click to edit
- feat(reminders): Texts on your gear – a text while a shield or an item is worn or missing, e.g. riding gear in a raid
- feat(reminders): Glow and places – pulse, running dashes or soft light with live preview; pick open world, dungeons, raids or PvP
- feat(ui): Colour choice – every colour as accent, class or your own colour
- feat(qol): Item manager order – drag the slots into the order the bar shows them
- change(ui): Compact settings – lower lines, colours in their line, lists as tiles, tabs with a live preview on top, search in one row
- change(ui): Window – collapse into a small piece, scale 75–200 %, drag partly off the screen
- change(ui): Patch notes – every version split into New, Changed and Fixed, short and clear
- change(ui): Setup assistant – one centred window with step dots and Back / Next; new steps for modules, motion and raid helpers
- change(cooldowns): Page in tabs – one tab per display with a live preview of its real look, active buffs and tracker settings
- change(runs): Speedrun rules – the first pull of anyone in the group starts the clock; someone joining, leaving the instance alive, a reset or more than 3 levels above the dungeon voids the run
- change(runs): Record toasts off by default and only for a new best time
- change(runs): Wings known by their room – Scarlet Monastery and Dire Maul show the right wing, reference and limit before the first boss
- change(ui): Padlocks – red while locked, green while open, only in the element's corner
- change(reminders): New defaults – buffs only when missing, weapon oil one minute before it runs out
- fix(ui): Shift-click puts item links into input fields again
- fix(ui): Labels in "⋮" menus no longer run under their slider
- fix(qol): The lava preview runs smoothly
- fix(cooldowns): Active buffs more reliable – right after group changes and deaths in a fight; buffs read one by one while the game hides them
- fix(qol): Target debuffs no longer cause an error while looking for the target frame
- fix(ui): Bigger font size no longer makes settings, tiles and tabs overlap

## [1.1.6] – 2026-12-03

- fix(professions): a rogue's poisons no longer show under Enchanting – a profession window without a name (as WoW: Forever gives it for poisons) is no longer stored; lists stored so before count as enchanting only for players who have Enchanting, and a rogue's own client empties its list

## [1.1.5] – 2026-12-03

- fix(notifications): the history window is wide enough for "Mark all read", "Clear history" and the All / Unread filter – they no longer overlap
- fix(reminders): names under the icons get their own room (icons further apart while names show) – they no longer run into each other
- fix(cooldowns): Active buffs show each buff once – the buff read from the member, the cast seen and the caster's addon report are put together (no more double Innervate, Barkskin …); names are kept whole (first name and surname): "Mily" and "Mily Dreamkeeper" are one character, "Mily Dreamkeeper" and "Mily Starfall" two; a buff without a readable caster takes the caster from the report, only where it is clear whose it is
- fix(cooldowns): Active buffs no longer guess a buff's id right after a cast (could take a stance or another buff); ids guessed by 1.1.4 that are not the same spell are removed
- fix(cooldowns): Active buffs in combat – a group member the game's own lists don't cover (joined during the fight) keeps the addon's icons; after a fight the group is read again (buffs given during it, buffs that ended early); AoE taunts reported by the caster's addon show in combat too
- feat(cooldowns): Active buffs – more text settings: names below, above or right of the icon; the sign between caster and target (>, ->, -, / or the target in its own line), optionally in grey; first names only; 1–3 lines; font size up to 30; outline, colour and offset of the names and the spell name in their "⋮"; the "›" (tiny in the game font) is now a full-size ">"
- fix(cooldowns): Active buffs – names always in class colour (also when a report came before the group was read, and in boss fights where the game hides classes); the "⋮" of the names opens without an error
- feat(cooldowns): the cast message of a buff also carries how long it lasts on the caster's side (his rank) – exact time for Blessing of Protection, Divine Shield …; older versions keep reading the message as before

## [1.1.4] – 2026-12-03

- fix(cooldowns): tracked spells checked against the WoW: Forever game data – Feral Charge uses its Forever id (it was never recognised before), Taunt and Growl 8 s instead of 10 s; every talent value confirmed, talents are now found by their spell id too (any client language); more buff durations built in (Challenging Shout / Roar, Recklessness, Death Wish, Adrenaline Rush, Arcane Power, Rapid Fire, Sprint)
- fix(cooldowns): Active buffs – Templar's Bulwark in combat (boss fights too) comes from the paladin's addon report: its absorb shield carries the spell's own id, which the game's lists never draw in combat; out of combat it is read from the buff – one icon, also when the report names the sender as "Name Realm"
- feat(cooldowns): Active buffs say once in the chat what they learned about a buff the game's lists don't find by its spell (e.g. Templar's Bulwark): its own buff id, or that it carries the spell's id
- change(cooldowns): cast messages in boss fights go out at once while the game lets addon messages through; held until the fight ends only while the game itself reports them blocked or refuses one Other buffs reported by an addon no longer show twice next to the game's own icon (e.g. Barkskin)
- feat(cooldowns): the cast message carries the target of a buff on someone else (Blessing of Sacrifice, Power Infusion …): active buffs show "caster › target" when both have this version; otherwise the caster only
- fix(cooldowns): Active buffs use the WoW: Forever durations of each rank (Templar's Bulwark 8 s, Divine Shield 10 / 12 s, Blessing of Protection 6 / 8 / 10 s, Divine Protection 6 / 8 s, Shield Wall 12 s …) – built in from the spell tooltips
- feat(cooldowns): Active buffs know how long each buff lasts from the spell's own tooltip text in the game (e.g. Templar's Bulwark) – no need to see it once out of combat first; a duration read from the buff itself still wins; /lg test auras lists every duration and where it comes from
- fix(cooldowns): Active buffs in combat – when the game hides buffs and casts, a group member's addon report of a watched buff (e.g. Templar's Bulwark) shows it with its time left; the group is read when a fight starts, so the report finds its sender while the game hides names; /lg test auras counts the reports (no duration known yet, too late, shown)
- feat(reminders): repair (lowest gear durability below a set percent), reagents of your class when you run low (Rebirth seeds, Wild Thornroot, Symbol of Kings / Divinity, Soul Shards, Arcane Powder, runes, candles, Ankh, Flash Powder – only for spells you know), ammunition; weapon oil / poison for main and off hand separately; flask and elixir on by default (they show only when carried)
- feat(macros): Pet Attack / Pet Follow / Mend Pet for hunters and warlocks; own macros of four kinds – items, spell on mouseover, burst (trinkets + spell) and mount (Carrot on a Stick first if you like); own items per class; export / import of your own macros and item lists as text
- feat(reminders): new module Buffs & consumables – icons for what is missing on you or runs out soon (buff food, flask, elixir, weapon oil / stone, your class buffs such as Arcane Intellect, armors, Inner Fire, Mark of the Wild, Lightning Shield, aspects), each one switchable; add your own by item (shift-click) or spell; a click uses the best item you carry or casts the buff; where they show (always, group, instance, raid), hidden in combat, "runs out soon" time, look, live preview; reads only when your buffs, bags or gear change
- change(reminders): only consumables are on by default – your class buffs are listed and can be switched on; food, flask, elixir, oil and your own items show only when you carry one; middle click on an icon hides the reminders until you log out or reload; own page icons for Buffs & consumables and Macros
- feat(reminders): low health warning (also in combat, size and colour) and an optional thank-you whisper when another player buffs you (editable text with {buff}, {player}, {first})
- feat(macros): new module Macros – smart account macros that keep themselves current: Health (healthstone, then potions), Healthstone, Health Potion, Mana Potion, Food and Drink (conjured first, then the best in your bags), Bandage (on yourself), Trinket 1 / 2, Accept; one card each with what it uses now and next, a switch and the icon to drag onto a bar; click a card for the live macro text and its item order – put your own items in front, move or remove them; "New macro" makes your own one from a list of items; changes during a fight wait for its end
- change(unlock): every element the mouse can reach gets the item manager's padlock – it comes out in the corner on hover; open, drag the element where it sits (snaps to other elements, Shift: free), sparkles while dragging; combat and unlock mode close it again. The control strip keeps close, minimise and the "⋮" menu
- fix(cooldowns): Active buffs in combat also find the higher ranks and the WoW: Forever ids of the watched buffs (e.g. Divine Shield rank 3, Blessing of Protection rank 3) – built in from the game's spell data
- feat(cooldowns): /lg test spellids – searches the game's spell data for every WoW: Forever id of the tracked cooldowns, active buffs and reminders (a few seconds, in slices); buff ids are learned for the active buffs at once, the list opens to copy
- fix(cooldowns): Active buffs in combat – a buff whose id differs from its spell (e.g. Templar's Bulwark) is learned out of combat, and the game's aura lists in combat look for that id too; the lists are made before a fight and come up in every fight, not only boss fights; /lg test auras shows the lists, the buff ids they look for and the learned ids
- feat(blessings): live preview of the blessing bar in Blessings › Settings – sample classes and a pop-out with players, following compact view, player buttons, side, times, counts, text looks, self buff icons and scale while you change them
- feat(messages): every message field shows the text as it goes out, with sample values, while you type
- feat(qol): Healer mana – the texts of the post menu can be changed (Quality of life › Healer mana › Messages) with {mana}, {player} and {first}; without {player} or {first} the healer's name goes in front as before
- change(qol): Item manager – the live preview shows only the item buttons, without the swap menu
- change(speedruns): the instance column on the left is wider
- fix(ui): button texts never spill over the edge – a button grows to fit its label; "Single blessing" and "Quick assign" on the blessings page written out in full

## [1.1.3] – 2026-12-02

- change(qol): Item manager – the riding gear warning is an element of its own (top centre by default, its place in unlock mode): "Riding gear equipped" while a riding item is on, hidden in combat; the text can be changed
- fix(qol): Item manager – where the client offers its aura overlay, the running effect of an item is drawn by it (swipe, countdown, edge – also while the game hides aura times); without it the own reading stays
- change(qol): Item manager – effect catalogue: search (item name, item id or buff id), the item name in every row with the ids in a column of their own; "Take buff" only accepts a buff that came with the item's last use; Chained Essence of Eranikus built in
- feat(qol): Item manager – the effect catalogue can be edited in game (Quality of life › Item manager › Effect catalogue): add an item by shift-click plus its buff ids, take the newest buff on you as the entry of trinket 1 or 2 after using it, remove own entries, switch built-in ones off and on; learned buffs show up there too; /lg itembuff <item> <buff ids>
- fix(qol): Item manager – the time of a running effect comes from a catalogue of which buffs each item gives (about 180 items: Forever items with their own buff ids and the classic trinkets), asked one by one from the game; while the game hides aura times the countdown is drawn from a duration object
- fix(qol): Item manager – the time of a running effect also while the game keeps aura times hidden: the game draws the countdown itself (green) over the icon
- fix(qol): Item manager – no error any more when hovering the empty spot of the swap menu with tooltips on; the columns of the menu are filled evenly (5 items: 3 + 2 instead of 4 + 1)
- feat(qol): Healer mana – a click on a line opens a small menu that posts to the group: the percent, mana low, mana good, drinking or out of mana (switchable)
- fix(qol): Item manager – the time of a running effect also for items whose buff is not their own spell: the buff that appears right after a use is remembered for the item (also after /reload); /lg test items shows what it knows
- change(qol): Item manager – the swap menu grows in columns (3 per column, the first item next to the bar; horizontal as an option); the border shows only while the bar is being moved (the game's own sparkling border where it exists)
- change(unlock mode): Shift instead of Alt everywhere – Shift while dropping: no snapping; Shift + drag moves elements outside unlock mode
- fix(qol): Item manager – the time left of a running effect shows again (read through the game's aura lists; the item's spell is looked up again until the game has loaded it)
- change(qol): Item manager – the padlock sits in its own layer above everything (always clickable) and shows an open lock while unlocked; while it is open, gold dashes run slowly around the bar, a drag snaps to other elements (Shift: free)
- style(qol): Item manager – the swap menu as a dark panel with a thin gold edge, icons with their quality colour and small gaps; the first spot (dark with a red cross) takes the item off into the bags; items in the menu that cool down are greyed with the time until they are ready
- feat(qol): Item manager – while an item's effect runs (the buff its use gives) its time left shows in green; while it cools down the icon is greyed with the time left
- feat(qol): Item manager – text alerts: "<item> on cooldown (1:23)" for a moment after clicking an item that still cools down, "Ride gear on?" while a riding item (Carrot on a Stick …) is equipped and you fight or are in an instance without a mount (each one switchable, size, outline, colour and place in its "⋮")
- style(qol): Item manager – icons side by side without a gap by default (adjustable), a light hover on every icon, the swap menu as a dark panel with a gold edge, the padlock as a gold lock on a round dark plate and a dashed gold edge around the bar while it is unlocked; the bar stays on the screen
- fix(qol): Item manager – a click on an icon uses the item again (the game fires action buttons on key down, the icons only listened to key up)
- feat(qol): Item manager – a padlock in the corner while the mouse is over the bar: open, drag the bar where you want it, it snaps to other elements and the screen's centre lines (Shift: free); while it is open the icons do not use items
- change(qol): Item manager – the time left shows as 9:31 while a cooldown runs (1:02:05 over an hour), items in the swap menu have an edge in their quality colour, the waiting item sits inside the icon's corner
- change(texts): no other addon is named in the texts and notes any more
- feat(qol): Item manager – your equipment slots as icons (trinkets by default, any slot per profile; one profile per character, DEFAULT as fallback): left-click uses the item, cooldown swipe and time also in combat, hovering opens a menu with the fitting items from your bags (side, size and icons per line adjustable), a click equips it; swaps in combat, while dead or with something on the cursor wait and run as soon as possible (also after /reload), right-click cancels a waiting swap; one trinket menu (left-click trinket 1, right-click trinket 2); trinket auto-queue with a priority list (Alt+click in the menu or the list on the tab) and a cooldown threshold; fade until mouseover, fade out of combat, empty slots, ready flash, tooltips and chat lines optional; live preview and its own place in unlock mode
- style(appearance): Motion as cards side by side – "IN USE" above the active one, title and pace, a preview (menu, bar, counting numbers, windows) that plays the pace, what it does and a button
- change(qol): stacks on the debuffs on the target are 10 px and 4 px to the right by default
- fix(ui): opening and closing the main window froze the game for about 4.5 s (found with /lg perf) – the fade ran as an animation on the window itself, which the game had to apply to all of its pages (over 4000 frames and 20000 texts); windows and pages now fade with a single cover in the window colour on top, the window itself is never animated
- style(unlock mode): the switches spread evenly over the bar – between Exit and the crest, and between the crest and Done
- feat(perf): /lg perf finds hitches – every frame over 50 ms with the addon code that ran in it; the report also counts the main window's frames and the biggest built pages
- style(ui): new colour picker – saturation field, hue bar, opacity bar, New / Prev, Hex, cancel / OK and the last ten colours
- style(ui): rounded boxes stay sharp at every size (colour swatches, check boxes, slider track); segmented choices, filter chips and input fields in the new look
- style(ui): the active page in the menu has no halo any more – accent icon, fade and bar
- fix(unlock mode): the crest sits above the bar; the bar grows with its switches so nothing overlaps Exit or Done
- feat(perf): /lg perf – records 15 s (or /lg perf 30) what the addon spends time on: frame updates, events, timers, layouts, page builds and theme repaints, each with the file and line, calls, total and worst time; also frame rate, memory growth, running tweens and the animation loops that play – the report opens in a window to copy and paste
- change(tests): one test per module – /lg test blessings, cooldowns, council, readycheck, qol, notifications, runs, trade, community, partner, move, update open the page and show everything of it with sample content; the test page lists only these (the detailed tests stay for debugging, /lg test list all)
- feat(ui): power button in the menu for every module that can be switched off; a switched-off module stays in the menu, dimmed
- style(ui): menu rows and icons smaller again, the active page's icon in the accent colour with a soft halo instead of the big glow
- style(ui): page icons everywhere – guide topics, help cards, setup steps, the sidebar chips and buttons that open a page show the page's menu icon
- fix(cooldowns): icons at the group frames and in the displays sit on whole screen pixels – the gaps between them are all the same (also the debuffs on the target)
- change(ui): click to edit removed
- fix(ui): opening and closing the window no longer freezes the game for seconds – windows fade and rise a few pixels instead of growing (growing made the game draw every text again at each size)
- feat(ui): scale sliders glide – cooldown displays, blessings, ready check, run timer, trade timers, loot master bar, quick actions and every element scaled in unlock mode
- feat(ui): switching views fades the new view in everywhere – segmented choices (e.g. the loot council views) and filter chips, like tabs already did
- style(ui): controls in a new look – rounded buttons (grey with white edge, main buttons with accent edge and text), dropdowns and their menus (26 px rows, check boxes for multi-choice), pill switches with a round knob, round slider knob with a thin track and number box, colour swatches with a white edge, round "⋮" dots
- style(unlock mode): new bar – a dark band across the top with slanted ends and an accent line, the guild crest in the middle, switches with icon and state (previews, grid lines, snap to grid, magnet), grid size, reset, info, Exit and Done; it slides in from the top, the grid lines are in the accent colour and the screen dims a little
- fix(modules): module icons no longer overlap the names; they are the same icons as in the menu
- style(ui): page icons redrawn as one set – one clear symbol per page without extra badges (Blessings: sparkles, Cooldowns: hourglass, Loot Council: scales …)
- style(ui): menu icons a little bigger and more room between the rows
- change(ui): the "⋮" in the main window header is gone (unlock mode, appearance, setup and patch notes are in the menu)
- perf(settings): the dot of a changed setting pulses a few times when it appears and then stays still instead of pulsing forever
- perf(qol): the Righteous Fury check runs only while the warning is on and you are in a group
- change(speedruns): Leaderboard in three columns – instances on the left (Dungeons | Raids, record and your PB in every row, "No runs yet" dimmed), one instance at a time in the middle (record big with your best and the guild's runs, slim top 10 with class tiles, ★ = runs with you, deaths, date; Guild | With me and "Show invalid runs" as the only switches), the picked run on the right (splits as pace bars – green left = faster, red right = slower –, group with DPS/HPS, Share); the cards view is gone
- change(speedruns): My runs – a banner while a run is going (time and gap to your best), four tiles (full clears, personal bests, guild records, flawless) and the runs grouped by week with "vs your best" and the reason of invalid runs in the row
- change(speedruns): Bosses grouped by instance with the kill rate as a bar, pulls, wipes, fastest and first try; filter Dungeons/Raids and This character / All characters; "Last kill" is gone
- style(settings): the dot of a changed setting lights up when it appears and sends out a pulsing ring of light (it stays still with motion "Off")
- feat(unlock mode): the screen's centre lines pull too – an element's centre or edge snaps onto them (the grid snapped the top left corner, so centring depended on the element's width)
- change(cooldowns): icons at the group frames have no box in unlock mode any more – they follow the unit frames (the box only shows while no unit frame is found)
- change(minimap): right-click starts unlock mode, Ctrl + right-click opens the settings
- style(ui): menu rows a little taller with more room between the groups
- style(ui): new page icons – every page of the menu has its own icon; the active page's icon glows in the accent colour, the active tab has a soft accent glow above its line
- feat(settings): a colour picked in a "⋮" goes back to its default with the arrow next to the swatch
- feat(notifications): bell badge – number (size, outline, colour) and badge colour; bug button – text (size, outline, colour) and edge colour ("⋮" next to the settings)
- feat(notifications): "⋮" text options – title line ("⋮" at Width) and main text ("⋮" at Scale): size, outline, colour, for all three looks
- feat(quick actions): "⋮" text options for the title line and the second line (size, outline, colour, X/Y); own accent and background colour (the reset dot follows the theme again)
- feat(blessings): "⋮" text options on the blessing bar – player names (class colour or own colour), times and counts (size, outline, X/Y); overview – class names, badge number, counts and times
- feat(trade timers): "⋮" text options for title, item names and time left
- feat(council): text size and "⋮" (outline, colour) for the answer popup's item name and timer and the loot master list's item names and state line
- feat(readycheck): class-coloured names can be switched off (own colour), colour, size and outline of the "x/y ready" count and the countdown
- feat(settings): more text options – the "⋮" of a text now also sets its outline (thin, thick, drop shadow, none) and its colour: quality of life helpers (Righteous Fury warning, debuff time and stacks, lava label, time and JUMP text, healer names – class colour switch – and percent), the time on active buffs and the time on the run timer (size, outline, colour)
- feat(appearance): surface tone – Warm (a calm warm tint, default), Neutral (plain grey) or Theme (as the theme draws them); colours picked by hand stay
- feat(unlock mode): magnet – dropped elements snap to the edges and centres of the nearest element (left/centre/right, top/middle/bottom, 8 px), ours and those of your UI addons (unit frames, action bars, resource and cooldown manager bars, raid frames, meters); accent guide lines and a pulsing outline on the target show it while dragging; "Magnet" switch in the unlock bar, Alt: free
- style(ui): switches glide between off and on; round "⋮" dots
- fix(ui): window scale and font size change only after the slider is let go (also with the mouse wheel: a moment after the last notch) – the window no longer grows away under the cursor
- change(ui): motion paces feel different – Relaxed: windows rise softly, everything slow in and slow out; Snappy: short and crisp, windows pop open with a small bounce, menus snap down, bars overshoot a touch
- feat(ui): windows open with motion – they rise and fade in, the cross and "Close" fade them out (Escape still closes at once; off with motion "Off")
- feat(ui): "⋮" menu on every element and window – on the hover strip of HUD elements (options, size, lock, minimise, reset position, close), next to the cross of separate windows (reset position and size, close) and in the main window's header (unlock mode, appearance, setup, changelog, reset window, reload)
- feat(qol): new page Raid tools › Quality of life with one tab per helper – each with a live preview that stays at the top of its tab while you change the settings, "Preview" (sample content on screen for 20 s) and its own place in the unlock mode; every helper starts switched off
- feat(qol): Righteous Fury warning – "Name: no Righteous Fury!" when a tanking paladin of the group has none (tanks, every paladin or names; only in combat, delay, text size, colour, sound, read aloud); while the game hides other players' buffs the last known state stays
- feat(qol): Debuffs on the target – one icon per kind of debuff on a hostile target (missing ones only when a class in your group can put them on), the debuff's own tooltip while it is on, bright with its time while on, grey while missing, a pulsing border when it runs out; debuffs that do the same share one icon (Sunder Armor and Expose Armor, Faerie Fire and Curse of Recklessness, Demoralizing Roar and Shout); on by default: armor reductions, Faerie Fire / Curse of Recklessness, Curse of the Elements, Judgement of Wisdom, attack power and attack speed reduction; to switch on: Dust Cloud, Hunter's Mark, Judgement of Light / the Crusader, Insect Swarm, Shadow Weaving, Improved Scorch, Winter's Chill, Improved Shadow Bolt, Stormstrike and Scorpid Sting; names in the client's language; time and stacks can sit anywhere on or next to the icon with their own size ("⋮" next to the setting); any debuff can be added by spell ID or name, as an own icon or into a group, and the order is changed by dragging the rows; the game finds the tracked debuffs on the target itself and draws icon, time and stacks – also while it keeps auras secret; sits above the target frame by default (Blizzard's or a unit frame addon's, found by itself; side and offset adjustable)
- feat(qol): Lava jump – a lava hit starts a bar "Next lava tick"; jump at the green mark and the tick misses you – a bouncing "JUMP!" with an arrow (and a sound if chosen) tells you when; in the lava it keeps counting (interval, mark, size, colours, place and size of the texts, debuffs to ignore)
- feat(qol): Healer mana – one line per healer of the group with class icon, name, mana bar and percent; dead and offline healers marked, healers out of range fade, a drink icon with a slowly running border shows who drinks (border running lines, pulsing or none; colour, speed, number and thickness of the lines); works while the game hides the values (healer role, healing classes or names; width, line height, colour, opacity of bar and background for transparent bars, grow direction, place and size of the texts)
- feat(qol): Auto need – items on your list (link, ID or name) are rolled Need right away and the "binds when picked up" question is answered by itself
- feat(tests): /lg test debuffs lists what the game tells about the target's debuffs; /lg test qol – Righteous Fury warning, debuffs on the target and the lava bar with sample content
- feat(ui): smooth scrolling – the mouse wheel glides through pages and lists instead of jumping (at once with motion "Off")
- feat(ui): window size changes glide, the window grows and shrinks around its centre
- feat(ui): "NEW" next to pages that are new or changed until they are opened once
- change(settings): options that belong to a switch sit in its "⋮" menu – opacity of missing debuffs, out-of-range fade, the jump text's size and colour, the opacity of ready and stale cooldowns, the name format and class colours of active buffs, the size of their time; the search still finds them
- change(ui): Appearance sits at the top of the menu between General settings and Patch notes and has tabs – Style, Window, Motion and Colors; Motion shows one card per pace (Off, Relaxed, Snappy), each playing its own motion, with "Use" to pick it
- feat(settings): settings that differ from their default show a small glowing dot next to their name – a click on it sets the default again (quality of life helpers, cooldown displays, appearance)
- fix(ui): changing the window size no longer throws an error
- change(unlock mode): popups that are moved where they appear (loot council answer popup, test popup, error notice) no longer show a placeholder
- fix(feed): epics taken from the mailbox no longer count as loot (feed, statistics, council queue)
- change(community): the fail-pull vote after a wipe is gone (square, vote, board, badge, setting, test)
- fix(unlock mode): unlocking no longer ends a running /lg test cd
- feat(cooldowns): Active buffs while the game hides auras – the game's own aura lists find the chosen buffs on every group member and draw icon, time and swipe (target and time right; the caster stays unknown)
- feat(cooldowns): time and name on cooldown icons and the time on active buffs can sit anywhere on the icon with their own size and offset ("⋮" next to the setting)
- feat(cooldowns): soft fades – entries dim and brighten smoothly and displays fade in and out instead of popping (on by default, per display; off with motion "Off")
- fix(cooldowns): no error when another addon's unit frames have hidden sizes (looking for the party frames)

## [1.1.2] – 2026-12-02

- feat(cooldowns): Active buffs – own entry in the display list: chosen buffs as big icons while they run, with caster › target and the time left (tank cooldowns, AoE taunts, immunities and blessings, Innervate, Power Infusion, Evasion …); read from the group's buffs, from the casts while the game hides them
- feat(cooldowns): Active buffs settings – order (ends first / ends last / as listed), orientation (one under the other by default), icon size, spacing, buffs per line, names (caster › target, target or caster), class colours, spell name, time, clock swipe, border, opacity
- feat(cooldowns): Active buffs – "Add spells" adds any buff, from the list or by spell ID / name; a click switches a buff on or off, right-click removes an own one
- feat(tests): /lg test auras – records what the game hands out about the group's buffs and casts in boss fights, other combat and out of combat
- fix(cooldowns): your own casts send the cooldown the game shows (talents included) and remember it for when the game hides it
- feat(cooldowns): players without the addon – casting again before the timer ended teaches their talented cooldown (resets like Preparation are not learned)
- change(cooldowns): ready bars in boss fights fade to 50 % instead of 10 % by default
- style(notifications): announcements show a "!" tile instead of the logo
- change(unlock mode): the addon window closes while elements are placed and opens again when they are locked
- fix(unlock mode): with "Previews" off the elements no longer show their sample content
- fix(settings): long labels take a second line; in narrow panels the label sits above the control instead of being cut

## [1.1.1] – 2026-12-02

- change(cooldowns): one page instead of four tabs – pick the display on top (with on/off, new, delete), its spells on the left, and one panel on the right that shows what you clicked: the display's settings, a spell's settings, the spells to add or the tracker settings
- feat(cooldowns): a spell can be in several displays at once – the group icons now hold every class's own cooldowns (raid cooldowns and interrupts included), one column per class
- feat(cooldowns): adding spells takes one click – click a spell in "Add spells", or type a spell ID into its search and press Enter (also spells that are not in the list yet)
- feat(cooldowns): the layout keeps every spell's name – columns wrap into rows under each other instead of getting narrow; columns of one class show the class as their title
- feat(cooldowns): double-click a spell in the layout to hide it on screen – it stays greyed out in its place, double-click shows it again; hover + x removes it from the display
- feat(cooldowns): icon displays can be horizontal or vertical – at the group frames, one row (or column) per player and the plain grid; "Icons per line" sets where it wraps
- feat(cooldowns): spell settings show which talent shortens the cooldown and its value per rank
- fix(cooldowns): icons count down in tenths in the last 10 seconds (they jumped a whole second before)
- fix(cooldowns): own spells added by ID no longer sit at row 99 – they go to the end of their column
- change(cooldowns): own displays from a template are arranged like every other display (their own spell list is carried over)

## [1.1.0] – 2026-12-02

- fix(cooldowns): cooldowns of other players with the addon show up again – addon messages were held back during any combat, so casts in a fight never reached the group; now only a real lockdown of the game (e.g. a boss fight) holds them, and they go out right after
- fix(cooldowns): own casts are picked up through an event registered for your character only – the general cast event may not reach addons in dungeons
- fix(loot): bag scans for trade timers and the loot council no longer stop with "script ran too long" – items that are not bound are skipped and items without a trade time are read only once
- change(cooldowns): your own cooldowns come from a fixed table (base cooldown, shortened by your talents) and the message goes out right at the cast; only during a boss fight it waits and goes out when the fight ends
- feat(admin): new tab Guild admin › Announcement – write a guild announcement with a live preview in your notification look, "Show on screen", and the last announcements of the guild; /lg announce without text opens it
- change(notifications): the announcement composer left Settings › Notifications (a button there opens the new tab)
- change(tests): the test suite and every /lg test command are only for the guild master and officers
- change(bugs): bug reports only go out through the "Report bug" button – the "send at once" option is gone; they reach every officer online and wait for those offline until they log in
- change(bugs): reports from an older version than the newest in the guild are not taken – the reporter is asked to update first
- fix(quick actions): item names no longer show the colour code as text in front of them
- feat(tests): /lg test cdinfo also shows where you are (instance, lockdown, active restrictions) and the addon messages – cast messages sent and received, refused by the game, hidden incoming, messages heard per addon
- change(professions): profession cooldowns (Cooldowns tab, /lg profcd, "My profession cooldowns ready" notification) removed

## [1.0.99] – 2026-12-02

- feat(cooldowns): Divine Protection is tracked
- change(cooldowns): settings ordered by importance – new "General" tab for tracker on/off, click actions and how data arrives; each display goes display → when to show → size & position → players → text → colours → fine-tuning
- change(notifications): settings ordered by importance – general, which types, per type, chat lines, look & behaviour, position, samples; bug reports, ideas, update reminders and announcements at the end
- change(council): loot council settings start with the shared guild setup (members, rules, answer buttons, announcing), your own options follow
- change(blessings): blessing bar and its layout in one block; raid-lead overview below the paladin settings
- change(settings): General, Appearance and Quick actions pages ordered by importance – your characters and role first, the shared spot before the look
- change(tests): the test suite opens on "Most important" – one or two tests per area with a short line on what each checks; everything else under "All tests"
- feat(tests): /lg test talents – what the game's talent and cooldown functions return for your character, in a window to copy
- fix(cooldowns): your own cooldowns follow talents (e.g. Improved Shield Wall, Sacred Duty) while the game hides the real value; the last value read from the game is remembered per character until talents change
- fix(cooldowns): cast messages with impossible times are ignored

## [1.0.98] – 2026-12-01

- feat(notifications): every notification type has its own settings – on/off, pop-up, chat line, sound, duration, look, highlight colour, congratulate button and filters
- feat(notifications): three looks – compact line, card and highlight; max level and Artisan in orange, guild firsts in gold with a light burst and confetti
- style(notifications): cards and highlights in the new look – the name in big letters, the type icon in colour and the logo as a faint watermark
- feat(notifications): live preview on the settings page with sample toasts, quick actions and chat lines – updates with every change, "Show samples on screen" fires them at the real spot
- feat(notifications): group similar notifications (×3), pause on hover, hold during combat, highlights only (or none) in dungeons and raids
- feat(notifications): layout options – how many at once, grow up or down, spacing, width, scale
- feat(notifications): chat line format – addon name, type or icon + type
- feat(notifications): achievements, speedrun records, raid awards and updates follow the per-type settings
- feat(quick actions): quick actions and notifications share one spot in unlock mode ("Notifications & quick actions") – quick actions above or below, adjustable gap
- feat(quick actions): own settings page (Settings › Quick actions) with a live preview, "Show samples on screen" and "Place it"
- feat(quick actions): options per kind of line – guild and whispered questions, answers to post, suggestions: on/off, own time, sound, one click or confirm first, suggestions at most (1–5)
- feat(quick actions): line height normal/compact, hide in combat; look options (direction, style, lines at most, width, spacing, scale, time line, dismiss button, "+n more") all on the page
- change(quick actions): Professions › Settings keeps only a link to the new page; unlock mode "Element options" opens it
- feat(setup): the notification and quick actions steps show the new looks and the shared spot
- feat(council): loot page organised by session – Session, Looted and Loot history views with search (item or character) and Last raid / All
- feat(council): loot history shows date, character, need badge, boss and trade state with the trade time left
- feat(council): loot master list – every item of the session and tonight's awards with winner, trade time left, traded / no award / open answers, tick-off box and "x/y given"
- feat(council): hand-over list next to the trade window with each won item's trade time and "Add to trade"
- feat(council): won items go into the trade by themselves when the winner trades you (option, on by default; never in combat, at most six)
- feat(council): awards are ticked off as traded when the trade completes, and the loot history shows it for the whole guild
- feat(council): roll button in the answer popup only when the loot master asks you to roll for that item – the roll is your click, nothing rolls by itself any more; and "Pass all"
- style(council): answer popup and council window in the new look – big numbers for time, items and answers, time bar, colour dots, accent line under your answer
- change(council): answers can be changed in the popup until the item is given out
- feat(readycheck): ready check window – every group member with ready state, food, flask/elixirs, weapon oil, missing enchants, raid buffs and durability
- feat(readycheck): summary row shows at a glance whether everyone has food, flask, enchants and each raid buff
- feat(readycheck): durability and weapon oil come from each player's own addon; players without it show "Not installed"
- feat(readycheck): opens for leader/assist or always (setting), closes by itself after the check, movable, resizable, scalable; /lg ready shows the last check
- feat(readycheck): new page "Ready check" with the last check and its settings; switchable on the Modules page
- feat(cooldowns): new displays start from a template picker with a small preview – interrupts at party frames, interrupt bars, raid defensives & externals, battle res & soulstones, tank cooldowns, healer cooldowns, crowd control & utility, taunts, immunities, my own cooldowns
- feat(cooldowns): one-click "Interrupts at party frames" – each party member's interrupt sits left of their unit frame, bright when ready, dark with the seconds left on cooldown (5-man party only)
- feat(cooldowns): new tracked spells Feral Charge, Taunt, Growl, Mocking Blow, Divine Favor and Reincarnation (only shown where you add them)
- feat(cooldowns): option to darken icons while on cooldown
- feat(cooldowns): other players' cooldowns fade while the game blocks addon messages (boss encounters, combat); running timers keep counting, entries brighten again with fresh information – option per display, off by default
- change(cooldowns): previews (preview button, unlock mode, setup) show only a few sample entries per display
- change(cooldowns): two displays attached to the same group frame sit side by side instead of on top of each other
- docs(cooldowns): settings explain how cooldown data arrives and what happens while addon messages are blocked
- perf(cooldowns): no timer runs while nothing is on cooldown; icons update once a second, only while one is running
- feat(cooldowns): new default spots – raid cooldowns top left, group icons left of the party frames, interrupts right above them
- feat(cooldowns): group icons one row per player (name in class colour, larger icons, seconds on cooldown), previews show only a few
- feat(cooldowns): display options "hide while nothing is on cooldown", "max entries", sort by class; player filters for every display
- change(cooldowns): solo is a setting of each display (global "show outside of groups" removed); settings grouped into "When to show" and "Players & sorting"
- feat(blessings): blessing overview for players who are no paladin (raid lead) – one line per class with the planned blessings and how many have them, who gives what and who misses what in the tooltip
- feat(blessings): the overview minimises to a badge – a tick when every planned blessing is up, otherwise red with the number of missing blessings
- feat(statistics): "Statistics" button on the character pane – the life statistics open docked to its right side and close with it; drag the window away to detach it, the link button docks it again
- feat(feed): an icon per kind in front of every line (level, guild first, item in its quality colour, boss, profession, new member), spec icons in front of names, time on the right
- change(feed): dungeon boss kills no longer land in the feed – only raid bosses
- change(roster): level in front of the character name (also in the partner guild list)
- change(armory): players with a name plate on screen count as in sight – the real model with gear shows
- change(bugs): bug reports and feature requests go out at once – also right when an officer comes online, not once a minute
- feat(readycheck): every cell has its own tooltip – hovering food shows only the food, buffs only the buffs; only the hovered cell lights up
- fix(notifications): notifications waiting for the end of a fight could stop with "script ran too long" when the next fight started right away
- feat(unlock mode): placeholders show the name, the size (width × height) and coordinates while picked or dragged; gear opens the element menu
- feat(unlock mode): "Previews" switch in the unlock bar – faint previews of the elements in their placeholders (off by default)
- feat(unlock mode): hold Alt while dropping an element to place it freely without snapping (also with an element's own lock)
- feat(hud): control strip on hover (minimise, options, lock, close) for run timer, trade timers, loot master list, ready check window, blessing bar, blessing overview, notification bell, bug button and fail-pull vote
- feat(blessings): blessing bar can be minimised to its header and the Auto button; the overview can be closed until the next group or zone
- feat(theme): "UI" theme – uses the accent colour of your UI addon and follows live changes; the default while it is installed until another theme is picked
- feat(ui): motion setting (Off / Relaxed / Snappy) with live preview: pages, tabs and on-screen elements fade, menus unroll, bars glide, numbers count – windows open and close at once
- style(ui): new tooltip look – near-black card, faint 1px edge, addon font; left alone when your UI addon skins tooltips
- feat(readycheck): lock and minimise next to the cross – minimised only "x/y ready" and the countdown stay
- feat(tests): /lg test perf – memory, frames, running animations and notifications of the addon; run it twice to see what grows
- fix(notifications): after hiding the interface (Alt+Z) a notification could be used twice
- feat(greetings): login greetings wait in the quick actions bar – 5 s after a listed character comes online a line shows ("Salty Brown is online – click: “glaun hs”"); your click writes it in guild chat, nothing is sent automatically any more
- feat(greetings): configurable list in Settings › Quick actions › Login greetings – per greeting on/off, characters (comma-separated or picked from the guild roster), message, delete; "Add greeting" and "Reset to defaults"
- feat(greetings): new default greeting – Rogslay Rog → "ich liebe die oma"
- feat(quick actions): new kind of line "Login greetings" with its own on/off, time (default 60 s), sound and sending option; in the live preview with the configured names
- feat(hud): hold Alt and drag any visible element to move it – no unlock mode needed (saved, no grid snapping, right-click for options)
- feat(cooldowns): Alt + drag moves cooldown displays
- change(notifications): no GZ button any more – a click on the notification congratulates or welcomes, the card shows "Sent!" and closes; "Congratulate button" per type is now "Click congratulates"
- change(notifications): portraits square by default, new option "Round icons"
- feat(tests): performance card in the test suite – memory, frames, animations, notifications, "Compare" and a stress test that opens every page a few times and shows whether it gets slower
- fix(tests): /lg test perf no longer stops on protected frames of other addons
- fix(cooldowns): displays at the party frames no longer stay hidden in a party because of an old solo / party / raid setting
- fix(tests): opening the test page could stop with "script ran too long" – the performance card only shows the last measurement, measuring is a click on "Compare"
- fix(tests): the stress test no longer sends a /who on the partner guild page (blocked by the game without a click)
- fix(cooldowns): your own cooldowns are read from the game when the cast is hidden (e.g. in dungeons with addon restrictions) – icons react again
- fix(crafting): item links in the game's new colour format stay links – no more broken text like "cnIQ1:Hitem:…" in guild chat answers
- fix(cooldowns): other players' spell lists survive a /reload – in dungeons where the game blocks addon messages their cooldowns no longer vanish after reloading
- feat(ui): the number box next to every slider takes typed values – click, type, Enter (Esc keeps the old value)
- fix(ui): window scale and font size sliders apply when you let go – the window no longer jumps around while dragging
- feat(tests): /lg test cdinfo – what the cooldown tracker knows about each group member and why each display shows what it shows

## [1.0.97] – 2026-11-30

- feat(speedruns): the leaderboard is grouped by instance – a header per instance with its number of runs (click: only this instance, top 10), the runs below with gold, silver and bronze trophies
- feat(speedruns): every run shows its group by name – guild members in class colour with their class icon, guests grey, you with a star; runs you were in are marked
- feat(speedruns): new columns Guild (e.g. 4/5 guild members) and Behind (gap to the record); the record time is gold
- feat(speedruns): run details in more detail – gap to the record (or lead over #2) next to the time, tiles for deaths, guild members, bosses and rank, a timeline bar per boss (green or red: that part faster or slower than the run it is compared with) and the time of each part
- feat(speedruns): the group in the details and in every tooltip marks each player as You, Guild or Guest with role and class; My runs shows the group too
- style(speedruns): instance rows stand out as a tinted band with an arrow; the group reads tank, healer, damage with a class icon for everyone; columns in the order deaths, guild, date, time, behind; record time and "Record" in trophy gold
- feat(speedruns): back button – with one instance open (its row, the dropdown or a card) "All instances" above the list goes back to every instance
- feat(speedruns): card view next to the table (switch Table / Cards, kept) – a card per instance with the record time, deaths, guild share, date and group, places 2 and 3 below; a click shows the run in the details, "All runs" opens the instance's top 10 and Back returns to the cards
- style(speedruns): the group in the run details in clean columns – name, You / Guild / Guest, Ø DPS and Ø HPS right-aligned – with a note that Ø is the average over the whole run (walking included)
- fix(chat): "Unable to find player …" and "Cannot find player …" lines caused by the addon's own whispers are hidden like "No player named …" – automatic whispers included
- perf(core): item names and links of loaded items are kept – big lists (loot history, feed, roster enchants, recipes) no longer ask the game again on every redraw, which could stop with "script ran too long"
- perf(guild): a roster update and the page refreshes after it run in separate steps; looking up players who left the guild no longer walks the whole roster
- perf(council): the raid evenings of the loot history are worked out once per change instead of several times on every redraw
- perf(feed): the page search reads each entry's text once instead of building every entry again per keystroke
- perf(professions): prices from other addons are kept for a few seconds – the "Mine" list no longer asks them again for every recipe

## [1.0.96] – 2026-11-29

- feat(features): suggest a feature – a short form (title, new feature or improvement, which page, what it should do, why it helps, how important) sends your idea to the guild master and officers; no officer online: it waits and goes out when one logs in
- feat(features): "Suggest a feature" at the bottom of the main window, on Help › Problems?, in Settings › Notifications and with /lg idea – your draft is kept until you send it
- feat(features): the form opens by itself once (a while after login, never in combat) to show that ideas can be sent now – afterwards only the "Suggest a feature" buttons and /lg idea open it
- feat(admin): new tab Guild admin › Feature requests for the guild master and officers – every idea with who sent it, status New / Seen / Planned / Done / Declined, copy as Markdown, whisper the player; new ideas count in the sidebar badge
- fix(craft): searching recipes with a large guild catalog no longer stops with "script ran too long" – recipe names are looked up once and the same search is not run twice per redraw

## [1.0.95] – 2026-11-29

- feat(setup): the setup assistant is a click-through in the main window's look – steps on the left (Welcome & look, Your characters, Professions & !lg, Notifications, Quick actions, Cooldowns, Loot council, Summary), a live preview of each element with sample names and its most important settings right next to it
- feat(setup): previews follow your settings at once – theme swatches recolour everything, quick actions lines change with style and width, a real pop-up shows inside the step; "Show a sample" puts one on the screen
- feat(setup): "Place it" opens Unlock mode and the assistant comes back when you lock again; "More settings…" jumps to the right section on the page
- feat(setup): progress is kept – the assistant continues where you left off; once finished, /lg setup opens the summary of what is still open
- feat(setup): the assistant window can be resized from its corner (size and place are kept)
- fix(settings): labels next to a switch were cut short with "…" although there was room – they now use the whole row up to the switch
- change(setup): at login only a short hint pop-up shows (click: open the assistant) instead of the window – once until the assistant was finished, and again when something new is open
- feat(craft): your own "!lg agility" shows the two best matching recipes in the quick actions bar (be more exact for others) – the enchant or item as a link on top, crafters and material cost below; hover shows its tooltip, a click posts that recipe's answer in guild chat
- change(craft): "!lg" answers no longer show up as a line in your chat window – they wait in the quick actions bar (the chat line with [Post] only comes back when the bar is switched off)
- style(quickbar): every line shows the recipe link on top with its icon and a small second line below (who asked, crafters, click to post); hover shows the item or enchant tooltip
- change(craft): "!lg" search is more forgiving – every apostrophe form (' ’ ´ `) or none at all, short forms (agi, int, str, stam, hp, 2h, cape …), filler words (who can craft … pls), numbers like +3, typos and one extra word in longer questions; recipes with a crafter online rank first
- feat(modules): Notification history is a module – switch the bell and the log of past notifications off on the Modules page (gear: its settings)
- fix(movers): "Element options" in Unlock mode opened the page on whatever tab was open last – it now opens the Settings tab and jumps to the element's section (it flashes)

## [1.0.94] – 2026-11-28

- style(settings): settings pages in a new look – every section spans the full width with a small upper-case heading, rows sit in two columns on striped lines with a thin line between the halves, larger labels
- style(ui): page tabs in a larger, bolder font
- feat(window): new page Patch notes – every version as a folding card (newest open) with its date and counts, each change with its badge and area; search through all versions; a dot in the sidebar until you opened it
- style(window): new window look – big page title with a line about the page, window buttons and sliders top right, footer with Reload UI on the left and Close on the right
- style(window): sidebar reworked – Unlock mode, General settings and Patch notes at the top, below them the search and the page groups (heading in the accent colour, pages without icons), status and version at the bottom
- style(ui): slim scrollbars everywhere – faint track, light thumb that can be dragged; a chevron below the sidebar list when more pages follow
- style(settings): rows 50 px high on dark stripes, larger switches, sliders with a round knob and a value box, taller dropdowns; pages without tabs show their name as a tab
- style(ui): cards without corner brackets, small upper-case card titles
- feat(appearance): new colour theme Tide – teal on dark stone, the default for new installs
- change(window): "Move elements" is now "Unlock mode" at the top of the sidebar
- style(window): sidebar order – name and version at the top, below them the status bar (online, partner guild, new posts), then Unlock mode, General settings and Patch notes, the search and the page groups with their icons
- style(ui): tables with dark stripes and a faint line under the header, a bit roomier rows
- style(stats): Statistics and Achievements in the flat look – stat tiles with an accent icon and a big number, striped rows in the life sheet
- style(ui): bronze ornaments, frames and lines follow the theme accent; popups lost their blue glow
- fix(blessings): smart assign priority dropdowns showed "|…" instead of the blessing icon
- fix(changelog): What's new badges use the addon's badge look (dark fill, coloured edge and text, theme colours) and keep their colour after a theme change

## [1.0.93] – 2026-11-28

- fix(runs): My runs tab threw "attempt to index global 'mineList'" when clicking a run
- feat(runs): invalid runs get a red "Invalid" badge (or "Not finished") in My runs and the detail card; the tooltip tells why – missing bosses, too fast or the failed check
- change(runs): validity is checked again when shown – old end-boss-only runs from before 1.0.92 no longer count as verified or as a personal best
- feat(runs): leaderboard switch "Show invalid" lists runs that do not count below the ranked ones, without a rank
- feat(runs): detail card lists every required boss – killed ones with a check mark and their split, missing ones with a cross
- feat(runs): invalid runs are shared with the guild too (left early, bosses missing) and show up under "Show invalid"; records that fail the full-clear check stay visible there instead of being deleted
- feat(blessings): smart assign priorities in Blessings › Settings – one order per kind of player (tanks, melee, melee with mana, survival hunter, ranged hunter, caster, healer), best first, with reset to defaults
- feat(blessings): share your priorities with the guild, your group, your target or a guild member from a list – the receiver sees offered and own orders side by side and accepts or declines (option "Offers from other players")
- feat(tests): /lg test blessprio, /lg test runsinvalid
- change(blessings): smart assign priorities are set place by place – one dropdown each for 1st › 2nd › 3rd blessing, a blessing picked twice swaps places
- feat(tests): test suite has area tabs at the top (All, General, Blessings, …); a search looks through every area and shows the hits per tab
- feat(changelog): coloured badges per line in What's new – New, Changed, Speed, Look
- change(changelog): What's new lists features and changes only; bug fixes stay in the changelog file
- fix(inspect): inspecting no longer throws "attempt to compare a secret string value" on newer clients

## [1.0.92] – 2026-11-28

- fix(community): /roll on German clients no longer throws "invalid capture index" (raid night roll boards); the loot council reads German rolls again too
- change(runs): a verified run is a full clear – every boss of the dungeon, rares and summoned or quest bosses not needed; the run ends with the last of them (The Deadmines: Cookie after VanCleef counts too). End boss down with bosses missing: the chat tells which
- change(runs): older records with only the end boss leave the guild list and your bests
- fix(runs): new records go to the guild right at the kill; if the chosen sender of the group has an old version or sharing off, another member sends a few seconds later
- fix(runs): login sync also brings older records you are missing (per dungeon), and gives back the records the other side misses
- feat(runs): DPS and HPS of every member from the game's damage meter, read after combat and shared with the record
- fix(runs): "Share › Guild chat" while chat is locked (boss fight, right after a kill) waits and posts as soon as chat is free; long lines are no longer cut inside a letter
- fix(bugs): an opened bug report no longer vanishes from the inbox (filter "New") before you can read it

## [1.0.91] – 2026-11-28

- change(bugs): every officer gets every bug report – all ranks set as officer ranks in Guild admin, and the guild master
- fix(bugs): a report waits until every officer confirmed it; officers hand new reports on to the others, so offline officers get them later too
- fix(bugs): the same report from several officers counts once in the inbox

## [1.0.90] – 2026-11-28

- feat(runs): new page Speedruns (Raid tools) – dungeon and raid runs from the first pull to the end boss, with splits, deaths and an optional death penalty
- feat(runs): run timer on screen with splits against your best run or the guild record (green ahead, red behind); movable, lock, scale, only the time in combat
- feat(runs): wings count on their own (Scarlet Monastery, Dire Maul, Maraudon, Stratholme, Blackrock Spire); end bosses learned by encounter ID
- feat(runs): guild records and personal bests shared with the guild – checked first (known instance, end boss killed, realistic time, group size, splits in order, sender in the group)
- feat(runs): share every record in guild or party chat, or copy it for Discord
- feat(runs): boss stats – pulls, wipes, kill rate, fastest kill and first-try kills per boss
- feat(community): raid night boards count only inside raid instances with a guild raid; boards grouped into Raid night and Around Azeroth, each with its counting rule
- feat(community): new raid night boards – first to die, last one standing, not ready, chatterbox, roll king, snake eyes, emote spammer, chugger; flask champion and forgot food are back
- feat(community): Tonight's awards after a raid night – toast, card on the page, one click posts them to the guild
- fix(community): jumps count only real jumps inside the raid (no presses in mid-air, swimming, in cities); AFK only inside the raid instance
- fix(community): pepega deaths only in boss kills and only for players alive at the pull – ghosts and feigning hunters no longer count
- fix(community): interrupts count only when the target was casting
- feat(achievements): new page Achievements (Personal) – dungeon, open world and raid with progress bars, counters, tier badges and unlock dates; guild overview of who has which tier
- feat(achievements): new achievements for speedruns, first-try and deathless kills, full clears, attunements, quests, zones, rares, professions and the new raid night boards
- feat(bugs): errors of this addon are caught and grouped; a small "Report bug" button opens the report (stack, count, what you were doing)
- feat(bugs): reports go to the guild master and officers; nobody online – they wait and go out when an officer logs in
- feat(bugs): bug inbox for officers in Guild admin – new / seen / solved, stack to copy, delete all
- fix(bugs): every report reaches the guild master – he is always whispered first, a report waits until he confirmed it, and officers who got it hand it on to him
- fix(bugs): reports arriving right after login (guild not known yet) are no longer lost – the sender tries again
- change(bugs): the bug inbox keeps every report until it is deleted by hand and opens with all reports (seen ones stay visible)
- feat(notify): notification history with a movable bell and unread count – mark all read, clear
- feat(versions): officers remind members with an older version – guild-wide (cooldown) or one player, at most once a day
- feat(ui): copy boxes open with the text selected – press Ctrl+C
- change(community): the badges tab moved to Achievements › Guild overview
- feat(runs): bosses of every dungeon from the client data of WoW Forever – instance IDs, encounter IDs, NPC IDs and German names, incl. the new Forever dungeons; no more guessed end bosses (Maraudon is one run)
- feat(runs): bosses without an encounter count when seen dead (target, boss frames, loot) – only during a run
- change(runs): records only accept bosses of their own wing; splits use the same boss names on every client
- change(runs): the run timer is off by default (Speedruns › Settings)
- feat(versions): CurseForge – "Copy download link" on the update card, /lg download; update texts point to the CurseForge app
- feat(ui): every window has a cross – also toasts, the blessing bar, the loot master bar, the run timer, the bell and the fail-pull square
- feat(tests): a small popup shows running tests with "Stop tests" – no /reload needed
- perf(community): raid night counting asks the group at most every 2 s; the death watch runs only in a raid night or a speedrun
- perf(achievements): checked at most every 30 s and never in combat; own stats cached
- perf(community): interrupts read only the target's casts (unit events)
- fix(raid): raids count only in real raid instances – ten-player dungeons in a raid group (Upper Blackrock Spire) are dungeons again for raid night boards, awards, achievements, boss stats, the fail-pull vote and boss notifications
- fix(achievements): raid data recorded in dungeons before this fix no longer counts; raid achievements start fresh
- feat(community): Pepega around Azeroth – own deaths in the open world (falls and drowning shown apart) next to the raid Pepega deaths
- change(community): spirit healer regulars, guard victims and auction house shark removed (boards, achievements and counting)
- feat(achievements): eight tiers – bronze, silver, gold, platinum, emerald, diamond, master and challenger
- feat(achievements): new Pepega around Azeroth and Gravity Tester; Master Crafter counts profession skill points
- change(achievements): guild overview reworked – member ranking by tier points with the selected member's badges, or every achievement with its holders and highest tier; category filter
- feat(notify): congratulations and welcomes can be sent once from the notification history – only when not answered on the toast and only for what happened while you were online

## [1.0.89] – 2026-11-27

- change(blessings): smart assign gives every class its own blessing first (Might or Wisdom) and Kings second – one paladin = Might / Wisdom only, two = plus Kings from the one who knows it
- change(blessings): hunters want Wisdom first, survival hunters (melee) Might; protection paladins and shaman tanks Kings, Wisdom, Might
- fix(blessings): smart assign never gives a class the same blessing from two paladins; singles only for players who want something else than their class (feral druid, retribution paladin), no more swapped singles; running it twice changes nothing
- feat(blessings): paladins without any addon – what they bless is read from the buffs on the players, smart assign plans them too (no Kings without 10 Protection points) and whispers them their part after combat (option "Whisper paladins without the addon")
- change(blessings): mouse wheel skips a blessing another paladin already gives that class; picking it in a menu swaps the two
- feat(blessings): compact view of the bar – half as wide, class and blessing icons with counts; toggle next to the lock or in Blessings › Settings
- change(blessings): aura, seal, Righteous Fury and Oath of Light are small icons in one row on the bar – green border while on, red while off; each one can be switched off, the row disappears without any
- fix(blessings): announce, whisper and test lines without arrows or dashes (other players saw odd characters); class names in class colors in your own chat
- feat(quickbar): wider by default (380 px, larger text) – saved positions stay where they were
- feat(quickbar): choose where lines open – toward the middle of the screen (default), down, up, left or right
- feat(quickbar): display style icon + text, text only or icons only; width, spacing, scale and max lines in Settings
- feat(quickbar): order newest/oldest first; time line, × button and "+n more" can be hidden
- feat(quickbar): choose whether guild and whispered "!lg" questions wait in the bar or are answered by the addon
- feat(quickbar): width slider in the Move elements editor; /lg test quicklayout
- fix(cooldowns): keep players' bars and cooldowns when the roster briefly shows "Unknown" or someone leaves and rejoins
- fix(cooldowns): don't drop cooldown lists from players who are not in the roster yet
- fix(cooldowns): spells seen cast stay known when another addon's list lacks them
- fix(cooldowns): re-ask new group members for their cooldowns instead of dropping throttled requests
- fix(cooldowns): throttle instead of debounce, so bars update during busy raids
- fix(cooldowns): track addon users' casts while the game holds back addon messages in boss fights
- fix(cooldowns): restore running cooldowns and seen spells after /reload, also for players who load in later
- fix(cooldowns): match party-frame icons by GUID and retry when frames appear late
- perf(cooldowns): casts of group members cost one table lookup – the spell of an unknown id is looked up once, not on every cast
- feat(tests): new Test suite page (Settings › Test suite, /lg tests) – every test grouped by module, with Run buttons, search and "Stop all tests"
- feat(tests): tests that keep running (blessings, cooldown bars, update notice, quick actions, loot history, council session, loot master bar, boards, trade timers, partner, move elements) get a switch that shows whether they are running and turns them off
- feat(tests): /lg test blesssmart, /lg test blesscompact
- change(help): test commands moved out of Help & commands into the Test suite; the support card opens it
- fix(help): stale texts (support hint, /lg test list, test bar/move descriptions) and unused locale keys removed
- fix(partner): /lg test partner sample members can be removed again (test suite switch)

## [1.0.88] – 2026-11-26

- style(blessings): the lock button of the blessing bar sits in the top right corner

## [1.0.87] – 2026-11-26

- feat(blessings): players under every class in the quick window and on the page – mouse wheel on a name sets your single blessing for him (back to your class blessing is part of the cycle), a click opens every paladin's blessings as icons (one click sets it), right click removes his single blessings
- feat(blessings): every single blessing shows in its paladin's cell with icon and name (e.g. Kings · Salty instead of "+1") – mouse wheel changes it, right click removes it
- feat(blessings): mouse wheel on the aura and seal buttons of the bar picks the next one you know
- feat(blessings): pop-outs of the bar open toward the middle of the screen by default (to the right when the bar sits on the left), still selectable left / right in Blessings › Settings
- feat(blessings): someone of a class you do not bless yet joins – it gets a blessing from you right away (your main blessing if the class wants it, else what it wants most and nobody gives); option "Bless new classes automatically". /lg test blessjoin
- fix(blessings): a player who just joined is no longer missing on the bar until the next roster change – the roster is read again while the game does not know him yet
- change(blessings): the cell menu of the quick window only picks the class blessing; single blessings go through the players. /lg test blesspick
- change(blessings): the bar counts per class every player who gets something from you – class blessing or his single one – so a green row means everything is on; the separate "Single" button is gone (a class where you only give singles gets its own row)
- change(blessings): left click on the bar = greater blessing, right click = normal blessing (class rows and player buttons; on a player with a single blessing both cast it); mouse wheel on a player sets his single blessing
- change(blessings): short tooltips – name, blessing and state, missing players in one line, one line of hints
- fix(blessings): the Righteous Fury button shows for every spec as soon as it is switched on in Blessings › Settings, also when the game has no name for the old spell id
- feat(blessings): hovering a paladin's cell in the quick window or on the page unfolds every player of that class below it – mouse wheel on a name sets THAT paladin's single blessing (no more only your own), click picks, right click removes; a dot shows whether he has it
- fix(blessings): tooltips of the player lists sit beside the list instead of on top of the blessing icons and update right away after a mouse wheel or click
- change(blessings): full names in player lists, cell lines and the picker (two players with the same first name stay apart); bigger names and icons, wider columns in the quick window
- fix(blessings): the known-blessing icons of a paladin in the quick window no longer overlap "You"
- change(blessings): only Kings, Might and Wisdom as blessings – Sanctuary does not exist on Forever and Light is Oath of Light there (it showed the Kings icon); old assignments of both are dropped, PallyPower digits 5 and 6 are passed on unchanged
- feat(blessings): Oath of Light button on the bar (shown when you know it, option in Blessings › Settings) – casts it on the player you chose (mouse wheel or right click, tanks first; without a choice on your target), green while he has it. /lg test blessoath
- feat(blessings): Shift + mouse wheel on a cell of the quick window or page (or a class row of the bar) gives the whole row the same blessing – every class in the group. /lg test blessflyout
- change(blessings): full names in the pop-outs and tooltips of the bar too
- change(blessings): no blessing icon in the top right corner of the bar any more

## [1.0.86] – 2026-11-26

- change(general): new release with the version number raised – the addon itself is unchanged since 1.0.84 (blessing bar, quick assign window, single blessings, smart assign by spec, Light and Sanctuary)

## [1.0.85] – 2026-11-26

- change(general): version number raised only – no changes in the addon since 1.0.84

## [1.0.84] – 2026-11-26

- feat(blessings): new blessing bar – one button per class you bless (class, blessing, buffed/total, time left) in green / yellow / red; hovering it pops out the players of that class with what you give each of them and the time left – left click casts it on him, right click or mouse wheel sets a single blessing. Opens in combat too. On top: aura, seal and Righteous Fury buttons (optional), "Cast next" with the shortest time left
- feat(blessings): quick assign window – every paladin and class at a glance, click a cell for the blessing or a single blessing for one player, mouse wheel cycles, right click removes; free assignment, settings, announce, smart assign, clear and refresh at the bottom. /lg assign, grid button on the bar, "Quick…" on the page, /lg test blesswindow
- feat(blessings): single blessings – one player gets another blessing than his class gets from you (e.g. Might for a protection paladin while the other paladins get Wisdom); the "Single 2/2" button on the bar (green when all are on), "Single…" on the page, the quick window or right click on a player
- feat(blessings): smart assign by spec – talents (profile or inspect), group role, else class decide what a player wants: a feral druid gets Might among restoration druids, a resto druid Wisdom, tanks Sanctuary. Class blessings follow what most of the class wants, singles fill the rest; singles set by hand stay. /lg test blessspec shows what everyone plays and wants
- feat(blessings): single blessings go to PallyPower guests and come from them (NASSIGN, also as leader for them)
- feat(blessings): Light and Sanctuary – offered when the paladin knows them; no Salvation (not a blessing on WoW: Forever)
- feat(blessings): bar settings – player buttons, which side they open to, buff duration, counts, bar scale, aura / seal / Righteous Fury buttons with the one to track
- feat(blessings): Seal of Fury counts with both ranks on the seal button
- fix(blessings): greater blessings on WoW: Forever – also found by name in the spell book when the game uses other spell ids, and blessing ids seen on players are learned (counts, own casts, live strip); /lg test blessspells shows what you know
- change(community): the fail-pull vote after a wipe is off by default (switched off once for everyone); when on, only a small square shows up that opens the vote – movable with "Move elements". Notifications › Fail-pull vote after a wipe
- change(blessings): bar counts only players who should get the blessing (a single from you replaces your class blessing on him); "Cast next" casts class blessings first, then singles
- change(council): every member sees the loot council page again – the loot history and the council setup (who is on the council, rules, answer buttons) read-only; only the guild master, officers and the council can change it. Modules › Loot council can still hide the page for members

## [1.0.83] – 2026-11-26

- feat(admin): new page Guild › Guild admin for the guild master, officers and the loot council – your role, officer ranks, the loot council setup, the craft prefix and who may do what, at a glance. /lg admin, /lg test admin
- feat(admin): the guild master picks which guild ranks count as officers in the addon (announcements, deleting feed and loot entries, partner key, craft prefix, council setup) – the same for everyone
- feat(admin): officers set the craft question prefix (default "!lg") for the whole guild – also in Professions › Settings; members on older versions keep "!lg"
- change(council): the loot council setup (council, rules, answer buttons, announce channel) is the same for the whole guild – every change by the guild master, an officer or the council goes out by itself, members who were offline get it at their next login; for everyone else it is read-only
- fix(council): a shared setup is now taken by new installs too (from officers) and is no longer blocked by an older local change; received setups are checked field by field
- style(settings): read-only settings are dimmed with a lock on the card – hover them to see who may change them
- change(qol): change your group role by hand and auto role pauses for the session – one line in chat, role checks are left to you; back after a talent swap (one line in chat), login, /reload or picking it again in General › Group role
- fix(feed): profession milestones always show the English profession name, also from German clients
- fix(comm): no more "No player named … is currently playing" lines – addon data for a player who just went offline is dropped instead of being sent piece by piece; he is skipped for 10 minutes or until he is back online. /lg test offline
- fix(partner): asking /who for the partner guild no longer opens the who window or the LFG who list – also when the answer comes late or the game opens it another way (a window that was already open stays). /lg test who shows what happened

## [1.0.82] – 2026-11-26

- feat(window): third slider in the header – font size of every addon text, next to opacity and scale; all three slimmer, they give way one by one in narrow windows
- style(window): new sidebar – group titles in the theme's accent colour, thin lines between the groups, taller rows, the open page with an accent bar and a soft accent fade
- feat(theme): new colourways with a short line in the theme menu – Ember, Liebe Grüße, Emerald, Radiance, Love Letter (new), Arcane, Moonwell, Crimson; existing choices keep their key
- change(council): the loot council page shows only for the guild master, officers and the council by default (switch in Modules › Loot council); raiders keep the answer popup, their auto-pass switch is on Modules then
- feat(notify): editable message texts with placeholders – congratulations (level, loot, profession), welcome ({player}, {first}, {level}, {item} …) – a click on a placeholder below a field puts it in at the cursor; award announcement and roll request in Loot Council › Settings, the whisper to paladins in Blessings › Settings. /lg test messages
- feat(quick): quick actions bar for "!lg" – one-line prompts like "Salty Brown asked for [Lionheart Helm] – click to post"; a click writes the answer in your name, right-click dismisses, lines go away after 15 s (10–120 s). Movable with "Move elements". Settings in Professions › Settings, /lg test quick
- feat(quick): "!lg" answers between addon users show in the bar with who asked; gone as soon as someone posts the answer. The [Post] link in the chat line stays (switchable)
- change(quick): "!lg" answers for players without the addon ask first by default – they wait in the bar until you click (the game limits automatic lines); "Send" restores the old behaviour. Notifications, the login greeting and congratulations are unchanged
- change(theme): default font size 95 % (was 105 %; a size you chose yourself stays)
- docs(release): CurseForge and GitHub show this version's changes instead of the commit list
- change(search): settings that are hidden for you are no longer offered by the global search

## [1.0.81] – 2026-11-26

- feat(blessings): live status in combat – a thin strip under each bar row, one segment per player, green while your blessing is on him and red when it is missing; drawn by the game itself, so it stays right in combat (Protection, death, a replaced blessing). Option "Live status in combat" on the Blessings page, /lg test blesslive
- fix(blessings): right-click on a bar row in combat steps through the class (players missing the blessing first) and skips dead players – before, every right-click in combat went to the same player
- fix(blessings): left-click in combat skips a dead target
- fix(blessings): your own Blessing of Protection, Freedom or Sacrifice in combat removes your blessing from that player on the bar, your own recasts count again right away
- change(blessings): in combat the counts show "~" – the game hides buffs there, the numbers are the last known state
- change(settings): every module keeps its settings in its own page, tab "Settings" – Guild Feed (pop-ups), Professions ("!lg" answers, profession sync; gear tab), Loot Council (auto-pass, together with the council setup), Blessings (bar and sync, no more switches under the grid), Roster (enchant check, moved from General); Cooldowns keep theirs under Displays
- change(modules): the page Modules only switches modules on and off; a gear next to a module opens its settings. "Loot council page only for council" stays there
- change(general): only interface, characters, group role and import / export
- feat(blessings): /lg test blesslive also says why nothing is shown (not a paladin, bar hidden, no row with players yet)
- feat(council): loot history by raid evening – pick one evening above the list (until 6 in the morning it still counts as the evening before), and within it one council session; export and share can take just the shown evening
- feat(council): click on a history entry: delete it, its session or its whole raid evening – for the whole guild; officers delete everything, a loot master the items he gave out; deleted entries do not come back with the sync. /lg test lchistory adds sample evenings (only for you)
- change(council): the council may vote for themselves by default ("Allow voting for yourself", switched on once for existing setups)
- feat(setup): the setup assistant opens once at login when something is open (per character; again only when something new is open; after the "what's new" window). It covers the profession sync hint. Option in General › Interface
- fix(changelog): "what's new" also shows when a newer build keeps the same version number (its changelog grew) – before, it only showed when the version number went up
- feat(setup): /lg setup – setup assistant: addon version, professions synced, main character, group role, your blessings, cooldown displays; each row with its state and a button that leads there (also General › Interface). /lg test setup
- fix(professions): narrow window – the tabs get narrower and then show only their icons, so the settings tab is never hidden behind the search
- fix(professions): narrow window – "Expand all" no longer covers the "Show" switches (becomes a small icon button, the "Show:" label goes first)

## [1.0.80] – 2026-11-25

- change(craft): "!lg" from an addon user (1.0.80+) is answered through the addon channel instead of guild chat – every addon user of the guild sees the answer in the chat window (guild colour, links clickable); no automatic chat line, so the game's limit does not apply; players without the addon still get the guild chat answer
- feat(craft): "[Post]" behind every answer in the chat window – one click posts it to guild chat (also /lg post for the last answer), each answer once
- change(craft): whispered "!lg" from an addon user is answered by addon whisper

## [1.0.79] – 2026-11-25

- fix(craft): Forever limits how many automatic chat lines an addon may send in a short time – every automatic line (answers, greetings) is counted, and a client that sent one in the last minute leaves the next "!lg" answer to another client
- feat(test): /lg test chat shows how many automatic lines were sent in the last 1 and 5 minutes

## [1.0.78] – 2026-11-25

- change(dungeons): page Dungeons removed again with everything that belongs to it (marks, group posts, guild chat reading, dungeon browser, /lg lfg, /lg lfm, tests, settings); its saved data is deleted at login

## [1.0.77] – 2026-11-25

- change(community): leaderboard "Gravity's favourites" and the badge "Gravity Tester" removed; deaths by falling or drowning are no longer recorded
- change(craft): after a blocked chat line the client sits out "!lg" answers for 2 minutes at most (was 24 h)

## [1.0.76] – 2026-11-25

- change(dungeons): the dungeon browser only fills your own group – "Dungeon browser" works after "Post group", shows the players listed there (right-click: invite); a second click shows the guild only again; foreign groups from the browser are no longer listed
- feat(dungeons): role filter tank / healer / dps next to it (main role or off spec, several at once); after a browser search it is set to your open spots
- fix(dungeons): comments from the browser are protected text ("Kt75k") – now shown the way the game shows them; no dangling "·" after a play style without note
- fix(craft): /lg test chat reset – answer "!lg" again right away after a block

## [1.0.75] – 2026-11-25

- change(dungeons): guild chat is always read again (no "Guild chat" button) – it is the guild's own chat
- feat(dungeons): "Dungeon browser" button – searches the game's dungeon browser for the selected dungeon; listed players show in the list (tag "browser", right-click: invite), listed groups at the top
- feat(dungeons): right-click a listed group: "Request to join" – the game's request where the client has one, otherwise a whisper to the leader with role, level and class
- style(dungeons): groups listed in the browser show "public"

## [1.0.74] – 2026-11-25

- fix(craft): a client whose chat line the game blocked takes no part in "!lg" answers for 30 min – the other members' addons answer; one chat note explains it
- fix(chat): every addon restriction the client reports counts before an automatic chat line (not only a fixed list); lines go out through C_ChatInfo.SendChatMessage when the client has it
- feat(test): /lg test chat – combat, encounter, chat lockdown, every addon restriction and the last block (time, function, combat state)
- fix(dungeons): the group finder search looks at every category the client offers (Ragefire Chasm and The Stockade were not found under dungeons)

## [1.0.73] – 2026-11-25

- fix(craft): a "!lg" question got no answer when the chosen client could not send (the game blocked its chat line, combat): after 5 s without an answer a second round picks another client; late answers are dropped when someone answered meanwhile
- fix(chat): when the game blocks an action of the addon, automatic chat lines pause for two minutes instead of failing again; the combat restriction counts as blocked, too
- change(dungeons): "Public" opens the game's group finder on its listing tab and names the entry to pick – the game lists groups only from its own window; the post shows "public" as soon as the listing is active, closing the post removes it
- fix(dungeons): dungeon names of the game's group finder (Stratholme Main/Service Gate, Scarlet Graveyard/Library/Armory/Cathedral) are recognised, also in guild chat

## [1.0.72] – 2026-11-25

- feat(dungeons): "Public (group finder)" when posting a group – for players outside the guild to fill the last spots
- feat(dungeons): play style (Learning, Relaxed, Competitive, Carry offered) for group posts and marks – shown in the chat line, the group rows and the player list; toasts and "fits a spot" only for matching styles
- change(dungeons): a group gets into the tool only with "Post group" – your own typed "LF2M …" no longer makes one
- feat(test): /lg test lfgtool [reset] – which group finder functions the client offers and which dungeons it knows

## [1.0.71] – 2026-11-25

- change(dungeons): reading guild chat is off until switched on with the new "Guild chat" button on Who wants to go (accent colour while on); entries from guild chat are hidden while it is off
- style(dungeons): open groups, LFM tag, "Your group" and players who fit a spot use the accent colour

## [1.0.70] – 2026-11-25

- feat(dungeons): post your group – "Post group" (or /lg lfm [dungeon]) picks the open spots per role and a note, writes one line in guild chat ("LF2M Stratholme Undead - need Healer, DPS") and shows the group to addon users
- feat(dungeons): open groups at the top of a dungeon (yours first) with "Join" (whisper prepared) and an "LFM" tag in the dungeon list
- feat(dungeons): spots fill by themselves when players join your group and open again when they leave; the post closes when the group is full or after 30 min
- feat(dungeons): toast when a group for a dungeon you marked needs your main role or off spec (switch under Modules and Notifications)
- feat(dungeons): players who fit an open spot of your group are marked green
- feat(dungeons): the nine new Forever dungeons are in the list (Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, Shaper's Terrace), sorted by level and tagged "Forever"
- feat(dungeons): guild chat is read – "LFG Strat UD" puts the player on the list for 2 hours (also without the addon, role from "as heal"), "LF2M Scholo need tank" shows as an open group; trade messages are ignored
- feat(dungeons): your own chat message makes a short mark of yours (or your open group) that is synced
- feat(search): results in two lines – name and where it is ("Notifications › General"), card titles as "Section:", the same setting in several places as one entry ("2 places: …") that opens with +
- feat(test): /lg test lfgpost (open groups + toast), /lg test lfgchat [text] (what is read from a chat message)

## [1.0.69] – 2026-11-25

- feat(dungeons): new page Dungeons – mark the dungeons you want to run with main role, off spec, a note and up to six wanted items (/lg lfg)
- feat(dungeons): "Who wants to go" lists everyone per dungeon with role, items and note; online only, fits my level; click whispers (text prepared, not sent), right-click invites
- feat(dungeons): wanted items show overlaps with other players of the same dungeon; items you get leave your list by themselves
- feat(dungeons): marks run out after 14 days (7/30 selectable), "Renew" keeps them; synced to the guild on change and at login
- feat(test): /lg test lfg with made-up members

## [1.0.68] – 2026-11-25

- feat(professions): new tab "Shopping list" – recipes with −/+ and remove, all materials with need, owned, price and total, vendor materials marked; buttons for Auctionator, TSM search, copy and empty
- change(professions): the cart button at the top opens the tab (right-click: quick menu)
- feat(slash): /lg shop, /lg shop clear, /lg price <item>
- docs(guide): shopping list and price commands in the Professions guide and the command list

## [1.0.67] – 2026-11-25

- fix(professions): error when opening the shopping menu (menu title)
- change(professions): the shopping list is a cart – every click on a recipe's cart adds one craft (right-click removes one), several recipes in one list, cart button at the top with the recipes, TSM search, copy and empty
- change(professions): nothing you already own is subtracted any more; the Auctionator list follows every click
- feat(crafts): every "!lg" answer ends with the short material cost ("mats ~64g")

## [1.0.66] – 2026-11-25

- feat(professions): shopping list for the Auction House – cart button at every recipe in Guild crafting and "Shopping list" in My professions; materials for 1, 5, 10 or 20 crafts go to Auctionator as the list "Liebe Grüße", or as a TradeSkillMaster search, or as text to copy (bags and bank counted, vendor materials left out)
- feat(crafts): "!lg price <item>" (also "cost" or "mats") answers with the material cost, the main materials and the auction value
- feat(test): /lg test shopping and /lg test price <item>

## [1.0.65] – 2026-11-25

- fix(crafts): "!lg" answers and the login greeting wait until combat ends – the game blocked them while you were in combat
- change(roster): the row tooltip shows only main professions (icon, name, skill) – shorter
- change(versions): one row per player – alts are grouped under their main (versions of every character in the tooltip), all guild members are listed, newest version first
- feat(feed): filter buttons above the list (all, levels, bosses, loot, professions, firsts, joins, council) with the number of entries

## [1.0.64] – 2026-11-25

- style(settings): every settings page gets a head with icon, title, a line on what it is for and the search on the right
- style(settings): cards with the title in the accent color and a chevron, rows with hover, two columns that become one in narrow windows
- change(modules): the Modules page lists every module in two columns, below it one card per module with its features (feed, professions, loot council, blessings, greeting, cooldown displays)
- change(general): sorted into Interface, Your characters, Group, Enchant check and Import / export
- style(icons): every icon comes in 16, 32 and 64 px and the size that fits the screen is used – sharp instead of blurry
- change(font): Expressway is the default font when an installed addon provides it, otherwise Barlow
- change(armory): the picture in the model box is the same icon as the portrait in the header, same size and frame

## [1.0.63] – 2026-11-25

- change(armory): without a model from the game the box shows the spec picture in a bronze ring with race and class – the 3D model replaces it once the member is known (in sight or remembered from the group)
- change(armory): the statue preview is gone
- feat(roster): row tooltip with level, class, spec, rank, the known data (gear, talents, professions) with source and age, and where the member is
- style(professions): guild crafting with the guild title, professions grouped into crafting, gathering and secondary, a header with icon and recipe count and the tabs Characters / Recipes
- feat(professions): recipe rows show how many crafters are online and how many characters can craft it
- feat(blessings): PallyPower guests – free assign (FREEASSIGN), real spell ranks, blessings this addon does not know stay untouched, a check request after assigning a guest
- feat(blessings): options "Read PallyPower of guests" and "Sync with PallyPower"; nothing is sent while PallyPower runs on your own client

## [1.0.62] – 2026-11-25

- feat(armory): group members out of sight show the look the game remembers from earlier, before any preview
- feat(armory): a member who leaves your sight keeps the real model while their armory stays open
- style(armory): the race body preview is lit as a bronze statue (the client has no skin colours for it)
- feat(test): /lg test model shows the group unit, the statue light and light, texture and item methods of the model

## [1.0.61] – 2026-11-25

- fix(armory): clients without SetCustomRace show the member's race body model instead of an empty box
- fix(armory): the empty model box says when the game client can't show other members' models (no longer "race unknown")
- feat(test): /lg test model lists the race setter, the loaded body source and the model and scene methods of the client

## [1.0.60] – 2026-11-25

- fix(crafts): the recipe search lists the hits of all professions again, grouped by profession (as before 1.0.58)
- fix(professions): in small windows the price source shrinks (no label, then only an icon) so the tabs stay readable
- fix(help): in small windows the area tabs get their own row below the page search
- fix(attunements): in small windows the switches shrink and then move into a second row
- fix(versions): the summary line ends before the page search
- change(search): the page search always has the same width

## [1.0.59] – 2026-11-25

- change(search): a jumped-to setting or member is marked for 5 seconds, then only a small diamond stays in its top right corner until your next click in the window

## [1.0.58] – 2026-11-25

- change(search): the page search only marks matches – nothing is hidden any more; the view scrolls to the first match
- feat(search): pages with tabs are searched completely – each tab shows its number of hits, the tab with hits opens by itself (Loot Council, Community, Cooldowns, Professions, Statistics, Help)
- feat(search): professions with hits show their count and open by themselves in Guild crafting
- feat(search): number of hits inside the search field
- change(search): a jumped-to setting or member stays marked much longer
- fix(roster): the Filter menu closes after picking an entry; the Filter button is no longer cut off

## [1.0.57] – 2026-11-25

- change(search): "Search everything" sits below the online bar again, above the pages
- feat(search): picking a setting or a member jumps there – the page stays complete, the row scrolls into view and flashes
- feat(search): matches get a soft accent background in lists and settings; Enter in the page search jumps to the first match
- feat(roster): your own characters are marked (tint, "you" / "yours")
- feat(roster): Filter menu – my characters, level 60, class, rank, profession
- fix(search): the page search no longer covers the guild switch (roster), armory and compare controls or the update card on wide windows

## [1.0.56] – 2026-11-25

- change(search): "Search everything" sits at the very top of the sidebar
- change(search): the page search moved out of the header into the top right corner of every page – Credits included
- feat(search): matches are marked in lists, settings, guide, help, boards, blessings and statistics
- feat(ui): empty lists show an icon with a short hint; a search without result says so and how to fix it
- change(ui): toolbars too long for the window shrink to their icons (name in the tooltip)
- change(partner): the switches move to their own row in narrow windows

## [1.0.55] – 2026-11-25

- feat(search): search everything from the sidebar – pages, settings, guide, commands, members and recipes (/lg find)
- feat(search): every page has its own search in the header; picking a setting opens its page filtered to it
- change(search): the searches of Roster, Attunements, Loot Council, Professions, Guide and Help moved into the header
- feat(search): new searches for Guild Feed, Community, Partner guild, Versions, Blessings, Cooldowns, Statistics and all settings pages
- fix(lootcouncil): the answer popup no longer errors while more than a minute is left
- fix(lootcouncil): /lg lc config and /lg lc history open the right tab; /lg lc export knows rclc, gargul and nota (default rclc)
- feat(help): new commands /lg bless, /lg tooltips, /lg credits; new area "Raid tools"
- feat(guide): new topics – fail-pulls & ready checks, trade timers, auto role, appearance & layout
- feat(notify): option "Fail-pull vote after a wipe"
- perf(cooldowns): the preview timer only runs while a preview is shown
- feat(test): /lg test attune and /lg test search

## [1.0.54] – 2026-11-25

- fix(qol): auto role no longer sets itself every few seconds in battlegrounds (roles are skipped in battlegrounds and arenas)
- fix(qol): a role that does not stick is not sent again, so the chat is no longer spammed with role changes
- feat(test): /lg test role shows why your role is (not) set automatically

## [1.0.53] – 2026-11-25

- feat(versions): update notice once per login when an officer or two members already run a newer version (toast + chat line)
- feat(versions): small update chip next to the version in the sidebar and an UPDATE badge at Versions until you updated
- feat(versions): update card on the Versions page with the three steps and "Don't remind me for this version"
- feat(notify): option "Addon update available" under Notifications
- fix(versions): implausible version numbers no longer count as the newest version
- feat(test): /lg test update shows the notice with a made-up version

## [1.0.52] – 2026-11-25

- feat(guide): new page Guide – how every module works: steps, where to find it, what is shared, commands (/lg guide)
- fix(notify): long announcements wrap over several lines instead of being cut off
- fix(armory): never shows your own character for other members – race, gender and their gear instead, empty when the race is unknown
- feat(window): sidebar badge NEW for pages not opened yet

## [1.0.51] – 2026-11-24

- feat(notify): guild master and officers can pop an announcement for the whole guild (Notifications → Announcement, /lg announce)
- fix(professions): rogue poisons are no longer treated as a profession (old entries are removed)
- feat(profsync): the sync window lists all your professions, including cooking, first aid and fishing
- change(profsync): sync messages in chat only the first time and when new recipes were learned, not on every open

## [1.0.50] – 2026-11-24

- fix(community): no more "ADDON FORBIDDEN" error at login – the combat log is no longer used (the client blocks it for addons)
- change(community): falls count deaths out of combat, drowning and fatigue come from the breath timer, guard deaths from your target

## [1.0.49] – 2026-11-24

- feat(greet): "glaun hs" in guild chat when Salty Brown or Salty Yellow logs in, "marcha hs" for Mar Cha – everyone once a day
- feat(prof): chat lines while a profession syncs – "keep the window open" and "synced (N recipes)"
- feat(prof): hint window after login for professions that were never synced (once per character)
- feat(prof): sync window opens each profession with one click ("Open") and guides to the next one
- feat(community): "?" on every board explains how it is counted
- feat(community): new boards – gravity's favourites (falls, drowning), repair bill, lucky dog / unlucky (epics per raid night), marathon (longest session), fastest greeter
- feat(community): quote of the week – most liked pin board post, last week's winner as a notification
- feat(community): AFK king and jumper (jumps per raid night) boards
- feat(community): tracked on their own – bad luck streak, ghost runner, guard victims, spirit healer, flights, hearthstone, junk dealer, shopaholic, auctions, mails, interrupts, night owl, early bird, login streak (with badges)
- feat(community): badges in bronze, silver and gold for guild moments – in the armory, a "Badges" tab and a notification for your own new ones
- style(community): leaderboards in as many columns as fit, compact cards, scrolling
- fix(crafts): recipes of other professions no longer land under enchanting (craft window answered for every profession); old data is repaired
- feat(help): "Tests" tab with the whole test suite, /lg test list
- feat(test): /lg test greet, /lg test profsync, /lg test boards and /lg test badge (marked as test, sample data only)

## [1.0.48] – 2026-11-24

- change(trade): trade expiration timers only show for the master looter (option "Only when I am loot master", on by default)

## [1.0.47] – 2026-11-24

- fix(lootcouncil): loot master bar only shows for the real master looter – an unknown loot method no longer counts as master loot
- fix(lootcouncil): master looter read from the raid roster when available
- fix(lootcouncil): a test session left open no longer keeps the bar on screen (tests show it for 5 minutes)

## [1.0.46] – 2026-11-24

- feat(feed): officers delete feed entries for the whole guild – click an entry: delete it or all entries of that player
- feat(feed): deletions sync to members who were offline and keep deleted entries from coming back
- fix(blessings): bar keeps its rows in combat – only the numbers update, layout follows after combat
- fix(blessings): counts no longer drop to 0 in combat when the game hides aura data; the last reading is kept
- feat(test): /lg test feeddel adds a sample entry to try deleting

## [1.0.45] – 2026-11-24

- fix(feed): entries from others are checked – level/profession only from that player, loot only from someone in the same zone, awards only with the loot master's record
- fix(feed): guild firsts can no longer be stolen with a backdated entry; history batches never overwrite entries
- fix(feed): feed and loot history syncs only from guild members, only when we asked, only from the member who answered
- fix(lootcouncil): loot history only from the loot master who gave the item (officers may share everything)
- fix(sync): history requests by whisper are not answered (no data for players outside the guild)
- fix(sync): links, textures and colors from other players' data are removed; at most 6 notifications per player and minute
- fix(partner): Bund channel uses a secret key from the officers instead of a fixed name and password; the old channel is left
- fix(partner): presence is only taken under the sender's real name
- feat(partner): Key button – show or paste the key, officers send it or make a new one (/lg bund)
- feat(test): /lg test security runs forged messages through the checks
- fix(partner): last switch moves into the status line when the window is narrow

## [1.0.44] – 2026-11-24

- fix(cooldowns): icons on the group frames only show in a 5-man party – never in a raid, never solo
- change(cooldowns): group icons default to party only (also for existing settings, once)

## [1.0.43] – 2026-11-24

- fix(crafts): !lg answers are short – best match with at most two crafters plus "+N more matches", no more long lists
- fix(crafts): "Did you mean" and "too many" answers name only two recipes
- fix(crafts): the client that knows the asked recipe answers – clients without a match only answer when nobody else can

## [1.0.42] – 2026-11-24

- fix(crafts): !lg with a recipe link from the profession window ([Enchanting: Enchant Cloak - Agility]) finds the recipe
- fix(crafts): !lg ignores a "Profession:" or "Formula:"/"Pattern:" prefix in the question
- fix(crafts): exact recipe names always answer directly instead of "Did you mean"
- fix(crafts): every claim goes out within 1 s, so this version answers instead of older ones
- fix(crafts): question keys stay the same as in older versions (no double answers across versions)

## [1.0.41] – 2026-11-24

- change(ui): all German texts removed – the addon is English only
- fix(crafts): !lg answers only from English game clients, never with German recipe names
- fix(crafts): !lg answers from this version always win over older versions
- change(crafts): recipe search uses the names of your own client only
- change(cooldowns): raid cooldown and interrupt displays hidden by default (also for existing settings, once)
- change(slash): German command aliases removed (/lg berufe is now /lg professions)
- change(ui): theme and texture names in English (Ember, Void, Blood, Fel green, Flat, Gloss)
- docs: README in English

## [1.0.40] – 2026-11-24

- fix(armory): other members' model shows their race and gender – your own character no longer replaces it once it has loaded
- feat(test): /lg test model shows the race data and model mode of the member open in the armory

## [1.0.39] – 2026-11-24

- feat(crafts): !lg answers for a single recipe link the recipe as well – its tooltip shows the reagents
- fix(crafts): long crafter lists in !lg answers get shorter instead of cutting a link

## [1.0.38] – 2026-11-24

- fix(blessings): blessing bar fills in your blessings on first use – no right-click on Auto Assign needed
- fix(blessings): right-click on Auto Assign assigns once ("Blessings assigned" was shown twice)
- feat(blessings): lock button on the blessing bar – unlock and drag it where it is
- feat(trade): lock button on the trade expiration timers – unlock and drag them where they are
- fix(help): "/lg lc add all" description without a comparison

## [1.0.37] – 2026-11-24

- feat(blessings): blessing bar can show when solo (option "Show when solo", on by default)
- feat(blessings): plan blessings for every class when solo, on the page and the bar
- fix(blessings): changing one of your blessings no longer clears all your other assignments
- fix(armory): model uses the member's race and gender instead of your own character
- feat(armory): real model when the member is your target, mouseover or focus
- fix(profile): sync race id, gender, shirt and tabard for the armory model

## [1.0.36] – 2026-11-24

- fix(life): /lg irs opens your own life statistics again (/lg irs target for your target)
- change(ui): header map strip spans the full header and fades out slowly under the sliders

## [1.0.35] – 2026-11-24

- change(ui): English texts only, on German clients too
- fix(roster): spec, tree and class names in English ("Protection" instead of "Schutz"), also for data from German clients

## [1.0.34] – 2026-11-24

- fix(ui): sidebar pages tighten their rows in short windows and scroll as a last resort – no entries below the window edge

## [1.0.33] – 2026-11-24

- fix(feed): item names instead of raw item strings when the item is not cached yet; feed redraws once names arrive
- change(cd): attached group icons show a compact two-row sample while moving ("players without a group frame")

## [1.0.32] – 2026-11-24

- fix(ui): all shipped font cuts are preloaded during the loading screen – no blank texts in windows shown right after login
- fix(ui): "What's new" draws its texts again shortly after opening

## [1.0.31] – 2026-11-24

- fix(ui): shipped Barlow fonts are used directly (no pre-check); each text falls back to Arial Narrow only if the client refuses the file
- fix(ui): font folder follows the real addon folder name
- feat(ui): Barlow weights registered with LibSharedMedia for other addons
- change(test): /lg test font lists SetFont result per file, the font of the window title and refused files

## [1.0.30] – 2026-11-24

- fix(ui): font check accepts the path the client reports (slashes/case) – Barlow and all weights load instead of Arial Narrow
- change(ui): new "What's new" window – logo, version badge, one bullet per change with readable area names, window grows with its content

## [1.0.29] – 2026-11-24

- fix(ui): heavier Barlow cuts replaced with the original font files (the converted subsets did not load in game)
- feat(test): /lg test font shows which font files load and which are in use
- fix(ui): choosing a font weight switches the font to Barlow (weights only exist for Barlow)

## [1.0.28] – 2026-11-24

- feat(ui): third font weight "Bold"; hint that new font files need a full game restart
- change(ui): "Liebe Grüße" theme uses the lighter graphite base as well (no more dark navy)

## [1.0.27] – 2026-11-24

- change(ui): lighter, neutral graphite colors instead of dark slate blue
- feat(ui): font weight setting (Normal/Strong); Strong is the new default with heavier Barlow cuts
- change(roster): class/spec icons without colored border (roster, armory, compare, search)
- change(compare): better side tinted with a green edge, middle shows "+n iLvl" or "equal" with a tooltip
- fix(partner): online count only includes players from other guilds (Bund channel also carries our own guild)

## [1.0.26] – 2026-11-24

- fix(ui): list rows re-layout with the header – no text outside the table in narrow windows
- fix(roster): summary strip drops labels from the right when narrow (tooltip keeps all details)

## [1.0.25] – 2026-11-24

- fix(ui): header controls (opacity, scale, buttons) sit on solid header color – no map behind the sliders
- fix(help): area tabs move into their own row in narrow windows; quick start tiles grow with their text
- fix(roster): narrow window – guild switch moves into the summary row, filters keep their room
- fix(ui): segmented controls follow their width

## [1.0.24] – 2026-11-24

- feat(help): new help page – search, area tabs, quick start tiles, one grouped command table with run / put into chat
- feat(help): side cards for chat commands, tips and support; test commands behind a switch
- feat(ui): credits page – addon, all map strips with their author, font, licenses, thanks
- change(ui): map credit no longer shown in the page header (it is on the credits page)

## [1.0.23] – 2026-11-24

- feat(armory): compare – button in the armory opens a searchable member list (suggestions: you, same spec)
- feat(armory): compare view – gear slot by slot with item level difference, stats, talents, professions and attunements
- feat(armory): compare has "Back to armory", swap sides and "only differences"
- feat(ui): search menu widget (type to filter, arrow keys, Enter, Esc)
- feat(test): /lg test compare

## [1.0.22] – 2026-11-24

- change(notify): groups of 6+ show one class bar with the count instead of a row of icons; names stay in the hover tooltip
- fix(notify): hover pauses the timer bar and it resumes exactly where it stopped
- change(notify): boss test toast uses a mixed group from the roster

## [1.0.21] – 2026-11-24

- style(ui): addon tooltips in the window look – flat dark card, thin border, bronze corners
- style(armory): more room in the side cards; attunements and keys on separate lines; labelled character lines

## [1.0.20] – 2026-11-24

- feat(ui): Barlow ships with the addon and is the new default font (text: Semi Condensed, titles and numbers: Condensed)
- change(ui): Expressway and the other fonts stay selectable under Appearance

## [1.0.19] – 2026-11-24

- fix(ui): header map strips fade out to the right (fade baked into the textures)
- style(ui): logo block like the design – lapis light, larger stacked name, centered crest
- style(ui): status buttons on the dark base, footer in the header color

## [1.0.18] – 2026-11-24

- style(ui): every table gets its own dark frame with padding; larger row and header text
- style(ui): community, statistics and life-stats cards with bronze corners and engraved titles
- style(ui): separate windows (council, dialogs, what's new) carry bronze corner brackets

## [1.0.17] – 2026-11-24

- change(ui): light flash on the logo line and shine on the online bar loop while the window is open

## [1.0.16] – 2026-11-24

- style(ui): cooler slate base colors from the logo for all dark themes
- style(ui): sidebar like the design – stacked name, bronze group titles, compact items, solid selection
- feat(roster): summary strip with icons and big numbers above a framed table
- style(armory): larger stat values and card titles

## [1.0.15] – 2026-11-24

- style(ui): new look – bronze window frame and corner brackets on cards, engraved section titles
- feat(ui): sidebar status buttons – guild online, partner guild online, new feed entries
- feat(ui): online share bar under the status buttons; light flash along the logo line when the window opens
- feat(ui): map strips in the page header per page (option in Appearance), map credits in Help
- feat(roster): spec icons framed in the class color instead of class icons
- feat(armory): square spec portrait with class-colored frame

## [1.0.14] – 2026-11-24

- feat(notify): richer toasts – kicker, details per event, class icons of the group, item quality border
- feat(notify): draining timer bar with shine; hover pauses it
- feat(notify): level-ups show class and zone; epics show item level, slot, source and instance
- feat(notify): boss kills show instance, fight time, group size and the guild members
- change(notify): dungeon bosses no longer notify by default (option "Dungeon bosses too")
- feat(ui): "what's new" window after updates; `/lg changelog`
- fix(ui): toast text no longer overlaps its detail lines

## [1.0.13] – 2026-11-24

- change: remove credits and mentions of other addons from code, UI, README and changelog
- change: license texts moved to `Licenses/`
- change(cooldowns): default bar texture "Flach"; "classic look" preset
- change(slash): new alias `/lg life` for life stats

## [1.0.12] – 2026-11-23

- docs: rewrite changelog as short English commit messages

## [1.0.11] – 2026-11-23

- fix(trade): read trade time from the rendered bag tooltip instead of stale `C_TooltipInfo` data
- feat(trade): `/lg test trade raw` shows both sources side by side

## [1.0.10] – 2026-11-23

- feat(cooldowns): ask the player's addon for the real remaining time when clicking a running cooldown
- feat(cooldowns): fall back to the tracker's estimate when there is no answer
- feat(trade): close button; list stays hidden until a new tradeable item appears
- feat(trade): re-read times every minute while visible; hover shows the parsed tooltip text

## [1.0.9] – 2026-11-23

- docs: add `CHANGELOG.md`; README links to it

## [1.0.8] – 2026-11-23

- feat(tooltips): new settings page with live preview
- feat(tooltips): toggle each line (ilvl, enchants, spec, talents, professions, alts, attunements, note, version)
- feat(tooltips): compact or one-per-line layout, shift-only mode, partner guild support
- feat(tooltips): `/lg test tooltip`

## [1.0.7] – 2026-11-23

- feat(tooltips): show main professions only

## [1.0.6] – 2026-11-23

- feat(ui): all tooltips anchor at the mouse cursor (optional; talent tree excluded)

## [1.0.5] – 2026-11-23

- fix(feed): invalid `SetText` argument in feed tooltips
- fix(profile): secret number values when reading character stats

## [1.0.4] – 2026-11-23

- feat(armory): gear slots spread over the full height; icons and model scale with it

## [1.0.3] – 2026-11-23

- fix(trade): re-read trade times after login and on hover

## [1.0.2] – 2026-11-23

- fix(armory): read talents via `C_Traits` on Forever
- feat(armory): talent icons per tree and mini talent tree on hover; dual spec points
- feat(armory): responsive layout; slots like the character sheet
- fix(armory): model no longer reloads on every refresh
- fix(armory): hit includes hit rating; own stats shown live
- fix(profile): stats-only updates are accepted from other members
- feat(blessings): mouse wheel cycles blessings on bar and grid
- feat(blessings): test mode `/lg test bless`
- feat(notify): toasts and feed with details on hover (source, zone, duration, guild members)
- feat(inspect): read talents when inspecting
- feat: `/lg test armory` prints raw talent and stat values

## [1.0.1] – 2026-11-23

- fix(armory): talents no longer "unknown" when data is missing; clearer hint
- fix(armory): stats sync
- feat(armory): talents read from inspect

## [1.0.0] – 2026-11-23

- feat(armory): character view from the roster (gear, model, stats, talents, professions, attunements, alts)
- feat(roster): class icons, profession icons, data column, crown for the guild master
- feat(blessings): paladin assignments with live status, PallyPower sync and blessing bar
- feat(ui): refresh button in the window header
- feat(professions): crafters on hover and click

## [0.9.2]

- feat(sound): own quiet sounds with adjustable volume (default 5 %)

## [0.9.1]

- feat(loot): export formats rclc, gargul and nota
- feat(cooldowns): universal unit frame support with optional frame hint

## [0.9.0]

- feat(attune): raid attunements and dungeon keys (`/lg attune`)
- perf: no idle timers or periodic scans
- fix(ui): text overflow; narrow windows hide optional columns
- style: settings as two-column cards, new slider and list headers

## [0.8.9]

- feat(cooldowns): separate icon width/height, icon border options

## [0.8.8]

- feat(cooldowns): toggle displays directly in the list

## [0.8.7]

- feat(cooldowns): icons attached to group unit frames

## [0.8.6]

- feat(roster): switch between own and partner guild
- feat(partner): online presence via hidden channel
- fix(partner): `/who` no longer opens the who window

## [0.8.5]

- feat(profile): automatic alts per account, also across guilds
- fix(profile): loading profiles of offline members (duplicate message kind)

## [0.8.4]

- fix(crafts): duplicate enchanting entry

## [0.8.3]

- fix(crafts): Lua error when hovering a crafter
- feat(roster): larger detail panel with two-column gear

## [0.8.2]

- feat(professions): all transmutes and engineering cooldowns
- feat(loot): master looter bar only for the actual loot master

## [0.8.1]

- feat(cooldowns): no title bar while moving bars
- feat(partner): partner guild page via `/who`

## [0.8.0]

- feat(loot): master looter bar docks to the trade timers
- change(ui): council window and life stats move by their title bar
- change(loot): "send setup" only for council members

## [0.7.9]

- feat(roster): weighted columns
- change(ui): main window above HUD elements; dialogs above it

## [0.7.8]

- feat(roster): profession abbreviations
- feat(ui): all windows resizable and responsive

## [0.7.7]

- feat(loot): master looter bar tooltips and icons
- feat(cooldowns): visible column settings
- feat(loot): readable export format names

## [0.7.6]

- fix(ui): "Font not set" when unlocking elements
- feat(loot): master looter bar in test mode

## [0.7.5]

- fix(crafts): Lua error in item tooltips
- feat(loot): compact master looter bar
- feat(trade): trade expiration timers
- feat(ui): redesigned unlock mode with arrow-key nudging
- feat(stats): dungeons & raids tab

## [0.7.4]

- feat(roster): profession abbreviations; crafting price in tooltips
- feat(loot): master looter bar and options
- feat(ui): right-click menu in unlock mode
- feat(stats): resizable life stats window
- feat(cooldowns): up to 12 columns and display conditions
- feat(professions): profession cooldowns (`/lg profcd`)

## [0.7.3]

- feat(stats): life stats for targets in their own window

## [0.7.2]

- feat(notify): notifications page (levels, epic loot, boss kills, firsts, joins)
- fix(feed): loot detection with missing client strings

## [0.7.1]

- feat(crafts): fuzzy `!lg` recipe search
- fix(crafts): never auto-post in combat

## [0.7.0]

- feat(stats): life statistics tab
- feat: `/lg test` commands for every module

## [0.6.9]

- feat(ui): unlock mode for all elements (`/lg move`)

## [0.6.8]

- feat(ui): drag displays with grid and snapping
- feat: modules page (`/lg modules`)

## [0.6.7]

- feat(cooldowns): custom bars with templates

## [0.6.6]

- style(cooldowns): classic bar look by default
- feat(cooldowns): track players without addon

## [0.6.5]

- fix(community): post text visible again
- feat(community): officers can remove posts

## [0.6.4]

- change(community): removed flask and food leaderboards; rebuilt board
- feat(loot): item actions button
- feat(crafts): material costs and price sources

## [0.6.3]

- feat(loot): right-click menus for players and items

## [0.6.2]

- feat(loot): queue from bags without chat commands

## [0.6.1]

- change: removed gold planner
- feat: command help per module
- fix(ui): own windows above the main window

## [0.6]

- feat(crafts): guild crafting tab with crafter tooltips
- feat(crafts): shared recipe catalog and specializations
- change: removed external codex integration

## [0.5]

- feat(community): leaderboards, board and fail-pull vote
- feat(stats): dungeon runs, raid nights, kills, deaths
- feat(crafts): `!lg` recipe answers in guild chat
- feat: automatic group role, import/export, toggleable modules
- feat(loot): configurable buttons, reasons, rolls, auto-pass
- feat(cooldowns): custom names and colors
- feat(professions): own professions page
