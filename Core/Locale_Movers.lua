-- Strings (English only): unlock mode details (previews, info line, Alt) and the
-- control strips on the elements (lock, close, minimise)
local _, ns = ...
local L = ns.L

for k, v in pairs({
    MOVE_ALT_HINT = "Hold Alt while dropping: no snapping",
    MOVE_FREE = "Alt: free",
    MOVE_INFO_W = "W match", MOVE_INFO_H = "H match", MOVE_INFO_ANCHORED = "Anchored",
    MOVE_INFO_PREVIEW = "Preview", MOVE_INFO_HIDDEN = "Not on screen",
    MOVE_GEAR = "Options", MOVE_GEAR_TIP = "Size, element options and reset (also right-click).",
    MOVE_CTL_EXPAND = "Expand", MOVE_CTL_EXPAND_TIP = "Shows the whole element again.",
    MOVE_CTL_MIN_TIP = "Collapses it to its title bar – click again to expand.",
    MOVE_CTL_COMBAT = "Not during combat – try again after the fight.",
    MOVE_CTL_TEST = "Control strips: hover an element to see lock, close and minimise (test timer for 30 s).",
    RUN_TIMER_CLOSE_TIP = "Hides the timer for this run – it is back with the next run.",
    RUN_TIMER_MIN_TIP = "Collapses it to the running time – expand it for the splits.",
    TT_MIN_TIP = "Collapses the list to its title with the number of items.",
    TT_TITLE_N = "%s (%d)",
    LCB_CLOSE_TIP = "Hides the bar – it is back with the next loot method change or zone (or /lg lc bar).",
    LCB_MIN_TIP = "Collapses the bar to its title (items given / total).",
    BLESS_OV_CLOSE_TIP = "Hides the overview – it is back when you join a group or change zone (Blessings › Settings switches it off for good).",
    BLESS_OV_CLOSED = "Blessing overview hidden – it is back with the next group or zone.",
    BLESS_BAR_MIN_TIP = "Collapses the bar to its header and the Auto button (not during combat).",
    FP_ICON_CLOSE_TIP = "Hides the square for this vote – the next fail-pull vote shows it again.",
    FP_MIN_TIP = "Shrinks the vote to the small square – click the square to vote.",
}) do L[k] = v end

for k, v in pairs({
    MOVE_ALT_LINE = "Alt + drag: move",
    MOVE_ALT_DRAG_TIP = "Drag to move it – the spot is saved (no grid snapping). Right-click: options.",
    MOVE_ALT_COMBAT = "Alt + drag: this element can't be moved during combat – try again after the fight.",
    MOVE_PREVIEWS = "Previews", MOVE_PREVIEWS_TIP = "Faint previews of the elements inside their placeholders (off by default).",
}) do ns.L[k] = v end
