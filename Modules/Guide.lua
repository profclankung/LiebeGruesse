-- Guide: an overlay window (like the setup assistant) that shows what the
-- addon does with your own data – an overview of live cards, then one chapter
-- per module: how it works, your data, "Show me" (the real page, marked) and a
-- test to try it alone. Opened from the window footer and /lg guide.
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names

local Guide = {}
ns.Guide = Guide
local state = { key = "start", query = "" }

local SECTIONS = {
    { key = "start", title = "GUIDE_SEC_START" }, { key = "guild", title = "SECTION_GUILD" },
    { key = "raid", title = "SECTION_RAID" }, { key = "forever", title = "SECTION_FOREVER" },
    { key = "me", title = "SECTION_ME" }, { key = "every", title = "GUIDE_SEC_EVERY" },
}

-- where-rows: icon per kind
local WHERE_ICON = { page = "book-open", hud = "move", chat = "message-circle", tip = "message-circle", window = "book-open",
    link = "link", toast = "megaphone", users = "users", timer = "timer", crown = "crown" }

-- the content (English like the rest of the addon). page = window page key,
-- module = settings.modules key (switchable), test = /lg test command
Guide.LIST = {
    { key = "start", section = "start", icon = "compass", name = "Start here", map = "dalaran",
      who = { "Everyone" }, test = "test list",
      sum = "What the addon does, how it talks to other members and how to find your way around.",
      steps = {
          { "Log in", "Your addon reads your own character – gear, talents, professions, attunements – and shares it with guild members who use the addon." },
          { "Open /lg", "Pages are grouped in the sidebar. Search above the pages finds any page, setting, command, member or recipe." },
          { "Hover, then click", "Almost everything explains itself on mouseover. A left click does the action right where you are." },
          { "Try it alone", "Every feature has a test – Settings › Test suite (/lg tests) runs them and switches running ones off. Test data is never sent or saved. /lg setup shows what is still open." },
      },
      where = { { "window", "Window", "/lg or the minimap button" }, { "link", "Search", "Sidebar: everything · page header: only this page" },
          { "hud", "HUD", "Move elements (top bar) – arrow keys move pixel by pixel · or hold Alt and drag any element" },
          { "page", "Modules", "Settings › Modules – switch off what you do not need" } },
      tips = { "Modules are on by default; switching one off only affects you.", "A module's own settings are in its page, tab “Settings” (gear on the Modules page).", "Data of other members is as fresh as their last login with the addon.",
          "Lua error? Copy it completely and send it to the guild lead." },
      shared = "Only data about your own character. Everything from others is checked (sender, time, content) before it is stored.",
      cmds = { "/lg", "/lg find [text]", "/lg setup", "/lg modules", "/lg tests", "/lg test list" } },

    { key = "roster", section = "guild", icon = "users", name = "Roster & Armory", page = "roster",
      who = { "Everyone" }, test = "test compare",
      sum = "Every member with spec, item level, enchants and professions. Click a name to open their Armory.",
      steps = {
          { "Profiles sync", "Each addon user shares their profile on login and whenever something changes." },
          { "Browse the roster", "Sort by any column. Switch between your guild and the partner guild at the top." },
          { "Open the Armory", "Gear around the model, stats, talents with a mini tree on hover, professions, badges and twinks." },
          { "Compare", "Two characters side by side, slot by slot. “Only differences” hides the rest." },
      },
      where = { { "page", "Page", "Guild › Roster" }, { "tip", "Tooltip", "Player tooltips show iLvl, enchants, professions" },
          { "link", "Armory", "‹ › steps through the roster list" } },
      tips = { "The three dots under DATA show whether gear, talents and professions are known.",
          "The real 3D model only works while the member is in sight (group, target, mouseover) – otherwise race, gender and gear.",
          "Missing enchants are marked in red.", "Your own characters are tinted blue; “Filter” narrows by class, rank, profession or your characters." },
      shared = "Your profile (gear, talents, stats, professions, attunements) – to guild members with the addon, only when it changed.",
      cmds = { "/lg roster", "/lg test compare", "/lg test model" } },

    { key = "feed", section = "guild", icon = "newspaper", name = "Guild Feed", page = "feed", module = "feed",
      who = { "Everyone" }, test = "test feed",
      sum = "A live log of what the guild achieves – epic loot, boss kills, level-ups and firsts – with toasts.",
      steps = {
          { "Something happens", "Your addon notices your own loot, kills and level-ups." },
          { "It is shared", "The entry reaches every addon user in the guild. Missed entries are synced at login." },
          { "A toast pops up", "With zone, boss, fight time and the guild members involved. Hover pauses it." },
          { "Look back", "The Guild Feed page lists everything – the buttons above the list show one kind (loot, bosses, levels …); hover an entry for all details." },
      },
      where = { { "page", "Page", "Guild › Guild Feed" }, { "toast", "Toasts", "Top of the screen – movable" },
          { "link", "Sidebar", "Chip “new” when you were away" } },
      tips = { "Boss toasts only for raids – dungeons can be switched on under Notifications.",
          "Officers can delete wrong entries: click an entry › Delete entry.", "Hovering a toast pauses the timer exactly where it was." },
      shared = "Only your own events. Entries of others are checked before they are stored.",
      cmds = { "/lg feed", "/lg test feed", "/lg test toast" } },

    { key = "community", section = "guild", icon = "crown", name = "Community", page = "community", module = "community",
      who = { "Everyone" }, test = "test boards",
      sum = "Pin board, leaderboards and quote of the week – the fun side of the guild, with the raid night on its own boards.",
      steps = {
          { "Post & like", "Write on the pin board, like the posts of others." },
          { "Raid night", "Boards that count only inside a real raid instance with a guild raid (no ten-player dungeons like Upper Blackrock Spire): deaths, jumps, raid chat, /roll, ready checks …" },
          { "Around Azeroth", "Everyday counters – deaths in the open world, taxi rides, repair bills, mails … each addon counts only its own player." },
          { "Tonight's awards", "After a raid night the winners show up as a toast and on the page – one click posts them to the guild." },
      },
      where = { { "page", "Page", "Guild › Community" }, { "crown", "Card", "Tonight's awards above the boards" },
          { "toast", "Toasts", "Quote of the week, tonight's awards" } },
      tips = { "Quote of the week = most liked post from Monday to Sunday.", "The “?” on each board explains exactly what is counted.",
          "No combat log on Forever – deaths are read from the group (feigning hunters and ghosts don't count).",
          "The badges are on the Achievements page now (Guild overview)." },
      shared = "Your own counters (one entry per day), your posts and likes; one addon per raid shares the raid night counters.",
      cmds = { "/lg community", "/lg awards", "/lg test boards", "/lg test awards", "/lg test raidnight" } },

    { key = "coguild", section = "guild", icon = "link", name = "Partner guild", page = "coguild",
      who = { "Everyone", "Officers: key" }, test = "test partner",
      sum = "See who in the partner guild is online and which twinks belong to whom.",
      steps = {
          { "A secret key", "The guild master creates a key; officers hand it out automatically." },
          { "Hidden channel", "With the key your addon joins a hidden channel – no chat, only presence." },
          { "Who is online", "The “Partner” chip in the sidebar and the page show who is online." },
          { "Twinks", "Members with characters in both guilds are linked in the Armory." },
      },
      where = { { "page", "Page", "Guild › Partner guild" }, { "link", "Sidebar", "Chip “Partner”" }, { "users", "Roster", "Switch own / partner guild" } },
      tips = { "The partner guild pastes the key once (lock button next to “Sync with addon users”).", "/who only runs when you click.",
          "A new key from the guild master replaces the old one everywhere." },
      shared = "Your online presence in the hidden channel. Nothing else.",
      cmds = { "/lg partner", "/lg bund", "/lg test partner" } },

    { key = "versions", section = "guild", icon = "badge-check", name = "Versions", page = "versions",
      who = { "Everyone" }, test = "test update",
      sum = "Who runs which version of the addon – and a small notice when yours is outdated.",
      steps = {
          { "Versions travel along", "Every addon sends its version with the profile and answers version checks." },
          { "Newer one confirmed", "It counts once an officer or at least two members run it." },
          { "Notice once per login", "A toast and a chat line – then only the chip next to your version and “UPDATE” at Versions." },
          { "Update", "Once: install it from the CurseForge page (/lg download copies the link). Afterwards the CurseForge app updates it – restart the game. What's new shows once afterwards." },
      },
      where = { { "page", "Page", "Guild › Versions" }, { "link", "Sidebar", "Chip next to your version number" },
          { "toast", "Toast", "Once per login when outdated" } },
      tips = { "One row per player: alts are grouped under their main – hover the name to see each character's version.",
          "“Don't remind me” mutes the login notice for that version – the chip stays.", "Outdated versions can miss data from newer ones.",
          "Officers: “Notify outdated” reminds every online member with an older version (cooldown; each player at most once a day), the bell in a row reminds one player.",
          "Switch the notice off under Notifications." },
      shared = "Your version number – with your profile and on request. Officers: the reminder.",
      cmds = { "/lg version", "/lg ver", "/lg download", "/lg nudge", "/lg changelog", "/lg test update", "/lg test nudge" } },

    { key = "admin", section = "guild", icon = "shield", name = "Guild admin", page = "admin",
      who = { "Guild master", "Officers", "Loot council" }, test = "test admin",
      sum = "Guild-wide settings in one place: officer ranks, the loot council setup, the craft prefix – and who may do what.",
      steps = {
          { "Officer ranks", "The guild master switches on which ranks count as officers in the addon." },
          { "Loot council", "Officers and the council change the setup in Loot Council › Settings – it goes to the whole guild by itself." },
          { "Craft prefix", "Officers pick the prefix for craft questions (default “!lg”) – the same for everyone." },
          { "Everyone follows", "Members take it over right away; who was offline gets it at the next login. For everyone else it is read-only." },
      },
      where = { { "page", "Page", "Guild › Guild admin – guild master, officers and loot council only" },
          { "page", "Page", "Loot Council › Settings – shared setup on top" }, { "page", "Page", "Professions › Settings – craft prefix" } },
      tips = { "Read-only settings show a lock – hover them to see who may change them.",
          "The overview at the bottom shows what the guild master, officers and the council may do; your columns are tinted.",
          "Members on older versions keep answering “!lg” until they update." },
      shared = "Officer ranks, craft prefix and the loot council setup – each with who changed it and when.",
      cmds = { "/lg admin", "/lg test admin" } },

    { key = "blessings", section = "raid", icon = "sparkles", name = "Blessings", page = "blessings", module = "blessings",
      who = { "Paladins", "Raid lead" }, test = "test bless",
      sum = "Plan paladin blessings per class, see missing buffs live and cast with one click.",
      steps = {
          { "Plan", "Grid of paladins × classes. “Smart assign” fills everything from what each player plays (talents, group role, class); the mouse wheel changes a blessing." },
          { "Single", "Players who want something else than their class get a single blessing: a feral druid Might among restoration druids. Set by hand on bar, quick window or page – smart assign keeps it." },
          { "Sync", "Assignments sync with other addon users and with PallyPower guests – both ways, as leader also for them." },
          { "Cast", "The bar: a button per class (green / yellow / red), hover pops out its players; “Cast next” = next missing blessing. Quick assign window: /lg assign." },
      },
      where = { { "page", "Page", "Raid tools › Blessings" }, { "hud", "HUD", "Blessing bar (lock button to move it)" },
          { "chat", "Chat", "Announce or whisper the assignments" } },
      tips = { "On first start your own blessings are filled in for you.", "Works solo too – all classes are shown for planning.", "In combat the bar layout freezes so a click always matches its text.",
          "In combat the game hides buffs: counts show the last known state (~), the strip under each row stays live.",
          "Right-click in combat steps through the class and skips dead players.",
          "Mouse wheel on bar or grid cycles the blessing.", "Bar and sync options: tab “Settings” on the Blessings page." },
      shared = "Your assignments – in the raid, PallyPower-compatible.",
      cmds = { "/lg bless", "/lg test bless", "/lg test bless off", "/lg test blesslive", "/lg test blessspec", "/lg test blessspells", "/lg assign", "/lg test blesswindow", "/lg test blesspick", "/lg test blessjoin" } },

    { key = "council", section = "raid", icon = "gem", name = "Loot Council", page = "council", module = "council",
      who = { "Raiders", "Loot master", "Council" }, test = "lc test",
      sum = "Fair loot: raiders answer in a popup, the council votes, the loot master hands out – everything is logged.",
      steps = {
          { "Queue items", "Alt-click items in your bags or drag them into the queue. /lg lc add all takes every tradeable item." },
          { "Start a session", "The loot master starts it; every raider with the addon gets the popup." },
          { "Answer & vote", "Raiders choose their reason; the council sees answers, equipped gear and votes." },
          { "Award", "The item is awarded and written to the history – exportable for the loot page." },
      },
      where = { { "page", "Page", "Raid tools › Loot Council – everyone; members see the history and the council setup read-only" }, { "hud", "HUD", "Loot master bar – only for the actual loot master" },
          { "chat", "Chat", "Raiders without addon: whisper “!lc 1 bis” to the loot master" } },
      tips = { "Normal loot rolls are never touched.", "The trade timer display shows how long items can still be traded.",
          "History: pick one raid evening (or one session) above the list; officers delete entries for the whole guild with a click on an entry.",
          "/lg lc test runs a full session with sample items – nothing is handed out." },
      shared = "Session, answers and votes – in the raid. History to the guild (checked on arrival).",
      cmds = { "/lg lc", "/lg lc add all", "/lg lc start", "/lg lc history", "/lg lc export [rclc|gargul|nota|csv]", "/lg lc test", "/lg test lchistory" } },

    { key = "attune", section = "raid", icon = "shield", name = "Attunements", page = "attune",
      who = { "Everyone", "Raid lead" }, test = "test attune",
      sum = "Who is attuned for Molten Core, Onyxia, Blackwing Lair and Naxxramas, how far everyone got in the quest chain – and who carries which dungeon keys.",
      steps = {
          { "Read automatically", "From your quest log, level, reputation and bags, including the bank." },
          { "Shared with your profile", "No extra step – it travels with the roster data." },
          { "Pick a raid", "On the left: who is attuned, who is how far and what their next step is. Overview shows everything as a table." },
      },
      where = { { "page", "Page", "Raid tools › Attunements" }, { "users", "Armory", "Attunements card" } },
      tips = { "Open your bank once so keys stored there count.", "Members without the addon show no attunements – unless they use another attunement addon you have too." },
      shared = "Your attunements and keys, as part of your profile.",
      cmds = { "/lg attune", "/lg test attune" } },

    { key = "cooldowns", section = "raid", icon = "timer", name = "Cooldowns", page = "cooldowns", module = "cooldowns",
      who = { "Everyone", "Raid lead" }, test = "test cd",
      sum = "Cooldown bars for your group – raid cooldowns, interrupts or displays you build yourself.",
      steps = {
          { "Create a display", "Bars or icons, your choice of style." },
          { "Pick spells", "Drag & drop between the columns. Conditions decide when it shows (solo, party, raid)." },
          { "Place it", "Move elements, then nudge it with the arrow keys." },
          { "Ask for the real time", "Click a running cooldown – the player's addon answers with the exact time left." },
      },
      where = { { "page", "Page", "Raid tools › Cooldowns" }, { "hud", "HUD", "Your cooldown displays" },
          { "users", "Party frames", "Icons at the party frames – 5-player groups only" } },
      tips = { "“Raid cooldowns” and “Interrupts” are off by default – switch them on under Cooldowns › Displays.",
          "Your addon always sends your own cooldowns to the group, even with the module off – so others can track you.",
          "/lg cd preview shows every display with sample data." },
      shared = "Your own cooldowns when you use them, and which ones you know – to your group.",
      cmds = { "/lg cd", "/lg cd preview", "/lg test cd" } },

    { key = "raidnight", section = "raid", icon = "crown", name = "Mispulls & ready checks", page = "community", module = "community",
      who = { "Raiders" }, test = "test mispull",
      sum = "The fun side of a raid night: report mispulls, flasks and food at ready checks.",
      steps = {
          { "Mispull", "Report a mispull on the Community page – it counts on the board." },
          { "Ready check", "Your addon quietly reads flasks, elixirs and food of the group (outside combat)." },
          { "Boards", "Mispulls, pepega deaths and flask kings show up on the Community boards." },
      },
      where = { { "page", "Page", "Guild › Community" },
          { "crown", "Boards", "Mispulls, Flask kings" } },
      tips = { "Nothing is posted in chat – it all stays in the addon." },
      shared = "Your mispull reports and the ready check result – to the guild.",
      cmds = { "/lg community", "/lg test mispull", "/lg test consum", "/lg test raidnight" } },

    { key = "qol", section = "raid", icon = "zap", name = "Quality of life", page = "qol",
      who = { "Everyone" }, test = "test qol",
      sum = "Small helpers: a warning when a tanking paladin has no Righteous Fury, the debuffs on your target, a lava jump bar, time to kill for your target (with alerts and phase timers) and auto need for chosen items.",
      steps = {
          { "Righteous Fury", "Shows \"Name: no Righteous Fury!\" when a tanking paladin of your group has none." },
          { "Debuffs", "One icon per kind of debuff on a hostile target – grey while it is missing. Add any debuff by spell ID or name." },
          { "Lava", "A lava hit starts a bar – jump when it reaches the green mark." },
          { "Auto need", "Items on your list are rolled Need right away, without the bind question." },
      },
      where = { { "page", "Page", "Raid tools › Quality of life" }, { "hud", "On screen", "Each element can be moved and scaled with Move elements" } },
      tips = { "\"Preview\" on the page shows an element with sample content for 20 seconds." },
      shared = "Nothing – it all stays on your computer.",
      cmds = { "/lg test qol" } },

    { key = "runs", section = "raid", icon = "flag", name = "Speedruns", page = "runs", module = "runs",
      who = { "Everyone" }, test = "test runtimer",
      sum = "Dungeon (and raid) runs from the first pull to the end boss – splits, deaths, guild records and boss pulls & wipes.",
      steps = {
          { "Enter a dungeon", "The run starts with the first fight (or when you enter, setting) and ends with the end boss." },
          { "Watch the splits", "The timer shows every boss against your best or the guild record – green ahead, red behind." },
          { "Records", "A new guild record is checked (end boss, time, group) and shared – everyone sees the leaderboard." },
          { "Share", "Every record: post it in guild or party chat, or copy it for Discord." },
      },
      where = { { "page", "Page", "Raid tools › Speedruns" }, { "hud", "HUD", "Run timer – movable, with lock" },
          { "toast", "Toast", "New personal best / guild record" } },
      tips = { "Deaths can add a penalty to the time (Settings, e.g. +5 s each) – the same for every record you see.",
          "Wings (Scarlet Monastery, Dire Maul, Maraudon, Stratholme, Blackrock Spire) count on their own.",
          "Boss stats: pulls, wipes, kill rate, fastest kill and first-try kills per boss.",
          "No combat log on Forever: DPS/HPS stay empty unless the client offers its own damage meter." },
      shared = "Guild records and personal bests that make the top 10 – to the guild.",
      cmds = { "/lg runs", "/lg test runtimer", "/lg test runs", "/lg test runs ids", "/lg test runshare" } },

    { key = "trade", section = "raid", icon = "timer", name = "Trade timers", page = "council",
      who = { "Loot master" }, test = "test trade",
      sum = "Items in your bags that can still be traded, with the time left as a draining bar.",
      steps = {
          { "Loot drops", "Group loot you can still trade shows up in the small list." },
          { "Watch the time", "The bar runs down; 10 minutes before the end you get a warning." },
          { "Act on it", "Click queues the item for the loot council, Shift-click links it, right-click for more." },
      },
      where = { { "hud", "HUD", "Trade timer list – docked to the loot master bar, movable" },
          { "page", "Settings", "Raid tools › Loot Council › Setup" } },
      tips = { "By default only shown while you are the master looter.", "/lg test trade raw prints the tooltip lines of your bags." },
      shared = "Nothing – it only reads your own bags.",
      cmds = { "/lg test trade", "/lg test trade raw", "/lg lc config" } },

    { key = "professions", section = "forever", icon = "hammer", name = "Professions", page = "professions", module = "professions",
      who = { "Everyone" }, test = "test profsync",
      sum = "Who in the guild can craft what, what the materials cost and what you can make yourself.",
      steps = {
          { "Open each profession once", "The sync window guides you – keep the profession window open until it says “synced”." },
          { "Guild crafting", "Search a recipe: crafters, materials and prices. Hover a crafter for details." },
          { "Ask in chat", "“!lg <item>” in guild chat – exactly one addon answers who can craft it. Every answer ends with the material cost; “!lg price <item>” lists the materials too." },
          { "Buy the materials", "Each click on a recipe's cart adds its materials for one craft to your shopping list – Auctionator gets it right away, TradeSkillMaster as a search (cart button at the top)." },
      },
      where = { { "page", "Page", "Professions & world › Professions" }, { "chat", "Chat", "!lg <item or link> – guild chat or whisper" },
          { "shopping-cart", "Shopping list", "Professions › Shopping list – or the cart button at the top" },
          { "zap", "HUD", "Quick actions bar: \"X asked for [Item] – click to post\" (Move elements)" } },
      tips = { "!lg answers only from English clients – that keeps the answer short and single.",
          "Asked by an addon user? The answer shows in the chat window of every addon user (not in guild chat) – “[Post]” behind it or /lg post puts it into guild chat.",
          "Quick actions bar: the same answer as a line – one click posts it. Players without the addon: with \"Ask first\" their answer waits there for a click (the game limits automatic lines).",
          "Shopping list: click the cart twice = materials for two crafts; right-click removes one. Nothing you own is subtracted.",
          "New recipes are synced the next time you open the profession.", "Poisons do not count as a profession." },
      shared = "Your recipes and skill levels.",
      cmds = { "/lg professions", "/lg craft <item>", "/lg shop", "/lg price <item>", "!lg <item>", "!lg price <item>", "/lg post", "/lg test quick", "/lg test shopping", "/lg test price <item>", "/lg test profsync" } },

    { key = "stats", section = "me", icon = "badge-check", name = "Statistics", page = "stats", module = "stats",
      who = { "Everyone" }, test = "test stats",
      sum = "Your life in numbers – combat, dungeons & raids, wealth, professions – and the sheets of others.",
      steps = {
          { "Read after login", "Your statistics are read automatically (not in combat or instances) and shared with the guild." },
          { "Open the window", "/lg life shows your sheet, grouped by topic." },
          { "Compare", "Target someone or open the Guild tab – “Compare with me” puts both side by side." },
      },
      where = { { "page", "Page", "Personal › Statistics" }, { "window", "Window", "Life statistics – also beside Inspect" } },
      tips = { "“Refresh” reads your numbers right now.", "Addon records lists the guild's best values." },
      shared = "Your statistics sheet – to guild members with the addon.",
      cmds = { "/lg life", "/lg life target", "/lg test stats" } },

    { key = "achievements", section = "me", icon = "trophy", name = "Achievements", page = "achievements", module = "achievements",
      who = { "Everyone" }, test = "test badge",
      sum = "Dungeon, open world and raid achievements in eight tiers from bronze to challenger – with progress, counters and unlock dates.",
      steps = {
          { "Play", "Speedruns, first-try kills, quests, zones, rares, raid nights … everything counts by itself." },
          { "See your progress", "Each card shows the counter, a bar to the next tier and when you unlocked it." },
          { "New tier", "A toast (with sound, if you like) – and the badge in your Armory." },
          { "Guild overview", "Members ranked by tier points (click one to see the badges) – or every achievement with its best holders." },
      },
      where = { { "page", "Page", "Personal › Achievements" }, { "users", "Armory", "Badges card" }, { "toast", "Toast", "New achievement tier" } },
      tips = { "“Fun” achievements (raid night, everyday life) can be hidden in Settings.",
          "This character or the whole account: switch above the cards.",
          "Tiers: bronze, silver, gold, platinum, emerald, diamond, master, challenger – challenger takes a long time.",
          "Raid achievements count only in real raid instances." },
      shared = "Your own achievement tiers with your profile (can be switched off).",
      cmds = { "/lg achievements", "/lg test badge" } },

    { key = "bugs", section = "every", icon = "bug", name = "Bug reports", page = "notifications", module = "bugs",
      who = { "Everyone", "Officers: inbox" }, test = "test bug",
      sum = "When the addon hits an error, one click reports it to the guild master and officers.",
      steps = {
          { "An error happens", "Only errors of this addon count. The same error is counted, not reported again and again." },
          { "Report it", "A small button appears (never in combat). Add what you were doing, then send." },
          { "No officer online", "The report waits and goes out by itself when one logs in." },
          { "Officers", "Guild admin › Bug reports: grouped reports, status new / seen / solved, stack to copy." },
      },
      where = { { "bug", "HUD", "“Report bug” button – movable" }, { "page", "Settings", "Settings › Notifications › Bug reports" },
          { "shield", "Inbox", "Guild › Guild admin › Bug reports (officers)" } },
      tips = { "“Copy” opens a box with the text selected – press Ctrl+C.", "Send automatically: Settings › Notifications." },
      shared = "Only when you send: the error, the stack, version, character, zone and group size – to the officers.",
      cmds = { "/lg bug", "/lg bugs", "/lg test bug", "/lg test bugs", "/lg test buginbox" } },

    { key = "features", section = "every", icon = "sparkles", name = "Feature requests", page = "notifications", module = "features",
      who = { "Everyone", "Officers: inbox" }, test = "test idea",
      sum = "Got an idea for the addon? Describe it in a short form – it goes to the guild master and officers.",
      steps = {
          { "Open the form", "“Suggest a feature” in the footer of this window, on Help › Problems? or with /lg idea." },
          { "Describe it", "A short title, new feature or improvement, which page, what it should do – and why it would help you." },
          { "Send", "Officers online get it at once; otherwise it waits and goes out when one logs in. Your draft is kept until you send." },
          { "Officers", "Guild admin › Feature requests: every idea with status new / seen / planned / done / declined, copy as text." },
      },
      where = { { "page", "Footer", "“Suggest a feature” next to Reload UI" }, { "page", "Help", "Help › Problems?" },
          { "shield", "Inbox", "Guild › Guild admin › Feature requests (officers)" } },
      tips = { "The page you have open is picked as the area – change it in the form.",
          "The more concrete, the better: when would you use it, what should happen after a click?" },
      shared = "Only when you send: your text, name, class, level and addon version – to the officers.",
      cmds = { "/lg idea", "/lg ideas", "/lg test idea", "/lg test ideas", "/lg test ideatoast", "/lg test ideainbox" } },

    { key = "notify", section = "every", icon = "megaphone", name = "Notifications", page = "notifications",
      who = { "Everyone", "Officers: announce" }, test = "test announce",
      sum = "Toasts for guild events – and announcements from officers that reach everyone.",
      steps = {
          { "Choose what matters", "Settings › Notifications: which events, sound and volume." },
          { "Toasts appear", "Hover pauses them, a click opens the details." },
          { "Announcements", "Officers write one message in Guild admin › Announcement – everyone gets a big toast for 20 s plus a chat line." },
          { "Place them", "Move elements › drag the toast anchor where you like." },
      },
      where = { { "page", "Page", "Settings › Notifications" }, { "toast", "HUD", "Toasts – movable" },
          { "chat", "Chat", "Announcements also as a chat line" } },
      tips = { "Sounds start at 5 % volume.", "/lg announce without text opens the composer.",
          "Missed something? The bell (movable) opens the history of every notification – unread ones are marked.",
          "Congratulations you saw while online but did not answer can be sent once from the history.",
          "The texts of congratulations, award announcements and blessing whispers are editable with placeholders like {player}." },
      shared = "Announcements: only from officers, only in the guild.",
      cmds = { "/lg notify", "/lg log", "/lg announce <text>", "/lg test announce", "/lg test messages", "/lg test notifylog" } },

    { key = "tooltips", section = "every", icon = "message-circle", name = "Tooltips", page = "tooltips",
      who = { "Everyone" }, test = "test tooltip",
      sum = "Guild info right in the player tooltip: item level, enchants, professions.",
      steps = {
          { "Hover a member", "The tooltip gets extra lines from the roster data." },
          { "Pick the lines", "Settings › Tooltips, with a live preview." },
          { "Keep it clean", "“Only with Shift” shows the lines only while Shift is held." },
      },
      where = { { "page", "Page", "Settings › Tooltips" }, { "tip", "Game", "Every player tooltip" } },
      tips = { "Works for partner guild members too." },
      shared = "Nothing extra – it uses the roster data.",
      cmds = { "/lg tooltips", "/lg test tooltip" } },

    { key = "greet", section = "every", icon = "message-circle", name = "Login greeting", page = "quick", module = "greet",
      who = { "Everyone" }, test = "test greet",
      sum = "A listed character logs in (Salty → “glaun hs”, Mar Cha → “marcha hs”, Rogslay Rog → “ich liebe die oma”): a quick action line, your click greets.",
      steps = {
          { "A member logs in", "The addon sees the online message for the members on the list." },
          { "A line waits", "5 seconds later in the quick actions bar: “Salty Brown is online – click: “glaun hs””." },
          { "You click", "The greeting goes to guild chat – once a day per greeting, never from combat." },
          { "Fastest greeter", "Counts on its own leaderboard in Community." },
      },
      where = { { "hud", "Quick actions", "The line to click" }, { "page", "Settings", "Quick actions › Login greetings (list)" },
          { "crown", "Community", "Board “Fastest greeter”" } },
      tips = { "Nobody greets themselves.", "A greeting you type yourself counts too.", "Add, change or delete greetings in Settings › Quick actions." },
      shared = "Nothing – it is a normal chat line.",
      cmds = { "/lg test greet" } },

    { key = "role", section = "every", icon = "shield", name = "Auto role", page = "general",
      who = { "Everyone" }, test = "test role",
      sum = "Sets your group role (tank, healer, damage) from your talents when you join a group or a role check starts.",
      steps = {
          { "Join a group", "The addon picks the role of the talent tree with the most points." },
          { "Role check", "It answers the role poll for you and closes the popup." },
          { "Your choice", "Settings › General: automatic, a fixed role or off." },
      },
      where = { { "page", "Settings", "Settings › General › Group role" }, { "chat", "Chat", "One line when the role is set" } },
      tips = { "Battlegrounds and arenas are skipped – roles do not count there.", "Changed the role yourself? Auto role pauses (one line in chat) – back after a talent swap, login or /reload, or pick it again in Settings." },
      shared = "Nothing – only your own role in the group.",
      cmds = { "/lg config", "/lg test role" } },

    { key = "look", section = "every", icon = "palette", name = "Appearance & layout", page = "appearance",
      who = { "Everyone" }, test = "test move",
      sum = "Theme, accent colour, font weight, window scale and where every element sits on your screen.",
      steps = {
          { "Pick a look", "Appearance (top of the menu): theme, accent, font, header maps." },
          { "Place elements", "Move elements (top bar) – drag, arrow keys for single pixels, right-click for options." },
          { "Take it along", "Export your settings as text and import them on another character." },
      },
      where = { { "page", "Appearance", "Appearance – top of the menu" }, { "hud", "HUD", "Move elements – top bar of the window" },
          { "page", "Export", "Settings › General › Import / export" } },
      tips = { "Window opacity and scale also sit in the top bar.", "New fonts or textures need a full game restart, not only /reload." },
      shared = "Nothing – unless you export your settings yourself.",
      cmds = { "/lg look", "/lg move", "/lg export", "/lg import", "/lg minimap" } },
}
-- every topic shows the icon of its page in the menu
do
    local alias = { notify = "notifications", look = "appearance" }
    for _, e in ipairs(Guide.LIST) do
        e.icon = ns.Theme.PageIcon(alias[e.key] or e.key) or (e.page and ns.Theme.PageIcon(e.page)) or e.icon
    end
