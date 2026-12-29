-- BiS Manager: the guild's BiS lists (from the website) as a plan for your
-- character, in its own window (key: General › Keys, /lg bis, Raid › BiS Manager).
-- Plan: slots left and right, the model in the middle wearing the plan (spec
-- tabs above, Worn · Stored · To get · Open slots below), weapons below,
-- the biggest upgrades left and where the plan drops under the model. A click on a slot shows its list with each item's worth (stat
-- weights) and a comparison with what you wear; from there you suggest changes to
-- the officers (click menu, drag to another place).
-- Raiders · My suggestions as before; Weights: the stat weights per spec;
-- Settings: the alert when a BiS item drops.
local _, ns = ...
local UI, Theme, L, Items, Names = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names
local MyBis, W = ns.MyBis, ns.BisWeights
local state = MyBis.state
state.tab = "plan"

local LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local BOTTOM = { 16, 17, 18 }
local ALL = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local NOLIST = { [4] = true, [19] = true } -- shirt and tabard: shown, never planned
local slotName = MyBis.SlotName

local function cfg()
    local s = ns.Database.Settings()
    s.bisMgr = s.bisMgr or {}
    return s.bisMgr
end
MyBis.Config = cfg

---------------------------------------------------------------------------
-- Whose plan, which class and spec
---------------------------------------------------------------------------
local function who() return state.who or Names.Me() end
local function isMe() return Names.Same(who(), Names.Me()) end
local function ownClass() return ns.Bis.ClassOf(who()) end
local function classShown() return state.class or ownClass() end
-- another class than the player's: the lists only, nobody's gear
local function foreign() return state.class ~= nil and state.class ~= ownClass() end
local function specOf()
    local Bis = ns.Bis
    if foreign() then
        local specs = Bis.ClassSpecs(state.class) or {}
        for _, s in ipairs(specs) do if s == state.spec then return s end end
        for _, s in ipairs(specs) do if Bis.HasList(s) then return s end end
        return specs[1]
    end
    if isMe() and state.spec then return state.spec end
    return (Bis.SpecOf(who()))
end
local function gearOf()
    if foreign() then return nil end
    return ns.Bis.GearOf(who())
end
MyBis.SpecShown = specOf
-- the weapon plan shown (2h | off | dual): your own choice is kept per spec, for
-- others it only lasts while you look; without one the list's best weapon decides
local function weaponPicks()
    if isMe() and not foreign() then
        local c = cfg()
        c.weapon = c.weapon or {}
        return c.weapon
    end
    state.weapon = state.weapon or {}
    return state.weapon
end
local function weaponMode(spec)
    local modes, best = MyBis.WeaponModes(spec)
    local pick = spec and weaponPicks()[spec]
    for _, m in ipairs(modes) do if m == pick then return pick, modes, best end end
    return best or modes[1], modes, best
end
MyBis.WeaponMode = weaponMode
function MyBis.SetWeaponMode(spec, mode)
    local _, best = MyBis.WeaponModes(spec)
    weaponPicks()[spec] = mode ~= best and mode or nil
    state.pick = nil
    MyBis.Refresh()
end
-- what an item in this slot replaces: a two-hander also takes the off hand's place
local function wornScore(gear, id, item, spec, weights)
    local worn = gear and (gear[id] or gear[tostring(id)])
    local have = worn and W.Score(worn, spec, weights) or 0
    if id == 16 and MyBis.WeaponKind(item) == "2h" then
        local off = gear and (gear[17] or gear["17"])
        have = have + (off and W.Score(off, spec, weights) or 0)
    end
    return have
end

local function idOf(item) return item and ns.Bis.ItemId(item) end
local function inBags(id)
    if not id or not GetItemCount then return 0 end
    return tonumber(ns.Call(GetItemCount, id, true)) or 0
end
-- the slot opposite a ring / trinket
local function pairSlot(id) return (id == 11 and 12) or (id == 12 and 11) or (id == 13 and 14) or (id == 14 and 13) or nil end

---------------------------------------------------------------------------
-- The numbers of a plan
---------------------------------------------------------------------------
-- every slot: the state of MyBis.SlotState plus .status (worn / stored / get / open)
-- and .delta (worth of the BiS minus worth of what is worn, nil when unknown)
-- (.blocked: the off hand beside a two-hander, counted nowhere); mode: the weapon plan
function MyBis.Plan(spec, gear, me, mode)
    local plan = { slots = {}, worn = 0, stored = 0, get = 0, open = 0, total = 0 }
    local weights = spec and W.Get(spec) or {}
    for _, id in ipairs(ALL) do
        local st = MyBis.SlotState(spec, gear or {}, id, mode)
        if st.blocked then st.status = "blocked"
        elseif not st.bis then st.status = "open"; plan.open = plan.open + 1
        else
            plan.total = plan.total + 1
            if st.owned then st.status = "worn"; plan.worn = plan.worn + 1
            elseif me and inBags(st.bisEntry.i) > 0 then st.status = "stored"; plan.stored = plan.stored + 1
            else st.status = "get"; plan.get = plan.get + 1 end
            local want = W.Score(st.bis, spec, weights)
            st.delta = want and (want - wornScore(gear, id, st.bis, spec, weights)) or nil
        end
        plan.slots[id] = st
    end
    return plan
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local win, view

local function card(parent)
    local c = UI.Card(parent, 3)
    if c.SetClipsChildren then c:SetClipsChildren(true) end
    return c
end

-- one slot as a wide row: icon, item (or slot) name, where it comes from; on the
-- other side the gain with the stat weights or a tick when it is worn
local function makeRow(parent, mirrored)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Round(b, 3, true)
    UI.Skin(b, "row", "borderDim")
    b.mirror0 = mirrored
    local side = mirrored and "RIGHT" or "LEFT"
    b.icon = UI.ItemIcon(b, 34)
    b.icon:EnableMouse(false)
    b.name = UI.Text(b, 12, "text", side, nil, true)
    b.name:SetWordWrap(false)
    b.sub = UI.Text(b, 10.5, "textDim", side)
    b.sub:SetWordWrap(false)
    b.ench = UI.Text(b, 10.5, "good", side)
    b.ench:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.right = UI.Text(b, 13, "good", other, nil, true)
    b.mark = UI.Icon(b, "check", 14, "good")
    b.sel = UI.Fill(b, "accent", "ARTWORK")
    b.sel:SetWidth(2)
    b.sel:Hide()
    -- the texts: item, slot and raid, the enchant – in a low row the enchant takes the raid's place
    function b:Lines()
        local side, other = self.mirrored and "RIGHT" or "LEFT", self.mirrored and "LEFT" or "RIGHT"
        local d, edge, e = self.textX, self.mirrored and 56 or -56, self.enchText
        for _, fs in ipairs({ self.name, self.sub, self.ench }) do fs:ClearAllPoints() end
        self.sub:SetShown(not self.low)
        self.ench:SetShown(self.tall and e ~= nil)
        self.ench:SetText(e or "")
        self.sub:SetText((self.slotText or "") .. (e and not self.tall and (Theme.HexColor("muted", "  ·  ") .. e) or self.raidText or ""))
        if self.low then
            self.name:SetPoint(side, self, side, d, 0)
            self.name:SetPoint(other, self, other, edge, 0)
            return
        end
        local up = self.tall and e and 8 or 1
        self.name:SetPoint("BOTTOM" .. side, self, side, d, up)
        self.name:SetPoint("BOTTOM" .. other, self, other, edge, up)
        self.sub:SetPoint("TOP" .. side, self, side, d, up - 4)
        self.sub:SetPoint("TOP" .. other, self, other, edge, up - 4)
        self.ench:SetPoint("TOP" .. side, self, side, d, up - 17)
        self.ench:SetPoint("TOP" .. other, self, other, edge, up - 17)
    end
    -- flat: icon left like the left column (the slot list beside a slot's list)
    function b:Size(h, compact, flat)
        local mirrored = self.mirror0 and not flat
        self.mirrored = mirrored
        local side, other = mirrored and "RIGHT" or "LEFT", mirrored and "LEFT" or "RIGHT"
        self.name:SetJustifyH(side); self.sub:SetJustifyH(side); self.ench:SetJustifyH(side)
        self.right:SetJustifyH(other)
        self.sel:ClearAllPoints()
        self.sel:SetPoint("TOP" .. side, 1, -1); self.sel:SetPoint("BOTTOM" .. side, 1, 1)
        self:SetHeight(h)
        local sz = math.floor(math.max(18, math.min(38, h - 10)))
        self.icon:SetSize(sz, sz)
        self.icon:ClearAllPoints()
        self.right:ClearAllPoints(); self.mark:ClearAllPoints()
        local d = mirrored and -(sz + 18) or (sz + 18)
        self.icon:SetPoint(side, mirrored and -8 or 8, 0)
        self.textX, self.low, self.tall = d, compact or h < 32, h >= 48
        self:Lines()
        self.right:SetPoint(other, mirrored and 12 or -12, 0)
        self.mark:SetPoint(other, mirrored and 12 or -12, 0)
    end
    b:Size(56)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(Theme.Color("textDim"))
        local item = self.item
        if not item then return end
        ns.TipOwner(self, "ANCHOR_NONE", true)
        GameTooltip:ClearAllPoints()
        if self.below then GameTooltip:SetPoint("BOTTOM", self, "TOP", 0, 6)
        elseif self.mirrored then GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -6, 0)
        else GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, 0) end
        pcall(GameTooltip.SetHyperlink, GameTooltip, item)
        if self.from then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.BISM_DROPS_FROM:format(self.from), 0.6, 0.8, 1)
        end
        GameTooltip:Show()
        ns.Enchants.AddTip(self.spec, self.entry)
        for _, t in ipairs({ _G.ShoppingTooltip1, _G.ShoppingTooltip2 }) do if t then t:Hide() end end
    end)
    b:SetScript("OnLeave", function(self) UI.Skin(self, "row", "borderDim"); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then ns.Enchants.Menu(self.spec, self.entry); return end
        if IsModifiedClick and IsModifiedClick("CHATLINK") and self.item then
            local link = Items.Link(self.item)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            return
        end
        if NOLIST[self.id] then return end
        state.slot, state.detail, state.pick = self.id, true, nil
        MyBis.Refresh()
    end)
    -- st: a slot of MyBis.Plan (nil: shirt / tabard)
    function b:Set(st, plain)
        local id = self.id
        self.sel:SetShown(state.detail and state.slot == id or false)
        self.spec, self.entry = st and st.spec, st and st.bisEntry
        self.enchText = ns.Enchants.Line(self.spec, self.entry)
        if not st or not st.bis then
            self.item = nil
            self.icon:SetItem(nil)
            if self.icon.SetEmpty then self.icon:SetEmpty() end
            self.name:SetText(Theme.HexColor(NOLIST[id] and "muted" or "textDim", slotName(id)))
            self.raidText = nil
            self.slotText = (NOLIST[id] and "" or Theme.HexColor("muted", st and st.blocked and L.BISM_OFF_BLOCKED or L.BIS_MY_ST_NOLIST))
            self:Lines()
            self.right:SetText(""); self.mark:Hide()
            self:SetAlpha((NOLIST[id] or st and st.blocked) and 0.55 or 1)
            return
        end
        self:SetAlpha(1)
        self.item = st.bis
        self.icon:SetItem(st.bis)
        local missing = not plain and st.status ~= "worn"
        if self.icon.tex then
            self.icon.tex:SetDesaturated(missing and st.status == "get" or false)
            self.icon.tex:SetAlpha(missing and st.status == "get" and 0.6 or 1)
        end
        local info = Items.Info(st.bis)
        local q = info and info.quality
        local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        local name = (info and info.name) or Items.NameText(st.bis) or slotName(id)
        self.name:SetText(c and (ns.QHex(c) .. name .. "|r") or name)
        local boss, raid = ns.Bis.Source(st.bisEntry.i)
        local from = (raid and boss) and (raid .. " · " .. boss) or (raid or boss)
        -- second line: slot and raid only (the boss in the tooltip); "To get" is
        -- the grey icon, worn the tick, stored a word
        self.from = from
        local status = not plain and st.status == "stored" and Theme.HexColor("lapis", "  " .. L.BISM_ST_STORED) or ""
        self.slotText = Theme.HexColor("textDim", slotName(id)) .. status
        self.raidText = (raid or boss) and Theme.HexColor("muted", "  ·  " .. (raid or boss)) or ""
        self:Lines()
        self.mark:SetShown(not plain and st.status == "worn")
        if plain or st.status == "worn" or not st.delta then
            self.right:SetText(plain and "" or (st.status == "worn" and "" or Theme.HexColor("muted", "?")))
        else
            local d = st.delta
            self.right:SetText(Theme.HexColor(d > 0 and "good" or (d < 0 and "bad" or "textDim"), (d > 0 and "+" or "") .. math.floor(d + (d > 0 and 0.5 or -0.5))))
        end
    end
    return b
