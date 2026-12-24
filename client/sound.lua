-- Sound and picture. One hidden page (html/screen.html) plays the song of the station the player hears best. Its picture is a texture
-- that every screen of the station shows, and its volume follows the speakers.
local C, D = Config.Sound, Config.Draw
local TXD, TEX = 'rsg_dj_screen', 'picture'
local dui, ready = nil, false
local playing          -- id of the station the page plays
local sentAt, sent = 0, {}
local quietSince
local res = GetCurrentResourceName()

local function createPage()
    if dui then return end
    dui = CreateDui(('https://cfx-nui-%s/html/screen.html?res=%s'):format(res, res), D.width, D.height)
    CreateThread(function()
        local txd = CreateRuntimeTxd(TXD)
        local limit = GetGameTimer() + 10000
        while not IsDuiAvailable(dui) and GetGameTimer() < limit do Wait(50) end
        Wait(250)
        CreateRuntimeTextureFromDuiHandle(txd, TEX, GetDuiHandle(dui))
        ready = true
    end)
end
local function say(message) if dui and IsDuiAvailable(dui) then SendDuiMessage(dui, json.encode(message)) end end

---------------------------------------------------------------- how loud
-- Volume 0 to 1 of a station here, whether a wall is in between, and the left-right position -1 to 1.
local function hear(s, pos, inside)
    local best, at, muffled = 0.0, nil, false
    local function speaker(p, radius)
        local gap = #(pos - W.vec(p))
        if gap >= radius then return end
        local v = Looks.falloff(gap, radius, C.curve)
        local wall = GetInteriorAtCoords(p.x + 0.0, p.y + 0.0, p.z + 0.5) ~= inside
        if wall then v = v * C.walls end
        if v > best then best, at, muffled = v, p, wall end
    end
    local any
    for _, p in ipairs(s.parts) do if p.kind == 'speaker' then any = true speaker(p.pos, p.radius) end end
    if not any then speaker(s.pos, C.boothRadius) end
    if not at then return 0.0, false, 0.0, pos end
    local to = W.vec(at) - pos
    local flat = math.sqrt(to.x * to.x + to.y * to.y)
    local pan = 0.0
    if flat > 1.0 then
        local h = math.rad(GetGameplayCamRot(2).z)
        pan = (to.x * math.cos(h) + to.y * math.sin(h)) / flat * math.min(1.0, flat / 8.0) * 0.7
    end
    return best, muffled, pan, W.vec(at)
end

local function active(id) -- something to hear or see
    local l = W.live[id]
    return l and (l.now or l.dj) and id ~= 'draft' and W.hidden ~= id
end

local function choose(pos, inside)
    local best, score, volume, muffled, pan, from = nil, 0.0, 0.0, false, 0.0, nil
    for id, s in pairs(W.stations) do
        if active(id) and W.here(s) and #(pos - W.vec(s.pos)) < Config.Radius + 130.0 then
            local v, m, p, f = hear(s, pos, inside)
            local points = id == playing and v * 1.15 or v -- no switching back and forth between two parties
            if points > score then best, score, volume, muffled, pan, from = id, points, v, m, p, f end
        end
    end
    return best, volume, muffled, pan, from
end

---------------------------------------------------------------- what the page has to do
local function sendState(id)
    local l = W.live[id]
    local n = l and l.now
    say({ a = 'state', station = id, label = W.stations[id] and W.stations[id].label, calm = W.prefs.calm, video = W.prefs.video and W.hasScreens(id), song = n and {
        token = n.token, kind = n.kind, ref = n.ref, title = n.title, by = n.by, art = n.art, len = n.len, paused = l.paused, at = W.position(id) / 1000 } or nil,
        words = { by = L('screen_by'), idle = L('screen_idle') } })
    sentAt = GetGameTimer()
end
local function stop()
    if not playing then return end
    playing, sent = nil, {}
    W.playMix()
    say({ a = 'stop' })
end
function W.changed(id) if id == playing then sendState(id) end end
function W.forget(id) if id == playing then stop() end end

