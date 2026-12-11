-- The guide: a part of Liebe Grüße that the game loads only when it is opened
-- (or searched). Its files share the namespace of the main addon.
local _, ns = ...
local core = LiebeGruesse
if core and ns ~= core then setmetatable(ns, { __index = core, __newindex = core }) end
