-- QoL page helpers: the settings of each feature (Settings().qol[key], filled
-- with its defaults), open values only (secret values count as "unknown"),
-- and the sample switch every QoL element shares: unlock mode with "Previews"
-- on, or the "Preview" button on the QoL page (ends by itself after 20 s).
local _, ns = ...
local Theme = ns.Theme
local Q = {}
ns.QoLKit = Q
-- lines that open (UI/FoldList.lua), also under the kit's name
Q.FoldList = function(...) return ns.UI.FoldList(...) end
Q.InlineSettings = function(...) return ns.UI.InlineSettings(...) end

local function copy(v)
    if type(v) ~= "table" then return v end
    local c = {}
    for k, x in pairs(v) do c[k] = copy(x) end
    return c
end

-- texts that can sit anywhere on (or above / below) their icon or bar
local OUTSIDE = { ABOVE = { "BOTTOM", "TOP", 0, 2 }, BELOW = { "TOP", "BOTTOM", 0, -2 } }
function Q.PlaceText(fs, parent, pos, x, y, inset)
    pos = type(pos) == "string" and pos or "CENTER"
    x, y, inset = tonumber(x) or 0, tonumber(y) or 0, inset or 0
    fs:ClearAllPoints()
    local o = OUTSIDE[pos]
    if o then fs:SetPoint(o[1], parent, o[2], o[3] + x, o[4] + y); return end
    local ix = pos:find("LEFT") and inset or (pos:find("RIGHT") and -inset) or 0
    local iy = pos:find("TOP") and -inset or (pos:find("BOTTOM") and inset) or 0
    fs:SetPoint(pos, parent, pos, ix + x, iy + y)
