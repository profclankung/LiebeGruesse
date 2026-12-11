-- Lava jump: a bar "Next lava tick" that starts with a lava (fire) hit. Jump
-- when the bar reaches the mark – the
-- tick then misses you. When the bar ends while you are still in the lava
-- (swimming) or mid-jump, the next tick is predicted and the bar starts
-- again. Fire damage while a fire damage-over-time is on you (Immolate,
-- Fireball, Pyroblast, Flamestrike, Magma Splash … and the IDs of the list) is
-- ignored – by name, so every rank counts.
-- Only lava counts (the client forbids the combat log, where lava has its own
-- type): in a fight a fire hit starts the bar only in the lava's rhythm – a
-- second fire hit one or two ticks after the last one (a single fire spell of
-- a mob never starts it). When the bar reaches the mark, a bouncing "JUMP!" with an arrow
-- pops up over it (and a sound if chosen). Movable ("Move elements").
local _, ns = ...
local UI, Theme, L = ns.UI, ns.Theme, ns.L
local Q = ns.QoLKit
local Lava = {}
ns.QoLLava = Lava

local FIRE = 4
local DEFAULTS = { enabled = false, interval = 2, mark = 0.7, width = 220, height = 20,
    -- texts: place on the bar and size (0 = by the bar height)
    labelPos = "LEFT", labelSize = 0, labelX = 0, labelY = 0, timePos = "RIGHT", timeSize = 0, timeX = 0, timeY = 0,
    color = { 0.85, 0.3, 0.05 }, markColor = { 0, 1, 0 }, label = true, showTime = true, loop = true,
    onlyLava = true,   -- (1.4.1) only where there is lava
    ignore = { 23379 },
    jumpAnim = true, jumpSize = 26, jumpColor = { 0.3, 1, 0.3 }, jumpSound = "none" }
function Lava.Settings() return Q.Settings("lava", DEFAULTS) end

function Lava.PlaceTexts(label, time, bar)
    local s = Lava.Settings()
    local auto = math.max(9, math.floor(s.height * 0.6))
    if not Q.Font(label, s, "label", (tonumber(s.labelSize) or 0) > 0 and s.labelSize or auto) then label:SetTextColor(1, 1, 1) end
    if not Q.Font(time, s, "time", (tonumber(s.timeSize) or 0) > 0 and s.timeSize or auto) then time:SetTextColor(1, 1, 1) end
    Q.PlaceText(label, bar, s.labelPos, s.labelX, s.labelY, 6)
    Q.PlaceText(time, bar, s.timePos, s.timeX, s.timeY, 6)
end

local plain = Q.Plain
local frame, holder
local running = nil   -- { start, dur, predicted, token }
local token = 0

-- fire damage over time that is not lava (any rank: matched by name)
local FIRE_DOTS = { 348, 133, 11366, 2120, 23379 }   -- Immolate, Fireball, Pyroblast, Flamestrike, Magma Splash
local function spellName(id)
    local fn = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
    local ok, n = pcall(fn, id)
    return ok and type(n) == "string" and n or nil
end
local dotSeen = -math.huge
local function fireDot()
    local ids, names = {}, {}
    for _, id in ipairs(FIRE_DOTS) do ids[id] = true end
    for _, id in ipairs(Lava.Settings().ignore or {}) do ids[id] = true end
    for id in pairs(ids) do local n = spellName(id); if n then names[n] = true end end
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local found = false
    for i = 1, 40 do
        local name, spellId
        if get then
            local ok, a = pcall(get, "player", i, "HARMFUL")
            if not ok or not a then break end
            name, spellId = a.name, a.spellId
        elseif UnitDebuff then
            local r = { pcall(UnitDebuff, "player", i) }
            if not r[1] or not r[2] then break end
            name, spellId = r[2], r[11]
        else
            break
        end
        if not ns.IsSecret(name) and not ns.IsSecret(spellId) and ((spellId and ids[spellId]) or (name and names[name])) then found = true; break end
    end
    local now = GetTime()
    if found then dotSeen = now; return true end
    -- the last tick lands as the debuff runs out
    return now - dotSeen < 1.5
end

local function swimming() return plain(ns.Call(IsSwimming)) == true end

-- the lava's rhythm: d seconds after the last fire hit is one or two ticks
local RHYTHM = 0.3
function Lava.InRhythm(d)
    local iv = math.max(0.5, Lava.Settings().interval or 2)
    for k = 1, 2 do
        if math.abs(d - k * iv) <= RHYTHM then return true end
    end
    return false
end
local lastFire = -math.huge

