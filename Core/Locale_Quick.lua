-- Strings (English only): the "Quick actions" settings page and the options per kind of line
local _, ns = ...
local L = ns.L

for k, v in pairs({
    HEAD_QUICK = "One-click lines for \"!lg\" and login greetings: what shows up, how long it stays, how it sounds and where it sits.",
    QK_OFF = "Quick actions are off", QK_OFF_PRINT = "The quick actions bar is off (Settings › Quick actions).",
    QK_PREVIEW_OFF = "The quick actions bar is off – nothing shows on screen.",
    QK_PREVIEW_NONE = "No kind of line is switched on.",
    QK_SUMMARY_KINDS = "%d of %d kinds on", QK_SUMMARY_DOCKED = "shares the notifications' spot",
    QK_SUMMARY_NO_COMBAT = "hidden in combat",
    QK_PLACE_TIP = "Unlock mode: drag the placeholder of the bar (or \"Notifications & quick actions\" when they share the spot).",
    QK_SHOW_SAMPLES_TIP = "Real quick action lines with sample names at the bar's spot – with each kind's time, sound and click. A click only prints the text, nothing is sent.",
    QK_SAMPLES_DONE = "Sample quick action lines on screen – a click only prints the text, nothing is sent.",
    QK_CLEAR = "Clear the bar", QK_CLEAR_TIP = "Removes every line that waits in the bar right now.",
    QK_TTL_TIP = "How long a line waits before it goes away. Each kind below can have its own time.",
    QK_COMBAT = "Show in combat",
    QK_COMBAT_TIP = "Off: the bar hides while you are in combat. Lines keep counting down and come back after the fight if they have not run out.",
    QK_COMBAT_TEST = "Pretending a fight for 8 seconds – show in combat: %s.",
    -- kinds
    QK_K_GUILD = "Guild questions (players without addon)",
    QK_K_GUILD_NOTE = "Someone without the (current) addon asks \"!lg\" in guild chat: the answer waits here until you click – it is then posted in your name.",
    QK_K_WHISPER = "Whispered questions (players without addon)",
    QK_K_WHISPER_NOTE = "Someone without the (current) addon whispers you \"!lg\": the answer waits here, a click whispers it back.",
    QK_K_ANSWER = "Answers to post",
    QK_K_ANSWER_NOTE = "\"X asked for [Item] – click to post\": an answer sent between addon users. A click posts it in guild chat for players without the addon; it goes away as soon as someone posts it.",
    QK_K_PICKS = "Suggestions (your own \"!lg\")",
    QK_K_PICKS_NOTE = "You write \"!lg agility\" in guild chat: the matching recipes show as links. Click the one you mean to post its answer; the other suggestions go away.",
    QK_ASK_ONLY = "Only with \"Answers for players without addon: Ask first\" (General) – with Send the addon answers these itself.",
    QK_KIND_TTL = "This kind stays", QK_TTL_DEFAULT = "Like all lines (%d s)",
    QK_KIND_TTL_TIP = "Own time for this kind of line. \"Like all lines\" uses the time under General (suggestions at least 30 s).",
    QK_SOUND_TIP = "Plays when a line of this kind arrives (once for lines that arrive together). Volume: Notifications › General.",
    QK_CLICK = "Sending", QK_CLICK_send = "One click", QK_CLICK_confirm = "Confirm first",
    QK_CLICK_TIP = "One click: a click sends the line right away. Confirm first: the first click marks the line (\"Click again to send\"), the second one sends it.",
    QK_CLICK_AGAIN = "Click again to send", QK_CLICK_TWICE = "Click twice: send · Right-click: dismiss",
    QK_PICKS_MAX = "Suggestions at most",
    QK_PICKS_MAX_TIP = "How many matching recipes show for your own question. More matches: the last line says \"+n more – be more exact\". They show even above \"Lines at most\".",
    QK_SHOW_KIND = "Show on screen", QK_SHOW_KIND_TIP = "A sample line of this kind at the bar's spot (with its time, sound and click). Nothing is sent.",
    -- look
    QK_SIZE = "Line height", QK_SIZE_normal = "Normal", QK_SIZE_compact = "Compact",
    QK_SIZE_TIP = "Normal: the link on top, who asked below. Compact: one slim line, who asked follows the link.",
    QK_MAX_TIP = "How many lines show at once; the rest wait (\"+n more\").",
    QK_NOTIFY_OPTIONS = "Notification settings",
    -- moved from Professions › Settings
    QK_MOVED_NOTE = "The quick actions bar (\"!lg\" answers to click) has its own settings page now: Settings › Quick actions.",
    QK_OPEN_PAGE = "Quick actions settings",
    -- tests
    QK_TAB_LINES = "Lines", QK_TAB_LOOK = "Spot & look", QK_TAB_TEST = "Test",
    QK_TEST_NOTE = "Nothing is sent: a click on a test line only prints its text.",
    QK_TEST_QUICK = "Test lines", QK_TEST_LAYOUT = "Layout test", QK_TEST_KINDS = "Print the kinds", QK_TEST_COMBAT = "Pretend a fight",
    QK_REPORT_HEAD = "Quick actions: on %s, answers for players without addon: %s, lines stay %d s, line height %s, in combat %s, shares the notifications' spot %s.",
    QK_REPORT_KIND = "  %s – on %s, stays %d s, sound %s, %s",
    -- look: "⋮" of the line texts and own colours
    QK_TEXT_TITLE = "Title line", QK_TEXT_SUB = "Second line",
    QK_ACCENT_COLOR = "Accent colour", QK_ACCENT_COLOR_TIP = "Edge, time line and glyphs of the lines. The dot resets it to the theme's accent.",
    QK_BG_COLOR = "Background", QK_BG_COLOR_TIP = "Background of the lines. The dot resets it to the theme's background.",
}) do L[k] = v end
