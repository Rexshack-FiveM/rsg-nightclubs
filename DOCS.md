# rsg-nightclubs documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
The server keeps the queue, the clock of the song and the light show of every station, and decides who may change them. Each player's game plays the station that is loudest where they stand, in one hidden page. That page is also the picture on the screens. A player who arrives late starts at the right second.

## Requirements
rsg-core (2.17.4 for the Discord channel) and oxmysql. Optional: rsg-target, rsg-anticheat, rsg-ipl (the inside of the nightclubs), rsg-economy (prices and tax), rsg-reputation.

## Nightclubs of players
Files: `shared/clubs.lua` (settings, places), `server/clubs.lua`, `client/clubs.lua`, `html/club.js`.

All ten buildings share the one nightclub interior of the game. Every club is its own routing bucket (34001 to 34010), so guests of two clubs never meet. Entering and leaving is decided by the server. After a disconnect inside, the player comes back at the door. While somebody is inside, the interior is dressed as the club looks; afterwards everything is put back.

| Key | Building | Price |
|---|---|---|
| `mesa` | La Mesa | 380,000 |
| `missionrow` | Mission Row | 420,000 |
| `strawberry` | Strawberry | 360,000 |
| `vinewoodwest` | West Vinewood | 480,000 |
| `cypress` | Cypress Flats | 350,000 |
| `delperro` | Del Perro | 500,000 |
| `airport` | LSIA | 370,000 |
| `elysian` | Elysian Island | 340,000 |
| `downtown` | Downtown Vinewood | 520,000 |
| `vespucci` | Vespucci Canals | 460,000 |

**NPCs** (`Config.Clubs.Npc`): a doorman stands at every club and opens the page for buying and going in; posters are put up there too. In the office stands a manager who opens the owner's page for the team. `Door` and `Office` are ped models, `false` for none. Places: `npc` of each club and `manager` in `shared/clubs.lua`. Without a doorman (switched off, or the model is missing) the door itself is the target. Without rsg-target, press E at the door and at the desk.

**Earnings** every `Trade.Minutes`, while open and the server runs: price paid x `Share` x (`AtZero` to `AtFull` by popularity), plus 15 percent per equipment level, times 1.15 with a booked DJ. With the defaults a club for 380,000 earns 38 to 197 per 10 minutes before upgrades. Raise `Share` for faster money. The safe holds `SafeSize`.

**Popularity** goes from 0 to 100 and starts at 30.
| What | Change |
|---|---|
| Every payout | -0.6, less with staff training; half of 0.6 while closed |
| Booked DJ | +2 per payout |
| Player at the decks with music on | +0.15 per guest and minute, at most +4 per payout |
| First visit of a character in 24 hours | +0.5, at most +5 in 24 hours |
| Poster | +3 each |
| Troublemaker thrown out, or not stopped within 3 minutes | +2, or -3 |

**Who may do what**
| | Owner | Manager | DJ | Bouncer |
|---|---|---|---|---|
| Play at the decks | yes | yes | yes | no |
| Open, close, entry price, book DJs, see the safe | yes | yes | no | no |
| Throw players out (they stay out for `BanMinutes`) | yes | yes | no | yes |
| Posters, throw out troublemakers | yes | yes | yes | yes |
| Take money out, looks, upgrades, team, sell | yes | no | no | no |

Police and ambulance on duty (`FreeJobs`) never pay, may come in when the club is closed and cannot be thrown out.

**Music**: every club has a DJ station of its own, with the id `club_<key>`. When nobody is at the decks, the booked DJ's mixes play, or any club mix of the game (`House`). A song a player puts on replaces that music at once. Club stations are not in `/dj`.

**Big screens**: they show the video of the song a player puts on, or its title when it has no picture. With the game's own mixes or without music they show the club films of the game, which fit the booked DJ, the light rig and the name of the club. `Config.Clubs.Screens` is `'old'` (the game's first screens, the default), `'new'` (its later ones, which stayed blank in the game) or `false` (blank). Players who switch videos off in `/music` always see the game's films.

**Money in the ledger**: `shop:nightclub` (bought), `service:nightclub_upgrade`, `service:nightclub_entry`, `service:nightclub_drink`, `business:nightclub` (from the safe), `job:nightclub` (posters), `refund:nightclub` (sold back). Prices follow rsg-economy; the tax of a drink does not reach the safe.

