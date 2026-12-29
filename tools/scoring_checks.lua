#!/usr/bin/env lua5.2
-- Unit-style checks for end-game scoring against the 2016 Citadels rules.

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
local fails = 0
local passes = 0

local function check(name, cond, detail)
    if cond then
        passes = passes + 1
        print('PASS  ' .. name)
    else
        fails = fails + 1
        print('FAIL  ' .. name .. (detail and ('  ' .. detail) or ''))
    end
end

local function resetPlayers(colors)
    G.players = colors
    G.playerCount = #colors
    G.gold = {}
    G.citySize = {}
    G.cityScore = {}
    G.cityTypes = {}
    G.buildTypes = {}
    G.uniqueBuilt = {}
    G.cityCosts = {}
    G.cityNames = {}
    G.beautified = {}
    G.museumCards = {}
    G.chosenBy = {}
    G.chosenBy2 = {}
    G.completedFirst = nil
    G.killedChar = nil
    G.crownIndex = 1
    G.phase = 'TURN'
    for _, c in ipairs(colors) do
        G.gold[c] = 0
        G.citySize[c] = 0
        G.cityScore[c] = 0
        G.cityTypes[c] = {}
        G.buildTypes[c] = {}
        G.uniqueBuilt[c] = {}
        G.cityCosts[c] = {}
        G.cityNames[c] = {}
        G.beautified[c] = {}
        G.museumCards[c] = {}
    end
end

local function addDistrict(color, name, dtype, cost, completion)
    G.cityNames[color][name] = true
    G.cityTypes[color][dtype] = true
    G.buildTypes[color][dtype] = (G.buildTypes[color][dtype] or 0) + 1
    table.insert(G.cityCosts[color], cost)
    G.cityScore[color] = (G.cityScore[color] or 0) + cost
    G.citySize[color] = (G.citySize[color] or 0) + (completion or 1)
    if dtype == 'unique' then
        G.uniqueBuilt[color][name] = true
    end
end

local function scoreBody()
    return UI.getValue('txtScoreBody') or ''
end

local function winnerText()
    return UI.getValue('txtScoreWinner') or ''
end

-- Optimizer: School of Magic is not flexible for scoring.
resetPlayers({'Red'})
addDistrict('Red', 'Manor', 'noble', 3)
addDistrict('Red', 'Temple', 'religious', 1)
addDistrict('Red', 'Tavern', 'trade', 1)
addDistrict('Red', 'School of Magic', 'unique', 6)
local schoolFlex = optimizeFlexibleTypeScoring('Red')
check('END-4 School of Magic stays unique for scoring',
    schoolFlex.typeCount == 4 and schoolFlex.uniqueCount == 1,
    'typeCount=' .. tostring(schoolFlex.typeCount) .. ' unique=' .. tostring(schoolFlex.uniqueCount))

-- Haunted Quarter as only unique cannot create a 5th type by leaving unique.
resetPlayers({'Red'})
addDistrict('Red', 'Manor', 'noble', 3)
addDistrict('Red', 'Temple', 'religious', 1)
addDistrict('Red', 'Tavern', 'trade', 1)
addDistrict('Red', 'Haunted Quarter', 'unique', 2)
local hqOnly = optimizeFlexibleTypeScoring('Red')
check('END-3 Haunted Quarter alone cannot fake 5 types',
    hqOnly.typeCount == 4,
    'typeCount=' .. tostring(hqOnly.typeCount))

-- Ivory Tower + Haunted Quarter can score Ivory Tower if HQ counts as non-unique.
resetPlayers({'Red'})
addDistrict('Red', 'Ivory Tower', 'unique', 5)
addDistrict('Red', 'Haunted Quarter', 'unique', 2)
local ivoryHq = optimizeFlexibleTypeScoring('Red')
check('END-3 Ivory Tower + Haunted Quarter yields only-unique Ivory Tower',
    ivoryHq.uniqueCount == 1 and ivoryHq.bonus >= 5,
    'unique=' .. tostring(ivoryHq.uniqueCount) .. ' bonus=' .. tostring(ivoryHq.bonus))

-- Capitol can use Haunted Quarter as the third district of a type.
resetPlayers({'Red'})
addDistrict('Red', 'Capitol', 'unique', 5)
addDistrict('Red', 'Watchtower', 'military', 1)
addDistrict('Red', 'Prison', 'military', 2)
addDistrict('Red', 'Haunted Quarter', 'unique', 2)
local capitolHq = optimizeFlexibleTypeScoring('Red')
check('END-7 Capitol counts Haunted Quarter toward 3 same type',
    capitolHq.maxSame >= 3,
    'maxSame=' .. tostring(capitolHq.maxSame))