function W.hasScreens(id)
    local s = W.stations[id]
    if not s then return false end
    if s.screens == nil then
        s.screens = s.world ~= nil and Config.Clubs.Screens and true or false -- the clubs have screens of their own, see client/screens.lua
        for _, p in ipairs(s.parts) do if p.kind == 'screen' or p.kind == 'tv' then s.screens = true end end
    end
    return s.screens
end
-- The texture for the screens of a station, when it shows that station.
function W.picture(id) if ready and id == playing and W.prefs.video then return TXD, TEX end end
function W.playing() return playing end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local id, volume, muffled, pan, from = choose(pos, GetInteriorFromEntity(ped))
        local now = GetGameTimer()
        if id then
            quietSince = nil
            if id ~= playing then
                createPage()
                stop()
                playing = id
            end
            if now - sentAt > 1000 or sentAt > now then sendState(id) end -- also when nothing changed: a page that was still loading gets it now
            local l = W.live[id]
            volume = volume * l.volume / 100 * W.prefs.volume / 100
            if IsPedInAnyVehicle(ped, false) then volume = volume * C.vehicle muffled = true end
            if W.prefs.mute or IsPauseMenuActive() then volume = 0.0 end
            W.playMix(id, l, volume, from, pos)
            volume, pan = math.floor(volume * 200 + 0.5) / 200, math.floor(pan * 20 + 0.5) / 20
            if sent.v ~= volume or sent.p ~= pan or sent.m ~= muffled or now - (sent.at or 0) > 1000 then
                sent = { v = volume, p = pan, m = muffled, at = now }
                say({ a = 'volume', v = volume, pan = pan, wall = muffled })
            end
        elseif playing then
            W.playMix()
            quietSince = quietSince or now
            if now - quietSince > 3000 then stop() else say({ a = 'volume', v = 0, pan = 0, wall = false }) end
        end
        Wait(id and C.update or playing and 250 or 700)
    end
end)

RegisterNetEvent('rsg-nightclubs:client:sound', function(id, name)
    W.hype(id)
    if id ~= playing or W.prefs.mute then return end
    say({ a = 'sound', name = name, v = Config.Soundboard.volume })
end)

-- The page tells how long a song is, that it ended, or that it does not play.
RegisterNUICallback('report', function(data, cb)
    cb({})
    if type(data) ~= 'table' or type(data.what) ~= 'string' or data.station ~= playing or not playing then return end
    local l = W.live[playing]
    if not l or not l.now or l.now.token ~= data.token then return end
    if data.what == 'failed' then print(('[rsg-nightclubs] "%s" does not play: %s'):format(l.now.title, tostring(data.value))) end
    if data.what == 'length' and l.now.len > 0 then return end
    Callback.await('report', playing, data.token, data.what, data.value)
end)

---------------------------------------------------------------- the televisions of the game: they show what is drawn on "tvscreen"
local linked = {}
function W.linkTv(hash)
    if not IsNamedRendertargetRegistered('tvscreen') then RegisterNamedRendertarget('tvscreen', false) end
    if not IsNamedRendertargetLinked(hash) then LinkNamedRendertarget(hash) end
    linked[hash] = true
end
function W.drawTv(txd, tex)
    if not next(linked) or not IsNamedRendertargetRegistered('tvscreen') then return end
    SetTextRenderId(GetNamedRendertargetRenderId('tvscreen'))
    SetScriptGfxDrawOrder(4)
    if txd then DrawSprite(txd, tex, 0.5, 0.5, 1.0, 1.0, 0.0, 255, 255, 255, 255) else DrawRect(0.5, 0.5, 1.0, 1.0, 8, 10, 14, 255) end
    SetTextRenderId(GetDefaultScriptRendertargetRenderId())
end

AddEventHandler('onResourceStop', function(name)
    if name ~= res then return end
    if dui then DestroyDui(dui) end
    if next(linked) and IsNamedRendertargetRegistered('tvscreen') then ReleaseNamedRendertarget('tvscreen') end
end)
