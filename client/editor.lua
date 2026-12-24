-- The station creator: a draft of the station stands in the world while staff build it, and a free camera puts the parts down.
local GENERIC = { ok = false, err = 'err_generic' }
local DRAFT = 'draft'
local editing = nil  -- id of the saved station that is changed, or false for a new one
local selected = nil

local function own() return W.page() == 'creator' end

local function draw(parts)
    local pos = GetEntityCoords(PlayerPedId())
    local at = pos
    for _, p in ipairs(parts) do if p.kind == 'booth' then at = p.pos end end
    W.unmake(DRAFT)
    for _, p in ipairs(parts) do W.floats(p) end
    W.stations[DRAFT] = { id = DRAFT, label = '', pos = { x = at.x, y = at.y, z = at.z }, parts = parts }
    CreateThread(function() W.make(DRAFT) end)
end
local function endDraft()
    W.unmake(DRAFT)
    W.stations[DRAFT], W.live[DRAFT] = nil, nil
    W.hidden, editing, selected = nil, nil, nil
end
W.creatorClosed = endDraft

local function list()
    local res = Callback.await('ed_list')
    if not res or not res.ok then return res or GENERIC end
    local pos = GetEntityCoords(PlayerPedId())
    for _, s in ipairs(res.stations) do s.metres = math.floor(#(pos - W.vec(s.pos)) + 0.5) end
    res.places = W.places()
    return res
end

RegisterNetEvent('rsg-nightclubs:client:creator', function()
    if W.page() or IsNuiFocused() or IsPauseMenuActive() then return end
    local res = list()
    if not res.ok then return W.notify(res.err, 'error') end
    if W.page() then return end
    W.show('creator', { action = 'creator', data = res, models = Station.models, sizes = Station.sizes, kinds = Station.kinds, limits = Config.Limits, presets = Station.presets, radius = Config.Radius })
end)

RegisterNUICallback('ed_list', function(_, cb) cb(own() and list() or GENERIC) end)
for name, fields in pairs({ ed_save = { 'id', 'station' }, ed_remove = { 'id' }, ed_goto = { 'id' }, ed_ready = { 'key', 'public' }, ed_citizen = { 'player' } }) do
    RegisterNUICallback(name, function(data, cb)
        if not own() or type(data) ~= 'table' then return cb(GENERIC) end
        cb(Callback.await(name, data[fields[1]], data[fields[2]]) or GENERIC)
    end)
end

---------------------------------------------------------------- the draft
-- The page sends the whole list when parts were added or removed, and one part when only that one changed.
RegisterNUICallback('ed_draft', function(data, cb)
    cb({ ok = true })
    if not own() or type(data) ~= 'table' then return end
    if type(data.parts) ~= 'table' then return endDraft() end
    editing = type(data.id) == 'string' and data.id or false
    W.hidden = editing or nil
    draw(data.parts)
end)
RegisterNUICallback('ed_part', function(data, cb)
    cb({ ok = true })
    local s = W.stations[DRAFT]
    local i = type(data) == 'table' and math.tointeger(data.i)
    if not own() or not s or not i or not s.parts[i] or type(data.part) ~= 'table' then return end
    local old, p = s.parts[i], W.floats(data.part)
    s.parts[i], s.counted, s.drawn = p, nil, nil
    if p.kind == 'booth' then s.pos = p.pos end
    if old.model ~= p.model or p.kind == 'stage' then CreateThread(function() W.remake(DRAFT, i) end) else W.move(DRAFT, i) end
end)
RegisterNUICallback('ed_select', function(data, cb)
    cb({ ok = true })
    selected = type(data) == 'table' and math.tointeger(data.i) or nil
end)
local function text3d(x, y, z, s)
    SetDrawOrigin(x, y, z, 0)
    SetTextFont(4)
    SetTextScale(0.0, 0.34)
    SetTextColour(255, 255, 255, 225)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(s)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

-- Names over the parts, a marker at the chosen one, and how far its speaker reaches.
CreateThread(function()
    while true do
        local s = own() and W.stations[DRAFT]
        if s then
            for i, p in ipairs(s.parts) do
                text3d(p.pos.x, p.pos.y, p.pos.z + 0.4, ('%s%d %s'):format(i == selected and '~b~' or '', i, L('kind_' .. p.kind)))
                if i == selected then
                    DrawMarker(28, p.pos.x + 0.0, p.pos.y + 0.0, p.pos.z + 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.12, 0.12, 0.12, 96, 165, 250, 200, false, false, 2, false, nil, nil, false)
                    local dx, dy, dz = Looks.direction(p.rot.z, p.rot.x)
                    DrawLine(p.pos.x + 0.0, p.pos.y + 0.0, p.pos.z + 0.0, p.pos.x + dx * 2.5, p.pos.y + dy * 2.5, p.pos.z + dz * 2.5, 96, 165, 250, 255)
                    if p.kind == 'speaker' then
                        DrawMarker(28, p.pos.x + 0.0, p.pos.y + 0.0, p.pos.z + 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, p.radius + 0.0, p.radius + 0.0, p.radius + 0.0, 96, 165, 250, 28, false, false, 2, false, nil, nil, false)
                    end
                end
            end
        end
        Wait(s and 0 or 500)
    end
end)

---------------------------------------------------------------- the free camera
AddTextEntry('RSG_DJ_PICK', L('pick_help'))
AddTextEntry('RSG_DJ_PLACE', L('place_help')) -- as one entry, because pieces of text may only be 99 bytes long
local function help(name)
    BeginTextCommandDisplayHelp(name)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function hitFrom(cam, dir, ignore)
    local to = cam + dir * 60.0
    local ray = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, to.x, to.y, to.z, 1 | 16, ignore or 0, 4) -- 1: the map, 16: objects
    local _, hit, at = GetShapeTestResult(ray)
    if hit == 1 or hit == true then return at end
