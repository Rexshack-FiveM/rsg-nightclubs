fx_version 'cerulean'
game 'gta5'
name 'rsg-nightclubs'
author 'RexShack'
version '1.5.2'
repository 'https://github.com/Rexshack-FiveM/rsg-nightclubs'
description 'RSG nightclubs and DJ system for FiveM for GTA V Enhanced: clubs owned by players, in-game station creator, shared queue, playlists, music videos on screens, light show, crowd, dancing and soundboard'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/station.lua', 'shared/mixes.lua', 'shared/places.lua', 'shared/clubs.lua' }
client_scripts { 'client/looks.lua', 'client/world.lua', 'client/mix.lua', 'client/sound.lua', 'client/show.lua', 'client/main.lua', 'client/places.lua', 'client/crowd.lua', 'client/dance.lua', 'client/panel.lua', 'client/editor.lua', 'client/screens.lua', 'client/clubs.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/media.js', 'server/main.lua', 'server/songs.lua', 'server/live.lua', 'server/playlists.lua', 'server/dance.lua', 'server/editor.lua', 'server/clubs.lua' }
ui_page 'html/index.html'
files { 'html/*', 'html/media/*', 'html/sounds/*', 'locales/*.json' }
dependencies { 'rsg-core', 'oxmysql' }
