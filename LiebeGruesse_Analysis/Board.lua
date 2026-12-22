-- At every ready check (officers and the raid lead): a small board with only the
-- cooldowns of the own Raid Cooldowns list that are not ready, with the time left.
-- It reads what the cooldown tracking already knows (each raider's addon sends
-- its own casts) – nothing new is asked. It closes itself when everything is
-- ready, at the pull, or with the x. While it shows, its times count down once a
-- second (out of combat only).
local _, ns = ...
local A = ns.Analysis
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names

local ROWS, ROW_H, W, HEAD = 8, 30, 300, 48
local board, ticker, closeAt, testList

-- only the big ones: short cooldowns (Fear Ward, Power Infusion …) are back soon
-- anyway, and Mana Tide is used in the fight, not before it
A.BOARD_SKIP = { [6346] = true, [16190] = true }
function A.BoardShows(spell)
    if A.BOARD_SKIP[spell.id] then return false end
    local cd = ns.CooldownSpells.Cooldown(spell) or 0
    return cd >= (A.Settings().boardMin or 4) * 60
end

-- { spell, member, left } of every tracked raid cooldown still running, longest first
function A.NotReady()
    local Spells, CD = ns.CooldownSpells, ns.Cooldowns
    local out, ready = {}, 0
    if not (Spells and CD) then return out, ready end
    local now = GetTime()
    -- (the sample players of the cooldown preview only while it runs: the test)
    local fakes = CD.IsPreview and CD.IsPreview()
    for _, spell in ipairs(Spells.list) do
        local col, _, hidden = Spells.Place(spell, "raid")
        if col and not hidden and A.BoardShows(spell) then
            for _, m in pairs(CD.members) do
                if (fakes or not m.fake) and m.known[spell.id] and (spell.class == "ALL" or not m.class or m.class == spell.class) then
                    local cd = m.cds[spell.id]
                    local left = cd and (cd.expires or 0) - now or 0
                    if left > 0.5 then out[#out + 1] = { spell = spell, member = m, left = left }
                    else ready = ready + 1 end
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.left > b.left end)
    return out, ready
end

local function fmt(sec)
    if sec >= 600 then return L.AN_MIN:format(math.floor(sec / 60 + 0.5)) end
    return A.Clock(sec)
end

local function create()
    board = UI.Panel(UIParent, "bg", "border")
    board:SetWidth(W)
    -- (the steel line of the title bar under the second line, not through it)
    board.lgTitleH = HEAD
    UI.Float(board)
    board:EnableMouse(true)
    board:SetMovable(true)
    board:SetClampedToScreen(true)
    board:RegisterForDrag("LeftButton")
    -- (docked to the ready check window it moves with that one)
    board:SetScript("OnDragStart", function(self) if not self.docked then self:StartMoving() end end)
    board:SetScript("OnDragStop", function(self) if not self.docked then self:StopMovingOrSizing() end end)
    UI.RememberPosition(board, "analysisBoard", { "CENTER", "CENTER", 300, 140 })
    board.mark = UI.Fill(board, "bad", "ARTWORK")
    board.mark:SetPoint("TOPLEFT", 1, -1); board.mark:SetWidth(3); board.mark:SetHeight(HEAD - 1)
    board.title = UI.Text(board, 14, "text", nil, nil, true)
    board.title:SetPoint("TOPLEFT", 14, -10)
    board.sub = UI.Text(board, 11, "muted")
    board.sub:SetPoint("TOPLEFT", 14, -28)
    UI.CloseX(board, function() board:Hide() end, 18, -10, -12)
    board.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, board)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 1, -HEAD - 2 - (i - 1) * ROW_H); r:SetPoint("RIGHT", board, "RIGHT", -1, 0)
        r.bg = UI.Fill(r, "row", "BACKGROUND"); r.bg:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 12, 0)
        Theme.Crop(r.icon)
        r.icon:SetDesaturated(true)
        r.name = UI.Text(r, 12, "text", nil, nil, true)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 9, 0)
        r.left = UI.Text(r, 13, "bad", "RIGHT", nil, true)
        r.left:SetPoint("RIGHT", -12, 0)
        r.name:SetPoint("RIGHT", r.left, "LEFT", -8, 0)
        r.name:SetWordWrap(false)
        board.rows[i] = r
    end
    board.foot = UI.Text(board, 11, "muted")
    board:SetScript("OnHide", function()
        if ticker then ticker:Cancel(); ticker = nil end
        testList = nil
        board.docked = nil
    end)
    board:Hide()
end

