-- Death screensaver: dead in a raid (and out of combat), a half see-through clown
-- head flies over the screen like the old DVD screensaver. Back in combat (battle
-- rez, Ankh) it is gone at once. A click: a horn and a random line.
-- Built only the first time it shows (nothing is made while you are alive);
-- settings in General settings, test with /lg dvd test.
local _, ns = ...
local L = ns.L

local DS = {}
ns.DeathScreensaver = DS

local MEDIA = ns.media .. "DeathScreensaver\\"
local TEX_U = 140 / 256          -- the picture is 140 of the 256 px wide canvas
local IMG_RATIO = 128 / 140
local NAME_H = 20
local CORNER_WINDOW = 0.12       -- an x and a y bounce this close together: a corner
local POP_LIFE = 1.4
local POP_MAX = 8

-- the lines a click shows (add more here)
DS.TEXTS = {
    "du noob", "LARRY!", "Slacker", "bla", "bla bla bla", "Larry halt",
    "Steh nicht im Feuer", "Wer hat gepullt?", "Repkosten!", "Release & run back",
    "Healer schuld", "gg wp", "AFK?", "noob noob noob",
}
local POP_COLORS = { { 1, 0.88, 0.30 }, { 1, 0.37, 0.66 }, { 0.37, 0.94, 1 }, { 0.62, 1, 0.37 }, { 1, 0.61, 0.18 } }
-- strong colours for hair and nose (face, mouth and bow tie keep theirs)
local TINTS = { { 1, 0.2, 0.2 }, { 1, 0.55, 0.1 }, { 1, 0.9, 0.2 }, { 0.3, 1, 0.3 }, { 0.2, 0.9, 1 },
    { 0.3, 0.45, 1 }, { 0.75, 0.3, 1 }, { 1, 0.3, 0.8 } }

local DEFAULTS = { enabled = true, opacity = 0.6, size = 140, speed = 150, colorSwap = true, sound = true,
    raidOnly = true, showAsGhost = false }

function DS.Settings()
    local st = ns.Database.Settings()
    st.deathSaver = st.deathSaver or {}
    local s = st.deathSaver
    for k, v in pairs(DEFAULTS) do if s[k] == nil then s[k] = v end end
    return s
end

---------------------------------------------------------------------------
-- Frames (made on the first show)
---------------------------------------------------------------------------
local holder, btn, texBase, texColor, texGrey, nameFS, cornerFS
local x, y, dx, dy = 100, 80, 1, 1
local mul, tgt = 1, 1
local now, boostAt, boostEnd = 0, 0, 0
local lastHitX, lastHitY = -99, -99
local corners = 0
local lastClick = -1
local pool = {}
local testUntil = 0

local function popUpdate(f, elapsed)
    f.t = f.t + elapsed
    local p = f.t / POP_LIFE
    if p >= 1 then f:Hide(); return end
    local s
    if p < 0.15 then s = 0.4 + (1.15 - 0.4) * (p / 0.15)
    elseif p < 0.25 then s = 1.15 - 0.15 * ((p - 0.15) / 0.1)
    else s = 1 end
    f:SetScale(s)
    f:SetAlpha(p < 0.7 and 1 or (1 - (p - 0.7) / 0.3))
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "TOPLEFT", f.px / s, (-f.py - 60 * p) / s)
end

