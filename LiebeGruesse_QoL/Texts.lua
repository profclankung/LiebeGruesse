-- Texts: short popup lines on the screen ("Durability 24 %", "Thorgar → Ragnaros",
-- "Aggro!") – one movable area, every text on its own: text with placeholders,
-- colour, sound, speech, a chat line, where it counts and a threshold.
-- Without the combat log (Forever forbids it): taunts come from the casts of
-- group units, a resisted taunt from the threat right after your cast, deaths
-- from the death watch.
local _, ns = ...
local L, Theme = ns.L, ns.Theme
local Q = ns.QoLKit
local T = {}
ns.Texts = T

local plain = Q.Plain

---------------------------------------------------------------------------
-- The texts
---------------------------------------------------------------------------
-- value = threshold (with min/max/step for the slider); lead = raid lead only; class = only this class
-- cond = when it counts by default: combat any|yes|no · group any|solo|group|raid ·
--        place any|instance|outside · roles / classes (nil = every one)
-- sticky = the line stays while the state lasts
T.DEFS = {
    { key = "dura", vars = "{percent}", icon = 136241, color = { 1, 0.62, 0.2 }, cond = {}, sticky = true,
      value = 30, min = 5, max = 90, step = 5, pct = true },
    { key = "mount", vars = "{item}", icon = 134010, color = { 1, 0.82, 0.2 }, cond = {}, sticky = true },
    { key = "shield", vars = "{item}", icon = 134955, color = { 1, 0.7, 0.25 }, sticky = true,
      cond = { place = "instance", roles = { DAMAGER = true }, classes = { WARRIOR = true, PALADIN = true, SHAMAN = true } } },
    { key = "taunt", vars = "{name} {target} {spell}", icon = 136080, color = { 1, 0.35, 0.3 }, cond = {}, mobs = "elite", self = true },
    { key = "resist", vars = "{spell} {target}", icon = 132270, color = { 1, 0.2, 0.2 }, cond = {}, sound = "ping" },
    { key = "tankdead", vars = "{name}", icon = 136133, color = { 1, 0.25, 0.25 }, cond = { group = "group" }, sound = "ping" },
    { key = "thorns", vars = "{list} {count}", icon = 136104, color = { 0.55, 0.9, 0.35 }, cond = { group = "group" }, sticky = true, class = "DRUID" },
    { key = "aggro", vars = "{percent} {target}", icon = 132333, color = { 1, 0.3, 0.3 }, cond = { combat = "yes" },
      value = 100, min = 70, max = 100, step = 5, pct = true },
    { key = "hp", vars = "{percent}", icon = 135953, color = { 1, 0.3, 0.3 }, cond = { combat = "yes" }, value = 30, min = 5, max = 80, step = 5, pct = true },
    { key = "aspect", vars = "{spell}", icon = 132267, color = { 1, 0.6, 0.1 }, cond = { combat = "yes" }, class = "HUNTER" },
    { key = "masterloot", vars = "{method}", icon = 133784, color = { 1, 0.82, 0.2 }, cond = { group = "raid", place = "instance" }, lead = true },
}
local BY_KEY = {}
for i, d in ipairs(T.DEFS) do d.order = i; BY_KEY[d.key] = d end
T.BY_KEY = BY_KEY
T.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
T.ROLES = { "TANK", "HEALER", "DAMAGER" }

local function copy(v)
    if type(v) ~= "table" then return v end
    local c = {}
    for k, x in pairs(v) do c[k] = copy(x) end
    return c
end
-- the old single "where" as conditions
local FROM_WHERE = { always = {}, combat = { combat = "yes" }, group = { group = "group" }, raid = { group = "raid" },
    instance = { place = "instance" } }

