-- Key bindings: the actions in Bindings.xml (they also show in the game's key
-- bindings under AddOns › Liebe Grüße) and the tab "Keys" of General settings,
-- where a key is set by clicking its box and pressing it (right click clears,
-- Esc cancels). The game keeps the keys (account-wide or per character).
local _, ns = ...
local UI, L = ns.UI, ns.L

local Keys = {}
ns.Keys = Keys

-- the actions: key = the action of Bindings.xml (LG_<KEY>), group = section of the tab
local function countdown(n)
    if C_PartyInfo and C_PartyInfo.DoCountdown then C_PartyInfo.DoCountdown(n) end
end
Keys.LIST = {
    { key = "TOGGLE", group = "window", run = function() ns.Window.Toggle() end },
    { key = "MOVERS", group = "window", run = function() ns.Window.ToggleMovers() end },
    { key = "PROFNEXT", group = "window", run = function() ns.Profiles.Next() end },
    { key = "PROF1", group = "window", run = function() ns.Profiles.SwitchSlot(1) end },
    { key = "PROF2", group = "window", run = function() ns.Profiles.SwitchSlot(2) end },
    { key = "PROF3", group = "window", run = function() ns.Profiles.SwitchSlot(3) end },
    { key = "PROF4", group = "window", run = function() ns.Profiles.SwitchSlot(4) end },
    { key = "PROF5", group = "window", run = function() ns.Profiles.SwitchSlot(5) end },
    { key = "RAIDMENU", group = "raid", run = function() ns.RaidMenu.Toggle() end },
    { key = "PULL10", group = "raid", run = function() countdown(10) end },
    { key = "PULL15", group = "raid", run = function() countdown(15) end },
    { key = "PULL30", group = "raid", run = function() countdown(30) end },
    { key = "PULLCANCEL", group = "raid", run = function() countdown(0) end },
    { key = "READY", group = "raid", run = function() if DoReadyCheck then DoReadyCheck() end end },
    { key = "READYWINDOW", group = "raid", needs = "readycheck", run = function() ns.ReadyCheck.Open() end },
    { key = "ANALYSIS", group = "raid", needs = "analysis", run = function() if ns.Analysis then ns.Analysis.Toggle() end end },
    { key = "COUNCIL", group = "loot", needs = "council", run = function() ns.CouncilWindow.Toggle() end },
    { key = "BISMANAGER", group = "loot", needs = "council", run = function() if ns.MyBis and ns.MyBis.Key then ns.MyBis.Key() end end },
    { key = "ASSIGN", group = "loot", needs = "blessings", run = function() ns.BlessAssign.Toggle() end },
    { key = "SMART", group = "loot", needs = "blessings", run = function()
        ns.Blessings.SmartAssign()
    end },
    { key = "BLESSBAR", group = "loot", needs = "blessings", run = function() ns.BlessingsBar.ToggleShown() end },
    -- these two click the bar's secure buttons while it is shown (Bar.ApplyKeys);
    -- the plain action only runs while the bar is not there
    { key = "BLESSNEXT", group = "loot", needs = "blessings", run = function() ns.Print(L.BLESS_KEY_NO_BAR) end },
    { key = "BLESSNORMAL", group = "loot", needs = "blessings", run = function() ns.Print(L.BLESS_KEY_NO_BAR) end },
    -- (only in the development build: the debug module)
    { key = "DEBUGMARK", group = "raid", needs = "debug", dev = true, run = function() if ns.Debug then ns.Debug.Mark() end end },
}
local BY = {}
for _, a in ipairs(Keys.LIST) do BY[a.key] = a end

-- the names in the game's key bindings window
BINDING_HEADER_LIEBEGRUESSE = "Liebe Grüße"
for _, a in ipairs(Keys.LIST) do _G["BINDING_NAME_LG_" .. a.key] = L["KEY_" .. a.key] end

-- called by Bindings.xml
-- an action of a module folder that is not loaded does nothing
function Keys.Available(a)
    if a and a.dev and not ns.devBuild then return false end
    return a ~= nil and (a.needs == nil or ns.Database.ModuleLoaded(a.needs))
