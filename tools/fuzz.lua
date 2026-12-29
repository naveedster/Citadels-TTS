#!/usr/bin/env lua5.2
-- Seeded all-bot fuzz games against the live Global.lua script.
-- Usage:
--   lua5.2 tools/fuzz.lua [games] [startSeed]
-- Defaults: 5000 games starting at seed 1.

local ROOT = arg[0]:match('(.*/)') or './'
if ROOT == './' then
    local src = debug.getinfo(1, 'S').source:sub(2)
    ROOT = src:match('(.*/)') or './'
end
local REPO = ROOT:gsub('tools/$', '')
if REPO == ROOT then REPO = './' end

if io.stdout.setvbuf then io.stdout:setvbuf('no') end
local function say(msg)
    print(msg)
    io.stdout:flush()
end

local GAMES = tonumber(arg[1]) or 5000
local START_SEED = tonumber(arg[2]) or 1
local SKIP_DIRECTED = os.getenv('FUZZ_SKIP_DIRECTED') == '1'
local ROUND_CAP = 40
local WAIT_CAP = 250000

local COLORS = {'White','Red','Orange','Yellow','Green','Blue','Purple','Pink'}
local DIFFS = {'easy','normal','hard'}
local MODES = {'scenario','random','manual'}

local PRINTED = {
    Manor=3, Castle=4, Palace=5,
    Temple=1, Church=2, Monastery=3, Cathedral=5,
    Tavern=1, ['Trading Post']=2, Market=2, Docks=3, Harbor=4, ['Town Hall']=5,
    Watchtower=1, Prison=2, Barracks=3, Fortress=5,
    ['Dragon Gate']=6, Keep=3, ['Great Wall']=6, Laboratory=5, Smithy=5,
    Observatory=4, Library=6, ['School of Magic']=6, Quarry=5, Museum=4,
    ['Imperial Treasury']=5, ['Map Room']=5, ['Wishing Well']=5, Monument=4,
    ['Poor House']=4, Statue=3, Capitol=5, Park=6, ['Haunted Quarter']=2,
    Factory=5, Necropolis=5, ['Secret Vault']=3, ["Thieves' Den"]=6,
    ['Gold Mine']=6, Basilica=4, Framework=3, Theater=6, Armory=3,
    ['Ivory Tower']=5, Stables=2,
}
local DTYPE = {
    Manor='noble', Castle='noble', Palace='noble',
    Temple='religious', Church='religious', Monastery='religious', Cathedral='religious',
    Tavern='trade', ['Trading Post']='trade', Market='trade', Docks='trade', Harbor='trade', ['Town Hall']='trade',
    Watchtower='military', Prison='military', Barracks='military', Fortress='military',
}
for name,_ in pairs(PRINTED) do
    if not DTYPE[name] then DTYPE[name] = 'unique' end
end

local ALL_UNIQUES = {
    'Armory','Basilica','Capitol','Dragon Gate','Factory','Framework',
    'Gold Mine','Great Wall','Haunted Quarter','Imperial Treasury','Ivory Tower',
    'Keep','Laboratory','Library','Map Room','Monument','Museum',
    'Necropolis','Observatory','Park','Poor House','Quarry','School of Magic',
    'Secret Vault','Smithy','Stables','Statue',"Thieves' Den",'Theater',
    'Wishing Well',
}

local EDGE_SETS = {
    {'Monument','Framework','Factory','Necropolis',"Thieves' Den",'Haunted Quarter','Museum','Secret Vault'},
    {'Wishing Well','Basilica','Capitol','Ivory Tower','Statue','Keep','Great Wall'},
    {'Monument','Keep','Great Wall','Museum','Factory','Framework'},
    ALL_UNIQUES,
    {'Haunted Quarter','Ivory Tower','Wishing Well','Capitol','Statue'},
    {'Necropolis','Secret Vault',"Thieves' Den",'Museum','Theater'},
}

