-- Color themes, fonts and textures. Everything created through the widget kit
-- is registered, so a theme or font change applies live.
local _, ns = ...
local Theme = {}
ns.Theme = Theme

Theme.WHITE = "Interface\\Buttons\\WHITE8X8"
Theme.ICONS = "Interface\\AddOns\\LiebeGruesse\\Media\\Icons\\"

-- Color roles. "gold" is the accent used for headings and highlights.
Theme.ROLES = { "bg", "sidebar", "header", "panel", "row", "rowAlt", "input", "hover", "selected", "border", "borderDim",
    "gold", "accent", "accentDim", "text", "textDim", "muted", "good", "warn", "bad", "button", "buttonHot",
    "bronze", "bronzeDim", "lapis", "tier1", "tier2", "tier3", "tier4", "tier5", "tier6", "tier7", "tier8" }

local function hex(h, a)
    h = h:gsub("#", "")
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a or 1 }
end

local function mix(c1, c2, t)
    return { c1[1] + (c2[1] - c1[1]) * t, c1[2] + (c2[2] - c1[2]) * t, c1[3] + (c2[3] - c1[3]) * t, 1 }
end

-- Graphite bases (neutral, not too dark); the accent colors headings, toggles, sliders and selection
local BASES = {
    -- very dark warm brown (window design 2.0): panels and alternating rows lift off it
    umber = {
        bg = "#110f0f", sidebar = "#0d0b0b", header = "#0f0d0d", panel = "#222020", row = "#282625", rowAlt = "#1f1d1d",
        input = "#121111", border = "#444140", borderDim = "#2e2a29", text = "#f3f1ef", textDim = "#bdb9b6",
        muted = "#8a8683", button = "#121111", buttonHot = "#1c1a19",
    },
    charcoal = {
        bg = "#17191d", sidebar = "#121417", header = "#1d2025", panel = "#20242a", row = "#20242a", rowAlt = "#1b1e23",
        input = "#141619", border = "#3d424b", borderDim = "#2d3138", text = "#f0f1f3", textDim = "#b0b5bd",
        muted = "#868b94", button = "#2c3037", buttonHot = "#363b43",
    },
    -- warm near-black stone (flat look, 1.0.94)
    stone = {
        bg = "#13110f", sidebar = "#0f0d0c", header = "#161311", panel = "#1a1714", row = "#1a1714", rowAlt = "#15130f",
        input = "#0f0d0b", border = "#3b3631", borderDim = "#2a2622", text = "#f2f0ed", textDim = "#a8a39d",
        muted = "#78736d", button = "#1d1a17", buttonHot = "#26221e",
    },
    -- "Classic": leather, dark parchment and gold (its own look, see UI/Classic.lua)
    classic = {
        bg = "#1e130b", sidebar = "#1a110a", header = "#22160d", panel = "#3a2818", row = "#35251a", rowAlt = "#2a1c12",
        input = "#150d07", border = "#a8823f", borderDim = "#6b5130", text = "#f0e2c4", textDim = "#cdb892",
        muted = "#957f5c", button = "#3a2618", buttonHot = "#523622",
    },
    navy = {
        bg = "#161a21", sidebar = "#11141a", header = "#1c2129", panel = "#20252e", row = "#20252e", rowAlt = "#1b1f27",
        input = "#13161c", border = "#3a414e", borderDim = "#2b313b", text = "#f0f2f6", textDim = "#aeb4c0",
        muted = "#848b99", button = "#2a303a", buttonHot = "#343b47",
    },
}

-- baseKey: a key of BASES or a table of colors; accent: "#rrggbb" or { r, g, b }
local function build(baseKey, accentHex)
    local base = type(baseKey) == "table" and baseKey or BASES[baseKey]
    local accent = type(accentHex) == "table" and { accentHex[1], accentHex[2], accentHex[3], 1 } or hex(accentHex)
    local c = {}
    for role, value in pairs(base) do c[role] = type(value) == "table" and { value[1], value[2], value[3], 1 } or hex(value) end
    c.gold, c.accent = accent, accent
    c.accentDim = mix(c.panel, accent, 0.22)
    c.selected = { accent[1], accent[2], accent[3], 0.16 }
    c.hover = { 1, 1, 1, 0.05 }
    c.good, c.warn, c.bad = hex("#5fd068"), hex("#ffb03a"), hex("#ed6c63")
    -- ornament colors taken from the logo (bronze frame, lapis center); same in every theme
    -- (flat look 1.0.94: the former bronze ornaments follow the theme accent)
    c.bronze, c.bronzeDim, c.lapis = accent, mix(c.panel, accent, 0.35), hex("#4c86c9")
    -- achievement tiers: bronze, silver, gold, platinum, emerald, diamond, master, challenger
    c.tier1, c.tier2, c.tier3, c.tier4 = hex("#c08a52"), hex("#c6ced8"), hex("#f2c64e"), hex("#86e0d4")
    c.tier5, c.tier6, c.tier7, c.tier8 = hex("#3fd27a"), hex("#8fd3ff"), hex("#b97dff"), hex("#ff5c8a")
    return c
end