end

function LiebeGruesse_Binding(key)
    local a = BY[key]
    if Keys.Available(a) then ns.Safe(a.run) end
end

function Keys.Command(key) return "LG_" .. key end

-- the keys of an action, as the game shows them ("Shift-L"), or nil
function Keys.Text(key)
    local k1, k2 = GetBindingKey(Keys.Command(key))
    if not k1 then return nil end
    local t = GetBindingText and GetBindingText(k1) or k1
    if k2 then t = t .. ", " .. (GetBindingText and GetBindingText(k2) or k2) end
    return t
end

local function save()
    local set = GetCurrentBindingSet and GetCurrentBindingSet() or 1
    SaveBindings(set)
end

-- the key an action had before that now loses it (or nil)
local function otherAction(combo, cmd)
    local was = GetBindingAction and GetBindingAction(combo)
    if was and was ~= "" and was ~= cmd then return was end
end

-- sets one key for an action (clears its old ones); returns the action that lost it
function Keys.Set(key, combo)
    if InCombatLockdown() then ns.Print(L.KEY_COMBAT); return end
    local cmd = Keys.Command(key)
    local lost = otherAction(combo, cmd)
    local k1, k2 = GetBindingKey(cmd)
    if k1 then SetBinding(k1) end
    if k2 then SetBinding(k2) end
    SetBinding(combo, cmd)
    save()
    if lost then
        local name = _G["BINDING_NAME_" .. lost] or lost
        ns.Print(L.KEY_TAKEN:format(GetBindingText and GetBindingText(combo) or combo, name))
    end
    return lost
end

function Keys.Clear(key)
    if InCombatLockdown() then ns.Print(L.KEY_COMBAT); return end
    local k1, k2 = GetBindingKey(Keys.Command(key))
    if k1 then SetBinding(k1) end
    if k2 then SetBinding(k2) end
    save()
end

function Keys.ClearAll()
    if InCombatLockdown() then ns.Print(L.KEY_COMBAT); return end
    for _, a in ipairs(Keys.LIST) do
        local k1, k2 = GetBindingKey(Keys.Command(a.key))
        if k1 then SetBinding(k1) end
        if k2 then SetBinding(k2) end
    end
    save()
end

-- "account" or "char": where the game keeps the keys
function Keys.Where()
    return (GetCurrentBindingSet and GetCurrentBindingSet() == 2) and "char" or "account"
end
function Keys.SetWhere(v)
    if InCombatLockdown() then ns.Print(L.KEY_COMBAT); return end
    SaveBindings(v == "char" and 2 or 1)
end

-- a pressed key → the game's combo ("ALT-CTRL-SHIFT-K"); nil for a lone modifier
local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true }
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
function Keys.Combo(key)
    if not key or MODIFIER[key] then return nil end
    key = MOUSE[key] or key
    local p = ""
    if IsAltKeyDown() then p = p .. "ALT-" end
    if IsControlKeyDown() then p = p .. "CTRL-" end
    if IsShiftKeyDown() then p = p .. "SHIFT-" end
    return p .. key
end

---------------------------------------------------------------------------
-- The key box: click → "Press keys…", the next key sets it, Esc cancels,
-- right click clears
---------------------------------------------------------------------------
local listening
local function stopListening()
    local b = listening
    listening = nil
    if b then
        b:EnableKeyboard(false)
        b:SetScript("OnKeyDown", nil)
        b:Refresh()
    end
end
Keys.StopListening = stopListening

