-- The big screens inside the clubs. They are part of the building and stay blank until a script draws on them. While somebody plays a
-- song they show its video or its title, otherwise the club films of the game. Names and places come from the game's nightclub script.
local C = Config.Clubs
local TARGET = 'Club_Projector'
local MODEL = { new = 'ba_prop_club_screens_02', old = 'ba_prop_battle_club_screen' }
local LOOSE = { 'ba_prop_club_screens_01', 'ba_prop_club_screens_02' } -- both are always in the building: the script hides the ones it does not use
local AT, RADIUS = vector3(-1604.6643, -3012.5828, -80.0), 20.0
local RIG = { 'LED', 'GEO', 'RIB', 'LSER' }
local SIGN = { 'GALAXY', 'LOS', 'OMEGA', 'TECH', 'GEFANGNIS', 'MAIS', 'FUNHOUSE', 'PALACE', 'PARADISE' }
local DJ = { solomun = 'SOL', tale = 'TOU', dixon = 'DIX', madonna = 'TBM' }
local scene, hidden, playlist = nil, {}, nil
local running = false

-- The game has a film for every DJ, light rig and name of the club.
local function film(now)
    local dj = DJ[scene.dj]
    if now and now.kind == 'mix' then
        for id, tag in pairs(DJ) do for _, mix in ipairs(C.Residents[id].mixes) do if mix == now.ref then dj = tag end end end
    end
    return ('PL_%s_%s_%s'):format(dj or 'SOL', RIG[scene.looks.rig] or RIG[1], SIGN[scene.looks.sign] or SIGN[1])
end

local function tidy()
    if playlist then SetTvChannel(-1) playlist = nil end
    if IsNamedRendertargetRegistered(TARGET) then ReleaseNamedRendertarget(TARGET) end
    for _, model in ipairs(hidden) do RemoveModelHide(AT.x, AT.y, AT.z, RADIUS, joaat(model), false) end
    hidden = {}
end

local function draw(target)
    local id = 'club_' .. scene.club
    local now = W.live[id] and W.live[id].now
    local txd, tex
    if now and now.kind ~= 'mix' then txd, tex = W.picture(id) end -- the mixes of the game have no picture of their own
    if not txd then
        local want = film(now)
        if want ~= playlist then
            playlist = want
            SetTvChannelPlaylist(0, want, true)
            SetTvAudioFrontend(false)
            SetTvVolume(-100.0) -- the sound comes from the station
            SetTvChannel(0)
        end
    end
    SetTextRenderId(target)
    SetScriptGfxDrawOrder(4)
    SetScriptGfxDrawBehindPausemenu(true)
    if txd then DrawSprite(txd, tex, 0.5, 0.5, 1.0, 1.0, 0.0, 255, 255, 255, 255)
    else DrawTvChannel(0.5, 0.5, 1.0, 1.0, 0.0, 255, 255, 255, 255) end
    SetTextRenderId(GetDefaultScriptRendertargetRenderId())
end

-- Called with the scene of the club the player is in, and without one when they leave.
function W.clubScreens(s)
    scene = s
    local model = MODEL[C.Screens]
    if not s or not model or running then return end
    running = true
    CreateThread(function()
        for _, name in ipairs(LOOSE) do
            if name ~= model then
                CreateModelHide(AT.x, AT.y, AT.z, RADIUS, joaat(name), true)
                hidden[#hidden + 1] = name
            end
        end
        local hash = joaat(model)
        while scene do
            if not IsNamedRendertargetRegistered(TARGET) then RegisterNamedRendertarget(TARGET, false) end
            if not IsNamedRendertargetLinked(hash) then LinkNamedRendertarget(hash) end
            local target = GetNamedRendertargetRenderId(TARGET)
            if target and target > 0 then draw(target) Wait(0) else Wait(250) end
        end
        tidy()
        running = false
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and running then tidy() end
end)
