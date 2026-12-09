-- Master loot picker: replaces the game's "Assign Loot" window (it does not
-- fit the Forever loot window – names cut off, item text over the list).
-- A click on a loot slot as master looter opens this list next to the loot
-- window: class-coloured names in two columns, the council winner of the
-- item on top. Good items (the game's master loot threshold) need a second
-- click on the same name. Only official API: GiveMasterLoot(slot, index).
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council

local A = {}
ns.CouncilAssign = A

local COL_W, ROW_H, PAD = 150, 22, 8
local HEAD_H = 52
local AWARD_WINDOW = 3 * 3600   -- council awards this recent mark the winner

local frame
local lastSlot           -- the slot the loot window clicked last (LootSlot hook)

function A.Enabled()
    local o = Council.MLOptions()
    if o.ownPicker == nil then o.ownPicker = true end
    return o.ownPicker and ns.Database.Settings().modules.council ~= false
end

local function threshold()
    return tonumber(_G.MASTER_LOOT_THREHOLD or _G.MASTER_LOOT_THRESHOLD) or 4
end

-- which slot the master loot list is for
local function currentSlot()
    local lf = _G.LootFrame
    local s = lf and tonumber(lf.selectedSlot)
    if s and s > 0 then return s end
    local ml = _G.MasterLooterFrame
    s = ml and tonumber(ml.slot)
    if s and s > 0 then return s end
    return lastSlot
end

-- class files of the group by name key
local function groupClasses()
    local out = {}
    for unit, key in ns.GroupUnits() do
        local _, class = ns.Call(UnitClass, unit)
        if key and class then out[key] = class end
    end
    return out
end

-- council winners of this item: recent awards of mine and the running session
local function winners(itemString)
    local id = Items.ID(itemString)
    local out = {}
    if not id then return out end
    local s = Council.session
    if s and not s.ended and s.items then
        for _, item in ipairs(s.items) do
            if item.awarded and Items.ID(item.s) == id then out[Names.Key(item.awarded) or item.awarded] = true end
        end
    end
    local me, now = Names.Me(), ns.Now()
    local hist = ns.Database.Guild().lootHistory or {}
    for i = #hist, 1, -1 do
        local r = hist[i]
        if (r.t or 0) < now - AWARD_WINDOW then break end
        if Names.Same(r.by or "", me) and Items.ID(r.i) == id and type(r.to) == "string" then
            out[Names.Key(r.to) or r.to] = true
        end
    end
    return out
end

local function isWinner(map, key)
    for w in pairs(map) do if Names.Same(w, key) then return true end end
    return false
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function paintRow(b)
    local armed = frame.armed == b
    if armed then
        b.bg:SetColorTexture(Theme.Color("accent")); b.bg:SetAlpha(0.28)
    elseif b.hover then
        b.bg:SetColorTexture(1, 1, 1); b.bg:SetAlpha(0.08)
    elseif b.winner then
        b.bg:SetColorTexture(Theme.Color("good")); b.bg:SetAlpha(0.14)
    else
        b.bg:SetColorTexture(1, 1, 1); b.bg:SetAlpha(0)
    end
end

local function setFoot(text, role)
    frame.foot:SetText(text or "")
    frame.foot:SetTextColor(Theme.Color(role or "muted"))
end

local function give(b)
    local c = b.cand
    if not c then return end
    if frame.test then
        ns.Print(L.TEST_TAG .. " " .. L.LCA_TEST_GIVE:format(frame.itemText or "?", Names.Display(c.name)))
    else
        ns.Call(GiveMasterLoot, frame.slot, c.index)
    end
    A.Hide()
end

local function onClick(b)
    if not b.cand then return end
    if (frame.quality or 0) >= threshold() and frame.armed ~= b then
        local old = frame.armed
        frame.armed = b
        if old then paintRow(old) end
        paintRow(b)
        setFoot(L.LCA_CONFIRM:format(b.label:GetText() or "?"), "warn")
        return
    end
    give(b)
end

local function buildRow(i)
    local b = CreateFrame("Button", nil, frame.body)
    b:SetSize(COL_W, ROW_H)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    b.cls = b:CreateTexture(nil, "ARTWORK")
    b.cls:SetSize(14, 14)
    b.cls:SetPoint("LEFT", 5, 0)
    b.label = UI.Text(b, 12, "text")
    b.label:SetPoint("LEFT", b.cls, "RIGHT", 6, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.badge = UI.Text(b, 10, "good", "RIGHT")
    b.badge:SetPoint("RIGHT", -5, 0)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self) ns.Safe(onClick, self) end)
    b:SetScript("OnEnter", function(self) self.hover = true; paintRow(self) end)
    b:SetScript("OnLeave", function(self) self.hover = nil; paintRow(self) end)
    frame.rows[i] = b
    return b
