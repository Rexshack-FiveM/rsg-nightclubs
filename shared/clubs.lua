-- The nightclubs players can buy: the ten buildings of the game, which all share one interior. Every club is its own world
-- (routing bucket), so guests of two clubs never meet. Positions come from the game's nightclub scripts.
Config.Clubs = {
    Enabled = true,
    MaxPerPlayer = 1,        -- clubs one character may own
    SellBack = 0.5,          -- part of the price paid that comes back on selling
    PayTo = 'bank',          -- where money from the safe goes: 'bank' or 'cash'
    DoorDistance = 2.5,
    ReleaseCommand = 'clubrelease', -- staff: puts a club up for sale again without paying the owner
    LeaveCommand = 'clubleave',     -- everybody: out of the club, when the door does not work
    LeaveSeconds = 10,              -- how long to stand still for it away from the door
    Blip = { sprite = 614, scale = 0.75, mine = 5, forSale = 3, other = 27 }, -- false for none
    BlipOwner = '%s (%s)', -- name on the map once it has an owner: the club, then the owner. false leaves the owner out
    -- NPCs to target: a doorman at every club (buy, go in, posters) and a manager in the office (the owner's page). false for none:
    -- then the door itself, the desk and the safe are the only places to target.
    Npc = { Door = 's_m_m_bouncer_01', Office = 'ig_tonyprince', Range = 60.0 }, -- Range: metres at which a doorman appears
    Screens = 'old',         -- the big screens: 'old' for the game's first ones, 'new' for its later ones (stayed blank in game), false to leave them blank
    FreeJobs = { police = true, ambulance = true }, -- never pay at the door and may come in when it is closed
    MaxFee = 250,            -- most an owner can ask at the door

    -- Every Minutes minutes an open club earns money for its safe, also while the owner is away.
    -- Earned: price of the club x Share x (AtZero to AtFull, by popularity).
    Trade = { Minutes = 10, Share = 0.0004, AtZero = 0.25, AtFull = 1.3, SafeSize = 40000, Popularity = 30, Loss = 0.6 }, -- Loss: popularity lost each time
    Upgrades = {             -- prices: parts of what the club cost
        equipment = { prices = { 0.12, 0.25 }, add = 0.15 }, -- more income per level
        staff     = { prices = { 0.08, 0.16 }, add = 0.30 }, -- less popularity lost per level
        security  = { prices = { 0.06, 0.12 }, add = 0.40 }, -- longer between two troublemakers per level
    },
    Looks = {                -- how many there are, and what a change costs
        sign  = { count = 9, price = 5000 },
        style = { count = 3, price = 15000 },
        rig   = { count = 4, price = 8000 },
        tint  = { count = 4, price = 2000 },
        decks = { count = 4, price = 4000 },
        ice   = { count = 2, price = 3000 }, -- 1 without, 2 with
    },
    -- The four resident DJs of the game. Paid from the safe. They play the mixes the game has for them while no player is at the decks.
    Residents = {
        order = { 'solomun', 'tale', 'dixon', 'madonna' },
        Hours = 2, Gain = 2.0, Income = 1.15, -- popularity gained with every trade, and income multiplied by, while booked
        solomun = { name = 'Solomun', price = 500, mixes = { 'club1_1', 'club1_2', 'club1_3' } },
        tale    = { name = 'Tale Of Us', price = 500, mixes = { 'club2_1', 'club2_2', 'club2_3' } },
        dixon   = { name = 'Dixon', price = 500, mixes = { 'club3_1', 'club3_2', 'club3_3' } },
        madonna = { name = 'The Black Madonna', price = 500, mixes = { 'club4_1', 'club4_2', 'club4_3' } },
    },
    House = true,            -- the game's mixes play quietly on when nobody is at the decks and no DJ is booked
    -- A player at the decks with music on: popularity per minute for every guest (the DJ not counted), and the most per trade.
    LiveDj = { PerGuest = 0.15, Max = 4.0 },
    Visit = { Gain = 0.5, Max = 5.0 }, -- popularity for the first visit of a character in 24 hours, and the most in 24 hours
    Drinks = {
        order = { 'beer', 'shot', 'champagne' }, Max = 5, WearOff = 4, -- drinks somebody can have in them, minutes until one wears off
        beer = { price = 12, thirst = 12 }, shot = { price = 18, thirst = 4 }, champagne = { price = 150, thirst = 10 },
    },
    -- Now and then a customer makes trouble while somebody of the team is inside.
    Trouble = { Min = 8, Max = 20, Seconds = 180, Won = 2.0, Lost = 3.0 }, -- Min and Max: minutes. false for none
    -- Putting up posters at other clubs. The pay comes out of the safe, for staff only.
    Posters = { Stops = 5, Gain = 3.0, Pay = 40, Minutes = 30, Cooldown = 30, MaxSpeed = 60.0 },
    Team = { Max = 8 },
    BanMinutes = 60,         -- how long somebody who was thrown out stays out
    Reputation = { track = 'business', trouble = 1, posters = 3 }, -- needs rsg-reputation; false for none
    LogRows = 30, LogKeepDays = 30,
}

Clubs = {
    order = { 'mesa', 'missionrow', 'strawberry', 'vinewoodwest', 'cypress', 'delperro', 'airport', 'elysian', 'downtown', 'vespucci' },
    -- out: the pavement in front of the door. npc: where the doorman stands (x, y, height of the ground, direction). case: the number of the building in the game's file names.
    mesa         = { case = 0, area = 'La Mesa', price = 380000, out = vector4(759.851, -1332.668, 26.28, 264.4), npc = vector4(758.029, -1331.955, 26.28, 264.4) },
    missionrow   = { case = 1, area = 'Mission Row', price = 420000, out = vector4(347.656, -976.343, 28.317, 359.0), npc = vector4(349.233, -977.616, 28.381, 359.0) },
    strawberry   = { case = 2, area = 'Strawberry', price = 360000, out = vector4(-118.401, -1258.787, 28.311, 278.6), npc = vector4(-120.538, -1261.784, 28.308, 278.6) },
    vinewoodwest = { case = 3, area = 'West Vinewood', price = 480000, out = vector4(7.887, 219.702, 106.778, 254.2), npc = vector4(6.025, 218.666, 106.565, 254.2) },
    cypress      = { case = 4, area = 'Cypress Flats', price = 350000, out = vector4(868.081, -2098.525, 29.376, 34.2), npc = vector4(869.439, -2097.189, 29.39, 34.2) },
    delperro     = { case = 5, area = 'Del Perro', price = 500000, out = vector4(-1286.616, -650.108, 25.585, 38.2), npc = vector4(-1284.782, -648.622, 25.617, 38.2) },
    airport      = { case = 6, area = 'LSIA', price = 370000, out = vector4(-679.074, -2460.94, 12.944, 145.8), npc = vector4(-679.536, -2458.758, 12.944, 145.8) },
    elysian      = { case = 7, area = 'Elysian Island', price = 340000, out = vector4(192.302, -3167.423, 4.79, 100.0), npc = vector4(192.332, -3165.303, 4.79, 100.0) },
    downtown     = { case = 8, area = 'Downtown Vinewood', price = 520000, out = vector4(371.922, 255.041, 101.962, 343.0), npc = vector4(373.753, 254.329, 101.96, 343.0) },
    vespucci     = { case = 9, area = 'Vespucci Canals', price = 460000, out = vector4(-1171.854, -1152.705, 4.658, 284.4), npc = vector4(-1172.448, -1150.089, 4.664, 284.4) },
    signs = { 'Galaxy', 'Studio Los Santos', 'Omega', 'Technologie', 'Gefängnis', 'Maisonette', "Tony's Fun House", 'The Palace', 'Paradise' },

    -- The interior. Heights are of the floor.
    ipl = 'ba_int_placement_ba_interior_0_dlc_int_01_ba_milo_',
    centre = vector3(-1604.664, -3012.583, -78.0),
    door = vector4(-1569.4, -3016.4, -75.41, 0.0),
    desk = vector3(-1615.5, -3016.0, -76.2),
    safe = vector3(-1621.0, -3009.2, -76.2),
    manager = vector4(-1616.029, -3010.531, -76.205, 240.0), -- the NPC in the office, looking at the door
    office = 14.0,           -- metres around the desk in which the panel works
    bars = { vector3(-1577.6, -3015.0, -80.01), vector3(-1586.0, -3012.8, -77.01) },
    barmen = { { 's_m_y_clubbar_01', vector4(-1578.451, -3016.493, -80.01, 358.0) }, { 's_f_y_clubbar_01', vector4(-1584.764, -3015.29, -77.01, 141.8) } },
    cashier = vector4(-1572.271, -3013.729, -75.31, 278.4),
    dj = vector4(-1603.7, -3012.6, -78.8, 270.0), -- behind the decks, looking at the dance floor
    trouble = { vector4(-1590.62, -3014.48, -80.01, 90.0), vector4(-1596.93, -3018.41, -80.01, 0.0), vector4(-1599.42, -3008.31, -80.01, 180.0), vector4(-1578.64, -3014.2, -80.01, 90.0) },
    -- The game's own light rigs around the dance floor, for the light show of the DJ.
    rigs = { { -1591.6, -3013.75, -77.38 }, { -1591.6, -3010.7, -77.38 }, { -1594.38, -3008.33, -77.38 }, { -1597.73, -3008.33, -77.38 }, { -1602.37, -3018.95, -77.38 } },
    lasers = { { -1606.63, -3010.43, -75.71 }, { -1606.63, -3014.95, -75.71 } },
    floor = { -1596.5, -3012.6 },
}
local BUCKET = 34000
for i, key in ipairs(Clubs.order) do Clubs[key].world = BUCKET + i end

-- The DJ station of a club. It is never saved: the building brings the decks.
function Clubs.station(key, label)
    local raw = Places.station('nightclub', label, false)
    local function aim(kind, at, tilt, more)
        local part = { kind = kind, model = '', pos = { x = at[1], y = at[2], z = at[3] },
            rot = { x = tilt, y = 0, z = math.deg(math.atan(Clubs.floor[1] - at[1], at[2] - Clubs.floor[2])) } }
        for k, v in pairs(more) do part[k] = v end
        raw.parts[#raw.parts + 1] = part
    end
    for _, at in ipairs(Clubs.rigs) do aim('light', at, -18, { beam = 9, spread = 7 }) end
    for _, at in ipairs(Clubs.lasers) do aim('laser', at, -8, { beam = 24, rays = 5 }) end
    for _, p in ipairs(raw.parts) do if p.kind == 'crowd' then p.count = 26 end end
    local s = Station.clean(raw)
    s.world, s.club = Clubs[key].world, key
    return s
end
