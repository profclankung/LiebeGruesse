-- Guild auras: how an aura's text travels. ForeverAuras writes 6 bits per character; here
-- they become whole bytes again (a quarter shorter), cut so that every message is full.
-- Message: mode, first 8 digits of the sum, number and count (two characters each), contents.
--   "B" bytes, "P" the text as it is (when it cannot be turned into bytes and back exactly)
local _, ns = ...
local Auras = ns.Auras
local floor, byte, char, concat = math.floor, string.byte, string.char, table.concat

local SIZE = { B = 226, P = 240 }      -- contents per message; escaped it stays below 255
local ABC = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()"
local VAL = {}
for i = 1, 64 do VAL[byte(ABC, i)] = i - 1 end

local function toBytes(s)
    local out, n = {}, #s
    if n % 4 == 1 then return nil end
    for i = 1, n - n % 4, 4 do
        local a, b, c, d = byte(s, i, i + 3)
        a, b, c, d = VAL[a], VAL[b], VAL[c], VAL[d]
        if not (a and b and c and d) then return nil end
        local v = a + b * 64 + c * 4096 + d * 262144
        out[#out + 1] = char(v % 256, floor(v / 256) % 256, floor(v / 65536))
    end
    if n % 4 > 0 then
        local v = 0
        for k = 0, n % 4 - 1 do
            local x = VAL[byte(s, n - n % 4 + 1 + k)]
            if not x then return nil end
            v = v + x * 64 ^ k
        end
        out[#out + 1] = n % 4 == 2 and char(v % 256) or char(v % 256, floor(v / 256) % 256)
    end
    return concat(out)
end
local function toText(s)
    local out, n = {}, #s
    local function c(v, k) local x = floor(v / 64 ^ k) % 64 + 1; return ABC:sub(x, x) end
    for i = 1, n - n % 3, 3 do
        local a, b, d = byte(s, i, i + 2)
        local v = a + b * 256 + d * 65536
        out[#out + 1] = c(v, 0) .. c(v, 1) .. c(v, 2) .. c(v, 3)
    end
    if n % 3 == 1 then local v = byte(s, n); out[#out + 1] = c(v, 0) .. c(v, 1)
    elseif n % 3 == 2 then local v = byte(s, n - 1) + byte(s, n) * 256; out[#out + 1] = c(v, 0) .. c(v, 1) .. c(v, 2) end
    return concat(out)
end

-- { mode, contents, number of messages }
function Auras.Pack(text)
    local head, body = text:match("^(![FW]A:%d+!)(.+)$")
    local bytes = head and toBytes(body)
    local mode, all = "P", text
    if bytes and toText(bytes) == body then mode, all = "B", char(#head) .. head .. bytes end
    local n = math.ceil(#all / SIZE[mode])
    if mode == "B" then
        for i = 1, n do
            if #ns.Serialize.Escape(all:sub((i - 1) * SIZE.B + 1, i * SIZE.B)) > 242 then
                mode, all, n = "P", text, math.ceil(#text / SIZE.P)
                break
            end
        end
    end
    return { mode = mode, all = all, n = n }
end
function Auras.Unpack(mode, all)
    if mode == "P" then return all end
    local k = byte(all, 1) or 0
    return all:sub(2, k + 1) .. toText(all:sub(k + 2))
end

-- (numbers as two characters without anything the game or the escaping minds)
local function num(v) return char(40 + floor(v / 80), 40 + v % 80) end
local function val(s) return (byte(s, 1) - 40) * 80 + byte(s, 2) - 40 end
function Auras.Message(p, h, i)
    return p.mode .. h:sub(1, 8) .. num(i) .. num(p.n) .. ns.Serialize.Escape(p.all:sub((i - 1) * SIZE[p.mode] + 1, i * SIZE[p.mode]))
end
-- mode, 8 digits of the sum, number, count, contents – or nil
function Auras.ReadMessage(text)
    local mode, h, i, n = text:match("^([BP])(%x%x%x%x%x%x%x%x)([(-w][(-w])([(-w][(-w])")
    if not mode or #text > 255 then return nil end
    i, n = val(i), val(n)
    local s = ns.Serialize.Unescape(text:sub(14))
    if n < 1 or n > math.ceil(Auras.MAX_SIZE / SIZE.P) or i < 1 or i > n or #s > SIZE[mode] or i < n and #s ~= SIZE[mode] then return nil end
    return mode, h, i, n, s
end
