-- What a station is made of, and the check that every station has to pass. Used by the server and by the creator.
Station = {}

-- Models to choose from. '' = nothing to see: for a booth or speaker that is already in the building. A model that a game version
-- does not have is skipped.
Station.models = {
    booth = { 'h4_prop_battle_dj_stand', 'ba_prop_battle_dj_stand', 'h4_dj_set_wbeach', 'm25_1_prop_m51_dj_set', '' },
    speaker = { 'ba_prop_battle_club_speaker_large', 'ba_prop_battle_club_speaker_med', 'ba_prop_battle_club_speaker_small', 'ba_prop_battle_club_speaker_array',
        'ba_prop_battle_club_speaker_dj', 'stt_prop_speakerstack_01a', 'sf_prop_sf_speaker_stand_01a', 'sf_prop_sf_speaker_l_01a', 'prop_speaker_05', 'prop_speaker_06', 'prop_speaker_08', '' },
    tv = { 'prop_tv_flat_01', 'prop_tv_flat_02', 'prop_tv_03', 'prop_trev_tv_01' }, -- the ones the game itself plays television on
    light = { 'h4_prop_battle_lights_fx_lamp', 'h4_prop_battle_lights_fx_rotator', '' },
    laser = { 'h4_prop_battle_lights_fx_lamp', '' },
    smoke = { 'ba_prop_club_smoke_machine', '' },
    fire = { 'torch', 'barrel', 'sparks', 'jet' }, -- effects, see Station.fires
    crowd = { 'facedj', 'groups' }, -- ways to dance
    prop = { 'h4_prop_battle_lights_fx_riga', 'h4_prop_battle_lights_fx_rigb', 'h4_prop_battle_lights_fx_rigc', 'h4_prop_battle_lights_fx_support', 'ba_prop_battle_headphones_dj',
        'ba_prop_club_laptop_dj', 'h4_prop_battle_dj_deck_01a', 'h4_prop_battle_dj_mixer_01a', 'h4_prop_h4_turntable_01a', 'prop_generator_03b', 'prop_table_03' },
}
Station.fires = {
    torch = { 'core', 'ent_amb_torch_fire', 2.5 },
    barrel = { 'core', 'ent_amb_barrel_fire', 1.5 },
    sparks = { 'scr_indep_fireworks', 'scr_indep_firework_fountain', 0.8 },
    jet = { 'weap_xs_vehicle_weapons', 'muz_xs_turret_flamethrower_looping', 1.0 },
}
Station.smoke = { 'scr_ba_club', 'scr_ba_club_smoke_machine' }

-- The numbers of a part, next to its place: name = { least, most, normal }.
Station.sizes = {
    speaker = { radius = { 5, 120, 35 } },
    screen = { width = { 1, 40, 6 }, height = { 0.5, 20, 3.4 }, curve = { -120, 120, 0 } },
    stage = { width = { 12.5, 30, 14 }, depth = { 4, 16, 8 }, height = { 0.3, 2.2, 1.1 } },
    light = { beam = { 3, 40, 16 }, spread = { 1, 20, 6 } },
    laser = { beam = { 5, 80, 35 }, rays = { 1, 8, 4 } },
    smoke = { scale = { 0.5, 8, 3 } },
    fire = { scale = { 0.3, 5, 1 } },
    crowd = { count = { 1, 30, 12 }, width = { 2, 30, 8 }, depth = { 2, 20, 6 } },
}
Station.kinds = { 'booth', 'stage', 'speaker', 'screen', 'tv', 'light', 'laser', 'smoke', 'fire', 'crowd', 'prop' }
Station.energies = { auto = 0, low = 1, med = 2, high = 3 } -- of the crowd
Station.presets = { 'fan', 'sweep', 'cross', 'beat', 'rainbow', 'chase', 'still' }
Station.effects = { 'light', 'laser', 'smoke', 'fire' }

local has = {}
for kind, list in pairs(Station.models) do
    has[kind] = {}
    for _, m in ipairs(list) do has[kind][m] = true end
end
local isPreset, isEffect = {}, {}
for _, p in ipairs(Station.presets) do isPreset[p] = true end
for _, e in ipairs(Station.effects) do isEffect[e] = true end

function Station.number(v, from, to)
    v = tonumber(v)
    if v and v == v and v >= from and v <= to then return v + 0.0 end