When a character is deleted, their club is for sale again.

## Parts of a station
| Part | Most | Notes |
|---|---|---|
| Booth | 1 | Needed. "Nothing to see" uses a booth that is already in the building |
| Stage floor | 2 | 12.5 to 30 m wide, 4 to 16 m deep. Built from containers that are mostly under the ground, with a black skin |
| Speaker | 16 | Each has its own reach. You hear the loudest one. Without speakers the booth sounds, 25 m far |
| Screen | 8 | Any size up to 40 x 20 m, flat or curved |
| TV | 8 | Televisions of the game. All TVs near a player show the same picture |
| Light, laser | 24, 16 | Pattern and colour of their own, or like the rest |
| Smoke, fire | 8, 12 | Fire: torch, barrel, sparks or jet |
| Crowd | 3 | An area with 1 to 30 dancers, facing the DJ or in groups. Flat ground is best |
| Prop | 40 | From the list, or any model name |

All parts must be within 90 m of the booth (`Config.Radius`, `Config.Limits`).

## Creator
**Place** moves a part with a free camera:
| Key | What |
|---|---|
| W A S D, Q, E | Fly, down, up. Shift is faster |
| Mouse wheel | Turn. Ctrl for small steps |
| Arrow up, down | Higher, lower |
| Arrow left, right | Nearer, further while it floats |
| F | Floating, or on the surface you look at |
| Left mouse button | Put it down |
| Right mouse button | Cancel |

Then use the numbers for fine adjustment; Shift makes the steps ten times as big. Smoke and fire always show in the creator. Nothing is kept until you press **Save**. A station more than 100 m away has to be visited before it can be changed.

A station made before 1.1.0 has no crowd yet: edit it and add **Crowd**. "Whole stage" now comes with one.

## Equipment of the game
**Places with DJ equipment** (`shared/places.lua`). The positions come from the game's own scripts.
| Place | Needs | Comes with |
|---|---|---|
| Vanilla Unicorn | nothing, it is in the base game | Booth, 2 speakers |
| Nightclub (the interior of the After Hours clubs) | rsg-ipl, module `after_hours` | Booth, 2 speakers, smoke, crowd |
| Music Locker (under the casino) | rsg-ipl, module `cayo_perico_heist` | Booth, 3 speakers, crowd |
| Beach party on Cayo Perico | rsg-cayoperico with `beachParty = true` | Booth, 2 speakers, crowd |

A place that is not loaded shows "! Not loaded on this server". It can still be switched on. After that it is a normal station: edit, change who can play, or remove it. Only staff can play until you tick "Everybody can play here" or change it later. While a station plays there, the game's own music in that building is silent. rsg-business 1.4.1 leaves its own DJ at the Vanilla Unicorn away when a station is there, from the next time you enter.

**Use decks that are already here** makes a booth without a prop at decks anywhere in the world. Stand where the DJ stands and look over the decks at the crowd. Known DJ models get a small arrow and the booth snaps to them; anything else, such as a table, works by aiming at it. A model counts as known when it is in `Places.gear`.

## Crowd
The dancers are made by each player's own game, so the server and the network do not notice them. They come when music plays, leave shortly after it stops, and players walk through them. They dance calm, lively or wild:
- Nightclub mixes: at the same moments as in the game's own nightclub.
- Files of the server: by how loud the song is right now.
- YouTube, links and the Music Locker mixes: a calm start, then every fourth part is wild. The game cannot measure these.
- A soundboard sound makes them wild for `Config.Crowd.hype` seconds.
- The DJ can set calm, lively or wild under Lights.

## Dancing
Only where music of a station is heard. Alone: Space on the beat raises the bar, missing it lowers it, and doing nothing lets it drop. In the game's own mixes the real beat counts and two marks show it. In other songs the beat is unknown, so an even rhythm counts.
Together: the server checks that both are close, alive, not cuffed, not in a vehicle and hear music. The question is open for `Config.Dance.askSeconds`. One of ten paired dances is chosen by chance. When one stops, both stop.