local DEFAULTS = { enabled = false, size = 24, anim = "slide", dur = 3, lines = 4, grow = "down", icons = true, t = {},
    ttsRate = 0, ttsVolume = 100 }   -- (ttsVoice: nil = the game's voice)
function T.Settings()
    local s = Q.Settings("texts", DEFAULTS)
    -- 1.3.2 beta: "No flask" and "Mana low" are gone; durability, riding gear,
    -- aggro and health with the new defaults (everywhere / in combat)
    if not s.v3 then
        s.v2, s.v3 = true, true
        if type(s.t) == "table" then
            s.t.flask, s.t.mana = nil, nil
            for _, k in ipairs({ "dura", "mount", "aggro", "hp" }) do
                if type(s.t[k]) == "table" then s.t[k].cond, s.t[k].where = nil, nil end
            end
        end
    end
    -- 1.3.2 beta: taunts were hard to see (bosses only, group only, not your own)
    if not s.v4 then
        s.v4 = true
        if type(s.t) == "table" then s.t.aoetaunt = nil end
        for _, k in ipairs({ "taunt" }) do
            local x = type(s.t) == "table" and s.t[k]
            if type(x) == "table" then
                x.cond, x.where = nil, nil
                if x.mobs == "boss" then x.mobs = "elite" end
                if x.self == nil then x.self = true end
            end
        end
    end
    -- 1.3.2 beta: every text and its speech off again (the beta had several on) –
    -- switch on what you want
    if not s.v5 then
        s.v5 = true
        for _, x in pairs(type(s.t) == "table" and s.t or {}) do
            if type(x) == "table" then x.on, x.speak = false, false end
        end
    end
    return s
end

-- the settings of one text, filled with its defaults
function T.Get(key)
    local s = T.Settings()
    if type(s.t) ~= "table" then s.t = {} end
    local d = BY_KEY[key]
    local t = s.t[key]
    if type(t) ~= "table" then t = {}; s.t[key] = t end
    if t.on == nil then t.on = false end   -- every text starts off: switch on what you want
    if type(t.cond) ~= "table" then
        t.cond = copy(t.where and FROM_WHERE[t.where] or d.cond or {})
        t.where = nil
    end
    if t.sound == nil then t.sound = d.sound or "none" end
    if t.chat == nil then t.chat = "none" end
    if t.value == nil then t.value = d.value end
    if t.mobs == nil then t.mobs = d.mobs end
    if t.self == nil and d.self then t.self = true end
    if t.speak == nil then t.speak = false end   -- text to speech: off until you switch it on
    if t.stay == nil and d.sticky then t.stay = true end
    return t
end
-- a short line about when the text counts ("In combat · Group")
function T.CondText(key)
    local c, parts = T.Get(key).cond or {}, {}
    if c.combat == "yes" then parts[#parts + 1] = L.QOL_TX_C_IN_COMBAT elseif c.combat == "no" then parts[#parts + 1] = L.QOL_TX_C_NO_COMBAT end
    if c.group == "solo" then parts[#parts + 1] = L.QOL_TX_C_SOLO elseif c.group == "group" then parts[#parts + 1] = L.QOL_TX_C_IN_GROUP
    elseif c.group == "raid" then parts[#parts + 1] = L.QOL_TX_C_RAID end
    if c.place == "instance" then parts[#parts + 1] = L.QOL_TX_C_INSTANCE elseif c.place == "outside" then parts[#parts + 1] = L.QOL_TX_C_OUTSIDE end
    local function n(set) local k = 0; for _, v in pairs(type(set) == "table" and set or {}) do if v then k = k + 1 end end; return k end
    if n(c.roles) > 0 then
        local r = {}
        for _, k in ipairs(T.ROLES) do if c.roles[k] then r[#r + 1] = L["QOL_TX_R_" .. k] end end
        parts[#parts + 1] = table.concat(r, "/")
    end
    if n(c.classes) > 0 then parts[#parts + 1] = L.QOL_TX_C_N_CLASSES:format(n(c.classes)) end
    if #parts == 0 then parts[1] = L.QOL_TX_C_ALWAYS end
    return table.concat(parts, " · ")
end
function T.ResetCond(key) T.Get(key).cond = copy(BY_KEY[key].cond or {}) end
function T.Template(key)
    local t = T.Get(key)
    return (type(t.text) == "string" and t.text ~= "") and t.text or L["QOL_TX_" .. key:upper() .. "_TEXT"] or key
end
function T.Color(key)
    local t, d = T.Get(key), BY_KEY[key]
    local c = type(t.color) == "table" and t.color or d.color
    return c[1] or 1, c[2] or 1, c[3] or 1
end
function T.Title(key) return L["QOL_TX_" .. key:upper()] or key end
function T.On(key)
    local s = T.Settings()
    return s.enabled and T.Get(key).on and true or false
end
-- death watch should run while "Tank dead" is on
function T.WantsDeaths() return T.On("tankdead") end

local function fill(tpl, vars)
    -- an unknown value takes the arrow in front of it along ("Thorgar → {target}" -> "Thorgar")
    tpl = tpl:gsub("%s*→%s*{(%w+)}", function(k) local v = vars and vars[k]; if v == nil or v == "" then return "" end end)
    return (tpl:gsub("{(%w+)}", function(k) local v = vars and vars[k]; return v ~= nil and tostring(v) or "" end))
end
T.Fill = fill

---------------------------------------------------------------------------
-- When a text counts: its conditions
---------------------------------------------------------------------------
local function inInstance() local i = plain(ns.Call(IsInInstance)); return i == true end
local function isLead()
    return plain(ns.Call(UnitIsGroupLeader, "player")) == true or plain(ns.Call(UnitIsGroupAssistant, "player")) == true
end
-- your role now: tank (see T.ITank), the healer role, else damage
function T.MyRole()
    if T.ITank and T.ITank() then return "TANK" end
    if plain(ns.Call(UnitGroupRolesAssigned, "player")) == "HEALER" then return "HEALER" end
    return "DAMAGER"
end
local function anyOf(set)
    if type(set) ~= "table" then return false end
    for _, v in pairs(set) do if v then return true end end
    return false
end
function T.CondOk(c)
    c = c or {}
    if c.combat == "yes" and not Q.InCombat() then return false end
    if c.combat == "no" and Q.InCombat() then return false end
    if c.group == "solo" and IsInGroup() then return false end
    if c.group == "group" and not IsInGroup() then return false end
    if c.group == "raid" and not IsInRaid() then return false end
    if c.place == "instance" and not inInstance() then return false end
    if c.place == "outside" and inInstance() then return false end
    if anyOf(c.roles) and not c.roles[T.MyRole()] then return false end
    if anyOf(c.classes) and not c.classes[select(2, UnitClass("player")) or ""] then return false end
    return true
end
function T.Allowed(key)
    if not T.On(key) then return false end
    local d, t = BY_KEY[key], T.Get(key)
    if d.class and select(2, UnitClass("player")) ~= d.class then return false end
    if d.lead and not (IsInRaid() and isLead()) then return false end
    return T.CondOk(t.cond)
end

---------------------------------------------------------------------------
-- The lines on the screen
---------------------------------------------------------------------------
local frame, holder
local active = {}          -- newest first: { key, text, icon, r, g, b, born, life, line }
local pool = {}
local ANIM_IN = 0.35

local function newLine()
    local l = table.remove(pool)
    if l then return l end
    l = CreateFrame("Frame", nil, frame)
    l.icon = l:CreateTexture(nil, "ARTWORK")
    Theme.Crop(l.icon)
    l.text = l:CreateFontString(nil, "OVERLAY")
    l.text:SetJustifyH("LEFT")
    l.text:SetWordWrap(false)
    return l
end
local function free(e)
    if e.line then e.line:Hide(); e.line:SetScale(1); pool[#pool + 1] = e.line; e.line = nil end
end

local function paintLine(e, s)
    local l = e.line
    local size = e.size or s.size or 24
    Q.Font(l.text, s, "", size)
    l.text:SetTextColor(e.r, e.g, e.b)
    l.text:SetText(e.text)
    local iconOn = s.icons ~= false and e.icon
    local isz = math.floor(size * 1.15 + 0.5)
    l.icon:SetShown(iconOn and true or false)
    l.icon:ClearAllPoints()
    l.text:ClearAllPoints()
    if iconOn then
        l.icon:SetTexture(e.icon)
        l.icon:SetSize(isz, isz)
        l.icon:SetPoint("LEFT", 0, 0)
        l.text:SetPoint("LEFT", l.icon, "RIGHT", 8, 0)
    else
        l.text:SetPoint("LEFT", 0, 0)
    end
    local w = (l.text:GetStringWidth() or 100) + (iconOn and isz + 8 or 0)
    l:SetSize(math.max(10, w), math.max(isz, size) + 4)
end

local function layout()
    local s = T.Settings()
    local up = s.grow == "up"
    local y = 0
    for _, e in ipairs(active) do
        local size = e.size or s.size or 24
        e.slotY = y * (up and 1 or -1)
        y = y + math.floor(size * 1.15 + 0.5) + 10
    end
    frame:SetHeight(math.max(1, y))
end

local function ease(p) return 1 - (1 - p) * (1 - p) end

local function animate(e, now, s)
    local l = e.line
    local age = now - e.born
    local p = math.min(1, age / ANIM_IN)
    local alpha, x, y, scale = 1, 0, 0, 1
    local anim = s.anim or "slide"
    if anim == "slide" then
        x = -60 * (1 - ease(p)); alpha = p
    elseif anim == "pop" then
        scale = 1 + 0.6 * (1 - ease(p)); alpha = p
    elseif anim == "bounce" then
        local b = math.min(1, age / 0.6)
        y = math.sin(b * math.pi) * 14 * (1 - b * 0.4); alpha = math.min(1, age / 0.15)
    elseif anim == "pulse" then
        alpha = math.min(1, age / 0.15) * (0.7 + 0.3 * (0.5 + 0.5 * math.cos(age * 2 * math.pi * 1.3)))
        scale = 1 + 0.06 * (0.5 + 0.5 * math.cos(age * 2 * math.pi * 1.3))
    else -- fade
        alpha = p
    end
    -- fade out at the end
    local left = e.life and (e.born + e.life - now)
    if left and left < 0.5 then alpha = alpha * math.max(0, left / 0.5) end
    l:SetScale(scale)
    l:SetAlpha(alpha)
    l:ClearAllPoints()
    local anchor = s.grow == "up" and "BOTTOM" or "TOP"
    l:SetPoint(anchor, frame, anchor, x / scale, (e.slotY + y) / scale)
end

local function onUpdate()
    local now = GetTime()
    local s = T.Settings()
    local changed = false
    for i = #active, 1, -1 do
        local e = active[i]
        if e.life and now >= e.born + e.life then
            free(e); table.remove(active, i); changed = true
        end
    end
    if changed then layout() end
    for _, e in ipairs(active) do animate(e, now, s) end
    if #active == 0 then frame:Hide() end
end

local function create()
    if frame then return end
    frame = CreateFrame("Frame", "LiebeGruesseTexts", UIParent)
    frame:SetSize(420, 40)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(false)
    frame:Hide()
    ns.OnUpdate(frame, "Texts.lua: lines", onUpdate)
end

-- puts a line up (the same key again: the line is renewed, not doubled)
function T.Push(key, text, icon, r, g, b, life, size)
    create()
    local s = T.Settings()
    if holder then frame:SetWidth(holder:GetWidth() or 420) end
    local e
    for i, x in ipairs(active) do
        if x.key == key then e = table.remove(active, i); break end
    end
    e = e or {}
    e.key, e.text, e.icon, e.r, e.g, e.b = key, text, icon, r or 1, g or 1, b or 1
    e.born = GetTime()
    -- (life false: the line stays until it is taken away)
    if life == false then e.life = nil else e.life = life or s.dur or 3 end
    e.size = size
    e.line = e.line or newLine()
    table.insert(active, 1, e)
    local max = math.max(1, s.lines or 4)
    while #active > max do free(table.remove(active)) end
    for _, x in ipairs(active) do paintLine(x, s); x.line:Show() end
    layout()
    frame:Show()
    onUpdate()
    return e
end
function T.Remove(key)
    for i, e in ipairs(active) do
        if e.key == key then free(e); table.remove(active, i); break end
    end
    if frame then layout(); if #active == 0 then frame:Hide() end end
end
-- a new text in a line that stays (no new animation, no sound)
function T.SetText(key, text)
    for _, e in ipairs(active) do
        if e.key == key then
            if e.text ~= text then e.text = text; paintLine(e, T.Settings()) end
            return true
        end
    end
    return false
end
function T.Shown(key)
    for _, e in ipairs(active) do if e.key == key then return true end end
    return false
end
function T.Clear(onlySamples)
    for i = #active, 1, -1 do
        local e = active[i]
        if not onlySamples or e.sample then free(e); table.remove(active, i) end
    end
    if frame then layout(); if #active == 0 then frame:Hide() end end
end

---------------------------------------------------------------------------
-- Speech: the game's text to speech – voice, speed and volume of its own
---------------------------------------------------------------------------
local function plainText(text)
    return (tostring(text or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("→", "on"))
end
function T.Voices()
    local list = {}
    local v = C_VoiceChat and C_VoiceChat.GetTtsVoices and ns.Call(C_VoiceChat.GetTtsVoices)
    if type(v) == "table" then
        for _, x in ipairs(v) do
            if type(x) == "table" and x.voiceID then list[#list + 1] = { id = x.voiceID, name = x.name or ("Voice " .. x.voiceID) } end
        end
    end
    return list
end
function T.CanSpeak() return C_VoiceChat ~= nil and C_VoiceChat.SpeakText ~= nil end
-- the voice: the picked one while the game still has it, else the game's own (chat speech), else the first
local function voiceID()
    local s = T.Settings()
    local voices = T.Voices()
    for _, v in ipairs(voices) do if v.id == s.ttsVoice then return v.id end end
    if C_TTSSettings and C_TTSSettings.GetVoiceOptionID then
        local id = ns.Call(C_TTSSettings.GetVoiceOptionID, 0)
        if type(id) == "number" then return id end
    end
    return voices[1] and voices[1].id or 0
end
function T.Speak(text)
    if not T.CanSpeak() then return false end
    text = plainText(text)
    if text == "" then return false end
    local s = T.Settings()
    local rate = math.max(-10, math.min(10, tonumber(s.ttsRate) or 0))
    local volume = math.max(0, math.min(100, tonumber(s.ttsVolume) or 100))
    local voice = voiceID()
    -- older clients take a destination before the speed; newer ones do not
    local dest = Enum and Enum.VoiceTtsDestination
    local ok
    if dest then
        ok = pcall(C_VoiceChat.SpeakText, voice, text, dest.QueuedLocalPlayback or dest.LocalPlayback or 1, rate, volume)
    else
        ok = pcall(C_VoiceChat.SpeakText, voice, text, rate, volume, true)
    end
    return ok
end
local speak = T.Speak
local GAME_SOUNDS = { rw = 8959, ready = 8960, alarm = 12867 }
function T.PlaySound(sound)
    local kit = GAME_SOUNDS[sound]
    if kit then if PlaySound then pcall(PlaySound, kit, "Master") end return end
    Q.Play(sound)
end
function T.SoundItems()
    local list = Q.SoundItems()
    for _, k in ipairs({ "rw", "ready", "alarm" }) do list[#list + 1] = { value = k, text = L["QOL_TX_SOUND_" .. k:upper()] } end
    return list
end

local function chat(t, text)
    local ch = t.chat
    if not ch or ch == "none" then return end
    text = text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if ch == "self" then
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff3ccf91LG|r " .. text) end
        return
    end
    local channel
    if ch == "group" then channel = IsInRaid() and "RAID" or (IsInGroup() and "PARTY") end
    if ch == "say" then channel = "SAY" end
    if channel and SendChatMessage then pcall(SendChatMessage, text, channel) end
end

-- a text fires: placeholders filled, line, sound, speech, chat (cd: seconds before the same id again)
local last = {}
-- the icon in front of a text: on for all texts ("Icons") and for this one
function T.IconOn(key)
    local s = T.Settings()
    return s.icons ~= false and T.Get(key).icon ~= false
end
function T.Fire(key, vars, o)
    o = o or {}
    if not o.test and not T.Allowed(key) then return false end
    local id = o.id or key
    local now = GetTime()
    if not o.test and last[id] and now - last[id] < (o.cd or 2) then return false end
    last[id] = now
    local t = T.Get(key)
    local text = fill(T.Template(key), vars)
    local r, g, b = T.Color(key)
    T.Push(id, text, T.IconOn(key) and (o.icon or BY_KEY[key].icon) or nil, r, g, b, o.life)
    T.PlaySound(t.sound)
    if t.speak then speak((type(t.say) == "string" and t.say ~= "") and fill(t.say, vars) or text) end
    if not o.test then chat(t, text) end
    return true
end
function T.ResetCooldowns() wipe(last) end

---------------------------------------------------------------------------
-- Samples (preview button / unlock mode) and the test button
---------------------------------------------------------------------------
function T.SampleVars(key)
    local me = plain(ns.Call(UnitName, "player")) or "You"
    return ({
        dura = { percent = 24 },
        taunt = { name = "Thorgar", target = "Ragnaros", spell = Q.SpellName(355) or "Taunt" },
        resist = { spell = Q.SpellName(355) or "Taunt", target = "Ragnaros" },
        tankdead = { name = "Thorgar" }, aggro = { percent = 104, target = "Ragnaros" },
        hp = { percent = 27 }, mana = { percent = 18 },
        aspect = { spell = Q.SpellName(13159) or "Aspect of the Pack" },
        thorns = { list = "Thorgar", count = 1 },
        masterloot = { method = LOOT_GROUP_LOOT or "Group Loot" },
    })[key] or { name = me }
end
local function sampleVars(key)
    local v = T.SampleVars(key)
    if key == "mount" then v.item = (ns.Items and ns.Items.Info and ns.Items.Info(11122) or {}).name or "Carrot on a Stick" end
    if key == "shield" then v.item = (ns.Items and ns.Items.Info and ns.Items.Info(12602) or {}).name or "Draconian Deflector" end
    return v
end
T.SampleVarsFull = sampleVars

function T.Test(key)
    T.Fire(key, sampleVars(key), { test = true, id = "test:" .. key, icon = BY_KEY[key].icon })
end

local function showSamples()
    T.Clear(true)
    if not Q.Sample("texts") then return end
    local s = T.Settings()
    -- unlock mode: smaller (the area only shows where they go); the Preview button: true size
    local size = not Q.PreviewOn("texts") and math.max(10, math.floor((s.size or 24) * 0.6 + 0.5)) or nil
    local shown, list = 0, {}
    for _, d in ipairs(T.DEFS) do
        if T.Get(d.key).on and shown < (s.lines or 4) then shown = shown + 1; list[#list + 1] = d end
    end
    for i = #list, 1, -1 do
        local d = list[i]
        local r, g, b = T.Color(d.key)
        local e = T.Push("sample:" .. d.key, fill(T.Template(d.key), sampleVars(d.key)), T.IconOn(d.key) and d.icon or nil, r, g, b, false, size)
        e.sample = true
    end
end
T.ShowSamples = showSamples

---------------------------------------------------------------------------
-- Triggers
---------------------------------------------------------------------------
local function pctOf(cur, max)
    cur, max = plain(cur), plain(max)
    if type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    return math.floor(cur / max * 100 + 0.5)
end

-- 1 durability: lowest worn item
function T.LowestDurability()
    local low
    for slot = 1, 18 do
        local cur, max = ns.Call(GetInventoryItemDurability, slot)
        local p = pctOf(cur, max)
        if p and (not low or p < low) then low = p end
    end
    return low
end
-- lines that stay while the state lasts (sound / speech once when they appear)
local stickyText = {}
local function sticky(key, on, vars, icon)
    if not on then
        stickyText[key] = nil
        if T.Shown(key) then T.Remove(key) end
        return
    end
    local text = fill(T.Template(key), vars)
    -- (a short line once: not again until the state ended)
    if stickyText[key] and (T.Shown(key) or T.Get(key).stay == false) then
        if stickyText[key] ~= text then stickyText[key] = text; T.SetText(key, text) end
        return
    end
    stickyText[key] = text
    -- "Stay on screen" off: a short line when it starts
    local life = nil
    if T.Get(key).stay ~= false then life = false end
    T.Fire(key, vars, { icon = icon, cd = 0, life = life })
end

local function checkDura()
    local p = T.Allowed("dura") and T.LowestDurability()
    sticky("dura", p and p < (T.Get("dura").value or 30), { percent = p })
end
T.CheckDura = checkDura

-- 2 riding gear still on
local RIDE_SLOTS = { 13, 14, 10, 8, 1, 6 }
function T.RideItem()
    local gear = ns.QoLItems and ns.QoLItems.RIDE_GEAR or { [11122] = true, [25653] = true, [32481] = true }
    for _, slot in ipairs(RIDE_SLOTS) do
        local id = plain(ns.Call(GetInventoryItemID, "player", slot))
        if id and gear[id] then
            local info = ns.Items and ns.Items.Info and ns.Items.Info(id)
            return id, info and info.name or ("#" .. id), plain(ns.Call(GetInventoryItemTexture, "player", slot))
        end
    end
end
local function checkMount()
    local id, name, icon
    if T.Allowed("mount") then id, name, icon = T.RideItem() end
    sticky("mount", id ~= nil, { item = name }, icon)
end
T.CheckMount = checkMount

-- shield on while you do not tank (by default: damage dealers of the shield classes in an instance)
function T.ShieldItem()
    local id = plain(ns.Call(GetInventoryItemID, "player", 17))
    if not id then return nil end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local loc = instant and select(4, ns.Call(instant, id))
    if loc ~= "INVTYPE_SHIELD" then return nil end
    local info = ns.Items and ns.Items.Info and ns.Items.Info(id)
    return id, info and info.name or ("#" .. id), plain(ns.Call(GetInventoryItemTexture, "player", 17))
end
local function checkShield()
    local id, name, icon
    if T.Allowed("shield") then id, name, icon = T.ShieldItem() end
    sticky("shield", id ~= nil, { item = name }, icon)
end
T.CheckShield = checkShield

-- druids: a tank of the group without Thorns (in a fight the game may hide
-- others' buffs – then the last known state stays)
local THORNS_IDS = { [467] = true, [782] = true, [1075] = true, [8914] = true, [9756] = true, [9910] = true }
local THORNS_WORDS = { "thorns", "dornen" }
local thornsKnown = {}
local thornsGone = {}   -- [name] = since when a Thorns seen before is not in the list any more
local THORNS_SURE = 1.5
function T.HasThorns(unit)
    if not (ns.RaidCheck and ns.RaidCheck.Auras) then return nil end
    local list, whole = ns.RaidCheck.Auras(unit)
    for _, a in ipairs(list) do
        if (a.id and THORNS_IDS[a.id]) or (type(a.name) == "string" and (a.name:lower() == "thorns" or a.name:lower() == "dornen")) then return true end
    end
    -- in a fight the game hides single buffs (Thorns among them) while others stay
    -- readable: not seen is no proof there – unknown, the last known state stays
    -- (a boss pull hides them before you are in combat yourself)
    if not whole or Q.InCombat() or ns.InCombat() then return nil end
    if unit ~= "player" and (plain(ns.Call(UnitAffectingCombat, unit)) == true or plain(ns.Call(UnitIsVisible, unit)) == false) then return nil end
    return false
end

-- your own Thorns on someone (also in a fight, when the buff cannot be read):
-- the target counts as having it
local thornsSent = {}   -- [cast guid or "last"] = target name
ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, castGUID, spellId)
    if unit ~= "player" or ns.IsSecret(target) or ns.IsSecret(spellId) or not THORNS_IDS[spellId] then return end
    if type(target) ~= "string" or target == "" then return end
    thornsSent[plain(castGUID) and castGUID or "last"] = target
end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, castGUID, spellId)
    if ns.IsSecret(unit) or unit ~= "player" or ns.IsSecret(spellId) or not THORNS_IDS[spellId] then return end
    local key = (not ns.IsSecret(castGUID) and castGUID and thornsSent[castGUID]) and castGUID or "last"
    local target = thornsSent[key]
    thornsSent[key] = nil
    if not target then return end
    for u in ns.GroupUnits() do
        local n = plain(ns.Call(UnitName, u))
        if n and ns.Names.Same(n, target) then thornsKnown[n] = true end
    end
    if T.CheckThorns then T.CheckThorns() end
end)
function T.NoThorns()
    local out = {}
    for unit in ns.GroupUnits() do
        if T.IsTankUnit and T.IsTankUnit(unit) and plain(ns.Call(UnitIsDeadOrGhost, unit)) ~= true
            and plain(ns.Call(UnitIsConnected, unit)) ~= false then
            local n = plain(ns.Call(UnitName, unit))
            if n then
                local has = T.HasThorns(unit)
                -- seen a moment ago and gone now: only once a second look says the same
                -- (at a pull the buffs vanish from the list before the fight is known)
                if has == false and thornsKnown[n] then
                    local now = GetTime()
                    if not thornsGone[n] then
                        thornsGone[n] = now
                        ns.After(THORNS_SURE + 0.1, function() T.CheckThorns() end)
                    end
                    if now - thornsGone[n] < THORNS_SURE then has = true end
                else
                    thornsGone[n] = nil
                end
                if has == nil then has = thornsKnown[n] end
                if has ~= nil then thornsKnown[n] = has end
                if has == false then out[#out + 1] = n end
            end
        end
    end
    table.sort(out)
    return out
end
-- Thorns is for Balance and Restoration druids (Improved Thorns); with
-- several of them the tanks are shared out: tanks and druids sorted by name,
-- tank 1 → druid 1, tank 2 → druid 2 … (round robin). Each druid only sees its
-- own tanks. Druids are known by their addon message (spec sent along) or the
-- guild record; a druid of unknown spec is left out.
local THORNS_TREES = { [1] = true, [3] = true }   -- Balance, Restoration
local mySpecTree, mySpecAt
function T.MyTree()
    if T.TestTree then return T.TestTree end
    local now = GetTime()
    if mySpecTree == nil or not mySpecAt or now - mySpecAt > 30 then
        local _, tp = nil, nil
        if ns.Profile and ns.Profile.ReadTalents then _, tp = ns.Profile.ReadTalents(false) end
        mySpecTree = ns.SpecTree(tp) or false
        mySpecAt = now
    end
    return mySpecTree or nil
end
function T.ThornsSpec() return THORNS_TREES[T.MyTree() or 0] == true end
local thornsDruids = {}   -- name key -> { tree, at } from addon messages
function T.DruidTree(unit)
    local n = ns.Names.Unit(unit)
    local key = n and ns.Names.Key(n)
    if not key then return nil end
    local h = thornsDruids[key]
    if h and GetTime() - h.at < 600 then return h.tree end
    local m = ns.Database and ns.Database.Member and ns.Database.Member(key)
    return m and ns.SpecTree(ns.SpecPoints(m)) or nil
end
-- the thorns druids of the group (you included), sorted by name key
function T.ThornsDruids()
    local out, seen = {}, {}
    local me = ns.Names.Key(ns.Names.Unit("player") or "")
    if T.ThornsSpec() and me then out[1] = me; seen[me] = true end
    for unit in ns.GroupUnits() do
        local _, c = ns.Call(UnitClass, unit)
        if plain(c) == "DRUID" and plain(ns.Call(UnitIsUnit, unit, "player")) ~= true
            and plain(ns.Call(UnitIsConnected, unit)) ~= false and plain(ns.Call(UnitIsDeadOrGhost, unit)) ~= true then
            local key = ns.Names.Key(ns.Names.Unit(unit) or "")
            if key and not seen[key] and THORNS_TREES[T.DruidTree(unit) or 0] then out[#out + 1] = key; seen[key] = true end
        end
    end
    table.sort(out)
    return out
end
-- tank name -> the druid key that buffs it
function T.ThornsAssign(tanks, druids)
    local sorted = {}
    for _, n in ipairs(tanks) do sorted[#sorted + 1] = n end
    table.sort(sorted, function(a, b) return (ns.Names.Key(a) or a) < (ns.Names.Key(b) or b) end)
    local map = {}
    if #druids == 0 then return map end
    for i, n in ipairs(sorted) do map[n] = druids[(i - 1) % #druids + 1] end
    return map
end
local lastSpecSent = 0
local function sendSpec()
    if not ns.Comm or not IsInGroup() then return end
    local _, c = ns.Call(UnitClass, "player")
    if plain(c) ~= "DRUID" then return end
    if GetTime() - lastSpecSent < 20 then return end
    lastSpecSent = GetTime()
    ns.Comm.Send("THD", { t = T.MyTree() or 0 }, "GROUP")
end
function T.OnSpecMessage(data, key)
    if type(data) ~= "table" or type(data.t) ~= "number" or not key then return end
    thornsDruids[key] = { tree = data.t > 0 and data.t or nil, at = GetTime() }
    if T.On("thorns") then ns.Debounce("texts-sticky", 0.3, T.RefreshSticky) end
end
if ns.Comm then ns.Comm.Register("THD", function(data, key) T.OnSpecMessage(data, key) end) end
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED" }) do
    ns.On(e, function()
        if e ~= "GROUP_ROSTER_UPDATE" and e ~= "PLAYER_ENTERING_WORLD" then mySpecTree = nil; lastSpecSent = 0 end
        ns.Debounce("texts-thd", 2, sendSpec)
    end)
end

local function checkThorns()
    local list = {}
    if T.Allowed("thorns") and T.ThornsSpec() then
        local missing = T.NoThorns()
        if #missing > 0 then
            local tanks = {}
            for unit in ns.GroupUnits() do
                if T.IsTankUnit(unit) then tanks[#tanks + 1] = plain(ns.Call(UnitName, unit)) end
            end
            local map = T.ThornsAssign(tanks, T.ThornsDruids())
            local me = ns.Names.Key(ns.Names.Unit("player") or "")
            for _, n in ipairs(missing) do
                if map[n] == nil or map[n] == me then list[#list + 1] = n end
            end
        end
    end
    sticky("thorns", #list > 0, { list = table.concat(list, ", "), count = #list })
end
T.CheckThorns = checkThorns

function T.RefreshSticky() checkDura(); checkMount(); checkShield(); checkThorns() end

-- 3/4 taunts (spell ids of every rank, names as a fallback)
local TAUNT_IDS = { [355] = true, [6795] = true, [694] = true, [7400] = true, [7402] = true, [20559] = true, [20560] = true }
local AOE_IDS = { [1161] = true, [5209] = true }
local TAUNT_WORDS = { "taunt", "spott", "growl", "knurren", "mocking blow", "spöttischer schlag" }
local AOE_WORDS = { "challenging shout", "herausforderungsruf", "challenging roar", "herausforderndes gebrüll" }
local function nameIs(name, words)
    if type(name) ~= "string" then return false end
    name = name:lower()
    for _, w in ipairs(words) do if name == w then return true end end
    return false
end
-- Paladins (Forever): the Judgement of Seal of Fury taunts. The seal's ranks
-- (rank 7 = 20423, named in the client's language); a Judgement with the seal
-- on counts as a taunt and goes around as spell 20423.
local FURY_ID = 20423
local FURY_IDS = { [1311649] = true, [1311656] = true, [20163] = true, [20419] = true, [20421] = true, [20422] = true, [20423] = true }
local JUDGEMENT_IDS = { [20271] = true, [1310994] = true }   -- Judgement, Swift Judgement
local JUDGEMENT_WORDS = { "judgement", "richturteil" }
T.FURY_ID = FURY_ID
local function sameSpellName(a, b)
    return type(a) == "string" and type(b) == "string" and a:lower() == b:lower()
end
function T.IsFurySeal(spellID)
    spellID = plain(spellID)
    if not spellID then return false end
    return FURY_IDS[spellID] == true or sameSpellName(Q.SpellName(spellID), Q.SpellName(FURY_ID))
end
-- another seal: the first word of the seal's name ("Seal", "Siegel")
function T.IsSeal(spellID)
    local n, f = Q.SpellName(plain(spellID)), Q.SpellName(FURY_ID)
    if type(n) ~= "string" or type(f) ~= "string" then return false end
    local word = f:match("^(%S+)")
    return word ~= nil and n:sub(1, #word):lower() == word:lower()
end
function T.IsJudgement(spellID)
    spellID = plain(spellID)
    if not spellID then return false end
    if JUDGEMENT_IDS[spellID] then return true end
    local n = Q.SpellName(spellID)
    return nameIs(n, JUDGEMENT_WORDS) or sameSpellName(n, Q.SpellName(20271))
end

-- the icon of a taunt line: the spell's own, else the icon of its kind
-- (Taunt, Growl, Mocking Blow, Seal of Fury)
local KIND_ICON = { { ids = { 355 }, id = 355 }, { ids = { 6795 }, id = 6795 },
    { ids = { 694, 7400, 7402, 20559, 20560 }, id = 694 }, { ids = { FURY_ID }, id = FURY_ID } }
function T.TauntIcon(spellID)
    local icon = Q.SpellIcon(plain(spellID))
    if icon then return icon end
    for _, k in ipairs(KIND_ICON) do
        for _, id in ipairs(k.ids) do
            if id == spellID then return Q.SpellIcon(k.id) end
        end
    end
    return nil
end

-- "single" | "aoe" | nil
function T.TauntKind(spellID)
    spellID = plain(spellID)
    if not spellID then return nil end
    if TAUNT_IDS[spellID] or spellID == FURY_ID then return "single" end
    if AOE_IDS[spellID] then return "aoe" end
    local n = Q.SpellName(spellID)
    if nameIs(n, AOE_WORDS) then return "aoe" end
    if nameIs(n, TAUNT_WORDS) then return "single" end
    return nil
end
-- boss | elite | normal | nil
local encounter = false
ns.On("ENCOUNTER_START", function() encounter = true end)
ns.On("ENCOUNTER_END", function() encounter = false end)
ns.On("PLAYER_REGEN_ENABLED", function() encounter = false end)
function T.MobKind(unit)
    if not plain(ns.Call(UnitExists, unit)) then return nil end
    local c = plain(ns.Call(UnitClassification, unit))
    local lvl = plain(ns.Call(UnitLevel, unit))
    if c == "worldboss" or lvl == -1 then return "boss" end
    -- dungeon bosses are elites: the boss frames know them, or a boss fight runs
    for i = 1, 5 do
        if plain(ns.Call(UnitIsUnit, unit, "boss" .. i)) == true then return "boss" end
    end
    if c == "elite" or c == "rareelite" then return encounter and "boss" or "elite" end
    return "normal"
end
local function mobOk(filter, kind)
    if filter == "all" or filter == nil then return true end
    if not kind then return false end
    if filter == "boss" then return kind == "boss" end
    return kind == "boss" or kind == "elite"
end

local function isTankUnit(unit)
    if plain(ns.Call(UnitGroupRolesAssigned, unit)) == "TANK" then return true end
    if GetPartyAssignment and plain(ns.Call(GetPartyAssignment, "MAINTANK", unit)) then return true end
    return false
end
T.IsTankUnit = isTankUnit
-- you tank now: tank role / main tank, defensive stance, bear form, Righteous Fury
function T.ITank()
    if isTankUnit("player") then return true end
    local _, class = UnitClass("player")
    local form = plain(ns.Call(GetShapeshiftFormID))
    if class == "WARRIOR" and form == 18 then return true end
    if class == "DRUID" and (form == 5 or form == 8) then return true end
    if class == "PALADIN" and ns.RF and ns.RF.HasRF and ns.RF.HasRF("player") == true then return true end
    return false
end

local recent = {}
local resistPending
-- a taunt line once per player and spell (the cast event and the addon message
-- may both bring it). When the first one came without the target (the game
-- hid it) and the second knows it, the shown line gets the target – no new
-- line, no second sound.
local function showTaunt(who, target, spellID, mobKind, self)
    local t = T.Get("taunt")
    if self and not t.self then return end
    if target == "" then target = nil end
    local id = (ns.Names.Key(who) or who) .. ":" .. tostring(spellID)
    local now = GetTime()
    local r = recent[id]
    local vars = { name = who, target = target, spell = Q.SpellName(spellID) or "" }
    if r and now - r.t < 1.5 then
        if target and not r.target and r.shown then
            r.target = target
            T.SetText("taunt:" .. who, fill(T.Template("taunt"), vars))
        elseif target and not r.target and mobOk(t.mobs, mobKind) then
            r.target = target   -- the first one did not pass the mob filter: this one does
            r.shown = T.Fire("taunt", vars, { id = "taunt:" .. who, icon = T.TauntIcon(spellID), cd = 0 })
        end
        return
    end
    r = { t = now, target = target }
    recent[id] = r
    if not mobOk(t.mobs, mobKind) then return end
    r.shown = T.Fire("taunt", vars, { id = "taunt:" .. who, icon = T.TauntIcon(spellID), cd = 1 })
end

-- name (and a readable unit) of the mob a group member's taunt went to. The
-- game may hide names behind "party1target"/"raid3target"; the same mob is
-- often readable as your target, focus, a boss frame or a nameplate.
local OTHER_UNITS = { "target", "focus", "mouseover", "boss1", "boss2", "boss3", "boss4", "boss5" }
for i = 1, 40 do OTHER_UNITS[#OTHER_UNITS + 1] = "nameplate" .. i end
function T.TauntTarget(targetUnit)
    local name = plain(ns.Call(UnitName, targetUnit))
    if name then return name, targetUnit end
    if not plain(ns.Call(UnitExists, targetUnit)) then return nil, targetUnit end
    for _, u in ipairs(OTHER_UNITS) do
        if u ~= targetUnit and plain(ns.Call(UnitIsUnit, targetUnit, u)) == true then
            local n = plain(ns.Call(UnitName, u))
            if n then return n, u end
        end
    end
    return nil, targetUnit
end

-- your own casts: the target the game names when you cast (UNIT_SPELLCAST_SENT),
-- right also for mouseover / focus macros – like the cooldown tracker does
local sent = { name = nil, at = 0 }
ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target)
    if unit ~= "player" then return end
    target = plain(target)
    if type(target) == "string" and target ~= "" then sent.name, sent.at = target, GetTime()
    else sent.name = nil end
end)
-- the mobs that attack `unit` now (readable ones: target, focus, boss frames, nameplates)
function T.MobsOn(unit)
    local set = {}
    for _, u in ipairs(OTHER_UNITS) do
        if plain(ns.Call(UnitExists, u)) == true and plain(ns.Call(UnitCanAttack, "player", u)) == true
            and plain(ns.Call(UnitIsUnit, u .. "target", unit)) == true then
            local n = plain(ns.Call(UnitName, u))
            if n then set[u] = n end
        end
    end
    return set
end
-- the taunted mob when the game hides it: a taunt makes the mob attack the
-- taunter – the one that attacks him now but did not before the cast
function T.TauntedMob(unit, before)
    local only, n = nil, 0
    for u, name in pairs(T.MobsOn(unit)) do
        if not (before and before[u]) then return name, u end
        only, n = u, n + 1
    end
    if n == 1 then return before[only], only end
end

function T.OwnTarget()
    if sent.name and GetTime() - sent.at < 2 then return sent.name end
    return (T.TauntTarget("target"))
end

local function onCast(unit, spellID)
    if type(unit) ~= "string" then return end
    if T.TauntKind(spellID) ~= "single" then return end
    local self = plain(ns.Call(UnitIsUnit, unit, "player")) == true
    local who = plain(ns.Call(UnitName, unit))
    if not who then return end
    local targetUnit = self and "target" or (unit .. "target")
    local target, readable = T.TauntTarget(targetUnit)
    if self then target = T.OwnTarget() end
    local spell = Q.SpellName(spellID) or ""
    local icon = T.TauntIcon(spellID)
    if T.On("taunt") then showTaunt(who, target, spellID, T.MobKind(targetUnit) or T.MobKind(readable), self) end
    -- name hidden: look again once the mob turned to the taunter
    if not target and T.On("taunt") then
        local taunter = self and "player" or unit
        local before = T.MobsOn(taunter)
        ns.After(0.35, function()
            local name, u = T.TauntedMob(taunter, before)
            if name then showTaunt(who, name, spellID, T.MobKind(u), self) end
        end)
    end
    -- your own taunt: did it take? (you hold the target right after it)
    if self and T.On("resist") then
        local guid = plain(ns.Call(UnitGUID, "target"))
        resistPending = guid
        ns.After(0.4, function()
            if resistPending ~= guid then return end
            resistPending = nil
            if plain(ns.Call(UnitGUID, "target")) ~= guid then return end
            local tanking = plain((ns.Call(UnitDetailedThreatSituation, "player", "target")))
            if tanking == nil then
                local tt = plain(ns.Call(UnitIsUnit, "targettarget", "player"))
                if tt == nil then return end
                tanking = tt
            end
            if tanking == false then
                T.Fire("resist", { spell = spell, target = target or "" }, { icon = icon, cd = 1 })
            end
        end)
    end
end
T.OnCast = onCast
-- the spell of a cast: its id, or (hidden) the id inside the cast GUID "Cast-3-…-<spell>-…"
function T.CastSpell(castGUID, spellID)
    local id = plain(spellID)
    if type(id) == "number" then return id end
    local g = plain(castGUID)
    if type(g) == "string" then return tonumber(g:match("^Cast%-%d+%-%d+%-%d+%-%d+%-(%d+)")) end
end
-- your own taunt goes to the group as an addon message: the game may hide
-- other players' casts, the message reaches everyone with the addon
local lastSent = 0
local function announce(spellID)
    if not IsInGroup() or not ns.Comm then return end
    local now = GetTime()
    if now - lastSent < 0.3 then return end
    lastSent = now
    ns.Comm.Send("TT", { s = spellID, t = T.OwnTarget(), b = T.MobKind("target") }, "GROUP", { priority = "alert" })
end
-- paladins: which one has Seal of Fury on (set when cast, gone with another
-- seal or its Judgement; a seal lasts 30 s)
local fury = {}
local function paladinCast(unit, spellID)
    local _, class = ns.Call(UnitClass, unit)
    -- 20423 stands for the paladin taunt only in addon messages
    if plain(class) ~= "PALADIN" then return spellID ~= FURY_ID and spellID or nil end
    local who = plain(ns.Call(UnitName, unit))
    if not who then return spellID end
    if T.IsFurySeal(spellID) then fury[who] = GetTime(); return nil end
    if T.IsSeal(spellID) then fury[who] = nil; return nil end
    if T.IsJudgement(spellID) then
        local on = fury[who] and GetTime() - fury[who] < 30
        fury[who] = nil
        return on and FURY_ID or nil
    end
    return spellID
end
T.PaladinCast = paladinCast
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, castGUID, spellID)
    if type(unit) ~= "string" or not (unit == "player" or unit:find("^party%d") or unit:find("^raid%d")) then return end
    spellID = paladinCast(unit, T.CastSpell(castGUID, spellID))
    if not spellID then return end
    if unit == "player" and T.TauntKind(spellID) == "single" then announce(spellID) end
    local s = T.Settings()
    if not s.enabled then return end
    if not (T.Get("taunt").on or T.Get("resist").on) then return end
    onCast(unit, spellID)
end)
function T.OnTauntMessage(data, key, channel, sender)
        if not T.On("taunt") or type(data.s) ~= "number" then return end
        if ns.Names.IsMe(sender or key) then return end
        if T.TauntKind(data.s) ~= "single" then return end
        showTaunt(ns.Names.Display(sender or key) or key, data.t, data.s, data.b, false)
end
if ns.Comm then ns.Comm.Register("TT", function(...) T.OnTauntMessage(...) end) end

-- 5 a tank died
ns.On("LG_DEATH", function(_, key, unit)
    if not T.On("tankdead") or type(unit) ~= "string" then return end
    if not isTankUnit(unit) then return end
    local n = plain(ns.Call(UnitName, unit)) or (ns.Names and ns.Names.Short and ns.Names.Short(key)) or key
    T.Fire("tankdead", { name = n }, { id = "tankdead:" .. tostring(key), cd = 5 })
end)

-- 6 aggro (not as a tank)
local hadAggro = false
function T.Aggro()
    local t = T.Get("aggro")
    local v = t.value or 100
    if v >= 100 then
        local st = plain(ns.Call(UnitThreatSituation, "player"))
        if type(st) ~= "number" then return false end
        return st >= 2, nil
    end
    local _, _, scaled = ns.Call(UnitDetailedThreatSituation, "player", "target")
    scaled = plain(scaled)
    if type(scaled) ~= "number" then return false end
    return scaled >= v, math.floor(scaled + 0.5)
end
local function checkAggro()
    if not T.On("aggro") or not Q.InCombat() or T.ITank() then hadAggro = false; return end
    local on, p = T.Aggro()
    if on and not hadAggro then
        T.Fire("aggro", { percent = p or 100, target = plain(ns.Call(UnitName, "target")) or "" }, { cd = 3 })
    end
    hadAggro = on and true or false
end
T.CheckAggro = checkAggro

-- 8 health low (again once 10 % above the mark)
local armed = { hp = true }
local function checkLow(key, p)
    if not p or not T.On(key) then return end
    local mark = T.Get(key).value or 30
    if p < mark and armed[key] then
        if T.Fire(key, { percent = p }, { cd = 4 }) then armed[key] = false end
    elseif p >= mark + 10 then
        armed[key] = true
    end
end
function T.CheckHealth() checkLow("hp", pctOf(ns.Call(UnitHealth, "player"), ns.Call(UnitHealthMax, "player"))) end

-- 10 Aspect of the Pack / Cheetah in a fight
local ASPECT_IDS = { [13159] = true, [5118] = true }
local ASPECT_WORDS = { "aspect of the pack", "aspect of the cheetah", "aspekt des rudels", "aspekt des geparden" }
function T.BadAspect()
    local list = ns.RaidCheck and ns.RaidCheck.Auras and ns.RaidCheck.Auras("player") or {}
    for _, a in ipairs(list) do
        if (a.id and ASPECT_IDS[a.id]) or nameIs(a.name, ASPECT_WORDS) then return a.name or Q.SpellName(a.id), a.icon end
    end
end
local function checkAspect()
    if not T.On("aspect") or not Q.InCombat() then return end
    local name, icon = T.BadAspect()
    if name then T.Fire("aspect", { spell = name }, { icon = icon, cd = 6 }) end
end
T.CheckAspect = checkAspect

-- 16 raid lead: the loot is not Master Loot at the pull
local METHOD_NAMES = { freeforall = "LOOT_FREE_FOR_ALL", roundrobin = "LOOT_ROUND_ROBIN", group = "LOOT_GROUP_LOOT",
    needbeforegreed = "LOOT_NEED_BEFORE_GREED", master = "LOOT_MASTER_LOOTER", personal = "LOOT_PERSONAL_LOOT" }
local METHOD_ENUM = { [0] = "freeforall", [1] = "roundrobin", [2] = "master", [3] = "group", [4] = "needbeforegreed", [5] = "personal" }
function T.LootMethod()
    local m
    if C_PartyInfo and C_PartyInfo.GetLootMethod then m = plain(ns.Call(C_PartyInfo.GetLootMethod)) end
    if m == nil and GetLootMethod then m = plain(ns.Call(GetLootMethod)) end
    if type(m) == "number" then m = METHOD_ENUM[m] end
    return m
end
local function checkMasterLoot()
    if not T.On("masterloot") or not inInstance() then return end
    local m = T.LootMethod()
    if not m or m == "master" then return end
    local g = METHOD_NAMES[m] and _G[METHOD_NAMES[m]]
    -- (some clients say "Loot: Group Loot" – the text adds "Loot:" itself)
    if type(g) == "string" then g = g:gsub("^[^:]+:%s*", "") end
    -- (once in a while: a boss pull or a ready check, not every trash pull)
    T.Fire("masterloot", { method = type(g) == "string" and g or m }, { cd = 300 })
end
T.CheckMasterLoot = checkMasterLoot


---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function enabled() return T.Settings().enabled end

-- the lines that stay follow what you wear, the zone, the group, fights and stances
local function refreshSoon() if enabled() or next(stickyText) then ns.Debounce("texts-sticky", 0.3, T.RefreshSticky) end end
ns.On("UNIT_AURA", function(_, unit)
    if type(unit) == "string" and (unit:find("^party%d") or unit:find("^raid%d") or unit == "player") and T.On("thorns") then refreshSoon() end
end)
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_EQUIPMENT_CHANGED", "UPDATE_INVENTORY_DURABILITY",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM",
    "PLAYER_UNGHOST", "PLAYER_ALIVE", "READY_CHECK" }) do
    ns.On(e, refreshSoon)
end
ns.On("PLAYER_REGEN_DISABLED", function()
    if not enabled() then return end
    checkAspect()
    hadAggro = false
end)
ns.On("ENCOUNTER_START", function() if enabled() then checkMasterLoot() end end)
ns.On("READY_CHECK", function() if enabled() then checkMasterLoot() end end)
ns.On("UNIT_THREAT_SITUATION_UPDATE", function(_, unit) if enabled() and (unit == nil or unit == "player") then checkAggro() end end)
ns.On("UNIT_THREAT_LIST_UPDATE", function() if enabled() then checkAggro() end end)
ns.On("UNIT_HEALTH", function(_, unit) if unit == "player" and enabled() then T.CheckHealth() end end)
ns.On("UNIT_AURA", function(_, unit) if unit == "player" and enabled() then checkAspect() end end)

-- in a fight: threat and aspect every half second (events may stay away)
local acc = 0
local ticker = CreateFrame("Frame")
ticker:Hide()
ns.OnUpdate(ticker, "Texts.lua: fight", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.5 then return end
    acc = 0
    checkAggro(); checkAspect()
end)
ns.On("PLAYER_REGEN_DISABLED", function() ticker:SetShown(enabled() and (T.On("aggro") or T.On("aspect")) and true or false) end)
ns.On("PLAYER_REGEN_ENABLED", function() ticker:Hide(); hadAggro = false end)

ns.On("LG_QOL", function(_, key)
    if key == "texts" then showSamples(); T.RefreshSticky() end
end)
ns.On("LG_MOVERS", function() showSamples() end)

ns.On("LG_READY", function()
    holder = ns.Movers.Anchor("qolTexts", L.QOL_TX_MOVER, { "TOP", "TOP", 0, -230 }, 420, 120, nil,
        { icon = "message-circle", scalable = true, settings = function() ns.Window.ShowSettings("qol", L.QOL_TAB_TX) end,
          preview = function(kit)
              kit:Rect(kit.w * 0.2, kit.h * 0.2, kit.w * 0.6, 10, "warn", 0.8)
              kit:Rect(kit.w * 0.28, kit.h * 0.55, kit.w * 0.44, 8, "accent", 0.6)
          end })
    create()
    ns.Movers.Attach("qolTexts", frame)
    frame:SetWidth(holder:GetWidth() or 420)
    showSamples()
    ns.After(2, T.RefreshSticky)
end)
