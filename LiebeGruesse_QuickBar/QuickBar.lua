-- Quick actions: a small bar of one-line prompts for "!lg" answers
-- ("Salty Brown asked for [Lionheart Helm] – click to post") and login greetings
-- ("Salty Brown is online – click: “glaun hs”", Modules/Greet.lua). A click is your
-- own action, so the game lets the chat line through – no automatic line needed.
-- Notifications (toasts) and congratulations stay as they are.
-- Placed with "Move elements"; nothing runs while it is empty (one timer per
-- entry for its expiry, no OnUpdate). Settings: page "Quick actions"
-- (Modules/QuickPage.lua) – global look plus options per kind of line.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local QB = {}
ns.QuickBar = QB
-- one line is ROW_H high (title + a small second line); its width is a setting (icons only: a square)
local ROW_H = 40
-- line heights: normal = title + small second line, compact = one line (the second one after the title)
local SIZES = { normal = ROW_H, compact = 28 }
-- suggestions for your own "!lg" question: this many at most by default (setting per kind, 1–5)
QB.MAX_PICKS = 2
QB.MIN_W, QB.MAX_W, QB.WIDTH = 260, 640, 380
-- grow directions: where the next line goes (x, y in lines); "auto" = up or down toward the screen middle
local GROW = { down = { 0, -1 }, up = { 0, 1 }, right = { 1, 0 }, left = { -1, 0 } }
local STYLES = { full = true, text = true, icons = true }

-- The kinds of lines the bar delivers (all from "!lg"). on = the key in
-- settings.quick that switches the kind (kept from older versions).
--   guild   – "!lg" in guild chat from a player without the addon: the answer waits (ask first)
--   whisper – the same, whispered to you
--   answer  – an answer sent between addon users: "X asked for [Item] – click to post"
--   picks   – suggestions for your own "!lg" question (click the recipe you mean)
--   greet   – a listed character came online: click to write the greeting (1.0.98; stays 60 s, ping)
-- ttl/sound: the kind's defaults (else "like all lines" / no sound)
QB.KINDS = {
    { key = "guild", label = "QB_SHOW_GUILD", tip = "QB_SHOW_GUILD_TIP", title = "QK_K_GUILD", on = "guild", icon = "users", ask = true },
    { key = "whisper", label = "QB_SHOW_WHISPER", tip = "QB_SHOW_WHISPER_TIP", title = "QK_K_WHISPER", on = "whisper", icon = "message-circle", ask = true },
    { key = "answer", label = "QB_CRAFT", tip = "QB_CRAFT_TIP", title = "QK_K_ANSWER", on = "craft", icon = "hammer" },
    { key = "picks", label = "QB_PICKS", tip = "QB_PICKS_TIP", title = "QK_K_PICKS", on = "picks", icon = "search", picks = true },
    { key = "greet", label = "QB_GREET", tip = "QB_GREET_TIP", title = "QK_K_GREET", on = "greet", icon = "message-circle",
      ttl = 60, sound = "ping" },
}
local KIND = {}
for _, d in ipairs(QB.KINDS) do KIND[d.key] = d end
QB.SOUNDS = { "none", "ping", "milestone", "epic" }
local SOUND_OK = { none = true, ping = true, milestone = true, epic = true }

QB.entries = {}   -- newest first: { key, kind, icon, text, sub, link, tip, send, onClick, group, pick, timer, t }
local rows, holder = {}, nil
QB.rows = rows   -- for tests

local function clamp(v, lo, hi, def)
    v = tonumber(v) or def
    return math.max(lo, math.min(hi, v))
end

