-- Item tooltips: who an item of the running session is for and how
-- long it can still be traded, how many answered while it is open, and who got the
-- same item before (loot history). Only lines that have something to say.
-- Switch: Settings().lcItemTip (on unless switched off).
local _, ns = ...
local L, Names, Items = ns.L, ns.Names, ns.Items
local Council = ns.Council

local function on() return ns.Database.Settings().lcItemTip ~= false end

local function leftText(sec)
    sec = math.max(0, math.floor(sec or 0))
    if sec >= 3600 then return ("%d:%02d h"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
    return ("%d min"):format(math.max(1, math.floor(sec / 60)))
end

local function addLines(tip, link)
    if not on() or not Council then return end
    local id = Items.ID(link)
    if not id then return end
    local lines = {}
    -- the running session: who it is for, or how many answered
    local s = Council.session
    for i, item in ipairs(s and s.items or {}) do
        if Items.ID(item.s) == id then
            if item.awarded then
                local c = s.cand[i] and s.cand[i][item.awarded]
                local r = c and Council.ResponseInfo(c.r, s)
                lines[#lines + 1] = { L.LCI_FOR:format(ns.ColorName(Names.Display(c and c.name or item.awarded), c and c.c))
                    .. (r and ("  " .. ns.Hex(r.c[1], r.c[2], r.c[3], r.t)) or ""), 1, 1, 1 }
                local left = Council.TradeLeft(s, i)
                if left and left > 0 then lines[#lines + 1] = { L.LCI_TRADE:format(leftText(left)), 0.91, 0.71, 0.29 } end
            elseif not s.ended then
                local n = 0
                for _, c in pairs(s.cand[i] or {}) do if c.r and c.r ~= "none" and c.r ~= "pass" and c.r ~= "autopass" then n = n + 1 end end
                lines[#lines + 1] = { L.LCI_OPEN:format(n), 0.8, 0.8, 0.8 }
            end
        end
    end
    -- the history: the last three times this item was given
    local hist = ns.Database.Guild().lootHistory or {}
    local before = {}
    for k = #hist, 1, -1 do
        local r = hist[k]
        if not r.test and Items.ID(r.i) == id then
            before[#before + 1] = ns.ColorName(Names.Display(r.to or "?")) .. "  " .. ns.Hex(0.67, 0.65, 0.64, (r.r or "") .. (r.t and (" · " .. date("%d.%m.", r.t)) or ""))
            if #before >= 3 then break end
        end
    end
    if #lines == 0 and #before == 0 then return end
    tip:AddLine(" ")
    tip:AddLine(L.LCI_HEAD, 0.17, 0.77, 0.63)
    for _, l in ipairs(lines) do tip:AddLine(l[1], l[2], l[3], l[4], true) end
    if #before > 0 then
        tip:AddLine(L.LCI_BEFORE, 0.6, 0.58, 0.56)
        for _, t in ipairs(before) do tip:AddLine(t, 1, 1, 1) end
    end
    tip:Show()
end

local function onItem(tooltip)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if not tooltip.GetItem then return end
    local _, link = tooltip:GetItem()
    if not link or ns.IsSecret(link) then return end
    ns.Safe(addLines, tooltip, link)
end

local hooked = false
local function hook()
    if hooked then return end
    hooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
    else
        for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tip and tip:HasScript("OnTooltipSetItem") then tip:HookScript("OnTooltipSetItem", onItem) end
        end
    end
end
ns.On("LG_READY", hook)
-- (loaded on demand after the login: hook at once)
if ns.loggedIn or (IsLoggedIn and IsLoggedIn()) then hook() end
