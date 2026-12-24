-- The stations on this player's screen: their props, and the booth that can be used. The other client files use the table W.
W = {
    stations = {},  -- [id] = { id, label, pos, parts, blip, requests }
    live = {},      -- [id] = what plays there, see client/main.lua
    prefs = { volume = 100, video = true, lights = true, calm = false, mute = false, crowd = true },
    hidden = nil,   -- id of the saved station that the creator shows a draft of
}
local made = {}     -- [id] = { ents = { [part number] = { entities } }, skins, zone }
local FAR = Config.Draw.props

-- Until 1.2.0 the resource was called rsg-dj: take over the player's own settings from there.
local saved = json.decode(GetResourceKvpString('rsg_dj_prefs') or GetExternalKvpString('rsg-dj', 'rsg_dj_prefs') or 'null')
if type(saved) == 'table' then for k, v in pairs(W.prefs) do if type(saved[k]) == type(v) then W.prefs[k] = saved[k] end end end
function W.savePrefs() SetResourceKvp('rsg_dj_prefs', json.encode(W.prefs)) end

function W.notify(key, kind, ...) exports['rsg-core']:Notify({ description = L(key, ...), type = kind or 'info', icon = 'bell' }) end
-- A club is a world of its own: only its station is there for the people inside, and nobody else sees it.
function W.here(s) return s ~= nil and (s.world or 0) == (W.world or 0) end
function W.vec(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end

-- The game wants 5.0 where JSON says 5.
function W.floats(p)
    for _, t in ipairs({ p.pos, p.rot }) do for k, v in pairs(t) do t[k] = v + 0.0 end end
    for name in pairs(Station.sizes[p.kind] or {}) do p[name] = (p[name] or Station.sizes[p.kind][name][3]) + 0.0 end
    return p
end

---------------------------------------------------------------- props
local function load(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then return end
    RequestModel(hash)
    local limit = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < limit do Wait(20) end
    return HasModelLoaded(hash) and hash or nil
end

local function put(hash, x, y, z, rot, solid)
    local ent = CreateObjectNoOffset(hash, x, y, z, false, false, false)
    if ent == 0 then return end
    SetEntityRotation(ent, rot.x + 0.0, rot.y + 0.0, rot.z + 0.0, 2, false)
    FreezeEntityPosition(ent, true)
    SetEntityInvincible(ent, true)
    if not solid then SetEntityCollision(ent, false, false) end
    return ent
end

-- The floor of a stage is made of shipping containers that are mostly under the ground. client/show.lua draws a black skin over them.
local BOX = 'prop_container_01a'
local function stage(p)
    local hash = load(BOX)
    if not hash then return {} end
    local a, b = GetModelDimensions(hash)
    local long, wide = b.y - a.y, b.x - a.x -- a container is longest along Y
    local across, deep = math.max(1, math.ceil(p.width / long)), math.max(1, math.ceil(p.depth / wide))
    local h, ents = math.rad(p.rot.z), {}
    local function spread(i, n, size, piece) return n == 1 and 0.0 or -size / 2 + piece / 2 + (i - 1) * (size - piece) / (n - 1) end
    for i = 1, across do
        for j = 1, deep do
            local sx, sy = spread(i, across, p.width, long), spread(j, deep, p.depth, wide)
            -- The containers lie across, so their own middle is moved the same way.
            local cx, cy = (a.x + b.x) / 2, (a.y + b.y) / 2
            local turn = h + math.pi / 2
            local x = p.pos.x + sx * math.cos(h) - sy * math.sin(h) - (cx * math.cos(turn) - cy * math.sin(turn))
            local y = p.pos.y + sx * math.sin(h) + sy * math.cos(h) - (cx * math.sin(turn) + cy * math.cos(turn))
            ents[#ents + 1] = put(hash, x, y, p.pos.z + p.height - b.z, { x = 0, y = 0, z = p.rot.z + 90.0 }, true)
        end
    end
    SetModelAsNoLongerNeeded(hash)
    return ents
end

local function build(p)
    if p.kind == 'stage' then return stage(p) end
    if p.kind == 'fire' or p.kind == 'screen' or p.kind == 'crowd' or not p.model or p.model == '' then return {} end
    local hash = load(p.model)
    if not hash then return {} end
    local ent = put(hash, p.pos.x, p.pos.y, p.pos.z, p.rot, p.kind ~= 'light' and p.kind ~= 'laser')
    SetModelAsNoLongerNeeded(hash)
    if ent and p.kind == 'tv' then W.linkTv(hash) end
    return { ent }
end

local function clear(ents) for _, e in ipairs(ents or {}) do if DoesEntityExist(e) then DeleteEntity(e) end end end

local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end
local function removeZone(m)
    if m.zone and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeZone(m.zone) end
    m.zone = nil
end
local function addZone(id, m)
    local s = W.stations[id]
    if m.zone or id == 'draft' or not s or not useTarget() then return end
    m.zone = exports['rsg-target']:addSphereZone({ coords = W.vec(s.pos) + vector3(0.0, 0.0, 0.9), radius = 1.3, name = 'rsg-nightclubs:' .. id, options = { {
        name = 'dj_open', label = L('target_open'), icon = 'fa-solid fa-circle', distance = Config.BoothDistance,
        canInteract = function() return not W.busy and not LocalPlayer.state.rsg_cuffed end,
        onSelect = function() CreateThread(function() W.open(id) end) end,
    } } })
end

local function unmake(id)
    local m = made[id]
    if not m then return end
    made[id] = nil
    for _, ents in pairs(m.ents) do clear(ents) end
    removeZone(m)
end
W.unmake = unmake

local function make(id)
    local s = W.stations[id]
    local m = { ents = {} }
    made[id] = m
    for i, p in ipairs(s.parts) do
        local ents = build(p)
        if made[id] ~= m then return clear(ents) end -- changed while a model was loading
        m.ents[i] = ents
    end
    addZone(id, m)
end
function W.make(id) if not made[id] and W.stations[id] then make(id) end end

-- For the creator: makes one part again after its model or size changed, or only moves it.
function W.remake(id, i)
    local m, s = made[id], W.stations[id]
    if not m or not s then return end
    clear(m.ents[i])
    m.ents[i] = {}
    local ents = s.parts[i] and build(s.parts[i]) or {}
    if made[id] ~= m or not s.parts[i] then return clear(ents) end
    clear(m.ents[i])
    m.ents[i] = ents
end
function W.move(id, i)
    local m, s = made[id], W.stations[id]
    local p = s and s.parts[i]
    local ents = m and m.ents[i]
    if not p or not ents or p.kind == 'stage' then return end
    for _, e in ipairs(ents) do
        SetEntityCoordsNoOffset(e, p.pos.x, p.pos.y, p.pos.z, false, false, false)
        SetEntityRotation(e, p.rot.x + 0.0, p.rot.y + 0.0, p.rot.z + 0.0, 2, false)
    end
end
function W.entity(id, i) local m = made[id] return m and m.ents[i] and m.ents[i][1] or nil end

function W.set(id, station)
    unmake(id)
    if station then
        for k, v in pairs(station.pos) do station.pos[k] = v + 0.0 end
        for _, p in ipairs(station.parts) do W.floats(p) end
    end
    W.stations[id] = station
    if not station then W.live[id] = nil end
    if W.forget then W.forget(id) end
end

CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        local ids = {}
        for id in pairs(W.stations) do ids[#ids + 1] = id end -- the list can change while a model loads
        for _, id in ipairs(ids) do
            local s = W.stations[id]
            local gap = W.here(s) and #(pos - W.vec(s.pos)) or math.huge
            if made[id] and (gap > FAR + 20.0 or W.hidden == id) then unmake(id)
            elseif not made[id] and gap < FAR and W.hidden ~= id then make(id)
            elseif made[id] then addZone(id, made[id]) end
        end
        Wait(700)
    end
end)
AddEventHandler('onClientResourceStop', function(res) if res == 'rsg-target' then for _, m in pairs(made) do m.zone = nil end end end)

-- Without rsg-target: the E key at the booth.
CreateThread(function()
    while true do
        local wait = 800
        if not useTarget() and not W.busy and W.open then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            for id, s in pairs(W.stations) do
                local gap = id ~= 'draft' and W.here(s) and #(pos - W.vec(s.pos)) or 999.0
                if gap < 12.0 then
                    wait = math.min(wait, 200)
                    if gap < Config.BoothDistance and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) then
                        wait = 0
                        BeginTextCommandDisplayHelp('STRING')
                        AddTextComponentSubstringPlayerName(L('help_open'))
                        EndTextCommandDisplayHelp(0, false, true, -1)
                        if IsControlJustPressed(0, 38) then CreateThread(function() W.open(id) end) end
                    end
                end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(made) do unmake(id) end
end)
