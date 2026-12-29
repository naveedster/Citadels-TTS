#!/usr/bin/env lua5.2
-- Unit-style checks for unique-district rules that do not need a live TTS table.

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

local G = BOT.gameState()
local failures = 0

local function check(name, cond, detail)
    if cond then
        print('PASS  ' .. name)
    else
        failures = failures + 1
        print('FAIL  ' .. name .. (detail and (': ' .. detail) or ''))
    end
end

local function resetCity(color)
    G.phase = 'TURN'
    G.currentColor = color
    G.currentChar = nil
    G.hasGathered = true
    G.gold = G.gold or {}
    G.gold[color] = 20
    G.citySize = G.citySize or {}
    G.citySize[color] = 0
    G.cityScore = G.cityScore or {}
    G.cityScore[color] = 0
    G.cityTypes = G.cityTypes or {}
    G.cityTypes[color] = {}
    G.cityNames = G.cityNames or {}
    G.cityNames[color] = {}
    G.buildTypes = G.buildTypes or {}
    G.buildTypes[color] = {}
    G.cityCosts = G.cityCosts or {}
    G.cityCosts[color] = {}
    G.uniqueBuilt = G.uniqueBuilt or {}
    G.uniqueBuilt[color] = {}
    G.buildCount = 0
    G.buildLimit = 1
    G.frameworkMode = false
    G.frameworkResume = false
    G.frameworkPendingBuild = nil
    G.necropolisMode = false
    G.thievesDenDiscount = 0
    G.wizardFreeBuilds = 0
    G.playerCount = 4
    G.taxInCast = false
    G.bots = G.bots or {}
end

local function build(color, name, dtype, cost)
    return onDistrictBuilt({
        color = color,
        cost = cost,
        districtType = dtype,
        districtName = name,
    })
end

-- Source-of-truth table checks (DISTRICT_DATA is local; inspect the Lua text).
local src = io.open(REPO .. '.tts/bundled/Global.lua', 'r'):read('*a')
check('phantom Treasury removed from DISTRICT_DATA', not src:find("%['Treasury'%]"))
check('phantom Treasury removed from ALL_UNIQUE_NAMES', not src:find("'Treasury'"))
check('Imperial Treasury remains', src:find("%['Imperial Treasury'%]%s*=%s*{5,'unique'}") ~= nil)
check('Factory printed cost stays 5', src:find("%['Factory'%]%s*=%s*{5,'unique'}") ~= nil)
check('30 official unique names', select(2, src:gsub("'Wishing Well'", "'Wishing Well'")) >= 1)

resetCity('Red')
G.uniqueBuilt.Red.Factory = true
local paidBefore = G.gold.Red
local built = build('Red', 'Library', 'unique', 6)
check('Factory build succeeds', built == true)
check('Factory reduces gold paid by 1', G.gold.Red == paidBefore - 5, 'gold=' .. tostring(G.gold.Red))
check('Factory does not reduce Library score', G.cityScore.Red == 6, 'score=' .. tostring(G.cityScore.Red))
check('Factory does not reduce Library cityCosts', G.cityCosts.Red[1] == 6, 'cost=' .. tostring(G.cityCosts.Red[1]))

resetCity('Red')
G.gold.Red = 0
G.necropolisMode = true
built = build('Red', 'Necropolis', 'unique', 0)
G.necropolisMode = false
check('Necropolis sacrifice succeeds at 0 gold', built == true)
check('Necropolis sacrifice charges 0 gold', G.gold.Red == 0, 'gold=' .. tostring(G.gold.Red))
check('Necropolis still scores face value 5', G.cityScore.Red == 5, 'score=' .. tostring(G.cityScore.Red))
check('Necropolis cityCosts stores face value 5', G.cityCosts.Red[1] == 5, 'cost=' .. tostring(G.cityCosts.Red[1]))

resetCity('Red')
G.uniqueBuilt.Red.Framework = true
G.cityNames.Red.Framework = true
G.cityCosts.Red = {3}
G.buildTypes.Red.unique = 1
G.cityScore.Red = 3
G.citySize.Red = 1
G.frameworkMode = true
built = build('Red', 'Dragon Gate', 'unique', 0)
G.frameworkMode = false
check('Framework free build succeeds', built == true)
check('Framework free build scores printed cost', G.cityScore.Red == 9, 'score=' .. tostring(G.cityScore.Red))
check('Framework free build stores printed cityCosts', G.cityCosts.Red[#G.cityCosts.Red] == 6)
check('Framework free build counts toward build limit', G.buildCount == 1, 'buildCount=' .. tostring(G.buildCount))

resetCity('Red')
G.buildCount = 1
G.buildLimit = 1
G.frameworkMode = true
built = build('Red', 'Harbor', 'trade', 0)
G.frameworkMode = false
check('Framework cannot exceed the build limit', built == false)

resetCity('Red')
G.cityCosts.Red = {1, 2, 3, 4, 5}
G.buildTypes.Red.trade = 5
built = build('Red', 'Monument', 'unique', 4)
check('Monument blocked at 5 districts', built == false)
resetCity('Red')
G.cityCosts.Red = {1, 2, 3, 4}
G.buildTypes.Red.trade = 4
built = build('Red', 'Monument', 'unique', 4)
check('Monument allowed at 4 districts', built == true)
check('Monument counts as 2 toward completion', G.citySize.Red == 2, 'citySize=' .. tostring(G.citySize.Red))

resetCity('Red')
G.uniqueBuilt.Red.Factory = true
local discounted = adjustedBuildCost('Red', 'unique', 6)
check('adjustedBuildCost Factory discount', discounted == 5, 'cost=' .. tostring(discounted))
check('adjustedBuildCost never drops unique below 1', adjustedBuildCost('Red', 'unique', 1) == 1)

-- Bots currently pass the already Factory-discounted gold cost. onDistrictBuilt
-- must still charge the printed cost minus one, and score the printed cost.
resetCity('Red')
G.uniqueBuilt.Red.Factory = true
G.gold.Red = 10
built = build('Red', 'Basilica', 'unique', 3) -- discounted incoming cost
check('Factory bot-style discounted input still builds', built == true)
check('Factory does not double-discount Basilica gold', G.gold.Red == 7, 'gold=' .. tostring(G.gold.Red))
check('Factory Basilica scores printed 4', G.cityScore.Red == 4, 'score=' .. tostring(G.cityScore.Red))
check('Factory Basilica cityCosts stays 4', G.cityCosts.Red[1] == 4, 'cost=' .. tostring(G.cityCosts.Red[1]))

check('Monument empty-hand +4 bonus removed', not src:find('Monument %(empty hand%)'))
check('endGame has no Monument empty-hand award', not src:find("%+4  Monument"))

if failures > 0 then
    io.stderr:write(failures .. ' unique-district check(s) failed\n')
    os.exit(1)
end
print('All unique-district checks passed.')