-- Wishing Well 2016 text includes itself.
resetPlayers({'Red'})
addDistrict('Red', 'Wishing Well', 'unique', 5)
addDistrict('Red', 'Keep', 'unique', 3)
local well = optimizeFlexibleTypeScoring('Red')
check('END-2 Wishing Well unique count includes itself',
    well.uniqueCount == 2,
    'unique=' .. tostring(well.uniqueCount))

-- Monument cap uses physical cards, not completion value.
resetPlayers({'Red'})
for i = 1, 5 do
    addDistrict('Red', 'Filler' .. i, 'trade', 1)
end
check('UNQ-4 Monument blocked at 5 physical districts', monumentBlockedForCity('Red') == true)
resetPlayers({'Red'})
addDistrict('Red', 'Monument', 'unique', 4, 2)
addDistrict('Red', 'Tavern', 'trade', 1)
addDistrict('Red', 'Market', 'trade', 2)
check('UNQ-4 Monument allowed below 5 physical districts', monumentBlockedForCity('Red') == false)

-- Tiebreak ignores a killed non-rank-4 character.
check('END-5 killed Warlord is not a revealed rank',
    (function()
        G.killedChar = 'b5cb6b'
        return revealedTiebreakRank('b5cb6b') == 0
    end)())
check('END-5 killed King still counts as revealed rank 4',
    (function()
        G.killedChar = 'af751d'
        return revealedTiebreakRank('af751d') == 4
    end)())
G.killedChar = nil

-- Full endGame scoring.
resetPlayers({'Red', 'Blue'})
addDistrict('Red', 'Statue', 'unique', 3)
addDistrict('Red', 'Monument', 'unique', 4, 2)
addDistrict('Red', 'Wishing Well', 'unique', 5)
addDistrict('Blue', 'Dragon Gate', 'unique', 6)
G.citySize.Red = 8
G.citySize.Blue = 8
G.completedFirst = 'Red'
G.crownIndex = 1
G.chosenBy.Red = 'af751d'   -- King, rank 4
G.chosenBy.Blue = 'b5cb6b'  -- Warlord, rank 8
G.gold.Red = 0
G.gold.Blue = 0

local hands = {Red = {}, Blue = {}}
Player.Red = {
    color = 'Red', seated = true, host = true,
    getHandObjects = function() return hands.Red end,
    getHandCount = function() return #hands.Red end,
}
Player.Blue = {
    color = 'Blue', seated = true, host = false,
    getHandObjects = function() return hands.Blue end,
    getHandCount = function() return #hands.Blue end,
}

endGame()
local body = scoreBody()
check('END-1 Statue scores +5 with the crown', body:find('%+5  Statue %(has crown%)') ~= nil, body)
check('UNQ-4 Monument has no fabricated +4 empty-hand bonus', body:find('Monument %(empty hand%)') == nil, body)
check('END-2 endGame Wishing Well includes itself', body:find('%+3  Wishing Well %(3 uniques%)') ~= nil, body)
check('first completer gets +4', body:find('%+4  First completed city') ~= nil, body)
check('other completed city gets +2', body:find('%+2  Completed city') ~= nil, body)

-- Tiebreak: equal scores, killed Warlord should lose to revealed King.
resetPlayers({'Red', 'Blue'})
G.cityScore.Red = 20
G.cityScore.Blue = 20
G.chosenBy.Red = 'af751d'  -- King rank 4, revealed
G.chosenBy.Blue = 'b5cb6b' -- Warlord rank 8, killed
G.killedChar = 'b5cb6b'
endGame()
check('END-5 tiebreak ignores killed Warlord',
    winnerText():find('Red') ~= nil,
    winnerText())

-- Map Room / Secret Vault see cards inside a hand deck.
resetPlayers({'Red'})
addDistrict('Red', 'Map Room', 'unique', 5)
hands.Red = {
    {
        type = 'Deck',
        getName = function() return 'Deck' end,
        getObjects = function()
            return {
                {name = 'Manor'},
                {name = 'Secret Vault'},
            }
        end,
    },
}
Player.Red = {
    color = 'Red', seated = true, host = true,
    getHandObjects = function() return hands.Red end,
    getHandCount = function() return 1 end,
}
endGame()
body = scoreBody()
check('END-6 Map Room counts district cards inside a hand deck',
    body:find('%+2  Map Room %(2 cards in hand%)') ~= nil, body)
check('END-6 Secret Vault scores from a hand deck',
    body:find('%+3  Secret Vault') ~= nil, body)

print(string.format('scoring checks: %d passed, %d failed', passes, fails))
if fails > 0 then os.exit(1) end
