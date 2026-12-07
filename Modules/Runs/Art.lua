-- Speedruns: a picture strip per dungeon, all from art the game client already
-- has: the loading screen (Forever dungeons: their own wide loading screens),
-- else the Dungeon Journal picture; the map strips of this addon (Media/Maps)
-- only when the client lacks the file.
-- Nothing is shipped – the file IDs point into the client (names from the
-- public client listfile). A file the client does not have is skipped.
local _, ns = ...
local Art = {}
ns.RunsArt = Art

-- kind: strip = Media/Maps (8:1) · load = loading screen (4:3) · lore = journal picture (square, left 70 %)
local SRC = {
    strip = { aspect = 8, u1 = 0, u2 = 1, mid = 0.5 },
    load = { aspect = 4 / 3, u1 = 0.02, u2 = 0.98, mid = 0.5 },
    wide = { aspect = 16 / 9, u1 = 0, u2 = 1, mid = 0.5 },
    lore = { aspect = 1, u1 = 0, u2 = 0.70, mid = 0.34 },
}

-- instance key -> sources, best first
local SM = { { "load", 645156 }, { "lore", 608253 } }
local DM = { { "load", 131835 }, { "lore", 608239 } }
local STRAT = { { "lore", 608255 } }
Art.BY_KEY = {
    -- Forever dungeons: their loading screens (Hall of Thanes is "old Ironforge")
    thanes = { { "wide", 7963781 }, { "strip", "thanes" } },
    lordaeron = { { "wide", 7963782 }, { "strip", "lordaeron" } },
    excavation = { { "wide", 7963777 }, { "strip", "wetlands" } },
    dalaran = { { "wide", 7963775 }, { "strip", "dalaran" } },
    drowned = { { "wide", 7963741 }, { "strip", "drowned" } },
    kroldok = { { "wide", 7963780 }, { "strip", "kroldok" } },
    alcaz = { { "wide", 7963734 } },
    blackmaw = { { "wide", 7963784 }, { "strip", "blackmaw" } },
    shapers = { { "wide", 7963783 }, { "strip", "shaper" } },
    -- classic dungeons: loading screen, journal picture
    rfc = { { "load", 131862 }, { "lore", 608250 } },
    wc = { { "load", 131882 }, { "lore", 608313 } },
    dm = { { "load", 131833 }, { "lore", 526404 } },
    sfk = { { "load", 131869 }, { "lore", 526410 } },
    bfd = { { "load", 131823 }, { "lore", 608234 } },
    stocks = { { "load", 131870 }, { "lore", 608262 } },
    gnomer = { { "load", 131841 }, { "lore", 608241 } },
    rfk = { { "load", 131865 }, { "lore", 608252 } },
    smgy = SM, smlib = SM, smarm = SM, smcath = SM,
    rfd = { { "load", 131864 }, { "lore", 608251 } },
    ulda = { { "load", 131876 }, { "lore", 608264 } },
    zf = { { "load", 131885 }, { "lore", 608267 } },
    mara = { { "load", 131850 }, { "lore", 608248 } },
    st = { { "load", 131872 }, { "lore", 608256 } },
    brd = { { "load", 131824 }, { "lore", 608235 } },
    dme = DM, dmn = DM, dmw = DM,
    lbrs = { { "load", 131825 }, { "lore", 608236 } },
    ubrs = { { "load", 1035275 }, { "lore", 1041990 }, { "load", 131825 } },
    scholo = { { "load", 131868 }, { "lore", 608254 } },
    stratlive = STRAT, stratud = STRAT,
}

local function file(kind, v)
    if kind == "strip" then return ns.media .. "Maps\\" .. v end
    return v
end

-- the client has the file: a texture that resolved has a file ID
local function loaded(tex)
    if not tex.GetTextureFileID then return true end
    local id = tex:GetTextureFileID()
    return id ~= nil and id ~= 0
end

-- paints the strip of instance key into tex for a w x h frame, cropped around
-- the middle without stretching; false (and hidden) when there is no picture
function Art.Paint(tex, key, w, h)
    local list = key and Art.BY_KEY[key]
    if not list or not w or w < 4 or not h or h < 4 then tex:Hide(); return false end
    for _, e in ipairs(list) do
        local src = SRC[e[1]]
        tex:SetTexture(file(e[1], e[2]), nil, nil, "TRILINEAR")
        if loaded(tex) then
            local du = src.u2 - src.u1
            local span = du * src.aspect * h / w
            local u1, u2 = src.u1, src.u2
            if span > 1 then
                -- a tall frame: the full height, a narrower band across
                local keep = du / span
                u1 = src.u1 + (du - keep) / 2; u2 = u1 + keep
                span = 1
            end
            local v1 = math.max(0, math.min(1 - span, src.mid - span / 2))
            tex:SetTexCoord(u1, u2, v1, v1 + span)
            tex:Show()
            return true
        end
    end
    tex:Hide()
    return false
end

function Art.Has(key) return Art.BY_KEY[key] ~= nil end
