-- The guide lives in its own folder (LiebeGruesse_Guide), loaded on demand: the
-- first use of ns.Guide (open, tour, search) loads it; until then only its page
-- entry is here.
local _, ns = ...
local UI, L = ns.UI, ns.L

local PART = "LiebeGruesse_Guide"
local proxy = {}

function ns.LoadGuide()
    if ns.Guide ~= proxy then return true end
    local fn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if fn then pcall(fn, PART) end
    if ns.Guide == proxy then return false end
    -- (loaded after the login: its own login work now)
    if ns.Guide.OnLoaded then ns.Safe(ns.Guide.OnLoaded) end
    return true
end

setmetatable(proxy, { __index = function(_, k)
    if ns.LoadGuide() then return ns.Guide[k] end
end })
ns.Guide = proxy

-- loaded or not (without loading it)
function ns.GuideLoaded() return ns.Guide ~= proxy end

UI.AddPage("guide", L.PAGE_GUIDE, 99, function(content, page)
    if ns.LoadGuide() and ns.GuidePage then return ns.GuidePage(content, page) end
end, { section = "top", icon = "book-open" })
