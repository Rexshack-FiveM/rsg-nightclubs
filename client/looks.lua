-- The mathematics of sound and light, without any game calls: how loud a station is, and where every light points at a moment.
Looks = {}
local sin, rad, floor, abs, max, min = math.sin, math.rad, math.floor, math.abs, math.max, math.min

-- Share of the volume at a distance from a speaker, 1 to 0.
function Looks.falloff(gap, radius, curve)
    if gap >= radius then return 0.0 end
    local near = radius * 0.12 -- full volume right at the speaker
    if gap <= near then return 1.0 end
    return (1.0 - (gap - near) / (radius - near)) ^ curve
end

local cache = {}
function Looks.rgb(hex)
    local c = cache[hex]
    if not c then
        c = { tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16) }
        cache[hex] = c
    end
    return c[1], c[2], c[3]
end

function Looks.hue(h)
    h = (h % 1.0) * 6.0
    local x = floor(255 * (1 - abs(h % 2 - 1)))
    if h < 1 then return 255, x, 0 elseif h < 2 then return x, 255, 0 elseif h < 3 then return 0, 255, x
    elseif h < 4 then return 0, x, 255 elseif h < 5 then return x, 0, 255 end
    return 255, 0, x
end

-- The same number for everybody at the same beat.
local function chance(a, b)
    local v = sin(a * 12.9898 + b * 78.233) * 43758.5453
    return v - floor(v)
end

-- One emitter at time t (seconds, the same for every player). i of n: its place among its kind. calm: no flashing. beat: number of the beat, when the game knows it.
-- Returns turn and tilt in degrees on top of how it was placed, brightness 0 to 1, and red, green, blue.
function Looks.emitter(preset, t, i, n, looks, colour, calm, beat)
    beat = beat or t * looks.bpm / 60.0
    local whole = floor(beat)
    local s = t * looks.speed
    local place = n > 1 and (i - 1) / (n - 1) * 2 - 1 or 0.0 -- -1 to 1
    local r, g, b = Looks.rgb(colour or (i % 2 == 1 and looks.one or looks.two))
    local turn, tilt, light = 0.0, 0.0, 1.0
    if preset == 'fan' then
        turn = place * 35.0 * (0.6 + 0.4 * sin(s * 0.9))
        tilt = sin(s * 1.3) * 14.0
    elseif preset == 'sweep' then
        turn = sin(s * 1.1 + i * 0.35) * 45.0
        tilt = sin(s * 0.7) * 8.0
    elseif preset == 'cross' then
        turn = (i % 2 == 1 and 1 or -1) * sin(s * 1.2) * 40.0
        tilt = (i % 2 == 1 and 1 or -1) * 6.0
    elseif preset == 'beat' then
        turn = (chance(whole, i) - 0.5) * 80.0
        tilt = (chance(i, whole) - 0.5) * 24.0
        light = calm and 0.75 or max(0.12, 1.0 - (beat - whole) * 0.95)
        if not colour and whole % 2 == 1 then r, g, b = Looks.rgb(i % 2 == 1 and looks.two or looks.one) end
    elseif preset == 'rainbow' then
        turn = sin(s * 0.9 + i * 0.5) * 35.0
        if not colour then r, g, b = Looks.hue(s * 0.12 + i / max(n, 1)) end
    elseif preset == 'chase' then
        local on = whole % max(n, 1) == (i - 1)
        light = on and 1.0 or calm and 0.35 or 0.0
    end
    return turn, tilt, light, r, g, b
end

-- Fire: whether an emitter burns now.
function Looks.burning(preset, t, i, n, looks, beat)
    beat = floor(beat or t * looks.bpm / 60.0)
    if preset == 'still' or preset == 'rainbow' then return true end
    if preset == 'chase' then return beat % max(n, 1) == (i - 1) end
    if preset == 'cross' then return floor(beat / 2) % 2 == i % 2 end
    if preset == 'fan' or preset == 'sweep' then return floor(beat / 2) % max(n + 2, 1) == (i - 1) end
    return beat % 4 == 0
end

-- Direction from a heading and a tilt. Turned to 0 a part looks along -Y, like the televisions of the game.
function Looks.direction(heading, tilt)
    local h, p = rad(heading), rad(tilt)
    local flat = math.cos(p)
    return sin(h) * flat, -math.cos(h) * flat, sin(p)
