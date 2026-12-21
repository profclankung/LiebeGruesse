-- Cooldowns page: displays (style) and spells (placement, rows, columns)
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Spells, Cooldowns = ns.CooldownSpells, ns.Cooldowns

local function cd() return ns.Database.Settings().cd end
local function Bars() return ns.CooldownBars end
local function relayout() ns.Fire("LG_COOLDOWNS") end

local state = { display = "raid", spell = nil }
ns.CooldownsPage = {
    Open = function(key)
        state.display = key or state.display
        ns.Window.Show("cooldowns")
        if ns.CooldownsPage.selectTab then ns.CooldownsPage.selectTab("displays") end
    end,
}

local BUFFS_KEY = "_buffs"   -- the active buffs in the display list
local function isBuffs() return state.display == BUFFS_KEY end
local REQ_KEY = "_requests"   -- the cooldown requests tab (Requests.lua)
local function isReq() return state.display == REQ_KEY end

local function displayItems()
    local items = {}
    for _, key in ipairs(Bars().Keys()) do
        local d = Bars().Display(key)
        items[#items + 1] = { value = key, text = d.name }
    end
    items[#items + 1] = { value = BUFFS_KEY, text = L.CD_BUFFS }
    return items
end

local function className(class)
    if class == "ALL" then return L.CD_ALL_CLASSES end
    return ns.ClassName(class)
end

local function opts(list)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = { value = e[1], text = e[2] } end
    return out
end

---------------------------------------------------------------------------
-- Template picker: one card per template with a small sample of its look
---------------------------------------------------------------------------
local SAMPLE_NAMES = { WARRIOR = "Borin", PALADIN = "Lia", DRUID = "Finn", PRIEST = "Arwen", MAGE = "Celia",
    ROGUE = "Dorn", SHAMAN = "Elara", WARLOCK = "Mira", HUNTER = "Tarek", ALL = "Salty" }
local SAMPLE_LEFT = { 0, 0.62, 0, 0.3 }   -- share of the cooldown left per sample row (0 = ready)

local function classRGB(class)
    local c = Bars().WA_CLASS[class]
    if c then return c[1], c[2], c[3] end
    return 0.6, 0.6, 0.6
end

-- a few spells of different classes first (the sample shows several players)
local function sampleSpells(key, n)
    local all, out, used = Bars().TemplateSpells(key), {}, {}
    for _, s in ipairs(all) do
        if #out < n and not used[s.class] then used[s.class] = true; out[#out + 1] = s end
    end
    for _, s in ipairs(all) do
        if #out >= n then break end
        local dup = false
        for _, o in ipairs(out) do if o == s then dup = true end end
        if not dup then out[#out + 1] = s end
    end
    return out
end

local function sampleIcon(box, spell, x, y, size, left)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetColorTexture(0, 0, 0, 1)
    bg:SetSize(size, size)
    bg:SetPoint("TOPLEFT", x, -y)
    local t = box:CreateTexture(nil, "ARTWORK")
    t:SetTexture(Spells.Icon(spell))
    ns.Theme.Crop(t)
    t:SetPoint("TOPLEFT", bg, "TOPLEFT", 1, -1)
    t:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -1, 1)
    if left > 0 then
        t:SetVertexColor(0.4, 0.4, 0.4)
        local n = UI.Text(box, 10, "text", "CENTER", "OUTLINE", true)
        n:SetPoint("CENTER", bg, "CENTER", 0, 0)
        n:SetText(tostring(math.floor(Spells.Cooldown(spell) * left + 0.5)))
    end
end

-- draws the sample of one template into box (92 x 62)
local function drawSample(box, key)
    local kind = Bars().TemplateKind(key)
    local W = 92
    if kind == "empty" then
        local plus = UI.Text(box, 24, "accent", "CENTER")
        plus:SetPoint("CENTER")
        plus:SetText("+")
        return
    end
    if kind == "attach" then
        -- mock party frames with the member's icon right next to them
        for i, spell in ipairs(sampleSpells(key, 3)) do
            local y = (i - 1) * 21
            local fr = box:CreateTexture(nil, "BORDER")
            local r, g, b = classRGB(spell.class)
            fr:SetColorTexture(r, g, b, 0.6)
            fr:SetSize(48, 19)
            fr:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -y)
            local name = UI.Text(box, 9, "text", "CENTER", "OUTLINE")
            name:SetPoint("CENTER", fr, "CENTER")
            name:SetText(SAMPLE_NAMES[spell.class] or "")
            sampleIcon(box, spell, W - 48 - 2 - 19, y, 19, SAMPLE_LEFT[i] or 0)
        end
        return
    end
    if kind == "icons" then
        for i, spell in ipairs(sampleSpells(key, 4)) do
            local x, y = ((i - 1) % 3) * 30 + 2, math.floor((i - 1) / 3) * 31 + 2
            sampleIcon(box, spell, x, y, 28, SAMPLE_LEFT[i] or 0)
        end
        return
    end
    -- bars: icon, class-coloured bar, name and time
    for i, spell in ipairs(sampleSpells(key, 3)) do
        local y = (i - 1) * 20 + 2
        local ic = box:CreateTexture(nil, "ARTWORK")
        ic:SetTexture(Spells.Icon(spell))
        ns.Theme.Crop(ic)
        ic:SetSize(17, 17)
        ic:SetPoint("TOPLEFT", 0, -y)
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0, 0, 0, 0.6)
        bg:SetSize(W - 18, 17)
        bg:SetPoint("TOPLEFT", 18, -y)
        local left = SAMPLE_LEFT[i] or 0
        local fill = box:CreateTexture(nil, "BORDER")
        local r, g, b = classRGB(spell.class)
        fill:SetColorTexture(r, g, b, 0.9)
        fill:SetSize(math.max(1, (W - 18) * (1 - left)), 17)
        fill:SetPoint("TOPRIGHT", bg, "TOPRIGHT")
        local name = UI.Text(box, 9, "text", nil, "OUTLINE")
        name:SetPoint("LEFT", bg, "LEFT", 3, 0)
        name:SetText(SAMPLE_NAMES[spell.class] or "")
        if left > 0 then
            local t = UI.Text(box, 9, "text", "RIGHT", "OUTLINE")
            t:SetPoint("RIGHT", bg, "RIGHT", -3, 0)
            t:SetText(ns.Duration(Spells.Cooldown(spell) * left))
        end
    end
end

