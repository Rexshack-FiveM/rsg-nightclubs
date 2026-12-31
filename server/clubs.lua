-- Nightclubs owned by players: buying, the door, the safe, popularity, staff, resident DJs, posters and troublemakers.
-- The server owns every number; the game of a player only names the club and what it wants.
Club = {}
local C = Config.Clubs
local core, fail = DJ.core, DJ.fail
local owned = {}    -- [club] = record
local inside = {}   -- [player] = { club, at }
local banned = {}   -- [club] = { [character] = time at which it ends }
local buying = {}   -- [club or character] = true while a sale runs
local visits = {}   -- [club .. character] = time from which a visit counts again
local runs = {}     -- [player] = { club, cid, stops, n, at, till }: putting up posters
local drinks = {}   -- [character] = times at which each drink has worn off
local leaving = {}  -- [player] = { at, pos }: used the command away from the door and has to stand still
local T = C.Trade

local function station(key) return 'club_' .. key end
local function sign(c) return Clubs.signs[c.data.sign] or Clubs.signs[1] end
local function def(key) return type(key) == 'string' and C.Enabled and Clubs[key] and Clubs[key].world and Clubs[key] or nil end
local function role(c, cid) return cid and c and (c.owner == cid and 'owner' or c.staff[cid] and c.staff[cid].role) or nil end
local function whole(v, min, max)
    v = math.tointeger(tonumber(v))
    return v and v >= min and v <= max and v or nil
