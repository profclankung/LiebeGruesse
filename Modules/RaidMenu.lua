-- Raid menu: the most used raid things in one place, as a small button (next
-- to the bell, placed with "Move elements") or as a bar at a screen edge that
-- slides out under the mouse. Sections fold open and closed (remembered).
-- Pull timer = the game's own countdown (C_PartyInfo.DoCountdown): auras and
-- boss mods show it as always, the addon draws nothing of its own.
-- Off by default (General settings › Raid Menu). Nothing secure: every entry
-- is a plain click, the frames are only built when the menu is switched on.
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L

local RM = {}
ns.RaidMenu = RM

local ENTRIES = { "pull", "ready", "readywin", "role", "bless", "council", "cooldowns", "attune", "runs" }
RM.ENTRIES = ENTRIES
local ENTRY_ON = { pull = true, ready = true, readywin = true, role = true, bless = true, council = true, cooldowns = true,
    attune = false, runs = false }

function RM.Settings()
    local s = ns.Database.Settings()
    s.raidmenu = type(s.raidmenu) == "table" and s.raidmenu or {}
    local o = s.raidmenu
    if o.enabled == nil then o.enabled = false end
    if o.style ~= "edge" then o.style = "button" end
    if o.edge ~= "left" and o.edge ~= "right" then o.edge = "top" end
    o.edgePos = math.max(0, math.min(100, tonumber(o.edgePos) or 50))
    if o.open ~= "hover" then o.open = "click" end
    if o.show ~= "group" and o.show ~= "raid" then o.show = "always" end
    if o.who ~= "lead" then o.who = "all" end
    if o.combatHide == nil then o.combatHide = true end
    o.pulls = type(o.pulls) == "table" and o.pulls or {}
    for i, d in ipairs({ 10, 15, 30 }) do
        local v = math.floor(tonumber(o.pulls[i]) or d)
        o.pulls[i] = math.max(1, math.min(60, v))
    end
    if o.custom == nil then o.custom = true end
    o.customSec = math.max(1, math.min(60, math.floor(tonumber(o.customSec) or 8)))
    o.entries = type(o.entries) == "table" and o.entries or {}
    for _, k in ipairs(ENTRIES) do if o.entries[k] == nil then o.entries[k] = ENTRY_ON[k] end end
    o.folded = type(o.folded) == "table" and o.folded or {}
    return o
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
function RM.Countdown(n)
    if C_PartyInfo and C_PartyInfo.DoCountdown then C_PartyInfo.DoCountdown(n) end
end
local function moduleOn(key) return ns.Database.ModuleOn(key) end
local function hasRolePoll() return type(InitiateRolePoll) == "function" end

