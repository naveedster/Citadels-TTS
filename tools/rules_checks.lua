-- Unit-style checks for remaining rules-audit helpers.
-- Loads Global.lua against TTS stubs and exercises public helpers / build flow.

local ROOT = arg[0]:match('(.*/)') or './'
if ROOT == './' then
    local src = debug.getinfo(1, 'S').source:sub(2)
    ROOT = src:match('(.*/)') or './'
end
local REPO = ROOT:gsub('tools/$', '')
if REPO == ROOT then REPO = './' end

dofile(REPO .. 'tools/tts_stub.lua')
local ok, err = pcall(dofile, REPO .. '.tts/bundled/Global.lua')
if not ok then
    io.stderr:write('Failed to load Global.lua: ' .. tostring(err) .. '\n')
    os.exit(1)
end

local fails = 0
local function check(name, cond, detail)
    if cond then
        print('PASS  ' .. name)
    else
        fails = fails + 1
        print('FAIL  ' .. name .. (detail and (' — ' .. detail) or ''))
    end
end

local G = BOT.gameState()
local GUID_TRADER = '35f323'
local GUID_TAX = 'd50501'
local GUID_ARCHITECT = '9281ca'

G.cityNames = { Red = {} }
cityAddDistrictName('Red', 'Tavern')
cityAddDistrictName('Red', 'Tavern')
check('city names store duplicate counts', cityDistrictCount('Red', 'Tavern') == 2)
check('removing one duplicate leaves the other', cityRemoveDistrictName('Red', 'Tavern') and cityDistrictCount('Red', 'Tavern') == 1)
check('removing last copy clears the name', cityRemoveDistrictName('Red', 'Tavern') and cityDistrictCount('Red', 'Tavern') == 0)

G.cityCosts = { Blue = { 1, 3, 3 } }
bumpBeautifiedCityCost('Blue', 'Tavern') -- Tavern printed cost is 1
check('beautify bumps one matching cityCosts entry', G.cityCosts.Blue[1] == 2 and G.cityCosts.Blue[2] == 3)