-- a line popping up at a spot (from the top left of the screen); frames are reused
local function pop(px, py, text)
    local f
    for _, p in ipairs(pool) do if not p:IsShown() then f = p; break end end
    if not f then
        if #pool >= POP_MAX then
            f = pool[1]
        else
            f = CreateFrame("Frame", nil, holder)
            f:SetSize(1, 1)
            f:SetFrameLevel(btn:GetFrameLevel() + 5)
            f.fs = f:CreateFontString(nil, "OVERLAY")
            f.fs:SetFont(STANDARD_TEXT_FONT, 32, "THICKOUTLINE")
            f.fs:SetPoint("CENTER")
            f:SetScript("OnUpdate", popUpdate)
            pool[#pool + 1] = f
        end
    end
    local c = POP_COLORS[math.random(#POP_COLORS)]
    f.fs:SetText(text)
    f.fs:SetTextColor(c[1], c[2], c[3])
    f.px, f.py, f.t = px, py, 0
    f:Show()
end

local function swapColor()
    if not DS.Settings().colorSwap then return end
    if math.random() < 0.25 then
        texGrey:Hide(); texColor:Show()          -- the original colours
    else
        local c = TINTS[math.random(#TINTS)]
        texColor:Hide(); texGrey:Show(); texGrey:SetVertexColor(c[1], c[2], c[3])
    end
end

local function clamp()
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    x = math.max(0, math.min(x, W - btn:GetWidth()))
    y = math.max(0, math.min(y, H - btn:GetHeight()))
end

local function place()
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
end

local function onUpdate(_, elapsed)
    -- (after a stutter or a loading screen: no jump across the screen)
    elapsed = math.min(elapsed, 0.05)
    now = now + elapsed
    -- now and then it speeds up: fast up, slowly back down
    if now > boostAt then
        tgt = 2.2 + math.random() * 2
        boostEnd = now + 0.5 + math.random()
        boostAt = boostEnd + 2.5 + math.random() * 5.5
    end
    if now > boostEnd then tgt = 1 end
    local k = (tgt > mul) and 7 or 2
    mul = mul + (tgt - mul) * math.min(1, elapsed * k)

    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local bw, bh = btn:GetWidth(), btn:GetHeight()
    local v = DS.Settings().speed * (H / 720) * mul * elapsed
    x, y = x + dx * v, y + dy * v
    local hitX, hitY = false, false
    if x <= 0 then x, dx, hitX = 0, 1, true elseif x >= W - bw then x, dx, hitX = W - bw, -1, true end
    if y <= 0 then y, dy, hitY = 0, 1, true elseif y >= H - bh then y, dy, hitY = H - bh, -1, true end
    if hitX then lastHitX = now end
    if hitY then lastHitY = now end
    if hitX or hitY then
        swapColor()
        if math.abs(lastHitX - lastHitY) < CORNER_WINDOW then
            lastHitX, lastHitY = -99, -99
            corners = corners + 1
            cornerFS:SetText(L.DS_CORNERS:format(corners))
            pop(x + bw / 2, y + bh / 2, L.DS_CORNER)
        end
    end
    place()
end

local function onClick()
    if GetTime() - lastClick < 0.15 then return end   -- no horn noise from fast clicks
    lastClick = GetTime()
    if DS.Settings().sound then PlaySoundFile(MEDIA .. "troete" .. math.random(4) .. ".ogg", "Master") end
    local scale = UIParent:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / scale, cy / scale
    pop(cx, UIParent:GetHeight() - cy, DS.TEXTS[math.random(#DS.TEXTS)])
end

local function build()
    if holder then return end
    -- HIGH, not above: the release and rez popups (DIALOG) stay on top and clickable;
    -- only the clown takes the mouse, the full-screen holder lets every click through
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetAllPoints(UIParent)
    holder:SetFrameStrata("HIGH")
    holder:EnableMouse(false)
    holder:Hide()
    btn = CreateFrame("Button", nil, holder)
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", onClick)
    local function layer(file, sub)
        local t = btn:CreateTexture(nil, "ARTWORK", nil, sub)
        t:SetTexture(MEDIA .. file)
        t:SetTexCoord(0, TEX_U, 0, 1)
        t:SetPoint("TOP", btn, "TOP", 0, 0)
        return t
    end
    texBase = layer("clown_base", 0)
    texColor = layer("clown_hairnose_color", 1)
    texGrey = layer("clown_hairnose_grey", 2)
    texGrey:Hide()
    nameFS = btn:CreateFontString(nil, "OVERLAY")
    nameFS:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
    nameFS:SetTextColor(1, 1, 1)
    nameFS:SetPoint("TOP", texBase, "BOTTOM", 0, -2)
    cornerFS = holder:CreateFontString(nil, "OVERLAY")
    cornerFS:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    cornerFS:SetTextColor(1, 1, 1, 0.55)
    cornerFS:SetPoint("BOTTOMRIGHT", -16, 16)
    holder:SetScript("OnUpdate", onUpdate)
end

local function applyLayout()
    local s = DS.Settings()
    local w = s.size
    local h = w * IMG_RATIO
    for _, t in ipairs({ texBase, texColor, texGrey }) do t:SetSize(w, h) end
    btn:SetSize(w, h + NAME_H)
    btn:SetAlpha(s.opacity)
    nameFS:SetText(ns.Call(UnitName, "player") or "")
end

---------------------------------------------------------------------------
-- When it shows (always from the real state: PLAYER_ALIVE fires on release too)
---------------------------------------------------------------------------
local function shouldShow()
    local s = DS.Settings()
    if not s.enabled then return false end
    if GetTime() < testUntil then return true end
    if ns.Call(UnitIsDeadOrGhost, "player") ~= true then return false end
    if ns.Call(UnitIsGhost, "player") == true and not s.showAsGhost then return false end
    if ns.Call(UnitAffectingCombat, "player") == true or InCombatLockdown() then return false end
    if s.raidOnly then
        local _, kind = IsInInstance()
        if kind ~= "raid" then return false end
    end
    return true
end

function DS.Evaluate()
    if not ns.db then return end
    if shouldShow() then
        build()
        if not holder:IsShown() then
            applyLayout()
            x = math.random() * math.max(0, UIParent:GetWidth() - btn:GetWidth())
            y = math.random() * math.max(0, UIParent:GetHeight() - btn:GetHeight())
            dx = math.random() < 0.5 and -1 or 1
            dy = math.random() < 0.5 and -1 or 1
            mul, tgt = 1, 1
            boostAt = now + 2 + math.random() * 3
            clamp(); place()
            holder:Show()
        end
    elseif holder then
        holder:Hide()
    end
end

function DS.IsShown() return holder ~= nil and holder:IsShown() end
-- (for the tests) the full-screen holder and the clown button
function DS.Frames() return holder, btn end

-- settings changed while it flies
function DS.Refresh()
    if holder and holder:IsShown() then applyLayout(); clamp(); place() end
    DS.Evaluate()
end

-- /lg dvd test: shown for a while without dying
function DS.Test(seconds)
    testUntil = GetTime() + (seconds or 15)
    DS.Evaluate()
    ns.After((seconds or 15) + 0.1, DS.Evaluate)
end

for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_REGEN_ENABLED",
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    ns.On(e, function() DS.Evaluate() end)
end
-- a battle rez / Ankh: combat comes first – gone at once, no fade
ns.On("PLAYER_REGEN_DISABLED", function() if holder and GetTime() >= testUntil then holder:Hide() end end)
for _, e in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    ns.On(e, function() if holder and holder:IsShown() then clamp(); place() end end)
end
