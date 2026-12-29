-- Slash commands: /lg and /liebegruesse
-- All commands live in one registry (ns.Commands). The chat help
-- ("/lg help", "/lg help lc", "/lg lc help") and the "Help & commands" page
-- are generated from it, so they always match what really exists.
local _, ns = ...
local L = ns.L

local function arg1(rest) return (rest or ""):match("^(%S*)%s*(.-)$") end

local function showCraftSearch(text)
    ns.Window.Show("professions")
    if ns.Professions.ShowTab then ns.Professions.ShowTab("guild") end
    if ns.CraftsPage.Search then ns.CraftsPage.Search(text or "") end
end

local function lcAdd(arg)
    local word = (arg or ""):match("^(%S+)")
    if word and (word:lower() == "all" or word:lower() == "bags" or word:lower() == "alle") then
        ns.CouncilQueue.AddAll()
        ns.CouncilWindow.ShowQueue()
        return
    end
    if (arg or "") == "" then ns.CouncilWindow.ShowQueue(); return end
    local added = 0
    for link in arg:gmatch("|H(item:[^|]+)|h") do
        table.insert(ns.Council.pending, link)
        added = added + 1
    end
    ns.Print(L.LC_ADDED:format(added, #ns.Council.pending))
    ns.Fire("LG_COUNCIL")
    ns.CouncilWindow.ShowQueue()
end

local function cdSettings() return ns.Database.Settings().cd end

-- groups: key, title, module (settings.modules key, optional), commands
-- command: { cmd = "lc test", args = "[...]", desc = "...", run = fn(rest), aliases = { ... } }
-- tests that keep running get a switch in the test suite: toggle = true,
-- active = fn() (running?), stop = fn(), duration = seconds (ends by itself);
-- area = guide key (test suite card), suite = false (not in the test suite)
local GROUPS = {
    { key = "general", title = "General", commands = {
        { cmd = "", desc = "Open / close the window", run = function() ns.Window.Toggle() end },
        { cmd = "help", args = "[area]", desc = "This help – or one area, e.g. /lg help lc", aliases = { "?" } },
        { cmd = "find", args = "[text]", desc = "Search everything: pages, settings, guide, commands, members, recipes",
          run = function(rest) ns.Window.OpenSearch(rest) end, aliases = { "f" } },
        { cmd = "commands", desc = "Help & commands page in the window",
          run = function() ns.Window.Show("help") end },
        { cmd = "perf bar", desc = "Performance bar on/off: small bar with the addon's share of the frame time, fps and fps without the addon – always on screen",
          run = function() ns.Perf.ToggleBar() end },
        { cmd = "perf fight", desc = "Fight test on/off: records every fight, live line with the addon's share of the frame time and the fps without it",
          run = function() ns.Perf.ToggleFight() end },
        { cmd = "dvd test", desc = "Death screensaver: the clown for 15 seconds, without dying",
          run = function() ns.DeathScreensaver.Test(15) end },
        { cmd = "perf mem", desc = "Where the addon's memory goes: garbage, saved data and running tables per part (to copy)",
          run = function() ns.Perf.Memory() end },
        { cmd = "perf last", desc = "Full report of the last recorded fight (to copy)",
          run = function() ns.Perf.ShowLastFight() end },
        { cmd = "debug", needs = { "debug" }, dev = true, desc = "Debug page: test history, performance, raid log and errors (development build)",
          run = function() if ns.Debug then ns.Window.Show("debug") end end },
        { cmd = "debug mark", needs = { "debug" }, dev = true, args = "[note]", desc = "Debug: set a mark (“something was wrong here”) in the current fight",
          run = function(rest) if ns.Debug then ns.Debug.Mark(rest) end end },
        { cmd = "debug off", needs = { "debug" }, dev = true, desc = "Debug: stop everything at once (recording, journal, measuring, mini bar) – no reload",
          run = function() if ns.Debug then ns.Debug.SetPaused(true) end end },
        { cmd = "debug on", needs = { "debug" }, dev = true, desc = "Debug: record again",
          run = function() if ns.Debug then ns.Debug.SetPaused(false) end end },
        { cmd = "debug probe", needs = { "debug" }, dev = true, desc = "Debug: which addon message channels the game lets through right now (journal)",
          run = function() if ns.Debug and ns.Debug.Probe then ns.Debug.Probe.Run("by hand") end end },
        { cmd = "debug suite", needs = { "debug" }, dev = true, desc = "Debug: in-game suite – checks the addon against the real game (out of combat, a few seconds)",
          run = function() if ns.Debug then ns.Debug.Suite.Start() end end },
        { cmd = "debug world", needs = { "debug" }, dev = true, desc = "Debug: also record in the open world (fights and journal) on/off",
          run = function() if ns.Debug then ns.Debug.ToggleWorld() end end },
        { cmd = "debug widget", needs = { "debug" }, dev = true, desc = "Debug: mini widget on/off",
          run = function() if ns.Debug then ns.Debug.ToggleWidget() end end },
        { cmd = "debug copy", needs = { "debug" }, dev = true, args = "[fight|night|test|perf|errors]", desc = "Debug: copy window with a report",
          run = function(rest) if ns.Debug then ns.Debug.Copy((rest or ""):match("%a+")) end end },
        { cmd = "perf", args = "[seconds]", desc = "Records 15 s what the addon spends time on and shows a report to copy (when the game feels slow)",
          run = function(rest) ns.Perf.Record(tonumber((rest or ""):match("%d+"))) end },
        { cmd = "itembuff", needs = { "qol" }, args = "<item> <buff ids>", desc = "Item manager: adds an item to the effect catalogue (shift-click the item, then the buff spell ids)",
          run = function(rest)
              local id, r = ns.QoLItems.AddBuffEntry(rest)
              if id then ns.Print(("Effect catalogue: #%d › %s"):format(id, table.concat(r, ", "))) else ns.Print(L.QOL_IT_CAT_ADD_TIP) end
          end },
        { cmd = "tests", desc = "Test suite: try every feature alone, see and stop running tests (officers)",
          run = function() if ns.CanTest() then ns.Window.Show("tests") else ns.Print(L.TESTS_OFFICERS_ONLY) end end },
        { cmd = "guide", args = "[module]", desc = "Guide: what the addon does with your data – an overview, then one chapter per module",
          run = function(rest) ns.Guide.Open(rest) end },
        { cmd = "tour", desc = "Tour: once through the window – what each part is",
          run = function() ns.Guide.Tour() end },
        { cmd = "setup", desc = "Setup assistant: what is still open for this character (professions, main, role …)",
          run = function() ns.Setup.Show() end, aliases = { "assistant" } },
        { cmd = "modules", desc = "Switch modules and cooldown displays on/off",
          run = function() ns.Window.Show("modules") end, aliases = { "module" } },
        { cmd = "notify", desc = "Notification settings",
          run = function() ns.Window.Show("notifications") end },
        { cmd = "config", desc = "Settings", run = function() ns.Window.Show("general") end,
          aliases = { "settings" } },
        { cmd = "look", desc = "Appearance: theme, font, scale",
          run = function() ns.Window.Show("appearance") end },
        { cmd = "tooltips", desc = "Player tooltip lines and their preview",
          run = function() ns.Window.Show("tooltips") end },
        { cmd = "move", desc = "Move elements (cooldown bars, popups) on / off",
          run = function() ns.Window.ToggleMovers() end },
        { cmd = "minimap", desc = "Show / hide the minimap button",
          run = function()
              local m = ns.Database.Settings().minimap
              m.hide = not m.hide
              ns.UI.UpdateMinimap()
          end },
        { cmd = "web", desc = "Loot council: raid export for the website (officers, loot master, council)",
          run = function()
              if ns.Council and ns.Council.ExportForWebsite then ns.Council.ExportForWebsite() else ns.Print("Loot council is not loaded.") end
          end },
        { cmd = "export", desc = "Export your settings as text",
          run = function() ns.Share.ShowExport() end },
        { cmd = "import", desc = "Import settings from text",
          run = function() ns.Share.ShowImport() end },
        { cmd = "version", desc = "Versions page (who has which version)",
          run = function() ns.Window.Show("versions") end },
        { cmd = "ver", desc = "Version check in your group (chat output)",
          run = function() ns.Versions.CheckGroup() end },
        { cmd = "nudge", desc = "Guild master/officers: remind every online member with an older addon version (cooldown)",
          run = function() ns.Versions.NudgeAll() end },
        { cmd = "log", needs = { "notifylog" }, desc = "Notification history: everything the addon showed you, with unread ones on top",
          run = function() ns.NotifyLog.Show() end, aliases = { "notifications" } },
        { cmd = "bug", desc = "Report the last error of this addon (opens the bug report)",
          run = function()
              if ns.Bugs.pending then ns.Bugs.ShowDialog(ns.Bugs.pending) else ns.Print(ns.L.BUG_NONE) end
          end },
        { cmd = "bugs", desc = "Guild master/officers: bug reports from the guild (Guild admin › Bug reports)",
          run = function() ns.BugInbox.Open() end },
        { cmd = "idea", needs = { "features" }, desc = "Suggest a feature: your idea goes to the guild master and officers",
          run = function() ns.Features.ShowDialog() end, aliases = { "feature", "suggest", "request" } },
        { cmd = "ideas", needs = { "features" }, desc = "Guild master/officers: feature requests from the guild (Guild admin › Feature requests)",
          run = function() ns.FeatureInbox.Open() end, aliases = { "features", "requests" } },
        { cmd = "download", desc = "Copy the CurseForge link of the addon (install once from the website, then the CurseForge app updates it)",
          run = function() ns.ShowDownloadLink(); ns.Print(ns.L.DL_CMD_DONE:format(ns.DOWNLOAD_URL)) end, aliases = { "curseforge", "link" } },
        { cmd = "changelog", desc = "All changes of the addon",
          run = function() ns.WhatsNew.Show(nil, true) end, aliases = { "news" } },
        { cmd = "credits", desc = "Credits: maps, font, licenses",
          run = function() ns.Window.Show("credits") end },
    } },
    { key = "roster", title = "Roster & guild", commands = {
        { cmd = "roster", desc = "Guild roster with gear, enchants and professions",
          run = function() ns.Window.Show("roster") end },
        { cmd = "announce", args = "<text>", desc = "Guild master/officers: pops a notification for everyone in the guild (no text: opens Guild admin › Announcement)",
          run = function(rest)
              if (rest or "") == "" then ns.Notify.OpenAnnounce() else ns.Notify.Announce(rest, nil, true) end
          end },
        { cmd = "admin", desc = "Guild admin: officer ranks, loot council setup, craft prefix, who may do what (guild master, officers, council)",
          run = function() ns.Window.Show("admin") end },
        { cmd = "feed", desc = "Guild feed (loot, kills, level-ups …)",
          run = function() ns.Window.Show("feed") end },
        { cmd = "life", needs = { "stats" }, desc = "Life statistics window (yours)",
          run = function() ns.LifeStats.Inspect("player") end, aliases = { "irs" } },
        { cmd = "life target", needs = { "stats" }, desc = "Life statistics of your target",
          run = function() ns.LifeStats.Inspect("target") end },
        { cmd = "stats", desc = "Statistics: life statistics, guild, addon records",
          run = function() ns.Window.Show("stats") end },
        { cmd = "achievements", desc = "Achievements: dungeon, open world and raid – progress, badges, unlock dates",
          run = function() ns.Window.Show("achievements") end, aliases = { "ach" } },
    } },
    { key = "lc", title = "Loot Council", module = "council", commands = {
        { cmd = "lc", needs = { "council" }, desc = "Open / close the council window",
          run = function() ns.CouncilWindow.Toggle() end },
        { cmd = "bis", needs = { "council" }, desc = "BiS Manager: your best in slot plan in its own window",
          run = function() if ns.MyBis and ns.MyBis.Show then ns.MyBis.Show() end end, aliases = { "mybis" } },
        { cmd = "lc add all", needs = { "council" }, desc = "Queue every tradeable loot item from your bags",
          run = function() ns.CouncilQueue.AddAll(); ns.CouncilWindow.ShowQueue() end, aliases = { "bags" } },
        { cmd = "lc queue", needs = { "council" }, desc = "Open the queue (drag items in, Alt-click items)",
          run = function() ns.CouncilWindow.ShowQueue() end, aliases = { "items" } },
        { cmd = "lc add", args = "[item links]",
          desc = "Queue items for the next session (shift-click items into the command)",
          run = lcAdd },
        { cmd = "lc list", needs = { "council" }, desc = "Show queued items",
          run = function()
              ns.Print(("Queued items: %d"):format(#ns.Council.pending))
              for i, s in ipairs(ns.Council.pending) do
                  local info = ns.Items.Info(s)
                  print(("  %d. %s"):format(i, info and info.link or s))
              end
          end },
        { cmd = "lc clear", needs = { "council" }, desc = "Remove all queued items",
          run = function() wipe(ns.Council.pending); ns.Print("Queue cleared.") end },
        { cmd = "lc start", needs = { "council" }, desc = "Start a session with the queued items (loot master)",
          run = function() ns.Council.Start(ns.Council.pending, false) end },
        { cmd = "lc end", needs = { "council" }, desc = "End the running session", run = function() ns.Council.End() end },
        { cmd = "lc test", needs = { "council" }, desc = "Test session with sample items – nothing is really handed out",
          run = function() ns.Council.Test() end },
        { cmd = "lc config", desc = "Council settings: roles, buttons, reasons",
          run = function() ns.Window.Show("council"); if ns.CouncilPage then ns.CouncilPage.ShowSetup() end end },
        { cmd = "lc history", desc = "Loot history",
          run = function() ns.Window.Show("council"); if ns.CouncilPage then ns.CouncilPage.ShowHistory() end end },
        { cmd = "lc export", needs = { "council" }, args = "[rclc|gargul|nota|csv|tsv|discord|bbcode|json]", desc = "Export the loot history (last 30 days, default rclc)",
          run = function(rest)
              local fmt = (rest or ""):lower():match("%a+")
              local known = false
              for _, f in ipairs(ns.Council.EXPORT_FORMATS or {}) do if f == fmt then known = true end end
              if not known then fmt = "rclc" end
              local text, n = ns.Council.HistoryExport(fmt, 30)
              ns.Share.ShowText(L.LC_EXPORT_TITLE:format(n or 0), L.LC_EXPORT_HINT, text)
          end },
        { cmd = "lc share", needs = { "council" }, desc = "Send your loot history to the guild",
          run = function() ns.Council.ShareHistory(30) end },
        { cmd = "lc bar", needs = { "council" }, desc = "Loot master bar on / off",
          run = function() local b = ns.CouncilBar.Settings(); b.enabled = not b.enabled; ns.CouncilBar.Layout() end },
    } },
    { key = "raid", title = "Raid tools", commands = {
        { cmd = "bless", desc = "Blessings: paladin assignments and the blessing bar",
          run = function() ns.Window.Show("blessings") end, aliases = { "blessings" } },
        { cmd = "pp", needs = { "blessings" }, desc = "Blessings on screen on / off: paladins the blessing bar, everyone else the overview",
          run = function() ns.BlessingsBar.ToggleShown() end },
        { cmd = "assign", needs = { "blessings" }, desc = "Blessings window (every paladin and class)",
          run = function() ns.BlessAssign.Toggle() end },
        { cmd = "ready", needs = { "readycheck" }, desc = "Ready check window with the last check (food, flask, buffs, enchants, durability)",
          run = function() ns.ReadyCheck.Open() end, aliases = { "rc", "readycheck" } },
        { cmd = "auras", needs = { "auras" }, desc = "Guild auras: what the officers share for ForeverAuras",
          run = function() ns.Window.Show("auras") end, aliases = { "guildauras", "wa" } },
        { cmd = "analysis", needs = { "analysis" }, desc = "Raid analysis page (officers and the raid lead): every pull at a glance",
          run = function() ns.Analysis.Toggle() end, aliases = { "ra", "pulls" } },
    } },
    { key = "cd", title = "Cooldowns", module = "cooldowns", commands = {
        { cmd = "cd", desc = "Cooldown setup", run = function() ns.Window.Show("cooldowns") end,
          aliases = { "cooldowns" } },
        { cmd = "cd preview", desc = "Preview bars on / off (to style them)",
          run = function() ns.Cooldowns.SetPreview(not ns.Cooldowns.IsPreview()) end },
        { cmd = "cd test", desc = "Test bars for 2 minutes", run = function() ns.Cooldowns.Test() end },
        { cmd = "cd lock", needs = { "achievements", "blessings", "community", "cooldowns", "council", "features", "notifylog", "professions", "qol", "quickbar", "readycheck", "stats", "tooltips" }, desc = "Lock / unlock the bars",
          run = function()
              local s = cdSettings()
              s.locked = not s.locked
              ns.CooldownBars.Layout()
              ns.Print(s.locked and L.CD_NOW_LOCKED or L.CD_NOW_UNLOCKED)
          end },
        { cmd = "cd toggle", needs = { "achievements", "blessings", "community", "cooldowns", "council", "features", "notifylog", "professions", "qol", "quickbar", "readycheck", "stats", "tooltips" }, desc = "Cooldown bars on / off",
          run = function()
              local s = cdSettings()
              s.enabled = not s.enabled
              ns.CooldownBars.Layout()
          end },
    } },
    { key = "crafts", title = "Professions & crafting", module = "professions", commands = {
        { cmd = "professions", desc = "Professions page (guild crafting, my professions, shopping list, cooldowns)",
          run = function() ns.Window.Show("professions") end, aliases = { "prof", "crafts" } },
        { cmd = "craft", needs = { "professions" }, args = "<recipe or item>",
          desc = "Search the guild crafting list",
          run = function(rest) showCraftSearch(rest) end, aliases = { "search" } },
        { cmd = "post", needs = { "professions" }, desc = "Posts the last \"!lg\" answer from your chat window to guild chat (also: [Post] in the line)",
          run = function() ns.CraftQuery.PostAnswer() end },
        { cmd = "who", needs = { "professions" }, args = "<recipe or item>",
          desc = "Who can craft it? Answer only for you in chat",
          run = function(rest)
              if (rest or "") == "" then ns.Print("Usage: /lg who <recipe>"); return end
              ns.Print(ns.CraftQuery.Reply(rest))
          end },
        { cmd = "price", needs = { "professions" }, args = "<recipe or item>",
          desc = "Material cost of a recipe – answer only for you in chat (like !lg price)",
          run = function(rest)
              if (rest or "") == "" then ns.Print("Usage: /lg price <recipe>"); return end
              ns.Print(ns.CraftQuery.Reply("price " .. rest))
          end, aliases = { "cost" } },
        { cmd = "shop", needs = { "professions" }, desc = "Your shopping list (Professions › Shopping list)",
          run = function() ns.Window.Show("professions"); ns.Professions.ShowTab("shop") end, aliases = { "shopping", "cart" } },
        { cmd = "shop clear", needs = { "professions" }, desc = "Empties your shopping list (and the Auctionator list)",
          run = function() ns.Shopping.Clear() end },
    } },
    { key = "community", title = "Community", module = "community", commands = {
        { cmd = "community", desc = "Boards, pin wall and history",
          run = function() ns.Window.Show("community") end },
        { cmd = "awards", needs = { "community" }, desc = "Tonight's awards of the last raid night (post them to the guild with the button on the community page)",
          run = function()
              local R = ns.CommunityRaid
              if not R.ShowRecap(R.LastNight(7)) then ns.Print(ns.L.AWARDS_NONE) end
          end },
    } },
    { key = "test", title = "Test everything (alone, nothing is sent)", runnable = true, commands = {
        { cmd = "test", desc = "Notification, feed, pepega death and fail-pull vote one after another",
          run = function() ns.Test.All() end },
        { cmd = "test list", desc = "Lists every test command in the chat (also: /lg tests – the test suite page)",
          run = function(rest) ns.TestListAll = (rest or ""):lower() == "all"; ns.PrintTests(); ns.TestListAll = nil end, suite = false },
        { cmd = "test mispull", needs = { "community", "readycheck" }, desc = "How a mispull report looks", run = function() ns.Test.Mispull() end },
        { cmd = "test debuffs", needs = { "qol" }, desc = "Lists what the game tells about your target's debuffs (hidden values, which icon they light)",
          run = function() ns.QoLDebuffs.Diag() end },
        { cmd = "test items", needs = { "qol" }, desc = "Item manager: equipped trinkets, their spell, the learned effect and your buffs (when the effect time does not show)",
          run = function() if ns.QoLItems then ns.QoLItems.Report() end end },
        { cmd = "test auraimport", needs = { "auras" }, desc = "Guild auras: sends a small aura to yourself and imports it for real in ForeverAuras, then a second version",
          run = function() ns.Auras.ImportTest() end },
        { cmd = "test guildauras", needs = { "auras" }, desc = "Guild auras with a sample list (only on your screen, nothing sent or imported)",
          toggle = true, active = function() return ns.Auras.testing == true end, stop = function() ns.Auras.EndTest() end,
          run = function() ns.Auras.Test() end },
        { cmd = "test qol", desc = "Righteous Fury warning, debuffs on the target, the lava bar, healer mana and time to kill with sample content (20 s)",
          toggle = true, duration = 20,
          active = function() local Q = ns.QoLKit; return Q.PreviewOn("rf") or Q.PreviewOn("debuffs") or Q.PreviewOn("lava") end,
          stop = function() for _, k in ipairs({ "rf", "debuffs", "lava", "mana", "ttk" }) do ns.QoLKit.SetPreview(k, false) end end,
          run = function() for _, k in ipairs({ "rf", "debuffs", "lava", "mana", "ttk" }) do ns.QoLKit.SetPreview(k, true) end end },
        { cmd = "test death", needs = { "community", "readycheck" }, desc = "How a pepega death looks", run = function() ns.Test.Death() end },
        { cmd = "test consum", needs = { "community", "readycheck" }, desc = "Scans your own flask, elixirs and food like at a ready check",
          run = function() ns.Test.Consumables() end },
        { cmd = "test analysis", needs = { "analysis" }, desc = "Raid analysis with a sample raid night (only on your screen, nothing saved)",
          run = function() ns.Analysis.Test() end },
        { cmd = "test board", needs = { "analysis" }, desc = "Not-ready board of the ready check with the cooldown preview",
          run = function() ns.Analysis.TestBoard() end },
        { cmd = "test ready", needs = { "readycheck" }, important = true, brief = "Ready check window: sample players answer, buffs and gear checked", desc = "Ready check window with sample players answering for 20 s (nothing sent)",
          run = function() ns.ReadyCheck.Test() end, area = "raidnight",
          toggle = true, active = function() return ns.ReadyCheck.TestActive() end, stop = function() ns.ReadyCheck.StopTest() end, duration = 30 },
        { cmd = "test lc", needs = { "community", "council" }, important = true, brief = "Loot council flow: popup, votes and award with test raiders", desc = "Loot council session with test raiders", run = function() ns.Test.Council() end,
          toggle = true, active = function() return ns.Test.CouncilActive() end, stop = function() ns.Council.End() end },
        { cmd = "test cd", needs = { "community", "council" }, important = true, brief = "Cooldown displays fill with test players and running timers", desc = "Cooldown bars with test players (2 min)", run = function() ns.Test.Cooldowns() end,
          toggle = true, active = function() return ns.Cooldowns.IsPreview() end, stop = function() ns.Cooldowns.SetPreview(false) end, duration = 120 },
        { cmd = "test cdkicks", needs = { "cooldowns" }, desc = "Interrupts at five sample party frames – ready bright, on cooldown dark with seconds (30 s)",
          run = function() ns.CooldownBars.TestPartyInterrupts(30) end,
          toggle = true, active = function() return ns.CooldownBars.PartyTestActive() end, stop = function() ns.CooldownBars.StopPartyTest() end, duration = 30 },
        { cmd = "test cdfade", needs = { "cooldowns" }, desc = "Cooldowns while addon messages are blocked: test players fade, timers keep counting (20 s)",
          run = function() ns.CooldownBars.TestFade(20) end,
          toggle = true, active = function() return ns.CooldownBars.FadeTestActive() end, stop = function() ns.CooldownBars.StopFadeTest() end, duration = 20 },
        { cmd = "test cdinfo", needs = { "cooldowns" }, important = true, brief = "Prints what the tracker knows about each group member", desc = "What the cooldown tracker knows about each group member and why each display shows what it shows",
          run = function() ns.CooldownBars.Report() end },
        { cmd = "test talents", desc = "What the game's talent and cooldown APIs return for your character (talent spell ids, ranks, base cooldowns) – raw, in a window to copy; nothing is changed or sent",
          run = function() ns.TalentReport.Show() end },
        { cmd = "test meter", desc = "What the game's own damage meter tells the addon (damage, healing, interrupts, dispels, avoidable damage): start it, hit a training dummy or a few mobs, type it again – the report opens in a window to copy",
          run = function() if ns.MeterTest.Active() then ns.MeterTest.Stop() else ns.MeterTest.Start() end end, suite = false,
          toggle = true, active = function() return ns.MeterTest.Active() end, stop = function() ns.MeterTest.Stop() end },
        { cmd = "test spellids", desc = "Searches the game's spell data for the WoW: Forever ids of the tracked cooldowns and reminders (a few seconds); the list opens in a window to copy",
          run = function() if not ns.SpellScan.Start() then ns.Print(ns.L.SPELLSCAN_BUSY) end end },
        { cmd = "test shots", args = "[pages|popups|all|lc|page] [small|mid]", desc = "Takes a screenshot of every page (or popup, or a module set like lc = the whole loot council) with a layout check (cut off, overlapping, outside), optionally with the window at its smallest or a middle size, and records the pixel geometry for checking the look (saved with the next /reload)",
          run = function(rest) ns.Shoot.Run(rest) end, suite = false },
        { cmd = "test raidcheck", desc = "Before a raid: opens every page, popup and window of the loot council and the BiS Manager in three window sizes and checks each – cut off, overlapping, outside the window, cannot scroll, slow to open; about 3–4 minutes, then Debug › Copy › shots for the report",
          run = function() ns.Shoot.Run("raid") end, suite = false },
        { cmd = "test rf", needs = { "qol" }, desc = "Records for 10 minutes what the game still tells about the paladins' Righteous Fury in and out of fights (switch it off in a fight while it runs); run it again for the report (nothing is sent)",
          run = function() ns.RF.ToggleProbe() end, suite = false,
          toggle = true, active = function() return ns.RF.ProbeActive() end, stop = function() ns.RF.StopProbe() end },
        { cmd = "test cdtemplates", needs = { "cooldowns" }, desc = "The template picker for new cooldown displays (picking one creates it)",
          run = function() ns.CooldownsPage.ShowTemplates() end, suite = false },
        { cmd = "test craft", needs = { "professions" }, args = "[recipe]", desc = "The answer to a guild chat craft question, only for you",
          run = function(rest) ns.Test.Craft(rest) end },
        { cmd = "test stats", needs = { "stats" }, desc = "Reads your life statistics now and opens them", run = function() ns.Test.Life() end },
        { cmd = "test blesslive", needs = { "blessings" }, desc = "Blessing bar: shows whether the live status strip (drawn by the game, also in combat) is available and active",
          run = function() if ns.BlessNative then ns.Print(ns.BlessNative.Report()) end end },
        { cmd = "test blessspells", needs = { "blessings" }, desc = "Blessings: which normal and greater blessings you know (by id or by name) and which spell ids were learned from buffs",
          run = function() ns.Blessings.SpellReport() end },
        { cmd = "test blessoverview", needs = { "blessings" }, args = "[off]", desc = "Blessing button / read-only bar for raid leaders (no paladin needed) with made-up paladins and raiders (2 min, nothing is sent)",
          run = function(rest) ns.BlessOverview.Test((rest or ""):lower():find("off") ~= nil) end,
          toggle = true, active = function() return ns.BlessOverview.testing ~= nil end, stop = function() ns.BlessOverview.Test(true) end, duration = 120 },
        { cmd = "test blessoath", needs = { "blessings" }, desc ="Blessing bar: whether you know Oath of Light (by id or by name), on whom the button casts it and whether he has it",
          run = function() ns.BlessingsBar.OathReport() end },
        { cmd = "test blessflyout", needs = { "blessings" }, desc = "Blessings quick window with made-up raiders: the warrior cell of another paladin unfolds its players (wheel = his single, Shift + wheel on a cell = whole row)",
          run = function()
              local B = ns.Blessings
              B.Test(); ns.BlessAssign.Show()
              for _, r in ipairs(ns.BlessAssign.rows or {}) do
                  for _, c in ipairs(r.cells or {}) do
                      if c.class == "WARRIOR" and c.p and not c.p.me and c:IsShown() then ns.BlessPlayers.ShowFly(c); return end
                  end
              end
          end },
        { cmd = "test blesssmart", needs = { "blessings" }, desc = "Blessings: smart assign on the made-up raid (one paladin without the addon) – prints what every paladin gives and the whisper to the guest (3 min, nothing is sent or cast)",
          run = function()
              local B = ns.Blessings
              B.Test(); B.Suggest(); B.Announce()
          end },
        { cmd = "test blessprio", needs = { "blessings" }, desc = "Blessings: an offer of smart assign priorities from a made-up paladin (accept or decline – nothing is sent)",
          run = function() ns.BlessPrios.Test() end },
        { cmd = "test blesscompact", needs = { "blessings" }, desc = "Blessing bar: switches between the full and the compact view (with made-up raiders, 3 min)",
          run = function()
              local B = ns.Blessings
              if not B.test then B.Test() end
              local o = B.Settings(); o.compact = not o.compact
              ns.BlessingsBar.Update()
          end },
        { cmd = "test blessspec", needs = { "blessings" }, desc = "Blessings: what every group member plays (talents, group role or class), which blessings he wants and what you give him",
          run = function() ns.Blessings.SpecReport() end },
        { cmd = "test blesswindow", needs = { "blessings" }, desc = "Blessings window with made-up paladins and raiders (3 min, nothing is sent or cast)",
          run = function() ns.Blessings.Test(); ns.BlessAssign.Show() end },
        { cmd = "test blesspick", needs = { "blessings" }, desc = "Blessings: the single blessing picker (every paladin's blessings as icons) for a made-up warrior, with the quick window (3 min, nothing is sent or cast)",
          run = function()
              local B = ns.Blessings
              B.Test(); ns.BlessAssign.Show()
              local key = B.unitKey["lgtest-warrior-1"]
              if key and _G.LiebeGruesseBlessAssign then ns.BlessPlayers.Picker(_G.LiebeGruesseBlessAssign, key) end
          end },
        { cmd = "test blessjoin", needs = { "blessings" }, desc = "Blessings: a mage and a priest join the made-up raid – the classes you do not bless yet get a blessing from you (3 min, nothing is sent or cast)",
          run = function()
              local B = ns.Blessings
              B.Test()
              local me = B.Me()
              if me and me.set then me.set.MAGE, me.set.PRIEST = nil, nil end
              if not B.FillNew({ MAGE = true, PRIEST = true }) then ns.Print(ns.L.BLESS_NEW_NONE) end
              if ns.BlessingsBar then ns.BlessingsBar.Update() end
          end },
        { cmd = "test bless", needs = { "blessings" }, important = true, brief = "Blessings page and bar with sample paladins and raiders", args = "[off]", desc = "Blessings page and bar with made-up paladins and raiders (3 min, nothing is sent or cast)",
          run = function(rest) if (rest or ""):lower():find("off") then ns.Blessings.StopTest() else ns.Blessings.Test() end end,
          toggle = true, active = function() return ns.Blessings.test ~= nil end, stop = function() ns.Blessings.StopTest() end, duration = 180 },
        { cmd = "test changelog", desc = "The \"what's new\" window with the last versions",
          run = function() ns.WhatsNew.Test() end },
        { cmd = "test tooltip", needs = { "tooltips" }, desc = "Your player tooltip lines at the mouse cursor (8 s)",
          run = function() ns.Tooltips.Test() end },
        { cmd = "test armory", desc = "Prints the raw talent and stat values of your character (armory check)",
          run = function() ns.Test.Armory() end },
        { cmd = "test update", important = true, brief = "Update notice: toast, sidebar chip and Versions card", args = "[off]", desc = "How the update notice looks: toast, sidebar chip, Versions card (2 min, nothing sent)",
          run = function(rest) ns.Versions.Test((rest or ""):lower():find("off") ~= nil) end,
          toggle = true, active = function() return ns.Versions.test ~= nil end, stop = function() ns.Versions.Test(true) end, duration = 120 },
        { cmd = "test guide", desc = "Checks every guide entry (page, test, commands) and opens the guide",
          run = function() ns.Guide.Test() end },
        { cmd = "test perf", important = true, brief = "Memory, frames and animations right now – run twice, compare", desc = "What the addon holds right now: memory, frames, running animations, theme registry, notifications – run it twice and compare what grows",
          run = function() ns.Perf.Report() end },
        { cmd = "test model", desc = "Race, gender and model mode of the member open in the armory",
          run = function() ns.Armory.ModelReport() end },
        { cmd = "test modelkeep", args = "[show]", desc = "Armory model check: loads your target into a hidden model; \"show\" later (player out of sight) shows whether the game keeps the look",
          run = function(rest) ns.Armory.ModelKeepTest(rest) end },
        { cmd = "test modeldisplay", desc = "Armory model check: your target drawn by the game next to a copy made only from its display id (can a look be stored?)",
          run = function() ns.Armory.DisplayTest() end, suite = false },
        { cmd = "test weapon", desc = "Prints the temporary weapon enchants (stone, oil): their ID and the line of the weapon's tooltip – for oils the addon does not know yet",
          run = function()
              local mh, _, _, mhId, oh, _, _, ohId = ns.Call(GetWeaponEnchantInfo)
              ns.Print(("main hand: %s  id %s · off hand: %s  id %s"):format(tostring(mh), tostring(mhId), tostring(oh), tostring(ohId)))
              local tip = CreateFrame("GameTooltip", "LGWeaponScan", nil, "GameTooltipTemplate")
              for _, slot in ipairs({ 16, 17 }) do
                  tip:SetOwner(UIParent, "ANCHOR_NONE"); tip:ClearLines()
                  if tip:SetInventoryItem("player", slot) then
                      for k = 2, tip:NumLines() do
                          local fs = _G["LGWeaponScanTextLeft" .. k]
                          local t = fs and fs:GetText()
                          if t and t:find("%(%d+ [mMsS]") then ns.Print(("slot %d: %s"):format(slot, t)) end
                      end
                  end
              end
              tip:Hide()
          end },
        { cmd = "test compare", desc = "Opens the armory compare: first guild member with gear vs. you",
          run = function() ns.Test.Compare() end },
        { cmd = "test search", args = "[text]", desc = "Opens the search with a sample text (default: \"blessing\")",
          run = function(rest) ns.Window.OpenSearch((rest or "") ~= "" and rest or "blessing") end },
        { cmd = "test chat", args = "[reset]", desc = "Why automatic chat lines (craft answers, greetings) may be blocked – combat, restrictions, last block (nothing is sent); reset: answer \"!lg\" again",
          run = function(rest)
              if (rest or ""):find("reset") then ns.blockedAt = nil end
              ns.ChatReport()
          end },
        { cmd = "test offline", desc = "Players skipped for addon whispers because they are offline (no \"No player named\" lines)",
          run = function() ns.Comm.OfflineReport() end },
        { cmd = "test role", needs = { "qol" }, desc = "Why your group role is (not) set automatically (nothing is changed)",
          run = function() ns.QoL.Test() end },
        { cmd = "test font", desc = "Shows which font files load (font weight check)",
          run = function() ns.Theme.FontReport() end },
        { cmd = "test motion", desc = "Opens the motion setting with its live preview and prints the preset in use",
          run = function() ns.UI.Motion.Report() end },
        { cmd = "test eui", desc = "UI addon theme: detection, accent source and colour, tooltip skin (nothing is changed)",
          run = function() ns.Theme.EUIReport() end },
        { cmd = "test toast", important = true, brief = "One notification pops up", desc = "A notification", run = function() ns.Test.Toast() end },
        { cmd = "test notify", important = true, brief = "Every kind of notification as it looks on screen", args = "[lvl|loot|boss|prof|first|join|samples|all|group|chat|<type>]",
          desc = "Milestone notifications (level, epic loot, new member); samples = level up, Artisan, guild first in their looks, all = one of every type, group = similar ones merged, chat = every chat line format sample",
          run = function(rest) ns.Notify.Test(rest ~= "" and rest or nil) end },
        { cmd = "test stack", desc = "Notifications & quick actions: prints the shared spot's layout and shows samples of both stacks there",
          run = function() ns.Notify.TestStack() end },
        { cmd = "test admin", desc = "Guild admin: your role, officer ranks, craft prefix and council setup this client knows (nothing sent)",
          run = function() ns.Admin.Test() end },
        { cmd = "test announce", args = "[text]", desc = "How an officer announcement looks (only for you, nothing sent)",
          run = function(rest) ns.Notify.TestAnnounce(rest) end },
        { cmd = "test quick", needs = { "quickbar" }, important = true, brief = "Quick actions with sample questions and suggestions", args = "[off|samples|guild|whisper|answer|picks|greet]",
          desc = "Sample lines in the quick actions bar (a click only prints, nothing is sent); samples = one of every kind that is on, <kind> = that kind with its own time, sound and click",
          run = function(rest)
              rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
              if rest:find("off") then ns.QuickBar.Clear()
              elseif rest == "samples" then ns.QuickBar.ShowSamples()
              elseif ns.QuickBar.KindDef(rest) then ns.QuickBar.ShowSamples(rest)
              else ns.QuickBar.Test() end
          end,
          toggle = true, active = function() return ns.Test.QuickActive() end, stop = function() ns.QuickBar.Clear() end, duration = 120 },
        { cmd = "test quicklayout", needs = { "quickbar" }, desc = "Four sample lines in the quick actions bar's current look, plus its direction, style and what it shows",
          run = function() ns.QuickBar.TestLayout() end },
        { cmd = "test quickkinds", needs = { "quickbar" }, desc = "Quick actions: prints every kind of line with its settings (on, time, sound, click, suggestions at most)",
          run = function() ns.QuickBar.TestKinds() end },
        { cmd = "test quickcombat", needs = { "quickbar" }, desc = "Quick actions: pretends a fight for 8 seconds (with \"Show in combat\" off the bar hides)",
          run = function() ns.QuickBar.TestCombat() end },
        { cmd = "test messages", desc = "Every message text with sample values (only for you)",
          run = function() ns.Messages.Test() end },
        { cmd = "test feed", needs = { "feed" }, desc = "A guild feed notification", run = function() ns.Test.Feed() end },
        { cmd = "test feeddel", needs = { "feed" }, desc = "Adds a sample feed entry (only for you) to try deleting it (officers)",
          run = function() ns.Test.FeedDelete() end },
        { cmd = "test shopping", needs = { "professions" }, args = "[recipe]", desc = "Shopping list for a known recipe as text (nothing goes to Auctionator or TSM)",
          run = function(rest) ns.Shopping.Test(rest) end },
        { cmd = "test price", needs = { "professions" }, args = "<item>", desc = "The \"!lg price\" answer, only for you (nothing sent)",
          run = function(rest) ns.CraftQuery.TestPrice(rest) end },
        { cmd = "test setup", important = true, brief = "Setup assistant opens with every step", desc = "The setup assistant with every row open (buttons do nothing)",
          run = function() ns.Setup.Show(true) end },
        { cmd = "test lchistory", needs = { "council" }, args = "[off]", desc = "Sample loot history of two raid evenings (only for you, not stored) – try the evening filter and deleting",
          run = function(rest) ns.Council.TestHistory((rest or ""):lower():find("off") ~= nil) end,
          toggle = true, active = function() return #ns.Council.testHistory > 0 end, stop = function() ns.Council.TestHistory(true) end },
        { cmd = "test assign", needs = { "council" }, desc = "Loot master list with sample raiders – a click only says who would get the item, nothing is given",
          run = function() ns.CouncilAssign.Test() end, area = "council" },
        { cmd = "test handover", needs = { "council" }, args = "[off]", desc = "Trade hand-over list with sample awards (2 min) – \"Add to trade\" only names the bag slot, nothing is traded",
          run = function(rest) ns.CouncilTrade.Test((rest or ""):lower():find("off") ~= nil) end, area = "council",
          toggle = true, active = function() return ns.CouncilTrade.TestActive() end, stop = function() ns.CouncilTrade.Test(true) end, duration = 120 },
        { cmd = "test loadscreen", needs = { "council" }, args = "[raid]", desc = "Loot tab raid strip: which loading screen picture the game has for a raid (default: the raid you are in, else Onyxia's Lair)",
          run = function(rest)
              local zone = (rest and rest ~= "" and rest) or (IsInInstance() and GetInstanceInfo()) or "Onyxia's Lair"
              local tex = UIParent:CreateTexture()
              for _, n in ipairs(ns.Council.LoadScreenCandidates(zone)) do
                  local ok, set = pcall(tex.SetTexture, tex, "Interface\\Glues\\LoadingScreens\\" .. n)
                  ns.Print(("%s: set=%s id=%s"):format(n, tostring(ok and set), tostring(tex.GetTextureFileID and tex:GetTextureFileID())))
              end
              tex:Hide()
          end },
        { cmd = "test lcsession", needs = { "council" }, important = true, brief = "Session view and loot master list with sample loot", desc = "Test session with sample raiders, shown in the Session view of the Loot Council page and the loot master list",
          run = function() ns.Council.Test(); ns.Window.Show("council"); if ns.CouncilPage then ns.CouncilPage.ShowView("session") end end,
          area = "council" },
        { cmd = "test profsync", needs = { "professions" }, desc = "The profession sync hint window and chat lines with sample professions (nothing stored)",
          run = function() ns.ProfSync.Test() end },
        { cmd = "test boards", needs = { "community" }, desc = "Sample entries on all community leaderboards and the quote of the week (2 min, nothing stored or sent)",
          run = function() ns.CommunityFun.Test() end,
          toggle = true, active = function() return ns.Test.BoardsActive() end, stop = function() ns.Test.StopBoards() end, duration = 120 },
        { cmd = "test badge", needs = { "achievements" }, desc = "The notification for a new achievement (nothing stored)", run = function() ns.Badges.Test() end,
          area = "achievements" },
        { cmd = "test raidnight", needs = { "community" }, desc = "Raid night boards: raid instance, guild raid, recorder, potions known, last night's awards (nothing sent)",
          run = function() ns.CommunityRaid.Report() end, area = "community" },
        { cmd = "test awards", needs = { "community" }, desc = "Tonight's awards with sample winners (only for you, nothing stored or sent)",
          run = function() ns.Test.Awards() end, area = "community",
          toggle = true, active = function() return ns.Test.BoardsActive() end, stop = function() ns.Test.StopBoards() end, duration = 120 },
        { cmd = "test bug", desc = "A sample error of this addon: the report button and dialog (nothing sent or stored)",
          run = function() ns.Bugs.Test() end, area = "bugs" },
        { cmd = "test bugs", important = true, brief = "Bug reporter: known errors, queue, officers online", desc = "Bug reports: errors known, queue, officers online, error hook (nothing sent)",
          run = function() ns.Bugs.Report() end, area = "bugs" },
        { cmd = "test buginbox", desc = "Officers: two sample reports in the bug inbox (removed after 2 min)",
          run = function() ns.BugInbox.Test() end, area = "bugs",
          toggle = true, active = function() return ns.BugInbox.HasTest() end, stop = function() ns.BugInbox.ClearTest() end, duration = 120 },
        { cmd = "test idea", needs = { "features" }, desc = "The feature request dialog in test mode (nothing sent or stored)",
          run = function() ns.Features.Test() end, area = "features" },
        { cmd = "test ideas", needs = { "features" }, desc = "Feature requests: sent, queue, officers online, inbox (nothing sent)",
          run = function() ns.Features.Report() end, area = "features" },
        { cmd = "test ideatoast", needs = { "features" }, desc = "The form as it opens by itself once (test draft, nothing sent, the flag stays)",
          run = function() ns.Features.TestAnnounce() end, area = "features" },
        { cmd = "test ideainbox", needs = { "features" }, desc = "Officers: three sample requests in the feature inbox (removed after 2 min)",
          run = function() ns.FeatureInbox.Test() end, area = "features",
          toggle = true, active = function() return ns.FeatureInbox.HasTest() end, stop = function() ns.FeatureInbox.ClearTest() end, duration = 120 },
        { cmd = "test nudge", desc = "The update reminder an officer can send (only for you, nothing sent)",
          run = function() ns.Versions.ShowNudge(ns.Test.NextVersion(), ns.Names.Me(), true) end, area = "versions" },
        { cmd = "test notifylog", needs = { "notifylog" }, desc = "Three sample notifications and the notification history (marked as test)",
          run = function() ns.NotifyLog.Test() end, area = "notify" },
        { cmd = "test greet", needs = { "quickbar" }, desc = "Lists the login greetings and shows a sample greeting line in the quick actions bar (a click only prints, nothing sent)",
          run = function() ns.Greet.Test() end },
        { cmd = "test trade", needs = { "community", "council" }, important = true, brief = "Trade timers on sample items", args = "[raw]", desc = "Trade expiration timers with sample items (1 min); raw: prints the tooltip lines of your bags",
          run = function(rest) if (rest or ""):lower():find("raw") then ns.TradeTimers.Debug() else ns.Test.Trade() end end,
          toggle = true, active = function() return ns.Test.TradeActive() end, stop = function() ns.Test.StopTrade() end, duration = 60 },
        { cmd = "test security", needs = { "council", "feed" }, desc = "Runs forged feed and loot history messages through the checks (nothing stored or sent)",
          run = function() ns.Test.Security() end },
        { cmd = "test bar", needs = { "community", "council" }, desc = "Shows the loot master list with sample items (2 min)", run = function() ns.Test.Bar() end,
          toggle = true, active = function() return ns.Test.BarActive() end, stop = function() ns.Test.StopBar() end, duration = 120 },
        { cmd = "test move", needs = { "community", "council" }, important = true, brief = "Unlock mode: every element can be moved", desc = "Unlock mode for all elements (like \"Move elements\" at the top)", run = function() ns.Test.Unlock() end,
          toggle = true, active = function() return ns.Movers.active end, stop = function() ns.Test.Lock() end },
    } },
    { key = "chat", title = "Chat commands (also without addon)", chat = true, commands = {
        { cmd = "!lg", args = "<recipe or item link>",
          desc = "In guild chat or as a whisper: exactly one addon user answers who can craft it" },
        { cmd = "!lg price", args = "<recipe or item link>",
          desc = "The same with the material cost (also \"cost\" or \"mats\", in front or at the end)" },
        { cmd = "!lc", desc = "Whisper to the loot master: shows the answer buttons" },
        { cmd = "!lc", args = "<item no.> <button>",
          desc = "Answer for raiders without addon, e.g. \"!lc 1 need\" or \"!lc 2 2\"" },
    } },
}
-- "/lg help" shows only the few commands a player needs; in the help and the
-- search they read like this ("/lg blessings", "/lg rc"). Every other command
-- keeps working and is listed in "/lg help <area>" and on the help page.
local MAIN = { "", "help", "find", "lc", "bis", "bless", "ready", "cd", "roster", "professions", "community", "config", "guide", "bug", "idea" }
local SAY = { bless = "blessings", ready = "rc" }
-- diagnostics and test tools: their own group, shown to officers and in the
-- development build only (they still run for everyone who types them)
local DEV = { ["perf"] = true, ["perf bar"] = true, ["perf fight"] = true, ["perf mem"] = true, ["perf last"] = true,
    ["dvd test"] = true, ["itembuff"] = true, ["tests"] = true, ["ver"] = true, ["cd preview"] = true, ["cd test"] = true, ["lc test"] = true }
do
    local devG = { key = "dev", title = "Diagnostics & tools", dev = true, commands = {} }
    local byKey = {}
    for _, g in ipairs(GROUPS) do
        byKey[g.key] = g
        if not g.chat and g.key ~= "test" then
            for i = #g.commands, 1, -1 do
                local c = g.commands[i]
                if DEV[c.cmd] or c.cmd:find("^debug") then
                    table.remove(g.commands, i)
                    table.insert(devG.commands, 1, c)
                    c.dev = nil
                end
            end
        end
    end
    for i, g in ipairs(GROUPS) do
        if g.key == "test" then table.insert(GROUPS, i, devG); break end
    end
    ns.MainCommands = {}
    for _, g in ipairs(GROUPS) do
        for _, c in ipairs(g.commands) do
            if SAY[c.cmd] then c.say = SAY[c.cmd] end
            for k, name in ipairs(MAIN) do
                if c.cmd == name and not g.chat then c.main = k; ns.MainCommands[#ns.MainCommands + 1] = c end
            end
        end
    end
    table.sort(ns.MainCommands, function(a, b) return a.main < b.main end)
end
-- the diagnostics group is for officers and the development build
function ns.DevGroupShown() return ns.devBuild == true or (ns.CanTest and ns.CanTest()) or false end

ns.Commands = GROUPS

-- a command needs the module folders in its `needs`: those of folders that are not
-- loaded are left out at login (chat help, help page, test suite, search)
function ns.CommandAvailable(c)
    for _, key in ipairs(c.needs or {}) do
        -- (the debug module exists only in the development build)
        if key == "debug" and not ns.devBuild then return false end
        if not ns.Database.ModuleLoaded(key) then return false end
    end
    return true
end
ns.On("PLAYER_LOGIN", function()
    for _, g in ipairs(GROUPS) do
        for i = #(g.commands or {}), 1, -1 do
            local c = g.commands[i]
            if c.parts then
                for j = #c.parts, 1, -1 do
                    if not ns.CommandAvailable(c.parts[j]) then table.remove(c.parts, j) end
                end
            end
            if not ns.CommandAvailable(c) or (c.parts and #c.parts == 0) then table.remove(g.commands, i) end
        end
    end
end)

-- The test module (test suite page and every /lg test command) is only for the
-- guild master and officers.
function ns.CanTest()
    return IsInGuild() and ns.Guild and ns.Guild.IsOfficer(ns.Names.Me()) == true or false
end
local function testsLocked()
    if ns.CanTest() then return false end
    ns.Print(L.TESTS_OFFICERS_ONLY)
    return true
end

-- One test per module: "/lg test blessings" opens the page and shows everything
-- of it on screen with sample content. Only these are listed (help, test list,
-- test suite page); the detailed tests below stay for debugging (typed by hand).
local MODULE_TESTS = {
    { key = "blessings", title = "Blessings", page = "blessings", runs = { "test bless", "test blessoverview" },
      desc = "Blessings page, blessing bar and the raid leader overview with made-up paladins and raiders" },
    { key = "cooldowns", title = "Cooldowns", page = "cooldowns", runs = { "test cd", "test cdkicks" },
      desc = "Every cooldown display with test players and running timers, interrupts at sample party frames" },
    { key = "council", title = "Loot Council", page = "council", runs = { "test lcsession" },
      desc = "Loot council session with sample raiders: session view, answers and the loot master list" },
    { key = "readycheck", title = "Ready check", page = "readycheck", runs = { "test ready" },
      desc = "Ready check window with sample players answering (20 s)" },
    { key = "analysis", title = "Raid analysis", page = "analysis", runs = { "test analysis", "test board" },
      desc = "Raid analysis with a sample raid night and the not-ready board of the ready check" },
    { key = "guildauras", title = "Guild auras", page = "auras", runs = { "test guildauras" },
      desc = "Guild auras with a sample list: get, import, share and remove" },
    { key = "qol", title = "Quality of life", page = "qol", runs = { "test qol" },
      desc = "Righteous Fury warning, debuffs on the target, lava bar, healer mana and time to kill with sample content (20 s)" },
    { key = "notifications", title = "Notifications", page = "notifications", runs = { "test notify", "test quick" },
      desc = "Every kind of notification and the quick actions bar with sample lines" },
    { key = "trade", title = "Trade timers", runs = { "test trade" },
      desc = "Trade timers with sample items (1 min)" },
    { key = "community", title = "Community", page = "community", runs = { "test boards", "test awards" },
      desc = "Community boards and tonight's awards with sample entries" },
    { key = "move", title = "Unlock mode", runs = { "test move" },
      desc = "Unlock mode with every element" },
    { key = "update", title = "Update notice", runs = { "test update" },
      desc = "Update notice: toast, sidebar chip and Versions card" },
}
do
    local testG
    for _, g in ipairs(GROUPS) do if g.key == "test" then testG = g end end
    if testG then
        local byCmd = {}
        for _, c in ipairs(testG.commands) do
            byCmd[c.cmd] = c
            -- the detailed tests: typed by hand only
            if c.cmd ~= "test list" then c.dev = true; c.suite = false; c.important = nil end
        end
        local list = {}
        for _, m in ipairs(MODULE_TESTS) do
            local own = byCmd["test " .. m.key]
            local c
            if own and #m.runs == 1 and m.runs[1] == own.cmd then
                -- the single test already is the module test (keeps its switch and "off")
                c = own
                for i, x in ipairs(testG.commands) do if x == own then table.remove(testG.commands, i); break end end
                c.dev, c.suite = nil, nil
            else
                c = { cmd = "test " .. m.key, aliases = own and own.aliases or nil }
                if own then
                    for i, x in ipairs(testG.commands) do if x == own then table.remove(testG.commands, i); break end end
                end
                local parts = {}
                for _, cmd in ipairs(m.runs) do if byCmd[cmd] then parts[#parts + 1] = byCmd[cmd] end end
                -- (parts of module folders that are not loaded are dropped at login)
                c.parts = parts
                local function anyToggle() for _, t in ipairs(parts) do if t.toggle then return true end end end
                c.toggle = anyToggle()
                if c.toggle then
                    c.active = function()
                        for _, t in ipairs(parts) do if t.toggle and t.active and ns.Try(t.active) then return true end end
                        return false
                    end
                    c.stop = function() for _, t in ipairs(parts) do if t.toggle and t.stop then ns.Safe(t.stop) end end end
                end
                c.run = function(rest)
                    if (rest or ""):lower() == "off" then
                        if c.stop then c.stop() end
                        return
                    end
                    if m.page and ns.Window and ns.Window.Show then ns.Window.Show(m.page) end
                    for _, t in ipairs(parts) do if t.run then ns.Safe(t.run, "") end end
                end
            end
            c.desc, c.brief, c.title, c.page = m.desc, m.desc, m.title, m.page
            c.moduleTest, c.important = true, true
            list[#list + 1] = c
        end
        for i = #list, 1, -1 do table.insert(testG.commands, 1, list[i]) end
    end
end

-- "/lg test <area> <part>": every detailed test belongs to one area, e.g.
-- "/lg test blessings window" (= the old "/lg test blesswindow", which still
-- works). "/lg test <area> ?" lists the parts; the area alone runs its main test.
-- strip: the old prefix that is left out of the part name
local TEST_AREAS = {
    { key = "blessings", strip = "bless", tests = { "blessoverview", "blesslive", "blessspells", "blessoath", "blessflyout", "blesssmart",
        "blessprio", "blesscompact", "blessspec", "blesswindow", "blesspick", "blessjoin" } },
    { key = "cooldowns", strip = "cd", tests = { "cd", "cdkicks", "cdfade", "cdinfo", "cdtemplates", "talents", "spellids", "auras", "aurareport" } },
    { key = "council", strip = "lc", tests = { "lc", "lchistory", "assign", "bar", "handover", "loadscreen", "security" } },
    { key = "analysis", tests = { "board", "meter" } },
    { key = "qol", tests = { "debuffs", "items", "rf", "weapon" } },
    { key = "notifications", strip = "quick", tests = { "toast", "stack", "messages", "notifylog", "quick", "quicklayout", "quickkinds",
        "quickcombat", "greet", "chat", "offline", "announce" } },
    { key = "community", tests = { "mispull", "consum", "raidnight", "death", "awards", "boards", "badge", "stats" } },
    { key = "gear", title = "Gear & armory", desc = "Armory, character models, comparison, tooltips and the auto role",
      tests = { "armory", "model", "modelkeep", "modeldisplay", "compare", "tooltip", "role" } },
    { key = "crafts", title = "Professions", desc = "Craft search, shopping list, prices and the profession sync",
      tests = { "craft", "shopping", "price", "profsync" } },
    { key = "guild", title = "Guild", desc = "Guild admin, feed, version nudge, bug reports and feature requests",
      tests = { "admin", "feed", "feeddel", "nudge", "bug", "bugs", "buginbox", "idea", "ideas", "ideatoast", "ideainbox" } },
    { key = "look", title = "Window & look", desc = "Fonts, motion, UI addon theme, search, guide, changelog, setup, screenshots and memory",
      tests = { "font", "motion", "eui", "search", "guide", "changelog", "setup", "shots", "perf" } },
}
do
    local testG
    for _, g in ipairs(GROUPS) do if g.key == "test" then testG = g end end
    if testG then
        local byCmd = {}
        for _, c in ipairs(testG.commands) do byCmd[c.cmd] = c end
        for _, a in ipairs(TEST_AREAS) do
            local area = byCmd["test " .. a.key]
            if not area then
                area = { cmd = "test " .. a.key, title = a.title, desc = a.desc, brief = a.desc, area = true, suite = false }
                table.insert(testG.commands, area)
            end
            area.sub = area.sub or {}
            for _, name in ipairs(a.tests) do
                local t = byCmd["test " .. name]
                if t and t ~= area then
                    local part = (a.strip and name:sub(1, #a.strip) == a.strip and #name > #a.strip) and name:sub(#a.strip + 1) or name
                    if part == a.strip then part = name end
                    area.sub[#area.sub + 1] = { name = part, c = t }
                    area.sub[part] = t
                    t.dev = true
                    t.inArea = area.cmd .. " " .. part
                end
            end
            local own = area.run
            area.run = function(rest)
                local w, r2 = arg1(rest)
                local t = area.sub[(w or ""):lower()]
                if t then return t.run(r2) end
                if w == "?" or w == "list" or not own then
                    ns.Print(ns.Theme.HexColor("accent", "/lg " .. area.cmd) .. "  " .. ns.Theme.HexColor("textDim", "<part>"))
                    for _, s in ipairs(area.sub) do
                        if ns.CommandAvailable(s.c) then print(("  %s – %s"):format(ns.Theme.HexColor("text", s.name), s.c.desc or "")) end
                    end
                    return
                end
                return own(rest)
            end
        end
    end
end

-- every test: afterwards the small "test running" popup checks whether one keeps running
for _, g in ipairs(GROUPS) do
    if g.key == "test" then
        for _, c in ipairs(g.commands) do
            local run = c.run
            if run then
                c.run = function(...)
                    if testsLocked() then return end
                    if ns.DebugOnTest then ns.Safe(ns.DebugOnTest, c, ...) end
                    run(...)
                    if ns.TestPopup then ns.After(0.3, ns.TestPopup.Check) end
                end
            end
        end
    end
end

local byCommand = {}
local function register(c)
    if c.run then
        byCommand[c.cmd] = c
        for _, a in ipairs(c.aliases or {}) do
            local prefix = c.cmd:match("^(%S+)%s") -- aliases of sub commands keep their group word
            byCommand[prefix and (prefix .. " " .. a) or a] = c
        end
    end
end
for _, g in ipairs(GROUPS) do for _, c in ipairs(g.commands) do register(c) end end
byCommand["irs target"] = byCommand["life target"]

function ns.CommandText(c, group)
    if group and group.chat then return c.cmd .. (c.args and (" " .. c.args) or "") end
    local word = c.say or c.cmd
    return "/lg" .. (word ~= "" and (" " .. word) or "") .. (c.args and (" " .. c.args) or "")
end

local function moduleOff(g)
    return g.module and not ns.Database.ModuleOn(g.module)
end

local printGroup
function ns.PrintTests()
    if not ns.CanTest() then ns.Print(L.TESTS_OFFICERS_ONLY); return end
    for _, g in ipairs(GROUPS) do
        if g.key == "test" then
            g.showDev = (ns.TestListAll == true)
            printGroup(g)
            g.showDev = nil
        end
    end
end

function printGroup(g)
    local accent = ns.Theme.HexColor("accent", g.title)
    if moduleOff(g) then accent = accent .. ns.Theme.HexColor("muted", "  (module off)") end
    print(accent)
    for _, c in ipairs(g.commands) do
        if not c.dev or g.showDev then
            print(("  %s – %s"):format(ns.Theme.HexColor("text", ns.CommandText(c, g)), c.desc .. ((c.sub and #c.sub > 0) and ns.Theme.HexColor("muted", "  (" .. #c.sub .. " parts: /lg " .. c.cmd .. " ?)") or "")))
        end
    end
end

local function findGroup(name)
    name = (name or ""):lower()
    local alias = { loot = "lc", council = "lc", cooldown = "cd", cooldowns = "cd", prof = "crafts", professions = "crafts",
        craft = "crafts", guild = "roster", bless = "raid", blessings = "raid", tools = "dev", debug = "dev", perf = "dev" }
    name = alias[name] or name
    for _, g in ipairs(GROUPS) do if g.key == name then return g end end
end

local function groupHidden(g)
    return (g.key == "test" and not ns.CanTest()) or (g.dev and not ns.DevGroupShown())
end
ns.CommandGroupHidden = groupHidden

local function help(rest)
    local which = arg1(rest):lower()
    if which == "all" then
        for _, g in ipairs(GROUPS) do
            if not groupHidden(g) and g.key ~= "test" then printGroup(g) end
        end
        return
    end
    local g = findGroup(which)
    if g and groupHidden(g) then g = nil end
    if g then
        ns.Print("Commands – " .. g.title)
        printGroup(g)
        return
    end
    ns.Print(L.HELP_HEADER)
    for _, c in ipairs(ns.MainCommands) do
        if ns.CommandAvailable(c) then
            print(("  %s – %s"):format(ns.Theme.HexColor("text", ns.CommandText(c)), c.desc))
        end
    end
    local keys = {}
    for i = 1, #GROUPS do
        local x = GROUPS[i]
        if not groupHidden(x) and not x.chat and x.key ~= "test" and x.key ~= "dev" then keys[#keys + 1] = x.key end
    end
    print("  " .. ns.Theme.HexColor("textDim", "More: ") .. ns.Theme.HexColor("text", "/lg help <" .. table.concat(keys, "|") .. ">")
        .. ns.Theme.HexColor("textDim", "  ·  every command: ") .. ns.Theme.HexColor("text", "/lg help all")
        .. (ns.DevGroupShown() and (ns.Theme.HexColor("textDim", "  ·  tools: ") .. ns.Theme.HexColor("text", "/lg help dev") .. ", " .. ns.Theme.HexColor("text", "/lg test list")) or ""))
end
for _, c in ipairs(GROUPS[1].commands) do if c.cmd == "help" then c.run = help; register(c) end end
ns.ShowHelp = help

local function handle(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local first, rest = arg1(msg)
    first = first:lower()
    -- two-word commands ("lc add", "cd test")
    local second, rest2 = arg1(rest)
    local c = byCommand[first .. " " .. second:lower()]
    if c and second ~= "" then ns.Safe(c.run, rest2 or ""); return end
    -- "/lg lc help", "/lg cd ?"
    if (second:lower() == "help" or second == "?") and findGroup(first) then
        help(first); return
    end
    c = byCommand[first]
    if c then ns.Safe(c.run, rest or ""); return end
    ns.Print("Unknown command: " .. msg)
    help()
end
ns.HandleSlash = handle

SLASH_LIEBEGRUESSE1 = "/lg"
SLASH_LIEBEGRUESSE2 = "/liebegruesse"
SlashCmdList.LIEBEGRUESSE = handle
