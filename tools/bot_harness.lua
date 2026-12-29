#!/usr/bin/env lua5.2
-- Headless Citadels bot harness.
-- Loads Global.lua against TTS stubs, then plays simplified bot-only games
-- using the same BOT scoring / sampling functions as the live script.

local ROOT = arg[0]:match('(.*/)') or './'
if ROOT == './' then
    -- Allow `lua5.2 tools/bot_harness.lua` from repo root.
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

if not BOT or not BOT.gameState then
    io.stderr:write('BOT brain missing after load\n')
    os.exit(1)
end

local G = BOT.gameState()

local CLASSIC = {
    {guid='563dd6', name='Assassin', rank=1},
    {guid='dff2e7', name='Thief', rank=2},
    {guid='0c6b16', name='Magician', rank=3},
    {guid='af751d', name='King', rank=4},
    {guid='a5b07c', name='Bishop', rank=5},
    {guid='805c3c', name='Merchant', rank=6},
    {guid='9281ca', name='Architect', rank=7},
    {guid='b5cb6b', name='Warlord', rank=8},
}

local DISTRICTS = {
    {name='Manor', cost=3, dtype='noble'},
    {name='Castle', cost=4, dtype='noble'},
    {name='Palace', cost=5, dtype='noble'},
    {name='Temple', cost=1, dtype='religious'},
    {name='Church', cost=2, dtype='religious'},
    {name='Monastery', cost=3, dtype='religious'},
    {name='Cathedral', cost=5, dtype='religious'},
    {name='Tavern', cost=1, dtype='trade'},
    {name='Trading Post', cost=2, dtype='trade'},
    {name='Market', cost=2, dtype='trade'},
    {name='Docks', cost=3, dtype='trade'},
    {name='Harbor', cost=4, dtype='trade'},
    {name='Town Hall', cost=5, dtype='trade'},
    {name='Watchtower', cost=1, dtype='military'},
    {name='Prison', cost=2, dtype='military'},
    {name='Barracks', cost=3, dtype='military'},
    {name='Fortress', cost=5, dtype='military'},
}

local function shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
end

local function copyDeck()
    local deck = {}
    for _ = 1, 3 do
        for _, d in ipairs(DISTRICTS) do
            table.insert(deck, {name=d.name, cost=d.cost, dtype=d.dtype})
        end
    end
    shuffle(deck)
    return deck
end

local function cityScore(p)
    local s = 0
    local types = {}
    for _, d in ipairs(p.city) do
        s = s + d.cost
        types[d.dtype] = true
    end
    local n = 0
    for _ in pairs(types) do n = n + 1 end
    if n >= 5 then s = s + 3 end
    if #p.city >= 7 then s = s + 2 end
    if p.completedFirst then s = s + 2 end
    return s
end

local function syncPublic(players)
    G.players = {}
    G.gold = {}
    G.citySize = {}
    G.cityScore = {}
    G.cityNames = {}
    G.cityTypes = {}
    G.buildTypes = {}
    BOT.simHands = {}
    for _, p in ipairs(players) do
        table.insert(G.players, p.color)
        G.gold[p.color] = p.gold
        G.citySize[p.color] = #p.city
        G.cityScore[p.color] = cityScore(p)
        G.cityNames[p.color] = {}
        G.cityTypes[p.color] = {}
        G.buildTypes[p.color] = {}
        for _, d in ipairs(p.city) do
            G.cityNames[p.color][d.name] = true
            G.cityTypes[p.color][d.dtype] = true
            G.buildTypes[p.color][d.dtype] = (G.buildTypes[p.color][d.dtype] or 0) + 1
        end
        BOT.simHands[p.color] = p.hand
    end
end

local function draw(deck, n)
    local out = {}
    for _ = 1, n do
        if #deck == 0 then break end
        table.insert(out, table.remove(deck))
    end
    return out
end

