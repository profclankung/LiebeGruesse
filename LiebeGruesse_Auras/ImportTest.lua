-- Guild auras: the import test. The whole way of an aura with one player: cut into parts,
-- packed, sent through the game's server (a whisper to yourself), put together, checked
-- against its sum, imported for real in ForeverAuras – and then a second version over it.
local _, ns = ...
local Auras, Comm, Names, L = ns.Auras, ns.Comm, ns.Names, ns.L
local PREFIX = "LieGrueT"

local run
local function say(ok, text) ns.Print((ok and "|cff5fd068OK|r  " or "|cffee6a62FAIL|r  ") .. text) end
local function stop(why)
    run = nil
    if why then
        say(false, why)
        ns.Print(L.AU_IT_FAILED:format(why))
    else ns.Print(L.AU_IT_DONE:format(Auras.TEST_ID)) end
    if Auras.onImportTest then Auras.onImportTest(why == nil, why) end
end
local function here() return type(WeakAuras) == "table" and WeakAuras.GetData and ns.Call(WeakAuras.GetData, Auras.TEST_ID) or nil end

Comm.Listen(PREFIX, function(text, channel, sender)
    if not run or channel ~= "WHISPER" or not Names.IsMe(sender) then return end
    local mode, h, i, n, s = Auras.ReadMessage(text)
    if not mode or h ~= run.h or n ~= run.n then return end
    run.mode = mode
    if not run.parts[i] then run.parts[i] = s; run.got = run.got + 1 end
    if run.got >= run.n then run.arrived() end
end)

-- step 1 and 2: a version there and back, then into ForeverAuras
local function version(k)
    local v = Auras.TEST_AURAS[k]
    local me = run
    me.id, me.parts, me.got, me.n = me.id + 1, {}, 0, 0
    local p = Auras.Pack(v.s)
    me.n, me.h = p.n, v.h:sub(1, 8)
    local id = me.id
    function me.arrived()
        me.arrived = function() end
        local text = Auras.Unpack(me.mode, table.concat(me.parts))
        if Auras.Hash(text) ~= v.h then stop(L.AU_ERR_BROKEN:format(Auras.TEST_ID)); return end
        say(true, L.AU_IT_SENT:format(me.n))
        local a = ForeverAurasAPI
        local d = ns.Call(a.DecodeAuraString, a, text)
        if type(d) ~= "table" or type(d.d) ~= "table" or d.d.id ~= Auras.TEST_ID then stop(L.AU_IT_NOREAD); return end
        say(true, L.AU_IT_READ)
        local before = here()
        if k == 2 and (not before or (Auras.CompareVersions(v.ver, nil, before.semver, nil) or 0) <= 0) then
            stop(L.AU_IT_WRONG:format(tostring(before and before.semver), Auras.TEST_AURAS[1].ver)); return
        elseif k == 2 then say(true, L.AU_IT_NEWER) end
        local ok, opened, why = pcall(a.ImportAura, a, text, function(accepted)
            if run ~= me or me.id ~= id then return end
            if not accepted then stop(L.AU_IT_DECLINED); return end
            -- (ForeverAuras has just put it in: look at what is really there)
            ns.After(1, function()
                if run ~= me then return end
                local now = here()
                if not now or now.semver ~= v.ver then stop(L.AU_IT_WRONG:format(tostring(now and now.semver), v.ver)); return end
                say(true, k == 1 and L.AU_IT_ONE or L.AU_IT_TWO)
                if k == 1 then version(2) else stop() end
            end)
        end)
        if not ok or not opened then stop(L.AU_IT_NOTOPEN:format(tostring(ok and why or opened))) end
    end
    for i = 1, me.n do
        Comm.SendRaw(PREFIX, Auras.Message(p, v.h, i), "WHISPER",
            { target = Names.Unit("player"), priority = "normal" })
    end
    ns.After(20 + me.n, function() if run == me and me.id == id and me.got < me.n then stop(L.AU_IT_NOECHO) end end)
end

function Auras.ImportTest()
    if run and GetTime() - run.at < 180 then ns.Print(L.AU_IT_RUNNING); return end
    if ns.InCombat() then ns.Print(L.AU_ERR_COMBAT); return end
    if type(ForeverAurasAPI) ~= "table" or not ForeverAurasAPI.ImportAura then ns.Print(L.AU_NO_FA); return end
    run = { id = math.random(1, 1e6), at = GetTime() }
    ns.Print(L.AU_IT_START)
    version(1)
end