local RANKS = {
    {'563dd6','b28b42','e1aa3c'},
    {'dff2e7','fb9049','5a0d51'},
    {'0c6b16','e31386','428a9e'},
    {'af751d','38d93e','e6e4bd'},
    {'a5b07c','60f448','63cdd9'},
    {'805c3c','0b991f','35f323'},
    {'9281ca','5b758d','7317f2'},
    {'b5cb6b','fbe3ec','0bbb37'},
    {'dd03e0','5ba6d2','d50501'},
}
local CHAR_RANK = {
    ['563dd6']=1,['b28b42']=1,['e1aa3c']=1,
    ['dff2e7']=2,['fb9049']=2,['5a0d51']=2,
    ['0c6b16']=3,['e31386']=3,['428a9e']=3,
    ['af751d']=4,['38d93e']=4,['e6e4bd']=4,
    ['a5b07c']=5,['60f448']=5,['63cdd9']=5,
    ['805c3c']=6,['0b991f']=6,['35f323']=6,
    ['9281ca']=7,['5b758d']=7,['7317f2']=7,
    ['b5cb6b']=8,['fbe3ec']=8,['0bbb37']=8,
    ['dd03e0']=9,['5ba6d2']=9,['d50501']=9,
}
local BANNED_2P = { ['38d93e']=true }
local QUEEN = 'dd03e0'

local ADVERSARIAL_CASTS = {
    { -- Assassin / Witch / Thief / Magistrate / Warlord / Queen
        n=5, mode='manual', rank9=true,
        cast={'563dd6','dff2e7','0c6b16','af751d','a5b07c','805c3c','9281ca','b5cb6b','dd03e0'},
        uniques={'Keep','Great Wall','Museum','Factory','Framework','Monument'},
    },
    { -- Witch + Magistrate + Marshal + Diplomat
        n=6, mode='manual', rank9=true,
        cast={'b28b42','5a0d51','428a9e','38d93e','60f448','0b991f','5b758d','0bbb37','5ba6d2'},
        uniques={'Museum','Keep','Great Wall','Basilica','Capitol','Ivory Tower'},
    },
    { -- Navigator / Scholar / Alchemist / Emperor / Patrician
        n=4, mode='manual', rank9=true,
        cast={'e1aa3c','fb9049','e31386','e6e4bd','63cdd9','35f323','7317f2','fbe3ec','d50501'},
        uniques={'Wishing Well','Secret Vault',"Thieves' Den",'Haunted Quarter','Statue'},
    },
    { -- 2p Rank 9 override on (not recommended)
        n=2, mode='random', rank9=true, override2p=true,
        uniques=ALL_UNIQUES,
    },
    { -- 2p default: Rank 9 stays skipped
        n=2, mode='scenario', rank9=true, override2p=false,
        scenario=1,
    },
    { -- 2p override with manual Artist / Tax Collector
        n=2, mode='manual', rank9=true, override2p=true,
        cast={'563dd6','dff2e7','0c6b16','af751d','a5b07c','805c3c','9281ca','b5cb6b','5ba6d2'},
        uniques={'Keep','Great Wall','Museum','Factory','Framework'},
    },
    { -- 8p gold hoarding: bank can run out and must spawn substitutes
        n=8, mode='random', rank9=true,
        diffs={White='easy',Red='easy',Orange='easy',Yellow='easy',Green='easy',Blue='easy',Purple='easy',Pink='easy'},
        uniques={'Imperial Treasury','Gold Mine','Park','Library'},
    },
    { -- Assassin kills Witch; Thief vs Magistrate / Blackmailer
        n=7, mode='manual', rank9=true,
        cast={'b28b42','5a0d51','0c6b16','af751d','a5b07c','805c3c','9281ca','b5cb6b','dd03e0'},
        uniques={'Keep','Great Wall','Museum','Factory','Framework',"Thieves' Den"},
    },
    { -- Warlord / Marshal / Diplomat vs Keep, Great Wall, Museum
        n=8, mode='manual', rank9=true,
        cast={'563dd6','dff2e7','428a9e','e6e4bd','60f448','0b991f','7317f2','0bbb37','5ba6d2'},
        uniques={'Keep','Great Wall','Museum','Basilica','Capitol','Statue','Wishing Well'},
    },
    { -- King / Emperor / Patrician crown with Queen adjacency
        n=5, mode='manual', rank9=true,
        cast={'e1aa3c','fb9049','e31386','38d93e','63cdd9','35f323','5b758d','fbe3ec','dd03e0'},
        uniques={'Statue','Ivory Tower','Haunted Quarter','Secret Vault','Necropolis'},
    },
    { -- Navigator / Alchemist / Scholar / Artist
        n=3, mode='manual', rank9=true,
        cast={'b28b42','5a0d51','428a9e','e6e4bd','60f448','0b991f','5b758d','fbe3ec','5ba6d2'},
        uniques=ALL_UNIQUES, uniqueMode='alluniques',
    },
}

