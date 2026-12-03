-- Setup assistant (/lg setup): a guided click-through in the main window's
-- look – steps on the left, on the right a live preview of the element (the
-- real quick actions lines and toast, sample look-alikes for the rest, always
-- with made-up names) and its most important settings. Every switch changes
-- the real setting at once; "More settings…" jumps to the page section.
-- The last step is the summary of what is still open (Setup.Rows); later
-- visits open it directly. At login only a hint toast shows (Setup.Auto).
local _, ns = ...
local UI, Theme, L, Names = ns.UI, ns.Theme, ns.L, ns.Names
local Setup = {}
ns.Setup = Setup

local W, H, SIDE_W, HEAD_H, FOOT_H = 980, 640, 220, 100, 64
local PREVIEW_W = 330
local frame

local function settings() return ns.Database.Settings() end
local function modOn(key) return settings().modules[key] ~= false end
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
    { key = "bless", icon = "sparkles", title = "SETUP_BLESS", show = function() return modOn("blessings") and isPaladin() end,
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
    ic:SetSize(20, 20); ic:SetPoint("LEFT"); ic:SetTexture(icon); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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

STEPS = {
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
          s:Slider(L.SCALE, 0.6, 1.4, 0.05, function() return theme.windowScale or 1 end,
              function(v) theme.windowScale = v; ns.Debounce("theme-apply", 0.25, Theme.Apply); refreshCurrent() end,
              { defer = true, fmt = function(v) return ("%d%%"):format(v * 100 + 0.5) end, tip = L.SETUP_SCALE_TIP })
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
              settings().modules.notifylog = v
              ns.Fire("LG_MODULES")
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
          s:Toggle(L.QB_ENABLED, function() return q().enabled end, function(v) q().enabled = v; ns.QuickBar.Layout(); refreshCurrent() end)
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

    { key = "lc", title = "SETUP_STEP_LC", head = "SETUP_HEAD_LC", more = { "council", L.LC_MY_POPUP },
      show = function() return modOn("council") end,
      build = function(p)
          local pop = UI.Panel(p.preview, "bg", "border")
          pop:SetSize(PREVIEW_W - 32, 132)
          pop:SetPoint("TOP", 0, -44)
          local ib = UI.Fill(pop, "borderDim", "BORDER"); ib:SetSize(40, 40); ib:SetPoint("TOPLEFT", 12, -12)
          local ic = pop:CreateTexture(nil, "ARTWORK")
          ic:SetPoint("TOPLEFT", ib, "TOPLEFT", 1, -1); ic:SetPoint("BOTTOMRIGHT", ib, "BOTTOMRIGHT", -1, 1)
          ic:SetTexture(itemIcon(12640, 133073)); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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
    for _, s in ipairs(STEPS) do if not s.show or s.show() then list[#list + 1] = s end end
    return list
end
Setup.VisibleSteps = visibleSteps

---------------------------------------------------------------------------
-- Window (main window look: sidebar, big title, footer)
---------------------------------------------------------------------------
local function stepButton(i)
    local b = frame.stepButtons[i]
    if b then return b end
    b = CreateFrame("Button", nil, frame.side)
    b:SetSize(SIDE_W - 2, 36)
    b.sel = UI.Gradient(b, "accent", 0.15, "BACKGROUND"); b.sel:SetAllPoints()
    b.bar = UI.Fill(b, "accent", "ARTWORK"); b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(3)
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
    b.box = UI.Panel(b, "input", "borderDim")
    b.box:SetSize(20, 20); b.box:SetPoint("LEFT", 16, 0)
    b.num = UI.Text(b.box, 11, "textDim", "CENTER", nil, true); b.num:SetPoint("CENTER", 0, 0)
    b.check = UI.Icon(b.box, "check", 12, "bg"); b.check:SetPoint("CENTER")
    b.flag = UI.Icon(b.box, "flag", 11, "textDim"); b.flag:SetPoint("CENTER")
    b.text = UI.Text(b, 14, "textDim", nil, nil, true)
    b.text:SetPoint("LEFT", 46, 0); b.text:SetPoint("RIGHT", -10, 0)
    b:SetScript("OnClick", function(self) Setup.Go(self.key) end)
    frame.stepButtons[i] = b
    return b
end

local function create()
    -- size and place are kept (account); resizable from the corner like the main window
    local win = settings().setupWin or {}
    settings().setupWin = win
    frame = UI.Panel(UIParent, "bg", "borderDim")
    frame:SetSize(win.w or W, win.h or H)
    frame:SetPoint(win.point or "CENTER", UIParent, win.point or "CENTER", win.x or 0, win.y or 40)
    UI.Float(frame)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(860, 560, 1700, 1200) end
    local function save()
        local point, _, _, x, y = frame:GetPoint()
        win.point, win.x, win.y = point, x, y
        win.w, win.h = frame:GetWidth(), frame:GetHeight()
    end
    _G.LiebeGruesseSetup = frame
    tinsert(UISpecialFrames, "LiebeGruesseSetup")
    local function drag(region)
        region:EnableMouse(true)
        region:RegisterForDrag("LeftButton")
        region:SetScript("OnDragStart", function() frame:StartMoving() end)
        region:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); save() end)
    end

    -- sidebar: crest + name, progress, steps
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", 1, -1); side:SetPoint("BOTTOMLEFT", 1, 1); side:SetWidth(SIDE_W)
    local sbg = UI.Fill(side, "sidebar"); sbg:SetAllPoints()
    local sline = UI.Fill(side, "borderDim", "ARTWORK")
    sline:SetPoint("TOPRIGHT"); sline:SetPoint("BOTTOMRIGHT"); sline:SetWidth(1)
    frame.side = side
    local brand = CreateFrame("Frame", nil, side)
    brand:SetPoint("TOPLEFT"); brand:SetPoint("TOPRIGHT", -1, 0); brand:SetHeight(HEAD_H)
    drag(brand)
    local glow = UI.VGradient(brand, { 1, 1, 1, 0.035 }, { 1, 1, 1, 0 }); glow:SetAllPoints()
    local crest = brand:CreateTexture(nil, "OVERLAY")
    crest:SetTexture(ns.media .. "logo"); crest:SetSize(52, 52); crest:SetPoint("LEFT", 14, 0)
    local n1 = UI.Text(brand, 20, "text"); n1:SetPoint("TOPLEFT", crest, "TOPRIGHT", 10, 2); n1:SetText("Liebe Grüße")
    local n2 = UI.Text(brand, 11, "accent", nil, nil, true); n2:SetPoint("TOPLEFT", n1, "BOTTOMLEFT", 0, -3)
    n2:SetText(ns.Upper(L.SETUP_TITLE))
    frame.kicker = n2
    local bline = UI.Fill(brand, "bronzeDim", "ARTWORK")
    bline:SetPoint("BOTTOMLEFT"); bline:SetPoint("BOTTOMRIGHT"); bline:SetHeight(1)
    -- progress
    frame.progTrack = side:CreateTexture(nil, "ARTWORK")
    frame.progTrack:SetTexture(Theme.WHITE); frame.progTrack:SetVertexColor(1, 1, 1, 0.06)
    frame.progTrack:SetPoint("TOPLEFT", 16, -HEAD_H - 18); frame.progTrack:SetSize(SIDE_W - 34, 4)
    frame.prog = UI.Fill(side, "accent", "OVERLAY")
    frame.prog:SetPoint("TOPLEFT", frame.progTrack, "TOPLEFT"); frame.prog:SetHeight(4)
    frame.progText = UI.Text(side, 11, "muted")
    frame.progText:SetPoint("TOPLEFT", frame.progTrack, "BOTTOMLEFT", 0, -6)
    frame.stepButtons = {}

    -- header: step title and what it is about
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0); header:SetPoint("TOPRIGHT", -1, -1); header:SetHeight(HEAD_H)
    drag(header)
    local hbg = UI.Fill(header, "header"); hbg:SetAllPoints()
    local hline = UI.Fill(header, "borderDim", "ARTWORK")
    hline:SetPoint("BOTTOMLEFT"); hline:SetPoint("BOTTOMRIGHT"); hline:SetHeight(1)
    frame.title = UI.Text(header, 30, "text", nil, nil, true)
    frame.title:SetPoint("TOPLEFT", 30, -22)
    frame.sub = UI.Text(header, 13, "textDim")
    frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 1, -8)
    frame.sub:SetPoint("RIGHT", header, "RIGHT", -70, 0)
    frame.sub:SetWordWrap(true)
    frame.sub:SetJustifyH("LEFT")
    local close = UI.IconButton(header, "x", 34, function() frame:Hide() end, true)
    close:SetPoint("TOPRIGHT", -14, -14)
    close.tip = L.CLOSE

    -- footer: More settings on the left, Back / Skip / Next on the right
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0); footer:SetPoint("BOTTOMRIGHT", -1, 1); footer:SetHeight(FOOT_H)
    local fbg = UI.Fill(footer, "header"); fbg:SetAllPoints()
    local fline = UI.Fill(footer, "borderDim", "ARTWORK")
    fline:SetPoint("TOPLEFT"); fline:SetPoint("TOPRIGHT"); fline:SetHeight(1)
    frame.more = UI.Button(footer, L.SETUP_MORE, 170, 34, function() Setup.More() end, "settings")
    frame.more:SetPoint("LEFT", 24, 0)
    frame.next = UI.Button(footer, L.SETUP_NEXT, 150, 34, function() Setup.Next() end)
    frame.next:SetPoint("RIGHT", -24, 0)
    UI.AccentButton(frame.next)
    frame.skip = UI.Button(footer, L.SETUP_SKIP, 110, 34, function() Setup.Step(1) end)
    frame.skip:SetPoint("RIGHT", frame.next, "LEFT", -8, 0)
    frame.back = UI.Button(footer, L.SETUP_BACK, 110, 34, function() Setup.Step(-1) end)
    frame.back:SetPoint("RIGHT", frame.skip, "LEFT", -8, 0)

    -- content
    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 28, -18)
    content:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -24, 14)
    if content.SetClipsChildren then content:SetClipsChildren(true) end
    frame.content = content
    frame.panes = {}
    frame:HookScript("OnHide", function() GameTooltip:Hide() end)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(footer:GetFrameLevel() + 5)
    local gt = grip:CreateTexture(nil, "OVERLAY")
    gt:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    gt:SetAllPoints()
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() frame:StopMovingOrSizing(); save() end)
    frame.grip = grip