-- Templates combine: a click picks a card (or takes it back), "Create" makes
-- one display of every picked template – each in a column of its own. The
-- empty card creates an empty display at once.
local picker
local CARD_W, CARD_H, PER_ROW, FOOT_H = 250, 92, 3, 48
local function paintCards()
    for _, c in ipairs(picker.cards) do
        local at
        for i, k in ipairs(picker.sel) do if k == c.key then at = i end end
        c:SetBackdropBorderColor(Theme.Color((at or c.hot) and "accent" or "borderDim"))
        c:SetBackdropColor(Theme.Color(at and "selected" or "panel"))
        c.num:SetText(at and tostring(at) or "")
        c.num:SetShown(at ~= nil)
    end
    local n = #picker.sel
    picker.create:SetText(n > 1 and L.CD_TPL_CREATE_N:format(n) or L.CD_TPL_CREATE)
    picker.create:SetEnabled(n > 0)
    local names = {}
    for _, k in ipairs(picker.sel) do names[#names + 1] = L["CD_TPL_" .. k] end
    picker.picked:SetText(n > 0 and table.concat(names, " + ") or L.CD_TPL_NONE)
end
local function showTemplates(onPick)
    if not picker then
        local order = Bars().TEMPLATE_ORDER
        local rows = math.ceil(#order / PER_ROW)
        picker = UI.Panel(UIParent, "bg", "border")
        UI.Float(picker, "DIALOG")
        picker:SetSize(PER_ROW * (CARD_W + 8) + 24, rows * (CARD_H + 8) + 84 + FOOT_H)
        picker:SetPoint("CENTER")
        picker:EnableMouse(true)
        picker:SetMovable(true)
        picker:RegisterForDrag("LeftButton")
        picker:SetScript("OnDragStart", picker.StartMoving)
        picker:SetScript("OnDragStop", picker.StopMovingOrSizing)
        picker.title = UI.Text(picker, 16, "text", nil, nil, true)
        picker.title:SetPoint("TOPLEFT", 16, -16)
        picker.title:SetText(L.CD_TPL_PICK_TITLE)
        picker.sub = UI.Text(picker, 11, "muted")
        picker.sub:SetPoint("TOPLEFT", 16, -40)
        picker.sub:SetText(L.CD_TPL_PICK_HINT)
        picker.close = UI.IconButton(picker, "x", 18, function() picker:Hide() end)
        picker.close:SetPoint("TOPRIGHT", -10, -10)
        picker.sel = {}
        picker.create = UI.Button(picker, L.CD_TPL_CREATE, 200, 30, function()
            if #picker.sel == 0 then return end
            local list = { unpack(picker.sel) }
            picker:Hide()
            if picker.onPick then picker.onPick(#list == 1 and list[1] or list) end
        end, "plus")
        picker.create:SetPoint("BOTTOMRIGHT", -14, 12)
        UI.AccentButton(picker.create)
        picker.picked = UI.Text(picker, 12, "textDim")
        picker.picked:SetPoint("LEFT", picker, "BOTTOMLEFT", 16, 12 + 15)
        picker.picked:SetPoint("RIGHT", picker.create, "LEFT", -12, 0)
        picker.picked:SetWordWrap(false)
        picker.cards = {}
        for i, key in ipairs(order) do
            local c = CreateFrame("Button", nil, picker, "BackdropTemplate")
            c:SetSize(CARD_W, CARD_H)
            c:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
            c:SetBackdropColor(Theme.SkinColor(nil, "panel"))
            c:SetBackdropBorderColor(Theme.Color("borderDim"))
            c:SetPoint("TOPLEFT", 12 + ((i - 1) % PER_ROW) * (CARD_W + 8), -66 - math.floor((i - 1) / PER_ROW) * (CARD_H + 8))
            c.key = key
            c.box = CreateFrame("Frame", nil, c)
            c.box:SetSize(92, 62)
            c.box:SetPoint("LEFT", 10, 0)
            drawSample(c.box, key)
            c.name = UI.Text(c, 13, "text")
            c.name:SetPoint("TOPLEFT", 114, -12)
            c.name:SetWidth(CARD_W - 124)
            c.name:SetText(L["CD_TPL_" .. key])
            c.tip = UI.Text(c, 11, "muted")
            c.tip:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
            c.tip:SetWidth(CARD_W - 124)
            c.tip:SetHeight(CARD_H - 38)
            c.tip:SetWordWrap(true)
            c.tip:SetJustifyV("TOP")
            c.tip:SetText(L["CD_TPL_" .. key .. "_TIP"])
            -- the pick order (= column) in the corner
            c.num = UI.Text(c, 13, "accent", "RIGHT", nil, true)
            c.num:SetPoint("TOPRIGHT", -10, -10)
            c:SetScript("OnEnter", function(self)
                self.hot = true
                self:SetBackdropBorderColor(Theme.Color("accent"))
                local names = {}
                for _, s in ipairs(Bars().TemplateSpells(self.key)) do
                    if #names < 14 then names[#names + 1] = Spells.Name(s) end
                end
                local lines = { L["CD_TPL_" .. self.key .. "_TIP"] }
                if #names > 0 then lines[2] = L.CD_TPL_SPELLS:format(table.concat(names, ", ")) end
                lines[#lines + 1] = self.key == "empty" and L.CD_TPL_CLICK or L.CD_TPL_CLICK_PICK
                UI.Tooltip(self, L["CD_TPL_" .. self.key], lines)
            end)
            c:SetScript("OnLeave", function(self)
                self.hot = nil
                paintCards()
                GameTooltip:Hide()
            end)
            c:SetScript("OnClick", function(self)
                GameTooltip:Hide()
                if self.key == "empty" then
                    picker:Hide()
                    if picker.onPick then picker.onPick("empty") end
                    return
                end
                local at
                for i, k in ipairs(picker.sel) do if k == self.key then at = i end end
                if at then table.remove(picker.sel, at) else picker.sel[#picker.sel + 1] = self.key end
                paintCards()
            end)
            picker.cards[i] = c
        end
    end
    picker.onPick = onPick
    wipe(picker.sel)
    paintCards()
    picker:Show()
    return picker
end

-- template picker from anywhere (test command): picking creates the display and opens it
function ns.CooldownsPage.ShowTemplates(onPick)
    return showTemplates(onPick or function(t) ns.CooldownsPage.Open(Bars().AddDisplay(t)) end)
end

---------------------------------------------------------------------------
-- One page, no tabs:
--   top:    which display (dropdown, on/off, new, delete) and page buttons
--   left:   the display's spells in columns (drag, click = its settings)
--   right:  one panel that shows what was clicked – the display's settings,
--           a spell's settings, the spells to add, or the tracker settings
---------------------------------------------------------------------------
local PANEL_W = 360

---------------------------------------------------------------------------
-- Display settings (right panel)
---------------------------------------------------------------------------
local function buildDisplayForm(parent, page)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local form = UI.Form(pane)
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    -- (the active buffs shown: the form still answers the search, for the raid display)
    local function sel() return Bars().Display(state.display) or Bars().Display("raid") or Bars().Display(Bars().Keys()[1]) end
    local function def(field) return function() return Bars().DefaultOf and Bars().DefaultOf(state.display, field) end end
    local function get(field) return UI.WithDefault(function() return sel()[field] end, def(field)) end
    local function set(field) return function(v) sel()[field] = v; relayout() end end
    local function isBars() return sel().mode ~= "icons" end
    local function isIcons() return sel().mode == "icons" end
    local function isRows() return isIcons() and sel().byPlayer == true end
    local function notRows() return not isRows() end
    local function color(field) return UI.WithDefault(function() local c = sel()[field]; return c[1], c[2], c[3], c[4], c.m end, def(field)) end
    local function setColor(field) return function(r, g, b, a, m) sel()[field] = UI.ColorTable(r, g, b, a or 1, m); relayout() end end
    local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end

    -- 1. the display: name, bars or icons
    local basics = form:Section(L.CD_SECTION_BASICS)
    basics:Edit(L.CD_DISPLAY_NAME, get("name"), function(v) if v ~= "" then sel().name = v; relayout(); page.RefreshTop() end end)
    basics:Segment(L.CD_MODE, opts({ { "bars", L.CD_MODE_BARS }, { "icons", L.CD_MODE_ICONS } }), get("mode"),
        function(v) sel().mode = v; relayout() end, { width = 180 })

    -- 2. when the display shows
    local cond = form:Section(L.CD_VISIBILITY)
    local function free() return not (sel().attach and sel().mode == "icons") end
    cond:Note(L.CD_ATTACH_PARTY_ONLY, { col = 0, height = 30, show = function() return not free() end })
    cond:Toggle(L.CD_WHEN_SOLO, get("whenSolo"), set("whenSolo"), { show = free, tip = L.CD_WHEN_SOLO_TIP })
    cond:Toggle(L.CD_WHEN_PARTY, get("whenParty"), set("whenParty"), { show = free })
    cond:Toggle(L.CD_WHEN_RAID, get("whenRaid"), set("whenRaid"), { show = free })
    cond:Toggle(L.CD_HIDE_IDLE, get("hideIdle"), set("hideIdle"), { tip = L.CD_HIDE_IDLE_TIP })
    cond:Dropdown(L.CD_WHERE, function() return opts({ { "any", L.CD_WHERE_ANY }, { "instance", L.CD_WHERE_INSTANCE },
        { "dungeon", L.CD_WHERE_DUNGEON }, { "raid", L.CD_WHERE_RAID }, { "world", L.CD_WHERE_WORLD } }) end,
        get("where"), set("where"))
    cond:Segment(L.CD_COMBAT_COND, opts({ { "any", L.CD_COMBAT_ANY }, { "combat", L.CD_COMBAT_IN }, { "nocombat", L.CD_COMBAT_OUT } }),
        get("combat"), set("combat"), { width = 220 })
    -- the mouse goes through it (as in its unlock-mode menu)
    cond:Toggle(L.MOVE_CLICK_THROUGH, function() return sel().clickThrough == true end,
        function(v) sel().clickThrough = v or nil; relayout() end, { tip = L.MOVE_CLICK_THROUGH_TIP })

    -- 3. size and place
    local size = form:Section(L.CD_SECTION_SIZE)
    local function isAttached() return isIcons() and sel().attach == true end
    size:Toggle(L.CD_BY_PLAYER, get("byPlayer"), function(v) sel().byPlayer = v; relayout(); form:Refresh() end,
        { show = isIcons, tip = L.CD_BY_PLAYER_TIP })
    size:Toggle(L.CD_ATTACH, get("attach"), set("attach"), { show = isIcons, tip = L.CD_ATTACH_TIP })
    size:Segment(L.CD_ORIENT, opts({ { "H", L.CD_ORIENT_H }, { "V", L.CD_ORIENT_V } }), get("orient"), set("orient"),
        { width = 180, show = isIcons, tip = L.CD_ORIENT_TIP })
    size:Segment(L.CD_GROW, opts({ { "DOWN", L.CD_GROW_DOWN }, { "UP", L.CD_GROW_UP } }), get("grow"), set("grow"), { width = 160 })
    size:Segment(L.CD_ATTACH_SIDE, opts({ { "LEFT", L.CD_SIDE_LEFT }, { "RIGHT", L.CD_SIDE_RIGHT }, { "TOP", L.CD_SIDE_TOP }, { "BOTTOM", L.CD_SIDE_BOTTOM } }),
        get("attachSide"), set("attachSide"), { width = 220, show = isAttached })
    size:Segment(L.CD_ATTACH_ALIGN, opts({ { "TOP", L.CD_ALIGN_START }, { "CENTER", L.CD_ALIGN_CENTER }, { "BOTTOM", L.CD_ALIGN_END } }),
        get("attachAlign"), set("attachAlign"), { width = 220, show = isAttached, tip = L.CD_ATTACH_ALIGN_TIP })
    size:Slider(L.CD_SCALE, 0.5, 2, 0.05, get("scale"), set("scale"), { fmt = pct })
    size:Slider(L.CD_BAR_WIDTH, 40, 400, 1, get("width"), set("width"), { show = isBars })
    size:Slider(L.CD_BAR_HEIGHT, 8, 48, 1, get("height"), set("height"), { show = isBars })
    size:Slider(L.CD_ICON_WIDTH, 12, 80, 1, get("iconWidth"), set("iconWidth"), { show = isIcons })
    size:Slider(L.CD_ICON_HEIGHT, 12, 80, 1, get("iconHeight"), set("iconHeight"), { show = isIcons })
    size:Slider(L.CD_ICONS_PER_ROW, 1, 12, 1, get("iconsPerRow"), set("iconsPerRow"), { show = isIcons, tip = L.CD_ICONS_PER_ROW_TIP })
    size:Slider(L.CD_NAME_WIDTH, 30, 140, 1, function() return sel().nameWidth or 64 end, set("nameWidth"), { show = isRows })
    size:Slider(L.CD_ATTACH_GAP, -20, 60, 1, get("attachX"), set("attachX"), { show = isAttached })
    size:Slider(L.CD_ATTACH_SHIFT, -60, 60, 1, get("attachY"), set("attachY"), { show = isAttached })

    -- 4. whose cooldowns, how many and in which order
    local who = form:Section(L.CD_PLAYERS_SECTION)
    who:Dropdown(L.CD_SORT, function() return opts({ { "name", L.CD_SORT_NAME }, { "class", L.CD_SORT_CLASS },
        { "ready", L.CD_SORT_READY }, { "remaining", L.CD_SORT_REMAINING } }) end, get("sort"), set("sort"))
    -- which cooldowns: all, only running ones, only ready ones (one choice, two stored flags)
    who:Segment(L.CD_SHOW_WHICH, { { value = "all", text = L.CD_SHOW_ALL }, { value = "running", text = L.CD_SHOW_RUNNING },
            { value = "ready", text = L.CD_SHOW_READY } },
        function() return sel().hideRunning and "ready" or (sel().hideReady and "running" or "all") end,
        function(v) sel().hideReady = v == "running"; sel().hideRunning = v == "ready"; relayout() end,
        { width = 260, tip = L.CD_SHOW_WHICH_TIP })
    who:Toggle(L.CD_EXCLUDE_SELF, get("excludeSelf"), function(v) sel().excludeSelf = v; if v then sel().onlyMe = false end; relayout(); form:Refresh() end)
    who:Toggle(L.CD_ONLY_ME, get("onlyMe"), function(v) sel().onlyMe = v; if v then sel().excludeSelf = false end; relayout(); form:Refresh() end,
        { tip = L.CD_ONLY_ME_TIP })
    who:Toggle(L.CD_MY_GROUP, get("mySubgroup"), set("mySubgroup"), { tip = L.CD_MY_GROUP_TIP })
    who:Edit(L.CD_PLAYERS, function() return sel().players or "" end, function(v) sel().players = v; relayout() end,
        { placeholder = L.CD_PLAYERS_PH, tip = L.CD_PLAYERS_TIP })
    who:Slider(L.CD_MAX_ENTRIES, 0, 40, 1, function() return sel().maxEntries or 0 end, set("maxEntries"),
        { tip = L.CD_MAX_ENTRIES_TIP, fmt = function(v) return v == 0 and L.CD_MAX_ALL or tostring(v) end })

    -- 5. text
    local text = form:Section(L.CD_STYLE_TEXT, { collapsed = true })
    text:Dropdown(L.FONT, function() return Theme.Fonts() end, get("font"), set("font"))
    text:Slider(L.FONT_SIZE, 6, 24, 1, get("fontSize"), set("fontSize"))
    text:Dropdown(L.CD_OUTLINE, function() return opts({ { "NONE", L.CD_OUTLINE_NONE }, { "OUTLINE", L.CD_OUTLINE_THIN }, { "THICKOUTLINE", L.CD_OUTLINE_THICK } }) end,
        get("outline"), set("outline"))
    text:Dropdown(L.CD_TEXT, function() return opts({ { "name", L.CD_TEXT_NAME }, { "fullname", L.CD_TEXT_FULLNAME },
        { "name_spell", L.CD_TEXT_NAME_SPELL }, { "spell_name", L.CD_TEXT_SPELL_NAME }, { "spell", L.CD_TEXT_SPELL }, { "none", L.CD_TEXT_NONE } }) end,
        get("textFormat"), set("textFormat"), { show = isBars })
    text:Toggle(L.CD_SHOW_TIME, get("showTime"), set("showTime"),
        { more = ns.QoLKit.TextOptions(sel, "iconTime", ns.QoLKit.POS_ICON, relayout, nil, { noColor = true, noOutline = true }), moreTitle = L.CD_ICON_TIME_TEXT })
    text:Toggle(L.CD_SHOW_NAMES, get("showNames"), set("showNames"), { show = function() return isIcons() and not sel().byPlayer end,
        more = ns.QoLKit.TextOptions(sel, "iconName", ns.QoLKit.POS_ICON, relayout, nil, { noColor = true, noOutline = true }), moreTitle = L.CD_SHOW_NAMES })
    text:Toggle(L.CD_HIDE_READY_TIME, get("hideReadyTime"), set("hideReadyTime"), { show = isBars, tip = L.CD_HIDE_READY_TIME_TIP })
    text:Edit(L.CD_READY_TEXT_SHORT, get("readyText"), set("readyText"), { placeholder = L.CD_READY,
        show = function() return isBars() and not sel().hideReadyTime end })
    text:Toggle(L.CD_NAME_ABOVE, get("nameAbove"), set("nameAbove"), { tip = L.CD_NAME_ABOVE_TIP })

    -- 6. colours and effects
    local look = form:Section(L.CD_STYLE_LOOK, { collapsed = true })
    look:Dropdown(L.CD_TEXTURE, function() return Theme.Textures() end, get("texture"), set("texture"), { show = isBars })
    look:Toggle(L.CD_SHOW_ICON, get("showIcon"), set("showIcon"), { show = isBars })
    look:Segment(L.CD_ICON_SIDE, opts({ { "LEFT", L.LEFT_SIDE }, { "RIGHT", L.RIGHT_SIDE } }), get("iconSide"), set("iconSide"),
        { width = 160, show = isBars })
    look:Segment(L.CD_ICON_BORDER, opts({ { "none", L.CD_BORDER_NONE }, { "black", L.CD_BORDER_BLACK }, { "class", L.CD_BORDER_CLASS } }),
        get("iconBorder"), set("iconBorder"), { width = 220, show = isIcons })
    look:Toggle(L.CD_BORDER, get("border"), set("border"))
    look:Segment(L.CD_FILL, opts({ { "drain", L.CD_FILL_DRAIN }, { "fill", L.CD_FILL_FILL } }), get("fill"), set("fill"),
        { width = 180, show = isBars })
    look:Toggle(L.CD_REVERSE, get("reverse"), set("reverse"), { show = isBars, tip = L.CD_REVERSE_TIP })
    look:Toggle(L.CD_FADE_READY, get("fadeReady"), set("fadeReady"), { tip = L.CD_FADE_READY_TIP,
        more = function(pop) pop:Slider(L.CD_FADE_ALPHA, 0, 1, 0.05, get("fadeAlpha"), set("fadeAlpha"), pct) end, moreTitle = L.CD_FADE_READY })
    look:Toggle(L.CD_SMOOTH_FADE, function() return sel().smoothFade ~= false end, set("smoothFade"), { tip = L.CD_SMOOTH_FADE_TIP })
    look:Toggle(L.CD_DIM_CD, get("iconDimCd"), set("iconDimCd"), { show = isIcons, tip = L.CD_DIM_CD_TIP })
    -- glow while a cooldown is ready (this display's own)
    local glowGet, glowSet = ns.Glows.Store(sel, "readyGlow")
    look:Control(L.CD_READY_GLOW, function(row, changed)
        return UI.GlowControl(row, { get = glowGet, set = glowSet }, function() relayout(); changed() end)
    end, { width = UI.GLOW_CONTROL_W, tip = L.CD_READY_GLOW_TIP })
    look:Toggle(L.CD_FADE_STALE, function() return sel().fadeStale ~= false end, set("fadeStale"), { tip = L.CD_FADE_STALE_TIP,
        more = function(pop) pop:Slider(L.CD_STALE_ALPHA, 0.1, 1, 0.05, get("staleAlpha"), set("staleAlpha"), pct) end, moreTitle = L.CD_FADE_STALE })
    look:Dropdown(L.CD_COLOR_MODE, function() return opts({ { "wa", L.CD_COLOR_WA }, { "class", L.CD_COLOR_CLASS }, { "custom", L.CD_COLOR_CUSTOM } }) end,
        get("colorMode"), set("colorMode"))
    look:Color(L.CD_BAR_COLOR, color("barColor"), setColor("barColor"), { alpha = true, show = function() return sel().colorMode == "custom" end })
    look:Dropdown(L.CD_CD_COLOR_MODE, function() return opts({ { "same", L.CD_CD_SAME }, { "dim", L.CD_CD_DIM }, { "grey", L.CD_CD_GREY }, { "custom", L.CD_COLOR_CUSTOM } }) end,
        get("cdColorMode"), set("cdColorMode"), { show = isBars })
    look:Color(L.CD_CD_COLOR, color("cdColor"), setColor("cdColor"), { alpha = true,
        show = function() return isBars() and sel().cdColorMode == "custom" end })
    look:Color(L.CD_BG_COLOR, color("bgColor"), setColor("bgColor"), { alpha = true, show = isBars })
    look:Segment(L.CD_TEXT_COLOR_MODE, opts({ { "white", L.CD_TEXT_WHITE }, { "class", L.CD_COLOR_CLASS } }), get("textColorMode"),
        set("textColorMode"), { width = 180, show = isBars })
    look:Color(L.CD_TEXT_COLOR, color("textColor"), setColor("textColor"))
    look:Color(L.CD_READY_COLOR, color("readyColor"), setColor("readyColor"), { show = isBars })

    -- 7. fine-tuning; resets at the end
    local fine = form:Section(L.CD_SECTION_ADVANCED, { collapsed = true })
    fine:Toggle(L.CD_COLLAPSE, get("collapse"), set("collapse"), { tip = L.CD_COLLAPSE_TIP, show = notRows })
    fine:Slider(L.CD_PICK_COLUMNS, 0, 8, 1, function() return sel().pickColumns or 0 end, set("pickColumns"),
        { show = notRows, tip = L.CD_PICK_COLUMNS_TIP, fmt = function(v) return v == 0 and L.CD_COLUMNS_MANUAL or tostring(v) end })
    fine:Slider(L.CD_SPACING, 0, 20, 1, get("spacing"), set("spacing"))
    fine:Slider(L.CD_COL_SPACING, 0, 60, 1, get("colSpacing"), set("colSpacing"), { show = notRows })
    fine:Slider(L.CD_ICON_ZOOM, 0, 0.9, 0.05, get("iconZoom"), set("iconZoom"), { fmt = pct, show = isBars })
    fine:Slider(L.CD_LABEL_OFFSET, 0, 20, 1, get("labelOffset"), set("labelOffset"), { show = isBars })
    fine:Edit(L.CD_FRAME_HINT, function() return cd().frameHint or "" end,
        function(v) cd().frameHint = v; ns.CooldownBars.RescanFrames(); relayout() end,
        { show = isAttached, placeholder = L.CD_FRAME_HINT_PH, tip = L.CD_FRAME_HINT_TIP })
    fine:Buttons({ { L.CD_FRAME_CHECK, function()
        local found = ns.CooldownBars.FoundFrames()
        if #found == 0 then ns.Print(L.CD_FRAME_NONE) end
        for _, e in ipairs(found) do
            ns.Print(("%s → %s"):format(e.name or "?", e.frame or Theme.HexColor("bad", L.CD_FRAME_MISSING)))
        end
    end } }, { show = isAttached })
    fine:Buttons({
        { L.CD_RESET_POSITION, function() Bars().ResetPosition(state.display) end, width = 160, icon = "move" },
        { L.CD_RESET_STYLE, function() Bars().ResetDisplay(state.display); pane.Refresh() end, width = 160, icon = "rotate-ccw" },
        { L.CD_WA_LOOK, function() Bars().ApplyWALook(state.display); relayout(); pane.Refresh() end, width = 160, icon = "palette" },
    })

    function pane.Refresh() form:Refresh() end
    pane.form = form
    return pane
end

---------------------------------------------------------------------------
-- Tracker settings (right panel): everything that is not one display
---------------------------------------------------------------------------
local function buildGeneralForm(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local form = UI.Form(pane)
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    local tracker = form:Section(L.CD_TRACKER)
    tracker:Toggle(L.CD_ENABLED, function() return cd().enabled end, function(v) cd().enabled = v; relayout(); ns.Window.RefreshDots() end)
    tracker:Toggle(L.CD_OBSERVE, function() return cd().observe ~= false end, function(v) cd().observe = v end, { tip = L.CD_OBSERVE_TIP })
    tracker:Toggle(L.CD_HIDE_OWN, function() return cd().hideOwn end, function(v) cd().hideOwn = v; relayout() end, { tip = L.CD_HIDE_OWN_TIP })
    tracker:Toggle(L.CD_LOCKED, function() return cd().locked end, function(v) cd().locked = v; relayout() end, { tip = L.CD_LOCKED_TIP })
    tracker:Buttons({ { L.CD_RESET_ALL_POSITIONS, function()
        for _, key in ipairs(Bars().Keys()) do Bars().ResetPosition(key) end
    end, width = 200, icon = "rotate-ccw" } })

    local actions = function() return opts({ { "request", L.CD_ACTION_REQUEST }, { "whisper", L.CD_ACTION_WHISPER }, { "call", L.CD_ACTION_CALL }, { "none", L.CD_ACTION_NONE } }) end
    local click = form:Section(L.CD_CLICK_ACTIONS)
    click:Dropdown(L.CD_KEY_LEFT, actions, function() return cd().clickLeft end, function(v) cd().clickLeft = v end)
    click:Dropdown(L.CD_KEY_SHIFT, actions, function() return cd().clickShift end, function(v) cd().clickShift = v end)
    click:Dropdown(L.CD_KEY_RIGHT, actions, function() return cd().clickRight end, function(v) cd().clickRight = v end)
    click:Toggle(L.CD_ONLY_READY, function() return cd().onlyReady end, function(v) cd().onlyReady = v end, { tip = L.CD_ONLY_READY_TIP })
    click:Edit(L.CD_WHISPER_TEXT, function() return cd().whisperText or L.CD_WHISPER_DEFAULT end,
        function(v) cd().whisperText = (v ~= "" and v ~= L.CD_WHISPER_DEFAULT) and v or nil end, { tip = L.CD_TOKENS })
    click:Edit(L.CD_CALL_TEXT, function() return cd().callText or L.CD_CALL_DEFAULT end,
        function(v) cd().callText = (v ~= "" and v ~= L.CD_CALL_DEFAULT) and v or nil end, { tip = L.CD_TOKENS })
    click:Note(L.CD_TOKENS, { col = 0 })

    local how = form:Section(L.CD_HOW_TITLE, { collapsed = true })
    how:Note(L.CD_HOW_TEXT, { col = 0, height = 150 })

    function pane.Refresh() form:Refresh() end
    pane.form = form
    return pane
end

---------------------------------------------------------------------------
-- Requests (own tab, the live preview above shows the look and the frame icon)
---------------------------------------------------------------------------
local function buildRequestsPane(parent)
    local Req = ns.CooldownRequests
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local form = UI.Form(pane)
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    local function rs() return Req.Settings() end
    local function get(k) return function() return rs()[k] end end
    local function set(k) return function(v) rs()[k] = v end end
    local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end

    local basics = form:Section(L.CD_REQ_SECTION)
    basics:Note(L.CD_REQ_INFO, { col = 0, height = 58 })
    basics:Toggle(L.CD_REQ_POPUP, get("enabled"), function(v) rs().enabled = v; if not v then Req.HideRequests(); Req.HideMarkers() end end,
        { tip = L.CD_REQ_POPUP_TIP })
    basics:Segment(L.CD_REQ_STYLE, opts({ { "line", L.CD_REQ_STYLE_LINE }, { "tag", L.CD_REQ_STYLE_TAG }, { "flash", L.CD_REQ_STYLE_FLASH } }),
        get("style"), function(v) rs().style = v; Req.HideRequests() end, { width = 270, tip = L.CD_REQ_STYLE_TIP })
    basics:Slider(L.CD_REQ_DURATION, 3, 30, 1, get("duration"), set("duration"), { fmt = function(v) return ("%d s"):format(v) end })
    basics:Slider(L.CD_REQ_ICON_SIZE, 0, 96, 1, get("iconSize"), set("iconSize"), { tip = L.CD_REQ_ICON_SIZE_TIP,
        fmt = function(v) return v == 0 and L.CD_REQ_SIZE_BUFFS:format(Req.IconSize()) or tostring(v) end })
    basics:Segment(L.CD_REQ_GROW, opts({ { "LEFT", L.CD_BUFFS_GROW_LEFT }, { "RIGHT", L.CD_BUFFS_GROW_RIGHT } }), get("grow"), set("grow"),
        { width = 160, tip = L.CD_REQ_GROW_TIP })
    basics:Toggle(L.CD_REQ_SOUND, get("sound"), set("sound"))
    basics:Toggle(L.CD_REQ_WHISPER, get("whisper"), set("whisper"), { tip = L.CD_REQ_WHISPER_TIP })
    basics:Buttons({
        { L.CD_REQ_PREVIEW, function() Req.Preview() end, width = 170, icon = "eye", tip = L.CD_REQ_PREVIEW_TIP },
        { L.QOL_PLACE, function() ns.Window.ToggleMovers() end, width = 150, icon = "move", tip = L.MOVE_ELEMENTS_TIP },
    })

    local frameSec = form:Section(L.CD_REQ_FRAME_SECTION)
    local markerOn = function() return rs().marker ~= false end
    frameSec:Toggle(L.CD_REQ_MARKER, markerOn, function(v) rs().marker = v; if not v then Req.HideMarkers() end end,
        { tip = L.CD_REQ_MARKER_TIP })
    frameSec:Slider(L.CD_REQ_SIZE, 12, 48, 1, get("size"), set("size"), { show = markerOn })
    frameSec:Dropdown(L.CD_REQ_POINT, function()
        local list = {}
        for _, p in ipairs(Req.POINTS) do list[#list + 1] = { p, L["CD_REQ_P_" .. p] or p } end
        return opts(list)
    end, get("point"), set("point"), { show = markerOn })
    frameSec:Slider(L.CD_REQ_X, -60, 60, 1, get("x"), set("x"), { show = markerOn })
    frameSec:Slider(L.CD_REQ_Y, -40, 40, 1, get("y"), set("y"), { show = markerOn })
    frameSec:Toggle(L.CD_REQ_FRAME_GLOW, get("frameGlow"), set("frameGlow"), { tip = L.CD_REQ_FRAME_GLOW_TIP })
    frameSec:Control(L.CD_REQ_GLOW, function(row, changed)
        return UI.GlowControl(row, { get = Req.GlowGet, set = Req.GlowSet }, changed)
    end, { width = UI.GLOW_CONTROL_W, tip = L.CD_REQ_GLOW_TIP })
    frameSec:Note(L.CD_REQ_FRAME_NOTE, { col = 0, height = 30 })

    function pane.Refresh() form:Refresh() end
    pane.form = form
    return pane
end

---------------------------------------------------------------------------
-- Active buffs (right panel): on/off, size, and which buffs
---------------------------------------------------------------------------
local BUFF_GROUPS = {
    { "tank", "CD_BUFFS_TANK" }, { "immune", "CD_BUFFS_IMMUNE" }, { "external", "CD_BUFFS_EXTERNAL" },
    { "defensive", "CD_BUFFS_PERSONAL" }, { "offensive", "CD_BUFFS_OFFENSIVE" }, { "util", "CD_BUFFS_OTHER" }, { "own", "CD_BUFFS_OWN" },
}
local function buildBuffsPane(parent)
    local B = ns.CooldownBuffs
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local form = UI.Form(pane)
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    local function s() return B.Settings() end
    local function get(k) return function() return s()[k] end end
    local function set(k) return function(v) s()[k] = v; B.Layout() end end

    local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end

    local basics = form:Section(L.CD_BUFFS)
    basics:Note(L.CD_BUFFS_INFO, { col = 0, height = 54 })
    basics:Toggle(L.CD_BUFFS_ENABLED, get("enabled"), set("enabled"))
    basics:Toggle(L.CD_BUFFS_SOLO, get("solo"), set("solo"), { tip = L.CD_BUFFS_SOLO_TIP })
    basics:Segment(L.CD_BUFFS_SORT, opts({ { "time", L.CD_BUFFS_SORT_TIME }, { "longest", L.CD_BUFFS_SORT_LONGEST }, { "list", L.CD_BUFFS_SORT_LIST } }),
        get("sort"), set("sort"), { tip = L.CD_BUFFS_SORT_TIP })
    basics:Toggle(L.CD_BUFFS_SOURCE_GAME, function() return s().source ~= "mixed" end,
        function(v) s().source = v and "game" or "mixed"; B.Layout() end, { tip = L.CD_BUFFS_SOURCE_GAME_TIP })

    local size = form:Section(L.CD_SECTION_SIZE)
    UI.ClickThroughRow(size, "cdBuffs")
    size:Segment(L.CD_ORIENT, opts({ { "H", L.CD_ORIENT_H }, { "V", L.CD_ORIENT_V } }), get("orient"), set("orient"), { width = 160, tip = L.CD_BUFFS_ORIENT_TIP })
    size:Segment(L.CD_BUFFS_GROW, opts({ { "LEFT", L.CD_BUFFS_GROW_LEFT }, { "RIGHT", L.CD_BUFFS_GROW_RIGHT } }), get("grow"), set("grow"),
        { width = 160, tip = L.CD_BUFFS_GROW_TIP, show = function() return s().orient ~= "V" end })
    size:Slider(L.CD_BUFFS_SIZE, 16, 96, 1, get("size"), set("size"))
    size:Slider(L.CD_BUFFS_GAP, 0, 40, 1, get("gap"), set("gap"))
    size:Slider(L.CD_BUFFS_PER_LINE, 1, 12, 1, get("perLine"), set("perLine"), { tip = L.CD_BUFFS_PER_LINE_TIP })
    size:Slider(L.CD_BUFFS_MAX, 1, 20, 1, get("max"), set("max"))
    size:Buttons({ { L.CD_RESET_POSITION, function() if ns.Movers.Reset then ns.Movers.Reset("cdBuffs") end end, width = 160, icon = "move" } })

    -- the texts: what, where, how big; outline, colour and offset in the "⋮"
    local relayout = function() B.Layout() end
    local nameText = ns.QoLKit.TextOptions(s, "name", nil, relayout, true, { offsets = true })
    local names = form:Section(L.CD_BUFFS_NAMES_SECTION)
    names:Toggle(L.CD_BUFFS_NAMES, get("names"), set("names"), { tip = L.CD_BUFFS_NAMES_TIP,
        more = function(pop)
            pop:Dropdown(L.CD_BUFFS_NAME_FORMAT, function() return opts({ { "both", L.CD_BUFFS_NAME_BOTH }, { "target", L.CD_BUFFS_NAME_TARGET }, { "caster", L.CD_BUFFS_NAME_CASTER } }) end,
                get("nameFormat"), set("nameFormat"))
            pop:Toggle(L.CD_BUFFS_CLASS_COLORS, get("classColors"), set("classColors"))
            nameText(pop)
        end, moreTitle = L.CD_BUFFS_NAMES })
    names:Segment(L.CD_BUFFS_NAME_SIDE, opts({ { "SPLIT", L.CD_BUFFS_SIDE_SPLIT }, { "BELOW", L.CD_BUFFS_SIDE_BELOW }, { "ABOVE", L.CD_BUFFS_SIDE_ABOVE }, { "RIGHT", L.CD_BUFFS_SIDE_RIGHT } }),
        get("nameSide"), set("nameSide"), { width = 320, tip = L.CD_BUFFS_NAME_SIDE_TIP })
    names:Dropdown(L.CD_BUFFS_NAME_SEP, function() return opts({ { "gt", L.CD_BUFFS_SEP_GT }, { "arrow", L.CD_BUFFS_SEP_ARROW }, { "dash", L.CD_BUFFS_SEP_DASH },
        { "slash", L.CD_BUFFS_SEP_SLASH }, { "line", L.CD_BUFFS_SEP_LINE } }) end, get("nameSep"), set("nameSep"),
        { tip = L.CD_BUFFS_NAME_SEP_TIP })
    names:Toggle(L.CD_BUFFS_SEP_DIM, get("nameSepDim"), set("nameSepDim"))
    names:Toggle(L.CD_BUFFS_NAME_SHORT, get("nameShort"), set("nameShort"), { tip = L.CD_BUFFS_NAME_SHORT_TIP })
    names:Slider(L.FONT_SIZE, 7, 30, 1, get("nameSize"), set("nameSize"))
    names:Slider(L.CD_BUFFS_NAME_LINES, 1, 3, 1, get("nameLines"), set("nameLines"), { tip = L.CD_BUFFS_NAME_LINES_TIP })
    names:Slider(L.CD_BUFFS_NAME_WIDTH, 40, 260, 1, get("nameWidth"), set("nameWidth"), { tip = L.CD_BUFFS_NAME_WIDTH_TIP })
    local mr, mg, mb = Theme.Color("muted")
    names:Toggle(L.CD_BUFFS_SPELL_NAME, get("spellName"), set("spellName"), { tip = L.CD_BUFFS_SPELL_NAME_TIP,
        more = ns.QoLKit.TextOptions(s, "spell", nil, relayout, false, { color = { mr, mg, mb } }), moreTitle = L.CD_BUFFS_SPELL_TEXT })

    local look = form:Section(L.CD_STYLE_LOOK)
    look:Toggle(L.CD_BUFFS_SHOW_TIME, get("showTime"), set("showTime"),
        { more = ns.QoLKit.TextOptions(s, "time", ns.QoLKit.POS_ICON, function() B.Layout() end), moreTitle = L.CD_BUFFS_SHOW_TIME })
    look:Toggle(L.CD_BUFFS_SWIPE, get("swipe"), set("swipe"), { tip = L.CD_BUFFS_SWIPE_TIP })
    look:Toggle(L.CD_BUFFS_BORDER, get("border"), set("border"))
    look:Slider(L.CD_BUFFS_ALPHA, 0.2, 1, 0.05, get("alpha"), set("alpha"), { fmt = pct })

    function pane.Refresh() form:Refresh() end
    pane.form = form
    return pane
end

-- Left side for the active buffs: every buff as a card, grouped; a click
-- switches it on or off (off: greyed out)
local function buildBuffsBoard(parent, page)
    local B = ns.CooldownBuffs
    local board = CreateFrame("Frame", nil, parent)
    board:SetAllPoints()
    local info = UI.Text(board, 11, "muted")
    UI.FullTextOnHover(info)
    info:SetPoint("TOPLEFT", 2, -4)
    info:SetPoint("RIGHT", -150, 0)
    info:SetWordWrap(false)
    info:SetText(L.CD_BUFFS_BOARD_INFO)
    -- like the other displays: the spells to add open on the right
    local addBtn = UI.Button(board, L.CD_ADD_SPELLS, 140, 24, function() page.ShowPanel("buffadd") end, "sparkles")
    addBtn:SetPoint("TOPRIGHT", -8, 0)
    addBtn.tip = { L.CD_BUFFS_ADD_TIP }
    board.addBtn = addBtn
    local area = CreateFrame("Frame", nil, board)
    area:SetPoint("TOPLEFT", 0, -32)
    area:SetPoint("BOTTOMRIGHT")
    local scroll, body = UI.ScrollArea(area)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    board.cards, board.heads = {}, {}

    local function newCard()
        local c = CreateFrame("Button", nil, body, "BackdropTemplate")
        c:SetHeight(30)
        c:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
        c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(22, 22); c.icon:SetPoint("LEFT", 6, 0)
        ns.Theme.Crop(c.icon)
        c.name = UI.Text(c, 12, "text")
        c.name:SetPoint("LEFT", c.icon, "RIGHT", 8, 0)
        c.name:SetPoint("RIGHT", -70, 0)
        c.name:SetWordWrap(false)
        -- who the buff is watched on: tanks only or everybody (a click switches)
        local role = CreateFrame("Button", nil, c)
        role:SetSize(58, 20)
        role:SetPoint("RIGHT", -6, 0)
        UI.Round(role, 3)
        role.icon = UI.Icon(role, "shield", 11)
        role.icon:SetPoint("LEFT", 6, 0)
        role.text = UI.Text(role, 10, "muted", "LEFT", nil, true)
        role.text:SetPoint("LEFT", role.icon, "RIGHT", 4, 0)
        role:SetScript("OnClick", function()
            local id = c.buff.id
            B.SetTankOnly(id, not B.TankOnly(id))
            board.Refresh()
        end)
        role:SetScript("OnEnter", function(self)
            UI.Tooltip(self, B.TankOnly(c.buff.id) and L.CD_BUFFS_ROLE_TANK or L.CD_BUFFS_ROLE_ALL, { L.CD_BUFFS_ROLE_TIP })
        end)
        role:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.role = role
        c:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                if self.buff.custom then GameTooltip:Hide(); B.RemoveCustom(self.buff.id); board.Refresh() end
                return
            end
            B.SetWanted(self.buff.id, not B.Wanted(self.buff.id))
            board.Refresh()
        end)
        c:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(Theme.Color("accent"))
            local b = self.buff
            local lines = { b.enemy and L.CD_BUFFS_ENEMY_TIP or b.custom and L.CD_BUFFS_OWN_TIP
                or b.onSelf and L.CD_BUFFS_SELF_TIP or L.CD_BUFFS_TARGET_TIP, L.CD_BUFFS_CLICK }
            if b.custom then lines[#lines + 1] = L.CD_BUFFS_REMOVE_TIP end
            UI.Tooltip(self, B.Name(b.id) .. "  " .. Theme.HexColor("muted", "#" .. b.id), lines)
        end)
        c:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")); GameTooltip:Hide() end)
        return c
    end

    function board.Refresh()
        local byCat = {}
        for _, b in ipairs(B.List()) do
            local cat = b.custom and "own" or b.cat or Spells.byId[b.id].cat
            byCat[cat] = byCat[cat] or {}
            table.insert(byCat[cat], b)
        end
        local width = math.max(200, (body:GetWidth() or 0) > 0 and body:GetWidth() or (area:GetWidth() or 600))
        local perRow = math.max(1, math.floor((width + 12) / (190 + 12)))
        local colW = (width - (perRow - 1) * 12) / perRow
        local n, h, y, col, bandH = 0, 0, 0, 0, 0
        for _, g in ipairs(BUFF_GROUPS) do
            local list = byCat[g[1]]
            if not list and g[1] == "own" then list = {} end
            if list then
                if col >= perRow then col = 0; y = y + bandH + 14; bandH = 0 end
                h = h + 1
                local head = board.heads[h] or UI.Text(body, 11, "gold")
                board.heads[h] = head
                head:ClearAllPoints()
                head:SetPoint("TOPLEFT", col * (colW + 12), -y)
                head:SetText(L[g[2]]:upper())
                head:Show()
                local cy = 20
                for _, b in ipairs(list) do
                    n = n + 1
                    local c = board.cards[n] or newCard()
                    board.cards[n] = c
                    c.buff = b
                    local spell = Spells.byId[b.id]
                    local on = B.Wanted(b.id)
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", col * (colW + 12), -(y + cy))
                    c:SetWidth(colW)
                    c.icon:SetTexture(B.Icon(b.id))
                    c.icon:SetDesaturated(not on)
                    c.icon:SetAlpha(on and 1 or 0.5)
                    local extra = ""
                    if spell and not b.custom and spell.class then extra = ("|c%s%s|r"):format(ns.ClassHex(spell.class), className(spell.class)) end
                    c.name:SetText(on and (B.Name(b.id) .. "  " .. extra)
                        or Theme.HexColor("muted", B.Name(b.id) .. "  (" .. L.CD_HIDDEN .. ")"))
                    c:SetBackdropColor(Theme.SkinColor(nil, "panel"))
                    c:SetBackdropBorderColor(Theme.Color("borderDim"))
                    -- tanks only / everybody (AoE taunts sit on the enemies: no choice)
                    -- (a group aura is shown on its caster: no choice either)
                    c.role:SetShown(not b.enemy and not (B.GROUP_AURA and B.GROUP_AURA[b.id]))
                    local tankOnly = B.TankOnly(b.id)
                    local rr, rg, rb = Theme.Color(tankOnly and "accent" or "muted")
                    c.role:SetBackdropColor(rr, rg, rb, tankOnly and 0.16 or 0.06)
                    c.role:SetBackdropBorderColor(rr, rg, rb, tankOnly and 0.55 or 0.25)
                    c.role.text:SetText(tankOnly and L.CD_BUFFS_ROLE_TANK_SHORT or L.CD_BUFFS_ROLE_ALL_SHORT)
                    c.role.text:SetTextColor(rr, rg, rb)
                    c.role.icon:SetVertexColor(rr, rg, rb)
                    c.name:SetPoint("RIGHT", b.enemy and -8 or -70, 0)
                    c:Show()
                    cy = cy + 34
                end
                if g[1] == "own" and #list == 0 then
                    board.ownEmpty = board.ownEmpty or UI.Text(body, 11, "muted")
                    board.ownEmpty:ClearAllPoints()
                    board.ownEmpty:SetPoint("TOPLEFT", col * (colW + 12), -(y + cy))
                    board.ownEmpty:SetWidth(colW)
                    board.ownEmpty:SetText(L.CD_BUFFS_OWN_EMPTY)
                    board.ownEmpty:Show()
                    cy = cy + 34
                elseif board.ownEmpty and g[1] == "own" then
                    board.ownEmpty:Hide()
                end
                bandH = math.max(bandH, cy)
                col = col + 1
            end
        end
        for k = n + 1, #board.cards do board.cards[k]:Hide() end
        for k = h + 1, #board.heads do board.heads[k]:Hide() end
        body:SetHeight(y + bandH + 10)
        if scroll.UpdateBar then scroll.UpdateBar() end
    end
    body:SetScript("OnSizeChanged", function() if board:IsShown() then board.Refresh() end end)
    board:Hide()
    return board
end


-- Right panel for the active buffs: add spells – type to search, Enter adds
-- a spell ID or name; a click on a listed spell adds it
local function buildBuffAddPane(parent, page)
    local B = ns.CooldownBuffs
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local search = UI.EditBox(pane, 200, 26, L.CD_BUFFS_ADD)
    search:SetPoint("TOPLEFT", 0, 0)
    search:SetPoint("TOPRIGHT", -8, 0)
    local hint = UI.Text(pane, 11, "muted")
    hint:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 2, -6)
    hint:SetPoint("RIGHT", -8, 0)
    hint:SetText(L.CD_BUFFS_ADD_HINT)
    local area = CreateFrame("Frame", nil, pane)
    area:SetPoint("TOPLEFT", 0, -56)
    area:SetPoint("BOTTOMRIGHT")
    local scroll, body = UI.ScrollArea(area)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    pane.rows = {}

    local function added(id)
        search:SetText("")
        ns.Print(L.CD_BUFFS_ADDED:format(B.Name(id)))
        if page.buffsBoard then page.buffsBoard.Refresh() end
        pane.Refresh()
    end
    search.onEnter = function(self)
        local text = self:GetText() or ""
        local id, why = B.AddCustom(text)
        if not id and why == "unknown" and pane.first then id, why = B.AddCustom(tostring(pane.first)) end
        if not id then ns.Print(why == "exists" and L.CD_BUFFS_EXISTS or L.CD_BUFFS_UNKNOWN); return end
        added(id)
    end
    search.onChange = function() pane.Refresh() end

    local function newRow()
        local r = CreateFrame("Button", nil, body, "BackdropTemplate")
        r:SetHeight(28)
        r:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 6, 0)
        ns.Theme.Crop(r.icon)
        r.name = UI.Text(r, 12, "text")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetPoint("RIGHT", -26, 0)
        r.name:SetWordWrap(false)
        r.plus = UI.Text(r, 16, "accent", "CENTER")
        r.plus:SetPoint("RIGHT", -8, 0)
        r.plus:SetText("+")
        r:SetScript("OnClick", function(self)
            local id = B.AddCustom(tostring(self.spellId))
            if id then added(id) end
        end)
        r:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(Theme.Color("accent")) end)
        r:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")) end)
        return r
    end

    function pane.Refresh()
        local q = (search:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local list = {}
        for _, spell in ipairs(Spells.list) do
            if not B.byId[spell.id] then
                local name = Spells.Name(spell) or ""
                if q == "" or name:lower():find(q, 1, true) or tostring(spell.id) == q
                    or className(spell.class):lower():find(q, 1, true) then
                    list[#list + 1] = spell
                end
            end
        end
        table.sort(list, function(a, b)
            if a.class ~= b.class then return className(a.class) < className(b.class) end
            return (Spells.Name(a) or "") < (Spells.Name(b) or "")
        end)
        pane.first = list[1] and list[1].id
        local width = math.max(200, (body:GetWidth() or 0) > 0 and body:GetWidth() or PANEL_W - 8)
        for i, spell in ipairs(list) do
            local r = pane.rows[i] or newRow()
            pane.rows[i] = r
            r.spellId = spell.id
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * 31)
            r:SetWidth(width)
            r.icon:SetTexture(Spells.Icon(spell))
            r.name:SetText(Spells.Name(spell) .. "  " .. ("|c%s%s|r"):format(ns.ClassHex(spell.class), className(spell.class)))
            r:SetBackdropColor(Theme.SkinColor(nil, "panel"))
            r:SetBackdropBorderColor(Theme.Color("borderDim"))
            r:Show()
        end
        for i = #list + 1, #pane.rows do pane.rows[i]:Hide() end
        body:SetHeight(#list * 31 + 8)
        if scroll.UpdateBar then scroll.UpdateBar() end
    end
    return pane
end

---------------------------------------------------------------------------
-- Spell settings (right panel): which displays, cooldown, label, roles
---------------------------------------------------------------------------
local function buildSpellPane(parent, page)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    local function current() return state.spell and Spells.byId[state.spell] end
    local function get(field) return function() local s = current(); return s and Spells.Config(s)[field] end end
    local function set(field) return function(v) local s = current(); if s then Spells.Set(s, field, v) end end end

    local head = CreateFrame("Frame", nil, pane)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT", -8, 0)
    head:SetHeight(52)
    local hbg = UI.Fill(head, "panel")
    hbg:SetAllPoints()
    local hbar = UI.Fill(head, "accent", "ARTWORK")
    hbar:SetPoint("TOPLEFT"); hbar:SetPoint("BOTTOMLEFT"); hbar:SetWidth(2)
    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(34, 34)
    icon:SetPoint("LEFT", 12, 0)
    ns.Theme.Crop(icon)
    local title = UI.Text(head, 14, "text")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    title:SetPoint("TOPRIGHT", -10, -9)
    local sub = UI.Text(head, 11, "muted")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

    local holder = CreateFrame("Frame", nil, pane)
    holder:SetPoint("TOPLEFT", 0, -60)
    holder:SetPoint("BOTTOMRIGHT")
    local form = UI.Form(holder)
    form.noIndex = true
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    -- one switch per display: a spell can show in several at once
    local place = form:Section(L.CD_PLACEMENT)
    local placeRows = {}
    for i = 1, 10 do
        local function key() local it = displayItems()[i]; return it and it.value end
        local _, row = place:Toggle("", function()
            local s, k = current(), key()
            return s and k and Spells.Place(s, k) ~= nil or false
        end, function(v)
            local s, k = current(), key()
            if not (s and k) then return end
            if v then Spells.AddTo(s, k) else Spells.SetPlace(s, k, nil); relayout() end
            page.RefreshBoard()
        end, { col = 0, show = function() return key() ~= nil end })
        placeRows[i] = row
    end
    local cdSec = form:Section(L.CD_COOLDOWN)
    cdSec:Edit(L.CD_COOLDOWN_SHORT, function() return tostring(get("cd")() or "") end, function(v)
        local s, n = current(), tonumber(v)
        if s and n and n > 0 then Spells.Set(s, "cd", n ~= s.cd and n or nil) end
    end, { col = 0, tip = L.CD_COOLDOWN_SECONDS, width = 110 })
    cdSec:Info(L.CD_TALENT_CD, function()
        local s = current()
        local t = s and Spells.TALENTS[s.id]
        if not t then return Theme.HexColor("muted", L.CD_TALENT_NONE) end
        local ranks = {}
        for i = 2, #t do ranks[#ranks + 1] = ns.Duration(t[i]) end
        return ("%s: %s"):format(t[1], table.concat(ranks, " / "))
    end, { col = 0, labelWidth = 90, tipFn = function() return L.CD_TALENT_CD_TIP end })
    local look = form:Section(L.CD_SPELL_LOOK)
    look:Edit(L.CD_SPELL_LABEL, get("label"), function(v) set("label")(v ~= "" and v or nil) end,
        { col = 0, placeholder = L.CD_SPELL_LABEL_PH, tip = L.CD_SPELL_LABEL_TIP })
    look:Toggle(L.CD_SPELL_OWN_COLOR, function() return get("color")() ~= nil end, function(v)
        set("color")(v and { 1, 0.56, 0.2, 1 } or nil)
    end, { col = 0 })
    look:Color(L.CD_SPELL_COLOR, function() local c = get("color")() or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4], c.m end,
        function(r, g, b, a, m) set("color")(UI.ColorTable(r, g, b, a or 1, m)) end, { col = 0, alpha = true, show = function() return get("color")() ~= nil end })
    local who = form:Section(L.CD_WHO, { collapsed = true })
    who:Toggle(L.ROLE_TANK, get("tank"), set("tank"), { col = 0 })
    who:Toggle(L.ROLE_HEALER, get("healer"), set("healer"), { col = 0 })
    who:Toggle(L.ROLE_DAMAGE, get("damage"), set("damage"), { col = 0 })
    who:Edit(L.CD_PLAYER_FILTER_SHORT, get("filter"), function(v) set("filter")(v ~= "" and v or nil) end,
        { col = 0, placeholder = L.LC_NAMES_PLACEHOLDER, tip = L.CD_PLAYER_FILTER })
    local actions = form:Section(L.CD_ACTIONS)
    actions:Buttons({
        { L.CD_RESET_SPELL, function() local s = current(); if s then Spells.Reset(s); pane.Refresh() end end, width = 150, icon = "rotate-ccw" },
        { L.CD_DELETE_SPELL, function()
            local s = current()
            if s and s.custom then Spells.RemoveCustom(s.id); state.spell = nil; page.ShowPanel("display") end
        end, width = 150, icon = "x", show = function() local s = current(); return s and s.custom end },
    })

    function pane.Refresh()
        local s = current()
        if not s then return end
        icon:SetTexture(Spells.Icon(s))
        title:SetText(Spells.Name(s))
        sub:SetText(("ID %d · %s%s"):format(s.id, className(s.class), s.custom and ("  " .. L.CD_CUSTOM) or ""))
        local items = displayItems()
        for i, row in ipairs(placeRows) do
            if items[i] then row.label:SetText(L.CD_SHOW_IN:format(items[i].text)); row.labelText = row.label:GetText() end
        end
        form:Refresh()
    end
    return pane
end

---------------------------------------------------------------------------
-- Board: the display's spells in columns (left), the spells to add (right panel)
---------------------------------------------------------------------------
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID", "ALL" }
local CARD_H, GAP, COL_MIN, COL_GAP, HEAD_H = 28, 3, 150, 10, 26

local function spellsIn(key)
    local cols = {}
    for _, spell in ipairs(Spells.list) do
        local col, row, hidden = Spells.Place(spell, key)
        if col then
            cols[col] = cols[col] or {}
            table.insert(cols[col], { spell = spell, row = row, hidden = hidden })
        end
    end
    for _, list in pairs(cols) do
        table.sort(list, function(a, b)
            if a.row ~= b.row then return a.row < b.row end
            return a.spell.order < b.spell.order
        end)
    end
    return cols
end

local function renumber(list, col)
    for k, e in ipairs(list) do Spells.SetPlace(e.spell, state.display, col, k) end
end

-- puts a spell into column `col` at position `index` of the current display
local function insert(spell, col, index)
    local cols = spellsIn(state.display)
    for c, list in pairs(cols) do
        for k = #list, 1, -1 do
            if list[k].spell == spell then
                table.remove(list, k)
                if c == col and k < (index or 0) then index = index - 1 end
            end
        end
    end
    cols[col] = cols[col] or {}
    index = math.max(1, math.min(#cols[col] + 1, index or (#cols[col] + 1)))
    table.insert(cols[col], index, { spell = spell })
    for c, list in pairs(cols) do renumber(list, c) end
    relayout()
end

-- the header of a column: its own name (board only, for the overview), else
-- the class when all its spells are of one class
local function columnTitle(list, col, narrow, names)
    local own = names and names[col]
    if type(own) == "string" and own ~= "" then return own end
    local class
    for _, e in ipairs(list or {}) do
        if class == nil then class = e.spell.class elseif class ~= e.spell.class then class = false end
    end
    if class and class ~= "ALL" then return ("|c%s%s|r"):format(ns.ClassHex(class), className(class)) end
    return narrow and ("#" .. col) or (L.CD_COLUMN .. " " .. col)
end

local function buildBoard(parent, page)
    local board = CreateFrame("Frame", nil, parent)
    board:SetAllPoints()
    local selected   -- spell id (shown in the right panel)
    local poolFilter = { search = "", class = "all", cat = "all" }

    local info = UI.Text(board, 11, "muted")
    UI.FullTextOnHover(info)
    info:SetPoint("TOPLEFT", 2, -4)
    info:SetPoint("RIGHT", -150, 0)
    info:SetWordWrap(false)
    local addBtn = UI.Button(board, L.CD_ADD_SPELLS, 140, 24, function() page.ShowPanel("add") end, "sparkles")
    addBtn:SetPoint("TOPRIGHT", -8, 0)
    addBtn.tip = { L.CD_ADD_SPELLS_TIP }

    local colArea = CreateFrame("Frame", nil, board)
    colArea:SetPoint("TOPLEFT", 0, -32)
    colArea:SetPoint("BOTTOMRIGHT")
    local colScroll, colBody = UI.ScrollArea(colArea)
    colScroll:SetPoint("TOPLEFT")
    colScroll:SetPoint("BOTTOMRIGHT", -8, 0)

    local empty = UI.Text(colBody, 12, "muted", "CENTER")
    empty:SetPoint("TOP", 0, -60)
    empty:SetWidth(360)
    empty:SetWordWrap(true)
    empty:SetText(L.CD_BOARD_EMPTY)

    ---------------------------------------------------------------------
    -- add pane (right panel): every spell not in this display
    ---------------------------------------------------------------------
    local pool = CreateFrame("Frame", nil, page.panelBody)
    pool:SetAllPoints()
    pool:Hide()
    local poolSearch = UI.EditBox(pool, PANEL_W - 20, 26, L.CD_SEARCH_SPELL)
    poolSearch:SetPoint("TOPLEFT", 0, 0)
    poolSearch.onChange = function(_, text) poolFilter.search = (text or ""):lower(); board.RefreshPool() end
    local classDrop = UI.Dropdown(pool, (PANEL_W - 26) / 2, function()
        local items = { { value = "all", text = L.CD_ALL_CLASSES } }
        for _, c in ipairs(CLASS_ORDER) do
            items[#items + 1] = { value = c, text = c == "ALL" and L.CD_ANY_CLASS or ("|c%s%s|r"):format(ns.ClassHex(c), className(c)) }
        end
        return items
    end, function() return poolFilter.class end, function(v) poolFilter.class = v; board.RefreshPool() end)
    classDrop:SetPoint("TOPLEFT", poolSearch, "BOTTOMLEFT", 0, -6)
    local catDrop = UI.Dropdown(pool, (PANEL_W - 26) / 2, function()
        local items = { { value = "all", text = L.CD_ALL_CATEGORIES } }
        for _, c in ipairs(Spells.CATEGORIES) do items[#items + 1] = { value = c, text = L["CD_CAT_" .. c] } end
        items[#items + 1] = { value = "custom", text = L.CD_CUSTOM }
        return items
    end, function() return poolFilter.cat end, function(v) poolFilter.cat = v; board.RefreshPool() end)
    catDrop:SetPoint("LEFT", classDrop, "RIGHT", 6, 0)
    local onlyFree = UI.Check(pool, L.CD_ONLY_UNUSED, function() return poolFilter.unused end,
        function(v) poolFilter.unused = v; board.RefreshPool() end, L.CD_ONLY_UNUSED_TIP)
    onlyFree:SetPoint("TOPLEFT", classDrop, "BOTTOMLEFT", 0, -8)
    local poolTitle = UI.Text(pool, 11, "muted")
    poolTitle:SetPoint("TOPLEFT", onlyFree, "BOTTOMLEFT", 0, -8)
    local poolArea = CreateFrame("Frame", nil, pool)
    poolArea:SetPoint("TOPLEFT", 0, -126)
    poolArea:SetPoint("BOTTOMRIGHT", -8, 0)
    local poolScroll, poolBody = UI.ScrollArea(poolArea)
    poolScroll:SetPoint("TOPLEFT")
    poolScroll:SetPoint("BOTTOMRIGHT")
    board.pool = pool

    local function addSpell(spell)
        local col
        local sel = selected and Spells.byId[selected]
        if not spell.defaults.places[state.display] and state.display ~= "party" and sel then col = Spells.Place(sel, state.display) end
        Spells.AddTo(spell, state.display, col)
        relayout()
        board.Refresh()
    end
    board.AddSpell = addSpell

    -- Enter: a spell ID is added (also one that is not in the list yet), otherwise the first spell found
    poolSearch.onEnter = function(self)
        local text = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local id = tonumber(text)
        local spell
        if id then
            spell = Spells.byId[id]
            if not spell then
                local ok, why = Spells.AddCustom(id)
                if not ok then ns.Print(why == "exists" and L.CD_SPELL_EXISTS or L.CD_SPELL_UNKNOWN); return end
                spell = Spells.byId[id]
            end
        else
            spell = board.firstPool
        end
        if not spell then return end
        self:SetText("")
        poolFilter.search = ""
        if not Spells.Place(spell, state.display) then addSpell(spell) else board.Refresh() end
    end
    function board.SetSearch(text) if poolSearch:GetText() ~= (text or "") then poolSearch:SetText(text or "") end end

    local function removeSpell(spell)
        Spells.SetPlace(spell, state.display, nil)
        if selected == spell.id then selected = nil; page.ShowPanel("display") end
        relayout()
        board.Refresh()
    end

    -- takes a whole column out: its spells leave the display, later columns move one to the left
    local function removeColumn(col)
        local d = Bars().Display(state.display)
        if not d then return end
        local cols = spellsIn(state.display)
        for _, e in ipairs(cols[col] or {}) do
            Spells.SetPlace(e.spell, state.display, nil)
            if selected == e.spell.id then selected = nil; page.ShowPanel("display") end
        end
        local maxCol = 0
        for c in pairs(cols) do maxCol = math.max(maxCol, c) end
        for c = col + 1, maxCol do
            if cols[c] then renumber(cols[c], c - 1) end
        end
        -- own column names move with their columns
        if d.colNames then
            local names = {}
            for c, n in pairs(d.colNames) do
                if c < col then names[c] = n elseif c > col then names[c - 1] = n end
            end
            d.colNames = next(names) and names or nil
        end
        d.boardCols = math.max(1, (d.boardCols or 1) - 1)
        relayout()
        board.Refresh()
    end

    local function openSpell(spell)
        selected = spell.id
        state.spell = spell.id
        page.ShowPanel("spell")
        board.Refresh()
    end
    function board.Deselect() selected = nil end

    ---------------------------------------------------------------------
    -- drag & drop
    ---------------------------------------------------------------------
    local ghost = UI.Panel(UIParent, "panel", "accent")
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetSize(200, CARD_H)
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost.icon:SetSize(20, 20); ghost.icon:SetPoint("LEFT", 6, 0); ns.Theme.Crop(ghost.icon)
    ghost.text = UI.Text(ghost, 12, "text"); ghost.text:SetPoint("LEFT", ghost.icon, "RIGHT", 6, 0)
    ghost:Hide()
    local marker = UI.Fill(colBody, "accent", "OVERLAY")
    marker:SetHeight(2)
    marker:Hide()
    local dragging, layout

    local function cursor()
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        return x / scale, y / scale
    end

    -- column and insert position under the cursor, or nil
    -- (columns wrap into several bands; each slot knows its spot)
    local function dropTarget()
        if not layout or not colArea:IsMouseOver() then return nil end
        local cx, cy = cursor()
        local left, top = colBody:GetLeft(), colBody:GetTop()
        if not left or not top then return nil end
        local scale = colBody:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local x, y = cx / scale - left, top - cy / scale
        for _, s in ipairs(layout.slots) do
            if x >= s.x - COL_GAP / 2 and x < s.x + layout.colW + COL_GAP / 2 and y >= s.y and y < s.y + s.h then
                local list = layout.cols[s.col] or {}
                local index = math.floor((y - s.y - HEAD_H + CARD_H / 2) / (CARD_H + GAP)) + 1
                return s.col, math.max(1, math.min(#list + 1, index)), s
            end
        end
        return nil
    end

    local function startDrag(c)
        if not c.entry then return end
        dragging = c.entry.spell
        ghost.icon:SetTexture(Spells.Icon(dragging))
        ghost.text:SetText(Spells.Name(dragging))
        ghost:SetWidth(math.max(160, (ghost.text:GetStringWidth() or 100) + 44))
        ghost:Show()
        ns.OnUpdate(ghost, "Page.lua:1033", function(self)
            local x, y = cursor()
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x + 12, y - 4)
            local col, index, s = dropTarget()
            if col then
                marker:ClearAllPoints()
                marker:SetPoint("TOPLEFT", colBody, "TOPLEFT", s.x, -(s.y + HEAD_H + (index - 1) * (CARD_H + GAP)) + 2)
                marker:SetWidth(layout.colW)
                marker:Show()
            else
                marker:Hide()
            end
        end)
        c:SetAlpha(0.4)
    end

    local function stopDrag(c)
        if not dragging then return end
        local spell = dragging
        dragging = nil
        ns.OnUpdate(ghost, "Page.lua:1054", nil)
        ghost:Hide()
        marker:Hide()
        c:SetAlpha(1)
        local col, index = dropTarget()
        if col then
            insert(spell, col, index)
            board.Refresh()
        elseif pool:IsShown() and pool:IsMouseOver() and Spells.Place(spell, state.display) then
            removeSpell(spell)
        else
            board.Refresh()
        end
    end

    ---------------------------------------------------------------------
    -- cards: icon + name always; hover shows "x" (column) or "+" (list)
    ---------------------------------------------------------------------
    local function newCard(cardParent)
        local c = CreateFrame("Button", nil, cardParent, "BackdropTemplate")
        c:SetHeight(CARD_H)
        c:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
        c:RegisterForDrag("LeftButton")
        c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        c.stripe = c:CreateTexture(nil, "ARTWORK"); c.stripe:SetTexture(Theme.WHITE)
        c.stripe:SetPoint("TOPLEFT", 1, -1); c.stripe:SetPoint("BOTTOMLEFT", 1, 1); c.stripe:SetWidth(3)
        c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(20, 20); c.icon:SetPoint("LEFT", 8, 0)
        ns.Theme.Crop(c.icon)
        c.remove = UI.IconButton(c, "x", 18, function(self)
            local card = self:GetParent()
            if card.entry then GameTooltip:Hide(); removeSpell(card.entry.spell) end
        end, true)
        c.remove:SetPoint("RIGHT", -4, 0)
        c.remove.tip = L.CD_REMOVE_FROM
        c.remove:Hide()
        c.plus = UI.Text(c, 16, "accent", "CENTER")
        c.plus:SetPoint("RIGHT", -8, 0)
        c.plus:SetText("+")
        c.plus:Hide()
        c.name = UI.Text(c, 12, "text")
        c.name:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
        c.name:SetPoint("RIGHT", -26, 0)
        c.name:SetWordWrap(false)
        -- list: a click adds; column: a click opens the spell's settings on the right
        c:SetScript("OnClick", function(self)
            if not self.entry then return end
            if self.inPool then addSpell(self.entry.spell) else openSpell(self.entry.spell) end
        end)
        -- column: double-click hides the spell on screen (it stays here, greyed out)
        c:SetScript("OnDoubleClick", function(self)
            if not self.entry or self.inPool then return end
            local _, _, hidden = Spells.Place(self.entry.spell, state.display)
            Spells.SetHidden(self.entry.spell, state.display, not hidden)
            relayout()
            board.Refresh()
        end)
        c:SetScript("OnDragStart", startDrag)
        c:SetScript("OnDragStop", stopDrag)
        local function hover(self, on)
            if self.inPool then self.plus:SetShown(on) else self.remove:SetShown(on) end
        end
        c:SetScript("OnEnter", function(self)
            if not self.entry or dragging then return end
            hover(self, true)
            ns.TipOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetSpellByID, GameTooltip, self.entry.spell.id)
            GameTooltip:AddLine(self.inPool and L.CD_DRAG_ADD or L.CD_DRAG_MOVE, 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function(self)
            if not self:IsMouseOver() then hover(self, false) end
            GameTooltip:Hide()
        end)
        c.remove:HookScript("OnLeave", function(self)
            local card = self:GetParent()
            if not card:IsMouseOver() then hover(card, false) end
        end)
        return c
    end

    local colCards, poolCards, heads, classHeads = {}, {}, {}, {}

    local function place(c, entry, x, y, w, inPool)
        c.entry, c.inPool = entry, inPool
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", c:GetParent(), "TOPLEFT", x, -y)
        c:SetWidth(w)
        c.remove:Hide(); c.plus:Hide()
        local sel = not inPool and entry.spell.id == selected
        c:SetBackdropColor(Theme.Color(sel and "accentDim" or "panel"))
        c:SetBackdropBorderColor(Theme.Color(sel and "accent" or "panel"))
        local r, g, b = ns.ClassColor(entry.spell.class ~= "ALL" and entry.spell.class or nil)
        c.stripe:SetVertexColor(r, g, b, 1)
        c.icon:SetTexture(Spells.Icon(entry.spell))
        local label = Spells.Name(entry.spell)
        local o = Spells.Config(entry.spell)
        if o.label then label = o.label .. Theme.HexColor("muted", "  " .. label) end
        local hidden = not inPool and entry.hidden
        if hidden then label = Theme.HexColor("muted", Spells.Name(entry.spell) .. "  (" .. L.CD_HIDDEN .. ")") end
        c.name:SetText(label)
        c.icon:SetDesaturated(hidden or false)
        c.icon:SetAlpha(hidden and 0.5 or 1)
        c.stripe:SetAlpha(hidden and 0.35 or 1)
        c:SetAlpha(1)
        c:Show()
    end

    local function header(store, hParent, i, h, role)
        if store[i] then return store[i] end
        local f = CreateFrame("Frame", nil, hParent)
        f:SetHeight(h or 22)
        f.text = UI.Text(f, 12, role or "gold")
        f.text:SetPoint("LEFT", 2, 0)
        f.line = UI.Divider(f)
        f.line:SetPoint("BOTTOMLEFT"); f.line:SetPoint("BOTTOMRIGHT")
        store[i] = f
        return f
    end

    local function poolMatches(spell)
        if poolFilter.class ~= "all" and spell.class ~= poolFilter.class then return false end
        if poolFilter.cat ~= "all" and spell.cat ~= poolFilter.cat then return false end
        if poolFilter.unused and #Spells.Displays(spell) > 0 then return false end
        if poolFilter.search ~= "" and not (Spells.Name(spell) or ""):lower():find(poolFilter.search, 1, true)
            and tostring(spell.id) ~= poolFilter.search then return false end
        return true
    end

    function board.RefreshPool()
        classDrop:Refresh(); catDrop:Refresh(); onlyFree:Refresh()
        local groups, total = {}, 0
        for _, spell in ipairs(Spells.list) do
            if not Spells.Place(spell, state.display) and poolMatches(spell) then
                groups[spell.class] = groups[spell.class] or {}
                table.insert(groups[spell.class], { spell = spell })
                total = total + 1
            end
        end
        local d = Bars().Display(state.display)
        poolTitle:SetText(L.CD_NOT_IN:format(d and d.name or "") .. Theme.HexColor("muted", "  " .. total))
        local y, m, hn = 0, 0, 0
        board.firstPool = nil
        local pw = poolBody:GetWidth() or (PANEL_W - 20)
        if pw < 50 then pw = PANEL_W - 20 end
        for _, h in ipairs(classHeads) do h:Hide() end
        for _, class in ipairs(CLASS_ORDER) do
            local list = groups[class]
            if list then
                hn = hn + 1
                local h = header(classHeads, poolBody, hn, 22, "text")
                h:ClearAllPoints(); h:SetPoint("TOPLEFT", poolBody, "TOPLEFT", 0, -y); h:SetWidth(pw)
                local label = class == "ALL" and L.CD_ANY_CLASS or ("|c%s%s|r"):format(ns.ClassHex(class), className(class))
                h.text:SetText(label .. Theme.HexColor("muted", "  " .. #list))
                h:Show()
                y = y + 26
                table.sort(list, function(a, b) return a.spell.order < b.spell.order end)
                board.firstPool = board.firstPool or list[1].spell
                for _, entry in ipairs(list) do
                    m = m + 1
                    poolCards[m] = poolCards[m] or newCard(poolBody)
                    place(poolCards[m], entry, 0, y, pw, true)
                    y = y + CARD_H + GAP
                end
                y = y + 6
            end
        end
        for k = m + 1, #poolCards do poolCards[k]:Hide() end
        poolBody:SetHeight(y + 10)
        poolScroll.UpdateBar()
    end

    -- columns wrap into bands under each other so every card keeps its name
    function board.Refresh()
        local d = Bars().Display(state.display)
        if not d then return end
        local cols = spellsIn(state.display)
        local maxCol, count = 0, 0
        for col, list in pairs(cols) do maxCol = math.max(maxCol, col); count = count + #list end
        local nCols = math.min(12, math.max(maxCol, d.boardCols or 1, 1))
        d.boardCols = nCols
        info:SetText(L.CD_BOARD_INFO:format(count))
        local width = colBody:GetWidth() or 600
        if width < 100 then width = 600 end
        local perBand = math.max(1, math.floor((width + COL_GAP) / (COL_MIN + COL_GAP)))
        -- the "+" for a new column takes a slot in the last band
        local slotsTotal = nCols + (nCols < 12 and 1 or 0)
        perBand = math.min(perBand, slotsTotal)
        local colW = math.floor((width - (perBand - 1) * COL_GAP) / perBand)
        layout = { cols = cols, colW = colW, slots = {} }

        local n, y = 0, 0
        for _, h in ipairs(heads) do h:Hide() end
        local band = 0
        while band * perBand < slotsTotal do
            local first = band * perBand + 1
            local last = math.min(slotsTotal, first + perBand - 1)
            local tallest = 1
            for col = first, math.min(last, nCols) do tallest = math.max(tallest, #(cols[col] or {}) + 1) end
            local bandH = HEAD_H + tallest * (CARD_H + GAP)
            for col = first, last do
                local x = (col - first) * (colW + COL_GAP)
                if col <= nCols then
                    layout.slots[#layout.slots + 1] = { col = col, x = x, y = y, h = bandH }
                    local h = header(heads, colBody, col, 22)
                    h:ClearAllPoints(); h:SetPoint("TOPLEFT", colBody, "TOPLEFT", x, -y); h:SetWidth(colW)
                    h.text:SetText(columnTitle(cols[col], col, false, d.colNames) .. Theme.HexColor("muted", "  " .. #(cols[col] or {})))
                    -- a click on the title renames the column (only here on the board)
                    if not h.edit then
                        h.hit = CreateFrame("Button", nil, h)
                        h.hit:SetPoint("TOPLEFT"); h.hit:SetPoint("BOTTOMRIGHT", -24, 0)
                        h.hit:SetScript("OnEnter", function(self) UI.Tooltip(self, L.CD_RENAME_COLUMN, { L.CD_RENAME_COLUMN_TIP }) end)
                        h.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
                        h.edit = UI.EditBox(h, 120, 20, L.CD_COLUMN_NAME_PH)
                        h.edit:SetPoint("LEFT", 0, 1); h.edit:SetPoint("RIGHT", -24, 1)
                        h.edit:SetMaxLetters(32)
                        h.edit:Hide()
                        h.edit:SetScript("OnEscapePressed", function(self) self.cancel = true; self:ClearFocus() end)
                        h.edit.onCommit = function(self)
                            if not self.cancel then
                                local dd = Bars().Display(state.display)
                                local text = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                                if dd then
                                    dd.colNames = dd.colNames or {}
                                    dd.colNames[self.col] = text ~= "" and text or nil
                                    if not next(dd.colNames) then dd.colNames = nil end
                                end
                            end
                            self.cancel = nil
                            self:Hide(); h.text:Show()
                            board.Refresh()
                        end
                    end
                    h.edit.col = col
                    h.hit:SetScript("OnClick", function()
                        GameTooltip:Hide()
                        h.text:Hide()
                        h.edit:SetText(d.colNames and d.colNames[col] or "")
                        h.edit:Show(); h.edit:SetFocus(); h.edit:HighlightText()
                    end)
                    if not h.close then
                        h.close = UI.IconButton(h, "x", 18, nil, true)
                        h.close.tip = L.CD_REMOVE_COLUMN
                        h.close:SetPoint("RIGHT", -2, 2)
                    end
                    -- every column can go (its spells leave the display, the columns right of it move left)
                    h.close:SetShown(nCols > 1 or (cols[col] and #cols[col] > 0))
                    h.close.tip = (cols[col] and #cols[col] > 0) and L.CD_REMOVE_COLUMN_FULL or L.CD_REMOVE_COLUMN
                    h.close:SetScript("OnClick", function() GameTooltip:Hide(); removeColumn(col) end)
                    h:Show()
                    local cy = y + HEAD_H
                    for _, entry in ipairs(cols[col] or {}) do
                        n = n + 1
                        colCards[n] = colCards[n] or newCard(colBody)
                        place(colCards[n], entry, x, cy, colW, false)
                        cy = cy + CARD_H + GAP
                    end
                else
                    -- "+": adds an empty column
                    if not board.addCol then
                        board.addCol = CreateFrame("Button", nil, colBody, "BackdropTemplate")
                        board.addCol:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
                        board.addCol.plus = UI.Text(board.addCol, 13, "accent", "CENTER")
                        board.addCol.plus:SetPoint("CENTER")
                        board.addCol.plus:SetText("+ " .. L.CD_ADD_COLUMN)
                        board.addCol:SetScript("OnEnter", function(self)
                            self:SetBackdropBorderColor(Theme.Color("accent"))
                            UI.Tooltip(self, L.CD_ADD_COLUMN, { L.CD_ADD_COLUMN_TIP })
                        end)
                        board.addCol:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme.Color("borderDim")); GameTooltip:Hide() end)
                    end
                    board.addCol:SetBackdropColor(Theme.SkinColor(nil, "rowAlt"))
                    board.addCol:SetBackdropBorderColor(Theme.Color("borderDim"))
                    board.addCol:ClearAllPoints()
                    board.addCol:SetPoint("TOPLEFT", colBody, "TOPLEFT", x, -(y + HEAD_H))
                    board.addCol:SetSize(colW, CARD_H * 2)
                    board.addCol:SetScript("OnClick", function() d.boardCols = math.min(12, nCols + 1); board.Refresh() end)
                end
            end
            y = y + bandH + 10
            band = band + 1
        end
        if board.addCol then board.addCol:SetShown(nCols < 12) end
        for k = n + 1, #colCards do colCards[k]:Hide() end
        empty:SetShown(count == 0)
        colBody:SetHeight(y + 10)
        colScroll.UpdateBar()
        if pool:IsShown() then board.RefreshPool() end
    end
    colBody:SetScript("OnSizeChanged", function() if board:IsShown() then board.Refresh() end end)
    return board
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
UI.AddPage("cooldowns", L.PAGE_COOLDOWNS, 50, function(content, page)
    -- as on the Quality of life page: one tab per display (plus the active buffs
    -- and the tracker settings), the display as a live preview below the tabs,
    -- then its board and its settings
    local GENERAL_KEY, NEW_KEY = "_general", "_new"
    local PREVIEW_H = 170
    local tabBar, tabSig, lastTab
    local function tabList()
        local t = {}
        for _, key in ipairs(Bars().Keys()) do t[#t + 1] = { key = key, title = Bars().Display(key).name or key } end
        -- (icons: a narrow window shows these tabs as their icon only)
        t[#t + 1] = { key = BUFFS_KEY, title = L.CD_BUFFS, icon = "shield" }
        t[#t + 1] = { key = REQ_KEY, title = L.CD_REQ_TAB, icon = "zap" }
        t[#t + 1] = { key = GENERAL_KEY, title = L.CD_TRACKER_SETTINGS, icon = "settings" }
        t[#t + 1] = { key = NEW_KEY, title = L.CD_ADD_DISPLAY, icon = "plus" }
        return t
    end
    local function signature()
        local parts = {}
        for _, t in ipairs(tabList()) do parts[#parts + 1] = t.key .. "=" .. t.title end
        return table.concat(parts, "|")
    end
    local function onTab(key)
        if key == NEW_KEY then
            -- a new display from a template; the tab row comes back to the one shown
            if tabBar and lastTab then tabBar:Select(lastTab) end
            showTemplates(function(t) state.display = Bars().AddDisplay(t); page.ShowPanel("display") end)
            return
        end
        lastTab = key
        if key == GENERAL_KEY then page.ShowPanel("general"); return end
        if state.display ~= key then state.display = key; state.spell = nil; page.board.Deselect() end
        page.ShowPanel(key == BUFFS_KEY and "buffs" or key == REQ_KEY and "requests" or "display")
    end
    function page.BuildTabs()
        local sig = signature()
        if tabBar and sig == tabSig then return end
        tabSig = sig
        if tabBar then tabBar:Hide() end
        tabBar = UI.SubTabs(content, tabList(), function(key) if page.panes then onTab(key) end end)
        tabBar:SetPoint("TOPLEFT")
        tabBar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ns.Window.SearchReserve(), 0)
        if tabBar.Fit then tabBar:Fit(math.max(200, (content:GetWidth() or 900) - ns.Window.SearchReserve())) end
        -- the line under the tabs runs on under the page search (as the window does for a page's own tabs)
        if tabBar.divider then
            tabBar.divider:ClearAllPoints()
            tabBar.divider:SetPoint("BOTTOMLEFT", tabBar, "BOTTOMLEFT")
            tabBar.divider:SetPoint("RIGHT", content, "RIGHT")
        end
        page.tabBar = tabBar
    end
    local function selectCurrentTab()
        local key = page.panelMode == "general" and GENERAL_KEY or state.display
        if tabBar and tabBar.current ~= key then
            lastTab = key
            local keep = page.panes
            page.panes = nil   -- (no onTab while only the row follows)
            tabBar:Select(key)
            page.panes = keep
        end
    end
    content:HookScript("OnSizeChanged", function()
        if tabBar and tabBar.Fit then tabBar:Fit(math.max(200, (content:GetWidth() or 900) - ns.Window.SearchReserve())) end
    end)

    -- the live preview: the shown display (or the active buffs) with its real look
    local live = UI.LivePreview(function(stage, now)
        -- another display (or the buffs) shown: measured anew – a fixed box keeps its
        -- biggest size, and a bigger earlier one left the bars tiny in its top corner
        local shown = isBuffs() and "buffs" or tostring(state.display)
        -- requests: measured anew per look too (the three differ in size)
        if isReq() then shown = "requests:" .. tostring(ns.CooldownRequests.Settings().style) .. ":" .. tostring(ns.CooldownRequests.Settings().scale) end
        local box = stage:GetParent()
        if box.shownKey ~= shown then box.shownKey = shown; box.maxW, box.maxH = nil, nil end
        if stage.reqPreview then stage.reqPreview:SetShown(isReq()) end
        if isReq() then
            if stage.cdPreview then for _, f in pairs(stage.cdPreview) do f:Hide() end end
            for _, b in ipairs(stage.buffIcons or {}) do b:Hide() end
            return ns.CooldownRequests.PaintPreview(stage, now)
        end
        if isBuffs() then
            if stage.cdPreview then for _, f in pairs(stage.cdPreview) do f:Hide() end end
            for _, b in ipairs(stage.buffIcons or {}) do b:SetShown(true) end
            return ns.CooldownBuffs.PaintPreview(stage, now)
        end
        for _, b in ipairs(stage.buffIcons or {}) do b:Hide() end
        return Bars().PaintPreview(stage, state.display, now)
    end, { fixed = true })
    live:SetParent(content)
    live:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
    live:SetPoint("TOPRIGHT", -8, -(ns.Window.CONTENT_Y))
    live:SetHeight(PREVIEW_H)
    live.title = UI.Text(live, 10, "muted", nil, nil, true)
    live.title:SetPoint("TOPLEFT", 10, -7)
    -- on / off of the shown display, next to the preview's title
    local onOff = UI.Toggle(live, function()
        if isBuffs() then return ns.CooldownBuffs.Settings().enabled end
        if isReq() then return ns.CooldownRequests.Settings().enabled end
        local d = Bars().Display(state.display); return d and d.enabled
    end, function(v)
        if isReq() then
            ns.CooldownRequests.Settings().enabled = v
            if not v then ns.CooldownRequests.HideRequests(); ns.CooldownRequests.HideMarkers() end
            page.RefreshTop()
            if page.panes and page.panes.requests then page.panes.requests.Refresh() end
            return
        end
        if isBuffs() then
            ns.CooldownBuffs.Settings().enabled = v
            ns.CooldownBuffs.Layout()
            page.RefreshTop()
            return
        end
        Bars().Display(state.display).enabled = v
        Bars().Layout()
        page.RefreshTop()
    end)
    onOff:SetPoint("LEFT", live.title, "RIGHT", 10, 0)
    onOff:SetFrameLevel(live:GetFrameLevel() + 5)
    onOff:SetScript("OnEnter", function(self) UI.Tooltip(self, L.CD_DISPLAY_ENABLED, { L.CD_DISPLAY_ENABLED_TIP }) end)
    onOff:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local onText = UI.Text(live, 11, "muted")
    onText:SetPoint("LEFT", onOff, "RIGHT", 6, 0)
    local actions = UI.PreviewActions(live, {
        { L.CD_PREVIEW_SHORT, function()
            -- requests: a sample request on screen (and the icon on your own frame)
            if isReq() then ns.CooldownRequests.Preview(); return end
            Cooldowns.SetPreview(not Cooldowns.IsPreview()); page.OnShow()
        end,
          icon = "eye", width = 130, tip = L.CD_PREVIEW_TIP },
        { L.QOL_PLACE, function() ns.Window.ToggleMovers() end, icon = "move", width = 150, tip = L.MOVE_ELEMENTS_TIP },
        -- another display's look onto the shown one
        { L.CD_COPY_LOOK, function(self)
            local items = {}
            for _, k in ipairs(Bars().Keys()) do
                if k ~= state.display then
                    local d = Bars().Display(k)
                    items[#items + 1] = { value = k, text = d and (L[d.name] or d.name) or k }
                end
            end
            UI.OpenMenu(self, items, function(v)
                if not Bars().CopyLook(v, state.display) then return end
                Bars().Layout()
                page.ShowPanel(page.panelMode)
                local d = Bars().Display(v)
                ns.Print(L.CD_COPY_LOOK_DONE:format(d and (L[d.name] or d.name) or v))
            end, 240)
        end, icon = "copy", width = 170, tip = L.CD_COPY_LOOK_TIP },
    })
    -- (PreviewActions builds them right to left: the last one is the leftmost, "Preview")
    local previewBtn = actions[#actions]
    local copyLookBtn = actions[1]
    local delBtn = UI.IconButton(live, "trash-2", 24, function()
        if Bars().RemoveDisplay(state.display) then state.display = "raid"; page.ShowPanel("display") else ns.Print(L.CD_CANNOT_REMOVE) end
    end, true)
    delBtn.tip = L.CD_REMOVE_DISPLAY
    delBtn:SetFrameLevel(live:GetFrameLevel() + 5)
    delBtn:SetPoint("RIGHT", previewBtn, "LEFT", -6, 0)
    -- design 3: the band look – title, switch, line and the buttons in a left
    -- column, the display on a dark field (narrow window: the old head row)
    live.OnBand = function(pad)
        live.title:ClearAllPoints()
        live.title:Show()
        delBtn:ClearAllPoints()
        if pad > 0 then
            live.title:SetPoint("TOPLEFT", 18, -16)
            delBtn:SetPoint("TOPRIGHT", live, "TOPLEFT", pad - 14, -10)
        else
            live.title:SetPoint("TOPLEFT", 10, -7)
            delBtn:SetPoint("RIGHT", previewBtn, "LEFT", -6, 0)
        end
    end
    UI.BandLook(live, L.LIVE_NOTE)
    live.note:ClearAllPoints()
    live.note:SetPoint("TOPLEFT", live.title, "BOTTOMLEFT", 0, -12)
    page.live = live

    -- right panel: header (title + back) and one of four panes
    local BODY_Y = -(ns.Window.CONTENT_Y + PREVIEW_H + 10)
    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPRIGHT", 0, BODY_Y)
    panel:SetPoint("BOTTOMRIGHT")
    panel:SetWidth(PANEL_W)
    local panelHead = CreateFrame("Frame", nil, panel)
    panelHead:SetPoint("TOPLEFT"); panelHead:SetPoint("TOPRIGHT")
    panelHead:SetHeight(28)
    local back = UI.Button(panelHead, "‹ " .. L.CD_BACK, 80, 24, function() page.ShowPanel("display") end)
    back:SetPoint("LEFT")
    local panelTitle = UI.Text(panelHead, 13, "gold")
    panelTitle:SetPoint("LEFT", 2, 0)
    panelTitle:SetPoint("RIGHT", -4, 0)
    panelTitle:SetWordWrap(false)
    local panelBody = CreateFrame("Frame", nil, panel)
    panelBody:SetPoint("TOPLEFT", 0, -36)
    panelBody:SetPoint("BOTTOMRIGHT")
    page.panelBody = panelBody

    -- left: the board
    local left = CreateFrame("Frame", nil, content)
    left:SetPoint("TOPLEFT", 0, BODY_Y)
    left:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", -16, 0)
    local divider = UI.Fill(content, "borderDim")
    ns.UI.Hair(divider, "v")
    divider:SetPoint("TOPLEFT", panel, "TOPLEFT", -8, 0)
    divider:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", -8, 0)

    page.board = buildBoard(left, page)
    page.buffsBoard = buildBuffsBoard(left, page)
    local panes = {
        display = buildDisplayForm(panelBody, page),
        spell = buildSpellPane(panelBody, page),
        general = buildGeneralForm(panelBody),
        buffs = buildBuffsPane(panelBody),
        buffadd = buildBuffAddPane(panelBody, page),
        requests = buildRequestsPane(panelBody),
        add = page.board.pool,
    }
    page.panes = panes

    -- a dot next to every display tab and Active buffs (green: on)
    function page.RefreshDots()
        if not tabBar then return end
        local all = cd().enabled ~= false
        local function dot(on) return UI.Glyph("dot", (all and on) and "good" or "muted", 10) end
        for _, key in ipairs(Bars().Keys()) do
            local d = Bars().Display(key)
            tabBar:SetNote(key, dot(d and d.enabled))
        end
        tabBar:SetNote(BUFFS_KEY, dot(ns.CooldownBuffs.Settings().enabled))
        tabBar:SetNote(REQ_KEY, UI.Glyph("dot", ns.CooldownRequests.Settings().enabled and "good" or "muted", 10))
    end
    function page.RefreshTop()
        page.BuildTabs()
        selectCurrentTab()
        page.RefreshDots()
        onOff:Refresh()
        local d = Bars().Display(state.display)
        local on = d and d.enabled
        if isBuffs() then on = ns.CooldownBuffs.Settings().enabled end
        if isReq() then on = ns.CooldownRequests.Settings().enabled end
        onText:SetText(on and L.CD_ON or Theme.HexColor("muted", L.CD_GROUP_OFF))
        delBtn:SetShown(not isBuffs() and not isReq() and not Bars().IsBuiltin(state.display))
        copyLookBtn:SetShown(not isBuffs() and not isReq())
        live.title:SetText(ns.Upper(L.QOL_LIVE .. "  ·  " .. (isBuffs() and L.CD_BUFFS or isReq() and L.CD_REQ_TAB or (d and d.name or ""))))
        previewBtn:SetText((not isReq() and Cooldowns.IsPreview()) and L.CD_PREVIEW_OFF or L.CD_PREVIEW_SHORT)
        -- the tracker settings: the whole width, no preview, no board;
        -- requests: the preview, then their settings over the whole width
        local general = page.panelMode == "general"
        local wide = general or page.panelMode == "requests"
        live:SetShown(not general)
        left:SetShown(not wide)
        divider:SetShown(not wide)
        panel:ClearAllPoints()
        if general then
            panel:SetPoint("TOPLEFT", 0, -(ns.Window.CONTENT_Y))
            panel:SetPoint("BOTTOMRIGHT")
        elseif wide then
            panel:SetPoint("TOPLEFT", 0, BODY_Y)
            panel:SetPoint("BOTTOMRIGHT")
        else
            panel:SetPoint("TOPRIGHT", 0, BODY_Y)
            panel:SetPoint("BOTTOMRIGHT")
            panel:SetWidth(PANEL_W)
        end
    end
    function page.RefreshBoard() page.board.Refresh() end

    page.panelMode = "display"
    function page.ShowPanel(mode)
        -- the active buffs have their own settings and their own left side
        if isBuffs() and mode == "add" then mode = "buffadd" end
        if isBuffs() and (mode == "display" or mode == "spell") then mode = "buffs" end
        if not isBuffs() and (mode == "buffs" or mode == "buffadd") then mode = "display" end
        -- requests: their own settings, no board
        if isReq() and mode ~= "general" then mode = "requests" end
        if not isReq() and mode == "requests" then mode = "display" end
        page.board:SetShown(not isBuffs() and not isReq())
        page.buffsBoard:SetShown(isBuffs())
        if isReq() then page.buffsBoard:Hide() end
        if mode == "spell" and not (state.spell and Spells.byId[state.spell]) then mode = "display" end
        if mode ~= "spell" then page.board.Deselect() end
        page.panelMode = mode
        for k, p in pairs(panes) do p:SetShown(k == mode) end
        local home = mode == "display" or mode == "buffs" or mode == "general" or mode == "requests"
        back:SetShown(not home)
        panelTitle:ClearAllPoints()
        panelTitle:SetPoint("LEFT", not home and back or panelHead, not home and "RIGHT" or "LEFT", not home and 10 or 2, 0)
        panelTitle:SetPoint("RIGHT", -4, 0)
        local d = Bars().Display(state.display)
        local name = d and d.name or ""
        if mode == "display" then panelTitle:SetText(L.CD_PANEL_DISPLAY:format(name))
        elseif mode == "spell" then panelTitle:SetText(L.CD_PANEL_SPELL)
        elseif mode == "add" then panelTitle:SetText(L.CD_PANEL_ADD:format(name))
        elseif mode == "buffs" then panelTitle:SetText(L.CD_BUFFS)
        elseif mode == "buffadd" then panelTitle:SetText(L.CD_BUFFS_ADD_TITLE)
        elseif mode == "requests" then panelTitle:SetText(L.CD_REQ_TAB)
        else panelTitle:SetText(L.CD_TRACKER_SETTINGS) end
        page.RefreshTop()
        if isBuffs() then page.buffsBoard.Refresh() elseif not isReq() then page.board.Refresh() end
        if panes[mode].Refresh then panes[mode].Refresh() end
        if mode == "add" then page.board.RefreshPool() end
    end

    page.ShowSettings = function() page.ShowPanel("display") end
    panes.display.form.reveal = function() page.ShowPanel("display") end
    panes.general.form.reveal = function() page.ShowPanel("general") end
    panes.buffs.form.reveal = function() page.ShowPanel("buffs") end
    panes.requests.form.reveal = function() state.display = REQ_KEY; page.ShowPanel("requests") end
    ns.CooldownsPage.OpenRequests = function()
        state.display = REQ_KEY
        ns.Window.Show("cooldowns")
        page.ShowPanel("requests")
    end
    ns.CooldownsPage.OpenBuffs = function()
        state.display = BUFFS_KEY
        ns.Window.Show("cooldowns")
        page.ShowPanel("buffs")
    end
    ns.CooldownsPage.selectTab = function(key)
        page.ShowPanel(({ displays = "display", spells = "spell", general = "general", board = "display" })[key] or "display")
    end
    -- header search: display settings, tracker settings, then the spells to add
    page.searchHint = L.CD_SEARCH_PAGE
    page.Search = function(text)
        local q = (text or ""):find("%S") and text or ""
        local hits = panes.display.form:Filter(q) or 0
        local hitsGeneral = panes.general.form:Filter(q) or 0
        local hitsBuffs = panes.buffs.form:Filter(q) or 0
        local hitsReq = panes.requests.form:Filter(q) or 0
        if q == "" then return 0 end
        if hits > 0 then
            if page.panelMode ~= "display" then page.ShowPanel("display") end
        elseif hitsGeneral > 0 then
            if page.panelMode ~= "general" then page.ShowPanel("general") end
        elseif hitsBuffs > 0 then
            if not isBuffs() then state.display = BUFFS_KEY end
            if page.panelMode ~= "buffs" then page.ShowPanel("buffs") end
        elseif hitsReq > 0 then
            state.display = REQ_KEY
            if page.panelMode ~= "requests" then page.ShowPanel("requests") end
        else
            page.board.SetSearch(q)
            if page.panelMode ~= "add" then page.ShowPanel("add") end
        end
        return hits + hitsGeneral + hitsBuffs + hitsReq
    end
    page.OnShow = function()
        if not isBuffs() and not isReq() and not Bars().Display(state.display) then state.display = "raid" end
        page.ShowPanel(page.panelMode or "display")
    end
    page.ShowPanel("display")
end, { section = "raid", icon = "timer", module = "cooldowns" })

-- throttled (a debounce never ran while casts kept coming in a raid)
local pageRefreshPending = false
ns.On("LG_COOLDOWNS", function()
    if pageRefreshPending then return end
    pageRefreshPending = true
    ns.After(0.3, function() pageRefreshPending = false; ns.Window.Refresh("cooldowns") end)
end)