-- colourways: name + one short line (shown in the theme menu)
Theme.PRESETS = {
    { key = "tide", name = "Tide", desc = "Teal on dark umber", colors = build("umber", "#0cd29d") },
    { key = "ember", name = "Ember", desc = "Glowing coals", colors = build("umber", "#ff8f32") },
    { key = "lg", name = "Liebe Grüße", desc = "The guild's own gold", colors = build("umber", "#e8c27a") },
    { key = "fel", name = "Emerald", desc = "Dreaming green", colors = build("umber", "#95fe32") },
    { key = "gold", name = "Radiance", desc = "Warm holy light", colors = build("umber", "#ffcc48") },
    { key = "rose", name = "Love Letter", desc = "Rose-pink greetings", colors = build("umber", "#ff6fab") },
    { key = "void", name = "Arcane", desc = "Violet spellfire", colors = build("umber", "#8474ff") },
    { key = "frost", name = "Moonwell", desc = "Cool moonlight", colors = build("umber", "#8dabff") },
    { key = "blood", name = "Crimson", desc = "Deep battle red", colors = build("umber", "#fb2132") },
    -- a look of its own: leather frame, parchment panels, gold edges and ornaments
    { key = "classic", name = "Classic", desc = "Leather, parchment and gold", classic = true, colors = build("classic", "#e8c27a") },
}
local presetByKey = {}
for _, p in ipairs(Theme.PRESETS) do presetByKey[p.key] = p end
Theme.DEFAULT = "tide"

Theme.colors = presetByKey[Theme.DEFAULT].colors

---------------------------------------------------------------------------
-- "UI addon" theme: the accent (and panel tone) of an installed the UI addon.
-- Read through its public skinning API (the UI addon.RegisterSkin -> S.GetAccentColor,
-- S.GetPanelColor, S.OnLooksChanged); without that callback (skinning for this
-- addon turned off there) its shared accent table is read instead. Only offered
-- while the UI addon is loaded; nothing runs without it.
---------------------------------------------------------------------------
local EUI = { accent = { 0.047, 0.824, 0.616 }, panel = { 0.08, 0.08, 0.08 } }
Theme.EUI = EUI
Theme.EUI_KEY = "eui"

local function euiAddon()
    local e = _G.EllesmereUI
    return type(e) == "table" and e or nil
end
function Theme.EUIAvailable() return euiAddon() ~= nil end

-- a neutral graphite base around the panel tone the UI addon uses
local function euiBase(p)
    local function tone(d)
        local function ch(v) return math.max(0, math.min(1, v + d)) end
        return { ch(p[1]), ch(p[2]), ch(p[3]) }
    end
    return {
        bg = tone(0), sidebar = tone(-0.022), header = tone(0.012), panel = tone(0.03), row = tone(0.03),
        rowAlt = tone(0.012), input = tone(-0.026), border = tone(0.15), borderDim = tone(0.085),
        text = "#f2f2f2", textDim = "#a9a9a9", muted = "#7a7a7a", button = tone(0.04), buttonHot = tone(0.075),
    }
end

local function num01(v)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    return math.max(0, math.min(1, v))
end

-- reads the current colors; true when they changed
function EUI.Read()
    local e = euiAddon()
    if not e then return false end
    local r, g, b, pr, pg, pb
    local skin = EUI.skin
    if skin and skin.GetAccentColor then
        local ok, a1, a2, a3 = pcall(skin.GetAccentColor)
        if ok then r, g, b = num01(a1), num01(a2), num01(a3) end
    end
    if not (r and g and b) and type(e.ELLESMERE_GREEN) == "table" then
        local c = e.ELLESMERE_GREEN
        r, g, b = num01(c.r), num01(c.g), num01(c.b)
    end
    if skin and skin.GetPanelColor then
        local ok, p1, p2, p3 = pcall(skin.GetPanelColor)
        if ok then pr, pg, pb = num01(p1), num01(p2), num01(p3) end
    end
    local changed = false
    local a, p = EUI.accent, EUI.panel
    if r and g and b and (math.abs(r - a[1]) + math.abs(g - a[2]) + math.abs(b - a[3])) > 0.002 then
        EUI.accent = { r, g, b }; changed = true
    end
    -- keep the base dark: a light custom panel color would wash out the text
    if pr and pg and pb and math.max(pr, pg, pb) <= 0.3 and (math.abs(pr - p[1]) + math.abs(pg - p[2]) + math.abs(pb - p[3])) > 0.002 then
        EUI.panel = { pr, pg, pb }; changed = true
    end
    if changed then EUI.version = (EUI.version or 0) + 1 end
    return changed
end

function EUI.Preset()
    if not EUI.readOnce then EUI.readOnce = true; EUI.Read() end
    local p = presetByKey[Theme.EUI_KEY]
    if not p then
        p = { key = Theme.EUI_KEY, name = "UI", desc = "The accent of your UI addon", eui = true }
        presetByKey[p.key] = p
    end
    if not p.colors or p.built ~= (EUI.version or 0) then
        p.colors = build(euiBase(EUI.panel), EUI.accent)
        p.built = EUI.version or 0
    end
    return p
end

