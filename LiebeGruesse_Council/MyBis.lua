-- My BiS: your gear against the guild's list, like the character sheet of the player
-- profile – slots left and right of the 3D model, weapons below, a coloured ring per
-- slot (BiS worn, alternative worn, missing, not on the list). A click on a slot
-- shows its BiS and the alternatives with how far they are behind BiS and where they
-- drop; from there a raider suggests changes. Tabs: My gear · Raiders · My suggestions.
local _, ns = ...
local UI, Theme, L, Items, Names, Council = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names, ns.Council
local MyBis = {}
ns.MyBis = MyBis

local LEFT = { 1, 2, 3, 15, 5, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local BOTTOM = { 16, 17, 18 }
local SLOT_KEY = {}
for _, s in ipairs(Items.SLOTS) do SLOT_KEY[s.id] = s.key end
SLOT_KEY[4], SLOT_KEY[19] = SLOT_KEY[4] or "SHIRT", SLOT_KEY[19] or "TABARD"
local RING = { bis = { 0.50, 0.83, 0.43 }, alt = { 0.35, 0.66, 0.94 }, drop = { 0.95, 0.64, 0.23 }, none = { 0.49, 0.47, 0.45 } }

local state = { tab = "gear", who = nil, slot = 15, spec = nil }
MyBis.state = state

local function slotName(id)
    return L["SLOT_" .. (SLOT_KEY[id] or "")] or tostring(id)
end
MyBis.SlotName = slotName

---------------------------------------------------------------------------
-- What a slot shows: the entries of its lists (best per item), what is worn
---------------------------------------------------------------------------
-- the raid we are in (the "drops tonight" check)
local function zoneNow()
    local zone, kind = ns.Call(GetInstanceInfo)
    if kind ~= "raid" or type(zone) ~= "string" or zone == "" then return nil end
    return zone
end
function MyBis.DropsTonight(item)
    local zone = zoneNow()
    if not zone then return false end
    local _, raid = ns.Bis.Source(item)
    return raid ~= nil and raid == zone
end

-- the list for an inventory slot: every list slot that fills it, best entry per item,
-- BiS first, then by value (kept until the lists change; callers only read it)
local entryCache, entryIndex = {}, nil
function MyBis.SlotEntries(spec, invSlot)
    local Bis = ns.Bis
    Bis.SlotList(spec, "")   -- (the lists' index is there from here on)
    if entryIndex ~= Bis.index then entryCache, entryIndex = {}, Bis.index end
    local ck = tostring(spec) .. ":" .. tostring(invSlot)
    if entryCache[ck] then return entryCache[ck] end
    local best = {}
    for _, name in ipairs(Bis.SLOT_LISTS[invSlot] or {}) do
        for _, e in ipairs(Bis.SlotList(spec, name)) do
            local cur = best[e.i]
            if not cur or Bis.TierOrder(e) < Bis.TierOrder(cur) or (Bis.TierOrder(e) == Bis.TierOrder(cur) and Bis.ScoreOf(e) > Bis.ScoreOf(cur)) then
                best[e.i] = e
            end
        end
    end
    local out = {}
    for _, e in pairs(best) do out[#out + 1] = e end
    table.sort(out, function(a, b)
        local ta, tb = Bis.TierOrder(a), Bis.TierOrder(b)
        if ta ~= tb then return ta < tb end
        local sa, sb = Bis.ScoreOf(a), Bis.ScoreOf(b)
        if sa ~= sb then return sa > sb end
        return a.i < b.i
    end)
    if spec then entryCache[ck] = out end
    return out
end

---------------------------------------------------------------------------
-- Weapons: the lists have two-handers and one-handers in one list and the off
-- hand in another. A plan is one of: 2h (no off hand), off (one-hander + shield
-- or held item), dual (a one-hander in each hand)
---------------------------------------------------------------------------
local KIND = { INVTYPE_2HWEAPON = "2h", INVTYPE_WEAPON = "1h", INVTYPE_WEAPONMAINHAND = "1h", INVTYPE_WEAPONOFFHAND = "1h",
    INVTYPE_SHIELD = "off", INVTYPE_HOLDABLE = "off" }
-- 2h | 1h | off; nil: the game does not say (the item then fits every plan)
function MyBis.WeaponKind(item)
    local id = item and ns.Bis.ItemId(item)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not id or not instant then return nil end
    local _, _, _, loc = ns.Call(instant, id)
    return KIND[loc or ""]
end
MyBis.WEAPON_MODES = { "2h", "off", "dual" }
-- who can hold a weapon in each hand at all
local DUAL = { WARRIOR = true, ROGUE = true, HUNTER = true, SHAMAN = true }
local modeCache = {}
-- the plans a spec's lists allow, in the order above, and the one with the list's best weapon
function MyBis.WeaponModes(spec)
    if not spec then return {}, nil end
    local main = MyBis.SlotEntries(spec, 16)
    local c = modeCache[spec]
    if c and c.index == ns.Bis.index then return c.modes, c.best end
    local off = MyBis.SlotEntries(spec, 17)
    local has, known = {}, true
    for _, e in ipairs(main) do
        local k = MyBis.WeaponKind(e.i)
        if k then has["m" .. k] = true else known = false end
    end
    for _, e in ipairs(off) do
        local k = MyBis.WeaponKind(e.i)
        if k then has["o" .. k] = true else known = false end
    end
    local info = ns.Bis.SpecInfo(spec)
    local dual = not info or DUAL[info.class]
    local modes, set = {}, { ["2h"] = has.m2h, off = has.m1h and has.ooff, dual = dual and has.m1h and has.o1h }
    for _, m in ipairs(MyBis.WEAPON_MODES) do if set[m] then modes[#modes + 1] = m end end
    local best
    local top = main[1] and MyBis.WeaponKind(main[1].i)
    if top == "2h" then best = "2h"
    elseif top == "1h" then
        for _, e in ipairs(off) do
            local k = MyBis.WeaponKind(e.i)
            if k then best = k == "1h" and "dual" or "off"; break end
        end
    end
    if best and not set[best] then best = nil end
    if known then modeCache[spec] = { index = ns.Bis.index, modes = modes, best = best } end
    return modes, best
end
-- the entries of a weapon slot that fit the plan; blocked: a two-hander needs no off hand
function MyBis.WeaponEntries(spec, id, mode)
    local entries = MyBis.SlotEntries(spec, id)
    if (id ~= 16 and id ~= 17) or not mode then return entries end
    if id == 17 and mode == "2h" then return {}, true end
    -- (only one way to go: the whole list, as the website has it)
    if #(MyBis.WeaponModes(spec)) < 2 then return entries end
    local want = (id == 16 and (mode == "2h" and "2h" or "1h")) or (mode == "dual" and "1h" or "off")
    local out = {}
    for _, e in ipairs(entries) do
        local k = MyBis.WeaponKind(e.i)
        if k == nil or k == want then out[#out + 1] = e end
    end
    return out
end

-- one slot: the BiS of the slot (not what is worn) and whether it is worn already
--   { id, worn, entry (of the worn item), tier (of the worn item), bis (itemString), owned,
--     kind = bis (worn) | alt (missing, an alternative worn) | none (missing), text }
-- Rings and trinkets: the first slot shows the first BiS, the second slot the second one.
-- mode: the weapon plan (see above), nil = the one with the list's best weapon;
-- .blocked: the off hand beside a two-hander
function MyBis.SlotState(spec, gear, id, mode)
    local Bis = ns.Bis
    local worn = gear and (gear[id] or gear[tostring(id)])
    local e = worn and Bis.Best(spec, Bis.ItemId(worn))
    local tier = worn and Bis.TierFor(worn, spec) or "none"
    local blocked
    if id == 16 or id == 17 then mode = mode or select(2, MyBis.WeaponModes(spec)) end
    local entries
    entries, blocked = MyBis.WeaponEntries(spec, id, mode)
    local other = (id == 11 and 12) or (id == 12 and 11) or (id == 13 and 14) or (id == 14 and 13) or nil
    local otherWorn = other and gear and (gear[other] or gear[tostring(other)])
    local bisList = {}
    for _, x in ipairs(entries) do if not x.a then bisList[#bisList + 1] = x end end
    local target = bisList[(id == 12 or id == 14) and 2 or 1] or bisList[1]
    -- a weapon plan without the list's BiS: the best that fits it
    if not target and mode and (id == 16 or id == 17) then target = entries[1] end
    local owned = target and (Bis.ItemId(worn) == target.i or Bis.ItemId(otherWorn) == target.i) or false
    local name = slotName(id)
    local st = { id = id, spec = spec, worn = worn, entry = e, tier = tier, entries = entries, owned = owned, blocked = blocked,
        bis = target and ("item:" .. target.i) or nil, bisEntry = target }
    if not target then
        st.kind, st.text = "none", L.BIS_MY_SLOT_EMPTY:format(name)
    elseif owned then
        st.kind, st.text = "bis", L.BIS_MY_SLOT_BIS:format(name)
    elseif tier ~= "none" then
        st.kind, st.text = "alt", L.BIS_MY_SLOT_ALT:format(name, tier:upper())
    else
        st.kind, st.text = "none", L.BIS_MY_SLOT_NONE:format(name)
    end
    return st
end

-- whose pane: me, or a raider from the Raiders tab
local function who() return state.who or Names.Me() end
local function isMe() return Names.Same(who(), Names.Me()) end
local function gearOf() return ns.Bis.GearOf(who()) end
local function specOf()
    if isMe() and state.spec then return state.spec end
    return (ns.Bis.SpecOf(who()))
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
-- a 2 px coloured frame round an icon
local function ring(parent, inset)
    local r = {}
    for k, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = parent:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetColorTexture(1, 1, 1, 1)
        if side == "TOP" or side == "BOTTOM" then
            t:SetHeight(2)
            t:SetPoint(side .. "LEFT", -inset, side == "TOP" and inset or -inset)
            t:SetPoint(side .. "RIGHT", inset, side == "TOP" and inset or -inset)
        else
            t:SetWidth(2)
            t:SetPoint("TOP" .. side, side == "LEFT" and -inset or inset, inset)
            t:SetPoint("BOTTOM" .. side, side == "LEFT" and -inset or inset, -inset)
        end
        r[k] = t
    end
    function r.Color(c) for _, t in ipairs(r) do t:SetVertexColor(c[1], c[2], c[3], 1) end end
    return r
end

-- one slot like the roster's character sheet: a big icon, name above, state below;
-- only "BiS worn" is marked (green frame, green text), missing items are grey
local function makeSlot(parent, mirrored, opts)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(46)
    b.sel = UI.Fill(b, "accent", "BACKGROUND")
    b.sel:SetAllPoints(); b.sel:SetAlpha(0.10); b.sel:Hide()
    b.hl = UI.Fill(b, "text", "BACKGROUND")
    b.hl:SetAllPoints(); b.hl:SetAlpha(0.04); b.hl:Hide()
    b.icon = UI.ItemIcon(b, 40)
    b.icon:EnableMouse(false)
    b.ring = ring(b.icon, 2)
    local side = mirrored and "RIGHT" or "LEFT"
    local other = mirrored and "LEFT" or "RIGHT"
    b.name = UI.Text(b, 12, "text", side)
    b.name:SetWordWrap(false)
    b.state = UI.Text(b, 11, "muted", side)
    b.state:SetWordWrap(false)
    -- the enchant in a line of its own where there is room, else beside the slot's name
    b.ench = UI.Text(b, 11, "good", side)
    b.ench:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function b:Lines()
        local e = self.enchText
        self.ench:SetShown(self.tall and e ~= nil)
        self.ench:SetText(e or "")
        self.state:SetText((self.slotText or "") .. " · " .. ((not self.tall and e) or self.stateText or ""))
        local up = self.tall and e and 8 or 1
        self.name:SetPoint("BOTTOM" .. side, self, side, self.textX, up)
        self.name:SetPoint("BOTTOM" .. other, self, other, mirrored and 4 or -4, up)
        self.state:SetPoint("TOP" .. side, self, side, self.textX, up - 4)
        self.state:SetPoint("TOP" .. other, self, other, mirrored and 4 or -4, up - 4)
        self.ench:SetPoint("TOP" .. side, self, side, self.textX, up - 18)
        self.ench:SetPoint("TOP" .. other, self, other, mirrored and 4 or -4, up - 18)
    end
    function b:Size(h)
        local sz = math.floor(math.max(34, math.min(54, h - 6)))
        self:SetHeight(sz + 6)
        self.tall = sz + 6 >= 46
        self.icon:SetSize(sz, sz)
        local d = mirrored and -(sz + 14) or (sz + 14)
        self.icon:ClearAllPoints(); self.name:ClearAllPoints(); self.state:ClearAllPoints(); self.ench:ClearAllPoints()
        self.icon:SetPoint(side, mirrored and -3 or 3, 0)
        self.textX = d
        self:Lines()
    end
    b:Size(46)
    -- the tooltip beside the slot, towards the model (never over the other slots),
    -- without the game's "Equipped" comparison
    b:SetScript("OnEnter", function(self)
        self.hl:Show()
        if not self.worn then return end
        ns.TipOwner(self, "ANCHOR_NONE", true)
        GameTooltip:ClearAllPoints()
        if self.below then GameTooltip:SetPoint("BOTTOM", self, "TOP", 0, 6)
        elseif mirrored then GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -6, 0)
        else GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, 0) end
        local link = Items.Link(self.worn) or self.worn
        pcall(GameTooltip.SetHyperlink, GameTooltip, link:match("|H(item:[^|]+)|h") or link)
        GameTooltip:Show()
        ns.Enchants.AddTip(self.spec, self.entry)
        for _, t in ipairs({ _G.ShoppingTooltip1, _G.ShoppingTooltip2 }) do t:Hide() end
    end)
    b:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then ns.Enchants.Menu(self.spec, self.entry); return end
        if opts and opts.onClick and not (IsModifiedClick and IsModifiedClick("CHATLINK")) then opts.onClick(self); return end
        if IsModifiedClick and IsModifiedClick("CHATLINK") and self.worn then
            local link = Items.Link(self.worn)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            return
        end
        state.slot = self.id
        MyBis.Refresh()
    end)
    function b:Set(st)
        -- the BiS of the slot; in colour with a green frame when it is worn
        self.id, self.worn = st.id, st.bis
        self.spec, self.entry = st.spec, st.bisEntry
        self.icon:SetItem(st.bis)
        if not st.bis and self.icon.SetEmpty then self.icon:SetEmpty() end
        local missing = st.bis and not st.owned and not st.plain
        if self.icon.tex then
            self.icon.tex:SetDesaturated(missing and true or false)
            self.icon.tex:SetAlpha(missing and 0.45 or 1)
        end
        for _, t in ipairs(self.ring) do t:SetShown((st.owned and not st.plain) or false) end
        self.ring.Color(RING.bis)
        local info = st.bis and Items.Info(st.bis)
        local q = info and info.quality
        local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        local name = st.bis and ((info and info.name) or Items.NameText(st.bis)) or slotName(st.id)
        if not st.bis then self.name:SetText(Theme.HexColor("muted", name))
        elseif missing then self.name:SetText(Theme.HexColor("textDim", name))
        else self.name:SetText(c and (ns.QHex(c) .. name .. "|r") or name) end
        local text
        if not st.bis then text = Theme.HexColor("muted", L.BIS_MY_ST_NOLIST)
        elseif st.plain then text = Theme.HexColor("textDim", st.alts > 0 and (st.short and L.BIS_SLOT_ALTS_SHORT or L.BIS_SLOT_ALTS):format(st.alts) or "BiS")
        elseif st.owned then text = Theme.HexColor("good", L.BIS_MY_ST_WORN)
        elseif st.kind == "drop" then text = Theme.HexColor("warn", L.BIS_MY_ST_DROP)
        elseif st.kind == "alt" then text = Theme.HexColor("muted", L.BIS_MY_ST_ALT:format(st.tier:upper()))
        else text = Theme.HexColor("muted", L.BIS_MY_ST_MISSING) end
        self.slotText, self.stateText = slotName(st.id), text
        self.enchText = ns.Enchants.Line(st.spec, st.bisEntry)
        self:Lines()
        if opts and opts.selected then self.sel:SetShown(opts.selected(st.id)) else self.sel:SetShown(state.slot == st.id) end
    end
    return b
end

-- the slots of a pane like the roster: columns spread over the height, the
-- model between, the weapons below (main hand left, off hand in the middle,
-- ranged right). pane.left / .right / .bottom / .model; top = room for the head
function MyBis.LayoutPane(pane, top)
    local w, h = pane:GetWidth() or 0, pane:GetHeight() or 0
    if w < 100 or h < 100 then return end
    local bottom = 14
    local modelW = math.floor(math.max(120, math.min(300, w * 0.3)))
    local colW = math.floor((w - modelW - 24 - 24) / 2)
    local rows = #RIGHT + 1
    local pitch = math.floor(math.max(44, math.min(72, (h - top - bottom) / rows)))
    local colH = pitch * #RIGHT
    local lp = colH / #LEFT
    for k, b in ipairs(pane.left) do
        b:ClearAllPoints(); b:SetWidth(colW); b:Size(pitch - 6)
        b:SetPoint("LEFT", pane, "TOPLEFT", 12, -(top + (k - 0.5) * lp))
    end
    for k, b in ipairs(pane.right) do
        b:ClearAllPoints(); b:SetWidth(colW); b:Size(pitch - 6)
        b:SetPoint("RIGHT", pane, "TOPRIGHT", -12, -(top + (k - 0.5) * pitch))
    end
    pane.model:ClearAllPoints()
    pane.model:SetPoint("TOPLEFT", 24 + colW, -top)
    pane.model:SetSize(modelW, colH - 6)
    local wy = -(top + colH + pitch / 2)
    for k, b in ipairs(pane.bottom) do
        b:ClearAllPoints(); b:SetWidth(colW); b:Size(pitch - 6)
        b.below = true
        if k == 1 then b:SetPoint("LEFT", pane, "TOPLEFT", 12, wy)
        elseif k == 2 then b:SetPoint("LEFT", pane, "TOPLEFT", 24 + colW, wy); b:SetWidth(modelW + colW / 2)
        else b:SetPoint("RIGHT", pane, "TOPRIGHT", -12, wy) end
    end
end

-- slots + model for another page (BiS & Prio › BiS per spec):
-- opts = { onClick(slotButton), selected(invSlot) }
function MyBis.NewPane(parent, opts)
    local pane = UI.Panel(parent, "panel", "borderDim")
    pane.left, pane.right, pane.bottom = {}, {}, {}
    for k, id in ipairs(LEFT) do local b = makeSlot(pane, false, opts); b.id = id; pane.left[k] = b end
    for k, id in ipairs(RIGHT) do local b = makeSlot(pane, true, opts); b.id = id; pane.right[k] = b end
    for k, id in ipairs(BOTTOM) do local b = makeSlot(pane, k == 3, opts); b.id = id; pane.bottom[k] = b end
    pane.model = ns.Armory and ns.Armory.MakeModel and ns.Armory.MakeModel(pane) or UI.Panel(pane, "input", "borderDim")
    function pane.Each(fn)
        for _, list in ipairs({ pane.left, pane.right, pane.bottom }) do for _, b in ipairs(list) do fn(b) end end
    end
    return pane
end