end

local function create()
    frame = UI.Panel(UIParent, "bg", "border")
    frame:SetSize(COL_W * 2 + PAD * 2 + 4, 200)
    frame.lgTitleH = HEAD_H
    UI.Float(frame, "DIALOG")
    frame:EnableMouse(true)
    _G.LiebeGruesseAssignLoot = frame
    tinsert(UISpecialFrames, "LiebeGruesseAssignLoot")
    frame.icon = UI.ItemIcon(frame, 32)
    frame.icon:SetPoint("TOPLEFT", 10, -10)
    frame.kicker = UI.Text(frame, 10, "muted", nil, nil, true)
    frame.kicker:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 8, -1)
    frame.kicker:SetText(ns.Upper(L.LCA_TITLE))
    frame.name = UI.Text(frame, 13, "text")
    frame.name:SetPoint("BOTTOMLEFT", frame.icon, "BOTTOMRIGHT", 8, 1)
    frame.name:SetPoint("RIGHT", frame, "RIGHT", -30, 0)
    UI.CloseX(frame, function() A.Hide() end, 18, -6, -6)
    frame.rule = UI.Fill(frame, "borderDim", "ARTWORK")
    ns.UI.Hair(frame.rule)
    frame.rule:SetPoint("TOPLEFT", 0, -HEAD_H); frame.rule:SetPoint("TOPRIGHT", 0, -HEAD_H)
    frame.accent = UI.Fill(frame, "accent", "OVERLAY")
    frame.accent:SetSize(90, 2)
    frame.accent:SetPoint("TOPLEFT", 0, -HEAD_H + 1)
    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("TOPLEFT", PAD, -HEAD_H - 6)
    frame.body:SetSize(COL_W * 2 + 4, 1)
    frame.foot = UI.Text(frame, 11, "muted")
    frame.foot:SetPoint("BOTTOMLEFT", 10, 9)
    frame.foot:SetPoint("BOTTOMRIGHT", -10, 9)
    frame.rows = {}
    frame:SetScript("OnHide", function() frame.armed = nil end)
end

