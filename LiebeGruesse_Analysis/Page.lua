-- Raid analysis page (Raid section, only for officers and the raid lead): the
-- pulls, the raid night and the settings. The own window shows the same views.
local _, ns = ...
local A = ns.Analysis
local UI, L = ns.UI, ns.L

UI.AddPage("analysis", L.PAGE_ANALYSIS, 48, function(root, page)
    local main, tabs = UI.PageWithSettings(root, page, L.AN_TAB_PULLS, function(form)
        local s = form:Section(L.AN_SEC)
        s:Toggle(L.AN_OPT_TOAST, function() return A.Settings().toast end, function(v) A.Settings().toast = v end,
            { tip = L.AN_OPT_TOAST_TIP })
        s:Toggle(L.AN_OPT_BOARD, function() return A.Settings().board end, function(v) A.Settings().board = v end,
            { tip = L.AN_OPT_BOARD_TIP })
        s:Slider(L.AN_OPT_BOARD_MIN, 1, 10, 1, function() return A.Settings().boardMin end, function(v) A.Settings().boardMin = v end,
            { fmt = function(v) return L.AN_MIN:format(v) end, tip = L.AN_OPT_BOARD_MIN_TIP })
        s:Buttons({
            { L.AN_OPEN_WINDOW, function() A.Open() end, width = 170, icon = "eye" },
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
            trinkets = L.AN_COL_TRINKETS, cds = L.AN_COL_CDS, death = L.AN_COL_DEATH }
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
    end, { { "night", L.AN_TAB_NIGHT } })
    local pulls = A.PullsView(main)
    pulls:SetAllPoints()
    local night = A.NightView(tabs.extra.night, { showPulls = function() if page.ShowMain then page.ShowMain() end end })
    night:SetAllPoints()
    -- the raid night: in the top row left of the page search, for Pulls and Raid Night (not Settings)
    local pick = A.NightPicker(root, 200)
    pick:SetPoint("TOPRIGHT", root, "TOPRIGHT", -(ns.Window.SearchReserve() + 12), -9)
    local function pickShown() pick:SetShown(main:IsShown() or tabs.extra.night:IsShown()) end
    for _, f in ipairs({ main, tabs.extra.night }) do f:HookScript("OnShow", pickShown); f:HookScript("OnHide", pickShown) end
    pickShown()
    page.OnShow = function() A.Redraw() end
    tabs.Finish()
end, { section = "raid", icon = "chart-bar-big", module = "analysis", visible = function() return A.CanSee() end })
