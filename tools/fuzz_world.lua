-- Headless TTS world for Citadels fuzz games.
-- Provides objects, decks, bags, hands, gold, and a synchronous Wait queue.

local World = {}

local objects = {}
local byGuid = {}
local hands = {}
local waitQueue = {}
local waitSeq = 0
local now = 0
local guidCounter = 0
local seated = {}
local logs = {}
local errors = {}

local COLORS = {'White','Red','Orange','Yellow','Green','Blue','Purple','Pink'}
local HAND_POS = {
    White  = {x= 18.58, y=2.75, z=-41.07},
    Red    = {x=-16.68, y=2.75, z=-40.89},
    Orange = {x=-58.05, y=2.75, z=-11.73},
    Yellow = {x=-58.34, y=2.75, z= 11.73},
    Green  = {x=-19.99, y=2.75, z= 40.92},
    Blue   = {x= 19.62, y=2.75, z= 40.85},
    Purple = {x= 58.11, y=2.75, z= 11.73},
    Pink   = {x= 58.07, y=2.75, z=-11.73},
}

local CHAR_GUIDS = {
    {guid='563dd6', name='Assassin'}, {guid='b28b42', name='Witch'}, {guid='e1aa3c', name='Magistrate'},
    {guid='dff2e7', name='Thief'}, {guid='fb9049', name='Spy'}, {guid='5a0d51', name='Blackmailer'},
    {guid='0c6b16', name='Magician'}, {guid='e31386', name='Seer'}, {guid='428a9e', name='Wizard'},
    {guid='af751d', name='King'}, {guid='38d93e', name='Emperor'}, {guid='e6e4bd', name='Patrician'},
    {guid='a5b07c', name='Bishop'}, {guid='60f448', name='Abbot'}, {guid='63cdd9', name='Cardinal'},
    {guid='805c3c', name='Merchant'}, {guid='0b991f', name='Alchemist'}, {guid='35f323', name='Trader'},
    {guid='9281ca', name='Architect'}, {guid='5b758d', name='Navigator'}, {guid='7317f2', name='Scholar'},
    {guid='b5cb6b', name='Warlord'}, {guid='fbe3ec', name='Diplomat'}, {guid='0bbb37', name='Marshal'},
    {guid='dd03e0', name='Queen'}, {guid='5ba6d2', name='Artist'}, {guid='d50501', name='Tax Collector'},
}

local TOKEN_GUIDS = {
    '711482','6de41d','74f3dd','5c7535','754046','be1915','e34170','f45379','2fd378',
    'd0999d','31d3be','95f662','be7b87','3a3a2a','58e369','9541ee','708e38','1624fa',
    '1dfe39','4370cb','bef0fd','860ec5','814055','5d2bda','7553d4','01cd1d','80d503',
}

local STANDARD_COUNTS = {
    Manor=5, Castle=4, Palace=3,
    Temple=3, Church=3, Monastery=3, Cathedral=2,
    Tavern=5, ['Trading Post']=3, Market=4, Docks=3, Harbor=3, ['Town Hall']=2,
    Watchtower=3, Prison=3, Barracks=3, Fortress=2,
}

local DISTRICT_NAMES = {}
for name, _ in pairs(STANDARD_COUNTS) do DISTRICT_NAMES[name] = true end

local UNIQUE_NAMES = {
    'Armory','Basilica','Capitol','Dragon Gate','Factory','Framework',
    'Gold Mine','Great Wall','Haunted Quarter','Imperial Treasury','Ivory Tower',
    'Keep','Laboratory','Library','Map Room','Monument','Museum',
    'Necropolis','Observatory','Park','Poor House','Quarry','School of Magic',
    'Secret Vault','Smithy','Stables','Statue',"Thieves' Den",'Theater',
    'Wishing Well',
}
for _, name in ipairs(UNIQUE_NAMES) do DISTRICT_NAMES[name] = true end

local function nextGuid()
    guidCounter = guidCounter + 1
    return string.format('%06x', 0xA00000 + guidCounter)