-- every preset on offer: UI addon first while the UI addon is loaded
function Theme.Presets()
    if not Theme.EUIAvailable() then return Theme.PRESETS end
    local list = { EUI.Preset() }
    for _, p in ipairs(Theme.PRESETS) do list[#list + 1] = p end
    return list
end

---------------------------------------------------------------------------
-- Media: client fonts/textures plus LibSharedMedia when another addon has it
---------------------------------------------------------------------------
-- Expressway is not shipped with this addon (its license does not allow it).
-- It is the default when another installed addon provides it (or your own
-- copy at Media\Fonts\Expressway.ttf); otherwise the shipped Barlow is used.
local EXPRESSWAY = {
    "Interface\\AddOns\\LiebeGruesse\\Media\\Fonts\\Expressway.ttf",
    "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.TTF",
    "Interface\\AddOns\\ElvUI\\Core\\Media\\Fonts\\Expressway.ttf",
    "Interface\\AddOns\\ElvUI\\Media\\Fonts\\Expressway.ttf",
    "Interface\\AddOns\\FojjiCore\\font\\Expressway.ttf",
}
local FALLBACK_FONT = "Fonts\\ARIALN.TTF"
-- Barlow ships with the addon (SIL Open Font License, see Licenses): text in
-- Barlow Semi Condensed, titles, numbers and small caps in Barlow Condensed
local FONT_DIR = ns.media .. "Fonts\\"   -- follows the real addon folder name
local BARLOW = FONT_DIR .. "BarlowSemiCondensed-Medium.ttf"
local BARLOW_HEAD = FONT_DIR .. "BarlowCondensed-SemiBold.ttf"
-- weight "strong" (default): one step heavier – the game renders thinner than a browser
local WEIGHTS = {
    normal = { FONT_DIR .. "BarlowSemiCondensed-Medium.ttf", FONT_DIR .. "BarlowCondensed-SemiBold.ttf" },
    strong = { FONT_DIR .. "BarlowSemiCondensed-SemiBold.ttf", FONT_DIR .. "BarlowCondensed-Bold.ttf" },
    bold = { FONT_DIR .. "BarlowSemiCondensed-Bold.ttf", FONT_DIR .. "BarlowCondensed-ExtraBold.ttf" },
}
-- Preload every shipped cut during the loading screen: a font file the client
-- sees for the first time later can leave new text blank until it is set again
do
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(1, 1); holder:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 10, -10)
    for _, w in pairs(WEIGHTS) do
        for _, path in ipairs(w) do
            local fs = holder:CreateFontString(nil, "OVERLAY")
            pcall(fs.SetFont, fs, path, 12, "")
            fs:SetPoint("TOPLEFT")
            pcall(fs.SetText, fs, "Aa")
        end
    end
