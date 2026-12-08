-- Attunement and key data: one entry per raid attunement or dungeon key.
-- To add a new one, append an entry; the page, the tooltips, the armory and
-- the shared profile pick it up on their own.
--
--   key     short id, sent with the profile (never rename an existing one)
--   kind    "attune" (raid access, gets its own entry in the list on the page)
--           or "key" (dungeon key / item, shown together under "Keys")
--   short   column title, name / how: shown on the page
--   level   level the chain starts at (only shown)
--   chain   the steps in order; a faction table { Horde = {...}, Alliance = {...} }
--           when the factions differ. A later step counts every earlier one as
--           done, so progress never goes back. Step fields:
--             q = id or { id, ... }   quest turned in (any of them)
--             item = id               item owned (bags, bank, keyring)
--             level = n               character level reached
--             rep = factionID, standing = n   reputation reached (5 friendly … 8 exalted)
--             n = name of the step (shown as "next step")
--   items   owning any of these counts as done, whatever the chain says
--   foreign ids under which the other attunement addon (if installed) keeps
--           its progress in percent; lets members without LiebeGrüße show up
local _, ns = ...
ns.AttuneData = {
    { key = "mc", kind = "attune", short = "MC", name = "Molten Core", level = 55,
      how = "Quest “Attunement to the Core” (Blackrock Depths)",
      chain = { { q = 7848, n = "Attunement to the Core" } },
      foreign = { "20" } },

    { key = "ony", kind = "attune", short = "Ony", name = "Onyxia's Lair", level = 55,
      how = "Drakefire Amulet (quest chain)",
      items = { 16309 },
      chain = {
          Horde = {
              { q = 4903, n = "Warlord's Command" },
              { q = 4941, n = "Eitrigg's Wisdom" },
              { q = 4974, n = "For The Horde!" },
              { q = 6566, n = "What the Wind Carries" },
              { q = 6567, n = "The Champion of the Horde" },
              { q = 6568, n = "The Testament of Rexxar" },
              { q = 6569, n = "Oculus Illusions" },
              { q = 6570, n = "Emberstrife" },
              { q = 6584, n = "The Test of Skulls, Chronalis" },
              { q = 6582, n = "The Test of Skulls, Scryer" },
              { q = 6583, n = "The Test of Skulls, Somnus" },
              { q = 6585, n = "The Test of Skulls, Axtroz" },
              { q = 6601, n = "Ascension" },
              { q = 6602, n = "Blood of the Black Dragon Champion" },
          },
          Alliance = {
              { q = 4182, n = "Dragonkin Menace" },
              { q = 4183, n = "The True Masters" },
              { q = 4184, n = "The True Masters" },
              { q = 4185, n = "The True Masters" },
              { q = 4186, n = "The True Masters" },
              { q = 4223, n = "The True Masters" },
              { q = 4224, n = "The True Masters" },
              { q = 4241, n = "Marshal Windsor" },
              { q = 4242, n = "Abandoned Hope" },
              { q = 4264, n = "A Crumpled Up Note" },
              { q = 4282, n = "A Shred of Hope" },
              { q = 4322, n = "Jail Break!" },
              { q = 6402, n = "Stormwind Rendezvous" },
              { q = 6403, n = "The Great Masquerade" },
              { q = 6501, n = "The Dragon's Eye" },
              { q = 6502, n = "Drakefire Amulet" },
          },
      },
      foreign = { "30", "40" } },

    { key = "bwl", kind = "attune", short = "BWL", name = "Blackwing Lair", level = 55,
      how = "Quest “Blackhand's Command” (UBRS)",
      chain = {
          { item = 18987, n = "Blackhand's Command (drops in Lower Blackrock Spire)" },
          { q = 7761, n = "Blackhand's Command" },
      },
      foreign = { "50" } },

    { key = "naxx", kind = "attune", short = "Naxx", name = "Naxxramas", level = 60,
      how = "Quest “The Dread Citadel – Naxxramas” (Light's Hope)",
      chain = {
          { level = 60, n = "Reach level 60" },
          { rep = 529, standing = 6, n = "Honored with the Argent Dawn" },
          { q = { 9121, 9122, 9123 }, n = "The Dread Citadel – Naxxramas" },
      },
      foreign = { "60" } },

    { key = "ubrs", kind = "key", short = "UBRS", name = "Seal of Ascension", items = { 12344 } },
    { key = "scholo", kind = "key", short = "Scholo", name = "Skeleton Key", items = { 13704 }, foreign = { "140", "150" } },
    { key = "strat", kind = "key", short = "Strat", name = "Key to the City", items = { 12382 } },
    { key = "dm", kind = "key", short = "DM", name = "Crescent Key", items = { 18249 } },
    { key = "brd", kind = "key", short = "BRD", name = "Shadowforge Key", items = { 11000 } },
    { key = "gnomer", kind = "key", short = "Gnome", name = "Workshop Key", items = { 6893 } },
    { key = "sm", kind = "key", short = "SM", name = "Scarlet Key", items = { 7146 }, foreign = { "125" } },
    { key = "zf", kind = "key", short = "ZF", name = "Mallet of Zul'Farrak", items = { 9240 } },
    { key = "quint", kind = "key", short = "Quint", name = "Quintessence (MC runes)", items = { 17333, 22754 } },
}
