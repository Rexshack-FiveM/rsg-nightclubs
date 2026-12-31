-- Nightclubs owned by players: the doors in the street, the club inside and the posters. Everything a player sees is made by
-- their own game; the server says which club, how it looks and who may do what.
local C = Config.Clubs
if not C.Enabled then return end
local GENERIC = { ok = false, err = 'err_generic' }
local clubs = {}        -- [club] = { label, owner, open, dj, role }, or false when it is for sale
local blips, doors = {}, {}
local here              -- the club this player is in: what the server sent as the scene
local last, moving      -- the club whose door leads back; true while the player is being moved
local zones, peds = {}, {}
local targeted = {}     -- [name of a ped] = the ped rsg-target knows
local remove, spawn     -- further down
local before            -- parts of the interior as they were before we changed them
local poster, posterBlip
local current           -- the club the open page is about

local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end
local function ground(v) return vector3(v.x, v.y, v.z + 1.0) end
local function help(key, ...)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key, ...))
    EndTextCommandDisplayHelp(0, false, true, -1)
end
local function wait(ms, ready)
    local limit = GetGameTimer() + ms
    while not ready() and GetGameTimer() < limit do Wait(20) end
    return ready()
end
local function loadModel(name)
    local hash = joaat(name)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then return end
    RequestModel(hash)
    return wait(6000, function() return HasModelLoaded(hash) end) and hash or nil
end
local function loadDict(dict)
    if not DoesAnimDictExist(dict) then return false end
    RequestAnimDict(dict)
    return wait(4000, function() return HasAnimDictLoaded(dict) end)
end

---------------------------------------------------------------- the street: blips, posters on the building, doors
local POSTERS = { solomun = 'solomun', tale = 'taleofus', dixon = 'dixon', madonna = 'madonna' }
local function ipl(name, on)
    if on == (IsIplActive(name) and true or false) then return end
    if on then RequestIpl(name) else RemoveIpl(name) end
end
-- The name on the map of a club with an owner.
local function named(label, owner)
    return C.BlipOwner and owner and C.BlipOwner:format(label, (owner:gsub('~', ''))) or label
end
local function street()
    for _, key in ipairs(Clubs.order) do
        local club, c = Clubs[key], clubs[key]
        if c ~= nil then
            ipl(('ba_case%s_forsale'):format(club.case), not c)
            for id, name in pairs(POSTERS) do ipl(('ba_case%s_%s'):format(club.case, name), c and c.dj == id or false) end
        end
        if blips[key] then RemoveBlip(blips[key]) blips[key] = nil end
        if C.Blip and c ~= nil then
            local b = AddBlipForCoord(club.out.x, club.out.y, club.out.z)
            SetBlipSprite(b, C.Blip.sprite)
            SetBlipScale(b, C.Blip.scale)
            SetBlipColour(b, not c and C.Blip.forSale or c.role and C.Blip.mine or C.Blip.other)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(c and named(c.label, c.owner) or L('club_for_sale'))
            EndTextCommandSetBlipName(b)
            blips[key] = b
        end
    end
end

local function knock(key)
    if W.page() or IsNuiFocused() or IsPauseMenuActive() or here or moving or IsPedInAnyVehicle(PlayerPedId(), false) then return end
    local res = Callback.await('club_door', key)
    if not res or not res.ok then return W.notify(res and res.err or 'err_generic', 'error') end
    if W.page() or IsNuiFocused() or here or moving then return end
    current = key
    W.show('clubdoor', { action = 'clubdoor', club = res })
end

-- What can be chosen at a door, at the doorman or, without him, at the door itself.
local function doorOptions(key)
    return {
        { name = 'club_door', label = L('club_door'), icon = 'fa-solid fa-door-open', distance = C.DoorDistance, canInteract = function() return not here and not W.busy end, onSelect = function() CreateThread(function() knock(key) end) end },
        { name = 'club_poster', label = L('poster_put'), icon = 'fa-solid fa-scroll', distance = C.DoorDistance, canInteract = function() return poster ~= nil and poster.stop == key and not W.busy end, onSelect = function() CreateThread(function() W.poster() end) end },
    }