end
-- "Game": the client's own font for the addon's texts. Whatever is picked, only
-- the addon's own texts change – the game's and other addons' fonts never do.
local GAME_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local FONTS = {
    { key = "Game", path = GAME_FONT },
    { key = "Expressway", path = EXPRESSWAY[1] },
    { key = "Barlow", path = BARLOW },
    { key = "Arial Narrow", path = "Fonts\\ARIALN.TTF" },
    { key = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { key = "Skurri", path = "Fonts\\SKURRI.TTF" },
    { key = "Morpheus", path = "Fonts\\MORPHEUS.TTF" },
}
local TEXTURES = {
    { key = "Flat", path = "Interface\\Buttons\\WHITE8X8" },
    { key = "Blizzard", path = "Interface\\TargetingFrame\\UI-StatusBar" },
    { key = "Raid", path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { key = "Gloss", path = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
}

local function lsm()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local function mediaList(builtIn, kind)
    local list, seen = {}, {}
    for _, m in ipairs(builtIn) do
        local path = m.path
        local text = m.key
        if kind == "font" then
            path = Theme.FontPath(m.key)
            if m.key == "Game" then text = ns.L.FONT_GAME end
            if m.key == "Expressway" and not Theme.HasExpressway() then text = m.key .. " (" .. (ns.L.FONT_EXPRESSWAY_MISSING or "?") .. ")" end
        end
        list[#list + 1] = { value = m.key, text = text, path = path }
        seen[m.key] = true
    end
    local media = lsm()
    if media and media.HashTable then
        local hash = media:HashTable(kind) or {}
        local names = {}
        for name in pairs(hash) do if not seen[name] then names[#names + 1] = name end end
        table.sort(names)
        for _, name in ipairs(names) do list[#list + 1] = { value = name, text = name, path = hash[name] } end
    end
    return list
end

function Theme.Fonts() return mediaList(FONTS, "font") end
function Theme.Textures() return mediaList(TEXTURES, "statusbar") end

local function resolve(builtIn, kind, key, fallback)
    for _, m in ipairs(builtIn) do if m.key == key then return m.path end end
    local media = lsm()
    if media and key and media.IsValid and media:IsValid(kind, key) then return media:Fetch(kind, key) end
    return fallback
end

-- Checks whether a font file exists by loading it into a hidden font string
local probe, valid = nil, {}
local function fontWorks(path)
    if valid[path] ~= nil then return valid[path] end
    if not probe then
        local holder = CreateFrame("Frame")
        holder:Hide()
        probe = holder:CreateFontString()
    end
    probe:SetFont(FALLBACK_FONT, 12, "")
    local ok, set = pcall(probe.SetFont, probe, path, 12, "")
    local current = ok and probe:GetFont()
    Theme.lastProbe = { path = path, ok = ok, set = set, current = current }
    if not ok or set == false then valid[path] = false; return false end
    if set == true then valid[path] = true; return true end
    -- older clients return nothing: compare the path (the client may switch slashes or case)
    local function norm(p) return type(p) == "string" and p:gsub("/", "\\"):lower() or nil end
    local cur = norm(current)
    valid[path] = cur ~= nil and (cur == norm(path) or cur ~= norm(FALLBACK_FONT)) or false
    return valid[path]
end

local function expressway()
    local media = lsm()
    if media and media.IsValid and media:IsValid("font", "Expressway") then
        local path = media:Fetch("font", "Expressway")
        if path and fontWorks(path) then return path end
    end
    for _, path in ipairs(EXPRESSWAY) do
        if fontWorks(path) then return path end
    end
end

function Theme.HasExpressway() return expressway() ~= nil end

function Theme.FontPath(key)
    if key == "Game" then return GAME_FONT end
    if key == "Expressway" then return expressway() or FALLBACK_FONT end
    local path = resolve(FONTS, "font", key, FALLBACK_FONT)
    if path ~= FALLBACK_FONT and not path:find("^Fonts") and path:sub(1, #FONT_DIR) ~= FONT_DIR and not fontWorks(path) then return FALLBACK_FONT end
    return path
end

local LEGACY_TEXTURE = { fojjiBlank = "Flat", fojjiFlat = "Flat", Flach = "Flat", Glanz = "Gloss" }   -- old keys
Theme.LEGACY_TEXTURE = LEGACY_TEXTURE
function Theme.TexturePath(key)
    local media = lsm()
    if LEGACY_TEXTURE[key] and not (media and media:IsValid("statusbar", key)) then key = LEGACY_TEXTURE[key] end
    return resolve(TEXTURES, "statusbar", key, Theme.WHITE)
end

-- icons come in 16, 32 and 64 px (rendered at that size, not scaled down);
-- the smallest file that is at least as big as the icon on screen is used
local NO_SMALL = { ["portrait-ring"] = true }
local function pixelsPerUnit()
    local _, h = ns.Call(GetPhysicalScreenSize)
    local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local t = ns.db and ns.db.settings and ns.db.settings.theme
    return ((tonumber(h) or 1080) / 768) * (tonumber(scale) or 1) * ((t and t.windowScale) or 1)
end
function Theme.IconSize(size)
    if not size then return 32 end
    local px = size * pixelsPerUnit()
    return px <= 16 and 16 or (px <= 32 and 32 or 64)
end
-- path (without extension) and file size in px
function Theme.IconFile(name, size)
    local dim = NO_SMALL[name] and 64 or Theme.IconSize(size)
    if dim == 64 then return Theme.ICONS .. name, 64 end
    return Theme.ICONS .. dim .. "\\" .. name, dim
end
function Theme.Icon(name, size) return (Theme.IconFile(name, size)) end

-- Page icons (Media\Icons\lg-<page>.tga, 16 / 32 / 64 px) with a soft halo
-- each (Media\Icons\glow\lg-<page>.tga, white – tinted with the accent)
Theme.PAGE_ICONS = { ["achievements"] = true, ["admin"] = true, ["appearance"] = true, ["attune"] = true, ["blessings"] = true, ["bugs"] = true, ["community"] = true, ["cooldowns"] = true, ["council"] = true, ["credits"] = true, ["features"] = true, ["feed"] = true, ["general"] = true, ["greet"] = true, ["macros"] = true, ["guide"] = true, ["help"] = true, ["modules"] = true, ["notifications"] = true, ["notifylog"] = true, ["patchnotes"] = true, ["professions"] = true, ["qol"] = true, ["quick"] = true, ["raidnight"] = true, ["readycheck"] = true, ["reminders"] = true, ["role"] = true, ["roster"] = true, ["runs"] = true, ["start"] = true, ["stats"] = true, ["tests"] = true, ["tooltips"] = true, ["trade"] = true, ["versions"] = true }
-- the page's own icon name, nil without one
function Theme.PageIcon(key) return Theme.PAGE_ICONS[key] and ("lg-" .. key) or nil end
-- path of an icon's halo, nil for icons without one
function Theme.GlowFile(name)
    local key = type(name) == "string" and name:match("^lg%-(.+)$")
    return key and Theme.PAGE_ICONS[key] and (Theme.ICONS .. "glow\\" .. name) or nil
end
-- sets an icon on a texture in the file size that fits the texture's size
function Theme.SetIcon(tex, name)
    local w = tex.GetWidth and tex:GetWidth() or 0
    tex:SetTexture(Theme.Icon(name, (w and w > 0) and w or nil))
end

---------------------------------------------------------------------------
-- Settings access
---------------------------------------------------------------------------
local function settings()
    return ns.db and ns.db.settings.theme
end

-- the client's own font is in use (the addon changes no fonts, tooltips included)
function Theme.GameFont()
    local s = settings()
    return (s and s.font or "Expressway") == "Game"
end

-- head = true for titles, numbers and small upper-case labels
function Theme.Font(head)
    local s = settings()
    local key = s and s.font or "Expressway"
    if key == "Game" then return GAME_FONT end
    -- Expressway (when picked); without a copy on this client: Barlow
    if key == "Expressway" and not Theme.HasExpressway() then key = "Barlow" end
    if key == "Barlow" then
        -- shipped with the addon: used directly; Theme.SetFont falls back per font string
        -- if the client refuses the file (new files need a full game restart, not /reload)
        local w = WEIGHTS[s and s.weight or "strong"] or WEIGHTS.strong
        return w[head and 2 or 1]
    end
    return Theme.FontPath(key)
end

-- Sets a font and falls back to Arial Narrow only when the client refuses the file
Theme.refused = {}
function Theme.SetFont(fs, path, size, flags, own)
    -- "OUTLINE" is what the texts on the screen without an outline option ask
    -- for: the outline of Appearance › On screen when one is set there (own:
    -- the module chose it, nothing is changed)
    local o = (not own and flags == "OUTLINE" and Theme.HudOutline) and Theme.HudOutline() or nil
    if o then
        if o == "SHADOW" then
            flags = ""
            if fs.SetShadowOffset then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 1) end
        else
            flags = (o == "NONE") and "" or o
            if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
        end
    end
    local ok, set = pcall(fs.SetFont, fs, path, size, flags or "")
    if not ok or set == false then
        Theme.refused[path] = true
        fs:SetFont(FALLBACK_FONT, size, flags or "")
        return false
    end
    return true
end

-- offer the shipped fonts to other addons through LibSharedMedia (when one loads it)
local function registerMedia()
    local media = lsm()
    if not media or Theme.mediaRegistered then return end
    Theme.mediaRegistered = true
    local names = {
        { "Barlow", WEIGHTS.normal[1] }, { "Barlow SemiBold", WEIGHTS.strong[1] }, { "Barlow Bold", WEIGHTS.bold[1] },
        { "Barlow Condensed SemiBold", WEIGHTS.normal[2] }, { "Barlow Condensed Bold", WEIGHTS.strong[2] },
        { "Barlow Condensed ExtraBold", WEIGHTS.bold[2] },
    }
    local all = (media.LOCALE_BIT_western or 0) + (media.LOCALE_BIT_ruRU or 0)
    for _, n in ipairs(names) do pcall(media.Register, media, "font", n[1], n[2], all > 0 and all or nil) end
end
Theme.RegisterMedia = registerMedia
if ns.On then ns.On("PLAYER_LOGIN", registerMedia) end

-- /lg test font: which files load, which ones are in use
function Theme.FontReport()
    local s = settings()
    ns.Print(("font = %s, weight = %s"):format(tostring(s and s.font), tostring(s and s.weight or "strong")))
    for _, key in ipairs({ "normal", "strong", "bold" }) do
        for i, path in ipairs(WEIGHTS[key]) do
            valid[path] = nil
            local ok = fontWorks(path)
            ns.Print(("  %s %s: %s %s"):format(key, i == 1 and "text" or "head", ok and "|cff5fd068ok|r" or "|cffed6c63missing|r", path:match("[^\\]+$")))
            local p = Theme.lastProbe
            if p then ns.Print(("    SetFont=%s GetFont=%s"):format(tostring(p.set), tostring(p.current))) end
        end
    end
    ns.Print("  in use: " .. tostring(Theme.Font():match("[^\\]+$")) .. " / " .. tostring(Theme.Font(true):match("[^\\]+$")))
    local window = _G.LiebeGruesseMainWindow
    local sample = window and window.title or nil
    if sample and sample.GetFont then ns.Print("  window title: " .. tostring((sample:GetFont()))) end
    local refused = {}
    for path in pairs(Theme.refused) do refused[#refused + 1] = path:match("[^\\]+$") end
    ns.Print("  refused by the client: " .. (#refused > 0 and table.concat(refused, ", ") or "none"))
    ns.Print("  folder: " .. FONT_DIR)
    ns.Print(ns.L.SET_WEIGHT_TIP)
end

function Theme.FontSize(size)
    local s = settings()
    return math.max(6, math.floor((size or 12) * (s and s.fontScale or 1) + 0.5))
end

-- "Name  short line" with the name in the theme's accent (theme menu)
function Theme.PresetLabel(p)
    local a = p.colors.accent
    local m = p.colors.muted
    return ns.Hex(a[1], a[2], a[3], p.name) .. "   " .. ns.Hex(m[1], m[2], m[3], p.desc or "")
end

function Theme.Color(name)
    local c = Theme.colors[name] or Theme.colors.text
    return c[1], c[2], c[3], c[4]
end

-- glass: boxes, cards, inputs and rows inside the window are a little see-through,
-- so the window background shows lightly through every page. Frames of their own
-- on the screen (popups, menus, toasts) stay solid to stay readable
Theme.GLASS = { panel = 0.62, input = 0.62, row = 0.62, rowAlt = 0.62, header = 0.62 }
function Theme.SkinColor(frame, role)
    local r, g, b, a = Theme.Color(role)
    local glass = Theme.GLASS[role]
    if glass and not (frame and frame.lgOpaque) then a = (a or 1) * glass end
    return r, g, b, a
end

-- opening colour code for search highlights
function ns.HighlightCode(role)
    local r, g, b = Theme.Color(role or "accent")
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

function Theme.HexColor(name, text)
    local r, g, b = Theme.Color(name)
    return ns.Hex(r, g, b, text)
end

-- One-time move of v0.1/v0.2 settings to the new look
function Theme.Migrate()
    local s = settings()
    if not s or s.v3 then return end
    s.v3 = true
    if s.preset == "lg" or s.preset == nil or not presetByKey[s.preset] then s.preset = Theme.DEFAULT end
    s.colors = {}
    if s.font == "Friz Quadrata" or not s.font then s.font = "Expressway" end
    s.fontScale = s.fontScale or 0.95
    s.windowAlpha = s.windowAlpha or 1
    s.windowScale = s.windowScale or 1
end

-- 1.3.5: Expressway is the default font (was the game's font); the addon
-- still changes only its own texts
function Theme.Migrate7()
    local s = settings()
    if not s or s.v7 then return end
    s.v7 = true
    if s.font == "Game" or not s.font then s.font = "Expressway" end
end
-- window design 2.0: the dark umber surfaces as drawn (the former default "warm" tinted them orange)
-- design 2.0 (09.12.): every theme on the warm umber surfaces of the mockup
function Theme.Migrate9()
    local s = settings()
    if not s or s.v9 then return end
    s.v9 = true
    s.tone = "warm"
end
function Theme.Migrate8()
    local s = settings()
    if not s or s.v8 then return end
    s.v8 = true
    if s.tone == "warm" or not s.tone then s.tone = "theme" end
end

-- v1.0.64: Expressway is the default again (Barlow when the client has no copy)
function Theme.Migrate6()
    local s = settings()
    if not s or s.v6 then return end
    s.v6 = true
    if s.font == "Barlow" or not s.font then s.font = "Expressway" end
end

-- v1.0.20: the shipped Barlow becomes the default font (Appearance can switch back)
function Theme.Migrate5()
    local s = settings()
    if not s or s.v5 then return end
    s.v5 = true
    if s.font == "Expressway" or s.font == "Arial Narrow" or not s.font then s.font = "Barlow" end
end

-- v0.4: Expressway becomes the default font
function Theme.Migrate4()
    local s = settings()
    if not s or s.v4 then return end
    s.v4 = true
    if s.font == "Arial Narrow" or not s.font then s.font = "Expressway" end
end

-- The preset in use. With the UI addon loaded, "UI addon" replaces the default
-- theme until a theme is picked here (s.euiPicked); without it, a stored
-- "eui" falls back to the default.
function Theme.ActiveKey()
    local s = settings()
    local key = s and s.preset or Theme.DEFAULT
    if Theme.EUIAvailable() then
        if key == Theme.DEFAULT and not (s and s.euiPicked) then key = Theme.EUI_KEY end
        if key == Theme.EUI_KEY then EUI.Preset() end
    elseif key == Theme.EUI_KEY then
        key = Theme.DEFAULT
    end
    return presetByKey[key] and key or Theme.DEFAULT
end

-- Classic: the neutral greys of the modern design (fixed colours of pages and
-- widgets) turn into the matching leather brown; coloured values stay as they are
function Theme.Warm(r, g, b)
    if not Theme.classicOn or not r then return r, g, b end
    local hi, lo = math.max(r, g, b), math.min(r, g, b)
    if hi - lo > 0.04 or hi > 0.6 then return r, g, b end
    local l = (r + g + b) / 3
    return math.min(1, l * 1.45), l * 1.05, l * 0.62
end

-- the "Classic" look (leather, parchment, gold ornaments) is on
function Theme.IsClassic() return Theme.ActiveKey() == "classic" end
-- head texts from 14 up in the game's own serif font while Classic is on
Theme.CLASSIC_FONT = "Fonts\\FRIZQT__.TTF"
function Theme.TextFont(head, size)
    if head and (size or 12) >= 14 and Theme.classicOn then return Theme.CLASSIC_FONT end
    return Theme.Font(head)
end

-- Surface tone (Appearance › Style): the dark surfaces keep their brightness
-- and take a tint – "warm": the UI addon's calm warm tone (its panel
-- 0.069 / 0.058 / 0.047), "neutral": plain grey, "theme": as the theme draws them.
-- surfaces: warm = the umber of the design 2.0 under every theme (the UI addon
-- theme too), neutral = the same in grey, theme = the theme's own base
Theme.TONES = { warm = "umber", neutral = { 1, 1, 1 } }
Theme.TONE_DEFAULT = "warm"
local SURFACES = { "bg", "sidebar", "header", "panel", "row", "rowAlt", "input", "border", "borderDim", "button", "buttonHot" }
function Theme.Tone()
    local s = settings()
    local t = s and s.tone or Theme.TONE_DEFAULT
    return (t == "theme" or Theme.TONES[t]) and t or Theme.TONE_DEFAULT
end

function Theme.Load()
    local s = settings()
    local base = presetByKey[Theme.ActiveKey()] or presetByKey[Theme.DEFAULT]
    local colors = {}
    for _, role in ipairs(Theme.ROLES) do
        local c = (s and s.colors and s.colors[role]) or base.colors[role]
        colors[role] = { c[1], c[2], c[3], c[4] or 1 }
    end
    -- surface tone (colours picked by hand stay as they are); Classic keeps its own surfaces
    Theme.classicOn = base.classic == true
    local tone = Theme.classicOn and "theme" or Theme.Tone()
    if tone ~= "theme" then
        local umber = build("umber", "#ffffff")
        for _, role in ipairs(SURFACES) do
            if umber[role] and not (s and s.colors and s.colors[role]) then
                local u = umber[role]
                colors[role] = { u[1], u[2], u[3], 1 }
            end
        end
        for _, role in ipairs({ "text", "textDim", "muted" }) do
            if umber[role] and not (s and s.colors and s.colors[role]) then
                local u = umber[role]
                colors[role] = { u[1], u[2], u[3], 1 }
            end
        end
    end
    local tint = Theme.TONES[tone]
    if type(tint) == "table" then
        for _, role in ipairs(SURFACES) do
            local c = colors[role]
            if c and not (s and s.colors and s.colors[role]) then
                local lum = (c[1] + c[2] + c[3]) / 3
                c[1], c[2], c[3] = math.min(1, lum * tint[1]), math.min(1, lum * tint[2]), math.min(1, lum * tint[3])
            end
        end
    end
    -- the accent override also drives the derived accent roles
    local accent = s and s.colors and (s.colors.accent or s.colors.gold)
    if accent then
        colors.gold, colors.accent = { accent[1], accent[2], accent[3], 1 }, { accent[1], accent[2], accent[3], 1 }
        if not s.colors.selected then colors.selected = { accent[1], accent[2], accent[3], 0.16 } end
        if not s.colors.accentDim then colors.accentDim = mix(colors.panel, accent, 0.22) end
    end
    Theme.colors = colors
end

---------------------------------------------------------------------------
-- Registry: widgets remember their color role and font size
---------------------------------------------------------------------------
local skins = setmetatable({}, { __mode = "k" })
local fills = setmetatable({}, { __mode = "k" })
local texts = setmetatable({}, { __mode = "k" })
local hooks = {}

function Theme.RegisterSkin(frame, bg, border) skins[frame] = { bg, border } end
function Theme.RegisterFill(tex, role) fills[tex] = role end
-- fn(frame, bgRole) for every skinned frame (the Classic look dresses them)
function Theme.EachSkin(fn) for frame, roles in pairs(skins) do fn(frame, roles[1]) end end
-- sets font and text of every theme text below `root` again (forces a redraw)
function Theme.Refont(root)
    local font, headFont = Theme.Font(), Theme.Font(true)
    for fs, info in pairs(texts) do
        local p = fs:GetParent()
        while p and p ~= root do p = p:GetParent() end
        if p == root then
            Theme.SetFont(fs, (info[4] and Theme.classicOn and (info[1] or 12) >= 14) and Theme.CLASSIC_FONT or (info[4] and headFont or font), Theme.FontSize(info[1]), info[3] or "", info[5])
            local t = fs:GetText()
            if t then fs:SetText(""); fs:SetText(t) end
        end
    end
end

function Theme.RegisterText(fs, size, role, flags, head, own) texts[fs] = { size, role, flags, head, own } end
-- fn() is called after every theme change (for widgets with own color logic)
function Theme.OnApply(fn) hooks[#hooks + 1] = fn end
-- /lg test perf: how many frames/textures/texts the theme keeps and how many repaint hooks
function Theme.Stats()
    local s, f, x = 0, 0, 0
    for _ in pairs(skins) do s = s + 1 end
    for _ in pairs(fills) do f = f + 1 end
    for _ in pairs(texts) do x = x + 1 end
    return s, f, x, #hooks
end

-- fontOnly: only the font size changed – texts keep the colours their pages
-- gave them (a selected entry, a coloured label), frames are not repainted
function Theme.Apply(fontOnly)
    Theme.Load()
    local font, headFont = Theme.Font(), Theme.Font(true)
    if not fontOnly then
        for frame, roles in pairs(skins) do
            if frame.SetBackdropColor then
                frame:SetBackdropColor(Theme.SkinColor(frame, roles[1]))
                frame:SetBackdropBorderColor(Theme.Color(roles[2]))
            end
        end
        -- (a texture's own alpha – a 14 % selection tint – is kept: on this client the
        -- vertex colour's alpha replaced it, and a theme switch made such tints solid)
        for tex, role in pairs(fills) do
            local keep = tex.GetAlpha and tex:GetAlpha()
            tex:SetVertexColor(Theme.SkinColor(nil, role))
            if keep and keep < 1 then tex:SetAlpha(keep) end
        end
    end
    for fs, info in pairs(texts) do
        Theme.SetFont(fs, (info[4] and Theme.classicOn and (info[1] or 12) >= 14) and Theme.CLASSIC_FONT or (info[4] and headFont or font), Theme.FontSize(info[1]), info[3] or "", info[5])
        if info[2] and not fontOnly then fs:SetTextColor(Theme.Color(info[2])) end
    end
    for _, fn in ipairs(hooks) do ns.Safe(fn) end
    ns.Fire("LG_THEME")
end

-- "modern" or "classic": Classic is a look of its own; Modern comes back with the
-- colourway used last
function Theme.Style() return Theme.IsClassic() and "classic" or "modern" end
function Theme.SetStyle(style)
    local s = settings()
    if style == "classic" then
        if not Theme.IsClassic() then Theme.SetPreset("classic") end
    elseif Theme.IsClassic() then
        local back = s.modernPreset
        if not back or back == "classic" or not presetByKey[back] then back = Theme.DEFAULT end
        Theme.SetPreset(back)
    end
end
function Theme.ModernPreset()
    local s = settings()
    local k = Theme.IsClassic() and (s and s.modernPreset) or Theme.ActiveKey()
    return presetByKey[k] and k ~= "classic" and k or Theme.DEFAULT
end
function Theme.SetPreset(key)
    local s = settings()
    if key ~= "classic" then s.modernPreset = key end
    s.preset = key
    -- a theme picked while the UI addon is loaded is kept (also the default one)
    if Theme.EUIAvailable() then s.euiPicked = true end
    s.colors = {}
    Theme.Apply()
end

-- the UI addon changed its looks (or we just looked): re-read, repaint when the
-- UI addon theme is in use. Runs on its change callback, at login and when the
-- window opens; never on a timer.
local euiPending
function EUI.Refresh()
    if not Theme.EUIAvailable() then return end
    local changed = EUI.Read()
    if changed and settings() and Theme.ActiveKey() == Theme.EUI_KEY then Theme.Apply() end
end
function EUI.Changed()
    -- a colour picker fires many times in a row: one repaint per 0.15 s at most
    if euiPending then return end
    euiPending = true
    ns.After(0.15, function() euiPending = false; EUI.Refresh() end)
end

local function euiRegister()
    local e = euiAddon()
    if not e or EUI.registered or type(e.RegisterSkin) ~= "function" then return end
    EUI.registered = true
    -- we only read the colors; none of our frames are handed to the UI addon
    pcall(e.RegisterSkin, "LiebeGruesse", function(S)
        EUI.skin = S
        if type(S) == "table" and S.OnLooksChanged then pcall(S.OnLooksChanged, EUI.Changed) end
        EUI.Changed()
    end)
end
euiRegister()
if ns.On then
    ns.On("PLAYER_LOGIN", function()
        euiRegister()
        -- its class/custom accent resolves at login: read once everything is up
        ns.After(0, EUI.Refresh)
    end)
end

-- the UI addon draws GameTooltip in its own style: our tooltips then leave it alone
function Theme.EUISkinsTooltips()
    if not Theme.EUIAvailable() then return false end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUIBlizzardSkin")
    if not loaded then return false end
    local db = _G.EllesmereUIDB
    return not (type(db) == "table" and db.customTooltips == false)
end

function Theme.SetColor(role, r, g, b, a)
    local s = settings()
    s.colors = s.colors or {}
    s.colors[role] = { r, g, b, a or 1 }
    Theme.Apply()
end

-- /lg test eui
function Theme.EUIReport()
    if not Theme.EUIAvailable() then ns.Print("UI addon: not loaded - the UI theme is not offered.") return end
    EUI.Read()
    local a = EUI.accent
    local s = settings()
    ns.Print(("UI addon: loaded, accent via %s: %s"):format(EUI.skin and "skinning API" or "shared accent table",
        ns.Hex(a[1], a[2], a[3], ("#%02x%02x%02x"):format(math.floor(a[1] * 255 + 0.5), math.floor(a[2] * 255 + 0.5), math.floor(a[3] * 255 + 0.5)))))
    ns.Print(("  theme in use: %s (stored %s, picked here: %s), live updates: %s"):format(Theme.ActiveKey(), tostring(s and s.preset),
        tostring(s and s.euiPicked or false), EUI.skin and "yes" or "on login / window open"))
    ns.Print("  game tooltip skinned by the UI addon: " .. (Theme.EUISkinsTooltips() and "yes (ours stay off)" or "no (ours draw their own look)"))
end

-- timed while /lg perf records
do
    local raw = Theme.Apply
    Theme.Apply = function(...) return ns.Prof.Run("redraw", "Theme.Apply (repaints everything)", raw, ...) end
end

---------------------------------------------------------------------------
-- On screen (Appearance › On screen): one look for every element the addon
-- puts on the screen – the outline of its texts, how icons are cut and
-- framed, the texture of its bars and how times are written. "auto" (unset):
-- every element keeps its own look.
---------------------------------------------------------------------------
local function hud() return (ns.Database and ns.Database.Settings().theme) or {} end

-- Order everywhere: what a module set itself > Appearance › On screen > the
-- module's own default. nil / "auto" / "" in the global settings = not set.
local function globalSet(k)
    local v = hud()[k]
    if v == nil or v == "auto" or v == "" then return nil end
    return v
end
Theme.GlobalSet = globalSet

-- text outline: "OUTLINE" | "THICKOUTLINE" | "NONE" | "SHADOW" (nil: each its own)
Theme.OUTLINES = { "auto", "OUTLINE", "THICKOUTLINE", "SHADOW", "NONE" }
function Theme.HudOutline() return globalSet("hudOutline") end
-- the outline a text gets: its own (set in the module) > global > its default
function Theme.TextOutline(own, default)
    if own ~= nil and own ~= "auto" then return own end
    return globalSet("hudOutline") or default or "OUTLINE"
end
-- sets the font with an outline name ("" / "NONE" = none, "SHADOW" = a shadow)
function Theme.SetFontOutline(fs, path, size, outline, shadowAlpha)
    local flags = (outline == "OUTLINE" or outline == "THICKOUTLINE") and outline or ""
    Theme.SetFont(fs, path, size, flags, true)
    if fs.SetShadowOffset then
        if outline == "SHADOW" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, shadowAlpha or 0.9)
        else fs:SetShadowOffset(0, 0) end
    end
end
-- the font of a module that has its own choice: its own (when changed) > the
-- global font of the addon
function Theme.ModuleFont(own, head)
    if own and own ~= "" and own ~= "auto" then return Theme.FontPath(own) end
    return Theme.Font(head)
end

-- icons: how much of the edge is cut away (0 = the whole icon with its frame)
function Theme.IconCrop()
    local v = tonumber(hud().iconCrop)
    return v and math.max(0, math.min(0.3, v)) or 0.08
end
-- the global crop only when one is set (nil: the element keeps its own zoom)
function Theme.IconCropSet()
    local v = tonumber(hud().iconCrop)
    return v and math.max(0, math.min(0.3, v)) or nil
end
function Theme.Crop(tex)
    if not tex then return end
    local c = Theme.IconCrop()
    tex:SetTexCoord(c, 1 - c, c, 1 - c)
end
-- the frame around icons: thickness in pixels (nil: the element's own)
function Theme.IconBorder(own)
    local v = tonumber(hud().iconBorder)
    if v == nil then return own end
    return math.max(0, math.min(4, math.floor(v)))
end
-- its colour: "auto" keeps the element's own (red = missing …), else black,
-- the accent or your class colour
function Theme.IconBorderColor(r, g, b, a)
    local mode = hud().iconBorderColor or "auto"
    if mode == "black" then return 0, 0, 0, a or 1 end
    if mode == "accent" then local cr, cg, cb = Theme.Color("accent"); return cr, cg, cb, a or 1 end
    if mode == "class" then
        local _, class = UnitClass("player")
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b, a or 1 end
    end
    return r, g, b, a
end

-- bars: own texture (set in the module) > global > the module's default
function Theme.BarTexture(ownKey, defaultKey)
    if ownKey and ownKey ~= "" then return Theme.TexturePath(ownKey) end
    local key = globalSet("barTexture")
    if key then return Theme.TexturePath(key) end
    if defaultKey then return Theme.TexturePath(defaultKey) end
    return Theme.WHITE
end

-- times: "auto" (each its own) | "short" (5m, 42s) | "clock" (5:03) | "long" (5m 3s)
Theme.TIME_FORMATS = { "auto", "short", "clock", "long" }
function Theme.FormatTime(sec)
    local f = hud().timeFormat
    if not f or f == "auto" or type(sec) ~= "number" then return nil end
    sec = math.max(0, sec)
    if f == "clock" then
        if sec >= 3600 then
            local h = math.floor(sec / 3600)
            return ("%d:%02d:%02d"):format(h, math.floor((sec - h * 3600) / 60), math.floor(sec % 60))
        end
        if sec >= 60 then return ("%d:%02d"):format(math.floor(sec / 60), math.floor(sec % 60)) end
        return ("%d"):format(math.floor(sec))
    end
    if f == "long" then
        if sec >= 3600 then return ("%dh %dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
        if sec >= 60 then
            local s = math.floor(sec % 60)
            return s > 0 and ("%dm %ds"):format(math.floor(sec / 60), s) or ("%dm"):format(math.floor(sec / 60))
        end
        return ("%ds"):format(math.floor(sec))
    end
    if sec >= 3600 then return ("%dh"):format(math.floor(sec / 3600 + 0.5)) end
    if sec >= 60 then return ("%dm"):format(math.floor(sec / 60 + 0.5)) end
    return ("%ds"):format(math.floor(sec))
end

-- after a change: every element draws again
function Theme.RefreshHud()
    for _, key in ipairs({ "reminders", "debuffs", "mana", "items", "lava", "rf" }) do ns.Fire("LG_QOL", key) end
    ns.Fire("LG_COOLDOWNS")
end