-- where there is lava: instances by their id, the zones round Blackrock
-- Mountain by their map (classic and modern map ids)
local LAVA_INSTANCES = { [409] = true, [230] = true, [389] = true }   -- Molten Core, Blackrock Depths, Ragefire Chasm
local LAVA_MAPS = { [32] = true, [33] = true, [34] = true, [35] = true, [36] = true,   -- Searing Gorge, Blackrock Mountain, Burning Steppes
    [1427] = true, [1428] = true, [232] = true, [242] = true, [243] = true, [213] = true }
function Lava.LavaHere()
    local inst = select(8, ns.Call(GetInstanceInfo))
    if type(inst) == "number" and not ns.IsSecret(inst) and LAVA_INSTANCES[inst] then return true end
    local map = C_Map and C_Map.GetBestMapForUnit and ns.Call(C_Map.GetBestMapForUnit, "player")
    if type(map) == "number" and not ns.IsSecret(map) and LAVA_MAPS[map] then return true end
    return false
end
local function falling() return plain(ns.Call(IsFalling)) == true end

local function paint()
    if not frame then return end
    local s = Lava.Settings()
    frame:SetSize(s.width, s.height)
    frame.bar:SetStatusBarColor(s.color[1], s.color[2], s.color[3], 1)
    local mc = s.markColor
    frame.mark:SetColorTexture(mc[1], mc[2], mc[3], 1)
    frame.mark:SetSize(3, s.height)
    frame.mark:ClearAllPoints()
    local x = s.width * math.min(1, math.max(0, s.mark / math.max(0.1, s.interval)))
    frame.mark:SetPoint("LEFT", frame.bar, "LEFT", x - 1, 0)
    Lava.PlaceTexts(frame.text, frame.time, frame.bar)
    frame.text:SetShown(s.label)
    frame.time:SetShown(s.showTime)
    if holder then holder:SetSize(s.width, s.height) end
    local jc = s.jumpColor or DEFAULTS.jumpColor
    Q.Font(frame.jump.text, s, "jump", s.jumpSize or 26)
    frame.jump.text:SetTextColor(jc[1], jc[2], jc[3])
    frame.jump.icon:SetSize(s.jumpSize or 26, s.jumpSize or 26)
    frame.jump.icon:SetVertexColor(jc[1], jc[2], jc[3])
    frame.jump:SetSize(s.width, (s.jumpSize or 26) + 8)
end

-- "JUMP!": bounces over the bar until the tick has passed
local function hideJump()
    if not frame or not frame.jump:IsShown() then return end
    frame.jump.anim:Stop()
    frame.jump:Hide()
    frame:SetBackdropBorderColor(0, 0, 0, 1)
end
function Lava.Jump()
    if not frame then return end
    local s = Lava.Settings()
    if not s.jumpAnim then return end
    Q.Play(s.jumpSound)
    local jc = s.jumpColor or DEFAULTS.jumpColor
    frame:SetBackdropBorderColor(jc[1], jc[2], jc[3], 1)
    frame.jump:Show()
    frame.jump.anim:Stop()
    frame.jump.anim:Play()
end
function Lava.Jumping() return frame ~= nil and frame.jump:IsShown() end

function Lava.Start(predicted)
    if not frame then return end
    local s = Lava.Settings()
    token = token + 1
    running = { start = GetTime(), dur = s.interval, predicted = predicted, token = token, sample = Q.Sample("lava") }
    -- the cue stays a moment past the tick, then a new bar clears it
    if frame.jump:IsShown() then ns.After(0.25, function() if running and running.token == token and not running.jumped then hideJump() end end) end
    paint()
    frame.bar:SetMinMaxValues(0, s.interval)
    frame.text:SetText(L.QOL_LAVA_TEXT)
    frame:Show()
end

function Lava.Stop()
    running = nil
    ns.After(0.25, function() if not running then hideJump() end end)
    if frame and not Q.Sample("lava") then frame:Hide() end
end
function Lava.Running() return running ~= nil end

local function finished()
    local s = Lava.Settings()
    if Q.Sample("lava") then Lava.Start(true); return end
    -- still in the lava or mid-jump above it: the next tick comes anyway
    if s.loop and (swimming() or falling()) then Lava.Start(true); return end
    Lava.Stop()
end

