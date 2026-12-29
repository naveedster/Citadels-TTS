#!/usr/bin/env lua5.2
-- Live-TTS break checks: Start Game spam, Ready userdata, blackmail status.
-- Usage: lua5.2 tools/live_break_checks.lua

local ROOT = arg[0]:match('(.*/)') or './'
if ROOT == './' then
    local src = debug.getinfo(1, 'S').source:sub(2)
    ROOT = src:match('(.*/)') or './'
end
local REPO = ROOT:gsub('tools/$', '')
if REPO == ROOT then REPO = './' end

local fails = 0
local function check(name, cond, detail)
    if cond then
        print('PASS  ' .. name)
    else
        fails = fails + 1
        print('FAIL  ' .. name .. (detail and (' — ' .. detail) or ''))
    end
end

local function loadWorld(colors)
    dofile(REPO .. 'tools/tts_stub.lua')
    local World = dofile(REPO .. 'tools/fuzz_world.lua')
    World.reset({colors = colors})
    World.install()
    BOT = {}
    BOT.instant = true
    local ok, err = pcall(dofile, REPO .. '.tts/bundled/Global.lua')
    if not ok then return nil, nil, 'load: ' .. tostring(err) end
    pcall(onLoad, '')
    return World, BOT.gameState(), nil
end

local DISTRICT = {
    Manor=true, Castle=true, Palace=true, Temple=true, Church=true, Monastery=true, Cathedral=true,
    Tavern=true, ['Trading Post']=true, Market=true, Docks=true, Harbor=true, ['Town Hall']=true,
    Watchtower=true, Prison=true, Barracks=true, Fortress=true,
    Armory=true, Basilica=true, Capitol=true, ['Dragon Gate']=true, Factory=true, Framework=true,
    ['Gold Mine']=true, ['Great Wall']=true, ['Haunted Quarter']=true, ['Imperial Treasury']=true,
    ['Ivory Tower']=true, Keep=true, Laboratory=true, Library=true, ['Map Room']=true, Monument=true,
    Museum=true, Necropolis=true, Observatory=true, Park=true, ['Poor House']=true, Quarry=true,
    ['School of Magic']=true, ['Secret Vault']=true, Smithy=true, Stables=true, Statue=true,
    ["Thieves' Den"]=true, Theater=true, ['Wishing Well']=true,
}

local function districtHandCount(World, color)
    local n = 0
    for _, card in ipairs((World.hands()[color]) or {}) do
        if DISTRICT[card.name] then n = n + 1 end
    end
    return n
end

local function gameStartedCount(World)
    local n = 0
    for _, line in ipairs(World.logs()) do
        if tostring(line):find('Game started', 1, true) then n = n + 1 end
    end
    return n
end

-- Run queued waits until selection begins, then ignore later bot/selection callbacks
-- so the opening deal can be counted before anyone gathers.
local function armSelectionStop(G)
    local stop = false
    local real = Wait.time
    Wait.time = function(fn, t)
        return real(function()
            if stop then return end
            fn()
            if G.phase == 'SELECTION' then stop = true end
        end, t)
    end
    return function() stop = false end
end

local function userdataPlayer(color, host)
    return setmetatable({color = color, host = host and true or false, seated = true, steam_name = color}, {
        __index = function(_, key)
            error('cannot access field ' .. tostring(key) .. ' of userdata<LuaPlayer>', 2)
        end,
    })
end

-- ── Start Game spam ──────────────────────────────────────────
do
    local World, G, err = loadWorld({'White', 'Red'})
    check('start world loads', World ~= nil, err)
    if World then
        G.setupMode = 'scenario'
        G.scenarioIndex = 1
        G.bots = {White = true, Red = true}
        local resume = armSelectionStop(G)
        local host = {color = 'White', host = true}
        for _ = 1, 5 do onBtnStart(host) end
        check('five Start clicks schedule one game', gameStartedCount(World) == 1,
            'started=' .. gameStartedCount(World))
        check('Start lock is set before the delayed phase change', G.starting == true and G.phase == 'SETUP',
            'starting=' .. tostring(G.starting) .. ' phase=' .. tostring(G.phase))
        check('Start button disables on the first click', UI.getAttribute('btnStart', 'active') == 'false',
            tostring(UI.getAttribute('btnStart', 'active')))
        local fok, ferr = World.flush(20000)
        check('opening deal flushes', fok, tostring(ferr))
        check('White is dealt 2 gold once', (G.gold.White or 0) == 2, 'gold=' .. tostring(G.gold.White))
        check('Red is dealt 2 gold once', (G.gold.Red or 0) == 2, 'gold=' .. tostring(G.gold.Red))
        check('White is dealt 4 district cards once', districtHandCount(World, 'White') == 4,
            'cards=' .. districtHandCount(World, 'White'))
        check('Red is dealt 4 district cards once', districtHandCount(World, 'Red') == 4,
            'cards=' .. districtHandCount(World, 'Red'))
        check('selection phase begins once', G.phase == 'SELECTION' and (G.roundNumber or 0) == 1,
            'phase=' .. tostring(G.phase) .. ' round=' .. tostring(G.roundNumber))

        -- Reset must clear the Start lock and the resetting guard must still refuse Start.
        resume()
        onBtnResetGame({color = 'White', host = true})
        check('reset sets the resetting guard', G.resetting == true)
        onBtnStart(host)
        check('Start during reset does not begin a game', G.phase == 'SETUP' and G.starting ~= true,
            'phase=' .. tostring(G.phase) .. ' starting=' .. tostring(G.starting))
        local rok, rerr = World.flush(20000)
        check('reset flushes', rok, tostring(rerr))
        check('reset clears Start lock', G.starting ~= true and G.resetting ~= true and G.phase == 'SETUP',
            'starting=' .. tostring(G.starting) .. ' resetting=' .. tostring(G.resetting) .. ' phase=' .. tostring(G.phase))
        check('reset re-enables Start', UI.getAttribute('btnStart', 'active') == 'true',
            tostring(UI.getAttribute('btnStart', 'active')))

        armSelectionStop(G)
        onBtnStart(host)
        local fok2, ferr2 = World.flush(20000)
        check('Start works again after reset', fok2 and G.phase == 'SELECTION', tostring(ferr2) .. ' phase=' .. tostring(G.phase))
        check('second game starts once', gameStartedCount(World) == 2, 'started=' .. gameStartedCount(World))
        check('second game deals White 4 cards', districtHandCount(World, 'White') == 4,
            'cards=' .. districtHandCount(World, 'White'))
    end
