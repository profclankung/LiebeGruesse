-- Strings (English only): blessing overview for raid leaders, feed, armory model
local _, ns = ...
local L = ns.L

local strings = {
    -- blessing overview (no paladin needed)
    BLESS_OV_TITLE = "Blessings", BLESS_OV_MOVER = "Blessing overview (raid lead)",
    BLESS_OV_SECTION = "Overview for raid leaders",
    BLESS_OV_NOTE = "For raid leaders and players who are no paladin: one line per class with the blessings the paladins planned and how many have them. Paladins always get the icon (click: quick assign) and the full list while their bar is switched off. Off by default.",
    BLESS_OV_MODE = "Show the overview", BLESS_OV_MODE_OFF = "Off", BLESS_OV_MODE_LEAD = "As lead/assist", BLESS_OV_MODE_ALWAYS = "In a group",
    BLESS_OV_MODE_TIP = "As lead/assist: only while you lead the group or are an assistant. In a group: in every group. Only shown when a paladin is in the group.",
    BLESS_OV_MENU_LIST = "Full overview", BLESS_OV_MENU_LIST_PAL = "Paladins with the blessing bar on keep the icon.", BLESS_OV_MENU_SETTINGS = "Blessing settings",
    BLESS_OV_RCLICK_MENU = "Right-click: menu (assignments, overview, bar, settings)",
    BLESS_OV_COMPACT = "Compact overview", BLESS_OV_COMPACT_TIP = "Smaller lines and icons, the class icon without its name – the full list takes far less room.",
    BLESS_OV_MIN = "Show as an icon (like the bell)", BLESS_OV_MIN_TIP = "A small icon like the notification bell: green sparkles when every planned blessing is up, otherwise a red badge with the number of missing blessings. Click: quick assign, right-click: the full overview; it moves in unlock mode.",
    BLESS_OV_TRY = "Try it", BLESS_OV_MINIMIZE = "Minimise to the icon",
    BLESS_OV_ALL_UP = "Every planned blessing is up", BLESS_OV_ALL_UP_SHORT = "All up",
    BLESS_OV_MISSING_N = "%d blessings missing", BLESS_OV_MISSING_SHORT = "%d missing", BLESS_OV_MISSING_HEAD = "Missing",
    BLESS_OV_NOTHING = "No blessings planned yet", BLESS_OV_NONE_CLASS = "No paladin gives this class a blessing.",
    BLESS_OV_NONE_SHORT = "nothing planned", BLESS_OV_SINGLES = "single blessings",
    BLESS_OV_CLICK_MIN = "– (top right): minimise to the icon",
    BLESS_OV_CLICK_QUICK = "Click: quick assign", BLESS_OV_RCLICK_OPEN = "Right-click: open the overview",
    BLESS_OV_RCLICK_BAR = "Right-click: blessing bar on / off",
    BLESS_PAL_ICON = "Blessing icon (like the bell)",
    BLESS_PAL_ICON_TIP = "A small icon like the notification bell: red badge with the missing blessings, green when all are up. Click: quick assign, right-click: blessing bar on / off. Moves in unlock mode.",
}
for k, v in pairs(strings) do L[k] = v end

-- life statistics at the character pane
for k, v in pairs({
    LIFE_DOCK = "Dock to the character pane", LIFE_DOCK_TIP = "Sits right of the character pane and opens and closes with it.",
    LIFE_DOCKED = "Docked to the character pane", LIFE_DOCKED_TIP = "Drag the window to detach it; click to detach.",
    LIFE_PANE_TIP = "Click: your life statistics next to the character pane (click again to close). Drag the window away to detach it.",
    LIFE_PANE_BUTTON = "Button on the character pane", LIFE_PANE_BUTTON_TIP = "A \"Statistics\" button below the character pane opens this window docked to it.",
}) do L[k] = v end

for k, v in pairs({
    LCP_ROLL_ASKED = "The loot master asks you to roll – click Roll in the loot pop-up.",
}) do L[k] = v end

