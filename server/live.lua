-- What happens at the stations right now: the DJ, the queue, the song and its time, the light show and the soundboard.
-- The page only asks; who may do what, from where and how often is checked here.
local core = DJ.core
local live = {}      -- [id] = state, made when a station is used for the first time
local decks = {}     -- [player] = id of the station they play at
local watching = {}  -- [player] = id of the station whose page they have open
local pads = {}      -- [id] = time of the last soundboard sound
local nextToken = 0
local M = {}
Live = M

local function state(id)
    local s = DJ.stations[id]
    if not s then return end
    if not live[id] then
        live[id] = { queue = {}, requests = {}, volume = Config.Sound.volume, loop = 'off', shuffle = false, looks = DJ.looks[id] or Station.looks() }
    end
    return live[id], s
end

local function position(st)
    if not st.now then return 0 end
    return (st.pausedAt or GetGameTimer()) - st.start
end

-- What everybody gets: enough to play the song and draw the show.
local function snapshot(st)
    local n = st.now
    return { now = n and { token = n.token, kind = n.kind, ref = n.ref, title = n.title, art = n.art, by = n.by, len = n.len } or nil, at = position(st), paused = st.pausedAt ~= nil,
        volume = st.volume, looks = st.looks, dj = st.djName, clock = GetGameTimer() }
end
local function send(id) if live[id] then TriggerClientEvent('rsg-nightclubs:client:live', -1, id, snapshot(live[id])) end end