end
local function targetPed(name, options) -- once for every ped, and again after a restart of rsg-target
    local ped = peds[name] and peds[name][1]
    if not ped or targeted[name] == ped or not useTarget() then return end
    targeted[name] = ped
    exports['rsg-target']:addLocalEntity(ped, options())
end
local function doorman(key, pos)
    local name, at = 'door_' .. key, Clubs[key].npc
    if not C.Npc or not C.Npc.Door or not at then return end
    local near, ped = #(pos - ground(at)) < C.Npc.Range, peds[name] and peds[name][1]
    if ped and (not near or not DoesEntityExist(ped)) then remove(name) ped = nil end
    if near and not ped then
        ped = spawn(name, C.Npc.Door, at)
        if ped then TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_GUARD_STAND', 0, false) end
    end
    targetPed(name, function() return doorOptions(key) end)
end
local function addDoors()
    local target = useTarget()
    for _, key in ipairs(Clubs.order) do
        if peds['door_' .. key] then -- the doorman takes the place of the door
            if doors[key] and target then exports['rsg-target']:removeZone(doors[key]) end
            doors[key] = nil
        elseif target and not doors[key] then
            doors[key] = exports['rsg-target']:addSphereZone({ coords = ground(Clubs[key].out), radius = 1.6, name = 'rsg-nightclubs:door_' .. key, options = doorOptions(key) })
        end
    end
end

RegisterNetEvent('rsg-nightclubs:client:clubs', function(map) clubs = map street() end)
CreateThread(function()
    while true do
        local res = Callback.await('clubs')
        if res and res.ok then clubs = res.clubs street() break end
        Wait(4000)
    end
end)

---------------------------------------------------------------- posters
local BOARD, BRUSH = 'prop_cd_paper_pile1', 'amb@world_human_maid_clean@'
RegisterNetEvent('rsg-nightclubs:client:posters', function(run)
    poster = run
    if posterBlip then RemoveBlip(posterBlip) posterBlip = nil end
    if not run then return end
    local out = Clubs[run.stop].out
    posterBlip = AddBlipForCoord(out.x, out.y, out.z)
    SetBlipSprite(posterBlip, 1)
    SetBlipColour(posterBlip, 5)
    SetBlipRoute(posterBlip, true)
    W.notify('posters_next', 'info', run.n, run.of, Clubs[run.stop].area)
end)
function W.poster()
    if not poster or W.busy or here then return end
    W.busy = true
    local ped, run = PlayerPedId(), poster
    TaskTurnPedToFaceCoord(ped, Clubs[run.stop].out.x, Clubs[run.stop].out.y, Clubs[run.stop].out.z, 600)
    local paper = loadModel(BOARD)
    local prop = paper and CreateObject(paper, 0.0, 0.0, 0.0, false, false, false) or 0
    if prop ~= 0 then
        SetEntityCollision(prop, false, false)
        AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
    end
    if paper then SetModelAsNoLongerNeeded(paper) end
    if loadDict(BRUSH) then TaskPlayAnim(ped, BRUSH, 'base', 4.0, -4.0, 4500, 1, 0.0, false, false, false) end
    Wait(4500)
    if prop ~= 0 then DeleteEntity(prop) end
    RemoveAnimDict(BRUSH)
    W.busy = false
    if IsEntityDead(ped) or poster ~= run then return end
    local res = Callback.await('club_poster')
    if not res or not res.ok then W.notify(res and res.err or 'err_generic', 'error') end
end

---------------------------------------------------------------- the interior
local function interior() return GetInteriorAtCoords(Clubs.centre.x, Clubs.centre.y, Clubs.centre.z) end
local function number(name, n) return ('Int01_ba_%s%02d'):format(name, n) end