end

-- ── Ready click from real Player userdata ────────────────────
do
    local World, G, err = loadWorld({'White', 'Red'})
    check('ready world loads', World ~= nil, err)
    if World then
        G.setupMode = 'scenario'
        G.scenarioIndex = 1
        G.bots = {}
        onBtnStart({color = 'White', host = true})
        local fok, ferr = World.flush(20000)
        check('human selection reaches SELECTION', fok and G.phase == 'SELECTION', tostring(ferr) .. ' phase=' .. tostring(G.phase))
        local color = G.selectionOrder and G.selectionOrder[G.selectionStep]
        local g1 = G.activeCharGuids and G.activeCharGuids[1]
        local g2 = G.activeCharGuids and G.activeCharGuids[2]
        check('selection pool has two character cards', color and g1 and g2,
            'color=' .. tostring(color) .. ' cards=' .. tostring(g1) .. ',' .. tostring(g2))
        if color and g1 and g2 then
            local c1, c2 = World.byGuid(g1), World.byGuid(g2)
            local hands = World.hands()
            hands[color] = hands[color] or {}
            c1.heldBy = color
            c2.heldBy = color
            table.insert(hands[color], c1)
            table.insert(hands[color], c2)
            G.pendingChoice = g1
            local stub = userdataPlayer(color, color == 'White')
            local ok, readyErr = pcall(onBtnReady, stub)
            check('Ready with Player userdata does not throw on lockIn', ok, tostring(readyErr))
            check('extra character cards still block a normal Ready click',
                ok and G.pendingChoice == g1 and G.phase == 'SELECTION',
                'pending=' .. tostring(G.pendingChoice) .. ' phase=' .. tostring(G.phase))
            -- Popup / timer lock-in still passes a plain table with lockIn.
            local ok2, lockErr = pcall(onBtnReady, {color = color, lockIn = true})
            check('table lockIn Ready still runs', ok2, tostring(lockErr))
        end
    end
end

-- ── Blackmail status clears after Pay / Refuse ───────────────
do
    local World, G, err = loadWorld({'White', 'Red'})
    check('blackmail world loads', World ~= nil, err)
    if World then
        G.phase = 'TURN'
        G.currentColor = 'White'
        G.currentChar = '5a0d51'
        G.players = {'White', 'Red'}
        G.gold = {White = 4, Red = 2}
        G.blackmailerColor = 'Red'
        G.blackmailPending = G.currentChar
        G.blackmailNeedsGather = false
        G.blackmailResolved = false
        G.blackmailRealChar = G.currentChar
        G.blackmailRealTokenGuid = '21d6ca'
        G.buildLimit = 1
        UI.setValue('txtStatus', 'Resources gathered. Resolve blackmail:\nPay or Refuse, then use ability and build.')
        onBtnAbility({color = 'White', host = true})
        local paid = UI.getValue('txtStatus') or ''
        check('Pay blackmail updates status', paid:find('Resolve blackmail', 1, true) == nil and paid:find('blackmail paid', 1, true) ~= nil, paid)

        G.blackmailPending = G.currentChar
        G.blackmailResolved = false
        G.blackmailRefusalPending = nil
        G.bots = {Red = true}
        UI.setValue('txtStatus', 'Resources gathered. Resolve blackmail:\nPay or Refuse, then use ability and build.')
        onBtnAbility2({color = 'White', host = true})
        local refused = UI.getValue('txtStatus') or ''
        check('Refuse blackmail updates status', refused:find('Resolve blackmail', 1, true) == nil and refused:find('refused blackmail', 1, true) ~= nil, refused)
    end
end

if fails > 0 then
    print(fails .. ' check(s) failed')
    os.exit(1)
end
print('all live-break checks passed')
