# rsg-nightclubs

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

Nightclubs that players own and run, and DJ stations anywhere. Ten buildings of the game are for sale. The owner chooses the look, hires a team, books the game's DJs or lets players play, and collects the earnings.

Staff can also build a stage in the game with a booth, speakers, screens, lights, lasers, smoke and fire. Players take the decks, and everybody nearby hears the same song at the same moment. A crowd dances along, and so can players.

## Your own nightclub
- **Buy**: the ten nightclub buildings are on the map. Target the doorman at the entrance (Left Alt), choose Nightclub and buy it from your bank account (340,000 to 520,000). One club per character.
- **Office**: upstairs in the club, at the manager, the desk or the safe, is everything you need: open and close, entry price, safe, DJs, looks, upgrades, team, guests and history.
- **Money**: an open club earns money for its safe every 10 minutes, also while you are away. More popularity means more money. Entry and drinks go into the safe too. Empty it before it is full.
- **Popularity** falls slowly by itself. It rises with guests, a booked DJ, players at the decks with guests listening, posters, and by throwing out troublemakers.
- **DJs**: book Solomun, Tale Of Us, Dixon or The Black Madonna for 2 hours. They stand at the decks and play their own mixes. The owner, managers and hired DJs can play themselves with everything a DJ station has.
- **Looks**: name and sign, interior, lights and their colours, DJ booth, dry ice.
- **Upgrades**: equipment (more income), staff training (popularity falls more slowly), security (fewer troublemakers).
- **Team**: hire people who are in the club, as manager, DJ or bouncer.
- **Big screens**: they show the DJ's video, or the game's own club films.
- **Posters**: the team puts up posters at five other nightclubs for popularity. Staff are paid for it from the safe.
- **Trouble**: while somebody of the team is inside, a customer makes trouble now and then. Go there and throw them out.
- **Guests** pay at the door, dance, order drinks at two bars and hear the DJ. The crowd is as big as the club is popular.
- `/clubleave` takes you outside if the door does not work. Away from the door you have to stand still for 10 seconds first.

## For players at a DJ station
- Aim at a booth with rsg-target (Left Alt) and choose the DJ desk. Without rsg-target, press **E** at the booth.
- **Take the decks** to play. One DJ at a time. Walk more than 25 m away for 30 seconds and the decks are free again; the music plays on.
- **Songs**: the 23 club mixes that are part of the game, files of the server, YouTube links, and YouTube search when the server has a key.
- **Queue, playlists, soundboard**: order the queue, repeat, shuffle, keep your own playlists, and play an air horn.
- **Lights**: two colours, a pattern, speed and strength, all together or one lamp at a time. Tap the beat to match the song.
- **Crowd**: goes from calm to wild with the music and with your soundboard. Under Lights you can set it yourself.
- **Dancing**: `/dance`, or the Dance button in `/music`. Press Space on the beat to dance wilder, W A S D for the direction, Q and E for one of ten styles, X to stop.
- **Dancing together**: aim at a player with rsg-target and choose "Ask to dance", or use `/dance 12` with their player ID. They press Y to agree.
- **Guests** can ask the DJ for a song where the station allows it.
- `/music` sets your own volume and turns the videos, the light show, the crowd or flashing lights off, only for you. "No DJ music" is there for streamers.
- **Colours**: four ready-made looks for the page, or your own.

## For staff
`/dj` (permission `rsg.admin`) opens the creator. **New station**, then **Whole stage** for a complete stage in front of you, or add parts one by one. Everything shows in the world while you build.

**Places with DJ equipment** in the same window lists spots where the game already has decks: Vanilla Unicorn, the nightclub, the Music Locker and the beach party on Cayo Perico. **Switch on** makes a complete station there without adding props. The nightclub and the Music Locker need rsg-ipl, the beach party needs rsg-cayoperico. For any other decks in the world: **New station**, stand where the DJ stands, then **Use decks that are already here**.

 Under **Who can play** choose everybody, jobs from a rank, characters, or an ACE permission. `/clubrelease` lists the owned nightclubs, `/clubrelease mesa` puts one up for sale again without paying the owner. `/djstop` stops the closest station, `/djstop all` stops them all (also for `rsg.mod`).

## Install
1. Requires oxmysql, rsg-core (2.17.4 adds the Discord channel) and, for the nightclubs, rsg-ipl. Add `ensure rsg-nightclubs` to server.cfg after rsg-core and rsg-target.
2. The tables are created on the first start. To do it yourself, import `sql/rsg-nightclubs.sql` and set `Config.AutoDatabase = false`.
3. Own songs and videos: put them in `html/media` (mp3, m4a, ogg, wav, flac, mp4, webm) and restart rsg-nightclubs. Players download each file when it plays. Own soundboard sounds go in `html/sounds`.
4. Optional, for searching YouTube by name: make a YouTube Data API v3 key in the Google Cloud console and add `set rsg_dj_youtube_key "..."` to server.cfg. Use `set`, never `setr`. Links work without a key.

Only play music you may use. The rights to songs, and YouTube's terms, are the server owner's responsibility.

Settings: `shared/config.lua`, and `shared/clubs.lua` for the nightclubs (`Config.Clubs.Enabled = false` switches them off). Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

See DOCS.md for details.

## Coming from rsg-dj
This resource was called rsg-dj up to 1.2.0.
1. Copy your own files from `rsg-dj/html/media` and `rsg-dj/html/sounds`, and your changes in `rsg-dj/shared/config.lua`, to the same places here.
2. In server.cfg, change `ensure rsg-dj` to `ensure rsg-nightclubs`.
3. Take the folder rsg-dj off the server and restart the server. The two must never run together.

Stations, playlists and "Played a lot" stay, because the database tables keep their names (`rsg_dj_...`). `rsg_dj_youtube_key`, `rsg_webhook_dj` and the commands also stay the same. Own scripts have to use `exports['rsg-nightclubs']` and the event `rsg-nightclubs:server:song`.

## Discord log
Uses the shared webhook system of rsg-core, channel `dj`. Set `set rsg_webhook_dj "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: stations made, changed or removed (`Config.LogEdit`), who takes and leaves the decks (`Config.LogDecks`), every song with its link (`Config.LogSongs`) `/djstop` (`Config.LogStop`), and nightclubs (`Config.LogClubs`): bought, sold, opened, closed, money taken out, team, DJs, changes, posters, players thrown out, taken back by staff.

## 1.5.4: fixes
The money of a sale or a refund is no longer lost when the owner leaves the server at that moment. Needs rsg-core 2.24.0.

## 1.6.0: the owner on the map
The icon on the map shows who owns the business: the name on the sign, then the owner. It changes for everybody online as soon as it is bought, sold or taken back. `BlipOwner` in `Config.Clubs` sets how it is written; `false` leaves the owner out.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