end

-- a small number tile under the model
local function tile(parent, label)
    local t = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Round(t, 3, true)
    UI.Skin(t, "row", "borderDim")
    t.value = UI.Text(t, 16, "text", "CENTER", nil, true)
    t.value:SetPoint("TOP", 0, -7)
    t.label = UI.Text(t, 10.5, "textDim", "CENTER")
    t.label:SetPoint("BOTTOM", 0, 7)
    t.label:SetText(label)
    return t
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local buildPlan, buildRaiders, buildSugg, buildWeights, buildSettings

-- host: the tabs and the views; it lives in the main window's page and moves
-- into its own window on click (back to the page when that window closes)
local host, pageContent

local function dock(parent, inWindow)
    host:SetParent(parent)
    host:ClearAllPoints()
    if inWindow then
        host:SetPoint("TOPLEFT", 16, -52); host:SetPoint("BOTTOMRIGHT", -16, 14)
    else
        host:SetPoint("TOPLEFT", 0, 0); host:SetPoint("BOTTOMRIGHT", 0, 0)
    end
    host.inWindow = inWindow
    host.pop:SetShown(not inWindow)
    host.pop:ClearAllPoints()
    host.pop:SetPoint("TOPRIGHT", host, "TOPRIGHT", inWindow and 0 or -((ns.Window.SearchReserve and ns.Window.SearchReserve() or 0) + 12), -2)
    host:Show()
    if pageContent then pageContent.away:SetShown(inWindow) end
    if view and view.plan and view.plan.placeTop then view.plan.placeTop() end
end

local function buildHost()
    host = CreateFrame("Frame", nil, UIParent)
    host.bar = UI.SubTabs(host, { { key = "plan", title = L.BISM_TAB_PLAN }, { key = "raiders", title = L.BIS_MY_TAB_RAIDERS },
        { key = "sugg", title = L.BIS_MY_TAB_SUGG0 }, { key = "weights", title = L.BISM_TAB_WEIGHTS },
        { key = "settings", title = L.SETTINGS_TAB } }, function(key)
        state.tab = key
        if key ~= "plan" then state.who = nil end
        MyBis.Refresh()
    end)
    host.bar:SetPoint("TOPLEFT", 0, 0)
    host.bar:SetPoint("TOPRIGHT", host, "TOPLEFT", 620, 0)
    host.pop = UI.IconButton(host, "arrow-up-right", 26, function() MyBis.Open() end)
    if UI.SquareLook then UI.SquareLook(host.pop, 26) end
    host.pop.tip = L.BISM_POPOUT .. " – " .. L.BISM_POPOUT_TIP
    view = CreateFrame("Frame", nil, host)
    view:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y or 52)); view:SetPoint("BOTTOMRIGHT", 0, 0)
    MyBis.view = view
    view.host = host
    view.bar = host.bar
    buildPlan(view); buildRaiders(view); buildSugg(view); buildWeights(view); buildSettings(view)
    host.bar:Select("plan")
end

local function createWindow()
    if not host then buildHost() end
    win = UI.Panel(UIParent, "bg", "border")
    win:SetSize(1100, 820)
    win.defaultSize = { 1100, 820 }
    UI.Float(win)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    UI.RememberPosition(win, "bismanager", { "CENTER", "CENTER", 0, 20 })
    _G.LiebeGruesseBisManager = win
    tinsert(UISpecialFrames, "LiebeGruesseBisManager")

    win.head = UI.Fill(win, "header", "BACKGROUND")
    win.head:SetPoint("TOPLEFT", 1, -1); win.head:SetPoint("TOPRIGHT", -1, -1); win.head:SetHeight(46)
    win.icon = UI.Icon(win, "star", 16, "accent"); win.icon:SetPoint("TOPLEFT", 16, -16)
    win.title = UI.Text(win, 17, "text", nil, nil, true)
    win.title:SetPoint("LEFT", win.icon, "RIGHT", 8, 0)
    win.title:SetText(L.BIS_MY)
    UI.CloseX(win, function() win:Hide() end, 20, -12, -13)
    UI.Resizable(win, "bismanager", 920, 640, 1600, 1200, function() if view.plan.layout then view.plan.layout() end end)
    win:SetScript("OnShow", function(self) self:Raise(); dock(self, true); MyBis.Refresh() end)
    -- closed: back into the page
    win:SetScript("OnHide", function()
        if pageContent then dock(pageContent, false); MyBis.Refresh() end
    end)
    win:Hide()
end

