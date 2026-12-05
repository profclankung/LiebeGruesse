-- Strings (English only): Quality of life › Reactive – Overpower, Revenge,
-- Riposte, Execute … as a nameplate icon, a proc texture and a screen icon
local _, ns = ...
local L = ns.L

local strings = {
    QOL_TAB_RX = "Reactive",
    RX_SECTION = "Reactive abilities",
    RX_HINT = "Overpower, Riposte, Revenge … the moment you can use them. Click a spell: on / off · right-click: what it shows · drag: order.",
    RX_NOTE = "Overpower goes on the nameplate of the mob that dodged – it only works on that one. Execute and Hammer of Wrath: the game hides the target's health, so it draws the icon itself below 20 %.",
    RX_SOUND = "Sound", RX_SOUND_TIP = "Plays when an ability becomes usable. Each spell can have its own (right-click it).",
    RX_EMPTY = "None yet – drop a spell from your spellbook here, or add one below.",
    RX_ADD = "Add a spell", RX_ADD_PH = "Name, id or shift-click", RX_ADD_BTN = "Add",
    RX_ADD_TIP = "Shift-click a spell into the field, or type its name or id. Or drop it from your spellbook on the list. It shows while the game calls it usable.",
    RX_ADD_UNKNOWN = "Spell not found – try its id or shift-click it.", RX_ADD_EXISTS = "Already in the list.",
    RX_RESTORE = "Suggestions", RX_RESTORE_TIP = "Puts the suggestions for your class back that you removed.",
    RX_RESTORE_NONE = "All suggestions are in the list.",
    RX_WHEN = "Shows: %s", RX_SUB_USABLE = "while the game calls it usable", RX_SUB_DODGER = "after a dodge – on the mob that dodged",
    RX_SUB_REVENGE = "after your block, dodge or parry", RX_SUB_BELOW20 = "target below 20 %",
    RX_W_PLATE = "Plate", RX_W_TEX = "Texture", RX_W_SCREEN = "Screen", RX_W_NONE = "nothing",

    -- the menu of a spell
    RX_SHOW = "Show", RX_MORE = "More",
    RX_OVERLAY_TEX = "Texture", RX_OVERLAY_POS = "Position", RX_COLOR = "Colour", RX_SIZE = "Size",
    RX_POS_LEFT = "Left", RX_POS_RIGHT = "Right", RX_POS_SIDES = "Left and right", RX_POS_TOP = "Top", RX_POS_BOTTOM = "Bottom",
    RX_DUR = "Countdown", RX_DUR_NONE = "None",
    RX_TEXT = "Text above the icon", RX_TEXT_PH = "e.g. \"OP!\"",
    RX_SAME = "Same as all", RX_GLOW = "Glow", RX_GLOW_COLOR = "Glow colour",
    RX_STANCE_BATTLE = "In Battle Stance", RX_STANCE_DEFENSIVE = "In Defensive Stance", RX_STANCE_BERSERKER = "In Berserker Stance",
    RX_REMOVE = "Remove",

    -- the sections
    RX_SECTION_PLATE = "Nameplate icon",
    RX_PLATE_HINT = "On the mob: Overpower on the one that dodged, the others on your target.",
    RX_POSITION = "Position",
    RX_FALLBACK = "No nameplate: show on the screen",
    RX_FALLBACK_TIP = "When the mob has no nameplate right now (off screen, nameplates hidden), its icon shows on the screen instead.",
    RX_SECTION_OVERLAY = "Proc texture",
    RX_OVERLAY_HINT = "The big glowing graphic beside your character, like the game's spell alerts. Which one per spell: right-click it. \"Move elements\" moves its middle.",
    RX_OVERLAY_DIST = "Distance from the middle", RX_OVERLAY_ALPHA = "Opacity", RX_OVERLAY_PULSE = "Pulse",
    RX_OVERLAY_PULSE_TIP = "The texture slowly brightens and fades while it shows.",
    RX_SECTION_SCREEN = "Screen icon",
    RX_SCREEN_HINT = "A fixed spot on your screen – for spells with \"Screen icon\" on (right-click them; off at the start).",
    RX_GROW = "More icons go",
    RX_SECTION_ICONS = "All icons",
    RX_COUNTDOWN = "Countdown", RX_COUNTDOWN_TIP = "Seconds left of the opening on the icon (Overpower 5 s, Victory Rush 20 s …).",
    RX_NAMES = "Spell name under the icon",
    RX_GLOW_TIP = "The glow of all icons; a spell can have its own (right-click it). None = off.",

    -- preview, movers, glows
    RX_PREVIEW_TIP = "Shows every spell on your target's nameplate and its proc texture for 20 s – target a mob first.",
    RX_PREVIEW_TARGET = "Reactive preview: target a mob – the icons show on its nameplate.",
    RX_PREVIEW_MOB = "Kobold Miner",
    RX_PREVIEW_COPIED = "Looks like your target's nameplate", RX_PREVIEW_NO_TARGET = "Target a mob to copy its nameplate",
    RX_MOVER_ICONS = "Reactive: screen icons", RX_MOVER_OVERLAY = "Reactive: proc textures",
    RX_GLOW_SITE = "Reactive abilities", RX_GLOW_OWN = "Spells with their own glow",

    RX_N_OVERPOWER = "Overpower", RX_N_REVENGE = "Revenge", RX_N_VICTORYRUSH = "Victory Rush", RX_N_EXECUTE = "Execute",
    RX_N_RIPOSTE = "Riposte", RX_N_COUNTERATTACK = "Counterattack", RX_N_MONGOOSE = "Mongoose Bite", RX_N_HAMMEROFWRATH = "Hammer of Wrath",
}
for k, v in pairs(strings) do L[k] = v end
