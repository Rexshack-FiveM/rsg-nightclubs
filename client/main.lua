-- The state of the stations as the server sends it.
local offset = 0 -- server clock minus our own
W.defaultLooks = Station.looks()
W.draftLooks = Station.looks({ smoke = { on = true }, fire = { on = true } }) -- in the creator everything shows

function W.clock() return GetGameTimer() + offset end
-- Milliseconds the song of a station has played.
function W.position(id)
    local l = W.live[id]
    if not l or not l.now then return 0 end
    return l.paused and l.at or l.at + GetGameTimer() - l.got
end

local blips = {}
local function blip(id)
    local s, l = W.stations[id], W.live[id]
    local want = Config.Blip and s and s.blip and l and l.now ~= nil
    if want and not blips[id] then
        local b = AddBlipForCoord(s.pos.x, s.pos.y, s.pos.z)
        SetBlipSprite(b, Config.Blip.sprite)
        SetBlipColour(b, Config.Blip.colour)
        SetBlipScale(b, Config.Blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(s.label)
        EndTextCommandSetBlipName(b)
        blips[id] = b
    elseif not want and blips[id] then
        RemoveBlip(blips[id])
        blips[id] = nil
    end
end

local function setLive(id, l)
    if not W.stations[id] then return end
    l.got = GetGameTimer()
    offset = l.clock - l.got
    local old = W.live[id]
    if old and old.now and l.now and old.at ~= l.at then W.mixMoved() end
    W.live[id] = l
    blip(id)
    W.changed(id)
    if W.onLive then W.onLive(id) end
end
RegisterNetEvent('rsg-nightclubs:client:live', setLive)

RegisterNetEvent('rsg-nightclubs:client:station', function(id, station)
    local l = W.live[id]
    if blips[id] then RemoveBlip(blips[id]) blips[id] = nil end
    W.set(id, station)
    if station and l then W.live[id] = l blip(id) end
end)

local function fetch()
    local res = Callback.await('stations')
    if not res or not res.ok then return false end
    for id in pairs(W.stations) do if id ~= 'draft' then W.set(id, nil) end end
    for _, x in ipairs(res.stations) do
        W.set(x.station.id, x.station)
        if x.live then setLive(x.station.id, x.live) end
    end
    return true
end
local function start() CreateThread(function() while not fetch() do Wait(4000) end end) end
RegisterNetEvent('rsg-nightclubs:client:reload', start)
start()

exports('IsPlaying', function() return W.playing() ~= nil end)
exports('GetStation', function()
    local id = W.playing()
    local l = id and W.live[id]
    return id and { id = id, label = W.stations[id].label, song = l and l.now and l.now.title or nil, dj = l and l.dj or nil } or nil
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then for _, b in pairs(blips) do RemoveBlip(b) end end
end)