-- performance card (test suite) and /lg test perf
for k, v in pairs({
    PERF_SECTION = "Performance",
    PERF_NOTE = "What the addon holds right now. \"Compare\" remembers the values – press it again later and the change shows in brackets. The stress test opens every page a few times and shows whether that gets slower.",
    PERF_MEM = "Addon memory", PERF_MEM_TIP = "Lua memory of this addon (the game frees unused memory on its own from time to time).",
    PERF_FRAMES = "Frames in the game", PERF_MOTION = "Animations", PERF_THEME = "Theme registry", PERF_TOASTS = "Notifications",
    PERF_NOT_MEASURED = "not measured yet – press Compare",
    PERF_STRESS_LAST = "Last stress test", PERF_STRESS_NONE = "not run yet",
    PERF_STRESS_TIP = "Time for one round through all pages: first round → last round. Red: it got clearly slower – that is a leak worth reporting.",
    PERF_SLOWEST = "Slowest pages",
    PERF_SNAPSHOT = "Compare", PERF_SNAPSHOT_TIP = "Prints the values to chat and remembers them; the next press shows the difference.",
    PERF_STRESS = "Stress test", PERF_STRESS_BUSY = "The stress test is running already.",
    PERF_STRESS_COMBAT = "Not in combat.",
    PERF_STRESS_START = "Stress test: %d pages, %d rounds – one page every 0.05 s, please wait.",
    PERF_STRESS_DONE = "Stress test done: first round %.0f ms, last round %.0f ms · memory %+d KB · frames %+d · slowest: %s",
}) do L[k] = v end

-- test suite: "Most important" view
for k, v in pairs({
    TESTS_TAB_IMPORTANT = "Most important",
    TESTS_TAB_ALL = "All tests",
    TESTS_IMPORTANT_COUNT = "%d most important tests (of %d)",
}) do L[k] = v end

-- "⋮" text looks: blessing bar, blessing overview, trade timers
for k, v in pairs({
    BLESS_LOOK_NAMES = "Player names", BLESS_LOOK_TIMES = "Time texts", BLESS_LOOK_COUNTS = "Counts",
    BLESS_OV_LOOK_NAMES = "Class names", BLESS_OV_LOOK_BADGE = "Badge number", BLESS_OV_LOOK_COUNTS = "Counts and times",
    TT_LOOK_TITLE = "Title", TT_LOOK_NAMES = "Item names", TT_LOOK_TIMES = "Time left",
}) do L[k] = v end

-- Speedruns page (redesign): instance column, hero card, pace bars, My runs tiles and weeks
for k, v in pairs({
    RUN_LB_RECORDS = "Records", RUN_LB_NONE = "No runs yet",
    RUN_PB_RECORD = "PB record", RUN_PB_GAP = "PB %s", RUN_REC_GAP = "Record %s",
    RUN_HERO_KICK = "%s · Level %d · %d bosses", RUN_YOUR_BEST = "Your best",
    RUN_GUILD_RUNS = "Guild runs", RUN_GUILD_RUNS_SUB = "verified",
    RUN_WHICH_GUILD = "Guild", RUN_WHICH_MINE = "With me", RUN_SHOW_INVALID_RUNS = "Show invalid runs",
    RUN_LB_FOOT = "Top 10 · %s · class tiles: grey = guest, %s = runs with you",
    RUN_FOOT_PEN = "+%d s per death", RUN_FOOT_NOPEN = "no death penalty",
    RUN_ROW_TIP = "Click: details · right-click: share",
    RUN_CHIP_FULL = "Full clear", RUN_SPLITS_VS = "vs #%d %s",
    RUN_PACE_COLS = "Part · Pace", RUN_PACE_FASTER = "faster", RUN_PACE_SLOWER = "slower",
    RUN_LIVE_KICK = "Run in progress · %s",
    RUN_LIVE_SUB = "%d of %d bosses · next: %s · %s", RUN_LIVE_SUB_N = "%d bosses · %s", RUN_LIVE_VS = "%s vs your best",
    RUN_ST_CLEARS = "Full clears", RUN_ST_CLEARS_SUB = "%d dungeons",
    RUN_ST_PB = "Personal bests", RUN_ST_PB_SUB = "%d this week",
    RUN_ST_GUILD = "Guild records", RUN_ST_GUILD_NONE = "none yet", RUN_ST_GUILD_MORE = "%s +%d",
    RUN_ST_FLAWLESS = "Flawless", RUN_ST_FLAWLESS_SUB = "runs without a death",
    RUN_COL_VSBEST = "vs your best", RUN_NEW_BEST = "new best", RUN_ST_RANK = "#%d in the guild",
    RUN_WEEK_THIS = "This week", RUN_WEEK_LAST = "Last week", RUN_WEEK_OF = "Week of %s",
    RUN_MINE_CLICK = "Click: open in the leaderboard",
    RUN_BOSS_HEAD = "%d runs · %d wipes", RUN_BOSS_OTHER = "Other",
}) do L[k] = v end

