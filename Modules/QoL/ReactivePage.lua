-- Quality of life › tab "Reactive": one pane, the live preview on top.
--   Reactive abilities – on, only in combat, sound; the spells as tiles
--                        (click: on / off · right-click: nameplate icon, proc
--                        texture, screen icon, text, sound, glow, stances);
--                        add one by name / id / shift-click or from the spellbook
--   Nameplate icon     – size, position, offset, screen when there is no plate
--   Proc texture       – distance from the middle, size, opacity, pulse
--   Screen icons       – size, spacing, direction (spells with "Screen icon")
--   All icons          – countdown, spell name, glow
-- The page (Modules/QoL/Page.lua) calls ns.QoLReactive.BuildTab(holder).
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local R = ns.QoLReactive
local KEY = "reactive"

local OPP = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }

-- the preview: your target's nameplate (copied) with the icon on it, the proc
-- texture round a small middle, and the screen icons when a spell uses them
local function paint(stage)
    local s = R.Settings()
    local first, screens = nil, {}
    for _, e in ipairs(R.Entries()) do
        if e.on then
            first = first or e
            if e.screen and #screens < 4 then screens[#screens + 1] = e end
        end
    end
    first = first or R.Entries()[1]

    -- the nameplate
    if not stage.plate then
        local p = CreateFrame("Frame", nil, stage, "BackdropTemplate")
        p:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
        p:SetBackdropColor(0.1, 0.1, 0.1, 1)
        p:SetBackdropBorderColor(0, 0, 0, 1)
        p.bar = p:CreateTexture(nil, "ARTWORK")
        p.bar:SetPoint("TOPLEFT", 1, -1)
        p.bar:SetPoint("BOTTOMLEFT", 1, 1)
        p.name = UI.Text(p, 10, "text")
        p.name:SetPoint("BOTTOM", p, "TOP", 0, 2)
        stage.plate = p
        stage.plateIcon = R.NewIcon(stage)
        stage.note = UI.Text(stage, 9, "muted", "CENTER")
    end
    local look = R.PlateLook()
    local pw, ph = look and look.w or 120, look and look.h or 12
    local p = stage.plate
    p:SetSize(pw, ph)
    p.bar:SetWidth(pw * 0.62)
    p.bar:SetTexture(look and look.tex or Theme.WHITE)
    if look and look.r then p.bar:SetVertexColor(look.r, look.g, look.b, 1) else p.bar:SetVertexColor(0.75, 0.15, 0.12, 1) end
    local tname = look and Q.Plain(ns.Call(UnitName, "target"))
    p.name:SetText(type(tname) == "string" and tname or L.RX_PREVIEW_MOB)

    local side = s.plateSide or "TOP"
    local lift = side == "TOP" and 14 or 0          -- (above the name)
    local iconRoom = (side == "TOP" or side == "BOTTOM") and (s.plateSize + 18) or 0
    local plateX = 10 + (side == "LEFT" and s.plateSize + 8 or 0)
    local plateY = 16 + (side == "TOP" and iconRoom or 14)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", stage, "TOPLEFT", plateX, -plateY)
    p:Show()
    local pi = stage.plateIcon
    if first and first.plate ~= false then
        R.PaintIcon(pi, first, s.plateSize, nil, true)
        pi:ClearAllPoints()
        pi:SetPoint(OPP[side] or "BOTTOM", p, side, s.plateX or 0, (s.plateY or 0) + lift)
        pi:SetAlpha(1)
        pi:Show()
    else
        pi:Hide()
    end
    stage.note:SetText(look and L.RX_PREVIEW_COPIED or L.RX_PREVIEW_NO_TARGET)
    stage.note:ClearAllPoints()
    stage.note:SetPoint("TOP", p, "BOTTOM", 0, side == "BOTTOM" and -(s.plateSize + 10) or -8)
    stage.note:SetWidth(math.max(200, pw + 60))
    local leftW = plateX + pw + (side == "RIGHT" and s.plateSize + 8 or 0) + 50
    leftW = math.max(leftW, 230)
    local leftH = plateY + ph + (side == "BOTTOM" and s.plateSize + 10 or 0) + 30

    -- the proc texture (small) round a middle
    local cx = leftW + 70
    stage.mid = stage.mid or CreateFrame("Frame", nil, stage)
    stage.mid:SetSize(4, 4)
    stage.mid:ClearAllPoints()
    stage.mid:SetPoint("TOPLEFT", stage, "TOPLEFT", cx, -58)
    stage.ov = stage.ov or R.NewOverlay(stage)
    local ovE
    for _, e in ipairs(R.Entries()) do if e.on and R.OverlayOn(e) then ovE = e; break end end
    if ovE then
        stage.ov:SetFrameStrata(stage:GetFrameStrata() or "MEDIUM")
        stage.ov:SetFrameLevel((stage:GetFrameLevel() or 1) + 1)
        R.PaintOverlay(stage.ov, ovE.overlay, stage.mid, 0.28)
        stage.ov:Show()
    else
        stage.ov:Hide()
    end
    local w = cx + 70

    -- screen icons
    stage.icons = stage.icons or {}
    for i, e in ipairs(screens) do
        local b = stage.icons[i]
        if not b then b = R.NewIcon(stage); stage.icons[i] = b end
        R.PaintIcon(b, e, s.size, nil, true)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", stage, "TOPLEFT", w + 20 + (i - 1) * (s.size + s.gap), -30)
        b:SetAlpha(1)
        b:Show()
    end
    for i = #screens + 1, #stage.icons do stage.icons[i]:Hide() end
    if #screens > 0 then w = w + 40 + #screens * (s.size + s.gap) end
    return w, math.max(leftH, 120, s.size + 50)