-- cands: { { name, index, class } } ; item: item string or link
local function fill(slot, item, quality, cands, test)
    if not frame then create() end
    frame.slot, frame.quality, frame.test, frame.armed = slot, quality, test, nil
    local info = item and Items.Info(item)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    local name = info and info.name or (item and Items.Link(item)) or "?"
    frame.itemText = (c and ns.QHex(c) or "|cffffffff") .. name .. "|r"
    frame.icon:SetItem(item)
    frame.name:SetText(frame.itemText)
    frame.kicker:SetText(ns.Upper(L.LCA_TITLE) .. (test and (" " .. Theme.HexColor("warn", L.LC_TEST_TAG)) or ""))

    local won = item and winners(item) or {}
    local me = Names.Me()
    for _, cand in ipairs(cands) do
        cand.key = Names.Key(cand.name)
        cand.winner = cand.testWinner or (cand.key ~= nil and isWinner(won, cand.key))
        cand.me = cand.key ~= nil and Names.Same(cand.key, me)
    end
    table.sort(cands, function(a, b)
        if a.winner ~= b.winner then return a.winner end
        if (a.class or "") ~= (b.class or "") then return (a.class or "") < (b.class or "") end
        return (a.key or "") < (b.key or "")
    end)

    local anyWinner = false
    for i, cand in ipairs(cands) do
        local b = frame.rows[i] or buildRow(i)
        b.cand, b.winner, b.hover = cand, cand.winner, nil
        b:ClearAllPoints()
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        b:SetPoint("TOPLEFT", col * (COL_W + 4), -row * ROW_H)
        if not ns.SetClassIcon(b.cls, cand.class) then b.cls:SetTexture(nil) end
        local hex = cand.class and ns.ClassHex(cand.class) or "ffcccccc"
        b.label:SetText("|c" .. hex .. Names.Display(cand.name) .. "|r")
        b.badge:SetText(cand.winner and UI.Glyph("check", "good", 11) or "")
        b.label:SetPoint("RIGHT", b, "RIGHT", cand.winner and -18 or -4, 0)
        if cand.winner then anyWinner = true end
        paintRow(b)
        b:Show()
    end
    for i = #cands + 1, #frame.rows do frame.rows[i]:Hide(); frame.rows[i].cand = nil end
    local rows = math.max(1, math.ceil(#cands / 2))
    frame.body:SetHeight(rows * ROW_H)
    if #cands == 0 then
        setFoot(L.LCA_NOBODY, "bad")
    elseif anyWinner then
        setFoot(L.LCA_WINNER_HINT, "good")
    elseif (quality or 0) >= threshold() then
        setFoot(L.LCA_CONFIRM_HINT)
    else
        setFoot(L.LCA_HINT)
    end
    frame:SetHeight(HEAD_H + 6 + rows * ROW_H + 30)

    frame:ClearAllPoints()
    local lf = _G.LootFrame
    if not test and lf and lf.IsShown and lf:IsShown() then
        frame:SetPoint("TOPLEFT", lf, "TOPRIGHT", 6, 0)
    else
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s + 16, y / s + 16)
    end
    frame:Show()
end

function A.Open(slot)
    slot = slot or currentSlot()
    if not slot or not GiveMasterLoot or not GetMasterLootCandidate then return false end
    local link = ns.Call(GetLootSlotLink, slot)
    local item = Items.String(link)
    local _, _, _, _, quality = ns.Call(GetLootSlotInfo, slot)
    if type(quality) ~= "number" then
        local info = item and Items.Info(item)
        quality = info and info.quality
    end
    local classes, cands = groupClasses(), {}
    for i = 1, 40 do
        local name = ns.Call(GetMasterLootCandidate, slot, i)
        if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then
            local key = Names.Key(name)
            local class = key and classes[key]
            if not class and key then
                for k, c in pairs(classes) do if Names.Same(k, key) then class = c; break end end
            end
            cands[#cands + 1] = { name = name, index = i, class = class }
        end
    end
    fill(slot, item or link, quality, cands, false)
    return true
end

function A.Hide()
    if frame then frame:Hide() end
end
function A.Frame() return frame end

---------------------------------------------------------------------------
-- Hooks: the game's own list stays hidden while ours is on
---------------------------------------------------------------------------
local hooked, slotHooked
local function hookBlizzard()
    if hooked then return end
    if LootSlot and not slotHooked then
        slotHooked = true
        hooksecurefunc("LootSlot", function(slot) lastSlot = tonumber(slot) end)
    end
    local ml = _G.MasterLooterFrame
    if ml then
        hooked = true
        ml:HookScript("OnShow", function(self)
            if not A.Enabled() then return end
            self:Hide()
            if not (frame and frame:IsShown() and frame.slot == currentSlot()) then ns.Safe(A.Open) end
        end)
    end
end

ns.On("PLAYER_LOGIN", function() ns.Safe(hookBlizzard) end)

ns.On("OPEN_MASTER_LOOT_LIST", function()
    if not A.Enabled() then return end
    hookBlizzard()
    ns.Safe(A.Open)
    -- the game may show its list after us
    ns.After(0, function()
        local ml = _G.MasterLooterFrame
        if ml and ml:IsShown() and A.Enabled() then ml:Hide() end
        if _G.CloseDropDownMenus and _G.DropDownList1 and _G.DropDownList1:IsShown()
            and _G.DropDownList1.dropdown == _G.GroupLootDropDown then CloseDropDownMenus() end
    end)
end)

ns.On("UPDATE_MASTER_LOOT_LIST", function()
    if frame and frame:IsShown() and not frame.test and frame.slot then ns.Safe(A.Open, frame.slot) end
end)

ns.On("LOOT_SLOT_CLEARED", function(_, slot)
    if frame and frame:IsShown() and not frame.test and tonumber(slot) == frame.slot then A.Hide() end
end)

ns.On("LOOT_CLOSED", function()
    if frame and not frame.test then A.Hide() end
end)

---------------------------------------------------------------------------
-- /lg test assign: the picker with sample raiders (nothing is given)
---------------------------------------------------------------------------
function A.Test()
    local sample = {
        { "Arwen Silverleaf", "PRIEST" }, { "Borin Ironfist", "WARRIOR" }, { "Celia Morningdew", "MAGE" },
        { "Dorn Shadowpath", "ROGUE" }, { "Elara Stormcall", "SHAMAN" }, { "Finn Greengrove", "DRUID" },
        { "Gwen Ashgrove", "HUNTER" }, { "Hale Brightshield", "PALADIN" }, { "Ivo Darkmantle", "WARLOCK" },
        { "Jorik Steelbeard", "WARRIOR" },
    }
    local cands = {}
    for i, p in ipairs(sample) do cands[i] = { name = p[1], index = i, class = p[2] } end
    local _, myClass = ns.Call(UnitClass, "player")
    cands[#cands + 1] = { name = Names.Unit("player") or "Me", index = #cands + 1, class = myClass }
    cands[2].testWinner = true
    fill(nil, "item:16800", 4, cands, true)
    ns.Print(L.TEST_TAG .. " " .. L.LCA_TEST_STARTED)
end
