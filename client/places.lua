-- The places where the game has DJ equipment of its own, see shared/places.lua.

-- For the list in the creator: is the building or island there on this server?
function W.places()
    local out, pos = {}, GetEntityCoords(PlayerPedId())
    for _, key in ipairs(Places.order) do
        local p, on = Places[key], false
        for id, s in pairs(W.stations) do if id ~= 'draft' and not s.world and Places.at(s.pos, 3.0) == key then on = true end end
        local there = true
        if p.inside then there = GetInteriorAtCoords(p.booth.x, p.booth.y, p.booth.z + 1.0) ~= 0 elseif p.ipl then there = IsIplActive(p.ipl) and true or false end
        out[#out + 1] = { key = key, on = on, there = there, needs = p.needs, metres = math.floor(#(pos - p.booth) + 0.5) }
    end
    return out
end

-- The game's own music is silent while a station plays there.
local silent = {}
local function hush(key, want)
    if not want and not silent[key] then return end
    silent[key] = want or nil
    for _, name in ipairs(Places[key].quiet) do SetStaticEmitterEnabled(name, not want) end
end
CreateThread(function()
    while true do
        local want = {}
        for id, s in pairs(W.stations) do
            local l = W.live[id]
            local key = id ~= 'draft' and W.here(s) and l and l.now and not l.paused and Places.at(s.pos, 12.0)
            if key then want[key] = true end
        end
        if W.world then want.nightclub = true end -- a club has its own music, or none
        for _, key in ipairs(Places.order) do hush(key, want[key] == true) end -- again and again, because the game may switch it on
        Wait(1500)
    end
end)
AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then for _, key in ipairs(Places.order) do hush(key, false) end end
end)

-- For resources that have a DJ of their own: is there a booth of a station within so many metres?
exports('HasBooth', function(pos, metres)
    for id, s in pairs(W.stations) do if id ~= 'draft' and W.here(s) and #(W.vec(s.pos) - W.vec(pos)) <= (metres or 2.0) then return true end end
    return false
end)

---------------------------------------------------------------- finding decks in the world
local gear = {}
for i, model in ipairs(Places.gear) do gear[i] = joaat(model) end

-- DJ equipment around a position: { pos, top, floor }. One piece that stands on a desk has no floor.
function W.findGear(at)
    local out = {}
    for _, hash in ipairs(gear) do
        local ent = GetClosestObjectOfType(at.x, at.y, at.z, 25.0, hash, false, false, false)
        if ent ~= 0 then
            local a, b = GetModelDimensions(hash)
            local pos = GetOffsetFromEntityInWorldCoords(ent, (a.x + b.x) / 2, (a.y + b.y) / 2, 0.0)
            out[#out + 1] = { pos = pos, top = pos.z + b.z, floor = b.z - a.z > 0.6 and pos.z + a.z or nil }
        end
    end
    return out
end
local DESK = 0.88 -- the game's DJ desks are this high
-- Where the booth goes when somebody aims at a point: the middle of the pieces there, on the floor.
function W.boothAt(found, point, feet)
    local x, y, n, floor, top = 0.0, 0.0, 0, nil, nil
    for _, g in ipairs(found) do
        if #(vector3(g.pos.x, g.pos.y, 0.0) - vector3(point.x, point.y, 0.0)) < 1.4 and math.abs(point.z - g.top) < 1.6 then
            x, y, n = x + g.pos.x, y + g.pos.y, n + 1
            floor = g.floor or floor
            top = math.min(top or g.pos.z, g.pos.z)
        end
    end
    if n > 0 then return vector3(x / n, y / n, floor or top - DESK), true end
    -- Something this list does not know: the floor of the person who aims, when they stand next to it.
    return vector3(point.x, point.y, math.abs(point.z - feet - DESK) < 1.0 and feet or point.z - DESK), false
end
