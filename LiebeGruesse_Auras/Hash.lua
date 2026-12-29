-- Guild auras: SHA-256 of an aura's text (first 32 hex digits). The list, which only
-- counts from people who may share, names this sum – so the contents may come from
-- anybody in the guild: one changed character and they are thrown away.
local _, ns = ...
local Auras = ns.Auras
local floor, byte = math.floor, string.byte

local K = {}
do  -- the first 32 bits of the fractional parts of the cube roots of the first 64 primes
    local n, p = 0, 2
    while n < 64 do
        local prime = true
        for d = 2, floor(math.sqrt(p)) do if p % d == 0 then prime = false; break end end
        if prime then
            n = n + 1
            local r = p ^ (1 / 3)
            K[n] = floor((r - floor(r)) * 4294967296)
        end
        p = p + 1
    end
end

local function hasher(s)
    local band, bxor = bit.band, bit.bxor
    local h = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
    local len = #s
    local tail = "\128" .. ("\0"):rep((55 - len) % 64) .. "\0\0\0"
    for i = 4, 0, -1 do tail = tail .. string.char(floor(len * 8 / 256 ^ i) % 256) end
    local total, at, w = (len + #tail) / 64, 0, {}
    local cut = floor(len / 64) * 64
    local rest = s:sub(cut + 1) .. tail
    -- works through n blocks; true when all are done
    return function(n)
        for _ = 1, n do
            if at >= total then return true end
            local src, o = s, at * 64
            if o >= cut then src, o = rest, o - cut end
            for i = 1, 16 do
                local a, b, c, d = byte(src, o + i * 4 - 3, o + i * 4)
                w[i] = a * 16777216 + b * 65536 + c * 256 + d
            end
            for i = 17, 64 do
                local x, y = w[i - 15], w[i - 2]
                local s0 = bxor(floor(x / 128) + x % 128 * 33554432, floor(x / 262144) + x % 262144 * 16384, floor(x / 8))
                local s1 = bxor(floor(y / 131072) + y % 131072 * 32768, floor(y / 524288) + y % 524288 * 8192, floor(y / 1024))
                w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
            end
            local a, b, c, d, e, f, g, x = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
            for i = 1, 64 do
                local s1 = bxor(floor(e / 64) + e % 64 * 67108864, floor(e / 2048) + e % 2048 * 2097152, floor(e / 33554432) + e % 33554432 * 128)
                local t1 = x + s1 % 4294967296 + bxor(g, band(e, bxor(f, g))) % 4294967296 + K[i] + w[i]
                local s0 = bxor(floor(a / 4) + a % 4 * 1073741824, floor(a / 8192) + a % 8192 * 524288, floor(a / 4194304) + a % 4194304 * 1024)
                local maj = bxor(band(a, bxor(b, c)), band(b, c))
                x, g, f, e = g, f, e, (d + t1) % 4294967296
                d, c, b, a = c, b, a, (t1 + s0 % 4294967296 + maj % 4294967296) % 4294967296
            end
            h[1], h[2], h[3], h[4] = (h[1] + a) % 4294967296, (h[2] + b) % 4294967296, (h[3] + c) % 4294967296, (h[4] + d) % 4294967296
            h[5], h[6], h[7], h[8] = (h[5] + e) % 4294967296, (h[6] + f) % 4294967296, (h[7] + g) % 4294967296, (h[8] + x) % 4294967296
            at = at + 1
        end
        return at >= total
    end, function()
        local out = {}
        for i = 1, 4 do out[i] = ("%04x%04x"):format(floor(h[i] / 65536), h[i] % 65536) end
        return table.concat(out)
    end
end

function Auras.Hash(s)
    local step, done = hasher(s)
    step(math.huge)
    return done()
end
-- a slice per frame, resting in fights: no hitch with a big aura
function Auras.HashLater(s, fn)
    local step, done = hasher(s)
    local function go()
        if ns.InCombat() then ns.After(1, go); return end
        if step(40) then fn(done()) else ns.After(0, go) end
    end
    ns.After(0, go)
end
