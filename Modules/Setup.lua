-- Setup assistant (/lg setup): a guided click-through in the look of a
-- setup wizard (a dimmed screen, one centred window: step dots in
-- its top bar, "STEP 2 OF 7", a big centred title, the step, Back / Next with
-- a short note between) – each step a live preview of the element (the
-- real quick actions lines and toast, sample look-alikes for the rest, always
-- with made-up names) and its most important settings. Every switch changes
-- the real setting at once; "More settings…" jumps to the page section.
-- The last step is the summary of what is still open (Setup.Rows); later
-- visits open it directly. At login only a hint toast shows (Setup.Auto).
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Setup = {}
ns.Setup = Setup

-- fixed sizes (the window of the design 2.0): a map header, a row of step
-- pills, the step (STEP_W × STEP_H), the footer with Back / note / Next
local POPUP_W, POPUP_H = 1100, 720
local HEAD_H, PILLS_H, FOOT_H = 122, 48, 72
local SIDE, STEP_PAD = 26, 18
local STEP_W = POPUP_W - 2 * SIDE
local STEP_H = POPUP_H - HEAD_H - PILLS_H - FOOT_H - 2 * STEP_PAD
local BTN_BACK_W, BTN_NEXT_W = 130, 190
local PREVIEW_W = 430
local frame
local textLink   -- (below: a quiet text link)

local function settings() return ns.Database.Settings() end
local function modOn(key) return ns.Database.ModuleOn(key) end
local function isPaladin() local _, c = ns.Call(UnitClass, "player"); return c == "PALADIN" end