G.players = { 'Red', 'Blue', 'Green', 'Yellow' }
G.gold = { Red = 4, Blue = 7, Green = 7, Yellow = 2 }
local tied, best = richestPlayersTied('Red')
check('abbot sees both tied richest opponents', best == 7 and #tied == 2, 'best=' .. tostring(best) .. ' n=' .. tostring(#tied))

-- Trader: trade builds must not consume the 1 non-trade build.
G.phase = 'TURN'
G.players = { 'Red', 'Blue' }
G.playerCount = 2
G.currentColor = 'Red'
G.currentChar = GUID_TRADER
G.hasGathered = true
G.buildCount = 0
G.buildLimit = 1
G.gold = { Red = 10, Blue = 2 }
G.citySize = { Red = 0, Blue = 0 }
G.cityScore = { Red = 0, Blue = 0 }
G.cityTypes = { Red = {}, Blue = {} }
G.cityNames = { Red = {}, Blue = {} }
G.cityCosts = { Red = {}, Blue = {} }
G.buildTypes = { Red = {}, Blue = {} }
G.uniqueBuilt = { Red = {}, Blue = {} }
G.taxInCast = false
G.wizardPeeking = false
G.frameworkMode = false
G.necropolisMode = false

local tradeOk = onDistrictBuilt({ color='Red', cost=1, districtType='trade', districtName='Tavern' })
check('trader can build a trade district', tradeOk == true)
check('trade build does not consume trader non-trade slot', (G.buildCount or 0) == 0, 'buildCount=' .. tostring(G.buildCount))
local tradeOk2 = onDistrictBuilt({ color='Red', cost=2, districtType='trade', districtName='Market' })
check('trader can build a second trade district', tradeOk2 == true)
local nobleOk = onDistrictBuilt({ color='Red', cost=3, districtType='noble', districtName='Manor' })
check('trader can still build one non-trade district after trades', nobleOk == true)
local nobleBlocked = onDistrictBuilt({ color='Red', cost=4, districtType='noble', districtName='Castle' })
check('trader cannot build a second non-trade district', nobleBlocked == false)

-- Tax: Tax Collector character is exempt; same player building as another character is not.
-- chargeTax is local, so observe gold after a successful build.
G.taxInCast = true
G.taxGold = 0
G.cityNames.Red = {}
G.cityCosts.Red = {}
G.currentChar = GUID_TAX
G.currentColor = 'Red'
-- Printed costs: Harbor 4, Town Hall 5. onDistrictBuilt resets to DISTRICT_DATA.
G.gold.Red = 10
G.buildCount = 0
G.buildLimit = 1
local before = G.gold.Red
onDistrictBuilt({ color='Red', cost=1, districtType='trade', districtName='Harbor' })
check('tax collector pays no tax on their own turn', G.gold.Red == before - 4, 'gold=' .. tostring(G.gold.Red))

G.currentChar = GUID_ARCHITECT
G.gold.Red = 10
G.buildCount = 0
G.buildLimit = 3
before = G.gold.Red
onDistrictBuilt({ color='Red', cost=1, districtType='trade', districtName='Town Hall' })
check('same player pays tax when building as another character', G.gold.Red == before - 6, 'gold=' .. tostring(G.gold.Red))

-- Bank substitutes: empty bowl clones unlocked Gold so payouts still match G.gold.
local world = {}
local nextGuid = 1
local function makeCoin(name, x, z, locked)
    local guid = 'coin' .. nextGuid
    nextGuid = nextGuid + 1
    local coin = {
        guid = guid,
        name = name,
        locked = locked and true or false,
        pos = { x = x, y = 1, z = z },
        type = 'Custom_Token',
    }
    function coin.getName() return coin.name end
    function coin.getGUID() return coin.guid end
    function coin.getPosition() return coin.pos end
    function coin.setPosition(p) coin.pos = p end
    function coin.setPositionSmooth(p) coin.pos = p end
    function coin.setName(n) coin.name = n end
    function coin.setDescription(_) end
    function coin.setLock(v) coin.locked = v and true or false end
    function coin.getCustomObject() return { image = 'gold.png' } end
    function coin.clone(params)
        local p = (params and params.position) or coin.pos
        local copyCoin = makeCoin(coin.name, p.x or p[1] or 0, p.z or p[3] or 0, false)
        copyCoin.pos = { x = p.x or p[1] or 0, y = p.y or p[2] or 1, z = p.z or p[3] or 0 }
        return copyCoin
    end
    world[guid] = coin
    return coin
end

getAllObjects = function()
    local list = {}
    for _, o in pairs(world) do table.insert(list, o) end
    return list
end
getObjectFromGUID = function(guid) return world[guid] end

G.lockedCoins = {}
G.spawnedBankCoins = {}
G.bankOutOfCoinsNoted = false
local template = makeCoin('Gold', 30, 30, false) -- away from bowl fallback at origin
local dest = { x = 12, y = 1, z = 12 }
local moved = G.takeFromBowl(dest, 2)
check('empty bank clones substitute gold', moved == 2, 'moved=' .. tostring(moved))
local spawnedNamedGold, spawnedUnlocked, spawnedFree = 0, true, true
for _, guid in ipairs(G.spawnedBankCoins or {}) do
    local o = world[guid]
    if o and o.name == 'Gold' then spawnedNamedGold = spawnedNamedGold + 1 end
    if o and o.locked then spawnedUnlocked = false end
    if o and G.lockedCoins[guid] then spawnedFree = false end
end
check('substitutes are named Gold', spawnedNamedGold == 2, 'n=' .. tostring(spawnedNamedGold))
check('substitutes stay unlocked', spawnedUnlocked)
check('substitutes are not beautify-locked', spawnedFree)

-- Cap: do not spawn past 40 live substitutes.
G.spawnedBankCoins = {}
for i = 1, 40 do
    local c = makeCoin('Gold', 40, 40, false)
    table.insert(G.spawnedBankCoins, c.guid)
end
local capped = G.spawnBankSubstitutes({ x = 0, y = 1, z = 0 }, dest, 3, 0)
check('spawned bank coins are capped', capped == 0, 'capped=' .. tostring(capped))

-- No template anywhere: one-time HUD note, no crash.
world = {}
G.spawnedBankCoins = {}
G.bankOutOfCoinsNoted = false
local notes = {}
printToAll = function(msg) table.insert(notes, msg) end
local function hudNotes()
    local n = 0
    for _, msg in ipairs(notes) do
        if tostring(msg):find('Bank is out of coins', 1, true) then n = n + 1 end
    end
    return n
end
local none = G.takeFromBowl(dest, 1)
check('missing template moves nothing', none == 0, 'moved=' .. tostring(none))
check('missing template notes HUD tracking once', hudNotes() == 1, 'hudNotes=' .. tostring(hudNotes()))
G.takeFromBowl(dest, 1)
check('missing template note is one-time', hudNotes() == 1, 'hudNotes=' .. tostring(hudNotes()))

if fails > 0 then
    io.stderr:write(fails .. ' rules check(s) failed\n')
    os.exit(1)
end
print('All rules checks passed.')
