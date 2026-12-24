-- Two players dancing together: one asks, the other one agrees, and both games get the same place and dance.
local core = DJ.core
local C = Config.Dance
local STYLES = { 'a', 'b', 'd', 'e', 'f', 'h', 'j', 'k', 'l', 'm' } -- the paired dances of the game
local offers = {}  -- [asked player] = { from, till }
local partner = {} -- [player] = player
local asked = {}   -- [player] = time of the last question

-- nil when the player can dance here, otherwise an error key
local function cannot(src)
    if not core:GetCitizenId(src) or core:IsDead(src) ~= false or Player(src).state.rsg_cuffed or GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return 'dance_cant' end
    if partner[src] then return 'dance_busy' end
    if not Live.around(src) then return 'dance_none' end
end
local function close(a, b)
    if GetPlayerRoutingBucket(a) ~= GetPlayerRoutingBucket(b) then return false end
    return #(GetEntityCoords(GetPlayerPed(a)) - GetEntityCoords(GetPlayerPed(b))) <= C.askDistance + 1.0
end

DJ.callback('dance_ask', function(src, target)
    target = math.tointeger(tonumber(target))
    if not target or target == src or not core:GetCitizenId(target) then return DJ.fail('err_player') end
    local why = cannot(src) or cannot(target)
    if why then return DJ.fail(why) end
    if not close(src, target) then return DJ.fail('dance_far') end
    local now = os.time()
    if asked[src] and now - asked[src] < 5 or offers[target] and offers[target].till > now then return DJ.fail('err_fast') end
    asked[src] = now
    offers[target] = { from = src, cid = core:GetCitizenId(src), till = now + C.askSeconds }
    TriggerClientEvent('rsg-nightclubs:client:danceOffer', target, DJ.name(src), C.askSeconds)
    return { ok = true, name = DJ.name(target) }
end)

DJ.callback('dance_accept', function(src)
    local o = offers[src]
    offers[src] = nil
    if not o or o.till < os.time() or core:GetCitizenId(o.from) ~= o.cid then return DJ.fail('err_generic') end
    local why = cannot(src) or cannot(o.from)
    if why then return DJ.fail(why) end
    if not close(src, o.from) then return DJ.fail('dance_far') end
    partner[src], partner[o.from] = o.from, src
    local a, b = GetEntityCoords(GetPlayerPed(o.from)), GetEntityCoords(GetPlayerPed(src))
    local middle = vector3((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
    local heading = GetEntityHeading(GetPlayerPed(o.from))
    local style = STYLES[math.random(#STYLES)]
    TriggerClientEvent('rsg-nightclubs:client:dancePair', o.from, 'a', style, middle, heading)
    TriggerClientEvent('rsg-nightclubs:client:dancePair', src, 'b', style, middle, heading)
    return { ok = true }
end)

local function over(src)
    local other = partner[src]
    if not other then return end
    partner[src], partner[other] = nil, nil
    TriggerClientEvent('rsg-nightclubs:client:danceEnd', other)
end
RegisterNetEvent('rsg-nightclubs:server:danceStop', function() over(source) end)
local function gone(src)
    over(src)
    offers[src], asked[src] = nil, nil
end
AddEventHandler('rsg-core:server:playerUnloaded', gone)
AddEventHandler('playerDropped', function() gone(source) end)