## Songs
- **Club mixes**: four nightclub DJs and the three Music Locker DJs of the game, 15 to 39 minutes each. They need no download and no internet, so they also work when YouTube does not. The game plays them itself: they have no picture, walls do not muffle them, and their volume comes from distance (`Config.Mixes`). `Config.Songs.mixes = false` hides them.
- **Files** in `html/media`. The list is read when the resource starts.
- **YouTube** plays in YouTube's own player, so a video whose owner forbids embedding does not play. The DJ gets a message and the next song starts. Live streams are refused.
- **Links** to files on other web sites only work for hosts in `Config.Songs.hosts`. Every listener's game connects to that host, so whoever runs it sees the players' IP addresses. Only add hosts you trust. Walls do not muffle these songs.

The same applies to YouTube: listeners connect to YouTube.

## Configuration
`shared/config.lua`:
| Option | Purpose |
|---|---|
| `AutoDatabase`, `Ace`, `ModAce`, `Commands` | Tables on start, permissions, command names |
| `UseTarget`, `BoothDistance`, `LeaveDistance`, `LeaveSeconds`, `Animation` | The booth and the decks |
| `Songs` | Sources, allowed hosts, longest song, queue length, search |
| `Playlists`, `Requests` | Limits per character |
| `Sound` | Volume of a new station, falloff, walls, cars |
| `Soundboard` | Pause between two sounds, volume |
| `Mixes` | How far away the club mixes sound at full and at lowest volume |
| `Crowd` | Distance, most dancers around one player, time they stay. Lower these when players lose frames |
| `Dance` | How fast the bar rises and falls, how exact the beat has to be, asking a partner |
| `Draw` | Distances, size of the picture, real spotlights. Lower these when players lose frames |
| `Limits`, `Radius`, `Blip` | Stations |
| `Config.Clubs` in `shared/clubs.lua` | Nightclubs: prices, earnings, popularity, looks, DJs, drinks, trouble, posters, team, map |
| `Log...` | Discord log switches |

## Commands
| Command | Who | What |
|---|---|---|
| `/dj` | `rsg.admin` | The creator |
| `/djstop`, `/djstop all` | `rsg.admin`, `rsg.mod` | Stop the closest station or all of them. The console can use `djstop all` |
| `/music` | Everybody | Own volume, videos, lights, crowd |
| `/clubrelease`, `/clubrelease mesa` | `rsg.admin`, console | List the owned nightclubs, or put one up for sale again without paying the owner. The safe is lost |
| `/clubleave` | Everybody | Out of a nightclub. At the door at once, elsewhere after standing still for `Config.Clubs.LeaveSeconds` |
| `/dance`, `/dance 12` | Everybody | Dance or stop, or ask player 12 to dance along |

## Exports
Server:
```lua
exports['rsg-nightclubs']:GetStations()  -- { { id, label, coords, dj, song, club }, ... }
exports['rsg-nightclubs']:Play(id, 'https://youtu.be/...', 'Bar')  -- adds to the queue; true, or false and a reason. Call it from a thread
exports['rsg-nightclubs']:Play(id, { kind = 'file', ref = 'song.mp3' })
exports['rsg-nightclubs']:Play(id, { kind = 'mix', ref = 'club1_1' })  -- all names are in shared/mixes.lua
exports['rsg-nightclubs']:Stop(id)
exports['rsg-nightclubs']:GetClubOwner('mesa')    -- citizen ID or nil
exports['rsg-nightclubs']:GetClubRole(src, 'mesa') -- 'owner', 'manager', 'dj', 'bouncer' or nil
exports['rsg-nightclubs']:GetClubOf(src)          -- key of the club the player is in, or nil
exports['rsg-nightclubs']:SetLooks(id, { one = '#60a5fa', bpm = 128, light = { on = true, preset = 'beat', level = 0.8 } })
```
Patterns: `fan`, `sweep`, `cross`, `beat`, `rainbow`, `chase`, `still`. Kinds: `light`, `laser`, `smoke`, `fire`. `crowd` can be `auto`, `low`, `med` or `high`.

Client: `HasBooth(coords, metres)` (is there a booth of a station near these coordinates), `IsPlaying()`, `GetStation()` (`{ id, label, song, dj }` of the station the player hears, or nil), `GetClub()` (key of the club the player is in, or nil).

Event on the server: `rsg-nightclubs:server:song (id, { kind, ref, title } or nil)`.

