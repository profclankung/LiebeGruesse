-- Active buffs drawn by the game's own aura lists: they find the chosen buffs
-- on the group members and draw icon, time, swipe and the caster's name by
-- themselves – in boss fights too, where the addon cannot read auras.
-- In a group they draw everything (source "game", the default), else only
-- while the game hides auras. One list per place in the row and member: the
-- tank cooldowns of the first tank, of the second, then Sacrifice / Contingency
-- Plan on each tank, Power Infusion, ... (Buffs.SLOT, the order of the list).
-- Each list hangs from the end of the one before (an empty list is one pixel
-- long), so the row closes up by itself, in combat too. The member's name goes
-- below the icon, the caster's above (filled by the game).
-- Buffs only seen from casts (AoE taunts on the enemies) keep the own icons.
local _, ns = ...
local Theme = ns.Theme
local Buffs = ns.CooldownBuffs
local Native = {}
Buffs.Native = Native

local lists = {}         -- [i] = { container, unit, roster, buttons = { {button, icon, cd, name, spell} } }
Native.failed = nil      -- why the game refused (for /lg test auras)
-- counts group changes: a unit token (raid3) can name another member after
-- one, so every list reads its member anew (l.roster ~= roster)
local roster = 0

-- the game can lock a list (a death in combat): every change to it is
-- refused then, until the fight is over
local function locked(c)
    if not c then return true end
    if c.IsForbidden and c:IsForbidden() then return true end
    return not pcall(c.GetParent, c)
end

local function available()
    return CustomAuraContainerAuraProcessingPolicy ~= nil and C_UnitAuras ~= nil and not Native.off
end

-- the addon cannot read the auras right now: the game says they are secret,
-- or (on Forever) every fight – the buffs are hidden there per spell and each
-- read is refused – or a read was just refused
function Native.Secret()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and v == true and not ns.IsSecret(v) then return true end
    end
    if ns.InCombat() then return true end
    if Buffs.readFailAt and GetTime() - Buffs.readFailAt < 10 then return true end
    return false
end

-- in a group the game's lists draw every buff (not only while auras are hidden)
function Native.GameMode()
    return Buffs.Settings().source ~= "mixed" and IsInGroup() == true
end

-- native lists draw the buffs now
function Native.On()
    return available() and Native.failed == nil and (Native.Secret() or Native.GameMode())
end

-- the buff ids the game's lists look for: the watched spells plus the buff ids
-- learned for them out of combat (on Forever a buff often has another id than its spell)
local function wantedMap()
    local m, any = {}, false
    for _, b in ipairs(Buffs.List()) do
        -- a buff the game's lists never draw (Bulwark) is left to the caster's addon report
        if Buffs.Wanted(b.id) and not b.enemy and not (Buffs.NativeMisses and Buffs.NativeMisses(b.id)) then m[b.id] = true; any = true end
    end
    for raw, id in pairs(Buffs.builtinAlias or {}) do
        if m[id] then m[raw] = true end
    end
    for raw, id in pairs(Buffs.Settings().aliases or {}) do
        if m[id] then m[raw] = true end
    end
    return m, any
end
function Native.WantedMap() return (wantedMap()) end
-- a buff id was learned: the lists take the new filter with their next layout
function Native.FilterChanged()
    for _, l in ipairs(lists) do l.filterKey = nil end
end

-- (a new button is styled when the game makes it, see build)
local function cellHeight(s) local _, h = Buffs.CellSize(s); return h end
local function cellWidth(s) return (Buffs.CellSize(s)) end

