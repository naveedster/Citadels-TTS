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
G.gold.Red = 5
G.buildCount = 0
G.buildLimit = 1
local before = G.gold.Red
onDistrictBuilt({ color='Red', cost=1, districtType='trade', districtName='Harbor' })
check('tax collector pays no tax on their own turn', G.gold.Red == before - 1, 'gold=' .. tostring(G.gold.Red))

G.currentChar = GUID_ARCHITECT
G.gold.Red = 5
G.buildCount = 0
G.buildLimit = 3
before = G.gold.Red
onDistrictBuilt({ color='Red', cost=1, districtType='trade', districtName='Town Hall' })
check('same player pays tax when building as another character', G.gold.Red == before - 2, 'gold=' .. tostring(G.gold.Red))

if fails > 0 then
    io.stderr:write(fails .. ' rules check(s) failed\n')
    os.exit(1)
end
print('All rules checks passed.')
