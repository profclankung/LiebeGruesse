-- Strings of the ready check window (Modules/ReadyCheck.lua); English only
local _, ns = ...
local L = ns.L

local strings = {
    PAGE_READYCHECK = "Ready check",
    MOD_READYCHECK_TEXT = "Ready check window: every group member with ready state, food, flask, weapon oil or sharpening stone, raid buffs, durability and consumables.",
    RK_TITLE = "Ready check", RK_TAB = "Last check",
    RK_READY_N = "%d/%d ready", RK_BY = "started by %s", RK_FINISHED = "Finished", RK_SNAPSHOT = "Current group (no check running)",
    RK_SECONDS = "%ds", RK_AGO = "Last check: %s",
    RK_COL_FOOD = "Food", RK_COL_FLASK = "Flask", RK_COL_WEAPON = "Weapon", RK_COL_BUFFS = "Buffs",
    RK_COL_DUR = "Dur.", RK_COL_NAME = "Name",
    RK_EVERYONE = "Everyone", RK_NOT_INSTALLED = "Not installed", RK_NO_REPLY = "No reply", RK_NO_REPLY_TIP = "has the addon, but it did not answer this check",
    RK_NOT_INSTALLED_TIP = "no Liebe Grüße seen from this player", RK_OFFLINE = "Offline",
    RK_AFK = "AFK",
    RK_ST_READY = "Ready", RK_ST_NOTREADY = "Not ready", RK_ST_WAITING = "Waiting", RK_ST_AFK = "AFK (no answer)",
    RK_ST_OFFLINE = "Offline", RK_ST_NONE = "No ready check",
    RK_SCALE = "Scale", RK_CLOSE = "Close", RK_ANSWER_READY = "Ready", RK_ANSWER_NOT = "Not ready",
    RK_EMPTY = "No ready check yet.", RK_EMPTY_HINT = "The window fills at the next ready check in your group – or try /lg test ready.",
    RK_NOT_SCANNED = "Buffs not read yet (combat, out of range or offline).",
    RK_TIP_FOOD = "Food", RK_TIP_FLASK = "Flask", RK_TIP_WEAPON = "Weapon enchant", 
    RK_TIP_DUR = "Durability", RK_TIP_DUR_LOW = "%d%% (lowest item %d%%)", 
    RK_TIP_NONE = "none", RK_TIP_UNKNOWN = "unknown (only from players with the addon)", 
    RK_TIP_BUFF_NOBODY = "nobody in the group can cast it", RK_TIP_BUFF_NA = "not needed for this class",
    RK_TIP_SUMMARY = "Everyone has it: %s", RK_TIP_SUMMARY_MISS = "Missing: %s",
    RK_TIP_ADDON = "Durability, weapon oil and bag counts only come from players with the addon.",
    RK_BUFF_FORT = "Fortitude", RK_BUFF_MARK = "Mark / Gift of the Wild", RK_BUFF_INT = "Arcane Intellect",
    RK_BUFF_SPIRIT = "Divine Spirit", RK_BUFF_SHADOW = "Shadow Protection", RK_BUFF_KINGS = "Blessing of Kings",
    RK_BUFF_MIGHT = "Blessing of Might", RK_BUFF_WISDOM = "Blessing of Wisdom",
    RK_OPEN = "Open the window", RK_TEST = "Test", RK_RESET_POS = "Reset position",
    RK_SECTION = "When it opens", RK_SEC_LOOK = "Look",
    RK_PREVIEW_COUNT = "3/6 Ready",
    RK_OPT_SHOW = "Open at a ready check", RK_OPT_SHOW_TIP = "Leader/assist: only when you lead the group or have assist (or started the check yourself). Never: only with /lg ready.",
    RK_SHOW_LEAD = "Leader/assist", RK_SHOW_ALWAYS = "Always", RK_SHOW_NEVER = "Never",
    RK_OPT_AUTOCLOSE = "Close after the check", RK_OPT_AUTOCLOSE_TIP = "The window closes by itself some seconds after the ready check ends (not while the mouse is over it).",
    RK_OPT_DELAY = "Close after", NLOG_BADGE_BG = "Badge colour", BUG_BUTTON_EDGE = "Edge and icon colour",
    RK_OPT_SCALE = "Window scale",
    RK_NOTE = "Your client sends your durability, weapon oil and bag counts to the group once per ready check (only group members receive it). Buffs are read only outside of combat.",
    RK_MODULE_OFF = "The ready check window is switched off (Modules).",
    RK_AD_TITLE = "Liebe Grüße in the raid", RK_AD_WAIT = "Addon: waiting for answers …", RK_AD_FINE = "Addon: everyone has the current version",
    RK_AD_NONE = "No addon (%d):", RK_AD_OLD = "Old version (%d):", RK_AD_QUIET = "No reply (%d):",
    RK_AD_NONE_TIP = "No addon seen:", RK_AD_OLD_TIP = "Older than %s:", RK_AD_QUIET_TIP = "Has the addon, but it did not answer this check:",
    RK_AD_REMIND = "Whisper", RK_AD_REMIND_TIP = "Whispers the guild members without the addon or with an old version – each of them once a day.",
    RK_AD_SAY_NONE = "Hi! Please install our guild addon \"Liebe Grüße\" (CurseForge) – without it the raid analysis and the ready check miss your data.",
    RK_AD_SAY_OLD = "Hi! Your Liebe Grüße addon is version %s, the current one is %s – please update it, thanks!",
    RK_AD_SENT = "Ready check: whispered %d players about the addon.",
    RK_TEST_NOTE = "Test ready check with sample players – nothing is sent.",
}
for k, v in pairs(strings) do L[k] = v end

for k, v in pairs({
    RK_LOCK = "Lock in place", RK_UNLOCK = "Unlock (drag to move)",
    RK_MINIMIZE = "Minimise to the header", RK_EXPAND = "Show the whole list",
}) do ns.L[k] = v end

-- text options of the window ("⋮" on the settings page)
for k, v in pairs({
    RK_OPT_NAME_CLASS = "Class-coloured names", RK_OPT_NAME_TEXT = "Names",
    RK_OPT_NAME_CLASS_TIP = "Off: every name in the list uses one colour (\"⋮\").",
    RK_OPT_COUNT = "Header: \"x/y ready\"", RK_OPT_CLOCK = "Header: countdown",
    RK_OPT_CLOCK_TIP = "Colour of the running countdown; \"Finished\" stays muted.",
}) do ns.L[k] = v end
