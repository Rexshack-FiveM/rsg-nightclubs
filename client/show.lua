-- Everything that is drawn: screens, the skin of the stage, light beams, lasers, smoke and fire. Runs only near a station that is on.
local D = Config.Draw
local LIGHT, BEAM = 'rsg_dj_light', 'beam'
local polygon = DrawTexturedPoly or DrawSpritePoly -- the same native, under its newer and older name
local effects = {}  -- [station .. part] = running smoke or fire
local assets = {}

CreateThread(function() CreateRuntimeTextureFromImage(CreateRuntimeTxd(LIGHT), BEAM, 'html/beam.png') end)

---------------------------------------------------------------- shapes
-- Two triangles, seen from both sides. The corners go around: a and b are the upper ones, left and right as seen from the front.
local function quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, r, g, b, a, txd, tex, u1, u2, v1, v2)
    polygon(ax, ay, az, dx, dy, dz, cx, cy, cz, r, g, b, a, txd, tex, u1, v1, 0.0, u1, v2, 0.0, u2, v2, 0.0)
    polygon(ax, ay, az, cx, cy, cz, bx, by, bz, r, g, b, a, txd, tex, u1, v1, 0.0, u2, v2, 0.0, u2, v1, 0.0)
    polygon(ax, ay, az, cx, cy, cz, dx, dy, dz, r, g, b, a, txd, tex, u1, v1, 0.0, u2, v2, 0.0, u1, v2, 0.0)
    polygon(ax, ay, az, bx, by, bz, cx, cy, cz, r, g, b, a, txd, tex, u1, v1, 0.0, u2, v1, 0.0, u2, v2, 0.0)
end
local function plain(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, r, g, b, a)
    DrawPoly(ax, ay, az, dx, dy, dz, cx, cy, cz, r, g, b, a)
    DrawPoly(ax, ay, az, cx, cy, cz, bx, by, bz, r, g, b, a)
    DrawPoly(ax, ay, az, cx, cy, cz, dx, dy, dz, r, g, b, a)
    DrawPoly(ax, ay, az, bx, by, bz, cx, cy, cz, r, g, b, a)
end

local function drawScreen(p, txd, tex)
    local key = ('%s %s %s %s %s'):format(p.pos.x, p.pos.y, p.rot.z, p.width, p.curve)
    if p.key ~= key then p.key, p.strips = key, Looks.strips(p.pos.x, p.pos.y, p.rot.z, p.width, p.curve, D.curve) end
    local low, high = p.pos.z + 0.0, p.pos.z + p.height
    local fx, fy = Looks.direction(p.rot.z, 0.0)
    fx, fy = fx * 0.03, fy * 0.03
    for _, s in ipairs(p.strips) do
        local x1, y1, x2, y2 = s[1], s[2], s[3], s[4]
        if txd then
            quad(x1 + fx, y1 + fy, high, x2 + fx, y2 + fy, high, x2 + fx, y2 + fy, low, x1 + fx, y1 + fy, low, 255, 255, 255, 255, txd, tex, s[5], s[6], 0.0, 1.0)
        else
            plain(x1 + fx, y1 + fy, high, x2 + fx, y2 + fy, high, x2 + fx, y2 + fy, low, x1 + fx, y1 + fy, low, 8, 10, 14, 255)
        end
        plain(x2, y2, high, x1, y1, high, x1, y1, low, x2, y2, low, 14, 16, 20, 255) -- the back
    end
end

local function drawStage(p)
    local h = math.rad(p.rot.z)
    local c, s, w, d = math.cos(h), math.sin(h), p.width / 2 + 0.02, p.depth / 2 + 0.02
    local low, top = p.pos.z - 0.3, p.pos.z + p.height + 0.015
    local function at(x, y) return p.pos.x + x * c - y * s, p.pos.y + x * s + y * c end
    local ax, ay = at(-w, -d) -- front left, front right, back right, back left
    local bx, by = at(w, -d)
    local ex, ey = at(w, d)
    local fx, fy = at(-w, d)
    plain(ax, ay, top, bx, by, top, bx, by, low, ax, ay, low, 16, 18, 23, 255)
    plain(bx, by, top, ex, ey, top, ex, ey, low, bx, by, low, 16, 18, 23, 255)
    plain(ex, ey, top, fx, fy, top, fx, fy, low, ex, ey, low, 16, 18, 23, 255)
    plain(fx, fy, top, ax, ay, top, ax, ay, low, fx, fy, low, 16, 18, 23, 255)
    plain(fx, fy, top, ex, ey, top, bx, by, top, ax, ay, top, 26, 29, 36, 255)
