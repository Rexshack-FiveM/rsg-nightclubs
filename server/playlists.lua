-- Playlists belong to a character and work at every station.
local core = DJ.core
local P = Config.Playlists

local function songs(raw)
    local ok, list = pcall(json.decode, raw or '[]')
    return ok and type(list) == 'table' and list or {}
end
local function all(cid)
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT id, name, tracks FROM rsg_dj_playlists WHERE citizenid = ? ORDER BY name', { cid }) or {}) do
        out[#out + 1] = { id = r.id, name = r.name, songs = songs(r.tracks) }
    end
    return out
end
local function one(cid, id)
    id = math.tointeger(tonumber(id))
    local r = id and MySQL.single.await('SELECT id, name, tracks FROM rsg_dj_playlists WHERE id = ? AND citizenid = ?', { id, cid })
    return r and { id = r.id, name = r.name, songs = songs(r.tracks) } or nil
end
local function store(p) return MySQL.update.await('UPDATE rsg_dj_playlists SET tracks = ?, updated = ? WHERE id = ?', { json.encode(p.songs), os.time(), p.id }) end

DJ.callback('playlists', function(src) return { ok = true, lists = all(core:GetCitizenId(src)) } end)

-- One callback for every change, so that two changes by one player never cross.
DJ.callback('playlist', function(src, what, id, a)
    local cid = core:GetCitizenId(src)
    if what == 'create' then
        local name = Station.text(a, 40)
        if not name or name == '' then return DJ.fail('err_label') end
        if (MySQL.scalar.await('SELECT COUNT(*) FROM rsg_dj_playlists WHERE citizenid = ?', { cid }) or 0) >= P.max then return DJ.fail('err_lists_full') end
        MySQL.insert.await('INSERT INTO rsg_dj_playlists (citizenid, name, tracks, updated) VALUES (?, ?, ?, ?)', { cid, name, '[]', os.time() })
    else
        local p = one(cid, id)
        if not p then return DJ.fail('err_generic') end
        if what == 'rename' then
            local name = Station.text(a, 40)
            if not name or name == '' then return DJ.fail('err_label') end
            MySQL.update.await('UPDATE rsg_dj_playlists SET name = ? WHERE id = ?', { name, p.id })
        elseif what == 'delete' then
            MySQL.update.await('DELETE FROM rsg_dj_playlists WHERE id = ?', { p.id })
        elseif what == 'add' then
            if #p.songs >= P.songs then return DJ.fail('err_list_full') end
            local song, err, arg = Songs.resolve(a)
            if not song then return DJ.fail(err, arg) end
            for _, x in ipairs(p.songs) do if x.kind == song.kind and x.ref == song.ref then return DJ.fail('err_in_list') end end
            p.songs[#p.songs + 1] = song
            store(p)
        elseif what == 'take' then
            local i = math.tointeger(tonumber(a))
            if not i or not p.songs[i] then return DJ.fail('err_generic') end
            table.remove(p.songs, i)
            store(p)
        else
            return DJ.fail('err_generic')
        end
    end
    return { ok = true, lists = all(cid) }
end)

-- Puts a whole playlist in the queue.
Live.control('queuelist', function(src, id, st, list)
    local cid = core:GetCitizenId(src)
    local p = one(cid, list)
    if not p or st.dj ~= src then return DJ.fail('err_generic') end
    local ready = {}
    for _, x in ipairs(p.songs) do
        -- Songs were checked when they were added. Files can be gone since, and settings can have changed.
        local song = x.kind ~= 'youtube' and Songs.resolve(x) or (x.kind == 'youtube' and Config.Songs.youtube and { kind = x.kind, ref = x.ref, title = x.title, len = x.len or 0, art = x.art }) or nil
        if song then ready[#ready + 1] = song end
    end
    if not ready[1] then return DJ.fail('err_list_empty') end
    local n = Live.enqueue(id, ready, { name = st.djName, src = src, cid = cid })
    if n == 0 then return DJ.fail('err_queue_full') end
    return { ok = true, count = n }
end)
