-- Strings (English only): theme presets, motion settings and their live preview
local _, ns = ...
local L = ns.L

for k, v in pairs({
    SET_THEME_EUI_TIP = "Uses the accent colour of your UI addon and follows it when you change it there. It is the default while that addon is installed, until you pick another theme here.",
    SET_MOTION = "Motion",
    SET_TONE = "Surfaces", SET_TONE_WARM = "Warm", SET_TONE_NEUTRAL = "Neutral", SET_TONE_THEME = "Theme",
    SET_TONE_TIP = "Tint of the dark surfaces (backgrounds, panels, rows, borders). Warm: a calm warm tone (default). Neutral: plain grey. Theme: as the theme draws them. Colours you picked by hand stay.",
    SET_MOTION_TIP = "How the interface moves. Relaxed: windows rise softly, pages and tabs fade, menus unroll, bars glide and numbers count – slow in, slow out. Snappy: short and crisp – windows pop open with a small bounce, menus snap down, bars overshoot a touch. Off: everything appears at once.",
    MOTION_OFF = "Off",
    MOTION_RELAXED = "Relaxed",
    MOTION_SNAPPY = "Snappy",
    MOTION_CHOOSE = "Choose your pace",
    MOTION_OFF_SUB = "The game's pace", MOTION_RELAXED_SUB = "Calm motion", MOTION_SNAPPY_SUB = "Quick motion",
    MOTION_OFF_DESC = "Everything appears, changes and closes at once.",
    MOTION_RELAXED_DESC = "Windows rise softly, pages fade, bars glide and numbers count – slow in, slow out. Calm, never in the way.",
    MOTION_SNAPPY_DESC = "Short and crisp: windows pop open with a small bounce, menus snap down, bars overshoot a touch.",
    MOTION_USE = "Use", MOTION_IN_USE = "In use",
    APP_TAB_STYLE = "Style", APP_TAB_WINDOW = "Window", APP_TAB_MOTION = "Motion", APP_TAB_COLORS = "Colors",
    MOTION_PV_MENUS = "Menus",
    MOTION_PV_BAR = "Bars",
    MOTION_PV_NUMBERS = "Numbers",
    MOTION_PV_WINDOWS = "Windows",
    MOTION_PV_QUALITY = "Quality",
    MOTION_PV_ITEM_LEVEL = "Item level",
    MOTION_PV_NAME = "Name",
    MOTION_PV_TYPE = "Type",
    MOTION_PV_DUMMY = "Training dummy",
}) do L[k] = v end
