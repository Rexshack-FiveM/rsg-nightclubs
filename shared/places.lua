-- DJ equipment that the game itself has placed. Every place becomes a complete station when staff switch it on in the creator.
-- The positions come from the game's own scripts (where its DJs, decks and music are). Coordinates of the booth: the floor under the decks.
-- turn: the booth's heading; the crowd is in front of it. needs: the resource that loads the place, inside or ipl: how to see that it did.
-- quiet: the game's own music there, which is silent while a station plays.
Places = {
    order = { 'unicorn', 'nightclub', 'locker', 'beach' },
    unicorn = { -- the game's strip club script puts its DJ here
        booth = vector3(120.43, -1281.05, 28.48), turn = 309.7, inside = true,
        speakers = { { 125.94, -1281.97, 31.25, 18 }, { 112.3, -1287.3, 31.0, 18 } },
        quiet = { 'LOS_SANTOS_VANILLA_UNICORN_01_STAGE', 'LOS_SANTOS_VANILLA_UNICORN_02_MAIN_ROOM', 'LOS_SANTOS_VANILLA_UNICORN_03_BACK_ROOM' },
    },
    nightclub = {
        booth = vector3(-1602.4, -3012.6, -78.8), turn = 90.0, inside = true, needs = 'rsg-ipl',
        speakers = { { -1601.2, -3012.6, -77.0, 30 }, { -1577.0, -3003.6, -77.0, 20 } },
        crowd = { -1596.0, -3012.4, -80.0, width = 9, depth = 6, count = 16 },
        smoke = { { -1602.932, -3019.1, -79.99 }, { -1597.134, -3008.2, -79.99 } },
        quiet = { 'se_ba_dlc_int_01_main_area', 'se_ba_dlc_int_01_main_area_2', 'se_ba_dlc_int_01_bars', 'se_ba_dlc_int_01_bogs', 'se_ba_dlc_int_01_entry_hall',
            'se_ba_dlc_int_01_entry_stairs', 'se_ba_dlc_int_01_garage', 'se_ba_dlc_int_01_office', 'se_ba_dlc_int_01_rear_l_corridor' },
    },
    locker = {
        booth = vector3(1552.3, 249.93, -49.2), turn = 90.0, inside = true, needs = 'rsg-ipl',
        speakers = { { 1553.4, 244.6, -45.83, 28 }, { 1552.9, 256.5, -45.95, 28 }, { 1570.46, 249.99, -45.29, 15 } },
        crowd = { 1558.0, 249.9, -50.0, width = 9, depth = 6, count = 16 },
        quiet = { 'se_h4_dlc_int_02_h4_lobby', 'se_h4_dlc_int_02_h4_main_front_01', 'se_h4_dlc_int_02_h4_main_front_02', 'se_h4_dlc_int_02_h4_main_bar',
            'se_h4_dlc_int_02_h4_main_room_cutscenes', 'se_h4_dlc_int_02_h4_bogs', 'se_h4_dlc_int_02_h4_entrance_doorway' },
    },
    beach = {
        booth = vector3(4893.39, -4906.0, 2.49), turn = 358.0, ipl = 'h4_beach_party', needs = 'rsg-cayoperico',
        speakers = { { 4896.5, -4908.0, 3.5, 55 }, { 4890.4, -4907.3, 3.5, 55 } },
        crowd = { 4893.2, -4913.0, 2.36, width = 12, depth = 7, count = 18 },
        quiet = { 'se_dlc_hei4_island_beach_party_music_new_01_left', 'se_dlc_hei4_island_beach_party_music_new_02_right',
            'se_dlc_hei4_island_beach_party_music_new_03_reverb', 'se_dlc_hei4_island_beach_party_music_new_04_reverb' },
    },
}

-- Models that are DJ equipment, for "Use decks that are already here".
Places.gear = {
    'prop_dj_deck_01', 'prop_dj_deck_02', 'v_club_vu_djunit', 'v_24_lnb_mesh_djdecks', 'v_club_roc_mixer1', 'v_club_roc_mixer2', 'h4_dj_set_wbeach', 'm25_1_prop_m51_dj_set',
    'ba_prop_battle_dj_stand', 'ba_prop_battle_dj_deck_01a', 'ba_prop_battle_dj_mixer_01a', 'ba_prop_battle_dj_mixer_01b', 'ba_prop_battle_dj_mixer_01c',
    'ba_prop_battle_dj_mixer_01d', 'ba_prop_battle_dj_mixer_01e', 'ba_prop_battle_dj_kit_mixer', 'h4_prop_battle_dj_stand', 'h4_prop_battle_dj_deck_01a',
    'h4_prop_battle_dj_deck_01a_a', 'h4_prop_battle_dj_deck_01b', 'h4_prop_battle_dj_mixer_01a', 'h4_prop_battle_dj_mixer_01b', 'h4_prop_battle_dj_mixer_01c',
    'h4_prop_battle_dj_mixer_01d', 'h4_prop_battle_dj_mixer_01e', 'h4_prop_battle_dj_mixer_01f', 'h4_prop_battle_dj_kit_mixer', 'h4_prop_battle_analoguemixer_01a',
    'h4_prop_battle_rotarymixer_01a', 'h4_prop_h4_turntable_01a', 'sf_prop_sf_dj_desk_01a', 'sf_prop_sf_dj_desk_02a',
}

-- The place whose decks are within so many metres of a position, or nil.
function Places.at(pos, metres)
    for _, key in ipairs(Places.order) do
        local b = Places[key].booth
        if ((pos.x - b.x) ^ 2 + (pos.y - b.y) ^ 2 + (pos.z - b.z) ^ 2) ^ 0.5 <= metres then return key end
    end
end

-- The station of a place, as the creator would save it. Everything is invisible, because the equipment is there.
function Places.station(key, label, public)
    local p = Places[key]
    local parts = { { kind = 'booth', model = '', pos = p.booth, rot = { x = 0, y = 0, z = p.turn } } }
    local function add(kind, at, model, more)
        local part = { kind = kind, model = model, pos = { x = at[1], y = at[2], z = at[3] }, rot = { x = 0, y = 0, z = p.turn } }
        for k, v in pairs(more) do part[k] = v end
        parts[#parts + 1] = part
    end
    for _, s in ipairs(p.speakers) do add('speaker', s, '', { radius = s[4] }) end
    for _, s in ipairs(p.smoke or {}) do add('smoke', s, '', { scale = 4 }) end
    if p.crowd then add('crowd', p.crowd, 'facedj', { width = p.crowd.width, depth = p.crowd.depth, count = p.crowd.count }) end
    return { label = label, parts = parts, public = public == true, requests = true, blip = false }
end