function QB.Settings()
    local s = ns.Database.Settings()
    s.quick = s.quick or {}
    local q = s.quick
    -- auto: "ask" = "!lg" answers for players without the addon wait here, "send" = sent by the addon
    -- guild/whisper: which "ask first" questions wait in the bar (off = the addon answers them itself)
    -- grow/style/order/width/gap/timer/close/more: the look of the bar (1.0.88)
    -- picks: your own "!lg" question shows the matching recipes to post (1.0.95)
    -- size: line height normal/compact, combat: shown in combat, kinds: options per kind of line (1.0.97)
    -- greet: login greetings wait in the bar (1.0.98)
    -- off by default (a window): Modules › Quick actions or the setup switch it on
    local defaults = { enabled = false, auto = "ask", craft = true, picks = true, ttl = 15, max = 4, scale = 1,
        guild = true, whisper = true, grow = "auto", style = "full", order = "newest", width = QB.WIDTH, gap = 4,
        timer = true, close = true, more = true, size = "normal", combat = true, greet = true }
    for k, v in pairs(defaults) do if q[k] == nil then q[k] = v end end
    -- 1.0.82: lines stay 15 s by default (first builds had 90 s)
    if not q.ttl15 then q.ttl15 = true; if q.ttl == 90 then q.ttl = 15 end end
    -- unknown or out-of-range values (older or hand-edited saves) fall back to something sane
    if q.grow ~= "auto" and not GROW[q.grow] then q.grow = "auto" end
    if not STYLES[q.style] then q.style = "full" end
    if q.order ~= "oldest" then q.order = "newest" end
    if not SIZES[q.size] then q.size = "normal" end
    if q.auto ~= "send" then q.auto = "ask" end
    q.width = clamp(q.width, QB.MIN_W, QB.MAX_W, QB.WIDTH)
    q.gap = clamp(q.gap, 0, 16, 4)
    q.max = math.floor(clamp(q.max, 1, 8, 4))
    q.scale = clamp(q.scale, 0.6, 1.6, 1)
    q.ttl = clamp(q.ttl, 10, 120, 15)
    -- per kind: ttl (0 = like all lines), sound, click ("send" = one click, "confirm" = a second click sends), max (picks)
    if type(q.kinds) ~= "table" then q.kinds = {} end
    for _, d in ipairs(QB.KINDS) do
        local k = q.kinds[d.key]
        if type(k) ~= "table" then k = {}; q.kinds[d.key] = k end
        k.ttl = math.floor(clamp(k.ttl, 0, 180, d.ttl or 0))
        if k.ttl > 0 and k.ttl < 5 then k.ttl = 5 end
        if not SOUND_OK[k.sound] then k.sound = d.sound or "none" end
        if k.click ~= "confirm" then k.click = "send" end
        if d.picks then k.max = math.floor(clamp(k.max, 1, 5, QB.MAX_PICKS)) end
    end
    return q
end

-- options of one kind of line (nil for lines without a kind: tests, samples of other features)
function QB.Kind(key)
    if not key or not KIND[key] then return nil end
    return QB.Settings().kinds[key]
end
function QB.KindDef(key) return KIND[key] end
function QB.KindOn(key)
    local d = KIND[key]
    if not d then return true end
    return QB.Settings()[d.on] ~= false
end
function QB.SetKindOn(key, v)
    local d = KIND[key]
    if d then QB.Settings()[d.on] = v and true or false end
end
-- how long a line of this kind stays: its own time, else the bar's (suggestions at least 30 s)
function QB.KindTTL(key)
    local q = QB.Settings()
    local k = QB.Kind(key)
    if k and k.ttl > 0 then return k.ttl end
    if key == "picks" then return math.max(q.ttl, 30) end
    return q.ttl
end
-- suggestions for your own "!lg": this many at most, even when the bar shows fewer lines
function QB.MaxPicks() return QB.Settings().kinds.picks.max or QB.MAX_PICKS end
function QB.RowH(q) q = q or QB.Settings(); return SIZES[q.size] or ROW_H end
-- width of one line (icons only: a square)
function QB.BarWidth(q) q = q or QB.Settings(); return q.style == "icons" and QB.RowH(q) or q.width end

-- "Show in combat" off: the bar hides while you fight (lines keep counting down)
function QB.CombatHidden()
    if QB.Settings().combat ~= false then return false end
    if QB.fakeCombat then return true end
    return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and ns.Call(UnitAffectingCombat, "player") == true) or false
end

-- "!lg" answers for players without the addon: ask first (bar) instead of sending them;
-- channel "GUILD"/"WHISPER" also checks whether that kind of question is shown in the bar
function QB.AskFirst(channel)
    local q = QB.Settings()
    if not (q.enabled and q.auto == "ask") then return false end
    if channel == "GUILD" then return q.guild ~= false end
    if channel == "WHISPER" then return q.whisper ~= false end
    return true
end

-- the bar shares the notifications' anchor ("Notifications & quick actions")
function QB.Docked() return UI.ToastStackDocked and UI.ToastStackDocked() or false end

-- the direction the lines grow in; "auto" = toward the middle of the screen (down when the bar sits high);
-- sharing the notifications' anchor, "auto" follows the direction of the toasts
function QB.Grow()
    local g = QB.Settings().grow
    if GROW[g] then return g end
    if QB.Docked() and UI.ToastGrow then return UI.ToastGrow() end
    if holder and holder.GetCenter and UIParent.GetCenter then
        local _, y = holder:GetCenter()
        local _, mid = UIParent:GetCenter()
        local s1, s2 = holder:GetEffectiveScale(), UIParent:GetEffectiveScale()
        if y and mid and s1 and s2 and s2 > 0 then return (y * s1 / s2 < mid) and "up" or "down" end
    end
    return "down"
end

local function remove(key)
    for i, e in ipairs(QB.entries) do
        if e.key == key then
            if e.timer then e.timer:Cancel() end
            table.remove(QB.entries, i)
            return true
        end
    end
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function shrink(row, ttl)
    -- thin line at the bottom that runs empty until the prompt goes away
    row.drain:SetWidth((row:GetWidth() or QB.WIDTH) - 2)
    if row.anim then row.anim:Stop() end
    if not (row.drainAnim and ttl and ttl > 0) then return end
    row.drainAnim:SetDuration(ttl)
    row.anim:Play()