end

local function copyPos(p)
    p = p or {x=0,y=1,z=0}
    -- TTS vectors accept both named fields and array form {x,y,z}.
    return {
        x = p.x or p[1] or 0,
        y = p.y or p[2] or 1,
        z = p.z or p[3] or 0,
    }
end

local function makeObject(spec)
    local o = {
        guid = spec.guid or nextGuid(),
        name = spec.name or 'Object',
        type = spec.type or 'Card',
        pos = copyPos(spec.pos),
        rot = spec.rot or {x=0,y=0,z=180},
        locked = false,
        heldBy = nil,
        inDeck = nil,
        inBag = nil,
        contents = spec.contents, -- deck/bag card records
        tag = spec.tag,
    }
    function o.getGUID() return o.guid end
    function o.getName() return o.name end
    function o.setName(n) o.name = n end
    function o.getPosition() return copyPos(o.pos) end
    local function dropFromHand(card)
        if card.heldBy and hands[card.heldBy] then
            local h = hands[card.heldBy]
            for i = #h, 1, -1 do if h[i] == card then table.remove(h, i) end end
        end
        card.heldBy = nil
    end
    local function detachFromContainers(card)
        -- A moved card is a world object again. Drop any stale deck/bag membership
        -- so the same GUID cannot sit in a container and on the table/hand.
        local function strip(containerGuid)
            local container = containerGuid and byGuid[containerGuid]
            if not container or not container.contents then return end
            for i = #container.contents, 1, -1 do
                if container.contents[i].guid == card.guid then
                    table.remove(container.contents, i)
                end
            end
        end
        strip(card.inDeck)
        strip(card.inBag)
        if not card.inDeck and not card.inBag then
            for _, container in ipairs(objects) do
                if (container.type == 'Deck' or container.type == 'DeckCustom' or container.type == 'Bag') and container.contents then
                    for i = #container.contents, 1, -1 do
                        if container.contents[i].guid == card.guid then
                            table.remove(container.contents, i)
                        end
                    end
                end
            end
        end
        card.inDeck = nil
        card.inBag = nil
    end
    function o.setPosition(p)
        o.pos = copyPos(p)
        dropFromHand(o)
        detachFromContainers(o)
        if o.type ~= 'Card' then return end
        -- Unique cards return asynchronously, and a card that lands on a deck
        -- merges a few frames later. Start must wait for the full set.
        local isUniqueCard = DISTRICT_NAMES[o.name] and not STANDARD_COUNTS[o.name]
        if isUniqueCard and o.arriving ~= 'landed' then
            local home = {x=12, y=1, z=0}
            local dx = o.pos.x - home.x
            local dz = o.pos.z - home.z
            if (dx * dx + dz * dz) <= 16 then
                local dest = copyPos(o.pos)
                o.pos = copyPos({x = dest.x + 8, y = dest.y, z = dest.z + 8})
                o.arriving = true
                local delay = 0.05 + ((waitSeq % 5) * 0.04)
                Wait.time(function()
                    if o.inDeck or o.inBag or o.heldBy then o.arriving = nil; return end
                    o.arriving = 'landed'
                    o.setPosition(dest)
                    o.arriving = nil
                end, delay)
                return
            end
        end
        -- Simulate TTS physics merge when a district card lands on/under a deck.
        -- Unique cards prefer the unique home deck. The two anchors are close, so
        -- a unique card returned home must not fall into the district deck.
        if DISTRICT_NAMES[o.name] then
            local uniqueDeck = nil
            for _, candidate in ipairs(objects) do
                if (candidate.type == 'Deck' or candidate.type == 'DeckCustom') and candidate.contents then
                    local onlyUnique = #candidate.contents > 0
                    for _, rec in ipairs(candidate.contents) do
                        if not DISTRICT_NAMES[rec.name] or STANDARD_COUNTS[rec.name] then onlyUnique = false end
                    end
                    if candidate.guid == 'd0d04b' or onlyUnique or candidate.name == 'Deck' then
                        uniqueDeck = uniqueDeck or candidate
                    end
                end
            end
            local isUnique = DISTRICT_NAMES[o.name] and not STANDARD_COUNTS[o.name]
            if isUnique and uniqueDeck and uniqueDeck.contents then
                local dx = o.pos.x - uniqueDeck.pos.x
                local dz = o.pos.z - uniqueDeck.pos.z
                if (dx * dx + dz * dz) <= 4 and math.abs(o.pos.y - uniqueDeck.pos.y) <= 2.5 then
                    local deckGuid = uniqueDeck.guid
                    Wait.time(function()
                        local deck = byGuid[deckGuid]
                        if deck and not o.inDeck and not o.inBag and not o.heldBy then
                            deck.putObject(o)
                        end
                    end, 0.08)
                    return
                end
            end
            local dd = byGuid['562430']
            -- Unique cards stay at the unique anchor. The two homes are close
            -- enough that a unique card must not fall into the district deck.
            if not isUnique and dd and dd.contents then
                local dx = o.pos.x - dd.pos.x
                local dz = o.pos.z - dd.pos.z
                if (dx * dx + dz * dz) <= 4 and math.abs(o.pos.y - dd.pos.y) <= 2.5 then
                    dd.putObject(o)
                    return
                end
            end
            -- Real TTS turns two stacked cards into a deck. Do this when the
            -- unique home deck was destroyed and the returned cards pile up.
            if isUnique and not uniqueDeck then
                for _, other in ipairs(objects) do
                    if other ~= o and other.type == 'Card' and not other.inDeck and not other.inBag and not other.heldBy
                       and DISTRICT_NAMES[other.name] and not STANDARD_COUNTS[other.name] then
                        local dx = o.pos.x - other.pos.x
                        local dz = o.pos.z - other.pos.z
                        if (dx * dx + dz * dz) <= 2.25 then
                            local deck = makeObject({
                                name = 'Unique Deck',
                                type = 'Deck',
                                pos = {x = other.pos.x, y = other.pos.y, z = other.pos.z},
                                contents = {},
                            })
                            deck.putObject(other)
                            deck.putObject(o)
                            return
                        end
                    end
                end
            end
        end
        -- Simulate TTS hand-zone capture.
        for _, color in ipairs(seated) do
            local hp = HAND_POS[color]
            if hp then
                local dx = o.pos.x - hp.x
                local dz = o.pos.z - hp.z
                if (dx * dx + dz * dz) <= 36 then
                    hands[color] = hands[color] or {}
                    o.heldBy = color
                    table.insert(hands[color], o)
                    return
                end
            end
        end
    end
    function o.setPositionSmooth(p) o.setPosition(p) end
    function o.getRotation() return {x=o.rot.x or 0, y=o.rot.y or 0, z=o.rot.z or 0} end
    function o.setRotation(r) o.rot = {x=r.x or r[1] or 0, y=r.y or r[2] or 0, z=r.z or r[3] or 0} end
    function o.setLock(v) o.locked = v and true or false end
    function o.getCustomObject() return o.custom end
    function o.setCustomObject(c) o.custom = c end
    function o.clone(params)
        local p = (params and params.position) or o.pos
        local copy = makeObject({name=o.name, type=o.type, pos=p, tag=o.tag})
        copy.custom = o.custom
        copy.locked = false
        return copy
    end
    function o.highlightOn() end
    function o.flip() o.rot.z = (math.abs((o.rot.z or 0) - 180) < 45) and 0 or 180 end
    function o.destruct()
        byGuid[o.guid] = nil
        for i = #objects, 1, -1 do if objects[i] == o then table.remove(objects, i) end end
    end
    function o.getObjects()
        local out = {}
        for _, c in ipairs(o.contents or {}) do
            table.insert(out, {guid=c.guid, name=c.name})
        end
        return out
    end
    function o.getQuantity()
        return o.contents and #o.contents or 1
    end
    function o.shuffle()
        if not o.contents then return end
        for i = #o.contents, 2, -1 do
            local j = math.random(i)
            o.contents[i], o.contents[j] = o.contents[j], o.contents[i]
        end
    end
    function o.takeObject(params)
        params = params or {}
        if not o.contents or #o.contents == 0 then return nil end
        local idx = #o.contents
        if params.guid then
            idx = nil
            for i, c in ipairs(o.contents) do
                if c.guid == params.guid then idx = i; break end
            end
            if not idx then return nil end
        end
        local rec = table.remove(o.contents, idx)
        local card = byGuid[rec.guid]
        if not card then
            card = makeObject({guid=rec.guid, name=rec.name, type='Card', pos=params.position})
            World.register(card)
        end
        card.inDeck = nil
        card.inBag = nil
        card.heldBy = nil
        if params.position then card.setPosition(params.position) end
        if params.flip then card.flip() end
        -- TTS destroys a deck when its last card is taken.
        if (o.type == 'Deck' or o.type == 'DeckCustom') and o.contents and #o.contents == 0 then
            o.destruct()
        end
        return card
    end
    function o.putObject(card)
        if not card then return nil end
        o.contents = o.contents or {}
        for _, rec in ipairs(o.contents) do
            if rec.guid == card.guid then
                card.inDeck = (o.type == 'Deck' or o.type == 'DeckCustom') and o.guid or card.inDeck
                card.inBag = (o.type == 'Bag') and o.guid or card.inBag
                return card
            end
        end
        -- Remove from any hand/deck/bag first.
        if card.heldBy and hands[card.heldBy] then
            local h = hands[card.heldBy]
            for i = #h, 1, -1 do if h[i] == card then table.remove(h, i) end end
        end
        if card.inDeck and byGuid[card.inDeck] and byGuid[card.inDeck].contents then
            local dc = byGuid[card.inDeck].contents
            for i = #dc, 1, -1 do if dc[i].guid == card.guid then table.remove(dc, i) end end
        end
        card.heldBy = nil
        card.inDeck = (o.type == 'Deck' or o.type == 'DeckCustom') and o.guid or nil
        card.inBag = (o.type == 'Bag') and o.guid or nil
        card.pos = copyPos(o.pos)
        table.insert(o.contents, {guid=card.guid, name=card.name})
        return card
    end
    function o.deal(n, color)
        n = n or 1
        hands[color] = hands[color] or {}
        local dealt = 0
        for _ = 1, n do
            local card = o.takeObject({position={x=0,y=2,z=0}})
            if not card then break end
            card.heldBy = color
            card.inDeck = nil
            if HAND_POS[color] then card.pos = copyPos(HAND_POS[color]) end
            table.insert(hands[color], card)
            dealt = dealt + 1
        end
        return dealt
    end
    function o.remainder()
        return o
    end
    byGuid[o.guid] = o
    table.insert(objects, o)
    return o