-- module switches, fresh-install defaults, setup (font, blessings)
for k, v in pairs({
    PAGE_QUICKBAR = "Quick actions",
    MOD_QUICKBAR_TEXT = "The quick actions bar: craft requests, greetings and other lines that wait for a click. Off by default.",
    MOD_QOL_TEXT = "The quality of life helpers: Righteous Fury and aggro warnings, texts, target debuffs, healer mana, auto need, item manager, time to kill, lava jump. Each one has its own switch on its page.",
    MOD_TOOLTIPS_TEXT = "Extra lines in tooltips: item level, enchants, spec, professions, main/alts of guild members and who can craft an item.",
    MOD_ATTUNE_TEXT = "Attunements of the guild: who has which raid attunement.",
    MOD_COGUILD_TEXT = "Partner guild: who of the partner guild is online, and the shared channel.",
    FONT_GAME = "Game font",
    SETUP_SEC_FONT = "Font",
    SETUP_FONT_TIP = "The font of the addon's own windows, bars and tooltips. The game's texts and other addons keep their fonts.",
    SETUP_STEP_BLESS = "Blessings", SETUP_HEAD_BLESS = "The blessing bar for paladins and an overview icon for raid leaders – both start switched off.",
    SETUP_BLESS_ICON_SAMPLE = "Green when every planned blessing is up, otherwise the number missing. Click: the full overview.",
    SETUP_BLESS_NONE = "Nothing on screen – switch the overview on to get an icon like the bell.",
    SETUP_BLESS_PAL_NOTE = "Your blessing bar is on: the overview stays an icon for you while the bar shows (click: quick assign).",
}) do L[k] = v end

-- cooldowns (only ready, own cooldowns, column names), /lg pp
for k, v in pairs({
    CD_SHOW_WHICH = "Show", CD_SHOW_ALL = "All", CD_SHOW_RUNNING = "Running", CD_SHOW_READY = "Ready",
    CD_SHOW_WHICH_TIP = "All: every cooldown. Running: only cooldowns that are counting down. Ready: only cooldowns that can be used now – one comes back as soon as it is ready.",
    CD_HIDE_OWN = "Hide my own cooldowns", CD_HIDE_OWN_TIP = "Your own cooldowns are left out of every display. The group still sees them.",
    CD_RENAME_COLUMN = "Rename column", CD_RENAME_COLUMN_TIP = "Click: give the column a name of its own – only here on the board, for the overview. Empty: back to the default.",
    CD_COLUMN_NAME_PH = "Column name",
    BLESS_PP_BAR_ON = "Blessing bar on (/lg pp again: off).", BLESS_PP_BAR_OFF = "Blessing bar off.",
    BLESS_PP_OV_ON = "Blessing overview on (/lg pp again: off).", BLESS_PP_OV_SOLO = "Blessing overview on – it shows while you are in a group (/lg pp again: off).",
    BLESS_PP_OV_OFF = "Blessing overview off.",
}) do L[k] = v end

-- cooldowns: combined templates
for k, v in pairs({
    CD_TPL_CREATE = "Create display", CD_TPL_CREATE_N = "Create display (%d combined)",
    CD_TPL_NONE = "Nothing picked yet – click the templates to combine.",
    CD_TPL_CLICK_PICK = "Click: pick it (again: take it back) – several picked templates make one display",
}) do L[k] = v end

-- unlock mode: anchoring, the UI addon's elements, discard / done; cooldowns: copy look
for k, v in pairs({
    MOVE_ANCHOR_TO = "Anchor to…", MOVE_ANCHOR_REMOVE = "Remove anchor (%s)",
    MOVE_ANCHOR_SIDE = "Side of %s", MOVE_SIDE_RIGHT = "Right of it", MOVE_SIDE_LEFT = "Left of it",
    MOVE_SIDE_TOP = "Above it", MOVE_SIDE_BOTTOM = "Below it",
    MOVE_PICK_HINT = "click the element to anchor to (Escape: cancel)",
    MOVE_ANCHOR_LOOP = "Can't anchor there – that element already hangs on this one.",
    MOVE_DISCARD = "Discard", MOVE_DISCARD_TIP = "Leaves unlock mode and puts back everything as it was when it opened: positions, sizes, scales and anchors.",
    MOVE_DONE_TIP = "Leaves unlock mode and keeps the changes (Escape does the same).",
    MOVE_EUI = "UI addon", MOVE_EUI_TIP = "Shows the elements of your UI addon (EllesmereUI) in their own colour – targets for \"Anchor to…\" and the magnet. Move them in its own unlock mode.",
    MOVE_EUI_ELEMENT_TIP = "Element of your UI addon – a target for \"Anchor to…\". It is moved in the UI addon's own unlock mode.",
    CD_COPY_LOOK = "Apply look from…",
    CD_COPY_LOOK_TIP = "Copies sizes, texture, font, texts, colours and fades of another display onto this one. Spells, players, conditions and position stay their own.",
    CD_COPY_LOOK_DONE = "Look of %s applied.",
}) do L[k] = v end