end
Q.POS_ICON = { "CENTER", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "ABOVE", "BELOW" }
Q.POS_BAR = { "LEFT", "CENTER", "RIGHT", "ABOVE", "BELOW" }
function Q.PosItems(list)
    return function()
        local out = {}
        for _, p in ipairs(list) do out[#out + 1] = { value = p, text = ns.L["QOL_POS_" .. p] or p } end
        return out
    end
end

-- "⋮" popover of a text (the UI addon style): where it sits, its size
-- (optional), outline, colour (or class colour) and a fine offset.
-- settings()[prefix .. "Pos" / "Size" / "Outline" / "Color" / "Class" / "X" / "Y"]
-- o: { class = true (class colour switch, on by default), noPos = true, noColor = true,
--      noOutline = true (texts whose outline is set for the whole element) }
function Q.TextOptions(settings, prefix, positions, after, noSize, o)
    local L = ns.L
    o = o or {}
    return function(pop)
        local function g(k) return function() return settings()[prefix .. k] end end
        local function st(k) return function(v) settings()[prefix .. k] = v; if after then after() end end end
        if positions and not o.noPos then pop:Dropdown(L.QOL_TEXT_POS, Q.PosItems(positions), g("Pos"), st("Pos")) end
        if not noSize then
            pop:Slider(L.QOL_TEXT_SIZE, 0, 40, 1, g("Size"), st("Size"), function(v) return v == 0 and L.QOL_AUTO or tostring(v) end)
        end
        if not o.noOutline then
            pop:Dropdown(L.TEXT_OUTLINE, Q.OutlineItems, function() return settings()[prefix .. "Outline"] or "OUTLINE" end, st("Outline"))
        end
        if o.class then
            pop:Toggle(L.TEXT_CLASS_COLOR, function() return settings()[prefix .. "Class"] ~= false end, st("Class"))
        end
        if not o.noColor then
            pop:Color(L.TEXT_COLOR, function()
                local c = settings()[prefix .. "Color"] or o.color or { 1, 1, 1 }
                return c[1], c[2], c[3], nil, c.m
            end, function(r, g, b, _, m) settings()[prefix .. "Color"] = ns.UI.ColorTable(r, g, b, nil, m); if after then after() end end, nil,
                function() settings()[prefix .. "Color"] = nil; if after then after() end end)
        end
        if positions or o.offsets then
            pop:Slider(L.QOL_OFFSET_X, -30, 30, 1, g("X"), st("X"))
            pop:Slider(L.QOL_OFFSET_Y, -30, 30, 1, g("Y"), st("Y"))
        end
    end
end
function Q.OutlineItems()
    local L = ns.L
    return { { value = "OUTLINE", text = L.TEXT_OUTLINE_THIN }, { value = "THICKOUTLINE", text = L.TEXT_OUTLINE_THICK },
        { value = "SHADOW", text = L.TEXT_OUTLINE_SHADOW }, { value = "NONE", text = L.TEXT_OUTLINE_NONE } }
end

-- font of a QoL text: size, outline (outlined by default) and – only once
-- picked in its "⋮" – its own colour. Returns true when it set a colour.
-- classColor: r, g, b for texts with a class colour switch (on unless switched off)
function Q.Font(fs, s, prefix, size, cr, cg, cb)
    local outline = Theme.TextOutline(s[prefix .. "Outline"], "OUTLINE")
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    Theme.SetFont(fs, Theme.Font(true), size, flags, true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
    else fs:SetShadowOffset(0, 0) end
    if cr and s[prefix .. "Class"] ~= false then fs:SetTextColor(cr, cg, cb); return true end
    local c = s[prefix .. "Color"]
    if type(c) == "table" then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1); return true end
    return false
end

local defaultsOf = setmetatable({}, { __mode = "k" })
-- the default of a setting of a helper (settings table as Q.Settings returns it)
function Q.DefaultOf(tbl, k)
    local d = defaultsOf[tbl]
    return d and d[k]
end

function Q.Settings(key, defaults)
    local st = ns.Database.Settings()
    if type(st.qol) ~= "table" then st.qol = {} end
    local s = st.qol[key]
    if type(s) ~= "table" then s = {}; st.qol[key] = s end
    for k, v in pairs(defaults) do
        if s[k] == nil then s[k] = copy(v) end
    end
    defaultsOf[s] = defaults
    return s
end

-- nil for secret values and secret tables
function Q.Hidden(v)
    if ns.IsSecret(v) then return true end
    if issecrettable and issecrettable(v) then return true end
    return false
end
function Q.Plain(v)
    if Q.Hidden(v) then return nil end
    return v
end

-- "a, b; c" -> { [lower name] = true } or nil
function Q.NameSet(text)
    local set, any = {}, false
    for n in tostring(text or ""):gmatch("[^,;]+") do
        n = n:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if n ~= "" then set[n] = true; any = true end
    end
    return any and set or nil
end

function Q.SpellName(id)
    if not id then return nil end
    local n
    if C_Spell and C_Spell.GetSpellName then n = ns.Call(C_Spell.GetSpellName, id) end
    if type(n) ~= "string" and GetSpellInfo then n = ns.Call(GetSpellInfo, id) end
    return type(n) == "string" and n or nil
end
function Q.SpellIcon(id)
    if not id then return nil end
    local icon
    if C_Spell and C_Spell.GetSpellTexture then icon = ns.Call(C_Spell.GetSpellTexture, id) end
    if not icon and GetSpellInfo then icon = select(3, ns.Call(GetSpellInfo, id)) end
    return icon
end

-- sample content: unlock mode with previews, or the page's "Preview" button
local samples, timers = {}, {}
function Q.Sample(key)
    if samples[key] then return true end
    return ns.Movers and ns.Movers.ShowSamples and ns.Movers.ShowSamples() or false
end
function Q.PreviewOn(key) return samples[key] == true end
function Q.SetPreview(key, on)
    samples[key] = on and true or nil
    if timers[key] then timers[key]:Cancel(); timers[key] = nil end
    if on and C_Timer and C_Timer.NewTimer then
        timers[key] = C_Timer.NewTimer(20, function() timers[key] = nil; Q.SetPreview(key, false) end)
    end
    ns.Fire("LG_QOL", key)
end
function Q.TogglePreview(key) Q.SetPreview(key, not samples[key]) end

-- sound names the notifications use, "none" first
function Q.SoundItems()
    local L = ns.L
    local list = { { value = "none", text = L.OFF } }
    for _, s in ipairs(ns.Notify and ns.Notify.SOUNDS or { "milestone", "epic", "ping" }) do
        list[#list + 1] = { value = s, text = L["NTF_SOUND_" .. s] or s }
    end
    return list
end
function Q.Play(sound) if sound and sound ~= "none" then ns.Sound(sound) end end

-- the item on the cursor (picked up in the bags or on the character): id, link
function Q.CursorItem()
    local kind, id, link = ns.Call(GetCursorInfo)
    if Q.Plain(kind) ~= "item" then return nil end
    return tonumber(Q.Plain(id)), Q.Plain(link)
end

-- the icon that follows the cursor while a tile is dragged into another list
local ghost
function Q.DragGhost()
    if ghost then return ghost end
    ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetSize(30, 30)
    ghost:EnableMouse(false)
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost.icon:SetAllPoints()
    Theme.Crop(ghost.icon)
    ghost:SetAlpha(0.85)
    ghost:Hide()
    return ghost
end

function Q.InCombat()
    if InCombatLockdown() then return true end
    return Q.Plain(ns.Call(UnitAffectingCombat, "player")) == true
end