-- right next to the ready check window while it shows (top edges in line, same
-- scale); on its own saved place without it
local function place()
    local rc = ns.ReadyCheck and ns.ReadyCheck.Window and ns.ReadyCheck.Window()
    local dock = rc and rc:IsShown() and rc or nil
    -- (the scale follows the window, also while its slider moves)
    if dock and board:GetScale() ~= (dock:GetScale() or 1) then board:SetScale(dock:GetScale() or 1) end
    if dock == board.docked then return end
    board.docked = dock
    board:ClearAllPoints()
    if dock then
        if not dock.lgBoardHooked then
            dock.lgBoardHooked = true
            dock:HookScript("OnShow", function() if board:IsShown() then place() end end)
            -- (the ready check window closed: the board goes with it)
            dock:HookScript("OnHide", function() if board:IsShown() and board.docked == dock then board:Hide() end end)
        end
        board:SetScale(dock:GetScale() or 1)
        board:SetPoint("TOPLEFT", dock, "TOPRIGHT", 4, 0)
    else
        board:SetScale(1)
        UI.RestorePosition(board)
    end
end

local function draw()
    if not board then return end
    place()
    local list, ready
    if testList then
        -- (the test: sample players, counting down like the real ones)
        list, ready = {}, testList.ready
        local gone = GetTime() - testList.at
        for _, e in ipairs(testList) do
            if e.left - gone > 0.5 then list[#list + 1] = { spell = e.spell, member = e.member, left = e.left - gone } end
        end
    else
        list, ready = A.NotReady()
    end
    if #list == 0 then
        -- everything ready now: gone a moment later
        board:Hide()
        return
    end
    board.title:SetText(L.AN_BOARD_TITLE:format(#list))
    board.sub:SetText(L.AN_BOARD_SUB:format(A.Settings().boardMin or 4))
    local shown = math.min(ROWS, #list)
    for i, r in ipairs(board.rows) do
        local e = list[i]
        r:SetShown(e ~= nil and i <= shown)
        if e then
            r.icon:SetTexture(ns.CooldownSpells.Icon(e.spell))
            r.name:SetText(ns.CooldownSpells.Name(e.spell) .. "  " .. ns.ColorName(Names.Display(e.member.name or e.member.key), e.member.class))
            r.left:SetText(fmt(e.left))
            r.left:SetTextColor(Theme.Color(e.left < 60 and "warn" or "bad"))
        end
    end
    local more = #list - shown
    board.foot:ClearAllPoints()
    board.foot:SetPoint("TOPLEFT", 14, -HEAD - 2 - shown * ROW_H - 9)
    board.foot:SetText((more > 0 and (L.AN_BOARD_MORE:format(more) .. "  ·  ") or "") .. L.AN_BOARD_READY:format(ready))
    board:SetHeight(HEAD + 2 + shown * ROW_H + 32)
    if closeAt and GetTime() > closeAt then board:Hide() end
end

function A.ShowBoard(test)
    if not test and (not A.Settings().board or not A.CanSee()) then return end
    if ns.InCombat() then return end
    if not test and #A.NotReady() == 0 then return end
    if not test then testList = nil end
    if not board then create() end
    closeAt = GetTime() + 90
    board:Show()
    board:Raise()
    draw()
    if not ticker and board:IsShown() then
        ticker = ns.NewTicker("Analysis board", 1, function()
            if ns.InCombat() then board:Hide(); return end
            draw()
        end)
    end
end

ns.On("READY_CHECK", function()
    if not ns.RaidAnalysis.Active() then return end
    -- the casts sent last come in first
    ns.After(0.5, function() ns.Safe(A.ShowBoard) end)
end)
ns.On("READY_CHECK_FINISHED", function() closeAt = GetTime() + 20 end)
local function pulled() if board and board:IsShown() then board:Hide() end end
ns.On("ENCOUNTER_START", pulled)
ns.On("PLAYER_REGEN_DISABLED", pulled)

-- test: sample players with the big cooldowns of your list still running
local SAMPLE = { { "Salty Brown", "WARRIOR" }, { "Lia Sunshield", "PALADIN" }, { "Hallgrim", "DRUID" },
    { "Thalia", "MAGE" }, { "Kael", "WARLOCK" }, { "Borin Ironfist", "WARRIOR" } }
function A.TestBoard()
    local Spells = ns.CooldownSpells
    if not Spells then return end
    local list, ready, n = { at = GetTime() }, 0, 0
    for _, spell in ipairs(Spells.list) do
        local col, _, hidden = Spells.Place(spell, "raid")
        if col and not hidden and A.BoardShows(spell) then
            for _, s in ipairs(SAMPLE) do
                if spell.class == s[2] or spell.class == "ALL" then
                    n = n + 1
                    -- every second one still running, between 0:20 and 9 min
                    if n % 2 == 1 and #list < 7 then
                        list[#list + 1] = { spell = spell, member = { name = s[1], class = s[2] }, left = 20 + (n * 97) % 520 }
                    else ready = ready + 1 end
                end
            end
        end
    end
    if #list == 0 then ns.Print(L.AN_BOARD_NONE); return end
    table.sort(list, function(a, b) return a.left > b.left end)
    list.ready = ready
    if not board then create() end
    testList = list
    A.ShowBoard(true)
    testList = list
    draw()
end
function A.EndTestBoard()
    if testList and board then board:Hide() end
end

function A.BoardFrame() return board end
