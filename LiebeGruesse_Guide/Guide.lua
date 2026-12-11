-- Guide: a page of the window (the last fixed entry at the top of the
-- sidebar) that shows what the addon does with your own data – an overview of
-- chapter cards, then one chapter per module: how it works, your data, "Show
-- me" (the real page, marked) and a test to try it alone. The tour walks once
-- through the window. Opened from the sidebar and /lg guide.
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
          { "page", "Modules", "Settings › Modules – switch on what you use" } },
      tips = { "Everything starts off – the setup (/lg setup) or Settings › Modules switches on what you use; it only affects you.", "A module's own settings are in its page, tab “Settings” (gear on the Modules page).", "Data of other members is as fresh as their last login with the addon.",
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
    if not e.module or ns.Database.ModuleRequired(e.module) then return "always" end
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
-- The page: Guide is the last fixed entry at the top of the sidebar. Tabs by
-- area; the overview (start card with the tour, what you discovered, chapter
-- cards with their switch state and a dot while unread) or one chapter (how
-- it works, where you find it, your data, the live preview with Show me /
-- Try it alone, what is shared, tips, commands).
---------------------------------------------------------------------------
local view = { tab = "start", key = nil, query = "" }
local P            -- the page parts (built with the page)
local coach, tour
local GAP = 12
local SEC = { start = "GUIDE_SEC_START", guild = "SECTION_GUILD", raid = "SECTION_RAID", forever = "SECTION_FOREVER", me = "SECTION_ME", every = "GUIDE_SEC_EVERY" }
local SECTION_ORDER = { "guild", "raid", "forever", "me", "every" }
local STATE_ROLE = { on = "good", off = "muted", always = "lapis", info = "muted" }

local function titleCase(t) return (tostring(t or ""):lower():gsub("(%a)([%w']*)", function(a, r) return a:upper() .. r end)) end
local function secTitle(s) return titleCase(L[SEC[s] or ""] or s) end
local function hexText(hex, text) return "|cff" .. hex .. text .. "|r" end
local function winFrame() return ns.Window.Frame and ns.Window.Frame() end
local function hideWindow() local w = winFrame(); if w and w:IsShown() then w:Hide() end end

local function button(parent, text, w, primary, onClick, icon)
    local b = UI.Button(parent, text, w, 34, function() ns.Safe(onClick) end, icon)
    if primary then UI.AccentButton(b) end
    return b
end

local function caption(parent, text)
    local fs = UI.Text(parent, 12, "muted", "LEFT", nil, true)
    fs:SetText(ns.Upper(text or ""))
    return fs
end

local function wrapText(parent, size, color, lines)
    local fs = UI.Text(parent, size, color, "LEFT")
    fs:SetWordWrap(true)
    fs:SetJustifyH("LEFT")
    if lines and fs.SetMaxLines then fs:SetMaxLines(lines) end
    return fs
end

local function textH(fs, w)
    fs:SetWidth(math.max(10, w))
    return math.ceil(fs:GetStringHeight() or 14)
end

-- a step number: accent edge on a tinted square
local function numBadge(parent)
    local b = UI.Card(parent, 3, "accentDim", "accent")
    b:SetSize(24, 24)
    b.text = UI.Text(b, 13, "text", "CENTER", nil, true)
    b.text:SetPoint("CENTER", 0, 0)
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
        local key = view.key
        if btn == "LeftButton" and runnable(self.cmd) then
            hideWindow()
            slash(self.cmd:sub(5))
            Guide.ShowBack(byKey[key or ""], self.cmd)
        else
            hideWindow()
            toChat(self.cmd)
        end
    end)
    return b
end

---------------------------------------------------------------------------
-- Overview
---------------------------------------------------------------------------
local function chapterCard(parent)
    local c = CreateFrame("Button", nil, parent)
    UI.Round(c, 3)
    UI.Skin(c, "panel", "borderDim")
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(26, 26)
    c.icon:SetPoint("LEFT", 16, 0)
    c.name = UI.Text(c, 15, "text", "LEFT", nil, true)
    c.name:SetPoint("TOPLEFT", 56, -14)
    c.dot = UI.Fill(c, "accent", "OVERLAY")
    c.dot:SetSize(7, 7)
    c.dot:SetPoint("LEFT", c.name, "RIGHT", 7, 0)
    c.state = UI.Text(c, 11.5, "muted", "RIGHT", nil, true)
    c.state:SetPoint("TOPRIGHT", -14, -15)
    c.sum = wrapText(c, 12, "textDim", 2)
    c.sum:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -5)
    c:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(Theme.Color("accent")) end)
    c:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
    c:SetScript("OnClick", function(self) if self.key then Guide.Select(self.key) end end)
    return c
end

local function stateText(e)
    local s = Guide.State(e)
    local t = (s == "on" and L.GUIDE_ON) or (s == "off" and L.GUIDE_OFF) or (s == "always" and L.GUIDE_ALWAYS) or ""
    return Theme.HexColor(STATE_ROLE[s] or "muted", titleCase(t))
end

