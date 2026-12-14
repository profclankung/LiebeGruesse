-- Raid analysis: a module of Liebe Grüße. It has no switch (the recording half is
-- part of the main addon, Modules/RaidAnalysis.lua); what it shows is only for
-- officers and the raid lead. Its files share the namespace of the main addon.
local _, ns = ...
local core = LiebeGruesse
if core and ns ~= core then setmetatable(ns, { __index = core, __newindex = core }) end
if core then
    core.loadedModules = core.loadedModules or {}
    core.loadedModules["analysis"] = "LiebeGruesse_Analysis"
    -- the pulls of the guild live in its own saved file
    if core.Database and core.Database.OwnData then
        core.Database.OwnData("LiebeGruesse_Analysis", "LiebeGruesse_AnalysisDB", { "guilds.*.analysis" })
    end
end