end
local number = Station.number
function Station.text(v, max)
    if type(v) ~= 'string' then return end
    v = v:gsub('%c', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(v)
    if not n then return end
    if n > max then v = v:sub(1, utf8.offset(v, max + 1) - 1) end
    return v
end
function Station.colour(v) return type(v) == 'string' and v:find('^#%x%x%x%x%x%x$') and v:lower() or nil end
local function round(v) return math.floor(v * 1000 + 0.5) / 1000 end

local function cleanPart(raw)
    local kind = type(raw) == 'table' and raw.kind
    if type(kind) ~= 'string' or not Config.Limits[kind] then return end
    local p = { kind = kind }
    local pos, rot = raw.pos, raw.rot
    if type(pos) ~= 'table' and type(pos) ~= 'vector3' then return end
    if type(rot) ~= 'table' and type(rot) ~= 'vector3' then rot = { x = 0, y = 0, z = 0 } end
    local x, y, z = number(pos.x, -12000, 12000), number(pos.y, -12000, 12000), number(pos.z, -1000, 3000)
    if not (x and y and z) then return end
    p.pos = { x = round(x), y = round(y), z = round(z) }
    p.rot = { x = round((number(rot.x, -360, 360) or 0.0)), y = round((number(rot.y, -360, 360) or 0.0)), z = round((number(rot.z, -720, 720) or 0.0) % 360) }
    if Station.models[kind] then
        p.model = type(raw.model) == 'string' and raw.model or Station.models[kind][1]
        -- Staff may type any model for a plain prop; the other kinds only have the ones in the list.
        if kind == 'prop' then
            if not p.model:find('^[%w_]+$') or #p.model > 60 then return end
        elseif not has[kind][p.model] then return end
    end
    for name, size in pairs(Station.sizes[kind] or {}) do p[name] = round(math.max(size[1], math.min(size[2], number(raw[name], -1000, 1000) or size[3]))) end
    if isEffect[kind] then
        p.off = raw.off == true or nil
        p.colour = Station.colour(raw.colour)
        p.preset = isPreset[raw.preset] and raw.preset or nil
    end
    return p
end

-- Anything (database row, creator, export) -> a complete, checked station, or nil and an error key.
function Station.clean(raw)
    if type(raw) ~= 'table' or type(raw.parts) ~= 'table' then return nil, 'err_generic' end
    local s = { label = Station.text(raw.label, 50), parts = {}, jobs = {}, citizens = {}, public = raw.public == true, requests = raw.requests == true, blip = raw.blip == true }
    if not s.label or s.label == '' then return nil, 'err_label' end
    local count, booth = {}, nil
    for _, r in ipairs(raw.parts) do
        local p = cleanPart(r)
        if not p then return nil, 'err_part' end
        count[p.kind] = (count[p.kind] or 0) + 1
        if count[p.kind] > Config.Limits[p.kind] then return nil, 'err_limit' end
        if p.kind == 'booth' then booth = p end
        s.parts[#s.parts + 1] = p
    end
    if not booth then return nil, 'err_booth' end
    s.pos = booth.pos
    for _, p in ipairs(s.parts) do
        if ((p.pos.x - s.pos.x) ^ 2 + (p.pos.y - s.pos.y) ^ 2 + (p.pos.z - s.pos.z) ^ 2) ^ 0.5 > Config.Radius then return nil, 'err_radius' end
    end
    for job, grade in pairs(type(raw.jobs) == 'table' and raw.jobs or {}) do
        grade = number(grade, 0, 100)
        if type(job) ~= 'string' or not job:find('^[%w_%-]+$') or #job > 40 or not grade then return nil, 'err_job' end
        s.jobs[job] = math.floor(grade)
    end
    for _, cid in ipairs(type(raw.citizens) == 'table' and raw.citizens or {}) do
        if type(cid) ~= 'string' or not cid:find('^%w+$') or #cid > 20 or #s.citizens >= 60 then return nil, 'err_citizen' end
        s.citizens[#s.citizens + 1] = cid
    end
    if type(raw.ace) == 'string' and raw.ace ~= '' then
        if not raw.ace:find('^[%w_%.%-]+$') or #raw.ace > 60 then return nil, 'err_ace' end
        s.ace = raw.ace
    end
    return s
end

-- How the light show stands. raw: changes by the DJ, base: how it was.
function Station.looks(raw, base)
    raw, base = type(raw) == 'table' and raw or {}, base or {}
    local out = { bpm = number(raw.bpm, 40, 220) or base.bpm or 124.0, speed = number(raw.speed, 0.1, 4) or base.speed or 1.0,
        one = Station.colour(raw.one) or base.one or '#60a5fa', two = Station.colour(raw.two) or base.two or '#fb923c',
        crowd = Station.energies[raw.crowd] and raw.crowd or base.crowd or 'auto' }
    for _, e in ipairs(Station.effects) do
        local r, b = type(raw[e]) == 'table' and raw[e] or {}, base[e] or {}
        local on = b.on
        if type(r.on) == 'boolean' then on = r.on end
        if on == nil then on = e == 'light' or e == 'laser' end
        out[e] = { on = on, preset = isPreset[r.preset] and r.preset or b.preset or (e == 'laser' and 'fan' or e == 'fire' and 'beat' or 'sweep'), level = number(r.level, 0, 1) or b.level or 0.8 }
    end
    -- Single emitters the DJ changed: [part number] = { off, colour, preset }
    out.own = {}
    local own = type(raw.own) == 'table' and raw.own or base.own or {}
    local n = 0
    for key, o in pairs(own) do
        local i = math.tointeger(tonumber(key))
        if i and i >= 1 and i <= 200 and type(o) == 'table' and n < 80 then
            n = n + 1
            local entry = { off = o.off == true or nil, colour = Station.colour(o.colour), preset = isPreset[o.preset] and o.preset or nil }
            if next(entry) then out.own[tostring(i)] = entry end
        end
    end
    return out
end