local function create()
    frame = CreateFrame("Frame", "LiebeGruesseLavaBar", UIParent, "BackdropTemplate")
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop({ bgFile = Theme.WHITE, edgeFile = Theme.WHITE, edgeSize = 1 })
    frame:SetBackdropColor(0, 0, 0, 0.6)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
    frame.bar = CreateFrame("StatusBar", nil, frame)
    frame.bar:SetPoint("TOPLEFT", 1, -1)
    frame.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    frame.bar:SetStatusBarTexture(Theme.BarTexture())
    frame.mark = frame.bar:CreateTexture(nil, "OVERLAY", nil, 7)
    frame.text = frame.bar:CreateFontString(nil, "OVERLAY")
    frame.text:SetPoint("LEFT", 6, 0)
    frame.time = frame.bar:CreateFontString(nil, "OVERLAY")
    frame.time:SetPoint("RIGHT", -6, 0)
    -- the jump cue above the bar: arrow and "JUMP!", bouncing
    local jump = CreateFrame("Frame", nil, frame)
    jump:SetPoint("BOTTOM", frame, "TOP", 0, 4)
    jump:SetSize(220, 34)
    jump.text = jump:CreateFontString(nil, "OVERLAY")
    jump.text:SetPoint("CENTER", 10, 0)
    Theme.SetFont(jump.text, Theme.Font(true), 26, "OUTLINE")
    jump.text:SetText(L.QOL_LAVA_JUMP_TEXT)
    jump.icon = UI.Icon(jump, "circle-arrow-up", 26, "good", "OVERLAY")
    jump.icon:SetPoint("RIGHT", jump.text, "LEFT", -6, 0)
    jump.anim = jump:CreateAnimationGroup()
    ns.Loop(jump.anim, "BOUNCE", "Lava.lua:147")
    local up = jump.anim:CreateAnimation("Translation")
    up:SetOffset(0, 10)
    up:SetDuration(0.16)
    if up.SetSmoothing then up:SetSmoothing("OUT") end
    local pulse = jump.anim:CreateAnimation("Scale")
    if pulse.SetScaleFrom then pulse:SetScaleFrom(1, 1); pulse:SetScaleTo(1.15, 1.15) elseif pulse.SetScale then pulse:SetScale(1.15, 1.15) end
    pulse:SetDuration(0.16)
    jump:Hide()
    frame.jump = jump
    frame:Hide()
    ns.OnUpdate(frame, "Lava.lua:158", function()
        if not running then return end
        local left = running.dur - (GetTime() - running.start)
        if left <= 0 then
            local my = running.token
            frame.bar:SetValue(0)
            if my == token then finished() end
            return
        end
        frame.bar:SetValue(left)
        frame.time:SetText(("%.1f"):format(left))
        -- reached the mark: jump now
        if not running.jumped and left <= Lava.Settings().mark then
            running.jumped = true
            Lava.Jump()
        end
    end)
    if ns.Movers and ns.Movers.Attach then ns.Movers.Attach("qolLava", frame) end
    paint()
end

ns.On("UNIT_COMBAT", function(_, unit, action, _, _, school)
    if ns.IsSecret(unit) or ns.IsSecret(action) or ns.IsSecret(school) then return end
    if unit ~= "player" or action ~= "WOUND" or school ~= FIRE then return end
    local s = Lava.Settings()
    if not s.enabled or not frame then return end
    if fireDot() then return end
    -- no lava here: a fire hit is a spell (switch "only where there is lava")
    if s.onlyLava ~= false and not Lava.LavaHere() then return end
    -- a boss fight: only while swimming in the lava (boss fire comes in its rhythm too)
    if ns.EncounterInProgress and ns.EncounterInProgress() and not swimming() then return end
    local now = GetTime()
    local since = now - lastFire
    lastFire = now
    local fight = Q.InCombat()
    if running and not running.sample then
        -- the bar runs: a hit at the predicted tick sets it right; in a fight
        -- a hit in between is a mob's fire spell, not the lava
        local left = running.dur - (now - running.start)
        if not fight or left <= RHYTHM or now - running.start <= RHYTHM then Lava.Start(false) end
        return
    end
    -- out of combat any fire hit there is lava; in a fight only the rhythm
    if not fight or Lava.InRhythm(since) then Lava.Start(false) end
end)

local function samples()
    if not frame then return end
    if Q.Sample("lava") then
        if not running then Lava.Start(true) end
    elseif running and running.sample then
        Lava.Stop()
    end
end
ns.On("LG_MOVERS", samples)
ns.On("LG_QOL", function(_, key) if key == "lava" then paint(); samples() end end)

function Lava.Refresh() paint() end

ns.On("LG_READY", function()
    local s = Lava.Settings()
    holder = ns.Movers.Anchor("qolLava", L.QOL_LAVA_MOVER, { "CENTER", "CENTER", 0, -140 }, s.width, s.height, nil,
        { icon = "mountain", scalable = true, settings = function() ns.Window.ShowSettings("qol", L.QOL_LAVA) end,
          preview = function(kit)
              local st = Lava.Settings()
              kit:Rect(0, 0, kit.w * 0.65, kit.h, "warn", 0.55)
              local x = kit.w * math.min(1, st.mark / math.max(0.1, st.interval))
              kit:Rect(x - 1, 0, 3, kit.h, "good", 1)
          end })
    create()
end)
