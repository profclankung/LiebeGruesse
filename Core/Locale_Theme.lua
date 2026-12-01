-- Strings (English only): theme presets, motion settings and their live preview
local _, ns = ...
local L = ns.L

for k, v in pairs({
    SET_THEME_EUI_TIP = "EUI uses the accent colour of your EllesmereUI and follows it when you change it there. It is the default while EllesmereUI is installed, until you pick another theme here.",
    SET_MOTION = "Motion",
    SET_MOTION_TIP = "How the interface moves. Windows always open and close at once. Relaxed: pages and tabs fade, menus unroll, bars glide and numbers count. Snappy: the same, about twice as fast. Off: everything appears at once.",
    MOTION_OFF = "Off",
    MOTION_RELAXED = "Relaxed",
    MOTION_SNAPPY = "Snappy",
    MOTION_PV_MENUS = "Menus",
    MOTION_PV_BAR = "Bars",
    MOTION_PV_NUMBERS = "Numbers",
    MOTION_PV_WINDOWS = "Pages",
    MOTION_PV_QUALITY = "Quality",
    MOTION_PV_ITEM_LEVEL = "Item level",
    MOTION_PV_NAME = "Name",
    MOTION_PV_TYPE = "Type",
    MOTION_PV_DUMMY = "Training dummy",
}) do L[k] = v end