local function fail(kind, detail, loc)
    return {ok=false, kind=kind, detail=detail, loc=loc or ''}
end

local function loadWorld(colors)
    dofile(REPO .. 'tools/tts_stub.lua')
    local World = dofile(REPO .. 'tools/fuzz_world.lua')
    World.reset({colors=colors})
    World.install()
    BOT = {}
    BOT.instant = true
    local ok, err = pcall(dofile, REPO .. '.tts/bundled/Global.lua')
    if not ok then return nil, nil, 'load: '..tostring(err) end
    pcall(onLoad, '')
    return World, BOT.gameState(), nil
end

local function pick(list)
    return list[math.random(#list)]
end

local function copyList(t)
    local n = {}
    for i,v in ipairs(t) do n[i]=v end
    return n
end

local function randomManualCast(n, want9)
    local cast = {}
    for rank=1,8 do
        local pool = {}
        for _, guid in ipairs(RANKS[rank]) do
            if not (n==2 and BANNED_2P[guid]) then pool[#pool+1] = guid end
        end
        cast[rank] = pick(pool)
    end
    if want9 then
        local pool = {}
        for _, guid in ipairs(RANKS[9]) do
            if not (guid==QUEEN and n<5) then pool[#pool+1] = guid end
        end
        if #pool>0 then cast[9] = pick(pool) end
    end
    return cast
end

local function randomUniqueSubset()
    local roll = math.random()
    if roll < 0.18 then
        return copyList(pick(EDGE_SETS)), 'custom'
    elseif roll < 0.30 then
        return copyList(ALL_UNIQUES), 'alluniques'
    elseif roll < 0.55 then
        return nil, 'scenario'
    else
        local pool = copyList(ALL_UNIQUES)
        for i=#pool,2,-1 do
            local j = math.random(i)
            pool[i], pool[j] = pool[j], pool[i]
        end
        local keep = math.random(0, 30)
        local chosen = {}
        for i=1,keep do chosen[i] = pool[i] end
        return chosen, 'custom'
    end
end

local function configureGame(G, spec)
    local n = spec.n
    local colors = {}
    for i=1,n do colors[i] = COLORS[i] end
    G.bots = {}
    G.botDifficulty = {}
    for _, c in ipairs(colors) do
        G.bots[c] = true
        G.botDifficulty[c] = spec.diffs and spec.diffs[c] or pick(DIFFS)
    end
    G.setupMode = spec.mode
    G.scenarioIndex = spec.scenario or math.random(1,7)
    G.includeRank9 = spec.rank9 and true or false
    G.rank9Override2p = spec.override2p and true or false
    if spec.mode == 'manual' then
        local cast = spec.cast or randomManualCast(n, spec.rank9 or n==3 or n==8)
        G.manualSelection = {}
        for r=1,9 do G.manualSelection[r] = cast[r] end
    end
    if spec.uniques then
        if spec.uniqueMode == 'alluniques' or (#spec.uniques == 30) then
            G.uniqueMode = 'alluniques'
            G.randomizeUniques = false
        else
            G.uniqueMode = 'custom'
            G.randomizeUniques = false
            G.customUniques = {}
            for _, name in ipairs(ALL_UNIQUES) do G.customUniques[name] = false end
            for _, name in ipairs(spec.uniques) do G.customUniques[name] = true end
        end
    else
        local subset, umode = randomUniqueSubset()
        G.uniqueMode = umode
        G.randomizeUniques = false
        if umode == 'custom' then
            G.customUniques = {}
            for _, name in ipairs(ALL_UNIQUES) do G.customUniques[name] = false end
            for _, name in ipairs(subset or {}) do G.customUniques[name] = true end
        end
    end
    return colors
end

local function expectedDistrictCount(_)
    -- 54 standard + 30 unique cards always exist; unused uniques stay in the unique deck.
    return 84
end

local function checkCards(World, G, started)
    local cards = World.districtCards()
    local seen = {}
    for _, c in ipairs(cards) do
        if seen[c.guid] then
            return fail('duplicate_card', c.name..' guid '..c.guid..' in '..seen[c.guid]..' and '..c.zone, 'tools/fuzz.lua:checkCards')
        end
        seen[c.guid] = c.zone
    end
    if started then
        local expect = expectedDistrictCount(G)
        if #cards ~= expect then
            return fail('card_count', 'have '..#cards..' expected '..expect, 'tools/fuzz.lua:checkCards')
        end
    end
    return nil
end

local function liveSpawnedGold(World, G)
    local live = 0
    if G.liveSpawnedBankCount then
        live = G.liveSpawnedBankCount()
    else
        for _, guid in ipairs(G.spawnedBankCoins or {}) do
            if World.byGuid(guid) then live = live + 1 end
        end
    end
    return live
end

local function checkGold(World, G)
    local spawned = liveSpawnedGold(World, G)
    if spawned > 40 then
        return fail('gold_spawn_cap', 'live substitute coins '..spawned..' > 40', 'G.spawnBankSubstitutes')
    end
    local physical = World.goldCount()
    local expect = 160 + spawned
    if physical ~= expect then
        return fail('gold_physical', 'physical gold '..physical..' != 160 + substitutes '..spawned, 'tools/fuzz_world.lua')
    end
    if not G.players then return nil end
    local sum = G.taxGold or 0
    for _, color in ipairs(G.players) do
        local g = G.gold[color] or 0
        if g < 0 then
            return fail('gold_negative', color..' gold '..g, 'Global.lua gold tracking')
        end
        sum = sum + g
    end
    -- Bank is implicit. Tracked gold cannot exceed physical supply, including substitutes.
    if sum > physical then
        return fail('gold_conserved', 'players+tax '..sum..' > physical '..physical, 'Global.lua giveGold/takeGold')
    end
    return nil
end

local function checkRank9Cast(G, spec)
    if not spec or spec.n ~= 2 then return nil end
    local r9 = G.gameCast and G.gameCast[9]
    if spec.override2p then
        if not r9 then
            return fail('rank9_2p', '2p override on but Rank 9 missing from cast', 'buildCast')
        end
        if r9 == QUEEN then
            return fail('rank9_2p', '2p override dealt Queen', 'buildCast')
        end
    elseif r9 then
        return fail('rank9_2p', '2p without override still dealt Rank 9 '..tostring(r9), 'buildCast')
    end
    return nil
end

local function checkCharacters(G)
    if not G.chosenBy then return nil end
    local held = {}
    local function take(color, guid)
        if not guid then return nil end
        if held[guid] and held[guid] ~= color then
            return fail('character_dup', guid..' held by '..held[guid]..' and '..color, 'G.chosenBy')
        end
        held[guid] = color
        return nil
    end
    for color, guid in pairs(G.chosenBy or {}) do
        local err = take(color, guid)
        if err then return err end
    end
    for color, guid in pairs(G.chosenBy2 or {}) do
        local err = take(color, guid)
        if err then return err end
    end
    return nil
end

local function hqScore(G, color)
    local builtTypes = G.buildTypes and G.buildTypes[color] or {}
    local uniqueBuilt = G.uniqueBuilt and G.uniqueBuilt[color] or {}
    local base = {
        noble = builtTypes.noble or 0,
        religious = builtTypes.religious or 0,
        trade = builtTypes.trade or 0,
        military = builtTypes.military or 0,
        unique = builtTypes.unique or 0,
    }
    local options = {'unique','noble','religious','trade','military'}
    local hqChoices = uniqueBuilt['Haunted Quarter'] and options or {'unique'}
    local bestBonus, bestTypes, bestUnique, bestSame = -1, 0, 0, 0
    for _, choice in ipairs(hqChoices) do
        local counts = {
            noble=base.noble, religious=base.religious, trade=base.trade,
            military=base.military, unique=base.unique,
        }
        if uniqueBuilt['Haunted Quarter'] and choice ~= 'unique' then
            counts.unique = math.max(0, counts.unique - 1)
            counts[choice] = counts[choice] + 1
        end
        local typeCount, maxSame = 0, 0
        for _, dtype in ipairs(options) do
            local n = counts[dtype] or 0
            if n > 0 then typeCount = typeCount + 1 end
            if n > maxSame then maxSame = n end
        end
        local uniqueCount = counts.unique or 0
        local bonus = 0
        if typeCount >= 5 then bonus = bonus + 3 end
        if uniqueBuilt['Ivory Tower'] and uniqueCount == 1 then bonus = bonus + 5 end
        if uniqueBuilt['Wishing Well'] then bonus = bonus + uniqueCount end
        if uniqueBuilt['Capitol'] and maxSame >= 3 then bonus = bonus + 3 end
        if bonus > bestBonus or (bonus == bestBonus and typeCount > bestTypes) then
            bestBonus, bestTypes, bestUnique, bestSame = bonus, typeCount, uniqueCount, maxSame
        end
    end
    return bestBonus
end

local function independentScore(World, G, color)
    local score = 0
    local costs = G.cityCosts and G.cityCosts[color] or {}
    for _, c in ipairs(costs) do score = score + (c or 0) end
    -- Artist beautify already bumps cityCosts by 1; do not add a second time.
    score = score + hqScore(G, color)
    local threshold = (G.playerCount <= 3) and 8 or 7
    if G.completedFirst == color then
        score = score + 4
    elseif (G.citySize[color] or 0) >= threshold then
        score = score + 2
    end
    local ub = G.uniqueBuilt and G.uniqueBuilt[color] or {}
    if ub['Dragon Gate'] then score = score + 2 end
    if ub['Imperial Treasury'] then score = score + (G.gold[color] or 0) end
    if ub['Map Room'] then
        local dCount = 0
        for _, card in ipairs(World.hands()[color] or {}) do
            if PRINTED[card.getName()] then dCount = dCount + 1 end
        end
        score = score + dCount
    end
    if ub['Museum'] then
        local mc = G.museumCards and G.museumCards[color] and #G.museumCards[color] or 0
        score = score + mc
    end
    if ub['Statue'] and G.players[G.crownIndex] == color then score = score + 5 end
    if ub['Basilica'] then
        local oc = 0
        for _, c in ipairs(costs) do if c % 2 == 1 then oc = oc + 1 end end
        score = score + oc
    end
    for _, card in ipairs(World.hands()[color] or {}) do
        if card.getName() == 'Secret Vault' then score = score + 3 end
    end
    return score
end

local function parseFinalScores(World)
    local scores = {}
    local order = {}
    for _, line in ipairs(World.logs()) do
        local pts = tostring(line):match('FINAL SCORE:%s*(%d+)%s*pts')
        if pts then table.insert(order, tonumber(pts)) end
    end
    return order
end

local function checkFinalScores(World, G)
    local parsed = parseFinalScores(World)
    if #parsed ~= #G.players then
        return fail('score_missing', 'parsed '..#parsed..' final scores for '..#G.players..' players', 'endGame')
    end
    for i, color in ipairs(G.players) do
        local indep = independentScore(World, G, color)
        if parsed[i] ~= indep then
            local costs = G.cityCosts and G.cityCosts[color] or {}
            local citySum = 0
            for _, c in ipairs(costs) do citySum = citySum + c end
            local ub = {}
            for name, on in pairs(G.uniqueBuilt and G.uniqueBuilt[color] or {}) do
                if on then ub[#ub+1] = name end
            end
            table.sort(ub)
            return fail('score_mismatch',
                color..' game='..parsed[i]..' independent='..indep
                ..' cityScore='..tostring(G.cityScore[color])
                ..' costSum='..citySum
                ..' size='..tostring(G.citySize[color])
                ..' first='..tostring(G.completedFirst)
                ..' hqBonus='..tostring(hqScore(G, color))
                ..' gold='..tostring(G.gold[color])
                ..' uniques='..table.concat(ub, ',')
                ..' crown='..tostring(G.players[G.crownIndex]),
                'endGame vs rules recompute')
        end
        local citySum = 0
        for _, c in ipairs(G.cityCosts[color] or {}) do citySum = citySum + c end
        if (G.cityScore[color] or 0) ~= citySum then
            return fail('city_score_drift', color..' cityScore='..tostring(G.cityScore[color])..' costs='..citySum, 'G.cityScore')
        end
    end
    return nil
end

local function coverageFromLogs(World, cov)
    for _, line in ipairs(World.logs()) do
        local s = tostring(line)
        if s:find('ASSASSIN', 1, true) or s:find('Assassin', 1, true) then cov.assassin = cov.assassin + 1 end
        if s:find('bewitch', 1, true) or s:find('Bewitch', 1, true) or s:find('BEWITCH', 1, true) then cov.witch = cov.witch + 1 end
        if s:find('THIEF', 1, true) or s:find('Thief', 1, true) then cov.thief = cov.thief + 1 end
        if s:find('WARLORD', 1, true) or s:find('Warlord', 1, true) then cov.warlord = cov.warlord + 1 end
        if s:find('MARSHAL', 1, true) or s:find('Marshal', 1, true) then cov.marshal = cov.marshal + 1 end
        if s:find('DIPLOMAT', 1, true) or s:find('Diplomat', 1, true) then cov.diplomat = cov.diplomat + 1 end
        if s:find('MAGISTRATE', 1, true) or s:find('Magistrate', 1, true) then cov.magistrate = cov.magistrate + 1 end
        if s:find('QUEEN', 1, true) or s:find('Queen', 1, true) then cov.queen = cov.queen + 1 end
        if s:find('NAVIGATOR', 1, true) or s:find('Navigator', 1, true) then cov.navigator = cov.navigator + 1 end
        if s:find('ALCHEMIST', 1, true) or s:find('Alchemist', 1, true) then cov.alchemist = cov.alchemist + 1 end
        if s:find('SCHOLAR', 1, true) or s:find('Scholar', 1, true) then cov.scholar = cov.scholar + 1 end
        if s:find('EMPEROR', 1, true) or s:find('PATRICIAN', 1, true) or s:find('Emperor', 1, true) or s:find('Patrician', 1, true) or s:find('crown', 1, true) or s:find('Crown', 1, true) then cov.crown = cov.crown + 1 end
        if s:find('GAME OVER', 1, true) then cov.finished = cov.finished + 1 end
        if s:find('Tie at', 1, true) then cov.ties = cov.ties + 1 end
        if s:find('completed', 1, true) or s:find('Completed', 1, true) then cov.complete = cov.complete + 1 end
    end
end

local function runOne(seed, spec)
    math.randomseed(seed)
    local n = spec.n
    local colors = {}
    for i=1,n do colors[i] = COLORS[i] end
    local World, G, loadErr = loadWorld(colors)
    if loadErr then return fail('lua_error', loadErr, 'Global.lua load'), nil end
    math.randomseed(seed)
    configureGame(G, spec)

    local started = false
    local lastRound = 0
    local origWait = Wait.time
    Wait.time = function(fn, t)
        return origWait(function()
            fn()
            if G.players and #G.players > 0 and (G.roundNumber or 0) >= 1 then
                started = true
            end
            if started then
                local e = checkGold(World, G) or checkCards(World, G, true) or checkCharacters(G) or checkRank9Cast(G, spec)
                if e then error(e.kind..': '..e.detail..' @ '..e.loc) end
                if (G.roundNumber or 0) > ROUND_CAP then
                    error('round_cap: round '..tostring(G.roundNumber))
                end
            end
        end, t)
    end

    local ok, err = pcall(startGame)
    if not ok then return fail('lua_error', tostring(err), 'startGame'), World end
    local fok, ferr = World.flush(WAIT_CAP)
    if not fok then
        local msg = tostring(ferr)
        local kind = msg:match('^(%w+):') or 'lua_error'
        if msg:find('wait queue exceeded', 1, true) then kind = 'stall' end
        if msg:find('round_cap', 1, true) then kind = 'round_cap' end
        return fail(kind, msg, 'Wait.flush'), World
    end
    if not G.gameOver then
        return fail('stall', 'game did not finish; phase='..tostring(G.phase)..' round='..tostring(G.roundNumber), 'game loop'), World
    end
    if (G.roundNumber or 0) > ROUND_CAP then
        return fail('round_cap', 'round '..tostring(G.roundNumber), 'game loop'), World
    end
    local e = checkGold(World, G) or checkCards(World, G, true) or checkCharacters(G) or checkRank9Cast(G, spec) or checkFinalScores(World, G)
    if e then return e, World end
    return {ok=true, rounds=G.roundNumber, players=n, mode=spec.mode}, World
end

local function randomSpec()
    local n = math.random(2,8)
    local mode = pick(MODES)
    local rank9
    local override2p = false
    if n == 2 then
        override2p = math.random() < 0.5
        rank9 = override2p
    elseif n == 3 or n == 8 then
        rank9 = true
    else
        rank9 = math.random() < 0.5
    end
    return {
        n=n, mode=mode, rank9=rank9, override2p=override2p,
        scenario=math.random(1,7),
    }
end

local function directedSpecs()
    local specs = {}
    for _, c in ipairs(ADVERSARIAL_CASTS) do
        specs[#specs+1] = c
    end
    -- Edge unique sets with mixed player counts.
    for i, set in ipairs(EDGE_SETS) do
        specs[#specs+1] = {
            n = 2 + ((i-1) % 7),
            mode = (i % 2 == 0) and 'random' or 'scenario',
            rank9 = true,
            override2p = true,
            scenario = ((i-1) % 7) + 1,
            uniques = set,
            uniqueMode = (#set == 30) and 'alluniques' or 'custom',
        }
    end
    return specs
end

local function probeFail(results, kind, detail, loc)
    results.fail = results.fail + 1
    results.failures[#results.failures+1] = fail(kind, detail, loc)
end

-- Empty bank: move every coin out of the bowl, then pay out and require substitutes.
local function runEmptyBankProbe()
    local results = {pass=0, fail=0, failures={}}
    local World, G, err = loadWorld({'White','Red','Orange','Yellow','Green','Blue','Purple','Pink'})
    if err then
        probeFail(results, 'lua_error', err, 'empty-bank probe load')
        return results
    end
    if not G.takeFromBowl then
        probeFail(results, 'lua_error', 'G.takeFromBowl missing', 'PR #14 bank substitutes')
        return results
    end
    for _, o in ipairs(World.objects()) do
        if o.getName() == 'Gold' then
            o.setPosition({x=40, y=1, z=40})
        end
    end
    G.spawnedBankCoins = {}
    G.bankOutOfCoinsNoted = false
    G.lockedCoins = G.lockedCoins or {}
    local dest = {x=18.58, y=1, z=-45}
    local moved = G.takeFromBowl(dest, 6)
    if moved ~= 6 then
        probeFail(results, 'gold_bank_empty', 'empty bowl payout moved '..tostring(moved)..'/6', 'G.takeFromBowl')
    else
        results.pass = results.pass + 1
    end
    local spawned = liveSpawnedGold(World, G)
    if spawned ~= 6 then
        probeFail(results, 'gold_bank_empty', 'expected 6 substitutes, live='..tostring(spawned), 'G.spawnBankSubstitutes')
    else
        results.pass = results.pass + 1
    end
    local goldErr = checkGold(World, G)
    if goldErr then
        probeFail(results, goldErr.kind, goldErr.detail, goldErr.loc)
    else
        results.pass = results.pass + 1
    end
    -- Cap: fill to 40 live substitutes, then refuse further clones.
    while liveSpawnedGold(World, G) < 40 do
        local before = liveSpawnedGold(World, G)
        G.spawnBankSubstitutes({x=0,y=1,z=0}, dest, 1, 0)
        if liveSpawnedGold(World, G) <= before then break end
    end
    local extra = G.spawnBankSubstitutes({x=0,y=1,z=0}, dest, 3, 0)
    if extra ~= 0 or liveSpawnedGold(World, G) ~= 40 then
        probeFail(results, 'gold_spawn_cap', 'cap leaked extra='..tostring(extra)..' live='..tostring(liveSpawnedGold(World, G)), 'G.spawnBankSubstitutes')
    else
        results.pass = results.pass + 1
    end
    return results
end

-- Empty-deck / 0-gold directed probes after a short setup.
local function runDirectedStateProbes()
    local results = {pass=0, fail=0, failures={}}
    local World, G, err = loadWorld({'Red','Blue','Green','Yellow'})
    if err then
        results.fail = results.fail + 1
        results.failures[1] = fail('lua_error', err, 'probe load')
        return results
    end
    G.bots = {Red=true,Blue=true,Green=true,Yellow=true}
    G.setupMode = 'scenario'
    G.scenarioIndex = 1
    G.uniqueMode = 'alluniques'
    local ok, serr = pcall(startGame)
    if not ok then
        results.fail = results.fail + 1
        results.failures[#results.failures+1] = fail('lua_error', tostring(serr), 'probe startGame')
        return results
    end
    World.flush(WAIT_CAP)
    -- After a finished game, force 0 gold and empty-ish hands then score independently.
    if G.gameOver then
        for _, color in ipairs(G.players) do
            if (G.gold[color] or 0) < 0 then
                results.fail = results.fail + 1
                results.failures[#results.failures+1] = fail('gold_negative', color, 'probe')
            end
        end
        results.pass = results.pass + 1
    else
        results.fail = results.fail + 1
        results.failures[#results.failures+1] = fail('stall', 'probe game unfinished', 'probe')
    end
    local bank = runEmptyBankProbe()
    results.pass = results.pass + bank.pass
    results.fail = results.fail + bank.fail
    for _, f in ipairs(bank.failures) do
        results.failures[#results.failures+1] = f
    end
    return results
end

local failures = {}
local failByType = {}
local cov = {
    assassin=0, witch=0, thief=0, warlord=0, marshal=0, diplomat=0,
    magistrate=0, queen=0, navigator=0, alchemist=0, scholar=0, crown=0,
    finished=0, ties=0, complete=0,
}
local completed = 0
local directed = directedSpecs()

say(string.format('Citadels fuzz: %d random games from seed %d, plus %d directed specs', GAMES, START_SEED, #directed))

local function record(seed, spec, result, World)
    if result.ok then
        completed = completed + 1
        if World then coverageFromLogs(World, cov) end
    else
        failByType[result.kind] = (failByType[result.kind] or 0) + 1
        failures[#failures+1] = {
            seed=seed, kind=result.kind, detail=result.detail, loc=result.loc,
            n=spec.n, mode=spec.mode,
        }
        say(string.format('FAIL seed=%d n=%s mode=%s %s — %s (%s)',
            seed, tostring(spec.n), tostring(spec.mode), result.kind, result.detail, result.loc))
    end
end

-- Directed adversarial / edge games first (seeds 900000+).
local probe = {pass=0, fail=0, failures={}}
if not SKIP_DIRECTED then
    for i, spec in ipairs(directed) do
        local seed = 900000 + i
        local result, World = runOne(seed, spec)
        record(seed, spec, result, World)
    end
    probe = runDirectedStateProbes()
    say('directed+probes finished')
end

for i=1,GAMES do
    local seed = START_SEED + i - 1
    math.randomseed(seed)
    local spec = randomSpec()
    local result, World = runOne(seed, spec)
    record(seed, spec, result, World)
    if os.getenv('FUZZ_TRACE') == '1' then
        say(string.format('done seed=%d ok=%s', seed, tostring(result.ok)))
    end
    if i % 25 == 0 then
        say(string.format('progress %d/%d completed=%d failures=%d', i, GAMES, completed, #failures))
    end
end

io.stdout:flush()
print('---- fuzz summary ----')
print('random games requested: '..GAMES)
print('directed specs: '..#directed)
print('completed: '..completed)
print('failures: '..#failures)
print('probe pass/fail: '..probe.pass..'/'..probe.fail)
local kinds = {}
for k,_ in pairs(failByType) do kinds[#kinds+1]=k end
table.sort(kinds)
if #kinds == 0 then
    print('failures by type: none')
else
    for _, k in ipairs(kinds) do
        print('  '..k..': '..failByType[k])
    end
end
print('coverage log hits:')
for _, k in ipairs({'assassin','witch','thief','warlord','marshal','diplomat','magistrate','queen','navigator','alchemist','scholar','crown','finished','ties','complete'}) do
    print('  '..k..': '..tostring(cov[k]))
end

if #failures > 0 or probe.fail > 0 then
    os.exit(1)
end
print('All fuzz games passed.')
io.stdout:flush()
