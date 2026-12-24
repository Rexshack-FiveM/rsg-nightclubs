-- Songs: club mixes of the game, files of the server, YouTube and allowed web addresses. A song is { kind, ref, title, len (seconds, 0 = not known yet), art }.
Songs = { sounds = {} }
local S = Config.Songs
local files, byName = {}, {}
local searched, found, details = {}, {}, {}
local API = 'https://www.googleapis.com/youtube/v3/'

---------------------------------------------------------------- files
local function pretty(name) return Station.text((name:gsub('%.%w+$', ''):gsub('[_]+', ' ')), 120) or name end
AddEventHandler('rsg-nightclubs:server:files', function(media, sounds)
    files, byName, Songs.sounds = {}, {}, {}
    for _, name in ipairs(S.media and media or {}) do
        local title = pretty(name)
        files[#files + 1] = { kind = 'file', ref = name, title = title, len = 0, find = title:lower() }
        byName[name] = files[#files]
    end
    for _, name in ipairs(sounds or {}) do Songs.sounds[#Songs.sounds + 1] = name end
end)
CreateThread(function() TriggerEvent('rsg-nightclubs:server:scan') end)
function Songs.hasFiles() return files[1] ~= nil end

local function mix(m) return { kind = 'mix', ref = m.id, title = m.name, len = m.ms / 1000 } end

---------------------------------------------------------------- YouTube
local function key()
    local k = GetConvar('rsg_dj_youtube_key', '')
    return S.youtube and k ~= '' and k or nil
end
function Songs.canSearch() return key() ~= nil end

local function get(url)
    local p, done = promise.new(), false
    local function finish(res) if not done then done = true p:resolve(res) end end
    PerformHttpRequest(url, function(status, body) finish({ status = status, body = body }) end, 'GET', '', { Accept = 'application/json' })
    SetTimeout(9000, function() finish({ status = 0 }) end)
    local res = Citizen.Await(p)
    local ok, data = pcall(json.decode, res.body or 'null')
    return res.status, ok and type(data) == 'table' and data or nil
end
local function encode(s) return (s:gsub('[^%w%-_%.~]', function(c) return ('%%%02X'):format(c:byte()) end)) end

-- 'PT1H2M3S' -> seconds
function Songs.seconds(iso)
    if type(iso) ~= 'string' then return 0 end
    local function part(letter) return tonumber(iso:match('(%d+)' .. letter)) or 0 end
    local time = iso:match('T(.*)') or ''
    return part('D') * 86400 + (tonumber(time:match('(%d+)H')) or 0) * 3600 + (tonumber(time:match('(%d+)M')) or 0) * 60 + (tonumber(time:match('(%d+)S')) or 0)
end

function Songs.videoId(link)
    local host, rest = link:match('^https?://([%w%.]+)/(.*)$')
    if not host then return end
    host = '.' .. host:lower()
    local id
    if host:find('%.youtube%.com$') then
        id = rest:match('^watch%?v=([%w_%-]+)') or rest:match('^watch%?.*&v=([%w_%-]+)') or rest:match('^shorts/([%w_%-]+)') or rest:match('^live/([%w_%-]+)') or rest:match('^embed/([%w_%-]+)')
    elseif host == '.youtu.be' then
        id = rest:match('^[%w_%-]+')
    end
    return id and #id == 11 and id or nil
end

local function art(id) return ('https://i.ytimg.com/vi/%s/mqdefault.jpg'):format(id) end
local function unescape(s) return (s:gsub('&quot;', '"'):gsub('&#39;', "'"):gsub('&lt;', '<'):gsub('&gt;', '>'):gsub('&amp;', '&')) end

-- Asks YouTube about videos: { [id] = song }, or nil when it does not answer. Videos that cannot be embedded have song.closed.
local function lookup(ids)
    local status, data = get(('%svideos?part=snippet,contentDetails,status&id=%s&key=%s'):format(API, table.concat(ids, ','), encode(key())))
    if status ~= 200 or not data then return end
    local out = {}
    for _, v in ipairs(data.items or {}) do
        local s = v.snippet or {}
        local live = s.liveBroadcastContent and s.liveBroadcastContent ~= 'none'
        out[v.id] = { kind = 'youtube', ref = v.id, title = Station.text(s.title or v.id, 120), len = live and 0 or Songs.seconds((v.contentDetails or {}).duration), art = art(v.id),
            live = live or nil, closed = v.status and v.status.embeddable == false or nil }
        details[v.id] = out[v.id]
    end
    return out
end

local function video(id)
    if details[id] then return details[id] end
    if key() then
        local out = lookup({ id })
        if out then return out[id], 'err_song_gone' end
    end
    local status, data = get(('https://www.youtube.com/oembed?format=json&url=%s'):format(encode('https://www.youtube.com/watch?v=' .. id)))
    if status == 200 and data then
        details[id] = { kind = 'youtube', ref = id, title = Station.text(data.title or id, 120), len = 0, art = art(id) }
        return details[id]
    end
    return nil, status == 0 and 'err_youtube' or 'err_song_gone' -- private, removed or not to be embedded
end

---------------------------------------------------------------- finding and checking
local function allowed(host)
    for _, h in ipairs(S.hosts) do if host == h or host:sub(-#h - 1) == '.' .. h then return true end end
    return false
end

local function copy(t) return { kind = t.kind, ref = t.ref, title = t.title, len = t.len or 0, art = t.art } end

-- A link, or a song from the page -> a checked song, or nil and an error key. Nothing but kind, ref and len is taken from the page.
function Songs.resolve(raw)
    if type(raw) ~= 'table' or type(raw.ref) ~= 'string' or #raw.ref > 250 then return nil, 'err_link' end
    local link, kind = raw.ref:gsub('%s', ''), raw.kind
    local song, err
    if kind == 'file' then
        song = byName[raw.ref]
        if not song then return nil, 'err_song_gone' end
        song = copy(song)
    elseif kind == 'mix' then
        local m = S.mixes and Mixes.byId[raw.ref]
        if not m then return nil, 'err_song_gone' end
        return mix(m)
    elseif kind == 'youtube' or (kind ~= 'link' and Songs.videoId(link)) then
        if not S.youtube then return nil, 'err_link' end
        local id = kind == 'youtube' and link:find('^[%w_%-]+$') and #link == 11 and link or Songs.videoId(link)
        if not id then return nil, 'err_link' end
        song, err = video(id)
        if not song then return nil, err end
        if song.live then return nil, 'err_live' end
        if song.closed then return nil, 'err_song_gone' end
        song = copy(song)
    else
        local host, path = link:match('^https://([%w%.%-]+)(/[^%s"\'<>\\]*)$')
        if not host then return nil, 'err_link' end
        if not allowed(host:lower()) then return nil, 'err_host' end
        local name = path:match('([^/%?#]+)[%?#]?[^/]*$') or host
        song = { kind = 'link', ref = link, title = Station.text(name:gsub('%%20', ' '):gsub('%.%w+$', ''), 120) or host, len = 0 }
    end
    -- The page can read the length of a file. For YouTube the player of a listener reports it.
    if song.len == 0 and song.kind ~= 'youtube' then song.len = Station.number(raw.len, 1, 86400) or 0 end
    if song.len > S.maxMinutes * 60 then return nil, 'err_long', S.maxMinutes end
    return song
end

local function searchMixes(text)
    local out = {}
    for _, m in ipairs(S.mixes and Mixes.list or {}) do if m.name:lower():find(text:lower(), 1, true) then out[#out + 1] = mix(m) end end
    return out
end
local function searchFiles(text)
    local out, words = {}, {}
    for w in text:lower():gmatch('%S+') do words[#words + 1] = w end
    for _, f in ipairs(files) do
        local hit = true
        for _, w in ipairs(words) do if not f.find:find(w, 1, true) then hit = false break end end
        if hit then out[#out + 1] = copy(f) end
        if #out >= 100 then break end
    end
    return out
end

-- where: 'mixes', 'files' or 'youtube'
function Songs.search(src, where, text)
    text = Station.text(text, 80)
    if not text then return DJ.fail('err_generic') end
    if where == 'mixes' then return { ok = true, songs = searchMixes(text) } end
    if where ~= 'youtube' then return { ok = true, songs = searchFiles(text) } end
    if not key() then return DJ.fail('err_no_key') end
    if #text < 2 then return { ok = true, songs = {} } end
    local cached = found[text:lower()]
    if cached and os.time() - cached.at < 7200 then return { ok = true, songs = cached.songs } end
    if searched[src] and os.time() - searched[src] < S.searchCooldown then return DJ.fail('err_fast') end
    searched[src] = os.time()
    local status, data = get(('%ssearch?part=snippet&type=video&videoEmbeddable=true&maxResults=%d&q=%s&key=%s'):format(API, S.searchResults, encode(text), encode(key())))
    if status == 403 or status == 429 then return DJ.fail('err_quota') end
    if status ~= 200 or not data then return DJ.fail('err_youtube') end
    local ids, songs = {}, {}
    for _, item in ipairs(data.items or {}) do if item.id and item.id.videoId then ids[#ids + 1] = item.id.videoId end end
    local info = ids[1] and lookup(ids) or {}
    for _, item in ipairs(data.items or {}) do
        local id = item.id and item.id.videoId
        local song = id and (info[id] or { kind = 'youtube', ref = id, title = Station.text(unescape((item.snippet or {}).title or id), 120), len = 0, art = art(id) })
        if song and not song.live and not song.closed then songs[#songs + 1] = copy(song) end
    end
    found[text:lower()] = { at = os.time(), songs = songs }
    return { ok = true, songs = songs }
end
AddEventHandler('playerDropped', function() searched[source] = nil end)
CreateThread(function() -- answers of YouTube are kept for a while, not for ever
    while true do
        Wait(1800000)
        local now, n = os.time(), 0
        for text, f in pairs(found) do if now - f.at >= 7200 then found[text] = nil end end
        for _ in pairs(details) do n = n + 1 end
        if n > 1000 then details = {} end
    end
end)

---------------------------------------------------------------- what is played a lot
function Songs.played(song)
    MySQL.update('INSERT INTO rsg_dj_plays (ref, kind, title, len, plays, last) VALUES (?, ?, ?, ?, 1, ?) ON DUPLICATE KEY UPDATE plays = plays + 1, last = VALUES(last), title = VALUES(title)',
        { song.ref, song.kind, song.title, math.floor(song.len), os.time() })
end
-- The length of a song became known while it played.
function Songs.learn(song)
    if song.kind == 'file' and byName[song.ref] then byName[song.ref].len = song.len end
    if song.kind == 'youtube' and details[song.ref] then details[song.ref].len = song.len end
    MySQL.update('UPDATE rsg_dj_plays SET len = ? WHERE ref = ?', { math.floor(song.len), song.ref })
end
function Songs.popular()
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT ref, kind, title, len FROM rsg_dj_plays ORDER BY plays DESC, last DESC LIMIT 60') or {}) do
        if (r.kind ~= 'mix' or S.mixes and Mixes.byId[r.ref]) and (r.kind ~= 'file' or byName[r.ref]) and (r.kind ~= 'youtube' or S.youtube) and #out < 30 then
            out[#out + 1] = { kind = r.kind, ref = r.ref, title = r.title, len = r.len, art = r.kind == 'youtube' and art(r.ref) or nil }
        end
    end
    return out
end
