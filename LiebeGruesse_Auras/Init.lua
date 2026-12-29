-- Guild auras: a module of Liebe Grüße (switched on and off on the Modules page;
-- switched off, the game does not load it at all). Its files share the namespace of
-- the main addon: every read and write of `ns` goes there.
local _, ns = ...
local core = LiebeGruesse
if core and ns ~= core then setmetatable(ns, { __index = core, __newindex = core }) end
if core then
    core.loadedModules = core.loadedModules or {}
    core.loadedModules["auras"] = "LiebeGruesse_Auras"
end
-- the auras of the guild live in the module's own saved file
if core and core.Database and core.Database.OwnData then
    core.Database.OwnData("LiebeGruesse_Auras", "LiebeGruesse_AurasDB", { "guilds.*.auras" })
end