end
local function log(event, src, title, level, key, fields)
    local list = { { name = 'Club', value = ('%s (%s)'):format(owned[key] and sign(owned[key]) or '-', Clubs[key].area) } }
    for _, f in ipairs(fields or {}) do list[#list + 1] = f end
    DJ.log(Config.LogClubs, event, { src = src, title = title, level = level or 'info', fields = list })
end
local function note(key, who, kind, amount)
    MySQL.insert('INSERT INTO rsg_nightclub_log (club, name, kind, amount, created) VALUES (?, ?, ?, ?, ?)', { key, who or '', kind, amount or 0, os.time() })
end

---------------------------------------------------------------- the record
local function save(c)
    return MySQL.update.await('UPDATE rsg_nightclubs SET safe = ?, popularity = ?, open = ?, fee = ?, dj = NULLIF(?, \'\'), dj_until = ?, posters_at = ?, data = ? WHERE club = ? AND owner = ?',
        { c.safe, c.popularity, c.open and 1 or 0, c.fee, c.dj or '', c.dj_until, c.posters_at, json.encode(c.data), c.key, c.owner })
end
local function store(c) CreateThread(function() save(c) end) end
local function popular(c, by) c.popularity = math.max(0.0, math.min(100.0, c.popularity + by)) end
local function booked(c) return c.dj and c.dj_until > os.time() and c.dj or nil end
local function intoSafe(c, amount)
    amount = math.max(0, math.min(T.SafeSize - c.safe, math.floor(amount)))
    c.safe = c.safe + amount
    return amount
end
local function income(c)
    local base = Clubs[c.key].price * T.Share * (T.AtZero + (T.AtFull - T.AtZero) * c.popularity / 100) * (1 + c.data.equipment * C.Upgrades.equipment.add)
    if booked(c) then base = base * C.Residents.Income end
    return math.max(1, math.floor(Economy.Price('fare', math.max(1, math.floor(base + 0.5)))))
end
local function ground(v) return vector3(v.x, v.y, v.z + 1.0) end
local function people(key) -- players in a club
    local list = {}
    for src, at in pairs(inside) do if at.club == key then list[#list + 1] = src end end
    return list
end
local function tellTeam(c, key, kind, ...)
    for _, id in ipairs(GetPlayers()) do if role(c, core:GetCitizenId(tonumber(id))) then DJ.notify(tonumber(id), key, kind, ...) end end
end

-- What everybody's map and doors show.
local function mapFor(src)
    local cid, out = core:GetCitizenId(src), {}
    for _, key in ipairs(C.Enabled and Clubs.order or {}) do
        local c = owned[key]
        out[key] = c and { label = sign(c), owner = c.owner_name, open = c.open, dj = booked(c), role = role(c, cid) } or false
    end
    return out
end
local function sync(src)
    for _, id in ipairs(src and { src } or GetPlayers()) do TriggerClientEvent('rsg-nightclubs:client:clubs', tonumber(id), mapFor(tonumber(id))) end
end
DJ.callback('clubs', function(src) return { ok = true, clubs = mapFor(src) } end)

-- What the people in the club see: the looks, the crowd, the DJ and somebody who makes trouble.
local function scene(key, src)
    local c = owned[key]
    return { club = key, looks = c.data, dj = booked(c), open = c.open, fill = c.open and 0.2 + 0.8 * c.popularity / 100 or 0, security = c.data.security > 0,
        trouble = c.trouble and { spot = c.trouble.spot, look = c.trouble.look } or nil, role = role(c, core:GetCitizenId(src)), prices = Club.drinkPrices() }
end
local function show(key) for _, src in ipairs(people(key)) do TriggerClientEvent('rsg-nightclubs:client:clubScene', src, scene(key, src)) end end

function Club.drinkPrices()
    local out = {}
    for _, kind in ipairs(C.Drinks.order) do out[kind] = math.floor(Economy.Price('service', C.Drinks[kind].price)) end
    return out
end
function Club.mayPlay(src, key)
    local r = owned[key] and role(owned[key], core:GetCitizenId(src))
    return r == 'owner' or r == 'manager' or r == 'dj'
end

local function build(c)
    DJ.looks[station(c.key)] = DJ.looks[station(c.key)] or Station.looks()
    DJ.set(station(c.key), Clubs.station(c.key, sign(c)))
end

---------------------------------------------------------------- going in and out
local function grace(src) if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Grace(src, 15) end end
local function restore(src, key) if GetPlayerRoutingBucket(src) == Clubs[key].world then SetPlayerRoutingBucket(src, 0) end end

local function enter(src, key)
    if inside[src] or GetPlayerRoutingBucket(src) ~= 0 then return false end
    core:Save(src) -- after a disconnect the player comes back at the door
    inside[src] = { club = key, at = GetGameTimer() }
    grace(src)
    SetRoutingBucketPopulationEnabled(Clubs[key].world, false)
    SetPlayerRoutingBucket(src, Clubs[key].world)
    TriggerClientEvent('rsg-nightclubs:client:clubEnter', src, scene(key, src))
    return true
end
local function leave(src)
    local at = inside[src]
    if not at then return false end
    inside[src], leaving[src] = nil, nil
    grace(src)
    restore(src, at.club)
    TriggerClientEvent('rsg-nightclubs:client:clubLeave', src, at.club)
    return true
end
-- The player is somewhere else already (hospital, logout, moved by staff): only tidy up.
local function clear(src)
    local at = inside[src]
    if not at then return end
    inside[src], leaving[src] = nil, nil
    restore(src, at.club)
    TriggerClientEvent('rsg-nightclubs:client:clubGone', src)
end

local function cuffed(src) return Player(src).state.rsg_cuffed and true or false end
-- A living character on foot at the door of a club. Returns the club, its record and the player's data, or nil and an error.
local function atDoor(src, key)
    local d, club, ped = core:GetPlayerData(src), def(key), GetPlayerPed(src)
    if not d or not club or core:IsDead(src) ~= false then return nil, 'err_generic' end
    if cuffed(src) then return nil, 'err_cuffed' end
    if GetPlayerRoutingBucket(src) ~= 0 or GetVehiclePedIsIn(ped, false) ~= 0 then return nil, 'err_generic' end
    local pos, npc = GetEntityCoords(ped), club.npc or club.out -- at the door or at the doorman
    if math.min(#(pos - vector3(club.out.x, club.out.y, club.out.z + 1.0)), #(pos - vector3(npc.x, npc.y, npc.z + 1.0))) > C.DoorDistance + 3.0 then return nil, 'err_club_far' end
    return club, owned[key], d
end
local function free(src, c, d)
    local job = core:GetJob(src)
    return role(c, d.citizenid) ~= nil, job ~= nil and C.FreeJobs[job.name] == true
end
local function barred(key, cid)
    local till = banned[key] and banned[key][cid]
    return till and till > os.time() and math.ceil((till - os.time()) / 60) or nil
end
local function price(key) return math.floor(Economy.Price('shop', Clubs[key].price)) end

DJ.callback('club_door', function(src, key)
    local club, c, d = atDoor(src, key)
    if not club then return fail(c) end
    local out = { ok = true, id = key, area = club.area }
    if not c then
        out.price, out.back, out.minutes = price(key), math.floor(C.SellBack * 100), T.Minutes
        out.least, out.most = math.floor(club.price * T.Share * T.AtZero), math.floor(club.price * T.Share * T.AtFull)
        return out
    end
    local team, duty = free(src, c, d)
    out.label, out.owner, out.open, out.popularity, out.guests = sign(c), c.owner_name, c.open, math.floor(c.popularity + 0.5), #people(key)
    out.dj = booked(c) and C.Residents[c.dj].name or nil
    out.fee, out.may, out.barred = (team or duty) and 0 or c.fee, team or duty or c.open, not team and not duty and barred(key, d.citizenid) or nil
    return out
end)

-- fee: what the player saw at the door, so nobody pays more than that.
DJ.callback('club_enter', function(src, key, fee)
    local club, c, d = atDoor(src, key)
    if not club then return fail(c) end
    if not c or inside[src] then return fail('err_generic') end -- nobody pays without getting in
    local team, duty = free(src, c, d)
    if not team and not duty then
        if not c.open then return fail('err_closed') end
        local minutes = barred(key, d.citizenid)
        if minutes then return fail('err_barred', minutes) end
        if c.fee > 0 then
            if fee ~= c.fee then return fail('err_fee') end
            local account = (d.money.cash or 0) >= c.fee and 'cash' or (d.money.bank or 0) >= c.fee and 'bank'
            if not account or not core:RemoveMoney(src, account, c.fee, 'service:nightclub_entry') then return fail('err_money') end
            intoSafe(c, c.fee)
            store(c)
        end
        -- The first visit of a character in a day makes the club better known.
        local now, id = os.time(), key .. d.citizenid
        if (visits[id] or 0) <= now then
            visits[id] = now + 86400
            if now >= (c.visitDay or 0) then c.visitDay, c.visited = now + 86400, 0 end
            local gain = math.min(C.Visit.Gain, C.Visit.Max - c.visited)
            if gain > 0 then c.visited = c.visited + gain popular(c, gain) end
        end
    end
    return enter(src, key) and { ok = true } or fail('err_generic')
end)
-- At the door at once. The command also works anywhere else, but only for somebody who stands still for a while, so it is no way out of a fight.
-- again: the player waited and asks for the second time.
DJ.callback('club_leave', function(src, again)
    local at = inside[src]
    if not at or core:IsDead(src) ~= false then return fail('err_generic') end
    if cuffed(src) then return fail('err_cuffed') end
    local pos, door = GetEntityCoords(GetPlayerPed(src)), ground(Clubs.door)
    if #(pos - door) > 6.0 and pos.z > door.z - 25.0 then -- far below: fell through the floor
        local first, now = leaving[src], GetGameTimer()
        if again ~= true or not first then
            leaving[src] = { at = now, pos = pos }
            return { ok = true, wait = C.LeaveSeconds }
        end
        leaving[src] = nil
        if #(pos - first.pos) > 1.0 or now - first.at < C.LeaveSeconds * 1000 then return fail('club_leave_moved') end
    end
    local job = core:GetJob(src)
    if job and C.FreeJobs[job.name] then -- whoever is cuffed and next to an officer comes along
        for _, other in ipairs(people(at.club)) do
            if other ~= src and cuffed(other) and #(GetEntityCoords(GetPlayerPed(other)) - pos) < 5.0 then leave(other) end
        end
    end
    return leave(src) and { ok = true } or fail('err_generic')
end)

---------------------------------------------------------------- buying and selling
local function record(row)
    local ok, data = pcall(json.decode, row.data or '{}')
    data = ok and type(data) == 'table' and data or {}
    local clean = {}
    for kind, l in pairs(C.Looks) do clean[kind] = whole(data[kind], 1, l.count) or 1 end
    for kind, u in pairs(C.Upgrades) do clean[kind] = whole(data[kind], 0, #u.prices) or 0 end
    return { key = row.club, owner = row.owner, owner_name = row.owner_name, price = row.price, safe = row.safe or 0, popularity = (tonumber(row.popularity) or 0) + 0.0,
        open = row.open == true or row.open == 1, fee = row.fee or 0, dj = C.Residents[row.dj or ''] and C.Residents[row.dj].mixes and row.dj or nil, dj_until = row.dj_until or 0,
        posters_at = row.posters_at or 0, data = clean, staff = {}, heat = 0 }
end

DJ.callback('club_buy', function(src, key, seen)
    local club, c, d = atDoor(src, key)
    if not club then return fail(c) end
    local cid = d.citizenid
    if c then return fail('err_sold') end
    if buying[key] or buying[cid] then return fail('err_busy') end
    local n = 0
    for _, o in pairs(owned) do if o.owner == cid then n = n + 1 end end
    if n >= C.MaxPerPlayer then return fail('err_owns') end
    local cost, name = price(key), DJ.name(src)
    if seen ~= cost then return fail('err_fee') end
    buying[key], buying[cid] = true, true
    if (d.money.bank or 0) < cost or not core:RemoveMoney(src, 'bank', cost, 'shop:nightclub') then
        buying[key], buying[cid] = nil, nil
        return fail('err_bank', cost)
    end
    -- The primary key makes sure a club has one owner.
    local ok, done = pcall(MySQL.update.await, 'INSERT IGNORE INTO rsg_nightclubs (club, owner, owner_name, price, popularity, data) VALUES (?, ?, ?, ?, ?, ?)', { key, cid, name, cost, T.Popularity, '{}' })
    buying[key], buying[cid] = nil, nil
    if not ok or done ~= 1 then
        core:PayCharacter(cid, 'bank', cost, 'refund:nightclub')
        return fail('err_generic')
    end
    owned[key] = record({ club = key, owner = cid, owner_name = name, price = cost, popularity = T.Popularity, open = 1 })
    Economy.Collect(cost, 'sales tax: nightclub')
    build(owned[key])
    note(key, name, 'bought', cost)
    log('club_bought', src, 'Nightclub bought', 'alert', key, { { name = 'Price', value = '$' .. cost } })
    sync()
    return { ok = true }
end)

-- Takes a club away from its owner. The staff and the history go with it.
local function release(key)
    local c = owned[key]
    local ok, err = pcall(MySQL.update.await, 'DELETE FROM rsg_nightclubs WHERE club = ? AND owner = ?', { key, c.owner })
    if not ok then print(('^1[rsg-nightclubs] releasing %s: %s^0'):format(key, tostring(err))) return false end
    owned[key], banned[key] = nil, nil
    for _, src in ipairs(people(key)) do leave(src) end
    for src, r in pairs(runs) do if r.club == key then runs[src] = nil TriggerClientEvent('rsg-nightclubs:client:posters', src, nil) end end
    Live.changed(station(key), true)
    DJ.drop(station(key))
    pcall(MySQL.update.await, 'DELETE FROM rsg_nightclub_staff WHERE club = ?', { key })
    pcall(MySQL.update.await, 'DELETE FROM rsg_nightclub_log WHERE club = ?', { key })
    sync()
    return true
end

---------------------------------------------------------------- the panel in the office
local function upgradePrice(c, kind)
    local share = C.Upgrades[kind].prices[c.data[kind] + 1]
    return share and math.max(1, math.floor(Economy.Price('service', math.max(1, math.floor(c.price * share))))) or nil
end
local function lookPrice(kind) return math.max(1, math.floor(Economy.Price('service', C.Looks[kind].price))) end
local function postersWait(c) return math.max(0, math.ceil((c.posters_at + C.Posters.Cooldown * 60 - os.time()) / 60)) end

local function view(src, key, msg, ...)
    local c = owned[key]
    local cid = core:GetCitizenId(src)
    local r = role(c, cid)
    if not r then return fail('err_club_role') end
    local boss, left = r == 'owner' or r == 'manager', booked(c) and math.ceil((c.dj_until - os.time()) / 60) or nil
    local out = { ok = true, msg = msg, args = { ... }, id = key, area = Clubs[key].area, label = sign(c), role = r, open = c.open, fee = c.fee, maxFee = C.MaxFee, popularity = math.floor(c.popularity * 10 + 0.5) / 10,
        income = income(c), minutes = T.Minutes, dj = booked(c), djLeft = left, looks = c.data, trouble = c.trouble ~= nil,
        posters = { stops = C.Posters.Stops, gain = C.Posters.Gain, pay = r ~= 'owner' and C.Posters.Pay or 0, wait = postersWait(c), busy = runs[src] ~= nil }, guests = {} }
    for _, p in ipairs(people(key)) do
        local pc = core:GetCitizenId(p)
        out.guests[#out.guests + 1] = { id = p, name = DJ.name(p), role = role(c, pc), me = p == src }
    end
    if not boss then return out end
    out.safe, out.safeSize = c.safe, T.SafeSize
    out.residents = {}
    for _, id in ipairs(C.Residents.order) do out.residents[#out.residents + 1] = { id = id, name = C.Residents[id].name, price = C.Residents[id].price } end
    out.djHours, out.djGain, out.djIncome = C.Residents.Hours, C.Residents.Gain, math.floor((C.Residents.Income - 1) * 100 + 0.5)
    out.log = MySQL.query.await('SELECT name, kind, amount, created FROM rsg_nightclub_log WHERE club = ? ORDER BY id DESC LIMIT ?', { key, C.LogRows }) or {}
    if r ~= 'owner' then return out end
    out.sell, out.places, out.staff, out.upgrades, out.signs = math.floor(c.price * C.SellBack), C.Team.Max, {}, {}, Clubs.signs
    for id, s in pairs(c.staff) do out.staff[#out.staff + 1] = { citizenid = id, name = s.name, role = s.role } end
    table.sort(out.staff, function(a, b) return a.name < b.name end)
    for _, kind in ipairs({ 'equipment', 'staff', 'security' }) do
        out.upgrades[#out.upgrades + 1] = { id = kind, level = c.data[kind], max = #C.Upgrades[kind].prices, price = upgradePrice(c, kind), add = math.floor(C.Upgrades[kind].add * 100 + 0.5) }
    end
    out.lookList = {}
    for _, kind in ipairs({ 'sign', 'style', 'rig', 'tint', 'decks', 'ice' }) do out.lookList[#out.lookList + 1] = { id = kind, count = C.Looks[kind].count, price = lookPrice(kind) } end
    return out
end

local TEAM = { owner = true, manager = true, dj = true, bouncer = true }
local BOSS, OWNER, DOOR = { owner = true, manager = true }, { owner = true }, { owner = true, manager = true, bouncer = true }
-- fn(src, record, club, player data, ...) for a team member in the office of their own club. anywhere: also outside the office.
local function office(name, roles, fn, anywhere)
    DJ.callback(name, function(src, ...)
        local at, d = inside[src], core:GetPlayerData(src)
        local c = at and owned[at.club]
        if not c or not d or core:IsDead(src) ~= false or GetPlayerRoutingBucket(src) ~= Clubs[at.club].world then return fail('err_generic') end
        if cuffed(src) then return fail('err_cuffed') end
        if not roles[role(c, d.citizenid) or ''] then return fail('err_club_role') end
        if not anywhere and #(GetEntityCoords(GetPlayerPed(src)) - Clubs.desk) > Clubs.office then return fail('err_club_far') end
        return fn(src, c, at.club, d, ...)
    end)
end

office('club_panel', TEAM, function(src, _, key) return view(src, key) end)

office('club_open', BOSS, function(src, c, key, _, on)
    c.open = on == true
    save(c)
    if not c.open then Live.endAuto(station(key)) end
    show(key)
    sync()
    log('club_open', src, c.open and 'Nightclub opened' or 'Nightclub closed', 'info', key)
    return view(src, key, c.open and 'club_is_open' or 'club_is_closed')
end)
office('club_fee', BOSS, function(src, c, key, _, amount)
    amount = whole(amount, 0, C.MaxFee)
    if not amount then return fail('err_amount') end
    c.fee = amount
    save(c)
    return view(src, key, 'saved')
end)
office('club_withdraw', OWNER, function(src, c, key, _, amount)
    amount = whole(amount, 1, T.SafeSize)
    if not amount then return fail('err_amount') end
    if c.safe < amount then return fail('err_safe') end
    c.safe = c.safe - amount
    save(c)
    if not core:AddMoney(src, C.PayTo, amount, 'business:nightclub') then
        c.safe = c.safe + amount
        save(c)
        return fail('err_generic')
    end
    note(key, DJ.name(src), 'withdraw', amount)
    log('club_withdraw', src, 'Money taken out of the safe', amount >= Config.LogClubAlert and 'alert' or 'success', key, { { name = 'Amount', value = '$' .. amount } })
    return view(src, key, 'club_took', amount)
end)
office('club_book', BOSS, function(src, c, key, _, id)
    local dj = type(id) == 'string' and id ~= 'order' and C.Residents[id]
    if type(dj) ~= 'table' or not dj.mixes then return fail('err_generic') end
    if booked(c) then return fail('err_booked') end
    if c.safe < dj.price then return fail('err_safe') end
    c.safe, c.dj, c.dj_until, c.djOn = c.safe - dj.price, id, os.time() + C.Residents.Hours * 3600, true
    save(c)
    Live.endAuto(station(key)) -- their own set starts
    note(key, DJ.name(src), 'dj', dj.price)
    log('club_dj', src, 'Resident DJ booked', 'info', key, { { name = 'DJ', value = dj.name }, { name = 'Price', value = '$' .. dj.price } })
    show(key)
    sync()
    return view(src, key, 'club_booked', dj.name)
end)

-- Upgrades and looks are paid by the owner, from the bank.
local function pay(src, d, amount) return (d.money.bank or 0) >= amount and core:RemoveMoney(src, 'bank', amount, 'service:nightclub_upgrade') end
local function changed(src, c, key, kind, amount)
    save(c)
    Economy.Collect(amount, 'sales tax: nightclub upgrade')
    note(key, DJ.name(src), 'upgrade', amount)
    log('club_upgrade', src, 'Nightclub changed', 'info', key, { { name = 'What', value = kind }, { name = 'Price', value = '$' .. amount } })
    show(key)
    return view(src, key, 'club_changed')
end
office('club_upgrade', OWNER, function(src, c, key, d, kind)
    if type(kind) ~= 'string' or not C.Upgrades[kind] then return fail('err_generic') end
    local cost = upgradePrice(c, kind)
    if not cost then return fail('err_generic') end
    if not pay(src, d, cost) then return fail('err_bank', cost) end
    c.data[kind] = c.data[kind] + 1
    return changed(src, c, key, kind, cost)
end)
office('club_look', OWNER, function(src, c, key, d, kind, value)
    local look = type(kind) == 'string' and C.Looks[kind]
    value = look and whole(value, 1, look.count)
    if not value or c.data[kind] == value then return fail('err_generic') end
    local cost = lookPrice(kind)
    if not pay(src, d, cost) then return fail('err_bank', cost) end
    c.data[kind] = value
    if kind == 'sign' then -- the name of the station too, without interrupting the music
        DJ.stations[station(key)].label = sign(c)
        TriggerClientEvent('rsg-nightclubs:client:clubLabel', -1, station(key), sign(c))
        sync()
    end
    return changed(src, c, key, kind, cost)
end)

office('club_hire', OWNER, function(src, c, key, _, target, as)
    target = whole(target, 1, 65535)
    if as ~= 'manager' and as ~= 'dj' and as ~= 'bouncer' then return fail('err_generic') end
    local cid = target and target ~= src and inside[target] and inside[target].club == key and core:GetCitizenId(target)
    if not cid or cid == c.owner then return fail('err_nobody') end
    local n = 0
    for id in pairs(c.staff) do if id ~= cid then n = n + 1 end end
    if n >= C.Team.Max then return fail('err_team_full') end
    c.staff[cid] = { name = DJ.name(target), role = as }
    MySQL.query.await('INSERT INTO rsg_nightclub_staff (club, citizenid, name, role) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE role = VALUES(role), name = VALUES(name)', { key, cid, c.staff[cid].name, as })
    DJ.notify(target, 'club_hired', 'success', sign(c), L('role_' .. as))
    log('club_hire', src, 'Staff hired', 'info', key, { { name = 'Name', value = c.staff[cid].name }, { name = 'Role', value = as } })
    show(key)
    sync(target)
    return view(src, key, 'saved')
end)
office('club_fire', OWNER, function(src, c, key, _, cid)
    local who = type(cid) == 'string' and c.staff[cid]
    if not who then return fail('err_nobody') end
    c.staff[cid] = nil
    MySQL.update.await('DELETE FROM rsg_nightclub_staff WHERE club = ? AND citizenid = ?', { key, cid })
    for p, r in pairs(runs) do if r.cid == cid and r.club == key then runs[p] = nil TriggerClientEvent('rsg-nightclubs:client:posters', p, nil) end end
    for _, id in ipairs(GetPlayers()) do
        if core:GetCitizenId(tonumber(id)) == cid then
            sync(tonumber(id))
            local dj = Live.human(station(key))
            if dj == tonumber(id) then Live.sendAway(dj) end
        end
    end
    show(key)
    log('club_fire', src, 'Staff removed', 'info', key, { { name = 'Name', value = who.name } })
    return view(src, key, 'saved')
end)
office('club_eject', DOOR, function(src, c, key, _, target)
    target = whole(target, 1, 65535)
    local cid = target and target ~= src and inside[target] and inside[target].club == key and core:GetCitizenId(target)
    if not cid or role(c, cid) then return fail('err_nobody') end
    local job = core:GetJob(target)
    if job and C.FreeJobs[job.name] then return fail('err_duty') end
    if core:IsDead(target) ~= false or cuffed(target) then return fail('err_nobody') end -- the police take somebody in cuffs out
    banned[key] = banned[key] or {}
    banned[key][cid] = os.time() + C.BanMinutes * 60
    local name = DJ.name(target)
    leave(target)
    DJ.notify(target, 'club_thrown', 'warn', C.BanMinutes)
    log('club_eject', src, 'Player thrown out of a nightclub', 'warn', key, { { name = 'Player', value = name } })
    return view(src, key, 'club_threw', name)
end)

office('club_sell', OWNER, function(src, c, key)
    if buying[key] then return fail('err_busy') end
    buying[key] = true -- nobody can buy it before the old record is gone
    local back, safe = math.floor(c.price * C.SellBack), c.safe
    c.safe = 0
    local ok = release(key)
    buying[key] = nil
    if not ok then c.safe = c.safe + safe return fail('err_generic') end
    if back > 0 then core:PayCharacter(c.owner, 'bank', back, 'refund:nightclub') end
    if safe > 0 then core:PayCharacter(c.owner, 'bank', safe, 'business:nightclub') end
    log('club_sold', src, 'Nightclub sold', 'alert', key, { { name = 'Returned', value = '$' .. back }, { name = 'Safe', value = '$' .. safe } })
    DJ.notify(src, 'club_sold', 'success', back + safe)
    return { ok = true, closed = true }
end)

---------------------------------------------------------------- drinks
local function had(cid)
    local left, now = {}, os.time()
    for _, till in ipairs(drinks[cid] or {}) do if till > now then left[#left + 1] = till end end
    drinks[cid] = left[1] and left or nil
    return left
end
DJ.callback('club_drink', function(src, kind)
    local at, d, drink = inside[src], core:GetPlayerData(src), type(kind) == 'string' and kind ~= 'order' and C.Drinks[kind]
    local c = at and owned[at.club]
    if not c or not d or type(drink) ~= 'table' or not drink.price or core:IsDead(src) ~= false then return fail('err_generic') end
    if cuffed(src) then return fail('err_cuffed') end
    if not c.open then return fail('err_closed') end
    local pos, near = GetEntityCoords(GetPlayerPed(src)), false
    for _, bar in ipairs(Clubs.bars) do if #(pos - vector3(bar.x, bar.y, bar.z + 1.0)) < 5.0 then near = true end end
    if not near then return fail('err_club_far') end
    local list = had(d.citizenid)
    if #list >= C.Drinks.Max then return fail('err_drunk') end
    local cost = Club.drinkPrices()[kind]
    local account = (d.money.cash or 0) >= cost and 'cash' or (d.money.bank or 0) >= cost and 'bank'
    if not account or not core:RemoveMoney(src, account, cost, 'service:nightclub_drink') then return fail('err_money') end
    list[#list + 1] = os.time() + C.Drinks.WearOff * 60
    drinks[d.citizenid] = list
    intoSafe(c, cost - Economy.Collect(cost, 'sales tax: nightclub drink'))
    store(c)
    core:AddNeed(src, 'thirst', drink.thirst)
    return { ok = true, price = cost, count = #list }
end)

---------------------------------------------------------------- troublemakers
local function reputation(src, points)
    local R = C.Reputation
    if not R or points <= 0 or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function() pcall(function() exports['rsg-reputation']:Add(src, R.track, points, 'job_bar') end) end)
end
local function nextTrouble(c)
    local wait = math.random(C.Trouble.Min * 60, C.Trouble.Max * 60)
    c.troubleAt = os.time() + math.floor(wait * (1 + c.data.security * C.Upgrades.security.add))
end
local function trouble(c, now)
    if not C.Trouble then return end
    if c.trouble then
        if now < c.trouble.till then return end
        c.trouble = nil
        popular(c, -C.Trouble.Lost)
        tellTeam(c, 'trouble_lost', 'warn', sign(c))
        nextTrouble(c)
        return show(c.key)
    end
    local team = false
    for _, src in ipairs(people(c.key)) do if role(c, core:GetCitizenId(src)) then team = true end end
    if not team or not c.open then c.troubleAt = nil return end
    if not c.troubleAt then return nextTrouble(c) end
    if now < c.troubleAt then return end
    c.trouble = { spot = math.random(#Clubs.trouble), look = math.random(1000), till = now + C.Trouble.Seconds }
    show(c.key)
    for _, src in ipairs(people(c.key)) do if role(c, core:GetCitizenId(src)) then DJ.notify(src, 'trouble_new', 'warn') end end
end
office('club_throw', TEAM, function(src, c, key)
    if not c.trouble then return fail('err_generic') end
    local s = Clubs.trouble[c.trouble.spot]
    if #(GetEntityCoords(GetPlayerPed(src)) - vector3(s.x, s.y, s.z + 1.0)) > 4.5 then return fail('err_club_far') end
    c.trouble = nil
    popular(c, C.Trouble.Won)
    nextTrouble(c)
    store(c)
    show(key)
    if C.Reputation then reputation(src, C.Reputation.trouble) end
    return { ok = true, gain = C.Trouble.Won }
end, true)

---------------------------------------------------------------- posters at the other clubs
local function endRun(src, key, kind, ...)
    if not runs[src] then return end
    runs[src] = nil
    TriggerClientEvent('rsg-nightclubs:client:posters', src, nil)
    if key then DJ.notify(src, key, kind, ...) end
end
office('club_posters', TEAM, function(src, c, key, d)
    if runs[src] then return fail('err_run') end
    if postersWait(c) > 0 then return fail('err_posters', postersWait(c)) end
    local others = {}
    for _, k in ipairs(Clubs.order) do if k ~= key then others[#others + 1] = k end end
    for i = #others, 2, -1 do local j = math.random(i) others[i], others[j] = others[j], others[i] end
    local stops = {}
    for i = 1, math.min(C.Posters.Stops, #others) do stops[i] = others[i] end
    c.posters_at = os.time()
    store(c)
    runs[src] = { club = key, cid = d.citizenid, stops = stops, n = 1, from = Clubs[key].out, at = GetGameTimer(), till = GetGameTimer() + C.Posters.Minutes * 60000 }
    TriggerClientEvent('rsg-nightclubs:client:posters', src, { stop = stops[1], n = 1, of = #stops, minutes = C.Posters.Minutes })
    log('club_posters', src, 'Putting up posters', 'info', key)
    return view(src, key, 'posters_go', #stops)
end)
DJ.callback('club_poster', function(src)
    local r = runs[src]
    if not r then return fail('err_generic') end
    local c = owned[r.club]
    local club, why = atDoor(src, r.stops[r.n])
    if not club then return fail(why) end
    if not c or not role(c, r.cid) or core:GetCitizenId(src) ~= r.cid then endRun(src) return fail('err_generic') end
    local far, took = #(vector3(club.out.x, club.out.y, 0.0) - vector3(r.from.x, r.from.y, 0.0)), (GetGameTimer() - r.at) / 1000
    if took < far / C.Posters.MaxSpeed then
        if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Flag(src, 'nightclub_posters', ('%.0f m in %.0f s'):format(far, took), 1) end
        return fail('err_fast')
    end
    popular(c, C.Posters.Gain)
    if r.cid ~= c.owner and C.Posters.Pay > 0 and c.safe >= C.Posters.Pay then
        c.safe = c.safe - C.Posters.Pay
        core:AddMoney(src, C.PayTo, C.Posters.Pay, 'job:nightclub')
    end
    store(c)
    if r.n >= #r.stops then
        endRun(src, 'posters_done', 'success', #r.stops, sign(c))
        if C.Reputation then reputation(src, C.Reputation.posters) end
        note(r.club, DJ.name(src), 'posters', #r.stops)
    else
        r.from, r.at, r.n = club.out, GetGameTimer(), r.n + 1
        TriggerClientEvent('rsg-nightclubs:client:posters', src, { stop = r.stops[r.n], n = r.n, of = #r.stops, minutes = math.ceil((r.till - GetGameTimer()) / 60000) })
    end
    return { ok = true }
end)

---------------------------------------------------------------- time
local function trade(c)
    local gain = -T.Loss * math.max(0, 1 - c.data.staff * C.Upgrades.staff.add)
    if booked(c) then gain = gain + C.Residents.Gain end
    gain = gain + math.min(c.heat, C.LiveDj.Max)
    c.heat = 0
    if c.open then
        local before = c.safe
        intoSafe(c, income(c))
        popular(c, gain)
        if before < T.SafeSize and c.safe >= T.SafeSize then tellTeam(c, 'club_safe_full', 'warn', sign(c)) end
    else
        popular(c, -T.Loss / 2) -- a closed club is forgotten slowly
    end
    save(c)
    show(c.key)
end

-- Music for a club where nobody plays: the booked DJ's mixes, or any mix of the house.
local function music(c)
    local id = station(c.key)
    if not c.open or not Config.Songs.mixes or #people(c.key) == 0 or Live.playing(id) or Live.human(id) then return end
    local dj = booked(c)
    local list = dj and C.Residents[dj].mixes
    if not list and not C.House then return end
    local song = Songs.resolve({ kind = 'mix', ref = list and list[math.random(#list)] or Mixes.list[math.random(#Mixes.list)].id })
    if song then Live.auto(id, song, dj and C.Residents[dj].name or sign(c)) end
end

local function every(seconds, fn)
    CreateThread(function()
        while true do
            Wait(seconds * 1000)
            local list = {}
            for _, c in pairs(owned) do list[#list + 1] = c end
            for _, c in ipairs(list) do
                if owned[c.key] == c then
                    local ok, err = pcall(fn, c)
                    if not ok then print(('^1[rsg-nightclubs] club %s: %s^0'):format(c.key, tostring(err))) end
                end
            end
        end
    end)
end

local function start()
    local minute = 0
    every(2, function(c)
        if c.djOn and not booked(c) then
            c.djOn, c.dj = nil, nil
            Live.endAuto(station(c.key))
            tellTeam(c, 'club_dj_over', 'info', sign(c))
            show(c.key)
            sync()
        end
        music(c)
        trouble(c, os.time())
    end)
    every(60, function(c)
        local dj, on = Live.human(station(c.key))
        if dj and on then c.heat = c.heat + C.LiveDj.PerGuest * math.max(0, #people(c.key) - 1) end
        c.minute = (c.minute or 0) + 1
        if c.minute % T.Minutes == 0 then trade(c) end
    end)
    CreateThread(function()
        while true do
            Wait(3000)
            local now = GetGameTimer()
            for src, at in pairs(inside) do
                local ped = GetPlayerPed(src)
                if GetPlayerRoutingBucket(src) ~= Clubs[at.club].world then clear(src)
                elseif ped ~= 0 and now - at.at > 25000 and #(GetEntityCoords(ped) - Clubs.centre) > 90.0 then clear(src) end
            end
            for src, r in pairs(runs) do if now > r.till then endRun(src, 'posters_late', 'warn') end end
            minute = minute + 1
            if minute % 200 == 0 then -- tidy up what is over
                local time = os.time()
                for id, till in pairs(visits) do if till <= time then visits[id] = nil end end
                for _, list in pairs(banned) do for cid, till in pairs(list) do if till <= time then list[cid] = nil end end end
                for cid in pairs(drinks) do had(cid) end
            end
        end
    end)
end

---------------------------------------------------------------- players, staff command, start
AddEventHandler('rsg-core:server:respawned', clear)
AddEventHandler('rsg-core:server:playerLoaded', function(src) if DJ.ready then sync(src) end end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src) endRun(src) clear(src) end)
AddEventHandler('playerDropped', function() inside[source], runs[source], leaving[source] = nil, nil, nil end)
AddEventHandler('rsg-core:server:characterDeleted', function(cid)
    for key, c in pairs(owned) do
        if c.owner == cid then CreateThread(function() release(key) end) else c.staff[cid] = nil end
    end
    MySQL.update('DELETE FROM rsg_nightclub_staff WHERE citizenid = ?', { cid })
end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src, at in pairs(inside) do restore(src, at.club) end -- the client puts itself outside when its half stops
end)

RegisterCommand(C.ReleaseCommand, function(src, args)
    if src ~= 0 and not DJ.staff(src) then return DJ.notify(src, 'err_staff', 'error') end
    local key = args and args[1]
    if not key or not owned[key] then
        local keys = {}
        for k in pairs(owned) do keys[#keys + 1] = k end
        table.sort(keys)
        local text = 'Owned: ' .. (keys[1] and table.concat(keys, ', ') or '-')
        if src == 0 then return print(text) end
        return core:Notify(src, { description = text, type = 'info' })
    end
    if buying[key] then return end
    buying[key] = true
    log('club_released', src ~= 0 and src or nil, 'Nightclub taken back by staff', 'admin', key, { { name = 'Owner', value = owned[key].owner_name } })
    local ok = release(key)
    buying[key] = nil
    if src == 0 then print(ok and key .. ' is for sale again.' or 'That did not work.') else DJ.notify(src, ok and 'club_released' or 'err_generic', ok and 'success' or 'error') end
end, false)

-- For staff (rsg-admin): every club that has an owner.
exports('GetTaken', function()
    local list = {}
    for key, c in pairs(owned) do list[#list + 1] = { key = key, label = ('%s (%s)'):format(sign(c), Clubs[key].area), owner = c.owner, name = c.owner_name, price = c.price, safe = c.safe } end
    return list
end)
-- For staff: takes a club back without paying anything. owner: who has it according to the caller.
exports('TakeBack', function(key, owner)
    local c = owned[key]
    if not c or c.owner ~= owner or buying[key] then return false end
    buying[key] = true
    log('club_released', nil, 'Nightclub taken back by staff', 'admin', key, { { name = 'Owner', value = c.owner_name } })
    local ok = release(key)
    buying[key] = nil
    return ok
end)
exports('GetClubOwner', function(key) return owned[key] and owned[key].owner or nil end)
exports('GetClubRole', function(src, key) return owned[key] and role(owned[key], core:GetCitizenId(src)) or nil end)
exports('GetClubOf', function(src) return inside[tonumber(src)] and inside[tonumber(src)].club or nil end)

-- Called once the tables are there and before the players' games ask for the stations.
function Club.load()
    if not C.Enabled then return end
    MySQL.update.await('DELETE FROM rsg_nightclub_log WHERE created < ?', { os.time() - C.LogKeepDays * 86400 })
    for _, row in ipairs(MySQL.query.await('SELECT * FROM rsg_nightclubs') or {}) do
        if def(row.club) then
            local c = record(row)
            c.djOn = booked(c) and true or nil
            owned[row.club] = c
            build(c)
        end
    end
    for _, s in ipairs(MySQL.query.await('SELECT * FROM rsg_nightclub_staff') or {}) do
        if owned[s.club] then owned[s.club].staff[s.citizenid] = { name = s.name, role = s.role } end
    end
    start()
    CreateThread(function() Wait(0) sync() end)
end
