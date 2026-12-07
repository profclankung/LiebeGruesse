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

-- fixed sizes (as the wizard): the steps are built into STEP_W × STEP_H
local POPUP_W = 940
local STEP_W, STEP_H = 880, 520
local SIDE = (POPUP_W - STEP_W) / 2
local HEAD_H, FOOT_H = 150, 84
local POPUP_H = HEAD_H + STEP_H + FOOT_H
local TOP_BAR_H = 25
local BTN_BACK_W, BTN_NEXT_W = 150, 220
local PREVIEW_W = 330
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

-- one cooldown bar like the raid cooldown display (class colour, name, time)
local function cdBar(parent, icon, text, class, time, pct)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(250, 20)
    local ic = f:CreateTexture(nil, "ARTWORK")
    ic:SetSize(20, 20); ic:SetPoint("LEFT"); ic:SetTexture(icon); ns.Theme.Crop(ic)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(Theme.WHITE); bg:SetVertexColor(0, 0, 0, 0.5)
    bg:SetPoint("TOPLEFT", ic, "TOPRIGHT", 1, 0); bg:SetPoint("BOTTOMRIGHT")
    local fill = f:CreateTexture(nil, "BORDER")
    fill:SetTexture(Theme.WHITE)
    local c = ns.CooldownBars and ns.CooldownBars.WA_CLASS[class] or { 0.5, 0.5, 0.5 }
    fill:SetVertexColor(c[1], c[2], c[3], 0.9)
    fill:SetPoint("TOPLEFT", bg, "TOPLEFT"); fill:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT")
    fill:SetWidth(math.max(1, 229 * pct))
    local name = UI.Text(f, 11, "text", nil, "OUTLINE")
    name:SetPoint("LEFT", bg, "LEFT", 4, 0)
    name:SetText(text)
    local t = UI.Text(f, 11, "text", "RIGHT", "OUTLINE")
    t:SetPoint("RIGHT", bg, "RIGHT", -4, 0)
    t:SetText(time)
    return f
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
        UI.Round(card, 6)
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
            local hov = UI.RoundFill(b, 4)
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
local MODULE_GROUPS = { { "SECTION_RAID", "raid" }, { "SECTION_GUILD", "guild" }, { "SETUP_MOD_EXTRAS", "extras" } }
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
        UI.Round(card, 6)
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

