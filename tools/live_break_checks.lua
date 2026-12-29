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
                ok and G.pendingChoice == nil and G.phase == 'SELECTION' and G.chosenBy[color] == nil,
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

        G.blackmailRefusalPending = {color = 'White', charGuid = G.currentChar}
        G.blackmailerColor = 'Red'
        G.buildLimit = 1
        UI.setValue('txtStatus', 'White refused blackmail.\nWaiting for the Blackmailer, then use ability and build.')
        onChat('!pass', {color = 'Red', host = false})
        local resolved = UI.getValue('txtStatus') or ''
        check('Blackmailer pass updates status', resolved:find('Waiting for the Blackmailer', 1, true) == nil and resolved:find('blackmail resolved', 1, true) ~= nil, resolved)

        G.blackmailRefusalPending = {color = 'White', charGuid = G.currentChar}
        G.blackmailRealChar = 'af751d'
        G.gold.White = 4
        UI.setValue('txtStatus', 'White refused blackmail.\nWaiting for the Blackmailer, then use ability and build.')
        onChat('!flip', {color = 'Red', host = false})
        local revealed = UI.getValue('txtStatus') or ''
        check('Blackmailer reveal updates status', revealed:find('Waiting for the Blackmailer', 1, true) == nil and revealed:find('blackmail resolved', 1, true) ~= nil, revealed)

        G.blackmailRefusalPending = {color = 'White', charGuid = G.currentChar}
        G.blackmailerColor = 'Red'
        G.targeting = 'blackmail_reveal'
        G.gold.White = 4
        UI.setValue('txtStatus', 'White refused blackmail.\nWaiting for the Blackmailer, then use ability and build.')
        local pok, perr = pcall(handleRankPick, {color = 'Red', host = false}, 1)
        local picked = UI.getValue('txtStatus') or ''
        check('Blackmailer Reveal click does not crash', pok, tostring(perr))
        check('Blackmailer Reveal click updates status', picked:find('Waiting for the Blackmailer', 1, true) == nil and picked:find('blackmail resolved', 1, true) ~= nil, picked)
    end
end

-- Stale pending choice must not beat the card still in hand.
do
    local World, G, err = loadWorld({'White', 'Red'})
    check('stale-choice world loads', World ~= nil, err)
    if World then
        G.setupMode = 'manual'
        G.manualSelection = {'563dd6', 'dff2e7', '0c6b16', 'af751d', 'a5b07c', '0b991f', '9281ca', 'b5cb6b', nil}
        G.includeRank9 = false
        G.bots = {}
        onBtnStart({color = 'White', host = true})
        local fok, ferr = World.flush(30000)
        check('stale-choice game reaches selection', fok and G.phase == 'SELECTION', tostring(ferr))
        local color = G.selectionOrder and G.selectionOrder[G.selectionStep]
        local king, alchemist = 'af751d', '0b991f'
        local function inPool(guid)
            for _, g in ipairs(G.activeCharGuids or {}) do if g == guid then return true end end
            return false
        end
        check('King and Alchemist are in the pool', color and inPool(king) and inPool(alchemist), tostring(color))
        if color and inPool(king) and inPool(alchemist) then
            local hands = World.hands()
            hands[color] = hands[color] or {}
            local function hold(guid)
                local card = World.byGuid(guid)
                card.heldBy = color
                table.insert(hands[color], card)
            end
            local function release(guid)
                local card = World.byGuid(guid)
                card.heldBy = nil
                for i = #hands[color], 1, -1 do if hands[color][i] == card then table.remove(hands[color], i) end end
            end
            hold(alchemist); hold(king)
            G.pendingChoice = alchemist
            onBtnReady({color = color, host = color == 'White'})
            check('rejected confirm clears the stale choice', G.pendingChoice == nil and G.chosenBy[color] == nil,
                'pending=' .. tostring(G.pendingChoice))
            release(alchemist)
            G.pendingChoice = alchemist
            onBtnReady({color = color, host = color == 'White'})
            local chosen = G.chosenBy[color] or G.chosenBy2[color]
            check('confirm uses the card still in hand', chosen == king, 'chosen=' .. tostring(chosen) .. ' pending=' .. tostring(G.pendingChoice))
        end
    end
end