## Database
The tables keep the names from when this resource was called rsg-dj, so existing stations and playlists stay.

`rsg_dj_stations` (stations and their last light show), `rsg_dj_playlists` (per character), `rsg_dj_plays` (how often songs were put on, for "Played a lot"). The queue is not saved.

`rsg_nightclubs` (owner, price paid, safe, popularity, looks and upgrades), `rsg_nightclub_staff`, `rsg_nightclub_log` (history, kept for `LogKeepDays`).

## Security
- Every request checks the character, the distance and the permission on the server. The creator checks the permission on every request, and every value it sends.
- Players' games get no permissions or citizen IDs of a station.
- A song must come from the server's files, YouTube or an allowed host.
- The length, end or failure of a song reported by the DJ or by whoever added it counts at once. Otherwise two listeners have to say the same. A reported length is only remembered for later when two players report the same one.
- Searching YouTube uses the server's daily allowance. Only players who may play, or who can ask a DJ at the decks for a song, can search there.
- The YouTube key stays on the server.
- Nightclubs: every action needs the role, the right club and a place near the desk, bar, door or troublemaker. Prices come from the server, and nobody pays more at a door than what the page showed. Poster runs that are faster than `MaxSpeed` are refused and reported to rsg-anticheat.
- Handcuffs: a player in cuffs cannot go in or out, buy drinks, use the office or be thrown out. When somebody with a job from `FreeJobs` leaves, players in cuffs within 5 metres come along.

## Discord log
Channel `dj` (`set rsg_webhook_dj`).
| Event | Switch | Default |
|---|---|---|
| `add`, `change`, `remove`, `goto` | `LogEdit` | on |
| `take`, `leave` | `LogDecks` | on |
| `song` | `LogSongs` | on |
| `stop` | `LogStop` | on |
| `club_bought`, `club_sold`, `club_released`, `club_open`, `club_withdraw`, `club_dj`, `club_upgrade`, `club_hire`, `club_fire`, `club_eject`, `club_posters` | `LogClubs` | on |

From `LogClubAlert` (25,000) on, taking money out gets the alert level.

## Check in game
None of this has been confirmed in the game yet.
- Whether YouTube plays inside the game, and whether mp4 plays. If mp4 stays silent, use webm. "does not play" lines in F8 say why.
- Picture on the screens and TVs, the right way round. A TV may need to be turned.
- Height and floor of the whole stage, and whether you can walk on it.
- Direction and look of the lamps, beams, lasers, smoke and fire, "jet" most of all.
- Which models exist. A model the game does not have is skipped.
- Club mixes: whether they play, how loud they are next to other songs (`Config.Mixes`), and indoors.
- Crowd: feet on the ground, facing the booth, smooth changes, frames per second.
- Dancing: the bar at the bottom, the marks on the beat, and whether partners stand right in all ten paired dances.
- The four places: whether the DJ stands behind the decks, whether the game's own music there stops, and how far the speakers reach.
- Use decks that are already here: whether the arrows show and the booth snaps to the decks.
- Nightclubs: the ten doormen (on the ground, not in a wall, looking at the street) and the manager in the office, the ten doors, the spot inside the door, the desk and safe upstairs, both bars, where the barmen, the doorman and the troublemaker stand, whether the booked DJs stand behind the decks and move well, signs, interiors, light sets and dry ice, the posters on the buildings, and that the interior looks normal again afterwards.
- Big screens in the nightclubs: whether the game's films show with every light rig and sign, whether a YouTube video fills the screens the right way round.
- Free camera keys, sound behind walls, the blip, and frames per second with a full stage.

## 1.5.3
Server exports for rsg-admin: `GetTaken()` lists what has an owner, `TakeBack(key, owner)` takes it back without paying anything (only when `owner` still has it).

## 1.5.4: fixes
The money of a sale or a refund is no longer lost when the owner leaves the server at that moment. Needs rsg-core 2.24.0.

## Owner on the map (1.6.0)
The icon on the map shows who owns the business: the name on the sign, then the owner. It changes for everybody online as soon as it is bought, sold or taken back. `BlipOwner` in `Config.Clubs` sets how it is written; `false` leaves the owner out. The server sends the name saved with the purchase (`owner_name`). Not tested in game yet.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
