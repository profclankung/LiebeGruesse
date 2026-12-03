-- Active buffs while the game hides auras: the game's own aura lists find the
-- chosen buffs on each group member and draw icon, time and swipe – target
-- and time are right even though the addon cannot read them. One list per
-- group member, each after the previous one (they grow with their buffs).
-- The member's name goes below the icon; the caster stays unknown.
-- Buffs only seen from casts (AoE taunts on the enemies) keep the own icons.
local _, ns = ...
local Theme = ns.Theme
local Buffs = ns.CooldownBuffs
local Native = {}
Buffs.Native = Native

local lists = {}         -- [i] = { container, unit, buttons = { {button, icon, cd, name, spell} } }
Native.failed = nil      -- why the game refused (for /lg test auras)

local function available()
    return CustomAuraContainerAuraProcessingPolicy ~= nil and C_UnitAuras ~= nil and not Native.off
end

-- the game keeps auras secret right now (boss fights, restricted content)
function Native.Secret()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and not ns.IsSecret(v) then return v == true end
    end
    return false
end

-- native lists draw the buffs now
function Native.On()
    return available() and Native.failed == nil and Native.Secret()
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
-- does the game's list of this member draw a buff right now? (then a buff
-- reported by his addon is left to it: no double icon)
function Native.UnitShowsAny(unit)
    if not unit or not Native.On() then return false end
    for _, l in ipairs(lists) do
        if l.on and l.unit == unit then
            for _, e in ipairs(l.buttons) do
                local ok, shown = pcall(e.button.IsShown, e.button)
                if ok and shown == true and not ns.IsSecret(shown) then return true end
            end
        end
    end
    return false
end
-- a buff id was learned: the lists take the new filter with their next layout
function Native.FilterChanged()
    for _, l in ipairs(lists) do l.filterKey = nil end
end

local function cellHeight(s)
    local h = s.size
    if s.names then h = h + s.nameSize * 2 + 6 end
    if s.spellName then h = h + s.nameSize + 4 end
    return h
end
local function cellWidth(s)
    local w = s.names and math.max(s.size, s.nameWidth) or s.size
    if s.spellName then w = math.max(w, s.nameWidth) end
    return w
end

-- look of one button (made by the game; may be refused while restricted)
local function style(l, e)
    local s = Buffs.Settings()
    local w = cellWidth(s)
    e.bg:ClearAllPoints()
    e.bg:SetPoint("TOP", e.button, "TOP", 0, 0)
    e.bg:SetSize(s.size, s.size)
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
    Theme.SetFont(e.name, Theme.Font(), s.nameSize, "OUTLINE")
    e.name:ClearAllPoints()
    e.name:SetPoint("TOP", e.bg, "BOTTOM", 0, -3)
    e.name:SetWidth(w)
    e.name:SetShown(s.names)
    Theme.SetFont(e.spell, Theme.Font(), math.max(7, s.nameSize - 1), "OUTLINE")
    e.spell:ClearAllPoints()
    e.spell:SetPoint("TOP", s.names and e.name or e.bg, "BOTTOM", 0, -2)
    e.spell:SetWidth(w)
    e.spell:SetShown(s.spellName)
    -- the member's name (may be hidden: the game writes it)
    local okN, name = pcall(UnitName, l.unit or "")
    if okN and name ~= nil then pcall(e.name.SetText, e.name, name) end
    local _, class = ns.Call(UnitClass, l.unit or "")
    if class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] and s.classColors then
        local c = RAID_CLASS_COLORS[class]
        e.name:SetTextColor(c.r, c.g, c.b)
    else
        e.name:SetTextColor(1, 1, 1)
    end
end