-- the menu's content: sections of rows. kind: "pull" (the pull buttons) or "item"
-- (icon, text, run); only = the edge bar shows it as a button of its own
function RM.Sections()
    local o = RM.Settings()
    local e = o.entries
    local out = {}
    local function sec(key, title, rows, note)
        if #rows > 0 then out[#out + 1] = { key = key, title = title, rows = rows, note = note } end
    end
    sec("pull", L.RM_SEC_PULL, e.pull and { { kind = "pull" } } or {})
    local checks = {}
    if e.ready then checks[#checks + 1] = { kind = "item", icon = "check", text = L.RM_READY, run = function() if DoReadyCheck then DoReadyCheck() end end } end
    if e.readywin and moduleOn("readycheck") then checks[#checks + 1] = { kind = "item", icon = "lg-readycheck", text = L.RM_READYWIN, run = function() ns.ReadyCheck.Open() end } end
    if e.role and hasRolePoll() then checks[#checks + 1] = { kind = "item", icon = "users", text = L.RM_ROLE, run = function() InitiateRolePoll() end } end
    sec("checks", L.RM_SEC_CHECKS, checks)
    local bless = {}
    if e.bless and moduleOn("blessings") then
        bless[#bless + 1] = { kind = "item", icon = "sparkles", text = L.BLESS_SMART, run = function()
            if ns.Blessings.Suggest() then ns.Print(L.BLESS_SUGGESTED) else ns.Print(L.BLESS_CANT_EDIT) end
        end }
        bless[#bless + 1] = { kind = "item", icon = "arrow-left-right", text = L.KEY_ASSIGN, run = function() ns.BlessAssign.Toggle() end }
        bless[#bless + 1] = { kind = "item", icon = "layout-grid", text = L.KEY_BLESSBAR, run = function() ns.BlessingsBar.ToggleShown() end }
    end
    sec("bless", L.RM_SEC_BLESS, bless)
    local tools = {}
    if e.council and moduleOn("council") then tools[#tools + 1] = { kind = "item", icon = "gem", text = L.KEY_COUNCIL, run = function() ns.CouncilWindow.Toggle() end } end
    if e.cooldowns and moduleOn("cooldowns") then tools[#tools + 1] = { kind = "item", icon = "timer", text = L.RM_COOLDOWNS, run = function() ns.Window.Show("cooldowns") end } end
    if e.attune and moduleOn("attune") then tools[#tools + 1] = { kind = "item", icon = "shield", text = L.RM_ATTUNE, run = function() ns.Window.Show("attune") end } end
    if e.runs and moduleOn("runs") then tools[#tools + 1] = { kind = "item", icon = "flag", text = L.RM_RUNS, run = function() ns.Window.Show("runs") end } end
    sec("tools", L.RM_SEC_TOOLS, tools)
    return out
end

-- the footer: empty since "move elements" and "open LG" left the menu (12-12)
function RM.Footer() return {} end

---------------------------------------------------------------------------
-- The menu panel (shared by the button and the edge bar). only = one
-- section's key (the edge bar's small menus) or nil for everything.
---------------------------------------------------------------------------
local MENU_W, HEAD_H, ROW_H = 250, 26, 26
local menu
local pools = { head = {}, item = {}, pull = {} }

local function take(kind, i, make)
    local p = pools[kind]
    if not p[i] then p[i] = make() end
    p[i]:Show()
    return p[i]
end

local function itemRow()
    local b = CreateFrame("Button", nil, menu.body)
    b:SetHeight(ROW_H)
    b.hl = UI.Fill(b, "hover", "BACKGROUND"); b.hl:SetAllPoints(); b.hl:Hide()
    b.icon = UI.Icon(b, "check", 14, "textDim"); b.icon:SetPoint("LEFT", 12, 0)
    b.text = UI.Text(b, 12, "text"); b.text:SetPoint("LEFT", 34, 0); b.text:SetPoint("RIGHT", -10, 0)
    b:SetScript("OnEnter", function(self) self.hl:Show(); RM.KeepOpen() end)
    b:SetScript("OnLeave", function(self) self.hl:Hide() end)
    b:SetScript("OnClick", function(self)
        if self.def and self.def.run then ns.Safe(self.def.run) end
        RM.CloseMenu()
    end)
    return b
end

local function headRow()
    local b = CreateFrame("Button", nil, menu.body, "BackdropTemplate")
    b:SetHeight(HEAD_H)
    UI.Skin(b, "row", "borderDim")
    b.chev = UI.Icon(b, "chevron-down", 11, "accent"); b.chev:SetPoint("LEFT", 10, 0)
    b.text = UI.Text(b, 11, "accent", "LEFT", nil, true); b.text:SetPoint("LEFT", 26, 0)
    b:SetScript("OnEnter", function() RM.KeepOpen() end)
    b:SetScript("OnClick", function(self)
        local f = RM.Settings().folded
        f[self.key] = not f[self.key] or nil
        RM.Layout(menu.only)
    end)
    return b
end

local function pullRow()
    local f = CreateFrame("Frame", nil, menu.body)
    f:SetHeight(58)
    f.buttons = {}
    for i = 1, 3 do
        local b = UI.Button(f, "", 40, 24, function(self) RM.Countdown(self.sec); RM.CloseMenu() end)
        b:SetPoint("TOPLEFT", 10 + (i - 1) * 44, -6)
        b:HookScript("OnEnter", function() RM.KeepOpen() end)
        f.buttons[i] = b
    end
    f.edit = UI.EditBox(f, 36, 24)
    f.edit:SetNumeric(true)
    f.edit:SetMaxLetters(2)
    f.edit:SetPoint("TOPRIGHT", -54, -6)
    f.edit:HookScript("OnEnter", function() RM.KeepOpen() end)
    local function go()
        local n = tonumber(f.edit:GetText() or "")
        if n and n > 0 then
            RM.Settings().customSec = math.min(60, n)
            RM.Countdown(math.min(60, n))
            RM.CloseMenu()
        end
    end
    f.edit.onEnter = go
    f.go = UI.Button(f, L.RM_GO, 40, 24, go)
    f.go:SetPoint("TOPRIGHT", -10, -6)
    f.go:HookScript("OnEnter", function() RM.KeepOpen() end)
    f.note = UI.Text(f, 10, "muted"); f.note:SetPoint("BOTTOMLEFT", 10, 8)
    f.note:SetText(L.RM_PULL_NOTE)
    f.cancel = CreateFrame("Button", nil, f)
    f.cancel:SetSize(60, 16); f.cancel:SetPoint("BOTTOMRIGHT", -10, 6)
    f.cancel.text = UI.Text(f.cancel, 11, "bad", "RIGHT", nil, true); f.cancel.text:SetAllPoints()
    f.cancel.text:SetText(L.RM_CANCEL)
    f.cancel:SetScript("OnClick", function() RM.Countdown(0); RM.CloseMenu() end)
    f.cancel:SetScript("OnEnter", function() RM.KeepOpen() end)
    return f
end

local function createMenu()
    menu = CreateFrame("Frame", "LiebeGruesseRaidMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:SetWidth(MENU_W)
    UI.Skin(menu, "bg", "border")
    menu:EnableMouse(true)
    menu:Hide()
    menu.logo = menu:CreateTexture(nil, "ARTWORK")
    menu.logo:SetTexture("Interface\\AddOns\\LiebeGruesse\\Media\\icon")
    menu.logo:SetSize(24, 24); menu.logo:SetPoint("TOPLEFT", 10, -8)
    menu.title = UI.Text(menu, 13, "text", "LEFT", nil, true); menu.title:SetPoint("TOPLEFT", 42, -8)
    menu.title:SetText(L.RM_TITLE)
    menu.sub = UI.Text(menu, 10, "muted"); menu.sub:SetPoint("TOPLEFT", 42, -24)
    menu.gear = UI.IconButton(menu, "settings", 22, function() RM.CloseMenu(); ns.Window.Show("raidmenu") end)
    menu.gear:SetPoint("TOPRIGHT", -8, -8)
    menu.body = CreateFrame("Frame", nil, menu)
    menu.body:SetPoint("TOPLEFT", 1, -40)
    menu.body:SetPoint("TOPRIGHT", -1, -40)
    menu.foot = CreateFrame("Frame", nil, menu)
    menu.foot:SetHeight(34)
    menu.foot:SetPoint("BOTTOMLEFT", 1, 1); menu.foot:SetPoint("BOTTOMRIGHT", -1, 1)
    menu.footButtons = {}
    menu:SetScript("OnEnter", function() RM.KeepOpen() end)
    menu:SetScript("OnLeave", function() RM.MaybeClose() end)
    menu:SetScript("OnHide", function() if RM.bar then RM.MaybeCloseBar() end end)
    -- Esc closes it
    tinsert(UISpecialFrames, "LiebeGruesseRaidMenu")
end

local function groupLine()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local kind = IsInRaid() and L.RM_RAID or (n > 0 and L.RM_PARTY or L.RM_SOLO)
    local lead = ns.IsGroupLead() and (" · " .. L.RM_YOU_LEAD) or ""
    if n > 0 then return ("%s · %d%s"):format(kind, n, lead) end
    return kind
end

-- builds the rows (only: one section); returns the height
function RM.Layout(only)
    if not menu then createMenu() end
    menu.only = only
    for _, p in pairs(pools) do for _, f in ipairs(p) do f:Hide() end end
    local o = RM.Settings()
    local y, n = 0, { head = 0, item = 0, pull = 0 }
    for _, s in ipairs(RM.Sections()) do
        if not only or only == s.key then
            local folded = not only and o.folded[s.key]
            if not only then
                n.head = n.head + 1
                local h = take("head", n.head, headRow)
                h.key = s.key
                h.text:SetText(s.title:upper())
                h.chev:SetTexture(Theme.Icon(folded and "chevron-right" or "chevron-down", 11))
                h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("TOPRIGHT", 0, -y)
                y = y + HEAD_H
            end
            if not folded then
                y = y + 2
                for _, r in ipairs(s.rows) do
                    if r.kind == "pull" then
                        n.pull = n.pull + 1
                        local f = take("pull", n.pull, pullRow)
                        for i, b in ipairs(f.buttons) do b.sec = o.pulls[i]; b:SetText(tostring(o.pulls[i])) end
                        f.edit:SetShown(o.custom); f.go:SetShown(o.custom)
                        if not f.edit:HasFocus() then f.edit:SetText(tostring(o.customSec)) end
                        f:ClearAllPoints(); f:SetPoint("TOPLEFT", 0, -y); f:SetPoint("TOPRIGHT", 0, -y)
                        y = y + f:GetHeight()
                    else
                        n.item = n.item + 1
                        local b = take("item", n.item, itemRow)
                        b.def = r
                        b.icon:SetTexture(Theme.Icon(r.icon, 14))
                        b.text:SetText(r.text)
                        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -y); b:SetPoint("TOPRIGHT", 0, -y)
                        y = y + ROW_H
                    end
                end
                y = y + 2
            end
        end
    end
    menu.body:SetHeight(math.max(1, y))
    -- footer (whole menu only)
    for _, b in ipairs(menu.footButtons) do b:Hide() end
    local foot = not only and RM.Footer() or {}
    local x = 8
    for i, d in ipairs(foot) do
        local b = menu.footButtons[i]
        if not b then
            b = UI.Button(menu.foot, "", 100, 24, function(self) ns.Safe(self.run); RM.CloseMenu() end)
            b:HookScript("OnEnter", function() RM.KeepOpen() end)
            menu.footButtons[i] = b
        end
        b.run = d.run
        b:SetText(d.text)
        if b.icon then b.icon:SetTexture(Theme.Icon(d.icon, 13)) end
        b:ClearAllPoints(); b:SetPoint("LEFT", x, 0)
        b:Show()
        x = x + b:GetWidth() + 6
    end
    menu.foot:SetShown(#foot > 0)
    menu.sub:SetText(groupLine())
    local top = only and 0 or 40
    menu.logo:SetShown(not only); menu.title:SetShown(not only); menu.sub:SetShown(not only); menu.gear:SetShown(not only)
    menu.body:ClearAllPoints()
    menu.body:SetPoint("TOPLEFT", 1, -(top + 1)); menu.body:SetPoint("TOPRIGHT", -1, -(top + 1))
    local h = top + y + 2 + (#foot > 0 and 36 or 0)
    menu:SetHeight(h)
    return h
end

-- opens the menu at a frame (the button or a bar entry), toward the screen middle
function RM.OpenMenu(anchor, only)
    if not menu then createMenu() end
    if menu:IsShown() and menu.anchor == anchor and menu.only == only then RM.CloseMenu(); return end
    RM.Layout(only)
    menu.anchor = anchor
    menu:ClearAllPoints()
    local x, y = anchor:GetCenter()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    x, y = (x or 0) * (anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()), (y or 0) * (anchor:GetEffectiveScale() / UIParent:GetEffectiveScale())
    local o = RM.Settings()
    if o.style == "edge" and o.edge == "left" then menu:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
    elseif o.style == "edge" and o.edge == "right" then menu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -4, 0)
    elseif y > h / 2 then
        menu:SetPoint(x > w / 2 and "TOPRIGHT" or "TOPLEFT", anchor, x > w / 2 and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -4)
    else
        menu:SetPoint(x > w / 2 and "BOTTOMRIGHT" or "BOTTOMLEFT", anchor, x > w / 2 and "TOPRIGHT" or "TOPLEFT", 0, 4)
    end
    menu:Show()
    RM.KeepOpen()
end
function RM.CloseMenu() if menu then menu:Hide() end end
-- (key binding) the whole menu at the button, or the bar slides out
function RM.Toggle()
    local o = RM.Settings()
    if not o.enabled then ns.Print(L.RM_OFF); return end
    if RM.MenuShown() then RM.CloseMenu(); RM.MaybeCloseBar(); return end
    RM.Update()
    if o.style == "button" and RM.button and RM.button:IsShown() then RM.OpenMenu(RM.button)
    elseif RM.strip and RM.strip:IsShown() then RM.ShowBar(); RM.OpenMenu(RM.bar) end
end
function RM.MenuShown() return menu ~= nil and menu:IsShown() end
RM.menuFrame = function() return menu end

-- mouse-over opening: the menu stays while the mouse is over it, the button or the bar
local closeAt
function RM.KeepOpen() closeAt = nil end
local function over(f) return f and f:IsShown() and f:IsMouseOver() end
function RM.MaybeClose()
    local o = RM.Settings()
    if not (o.open == "hover" or o.style == "edge") then return end
    closeAt = GetTime() + 0.5
    ns.After(0.55, function()
        if not closeAt or GetTime() < closeAt then return end
        if over(menu) or over(RM.button) or over(RM.bar) then closeAt = nil; return end
        local p = pools.pull[1]
        if p and p.edit:HasFocus() then return end
        RM.CloseMenu()
        RM.MaybeCloseBar()
    end)
end

---------------------------------------------------------------------------
-- A · the button (next to the bell)
---------------------------------------------------------------------------
local function createButton()
    local b = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    RM.button = b
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    UI.Skin(b, "bg", "bronzeDim")
    b.icon = UI.Icon(b, "flag", 16, "accent"); b.icon:SetPoint("CENTER")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then ns.Window.Show("raidmenu"); return end
        RM.OpenMenu(self)
    end)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(Theme.Color("accent"))
        if RM.Settings().open == "hover" then
            if not RM.MenuShown() then RM.OpenMenu(self) end
            RM.KeepOpen()
        else
            UI.Tooltip(self, L.RM_TITLE, { L.RM_BUTTON_TIP })
        end
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(Theme.Color("bronzeDim")); GameTooltip:Hide()
        RM.MaybeClose()
    end)
    ns.Movers.Attach("raidMenu", b)
    b.ctl = ns.Movers.Controls("raidMenu", b, { size = 14, point = { "BOTTOMLEFT", b, "TOPLEFT", -4, 9 },
        close = function()
            RM.Settings().enabled = false
            RM.Update()
            ns.Print(L.RM_HIDDEN)
        end, closeTip = { L.RM_HIDE } })
end

---------------------------------------------------------------------------
-- B · the bar at a screen edge: a thin strip, the mouse slides the bar out
---------------------------------------------------------------------------
local BAR_H = 30
local function barEntries()
    local o = RM.Settings()
    local e, out = o.entries, {}
    local secs = {}
    for _, s in ipairs(RM.Sections()) do secs[s.key] = s end
    if secs.pull then out[#out + 1] = { icon = "timer", text = L.RM_BAR_PULL, only = "pull" } end
    if secs.checks then
        for _, r in ipairs(secs.checks.rows) do out[#out + 1] = { icon = r.icon, text = r.text, run = r.run } end
    end
    if secs.bless then out[#out + 1] = { icon = "sparkles", text = L.RM_SEC_BLESS, only = "bless" } end
    if secs.tools then
        for _, r in ipairs(secs.tools.rows) do out[#out + 1] = { icon = r.icon, text = r.text, run = r.run } end
    end
    for _, d in ipairs(RM.Footer()) do out[#out + 1] = d end
    return out
end

local function createBar()
    local strip = CreateFrame("Frame", nil, UIParent)
    RM.strip = strip
    strip:SetFrameStrata("MEDIUM")
    strip.fill = UI.Fill(strip, "accent", "ARTWORK"); strip.fill:SetAllPoints(); strip.fill:SetAlpha(0.8)
    strip:EnableMouse(true)
    strip:SetScript("OnEnter", function() RM.ShowBar() end)

    local bar = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    RM.bar = bar
    bar:SetFrameStrata("HIGH")
    UI.Skin(bar, "bg", "border")
    bar:EnableMouse(true)
    bar:Hide()
    bar.buttons = {}
    bar:SetScript("OnEnter", function() RM.KeepOpen() end)
    bar:SetScript("OnLeave", function() RM.MaybeClose() end)
    bar.logo = bar:CreateTexture(nil, "ARTWORK")
    bar.logo:SetTexture("Interface\\AddOns\\LiebeGruesse\\Media\\icon")
    bar.logo:SetSize(20, 20)
end

function RM.LayoutBar()
    local bar, strip, o = RM.bar, RM.strip, RM.Settings()
    if not bar then return end
    local list = barEntries()
    local vertical = o.edge ~= "top"
    for _, b in ipairs(bar.buttons) do b:Hide() end
    bar.logo:ClearAllPoints()
    bar.logo:SetPoint(vertical and "TOP" or "LEFT", vertical and 0 or 6, vertical and -6 or 0)
    local pos = 32
    local widest = 0
    for i, d in ipairs(list) do
        local b = bar.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, bar)
            b.hl = UI.Fill(b, "hover", "BACKGROUND"); b.hl:SetAllPoints(); b.hl:Hide()
            b.icon = UI.Icon(b, "check", 14, "textDim")
            b.text = UI.Text(b, 12, "text")
            b.chev = UI.Icon(b, "chevron-down", 10, "muted")
            b:SetScript("OnEnter", function(self)
                self.hl:Show(); RM.KeepOpen()
                if self.def.only then RM.OpenMenu(self, self.def.only) elseif RM.MenuShown() then RM.CloseMenu() end
            end)
            b:SetScript("OnLeave", function(self) self.hl:Hide(); RM.MaybeClose() end)
            b:SetScript("OnClick", function(self)
                if self.def.only then RM.OpenMenu(self, self.def.only); return end
                ns.Safe(self.def.run)
                RM.CloseMenu()
            end)
            bar.buttons[i] = b
        end
        b.def = d
        b.icon:SetTexture(Theme.Icon(d.icon, 14))
        b.text:SetText(d.text)
        b.icon:ClearAllPoints(); b.icon:SetPoint("LEFT", 10, 0)
        b.text:ClearAllPoints(); b.text:SetPoint("LEFT", 30, 0)
        b.chev:ClearAllPoints(); b.chev:SetPoint("LEFT", b.text, "RIGHT", 5, 0); b.chev:SetShown(d.only ~= nil)
        local w = math.ceil((b.text:GetStringWidth() or 40) + 42 + (d.only and 15 or 0))
        widest = math.max(widest, w)
        b:ClearAllPoints()
        if vertical then
            b:SetHeight(BAR_H)
            b:SetPoint("TOPLEFT", 0, -pos); b:SetPoint("TOPRIGHT", 0, -pos)
            pos = pos + BAR_H
        else
            b:SetSize(w, BAR_H)
            b:SetPoint("LEFT", pos, 0)
            pos = pos + w
        end
        b:Show()
    end
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local f = o.edgePos / 100
    bar:ClearAllPoints(); strip:ClearAllPoints()
    if vertical then
        bar:SetSize(math.max(widest, 120), pos + 4)
        local y = -(H - bar:GetHeight()) * f
        local side = o.edge == "left" and "LEFT" or "RIGHT"
        bar:SetPoint("TOP" .. side, UIParent, "TOP" .. side, 0, y)
        strip:SetSize(5, math.min(160, bar:GetHeight()))
        strip:SetPoint(side, bar, side, 0, 0)
    else
        bar:SetSize(pos + 6, BAR_H + 2)
        local x = (W - bar:GetWidth()) * f
        bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, 0)
        strip:SetSize(math.min(200, bar:GetWidth()), 5)
        strip:SetPoint("TOP", bar, "TOP", 0, 0)
    end
end

function RM.ShowBar()
    if not RM.bar then return end
    RM.LayoutBar()
    RM.bar:Show()
    RM.KeepOpen()
end
function RM.MaybeCloseBar()
    if not RM.bar or not RM.bar:IsShown() then return end
    if over(RM.bar) or over(menu) or over(RM.strip) then return end
    if RM.unlockedPreview then return end
    RM.bar:Hide()
end

---------------------------------------------------------------------------
-- When it shows
---------------------------------------------------------------------------
function RM.Visible()
    local o = RM.Settings()
    if not o.enabled then return false end
    if o.show == "group" and not IsInGroup() then return false end
    if o.show == "raid" and not IsInRaid() then return false end
    if o.who == "lead" and not ns.IsGroupLead() then return false end
    if o.combatHide and ns.InCombat() then return false end
    return true
end

function RM.Update()
    local o = RM.Settings()
    ns.Movers.SetDisabled("raidMenu", not (o.enabled and o.style == "button"))
    local samples = ns.Movers.ShowSamples() and o.enabled
    local show = RM.Visible() or samples
    local wantButton = show and o.style == "button"
    local wantBar = show and o.style == "edge"
    if wantButton and not RM.button then createButton() end
    if wantBar and not RM.bar then createBar() end
    if RM.button then RM.button:SetShown(wantButton) end
    RM.unlockedPreview = samples and o.style == "edge"
    if RM.strip then
        RM.strip:SetShown(wantBar)
        if wantBar then RM.LayoutBar() else RM.bar:Hide() end
        if wantBar and RM.unlockedPreview then RM.bar:Show() elseif RM.bar:IsShown() and not RM.MenuShown() then RM.MaybeCloseBar() end
    end
    if not show and menu then menu:Hide() end
    if menu and menu:IsShown() then RM.Layout(menu.only) end
end

local function later() ns.Debounce("raid-menu", 0.2, RM.Update) end
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "ENCOUNTER_START", "ENCOUNTER_END", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    ns.On(e, later)
end
ns.On("PLAYER_REGEN_DISABLED", function() if RM.Settings().combatHide then RM.CloseMenu() end end)
ns.On("LG_MOVERS", later)
ns.On("LG_MODULES", later)
ns.On("LG_READY", function()
    ns.Movers.Anchor("raidMenu", L.RM_TITLE, { "TOPRIGHT", "TOPRIGHT", -200, -20 }, 32, 32, nil, { icon = "flag", scalable = true, preview = false,
        settings = function() ns.Window.Show("raidmenu") end })
    ns.After(2, RM.Update)
end)

---------------------------------------------------------------------------
-- General settings › Raid Menu
---------------------------------------------------------------------------
-- the menu for the settings band (design 3): the button (or the edge bar) and
-- the open menu with the entries that are on and the pull timer buttons
function RM.PaintPreview(stage)
    local p = stage.rmPreview
    if not p then
        p = CreateFrame("Frame", nil, stage)
        p:SetPoint("TOPLEFT")
        p.btn = UI.Panel(p, "bg", "accent")
        p.btn:SetSize(32, 32)
        p.btn:SetPoint("TOPLEFT")
        p.icon = UI.Icon(p.btn, "flag", 16, "accent")
        p.icon:SetPoint("CENTER")
        p.menu = UI.Panel(p, "panel", "borderDim")
        p.menu:SetPoint("TOPLEFT", p.btn, "TOPRIGHT", 6, 0)
        p.pulls = UI.Text(p.menu, 11, "textDim")
        p.pulls:SetPoint("TOPLEFT", 10, -8)
        p.lines = {}
        stage.rmPreview = p
    end
    local o = RM.Settings()
    local edge = o.style == "edge"
    p.btn:SetSize(edge and 140 or 32, edge and 8 or 32)
    p.icon:SetShown(not edge)
    p.menu:ClearAllPoints()
    if edge then p.menu:SetPoint("TOPLEFT", p.btn, "BOTTOMLEFT", 0, -4) else p.menu:SetPoint("TOPLEFT", p.btn, "TOPRIGHT", 6, 0) end
    local pulls = {}
    for i = 1, 3 do pulls[#pulls + 1] = tostring(o.pulls[i] or "") end
    p.pulls:SetText(L.RM_SEC_PULL .. ":  " .. table.concat(pulls, " · ") .. (o.custom and "  · …" or ""))
    local n = 0
    for _, k in ipairs(ENTRIES) do
        if o.entries[k] and k ~= "pull" then
            n = n + 1
            local fs = p.lines[n] or UI.Text(p.menu, 12, "text")
            p.lines[n] = fs
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", 10, -10 - n * 20)
            fs:SetText(L["RM_E_" .. k:upper()] or k)
            fs:Show()
        end
    end
    for i = n + 1, #p.lines do p.lines[i]:Hide() end
    p.menu:SetSize(190, 22 + n * 20 + 8)
    local w = edge and math.max(140, 190) or (32 + 6 + 190)
    local h = edge and (8 + 4 + p.menu:GetHeight()) or math.max(32, p.menu:GetHeight())
    p:SetSize(w, h)
    return w, h
end

UI.AddPage("raidmenu", L.PAGE_RAIDMENU, 88.8, function(content, page)
    local form = UI.Form(content)
    page.Search = function(text) return form:Filter(text) end
    page.SearchEnter = function() form:JumpFirst() end
    page.head = L.HEAD_RAIDMENU
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    local o = RM.Settings
    local function set(key) return function(v) o()[key] = v; RM.Update() end end
    -- design 3: the menu as a band above the settings
    local live = UI.LivePreview(RM.PaintPreview)
    UI.StickyPreview(form, live, L.RM_LIVE_NOTE)
    UI.PreviewActions(live, {
        { L.RM_TRY, function() RM.Settings().enabled = true; RM.Update(); if RM.button and RM.button:IsShown() then RM.OpenMenu(RM.button) elseif RM.strip then RM.ShowBar() end; form:Refresh() end, icon = "flag", width = 150 },
        { L.KEY_MOVERS, function() ns.Window.ToggleMovers() end, icon = "move", width = 150 },
    })
    local function isEdge() return o().style == "edge" end

    local look = form:Section(L.RM_SEC_LOOK)
    look:Toggle(L.RM_ENABLED, function() return o().enabled end, set("enabled"))
    look:Segment(L.RM_STYLE, { { value = "button", text = L.RM_STYLE_BUTTON }, { value = "edge", text = L.RM_STYLE_EDGE } },
        function() return o().style end, set("style"), { width = 220 })
    look:Segment(L.RM_EDGE, { { value = "top", text = L.RM_EDGE_TOP }, { value = "left", text = L.RM_EDGE_LEFT }, { value = "right", text = L.RM_EDGE_RIGHT } },
        function() return o().edge end, set("edge"), { width = 220, show = isEdge })
    look:Slider(L.RM_EDGE_POS, 0, 100, 1, function() return o().edgePos end, set("edgePos"), { show = isEdge, fmt = function(v) return v .. "%" end })
    look:Segment(L.RM_OPEN_ON, { { value = "click", text = L.RM_OPEN_CLICK }, { value = "hover", text = L.RM_OPEN_HOVER } },
        function() return o().open end, set("open"), { width = 220, show = function() return not isEdge() end })

    -- where and for whom it shows: its own card (design 3)
    local where = form:Section(L.VIS_WHERE)
    where:Dropdown(L.RM_SHOW, { { value = "always", text = L.RM_SHOW_ALWAYS }, { value = "group", text = L.RM_SHOW_GROUP }, { value = "raid", text = L.RM_SHOW_RAID } },
        function() return o().show end, set("show"))
    where:Dropdown(L.RM_WHO, { { value = "all", text = L.RM_WHO_ALL }, { value = "lead", text = L.RM_WHO_LEAD } },
        function() return o().who end, set("who"))
    where:Toggle(L.RM_COMBAT, function() return o().combatHide end, set("combatHide"))

    local pull = form:Section(L.RM_SEC_PULL)
    pull:Note(L.RM_PULL_HINT, { height = 30 })
    for i = 1, 3 do
        pull:Edit(L.RM_PULL_BUTTON:format(i), function() return tostring(o().pulls[i]) end, function(v)
            local n = tonumber(v)
            if n and n >= 1 and n <= 60 then o().pulls[i] = math.floor(n) end
            RM.Update(); form:Refresh()
        end, { width = 80 })
    end
    pull:Toggle(L.RM_CUSTOM, function() return o().custom end, set("custom"))

    local ent = form:Section(L.RM_SEC_ENTRIES, { grid = true, summary = function()
        local on, all = 0, 0
        for _, k in ipairs(ENTRIES) do
            if k ~= "role" or hasRolePoll() then all = all + 1; if o().entries[k] then on = on + 1 end end
        end
        return (L.QOL_OV_COUNT or "%d of %d on"):format(on, all)
    end })
    for _, k in ipairs(ENTRIES) do
        ent:Toggle(L["RM_E_" .. k:upper()], function() return o().entries[k] end, function(v) o().entries[k] = v; RM.Update() end,
            { show = function() return k ~= "role" or hasRolePoll() end })
    end

    form:Layout()
    page.OnShow = function() form:Refresh() end
end, { section = "settings", icon = "flag", group = "general", active = function() return RM.Settings().enabled end })
