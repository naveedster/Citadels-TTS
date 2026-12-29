#!/usr/bin/env lua5.2
-- Before/after checks for Witch resume unique-district HUD.
-- White is Witch; Red is the bewitched Architect. Only Red owns Smithy.

local ROOT = arg[0]:match('(.*/)') or './'
if ROOT == './' then
    local src = debug.getinfo(1, 'S').source:sub(2)
    ROOT = src:match('(.*/)') or './'
end
local REPO = ROOT:gsub('tools/$', '')
if REPO == ROOT then REPO = './' end

local stub = dofile(REPO .. 'tools/tts_stub.lua')
local ok, err = pcall(dofile, REPO .. '.tts/bundled/Global.lua')
if not ok then
    io.stderr:write('Failed to load Global.lua: ' .. tostring(err) .. '\n')
    os.exit(1)
end

local G = BOT.gameState()
local fails = 0

local function uiActive(id)
    return tostring(UI.getAttribute(id, 'active') or ''):lower() == 'true'
end

local function uiText(id)
    return tostring(UI.getAttribute(id, 'text') or UI.getValue(id) or '')
end

local function check(name, cond, detail)
    if cond then
        print('PASS  ' .. name)
    else
        fails = fails + 1
        print('FAIL  ' .. name .. (detail and (' — ' .. detail) or ''))
    end
end

local ARCHITECT = '9281ca'

local function setupLiveBug()
    G.phase = 'TURN'
    G.players = {'White', 'Red'}
    G.gold = {White=4, Red=6}
    G.uniqueBuilt = {
        White = {},
        Red = {Smithy=true, Laboratory=true, Museum=true, Armory=true},
    }
    G.cityNames = {White={}, Red={Smithy=true, Laboratory=true, Museum=true, Armory=true}}
    G.citySize = {White=0, Red=4}
    G.cityScore = {White=0, Red=0}
    G.bots = {}
    G.bewitchedChar = ARCHITECT
    G.witchColor = 'White'
    G.witchResuming = false
    G.currentColor = 'Red'
    G.currentChar = ARCHITECT
    G.hasGathered = true
    G.smithyUsed = false
    G.labUsed = false
    G.museumUsed = false
    G.armoryUsed = false
    G.turnOrder = {{guid=ARCHITECT, name='Architect', rank=7, color='Red'}}
    G.turnStep = 1
end

print('Witch resume unique-district HUD check')

-- BEFORE-style: bewitched Red gather-only mini-turn must hide unique buttons
-- even though Red owns Smithy / Lab / Museum / Armory.
setupLiveBug()
refreshUniqueAbilityButton('Red')
check('bewitched mini-turn hides Smithy', not uiActive('btnUniqueAbility'),
    'active=' .. tostring(UI.getAttribute('btnUniqueAbility', 'active')))
check('bewitched mini-turn hides Lab', not uiActive('btnDistrictLab'))
check('bewitched mini-turn hides Museum', not uiActive('btnDistrictMuseum'))
check('bewitched mini-turn hides Armory', not uiActive('btnDistrictArmory'))

onBtnUniqueAbility({color='Red'})
check('bewitched Red cannot use Smithy', G.smithyUsed ~= true)

-- AFTER: Witch resume must refresh buttons from White's city, not Red's.
-- Live bug: White HUD still showed "Smithy: Pay 2g -> Draw 3" because
-- resumeWitchTurn never called refreshUniqueAbilityButton(G.witchColor).
setupLiveBug()
-- Simulate the stale HUD left over from the bewitched player's turn-start refresh
-- as it behaved before the hide: force the Smithy button on as Red's city would.
UI.setAttribute('btnUniqueAbility', 'active', 'true')
UI.setAttribute('btnUniqueAbility', 'text', '🔨  Smithy: Pay 2g → Draw 3')
UI.setAttribute('btnDistrictLab', 'active', 'true')
UI.setAttribute('btnDistrictMuseum', 'active', 'true')
UI.setAttribute('btnDistrictArmory', 'active', 'true')
G.smithyUsed = true  -- leftover flag from a mistaken bewitched click
resumeWitchTurn(G.turnOrder[1])
check('resume currentColor is Witch', G.currentColor == 'White')
check('resume hides Smithy when Witch does not own it', not uiActive('btnUniqueAbility'),
    'text=' .. uiText('btnUniqueAbility') .. ' active=' .. tostring(UI.getAttribute('btnUniqueAbility', 'active')))
check('resume hides Lab when Witch does not own it', not uiActive('btnDistrictLab'))
check('resume hides Museum when Witch does not own it', not uiActive('btnDistrictMuseum'))
check('resume hides Armory when Witch does not own it', not uiActive('btnDistrictArmory'))
check('resume resets smithyUsed for Witch turn', G.smithyUsed ~= true)
check('resume sets witchResuming', G.witchResuming == true)

-- Witch owns Smithy; bewitched player does not. Resume must SHOW Witch's Smithy.
setupLiveBug()
G.uniqueBuilt.White = {Smithy=true}
G.uniqueBuilt.Red = {}
G.cityNames.White = {Smithy=true}
G.cityNames.Red = {}
refreshUniqueAbilityButton('Red')
check('bewitched turn still hides Smithy when only Witch owns it', not uiActive('btnUniqueAbility'))
resumeWitchTurn(G.turnOrder[1])
check('resume shows Smithy from Witch city', uiActive('btnUniqueAbility'),
    'text=' .. uiText('btnUniqueAbility'))
check('resume Smithy label is usable', uiText('btnUniqueAbility'):find('Pay 2g', 1, true) ~= nil,
    'text=' .. uiText('btnUniqueAbility'))

if fails > 0 then
    io.stderr:write(fails .. ' check(s) failed\n')
    os.exit(1)
end
print('All Witch resume HUD checks passed.')