-- the member's name as the settings want it: whole ("Mily Dreamkeeper") or the
-- first name only; while the game hides it, its own text is handed on as is
local function memberName(unit, short)
    local ok, first, surname = pcall(UnitName, unit or "")
    if not ok or first == nil then return nil end
    if short or ns.IsSecret(first) or ns.IsSecret(surname) then return first end
    if type(surname) == "string" and surname ~= "" and type(first) == "string" then
        local suffix = " " .. surname
        if first:sub(-#suffix) ~= suffix then return first .. suffix end
    end
    return first
end

-- look of one button (made by the game; may be refused while restricted)
local function style(l, e)
    local s = Buffs.Settings()
    local w = cellWidth(s)
    Buffs.PlaceParts(e.button, e.bg, e.name, e.spell, s, w)
    e.bg:SetShown(s.border)
    local inset = s.border and 1 or 0
    e.icon:ClearAllPoints()
    e.icon:SetPoint("TOPLEFT", e.bg, "TOPLEFT", inset, -inset)
    e.icon:SetPoint("BOTTOMRIGHT", e.bg, "BOTTOMRIGHT", -inset, inset)
    e.cd:ClearAllPoints()
    e.cd:SetAllPoints(e.icon)
    if e.cd.SetDrawSwipe then e.cd:SetDrawSwipe(s.swipe) end
    if e.cd.SetHideCountdownNumbers then e.cd:SetHideCountdownNumbers(not s.showTime) end
    local numbers = e.cd.GetCountdownFontString and e.cd:GetCountdownFontString()
    if numbers then
        local ts = s.timeSize > 0 and s.timeSize or math.max(10, math.floor(s.size * 0.36))
        if not ns.QoLKit.Font(numbers, s, "time", ts) then numbers:SetTextColor(1, 1, 1) end
        if Buffs.PlaceTime then Buffs.PlaceTime(numbers, e.icon) end
    end
    e.name:SetShown(s.names)
    e.spell:SetShown(s.spellName)
    -- the caster above the icon: the game writes it (its text and shown state
    -- are the game's then)
    local above = e.name.above
    if above and e.button.SetCasterName then
        local want = s.names and s.nameSide == "SPLIT" and s.nameFormat ~= "target"
        local key = want and tostring(s.classColors) or "off"
        if e.casterKey ~= key then
            e.casterKey = key
            if want then
                above.gameText = true
                pcall(e.button.SetCasterName, e.button, above, { useClassColors = s.classColors ~= false, showRealmName = false })
            else
                if e.button.ClearCasterName then pcall(e.button.ClearCasterName, e.button) end
                above.gameText = nil
                pcall(above.SetText, above, "")
            end
        end
    end
    -- the member's name (may be hidden: the game writes it)
    local name = memberName(l.unit, s.nameShort)
    if name ~= nil then pcall(e.name.SetText, e.name, name) end
    local _, class = ns.Call(UnitClass, l.unit or "")
    if type(class) ~= "string" or ns.IsSecret(class) then class = Buffs.ClassOf(nil, l.unit) end
    if class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] and s.classColors then
        local c = RAID_CLASS_COLORS[class]
        e.name:SetTextColor(c.r, c.g, c.b)
    end
end

local function build(l, button)
    pcall(button.EnableMouse, button, false)
    local e = { button = button }
    e.bg = button:CreateTexture(nil, "BACKGROUND")
    e.bg:SetTexture(Theme.WHITE)
    e.bg:SetVertexColor(0, 0, 0, 1)
    e.icon = button:CreateTexture(nil, "ARTWORK")
    ns.Theme.Crop(e.icon)
    button:SetIcon(e.icon)
    e.cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    if e.cd.SetDrawEdge then e.cd:SetDrawEdge(false) end
    if e.cd.SetDrawBling then e.cd:SetDrawBling(false) end
    -- (the whole icon dark at first, lighter as the buff runs out)
    if e.cd.SetReverse then e.cd:SetReverse(false) end
    if e.cd.SetUseAuraDisplayTime then pcall(e.cd.SetUseAuraDisplayTime, e.cd, true) end
    button:SetDurationCooldown(e.cd)
    e.name = button:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(e.name, Theme.Font(), 11, "OUTLINE")
    e.name:SetJustifyH("CENTER")
    e.name:SetJustifyV("TOP")
    e.name:SetWordWrap(true)
    e.spell = button:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(e.spell, Theme.Font(), 10, "OUTLINE")
    e.spell:SetJustifyH("CENTER")
    e.spell:SetWordWrap(false)
    if button.SetSpellName then pcall(button.SetSpellName, button, e.spell) end
    l.buttons[#l.buttons + 1] = e
    pcall(style, l, e)
end

local function layout(l)
    local s = Buffs.Settings()
    local c = l.container
    local w, h = cellWidth(s), cellHeight(s)
    local vertical = s.orient == "V"
    if not AnchorUtil then return end
    pcall(c.SetFlowLayoutAxis, c, vertical and AnchorUtil.FlowLayoutAxis.Vertical or AnchorUtil.FlowLayoutAxis.Horizontal)
    local left = Buffs.Leftward and Buffs.Leftward(s)
    pcall(c.SetFlowLayoutAnchorPoint, c, left and "TOPRIGHT" or "TOPLEFT")
    pcall(c.SetFlowLayoutGrowthDirection, c, left and AnchorUtil.FlowDirection.Left or AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down)
    -- compact: the list is exactly as long as its buffs (an empty list is one
    -- pixel long – the next one starts one pixel back)
    pcall(c.SetAuraGroupLayout, c, "B", {
        elementWidth = w + (vertical and 0 or s.gap + 1),
        elementHeight = h + (vertical and s.gap + 1 or 0),
        elementSpacing = -1,
    })
    pcall(c.SetAuraGroupMaxFrameCount, c, "B", s.max)
end

local function list(i)
    local l = lists[i]
    if l then return l end
    local frame = Buffs.frame
    if not frame then return nil end
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, frame, "CustomAuraContainerTemplate")
    if not ok or not c then
        if ns.InCombat() then ns.AfterCombat("cd-buffs-native", function() Buffs.Refresh() end)
        else Native.failed = tostring(c) end
        return nil
    end
    l = { container = c, buttons = {} }
    -- a size from the start: the game reads and lays out the auras only while
    -- the list is shown and has an area (a bare point left it at 0 x 0, and the
    -- list stayed empty until a later layout happened to size it)
    pcall(c.SetPoint, c, "TOPLEFT", frame, "TOPLEFT", 0, 0)
    pcall(c.SetSize, c, 1, 1)
    pcall(c.SetEnabled, c, false)
    pcall(c.SetAuraProcessingPolicy, c, CustomAuraContainerAuraProcessingPolicy.None)
    pcall(c.EnableMouse, c, false)
    local okG, err = pcall(c.AddAuraGroup, c, "B", "HELPFUL", {
        maxFrameCount = Buffs.Settings().max,
        candidateFilters = { includeSpellIDs = (wantedMap()) },
        initializeFrame = function(button) build(l, button) end,
    })
    if not okG then
        c:Hide()
        Native.failed = tostring(err)
        return nil
    end
    layout(l)
    lists[i] = l
    return l
end
function Native.Lists() return lists end

-- the group members, in order
local function units()
    local out = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do out[#out + 1] = "raid" .. i end
    else
        out[1] = "player"
        for i = 1, GetNumSubgroupMembers() do out[#out + 1] = "party" .. i end
    end
    return out
end

-- does a list of the game draw this member's buffs now? A member without one
-- (it could not be made during the fight) or with a locked one keeps the own icons.
local function sameUnit(u, unit)
    return u == unit or (u and unit == "player" and ns.Call(UnitIsUnit, u, "player") == true)
end
function Native.Covers(unit)
    if type(unit) ~= "string" or not Native.On() then return false end
    for _, l in ipairs(lists) do
        if l.on and sameUnit(l.unit, unit) and not locked(l.container) then return true end
    end
    return false
end

-- how many icons the member's lists show (0 = none or no list; nil = the game
-- hides it, taken as "all of them")
function Native.Shown(unit)
    if not Native.Covers(unit) then return 0 end
    local n = 0
    for _, l in ipairs(lists) do
        if l.on and sameUnit(l.unit, unit) then
            for _, e in ipairs(l.buttons) do
                local ok, shown = pcall(e.button.IsVisible, e.button)
                if not ok or ns.IsSecret(shown) then return nil end
                if shown == true then n = n + 1 end
            end
        end
    end
    return n
end
function Native.Draws(unit)
    local n = Native.Shown(unit)
    return n == nil or n > 0
end
Native.Units = units
-- how many icons each member's list shows (the own icons follow when it changes)
function Native.DrawSignature()
    if not Native.On() or Native.GameMode() then return "" end   -- (game mode: the own icons do not depend on it)
    local out = {}
    for _, u in ipairs(units()) do out[#out + 1] = tostring(Native.Shown(u) or "?") end
    return table.concat(out, ",")
end

local function off(l)
    if l.on then l.on = false; pcall(l.container.SetEnabled, l.container, false) end
    if l.shown ~= false then pcall(l.container.Hide, l.container); l.shown = false end
end

-- what the look of the lists depends on: the settings (plain values) and the
-- font. Layout runs on every cooldown message; the game's lists are only
-- touched when this (or the member, or the place) changed – every call into
-- them costs, most of all when a fight ends and all of them wake up.
local function lookKey(s)
    local keys = {}
    for k, v in pairs(s) do
        local t = type(v)
        if t == "number" or t == "string" or t == "boolean" then keys[#keys + 1] = k end
    end
    table.sort(keys)
    local out = { tostring(Theme.Font and Theme.Font() or "") }
    for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. tostring(s[k]) end
    return table.concat(out, ";")
end
Native.LookKey = lookKey

-- the places of the row: { key, ids = { [raw id] = watched id } } in the
-- order of the list (Buffs.SLOT puts several buffs in one place)
local function slots(map)
    local out, byKey = {}, {}
    local aliases = Buffs.Settings().aliases or {}
    for _, b in ipairs(Buffs.List()) do
        if map[b.id] then
            local k = (Buffs.SLOT and Buffs.SLOT[b.id]) or b.id
            local sl = byKey[k]
            if not sl then sl = { key = k, ids = {} }; byKey[k] = sl; out[#out + 1] = sl end
            sl.ids[b.id] = b.id
        end
    end
    -- the other ids of each buff (ranks, Forever versions, learned ones)
    for raw in pairs(map) do
        local id = (Buffs.builtinAlias and Buffs.builtinAlias[raw]) or aliases[raw] or raw
        local k = (Buffs.SLOT and Buffs.SLOT[id]) or id
        if byKey[k] and raw ~= id then byKey[k].ids[raw] = id end
    end
    return out
end
Native.Slots = slots

-- what one list looks for on one member: { raw ids }, its key (nil: nothing)
local function filterFor(sl, unit, known)
    local tank = not Buffs.IsTankUnit or Buffs.IsTankUnit(unit)
    local own, ids = {}, {}
    -- a group aura (Aspect of the Pack) only on members of the casting class:
    -- it sits on everyone in range, but belongs to the caster (unknown class: looked for)
    local class = Buffs.UnitClass and Buffs.UnitClass(unit)
    for raw, id in pairs(sl.ids) do
        local cls = Buffs.GROUP_AURA and Buffs.GROUP_AURA[id]
        local member = not cls or class == nil or class == cls
        if member and not known[id] and (tank or not Buffs.TankOnly(id)) then own[raw] = true; ids[#ids + 1] = raw end
    end
    if #ids == 0 then return nil end
    table.sort(ids)
    return own, table.concat(ids, ",")
end

-- hangs a list from the one before (or the corner of the frame / the last own icon)
local function place(l, c, prev, after, s, look)
    local mode = look .. (prev == after and "|a" or "|l")
    local to = prev or Buffs.frame
    if l.anchorTo == to and l.anchorMode == mode then return end
    l.anchorTo, l.anchorMode = to, mode
    pcall(c.ClearAllPoints, c)
    local left = Buffs.Leftward and Buffs.Leftward(s)
    if not prev then
        if left then pcall(c.SetPoint, c, "TOPRIGHT", Buffs.frame, "TOPRIGHT", 0, 0)
        else pcall(c.SetPoint, c, "TOPLEFT", Buffs.frame, "TOPLEFT", 0, 0) end
    elseif s.orient == "V" then
        pcall(c.SetPoint, c, "TOPLEFT", prev, "BOTTOMLEFT", 0, prev == after and -s.gap or 1)
    elseif left then
        pcall(c.SetPoint, c, "TOPRIGHT", prev, "TOPLEFT", prev == after and -s.gap or 1, 0)
    else
        pcall(c.SetPoint, c, "TOPLEFT", prev, "TOPRIGHT", prev == after and s.gap or -1, 0)
    end
end

-- lays the lists out after "after" (the last own icon, or nil = the corner)
Native.SWITCHES = 8
function Native.Layout(after, count)
    if not Native.On() or not Buffs.frame then Native.Hide(); return false end
    local s = Buffs.Settings()
    local map, any = wantedMap()
    if not any then Native.Hide(); return false end
    local game = Native.GameMode()
    local us = units()
    local prev = after
    local look = lookKey(s)
    local shown, n = 0, 0
    -- switching a list to another member is the expensive part: a few per call,
    -- the rest in the next one (a whole raid at once runs too long for the game)
    local switches, more = 0, false
    for _, sl in ipairs(slots(map)) do
        for _, unit in ipairs(us) do
            -- (the buffs the addon knows on a member keep their own icons while
            -- it reads them itself: no icon twice)
            local known = (not game and Buffs.KnownOn) and Buffs.KnownOn(unit) or {}
            local own, key = filterFor(sl, unit, known)
            if own then
                n = n + 1
                local l = list(n)
                if not l then n = n - 1; break end
                local c = l.container
                -- a locked list is left as it is (each change would be refused and
                -- stop the whole layout); the next list hangs from it all the same
                if not locked(c) then
                    if l.filterKey ~= key then
                        l.filterKey = key
                        pcall(c.SetAuraGroupCandidateFilters, c, "B", { includeSpellIDs = own })
                    end
                    local restyle = l.look ~= look
                    if restyle then layout(l) end
                    place(l, c, prev, after, s, look)
                    if l.shown ~= true then pcall(c.Show, c); l.shown = true end
                    local member = l.unit
                    local heavy = (l.unit ~= unit or not l.on or l.roster ~= roster)
                    local later = heavy and switches >= Native.SWITCHES
                    if later then more = true
                    elseif l.unit ~= unit or not l.on then
                        switches = switches + 1
                        l.unit = unit
                        pcall(c.SetEnabled, c, false)
                        pcall(c.SetUnit, c, unit)
                        l.on = true
                        pcall(c.SetEnabled, c, true)
                        pcall(c.UpdateAllAuras, c)
                        l.roster = roster
                    elseif l.roster ~= roster then
                        switches = switches + 1
                        -- same token, maybe another member since the group changed
                        l.roster = roster
                        pcall(c.UpdateAllAuras, c)
                        restyle = true   -- name and class colour of the member
                    end
                    if not later and (restyle or member ~= unit) then
                        for _, e in ipairs(l.buttons) do pcall(style, l, e) end
                        l.look = look
                    end
                end
                prev = c
                shown = shown + 1
            end
        end
    end
    for i = n + 1, #lists do off(lists[i]) end
    if more then Buffs.Refresh() end
    return shown > 0
end

function Native.Hide()
    for _, l in ipairs(lists) do off(l) end
end

-- the lists are made out of combat, one per group member (the game may refuse
-- new ones during a fight); they stay hidden until the auras turn secret
function Native.Prepare()
    if not available() or Native.failed or ns.InCombat() or not Buffs.frame then return end
    if not Buffs.Settings().enabled or not IsInGroup() then return end
    local _, any = wantedMap()
    if not any then return end
    local map = wantedMap()
    local need = 0
    for _, sl in ipairs(slots(map)) do
        for _, unit in ipairs(units()) do
            if filterFor(sl, unit, {}) then need = need + 1 end
        end
    end
    for i = 1, need do
        local fresh = lists[i] == nil
        local l = list(i)
        if not l then break end
        if fresh then off(l) end
    end
    if Native.On() then Buffs.Refresh() end
end

-- what /lg test auras adds to its report
function Native.Diag()
    local ids = {}
    for id in pairs((wantedMap())) do ids[#ids + 1] = id end
    table.sort(ids)
    local shown, lockedNow = 0, 0
    for _, l in ipairs(lists) do
        if l.on then shown = shown + 1 end
        if locked(l.container) then lockedNow = lockedNow + 1 end
    end
    return {
        ("game aura lists: available %s · auras hidden now %s · in use now %s · refused: %s"):format(
            tostring(available()), tostring(Native.Secret()), tostring(Native.On()), tostring(Native.failed or "no")),
        ("  lists made %d, switched on %d, locked now %d · buff ids they look for: %s"):format(#lists, shown, lockedNow, table.concat(ids, ", ")),
    }
end

-- the game switches to hidden auras or back
ns.On("ADDON_RESTRICTION_STATE_CHANGED", function() Buffs.Refresh() end)
ns.On("ENCOUNTER_START", function() Buffs.Refresh() end)
ns.On("ENCOUNTER_END", function() ns.After(0.5, Buffs.Refresh) end)
ns.On("GROUP_ROSTER_UPDATE", function()
    roster = roster + 1
    if Native.On() then Buffs.Refresh() end
    if not ns.InCombat() then ns.Debounce("cd-buffs-native-prep", 1, Native.Prepare) end
end)
-- every fight (not only boss fights): the auras may turn secret now
ns.On("PLAYER_REGEN_DISABLED", function() Native.Prepare(); Buffs.Refresh() end)
ns.On("PLAYER_REGEN_ENABLED", function() ns.After(0.5, Buffs.Refresh) end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(3, Native.Prepare) end)