local function buildHome(body)
    local h = {}
    -- start here: what the addon does in four steps, the tour
    h.start = CreateFrame("Button", nil, body)
    UI.Round(h.start, 3)
    UI.Skin(h.start, "panel", "borderDim")
    h.start:SetScript("OnClick", function() Guide.Select("start") end)
    h.startCap = UI.Text(h.start, 12, "accent", "LEFT", nil, true)
    h.startCap:SetPoint("TOPLEFT", 20, -20)
    h.startCap:SetText(ns.Upper(L.GUIDE_START_HERE))
    h.startSub = UI.Text(h.start, 13, "textDim", "LEFT")
    h.startSub:SetPoint("LEFT", h.startCap, "RIGHT", 10, 0)
    h.startSub:SetText(L.GUIDE_START_SUB)
    h.tourBtn = button(h.start, L.GUIDE_TOUR_BTN, 190, true, function() Guide.Tour() end, "compass")
    h.tourBtn:SetPoint("TOPRIGHT", -14, -12)
    h.steps = {}
    for i = 1, 4 do
        local s = { badge = numBadge(h.start) }
        s.badge.text:SetText(tostring(i))
        s.title = UI.Text(h.start, 14.5, "text", "LEFT", nil, true)
        s.title:SetPoint("TOPLEFT", s.badge, "TOPRIGHT", 10, 0)
        s.text = wrapText(h.start, 12.5, "textDim", 4)
        s.text:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 0, -4)
        h.steps[i] = s
    end
    -- discovered
    h.disc = UI.Card(body, 3)
    h.discCap = caption(h.disc, L.GUIDE_DISCOVERED_CAP)
    h.discCap:SetPoint("TOPLEFT", 20, -20)
    h.discBig = UI.Text(h.disc, 30, "text", "LEFT", nil, true)
    h.discBig:SetPoint("TOPLEFT", h.discCap, "BOTTOMLEFT", 0, -10)
    h.discUnit = UI.Text(h.disc, 16, "textDim", "LEFT", nil, true)
    h.discUnit:SetPoint("BOTTOMLEFT", h.discBig, "BOTTOMRIGHT", 6, 2)
    h.meter = UI.Meter(h.disc, 3)
    h.meter:SetPoint("TOPLEFT", h.discBig, "BOTTOMLEFT", 0, -10)
    h.discNote = wrapText(h.disc, 12, "textDim", 2)
    h.discNote:SetPoint("TOPLEFT", h.meter, "BOTTOMLEFT", 0, -10)
    h.discNote:SetText(L.GUIDE_DOT_NOTE)
    h.secs, h.cards = {}, {}
    h.empty = UI.Text(body, 13, "muted", "LEFT")
    h.empty:SetText(L.GUIDE_NOTHING)
    return h
end

local function matches(e)
    local q = view.query
    if q == "" then return true end
    local hay = (e.name .. " " .. (e.sum or "")):lower()
    return hay:find(q, 1, true) ~= nil
end