local function playGame(diffs, seed)
    math.randomseed(seed)
    local colors = {'Red', 'Blue', 'Green', 'Yellow'}
    local players = {}
    G.bots = {}
    G.botDifficulty = {}
    G.playerCount = 4
    G.roundNumber = 1
    G.crownIndex = 1
    G.faceUpDiscards = {}
    G.killedChar = nil
    G.bewitchedChar = nil
    G.currentChar = nil
    G.gameCast = {}
    for i, c in ipairs(CLASSIC) do G.gameCast[c.rank] = c.guid end

    local deck = copyDeck()
    for i, color in ipairs(colors) do
        local p = {color=color, gold=2, hand=draw(deck, 4), city={}, diff=diffs[i], completedFirst=false}
        players[i] = p
        G.bots[color] = true
        G.botDifficulty[color] = diffs[i]
    end

    local firstFinisher = nil
    local errors = {}
    for round = 1, 18 do
        G.roundNumber = round
        G.killedChar = nil
        G.faceUpDiscards = {}
        -- Face-up discard one non-king character, matching the 4p rule loosely.
        local pool = {}
        for _, c in ipairs(CLASSIC) do table.insert(pool, c.guid) end
        local fu = pool[math.random(#pool)]
        if fu ~= 'af751d' then
            G.faceUpDiscards[fu] = true
            for i = #pool, 1, -1 do if pool[i] == fu then table.remove(pool, i) end end
        end
        -- Remaining 7 cards, 4 players pick in crown order. Extra cards discarded face-down (ignored).
        local order = {}
        for i = 0, 3 do
            table.insert(order, players[((G.crownIndex - 1 + i) % 4) + 1])
        end
        local picks = {}
        for _, p in ipairs(order) do
            syncPublic(players)
            G.activeCharGuids = pool
            G.botSeenChars = G.botSeenChars or {}
            G.botSeenChars[p.color] = {round=round, guids={}}
            for _, g in ipairs(pool) do G.botSeenChars[p.color].guids[g] = true end
            local choice = BOT.chooseCharacter(p.color, pool)
            if not choice or not choice.guid then
                table.insert(errors, 'no character pick')
                choice = {guid = pool[1]}
            end
            picks[p.color] = choice.guid
            for i = #pool, 1, -1 do if pool[i] == choice.guid then table.remove(pool, i) end end
        end

        -- Turns in rank order
        for _, ch in ipairs(CLASSIC) do
            local owner = nil
            for color, guid in pairs(picks) do if guid == ch.guid then owner = color end end
            if owner and not G.faceUpDiscards[ch.guid] and G.killedChar ~= ch.guid then
                local p
                for _, pl in ipairs(players) do if pl.color == owner then p = pl end end
                G.currentChar = ch.guid
                G.currentColor = owner
                syncPublic(players)

                -- Rank 1 kill using public ranks
                if ch.rank == 1 then
                    local target = BOT.choosePublicRank(owner, nil, function(candidate)
                        return (candidate.rank or 0) + 1
                    end, 'assassinated')
                    if target then G.killedChar = target.guid end
                end

                -- Gather
                local takeGold = BOT.chooseGather(owner)
                if takeGold then
                    p.gold = p.gold + 2
                else
                    local drawn = draw(deck, 2)
                    if #drawn > 0 then
                        local keep = BOT.chooseKeepCard(owner, drawn, p.gold)
                        local keepName = keep and keep.card and keep.card.name
                        local kept = false
                        for _, card in ipairs(drawn) do
                            if not kept and (not keepName or card.name == keepName) then
                                table.insert(p.hand, card)
                                kept = true
                            end
                        end
                    end
                end

                -- Income
                if ch.rank == 4 then
                    local n = 0
                    for _, d in ipairs(p.city) do if d.dtype == 'noble' then n = n + 1 end end
                    p.gold = p.gold + n
                    for i, pl in ipairs(players) do if pl.color == owner then G.crownIndex = i end end
                elseif ch.rank == 5 then
                    local n = 0
                    for _, d in ipairs(p.city) do if d.dtype == 'religious' then n = n + 1 end end
                    p.gold = p.gold + n
                elseif ch.rank == 6 then
                    local n = 0
                    for _, d in ipairs(p.city) do if d.dtype == 'trade' then n = n + 1 end end
                    p.gold = p.gold + n + 1
                elseif ch.rank == 7 then
                    for _, card in ipairs(draw(deck, 2)) do table.insert(p.hand, card) end
                elseif ch.rank == 8 then
                    local n = 0
                    for _, d in ipairs(p.city) do if d.dtype == 'military' then n = n + 1 end end
                    p.gold = p.gold + n
                    -- Destroy a cheap district in the public leader if affordable and city incomplete.
                    local leader
                    local best = -1
                    for _, o in ipairs(players) do
                        if o.color ~= owner and #o.city < 7 and #o.city > best then
                            best = #o.city
                            leader = o
                        end
                    end
                    if leader and #leader.city > 0 then
                        local idx, cost = nil, 99
                        for i, d in ipairs(leader.city) do
                            if d.cost < cost then idx, cost = i, d.cost end
                        end
                        local destroyCost = math.max(0, cost - 1)
                        if idx and destroyCost <= p.gold and math.random() > (p.diff == 'easy' and 0.45 or 0.15) then
                            p.gold = p.gold - destroyCost
                            table.remove(leader.city, idx)
                        end
                    end
                end

                -- Build
                local builds = (ch.rank == 7) and 3 or 1
                for _ = 1, builds do
                    syncPublic(players)
                    local options = {}
                    for i, card in ipairs(p.hand) do
                        local dup = false
                        for _, d in ipairs(p.city) do if d.name == card.name then dup = true end end
                        if not dup and card.cost <= p.gold then
                            local score = BOT.scoreBuildCard(owner, card, p.gold, {})
                            table.insert(options, {idx=i, card=card, score=score, label=card.name, reason='sim build'})
                        end
                    end
                    if #options == 0 then break end
                    local pick = BOT.pick(owner, options, 'built')
                    if not pick then break end
                    p.gold = p.gold - pick.card.cost
                    table.insert(p.city, pick.card)
                    table.remove(p.hand, pick.idx)
                    -- idx may shift; rebuild next loop from current hand
                end

                if #p.city >= 7 and not firstFinisher then
                    firstFinisher = p.color
                    p.completedFirst = true
                end
            end
        end
        if firstFinisher then break end
    end

    local results = {}
    local best, winner = -1, nil
    for _, p in ipairs(players) do
        local s = cityScore(p)
        table.insert(results, {color=p.color, diff=p.diff, score=s, city=#p.city})
        if s > best then best, winner = s, p end
    end
    return winner, results, errors
end

local function runMatchup(label, diffs, games)
    local wins = {easy=0, normal=0, hard=0}
    local scores = {easy=0, normal=0, hard=0}
    local counts = {easy=0, normal=0, hard=0}
    local errN = 0
    for i = 1, games do
        local winner, results, errors = playGame(diffs, 1000 + i * 17)
        errN = errN + #errors
        if winner then wins[winner.diff] = (wins[winner.diff] or 0) + 1 end
        for _, r in ipairs(results) do
            scores[r.diff] = (scores[r.diff] or 0) + r.score
            counts[r.diff] = (counts[r.diff] or 0) + 1
        end
    end
    print(string.format('== %s (%d games) ==', label, games))
    for _, d in ipairs({'easy', 'normal', 'hard'}) do
        if counts[d] > 0 then
            print(string.format('  %s  wins=%d  avgScore=%.2f', d, wins[d] or 0, scores[d] / counts[d]))
        end
    end
    print('  errors=' .. errN)
    return wins, scores, counts, errN
end

local function failRule(msg)
    io.stderr:write('RULE CHECK FAIL: ' .. msg .. '\n')
    os.exit(2)
end

local function checkSelectionRules()
    print('Selection / setup rule checks')
    if type(selectionFaceUpDiscardCount) ~= 'function'
       or type(selectionLastPlayerGetsFaceDown) ~= 'function'
       or type(selectionRandomMidDiscard) ~= 'function' then
        failRule('selection helpers missing')
    end

    local eight = {
        [1]='563dd6',[2]='dff2e7',[3]='0c6b16',[4]='af751d',
        [5]='a5b07c',[6]='805c3c',[7]='9281ca',[8]='b5cb6b',
    }
    local nine = {}
    for r,g in pairs(eight) do nine[r]=g end
    nine[9] = '5ba6d2' -- Artist

    local expect8 = {[2]=0,[3]=0,[4]=2,[5]=1,[6]=0,[7]=0,[8]=0}
    local expect9 = {[2]=0,[3]=0,[4]=3,[5]=2,[6]=1,[7]=0,[8]=0}
    for pc=2,8 do
        G.playerCount = pc
        G.gameCast = eight
        local got = selectionFaceUpDiscardCount()
        if got ~= expect8[pc] then
            failRule(string.format('8-char %dp face-up=%s expected %s', pc, tostring(got), tostring(expect8[pc])))
        end
        G.gameCast = nine
        got = selectionFaceUpDiscardCount()
        if got ~= expect9[pc] then
            failRule(string.format('9-char %dp face-up=%s expected %s', pc, tostring(got), tostring(expect9[pc])))
        end
    end

    G.playerCount = 7; G.gameCast = eight
    if not selectionLastPlayerGetsFaceDown() then failRule('7p + 8 chars should use last-player face-down rule') end
    G.gameCast = nine
    if selectionLastPlayerGetsFaceDown() then failRule('7p + 9 chars must NOT use last-player face-down rule') end
    G.playerCount = 8; G.gameCast = nine
    if not selectionLastPlayerGetsFaceDown() then failRule('8p + 9 chars should use last-player face-down rule') end
    G.playerCount = 6; G.gameCast = nine
    if selectionLastPlayerGetsFaceDown() then failRule('6p should not use last-player face-down rule') end

    -- Rank 4 may be discarded face-down; never face-up. Counts must match the tables.
    local savedAdvance = advanceSelection
    advanceSelection = function() end
    local king = 'af751d'
    local sawKingFaceDown = false
    for trial=1,80 do
        G.playerCount = 4
        G.gameCast = nine
        G.faceUpDiscards = {}
        G.faceDownDiscardGuid = nil
        G.activeCharGuids = {}
        doDiscardPhase()
        local fu = 0
        for guid,_ in pairs(G.faceUpDiscards) do
            fu = fu + 1
            if guid == king then failRule('King discarded face-up') end
        end
        if fu ~= 3 then failRule('4p + 9 chars expected 3 face-up, got '..fu) end
        if not G.faceDownDiscardGuid then failRule('missing face-down discard') end
        if G.faceDownDiscardGuid == king then sawKingFaceDown = true end
        if G.faceUpDiscards[G.faceDownDiscardGuid] then failRule('same card discarded face-up and face-down') end
        -- 9 - 3 face-up - 1 face-down = 5 to draft
        if #G.activeCharGuids ~= 5 then failRule('4p + 9 chars pool size '..#G.activeCharGuids) end
    end
    if not sawKingFaceDown then
        failRule('King never appeared as the face-down discard in 80 trials (should be allowed)')
    end

    G.playerCount = 7
    G.gameCast = nine
    G.faceUpDiscards = {}
    doDiscardPhase()
    if next(G.faceUpDiscards) ~= nil then failRule('7p + 9 chars should discard 0 face-up') end
    if #G.activeCharGuids ~= 8 then failRule('7p + 9 chars pool size '..#G.activeCharGuids) end

    G.playerCount = 8
    G.gameCast = nine
    doDiscardPhase()
    if #G.activeCharGuids ~= 8 then failRule('8p + 9 chars pool size '..#G.activeCharGuids) end
    if not G.faceDownDiscardGuid then failRule('8p must still discard 1 face-down') end

    -- p.7: 2-player games use ranks 1-8 by default. Selection still works with 8 cards.
    G.playerCount = 2
    G.gameCast = eight
    G.faceUpDiscards = {}
    doDiscardPhase()
    if next(G.faceUpDiscards) ~= nil then failRule('2p should discard 0 face-up') end
    if not G.faceDownDiscardGuid then failRule('2p must discard 1 face-down') end
    if G.gameCast[9] then failRule('2p default harness cast should stay at 8 characters') end
    if #G.activeCharGuids ~= 7 then failRule('2p + 8 chars pool size '..#G.activeCharGuids) end
    if selectionFaceUpDiscardCount() ~= 0 then failRule('2p face-up count should be 0') end

    -- 2p Rank 9 override: same 4-step procedure still deals 2 characters each.
    -- 9 cards, 1 opening face-down, then picks/discards: 8→7→6→5→4→3→2 leftovers.
    G.playerCount = 2
    G.gameCast = nine
    G.faceUpDiscards = {}
    doDiscardPhase()
    if selectionFaceUpDiscardCount() ~= 0 then failRule('2p + 9 chars face-up count should be 0') end
    if not G.faceDownDiscardGuid then failRule('2p + 9 chars must discard 1 face-down') end
    if #G.activeCharGuids ~= 8 then failRule('2p + 9 chars pool size '..#G.activeCharGuids) end
    local pool = {}
    for _,g in ipairs(G.activeCharGuids) do table.insert(pool, g) end
    local picks = {Red=0, Blue=0}
    local order = {'Red','Blue','Red','Blue'}
    for step=1,4 do
        if #pool < 1 then failRule('2p + 9 chars ran out of cards at step '..step) end
        table.remove(pool, 1) -- pick
        picks[order[step]] = picks[order[step]] + 1
        if step==2 or step==3 then
            if #pool < 1 then failRule('2p + 9 chars missing mid-round discard at step '..step) end
            table.remove(pool, 1) -- chosen face-down discard
        end
    end
    if picks.Red ~= 2 or picks.Blue ~= 2 then failRule('2p + 9 chars did not give each player 2 characters') end
    if #pool ~= 2 then failRule('2p + 9 chars should leave 2 leftovers, got '..#pool) end

    G.activeCharGuids = {'a','b','c','d','e'}
    local discarded = selectionRandomMidDiscard()
    if not discarded then failRule('3p random mid discard returned nil') end
    if #G.activeCharGuids ~= 4 then failRule('3p random mid discard should leave 4 cards') end
    for _,g in ipairs(G.activeCharGuids) do
        if g == discarded then failRule('discarded card still in pool') end
    end

    advanceSelection = savedAdvance
    print('  selection rule checks: pass')
end

local function assertTrue(cond, msg)
    if not cond then
        io.stderr:write('RULE CHECK FAILED: ' .. msg .. '\n')
        os.exit(1)
    end
end

local function runMagistrateRuleChecks()
    print('Magistrate rule checks')
    G.frameworkMode = false
    G.necropolisMode = false
    assertTrue(magistrateBuildWasPaid(3, false) == true, 'paid gold build is confiscable')
    assertTrue(magistrateBuildWasPaid(0, true) == true, 'Thieves Den card payment is confiscable')
    G.frameworkMode = true
    assertTrue(magistrateBuildWasPaid(0, false) == false, 'Framework build is not paid')
    G.frameworkMode = false
    G.necropolisMode = true
    assertTrue(magistrateBuildWasPaid(0, false) == false, 'unpaid Necropolis is not paid')
    G.necropolisMode = false
    assertTrue(magistratePrintedValue("Thieves' Den", 4) == 6, 'Thieves Den scores printed 6')
    assertTrue(magistratePrintedValue('Castle', 4) == 4, 'printed Castle value')

    G.cityNames = { Blue = { Castle = true } }
    assertTrue(magistrateHasIdentical('Blue', 'Castle') == true, 'duplicate blocks confiscation')
    assertTrue(magistrateHasIdentical('Blue', 'Manor') == false, 'different name can be confiscated')

    -- Optional confiscation: pass leaves the district with the builder and refunds nothing extra.
    G.phase = 'TURN'
    G.currentColor = 'Red'
    G.currentChar = 'dff2e7'
    G.players = { 'Red', 'Blue' }
    G.gold = { Red = 4, Blue = 2 }
    G.citySize = { Red = 0, Blue = 0 }
    G.cityScore = { Red = 0, Blue = 0 }
    G.cityTypes = { Red = {}, Blue = {} }
    G.cityCosts = { Red = {}, Blue = {} }
    G.cityNames = { Red = {}, Blue = {} }
    G.buildTypes = { Red = {}, Blue = {} }
    G.uniqueBuilt = { Red = {}, Blue = {} }
    G.taxInCast = false
    G.magistrateColor = 'Blue'
    G.warrantedChar = 'dff2e7'
    G.warrantBuilds = { Red = true }
    G.magistratePending = {
        color = 'Red', magistrateColor = 'Blue', cost = 3, dtype = 'noble',
        distName = 'Manor', scoreValue = 3, isFree = false,
        buildCountBeforeAttempt = 0, thievesPaid = false,
        districtData = { color = 'Red', cost = 3, districtType = 'noble', districtName = 'Manor' },
    }
    magistrateResolveConfiscation(false)
    assertTrue(G.magistratePending == nil, 'pass clears pending confiscation')
    assertTrue((G.citySize.Red or 0) == 1, 'pass keeps district in builder city')
    assertTrue((G.citySize.Blue or 0) == 0, 'pass does not add district to Magistrate')
    assertTrue((G.gold.Red or 0) == 4, 'pass does not refund gold already paid')

    -- Confiscation refunds gold paid and scores printed face value for the Magistrate.
    G.gold = { Red = 1, Blue = 2 }
    G.citySize = { Red = 0, Blue = 0 }
    G.cityScore = { Red = 0, Blue = 0 }
    G.cityTypes = { Red = {}, Blue = {} }
    G.cityCosts = { Red = {}, Blue = {} }
    G.cityNames = { Red = {}, Blue = {} }
    G.buildTypes = { Red = {}, Blue = {} }
    G.uniqueBuilt = { Red = {}, Blue = {} }
    G.magistratePending = {
        color = 'Red', magistrateColor = 'Blue', cost = 2, dtype = 'unique',
        distName = "Thieves' Den", scoreValue = 5, isFree = false,
        buildCountBeforeAttempt = 0, thievesPaid = true,
        districtData = { color = 'Red', cost = 2, districtType = 'unique', districtName = "Thieves' Den" },
    }
    magistrateResolveConfiscation(true)
    assertTrue((G.gold.Red or 0) == 3, 'confiscation refunds gold spent, not cards')
    assertTrue((G.citySize.Red or 0) == 0, 'confiscated district never enters builder city')
    assertTrue((G.citySize.Blue or 0) == 1, 'Magistrate receives confiscated district')
    assertTrue((G.cityScore.Blue or 0) == 6, 'Magistrate scores printed face value')
    assertTrue(G.cityTypes.Blue.unique == true, 'Magistrate cityTypes updated')
    assertTrue(G.cityCosts.Blue[1] == 6, 'Magistrate cityCosts uses face value')
    print('  Magistrate rule checks passed')
end

local games = tonumber(arg[1]) or 80
print('Citadels bot harness')
print('Loaded Global.lua; BOT profiles: easy/normal/hard')
checkSelectionRules()
runMagistrateRuleChecks()

-- Homogeneous tables
runMatchup('all Easy', {'easy','easy','easy','easy'}, games)
runMatchup('all Normal', {'normal','normal','normal','normal'}, games)
runMatchup('all Hard', {'hard','hard','hard','hard'}, games)

-- Mixed: 2 Hard vs 2 Easy
local wins, _, _, errN = runMatchup('2 Hard vs 2 Easy', {'hard','hard','easy','easy'}, games)
local hardWins = wins.hard or 0
local easyWins = wins.easy or 0
print(string.format('Hard win share vs Easy: %.1f%% (%d hard / %d easy)',
    100 * hardWins / math.max(1, hardWins + easyWins), hardWins, easyWins))
if hardWins <= easyWins then
    io.stderr:write('WARNING: Hard did not beat Easy in mixed games\n')
end
if hardWins == games then
    io.stderr:write('WARNING: Hard won 100% of mixed games\n')
end
if errN > 0 then os.exit(2) end
print('Harness finished.')
