-- The pages: the DJ page and everybody's own sound settings. The page only asks; the server checks everything.
local GENERIC = { ok = false, err = 'err_generic' }
local page = nil     -- 'dj', 'sound' or 'creator'
local station = nil  -- id of the station whose page is open
local typing = false
local DICT, CLIP = 'anim@amb@nightclub@djs@dixon@', 'dixn_dance_cntr_open_dix'
local dancing = false

local function focus(on)
    SetNuiFocus(on, on)
    SetNuiFocusKeepInput(on)
end
W.focus = focus
function W.page() return page end

local function dance(on)
    if on == dancing or on and not Config.Animation then return end
    dancing = on
    local ped = PlayerPedId()
    if not on then return StopAnimTask(ped, DICT, CLIP, 2.0) end
    CreateThread(function()
        RequestAnimDict(DICT)
        local limit = GetGameTimer() + 3000
        while not HasAnimDictLoaded(DICT) and GetGameTimer() < limit do Wait(20) end
        if dancing and HasAnimDictLoaded(DICT) and not IsPedInAnyVehicle(ped, false) then TaskPlayAnim(ped, DICT, CLIP, 3.0, -3.0, -1, 1, 0.0, false, false, false) end
        RemoveAnimDict(DICT)
    end)
end

local function close()
    if not page then return end
    if page == 'dj' then TriggerServerEvent('rsg-nightclubs:server:close') end
    if page == 'creator' and W.creatorClosed then W.creatorClosed() end
    page, station, typing, W.busy = nil, nil, false, false
    dance(false)
    focus(false)
    SendNUIMessage({ action = 'close' })
end
W.close = close
RegisterNetEvent('rsg-nightclubs:client:close', close)

function W.show(name, message)
    page, W.busy, typing = name, true, false
    focus(true)
    message.labels, message.prefs = LocaleTable(), W.prefs
    SendNUIMessage(message)
    CreateThread(function()
        while page == name do
            if not W.placing then
                DisableAllControlActions(0)
                EnableControlAction(0, 249, true) -- push to talk
            end
            if IsEntityDead(PlayerPedId()) then close() end
            Wait(0)
        end
    end)
end

RegisterNUICallback('close', function(_, cb) cb({ ok = true }) close() end)
-- While a text box has the cursor the game gets no keys.
RegisterNUICallback('typing', function(data, cb)
    cb({})
    typing = type(data) == 'table' and data.on == true
    if page and not W.placing then SetNuiFocusKeepInput(not typing) end
end)

---------------------------------------------------------------- the DJ page
local function liveFor(id)
    local l = W.live[id]
    if not l then return { looks = W.defaultLooks, volume = Config.Sound.volume } end
    return { now = l.now, at = W.position(id) / 1000, paused = l.paused, volume = l.volume, looks = l.looks, dj = l.dj }
end
function W.onLive(id) if page == 'dj' and station == id then SendNUIMessage({ action = 'live', live = liveFor(id) }) end end
RegisterNetEvent('rsg-nightclubs:client:details', function(id, details)
    if page ~= 'dj' or station ~= id then return end
    dance(details.mine)
    SendNUIMessage({ action = 'details', details = details })
end)

function W.open(id)
    if page or IsNuiFocused() or IsPauseMenuActive() or not W.here(W.stations[id]) or IsPedInAnyVehicle(PlayerPedId(), false) then return end
    local res = Callback.await('open', id)
    if not res or not res.ok then return W.notify(res and res.err or 'err_generic', 'error') end
    if page or IsNuiFocused() or not W.stations[id] then return TriggerServerEvent('rsg-nightclubs:server:close') end
    station = id
    local parts, crowd = {}, false
    for i, p in ipairs(W.stations[id].parts) do
        if p.kind == 'crowd' then crowd = true end
        if p.kind == 'light' or p.kind == 'laser' or p.kind == 'smoke' or p.kind == 'fire' then parts[#parts + 1] = { i = i, kind = p.kind } end
    end
    W.show('dj', { action = 'dj', label = res.label, details = res.details, live = liveFor(id), search = res.search, mixes = res.mixes, files = res.files, crowd = crowd, sounds = res.sounds, hosts = res.hosts, emitters = parts,
        presets = Station.presets, distance = Config.LeaveDistance })
    dance(res.details.mine)
end

local ASKS = { take = 0, leave = 0, add = 2, next = 0, pause = 1, seek = 1, volume = 1, mode = 2, remove = 1, clear = 0, move = 2, playnow = 1, looks = 1, sound = 1,
    search = 2, popular = 0, answer = 2, playlists = 0, playlist = 3, queuelist = 1 }
for name, count in pairs(ASKS) do
    RegisterNUICallback(name, function(data, cb)
        if page ~= 'dj' or type(data) ~= 'table' then return cb(GENERIC) end
        if name == 'take' then return cb(Callback.await('take', station) or GENERIC) end
        if count == 0 then return cb(Callback.await(name) or GENERIC) end
        cb(Callback.await(name, data.a, data.b, data.c) or GENERIC)
    end)
end
RegisterNUICallback('request', function(data, cb)
    if page ~= 'dj' or type(data) ~= 'table' then return cb(GENERIC) end
    cb(Callback.await('request', station, data.a) or GENERIC)
end)

---------------------------------------------------------------- everybody's own settings
RegisterNUICallback('prefs', function(data, cb)
    cb({ ok = true })
    if not page or type(data) ~= 'table' then return end
    local v = tonumber(data.volume)
    if v and v >= 0 and v <= 100 then W.prefs.volume = math.floor(v) end
    for _, k in ipairs({ 'video', 'lights', 'crowd', 'calm', 'mute' }) do if type(data[k]) == 'boolean' then W.prefs[k] = data[k] end end
    W.savePrefs()
    if W.playing() then W.changed(W.playing()) end
end)
RegisterNUICallback('dance', function(_, cb)
    cb({ ok = true })
    if not page then return end
    close()
    W.dance()
end)
RegisterCommand(Config.Commands.sound, function()
    if page or IsNuiFocused() or IsPauseMenuActive() then return end
    local id = W.playing()
    W.show('sound', { action = 'sound', label = id and W.stations[id] and W.stations[id].label or false, live = id and liveFor(id) or false })
end, false)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and page then dance(false) focus(false) end
end)
