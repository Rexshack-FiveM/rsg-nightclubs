-- Dancing for players: alone, where hitting the beat makes the dance wilder, or with a partner. The partner part is agreed on the server.
local C = Config.Dance
local SOLO, PAIR = 'anim@amb@nightclub@mini@dance@dance_solo@%s@', 'anim@amb@nightclub@mini@dance@dance_paired@dance_%s@'
local STYLES = { 'male@var_a', 'male@var_b', 'female@var_a', 'female@var_b', 'beach_boxing', 'jumper', 'sand_trip', 'shuffle', 'techno_karate', 'techno_monkey' }
local UNARMED = joaat('WEAPON_UNARMED')
local dancing = nil -- 'solo' or 'pair'
local offer = 0     -- time until which a dance can be accepted

local function lookup(name, key) AddTextEntry(name, L(key)) end
lookup('RSG_DJ_DANCE', 'dance_help') -- as one entry, because pieces of text may only be 99 bytes long
lookup('RSG_DJ_PAIR', 'dance_pair_help')
local function help(name)
    BeginTextCommandDisplayHelp(name)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function able()
    local ped = PlayerPedId()
    return not (IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedSwimming(ped) or LocalPlayer.state.rsg_cuffed) and ped or nil
end
local function music()
    local l = W.playing() and W.live[W.playing()]
    return l and l.now and not l.paused or false
end
local function load(dict)
    RequestAnimDict(dict)
    local limit = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < limit do Wait(10) end
    return HasAnimDictLoaded(dict)
end
-- While dancing the keys belong to the dance. Looking around, the camera, the target, talking and the menus stay.
local KEEP = { 0, 1, 2, 19, 199, 200, 245, 249 }
local function keys()
    DisableAllControlActions(0)
    for _, k in ipairs(KEEP) do EnableControlAction(0, k, true) end
end
local function pressed(c) return not IsNuiFocused() and IsDisabledControlJustPressed(0, c) end
local function held(c) return not IsNuiFocused() and IsDisabledControlPressed(0, c) end

---------------------------------------------------------------- the meter at the bottom of the screen
local function write(x, y, scale, s)
    SetTextFont(4)
    SetTextScale(0.0, scale)
    SetTextColour(255, 255, 255, 235)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(s)
    EndTextCommandDisplayText(x, y)