end

-- Flies around with part i of the draft at the aim point. Returns true when it was put down.
-- pick: the part is a booth that belongs to decks already in the world. It follows the aim to them, and faces the way the person looks.
local function place(i, pick)
    local s = W.stations[DRAFT]
    local p = s.parts[i]
    local before = { pos = { x = p.pos.x, y = p.pos.y, z = p.pos.z }, rot = { x = p.rot.x, y = p.rot.y, z = p.rot.z } }
    local ped = PlayerPedId()
    local home, cam, rot = GetEntityCoords(ped), GetGameplayCamCoord(), GetGameplayCamRot(2)
    local view = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', cam.x, cam.y, cam.z, rot.x, 0.0, rot.z, 60.0, false, 2)
    SetCamActive(view, true)
    RenderScriptCams(true, true, 300, true, false)
    FreezeEntityPosition(ped, true)
    local pitch, yaw, lift, reach, floating, done = rot.x, rot.z, 0.0, 6.0, p.kind == 'light' or p.kind == 'laser', nil
    local turn = p.fresh and yaw or p.rot.z
    if p.fresh and p.kind == 'screen' then lift = 0.6 end
    p.fresh = nil
    local found, lookAt, feet, aimed = {}, 0, home.z - 1.0, nil
    local function pressed(c) return IsDisabledControlJustPressed(0, c) end
    local function held(c) return IsDisabledControlPressed(0, c) end
    while own() and W.stations[DRAFT] == s and s.parts[i] == p do
        Wait(0)
        DisableAllControlActions(0)
        EnableControlAction(0, 249, true)
        local dt = GetFrameTime()
        yaw = yaw - GetDisabledControlNormal(0, 1) * 6.0
        pitch = math.max(-89.0, math.min(89.0, pitch - GetDisabledControlNormal(0, 2) * 6.0))
        local h, t = math.rad(yaw), math.rad(pitch)
        local dir = vector3(-math.sin(h) * math.cos(t), math.cos(h) * math.cos(t), math.sin(t))
        local side = vector3(math.cos(h), math.sin(h), 0.0)
        local speed = (held(21) and 16.0 or 5.0) * dt -- Shift
        if held(32) then cam = cam + dir * speed end
        if held(33) then cam = cam - dir * speed end
        if held(35) then cam = cam + side * speed end
        if held(34) then cam = cam - side * speed end
        if held(38) then cam = cam + vector3(0.0, 0.0, speed) end -- E
        if held(44) then cam = cam - vector3(0.0, 0.0, speed) end -- Q
        local away = cam - home
        if #away > 70.0 then cam = home + away / #away * 70.0 end
        SetCamCoord(view, cam.x, cam.y, cam.z)
        SetCamRot(view, pitch, 0.0, yaw, 2)

        local fine = held(36) -- Ctrl
        if pressed(15) or pressed(241) then turn = turn + (fine and 1.0 or 7.5) end
        if pressed(14) or pressed(242) then turn = turn - (fine and 1.0 or 7.5) end
        if held(172) then lift = lift + dt * (fine and 0.2 or 1.2) end
        if held(173) then lift = lift - dt * (fine and 0.2 or 1.2) end
        if held(175) then reach = math.min(40.0, reach + dt * 6.0) end
        if held(174) then reach = math.max(1.0, reach - dt * 6.0) end
        if pressed(23) then floating, lift = not floating, 0.0 end -- F
        local at = not floating and hitFrom(cam, dir, W.entity(DRAFT, i)) or cam + dir * reach
        if #(at - cam) > 60.0 then at = cam + dir * reach end
        if pick then
            if GetGameTimer() > lookAt then found, lookAt = W.findGear(cam), GetGameTimer() + 1000 end
            for _, g in ipairs(found) do DrawMarker(2, g.pos.x, g.pos.y, g.top + 0.25, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.12, 0.12, 0.12, 96, 165, 250, 220, false, true, 2, false, nil, nil, false) end
            local hit = hitFrom(cam, dir)
            aimed = hit and #(hit - cam) < 15.0 and hit or nil
            turn, lift = yaw + 180.0, 0.0
            if aimed then
                local known
                at, known = W.boothAt(found, aimed, feet)
                text3d(at.x, at.y, at.z + 1.25, (known and '~b~' or '') .. L(known and 'pick_found' or 'pick_this'))
                DrawMarker(1, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 0.9, 96, 165, 250, 110, false, false, 2, false, nil, nil, false)
            else
                at = W.vec(p.pos)
            end
        end
        p.pos = { x = at.x, y = at.y, z = at.z + lift }
        p.rot = { x = p.rot.x, y = p.rot.y, z = turn % 360.0 }
        if p.kind == 'booth' then s.pos = p.pos end
        W.move(DRAFT, i)
        help(pick and 'RSG_DJ_PICK' or 'RSG_DJ_PLACE')
        if IsEntityDead(ped) then done = false break end
        if pressed(24) and (not pick or aimed) then done = true break end
        if pressed(25) or pressed(73) or pressed(200) then done = false break end
    end
    if not done then
        p.pos, p.rot = before.pos, before.rot
        if p.kind == 'booth' then s.pos = p.pos end
        W.move(DRAFT, i)
    end
    RenderScriptCams(false, true, 300, true, false)
    DestroyCam(view, false)
    FreezeEntityPosition(ped, false)
    ClearHelp(true)
    if p.kind == 'stage' then W.remake(DRAFT, i) end
    return done == true
