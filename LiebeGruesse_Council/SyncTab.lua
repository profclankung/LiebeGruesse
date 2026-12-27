-- Loot council page: the Sync tab. Everything that is shared, in one place – what
-- this client has, and one click to send it, ask for it, or pass it on as text.
--   Setup:   guild-wide (officers and the council send it), or as text
--   History: send to the guild, fetch what is missing, export
--   All settings of the addon as one text (cooldowns, look, general, council)
local _, ns = ...
local UI, Theme, L, Names, Council = ns.UI, ns.Theme, ns.L, ns.Names, ns.Council

ns.CouncilTabs = ns.CouncilTabs or {}

local function when(t)
    if not t or t <= 0 then return L.LCY_NEVER end
    return date("%d.%m.%Y %H:%M", t)
end

local function who(key)
    if not key or key == "" then return "?" end
    local g = ns.Guild.Find(key)
    return g and ns.ColorName(g.name or key, g.class) or Names.Display(key)
end

-- the history of this client: count, newest award
local function historyState()
    local n, newest = 0, 0
    for _, r in ipairs(ns.Database.Guild().lootHistory or {}) do
        if not r.test then n = n + 1; newest = math.max(newest, r.t or 0) end
    end
    return n, newest
end

-- the guild's history: ask for everything newer than ours (one member answers)
function Council.RequestHistory()
    if not IsInGuild() then ns.Print(L.LCY_NO_GUILD); return false end
    local _, newest = historyState()
    ns.Comm.Expect("lc-history-sync", 180, { since = newest })
    ns.Comm.Send("HQ", { since = newest, et = Council.LastEdit() }, "GUILD", { priority = "normal" })
    ns.Print(L.LCY_HISTORY_ASKED)
    return true
end

function ns.CouncilTabs.Sync(holder)
    local pane = UI.FormPane(holder)
    local form = pane.form
    local canEdit = function() return ns.Admin and ns.Admin.CanEditLC() end
    local LOCK = { locked = function() return not canEdit() end, lockTip = L.ADM_LC_ONLY }

    -- 1 the setup: answers, council, rules – the same for the whole guild
    local setup = form:Section(L.LCY_SETUP, { open = true, summary = function()
        local cfg = Council.Config()
        return (cfg.t or 0) > 0 and L.LCY_SETUP_SUM:format(when(cfg.t), Names.Display(cfg.by or "?")) or L.LCY_SETUP_NONE
    end })
    local _, setupState = setup:Note("", { height = 40, unlocked = true })
    setup:Buttons({
        { L.LCY_SEND_GUILD, function() Council.ShareConfig() end, width = 170, icon = "users", tip = L.LCY_SEND_GUILD_TIP },
    }, LOCK)
    setup:Buttons({
        { L.LCY_ASK_GUILD, function()
            if ns.Admin and ns.Admin.Query(true) then ns.Print(L.LCY_SETUP_ASKED) else ns.Print(L.LCY_NO_GUILD) end
        end, width = 200, icon = "rotate-ccw", tip = L.LCY_ASK_GUILD_TIP },
        { L.LCY_COPY, function() ns.Share.ShowExport({ "council" }) end, width = 140, icon = "share-2", tip = L.LCY_COPY_TIP },
        { L.LCY_PASTE, function() ns.Share.ShowImport() end, width = 140, icon = "copy", tip = L.LCY_PASTE_TIP },
    }, { col = 0, unlocked = true })

    -- 2 the loot history
    local hist = form:Section(L.LCY_HISTORY, { open = true, summary = function()
        local n, newest = historyState()
        return n > 0 and L.LCY_HISTORY_SUM:format(n, when(newest)) or L.LCY_HISTORY_EMPTY
    end })
    local _, histState = hist:Note("", { height = 40, unlocked = true })
    local days = 30
    hist:Buttons({
        { L.LCY_HISTORY_SEND, function()
            local n = Council.ShareHistory(days)
            if n == 0 and not IsInGuild() then ns.Print(L.LCY_NO_GUILD) end
            pane.Refresh()
        end, width = 230, icon = "arrow-up-right", tip = L.LCY_HISTORY_SEND_TIP },
        { L.LCY_HISTORY_FETCH, function() Council.RequestHistory() end, width = 210, icon = "arrow-down-left", tip = L.LCY_HISTORY_FETCH_TIP },
        { L.LC_EXPORT, function()
            local entries = { { title = L.LC_EXPORT .. " – " .. L.PERIOD_MONTH } }
            for _, f in ipairs(Council.EXPORT_FORMATS) do
                entries[#entries + 1] = { text = L["LC_FMT_" .. f] or f:upper(), func = function()
                    local text, n = Council.HistoryExport(f, days)
                    ns.Share.ShowText(L.LC_EXPORT_TITLE:format(n), L.LC_EXPORT_HINT, text)
                end }
            end
            UI.ContextMenu(entries)
        end, width = 120, icon = "scroll-text", tip = L.LCS_EXPORT_TIP },
    }, { col = 0, unlocked = true })

    -- 3 every setting of the addon as one text (to pass on to another officer)
    local all = form:Section(L.LCY_ALL, { open = true, summary = function() return L.LCY_ALL_SUM end })
    all:Note(L.LCY_ALL_NOTE, { height = 36, unlocked = true })
    all:Buttons({
        { L.LCY_ALL_COPY, function() ns.Share.ShowExport() end, width = 200, icon = "share-2" },
        { L.LCY_PASTE, function() ns.Share.ShowImport() end, width = 140, icon = "copy" },
    }, { col = 0, unlocked = true })

    local refresh = pane.Refresh
    function pane.Refresh()
        local cfg = Council.Config()
        local mine = canEdit()
        setupState.text:SetText(((cfg.t or 0) > 0 and L.LCY_SETUP_STATE:format(who(cfg.by), when(cfg.t)) or L.LCY_SETUP_NONE)
            .. "\n" .. Theme.HexColor(mine and "good" or "muted", mine and L.LCY_YOU_SEND or L.LCY_YOU_GET))
        local n, newest = historyState()
        histState.text:SetText((n > 0 and L.LCY_HISTORY_STATE:format(n, when(newest)) or L.LCY_HISTORY_EMPTY) .. "\n" .. Theme.HexColor("muted", L.LCY_HISTORY_AUTO))
        refresh()
    end
    ns.On("LG_COUNCIL", function() if pane:IsShown() then ns.Debounce("lc-sync-tab", 0.3, pane.Refresh) end end)
    form:Layout()
    return pane
end