-- Every part of the building this resource switches, and whether a club has it.
local function sets(looks, security)
    local out = {}
    for i = 1, C.Looks.sign.count do out[number('clubname_', i)] = looks.sign == i end
    for i = 1, C.Looks.style.count do
        out[number('Style', i)] = looks.style == i
        out[number('style', i) .. '_podium'] = looks.style == i
    end
    for i = 1, C.Looks.decks.count do out[number('dj', i)] = looks.decks == i end
    for tint = 1, 4 do for rig = 1, 4 do out[('DJ_%02d_Lights_%02d'):format(tint, rig)] = looks.tint == tint and looks.rig == rig end end
    out.Int01_ba_equipment_setup = true
    out.Int01_ba_equipment_upgrade = looks.equipment > 0
    out.Int01_ba_security_upgrade = security
    out.Int01_ba_dry_ice = looks.ice == 2
    for _, name in ipairs({ 'bar_content', 'booze_01', 'booze_02', 'booze_03' }) do out['Int01_ba_' .. name] = true end
    for _, name in ipairs({ 'Worklamps', 'Clutter', 'deliverytruck', 'lightgrid_01' }) do out['Int01_ba_' .. name] = false end
    out.light_rigs_off = false
    out.Int01_ba_Screen, out.int01_ba_lights_screen = false, C.Screens == 'old' -- the older big screens: without and with a light rig
    return out
end
local function dress(want)
    local id, changed = interior(), false
    if id == 0 then return end
    for name, on in pairs(want) do
        local is = IsInteriorEntitySetActive(id, name) and true or false
        if is ~= on then
            changed = true
            if on then ActivateInteriorEntitySet(id, name) else DeactivateInteriorEntitySet(id, name) end
        end
    end
    if changed then RefreshInterior(id) end
end
local function wear()
    local want, id = sets(here.looks, here.security), interior()
    if id == 0 then return end
    if not before then
        before = {}
        for name in pairs(want) do before[name] = IsInteriorEntitySetActive(id, name) and true or false end
    end
    dress(want)
end
local function undress()
    if before then dress(before) end
    before = nil
end

---------------------------------------------------------------- the people who work there
local BAR = 'anim@amb@nightclub@mini@drinking@bar@player_bartender@base'
local RESIDENTS = { -- models, dictionary and clips as the game's own nightclub uses them
    solomun = { dict = 'solomun', people = { { 'ig_sol', '_sol', 0.0 } }, clips = { 'sol_idle_ctr_mid_a', 'sol_idle_ctr_mid_c', 'sol_dance_l', 'sol_idle_ctr_mid_d', 'sol_dance_g', 'sol_idle_ctr_wide_b', 'sol_dance_c', 'sol_sync_f' } },
    dixon = { dict = 'dixon', people = { { 'ig_dix', '_dix', 0.0 } }, clips = { 'dixn_dance_cntr_open', 'dixn_idle_cntr_g', 'dixn_dance_cntr_b', 'dixn_idle_cntr_a', 'dixn_sync_cntr_c', 'dixn_dance_cntr_d', 'dixn_idle_cntr_e' } },
    tale = { dict = 'tale_of_us', people = { { 'ig_talcc', '_cc', 0.55 }, { 'ig_talmm', '_mm', -0.55 } }, clips = { 'tou_idle_mid_a', 'tou_dance_a', 'tou_idle_mid_d', 'tou_dance_e', 'tou_idle_mid_i', 'tou_sync_b', 'tou_dance_j' } },
    madonna = { dict = 'black_madonna', people = { { 'ig_djblamadon', '_blamadon', 0.0 } }, clips = { 'dance_b_loop', 'dance_b_idle_a', 'pose_a_idle_c', 'pose_a_loop_medium', 'dance_b_idle_b', 'pose_c_idle_a', 'dance_b_idle_c' } },
}
local TROUBLE = { 'a_m_y_clubcust_01', 'a_m_y_clubcust_02', 'a_m_y_clubcust_03' }

function remove(name)
    for _, p in ipairs(peds[name] or {}) do if DoesEntityExist(p) then DeleteEntity(p) end end
    peds[name], targeted[name] = nil, nil