end

local byKey = {}
for i, e in ipairs(Guide.LIST) do e.index = i; byKey[e.key] = e end
Guide.byKey = byKey
local function settings() return ns.Database.Settings() end

-- "on" / "off" (switchable module) or "always"
function Guide.State(e)
    if e.key == "start" then return "info" end
    if not e.module then return "always" end
    return ns.Database.ModuleOn(e.module) and "on" or "off"
end

local function slash(rest)
    if SlashCmdList and SlashCmdList.LIEBEGRUESSE then SlashCmdList.LIEBEGRUESSE(rest) end
end

---------------------------------------------------------------------------
-- What has been seen (account wide): a dot per chapter, "5 of 23 discovered"
---------------------------------------------------------------------------
local function seen()
    local s = settings()
    if type(s.guideSeen) ~= "table" then s.guideSeen = {} end
    return s.guideSeen
end
function Guide.SeenCount()
    local n, st = 0, seen()
    for _, e in ipairs(Guide.LIST) do if st[e.key] then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- Live data: every chapter shows what the addon knows right now – your
-- character, your guild. Nothing here is sent; a chapter without data
-- falls back to where you find it.
---------------------------------------------------------------------------
local function count(t) local n = 0; for _ in pairs(type(t) == "table" and t or {}) do n = n + 1 end; return n end
local function guild() return ns.Database.Guild() end
local function me() return ns.Database.Member(Names.Me()) or {} end
local function char() return ns.Database.Char() end
local function num(n)
    n = math.floor(tonumber(n) or 0)
    local s = tostring(n)
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
local function member(key)
    local m = guild().members[key] or {}
    return ns.ColorName(Names.Display(m.name or key), m.c)