end
local function meter(d)
    local x, y, w = 0.5, 0.93, 0.18
    DrawRect(x, y - 0.012, w + 0.012, 0.062, 12, 15, 20, 190)
    write(x, y - 0.041, 0.34, L('dance_style', d.style, #STYLES) .. '   ' .. L(('energy_%s'):format(({ 'low', 'med', 'high' })[d.level])))
    for i = 0, 2 do -- three parts: calm, lively, wild
        local part = math.max(0.0, math.min(1.0, d.power * 3 - i))
        local left = x - w / 2 + i * w / 3
        DrawRect(left + w / 6, y, w / 3 - 0.003, 0.010, 60, 66, 78, 230)
        if part > 0.0 then DrawRect(left + 0.0015 + (w / 3 - 0.003) * part / 2, y, (w / 3 - 0.003) * part, 0.010, 96, 165, 250, 255) end
    end
    local beat = W.beat(W.playing())
    if beat then -- two marks meet in the middle on the beat
        local gap = (1.0 - beat % 1.0) * w / 2
        DrawRect(x - gap, y + 0.012, 0.002, 0.010, 255, 255, 255, 220)
        DrawRect(x + gap, y + 0.012, 0.002, 0.010, 255, 255, 255, 220)
        DrawRect(x, y + 0.012, 0.004, 0.010, 251, 146, 60, 255)
    end
    if d.saidAt and GetGameTimer() - d.saidAt < 350 then write(x + w / 2 + 0.016, y - 0.022, 0.55, d.said) end
end

---------------------------------------------------------------- alone
-- A press counts when it is on the beat. For songs whose beat the game does not know, it counts when the presses are even.
local function hit(d, now)
    local off = W.offBeat()
    if off then return off <= C.window end
    local gap = now - (d.lastPress or 0)
    d.lastPress = now
    if gap < 250 or gap > 2200 then d.even = nil return nil end -- the first one, or a pause
    local even = d.even and math.abs(gap - d.even) <= d.even * 0.16
    d.even = d.even and even and d.even + (gap - d.even) * 0.3 or gap
    return even
end

local function solo(ped)
    local d = { style = IsPedMale(ped) and 1 or 3, power = 0.1, level = 1, lastHit = 0 }
    local clip, dict, playedAt
    SetCurrentPedWeapon(ped, UNARMED, true)
    local silent
    while dancing == 'solo' do
        local now = GetGameTimer()
        if not able() or ped ~= PlayerPedId() then break end
        if music() then silent = nil else silent = silent or now if now - silent > 5000 then break end end
        keys()
        if pressed(73) then break end -- X
        if pressed(44) then d.style = (d.style - 2) % #STYLES + 1 elseif pressed(38) then d.style = d.style % #STYLES + 1 end -- Q, E
        if pressed(22) then -- Space
            local good = hit(d, now)
            if good ~= nil then
                d.power = math.max(0.0, math.min(1.0, d.power + (good and C.hit or -C.miss)))
                d.said, d.saidAt = good and '+' or '-', now
                if good then d.lastHit = now end
            end
        end
        if now - d.lastHit > 2500 then d.power = math.max(0.0, d.power - C.decay * GetFrameTime()) end
        d.level = d.power < 0.34 and 1 or d.power < 0.67 and 2 or 3
        local side = held(34) and '_left' or held(35) and '_right' or '_center' -- A, D
        local high = held(32) and '_up' or held(33) and '_down' or '' -- W, S
        local wantDict = SOLO:format(STYLES[d.style])
        local want = ({ 'low', 'med', 'high' })[d.level] .. side .. high
        if want ~= clip or wantDict ~= dict then
            RequestAnimDict(wantDict)
            if HasAnimDictLoaded(wantDict) and now - (playedAt or 0) > 300 then
                if dict and dict ~= wantDict then RemoveAnimDict(dict) end
                TaskPlayAnim(ped, wantDict, want, 2.0, -2.0, -1, 1, 0.0, false, false, false)
                clip, dict, playedAt = want, wantDict, now
            end
        elseif now - playedAt > 1500 and not IsEntityPlayingAnim(ped, dict, clip, 3) then
            break -- pushed over, or another animation took over
        end
        meter(d)
        help('RSG_DJ_DANCE')
        Wait(0)
    end
    if clip then StopAnimTask(ped, dict, clip, 2.0) RemoveAnimDict(dict) end
    ClearHelp(true)
    if dancing == 'solo' then dancing = nil end
end

function W.dance()
    if dancing == 'solo' then dancing = nil return end
    if dancing or W.page() then return end
    if not music() then return W.notify('dance_none', 'error') end
    local ped = able()
    if not ped then return W.notify('dance_cant', 'error') end
    dancing = 'solo'
    CreateThread(function() solo(ped) end)
end

---------------------------------------------------------------- with a partner
local function ask(target)
    if dancing then return end
    if not able() then return W.notify('dance_cant', 'error') end
    CreateThread(function()
        local res = Callback.await('dance_ask', target)
        if res and res.ok then W.notify('dance_asked', 'info', res.name) else W.notify(res and res.err or 'err_generic', 'error') end
    end)
end

RegisterNetEvent('rsg-nightclubs:client:danceOffer', function(name, seconds)
    local mine = GetGameTimer() + seconds * 1000
    offer = mine
    W.notify('dance_offer', 'info', name)
    CreateThread(function()
        while offer == mine and GetGameTimer() < mine do
            if not IsNuiFocused() and (IsControlJustPressed(0, 246) or IsDisabledControlJustPressed(0, 246)) then -- Y
                offer = 0
                local res = Callback.await('dance_accept')
                if not res or not res.ok then W.notify(res and res.err or 'err_generic', 'error') end
            end
            Wait(0)
        end
    end)
end)

-- role: 'a' or 'b'. at, heading: the middle between the two, the same for both.
RegisterNetEvent('rsg-nightclubs:client:dancePair', function(role, style, at, heading)
    offer = 0
    local ped = able()
    if not ped then return TriggerServerEvent('rsg-nightclubs:server:danceStop') end
    if W.page() then W.close() end
    dancing = 'pair'
    CreateThread(function()
        local dict, clip = PAIR:format(style), ('ped_%s_dance_idle'):format(role)
        if not load(dict) or dancing ~= 'pair' then
            if dancing == 'pair' then dancing = nil end
            return TriggerServerEvent('rsg-nightclubs:server:danceStop')
        end
        SetCurrentPedWeapon(ped, UNARMED, true)
        local spot = GetAnimInitialOffsetPosition(dict, clip, at.x, at.y, at.z, 0.0, 0.0, heading, 0.0, 2)
        local turn = GetAnimInitialOffsetRotation(dict, clip, at.x, at.y, at.z, 0.0, 0.0, heading, 0.0, 2)
        if #(spot - at) < 3.0 then
            local found, ground = GetGroundZFor_3dCoord(spot.x, spot.y, at.z + 0.6, false)
            SetEntityCoordsNoOffset(ped, spot.x, spot.y, found and math.abs(ground + 1.0 - at.z) < 0.7 and ground + 1.0 or at.z, false, false, false)
            SetEntityHeading(ped, turn.z)
        end
        TaskPlayAnim(ped, dict, clip, 2.0, -2.0, -1, 1, 0.0, false, false, false)
        local began = GetGameTimer()
        while dancing == 'pair' do
            if not able() or pressed(73) or GetGameTimer() - began > 1500 and not IsEntityPlayingAnim(ped, dict, clip, 3) then break end
            keys()
            help('RSG_DJ_PAIR')
            Wait(0)
        end
        StopAnimTask(ped, dict, clip, 2.0)
        RemoveAnimDict(dict)
        ClearHelp(true)
        if dancing == 'pair' then dancing = nil TriggerServerEvent('rsg-nightclubs:server:danceStop') end
    end)
end)
RegisterNetEvent('rsg-nightclubs:client:danceEnd', function() if dancing == 'pair' then dancing = nil W.notify('dance_over') end end)

RegisterCommand(Config.Commands.dance, function(_, args)
    if IsNuiFocused() or IsPauseMenuActive() then return end
    local id = math.tointeger(tonumber(args and args[1]))
    if id then ask(id) else W.dance() end
end, false)

local function target()
    if not Config.UseTarget or GetResourceState('rsg-target') ~= 'started' then return end
    exports['rsg-target']:addGlobalPlayer({ {
        name = 'rsg_dj_dance', label = L('dance_ask'), icon = 'fa-solid fa-circle', distance = C.askDistance,
        canInteract = function() return not dancing and music() end,
        onSelect = function(data) ask(GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))) end,
    } })
end
CreateThread(target)
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then target() end end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and dancing then ClearPedTasks(PlayerPedId()) end
end)