end

function R.BuildTab(holder)
    local lists = {}
    local function s() return R.Settings() end
    local up = function() R.Changed() end
    local function def(key) return function() return Q.DefaultOf(s(), key) end end
    local function get(key) return UI.WithDefault(function() return s()[key] end, def(key)) end
    local function set(key) return function(v) s()[key] = v; up() end end
    local px = function(v) return ("%d px"):format(v) end
    local pct = function(v) return ("%d%%"):format(v * 100 + 0.5) end

    local pane = UI.SettingsPane(holder, function(form)
        local live = UI.LivePreview(paint)
        UI.StickyPreview(form, live)
        UI.PreviewActions(live, {
            { L.QOL_PREVIEW, function() Q.TogglePreview(KEY) end, width = 110, icon = "eye", tip = L.RX_PREVIEW_TIP },
            { L.QOL_PLACE, function() ns.Window.ToggleMovers() end, width = 130, icon = "move", tip = L.QOL_PLACE_TIP },
        })

        -- the spells
        local basics = form:Section(L.RX_SECTION, { hint = L.RX_HINT })
        basics:Toggle(L.QOL_ON, get("enabled"), set("enabled"), { tip = L.RX_NOTE })
        basics:Toggle(L.QOL_ONLY_COMBAT, get("onlyCombat"), set("onlyCombat"))
        basics:Dropdown(L.RX_SOUND, Q.SoundItems, get("sound"), function(v) s().sound = v; Q.Play(v) end, { tip = L.RX_SOUND_TIP })

        local tiles
        local function rebuild() if tiles then tiles.Rebuild() end; form:Refresh() end
        local function soundItems()
            local out = { { value = "", text = L.RX_SAME } }
            for _, it in ipairs(Q.SoundItems()) do out[#out + 1] = it end
            return out
        end
        local function ov(e)
            if type(e.overlay) ~= "table" then e.overlay = { tex = "GenericArc_01", pos = "SIDES", on = false } end
            return e.overlay
        end
        local function edit(e)
            return function(t)
                UI.Popover(t, R.Title(e), function(pop)
                    pop:Heading(L.RX_SECTION_PLATE)
                    pop:Toggle(L.RX_SHOW, function() return e.plate ~= false end, function(v) e.plate = v and true or false; up() end)
                    pop:Heading(L.RX_SECTION_OVERLAY)
                    pop:Toggle(L.RX_SHOW, function() return R.OverlayOn(e) end, function(v) ov(e).on = v and true or false; up() end)
                    pop:Dropdown(L.RX_OVERLAY_TEX, function()
                        local out = {}
                        for _, name in ipairs(R.TEXTURES) do out[#out + 1] = { value = name, text = (name:gsub("_", " ")) } end
                        return out
                    end, function() return ov(e).tex or "GenericArc_01" end, function(v) ov(e).tex = v; ov(e).on = true; up() end)
                    pop:Dropdown(L.RX_OVERLAY_POS, function()
                        local out = {}
                        for _, pos in ipairs(R.OVERLAY_POS) do out[#out + 1] = { value = pos, text = L["RX_POS_" .. pos] } end
                        return out
                    end, function() return ov(e).pos or "SIDES" end, function(v) ov(e).pos = v; up() end)
                    pop:Color(L.RX_COLOR, function() local c = ov(e).color or { 1, 1, 1 }; return c[1], c[2], c[3] end,
                        function(r, g, b) ov(e).color = { r, g, b }; up() end, nil, function() ov(e).color = nil; up() end)
                    pop:Slider(L.RX_SIZE, 0.4, 2, 0.05, function() return ov(e).scale or 1 end, function(v) ov(e).scale = v; up() end, pct)
                    pop:Heading(L.RX_SECTION_SCREEN)
                    pop:Toggle(L.RX_SHOW, function() return e.screen == true end, function(v) e.screen = v and true or false; up() end)
                    pop:Heading(L.RX_MORE)
                    if e.trigger ~= "below20" then
                        pop:Slider(L.RX_DUR, 0, 30, 1, function() return e.dur or 0 end,
                            function(v) e.dur = v > 0 and v or nil; up() end,
                            function(v) return v == 0 and L.RX_DUR_NONE or ("%d s"):format(v) end)
                    end
                    pop:Edit(L.RX_TEXT, function() return e.text or "" end, function(v) e.text = v; up() end, L.RX_TEXT_PH)
                    pop:Dropdown(L.RX_SOUND, soundItems, function() return e.sound or "" end,
                        function(v) e.sound = v ~= "" and v or nil; if v ~= "" then Q.Play(v) end; up() end)
                    pop:Dropdown(L.RX_GLOW, function()
                        local out = { { value = "", text = L.RX_SAME } }
                        for _, c in ipairs(ns.Glows.Choices()) do out[#out + 1] = c end
                        return out
                    end, function() return type(e.glow) == "table" and e.glow.style or "" end,
                        function(v) R.SetOwnGlow(e, "style", v); up() end)
                    pop:Color(L.RX_GLOW_COLOR, function() local c = R.GlowOf(e).color or {}; return c[1], c[2], c[3], nil, c.m end,
                        function(r, g, b, _, m)
                            R.SetOwnGlow(e, "color", UI.ColorTable(r, g, b, nil, m))
                            R.SetOwnGlow(e, "mode", m == "class" and "class" or "custom")
                            up()
                        end, nil, function() if type(e.glow) == "table" then e.glow.color = nil; e.glow.mode = nil end; up() end)
                    -- warriors: the stances it shows in
                    if R.MyClass() == "WARRIOR" then
                        for _, stc in ipairs(R.STANCES) do
                            pop:Toggle(L["RX_STANCE_" .. stc.key:upper()], function()
                                return type(e.stances) ~= "table" or next(e.stances) == nil or e.stances[stc.key] == true
                            end, function(v)
                                if type(e.stances) ~= "table" or next(e.stances) == nil then
                                    e.stances = { battle = true, defensive = true, berserker = true }
                                end
                                e.stances[stc.key] = v and true or nil
                                up()
                            end)
                        end
                    end
                    pop:Button(L.RX_REMOVE, L.RX_REMOVE, function() R.Remove(e.key); rebuild() end, "trash-2")
                end, rebuild)
            end
        end
        -- the short line on a tile: where it shows; the tooltip: when
        local function whenOf(e)
            return e.trigger == "overpower" and L.RX_SUB_DODGER or e.trigger == "below20" and L.RX_SUB_BELOW20
                or e.trigger == "revenge" and L.RX_SUB_REVENGE or L.RX_SUB_USABLE
        end
        local function subOf(e)
            local where = {}
            if e.plate ~= false then where[#where + 1] = L.RX_W_PLATE end
            if R.OverlayOn(e) then where[#where + 1] = L.RX_W_TEX end
            if e.screen then where[#where + 1] = L.RX_W_SCREEN end
            return #where > 0 and table.concat(where, " + ") or L.RX_W_NONE
        end
        tiles = Q.ListFrame(form, function()
            local out = {}
            for _, e in ipairs(R.Entries()) do
                out[#out + 1] = { icon = R.Icon(e), title = R.Title(e), sub = subOf(e),
                    get = function() return e.on end, set = function(v) e.on = v and true or false; up() end,
                    remove = function() R.Remove(e.key) end, removeTip = L.RX_REMOVE, edit = edit(e),
                    tip = function() return { L.RX_WHEN:format(whenOf(e)) } end }
            end
            return out
        end)
        tiles.onMove = function(from, to) R.Move(from, to) end
        tiles.emptyText = L.RX_EMPTY
        -- a spell from the spellbook dropped on the list
        tiles.TakeCursor = function()
            local id = R.CursorSpell()
            if not id then return false end
            local key, why = R.Add(id)
            if ClearCursor then ClearCursor() end
            if not key and why then ns.Print(why) end
            tiles.Rebuild()
            return key ~= nil
        end
        tiles:EnableMouse(true)
        tiles:SetScript("OnReceiveDrag", function() tiles.TakeCursor() end)
        tiles:SetScript("OnMouseUp", function() tiles.TakeCursor() end)
        tiles.Rebuild()
        basics:Custom(tiles, 80)
        lists.tiles = tiles

        local addText = ""
        local field = basics:Edit(L.RX_ADD, function() return addText end, function(v) addText = v end,
            { placeholder = L.RX_ADD_PH, width = 240, tip = L.RX_ADD_TIP, live = true })
        UI.AcceptLinks(field)
        basics:Buttons({
            { L.RX_ADD_BTN, function()
                local key, why = R.Add(addText)
                if key then addText = ""; rebuild() elseif why then ns.Print(why) end
            end, width = 120, icon = "zap" },
            { L.RX_RESTORE, function()
                local entries = { { title = L.RX_RESTORE } }
                for _, c in ipairs(R.Missing()) do
                    local e = R.FromCatalog(c)
                    entries[#entries + 1] = { text = ("|T%s:14|t %s"):format(tostring(R.Icon(e)), R.Title(e)),
                        func = function() R.Restore(c.key); rebuild() end }
                end
                if #entries == 1 then entries[2] = { text = L.RX_RESTORE_NONE, disabled = true } end
                UI.ContextMenu(entries)
            end, width = 140, icon = "rotate-ccw", tip = L.RX_RESTORE_TIP },
        })

        -- the nameplate icon
        local plate = form:Section(L.RX_SECTION_PLATE, { hint = L.RX_PLATE_HINT })
        plate:Slider(L.RX_SIZE, 14, 64, 1, get("plateSize"), set("plateSize"), { fmt = px })
        plate:Segment(L.RX_POSITION, { { value = "TOP", text = L.QOL_POS_ABOVE }, { value = "BOTTOM", text = L.QOL_POS_BELOW },
            { value = "LEFT", text = L.QOL_POS_LEFT }, { value = "RIGHT", text = L.QOL_POS_RIGHT } }, get("plateSide"), set("plateSide"),
            { width = 260 })
        plate:Slider(L.QOL_OFFSET_X, -60, 60, 1, get("plateX"), set("plateX"))
        plate:Slider(L.QOL_OFFSET_Y, -60, 60, 1, get("plateY"), set("plateY"))
        plate:Toggle(L.RX_FALLBACK, get("fallback"), set("fallback"), { tip = L.RX_FALLBACK_TIP })

        -- the proc texture
        local tex = form:Section(L.RX_SECTION_OVERLAY, { hint = L.RX_OVERLAY_HINT })
        tex:Slider(L.RX_OVERLAY_DIST, 40, 400, 5, get("overlayDist"), set("overlayDist"), { fmt = px })
        tex:Slider(L.RX_SIZE, 0.4, 2, 0.05, get("overlayScale"), set("overlayScale"), { fmt = pct })
        tex:Slider(L.RX_OVERLAY_ALPHA, 0.1, 1, 0.05, get("overlayAlpha"), set("overlayAlpha"), { fmt = pct })
        tex:Toggle(L.RX_OVERLAY_PULSE, get("overlayPulse"), set("overlayPulse"), { tip = L.RX_OVERLAY_PULSE_TIP })

        -- screen icons
        local screen = form:Section(L.RX_SECTION_SCREEN, { hint = L.RX_SCREEN_HINT })
        screen:Slider(L.RX_SIZE, 20, 80, 1, get("size"), set("size"), { fmt = px })
        screen:Slider(L.QOL_GAP, 0, 20, 1, get("gap"), set("gap"), { fmt = px })
        screen:Segment(L.RX_GROW, { { value = "RIGHT", text = L.QOL_POS_RIGHT }, { value = "LEFT", text = L.QOL_POS_LEFT },
            { value = "DOWN", text = L.QOL_IT_DOWN }, { value = "UP", text = L.QOL_IT_UP } }, get("grow"), set("grow"), { width = 260 })

        -- every icon
        local icons = form:Section(L.RX_SECTION_ICONS)
        icons:Toggle(L.RX_COUNTDOWN, get("countdown"), set("countdown"), { tip = L.RX_COUNTDOWN_TIP,
            more = Q.TextOptions(s, "time", nil, up), moreTitle = L.RX_COUNTDOWN })
        icons:Toggle(L.RX_NAMES, get("names"), set("names"), { more = Q.TextOptions(s, "name", nil, up), moreTitle = L.RX_NAMES })
        icons:Control(L.RX_GLOW, function(row, changed)
            return UI.GlowControl(row, { get = R.GlowGet, set = R.GlowSet }, function() up(); changed() end)
        end, { width = UI.GLOW_CONTROL_W, tip = L.RX_GLOW_TIP })
    end)
    ns.On("LG_REACTIVE", function() if lists.tiles and pane:IsVisible() then lists.tiles.Rebuild() end end)
    pane.lists = lists
    R.pane = pane
    pane.Rebuild = function() if lists.tiles then lists.tiles.Rebuild() end end
    return pane
end
