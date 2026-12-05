-- Strings (English only): loot council – session / looted / history views,
-- loot master list, trade hand-over, answer popup and council window look
local _, ns = ...
local L = ns.L

local strings = {
    -- page: views, search, filters, numbers
    LCS_TAB_LOOT = "Loot",
    LCS_VIEW_SESSION = "Session", LCS_VIEW_LOOTED = "Looted",
    LCS_SEARCH = "Item or character",
    LCS_LAST_RAID = "Last raid", LCS_ALL = "All",
    LCS_SCOPE_TIP = "Last raid: the newest raid evening (until 6 in the morning). All: every evening.",
    LCS_STAT_ENTRIES = "Entries", LCS_STAT_LAST = "Last raid", LCS_STAT_LATEST = "Latest",
    LCS_COL_CHARACTER = "Character", LCS_COL_NEED = "Need", LCS_COL_BOSS = "Boss", LCS_COL_TRADE = "Trade",
    LCS_COL_STATE = "State", LCS_COL_LEFT = "Tradeable",
    -- session view
    LCS_LIVE_SESSION = "Running session", LCS_LAST_SESSION = "Last session (ended)",
    LCS_NO_SESSIONS = "No session yet",
    LCS_PICK_TIP = "The running session or an earlier one of the shown raid evenings.",
    LCS_STATE_VOTING = "Voting · %d/%d answered", LCS_STATE_AWARDED = "Awarded",
    LCS_SESSION_INFO = "%d of %d items given · %s distributes",
    LCS_SESSION_EMPTY = "No session to show.",
    LCS_SESSION_EMPTY_HINT = "A running session and the sessions of the chosen raid evening show here.",
    LCS_SHOW_SESSION = "Show this session",
    -- looted view
    LCS_WAITING = "Waiting for the trade", LCS_OLD = "Not traded (time is up)", LCS_IN_BAGS = "In your bags · not awarded",
    LCS_QUEUED = "Queued for the next session",
    LCS_LOOTED_INFO = "%d waiting for the trade · %d traded",
    LCS_LOOTED_EMPTY = "Nothing looted in this raid yet.",
    LCS_LOOTED_EMPTY_HINT = "Awards of the raid evening, tradeable loot in your bags and the queue show here.",
    LCS_MARK_TRADED = "Mark as traded", LCS_MARK_UNTRADED = "Mark as not traded",

    -- loot master list
    LMB_TITLE = "Loot master", LMB_GIVEN = "%d/%d given", LMB_COUNCIL = "Council",
    LMB_OPEN = "Open · %d/%d answered", LMB_NO_AWARD = "No award",
    LMB_TRADE = "Trade", LMB_TRADE_LEFT = "Trade · %s", LMB_TRADED = "Traded", LMB_KEPT = "Kept",
    LMB_TRADE_NOT_IN_BAGS = "Trade · not in your bags",
    LMB_STATE_open = "Open – the council still votes", LMB_STATE_trade = "Still to trade", LMB_STATE_traded = "Traded",
    LMB_STATE_kept = "Kept by the loot master", LMB_STATE_noaward = "No award",
    LMB_BOX_MARK = "Click: mark as traded (it is ticked off by itself when the trade completes).",
    LMB_BOX_UNMARK = "Click: mark as not traded.",
    LMB_CLICK_SESSION = "Click: open it in the council window.", LMB_CLICK_PAGE = "Click: show tonight's loot on the Loot Council page.",
    LMB_EMPTY = "No items this raid yet. Queue loot or start a session.",
    LMB_MORE = "+%d more",
    LMB_HINT = "A list of the session's items and tonight's awards with their state and trade time, and the most used council buttons. Only for the master looter.",
    LMB_WIDTH = "List width", LMB_WIDTH_TIP = "When docked, the list takes the width of the trade timers.",
    LMB_ROWS = "Items shown at most", LMB_TEST = "Try it (2 min)",

    -- trade hand-over
    LCT_KICKER = "Loot council", LCT_FOR = "for %s",
    LCT_LEFT_H = "%d:%02d h left", LCT_LEFT_M = "%d min left",
    LCT_ADD = "Add to trade", LCT_ADD_ALL = "Add all", LCT_IN_TRADE = "In trade",
    LCT_ADD_TIP = "Puts the item from your bags into the trade window.",
    LCT_NOT_IN_BAGS = "Not in your bags", LCT_NOT_IN_BAGS_TIP = "No tradeable copy of this item was found in your bags.",
    LCT_N_ITEMS = "%d items", LCT_AUTO_ON = "Added by itself",
    LCT_NO_TRADE = "no trade window open", LCT_FULL = "the trade window is full", LCT_COMBAT = "not in combat",
    LCT_CURSOR = "the cursor holds something", LCT_MOVED = "the item moved in your bags – try again",
    LCT_LOCKED = "the item is locked", LCT_NO_API = "the game does not offer this here", LCT_FAILED = "the trade slot did not take it",
    LCT_ADDED = "Loot council: %d item(s) put into the trade for %s.",
    LCT_STOPPED = "Loot council: %s was not put into the trade (%s).",
    LCT_DONE = "Loot council: %d item(s) traded to %s – ticked off.",
    LCT_SECTION = "Trade hand-over",
    LCT_HINT = "When you open a trade with a player who won items from you, a small list shows next to the trade window.",
    LCT_AUTO_OPT = "Put won items into the trade by themselves",
    LCT_AUTO_OPT_TIP = "When the trade opens, the items the player won from you go into the trade (up to six, never in combat). You still accept the trade yourself.",
    LCT_POPUP_OPT = "List next to the trade window",
    LCT_POPUP_OPT_TIP = "Shows the player's won items with their trade time and an \"Add to trade\" button each.",
    LCT_TEST_BUTTON = "Try the hand-over list",
    LCT_TEST_STARTED = "Hand-over list with sample awards for 2 minutes – \"Add to trade\" only says which bag slot it would take.",
    LCT_TEST_ADD = "would put %s into the trade (bag %d, slot %d)",

    -- answer popup and council window
    LCP_FROM = "from %s", LCP_KICKER = "Your answers",
    LCP_STAT_TIME = "Time", LCP_STAT_ITEMS = "Items", LCP_STAT_ANSWERED = "Answered",
    LCP_ANSWERED = "%d/%d answered",
    LCP_PASS_ALL = "Pass all", LCP_PASS_ALL_TIP = "Pass on every item you have not answered yet.",
    LCP_ANSWER_TIP = "Click to answer – you can change it until the item is given out.",
    LCP_NOTHING_EQUIPPED = "Nothing equipped",
    LCP_ROLL_TIP = "Rolls 1-100 in chat; the roll goes to the council with your answer.",
    LCP_ROLLED = "Roll %d", LCP_ROLLED_TIP = "Your roll – it went to the council with your answer.",
    -- settings tab: your own options below the shared guild setup
    LC_PERSONAL_SECTION = "Only for you: popup & adding items",
    -- text looks ("⋮": outline, colour)
    LCX_POPUP_ITEM = "Popup: item name size", LCX_POPUP_TIME = "Popup: time left size",
    LCX_LIST_NAME = "List: item name size", LCX_LIST_STATUS = "List: state line size",
    -- master loot picker (replaces the game's "Assign Loot")
    LCA_TITLE = "Give to",
    LCA_HINT = "Click a name to give the item.",
    LCA_CONFIRM_HINT = "Click a name, then click it again to give.",
    LCA_WINNER_HINT = "Ticked: won it in the loot council.",
    LCA_CONFIRM = "Give to %s? Click the name again.",
    LCA_NOBODY = "Nobody can take this item.",
    LCA_OPTION = "Own loot master list",
    LCA_OPTION_TIP = "A click on loot as master looter opens the addon's list instead of the game's \"Assign Loot\": full names in class colours, the council winner on top, good items need a second click.",
    LCA_TEST_BUTTON = "Try the loot master list",
    LCA_TEST_STARTED = "Loot master list with sample raiders – a click only says who would get the item.",
    LCA_TEST_GIVE = "%s would go to %s.",
}
for k, v in pairs(strings) do L[k] = v end