end

-- A beam is a flat strip that always turns its broad side to the camera.
local function beam(x, y, z, dx, dy, dz, length, from, to, cam, r, g, b, a)
    local vx, vy, vz = cam.x - x, cam.y - y, cam.z - z
    local sx, sy, sz = dy * vz - dz * vy, dz * vx - dx * vz, dx * vy - dy * vx
    local n = math.sqrt(sx * sx + sy * sy + sz * sz)
    if n < 0.001 then return end
    sx, sy, sz = sx / n, sy / n, sz / n
    local parts = to > from * 3 and 3 or 1 -- a widening strip in pieces, so that the texture stays straight
    for i = 1, parts do
        local v1, v2 = (i - 1) / parts, i / parts
        local l1, l2 = length * v1, length * v2
        local w1, w2 = from + (to - from) * v1, from + (to - from) * v2
        local x1, y1, z1, x2, y2, z2 = x + dx * l1, y + dy * l1, z + dz * l1, x + dx * l2, y + dy * l2, z + dz * l2
        local ax, ay, az, bx, by, bz = x1 - sx * w1, y1 - sy * w1, z1 - sz * w1, x1 + sx * w1, y1 + sy * w1, z1 + sz * w1
        local cx, cy, cz, ex, ey, ez = x2 + sx * w2, y2 + sy * w2, z2 + sz * w2, x2 - sx * w2, y2 - sy * w2, z2 - sz * w2
        quad(ax, ay, az, bx, by, bz, cx, cy, cz, ex, ey, ez, r, g, b, a, LIGHT, BEAM, 0.0, 1.0, v1, v2)
    end
end

---------------------------------------------------------------- smoke and fire
local function asset(name)
    if HasNamedPtfxAssetLoaded(name) then return true end
    if not assets[name] then assets[name] = true RequestNamedPtfxAsset(name) end
    return false
end
local function endEffect(key)
    local e = effects[key]
    if not e then return end
    effects[key] = nil
    if DoesParticleFxLoopedExist(e.fx) then StopParticleFxLooped(e.fx, false) end
end
local function effect(key, p, def, scale, r, g, b)
    local e = effects[key]
    local sign = ('%s %s %s %s %s %s %s %s'):format(def[2], p.pos.x, p.pos.y, p.pos.z, p.rot.x, p.rot.y, p.rot.z, scale)
    if e and (e.sign ~= sign or not DoesParticleFxLoopedExist(e.fx)) then endEffect(key) e = nil end
    if not e then
        if not asset(def[1]) then return end
        UseParticleFxAsset(def[1])
        local fx = StartParticleFxLoopedAtCoord(def[2], p.pos.x, p.pos.y, p.pos.z + 0.1, p.rot.x + 0.0, p.rot.y + 0.0, p.rot.z + 0.0, scale + 0.0, false, false, false, false)
        if not fx or fx == 0 then return end
        e = { fx = fx, sign = sign }
        effects[key] = e
    end
    if r then SetParticleFxLoopedColour(e.fx, r / 255, g / 255, b / 255, false) end
    e.seen = true
end

---------------------------------------------------------------- one station, one frame
local function setting(looks, p, i)
    local all, own = looks[p.kind], looks.own[tostring(i)] or {}
    return all.on and not p.off and not own.off, own.preset or p.preset or all.preset, all.level, own.colour or p.colour
end

local function count(s)
    if s.counted then return end
    s.counted, s.order = {}, {}
    for i, p in ipairs(s.parts) do
        s.counted[p.kind] = (s.counted[p.kind] or 0) + 1
        s.order[i] = s.counted[p.kind]
    end
end

