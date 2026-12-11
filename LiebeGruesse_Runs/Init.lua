-- Speedruns: a module of Liebe Grüße (switched on and off on the Modules page;
-- switched off, the game does not load it at all). Its files share the namespace of
-- the main addon: every read and write of `ns` goes there.
local _, ns = ...
local core = LiebeGruesse
if core and ns ~= core then setmetatable(ns, { __index = core, __newindex = core }) end
if core then
    core.loadedModules = core.loadedModules or {}
    core.loadedModules["runs"] = "LiebeGruesse_Runs"
end
-- its data lives in its own saved file (not loaded while the module is switched off)
if core and core.Database and core.Database.OwnData then
    core.Database.OwnData("LiebeGruesse_Runs", "LiebeGruesse_RunsDB", { "runRooms", "guilds.*.runs", "chars.*.runs" })
end
