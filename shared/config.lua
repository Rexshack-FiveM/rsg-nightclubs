Config = {}

Config.AutoDatabase = true   -- create the tables on start (false: import sql/rsg-nightclubs.sql yourself)
Config.Ace = 'rsg.admin'     -- staff permission for the station creator
Config.ModAce = 'rsg.mod'    -- may also use /djstop
Config.Commands = {
    creator = 'dj',          -- staff: the station creator
    stop = 'djstop',         -- staff: stops the closest station; "djstop all" stops every station
    sound = 'music',         -- everybody: own volume, video, lights
    dance = 'dance',         -- everybody: dance to the music; "dance 12" asks player 12 to dance along
}

-- Using a booth: aim at it with rsg-target, or stand at it and press E when rsg-target is not running.
Config.UseTarget = true
Config.BoothDistance = 3.0   -- metres from the booth to open the DJ page
Config.LeaveDistance = 25.0  -- a DJ who goes further away than this ...
Config.LeaveSeconds = 30     -- ... for this long loses the decks. The music plays on (without end when the DJ left repeat on).
Config.Animation = true

-- What can be played.
Config.Songs = {
    mixes = true,            -- the club mixes that are part of the game
    media = true,            -- files in html/media (mp3, m4a, ogg, wav, flac, mp4, webm). Restart rsg-nightclubs after adding files.
    youtube = true,          -- YouTube links, played in YouTube's own player. Searching by name needs a key: set rsg_dj_youtube_key
    -- Web addresses players may link files from (https only, subdomains included). Every listener's game connects to the address, so
    -- whoever runs it sees the players' IP addresses: only add hosts you trust.
    hosts = {},              -- for example { 'archive.org' }
    maxMinutes = 180,        -- longest song or mix
    maxQueue = 60,
    searchResults = 12,
    searchCooldown = 3,      -- seconds between two searches on YouTube by the same player
}
Config.Playlists = { max = 20, songs = 150 }     -- per character
Config.Requests = { perPlayer = 2, max = 20 }    -- songs that guests can ask for, where the station allows it

Config.Sound = {
    volume = 60,             -- of a new station, 0 to 100
    boothRadius = 25.0,      -- a station without speakers sounds from the booth, this far
    curve = 1.6,             -- how fast it gets quieter with distance (1 = evenly)
    walls = 0.35,            -- how much is left when the speaker is in another room or building, 0 to 1
    vehicle = 0.6,           -- how much is left inside a car
    update = 100,            -- milliseconds between two volume updates
}
-- The game only plays its mixes at one fixed volume, so they get quieter by coming from further away: this many metres at full
-- volume and just before silence.
Config.Mixes = { near = 1.0, far = 28.0 }
Config.Soundboard = { cooldown = 1200, volume = 0.8 } -- own sounds: put files in html/sounds

-- Screens and light show. Lower these when players lose frames.
Config.Draw = {
    range = 110.0,           -- metres at which screens and lights are drawn
    props = 130.0,           -- metres at which the props of a station are made
    width = 1280, height = 720, -- of the picture on the screens
    curve = 16,              -- strips a curved screen is made of
    spotlights = 10,         -- lights that really light the ground, the closest ones (the beams are always drawn)
}
-- Dancers of the crowd areas. Every player's game makes its own, so they cost the server nothing.
Config.Crowd = {
    range = 70.0,            -- metres at which they are made
    max = 36,                -- most dancers at once around one player
    linger = 8,              -- seconds they stay after the music stopped
    hype = 12,               -- seconds a soundboard sound makes them wild
}
-- Dancing with the command, or with a partner through rsg-target.
Config.Dance = { hit = 0.08, miss = 0.12, decay = 0.025, window = 140, askSeconds = 15, askDistance = 3.0 }
-- Most parts of one kind at a station.
Config.Limits = { booth = 1, stage = 2, speaker = 16, screen = 8, tv = 8, light = 24, laser = 16, smoke = 8, fire = 12, crowd = 3, prop = 40 }
Config.Radius = 90.0         -- parts have to be this close to the booth
Config.Blip = { sprite = 614, colour = 27, scale = 0.8 } -- on the map while music plays, for stations that want it; false for none

-- Discord log (rsg-core webhook channel "dj").
Config.LogEdit = true        -- stations made, changed or removed by staff
Config.LogDecks = true       -- who takes and leaves the decks
Config.LogSongs = true       -- every song that is put on, with its link
Config.LogStop = true        -- /djstop
Config.LogClubs = true       -- clubs: bought, sold, opened, safe, staff, DJs, changes, players thrown out
Config.LogClubAlert = 25000  -- this much or more out of a safe gets the alert level