STEPS = {
    { key = "modules", title = "SETUP_STEP_MODULES", head = "SETUP_HEAD_MODULES", more = { "modules" }, full = true,
      build = function(p)
          local groups = {}
          for _, g in ipairs(MODULE_GROUPS) do
              local rows = {}
              for _, m in ipairs(ns.MODULE_LIST or {}) do
                  if m.group == g[2] then
                      local key = m.key
                      rows[#rows + 1] = { name = L["PAGE_" .. key:upper()] or key, tip = L["MOD_" .. key:upper() .. "_TEXT"],
                          get = function() return modOn(key) end,
                          set = function(v) ns.Database.SetModule(key, v) end }
                  end
              end
              groups[#groups + 1] = { title = titleCase(L[g[1]]), rows = rows }
          end
          checkCards(p, groups)
      end,
      refresh = function(p) p.paintChecks() end },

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
          -- font: the game's own until something else is picked here (tooltips included)
          local f = p.form:Section(L.SETUP_SEC_FONT)
          f:Dropdown(L.FONT, function() return Theme.Fonts() end, function() return theme.font or "Game" end,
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
          local bell = modOn("notifylog")
          p.bell:SetShown(bell); p.bellText:SetShown(bell)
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
          local nst = function() return ns.Notify.Settings().stack end
          s:Toggle(L.NTF_DOCK, function() return nst().docked end, function(v) ns.Notify.SetDocked(v); refreshCurrent() end,
              { tip = L.NTF_DOCK_TIP })
          s:Segment(L.NTF_ORDER, { { value = "above", text = L.NTF_ORDER_ABOVE }, { value = "below", text = L.NTF_ORDER_BELOW } },
              function() return nst().order end, function(v) nst().order = v; UI.ToastAnchor(); refreshCurrent() end,
              { width = 300, tip = L.NTF_ORDER_TIP, show = function() return nst().docked end })
          s:Buttons({ placeButton() })
          -- both stacks as they share the spot (sample toast + these lines)
          p.stack = UI.StackPreview(p.preview)
          p.stack:SetPoint("TOPLEFT", 16, -150)
          p.stack:SetPoint("BOTTOMRIGHT", -16, 60)
      end,
      refresh = function(p)
          local docked = ns.Notify.Settings().stack.docked
          p.stack:SetShown(docked and ns.QuickBar.Settings().enabled)
          if docked then
              p.stack:Update({ "lvl" }, { max = 1, w = PREVIEW_W - 32, h = 260, qbList = {
                  { icon = itemIcon(12640, 133073), text = "|cffa335ee[Lionheart Helm]|r", sub = L.QB_CRAFT_ASKED:format(SAMPLE[3].name) } } })
          end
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
      sig = function() return tostring(modOn("cooldowns")) .. tostring(modOn("reminders")) end,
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
          local B = ns.CooldownBuffs
          if B and modOn("cooldowns") then
              groups[#groups + 1] = { title = L.SETUP_STEP_CDS, rows = {
                  row(L.CD_BUFFS, L.CD_BUFFS_TIP, B.Settings, "enabled", B.Layout),
                  row(L.CD_BUFFS_SOLO, L.CD_BUFFS_SOLO_TIP, B.Settings, "solo", B.Layout),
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
              { title = L.SETUP_TX_TANK, rows = list({ "taunt", "aoetaunt", "resist", "tankdead" }) },
              { title = L.SETUP_TX_FIGHT, rows = list({ "aggro", "hp", "aspect", "masterloot" }) },
          })
      end,
      refresh = function(p) p.paintChecks() end },

    { key = "cds", title = "SETUP_STEP_CDS", head = "SETUP_HEAD_CDS", more = { "cooldowns" },
      show = function() return modOn("cooldowns") end,
      build = function(p)
          p.raidCap = caption(p.preview, L.CD_GROUP_RAID)
          p.raid = {
              cdBar(p.preview, spellIcon(20484, 136080), SAMPLE[1].name .. " – Rebirth", "DRUID", "4:12", 0.3),
              cdBar(p.preview, spellIcon(20707, 136210), SAMPLE[3].name .. " – Soulstone", "WARLOCK", "", 1),
              cdBar(p.preview, spellIcon(29166, 136048), SAMPLE[4].name .. " – Innervate", "DRUID", "1:05", 0.78),
          }
          p.kickCap = caption(p.preview, L.CD_GROUP_KICK)
          p.kick = {
              cdBar(p.preview, spellIcon(1766, 132219), SAMPLE[2].name .. " – Kick", "ROGUE", "", 1),
              cdBar(p.preview, spellIcon(6552, 132938), SAMPLE[1].name .. " – Pummel", "WARRIOR", "0:07", 0.4),
          }
          p.off = UI.Text(p.preview, 11, "muted")
          p.off:SetPoint("TOPLEFT", 16, -44)
          p.off:SetText(L.SETUP_CDS_NONE)
          local Bars = ns.CooldownBars
          local s = p.form:Section(L.CD_DISPLAYS)
          for _, key in ipairs({ "raid", "kick", "party" }) do
              local name = ({ raid = L.CD_GROUP_RAID, kick = L.CD_GROUP_KICK, party = L.CD_GROUP_PARTY })[key]
              s:Toggle(name, function() local d = Bars.Display(key); return d and d.enabled end, function(v)
                  local d = Bars.Display(key)
                  if d then d.enabled = v; Bars.Layout() end
                  refreshCurrent()
              end, { tip = L["SETUP_CD_" .. key:upper() .. "_TIP"] })
          end
          s:Buttons({ placeButton(L.SETUP_PLACE_ALL) })
      end,
      refresh = function(p)
          local Bars = ns.CooldownBars
          local function on(k) local d = Bars.Display(k); return d and d.enabled end
          local y = -44
          local function place(cap, bars, shown)
              cap:SetShown(shown)
              for _, b in ipairs(bars) do b:SetShown(shown) end
              if not shown then return end
              cap:ClearAllPoints(); cap:SetPoint("TOPLEFT", 16, y); y = y - 18
              for _, b in ipairs(bars) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", 16, y); y = y - 21 end
              y = y - 14
          end
          place(p.raidCap, p.raid, on("raid"))
          place(p.kickCap, p.kick, on("kick"))
          p.off:SetShown(not on("raid") and not on("kick"))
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
          -- the overview as an icon, like the bell (sample count)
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
          p.iconCap:SetShown(on); p.icon:SetShown(on); p.iconText:SetShown(on)
          p.off:SetShown(not on)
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
    UI.Round(b, 4)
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
    UI.Round(popup, 6)
    frame.popup = popup
    local function paintShell()
        local r, g, b = Theme.Color("bg")
        popup:SetBackdropColor(r, g, b, 1)
        popup:SetBackdropBorderColor(1, 1, 1, 0.15)
    end
    paintShell()
    Theme.OnApply(paintShell)
    -- the black top bar the step dots sit in
    local topBar = popup:CreateTexture(nil, "BACKGROUND", nil, 3)
    topBar:SetColorTexture(0, 0, 0, 0.5)
    topBar:SetPoint("TOPLEFT", 1, -1)
    topBar:SetPoint("TOPRIGHT", -1, -1)
    topBar:SetHeight(TOP_BAR_H)
    frame.dots = {}

    frame.eyebrow = UI.Text(popup, 13, "accent", "CENTER", nil, true)
    frame.eyebrow:SetPoint("TOP", popup, "TOP", 0, -50)
    frame.title = UI.Text(popup, 26, "text", "CENTER", nil, true)
    frame.title:SetPoint("TOP", frame.eyebrow, "BOTTOM", 0, -6)
    frame.title:SetWidth(POPUP_W - 80)
    frame.sub = UI.Text(popup, 14, "text", "CENTER")
    frame.sub:SetTextColor(1, 1, 1, 0.5)
    frame.sub:SetWordWrap(true)
    if frame.sub.SetMaxLines then frame.sub:SetMaxLines(2) end
    frame.sub:SetWidth(POPUP_W - 120)
    frame.sub:SetPoint("TOP", frame.title, "BOTTOM", 0, -8)
    frame.kicker = frame.eyebrow   -- (older name)

    local content = CreateFrame("Frame", nil, popup)
    content:SetSize(STEP_W, STEP_H)
    content:SetPoint("TOPLEFT", popup, "TOPLEFT", SIDE, -HEAD_H)
    content:SetFrameLevel(popup:GetFrameLevel() + 1)
    if content.SetClipsChildren then content:SetClipsChildren(true) end
    frame.content = content
    frame.panes = {}

    -- footer: a faint line, Back on the left, Next on the right, a note between
    local footLine = popup:CreateTexture(nil, "ARTWORK")
    footLine:SetColorTexture(1, 1, 1, 0.06)
    footLine:SetSize(POPUP_W - 2 * SIDE, 1)
    footLine:SetPoint("BOTTOM", popup, "BOTTOM", 0, FOOT_H - 4)
    frame.back = actionButton(popup, L.SETUP_BACK, BTN_BACK_W, false, function() Setup.Step(-1) end)
    frame.back:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", SIDE, 24)
    frame.next = actionButton(popup, L.SETUP_NEXT, BTN_NEXT_W, true, function() Setup.Next() end)
    frame.next:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -SIDE, 24)
    frame.note = UI.Text(popup, 12, "text", "CENTER")
    frame.note:SetTextColor(1, 1, 1, 0.35)
    frame.note:SetWordWrap(true)
    if frame.note.SetMaxLines then frame.note:SetMaxLines(2) end
    frame.note:SetWidth(POPUP_W - 2 * SIDE - 2 * math.max(BTN_BACK_W, BTN_NEXT_W) - 48)
    frame.note:SetPoint("CENTER", frame.back, "CENTER", POPUP_W / 2 - SIDE - BTN_BACK_W / 2, 0)
    -- "More settings…": a quiet link above the step, right
    frame.more = textLink(popup, L.SETUP_MORE, function() Setup.More() end)
    frame.more:SetPoint("BOTTOMRIGHT", content, "TOPRIGHT", 0, 8)

    frame:SetScript("OnShow", function() fitScreen(); if UI.Motion and UI.Motion.Open then UI.Motion.Open(popup) end end)
    frame:HookScript("OnHide", function() GameTooltip:Hide() end)
end

-- the step dots in the top bar: done ones dim accent, the current one a wider
-- accent pill, the rest faint; a dot opens its step (its title in the tooltip)
local function paintDots(steps, idx)
    local DOT, CUR, GAP = 8, 22, 8
    local n = #steps
    local total = (n - 1) * (DOT + GAP) + CUR
    local x = -total / 2
    local ar, ag, ab = Theme.Color("accent")
    for i = 1, math.max(n, #frame.dots) do
        local d = frame.dots[i]
        if i <= n then
            if not d then
                d = CreateFrame("Button", nil, frame.popup)
                d.fill = UI.RoundFill(d, 3)
                d.fill:SetAllPoints()
                d:SetScript("OnClick", function(self) Setup.Go(self.key) end)
                d:SetScript("OnEnter", function(self) UI.Tooltip(self, self.tipTitle or "") end)
                d:SetScript("OnLeave", function() GameTooltip:Hide() end)
                frame.dots[i] = d
            end
            local w = (i == idx) and CUR or DOT
            d:ClearAllPoints()
            d:SetSize(w, DOT)
            d:SetPoint("TOPLEFT", frame.popup, "TOP", x, -(TOP_BAR_H - DOT) / 2)
            d.key, d.tipTitle = steps[i].key, L[steps[i].title]
            local done = state().done[steps[i].key] == true or i < idx
            if i == idx then d.fill:SetBackdropColor(ar, ag, ab, 1)
            elseif done then d.fill:SetBackdropColor(ar, ag, ab, 0.5)
            else d.fill:SetBackdropColor(1, 1, 1, 0.16) end
            d:Show()
            x = x + w + GAP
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
        p.intro = UI.Text(p, 13, "textDim")
        p.intro:SetPoint("TOPLEFT"); p.intro:SetPoint("TOPRIGHT")
        p.intro:SetWordWrap(true); p.intro:SetJustifyH("LEFT")
        p.rows = {}
        p.restart = UI.Button(p, L.SETUP_RESTART, 180, 30, function()
            wipe(state().done); state().finished = nil
            Setup.Go(visibleSteps()[1].key)
        end, "rotate-ccw")
    elseif step.full then
        -- the whole step area is the step's own (pick cards)
        ns.Safe(step.build, p)
    else
        p.preview = darkBox(p)
        p.preview:SetPoint("TOPLEFT"); p.preview:SetPoint("BOTTOMLEFT"); p.preview:SetWidth(PREVIEW_W)
        UI.Round(p.preview, 6)
        p.preview:SetBackdropColor(1, 1, 1, 0.03)
        p.preview:SetBackdropBorderColor(1, 1, 1, 0.08)
        p.previewCap = caption(p.preview, L.SETUP_PREVIEW)
        p.previewCap:SetPoint("TOPLEFT", 16, -14)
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
    r = CreateFrame("Frame", nil, p)
    r:SetHeight(50)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetTexture(Theme.WHITE); r.bg:SetVertexColor(0, 0, 0, i % 2 == 1 and 0.1 or 0.2); r.bg:SetAllPoints()
    r.mark = UI.Fill(r, "warn", "ARTWORK")
    r.mark:SetPoint("TOPLEFT"); r.mark:SetPoint("BOTTOMLEFT"); r.mark:SetWidth(3)
    r.icon = UI.Icon(r, "dot", 16, "accent"); r.icon:SetPoint("LEFT", 16, 0)
    r.title = UI.Text(r, 14, "text"); r.title:SetPoint("TOPLEFT", 46, -9)
    r.state = UI.Text(r, 11, "muted", nil, nil, true); r.state:SetPoint("LEFT", r.title, "RIGHT", 10, 0)
    r.detail = UI.Text(r, 12, "textDim"); r.detail:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -4)
    r.detail:SetPoint("RIGHT", r, "RIGHT", -150, 0)
    r.button = UI.Button(r, "", 120, 28, function(self) if self.fn then ns.Safe(self.fn) end end)
    r.button:SetPoint("RIGHT", -12, 0)
    p.rows[i] = r
    return r
end

local function updateSummary(p)
    local rows = Setup.Rows(frame.test)
    local open = Setup.OpenCount(rows)
    p.intro:SetText(open == 0 and L.SETUP_SUMMARY_DONE or L.SETUP_SUMMARY_OPEN:format(open))
    local y = (p.intro:GetStringHeight() or 16) + 16
    for i, data in ipairs(rows) do
        local r = summaryRow(p, i)
        Theme.SetIcon(r.icon, data.def.icon)
        r.icon:SetVertexColor(Theme.Color(data.state == "open" and "accent" or "textDim"))
        r.title:SetText(L[data.def.title])
        r.state:SetText(Theme.HexColor(STATE_COLOR[data.state] or "muted", ns.Upper(L["SETUP_STATE_" .. data.state:upper()])))
        r.detail:SetText(data.detail or "")
        r.mark:SetShown(data.state == "open")
        r.button.fn = (not frame.test) and data.fn or nil
        r.button:SetText(data.btn or "")
        r.button:SetShown(data.btn ~= nil)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y)
        r:Show()
        y = y + 52
    end
    for i = #rows + 1, #p.rows do p.rows[i]:Hide() end
    p.restart:ClearAllPoints()
    p.restart:SetPoint("TOPLEFT", 0, -y - 12)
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
    frame.eyebrow:SetText(ns.Upper(L.SETUP_STEP_OF:format(idx, #steps)) .. (frame.test and ("  ·  " .. ns.Upper(L.TEST_TAG:gsub("[%[%]]", ""))) or ""))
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
        return
    end
    if not frame.test then state().done[cur.key] = true end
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
    -- professions are read a few seconds after login
    ns.After(14, function() ns.AfterCombat("setup-auto", Setup.Auto) end)
end)
-- fires right before combat lockdown: the window is in the way in a fight
ns.On("PLAYER_REGEN_DISABLED", function() if frame and frame:IsShown() and not frame.test then frame:Hide() end end)

-- keep it current while open (professions read, settings changed, theme, …)
for _, e in ipairs({ "LG_PROFILE", "LG_PROF_SCANNED", "LG_BLESSINGS", "LG_MODULES", "LG_COOLDOWNS", "LG_THEME" }) do
    ns.On(e, function() if frame and frame:IsShown() then ns.Debounce("setup-update", 0.3, Setup.Update) end end)
end