---------------------------------------------------------------------------
-- Plan
---------------------------------------------------------------------------
function buildPlan(body)
    -- the plan scrolls when the window is too small for it (never cut off)
    local outer = CreateFrame("Frame", nil, body)
    outer:SetAllPoints()
    body.planFrame = outer
    local scroll, plan = UI.ScrollArea(outer)
    scroll:SetPoint("TOPLEFT", 0, 0); scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    plan.scroll = scroll
    body.plan = plan

    -- top row: class, the raider whose plan this is (Back), phase
    plan.classDD = UI.Dropdown(outer, 150, function()
        local out = {}
        for _, c in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
            local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c
            out[#out + 1] = { value = c, text = ns.ColorName(name, c) .. (c == ownClass() and Theme.HexColor("muted", "  " .. L.BISM_YOUR_CLASS) or "") }
        end
        return out
    end, function() return classShown() end, function(v)
        state.class = (v ~= ownClass()) and v or nil
        state.spec, state.detail = nil, false
        MyBis.Refresh()
    end)
    plan.classDD.tip = L.BISM_PLAN_FOR
    plan.back = UI.Button(outer, L.BIS_MY_BACK, 90, 26, function() state.who = nil; view.bar:Select("raiders") end, "chevron-left")
    plan.whoLine = UI.Text(outer, 13, "text", "RIGHT", nil, true)
    -- the phase as five circles, the website's lists' phase lit
    plan.phase = CreateFrame("Frame", nil, outer)
    plan.phase:SetSize(44 + 5 * 22 + 4 * 6, 24)
    plan.phase.label = UI.Text(plan.phase, 10, "textDim", "LEFT", nil, true)
    plan.phase.label:SetPoint("LEFT", 0, 0)
    plan.phase.label:SetText(ns.Upper(L.BIS_MY_PHASE))
    plan.phase.dots = {}
    for k = 1, 5 do
        local b = CreateFrame("Frame", nil, plan.phase, "BackdropTemplate")
        b:SetSize(22, 22)
        UI.Round(b, 11)
        b.n = UI.Text(b, 11, "text", "CENTER", nil, true)
        b.n:SetPoint("CENTER", 0, 0)
        b.n:SetText(tostring(k))
        b:EnableMouse(true)
        -- a click: that phase's lists (the live phase, or one kept from before)
        b:SetScript("OnMouseUp", function(self)
            if not self.open then return end
            state.phase = (not self.live) and k or nil
            state.detail, state.pick = false, nil
            MyBis.Refresh()
        end)
        b:SetScript("OnEnter", function(self) if self.tip then UI.Tooltip(self, L.BISM_PHASE_N:format(k), { self.tip }) end end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        plan.phase.dots[k] = b
    end
    -- the circles side by side; compact: only the ones that can be clicked (no caption)
    function plan.phase.Place(compact)
        local x = compact and 0 or 44
        for k, b in ipairs(plan.phase.dots) do
            local show = not compact or b.open or k == plan.phase.cur
            b:SetShown(show)
            if show then b:ClearAllPoints(); b:SetPoint("LEFT", x, 0); x = x + 28 end
        end
        plan.phase.label:SetShown(not compact)
        plan.phase:SetWidth(math.max(22, x - 6))
        plan.phase.compact = compact
    end
    plan.phase.Place(false)
    plan.hint = UI.Text(outer, 10.5, "muted", "RIGHT")
    -- beside the class: 2H · 1H+OH · 1H+1H (only what the spec's lists have, only with a choice)
    plan.weapons = {}
    for k, m in ipairs(MyBis.WEAPON_MODES) do
        local key = "BISM_WPN_" .. m:upper()
        local s = UI.Button(outer, L[key .. "_SHORT"], m == "2h" and 38 or 62, 26, function(self) MyBis.SetWeaponMode(specOf(), self.mode) end)
        s.mode = m
        s:HookScript("OnEnter", function(self)
            self:SetAlpha(1)
            UI.Tooltip(self, L[key], { L[key .. "_TIP"], self.best and L.BISM_WPN_BEST or nil })
        end)
        s:HookScript("OnLeave", function(self) self:SetAlpha(self.picked and 1 or 0.55); GameTooltip:Hide() end)
        s:Hide()
        plan.weapons[k] = s
    end
    -- in the tab row, right: [hint] phase  class (or Back + raider)  [weapons]  [own window]
    function plan.placeTop()
        local host = body.host
        local docked = host.pop:IsShown()
        local y = -(ns.Window.CONTENT_Y or 52) + 2
        plan.classDD:ClearAllPoints(); plan.whoLine:ClearAllPoints(); plan.back:ClearAllPoints()
        plan.phase:ClearAllPoints(); plan.hint:ClearAllPoints()
        local after
        for k = #plan.weapons, 1, -1 do
            local b = plan.weapons[k]
            b:ClearAllPoints()
            if b:IsShown() then
                if after then b:SetPoint("RIGHT", after, "LEFT", -4, 0)
                elseif docked then b:SetPoint("RIGHT", host.pop, "LEFT", -8, 0)
                else b:SetPoint("TOPRIGHT", outer, "TOPRIGHT", 0, -y) end
                after = b
            end
        end
        if after or docked then plan.classDD:SetPoint("RIGHT", after or host.pop, "LEFT", -8, 0)
        else plan.classDD:SetPoint("TOPRIGHT", outer, "TOPRIGHT", 0, -y) end
        plan.whoLine:SetPoint("RIGHT", plan.classDD, "RIGHT", 0, 0)
        plan.back:SetPoint("RIGHT", plan.whoLine, "LEFT", -10, 0)
        local left = plan.classDD:IsShown() and plan.classDD or plan.back
        plan.phase:SetPoint("RIGHT", left, "LEFT", -14, 0)
        plan.hint:SetPoint("RIGHT", plan.phase, "LEFT", -14, 0)
        -- a narrow window: the tabs get what is left of the phase – tighter tabs
        -- first, then without the phase's caption, then without the hint
        local bar = host.bar
        local bl = bar and bar.Fit and bar:GetLeft()
        plan.phase.Place(false); plan.hint:Show()
        local function narrow(on)
            plan.classDD:SetWidth(on and 110 or 150)
            for _, b in ipairs(plan.weapons) do b:SetWidth(b.mode == "2h" and (on and 32 or 38) or (on and 52 or 62)) end
        end
        narrow(false)
        local pl = plan.phase:GetLeft()
        if bl and pl then
            local hl = plan.hint:GetText() ~= "" and plan.hint:GetLeft() or nil
            bar:Fit((hl or pl) - bl - 12)
            if bar.mode ~= "natural" and hl then plan.hint:Hide(); bar:Fit(pl - bl - 12) end
            if bar.mode ~= "natural" then
                plan.phase.Place(true)
                -- three weapon buttons in the smallest window: the class and they get narrower
                if plan.weapons[1]:IsShown() and plan.weapons[2]:IsShown() and plan.weapons[3]:IsShown() then narrow(true) end
                pl = plan.phase:GetLeft() or pl
                bar:Fit(pl - bl - 12)
            end
        end
    end

    plan.left, plan.right, plan.bottom, plan.rows = {}, {}, {}, {}
    for k, id in ipairs(LEFT) do local b = makeRow(plan, false); b.id = id; plan.left[k] = b; plan.rows[id] = b end
    for k, id in ipairs(RIGHT) do local b = makeRow(plan, true); b.id = id; plan.right[k] = b; plan.rows[id] = b end
    for k, id in ipairs(BOTTOM) do local b = makeRow(plan, false); b.id = id; b.below = true; plan.bottom[k] = b; plan.rows[id] = b end

    -- the middle: spec tabs, model (eye: what you wear instead of the plan), numbers
    local mid = CreateFrame("Frame", nil, plan)
    plan.mid = mid
    mid.specs = {}
    for k = 1, 4 do
        local s = UI.Button(mid, "", 120, 26, function(self)
            if not self.spec then return end
            if foreign() then state.spec = self.spec
            elseif isMe() then ns.Bis.SetSpec(who(), self.spec); state.spec = nil
            elseif ns.Bis.MayImport() then ns.Bis.SetSpec(who(), self.spec) end
            state.pick = nil
            MyBis.Refresh()
        end)
        s:HookScript("OnEnter", function(self) self:SetAlpha(1) end)
        s:HookScript("OnLeave", function(self) self:SetAlpha(self.picked and 1 or 0.55) end)
        mid.specs[k] = s
    end
    mid.weapons = plan.weapons
    mid.modelBox = UI.Panel(mid, "input", "borderDim")
    mid.model = ns.Armory and ns.Armory.MakeModel and ns.Armory.MakeModel(mid.modelBox) or UI.Panel(mid.modelBox, "input", "borderDim")
    mid.model.fit = true
    mid.model:SetPoint("TOPLEFT", 1, -1); mid.model:SetPoint("BOTTOMRIGHT", -1, 1)
    mid.eye = UI.IconButton(mid.modelBox, "eye", 22, function()
        state.showWorn = not state.showWorn
        MyBis.Refresh()
    end)
    mid.eye:SetPoint("TOPRIGHT", -6, -6)
    mid.eye:SetFrameLevel(mid.model:GetFrameLevel() + 5)
    mid.eye.tip = L.BISM_EYE_TIP
    mid.tiles = {}
    for k, key in ipairs({ "worn", "stored", "get", "open" }) do
        mid.tiles[k] = tile(mid, L["BISM_T_" .. key:upper()])
        mid.tiles[k].key = key
        mid.tiles[k].tip = L["BISM_T_" .. key:upper() .. "_TIP"]
        mid.tiles[k]:SetScript("OnEnter", function(self) UI.Tooltip(self, self.label:GetText(), { self.tip }) end)
        mid.tiles[k]:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    mid.empty = UI.Text(plan, 12, "muted", "CENTER")
    mid.empty:SetWidth(460); mid.empty:SetWordWrap(true)
    mid.empty:SetPoint("CENTER")

    -- under the numbers: the biggest upgrades one below the other (a click opens the
    -- slot), the BiS pieces you have, where most of your BiS drops; more in the tooltips
    local strip = UI.Panel(mid, "panel", "borderDim")
    plan.strip = strip
    local function part()
        local c = CreateFrame("Button", nil, strip)
        c:SetScript("OnEnter", function(self)
            if not self.tip then return end
            ns.TipOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.title or "", 1, 1, 1)
            self.tip()
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return c
    end
    local function caption(c, text)
        c.title = text
        c.cap = UI.Text(c, 9.5, "accent", "LEFT", nil, true)
        c.cap:SetText(ns.Upper(text))
        c.cap:SetWordWrap(false)
    end
    strip.pieces = part()
    strip.pieces.title = L.BISM_PIECES
    strip.pieces:SetPoint("TOPRIGHT", 0, 0); strip.pieces:SetSize(76, 28)
    strip.pieces.value = UI.Text(strip.pieces, 12, "text", "RIGHT", nil, true)
    strip.pieces.value:SetPoint("RIGHT", -12, -2)
    strip.up = part()
    strip.up:SetPoint("TOPLEFT", 0, 0); strip.up:SetPoint("TOPRIGHT", strip.pieces, "TOPLEFT", 0, 0); strip.up:SetHeight(28)
    caption(strip.up, L.BISM_UPGRADE)
    strip.up.cap:SetPoint("LEFT", 12, -2); strip.up.cap:SetPoint("RIGHT", 0, -2)
    strip.up.value = UI.Text(strip, 11.5, "textDim", "LEFT")
    strip.up.value:SetPoint("TOPLEFT", 12, -34); strip.up.value:SetPoint("TOPRIGHT", -12, -34)
    strip.up.value:SetWordWrap(true)
    strip.ups, strip.shown = {}, 3
    for k = 1, 6 do
        local u = CreateFrame("Button", nil, strip)
        u:SetHeight(22)
        u:SetPoint("TOPLEFT", 12, -(29 + (k - 1) * 24)); u:SetPoint("TOPRIGHT", -12, -(29 + (k - 1) * 24))
        u.icon = UI.ItemIcon(u, 20); u.icon:EnableMouse(false); u.icon:SetPoint("LEFT", 0, 0)
        -- the gain always shows; a long name is cut before it
        u.gain = UI.Text(u, 12, "good", "RIGHT", nil, true); u.gain:SetPoint("RIGHT", 0, 0)
        u.text = UI.Text(u, 11.5, "text", "LEFT"); u.text:SetPoint("LEFT", 28, 0); u.text:SetPoint("RIGHT", u.gain, "LEFT", -8, 0)
        u.text:SetWordWrap(false)
        u:SetScript("OnClick", function(self) if self.slot then state.slot, state.detail, state.pick = self.slot, true, nil; MyBis.Refresh() end end)
        u:SetScript("OnEnter", function(self) if self.item then ns.Items.ShowTooltip(self, self.item) end end)
        u:SetScript("OnLeave", function() GameTooltip:Hide() end)
        strip.ups[k] = u
    end
    strip.drops = part()
    strip.drops:SetPoint("BOTTOMLEFT", 0, 0); strip.drops:SetPoint("BOTTOMRIGHT", 0, 0); strip.drops:SetHeight(42)
    strip.drops.line = UI.Fill(strip.drops, "borderDim", "ARTWORK")
    strip.drops.line:SetHeight(1); strip.drops.line:SetPoint("TOPLEFT", 12, 0); strip.drops.line:SetPoint("TOPRIGHT", -12, 0)
    caption(strip.drops, L.BISM_DROPS)
    strip.drops.value = UI.Text(strip.drops, 12, "text", "LEFT", nil, true)
    strip.drops.value:SetWordWrap(false)
    function strip.drops.Place(oneLine)
        local c = strip.drops
        c:SetHeight(oneLine and 24 or 42)
        c.cap:ClearAllPoints(); c.value:ClearAllPoints()
        if oneLine then
            c.cap:SetPoint("LEFT", 12, 0)
            c.value:SetPoint("LEFT", c.cap, "RIGHT", 10, 0); c.value:SetPoint("RIGHT", -12, 0)
        else
            c.cap:SetPoint("TOPLEFT", 12, -7)
            c.value:SetPoint("BOTTOMLEFT", 12, 6); c.value:SetPoint("BOTTOMRIGHT", -12, 6)
        end
        c.value:SetJustifyH(oneLine and "RIGHT" or "LEFT")
    end
    strip.drops.Place(false)

    -- a slot's list (replaces the middle and the right while open)
    local det = UI.Panel(plan, "panel", "borderDim")
    plan.det = det
    det:Hide()
    det.back = UI.Button(det, L.BISM_BACK_PLAN, 120, 26, function() state.detail, state.pick = false, nil; MyBis.Refresh() end, "chevron-left")
    det.back:SetPoint("TOPLEFT", 12, -12)
    det.slot = UI.Text(det, 13, "text", "RIGHT", nil, true)
    det.slot:SetPoint("TOPRIGHT", -16, -18)
    det.icon = UI.ItemIcon(det, 40)
    det.icon:SetPoint("TOPLEFT", 14, -50)
    det.name = UI.Text(det, 14, "text", "LEFT", nil, true)
    det.name:SetPoint("TOPLEFT", det.icon, "TOPRIGHT", 10, -1)
    det.name:SetWordWrap(false)
    UI.FullTextOnHover(det.name)
    det.status = UI.Text(det, 11, "textDim", "LEFT")
    det.status:SetPoint("TOPLEFT", det.name, "BOTTOMLEFT", 0, -4)
    det.gain = UI.Text(det, 18, "good", "RIGHT", nil, true)
    det.from = UI.Text(det, 11, "textDim", "LEFT")
    det.from:SetPoint("TOPLEFT", det.icon, "BOTTOMLEFT", 0, -10)
    det.from:SetWordWrap(true); det.from:SetJustifyV("TOP")
    -- the enchant of the item looked at; whoever edits the lists changes it here too
    det.ench = CreateFrame("Button", nil, det)
    det.ench:SetHeight(15)
    det.ench:SetPoint("TOPLEFT", det.from, "BOTTOMLEFT", 0, -5)
    det.ench.text = UI.Text(det.ench, 11, "good", "LEFT")
    det.ench.text:SetAllPoints()
    det.ench.text:SetWordWrap(false)
    det.ench:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    det.ench:SetScript("OnEnter", function(self)
        ns.TipOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.ENCH_COL, 1, 1, 1)
        ns.Enchants.AddTip(self.spec, self.entry)
    end)
    det.ench:SetScript("OnLeave", function() GameTooltip:Hide() end)
    det.ench:SetScript("OnClick", function(self) ns.Enchants.Open(self.spec, self.entry) end)
    det.cmpCap = UI.Text(det, 10, "accent", "LEFT", nil, true)
    det.cmpCap:SetText(ns.Upper(L.BISM_COMPARE))
    det.cmp = {}
    for k = 1, 9 do
        local l = {}
        l.name = UI.Text(det, 11, "textDim", "LEFT")
        l.now = UI.Text(det, 11, "textDim", "RIGHT")
        l.arrow = UI.Text(det, 10, "muted", "CENTER"); l.arrow:SetText(">")
        l.with = UI.Text(det, 11, "text", "RIGHT", nil, true)
        l.diff = UI.Text(det, 11, "good", "RIGHT")
        det.cmp[k] = l
    end
    -- the search and the list right under the item and its comparison
    function det.placeList()
        local lines = math.max(4, det.nCmp or 0)
        local listTop = math.max(72 + lines * 17, 50 + 40 + 10 + (det.from:GetStringHeight() or 14) + (det.ench:IsShown() and 20 or 0)) + 14
        det.search:ClearAllPoints(); det.search:SetPoint("TOPLEFT", 12, -listTop)
        -- (one short line beside the search: wrapped beside the buttons it ran into the list)
        det.hint:ClearAllPoints(); det.hint:SetPoint("TOPLEFT", 12 + 220 + 12, -(listTop + 7)); det.hint:SetPoint("TOPRIGHT", -12, -(listTop + 7))
        det.list:ClearAllPoints()
        det.list:SetPoint("TOPLEFT", 12, -(listTop + 32)); det.list:SetPoint("BOTTOMRIGHT", -12, 76)
    end
    det.search = UI.EditBox(det, 220, 26, L.BISM_SEARCH)
    det.search.onChange = function(_, text, user) if user then state.query = text; MyBis.Refresh() end end
    det.list = UI.List(det, {
        rowHeight = 30, noSort = true,
        columns = {
            { key = "p", title = L.BIS_MY_COL_PRIO, width = 44, text = function(r) return ns.Bis.TierText(r.tier) end },
            { key = "item", title = L.BIS_MY_COL_ITEM, flex = 1.4, icon = function(r) return Items.Icon(r.e.i) end,
              text = function(r)
                  local info = Items.Info(r.e.i)
                  local q = info and info.quality
                  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
                  local name = (info and info.name) or Items.NameText(r.e.i) or ("#" .. r.e.i)
                  return c and (ns.QHex(c) .. name .. "|r") or name
              end },
            { key = "from", title = L.BISM_COL_FROM, flex = true, text = function(r)
                  local boss, raid = ns.Bis.Source(r.e.i)
                  local from = (raid and boss and boss ~= "") and (boss .. " · " .. raid) or (raid or boss or "")
                  return Theme.HexColor("textDim", from)
              end },
            { key = "g", title = L.BISM_COL_GAIN, width = 56, align = "RIGHT", text = function(r)
                  if not r.gain then return Theme.HexColor("muted", "?") end
                  local d = math.floor(r.gain + (r.gain >= 0 and 0.5 or -0.5))
                  return Theme.HexColor(d > 0 and "good" or (d < 0 and "bad" or "textDim"), (d > 0 and "+" or "") .. d)
              end },
            { key = "d", title = L.BIS_MY_COL_VS, width = 56, align = "CENTER",
              text = function(r) return Theme.HexColor(r.e.a and "textDim" or "warn", ns.Bis.DeltaText(r.e)) end },
            { key = "tag", title = "", width = 96, align = "RIGHT",
              text = function(r)
                  if r.worn then return Theme.HexColor("good", isMe() and L.BIS_MY_TAG_WORN or L.BIS_MY_TAG_THEY) end
                  if r.stored then return Theme.HexColor("lapis", L.BISM_ST_STORED) end
                  if r.mine then return Theme.HexColor("warn", L.BIS_MY_TAG_SUGG) end
                  return ""
              end },
        },
        isSelected = function(r) return state.pick == r.e.i end,
        rowMark = function(r) if r.worn then return "good", 0.08 end end,
        onEnter = function(line, r) ns.Items.ShowTooltip(line, "item:" .. r.e.i); ns.Enchants.AddTip(specOf(), r.e) end,
        -- drag an item to another place: the new order as a suggestion
        onDragRow = function(from, to)
            if not isMe() or foreign() or not ns.BisDialogs then return end
            ns.BisDialogs.Order(specOf(), state.slot, from.e.i, nil, to.k)
        end,
        onClick = function(r, button)
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                local link = Items.Link("item:" .. r.e.i)
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                return
            end
            if button ~= "RightButton" then
                state.pick = r.e.i
                MyBis.Refresh()
                return
            end
            -- right-click: small changes as a suggestion to the officers
            -- (the enchant: whoever edits the lists, for every spec)
            local ench = ns.Enchants.MenuEntry(specOf(), r.e)
            if not isMe() or foreign() or not ns.BisDialogs then
                if ench then UI.ContextMenu({ ench }) end
                return
            end
            local spec, slot, id = specOf(), state.slot, r.e.i
            local first, last = r.k == 1, r.k == r.n
            local menu = {
                { text = L.BIS_ROW_AS_BIS, disabled = (r.tier == "p1" and not r.e.a) or nil, func = function() ns.BisDialogs.Suggest(spec, slot, id, "bis") end },
                { text = L.BIS_ROW_AS_ALT, disabled = (r.e.a and true) or nil, func = function() ns.BisDialogs.Suggest(spec, slot, id, "alt") end },
                { text = L.BIS_ROW_UP, disabled = first or nil, func = function() ns.BisDialogs.Order(spec, slot, id, -1) end },
                { text = L.BIS_ROW_DOWN, disabled = last or nil, func = function() ns.BisDialogs.Order(spec, slot, id, 1) end },
                { text = L.BIS_ROW_ORDER, func = function() ns.BisDialogs.Order(spec, slot, id) end },
            }
            if ench then menu[#menu + 1] = ench end
            UI.ContextMenu(menu)
        end,
    })
    det.suggest = UI.Button(det, L.BIS_MY_SUGGEST, 210, 26, function()
        if ns.BisDialogs then ns.BisDialogs.Suggest(specOf(), state.slot) end
    end)
    det.order = UI.Button(det, L.BIS_MY_ORDER, 160, 26, function()
        if ns.BisDialogs then ns.BisDialogs.Order(specOf(), state.slot) end
    end)
    det.hint = UI.Text(det, 10, "muted", "LEFT")
    det.hint:SetWordWrap(false)
    det.hint:SetText(L.BISM_DETAIL_HINT)
    det.pending = UI.Text(det, 10.5, "text", "LEFT")
    det.pending:SetWordWrap(false)
    -- (kept for the tests and the BiS & Prio tab: the list of the open slot)
    body.side = det

    -- below this the plan scrolls (9 slot rows of 44, the cards of 200)
    local MIN_H = 430
    function plan.layout()
        MIN_H = state.detail and 520 or 430
        local sw, sh = scroll:GetWidth() or 0, scroll:GetHeight() or 0
        if sw < 200 or sh < 100 then return end
        local scrolls = sh < MIN_H
        local w, h = scrolls and (sw - 14) or sw, math.max(sh, MIN_H)
        plan:SetSize(w, h)
        if scroll.UpdateBar then scroll.UpdateBar() end
        if not scrolls and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
        local top = 0
        local area = h - top
        local colW = math.floor((w - 24) * 0.31)
        local midW = w - 2 * colW - 24
        if state.detail then
            -- every slot in one column, the list beside it
            local shown = {}
            for _, id in ipairs(ALL) do shown[#shown + 1] = plan.rows[id] end
            local pitch = math.floor(math.max(28, math.min(52, (h - top) / #shown)))
            for _, b in pairs(plan.rows) do b:Hide() end
            for k, b in ipairs(shown) do
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", 0, -(top + (k - 1) * pitch))
                b:SetWidth(colW); b:Size(pitch - 4, pitch < 44, true); b:Show()
            end
            mid:Hide()
            det:ClearAllPoints()
            det:SetPoint("TOPLEFT", colW + 12, -top); det:SetPoint("BOTTOMRIGHT", 0, 0)
            det:Show()
            local dw = w - colW - 12
            local half = math.floor((dw - 36) / 2)
            det.gain:ClearAllPoints(); det.gain:SetPoint("TOPRIGHT", det, "TOPLEFT", 14 + half, -52)
            det.name:SetPoint("RIGHT", det.gain, "LEFT", -10, 0)
            det.from:SetWidth(half); det.ench:SetWidth(half)
            det.cmpCap:ClearAllPoints(); det.cmpCap:SetPoint("TOPLEFT", 28 + half, -52)
            -- the compare lines end above the buttons and the hint (76 from the bottom)
            -- (and leave the search and two rows of the list: 14 + 32 + 2 × 40 above the 76)
            det.cmpRoom = math.max(2, math.floor(((h - top) - 72 - 14 - 32 - 80 - 76) / 17))
            for k, l in ipairs(det.cmp) do
                if k > det.cmpRoom then for _, fs in pairs(l) do fs:Hide() end end
                local y = -72 - (k - 1) * 17
                local x0 = 28 + half
                l.name:ClearAllPoints(); l.name:SetPoint("TOPLEFT", x0, y)
                l.now:ClearAllPoints(); l.now:SetPoint("TOPRIGHT", det, "TOPLEFT", x0 + half - 110, y)
                l.arrow:ClearAllPoints(); l.arrow:SetPoint("TOP", det, "TOPLEFT", x0 + half - 98, y)
                l.with:ClearAllPoints(); l.with:SetPoint("TOPRIGHT", det, "TOPLEFT", x0 + half - 56, y)
                l.diff:ClearAllPoints(); l.diff:SetPoint("TOPRIGHT", det, "TOPLEFT", x0 + half - 4, y)
            end
            det.placeList()
            det.suggest:ClearAllPoints(); det.suggest:SetPoint("BOTTOMLEFT", 12, 42)
            det.order:ClearAllPoints(); det.order:SetPoint("LEFT", det.suggest, "RIGHT", 8, 0)
            det.pending:ClearAllPoints(); det.pending:SetPoint("BOTTOMLEFT", 14, 16); det.pending:SetPoint("BOTTOMRIGHT", -14, 16)
            return
        end
        det:Hide()
        local pitch = math.floor(math.max(40, math.min(84, area / 9)))
        for k, b in ipairs(plan.left) do
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -(top + (k - 1) * pitch))
            b:SetWidth(colW); b:Size(pitch - 5); b:Show()
        end
        for k, b in ipairs(plan.right) do
            b:ClearAllPoints(); b:SetPoint("TOPRIGHT", 0, -(top + (k - 1) * pitch))
            b:SetWidth(colW); b:Size(pitch - 5); b:Show()
        end
        local bw = math.floor(math.min(colW, (w - 24) / 3))
        local x0 = math.floor((w - (3 * bw + 24)) / 2)
        for k, b in ipairs(plan.bottom) do
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", x0 + (k - 1) * (bw + 12), -(top + 8 * pitch))
            b:SetWidth(bw); b:Size(pitch - 5); b:Show()
        end
        mid:ClearAllPoints()
        mid:SetPoint("TOPLEFT", colW + 12, -top)
        mid:SetSize(midW, 8 * pitch - 6)
        mid:Show()
        local n = 0
        for _, s in ipairs(mid.specs) do if s.spec then n = n + 1 end end
        local sw = math.floor((midW - (math.max(1, n) - 1) * 4) / math.max(1, n))
        for k, s in ipairs(mid.specs) do
            s:ClearAllPoints(); s:SetPoint("TOPLEFT", (k - 1) * (sw + 4), 0); s:SetWidth(sw)
        end
        local head = 32
        -- under the numbers: the biggest upgrades one below the other (more of them in a
        -- high window, the model keeps its room), then where the plan drops
        local strip = plan.strip
        local tilesH = foreign() and 0 or 54
        -- (a low window: where the plan drops in one line)
        local room = 8 * pitch - 6 - head - tilesH - 82
        local low = room - 3 * 24 < 170
        strip.drops.Place(low)
        strip.shown = math.max(3, math.min(#strip.ups, math.floor((room - 240) / 24)))
        local stripH = 30 + strip.shown * 24 + (low and 26 or 46)
        strip:ClearAllPoints()
        strip:SetPoint("BOTTOMLEFT", 0, 0); strip:SetPoint("BOTTOMRIGHT", 0, 0); strip:SetHeight(stripH)
        strip:Show()
        mid.modelBox:ClearAllPoints()
        mid.modelBox:SetPoint("TOPLEFT", 0, -head); mid.modelBox:SetPoint("BOTTOMRIGHT", 0, stripH + 6 + tilesH)
        local tw = math.floor((midW - 12) / 4)
        for k, t in ipairs(mid.tiles) do
            t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", (k - 1) * (tw + 4), stripH + 6); t:SetSize(tw, 48)
        end
    end
    scroll:HookScript("OnSizeChanged", function() plan.layout() end)
end

local function drawStrip(plan, p, spec, gear, plain)
    local strip = plan.strip
    -- another class: nothing worn to compare with, the numbers are the items' whole worth
    strip.up.title = plain and L.BISM_WORTH_MOST or L.BISM_UPGRADE
    strip.up.cap:SetText(ns.Upper(strip.up.title))
    strip.pieces:SetShown(not plain)
    local function num(d) return ((d > 0 and not plain) and "+" or "") .. d end
    -- BiS pieces you have
    local have = p.worn + p.stored
    strip.pieces.value:SetText(Theme.HexColor(have > 0 and "good" or "text", tostring(have)) .. Theme.HexColor("textDim", " / " .. p.total))
    strip.pieces.tip = function()
        GameTooltip:AddDoubleLine(L.BISM_T_WORN, tostring(p.worn), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L.BISM_T_STORED, tostring(p.stored), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L.BISM_T_GET, tostring(p.get), 1, 1, 1, 1, 1, 1)
    end
    -- the biggest upgrades left
    local list = {}
    for _, id in ipairs(ALL) do
        local st = p.slots[id]
        if st.bis and st.status ~= "worn" and st.delta then list[#list + 1] = st end
    end
    table.sort(list, function(a, b) if a.delta ~= b.delta then return a.delta > b.delta end return a.id < b.id end)
    local up = strip.up
    for k, u in ipairs(strip.ups) do
        local st = k <= strip.shown and list[k] or nil
        u:SetShown(st ~= nil)
        u.slot, u.item = st and st.id, st and st.bis
        if st then
            u.icon:SetItem(st.bis)
            local d = math.floor(st.delta + 0.5)
            local info = Items.Info(st.bis)
            local c = info and info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
            local name = Items.NameText(st.bis) or slotName(st.id)
            u.text:SetText((c and (ns.QHex(c) .. name .. "|r") or name) .. Theme.HexColor("muted", "  " .. slotName(st.id)))
            u.gain:SetText(Theme.HexColor(plain and "text" or (d > 0 and "good" or "textDim"), num(d)))
        end
    end
    up.value:SetText(#list == 0 and Theme.HexColor("textDim", p.total > 0 and L.BISM_UP_NONE or "–") or "")
    up.tip = function()
        for k = 1, math.min(10, #list) do
            local st = list[k]
            local d = math.floor(st.delta + 0.5)
            GameTooltip:AddDoubleLine(slotName(st.id) .. "  " .. (Items.LinkText and Items.LinkText(st.bis) or Items.NameText(st.bis) or ""),
                num(d), 1, 1, 1, 0.4, 0.9, 0.4)
        end
        if #list == 0 then GameTooltip:AddLine(L.BISM_UP_NONE, 0.7, 0.7, 0.7) end
        GameTooltip:AddLine(plain and L.BISM_WORTH_TIP or L.BISM_GAIN_TIP, 0.7, 0.7, 0.7, true)
        if not plain then GameTooltip:AddLine(L.BISM_COLLECTED:format(p.worn, p.total), 0.6, 0.6, 0.6) end
    end
    -- where your BiS drops: the missing BiS per raid, with its bosses
    local byRaid, order = {}, {}
    for _, id in ipairs(ALL) do
        local st = p.slots[id]
        if st.bis and st.status == "get" then
            local boss, raid = ns.Bis.Source(st.bisEntry.i)
            local key = raid or L.BISM_OTHER
            if not byRaid[key] then byRaid[key] = { n = 0, items = {} }; order[#order + 1] = key end
            local x = byRaid[key]
            x.n = x.n + 1
            x.items[#x.items + 1] = { i = st.bisEntry.i, boss = boss }
        end
    end
    table.sort(order, function(a, b) if byRaid[a].n ~= byRaid[b].n then return byRaid[a].n > byRaid[b].n end return a < b end)
    plan.drops = { order = order, byRaid = byRaid }
    local dr = strip.drops
    if order[1] then
        local rest = #order - 1
        dr.value:SetText(order[1] .. "  " .. Theme.HexColor("good", L.BISM_N_ITEMS:format(byRaid[order[1]].n))
            .. (rest > 0 and Theme.HexColor("muted", "  " .. L.BISM_N_MORE:format(rest)) or ""))
    else
        dr.value:SetText(Theme.HexColor("textDim", p.total > 0 and L.BISM_DROPS_NONE or "–"))
    end
    dr.tip = function()
        for _, key in ipairs(order) do
            local x = byRaid[key]
            GameTooltip:AddLine(key .. "  " .. Theme.HexColor("good", L.BISM_N_ITEMS:format(x.n)), 1, 1, 1)
            for _, it in ipairs(x.items) do
                GameTooltip:AddDoubleLine("   " .. (Items.LinkText and Items.LinkText("item:" .. it.i) or Items.NameText(it.i) or ("#" .. it.i)), it.boss or "", 1, 1, 1, 0.6, 0.6, 0.6)
            end
        end
        if not order[1] then GameTooltip:AddLine(L.BISM_DROPS_NONE, 0.7, 0.7, 0.7) end
    end
end

local function drawDetail(plan, p, spec, gear, mine, plain)
    local det = plan.det
    local Bis = ns.Bis
    local st = p.slots[state.slot] or p.slots[15]
    state.slot = st.id
    det.slot:SetText(slotName(st.id) .. Theme.HexColor("textDim", "  ·  " .. Bis.SpecName(spec, true)))
    local weights = W.Get(spec)
    -- the item looked at: the one clicked, else the BiS of the slot
    local pickId = state.pick or (st.bisEntry and st.bisEntry.i)
    local pickItem = pickId and ("item:" .. pickId)
    local worn = st.worn
    local wornIds = {}
    for _, id in ipairs({ st.id, pairSlot(st.id) or 0 }) do
        local g = gear and (gear[id] or gear[tostring(id)])
        if g then wornIds[Bis.ItemId(g)] = true end
    end
    det.icon:SetItem(pickItem)
    if not pickItem and det.icon.SetEmpty then det.icon:SetEmpty() end
    if pickItem then
        local info = Items.Info(pickItem)
        local q = info and info.quality
        local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        local name = (info and info.name) or Items.NameText(pickItem) or ("#" .. pickId)
        det.name:SetText(c and (ns.QHex(c) .. name .. "|r") or name)
        local status
        if plain then status = ""
        elseif wornIds[pickId] then status = Theme.HexColor("good", L.BISM_ST_WORN)
        elseif mine and inBags(pickId) > 0 then status = Theme.HexColor("lapis", L.BISM_ST_STORED)
        else status = Theme.HexColor("warn", L.BISM_ST_GET) end
        det.status:SetText(status .. Theme.HexColor("textDim", "  " .. Bis.TierText(Bis.TierFor(pickId, spec))))
        local boss, raid = Bis.Source(pickId)
        det.from:SetText((raid or boss) and ((raid or "") .. (raid and boss and " · " or "") .. (boss or "")) or Theme.HexColor("muted", L.BISM_NO_SOURCE))
        local want = W.Score(pickItem, spec, weights)
        if want then
            local d = want - (plain and 0 or wornScore(gear, st.id, pickItem, spec, weights))
            local r = math.floor(d + (d >= 0 and 0.5 or -0.5))
            det.gain:SetText(Theme.HexColor(r > 0 and "good" or (r < 0 and "bad" or "textDim"), (r > 0 and "+" or "") .. r))
        else
            det.gain:SetText(Theme.HexColor("muted", "?"))
        end
    else
        det.name:SetText(Theme.HexColor("muted", st.blocked and L.BISM_OFF_BLOCKED or L.BIS_MY_EMPTY_SLOT)); det.status:SetText(""); det.from:SetText(""); det.gain:SetText("")
    end
    -- (the item's own line in the slot's list, for its enchant)
    local pickEntry
    for _, e in ipairs(st.entries or {}) do if e.i == pickId then pickEntry = e end end
    det.ench.spec, det.ench.entry = spec, pickEntry or st.bisEntry
    local line = pickItem and ns.Enchants.Line(spec, det.ench.entry)
    if pickItem and not line and ns.Enchants.MenuEntry(spec, det.ench.entry) then line = Theme.HexColor("muted", L.ENCH_NONE) end
    det.ench:SetShown(line ~= nil)
    det.ench.text:SetText(line or "")
    -- compared with what is worn: the stats either item has, weighted ones first
    local a = (worn and not plain) and W.ItemStats(worn) or {}
    local b = pickItem and W.ItemStats(pickItem) or {}
    local keys = {}
    for _, s in ipairs(W.STATS) do
        local k = s[1]
        if (a[k] or 0) ~= 0 or (b[k] or 0) ~= 0 then keys[#keys + 1] = k end
    end
    table.sort(keys, function(x, y)
        local wx, wy = W.WeightOf(weights, x) > 0, W.WeightOf(weights, y) > 0
        if wx ~= wy then return wx end
        return false
    end)
    det.cmpCap:SetShown(#keys > 0)
    -- (only as many lines as fit above the buttons; the sorted list puts the big differences first)
    local room = det.cmpRoom or #det.cmp
    det.nCmp = math.min(#keys, #det.cmp, room)
    det.placeList()
    for k, l in ipairs(det.cmp) do
        local key = k <= room and keys[k] or nil
        for _, fs in pairs(l) do fs:SetShown(key ~= nil) end
        if key then
            local x, y = a[key] or 0, b[key] or 0
            local on = W.WeightOf(weights, key) > 0
            l.name:SetText(Theme.HexColor(on and "text" or "textDim", W.LABEL[key]))
            l.now:SetText(W.FormatStat(key, x)); l.with:SetText(W.FormatStat(key, y))
            local d = y - x
            l.diff:SetText(d == 0 and "" or Theme.HexColor(d > 0 and "good" or "bad", (d > 0 and "+" or "") .. W.FormatStat(key, d)))
        end
    end
    -- the list (search: name)
    local myItems = {}
    if mine then
        for _, x in ipairs(Bis.MySuggestions()) do if x.st == "open" and x.item then myItems[x.item] = true end end
    end
    local q = (state.query or ""):lower()
    local rows = {}
    for _, e in ipairs(st.entries or {}) do
        local name = (Items.NameText(e.i) or ""):lower()
        if q == "" or name:find(q, 1, true) then
            local sc = W.Score(e.i, spec, weights)
            rows[#rows + 1] = { key = tostring(e.i), e = e, tier = Bis.TierFor(e.i, spec), worn = not plain and wornIds[e.i] or nil,
                stored = mine and not wornIds[e.i] and inBags(e.i) > 0 or nil, mine = myItems[e.i],
                gain = sc and (sc - (plain and 0 or wornScore(gear, st.id, e.i, spec, weights))) or nil }
        end
    end
    -- (places count in the whole list: a weapon plan shows only a part of it)
    local place, full = {}, MyBis.SlotEntries(spec, st.id)
    for k, e in ipairs(full) do place[e.i] = k end
    for k, r in ipairs(rows) do r.k, r.n = place[r.e.i] or k, #full end
    det.list:SetRows(rows)
    det.list:SetEmptyText(q ~= "" and L.BISM_SEARCH_NONE or (st.blocked and L.BISM_OFF_BLOCKED) or L.BIS_MY_EMPTY_SLOT)
    local canSuggest = mine and not foreign()
    det.suggest:SetShown(canSuggest); det.order:SetShown(canSuggest and #(st.entries or {}) > 1); det.hint:SetShown(canSuggest)
    -- my newest suggestion for this slot
    local pending
    if canSuggest then
        for _, x in ipairs(Bis.MySuggestions()) do
            if x.spec == spec and x.slot and Bis.INV[x.slot] then
                for _, id in ipairs(Bis.INV[x.slot]) do if id == st.id then pending = pending or x end end
            end
        end
    end
    det.pending:SetShown(pending ~= nil)
    if pending then
        local when = (ns.Now() - (pending.t or 0)) < 86400 and L.BIS_TODAY or Bis.Ago(pending.t)
        local label = pending.st == "done" and Theme.HexColor("good", L.BIS_MY_DONE) or (pending.st == "dismissed" and Theme.HexColor("muted", L.BIS_MY_DISMISSED))
            or Theme.HexColor("warn", L.BIS_MY_PENDING)
        local what = (pending.item and (Items.NameText(pending.item) or ("#" .. pending.item)) or "") .. " " ..
            (({ bis = L.BIS_SUG_AS_BIS, alt = L.BIS_SUG_AS_ALT, order = L.BIS_SUG_ORDER, new = L.BIS_SUG_NEW })[pending.kind] or "")
        det.pending:SetText(label .. Theme.HexColor("textDim", " · " .. L.BIS_MY_PENDING_TEXT:format(when, what)))
    end
end

local function drawPlan()
    local Bis = ns.Bis
    local plan = view.plan
    local spec = specOf()
    local plain = foreign()
    local gear = gearOf()
    local key = who()
    local mine = isMe() and not plain
    local has = Bis.HasData() and spec and Bis.HasList(spec) or false
    plan.classDD:Refresh()
    plan.classDD:SetShown(isMe())
    plan.placeTop()
    plan.back:SetShown(not isMe())
    plan.whoLine:SetShown(not isMe())
    if not isMe() then
        plan.whoLine:SetText(ns.ColorName(Names.Display(key), Bis.ClassOf(key)) .. Theme.HexColor("textDim", " · " .. (spec and Bis.SpecName(spec, true) or "?")))
    end
    plan.hint:SetText(plain and L.BISM_FOREIGN or "")
    local d = Bis.Data()
    -- the shown phase lit; the live one and kept earlier ones can be clicked
    local live = Bis.PhaseNumber(Bis.LiveData())
    local cur = Bis.PhaseNumber(d)
    local kept = Bis.Phases()
    plan.phase:SetShown(d ~= nil)
    plan.phase.cur = cur
    for k, b in ipairs(plan.phase.dots) do
        local on = k == cur
        b.live, b.open = k == live, k == live or kept[k] ~= nil
        b:SetBackdropColor(Theme.Color(on and "accent" or "input"))
        b:SetAlpha((on or b.open) and 1 or 0.4)
        b:SetBackdropBorderColor(Theme.Color(on and "accent" or (b.open and "border" or "borderDim")))
        b.n:SetTextColor(Theme.Color(on and "text" or (b.open and "text" or "muted")))
        b.tip = (on and b.live and L.BISM_PHASE_NOW:format(d.phaseName or ("Phase " .. k)))
            or (on and L.BISM_PHASE_OLD)
            or (b.live and L.BISM_PHASE_BACK)
            or (b.open and L.BISM_PHASE_LOOK)
            or (live and k > live and L.BISM_PHASE_LATER)
            or L.BISM_PHASE_NONE
    end
    -- the weapon plan: buttons only when the lists give a choice
    local mode, modes, bestMode = weaponMode(spec)
    for _, s in ipairs(plan.weapons) do
        local there = false
        for _, m in ipairs(modes) do if m == s.mode then there = true end end
        s:SetShown(has and #modes > 1 and there)
        s.picked, s.best = s.mode == mode, s.mode == bestMode
        s:SetText(Theme.HexColor(s.picked and "text" or "muted", L["BISM_WPN_" .. s.mode:upper() .. "_SHORT"]))
        if s.SetBackdropBorderColor then s:SetBackdropBorderColor(Theme.Color(s.picked and "accent" or "borderDim")) end
        s:SetAlpha(s.picked and 1 or 0.55)
    end
    -- (again now that the circles know which can be clicked: a narrow window shows only those)
    plan.placeTop()
    -- spec tabs
    local mid = plan.mid
    local specs = Bis.ClassSpecs(classShown()) or {}
    local canSet = plain or isMe() or Bis.MayImport()
    for k, s in ipairs(mid.specs) do
        local sp = specs[k]
        s.spec = sp
        s:SetShown(sp ~= nil and canSet)
        if sp then
            -- the picked spec bright with an accent edge, the others greyed out
            local on = sp == spec
            local icon = Bis.SpecIcon(sp, 16)
            if not on then icon = icon:gsub("(:5:59:5:59)|t", "%1:120:120:120|t") end
            s:SetText(icon .. "  " .. Theme.HexColor(on and "text" or "muted", Bis.SpecName(sp)) .. (Bis.HasList(sp) and "" or Theme.HexColor("muted", " *")))
            if s.SetBackdropBorderColor then s:SetBackdropBorderColor(Theme.Color(on and "accent" or "borderDim")) end
            s.picked = on
            s:SetAlpha(on and 1 or 0.55)
            s.tip = Bis.HasList(sp) and nil or L.BIS_NO_LIST
        end
    end
    local p = MyBis.Plan(spec, gear, mine, mode)
    MyBis.lastPlan = p
    for id, b in pairs(plan.rows) do b:Set(not NOLIST[id] and has and p.slots[id] or nil, plain) end
    mid.empty:SetShown(not has)
    if not Bis.HasData() then mid.empty:SetText(L.BIS_MY_NO_DATA)
    elseif not has then mid.empty:SetText(L.BIS_MY_NO_LIST:format(spec and Bis.SpecName(spec, true) or "?")) end
    mid.modelBox:SetShown(has)
    for _, t in ipairs(mid.tiles) do t:SetShown(has and not plain) end
    mid.tiles[1].value:SetText(tostring(p.worn)); mid.tiles[2].value:SetText(tostring(p.stored))
    mid.tiles[3].value:SetText(tostring(p.get)); mid.tiles[4].value:SetText(tostring(p.open))
    mid.tiles[1].value:SetTextColor(Theme.Color("good"))
    mid.tiles[3].value:SetTextColor(Theme.Color(p.get > 0 and "warn" or "text"))
    plan.layout()
    if not has then
        plan.strip:Hide()
        plan.det:Hide()
        return
    end
    -- the model: the plan (the eye: what is worn); only this model is dressed
    if not state.detail and mid.model.Load then
        local dress
        if not state.showWorn then
            dress = {}
            if not plain then for slot = 1, 19 do dress[slot] = gear and gear[slot] or nil end end
            for id, st in pairs(p.slots) do if st.bis then dress[id] = st.bis end end
            -- weapons like the game shows them: a hunter only the ranged weapon,
            -- everybody else no ranged slot, and a two-hander without off hand
            if classShown() == "HUNTER" then
                dress[16], dress[17] = nil, nil
            else
                dress[18] = nil
                if dress[16] and MyBis.WeaponKind(dress[16]) == "2h" then dress[17] = nil end
            end
        end
        local mkey = plain and Names.Me() or key
        pcall(mid.model.Load, mid.model, mkey, (not plain) and gear or nil, nil, ns.Database.Member(mkey), dress)
    end
    mid.eye:SetAlpha(state.showWorn and 1 or 0.55)
    if state.detail then
        drawDetail(plan, p, spec, gear, mine, plain)
    else
        drawStrip(plan, p, spec, gear, plain)
    end
end

---------------------------------------------------------------------------
-- Raiders · My suggestions (as before)
---------------------------------------------------------------------------
function buildRaiders(body)
    local raiders = CreateFrame("Frame", nil, body)
    raiders:SetAllPoints()
    body.raiders = raiders
    raiders.hint = UI.Text(raiders, 11, "muted", "LEFT")
    raiders.hint:SetPoint("TOPLEFT", 4, 0)
    raiders.hint:SetText(L.BIS_MY_RAIDERS_HINT)
    raiders.list = UI.List(raiders, {
        rowHeight = 30,
        columns = {
            { key = "name", title = L.LCX_COL_PLAYER, width = 180, text = function(r) return ns.ColorName(Names.Display(r.key), r.class) end,
              sort = function(r) return Names.Display(r.key) end },
            { key = "spec", title = L.BIS_MY_SPEC, width = 170, text = function(r)
                  return r.spec and (ns.Bis.SpecName(r.spec, true) .. (ns.Bis.HasList(r.spec) and "" or Theme.HexColor("muted", " " .. L.BIS_NO_LIST))) or "–"
              end, sort = function(r) return r.spec or "" end },
            { key = "bis", title = L.BIS_MY_WORN, flex = true, text = function(r)
                  return r.gear and (r.bis .. " / " .. r.total) or Theme.HexColor("muted", L.BIS_STATUS_NOGEAR)
              end, sort = function(r) return r.bis or -1 end },
        },
        onClick = function(r)
            state.class, state.detail = nil, false
            view.bar:Select("plan")
            state.who = r.key
            MyBis.Refresh()
        end,
    })
    raiders.list:SetPoint("TOPLEFT", 0, -22)
    raiders.list:SetPoint("BOTTOMRIGHT", 0, 0)
end

-- the raiders' counts are kept until their gear, spec, the lists or the weights
-- change (17 slots × every raider took about 150 ms per open)
local raiderCache, raiderGen = {}, 0
ns.On("LG_BIS", function() raiderGen = raiderGen + 1 end)
ns.On("LG_BIS_WEIGHTS", function() raiderGen = raiderGen + 1 end)
local function gearSig(gear)
    if not gear then return "" end
    local t = {}
    for k, v in pairs(gear) do t[#t + 1] = tostring(k) .. "=" .. tostring(v) end
    table.sort(t)
    return table.concat(t, ",")
end
local function drawRaiders()
    local Bis = ns.Bis
    local rows = {}
    local function add(key, class)
        if not key then return end
        local spec = Bis.SpecOf(key, class)
        local gear = Bis.GearOf(key)
        local r = { key = key, class = class or Bis.ClassOf(key), spec = spec, gear = gear ~= nil, bis = 0, total = 0 }
        local sig = raiderGen .. "|" .. tostring(spec) .. "|" .. tostring(state.phase) .. "|" .. gearSig(gear)
        local c = raiderCache[key]
        if c and c.sig == sig and not Names.Same(key, Names.Me()) then
            r.bis, r.total = c.bis, c.total
            rows[#rows + 1] = r
            return
        end
        if spec and Bis.HasList(spec) then
            for _, id in ipairs(ALL) do
                local st = MyBis.SlotState(spec, gear or {}, id)
                if #st.entries > 0 then
                    r.total = r.total + 1
                    if st.kind == "bis" then r.bis = r.bis + 1 end
                end
            end
        end
        raiderCache[key] = { sig = sig, bis = r.bis, total = r.total }
        rows[#rows + 1] = r
    end
    if IsInGroup() then
        for unit, key in ns.GroupUnits() do
            local _, class = ns.Call(UnitClass, unit)
            add(key, class)
        end
    else
        add(Names.Me())
        for key, m in pairs(ns.Database.Guild().members or {}) do
            if not Names.Same(key, Names.Me()) and type(m) == "table" and (m.g or m.insp) then add(key, m.c) end
        end
    end
    view.raiders.list:SetRows(rows)
end

function buildSugg(body)
    local sugg = CreateFrame("Frame", nil, body)
    sugg:SetAllPoints()
    body.sugg = sugg
    sugg.list = UI.List(sugg, {
        rowHeight = 44, noSort = true,
        columns = {
            { key = "when", title = "", width = 90, text = function(x) return Theme.HexColor("textDim", ns.Bis.Ago(x.t)) end },
            { key = "what", title = L.BIS_SUGGESTIONS, flex = true, icon = function(x) return x.item and Items.Icon(x.item) or nil end,
              text = function(x) return ns.Bis.SuggestionText(x) end },
            { key = "st", title = "", width = 150, align = "RIGHT", text = function(x)
                  if x.st == "done" then return Theme.HexColor("good", L.BIS_MY_DONE) end
                  if x.st == "dismissed" then return Theme.HexColor("muted", L.BIS_MY_DISMISSED) end
                  return Theme.HexColor("warn", L.BIS_MY_PENDING)
              end },
        },
        onClick = function(x, button)
            if button == "RightButton" then
                UI.ContextMenu({ { text = L.BUG_DELETE, func = function() ns.Bis.DeleteSuggestion(x.id) end } })
            end
        end,
    })
    sugg.list:SetPoint("TOPLEFT", 0, 0)
    sugg.list:SetPoint("BOTTOMRIGHT", 0, 0)
    sugg.list:SetEmptyText(L.BIS_MY_SUGG_NONE)
end

---------------------------------------------------------------------------
-- Weights
---------------------------------------------------------------------------
function buildWeights(body)
    -- (scrolls in a low window: the stats and the note below them)
    local outer = CreateFrame("Frame", nil, body)
    outer:SetAllPoints()
    local scroll, wv = UI.ScrollArea(outer)
    scroll:SetAllPoints()
    outer.wv = wv
    body.weights = outer
    wv.title = UI.Text(wv, 14, "text", "LEFT", nil, true)
    wv.title:SetPoint("TOPLEFT", 0, -4)
    wv.sub = UI.Text(wv, 11, "textDim", "LEFT")
    wv.sub:SetPoint("TOPLEFT", 0, -24)
    wv.sub:SetText(L.BISM_W_SUB)
    wv.reset = UI.Button(wv, L.BISM_W_RESET, 100, 26, function()
        if wv.spec then W.Reset(wv.spec); MyBis.Refresh() end
    end, "rotate-ccw")
    wv.reset:SetPoint("TOPRIGHT", 0, 0)
    wv.export = UI.Button(wv, L.BISM_W_EXPORT, 100, 26, function()
        local lines = {}
        for _, s in ipairs(ns.Bis.ClassSpecs(classShown()) or {}) do lines[#lines + 1] = W.Export(s) end
        ns.Share.ShowText(L.BISM_W_EXPORT, L.BISM_W_EXPORT_HINT, table.concat(lines, "\n"))
    end, "share-2")
    wv.export:SetPoint("RIGHT", wv.reset, "LEFT", -8, 0)
    wv.import = UI.Button(wv, L.BISM_W_IMPORT, 100, 26, function()
        ns.Share.Prompt(L.BISM_W_IMPORT, L.BISM_W_IMPORT_HINT, L.BISM_W_IMPORT, function(text)
            local done = W.Import(text)
            ns.Print(#done > 0 and L.BISM_W_IMPORTED:format(table.concat(done, ", ")) or L.BISM_W_IMPORT_NONE)
            MyBis.Refresh()
        end)
    end, "arrow-down-left")
    wv.import:SetPoint("RIGHT", wv.export, "LEFT", -8, 0)
    wv.specs = {}
    for k = 1, 4 do
        wv.specs[k] = UI.Button(wv, "", 150, 28, function(self) wv.spec = self.spec; MyBis.Refresh() end)
    end
    wv.cells = {}
    for k, s in ipairs(W.STATS) do
        local c = CreateFrame("Frame", nil, wv)
        c:SetHeight(28)
        c.label = UI.Text(c, 11.5, "textDim", "LEFT")
        c.label:SetPoint("LEFT", 0, 0)
        c.label:SetText(s[2] .. (s[3] and "  %" or ""))
        c.edit = UI.EditBox(c, 64, 24)
        c.edit:SetPoint("RIGHT", 0, 0)
        c.edit:SetJustifyH("CENTER")
        c.key = s[1]
        c.edit.onCommit = function(self)
            if not wv.spec or not W.MayEdit() then return end
            local v = tonumber((((self:GetText() or ""):gsub(",", "."))))
            if v then W.Set(wv.spec, c.key, v) end
            MyBis.Refresh()
        end
        wv.cells[k] = c
    end
    wv.note = UI.Text(wv, 10.5, "muted", "LEFT")
    wv.note:SetWordWrap(true)
    wv.note:SetText(L.BISM_W_NOTE)
    function wv.layout()
        local w = wv:GetWidth() or 0
        if w < 200 then return end
        local x = 0
        for _, b in ipairs(wv.specs) do
            b:ClearAllPoints()
            if b.spec then b:SetPoint("TOPLEFT", x, -50); x = x + (b:GetWidth() or 150) + 6 end
        end
        local cols = 4
        local cw = math.floor((w - (cols - 1) * 24) / cols)
        local rows = math.ceil(#wv.cells / cols)
        for k, c in ipairs(wv.cells) do
            local col, row = math.floor((k - 1) / rows), (k - 1) % rows
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", col * (cw + 24), -(94 + row * 32))
            c:SetWidth(cw - 10)
        end
        wv.note:ClearAllPoints()
        wv.note:SetPoint("TOPLEFT", 0, -(94 + rows * 32 + 12)); wv.note:SetWidth(w)
        local need = 94 + rows * 32 + 12 + math.ceil(wv.note:GetStringHeight() or 14) + 8
        local h = outer:GetHeight() or 0
        wv:SetHeight(math.max(h, need))
        if need <= h and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
        if scroll.UpdateBar then scroll.UpdateBar() end
    end
    wv:SetScript("OnSizeChanged", wv.layout)
    outer:HookScript("OnSizeChanged", wv.layout)
end

local function drawWeights()
    local wv, Bis = view.weights.wv, ns.Bis
    local specs = Bis.ClassSpecs(classShown()) or {}
    local ok = false
    for _, s in ipairs(specs) do if s == wv.spec then ok = true end end
    if not ok then wv.spec = specOf() or specs[1] end
    for k, b in ipairs(wv.specs) do
        local s = specs[k]
        b.spec = s
        b:SetShown(s ~= nil)
        if s then
            b:SetText(Bis.SpecIcon(s, 16) .. "  " .. Bis.SpecName(s) .. (W.IsChanged(s) and Theme.HexColor("warn", "  *") or ""))
            b:SetWidth(math.max(120, (b.label and b.label:GetStringWidth() or 90) + 34))
            if b.SetBackdropBorderColor then b:SetBackdropBorderColor(Theme.Color(s == wv.spec and "accent" or "border")) end
        end
    end
    wv.title:SetText(wv.spec and L.BISM_W_TITLE:format(Bis.SpecName(wv.spec, true)) or "")
    -- the loot council changes them for the guild; everyone else looks
    local may = W.MayEdit()
    wv.reset:SetShown(may); wv.import:SetShown(may)
    local by, t = wv.spec and W.ChangedBy(wv.spec)
    local who = by and L.BISM_W_BY:format(Names.Display(by), Bis.Ago(t)) or L.BISM_W_DEFAULTS
    wv.sub:SetText((may and L.BISM_W_SUB or L.BISM_W_SUB_VIEW) .. "  " .. Theme.HexColor("muted", who))
    local w = wv.spec and W.Get(wv.spec) or {}
    for _, c in ipairs(wv.cells) do
        local v = w[c.key] or 0
        if not c.edit:HasFocus() then c.edit:SetText((("%.2f"):format(v):gsub("%.?0+$", ""))) end
        c.label:SetTextColor(Theme.Color(v > 0 and "text" or "textDim"))
        c.edit:EnableMouse(may)
        if c.edit.SetEnabled then c.edit:SetEnabled(may) end
        if not may and c.edit:HasFocus() then c.edit:ClearFocus() end
        c.edit:SetAlpha(may and 1 or 0.75)
    end
    wv.layout()
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local SOUNDS = { { value = "warning", text = "Raid warning", id = 8959 }, { value = "ready", text = "Ready check", id = 8960 },
    { value = "level", text = "Level up", id = 888 }, { value = "none", text = "None" } }
MyBis.SOUNDS = SOUNDS

function buildSettings(body)
    local sv = CreateFrame("Frame", nil, body)
    sv:SetAllPoints()
    body.settings = sv
    local y = 0
    local function cap(text)
        local t = UI.Text(sv, 11, "accent", "LEFT", nil, true)
        t:SetPoint("TOPLEFT", 0, -y)
        t:SetText(text)
        y = y + 26
    end
    local function row(label, control, tip)
        local r = CreateFrame("Frame", nil, sv, "BackdropTemplate")
        UI.Round(r, 3, true)
        UI.Skin(r, "row", "borderDim")
        r:SetHeight(40)
        r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", sv, "TOP", -6, -y)
        r.label = UI.Text(r, 12, "text", "LEFT")
        r.label:SetPoint("LEFT", 14, 0)
        r.label:SetText(label)
        control:SetParent(r)
        control:ClearAllPoints()
        control:SetPoint("RIGHT", -14, 0)
        if tip then
            r:EnableMouse(true)
            r:SetScript("OnEnter", function(self) UI.Tooltip(self, label, { tip }) end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        y = y + 46
        return r
    end
    cap(L.BISM_S_ALERTS)
    sv.alert = UI.Toggle(sv, function() return cfg().alert ~= false end, function(v) cfg().alert = v end)
    row(L.BISM_S_ALERT, sv.alert, L.BISM_S_ALERT_TIP)
    sv.center = UI.Toggle(sv, function() return cfg().center ~= false end, function(v) cfg().center = v end)
    row(L.BISM_S_CENTER, sv.center, L.BISM_S_CENTER_TIP)
    sv.sound = UI.Dropdown(sv, 180, function() return SOUNDS end, function() return cfg().sound or "warning" end, function(v)
        cfg().sound = v
        for _, s in ipairs(SOUNDS) do if s.value == v and s.id and PlaySound then pcall(PlaySound, s.id, "Master") end end
    end)
    row(L.BISM_S_SOUND, sv.sound)
    y = y + 8
    cap(L.BISM_S_OPEN)
    sv.keyText = UI.Text(sv, 12, "text", "RIGHT")
    sv.keyText:SetSize(220, 20)
    row(L.BISM_S_KEY, sv.keyText, L.BISM_S_KEY_TIP)
end

local function drawSettings()
    local sv = view.settings
    for _, c in ipairs({ sv.alert, sv.center, sv.sound }) do if c.Refresh then c:Refresh() end end
    local k = ns.Keys and ns.Keys.Text and ns.Keys.Text("BISMANAGER")
    sv.keyText:SetText(k or Theme.HexColor("muted", L.BISM_S_NO_KEY))
end

---------------------------------------------------------------------------
-- Refresh, open
---------------------------------------------------------------------------
local function visible() return host and host:IsVisible() and (host.inWindow and win:IsShown() or (not host.inWindow and pageContent and pageContent:IsShown())) end

function MyBis.Refresh()
    if not visible() then return end
    -- Raiders: only for the loot council and the officers
    local lc = ns.Bis.MayImport()
    view.bar:SetTabShown("raiders", lc)
    if not lc and (state.tab == "raiders" or state.who) then
        state.who = nil
        if state.tab == "raiders" then view.bar:Select("plan"); return end
    end
    local tab = state.tab
    -- an earlier phase only while drawing (everything else keeps the live lists)
    state.phase = ns.Bis.ViewPhase(state.phase)
    view.planFrame:SetShown(tab == "plan")
    view.raiders:SetShown(tab == "raiders")
    view.sugg:SetShown(tab == "sugg")
    view.weights:SetShown(tab == "weights")
    view.settings:SetShown(tab == "settings")
    local n = 0
    for _, x in ipairs(ns.Bis.MySuggestions()) do if x.st == "open" then n = n + 1 end end
    local btn = view.bar.buttons and view.bar.buttons[3]
    if btn and btn.SetText then btn:SetText(n > 0 and L.BIS_MY_TAB_SUGG:format(n) or L.BIS_MY_TAB_SUGG0) end
    local ok, err = pcall(function()
        if tab == "plan" then drawPlan()
        elseif tab == "raiders" then drawRaiders()
        elseif tab == "sugg" then view.sugg.list:SetRows(ns.Bis.MySuggestions())
        elseif tab == "weights" then drawWeights()
        else drawSettings() end
    end)
    ns.Bis.ViewPhase(nil)
    if not ok then error(err, 0) end
end

-- the own window (the button on the page)
function MyBis.Open()
    if not win then createWindow() end
    win:Show()
    MyBis.Refresh()
end
function MyBis.Toggle()
    if win and win:IsShown() then win:Hide() else MyBis.Open() end
end
function MyBis.Window() return win end
-- the key: the own window when it is open, else the page in the main window
function MyBis.Key()
    if MyBis.InWindow() then win:Hide(); return end
    if ns.Window.IsShown("mybis") then ns.Window.Toggle(); return end
    ns.Window.Show("mybis")
end
function MyBis.InWindow() return host and host.inWindow and win and win:IsShown() or false end

-- opens the plan of someone (Raiders, council window); nil: your own –
-- in its own window when that is open, else on the page
function MyBis.Show(key)
    if not host then buildHost() end
    state.class, state.detail, state.pick = nil, false, nil
    if not MyBis.InWindow() then ns.Window.Show("mybis") end
    view.bar:Select("plan")
    state.who = key and not Names.Same(key, Names.Me()) and key or nil
    MyBis.Refresh()
end

UI.AddPage("mybis", L.BIS_MY, 41, function(content, page)
    pageContent = content
    if not host then buildHost() end
    -- shown on the page while the BiS Manager is in its own window
    content.away = CreateFrame("Frame", nil, content)
    content.away:SetAllPoints()
    content.away:Hide()
    local t = UI.Text(content.away, 13, "textDim", "CENTER")
    t:SetPoint("CENTER", 0, 20)
    t:SetText(L.BISM_AWAY)
    local back = UI.Button(content.away, L.BISM_DOCK, 170, 28, function() if win then win:Hide() end end, "chevron-left")
    back:SetPoint("TOP", t, "BOTTOM", 0, -14)
    if not MyBis.InWindow() then dock(content, false) else content.away:Show() end
    page.OnShow = function() if not MyBis.InWindow() then dock(content, false) end; MyBis.Refresh() end
end, { section = "raid", icon = "star", module = "council" })

local function later(s) ns.Debounce("bismanager", s or 0.2, MyBis.Refresh) end
ns.On("LG_BIS", function() later(0.2) end)
ns.On("LG_ITEMS", function() later(0.3) end)
ns.On("LG_BIS_WEIGHTS", function() later(0.1) end)
ns.On("PLAYER_EQUIPMENT_CHANGED", function() later(0.5) end)
ns.On("BAG_UPDATE_DELAYED", function() if visible() then later(0.5) end end)
ns.On("GET_ITEM_INFO_RECEIVED", function() if visible() then later(0.4) end end)

---------------------------------------------------------------------------
-- The alert when a BiS item of yours drops (loot window, roll, council)
---------------------------------------------------------------------------
local alerted = {}
function MyBis.CheckDrop(item, test)
    local c = cfg()
    if c.alert == false and not test then return false end
    local Bis = ns.Bis
    local id = idOf(item)
    local spec = Bis.SpecOf(Names.Me())
    if not id or not spec or not Bis.HasList(spec) then return false end
    if Bis.TierFor(id, spec) ~= "p1" then return false end
    if not test then
        local gear = Bis.GearOf(Names.Me())
        for _, g in pairs(gear or {}) do if idOf(g) == id then return false end end
        if inBags(id) > 0 then return false end
        if alerted[id] and GetTime() - alerted[id] < 300 then return false end
    end
    alerted[id] = GetTime()
    local name = Items.LinkText and Items.LinkText("item:" .. id) or Items.NameText(id) or ("#" .. id)
    UI.Toast(L.BISM_ALERT_KICKER, L.BISM_ALERT:format(name), Items.Icon(id),
        { kicker = L.BISM_ALERT_KICKER, style = "highlight", duration = 12, force = true, sample = test or nil })
    if c.center ~= false and RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, L.BISM_ALERT:format(name), ChatTypeInfo["RAID_WARNING"])
    end
    for _, s in ipairs(SOUNDS) do
        if s.value == (c.sound or "warning") and s.id and PlaySound then pcall(PlaySound, s.id, "Master") end
    end
    return true
end
ns.On("LOOT_OPENED", function()
    if not GetNumLootItems then return end
    for i = 1, ns.Call(GetNumLootItems) or 0 do
        local link = ns.Call(GetLootSlotLink, i)
        if link then MyBis.CheckDrop(link) end
    end
end)
ns.On("START_LOOT_ROLL", function(_, rollID)
    local link = rollID and GetLootRollItemLink and ns.Call(GetLootRollItemLink, rollID)
    if link then MyBis.CheckDrop(link) end
end)
ns.On("LG_COUNCIL_START", function(_, s)
    if not s or s.test then return end
    for _, it in ipairs(s.items or {}) do if it.s then MyBis.CheckDrop(it.s) end end
end)

-- the look check (Debug › Look, /lg test shots bis, part of /lg test raidcheck):
-- every tab of the BiS Manager, a slot's list, the own window, the raid recap
if ns.Shoot then
    ns.Shoot.AddSet("bis", "BiS Manager", function()
        local function tab(key, extra)
            return function()
                if win and win:IsShown() then win:Hide() end
                state.detail, state.pick, state.who, state.phase = false, nil, nil, nil
                view.bar:Select(key)
                if extra then extra() end
                MyBis.Refresh()
            end
        end
        local list = {
            { name = "bis-plan", page = "mybis", setup = tab("plan") },
            { name = "bis-slot", page = "mybis", setup = tab("plan", function() state.slot, state.detail = 1, true end) },
            { name = "bis-sugg", page = "mybis", setup = tab("sugg") },
            { name = "bis-weights", page = "mybis", setup = tab("weights") },
            { name = "bis-settings", page = "mybis", setup = tab("settings") },
        }
        if ns.Bis and ns.Bis.MayImport() then table.insert(list, 3, { name = "bis-raiders", page = "mybis", setup = tab("raiders") }) end
        list[#list + 1] = { name = "bis-window", setup = function() MyBis.Open(); view.bar:Select("plan") end,
            target = function() return win end, cleanup = function() if win then win:Hide() end end }
        -- the window to pick an enchant (officers and the council)
        if ns.Enchants.MayEdit() then
            list[#list + 1] = { name = "bis-enchant", setup = function()
                    local spec = specOf()
                    local e = MyBis.SlotEntries(spec, 5)[1]
                    if e then ns.Enchants.Open(spec, e) end
                end,
                target = function() return ns.Enchants.Window() end,
                cleanup = function() local f = ns.Enchants.Window(); if f then f:Hide() end end }
        end
        local R = ns.CommunityRaid
        if R and R.ShowRecap then
            list[#list + 1] = { name = "raid-recap", wait = 1.5, setup = function() if ns.Test and ns.Test.Awards then ns.Test.Awards() else R.ShowRecap(nil, true) end end,
                target = function() return R.RecapFrame and R.RecapFrame() end,
                cleanup = function() local f = R.RecapFrame and R.RecapFrame(); if f then f:Hide() end end }
        end
        list.done = function() if win and win:IsShown() then win:Hide() end; state.detail = false end
        return list
    end)
end
