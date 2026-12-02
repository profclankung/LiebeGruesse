-- Strings (English only): cooldown display templates, template picker, data note
local _, ns = ...
local L = ns.L

local strings = {
    -- template picker
    CD_TPL_PICK_TITLE = "New cooldown display",
    CD_TPL_PICK_HINT = "Start with a template – spells, size and position can be changed afterwards.",
    CD_TPL_SPELLS = "Spells: %s",
    CD_TPL_CLICK = "Click: create this display",
    CD_ADD_DISPLAY_TIP = "Pick a template: interrupts at the party frames, raid defensives, battle res, tank or healer cooldowns …",
    -- templates (existing keys get clearer texts here)
    CD_TPL_partykicks = "Interrupts at party frames",
    CD_TPL_partykicks_TIP = "Each party member's interrupt as an icon left of their unit frame – bright when ready, dark with the seconds left on cooldown. 5-man party only.",
    CD_TPL_kicks = "Interrupt bars",
    CD_TPL_kicks_TIP = "All interrupts as bars; in a raid only from your own raid group.",
    CD_TPL_raiddef = "Raid defensives & externals",
    CD_TPL_raiddef_TIP = "Blessing of Protection / Sacrifice / Freedom, Power Infusion, Innervate, Mana Tide, Tranquility, Lay on Hands, Fear Ward.",
    CD_TPL_bres = "Battle res & soulstones",
    CD_TPL_bres_TIP = "Rebirth, Soulstone, Divine Intervention and Reincarnation – ready ones on top.",
    CD_TPL_tanks = "Tank cooldowns",
    CD_TPL_tanks_TIP = "Shield Wall, Last Stand, Barkskin, Frenzied Regeneration, Blessing of Sacrifice / Protection, Challenging Shout / Roar …",
    CD_TPL_healing = "Healer cooldowns",
    CD_TPL_healing_TIP = "Innervate, Mana Tide, Power Infusion, Tranquility, Nature's Swiftness, Inner Focus, Divine Favor, Lay on Hands, Rebirth …",
    CD_TPL_cc = "Crowd control & utility",
    CD_TPL_cc_TIP = "Stuns, fears, traps and other crowd control as icons with names.",
    CD_TPL_taunts = "Taunts",
    CD_TPL_taunts_TIP = "Taunt, Growl, Mocking Blow, Challenging Shout and Challenging Roar.",
    CD_TPL_immunities = "Immunities",
    CD_TPL_immunities_TIP = "Ice Block, Divine Shield, Blessing of Protection / Freedom.",
    CD_TPL_mine = "My own cooldowns",
    CD_TPL_mine_TIP = "All tracked spells of your class, only your own.",
    CD_TPL_empty = "Empty display",
    CD_TPL_empty_TIP = "You pick the spells yourself.",
    -- how the data arrives
    CD_HOW_TITLE = "How cooldowns arrive",
    CD_HOW_TEXT = "Your own cooldowns come straight from the game. Other players' cooldowns arrive as hidden addon messages – only from group members who run this addon or another tracker that sends the shared cooldown format. Players without one are only covered when the game shows their cast (estimated with the base cooldown). While the game blocks addon messages (boss encounters, combat and other restricted situations), nothing is sent: running cooldowns keep counting down, and other players' entries fade until fresh information arrives.",
    -- look
    CD_DIM_CD = "Darken icons on cooldown",
    CD_DIM_CD_TIP = "Ready icons stay bright, icons on cooldown turn dark with the seconds left on top.",
    CD_FADE_STALE = "Fade without fresh data",
    CD_FADE_STALE_TIP = "While the game blocks addon messages nobody can send their cooldowns. Other players' entries fade until fresh information arrives (a cast the game shows counts too).",
    CD_STALE_ALPHA = "Opacity without fresh data",
    -- display options: visibility, players, rows per player
    CD_VISIBILITY = "When to show",
    CD_WHEN_SOLO_TIP = "Outside of a group only your own cooldowns can show.",
    CD_HIDE_IDLE = "Hide while nothing is on cooldown",
    CD_HIDE_IDLE_TIP = "The whole display disappears while every cooldown in it is ready and comes back with the next one used.",
    CD_PLAYERS_SECTION = "Players & sorting",
    CD_SORT_CLASS = "By class",
    CD_HIDE_READY_TIP = "Ready cooldowns are left out – only running ones are listed.",
    CD_MAX_ENTRIES = "Max entries",
    CD_MAX_ENTRIES_TIP = "Shows at most this many bars or icons (after sorting).",
    CD_MAX_ALL = "All",
    CD_BY_PLAYER = "One row per player",
    CD_BY_PLAYER_TIP = "Each player gets a row: the name in class colour, then their icons.",
    CD_NAME_WIDTH = "Name width",
    CD_ATTACH_BOX_TIP = "The icons hang at the group frames. This box only shows players without a visible group frame.",
    -- settings page order (most important first)
    CD_TAB_GENERAL = "General",
    CD_SECTION_BASICS = "Display",
    CD_SECTION_SIZE = "Size & position",
    CD_SECTION_ADVANCED = "Fine-tuning",
    -- tests
    CD_TEST_KICKS_STARTED = "Test: interrupts at five sample party frames for 30 seconds (nothing is sent).",
    CD_TEST_FADE_STARTED = "Test: the game pretends to block addon messages for 20 seconds – the test players' entries fade, running timers keep counting.",
}
for k, v in pairs(strings) do L[k] = v end
