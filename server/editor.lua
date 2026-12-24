-- The station creator for staff. Every request checks the permission again.
local core = DJ.core

local function guarded(name, fn)
    DJ.callback(name, function(src, ...)
        if not DJ.staff(src) then return DJ.fail('err_staff') end
        return fn(src, ...)
    end)
end
local function log(src, event, title, id, s)
    DJ.log(Config.LogEdit, event, { src = src, title = title, level = 'admin', fields = { { name = 'Station', value = s.label }, { name = 'Id', value = id }, { name = 'Parts', value = tostring(#s.parts) } } })
end

guarded('ed_list', function()
    local list, jobs = {}, {}
    for id, s in pairs(DJ.stations) do
        if not s.club then list[#list + 1] = { id = id, label = s.label, pos = s.pos, parts = s.parts, jobs = s.jobs, citizens = s.citizens, ace = s.ace, public = s.public, requests = s.requests, blip = s.blip, playing = Live.playing(id) } end
    end
    for name, job in pairs(core:GetJobs() or {}) do
        local grades = {}
        for grade, label in pairs(job.grades or {}) do grades[#grades + 1] = { grade = tonumber(grade), label = type(label) == 'table' and label.label or tostring(label) } end
        table.sort(grades, function(a, b) return a.grade < b.grade end)
        jobs[#jobs + 1] = { name = name, label = job.label or name, grades = grades }
    end
    table.sort(jobs, function(a, b) return a.label < b.label end)
    return { ok = true, stations = list, jobs = jobs }
end)

-- Stations of the clubs belong to their owners.
local function own(id)
    local s = type(id) == 'string' and DJ.stations[id]
    return s and not s.club and s or nil
end
local function save(src, id, raw)
    local old = own(id)
    if id and not old then return DJ.fail('err_generic') end
    local s, err = Station.clean(raw)
    if not s then return DJ.fail(err) end
    local jobs = core:GetJobs() or {}
    for job in pairs(s.jobs) do if not jobs[job] then return DJ.fail('err_job') end end
    if not old then repeat id = ('dj_%x%04x'):format(os.time(), math.random(0, 0xffff)) until not DJ.stations[id] end
    if not MySQL.update.await('INSERT INTO rsg_dj_stations (id, data, updated) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE data = VALUES(data), updated = VALUES(updated)', { id, json.encode(s), os.time() }) then
        return DJ.fail('err_generic')
    end
    DJ.looks[id] = DJ.looks[id] or Station.looks()
    DJ.looks[id].own = {} -- the part numbers may have changed
    MySQL.update('UPDATE rsg_dj_stations SET looks = ? WHERE id = ?', { json.encode(DJ.looks[id]), id })
    DJ.set(id, s)
    Live.changed(id)
    log(src, old and 'change' or 'add', old and 'DJ station changed' or 'DJ station made', id, s)
    return { ok = true, id = id }
end
guarded('ed_save', save)

-- A place where the game has decks, see shared/places.lua.
guarded('ed_ready', function(src, key, public)
    local known = false
    for _, k in ipairs(Places.order) do known = known or k == key end
    if not known then return DJ.fail('err_generic') end
    for _, s in pairs(DJ.stations) do if not s.club and Places.at(s.pos, 3.0) == key then return DJ.fail('err_place_on') end end
    return save(src, false, Places.station(key, L('place_' .. key), public))
end)

guarded('ed_remove', function(src, id)
    local s = own(id)
    if not s then return DJ.fail('err_generic') end
    if not MySQL.update.await('DELETE FROM rsg_dj_stations WHERE id = ?', { id }) then return DJ.fail('err_generic') end
    Live.changed(id, true)
    DJ.drop(id)
    log(src, 'remove', 'DJ station removed', id, s)
    return { ok = true }
end)

guarded('ed_goto', function(src, id)
    local s = own(id)
    if not s then return DJ.fail('err_generic') end
    if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Grace(src, 10) end
    local x, y = s.pos.x, s.pos.y
    for _, p in ipairs(s.parts) do
        if p.kind == 'booth' and p.model == '' then -- equipment of the building: behind it, not in it
            local h = math.rad(p.rot.z)
            x, y = x - math.sin(h), y + math.cos(h)
        end
    end
    SetEntityCoords(GetPlayerPed(src), x, y, s.pos.z + 1.0, false, false, false, false)
    log(src, 'goto', 'Staff went to a DJ station', id, s)
    return { ok = true }
end)

-- The character of a player in the game, for the list of who may play.
guarded('ed_citizen', function(_, player)
    player = math.tointeger(tonumber(player))
    local cid = player and core:GetCitizenId(player)
    return cid and { ok = true, citizen = cid, name = DJ.name(player) } or DJ.fail('err_player')
end)

RegisterCommand(Config.Commands.creator, function(src)
    if src == 0 then return print('Use this command in game.') end
    if not DJ.staff(src) then return DJ.notify(src, 'err_staff', 'error') end
    if GetPlayerRoutingBucket(src) ~= 0 then return DJ.notify(src, 'err_inside', 'error') end
    TriggerClientEvent('rsg-nightclubs:client:creator', src)
end, false)
