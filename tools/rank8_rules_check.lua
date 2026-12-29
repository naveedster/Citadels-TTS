#!/usr/bin/env lua5.2
-- Headless Rank 8 cost / legality checks against Global.lua helpers.

local ROOT = arg[0]:match('(.*/)') or './'
if ROOT == './' then
    local src = debug.getinfo(1, 'S').source:sub(2)
    ROOT = src:match('(.*/)') or './'
end
local REPO = ROOT:gsub('tools/$', '')
if REPO == ROOT then REPO = './' end

dofile(REPO .. 'tools/tts_stub.lua')

BOT = BOT or {}
BOT.instant = true

local ok, err = pcall(dofile, REPO .. '.tts/bundled/Global.lua')
if not ok then
    io.stderr:write('Failed to load Global.lua: ' .. tostring(err) .. '\n')
    os.exit(1)
end

local G = BOT.gameState()
G.playerCount = 4
G.beautified = {}
G.uniqueBuilt = {}
G.citySize = {}

local fails = 0
local function check(name, cond, detail)
    if cond then
        print('PASS  ' .. name)
    else
        fails = fails + 1
        print('FAIL  ' .. name .. (detail and (' — ' .. detail) or ''))
    end
end

-- Temple printed cost 1. Warlord pays cost-1 = 0.
check('warlord temple free', BOT.rank8WarlordPay('Blue', 'Temple') == 0)

-- Beautified Temple costs 2, Warlord pays 1.
G.beautified.Blue = { Temple = true }
check('warlord beautified temple pays 1', BOT.rank8WarlordPay('Blue', 'Temple') == 1)

-- Great Wall adds +1 on other districts, not on Great Wall itself.
G.uniqueBuilt.Blue = { ['Great Wall'] = true }
check('warlord great wall temple pays 2', BOT.rank8WarlordPay('Blue', 'Temple') == 2)
check('warlord great wall itself no extra', BOT.rank8WarlordPay('Blue', 'Great Wall') == 5)
check('great wall extra skips itself', BOT.rank8GreatWallExtra('Blue', 'Great Wall') == 0)
check('great wall extra on other district', BOT.rank8GreatWallExtra('Blue', 'Temple') == 1)

-- Diplomat: give Market (2) for Harbor (4) with Great Wall on target -> pay 3.
G.beautified.Blue = nil
G.uniqueBuilt.Blue = { ['Great Wall'] = true }
check('diplomat great wall pay', BOT.rank8DiplomatPay('Red', 'Market', 'Blue', 'Harbor') == 3)

-- Diplomat Great Wall does not apply to the district given from Diplomat's city.
G.uniqueBuilt.Red = { ['Great Wall'] = true }
G.uniqueBuilt.Blue = nil
check('diplomat own great wall ignored', BOT.rank8DiplomatPay('Red', 'Market', 'Blue', 'Harbor') == 2)

-- Beautify on Diplomat's given district reduces the difference.
G.beautified.Red = { Market = true }
check('diplomat beautified give reduces pay', BOT.rank8DiplomatPay('Red', 'Market', 'Blue', 'Harbor') == 1)

-- Marshal: printed 3 is eligible; beautified 3 becomes 4 and is not.
check('marshal keep printed cost', BOT.rank8BuildingCost('Blue', 'Keep') == 3)
G.beautified.Blue = { Keep = true }
check('marshal beautified keep costs 4', BOT.rank8BuildingCost('Blue', 'Keep') == 4)
G.uniqueBuilt.Blue = { ['Great Wall'] = true }
G.beautified.Blue = nil
check('marshal great wall pay is cost+1', BOT.rank8MarshalPay('Blue', 'Keep') == 4)
check('marshal building cost ignores great wall', BOT.rank8BuildingCost('Blue', 'Keep') == 3)

-- Completed city uses 7 districts at 4 players.
G.citySize.Blue = 7
check('completed city at 7', BOT.rank8CityComplete('Blue') == true)
G.citySize.Blue = 6
check('incomplete city at 6', BOT.rank8CityComplete('Blue') == false)

-- Museum cards must move before removeDistrictFromCity, which discards them.
local src = io.open(REPO .. '.tts/bundled/Global.lua', 'r'):read('*a')
local function museumTransferBeforeRemove(label, needleTransfer, needleRemove)
    local t = src:find(needleTransfer, 1, true)
    local r = src:find(needleRemove, 1, true)
    check(label, t and r and t < r, 'transfer index ' .. tostring(t) .. ' remove index ' .. tostring(r))
end
museumTransferBeforeRemove(
    'human marshal museum transfer before remove',
    "if distName == 'Museum' then transferMuseumCards(mTarget, player.color) end",
    'local beautifyCoinGuid = removeDistrictFromCity(mTarget, distName, baseCost, dType, true)'
)
museumTransferBeforeRemove(
    'human diplomat museum transfer before remove',
    "if theirDistrict == 'Museum' then transferMuseumCards(dTarget, player.color) end",
    'local myBeautifyCoin    = removeDistrictFromCity(player.color, myDistrict, myCost, myType, true)'
)
museumTransferBeforeRemove(
    'bot marshal museum transfer before remove',
    "if bestName == 'Museum' then transferMuseumCards(mTarget, color) end",
    'local beautifyCoinGuid = removeDistrictFromCity(mTarget, bestName, bestCost, bestType, true)'
)
museumTransferBeforeRemove(
    'bot diplomat museum transfer before remove',
    "if theirDist == 'Museum' then transferMuseumCards(dTarget, color) end",
    'local myBeautifyCoin    = removeDistrictFromCity(color,   myDist,    myCost,    myType, true)'
)

if fails > 0 then
    io.stderr:write(fails .. ' Rank 8 checks failed\n')
    os.exit(1)
end
print('All Rank 8 checks passed.')