-- Destroyed unique deck: a fresh game and three resets must restore 54+30 and deal 4 each.
do
    local World, G, err = loadWorld({'White', 'Red'})
    check('reset world loads', World ~= nil, err)
    if World then
        G.setupMode = 'scenario'
        G.scenarioIndex = 1
        G.uniqueMode = 'alluniques'
        G.randomizeUniques = false
        G.bots = {}
        local function districtCount()
            local d = World.byGuid('562430')
            return d and d.contents and #d.contents or -1
        end
        local function uniqueCount()
            local n = 0
            for _, o in ipairs(World.objects()) do
                if o.type == 'Deck' and o.contents and o.guid ~= '562430' then
                    local pure = #o.contents > 0
                    for _, rec in ipairs(o.contents) do
                        if rec.name == 'Manor' or rec.name == 'Castle' then pure = false end
                    end
                    if pure then n = math.max(n, #o.contents) end
                end
            end
            return n
        end
        local function looseCount()
            local n = 0
            for _, c in ipairs(World.districtCards()) do if c.zone == 'table' then n = n + 1 end end
            return n
        end
        local function armoryLoose()
            for _, c in ipairs(World.districtCards()) do
                if c.name == 'Armory' and c.zone == 'table' then return true end
            end
            return false
        end
        local function latestUniqueLog()
            local added = nil
            for _, line in ipairs(World.logs()) do
                local n = tostring(line):match('District deck ready: (%d+) unique districts added')
                if n then added = tonumber(n) end
            end
            return added
        end
        local function destroyEmptyUniqueDecks()
            for _, o in ipairs(World.objects()) do
                if o.type == 'Deck' and o.guid ~= '562430' and o.contents and #o.contents == 0 then
                    o.destruct()
                end
            end
        end
        -- Fresh game, then three reset/start cycles. Unique cards return asynchronously,
        -- merges land a few frames later, and an emptied deck is destroyed.
        local resetTimes = {}
        for pass = 1, 4 do
            onBtnStart({color = 'White', host = true})
            local fok, ferr = World.flush(40000)
            check('all-uniques start ' .. pass .. ' deals 4 and 4',
                fok and #(World.hands().White or {}) == 4 and #(World.hands().Red or {}) == 4,
                tostring(ferr) .. ' W=' .. #(World.hands().White or {}) .. ' R=' .. #(World.hands().Red or {}))
            local added = latestUniqueLog()
            check('start ' .. pass .. ' logs 30 uniques, not 83', added == 30, 'added=' .. tostring(added))
            check('start ' .. pass .. ' leaves no loose district card', looseCount() == 0, 'loose=' .. looseCount())
            check('start ' .. pass .. ' does not leave Armory loose', not armoryLoose())
            if pass < 4 then
                destroyEmptyUniqueDecks()
                local resetStarted = World.time()
                onBtnResetGame({color = 'White', host = true})
                local rok, rerr = World.flush(40000)
                resetTimes[pass] = World.time() - resetStarted
                check('reset ' .. pass .. ' restores 54 basics and 30 uniques',
                    rok and districtCount() == 54 and uniqueCount() == 30
                        and #(World.hands().White or {}) == 0 and #(World.hands().Red or {}) == 0,
                    tostring(rerr) .. ' district=' .. districtCount() .. ' unique=' .. uniqueCount())
                check('reset ' .. pass .. ' does not leave Armory loose', not armoryLoose())
            end
        end
        check('reset time stays roughly constant',
            resetTimes[1] and resetTimes[3] and resetTimes[3] <= resetTimes[1] + 1.0,
            't1=' .. tostring(resetTimes[1]) .. ' t2=' .. tostring(resetTimes[2]) .. ' t3=' .. tostring(resetTimes[3]))
    end
end

-- Tracked gold stays authoritative when the table scan finds no coins.
do
    local World, G, err = loadWorld({'White', 'Red', 'Orange'})
    check('gold world loads', World ~= nil, err)
    if World then
        G.setupMode = 'scenario'
        G.scenarioIndex = 1
        G.bots = {}
        onBtnStart({color = 'White', host = true})
        World.flush(40000)
        G.players = {'White', 'Red', 'Orange'}
        G.gold.Orange = 4
        for _, o in ipairs(World.objects()) do
            if o.name == 'Gold' then
                o.setPosition({x = 0, y = 1, z = 0})
            end
        end
        recountPhysicalGold()
        World.flush(2000)
        check('recount does not zero tracked gold', (G.gold.Orange or 0) == 4, 'gold=' .. tostring(G.gold.Orange))
        local near = 0
        local p = {x = -45.92, z = -14.17}
        for _, o in ipairs(World.objects()) do
            if o.name == 'Gold' and not o.inDeck and not o.inBag then
                local dx, dz = o.pos.x - p.x, o.pos.z - p.z
                if math.sqrt(dx * dx + dz * dz) <= 14 then near = near + 1 end
            end
        end
        check('recount restores Orange coins to the seat', near >= 4, 'near=' .. near)
    end
end

-- Several short seats in one recount must not steal each other's bowl coins.
do
    local World, G, err = loadWorld({'White', 'Red', 'Orange'})
    check('multi-seat gold world loads', World ~= nil, err)
    if World then
        G.setupMode = 'scenario'
        G.scenarioIndex = 1
        G.bots = {}
        onBtnStart({color = 'White', host = true})
        World.flush(40000)
        G.players = {'White', 'Red', 'Orange'}
        G.gold.White = 3
        G.gold.Red = 3
        G.gold.Orange = 4
        for _, o in ipairs(World.objects()) do
            if o.name == 'Gold' then
                o.setPosition({x = 0, y = 1, z = 0})
            end
        end
        recountPhysicalGold()
        World.flush(4000)
        local seats = {
            White = {x = 18.74, z = -27.75},
            Red = {x = -19.95, z = -27.63},
            Orange = {x = -45.92, z = -14.17},
        }
        for color, seat in pairs(seats) do
            local near = 0
            for _, o in ipairs(World.objects()) do
                if o.name == 'Gold' and not o.inDeck and not o.inBag then
                    local dx, dz = o.pos.x - seat.x, o.pos.z - seat.z
                    if math.sqrt(dx * dx + dz * dz) <= 14 then near = near + 1 end
                end
            end
            check(color .. ' physical gold matches tracked gold', near == (G.gold[color] or 0),
                'near=' .. near .. ' tracked=' .. tostring(G.gold[color]))
        end
    end
end

if fails > 0 then
    print(fails .. ' check(s) failed')
    os.exit(1)
end
print('all live-break checks passed')