end

function World.register(o)
    if not byGuid[o.guid] then
        byGuid[o.guid] = o
        table.insert(objects, o)
    end
end

function World.reset(opts)
    opts = opts or {}
    objects, byGuid, hands, waitQueue, logs, errors = {}, {}, {}, {}, {}, {}
    waitSeq, now, guidCounter = 0, 0, 0
    seated = opts.colors or {'Red','Blue','Green','Yellow'}
    for _, c in ipairs(COLORS) do hands[c] = {} end

    -- Table fixtures
    makeObject({guid='f95274', name='Gold Bowl', type='Generic', pos={x=0,y=1,z=0}})
    makeObject({guid='19a682', name='Crown', type='Generic', pos={x=0,y=1,z=-4}})
    makeObject({guid='83e8c3', name='Setup Board', type='Generic', pos={x=0,y=1,z=8}})
    makeObject({guid='45f325', name='Checker', type='Generic', pos={x=2,y=1,z=8}})
    makeObject({guid='72a034', name='Stash', type='Bag', pos={x=-8,y=1,z=8}, contents={}})
    makeObject({guid='d7a03f', name='Stash 2', type='Bag', pos={x=-10,y=1,z=8}, contents={}})

    for i = 1, 160 do
        makeObject({name='Gold', type='Generic', pos={x=((i-1)%10)-4.5, y=1, z=math.floor((i-1)/10)-7}, tag='gold'})
    end

    for _, ch in ipairs(CHAR_GUIDS) do
        makeObject({guid=ch.guid, name=ch.name, type='Card', pos={x=-20,y=1,z=0}})
    end
    for i, guid in ipairs(TOKEN_GUIDS) do
        makeObject({guid=guid, name='Token'..i, type='Generic', pos={x=-18,y=1,z=i}})
    end
    makeObject({guid='85eac5', name='Warrant', type='Generic', pos={x=6,y=1,z=6}})
    makeObject({guid='39ae53', name='Warrant', type='Generic', pos={x=7,y=1,z=6}})
    makeObject({guid='9089fb', name='Warrant', type='Generic', pos={x=8,y=1,z=6}})
    makeObject({guid='21d6ca', name='Threat', type='Generic', pos={x=6,y=1,z=7}})
    makeObject({guid='32f577', name='Threat', type='Generic', pos={x=7,y=1,z=7}})

    local districtDeck = makeObject({guid='562430', name='District Deck', type='Deck', pos={x=10,y=1,z=0}, contents={}})
    local STANDARD_ORDER = {
        'Manor','Castle','Palace',
        'Temple','Church','Monastery','Cathedral',
        'Tavern','Trading Post','Market','Docks','Harbor','Town Hall',
        'Watchtower','Prison','Barracks','Fortress',
    }
    for _, name in ipairs(STANDARD_ORDER) do
        for _ = 1, STANDARD_COUNTS[name] do
            local card = makeObject({name=name, type='Card', pos={x=10,y=1,z=0}})
            districtDeck.putObject(card)
        end
    end

    local uniqueDeck = makeObject({guid='d0d04b', name='Unique Deck', type='Deck', pos={x=12,y=1,z=0}, contents={}})
    for _, name in ipairs(UNIQUE_NAMES) do
        local card = makeObject({name=name, type='Card', pos={x=12,y=1,z=0}})
        uniqueDeck.putObject(card)
    end