end

-- a line that sends something and whose kind wants a second click
local function wantsConfirm(e)
    local k = e and QB.Kind(e.kind)
    return k and k.click == "confirm" and (e.send or e.sends) and true or false
end

-- parent: a frame outside the bar (setup assistant preview); such rows are not kept in QB.rows
local function makeRow(i, parent)
    local r = CreateFrame("Button", nil, parent or holder, "BackdropTemplate")
    UI.Skin(r, "bg", "borderDim")
    r:SetSize(QB.WIDTH, ROW_H)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.accent = UI.Fill(r, "accent", "ARTWORK")
    r.accent:SetPoint("TOPLEFT", 1, -1); r.accent:SetPoint("BOTTOMLEFT", 1, 1); r.accent:SetWidth(2)
    r.hl = UI.Fill(r, "hover", "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 10, 0)
    r.close = UI.IconButton(r, "x", 18, function() QB.Remove(r.key) end)
    r.close:SetPoint("RIGHT", -5, 0)
    r.close.tip = L.QB_DISMISS
    r.text = UI.Text(r, 13, "text")
    r.text:SetWordWrap(false)
    r.sub = UI.Text(r, 11, "muted")
    r.sub:SetWordWrap(false)
    r.drain = UI.Fill(r, "accent", "OVERLAY")
    r.drain:SetPoint("BOTTOMLEFT", 1, 1)
    ns.UI.Hair(r.drain)
    r.drain:SetAlpha(0.7)
    r.anim = r.drain:CreateAnimationGroup()
    local a = r.anim:CreateAnimation("Scale")
    if a.SetScaleFrom then a:SetScaleFrom(1, 1); a:SetScaleTo(0.001, 1); r.drainAnim = a
    elseif a.SetFromScale then a:SetFromScale(1, 1); a:SetToScale(0.001, 1); r.drainAnim = a end
    if a.SetOrigin then a:SetOrigin("LEFT", 0, 0) end
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" then QB.Remove(self.key) else QB.Run(self.key) end
    end)
    r:SetScript("OnEnter", function(self)
        local e = self.entry
        if not e then return end
        local lines = {}
        for _, l in ipairs(e.tip or {}) do lines[#lines + 1] = l end
        local sends = e.send and e.send[1] or e.sends
        if sends then lines[#lines + 1] = Theme.HexColor("muted", L.QB_WILL_SEND) .. " " .. sends end
        lines[#lines + 1] = Theme.HexColor("muted", e.hint or (wantsConfirm(e) and L.QK_CLICK_TWICE)
            or ((e.send or e.sends) and L.QB_CLICK_SEND or L.QB_CLICK_OPEN))
        -- a recipe or item: its own tooltip (what the enchant does, the reagents), our lines below
        local core = type(e.link) == "string" and e.link:match("|H([^|]+)|h")
        if core then
            ns.TipOwner(self, "ANCHOR_RIGHT")
            if pcall(GameTooltip.SetHyperlink, GameTooltip, core) and (GameTooltip:NumLines() or 0) > 0 then
                local r, g, b = Theme.Color("textDim")
                GameTooltip:AddLine(" ")
                for _, l in ipairs(lines) do GameTooltip:AddLine(l, r, g, b, true) end
                GameTooltip:Show()
                return
            end
        end
        UI.Tooltip(self, e.title or e.text, lines)
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if not parent then rows[i] = r end
    -- preview lines (settings page): the time line loops while the preview is on screen
    if parent and r.anim and r.anim.SetLooping then ns.Loop(r.anim, "REPEAT", "QuickBar.lua:246") end
    return r
end

local function sample()
    return { key = "sample", icon = "message-circle", text = L.QB_SAMPLE, tip = { L.QB_SAMPLE_TIP } }
end

-- own colours of the bar (Look: accent = edge, time line and glyphs; background);
-- unset = the theme's colours
function QB.Accent(q)
    local c = (q or QB.Settings()).accentColor
    if type(c) == "table" then return c[1] or 1, c[2] or 1, c[3] or 1 end
    return Theme.Color("accent")
end
function QB.Background(q)
    local c = (q or QB.Settings()).bgColor
    if type(c) == "table" then return c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1 end
    return Theme.Color("bg")
end

-- own look of a line text ("⋮" on the Look page): <p>Size (0 = its own size),
-- <p>Outline (unset = the soft shadow of every text), <p>Color (only once picked),
-- <p>X / <p>Y offset. prefix "text" = title, "sub" = small second line. Returns x, y.
local function textLook(fs, q, prefix, size, role)
    local own = tonumber(q[prefix .. "Size"]) or 0
    local outline = Theme.TextOutline(q[prefix .. "Outline"], "SHADOW")
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    Theme.SetFont(fs, Theme.Font(false), own > 0 and own or Theme.FontSize(size), flags, true)
    if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.8)
    else fs:SetShadowOffset(0, 0) end
    local c = q[prefix .. "Color"]
    if type(c) == "table" then fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1)
    else fs:SetTextColor(Theme.Color(role)) end
    return tonumber(q[prefix .. "X"]) or 0, tonumber(q[prefix .. "Y"]) or 0
end

-- one line in the chosen look: icon + text, text only, or a square icon (text in the tooltip);
-- compact: one slim line, the small second line follows the title
local function restyle(r, q, w)
    local icons, textOnly = q.style == "icons", q.style == "text"
    local compact = q.size == "compact"
    local h = QB.RowH(q)
    local close = q.close and not icons
    r:SetSize(w, h)
    r.icon:ClearAllPoints()
    r.icon:SetShown(not textOnly)
    r.close:SetShown(close)
    r.text:ClearAllPoints()
    r.sub:ClearAllPoints()
    r.sub:SetShown(not icons and not compact)
    local tx, ty = textLook(r.text, q, "text", 13, "text")
    local sx, sy = textLook(r.sub, q, "sub", 11, "muted")
    r:SetBackdropColor(QB.Background(q))
    local ar, ag, ab = QB.Accent(q)
    r.accent:SetVertexColor(ar, ag, ab)
    r.drain:SetVertexColor(ar, ag, ab)
    if icons then
        r.icon:SetSize(compact and 16 or 20, compact and 16 or 20)
        r.icon:SetPoint("CENTER", 1, 0)
        r.text:SetPoint("BOTTOMRIGHT", -3 + tx, 3 + ty)   -- only "+n" when more lines wait
        r.text:SetJustifyH("RIGHT")
    else
        -- recipe icons (texture ids) a bit bigger, Lucide glyphs stay small
        local tex = r.entry and type(r.entry.icon) == "number"
        local size = tex and (compact and 20 or 24) or 16
        r.icon:SetSize(size, size)
        r.icon:SetPoint("LEFT", tex and 8 or 10, 0)
        -- title on top, the small line below it (a line without one keeps the title in the middle)
        local two = not compact and r.entry and r.entry.sub and r.entry.sub ~= ""
        local y = (two and 7 or 0) + ty
        if textOnly then r.text:SetPoint("LEFT", 12 + tx, y) else r.text:SetPoint("LEFT", r.icon, "RIGHT", 9 + tx, y) end
        if close then r.text:SetPoint("RIGHT", r.close, "LEFT", -6, y) else r.text:SetPoint("RIGHT", -10, y) end
        r.text:SetJustifyH("LEFT")
        r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", sx, -3 + sy)
        r.sub:SetPoint("TOPRIGHT", r.text, "BOTTOMRIGHT", 0, -3 + sy)
        r.sub:SetJustifyH("LEFT")
    end
    r.drain:SetShown(q.timer ~= false)
    r.drain:SetWidth(w - 2)
end

-- icon and the two lines of an entry (armed = waits for the second click)
local function paint(r, e, icons, compact)
    if type(e.icon) == "number" then r.icon:SetTexture(e.icon); ns.Theme.Crop(r.icon); r.icon:SetVertexColor(1, 1, 1)
    else Theme.SetIcon(r.icon, e.icon or "message-circle"); r.icon:SetTexCoord(0, 1, 0, 1); r.icon:SetVertexColor(QB.Accent()) end
    local sub = e.armed and Theme.HexColor("accent", L.QK_CLICK_AGAIN) or e.sub
    if icons then
        r.text:SetText(""); r.sub:SetText("")
    elseif compact then
        local tail = (sub and sub ~= "") and ("  " .. (e.armed and sub or Theme.HexColor("muted", sub))) or ""
        r.text:SetText((e.text or "") .. tail)
        r.sub:SetText("")
    else
        r.text:SetText(e.text or "")
        r.sub:SetText(sub or "")
    end
end

-- the last shown line says how many more wait (icons only: a small "+n")
local function moreNote(r, n, icons, compact)
    if icons then r.text:SetText(("+%d"):format(n)); return end
    local more = Theme.HexColor("muted", L.QB_MORE:format(n))
    local e = r.entry or {}
    if not compact and e.sub and e.sub ~= "" then r.sub:SetText(more .. "  ·  " .. (r.sub:GetText() or ""))
    else r.text:SetText((r.text:GetText() or "") .. "  " .. more) end
end

-- the lines in the order they show and how many of them fit
local function arrange(list, q)
    if q.order == "oldest" and #list > 1 then
        local old = {}
        for i = #list, 1, -1 do old[#old + 1] = list[i] end
        list = old
    end
    -- your own question's suggestions all show (up to their maximum), even above "Lines at most"
    local picks = 0
    for _, e in ipairs(list) do if e.pick then picks = picks + 1 end end
    return list, math.min(#list, math.max(q.max, math.min(picks, QB.MaxPicks())))
end

-- Sample lines in the bar's current look inside another frame (setup assistant, settings).
-- rows: the frames of an earlier call (reused); maxW: room for the lines.
-- layout = true: like the real bar – order, "Lines at most", "+n more", direction,
-- and the time line runs (looping, AnimationGroup – stopped with QB.StopPreview).
-- Returns rows, width, height. Clicks do nothing; hover shows the tooltip.
function QB.PreviewRows(parent, list, rowsIn, maxW, layout)
    local q = QB.Settings()
    local icons, compact = q.style == "icons", q.size == "compact"
    local h = QB.RowH(q)
    local w = icons and h or math.min(q.width, maxW or q.width)
    local out = rowsIn or {}
    local n = #list
    local total = n
    if layout then list, n = arrange(list, q) end
    local g = layout and QB.Grow() or "down"
    local side = g == "left" or g == "right"
    for i = 1, n do
        local e = list[i]
        local r = out[i] or makeRow(i, parent)
        out[i] = r
        r.key, r.entry = nil, e
        restyle(r, q, w)
        paint(r, e, icons, compact)
        r:ClearAllPoints()
        local x, y = 0, -(i - 1) * (h + q.gap)
        if layout then
            if g == "right" then x, y = (i - 1) * (w + q.gap), 0
            elseif g == "left" then x, y = (n - i) * (w + q.gap), 0
            elseif g == "up" then y = -(n - i) * (h + q.gap) end
        end
        r:SetPoint("TOPLEFT", x, y)
        if r.anim then r.anim:Stop() end
        r.playing = nil
        if layout and q.timer ~= false and r.drainAnim then
            r.drain:SetWidth(w - 2)
            r.drainAnim:SetDuration(e.kind and QB.KindTTL(e.kind) or q.ttl)
            r.anim:Play()
            r.playing = true
        end
        r:Show()
    end
    if layout and q.more and total > n and n > 0 then moreNote(out[n], total - n, icons, compact) end
    for i = n + 1, #out do
        if out[i].anim then out[i].anim:Stop() end
        out[i].playing = nil
        out[i]:Hide()
    end
    if side then return out, n * w + math.max(0, n - 1) * q.gap, (n > 0) and h or 0 end
    return out, w, n * h + math.max(0, n - 1) * q.gap
end

-- the settings preview went off screen: its time lines stop
function QB.StopPreview(list)
    for _, r in ipairs(list or {}) do
        if r.anim then r.anim:Stop() end
        r.playing = nil
    end
end

-- the module switch (Modules page, setup) is the bar's own switch
ns.Database.MODULE_SWITCH.quickbar = {
    get = function() return QB.Settings().enabled end,
    set = function(v) QB.Settings().enabled = v; QB.Layout(); if ns.Window and ns.Window.RefreshDots then ns.Window.RefreshDots() end end,
}

function QB.Layout()
    if not holder then return end
    local q = QB.Settings()
    local icons, compact = q.style == "icons", q.size == "compact"
    local h = QB.RowH(q)
    local w = QB.BarWidth(q)
    ns.UI.Motion.GlideScale(holder, q.scale)
    -- the anchor is the first line: a saved spot (top left) keeps where the bar starts
    holder:SetSize(w, h)
    local list = QB.entries
    -- while placing the elements: one sample line shows where the bar is
    if (#list == 0) and ns.Movers.ShowSamples() then list = { sample() } end
    local shown
    list, shown = arrange(list, q)
    if not q.enabled or QB.CombatHidden() then shown = 0 end
    local step = GROW[QB.Grow()]
    for i = 1, shown do
        local e = list[i]
        local r = rows[i] or makeRow(i)
        r.entry = e
        restyle(r, q, w)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", holder, "TOPLEFT", step[1] * (i - 1) * (w + q.gap), step[2] * (i - 1) * (h + q.gap))
        r.key, r.entry = e.key, e
        paint(r, e, icons, compact)
        if r.shownFor ~= e then
            r.shownFor = e
            shrink(r, e.expires and (e.expires - GetTime()) or nil)
        end
        r:Show()
    end
    for i = shown + 1, #rows do rows[i]:Hide(); rows[i].shownFor = nil end
    -- more than fit: the last line says so (icons only: a small "+n")
    if q.more and #list > shown and shown > 0 then moreNote(rows[shown], #list - shown, icons, compact) end
    -- the holder carries the unlock mode placeholder: it stays while placing (also without lines)
    holder:SetShown(shown > 0 or (q.enabled and ns.Movers.active == true and not QB.Docked()))
    QB.shown = shown
    -- sharing the anchor: the toasts make room (and place the bar)
    if QB.Docked() and UI.ToastLayout then UI.ToastLayout() end
end

-- docked: the bar's first line sits at off (screen units) from the shared anchor
function QB.Dock(anchor, dir, off)
    if not holder or not anchor then return end
    local s = QB.Settings().scale or 1
    holder:ClearAllPoints()
    if dir == "up" then holder:SetPoint("BOTTOM", anchor, "BOTTOM", 0, off / s)
    else holder:SetPoint("TOP", anchor, "TOP", 0, -off / s) end
end

-- room the docked bar takes in the stack direction (screen units, 0 when empty or not docked)
function QB.BlockExtent()
    if not holder or not holder:IsShown() or not QB.Docked() then return 0 end
    local n = QB.shown or 0
    if n == 0 then return 0 end
    local q = QB.Settings()
    local along = (QB.Grow() == (UI.ToastGrow and UI.ToastGrow() or "down")) and n or 1
    return (along * QB.RowH(q) + (along - 1) * q.gap) * (q.scale or 1)
end

-- sample lines with made-up names (previews)
function QB.SampleLines(n)
    local list = {
        { icon = "hammer", text = "|cffa335ee[Lionheart Helm]|r", sub = L.QB_CRAFT_ASKED:format("Salty Blue"), tip = { L.QB_CRAFT_POST_TIP } },
        { icon = "hammer", text = "|cff1eff00[Arcanite Rod]|r", sub = L.QB_CRAFT_WHISPERED:format("Salty Green") },
        { icon = "message-circle", text = "|cff71d5ff[Enchant Boots - Agility]|r", sub = L.QB_CRAFT_ASKED:format("Salty Orange") },
        { icon = "hammer", text = "|cff0070dd[Mooncloth Robe]|r", sub = L.QB_CRAFT_WHISPERED:format("Salty Pink") },
    }
    local out = {}
    for i = 1, math.min(n or 1, #list) do out[i] = list[i] end
    return out
end

-- Sample lines of one kind as the bar would show them (made-up names "Salty …",
-- nothing is sent: a click only prints). picks: as many as "Suggestions at most".
local function icon(id, fallback) return (GetItemIcon and ns.Call(GetItemIcon, id)) or fallback end
local PICKS = {
    { "|cff71d5ff[Enchant Boots - Agility]|r", "12g" },
    { "|cff71d5ff[Enchant Cloak - Lesser Agility]|r", "4g" },
    { "|cff71d5ff[Enchant Gloves - Greater Agility]|r", "18g" },
    { "|cff71d5ff[Enchant Bracer - Superior Strength]|r", "21g" },
    { "|cff71d5ff[Enchant Chest - Major Health]|r", "9g" },
}
function QB.KindSamples(kind)
    local prefix = "[LG] "
    if kind == "guild" then
        return { { kind = "guild", group = "craft", icon = icon(12640, "hammer"), text = "|cffa335ee[Lionheart Helm]|r",
            sub = L.QB_CRAFT_ASKED:format("Salty Orange"), tip = { L.QB_CRAFT_NO_ADDON:format("Salty Orange") },
            send = { prefix .. "[Lionheart Helm]: Salty Blue (online) · " .. L.CRAFT_PRICE_MATS:format("64g"), "GUILD" } } }
    elseif kind == "whisper" then
        return { { kind = "whisper", group = "craft", icon = icon(16206, "hammer"), text = "|cff1eff00[Arcanite Rod]|r",
            sub = L.QB_CRAFT_WHISPERED:format("Salty Pink"), tip = { L.QB_CRAFT_NO_ADDON:format("Salty Pink") },
            send = { prefix .. "[Arcanite Rod]: Salty Green (online)", "WHISPER", "Salty Pink" } } }
    elseif kind == "answer" then
        return { { kind = "answer", group = "craft", icon = "hammer", text = "|cff0070dd[Mooncloth Robe]|r",
            sub = L.QB_CRAFT_ASKED:format("Salty Blue"), tip = { L.QB_CRAFT_POST_TIP },
            send = { prefix .. "[Mooncloth Robe]: Salty Green (online)", "GUILD" } } }
    elseif kind == "picks" then
        local out, n = {}, QB.MaxPicks()
        for i = 1, n do
            local p = PICKS[i]
            local sub = "Salty Green (online), Salty Blue · " .. L.CRAFT_PRICE_MATS:format(p[2])
            if i == n then sub = L.QB_PICK_MORE:format(2) .. " · " .. sub end
            out[i] = { kind = "picks", group = "craft-pick", pick = true, icon = "sparkles", text = p[1], sub = sub,
                send = { prefix .. p[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "") .. ": Salty Green (online)", "GUILD" } }
        end
        return out
    elseif kind == "greet" then
        -- the configured greetings with their own names (one line)
        return ns.Greet and ns.Greet.Samples(1) or {}
    end
    return {}
end

-- what the settings preview shows: a sample of every kind that is on (newest first)
function QB.PreviewList()
    local out = {}
    for _, d in ipairs(QB.KINDS) do
        local usable = QB.KindOn(d.key) and not (d.ask and QB.Settings().auto ~= "ask")
        if usable then for _, e in ipairs(QB.KindSamples(d.key)) do out[#out + 1] = e end end
    end
    return out
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------
-- e = { key, kind (QB.KINDS: its time, sound and click), icon (Lucide name or texture id),
--       text, title, tip = { lines }, send = { text, chatType, target }, check = fn() -> ok, reason,
--       onClick = fn() (return false to keep the line), group, ttl }
-- Same key replaces the older line. Returns true when it is shown.
local lastSound = -10
function QB.Add(e)
    local q = QB.Settings()
    if not q.enabled or not e or not e.key then return false end
    if e.kind and not e.test and not QB.KindOn(e.kind) then return false end
    remove(e.key)
    local ttl = e.ttl or (e.kind and QB.KindTTL(e.kind)) or q.ttl or 15
    e.expires = GetTime() + ttl
    e.timer = C_Timer.NewTimer(ttl, function() if remove(e.key) then QB.Layout() end end)
    table.insert(QB.entries, 1, e)
    -- keep the list short (the oldest go)
    while #QB.entries > 20 do
        local old = table.remove(QB.entries)
        if old.timer then old.timer:Cancel() end
    end
    QB.Layout()
    -- the kind's sound, once for lines that arrive together (suggestions)
    local k = QB.Kind(e.kind)
    if k and k.sound ~= "none" and GetTime() - lastSound > 1 then
        lastSound = GetTime()
        QB.lastSound = k.sound
        ns.Sound(k.sound)
    end
    return true
end

function QB.Remove(key)
    if remove(key) then QB.Layout() end
end

function QB.RemoveGroup(group)
    local any = false
    for i = #QB.entries, 1, -1 do
        local e = QB.entries[i]
        if e.group == group then
            if e.timer then e.timer:Cancel() end
            table.remove(QB.entries, i)
            any = true
        end
    end
    if any then QB.Layout() end
end

function QB.Clear()
    for _, e in ipairs(QB.entries) do if e.timer then e.timer:Cancel() end end
    wipe(QB.entries)
    QB.Layout()
end

function QB.Get(key)
    for _, e in ipairs(QB.entries) do if e.key == key then return e end end
end

-- a click: send the line (or run the action) and remove it; kinds set to
-- "Confirm" need a second click (the first one marks the line)
function QB.Run(key)
    local e = QB.Get(key)
    if not e then return end
    if e.check then
        local ok, reason = e.check()
        if not ok then
            if reason then ns.Print(reason) end
            QB.Remove(key)
            return
        end
    end
    if not e.armed and wantsConfirm(e) then
        e.armed = true
        QB.Layout()
        return
    end
    local done = true
    if e.send then
        if e.test then ns.Print("%s %s", L.TEST_TAG, e.send[1])
        else done = ns.SendChat(e.send[1], e.send[2], e.send[3]) == true end
    end
    if e.onClick then
        local r = ns.Try(e.onClick, e, done)
        if r == false then done = false end
    end
    if done then QB.Remove(key) end
end

-- /lg test quick: sample "!lg" lines (a click only prints, nothing is sent)
function QB.Test()
    local me = ns.Names.Display(ns.Names.Me())
    local answer = "[LG] [Lionheart Helm]: " .. me .. " (online) · mats ~64g"
    QB.Add({ key = "test-craft", icon = "hammer", test = true, text = "|cffa335ee[Lionheart Helm]|r",
        sub = L.QB_CRAFT_ASKED:format("Salty Brown"), tip = { L.QB_CRAFT_POST_TIP }, send = { answer, "GUILD" }, ttl = 120 })
    QB.Add({ key = "test-whisper", icon = "hammer", test = true, text = "|cff1eff00[Arcanite Rod]|r",
        sub = L.QB_CRAFT_WHISPERED:format("Mar Cha"),
        send = { "[LG] [Arcanite Rod]: " .. me .. " (online)", "WHISPER", "Mar Cha" }, ttl = 120 })
    ns.Print(L.QB_TEST_DONE)
end

-- Show samples on screen (settings page, /lg test quick samples|<kind>): real lines at the
-- bar's spot with each kind's time, sound and click (a click only prints, nothing is sent).
-- kind = nil: every kind that is on. Returns the number of lines added.
function QB.ShowSamples(kind)
    local q = QB.Settings()
    if not q.enabled then ns.Print(L.QK_OFF_PRINT); return 0 end
    local list = {}
    for _, d in ipairs(QB.KINDS) do
        if (kind and d.key == kind) or (not kind and QB.KindOn(d.key) and not (d.ask and q.auto ~= "ask")) then
            for _, e in ipairs(QB.KindSamples(d.key)) do list[#list + 1] = e end
        end
    end
    if #list == 0 then ns.Print(L.QK_PREVIEW_NONE); return 0 end
    QB.RemoveGroup("sample")
    -- added from the last, so the first sample ends up next to the bar's spot
    for i = #list, 1, -1 do
        local e = list[i]
        e.key, e.test, e.group = "sample-" .. e.kind .. "-" .. i, true, "sample"
        QB.Add(e)
    end
    ns.Print(L.QK_SAMPLES_DONE)
    return #list
end

-- /lg test quickkinds: what each kind of line does with the current settings
function QB.TestKinds()
    local q = QB.Settings()
    ns.Print(L.QK_REPORT_HEAD:format(q.enabled and L.YES or L.NO, q.auto == "ask" and L.QB_AUTO_ASK or L.QB_AUTO_SEND, q.ttl,
        L["QK_SIZE_" .. q.size], q.combat and L.YES or L.NO, QB.Docked() and L.YES or L.NO))
    for _, d in ipairs(QB.KINDS) do
        local k = QB.Kind(d.key)
        local on = QB.KindOn(d.key)
        if d.ask and q.auto ~= "ask" then on = false end
        ns.Print(L.QK_REPORT_KIND:format(L[d.title], on and L.YES or L.NO, QB.KindTTL(d.key),
            L["NTF_SOUND_" .. k.sound] or k.sound, k.click == "confirm" and L.QK_CLICK_confirm or L.QK_CLICK_send)
            .. (d.picks and ("  ·  " .. L.QK_PICKS_MAX .. ": " .. k.max) or ""))
    end
end

-- /lg test quickcombat: pretends a fight for 8 s (with "Show in combat" off the bar hides)
function QB.TestCombat()
    QB.fakeCombat = true
    QB.Layout()
    ns.Print(L.QK_COMBAT_TEST:format(QB.Settings().combat and L.YES or L.NO))
    C_Timer.After(8, function() QB.fakeCombat = nil; QB.Layout() end)
end

-- /lg test quicklayout: four sample lines in the current look and what the settings say
function QB.TestLayout()
    local q = QB.Settings()
    for i = 4, 1, -1 do
        QB.Add({ key = "test-layout-" .. i, icon = i % 2 == 0 and "message-circle" or "hammer", test = true,
            text = L.QB_LAYOUT_SAMPLE:format(i), send = { L.QB_LAYOUT_SAMPLE:format(i), "GUILD" }, ttl = 60 })
    end
    local grow = QB.Grow()
    ns.Print(L.QB_LAYOUT_REPORT:format(L["QB_GROW_" .. grow] .. (q.grow == "auto" and " (" .. L.QB_GROW_auto .. ")" or ""),
        L["QB_STYLE_" .. q.style], QB.BarWidth(q), q.gap, q.max,
        q.order == "oldest" and L.QB_ORDER_OLDEST or L.QB_ORDER_NEWEST))
    ns.Print(L.QB_LAYOUT_KINDS:format(q.guild and L.YES or L.NO, q.whisper and L.YES or L.NO, q.craft and L.YES or L.NO))
end

---------------------------------------------------------------------------
-- Anchor and settings
---------------------------------------------------------------------------
ns.On("LG_READY", function()
    holder = ns.Movers.Anchor("quickBar", L.QB_TITLE, { "TOP", "TOP", 0, -330 }, QB.Settings().width, QB.RowH(), nil, {
        icon = "zap", preview = false,   -- shows sample lines of its own in unlock mode
        settings = function() ns.Window.ShowSettings("quick", L.QB_LOOK) end,
        sizes = { { label = L.CD_SCALE, min = 0.6, max = 1.6, step = 0.05, pct = true,
            get = function() return QB.Settings().scale end, set = function(v) QB.Settings().scale = v; QB.Layout(); QB.Changed() end },
            { label = L.QB_WIDTH, min = QB.MIN_W, max = QB.MAX_W, step = 10,
            get = function() return QB.Settings().width end, set = function(v) QB.Settings().width = v; QB.Layout(); QB.Changed() end } },
        extra = { { text = L.NTF_STACK_MOVER, func = function() ns.Window.ShowSettings("notifications", L.NTF_STACK) end } },
        -- moved: "auto" may now grow the other way
        onFollow = function() QB.Layout() end,
    })
    holder:SetFrameStrata("MEDIUM")
    holder:Hide()
    -- sharing the notifications' anchor: no placeholder of its own in unlock mode
    ns.Movers.SetDisabled("quickBar", QB.Docked())
    QB.Layout()
end)
ns.On("LG_MOVERS", function() QB.Layout() end)
ns.On("LG_THEME", function() QB.Layout() end)
-- "Show in combat" off: hide / show again – only when there is something to hide
local function combatChanged()
    if #QB.entries > 0 and QB.Settings().combat == false then QB.Layout() end
end
ns.On("PLAYER_REGEN_DISABLED", combatChanged)
ns.On("PLAYER_REGEN_ENABLED", combatChanged)

-- the settings page's preview follows changes made elsewhere (unlock mode sliders)
function QB.Changed()
    if QB.RefreshPreview then QB.RefreshPreview() end
end

-- Professions › Settings: the options moved to their own page – a short link stays here
function QB.SettingsCard(form)
    local s = form:Section(L.QB_TITLE)
    s:Note(L.QK_MOVED_NOTE, { col = 0, height = 30 })
    s:Buttons({ { L.QK_OPEN_PAGE, function() ns.Window.ShowSettings("quick") end, width = 230, icon = "zap" } }, { col = 0 })
    return s
end
