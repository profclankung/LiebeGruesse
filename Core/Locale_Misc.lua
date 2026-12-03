-- Strings (English only): blessing overview for raid leaders, feed, armory model
local _, ns = ...
local L = ns.L

local strings = {
    -- blessing overview (no paladin needed)
    BLESS_OV_TITLE = "Blessings", BLESS_OV_MOVER = "Blessing overview (raid lead)",
    BLESS_OV_SECTION = "Overview for raid leaders",
    BLESS_OV_NOTE = "For players who are no paladin: one line per class with the blessings the paladins planned and how many have them. Paladins use the blessing bar.",
    BLESS_OV_MODE = "Show the overview", BLESS_OV_MODE_OFF = "Off", BLESS_OV_MODE_LEAD = "As lead/assist", BLESS_OV_MODE_ALWAYS = "In a group",
    BLESS_OV_MODE_TIP = "As lead/assist: only while you lead the group or are an assistant. In a group: in every group.",
    BLESS_OV_MIN = "Minimised (badge only)", BLESS_OV_MIN_TIP = "A small square: a tick when every planned blessing is up, otherwise red with the number of missing blessings. Click it to open the overview.",
    BLESS_OV_TRY = "Try it", BLESS_OV_MINIMIZE = "Minimise to a badge",
    BLESS_OV_ALL_UP = "Every planned blessing is up", BLESS_OV_ALL_UP_SHORT = "All up",
    BLESS_OV_MISSING_N = "%d blessings missing", BLESS_OV_MISSING_SHORT = "%d missing", BLESS_OV_MISSING_HEAD = "Missing",
    BLESS_OV_NOTHING = "No blessings planned yet", BLESS_OV_NONE_CLASS = "No paladin gives this class a blessing.",
    BLESS_OV_NONE_SHORT = "nothing planned", BLESS_OV_SINGLES = "single blessings",
    BLESS_OV_CLICK_OPEN = "Click: open the overview", BLESS_OV_CLICK_MIN = "– (top right): minimise to a badge",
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