end

function World.install()
    -- Lua builds with per-process hash seeds make pairs() order unstable.
    -- Sort keys so seeded games reproduce across runs.
    local raw_pairs = pairs
    pairs = function(t)
        local keys = {}
        for k in raw_pairs(t) do keys[#keys+1] = k end
        table.sort(keys, function(a, b)
            local ta, tb = type(a), type(b)
            if ta ~= tb then return ta < tb end
            if ta == 'number' or ta == 'string' then return a < b end
            return tostring(a) < tostring(b)
        end)
        local i = 0
        return function()
            i = i + 1
            local k = keys[i]
            if k ~= nil then return k, t[k] end
        end
    end
    UI = UI or {}
    Wait = {
        time = function(fn, t)
            waitSeq = waitSeq + 1
            table.insert(waitQueue, {at = now + (t or 0), seq = waitSeq, fn = fn})
            return waitSeq
        end,
        frames = function(fn) return Wait.time(fn, 0) end,
        condition = function(fn, cond) if cond then while not cond() do break end end; if fn then fn() end end,
        stop = function() end,
        stopAll = function() waitQueue = {} end,
    }
    Timer = { create = function() end, destroy = function() end }
    function getAllObjects()
        local out = {}
        for _, o in ipairs(objects) do
            if not o.inDeck and not o.inBag then table.insert(out, o) end
        end
        return out
    end
    function getObjectFromGUID(guid) return byGuid[guid] end
    function getSeatedPlayers()
        local out = {}
        for _, c in ipairs(seated) do table.insert(out, c) end
        return out
    end
    function printToAll(msg) table.insert(logs, tostring(msg)) end
    function printToColor(msg) table.insert(logs, tostring(msg)) end
    function broadcastToAll(msg) table.insert(logs, tostring(msg)) end
    function broadcastToColor(msg) table.insert(logs, tostring(msg)) end
    function log(msg) table.insert(logs, tostring(msg)) end
    function spawnObject(params)
        params = params or {}
        local typ = params.type or 'Card'
        -- Real TTS cannot spawn an empty Deck. Callers must adopt an existing card deck.
        if typ == 'Deck' or typ == 'DeckCustom' then return nil end
        return makeObject({
            name = params.name or typ,
            type = typ,
            pos = params.position,
            contents = (typ == 'Bag') and {} or nil,
        })
    end
    MusicPlayer = MusicPlayer or {}
    MusicPlayer.play = function() end
    MusicPlayer.stop = function() end
    MusicPlayer.setCurrentAudioclip = function() end

    Player = setmetatable({
        getColors = function()
            local out = {}
            for _, c in ipairs(COLORS) do table.insert(out, c) end
            return out
        end,
    }, {
        __index = function(_, color)
            return {
                color = color,
                seated = true,
                host = (color == seated[1]),
                steam_name = color,
                getHandObjects = function()
                    local out = {}
                    for _, c in ipairs(hands[color] or {}) do table.insert(out, c) end
                    return out
                end,
                getHandCount = function() return #(hands[color] or {}) end,
                removeHandObject = function(card)
                    local h = hands[color] or {}
                    for i = #h, 1, -1 do if h[i] == card then table.remove(h, i) end end
                    if card then card.heldBy = nil end
                end,
            }
        end,
    })
end

function World.flush(maxSteps)
    maxSteps = maxSteps or 200000
    local steps = 0
    while #waitQueue > 0 do
        table.sort(waitQueue, function(a, b)
            if a.at == b.at then return a.seq < b.seq end
            return a.at < b.at
        end)
        local item = table.remove(waitQueue, 1)
        now = item.at
        local ok, err = pcall(item.fn)
        if not ok then
            table.insert(errors, tostring(err))
            return false, err
        end
        steps = steps + 1
        if steps >= maxSteps then
            return false, 'wait queue exceeded '..maxSteps..' callbacks'
        end
    end
    return true
end

function World.time() return now end
function World.errors() return errors end
function World.logs() return logs end
function World.hands() return hands end
function World.objects() return objects end
function World.goldCount()
    local n = 0
    for _, o in ipairs(objects) do
        if o.name == 'Gold' or o.name == 'Beautify Gold' then n = n + 1 end
    end
    return n
end

function World.districtCards()
    local cards = {}
    local function add(card, zone, owner)
        table.insert(cards, {guid=card.guid, name=card.name, zone=zone, owner=owner, obj=card})
    end
    for _, o in ipairs(objects) do
        if (o.type == 'Deck' or o.type == 'DeckCustom' or o.type == 'Bag') and o.contents then
            for _, rec in ipairs(o.contents) do
                local card = byGuid[rec.guid]
                if card and DISTRICT_NAMES[card.name] then
                    add(card, o.type == 'Bag' and 'bag' or 'deck', o.guid)
                end
            end
        end
    end
    for color, h in pairs(hands) do
        for _, card in ipairs(h) do
            if DISTRICT_NAMES[card.name] then add(card, 'hand', color) end
        end
    end
    for _, o in ipairs(objects) do
        if o.type == 'Card' and DISTRICT_NAMES[o.name] and not o.inDeck and not o.inBag and not o.heldBy then
            add(o, 'table', nil)
        end
    end
    return cards
end

function World.byGuid(guid) return byGuid[guid] end

World.STANDARD_COUNTS = STANDARD_COUNTS
World.UNIQUE_NAMES = UNIQUE_NAMES
World.DISTRICT_NAMES = DISTRICT_NAMES
World.COLORS = COLORS
return World