end

-- the pane of a step (built the first time it is shown)
local function pane(step)
    local p = frame.panes[step.key]
    if p then return p end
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
    else
        p.preview = darkBox(p)
        p.preview:SetPoint("TOPLEFT"); p.preview:SetPoint("BOTTOMLEFT"); p.preview:SetWidth(PREVIEW_W)
        p.previewCap = caption(p.preview, L.SETUP_PREVIEW)
        p.previewCap:SetPoint("TOPLEFT", 16, -14)
        p.formHolder = CreateFrame("Frame", nil, p)
        p.formHolder:SetPoint("TOPLEFT", p.preview, "TOPRIGHT", 22, 0)
        p.formHolder:SetPoint("BOTTOMRIGHT")
        p.form = UI.Form(p.formHolder)
        p.form.noIndex = true
        p.form.scroll:SetPoint("TOPLEFT", 0, 14)
        p.form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
        ns.Safe(step.build, p)
        p.form:Layout()
    end
    p:Hide()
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
    -- sidebar
    local y = -HEAD_H - 48
    local done, total = 0, 0
    for i, s in ipairs(steps) do
        local b = stepButton(i)
        b.key = s.key
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, y)
        y = y - 38
        local on, isDone = s.key == step.key, state().done[s.key] == true
        if not s.summary then total = total + 1; if isDone then done = done + 1 end end
        b.sel:SetShown(on); b.bar:SetShown(on)
        b.text:SetText(L[s.title])
        b.text:SetTextColor(Theme.Color(on and "text" or "textDim"))
        -- the summary has a flag instead of a number
        b.num:SetText(tostring(i))
        local checked = isDone or (s.summary and state().finished == true)
        b.check:SetShown(checked)
        b.flag:SetShown(s.summary and not checked)
        b.num:SetShown(not checked and not s.summary)
        if checked then b.box:SetBackdropColor(Theme.Color("accent")); b.box:SetBackdropBorderColor(Theme.Color("accent"))
        else b.box:SetBackdropColor(Theme.Color("input")); b.box:SetBackdropBorderColor(Theme.Color(on and "accent" or "borderDim")) end
        b:Show()
    end
    for i = #steps + 1, #frame.stepButtons do frame.stepButtons[i]:Hide() end
    frame.prog:SetWidth(math.max(1, (SIDE_W - 34) * (total > 0 and done / total or 0)))
    frame.prog:SetShown(done > 0)
    frame.progText:SetText(L.SETUP_PROGRESS:format(done, total))
    -- header
    frame.title:SetText(L[step.title])
    frame.sub:SetText(L[step.head] or "")
    -- content
    for key, p in pairs(frame.panes) do if key ~= step.key then p:Hide() end end
    local p = pane(step)
    p:Show()
    if step.summary then updateSummary(p)
    else
        p.form:Refresh()
        if step.refresh then ns.Safe(step.refresh, p) end
    end
    -- footer
    frame.more:SetShown(step.more ~= nil)
    frame.back:SetEnabled(idx > 1)
    frame.skip:SetShown(not step.summary)
    frame.next:SetText(step.summary and L.SETUP_FINISH or (idx == #steps - 1 and L.SETUP_TO_SUMMARY or L.SETUP_NEXT))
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
    frame.kicker:SetText(ns.Upper(L.SETUP_TITLE) .. (test and ("  ·  " .. ns.Upper(L.TEST_TAG:gsub("[%[%]]", ""))) or ""))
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
