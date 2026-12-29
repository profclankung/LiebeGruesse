-- Raid analysis page (Raid section, only for officers and the raid lead): the
-- overview, pulls, raid night, timeline, gear and the settings. The key (General › Keys) and
-- the message after a pull open it here in the main window.
local _, ns = ...
local A = ns.Analysis
local UI, L = ns.UI, ns.L

UI.AddPage("analysis", L.PAGE_ANALYSIS, 48, function(root, page)
    local main, tabs = UI.PageWithSettings(root, page, L.AN_TAB_OVERVIEW, function(form)
        local s = form:Section(L.AN_SEC)
        s:Toggle(L.AN_OPT_TOAST, function() return A.Settings().toast end, function(v) A.Settings().toast = v end,
            { tip = L.AN_OPT_TOAST_TIP })
        s:Toggle(L.AN_OPT_BOARD, function() return A.Settings().board end, function(v) A.Settings().board = v end,
            { tip = L.AN_OPT_BOARD_TIP })
        s:Slider(L.AN_OPT_BOARD_MIN, 1, 10, 1, function() return A.Settings().boardMin end, function(v) A.Settings().boardMin = v end,
            { fmt = function(v) return L.AN_MIN:format(v) end, tip = L.AN_OPT_BOARD_MIN_TIP })
        s:Toggle(L.AN_OPT_GEAR, function() return A.Settings().gear end, function(v) A.Settings().gear = v end,
            { tip = L.AN_OPT_GEAR_TIP })
        s:Buttons({
            { L.AN_TEST, function() A.Test() end, width = 120, icon = "sparkles" },
            { L.AN_TEST_BOARD, function() A.TestBoard() end, width = 170, icon = "timer" },
        })
        s:Note(L.AN_NOTE_SCORE)
        s:Note(L.AN_NOTE_HOW)
        -- the weighting of the score: the same for the whole guild, officers change it
        local locked = function() return not A.CanEdit() end
        s = form:Section(L.AN_SEC_WEIGHTS, { locked = locked, lockTip = L.AN_W_LOCKED })
        s:Note(L.AN_W_NOTE)
        local LABEL = { flask = L.AN_COL_FLASK, food = L.AN_COL_FOOD, weapon = L.AN_COL_WEAPON, pots = L.AN_COL_POTS,
            trinkets = L.AN_COL_TRINKETS, cds = L.AN_COL_CDS, death = L.AN_COL_DEATH, enchant = L.AN_ENCHANTS }
        for _, part in ipairs(A.PARTS) do
            s:Slider(LABEL[part], 0, 30, 1, function() return A.Weights()[part] end, function(v) A.SetWeight(part, v) end,
                { fmt = function(v) return v == 0 and L.AN_W_OFF or tostring(v) end })
        end
        s:Slider(L.AN_OPT_POT_MIN, 15, 180, 5, function() return A.PotMin() end, function(v) A.SetPotMin(v) end,
            { fmt = function(v) return L.AN_SEC_FMT:format(v) end, tip = L.AN_OPT_POT_MIN_TIP })
        s:Buttons({ { L.AN_W_RESET, function() A.ResetWeights(); form:Refresh() end, width = 170, icon = "rotate-ccw" } })
        s = form:Section(L.AN_SEC_DATA)
        s:Slider(L.AN_OPT_KEEP, 30, 300, 10, function() return A.Keep() end, function(v) A.SetKeep(v) end,
            { tip = L.AN_OPT_KEEP_TIP })
        s:Note(L.AN_SHARE_NOTE)
        s:Buttons({
            { L.AN_FETCH, function() A.Fetch() end, width = 170, icon = "users", tip = L.AN_FETCH_TIP },
            { L.AN_SHARE_LAST, function() A.ShareNight(A.Sorted()[1]) end, width = 170, icon = "share-2", tip = L.AN_SHARE_TIP },
        })
        s:Buttons({
            { L.AN_CLEAR, function()
                UI.Confirm({ title = L.AN_CLEAR, text = L.AN_CLEAR_ASK, confirmText = L.AN_CLEAR, onConfirm = function()
                    A.EndTest()
                    wipe(A.Pulls())
                    A.selected = nil
                    A.Changed()
                end })
            end, width = 170, icon = "trash-2" },
        })
    end, { { "pulls", L.AN_TAB_PULLS }, { "perf", L.AN_TAB_PERF }, { "night", L.AN_TAB_NIGHT }, { "timeline", L.AN_TAB_TIMELINE }, { "gear", L.AN_TAB_GEAR } })
    local opts = { go = function(tab) tabs.bar:Select(tab == "overview" and "main" or tab) end }
    page.Go = opts.go
    page.views = {}
    for key, build in pairs({ overview = A.OverviewView, pulls = A.PullsView, perf = A.PerformanceView, night = A.NightView,
        timeline = A.TimelineView, gear = A.GearView }) do
        local v = build(tabs.extra[key] or main, opts)
        v:SetAllPoints()
        page.views[key] = v
    end
    -- the raid: in the top row left of the page search, for the views of one raid (not Overview and Settings)
    local pick = A.RaidPicker(root, 280)
    page.raidPick = pick
    pick:SetPoint("TOPRIGHT", root, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), -9)
    -- (a narrow window: the picker takes what the tabs leave)
    local function fitPick()
        local last = tabs.bar.buttons and tabs.bar.buttons[#tabs.bar.buttons]
        local a, b = last and last:GetRight(), pick:GetRight()
        if a and b then pick:SetWidth(math.max(150, math.min(280, b - a - 14))) end
    end
    root:HookScript("OnSizeChanged", fitPick)
    pick:HookScript("OnShow", fitPick)
    root:HookScript("OnHide", function() if A.RaiderCard() then A.RaiderCard():Hide() end end)
    local function pickShown()
        local on = false
        for _, f in pairs(tabs.extra) do on = on or f:IsShown() end
        pick:SetShown(on)
    end
    for _, f in pairs(tabs.extra) do f:HookScript("OnShow", pickShown); f:HookScript("OnHide", pickShown) end
    pickShown()
    page.OnShow = function() A.Redraw() end
    tabs.Finish()
end, { section = "raid", icon = "chart-bar-big", module = "analysis", visible = function() return A.CanSee() end })

-- the raid of an evening (key of A.LootKey), from the loot history: is it here, and open it
local function findLoot(key)
    for _, r in ipairs(A.Raids()) do
        local p = A.PullsOf(r.key)[1]
        if p and A.LootKey(p) == key then return r.key end
    end
end
function A.HasRaid(key) return A.CanSee() and findLoot(key) ~= nil end
local function show(tab)
    ns.Window.Show("analysis")
    local page = ns.Window.Page("analysis")
    if tab and page and page.Go then page.Go(tab) end
    A.Redraw()
end
function A.ShowRaid(key)
    local raid = findLoot(key)
    if not raid then return end
    A.PickRaid(raid)
    show("night")
end
-- the page in the main window; id: at that pull
function A.Open(id)
    if not A.CanSee() then ns.Print(L.AN_ONLY_OFFICERS); return end
    local p = id and A.ByID(id)
    if p then
        -- (a pull of another raid: the picker goes to that raid)
        if A.raid ~= "all" and A.RaidKey(p) ~= A.RaidShown() then
            A.raid = nil
            if A.RaidKey(p) ~= A.RaidShown() then A.raid = A.RaidKey(p) end
        end
        A.selected = id
    end
    show(p and "pulls" or nil)
end
-- the key: opens the page, closes the window when it is there
function A.Toggle()
    if ns.Window.IsShown("analysis") then ns.Window.Frame():Hide() else A.Open() end
end
