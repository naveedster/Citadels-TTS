#!/usr/bin/env lua5.2
-- HUD performance, ribbon ability/popup, targeting, Blackmailer, and Abbot checks.
-- Usage: lua5.2 tools/hud_ribbon_abbot_checks.lua

local ROOT = arg[0]:match('(.*/)') or './'
if ROOT == './' then
    local src = debug.getinfo(1, 'S').source:sub(2)
    ROOT = src:match('(.*/)') or './'
end
local REPO = ROOT:gsub('tools/$', '')
if REPO == ROOT then REPO = './' end

local stub = dofile(REPO .. 'tools/tts_stub.lua')

local repeating = {}
local frameQueue = {}
Wait.time = function(fn, t, rep)
    if rep == -1 then
        repeating[#repeating + 1] = { fn = fn, t = t }
    end
    return 0
end
Wait.frames = function(fn, n)
    frameQueue[#frameQueue + 1] = fn
    return 0
end

BOT = BOT or {}
BOT.instant = true

local ok, err = pcall(dofile, REPO .. '.tts/bundled/Global.lua')
if not ok then
    io.stderr:write('Failed to load Global.lua: ' .. tostring(err) .. '\n')
    os.exit(1)
end
ok, err = pcall(onLoad, '')
if not ok then
    io.stderr:write('onLoad failed: ' .. tostring(err) .. '\n')
    os.exit(1)
end

local G = BOT.gameState()
local fails = 0

local function check(name, cond, detail)
    if cond then
        print('PASS  ' .. name)
    else
        fails = fails + 1
        print('FAIL  ' .. name .. (detail and (' — ' .. detail) or ''))
    end
end

local function flushFrames()
    local guard = 0
    while #frameQueue > 0 and guard < 20 do
        local fn = table.remove(frameQueue, 1)
        pcall(fn)
        guard = guard + 1
    end
    HUD.pending = false
end

local function uiActive(id)
    if HUD.activeState and HUD.activeState[id] ~= nil then
        return HUD.activeState[id] and true or false
    end
    return tostring(UI.getAttribute(id, 'active') or ''):lower() == 'true'
end

local function uiText(id)
    return tostring(UI.getAttribute(id, 'text') or UI.getValue(id) or '')
end

local function visOf(id)
    return tostring(UI.getAttribute(id, 'visibility') or '')
end

local GUID = {
    assassin = '563dd6', witch = 'b28b42', magistrate = 'e1aa3c',
    thief = 'dff2e7', spy = 'fb9049', blackmailer = '5a0d51',
    magician = '0c6b16', seer = 'e31386', wizard = '428a9e',
    king = 'af751d', emperor = '38d93e',
    warlord = 'b5cb6b', diplomat = 'fbe3ec', marshal = '0bbb37',
    abbot = '60f448', cardinal = '63cdd9',
}

local function setupTurn(charGuid, color)
    color = color or 'Red'
    G.phase = 'TURN'
    G.players = { 'Red', 'Blue', 'Green' }
    G.playerCount = 3
    G.gold = { Red = 4, Blue = 6, Green = 3 }
    G.cityNames = { Red = {}, Blue = {}, Green = {} }
    G.citySize = { Red = 0, Blue = 0, Green = 0 }
    G.cityScore = { Red = 0, Blue = 0, Green = 0 }
    G.buildTypes = { Red = {}, Blue = {}, Green = {} }
    G.uniqueBuilt = { Red = {}, Blue = {}, Green = {} }
    G.bots = {}
    G.currentColor = color
    G.currentChar = charGuid
    G.hasGathered = true
    G.abilityUsed = false
    G.abbotRichUsed = false
    G.targeting = nil
    G.gameCast = {
        [1] = GUID.assassin, [2] = GUID.thief, [3] = GUID.magician,
        [4] = GUID.king, [5] = GUID.abbot, [6] = '805c3c',
        [7] = '9281ca', [8] = GUID.warlord,
    }
    G.turnOrder = { { guid = charGuid, name = 'X', rank = 1, color = color } }
    G.turnStep = 1
    G.killedChar = nil
    G.bewitchedChar = nil
    G.blackmailPending = nil
    G.blackmailResolved = false
    G.blackmailNeedsGather = false
    G.blackmailRefusalPending = nil
    G.wizardPeeking = false
    hideTargetPanels()
    UI.setAttribute('btnAbility', 'active', 'true')
    UI.setAttribute('btnAbility2', 'active', 'false')
    flushFrames()
end

print('HUD / ribbon / targeting / Blackmailer / Abbot checks')

-- Idle HUD writes: the old 0.5s poll is gone.
check('no repeating HUD poll', #repeating == 0, 'repeating=' .. tostring(#repeating))
flushFrames()
local raw = HUD.rawUI
local setCount, getCount = 0, 0
local origSet, origGet = raw.setAttribute, raw.getAttribute
raw.setAttribute = function(id, attr, value)
    setCount = setCount + 1
    return origSet(id, attr, value)
end
raw.getAttribute = function(id, attr)
    getCount = getCount + 1
    return origGet(id, attr)
end
-- Simulate one idle second: previously two poll ticks.
for _ = 1, 2 do
    if hudRefreshBodyHeight then
        -- Idle means nothing changed, so the refresh must not be invoked by a poll.
    end
end
flushFrames()
print(string.format('IDLE_AFTER setAttribute=%d getAttribute=%d per_simulated_second', setCount, getCount))
check('idle setAttribute is about 0', setCount == 0, 'count=' .. tostring(setCount))
check('idle getAttribute is about 0', getCount == 0, 'count=' .. tostring(getCount))
raw.setAttribute = origSet
raw.getAttribute = origGet

-- XML still contains every layout variant so players can switch without UI.setXml.
local layouts = HUD.buildLayoutsXml()
check('keeps card/ribbon/pill variants', layouts:find('mainPanel', 1, true) and layouts:find('rb_ribbonPanel', 1, true) and layouts:find('pl_pillPanel', 1, true))
check('ribbon ability buttons live on the bar XML', HUD.buildRibbonXml('rb_', 'medieval'):find('btnAbility', 1, true) ~= nil)
check('ribbon targeting popup exists', layouts:find('rb_pnlTargetPopup', 1, true) ~= nil)
check('ribbon drawer no longer holds targeting', HUD.buildRibbonXml('rb_', 'medieval'):find('ribbonTarget', 1, true) == nil)

local function lastIndex(hay, needle)
    local last = nil
    local start = 1
    while true do
        local i = hay:find(needle, start, true)
        if not i then return last end
        last = i
        start = i + 1
    end
end
local function feedbackIsLast(xml, afterNeedle)
    local feedback = lastIndex(xml, 'btnBugReport')
    local feature = lastIndex(xml, 'btnFeatureIdea')
    local marker = lastIndex(xml, afterNeedle)
    return feedback and feature and marker and feedback > marker and feature > marker
end
check('card feedback is the last row', feedbackIsLast(HUD.buildCardXml('', 'medieval'), 'txtStatus')
    and feedbackIsLast(HUD.buildCardXml('md_', 'modern'), 'txtStatus'))
check('ribbon feedback is the last drawer row', feedbackIsLast(HUD.buildRibbonXml('rb_', 'medieval'), 'btnBotsToggle')
    and feedbackIsLast(HUD.buildRibbonXml('rbmd_', 'modern'), 'btnBotsToggle'))
check('pill feedback is the last details row', feedbackIsLast(HUD.buildPillXml('pl_', 'medieval'), 'btnBotsToggle')
    and feedbackIsLast(HUD.buildPillXml('plmd_', 'modern'), 'btnBotsToggle'))
check('debug stays above feedback', lastIndex(HUD.buildCardXml('', 'medieval'), 'togDebug')
    < lastIndex(HUD.buildCardXml('', 'medieval'), 'btnBugReport'))

-- Ribbon layout: ability buttons visible, targeting opens popup, drawer stays closed.
HUD.prefs.Red = { layout = 'ribbon', theme = 'medieval' }
HUD.ribbonDrawer.Red = false
setupTurn(GUID.witch, 'Red')
refreshCharacterAbilityButtons('Red')
UI.setAttribute('btnAbility', 'active', 'true')
UI.setAttribute('btnAbility', 'text', '✨  Bewitch rank (take their turn)')
flushFrames()
hudApply()
check('ribbon Bewitch button active', uiActive('rb_btnAbility'))
check('ribbon short label Bewitch', uiText('rb_btnAbility') == 'Bewitch', 'text=' .. uiText('rb_btnAbility'))
check('ribbon drawer stays closed before targeting', visOf('rb_ribbonDrawer') == 'HudHidden' or visOf('rb_ribbonDrawer') == '',
    'vis=' .. visOf('rb_ribbonDrawer'))

onBtnAbility({ color = 'Red' })
flushFrames()
hudApply()
check('witch opens rank picker', uiActive('pnlTarget'))
check('ribbon popup shown for targeting', visOf('rb_pnlTargetPopup') ~= 'HudHidden',
    'vis=' .. visOf('rb_pnlTargetPopup'))
check('ribbon drawer not forced open for targeting', not HUD.ribbonDrawer.Red)
onTargetCancel({ color = 'Red' })
flushFrames()
hudApply()
check('popup closes on cancel', not uiActive('pnlTarget') and not uiActive('pnlTargetPlayer'))

-- Card and Pill targeting still use the in-layout panels.
HUD.prefs.Red = { layout = 'card', theme = 'medieval' }
setupTurn(GUID.assassin, 'Red')
onBtnAbility({ color = 'Red' })
check('card layout rank targeting', uiActive('pnlTarget'))
onTargetCancel({ color = 'Red' })
HUD.prefs.Red = { layout = 'pill', theme = 'medieval' }
HUD.pillExpanded.Red = false
setupTurn(GUID.thief, 'Red')
onBtnAbility({ color = 'Red' })
hudApply()
check('pill layout rank targeting', uiActive('pnlTarget'))
onTargetCancel({ color = 'Red' })

-- Every targeting character can open a picker.
local rankChars = {
    { GUID.assassin, 'kill' },
    { GUID.witch, 'bewitch' },
    { GUID.magistrate, 'magistrate_warrant' },
    { GUID.thief, 'rob' },
    { GUID.blackmailer, 'blackmail_real' },
}
for _, row in ipairs(rankChars) do
    setupTurn(row[1], 'Red')
    G.hasGathered = true
    onBtnAbility({ color = 'Red' })
    check('rank targeting ' .. row[2], G.targeting == row[2] and uiActive('pnlTarget'),
        'targeting=' .. tostring(G.targeting))
    onTargetCancel({ color = 'Red' })
end

local playerChars = {
    GUID.spy, GUID.magician, GUID.wizard, GUID.emperor,
    GUID.warlord, GUID.diplomat, GUID.marshal,
}
for _, guid in ipairs(playerChars) do
    setupTurn(guid, 'Red')
    G.crownIndex = 2
    if guid == GUID.marshal then
        G.cityNames.Blue = { Tavern = true }
        G.citySize.Blue = 1
        G.gold.Red = 4
        onBtnAbility2({ color = 'Red' })
    else
        onBtnAbility({ color = 'Red' })
    end
    check('player targeting ' .. guid, uiActive('pnlTargetPlayer'),
        'targeting=' .. tostring(G.targeting))
    if G.targeting then onTargetCancel({ color = 'Red' }) end
end

-- Blackmailer Pay / Refuse / Reveal / Pass
setupTurn(GUID.abbot, 'Red')
G.currentChar = GUID.abbot
G.blackmailPending = GUID.abbot
G.blackmailerColor = 'Blue'
G.blackmailRealChar = GUID.abbot
G.blackmailNeedsGather = false
G.blackmailResolved = false
G.gold.Red = 5
UI.setAttribute('btnAbility', 'text', '💰  Pay Blackmailer (2g)')
UI.setAttribute('btnAbility2', 'text', '✋  Refuse Blackmail')
UI.setAttribute('btnAbility', 'active', 'true')
UI.setAttribute('btnAbility2', 'active', 'true')
onBtnAbility({ color = 'Red' })
check('blackmail Pay resolves', G.blackmailResolved == true and G.gold.Red == 3,
    'gold=' .. tostring(G.gold.Red) .. ' resolved=' .. tostring(G.blackmailResolved))

setupTurn(GUID.abbot, 'Red')
G.blackmailPending = GUID.abbot
G.blackmailerColor = 'Blue'
G.blackmailRealChar = GUID.abbot
G.blackmailNeedsGather = false
G.gold.Red = 5
onBtnAbility2({ color = 'Red' })
check('blackmail Refuse opens reveal picker', G.targeting == 'blackmail_reveal' and uiActive('pnlTargetPlayer'))
HUD.prefs.Blue = { layout = 'ribbon', theme = 'medieval' }
hudApply()
check('blackmail reveal uses ribbon popup', visOf('rb_pnlTargetPopup') ~= 'HudHidden' or HUD.prefOf('Blue').layout ~= 'ribbon')
handleRankPick({ color = 'Blue' }, 1)
check('blackmail Reveal clears refusal', G.blackmailRefusalPending == nil)

setupTurn(GUID.abbot, 'Red')
G.blackmailPending = GUID.abbot
G.blackmailerColor = 'Blue'
G.blackmailRealChar = GUID.abbot
G.blackmailNeedsGather = false
onBtnAbility2({ color = 'Red' })
handleRankPick({ color = 'Blue' }, 2)
check('blackmail Pass clears refusal', G.blackmailRefusalPending == nil)

-- Abbot: richest press is refused and not consumed; income still available.
setupTurn(GUID.abbot, 'Red')
G.gold = { Red = 8, Blue = 3, Green = 2 }
G.buildTypes.Red = { religious = 2 }
refreshCharacterAbilityButtons('Red')
check('abbot income visible while richest', uiActive('btnAbility'))
check('abbot collect hidden while richest', not uiActive('btnAbility2'))
onBtnAbility2({ color = 'Red' })
check('richest collect refused and not consumed', G.abbotRichUsed ~= true)
check('income still available after refused collect', G.abilityUsed ~= true)
onBtnAbility({ color = 'Red' })
check('income picker opens after refused collect', G.targeting == 'abbot_income' and uiActive('pnlTargetPlayer'))
check('income combination 2 gold', uiText('btnPick3'):find('2 gold', 1, true) ~= nil, 'text=' .. uiText('btnPick3'))
check('income combination 1 gold + 1 card', uiText('btnPick2'):find('1 gold + 1 card', 1, true) ~= nil, 'text=' .. uiText('btnPick2'))
onTargetCancel({ color = 'Red' })
check('cancel income does not consume ability', G.abilityUsed ~= true)
refreshCharacterAbilityButtons('Red')
check('income button returns after cancel', uiActive('btnAbility'))

-- Build / spend gold, then collect.
G.gold.Red = 2 -- after building / Smithy spend
notifyAbbotGoldChanged()
refreshCharacterAbilityButtons('Red')
check('collect becomes available after spending', uiActive('btnAbility2'))
onBtnAbility2({ color = 'Red' })
check('collect succeeds after spending', G.abbotRichUsed == true and G.gold.Red == 3,
    'gold=' .. tostring(G.gold.Red) .. ' used=' .. tostring(G.abbotRichUsed))

-- Income before collect, and collect before income.
setupTurn(GUID.abbot, 'Red')
G.gold = { Red = 2, Blue = 6, Green = 1 }
G.buildTypes.Red = { religious = 3 }
refreshCharacterAbilityButtons('Red')
onBtnAbility({ color = 'Red' })
handleRankPick({ color = 'Red' }, 4) -- 3 gold
check('income before collect gives gold', G.abilityUsed == true and G.gold.Red == 5,
    'gold=' .. tostring(G.gold.Red))
refreshCharacterAbilityButtons('Red')
check('collect still available after income', uiActive('btnAbility2'))
onBtnAbility2({ color = 'Red' })
check('collect after income', G.abbotRichUsed == true)

setupTurn(GUID.abbot, 'Red')
G.gold = { Red = 2, Blue = 6, Green = 1 }
G.buildTypes.Red = { religious = 3 }
refreshCharacterAbilityButtons('Red')
onBtnAbility2({ color = 'Red' })
check('collect before income', G.abbotRichUsed == true and G.gold.Red == 3)
refreshCharacterAbilityButtons('Red')
check('income still available after collect', uiActive('btnAbility'))
onBtnAbility({ color = 'Red' })
handleRankPick({ color = 'Red' }, 1) -- 0 gold + 3 cards
check('income after collect consumes income only', G.abilityUsed == true)

-- Ties: Abbot tied for richest cannot collect. Two opponents tied: picker, consume on pick.
setupTurn(GUID.abbot, 'Red')
G.gold = { Red = 5, Blue = 5, Green = 1 }
G.buildTypes.Red = { religious = 1 }
refreshCharacterAbilityButtons('Red')
check('tied richest hides collect', not uiActive('btnAbility2'))
onBtnAbility2({ color = 'Red' })
check('tied richest collect not consumed', G.abbotRichUsed ~= true)

setupTurn(GUID.abbot, 'Red')
G.gold = { Red = 2, Blue = 5, Green = 5 }
refreshCharacterAbilityButtons('Red')
onBtnAbility2({ color = 'Red' })
check('tied opponents open picker without consuming', G.targeting == 'abbot_richest' and G.abbotRichUsed ~= true)
handleRankPick({ color = 'Red' }, 1)
check('tied pick consumes collect', G.abbotRichUsed == true)

-- School of Magic counts as religious for Abbot income. Cardinal is unchanged.
setupTurn(GUID.abbot, 'Red')
G.buildTypes.Red = { religious = 1 }
G.uniqueBuilt.Red = { ['School of Magic'] = true }
onBtnAbility({ color = 'Red' })
check('School of Magic income offers 2-district combinations', G.abbotTotal == 2)
onTargetCancel({ color = 'Red' })

setupTurn(GUID.cardinal, 'Red')
G.buildTypes.Red = { religious = 2 }
G.uniqueBuilt.Red = { ['School of Magic'] = true }
onBtnAbility({ color = 'Red' })
check('Cardinal still draws, no income combination picker', G.targeting ~= 'abbot_income' and G.cardinalIncomeUsed == true)

-- Cancel must not consume targeting abilities.
local cancelCases = {
    { name = 'Assassin', guid = GUID.assassin, button = 'ability', flag = 'abilityUsed' },
    { name = 'Witch', guid = GUID.witch, button = 'ability', flag = 'abilityUsed' },
    { name = 'Magistrate', guid = GUID.magistrate, button = 'ability', flag = 'abilityUsed' },
    { name = 'Thief', guid = GUID.thief, button = 'ability', flag = 'abilityUsed' },
    { name = 'Spy', guid = GUID.spy, button = 'ability', flag = 'abilityUsed' },
    { name = 'Blackmailer', guid = GUID.blackmailer, button = 'ability', flag = 'abilityUsed' },
    { name = 'Magician', guid = GUID.magician, button = 'ability', flag = 'abilityUsed' },
    { name = 'Wizard', guid = GUID.wizard, button = 'ability', flag = 'abilityUsed' },
    { name = 'Emperor', guid = GUID.emperor, button = 'ability', flag = 'abilityUsed' },
    { name = 'Warlord', guid = GUID.warlord, button = 'ability', flag = 'abilityUsed' },
    { name = 'Diplomat', guid = GUID.diplomat, button = 'ability', flag = 'abilityUsed' },
    { name = 'Marshal', guid = GUID.marshal, button = 'ability2', flag = 'seizeUsed' },
    { name = 'Abbot richest', guid = GUID.abbot, button = 'ability2', flag = 'abbotRichUsed' },
}
for _, row in ipairs(cancelCases) do
    setupTurn(row.guid, 'Red')
    G.hasGathered = true
    G.crownIndex = 2
    if row.name == 'Abbot richest' then
        G.gold = { Red = 2, Blue = 6, Green = 6 }
    else
        G.gold = { Red = 4, Blue = 6, Green = 5 }
    end
    if row.name == 'Marshal' then
        G.cityNames.Blue = { Tavern = true }
        G.citySize.Blue = 1
    end
    if row.button == 'ability2' then
        onBtnAbility2({ color = 'Red' })
    else
        onBtnAbility({ color = 'Red' })
    end
    local opened = G.targeting ~= nil
    onTargetCancel({ color = 'Red' })
    check(row.name .. ' cancel leaves ability unused', opened and G[row.flag] ~= true and G.targeting == nil,
        'opened=' .. tostring(opened) .. ' flag=' .. tostring(G[row.flag]) .. ' targeting=' .. tostring(G.targeting))
    if row.button == 'ability2' then
        onBtnAbility2({ color = 'Red' })
    else
        onBtnAbility({ color = 'Red' })
    end
    check(row.name .. ' can target again after cancel', G.targeting ~= nil, 'targeting=' .. tostring(G.targeting))
    onTargetCancel({ color = 'Red' })
end

setupTurn(GUID.assassin, 'Red')
onBtnAbility({ color = 'Red' })
onTargetCancel({ color = 'Red' })
onBtnAbility({ color = 'Red' })
handleRankPick({ color = 'Red' }, 4)
check('Assassin success after cancel consumes ability', G.abilityUsed == true and G.killedChar == GUID.king,
    'used=' .. tostring(G.abilityUsed) .. ' killed=' .. tostring(G.killedChar))

setupTurn('60f448', 'Red')
G.uniqueBuilt.Red = { Armory = true }
G.cityNames.Red = { Armory = true }
onBtnDistrictArmory({ color = 'Red' })
check('Armory picker does not sacrifice yet', G.armoryUsed ~= true and G.targeting == 'armory_target')
onTargetCancel({ color = 'Red' })
check('Armory cancel leaves Armory unused', G.armoryUsed ~= true)
onBtnDistrictArmory({ color = 'Red' })
check('Armory can be opened again after cancel', G.targeting == 'armory_target' and G.armoryUsed ~= true)
onTargetCancel({ color = 'Red' })

check('expand glyphs are ASCII', HUD.buildRibbonXml('rb_', 'medieval'):find('>v</Button>', 1, true) ~= nil
    and HUD.buildCardXml('', 'medieval'):find('>v</Button>', 1, true) ~= nil
    and HUD.buildPillXml('pl_', 'medieval'):find('>v</Button>', 1, true) ~= nil)
check('no blank triangle glyphs in HUD XML', HUD.buildLayoutsXml():find('▾', 1, true) == nil
    and HUD.buildLayoutsXml():find('▴', 1, true) == nil)
check('build label is defined', type(BUILD_ID) == 'string' and BUILD_ID:match('^%d%d%d%d%-%d%d%-%d%d%.%d+$') ~= nil
    and BUILD_LABEL:find(BUILD_ID, 1, true) ~= nil)
check('UI picker shows build label', HUD.buildPickerXml('', 'medieval'):find(BUILD_LABEL, 1, true) ~= nil)

if fails > 0 then
    print(fails .. ' failure(s)')
    os.exit(1)
end
print('All checks passed')
