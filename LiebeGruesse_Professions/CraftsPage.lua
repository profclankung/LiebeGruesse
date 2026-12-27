-- "Guild crafting" tab of the professions page: professions on the left,
-- recipes (expandable: materials and every crafter) or members on the right.
local _, ns = ...
local UI, Theme, L, Items = ns.UI, ns.Theme, ns.L, ns.Items
local Crafts = ns.Crafts
local Page = {}
ns.CraftsPage = Page

local FAV = "__fav"

local state = { prof = nil, mode = "recipes", search = "", onlineOnly = false, expanded = {}, member = nil, slot = nil }
Page.state = state

---------------------------------------------------------------------------
-- Slots: what a recipe is for (Neck, Chest, Weapon …) – from the crafted
-- item, enchants from their name ("Enchant Bracer" / "Armschiene")
---------------------------------------------------------------------------
local SLOTS = {
    { key = "head", inv = { "INVTYPE_HEAD" } },
    -- WoW: Forever has neck enchants ("Enchant Neck/Amulet - …")
    { key = "neck", inv = { "INVTYPE_NECK" }, words = { "neck", "necklace", "amulet", "halskette", "amulett", "hals " } },
    { key = "shoulder", inv = { "INVTYPE_SHOULDER" } }, { key = "back", inv = { "INVTYPE_CLOAK" }, words = { "cloak", "umhang" } },
    { key = "chest", inv = { "INVTYPE_CHEST", "INVTYPE_ROBE" }, words = { "chest", "brust" } },
    { key = "wrist", inv = { "INVTYPE_WRIST" }, words = { "bracer", "armschiene" } },
    { key = "hands", inv = { "INVTYPE_HAND" }, words = { "gloves", "handschuhe" } },
    { key = "waist", inv = { "INVTYPE_WAIST" } }, { key = "legs", inv = { "INVTYPE_LEGS" } },
    { key = "feet", inv = { "INVTYPE_FEET" }, words = { "boots", "stiefel" } },
    { key = "finger", inv = { "INVTYPE_FINGER" }, words = { "enchant ring", "ring -" } }, { key = "trinket", inv = { "INVTYPE_TRINKET" } },
    { key = "twohand", inv = { "INVTYPE_2HWEAPON" }, words = { "2h weapon", "zweihandwaffe", "zweihändige waffe" } },
    { key = "weapon", inv = { "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND" }, words = { "weapon", "waffe" } },
    { key = "offhand", inv = { "INVTYPE_SHIELD", "INVTYPE_HOLDABLE" }, words = { "shield", "schild" } },
    { key = "ranged", inv = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" } },
    { key = "bag", inv = { "INVTYPE_BAG", "INVTYPE_QUIVER" } },
}
local SLOT_BY_INV, SLOT_BY_KEY = {}, {}
for i, s in ipairs(SLOTS) do
    s.order = i
    SLOT_BY_KEY[s.key] = s
    for _, inv in ipairs(s.inv) do SLOT_BY_INV[inv] = s.key end
end
Page.SLOTS = SLOTS
-- the slot name of the client (INVTYPE_* globals), English as fallback
local SLOT_NAME = { head = "Head", neck = "Neck", shoulder = "Shoulder", back = "Back", chest = "Chest", wrist = "Wrist",
    hands = "Hands", waist = "Waist", legs = "Legs", feet = "Feet", finger = "Finger", trinket = "Trinket",
    twohand = "Two-Hand", weapon = "One-Hand", offhand = "Off Hand", ranged = "Ranged", bag = "Bag" }
local SLOT_GLOBAL = { head = "INVTYPE_HEAD", neck = "INVTYPE_NECK", shoulder = "INVTYPE_SHOULDER", back = "INVTYPE_CLOAK",
    chest = "INVTYPE_CHEST", wrist = "INVTYPE_WRIST", hands = "INVTYPE_HAND", waist = "INVTYPE_WAIST", legs = "INVTYPE_LEGS",
    feet = "INVTYPE_FEET", finger = "INVTYPE_FINGER", trinket = "INVTYPE_TRINKET", twohand = "INVTYPE_2HWEAPON",
    weapon = "INVTYPE_WEAPON", offhand = "INVTYPE_WEAPONOFFHAND", ranged = "INVTYPE_RANGED", bag = "INVTYPE_BAG" }
function Page.SlotName(key)
    local g = SLOT_GLOBAL[key] and _G[SLOT_GLOBAL[key]]
    return type(g) == "string" and g ~= "" and g or SLOT_NAME[key] or key
end

local slotCache = {}
function Page.SlotOf(id)
    local hit = slotCache[id]
    if hit ~= nil then return hit or nil end
    local e = Crafts.Meta(id)
    local slot
    if e and e.o then
        -- the instant info knows every item; "" = not worn (a potion)
        local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local known, inv
        if instant then
            local itemID, _, _, loc = ns.Call(instant, e.o)
            if itemID then known, inv = true, loc end
        end
        if not known then
            local info = Items.Info(e.o)
            if not info then return nil end   -- (unknown yet: not cached)
            inv = info.equipLoc
        end
        slot = inv and inv ~= "" and SLOT_BY_INV[inv] or false
    elseif Crafts.RecipeProf(id) == "enchanting" then
        -- enchants: the slot word of the name (2H before weapon)
        local names = { (Crafts.Name(id) or ""):lower(), (e and e.n or ""):lower() }
        for _, s in ipairs(SLOTS) do
            for _, w in ipairs(s.words or {}) do
                for _, n in ipairs(names) do if not slot and n:find(w, 1, true) then slot = s.key end end
            end
        end
    end
    slotCache[id] = slot or false
    return slot
end

local function glyph(name, role, size) return UI.Glyph(name, role, size) end

local function matches(text, query)
    return query == "" or (text or ""):lower():find(query, 1, true) ~= nil
end

local function anyOnline(list)
    for _, key in ipairs(list) do if Crafts.Online(key) then return true end end
    return false
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function memberSkill(prof, key)
    local idx = Crafts.Index()
    local p = idx.profs[prof]
    local m = p and p.members[key]
    if not m then return "" end
    local text = m.m and ("%d/%d"):format(m.s or 0, m.m) or tostring(m.s or "?")
    if m.x then text = text .. Theme.HexColor("muted", "  " .. m.x) end
    return text
end

local function view()
    local st = ns.Database.Settings()
    st.craftView = st.craftView or {}
    local v = st.craftView
    if v.mats == nil then v.mats = true end
    if v.crafters == nil then v.crafters = true end
    if v.cost == nil then v.cost = true end
    return v
end
Page.View = view

local function isOpen(key)
    local e = state.expanded[key]
    if e ~= nil then return e end
    return state.expandAll or false
end

-- Adds a recipe row plus, when expanded, its materials and crafters
local function addRecipe(rows, id, prefix)
    local crafters = Crafts.Crafters(id)
    if state.onlineOnly and not anyOnline(crafters) then return end
    local key = (prefix or "") .. id
    local v = view()
    local open = isOpen(key) and (v.mats or v.crafters)
    rows[#rows + 1] = { kind = "recipe", key = key, id = id, crafters = crafters, open = open }
    if not open then return end
    local meta = Crafts.Meta(id)
    local reagents = {}
    for item, qty in pairs(meta and meta.r or {}) do reagents[#reagents + 1] = { item = item, qty = qty } end
    table.sort(reagents, function(a, b) return a.item < b.item end)
    if v.mats then
        if #reagents == 0 then
            rows[#rows + 1] = { kind = "note", key = key .. ":n", id = id, text = L.CRAFT_NO_REAGENTS }
        end
        for _, r in ipairs(reagents) do
            rows[#rows + 1] = { kind = "reagent", key = key .. ":r" .. r.item, id = id, item = r.item, qty = r.qty }
        end
    end
    local prof = Crafts.RecipeProf(id)
    for _, c in ipairs(crafters) do
        if v.crafters and (not state.onlineOnly or Crafts.Online(c)) then
            rows[#rows + 1] = { kind = "crafter", key = key .. ":c" .. c, id = id, member = c, prof = prof }
        end
    end
end

-- Strength of a recipe, best first: the item level of what it makes, for
-- enchants and the like the best material (Illusion Dust over Vision Dust);
-- then the quality and the tier word of the name (Major > Superior > Greater …)
local TIERS = {
    { 6, { "major", "erhebliche", "erheblicher" } }, { 5, { "superior", "überragende", "überragender" } },
    { 4, { "greater", "große", "großer", "großes" } },
    { 2, { "lesser", "geringe", "geringer" } }, { 1, { "minor", "schwache", "schwacher" } },
}
local function tierOf(name)
    local padded = " " .. name:gsub("[%-:,%(%)%[%]]", " ") .. " "
    for _, t in ipairs(TIERS) do
        for _, w in ipairs(t[2]) do
            if padded:find(" " .. w .. " ", 1, true) then return t[1] end
        end
    end
    return 3
end
function Page.Strength(id)
    local e = Crafts.Meta(id)
    local level, quality = 0, 0
    if e and e.o then
        local info = Items.Info(e.o)
        if info then level, quality = info.level or 0, info.quality or 0 end
    end
    if level <= 1 and e and e.r then
        for item in pairs(e.r) do
            local info = Items.Info(item)
            if info and (info.level or 0) > level then level = info.level end
        end
    end
    return level, quality, tierOf(Crafts.Name(id):lower())
end

local function sortedIds(ids)
    local list = {}
    for id in pairs(ids) do
        local level, quality, tier = Page.Strength(id)
        list[#list + 1] = { id = id, name = Crafts.Name(id):lower(), level = level, quality = quality, tier = tier }
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        if a.quality ~= b.quality then return a.quality > b.quality end
        if a.tier ~= b.tier then return a.tier > b.tier end
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    return list
end

-- grouped by profession with header rows
local function groupedRows(ids)
    local byProf = {}
    for id in pairs(ids) do
        local p = Crafts.RecipeProf(id) or "?"
        byProf[p] = byProf[p] or {}
        byProf[p][id] = true
    end
    local profs = {}
    for p in pairs(byProf) do profs[#profs + 1] = p end
    table.sort(profs, function(a, b)
        local ia, ib = Crafts.ProfInfo(a), Crafts.ProfInfo(b)
        return (ia and ia.order or 99) < (ib and ib.order or 99)
    end)
    local rows = {}
    for _, p in ipairs(profs) do
        local start = #rows + 1
        rows[#rows + 1] = { kind = "head", key = "h:" .. p, prof = p }
        for _, e in ipairs(sortedIds(byProf[p])) do addRecipe(rows, e.id) end
        if #rows == start then rows[start] = nil end
    end
    return rows
end

local function recipeRowsFor(prof, query)
    local idx = Crafts.Index()
    if query ~= "" or prof == FAV then
        local ids = {}
        if query ~= "" then
            for _, h in ipairs(Crafts.Search(query)) do ids[h.id] = true end
        else
            for id in pairs(Crafts.Favs("recipes")) do if idx.recipes[id] then ids[id] = true end end
        end
        return groupedRows(ids)
    end
    local p = idx.profs[prof]
    local rows = {}
    if not p then return rows end
    for _, e in ipairs(sortedIds(p.recipes)) do
        if not state.slot or Page.SlotOf(e.id) == state.slot then addRecipe(rows, e.id) end
    end
    return rows
end

local function memberRecipes(prof, key)
    local p = Crafts.Index().profs[prof]
    local m = p and p.members[key]
    local rows = {}
    if not (m and m.ids) then return rows end
    local ids = {}
    for raw in m.ids:gmatch("%d+") do ids[tonumber(raw)] = true end
    local saved = state.onlineOnly
    state.onlineOnly = false
    for _, e in ipairs(sortedIds(ids)) do addRecipe(rows, e.id, "m:") end
    state.onlineOnly = saved
    return rows
end

---------------------------------------------------------------------------
-- Columns of the recipe tree
---------------------------------------------------------------------------
local function whisperMenu(row, anchor)
    local list = row.member and { row.member } or row.crafters or {}
    if #list == 0 then return end
    if #list == 1 then Crafts.Whisper(list[1], row.id); return end
    local items = {}
    for _, key in ipairs(list) do
        items[#items + 1] = { value = key, text = Crafts.ColoredMember(key, true) }
    end
    UI.OpenMenu(anchor, items, function(key) Crafts.Whisper(key, row.id) end, 220)
end

---------------------------------------------------------------------------
-- Hover "2 Online": who that is, a click on a name (or its bubble) whispers.
-- It stands beside the cell, so moving down the column goes on to the next recipe.
---------------------------------------------------------------------------
local HOVER_W, HOVER_ROW, HOVER_MAX = 230, 22, 14
local hover
local function hoverFrame()
    if hover then return hover end
    local h = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    UI.Round(h, 3)
    UI.Skin(h, "panel", "border")
    h:SetFrameStrata("TOOLTIP")
    h:SetClampedToScreen(true)
    h:EnableMouse(true)
    h:SetWidth(HOVER_W)
    h.title = UI.Text(h, 11, "textDim", "LEFT", nil, true)
    h.title:SetPoint("TOPLEFT", 10, -9)
    h.more = UI.Text(h, 11, "muted")
    h.rows = {}
    -- it stays while the mouse is on the cell or on the list
    ns.OnUpdate(h, "CraftsPage.lua:hover", function(self, elapsed)
        local on = self:IsMouseOver() or (self.cell and self.cell:IsVisible() and self.cell:IsMouseOver())
        self.out = on and 0 or (self.out or 0) + elapsed
        if self.out > 0.2 or not (self.cell and self.cell:IsVisible()) then self:Hide() end
    end)
    h:Hide()
    hover = h
    return h
end
local function hoverRow(h, i)
    local b = h.rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, h)
    b:SetHeight(HOVER_ROW)
    b:SetPoint("TOPLEFT", 1, -28 - (i - 1) * HOVER_ROW); b:SetPoint("TOPRIGHT", -1, -28 - (i - 1) * HOVER_ROW)
    b.hl = UI.Fill(b, "hover", "HIGHLIGHT"); b.hl:SetAllPoints()
    b.icon = UI.Icon(b, "message-circle", 13, "accent")
    b.icon:SetPoint("RIGHT", -10, 0)
    b.skill = UI.Text(b, 11, "muted", "RIGHT")
    b.skill:SetPoint("RIGHT", b.icon, "LEFT", -8, 0)
    b.name = UI.Text(b, 12, "text", "LEFT")
    b.name:SetPoint("LEFT", 9, 0); b.name:SetPoint("RIGHT", b.skill, "LEFT", -6, 0)
    b.name:SetWordWrap(false)
    b:SetScript("OnClick", function(self) h:Hide(); Crafts.Whisper(self.member, h.id) end)
    h.rows[i] = b
    return b
end
function Page.HoverCrafters(cell, id, onlineOnly)
    local h = hoverFrame()
    local list = {}
    for _, key in ipairs(Crafts.Crafters(id)) do if not onlineOnly or Crafts.Online(key) then list[#list + 1] = key end end
    h.cell, h.id, h.out = cell, id, 0
    h.title:SetText(onlineOnly and (#list > 0 and L.CRAFT_ONLINE_NOW or L.CRAFT_NOBODY_ONLINE) or L.CRAFT_ALL_CRAFTERS)
    local prof, n = Crafts.RecipeProf(id), math.min(#list, HOVER_MAX)
    for i = 1, n do
        local b = hoverRow(h, i)
        b.member = list[i]
        b.name:SetText(Crafts.ColoredMember(list[i], true))
        b.skill:SetText(prof and memberSkill(prof, list[i]):match("^[%d/]+") or "")
        b:Show()
    end
    for i = n + 1, #h.rows do h.rows[i]:Hide() end
    h.more:SetShown(#list > n)
    if #list > n then
        h.more:ClearAllPoints(); h.more:SetPoint("TOPLEFT", 10, -30 - n * HOVER_ROW)
        h.more:SetText(L.CRAFT_MORE:format(#list - n))
    end
    h:SetHeight(28 + n * HOVER_ROW + (#list > n and 20 or 0) + (n > 0 and 6 or 0))
    -- beside the cell: right, or left where the screen ends
    h:ClearAllPoints()
    local _, r = UI.ScreenBox(cell)
    if r and r + HOVER_W > UIParent:GetWidth() then h:SetPoint("TOPRIGHT", cell, "TOPLEFT", 0, 4)
    else h:SetPoint("TOPLEFT", cell, "TOPRIGHT", 0, 4) end
    h:Show()
    return h
end
-- the column "2 Online" for any list of recipes: idOf(row) = the recipe (nil: an empty cell)
function Page.OnlineColumn(idOf, title, optional)
    local function count(row)
        local id, n = idOf(row), 0
        if not id then return nil end
        for _, key in ipairs(Crafts.Crafters(id)) do if Crafts.Online(key) then n = n + 1 end end
        return n
    end
    return { key = "online", title = title, width = 74, align = "RIGHT", optional = optional,
        text = function(row)
            local n = count(row)
            return n and Theme.HexColor(n > 0 and "good" or "muted", L.CRAFT_N_ONLINE:format(n)) or ""
        end,
        sort = function(row) return count(row) or -1 end,
        onEnter = function(row, cell) local id = idOf(row); if id then Page.HoverCrafters(cell, id, true) end end,
        onClick = function(row, _, cell) local id = idOf(row); if id then whisperMenu({ id = id, crafters = Crafts.Crafters(id) }, cell) end end }
end

local function treeColumns(refresh, compact)
    return {
        { key = "fav", width = 26, align = "CENTER",
          text = function(row)
              if row.kind ~= "recipe" then return "" end
              local on = Crafts.IsFav("recipes", row.id)
              return glyph(on and "star-filled" or "star", on and "gold" or "borderDim", 13)
          end,
          onClick = function(row) if row.kind == "recipe" then Crafts.ToggleFav("recipes", row.id); refresh() end end,
          tip = function(row) if row.kind == "recipe" then return L.CRAFT_FAV_TIP end end },
        { key = "name", flex = true, minWidth = compact and 120 or 170,
          icon = function(row)
              if row.kind == "recipe" then return Crafts.Icon(row.id) end
              if row.kind == "reagent" then return Items.Icon(row.item) end
              if row.kind == "head" then local p = Crafts.ProfInfo(row.prof); return p and p.icon end
          end,
          text = function(row)
              if row.kind == "head" then return Theme.HexColor("gold", Crafts.ProfName(row.prof)) end
              if row.kind == "recipe" then
                  return Theme.HexColor("muted", row.open and "–  " or "+  ") .. Crafts.ColoredName(row.id)
              end
              if row.kind == "reagent" then
                  local info = Items.Info(row.item)
                  local have = ns.Call(GetItemCount, row.item, true) or 0
                  return ("     %s %s%s"):format(Theme.HexColor("text", row.qty .. "×"),
                      Items.LinkText(row.item),
                      have > 0 and Theme.HexColor("muted", "  (" .. L.CRAFT_HAVE:format(have) .. ")") or "")
              end
              if row.kind == "crafter" then
                  return "     " .. Crafts.ColoredMember(row.member, true) .. "   " .. Theme.HexColor("textDim", memberSkill(row.prof, row.member))
              end
              if row.kind == "note" then return "     " .. Theme.HexColor("muted", row.text) end
              return ""
          end },
        -- how many can make it: hover shows them with a whisper button each
        Page.OnlineColumn(function(row) return row.kind == "recipe" and row.id or nil end),
        { key = "chars", width = 92, align = "RIGHT", optional = 2,
          text = function(row)
              if row.kind ~= "recipe" or compact then return "" end
              local n = #row.crafters
              return Theme.HexColor("textDim", (n == 1 and L.CRAFT_N_CHAR or L.CRAFT_N_CHARS):format(n))
          end,
          onEnter = function(row, cell) if row.kind == "recipe" and not compact then Page.HoverCrafters(cell, row.id, false) end end,
          onClick = function(row, _, cell) if row.kind == "recipe" then whisperMenu(row, cell) end end },
        { key = "cost", width = 96, align = "RIGHT",
          text = function(row)
              if not view().cost then return "" end
              local P = ns.Professions
              if row.kind == "recipe" then
                  local meta = Crafts.Meta(row.id)
                  if not meta or not meta.r then return "" end
                  local total, missing = P.ReagentCost(meta.r)
                  if total == 0 and missing > 0 then return Theme.HexColor("muted", "?") end
                  return (missing > 0 and Theme.HexColor("muted", "~") or "") .. P.Money(total)
              elseif row.kind == "reagent" then
                  local price = P.Price(row.item)
                  return price and Theme.HexColor("muted", P.Money(price * row.qty)) or Theme.HexColor("muted", "?")
              end
              return ""
          end,
          tip = function(row)
              if row.kind ~= "recipe" then return end
              local meta = Crafts.Meta(row.id)
              local P = ns.Professions
              local lines = {}
              for item, qty in pairs(meta and meta.r or {}) do
                  local info = Items.Info(item)
                  local price = P.Price(item)
                  lines[#lines + 1] = ("%dx %s: %s"):format(qty, Items.NameText(item), price and P.Money(price * qty) or "?")
              end
              local out = meta and meta.o and P.Price(meta.o)
              if out then lines[#lines + 1] = L.CRAFT_VALUE:format(P.Money(out * (meta.y or 1))) end
              local _, _, src = P.Price(next(meta and meta.r or {}) or 0)
              if src then lines[#lines + 1] = L.CRAFT_PRICE_FROM:format(L["PRICE_SRC_" .. src] or src) end
              return L.CRAFT_COST, lines
          end,
          onClick = function(row, button) if Page.click then Page.click(row, button) end end },
        -- shopping list for the Auction House: click = one more craft, right click = one less
        { key = "shop", width = 34, align = "CENTER",
          text = function(row)
              if row.kind ~= "recipe" then return "" end
              local n = ns.Shopping.InCart(row.id)
              if n > 0 then return glyph("shopping-cart", "accent", 13) .. Theme.HexColor("accent", n) end
              return glyph("shopping-cart", ns.Shopping.Reagents(row.id) and "textDim" or "borderDim", 13)
          end,
          onClick = function(row, button) if row.kind == "recipe" then ns.Shopping.CartClick(row.id, button) end end,
          tip = function(row) if row.kind == "recipe" then return ns.Shopping.CartTip(row.id) end end },
        { key = "whisper", width = 30, align = "CENTER",
          text = function(row)
              if row.kind == "recipe" or row.kind == "crafter" then return glyph("message-circle", "textDim", 13) end
              return ""
          end,
          onClick = function(row, _, cell) if row.kind == "recipe" or row.kind == "crafter" then whisperMenu(row, cell) end end,
          tip = function(row)
              if row.kind == "recipe" then return L.CRAFT_WHISPER, { L.CRAFT_WHISPER_TIP } end
              if row.kind == "crafter" then return L.CRAFT_WHISPER end
          end },
        { key = "post", width = 30, align = "CENTER",
          text = function(row) return row.kind == "recipe" and glyph("megaphone", "textDim", 13) or "" end,
          onClick = function(row) if row.kind == "recipe" then Crafts.PostToGuild(row.id) end end,
          tip = function(row) if row.kind == "recipe" then return L.CRAFT_POST, { L.CRAFT_POST_TIP } end end },
    }
end

local function recipeTooltip(frame, row)
    ns.TipOwner(frame, "ANCHOR_RIGHT")
    if row.kind == "reagent" then
        GameTooltip:SetHyperlink("item:" .. row.item)
    elseif row.kind == "recipe" then
        local meta = Crafts.Meta(row.id)
        local ok = meta and meta.o and pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. meta.o)
        if not ok and not pcall(GameTooltip.SetHyperlink, GameTooltip, "spell:" .. row.id) then
            GameTooltip:SetText(Crafts.Name(row.id))
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.CRAFT_ROW_TIP, 0.6, 0.6, 0.6, true)
    elseif row.kind == "crafter" then
        GameTooltip:SetText((Crafts.DisplayName(row.member)))
        GameTooltip:AddLine(L.CRAFT_CLICK_WHISPER, 0.6, 0.6, 0.6)
    else
        GameTooltip:Hide()
        return
    end
    GameTooltip:Show()
end

local function treeClick(refresh)
    return function(row, button, frame)
        if row.kind == "recipe" then
            if IsShiftKeyDown and IsShiftKeyDown() then Crafts.InsertLink(row.id); return end
            if button == "RightButton" then
                -- the list opens right below "Online", not at the row's left edge
                local anchor = frame and frame.cells and frame.cells[3] or frame
                whisperMenu(row, anchor)
                return
            end
            state.expanded[row.key] = not isOpen(row.key)
            refresh()
        elseif row.kind == "crafter" then
            Crafts.Whisper(row.member, row.id)
        elseif row.kind == "reagent" and IsShiftKeyDown and IsShiftKeyDown() then
            local info = Items.Info(row.item)
            if info and info.link and ChatEdit_InsertLink then ChatEdit_InsertLink(info.link) end
        end
    end
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function Page.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    local refresh = function() f.Refresh() end
    Page.click = function(row, button) treeClick(refresh)(row, button) end

    -- top bar
    -- the search sits in the page header (Professions page); /lg craft fills it
    Page.Search = function(text)
        state.mode = "recipes"
        if ns.Window.SetPageSearch and ns.Window.IsShown("professions") then
            ns.Window.SetPageSearch(text or "")
        else
            f.Filter(text)
        end
    end
    -- left: guild title and the professions, grouped like the game does
    local side = CreateFrame("Frame", nil, f)
    side:SetPoint("TOPLEFT")
    side:SetPoint("BOTTOMLEFT")
    side:SetWidth(240)
    local kickerLine = UI.Fill(side, "bronzeDim", "ARTWORK")
    kickerLine:SetSize(22, 1)
    kickerLine:SetPoint("TOPLEFT", 2, -10)
    local kicker = UI.Text(side, 11, "muted", "LEFT", nil, true)
    kicker:SetPoint("LEFT", kickerLine, "RIGHT", 8, 0)
    kicker:SetText(ns.Upper(L.PAGE_PROFESSIONS))
    local guildTitle = UI.Text(side, 26, "text", "LEFT", nil, true)
    -- (top corners only: a "RIGHT" point pulled the title down to the middle of the column)
    guildTitle:SetPoint("TOPLEFT", 0, -22)
    guildTitle:SetPoint("TOPRIGHT", side, "TOPRIGHT", -4, -22)
    guildTitle:SetHeight(32)
    guildTitle:SetWordWrap(false)
    local stats = UI.Text(side, 11, "muted", "LEFT")
    stats:SetPoint("TOPLEFT", guildTitle, "BOTTOMLEFT", 0, -4)
    stats:SetPoint("TOPRIGHT", guildTitle, "BOTTOMRIGHT", 0, -4)
    stats:SetWordWrap(false)

    local profList = UI.List(side, {
        noHeader = true, rowHeight = 30,
        columns = {
            { key = "name", flex = true, icon = function(r) return r.icon end, iconSize = 22, noHighlight = true,
              text = function(r)
                  if r.section then return Theme.HexColor("muted", ns.Upper(r.name)) end
                  return r.key == FAV and Theme.HexColor("gold", r.name) or Theme.HexColor("text", r.name)
              end },
            { key = "count", width = 40, align = "RIGHT", noHighlight = true,
              text = function(r) return r.section and "" or Theme.HexColor("textDim", r.countText or "") end },
        },
        onClick = function(row) if row.section then return end state.prof = row.key; state.member = nil; state.slot = nil; f.Refresh() end,
        isSelected = function(row) return not row.section and row.key == state.prof end,
        onEnter = function(frame, row)
            if row.tip then UI.Tooltip(frame, row.name, { row.tip }) end
        end,
    })
    profList:SetPoint("TOPLEFT", 0, -78)
    profList:SetPoint("BOTTOMRIGHT")
    profList:SetEmptyText(L.NO_PROFESSIONS)

    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", side, "TOPRIGHT", 16, 0)
    right:SetPoint("BOTTOMRIGHT")

    -- header: profession icon, name and recipe count; Characters / Recipes on the right
    local head = CreateFrame("Frame", nil, right)
    head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
    head:SetHeight(44)
    local headIcon = head:CreateTexture(nil, "ARTWORK")
    headIcon:SetSize(32, 32)
    headIcon:SetPoint("LEFT", 2, 0)
    ns.Theme.Crop(headIcon)
    local title = UI.Text(head, 22, "text", "LEFT", nil, true)
    title:SetPoint("LEFT", headIcon, "RIGHT", 12, 0)
    title:SetWordWrap(false)
    local sub = UI.Text(head, 12, "muted", "LEFT")
    sub:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 12, 2)
    sub:SetWordWrap(false)
    local mode = UI.SubTabs(head, { { key = "members", title = L.CRAFT_CHARACTERS }, { key = "recipes", title = L.RECIPES } },
        function(key) if state.mode ~= key then state.mode = key; f.Refresh() end end)
    local tabsW = 0
    for _, b in ipairs(mode.buttons) do tabsW = tabsW + b:GetWidth() + 6 end
    mode:SetWidth(tabsW)
    mode:SetPoint("RIGHT", head, "RIGHT", 0, 0)
    local headLine = UI.Divider(right)
    headLine:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    headLine:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)

    -- toolbar: online only, what the rows show, expand all
    local viewBar = CreateFrame("Frame", nil, right)
    viewBar:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
    viewBar:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -8)
    viewBar:SetHeight(22)
    local onlineCheck = UI.Check(viewBar, L.CRAFT_ONLINE_ONLY, function() return state.onlineOnly end,
        function(v) state.onlineOnly = v; f.Refresh() end, L.CRAFT_ONLINE_ONLY_TIP)
    onlineCheck:SetPoint("LEFT", 2, 0)
    local showLabel = UI.Text(viewBar, 11, "muted")
    showLabel:SetPoint("LEFT", onlineCheck, "RIGHT", 22, 0)
    showLabel:SetText(L.CRAFT_SHOW)
    local checks = {}
    local prev = showLabel
    for _, def in ipairs({ { "mats", L.CRAFT_SHOW_MATS }, { "crafters", L.CRAFT_SHOW_CRAFTERS }, { "cost", L.CRAFT_SHOW_COST } }) do
        local c = UI.Check(viewBar, def[2], function() return view()[def[1]] end,
            function(v) view()[def[1]] = v; f.Refresh() end)
        c:SetPoint("LEFT", prev, "RIGHT", 14, 0)
        prev = c
        checks[#checks + 1] = c
    end
    local expandAll = UI.Button(viewBar, "", 130, 22, function()
        state.expandAll = not state.expandAll
        wipe(state.expanded)
        f.Refresh()
    end)
    expandAll:SetPoint("RIGHT", viewBar, "RIGHT", 0, 0)
    -- narrow: first the "Show:" label goes, then "Expand all" becomes a small icon button
    local function fitViewBar()
        local w = viewBar:GetWidth() or 0
        if w <= 0 then return end
        local used = (onlineCheck:GetWidth() or 0) + 2
        for _, c in ipairs(checks) do used = used + 14 + (c:GetWidth() or 0) end
        local labelW = 22 + (showLabel:GetStringWidth() or 40)
        local full = used + labelW + 12 + 130
        local small = used + 12 + 30
        showLabel:SetShown(w >= full or w >= used + labelW + 12 + 30)
        checks[1]:ClearAllPoints()
        if showLabel:IsShown() then checks[1]:SetPoint("LEFT", showLabel, "RIGHT", 14, 0)
        else checks[1]:SetPoint("LEFT", onlineCheck, "RIGHT", 22, 0) end
        expandAll.compact = w < full and true or nil
        expandAll:SetWidth(expandAll.compact and 30 or 130)
        local label = state.expandAll and L.CRAFT_COLLAPSE_ALL or L.CRAFT_EXPAND_ALL
        if expandAll.compact then
            expandAll:SetText("")
            if not expandAll.icon then expandAll.icon = UI.Icon(expandAll, "chevron-down", 14, "textDim"); expandAll.icon:SetPoint("CENTER") end
            expandAll.icon:Show()
            expandAll.tipTitle, expandAll.tip = label, { L.CRAFT_EXPAND_TIP }
        else
            if expandAll.icon then expandAll.icon:Hide() end
            expandAll:SetText(label)
            expandAll.tipTitle, expandAll.tip = nil, nil
        end
        -- still too tight: the button gives way (rows open one by one with a click)
        expandAll:SetShown(w >= small)
    end
    viewBar:HookScript("OnSizeChanged", fitViewBar)
    f.FitViewBar = fitViewBar

    -- slot bar: the slots of this profession's recipes as chips (All, Neck, Chest …)
    local slotBar = CreateFrame("Frame", nil, right)
    slotBar:SetPoint("TOPLEFT", viewBar, "BOTTOMLEFT", 0, -8)
    slotBar:SetPoint("TOPRIGHT", viewBar, "BOTTOMRIGHT", 0, -8)
    slotBar:SetHeight(24)
    slotBar:Hide()
    slotBar.chips = {}
    local CHIP_H, CHIP_GAP = 24, 6
    local function paintChip(c)
        local on = c.key == (state.slot or "all")
        c:SetBackdropColor(Theme.Color(on and "selected" or "input"))
        c:SetBackdropBorderColor(Theme.Color(on and "accent" or (c.hovered and "accentDim" or "borderDim")))
        c.label:SetTextColor(Theme.Color(on and "text" or "textDim"))
    end
    local function chip(i)
        local c = slotBar.chips[i]
        if c then return c end
        c = CreateFrame("Button", nil, slotBar, "BackdropTemplate")
        UI.Skin(c, "input", "borderDim")
        c:SetHeight(CHIP_H)
        c.label = UI.Text(c, 11, "textDim", "LEFT", nil, true)
        c.label:SetPoint("LEFT", 10, 0)
        c.count = UI.Text(c, 10, "muted", "LEFT")
        c.count:SetPoint("LEFT", c.label, "RIGHT", 5, 0)
        c:SetScript("OnClick", function(self)
            state.slot = self.key ~= "all" and self.key or nil
            f.Refresh()
        end)
        c:SetScript("OnEnter", function(self) self.hovered = true; paintChip(self) end)
        c:SetScript("OnLeave", function(self) self.hovered = nil; paintChip(self) end)
        slotBar.chips[i] = c
        return c
    end
    -- the chips flow into a second line when the row is full
    local function layoutSlots()
        local w = slotBar:GetWidth() or 0
        if w <= 0 then return end
        local x, y = 0, 0
        for _, c in ipairs(slotBar.chips) do
            if c:IsShown() then
                local cw = c:GetWidth()
                if x > 0 and x + cw > w then x = 0; y = y + CHIP_H + CHIP_GAP end
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", x, -y)
                x = x + cw + CHIP_GAP
            end
        end
        slotBar:SetHeight(y + CHIP_H)
    end
    slotBar:SetScript("OnSizeChanged", layoutSlots)
    -- the slots of a profession with their number of recipes; shown with two or more
    local function fillSlots(prof)
        local idx = Crafts.Index()
        local p = idx.profs[prof]
        local counts, total = {}, 0
        if p and state.mode == "recipes" and state.search == "" and prof ~= FAV then
            for id in pairs(p.recipes) do
                local s = Page.SlotOf(id)
                if s then counts[s] = (counts[s] or 0) + 1 end
                total = total + 1
            end
        end
        local list = {}
        for _, s in ipairs(SLOTS) do if counts[s.key] then list[#list + 1] = s.key end end
        if state.slot and not counts[state.slot] then state.slot = nil end
        local show = #list >= 2
        slotBar:SetShown(show)
        if not show then for _, c in ipairs(slotBar.chips) do c:Hide() end; return end
        local defs = { { "all", L.CRAFT_SLOT_ALL, total } }
        for _, k in ipairs(list) do defs[#defs + 1] = { k, Page.SlotName(k), counts[k] } end
        for i, d in ipairs(defs) do
            local c = chip(i)
            c.key = d[1]
            c.label:SetText(d[2])
            c.count:SetText(tostring(d[3]))
            c:SetWidth(10 + (c.label:GetStringWidth() or 40) + 5 + (c.count:GetStringWidth() or 12) + 10)
            paintChip(c)
            c:Show()
        end
        for i = #defs + 1, #slotBar.chips do slotBar.chips[i]:Hide() end
        layoutSlots()
    end
    f.FillSlots = fillSlots

    local body = CreateFrame("Frame", nil, right)
    local function placeBody()
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT", slotBar:IsShown() and slotBar or viewBar, "BOTTOMLEFT", 0, -8)
        body:SetPoint("BOTTOMRIGHT")
    end
    placeBody()
    slotBar:HookScript("OnShow", placeBody)
    slotBar:HookScript("OnHide", placeBody)
    f.PlaceBody = placeBody

    -- recipes mode
    local recipes = CreateFrame("Frame", nil, body)
    recipes:SetAllPoints()
    local tree = UI.List(recipes, {
        noHeader = true, rowHeight = 30, columns = treeColumns(refresh), keepEmptyText = true,
        onClick = treeClick(refresh), onEnter = recipeTooltip,
    })
    tree:SetPoint("TOPLEFT")
    tree:SetPoint("BOTTOMRIGHT")

    -- members mode
    local members = CreateFrame("Frame", nil, body)
    members:SetAllPoints()
    local memberList = UI.List(members, {
        noHeader = true, rowHeight = 26,
        columns = {
            { key = "fav", width = 24, align = "CENTER",
              text = function(r)
                  local on = Crafts.IsFav("members", r.member)
                  return glyph(on and "star-filled" or "star", on and "gold" or "borderDim", 12)
              end,
              onClick = function(r) Crafts.ToggleFav("members", r.member); f.Refresh() end,
              tip = function() return L.CRAFT_FAV_MEMBER_TIP end },
            { key = "name", flex = true, text = function(r) return Crafts.ColoredMember(r.member, true) end },
            { key = "skill", width = 92, align = "RIGHT", text = function(r) return r.skillText end },
        },
        onClick = function(r, button)
            if button == "RightButton" then Crafts.Whisper(r.member); return end
            state.member = r.key; f.Refresh()
        end,
        isSelected = function(r) return r.key == state.member end,
        onEnter = function(frame, r)
            local lines = {}
            if r.spec then lines[#lines + 1] = r.spec end
            lines[#lines + 1] = L.CRAFT_MEMBER_TIP
            UI.Tooltip(frame, Crafts.DisplayName(r.member), lines)
        end,
    })
    memberList:SetPoint("TOPLEFT")
    memberList:SetPoint("BOTTOMLEFT")
    memberList:SetWidth(250)
    local detail = CreateFrame("Frame", nil, members)
    detail:SetPoint("TOPLEFT", memberList, "TOPRIGHT", 14, 0)
    detail:SetPoint("BOTTOMRIGHT")
    local dTitle = UI.Text(detail, 15, "gold")
    dTitle:SetPoint("TOPLEFT", 4, -4)
    dTitle:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -4, -4)
    local dSub = UI.Text(detail, 11, "muted")
    dSub:SetPoint("TOPLEFT", dTitle, "BOTTOMLEFT", 0, -4)
    dSub:SetPoint("TOPRIGHT", dTitle, "BOTTOMRIGHT", 0, -4)
    local dTree = UI.List(detail, {
        noHeader = true, rowHeight = 24, columns = treeColumns(refresh, true),
        onClick = treeClick(refresh), onEnter = recipeTooltip,
    })
    dTree:SetPoint("TOPLEFT", 0, -46)
    dTree:SetPoint("BOTTOMRIGHT")
    local dEmpty = UI.Text(detail, 12, "muted", "CENTER")
    dEmpty:SetPoint("TOP", 0, -60)
    dEmpty:SetWidth(320)
    dEmpty:SetWordWrap(true)

    -- page search: hits per profession (recipe names; in "Members" the crafter names)
    local function hitsByProf(idx)
        local out, q = {}, state.search
        if q == "" then return out end
        if state.mode == "members" then
            for prof, p in pairs(idx.profs) do
                local n = 0
                for key in pairs(p.members) do if ns.SearchAny(Crafts.DisplayName(key), q) then n = n + 1 end end
                out[prof] = n
            end
            return out
        end
        for _, h in ipairs(Crafts.Search(q)) do
            for prof, p in pairs(idx.profs) do
                if p.recipes[h.id] then out[prof] = (out[prof] or 0) + 1 end
            end
        end
        return out
    end
    f.hitsByProf = hitsByProf

    local SECTIONS = { { key = "craft", name = L.CRAFT_SEC_CRAFTING }, { key = "gather", name = L.CRAFT_SEC_GATHERING },
        { key = "second", name = L.CRAFT_SEC_SECONDARY } }
    local SECONDARY = { cooking = true, firstaid = true, fishing = true }
    local function profRows(idx)
        local rows = {}
        local favCount = 0
        for _ in pairs(Crafts.Favs("recipes")) do favCount = favCount + 1 end
        local favMembers = 0
        for _ in pairs(Crafts.Favs("members")) do favMembers = favMembers + 1 end
        rows[1] = { key = FAV, name = L.CRAFT_FAVORITES, icon = Theme.Icon("star-filled", 22),
            countText = tostring(state.mode == "members" and favMembers or favCount), order = 0, tip = L.CRAFT_FAV_LIST_TIP }
        local groups = { craft = {}, gather = {}, second = {} }
        for key, p in pairs(idx.profs) do
            local info = Crafts.ProfInfo(key)
            local group = SECONDARY[key] and "second" or (info and info.gather and "gather") or "craft"
            local list = groups[group]
            list[#list + 1] = { key = key, name = Crafts.ProfName(key), icon = info and info.icon or 134400,
                order = info and info.order or 50,
                countText = state.mode == "members" and tostring(p.count) or (p.recipeCount > 0 and tostring(p.recipeCount) or tostring(p.count)),
                tip = L.CRAFT_PROF_TIP:format(p.count, p.recipeCount) }
        end
        for _, sec in ipairs(SECTIONS) do
            local list = groups[sec.key]
            if #list > 0 then
                table.sort(list, function(a, b) return a.order < b.order end)
                rows[#rows + 1] = { key = "sec:" .. sec.key, name = sec.name, section = true }
                for _, r in ipairs(list) do rows[#rows + 1] = r end
            end
        end
        return rows
    end

    local function refreshRecipes(idx)
        fillSlots(state.prof)
        placeBody()
        -- a search lists the hits of every profession, grouped by profession (as before 1.0.58)
        local rows = recipeRowsFor(state.prof, state.search)
        tree:SetRows(rows)
        local count = 0
        for _, r in ipairs(rows) do if r.kind == "recipe" then count = count + 1 end end
        f.SetHead(count)
        if state.search ~= "" then tree:SetEmptyText(L.CRAFT_NOTHING_FOUND:format(ns.Admin.CraftPrefix()))
        elseif state.prof == FAV then tree:SetEmptyText(L.CRAFT_NO_FAVS)
        elseif Crafts.ProfInfo(state.prof) and Crafts.ProfInfo(state.prof).gather then tree:SetEmptyText(L.CRAFT_GATHER_ONLY)
        else tree:SetEmptyText(L.CRAFT_NO_RECIPES_PROF) end
    end

    local function refreshMembers(idx)
        slotBar:Hide(); placeBody()
        local rows = {}
        local favs = Crafts.Favs("members")
        local function add(prof, key, m)
            if state.onlineOnly and not Crafts.Online(key) then return end
            if state.search ~= "" and not matches(Crafts.DisplayName(key), state.search) then return end
            local skill = m.m and ("%d/%d"):format(m.s or 0, m.m) or tostring(m.s or "?")
            rows[#rows + 1] = { key = prof .. "|" .. key, prof = prof, member = key, skill = m.s or 0, spec = m.x,
                skillText = Theme.HexColor("textDim", skill), sortName = Crafts.DisplayName(key):lower() }
        end
        for prof, p in pairs(idx.profs) do
            if state.search ~= "" or state.prof == FAV or prof == state.prof then
                for key, m in pairs(p.members) do
                    if state.prof ~= FAV or favs[key] then add(prof, key, m) end
                end
            end
        end
        local multi = state.search ~= "" or state.prof == FAV
        for _, r in ipairs(rows) do
            if multi then r.skillText = Theme.HexColor("muted", Crafts.ProfName(r.prof):sub(1, 10) .. " ") .. r.skillText end
        end
        table.sort(rows, function(a, b)
            local oa, ob = Crafts.Online(a.member) and 1 or 0, Crafts.Online(b.member) and 1 or 0
            if a.skill ~= b.skill and not multi then return a.skill > b.skill end
            if oa ~= ob then return oa > ob end
            if a.sortName ~= b.sortName then return a.sortName < b.sortName end
            return a.prof < b.prof
        end)
        memberList:SetRows(rows)
        memberList:SetEmptyText(state.prof == FAV and L.CRAFT_NO_FAV_MEMBERS or L.CRAFT_NO_MEMBERS)
        local sel
        for _, r in ipairs(rows) do if r.key == state.member then sel = r end end
        if not sel then sel = rows[1]; state.member = sel and sel.key end
        dTree:SetShown(sel ~= nil)
        dTitle:SetShown(sel ~= nil)
        dSub:SetShown(sel ~= nil)
        if not sel then dEmpty:SetText(L.CRAFT_PICK_MEMBER); dEmpty:Show(); return end
        local p = idx.profs[sel.prof]
        local m = p.members[sel.member]
        dTitle:SetText(("%s  %s  %s"):format(Crafts.ColoredMember(sel.member), Theme.HexColor("muted", "—"),
            Theme.HexColor("gold", Crafts.ProfName(sel.prof) .. " " .. (m.m and ("%d/%d"):format(m.s or 0, m.m) or tostring(m.s or "")))))
        local parts = {}
        if m.x then parts[#parts + 1] = Theme.HexColor("text", m.x) end
        parts[#parts + 1] = m.t and L.CRAFT_SCANNED:format(ns.Ago(m.t)) or L.CRAFT_NOT_SCANNED
        parts[#parts + 1] = Crafts.Online(sel.member) and Theme.HexColor("good", L.CRAFT_ONLINE) or Theme.HexColor("muted", L.CRAFT_OFFLINE)
        dSub:SetText(table.concat(parts, "  ·  "))
        local recipeRows = memberRecipes(sel.prof, sel.member)
        dTree:SetRows(recipeRows)
        local info = Crafts.ProfInfo(sel.prof)
        dEmpty:SetText(info and info.gather and L.CRAFT_GATHER_ONLY or L.CRAFT_MEMBER_NO_RECIPES)
        dEmpty:SetShown(#recipeRows == 0)
    end

    -- header: icon, name and count of what the list shows
    function f.SetHead(count)
        local info = state.prof ~= FAV and Crafts.ProfInfo(state.prof) or nil
        if state.search ~= "" then
            headIcon:SetTexture(Theme.Icon("search", 32)); headIcon:SetTexCoord(0, 1, 0, 1)
            title:SetText(ns.Upper(L.CRAFT_SEARCH_TITLE:format(state.search)))
        elseif state.prof == FAV then
            headIcon:SetTexture(Theme.Icon("star-filled", 32)); headIcon:SetTexCoord(0, 1, 0, 1)
            title:SetText(ns.Upper(L.CRAFT_FAVORITES))
        else
            headIcon:SetTexture(info and info.icon or 134400); ns.Theme.Crop(headIcon)
            title:SetText(ns.Upper(Crafts.ProfName(state.prof)))
        end
        if count then
            sub:SetText(L.CRAFT_COUNT_HEAD:format(count))
        else
            local p = Crafts.Index().profs[state.prof]
            sub:SetText(p and L.CRAFT_N_CHARS:format(p.count) or "")
        end
    end

    function f.Refresh()
        for _, c in ipairs(checks) do c:Refresh() end
        expandAll:SetText(state.expandAll and L.CRAFT_COLLAPSE_ALL or L.CRAFT_EXPAND_ALL)
        fitViewBar()
        local idx = Crafts.Index()
        if not state.prof or (state.prof ~= FAV and not idx.profs[state.prof]) then
            local best, order
            for key in pairs(idx.profs) do
                local info = Crafts.ProfInfo(key)
                local o = info and (info.order + (info.gather and 100 or 0)) or 50
                if not order or o < order then best, order = key, o end
            end
            state.prof = best or FAV
        end
        profList:SetRows(profRows(idx))
        -- tab look without firing onSelect again
        mode.current = state.mode
        for _, b in ipairs(mode.buttons) do
            local on = b.key == state.mode
            b.line:SetShown(on)
            b.text:SetTextColor(Theme.Color(on and "text" or "muted"))
        end
        onlineCheck:Refresh()
        guildTitle:SetText(ns.Upper((ns.Call(GetGuildInfo, "player")) or L.PAGE_PROFESSIONS))
        recipes:SetShown(state.mode == "recipes")
        members:SetShown(state.mode == "members")
        if state.mode == "recipes" then refreshRecipes(idx) else refreshMembers(idx); f.SetHead() end
        local crafters, total, on = 0, 0, 0
        local seen = {}
        for _, p in pairs(idx.profs) do
            for key, m in pairs(p.members) do
                if m.ids and not seen[key] then seen[key] = true; crafters = crafters + 1; if Crafts.Online(key) then on = on + 1 end end
            end
        end
        for _ in pairs(idx.recipes) do total = total + 1 end
        stats:SetText(L.CRAFT_STATS:format(total, crafters, on))
    end
    -- the page search: recipes (or members) of all professions that match, grouped by profession
    function f.Filter(text)
        state.search = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        f.Refresh()
        if state.search == "" then return 0 end
        if state.mode == "members" then return #memberList.rows end
        local n = 0
        for _, r in ipairs(tree.rows) do if r.kind == "recipe" then n = n + 1 end end
        return n
    end
    return f
end

ns.On("LG_CRAFTS", function() ns.Debounce("crafts-page", 0.5, function() ns.Window.Refresh("professions") end) end)