function Keys.Box(parent, key, changed)
    local b = UI.Button(parent, "", 150, 26)
    b.noFit = true
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
    function b:Refresh()
        if listening == self then
            self.label:SetText(L.KEY_PRESS)
            self.label:SetTextColor(ns.Theme.Color("accent"))
            return
        end
        local t = Keys.Text(key)
        self.label:SetText(t or "–")
        if t then self.label:SetTextColor(ns.Theme.Color("text")) else self.label:SetTextColor(ns.Theme.Color("muted")) end
    end
    local function take(combo)
        stopListening()
        Keys.Set(key, combo)
        b:Refresh()
        if changed then changed() end
    end
    b:SetScript("OnClick", function(self, button)
        if listening == self then
            -- a mouse button while waiting: that button is the key
            local combo = button ~= "LeftButton" and button ~= "RightButton" and Keys.Combo(button)
            if combo then take(combo) else stopListening() end
            return
        end
        if button == "RightButton" then
            stopListening()
            Keys.Clear(key)
            self:Refresh()
            if changed then changed() end
            return
        end
        if button ~= "LeftButton" then return end
        stopListening()
        if InCombatLockdown() then ns.Print(L.KEY_COMBAT); return end
        listening = self
        self:EnableKeyboard(true)
        if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
        self:SetScript("OnKeyDown", function(_, k)
            if k == "ESCAPE" then stopListening(); return end
            local combo = Keys.Combo(k)
            if combo then take(combo) end
        end)
        self:Refresh()
    end)
    b:SetScript("OnHide", function(self) if listening == self then stopListening() end end)
    b.tip = { L.KEY_BOX_TIP }
    b.tipTitle = L["KEY_" .. key]
    b:Refresh()
    return b
end

---------------------------------------------------------------------------
-- General settings › Keys
---------------------------------------------------------------------------
local GROUPS = { { "window", "KEY_SEC_WINDOW" }, { "raid", "KEY_SEC_RAID" }, { "loot", "KEY_SEC_LOOT" } }

UI.AddPage("keys", L.PAGE_KEYS, 88.5, function(content, page)
    local form = UI.Form(content)
    page.Search = function(text) return form:Filter(text) end
    page.SearchEnter = function() form:JumpFirst() end
    page.head = L.HEAD_KEYS
    form.scroll:SetPoint("TOPLEFT")
    form.scroll:SetPoint("BOTTOMRIGHT", -8, 0)

    local top = form:Section(L.KEY_SEC_HOW)
    top:Note(L.KEY_HOW, { height = 30 })
    top:Segment(L.KEY_WHERE, { { value = "account", text = L.KEY_WHERE_ACCOUNT }, { value = "char", text = L.KEY_WHERE_CHAR } },
        function() return Keys.Where() end, function(v) Keys.SetWhere(v) end, { width = 240 })

    for _, g in ipairs(GROUPS) do
        -- (actions of a module that is switched off are hidden, an empty group too)
        local any = false
        for _, a in ipairs(Keys.LIST) do if a.group == g[1] and Keys.Available(a) then any = true end end
        local sec = form:Section(L[g[2]], { show = function() return any end })
        for _, a in ipairs(Keys.LIST) do
            if a.group == g[1] and Keys.Available(a) then
                sec:Control(L["KEY_" .. a.key], function(row, changed)
                    return Keys.Box(row, a.key, changed)
                end, { width = 150 })
            end
        end
    end
    local tail = form:Section(L.KEY_SEC_MORE)
    tail:Note(L.KEY_MORE, { height = 30 })
    -- a second click within 4 seconds clears (no accident)
    local armed = 0
    tail:Buttons({ { L.KEY_CLEAR_ALL, function(btn)
        if GetTime() - armed > 4 then
            armed = GetTime()
            if btn and btn.SetText then btn:SetText(L.KEY_CLEAR_AGAIN) end
            ns.After(4, function() if btn and btn.SetText and GetTime() - armed >= 4 then btn:SetText(L.KEY_CLEAR_ALL) end end)
            return
        end
        armed = 0
        Keys.ClearAll()
        if btn and btn.SetText then btn:SetText(L.KEY_CLEAR_ALL) end
        form:Refresh()
    end, width = 200, icon = "x" } })

    form:Layout()
    page.OnShow = function() form:Refresh() end
    page.OnHide = function() stopListening() end
end, { section = "settings", icon = "key-round", group = "general" })

-- keys changed elsewhere (the game's window, another character): the boxes follow
ns.On("UPDATE_BINDINGS", function()
    ns.Debounce("keys-page", 0.2, function() if ns.Window.Refresh then ns.Window.Refresh("keys") end end)
end)
