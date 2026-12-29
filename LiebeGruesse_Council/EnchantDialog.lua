-- Enchants of the BiS lists on screen: the green line under an item, its tooltip lines,
-- the menu entry and the window to pick another enchant for a slot (whoever may edit the
-- BiS lists; everybody else only sees them).
local _, ns = ...
local UI, Theme, L, Items, Names = ns.UI, ns.Theme, ns.L, ns.Items, ns.Names
local En = ns.Enchants

---------------------------------------------------------------------------
-- Display helpers
---------------------------------------------------------------------------
-- the effect in green; an own change has a dot behind it. nil: nothing to show
function En.Line(spec, entry)
    local r = entry and En.Get(spec, entry.slot, entry.i)
    if not r then return nil end
    local dot = r.from == "own" and Theme.HexColor("accent", " •") or ""
    if r.id == 0 then return r.from == "own" and (Theme.HexColor("muted", L.ENCH_NONE) .. dot) or nil end
    return Theme.HexColor("good", r.info) .. dot
end
-- the lines under an item's tooltip (GameTooltip is open already)
function En.AddTip(spec, entry)
    local r = entry and En.Get(spec, entry.slot, entry.i)
    local may = entry and En.MayEdit() and En.CanEnchant(entry.slot)
    if not r and not may then return end
    GameTooltip:AddLine(" ")
    if r then
        GameTooltip:AddLine(r.id == 0 and L.ENCH_NONE or r.name, 0.5, 0.83, 0.43)
        if r.id ~= 0 and r.info ~= r.name then GameTooltip:AddLine(r.info, 0.8, 0.8, 0.8, true) end
        if r.from == "own" then
            GameTooltip:AddLine(r.by and L.ENCH_OWN_BY:format(Names.Display(r.by)) or L.ENCH_OWN, 0.95, 0.64, 0.23)
        end
    end
    if may then GameTooltip:AddLine(L.ENCH_RIGHT_CLICK, 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end
-- the entry of a slot's right-click menu; nil: not for me, or a slot without enchants
function En.MenuEntry(spec, entry)
    if not spec or not entry or not En.MayEdit() or not En.CanEnchant(entry.slot) then return nil end
    return { text = L.ENCH_CHANGE, func = function() En.Open(spec, entry) end }
end
function En.Menu(spec, entry)
    local e = En.MenuEntry(spec, entry)
    if e then GameTooltip:Hide(); UI.ContextMenu({ e }) end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local win
local function pick(id)
    if win.spec and En.Set(win.spec, win.entry.slot, id) then win:Hide() end
end
local function create()
    win = ns.BisDialogs.Dialog("LiebeGruesseEnchantPick", 560, 560)
    win.title:SetText(L.ENCH_TITLE)
    win.icon = UI.ItemIcon(win, 36)
    win.icon:SetPoint("TOPLEFT", 18, -58)
    win.name = UI.Text(win, 13, "text", "LEFT", nil, true)
    win.name:SetPoint("TOPLEFT", win.icon, "TOPRIGHT", 10, -2)
    win.name:SetPoint("TOPRIGHT", -18, -60)
    win.name:SetWordWrap(false)
    win.now = UI.Text(win, 11, "textDim", "LEFT")
    win.now:SetPoint("TOPLEFT", win.name, "BOTTOMLEFT", 0, -5)
    win.now:SetPoint("TOPRIGHT", win.name, "BOTTOMRIGHT", 0, -5)
    win.now:SetWordWrap(false)
    win.search = UI.EditBox(win, 524, 26, L.ENCH_SEARCH)
    win.search:SetPoint("TOPLEFT", 18, -106)
    win.search.onChange = function(_, text) win.query = text or ""; En.Refresh() end
    win.list = UI.List(win, {
        rowHeight = 40, noSort = true,
        columns = {
            { key = "e", title = L.ENCH_COL, flex = true, icon = function(r) return "Interface\\Icons\\" .. r.e.icon end,
              text = function(r) return r.e.name .. "\n" .. Theme.HexColor("good", r.e.info) end },
            { key = "tag", title = "", width = 90, align = "RIGHT", text = function(r)
                  if r.default then return Theme.HexColor("warn", L.ENCH_DEFAULT) end
                  if r.later then return Theme.HexColor("muted", L.BISM_PHASE_N:format(r.e.phase)) end
                  return ""
              end },
        },
        isSelected = function(r) return r.on end,
        onClick = function(r, button) if button ~= "RightButton" then pick(r.e.id) end end,
    })
    win.list:SetPoint("TOPLEFT", 18, -140)
    win.list:SetPoint("BOTTOMRIGHT", -18, 58)
    win.none = UI.Button(win, L.ENCH_NONE, 130, 28, function() pick(0) end)
    win.none:SetPoint("BOTTOMLEFT", 18, 16)
    win.none.tip = L.ENCH_NONE_TIP
    win.reset = UI.Button(win, L.ENCH_RESET, 130, 28, function() pick(nil) end)
    win.reset:SetPoint("LEFT", win.none, "RIGHT", 8, 0)
    win.reset.tip = L.ENCH_RESET_TIP
    win:Hide()
end

function En.Refresh()
    if not win or not win:IsShown() or not win.spec then return end
    local spec, entry = win.spec, win.entry
    -- (the rights can go while it is open)
    if not En.MayEdit() then win:Hide(); return end
    win.icon:SetItem("item:" .. entry.i)
    win.name:SetText((Items.LinkText and Items.LinkText("item:" .. entry.i)) or Items.NameText(entry.i) or ("#" .. entry.i))
    local r, loading = En.Get(spec, entry.slot, entry.i)
    local now = loading and "…" or (not r or r.id == 0) and L.ENCH_NONE or r.name
    win.now:SetText(ns.Bis.SpecName(spec, true) .. " · " .. now
        .. (r and r.from == "own" and Theme.HexColor("accent", "  • " .. L.ENCH_OWN) or ""))
    local rows, marked = En.Choices(spec, entry.slot, entry.i, win.query), false
    for k, x in ipairs(rows) do
        x.key = x.e.id .. ":" .. k
        -- (two names of one effect: the first one is lit)
        x.on = r ~= nil and not marked and x.e.id == r.id and x.e.name == r.name
        marked = marked or x.on
    end
    win.list:SetRows(rows)
    win.list:SetEmptyText((win.query or "") ~= "" and L.ENCH_NO_HIT or L.ENCH_NO_CHOICE)
    win.reset:SetEnabled(En.HasOwn(spec, entry.slot))
end

-- entry: a line of the list ({ slot, i }): the slot's enchant, chosen for this item
function En.Open(spec, entry)
    if not spec or not entry or not En.MayEdit() then return end
    if not win then create() end
    win.spec, win.entry, win.query = spec, { slot = entry.slot, i = entry.i }, ""
    win.search:SetText("")
    win:Show(); win:Raise()
    En.Refresh()
end
function En.Window() return win end
local function later() if win and win:IsShown() then ns.Debounce("enchant-pick", 0.3, En.Refresh) end end
ns.On("LG_BIS", later)
ns.On("LG_ITEMS", later)