-- sample names in every preview (never the player's own)
local SAMPLE = {
    { name = "Salty Orange", class = "MAGE" }, { name = "Salty Pink", class = "PALADIN" },
    { name = "Salty Blue", class = "SHAMAN" }, { name = "Salty Green", class = "HUNTER" },
}
Setup.SAMPLE = SAMPLE
local function sampleName(i) local s = SAMPLE[i]; return "|c" .. ns.ClassHex(s.class) .. s.name .. "|r" end

-- progress of the click-through (account): { step, done = { [key] = true }, finished, hinted }
local function state()
    local s = settings()
    s.setup = s.setup or {}
    s.setup.done = s.setup.done or {}
    return s.setup
end
Setup.State = state

---------------------------------------------------------------------------
-- Checks: what is still open for this character (summary step, login hint)
---------------------------------------------------------------------------
-- each check: state "done" | "open" | "optional", detail text, button (text, fn)
-- step: the assistant step that changes it (the summary row jumps there)
local CHECKS = {
    { key = "version", icon = "circle-arrow-up", title = "SETUP_VERSION",
      check = function()
          local v = ns.Versions and ns.Versions.Available and ns.Versions.Available()
          if v then return "open", L.SETUP_VERSION_OPEN:format(v, ns.version), L.PAGE_VERSIONS, function() ns.Window.Show("versions") end end
          return "done", L.SETUP_VERSION_DONE:format(ns.version)
      end },
    { key = "profs", icon = "scroll-text", title = "SETUP_PROFS", step = "profs", show = function() return modOn("professions") end,
      check = function()
          local PS = ns.ProfSync
          local missing = PS and PS.Missing() or {}
          if #missing > 0 then
              local names = {}
              for _, k in ipairs(missing) do names[#names + 1] = ns.Crafts.ProfName(k) end
              return "open", L.SETUP_PROFS_OPEN:format(table.concat(names, ", ")), L.SETUP_SYNC, function() PS.Show() end
          end
          if PS and #PS.All() == 0 then return "done", L.SETUP_PROFS_NONE end
          return "done", L.SETUP_PROFS_DONE, L.SETUP_SHOW, function() PS.Show() end
      end },
    { key = "main", icon = "users", title = "SETUP_MAIN", step = "chars",
      check = function()
          local me = Names.Me()
          local main = ns.Account and ns.Account.Main and ns.Account.Main()
          local manual = ns.Database.Char().main
          local open = function() Setup.Go("chars") end
          if manual and manual ~= "" then return "done", L.SETUP_MAIN_SET:format(Names.Display(manual)), L.SETUP_GO, open end
          if main and Names.Same(main, me) then return "done", L.SETUP_MAIN_IS, L.SETUP_GO, open end
          if main and ns.Account.Settings().autoAlts then return "done", L.SETUP_MAIN_AUTO:format(Names.Display(main)), L.SETUP_GO, open end
          return "open", L.SETUP_MAIN_OPEN, L.SETUP_GO, open
      end },
    { key = "role", icon = "shield", title = "SETUP_ROLE",
      check = function()
          local v = ns.QoL and ns.QoL.Setting and ns.QoL.Setting() or "auto"
          local open = function() ns.Window.ShowSettings("general", L.ROLE_AUTO) end
          if v == "off" then return "optional", L.SETUP_ROLE_OFF, L.PAGE_GENERAL, open end
          local text = (v == "auto") and L.ROLE_FROM_TALENTS or (L["ROLE_" .. (v == "DAMAGER" and "DAMAGE" or v)] or v)
          return "done", L.SETUP_ROLE_DONE:format(text), L.PAGE_GENERAL, open
      end },
    { key = "bless", icon = "sparkles", title = "SETUP_BLESS", show = function() return modOn("blessings") and isPaladin() and ns.Blessings.Settings().bar end,
      check = function()
          local me = ns.Blessings and ns.Blessings.Me()
          local open = function() ns.Window.Show("blessings") end
          if not (me and next(me.set or {})) then return "open", L.SETUP_BLESS_OPEN, L.PAGE_BLESSINGS, open end
          local n = 0
          for _ in pairs(me.set) do n = n + 1 end
          return "done", L.SETUP_BLESS_DONE:format(n), L.PAGE_BLESSINGS, open
      end },
    { key = "cds", icon = "timer", title = "SETUP_CDS", step = "cds", show = function() return modOn("cooldowns") end,
      check = function()
          local Bars = ns.CooldownBars
          local on = {}
          for _, key in ipairs(Bars and Bars.Keys() or {}) do
              local d = Bars.Display(key)
              if d.enabled then on[#on + 1] = d.name end
          end
          local open = function() Setup.Go("cds") end
          if #on == 0 then return "optional", L.SETUP_CDS_OFF, L.SETUP_GO, open end
          return "done", L.SETUP_CDS_DONE:format(table.concat(on, ", ")), L.SETUP_GO, open
      end },
}
-- the checks show the icon of the page they belong to
do
    local pageOf = { version = "versions", profs = "professions", main = "roster", role = "role", bless = "blessings", cds = "cooldowns" }
    for _, c in ipairs(CHECKS) do c.icon = (pageOf[c.key] and ns.Theme.PageIcon(pageOf[c.key])) or c.icon end
end
Setup.CHECKS = CHECKS

-- current rows: { def, state, detail, button text, fn }
function Setup.Rows(test)
    local out = {}
    for _, def in ipairs(CHECKS) do
        if test or not def.show or def.show() then
            local ok, st, detail, btn, fn = pcall(def.check)
            if not ok then st, detail = "optional", tostring(st) end
            if test then st, detail = "open", L.SETUP_TEST_ROW end
            out[#out + 1] = { def = def, state = st, detail = detail, btn = btn, fn = fn }
        end
    end
    return out
end

function Setup.OpenCount(rows)
    local n = 0
    for _, r in ipairs(rows or Setup.Rows()) do if r.state == "open" then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- Preview helpers (look-alikes from the UI kit, so they follow the theme)
---------------------------------------------------------------------------
local function caption(parent, text)
    local fs = UI.Text(parent, 11, "muted", nil, nil, true)
    fs:SetText(ns.Upper(text))
    return fs
end

local function darkBox(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    f:SetBackdropColor(0, 0, 0, 0.22)
    f:SetBackdropBorderColor(1, 1, 1, 0.08)
    return f
end

local function spellIcon(id, fallback)
    local tex = C_Spell and C_Spell.GetSpellTexture and ns.Call(C_Spell.GetSpellTexture, id)
    if not tex and GetSpellTexture then tex = ns.Call(GetSpellTexture, id) end
    return tex or fallback or 134400
end

local function itemIcon(id, fallback)
    local tex = C_Item and C_Item.GetItemIconByID and ns.Call(C_Item.GetItemIconByID, id)
    if not tex and GetItemIcon then tex = ns.Call(GetItemIcon, id) end
    return tex or fallback or 134400
end

-- a small copy of the main window: sidebar, page title, three striped rows
local function miniWindow(parent)
    local f = UI.Panel(parent, "bg", "borderDim")
    f:SetSize(290, 168)
    local side = UI.Fill(f, "sidebar", "BORDER")
    side:SetPoint("TOPLEFT", 1, -1); side:SetPoint("BOTTOMLEFT", 1, 1); side:SetWidth(70)
    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ns.media .. "logo"); logo:SetSize(26, 26); logo:SetPoint("TOPLEFT", 8, -8)
    for i = 1, 5 do
        local bar = UI.Fill(f, i == 2 and "accent" or "borderDim", "ARTWORK")
        bar:SetSize(i == 2 and 40 or 46, 5)
        bar:SetPoint("TOPLEFT", 10, -44 - (i - 1) * 16)
        if i == 2 then
            local sel = UI.Fill(f, "accent", "ARTWORK")
            sel:SetSize(3, 14); sel:SetPoint("TOPLEFT", 1, -39 - (i - 1) * 16)
        end
    end
    local head = UI.Fill(f, "header", "BORDER")
    head:SetPoint("TOPLEFT", 71, -1); head:SetPoint("TOPRIGHT", -1, -1); head:SetHeight(38)
    local title = UI.Text(f, 18, "text", nil, nil, true)
    title:SetPoint("TOPLEFT", 84, -10)
    title:SetText(L.PAGE_ROSTER)
    for i = 1, 3 do
        local y = -48 - (i - 1) * 26
        local row = f:CreateTexture(nil, "BORDER")
        row:SetTexture(Theme.WHITE)
        row:SetVertexColor(0, 0, 0, i % 2 == 1 and 0.1 or 0.2)
        row:SetPoint("TOPLEFT", 80, y); row:SetPoint("TOPRIGHT", -10, y); row:SetHeight(24)
        local name = UI.Text(f, 12, "text")
        name:SetPoint("LEFT", row, "LEFT", 8, 0)
        name:SetText(sampleName(i))
        local tog = UI.Panel(f, "accentDim", "accent")
        tog:SetSize(24, 12)
        tog:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        local knob = UI.Fill(tog, "accent", "ARTWORK")
        knob:SetSize(8, 8); knob:SetPoint("RIGHT", -2, 0)
    end
    return f
end

-- the colour themes as swatches (click: switch the theme)
local function swatches(parent, onPick)
    local holder = CreateFrame("Frame", nil, parent)
    holder.buttons = {}
    for i, p in ipairs(Theme.Presets()) do
        local b = CreateFrame("Button", nil, holder, "BackdropTemplate")
        b:SetSize(28, 28)
        b:SetPoint("TOPLEFT", ((i - 1) % 9) * 34, -math.floor((i - 1) / 9) * 34)
        b:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
        local a = p.colors.accent
        b:SetBackdropColor(a[1], a[2], a[3], 1)
        b.key = p.key
        b:SetScript("OnClick", function() Theme.SetPreset(p.key); if onPick then onPick() end end)
        b:SetScript("OnEnter", function(self) UI.Tooltip(self, p.name, { p.desc or "" }) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        holder.buttons[i] = b
    end
    function holder:Refresh()
        local cur = Theme.ActiveKey()
        for _, b in ipairs(self.buttons) do
            if b.key == cur then b:SetBackdropBorderColor(1, 1, 1, 1) else b:SetBackdropBorderColor(0, 0, 0, 0.6) end
        end
    end
    holder:SetSize(9 * 34, 28)
    return holder
end

---------------------------------------------------------------------------
-- Steps: build(pane) fills pane.preview (left) and pane.form (right);
-- refresh(pane) updates the preview after a change.
---------------------------------------------------------------------------
local STEPS
local function refreshCurrent() if frame and frame:IsShown() then Setup.Update() end end

local function placeButton(text)
    return { text or L.SETUP_PLACE, function() Setup.Place() end, width = 150, icon = "move", tip = L.SETUP_PLACE_TIP }
end

---------------------------------------------------------------------------
-- Pick lists (the wizard's module step): one card per group, a checkbox per
-- line, "n / m" in the card's corner, "Check all | Uncheck all" above.
-- groups = { { title, rows = { { name, tip, get, set } } } } – every click
-- changes the real setting at once.
---------------------------------------------------------------------------
local function checkCards(p, groups)
    local GAP, LINKS_H, HEAD = 16, 34, 50
    local cols = math.max(1, #groups)
    local cardW = math.floor((STEP_W - (cols - 1) * GAP) / cols)
    local maxRows = 1
    for _, g in ipairs(groups) do if #g.rows > maxRows then maxRows = #g.rows end end
    local rowH = math.min(40, math.floor((STEP_H - LINKS_H - HEAD - 14) / maxRows))
    local cardH = HEAD + maxRows * rowH + 12
    local top = math.max(0, math.floor((STEP_H - LINKS_H - cardH) / 2))
    local rows, cards = {}, {}

    local function paintRow(r)
        local on = r.def.get() and true or false
        local ar, ag, ab = Theme.Color("accent")
        r.check:SetShown(on)
        r.check:SetBackdropColor(ar, ag, ab, 1)
        r.box:SetBackdropColor(0.06, 0.06, 0.06, 1)
        if on then r.box:SetBackdropBorderColor(ar, ag, ab, 0.9) else r.box:SetBackdropBorderColor(1, 1, 1, 0.25) end
        r.name:SetTextColor(1, 1, 1, on and (r.hot and 1 or 0.92) or (r.hot and 0.75 or 0.5))
    end
    local function paintAll()
        for _, r in ipairs(rows) do paintRow(r) end
        for _, c in ipairs(cards) do
            local n = 0
            for _, r in ipairs(c.rows) do if r.def.get() then n = n + 1 end end
            c.count:SetText(("%d / %d"):format(n, #c.rows))
            local ar, ag, ab = Theme.Color("accent")
            c.head:SetTextColor(ar, ag, ab, 0.95)
            c.accent:SetVertexColor(ar, ag, ab, 0.6)
        end
    end

    local links = CreateFrame("Frame", nil, p)
    links:SetSize(STEP_W, 20)
    links:SetPoint("TOP", p, "TOP", 0, -top)
    local div = links:CreateTexture(nil, "OVERLAY")
    div:SetColorTexture(1, 1, 1, 0.18)
    div:SetSize(1, 12)
    div:SetPoint("CENTER")
    local function setAll(on)
        for _, r in ipairs(rows) do if (r.def.get() and true or false) ~= on then ns.Safe(r.def.set, on) end end
        paintAll()
    end
    local checkAll = textLink(links, L.SETUP_CHECK_ALL, function() setAll(true) end)
    checkAll:SetPoint("RIGHT", div, "LEFT", -10, 0)
    local uncheckAll = textLink(links, L.SETUP_UNCHECK_ALL, function() setAll(false) end)
    uncheckAll:SetPoint("LEFT", div, "RIGHT", 10, 0)

    for ci, g in ipairs(groups) do
        local card = CreateFrame("Frame", nil, p)
        card:SetSize(cardW, cardH)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", (ci - 1) * (cardW + GAP), -(top + LINKS_H))
        UI.Round(card, 3)
        card:SetBackdropColor(0.098, 0.090, 0.084, 1)
        card:SetBackdropBorderColor(1, 1, 1, 0.10)
        local c = { rows = {} }
        -- a thin accent line along the top edge
        c.accent = card:CreateTexture(nil, "ARTWORK")
        c.accent:SetTexture(Theme.WHITE)
        c.accent:SetPoint("TOPLEFT", 6, 0); c.accent:SetPoint("TOPRIGHT", -6, 0); c.accent:SetHeight(2)
        c.head = UI.Text(card, 15, "accent", "LEFT", nil, true)
        c.head:SetPoint("TOPLEFT", 16, -18)
        c.head:SetPoint("RIGHT", card, "RIGHT", -60, 0)
        c.head:SetText(g.title)
        c.count = UI.Text(card, 12, "text", "RIGHT")
        c.count:SetTextColor(1, 1, 1, 0.35)
        c.count:SetPoint("TOPRIGHT", -16, -20)
        local line = card:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 1, 1, 0.06)
        line:SetSize(cardW - 24, 1)
        line:SetPoint("TOP", card, "TOP", 0, -(HEAD - 6))
        cards[#cards + 1] = c
        for ri, def in ipairs(g.rows) do
            local b = CreateFrame("Button", nil, card)
            b:SetSize(cardW - 12, rowH - 4)
            b:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -(HEAD + (ri - 1) * rowH))
            local hov = UI.RoundFill(b, 3)
            hov:SetAllPoints()
            hov:SetBackdropColor(1, 1, 1, 0.035)
            hov:Hide()
            local r = { def = def }
            r.box = CreateFrame("Frame", nil, b)
            r.box:SetSize(18, 18)
            r.box:SetPoint("LEFT", 10, 0)
            UI.Round(r.box, 3)
            r.check = UI.RoundFill(r.box, 1)
            r.check:SetPoint("TOPLEFT", 3, -3); r.check:SetPoint("BOTTOMRIGHT", -3, 3)
            r.name = UI.Text(b, 15, "text", "LEFT")
            r.name:SetPoint("LEFT", 38, 0)
            r.name:SetPoint("RIGHT", b, "RIGHT", -8, 0)
            r.name:SetText(def.name)
            b:SetScript("OnClick", function()
                ns.Safe(def.set, not def.get())
                paintAll()
            end)
            b:SetScript("OnEnter", function(self)
                r.hot = true; hov:Show(); paintRow(r)
                if def.tip then UI.Tooltip(self, def.name, { def.tip }) end
            end)
            b:SetScript("OnLeave", function()
                r.hot = nil; hov:Hide(); paintRow(r)
                GameTooltip:Hide()
            end)
            rows[#rows + 1] = r
            c.rows[#c.rows + 1] = r
        end
    end
    p.paintChecks = paintAll
    paintAll()
end

-- the modules, grouped as in the menu: the same list (and switches) as the Modules page
local function titleCase(t) return (tostring(t or ""):lower():gsub("(%a)([%w']*)", function(a, r) return a:upper() .. r end)) end

-- the three paces of motion side by side, each playing its own preview
local function motionCards(p)
    local GAP = 14
    local CARD_H = 64 + UI.MOTION_GRID_H + 70 + 52
    local cw = math.floor((STEP_W - 2 * GAP) / 3)
    local top = math.max(22, math.floor((STEP_H - CARD_H) / 2))
    p.cards = {}
    for i, key in ipairs({ "off", "relaxed", "snappy" }) do
        local up = key:upper()
        local card = CreateFrame("Frame", nil, p)
        card:SetSize(cw, CARD_H)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (cw + GAP), -top)
        UI.Round(card, 3)
        card.inUse = UI.Text(p, 11, "accent", "CENTER", nil, true)
        card.inUse:SetPoint("BOTTOM", card, "TOP", 0, 6)
        card.inUse:SetText(ns.Upper(L.MOTION_IN_USE))
        card.title = UI.Text(card, 17, "text", "CENTER", nil, true)
        card.title:SetPoint("TOP", 0, -16)
        card.title:SetText(L["MOTION_" .. up])
        card.sub = UI.Text(card, 10, "muted", "CENTER", nil, true)
        card.sub:SetPoint("TOP", card.title, "BOTTOM", 0, -4)
        card.sub:SetText(ns.Upper(L["MOTION_" .. up .. "_SUB"]))
        local stage = CreateFrame("Frame", nil, card)
        UI.Round(stage, 3)
        stage:SetBackdropColor(0, 0, 0, 0.45)
        stage:SetBackdropBorderColor(1, 1, 1, 0.06)
        stage:SetPoint("TOPLEFT", 14, -64); stage:SetPoint("TOPRIGHT", -14, -64)
        stage:SetHeight(UI.MOTION_GRID_H)
        card.preview = UI.MotionPreview(stage, key, true)
        card.preview:SetPoint("TOPLEFT", 0, -4); card.preview:SetPoint("TOPRIGHT", 0, -4)
        card.desc = UI.Text(card, 11, "textDim", "CENTER")
        card.desc:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 6, -12)
        card.desc:SetPoint("TOPRIGHT", stage, "BOTTOMRIGHT", -6, -12)
        card.desc:SetWordWrap(true)
        if card.desc.SetMaxLines then card.desc:SetMaxLines(3) end
        card.desc:SetText(L["MOTION_" .. up .. "_DESC"])
        card.use = UI.Button(card, L.MOTION_USE, 120, 32, function()
            settings().theme.motion = key
            for _, c in ipairs(p.cards) do c.Refresh() end
        end)
        card.use:SetPoint("BOTTOMLEFT", 14, 14); card.use:SetPoint("BOTTOMRIGHT", -14, 14)
        function card.Refresh()
            local on = UI.Motion.Preset() == key
            local r, g, b = Theme.Color("accent")
            card:SetBackdropColor(0.098, 0.090, 0.084, 1)
            if on then card:SetBackdropBorderColor(r, g, b, 1) else card:SetBackdropBorderColor(1, 1, 1, 0.12) end
            card.inUse:SetShown(on)
            card.title:SetTextColor(Theme.Color(on and "accent" or "text"))
            card.sub:SetTextColor(Theme.Color(on and "accent" or "muted"))
            card.use:SetText(on and L.MOTION_IN_USE or L.MOTION_USE)
            card.use.lgAccent = on
            card.use:SetEnabled(not on)
            UI.PaintButton(card.use, false)
        end
        card.Refresh()
        p.cards[i] = card
    end
end

-- the two looks side by side (Modern / Classic), each with a small window drawn
-- in its own style (not in the one in use), like the motion cards
local function presetColors(key)
    for _, pr in ipairs(Theme.PRESETS) do if pr.key == key then return pr.colors end end
end
local function styleSample(stage, style)
    local SH = ns.media .. "Shapes\\"
    local c = presetColors(style == "classic" and "classic" or Theme.ModernPreset()) or {}
    local function col(t, key, a)
        local v = c[key] or { 0.1, 0.1, 0.1 }
        t:SetVertexColor(v[1], v[2], v[3], a or 1)
    end
    local function tex(layer, path)
        local t = stage:CreateTexture(nil, layer)
        t:SetTexture(path or Theme.WHITE)
        return t
    end
    local bg = tex("BACKGROUND", style == "classic" and (SH .. "classic-leather") or nil)
    bg:SetAllPoints()
    if style == "classic" then bg:SetVertexColor(1, 1, 1, 1) else col(bg, "bg") end
    local side = tex("BORDER", style == "classic" and (SH .. "classic-leather") or nil)
    side:SetPoint("TOPLEFT", 4, -4); side:SetPoint("BOTTOMLEFT", 4, 4); side:SetWidth(44)
    if style == "classic" then side:SetVertexColor(0.7, 0.62, 0.55, 1) else col(side, "sidebar") end
    for i = 1, 4 do
        local bar = tex("ARTWORK")
        bar:SetSize(i == 2 and 26 or 30, 4)
        bar:SetPoint("TOPLEFT", 11, -14 - (i - 1) * 13)
        col(bar, i == 2 and "accent" or "borderDim")
    end
    local panel = tex("BORDER", style == "classic" and (SH .. "classic-paper") or nil)
    panel:SetPoint("TOPLEFT", 56, -10); panel:SetPoint("BOTTOMRIGHT", -8, 8)
    if style == "classic" then panel:SetVertexColor(1, 1, 1, 1) else col(panel, "panel") end
    for i = 1, 3 do
        local row = tex("ARTWORK")
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -10 - (i - 1) * 18)
        row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -30, -10 - (i - 1) * 18)
        row:SetHeight(5)
        if style == "classic" then row:SetVertexColor(0.35, 0.24, 0.14, 0.55) else col(row, "textDim", 0.5) end
        local dot = tex("ARTWORK")
        dot:SetSize(14, 7)
        dot:SetPoint("LEFT", row, "RIGHT", 8, 0)
        col(dot, "accent")
    end
    if style == "classic" then
        local corner = tex("OVERLAY", SH .. "classic-corner")
        corner:SetSize(18, 18); corner:SetPoint("TOPLEFT", 0, 0)
        local corner2 = tex("OVERLAY", SH .. "classic-corner")
        corner2:SetSize(18, 18); corner2:SetPoint("BOTTOMRIGHT", 0, 0); corner2:SetTexCoord(1, 0, 1, 0)
    end
end
local function styleCards(p)
    local GAP = 24
    local CARD_H = 64 + 120 + 70 + 52
    local cw = math.min(320, math.floor((STEP_W - GAP) / 2))
    local left = math.floor((STEP_W - (2 * cw + GAP)) / 2)
    local top = math.max(22, math.floor((STEP_H - CARD_H) / 2))
    p.cards = {}
    for i, key in ipairs({ "modern", "classic" }) do
        local up = key:upper()
        local card = CreateFrame("Frame", nil, p)
        card:SetSize(cw, CARD_H)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", left + (i - 1) * (cw + GAP), -top)
        UI.Round(card, 3)
        card.inUse = UI.Text(p, 11, "accent", "CENTER", nil, true)
        card.inUse:SetPoint("BOTTOM", card, "TOP", 0, 6)
        card.inUse:SetText(ns.Upper(L.MOTION_IN_USE))
        card.title = UI.Text(card, 17, "text", "CENTER", nil, true)
        card.title:SetPoint("TOP", 0, -16)
        card.title:SetText(L["APP_LOOK_" .. up])
        card.sub = UI.Text(card, 10, "muted", "CENTER", nil, true)
        card.sub:SetPoint("TOP", card.title, "BOTTOM", 0, -4)
        card.sub:SetText(ns.Upper(L["SETUP_STYLE_" .. up .. "_SUB"]))
        local stage = CreateFrame("Frame", nil, card)
        stage:SetPoint("TOPLEFT", 14, -64); stage:SetPoint("TOPRIGHT", -14, -64)
        stage:SetHeight(120)
        styleSample(stage, key)
        card.desc = UI.Text(card, 11, "textDim", "CENTER")
        card.desc:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 6, -12)
        card.desc:SetPoint("TOPRIGHT", stage, "BOTTOMRIGHT", -6, -12)
        card.desc:SetWordWrap(true)
        if card.desc.SetMaxLines then card.desc:SetMaxLines(3) end
        card.desc:SetText(L["SETUP_STYLE_" .. up .. "_DESC"])
        card.use = UI.Button(card, L.MOTION_USE, 120, 32, function()
            Theme.SetStyle(key)
            for _, c in ipairs(p.cards) do c.Refresh() end
        end)
        card.use:SetPoint("BOTTOMLEFT", 14, 14); card.use:SetPoint("BOTTOMRIGHT", -14, 14)
        function card.Refresh()
            local on = Theme.Style() == key
            local r, g, b = Theme.Color("accent")
            card:SetBackdropColor(0.098, 0.090, 0.084, 1)
            if on then card:SetBackdropBorderColor(r, g, b, 1) else card:SetBackdropBorderColor(1, 1, 1, 0.12) end
            card.inUse:SetShown(on)
            card.title:SetTextColor(Theme.Color(on and "accent" or "text"))
            card.sub:SetTextColor(Theme.Color(on and "accent" or "muted"))
            card.use:SetText(on and L.MOTION_IN_USE or L.MOTION_USE)
            card.use.lgAccent = on
            card.use:SetEnabled(not on)
            UI.PaintButton(card.use, false)
        end
        card.Refresh()
        p.cards[i] = card
    end
end

---------------------------------------------------------------------------
-- Step 1: pick what you want – everything starts off. Four cards (guild,
-- raid tools, personal, extras) with a switch per module, "n / m" in each
-- card's corner; above them a quick pick (raider, officer, crafter,
-- everything, nothing) and how many are on. Every click changes the real
-- switch at once (the same as the Modules page).
---------------------------------------------------------------------------
local PICK_GROUPS = {
    { title = "SECTION_GUILD", keys = { "feed", "community", "achievements" } },
    { title = "SECTION_RAID", keys = { "cooldowns", "council", "blessings", "readycheck", "attune", "macros" } },
    { title = "SETUP_GROUP_ME", keys = { "professions", "stats", "runs" } },
    { title = "SETUP_MOD_EXTRAS", keys = { "toasts", "notifylog", "quickbar", "tooltips", "greet", "bugs", "features" } },
}
-- the quick picks: the modules each one switches on (all others off)
local PRESETS = {
    { key = "raider", keys = { "cooldowns", "council", "readycheck", "attune", "feed", "achievements", "tooltips", "notifylog", "toasts", "blessings" } },
    { key = "officer", keys = { "cooldowns", "council", "readycheck", "attune", "feed", "community", "tooltips", "notifylog", "toasts", "bugs", "features", "blessings" } },
    { key = "crafter", keys = { "professions", "quickbar", "tooltips", "feed", "toasts" } },
    { key = "all" }, { key = "none" },
}
Setup.PRESETS = PRESETS

-- one switch of step 1: a module, or the pop-up notifications (settings.toasts)
local function pickDef(key)
    if key == "toasts" then
        return { key = key, name = L.SETUP_TOASTS_ROW, desc = L.SETUP_TOASTS_ROW_SUB, icon = Theme.PageIcon("notifications") or "bell",
            get = function() return settings().toasts and true or false end,
            set = function(v) settings().toasts = v and true or false end }
    end
    -- (loot council and professions are always on: not picked)
    if ns.Database.ModuleRequired(key) then return nil end
    local m
    for _, x in ipairs(ns.MODULE_LIST or {}) do if x.key == key then m = x end end
    if not m then return nil end
    local up = key:upper()
    return { key = key, name = L["PAGE_" .. up] or L["MOD_" .. up] or key, desc = L["SETUP_MOD_" .. up .. "_SUB"] or "",
        tip = L["MOD_" .. up .. "_TEXT"], icon = (m.page and Theme.PageIcon(m.page)) or Theme.PageIcon(key) or m.icon,
        -- (the switch as picked: a module in its own folder loads after the reload at the end)
        get = function() return ns.Database.ModuleWanted(key) end, set = function(v) ns.Database.SetModule(key, v) end }
end

function Setup.ApplyPreset(key)
    local want = {}
    for _, p in ipairs(PRESETS) do
        if p.key == key then for _, k in ipairs(p.keys or {}) do want[k] = true end end
    end
    for _, g in ipairs(PICK_GROUPS) do
        for _, k in ipairs(g.keys) do
            local d = pickDef(k)
            if d then
                local on = key == "all" or (key ~= "none" and want[k] == true)
                if k == "blessings" and key ~= "all" and key ~= "none" then on = on and isPaladin() end
                if (d.get() and true or false) ~= on then ns.Safe(d.set, on) end
            end
        end
    end
end

local function moduleCards(p)
    local GAP, TOP, HEAD = 10, 44, 40
    local cols = #PICK_GROUPS
    local cardW = math.floor((STEP_W - (cols - 1) * GAP) / cols)
    local maxRows = 1
    for _, g in ipairs(PICK_GROUPS) do maxRows = math.max(maxRows, #g.keys) end
    local rowH = math.min(50, math.floor((STEP_H - TOP - HEAD - 8) / maxRows))
    local rows, cards = {}, {}

    -- quick pick
    local cap = UI.Text(p, 12, "muted", "LEFT", nil, true)
    cap:SetPoint("TOPLEFT", 0, -9)
    cap:SetText(ns.Upper(L.SETUP_QUICK_PICK))
    local pills, x = {}, (cap:GetStringWidth() or 80) + 14
    for i, pr in ipairs(PRESETS) do
        local b = UI.Button(p, L["SETUP_PRESET_" .. pr.key:upper()], 60, 30, function()
            Setup.ApplyPreset(pr.key)
            p.paintChecks()
        end)
        b:SetPoint("TOPLEFT", x, 0)
        b.tip = { L["SETUP_PRESET_" .. pr.key:upper() .. "_TIP"] }
        b.preset = pr
        x = x + b:GetWidth() + 6
        pills[i] = b
    end
    local count = UI.Text(p, 13.5, "textDim", "RIGHT", nil, true)
    count:SetPoint("TOPRIGHT", 0, -8)

    local function paintRow(r)
        local on = r.def.get() and true or false
        r.toggle:Refresh()
        r.name:SetTextColor(1, 1, 1, on and 1 or (r.hot and 0.85 or 0.7))
        r.icon:SetAlpha(on and 0.95 or 0.55)
    end
    local function paintAll()
        local n, total = 0, 0
        for _, r in ipairs(rows) do paintRow(r); total = total + 1; if r.def.get() then n = n + 1 end end
        for _, c in ipairs(cards) do
            local k = 0
            for _, r in ipairs(c.rows) do if r.def.get() then k = k + 1 end end
            c.count:SetText(("%d / %d"):format(k, #c.rows))
        end
        count:SetText(L.SETUP_PICK_COUNT:format(n, total))
        -- the quick pick that matches the switches exactly is marked
        for _, b in ipairs(pills) do
            local want = {}
            for _, k in ipairs(b.preset.keys or {}) do want[k] = true end
            local same = true
            for _, r in ipairs(rows) do
                local w = b.preset.key == "all" or (b.preset.key ~= "none" and want[r.def.key] == true)
                if r.def.key == "blessings" and b.preset.keys then w = w and isPaladin() end
                if (r.def.get() and true or false) ~= w then same = false end
            end
            b.lgAccent = same
            UI.PaintButton(b, false)
        end
    end

    for ci, g in ipairs(PICK_GROUPS) do
        local card = UI.Card(p, 3)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", (ci - 1) * (cardW + GAP), -TOP)
        local c = { rows = {} }
        c.head = UI.Text(card, 12, "accent", "LEFT", nil, true)
        c.head:SetPoint("TOPLEFT", 14, -14)
        c.head:SetText(ns.Upper(titleCase(L[g.title])))
        c.count = UI.Text(card, 12.5, "textDim", "RIGHT", nil, true)
        c.count:SetPoint("TOPRIGHT", -14, -14)
        cards[#cards + 1] = c
        local y = HEAD
        for _, key in ipairs(g.keys) do
            local def = pickDef(key)
            if def then
                local b = CreateFrame("Button", nil, card)
                b:SetPoint("TOPLEFT", 1, -y)
                b:SetPoint("TOPRIGHT", -1, -y)
                b:SetHeight(rowH)
                local sep = b:CreateTexture(nil, "ARTWORK")
                sep:SetColorTexture(0, 0, 0, 0.35)
                sep:SetPoint("TOPLEFT", 0, 0); sep:SetPoint("TOPRIGHT", 0, 0); sep:SetHeight(1)
                local hov = b:CreateTexture(nil, "BACKGROUND")
                hov:SetColorTexture(1, 1, 1, 0.03)
                hov:SetAllPoints()
                hov:Hide()
                local r = { def = def }
                r.icon = b:CreateTexture(nil, "ARTWORK")
                r.icon:SetSize(20, 20)
                r.icon:SetPoint("LEFT", 13, 0)
                Theme.SetIcon(r.icon, def.icon)
                r.name = UI.Text(b, 14, "text", "LEFT", nil, true)
                r.name:SetPoint("TOPLEFT", 43, -(rowH / 2 - (def.desc ~= "" and 15 or 7)))
                r.name:SetWidth(cardW - 43 - 56)
                r.name:SetWordWrap(false)
                r.name:SetText(def.name)
                r.desc = UI.Text(b, 11.5, "muted", "LEFT")
                r.desc:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
                r.desc:SetWidth(cardW - 43 - 56)
                r.desc:SetWordWrap(false)
                r.desc:SetText(def.desc)
                r.toggle = UI.Toggle(b, def.get, function(v) ns.Safe(def.set, v); paintAll() end)
                r.toggle:SetPoint("RIGHT", -12, 0)
                b:SetScript("OnClick", function()
                    ns.Safe(def.set, not def.get())
                    paintAll()
                end)
                b:SetScript("OnEnter", function(self)
                    r.hot = true; hov:Show(); paintRow(r)
                    if def.tip then UI.Tooltip(self, def.name, { def.tip }) end
                end)
                b:SetScript("OnLeave", function()
                    r.hot = nil; hov:Hide(); paintRow(r)
                    GameTooltip:Hide()
                end)
                rows[#rows + 1] = r
                c.rows[#c.rows + 1] = r
                y = y + rowH
            end
        end
        card:SetSize(cardW, y + 6)
    end
    p.paintChecks = paintAll
    paintAll()
end

-- the four role presets side by side: one click applies (your setup is backed up first)
local function roleCards(p)
    local Pre = ns.Presets
    local GAP = 14
    local CARD_H = 196
    local cw = math.floor((STEP_W - 3 * GAP) / 4)
    local top = math.max(22, math.floor((STEP_H - CARD_H - 30) / 2))
    p.cards = {}
    for i, key in ipairs(Pre.ORDER) do
        local up = key:upper()
        local card = CreateFrame("Frame", nil, p)
        card:SetSize(cw, CARD_H)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (cw + GAP), -top)
        UI.Round(card, 3)
        card.tag = UI.Text(p, 11, "accent", "CENTER", nil, true)
        card.tag:SetPoint("BOTTOM", card, "TOP", 0, 6)
        card.icon = UI.Icon(card, Pre.ICON[key], 26, "accent")
        card.icon:SetPoint("TOP", 0, -20)
        card.title = UI.Text(card, 16, "text", "CENTER", nil, true)
        card.title:SetPoint("TOP", card.icon, "BOTTOM", 0, -10)
        card.title:SetText(L["PRE_" .. up])
        card.desc = UI.Text(card, 11, "textDim", "CENTER")
        card.desc:SetPoint("TOPLEFT", 12, -92); card.desc:SetPoint("TOPRIGHT", -12, -92)
        card.desc:SetWordWrap(true)
        card.desc:SetText(L["PRE_SUB_" .. up])
        card.use = UI.Button(card, L.SETUP_ROLE_USE, 120, 32, function() Pre.Apply(key); for _, c in ipairs(p.cards) do c.Refresh() end end)
        card.use:SetPoint("BOTTOMLEFT", 12, 12); card.use:SetPoint("BOTTOMRIGHT", -12, 12)
        function card.Refresh()
            local on = Pre.Settings().key == key
            local talent = Pre.TalentRole() == key
            local r, g, b = Theme.Color("accent")
            card:SetBackdropColor(0.098, 0.090, 0.084, 1)
            if on then card:SetBackdropBorderColor(r, g, b, 1) else card:SetBackdropBorderColor(1, 1, 1, 0.12) end
            card.tag:SetText(ns.Upper(on and L.MOTION_IN_USE or (talent and L.PP_FROM_TALENTS_TAG or "")))
            card.title:SetTextColor(Theme.Color(on and "accent" or "text"))
            card.use:SetText(on and L.MOTION_IN_USE or L.SETUP_ROLE_USE)
            card.use.lgAccent = on
            card.use:SetEnabled(not on)
            UI.PaintButton(card.use, false)
        end
        card.Refresh()
        p.cards[i] = card
    end
    p.note = UI.Text(p, 11, "muted", "CENTER")
    p.note:SetPoint("TOP", p.cards[1], "BOTTOM", 0, -16)
    p.note:SetPoint("LEFT", p, "LEFT"); p.note:SetPoint("RIGHT", p, "RIGHT")
    p.note:SetText(L.SETUP_ROLE_NOTE)
end

STEPS = {
    { key = "modules", title = "SETUP_STEP_MODULES", head = "SETUP_HEAD_MODULES", more = { "modules" }, full = true,
      build = moduleCards,
      refresh = function(p) p.paintChecks() end },

    { key = "style", title = "SETUP_STEP_STYLE", head = "SETUP_HEAD_STYLE", more = { "appearance" }, full = true,
      build = styleCards,
      refresh = function(p) for _, c in ipairs(p.cards) do c.Refresh() end end },

    { key = "look", title = "SETUP_STEP_LOOK", head = "SETUP_HEAD_LOOK", more = { "appearance", L.SET_LOOK },
      build = function(p)
          p.win = miniWindow(p.preview)
          p.win:SetPoint("TOP", 0, -40)
          p.sw = swatches(p.preview, refreshCurrent)
          p.sw:SetPoint("TOP", p.win, "BOTTOM", 0, -26)
          p.swHint = UI.Text(p.preview, 11, "muted", "CENTER")
          p.swHint:SetPoint("TOP", p.sw, "BOTTOM", 0, -8)
          p.swHint:SetText(L.SETUP_SWATCH_HINT)
          local theme = settings().theme
          local s = p.form:Section(L.SETUP_SEC_LOOK)
          s:Dropdown(L.SET_THEME, function()
              local list = {}
              for _, pr in ipairs(Theme.Presets()) do list[#list + 1] = { value = pr.key, text = Theme.PresetLabel(pr) } end
              return list
          end, function() return Theme.ActiveKey() end, function(v) Theme.SetPreset(v); refreshCurrent() end, { width = 220 })
          s:Slider(L.SCALE, 0.75, 2, 0.05, function() return theme.windowScale or 1 end,
              function(v) theme.windowScale = math.min(v, ns.Window.MaxScale()); ns.Window.ApplyLook(); refreshCurrent() end,
              { defer = true, fmt = function(v) return ("%d%%"):format(v * 100 + 0.5) end, tip = L.SETUP_SCALE_TIP })
          -- font of the addon's own texts (Expressway by default); other fonts stay as they are
          local f = p.form:Section(L.SETUP_SEC_FONT)
          f:Dropdown(L.FONT, function() return Theme.Fonts() end, function() return theme.font or "Expressway" end,
              function(v) theme.font = v; Theme.Apply(); refreshCurrent() end, { width = 220, tip = L.SETUP_FONT_TIP })
          f:Slider(L.SET_FONT_SCALE, 0.8, 1.4, 0.05, function() return theme.fontScale or 1 end,
              function(v) theme.fontScale = v; ns.Debounce("theme-font", 0.25, function() Theme.Apply(true) end) end,
              { defer = true, fmt = function(v) return ("%d%%"):format(v * 100 + 0.5) end })
          local snd = p.form:Section(L.SETUP_SEC_SOUND)
          snd:Slider(L.SOUND_VOLUME, 0, 100, 5, function() return ns.SoundVolume() end,
              function(v) settings().soundVolume = v end,
              { tip = L.SOUND_VOLUME_TIP, fmt = function(v) return v == 0 and L.SOUND_OFF or (v .. " %") end })
          snd:Buttons({ { L.SOUND_TEST, function() ns.Sound("milestone") end, width = 170, icon = "sparkles" } })
      end,
      refresh = function(p)
          p.sw:Refresh()
          p.win:SetScale(math.max(0.7, math.min(1.15, settings().theme.windowScale or 1)))
      end },

    { key = "motion", title = "SETUP_STEP_MOTION", head = "SETUP_HEAD_MOTION", more = { "appearance", L.SET_MOTION }, full = true,
      build = motionCards,
      refresh = function(p) for _, c in ipairs(p.cards) do c.Refresh() end end },

    { key = "chars", title = "SETUP_STEP_CHARS", head = "SETUP_HEAD_CHARS", more = { "general", L.SET_CHARACTERS },
      build = function(p)
          p.cap = caption(p.preview, L.SETUP_CHARS_PICK)
          p.cap:SetPoint("TOPLEFT", 16, -40)
          p.charRows = {}
          local s = p.form:Section(L.SET_CHARACTERS)
          s:Toggle(L.SET_AUTO_ALTS, function() return ns.Account.Settings().autoAlts end,
              function(v) ns.Account.Settings().autoAlts = v; ns.Profile.Update(true); refreshCurrent() end, { tip = L.SET_AUTO_ALTS_TIP })
          s:Info(L.SETUP_MAIN, function()
              local main = ns.Account.Main()
              return main and Names.Display(main) or L.SETUP_MAIN_NONE
          end, { labelWidth = 110 })
          s:Note(L.SETUP_CHARS_NOTE, { height = 30 })
      end,
      refresh = function(p)
          local st = ns.Account.Settings()
          local main = ns.Account.Main()
          local list = {}
          for key, c in pairs(ns.db.chars or {}) do
              if key ~= "_" and c.name then list[#list + 1] = { key = key, name = c.name, c = c.c, l = c.l, guild = c.guild } end
          end
          table.sort(list, function(a, b) if (a.l or 0) ~= (b.l or 0) then return (a.l or 0) > (b.l or 0) end return a.key < b.key end)
          -- first line: automatic choice
          table.insert(list, 1, { auto = true })
          for i = 1, math.min(#list, 7) do
              local e = list[i]
              local r = p.charRows[i]
              if not r then
                  r = CreateFrame("Button", nil, p.preview, "BackdropTemplate")
                  r:SetSize(PREVIEW_W - 32, 30)
                  r:SetPoint("TOPLEFT", 16, -60 - (i - 1) * 34)
                  UI.Skin(r, "input", "borderDim")
                  r.hl = UI.Fill(r, "hover", "HIGHLIGHT"); r.hl:SetAllPoints()
                  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 8, 0)
                  r.name = UI.Text(r, 13, "text"); r.name:SetPoint("LEFT", 34, 0)
                  r.info = UI.Text(r, 11, "muted", "RIGHT"); r.info:SetPoint("RIGHT", -10, 0)
                  r.chip = UI.Text(r, 10, "accent", nil, nil, true)
                  r.chip:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
                  p.charRows[i] = r
              end
              local chosen
              if e.auto then
                  chosen = not (st.accountMain and st.accountMain ~= "")
                  Theme.SetIcon(r.icon, "rotate-ccw"); r.icon:SetTexCoord(0, 1, 0, 1); r.icon:SetVertexColor(Theme.Color("textDim"))
                  r.name:SetText(L.SETUP_MAIN_AUTO_ROW)
                  r.info:SetText(main and Names.Display(main) or "")
              else
                  chosen = (st.accountMain and st.accountMain ~= "") and Names.Same(st.accountMain, e.key)
                  if e.c and ns.SetClassIcon then ns.SetClassIcon(r.icon, e.c) else r.icon:SetTexture(nil) end
                  r.icon:SetVertexColor(1, 1, 1)
                  r.name:SetText("|c" .. ns.ClassHex(e.c) .. Names.Display(e.name) .. "|r")
                  r.info:SetText((e.l and L.SETUP_LEVEL:format(e.l) or "") .. (e.guild and ("  ·  " .. e.guild) or ""))
              end
              r.chip:SetText((not e.auto and main and Names.Same(main, e.key)) and ns.Upper(L.SETUP_MAIN_CHIP) or "")
              r:SetBackdropBorderColor(Theme.Color(chosen and "accent" or "borderDim"))
              r:SetScript("OnClick", function()
                  st.accountMain = (not e.auto) and e.key or nil
                  ns.Profile.Update(true)
                  refreshCurrent()
              end)
              r:Show()
          end
          for i = math.min(#list, 7) + 1, #p.charRows do p.charRows[i]:Hide() end
      end },

    { key = "rolepreset", title = "SETUP_STEP_ROLEPRESET", head = "SETUP_HEAD_ROLEPRESET", more = { "presets" }, full = true,
      show = function() return ns.Presets ~= nil end,
      build = roleCards,
      refresh = function(p) for _, c in ipairs(p.cards) do c.Refresh() end end },

    { key = "profs", title = "SETUP_STEP_PROFS", head = "SETUP_HEAD_PROFS", more = { "professions", L.SET_CRAFT_SECTION },
      show = function() return modOn("professions") end,
      build = function(p)
          p.chat = darkBox(p.preview)
          p.chat:SetPoint("TOPLEFT", 16, -40); p.chat:SetPoint("TOPRIGHT", -16, -40); p.chat:SetHeight(28)
          p.chatText = UI.Text(p.chat, 12, "text")
          p.chatText:SetPoint("LEFT", 8, 0)
          local g = ChatTypeInfo and ChatTypeInfo.GUILD
          p.chatText:SetTextColor(g and g.r or 0.25, g and g.g or 1, g and g.b or 0.25)
          p.chatText:SetText(L.SETUP_SAMPLE_ASK:format(SAMPLE[2].name))
          p.qbCap = caption(p.preview, L.QB_TITLE)
          p.qbCap:SetPoint("TOPLEFT", p.chat, "BOTTOMLEFT", 0, -16)
          p.qbHolder = CreateFrame("Frame", nil, p.preview)
          p.qbHolder:SetPoint("TOPLEFT", p.qbCap, "BOTTOMLEFT", 0, -8)
          p.qbHolder:SetSize(PREVIEW_W - 32, 90)
          p.off = UI.Text(p.preview, 11, "muted")
          p.off:SetPoint("TOPLEFT", p.qbCap, "BOTTOMLEFT", 0, -8)
          p.off:SetText(L.SETUP_PICKS_OFF)

          local PS = ns.ProfSync
          local st = p.form:Section(L.SETUP_SEC_PROFS)
          local all = PS and PS.All() or {}
          if #all == 0 then st:Note(L.SETUP_PROFS_NONE, { height = 16 }) end
          for _, key in ipairs(all) do
              st:Info(ns.Crafts.ProfName(key), function()
                  for _, m in ipairs(PS.Missing()) do if m == key then return Theme.HexColor("warn", L.SETUP_PROF_OPEN) end end
                  return Theme.HexColor("good", L.SETUP_PROF_DONE)
              end, { labelWidth = 120 })
          end
          st:Buttons({ { L.SETUP_SYNC_OPEN, function() if PS then PS.Show() end end, width = 190, icon = "scroll-text", tip = L.SETUP_SYNC_TIP } })
          local q = p.form:Section(L.SETUP_SEC_LG)
          q:Toggle(L.SET_CRAFT_ANSWER, function() return settings().craft.answer end,
              function(v) settings().craft.answer = v end, { tip = L.SET_CRAFT_ANSWER_TIP })
          q:Toggle(L.QB_PICKS, function() return ns.QuickBar.Settings().picks end,
              function(v) ns.QuickBar.Settings().picks = v; refreshCurrent() end, { tip = L.QB_PICKS_TIP })
      end,
      refresh = function(p)
          local on = ns.QuickBar.Settings().picks and ns.QuickBar.Settings().enabled
          p.off:SetShown(not on)
          p.qbHolder:SetShown(on)
          if on then
              local list = {
                  { icon = spellIcon(13935, 136244), text = "|cff71d5ff[Enchant Boots - Agility]|r",
                    sub = sampleName(1) .. " (online), " .. sampleName(3) .. " · " .. L.CRAFT_PRICE_MATS:format("12g"),
                    tip = { L.SETUP_PREVIEW_TIP } },
                  { icon = spellIcon(13882, 136244), text = "|cff71d5ff[Enchant Cloak - Lesser Agility]|r",
                    sub = L.QB_PICK_MORE:format(3) .. " · " .. sampleName(1) .. " (online)", tip = { L.SETUP_PREVIEW_TIP } },
              }
              p.qbRows = ns.QuickBar.PreviewRows(p.qbHolder, list, p.qbRows, PREVIEW_W - 32)
          end
      end },

    { key = "notify", title = "SETUP_STEP_NOTIFY", head = "SETUP_HEAD_NOTIFY", more = { "notifications", L.NOTIFY_GENERAL },
      build = function(p)
          p.toast = UI.ToastPreview(p.preview)
          p.toast:SetPoint("TOP", 0, -44)
          p.toast:SetScale((PREVIEW_W - 24) / UI.ToastWidth())
          p.off = UI.Text(p.preview, 11, "muted", "CENTER")
          p.off:SetPoint("TOP", 0, -60)
          p.off:SetText(L.SETUP_TOASTS_OFF)
          -- the bell with its unread count
          p.bell = UI.Panel(p.preview, "bg", "bronzeDim")
          p.bell:SetSize(32, 32)
          p.bell:SetPoint("TOPRIGHT", -30, -190)
          local bi = UI.Icon(p.bell, "bell", 16, "accent"); bi:SetPoint("CENTER")
          local badge = UI.Panel(p.bell, "accent", "accent")
          badge:SetSize(18, 16); badge:SetPoint("TOPRIGHT", 9, 7)
          local bt = UI.Text(badge, 10, "bg", "CENTER", nil, true); bt:SetPoint("CENTER", 0, 0); bt:SetText("3")
          p.bellText = UI.Text(p.preview, 11, "textDim", "RIGHT")
          p.bellText:SetPoint("RIGHT", p.bell, "LEFT", -10, 0)
          p.bellText:SetText(L.SETUP_BELL_SAMPLE)
          p.sample = 1

          local n = ns.Notify.Settings
          local s = p.form:Section(L.SETUP_SEC_TOASTS)
          s:Toggle(L.NOTIFY_ENABLED, function() return settings().toasts end,
              function(v) settings().toasts = v; refreshCurrent() end, { tip = L.SET_TOASTS_TIP })
          s:Toggle(L.NOTIFY_LEVEL, function() return n().level end, function(v) n().level = v end)
          s:Toggle(L.NOTIFY_LOOT, function() return n().loot end, function(v) n().loot = v end, { tip = L.NOTIFY_LOOT_TIP })
          s:Toggle(L.NOTIFY_BOSSES, function() return n().boss end, function(v) n().boss = v end)
          s:Toggle(L.NOTIFY_JOINS, function() return n().join end, function(v) n().join = v end)
          -- milestones: highlight look with effects, similar ones grouped (the preview follows)
          local look = p.form:Section(L.NTF_SETUP_LOOKS)
          look:Toggle(L.NTF_FX, function() return n().fx end, function(v) n().fx = v; refreshCurrent() end, { tip = L.NTF_FX_TIP })
          look:Toggle(L.NTF_GROUP, function() return n().group end, function(v) n().group = v end, { tip = L.NTF_GROUP_TIP })
          look:Segment(L.NTF_GROW, { { value = "down", text = L.NTF_GROW_DOWN }, { value = "up", text = L.NTF_GROW_UP } },
              function() return n().grow end, function(v) n().grow = v; UI.ToastAnchor() end, { width = 160, tip = L.NTF_GROW_TIP })
          local h = p.form:Section(L.NLOG_SECTION)
          h:Toggle(L.PAGE_NOTIFYLOG, function() return modOn("notifylog") end, function(v)
              ns.Database.SetModule("notifylog", v)
              refreshCurrent()
          end, { tip = L.MOD_NOTIFYLOG_TEXT })
          local NL = ns.NotifyLog
          local logOn = function() return modOn("notifylog") end
          h:Toggle(L.NLOG_BELL, function() return NL.Settings().bell end, function(v)
              NL.Settings().bell = v and true or false; NL.Layout(); refreshCurrent()
          end, { tip = L.NLOG_BELL_OPT_TIP, show = logOn })
          h:Toggle(L.NLOG_BADGE, function() return NL.Settings().badge end, function(v)
              NL.Settings().badge = v and true or false; NL.Refresh(); refreshCurrent()
          end, { show = function() return logOn() and NL.Settings().bell end })
          h:Buttons({ placeButton(L.SETUP_PLACE_BELL) }, { show = function() return logOn() and NL.Settings().bell end })
          h:Buttons({ { L.SETUP_TOAST_TRY, function()
              p.sample = p.sample % 3 + 1
              refreshCurrent()
              ns.Notify.ShowSamples({ ({ "lvl", "prof", "first" })[p.sample] })
          end, width = 170, icon = "sparkles", tip = L.SETUP_TOAST_TRY_TIP },
              { L.NLOG_OPEN, function() ns.NotifyLog.Show() end, width = 150, icon = "bell" } })
      end,
      refresh = function(p)
          local on = settings().toasts
          p.toast:SetShown(on); p.off:SetShown(not on)
          if on then
              -- the real toast with sample data in the look of its type (level up, Artisan, guild first)
              local title, text, icon, o = ns.Notify.SampleToast(({ "lvl", "prof", "first" })[p.sample] or "lvl")
              UI.ToastFill(p.toast, title, text, icon, o)
              p.toast:SetScale((PREVIEW_W - 24) / UI.ToastWidth())
          end
          local bell = modOn("notifylog") and ns.NotifyLog.Settings().bell
          p.bell:SetShown(bell and true or false); p.bellText:SetShown(bell and true or false)
      end },

    { key = "qb", title = "SETUP_STEP_QB", head = "SETUP_HEAD_QB", more = { "quick", L.NOTIFY_GENERAL },
      show = function() return modOn("quickbar") end,
      build = function(p)
          p.holder = CreateFrame("Frame", nil, p.preview)
          p.holder:SetPoint("TOPLEFT", 16, -44)
          p.holder:SetSize(PREVIEW_W - 32, 90)
          p.off = UI.Text(p.preview, 11, "muted")
          p.off:SetPoint("TOPLEFT", 16, -44)
          p.off:SetText(L.SETUP_QB_OFF)
          p.note = UI.Text(p.preview, 11, "muted")
          p.note:SetPoint("BOTTOMLEFT", 16, 16); p.note:SetPoint("BOTTOMRIGHT", -16, 16)
          p.note:SetWordWrap(true)
          p.note:SetText(L.SETUP_QB_NOTE)
          local q = ns.QuickBar.Settings
          local s = p.form:Section(L.QB_TITLE)
          s:Toggle(L.QB_ENABLED, function() return modOn("quickbar") end, function(v) ns.Database.SetModule("quickbar", v); refreshCurrent() end)
          s:Segment(L.QB_STYLE, { { value = "full", text = L.QB_STYLE_full }, { value = "text", text = L.QB_STYLE_text },
              { value = "icons", text = L.QB_STYLE_icons } }, function() return q().style end,
              function(v) q().style = v; ns.QuickBar.Layout(); refreshCurrent() end, { width = 220, tip = L.QB_STYLE_TIP })
          s:Slider(L.QB_WIDTH, ns.QuickBar.MIN_W, ns.QuickBar.MAX_W, 10, function() return q().width end,
              function(v) q().width = v; ns.QuickBar.Layout(); refreshCurrent() end,
              { fmt = function(v) return ("%d px"):format(v) end, show = function() return q().style ~= "icons" end })
          s:Buttons({ placeButton() })
      end,
      refresh = function(p)
          local on = ns.QuickBar.Settings().enabled
          p.holder:SetShown(on); p.off:SetShown(not on)
          if not on then return end
          local list = {
              { icon = itemIcon(12640, 133073), text = "|cffa335ee[Lionheart Helm]|r",
                sub = L.QB_CRAFT_ASKED:format(SAMPLE[3].name), tip = { L.SETUP_PREVIEW_TIP } },
              { icon = "hammer", text = "|cff1eff00[Arcanite Rod]|r", sub = L.QB_CRAFT_WHISPERED:format(SAMPLE[4].name), tip = { L.SETUP_PREVIEW_TIP } },
          }
          p.rows = ns.QuickBar.PreviewRows(p.holder, list, p.rows, PREVIEW_W - 32)
      end },

    { key = "helpers", title = "SETUP_STEP_HELPERS", head = "SETUP_HEAD_HELPERS", more = { "qol" }, full = true,
      sig = function() return tostring(modOn("reminders")) end,
      build = function(p)
          local function on(set, key, after)
              return function() return set()[key] end,
                  function(v) set()[key] = v and true or false; if after then ns.Safe(after) end end
          end
          local function row(name, tip, set, key, after)
              local g, s = on(set, key, after)
              return { name = name, tip = tip, get = g, set = s }
          end
          local RF, DB, Lava, Mana, Need, IM = ns.RF, ns.QoLDebuffs, ns.QoLLava, ns.QoLMana, ns.QoLNeed, ns.QoLItems
          local qol = {}
          if isPaladin() then qol[#qol + 1] = row(L.QOL_TAB_RF, L.QOL_RF_NOTE, RF.Settings, "enabled", RF.Update) end
          qol[#qol + 1] = row(L.QOL_TAB_DB, L.QOL_DB_NOTE, DB.Settings, "enabled", DB.Update)
          qol[#qol + 1] = row(L.QOL_TAB_LAVA, L.QOL_LAVA_NOTE, Lava.Settings, "enabled", Lava.Refresh)
          qol[#qol + 1] = row(L.QOL_TAB_MANA, L.QOL_MANA_NOTE, Mana.Settings, "enabled", Mana.Refresh)
          if ns.QoLTTK then qol[#qol + 1] = row(L.QOL_TAB_TTK, L.QOL_TTK_NOTE, ns.QoLTTK.Settings, "enabled", ns.QoLTTK.Update) end
          qol[#qol + 1] = row(L.QOL_TAB_NEED, L.QOL_NEED_NOTE, Need.Settings, "enabled")
          qol[#qol + 1] = row(L.QOL_TAB_IT, L.QOL_IT_NOTE, IM.Settings, "enabled", IM.Update)
          if ns.Texts then qol[#qol + 1] = row(L.QOL_TAB_TX, L.QOL_TX_NOTE, ns.Texts.Settings, "enabled", ns.Texts.ShowSamples) end
          local groups = { { title = L.PAGE_QOL, rows = qol } }
          local Rem = ns.Reminders
          if Rem and modOn("reminders") then
              local up = function() Rem.Refresh(); Rem.UpdateHealth() end
              groups[#groups + 1] = { title = L.PAGE_REMINDERS, rows = {
                  row(L.SETUP_REM_ICONS, L.REM_NOTE, Rem.Settings, "enabled", up),
                  row(L.REM_LOW, L.REM_LOW_NOTE, Rem.Settings, "lowHealth", up),
                  row(L.REM_THANKS, L.REM_THANKS_NOTE, Rem.Settings, "thanks", up),
              } }
          end
          checkCards(p, groups)
      end,
      refresh = function(p) p.paintChecks() end },

    -- the screen texts (all off at first): pick the ones you want – the helper switches on with the first
    { key = "texts", title = "SETUP_STEP_TEXTS", head = "SETUP_HEAD_TEXTS", more = { "qol" }, full = true,
      build = function(p)
          local TX = ns.Texts
          local _, class = ns.Call(UnitClass, "player")
          local function row(key)
              return { name = TX.Title(key), tip = L["QOL_TX_" .. key:upper() .. "_HINT"],
                  get = function() return TX.Settings().enabled and TX.Get(key).on end,
                  set = function(v)
                      TX.Get(key).on = v and true or false
                      -- the helper is on while one text is
                      local any = false
                      for _, d in ipairs(TX.DEFS) do if TX.Get(d.key).on then any = true end end
                      TX.Settings().enabled = any
                      TX.ShowSamples(); TX.RefreshSticky()
                  end }
          end
          local function list(keys)
              local out = {}
              for _, k in ipairs(keys) do
                  local d = TX.BY_KEY[k]
                  local fits = not d.class or d.class == class
                  if k == "shield" then fits = class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN" end
                  if fits then out[#out + 1] = row(k) end
              end
              return out
          end
          checkCards(p, {
              { title = L.SETUP_TX_GEAR, rows = list({ "dura", "mount", "shield" }) },
              { title = L.SETUP_TX_TANK, rows = list({ "taunt", "resist", "tankdead", "thorns" }) },
              { title = L.SETUP_TX_FIGHT, rows = list({ "aggro", "hp", "aspect", "masterloot" }) },
          })
      end,
      refresh = function(p) p.paintChecks() end },

    { key = "cds", title = "SETUP_STEP_CDS", head = "SETUP_HEAD_CDS", more = { "cooldowns" },
      show = function() return modOn("cooldowns") end,
      build = function(p)
          -- the real displays (sample names, running), one under the other
          local Bars, Buffs = ns.CooldownBars, ns.CooldownBuffs
          local names = { raid = L.CD_GROUP_RAID, kick = L.CD_GROUP_KICK, party = L.CD_GROUP_PARTY }
          p.lives = {}
          for _, key in ipairs({ "raid", "kick", "party" }) do
              if Bars and Bars.PaintPreview then
                  local live = UI.LivePreview(function(stage, now) return Bars.PaintPreview(stage, key, now) end, { title = names[key], smooth = true, fixed = true })
                  live:SetParent(p.preview)
                  live.key = key
                  p.lives[#p.lives + 1] = live
              end
          end
          if Buffs and Buffs.PaintPreview then
              local live = UI.LivePreview(Buffs.PaintPreview, { title = L.CD_BUFFS, smooth = true, fixed = true })
              live:SetParent(p.preview)
              live.key = "buffs"
              p.lives[#p.lives + 1] = live
          end
          p.off = UI.Text(p.preview, 12, "muted")
          p.off:SetPoint("TOPLEFT", 16, -44)
          p.off:SetText(L.SETUP_CDS_NONE)
          local s = p.form:Section(L.CD_DISPLAYS)
          for _, key in ipairs({ "raid", "kick", "party" }) do
              s:Toggle(names[key], function() local d = Bars.Display(key); return d and d.enabled end, function(v)
                  local d = Bars.Display(key)
                  if d then d.enabled = v; Bars.Layout() end
                  refreshCurrent()
              end, { tip = L["SETUP_CD_" .. key:upper() .. "_TIP"] })
          end
          if Buffs then
              local b = p.form:Section(L.CD_BUFFS)
              b:Toggle(L.CD_BUFFS, function() return Buffs.Settings().enabled end,
                  function(v) Buffs.Settings().enabled = v and true or false; ns.Safe(Buffs.Layout); refreshCurrent() end, { tip = L.CD_BUFFS_TIP })
              b:Toggle(L.CD_BUFFS_SOLO, function() return Buffs.Settings().solo end,
                  function(v) Buffs.Settings().solo = v and true or false; ns.Safe(Buffs.Layout) end,
                  { tip = L.CD_BUFFS_SOLO_TIP, show = function() return Buffs.Settings().enabled end })
          end
          p.form:Section(L.SETUP_SEC_PLACE):Buttons({ placeButton(L.SETUP_PLACE_ALL) })
      end,
      refresh = function(p)
          local Bars, Buffs = ns.CooldownBars, ns.CooldownBuffs
          local y, any, last = -36, false, nil
          for _, live in ipairs(p.lives) do
              -- every display shows; the ones that are off are dimmed
              local on
              if live.key == "buffs" then on = Buffs and Buffs.Settings().enabled
              else local d = Bars.Display(live.key); on = d and d.enabled end
              live:Show()
              live:SetAlpha(on and 1 or 0.4)
              live:ClearAllPoints()
              live:SetPoint("TOPLEFT", p.preview, "TOPLEFT", 8, y)
              live:SetWidth(PREVIEW_W - 16)
              live:SetHeight(math.floor((STEP_H - 40) / #p.lives))
              live.line:Show()
              live.maxW, live.maxH = nil, nil   -- (settings changed: measured anew)
              live.Paint()
              y = y - live:GetHeight()
              last = live
          end
          if last then last.line:Hide() end
          p.off:SetShown(false)
      end },

    { key = "bless", title = "SETUP_STEP_BLESS", head = "SETUP_HEAD_BLESS", more = { "blessings", L.BLESS_OV_SECTION },
      show = function() return modOn("blessings") end,
      build = function(p)
          local B = ns.Blessings
          local o = B.Settings
          local function update()
              if ns.BlessingsBar then ns.AfterCombat("bless-bar", ns.BlessingsBar.Update) end
              if ns.BlessOverview then
                  ns.BlessOverview.Update()
                  if ns.BlessOverview.ShouldShow() and B.RosterChanged then B.RosterChanged() end
              end
              refreshCurrent()
          end
          -- the real blessing bar (paladins), then the overview as an icon, like the bell (sample count)
          if isPaladin() and ns.BlessingsBar and ns.BlessingsBar.PaintPreview then
              p.live = UI.LivePreview(ns.BlessingsBar.PaintPreview, { title = L.BLESS_BAR })
              p.live:SetParent(p.preview)
              p.live:SetPoint("TOPLEFT", p.preview, "TOPLEFT", 8, -36)
              p.live:SetWidth(PREVIEW_W - 16)
          end
          p.iconCap = caption(p.preview, L.BLESS_OV_TITLE)
          p.iconCap:SetPoint("TOPLEFT", 16, -44)
          p.icon = UI.Panel(p.preview, "bg", "bronzeDim")
          p.icon:SetSize(32, 32)
          p.icon:SetPoint("TOPLEFT", 20, -72)
          local ic = UI.Icon(p.icon, "sparkles", 16, "bronze"); ic:SetPoint("CENTER")
          local badge = UI.Panel(p.icon, "bad", "bg")
          badge:SetSize(16, 16); badge:SetPoint("TOPRIGHT", 7, 7)
          local bt = UI.Text(badge, 10, "text", "CENTER", nil, true); bt:SetPoint("CENTER", 0, 0); bt:SetText("3")
          p.iconText = UI.Text(p.preview, 11, "textDim")
          p.iconText:SetPoint("LEFT", p.icon, "RIGHT", 14, 0)
          p.iconText:SetPoint("RIGHT", p.preview, "RIGHT", -16, 0)
          p.iconText:SetWordWrap(true)
          p.iconText:SetText(L.SETUP_BLESS_ICON_SAMPLE)
          p.off = UI.Text(p.preview, 11, "muted")
          p.off:SetPoint("TOPLEFT", 16, -44); p.off:SetPoint("RIGHT", p.preview, "RIGHT", -16, 0)
          p.off:SetWordWrap(true)
          p.off:SetText(L.SETUP_BLESS_NONE)

          if isPaladin() then
              local b = p.form:Section(L.BLESS_BAR)
              b:Toggle(L.BLESS_SHOW_BAR, function() return o().bar end, function(v) o().bar = v; update() end, { tip = L.BLESS_SHOW_BAR_TIP })
          end
          local ov = p.form:Section(L.BLESS_OV_SECTION)
          ov:Segment(L.BLESS_OV_MODE, { { value = "off", text = L.BLESS_OV_MODE_OFF }, { value = "lead", text = L.BLESS_OV_MODE_LEAD },
              { value = "always", text = L.BLESS_OV_MODE_ALWAYS } },
              function() return o().overview or "off" end, function(v) o().overview = v; update() end, { width = 240, tip = L.BLESS_OV_MODE_TIP })
          ov:Toggle(L.BLESS_OV_MIN, function() return o().overviewMin ~= false end, function(v) o().overviewMin = v and true or false; update() end,
              { tip = L.BLESS_OV_MIN_TIP, show = function() return (o().overview or "off") ~= "off" end })
          ov:Note(L.SETUP_BLESS_PAL_NOTE, { height = 30, show = function() return isPaladin() and o().bar ~= false end })
          ov:Buttons({ placeButton() })
      end,
      refresh = function(p)
          local o = ns.Blessings.Settings()
          local on = (o.overview or "off") ~= "off"
          local bar = p.live and o.bar ~= false
          if p.live then p.live:SetShown(bar); if bar then p.live.Paint() end end
          local top = bar and -(36 + (p.live:GetHeight() or 80) + 14) or -44
          p.iconCap:ClearAllPoints(); p.iconCap:SetPoint("TOPLEFT", 16, top)
          p.icon:ClearAllPoints(); p.icon:SetPoint("TOPLEFT", 20, top - 28)
          p.iconCap:SetShown(on); p.icon:SetShown(on); p.iconText:SetShown(on)
          p.off:SetShown(not on and not bar)
      end },

    { key = "tips", title = "SETUP_STEP_TIPS", head = "SETUP_HEAD_TIPS", more = { "tooltips" },
      show = function() return modOn("tooltips") end,
      build = function(p)
          local Tips = ns.Tooltips
          p.box = Tips.PreviewBox(p.preview)
          p.box:SetPoint("TOP", 0, -44)
          p.sample = UI.Text(p.preview, 11.5, "muted", "CENTER")
          p.sample:SetPoint("TOP", p.box, "BOTTOM", 0, -8)
          local o = Tips.Settings
          local s = p.form:Section(L.TIPS_UNIT)
          s:Toggle(L.TIPS_ENABLED, function() return o().unit end, function(v) o().unit = v; refreshCurrent() end, { tip = L.SET_TOOLTIPS_TIP })
          s:Segment(L.TIPS_LAYOUT, { { value = "compact", text = L.TIPS_COMPACT }, { value = "lines", text = L.TIPS_LINES } },
              function() return o().layout end, function(v) o().layout = v; refreshCurrent() end, { width = 200, show = function() return o().unit end })
          s:Toggle(L.TIPS_SHIFT, function() return o().shift end, function(v) o().shift = v end, { tip = L.TIPS_SHIFT_TIP, show = function() return o().unit end })
          local other = p.form:Section(L.TIPS_OTHER)
          other:Toggle(L.SET_TIP_CRAFTERS, function() return o().crafters end, function(v) o().crafters = v end, { tip = L.SET_TIP_CRAFTERS_TIP })
      end,
      refresh = function(p)
          local sample = p.box:Fill()
          p.sample:SetText(sample and L.TIPS_PREVIEW_SAMPLE or L.TIPS_PREVIEW_OWN)
      end },

    { key = "lc", title = "SETUP_STEP_LC", head = "SETUP_HEAD_LC", more = { "council", L.LC_PERSONAL_SECTION },
      show = function() return modOn("council") end,
      build = function(p)
          local pop = UI.Panel(p.preview, "bg", "border")
          pop:SetSize(PREVIEW_W - 32, 132)
          pop:SetPoint("TOP", 0, -44)
          local ib = UI.Fill(pop, "borderDim", "BORDER"); ib:SetSize(40, 40); ib:SetPoint("TOPLEFT", 12, -12)
          local ic = pop:CreateTexture(nil, "ARTWORK")
          ic:SetPoint("TOPLEFT", ib, "TOPLEFT", 1, -1); ic:SetPoint("BOTTOMRIGHT", ib, "BOTTOMRIGHT", -1, 1)
          ic:SetTexture(itemIcon(12640, 133073)); ns.Theme.Crop(ic)
          local name = UI.Text(pop, 14, "text")
          name:SetPoint("TOPLEFT", ib, "TOPRIGHT", 10, -2)
          name:SetText("|cffa335ee[Lionheart Helm]|r")
          local sub = UI.Text(pop, 11, "muted")
          sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
          sub:SetText(L.SETUP_LC_SAMPLE)
          local x = 12
          for i, t in ipairs({ L.SETUP_LC_NEED, L.SETUP_LC_OFF, L.SETUP_LC_GREED, L.SETUP_LC_PASS }) do
              local b = UI.Button(pop, t, 64, 26, function() end)
              b:SetPoint("BOTTOMLEFT", x, 34)
              if i == 1 then UI.AccentButton(b) end
              x = x + 70
          end
          p.ap = UI.Text(pop, 11, "muted")
          p.ap:SetPoint("BOTTOMLEFT", 12, 12); p.ap:SetPoint("BOTTOMRIGHT", -12, 12)
          p.ap:SetText(L.SETUP_LC_AUTOPASS_ON)
          local s = p.form:Section(L.LC_MY_POPUP)
          s:Toggle(L.LC_AUTOPASS, function() return settings().lcAutoPass end,
              function(v) settings().lcAutoPass = v; refreshCurrent() end, { tip = L.LC_AUTOPASS_TIP })
          s:Buttons({ placeButton() })
      end,
      refresh = function(p) p.ap:SetShown(settings().lcAutoPass == true) end },

    { key = "done", title = "SETUP_STEP_DONE", head = "SETUP_HEAD_DONE", summary = true },
}
Setup.STEPS = STEPS

-- sample toasts: { kicker, text, icon, detail }
function Setup.SampleToast(i)
    if i == 2 then
        return { L.NOTIFY_EPIC, L.SETUP_SAMPLE_LOOT:format(sampleName(3)), itemIcon(12640, 133073), L.SETUP_SAMPLE_LOOT_SUB }
    end
    return { L.NOTIFY_MILESTONE, L.SETUP_SAMPLE_LEVEL:format(sampleName(1)), ns.media .. "icon", L.SETUP_SAMPLE_LEVEL_SUB }
end

local function visibleSteps()
    local list = {}
    local cur = frame and frame:IsShown() and frame.step
    for _, s in ipairs(STEPS) do if not s.show or s.show() or s.key == cur then list[#list + 1] = s end end
    return list
end
Setup.VisibleSteps = visibleSteps

---------------------------------------------------------------------------
-- Window: a dimmed screen and one centred window (the setup wizard's look)
---------------------------------------------------------------------------
-- big action button, 38 tall: primary in the accent colour, secondary dim white
local function actionButton(parent, text, w, primary, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 38)
    b:SetFrameLevel(parent:GetFrameLevel() + 2)
    UI.Round(b, 3)
    b.label = UI.Text(b, 15, "text", "CENTER", nil, true)
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetText(text)
    function b:Paint()
        local r, g, bl = 1, 1, 1
        if primary then r, g, bl = Theme.Color("accent") end
        local hot = self.hot and not self.off
        local a = self.off and 0.25 or (primary and (hot and 1 or 0.9) or (hot and 0.8 or 0.55))
        self:SetBackdropColor(0.077, 0.068, 0.058, 0.92)
        self:SetBackdropBorderColor(r, g, bl, self.off and 0.15 or (primary and (hot and 1 or 0.9) or (hot and 0.8 or 0.35)))
        self.label:SetTextColor(r, g, bl, a)
    end
    function b:SetOff(off) self.off = off and true or nil; self:Paint() end
    function b:SetText(t) self.label:SetText(t) end
    b:SetScript("OnEnter", function(self) self.hot = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hot = nil; self:Paint() end)
    b:SetScript("OnClick", function(self) if not self.off then ns.Safe(onClick) end end)
    Theme.OnApply(function() b:Paint() end)
    b:Paint()
    return b
end

-- a quiet text link (the wizard's "Check All" look)
function textLink(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.text = UI.Text(b, 14, "text", "CENTER")
    b.text:SetPoint("CENTER")
    b.text:SetTextColor(1, 1, 1, 0.45)
    function b:SetText(t) self.text:SetText(t); self:SetSize(math.max(40, (self.text:GetStringWidth() or 60) + 6), 20) end
    b:SetText(text)
    b:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1, 0.85) end)
    b:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1, 0.45) end)
    b:SetScript("OnClick", function() ns.Safe(onClick) end)
    return b
end

-- the window shrinks to fit a small screen (never grows)
local function fitScreen()
    local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local k = 1
    if sw > 0 and sh > 0 then k = math.min(1, (sw * 0.92) / POPUP_W, (sh * 0.92) / POPUP_H) end
    frame.popup:SetScale(k)
end

local function create()
    -- the dimmer: the whole screen, a click on it does nothing; Escape closes
    frame = CreateFrame("Frame", "LiebeGruesseSetup", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetAllPoints(UIParent)
    frame:EnableMouse(true)
    if frame.EnableMouseWheel then frame:EnableMouseWheel(true) end
    frame:SetScript("OnMouseWheel", function() end)
    local dim = frame:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.5)
    tinsert(UISpecialFrames, "LiebeGruesseSetup")
    frame:Hide()

    local popup = CreateFrame("Frame", nil, frame)
    popup:SetSize(POPUP_W, POPUP_H)
    popup:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    popup:SetFrameLevel(frame:GetFrameLevel() + 10)
    popup:EnableMouse(true)
    UI.Round(popup, 3)
    frame.popup = popup
    -- (for /lg test shots: the window is the picture, closing it closes the dimmer too)
    UI.chromeFrames[popup] = true
    popup.lgClose = function() frame:Hide() end
    local function paintShell()
        local r, g, b = Theme.Color("bg")
        popup:SetBackdropColor(r, g, b, 1)
        popup:SetBackdropBorderColor(0, 0, 0, 1)
    end
    paintShell()
    Theme.OnApply(paintShell)

    -- header: the map strip fading in from the left, logo, kicker, title, what the step is about
    local head = CreateFrame("Frame", nil, popup)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEAD_H - 2)
    if head.SetClipsChildren then head:SetClipsChildren(true) end
    local map = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    map:SetTexture(ns.media .. "Maps\\dalaran")
    map:SetAllPoints()
    map:SetTexCoord(0, 1, 0.12, 0.88)
    map:SetAlpha(0.6)
    local shade = head:CreateTexture(nil, "BACKGROUND", nil, 2)
    shade:SetTexture(Theme.WHITE)
    shade:SetAllPoints()
    if shade.SetGradient and CreateColor then
        shade:SetGradient("HORIZONTAL", CreateColor(0.05, 0.043, 0.043, 0.92), CreateColor(0.05, 0.043, 0.043, 0.05))
    else
        shade:SetVertexColor(0.05, 0.043, 0.043, 0.5)
    end
    local logo = head:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ns.media .. "logo")
    logo:SetSize(54, 54)
    logo:SetPoint("TOPLEFT", 26, -30)
    frame.eyebrow = UI.Text(head, 12, "accent", "LEFT", nil, true)
    frame.eyebrow:SetPoint("TOPLEFT", 96, -26)
    frame.title = UI.Text(head, 32, "text", "LEFT", nil, true)
    frame.title:SetPoint("TOPLEFT", frame.eyebrow, "BOTTOMLEFT", -1, -6)
    frame.title:SetWidth(POPUP_W - 200)
    frame.sub = UI.Text(head, 14.5, "textDim", "LEFT")
    frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 2, -8)
    frame.sub:SetWidth(POPUP_W - 200)
    frame.sub:SetWordWrap(false)
    frame.kicker = frame.eyebrow   -- (older name)
    local close = UI.IconButton(head, "x", 28, function() frame:Hide() end)
    close:SetPoint("TOPRIGHT", -16, -16)

    -- the steel lines of the window: under the header (with its kink), above the footer
    local function line(y, x1, x2, fromA, toA)
        local sh = popup:CreateTexture(nil, "ARTWORK", nil, 1)
        sh:SetColorTexture(0, 0, 0, 1)
        sh:SetPoint("TOPLEFT", popup, "TOPLEFT", x1, -(y + 1))
        sh:SetSize(x2 - x1, 1)
        local t = popup:CreateTexture(nil, "ARTWORK", nil, 3)
        t:SetTexture(Theme.WHITE)
        t:SetPoint("TOPLEFT", popup, "TOPLEFT", x1, -y)
        t:SetSize(x2 - x1, 1)
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(0.337, 0.4, 0.463, fromA), CreateColor(0.337, 0.4, 0.463, toA))
        else
            t:SetVertexColor(0.337, 0.4, 0.463, (fromA + toA) / 2)
        end
        return t
    end
    local KX = POPUP_W - 150
    line(HEAD_H, 1, KX, 0.5, 1)
    for i = 0, 9 do
        local px = popup:CreateTexture(nil, "ARTWORK", nil, 3)
        px:SetColorTexture(0.337, 0.4, 0.463, 1)
        px:SetPoint("TOPLEFT", popup, "TOPLEFT", KX + i, -(HEAD_H - math.floor((i + 1) * 0.6 + 0.5)))
        px:SetSize(1, 1)
    end
    line(HEAD_H - 6, KX + 10, POPUP_W - 1, 1, 0.5)
    -- the dark strip of the step pills, a fine double line under it
    local strip = popup:CreateTexture(nil, "BACKGROUND", nil, 3)
    strip:SetColorTexture(0, 0, 0, 0.3)
    strip:SetPoint("TOPLEFT", 1, -(HEAD_H + 2))
    strip:SetPoint("TOPRIGHT", -1, -(HEAD_H + 2))
    strip:SetHeight(PILLS_H - 2)
    local d1 = popup:CreateTexture(nil, "ARTWORK")
    d1:SetColorTexture(0.043, 0.039, 0.039, 1)
    d1:SetPoint("TOPLEFT", 1, -(HEAD_H + PILLS_H)); d1:SetPoint("TOPRIGHT", -1, -(HEAD_H + PILLS_H)); d1:SetHeight(1)
    local d2 = popup:CreateTexture(nil, "ARTWORK")
    d2:SetColorTexture(0.227, 0.204, 0.192, 1)
    d2:SetPoint("TOPLEFT", 1, -(HEAD_H + PILLS_H + 1)); d2:SetPoint("TOPRIGHT", -1, -(HEAD_H + PILLS_H + 1)); d2:SetHeight(1)
    local foot = popup:CreateTexture(nil, "BACKGROUND", nil, 3)
    foot:SetColorTexture(0, 0, 0, 0.35)
    foot:SetPoint("BOTTOMLEFT", 1, 1); foot:SetPoint("BOTTOMRIGHT", -1, 1); foot:SetHeight(FOOT_H - 1)
    line(POPUP_H - FOOT_H, 1, POPUP_W - 1, 1, 0.55)
    frame.pills = {}

    local content = CreateFrame("Frame", nil, popup)
    content:SetSize(STEP_W, STEP_H)
    content:SetPoint("TOPLEFT", popup, "TOPLEFT", SIDE, -(HEAD_H + PILLS_H + STEP_PAD))
    content:SetFrameLevel(popup:GetFrameLevel() + 1)
    if content.SetClipsChildren then content:SetClipsChildren(true) end
    frame.content = content
    frame.panes = {}

    -- footer: Back on the left, Next on the right, a note between
    frame.back = actionButton(popup, L.SETUP_BACK, BTN_BACK_W, false, function() Setup.Step(-1) end)
    frame.back:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 24, (FOOT_H - 38) / 2)
    frame.next = actionButton(popup, L.SETUP_NEXT, BTN_NEXT_W, true, function() Setup.Next() end)
    frame.next:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -24, (FOOT_H - 38) / 2)
    frame.note = UI.Text(popup, 13, "textDim", "CENTER")
    frame.note:SetWordWrap(true)
    if frame.note.SetMaxLines then frame.note:SetMaxLines(2) end
    frame.note:SetWidth(POPUP_W - 48 - 2 * BTN_NEXT_W - 48)
    frame.note:SetPoint("BOTTOM", popup, "BOTTOM", 0, FOOT_H / 2 - 9)
    -- "More settings…": a quiet link under the step, right
    frame.more = textLink(popup, L.SETUP_MORE, function() Setup.More() end)
    frame.more:SetPoint("TOPRIGHT", content, "BOTTOMRIGHT", 0, -2)

    frame:SetScript("OnShow", function() fitScreen(); if UI.Motion and UI.Motion.Open then UI.Motion.Open(popup) end end)
    frame:HookScript("OnHide", function() GameTooltip:Hide() end)
end

-- the step pills under the header: number (✓ when done) and name; the current
-- one in the accent colour, a line between them. When the names do not fit,
-- only the current step keeps its name. A pill opens its step.
local function paintDots(steps, idx)
    local ar, ag, ab = Theme.Color("accent")
    local n = #steps
    local avail = POPUP_W - 2 * SIDE
    local function pill(i)
        local d = frame.pills[i]
        if d then return d end
        d = CreateFrame("Button", nil, frame.popup)
        d:SetHeight(30)
        UI.Round(d, 3)
        d.num = UI.RoundFill(d, 3)
        d.num:SetSize(20, 20)
        d.num:SetPoint("LEFT", 6, 0)
        d.numText = UI.Text(d.num, 12, "text", "CENTER", nil, true)
        d.numText:SetPoint("CENTER", 0, 0)
        d.check = UI.Icon(d.num, "check", 13, "text")
        d.check:SetPoint("CENTER", 0, 0)
        d.label = UI.Text(d, 14, "text", "LEFT", nil, true)
        d.label:SetPoint("LEFT", 34, 0)
        d.label:SetWordWrap(false)
        d.join = d:CreateTexture(nil, "ARTWORK")
        d.join:SetTexture(Theme.WHITE)
        d.join:SetHeight(1)
        d:SetScript("OnClick", function(self) Setup.Go(self.key) end)
        d:SetScript("OnEnter", function(self) UI.Tooltip(self, self.tipTitle or "") end)
        d:SetScript("OnLeave", function() GameTooltip:Hide() end)
        frame.pills[i] = d
        return d
    end
    -- room: all names, or only the current one
    local widths, total = {}, 0
    for i = 1, n do
        local d = pill(i)
        d.label:SetText(L[steps[i].title] or "")
        widths[i] = math.ceil(d.label:GetStringWidth() or 60)
        total = total + 34 + widths[i] + 12
    end
    local named = total + (n - 1) * 14 <= avail
    local x = 0
    local slots = {}
    for i = 1, n do
        local w = (named or i == idx) and (34 + widths[i] + 12) or 32
        slots[i] = w
        x = x + w
    end
    local gap = math.max(8, (avail - x) / math.max(1, n - 1))
    if not named then gap = math.min(gap, 40) end
    local used = x + gap * (n - 1)
    x = SIDE + math.max(0, (avail - used) / 2)
    if named then x = SIDE end
    for i = 1, math.max(n, #frame.pills) do
        local d = frame.pills[i]
        if i <= n then
            d:ClearAllPoints()
            d:SetPoint("TOPLEFT", frame.popup, "TOPLEFT", x, -(HEAD_H + (PILLS_H - 30) / 2 + 1))
            d:SetWidth(slots[i])
            d.key, d.tipTitle = steps[i].key, L[steps[i].title]
            local done = state().done[steps[i].key] == true or i < idx
            local cur = i == idx
            d.label:SetShown(named or cur)
            d.numText:SetText(tostring(i))
            d.numText:SetShown(cur or not done)
            d.check:SetShown(done and not cur)
            d.check:SetVertexColor(1, 1, 1, 1)
            if cur then
                d:SetBackdropColor(ar * 0.22 + 0.11 * 0.78, ag * 0.22 + 0.106 * 0.78, ab * 0.22 + 0.106 * 0.78, 1)
                d:SetBackdropBorderColor(ar, ag, ab, 1)
                d.num:SetBackdropColor(ar, ag, ab, 1)
                d.label:SetTextColor(1, 1, 1, 1)
            else
                d:SetBackdropColor(0, 0, 0, 0)
                d:SetBackdropBorderColor(0, 0, 0, 0)
                if done then d.num:SetBackdropColor(ar, ag, ab, 0.85) else d.num:SetBackdropColor(1, 1, 1, 0.1) end
                d.label:SetTextColor(1, 1, 1, done and 0.8 or 0.5)
            end
            d.numText:SetTextColor(1, 1, 1, (cur or done) and 1 or 0.55)
            -- the line to the next pill
            d.join:ClearAllPoints()
            d.join:SetShown(i < n)
            if i < n then
                d.join:SetPoint("LEFT", d, "RIGHT", 4, 0)
                d.join:SetWidth(math.max(1, gap - 8))
                if i < idx then d.join:SetVertexColor(ar, ag, ab, 0.8) else d.join:SetVertexColor(1, 1, 1, 0.14) end
            end
            d:Show()
            x = x + slots[i] + gap
        elseif d then
            d:Hide()
        end
    end
end

-- the pane of a step (built the first time it is shown)
local function pane(step)
    local p = frame.panes[step.key]
    local sig = step.sig and step.sig()
    if p and p.sig == sig then return p end
    if p then p:Hide(); p:SetParent(nil) end
    p = CreateFrame("Frame", nil, frame.content)
    p:SetAllPoints()
    if step.summary then
        local RW = 340
        p.left = CreateFrame("Frame", nil, p)
        p.left:SetPoint("TOPLEFT"); p.left:SetPoint("BOTTOMRIGHT", -(RW + 14), 0)
        p.intro = UI.Text(p.left, 12, "muted", "LEFT", nil, true)
        p.intro:SetPoint("TOPLEFT"); p.intro:SetPoint("TOPRIGHT")
        p.intro:SetWordWrap(true); p.intro:SetJustifyH("LEFT")
        p.box = UI.Card(p.left, 3)
        p.rows = {}
        -- right: what is on (chips), then the guide
        p.onCard = UI.Card(p, 3)
        p.onCard:SetPoint("TOPRIGHT"); p.onCard:SetWidth(RW)
        p.onCap = caption(p.onCard, L.SETUP_ON_CAP); p.onCap:SetPoint("TOPLEFT", 16, -14)
        p.onCount = UI.Text(p.onCard, 12.5, "textDim", "RIGHT", nil, true); p.onCount:SetPoint("TOPRIGHT", -16, -14)
        p.chips = {}
        p.change = textLink(p.onCard, L.SETUP_CHANGE_MODULES, function() frame:Hide(); ns.Window.ShowSettings("modules") end)
        p.nextCard = UI.Card(p, 3)
        p.nextCard:SetWidth(RW)
        p.nextCap = caption(p.nextCard, L.SETUP_NEXT_CAP); p.nextCap:SetPoint("TOPLEFT", 16, -14)
        p.nextText = UI.Text(p.nextCard, 13, "textDim", "LEFT")
        p.nextText:SetWordWrap(true); p.nextText:SetJustifyH("LEFT")
        p.nextText:SetPoint("TOPLEFT", p.nextCap, "BOTTOMLEFT", 0, -8); p.nextText:SetWidth(RW - 32)
        p.nextText:SetText(L.SETUP_NEXT_TEXT)
        p.guide = UI.Button(p.nextCard, L.SETUP_OPEN_GUIDE, RW - 32, 34, function()
            if not frame.test then state().finished = true end
            frame:Hide(); if ns.Guide then ns.Guide.Open() end
        end, Theme.PageIcon("guide"))
        p.tour = UI.Button(p.nextCard, L.GUIDE_TOUR_BTN, RW - 32, 34, function()
            if not frame.test then state().finished = true end
            frame:Hide(); if ns.Guide and ns.Guide.Tour then ns.Guide.Tour() end
        end, "compass")
        UI.AccentButton(p.tour)
        p.restart = textLink(p.nextCard, L.SETUP_RESTART, function()
            wipe(state().done); state().finished = nil
            Setup.Go(visibleSteps()[1].key)
        end)
    elseif step.full then
        -- the whole step area is the step's own (pick cards)
        ns.Safe(step.build, p)
    else
        p.preview = darkBox(p)
        p.preview:SetPoint("TOPLEFT"); p.preview:SetPoint("BOTTOMLEFT"); p.preview:SetWidth(PREVIEW_W)
        UI.Round(p.preview, 3)
        p.preview:SetBackdropColor(0.133, 0.125, 0.125, 1)
        p.preview:SetBackdropBorderColor(0.18, 0.165, 0.161, 1)
        p.previewCap = caption(p.preview, L.SETUP_PREVIEW)
        p.previewCap:SetPoint("TOPLEFT", 16, -14)
        p.previewNote = UI.Text(p.preview, 11.5, "muted", "RIGHT")
        p.previewNote:SetPoint("TOPRIGHT", -16, -14)
        p.previewNote:SetText(L.SETUP_PREVIEW_NOTE)
        p.formHolder = CreateFrame("Frame", nil, p)
        p.formHolder:SetPoint("TOPLEFT", p.preview, "TOPRIGHT", 22, 0)
        p.formHolder:SetPoint("BOTTOMRIGHT")
        p.form = UI.Form(p.formHolder)
        p.form.noIndex = true
        p.form.scroll:SetPoint("TOPLEFT", 0, 0)
        p.form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
        ns.Safe(step.build, p)
        p.form:Layout()
    end
    p:Hide()
    p.sig = sig
    frame.panes[step.key] = p
    return p
end

local STATE_COLOR = { done = "good", open = "warn", optional = "muted" }

local function summaryRow(p, i)
    local r = p.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, p.box)
    r:SetHeight(60)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetTexture(Theme.WHITE); r.bg:SetVertexColor(1, 1, 1, i % 2 == 1 and 0.035 or 0); r.bg:SetAllPoints()
    r.mark = UI.Card(r, 3, "bg", "warn")
    r.mark:SetSize(24, 24); r.mark:SetPoint("LEFT", 16, 0)
    r.markText = UI.Text(r.mark, 13, "text", "CENTER", nil, true); r.markText:SetPoint("CENTER", 0, 0)
    r.markCheck = UI.Icon(r.mark, "check", 14, "good"); r.markCheck:SetPoint("CENTER", 0, 0)
    r.icon = UI.Icon(r, "dot", 16, "accent"); r.icon:SetPoint("LEFT", 54, 0)
    r.title = UI.Text(r, 15, "text", "LEFT", nil, true); r.title:SetPoint("TOPLEFT", 82, -12)
    r.state = UI.Text(r, 11, "muted", nil, nil, true); r.state:SetPoint("LEFT", r.title, "RIGHT", 10, 0)
    r.detail = UI.Text(r, 12.5, "textDim"); r.detail:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -4)
    r.detail:SetWidth(STEP_W - 340 - 14 - 82 - 150)
    r.detail:SetWordWrap(false)
    r.button = UI.Button(r, "", 120, 30, function(self) if self.fn then ns.Safe(self.fn) end end)
    r.button:SetPoint("RIGHT", -14, 0)
    p.rows[i] = r
    return r
end

local MARK = { done = "", open = "!", optional = "–" }

local function updateSummary(p)
    local rows = Setup.Rows(frame.test)
    local open = Setup.OpenCount(rows)
    p.intro:SetText(ns.Upper(open == 0 and L.SETUP_SUMMARY_DONE_CAP or L.SETUP_SUMMARY_OPEN_CAP:format(open)))
    local y = 0
    for i, data in ipairs(rows) do
        local r = summaryRow(p, i)
        Theme.SetIcon(r.icon, data.def.icon)
        r.icon:SetVertexColor(Theme.Color(data.state == "open" and "accent" or "textDim"))
        r.title:SetText(L[data.def.title])
        r.state:SetText(Theme.HexColor(STATE_COLOR[data.state] or "muted", ns.Upper(L["SETUP_STATE_" .. data.state:upper()])))
        r.detail:SetText(data.detail or "")
        local role = STATE_COLOR[data.state] or "muted"
        r.mark:SetBackdropBorderColor(Theme.Color(role))
        r.markText:SetText(MARK[data.state] or "")
        r.markCheck:SetShown(data.state == "done")
        r.markCheck:SetVertexColor(Theme.Color(role))
        r.markText:SetTextColor(Theme.Color(role))
        r.button.fn = (not frame.test) and data.fn or nil
        r.button:SetText(data.btn or "")
        r.button:SetShown(data.btn ~= nil)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 1, -y - 1); r:SetPoint("TOPRIGHT", -1, -y - 1)
        r:Show()
        y = y + 60
    end
    for i = #rows + 1, #p.rows do p.rows[i]:Hide() end
    p.box:ClearAllPoints()
    p.box:SetPoint("TOPLEFT", p.intro, "BOTTOMLEFT", 0, -10)
    p.box:SetPoint("RIGHT", p.left, "RIGHT")
    p.box:SetHeight(y + 2)
    -- what is on: one chip per switch of step 1 that is on
    local on, total = {}, 0
    for _, g in ipairs(PICK_GROUPS) do
        for _, k in ipairs(g.keys) do
            local d = pickDef(k)
            if d then total = total + 1; if d.get() then on[#on + 1] = d end end
        end
    end
    p.onCount:SetText(("%d / %d"):format(#on, total))
    local x, line, RW = 16, 0, p.onCard:GetWidth()
    for _, c in ipairs(p.chips) do c:Hide() end
    for i, d in ipairs(on) do
        local c = p.chips[i]
        if not c then
            c = UI.Card(p.onCard, 3, "input", "borderDim")
            c:SetHeight(24)
            c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(14, 14); c.icon:SetPoint("LEFT", 7, 0)
            c.text = UI.Text(c, 12, "text", "LEFT", nil, true); c.text:SetPoint("LEFT", 26, 0)
            p.chips[i] = c
        end
        Theme.SetIcon(c.icon, d.icon)
        c.icon:SetVertexColor(Theme.Color("textDim"))
        c.text:SetText(d.name)
        local w = math.ceil(c.text:GetStringWidth() or 40) + 34
        c:SetWidth(w)
        if x > 16 and x + w > RW - 16 then x = 16; line = line + 1 end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", x, -(40 + line * 30))
        c:Show()
        x = x + w + 6
    end
    local ch = 40 + (#on > 0 and (line + 1) * 30 or 0) + 8
    p.change:ClearAllPoints()
    p.change:SetPoint("TOPLEFT", 14, -ch)
    p.onCard:SetHeight(ch + 32)
    p.nextCard:ClearAllPoints()
    p.nextCard:SetPoint("TOPRIGHT", p.onCard, "BOTTOMRIGHT", 0, -10)
    local ny = 14 + 14 + 8 + math.ceil(p.nextText:GetStringHeight() or 36) + 12
    local half = (p.nextCard:GetWidth() - 32 - 8) / 2
    p.tour:ClearAllPoints(); p.tour:SetPoint("TOPLEFT", 16, -ny); p.tour:SetWidth(half)
    p.guide:ClearAllPoints(); p.guide:SetPoint("TOPLEFT", 16 + half + 8, -ny); p.guide:SetWidth(half); ny = ny + 42
    p.restart:ClearAllPoints(); p.restart:SetPoint("TOPLEFT", 14, -ny + 2); ny = ny + 20 + 12
    p.nextCard:SetHeight(ny)
    return open
end

function Setup.Update()
    if not frame or not frame:IsShown() then return end
    local steps = visibleSteps()
    local cur = frame.step
    local idx = 1
    for i, s in ipairs(steps) do if s.key == cur then idx = i end end
    local step = steps[idx]
    frame.step = step.key
    if not frame.test then state().step = step.key end
    -- top: dots, "STEP 2 OF 7", title and what it is about
    paintDots(steps, idx)
    frame.eyebrow:SetText(ns.Upper(L.SETUP_TITLE .. "  ·  " .. L.SETUP_STEP_OF:format(idx, #steps)) .. (frame.test and ("  ·  " .. ns.Upper(L.TEST_TAG:gsub("[%[%]]", ""))) or ""))
    frame.title:SetText(L[step.title])
    frame.sub:SetText(L[step.head] or "")
    -- content
    for key, p in pairs(frame.panes) do if key ~= step.key then p:Hide() end end
    local p = pane(step)
    p:Show()
    if step.summary then updateSummary(p)
    else
        if p.form then p.form:Refresh() end
        if step.refresh then ns.Safe(step.refresh, p) end
    end
    -- footer
    frame.more:SetShown(step.more ~= nil)
    frame.back:SetShown(idx > 1)
    local last = idx >= #steps
    frame.next:SetText(last and L.SETUP_FINISH or L.SETUP_NEXT)
    frame.note:SetText(last and L.SETUP_NOTE_LAST or L.SETUP_NOTE)
end

function Setup.Go(key)
    if not frame then create() end
    frame.step = key
    if not frame:IsShown() then frame:Show() end
    Setup.Update()
end

-- dir: +1 skip ahead, -1 back
function Setup.Step(dir)
    local steps = visibleSteps()
    for i, s in ipairs(steps) do
        if s.key == frame.step then
            local t = steps[math.max(1, math.min(#steps, i + dir))]
            Setup.Go(t.key)
            return
        end
    end
end

function Setup.Next()
    local steps = visibleSteps()
    local cur = steps[#steps]
    for _, s in ipairs(steps) do if s.key == frame.step then cur = s end end
    if cur.summary then
        if not frame.test then state().finished = true end
        frame:Hide()
        -- module folders switched on or off: the game loads them after a reload
        if not frame.test and ns.Database.ReloadNeeded() then
            UI.ConfirmReload({ title = L.SETUP_RELOAD_TITLE, text = L.SETUP_RELOAD_TEXT })
        end
        return
    end
    if not frame.test then state().done[cur.key] = true end
    -- module folders switched on or off in the first step: the steps of a module
    -- switched on exist only once it is loaded – reload now, the assistant goes
    -- on after it with the next step
    if cur.key == "modules" and not frame.test and ns.Database.ReloadNeeded() then
        UI.ConfirmReload({ title = L.SETUP_RELOAD_TITLE, text = L.SETUP_RELOAD_GO_ON,
            onConfirm = function() state().resume = true end })
        Setup.Step(1)
        return
    end
    Setup.Step(1)
end

function Setup.More()
    local steps = visibleSteps()
    for _, s in ipairs(steps) do
        if s.key == frame.step and s.more then
            frame:Hide()
            ns.Window.ShowSettings(s.more[1], s.more[2])
            return
        end
    end
end

-- "Place it": the window steps aside for Unlock mode and comes back when it ends
function Setup.Place()
    Setup.placing = frame.step
    frame:Hide()
    if not (ns.Movers and ns.Movers.active) then ns.Window.ToggleMovers() end
end
ns.On("LG_MOVERS", function(_, active)
    if active or not Setup.placing then return end
    local key = Setup.placing
    Setup.placing = nil
    if not ns.InCombat() then Setup.Go(key) end
end)

-- opens the assistant: unfinished → where you left off; finished → the summary
function Setup.Show(test)
    if not frame then create() end
    frame.test = test
    local steps = visibleSteps()
    local st = state()
    local key = steps[#steps].key
    if not test and not st.finished then
        key = steps[1].key
        for _, s in ipairs(steps) do if s.key == st.step then key = s.key end end
    end
    Setup.Go(key)
    ns.After(0, Setup.Update)   -- string heights are final one frame later
end

---------------------------------------------------------------------------
-- At login: only a hint toast (click opens the assistant) – once when the
-- assistant was never finished, and again when something new is open
-- (per character; a newer addon version alone does not count).
---------------------------------------------------------------------------
function Setup.AutoEnabled()
    local s = settings()
    if s.setupHint == nil then s.setupHint = true end
    return s.setupHint
end

local function openSignature()
    local parts = {}
    for _, r in ipairs(Setup.Rows()) do
        if r.state == "open" and r.def.key ~= "version" then parts[#parts + 1] = r.def.key .. "=" .. tostring(r.detail or "") end
    end
    return table.concat(parts, "|")
end
Setup.OpenSignature = openSignature

function Setup.Hint(open)
    local text = open > 0 and L.SETUP_HINT_OPEN:format(open) or L.SETUP_HINT_NEW
    Setup.hinted = GetTime()
    if settings().toasts then
        UI.Toast(L.SETUP_TITLE, text, ns.media .. "icon", { kicker = L.SETUP_HINT_KICKER, big = true, duration = 20,
            lines = { L.SETUP_HINT_SUB }, actionText = L.SETUP_HINT_CLICK, action = function() Setup.Show() end })
    else
        ns.Print("%s %s", text, L.SETUP_HINT_CHAT)
    end
end

function Setup.Auto()
    if not Setup.AutoEnabled() then return end
    -- the "what's new" window goes first
    local wn = _G.LiebeGruesseWhatsNew
    if (ns.WhatsNew and ns.WhatsNew.pending) or (wn and wn:IsShown()) then
        if wn and not Setup.waiting then
            Setup.waiting = true
            wn:HookScript("OnHide", function()
                if Setup.waiting then Setup.waiting = false; ns.After(1, function() ns.AfterCombat("setup-auto", Setup.Auto) end) end
            end)
        elseif not wn then
            ns.After(5, function() ns.AfterCombat("setup-auto", Setup.Auto) end)
        end
        return
    end
    local st = state()
    -- the very first start (no saved data yet): the assistant itself opens – a hint
    -- would only be a chat line then (pop-ups are off until the setup)
    if ns.Database.fresh and not st.finished and not st.hinted then
        st.hinted = true
        Setup.Show()
        return
    end
    local sig = openSignature()
    local char = ns.Database.Char()
    if sig ~= "" and char.setupHinted ~= sig then
        char.setupHinted = sig
        st.hinted = true
        Setup.Hint(Setup.OpenCount())
        return
    end
    if not st.finished and not st.hinted then
        st.hinted = true
        Setup.Hint(0)
    end
end

ns.On("LG_READY", function()
    -- back from the reload of the first step: on with the next step
    local st = state()
    if st.resume then
        st.resume = nil
        ns.After(2, function()
            ns.AfterCombat("setup-resume", function()
                Setup.Show()
                if frame and frame.step == "modules" then Setup.Step(1) end
            end)
        end)
        return
    end
    -- professions are read a few seconds after login
    ns.After(14, function() ns.AfterCombat("setup-auto", Setup.Auto) end)
end)
-- fires right before combat lockdown: the window is in the way in a fight
ns.On("PLAYER_REGEN_DISABLED", function() if frame and frame:IsShown() and not frame.test then frame:Hide() end end)

-- keep it current while open (professions read, settings changed, theme, …)
for _, e in ipairs({ "LG_PROFILE", "LG_PROF_SCANNED", "LG_BLESSINGS", "LG_MODULES", "LG_COOLDOWNS", "LG_THEME" }) do
    ns.On(e, function() if frame and frame:IsShown() then ns.Debounce("setup-update", 0.3, Setup.Update) end end)
end