end
function spawn(name, model, at)
    local club, hash = here, loadModel(model)
    if not hash or here ~= club then return end
    local ped = CreatePed(4, hash, at.x, at.y, at.z + 1.0, at.w, false, false)
    SetModelAsNoLongerNeeded(hash)
    if ped == 0 then return end
    SetPedDefaultComponentVariation(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetEntityInvincible(ped, true)
    SetPedCanBeTargetted(ped, false)
    SetEntityCoordsNoOffset(ped, at.x, at.y, at.z + 1.0, false, false, false)
    SetEntityHeading(ped, at.w)
    FreezeEntityPosition(ped, true)
    peds[name] = peds[name] or {}
    table.insert(peds[name], ped)
    return ped
end
local function loop(ped, dict, clip) if ped and loadDict(dict) then TaskPlayAnim(ped, dict, clip, 2.0, -2.0, -1, 1, 0.0, false, false, false) RemoveAnimDict(dict) end end

local function staff()
    for i, b in ipairs(Clubs.barmen) do if not peds['bar' .. i] then loop(spawn('bar' .. i, b[1], b[2]), BAR, 'idle_a_bartender') end end
    if C.Npc and C.Npc.Office then
        if here and not peds.manager then
            local ped = spawn('manager', C.Npc.Office, Clubs.manager)
            if ped then TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_GUARD_STAND', 0, false) end
        end
        targetPed('manager', function()
            return { { name = 'club_panel', label = L('club_manage'), icon = 'fa-solid fa-briefcase', distance = 3.0, canInteract = function() return here ~= nil and here.role ~= nil and not W.busy end, onSelect = function() CreateThread(W.clubPanel) end } }
        end)
    end
    if here and here.open and not peds.cashier then
        local ped = spawn('cashier', 's_m_m_bouncer_01', Clubs.cashier)
        if ped then TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_GUARD_STAND', 0, false) end
    end
end

-- The booked DJ is at the decks while no player is. The clips follow each other like in the game.
local dj = {}
local function resident(now)
    local l = W.live['club_' .. here.club]
    local want = here.open and here.dj and not (l and l.dj) and here.dj or nil
    if dj.id ~= want then
        remove('dj')
        dj = { id = want, nextAt = 0 }
        if not want then return end
        local club = here
        for _, p in ipairs(RESIDENTS[want].people) do spawn('dj', p[1], vector4(Clubs.dj.x, Clubs.dj.y + p[3], Clubs.dj.z, Clubs.dj.w)) end
        if here ~= club then return end
    end
    if not want or now < dj.nextAt or not peds.dj then return end
    local r = RESIDENTS[want]
    local dict, clip = ('anim@amb@nightclub@djs@%s@'):format(r.dict), r.clips[math.random(#r.clips)]
    if not loadDict(dict) or not here or not peds.dj then return end
    local long = 6.0
    for i, ped in ipairs(peds.dj) do
        local name = clip .. r.people[i][2]
        TaskPlayAnim(ped, dict, name, 2.0, -2.0, -1, 1, 0.0, false, false, false)
        long = math.max(long, GetAnimDuration(dict, name))
    end
    dj.nextAt = now + math.floor(math.min(long, 40.0) * 1000) - 400
end

local function drop(name)
    if zones[name] and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeZone(zones[name]) end
    zones[name] = nil
end
local function zone(name, at, radius, options)
    if zones[name] or not useTarget() then return end
    zones[name] = exports['rsg-target']:addSphereZone({ coords = ground(at), radius = radius, name = 'rsg-nightclubs:' .. name, options = options })
end

local function throwOut()
    if W.busy or not here or not here.trouble then return end
    W.busy = true
    local ped, him = PlayerPedId(), peds.trouble and peds.trouble[1]
    if him then
        TaskTurnPedToFaceEntity(ped, him, 700)
        if loadDict('missheistdockssetup1ig_5@base') then TaskPlayAnim(ped, 'missheistdockssetup1ig_5@base', 'workers_talking_base_dockworker1', 3.0, -3.0, 2500, 49, 0.0, false, false, false) end
        Wait(2500)
    end
    W.busy = false
    local res = Callback.await('club_throw')
    if not res or not res.ok then return W.notify(res and res.err or 'err_generic', 'error') end
    W.notify('trouble_won', 'success', ('%g'):format(res.gain))
end
local function troublemaker()
    local t = here.trouble
    if not t then drop('trouble') return remove('trouble') end
    local at = Clubs.trouble[t.spot]
    if not peds.trouble then
        local ped = spawn('trouble', TROUBLE[t.look % #TROUBLE + 1], at)
        if ped and here and here.trouble then
            SetPedRandomComponentVariation(ped, 0)
            TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_BUM_STANDING', 0, false)
        end
    end
    if here and here.role then zone('trouble', at, 1.2, { { name = 'club_throw', label = L('trouble_throw'), icon = 'fa-solid fa-hand', distance = 2.5, canInteract = function() return not W.busy end, onSelect = function() CreateThread(throwOut) end } }) end
end

---------------------------------------------------------------- drinks
local WALKS = { [2] = 'move_m@drunk@slightlydrunk', [3] = 'move_m@drunk@moderatedrunk', [4] = 'move_m@drunk@verydrunk' }
local GLASS = { beer = 'prop_amb_beer_bottle', shot = 'prop_cs_shot_glass', champagne = 'prop_drink_champ' }
local soberAt, drunk, wobbling = 0, 0, false
local function sober()
    if drunk < 2 then return end
    drunk = 0
    StopGameplayCamShaking(false)
    ResetPedMovementClipset(PlayerPedId(), 1.0)
end
-- Runs until it has worn off, also outside the club.
local function wobble()
    if wobbling then return end
    wobbling = true
    CreateThread(function()
        while drunk > 1 and GetGameTimer() < soberAt and not IsEntityDead(PlayerPedId()) do Wait(1000) end
        wobbling = false
        sober()
    end)
end
AddEventHandler('rsg-core:client:dataChanged', function(data) if not data then sober() end end) -- another character
local function drink(kind)
    if W.busy or not here or IsEntityDead(PlayerPedId()) then return end
    W.busy = true
    local res = Callback.await('club_drink', kind)
    if not res or not res.ok then
        W.busy = false
        return W.notify(res and res.err or 'err_generic', 'error')
    end
    W.notify('club_drank', 'success', res.price)
    local ped, model = PlayerPedId(), loadModel(GLASS[kind])
    local prop = model and CreateObject(model, 0.0, 0.0, 0.0, false, false, false) or 0
    if prop ~= 0 then
        SetEntityCollision(prop, false, false)
        AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
    end
    if model then SetModelAsNoLongerNeeded(model) end
    if loadDict('amb@world_human_drinking@beer@male@idle_a') then
        TaskPlayAnim(ped, 'amb@world_human_drinking@beer@male@idle_a', 'idle_a', 3.0, -3.0, 5000, 49, 0.0, false, false, false)
        Wait(5000)
    end
    if prop ~= 0 then DeleteEntity(prop) end
    W.busy = false
    soberAt = GetGameTimer() + C.Drinks.WearOff * 60000
    if res.count < 2 then sober() end
    drunk = res.count
    local walk = WALKS[math.min(res.count, 4)]
    if not walk or IsEntityDead(ped) then return end
    RequestAnimSet(walk)
    if wait(2000, function() return HasAnimSetLoaded(walk) end) then SetPedMovementClipset(ped, walk, 1.0) RemoveAnimSet(walk) end
    ShakeGameplayCam('DRUNK_SHAKE', (math.min(res.count, 4) - 1) * 0.35)
    wobble()
end

---------------------------------------------------------------- in and out
local function fade(out)
    if out then DoScreenFadeOut(400) else DoScreenFadeIn(600) end
    wait(1500, function() if out then return IsScreenFadedOut() end return IsScreenFadedIn() end)
end
-- Moves the player and waits until the floor is there, so nobody falls through the map.
local function put(to)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(to.x, to.y, to.z)
    SetEntityCoordsNoOffset(ped, to.x, to.y, to.z + 1.0, false, false, false)
    SetEntityHeading(ped, to.w)
    SetGameplayCamRelativeHeading(0.0)
    SetGameplayCamRelativePitch(0.0, 1.0)
    local limit = GetGameTimer() + 8000
    repeat
        RequestCollisionAtCoord(to.x, to.y, to.z)
        Wait(50)
        local id = GetInteriorAtCoords(to.x, to.y, to.z + 1.0)
        if id ~= 0 and not IsInteriorReady(id) then PinInteriorInMemory(id) end
    until GetGameTimer() > limit or (id == 0 or IsInteriorReady(id)) and HasCollisionLoadedAroundEntity(ped)
    Wait(200)
    FreezeEntityPosition(ped, false)
end

local waiting -- standing still for the command
local function goOut()
    if moving or waiting then return end
    local res, club = Callback.await('club_leave'), here
    if res and res.ok and res.wait then
        waiting = true
        W.notify('club_leave_wait', 'info', res.wait)
        Wait(res.wait * 1000 + 500)
        waiting = false
        if not here or not club or here.club ~= club.club then return end
        res = Callback.await('club_leave', true)
    end
    if not res or not res.ok then W.notify(res and res.err or 'err_generic', 'error') end
end
local function openPanel()
    if W.page() or IsNuiFocused() or IsPauseMenuActive() or not here or not here.role then return end
    local res = Callback.await('club_panel')
    if not res or not res.ok then return W.notify(res and res.err or 'err_generic', 'error') end
    if W.page() or IsNuiFocused() or not here then return end
    current = here.club
    W.show('club', { action = 'club', club = res })
end

W.clubPanel = openPanel

local function addZones()
    if not here or not useTarget() then return end
    zone('leave', Clubs.door, 1.6, { { name = 'club_leave', label = L('club_out'), icon = 'fa-solid fa-door-open', distance = 3.0, onSelect = function() CreateThread(goOut) end } })
    for i, bar in ipairs(Clubs.bars) do
        local options = {}
        for _, kind in ipairs(C.Drinks.order) do
            options[#options + 1] = { name = 'club_' .. kind, label = L('drink_buy', L('drink_' .. kind), here.prices[kind]), icon = 'fa-solid fa-martini-glass', distance = 3.0,
                canInteract = function() return not W.busy and here ~= nil and here.open end, onSelect = function() CreateThread(function() drink(kind) end) end }
        end
        zone('bar' .. i, bar, 1.5, options)
    end
    if here.role then
        for name, at in pairs({ desk = Clubs.desk, safe = Clubs.safe }) do
            zone(name, at, 1.3, { { name = 'club_panel', label = L('club_manage'), icon = 'fa-solid fa-briefcase', distance = 3.0, canInteract = function() return not W.busy end, onSelect = function() CreateThread(openPanel) end } })
        end
    end
end

-- Without rsg-target: a marker and the E key. Returns true when the player stands there.
local function prompt(at, key, action, ...)
    local gap = #(GetEntityCoords(PlayerPedId()) - ground(at))
    if gap > 12.0 or IsNuiFocused() then return end
    DrawMarker(1, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.9, 0.9, 0.25, 96, 165, 250, 110, false, false, 2, false, nil, nil, false)
    if gap > 1.8 then return end
    help(key, ...)
    if IsControlJustPressed(0, 38) then CreateThread(action) end
    return true
end

local function reset()
    here, W.world, W.fill = nil, nil, nil
    dj = {}
    for name in pairs(zones) do drop(name) end
    for name in pairs(peds) do remove(name) end
    undress()
    W.clubScreens()
    if W.page() == 'club' or W.page() == 'dj' then W.close() end
end

local function sceneSet(s)
    local role, old = here and here.role, here and here.prices
    here, W.fill = s, s.fill
    for _, kind in ipairs(C.Drinks.order) do
        if old and old[kind] ~= s.prices[kind] then for i in ipairs(Clubs.bars) do drop('bar' .. i) end break end -- made again with the new prices
    end
    if role ~= s.role then drop('desk') drop('safe') drop('trouble') end
    if not s.open then remove('cashier') end
end

RegisterNetEvent('rsg-nightclubs:client:clubEnter', function(s)
    W.close()
    moving, last = true, s.club
    sceneSet(s)
    fade(true)
    if not IsIplActive(Clubs.ipl) then RequestIpl(Clubs.ipl) end
    put(Clubs.door)
    if not here then moving = false return end -- sent out again meanwhile
    W.world = Clubs[s.club].world
    wear()
    W.clubScreens(here)
    addZones()
    moving = false
    fade(false)
    if interior() == 0 then W.notify('club_missing', 'error') return goOut() end
    local club = s.club
    CreateThread(function() -- the people, a few times a second
        while here and here.club == club do
            staff()
            if here then troublemaker() end
            if here then resident(GetGameTimer()) end
            if here then addZones() end
            Wait(500)
        end
    end)
    while here and here.club == club do
        if useTarget() then Wait(500)
        else
            prompt(Clubs.door, 'help_out', goOut)
            for _, bar in ipairs(Clubs.bars) do
                if here and here.open and prompt(bar, 'help_drink', function() drink('beer') end, here.prices.beer, here.prices.shot) and IsControlJustPressed(0, 47) then CreateThread(function() drink('shot') end) end -- 47: G
            end
            if here and here.role then
                prompt(Clubs.desk, 'help_manage', openPanel)
                if here and here.trouble then prompt(Clubs.trouble[here.trouble.spot], 'help_throw', throwOut) end
            end
            Wait(0)
        end
    end
end)
RegisterNetEvent('rsg-nightclubs:client:clubScene', function(s)
    if not here or here.club ~= s.club then return end
    sceneSet(s)
    if not moving then wear() W.clubScreens(here) end
end)
RegisterNetEvent('rsg-nightclubs:client:clubLabel', function(id, label) if W.stations[id] then W.stations[id].label = label W.changed(id) end end)

RegisterNetEvent('rsg-nightclubs:client:clubLeave', function(key)
    while moving do Wait(50) end
    moving = true
    fade(true)
    reset()
    put(Clubs[key].out)
    moving = false
    fade(false)
end)
RegisterNetEvent('rsg-nightclubs:client:clubGone', reset) -- somewhere else already
RegisterCommand(C.LeaveCommand, function() if here then CreateThread(goOut) end end, false)

---------------------------------------------------------------- the doormen, and the doors without rsg-target
CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for _, key in ipairs(Clubs.order) do
            if here or moving then remove('door_' .. key) else doorman(key, pos) end
        end
        Wait(1000)
    end
end)
CreateThread(function()
    while true do
        local pause = 900
        if not here and not moving then
            if useTarget() then addDoors()
            else
                doors = {}
                local pos = GetEntityCoords(PlayerPedId())
                for _, key in ipairs(Clubs.order) do
                    if #(pos - ground(Clubs[key].out)) < 12.0 and not W.busy and not IsPedInAnyVehicle(PlayerPedId(), false) then
                        pause = 0
                        local mine = poster and poster.stop == key
                        if prompt(Clubs[key].out, mine and 'help_poster' or 'help_door', function() knock(key) end) and mine and IsControlJustPressed(0, 47) then CreateThread(W.poster) end
                    end
                end
            end
        end
        Wait(pause)
    end
end)
AddEventHandler('onClientResourceStop', function(res) if res == 'rsg-target' then doors, zones, targeted = {}, {}, {} end end)

---------------------------------------------------------------- the pages
local ASK = { club_open = 'club', club_fee = 'club', club_withdraw = 'club', club_book = 'club', club_upgrade = 'club', club_look = 'club', club_hire = 'club', club_fire = 'club', club_eject = 'club',
    club_sell = 'club', club_posters = 'club', club_panel = 'club' }
RegisterNUICallback('club', function(data, cb)
    if type(data) ~= 'table' or W.page() ~= 'club' or not ASK[data.what] then return cb(GENERIC) end
    cb(Callback.await(data.what, data.a, data.b) or GENERIC)
end)
RegisterNUICallback('clubdoor', function(data, cb)
    if type(data) ~= 'table' or W.page() ~= 'clubdoor' then return cb(GENERIC) end
    if data.what == 'buy' then
        local res = Callback.await('club_buy', current, data.a) or GENERIC
        if res.ok then
            W.close()
            W.notify('club_bought', 'success')
        end
        return cb(res)
    end
    local res = Callback.await('club_enter', current, data.a) or GENERIC
    cb(res)
end)

exports('GetClub', function() return here and here.club or nil end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if here or moving then
        local out, ped = Clubs[last].out, PlayerPedId()
        reset()
        SetEntityCoordsNoOffset(ped, out.x, out.y, out.z + 1.0, false, false, false)
        FreezeEntityPosition(ped, false)
        DoScreenFadeIn(0)
    end
    sober()
    for name in pairs(peds) do remove(name) end
    if GetResourceState('rsg-target') == 'started' then for _, z in pairs(doors) do exports['rsg-target']:removeZone(z) end end
    for _, b in pairs(blips) do RemoveBlip(b) end
    if posterBlip then RemoveBlip(posterBlip) end
end)