end
local function ilvlOf(m)
    local il = tonumber(m.il) or (type(m.insp) == "table" and tonumber(m.insp.il))
    return il
end
local function specOf(m) return m.sp or (type(m.insp) == "table" and m.insp.sp ~= m.c and m.insp.sp) or "" end

local TAG = { loot = "a335ee", lc = "a335ee", boss = "e7b94a", first = "e7b94a", lvl = "1fb68c", prof = "1fb68c", join = "6aa9ff", leave = "8a857e" }
local TAG_TEXT = { loot = "LOOT", lc = "LOOT", boss = "BOSS", first = "FIRST", lvl = "LEVEL", prof = "PROF", join = "JOIN", leave = "LEAVE" }

local LIVE = {}
LIVE.start = function()
    local withAddon = count(guild().members)
    return { big = num(withAddon), unit = "members with the addon", line = "They share profiles, feed and raid data with you." }
end
LIVE.roster = function()
    local list = {}
    for key, m in pairs(guild().members) do
        local il = ilvlOf(m)
        if il then list[#list + 1] = { key = key, m = m, il = il } end
    end
    table.sort(list, function(a, b) return a.il > b.il end)
    local rows, mine = {}, Names.Me()
    local m0 = me()
    if ilvlOf(m0) then rows[1] = { tag = "YOU", hex = "fff468", text = member(mine) .. "  " .. specOf(m0), right = ("iLvl %.1f"):format(ilvlOf(m0)) } end
    for _, r in ipairs(list) do
        if #rows >= 6 then break end
        if r.key ~= mine then rows[#rows + 1] = { tag = "", text = member(r.key) .. "  " .. specOf(r.m), right = ("iLvl %.1f"):format(r.il) } end
    end
    local total = count(ns.Guild and ns.Guild.members)
    return { big = num(count(guild().members)), unit = total > 0 and ("of %d members share their profile"):format(total) or "members share their profile",
        line = "Gear, talents and professions of everyone – yours too.", rows = rows }
end
LIVE.feed = function()
    local f = guild().feed or {}
    local kinds = {}
    for _, e in ipairs(f) do kinds[e.k] = (kinds[e.k] or 0) + 1 end
    local rows = {}
    for i = #f, 1, -1 do
        if #rows >= 7 then break end
        local e = f[i]
        if ns.Feed and ns.Feed.Text then
            local ok, text = pcall(ns.Feed.Text, e)
            local ok2, sub = pcall(ns.Feed.Sub, e)
            rows[#rows + 1] = { tag = TAG_TEXT[e.k] or "", hex = TAG[e.k], text = ok and text or e.k, right = ok2 and sub or "" }
        end
    end
    local last
    for i = #f, 1, -1 do if f[i].k == "loot" then last = f[i]; break end end
    local line = "Loot, boss kills, level-ups and firsts – with a toast."
    if last and ns.Feed then local ok, t = pcall(ns.Feed.Text, last); if ok then line = "Latest: " .. t end end
    return { big = num(kinds.boss or 0), unit = ("boss kills · %d level-ups"):format(kinds.lvl or 0), line = line, rows = rows }
end
LIVE.attune = function()
    local at = ns.Attune and ns.Attune.Parse(me().at) or {}
    local names, n, rows = {}, 0, {}
    for _, e in ipairs(ns.Attune and ns.Attune.LIST or {}) do
        local has = at[e.key]
        if has then n = n + 1; names[#names + 1] = e.short end
        rows[#rows + 1] = { tag = has and "YES" or "–", hex = has and "1fb68c" or "8a857e", text = e.name, right = e.kind == "attune" and "raid" or "key" }
    end
    return { big = tostring(n), unit = "attunements & keys on you", line = #names > 0 and table.concat(names, " · ") or "None yet – the page shows how to get them.", rows = rows }
end
LIVE.professions = function()
    local parts, rows = {}, {}
    for _, p in pairs(me().pr or {}) do
        if type(p) == "table" and p.n then
            parts[#parts + 1] = ("%s %d"):format(p.n, p.s or 0)
            rows[#rows + 1] = { tag = "YOU", hex = "1fb68c", text = p.n, right = ("%d / %d"):format(p.s or 0, p.m or 0) }
        end
    end
    table.sort(parts)
    return { big = num(count(ns.db and ns.db.recipes)), unit = "recipes in the guild book",
        line = #parts > 0 and ("You: " .. table.concat(parts, " · ")) or "Open a profession once to share it.", rows = rows }
end
LIVE.stats = function()
    local st = char().stats or {}
    local gold = math.floor((tonumber(st.goldIn) or 0) / 10000)
    local spent = math.floor((tonumber(st.goldOut) or 0) / 10000)
    local rows = {
        { tag = "", text = "Quests done", right = num(st.quests) },
        { tag = "", text = "Deaths", right = num(st.deaths) },
        { tag = "", text = "Gold earned", right = num(gold) .. " g" },
        { tag = "", text = "Gold spent", right = num(spent) .. " g" },
        { tag = "", text = "Epics looted", right = num(st.epicsLooted) },
    }
    return { big = num(st.quests), unit = ("quests · %s deaths"):format(num(st.deaths)),
        line = ("%s g earned, %s g spent · %s epics looted"):format(num(gold), num(spent), num(st.epicsLooted)), rows = rows }
end
LIVE.achievements = function()
    local a = char().achievements or {}
    local keys = {}
    for k in pairs(a) do keys[#keys + 1] = k end
    table.sort(keys)
    local shown = {}
    for i = 1, math.min(4, #keys) do shown[i] = keys[i]:sub(1, 1):upper() .. keys[i]:sub(2) end
    return { big = tostring(#keys), unit = "started, bronze to challenger", line = #shown > 0 and (table.concat(shown, ", ") .. " …") or "Your first one comes with your first run." }
end
LIVE.council = function()
    local lc = guild().lc
    if type(lc) ~= "table" then return nil end
    local q = tonumber(lc.quality) or 4
    local qName = (q >= 5 and "Legendary") or (q == 4 and "Epic") or (q == 3 and "Rare") or "Uncommon"
    return { big = qName .. "+", unit = ("· %d s to answer"):format(tonumber(lc.timeout) or 0),
        line = lc.by and ("Set up by %s – raiders answer in a popup."):format(member(lc.by)) or "Raiders answer in a popup, the council votes." }
end
LIVE.coguild = function()
    local n = count(guild().coguild)
    if n == 0 then return nil end
    return { big = tostring(n), unit = "characters known", line = "Who is online over there and which twinks belong to whom." }
end
LIVE.community = function()
    local c = guild().community or {}
    return { big = tostring(count(c.posts)), unit = ("posts · %d raid night events"):format(count(c.events)), line = "Pin board, leaderboards and quote of the week." }
end
-- every quality of life helper with its switch (the same as on its page)
local QOL_HELPERS = {
    { "QoLItems", "QOL_TAB_IT", "QOL_SUB_IT" }, { "QoLNeed", "QOL_TAB_NEED", "QOL_SUB_NEED" },
    { "QoLTTK", "QOL_TAB_TTK", "QOL_SUB_TTK" }, { "QoLMana", "QOL_TAB_MANA", "QOL_SUB_MANA" },
    { "QoLDebuffs", "QOL_TAB_DB", "QOL_SUB_DB" }, { "Texts", "QOL_TAB_TX", "QOL_SUB_TX" },
    { "RF", "QOL_TAB_RF", "QOL_SUB_RF" }, { "QoLLava", "QOL_TAB_LAVA", "QOL_SUB_LAVA" },
}
LIVE.qol = function()
    local rows, on, names = {}, 0, {}
    for _, h in ipairs(QOL_HELPERS) do
        local mod = ns[h[1]]
        if mod and mod.Settings then
            local ok, s = pcall(mod.Settings)
            local v = ok and type(s) == "table" and s.enabled
            if v == nil and ok and ns.QoLKit and ns.QoLKit.DefaultOf then v = ns.QoLKit.DefaultOf(s, "enabled") end
            if v then on = on + 1; names[#names + 1] = L[h[2]] end
            rows[#rows + 1] = { tag = v and "ON" or "OFF", hex = v and "1fb68c" or "8a857e", text = L[h[2]], right = L[h[3]] or "" }
        end
    end
    return { big = ("%d/%d"):format(on, #rows), unit = "helpers on",
        line = #names > 0 and table.concat(names, " · ") or "Trinket bar, auto queue, lava jump, time to kill …", rows = rows }
end
LIVE.versions = function()
    local same, all = 0, 0
    for _, m in pairs(guild().members) do
        if m.v then all = all + 1; if m.v == (ns.sharedVersion or ns.version) then same = same + 1 end end
    end
    return { big = ("%d/%d"):format(same, all), unit = "on your version", line = "You run " .. tostring(ns.sharedVersion or ns.version) .. "." }
end

function Guide.Live(e)
    local fn = e and LIVE[e.key]
    if not fn then return nil end
    local ok, r = pcall(fn)
    if ok then return r end
end

---------------------------------------------------------------------------
-- Previews: the addon's own live previews, the same as on the pages – real
-- toasts (sample content), the quick actions lines, the cooldown displays, the
-- blessing bar, the item bar and every quality of life element. Several of
-- them take turns. Chapters without an element of their own count up their
-- numbers. Each preview repaints only while it shows (never the window itself).
---------------------------------------------------------------------------
-- quality of life: the elements of the helpers that are on (all when none is)
local function qolPaints()
    local P = ns.QoLKit and ns.QoLKit.Paints or {}
    local map = { QoLItems = { P.items, false }, QoLTTK = { P.ttk, true }, QoLMana = { P.mana, false }, QoLDebuffs = { P.debuffs, true },
        Texts = { P.texts, false }, RF = { P.rf, false }, QoLLava = { P.lava, true } }
    local on, all = {}, {}
    for _, h in ipairs(QOL_HELPERS) do
        local m = map[h[1]]
        local mod = ns[h[1]]
        if m and m[1] and mod and mod.Settings then
            local item = { title = L[h[2]], paint = m[1], smooth = m[2] }
            all[#all + 1] = item
            local ok, s = pcall(mod.Settings)
            local v = ok and type(s) == "table" and s.enabled
            if v == nil and ok and ns.QoLKit.DefaultOf then v = ns.QoLKit.DefaultOf(s, "enabled") end
            if v then on[#on + 1] = item end
        end
    end
    return #on > 0 and on or all
end

local PREVIEW = {}
local function stack(kinds, o) return function() return { kind = "stack", kinds = kinds, o = o } end end
PREVIEW.feed = stack({ "boss", "loot" }, { max = 2 })
PREVIEW.council = stack({ "lc" })
PREVIEW.achievements = stack({ "ach" })
PREVIEW.runs = stack({ "runs" })
PREVIEW.versions = stack({ "update" })
PREVIEW.notify = stack({ "announce", "lvl" }, { max = 2 })
PREVIEW.start = stack({ "first", "lvl" }, { max = 2 })
PREVIEW.community = stack({ "awards" })
PREVIEW.raidnight = stack({ "awards" })
-- the quick actions lines of your own greetings list (as the bar shows them)
PREVIEW.greet = function()
    local QB, Greet = ns.QuickBar, ns.Greet
    if not (QB and QB.PreviewRows and Greet and Greet.Line) then return nil end
    local lines = {}
    for _, g in ipairs(Greet.List() or {}) do
        if #lines >= 3 then break end
        if g.names and g.names[1] then lines[#lines + 1] = Greet.Line(g, Names.Display(g.names[1]), true) end
    end
    if #lines == 0 then lines[1] = Greet.Line({ id = "x", text = "hi", names = { "Salty Brown" } }, "Salty Brown", true) end
    return { kind = "paint", list = { { title = L.QB_TITLE or "Quick actions", paint = function(stage)
        local rows, w, h = QB.PreviewRows(stage, lines, stage.qbRows)
        stage.qbRows = rows
        return w, h
    end } } }
end
PREVIEW.coguild = stack({ "join" })
PREVIEW.professions = stack({ "prof" })
PREVIEW.cooldowns = function()
    local list = {}
    local Bars = ns.CooldownBars
    for _, key in ipairs({ "raid", "kick", "party" }) do
        local d = Bars and Bars.Display and Bars.Display(key)
        if d then list[#list + 1] = { title = d.name or key, paint = function(stage, now) return Bars.PaintPreview(stage, key, now) end, smooth = true } end
    end
    if ns.CooldownBuffs and ns.CooldownBuffs.PaintPreview then
        list[#list + 1] = { title = L.CD_BUFFS or "Active buffs", paint = ns.CooldownBuffs.PaintPreview, smooth = true }
    end
    return { kind = "paint", list = list }
end
PREVIEW.blessings = function()
    if not (ns.BlessingsBar and ns.BlessingsBar.PaintPreview) then return nil end
    return { kind = "paint", list = { { title = L.PAGE_BLESSINGS or "Blessings", paint = ns.BlessingsBar.PaintPreview } } }
end
PREVIEW.qol = function() return { kind = "paint", list = qolPaints() } end
PREVIEW.roster = function()
    local n, sum, k = 0, 0, 0
    for _, m in pairs(guild().members) do n = n + 1; local il = ilvlOf(m); if il then sum = sum + il; k = k + 1 end end
    return { kind = "count", items = { { n = n, label = "with the addon" }, { n = k > 0 and sum / k or 0, label = "average iLvl", dec = 1 }, { n = ilvlOf(me()) or 0, label = "your iLvl", dec = 1 } } }
end
PREVIEW.stats = function()
    local st = char().stats or {}
    return { kind = "count", items = { { n = tonumber(st.quests) or 0, label = "quests" }, { n = tonumber(st.deaths) or 0, label = "deaths" },
        { n = math.floor((tonumber(st.goldIn) or 0) / 10000), label = "gold earned" } } }
end
PREVIEW.attune = function()
    local at = ns.Attune and ns.Attune.Parse(me().at) or {}
    local a, k = 0, 0
    for _, e in ipairs(ns.Attune and ns.Attune.LIST or {}) do if at[e.key] then if e.kind == "attune" then a = a + 1 else k = k + 1 end end end
    return { kind = "count", items = { { n = a, label = "raids attuned" }, { n = k, label = "keys" } } }
end

function Guide.Preview(e)
    local fn = e and PREVIEW[e.key]
    if not fn then return nil end
    local ok, r = pcall(fn)
    if ok and r and (r.kind ~= "paint" or #r.list > 0) then return r end
end

local STAGE_H = 210
local SWITCH = 4.5   -- seconds per element when several take turns

local function buildStage(parent)
    local st = UI.Panel(parent, "panel", "borderDim")
    st:SetHeight(STAGE_H)
    if st.SetClipsChildren then st:SetClipsChildren(true) end
    st.cap = UI.Text(st, 10, "muted", "LEFT", nil, true)
    st.cap:SetPoint("TOPLEFT", 14, -10)
    st.which = UI.Text(st, 10, "accent", "RIGHT", nil, true)
    st.which:SetPoint("TOPRIGHT", -14, -10)
    st.lives = {}      -- one live preview per element (key: chapter/index)
    st.counts = {}
    for i = 1, 4 do
        local c = CreateFrame("Frame", nil, st)
        c:SetSize(120, 60)
        c.big = UI.Text(c, 30, "text", "LEFT", nil, true)
        c.big:SetPoint("TOPLEFT")
        c.label = UI.Text(c, 11, "textDim", "LEFT")
        c.label:SetPoint("TOPLEFT", c.big, "BOTTOMLEFT", 0, -2)
        st.counts[i] = c
    end

    local function live(key, item)
        local f = st.lives[key]
        if not f then
            f = UI.LivePreview(item.paint, { fixed = true, smooth = item.smooth })
            f:SetParent(st)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", 6, -26)
            f:SetPoint("BOTTOMRIGHT", -6, 6)
            f.line:Hide()
            st.lives[key] = f
        end
        return f
    end

    function st:Show1(i)
        local spec = self.spec
        for _, f in pairs(self.lives) do f:Hide() end
        if not (spec and spec.kind == "paint") then return end
        local n = #spec.list
        self.index = ((i - 1) % n) + 1
        local item = spec.list[self.index]
        local f = live(self.key .. ":" .. self.index, item)
        f:Show()
        f.Paint()
        self.which:SetText(n > 1 and ("%s  ·  %d/%d"):format(ns.Upper(item.title or ""), self.index, n) or ns.Upper(item.title or ""))
    end

    function st:Set(spec, key)
        self.spec, self.key = spec, key or "?"
        self.clock, self.turn, self.fitted = 0, 0, nil
        for _, f in pairs(self.lives) do f:Hide() end
        for _, c in ipairs(self.counts) do c:Hide() end
        if self.stack then self.stack:Hide() end
        self.which:SetText("")
        self.cap:SetText(ns.Upper(L.GUIDE_PREVIEW))
        if not spec then return end
        local w = self:GetWidth() or 400
        if spec.kind == "paint" then
            self:Show1(1)
        elseif spec.kind == "stack" then
            if not self.stack then
                self.stack = UI.StackPreview(self)
            end
            -- a fixed size: one real toast at a time, scaled into it (several kinds take turns)
            self.stack:ClearAllPoints()
            self.stack:SetPoint("TOP", self, "TOP", 0, -26)
            self.stack:SetSize(w - 16, STAGE_H - 32)
            self.stack:Show()
            self:Toast(1, true)
        elseif spec.kind == "count" then
            local n = math.min(4, #spec.items)
            local cw = (w - 28) / n
            for i = 1, n do
                local c = self.counts[i]
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", 14 + (i - 1) * cw, -(STAGE_H / 2 - 30))
                c:SetWidth(cw - 8)
                c.label:SetText(spec.items[i].label)
                c.data = spec.items[i]
                c:Show()
            end
        end
        self:Tick(0)
    end

    -- one toast of the chapter's kinds (i: which, replay: its entrance again)
    function st:Toast(i, replay)
        local spec = self.spec
        local kinds = spec.kinds or {}
        local o = spec.o or {}
        if #kinds == 0 then
            self.stack:Update({}, { max = 0, qbAlways = o.qbAlways, noToasts = true, qb = o.qbAlways and true or false })
            return
        end
        self.tIndex = ((i - 1) % #kinds) + 1
        self.stack:Update({ kinds[self.tIndex] }, { max = 1, qb = false, replay = replay })
    end

    function st:Tick(dt)
        local spec = self.spec
        if not spec then return end
        self.clock = self.clock + dt
        if spec.kind == "paint" and #spec.list > 1 then
            local turn = math.floor(self.clock / SWITCH)
            if turn ~= self.turn then self.turn = turn; self:Show1(self.index + 1) end
        elseif spec.kind == "stack" then
            -- once more a moment later (the toast knows its height only then), then
            -- the next kind with its entrance every few seconds
            if not self.fitted and self.clock > 0.1 then self.fitted = true; self:Toast(self.tIndex or 1, false) end
            local turn = math.floor(self.clock / 6)
            if turn ~= self.turn then
                self.turn = turn
                self:Toast((self.tIndex or 1) + 1, true)
            end
        elseif spec.kind == "count" then
            local k = math.min(1, self.clock / 1.2)
            k = 1 - (1 - k) * (1 - k)
            for _, c in ipairs(self.counts) do
                local d = c.data
                if c:IsShown() and d then
                    local v = (tonumber(d.n) or 0) * k
                    c.big:SetText(d.dec and ("%.1f"):format(v) or num(v))
                end
            end
        end
    end
    st:SetScript("OnUpdate", function(self, el)
        self.acc = (self.acc or 0) + el
        if self.acc < 0.05 then return end
        local dt = self.acc
        self.acc = 0
        self:Tick(dt)
    end)
    return st
end

---------------------------------------------------------------------------
-- The window: a dimmed screen, one centred window (like the setup assistant).
-- It takes the room the screen has (1100 × 680 up to 1480 × 920).
---------------------------------------------------------------------------
local MIN_W, MIN_H, MAX_W, MAX_H = 1000, 640, 1300, 820
local TOP_H, NAV_W, PAD = 52, 220, 24
local frame, coach
local HOME_CARDS = { "roster", "feed", "attune", "professions", "stats", "achievements", "council", "coguild", "qol" }

local function hexText(hex, text) return "|cff" .. hex .. text .. "|r" end

local function button(parent, text, w, primary, onClick)
    local b = UI.Button(parent, text, w, 34, function() ns.Safe(onClick) end)
    if primary then UI.AccentButton(b) end
    return b
end

-- "/lg lc add all" -> runnable without input; "/lg announce <text>" -> chat only
local function runnable(cmd) return cmd:sub(1, 4) == "/lg " and not cmd:find("[<%[]") end
local function toChat(cmd)
    local text = cmd:gsub("%s*[<%[].*$", "")
    if ChatFrame_OpenChat then ChatFrame_OpenChat(text .. ((text ~= cmd) and " " or "")) end
end

-- a command as a chip: click runs it (or puts it into the chat line when it needs input)
local function cmdChip(parent)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetHeight(24)
    UI.Skin(b, "input", "borderDim")
    b.text = UI.Text(b, 11, "accent", "LEFT", nil, true)
    b.text:SetPoint("LEFT", 9, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function b:Set(cmd)
        self.cmd = cmd
        self.text:SetText(cmd)
        self:SetWidth(math.max(40, (self.text:GetStringWidth() or (#cmd * 6)) + 18))
    end
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(Theme.Color("accent"))
        UI.Tooltip(self, self.cmd, { runnable(self.cmd) and L.GUIDE_CHIP_RUN or L.GUIDE_CHIP_CHAT })
    end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, btn)
        if btn == "LeftButton" and runnable(self.cmd) then
            if frame then frame:Hide() end
            slash(self.cmd:sub(5))
            Guide.ShowBack(byKey[frame and frame.key or ""], self.cmd)
        else
            if frame then frame:Hide() end
            toChat(self.cmd)
        end
    end)
    return b
end

-- a card on the overview: caption, a big number, a line
local function homeCard(parent)
    local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Skin(c, "panel", "borderDim")
    c.cap = UI.Text(c, 10, "muted", "LEFT", nil, true)
    c.cap:SetPoint("TOPLEFT", 14, -12)
    c.big = UI.Text(c, 24, "text", "LEFT", nil, true)
    c.big:SetPoint("TOPLEFT", c.cap, "BOTTOMLEFT", 0, -6)
    c.unit = UI.Text(c, 11, "textDim", "LEFT")
    c.unit:SetPoint("BOTTOMLEFT", c.big, "BOTTOMRIGHT", 6, 3)
    c.line = UI.Text(c, 11, "textDim", "LEFT")
    c.line:SetPoint("TOPLEFT", c.big, "BOTTOMLEFT", 0, -6)
    c.line:SetWordWrap(true)
    if c.line.SetMaxLines then c.line:SetMaxLines(3) end
    c:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(Theme.Color("accent")) end)
    c:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
    c:SetScript("OnClick", function(self) if self.key then Guide.Select(self.key) end end)
    return c
end

-- a line of the live list: a coloured tag, the text (wraps), a note on the right
local function liveRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(30)
    r.tag = UI.Text(r, 10, "muted", "LEFT", nil, true)
    r.tag:SetPoint("TOPLEFT", 12, -9)
    r.tag:SetWidth(92)
    r.right = UI.Text(r, 11, "muted", "RIGHT")
    r.right:SetPoint("TOPRIGHT", -12, -9)
    r.text = UI.Text(r, 12, "text", "LEFT")
    r.text:SetPoint("TOPLEFT", 108, -8)
    r.text:SetWordWrap(true)
    if r.text.SetMaxLines then r.text:SetMaxLines(3) end
    r.line = UI.Fill(r, "borderDim", "ARTWORK")
    r.line:SetHeight(1)
    r.line:SetPoint("BOTTOMLEFT", 8, 0)
    r.line:SetPoint("BOTTOMRIGHT", -8, 0)
    return r
end

local SEC = { start = "GUIDE_SEC_START", guild = "SECTION_GUILD", raid = "SECTION_RAID", forever = "SECTION_FOREVER", me = "SECTION_ME", every = "GUIDE_SEC_EVERY" }

local function buildNav(nav)
    local scroll, child = UI.ScrollArea(nav)
    scroll:SetPoint("TOPLEFT", 8, -10)
    scroll:SetPoint("BOTTOMRIGHT", -8, 10)
    frame.navRows = {}
    local y = 0
    local function row(h, key, text)
        local b = CreateFrame("Button", nil, child)
        b:SetHeight(h)
        b:SetPoint("TOPLEFT", 0, -y)
        b:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
        b.bg = UI.Fill(b, "accentDim")
        b.bg:SetAllPoints()
        b.text = UI.Text(b, 12, "text", "LEFT")
        b.text:SetPoint("LEFT", key and 26 or 12, 0)
        b.text:SetPoint("RIGHT", -4, 0)
        b.text:SetText(text)
        b.key = key or false
        b:SetScript("OnClick", function() Guide.Select(key) end)
        b:SetScript("OnEnter", function(self) self.hot = true; Guide.PaintNav() end)
        b:SetScript("OnLeave", function(self) self.hot = nil; Guide.PaintNav() end)
        frame.navRows[#frame.navRows + 1] = b
        y = y + h
        return b
    end
    row(26, nil, L.GUIDE_HOME)
    y = y + 4
    local last
    for _, e in ipairs(Guide.LIST) do
        if e.section ~= last then
            last = e.section
            local h = UI.Text(child, 10, "accent", "LEFT", nil, true)
            h:SetPoint("TOPLEFT", 12, -(y + 8))
            h:SetText(L[SEC[e.section]] or e.section)
            y = y + 26
        end
        local b = row(24, e.key, e.name)
        b.dot = UI.Fill(b, "accent", "ARTWORK")
        b.dot:SetSize(6, 6)
        b.dot:SetPoint("LEFT", 12, 0)
    end
    child:SetHeight(y + 6)
    scroll.UpdateBar()
end

function Guide.PaintNav()
    if not frame then return end
    local st = seen()
    for _, b in ipairs(frame.navRows) do
        local sel = (b.key == false and frame.key == nil) or (b.key and b.key == frame.key)
        b.bg:SetAlpha(sel and 0.55 or (b.hot and 0.25 or 0))
        b.text:SetTextColor(Theme.Color(sel and "text" or "textDim"))
        if b.dot then
            if st[b.key] then b.dot:SetVertexColor(Theme.Color("accent")) else b.dot:SetVertexColor(1, 1, 1, 0.18) end
        end
    end
    local n, total = Guide.SeenCount(), #Guide.LIST
    frame.progress:SetText(L.GUIDE_DISCOVERED:format(n, total))
    frame.barFill:SetWidth(math.max(1, 160 * n / math.max(1, total)))
end

local function buildHome(p)
    p.kicker = UI.Text(p, 11, "accent", "LEFT", nil, true)
    p.kicker:SetPoint("TOPLEFT", 0, 0)
    p.kicker:SetText(ns.Upper(L.GUIDE_WELCOME))
    p.title = UI.Text(p, 28, "text", "LEFT", nil, true)
    p.title:SetPoint("TOPLEFT", p.kicker, "BOTTOMLEFT", 0, -6)
    p.sub = UI.Text(p, 13, "textDim", "LEFT")
    p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -8)
    p.sub:SetWordWrap(true)
    p.sub:SetText(L.GUIDE_HI_SUB)
    -- your character, top right
    local cc = UI.Panel(p, "panel", "borderDim")
    cc:SetSize(280, 70)
    cc:SetPoint("TOPRIGHT", 0, 0)
    cc.level = UI.Text(cc, 20, "gold", "CENTER", nil, true)
    cc.level:SetPoint("LEFT", 12, 0)
    cc.level:SetWidth(38)
    cc.name = UI.Text(cc, 14, "text", "LEFT", nil, true)
    cc.name:SetPoint("TOPLEFT", 58, -11)
    cc.name:SetPoint("RIGHT", cc, "RIGHT", -10, 0)
    cc.l2 = UI.Text(cc, 11, "textDim", "LEFT")
    cc.l2:SetPoint("TOPLEFT", cc.name, "BOTTOMLEFT", 0, -3)
    cc.l2:SetPoint("RIGHT", cc, "RIGHT", -10, 0)
    cc.l3 = UI.Text(cc, 11, "accent", "LEFT")
    cc.l3:SetPoint("TOPLEFT", cc.l2, "BOTTOMLEFT", 0, -3)
    cc.l3:SetPoint("RIGHT", cc, "RIGHT", -10, 0)
    p.char = cc
    p.cards = {}
    for i = 1, #HOME_CARDS do p.cards[i] = homeCard(p) end
    p.start = button(p, L.GUIDE_START_TOUR, 170, true, function()
        local st = seen()
        for _, e in ipairs(Guide.LIST) do if not st[e.key] then Guide.Select(e.key); return end end
        Guide.Select(Guide.LIST[1].key)
    end)
    p.start:SetPoint("BOTTOMLEFT", 0, 0)
    p.later = button(p, L.GUIDE_LATER, 110, false, function() frame:Hide() end)
    p.later:SetPoint("LEFT", p.start, "RIGHT", 10, 0)
    p.note = UI.Text(p, 11, "muted", "LEFT")
    p.note:SetPoint("LEFT", p.later, "RIGHT", 14, 0)
    p.note:SetText(L.GUIDE_HOME_NOTE)
end

-- the cards fill the room the window has
local function layoutHome(p)
    local aw, ah = frame.areaW, frame.areaH
    p.sub:SetWidth(math.max(300, aw - 280 - 40))
    local top = 128
    local cw = (aw - 24) / 3
    local ch = math.max(104, math.min(170, (ah - top - 60 - 24) / 3))
    for i, c in ipairs(p.cards) do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        c:SetSize(cw, ch)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", p, "TOPLEFT", col * (cw + 12), -(top + row * (ch + 12)))
        c.line:SetWidth(cw - 28)
    end
end

local function fillHome(p)
    local m, key = me(), Names.Me()
    p.title:SetText(L.GUIDE_HI:format(Names.Display(m.name or key or "")))
    local class = m.c or select(2, ns.Call(UnitClass, "player"))
    p.char.name:SetText(ns.ColorName(Names.Display(m.name or key or "?"), class))
    p.char.level:SetText(tostring(m.l or ns.Call(UnitLevel, "player") or ""))
    local l2 = {}
    if m.r then l2[#l2 + 1] = m.r end
    if m.sp then l2[#l2 + 1] = m.sp end
    if m.tp then l2[#l2 + 1] = m.tp end
    p.char.l2:SetText(table.concat(l2, " · "))
    local l3 = {}
    if ilvlOf(m) then l3[#l3 + 1] = ("iLvl %.1f"):format(ilvlOf(m)) end
    if m.m and m.m ~= key then l3[#l3 + 1] = "main: " .. Names.Display(m.m) end
    p.char.l3:SetText(table.concat(l3, " · "))
    layoutHome(p)
    for i, k in ipairs(HOME_CARDS) do
        local c, e = p.cards[i], byKey[k]
        local live = Guide.Live(e) or {}
        c.key = k
        c.cap:SetText(ns.Upper(e and e.name or k))
        c.big:SetText(live.big or "–")
        c.unit:SetText(live.unit or "")
        c.line:SetText(live.line or (e and e.sum) or "")
    end
end

local function buildChapter(p)
    p.kicker = UI.Text(p, 11, "accent", "LEFT", nil, true)
    p.kicker:SetPoint("TOPLEFT", 0, 0)
    p.title = UI.Text(p, 28, "text", "LEFT", nil, true)
    p.title:SetPoint("TOPLEFT", p.kicker, "BOTTOMLEFT", 0, -6)
    p.sum = UI.Text(p, 13, "textDim", "LEFT")
    p.sum:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -8)
    p.sum:SetWordWrap(true)
    p.steps = {}
    local prev = p.sum
    for i = 1, 4 do
        local t = UI.Text(p, 12, "text", "LEFT")
        t:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", i == 1 and 36 or 0, i == 1 and -18 or -12)
        t:SetWordWrap(true)
        t.num = UI.Text(p, 15, "accent", "CENTER", nil, true)
        t.num:SetPoint("TOPRIGHT", t, "TOPLEFT", -12, 2)
        t.num:SetWidth(20)
        t.num:SetText(tostring(i))
        p.steps[i] = t
        prev = t
    end
    -- your data (big number) and one thing good to know
    local stat = UI.Panel(p, "panel", "borderDim")
    stat:SetHeight(74)
    stat.cap = UI.Text(stat, 10, "muted", "LEFT", nil, true)
    stat.cap:SetPoint("TOPLEFT", 14, -10)
    stat.cap:SetText(ns.Upper(L.GUIDE_YOUR_DATA))
    stat.big = UI.Text(stat, 22, "text", "LEFT", nil, true)
    stat.big:SetPoint("TOPLEFT", stat.cap, "BOTTOMLEFT", 0, -4)
    stat.unit = UI.Text(stat, 11, "textDim", "LEFT")
    stat.unit:SetPoint("BOTTOMLEFT", stat.big, "BOTTOMRIGHT", 6, 3)
    stat.line = UI.Text(stat, 11, "textDim", "LEFT")
    stat.line:SetPoint("TOPLEFT", stat.big, "BOTTOMLEFT", 0, -3)
    stat.line:SetWordWrap(true)
    if stat.line.SetMaxLines then stat.line:SetMaxLines(2) end
    p.stat = stat
    p.tip = UI.Text(p, 12, "textDim", "LEFT")
    p.tip:SetWordWrap(true)
    -- buttons
    p.show = button(p, L.GUIDE_SHOW_ME, 110, true, function() if frame.key then Guide.ShowMe(byKey[frame.key]) end end)
    p.show:SetPoint("BOTTOMLEFT", 0, 0)
    p.try = button(p, L.GUIDE_TRY_IT, 110, false, function()
        local e = byKey[frame.key or ""]
        if e and e.test then
            frame:Hide()
            slash(e.test)
            Guide.ShowBack(e, "/lg " .. e.test)
        end
    end)
    p.next = button(p, "", 240, false, function()
        local e = byKey[frame.key or ""]
        local n = e and Guide.LIST[e.index + 1]
        Guide.Select(n and n.key or nil)
    end)
    p.next:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    -- right: the animated preview, the live list, the commands
    local right = CreateFrame("Frame", nil, p)
    right:SetPoint("BOTTOMRIGHT", 0, 50)
    right.stage = buildStage(right)
    right.stage:SetPoint("TOPLEFT", 0, 0)
    right.stage:SetPoint("TOPRIGHT", 0, 0)
    right.cap = UI.Text(right, 10, "muted", "LEFT", nil, true)
    local box = UI.Panel(right, "panel", "borderDim")
    right.box = box
    right.rows = {}
    for i = 1, 13 do right.rows[i] = liveRow(box) end
    right.cmdCap = UI.Text(right, 10, "muted", "LEFT", nil, true)
    right.cmdCap:SetText(ns.Upper(L.GUIDE_CMDS))
    right.chips = {}
    p.right = right
end

local function fillChapter(p, e)
    local aw = frame.areaW
    -- title and summary over the whole width, below them two columns of the same width
    local leftW = math.floor((aw - 32) / 2)
    p.sum:SetWidth(aw)
    p.sum:SetText(e.sum or "")
    local headerH = 11 + 6 + 30 + 8 + math.ceil(p.sum:GetStringHeight() or 16)
    p.tip:SetWidth(leftW)
    p.stat:SetWidth(leftW)
    p.stat.line:SetWidth(leftW - 28)
    for _, t in ipairs(p.steps) do t:SetWidth(leftW - 36) end
    local right = p.right
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", leftW + 32, -(headerH + 18))
    right:SetPoint("BOTTOMRIGHT", 0, 50)
    local rw = aw - leftW - 32
    local rightH = frame.areaH - 50 - headerH - 18

    local live = Guide.Live(e)
    local sec = L[SEC[e.section] or ""] or ""
    p.kicker:SetText(ns.Upper(L.GUIDE_CHAPTER:format(e.index, sec:sub(1, 1) .. sec:sub(2):lower())))
    p.title:SetText(e.name)
    p.sum:SetText(e.sum or "")
    for i, t in ipairs(p.steps) do
        local s = e.steps[i]
        t:SetShown(s ~= nil)
        t.num:SetShown(s ~= nil)
        if s then t:SetText(Theme.HexColor("text", s[1] .. ".") .. " " .. Theme.HexColor("textDim", s[2])) end
    end
    local lastStep = p.steps[math.min(4, math.max(1, #e.steps))]
    p.stat:ClearAllPoints()
    p.stat:SetPoint("TOPLEFT", lastStep, "BOTTOMLEFT", -36, -18)
    p.stat:SetShown(live ~= nil)
    if live then
        p.stat.big:SetText(live.big or "")
        p.stat.unit:SetText(live.unit or "")
        p.stat.line:SetText(live.line or "")
        -- the card grows with its line (two lines at most)
        p.stat:SetHeight(10 + 12 + 4 + 24 + 3 + math.ceil(p.stat.line:GetStringHeight() or 12) + 12)
    end
    p.tip:ClearAllPoints()
    if live then p.tip:SetPoint("TOPLEFT", p.stat, "BOTTOMLEFT", 0, -14) else p.tip:SetPoint("TOPLEFT", lastStep, "BOTTOMLEFT", -36, -18) end
    local tips = {}
    for i = 1, math.min(2, #(e.tips or {})) do tips[#tips + 1] = e.tips[i] end
    p.tip:SetText(#tips > 0 and (Theme.HexColor("gold", L.GUIDE_GOOD) .. " " .. table.concat(tips, "\n\n")) or "")
    -- buttons: Show me (a page to show), Try it (a test), Next
    p.show:SetShown(e.page ~= nil)
    p.try:ClearAllPoints()
    if e.page then p.try:SetPoint("LEFT", p.show, "RIGHT", 8, 0) else p.try:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0) end
    p.try:SetShown(e.test ~= nil)
    if e.test then p.try.tip = { "/lg " .. e.test, L.GUIDE_TRY_TIP:format("/lg " .. e.test) } end
    local n = Guide.LIST[e.index + 1]
    p.next:SetText(n and L.GUIDE_NEXT:format(n.name) or (L.GUIDE_HOME .. " ›"))

    -- right: the preview (when the chapter has one)
    local spec = Guide.Preview(e)
    right.stage:SetWidth(rw)
    right.stage:SetShown(spec ~= nil)
    right.stage:Set(spec, e.key)
    local y = spec and STAGE_H + 18 or 0
    -- the live rows, else where you find it
    local rows = live and live.rows
    if rows and #rows > 0 then
        right.cap:SetText(ns.Upper(L.GUIDE_LIVE))
    else
        right.cap:SetText(ns.Upper(L.GUIDE_WHERE))
        rows = {}
        for _, w in ipairs(e.where or {}) do rows[#rows + 1] = { tag = ns.Upper(w[2]), hex = "1fb68c", text = w[3], right = "" } end
    end
    right.cap:ClearAllPoints()
    right.cap:SetPoint("TOPLEFT", 0, -y)
    y = y + 18
    -- the room below: rows until it is used up (the commands need ~60)
    local room = rightH - y - 70
    local box = right.box
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 0, -y)
    box:SetWidth(rw)
    local by, shown = 4, 0
    for i, row in ipairs(right.rows) do
        local d = rows[i]
        row:Hide()
        if d then
            row.tag:SetText(d.hex and hexText(d.hex, d.tag or "") or (d.tag or ""))
            row.right:SetText(d.right or "")
            local rws = math.min(rw * 0.38, (row.right:GetStringWidth() or 0) + 4)
            row.right:SetWidth(rws)
            row.text:SetWidth(rw - 108 - rws - 24)
            row.text:SetText(d.text or "")
            local h = math.max(30, (row.text:GetStringHeight() or 14) + 16)
            if by + h > room and shown > 0 then break end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -by)
            row:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -by)
            row:SetHeight(h)
            row.line:SetShown(true)
            row:Show()
            by = by + h
            shown = i
        end
    end
    if shown > 0 then right.rows[shown].line:Hide() end
    box:SetHeight(by + 4)
    box:SetShown(shown > 0)
    right.cap:SetShown(shown > 0)
    y = y + (shown > 0 and by + 4 + 16 or 0)
    -- commands as chips, flowing over the width
    right.cmdCap:ClearAllPoints()
    right.cmdCap:SetPoint("TOPLEFT", 0, -y)
    right.cmdCap:SetShown(#(e.cmds or {}) > 0)
    y = y + 18
    local x, line = 0, 0
    for i, c in ipairs(right.chips) do c:Hide() end
    for i, cmd in ipairs(e.cmds or {}) do
        local chip = right.chips[i] or cmdChip(right)
        right.chips[i] = chip
        chip:Set(cmd)
        local w = chip:GetWidth()
        if x > 0 and x + w > rw then x = 0; line = line + 1 end
        if y + line * 30 + 24 > rightH then break end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", x, -(y + line * 30))
        chip:Show()
        x = x + w + 8
    end
end

-- size of the window: as much as the screen allows, within limits
local function layout()
    local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    if sw <= 0 or sh <= 0 then sw, sh = MIN_W, MIN_H end
    local w = math.floor(math.max(MIN_W, math.min(MAX_W, sw * 0.78)))
    local h = math.floor(math.max(MIN_H, math.min(MAX_H, sh * 0.8)))
    frame.popup:SetSize(w, h)
    frame.popup:SetScale(math.min(1, sw * 0.96 / w, sh * 0.96 / h))
    frame.areaW = w - NAV_W - 2 * (PAD + 6)
    frame.areaH = h - TOP_H - 2 * PAD
end

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseGuide", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetAllPoints(UIParent)
    frame:EnableMouse(true)
    if frame.EnableMouseWheel then frame:EnableMouseWheel(true) end
    frame:SetScript("OnMouseWheel", function() end)
    local dim = frame:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.55)
    tinsert(UISpecialFrames, "LiebeGruesseGuide")
    frame:Hide()

    local popup = CreateFrame("Frame", nil, frame)
    popup:SetSize(MIN_W, MIN_H)
    popup:SetPoint("CENTER")
    popup:SetFrameLevel(frame:GetFrameLevel() + 10)
    popup:EnableMouse(true)
    UI.Round(popup, 6)
    frame.popup = popup
    local function paint()
        local r, g, b = Theme.Color("bg")
        popup:SetBackdropColor(r, g, b, 1)
        popup:SetBackdropBorderColor(1, 1, 1, 0.15)
    end
    paint()
    Theme.OnApply(paint)
    layout()

    -- top bar: title, progress, close
    local top = CreateFrame("Frame", nil, popup)
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(TOP_H)
    local tbg = UI.Fill(top, "header")
    tbg:SetAllPoints()
    local edge = UI.Fill(top, "accent", "ARTWORK")
    edge:SetHeight(1)
    edge:SetPoint("BOTTOMLEFT")
    edge:SetPoint("BOTTOMRIGHT")
    local title = UI.Text(top, 20, "text", "LEFT", nil, true)
    title:SetPoint("LEFT", 20, 0)
    title:SetText("Liebe " .. Theme.HexColor("accent", "Grüße") .. " · " .. L.GUIDE_TITLE)
    local close = UI.IconButton(top, "x", 28, function() frame:Hide() end, true)
    close:SetPoint("RIGHT", -12, 0)
    local barBg = UI.Fill(top, "borderDim", "ARTWORK")
    barBg:SetSize(160, 5)
    barBg:SetPoint("RIGHT", close, "LEFT", -18, 0)
    frame.barFill = UI.Fill(top, "accent", "OVERLAY")
    frame.barFill:SetHeight(5)
    frame.barFill:SetPoint("LEFT", barBg, "LEFT")
    frame.progress = UI.Text(top, 11, "textDim", "RIGHT")
    frame.progress:SetPoint("RIGHT", barBg, "LEFT", -12, 0)

    -- chapters (left)
    local nav = CreateFrame("Frame", nil, popup)
    nav:SetPoint("TOPLEFT", 1, -(TOP_H + 1))
    nav:SetPoint("BOTTOMLEFT", 1, 1)
    nav:SetWidth(NAV_W)
    local nbg = UI.Fill(nav, "panel")
    nbg:SetAllPoints()
    local nedge = UI.Fill(nav, "borderDim", "ARTWORK")
    nedge:SetWidth(1)
    nedge:SetPoint("TOPRIGHT")
    nedge:SetPoint("BOTTOMRIGHT")
    buildNav(nav)

    -- the pane: overview or one chapter
    local area = CreateFrame("Frame", nil, popup)
    area:SetPoint("TOPLEFT", nav, "TOPRIGHT", PAD + 6, -PAD)
    area:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -PAD - 6, PAD)
    frame.home = CreateFrame("Frame", nil, area)
    frame.home:SetAllPoints()
    buildHome(frame.home)
    frame.chapter = CreateFrame("Frame", nil, area)
    frame.chapter:SetAllPoints()
    buildChapter(frame.chapter)

    frame:SetScript("OnShow", function()
        layout()
        if UI.Motion and UI.Motion.Open then UI.Motion.Open(popup) end
    end)
    frame:HookScript("OnHide", function() GameTooltip:Hide() end)
end

function Guide.Fill()
    if not frame then return end
    local e = frame.key and byKey[frame.key]
    frame.home:SetShown(e == nil)
    frame.chapter:SetShown(e ~= nil)
    if e then
        seen()[e.key] = true
        fillChapter(frame.chapter, e)
    else
        fillHome(frame.home)
    end
    Guide.PaintNav()
end

-- one chapter (nil: the overview)
function Guide.Select(key)
    if not frame then create() end
    frame.key = key and byKey[key] and key or nil
    Guide.Fill()
end

-- /lg guide [module]: the overview, or the chapter of a module / page
function Guide.Open(key)
    if not frame then create() end
    if Guide.HideCoach then Guide.HideCoach() end
    key = key and key:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    local found
    if key ~= "" then
        found = byKey[key]
        if not found then
            for _, e in ipairs(Guide.LIST) do if e.name:lower():find(key, 1, true) or (e.page == key) then found = e; break end end
        end
    end
    frame.key = found and found.key or nil
    frame:Show()
    layout()
    Guide.Fill()
end
function Guide.IsShown() return frame and frame:IsShown() or false end
function Guide.Key() return frame and frame.key end
function Guide.Hide() if frame then frame:Hide() end end

-- fires right before combat lockdown: out of the way in a fight
ns.On("PLAYER_REGEN_DISABLED", function()
    if frame and frame:IsShown() then frame:Hide() end
    if coach and coach:IsShown() and not coach.test then coach:Hide() end
end)
ns.On("LG_MODULES", function() if frame and frame:IsShown() then Guide.Fill() end end)

---------------------------------------------------------------------------
-- "Show me": the real page opens, an accent frame marks it and a bubble
-- says what you see. "Try it": the test runs and the same bubble (without
-- the frame) leads back. "Back to guide" returns to the chapter.
---------------------------------------------------------------------------
local function createCoach()
    coach = CreateFrame("Frame", "LiebeGruesseGuideCoach", UIParent)
    coach:SetFrameStrata("DIALOG")
    coach:SetSize(390, 150)
    coach:Hide()
    local ring = CreateFrame("Frame", nil, coach, "BackdropTemplate")
    ring:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
    coach.ring = ring
    local bubble = CreateFrame("Frame", nil, coach)
    bubble:SetAllPoints()
    bubble:EnableMouse(true)
    UI.Round(bubble, 6)
    coach.bubble = bubble
    local function paint()
        local r, g, b = Theme.Color("accent")
        ring:SetBackdropBorderColor(r, g, b, 0.9)
        local br, bg, bb = Theme.Color("bg")
        bubble:SetBackdropColor(br, bg, bb, 0.97)
        bubble:SetBackdropBorderColor(r, g, b, 1)
    end
    paint()
    Theme.OnApply(paint)
    coach.kicker = UI.Text(bubble, 10, "accent", "LEFT", nil, true)
    coach.kicker:SetPoint("TOPLEFT", 16, -14)
    coach.title = UI.Text(bubble, 17, "text", "LEFT", nil, true)
    coach.title:SetPoint("TOPLEFT", coach.kicker, "BOTTOMLEFT", 0, -4)
    coach.title:SetPoint("RIGHT", bubble, "RIGHT", -16, 0)
    coach.text = UI.Text(bubble, 12, "textDim", "LEFT")
    coach.text:SetPoint("TOPLEFT", coach.title, "BOTTOMLEFT", 0, -6)
    coach.text:SetWidth(358)
    coach.text:SetWordWrap(true)
    if coach.text.SetMaxLines then coach.text:SetMaxLines(3) end
    coach.done = button(bubble, L.GUIDE_DONE, 90, true, function() Guide.HideCoach() end)
    coach.done:SetPoint("BOTTOMRIGHT", -14, 12)
    coach.back = button(bubble, L.GUIDE_BACK, 140, false, function()
        local k = coach.key
        Guide.HideCoach()
        Guide.Open(k)
    end)
    coach.back:SetPoint("RIGHT", coach.done, "LEFT", -8, 0)
end

function Guide.HideCoach()
    if coach then coach:Hide(); coach.key = nil end
end

function Guide.ShowMe(e)
    if not (e and e.page) then return end
    if frame then frame:Hide() end
    -- (pages that ask the server on open – /who – stay quiet: no real click on them)
    Guide.quiet = true
    ns.Safe(ns.Window.Show, e.page)
    Guide.quiet = nil
    local win = ns.Window.Frame and ns.Window.Frame()
    local content = win and win.content
    if not content then return end
    if not coach then createCoach() end
    coach.key = e.key
    coach.ring:ClearAllPoints()
    coach.ring:SetPoint("TOPLEFT", content, "TOPLEFT", -4, 4)
    coach.ring:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 4, -4)
    coach.ring:Show()
    coach:SetParent(UIParent)
    coach:ClearAllPoints()
    coach:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -16, 16)
    coach:SetFrameLevel(win:GetFrameLevel() + 400)
    coach.kicker:SetText(ns.Upper(L.GUIDE_SHOWME_KICK:format(e.name)))
    local w = e.where and e.where[1]
    coach.title:SetText(w and w[3] or e.name)
    coach.text:SetText((e.steps[#e.steps] and e.steps[#e.steps][2]) or e.sum or "")
    coach:Show()
    if not coach.hooked then
        coach.hooked = true
        win:HookScript("OnHide", function() if coach.ring:IsShown() then Guide.HideCoach() end end)
    end
end

-- after "Try it" or a command chip: the bubble at the top of the screen leads back
function Guide.ShowBack(e, cmd)
    if not coach then createCoach() end
    coach.key = e and e.key
    coach.ring:Hide()
    coach:ClearAllPoints()
    coach:SetPoint("TOP", UIParent, "TOP", 0, -120)
    coach:SetFrameLevel(50)
    coach.kicker:SetText(ns.Upper(L.GUIDE_TRYING:format(e and e.name or L.GUIDE_TITLE)))
    coach.title:SetText(cmd or "")
    coach.text:SetText(L.GUIDE_TRYING_TEXT)
    coach:Show()
end

-- /lg test guide: every entry points to an existing page, test and command
function Guide.Test()
    local known = {}
    for _, g in ipairs(ns.Commands or {}) do
        for _, c in ipairs(g.commands) do known[c.cmd] = true end
    end
    local bad = 0
    for _, e in ipairs(Guide.LIST) do
        local problems = {}
        if e.page and not (ns.Window.Page and ns.Window.Page(e.page)) then problems[#problems + 1] = "page " .. e.page end
        if e.test and not known[e.test] then problems[#problems + 1] = "test " .. e.test end
        for _, c in ipairs(e.cmds) do
            if c:sub(1, 3) == "/lg" then
                -- a known command, maybe with arguments ("test bless off")
                local rest, ok = c:sub(5):gsub("%s*[<%[].*$", ""), false
                while true do
                    if known[rest] then ok = true; break end
                    local shorter = rest:match("^(.*)%s+%S+$")
                    if not shorter then break end
                    rest = shorter
                end
                if not ok then problems[#problems + 1] = c end
            end
        end
        if #e.steps < 3 or #e.steps > 4 then problems[#problems + 1] = "steps" end
        if #problems > 0 then
            bad = bad + 1
            ns.Print(L.TEST_TAG .. " " .. e.name .. ": " .. table.concat(problems, ", "))
        end
    end
    ns.Print(L.TEST_TAG .. " " .. L.GUIDE_TEST_RESULT:format(#Guide.LIST, bad))
    Guide.Open()
    return bad
end