-- What the open page gets on top.
local function details(src, id)
    local st, s = state(id)
    local cid = core:GetCitizenId(src)
    local requests = {}
    for _, r in ipairs(st.requests) do
        if st.dj == src or r.cid == cid then requests[#requests + 1] = { token = r.token, title = r.title, by = r.by, len = r.len, art = r.art, mine = r.cid == cid } end
    end
    local queue = {}
    for i, q in ipairs(st.queue) do queue[i] = { token = q.token, kind = q.kind, ref = q.ref, title = q.title, by = q.by, len = q.len, art = q.art } end
    return { queue = queue, requests = requests, loop = st.loop, shuffle = st.shuffle, dj = st.djName, mine = st.dj == src, may = DJ.mayPlay(src, s), ask = s.requests }
end
local function tell(id)
    for src, at in pairs(watching) do if at == id then TriggerClientEvent('rsg-nightclubs:client:details', src, id, details(src, id)) end end
end

---------------------------------------------------------------- songs
local function token() nextToken = nextToken + 1 return nextToken end

local function play(id, song)
    local st, s = state(id)
    st.now, st.pausedAt, st.start, st.failed, st.lengths, st.known = song, nil, GetGameTimer(), {}, nil, nil
    if song and not song.auto then
        Songs.played(song)
        DJ.log(Config.LogSongs, 'song', { src = song.src and core:GetCitizenId(song.src) == song.cid and song.src or nil, title = 'Song put on', level = 'info', fields = { { name = 'Station', value = s.label }, { name = 'Song', value = song.title },
            { name = 'Added by', value = song.by }, { name = 'Link', value = song.kind == 'youtube' and 'https://youtu.be/' .. song.ref or song.ref } } })
    end
    TriggerEvent('rsg-nightclubs:server:song', id, song and { kind = song.kind, ref = song.ref, title = song.title } or nil)
end

-- The next song. skipped: somebody pressed next, so a song on repeat does not start again.
local function advance(id, skipped)
    local st = state(id)
    if not st then return end
    local old = st.now
    if old and st.loop == 'one' and not old.auto and not skipped then
        old.token = token()
        play(id, old)
    else
        if old and st.loop == 'all' and not old.auto and #st.queue < Config.Songs.maxQueue then old.token = token() st.queue[#st.queue + 1] = old end
        local n = #st.queue
        local pick = n > 0 and (st.shuffle and math.random(st.loop == 'all' and n > 1 and n - 1 or n) or 1)
        play(id, pick and table.remove(st.queue, pick) or nil)
    end
    send(id)
    tell(id)
end

-- Adds songs to the end of the queue, or as the next one. Returns how many fitted.
local function enqueue(id, songs, by, first)
    local st, n = state(id), 0
    for _, song in ipairs(songs) do
        if #st.queue >= Config.Songs.maxQueue then break end
        song.token, song.by, song.src, song.cid = token(), by.name, by.src, by.cid
        table.insert(st.queue, first and n + 1 or #st.queue + 1, song)
        n = n + 1
    end
    if n > 0 and (not st.now or st.now.auto) then advance(id, true) else tell(id) end
    return n
end
M.enqueue = enqueue

---------------------------------------------------------------- the decks
local function saveLooks(id)
    local st = live[id]
    if not st or not DJ.stations[id] then return end
    DJ.looks[id] = st.looks
    if DJ.stations[id].club then return end -- kept until the next restart
    MySQL.update('UPDATE rsg_dj_stations SET looks = ? WHERE id = ?', { json.encode(st.looks), id })
end

local function leave(src, why)
    local id = decks[src]
    if not id then return end
    decks[src] = nil
    local st = live[id]
    if not st or st.dj ~= src then return end
    st.dj, st.djName, st.away = nil, nil, nil
    saveLooks(id)
    send(id)
    tell(id)
    DJ.log(Config.LogDecks, 'leave', { src = src, title = 'DJ left the decks', level = 'info', fields = { { name = 'Station', value = DJ.stations[id].label }, { name = 'Why', value = why } } })
end

-- The station a player plays at, when they are close enough and alive. Otherwise nil and an answer.
local function mine(src)
    local id = decks[src]
    local st, s = state(id)
    if not st or st.dj ~= src then return nil, DJ.fail('err_not_dj') end
    if core:IsDead(src) ~= false then return nil, DJ.fail('err_generic') end
    if DJ.gap(src, s) > Config.LeaveDistance then return nil, DJ.fail('err_far') end
    return id, st, s
end
M.mine = mine

-- A callback for the DJ: fn(src, id, state, ...) returns an answer, or nothing for "fine".
local function control(name, fn)
    DJ.callback(name, function(src, ...)
        local id, st = mine(src)
        if not id then return st end
        return fn(src, id, st, ...) or { ok = true }
    end)
end
M.control = control

local function atBooth(src, id)
    local st, s = state(type(id) == 'string' and id or nil)
    if not st or core:IsDead(src) ~= false or Player(src).state.rsg_cuffed then return nil, DJ.fail('err_generic') end
    if DJ.gap(src, s) > Config.BoothDistance + 3.0 then return nil, DJ.fail('err_far') end
    return st, s
end

DJ.callback('open', function(src, id)
    local st, s = atBooth(src, id)
    if not st then return s end
    watching[src] = id
    return { ok = true, details = details(src, id), label = s.label, search = Songs.canSearch(), mixes = Config.Songs.mixes, files = Songs.hasFiles(), sounds = Songs.sounds, hosts = Config.Songs.hosts }
end)
RegisterNetEvent('rsg-nightclubs:server:close', function() watching[source] = nil end)

DJ.callback('take', function(src, id)
    local st, s = atBooth(src, id)
    if not st then return s end
    if not DJ.mayPlay(src, s) then return DJ.fail('err_access') end
    if st.dj and st.dj ~= src then return DJ.fail('err_taken', st.djName) end
    if decks[src] and decks[src] ~= id then leave(src, 'went to another station') end
    decks[src] = id
    st.dj, st.djName, st.away = src, DJ.name(src), nil
    send(id)
    tell(id)
    DJ.log(Config.LogDecks, 'take', { src = src, title = 'DJ took the decks', level = 'info', fields = { { name = 'Station', value = s.label } } })
    return { ok = true }
end)
DJ.callback('leave', function(src) leave(src, 'by choice') return { ok = true } end)

---------------------------------------------------------------- controls
local function find(list, tok) for i, x in ipairs(list) do if x.token == tok then return i, x end end end

control('add', function(src, id, st, raw, first)
    local song, err, arg = Songs.resolve(raw)
    if not song then return DJ.fail(err, arg) end
    if st.dj ~= src then return DJ.fail('err_not_dj') end -- left while YouTube was asked
    if enqueue(id, { song }, { name = st.djName, src = src, cid = core:GetCitizenId(src) }, first == true) == 0 then return DJ.fail('err_queue_full') end
    return { ok = true, title = song.title }
end)
control('next', function(_, id) advance(id, true) end)
control('pause', function(_, id, st, on)
    if not st.now or (st.pausedAt ~= nil) == (on == true) then return end
    if on == true then st.pausedAt = GetGameTimer() else st.start, st.pausedAt = st.start + GetGameTimer() - st.pausedAt, nil end
    send(id)
end)
control('seek', function(_, id, st, seconds)
    seconds = Station.number(seconds, 0, 86400)
    if not st.now or not seconds or st.now.len == 0 then return end
    st.start = (st.pausedAt or GetGameTimer()) - math.floor(math.min(seconds, math.max(0, st.now.len - 1)) * 1000)
    send(id)
end)
control('volume', function(_, id, st, v)
    st.volume = math.floor(Station.number(v, 0, 100) or st.volume)
    send(id)
end)
control('mode', function(_, id, st, loop, shuffle)
    if loop == 'off' or loop == 'one' or loop == 'all' then st.loop = loop end
    if type(shuffle) == 'boolean' then st.shuffle = shuffle end
    tell(id)
end)
control('remove', function(_, id, st, tok)
    local i = find(st.queue, tok)
    if i then table.remove(st.queue, i) tell(id) end
end)
control('clear', function(_, id, st) st.queue = {} tell(id) end)
control('move', function(_, id, st, tok, to)
    local i, song = find(st.queue, tok)
    to = Station.number(to, 1, #st.queue)
    if not i or not to then return end
    table.remove(st.queue, i)
    table.insert(st.queue, math.floor(to), song)
    tell(id)
end)
control('playnow', function(_, id, st, tok)
    local i, song = find(st.queue, tok)
    if not i then return end
    table.remove(st.queue, i)
    table.insert(st.queue, 1, song)
    local shuffle = st.shuffle
    st.shuffle = false
    advance(id, true)
    st.shuffle = shuffle
    tell(id)
end)
control('looks', function(_, id, st, raw)
    st.looks = Station.looks(raw, st.looks)
    send(id)
end)
control('sound', function(_, id, _, name)
    if type(name) ~= 'string' or #name > 160 then return DJ.fail('err_generic') end
    local ok = name:find('^:%l+$') ~= nil -- built in, made by the page
    for _, f in ipairs(Songs.sounds) do if f == name then ok = true end end
    if not ok then return DJ.fail('err_generic') end
    if pads[id] and GetGameTimer() - pads[id] < Config.Soundboard.cooldown then return DJ.fail('err_fast') end
    pads[id] = GetGameTimer()
    TriggerClientEvent('rsg-nightclubs:client:sound', -1, id, name)
end)
DJ.callback('search', function(src, where, text)
    local id = watching[src]
    local s = id and DJ.stations[id]
    if not s then return DJ.fail('err_far') end
    -- Every YouTube search costs a part of the day's allowance: only for whoever can put a song on or ask for one.
    if where == 'youtube' and not DJ.mayPlay(src, s) and not (s.requests and live[id] and live[id].dj) then return DJ.fail('err_access') end
    return Songs.search(src, where, text)
end)
DJ.callback('popular', function(src)
    if not watching[src] then return DJ.fail('err_far') end
    return { ok = true, songs = Songs.popular() }
end)

---------------------------------------------------------------- guests asking for a song
DJ.callback('request', function(src, id, raw)
    local st, s = atBooth(src, id)
    if not st then return s end
    if not s.requests then return DJ.fail('err_no_requests') end
    if not st.dj then return DJ.fail('err_no_dj') end
    local cid, count = core:GetCitizenId(src), 0
    for _, r in ipairs(st.requests) do if r.cid == cid then count = count + 1 end end
    if count >= Config.Requests.perPlayer or #st.requests >= Config.Requests.max then return DJ.fail('err_requests_full') end
    local song, err, arg = Songs.resolve(raw)
    if not song then return DJ.fail(err, arg) end
    if live[id] ~= st then return DJ.fail('err_generic') end -- the station changed meanwhile
    song.token, song.cid, song.by, song.src = token(), cid, DJ.name(src), src
    st.requests[#st.requests + 1] = song
    if st.dj then DJ.notify(st.dj, 'request_new', 'info', song.by, song.title) end
    tell(id)
    return { ok = true, title = song.title }
end)
control('answer', function(_, id, st, tok, yes)
    local i, song = find(st.requests, tok)
    if not i then return end
    if yes == true and #st.queue >= Config.Songs.maxQueue then return DJ.fail('err_queue_full') end
    table.remove(st.requests, i)
    if yes == true then enqueue(id, { song }, { name = song.by, src = song.src, cid = song.cid }) else tell(id) end
    if core:GetCitizenId(song.src) == song.cid then DJ.notify(song.src, yes == true and 'request_yes' or 'request_no', 'info', song.title) end
end)

---------------------------------------------------------------- what the players' games report about the song
-- Only somebody who can hear it counts. The DJ or the player who added the song is believed at once; otherwise two players, or the
-- only one there, have to say the same.
local function believed(st, s, src, what)
    if src == st.dj or (src == st.now.src and core:GetCitizenId(src) == st.now.cid) then return true end
    local listeners = 0
    for _, p in ipairs(GetPlayers()) do if DJ.gap(tonumber(p), s) < DJ.reach(s) + 10.0 then listeners = listeners + 1 end end
    st.failed[what] = st.failed[what] or {}
    st.failed[what][src] = true
    local votes = 0
    for _ in pairs(st.failed[what]) do votes = votes + 1 end
    return votes >= math.min(2, listeners)
end

-- The length is only remembered for the next time when two players report the same one.
local function learn(st, src, value)
    st.lengths = st.lengths or {}
    st.lengths[src] = value
    for other, v in pairs(st.lengths) do
        if other ~= src and math.abs(v - value) <= 2 then
            st.now.len, st.known = value, true
            return Songs.learn(st.now)
        end
    end
end

DJ.callback('report', function(src, id, tok, what, value)
    local st, s = state(type(id) == 'string' and id or nil)
    if not st or not st.now or st.now.token ~= tok or DJ.gap(src, s) > DJ.reach(s) + 40.0 then return DJ.fail('err_generic') end
    if what == 'length' and (st.now.len == 0 or st.lengths and not st.known) then
        value = Station.number(value, 1, 86400)
        if not value then return { ok = true } end
        local new = st.now.len == 0
        if value <= Config.Songs.maxMinutes * 60 then learn(st, src, value) end
        if not new then
            if st.known then send(id) end
            return { ok = true }
        end
        if not st.known and not believed(st, s, src, 'length') then return { ok = true } end
        if value > Config.Songs.maxMinutes * 60 then advance(id, true) return { ok = true } end
        st.now.len = value
        send(id)
    elseif what == 'ended' and st.now.len == 0 and position(st) > 5000 then
        if believed(st, s, src, 'ended') then advance(id) end
    elseif what == 'failed' and believed(st, s, src, 'failed') then
        if st.dj then DJ.notify(st.dj, 'song_failed', 'error', st.now.title) end
        local loop = st.loop
        st.loop = 'off' -- a song that does not play is not repeated
        advance(id, true)
        st.loop = loop
        tell(id)
    end
    return { ok = true }
end)

---------------------------------------------------------------- time
CreateThread(function()
    while true do
        Wait(500)
        for id, st in pairs(live) do
            if not DJ.stations[id] then
                live[id] = nil
            elseif st.now and not st.pausedAt and st.now.len > 0 and position(st) >= st.now.len * 1000 then
                advance(id)
            end
        end
        for src, id in pairs(decks) do
            local st, s = live[id], DJ.stations[id]
            if not st or not s then
                decks[src] = nil
            elseif core:IsDead(src) ~= false then
                leave(src, 'died')
            elseif DJ.gap(src, s) > Config.LeaveDistance then
                st.away = st.away or os.time()
                if os.time() - st.away >= Config.LeaveSeconds then
                    leave(src, 'walked away')
                    DJ.notify(src, 'decks_lost', 'info')
                end
            else
                st.away = nil
            end
        end
    end
end)

---------------------------------------------------------------- players, stopping, exports
DJ.callback('stations', function(src)
    local all = {}
    for id in pairs(DJ.stations) do
        local st = live[id]
        all[#all + 1] = { station = DJ.public(id), live = st and snapshot(st) or nil }
    end
    return { ok = true, stations = all, staff = DJ.staff(src) }
end)

local function gone(src)
    leave(src, 'left the game')
    watching[src] = nil
end
AddEventHandler('rsg-core:server:playerUnloaded', gone)
AddEventHandler('playerDropped', function() gone(source) end)

-- Silence: the queue goes too. The DJ stays unless out is true.
function M.stop(id, out)
    local st = live[id]
    if not st then return false end
    st.queue, st.requests, st.loop, st.shuffle = {}, {}, 'off', false
    if out and st.dj then leave(st.dj, 'sent away by staff') end
    if st.now then play(id, nil) end
    send(id)
    tell(id)
    return true
end
-- A station was changed or removed.
function M.changed(id, removed)
    if removed then
        if live[id] and live[id].dj then decks[live[id].dj] = nil end
        for src, at in pairs(watching) do if at == id then TriggerClientEvent('rsg-nightclubs:client:close', src) watching[src] = nil end end
        live[id] = nil
    elseif live[id] then
        live[id].looks.own = {} -- the part numbers may have changed
        send(id)
        tell(id)
    end
end
-- The station with music that a player can hear, or nil.
function M.around(src)
    for id, st in pairs(live) do
        local s = DJ.stations[id]
        if s and st.now and not st.pausedAt and DJ.gap(src, s) < DJ.reach(s) + 10.0 then return id end
    end
end
function M.playing(id) return live[id] ~= nil and live[id].now ~= nil end
-- For the clubs: the player at the decks, and whether they have music on. st.now.auto marks music that nobody put on.
function M.human(id) local st = live[id] return st and st.dj, st ~= nil and st.now ~= nil and not st.pausedAt end
function M.auto(id, song, by)
    local st = state(id)
    if not st or st.now or #st.queue > 0 then return end
    song.token, song.by, song.auto = token(), by, true
    play(id, song)
    send(id)
    tell(id)
end
function M.sendAway(src) leave(src, 'sent away by the owner') end
function M.endAuto(id) if live[id] and live[id].now and live[id].now.auto then play(id, nil) send(id) tell(id) end end

RegisterCommand(Config.Commands.stop, function(src, args)
    if src ~= 0 and not DJ.staff(src) and not IsPlayerAceAllowed(src, Config.ModAce) then return DJ.notify(src, 'err_staff', 'error') end
    local all, best, gap = args and args[1] == 'all', nil, math.huge
    if src == 0 and not all then return print(('Use "%s all" in the console.'):format(Config.Commands.stop)) end
    for id, st in pairs(live) do
        if st.now and DJ.stations[id] then
            if all then M.stop(id, true) best = id
            else
                local g = DJ.gap(src, DJ.stations[id])
                if g < gap then best, gap = id, g end
            end
        end
    end
    if best and not all then M.stop(best, true) end
    if src ~= 0 then DJ.notify(src, best and 'stopped' or 'nothing_plays', 'info') end
    if best then
        DJ.log(Config.LogStop, 'stop', { src = src ~= 0 and src or nil, title = all and 'All music stopped by staff' or 'Music stopped by staff', level = 'admin', fields = { { name = 'Station', value = all and 'all' or DJ.stations[best].label } } })
    end
end, false)

exports('GetStations', function()
    local out = {}
    for id, s in pairs(DJ.stations) do
        local st = live[id]
        out[#out + 1] = { id = id, label = s.label, coords = DJ.vec(s.pos), club = s.club, dj = st and st.dj or nil, song = st and st.now and st.now.title or nil }
    end
    return out
end)
-- ref: a link, or { kind = 'file', ref = 'song.mp3' }. Call it from a thread: YouTube may have to be asked.
exports('Play', function(id, ref, by)
    if not state(id) then return false, 'err_generic' end
    local song, err = Songs.resolve(type(ref) == 'table' and { kind = ref.kind, ref = ref.ref, len = ref.len } or { ref = ref })
    if not song then return false, err end
    if not state(id) then return false, 'err_generic' end
    return enqueue(id, { song }, { name = Station.text(by, 40) or 'DJ' }) == 1
end)
exports('Stop', function(id) return M.stop(id) end)
exports('SetLooks', function(id, looks)
    local st = state(id)
    if not st then return false end
    st.looks = Station.looks(looks, st.looks)
    send(id)
    return true
end)
