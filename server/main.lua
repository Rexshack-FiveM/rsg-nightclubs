-- The stations and who may use them. The other server files use the table DJ.
DJ = {
    core = exports['rsg-core'],
    stations = {},  -- [id] = checked station
    looks = {},     -- [id] = light show as the last DJ left it
    ready = false,
}
local core = DJ.core

function DJ.fail(err, ...) return { ok = false, err = err, args = { ... } } end
function DJ.notify(src, key, kind, ...) core:Notify(src, { description = L(key, ...), type = kind or 'info', icon = 'bell' }) end
function DJ.log(on, event, data) if on then core:Log('dj', event, data) end end
function DJ.staff(src) return IsPlayerAceAllowed(src, Config.Ace) and true or false end

-- A callback that runs one at a time per player and never answers with nothing.
local busy = {}
function DJ.callback(name, fn)
    Callback.register(name, function(src, ...)
        if not DJ.ready or not core:GetCitizenId(src) then return DJ.fail('err_generic') end
        busy[src] = busy[src] or {}
        if busy[src][name] then return DJ.fail('err_busy') end
        busy[src][name] = true
        local ok, res = pcall(fn, src, ...)
        if busy[src] then busy[src][name] = nil end
        if not ok then print(('^1[rsg-nightclubs] %s failed: %s^0'):format(name, res)) return DJ.fail('err_generic') end
        return res or DJ.fail('err_generic')
    end)
end
AddEventHandler('playerDropped', function() busy[source] = nil end)

function DJ.vec(p) return vector3(p.x, p.y, p.z) end
-- Metres between a player and a station (or a place in the normal world); far away when the player is in another world.
function DJ.gap(src, s)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or GetPlayerRoutingBucket(src) ~= (s.world or 0) then return math.huge end
    return #(GetEntityCoords(ped) - DJ.vec(s.pos or s))
end

-- Metres from the booth at which the station can be heard.
function DJ.reach(s)
    local far
    for _, p in ipairs(s.parts) do
        if p.kind == 'speaker' then far = math.max(far or 0, #(DJ.vec(p.pos) - DJ.vec(s.pos)) + p.radius) end
    end
    return far or Config.Sound.boothRadius
end

function DJ.mayPlay(src, s)
    if s.public or DJ.staff(src) then return true end
    if s.club then return Club.mayPlay(src, s.club) end
    local job = core:GetJob(src)
    if job and s.jobs[job.name] and (tonumber(job.grade) or 0) >= s.jobs[job.name] then return true end
    local cid = core:GetCitizenId(src)
    for _, c in ipairs(s.citizens) do if c == cid then return true end end
    return s.ace ~= nil and IsPlayerAceAllowed(src, s.ace) and true or false
end

-- What every player may know. Characters and permissions stay on the server.
function DJ.public(id)
    local s = DJ.stations[id]
    return s and { id = id, label = s.label, pos = s.pos, parts = s.parts, blip = s.blip, requests = s.requests, world = s.world }
end

function DJ.set(id, station)
    DJ.stations[id] = station
    if DJ.ready then TriggerClientEvent('rsg-nightclubs:client:station', -1, id, DJ.public(id)) end
end
function DJ.drop(id)
    DJ.stations[id], DJ.looks[id] = nil, nil
    TriggerClientEvent('rsg-nightclubs:client:station', -1, id, nil)
end

function DJ.name(src)
    local d = core:GetPlayerData(src)
    local c = d and d.charinfo
    return c and Station.text(('%s %s'):format(c.firstname or '', c.lastname or ''), 40) or '?'
end

-- The old name of this resource. Both use the same tables and commands, so they must not run together.
CreateThread(function()
    Wait(5000)
    if GetResourceState('rsg-dj') == 'started' then print('^1[rsg-nightclubs] rsg-dj is still running. Remove "ensure rsg-dj" and the folder rsg-dj, then restart the server.^0') end
end)

MySQL.ready(function()
    if Config.AutoDatabase then
        for query in LoadResourceFile(GetCurrentResourceName(), 'sql/rsg-nightclubs.sql'):gmatch('[^;]+') do
            if query:find('%S') then MySQL.query.await(query) end
        end
    end
    for _, row in ipairs(MySQL.query.await('SELECT id, data, looks FROM rsg_dj_stations') or {}) do
        local ok, raw = pcall(json.decode, row.data)
        local station, err = nil, 'not readable'
        if ok then station, err = Station.clean(raw) end
        if station then
            DJ.stations[row.id] = station
            local fine, looks = pcall(json.decode, row.looks or 'null')
            DJ.looks[row.id] = Station.looks(fine and looks or nil)
        else
            print(('^1[rsg-nightclubs] station %s in the database was skipped (%s)^0'):format(row.id, err))
        end
    end
    Club.load()
    DJ.ready = true
    TriggerClientEvent('rsg-nightclubs:client:reload', -1)
end)