end

RegisterNUICallback('ed_place', function(data, cb)
    local s = W.stations[DRAFT]
    local i = type(data) == 'table' and math.tointeger(data.i)
    if not own() or not s or W.placing or not i or not s.parts[i] then return cb(GENERIC) end
    s.parts[i].fresh = data.fresh == true or nil
    W.placing, selected = true, i
    W.focus(false)
    local ok, done = pcall(place, i, data.pick == true and s.parts[i].kind == 'booth')
    W.placing = false
    if own() then W.focus(true) end
    if not ok then
        print(('^1[rsg-nightclubs] %s^0'):format(done))
        RenderScriptCams(false, false, 0, true, false)
        FreezeEntityPosition(PlayerPedId(), false)
        done = false
    end
    local p = s.parts[i]
    cb({ ok = true, done = done, pos = p and p.pos, rot = p and p.rot })
end)

---------------------------------------------------------------- a whole stage in one go
-- Every part from the middle of the stage: across (x, right as seen by the crowd), back (y), height above the ground (z), turn, tilt.
local function rig()
    local h = 1.1
    local out = { { 'stage', 0, 0, 0, { width = 14, depth = 8, height = h } }, { 'booth', 0, 0.8, h }, { 'screen', 0, 3.2, h + 0.5, { width = 11, height = 4.6, curve = 24 } } }
    local function add(...) out[#out + 1] = { ... } end
    for _, side in ipairs({ -1, 1 }) do
        add('speaker', side * 6.0, -2.6, h, { radius = 45 })
        add('speaker', side * 6.0, 2.4, h, { radius = 45 })
        add('smoke', side * 4.2, -3.2, h, { scale = 3 })
        for i = 1, 2 do add('fire', side * (1.4 + i * 1.5), -3.6, h, { model = 'sparks', scale = 1 }) end
    end
    add('crowd', 0, -9.0, 0, { width = 13, depth = 6, count = 16 })
    for i = 1, 8 do add('light', -5.6 + (i - 1) * 1.6, 2.6, h + 5.5, { beam = 18, spread = 5 }, -28) end
    for i = 1, 4 do add('laser', -4.5 + (i - 1) * 3.0, 3.0, h + 5.3, { beam = 40, rays = 5 }, -8) end
    return out
end
RegisterNUICallback('ed_stage', function(_, cb)
    if not own() then return cb(GENERIC) end
    local ped = PlayerPedId()
    local pos, yaw = GetEntityCoords(ped), GetEntityHeading(ped)
    local h = math.rad(yaw)
    local mx, my = pos.x - math.sin(h) * 12.0, pos.y + math.cos(h) * 12.0 -- 12 m in front of the player, facing them
    local found, ground = GetGroundZFor_3dCoord(mx, my, pos.z + 3.0, false)
    ground = found and ground or pos.z - 1.0
    local parts = {}
    for i, r in ipairs(rig()) do
        local kind, x, y, z, more, tilt = r[1], r[2], r[3], r[4], r[5], r[6]
        local p = { kind = kind, pos = { x = mx + x * math.cos(h) - y * math.sin(h), y = my + x * math.sin(h) + y * math.cos(h), z = ground + z },
            rot = { x = (tilt or 0) + 0.0, y = 0.0, z = yaw }, model = Station.models[kind] and Station.models[kind][1] or nil }
        for name, size in pairs(Station.sizes[kind] or {}) do p[name] = size[3] end
        for k, v in pairs(more or {}) do p[k] = v end
        parts[i] = p
    end
    cb({ ok = true, parts = parts })
end)