local function drawStation(id, s, looks, showing, t, cam, spots)
    count(s)
    local txd, tex = W.picture(id)
    if not showing then txd = nil end
    local beat = W.beat(id)
    local tv = false
    for i, p in ipairs(s.parts) do
        local kind = p.kind
        if kind == 'screen' then drawScreen(p, txd, tex)
        elseif kind == 'stage' then drawStage(p)
        elseif kind == 'tv' then tv = true
        elseif showing and W.prefs.lights and looks[kind] then
            local on, preset, level, colour = setting(looks, p, i)
            local place, all = s.order[i], s.counted[kind]
            if on and kind == 'light' then
                local turn, tilt, light, r, g, b = Looks.emitter(preset, t, place, all, looks, colour, W.prefs.calm, beat)
                light = light * level
                if light > 0.02 then
                    local dx, dy, dz = Looks.direction(p.rot.z + turn, p.rot.x + tilt)
                    beam(p.pos.x, p.pos.y, p.pos.z, dx, dy, dz, p.beam, 0.08, p.beam * math.tan(math.rad(p.spread)), cam, r, g, b, math.floor(150 * light))
                    spots[#spots + 1] = { #(cam - W.vec(p.pos)), p, dx, dy, dz, r, g, b, light }
                end
            elseif on and kind == 'laser' then
                local turn, tilt, light, r, g, b = Looks.emitter(preset, t, place, all, looks, colour, W.prefs.calm, beat)
                light = light * level
                if light > 0.02 then
                    local rays = math.floor(p.rays + 0.5)
                    for ray = 1, rays do
                        local apart = rays > 1 and ((ray - 1) / (rays - 1) * 2 - 1) * (14.0 + 8.0 * math.sin(t * looks.speed * 1.7)) or 0.0
                        local dx, dy, dz = Looks.direction(p.rot.z + turn + apart, p.rot.x + tilt)
                        beam(p.pos.x, p.pos.y, p.pos.z, dx, dy, dz, p.beam, 0.025, 0.03, cam, r, g, b, math.floor(235 * light))
                    end
                end
            elseif on and kind == 'smoke' then
                local r, g, b
                if colour then r, g, b = Looks.rgb(colour) end
                effect(id .. ':' .. i, p, Station.smoke, math.floor(p.scale * (0.4 + level * 0.6) * 10 + 0.5) / 10, r, g, b)
            elseif on and kind == 'fire' and Looks.burning(preset, t, place, all, looks, beat) then
                local def = Station.fires[p.model]
                effect(id .. ':' .. i, p, def, math.floor(def[3] * p.scale * (0.4 + level * 0.6) * 10 + 0.5) / 10)
            end
        end
    end
    if tv then W.drawTv(txd, tex) end
end

CreateThread(function()
    while true do
        local pos, wait = GetEntityCoords(PlayerPedId()), 500
        local cam, spots
        for _, e in pairs(effects) do e.seen = false end
        for id, s in pairs(W.stations) do
            if W.hidden ~= id and W.here(s) and #(pos - W.vec(s.pos)) < D.range then
                local l = W.live[id]
                -- On while music plays or somebody is at the decks. Otherwise only the screens and the stage are drawn, dark.
                local showing = id == 'draft' or l and (l.now ~= nil and not l.paused or l.dj ~= nil) or false
                if s.drawn == nil then
                    s.drawn = false
                    for _, p in ipairs(s.parts) do if p.kind == 'screen' or p.kind == 'stage' or p.kind == 'tv' then s.drawn = true end end
                end
                if showing or s.drawn then
                    wait = 0
                    cam, spots = cam or GetFinalRenderedCamCoord(), spots or {}
                    drawStation(id, s, l and l.looks or id == 'draft' and W.draftLooks or W.defaultLooks, showing, W.clock() / 1000, cam, spots)
                end
            end
        end
        if spots and spots[1] then
            if #spots > D.spotlights then table.sort(spots, function(a, b) return a[1] < b[1] end) end
            for i = 1, math.min(#spots, D.spotlights) do
                local q = spots[i]
                local p = q[2]
                DrawSpotLight(p.pos.x, p.pos.y, p.pos.z, q[3], q[4], q[5], q[6], q[7], q[8], p.beam * 1.5, 12.0 * q[9], 0.0, p.spread * 1.6, 1.0)
            end
        end
        for key, e in pairs(effects) do if not e.seen then endEffect(key) end end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for key in pairs(effects) do endEffect(key) end
    for name in pairs(assets) do RemoveNamedPtfxAsset(name) end
end)