local function build(l, button)
    pcall(button.EnableMouse, button, false)
    local e = { button = button }
    e.bg = button:CreateTexture(nil, "BACKGROUND")
    e.bg:SetTexture(Theme.WHITE)
    e.bg:SetVertexColor(0, 0, 0, 1)
    e.icon = button:CreateTexture(nil, "ARTWORK")
    e.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button:SetIcon(e.icon)
    e.cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    if e.cd.SetDrawEdge then e.cd:SetDrawEdge(false) end
    if e.cd.SetDrawBling then e.cd:SetDrawBling(false) end
    if e.cd.SetReverse then e.cd:SetReverse(true) end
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
    pcall(c.SetFlowLayoutAnchorPoint, c, "TOPLEFT")
    pcall(c.SetFlowLayoutGrowthDirection, c, AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down)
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

local function off(l)
    if l.on then l.on = false; pcall(l.container.SetEnabled, l.container, false) end
    l.container:Hide()
end

-- lays the lists out after "after" (the last own icon, or nil = the corner)
function Native.Layout(after, count)
    if not Native.On() or not Buffs.frame then Native.Hide(); return false end
    local s = Buffs.Settings()
    local map, any = wantedMap()
    if not any then Native.Hide(); return false end
    local key = {}
    for id in pairs(map) do key[#key + 1] = id end
    table.sort(key)
    key = table.concat(key, ",")
    local us = units()
    local prev = after
    local shown = 0
    for i, unit in ipairs(us) do
        local l = list(i)
        if not l then break end
        if l.filterKey ~= key then
            l.filterKey = key
            pcall(l.container.SetAuraGroupCandidateFilters, l.container, "B", { includeSpellIDs = map })
        end
        layout(l)
        local c = l.container
        c:ClearAllPoints()
        if prev then
            if s.orient == "V" then c:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, prev == after and -s.gap or 1)
            else c:SetPoint("TOPLEFT", prev, "TOPRIGHT", prev == after and s.gap or -1, 0) end
        else
            c:SetPoint("TOPLEFT", Buffs.frame, "TOPLEFT", 0, 0)
        end
        prev = c
        c:Show()
        if l.unit ~= unit or not l.on then
            l.unit = unit
            pcall(c.SetEnabled, c, false)
            pcall(c.SetUnit, c, unit)
            l.on = true
            pcall(c.SetEnabled, c, true)
            pcall(c.UpdateAllAuras, c)
        end
        for _, e in ipairs(l.buttons) do pcall(style, l, e) end
        shown = shown + 1
    end
    for i = shown + 1, #lists do off(lists[i]) end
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
    for i = 1, #units() do
        local fresh = lists[i] == nil
        local l = list(i)
        if not l then break end
        if fresh then off(l) end
    end
end

-- what /lg test auras adds to its report
function Native.Diag()
    local ids = {}
    for id in pairs((wantedMap())) do ids[#ids + 1] = id end
    table.sort(ids)
    local shown = 0
    for _, l in ipairs(lists) do if l.on then shown = shown + 1 end end
    return {
        ("game aura lists: available %s · auras hidden now %s · in use now %s · refused: %s"):format(
            tostring(available()), tostring(Native.Secret()), tostring(Native.On()), tostring(Native.failed or "no")),
        ("  lists made %d, switched on %d · buff ids they look for: %s"):format(#lists, shown, table.concat(ids, ", ")),
    }
end

-- the game switches to hidden auras or back
ns.On("ADDON_RESTRICTION_STATE_CHANGED", function() Buffs.Refresh() end)
ns.On("ENCOUNTER_START", function() Buffs.Refresh() end)
ns.On("ENCOUNTER_END", function() ns.After(0.5, Buffs.Refresh) end)
ns.On("GROUP_ROSTER_UPDATE", function()
    if Native.On() then Buffs.Refresh() end
    if not ns.InCombat() then ns.Debounce("cd-buffs-native-prep", 1, Native.Prepare) end
end)
-- every fight (not only boss fights): the auras may turn secret now
ns.On("PLAYER_REGEN_DISABLED", function() Native.Prepare(); Buffs.Refresh() end)
ns.On("PLAYER_REGEN_ENABLED", function() ns.After(0.5, Buffs.Refresh) end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(3, Native.Prepare) end)
