-- Strings (English only): unlock mode details (previews, info line, Shift) and the
-- control strips on the elements (lock, close, minimise)
local _, ns = ...
local L = ns.L

for k, v in pairs({
    MOVE_ALT_HINT = "Hold Shift while dropping: no snapping",
    MOVE_FREE = "Shift: free",
    COLOR_PICKER = "Color Picker", COLOR_NEW = "New", COLOR_PREV = "Prev", COLOR_CANCEL = "cancel", COLOR_RECENT = "Recent Colors",
    NAV_POWER_OFF = "Switch this module off (only for you).", NAV_POWER_ON = "Switch this module on.",
    NAV_MODULE_OFF = "Switched off – the power button on the right switches it on.",
    PERF_MEM_START = "Measuring memory – a few seconds …",
    PERF_REC_TITLE = "Performance recording", PERF_REC_COPY = "Ctrl+A, Ctrl+C – then paste it where you report the problem.",
    PERF_REC_START = "Recording %d s – use the game as usual (open the window, switch pages, …). The report opens by itself.",
    PERF_REC_BUSY = "A recording is already running.",
    PERF_FIGHT_ON = "Fight test on: every fight is recorded, a summary follows each fight (the bar, if on, marks the fight). /lg perf last = full report, /lg perf fight = off (also off after /reload).",
    PERF_BAR_ON = "Performance bar on – drag to move, right-click: last fight report, Shift+right-click or /lg perf bar: hide.",
    PERF_BAR_OFF = "Performance bar off.",
    PERF_BAR_FIGHT = "|cffff8a4aFight|r · ",
    PERF_BAR_TIP_TITLE = "Liebe Grüße – performance",
    PERF_BAR_TIP = "Time the addon's code takes per frame and its share of the frame time (green under 1 %, yellow under 3 %), the fps now and about the fps without the addon. Updated twice a second.\n\nDrag: move · Right-click: report of the last fight · Shift+right-click: hide",
    PERF_FIGHT_OFF = "Fight test off.",
    PERF_FIGHT_NONE = "No fight recorded yet – /lg perf fight, then fight.",
    PERF_FIGHT_DONE = "Fight %.0f s: %saddon %.2f ms/frame (%.1f%%)|r · %.0f fps, ~%.0f without the addon · busiest: %s · /lg perf last",
    PERF_LIVE = "LG: %s%5.2f ms/frame (%4.1f%%)|r · %3.0f fps · ~%3.0f without",
    PERF_LIVE_WAIT = "LG fight test – measuring …",
    MOVE_ON = "Enabled", MOVE_OFF = "Disabled", MOVE_DONE = "Done", MOVE_POSITIONS = "positions",
    MOVE_GRID_LINES = "Grid lines", MOVE_SNAP_GRID = "Snap to grid", MOVE_GRID_SIZE = "Grid size",
    MOVE_GRID_SIZE_TIP = "Click: 8, 16 or 32 px between the grid lines (Shift + arrow keys move by one step).",
    TEXT_OUTLINE = "Outline", TEXT_OUTLINE_NONE = "None", TEXT_OUTLINE_SHADOW = "Drop shadow",
    TEXT_OUTLINE_THIN = "Outline", TEXT_OUTLINE_THICK = "Thick outline",
    TEXT_COLOR = "Color", TEXT_COLOR_RESET = "Back to the default colour", TEXT_CLASS_COLOR = "Class colour", TEXT_OFFSET_X = "X offset", TEXT_OFFSET_Y = "Y offset",
    MOVE_MAGNET = "Magnet", MOVE_MAGNET_TIP = "Dropped elements snap to the screen's centre lines and to the edges and centres of nearby elements – ours and those of your UI addons (unit frames, action bars, resource bars …). Guide lines show where. Hold Shift: free.",
    MOVE_INFO_W = "W match", MOVE_INFO_H = "H match", MOVE_INFO_ANCHORED = "Anchored",
    MOVE_INFO_PREVIEW = "Preview", 
    MOVE_GEAR = "Options", MOVE_GEAR_TIP = "Size, element options and reset (also right-click).",
    MOVE_CTL_EXPAND = "Expand", MOVE_CTL_EXPAND_TIP = "Shows the whole element again.",
    MOVE_CTL_MIN_TIP = "Collapses it to its title bar – click again to expand.",
    MOVE_CTL_COMBAT = "Not during combat – try again after the fight.",
    TT_MIN_TIP = "Collapses the list to its title with the number of items.",
    TT_TITLE_N = "%s (%d)",
    LCB_CLOSE_TIP = "Hides the bar – it is back with the next loot method change or zone (or /lg lc bar).",
    LCB_MIN_TIP = "Collapses the bar to its title (items given / total).",
    BLESS_OV_CLOSE_TIP = "Hides the overview – it is back when you join a group or change zone (Blessings › Settings switches it off for good).",
    BLESS_OV_CLOSED = "Blessing overview hidden – it is back with the next group or zone.",
    BLESS_BAR_MIN_TIP = "Shrinks the bar to the button; the keys for “Cast next” keep working (not during combat). Right-click the button › Blessing bar brings it back.",
}) do L[k] = v end

for k, v in pairs({
    MOVE_ALT_LINE = "Shift + drag: move",
    MOVE_ALT_DRAG_TIP = "Drag to move it – the spot is saved (no grid snapping). Right-click: options.",
    MOVE_ALT_COMBAT = "Shift + drag: this element can't be moved during combat – try again after the fight.",
    MOVE_PREVIEWS = "Previews", MOVE_PREVIEWS_TIP = "Faint previews of the elements inside their placeholders (off by default).",
}) do ns.L[k] = v end
