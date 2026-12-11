-- A small question popup (solid, on top): a title, a line, a main button and Cancel.
-- Used for "Switch off & reload" on the Modules page and in the setup.
local _, ns = ...
local UI = ns.UI

local dialog
local HEAD_H = 44

local function create()
    local L = ns.L
    dialog = UI.Panel(UIParent, "bg", "border")
    dialog:SetSize(420, 150)
    -- the head (title and close button) above the window's steel line
    dialog.lgTitleH = HEAD_H
    dialog:SetPoint("CENTER", 0, 120)
    UI.Float(dialog, "FULLSCREEN_DIALOG")
    dialog:EnableMouse(true)
    dialog:SetMovable(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetScript("OnDragStart", dialog.StartMoving)
    dialog:SetScript("OnDragStop", dialog.StopMovingOrSizing)
    _G.LiebeGruesseConfirm = dialog
    tinsert(UISpecialFrames, "LiebeGruesseConfirm")
    dialog.title = UI.Text(dialog, 15, "text")
    dialog.title:SetPoint("TOPLEFT", 18, -14)
    dialog.title:SetPoint("RIGHT", -44, 0)
    dialog.title:SetJustifyH("LEFT")
    dialog.text = UI.Text(dialog, 11.5, "muted")
    dialog.text:SetPoint("TOPLEFT", 18, -(HEAD_H + 14))
    dialog.text:SetPoint("RIGHT", -18, 0)
    dialog.text:SetJustifyH("LEFT")
    dialog.text:SetWordWrap(true)
    -- (the window's square close button, like every other window)
    local close = UI.IconButton(dialog, "x", 22, function() dialog:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -11)
    close.tip = L.CLOSE
    dialog.closeX = close
    dialog.cancel = UI.Button(dialog, L.RM_CANCEL, 110, 28, function() dialog:Hide() end)
    dialog.cancel:SetPoint("BOTTOMRIGHT", -16, 16)
    dialog.ok = UI.Button(dialog, "", 170, 28, function()
        local fn = dialog.onConfirm
        dialog.onConfirm = nil
        dialog:Hide()
        if fn then ns.Safe(fn) end
    end)
    dialog.ok:SetPoint("RIGHT", dialog.cancel, "LEFT", -8, 0)
    if UI.AccentButton then UI.AccentButton(dialog.ok) end
    dialog:SetScript("OnHide", function() dialog.onConfirm = nil end)
end

-- opts: { title, text, confirmText, onConfirm }
function UI.Confirm(opts)
    if not dialog then create() end
    dialog.title:SetText(opts.title or "")
    dialog.text:SetText(opts.text or "")
    dialog.ok:SetText(opts.confirmText or OKAY or "OK")
    dialog.onConfirm = opts.onConfirm
    local h = HEAD_H + 14 + (dialog.text:GetStringHeight() or 14) + 18 + 28 + 16
    dialog:SetHeight(math.max(130, h))
    dialog:Show()
    dialog:Raise()
end

-- A module folder switched on or off: the game loads it only after a reload.
function UI.ConfirmModule(key, on, after)
    local L = ns.L
    local name = L["PAGE_" .. key:upper()] or key
    UI.Confirm({
        title = (on and L.MOD_RELOAD_ON_TITLE or L.MOD_RELOAD_OFF_TITLE):format(name),
        text = on and L.MOD_RELOAD_ON_TEXT or L.MOD_RELOAD_OFF_TEXT,
        confirmText = on and L.MOD_RELOAD_ON or L.MOD_RELOAD_OFF,
        onConfirm = function()
            ns.Database.SetModule(key, on)
            if after then ns.Safe(after) end
            ReloadUI()
        end,
    })
end

-- Every module switch (Modules page, power button of a page, guide): a module in a
-- folder of its own asks first and reloads (the game loads or drops it only then);
-- anything else (the greetings, or back to the state loaded now) switches at once.
-- Returns true when it switched at once.
function UI.SwitchModule(key, on, after)
    local DB = ns.Database
    if DB.ModuleRequired(key) then return true end
    local own = DB.MODULE_ADDON[key] ~= nil and key ~= "greet"
    if own and on ~= DB.ModuleLoaded(key) then
        UI.ConfirmModule(key, on, after)
        return false
    end
    DB.SetModule(key, on)
    return true
end