end

-- The strips of a screen: { x1, y1, x2, y2, u1, u2 } on the ground plan, from the left edge as seen from the front.
function Looks.strips(x, y, heading, width, curve, count)
    local h, out = rad(heading), {}
    local bend = rad(curve)
    count = abs(curve) < 1 and 1 or count
    local function at(u)
        local sx, sy -- along the screen, and towards the front
        if count == 1 then sx, sy = (u - 0.5) * width, 0.0
        else
            local radius = width / bend
            local a = (u - 0.5) * bend
            sx, sy = sin(a) * radius, radius * (1 - math.cos(a))
        end
        -- Seen from the front the left edge is at -X for heading 0 (the viewer stands at -Y and looks along +Y).
        return x + sx * math.cos(h) + sy * sin(h), y + sx * sin(h) - sy * math.cos(h)
    end
    for i = 1, count do
        local u1, u2 = (i - 1) / count, i / count
        local x1, y1 = at(u1)
        local x2, y2 = at(u2)
        out[i] = { x1, y1, x2, y2, u1, u2 }
    end
    return out
end

---------------------------------------------------------------- the crowd
-- Ways to dance that exist calm, lively and wild, for men and women, six of each.
local MOVES = {
    facedj = { '09_v1', '09_v2', '11_v1', '13_v1', '13_v2', '15_v1', '15_v2', '17_v1' },
    groups = { '09_v2', '11_v1', '13_v2', '15_v1', '15_v2', '17_v1', '17_v2' },
}
local DICTS = { -- the game itself writes "low_intesnsity"
    facedj = { 'crowddance_facedj@low_intesnsity', 'crowddance_facedj@med_intensity', 'crowddance_facedj@hi_intensity' },
    groups = { 'crowddance_groups@low_intensity', 'crowddance_groups@med_intensity', 'crowddance_groups@hi_intensity' },
}
function Looks.dictionary(style, energy) return 'anim@amb@nightclub@dancers@' .. DICTS[style][energy] end
-- The animation of dancer i, the round-th one they do.
function Looks.move(style, energy, i, female, round)
    local list = MOVES[style]
    return ('%s_dance_%s_%s_%s^%d'):format(({ 'li', 'mi', 'hi' })[energy], style == 'groups' and 'crowd' or 'facedj', list[floor(chance(i, round) * #list) + 1], female and 'female' or 'male',
        floor(chance(round, i + 7) * 6) + 1)
end

-- Where the dancers of an area stand: { x, y, heading }. bx, by: the booth. The same for every player.
function Looks.crowd(p, bx, by)
    local count = floor(p.count + 0.5)
    local groups = p.model == 'groups'
    local spots = groups and math.ceil(count / 4) or count
    local across = max(1, min(spots, floor(math.sqrt(spots * p.width / p.depth) + 0.5)))
    local rows = math.ceil(spots / across)
    local h, out = rad(p.rot.z), {}
    local room = min(p.width / across, p.depth / rows)
    for i = 1, count do
        local spot = groups and math.ceil(i / 4) or i
        local col, row = (spot - 1) % across, floor((spot - 1) / across)
        local x = ((col + 0.5) / across - 0.5) * p.width + (chance(spot, 3) - 0.5) * room * 0.5
        local y = ((row + 0.5) / rows - 0.5) * p.depth + (chance(spot, 5) - 0.5) * room * 0.5
        local look
        if groups then -- in a circle, looking at each other
            local a = rad((i % 4) * 90.0 + chance(spot, 9) * 90.0)
            x, y = x + math.cos(a) * 0.75, y + sin(a) * 0.75
            look = math.deg(a) + 90.0 + p.rot.z
        end
        local wx, wy = p.pos.x + x * math.cos(h) - y * sin(h), p.pos.y + x * sin(h) + y * math.cos(h)
        if not look then look = math.deg(math.atan(by - wy, bx - wx)) - 90.0 + (chance(i, 11) - 0.5) * 30.0 end
        out[i] = { wx, wy, look % 360.0 }
    end
    return out
end
-- How wild a song is when nobody knows better: a calm start, then every fourth part of 32 beats is wild.
function Looks.wave(seconds, bpm)
    if seconds < 15 then return 1 end
    return floor(seconds * bpm / 60 / 32) % 4 == 3 and 3 or 2
end
