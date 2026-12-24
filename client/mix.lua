-- The club mixes of the game. A sound source of the game (an "emitter") hangs on a small invisible object and plays the radio station
-- that has the mix. Its volume cannot be set, so the object is kept nearer or further away in the direction of the speaker.
local C = Config.Mixes
local EMITTER, MODEL = 'SE_Script_Placed_Prop_Emitter_Boombox', joaat('prop_boombox_01')
-- By number, because these three have different names in different versions of FiveM.
local function start(station, track, ms) Citizen.InvokeNative(0x2CB0075110BE1E56, station, track, ms) end
local function played(station) return Citizen.InvokeNative(0x3E65CDE5215832C1, station, Citizen.ResultAsInteger()) end
local function link(emitter, ent) Citizen.InvokeNative(0x651D3228960D08AF, emitter, ent) end

local prop, on, radio = nil, false, nil
local token, cuedAt, wrong = nil, 0, 0

local function carrier(at)
    if prop and DoesEntityExist(prop) then return true end
    RequestModel(MODEL)
    if not HasModelLoaded(MODEL) then return false end -- asked again at the next update
    prop = CreateObjectNoOffset(MODEL, at.x, at.y, at.z, false, false, false)
    SetModelAsNoLongerNeeded(MODEL)
    if prop == 0 then prop = nil return false end
    SetEntityVisible(prop, false, false)
    SetEntityCollision(prop, false, false)
    FreezeEntityPosition(prop, true)
    link(EMITTER, prop)
    return true
end
local function sound(want)
    if on == want then return end
    on = want
    SetStaticEmitterEnabled(EMITTER, want)
end
local function stop()
    sound(false)
    if radio then FreezeRadioStation(radio) end
    radio, token = nil, nil
    if prop and DoesEntityExist(prop) then DeleteEntity(prop) end
    prop = nil
end

local function cue(m, ms)
    FreezeRadioStation(m.station)
    start(m.station, m.track, math.floor(ms))
    UnfreezeRadioStation(m.station)
    SetEmitterRadioStation(EMITTER, m.station, 0)
    cuedAt = GetGameTimer()
end

-- Called with every volume update: the station the player hears, its state, the volume 0 to 1, the speaker and the player's position.
-- Without a station, or when it does not play a mix, the mix is silent.
function W.playMix(id, l, volume, from, ear)
    local n = id and l.now
    local m = n and n.kind == 'mix' and not l.paused and Mixes.byId[n.ref]
    if not m then if prop then stop() end return end
    if not carrier(ear) then return end
    local to = from - ear
    local gap = #to
    to = gap > 0.5 and to / gap or vector3(0.0, 0.0, 1.0)
    local at = ear + to * (C.near + (C.far - C.near) * (1.0 - math.min(1.0, volume)))
    SetEntityCoordsNoOffset(prop, at.x, at.y, at.z, false, false, false)

    local want = W.position(id)
    if token ~= n.token or radio ~= m.station then
        if radio and radio ~= m.station then FreezeRadioStation(radio) end
        token, radio, wrong = n.token, m.station, 0
        cue(m, want)
    elseif GetGameTimer() - cuedAt > 8000 and wrong < 3 then
        -- Somebody moved the time, or the game played on without us. Three tries, so that it can never keep on jumping.
        if math.abs(played(m.station) - want) > 2500 then
            wrong = wrong + 1
            cue(m, want)
        else
            wrong = 0
        end
    end
    sound(volume > 0.01)
end
-- The DJ moved the time or went on after a pause.
function W.mixMoved() cuedAt, wrong = 0, 0 end

---------------------------------------------------------------- the beat, which the game knows for its own mixes
local beat = { count = 0, number = nil, length = 500.0, nextAt = 0, seen = 0, read = 0 }
local function read()
    local now = GetGameTimer()
    if beat.read == now then return now - beat.seen < 2000 end
    beat.read = now
    if not on then return false end
    local ok, seconds, _, number = GetNextAudibleBeat()
    if ok and ok ~= 0 and type(seconds) == 'number' then
        if number ~= beat.number then
            local length = now - (beat.changed or now)
            if length > 250 and length < 1200 then beat.length = beat.length + (length - beat.length) * 0.2 end
            beat.number, beat.changed, beat.count = number, now, beat.count + 1
        end
        beat.nextAt, beat.seen = now + seconds * 1000, now
    end
    return now - beat.seen < 2000
end
-- Which beat it is, with a fraction, or nil when the game does not know.
function W.beat(id)
    if id ~= W.playing() or not read() then return end
    return beat.count + 1.0 - math.max(0.0, math.min(1.0, (beat.nextAt - GetGameTimer()) / beat.length))
end
-- Milliseconds to the closest beat, or nil.
function W.offBeat()
    if not read() then return end
    local left = math.max(0.0, beat.nextAt - GetGameTimer())
    return math.min(left, math.abs(beat.length - left))
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    stop()
end)