local function fillHome(W)
    local h = P.home
    local st = seen()
    local y = 0
    local overview = view.tab == "start" and view.query == ""
    h.start:SetShown(overview)
    h.disc:SetShown(overview)
    if overview then
        local dw = math.max(220, math.min(300, math.floor(W * 0.24)))
        local sw = W - dw - GAP
        local se = byKey.start
        local cols = sw >= 760 and 4 or 2
        local colW = (sw - 40 - (cols - 1) * 16) / cols
        local rowH, top = {}, 62
        for i, s in ipairs(h.steps) do
            local d = se and se.steps[i]
            s.badge:SetShown(d ~= nil); s.title:SetShown(d ~= nil); s.text:SetShown(d ~= nil)
            if d then
                s.title:SetText(d[1])
                s.text:SetText(d[2])
                local r = math.floor((i - 1) / cols)
                rowH[r] = math.max(rowH[r] or 0, 20 + textH(s.text, colW - 34))
            end
        end
        local yy = top
        for i, s in ipairs(h.steps) do
            local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
            if c == 0 and r > 0 then yy = yy + (rowH[r - 1] or 40) + 14 end
            s.badge:ClearAllPoints()
            s.badge:SetPoint("TOPLEFT", h.start, "TOPLEFT", 20 + c * (colW + 16), -yy)
        end
        local ch = math.max(150, yy + (rowH[math.floor((#h.steps - 1) / cols)] or 40) + 18)
        h.start:ClearAllPoints()
        h.start:SetPoint("TOPLEFT", 0, -y)
        h.start:SetSize(sw, ch)
        h.startSub:SetShown(sw >= 640)
        h.disc:ClearAllPoints()
        h.disc:SetPoint("TOPLEFT", sw + GAP, -y)
        h.disc:SetSize(dw, ch)
        local n, total = Guide.SeenCount(), #Guide.LIST
        h.discBig:SetText(tostring(n))
        h.discUnit:SetText(L.GUIDE_OF_CHAPTERS:format(total))
        h.meter:SetValue(n / math.max(1, total))
        h.discNote:SetWidth(dw - 40)
        h.meter:SetWidth(dw - 40)
        y = y + ch + 20
    end
    -- the chapters, by area
    local cols = W >= 860 and 3 or 2
    local cw = (W - (cols - 1) * 10) / cols
    local CH = 82
    local hits, ci = 0, 0
    local order = SECTION_ORDER
    if view.query ~= "" or view.tab == "every" then order = { "start", "guild", "raid", "forever", "me", "every" } end
    for si, s in ipairs(order) do
        local hd = h.secs[si]
        if not hd then
            hd = { cap = UI.Text(P.homeBody, 12, "muted", "LEFT", nil, true), count = UI.Text(P.homeBody, 13, "textDim", "LEFT") }
            hd.count:SetPoint("LEFT", hd.cap, "RIGHT", 10, 0)
            h.secs[si] = hd
        end
        local list, on = {}, 0
        if view.tab == "start" or view.tab == s or view.query ~= "" or (view.tab == "every" and s == "start") then
            for _, e in ipairs(Guide.LIST) do
                if e.section == s and matches(e) then
                    list[#list + 1] = e
                    if Guide.State(e) == "on" then on = on + 1 end
                end
            end
        end
        hd.cap:SetShown(#list > 0)
        hd.count:SetShown(#list > 0)
        if #list > 0 then
            hd.cap:ClearAllPoints()
            hd.cap:SetPoint("TOPLEFT", 0, -y)
            hd.cap:SetText(ns.Upper(secTitle(s)))
            hd.count:SetText(L.GUIDE_SEC_COUNT:format(#list, on))
            y = y + 26
            for j, e in ipairs(list) do
                ci = ci + 1
                hits = hits + 1
                local c = h.cards[ci] or chapterCard(P.homeBody)
                h.cards[ci] = c
                local col, row = (j - 1) % cols, math.floor((j - 1) / cols)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", col * (cw + 10), -(y + row * (CH + 10)))
                c:SetSize(cw, CH)
                c.key = e.key
                Theme.SetIcon(c.icon, e.icon)
                c.icon:SetVertexColor(Theme.Color("textDim"))
                c.name:SetText(e.name)
                c.state:SetText(stateText(e))
                c.sum:SetWidth(cw - 56 - 16)
                c.sum:SetText(e.sum or "")
                c.dot:SetShown(not st[e.key])
                c:Show()
            end
            y = y + math.ceil(#list / cols) * (CH + 10) + 12
        end
    end
    for i = ci + 1, #h.cards do h.cards[i]:Hide() end
    for i = #order + 1, #h.secs do h.secs[i].cap:Hide(); h.secs[i].count:Hide() end
    h.empty:ClearAllPoints()
    h.empty:SetPoint("TOPLEFT", 0, -y)
    h.empty:SetShown(hits == 0)
    return y + (hits == 0 and 30 or 0), hits
end

---------------------------------------------------------------------------
-- One chapter
---------------------------------------------------------------------------
local function buildChapter(body)
    local c = {}
    -- breadcrumb: Guide › Area › Chapter, previous / next on the right
    c.crumbHome = CreateFrame("Button", nil, body)
    c.crumbHome.text = UI.Text(c.crumbHome, 13.5, "accent", "LEFT", nil, true)
    c.crumbHome.text:SetPoint("LEFT")
    c.crumbHome.text:SetText(L.GUIDE_TITLE)
    c.crumbHome:SetSize(math.max(40, (c.crumbHome.text:GetStringWidth() or 40) + 4), 20)
    c.crumbHome:SetPoint("TOPLEFT", 0, 0)
    c.crumbHome:SetScript("OnClick", function() Guide.Select(nil) end)
    c.crumb = UI.Text(body, 13.5, "textDim", "LEFT", nil, true)
    c.crumb:SetPoint("LEFT", c.crumbHome, "RIGHT", 6, 0)
    c.next = UI.Button(body, "", 200, 26, function() Guide.Select(c.nextKey) end)
    c.next:SetPoint("TOPRIGHT", 0, 0)
    c.prev = UI.Button(body, "", 200, 26, function() if c.prevKey then Guide.Select(c.prevKey) end end)
    c.prev:SetPoint("RIGHT", c.next, "LEFT", -8, 0)

    -- left: head card, how it works, where you find it, your data
    c.head = UI.Card(body, 3)
    c.icon = c.head:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(40, 40)
    c.icon:SetPoint("TOPLEFT", 18, -18)
    c.title = UI.Text(c.head, 24, "text", "LEFT", nil, true)
    c.title:SetPoint("TOPLEFT", 72, -18)
    c.sum = wrapText(c.head, 14, "textDim", 3)
    c.sum:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -6)
    c.modLabel = UI.Text(c.head, 13, "textDim", "RIGHT", nil, true)
    c.modLabel:SetText(L.GUIDE_MODULE)
    c.toggle = UI.Toggle(c.head, function()
        local e = byKey[view.key or ""]
        return e and e.module and ns.Database.ModuleOn(e.module)
    end, function(v)
        local e = byKey[view.key or ""]
        if e and e.module and not UI.SwitchModule(e.module, v) and c.toggle.Refresh then c.toggle:Refresh() end
    end)
    c.toggle:SetPoint("TOPRIGHT", -18, -22)
    c.toggle:HookScript("OnEnter", function(self) UI.Tooltip(self, L.GUIDE_MODULE, { L.GUIDE_MODULE_TIP }) end)
    c.toggle:HookScript("OnLeave", function() GameTooltip:Hide() end)
    c.modLabel:SetPoint("RIGHT", c.toggle, "LEFT", -10, 0)
    c.always = UI.Text(c.head, 12, "lapis", "RIGHT", nil, true)
    c.always:SetPoint("TOPRIGHT", -18, -24)

    c.howCap = caption(body, L.GUIDE_HOW)
    c.steps = {}
    for i = 1, 4 do
        local s = { card = UI.Card(body, 3) }
        s.badge = numBadge(s.card)
        s.badge:SetPoint("TOPLEFT", 16, -14)
        s.badge.text:SetText(tostring(i))
        s.title = UI.Text(s.card, 15, "text", "LEFT", nil, true)
        s.title:SetPoint("TOPLEFT", 52, -16)
        s.text = wrapText(s.card, 13, "textDim", 5)
        s.text:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 0, -5)
        c.steps[i] = s
    end
    c.whereCap = caption(body, L.GUIDE_WHERE)
    c.where = {}
    c.dataCap = caption(body, L.GUIDE_YOUR_DATA)
    c.data = UI.Card(body, 3)
    c.dataBig = UI.Text(c.data, 24, "text", "LEFT", nil, true)
    c.dataBig:SetPoint("TOPLEFT", 18, -14)
    c.dataUnit = UI.Text(c.data, 13, "textDim", "LEFT")
    c.dataUnit:SetPoint("BOTTOMLEFT", c.dataBig, "BOTTOMRIGHT", 8, 3)
    c.dataLine = wrapText(c.data, 12.5, "textDim", 2)
    c.dataLine:SetPoint("TOPLEFT", c.dataBig, "BOTTOMLEFT", 0, -5)
    c.rows = {}

    -- right: live preview with Show me / Try it alone, what is shared, tips, commands
    c.prevCard = UI.Card(body, 3)
    c.prevCap = caption(c.prevCard, L.GUIDE_LIVE_PREVIEW)
    c.prevCap:SetPoint("TOPLEFT", 16, -14)
    c.prevNote = UI.Text(c.prevCard, 11.5, "muted", "RIGHT")
    c.prevNote:SetPoint("TOPRIGHT", -16, -15)
    c.prevNote:SetText(L.GUIDE_SAMPLE_NAMES)
    c.stage = buildStage(c.prevCard)
    c.show = button(c.prevCard, L.GUIDE_SHOW_ME, 120, true, function() if view.key then Guide.ShowMe(byKey[view.key]) end end)
    c.try = button(c.prevCard, L.GUIDE_TRY_IT, 120, false, function()
        local e = byKey[view.key or ""]
        if e and e.test then
            hideWindow()
            slash(e.test)
            Guide.ShowBack(e, "/lg " .. e.test)
        end
    end)
    c.try:HookScript("OnEnter", function(self)
        local e = byKey[view.key or ""]
        if e and e.test then UI.Tooltip(self, "/lg " .. e.test, { L.GUIDE_TRY_TIP:format("/lg " .. e.test) }) end
    end)
    c.try:HookScript("OnLeave", function() GameTooltip:Hide() end)
    c.shared = UI.Card(body, 3)
    c.sharedCap = caption(c.shared, L.GUIDE_SHARED)
    c.sharedCap:SetPoint("TOPLEFT", 16, -14)
    c.sharedText = wrapText(c.shared, 13, "textDim")
    c.sharedText:SetPoint("TOPLEFT", c.sharedCap, "BOTTOMLEFT", 0, -8)
    c.tips = UI.Card(body, 3)
    c.tipsCap = caption(c.tips, L.GUIDE_TIPS)
    c.tipsCap:SetPoint("TOPLEFT", 16, -14)
    c.tipLines = {}
    c.cmds = UI.Card(body, 3)
    c.cmdsCap = caption(c.cmds, L.GUIDE_CMDS)
    c.cmdsCap:SetPoint("TOPLEFT", 16, -14)
    c.chips = {}
    return c
end

-- a where-row: icon, kind, where (wraps)
local function whereRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.bg = UI.Fill(r, "row", "BACKGROUND")
    r.bg:SetAllPoints()
    r.icon = UI.Icon(r, "book-open", 16, "textDim")
    r.icon:SetPoint("TOPLEFT", 14, -12)
    r.kind = UI.Text(r, 13.5, "text", "LEFT", nil, true)
    r.kind:SetPoint("TOPLEFT", 40, -12)
    r.text = wrapText(r, 12.5, "textDim", 3)
    r.text:SetPoint("TOPLEFT", r.kind, "BOTTOMLEFT", 0, -3)
    return r
end

-- a line of your data: coloured tag, text, note on the right
local function dataRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(26)
    r.tag = UI.Text(r, 10.5, "muted", "LEFT", nil, true)
    r.tag:SetPoint("LEFT", 18, 0)
    r.tag:SetWidth(70)
    r.right = UI.Text(r, 11.5, "muted", "RIGHT")
    r.right:SetPoint("RIGHT", -18, 0)
    r.text = UI.Text(r, 12.5, "text", "LEFT")
    r.text:SetPoint("LEFT", 92, 0)
    r.text:SetWordWrap(false)
    r.line = UI.Fill(r, "borderDim", "ARTWORK")
    UI.Hair(r.line)
    r.line:SetPoint("TOPLEFT", 12, 0)
    r.line:SetPoint("TOPRIGHT", -12, 0)
    return r
end

local function fillChapter(W, e)
    local c = P.chapter
    local idx = e.index
    local prev, nxt = Guide.LIST[idx - 1], Guide.LIST[idx + 1]
    c.prevKey, c.nextKey = prev and prev.key, nxt and nxt.key
    c.crumb:SetText("›  " .. secTitle(e.section) .. "  ›  " .. Theme.HexColor("text", e.name))
    c.next:SetWidth(60)
    c.next:SetText(nxt and ("%s ›"):format(nxt.name) or L.GUIDE_HOME)
    c.prev:SetWidth(60)
    c.prev:SetText(prev and ("‹ %s"):format(prev.name) or "")
    c.prev:SetShown(prev ~= nil)

    local RW = math.max(300, math.min(380, math.floor(W * 0.34)))
    local LW = W - RW - 14
    local top = 36

    -- head card
    Theme.SetIcon(c.icon, e.icon)
    c.icon:SetVertexColor(Theme.Color("text"))
    c.title:SetText(e.name)
    c.sum:SetText(e.sum or "")
    local state = Guide.State(e)
    -- (loot council and professions are always on: no switch)
    local switchable = e.module ~= nil and not ns.Database.ModuleRequired(e.module)
    c.toggle:SetShown(switchable)
    c.modLabel:SetShown(switchable)
    c.always:SetShown(not switchable and state == "always")
    c.always:SetText(titleCase(L.GUIDE_ALWAYS))
    if e.module then c.toggle:Refresh() end
    local headH = math.max(76, 18 + 26 + 6 + textH(c.sum, LW - 72 - (e.module and 140 or 110)) + 18)
    c.head:ClearAllPoints()
    c.head:SetPoint("TOPLEFT", 0, -top)
    c.head:SetSize(LW, headH)
    local y = top + headH + 18

    -- how it works: two columns of step cards
    c.howCap:ClearAllPoints()
    c.howCap:SetPoint("TOPLEFT", 0, -y)
    y = y + 24
    local sw = (LW - 10) / 2
    local rowH = {}
    for i, s in ipairs(c.steps) do
        local d = e.steps[i]
        s.card:SetShown(d ~= nil)
        if d then
            s.title:SetText(d[1])
            s.text:SetText(d[2])
            local r = math.floor((i - 1) / 2)
            rowH[r] = math.max(rowH[r] or 0, 16 + 18 + 5 + textH(s.text, sw - 52 - 16) + 16)
        end
    end
    for i, s in ipairs(c.steps) do
        if e.steps[i] then
            local col, r = (i - 1) % 2, math.floor((i - 1) / 2)
            local ry = y
            for k = 0, r - 1 do ry = ry + (rowH[k] or 0) + 10 end
            s.card:ClearAllPoints()
            s.card:SetPoint("TOPLEFT", col * (sw + 10), -ry)
            s.card:SetSize(sw, rowH[r])
        end
    end
    for r = 0, math.floor((#e.steps - 1) / 2) do y = y + (rowH[r] or 0) + 10 end
    y = y + 10

    -- where you find it: two columns
    local where = e.where or {}
    c.whereCap:SetShown(#where > 0)
    c.whereCap:ClearAllPoints()
    c.whereCap:SetPoint("TOPLEFT", 0, -y)
    if #where > 0 then y = y + 24 end
    local ww = (LW - 10) / 2
    local wh = {}
    for i, w in ipairs(where) do
        local r = c.where[i] or whereRow(P.chapterBody)
        c.where[i] = r
        Theme.SetIcon(r.icon, WHERE_ICON[w[1]] or "book-open")
        r.kind:SetText(w[2])
        r.text:SetText(w[3])
        local row = math.floor((i - 1) / 2)
        wh[row] = math.max(wh[row] or 0, 12 + 16 + 3 + textH(r.text, ww - 40 - 14) + 12)
    end
    for i, r in ipairs(c.where) do
        if where[i] then
            local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
            local ry = y
            for k = 0, row - 1 do ry = ry + (wh[k] or 0) + 2 end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", col * (ww + 10), -ry)
            r:SetSize(ww, wh[row])
            r:Show()
        else
            r:Hide()
        end
    end
    for row = 0, math.floor((#where - 1) / 2) do if #where > 0 then y = y + (wh[row] or 0) + 2 end end
    y = y + (#where > 0 and 18 or 0)

    -- your data: big number, a line, the live rows
    local live = Guide.Live(e)
    c.dataCap:SetShown(live ~= nil)
    c.data:SetShown(live ~= nil)
    if live then
        c.dataCap:ClearAllPoints()
        c.dataCap:SetPoint("TOPLEFT", 0, -y)
        y = y + 24
        c.dataBig:SetText(live.big or "")
        c.dataUnit:SetText(live.unit or "")
        c.dataLine:SetText(live.line or "")
        local dh = 14 + 26 + 5 + textH(c.dataLine, LW - 36) + 12
        local rows = live.rows or {}
        for i = 1, math.max(#rows, #c.rows) do
            local d = i <= 6 and rows[i]
            local r = c.rows[i]
            if d then
                r = r or dataRow(c.data)
                c.rows[i] = r
                r.tag:SetText(d.hex and hexText(d.hex, d.tag or "") or (d.tag or ""))
                r.right:SetText(d.right or "")
                r.text:SetWidth(math.max(40, LW - 92 - (r.right:GetStringWidth() or 0) - 34))
                r.text:SetText(d.text or "")
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -dh)
                r:SetPoint("TOPRIGHT", 0, -dh)
                r:Show()
                dh = dh + 26
            elseif r then
                r:Hide()
            end
        end
        c.data:ClearAllPoints()
        c.data:SetPoint("TOPLEFT", 0, -y)
        c.data:SetSize(LW, dh + 8)
        y = y + dh + 8 + 10
    end
    local leftH = y

    -- right column
    local x = LW + 14
    local ry = top
    local spec = Guide.Preview(e)
    local pc = c.prevCard
    pc:ClearAllPoints()
    pc:SetPoint("TOPLEFT", x, -ry)
    local ph = 14
    c.prevCap:SetShown(spec ~= nil)
    c.prevNote:SetShown(spec ~= nil)
    c.stage:SetShown(spec ~= nil)
    if spec then
        ph = 14 + 16 + 10
        c.stage:ClearAllPoints()
        c.stage:SetPoint("TOPLEFT", 14, -ph)
        c.stage:SetWidth(RW - 28)
        c.stage:Set(spec, e.key)
        c.stage.cap:SetText("")
        ph = ph + c.stage:GetHeight() + 12
    else
        c.stage:Set(nil)
    end
    c.show:SetShown(e.page ~= nil)
    c.try:SetShown(e.test ~= nil)
    local bw = (RW - 28 - 8) / 2
    local bx = 14
    if e.page then
        c.show:ClearAllPoints(); c.show:SetPoint("TOPLEFT", bx, -ph); c.show:SetWidth(e.test and bw or RW - 28)
        bx = bx + bw + 8
    end
    if e.test then
        c.try:ClearAllPoints(); c.try:SetPoint("TOPLEFT", e.page and bx or 14, -ph); c.try:SetWidth(e.page and bw or RW - 28)
    end
    if e.page or e.test then ph = ph + 34 + 14 end
    pc:SetSize(RW, ph)
    pc:SetShown(spec ~= nil or e.page ~= nil or e.test ~= nil)
    if pc:IsShown() then ry = ry + ph + 10 end

    c.shared:SetShown(e.shared ~= nil)
    if e.shared then
        c.sharedText:SetText(e.shared)
        local h = 14 + 14 + 8 + textH(c.sharedText, RW - 32) + 14
        c.shared:ClearAllPoints()
        c.shared:SetPoint("TOPLEFT", x, -ry)
        c.shared:SetSize(RW, h)
        ry = ry + h + 10
    end

    local tips = e.tips or {}
    c.tips:SetShown(#tips > 0)
    if #tips > 0 then
        local h = 14 + 14 + 8
        for i = 1, math.max(#tips, #c.tipLines) do
            local fs = c.tipLines[i]
            if tips[i] then
                if not fs then fs = wrapText(c.tips, 12.5, "textDim"); c.tipLines[i] = fs end
                fs:SetText(Theme.HexColor("accent", "•") .. "  " .. tips[i])
                fs:ClearAllPoints()
                fs:SetPoint("TOPLEFT", 16, -h)
                h = h + textH(fs, RW - 32) + 7
                fs:Show()
            elseif fs then
                fs:Hide()
            end
        end
        h = h + 7
        c.tips:ClearAllPoints()
        c.tips:SetPoint("TOPLEFT", x, -ry)
        c.tips:SetSize(RW, h)
        ry = ry + h + 10
    end

    local cmds = e.cmds or {}
    c.cmds:SetShown(#cmds > 0)
    for _, chip in ipairs(c.chips) do chip:Hide() end
    if #cmds > 0 then
        local h0 = 14 + 14 + 10
        local cx, line = 16, 0
        for i, cmd in ipairs(cmds) do
            local chip = c.chips[i] or cmdChip(c.cmds)
            c.chips[i] = chip
            chip:Set(cmd)
            local w = chip:GetWidth()
            if cx > 16 and cx + w > RW - 16 then cx = 16; line = line + 1 end
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", cx, -(h0 + line * 30))
            chip:Show()
            cx = cx + w + 6
        end
        local h = h0 + (line + 1) * 30 + 8
        c.cmds:ClearAllPoints()
        c.cmds:SetPoint("TOPLEFT", x, -ry)
        c.cmds:SetSize(RW, h)
        ry = ry + h + 10
    end
    return math.max(leftH, ry)
end

---------------------------------------------------------------------------
-- Fill: the tab's overview or the open chapter (only while the page shows)
---------------------------------------------------------------------------
function Guide.Fill()
    if not P then return end
    local e = view.key and byKey[view.key]
    P.homeScroll:SetShown(e == nil)
    P.chapterScroll:SetShown(e ~= nil)
    if e then
        seen()[e.key] = true
        local W = P.chapterScroll:GetWidth() or 0
        if W < 100 then W = (P.holder:GetWidth() or 900) - 12 end
        local h = fillChapter(W, e)
        P.chapterBody:SetHeight(math.max(1, h))
        P.chapterScroll.UpdateBar()
    else
        P.chapter.stage:Set(nil)
        local W = P.homeScroll:GetWidth() or 0
        if W < 100 then W = (P.holder:GetWidth() or 900) - 12 end
        local h, hits = fillHome(W)
        P.homeBody:SetHeight(math.max(1, h))
        P.homeScroll.UpdateBar()
        P.hits = hits
    end
end

-- one chapter (nil: the overview of the current tab)
function Guide.Select(key)
    view.key = key and byKey[key] and key or nil
    if P and P.chapterScroll.SetVerticalScroll then P.chapterScroll:SetVerticalScroll(0) end
    Guide.Fill()
end

-- (the page itself is registered by the main addon, which loads this part on demand)
ns.GuidePage = function(content, page)
    page.head = L.GUIDE_HEAD
    page.searchHint = L.GUIDE_SEARCH
    local tabs = { { key = "start", title = L.GUIDE_TAB_OVERVIEW } }
    for _, s in ipairs(SECTION_ORDER) do tabs[#tabs + 1] = { key = s, title = secTitle(s) } end
    local bar = UI.SubTabs(content, tabs, function(key)
        view.tab = key
        view.key = nil
        Guide.Fill()
    end)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
    local holder = CreateFrame("Frame", nil, content)
    holder:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
    holder:SetPoint("BOTTOMRIGHT")
    P = { bar = bar, holder = holder }
    P.homeScroll, P.homeBody = UI.ScrollArea(holder)
    P.homeScroll:SetPoint("TOPLEFT", 0, 0)
    P.homeScroll:SetPoint("BOTTOMRIGHT", -12, 0)
    P.chapterScroll, P.chapterBody = UI.ScrollArea(holder)
    P.chapterScroll:SetPoint("TOPLEFT", 0, 0)
    P.chapterScroll:SetPoint("BOTTOMRIGHT", -12, 0)
    P.home = buildHome(P.homeBody)
    P.chapter = buildChapter(P.chapterBody)
    page.Search = function(text)
        view.query = (text or ""):lower()
        if view.query ~= "" then view.key = nil end
        Guide.Fill()
        return P.hits or 0
    end
    page.OnShow = function() Guide.Fill() end
    holder:SetScript("OnSizeChanged", function() ns.Debounce("guide-fit", 0.05, function() if (holder.IsVisible and holder:IsVisible()) or (not holder.IsVisible and holder:IsShown()) then Guide.Fill() end end) end)
    bar:Select(view.tab)
end

-- /lg guide [module]: the overview, or the chapter of a module / page
function Guide.Open(key)
    if Guide.HideCoach then Guide.HideCoach() end
    key = key and key:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    local found
    if key ~= "" then
        found = byKey[key]
        if not found then
            for _, e in ipairs(Guide.LIST) do if e.name:lower():find(key, 1, true) or (e.page == key) then found = e; break end end
        end
    end
    view.key = found and found.key or nil
    ns.Window.Show("guide")
    if P and found and view.tab ~= "start" and view.tab ~= found.section then
        view.tab = "start"
        P.bar:Select("start")
        view.key = found.key
    end
    Guide.Fill()
end
function Guide.IsShown() return ns.Window.IsShown("guide") and true or false end
function Guide.Key() return view.key end
function Guide.Hide() if Guide.IsShown() then hideWindow() end end

-- fires right before combat lockdown: the coach and the tour go out of the way
ns.On("PLAYER_REGEN_DISABLED", function()
    if coach and coach:IsShown() and not coach.test then coach:Hide() end
    if tour and tour:IsShown() then tour:Hide() end
end)
ns.On("LG_MODULES", function() if Guide.IsShown() then Guide.Fill() end end)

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
    UI.Round(bubble, 3)
    coach.bubble = bubble
    local function paint()
        local r, g, b = Theme.Color("accent")
        ring:SetBackdropBorderColor(r, g, b, 0.9)
        local br, bg, bb = Theme.Color("bg")
        bubble:SetBackdropColor(br, bg, bb, 1)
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
    -- (pages that ask the server on open – /who – stay quiet: no real click on them)
    Guide.quiet = true
    ns.Safe(ns.Window.Show, e.page)
    Guide.quiet = nil
    local win = winFrame()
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

---------------------------------------------------------------------------
-- The tour: once through the window – the screen dims, one part stays
-- light with an accent frame, a bubble says what it is (Back / Next / Skip).
-- Parts that are hidden right now (a narrow sidebar, no chips) are skipped.
---------------------------------------------------------------------------
local TOUR = {
    { part = "globalSearch", key = "SEARCH" },
    { part = "navScroll", key = "NAV" },
    { part = "topNav", key = "TOP" },
    { part = "unlockItem", key = "UNLOCK" },
    { part = "chips", key = "CHIPS" },
    { part = "pageSearch", key = "PAGE", page = "roster" },
    { part = "headerSliders", key = "SCALE" },
    { part = "footer", key = "FOOTER" },
    { part = "content", key = "GUIDE", page = "guide" },
}
Guide.TOUR = TOUR

local function seenNow(f)
    if f.IsVisible then return f:IsVisible() end
    return f:IsShown()
end
-- a part of the window: one frame, or a list of them (first .. last shown)
local function partBounds(win, s)
    local f = win and win[s.part]
    if type(f) ~= "table" then return nil end
    if f.GetWidth then return f, f end
    local first, last
    for _, x in ipairs(f) do
        if type(x) == "table" and x.GetWidth and seenNow(x) then first = first or x; last = x end
    end
    return first, last
end

local function tourSteps()
    local win = winFrame()
    local list = {}
    for _, s in ipairs(TOUR) do
        local a, b = partBounds(win, s)
        if a and (s.page or (seenNow(a) and seenNow(b))) and (a:GetWidth() or 0) > 4 then list[#list + 1] = s end
    end
    return list
end

local function createTour()
    tour = CreateFrame("Frame", "LiebeGruesseGuideTour", UIParent)
    tour:SetFrameStrata("FULLSCREEN_DIALOG")
    tour:SetAllPoints(UIParent)
    tour:Hide()
    tinsert(UISpecialFrames, "LiebeGruesseGuideTour")
    -- the light spot: an accent frame round the part, the rest of the screen dim
    tour.ring = CreateFrame("Frame", nil, tour, "BackdropTemplate")
    tour.ring:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
    local function dim()
        local t = tour:CreateTexture(nil, "BACKGROUND")
        t:SetColorTexture(0, 0, 0, 0.68)
        return t
    end
    local top, bottom, left, right = dim(), dim(), dim(), dim()
    top:SetPoint("TOPLEFT", tour, "TOPLEFT"); top:SetPoint("TOPRIGHT", tour, "TOPRIGHT"); top:SetPoint("BOTTOM", tour.ring, "TOP")
    bottom:SetPoint("BOTTOMLEFT", tour, "BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT", tour, "BOTTOMRIGHT"); bottom:SetPoint("TOP", tour.ring, "BOTTOM")
    left:SetPoint("LEFT", tour, "LEFT"); left:SetPoint("TOPRIGHT", tour.ring, "TOPLEFT"); left:SetPoint("BOTTOMRIGHT", tour.ring, "BOTTOMLEFT")
    right:SetPoint("RIGHT", tour, "RIGHT"); right:SetPoint("TOPLEFT", tour.ring, "TOPRIGHT"); right:SetPoint("BOTTOMLEFT", tour.ring, "BOTTOMRIGHT")

    local b = CreateFrame("Frame", nil, tour)
    b:SetSize(400, 200)
    b:EnableMouse(true)
    b:SetClampedToScreen(true)
    UI.Round(b, 3)
    tour.bubble = b
    local function paint()
        local r, g, bl = Theme.Color("accent")
        tour.ring:SetBackdropBorderColor(r, g, bl, 1)
        local br, bg, bb = Theme.Color("bg")
        b:SetBackdropColor(br, bg, bb, 1)
        b:SetBackdropBorderColor(1, 1, 1, 0.18)
    end
    paint()
    Theme.OnApply(paint)
    tour.kicker = UI.Text(b, 11, "accent", "LEFT", nil, true)
    tour.kicker:SetPoint("TOPLEFT", 20, -18)
    tour.title = UI.Text(b, 20, "text", "LEFT", nil, true)
    tour.title:SetPoint("TOPLEFT", tour.kicker, "BOTTOMLEFT", 0, -8)
    tour.text = wrapText(b, 13.5, "textDim", 5)
    tour.text:SetPoint("TOPLEFT", tour.title, "BOTTOMLEFT", 0, -8)
    tour.text:SetWidth(360)
    tour.next = button(b, L.TOUR_NEXT, 110, true, function() Guide.TourStep(1) end)
    tour.next:SetPoint("BOTTOMRIGHT", -16, 16)
    tour.back = button(b, L.TOUR_BACK, 90, false, function() Guide.TourStep(-1) end)
    tour.back:SetPoint("RIGHT", tour.next, "LEFT", -8, 0)
    tour.skip = CreateFrame("Button", nil, b)
    tour.skip.text = UI.Text(tour.skip, 13, "muted", "LEFT")
    tour.skip.text:SetPoint("LEFT")
    tour.skip.text:SetText(L.TOUR_SKIP)
    tour.skip:SetSize(math.max(60, (tour.skip.text:GetStringWidth() or 60) + 4), 24)
    tour.skip:SetPoint("BOTTOMLEFT", 20, 21)
    tour.skip:SetScript("OnClick", function() tour:Hide() end)
    tour.skip:SetScript("OnEnter", function(self) self.text:SetTextColor(Theme.Color("text")) end)
    tour.skip:SetScript("OnLeave", function(self) self.text:SetTextColor(Theme.Color("muted")) end)
end

-- shows step i of the tour (the page it needs opens first)
function Guide.TourShow(i)
    if not tour then createTour() end
    local win = winFrame()
    if not win then return end
    local steps = tourSteps()
    if #steps == 0 then tour:Hide(); return end
    i = math.max(1, math.min(#steps, i))
    local s = steps[i]
    if s.page and ns.Window.CurrentKey() ~= s.page then ns.Safe(ns.Window.Show, s.page) end
    local part, partEnd = partBounds(win, s)
    if not part then tour:Hide(); return end
    tour.index = i
    tour.ring:ClearAllPoints()
    tour.ring:SetPoint("TOPLEFT", part, "TOPLEFT", -5, 5)
    tour.ring:SetPoint("BOTTOMRIGHT", partEnd, "BOTTOMRIGHT", 5, -5)
    tour.kicker:SetText(ns.Upper(L.TOUR_KICKER:format(i, #steps)))
    tour.title:SetText(L["TOUR_" .. s.key])
    tour.text:SetText(L["TOUR_" .. s.key .. "_TEXT"])
    local last = i == #steps
    tour.next:SetText(last and L.TOUR_FINISH or L.TOUR_NEXT)
    tour.back:SetShown(i > 1)
    tour.bubble:SetHeight(18 + 14 + 8 + 24 + 8 + math.ceil(tour.text:GetStringHeight() or 40) + 20 + 34 + 16)
    -- the bubble next to the part: right of it when there is room, else left, else below
    local b = tour.bubble
    b:ClearAllPoints()
    local sw = UIParent:GetWidth() or 1920
    local k = (part:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local l, r = (part:GetLeft() or 0) * k, (partEnd:GetRight() or 0) * k
    local wide = (r - l) > sw * 0.45
    if wide then
        b:SetPoint("TOP", tour.ring, "BOTTOM", 0, -14)
        if (partEnd:GetBottom() or 0) * k < 260 then b:ClearAllPoints(); b:SetPoint("BOTTOM", tour.ring, "TOP", 0, 14) end
    elseif sw - r > 440 then
        b:SetPoint("TOPLEFT", tour.ring, "TOPRIGHT", 18, 0)
    else
        b:SetPoint("TOPRIGHT", tour.ring, "TOPLEFT", -18, 0)
    end
    tour:Show()
end

function Guide.TourStep(dir)
    if not tour then return end
    local n = #tourSteps()
    local i = (tour.index or 1) + dir
    if i > n then
        tour:Hide()
        settings().tourDone = true
        Guide.Open()
        return
    end
    Guide.TourShow(i)
end

-- "Take the tour": the window opens (or stays), the first part lights up
function Guide.Tour()
    if ns.InCombat and ns.InCombat() then return end
    Guide.HideCoach()
    ns.Window.Show(ns.Window.CurrentKey() or "guide")
    Guide.TourShow(1)
    local win = winFrame()
    if win and not Guide.tourHooked then
        Guide.tourHooked = true
        win:HookScript("OnHide", function() if tour and tour:IsShown() then tour:Hide() end end)
    end
end
function Guide.TourShown() return tour and tour:IsShown() or false end
function Guide.TourIndex() return tour and tour.index end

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
