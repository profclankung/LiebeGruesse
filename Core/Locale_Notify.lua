-- Strings of the notifications, the shared "Notifications & quick actions"
-- anchor and their previews (English only, like Core/Locale.lua)
local _, ns = ...
local L = ns.L

local strings = {
    -- "⋮" of the toast texts (Look & layout)
    NTF_TEXT_TITLE = "Title line", NTF_TEXT_MAIN = "Main text",
    -- types
    NTF_K_ACH = "Achievements", NTF_K_RUNS = "Speedrun records", NTF_K_OTHER = "Other addon messages",
    NTF_K_LEAVE = "Left the guild", NTF_K_LC = "Loot council",
    NTF_LEVEL_UP = "Level up", NTF_ARTISAN = "Artisan",
    NTF_BTN_GZ = "GZ", NTF_BTN_WELCOME = "Welcome",
    NTF_ANNOUNCE_CHAT = "Announcement from %s: %s",
    NTF_OFF = "off", NTF_NO_TOAST = "chat only", NTF_DEFAULT = "Default",

    -- general
    NTF_SOUNDS = "Notification sounds", NTF_SOUNDS_TIP = "Master switch for the sounds of all notifications. Each type picks its own sound below.",
    NTF_PAUSE = "Pause on hover", NTF_PAUSE_TIP = "While the mouse is on a notification it stays and its timer bar stops.",
    NTF_GROUP = "Group similar notifications", NTF_GROUP_TIP = "Three level-ups in a row: one notification that counts up (×3) instead of three. Everything is still in the history.",
    NTF_FX = "Celebration effects", NTF_FX_TIP = "Highlight notifications of milestones (max level, Artisan, guild firsts, records) get a slow light burst and a short confetti shower. Only while they are on screen.",
    NTF_COMBAT = "During combat", NTF_COMBAT_HOLD = "Hold until after", NTF_COMBAT_SHOW = "Show anyway",
    NTF_COMBAT_TIP = "Hold: notifications wait and come two seconds after the fight (up to five).",
    NTF_INSTANCE = "In dungeons & raids", NTF_INSTANCE_SHOW = "All", NTF_INSTANCE_IMPORTANT = "Highlights only", NTF_INSTANCE_HIDE = "None",
    NTF_INSTANCE_TIP = "Inside an instance only the highlight notifications (or none) pop up. Chat lines and the history still get everything.",

    -- layout
    NTF_LAYOUT = "Layout", NTF_LOOK_LAYOUT = "Look & behaviour", NTF_MAX = "Notifications at once", NTF_MAX_TIP = "More wait in line and follow when one goes.",
    NTF_GROW = "New ones go", NTF_GROW_DOWN = "Down", NTF_GROW_UP = "Up",
    NTF_GROW_TIP = "Down: the stack starts at the top of the anchor. Up: at its bottom (good above the chat window).",
    NTF_SPACING = "Spacing", NTF_WIDTH = "Width",

    -- shared anchor
    NTF_STACK = "Notifications & quick actions", NTF_STACK_MOVER = "Notifications & quick actions",
    NTF_STACK_NOTE = "Notifications and the quick actions lines can share one spot: one placeholder in unlock mode moves both. They keep their own look.",
    NTF_DOCK = "Quick actions share the notifications' spot", NTF_DOCK_TIP = "On: one anchor for both stacks. Off: the quick actions bar has its own placeholder in unlock mode.",
    NTF_ORDER = "Quick actions", NTF_ORDER_ABOVE = "Above the notifications", NTF_ORDER_BELOW = "Below the notifications",
    NTF_ORDER_TIP = "Where the quick actions lines sit on screen, next to the notifications.",
    NTF_STACK_GAP = "Gap between both", NTF_PLACE = "Place it", NTF_PLACE_TIP = "Unlock mode: drag the placeholder \"Notifications & quick actions\".",
    NTF_QB_OPTIONS = "Quick actions settings", NTF_QB_DOCK_NOTE = "These lines share the notifications' spot – direction \"Automatic\" follows the notifications.",
    NTF_STACK_REPORT = "Shared spot: %s · quick actions %s · gap %d px · notifications grow %s · max %d · width %d px · spacing %d px · scale %d%% · quick actions width %d px",

    -- per type
    NTF_KINDS = "Per notification type", NTF_KINDS_NOTE = "Pick a type – everything below and the preview at the top belong to it.",
    NTF_KIND = "Notification type",
    NTF_K_ON = "On", NTF_K_ON_TIP = "Off: no notification, no chat line, nothing in the history.",
    NTF_K_TOAST = "Pop-up", NTF_K_TOAST_TIP = "Off: only the chat line (when on) and the history.",
    NTF_K_CHAT = "Chat line", NTF_K_CHAT_TIP = "A line in your own chat window (nobody else sees it).",
    NTF_K_GZ = "Click congratulates", NTF_K_GZ_TIP = "A click on the notification posts your congratulation or welcome (texts under \"Messages\") – it shows \"Sent!\" and closes.",
    NTF_SENT = "Sent!",
    NTF_ROUND_ICONS = "Round icons", NTF_ROUND_ICONS_TIP = "Portraits on the card and highlight looks in a round ring instead of a square (the compact line stays square).",
    NTF_K_SOUND = "Sound", NTF_K_SOUND_TIP = "Plays when you pick it. Volume and the master switch are under General.",
    NTF_SOUND_default = "As the feature sets it", NTF_SOUND_milestone = "Fanfare", NTF_SOUND_epic = "Chime", NTF_SOUND_ping = "Ping", NTF_SOUND_none = "No sound",
    NTF_K_DURATION = "Stays for", NTF_K_DURATION_TIP = "Default: 7 s, highlights 11 s (announcements 20 s).",
    NTF_K_STYLE = "Look", NTF_K_STYLE_TIP = "Compact: one slim line. Card: with details. Highlight: big, tinted, effects for milestones. Automatic: highlight for milestones, otherwise the usual look.",
    NTF_STYLE_auto = "Automatic", NTF_STYLE_compact = "Compact", NTF_STYLE_card = "Card", NTF_STYLE_highlight = "Highlight",
    NTF_K_COLOR = "Highlight colour", NTF_K_COLOR_TIP = "Edge, tint, kicker and effects of the highlight look.",
    NTF_COLOR_accent = "Theme accent", NTF_COLOR_orange = "Orange", NTF_COLOR_gold = "Gold", NTF_COLOR_epic = "Epic purple",
    NTF_COLOR_green = "Green", NTF_COLOR_blue = "Blue", NTF_COLOR_red = "Red",
    NTF_LEVEL_STEP = "Level steps", NTF_EVERY_10 = "Every 10", NTF_EVERY_20 = "Every 20",
    NTF_LEVEL_STEP_TIP = "Every 20: level 20, 40 and 60 only.",
    NTF_RAID_ONLY = "Only raid bosses",
    NTF_ACH_SOUND_NOTE = "Achievements play their own sound when it is on under Achievements – leave this on \"As the feature sets it\".",
    NTF_SHOW_ONE = "Show it on screen", NTF_SHOW_ONE_TIP = "A sample of this type at the real spot (test, nothing is sent).",
    NTF_RESET_KIND = "Reset this type", NTF_CHAT_ALL_ON = "All chat lines on", NTF_CHAT_ALL_OFF = "All chat lines off",
    NTF_GLANCE_TIP = "Settings of the type under \"Per notification type\".",

    -- chat lines
    NTF_CHAT = "Chat lines", NTF_CHAT_FMT = "Format", NTF_CHAT_FMT_tag = "Addon name", NTF_CHAT_FMT_kicker = "Type", NTF_CHAT_FMT_icon = "Icon + type",
    NTF_CHAT_FMT_TIP = "How the chat lines of notifications start.", NTF_CHAT_EXAMPLE = "Example",
    NTF_CHAT_PREVIEW = "Chat lines", NTF_CHAT_NONE = "No type writes a chat line.",

    -- preview
    NTF_TAB_TOASTS = "Notifications", NTF_TAB_MESSAGES = "Messages", NTF_TAB_HISTORY = "History", NTF_TAB_MORE = "Bugs & ideas",
    NTF_PREVIEW = "Live preview", NTF_PREVIEW_SUB = "Editing: %s", NTF_PREVIEW_TOGGLE = "Show or hide the preview",
    NTF_PREVIEW_OFF = "Notifications are switched off.",
    NTF_SHOW_SAMPLES = "Show samples on screen", NTF_SHOW_SAMPLES_TIP = "Real notifications with sample names at their real spot (and a quick actions line when they share it). Nothing is sent.",
    NTF_REPLAY = "Replay", NTF_REPLAY_TIP = "Plays the effects of the preview again.",
    NTF_TEST_GROUP = "Group similar",

    -- samples (made-up names only)
    NTF_SAMPLE_ZONE = "Winterspring", NTF_SAMPLE_PROF = "Tailoring", NTF_SAMPLE_BOSS = "Baron Rivendare",
    NTF_SAMPLE_INSTANCE = "Stratholme", NTF_SAMPLE_ACH = "Speed Demon  Silver", NTF_SAMPLE_ACH_DESC = "Finish a speedrun in record time",
    NTF_SAMPLE_AWARD = "Jumper", NTF_SAMPLE_OTHER = "Everything else the addon tells you",
    NTF_SAMPLE_CLICKED = "Sample – nothing is sent.", NTF_SAMPLE_GUILDCHAT = "anyone up for Strat?",

    -- setup assistant
    NTF_SETUP_LOOKS = "Milestones stand out",
}
for k, v in pairs(strings) do L[k] = v end
