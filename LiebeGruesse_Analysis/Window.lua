-- Raid analysis in its own window: a key (General › Keys) opens and closes it,
-- the message after a pull opens it at that pull. Officers and the raid lead only.
local _, ns = ...
local A = ns.Analysis
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local win

local function keyText()
    local k = ns.Keys and ns.Keys.Text and ns.Keys.Text("ANALYSIS")
    return k and L.AN_KEY:format(k) or L.AN_NO_KEY
end

local function create()
    win = UI.Panel(UIParent, "bg", "border")
    win:SetSize(1120, 640)
    win.defaultSize = { 1120, 640 }
    UI.Float(win)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    UI.RememberPosition(win, "analysis", { "CENTER", "CENTER", 0, 40 })
    _G.LiebeGruesseAnalysis = win
    tinsert(UISpecialFrames, "LiebeGruesseAnalysis")

    win.head = UI.Fill(win, "header", "BACKGROUND")
    win.head:SetPoint("TOPLEFT", 1, -1); win.head:SetPoint("TOPRIGHT", -1, -1); win.head:SetHeight(46)
    win.icon = UI.Icon(win, "chart-bar-big", 16, "accent"); win.icon:SetPoint("TOPLEFT", 16, -16)
    win.title = UI.Text(win, 17, "text", nil, nil, true)
    win.title:SetPoint("LEFT", win.icon, "RIGHT", 8, 0)
    win.title:SetText(L.AN_TITLE)
    UI.CloseX(win, function() win:Hide() end, 20, -12, -13)
    win.key = UI.Text(win, 11, "muted", "RIGHT")
    win.key:SetPoint("RIGHT", win.moreX, "LEFT", -12, 0)
    win.lock = UI.Text(win, 11, "muted", "RIGHT")
    win.lock:SetPoint("RIGHT", win.key, "LEFT", -16, 0)
    win.lock:SetText(L.AN_OFFICERS_ONLY)

    win.body = CreateFrame("Frame", nil, win)
    win.body:SetPoint("TOPLEFT", 16, -88); win.body:SetPoint("BOTTOMRIGHT", -16, 12)
    win.pulls = A.PullsView(win.body, { inWindow = true }); win.pulls:SetAllPoints()
    win.night = A.NightView(win.body, { showPulls = function() win.tabs:Select("pulls") end }); win.night:SetAllPoints(); win.night:Hide()
    win.tabs = UI.SubTabs(win, { { key = "pulls", title = L.AN_TAB_PULLS }, { key = "night", title = L.AN_TAB_NIGHT } }, function(key)
        win.pulls:SetShown(key == "pulls")
        win.night:SetShown(key == "night")
    end)
    -- the raid on the right of the tab row (for both views)
    win.raidPick = A.RaidPicker(win, 280)
    win.raidPick:SetPoint("TOPRIGHT", win, "TOPRIGHT", -16, -53)
    win.tabs:SetPoint("TOPLEFT", 16, -52)
    win.tabs:SetPoint("RIGHT", win.raidPick, "LEFT", -12, 0)
    win.tabs:Select("pulls")

    win:SetScript("OnShow", function(self) self:Raise(); self.key:SetText(keyText()); A.Redraw() end)
    -- (hidden first: a new frame shows, and its first hide must not end a test just started)
    win:Hide()
    win:SetScript("OnHide", function() A.EndTest() end)
end

function A.Open(id)
    if not A.CanSee() then ns.Print(L.AN_ONLY_OFFICERS); return end
    if not win then create() end
    -- (a pull of another raid: the picker goes to that raid)
    if id then
        local p = A.ByID(id)
        if p and A.raid ~= "all" and A.RaidKey(p) ~= A.RaidShown() then
            A.raid = nil
            if A.RaidKey(p) ~= A.RaidShown() then A.raid = A.RaidKey(p) end
        end
        A.selected = id; win.tabs:Select("pulls")
    end
    win:Show()
    A.Redraw()
end

function A.Toggle()
    if win and win:IsShown() then win:Hide() else A.Open() end
end
