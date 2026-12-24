-- The crowd: dancers that only this player's game knows. They stand at the same places for everybody and get wilder with the music.
local C = Config.Crowd
local MODELS = { joaat('a_f_y_clubcust_01'), joaat('a_m_y_clubcust_01'), joaat('a_f_y_clubcust_02'), joaat('a_m_y_clubcust_02'), joaat('a_f_y_clubcust_03'), joaat('a_m_y_clubcust_03') }
local crowds = {} -- [station .. part] = { peds, sign, where }
local hyped, heard, quiet = {}, {}, {}

---------------------------------------------------------------- how wild
function W.hype(id) hyped[id] = GetGameTimer() + C.hype * 1000 end
RegisterNUICallback('energy', function(data, cb)
    cb({})
    if type(data) == 'table' and data.station == W.playing() and (data.v == 1 or data.v == 2 or data.v == 3) then heard = { token = data.token, v = data.v, at = GetGameTimer() } end
end)
-- 1 calm, 2 lively, 3 wild
function W.energy(id)
    if id == 'draft' then return 2 end
    local l, now = W.live[id], GetGameTimer()
    if not l or not l.now or l.paused then return 1 end
    local fixed = Station.energies[l.looks.crowd] or 0
    if hyped[id] and hyped[id] > now then return 3 end
    if fixed > 0 then return fixed end
    local ms = W.position(id)
    local mix = l.now.kind == 'mix' and Mixes.byId[l.now.ref]
    local known = mix and Mixes.energy(mix, ms)
    if known then return known end
    if heard.token == l.now.token and now - heard.at < 6000 and id == W.playing() then return heard.v end
    return Looks.wave(ms / 1000, l.looks.bpm)
end

---------------------------------------------------------------- the dancers
local function clear(key)
    local c = crowds[key]
    if not c then return end
    crowds[key] = nil
    for _, d in pairs(c.peds) do if DoesEntityExist(d.ped) then DeleteEntity(d.ped) end end
end

local function floorAt(x, y, z)
    local found, ground = GetGroundZFor_3dCoord(x, y, z + 1.2, false)
    return found and math.abs(ground - z) < 1.5 and ground or z
end
local function stand(ped, w) SetEntityCoordsNoOffset(ped, w[1], w[2], w[4] + 1.0, false, false, false) SetEntityHeading(ped, w[3]) end

local function create(i, w)
    local model = MODELS[(i - 1) % #MODELS + 1]
    RequestModel(model)
    if not HasModelLoaded(model) then return end
    local ped = CreatePed(4, model, w[1], w[2], w[4] + 1.0, w[3], false, false)
    if ped == 0 then return end
    SetPedRandomComponentVariation(ped, 0)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetEntityInvincible(ped, true)
    SetPedCanBeTargetted(ped, false)
    SetEntityCollision(ped, false, false) -- players walk through them, so nobody gets stuck
    FreezeEntityPosition(ped, true)
    stand(ped, w)
    return { ped = ped, female = i % 2 == 1, round = 0, nextAt = 0 }
end

local function dance(d, i, style, energy, now)
    if d.energy == energy and now < d.nextAt then return end
    if d.energy and d.energy ~= energy and not d.late then -- not all at the same moment
        d.late = now + (i * 337) % 1800
    end
    if d.late and now < d.late then return end
    local dict = Looks.dictionary(style, energy)
    RequestAnimDict(dict)
    if not HasAnimDictLoaded(dict) then return end
    d.round = d.round + 1
    TaskPlayAnim(d.ped, dict, Looks.move(style, energy, i, d.female, d.round), 1.5, -1.5, -1, 1, (i * 0.37) % 1.0, false, false, false)
    d.energy, d.late, d.nextAt = energy, nil, now + 14000 + (i * 1931) % 9000
end

-- room: how many dancers may still be made. Returns how many this area has.
local function update(key, id, s, p, room, now)
    local c = crowds[key]
    if c and c.model ~= p.model then clear(key) c = nil end
    if not c then c = { peds = {}, model = p.model } crowds[key] = c end
    local sign = ('%s %s %s %s %s %s %s %s %s'):format(p.pos.x, p.pos.y, p.pos.z, p.rot.z, p.width, p.depth, p.count, s.pos.x, s.pos.y)
    if c.sign ~= sign then
        c.sign, c.where = sign, Looks.crowd(p, s.pos.x, s.pos.y)
        for i, w in ipairs(c.where) do
            w[4] = floorAt(w[1], w[2], p.pos.z)
            if c.peds[i] and DoesEntityExist(c.peds[i].ped) then stand(c.peds[i].ped, w) end
        end
    end
    -- W.fill: how full a club is, 0 to 1
    local count, energy, made = math.min(s.world and math.floor(#c.where * (W.fill or 1) + 0.5) or #c.where, room), W.energy(id), 0
    for i, d in pairs(c.peds) do
        if i > count or not DoesEntityExist(d.ped) then
            if DoesEntityExist(d.ped) then DeleteEntity(d.ped) end
            c.peds[i] = nil
        end
    end
    for i = 1, count do
        if not c.peds[i] and made < 3 then c.peds[i] = create(i, c.where[i]) made = made + 1 end -- a few at a time
        if c.peds[i] then dance(c.peds[i], i, p.model, energy, now) end
    end
    return count
end

CreateThread(function()
    while true do
        local pos, now, room, wanted = GetEntityCoords(PlayerPedId()), GetGameTimer(), C.max, {}
        for id, s in pairs(W.stations) do
            if W.prefs.crowd and W.hidden ~= id and W.here(s) and #(pos - W.vec(s.pos)) < C.range then
                local l = W.live[id]
                if id == 'draft' or l and l.now and not l.paused then quiet[id] = now end
                if quiet[id] and now - quiet[id] <= C.linger * 1000 then
                    for i, p in ipairs(s.parts) do
                        if p.kind == 'crowd' and room > 0 then
                            local key = id .. ':' .. i
                            wanted[key] = true
                            room = room - update(key, id, s, p, room, now)
                        end
                    end
                end
            end
        end
        for key in pairs(crowds) do if not wanted[key] then clear(key) end end
        Wait(next(crowds) and 250 or 900)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then for key in pairs(crowds) do clear(key) end end
end)
