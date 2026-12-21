-- Strings (English only): login greetings in the quick actions bar and their list (Settings › Quick actions)
local _, ns = ...
local L = ns.L

for k, v in pairs({
    -- the kind of line
    QK_K_GREET = "Login greetings",
    QK_K_GREET_NOTE = "A character on the list comes online: 5 seconds later a line waits here – a click writes the greeting in guild chat. Once a day per greeting (a greeting you type yourself counts too); the greeted player gets no line.",
    QB_GREET = "Show login greetings",
    QB_GREET_TIP = "Off: no greeting lines in the bar (the list below stays).",
    -- the line
    GREET_LINE = "%s is online", GREET_LINE_SUB = "Click: “%s”",
    GREET_LINE_TIP = "Login greeting for %s – a click writes it in guild chat.",
    GREET_COMBAT = "Login greeting: not from combat – click the line again after the fight.",
    -- the list
    GREET_NAMES = "Characters", GREET_TEXT = "Message",
    GREET_NAMES_PH = "Characters, comma-separated", GREET_TEXT_PH = "Message for guild chat",
    GREET_NAMES_TIP = "Who is greeted: character names, separated by commas (e.g. \"Salty Brown, Salty Yellow\"). Enter or clicking elsewhere saves.",
    GREET_TEXT_TIP = "What your click writes in guild chat – at most 200 characters, no \"|\". Enter or clicking elsewhere saves.",
    GREET_PICK = "Pick from the guild",
    GREET_PICK_TIP = "Adds a guild member to this greeting's characters.",
    GREET_PICK_PH = "Search the guild roster", GREET_PICK_HINT = "Enter: add · Esc: close",
    GREET_PICK_NONE = "No guild member found",
    GREET_DELETE = "Delete greeting", GREET_DELETE_TIP = "Removes this greeting from the list (\"Reset to defaults\" brings the defaults back).",
    GREET_EMPTY = "No greetings – \"Add greeting\" starts one.",
    GREET_ADD = "Add greeting", GREET_ADD_TIP = "A new, empty line: enter the characters and the message.",
    GREET_RESET = "Reset to defaults",
    GREET_RESET_TIP = "Replaces the list with the defaults: Salty Brown / Salty Yellow → “glaun hs”, Mar Cha → “marcha hs”, Rogslay Rog → “ich liebe die oma”, Liebe Grüße → “LG”.",
    GREET_MODULE_OFF = "The module \"Login greeting\" is off (Modules) – no greeting lines show.",
    GREET_TEST_OFF = "switched off",
}) do L[k] = v end
