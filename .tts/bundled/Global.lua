-- ============================================================
--  CITADELS — Tabletop Simulator Global Script
--  Features: Scenarios, Random, Manual character selection
--  Supports 2–8 players
-- ============================================================
-- Improved fork — static fixes 2026-09-10:
--   * spectator→bot takeover: fixed onPlayerChangeColor signature (TTS passes color string, not Player)
--   * spectator→bot takeover: fixed players-table typo in onPlayerChangeColor
--   * human sits on bot color: deactivate bot (reverse of spectator takeover)
--   * Wizard: return borrowed cards on Done AND end-turn / advanceTurn (was sticky on table)
--   * Wizard: may keep only ONE borrowed card — Done refuses while 2+ are in hand; end-turn /
--     timer / advanceTurn safety nets return any extras to the target (was: kept every card in hand)
--   * Reset Table: snapshot Workshop-load homes onLoad; stash unused cast (not destroy); restore to those homes (no Object.reset on decks)
--     Reset steps run on a flat Wait schedule; each step takes ONE getAllObjects() snapshot before it spawns/merges anything
--     (TTS throws an uncatchable .NET "Value cannot be null. Parameter name: key" if the registry is enumerated mid-spawn/merge)
--   * bot AI Tax Collector GUID case fixed (4 sites)
--   * Bug-report crown dump uses G.players[G.crownIndex]
--   * Main-chunk locals: late bot-AI helpers wrapped in IIFE (luac 200-local limit)
--   * Artist beautify picker: pagination for cities with >8 districts
--   * onSave/onLoad mid-game serialize deferred (see CHANGELOG_IMPROVEMENTS.md)
--   * Selection confirm popup (pnlSelConfirm): dropping a pool character card into your hand / onto your
--     area asks "Choose X?" right there; Yes = btnReady flow. Selection timer locks in a placed card first.
--   * Setup Hub + per-player HUD layouts/themes (Floating Card / Ribbon / Pill)
--   * Bot difficulty Easy/Normal/Hard, scored decisions, softmax sampling, no-cheat public info
--   * Selection lock-in returns unchosen pool cards: popup Yes / timer lock-in keep the named card and send any
--     other pool card still in that hand / area back to the table (selectionReturnUnchosenCards). Cards inside a
--     hand zone are teleported out over the owner's area before gliding — setPositionSmooth alone is recaptured
--     by the hand (liftThenPlace is hand-aware via handZoneColorOf).
-- ============================================================

-- Bump BUILD_ID on every pull request. Shown in the Setup Hub, UI picker, and load log.
BUILD_ID = '2027-01-02.4'
BUILD_LABEL = 'Build '..BUILD_ID..' - HUD, cancel, glyphs, random crown, Marshal picker, rank-8 buttons'

-- ------------------------------------------------------------
--  GUIDs
-- ------------------------------------------------------------
local GUID = {
    assassin='563dd6', witch='b28b42', magistrate='e1aa3c',
    thief='dff2e7', spy='fb9049', blackmailer='5a0d51',
    magician='0c6b16', seer='e31386', wizard='428a9e',
    king='af751d', emperor='38d93e', patrician='e6e4bd',
    bishop='a5b07c', abbot='60f448', cardinal='63cdd9',
    merchant='805c3c', alchemist='0b991f', trader='35f323',
    architect='9281ca', navigator='5b758d', scholar='7317f2',
    warlord='b5cb6b', diplomat='fbe3ec', marshal='0bbb37',
    queen='dd03e0', artist='5ba6d2', taxcollector='d50501',

    assassinToken='711482', witchToken='6de41d', magistrateToken='74f3dd',
    thiefToken='5c7535', spyToken='754046', blackmailerToken='be1915',
    magicianToken='e34170', seerToken='f45379', wizardToken='2fd378',
    kingToken='d0999d', emperorToken='31d3be', patricianToken='95f662',
    bishopToken='be7b87', abbotToken='3a3a2a', cardinalToken='58e369',
    merchantToken='9541ee', alchemistToken='708e38', traderToken='1624fa',
    architectToken='1dfe39', navigatorToken='4370cb', scholarToken='bef0fd',
    warlordToken='860ec5', diplomatToken='814055', marshalToken='5d2bda',
    queenToken='7553d4', artistToken='01cd1d', taxcollectorToken='80d503',

    warrant1='85eac5', warrant2='39ae53', warrant3='9089fb',
    threat1='21d6ca', threat2='32f577',

    uniqueDistricts='d0d04b', districtCards='562430',
    setupBoard='83e8c3', checker2='45f325', bag='72a034', bag2='d7a03f',
}

local KNOWN_RESET_GUIDS = {
    GUID.assassin, GUID.witch, GUID.magistrate,
    GUID.thief, GUID.spy, GUID.blackmailer,
    GUID.magician, GUID.seer, GUID.wizard,
    GUID.king, GUID.emperor, GUID.patrician,
    GUID.bishop, GUID.abbot, GUID.cardinal,
    GUID.merchant, GUID.alchemist, GUID.trader,
    GUID.architect, GUID.navigator, GUID.scholar,
    GUID.warlord, GUID.diplomat, GUID.marshal,
    GUID.queen, GUID.artist, GUID.taxcollector,
    GUID.assassinToken, GUID.witchToken, GUID.magistrateToken,
    GUID.thiefToken, GUID.spyToken, GUID.blackmailerToken,
    GUID.magicianToken, GUID.seerToken, GUID.wizardToken,
    GUID.kingToken, GUID.emperorToken, GUID.patricianToken,
    GUID.bishopToken, GUID.abbotToken, GUID.cardinalToken,
    GUID.merchantToken, GUID.alchemistToken, GUID.traderToken,
    GUID.architectToken, GUID.navigatorToken, GUID.scholarToken,
    GUID.warlordToken, GUID.diplomatToken, GUID.marshalToken,
    GUID.queenToken, GUID.artistToken, GUID.taxcollectorToken,
    GUID.warrant1, GUID.warrant2, GUID.warrant3,
    GUID.threat1, GUID.threat2,
}

-- Player feedback → GitHub Issues (no API tokens in-script; players file in browser)
FEEDBACK = {
    repoUrl     = 'https://github.com/naveedster/Citadels-TTS',
    issuesUrl   = 'https://github.com/naveedster/Citadels-TTS/issues',
    bugNewUrl   = 'https://github.com/naveedster/Citadels-TTS/issues/new?template=bug_report.md&labels=bug,needs-triage,player-report',
    featureNewUrl = 'https://github.com/naveedster/Citadels-TTS/issues/new?template=feature_idea.md&labels=enhancement,needs-triage,player-report',
    workshopId  = '2186767639',
}

-- ------------------------------------------------------------
--  UNIQUE DISTRICT DATA
-- ------------------------------------------------------------
-- Cards that have their own GUID (were outside the deck at some point)
local UNIQUE_GUID = {
    ['Secret Vault']    = '60daeb',
    ['Stables']         = 'f7c60f',
    ['Theater']         = 'f9d4bb',
    ['Library']         = 'efc5fe',
    ['Keep']            = '274e1d',
    ['Haunted Quarter'] = '15775f',
    ['Gold Mine']       = 'bb2580',
    ['Dragon Gate']     = '73dc3e',
    ['Basilica']        = '26959e',
}


-- ============================================================
--  MASTER DISTRICT LOOKUP TABLE
--  Covers all standard + unique districts in the 2021 edition.
--  Used by onObjectDrop so NO card script is needed on any card.
--  Format: [name] = {cost, type}
-- ============================================================
local DISTRICT_DATA = {
    -- ── Noble (yellow) — 12 cards ──
    ['Manor']   = {3,'noble'},
    ['Castle']  = {4,'noble'},
    ['Palace']  = {5,'noble'},
    -- ── Religious (blue) — 11 cards ──
    ['Temple']    = {1,'religious'},
    ['Church']    = {2,'religious'},
    ['Monastery'] = {3,'religious'},
    ['Cathedral'] = {5,'religious'},
    -- ── Trade (green) — 20 cards ──
    ['Tavern']       = {1,'trade'},
    ['Trading Post'] = {2,'trade'},
    ['Market']       = {2,'trade'},
    ['Docks']        = {3,'trade'},
    ['Harbor']       = {4,'trade'},
    ['Town Hall']    = {5,'trade'},
    -- ── Military (red) — 11 cards ──
    ['Watchtower'] = {1,'military'},
    ['Prison']     = {2,'military'},
    ['Barracks']   = {3,'military'},
    ['Fortress']   = {5,'military'},
    -- ── Unique (purple) — all 30 ──
    ['Dragon Gate']        = {6,'unique'}, ['Keep']           = {3,'unique'},
    ['Great Wall']         = {6,'unique'}, ['Laboratory']     = {5,'unique'},
    ['Smithy']             = {5,'unique'}, ['Observatory']    = {4,'unique'},
    ['Library']            = {6,'unique'}, ['School of Magic']= {6,'unique'},
    ['Quarry']             = {5,'unique'}, ['Museum']         = {4,'unique'},
    ['Imperial Treasury']  = {5,'unique'}, ['Map Room']       = {5,'unique'},
    ['Wishing Well']       = {5,'unique'}, ['Monument']       = {4,'unique'},
    ['Poor House']         = {4,'unique'},
    ['Statue']             = {3,'unique'}, ['Capitol']        = {5,'unique'},
    ['Park']               = {6,'unique'}, ['Haunted Quarter']= {2,'unique'},
    ['Factory']            = {5,'unique'}, ['Necropolis']     = {5,'unique'},
    ['Secret Vault']       = {3,'unique'}, ["Thieves' Den"]   = {6,'unique'},
    ['Gold Mine']          = {6,'unique'}, ['Basilica']       = {4,'unique'},
    ['Framework']          = {3,'unique'}, ['Theater']        = {6,'unique'},
    ['Armory']             = {3,'unique'}, ['Ivory Tower']    = {5,'unique'},
    ['Stables']            = {2,'unique'}, -- build does not count toward limit that turn
}

-- TTS player color → display hex
local COLOR_HEX = {
    Red='#FF5555', Orange='#FF9922', Yellow='#FFDD33', Green='#55EE55',
    Teal='#22DDBB', Blue='#5599FF', Purple='#BB66FF', Pink='#FF66CC',
    White='#DDDDDD', Brown='#CC9955', master='#AAAAAA',
}
-- TTS player color → button colors string (normal|hover|pressed|disabled)
local COLOR_BTN = {
    Red    ='#881111|#CC2222|#550000|#881111',
    Orange ='#884400|#CC6600|#552200|#884400',
    Yellow ='#887700|#CCAA00|#554400|#887700',
    Green  ='#116611|#229922|#0A440A|#116611',
    Teal   ='#116655|#229977|#0A4433|#116655',
    Blue   ='#113388|#2255CC|#0A1F55|#113388',
    Purple ='#551188|#8833CC|#330055|#551188',
    Pink   ='#881155|#CC2277|#550033|#881155',
    White  ='#555566|#8888AA|#333344|#555566',
    Brown  ='#664422|#997733|#442211|#664422',
}
local function hexOf(c)
    if not c or c == '' then return '#CCCCCC' end
    return COLOR_HEX[c] or '#CCCCCC'
end

-- TTS player color → {r,g,b} (0-1) used for highlightOn()
local COLOR_RGB = {
    Red    = {1.00, 0.33, 0.33},
    Orange = {1.00, 0.60, 0.13},
    Yellow = {1.00, 0.87, 0.20},
    Green  = {0.33, 0.93, 0.33},
    Teal   = {0.13, 0.87, 0.73},
    Blue   = {0.33, 0.60, 1.00},
    Purple = {0.73, 0.40, 1.00},
    Pink   = {1.00, 0.40, 0.80},
    White  = {0.87, 0.87, 0.87},
}



-- Ordered list of all 30 unique district names (for custom selection UI)
local ALL_UNIQUE_NAMES = {
    'Armory','Basilica','Capitol','Dragon Gate','Factory','Framework',
    'Gold Mine','Great Wall','Haunted Quarter','Imperial Treasury','Ivory Tower',
    'Keep','Laboratory','Library','Map Room','Monument','Museum',
    'Necropolis','Observatory','Park','Poor House','Quarry','School of Magic',
    'Secret Vault','Smithy','Stables','Statue',"Thieves' Den",'Theater',
    'Wishing Well',
}

-- Build a set from a list for O(1) lookup
local function makeSet(list)
    local s = {}
    for _,v in ipairs(list) do s[v] = true end
    return s
end


-- ------------------------------------------------------------
--  CHARACTER DATA
-- ------------------------------------------------------------

-- All ranks, each with their 3 options in order
-- Index in outer table = rank number
local RANKS = {
    {GUID.assassin,  GUID.witch,     GUID.magistrate},
    {GUID.thief,     GUID.spy,       GUID.blackmailer},
    {GUID.magician,  GUID.seer,      GUID.wizard},
    {GUID.king,      GUID.emperor,   GUID.patrician},
    {GUID.bishop,    GUID.abbot,     GUID.cardinal},
    {GUID.merchant,  GUID.alchemist, GUID.trader},
    {GUID.architect, GUID.navigator, GUID.scholar},
    {GUID.warlord,   GUID.diplomat,  GUID.marshal},
    {GUID.queen,     GUID.artist,    GUID.taxcollector},
}

local CHAR_RANK = {
    [GUID.assassin]=1,[GUID.witch]=1,[GUID.magistrate]=1,
    [GUID.thief]=2,[GUID.spy]=2,[GUID.blackmailer]=2,
    [GUID.magician]=3,[GUID.seer]=3,[GUID.wizard]=3,
    [GUID.king]=4,[GUID.emperor]=4,[GUID.patrician]=4,
    [GUID.bishop]=5,[GUID.abbot]=5,[GUID.cardinal]=5,
    [GUID.merchant]=6,[GUID.alchemist]=6,[GUID.trader]=6,
    [GUID.architect]=7,[GUID.navigator]=7,[GUID.scholar]=7,
    [GUID.warlord]=8,[GUID.diplomat]=8,[GUID.marshal]=8,
    [GUID.queen]=9,[GUID.artist]=9,[GUID.taxcollector]=9,
}

local CHAR_NAME = {
    [GUID.assassin]='Assassin',[GUID.witch]='Witch',[GUID.magistrate]='Magistrate',
    [GUID.thief]='Thief',[GUID.spy]='Spy',[GUID.blackmailer]='Blackmailer',
    [GUID.magician]='Magician',[GUID.seer]='Seer',[GUID.wizard]='Wizard',
    [GUID.king]='King',[GUID.emperor]='Emperor',[GUID.patrician]='Patrician',
    [GUID.bishop]='Bishop',[GUID.abbot]='Abbot',[GUID.cardinal]='Cardinal',
    [GUID.merchant]='Merchant',[GUID.alchemist]='Alchemist',[GUID.trader]='Trader',
    [GUID.architect]='Architect',[GUID.navigator]='Navigator',[GUID.scholar]='Scholar',
    [GUID.warlord]='Warlord',[GUID.diplomat]='Diplomat',[GUID.marshal]='Marshal',
    [GUID.queen]='Queen',[GUID.artist]='Artist',[GUID.taxcollector]='Tax Collector',
}

local CHAR_TOKEN = {
    [GUID.assassin]=GUID.assassinToken,[GUID.witch]=GUID.witchToken,[GUID.magistrate]=GUID.magistrateToken,
    [GUID.thief]=GUID.thiefToken,[GUID.spy]=GUID.spyToken,[GUID.blackmailer]=GUID.blackmailerToken,
    [GUID.magician]=GUID.magicianToken,[GUID.seer]=GUID.seerToken,[GUID.wizard]=GUID.wizardToken,
    [GUID.king]=GUID.kingToken,[GUID.emperor]=GUID.emperorToken,[GUID.patrician]=GUID.patricianToken,
    [GUID.bishop]=GUID.bishopToken,[GUID.abbot]=GUID.abbotToken,[GUID.cardinal]=GUID.cardinalToken,
    [GUID.merchant]=GUID.merchantToken,[GUID.alchemist]=GUID.alchemistToken,[GUID.trader]=GUID.traderToken,
    [GUID.architect]=GUID.architectToken,[GUID.navigator]=GUID.navigatorToken,[GUID.scholar]=GUID.scholarToken,
    [GUID.warlord]=GUID.warlordToken,[GUID.diplomat]=GUID.diplomatToken,[GUID.marshal]=GUID.marshalToken,
    [GUID.queen]=GUID.queenToken,[GUID.artist]=GUID.artistToken,[GUID.taxcollector]=GUID.taxcollectorToken,
}

local BANNED_2P  = { [GUID.emperor]=true }
local REQUIRES_5P = { [GUID.queen]=true }

-- ------------------------------------------------------------
--  SCENARIOS  (from the rulebook, page 9)
--  Each entry is one GUID per rank 1–8.
--  rank9 = optional rank 9 GUID (nil if not used).
--  desc  = flavour text shown in the UI.
-- ------------------------------------------------------------
local SCENARIOS = {
    {
        name  = 'First Game',
        desc  = 'The recommended introductory cast.',
        chars = {
            GUID.assassin,  -- rank 1
            GUID.thief,     -- rank 2
            GUID.magician,  -- rank 3
            GUID.king,      -- rank 4
            GUID.bishop,    -- rank 5
            GUID.merchant,  -- rank 6
            GUID.architect, -- rank 7
            GUID.warlord,   -- rank 8
        },
        rank9 = nil,
        uniqueDistricts = {
            'Dragon Gate','Factory','Haunted Quarter','Imperial Treasury',
            'Keep','Laboratory','Library','Map Room','Quarry','School of Magic',
            'Smithy','Statue',"Thieves' Den",'Wishing Well',
        },
    },
    {
        name  = 'Ambitious Aristocrats',
        desc  = 'Focuses on building districts with many ways to build multiple per turn.',
        chars = {
            GUID.magistrate, -- rank 1
            GUID.thief,      -- rank 2
            GUID.wizard,     -- rank 3
            GUID.patrician,  -- rank 4
            GUID.bishop,     -- rank 5
            GUID.trader,     -- rank 6
            GUID.architect,  -- rank 7
            GUID.marshal,    -- rank 8
        },
        rank9 = GUID.queen,
        uniqueDistricts = {
            'Capitol','Factory','Framework','Great Wall','Haunted Quarter',
            'Keep','Necropolis','Park','Poor House','Quarry',
            'School of Magic','Stables','Statue',"Thieves' Den",
        },
    },
    {
        name  = 'Cunning Agents',
        desc  = 'Strong direct confrontation with tricksy, zany twists.',
        chars = {
            GUID.witch,      -- rank 1
            GUID.blackmailer,-- rank 2
            GUID.magician,   -- rank 3
            GUID.emperor,    -- rank 4
            GUID.abbot,      -- rank 5
            GUID.alchemist,  -- rank 6
            GUID.architect,  -- rank 7
            GUID.warlord,    -- rank 8
        },
        rank9 = GUID.taxcollector,
        uniqueDistricts = {
            'Armory','Basilica','Dragon Gate','Gold Mine','Keep',
            'Monument','Museum','Necropolis','Park','Poor House',
            'Quarry','Secret Vault','Smithy','Theater',
        },
    },
    {
        name  = 'Devious Dignitaries',
        desc  = 'Bluff, outguess, and outmaneuver sinister machinations.',
        chars = {
            GUID.magistrate, -- rank 1
            GUID.blackmailer,-- rank 2
            GUID.wizard,     -- rank 3
            GUID.king,       -- rank 4
            GUID.abbot,      -- rank 5
            GUID.alchemist,  -- rank 6
            GUID.navigator,  -- rank 7
            GUID.marshal,    -- rank 8
        },
        rank9 = GUID.queen,
        uniqueDistricts = {
            'Dragon Gate','Factory','Framework','Haunted Quarter','Laboratory',
            'Necropolis','Park','Poor House','Secret Vault','Smithy',
            'Stables','Theater',"Thieves' Den",'Wishing Well',
        },
    },
    {
        name  = 'Illustrious Emissaries',
        desc  = 'Less aggressive; defend holdings and gather from unconventional sources.',
        chars = {
            GUID.witch,      -- rank 1
            GUID.spy,        -- rank 2
            GUID.seer,       -- rank 3
            GUID.emperor,    -- rank 4
            GUID.bishop,     -- rank 5
            GUID.merchant,   -- rank 6
            GUID.scholar,    -- rank 7
            GUID.diplomat,   -- rank 8
        },
        rank9 = GUID.artist,
        uniqueDistricts = {
            'Factory','Framework','Great Wall','Haunted Quarter','Ivory Tower',
            'Keep','Library','Museum','Observatory','Park',
            'Poor House','Quarry','School of Magic','Smithy',
        },
    },
    {
        name  = 'Tenacious Delegates',
        desc  = 'Maximize character combos and district synergies to their fullest.',
        chars = {
            GUID.assassin,   -- rank 1
            GUID.spy,        -- rank 2
            GUID.seer,       -- rank 3
            GUID.king,       -- rank 4
            GUID.cardinal,   -- rank 5
            GUID.trader,     -- rank 6
            GUID.scholar,    -- rank 7
            GUID.diplomat,   -- rank 8
        },
        rank9 = GUID.artist,
        uniqueDistricts = {
            'Basilica','Capitol','Haunted Quarter','Imperial Treasury','Laboratory',
            'Library','Map Room','Observatory','School of Magic','Secret Vault',
            'Smithy','Stables','Statue','Wishing Well',
        },
    },
    {
        name  = 'Vicious Nobles',
        desc  = 'A no-holds-barred fight of brutal aggression. Not for the faint of heart.',
        chars = {
            GUID.assassin,   -- rank 1
            GUID.thief,      -- rank 2
            GUID.magician,   -- rank 3
            GUID.patrician,  -- rank 4
            GUID.cardinal,   -- rank 5
            GUID.merchant,   -- rank 6
            GUID.navigator,  -- rank 7
            GUID.warlord,    -- rank 8
        },
        rank9 = GUID.taxcollector,
        uniqueDistricts = {
            'Armory','Basilica','Dragon Gate','Gold Mine','Imperial Treasury',
            'Ivory Tower','Laboratory','Map Room','Monument','Museum',
            'School of Magic','Statue',"Thieves' Den",'Wishing Well',
        },
    },
}

-- ------------------------------------------------------------
--  POSITIONS  — adjust X/Z to match your table
-- ------------------------------------------------------------
local PLAYER_POS = {
    White  = {x= 18.74, y=0.97, z=-27.75},
    Pink   = {x= 45.99, y=0.97, z=-12.80},
    Red    = {x=-19.95, y=0.97, z=-27.63},
    Orange = {x=-45.92, y=0.98, z=-14.17},
    Yellow = {x=-45.87, y=0.98, z= 12.10},
    Green  = {x=-18.24, y=0.97, z= 28.21},  -- fixed double-minus typo
    Blue   = {x= 19.62, y=0.97, z= 28.09},
    Purple = {x= 45.90, y=0.97, z= 15.02},  -- right side, mirrors Yellow
}

local DISCARD_UP_POS   = {x=-4,  y=1.5, z= 2}   -- left of bowl, face-up discards
local DISCARD_DOWN_POS = {x= 4,  y=1.5, z= 2}   -- right of bowl, face-down discard
local STAGING_POS      = {x=-18, y=1.5, z=-4}   -- left edge, clear of bowl and hand zones
local TOKEN_ROW_POS    = {x=-16, y=1.5, z= 8}   -- row of char tokens, away from bowl
local MARKER_POS = {
    warrant = {x= 12, y=3.0, z=-8},
    threat  = {x= 16, y=3.0, z=-8},
}
local CARD_SPREAD_GAP  = 2.4
local CITY_DISTRICT_GAP = 4.1
local CITY_BOT_ROW_SIZE = 4
local CITY_BOT_ROW_GAP  = 5.8
local CITY_ROW_OFFSET   = 6
local CITY_SIDE_INSET   = 2.8
local TOKEN_SPREAD_GAP  = 4.2
local LIFT_Y           = 8    -- height to fly over hand zones (table surface ~y=1)

-- Return a stable staging slot for a character card during round setup.
-- Using fixed slots prevents cards from piling together and auto-stacking.
local function charStagingPos(slotIndex, rowOffset)
    local idx = math.max(0, (slotIndex or 1) - 1)
    local row = rowOffset or 0
    return {
        x = STAGING_POS.x + (idx % 9) * CARD_SPREAD_GAP,
        y = STAGING_POS.y,
        z = STAGING_POS.z + row * 3.5 + math.floor(idx / 9) * 3.5,
    }
end

-- Exact centre of each player's hand zone (measured in-game).
-- Use these when placing cards directly into a player's hand.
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

-- ------------------------------------------------------------
--  GAME STATE
-- ------------------------------------------------------------
local G = {
    phase='SETUP', playerCount=0, players={}, crownIndex=1,
    roundNumber=0, gameOver=false, completedFirst=nil,
    debugMode = false,             -- enable via setup toggle; writes to console (visible to all!)
    autoEndTurn = false,           -- auto-end human turns when no legal actions remain
    botDefaultDifficulty = 'normal', -- easy | normal | hard; used when a bot has no override
    botDifficulty = {},            -- [color] = 'easy'|'normal'|'hard' per-bot override
    botFlavorChat = false,         -- rare in-theme bot chat lines; off by default
    turnTimerEnabled = false,      -- countdown on human selection / turns; auto-acts when it hits 0
    turnTimerSeconds = 60,         -- duration per action window (30/60/90/120)
    turnTimerRemaining = 0,        -- seconds left on the active countdown
    turnTimerToken = 0,            -- bumped to cancel in-flight Wait ticks
    turnTimerContext = nil,        -- 'TURN' | 'SELECTION' | nil
    resetting = false,             -- suppress callbacks while the table is being reset
    starting = false,              -- synchronous Start Game lock; phase stays SETUP until a later Wait

    -- Setup choices
    -- mode: 'scenario' | 'random' | 'manual'
    setupMode       = 'scenario',
    scenarioIndex   = 1,           -- which scenario is selected (1–4)
    -- For manual mode: one selected GUID per rank (index = rank number)
    manualSelection = {nil,nil,nil,nil,nil,nil,nil,nil,nil},
    includeRank9    = false,       -- rank-9 toggle (scenario/random/manual)
    rank9Override2p = false,       -- 2p Rank 9 override (not recommended; default off)
    -- Unique district mode: 'scenario' | 'custom' | 'alluniques'
    uniqueMode      = 'scenario',
    randomizeUniques = false,      -- if true, use a random scenario-sized unique package from all 30
    customUniques   = {},          -- [districtName]=true for custom selection

    -- Resolved cast for this game (9 GUIDs, one per rank, nil = not used)
    gameCast        = {},

    -- Selection phase
    activeCharGuids={}, selectionOrder={}, selectionStep=0, chosenBy={},
    selectionBusy=false,  -- guard against double-clicks on btnReady
    botSeenChars={},      -- per-round public character cards each bot saw during draft

    -- Turn phase
    turnOrder={}, turnStep=0, currentColor=nil, hasGathered=false,
    currentChar=nil,       -- GUID of the current character card
    turnAdvancePending=false, -- true once end-turn has queued the next reveal
    roundEnding=false,        -- true while the round cleanup / next-round handoff is running
    buildCount=0,          -- districts built this turn
    buildLimit=1,          -- build limit (Architect=3, Seer=2, Scholar=2, Navigator=0)
    extraBuildSpent=false, -- Architect already used extra build
    seerReturnTargets={},  -- [color]=true for players who still need a Seer return
    mustDiscardShuffle=false, -- true when pending discards should be shuffled back after the last return

    -- Ability state (reset each round)
    targeting=nil,         -- active targeting mode string, or nil
    killedChar=nil,        -- GUID killed by Assassin
    bewitchedChar=nil,     -- GUID bewitched by Witch
    witchColor=nil,        -- color of the Witch player
    robbedChar=nil,        -- GUID targeted by Thief
    thiefColor=nil,        -- color of the Thief player
    taxGold=0,             -- gold on Tax Collector's plate (carries over between rounds)
    spawnedBankCoins={},   -- GUIDs of substitute Gold coins created when the bank ran short
    bankOutOfCoinsNoted=false, -- one-time HUD note if no Gold template exists to clone
    taxInCast=false,       -- true when Tax Collector is in this game's cast
    taxCollectorColor=nil, -- color of Tax Collector player
    alchemistGold=0,       -- gold spent building this turn (for refund)
    abilityUsed=false,     -- generic: rank ability already used this turn
    beautified={},         -- districts already beautified this game (Artist)
    beautifyCoins={},      -- [color][districtName] = beautify coin GUID
    beautifyCoinMeta={},   -- [coinGuid] = { color=ownerColor, districtName=name }

    -- Per-player
    gold={}, citySize={}, cityScore={}, cityTypes={},
    buildTypes={},         -- tracks built district types per player for Trader/income
    uniqueBuilt={},        -- [color][districtName]=true for unique districts built
    cityCosts={},          -- [color] = list of built district costs (for Basilica)
    museumCards={},        -- [color] = number of cards placed under Museum
    labUsed=false, labPending=false, labPendingDiscarded=false, labPendingCardName=nil,
    frameworkPendingBuild=nil, frameworkMode=false, frameworkResume=false,
    smithyUsed=false,                  -- Smithy turn state
    necropolisMode=false,  necropolisUsed=false,
    theaterUsed={},        -- [color]=true when used this turn
}

-- ------------------------------------------------------------
--  HELPERS
-- ------------------------------------------------------------
local function log(msg) printToAll('[Citadels] '..msg,{1,0.9,0.4}) end
local function logTo(c, msg)
    -- Guard: printToColor crashes if no player is seated at that color
    if not c or not Player[c] or not Player[c].seated then return end
    printToColor('[Citadels] '..msg, c, {1,1,0.6})
end

-- Debug logging: only writes to the scripting console when G.debugMode is enabled.
-- Uses print() NOT log() — print() goes to console only (host/modder view).
-- log() in this codebase is a wrapper around printToAll which broadcasts to all players.
local function debugLog(msg)
    if G.debugMode then print('[DEBUG] '..msg) end
end
local function obj(guid) if not guid or guid == '' then return nil end return getObjectFromGUID(guid) end
local RESET_DECK_ANCHORS = {district=nil, unique=nil}
local RESET_HOME = {}

local function normCardName(s)
    return (s or ''):match('^%s*(.-)%s*$') or ''
end

-- Snapshot top-level object homes at Workshop/save load for soft Reset Table.
-- force=true overwrites (onLoad baseline). force=false/nil only fills missing GUIDs
-- so Start Game / stash never clobber Workshop positions with mid-setup spots.
-- getAllObjects is top-level only: bag itself + loose table objects are captured;
-- cards inside decks/bags are not (deck homes matter; loose card GUIDs when present).
--
-- resetTableSnapshot: the ONLY place Reset/stash code may call getAllObjects().
-- TTS enumerates its internal object registry for this call; if any object is
-- mid-spawn (takeObject this frame) or mid-merge (card landing on a deck) the
-- registry has a null GUID key and .NET throws
--   "Value cannot be null. Parameter name: key"
-- That is a CLR ArgumentNullException, NOT a Lua error — MoonSharp's pcall/xpcall
-- cannot catch it, so guarding with pcall is useless. The only defence is to call
-- getAllObjects() FIRST in a step, before that step mutates anything, and to let
-- physics settle (Wait) between steps. Callers iterate the returned plain table.
function resetTableSnapshot()
    local snapshot = {}
    for _, o in ipairs(getAllObjects() or {}) do
        snapshot[#snapshot + 1] = o
    end
    return snapshot
end

function captureWorkshopLoadHomes(force, snapshot)
    local n = 0
    local all = snapshot or resetTableSnapshot()
    for _, o in ipairs(all) do
        local guid, pos, rot, name, typ = nil, nil, nil, nil, nil
        pcall(function()
            guid = o.getGUID()
            pos = o.getPosition()
            rot = o.getRotation()
            name = o.getName()
            typ = o.type
        end)
        if guid and guid ~= '' and pos and rot then
            if force or not RESET_HOME[guid] then
                -- Plain Lua copies — live TTS Vector refs go invalid after bag/destroy
                RESET_HOME[guid] = {
                    position = {x = pos.x, y = pos.y, z = pos.z},
                    rotation = {x = rot.x, y = rot.y, z = rot.z},
                    name = name,
                    type = typ,
                }
                n = n + 1
            end
        end
    end
    if force then
        log('Captured '..n..' Workshop home positions for Reset Table.')
    end
    return n
end

-- Fill-missing only — never overwrite Workshop-load homes with mid-setup positions.
function captureKnownResetHomes(snapshot)
    captureWorkshopLoadHomes(false, snapshot)
end

local function playerCanUseHandApi(p)
    return p and p.seated
end

local function getPlayerHandObjectsForReset(color)
    if not color or color == '' or color == 'Grey' then return nil, {} end
    local p = nil
    pcall(function() p = Player[color] end)
    if not p then return nil, {} end
    local hand = {}
    pcall(function() hand = p.getHandObjects() or {} end)
    return p, hand
end

local function liftHandObjectOutOfZone(color, hobj)
    if not hobj then return end
    local dest = PLAYER_POS[color] and {x=PLAYER_POS[color].x, y=PLAYER_POS[color].y + 4, z=PLAYER_POS[color].z - 5}
              or STAGING_POS
    pcall(function()
        hobj.setPosition(dest)
    end)
end

local function detachHandObjectForReset(color, p, hobj)
    liftHandObjectOutOfZone(color, hobj)
end

local function captureDeckResetAnchors()
    local districtDeck = obj(GUID.districtCards)
    if districtDeck and not RESET_DECK_ANCHORS.district then
        local p, r = districtDeck.getPosition(), districtDeck.getRotation()
        RESET_DECK_ANCHORS.district = {
            position = {x = p.x, y = p.y, z = p.z},
            rotation = {x = r.x, y = r.y, z = r.z},
        }
    end
    local uniqueDeck = obj(GUID.uniqueDistricts)
    if uniqueDeck and not RESET_DECK_ANCHORS.unique then
        local p, r = uniqueDeck.getPosition(), uniqueDeck.getRotation()
        RESET_DECK_ANCHORS.unique = {
            position = {x = p.x, y = p.y, z = p.z},
            rotation = {x = r.x, y = r.y, z = r.z},
        }
    end
end

local function districtDeckKindForName(name)
    local d = DISTRICT_DATA[normCardName(name)]
    if not d then return nil end
    return (d[2] == 'unique') and 'unique' or 'standard'
end

-- Find the district card deck by GUID first; if the deck was recreated (GUID
-- changed because it ran empty and was rebuilt), fall back to scanning the table
-- for the largest deck of district cards.
local function findDistrictDeck()
    local d = getObjectFromGUID(GUID.districtCards)
    if d then return d end
    -- Fallback: find the biggest deck containing known district cards
    local best, bestN = nil, 0
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if o.type == 'Deck' then
                local ok, contents = pcall(function() return o.getObjects() end)
                if ok and contents and #contents > bestN then
                    -- Verify at least one card is a known district
                    for _, entry in ipairs(contents) do
                        if DISTRICT_DATA[entry.name or ''] then
                            best = o; bestN = #contents; break
                        end
                    end
                end
            end
        end)
    end
    if best then
        log('District deck relocated — updating GUID from '..GUID.districtCards..' to '..best.getGUID())
        GUID.districtCards = best.getGUID()
    end
    return best
end

local function uniqueDeckIsPure(d)
    if not d then return false end
    local guid = nil
    pcall(function() guid = d.getGUID() end)
    if guid and guid == GUID.districtCards then return false end
    local typ, name = nil, nil
    pcall(function() typ = d.type; name = d.getName() end)
    if typ == 'Card' or typ == 'CardCustom' then
        -- A single leftover unique card is the collapsed deck only at the unique home.
        -- A unique card in a hand or city is not the unique deck.
        if districtDeckKindForName(name or '') ~= 'unique' then return false end
        local pos = nil
        pcall(function() pos = d.getPosition() end)
        local anchor = RESET_DECK_ANCHORS.unique
        if not pos or not anchor or not anchor.position then return false end
        local dx = (pos.x or 0) - (anchor.position.x or 0)
        local dz = (pos.z or 0) - (anchor.position.z or 0)
        return (dx * dx + dz * dz) <= (2.5 * 2.5)
    end
    if typ ~= 'Deck' and typ ~= 'DeckCustom' then return false end
    local ok, contents = pcall(function() return d.getObjects() end)
    if not ok or not contents or #contents == 0 then return false end
    for _, entry in ipairs(contents) do
        if districtDeckKindForName(entry.name or '') ~= 'unique' then return false end
    end
    return true
end

local function findUniqueDeck()
    local d = getObjectFromGUID(GUID.uniqueDistricts)
    -- An emptied unique deck is destroyed in TTS. The old fallback then adopted
    -- the district deck, because that deck also contains the merged uniques.
    if d and uniqueDeckIsPure(d) then return d end
    local best, bestN = nil, 0
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if uniqueDeckIsPure(o) then
                local n = 1
                if o.type == 'Deck' or o.type == 'DeckCustom' then
                    local ok, contents = pcall(function() return o.getObjects() end)
                    n = (ok and contents) and #contents or 0
                end
                if n > bestN then
                    best = o
                    bestN = n
                end
            end
        end)
    end
    if best then
        debugLog('Unique deck relocated — updating GUID from '..tostring(GUID.uniqueDistricts)..' to '..best.getGUID())
        GUID.uniqueDistricts = best.getGUID()
    end
    return best
end

-- TTS destroys a deck when its last card is taken. Reset returns the unique
-- cards to the anchor, and those cards form their own deck. Adopt that deck.
-- Real TTS cannot spawn an empty Deck, so never create one as a placeholder.
local function uniqueCardHeld(cardObj)
    if not cardObj then return false end
    local guid = nil
    pcall(function() guid = cardObj.getGUID() end)
    for _, color in ipairs(G.players or {}) do
        local p = Player[color]
        if p then
            for _, h in ipairs(p.getHandObjects() or {}) do
                local hg = nil
                pcall(function() hg = h.getGUID() end)
                if hg and guid and hg == guid then return true end
            end
        end
    end
    return false
end

local function looseUniqueCardsNearHome()
    local anchor = RESET_DECK_ANCHORS.unique
    local loose = {}
    if not anchor or not anchor.position then return loose end
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if (o.type == 'Card' or o.type == 'CardCustom')
               and districtDeckKindForName(o.getName() or '') == 'unique'
               and not uniqueCardHeld(o) then
                local pos = o.getPosition()
                local dx = (pos.x or 0) - (anchor.position.x or 0)
                local dz = (pos.z or 0) - (anchor.position.z or 0)
                if (dx * dx + dz * dz) <= (4 * 4) then
                    table.insert(loose, o)
                end
            end
        end)
    end
    return loose
end

local function uniqueCardsStillAway()
    -- Unique cards that have not reached the home deck or the anchor yet.
    -- Includes cards still inside the district deck after a reset.
    local away = 0
    local anchor = RESET_DECK_ANCHORS.unique
    local home = findUniqueDeck()
    local homeGuid = nil
    if home then pcall(function() homeGuid = home.getGUID() end) end
    local district = getObjectFromGUID(GUID.districtCards)
    if district and district.getObjects then
        local ok, contents = pcall(function() return district.getObjects() end)
        if ok and contents then
            for _, entry in ipairs(contents) do
                if districtDeckKindForName(entry.name or '') == 'unique' then away = away + 1 end
            end
        end
    end
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if (o.type == 'Card' or o.type == 'CardCustom')
               and districtDeckKindForName(o.getName() or '') == 'unique'
               and not uniqueCardHeld(o) then
                local pos = o.getPosition()
                local near = false
                if anchor and anchor.position and pos then
                    local dx = (pos.x or 0) - (anchor.position.x or 0)
                    local dz = (pos.z or 0) - (anchor.position.z or 0)
                    near = (dx * dx + dz * dz) <= (4 * 4)
                end
                if not near then away = away + 1 end
            end
        end)
    end
    return away, homeGuid
end

local function gatherUniqueCardsIntoHomeDeck(deck)
    local loose = looseUniqueCardsNearHome()
    if deck and (deck.type == 'Deck' or deck.type == 'DeckCustom') and uniqueDeckIsPure(deck) then
        for _, card in ipairs(loose) do
            pcall(function() deck.putObject(card) end)
        end
        return deck
    end
    -- No deck yet. Stack the returned cards on one card; TTS turns that pile into a deck.
    if #loose >= 2 then
        local base = loose[1]
        local bp = nil
        pcall(function() bp = base.getPosition() end)
        if bp then
            for i = 2, #loose do
                local card = loose[i]
                pcall(function()
                    card.setPosition({x = bp.x, y = (bp.y or 1) + 0.15, z = bp.z})
                end)
            end
        end
        local formed = findUniqueDeck()
        if formed then return formed end
    end
    if #loose == 1 then return loose[1] end
    return deck
end

function ensureUniqueHomeDeck()
    captureDeckResetAnchors()
    local deck = findUniqueDeck()
    deck = gatherUniqueCardsIntoHomeDeck(deck)
    if deck and (deck.type == 'Deck' or deck.type == 'DeckCustom') and uniqueDeckIsPure(deck) then
        pcall(function() GUID.uniqueDistricts = deck.getGUID() end)
        return deck
    end
    if deck and (deck.type == 'Card' or deck.type == 'CardCustom') then
        return deck
    end
    return findUniqueDeck()
end

local function districtResetAnchor(kind)
    if kind == 'unique' then return RESET_DECK_ANCHORS.unique end
    if kind == 'standard' then return RESET_DECK_ANCHORS.district end
    return nil
end

local function districtHomeSpawnPos(kind, lift)
    local anchor = districtResetAnchor(kind)
    if not anchor or not anchor.position then return nil end
    return {
        x = anchor.position.x,
        y = anchor.position.y + (lift or 1.5),
        z = anchor.position.z,
    }
end

local function nearAnchorXZ(pos, anchor, radius)
    if not pos or not anchor or not anchor.position then return false end
    local r = radius or 1.5
    local dx = (pos.x or 0) - (anchor.position.x or 0)
    local dz = (pos.z or 0) - (anchor.position.z or 0)
    return (dx * dx + dz * dz) <= (r * r)
end

local function districtHomeKindForObject(o)
    if not o then return nil end
    local pos = nil
    pcall(function() pos = o.getPosition() end)
    if nearAnchorXZ(pos, RESET_DECK_ANCHORS.district, 1.5) then return 'standard' end
    if nearAnchorXZ(pos, RESET_DECK_ANCHORS.unique, 1.5) then return 'unique' end
    return nil
end

local function moveDistrictCardToHomeDeck(cardObj, kind)
    if not cardObj or not kind then return false end
    local anchor = districtResetAnchor(kind)
    local dest = districtHomeSpawnPos(kind, 1.5)
    if not anchor or not dest then return false end
    -- Prefer putObject straight into the live home deck: it merges this frame.
    -- Dropping the card above the deck leaves a physics merge pending for several
    -- frames, and any getAllObjects() that lands in that window hits TTS's
    -- uncatchable null-key registry error. GUID lookup only here (no table scan).
    if kind == 'unique' and ensureUniqueHomeDeck then ensureUniqueHomeDeck() end
    local homeGuid = (kind == 'unique') and GUID.uniqueDistricts or GUID.districtCards
    local homeDeck = obj(homeGuid)
    if homeDeck and homeDeck ~= cardObj then
        local hType = nil
        pcall(function() hType = homeDeck.type end)
        if hType == 'Deck' or hType == 'DeckCustom' then
            local ok = pcall(function() homeDeck.putObject(cardObj) end)
            if ok then return true end
        end
    end
    local moved = false
    pcall(function()
        cardObj.setRotation(anchor.rotation)
        cardObj.setPosition(dest)
        moved = true
    end)
    return moved
end

-- One sweep over ONE fresh snapshot (Start Game / Reset). The real work lives in
-- sweepResetSnapshot (defined with the RESET_HOME helpers further down; resolved
-- as a global at call time). Never sweep twice in the same frame — the second
-- getAllObjects() would enumerate the registry while the first pass's
-- takeObject/putObject spawns are still registering (see resetTableSnapshot).
local function restoreDistrictCardsToHomeDecks(snapshot)
    captureDeckResetAnchors()
    return sweepResetSnapshot(snapshot or resetTableSnapshot())
end

-- ── Helper: send a district card to the BOTTOM of the district deck ──────────
-- TTS putObject() always adds to the top. To insert at the bottom we teleport
-- the card just below the deck's lowest face so physics merges it underneath.
local function discardToBottom(cardObj)
    if not cardObj then return end
    pcall(function()
        cardObj.setRotation({0, 0, 180})   -- face-down
        local deck = findDistrictDeck()
        if deck then
            local dp = deck.getPosition()
            cardObj.setPosition({
                dp.x + (math.random() - 0.5) * 0.08,
                dp.y - 1.0,   -- below the deck so TTS merges at bottom
                dp.z + (math.random() - 0.5) * 0.08,
            })
        else
            cardObj.setPosition({DISCARD_DOWN_POS.x, DISCARD_DOWN_POS.y, DISCARD_DOWN_POS.z})
        end
    end)
end

local function shuffle(t)
    for i=#t,2,-1 do local j=math.random(i); t[i],t[j]=t[j],t[i] end
end

local function removeValue(t,val)
    for i,v in ipairs(t) do if v==val then table.remove(t,i); return end end
end

local function cityThreshold()
    return (G.playerCount<=3) and 8 or 7
end

-- Return how much this district contributes toward city completion.
-- Most districts count as 1, and Monument counts as 2.
local function districtCompletionValue(distName)
    if distName == 'Monument' then return 2 end
    return 1
end

-- Add this district's completion value to the player's city-size tracker.
local function addCityCompletion(color, distName)
    G.citySize[color] = (G.citySize[color] or 0) + districtCompletionValue(distName)
end

-- Remove this district's completion value from the player's city-size tracker.
local function removeCityCompletion(color, distName)
    G.citySize[color] = math.max(0, (G.citySize[color] or 0) - districtCompletionValue(distName))
end

-- Haunted Quarter may impersonate one district type at end-game scoring.
-- School of Magic is flexible only for resource-gaining abilities, never scoring.
-- Choose the assignment that maximizes 5-type, Ivory Tower, Wishing Well, and Capitol.
function optimizeFlexibleTypeScoring(color)
    local builtTypes = G.buildTypes and G.buildTypes[color] or {}
    local uniqueBuilt = G.uniqueBuilt and G.uniqueBuilt[color] or {}
    local baseCounts = {
        noble = builtTypes.noble or 0,
        religious = builtTypes.religious or 0,
        trade = builtTypes.trade or 0,
        military = builtTypes.military or 0,
        unique = builtTypes.unique or 0,
    }

    local options = {'unique', 'noble', 'religious', 'trade', 'military'}
    local best = nil
    local hqChoices = uniqueBuilt['Haunted Quarter'] and options or {'unique'}

    local function evaluate(choice)
        local counts = {
            noble = baseCounts.noble,
            religious = baseCounts.religious,
            trade = baseCounts.trade,
            military = baseCounts.military,
            unique = baseCounts.unique,
        }
        if uniqueBuilt['Haunted Quarter'] and choice ~= 'unique' then
            counts.unique = math.max(0, counts.unique - 1)
            counts[choice] = counts[choice] + 1
        end

        local typeCount = 0
        local maxSame = 0
        for _, dtype in ipairs(options) do
            local n = counts[dtype] or 0
            if n > 0 then typeCount = typeCount + 1 end
            if n > maxSame then maxSame = n end
        end
        local uniqueCount = counts.unique or 0
        local bonus = 0
        if typeCount >= 5 then bonus = bonus + 3 end
        if uniqueBuilt['Ivory Tower'] and uniqueCount == 1 then bonus = bonus + 5 end
        -- 2016 Wishing Well scores +1 per unique district, including itself.
        if uniqueBuilt['Wishing Well'] then bonus = bonus + uniqueCount end
        if uniqueBuilt['Capitol'] and maxSame >= 3 then bonus = bonus + 3 end

        if not best
           or bonus > best.bonus
           or (bonus == best.bonus and typeCount > best.typeCount)
           or (bonus == best.bonus and typeCount == best.typeCount and uniqueCount > best.uniqueCount) then
            best = {
                typeCount = typeCount,
                uniqueCount = uniqueCount,
                maxSame = maxSame,
                hauntedChoice = choice,
                bonus = bonus,
            }
        end
    end

    for _, choice in ipairs(hqChoices) do
        evaluate(choice)
    end
    return best or {typeCount = 0, uniqueCount = 0, maxSame = 0, hauntedChoice = 'unique', bonus = 0}
end

local function contains(t,val)
    for _,v in ipairs(t) do if v==val then return true end end
    return false
end

-- Seat color whose hand zone currently holds `o` (a loose card or a hand deck),
-- or nil when it is on the table. Global (not local): the main chunk is at the
-- 200-local limit. Checked per call because hand membership changes under us.
function handZoneColorOf(o)
    if not o then return nil end
    local okg, guid = pcall(function() return o.getGUID() end)
    if not okg or not guid then return nil end
    local okc, colors = pcall(function() return Player.getColors() end)
    if not okc or type(colors) ~= 'table' then colors = G.players or {} end
    for _, color in ipairs(colors) do
        local hit = false
        pcall(function()
            local p = Player[color]
            if not p then return end
            for _, h in ipairs(p.getHandObjects() or {}) do
                if h.getGUID() == guid then hit = true; return end
            end
        end)
        if hit then return color end
    end
    return nil
end

-- Spot a card is teleported to when it has to leave a hand zone: high above the
-- owner's player area. PLAYER_POS sits ~13 units inside the table from HAND_POS,
-- so this is clear of the hand zone volume on every seat.
function handEjectPos(color)
    local pp = (color and PLAYER_POS[color]) or STAGING_POS
    return {x = pp.x, y = LIFT_Y, z = pp.z}
end

-- Moves an object in two steps: lift straight up to LIFT_Y, then glide to dest.
-- This clears all hand zones which are flat volumes near table height.
-- A card that is still INSIDE a hand zone cannot glide out of it: the hand
-- re-lays its cards out every frame and pulls the card back before the smooth
-- move escapes (seen live: the card "tries to leave" and snaps back). Such a
-- card is teleported (setPosition) out over its owner's area first and glides
-- from there once the hand has released it.
-- delay = extra seconds before the lift (default 0)
local function liftThenPlace(o, dest, delay)
    if not o then return end
    -- Guard: object may be in a hand zone or otherwise invalid — use pcall
    local ok, src = pcall(function() return o.getPosition() end)
    if not ok or not src then return end
    delay = delay or 0
    local function glide()
        pcall(function() o.setPositionSmooth(dest, false, false) end)
    end
    local function doMove()
        local handColor = handZoneColorOf(o)
        if handColor then
            local ok1 = pcall(function() o.setPosition(handEjectPos(handColor)) end)
            if not ok1 then return end
            Wait.time(glide, 0.3)   -- let the hand zone register the exit first
            return
        end
        local ok2 = pcall(function()
            o.setPositionSmooth({x=src.x, y=LIFT_Y, z=src.z}, false, false)
        end)
        if not ok2 then return end
        Wait.time(glide, 0.6)
    end
    if delay > 0 then Wait.time(doMove, delay) else doMove() end
end

-- Returns the standard city placement destination/rotation for a player's district.
-- Side seats need the yaw reversed so the card reads correctly without flipping it over.
local function cityDistrictAnchor(color)
    local pos = PLAYER_POS[color]
    if not pos then return nil end
    local isSideSeat = math.abs(pos.x) > 40
    return {
        x = isSideSeat and (pos.x + ((pos.x > 0) and -CITY_SIDE_INSET or CITY_SIDE_INSET)) or pos.x,
        y = pos.y,
        z = pos.z + CITY_ROW_OFFSET,
    }
end

local function cityUsesBotRows(color)
    return G.bots and G.bots[color] == true
end

local function cityBotPrimaryDirection(color)
    local pos = PLAYER_POS[color]
    if not pos then return 1 end
    if math.abs(pos.x) > 40 then
        return (pos.z < 0) and 1 or -1
    end
    return 1
end

local function cityBotSecondaryDirection(color)
    local pos = PLAYER_POS[color]
    if not pos then return 1 end
    if math.abs(pos.x) > 40 then
        return (pos.x > 0) and -1 or 1
    end
    return (pos.z > 0) and -1 or 1
end

local function cityDistrictPlacement(color, slotIndex)
    local pos = PLAYER_POS[color]
    local anchor = cityDistrictAnchor(color)
    if not pos or not anchor then return nil, nil end
    local slot = math.max(0, math.floor(slotIndex or 0))
    if cityUsesBotRows(color) then
        local col = slot % CITY_BOT_ROW_SIZE
        local row = math.floor(slot / CITY_BOT_ROW_SIZE)
        local colOffset = (col - (CITY_BOT_ROW_SIZE - 1) * 0.5) * CITY_DISTRICT_GAP
        local rowOffset = row * CITY_BOT_ROW_GAP * cityBotSecondaryDirection(color)
        if math.abs(pos.x) > 40 then
            local primaryDir = cityBotPrimaryDirection(color)
            return {
                x = anchor.x + rowOffset,
                y = anchor.y,
                z = anchor.z + colOffset * primaryDir,
            }, {
                0,
                (pos.x > 0) and 90 or 270,
                0,
            }
        end
        return {
            x = anchor.x + colOffset,
            y = anchor.y,
            z = anchor.z + rowOffset,
        }, {
            0,
            (pos.z < 0) and 180 or 0,
            0,
        }
    end
    local spread = math.max(0, slotIndex or 0) * CITY_DISTRICT_GAP
    if math.abs(pos.x) > 40 then
        return {
            x = anchor.x,
            y = anchor.y,
            z = anchor.z + spread,
        }, {
            0,
            (pos.x > 0) and 90 or 270,
            0,
        }
    end
    return {
        x = anchor.x + spread,
        y = anchor.y,
        z = anchor.z,
    }, {
        0,
        (pos.z < 0) and 180 or 0,
        0,
    }
end

local function citySlotIndexFromPosition(color, objPos)
    local pos = PLAYER_POS[color]
    local anchor = cityDistrictAnchor(color)
    if not pos or not anchor or not objPos then return nil end
    local laneTol = CITY_DISTRICT_GAP * 0.9
    if cityUsesBotRows(color) then
        local colTol = CITY_DISTRICT_GAP * 0.75
        local rowTol = CITY_BOT_ROW_GAP * 0.75
        local centerCol = (CITY_BOT_ROW_SIZE - 1) * 0.5
        if math.abs(pos.x) > 40 then
            local primaryDir = cityBotPrimaryDirection(color)
            local secondaryDir = cityBotSecondaryDirection(color)
            local colRel = ((objPos.z - anchor.z) * primaryDir) / CITY_DISTRICT_GAP
            local col = math.floor(colRel + centerCol + 0.5)
            local rowRel = ((objPos.x - anchor.x) * secondaryDir) / CITY_BOT_ROW_GAP
            local row = math.floor(rowRel + 0.5)
            if col < 0 or col >= CITY_BOT_ROW_SIZE or row < 0 then return nil end
            local expectedZ = anchor.z + (col - centerCol) * CITY_DISTRICT_GAP * primaryDir
            local expectedX = anchor.x + row * CITY_BOT_ROW_GAP * secondaryDir
            if math.abs(objPos.z - expectedZ) > colTol or math.abs(objPos.x - expectedX) > rowTol then return nil end
            return row * CITY_BOT_ROW_SIZE + col
        end
        local secondaryDir = cityBotSecondaryDirection(color)
        local colRel = (objPos.x - anchor.x) / CITY_DISTRICT_GAP
        local col = math.floor(colRel + centerCol + 0.5)
        local rowRel = ((objPos.z - anchor.z) * secondaryDir) / CITY_BOT_ROW_GAP
        local row = math.floor(rowRel + 0.5)
        if col < 0 or col >= CITY_BOT_ROW_SIZE or row < 0 then return nil end
        local expectedX = anchor.x + (col - centerCol) * CITY_DISTRICT_GAP
        local expectedZ = anchor.z + row * CITY_BOT_ROW_GAP * secondaryDir
        if math.abs(objPos.x - expectedX) > colTol or math.abs(objPos.z - expectedZ) > rowTol then return nil end
        return row * CITY_BOT_ROW_SIZE + col
    end
    if math.abs(pos.x) > 40 then
        if math.abs(objPos.x - anchor.x) > laneTol then return nil end
        local rel = (objPos.z - anchor.z) / CITY_DISTRICT_GAP
        local slot = math.floor(rel + 0.5)
        if slot < 0 then return nil end
        local expected = anchor.z + slot * CITY_DISTRICT_GAP
        if math.abs(objPos.z - expected) > laneTol then return nil end
        return slot
    end
    if math.abs(objPos.z - anchor.z) > laneTol then return nil end
    local rel = (objPos.x - anchor.x) / CITY_DISTRICT_GAP
    local slot = math.floor(rel + 0.5)
    if slot < 0 then return nil end
    local expected = anchor.x + slot * CITY_DISTRICT_GAP
    if math.abs(objPos.x - expected) > laneTol then return nil end
    return slot
end

local function cityOccupiedSlots(color, ignoreObj)
    local ignoreGuid = nil
    if type(ignoreObj) == 'string' then
        ignoreGuid = ignoreObj
    elseif ignoreObj and ignoreObj.getGUID then
        pcall(function() ignoreGuid = ignoreObj.getGUID() end)
    end

    local occupied = {}
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if ignoreGuid and o.getGUID() == ignoreGuid then return end

            local isDistrictCarrier = DISTRICT_DATA[o.getName() or ''] ~= nil
            if not isDistrictCarrier and (o.type == 'Deck' or o.type == 'DeckCustom') then
                local ok, contents = pcall(function() return o.getObjects() end)
                if ok and contents then
                    for _, entry in ipairs(contents) do
                        if DISTRICT_DATA[entry.name or ''] then
                            isDistrictCarrier = true
                            break
                        end
                    end
                end
            end

            if isDistrictCarrier then
                local slot = citySlotIndexFromPosition(color, o.getPosition())
                if slot ~= nil then occupied[slot] = true end
            end
        end)
    end
    return occupied
end

local function firstOpenCitySlot(color, ignoreObj)
    local occupied = cityOccupiedSlots(color, ignoreObj)
    local slot = 0
    while occupied[slot] do slot = slot + 1 end
    return slot
end

-- District placement should use the first physically open city slot so holes
-- left by destruction/confiscation do not cause future cards to stack.
local function citySlotForAddedDistrict(color, distName)
    return firstOpenCitySlot(color)
end

local function citySlotForPendingDistrict(color, replacingCardObj)
    return firstOpenCitySlot(color, replacingCardObj)
end

local function moveDistrictCardToCity(color, distName, cardObj, delay)
    if not color or not distName or not cardObj then return false end
    local dest, rot = cityDistrictPlacement(color, citySlotForAddedDistrict(color, distName))
    if not dest then return false end
    pcall(function()
        if rot then cardObj.setRotation(rot) end
        liftThenPlace(cardObj, dest, delay or 0)
    end)
    return true
end

-- ------------------------------------------------------------
--  GOLD MANAGEMENT
-- ------------------------------------------------------------
local BOWL_GUID   = 'f95274'
local BOWL_RADIUS = 8   -- search radius around bowl for loose coins
local CROWN_GUID  = '19a682'

-- Return the bowl object's current position (used as the return destination)
local function bowlPos()
    local bowl = getObjectFromGUID(BOWL_GUID)
    if bowl then return bowl.getPosition() end
    return {x=0, y=1, z=0}  -- fallback: table center
end

-- Move the physical crown to the crowned player's area
local function moveCrown(color)
    local crown = getObjectFromGUID(CROWN_GUID)
    local pos   = PLAYER_POS[color]
    if crown and pos then
        liftThenPlace(crown, {x=pos.x, y=pos.y, z=pos.z - 6})
    end
end

-- Find a Gold coin that can be cloned when the bank is short.
-- Prefer a spendable 'Gold' object; fall back to a beautify token's mesh.
function G.findGoldTemplate()
    local fallback = nil
    for _, o in ipairs(getAllObjects()) do
        local picked = nil
        pcall(function()
            local name = o.getName()
            local guid = o.getGUID()
            if G.lockedCoins and guid and G.lockedCoins[guid] then return end
            if name == 'Gold' then
                picked = o
            elseif name == 'Beautify Gold' and not fallback then
                fallback = o
            end
        end)
        if picked then return picked end
    end
    return fallback
end

function G.liveSpawnedBankCount()
    G.spawnedBankCoins = G.spawnedBankCoins or {}
    local live = {}
    for _, guid in ipairs(G.spawnedBankCoins) do
        if guid and guid ~= '' and getObjectFromGUID(guid) then
            table.insert(live, guid)
        end
    end
    G.spawnedBankCoins = live
    return #live
end

-- Clone or respawn one unlocked 'Gold' coin at `pos`. Not a beautify-locked coin.
function G.cloneGoldSubstitute(template, pos)
    if not template or not pos then return nil end
    local spawned = nil
    pcall(function()
        if template.clone then
            spawned = template.clone({ position = { x=pos.x, y=pos.y, z=pos.z } })
        end
    end)
    if not spawned and spawnObject then
        pcall(function()
            local custom = nil
            pcall(function()
                if template.getCustomObject then custom = template.getCustomObject() end
            end)
            local typ = 'Custom_Token'
            pcall(function() typ = template.type or typ end)
            spawned = spawnObject({
                type = typ,
                position = { pos.x, pos.y, pos.z },
                rotation = { 0, 0, 0 },
                scale = { 1, 1, 1 },
            })
            if spawned and custom and spawned.setCustomObject then
                spawned.setCustomObject(custom)
            end
        end)
    end
    if not spawned then return nil end
    pcall(function()
        spawned.setName('Gold')
        spawned.setDescription('')
        if spawned.setLock then spawned.setLock(false) end
        local guid = spawned.getGUID()
        if guid and G.lockedCoins then G.lockedCoins[guid] = nil end
    end)
    return spawned
end

-- Create up to `need` substitute coins at the bowl and move them to `dest`.
-- Caps live substitutes so a stuck payout cannot leak coins forever.
function G.spawnBankSubstitutes(bp, dest, need, alreadyMoved)
    local made = 0
    local template = G.findGoldTemplate()
    if not template then return 0 end
    local cap = 40
    alreadyMoved = alreadyMoved or 0
    while made < need do
        if G.liveSpawnedBankCount() >= cap then break end
        local spawnPos = {
            x = bp.x + (math.random()-0.5)*1.2,
            y = (bp.y or 1) + 0.8,
            z = bp.z + (math.random()-0.5)*1.2,
        }
        local coin = G.cloneGoldSubstitute(template, spawnPos)
        if not coin then break end
        local guid = nil
        pcall(function() guid = coin.getGUID() end)
        G.spawnedBankCoins = G.spawnedBankCoins or {}
        if guid and guid ~= '' then table.insert(G.spawnedBankCoins, guid) end
        liftThenPlace(coin, {
            x = dest.x + (math.random()-0.5)*1.2,
            y = dest.y,
            z = dest.z + (math.random()-0.5)*1.2,
        }, (alreadyMoved + made) * 0.08)
        made = made + 1
    end
    return made
end

-- Collect up to `amount` Gold coins from the bowl area and liftThenPlace them
-- to `dest`. If the bank is short, clone substitute Gold (rulebook p. 6).
-- Returns the number actually moved.
local function takeFromBowl(dest, amount)
    amount = amount or 0
    local bp   = bowlPos()
    local moved = 0
    -- liftThenPlace does not move the coin in this frame. Reserve the GUID now
    -- so a second seat in the same recount cannot take the same bowl coin.
    G.bowlMoveReserved = G.bowlMoveReserved or {}
    for guid, _ in pairs(G.bowlMoveReserved) do
        local reserved = getObjectFromGUID(guid)
        local stillInBowl = false
        if reserved then
            pcall(function()
                local rp = reserved.getPosition()
                if rp and math.sqrt((rp.x-bp.x)^2+(rp.z-bp.z)^2) <= BOWL_RADIUS then
                    stillInBowl = true
                end
            end)
        end
        if not stillInBowl then G.bowlMoveReserved[guid] = nil end
    end
    for _,o in ipairs(getAllObjects()) do
        if moved >= amount then break end
        pcall(function()
            if o.getName() == 'Gold' then
                local guid = o.getGUID()
                if G.lockedCoins and guid and G.lockedCoins[guid] then return end
                if guid and G.bowlMoveReserved[guid] then return end
                local p = o.getPosition()
                if math.sqrt((p.x-bp.x)^2+(p.z-bp.z)^2) <= BOWL_RADIUS then
                    if guid then G.bowlMoveReserved[guid] = true end
                    liftThenPlace(o, {
                        x = dest.x + (math.random()-0.5)*1.2,
                        y = dest.y,
                        z = dest.z + (math.random()-0.5)*1.2,
                    }, moved * 0.08)
                    moved = moved + 1
                end
            end
        end)
    end
    if moved < amount then
        moved = moved + G.spawnBankSubstitutes(bp, dest, amount - moved, moved)
    end
    if moved < amount then
        log('WARNING: takeFromBowl only moved '..moved..'/'..amount..' coins (bank short and no substitute coin could be created).')
        if not G.bankOutOfCoinsNoted then
            G.bankOutOfCoinsNoted = true
            printToAll('Bank is out of coins, gold is tracked on the HUD.', {1,0.85,0.3})
        end
    end
    return moved
end
function G.takeFromBowl(dest, amount) return takeFromBowl(dest, amount) end

-- Collect up to `amount` Gold coins from near `src` and return them to the bowl.
local function returnToBowl(src, amount)
    local bp     = bowlPos()
    local radius = 10
    local moved  = 0
    for _,o in ipairs(getAllObjects()) do
        if moved >= amount then break end
        pcall(function()
            if o.getName() == 'Gold' then
                -- Skip coins locked onto beautified district cards
                if G.lockedCoins and G.lockedCoins[o.getGUID()] then return end
                local p = o.getPosition()
                if math.sqrt((p.x-src.x)^2+(p.z-src.z)^2) <= radius then
                    liftThenPlace(o, {
                        x = bp.x + (math.random()-0.5)*2,
                        y = bp.y + 0.5 + moved * 0.1,
                        z = bp.z + (math.random()-0.5)*2,
                    }, moved * 0.08)
                    moved = moved + 1
                end
            end
        end)
    end
    return moved
end

function notifyAbbotGoldChanged()
    -- Abbot collect is legal at any point in the turn, so gold changes must
    -- refresh the Collect button. refreshCharacterAbilityButtons is global
    -- because giveGold/takeGold are declared before that helper.
    if G.phase ~= 'TURN' then return end
    if G.currentChar ~= GUID.abbot then return end
    local color = G.currentColor
    if G.witchResuming and G.witchColor then color = G.witchColor end
    if color and refreshCharacterAbilityButtons then
        refreshCharacterAbilityButtons(color)
    end
end

local function giveGold(color, amount)
    G.gold[color] = (G.gold[color] or 0) + amount
    local p = PLAYER_POS[color]
    if p then takeFromBowl({x=p.x, y=p.y, z=p.z-4}, amount) end
    updateGoldUI()
    notifyAbbotGoldChanged()
end

local function takeGold(color, amount)
    amount = math.min(amount, G.gold[color] or 0)
    G.gold[color] = (G.gold[color] or 0) - amount
    local p = PLAYER_POS[color]
    if p then returnToBowl({x=p.x, y=p.y, z=p.z-4}, amount) end
    updateGoldUI()
    notifyAbbotGoldChanged()
    return amount
end

-- Charge 1g property tax to `taxPayerColor` and place the coin on the Tax Collector token.
-- Called after each successful district build (including free builds).
-- Exempt: the Tax Collector himself. Skipped: player has no gold after building.
-- The tax plate always applies whenever Tax Collector is in the cast.
local function chargeTax(taxPayerColor)
    if not G.taxInCast then return end                       -- TC not in this game's cast
    local tcColor = G.taxCollectorColor                      -- nil if TC not chosen/alive this round
    -- The Tax Collector is not charged a tax during the Tax Collector's own turn.
    -- In 2- and 3-player games the same player still pays when building as their other character.
    if G.currentChar == GUID.taxcollector and taxPayerColor == G.currentColor then return end
    -- Check gold AFTER the build cost was already deducted — if they have none left, no tax
    if (G.gold[taxPayerColor] or 0) <= 0 then return end
    -- Deduct 1g from player's tracked gold
    G.gold[taxPayerColor] = (G.gold[taxPayerColor] or 0) - 1
    G.taxGold = (G.taxGold or 0) + 1
    updateGoldUI()
    notifyAbbotGoldChanged()
    local tcNote = tcColor and ('Tax Collector ('..tcColor..')') or 'Tax Collector (not chosen this round)'
    logTo(taxPayerColor, 'PROPERTY TAX: -1g to tax plate. ('..tcNote..' — total on plate: '..G.taxGold..'g.)')
    if tcColor then logTo(tcColor, 'Tax plate: +1g from '..taxPayerColor..' (total: '..G.taxGold..'g).') end

    -- Physical coin: wait ~0.5s so the build-cost coins have lifted off and left the player's
    -- area (liftThenPlace takes ~0.6s to animate). Then grab a coin still near the player
    -- and move it directly to the tax plate. This ensures the player visually loses the
    -- correct number of coins — not just the bowl losing/gaining the same coin.
    local pp      = PLAYER_POS[taxPayerColor]
    local taxSlot = G.taxGold  -- capture current slot before async delay
    Wait.time(function()
        local tcToken = obj(GUID.taxcollectorToken)
        local dest
        if tcToken then
            local tp = tcToken.getPosition()
            dest = {x=tp.x+(math.random()-0.5)*1.0, y=tp.y+0.4+(taxSlot-1)*0.15, z=tp.z+(math.random()-0.5)*1.0}
        else
            dest = {x=0, y=1.5, z=0}  -- fallback: table centre
        end
        -- Try to find a coin still near the player at table level (not in-flight)
        -- liftThenPlace raises coins to y=8 before moving them, so any coin at y < 3
        -- is genuinely resting near the player, not a build-cost coin in transit.
        local moved = false
        if pp then
            for _, o in ipairs(getAllObjects()) do
                if moved then break end
                pcall(function()
                    if o.getName() == 'Gold' then
                        if G.lockedCoins and G.lockedCoins[o.getGUID()] then return end
                        local op = o.getPosition()
                        if op.y < 3 and math.sqrt((op.x-pp.x)^2+(op.z-pp.z)^2) <= 12 then
                            liftThenPlace(o, dest)
                            moved = true
                        end
                    end
                end)
            end
        end
        -- Fallback: if no player coin found (they may have slid away), take from bowl
        if not moved then takeFromBowl(dest, 1) end
    end, 0.55)
end

-- ------------------------------------------------------------
--  CAST RESOLUTION
--  Turns the setup choices into G.gameCast (list of GUIDs, one per rank)
-- ------------------------------------------------------------
local function resolveCast()
    local cast = {}
    local n = G.playerCount

    if G.setupMode == 'scenario' then
        local s = SCENARIOS[G.scenarioIndex]
        for rank, guid in ipairs(s.chars) do
            -- Enforce 2-player ban
            if BANNED_2P[guid] and n==2 then
                -- Fall back to another char at same rank
                for _, alt in ipairs(RANKS[rank]) do
                    if not BANNED_2P[alt] then guid=alt; break end
                end
            end
            cast[rank] = guid
        end
        -- Rank 9: required for 3p/8p regardless of toggle; otherwise respect G.includeRank9.
        -- p.7: 2-player games use ranks 1–8 by default. Optional override can include Rank 9.
        local r9 = s.rank9
        if r9 and (REQUIRES_5P[r9] and n<5) then
            -- Queen cannot be used with fewer than 5 players; 3-4p Queen scenarios
            -- replace her with Artist or Tax Collector (rulebook p. 9).
            local pool={}
            for _,g in ipairs(RANKS[9]) do
                if not (REQUIRES_5P[g] and n<5) then table.insert(pool,g) end
            end
            if #pool>0 then
                r9 = pool[math.random(#pool)]
                log('Queen cannot be used with '..n..' players — Rank 9 replaced with '..(CHAR_NAME[r9] or '?')..'.')
            else
                r9=nil
            end
        end
        local forceRank9 = (n==3 or n==8)
        if n==2 then
            if G.rank9Override2p then
                if r9 then
                    cast[9]=r9
                else
                    local pool={}
                    for _,g in ipairs(RANKS[9]) do
                        if not (REQUIRES_5P[g] and n<5) then table.insert(pool,g) end
                    end
                    if #pool>0 then cast[9]=pool[math.random(#pool)] end
                end
            end
        elseif forceRank9 then
            -- Must have rank 9; use scenario's if valid, else pick random
            if r9 then cast[9]=r9
            else
                local pool={}
                for _,g in ipairs(RANKS[9]) do
                    if not (REQUIRES_5P[g] and n<5) then table.insert(pool,g) end
                end
                if #pool>0 then cast[9]=pool[math.random(#pool)] end
            end
            if not r9 then log('Rank 9 auto-assigned for '..n..'-player game: '..CHAR_NAME[cast[9]]) end
        elseif G.includeRank9 and r9 then
            cast[9]=r9
        elseif G.includeRank9 and s.rank9 and REQUIRES_5P[s.rank9] and n<5 then
            -- p.9: Queen cannot be used with 3–4 players; substitute Artist or Tax Collector
            -- when Rank 9 is included (4p optional toggle). 3p is already handled above.
            local pool={}
            for _,g in ipairs(RANKS[9]) do
                if not (REQUIRES_5P[g] and n<5) then table.insert(pool,g) end
            end
            if #pool>0 then
                cast[9]=pool[math.random(#pool)]
                log('Queen cannot be used with '..n..' players — Rank 9 replaced with '..CHAR_NAME[cast[9]]..'.')
            end
        end
        -- If rank 9 was forced off by toggle and it's not a 3/8p game, cast[9] stays nil

    elseif G.setupMode == 'random' then
        for rank=1,8 do
            local pool={}
            for _,g in ipairs(RANKS[rank]) do
                if not (BANNED_2P[g] and n==2) then table.insert(pool,g) end
            end
            cast[rank]=pool[math.random(#pool)]
        end
        -- Rank 9: 2p skips it unless the not-recommended override is on.
        local need9 = (n==2 and G.rank9Override2p) or (n~=2 and ((n==3 or n==8) or G.includeRank9))
        if need9 then
            local pool={}
            for _,g in ipairs(RANKS[9]) do
                if not (REQUIRES_5P[g] and n<5) then table.insert(pool,g) end
            end
            if #pool>0 then cast[9]=pool[math.random(#pool)] end
        end

    elseif G.setupMode == 'manual' then
        for rank=1,9 do
            cast[rank]=G.manualSelection[rank]
        end
        -- p.7: 2-player games skip rank 9 unless the override is on.
        if n==2 and not G.rank9Override2p then
            cast[9]=nil
        elseif n==2 and G.rank9Override2p and not cast[9] then
            local pool={}
            for _,g in ipairs(RANKS[9]) do
                if not (REQUIRES_5P[g] and n<5) then table.insert(pool,g) end
            end
            if #pool>0 then cast[9]=pool[math.random(#pool)] end
        -- Force rank 9 for 3p/8p if not set
        elseif (n==3 or n==8) and not cast[9] then
            local pool={}
            for _,g in ipairs(RANKS[9]) do
                if not (REQUIRES_5P[g] and n<5) then table.insert(pool,g) end
            end
            if #pool>0 then cast[9]=pool[math.random(#pool)]
                log('Rank 9 auto-assigned for '..n..'-player game: '..CHAR_NAME[cast[9]])
            end
        end
    end

    G.gameCast = cast

    debugLog('Cast for this game:')
    for rank=1,9 do
        if cast[rank] then
            debugLog('  Rank '..rank..': '..CHAR_NAME[cast[rank]])
        end
    end
end

-- ------------------------------------------------------------
--  VALIDATE MANUAL SELECTION
--  Returns true + "" if valid, false + error message if not
-- ------------------------------------------------------------
function configuredPlayerList()
    local seated = getSeatedPlayers()
    for color, isbot in pairs(G.bots or {}) do
        if isbot and PLAYER_POS[color] then
            local already = false
            for _, c in ipairs(seated) do
                if c == color then
                    already = true
                    break
                end
            end
            if not already then table.insert(seated, color) end
        end
    end
    return seated
end

local function validateManual()
    local n = #configuredPlayerList()
    for rank=1,8 do
        if not G.manualSelection[rank] then
            return false, 'Rank '..rank..' has no character selected.'
        end
    end
    -- Check Emperor ban for 2p
    if n==2 and G.manualSelection[4]==GUID.emperor then
        return false, 'Emperor cannot be used in a 2-player game.'
    end
    -- p.7: 2-player games skip rank 9 unless the not-recommended override is on.
    if n==2 and not G.rank9Override2p then
        G.manualSelection[9]=nil
    end
    -- Check Queen requires 5+
    if G.manualSelection[9]==GUID.queen and n<5 then
        return false, 'Queen requires 5+ players.'
    end
    return true, ''
end

-- ============================================================
--  HUD / Setup Hub / per-player UI picker
--  All new state lives on the global HUD table (no new main-chunk locals).
-- ============================================================
HUD = HUD or {}
HUD.minimized = HUD.minimized or {}
HUD.compact = HUD.compact or {}
HUD.prefs = HUD.prefs or {}
HUD.pickerOpen = HUD.pickerOpen or {}
HUD.ribbonDrawer = HUD.ribbonDrawer or {}
HUD.pillExpanded = HUD.pillExpanded or {}
HUD.setupTab = HUD.setupTab or 'characters'
HUD.setupMinimized = HUD.setupMinimized or false
HUD.setupVisible = (HUD.setupVisible ~= false)
HUD.COLORS = HUD.COLORS or {
    'White','Brown','Red','Orange','Yellow','Green',
    'Teal','Blue','Purple','Pink','Grey','Black'
}
HUD.MIRROR_PREFIXES = { 'md_', 'rb_', 'rbmd_', 'pl_', 'plmd_' }
HUD.LAYOUT_VARIANTS = {
    { layout='card',   theme='medieval', prefix='',     root='mainPanel' },
    { layout='card',   theme='modern',   prefix='md_',  root='md_mainPanel' },
    { layout='ribbon', theme='medieval', prefix='rb_',  root='rb_ribbonPanel' },
    { layout='ribbon', theme='modern',   prefix='rbmd_',root='rbmd_ribbonPanel' },
    { layout='pill',   theme='medieval', prefix='pl_',  root='pl_pillPanel' },
    { layout='pill',   theme='modern',   prefix='plmd_',root='plmd_pillPanel' },
}
HUD.themePalettes = {
    medieval = {
        panel='#2A1C12F5', header='#1C140EF8', border='#C8A45DFF', body='#24180FF2',
        text='#F3E6C8', muted='#C8B48A', accent='#E8C97A', gold='#C8A45D',
        phase='#E8C97A', turn='#9BE7B0', status='#E6D3B0', crown='#E8C97A',
        btnPrimary='#1B5A32|#2E8A4A|#123D22|#1B5A32',
        btnSecondary='#1A3A6B|#2E5A9A|#102848|#1A3A6B',
        btnDanger='#7A1F24|#A8323A|#4E1216|#7A1F24',
        btnGold='#7A5A12|#C8A45D|#4E390A|#7A5A12',
        btnAbility='#6B4A10|#B8862A|#4A320A|#6B4A10',
        btnDistrict='#1A3A4A|#2E6680|#0F2233|#1A3A4A',
        btnMuted='#3A2A1C|#5A4330|#24180F|#3A2A1C',
        btnWarn='#6B1010|#AA2222|#500000|#6B1010',
        btnRank='#3A2A1C|#6B4E2A|#24180F|#3A2A1C',
        btnPick='#1B5A32|#2E8A4A|#123D22|#1B5A32',
        toggle='#F3E6C8', picker='#2A1C12F8', textColor='#F5ECD7',
    },
    modern = {
        panel='#1B2330F5', header='#121821F8', border='#3D4C63FF', body='#161D28F2',
        text='#E8EEF7', muted='#9AABC2', accent='#7EB6FF', gold='#F0C14A',
        phase='#7EB6FF', turn='#7DFFB3', status='#C9D4E5', crown='#F0C14A',
        btnPrimary='#1B6B3A|#27AE60|#145A32|#1B6B3A',
        btnSecondary='#1A5276|#2E86C1|#154360|#1A5276',
        btnDanger='#922B21|#E74C3C|#641E16|#922B21',
        btnGold='#6E2F8A|#9B59B6|#4A235A|#6E2F8A',
        btnAbility='#7A5C00|#C49A00|#5C4500|#7A5C00',
        btnDistrict='#004466|#0077AA|#003355|#004466',
        btnMuted='#2A3444|#3D4C63|#1A2230|#2A3444',
        btnWarn='#6B1010|#AA2222|#500000|#6B1010',
        btnRank='#333366|#5566CC|#222244|#333366',
        btnPick='#225533|#33AA66|#1A4428|#225533',
        toggle='#E8EEF7', picker='#1B2330F8', textColor='#FFFFFF',
    },
}
HUD.MIRROR_IDS = {
    'txtHdrInfo','txtPhase','txtRound','txtCrown','txtMode','txtTurn','txtTurnTimer',
    'txtGold','txtStatus','txtTargetPrompt','txtTargetPromptPlayer',
    'btnStart','btnReady','btnGold','btnDraw','btnEnd',
    'btnAbility','btnAbility2','btnUniqueAbility','btnDistrictLab',
    'btnDistrictMuseum','btnDistrictArmory','btnBotsToggle','pnlBotsGame',
    'togDebug','btnBugReport','btnFeatureIdea','togAutoEnd','togTurnTimer',
    'btnTimer30','btnTimer60','btnTimer90','btnTimer120',
    'pnlTarget','pnlTargetPlayer',
    'btnRank1','btnRank2','btnRank3','btnRank4','btnRank5',
    'btnRank6','btnRank7','btnRank8','btnRank9',
    'btnPick1','btnPick2','btnPick3','btnPick4',
    'btnPick5','btnPick6','btnPick7','btnPick8','btnPick9',
    'togBotG_Red','togBotG_Green','togBotG_Blue','togBotG_White',
    'togBotG_Pink','togBotG_Yellow','togBotG_Orange','togBotG_Purple',
    'btnBotDiffG_Red','btnBotDiffG_Green','btnBotDiffG_Blue','btnBotDiffG_White',
    'btnBotDiffG_Pink','btnBotDiffG_Yellow','btnBotDiffG_Orange','btnBotDiffG_Purple',
    'btnBotDiffEasyG','btnBotDiffNormalG','btnBotDiffHardG','togBotFlavorG',
    'hudSec1','hudSec2','hudSec3','hudSecFeedback','hudRowRoundCrown',
}
HUD.MIRROR_ATTRS = {
    active=true, colors=true, color=true, text=true, isOn=true,
    preferredHeight=true, fontSize=true, tooltip=true,
}
HUD.ALIAS_IDS = { btnStart = { 'btnStartHub' } }

function HUD.xid(prefix, id)
    if not prefix or prefix == '' then return id end
    return prefix .. id
end

function HUD.ensurePref(color)
    if not color or color == '' then return nil end
    local p = HUD.prefs[color]
    if not p then
        p = { layout='card', theme='medieval' }
        HUD.prefs[color] = p
    end
    if HUD.pickerOpen[color] == nil then HUD.pickerOpen[color] = true end
    return p
end

function HUD.prefOf(color)
    return HUD.ensurePref(color) or { layout='card', theme='medieval' }
end

function HUD.colorsWhere(pred)
    local keep = {}
    for _, c in ipairs(HUD.COLORS) do
        HUD.ensurePref(c)
        if pred(c) then keep[#keep + 1] = c end
    end
    return keep
end

-- Empty visibility shows an element to everyone. "HudHidden" matches no TTS
-- visibility target, so a drag panel can stay active and keep its offset.
HUD.HIDE_VIS = 'HudHidden'
HUD.DRAG_PANELS = {
    mainPanel=true, md_mainPanel=true,
    rb_ribbonPanel=true, rbmd_ribbonPanel=true,
    rb_pnlTargetPopup=true, rbmd_pnlTargetPopup=true,
    pl_pillPanel=true, plmd_pillPanel=true,
    setupPanel=true, pnlSetupTab=true, pnlUqTab=true,
    pnlUiPicker=true, md_pnlUiPicker=true,
    pnlScoreboard=true, pnlSelConfirm=true,
}

HUD.visCache = HUD.visCache or {}

function HUD.setVis(id, colors)
    local vis = table.concat(colors or {}, '|')
    local drag = HUD.DRAG_PANELS[id]
    if drag and vis == '' then vis = HUD.HIDE_VIS end
    local active = 'true'
    if not drag then
        active = (#(colors or {}) > 0) and 'true' or 'false'
    end
    local stamp = vis .. '|' .. active
    if HUD.visCache[id] == stamp then return end
    HUD.visCache[id] = stamp
    pcall(function()
        HUD.rawSetAttribute(id, 'visibility', vis)
        HUD.rawSetAttribute(id, 'active', active)
    end)
end

-- Shared drag panels are visible to everyone. Hide them with scale so TTS
-- does not rebuild the object and snap offsetXY back to the XML default.
HUD.SCALE_HIDE = {
    setupPanel=true, pnlSetupTab=true, pnlUqTab=true, pnlScoreboard=true,
}
HUD.SCALE_RAYCAST = {
    setupPanel='true', pnlSetupTab='true', pnlUqTab='true', pnlScoreboard='true',
}

function HUD.setDragShown(id, shown, vis)
    if HUD.SCALE_HIDE[id] then
        local stamp = shown and 'shown' or 'hidden'
        if HUD.visCache[id] == stamp then return end
        HUD.visCache[id] = stamp
        pcall(function()
            HUD.rawSetAttribute(id, 'active', 'true')
            HUD.rawSetAttribute(id, 'scale', shown and '1 1 1' or '0 0 0')
            HUD.rawSetAttribute(id, 'raycastTarget', shown and (HUD.SCALE_RAYCAST[id] or 'true') or 'false')
        end)
        return
    end
    local nextVis = shown and (vis or '') or HUD.HIDE_VIS
    local stamp = nextVis .. '|true'
    if HUD.visCache[id] == stamp then return end
    HUD.visCache[id] = stamp
    pcall(function()
        HUD.rawSetAttribute(id, 'active', 'true')
        HUD.rawSetAttribute(id, 'visibility', nextVis)
    end)
end

function HUD.mirrorIdList(id)
    local ids = { id }
    for _, prefix in ipairs(HUD.MIRROR_PREFIXES) do
        ids[#ids + 1] = prefix .. id
    end
    local aliases = HUD.ALIAS_IDS[id]
    if aliases then
        for _, a in ipairs(aliases) do ids[#ids + 1] = a end
    end
    if id == 'txtTargetPrompt' then
        ids[#ids + 1] = 'txtTargetPromptPlayer'
        for _, prefix in ipairs(HUD.MIRROR_PREFIXES) do
            ids[#ids + 1] = prefix .. 'txtTargetPromptPlayer'
        end
    end
    return ids
end

function HUD.themeForPrefix(prefix)
    if prefix == 'md_' or prefix == 'rbmd_' or prefix == 'plmd_' then return 'modern' end
    return 'medieval'
end

function HUD.remapColors(prefix, value)
    local dest = HUD.palette(HUD.themeForPrefix(prefix))
    local key = HUD.COLOR_KEYS and HUD.COLOR_KEYS[value]
    if key and dest[key] then return dest[key] end
    -- Legacy timer-duration hexes: selected -> primary, idle -> muted.
    if value == '#446644|#66AA66|#335533|#446644' then return dest.btnPrimary end
    if value == '#444466|#6666AA|#333355|#444466' then return dest.btnMuted end
    return value
end

function HUD.rebuildColorKeys()
    HUD.COLOR_KEYS = {}
    for _, theme in ipairs({ 'medieval', 'modern' }) do
        local pal = HUD.palette(theme)
        for key, hex in pairs(pal) do
            if type(hex) == 'string' and hex:find('|', 1, true) then
                HUD.COLOR_KEYS[hex] = key
            end
        end
    end
end

function HUD.setThemedColors(id, palKey)
    local prefixes = { '', 'md_', 'rb_', 'rbmd_', 'pl_', 'plmd_' }
    for _, prefix in ipairs(prefixes) do
        local pal = HUD.palette(HUD.themeForPrefix(prefix))
        local hex = pal[palKey] or pal.btnMuted
        pcall(function() HUD.rawSetAttribute(HUD.xid(prefix, id), 'colors', hex) end)
    end
end

function HUD.prefixOf(id)
    id = tostring(id or '')
    if id:sub(1, 5) == 'rbmd_' or id:sub(1, 5) == 'plmd_' then return id:sub(1, 5) end
    if id:sub(1, 3) == 'md_' or id:sub(1, 3) == 'rb_' or id:sub(1, 3) == 'pl_' then return id:sub(1, 3) end
    return ''
end

function HUD.ribbonBarText(id, prefix, value)
    local pill = (prefix == 'pl_' or prefix == 'plmd_')
    local ribbon = (prefix == 'rb_' or prefix == 'rbmd_')
    if not pill and not ribbon then return value end
    local text = tostring(value or '')
    if pill then
        if id == 'txtTurnTimer' then
            text = text:gsub('%s*·%s*%S+%s*$', '')
        end
        return text
    end
    if id == 'txtHdrInfo' then
        text = text:gsub('^SELECTION', 'SEL'):gsub('^GAME OVER', 'OVER')
    elseif id == 'txtTurn' then
        text = text:gsub('\n', ' ')
        text = text:gsub('^Turn:%s*', ''):gsub('^Selecting:%s*', 'Pick ')
        text = text:gsub('^Witch turn:%s*', '')
        text = text:gsub('%s*%b()%s*', '')
    elseif id == 'txtTurnTimer' then
        text = text:gsub('%s*·%s*%S+%s*$', '')
    elseif id == 'btnStart' then
        if text:find('Play Again', 1, true) then text = 'Again'
        elseif text:find('Resetting', 1, true) then text = 'Reset'
        else text = 'Start' end
    elseif id == 'btnReady' then
        text = 'Ready'
    elseif id == 'btnGold' then
        text = 'Gold'
    elseif id == 'btnDraw' then
        text = 'Draw'
    elseif id == 'btnEnd' then
        text = 'End'
    elseif id == 'btnAbility' or id == 'btnAbility2' then
        text = HUD.ribbonAbilityShort(text)
    elseif id == 'btnUniqueAbility' then
        text = 'Smithy'
    elseif id == 'btnDistrictLab' then
        text = 'Lab'
    elseif id == 'btnDistrictMuseum' then
        text = 'Museum'
    elseif id == 'btnDistrictArmory' then
        text = 'Armory'
    end
    return text
end

function HUD.ribbonAbilityShort(value)
    local text = tostring(value or '')
    local lower = text:lower()
    if lower:find('pay blackmail', 1, true) or lower:find('pay ', 1, true) and lower:find('blackmail', 1, true) then
        return 'Pay'
    end
    if lower:find('refuse', 1, true) then return 'Refuse' end
    if lower:find('done', 1, true) then return 'Done' end
    if lower:find('bewitch', 1, true) then return 'Bewitch' end
    if lower:find('kill', 1, true) then return 'Assassinate' end
    if lower:find('warrant', 1, true) then return 'Warrant' end
    if lower:find('rob', 1, true) then return 'Steal' end
    if lower:find('spy', 1, true) then return 'Spy' end
    if lower:find('threaten', 1, true) then return 'Threaten' end
    if lower:find('swap', 1, true) then return 'Swap' end
    if lower:find('discard', 1, true) then return 'Discard' end
    if lower:find('draw replacements', 1, true) then return 'Redraw' end
    if lower:find('look at', 1, true) then return 'Peek' end
    if lower:find('random card', 1, true) then return 'Take cards' end
    if lower:find('crown', 1, true) then return 'Crown' end
    if lower:find('religious', 1, true) then return 'Income' end
    if lower:find('richest', 1, true) then return 'Collect' end
    if lower:find('trade', 1, true) then return 'Income' end
    if lower:find('refund', 1, true) then return 'Refund' end
    if lower:find('destroy', 1, true) then return 'Destroy' end
    if lower:find('military', 1, true) then return 'Income' end
    if lower:find('seize', 1, true) then return 'Seize' end
    if lower:find('beautify', 1, true) then return 'Beautify' end
    if lower:find('tax', 1, true) then return 'Tax' end
    if lower:find('draw', 1, true) then return 'Draw' end
    if lower:find('gold', 1, true) then return 'Gold' end
    text = text:gsub('^✨%s*', ''):gsub('^[%p%s]+', '')
    if #text > 10 then text = text:sub(1, 10) end
    if text == '' then return 'Ability' end
    return text
end

function HUD.mirrorAttribute(id, attr, value)
    if not HUD.MIRROR_ATTRS[attr] then return end
    local known = false
    for _, mid in ipairs(HUD.MIRROR_IDS) do
        if mid == id then known = true; break end
    end
    if not known and id ~= 'txtTargetPrompt' then return end
    local ids = HUD.mirrorIdList(id)
    for i = 2, #ids do
        local mirrored = value
        local prefix = HUD.prefixOf(ids[i])
        if attr == 'colors' then
            mirrored = HUD.remapColors(prefix, value)
        elseif attr == 'text' then
            mirrored = HUD.ribbonBarText(id, prefix, value)
        end
        pcall(function() HUD.rawSetAttribute(ids[i], attr, mirrored) end)
    end
end

function HUD.mirrorValue(id, value)
    local known = false
    for _, mid in ipairs(HUD.MIRROR_IDS) do
        if mid == id then known = true; break end
    end
    if not known then return end
    local ids = HUD.mirrorIdList(id)
    for i = 2, #ids do
        local prefix = HUD.prefixOf(ids[i])
        local mirrored = HUD.ribbonBarText(id, prefix, value)
        pcall(function() HUD.rawSetValue(ids[i], mirrored) end)
        pcall(function() HUD.rawSetAttribute(ids[i], 'text', mirrored) end)
    end
end

HUD.attrCache = HUD.attrCache or {}
HUD.activeState = HUD.activeState or {}
HUD.valueCache = HUD.valueCache or {}

function HUD.resetAttrCacheFromXml(xml)
    HUD.attrCache = {}
    HUD.activeState = {}
    HUD.valueCache = {}
    HUD.visCache = {}
    if type(xml) ~= 'string' then return end
    for tag in xml:gmatch('<[^>]+>') do
        local id = tag:match('id="([^"]+)"') or tag:match("id='([^']+)'")
        if id then
            local row = HUD.attrCache[id] or {}
            HUD.attrCache[id] = row
            local active = tag:match('active="([^"]+)"') or tag:match("active='([^']+)'")
            if active then
                row.active = active
                HUD.activeState[id] = (tostring(active):lower() ~= 'false' and active ~= '0')
            else
                HUD.activeState[id] = true
            end
            local prefH = tag:match('preferredHeight="([^"]+)"') or tag:match("preferredHeight='([^']+)'")
            if prefH then row.preferredHeight = prefH end
            local height = tag:match('[^%w]height="([^"]+)"') or tag:match("[^%w]height='([^']+)'")
            if height then row.height = height end
            local width = tag:match('[^%w]width="([^"]+)"') or tag:match("[^%w]width='([^']+)'")
            if width then row.width = width end
        end
    end
end

function HUD.cachedSetAttribute(id, attr, value)
    if id == nil or attr == nil then return false end
    value = tostring(value)
    local row = HUD.attrCache[id]
    if not row then
        row = {}
        HUD.attrCache[id] = row
    end
    if row[attr] == value then return false end
    row[attr] = value
    HUD.rawUI.setAttribute(id, attr, value)
    if attr == 'active' then
        local on = (value:lower() ~= 'false' and value ~= '0')
        HUD.activeState[id] = on
        if hudScheduleBodyHeight then hudScheduleBodyHeight() end
    elseif attr == 'preferredHeight' then
        if hudScheduleBodyHeight then hudScheduleBodyHeight() end
    end
    return true
end

function HUD.cachedSetValue(id, value)
    value = tostring(value or '')
    if HUD.valueCache[id] == value then return false end
    HUD.valueCache[id] = value
    HUD.rawUI.setValue(id, value)
    local row = HUD.attrCache[id]
    if not row then
        row = {}
        HUD.attrCache[id] = row
    end
    row.text = value
    return true
end

function HUD.cachedAttr(id, attr, fallback)
    local row = HUD.attrCache and HUD.attrCache[id]
    if row and row[attr] ~= nil then return row[attr] end
    return fallback
end

function HUD.installUiWrap()
    if HUD.uiWrapped or not UI then return end
    -- TTS MoonSharp UI is userdata: members cannot be assigned. Shadow the
    -- global with a proxy table and keep the real API on HUD.rawUI.
    if HUD.rebuildColorKeys then HUD.rebuildColorKeys() end
    HUD.rawUI = UI
    HUD.rawSetXml = function(xml)
        HUD.resetAttrCacheFromXml(xml)
        return HUD.rawUI.setXml(xml)
    end
    HUD.rawSetAttribute = function(id, attr, value) return HUD.cachedSetAttribute(id, attr, value) end
    HUD.rawSetValue = function(id, value) return HUD.cachedSetValue(id, value) end
    HUD.rawGetAttribute = function(id, attr) return HUD.rawUI.getAttribute(id, attr) end
    HUD.rawGetValue = function(id) return HUD.rawUI.getValue(id) end
    HUD.uiProxy = {}
    setmetatable(HUD.uiProxy, {
        __index = function(_, key)
            if key == 'setXml' then
                return function(xml)
                    return HUD.rawSetXml(xml)
                end
            end
            if key == 'setAttribute' then
                return function(id, attr, value)
                    local wrote = HUD.cachedSetAttribute(id, attr, value)
                    if wrote then HUD.mirrorAttribute(id, attr, value) end
                end
            end
            if key == 'setValue' then
                return function(id, value)
                    local wrote = HUD.cachedSetValue(id, value)
                    if wrote then HUD.mirrorValue(id, value) end
                end
            end
            if key == 'getAttribute' then
                return function(id, attr)
                    local cached = HUD.cachedAttr(id, attr, nil)
                    if cached ~= nil then return cached end
                    return HUD.rawUI.getAttribute(id, attr)
                end
            end
            local member = HUD.rawUI[key]
            if type(member) == 'function' then
                return function(...)
                    return HUD.rawUI[key](...)
                end
            end
            return member
        end,
        __newindex = function(_, key, value)
            HUD.rawUI[key] = value
        end,
    })
    UI = HUD.uiProxy
    HUD.uiWrapped = true
end

function HUD.palette(theme)
    return HUD.themePalettes[theme] or HUD.themePalettes.medieval
end

function HUD.xmlButton(id, label, palKey, pal, height, onClick, tooltip, extra)
    extra = extra or ''
    tooltip = tooltip or ''
    return string.format(
        '<Button id="%s" fontSize="12" textColor="%s" colors="%s" preferredHeight="%d" flexibleHeight="0" onClick="%s" tooltip="%s"%s>%s</Button>',
        id, pal.textColor or '#FFFFFF', pal[palKey] or pal.btnMuted, height, onClick, tooltip, extra, label
    )
end

function HUD.xmlTargeting(prefix, pal)
    local x = function(id) return HUD.xid(prefix, id) end
    local ranks = {}
    for i = 1, 9 do
        ranks[#ranks + 1] = string.format(
            '<Button id="%s" fontSize="11" textColor="%s" colors="%s" preferredWidth="72" preferredHeight="30" flexibleHeight="0" onClick="onTargetRank_%d" tooltip="Select rank %d">%d</Button>',
            x('btnRank'..i), pal.textColor or '#FFFFFF', pal.btnRank, i, i, i
        )
    end
    local picks = {}
    for i = 1, 9 do
        picks[#picks + 1] = string.format(
            '<Button id="%s" text="—" fontSize="11" textColor="%s" colors="%s" preferredHeight="28" flexibleHeight="0" onClick="onBtnPick_%d" active="false" />',
            x('btnPick'..i), pal.textColor or '#FFFFFF', pal.btnPick, i
        )
    end
    return table.concat({
        '<Panel id="', x('pnlTarget'), '" color="#00000055" active="false" preferredHeight="142" flexibleHeight="0">',
        '<VerticalLayout spacing="3" padding="4 4 4 4" childAlignment="UpperCenter" childForceExpandHeight="false">',
        '<Text id="', x('txtTargetPrompt'), '" fontSize="11" color="', pal.accent, '" alignment="MiddleCenter" preferredHeight="32" flexibleHeight="0">Choose a rank:</Text>',
        '<GridLayout cellSize="72 30" spacing="3" childAlignment="MiddleCenter">',
        table.concat(ranks, ''),
        '<Button fontSize="11" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnDanger, '" preferredWidth="72" preferredHeight="30" flexibleHeight="0" onClick="onTargetCancel">x Cancel</Button>',
        '</GridLayout></VerticalLayout></Panel>',
        '<Panel id="', x('pnlTargetPlayer'), '" color="#00000055" active="false" preferredHeight="258" flexibleHeight="0">',
        '<VerticalLayout spacing="3" padding="4 4 4 4" childAlignment="UpperCenter" childForceExpandHeight="false">',
        '<Text id="', x('txtTargetPromptPlayer'), '" fontSize="11" color="', pal.accent, '" alignment="MiddleCenter" preferredHeight="40" flexibleHeight="0">Choose a player:</Text>',
        table.concat(picks, ''),
        '<Button fontSize="11" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnDanger, '" preferredHeight="28" flexibleHeight="0" onClick="onTargetCancel">x Cancel</Button>',
        '</VerticalLayout></Panel>',
    })
end

function HUD.xmlTools(prefix, pal)
    local x = function(id) return HUD.xid(prefix, id) end
    return table.concat({
        '<VerticalLayout id="', x('hudSec1'), '" spacing="3" preferredHeight="18" flexibleHeight="0" childForceExpandHeight="false">',
        '<HorizontalLayout spacing="6" preferredHeight="18" flexibleHeight="0">',
        '<Toggle id="', x('togDebug'), '" fontSize="9" color="#FF8888" onValueChanged="onDebugToggle" tooltip="Enable verbose console logging for testing. WARNING: the scripting console is visible to ALL players — do not use in real games as it reveals secret information like character choices.">🔧 Debug Logging (test only — spoils secrets!)</Toggle>',
        '</HorizontalLayout></VerticalLayout>',
        '<VerticalLayout id="', x('hudSec2'), '" spacing="3" preferredHeight="64" flexibleHeight="0" childForceExpandHeight="false">',
        '<HorizontalLayout spacing="6" preferredHeight="18" flexibleHeight="0">',
        '<Toggle id="', x('togAutoEnd'), '" fontSize="10" color="', pal.turn, '" onValueChanged="onAutoEndToggle" tooltip="Automatically end the current human player\'s turn after gathering when no legal actions, builds, character abilities, or district abilities remain.">Auto End When Done</Toggle>',
        '</HorizontalLayout>',
        '<HorizontalLayout spacing="6" preferredHeight="18" flexibleHeight="0">',
        '<Toggle id="', x('togTurnTimer'), '" fontSize="10" color="', pal.accent, '" onValueChanged="onTurnTimerToggle" tooltip="When enabled, humans get a countdown on character selection and on their turn. If time runs out the script auto-picks / auto-ends for them.">⏱ Turn Timer</Toggle>',
        '</HorizontalLayout>',
        '<HorizontalLayout spacing="4" preferredHeight="22" flexibleHeight="0">',
        '<Button id="', x('btnTimer30'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" preferredHeight="22" flexibleHeight="0" colors="', pal.btnMuted, '" onClick="onBtnTimerDur_30" tooltip="Set turn timer to 30 seconds">30s</Button>',
        '<Button id="', x('btnTimer60'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" preferredHeight="22" flexibleHeight="0" colors="', pal.btnPrimary, '" onClick="onBtnTimerDur_60" tooltip="Set turn timer to 60 seconds">60s</Button>',
        '<Button id="', x('btnTimer90'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" preferredHeight="22" flexibleHeight="0" colors="', pal.btnMuted, '" onClick="onBtnTimerDur_90" tooltip="Set turn timer to 90 seconds">90s</Button>',
        '<Button id="', x('btnTimer120'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" preferredHeight="22" flexibleHeight="0" colors="', pal.btnMuted, '" onClick="onBtnTimerDur_120" tooltip="Set turn timer to 2 minutes">2m</Button>',
        '</HorizontalLayout></VerticalLayout>',
        '<VerticalLayout id="', x('hudSec3'), '" spacing="3" flexibleHeight="0" childForceExpandHeight="false">',
        '<Button id="', x('btnBotsToggle'), '" fontSize="11" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnDistrict, '" preferredHeight="26" flexibleHeight="0" onClick="onBtnBotsToggle" active="false" tooltip="Show/hide computer player controls">🤖  Manage Bots  v</Button>',
        '<Panel id="', x('pnlBotsGame'), '" color="', pal.body, '" active="false" preferredHeight="206" flexibleHeight="0">',
        '<VerticalLayout spacing="3" padding="6 6 6 6" childAlignment="UpperCenter" childForceExpandHeight="false">',
        '<Text fontSize="9" color="', pal.accent, '" alignment="MiddleCenter" preferredHeight="16" flexibleHeight="0" horizontalOverflow="Overflow" verticalOverflow="Truncate">Toggle computer players:</Text>',
        '<HorizontalLayout spacing="3" preferredHeight="22" flexibleHeight="0">',
        '<Toggle id="', x('togBotG_Red'), '" fontSize="9" color="#FF6666" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">Red</Toggle>',
        '<Toggle id="', x('togBotG_Green'), '" fontSize="9" color="#66FF66" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">Green</Toggle>',
        '<Toggle id="', x('togBotG_Blue'), '" fontSize="9" color="#6699FF" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">Blue</Toggle>',
        '<Toggle id="', x('togBotG_White'), '" fontSize="9" color="white" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">White</Toggle>',
        '</HorizontalLayout>',
        '<HorizontalLayout spacing="3" preferredHeight="22" flexibleHeight="0">',
        '<Toggle id="', x('togBotG_Pink'), '" fontSize="9" color="#FF88CC" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">Pink</Toggle>',
        '<Toggle id="', x('togBotG_Yellow'), '" fontSize="9" color="#FFEE44" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">Yellow</Toggle>',
        '<Toggle id="', x('togBotG_Orange'), '" fontSize="9" color="#FFAA44" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">Orange</Toggle>',
        '<Toggle id="', x('togBotG_Purple'), '" fontSize="9" color="#CC88FF" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggleGame">Purple</Toggle>',
        '</HorizontalLayout>',
        '<Text fontSize="9" color="', pal.muted, '" alignment="MiddleCenter" preferredHeight="14" flexibleHeight="0" horizontalOverflow="Overflow" verticalOverflow="Truncate">Difficulty</Text>',
        '<HorizontalLayout spacing="3" preferredHeight="22" flexibleHeight="0">',
        '<Button id="', x('btnBotDiffEasyG'), '" fontSize="9" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredHeight="22" flexibleHeight="0" onClick="onBotDiffDefault" tooltip="Easy bots: looser play, more mistakes.">Easy</Button>',
        '<Button id="', x('btnBotDiffNormalG'), '" fontSize="9" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnPrimary, '" preferredHeight="22" flexibleHeight="0" onClick="onBotDiffDefault" tooltip="Normal bots: solid play with occasional slips.">Normal</Button>',
        '<Button id="', x('btnBotDiffHardG'), '" fontSize="9" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredHeight="22" flexibleHeight="0" onClick="onBotDiffDefault" tooltip="Hard bots: stronger heuristics, still beatable.">Hard</Button>',
        '</HorizontalLayout>',
        '<Text fontSize="9" color="', pal.muted, '" alignment="MiddleCenter" preferredHeight="14" flexibleHeight="0" horizontalOverflow="Overflow" verticalOverflow="Truncate">Per-bot (click)</Text>',
        '<HorizontalLayout spacing="3" preferredHeight="20" flexibleHeight="0">',
        '<Button id="', x('btnBotDiffG_Red'), '" fontSize="8" textColor="#FF6666" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle Red bot difficulty">R N</Button>',
        '<Button id="', x('btnBotDiffG_Green'), '" fontSize="8" textColor="#66FF66" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle Green bot difficulty">G N</Button>',
        '<Button id="', x('btnBotDiffG_Blue'), '" fontSize="8" textColor="#6699FF" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle Blue bot difficulty">B N</Button>',
        '<Button id="', x('btnBotDiffG_White'), '" fontSize="8" textColor="white" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle White bot difficulty">W N</Button>',
        '</HorizontalLayout>',
        '<HorizontalLayout spacing="3" preferredHeight="20" flexibleHeight="0">',
        '<Button id="', x('btnBotDiffG_Pink'), '" fontSize="8" textColor="#FF88CC" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle Pink bot difficulty">P N</Button>',
        '<Button id="', x('btnBotDiffG_Yellow'), '" fontSize="8" textColor="#FFEE44" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle Yellow bot difficulty">Y N</Button>',
        '<Button id="', x('btnBotDiffG_Orange'), '" fontSize="8" textColor="#FFAA44" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle Orange bot difficulty">O N</Button>',
        '<Button id="', x('btnBotDiffG_Purple'), '" fontSize="8" textColor="#CC88FF" colors="', pal.btnMuted, '" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycleGame" tooltip="Cycle Purple bot difficulty">U N</Button>',
        '</HorizontalLayout>',
        '<Toggle id="', x('togBotFlavorG'), '" fontSize="9" color="', pal.muted, '" preferredHeight="18" flexibleHeight="0" onValueChanged="onBotFlavorToggle" tooltip="Rare short in-theme bot chat lines. Off by default.">Flavor chat</Toggle>',
        '</VerticalLayout></Panel></VerticalLayout>',
    })
end

function HUD.xmlFeedback(prefix, pal)
    local x = function(id) return HUD.xid(prefix, id) end
    return table.concat({
        '<HorizontalLayout id="', x('hudSecFeedback'), '" spacing="4" preferredHeight="22" flexibleHeight="0" childForceExpandWidth="false">',
        '<Text fontSize="10" color="', pal.muted, '" preferredWidth="64" flexibleWidth="0" alignment="MiddleLeft" tooltip="Bug reports and feature ideas go to our GitHub Issues page.">Feedback:</Text>',
        '<Button id="', x('btnBugReport'), '" fontSize="9" textColor="#F5ECD7" colors="', pal.btnWarn, '" preferredHeight="22" flexibleHeight="0" flexibleWidth="1" onClick="onBtnBugReport" tooltip="Dump game state to Notebook + chat, then open our GitHub bug form (no tokens used).">🐛  Bug</Button>',
        '<Button id="', x('btnFeatureIdea'), '" fontSize="9" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnSecondary, '" preferredHeight="22" flexibleHeight="0" flexibleWidth="1" onClick="onBtnFeatureIdea" tooltip="Prepare a feature-idea draft in Notebook + chat, then open our GitHub feature form.">💡  Feature</Button>',
        '</HorizontalLayout>',
    })
end

function HUD.xmlActions(prefix, pal, compact)
    local x = function(id) return HUD.xid(prefix, id) end
    local h = compact and 28 or 32
    local fs = compact and 11 or 13
    local tc = pal.textColor or '#FFFFFF'
    return table.concat({
        string.format('<Button id="%s" fontSize="%d" textColor="%s" colors="%s" preferredHeight="36" flexibleHeight="0" onClick="onBtnStart" tooltip="Begin the game with the current setup options.">>  Start Game</Button>', x('btnStart'), fs, tc, pal.btnPrimary),
        string.format('<Button id="%s" fontSize="%d" textColor="%s" colors="%s" preferredHeight="36" flexibleHeight="0" onClick="onBtnReady" active="false" text="I\'ve Chosen My Character" tooltip="Drag your chosen character card into your hand zone first. Any unwanted cards go face-down to the center of the table. Then click this button to confirm."></Button>', x('btnReady'), fs, tc, pal.btnSecondary),
        string.format('<Button id="%s" fontSize="%d" textColor="%s" colors="%s" preferredHeight="%d" flexibleHeight="0" onClick="onBtnGold" active="false" tooltip="Take 2 gold coins as your resource action this turn. (Navigator: 4 gold)">💰  Take 2 Gold</Button>', x('btnGold'), fs, tc, pal.btnGold, h),
        string.format('<Button id="%s" fontSize="%d" textColor="%s" colors="%s" preferredHeight="%d" flexibleHeight="0" onClick="onBtnDraw" active="false" tooltip="Draw 2 district cards, keep 1, return 1 to the deck. (Navigator: draw 4, keep 2)">🃏  Draw 2 Cards</Button>', x('btnDraw'), fs, tc, pal.btnSecondary, h),
        string.format('<Button id="%s" text="✨  Use Ability" fontSize="12" textColor="%s" colors="%s" preferredHeight="%d" flexibleHeight="0" onClick="onBtnAbility" active="false" tooltip="Use your character\'s special ability. Each ability can only be used once per turn." />', x('btnAbility'), tc, pal.btnAbility, h),
        string.format('<Button id="%s" text="✨  Ability 2" fontSize="12" textColor="%s" colors="%s" preferredHeight="%d" flexibleHeight="0" onClick="onBtnAbility2" active="false" tooltip="Use your character\'s second ability option." />', x('btnAbility2'), tc, pal.btnAbility, h),
        string.format('<Button id="%s" text="🔨  Smithy: Pay 2g → Draw 3" fontSize="12" textColor="%s" colors="%s" preferredHeight="30" flexibleHeight="0" onClick="onBtnUniqueAbility" active="false" tooltip="Pay 2 gold to draw 3 district cards." />', x('btnUniqueAbility'), tc, pal.btnDistrict),
        string.format('<Button id="%s" text="🧪  Lab: Discard card → +2g" fontSize="12" textColor="%s" colors="%s" preferredHeight="30" flexibleHeight="0" onClick="onBtnDistrictLab" active="false" tooltip="Once per turn: drag a district card face-down onto the deck, then click to confirm and gain 2 gold." />', x('btnDistrictLab'), tc, pal.btnDistrict),
        string.format('<Button id="%s" text="🏛  Museum: Tuck card (+1pt)" fontSize="12" textColor="%s" colors="%s" preferredHeight="30" flexibleHeight="0" onClick="onBtnDistrictMuseum" active="false" tooltip="Once per turn: tuck a card from your hand under the Museum for +1 point at game end." />', x('btnDistrictMuseum'), tc, pal.btnDistrict),
        string.format('<Button id="%s" text="💥  Armory: Sacrifice → Destroy" fontSize="12" textColor="%s" colors="%s" preferredHeight="30" flexibleHeight="0" onClick="onBtnDistrictArmory" active="false" tooltip="Sacrifice the Armory to destroy any district in any opponent\'s city." />', x('btnDistrictArmory'), tc, pal.btnDistrict),
        string.format('<Button id="%s" fontSize="%d" textColor="%s" colors="%s" preferredHeight="%d" flexibleHeight="0" onClick="onBtnEnd" active="false" tooltip="End your turn. You must gather resources first. Return extra cards to deck if required.">⏭  End Turn</Button>', x('btnEnd'), fs, tc, pal.btnDanger, h),
    })
end

function HUD.buildCardXml(prefix, theme)
    local pal = HUD.palette(theme)
    local x = function(id) return HUD.xid(prefix, id) end
    return table.concat({
        '<!-- Floating Card HUD (', theme, ') -->',
        '<Panel id="', x('mainPanel'), '" width="270" height="30" rectAlignment="UpperRight" offsetXY="-10 -130" color="#00000000" raycastTarget="false" allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false">',
        '<Panel id="', x('mainHeader'), '" rectAlignment="UpperCenter" width="270" height="30" color="', pal.header, '" tooltip="Drag this bar to move the Citadels panel.">',
        '<HorizontalLayout spacing="3" padding="6 4 3 3" childForceExpandWidth="false" childForceExpandHeight="false">',
        '<Text fontSize="11" fontStyle="Bold" color="', pal.gold, '" alignment="MiddleLeft" preferredWidth="78" flexibleWidth="0">⚜  CITADELS</Text>',
        '<Text id="', x('txtHdrInfo'), '" fontSize="10" color="', pal.accent, '" alignment="MiddleLeft" flexibleWidth="1" resizeTextForBestFit="false">SETUP</Text>',
        '<Button id="', x('btnUiOpen'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredWidth="24" preferredHeight="24" flexibleWidth="0" onClick="onBtnUiOpen" tooltip="Open your UI picker (layout and theme, only for you).">UI</Button>',
        '<Button id="', x('btnHudCompact'), '" fontSize="12" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredWidth="22" preferredHeight="24" flexibleWidth="0" onClick="onBtnHudCompact" tooltip="Compact view: hide settings, feedback and bot controls (only for you).">v</Button>',
        '<Button id="', x('btnHudFull'), '" fontSize="12" textColor="', pal.textColor or '#FFFFFF', '" active="false" colors="', pal.btnMuted, '" preferredWidth="22" preferredHeight="24" flexibleWidth="0" onClick="onBtnHudFull" tooltip="Full view: show every control again (only for you).">^</Button>',
        '<Button id="', x('btnHudMin'), '" fontSize="13" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredWidth="22" preferredHeight="24" flexibleWidth="0" onClick="onBtnHudMin" tooltip="Collapse the panel to this title bar (only for you).">-</Button>',
        '<Button id="', x('btnHudRestore'), '" fontSize="13" textColor="', pal.textColor or '#FFFFFF', '" active="false" colors="', pal.btnPrimary, '" preferredWidth="22" preferredHeight="24" flexibleWidth="0" onClick="onBtnHudRestore" tooltip="Restore the panel (only for you).">+</Button>',
        '</HorizontalLayout></Panel>',
        '<Panel id="', x('mainBody'), '" rectAlignment="UpperCenter" offsetXY="0 -30" width="270" height="570" color="', pal.body, '">',
        '<VerticalLayout id="', x('mainRows'), '" childForceExpandHeight="false" spacing="3" padding="10 12 8 8" childAlignment="UpperCenter">',
        '<Text id="', x('txtPhase'), '" fontSize="12" color="', pal.phase, '" alignment="MiddleCenter" preferredHeight="18" flexibleHeight="0">Phase: SETUP</Text>',
        '<HorizontalLayout id="', x('hudRowRoundCrown'), '" spacing="4" preferredHeight="16" flexibleHeight="0">',
        '<Text id="', x('txtRound'), '" fontSize="11" color="', pal.muted, '" alignment="MiddleCenter">Round: —</Text>',
        '<Text id="', x('txtCrown'), '" fontSize="11" color="', pal.crown, '" alignment="MiddleCenter">Crown: —</Text>',
        '</HorizontalLayout>',
        '<Text id="', x('txtMode'), '" fontSize="10" color="', pal.accent, '" alignment="MiddleCenter" preferredHeight="16" flexibleHeight="0">Mode: —</Text>',
        '<Text id="', x('txtTurn'), '" fontSize="12" color="', pal.turn, '" alignment="MiddleCenter" preferredHeight="30" flexibleHeight="0">—</Text>',
        HUD.xmlActions(prefix, pal, false),
        '<Text id="', x('txtTurnTimer'), '" fontSize="12" color="', pal.accent, '" alignment="MiddleCenter" preferredHeight="20" flexibleHeight="0" active="false">⏱ —</Text>',
        HUD.xmlTools(prefix, pal),
        '<Text id="', x('txtGold'), '" fontSize="10" color="', pal.gold, '" alignment="MiddleCenter" preferredHeight="20" flexibleHeight="0">Gold: —</Text>',
        HUD.xmlTargeting(prefix, pal),
        '<Text id="', x('txtStatus'), '" fontSize="11" color="', pal.status, '" alignment="MiddleCenter" preferredHeight="40" flexibleHeight="0">Configure the Setup Hub, then press Start Game.</Text>',
        HUD.xmlFeedback(prefix, pal),
        '</VerticalLayout></Panel></Panel>',
    })
end

function HUD.buildRibbonXml(prefix, theme)
    local pal = HUD.palette(theme)
    local x = function(id) return HUD.xid(prefix, id) end
    local tc = pal.textColor or '#FFFFFF'
    return table.concat({
        '<!-- Top Command Ribbon (', theme, ') -->',
        '<Panel id="', x('ribbonPanel'), '" width="620" height="40" anchorMin="0.5 1" anchorMax="0.5 1" pivot="0.5 1" offsetXY="0 -86" color="#00000000" raycastTarget="false" allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false">',
        '<Panel id="', x('ribbonBar'), '" rectAlignment="UpperCenter" width="620" height="40" color="', pal.header, '" tooltip="Drag this bar to move the Citadels ribbon.">',
        '<HorizontalLayout spacing="4" padding="6 4 6 4" childForceExpandHeight="false" childForceExpandWidth="false">',
        '<Text id="', x('txtHdrInfo'), '" fontSize="10" fontStyle="Bold" color="', pal.gold, '" preferredWidth="92" flexibleWidth="0" alignment="MiddleLeft" horizontalOverflow="Overflow" verticalOverflow="Truncate">SETUP</Text>',
        '<Text id="', x('txtTurn'), '" fontSize="9" color="', pal.turn, '" preferredWidth="78" flexibleWidth="0" alignment="MiddleLeft" preferredHeight="32" flexibleHeight="0" horizontalOverflow="Overflow" verticalOverflow="Truncate">—</Text>',
        '<Text id="', x('txtTurnTimer'), '" fontSize="10" color="', pal.accent, '" preferredWidth="46" flexibleWidth="0" alignment="MiddleCenter" preferredHeight="32" flexibleHeight="0" horizontalOverflow="Overflow" verticalOverflow="Truncate" active="false">⏱ —</Text>',
        HUD.ribbonGoldXml(prefix, pal),
        '<Button id="', x('btnStart'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnPrimary, '" preferredWidth="48" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnStart" tooltip="Begin the game with the current setup options.">Start</Button>',
        '<Button id="', x('btnReady'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnSecondary, '" preferredWidth="44" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnReady" active="false" text="Ready" tooltip="Confirm your character selection."></Button>',
        '<Button id="', x('btnGold'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnGold, '" preferredWidth="40" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnGold" active="false" tooltip="Take 2 gold coins as your resource action this turn.">Gold</Button>',
        '<Button id="', x('btnDraw'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnSecondary, '" preferredWidth="40" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnDraw" active="false" tooltip="Draw district cards, keep some, return the rest.">Draw</Button>',
        '<Button id="', x('btnEnd'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnDanger, '" preferredWidth="36" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnEnd" active="false" tooltip="End your turn.">End</Button>',
        '<Button id="', x('btnAbility'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnAbility, '" preferredWidth="78" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnAbility" active="false" text="Ability" tooltip="Use your character ability." />',
        '<Button id="', x('btnAbility2'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnAbility, '" preferredWidth="72" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnAbility2" active="false" text="Ability 2" tooltip="Use your second ability option." />',
        '<Button id="', x('btnUniqueAbility'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnDistrict, '" preferredWidth="58" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnUniqueAbility" active="false" text="Smithy" tooltip="Smithy" />',
        '<Button id="', x('btnDistrictLab'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnDistrict, '" preferredWidth="44" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnDistrictLab" active="false" text="Lab" tooltip="Laboratory" />',
        '<Button id="', x('btnDistrictMuseum'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnDistrict, '" preferredWidth="62" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnDistrictMuseum" active="false" text="Museum" tooltip="Museum" />',
        '<Button id="', x('btnDistrictArmory'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnDistrict, '" preferredWidth="58" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnDistrictArmory" active="false" text="Armory" tooltip="Armory" />',
        '<Button id="', x('btnRibbonDrawer'), '" fontSize="11" textColor="', tc, '" colors="', pal.btnMuted, '" preferredWidth="24" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnRibbonDrawer" tooltip="Show or hide the scoreboard, bots, and tools (only for you).">v</Button>',
        '<Button id="', x('btnUiOpen'), '" fontSize="9" textColor="', tc, '" colors="', pal.btnMuted, '" preferredWidth="24" preferredHeight="30" flexibleHeight="0" flexibleWidth="0" onClick="onBtnUiOpen" tooltip="Open your UI picker (only for you).">UI</Button>',
        '</HorizontalLayout></Panel>',
        '<Panel id="', x('ribbonDrawer'), '" rectAlignment="UpperCenter" offsetXY="0 -42" width="620" height="220" color="', pal.body, '">',
        '<VerticalLayout spacing="3" padding="8 8 8 8" childAlignment="UpperCenter" childForceExpandHeight="false">',
        '<Text id="', x('txtPhase'), '" fontSize="11" color="', pal.phase, '" alignment="MiddleCenter" preferredHeight="16" flexibleHeight="0">Phase: SETUP</Text>',
        '<HorizontalLayout id="', x('hudRowRoundCrown'), '" spacing="4" preferredHeight="16" flexibleHeight="0">',
        '<Text id="', x('txtRound'), '" fontSize="10" color="', pal.muted, '" alignment="MiddleCenter">Round: —</Text>',
        '<Text id="', x('txtCrown'), '" fontSize="10" color="', pal.crown, '" alignment="MiddleCenter">Crown: —</Text>',
        '</HorizontalLayout>',
        '<Text id="', x('txtMode'), '" fontSize="10" color="', pal.accent, '" alignment="MiddleCenter" preferredHeight="16" flexibleHeight="0">Mode: —</Text>',
        '<Text id="', x('txtGold'), '" fontSize="10" color="', pal.gold, '" alignment="MiddleCenter" preferredHeight="20" flexibleHeight="0">Gold: —</Text>',
        '<Text id="', x('txtStatus'), '" fontSize="11" color="', pal.status, '" alignment="MiddleCenter" preferredHeight="32" flexibleHeight="0">Configure the Setup Hub, then press Start Game.</Text>',
        HUD.xmlTools(prefix, pal),
        HUD.xmlFeedback(prefix, pal),
        '</VerticalLayout></Panel></Panel>',
        '<Panel id="', x('pnlTargetPopup'), '" width="340" height="280" anchorMin="0.5 0.5" anchorMax="0.5 0.5" pivot="0.5 0.5" offsetXY="0 20" color="', pal.body, '" allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false" visibility="HudHidden">',
        '<VerticalLayout spacing="4" padding="8 8 8 8" childAlignment="UpperCenter" childForceExpandHeight="false">',
        '<Text fontSize="11" fontStyle="Bold" color="', pal.gold, '" alignment="MiddleCenter" preferredHeight="18" flexibleHeight="0">Choose a target</Text>',
        HUD.xmlTargeting(prefix, pal),
        '</VerticalLayout></Panel>',
    })
end

function HUD.buildPillXml(prefix, theme)
    local pal = HUD.palette(theme)
    local x = function(id) return HUD.xid(prefix, id) end
    return table.concat({
        '<!-- Minimalist Pill + Contextual Dock (', theme, ') -->',
        '<Panel id="', x('pillPanel'), '" width="340" height="36" anchorMin="0 1" anchorMax="0 1" pivot="0 1" offsetXY="1272 -86" color="#00000000" raycastTarget="false" allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false">',
        '<Panel id="', x('pillBar'), '" rectAlignment="UpperCenter" width="340" height="36" color="', pal.header, '" tooltip="Drag this pill to move it.">',
        '<HorizontalLayout spacing="4" padding="6 4 4 4" childForceExpandWidth="false" childForceExpandHeight="false">',
        '<Text id="', x('txtHdrInfo'), '" fontSize="11" fontStyle="Bold" color="', pal.gold, '" alignment="MiddleLeft" flexibleWidth="1">SETUP</Text>',
        '<Text id="', x('txtTurnTimer'), '" fontSize="11" color="', pal.accent, '" preferredWidth="70" flexibleWidth="0" alignment="MiddleCenter" horizontalOverflow="Overflow" verticalOverflow="Truncate" active="false">⏱ —</Text>',
        '<Button id="', x('btnPillExpand'), '" fontSize="11" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredWidth="28" preferredHeight="26" flexibleWidth="0" onClick="onBtnPillExpand" tooltip="Expand or collapse details (only for you).">v</Button>',
        '<Button id="', x('btnUiOpen'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredWidth="28" preferredHeight="26" flexibleWidth="0" onClick="onBtnUiOpen" tooltip="Open your UI picker (only for you).">UI</Button>',
        '</HorizontalLayout></Panel>',
        '<Panel id="', x('pillDock'), '" rectAlignment="UpperCenter" offsetXY="0 -38" width="340" height="130" color="', pal.body, '">',
        '<VerticalLayout spacing="3" padding="8 8 8 8" childAlignment="UpperCenter" childForceExpandHeight="false">',
        '<Text id="', x('txtPhase'), '" fontSize="11" color="', pal.phase, '" alignment="MiddleCenter" preferredHeight="16" flexibleHeight="0">Phase: SETUP</Text>',
        '<HorizontalLayout id="', x('hudRowRoundCrown'), '" spacing="4" preferredHeight="16" flexibleHeight="0">',
        '<Text id="', x('txtRound'), '" fontSize="10" color="', pal.muted, '" alignment="MiddleCenter">Round: —</Text>',
        '<Text id="', x('txtCrown'), '" fontSize="10" color="', pal.crown, '" alignment="MiddleCenter">Crown: —</Text>',
        '</HorizontalLayout>',
        '<Text id="', x('txtTurn'), '" fontSize="11" color="', pal.turn, '" alignment="MiddleCenter" preferredHeight="22" flexibleHeight="0">—</Text>',
        HUD.xmlActions(prefix, pal, true),
        HUD.xmlTargeting(prefix, pal),
        '<Panel id="', x('pillDetails'), '" color="#00000000" preferredHeight="280" flexibleHeight="0">',
        '<VerticalLayout spacing="3" childForceExpandHeight="false" childAlignment="UpperCenter">',
        '<Text id="', x('txtMode'), '" fontSize="10" color="', pal.accent, '" alignment="MiddleCenter" preferredHeight="16" flexibleHeight="0">Mode: —</Text>',
        '<Text id="', x('txtGold'), '" fontSize="10" color="', pal.gold, '" alignment="MiddleCenter" preferredHeight="20" flexibleHeight="0">Gold: —</Text>',
        '<Text id="', x('txtStatus'), '" fontSize="11" color="', pal.status, '" alignment="MiddleCenter" preferredHeight="36" flexibleHeight="0">Configure the Setup Hub, then press Start Game.</Text>',
        HUD.xmlTools(prefix, pal),
        HUD.xmlFeedback(prefix, pal),
        '</VerticalLayout></Panel>',
        '</VerticalLayout></Panel></Panel>',
    })
end

function HUD.buildPickerXml(prefix, theme)
    local pal = HUD.palette(theme)
    local x = function(id) return HUD.xid(prefix, id) end
    return table.concat({
        '<Panel id="', x('pnlUiPicker'), '" width="300" height="268" anchorMin="0.5 0.5" anchorMax="0.5 0.5" pivot="0.5 0.5" offsetXY="0 40" color="', pal.picker, '" allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false">',
        '<VerticalLayout spacing="6" padding="12 12 12 12" childAlignment="UpperCenter" childForceExpandHeight="false">',
        '<HorizontalLayout spacing="4" preferredHeight="26" flexibleHeight="0" childForceExpandWidth="false">',
        '<Text fontSize="14" fontStyle="Bold" color="', pal.gold, '" alignment="MiddleLeft" flexibleWidth="1">Your UI</Text>',
        '<Button id="', x('btnUiPickerClose'), '" fontSize="13" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredWidth="28" preferredHeight="26" flexibleWidth="0" flexibleHeight="0" onClick="onBtnUiPickerClose" tooltip="Dismiss this picker (only for you).">x</Button>',
        '</HorizontalLayout>',
        '<Text id="', x('txtUiBuild'), '" fontSize="9" color="', pal.muted, '" alignment="MiddleCenter" preferredHeight="14" flexibleHeight="0">', BUILD_LABEL, '</Text>',
        '<Text fontSize="10" color="', pal.muted, '" alignment="MiddleCenter" preferredHeight="28" flexibleHeight="0" resizeTextForBestFit="false">Pick a layout and theme. This only changes your view.</Text>',
        '<Text fontSize="10" fontStyle="Bold" color="', pal.accent, '" alignment="MiddleLeft" preferredHeight="16" flexibleHeight="0">Layout</Text>',
        '<HorizontalLayout spacing="4" preferredHeight="30" flexibleHeight="0">',
        '<Button id="', x('btnUiLayoutCard'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnPrimary, '" preferredHeight="30" flexibleHeight="0" onClick="onBtnUiLayoutCard" tooltip="Floating Card: draggable right-side panel.">Card</Button>',
        '<Button id="', x('btnUiLayoutRibbon'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredHeight="30" flexibleHeight="0" onClick="onBtnUiLayoutRibbon" tooltip="Top Command Ribbon: slim bar under the TTS toolbar.">Ribbon</Button>',
        '<Button id="', x('btnUiLayoutPill'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnMuted, '" preferredHeight="30" flexibleHeight="0" onClick="onBtnUiLayoutPill" tooltip="Minimalist Pill: compact status + contextual actions.">Pill</Button>',
        '</HorizontalLayout>',
        '<Text fontSize="10" fontStyle="Bold" color="', pal.accent, '" alignment="MiddleLeft" preferredHeight="16" flexibleHeight="0">Theme</Text>',
        '<HorizontalLayout spacing="4" preferredHeight="30" flexibleHeight="0">',
        '<Button id="', x('btnUiThemeMedieval'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" colors="', (theme == 'medieval') and pal.btnGold or pal.btnMuted, '" preferredHeight="30" flexibleHeight="0" onClick="onBtnUiThemeMedieval" tooltip="Medieval Thematic: dark oak, parchment, antique gold.">Medieval</Button>',
        '<Button id="', x('btnUiThemeModern'), '" fontSize="10" textColor="', pal.textColor or '#FFFFFF', '" colors="', (theme == 'modern') and pal.btnPrimary or pal.btnMuted, '" preferredHeight="30" flexibleHeight="0" onClick="onBtnUiThemeModern" tooltip="Modern Dark: slate panels with crisp accents.">Modern Dark</Button>',
        '</HorizontalLayout>',
        '<Button id="', x('btnUiPickerDone'), '" fontSize="12" textColor="', pal.textColor or '#FFFFFF', '" colors="', pal.btnPrimary, '" preferredHeight="30" flexibleHeight="0" onClick="onBtnUiPickerClose" tooltip="Close the picker and keep this layout.">Done</Button>',
        '</VerticalLayout></Panel>',
    })
end

function HUD.buildLayoutsXml()
    return table.concat({
        HUD.buildCardXml('', 'medieval'),
        HUD.buildCardXml('md_', 'modern'),
        HUD.buildRibbonXml('rb_', 'medieval'),
        HUD.buildRibbonXml('rbmd_', 'modern'),
        HUD.buildPillXml('pl_', 'medieval'),
        HUD.buildPillXml('plmd_', 'modern'),
        HUD.buildPickerXml('', 'medieval'),
        HUD.buildPickerXml('md_', 'modern'),
    })
end

function setupHubApplyTab()
    local chars = (HUD.setupTab ~= 'uniques')
    pcall(function()
        UI.setAttribute('paneCharacters', 'active', chars and 'true' or 'false')
        UI.setAttribute('pnlUniqueDist', 'active', chars and 'false' or 'true')
        UI.setAttribute('btnSetupTabChars', 'colors', chars and '#1B5A32|#2E8A4A|#123D22|#1B5A32' or '#3A2A1C|#5A4330|#24180F|#3A2A1C')
        UI.setAttribute('btnSetupTabUniques', 'colors', (not chars) and '#1B5A32|#2E8A4A|#123D22|#1B5A32' or '#3A2A1C|#5A4330|#24180F|#3A2A1C')
    end)
end

function setupHubShow(on)
    HUD.setupVisible = on and true or false
    if on then
        HUD.setupMinimized = false
        HUD.setDragShown('setupPanel', true)
        HUD.setDragShown('pnlSetupTab', false)
        HUD.setDragShown('pnlUqTab', false)
        setupHubApplyTab()
    else
        HUD.setDragShown('setupPanel', false)
        HUD.setDragShown('pnlSetupTab', false)
        HUD.setDragShown('pnlUqTab', false)
        pcall(function()
            UI.setAttribute('pnlUniqueDist', 'active', 'false')
        end)
    end
end

function onBtnSetupTabChars(player)
    HUD.setupTab = 'characters'
    setupHubApplyTab()
end

function onBtnSetupTabUniques(player)
    HUD.setupTab = 'uniques'
    setupHubApplyTab()
end

function hudApply()
    for _, variant in ipairs(HUD.LAYOUT_VARIANTS) do
        local shown = HUD.colorsWhere(function(c)
            local p = HUD.prefOf(c)
            return p.layout == variant.layout and p.theme == variant.theme
        end)
        HUD.setVis(variant.root, shown)
        if variant.layout == 'card' then
            local body = HUD.colorsWhere(function(c)
                local p = HUD.prefOf(c)
                return p.layout == 'card' and p.theme == variant.theme and not HUD.minimized[c]
            end)
            HUD.setVis(HUD.xid(variant.prefix, 'mainBody'), body)
            HUD.setVis(HUD.xid(variant.prefix, 'btnHudMin'), body)
            HUD.setVis(HUD.xid(variant.prefix, 'btnHudRestore'), HUD.colorsWhere(function(c)
                local p = HUD.prefOf(c)
                return p.layout == 'card' and p.theme == variant.theme and HUD.minimized[c]
            end))
            HUD.setVis(HUD.xid(variant.prefix, 'btnHudCompact'), HUD.colorsWhere(function(c)
                local p = HUD.prefOf(c)
                return p.layout == 'card' and p.theme == variant.theme and not HUD.compact[c]
            end))
            HUD.setVis(HUD.xid(variant.prefix, 'btnHudFull'), HUD.colorsWhere(function(c)
                local p = HUD.prefOf(c)
                return p.layout == 'card' and p.theme == variant.theme and HUD.compact[c]
            end))
            local full = HUD.colorsWhere(function(c)
                local p = HUD.prefOf(c)
                return p.layout == 'card' and p.theme == variant.theme and not HUD.compact[c]
            end)
            HUD.setVis(HUD.xid(variant.prefix, 'hudSec1'), full)
            HUD.setVis(HUD.xid(variant.prefix, 'hudSec2'), full)
            HUD.setVis(HUD.xid(variant.prefix, 'hudSec3'), full)
            HUD.setVis(HUD.xid(variant.prefix, 'hudSecFeedback'), full)
            HUD.setVis(HUD.xid(variant.prefix, 'txtMode'), full)
        elseif variant.layout == 'ribbon' then
            local targeting = hudIsActive('pnlTarget') or hudIsActive('pnlTargetPlayer')
            local playerTargeting = hudIsActive('pnlTargetPlayer')
            HUD.setVis(HUD.xid(variant.prefix, 'pnlTargetPopup'), targeting and shown or {})
            pcall(function()
                UI.setAttribute(HUD.xid(variant.prefix, 'pnlTargetPopup'), 'height', playerTargeting and '320' or '200')
            end)
            HUD.setVis(HUD.xid(variant.prefix, 'ribbonDrawer'), HUD.colorsWhere(function(c)
                local p = HUD.prefOf(c)
                return p.layout == 'ribbon' and p.theme == variant.theme and HUD.ribbonDrawer[c]
            end))
        elseif variant.layout == 'pill' then
            HUD.setVis(HUD.xid(variant.prefix, 'pillDetails'), HUD.colorsWhere(function(c)
                local p = HUD.prefOf(c)
                return p.layout == 'pill' and p.theme == variant.theme and HUD.pillExpanded[c]
            end))
        end
    end
    HUD.setVis('pnlUiPicker', HUD.colorsWhere(function(c)
        return HUD.pickerOpen[c] and HUD.prefOf(c).theme == 'medieval'
    end))
    HUD.setVis('md_pnlUiPicker', HUD.colorsWhere(function(c)
        return HUD.pickerOpen[c] and HUD.prefOf(c).theme == 'modern'
    end))
    if HUD.refreshBodyHeightForPrefix then
        HUD.refreshBodyHeightForPrefix('')
        HUD.refreshBodyHeightForPrefix('md_')
    end
    if HUD.refreshPillDock then HUD.refreshPillDock() end
    if HUD.refreshRibbonDrawer then HUD.refreshRibbonDrawer() end
    if HUD.refreshRibbonBar then HUD.refreshRibbonBar() end
    if HUD.refreshRibbonCompact then HUD.refreshRibbonCompact() end
end

function HUD.refreshPillDock()
    local h = 16 + 16 + 3 + 16 + 3 + 22
    local rows = {
        { 'btnStart', 36 }, { 'btnReady', 36 }, { 'btnGold', 32 }, { 'btnDraw', 32 },
        { 'btnAbility', 32 }, { 'btnAbility2', 32 }, { 'btnUniqueAbility', 30 },
        { 'btnDistrictLab', 30 }, { 'btnDistrictMuseum', 30 }, { 'btnDistrictArmory', 30 },
        { 'btnEnd', 32 },
    }
    for _, row in ipairs(rows) do
        if hudIsActive(row[1]) then h = h + row[2] + 3 end
    end
    local targetingRank = hudIsActive('pnlTarget')
    local targetingPlayer = hudIsActive('pnlTargetPlayer')
    if targetingRank then h = h + 145 end
    if targetingPlayer then h = h + 261 end
    local expanded = false
    for _, c in ipairs(HUD.COLORS) do
        if HUD.pillExpanded[c] and HUD.prefOf(c).layout == 'pill' then
            expanded = true
            break
        end
    end
    if expanded then
        local goldH = tonumber(HUD.cachedAttr('txtGold', 'preferredHeight', 20)) or 20
        local detailsH = goldH + 16 + 36 + 18 + 64 + 26 + 22 + 21
        if hudIsActive('pnlBotsGame') then detailsH = detailsH + 212 end
        pcall(function() UI.setAttribute('pl_pillDetails', 'preferredHeight', tostring(detailsH)) end)
        pcall(function() UI.setAttribute('plmd_pillDetails', 'preferredHeight', tostring(detailsH)) end)
        h = h + detailsH + 3
    end
    if h < 110 then h = 110 end
    if HUD.pillDockHeight ~= h then
        HUD.pillDockHeight = h
        pcall(function() UI.setAttribute('pl_pillDock', 'height', tostring(h)) end)
        pcall(function() UI.setAttribute('plmd_pillDock', 'height', tostring(h)) end)
    end
end

function HUD.ribbonGoldXml(prefix, pal)
    local x = function(id) return HUD.xid(prefix, id) end
    local bits = {
        '<Panel id="', x('txtRibbonGold'), '" preferredWidth="62" preferredHeight="32" flexibleWidth="0" flexibleHeight="0" color="#00000000">',
    }
    for _, c in ipairs(HUD.COLORS) do
        bits[#bits + 1] = '<Text id="' .. x('txtRibbonGold') .. c .. '" visibility="' .. c .. '" fontSize="9" color="' .. pal.gold .. '" alignment="MiddleCenter" horizontalOverflow="Overflow" verticalOverflow="Truncate">—</Text>'
    end
    bits[#bits + 1] = '</Panel>'
    return table.concat(bits)
end

function HUD.refreshRibbonCompact()
    local g = G or {}
    for _, c in ipairs(HUD.COLORS) do
        local line = '—'
        if g.gold then
            local cards = 0
            pcall(function()
                local p = Player[c]
                if p and p.getHandObjects then cards = #(p.getHandObjects() or {}) end
            end)
            line = tostring(g.gold[c] or 0) .. 'g · ' .. tostring(cards) .. 'c'
        end
        pcall(function() UI.setAttribute('rb_txtRibbonGold' .. c, 'text', line) end)
        pcall(function() UI.setAttribute('rbmd_txtRibbonGold' .. c, 'text', line) end)
        pcall(function() UI.setValue('rb_txtRibbonGold' .. c, line) end)
        pcall(function() UI.setValue('rbmd_txtRibbonGold' .. c, line) end)
    end
end

function HUD.forcedRibbonPrompt()
    -- Targeting, Blackmail Reveal/Pass, Wizard peek, and Abbot income use the
    -- floating popup or the ribbon bar. The drawer stays for scoreboard/tools.
    return false
end

function HUD.syncTargetingHud()
    if hudApply then pcall(hudApply) end
end

function HUD.refreshRibbonBar()
    local w = 560
    local extras = {
        { 'btnAbility', 82 }, { 'btnAbility2', 76 }, { 'btnUniqueAbility', 62 },
        { 'btnDistrictLab', 48 }, { 'btnDistrictMuseum', 66 }, { 'btnDistrictArmory', 62 },
    }
    for _, row in ipairs(extras) do
        if hudIsActive(row[1]) then w = w + row[2] + 4 end
    end
    if HUD.ribbonBarWidth ~= w then
        HUD.ribbonBarWidth = w
        local ws = tostring(w)
        pcall(function() UI.setAttribute('rb_ribbonPanel', 'width', ws) end)
        pcall(function() UI.setAttribute('rbmd_ribbonPanel', 'width', ws) end)
        pcall(function() UI.setAttribute('rb_ribbonBar', 'width', ws) end)
        pcall(function() UI.setAttribute('rbmd_ribbonBar', 'width', ws) end)
        pcall(function() UI.setAttribute('rb_ribbonDrawer', 'width', ws) end)
        pcall(function() UI.setAttribute('rbmd_ribbonDrawer', 'width', ws) end)
    end
end

function HUD.refreshRibbonDrawer()
    local goldH = tonumber(HUD.cachedAttr('txtGold', 'preferredHeight', 20)) or 20
    local h = 16 + 16 + 3 + 16 + 3 + goldH + 3 + 32
    h = h + 18 + 3 + 64 + 3 + 26 + 3 + 22
    if hudIsActive('pnlBotsGame') then h = h + 212 end
    if HUD.ribbonDrawerHeight ~= h then
        HUD.ribbonDrawerHeight = h
        pcall(function() UI.setAttribute('rb_ribbonDrawer', 'height', tostring(h)) end)
        pcall(function() UI.setAttribute('rbmd_ribbonDrawer', 'height', tostring(h)) end)
    end
    local drawerOpen = false
    for _, c in ipairs(HUD.COLORS) do
        if HUD.ribbonDrawer[c] and HUD.prefOf(c).layout == 'ribbon' then
            drawerOpen = true
            break
        end
    end
    local panelH = 40 + (drawerOpen and (h + 4) or 0)
    if HUD.ribbonPanelHeight ~= panelH then
        HUD.ribbonPanelHeight = panelH
        pcall(function() UI.setAttribute('rb_ribbonPanel', 'height', tostring(panelH)) end)
        pcall(function() UI.setAttribute('rbmd_ribbonPanel', 'height', tostring(panelH)) end)
    end
end

function hudRefreshPickerButtons(color)
    if not color then return end
    local p = HUD.prefOf(color)
    local prefix = (p.theme == 'modern') and 'md_' or ''
    local pal = HUD.palette(p.theme)
    local function paint(id, on, onKey)
        pcall(function()
            UI.setAttribute(prefix .. id, 'colors', on and pal[onKey] or pal.btnMuted)
        end)
    end
    paint('btnUiLayoutCard', p.layout == 'card', 'btnPrimary')
    paint('btnUiLayoutRibbon', p.layout == 'ribbon', 'btnPrimary')
    paint('btnUiLayoutPill', p.layout == 'pill', 'btnPrimary')
    paint('btnUiThemeMedieval', p.theme == 'medieval', 'btnGold')
    paint('btnUiThemeModern', p.theme == 'modern', 'btnPrimary')
end

function onBtnUiOpen(player)
    local c = player and player.color
    if not c then return end
    HUD.ensurePref(c)
    HUD.pickerOpen[c] = true
    hudApply()
    hudRefreshPickerButtons(c)
end

function onBtnUiPickerClose(player)
    local c = player and player.color
    if not c then return end
    HUD.pickerOpen[c] = false
    hudApply()
end

function HUD.setPref(player, key, value)
    local c = player and player.color
    if not c then return end
    local p = HUD.ensurePref(c)
    p[key] = value
    HUD.pickerOpen[c] = true
    hudApply()
    hudRefreshPickerButtons(c)
end

function onBtnUiLayoutCard(player) HUD.setPref(player, 'layout', 'card') end
function onBtnUiLayoutRibbon(player) HUD.setPref(player, 'layout', 'ribbon') end
function onBtnUiLayoutPill(player) HUD.setPref(player, 'layout', 'pill') end
function onBtnUiThemeMedieval(player) HUD.setPref(player, 'theme', 'medieval') end
function onBtnUiThemeModern(player) HUD.setPref(player, 'theme', 'modern') end

function onBtnRibbonDrawer(player)
    local c = player and player.color
    if not c then return end
    HUD.ribbonDrawer[c] = not HUD.ribbonDrawer[c]
    pcall(function()
        UI.setAttribute('rb_btnRibbonDrawer', 'text', HUD.ribbonDrawer[c] and '^' or 'v')
        UI.setAttribute('rbmd_btnRibbonDrawer', 'text', HUD.ribbonDrawer[c] and '^' or 'v')
    end)
    hudApply()
end

function onBtnPillExpand(player)
    local c = player and player.color
    if not c then return end
    HUD.pillExpanded[c] = not HUD.pillExpanded[c]
    pcall(function()
        UI.setAttribute('pl_btnPillExpand', 'text', HUD.pillExpanded[c] and '^' or 'v')
        UI.setAttribute('plmd_btnPillExpand', 'text', HUD.pillExpanded[c] and '^' or 'v')
    end)
    hudApply()
end

function hudOnPlayerSeated(player)
    local c = player and player.color
    if not c or c == '' then return end
    HUD.ensurePref(c)
    HUD.pickerOpen[c] = true
    hudApply()
end

function hudShowPickerForSeated()
    if not Player or not Player.getPlayers then
        for _, c in ipairs(HUD.COLORS) do HUD.ensurePref(c) end
        hudApply()
        return
    end
    local ok, players = pcall(function() return Player.getPlayers() end)
    if ok and players then
        for _, p in ipairs(players) do
            if p and p.color then
                HUD.ensurePref(p.color)
                if HUD.pickerOpen[p.color] == nil then HUD.pickerOpen[p.color] = true end
            end
        end
    end
    for _, c in ipairs(HUD.COLORS) do HUD.ensurePref(c) end
    hudApply()
end

HUD.installUiWrap()

-- ============================================================
--  UI — Two panels:
--    1. setupPanel  (Setup Hub: Characters | Unique Districts, hidden during game)
--    2. per-player HUD layouts (Floating Card / Top Ribbon / Pill) + UI picker
-- ============================================================

function buildUI()
    -- Build the rank-picker rows for manual mode dynamically
    -- Each rank row has 3 toggle buttons (only one can be active at a time)
    local rankRows = ''
    for rank=1,9 do
        local label = rank==9 and 'Rank 9 (opt):' or 'Rank '..rank..':'
        local btns  = ''
        for col=1,3 do
            local g    = RANKS[rank][col]
            local name = CHAR_NAME[g]
            local short = name:len()>9 and name:sub(1,8)..'' or name
            btns = btns .. string.format(
                '<Button id="mBtn_%d_%d" fontSize="9" textColor="#F5ECD7" '..
                'colors="#333355|#5555AA|#222244|#333355" '..
                'preferredHeight="26" onClick="onManualBtn">%s</Button>',
                rank, col, short
            )
        end
        rankRows = rankRows .. string.format(
            '<HorizontalLayout spacing="3" preferredHeight="28">'..
            '<Text fontSize="9" color="#AAAAAA" preferredWidth="68" alignment="MiddleRight">%s</Text>'..
            '%s</HorizontalLayout>',
            label, btns
        )
    end

    UI.setXml(string.format([[
<!-- ============================================================
     CITADELS UI
     setupPanel: shown only during SETUP phase
     mainPanel:  always visible during game
============================================================ -->

<!-- SETUP HUB: Characters + Unique Districts in one left-side panel -->
<Panel id="setupPanel"
       width="360" height="868"
       anchorMin="0 0.5" anchorMax="0 0.5"
       pivot="0 0.5"
       offsetXY="16 10"
       allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false"
       color="#2A1C12F5">

  <VerticalLayout spacing="4" padding="10 10 10 10" childAlignment="UpperCenter" childForceExpandHeight="false">

    <HorizontalLayout spacing="4" preferredHeight="28" flexibleHeight="0" childForceExpandWidth="false">
      <Text fontSize="15" fontStyle="Bold" color="#C8A45D"
            alignment="MiddleLeft" flexibleWidth="1">Setup Hub</Text>
      <Button id="btnMinimizeSetup" fontSize="13" textColor="#F5ECD7"
              colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
              preferredWidth="28" preferredHeight="28" flexibleWidth="0" flexibleHeight="0"
              onClick="onBtnMinimizeSetup" tooltip="Minimize / restore the Setup Hub">-</Button>
    </HorizontalLayout>
    <Text id="txtSetupBuild" fontSize="9" color="#C8B48A" alignment="MiddleLeft"
          preferredHeight="14" flexibleHeight="0">Build</Text>

    <HorizontalLayout spacing="4" preferredHeight="30" flexibleHeight="0">
      <Button id="btnSetupTabChars" fontSize="11" textColor="#F5ECD7"
              colors="#1B5A32|#2E8A4A|#123D22|#1B5A32"
              preferredHeight="30" flexibleHeight="0" onClick="onBtnSetupTabChars"
              tooltip="Character cast, scenarios, and computer players.">Characters</Button>
      <Button id="btnSetupTabUniques" fontSize="11" textColor="#F5ECD7"
              colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
              preferredHeight="30" flexibleHeight="0" onClick="onBtnSetupTabUniques"
              tooltip="Unique district presets and custom toggles.">Unique Districts</Button>
    </HorizontalLayout>

    <Panel id="paneCharacters" color="#00000000" preferredHeight="708" flexibleHeight="0">
    <VerticalLayout spacing="4" padding="0 0 0 0" childAlignment="UpperCenter" childForceExpandHeight="false">

    <Text fontSize="10" fontStyle="Bold" color="#E8C97A"
          alignment="MiddleCenter" preferredHeight="16" flexibleHeight="0">🤖 Computer Players</Text>
    <HorizontalLayout spacing="3" preferredHeight="22" flexibleHeight="0">
      <Toggle id="togBot_Red"    fontSize="9" color="#FF6666" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">Red</Toggle>
      <Toggle id="togBot_Green"  fontSize="9" color="#66FF66" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">Green</Toggle>
      <Toggle id="togBot_Blue"   fontSize="9" color="#6699FF" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">Blue</Toggle>
      <Toggle id="togBot_White"  fontSize="9" color="white"   preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">White</Toggle>
    </HorizontalLayout>
    <HorizontalLayout spacing="3" preferredHeight="22" flexibleHeight="0">
      <Toggle id="togBot_Pink"   fontSize="9" color="#FF88CC" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">Pink</Toggle>
      <Toggle id="togBot_Yellow" fontSize="9" color="#FFEE44" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">Yellow</Toggle>
      <Toggle id="togBot_Orange" fontSize="9" color="#FFAA44" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">Orange</Toggle>
      <Toggle id="togBot_Purple" fontSize="9" color="#CC88FF" preferredHeight="22" flexibleHeight="0" onValueChanged="onBotToggle">Purple</Toggle>
    </HorizontalLayout>
    <Text fontSize="9" color="#C8B48A" alignment="MiddleCenter" preferredHeight="14" flexibleHeight="0" horizontalOverflow="Overflow" verticalOverflow="Truncate">Default bot difficulty</Text>
    <HorizontalLayout spacing="3" preferredHeight="22" flexibleHeight="0">
      <Button id="btnBotDiffEasy" fontSize="10" textColor="#F5ECD7" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="22" flexibleHeight="0" onClick="onBotDiffDefault" tooltip="Easy bots: looser play, more mistakes.">Easy</Button>
      <Button id="btnBotDiffNormal" fontSize="10" textColor="#F5ECD7" colors="#1B5A32|#2E8A4A|#123D22|#1B5A32" preferredHeight="22" flexibleHeight="0" onClick="onBotDiffDefault" tooltip="Normal bots: solid play with occasional slips.">Normal</Button>
      <Button id="btnBotDiffHard" fontSize="10" textColor="#F5ECD7" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="22" flexibleHeight="0" onClick="onBotDiffDefault" tooltip="Hard bots: stronger heuristics, still beatable.">Hard</Button>
    </HorizontalLayout>
    <Text fontSize="9" color="#C8B48A" alignment="MiddleCenter" preferredHeight="14" flexibleHeight="0" horizontalOverflow="Overflow" verticalOverflow="Truncate">Per-bot difficulty (click to cycle)</Text>
    <HorizontalLayout spacing="3" preferredHeight="20" flexibleHeight="0">
      <Button id="btnBotDiff_Red" fontSize="8" textColor="#FF6666" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle Red bot difficulty">R N</Button>
      <Button id="btnBotDiff_Green" fontSize="8" textColor="#66FF66" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle Green bot difficulty">G N</Button>
      <Button id="btnBotDiff_Blue" fontSize="8" textColor="#6699FF" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle Blue bot difficulty">B N</Button>
      <Button id="btnBotDiff_White" fontSize="8" textColor="white" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle White bot difficulty">W N</Button>
    </HorizontalLayout>
    <HorizontalLayout spacing="3" preferredHeight="20" flexibleHeight="0">
      <Button id="btnBotDiff_Pink" fontSize="8" textColor="#FF88CC" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle Pink bot difficulty">P N</Button>
      <Button id="btnBotDiff_Yellow" fontSize="8" textColor="#FFEE44" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle Yellow bot difficulty">Y N</Button>
      <Button id="btnBotDiff_Orange" fontSize="8" textColor="#FFAA44" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle Orange bot difficulty">O N</Button>
      <Button id="btnBotDiff_Purple" fontSize="8" textColor="#CC88FF" colors="#3A2A1C|#5A4330|#24180F|#3A2A1C" preferredHeight="20" flexibleHeight="0" onClick="onBotDiffCycle" tooltip="Cycle Purple bot difficulty">U N</Button>
    </HorizontalLayout>
    <Toggle id="togBotFlavor" fontSize="9" color="#C8B48A" preferredHeight="18" flexibleHeight="0" onValueChanged="onBotFlavorToggle" tooltip="Rare short in-theme bot chat lines. Off by default.">Bot flavor chat</Toggle>

    <HorizontalLayout spacing="4" preferredHeight="32" flexibleHeight="0">
      <Button id="btnModeScenario" fontSize="11" textColor="#F5ECD7"
              colors="#1B5A32|#2E8A4A|#123D22|#1B5A32"
              preferredHeight="32" flexibleHeight="0" onClick="onModeScenario"
                tooltip="Choose from preset character combinations.">Scenario</Button>
      <Button id="btnModeRandom" fontSize="11" textColor="#F5ECD7"
              colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
              preferredHeight="32" flexibleHeight="0" onClick="onModeRandom"
                tooltip="Randomly select 8 characters each round.">Random</Button>
      <Button id="btnModeManual" fontSize="11" textColor="#F5ECD7"
              colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
              preferredHeight="32" flexibleHeight="0" onClick="onModeManual"
                tooltip="Hand-pick each character for each rank slot.">Manual</Button>
    </HorizontalLayout>

    <Panel id="paneScenario" color="#00000000" preferredHeight="370" flexibleHeight="0">
      <VerticalLayout spacing="3" padding="0 0 0 0" childAlignment="UpperCenter" childForceExpandHeight="false">

        <Text fontSize="11" color="#E8C97A" alignment="MiddleCenter" preferredHeight="18" flexibleHeight="0">
          Select a scenario:
        </Text>

        <Button id="btnScen0" fontSize="10" textColor="#F5ECD7"
                colors="#1B5A32|#2E8A4A|#123D22|#1B5A32"
                preferredHeight="26" flexibleHeight="0" onClick="onScenBtn">
          First Game
        </Button>
        <Button id="btnScen1" fontSize="10" textColor="#F5ECD7"
                colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
                preferredHeight="26" flexibleHeight="0" onClick="onScenBtn">
          Ambitious Aristocrats
        </Button>
        <Button id="btnScen2" fontSize="10" textColor="#F5ECD7"
                colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
                preferredHeight="26" flexibleHeight="0" onClick="onScenBtn">
          Cunning Agents
        </Button>
        <Button id="btnScen3" fontSize="10" textColor="#F5ECD7"
                colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
                preferredHeight="26" flexibleHeight="0" onClick="onScenBtn">
          Devious Dignitaries
        </Button>
        <Button id="btnScen4" fontSize="10" textColor="#F5ECD7"
                colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
                preferredHeight="26" flexibleHeight="0" onClick="onScenBtn">
          Illustrious Emissaries
        </Button>
        <Button id="btnScen5" fontSize="10" textColor="#F5ECD7"
                colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
                preferredHeight="26" flexibleHeight="0" onClick="onScenBtn">
          Tenacious Delegates
        </Button>
        <Button id="btnScen6" fontSize="10" textColor="#F5ECD7"
                colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
                preferredHeight="26" flexibleHeight="0" onClick="onScenBtn">
          Vicious Nobles
        </Button>

        <Text id="txtScenDesc" fontSize="10" color="#F3E6C8"
              alignment="MiddleCenter" preferredHeight="32" flexibleHeight="0"
              resizeTextForBestFit="false">
          The recommended introductory cast.
        </Text>

        <Text id="txtScenCast" fontSize="10" color="#9BE7B0"
              alignment="MiddleLeft" preferredHeight="140" flexibleHeight="0"
              resizeTextForBestFit="false">
        </Text>

        <Toggle id="togRank9Scenario" fontSize="10" color="white"
                preferredHeight="24" flexibleHeight="0" onValueChanged="onTogRank9Scenario">
          Include Rank 9
        </Toggle>

        <Text id="txtRank9HintScenario" fontSize="9" color="#C8B48A" alignment="MiddleCenter"
              preferredHeight="20" flexibleHeight="0" resizeTextForBestFit="false">
          2p skips Rank 9 unless the override is on.
        </Text>

      </VerticalLayout>
    </Panel>

    <Panel id="paneRandom" color="#00000000" preferredHeight="300" flexibleHeight="0" active="false">
      <VerticalLayout spacing="6" padding="4 4 4 4" childAlignment="UpperCenter" childForceExpandHeight="false">
        <Text fontSize="12" color="#F3E6C8" alignment="MiddleCenter" preferredHeight="60" flexibleHeight="0"
              resizeTextForBestFit="false">
          One random character per rank will be chosen when the game starts.
        </Text>
        <Toggle id="togRank9Random" fontSize="11" color="white" preferredHeight="30" flexibleHeight="0"
                onValueChanged="onTogRank9Random">
          Include Rank 9
        </Toggle>
        <Text id="txtRank9HintRandom" fontSize="10" color="#C8B48A" alignment="MiddleCenter" preferredHeight="50" flexibleHeight="0"
              resizeTextForBestFit="false">
          Rank 9 is always included in 3- and 8-player games. 2p skips it unless overridden.
        </Text>
      </VerticalLayout>
    </Panel>

    <Panel id="paneManual" color="#00000000" preferredHeight="300" flexibleHeight="0" active="false">
      <VerticalLayout spacing="2" padding="2 2 2 2" childAlignment="UpperCenter" childForceExpandHeight="false">
        <Text fontSize="10" color="#E8C97A" alignment="MiddleCenter" preferredHeight="18" flexibleHeight="0">
          Pick one character per rank:
        </Text>
        %s
        <Toggle id="togRank9Manual" fontSize="10" color="white" preferredHeight="24" flexibleHeight="0"
                onValueChanged="onTogRank9Manual">
          Include Rank 9
        </Toggle>
        <Text id="txtManualValid" fontSize="10" color="#FF8888"
              alignment="MiddleCenter" preferredHeight="20" flexibleHeight="0">
        </Text>
      </VerticalLayout>
    </Panel>

    </VerticalLayout>
    </Panel>

    <Panel id="pnlUniqueDist" color="#00000000" preferredHeight="560" flexibleHeight="0" active="false">
    <VerticalLayout spacing="4" padding="0 0 0 0" childAlignment="UpperCenter" childForceExpandHeight="false">

    <HorizontalLayout spacing="4" preferredHeight="30" flexibleHeight="0">
      <Button id="btnUqScenario" fontSize="10" textColor="#F5ECD7"
              colors="#1B5A32|#2E8A4A|#123D22|#1B5A32"
              preferredHeight="30" flexibleHeight="0" onClick="onUqModeScenario"
                tooltip="Use the recommended unique districts for the chosen scenario.">Scenario</Button>
      <Button id="btnUqCustom" fontSize="10" textColor="#F5ECD7"
              colors="#3A2A1C|#5A4330|#24180F|#3A2A1C"
              preferredHeight="30" flexibleHeight="0" onClick="onUqModeCustom"
                tooltip="Manually pick which unique districts to include.">Custom</Button>
      <Button id="btnUqAll" fontSize="10" textColor="#F5ECD7"
              colors="#6B1010|#AA2222|#500000|#6B1010"
              preferredHeight="30" flexibleHeight="0" onClick="onUqModeAll"
                tooltip="Include all 30 unique districts. Warning: some may not be balanced together.">All 30 ⚠</Button>
    </HorizontalLayout>

    <Text id="txtUqDesc" fontSize="10" color="#F3E6C8"
          alignment="MiddleCenter" preferredHeight="40" flexibleHeight="0"
          resizeTextForBestFit="false">Use unique districts from selected scenario.</Text>

    <Toggle id="togRandomizeUniques" fontSize="10" color="white"
            preferredHeight="26" flexibleHeight="0" onValueChanged="onTogRandomizeUniques"
            tooltip="Ignore the list above and use 14 random unique districts from the full 30-card set.">
      Randomize uniques (14 random)
    </Toggle>

    <Panel id="pnlUqToggles" color="#00000000" preferredHeight="400" flexibleHeight="0" active="false">
      <VerticalLayout spacing="1" padding="2 2 2 2" childAlignment="UpperCenter" childForceExpandHeight="false">
        <Text fontSize="9" color="#C8B48A" alignment="MiddleCenter" preferredHeight="14" flexibleHeight="0">
          Toggle which unique districts to include:
        </Text>
        <Text id="txtUqCount" fontSize="9" color="#C8A45D"
              alignment="MiddleCenter" preferredHeight="14" flexibleHeight="0">Selected: 0 / 30</Text>
        <HorizontalLayout spacing="4" padding="0 0 0 0" childAlignment="UpperCenter"
                          preferredHeight="360" flexibleHeight="0" childForceExpandHeight="false">
          <VerticalLayout spacing="1" padding="0 0 0 0" childAlignment="UpperCenter"
                          flexibleWidth="1" childForceExpandHeight="false">
        <Toggle id="uq_Armory" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Armory (cost 3, military): Destroy one of your own districts to destroy any district in another city.">Armory</Toggle>
        <Toggle id="uq_Basilica" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Basilica (cost 4, religious): Score +1 for each odd-cost district in your city at game end.">Basilica</Toggle>
        <Toggle id="uq_Capitol" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Capitol (cost 5, noble): Score +3 once if you have 3+ districts of the same type. Haunted Quarter can count toward that type.">Capitol</Toggle>
        <Toggle id="uq_Dragon_Gate" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Dragon Gate (cost 6, unique): Worth 6 pts + 2 bonus points at end.">Dragon Gate</Toggle>
        <Toggle id="uq_Factory" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Factory (cost 5, unique): Pay 1 less gold to build other unique districts.">Factory</Toggle>
        <Toggle id="uq_Framework" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Framework (cost 3, unique): Destroy Framework to build a district for free. This still counts toward your building limit.">Framework</Toggle>
        <Toggle id="uq_Gold_Mine" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Gold Mine (cost 6, unique): When you choose Take Gold, gain 1 extra gold.">Gold Mine</Toggle>
        <Toggle id="uq_Great_Wall" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Great Wall (cost 6, unique): Rank 8 pays +1 gold to use its ability on any other district in your city.">Great Wall</Toggle>
        <Toggle id="uq_Haunted_Quarter" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Haunted Quarter (cost 2, unique): At game end, counts as any 1 district type. If counted as non-unique, it stops being unique.">Haunted Qtr</Toggle>
        <Toggle id="uq_Imperial_Treasury" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Imperial Treasury (cost 5, unique): Score +1 per gold you have at end of game.">Imp. Treasury</Toggle>
        <Toggle id="uq_Ivory_Tower" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Ivory Tower (cost 5, unique): Score +5 if this is your only unique district. Haunted Quarter can count as non-unique.">Ivory Tower</Toggle>
        <Toggle id="uq_Keep" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Keep (cost 3, unique): Rank 8 (Warlord, Diplomat, Marshal) cannot use its ability on the Keep.">Keep</Toggle>
        <Toggle id="uq_Laboratory" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Laboratory (cost 5, unique): Once per turn, discard a card to gain 2 gold.">Laboratory</Toggle>
        <Toggle id="uq_Library" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Library (cost 6, unique): When drawing cards, keep all of them. With Observatory, draw 3 and keep all 3.">Library</Toggle>
        <Toggle id="uq_Map_Room" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Map Room (cost 5, unique): Score +1 per district card in your hand at game end.">Map Room</Toggle>
          </VerticalLayout>
          <VerticalLayout spacing="1" padding="0 0 0 0" childAlignment="UpperCenter"
                          flexibleWidth="1">
        <Toggle id="uq_Monument" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Monument (cost 4, unique): Cannot be built if you already have 5+ districts. Counts as 2 districts toward completing your city.">Monument</Toggle>
        <Toggle id="uq_Museum" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Museum (cost 4, unique): Once per turn, tuck a card under — score +1 per tucked card.">Museum</Toggle>
        <Toggle id="uq_Necropolis" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Necropolis (cost 5, unique): Build this for free by destroying one of your own districts.">Necropolis</Toggle>
        <Toggle id="uq_Observatory" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Observatory (cost 4, unique): When drawing cards, draw 3 instead of 2. With Library, draw 3 and keep all 3.">Observatory</Toggle>
        <Toggle id="uq_Park" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Park (cost 6, unique): At end of your turn, if hand is empty draw 2 cards.">Park</Toggle>
        <Toggle id="uq_Poor_House" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Poor House (cost 4, unique): At the end of your turn, if you have 0 gold, gain 1 gold.">Poor House</Toggle>
        <Toggle id="uq_Quarry" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Quarry (cost 5, unique): May build duplicate copies of any district, including other unique districts.">Quarry</Toggle>
        <Toggle id="uq_School_of_Magic" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="School of Magic (cost 6, unique): Counts as any district type for income.">School/Magic</Toggle>
        <Toggle id="uq_Secret_Vault" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Secret Vault (cost 3, unique): Score 3 pts. Keep this card in hand — never plays to the table.">Secret Vault</Toggle>
        <Toggle id="uq_Smithy" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Smithy (cost 5, unique): Once per turn, pay 2 gold to draw 3 cards.">Smithy</Toggle>
        <Toggle id="uq_Statue" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Statue (cost 3, unique): Score +5 if you hold the crown at end of game.">Statue</Toggle>
        <Toggle id="uq_Thieves_Den" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Thieves' Den (cost 6, unique): Pay for any district using cards instead of gold (1 card = 1 gold).">Thieves' Den</Toggle>
        <Toggle id="uq_Theater" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Theater (cost 6, unique): After selection, you may exchange a character card with another player.">Theater</Toggle>
        <Toggle id="uq_Wishing_Well" fontSize="9" color="white" preferredHeight="20" flexibleHeight="0" onValueChanged="onUniqueToggle"
                tooltip="Wishing Well (cost 5, unique): Score +1 per unique district in your city at game end, including the Wishing Well.">Wishing Well</Toggle>
          </VerticalLayout>
        </HorizontalLayout>
      </VerticalLayout>
    </Panel>

    </VerticalLayout>
    </Panel>

    <Button id="btnStartHub" fontSize="13" textColor="#F5ECD7"
            colors="#1B5A32|#2E8A4A|#123D22|#1B5A32"
            preferredHeight="34" flexibleHeight="0" onClick="onBtnStart"
            tooltip="Begin the game with the current setup options.">
      >  Start Game
    </Button>

  </VerticalLayout>
</Panel>

<!-- MINIMIZED TAB: Setup Hub — bottom-left, hidden by default.
     x starts at 70 so the tab clears TTS 2.0's bottom-left chat bubble (~0-60 px). -->
<Panel id="pnlSetupTab"
       anchorMin="0 0" anchorMax="0 0"
       pivot="0 0"
       offsetMin="70 10" offsetMax="310 54"
       allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false"
       color="#2A1C12F5" active="true" scale="0 0 0" raycastTarget="false">
  <HorizontalLayout spacing="4" padding="8 6 8 6" childAlignment="MiddleLeft" childForceExpandHeight="false">
    <Text fontSize="13" fontStyle="Bold" color="#C8A45D"
          alignment="MiddleLeft" flexibleWidth="1">Setup Hub</Text>
    <Button id="btnRestoreSetup" fontSize="14" textColor="#F5ECD7"
            colors="#1B5A32|#2E8A4A|#123D22|#1B5A32"
            preferredWidth="44" preferredHeight="36" flexibleHeight="0"
            onClick="onBtnMinimizeSetup" tooltip="Restore the Setup Hub">^</Button>
  </HorizontalLayout>
</Panel>

<!-- Legacy unique-districts tab kept inactive so old restore IDs stay valid. -->
<Panel id="pnlUqTab"
       anchorMin="0 0" anchorMax="0 0"
       pivot="0 0"
       offsetMin="70 62" offsetMax="310 106"
       allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false"
       color="#2A1C12F5" active="true" scale="0 0 0" raycastTarget="false">
  <HorizontalLayout spacing="4" padding="8 6 8 6" childAlignment="MiddleLeft" childForceExpandHeight="false">
    <Text fontSize="13" fontStyle="Bold" color="#C8A45D"
          alignment="MiddleLeft" flexibleWidth="1">Unique Districts</Text>
    <Button id="btnRestoreUq" fontSize="14" textColor="#F5ECD7"
            colors="#1B5A32|#2E8A4A|#123D22|#1B5A32"
            preferredWidth="44" preferredHeight="36" flexibleHeight="0"
            onClick="onBtnMinimizeUq" tooltip="Restore Unique Districts">^</Button>
  </HorizontalLayout>
</Panel>

<!-- SCOREBOARD PANEL (shown at game end) -->
<Panel id="pnlScoreboard"
       width="480" height="600"
       anchorMin="0.5 0.5" anchorMax="0.5 0.5"
       pivot="0.5 0.5"
       offsetMin="-240 -300" offsetMax="240 300"
       allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false"
       color="#0a0a1aF0" active="true" scale="0 0 0" raycastTarget="false">
  <VerticalLayout spacing="6" padding="14 14 14 14" childAlignment="UpperCenter">

    <HorizontalLayout spacing="4" preferredHeight="32">
      <Text fontSize="17" fontStyle="Bold" color="#FFD700"
            alignment="MiddleLeft" flexibleWidth="1">🏆  FINAL SCORES</Text>
      <Button id="btnScoreReset" fontSize="11" textColor="#F5ECD7"
              colors="#6B4F1B|#AE8C27|#5A4014|#6B4F1B"
              preferredWidth="132" preferredHeight="32"
              onClick="onBtnResetGame"
              tooltip="Host only: soft reset to Workshop-load homes — empties stash bag (unused cast), unmerges uniques, reseats objects to onLoad positions, clears hands/gold. Not a Save Game / Workshop reload.">↺ Reset Table</Button>
      <Button id="btnCloseScore" fontSize="13" textColor="#F5ECD7"
              colors="#4A4A4A|#777777|#2A2A2A|#4A4A4A"
              preferredWidth="32" preferredHeight="32"
              onClick="onBtnCloseScore" tooltip="Close scoreboard">x</Button>
    </HorizontalLayout>

    <Text id="txtScoreWinner" fontSize="13" fontStyle="Bold" color="#44FF88"
          alignment="MiddleCenter" preferredHeight="26">—</Text>

    <Panel color="#FFFFFF22" preferredHeight="2" />

    <Text id="txtScoreBody" fontSize="11" color="#DDDDDD"
          alignment="UpperLeft" resizeTextForBestFit="false"
          horizontalOverflow="Wrap" preferredHeight="400">—</Text>

    <Button id="btnReloadWorkshop" fontSize="12" textColor="#F5ECD7"
            colors="#1A5276|#2E86C1|#154360|#1A5276"
            preferredHeight="40" onClick="onBtnReloadWorkshop"
            tooltip="Host only: shows how to reload this mod fresh from the Steam Workshop (recommended for a clean new game).">↻  Reload Workshop Mod</Button>

    <Button id="btnCloseScore2" fontSize="12" textColor="#F5ECD7"
            colors="#922B21|#E74C3C|#641E16|#922B21"
            preferredHeight="36" onClick="onBtnCloseScore"
              tooltip="Close the scoreboard">x  Close Scoreboard</Button>

  </VerticalLayout>
</Panel>

<!-- SELECTION CONFIRM POPUP
     Shown to ONE player (visibility set at runtime) when they drop a pool
     character card into their hand or onto their player area. Buttons carry
     their own text; no Text element overlaps them. -->
<Panel id="pnlSelConfirm"
       width="420" height="150"
       anchorMin="0.5 0.5" anchorMax="0.5 0.5"
       pivot="0.5 0.5"
       offsetMin="-210 40" offsetMax="210 190"
       allowDragging="true" restrictDraggingToParentBounds="true" returnToOriginalPositionWhenReleased="false"
       color="#0a0a1aF0" active="true" visibility="HudHidden">
  <VerticalLayout spacing="8" padding="14 14 12 12" childAlignment="UpperCenter">
    <Text fontSize="15" fontStyle="Bold" color="#FFD700"
          alignment="MiddleCenter" preferredHeight="24">Choose this character?</Text>
    <Text id="txtSelConfirm" fontSize="12" color="#DDDDDD"
          alignment="MiddleCenter" horizontalOverflow="Wrap" preferredHeight="40">—</Text>
    <HorizontalLayout spacing="10" preferredHeight="40">
      <Button id="btnSelConfirmYes" fontSize="13" textColor="#F5ECD7"
              colors="#1B6B3A|#27AE60|#145A32|#1B6B3A"
              preferredHeight="40" onClick="onSelConfirmYes"
              tooltip="Lock in this character card as your choice (same as the side-panel confirm button).">Yes, choose it</Button>
      <Button id="btnSelConfirmNo" fontSize="13" textColor="#F5ECD7"
              colors="#922B21|#E74C3C|#641E16|#922B21"
              preferredHeight="40" onClick="onSelConfirmNo"
              tooltip="Keep deciding. Drop another character card into your hand or area, or use the side-panel button later.">No, not yet</Button>
    </HorizontalLayout>
  </VerticalLayout>
</Panel>

<!-- HUD layouts are appended from HUD.buildLayoutsXml() -->
]], rankRows) .. (HUD.buildLayoutsXml and HUD.buildLayoutsXml() or ''))
    pcall(function() UI.setValue('txtSetupBuild', BUILD_LABEL) end)

    -- Populate the initial scenario cast display
    refreshScenarioDisplay()
    refreshManualButtons()
    refreshManualValidation()
    if hudScheduleBodyHeight then hudScheduleBodyHeight() end
end

-- ============================================================
--  UI HELPERS
-- ============================================================
local function setPhaseUI(t)
    UI.setValue('txtPhase','Phase: '..t)
    if hudRefreshHeader then hudRefreshHeader() end
end
local function setRoundUI()  UI.setValue('txtRound','Round: '..G.roundNumber) end
local function setCrownUI()
    local c = (G.players and G.players[G.crownIndex]) or nil
    if not c or c == '' then c = '—' end
    UI.setValue('txtCrown', 'Crown: '..tostring(c))
    pcall(function() UI.setAttribute('txtCrown', 'color', hexOf(c)) end)
end
local function setTurnUI(t, color)
    UI.setValue('txtTurn', t)
    if color then UI.setAttribute('txtTurn', 'color', hexOf(color)) end
    if hudRefreshHeader then hudRefreshHeader() end
end
local function setStatus(t)  UI.setValue('txtStatus',t) end
local function btn(id,on)
    UI.setAttribute(id,'active',on and 'true' or 'false')
    if hudScheduleBodyHeight then hudScheduleBodyHeight() end
end
local function btnColor(id,active)
    local on  = '#1B6B3A|#27AE60|#145A32|#1B6B3A'
    local off = '#333355|#5555AA|#222244|#333355'
    UI.setAttribute(id,'colors',active and on or off)
end

local function cityCardCount(color)
    if G.cityCosts and G.cityCosts[color] then
        return #G.cityCosts[color]
    end
    local n = 0
    for _ in pairs(G.cityNames and G.cityNames[color] or {}) do n = n + 1 end
    return n
end

function updateGoldUI()
    local lines={}
    for _,c in ipairs(G.players or {}) do
        if c and c ~= '' then
            table.insert(lines,
                c..': '..(G.gold[c] or 0)..'g'
                ..'  |  Cards: '..cityCardCount(c)
                ..'  |  Completion: '..(G.citySize[c] or 0)..'/'..cityThreshold()
                ..'  |  '..(G.cityScore[c] or 0)..' pts')
        end
    end
    UI.setValue('txtGold',table.concat(lines,'\n'))
    -- ~13 px per 10 pt line; keeps the score block exactly as tall as needed
    pcall(function()
        UI.setAttribute('txtGold', 'preferredHeight', tostring(math.max(1, #lines) * 13 + 6))
    end)
    if HUD.refreshRibbonCompact then HUD.refreshRibbonCompact() end
end

-- Announce a score change to all players in chat and refresh the UI.
local function announceScoreChange(color, delta, reason)
    if delta == 0 then return end
    local total = G.cityScore[color] or 0
    local sign  = delta > 0 and '+' or ''
    printToAll('📊 '..color..' '..sign..delta..' pts ('..reason..') — '..total..' pts total',
               delta > 0 and {0.7,1.0,0.7} or {1.0,0.75,0.6})
    updateGoldUI()
end

-- Show/hide the three sub-panels in setupPanel
local function showSetupPane(mode)
    UI.setAttribute('paneScenario','active', mode=='scenario' and 'true' or 'false')
    UI.setAttribute('paneRandom',  'active', mode=='random'   and 'true' or 'false')
    UI.setAttribute('paneManual',  'active', mode=='manual'   and 'true' or 'false')
    btnColor('btnModeScenario', mode=='scenario')
    btnColor('btnModeRandom',   mode=='random')
    btnColor('btnModeManual',   mode=='manual')
end

local function refreshRank9Toggles()
    local n = #configuredPlayerList()
    local twoP = (n==2)
    local state
    local label
    if twoP then
        state = G.rank9Override2p and 'true' or 'false'
        label = 'Rank 9 in 2-player (not recommended)'
    else
        state = G.includeRank9 and 'true' or 'false'
        label = 'Include Rank 9'
    end
    UI.setAttribute('togRank9Scenario','isOn', state)
    UI.setAttribute('togRank9Random',  'isOn', state)
    UI.setAttribute('togRank9Manual',  'isOn', state)
    UI.setAttribute('togRank9Scenario','text', label)
    UI.setAttribute('togRank9Random',  'text', label)
    UI.setAttribute('togRank9Manual',  'text', label)
    UI.setAttribute('togRank9Scenario','interactable', 'true')
    UI.setAttribute('togRank9Random',  'interactable', 'true')
    UI.setAttribute('togRank9Manual',  'interactable', 'true')
end

-- Rebuild the scenario description + cast lines
function refreshScenarioDisplay()
    local s = SCENARIOS[G.scenarioIndex]
    UI.setValue('txtScenDesc', s.desc)
    local lines={}
    for rank,guid in ipairs(s.chars) do
        table.insert(lines,'R'..rank..': '..CHAR_NAME[guid])
    end
    if s.rank9 then
        local suffix = G.includeRank9 and '' or ' (disabled)'
        local n = #configuredPlayerList()
        if n==2 then
            suffix = G.rank9Override2p and ' (2p override, not recommended)' or ' (skipped in 2p)'
        elseif s.rank9==GUID.queen and n<5 and (G.includeRank9 or n==3 or n==8) then
            suffix = ' → Artist or Tax Collector (Queen needs 5+ players)'
        end
        table.insert(lines,'R9: '..CHAR_NAME[s.rank9]..suffix)
    else
        table.insert(lines,'R9: — (none in this scenario)')
    end
    UI.setValue('txtScenCast', table.concat(lines,'\n'))

    -- Sync the shared rank 9 toggles
    refreshRank9Toggles()

    -- Highlight the active scenario button
    for i=0,6 do btnColor('btnScen'..i, i+1==G.scenarioIndex) end
end

-- Colour the manual pick buttons — green = selected for that rank
function refreshManualButtons()
    for rank=1,9 do
        for col=1,3 do
            local g   = RANKS[rank][col]
            local sel = G.manualSelection[rank]
            btnColor('mBtn_'..rank..'_'..col, sel==g)
        end
    end
    -- Show the shared rank 9 toggle state
    refreshRank9Toggles()
end

function refreshManualValidation()
    local ok, err = validateManual()
    UI.setValue('txtManualValid', ok and 'Cast is valid' or 'Invalid: '..err)
    if ok then UI.setAttribute('txtManualValid','color','#88FF88')
    else        UI.setAttribute('txtManualValid','color','#FF8888') end
end

local function refreshSetupModeLabel()
    if G.setupMode == 'manual' then
        UI.setValue('txtMode', 'Mode: Manual')
    elseif G.setupMode == 'random' then
        UI.setValue('txtMode', 'Mode: Random')
    else
        local scenario = SCENARIOS[G.scenarioIndex] or SCENARIOS[1]
        UI.setValue('txtMode', 'Mode: Scenario — '..(scenario and scenario.name or 'First Game'))
    end
end

local refreshUniqueSetupUI

local function releaseAllHandObjects()
    for color, _ in pairs(PLAYER_POS) do
        local p, hand = getPlayerHandObjectsForReset(color)
        for _, hobj in ipairs(hand) do
            detachHandObjectForReset(color, p, hobj)
        end
    end
end

local function resetHomeSpawnPos(guid, lift)
    local home = RESET_HOME[guid]
    if not home or not home.position then return nil end
    return {
        x = home.position.x,
        y = home.position.y + (lift or 1.5),
        z = home.position.z,
    }
end

local function moveKnownObjectToResetHome(o, guid)
    local home = RESET_HOME[guid]
    if not o or not home then return false end
    local moved = false
    pcall(function()
        o.setRotation(home.rotation)
        o.setPosition(home.position)
        moved = true
    end)
    return moved
end

-- One getObjects() read per carrier deck, then pull out in a single pass:
--   (a) district/unique cards that do not belong in this deck → their home deck
--   (b) character cards / known pieces that have a Workshop home → that home
-- Stops before the deck would collapse to its last card: TTS destroys the deck
-- and spawns the remainder asynchronously, and a further takeObject on the dead
-- carrier would surface as an uncatchable CLR error. The next reset step's fresh
-- snapshot picks the remainder up as a loose card.
function extractResetCardsFromCarrier(carrier)
    local typ = nil
    pcall(function() typ = carrier and carrier.type end)
    if typ ~= 'Deck' and typ ~= 'DeckCustom' then return 0 end
    local ok, contents = pcall(function() return carrier.getObjects() end)
    if not ok or not contents or #contents == 0 then return 0 end
    local carrierHomeKind = districtHomeKindForObject(carrier)
    local carrierPos = nil
    pcall(function() carrierPos = carrier.getPosition() end)
    local remaining = #contents
    local moved = 0
    for _, entry in ipairs(contents) do
        if remaining <= 1 then break end
        local eg = entry and entry.guid
        if eg and eg ~= '' then
            local kind = districtDeckKindForName(entry.name or '')
            local spawnPos, afterTake = nil, nil
            if kind then
                -- District/unique cards belong to their deck, never to a RESET_HOME
                -- spot (a mid-game save load would otherwise "home" city cards).
                if carrierHomeKind ~= kind then
                    spawnPos  = districtHomeSpawnPos(kind, 2.0)
                    afterTake = function(card) return moveDistrictCardToHomeDeck(card, kind) end
                end
            elseif RESET_HOME[eg] then
                spawnPos  = resetHomeSpawnPos(eg, 2.0)
                afterTake = function(card) return moveKnownObjectToResetHome(card, eg) end
            end
            if afterTake then
                local extracted = nil
                pcall(function()
                    extracted = carrier.takeObject({
                        guid     = eg,
                        position = spawnPos or carrierPos or STAGING_POS,
                        smooth   = false,
                        flip     = false,
                    })
                end)
                if extracted then
                    remaining = remaining - 1
                    if afterTake(extracted) then moved = moved + 1 end
                end
            end
        end
    end
    return moved
end

-- Single pass over ONE snapshot from resetTableSnapshot(), taken BEFORE the
-- calling step mutated anything. Each object is visited exactly once, so nothing
-- is touched again after a putObject/takeObject may have destroyed it.
--   loose district/unique card in the wrong place → home deck
--   deck (home decks, discard piles, accidental stacks) → extract foreign cards
-- Known top-level pieces are reseated separately via GUID (restoreAllWorkshopHomes).
function sweepResetSnapshot(snapshot)
    local moved = 0
    for _, o in ipairs(snapshot or {}) do
        local name, typ = nil, nil
        pcall(function()
            name = o.getName()
            typ  = o.type
        end)
        if typ == 'Card' or typ == 'CardCustom' then
            local kind = districtDeckKindForName(name or '')
            if kind and districtHomeKindForObject(o) ~= kind then
                if moveDistrictCardToHomeDeck(o, kind) then moved = moved + 1 end
            end
        elseif typ == 'Deck' or typ == 'DeckCustom' then
            moved = moved + extractResetCardsFromCarrier(o)
        end
    end
    return moved
end

-- Reseat every captured Workshop-load home that still exists top-level.
-- Decks are position-only (card unmerge via restoreDistrictCardsToHomeDecks).
-- Stash bags are reseated after pour so they return to their Workshop spot.
function restoreAllWorkshopHomes()
    local moved = 0
    local skipType = {
        ScriptingTrigger = true, FogOfWarTrigger = true, Hands = true,
        Tablet = true, Mp3 = true, Clock = true,
    }
    for guid, home in pairs(RESET_HOME) do
        if guid and guid ~= '' and home and home.position then
            local o = obj(guid)
            if o then
                local typ, name = home.type, home.name
                pcall(function()
                    typ = o.type or typ
                    name = o.getName() or name
                end)
                if skipType[typ] then
                    -- leave triggers/UI alone
                elseif name == 'Gold' or name == 'Beautify Gold' then
                    -- gold handled by returnLooseGoldToBowl
                elseif (typ == 'Card' or typ == 'CardCustom') and districtDeckKindForName(name or '') then
                    -- district/unique cards go back to their deck (sweepResetSnapshot)
                else
                    if moveKnownObjectToResetHome(o, guid) then
                        moved = moved + 1
                    end
                end
            end
        end
    end
    return moved
end

-- GUID lookups only (no table scan): reseat the character cards/tokens/markers
-- list. Cards trapped inside decks are handled by sweepResetSnapshot.
-- Soft reset must NOT call Object.reset() — it nil-keys / fights bag ownership.
local function restoreKnownResetObjects()
    for _, guid in ipairs(KNOWN_RESET_GUIDS) do
        if guid and guid ~= '' then
            local o = obj(guid)
            if o then
                moveKnownObjectToResetHome(o, guid)
            end
        end
    end
end

-- `snapshot` must come from resetTableSnapshot() taken at the top of the step.
local function returnLooseGoldToBowl(snapshot)
    local bp = bowlPos()
    local idx = 0
    for _, o in ipairs(snapshot or resetTableSnapshot()) do
        pcall(function()
            local name = o.getName()
            if name == 'Gold' or name == 'Beautify Gold' then
                idx = idx + 1
                local cg = nil
                pcall(function() cg = o.getGUID() end)
                if cg and cg ~= '' then
                    if G.lockedCoins then G.lockedCoins[cg] = nil end
                    if G.beautifyCoinMeta then G.beautifyCoinMeta[cg] = nil end
                end
                o.setName('Gold')
                o.setDescription('')
                o.setRotation({0, 0, 0})
                o.setPosition({
                    x = bp.x + ((idx % 6) - 2.5) * 0.45,
                    y = bp.y + 0.4 + math.floor(idx / 6) * 0.08,
                    z = bp.z + (math.floor((idx - 1) / 6) - 1.5) * 0.45,
                })
            end
        end)
    end
end

-- ============================================================
--  STASH unused setup assets (true Reset Table support)
--  Verified clean: no destruct()/destroyObject in this script.
--  Start Game does not destroy objects; unused cast pieces (and
--  loose unused unique cards) are put into GUID.bag so Reset can
--  pour them back to Workshop-load RESET_HOME positions.
-- ============================================================
function getCitadelStashBag()
    return obj(GUID.bag) or obj(GUID.bag2)
end

function guidInGameCast(guid)
    if not guid or not G.gameCast then return false end
    for rank = 1, 9 do
        if G.gameCast[rank] == guid then return true end
    end
    return false
end

function shouldStashSetupGuid(guid)
    if not guid then return false end
    if guid == GUID.warrant1 or guid == GUID.warrant2 or guid == GUID.warrant3 then
        return not guidInGameCast(GUID.magistrate)
    end
    if guid == GUID.threat1 or guid == GUID.threat2 then
        return not guidInGameCast(GUID.blackmailer)
    end
    if CHAR_NAME and CHAR_NAME[guid] then
        return not guidInGameCast(guid)
    end
    if CHAR_TOKEN then
        for cguid, tguid in pairs(CHAR_TOKEN) do
            if tguid == guid then
                return not guidInGameCast(cguid)
            end
        end
    end
    return false
end

-- Names selected for this game's unique-district merge (mirrors setupUniqueDistricts).
function uniqueKeepNamesForStash()
    local keepNames = {}
    local umode = G.uniqueMode or 'scenario'
    local randomized = (G.randomizeUniques == true)
    if randomized then
        -- Randomized picks happen inside setupUniqueDistricts; do not stash by name here.
        return keepNames, true
    elseif umode == 'scenario' then
        local s = SCENARIOS[G.scenarioIndex]
        for _, name in ipairs((s and s.uniqueDistricts) or {}) do
            keepNames[normCardName(name)] = true
        end
    elseif umode == 'custom' then
        for name, sel in pairs(G.customUniques or {}) do
            if sel then keepNames[normCardName(name)] = true end
        end
    elseif umode == 'alluniques' then
        for _, name in ipairs(ALL_UNIQUE_NAMES or {}) do
            keepNames[normCardName(name)] = true
        end
    else
        local s = SCENARIOS[G.scenarioIndex]
        for _, name in ipairs((s and s.uniqueDistricts) or {}) do
            keepNames[normCardName(name)] = true
        end
    end
    return keepNames, false
end

-- Edge case: loose unused unique district cards on the table (not in unique deck).
-- Never bag the whole unique deck; unselected cards already in that deck stay put.
-- `snapshot` is the step's single resetTableSnapshot(), taken before any putObject.
function stashLooseUnusedUniqueCards(bag, snapshot)
    if not bag then return 0 end
    local uniqueDeck = obj(GUID.uniqueDistricts)
    local udGuid = nil
    if uniqueDeck then pcall(function() udGuid = uniqueDeck.getGUID() end) end
    local keepNames, skipByName = uniqueKeepNamesForStash()
    if skipByName then return 0 end
    local bagGuid, bag2Guid = GUID.bag, GUID.bag2
    local n = 0
    for _, o in ipairs(snapshot or resetTableSnapshot()) do
        pcall(function()
            local guid = o.getGUID()
            local typ = o.type
            local name = normCardName(o.getName() or '')
            if not guid or guid == '' then return end
            if guid == udGuid or guid == bagGuid or guid == bag2Guid then return end
            if guid == GUID.districtCards or guid == GUID.uniqueDistricts then return end
            if typ == 'Deck' or typ == 'DeckCustom' or typ == 'Bag' or typ == 'Infinite' then return end
            if typ ~= 'Card' and typ ~= 'CardCustom' then return end
            if districtDeckKindForName(name) ~= 'unique' then return end
            if keepNames[name] then return end  -- selected: leave for merge / unique deck
            if G.mergedUniqueGuids and G.mergedUniqueGuids[guid] then return end
            local ok = pcall(function() bag.putObject(o) end)
            if ok then
                G.stashedGuids[guid] = true
                n = n + 1
            end
        end)
    end
    return n
end

-- Put every unused character card/token/marker (and loose unused uniques) into the stash bag.
-- Workshop homes were captured at onLoad — only fill-missing here (never overwrite).
function stashNonCastSetupAssets()
    -- ONE table scan, taken before any putObject in this frame (see resetTableSnapshot).
    local snapshot = resetTableSnapshot()
    captureKnownResetHomes(snapshot)  -- fill-missing only; safe if object still at Workshop spot
    local bag = getCitadelStashBag()
    if not bag then
        log('WARNING: Stash bag (GUID.bag) not found — unused cast assets will stay on the table.')
        return 0
    end
    G.stashedGuids = {}
    -- Loose unique cards first (needs the snapshot), then the known GUID list
    -- (GUID lookups only, so it is safe after the snapshot objects were bagged).
    local nUq = stashLooseUnusedUniqueCards(bag, snapshot)
    local n = 0
    for _, guid in ipairs(KNOWN_RESET_GUIDS) do
        if shouldStashSetupGuid(guid) then
            local o = obj(guid)
            if o then
                local ok = pcall(function() bag.putObject(o) end)
                if ok then
                    G.stashedGuids[guid] = true
                    n = n + 1
                end
            end
        end
    end
    n = n + nUq
    if n > 0 then
        log('Packed '..n..' unused setup asset(s) into the stash bag (for Reset Table'
            ..(nUq > 0 and ('; incl. '..nUq..' loose unique card(s)') or '')
            ..').')
    end
    return n
end

-- Pour stash bag contents back to captured home positions.
function restoreStashedSetupAssets()
    local bag = getCitadelStashBag()
    if not bag then return 0 end
    local contents = {}
    pcall(function() contents = bag.getObjects() or {} end)
    if #contents == 0 then
        G.stashedGuids = {}
        return 0
    end
    local restored = 0
    for i = #contents, 1, -1 do
        local entry = contents[i]
        local guid = entry and entry.guid
        if not guid or guid == '' then
            -- Some bag entries omit guid; take by index instead of nil-key takeObject
            pcall(function()
                local taken = bag.takeObject({
                    index    = entry.index or (i - 1),
                    position = {x = STAGING_POS.x, y = STAGING_POS.y + 2, z = STAGING_POS.z},
                    smooth   = false,
                })
                if taken then
                    local tg = nil
                    pcall(function() tg = taken.getGUID() end)
                    local home = tg and RESET_HOME[tg]
                    local dest = (home and home.position) or STAGING_POS
                    local rot  = (home and home.rotation) or {0, 0, 0}
                    taken.setRotation(rot)
                    taken.setPosition(dest)
                    restored = restored + 1
                end
            end)
        else
            local home = RESET_HOME[guid]
            local dest = (home and home.position) or STAGING_POS
            local rot  = (home and home.rotation) or {0, 0, 0}
            local taken = nil
            pcall(function()
                taken = bag.takeObject({
                    guid     = guid,
                    position = {x = dest.x, y = (dest.y or 1.5) + 2, z = dest.z},
                    rotation = rot,
                    smooth   = false,
                })
            end)
            if taken then
                pcall(function()
                    taken.setRotation(rot)
                    taken.setPosition(dest)
                end)
                restored = restored + 1
            end
        end
    end
    G.stashedGuids = {}
    if restored > 0 then
        log('Restored '..restored..' stashed asset(s) to their setup homes.')
    end
    return restored
end

local function resetGameToSetupState()
    if G.resetting then
        -- A previous pass killed mid-way by an uncatchable TTS-side exception must
        -- not wedge the button forever: allow a fresh pass once the watchdog window
        -- (longer than the whole schedule below) has elapsed.
        local age = os.time() - (tonumber(G.resetStartedAt) or 0)
        if age < 12 then return end
        log('Previous reset did not finish — running a fresh reset pass.')
    end
    G.resetting = true
    G.resetStartedAt = os.time()
    G.resetToken = (G.resetToken or 0) + 1
    G.uniqueSetupToken = (G.uniqueSetupToken or 0) + 1
    G.uniqueSetupReady = false
    G.uniqueSetupTries = 0
    local token = G.resetToken
    pcall(function() Wait.stopAll() end)
    pcall(function() MusicPlayer.stop() end)
    if clearTurnTimer then pcall(clearTurnTimer) end
    G.starting = false
    G.phase='SETUP'; G.roundNumber=0; G.gameOver=false
    G.players={}; G.gold={}; G.citySize={}; G.cityScore={}; G.cityTypes={}
    G.buildTypes={}; G.chosenBy={}; G.chosenBy2={}
    G.turnAdvancePending=false; G.roundEnding=false
    G.uniqueBuilt={}; G.cityCosts={}; G.museumCards={}
    G.beautified={}; G.beautifyCoins={}; G.beautifyCoinMeta={}; G.lockedCoins={}; G.taxGold=0
    G.bankOutOfCoinsNoted=false
    G.manualSelection={nil,nil,nil,nil,nil,nil,nil,nil,nil}
    G.currentColor=nil; G.currentChar=nil; G.crownIndex=1
    G.selectionOrder={}; G.turnOrder={}; G.activeCharGuids={}
    G.targeting=false; G.targetMode=nil
    G.pendingChoice=nil; G.twoPlayerDiscardPending=false
    if selectionPopupHide then pcall(selectionPopupHide) end
    pcall(function()
        UI.setAttribute('pnlTarget', 'active', 'false')
        UI.setAttribute('pnlTargetPlayer', 'active', 'false')
        HUD.setDragShown('pnlScoreboard', false)
        UI.setAttribute('pnlBotsGame', 'active', 'false')
    end)
    setPhaseUI('SETUP'); setRoundUI(); setTurnUI('—'); setCrownUI(); updateGoldUI()
    if setupHubShow then setupHubShow(true) else btn('setupPanel',true) end
    btn('btnStart',false)
    btn('btnReady',false); btn('btnGold',false); btn('btnDraw',false)
    btn('btnEnd',false); btn('btnAbility',false); btn('btnAbility2',false)
    btn('btnUniqueAbility', false); btn('btnDistrictLab', false)
    btn('btnDistrictMuseum', false); btn('btnDistrictArmory', false)
    btn('btnBotsToggle', false)
    UI.setValue('btnBotsToggle', '🤖  Manage Bots  v')
    UI.setValue('btnStart','↺  Resetting...')
    refreshSetupModeLabel()
    setStatus('Resetting table to Workshop-load homes (soft reset)...')

    -- Soft reset to Workshop-load homes: do NOT Object.reset() decks (fights putObject).
    -- 1) Empty hands back onto the table
    -- 2) Unmerge scenario uniques / city + discard cards → home decks
    -- 3) Pour stashed unused cast assets out of the bag → RESET_HOME
    -- 4) Reseat all Workshop-captured homes + known cards/tokens + crown + gold
    --
    -- Scheduling rules (the cause of the old "Value cannot be null. Parameter name:
    -- key" crash right after "Game reset by host."):
    --  * FLAT schedule from this frame, not nested Wait callbacks. That error is a
    --    .NET exception, so pcall/xpcall cannot catch it; if it escapes one step it
    --    only kills that step — later steps and the finalizer still fire, and the
    --    button can never be left stuck on "Resetting...".
    --  * Every step takes ONE getAllObjects() snapshot FIRST (resetTableSnapshot),
    --    then mutates. The old code swept twice per step and re-enumerated the
    --    table in the same frame as its own takeObject/deck-merge calls — exactly
    --    when TTS's registry holds a half-spawned object with a null GUID key.
    --  * ≥0.8 s between mutating steps so spawns/merges have settled.
    G.gameCast = {}
    G.mergedUniqueGuids = {}
    local failed = {}

    local function step(label, delay, fn)
        Wait.time(function()
            if not G.resetting or G.resetToken ~= token then return end
            local ok, err = xpcall(fn, function(e) return tostring(e) end)
            if not ok then
                failed[#failed + 1] = label
                log('Reset step failed ('..label..'): '..tostring(err))
            end
        end, delay)
    end

    step('hands', 0.1, function()
        captureDeckResetAnchors()
        releaseAllHandObjects()                       -- setPosition only, no spawns
    end)

    step('unmerge', 0.8, function()
        sweepResetSnapshot(resetTableSnapshot())      -- snapshot, then takeObject/putObject
    end)

    step('stash', 1.6, function()
        restoreStashedSetupAssets()                   -- bag.takeObject only, no table scan
    end)

    step('homes', 2.4, function()
        local snap = resetTableSnapshot()             -- snapshot BEFORE any mutation
        restoreAllWorkshopHomes()                     -- GUID lookups + setPosition
        restoreKnownResetObjects()
        sweepResetSnapshot(snap)                      -- second unmerge pass (remainders, late merges)
    end)

    step('gold', 3.2, function()
        local snap = resetTableSnapshot()
        restoreStashedSetupAssets()                   -- anything still in the bag
        restoreAllWorkshopHomes()
        restoreKnownResetObjects()
        returnLooseGoldToBowl(snap)                   -- rename/reposition only, no spawns
        local crownGuid = '19a682'
        local crown = obj(crownGuid)
        if crown then
            if RESET_HOME[crownGuid] then
                moveKnownObjectToResetHome(crown, crownGuid)
            else
                pcall(function() crown.setPosition({x=0, y=2, z=0}) end)
            end
        end
        sweepResetSnapshot(snap)                      -- final pass: remainders of collapsed piles
    end)

    -- Finalizer: scheduled up-front so it runs even if a step above died.
    Wait.time(function()
        if G.resetToken ~= token then return end
        G.stashedGuids = {}
        G.resetting = false
        -- A new game may have started after this reset was scheduled. Do not
        -- flip the HUD back to SETUP or re-enable Start during active play.
        if G.phase ~= 'SETUP' then return end
        pcall(function()
            setPhaseUI('SETUP'); setRoundUI(); setTurnUI('—'); setCrownUI(); updateGoldUI()
            refreshSetupModeLabel()
            refreshUniqueSetupUI()
            refreshScenarioDisplay()
            refreshManualButtons()
            UI.setValue('btnStart','>  Start Game')
            btn('btnStart',true)
        end)
        local leftover = 0
        pcall(function()
            local bag = getCitadelStashBag()
            if bag then leftover = #(bag.getObjects() or {}) end
        end)
        if #failed > 0 or leftover > 0 then
            pcall(function()
                setStatus('Soft reset finished with issues — see chat. Click Reset Table again, or reload the Workshop mod if pieces are missing.')
            end)
            log('Table reset finished with issues'
                ..(#failed > 0 and (' (steps: '..table.concat(failed, ', ')..')') or '')
                ..(leftover > 0 and ('; '..leftover..' object(s) still in the stash bag') or '')
                ..'.')
        else
            pcall(function()
                setStatus('Soft reset: restored Workshop-load homes + stashed unused cast. Configure then Start Game.')
            end)
            log('Table reset: hands cleared, uniques unmerged, stash poured, Workshop homes reseated, gold returned.')
        end
    end, 4.0)
end

local function randomUniqueCount()
    local s = SCENARIOS[G.scenarioIndex] or {}
    local scenarioCount = #(s.uniqueDistricts or {})
    if scenarioCount <= 0 then scenarioCount = 14 end
    return math.min(scenarioCount, #ALL_UNIQUE_NAMES)
end

refreshUniqueSetupUI = function()
    local mode = G.uniqueMode or 'scenario'
    local customCount = 0
    for _, v in pairs(G.customUniques or {}) do
        if v then customCount = customCount + 1 end
    end

    UI.setAttribute('btnUqScenario','colors',
        mode == 'scenario' and '#1B6B3A|#27AE60|#145A32|#1B6B3A' or '#333355|#5555AA|#222244|#333355')
    UI.setAttribute('btnUqCustom','colors',
        mode == 'custom' and '#1B6B3A|#27AE60|#145A32|#1B6B3A' or '#333355|#5555AA|#222244|#333355')
    UI.setAttribute('btnUqAll','colors',
        mode == 'alluniques' and '#1B6B3A|#27AE60|#145A32|#1B6B3A' or '#6B1010|#AA2222|#500000|#6B1010')

    UI.setAttribute('togRandomizeUniques', 'isOn', G.randomizeUniques and 'True' or 'False')
    UI.setAttribute('pnlUqToggles', 'active', (mode == 'custom' and not G.randomizeUniques) and 'true' or 'false')
    UI.setValue('txtUqCount', 'Selected: '..customCount..' / 30')

    if G.randomizeUniques then
        UI.setValue('txtUqDesc', 'Randomized: '..randomUniqueCount()..' unique districts will be chosen from all 30 when the game starts.')
    elseif mode == 'scenario' then
        UI.setValue('txtUqDesc','Use unique districts from selected scenario.')
    elseif mode == 'custom' then
        UI.setValue('txtUqDesc','Custom: choose which unique districts to include.')
    else
        UI.setValue('txtUqDesc','⚠ ALL 30 unique districts included. Not recommended — game may feel unbalanced.')
    end
end

-- ============================================================
--  SETUP PANEL CALLBACKS
-- ============================================================

function onModeScenario(player)
    if not player.host then return end
    G.setupMode='scenario'; showSetupPane('scenario')
    UI.setValue('txtMode','Mode: Scenario — '..SCENARIOS[G.scenarioIndex].name)
    refreshRank9Toggles()
end

function onModeRandom(player)
    if not player.host then return end
    G.setupMode='random'; showSetupPane('random')
    UI.setValue('txtMode','Mode: Random')
    refreshRank9Toggles()
end


-- ============================================================
--  UNIQUE DISTRICT MODE HANDLERS
-- ============================================================
function onUqModeScenario(player)
    if not player.host then return end
    G.uniqueMode = 'scenario'
    refreshUniqueSetupUI()
end

function onUqModeCustom(player)
    if not player.host then return end
    G.uniqueMode = 'custom'
    refreshUniqueSetupUI()
end

function onUqModeAll(player)
    if not player.host then return end
    G.uniqueMode = 'alluniques'
    refreshUniqueSetupUI()
end

function onTogRandomizeUniques(player, value)
    if not player.host then return end
    G.randomizeUniques = (value == 'True')
    refreshUniqueSetupUI()
end

function onUniqueToggle(player, value, id)
    if not player.host then return end
    local nameKey = id:sub(4)
    G.customUniques = G.customUniques or {}
    for _, name in ipairs(ALL_UNIQUE_NAMES) do
        local norm = name:gsub(' ','_'):gsub("'",''):gsub('%.','')
        if norm == nameKey then
            G.customUniques[name] = (value == 'True')
            break
        end
    end
    refreshUniqueSetupUI()
end

function onModeManual(player)
    if not player.host then return end
    G.setupMode='manual'; showSetupPane('manual')
    UI.setValue('txtMode','Mode: Manual')
    refreshRank9Toggles()
    refreshManualValidation()
end

-- Scenario buttons: id = "btnScen0" .. "btnScen6"
function onScenBtn(player, _, id)
    if not player.host then return end
    local idx = tonumber(id:match('btnScen(%d)')) + 1
    G.scenarioIndex = idx
    refreshScenarioDisplay()
    UI.setValue('txtMode','Mode: Scenario — '..SCENARIOS[idx].name)
end

function onTogRank9Scenario(player, value)
    if not player.host then return end
    if #configuredPlayerList()==2 then
        G.rank9Override2p = (value=='True')
    else
        G.includeRank9 = (value=='True')
    end
    refreshRank9Toggles()
    refreshScenarioDisplay()
end

function onTogRank9Random(player, value)
    if not player.host then return end
    if #configuredPlayerList()==2 then
        G.rank9Override2p = (value=='True')
    else
        G.includeRank9 = (value=='True')
    end
    refreshRank9Toggles()
end

function onTogRank9Manual(player, value)
    if not player.host then return end
    if #configuredPlayerList()==2 then
        G.rank9Override2p = (value=='True')
        if not G.rank9Override2p then
            G.manualSelection[9]=nil
            refreshManualButtons()
        end
    else
        G.includeRank9 = (value=='True')
        -- If turning off, clear manual rank9 selection
        if not G.includeRank9 then
            G.manualSelection[9]=nil
            refreshManualButtons()
        end
    end
    refreshRank9Toggles()
    refreshManualValidation()
end

-- Manual character toggle buttons: id = "mBtn_RANK_COL"
function onManualBtn(player, _, id)
    if not player.host then return end
    local rank, col = id:match('mBtn_(%d+)_(%d+)')
    rank=tonumber(rank); col=tonumber(col)
    if rank==9 and #configuredPlayerList()==2 and not G.rank9Override2p then
        logTo(player.color, 'Turn on Rank 9 in 2-player (not recommended) before picking a Rank 9 character.')
        G.manualSelection[9]=nil
        refreshManualButtons()
        refreshManualValidation()
        return
    end
    local guid = RANKS[rank][col]

    -- Toggle: if already selected, deselect; otherwise select
    if G.manualSelection[rank] == guid then
        G.manualSelection[rank] = nil
    else
        G.manualSelection[rank] = guid
        -- If rank 9 was just picked, auto-enable include toggle
        if rank==9 then
            if #configuredPlayerList()==2 then G.rank9Override2p=true
            else G.includeRank9=true end
        end
    end

    refreshManualButtons()

    -- Show validation hint live
    local ok, err = validateManual()
    UI.setValue('txtManualValid', ok and 'Cast is valid' or 'Invalid: '..err)
    if ok then UI.setAttribute('txtManualValid','color','#88FF88')
    else        UI.setAttribute('txtManualValid','color','#FF8888') end
end

-- ============================================================
--  START GAME
-- ============================================================

function onBtnStart(player)
    if G.resetting then logTo(player.color, 'Table is still resetting — please wait a moment.'); return end
    -- startGame() leaves G.phase == 'SETUP' until a later Wait, so phase alone
    -- cannot stop a second click. Lock synchronously before any deal is scheduled.
    if G.starting or G.phase~='SETUP' then logTo(player.color,'Game already running!'); return end
    if not player.host  then logTo(player.color,'Only the host can start.'); return end

    -- Validate manual mode before starting
    if G.setupMode=='manual' then
        local ok, err = validateManual()
        if not ok then
            setStatus('Cannot start: '..err)
            logTo(player.color,'Cannot start: '..err)
            return
        end
    end

    G.starting = true
    btn('btnStart', false)
    startGame()
end

-- Pull the selected unique districts into the district deck and shuffle.
-- Unselected unique cards stay in their home deck so reset/replay can rebuild cleanly.
function setupUniqueDistricts()
    local token = G.uniqueSetupToken or 0
    if G.uniqueSetupTokenSeen ~= token then
        G.uniqueSetupTokenSeen = token
        G.mergedUniqueGuids = {}
        G.uniqueSetupReady = false
        G.uniqueSetupTries = 0
        G.uniqueKeepNames = nil
    end
    if G.resetting then return end
    -- Returned unique cards arrive and merge over several frames. A partial
    -- home deck is not ready: wait until every unique card is back, then count.
    local uniqueDeck = (ensureUniqueHomeDeck and ensureUniqueHomeDeck()) or findUniqueDeck()
    local districtDeck = findDistrictDeck()
    local homeCount = 0
    if uniqueDeck then
        local typ = nil
        pcall(function() typ = uniqueDeck.type end)
        if typ == 'Deck' or typ == 'DeckCustom' then
            local ok, contents = pcall(function() return uniqueDeck.getObjects() end)
            if ok and contents then
                for _, entry in ipairs(contents) do
                    if districtDeckKindForName(entry.name or '') == 'unique' then
                        homeCount = homeCount + 1
                    end
                end
            end
        elseif typ == 'Card' or typ == 'CardCustom' then
            homeCount = 1
        end
    end
    local looseNear = #looseUniqueCardsNearHome()
    local away = uniqueCardsStillAway()
    local expected = #ALL_UNIQUE_NAMES
    if homeCount < expected or away > 0 or looseNear > 0 then
        -- Pull a few unique cards still sitting in the district deck back home.
        -- One batch per poll keeps the reset/start timing from growing each cycle.
        if districtDeck and districtDeck.getObjects then
            local pulled = 0
            local ok, contents = pcall(function() return districtDeck.getObjects() end)
            if ok and contents then
                for _, entry in ipairs(contents) do
                    if pulled >= 4 then break end
                    if districtDeckKindForName(entry.name or '') == 'unique' and entry.guid then
                        local taken = nil
                        pcall(function()
                            taken = districtDeck.takeObject({guid = entry.guid, smooth = false, flip = false})
                        end)
                        if taken then
                            moveDistrictCardToHomeDeck(taken, 'unique')
                            pulled = pulled + 1
                        end
                    end
                end
            end
        end
        G.uniqueSetupTries = (G.uniqueSetupTries or 0) + 1
        if G.uniqueSetupTries < 40 then
            Wait.time(function()
                if (G.uniqueSetupToken or 0) ~= token or G.resetting then return end
                setupUniqueDistricts()
            end, 0.15)
            return
        end
        log('WARNING: Unique cards not all back at the anchor ('..homeCount..'/'..expected..', away '..away..'). Continuing.')
    end
    G.uniqueSetupTries = 0
    uniqueDeck = (ensureUniqueHomeDeck and ensureUniqueHomeDeck()) or findUniqueDeck()
    districtDeck = findDistrictDeck()
    if not uniqueDeck   then
        log('WARNING: Unique districts deck not found')
        G.uniqueSetupReady = true
        return
    end
    if not districtDeck then
        log('WARNING: District deck not found')
        G.uniqueSetupReady = true
        return
    end

    -- Build set of names to keep.
    local function normName(s) return normCardName(s) end
    local keepNames = {}
    local umode = G.uniqueMode or 'scenario'
    local randomized = (G.randomizeUniques == true)
    if randomized then
        local pool = {}
        for _, name in ipairs(ALL_UNIQUE_NAMES) do
            pool[#pool + 1] = normName(name)
        end
        shuffle(pool)
        local keepCount = math.min(randomUniqueCount(), #pool)
        for i = 1, keepCount do
            keepNames[pool[i]] = true
        end
    elseif umode == 'scenario' then
        local s = SCENARIOS[G.scenarioIndex]
        for _, name in ipairs(s.uniqueDistricts or {}) do
            keepNames[normName(name)] = true
        end
    elseif umode == 'custom' then
        for name, sel in pairs(G.customUniques or {}) do
            if sel then keepNames[normName(name)] = true end
        end
    elseif umode == 'alluniques' then
        for _, name in ipairs(ALL_UNIQUE_NAMES) do keepNames[normName(name)] = true end
    else
        -- Default: use scenario uniques
        local s = SCENARIOS[G.scenarioIndex]
        for _, name in ipairs(s.uniqueDistricts or {}) do
            keepNames[normName(name)] = true
        end
    end

    -- Snapshot only the cards we actually want to move into the district deck.
    -- Unselected uniques stay in the unique deck so reset/replay can rebuild cleanly.
    local allCards = {}
    for _, cardInfo in ipairs(uniqueDeck.getObjects() or {}) do
        if districtDeckKindForName(cardInfo.name or '') == 'unique' and keepNames[normName(cardInfo.name)] then
            table.insert(allCards, cardInfo)
        end
    end
    local ddPos    = districtDeck.getPosition()

    local kept = 0

    -- Move the selected cards into the district deck one by one.
    local function processNext(remaining)
        if #remaining == 0 then
            -- Shuffle the district deck after the selected unique cards have merged in.
            Wait.time(function()
                local dd = getObjectFromGUID(GUID.districtCards) or findDistrictDeck()
                if dd then
                    -- A unique that missed the merge stays loose and can short the deal.
                    for _, o in ipairs(getAllObjects()) do
                        pcall(function()
                            if (o.type == 'Card' or o.type == 'CardCustom')
                               and districtDeckKindForName(o.getName() or '') then
                                local held = false
                                for _, color in ipairs(G.players or {}) do
                                    local p = Player[color]
                                    if p then
                                        for _, h in ipairs(p.getHandObjects() or {}) do
                                            if h.getGUID() == o.getGUID() then held = true end
                                        end
                                    end
                                end
                                if not held then dd.putObject(o) end
                            end
                        end)
                    end
                    dd.shuffle()
                end
                log('District deck ready: '..kept..(randomized and ' random' or '')..' unique districts added and shuffled.')
                G.uniqueSetupReady = true
            end, 0.5)
            return
        end

        local cardInfo = remaining[1]
        table.remove(remaining, 1)

        local ud = findUniqueDeck()
        local cardNameNorm = normName(cardInfo.name)
        local dest = {x=ddPos.x, y=ddPos.y+1, z=ddPos.z}

        local taken = nil
        pcall(function()
            if ud and (ud.type == 'Deck' or ud.type == 'DeckCustom') then
                taken = ud.takeObject({
                    guid     = cardInfo.guid,
                    position = dest,
                    smooth   = false,
                    flip     = false,
                })
            elseif ud then
                ud.setPosition(dest)
                taken = ud
            end
        end)
        if not taken then
            -- Last card or deck gone — scan all objects for matching name
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName() == cardInfo.name then
                        o.setPosition(dest)
                        taken = o
                    end
                end)
                if taken then break end
            end
            if not taken then
                processNext(remaining)
                return
            end
        end

        Wait.time(function()
            if taken then
                -- Put into district deck
                local dd = findDistrictDeck()
                if dd then
                    pcall(function() dd.putObject(taken) end)
                end
                G.mergedUniqueGuids = G.mergedUniqueGuids or {}
                if taken then
                    local tg = nil
                    pcall(function() tg = taken.getGUID() end)
                    if tg then G.mergedUniqueGuids[tg] = true end
                elseif cardInfo and cardInfo.guid then
                    G.mergedUniqueGuids[cardInfo.guid] = true
                end
                kept = kept + 1
            end
            processNext(remaining)
        end, 0.12)
    end

    processNext(allCards)
end

function startGame()
    local seated = configuredPlayerList()
    captureDeckResetAnchors()
    restoreDistrictCardsToHomeDecks()

    G.playerCount=#seated
    if G.playerCount<2 then
        G.starting = false
        btn('btnStart', true)
        log('Need at least 2 players!')
        return
    end

    G.players={}; G.gold={}; G.citySize={}; G.cityScore={}; G.cityTypes={}
    G.chosenBy={}; G.gameOver=false; G.completedFirst=nil; G.roundNumber=0
    G.uniqueBuilt={}; G.cityCosts={}; G.museumCards={}
    G.beautified={}; G.beautifyCoins={}; G.beautifyCoinMeta={}; G.lockedCoins={}; G.taxGold=0
    G.bankOutOfCoinsNoted=false

    -- Sort seated players into clockwise table order so selection and turn order
    -- always go clockwise regardless of TTS seat-number assignment.
    local CW_ORDER = {'White','Red','Orange','Yellow','Green','Blue','Purple','Pink'}
    local cwIndex = {}; for i,c in ipairs(CW_ORDER) do cwIndex[c]=i end
    table.sort(seated, function(a,b)
        return (cwIndex[a] or 99) < (cwIndex[b] or 99)
    end)

    for _,color in ipairs(seated) do
        table.insert(G.players,color)
        G.gold[color]=0; G.citySize[color]=0; G.cityScore[color]=0; G.cityTypes[color]={}
    end
    -- First crown goes to a random seated player.
    G.crownIndex=math.random(1, math.max(1, #G.players))
    G.crownMovedThisRound=false
    if G.players[G.crownIndex] then
        printToAll('👑  '..G.players[G.crownIndex]..' randomly receives the crown to start.', {1,0.85,0.3})
    end
    G.cityNames={}

    -- Move physical crown to the starting crowned player
    Wait.time(function() moveCrown(G.players[G.crownIndex]) end, 0.5)

    -- For random/manual modes default to First Game unique districts
    if G.setupMode ~= 'scenario' then G.scenarioIndex = 1 end

    -- Resolve the character cast
    resolveCast()

    -- Pack unused characters/tokens/markers into the stash bag (not destroy)
    -- so Reset Table can pour them back for a true soft reset.
    stashNonCastSetupAssets()

    -- Set up unique districts for this scenario (must happen before dealDistrictCards)
    G.uniqueSetupToken = (G.uniqueSetupToken or 0) + 1
    setupUniqueDistricts()

    -- Move cast tokens into their display row
    gatherAllCharTokens()
    setupSpecialMarkers()

    -- Starting gold and the opening deal wait until unique cards have finished
    -- moving. A fixed 30-card delay deals early if setup has to move more cards.
    local function beginOpeningDeal()
        local uniqueDelay = 0.4
        for i,color in ipairs(G.players) do
            local c = color
            Wait.time(function() giveGold(c, 2) end, uniqueDelay + (i-1) * 1.5)
        end
        Wait.time(function()
            local dd = findDistrictDeck()
            if dd then dd.shuffle() end
            Wait.time(function()
                dealDistrictCards(4)
                -- Rulebook p.3 / p.8: deal 4 starting cards (and 2 gold) BEFORE the first Selection Phase.
                Wait.time(beginSelectionPhase, 1.0)
            end, 0.5)
        end, uniqueDelay + #G.players * 1.5)
    end
    local function waitForUniqueSetup(tries)
        if G.resetting then return end
        if G.uniqueSetupReady or tries >= 80 then
            beginOpeningDeal()
            return
        end
        Wait.time(function() waitForUniqueSetup(tries + 1) end, 0.15)
    end
    waitForUniqueSetup(0)

    -- Hide setup panel during game
    if setupHubShow then setupHubShow(false) else btn('setupPanel', false) end
    btn('btnStart',   false)
    btn('btnBotsToggle', true)

    local modeLabel = G.setupMode=='scenario' and ('Scenario: '..SCENARIOS[G.scenarioIndex].name)
                   or G.setupMode=='random'   and 'Random Cast'
                   or 'Manual Cast'
    UI.setValue('txtMode', modeLabel)

    log('Game started — '..G.playerCount..' players — '..modeLabel)
    if G.playerCount==2 and G.gameCast[9] then
        printToAll('2-player Rank 9 override is on (not recommended). Official rules use ranks 1–8 only. Selection still gives each player two characters.', {1.0,0.75,0.35})
    end
    setCrownUI(); updateGoldUI()

    -- Play intro music: "The race to build the greatest"
    MusicPlayer.setCurrentAudioclip({
        title = 'The race to build the greatest',
        url   = 'https://dl.sndup.net/xyptd/The_race_to_build_the_greatest.mp3',
    })
    MusicPlayer.play()

end

function dealDistrictCards(count)
    local deck=findDistrictDeck()
    if not deck then log('WARNING: District deck GUID '..GUID.districtCards..' not found.'); return end
    for _,color in ipairs(G.players) do
        for _=1,count do deck.deal(1,color) end
    end
end

-- ============================================================
--  SELECTION PHASE
-- ============================================================

function recountPhysicalGold()
    -- G.gold is the spendable total. A short physical count means coins moved,
    -- stacked, or left the seat radius — restore the coins and keep the tracked
    -- value. Do not silently zero a player because the table scan found none.
    for _, color in ipairs(G.players or {}) do
        if color and color ~= '' then
        local p = PLAYER_POS[color]
        if p then
            local count = 0
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName() == 'Gold' then
                        local op = o.getPosition()
                        if math.sqrt((op.x-p.x)^2+(op.z-p.z)^2) <= 14 then
                            count = count + 1
                        end
                    end
                end)
            end
            local tracked = G.gold[color] or 0
            if count ~= tracked then
                debugLog('Gold recount: '..color..' logged='..tostring(tracked)..' physical='..count..' — keeping tracked gold.')
                log('Gold recount: '..color..' tracked '..tracked..'g, table '..count..'g. Keeping tracked gold.')
                if count < tracked then
                    takeFromBowl({x=p.x, y=p.y, z=p.z-4}, tracked - count)
                end
            end
        end
        end -- if color
    end
    updateGoldUI()
end

function beginSelectionPhase()
    if G.resetting then return end
    local ok, err = xpcall(function()

    G.roundNumber=G.roundNumber+1; G.phase='SELECTION'; G.chosenBy={}; G.chosenBy2={}; G.selectionStep=0; G.selectionBusy=false
    clearTurnTimer()
    if selectionPopupHide then selectionPopupHide() end
    G.turnAdvancePending = false; G.roundEnding = false
    setPhaseUI('SELECTION'); setRoundUI(); setCrownUI()
    setStatus('Selection Phase — Round '..G.roundNumber)
    log('=== Round '..G.roundNumber..' — Selection Phase ===')
    pcall(recountPhysicalGold)

    -- Reset all per-round ability state
    G.killedChar=nil;  G.bewitchedChar=nil; G.witchColor=nil
    G.robbedChar=nil;  G.thiefColor=nil
    G.bishopColor=nil; G.blackmailTargets={}; G.blackmailerColor=nil
    G.blackmailReal=nil; G.blackmailRealRank=nil; G.blackmailRealChar=nil; G.blackmailRealTokenGuid=nil
    G.spyData=nil;     G.artistBeautifyCount=0
    G.blackmailPending=nil; G.blackmailResolved=false
    G.magistrateColor=nil; G.warrantedChar=nil; G.warrantBuilds={}; G.magistratePending=nil
    G.targeting=nil

    G.selectionOrder={}
    G.chosenBy2={}
    G.twoPlayerDiscardPending=false
    G.botSeenChars={}

    if G.playerCount==2 then
        local colorA=G.players[G.crownIndex] or G.players[1]
        local colorB=G.players[(G.crownIndex%2)+1] or G.players[2]
        G.selectionOrder={colorA,colorB,colorA,colorB}
    elseif G.playerCount==3 then
        for i=0,2 do
            local idx=((G.crownIndex-1+i)%3)+1
            table.insert(G.selectionOrder, G.players[idx] or G.players[1])
        end
        for i=0,2 do
            local idx=((G.crownIndex-1+i)%3)+1
            table.insert(G.selectionOrder, G.players[idx] or G.players[1])
        end
    else
        for i=0,G.playerCount-1 do
            local idx=((G.crownIndex-1+i)%G.playerCount)+1
            local c = G.players[idx]
            if c then table.insert(G.selectionOrder, c) end
        end
    end
    -- Strip any nil entries that slipped in
    local cleanOrder = {}
    for _, c in ipairs(G.selectionOrder) do
        if c then table.insert(cleanOrder, c) end
    end
    G.selectionOrder = cleanOrder

    local gatherTime = gatherAllCharCards()  -- returns exact time needed
    pcall(gatherAllCharTokens)
    Wait.time(doDiscardPhase, gatherTime)

    end, function(e) return debug and debug.traceback and debug.traceback(e,2) or tostring(e) end)
    if not ok then
        printToAll('[Citadels] beginSelectionPhase error: '..tostring(err), {1,0.4,0.4})
        -- Still try to proceed so the game isn't stuck
        local gatherTime = gatherAllCharCards()
        pcall(gatherAllCharTokens)
        Wait.time(doDiscardPhase, gatherTime)
    end
end

function gatherAllCharCards()
    -- Build a set of all cast GUIDs for quick lookup
    local castSet = {}
    local castNameToRank = {}
    for rank=1,9 do
        local guid = G.gameCast[rank]
        if guid then
            castSet[guid] = rank
            local charName = CHAR_NAME[guid]
            if charName and charName ~= '' then castNameToRank[charName] = rank end
        end
    end

    -- Phase 1: pull any cast cards out of player hands onto the table.
    local pullDelay = 0
    for _, color in ipairs(G.players or {}) do
        -- Do not skip bot seats here. Character cards can end up hidden in a bot hand
        -- after effects like Theater or from hand-zone capture during physics movement.
        if color and color ~= '' then
            local p = Player[color]
            if p then
                local ok, hobjs = pcall(function() return p.getHandObjects() end)
                if ok and hobjs then
                    for _, hobj in ipairs(hobjs) do
                        pcall(function()
                            local g = nil
                            local name = nil
                            pcall(function() g = hobj.getGUID() end)
                            pcall(function() name = (hobj.getName() or ''):match('^%s*(.-)%s*$') end)
                            local rank = (g and castSet[g]) or (name and castNameToRank[name])
                            if rank then
                                -- Move cards directly into unique staging slots instead of
                                -- dropping them near player areas where they can stack.
                                local dropPos = charStagingPos(rank, 1)
                                local captured_obj = hobj
                                local captured_pos  = dropPos
                                Wait.time(function()
                                    if G.resetting or G.phase ~= 'SELECTION' then return end
                                    pcall(function()
                                        local freshObj = captured_obj
                                        if freshObj then
                                            freshObj.setPosition(captured_pos)
                                            freshObj.setRotation({0,0,180})
                                        end
                                    end)
                                end, pullDelay)
                                pullDelay = pullDelay + 0.15
                            end
                        end)
                    end
                end
            end
        end
    end

    -- Phase 2: move every cast card to staging.
    local castGuids = {}
    local castCount = 0
    for rank=1,9 do
        if G.gameCast[rank] then
            castGuids[G.gameCast[rank]] = true
            castCount = castCount + 1
        end
    end

    -- Phase 2 starts after all hand-pulls settle
    local phase2Start = pullDelay + 0.6
    Wait.time(function()
        if G.resetting or G.phase ~= 'SELECTION' then return end
        -- The whole body is wrapped: getAllObjects() can throw a null-key error from
        -- TTS's internal object collection when cards are still transiently merging
        -- into decks from the previous round's re-staging (see endRound comment above).
        -- That race isn't something we can prevent, so catch it and log it instead of
        -- letting it surface as an unhandled "[Global] Lua Error" every round.
        local ok, err = xpcall(function()
        -- Step A: extract any char cards trapped inside deck objects.
        -- Skip the table scan entirely when every cast card already resolves as a
        -- loose object — the common case once nothing merged.
        local anyTrapped = false
        for guid in pairs(castGuids) do
            if not obj(guid) then anyTrapped = true; break end
        end
        local trapped = {}
        if anyTrapped then
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.type == 'Deck' or o.type == 'DeckCustom' then
                        local ok, contents = pcall(function() return o.getObjects() end)
                        if ok and contents then
                            for _, entry in ipairs(contents) do
                                local entryGuid = entry and entry.guid
                                if entryGuid and castGuids[entryGuid] then
                                    table.insert(trapped, {deck=o.getGUID(), card=entryGuid})
                                end
                            end
                        end
                    end
                end)
            end
        end
        if #trapped > 0 then debugLog('Extracting '..#trapped..' char card(s) merged into decks.') end
        -- Extract one card per tick, re-resolving the deck by GUID each time.
        -- Taking several cards out of the same deck in one frame destroys the deck
        -- object mid-loop, and the next takeObject then throws a C#-side
        -- ArgumentNullException that no pcall can catch (the recurring
        -- "Value cannot be null. Parameter name: key" console error).
        for i, job in ipairs(trapped) do
            local spread = charStagingPos(i, 2)
            local captured = job
            Wait.time(function()
                if G.resetting or G.phase ~= 'SELECTION' then return end
                pcall(function()
                    local c = obj(captured.card)
                    if c then
                        -- Deck already dissolved; the card respawned loose.
                        c.setPosition(spread)
                        c.setRotation({0,0,180})
                    else
                        local d = obj(captured.deck)
                        if d and (d.type == 'Deck' or d.type == 'DeckCustom') then
                            d.takeObject({guid=captured.card, position=spread, smooth=false})
                        end
                    end
                end)
            end, i * 0.25)
        end

        -- Step B: move all cast cards to their staging spots.
        local cardOrder = {}
        for rank=1,9 do
            if G.gameCast[rank] then table.insert(cardOrder, G.gameCast[rank]) end
        end
        for idx, guid in ipairs(cardOrder) do
            local i = idx - 1
            -- Re-seat every cast card into its final staging slot before discard/setup.
            local dest = charStagingPos(i + 1, 0)
            local cg, cd = guid, dest
            Wait.time(function()
                if G.resetting or G.phase ~= 'SELECTION' then return end
                pcall(function()
                    local card = obj(cg)
                    if card then
                        card.setRotation({0,0,180})
                        liftThenPlace(card, cd)
                    end
                end)
            end, 0.6 + i * 0.12)
        end
        end, function(e) return debug and debug.traceback and debug.traceback(e,2) or tostring(e) end)
        if not ok then
            debugLog('gatherAllCharCards Phase 2 error (harmless — cards mid-merge): '..tostring(err))
        end
    end, phase2Start)

    -- Return the total time this function will take so the caller can schedule
    -- doDiscardPhase exactly when gathering is done, with a small buffer.
    local stagingTime = 0.6 + (castCount - 1) * 0.12  -- last card's delay
    local totalTime   = phase2Start + stagingTime + 1.2  -- +1.2s buffer for liftThenPlace arc
    return totalTime
end


-- Move cast character tokens into a visible row using lift-over to avoid hand zones
function gatherAllCharTokens()
    local i=0
    for rank=1,9 do
        local guid=G.gameCast[rank]
        if guid then
            local tokenGuid=CHAR_TOKEN[guid]
            if tokenGuid then
                -- Re-lookup by GUID inside pcall — captured references can go stale
                local dest={
                    x=TOKEN_ROW_POS.x+i*TOKEN_SPREAD_GAP,
                    y=TOKEN_ROW_POS.y,
                    z=TOKEN_ROW_POS.z,
                }
                local tg = tokenGuid  -- capture for closure
                local d  = dest
                local delay = i * 0.08
                Wait.time(function()
                    if G.resetting then return end
                    pcall(function()
                        local token = obj(tg)
                        if token then
                            token.setRotation({0,0,0})
                            liftThenPlace(token, d)
                        end
                    end)
                end, delay + 0.1)
                i=i+1
            end
        end
    end
end

-- Move warrant/threat markers to the play area only if their character is in the cast.
-- Markers NOT in the cast are left exactly where they are.
function setupSpecialMarkers()
    local hasMagistrate = false
    local hasBlackmailer = false
    for rank=1,9 do
        if G.gameCast[rank]==GUID.magistrate  then hasMagistrate=true  end
        if G.gameCast[rank]==GUID.blackmailer then hasBlackmailer=true end
    end

    if hasMagistrate then
        local warrantGuids = {GUID.warrant1, GUID.warrant2, GUID.warrant3}
        for i,guid in ipairs(warrantGuids) do
            local g,idx = guid,i
            pcall(function()
                local o = obj(g)
                if o then liftThenPlace(o, {
                    x=MARKER_POS.warrant.x+(idx-1)*1.5,
                    y=MARKER_POS.warrant.y,
                    z=MARKER_POS.warrant.z,
                }, (idx-1)*0.15) end
            end)
        end
        log('Magistrate in cast — warrant markers moved to table.')
    end

    if hasBlackmailer then
        local threatGuids = {GUID.threat1, GUID.threat2}
        for i,guid in ipairs(threatGuids) do
            local g,idx = guid,i
            pcall(function()
                local o = obj(g)
                if o then liftThenPlace(o, {
                    x=MARKER_POS.threat.x+(idx-1)*1.5,
                    y=MARKER_POS.threat.y,
                    z=MARKER_POS.threat.z,
                }, (idx-1)*0.15) end
            end)
        end
        log('Blackmailer in cast — threat markers moved to table.')
    end
end

-- Official selection discard tables.
-- 8 characters: rulebook p.3.  9 characters: rulebook p.8.
-- 2p/3p: 0 face-up, 1 face-down (p.7). Rank 4 cannot be discarded face-up (p.3)
-- but MAY be discarded face-down.
function selectionUsesNineCharacters()
    return G.gameCast ~= nil and G.gameCast[9] ~= nil
end

function selectionFaceUpDiscardCount()
    local pc = G.playerCount or 0
    if pc <= 3 then return 0 end
    if selectionUsesNineCharacters() then
        return ({[4]=3,[5]=2,[6]=1,[7]=0,[8]=0})[pc] or 0
    end
    return ({[2]=0,[3]=0,[4]=2,[5]=1,[6]=0,[7]=0,[8]=0})[pc] or 0
end

function selectionLastPlayerGetsFaceDown()
    -- 7p special rule applies only with 8 characters (p.3 *). With 9 characters
    -- the * moves to 8 players (p.8 *). 8p always uses 9 characters.
    local pc = G.playerCount or 0
    if pc == 8 then return true end
    if pc == 7 then return not selectionUsesNineCharacters() end
    return false
end

-- 3-player p.7: after each player has chosen one card, the third player
-- randomly discards one of the remaining five cards face-down.
function selectionRandomMidDiscard()
    if not G.activeCharGuids or #G.activeCharGuids == 0 then return nil end
    local discard = G.activeCharGuids[math.random(#G.activeCharGuids)]
    removeValue(G.activeCharGuids, discard)
    local dc = obj(discard)
    if dc then
        pcall(function()
            dc.setRotation({0,0,180})
            liftThenPlace(dc, {
                x=DISCARD_DOWN_POS.x+(math.random()-0.5)*1.5,
                y=DISCARD_DOWN_POS.y,
                z=DISCARD_DOWN_POS.z+(math.random()-0.5)*1.5,
            })
        end)
    end
    printToAll('3-player rule: one remaining character card was randomly discarded face-down.', {0.9,0.8,0.5})
    debugLog('3p random mid-round discard guid='..tostring(discard))
    return discard
end

function doDiscardPhase()
    if G.resetting then return end
    -- Pool = all cast characters that are valid this game
    local pool={}
    for rank=1,9 do
        local guid=G.gameCast[rank]
        if guid then table.insert(pool,guid) end
    end
    shuffle(pool)

    local faceUpCount=selectionFaceUpDiscardCount()

    -- Face-up discards first (never rank 4), matching the rulebook order.
    G.faceUpDiscards = G.faceUpDiscards or {}
    for k in pairs(G.faceUpDiscards) do G.faceUpDiscards[k] = nil end
    local fuDone=0; local i=1
    while fuDone<faceUpCount and i<=#pool do
        if CHAR_RANK[pool[i]]~=4 then
            local guid = pool[i]
            local card=obj(guid)
            if card then pcall(function()
                card.setRotation({0,0,0})
                liftThenPlace(card, {x=DISCARD_UP_POS.x+fuDone*CARD_SPREAD_GAP,y=DISCARD_UP_POS.y,z=DISCARD_UP_POS.z})
            end) end
            G.faceUpDiscards[guid] = true
            table.remove(pool,i); fuDone=fuDone+1
        else i=i+1 end
    end

    -- Then 1 face-down discard. Rank 4 is allowed here (p.3 only bans face-up).
    G.faceDownDiscardGuid = nil
    if #pool > 0 then
        local guid = pool[1]
        local card=obj(guid)
        if card then pcall(function()
            card.setRotation({0,0,180}); liftThenPlace(card, DISCARD_DOWN_POS)
        end) end
        G.faceDownDiscardGuid = guid
        table.remove(pool,1)
    end

    G.activeCharGuids=pool
    local castN = selectionUsesNineCharacters() and 9 or 8
    log('Selection discards: '..fuDone..' face-up, 1 face-down ('..castN..' characters, '..tostring(G.playerCount)..' players). '..#G.activeCharGuids..' cards to draft.')
    debugLog('Discarded '..fuDone..' face-up, 1 face-down. '..#G.activeCharGuids..' in selection pool.')
    advanceSelection()
end

function advanceSelection()
    if G.resetting then return end
    if selectionPopupHide then selectionPopupHide() end   -- never carry a popup across steps / into TURN
    G.selectionStep=G.selectionStep+1

    -- Last-player special rule: 7p with 8 characters (p.3), 8p with 9 characters (p.8).
    -- 7p with 9 characters does NOT use this rule — Player 7 already receives 2 cards.
    -- The last player receives the remaining pool card(s) PLUS the face-down discard.
    -- Add the face-down discard back into activeCharGuids so it gets spread to them.
    -- NOTE: we add the GUID unconditionally even if obj() returns nil (card may be inside a
    -- deck, in which case obj() returns nil but the GUID is still valid). The deck-extraction
    -- loop below will find and free it from any deck it ended up in.
    local isLastPlayerSpecial = selectionLastPlayerGetsFaceDown()
                              and G.selectionStep==G.playerCount
    if isLastPlayerSpecial and G.faceDownDiscardGuid then
        table.insert(G.activeCharGuids, G.faceDownDiscardGuid)
        -- Try to set rotation if the card is directly accessible
        local fdCard = obj(G.faceDownDiscardGuid)
        if fdCard then pcall(function() fdCard.setRotation({0,0,180}) end) end
        G.faceDownDiscardGuid = nil   -- consumed
        local lastColor = G.selectionOrder[G.selectionStep]
        logTo(lastColor, 'Special rule: you receive the last card AND the face-down discard. Both will be spread to you — drag your chosen one INTO YOUR HAND, then click confirm. Drag the other face-down to the CENTER OF THE TABLE.')
        printToAll('📋  '..lastColor..' receives the face-down discard (special '..G.playerCount..'-player rule).',{0.9,0.8,0.5})
    end

    local maxSelSteps
    if     G.playerCount==2 then maxSelSteps=4
    elseif G.playerCount==3 then maxSelSteps=6
    else   maxSelSteps=G.playerCount end

    if G.selectionStep>maxSelSteps then
        -- Discard ALL remaining cards face-down (not just the first one)
        for i,guid in ipairs(G.activeCharGuids) do
            local leftover = obj(guid)
            if leftover then
                pcall(function()
                    leftover.setRotation({0,0,180})
                    liftThenPlace(leftover,
                        {x=DISCARD_DOWN_POS.x+(math.random()-0.5)*1.5,
                         y=DISCARD_DOWN_POS.y,
                         z=DISCARD_DOWN_POS.z+(math.random()-0.5)*1.5},
                        (i-1)*0.1)
                end)
            end
        end
        G.activeCharGuids = {}
        log('All characters chosen. Starting turn phase.')
        btn('btnReady',false)
        -- Theater check: if someone has Theater, let them swap a character card first
        Wait.time(beginTheaterPhase,1.0)
        return
    end

    local color=G.selectionOrder[G.selectionStep]
    if not color then
        log('WARN: selectionOrder[' .. tostring(G.selectionStep) .. '] is nil — skipping step')
        G.selectionBusy = false
        Wait.time(advanceSelection, 0.3)
        return
    end
    local pos=PLAYER_POS[color]; local n=#G.activeCharGuids

    -- Extract any active char cards that were stacked into a deck by a previous chooser.
    -- We scan ALL decks proactively since obj(guid) may return nil OR the deck itself.
    local function deckContainsCardGuid(deckObj, cardGuid)
        if not deckObj or deckObj.type ~= 'Deck' or not cardGuid then return false end
        local ok, contents = pcall(function() return deckObj.getObjects() end)
        if not ok or not contents then return false end
        for _, entry in ipairs(contents) do
            if entry and entry.guid == cardGuid then return true end
        end
        return false
    end

    local function findDeckWithCardGuid(cardGuid)
        if not cardGuid then return nil end
        for _, candidate in ipairs(getAllObjects()) do
            local found = nil
            pcall(function()
                if candidate.type == 'Deck' and deckContainsCardGuid(candidate, cardGuid) then
                    found = candidate
                end
            end)
            if found then return found end
        end
        return nil
    end

    local extractDelay = 0
    local toExtract = {}   -- {deckGuid, cardGuid} pairs found
    local seenExtract = {}

    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if o.type == 'Deck' then
                local deckGuid = o.getGUID()
                local ok, contents = pcall(function() return o.getObjects() end)
                if ok and contents then
                    for _, entry in ipairs(contents) do
                        local entryGuid = entry and entry.guid
                        if entryGuid and contains(G.activeCharGuids, entryGuid) and not seenExtract[entryGuid] then
                            table.insert(toExtract, {deckGuid=deckGuid, cardGuid=entryGuid})
                            seenExtract[entryGuid] = true
                        end
                    end
                end
            end
        end)
    end

    for extractIdx, ex in ipairs(toExtract) do
        local cg, dg = ex.cardGuid, ex.deckGuid
        Wait.time(function()
            local stageOffset = (extractIdx-1)*CARD_SPREAD_GAP - (#toExtract-1)*CARD_SPREAD_GAP*0.5
            local stagePos = {
                x = STAGING_POS.x + stageOffset,
                y = LIFT_Y,
                z = STAGING_POS.z + (math.random()-0.5)*0.4
            }

            -- If the card is already loose, just re-stage it.
            local looseCard = obj(cg)
            if looseCard and looseCard.type ~= 'Deck' then
                pcall(function()
                    looseCard.setPosition(stagePos)
                    looseCard.setRotation({0,0,180})
                end)
                return
            end

            -- Re-fetch the deck by GUID, but fall back to a live deck scan if the
            -- card moved into a different deck after the first scan.
            local deck = obj(dg)
            if not deck or deck.type ~= 'Deck' or not deckContainsCardGuid(deck, cg) then
                deck = findDeckWithCardGuid(cg)
            end
            if not deck then return end
            pcall(function()
                deck.takeObject({
                    guid     = cg,
                    position = stagePos,
                    rotation = {0,0,180},
                    smooth   = false,
                })
            end)
        end, extractDelay)
        extractDelay = extractDelay + 0.22
    end

    -- Shuffle activeCharGuids before spreading so card positions don't reveal pass order
    do
        local t = G.activeCharGuids
        for i = #t, 2, -1 do
            local j = math.random(i)
            t[i], t[j] = t[j], t[i]
        end
    end

    -- Spread cards to the current chooser after any extraction is complete.
    -- Shuffle the spread order so card positions don't reveal rank information.
    -- Place cards 50% of the way between the player's seat and the table center so
    -- they land clear of built district cards (which sit at ~pos ± 6 units).
    local isSidePlayer = pos and math.abs(pos.x) > 40
    -- selX/selZ: the anchor point for the spread, pushed toward center
    local selX = pos and pos.x * 0.50 or 0
    local selZ = pos and pos.z * 0.50 or 0
    Wait.time(function()
        local fresh_n = #G.activeCharGuids
        local spreadOrder = {}
        for i=1,fresh_n do table.insert(spreadOrder, i) end
        for i=#spreadOrder,2,-1 do
            local j = math.random(i)
            spreadOrder[i],spreadOrder[j] = spreadOrder[j],spreadOrder[i]
        end
        for slot, srcIdx in ipairs(spreadOrder) do
            local guid = G.activeCharGuids[srcIdx]
            local card = obj(guid)
            if card and pos then
                local capturedCard = card
                local capturedSlot = slot
                local offset = (capturedSlot-1)*CARD_SPREAD_GAP - (fresh_n-1)*CARD_SPREAD_GAP*0.5
                if isSidePlayer then
                    pcall(function()
                        capturedCard.setRotation({0, 90, 180})
                        liftThenPlace(capturedCard, {
                            x = selX,
                            y = pos.y,
                            z = selZ + offset,
                        }, (capturedSlot-1)*0.06)
                    end)
                else
                    pcall(function()
                        capturedCard.setRotation({0, 0, 180})
                        liftThenPlace(capturedCard, {
                            x = selX + offset,
                            y = pos.y,
                            z = selZ,
                        }, (capturedSlot-1)*0.06)
                    end)
                end
            else
                -- Card not directly accessible — re-try after extraction settles.
                local capturedGuid = guid
                local capturedSlot = slot
                local offset = (capturedSlot-1)*CARD_SPREAD_GAP - (fresh_n-1)*CARD_SPREAD_GAP*0.5
                Wait.time(function()
                    local retryCard = obj(capturedGuid)
                    if retryCard and pos then
                        pcall(function()
                            retryCard.setRotation(isSidePlayer and {0,90,180} or {0,0,180})
                            liftThenPlace(retryCard, {
                                x = isSidePlayer and selX or selX + offset,
                                y = pos.y,
                                z = isSidePlayer and selZ + offset or selZ,
                            })
                        end)
                    end
                end, 0.5)
            end
        end
    end, extractDelay + 0.4)

    debugLog(color..' is choosing ('..n..' cards).')
    local pickNum = ''
    if G.playerCount==2 then
        -- Steps 1,3=colorA's turns; steps 2,4=colorB's turns. This is their 1st or 2nd pick.
        pickNum = (G.selectionStep<=2) and ' (1st character)' or ' (2nd character)'
    elseif G.playerCount==3 then
        pickNum = (G.selectionStep<=3) and ' (1st character)' or ' (2nd character)'
    end
    if not isBot(color) then
        logTo(color, '🃏 SELECTION: Drag your chosen character card INTO YOUR HAND (bottom of screen) or onto your player area — a popup will ask you to confirm it. You can also click "I\'ve Chosen My Character" instead. Any cards you are not keeping should be dragged face-down to the CENTER OF THE TABLE.'..pickNum)
    end
    setStatus(color..' is choosing'..pickNum..'...')
    setTurnUI('Selecting:\n'..color, color)
    btn('btnReady',true)

    -- Bot: auto-pick after cards have been spread (extraction + spread delay + 1s)
    if isBot(color) then
        btn('btnReady', false)  -- bot doesn't need the button
        clearTurnTimer()
        Wait.time(function()
            G.selectionBusy = true
            local think = (BOT and BOT.thinkDelay and BOT.thinkDelay(color, 0.9)) or 0.8
            Wait.time(function() botDoSelection(color) end, think)
        end, extractDelay + 1.0)
    else
        Wait.time(function()
            if G.phase == 'SELECTION' and G.selectionOrder and G.selectionOrder[G.selectionStep] == color then
                startTurnTimer('SELECTION', color)
            end
        end, extractDelay + 1.0)
    end

    -- Give the selection glow to the current chooser
end

-- Called when a player clicks a character card during selection phase
-- Replaces the fragile position-detection approach entirely
function onObjectClick(click_object, player_color)
    if G.phase ~= 'SELECTION' then return end
    if G.selectionBusy then return end

    -- Only respond to clicks on character cards that are in the active pool
    local clickedGuid = click_object.getGUID()
    if not contains(G.activeCharGuids, clickedGuid) then return end

    -- Only the current chooser can select
    local expected = G.selectionOrder[G.selectionStep]
    if player_color ~= expected then
        if expected then
            logTo(player_color, 'It is '..expected.."'s turn to choose, not yours.")
        end
        return
    end

    -- Register the pending selection and highlight the card
    G.pendingChoice = clickedGuid
    -- Visually mark the selected card (tilt it slightly as indicator)
    for _, guid in ipairs(G.activeCharGuids) do
        local c = obj(guid)
        if c then
            pcall(function()
                if guid == clickedGuid then
                    c.setRotation({15, 0, 180})  -- tilted = selected
                else
                    c.setRotation({0, 0, 180})   -- flat = not selected
                end
            end)
        end
    end

    logTo(player_color, 'Selected: '..CHAR_NAME[clickedGuid]..'. Click the button to confirm.')
    setStatus(player_color..' is selecting...')

end

function onBtnReady(player)
    if G.phase ~= 'SELECTION' then return end
    if selectionPopupHide then selectionPopupHide() end   -- side-panel button supersedes the popup
    if G.selectionBusy then logTo(player.color, 'Please wait...'); return end

    -- 2-player discard sub-step: player must discard one card face-down
    if G.twoPlayerDiscardPending then
        local expected = G.selectionOrder[G.selectionStep]
        if player.color ~= expected then
            logTo(player.color, 'Not your turn to discard!')
            return
        end
        -- If the player dragged a card physically rather than clicking it,
        -- scan for any activeCharGuids card that is no longer near the player's spread position.
        if not G.pendingChoice then
            local dpos = PLAYER_POS[player.color]
            -- Pass 1: loose cards — obj(guid) works normally
            for _, guid in ipairs(G.activeCharGuids) do
                local dc = obj(guid)
                if dc and dpos then
                    pcall(function()
                        local p = dc.getPosition()
                        local dist = math.sqrt((p.x-dpos.x)^2+(p.z-dpos.z)^2)
                        if dist > 18 then
                            G.pendingChoice = guid
                        end
                    end)
                    if G.pendingChoice then break end
                end
            end
            -- Pass 2: card may have been stacked into a Deck (obj returns nil for cards
            -- inside a deck). Scan all Deck objects for any active char card GUID.
            if not G.pendingChoice and dpos then
                for _, o in ipairs(getAllObjects()) do
                    if G.pendingChoice then break end
                    pcall(function()
                        if o.type == 'Deck' then
                            local ok, contents = pcall(function() return o.getObjects() end)
                            if ok and contents then
                                for _, entry in ipairs(contents) do
                                    if contains(G.activeCharGuids, entry.guid) then
                                        local dp = o.getPosition()
                                        local dist = math.sqrt((dp.x-dpos.x)^2+(dp.z-dpos.z)^2)
                                        if dist > 18 then
                                            -- Extract the card from the deck before discarding
                                            local cg = entry.guid
                                            pcall(function()
                                                o.takeObject({
                                                    guid     = cg,
                                                    position = {x=dp.x, y=dp.y+1, z=dp.z},
                                                    smooth   = false,
                                                })
                                            end)
                                            G.pendingChoice = cg
                                        end
                                        break
                                    end
                                end
                            end
                        end
                    end)
                end
            end
            if G.pendingChoice then
                logTo(player.color, 'Detected card moved away — selected for discard. Press button to confirm.')
            end
        end
        if not G.pendingChoice then
            logTo(player.color, 'Click one of the cards spread near you to select it for discard, then press the red button.')
            return
        end
        -- Discard the chosen card face-down
        local discardGuid = G.pendingChoice
        G.pendingChoice   = nil
        G.twoPlayerDiscardPending = false
        local dcard = obj(discardGuid)
        if dcard then
            pcall(function()
                dcard.setRotation({0,0,180})
                liftThenPlace(dcard, {x=DISCARD_DOWN_POS.x+(math.random()-0.5),
                                       y=DISCARD_DOWN_POS.y,
                                       z=DISCARD_DOWN_POS.z+(math.random()-0.5)})
            end)
        end
        removeValue(G.activeCharGuids, discardGuid)
        logTo(player.color, 'Card discarded face-down. Passing remaining cards...')
        debugLog(player.color..' discarded a card face-down (mid-round discard, step '..G.selectionStep..').')
        -- Restore button to normal label/colour
        UI.setAttribute('btnReady','text',"I've Chosen My Character")
        UI.setAttribute('btnReady','tooltip','Confirm your character selection.')
        UI.setAttribute('btnReady','colors','#1A5276|#2E86C1|#154360|#1A5276')
        btn('btnReady', false)
        Wait.time(function()
            G.selectionBusy = false
            advanceSelection()
        end, 0.5)
        return
    end

    local expected = G.selectionOrder[G.selectionStep]
    if not expected then return end
    if player.color ~= expected then
        logTo(player.color, 'Not your turn to choose! Waiting for '..expected..'.')
        return
    end

    -- If no card was clicked on the table, check whether the player dragged one
    -- into their hand zone. Cards may be individual OR stacked into a deck in hand.
    if not G.pendingChoice then
        local handObjects = Player[player.color] and Player[player.color].getHandObjects() or {}
        for _, hobj in ipairs(handObjects) do
            pcall(function()
                local guid = hobj.getGUID()
                if contains(G.activeCharGuids, guid) then
                    G.pendingChoice = guid
                end
            end)
            if G.pendingChoice then break end
            -- Deck in hand: player stacked character cards together — search inside
            if not G.pendingChoice then
                pcall(function()
                    if hobj.type == 'Deck' then
                        local ok, contained = pcall(function() return hobj.getObjects() end)
                        if ok and contained then
                            for _, entry in ipairs(contained) do
                                if contains(G.activeCharGuids, entry.guid) then
                                    local takePos = PLAYER_POS[player.color] or {x=0,y=1.5,z=0}
                                    pcall(function()
                                        if hobj.getPosition then takePos = PLAYER_POS[player.color] or hobj.getPosition() end
                                        hobj.takeObject({
                                            guid     = entry.guid,
                                            position = {x=takePos.x, y=takePos.y+2, z=takePos.z-3},
                                            smooth   = false,
                                        })
                                    end)
                                    G.pendingChoice = entry.guid
                                end
                            end
                        end
                    end
                end)
            end
            if G.pendingChoice then break end
        end
    end

    -- A rejected confirm used to leave G.pendingChoice pointing at a card the
    -- player had already returned. Prefer the pool card that is in hand now.
    do
        local lockInNow = (type(player) == 'table') and rawget(player, 'lockIn')
        if not lockInNow then
            local handPool = {}
            local handNow = Player[player.color] and Player[player.color].getHandObjects() or {}
            for _, hobj in ipairs(handNow) do
                pcall(function()
                    if hobj.type == 'Deck' then
                        local ok, contained = pcall(function() return hobj.getObjects() end)
                        if ok and contained then
                            for _, entry in ipairs(contained) do
                                if contains(G.activeCharGuids, entry.guid) then
                                    table.insert(handPool, entry.guid)
                                end
                            end
                        end
                    else
                        local g = hobj.getGUID()
                        if contains(G.activeCharGuids, g) then table.insert(handPool, g) end
                    end
                end)
            end
            if #handPool == 1 then
                G.pendingChoice = handPool[1]
            elseif #handPool == 0 and G.pendingChoice then
                local pendingObj = obj(G.pendingChoice)
                local stillHeldElsewhere = false
                for _, other in ipairs(G.players or {}) do
                    if other ~= player.color then
                        local op = Player[other]
                        if op then
                            for _, h in ipairs(op.getHandObjects() or {}) do
                                pcall(function()
                                    if h.getGUID() == G.pendingChoice then stillHeldElsewhere = true end
                                end)
                            end
                        end
                    end
                end
                if stillHeldElsewhere or not contains(G.activeCharGuids, G.pendingChoice) or not pendingObj then
                    G.pendingChoice = nil
                end
            elseif #handPool > 1 then
                -- Leave pendingChoice; the extras check below rejects and clears it.
            end
        end
    end

    if not G.pendingChoice then
        logTo(player.color, 'Select a character card first — click it on the table, or drag it into your hand, then click here.')
        return
    end

    -- Block if the player has MORE than one character card in their hand
    -- (they may have accidentally grabbed two from the pool)
    local handCheck = Player[player.color] and Player[player.color].getHandObjects() or {}
    local charCardsInHand = {}
    for _, hobj in ipairs(handCheck) do
        pcall(function()
            if hobj.type == 'Deck' then
                local ok, contained = pcall(function() return hobj.getObjects() end)
                if ok and contained then
                    for _, entry in ipairs(contained) do
                        if contains(G.activeCharGuids, entry.guid) or entry.guid == G.pendingChoice then
                            table.insert(charCardsInHand, entry.guid)
                        end
                    end
                end
            else
                local g = hobj.getGUID()
                if contains(G.activeCharGuids, g) or g == G.pendingChoice then
                    table.insert(charCardsInHand, g)
                end
            end
        end)
    end
    -- On second picks (2p steps 3-4, 3p steps 4-6) player already holds their first card.
    -- On the last pick of 7p (8 chars) / 8p (9 chars) the player holds the pool card
    -- AND the face-down discard (2 cards). 7p with 9 chars still sees 2 pool cards.
    local isSecondPick = (G.playerCount==2 and G.selectionStep>2)
                      or (G.playerCount==3 and G.selectionStep>3)
                      or (G.playerCount==7 and G.selectionStep==7)
                      or (G.playerCount==8 and G.selectionStep==8)
    if #charCardsInHand > (isSecondPick and 2 or 1) then
        -- TTS click handlers receive Player userdata. Custom fields such as
        -- lockIn exist only on the plain table passed by confirmThroughReady.
        -- rawget avoids a metamethod error if a table stub rejects unknown fields.
        local lockIn = (type(player) == 'table') and rawget(player, 'lockIn')
        if not lockIn then
            logTo(player.color, 'You have '..#charCardsInHand..' character cards in your hand — return extras to the table first, then click confirm.')
            G.pendingChoice = nil
            return
        end
        -- Popup Yes / timer lock-in named an explicit card: keep it, and let
        -- selectionReturnUnchosenCards below send the extras back to the table.
        logTo(player.color, 'You had '..#charCardsInHand..' character cards in your hand — keeping '..(CHAR_NAME[G.pendingChoice] or 'your choice')..'; the other card(s) go back to the table.')
    end

    -- Make sure the pending choice is still in the pool (race condition safety)
    if not contains(G.activeCharGuids, G.pendingChoice) then
        logTo(player.color, 'That card is no longer available. Please click another.')
        G.pendingChoice = nil
        return
    end

    -- Lock out further interaction
    G.selectionBusy = true
    btn('btnReady', false)
    clearTurnTimer()

    local chosenGuid = G.pendingChoice
    G.pendingChoice  = nil

    -- 2p steps 3-4 and 3p steps 4-6 are SECOND picks → store in chosenBy2
    -- Without this, the second pick overwrites the first pick in chosenBy and
    -- the first character is lost from turnOrder entirely.
    if (G.playerCount==2 and G.selectionStep>=3)
    or (G.playerCount==3 and G.selectionStep>=4) then
        G.chosenBy2[player.color] = chosenGuid
    else
        G.chosenBy[player.color] = chosenGuid
    end
    removeValue(G.activeCharGuids, chosenGuid)

    -- Any other pool card the player still holds (hand or area) goes back to the
    -- table now; otherwise it stays in their hand and never reaches the next chooser.
    if selectionReturnUnchosenCards then
        pcall(selectionReturnUnchosenCards, player.color, chosenGuid)
    end

    -- Move chosen card in front of the player, unless they already have it in hand
    local card = obj(chosenGuid)
    local pos  = PLAYER_POS[player.color]
    local inHand = false
    if card then
        local handObjects = Player[player.color] and Player[player.color].getHandObjects() or {}
        for _, hobj in ipairs(handObjects) do
            pcall(function()
                if hobj.getGUID() == chosenGuid then inHand = true end
            end)
            if inHand then break end
        end
    end
    if card and pos and not inHand then
        pcall(function()
            card.setRotation({0, 0, 180})
            -- Offset 2nd character card slightly so they don't overlap
            local isSecondCard = (G.playerCount==2 and G.selectionStep>=3) or (G.playerCount==3 and G.selectionStep>=4)
            local zOff = isSecondCard and -5.5 or -3.5
            liftThenPlace(card, {x=pos.x, y=pos.y, z=pos.z + zOff})
        end)
    end

    -- Reset tilt on remaining cards
    for _, guid in ipairs(G.activeCharGuids) do
        local c = obj(guid)
        if c then pcall(function() c.setRotation({0, 0, 180}) end) end
    end

    local charName = CHAR_NAME[chosenGuid] or '?'
    logTo(player.color, 'You chose '..charName..'. Your secret is safe!')
    debugLog(player.color..' has chosen their character (step '..G.selectionStep..').')

    -- 2p: after steps 2 and 3 the picker chooses one card to discard face-down (p.7).
    -- 3p: after step 3 (P3's first pick) one remaining card is discarded at random (p.7).
    local needsMidDiscard = (G.playerCount==2 and (G.selectionStep==2 or G.selectionStep==3))
                         or (G.playerCount==3 and G.selectionStep==3)
    if needsMidDiscard then
        if G.playerCount==3 then
            Wait.time(function()
                selectionRandomMidDiscard()
                G.selectionBusy = false
                advanceSelection()
            end, 0.6)
            return
        end
        Wait.time(function()
            G.selectionBusy = false
            G.twoPlayerDiscardPending = true
            -- Show remaining cards spread toward the center of the table (50% of seat
            -- distance) so they don't land on top of built district cards.
            local fresh_n = #G.activeCharGuids
            local dpos = PLAYER_POS[player.color]
            local isSide = dpos and math.abs(dpos.x) > 40
            local selX = dpos and dpos.x * 0.50 or 0
            local selZ = dpos and dpos.z * 0.50 or 0
            for i, guid in ipairs(G.activeCharGuids) do
                local dc = obj(guid)
                if dc and dpos then
                    local ci, fresh_ni = i, fresh_n
                    local offset = (ci-1)*CARD_SPREAD_GAP - (fresh_ni-1)*CARD_SPREAD_GAP*0.5
                    if isSide then
                        pcall(function()
                            dc.setRotation({0, 90, 180})
                            liftThenPlace(dc, {
                                x = selX,
                                y = dpos.y,
                                z = selZ + offset,
                            }, (ci-1)*0.06)
                        end)
                    else
                        pcall(function()
                            dc.setRotation({0, 0, 180})
                            liftThenPlace(dc, {
                                x = selX + offset,
                                y = dpos.y,
                                z = selZ,
                            }, (ci-1)*0.06)
                        end)
                    end
                end
            end
            logTo(player.color, '🗑️  MID-ROUND DISCARD: Your chosen character is safe. You must drag ONE of the '..fresh_n..' remaining cards to the CENTER OF THE TABLE face-down, then press ✖ Confirm Discard. The rest will pass to the next player.')
            setStatus('⚠️  '..player.color..': drag 1 card to center face-down,\nthen press Confirm Discard!')
            UI.setAttribute('btnReady','text','Confirm Discard')
            UI.setAttribute('btnReady','tooltip','Confirm which card to discard face-down. Click a card first to select it, then press this button.')
            UI.setAttribute('btnReady','colors','#922B21|#E74C3C|#641E16|#922B21')
            btn('btnReady', true)
        end, 0.6)
        return
    end

    Wait.time(function()
        G.selectionBusy = false
        advanceSelection()
    end, 0.5)
end

-- ============================================================
--  SELECTION CONFIRM POPUP
--  When the active human chooser drops a pool character card into their hand
--  or onto their player area, a per-player XML popup (pnlSelConfirm) asks them
--  to confirm the pick right there instead of walking to the side panel.
--  "Yes" routes through onBtnReady, so every existing rule (hand-count check,
--  2p/3p second picks, mid-round discards) still applies; "No" just dismisses.
--  The same "eligible card" scan backs the selection timer: on expiry a card
--  the player already placed is locked in before falling back to a random pick.
--  Lives in an IIFE because the main chunk sits at the 200-local limit.
-- ============================================================
;(function()
local POPUP_ID    = 'pnlSelConfirm'
-- Player-area radius around PLAYER_POS. The selection spread lands ~14+ units
-- from the seat and built districts sit at seat ± 6, so 10 only catches cards
-- deliberately put on the player's own mat.
local AREA_RADIUS = 10
local popup = { guid = nil, color = nil, step = nil }

-- Set of card GUIDs in this player's hand (loose cards or inside a hand deck).
local function handGuidSet(color)
    local found = {}
    local p = color and Player[color]
    if not p then return found end
    local ok, hobjs = pcall(function() return p.getHandObjects() end)
    if not ok or not hobjs then return found end
    for _, h in ipairs(hobjs) do
        pcall(function()
            if h.type == 'Deck' then
                local ok2, contents = pcall(function() return h.getObjects() end)
                if ok2 and contents then
                    for _, e in ipairs(contents) do
                        if e and e.guid then found[e.guid] = true end
                    end
                end
            else
                found[h.getGUID()] = true
            end
        end)
    end
    return found
end

local function cardInPlayerArea(color, guid)
    local pp = PLAYER_POS[color]
    local c  = obj(guid)
    if not pp or not c or c.type == 'Deck' then return false end
    local ok, p = pcall(function() return c.getPosition() end)
    if not ok or not p then return false end
    return math.sqrt((p.x-pp.x)^2 + (p.z-pp.z)^2) <= AREA_RADIUS
end

-- 'hand' | 'area' | nil for one pool card relative to `color`.
local function locateEligible(color, guid, handSet)
    handSet = handSet or handGuidSet(color)
    if handSet[guid] then return 'hand' end
    if cardInPlayerArea(color, guid) then return 'area' end
    return nil
end

local function isActiveHumanChooser(color)
    if G.phase ~= 'SELECTION' or G.resetting then return false end
    if not color or color == '' or isBot(color) then return false end
    return (G.selectionOrder and G.selectionOrder[G.selectionStep]) == color
end

function selectionPopupHide()
    popup.guid, popup.color, popup.step = nil, nil, nil
    pcall(function() HUD.setDragShown(POPUP_ID, false) end)
end

local function showPopup(color, guid, where)
    if popup.guid == guid and popup.color == color and popup.step == G.selectionStep then return end
    local name  = CHAR_NAME[guid] or '?'
    local rank  = CHAR_RANK[guid]
    local label = rank and (name..' (#'..rank..')') or name
    local pickNum = ''
    if (G.playerCount == 2 and G.selectionStep > 2) or (G.playerCount == 3 and G.selectionStep > 3) then
        pickNum = ' as your 2nd character'
    end
    local whereTxt = (where == 'hand') and 'in your hand' or 'on your player area'
    popup.guid, popup.color, popup.step = guid, color, G.selectionStep
    pcall(function()
        UI.setValue('txtSelConfirm', label..' is '..whereTxt..'. Choose '..label..pickNum..'?')
        UI.setAttribute('btnSelConfirmYes', 'text', 'Yes, choose '..name)
        HUD.setDragShown(POPUP_ID, true, color)
    end)
end

-- Called first thing from onObjectDrop. Returns true when the dropped object is
-- a pool character card (so the district / gold handlers skip it), whether or
-- not a popup was shown.
function selectionPopupOnDrop(player_color, dropped_object)
    if G.phase ~= 'SELECTION' or not dropped_object then return false end
    local ok, guid = pcall(function() return dropped_object.getGUID() end)
    if not ok or not guid or not contains(G.activeCharGuids or {}, guid) then return false end
    if not player_color or player_color == '' then return true end   -- script-driven move
    if isBot(player_color) then return true end
    local expected = G.selectionOrder and G.selectionOrder[G.selectionStep]
    if expected ~= player_color then
        if expected then logTo(player_color, 'It is '..expected.."'s turn to choose a character, not yours.") end
        return true
    end
    if G.selectionBusy or G.twoPlayerDiscardPending then return true end
    local step = G.selectionStep
    -- Hand-zone membership lags the drop by a tick; re-check once the card settles.
    Wait.time(function()
        if not isActiveHumanChooser(player_color) or G.selectionStep ~= step then return end
        if G.selectionBusy or G.twoPlayerDiscardPending then return end
        if not contains(G.activeCharGuids or {}, guid) then return end
        local where = locateEligible(player_color, guid)
        if G.pendingChoice == guid then G.pendingChoice = nil end
        if where then
            showPopup(player_color, guid, where)
        elseif popup.guid == guid then
            selectionPopupHide()   -- the offered card was moved back out of hand / area
        end
    end, 0.3)
    return true
end

-- First pool character card this player has in hand, else on their area.
-- Returns guid, 'hand'|'area' — or nil.
function selectionFindEligibleCharCard(color)
    if not color or color == '' then return nil end
    local handSet = handGuidSet(color)
    for _, guid in ipairs(G.activeCharGuids or {}) do
        if handSet[guid] then return guid, 'hand' end
    end
    for _, guid in ipairs(G.activeCharGuids or {}) do
        if cardInPlayerArea(color, guid) then return guid, 'area' end
    end
    return nil
end

-- Pull `guid` out of a deck the player stacked in their hand, dropping it at the
-- hand-eject spot. Returns true when a take was issued.
local function takeFromHandDeck(color, guid)
    local p = color and Player[color]
    if not p then return false end
    local ok, hobjs = pcall(function() return p.getHandObjects() end)
    if not ok or not hobjs then return false end
    for _, h in ipairs(hobjs) do
        local taken = false
        pcall(function()
            if h.type ~= 'Deck' then return end
            for _, e in ipairs(h.getObjects() or {}) do
                if e and e.guid == guid then
                    h.takeObject({guid = guid, position = handEjectPos(color),
                                  rotation = {0, 0, 180}, smooth = false})
                    taken = true
                    return
                end
            end
        end)
        if taken then return true end
    end
    return false
end

-- After `color`'s pick is final, send every OTHER pool card still in their hand
-- or on their area back to the centre staging row, face-down, so the next
-- chooser gets it. Only G.activeCharGuids is scanned, so a 1st character that
-- was already locked in (2p / 3p second picks) is never touched. Hand cards are
-- teleported clear of the hand zone before gliding (see liftThenPlace).
-- Returns the number of cards sent back.
function selectionReturnUnchosenCards(color, keepGuid)
    if not color or color == '' then return 0 end
    local handSet = handGuidSet(color)
    local n = 0
    for _, guid in ipairs(G.activeCharGuids or {}) do
        if guid ~= keepGuid then
            local where = locateEligible(color, guid, handSet)
            if where then
                n = n + 1
                local dest = charStagingPos(n, 1)
                local card = obj(guid)
                if card and card.type ~= 'Deck' then
                    pcall(function() card.setRotation({0, 0, 180}) end)
                    liftThenPlace(card, dest)          -- hand-aware: teleports out first
                elseif where == 'hand' and takeFromHandDeck(color, guid) then
                    local cg = guid
                    Wait.time(function()
                        local c = obj(cg)
                        if c then pcall(function()
                            c.setRotation({0, 0, 180})
                            c.setPositionSmooth(dest, false, false)
                        end) end
                    end, 0.3)
                end
                debugLog(color..': returned unchosen '..(CHAR_NAME[guid] or '?')..' from '..where..' to the table.')
            end
        end
    end
    if n > 0 then
        logTo(color, '↩ '..n..' other character card'..(n == 1 and '' or 's')..' you had taken '..(n == 1 and 'was' or 'were')..' returned to the table for the next player.')
    end
    return n
end

-- Confirm `guid` for `color` through the regular btnReady flow.
-- force=true (popup Yes, timer lock-in): the card is explicit, so extra pool
-- cards in the hand do not block the pick — onBtnReady returns them instead.
-- Returns true when the selection was registered.
local function confirmThroughReady(color, guid, force)
    selectionPopupHide()
    G.pendingChoice = guid
    onBtnReady({color = color, lockIn = force and true or nil})
    if contains(G.activeCharGuids or {}, guid) then
        -- onBtnReady refused (e.g. extra character cards in hand) and already
        -- told the player why. Drop the pending choice so a later btnReady
        -- press re-scans the hand instead of reusing this card.
        if G.pendingChoice == guid then G.pendingChoice = nil end
        return false
    end
    return true
end

-- Timer fallback: lock in a card the player already placed in hand / on their
-- area. Returns true when a card was locked in; false → caller auto-picks.
-- Forced: with two pool cards in hand (the live "Thief + Trader" case) the first
-- one found is kept and the other goes back to the table, instead of the hand
-- check refusing and a random auto-pick leaving both cards stuck in the hand.
function selectionLockInEligibleCard(color)
    if not isActiveHumanChooser(color) then return false end
    if G.selectionBusy or G.twoPlayerDiscardPending then return false end
    local guid, where = selectionFindEligibleCharCard(color)
    if not guid then return false end
    debugLog(color..' timer lock-in: '..(CHAR_NAME[guid] or '?')..' found in '..where)
    return confirmThroughReady(color, guid, true)
end

function onSelConfirmYes(player)
    local color = player and player.color
    local guid  = popup.guid
    if not guid then selectionPopupHide(); return end
    if color ~= popup.color then return end   -- only the player it was shown to may answer
    if not isActiveHumanChooser(color) or G.selectionStep ~= popup.step
       or G.selectionBusy or G.twoPlayerDiscardPending
       or not contains(G.activeCharGuids or {}, guid) then
        selectionPopupHide()
        logTo(color, 'That character card is no longer available to choose.')
        return
    end
    confirmThroughReady(color, guid, true)
end

function onSelConfirmNo(player)
    local color = player and player.color
    if popup.color and color ~= popup.color then return end
    local name = popup.guid and CHAR_NAME[popup.guid]
    selectionPopupHide()
    if color and name then
        logTo(color, 'Not choosing '..name..' yet. Drop another character card into your hand or onto your area to be asked again, or use the side-panel button when ready.')
    end
end
end)() -- selection confirm popup scope (locals limit)

-- ============================================================
--  HELPERS: character name lookup by rank in current cast
-- ============================================================
local function charNameForRank(rank)
    local guid = G.gameCast[rank]
    return guid and CHAR_NAME[guid] or ('Rank '..rank)
end

local function colorForChar(guid)
    for color, cg in pairs(G.chosenBy) do
        if cg == guid then return color end
    end
    for color, cg in pairs(G.chosenBy2 or {}) do
        if cg == guid then return color end
    end
    return nil
end

local function richestPlayer(excludeColor)
    -- Returns the player (other than excludeColor) with the most gold.
    -- In a tie, returns the first one found in seat order.
    local best, bestG = nil, -1
    for _, c in ipairs(G.players) do
        if c ~= excludeColor and (G.gold[c] or 0) > bestG then
            best=c; bestG=(G.gold[c] or 0)
        end
    end
    return best, bestG
end

function richestPlayersTied(excludeColor)
    -- All opponents tied for the most gold. Used when Abbot must choose among tied leaders.
    local _, bestG = richestPlayer(excludeColor)
    local tied = {}
    if bestG == nil or bestG < 0 then return tied, bestG end
    for _, c in ipairs(G.players or {}) do
        if c ~= excludeColor and (G.gold[c] or 0) == bestG then
            table.insert(tied, c)
        end
    end
    return tied, bestG
end

local function countDistrictType(color, dtype)
    -- Count districts of dtype in city.
    -- School of Magic counts as any type for income (auto-applied to queried type).
    -- Haunted Quarter only counts for end-game scoring, NOT income.
    local base = (G.buildTypes[color] and G.buildTypes[color][dtype]) or 0
    if hasUnique and hasUnique(color,'School of Magic') then
        base = base + 1
    end
    return base
end

local function incomeForChar(charGuid, color)
    -- Returns gold income from rank ability based on districts
    local rank = CHAR_RANK[charGuid]
    local dtype = ({[4]='noble',[5]='religious',[6]='trade',[7]=nil,[8]='military'})[rank]
    if not dtype then return 0 end
    return countDistrictType(color, dtype)
end

-- ============================================================
--  ABILITY BUTTON TEXT per character
-- ============================================================
local ABILITY_LABEL = {
    -- Rank 1
    [GUID and GUID.assassin]    = {'Kill rank (skip their turn)',''},
    [GUID and GUID.witch]       = {'Bewitch rank (take their turn)',''},
    [GUID and GUID.magistrate]  = {'Place warrant on a rank',''},
    -- Rank 2
    [GUID and GUID.thief]       = {'Rob rank (steal all gold on reveal)',''},
    [GUID and GUID.spy]         = {'Spy (count district type, gain cards)',''},
    [GUID and GUID.blackmailer] = {'Threaten rank (pay or be exposed)',''},
    -- Rank 3
    [GUID and GUID.magician]    = {'Swap hands with a player','Discard cards, then Draw replacements'},
    [GUID and GUID.wizard]      = {"Look at a player's hand, keep 1",''},
    [GUID and GUID.seer]        = {'Take 1 random card from each player',''},
    -- Rank 4
    [GUID and GUID.king]        = {'Take crown + 1g per noble district',''},
    [GUID and GUID.emperor]     = {'Give crown, take 1g or card',''},
    [GUID and GUID.patrician]   = {'Take crown + 1 card per noble district',''},
    -- Rank 5
    [GUID and GUID.bishop]      = {'Gain 1g per religious district',''},
    [GUID and GUID.abbot]       = {'Religious income (gold and/or cards)','Collect 1g from richest player'},
    [GUID and GUID.cardinal]    = {'Gain 1 card per religious district',''},
    -- Rank 6
    [GUID and GUID.merchant]    = {'Gain 1g per trade district + bonus 1g',''},
    [GUID and GUID.alchemist]   = {'Refund all gold spent to build at end of turn',''},
    [GUID and GUID.trader]      = {'Gain 1g per trade district (trade builds ignore limit)',''},
    -- Rank 7
    [GUID and GUID.architect]   = {'Draw 2 cards (build up to 3 districts)',''},
    [GUID and GUID.navigator]   = {'Take 4 Gold','Draw 4 Cards'},
    [GUID and GUID.scholar]     = {'Draw 7 cards, keep 1, shuffle rest',''},
    -- Rank 8
    [GUID and GUID.warlord]     = {'Destroy a district (pay cost-1)','Gain 1g per military district'},
    [GUID and GUID.diplomat]    = {'Swap a district with a player (pay diff)','Gain 1g per military district'},
    [GUID and GUID.marshal]     = {'Gain 1g per military district','Seize district costing ≤3 (pay its cost)'},
    -- Rank 9
    [GUID and GUID.queen]       = {'Gain 3g (if seated next to rank 4)',''},
    [GUID and GUID.artist]      = {'Spend 1g to beautify a district (+1 pt)',''},
    [GUID and GUID.taxcollector]= {'Collect all tax gold from the plate',''},
}

-- Per-character tooltip text shown on the Use Ability buttons.
-- Index [1] = btnAbility tooltip, [2] = btnAbility2 tooltip.
local ABILITY_TOOLTIP = {
    -- Rank 1
    [GUID and GUID.assassin]    = {
        'Name a character rank. If any player chose that character, their turn is skipped this round.',
        ''},
    [GUID and GUID.witch]       = {
        'Gather first, then name a character rank to bewitch. Your turn pauses — you cannot build. When the bewitched character is called, they gather only (turn auto-ends). Then you resume as that character: use their abilities, build in your city with your gold.',
        ''},
    [GUID and GUID.magistrate]  = {
        'Place 3 face-down warrants on character ranks. If the signed-warrant player pays to build, you may reveal it and confiscate that first paid district. They get their gold back. Framework, unpaid Necropolis, and a district you already own cannot be confiscated.',
        ''},
    -- Rank 2
    [GUID and GUID.thief]       = {
        'Name a character rank. When that character is revealed, you immediately steal all their gold.',
        ''},
    [GUID and GUID.spy]         = {
        'Choose a player and a district type. Look at their hand. For each matching card, take 1g from them and draw 1 card from the deck.',
        ''},
    [GUID and GUID.blackmailer] = {
        'Place a threat token on up to 2 character ranks. When threatened characters reveal, they must pay half their gold to you or risk being exposed.',
        ''},
    -- Rank 3
    [GUID and GUID.magician]    = {
        "Choose a player to swap your entire hand with theirs. Neither of you may look at the other's cards during the swap.",
        'Discard any number of cards from your hand face-down. Draw the same number from the district deck.'},
    [GUID and GUID.wizard]      = {
        'Choose a player, look at their entire hand privately, then take one card of your choice. You may build it this turn at normal cost.',
        ''},
    [GUID and GUID.seer]        = {
        "Take 1 random card from each other player's hand. Then give each of them 1 card back from your hand. Build limit becomes 2.",
        ''},
    -- Rank 4
    [GUID and GUID.king]        = {
        'Take the crown — you choose turn order next round. Gain 1 gold for each noble (yellow) district in your city.',
        ''},
    [GUID and GUID.emperor]     = {
        'Give the crown to a different player (not yourself, not the current holder). Take 1 gold OR 1 random district card from that player. Gain 1g per noble district.',
        ''},
    [GUID and GUID.patrician]   = {
        'Take the crown — you choose turn order next round. Draw 1 card for each noble (yellow) district in your city.',
        ''},
    -- Rank 5
    [GUID and GUID.bishop]      = {
        'Gain 1 gold for each religious (blue) district in your city. Rank 8 cannot use its ability on your districts this round.',
        ''},
    [GUID and GUID.abbot]       = {
        'Gain gold and/or cards equal to your number of religious (blue) districts — you split the total however you like.',
        'Collect 1 gold from whichever other player has the most gold (you choose in a tie).'},
    [GUID and GUID.cardinal]    = {
        'Draw 1 card for each religious (blue) district in your city. When you build a district and lack gold, you may automatically borrow the difference from another player (1 card per 1g borrowed).',
        ''},
    -- Rank 6
    [GUID and GUID.merchant]    = {
        'Gain 1 gold per trade (green) district in your city, plus 1 bonus gold.',
        ''},
    [GUID and GUID.alchemist]   = {
        'All gold you spend building districts this turn is fully refunded at End Turn. Activate this ability before building.',
        ''},
    [GUID and GUID.trader]      = {
        'Gain 1 gold per trade (green) district. Trade districts do not count toward your build limit; you may still build 1 non-trade district.',
        ''},
    -- Rank 7
    [GUID and GUID.architect]   = {
        'Draw 2 extra district cards into your hand (no discard required). You may build up to 3 districts this turn.',
        ''},
    [GUID and GUID.navigator]   = {
        'Choose: take 4 gold OR draw 4 cards. You cannot build any districts this turn regardless of your choice.',
        ''},
    [GUID and GUID.scholar]     = {
        'Draw 7 cards, choose 1 to keep, then shuffle the other 6 back into the deck. You may build up to 2 districts this turn.',
        ''},
    -- Rank 8
    [GUID and GUID.warlord]     = {
        "Pay 1 less than a district's building cost to destroy it, including in your own city. Cannot target a completed city, the Keep, or the Bishop. Great Wall and beautify raise the cost.",
        'Gain 1 gold per military (red) district in your city. (Use first button to destroy a district.)'},
    [GUID and GUID.diplomat]    = {
        "Swap one of your districts for one in another player's incomplete city. Pay the cost difference if theirs is higher. Cannot take or give the Keep, create a duplicate, or target the Bishop.",
        'Gain 1 gold per military (red) district in your city.'},
    [GUID and GUID.marshal]     = {
        'Gain 1 gold per military (red) district in your city.',
        "Seize a district with building cost 3 or less from another player's incomplete city and pay that cost. Beautify counts; Great Wall adds +1 gold. Cannot seize the Keep or a duplicate."},
    -- Rank 9
    [GUID and GUID.queen]       = {
        'Gain 3 gold if seated next to the player who revealed rank 4. If that character was killed, the 3 gold is paid when the card is revealed at the end of the round.',
        ''},
    [GUID and GUID.artist]      = {
        'Spend 1 gold to place a beauty token on any district in your city. Each beautified district scores +1 point at game end. (Max 2 per turn.)',
        ''},
    [GUID and GUID.taxcollector]= {
        'Collect all accumulated tax gold from the tax plate. After a district is built, 1g goes on the plate unless the builder is acting as Tax Collector. In 2-3 player games you still pay tax on your other character\'s turn.',
        ''},
}

-- ============================================================
--  TURN PHASE
-- ============================================================
-- ============================================================
--  THEATER — post-selection character-card swap
-- ============================================================

local botBestFairTheaterSwap

local function theaterSlotFallback(color, slot)
    local pos = PLAYER_POS[color]
    if not pos then return charStagingPos(1, 3) end
    local zOff = (slot == 'secondary') and -5.5 or -3.5
    return {x=pos.x, y=pos.y, z=pos.z + zOff}
end

local function captureTheaterCardSlot(color, guid, slot)
    local handPos = HAND_POS[color]
    local p = Player[color]
    if p and handPos then
        local ok, handObjs = pcall(function() return p.getHandObjects() end)
        if ok and handObjs then
            for _, hobj in ipairs(handObjs) do
                local directHit = false
                pcall(function() directHit = (hobj.getGUID() == guid) end)
                if directHit then
                    return {kind='hand', color=color, pos={x=handPos.x, y=handPos.y, z=handPos.z}, slot=slot}
                end
            end
        end
    end

    local card = obj(guid)
    if card then
        local pos = nil
        local rot = nil
        pcall(function() pos = card.getPosition() end)
        pcall(function() rot = card.getRotation() end)
        if pos then
            return {
                kind='table',
                color=color,
                pos={x=pos.x, y=pos.y, z=pos.z},
                rot=rot and {x=rot.x, y=rot.y, z=rot.z} or {x=0, y=0, z=180},
                slot=slot,
            }
        end
    end

    return {
        kind='table',
        color=color,
        pos=theaterSlotFallback(color, slot),
        rot={x=0, y=0, z=180},
        slot=slot,
    }
end

local function moveTheaterCardToSlot(guid, slot, delay, tempIndex)
    local stagePos = charStagingPos(tempIndex or 1, 3)
    Wait.time(function()
        pcall(function()
            local card = obj(guid)
            if not card then return end
            card.setRotation({0, 0, 180})
            card.setPosition({x=stagePos.x, y=stagePos.y + 4, z=stagePos.z})

            Wait.time(function()
                pcall(function()
                    local fresh = obj(guid)
                    if not fresh then return end

                    if slot.kind == 'hand' then
                        local hp = slot.pos or HAND_POS[slot.color]
                        if not hp then
                            hp = theaterSlotFallback(slot.color, slot.slot)
                            fresh.setRotation({0, 0, 180})
                            fresh.setPosition({x=hp.x, y=hp.y + 4, z=hp.z})
                            Wait.time(function()
                                pcall(function()
                                    local landed = obj(guid)
                                    if landed then landed.setPositionSmooth(hp, false, false) end
                                end)
                            end, 0.05)
                            return
                        end

                        local faceZ = (G.bots and G.bots[slot.color]) and 0 or 180
                        fresh.setRotation({0, 0, faceZ})
                        fresh.setPosition({x=hp.x, y=hp.y + 4, z=hp.z})
                        Wait.time(function()
                            pcall(function()
                                local landed = obj(guid)
                                if landed then landed.setPosition(hp) end
                            end)
                        end, 0.1)
                    else
                        local dest = slot.pos or theaterSlotFallback(slot.color, slot.slot)
                        local rot = slot.rot or {x=0, y=0, z=180}
                        fresh.setRotation({rot.x or 0, rot.y or 0, rot.z or 180})
                        fresh.setPosition({x=dest.x, y=dest.y + 4, z=dest.z})
                        Wait.time(function()
                            pcall(function()
                                local landed = obj(guid)
                                if landed then
                                    landed.setRotation({rot.x or 0, rot.y or 0, rot.z or 180})
                                    landed.setPositionSmooth(dest, false, false)
                                end
                            end)
                        end, 0.05)
                    end
                end)
            end, 0.15)
        end)
    end, delay or 0)
end

-- Executes the actual character-card swap between owner and target.
-- ownerGuidToGive: which of the owner's character GUIDs to hand over (nil = random).
local function theaterDoSwap(owner, target, ownerGuidToGive)
    local ownerChar1 = G.chosenBy[owner]
    local ownerChar2 = G.chosenBy2 and G.chosenBy2[owner]
    local targetChar1 = G.chosenBy[target]
    local targetChar2 = G.chosenBy2 and G.chosenBy2[target]

    -- Collect target's characters; pick one at random (blind exchange)
    local targetPool = {}
    if targetChar1 then table.insert(targetPool, {slot='primary',   guid=targetChar1}) end
    if targetChar2 then table.insert(targetPool, {slot='secondary', guid=targetChar2}) end
    if #targetPool == 0 then logTo(owner,'THEATER: target has no character to exchange.'); return end
    local targetChoice = targetPool[math.random(#targetPool)]

    -- Determine which owner character to give away
    local ownerPool = {}
    if ownerChar1 then table.insert(ownerPool, {slot='primary',   guid=ownerChar1}) end
    if ownerChar2 then table.insert(ownerPool, {slot='secondary', guid=ownerChar2}) end
    local ownerChoice
    for _, c in ipairs(ownerPool) do
        if c.guid == ownerGuidToGive then ownerChoice = c; break end
    end
    if not ownerChoice then ownerChoice = ownerPool[math.random(#ownerPool)] end
    if not ownerChoice then logTo(owner,'THEATER: could not find a character to give.'); return end

    local ownerSlot  = captureTheaterCardSlot(owner,  ownerChoice.guid,  ownerChoice.slot)
    local targetSlot = captureTheaterCardSlot(target, targetChoice.guid, targetChoice.slot)

    -- Swap chosenBy/chosenBy2 entries
    if ownerChoice.slot == 'primary' then
        G.chosenBy[owner]  = targetChoice.guid
    else
        G.chosenBy2[owner] = targetChoice.guid
    end
    if targetChoice.slot == 'primary' then
        G.chosenBy[target]  = ownerChoice.guid
    else
        G.chosenBy2[target] = ownerChoice.guid
    end

    -- Keep the physical cards aligned with the logical exchange.
    -- We route both cards through neutral staging spots first so we never
    -- try to land a card on top of the one still occupying that slot.
    moveTheaterCardToSlot(targetChoice.guid, ownerSlot, 0.00, 1)
    moveTheaterCardToSlot(ownerChoice.guid, targetSlot, 0.03, 2)

    -- Private notifications: each player sees their new character
    local ownerNewName  = CHAR_NAME[targetChoice.guid] or '?'
    local targetNewName = CHAR_NAME[ownerChoice.guid]  or '?'
    logTo(owner,  '🎭 THEATER: You gave away your character and received '..ownerNewName..' (rank '..
                  (CHAR_RANK[targetChoice.guid] or '?')..').')
    logTo(target, '🎭 A player with the Theater exchanged a character card with you. Your new character is '..
                  targetNewName..' (rank '..(CHAR_RANK[ownerChoice.guid] or '?')..').')
    printToAll('🎭  '..owner..' (Theater) secretly exchanged a character card with '..target..'!',{0.9,0.7,1.0})
end

-- Called in place of beginTurnPhase when a Theater owner is present.
-- Lets the Theater owner choose a target (and, in 2-3p, which char to give),
-- then executes the swap and proceeds to the turn phase.
function beginTheaterPhase()
    -- Find a Theater owner who hasn't exchanged this round
    local owner = nil
    for _, color in ipairs(G.players or {}) do
        if hasUnique(color, 'Theater') then owner = color; break end
    end
    if not owner then beginTurnPhase(); return end

    G.theaterOwner  = owner
    G.currentColor  = owner  -- needed so handleRankPick accepts this player's input

    -- Bot: infer the best swap from public information only.
    if G.bots and G.bots[owner] then
        local plan = botBestFairTheaterSwap and botBestFairTheaterSwap(owner)
        if plan and plan.targetColor and plan.ownerGuid then
            debugLog(string.format('[BOT] %s Theater targets %s with %s (score %.1f).',
                owner,
                plan.targetColor,
                CHAR_NAME[plan.ownerGuid] or '?',
                plan.score or 0))
            theaterDoSwap(owner, plan.targetColor, plan.ownerGuid)
        else
            debugLog('[BOT] '..owner..' Theater: explicit pass (no positive public-info swap).')
        end
        G.theaterOwner = nil; G.currentColor = nil
        Wait.time(beginTurnPhase, 0.8)
        return
    end

    -- Human: prompt to pick a target player
    printToAll('🎭  '..owner..' (Theater) is choosing a character exchange...',{0.9,0.7,1.0})
    logTo(owner, '🎭 THEATER: Choose a player to exchange character cards with. You will give one of your characters and receive one of theirs at random.')
    showPlayerPicker('THEATER: Exchange characters with which player?', 'theater_char_target', true)
end

function beginTurnPhase()
    G.phase='TURN'; G.turnStep=0; setPhaseUI('TURN')
    G.turnAdvancePending = false; G.roundEnding = false
    G.turnOrder={}
    G.taxCollectorColor=nil
    -- NOTE: G.taxGold is NOT reset here — gold on the plate carries over between rounds.
    -- Check whether Tax Collector is anywhere in the cast (even if not chosen this round)
    G.taxInCast = false
    if G.gameCast then
        for _, guid in pairs(G.gameCast) do
            if guid == GUID.taxcollector then G.taxInCast = true; break end
        end
    end
    for color,guid in pairs(G.chosenBy) do
        table.insert(G.turnOrder,{color=color,guid=guid,rank=CHAR_RANK[guid] or 99,name=CHAR_NAME[guid] or '?'})
        if guid==GUID.taxcollector then G.taxCollectorColor=color end
    end
    -- 2-player: each player has a second character (stored in chosenBy2)
    for color,guid in pairs(G.chosenBy2 or {}) do
        table.insert(G.turnOrder,{color=color,guid=guid,rank=CHAR_RANK[guid] or 99,name=CHAR_NAME[guid] or '?'})
        if guid==GUID.taxcollector then G.taxCollectorColor=color end
    end
    table.sort(G.turnOrder,function(a,b) return a.rank<b.rank end)
    -- Do NOT reveal turn order — characters are secret until called
    advanceTurn()
end

-- ============================================================
--  advanceTurn — reveal character, set up ability buttons
-- ============================================================
-- ============================================================
--  UNIQUE DISTRICT ABILITY ENGINE
-- ============================================================

-- Check if a player has built a named unique district
function hasUnique(color, name)
    return G.uniqueBuilt and G.uniqueBuilt[color] and G.uniqueBuilt[color][name]
end

-- Rank 8 helpers live on BOT so the main chunk stays under the 200-local limit.
BOT = BOT or {}

function BOT.rank8PrintedCost(distName)
    local d = DISTRICT_DATA[distName]
    return (d and d[1]) or 0
end

function BOT.rank8IsBeautified(color, distName)
    return G.beautified and G.beautified[color] and G.beautified[color][distName] and true or false
end

-- Building cost including Artist beautify (+1). Great Wall is a separate surcharge.
function BOT.rank8BuildingCost(color, distName)
    local cost = BOT.rank8PrintedCost(distName)
    if BOT.rank8IsBeautified(color, distName) then cost = cost + 1 end
    return cost
end

-- Great Wall: rank 8 pays +1 to use its ability on any OTHER district in that city.
function BOT.rank8GreatWallExtra(color, distName)
    if distName ~= 'Great Wall' and hasUnique(color, 'Great Wall') then return 1 end
    return 0
end

function BOT.rank8WarlordPay(ownerColor, distName)
    local building = BOT.rank8BuildingCost(ownerColor, distName)
    return math.max(0, building - 1) + BOT.rank8GreatWallExtra(ownerColor, distName)
end

function BOT.rank8DiplomatPay(dipColor, myDist, targetColor, theirDist)
    local myCost = BOT.rank8BuildingCost(dipColor, myDist)
    local theirCost = BOT.rank8BuildingCost(targetColor, theirDist)
        + BOT.rank8GreatWallExtra(targetColor, theirDist)
    return math.max(0, theirCost - myCost)
end

function BOT.rank8MarshalPay(ownerColor, distName)
    return BOT.rank8BuildingCost(ownerColor, distName) + BOT.rank8GreatWallExtra(ownerColor, distName)
end

function BOT.rank8CityComplete(color)
    return (G.citySize[color] or 0) >= cityThreshold()
end

-- Count unique districts in a player's city
function countUniques(color)
    local n = 0
    if G.uniqueBuilt and G.uniqueBuilt[color] then
        for _ in pairs(G.uniqueBuilt[color]) do n = n + 1 end
    end
    return n
end

-- Physical district cards in a city. Monument's 5-district cap uses this, not citySize.
function physicalCityCount(color)
    if G.cityCosts and G.cityCosts[color] then
        return #G.cityCosts[color]
    end
    local n = 0
    for _ in pairs(G.cityNames and G.cityNames[color] or {}) do n = n + 1 end
    return n
end

function monumentBlockedForCity(color)
    return physicalCityCount(color) >= 5
end

-- Walk a hand, expanding TTS decks so Map Room / Secret Vault still see stacked cards.
function forEachHandCardName(color, callback)
    local p = Player[color]
    if not p or not p.getHandObjects then return end
    local hand = {}
    pcall(function() hand = p.getHandObjects() or {} end)
    for _, hcard in ipairs(hand) do
        local typ = nil
        pcall(function() typ = hcard.type end)
        if typ == 'Deck' or typ == 'DeckCustom' then
            local contents = nil
            pcall(function() contents = hcard.getObjects() end)
            if type(contents) == 'table' then
                for _, entry in ipairs(contents) do
                    callback(((entry.name or ''):match('^%s*(.-)%s*$')) or '')
                end
            end
        else
            local n = ''
            pcall(function() n = hcard.getName() or '' end)
            callback((n:match('^%s*(.-)%s*$')) or n)
        end
    end
end

-- Tiebreak uses revealed ranks only. Killed non-rank-4 characters never reveal.
function revealedTiebreakRank(guid)
    if not guid then return 0 end
    local rank = CHAR_RANK[guid] or 0
    if G.killedChar and guid == G.killedChar and rank ~= 4 then
        return 0
    end
    return rank
end

-- Count cards with odd cost in a player's city (Basilica awards +1 per odd-cost district)
function countOddCostDistricts(color)
    local n = 0
    if G.cityCosts and G.cityCosts[color] then
        for _, c in ipairs(G.cityCosts[color]) do if c % 2 == 1 then n = n + 1 end end
    end
    return n
end

-- Count districts of a specific color type in a player's city
function maxSameColorCount(color)
    local best = 0
    if G.buildTypes and G.buildTypes[color] then
        for _, cnt in pairs(G.buildTypes[color]) do if cnt > best then best = cnt end end
    end
    return best
end

-- Called from onDistrictBuilt after a district is successfully placed
function onUniqueDistrictBuilt(color, districtName, cost)
    -- Track this unique in the player's set
    G.uniqueBuilt = G.uniqueBuilt or {}
    G.uniqueBuilt[color] = G.uniqueBuilt[color] or {}
    G.uniqueBuilt[color][districtName] = true

    -- Monument's extra completion value is handled by addCityCompletion().
    if districtName == 'Monument' then
        logTo(color, 'MONUMENT: Counts as 2 districts toward city completion!')
    end

    -- Poor House reminder
    if districtName == 'Poor House' then
        logTo(color, 'POOR HOUSE: At end of turn, gain 1g if you have 0 gold.')
    end
end

-- Called from onDistrictBuilt for ALL districts (regular and unique) when a build succeeds
-- to trigger on-build passive effects
function applyOnBuildPassives(color, cost, dtype)
    -- Poor House triggers at END OF TURN, not immediately after building (see applyEndOfTurnUniques)
end

-- Called from onBtnEnd after all processing, before advancing turn
-- Remove a district from all city-tracking tables (score, size, types, names, cityCosts, beautified).
-- Call this whenever a district is destroyed or removed from any player's city.
-- Find the physical Museum card object in a player's city area
local function findMuseumCard(color)
    local p = PLAYER_POS[color]
    if not p then return nil end
    local best, bestDist = nil, math.huge
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if o.getName() == 'Museum' then
                local op = o.getPosition()
                local d  = math.sqrt((op.x-p.x)^2+(op.z-p.z)^2)
                if d < 35 and d < bestDist then best = o; bestDist = d end
            end
        end)
    end
    return best
end

-- Lift the Museum card, stack all tucked cards face-down beneath it, then
-- lower the Museum back on top face-up.
local function stackMuseumCards(color, delay)
    Wait.time(function()
        local museum = findMuseumCard(color)
        if not museum then return end
        local pile = G.museumCards[color] or {}
        if #pile == 0 then return end

        pcall(function()
            local mp  = museum.getPosition()
            local mr  = museum.getRotation()
            local gap = 0.08   -- card thickness in TTS units

            -- Lift Museum card clear of the stack
            museum.setPosition({x=mp.x, y=mp.y+6, z=mp.z})

            -- Place each tucked card face-down at increasing heights
            for i, guid in ipairs(pile) do
                local ci = i
                Wait.time(function()
                    local card = obj(guid)
                    if card then pcall(function()
                        card.setRotation({0, mr.y, 180})
                        card.setPosition({x=mp.x, y=mp.y+(ci-1)*gap, z=mp.z})
                    end) end
                end, (ci-1)*0.12)
            end

            -- Lower Museum back on top face-up
            Wait.time(function()
                pcall(function()
                    museum.setRotation({0, mr.y, 0})
                    museum.setPositionSmooth({x=mp.x, y=mp.y+#pile*gap, z=mp.z}, false, false)
                end)
            end, #pile*0.12 + 0.2)
        end)
    end, delay or 0.5)
end

-- Discard all Museum-assigned cards to the bottom of the district deck
local function discardMuseumCards(color)
    for _, guid in ipairs(G.museumCards[color] or {}) do
        local card = obj(guid)
        if card then discardToBottom(card) end
    end
    G.museumCards[color] = {}
end

-- Transfer Museum-assigned cards to a new owner (Marshal seize / Diplomat swap)
local function transferMuseumCards(fromColor, toColor)
    local pile = G.museumCards[fromColor] or {}
    G.museumCards[fromColor] = {}
    G.museumCards[toColor] = G.museumCards[toColor] or {}
    for _, guid in ipairs(pile) do
        table.insert(G.museumCards[toColor], guid)
    end
    -- Re-stack the cards under the Museum in the new owner's city.
    -- Use a longer delay so the Museum card has time to arrive first.
    if #pile > 0 then
        stackMuseumCards(toColor, 2.5)
    end
end

local function isBuiltDistrictObjectInCity(color, districtObj, distName)
    if not color or not districtObj then return false end
    local objName = nil
    local objPos = nil
    pcall(function() objName = normCardName(districtObj.getName() or '') end)
    if not objName or objName == '' or not DISTRICT_DATA[objName] then return false end
    if distName and objName ~= normCardName(distName) then return false end
    pcall(function() objPos = districtObj.getPosition() end)
    if not objPos then return false end
    return citySlotIndexFromPosition(color, objPos) ~= nil
end

-- Find the named district card that is actually sitting in one of the player's city slots.
local function findDistrictCardInCity(color, distName)
    local best, bestSlot = nil, math.huge
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            if isBuiltDistrictObjectInCity(color, o, distName) then
                local slot = citySlotIndexFromPosition(color, o.getPosition())
                if slot ~= nil and slot < bestSlot then
                    best = o
                    bestSlot = slot
                end
            end
        end)
    end
    if best then return best end

    -- If a built district somehow got stacked into a deck while still in a city slot,
    -- pull only that exact district back out.
    for _, o in ipairs(getAllObjects()) do
        local extracted = nil
        pcall(function()
            if o.type == 'Deck' or o.type == 'DeckCustom' then
                local op = o.getPosition()
                if citySlotIndexFromPosition(color, op) ~= nil then
                    local ok, contents = pcall(function() return o.getObjects() end)
                    if ok and contents then
                        for _, entry in ipairs(contents) do
                            if normCardName(entry.name or '') == normCardName(distName) then
                                extracted = o.takeObject({
                                    guid     = entry.guid,
                                    position = {x=op.x, y=op.y+2, z=op.z},
                                    smooth   = false,
                                })
                                break
                            end
                        end
                    end
                end
            end
        end)
        if extracted then return extracted end
    end
    return nil
end

-- Mark a coin as a beautify token attached to a specific district.
local function registerBeautifyCoin(color, distName, coinObj)
    if not coinObj then return nil end
    local guid = coinObj.getGUID()
    G.lockedCoins = G.lockedCoins or {}
    G.lockedCoins[guid] = true
    G.beautifyCoins = G.beautifyCoins or {}
    G.beautifyCoins[color] = G.beautifyCoins[color] or {}
    G.beautifyCoins[color][distName] = guid
    G.beautifyCoinMeta = G.beautifyCoinMeta or {}
    G.beautifyCoinMeta[guid] = {color=color, districtName=distName}
    pcall(function()
        coinObj.setName('Beautify Gold')
        coinObj.setDescription('Attached to '..distName..' in '..color.."'s city.")
    end)
    return guid
end

-- Snap a beautify coin back onto its district card after either one moves.
local function syncBeautifyCoin(color, distName, delay)
    local coinGuid = G.beautifyCoins and G.beautifyCoins[color] and G.beautifyCoins[color][distName]
    if not coinGuid then return end
    local coin = obj(coinGuid)
    local card = findDistrictCardInCity(color, distName)
    if not coin or not card then return end
    Wait.time(function()
        local liveCoin = obj(coinGuid)
        local liveCard = findDistrictCardInCity(color, distName)
        if not liveCoin or not liveCard then return end
        local cp = liveCard.getPosition()
        pcall(function()
            liveCoin.setName('Beautify Gold')
            liveCoin.setDescription('Attached to '..distName..' in '..color.."'s city.")
            liveCoin.setRotation({0, 0, 0})
            liveCoin.setPositionSmooth({
                x = cp.x + (math.random()-0.5)*0.25,
                y = cp.y + 0.45,
                z = cp.z + (math.random()-0.5)*0.25,
            }, false, false)
        end)
    end, delay or 0.05)
end

-- Return a beautify coin to circulation by renaming and moving it back to the bowl.
local function releaseBeautifyCoin(coinGuid)
    if not coinGuid then return end
    local coin = obj(coinGuid)
    if G.lockedCoins then G.lockedCoins[coinGuid] = nil end
    if G.beautifyCoinMeta then G.beautifyCoinMeta[coinGuid] = nil end
    if coin then
        pcall(function()
            coin.setName('Gold')
            coin.setDescription('')
            liftThenPlace(coin, bowlPos())
        end)
    end
end

-- Transfer an existing beautify marker to a new owner without putting it back in circulation.
local function transferBeautifyCoin(coinGuid, toColor, distName)
    if not coinGuid then return end
    G.beautified = G.beautified or {}
    G.beautified[toColor] = G.beautified[toColor] or {}
    G.beautified[toColor][distName] = true
    G.beautifyCoins = G.beautifyCoins or {}
    G.beautifyCoins[toColor] = G.beautifyCoins[toColor] or {}
    G.beautifyCoins[toColor][distName] = coinGuid
    G.beautifyCoinMeta = G.beautifyCoinMeta or {}
    G.beautifyCoinMeta[coinGuid] = {color=toColor, districtName=distName}
    syncBeautifyCoin(toColor, distName, 0.8)
end

function cityDistrictCount(color, distName)
    local n = G.cityNames and G.cityNames[color] and G.cityNames[color][distName]
    if n == true then return 1 end
    return tonumber(n) or 0
end

function cityAddDistrictName(color, distName)
    if not distName or distName == '' then return end
    G.cityNames = G.cityNames or {}
    G.cityNames[color] = G.cityNames[color] or {}
    G.cityNames[color][distName] = cityDistrictCount(color, distName) + 1
end

function cityRemoveDistrictName(color, distName)
    if not distName or distName == '' then return false end
    G.cityNames = G.cityNames or {}
    G.cityNames[color] = G.cityNames[color] or {}
    local n = cityDistrictCount(color, distName)
    if n <= 0 then return false end
    if n <= 1 then
        G.cityNames[color][distName] = nil
    else
        G.cityNames[color][distName] = n - 1
    end
    return true
end

function bumpBeautifiedCityCost(color, distName)
    local base = DISTRICT_DATA[distName] and DISTRICT_DATA[distName][1]
    if not base then return end
    G.cityCosts = G.cityCosts or {}
    G.cityCosts[color] = G.cityCosts[color] or {}
    for i, c in ipairs(G.cityCosts[color]) do
        if c == base then
            G.cityCosts[color][i] = base + 1
            return
        end
    end
end

local function removeDistrictFromCity(color, distName, dCost, dType, preserveBeautify)
    G.cityNames[color] = G.cityNames[color] or {}
    if not cityRemoveDistrictName(color, distName) then
        debugLog('removeDistrictFromCity skipped for '..tostring(color)..' / '..tostring(distName)..' because it is not recorded in that city.')
        return nil
    end
    removeCityCompletion(color, distName)
    -- Remove base cost from score
    G.cityScore[color] = math.max(0, (G.cityScore[color] or 0) - dCost)
    -- Remove beauty bonus if this district was beautified
    local beautifyCoinGuid = nil
    local wasBeautified = false
    if G.beautified and G.beautified[color] and G.beautified[color][distName] then
        wasBeautified = true
        G.beautified[color][distName] = nil
        G.cityScore[color] = math.max(0, (G.cityScore[color] or 0) - 1)
        if G.beautifyCoins and G.beautifyCoins[color] then
            beautifyCoinGuid = G.beautifyCoins[color][distName]
            G.beautifyCoins[color][distName] = nil
        end
        if preserveBeautify then
            if G.beautifyCoinMeta then G.beautifyCoinMeta[beautifyCoinGuid] = nil end
        else
            releaseBeautifyCoin(beautifyCoinGuid)
        end
    end
    -- Remove from cityCosts list (used by Basilica odd-cost scoring).
    -- Beautified districts store baseCost+1. Prefer that recorded cost first so a
    -- same-printed-cost neighbor is not removed instead of the beautified card.
    if G.cityCosts and G.cityCosts[color] then
        local printed = dCost or 0
        local candidates
        if wasBeautified then
            candidates = {printed + 1, printed, math.max(0, printed - 1)}
        else
            candidates = {printed, printed + 1, math.max(0, printed - 1)}
        end
        local removedCost = false
        for _, want in ipairs(candidates) do
            if removedCost then break end
            for i, c in ipairs(G.cityCosts[color]) do
                if c == want then table.remove(G.cityCosts[color], i); removedCost = true; break end
            end
        end
    end
    -- Update district-type tracking
    G.buildTypes[color] = G.buildTypes[color] or {}
    G.buildTypes[color][dType] = math.max(0, (G.buildTypes[color][dType] or 1) - 1)
    if (G.buildTypes[color][dType] or 0) == 0 then
        G.cityTypes[color] = G.cityTypes[color] or {}
        G.cityTypes[color][dType] = nil
    end
    -- Remove unique tracking
    if dType == 'unique' and G.uniqueBuilt and G.uniqueBuilt[color] then
        G.uniqueBuilt[color][distName] = nil
    end
    -- Museum: if the Museum itself is destroyed, discard all its assigned cards
    if distName == 'Museum' then
        discardMuseumCards(color)
    end
    return beautifyCoinGuid
end

function applyEndOfTurnUniques(color)
    -- Park: if hand has no district cards (character cards don't count), draw 2
    if hasUnique(color, 'Park') then
        local hand = {}
        pcall(function()
            local p = Player[color]
            if p then hand = p.getHandObjects() or {} end
        end)
        local districtCount = 0
        local handNames = {}
        for _, c in ipairs(hand) do
            pcall(function()
                local n = (c.getName() or ''):match('^%s*(.-)%s*$')
                table.insert(handNames, n)
                if DISTRICT_DATA[n] then districtCount = districtCount + 1 end
            end)
        end
        debugLog('PARK check for '..color..': hand=['..table.concat(handNames,', ')..'] districtCount='..districtCount)
        if districtCount == 0 then
            local deck = findDistrictDeck()
            if deck then
                deck.deal(2, color)
                logTo(color, 'PARK: No district cards in hand — drew 2 cards!')
            else
                logTo(color, 'PARK: No district cards in hand but district deck not found!')
            end
        else
            logTo(color, 'PARK: '..districtCount..' district card(s) still in hand — no draw.')
        end
    end
    -- Poor House: if stash is empty at end of turn, gain 1 gold
    if hasUnique(color, 'Poor House') then
        if (G.gold[color] or 0) == 0 then
            giveGold(color, 1)
            logTo(color, 'POOR HOUSE: Stash empty at end of turn — gained 1g!')
        end
    end
end

-- Called from onBtnGold (and onBtnDraw) after gathering to apply draw passives
function applyGatherPassives(color, gatherMode)
    -- Gold Mine: gain 1 extra gold when choosing to gather gold
    if gatherMode == 'gold' and hasUnique(color, 'Gold Mine') then
        giveGold(color, 1)
        logTo(color, 'GOLD MINE: +1 bonus gold for gathering gold.')
        updateGoldUI()
    end
end

local function formatDistrictChoiceLabel(name, detail)
    if not detail or detail == '' then return name end
    return name..'\n'..detail
end

local function setTargetPlayerPanelLayout(mode, optionCount)
    local tall = (mode == 'district')
    local promptHeight = tall and 50 or 40
    local buttonHeight = tall and 36 or 28
    local spacing = 3
    local visibleOptions = math.max(0, math.min(9, tonumber(optionCount) or (tall and 8 or 4)))
    local totalRows = visibleOptions + 1  -- include the Cancel row
    local panelHeight = promptHeight + (totalRows * buttonHeight) + (totalRows * spacing) + 14

    UI.setAttribute('pnlTargetPlayer', 'preferredHeight', tostring(panelHeight))
    UI.setAttribute('txtTargetPrompt', 'preferredHeight', tostring(promptHeight))
    UI.setAttribute('txtTargetPrompt', 'fontSize', tall and '10' or '11')
    for i = 1, 9 do
        local bid = 'btnPick'..i
        UI.setAttribute(bid, 'fontSize', tall and '10' or '11')
        UI.setAttribute(bid, 'preferredHeight', tostring(buttonHeight))
    end
end

-- Adjusted cost for building a district.
-- Only Factory reduces the gold paid for unique districts, and it never drops below 1.
function adjustedBuildCost(color, dtype, baseCost)
    local cost = baseCost
    if dtype == 'unique' then
        -- Factory reduces the gold paid, but does not change the district's score value.
        if hasUnique(color, 'Factory') then cost = cost - 1 end
        -- Deluxe rules keep the minimum payment for Factory at 1 gold.
        cost = math.max(1, cost)
    end
    return math.max(0, cost)
end

-- ============================================================
--  UNIQUE DISTRICT ABILITY BUTTONS (turn-based)
--  These are shown via a dedicated UI button when the player
--  has one of the interactive unique districts in their city.
-- ============================================================

-- Bewitched players gather only; unique district buttons belong to the Witch on resume.
function witchBewitchedGatherOnly()
    return G.bewitchedChar ~= nil
       and G.witchColor ~= nil
       and G.currentChar == G.bewitchedChar
       and G.witchResuming ~= true
end

function onBtnUniqueAbility(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end
    local color = player.color
    if witchBewitchedGatherOnly() then logTo(color, 'Bewitched: gather only. Unique district abilities wait for the Witch.'); return end
    if requireBlackmailResolved(color, 'using Smithy') then return end
    -- Smithy dedicated button
    if hasUnique(color, 'Smithy') then
        if G.smithyUsed then logTo(color,'Smithy already used this turn!'); return end
        if (G.gold[color] or 0) < 2 then logTo(color,'Smithy: need 2g!'); return end
        G.smithyUsed = true
        takeGold(color, 2)
        local deck = findDistrictDeck()
        if deck then deck.deal(3, color) end
        logTo(color,'SMITHY: Paid 2g, drew 3 district cards!')
        updateGoldUI()
        refreshUniqueAbilityButton(color)
        return
    end
    logTo(color,'No Smithy in your city.')
end

-- Laboratory dedicated button (legacy handler kept as reference)
function onBtnDistrictLab_legacy(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end
    local color = player.color
    if requireBlackmailResolved(color, 'using Laboratory') then return end
    if not hasUnique(color,'Laboratory') then return end
    if G.labPending and not G.labPendingDiscarded then
        logTo(color,'LABORATORY: No card has been discarded yet. Drag a district card from your hand onto the district deck first.')
        return
    end
    if G.labPending and G.labPendingDiscarded then
        G.labPending = false
        G.labUsed    = true
        giveGold(color, 2)
        logTo(color,'LABORATORY: Discarded '..(G.labPendingCardName or '1 card')..' -> gained 2g!')
        G.labPendingDiscarded = false
        G.labPendingCardName  = nil
        updateGoldUI()
        refreshUniqueAbilityButton(color)
        return
    end
    if false and G.labPending then -- legacy Lab confirm path kept only as reference
        -- Second click: confirm the discard
        G.labPending = false
        G.labUsed    = true
        giveGold(color, 2)
        logTo(color,'LABORATORY: Discarded 1 card → gained 2g!')
        updateGoldUI()
        refreshUniqueAbilityButton(color)
        return
    end
    if G.labUsed then logTo(color,'Laboratory already used this turn!'); return end
    G.labPendingDiscarded = false
    G.labPendingCardName  = nil
    logTo(color,'LABORATORY: Drag a district card face-down from your hand onto the district deck, then click this button again to confirm and receive 2 gold.')
    G.labPending = true
    refreshUniqueAbilityButton(color)
end

-- Museum dedicated button — show a card picker so the player selects which card to tuck
-- Override the earlier Laboratory handler so the payout only happens after a
-- real hand-to-deck discard has been registered during this turn.
-- Laboratory dedicated button override
function onBtnDistrictLab(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end
    local color = player.color
    if witchBewitchedGatherOnly() then logTo(color, 'Bewitched: gather only. Unique district abilities wait for the Witch.'); return end
    if requireBlackmailResolved(color, 'using Laboratory') then return end
    if not hasUnique(color,'Laboratory') then return end

    if G.labPending and not G.labPendingDiscarded then
        logTo(color,'LABORATORY: No card has been discarded yet. Drag a district card from your hand onto the district deck first.')
        return
    end

    if G.labPending and G.labPendingDiscarded then
        G.labPending = false
        G.labUsed = true
        giveGold(color, 2)
        logTo(color,'LABORATORY: Discarded '..(G.labPendingCardName or '1 card')..' and gained 2g!')
        G.labPendingDiscarded = false
        G.labPendingCardName = nil
        updateGoldUI()
        refreshUniqueAbilityButton(color)
        scheduleAutoEndTurnCheck(color, 0.1)
        return
    end

    if G.labUsed then
        logTo(color,'Laboratory already used this turn!')
        return
    end

    G.labPendingDiscarded = false
    G.labPendingCardName = nil
    G.labPending = true
    logTo(color,'LABORATORY: Drag a district card face-down from your hand onto the district deck, then click this button again to confirm and receive 2 gold.')
    refreshUniqueAbilityButton(color)
end

-- Museum dedicated button: show a card picker so the player selects which card to tuck
function onBtnDistrictMuseum(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end
    local color = player.color
    if witchBewitchedGatherOnly() then logTo(color, 'Bewitched: gather only. Unique district abilities wait for the Witch.'); return end
    if requireBlackmailResolved(color, 'using Museum') then return end
    if not hasUnique(color,'Museum') then return end
    if G.museumUsed then logTo(color,'Museum already used this turn!'); return end

    -- Build list of district cards currently in hand
    local handCards = {}
    pcall(function()
        local p = Player[color]
        if not p then return end
        for _, c in ipairs(p.getHandObjects()) do
            pcall(function()
                local n = (c.getName() or ''):match('^%s*(.-)%s*$')
                if DISTRICT_DATA[n] then
                    table.insert(handCards, {guid=c.getGUID(), name=n})
                end
            end)
        end
    end)

    if #handCards == 0 then
        logTo(color, 'MUSEUM: No district cards in hand to tuck.')
        return
    end

    G.museumHandList = handCards
    G.targeting = 'museum_pick'
    UI.setValue('txtTargetPrompt', 'MUSEUM: Which card to tuck? (+1pt at game end)')
    for i = 1, 9 do
        local bid = 'btnPick'..i
        if i <= #handCards then
            UI.setAttribute(bid,'active','true')
            UI.setAttribute(bid,'text', handCards[i].name)
            UI.setAttribute(bid,'color','white')
            UI.setAttribute(bid,'colors','#004466|#0077AA|#003355|#004466')
        else
            UI.setAttribute(bid,'active','false')
        end
    end
    UI.setAttribute('pnlTarget','active','false')
    UI.setAttribute('pnlTargetPlayer','active','true')
    btn('btnAbility',false); btn('btnAbility2',false)
end

-- Armory dedicated button
function onBtnDistrictArmory(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end
    local color = player.color
    if witchBewitchedGatherOnly() then logTo(color, 'Bewitched: gather only. Unique district abilities wait for the Witch.'); return end
    if requireBlackmailResolved(color, 'using Armory') then return end
    if not hasUnique(color,'Armory') then return end
    if G.armoryUsed then logTo(color,'Armory already used this turn!'); return end
    -- Sacrifice happens only after a district is actually destroyed. Cancel leaves Armory unused.
    logTo(color,'ARMORY: Choose which player to destroy a district from. Armory is sacrificed when the destroy resolves.')
    G.armoryUser = color
    showPlayerPicker('ARMORY: Destroy a district from which player?','armory_target', false)
end

local function countHandDistrictCards(color)
    local count = 0
    local ok, hand = pcall(function()
        local p = Player[color]
        return p and p.getHandObjects() or {}
    end)
    if not ok or not hand then return 0 end
    for _, card in ipairs(hand) do
        pcall(function()
            local name = (card.getName() or ''):match('^%s*(.-)%s*$')
            if DISTRICT_DATA[name] then count = count + 1 end
        end)
    end
    return count
end

local function getHandDistrictEntries(color)
    local entries = {}
    local ok, hand = pcall(function()
        local p = Player[color]
        return p and p.getHandObjects() or {}
    end)
    if not ok or not hand then return entries end
    for _, card in ipairs(hand) do
        pcall(function()
            local name = (card.getName() or ''):match('^%s*(.-)%s*$')
            local data = DISTRICT_DATA[name]
            if data then
                table.insert(entries, {
                    name = name,
                    cost = data[1],
                    dtype = data[2],
                    guid = card.getGUID(),
                    obj = card,
                })
            end
        end)
    end
    return entries
end

local function isDistrictBuildLegal(color, name, dtype)
    if not name or name == '' or name == 'Secret Vault' then return false end
    if name == 'Monument' then
        local physical = 0
        if G.cityCosts and G.cityCosts[color] then
            physical = #G.cityCosts[color]
        elseif G.buildTypes and G.buildTypes[color] then
            for _, cnt in pairs(G.buildTypes[color]) do physical = physical + (cnt or 0) end
        end
        if physical >= 5 then return false end
    end
    local cityNames = G.cityNames or {}
    local alreadyBuilt = cityNames[color] and cityNames[color][name]
    local hasQuarry = hasUnique(color, 'Quarry')
    local isWizardTurn = (G.currentChar == GUID.wizard and color == G.currentColor)
    local duplicateAllowed = hasQuarry or isWizardTurn
    local traderLockedToTrade = (G.currentChar == GUID.trader and (G.buildCount or 0) >= 1)
    local traderBuildAllowed = (not traderLockedToTrade) or dtype == 'trade'
    return (not alreadyBuilt or duplicateAllowed) and traderBuildAllowed
end

local function effectiveHandBuildCost(color, entry)
    local cost = entry.cost or 0
    if entry.dtype == 'unique' then
        cost = adjustedBuildCost(color, entry.dtype, cost)
    end
    return cost
end

local function playerHasUsableFrameworkBuild(color, handEntries)
    if not hasUnique(color, 'Framework') then return false end
    if G.frameworkMode or G.frameworkResume or G.frameworkPendingBuild then return false end
    for _, entry in ipairs(handEntries) do
        if entry.name ~= 'Necropolis'
           and isDistrictBuildLegal(color, entry.name, entry.dtype) then
            return true
        end
    end
    return false
end

local function playerHasUsableThievesDenBuild(color, handEntries)
    local gold = G.gold[color] or 0
    local districtCount = #handEntries
    for _, entry in ipairs(handEntries) do
        if entry.name == "Thieves' Den"
           and isDistrictBuildLegal(color, entry.name, entry.dtype) then
            local cost = effectiveHandBuildCost(color, entry)
            if gold < cost then
                local goldGap = cost - gold
                local remainingDistrictCards = districtCount - 1
                if remainingDistrictCards >= goldGap then
                    return true
                end
            end
        end
    end
    return false
end

local function playerHasUsableCardinalBuild(color, handEntries)
    if G.currentChar ~= GUID.cardinal then return false end
    local gold = G.gold[color] or 0
    local districtCount = #handEntries
    for _, entry in ipairs(handEntries) do
        if entry.name ~= 'Necropolis'
           and isDistrictBuildLegal(color, entry.name, entry.dtype) then
            local cost = effectiveHandBuildCost(color, entry)
            if gold < cost then
                local shortfall = cost - gold
                local remainingDistrictCards = districtCount - 1
                if shortfall > 0 and remainingDistrictCards >= shortfall then
                    for _, otherColor in ipairs(G.players or {}) do
                        if otherColor ~= color and (G.gold[otherColor] or 0) >= shortfall then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function playerHasUsableNecropolisBuild(color, handEntries)
    if G.necropolisUsed then return false end
    local cityNames = G.cityNames or {}
    if next(cityNames[color] or {}) == nil then return false end
    for _, entry in ipairs(handEntries) do
        if entry.name == 'Necropolis' then
            return true
        end
    end
    return false
end

local function playerHasUsableArmoryTarget(color)
    if not hasUnique(color, 'Armory') or G.armoryUsed then return false end
    local cityNames = G.cityNames or {}
    for _, otherColor in ipairs(G.players or {}) do
        if otherColor ~= color
           and next(cityNames[otherColor] or {}) ~= nil
           and (G.citySize[otherColor] or 0) < cityThreshold() then
            return true
        end
    end
    return false
end

local function playerHasBuildOption(color)
    if G.phase ~= 'TURN' or color ~= G.currentColor then return false end
    if not G.hasGathered or G.witchOnHold then return false end
    if (G.mustDiscard or 0) > 0 or (G.seerMustReturn or 0) > 0 then return false end
    if G.wizardPeeking or G.cardinalPendingBuild or G.cardinalCardTarget or G.cardinalBuildResuming then return false end
    if G.labPending or G.frameworkPendingBuild or G.necropolisMode or G.thievesDenPending or G.thievesDenPendingBuild then return false end
    if G.magistratePending then return false end
    if G.currentChar == GUID.witch and not G.witchResuming then return false end
    if G.currentChar == GUID.navigator then return false end

    local buildCount = G.buildCount or 0
    local buildLimit = G.buildLimit or 0
    local gold = G.gold[color] or 0
    local handEntries = getHandDistrictEntries(color)

    if buildCount < buildLimit then
        for _, entry in ipairs(handEntries) do
            if isDistrictBuildLegal(color, entry.name, entry.dtype) then
                local cost = effectiveHandBuildCost(color, entry)
                if cost <= gold then
                    return true
                end
            end
        end

        if playerHasUsableThievesDenBuild(color, handEntries) then return true end
        if playerHasUsableCardinalBuild(color, handEntries) then return true end
        if playerHasUsableNecropolisBuild(color, handEntries) then return true end
        -- Framework replaces gold payment; it still uses a remaining build.
        if playerHasUsableFrameworkBuild(color, handEntries) then return true end
    end

    return false
end

function blackmailResolutionPendingForColor(color)
    return G.phase == 'TURN'
       and color
       and color == G.currentColor
       and G.blackmailPending
       and G.blackmailPending == G.currentChar
       and not G.blackmailResolved
end

function requireBlackmailResolved(color, actionLabel)
    if not blackmailResolutionPendingForColor(color) then return false end
    if G.blackmailNeedsGather then
        logTo(color, 'You must gather resources first, then resolve the blackmail threat before '..actionLabel..'!')
    else
        logTo(color, 'You must pay or refuse the blackmail before '..actionLabel..'!')
    end
    return true
end

local function playerHasInteractiveDistrictAbility(color)
    local handDistricts = countHandDistrictCards(color)
    if hasUnique(color, 'Smithy') and not G.smithyUsed and (G.gold[color] or 0) >= 2 then return true end
    if hasUnique(color, 'Laboratory') and (G.labPending or (not G.labUsed and handDistricts > 0)) then return true end
    if hasUnique(color, 'Museum') and not G.museumUsed and handDistricts > 0 then return true end
    if playerHasUsableArmoryTarget(color) then return true end
    return false
end

local function uiButtonIsActive(id)
    return hudIsActive(id)
end

local function abbotCanCollectFromRichest(color)
    local richest, richestGold = richestPlayer(color)
    local myGold = G.gold[color] or 0
    return richest and richestGold > myGold
end

function refreshCharacterAbilityButtons(color)
    if G.phase ~= 'TURN' then return end
    local acting = G.currentColor
    if G.witchResuming and G.witchColor then acting = G.witchColor end
    if color ~= acting and color ~= G.currentColor then return end
    local guid = G.currentChar
    if guid == GUID.abbot then
        local labels = ABILITY_LABEL[guid] or {}
        local tooltips = ABILITY_TOOLTIP[guid] or {}
        -- Income and Collect are independent and may be used in either order.
        local canIncome = (not G.abilityUsed) and countDistrictType(color, 'religious') > 0
        local canRichest = (not G.abbotRichUsed) and abbotCanCollectFromRichest(color)
        if labels[1] and labels[1] ~= '' then
            UI.setAttribute('btnAbility', 'text', '✨  '..labels[1])
            if tooltips[1] and tooltips[1] ~= '' then
                UI.setAttribute('btnAbility', 'tooltip', tooltips[1])
            end
        end
        if labels[2] and labels[2] ~= '' then
            UI.setAttribute('btnAbility2', 'text', '✨  '..labels[2])
            if tooltips[2] and tooltips[2] ~= '' then
                UI.setAttribute('btnAbility2', 'tooltip', tooltips[2])
            end
        end
        btn('btnAbility', canIncome)
        btn('btnAbility2', canRichest)
    elseif guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then
        -- Rank 8: targeting and military income are independent, either order.
        local labels = ABILITY_LABEL[guid] or {}
        local a1, a2
        if guid == GUID.marshal then
            a1 = not G.abilityUsed; a2 = not G.seizeUsed
        elseif guid == GUID.warlord then
            a1 = not G.abilityUsed; a2 = not G.warlordIncomeUsed
        else
            a1 = not G.abilityUsed; a2 = not G.diplomatIncomeUsed
        end
        if labels[1] and labels[1] ~= '' then UI.setAttribute('btnAbility', 'text', '✨  '..labels[1]) end
        if labels[2] and labels[2] ~= '' then UI.setAttribute('btnAbility2', 'text', '✨  '..labels[2]) end
        btn('btnAbility', a1 and true or false)
        btn('btnAbility2', a2 and true or false)
    end
end

local function tryAutoEndTurn(color)
    if not G.autoEndTurn or G.phase ~= 'TURN' then return false end
    if not color or color ~= G.currentColor or isBot(color) then return false end
    if G.turnAdvancePending or G.roundEnding then return false end
    if not G.hasGathered then return false end
    if G.magicianSwapPending then return false end
    if blackmailResolutionPendingForColor(color) then return false end
    if G.targeting or G.blackmailNeedsGather or G.blackmailRefusalPending or G.magistratePending then return false end
    if (G.mustDiscard or 0) > 0 or (G.seerMustReturn or 0) > 0 then return false end
    if G.wizardPeeking or G.cardinalPendingBuild or G.cardinalCardTarget or G.cardinalBuildResuming then return false end
    if G.labPending or G.frameworkPendingBuild or G.necropolisMode or G.thievesDenPending or G.thievesDenPendingBuild then return false end
    if G.magistratePending then return false end
    if uiButtonIsActive('btnAbility') or uiButtonIsActive('btnAbility2') then return false end
    if playerHasInteractiveDistrictAbility(color) then return false end
    if playerHasBuildOption(color) then return false end
    local seat = Player[color]
    if not seat then return false end
    logTo(color, 'AUTO-END: No legal actions remain. Ending your turn.')
    onBtnEnd(seat)
    return true
end

function scheduleAutoEndTurnCheck(color, delay)
    if not color then return end
    Wait.time(function()
        if color == G.currentColor then
            pcall(function() tryAutoEndTurn(color) end)
        end
    end, delay or 0.15)
end

local function scheduleAdvanceTurn(delay)
    if G.turnAdvancePending or G.roundEnding then return false end
    G.turnAdvancePending = true
    clearTurnTimer()
    Wait.time(function()
        G.turnAdvancePending = false
        pcall(advanceTurn)
    end, delay or 0.4)
    return true
end

-- Refreshes all per-district ability buttons independently.
-- Each interactive district now has its own dedicated button.
function refreshUniqueAbilityButton(color)
    if G.phase ~= 'TURN' then
        btn('btnUniqueAbility', false)
        btn('btnDistrictLab',   false)
        btn('btnDistrictMuseum',false)
        btn('btnDistrictArmory',false)
        return
    end

    -- Bewitched mini-turn: gather only. Hide Smithy / Lab / Museum / Armory.
    if witchBewitchedGatherOnly and witchBewitchedGatherOnly() then
        btn('btnUniqueAbility', false)
        btn('btnDistrictLab',   false)
        btn('btnDistrictMuseum',false)
        btn('btnDistrictArmory',false)
        refreshCharacterAbilityButtons(color)
        if color == G.currentColor then scheduleAutoEndTurnCheck(color, 0.05) end
        return
    end

    -- Smithy button
    local smithyAvail = hasUnique(color,'Smithy') and not G.smithyUsed
    if smithyAvail then
        UI.setAttribute('btnUniqueAbility','text','🔨  Smithy: Pay 2g → Draw 3')
        UI.setAttribute('btnUniqueAbility','colors','#004466|#0077AA|#003355|#004466')
    else
        UI.setAttribute('btnUniqueAbility','text','🔨  Smithy (used)')
        UI.setAttribute('btnUniqueAbility','colors','#333333|#333333|#333333|#333333')
    end
    btn('btnUniqueAbility', hasUnique(color,'Smithy'))

    -- Laboratory button
    if hasUnique(color,'Laboratory') then
        if G.labUsed then
            UI.setAttribute('btnDistrictLab','text','🧪  Lab: used this turn')
            UI.setAttribute('btnDistrictLab','colors','#333333|#333333|#333333|#333333')
        elseif G.labPending and not G.labPendingDiscarded then
            UI.setAttribute('btnDistrictLab','text','🧪  Lab: Await deck discard')
            UI.setAttribute('btnDistrictLab','colors','#7A5C00|#C49A00|#5C4500|#7A5C00')
        elseif G.labPending and G.labPendingDiscarded then
            UI.setAttribute('btnDistrictLab','text','✅  Confirm Lab discard (+2g)')
            UI.setAttribute('btnDistrictLab','colors','#1B6B3A|#27AE60|#145A32|#1B6B3A')
        elseif G.labPending then
            UI.setAttribute('btnDistrictLab','text','✅  Confirm Lab discard (+2g)')
            UI.setAttribute('btnDistrictLab','colors','#1B6B3A|#27AE60|#145A32|#1B6B3A')
        else
            UI.setAttribute('btnDistrictLab','text','🧪  Lab: Discard card → +2g')
            UI.setAttribute('btnDistrictLab','colors','#004466|#0077AA|#003355|#004466')
        end
        btn('btnDistrictLab', true)
    else
        btn('btnDistrictLab', false)
    end

    -- Museum button
    if hasUnique(color,'Museum') then
        if G.museumUsed then
            UI.setAttribute('btnDistrictMuseum','text','🏛  Museum: used this turn')
            UI.setAttribute('btnDistrictMuseum','colors','#333333|#333333|#333333|#333333')
        else
            UI.setAttribute('btnDistrictMuseum','text','🏛  Museum: Tuck card (+1pt)')
            UI.setAttribute('btnDistrictMuseum','colors','#004466|#0077AA|#003355|#004466')
        end
        btn('btnDistrictMuseum', true)
    else
        btn('btnDistrictMuseum', false)
    end

    -- Armory button
    if hasUnique(color,'Armory') then
        if G.armoryUsed then
            UI.setAttribute('btnDistrictArmory','text','💥  Armory: used this turn')
            UI.setAttribute('btnDistrictArmory','colors','#333333|#333333|#333333|#333333')
        else
            UI.setAttribute('btnDistrictArmory','text','💥  Armory: Sacrifice → Destroy')
            UI.setAttribute('btnDistrictArmory','colors','#004466|#0077AA|#003355|#004466')
        end
        btn('btnDistrictArmory', true)
    else
        btn('btnDistrictArmory', false)
    end

    refreshCharacterAbilityButtons(color)
    if color == G.currentColor then scheduleAutoEndTurnCheck(color, 0.05) end
end

-- Ping the table at the player's seat and glow their character token.
-- Called at the start of every turn so players know whose turn it is.
local function notifyTurnStart(playerColor, charGuid)
    local pos = PLAYER_POS[playerColor]
    -- pingTable only works for human (non-bot) seats.
    -- Calling it on a bot seat throws a C# null reference in TTS.
    if pos and not (G.bots and G.bots[playerColor]) then
        pcall(function()
            local p = Player[playerColor]
            if p then p.pingTable(pos) end
        end)
    end
    -- Glow the character token in the player's color for 3 seconds (works for bots too)
    local tokenGuid = charGuid and CHAR_TOKEN[charGuid]
    if tokenGuid then
        local token = obj(tokenGuid)
        if token then
            local rgb = COLOR_RGB[playerColor] or {1,1,1}
            pcall(function() token.highlightOn(rgb, 3) end)
        end
    end
end

function advanceTurn()
    if G.resetting then return end
    if G.phase ~= 'TURN' or G.roundEnding then return end
    G.turnAdvancePending = false

    -- Always clear any leftover targeting state from the previous turn.
    -- Async bot picks (e.g. Blackmailer 0.4s fake-pick delay) can leave G.targeting
    -- set and pnlTarget visible when the next player's turn begins.
    G.targeting = nil
    UI.setAttribute('pnlTarget',       'active', 'false')
    UI.setAttribute('pnlTargetPlayer', 'active', 'false')

    G.turnStep = G.turnStep + 1

    -- Skip killed character
    while G.turnStep <= #G.turnOrder do
        local e = G.turnOrder[G.turnStep]
        if e.guid == G.killedChar then
            printToAll('💀  Rank '..e.rank..' — '..e.name..' was killed. Turn skipped.',{0.8,0.3,0.3})
            G.turnStep = G.turnStep + 1
        else
            break
        end
    end

    if G.turnStep > #G.turnOrder then endRound(); return end

    -- Safety net: return Wizard-borrowed cards for the seat that just ended
    -- (must run BEFORE currentColor flips to the next player).
    returnWizardCards(G.wizardBorrower or G.currentColor)

    local e = G.turnOrder[G.turnStep]
    G.currentColor   = e.color
    G.currentChar    = e.guid
    G.hasGathered    = false
    G.abilityUsed    = false
    G.buildCount     = 0
    G.alchemistGold  = 0
    G.wizardPeeking       = false
    G.wizardFreeBuilds    = 0
    G.wizardBorrowedFrom  = nil
    G.wizardBorrower      = nil
    G.wizardBorrowedGuids = nil
    G.labUsed = false; G.labPending = false; G.labPendingDiscarded = false; G.labPendingCardName = nil
    G.frameworkPendingBuild = nil; G.frameworkMode = false; G.frameworkResume = false
    -- Reset Laboratory button colour so the grey-out from a previous turn doesn't persist
    UI.setAttribute('btnUniqueAbility','colors','#004466|#0077AA|#003355|#004466')
    G.smithyUsed = false; G.necropolisMode = false; G.necropolisUsed = false
    G.museumUsed = false; G.abbotRichUsed = false
    G.armoryUsed = false; G.armoryUser = nil
    G.mustDiscard    = 0   -- cards player must return to deck before ending turn
    G.mustDiscardShuffle = false
    G.seerMustReturn = 0   -- cards Seer must give back to other players
    G.seerReturnTargets = {}
    G.thievesDenDiscount = 0
    G.thievesDenPending  = nil
    G.thievesDenPendingBuild = nil
    G.theaterUsed = G.theaterUsed or {}; G.theaterUsed[G.currentColor] = false
    G.witchOnHold = false        -- cleared each turn; set true after witch picks bewitch target
    G.witchPendingResume = false -- cleared each turn; set true when bewitched player must discard before Witch resumes
    G.witchResuming = false -- set true only during resumeWitchTurn so Witch can build then
    G.seizeUsed = false          -- Marshal seize used this turn
    G.warlordIncomeUsed = false  -- Warlord military income used this turn
    G.diplomatIncomeUsed = false -- Diplomat military income used this turn
    G.cardinalIncomeUsed = false
    G.blackmailNeedsGather = false
    G.cardinalPendingBuild = nil
    G.cardinalBorrowUsed = false
    G.cardinalBuildResuming = false
    G.cardinalBuiltGuids = {}
    G.artistUsedCoins = {}
    G.spyRevealedCards = nil
    G.spyRevealTarget  = nil
    G.magicianSwapPending = false

    -- Set build limit per character
    if e.guid == GUID.architect   then G.buildLimit = 3
    elseif e.guid == GUID.seer    then G.buildLimit = 2
    elseif e.guid == GUID.scholar then G.buildLimit = 2
    elseif e.guid == GUID.navigator then G.buildLimit = 0
    elseif e.guid == GUID.witch   then G.buildLimit = 0  -- Witch cannot build during initial turn; only during resume
    else G.buildLimit = 1
    end

    -- If bewitched: the actual turn-taker's gather+turn-end happens, then witch resumes
    local isBewitched = (e.guid == G.bewitchedChar)

    -- Flip character card face-up to reveal
    local card = obj(e.guid)
    if card then pcall(function() card.setRotation({0,0,0}) end) end

    -- Bishop protection is passive for the round once Bishop is revealed, unless bewitched.
    if e.guid == GUID.bishop and not isBewitched then
        G.bishopColor = e.color
    end
    -- Bewitched King / Patrician still take the crown (rulebook p. 10, 12).
    if isBewitched and (e.guid == GUID.king or e.guid == GUID.patrician) then
        for i,c in ipairs(G.players) do
            if c == e.color then G.crownIndex = i; break end
        end
        G.crownMovedThisRound = true
        moveCrown(e.color); setCrownUI()
        printToAll(e.color..' ('..e.name..') is bewitched but still takes the crown!',{1,0.9,0.4})
    end

    -- Bob the token
    local tokenGuid = CHAR_TOKEN[e.guid]
    if tokenGuid then
        local token = obj(tokenGuid)
        if token then
            pcall(function()
                local tp = token.getPosition()
                token.setPositionSmooth({x=tp.x,y=tp.y+0.8,z=tp.z})
                Wait.time(function() pcall(function() if token then token.setPositionSmooth(tp) end end) end, 1.0)
            end)
        end
    end

    -- Announce (this is the moment the character is revealed to all).
    -- One printToAll per banner: separate prints issued in the same frame can
    -- appear out of order in the console/chat.
    local turnLine = isBewitched
        and '  🧙  BEWITCHED — gather only, then Witch takes over'
        or  '  ►  '..e.color.."'s turn!"
    printToAll('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
        ..'  ⚜  Rank '..e.rank..' — '..e.name..'\n'
        ..turnLine..'\n'
        ..'━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',{1,0.9,0.4})

    -- Ping + glow at the active player's seat
    notifyTurnStart(e.color, e.guid)

    -- Bishop protection is passive for the round once Bishop is revealed (p. 12).
    -- If Bishop is bewitched, protection moves to the Witch when she resumes.
    if e.guid == GUID.bishop and not isBewitched then
        G.bishopColor = e.color
        printToAll('⛪  '..e.color..' (Bishop): rank 8 cannot use its ability on these districts this round.', {0.5,0.7,1.0})
    end

    -- Thief steal: happens when character is revealed
    if G.robbedChar == e.guid and G.thiefColor then
        local stolen = G.gold[e.color] or 0
        if stolen > 0 then
            G.gold[e.color] = 0
            G.gold[G.thiefColor] = (G.gold[G.thiefColor] or 0) + stolen
            notifyAbbotGoldChanged()
            -- Move coins physically
            local tp = PLAYER_POS[e.color]
            local pp = PLAYER_POS[G.thiefColor]
            if tp and pp then
                local radius = 10
                local moved = 0
                for _,o in ipairs(getAllObjects()) do
                    if moved >= stolen then break end
                    pcall(function()
                        if o.getName() == 'Gold' then
                            if G.lockedCoins and G.lockedCoins[o.getGUID()] then return end
                            local p = o.getPosition()
                            if math.sqrt((p.x-tp.x)^2+(p.z-tp.z)^2) <= radius then
                                liftThenPlace(o, {x=pp.x+(math.random()-0.5)*1.5,y=pp.y,z=pp.z-4+(math.random()-0.5)*1.5}, moved*0.08)
                                moved = moved + 1
                            end
                        end
                    end)
                end
            end
            updateGoldUI()
            printToAll('💰  '..G.thiefColor..' (Thief) stole '..stolen..'g from '..e.color..'!',{1,0.8,0.2})
        end
    end

    -- Magistrate warrants stay face-down when the warranted rank is called.
    -- The signed warrant is revealed only if that player pays to build and the
    -- Magistrate chooses to confiscate (rulebook p. 10). A robbed target still
    -- takes their turn; a killed rank 1 cannot share the cast with Magistrate.

    -- Blackmailer threat: mark pending; the second block below prints the warning and sets UI.
    if G.blackmailTargets and G.blackmailTargets[e.guid] then
        G.blackmailPending = e.guid
    end

    setTurnUI('Turn: '..e.name..'\n('..e.color..')', e.color)
    if isBewitched then
        setStatus(e.color..': gather resources only.\nWitch resumes after.')
    elseif e.guid == GUID.witch then
        setStatus('Gather, Bewitch a rank, End Turn.\n(Build during resume phase only.)')
    elseif e.guid == GUID.navigator then
        setStatus('Gather 2g/2 cards, then use ability\nfor +4 gold or +4 cards. No building.')
    else
        setStatus('Gather resources, use ability,\nbuild, then End Turn.')
    end

    -- Show gather buttons (normal 2g / draw 2 for everyone, including Navigator)
    btn('btnGold', true)
    UI.setValue('btnGold','💰  Take 2 Gold')
    btn('btnDraw', true)
    UI.setValue('btnDraw','🃏  Draw 2 Cards')
    btn('btnEnd', true)

    -- Show ability buttons and update their tooltips for this character
    local labels   = ABILITY_LABEL[e.guid]
    local tooltips = ABILITY_TOOLTIP[e.guid]
    if labels and not isBewitched then
        if labels[1] and labels[1] ~= '' then
            UI.setAttribute('btnAbility','text','✨  '..labels[1])
            btn('btnAbility', true)
            if tooltips and tooltips[1] and tooltips[1] ~= '' then
                UI.setAttribute('btnAbility', 'tooltip', tooltips[1])
            end
        else
            btn('btnAbility', false)
        end
        if labels[2] and labels[2] ~= '' then
            UI.setAttribute('btnAbility2','text','✨  '..labels[2])
            btn('btnAbility2', true)
            if tooltips and tooltips[2] and tooltips[2] ~= '' then
                UI.setAttribute('btnAbility2', 'tooltip', tooltips[2])
            end
        else
            btn('btnAbility2', false)
        end
    else
        btn('btnAbility', false); btn('btnAbility2', false)
    end

    if isBewitched then
        btn('btnAbility', false); btn('btnAbility2', false)
    end

    -- Blackmailer: if this player is threatened, show a warning but HIDE pay/refuse until after gather
    if G.blackmailPending and G.blackmailPending == e.guid then
        local half = math.floor((G.gold[e.color] or 0) / 2)
        logTo(e.color, '⚠️  You are THREATENED by '..(G.blackmailerColor or '?')..'! You MUST gather resources first, THEN choose to Pay ('..half..'g) or Refuse.')
        -- Buttons shown AFTER gather (see onBtnGold/onBtnDraw)
        btn('btnAbility', false); btn('btnAbility2', false)
        G.blackmailResolved = false
        G.blackmailNeedsGather = true  -- flag: reveal pay/refuse after gather
    end

    -- Show/hide the District Ability button based on what the player has built
    refreshUniqueAbilityButton(e.color)

    local botTurn = isBot(e.color)
    if not botTurn then
        if e.guid == GUID.witch then
            logTo(e.color, '>> YOUR TURN as Witch! Gather resources, then Bewitch a character rank, then End Turn. You will build during the RESUME phase after the bewitched player gathers.')
        elseif e.guid == GUID.navigator then
            logTo(e.color, '>> YOUR TURN as Navigator! Gather resources (2g or 2 cards) as normal, then use your ability to take 4 gold OR draw 4 cards. You cannot build any districts this turn.')
        else
            logTo(e.color, '>> YOUR TURN as '..e.name..'! Gather resources, use your ability, build, then End Turn.')
        end
    end

    -- Bot: auto-play after a short visual delay
    if botTurn then
        local delay = (BOT and BOT.thinkDelay and BOT.thinkDelay(e.color, 0.5)) or 1.2
        Wait.time(function() botDoTurn(e.color) end, delay)
    else
        startTurnTimer('TURN', e.color)
    end
end

-- ============================================================
--  GATHER RESOURCES
-- ============================================================
function onBtnGold(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end
    if G.hasGathered then logTo(player.color,'Already gathered this turn!'); return end
    G.hasGathered = true

    giveGold(player.color, 2)
    logTo(player.color, 'Took 2g. Total: '..G.gold[player.color]..'g')
    -- Gold Mine passive
    applyGatherPassives(player.color, 'gold')
    btn('btnGold', false); btn('btnDraw', false)

    -- Blackmailer: now that resources are gathered, show Pay/Refuse buttons
    if G.blackmailNeedsGather and G.blackmailPending then
        G.blackmailNeedsGather = false
        local half = math.floor((G.gold[player.color] or 0) / 2)
        UI.setAttribute('btnAbility','text','💰  Pay Blackmailer ('..half..'g)')
        UI.setAttribute('btnAbility','tooltip','Pay half your gold to the Blackmailer. Threat removed, identity secret.')
        btn('btnAbility', true)
        UI.setAttribute('btnAbility2','text','✋  Refuse Blackmail')
        UI.setAttribute('btnAbility2','tooltip','Refuse payment. The Blackmailer may reveal your marker; if it is the Flowered Lace, they take ALL your gold.')
        btn('btnAbility2', true)
        if HUD.syncTargetingHud then HUD.syncTargetingHud() end
        logTo(player.color, 'Resources gathered. Now choose: Pay ('..half..'g) or Refuse the blackmail.')
        setStatus('Resources gathered. Resolve blackmail:\nPay or Refuse, then use ability and build.')
    else
        -- General post-gather status update
        local e2 = G.turnOrder[G.turnStep]
        if e2 then
            if G.witchResuming then
                setStatus(player.color..': use '..e2.name.."'s ability and build.")
            elseif (G.buildLimit or 1) == 0 then
                setStatus('Resources gathered. Use ability,\nthen End Turn.')
            else
                setStatus('Resources gathered. Use ability,\nbuild, then End Turn.')
            end
        end
    end

    -- Bewitched: turn immediately ends after gathering, Witch resumes
    local e = G.turnOrder[G.turnStep]
    if e and e.guid == G.bewitchedChar and G.witchColor then
        btn('btnEnd', false)
        Wait.time(function() resumeWitchTurn(e) end, 0.8)
    end
    scheduleAutoEndTurnCheck(player.color, 0.2)
end

function onBtnDraw(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end
    if G.hasGathered then logTo(player.color,'Already gathered this turn!'); return end
    G.hasGathered = true

    local deck = findDistrictDeck()

    if deck then
        local hasLib = hasUnique and hasUnique(player.color,'Library')
        local hasObs = hasUnique and hasUnique(player.color,'Observatory')
        local drawCount = hasObs and 3 or 2
        deck.deal(drawCount, player.color)
        if hasLib then
            -- Library keeps every drawn card; Observatory still raises the draw to 3.
            if hasObs then
                logTo(player.color, 'LIBRARY + OBSERVATORY: Drew 3 cards — keep ALL of them!')
            else
                logTo(player.color, 'LIBRARY: Drew 2 cards — keep ALL of them!')
            end
        elseif hasObs then
            G.mustDiscard = 2   -- must return 2 of the 3 drawn cards
            logTo(player.color, 'OBSERVATORY: Drew 3 cards — keep 1. You MUST drag the 2 unwanted cards face-down onto the district deck before ending your turn.')
        else
            G.mustDiscard = 1   -- player must return 1 card to deck before ending turn
            logTo(player.color, 'Drew 2 cards — keep 1. You MUST drag the unwanted card face-down onto the district deck before you can end your turn.')
            printToAll('📋  '..player.color..' is choosing 1 of 2 drawn cards — please wait.',{0.8,0.8,1.0})
        end
    else
        logTo(player.color, 'District deck not found!')
    end
    btn('btnGold', false); btn('btnDraw', false)

    -- Blackmailer: now that resources are gathered, show Pay/Refuse buttons
    if G.blackmailNeedsGather and G.blackmailPending then
        G.blackmailNeedsGather = false
        local half = math.floor((G.gold[player.color] or 0) / 2)
        UI.setAttribute('btnAbility','text','💰  Pay Blackmailer ('..half..'g)')
        UI.setAttribute('btnAbility','tooltip','Pay half your gold to the Blackmailer. Threat removed, identity secret.')
        btn('btnAbility', true)
        UI.setAttribute('btnAbility2','text','✋  Refuse Blackmail')
        UI.setAttribute('btnAbility2','tooltip','Refuse payment. The Blackmailer may reveal your marker; if it is the Flowered Lace, they take ALL your gold.')
        btn('btnAbility2', true)
        if HUD.syncTargetingHud then HUD.syncTargetingHud() end
        logTo(player.color, 'Resources gathered. Now choose: Pay ('..half..'g) or Refuse the blackmail.')
        setStatus('Resources gathered. Resolve blackmail:\nPay or Refuse, then use ability and build.')
    else
        -- General post-gather status update
        local eg = G.turnOrder[G.turnStep]
        if eg then
            if G.witchResuming then
                setStatus(player.color..': use '..eg.name.."'s ability and build.")
            elseif (G.buildLimit or 1) == 0 then
                setStatus('Resources gathered. Use ability,\nthen End Turn.')
            else
                setStatus('Resources gathered. Use ability,\nbuild, then End Turn.')
            end
        end
    end

    -- Bewitched: turn ends after gathering, then Witch resumes.
    -- If the bewitched player drew cards and still owes a discard, wait for that
    -- first — resumeWitchTurn will be called from onObjectDrop once mustDiscard hits 0.
    local e2 = G.turnOrder[G.turnStep]
    if e2 and e2.guid == G.bewitchedChar and G.witchColor then
        btn('btnEnd', false)
        if (G.mustDiscard or 0) > 0 then
            -- Player must discard first; set a flag so onObjectDrop knows to resume Witch
            G.witchPendingResume = true
            logTo(player.color, 'Drew 2 cards — drag the unwanted card face-down onto the district deck first, then the Witch will resume.')
        else
            Wait.time(function() resumeWitchTurn(e2) end, 0.8)
        end
    end
    scheduleAutoEndTurnCheck(player.color, 0.2)
end

-- ============================================================
--  WITCH RESUME
--  Called when the bewitched character finishes their gather-only
--  mini-turn. Witch now plays as the bewitched character.
-- ============================================================
function resumeWitchTurn(e)
    if not G.witchColor or not e then return end
    printToAll('🧙  Witch ('..G.witchColor..') now takes their turn as '..e.name..'!',{0.7,0.4,1.0})
    G.currentColor = G.witchColor
    G.currentChar  = e.guid    -- ensure bot sees the bewitched character's guid
    -- Bewitched Bishop: rank 8 protection applies to the Witch's districts (p. 12).
    if e.guid == GUID.bishop then
        G.bishopColor = G.witchColor
        printToAll('⛪  Witch ('..G.witchColor..') has Bishop protection from rank 8 this round.', {0.5,0.7,1.0})
    end
    G.hasGathered  = true   -- Witch already gathered during her initial turn; no second gather in resume
    G.abilityUsed  = false
    G.abbotRichUsed = false
    G.buildCount   = 0
    G.mustDiscard  = 0
    G.mustDiscardShuffle = false
    G.witchOnHold  = false
    G.witchResuming = true  -- Witch is now in resume phase — building allowed
    -- Witch already gathered — if the bewitched character was blackmailed, resolve it now
    G.blackmailNeedsGather = false

    -- Witch uses her OWN city and gold. Reset once-per-turn unique flags so the
    -- bewitched gather-only mini-turn cannot consume (or leak) them.
    G.labUsed = false; G.labPending = false; G.labPendingDiscarded = false; G.labPendingCardName = nil
    G.smithyUsed = false; G.necropolisMode = false; G.necropolisUsed = false
    G.museumUsed = false
    G.armoryUsed = false; G.armoryUser = nil
    G.theaterUsed = G.theaterUsed or {}; G.theaterUsed[G.witchColor] = false

    -- Build limit inherits from bewitched character's rules
    if e.guid == GUID.architect   then G.buildLimit = 3
    elseif e.guid == GUID.scholar  then G.buildLimit = 2
    elseif e.guid == GUID.seer     then G.buildLimit = 2
    elseif e.guid == GUID.navigator then G.buildLimit = 0
    else G.buildLimit = 1
    end

    setTurnUI('Witch turn:\n'..e.name, G.witchColor)
    -- Ping + glow at the Witch's seat (she is now the active player)
    notifyTurnStart(G.witchColor, e.guid)
    if G.buildLimit == 0 then
        setStatus(G.witchColor..': use '..e.name.."'s ability. No building (Navigator).")
    else
        setStatus(G.witchColor..': use '..e.name.."'s ability and build in your city.")
    end
    local witchIsBot = isBot(G.witchColor)
    if not witchIsBot then
        logTo(G.witchColor, '>> WITCH RESUME: You now play as '..e.name..'. Use their ability and build in YOUR city with YOUR gold! (You already gathered on your initial turn.)')
    end

    -- Show ability buttons for the bewitched character
    local labels   = ABILITY_LABEL[e.guid]
    local tooltips = ABILITY_TOOLTIP[e.guid]
    btn('btnAbility', false); btn('btnAbility2', false)
    if labels then
        if labels[1] and labels[1] ~= '' then
            UI.setAttribute('btnAbility','text','✨  '..labels[1]); btn('btnAbility',true)
            if tooltips and tooltips[1] and tooltips[1] ~= '' then
                UI.setAttribute('btnAbility','tooltip', tooltips[1])
            end
        end
        if labels[2] and labels[2] ~= '' then
            UI.setAttribute('btnAbility2','text','✨  '..labels[2]); btn('btnAbility2',true)
            if tooltips and tooltips[2] and tooltips[2] ~= '' then
                UI.setAttribute('btnAbility2','tooltip', tooltips[2])
            end
        end
    end
    -- Witch already gathered on her initial turn — no second gather in resume phase
    btn('btnGold', false); btn('btnDraw', false)
    btn('btnEnd', true)

    -- Unique district buttons must match the Witch's city, not the bewitched player's.
    -- UI.setAttribute is mirrored across Card / Ribbon / Pill and both themes.
    refreshUniqueAbilityButton(G.witchColor)
    if refreshCharacterAbilityButtons then refreshCharacterAbilityButtons(G.witchColor) end
    if hudApply then pcall(hudApply) end
    if hudScheduleBodyHeight then hudScheduleBodyHeight() end

    -- If the bewitched character was blackmailed, Witch must resolve it now
    -- (blackmailNeedsGather was already cleared above since Witch already gathered)
    if G.blackmailPending and G.blackmailPending == e.guid then
        local half = math.floor((G.gold[G.witchColor] or 0) / 2)
        UI.setAttribute('btnAbility','text','💰  Pay Blackmailer ('..half..'g)')
        UI.setAttribute('btnAbility','tooltip','Pay half your gold to the Blackmailer. Threat removed.')
        btn('btnAbility', true)
        UI.setAttribute('btnAbility2','text','✋  Refuse Blackmail')
        UI.setAttribute('btnAbility2','tooltip','Refuse payment. The Blackmailer may reveal your marker; if it is the Flowered Lace, they take ALL your gold.')
        btn('btnAbility2', true)
        if HUD.syncTargetingHud then HUD.syncTargetingHud() end
        G.blackmailResolved = false
        logTo(G.witchColor, '⚠️  The bewitched character was threatened! Resolve the blackmail: Pay ('..half..'g) or Refuse, then use '..e.name.."'s ability and build.")
        setStatus('Resolve blackmail: Pay or Refuse,\nthen use ability and build.')
    end

    -- Bewitched Bishop: rank 8 may hit the Bishop's districts, but not the Witch's.
    if e.guid == GUID.bishop then
        G.bishopColor = G.witchColor
    end

    G.bewitchedChar = nil  -- clear so witch's own end-turn goes normally

    -- Bot witch: auto-play the bewitched character's turn
    if witchIsBot then
        Wait.time(function() botDoTurn(G.witchColor) end, 1.5)
    end
end

-- ============================================================
--  END TURN
-- ============================================================
function buildFeedbackStateDump()
    local lines = {}
    local function add(s) table.insert(lines, s) end
    add('Phase: '  .. tostring(G.phase)        .. '  |  Round: '  .. tostring(G.roundNumber))
    add('Turn: '   .. tostring(G.currentColor) .. '  |  Char: '   .. tostring(G.currentChar and (CHAR_NAME[G.currentChar] or G.currentChar) or '—'))
    add('Crown: '  .. tostring(G.players and G.crownIndex and G.players[G.crownIndex] or nil) .. '  |  Step: '   .. tostring(G.turnStep) .. '/' .. tostring(#(G.turnOrder or {})))
    add('Gathered: '.. tostring(G.hasGathered) .. '  |  BuildCount: ' .. tostring(G.buildCount) .. '/' .. tostring(G.buildLimit))
    add('AbilityUsed: ' .. tostring(G.abilityUsed) .. '  |  Targeting: ' .. tostring(G.targeting))
    add('Workshop: ' .. tostring(FEEDBACK and FEEDBACK.workshopId or '2186767639'))
    add('────────────────────────────────')
    for _, c in ipairs(G.players or {}) do
        add(c .. ':  '
            .. tostring(G.gold[c] or 0) .. 'g'
            .. '  |  Cards: ' .. tostring(cityCardCount(c))
            .. '  |  Completion: ' .. tostring(G.citySize[c] or 0) .. '/' .. tostring(cityThreshold())
            .. '  |  Score: ' .. tostring(G.cityScore[c] or 0)
            .. ((isBot and isBot(c)) and '  |  BOT' or ''))
    end
    add('────────────────────────────────')
    local flags = {}
    local check = {
        witchOnHold='witchOnHold', witchResuming='witchResuming',
        cardinalPendingBuild='cardinalPending', cardinalBuildResuming='cardinalResuming',
        cardinalCardTarget='cardinalTarget',
        necropolisPendingBuild='necropolisPending',
        thievesDenPendingBuild='thievesDenPending',
        spyRevealedCards='spyRevealed',
        mustDiscard='mustDiscard',
        killedChar='killed', bewitchedChar='bewitched', robbedChar='robbed',
        wizardPeeking='wizardPeeking',
    }
    for k, label in pairs(check) do
        if G[k] and G[k] ~= false and G[k] ~= 0 then
            local v = type(G[k]) == 'table' and '(table)' or tostring(G[k])
            table.insert(flags, label .. '=' .. v)
        end
    end
    if #flags > 0 then add('Flags: ' .. table.concat(flags, '  ')) else add('Flags: (none)') end
    return table.concat(lines, '\n')
end


-- Upsert a Notebook tab by title (TTS has no setNotebookTabs).
function upsertNotebookTab(title, body, color)
    title = title or 'Citadels'
    body = body or ''
    color = color or 'Grey'
    local updated = false
    pcall(function()
        for _, tab in ipairs(Notes.getNotebookTabs() or {}) do
            if tab and tab.title == title and tab.index ~= nil then
                Notes.editNotebookTab({
                    index = tab.index,
                    title = title,
                    body  = body,
                    color = color,
                })
                updated = true
                break
            end
        end
    end)
    if updated then return true end
    local idx = -1
    pcall(function()
        idx = Notes.addNotebookTab({
            title = title,
            body  = body,
            color = color,
        }) or -1
    end)
    return idx ~= nil and idx >= 0
end

function publishFeedbackDraft(player, kind, newIssueUrl)
    local title = (kind == 'feature') and 'FEATURE IDEA' or 'BUG REPORT'
    local emoji = (kind == 'feature') and '💡' or '🐛'
    local dump = buildFeedbackStateDump()
    local body = table.concat({
        '════════════════════════════════',
        emoji .. '  ' .. title .. ' — ' .. os.date('%Y-%m-%d %H:%M:%S'),
        'Reporter seat: ' .. tostring(player and player.color or '?'),
        '════════════════════════════════',
        dump,
        '════════════════════════════════',
        'HOW TO FILE (no tokens / no auto-post):',
        '1. Copy this Notebook tab (or the chat dump).',
        '2. Open: ' .. tostring(newIssueUrl),
        '3. Paste into the GitHub form and submit.',
        'We triage with labels: needs-triage → approved / denied.',
        'Issues list: ' .. tostring(FEEDBACK.issuesUrl),
        '════════════════════════════════',
    }, '\n')

    printToAll(body, (kind == 'feature') and {0.6, 0.8, 1.0} or {1, 0.6, 0.2})
    log('[' .. title .. ']\n' .. body)
    local okTab = upsertNotebookTab('Citadels Feedback', body, (player and player.color) or 'Grey')
    if player and player.color then
        if okTab then
            logTo(player.color, emoji .. ' Draft saved to Notebook → tab "Citadels Feedback". Open that tab, copy, then use the GitHub link in chat.')
        else
            logTo(player.color, emoji .. ' Could not write Notebook tab — copy the chat dump above instead, then open the GitHub link.')
        end
    end
    if not okTab then
        log('WARNING: Notebook tab write failed (Feedback). Chat dump was still printed.')
    end
end

function onBtnBugReport(player)
    publishFeedbackDraft(player, 'bug', FEEDBACK.bugNewUrl)
end

function onBtnFeatureIdea(player)
    publishFeedbackDraft(player, 'feature', FEEDBACK.featureNewUrl)
end

-- Shared: return any Spy-revealed cards to the target's hand. Called by both
-- onBtnEnd (human) and botEndTurn (bot) so the return always fires.
local function returnSpyCards()
    if not (G.spyRevealedCards and #G.spyRevealedCards > 0 and G.spyRevealTarget) then return end
    local targetColor = G.spyRevealTarget
    local handPos     = HAND_POS[targetColor]
    local faceZ       = (G.bots and G.bots[targetColor]) and 0 or 180
    for i, guid in ipairs(G.spyRevealedCards) do
        local ci = i
        Wait.time(function()
            local c = getObjectFromGUID(guid)
            if c and handPos then pcall(function()
                c.setRotation({0, 0, faceZ})
                c.setPosition({x=handPos.x, y=handPos.y + 4, z=handPos.z})
                Wait.time(function() pcall(function() c.setPosition(handPos) end) end, 0.1)
            end) end
        end, (ci-1)*0.2)
    end
    logTo(targetColor, 'Spy has ended their turn — your hand cards have been returned to your hand.')
    G.spyRevealedCards = nil
    G.spyRevealTarget  = nil
end

-- Wizard-borrowed district cards currently sitting in the Wizard's hand zone,
-- in hand order (left to right). Used to enforce the "keep only 1" rule.
function wizardBorrowedInHand(wizardColor)
    local found = {}
    if not G.wizardBorrowedGuids or not wizardColor or not Player[wizardColor] then return found end
    pcall(function()
        for _, h in ipairs(Player[wizardColor].getHandObjects() or {}) do
            local g = h.getGUID()
            if contains(G.wizardBorrowedGuids, g) then table.insert(found, g) end
        end
    end)
    return found
end

-- Shared: return Wizard-borrowed district cards to the target's hand.
-- The Wizard may keep at most ONE borrowed card (the first one found in their
-- hand); every other borrowed card — on the table, in any hand zone, or extra
-- copies in the Wizard's own hand — goes back to the target.
-- Safe to call from Done, End Turn, timer expiry, bot end, or advanceTurn (idempotent).
function returnWizardCards(wizardColor)
    if not G.wizardBorrowedGuids or #G.wizardBorrowedGuids == 0 then
        G.wizardPeeking = false
        G.wizardBorrowedFrom = nil
        G.wizardBorrower = nil
        G.wizardBorrowedGuids = nil
        return 0
    end

    local wTarget = G.wizardBorrowedFrom
    local borrowed = G.wizardBorrowedGuids or {}
    wizardColor = wizardColor or G.wizardBorrower or G.currentColor
    local theirHP = wTarget and HAND_POS[wTarget]
    local faceZ = (G.bots and wTarget and G.bots[wTarget]) and 0 or 180

    -- Only the first borrowed card in hand order is the Wizard's legal take.
    local inHand = wizardBorrowedInHand(wizardColor)
    local keepGuid = inHand[1]
    local keptName, extraNames = nil, {}

    local returned, keptInHand = 0, 0
    for _, cardGuid in ipairs(borrowed) do
        local c = obj(cardGuid)
        if not c then
            -- Built / destroyed — already handled
        elseif cardGuid == keepGuid then
            keptInHand = keptInHand + 1
            pcall(function() keptName = c.getName() end)
        else
            if contains(inHand, cardGuid) then
                local nm = cardGuid
                pcall(function() nm = c.getName() or cardGuid end)
                table.insert(extraNames, nm)
            end
            -- Eject from any hand zone first (Wizard peek uses removeHandObject,
            -- but players may also pick cards up).
            pcall(function()
                for _, color in ipairs(G.players or {}) do
                    local p = Player[color]
                    if p and p.seated then
                        pcall(function() p.removeHandObject(c) end)
                    end
                end
            end)
            if theirHP then
                local delay = returned * 0.15
                local dest = {x=theirHP.x, y=theirHP.y, z=theirHP.z}
                pcall(function()
                    c.setRotation({0, 0, faceZ})
                    c.setPosition({x=dest.x, y=dest.y + 4, z=dest.z})
                    Wait.time(function()
                        pcall(function() c.setPosition(dest) end)
                    end, 0.1 + delay)
                end)
            end
            returned = returned + 1
        end
    end

    if #extraNames > 0 then
        local list = table.concat(extraNames, ', ')
        if wizardColor then
            logTo(wizardColor, 'WIZARD: You may keep only 1 card from '..tostring(wTarget).."'s hand — "
                ..'returned the extra card(s) you had in hand: '..list..'.')
        end
        if wTarget then
            logTo(wTarget, 'Wizard ('..tostring(wizardColor)..') had taken more than 1 of your cards; the extra card(s) were returned: '..list..'.')
        end
    end
    if returned > 0 and wTarget then
        if wizardColor then
            logTo(wizardColor, 'WIZARD: Returned '..returned..' card(s) to '..wTarget.."'s hand.")
        end
        logTo(wTarget, 'Wizard returned '..returned..' card(s) to your hand.')
    end
    if keptInHand > 0 and wizardColor then
        logTo(wizardColor, 'WIZARD: Kept '..(keptName or '1 card')..' in your hand.')
    end

    G.wizardPeeking = false
    G.wizardBorrowedFrom = nil
    G.wizardBorrower = nil
    G.wizardBorrowedGuids = nil
    return returned
end

local function seerRemainingReturns()
    local pending = 0
    for _, needsCard in pairs(G.seerReturnTargets or {}) do
        if needsCard then pending = pending + 1 end
    end
    return pending
end

local function seerHoldingPos(color, slot)
    local pos = PLAYER_POS[color] or {x=0, y=1, z=0}
    local spread = ((slot or 1) - 1) * CARD_SPREAD_GAP
    if math.abs(pos.x) > 40 then
        local xDir = pos.x > 0 and -10 or 10
        return {x=pos.x + xDir, y=pos.y + 0.5, z=pos.z - 4 + spread}
    end
    local zDir = pos.z >= 0 and -10 or 10
    return {x=pos.x - 4 + spread, y=pos.y + 0.5, z=pos.z + zDir}
end

local function bounceSeerCardBack(color, cardObj)
    if not cardObj then return end
    local dest = seerHoldingPos(color, seerRemainingReturns() + 1)
    pcall(function()
        cardObj.setRotation({0, 0, 180})
        cardObj.setPosition({x=dest.x, y=dest.y + 4, z=dest.z})
        Wait.time(function() pcall(function() cardObj.setPosition(dest) end) end, 0.1)
    end)
end

local function tryHandleSeerReturn(playerColor, droppedObject, pos, guid)
    if (G.seerMustReturn or 0) <= 0 or G.phase ~= 'TURN' then return false end
    if playerColor ~= G.currentColor or G.currentChar ~= GUID.seer then return false end

    for _, otherColor in ipairs(G.players or {}) do
        if otherColor ~= playerColor then
            local areaPos = PLAYER_POS[otherColor]
            local handPos = HAND_POS[otherColor]
            local nearArea = areaPos and math.sqrt((pos.x-areaPos.x)^2+(pos.z-areaPos.z)^2) < 20
            local nearHand = handPos and math.sqrt((pos.x-handPos.x)^2+(pos.z-handPos.z)^2) < 18
            if nearArea or nearHand then
                if not (G.seerReturnTargets and G.seerReturnTargets[otherColor]) then
                    G.cardFromHand[guid] = nil
                    logTo(playerColor, 'SEER: '..otherColor..' does not need a returned card. Choose a different player.')
                    bounceSeerCardBack(playerColor, droppedObject)
                    return true
                end

                if handPos then
                    local faceZ = (G.bots and G.bots[otherColor]) and 0 or 180
                    pcall(function()
                        droppedObject.setRotation({0,0,faceZ})
                        droppedObject.setPosition({x=handPos.x, y=handPos.y+4, z=handPos.z})
                        Wait.time(function()
                            pcall(function() droppedObject.setPosition(handPos) end)
                        end, 0.1)
                    end)
                end

                G.cardFromHand[guid] = nil
                G.seerReturnTargets[otherColor] = nil
                G.seerMustReturn = seerRemainingReturns()

                if G.seerMustReturn > 0 then
                    logTo(playerColor, 'SEER: Card returned to '..otherColor..'. '..G.seerMustReturn..' more card(s) to return.')
                else
                    logTo(playerColor, 'SEER: All cards returned. You may now End Turn.')
                    scheduleAutoEndTurnCheck(playerColor, 0.15)
                end
                return true
            end
        end
    end

    return false
end

function onBtnEnd(player)
    if G.phase ~= 'TURN' then return end
    if not player or player.color ~= G.currentColor then return end
    if G.turnAdvancePending or G.roundEnding then return end
    if not G.hasGathered then logTo(player.color,'You must gather resources first!'); return end
    if G.magistratePending then
        logTo(player.color, 'Wait for the Magistrate to reveal or leave the warrant face-down.')
        return
    end
    if G.currentChar == GUID.witch and not G.witchResuming and not G.abilityUsed then
        logTo(player.color, 'Witch must bewitch a character before ending the initial turn.')
        return
    end
    if requireBlackmailResolved(player.color, 'ending your turn') then return end
    if (G.mustDiscard or 0) > 0 then
        logTo(player.color, 'You must return '..G.mustDiscard..' card(s) to the district deck first — drag them face-down onto the deck.')
        return
    end
    G.seerMustReturn = seerRemainingReturns()
    if (G.seerMustReturn or 0) > 0 then
        logTo(player.color, 'SEER: You must return '..G.seerMustReturn..' more card(s) to other players first — drag a card to each player\'s area.')
        return
    end

    -- Park / Poor House resolve at actual turn end. Witch's initial turn is on hold,
    -- so those effects wait until she resumes (or skip if she never resumes).
    -- Poor House (+1g at 0g) runs BEFORE the Alchemist refund (rulebook p. 15).
    local bewitchedGatherOnly = (G.bewitchedChar and G.currentChar == G.bewitchedChar)
    if not (G.currentChar == GUID.witch and not G.witchResuming) and not bewitchedGatherOnly then
        applyEndOfTurnUniques(player.color)
    end

    -- Alchemist refund
    if G.currentChar == GUID.alchemist and G.alchemistGold > 0 then
        giveGold(player.color, G.alchemistGold)
        logTo(player.color, 'Alchemist: refunded '..G.alchemistGold..'g spent on districts.')
        G.alchemistGold = 0
    end

    -- Tax Collector: if any tax gold accumulated, take it
    -- (Tax gold accumulates via onDistrictBuilt when taxcollector is in play)

    -- Witch: if this was the bewitched player's gather-turn, now witch resumes
    local e = G.turnOrder[G.turnStep]
    local wasBewitched = (e and e.guid == G.bewitchedChar)
    if wasBewitched and G.witchColor then
        resumeWitchTurn(e)
        return
    end

    btn('btnGold',false); btn('btnDraw',false); btn('btnEnd',false)
    btn('btnAbility',false); btn('btnAbility2',false)
    btn('btnUniqueAbility',false); btn('btnDistrictLab',false); btn('btnDistrictMuseum',false); btn('btnDistrictArmory',false)

    returnSpyCards()
    returnWizardCards(player.color)

    debugLog(player.color..' ended their turn.')
    scheduleAdvanceTurn(0.4)
end

-- ============================================================
--  ABILITY HANDLERS
-- ============================================================

-- Helper: prompt current player to name a character by rank
local function promptNameChar(promptMsg, callback)
    -- We use chat: player types the rank number in response
    -- Store callback for onChat to pick up
    G.pendingPrompt = { color=G.currentColor, msg=promptMsg, cb=callback }
    logTo(G.currentColor, promptMsg..' Type the rank number (1-9) in chat.')
end


-- ============================================================
--  UI TARGETING SYSTEM (defined before onBtnAbility so it is in scope)
-- ============================================================
function showRankPicker(prompt, mode)
    G.targeting = mode
    UI.setValue('txtTargetPrompt', prompt)
    -- Label each rank button with the character name if game is running
    for r = 1, 9 do
        local charGuid = G.gameCast and G.gameCast[r]
        local charName = charGuid and CHAR_NAME and CHAR_NAME[charGuid]
        local btn_id   = 'btnRank'..r
        if charName then
            -- Show rank number + abbreviated name so player knows what's at each slot
            local short = charName:sub(1, 9)  -- truncate long names
            UI.setAttribute(btn_id, 'text',    r..': '..short)
            UI.setAttribute(btn_id, 'tooltip', 'Rank '..r..' — '..charName)
            UI.setAttribute(btn_id, 'fontSize', '9')
        else
            UI.setAttribute(btn_id, 'text',    tostring(r))
            UI.setAttribute(btn_id, 'tooltip', 'Select rank '..r)
            UI.setAttribute(btn_id, 'fontSize', '11')
        end
    end
    UI.setAttribute('pnlTarget', 'active', 'true')
    UI.setAttribute('pnlTargetPlayer', 'active', 'false')
    btn('btnAbility', false); btn('btnAbility2', false)
    if HUD.syncTargetingHud then HUD.syncTargetingHud() end
end


-- Artist beautify picker: supports >8 districts via simple Prev/Next on btnPick7/8.
-- When #list <= 8, all names fit on btnPick1–8 (unchanged). When larger, page size 6
-- with buttons 7/8 as page controls. Index into G.artistPickList uses G.artistPickPage.
function refreshArtistPickButtons()
    local available = G.artistPickList or {}
    local page = G.artistPickPage or 0
    local needsPaging = #available > 8
    local pageSize = needsPaging and 6 or 8
    if page < 0 then page = 0 end
    local maxPage = needsPaging and math.max(0, math.ceil(#available / pageSize) - 1) or 0
    if page > maxPage then page = maxPage end
    G.artistPickPage = page
    local start = page * pageSize
    local shown = needsPaging and pageSize or math.min(8, #available)

    setTargetPlayerPanelLayout('district', needsPaging and 8 or math.min(8, #available))

    local lo = start + 1
    local hi = math.min(#available, start + shown)
    local prompt = 'ARTIST: Beautify which district? (costs 1g)'
    if needsPaging then
        prompt = prompt .. string.format('  [%d–%d of %d]', lo, hi, #available)
    end
    UI.setValue('txtTargetPrompt', prompt)

    for i = 1, shown do
        local bid = 'btnPick'..i
        local idx = start + i
        if idx <= #available then
            UI.setAttribute(bid, 'active', 'true')
            UI.setAttribute(bid, 'text', available[idx])
            UI.setAttribute(bid, 'color', '#FFDD88')
            UI.setAttribute(bid, 'colors', '#554400|#AA8800|#332200|#554400')
        else
            UI.setAttribute(bid, 'active', 'false')
        end
    end
    if needsPaging then
        UI.setAttribute('btnPick7', 'active', 'true')
        UI.setAttribute('btnPick7', 'text', page > 0 and '< Prev page' or '< -')
        UI.setAttribute('btnPick7', 'color', '#AACCEE')
        UI.setAttribute('btnPick7', 'colors', '#223344|#445566|#112233|#223344')
        UI.setAttribute('btnPick8', 'active', 'true')
        UI.setAttribute('btnPick8', 'text', page < maxPage and 'Next page >' or '- >')
        UI.setAttribute('btnPick8', 'color', '#AACCEE')
        UI.setAttribute('btnPick8', 'colors', '#223344|#445566|#112233|#223344')
    else
        for i = shown + 1, 9 do
            UI.setAttribute('btnPick'..i, 'active', 'false')
        end
    end
end

function hideTargetPanels()
    UI.setAttribute('pnlTarget', 'active', 'false')
    UI.setAttribute('pnlTargetPlayer', 'active', 'false')
    setTargetPlayerPanelLayout('compact', 4)
    G.targeting = nil
    -- Bring back any unused rank-8 ability (e.g. Marshal income after a seize)
    -- before the auto-end check looks at which buttons are live.
    local cg = G.currentChar
    if G.phase == 'TURN' and G.currentColor and not isBot(G.currentColor)
       and (cg == GUID.warlord or cg == GUID.diplomat or cg == GUID.marshal) then
        pcall(refreshCharacterAbilityButtons, G.currentColor)
    end
    if HUD.syncTargetingHud then HUD.syncTargetingHud() end
    scheduleAutoEndTurnCheck(G.currentColor, 0.1)
end

-- Rebuild the player target panel dynamically based on current players
function showPlayerPicker(prompt, mode, excludeSelf, excludeColor, includeFn)
    G.targeting = mode
    -- Build the player list
    G.targetPlayerList = {}
    for _, c in ipairs(G.players) do
        local skipSelf = excludeSelf and c == G.currentColor
        local skipOther = excludeColor and c == excludeColor
        local skipFilter = includeFn and not includeFn(c)
        if not skipSelf and not skipOther and not skipFilter then
            table.insert(G.targetPlayerList, c)
        end
    end
    local n = #G.targetPlayerList
    setTargetPlayerPanelLayout('compact', n)
    -- Show prompt text above the buttons
    UI.setValue('txtTargetPrompt', prompt)
    -- Label and enable/disable each pick button based on player list
    for i = 1, 9 do
        local bid = 'btnPick'..i
        if i <= n then
            local pc = G.targetPlayerList[i]
            UI.setAttribute(bid, 'active', 'true')
            UI.setAttribute(bid, 'text', pc)
            UI.setAttribute(bid, 'colors', COLOR_BTN[pc] or '#225533|#33AA66|#1A4428|#225533')
            UI.setAttribute(bid, 'color',  hexOf(pc))
        else
            UI.setAttribute(bid, 'active', 'false')
        end
    end
    UI.setAttribute('pnlTarget', 'active', 'false')
    UI.setAttribute('pnlTargetPlayer', 'active', 'true')
    btn('btnAbility', false); btn('btnAbility2', false)
    if HUD.syncTargetingHud then HUD.syncTargetingHud() end
end

-- Marshal: districts in target's city the Marshal may seize (cost <= 3 after
-- Beautify, not the Keep, not a duplicate of one in the Marshal's city).
-- Empty when the target is the Bishop or has a completed city.
function marshalSeizableDistricts(marshalColor, target)
    local out = {}
    if not target or target == marshalColor or target == G.bishopColor then return out end
    if (G.citySize[target] or 0) >= cityThreshold() then return out end
    local myCity = G.cityNames[marshalColor] or {}
    for name,_ in pairs(G.cityNames[target] or {}) do
        if DISTRICT_DATA[name] and name ~= 'Keep' and not myCity[name]
           and BOT.rank8BuildingCost(target, name) <= 3 then
            table.insert(out, name)
        end
    end
    table.sort(out)
    return out
end

-- Opens the Marshal player picker showing only players with something the
-- Marshal can actually seize (and afford). Returns false if nobody qualifies.
function showMarshalPicker(player)
    local me = player.color
    local gold = G.gold[me] or 0
    local function seizable(c)
        for _, name in ipairs(marshalSeizableDistricts(me, c)) do
            if BOT.rank8MarshalPay(c, name) <= gold then return true end
        end
        return false
    end
    local any = false
    for _, c in ipairs(G.players) do
        if c ~= me and seizable(c) then any = true; break end
    end
    if not any then
        logTo(me, 'MARSHAL: No player has a district you can seize right now. Your Seize is not used.')
        return false
    end
    showPlayerPicker('MARSHAL: Seize a district from which player?', 'marshal_target', true, nil, seizable)
    return true
end

-- Show the player-picker panel repurposed as a district-type picker.
-- Buttons are labelled and colour-coded by district type (1-5).
local DTYPE_LABELS = {
    {name='⚜  Noble',     color='#CCAA00', colors='#664400|#AA8800|#332200|#664400'},
    {name='✝  Religious', color='#4488FF', colors='#002266|#1144BB|#001144|#002266'},
    {name='💰  Trade',    color='#22BB55', colors='#004422|#118844|#002211|#004422'},
    {name='⚔  Military', color='#FF5555', colors='#661111|#CC2222|#330808|#661111'},
    {name='🔮  Unique',   color='#BB66FF', colors='#440077|#8833CC|#220044|#440077'},
}
function showTypePicker(prompt, mode)
    G.targeting = mode
    setTargetPlayerPanelLayout('compact', #DTYPE_LABELS)
    UI.setValue('txtTargetPrompt', prompt)
    for i = 1, 9 do
        local bid = 'btnPick'..i
        if i <= #DTYPE_LABELS then
            local d = DTYPE_LABELS[i]
            UI.setAttribute(bid, 'active', 'true')
            UI.setAttribute(bid, 'text',   d.name)
            UI.setAttribute(bid, 'color',  d.color)
            UI.setAttribute(bid, 'colors', d.colors)
        else
            UI.setAttribute(bid, 'active', 'false')
        end
    end
    UI.setAttribute('pnlTarget',       'active', 'false')
    UI.setAttribute('pnlTargetPlayer', 'active', 'true')
    btn('btnAbility', false); btn('btnAbility2', false)
    if HUD.syncTargetingHud then HUD.syncTargetingHud() end
end

function onTargetCancel(player)
    if G.magistratePending and G.targeting == 'magistrate_confiscate' then
        if player.color ~= G.magistrateColor then return end
        magistrateResolveConfiscation(false)
        return
    end
    if G.targeting == 'blackmail_reveal' then
        if player.color ~= G.blackmailerColor then return end
    elseif G.targeting == 'emperor_heir' then
        return -- crown gift is mandatory
    elseif player.color ~= G.currentColor then
        return
    end
    local wasCardinalPick = (G.targeting == 'cardinal_target' or G.targeting == 'cardinal_card_pick')
    local wasTheaterPick = (G.targeting == 'theater_char_target' or G.targeting == 'theater_char_mychoice')
    hideTargetPanels()
    -- If Cardinal borrow was in progress, clean all state and flip the card back
    if wasCardinalPick or G.cardinalPendingBuild or G.cardinalCardTarget then
        local pb = G.cardinalPendingBuild
        G.cardinalPendingBuild  = nil
        G.cardinalCardTarget    = nil
        G.cardinalCardsNeeded   = nil
        G.cardinalCardPicks     = nil
        G.cardinalHandCards     = nil
        G.cardinalBuildResuming = false
        -- Flip the pending district card face-down (it stayed face-up during the picker)
        if pb and pb.distName then
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName():match('^%s*(.-)%s*$') == pb.distName then
                        local rot = o.getRotation()
                        local faceUp = (math.abs(rot.z) < 45)
                        if faceUp then o.flip() end
                    end
                end)
            end
        end
        logTo(player.color, 'Cardinal borrow cancelled.')
    elseif G.frameworkPendingBuild then
        local fb = G.frameworkPendingBuild
        G.frameworkPendingBuild = nil
        G.frameworkMode = false
        G.frameworkResume = false
        local dropObj = fb and fb.guid and obj(fb.guid)
        if dropObj then pcall(function() dropObj.flip() end) end
        logTo(player.color, 'Framework build cancelled.')
    elseif wasTheaterPick or G.theaterOwner or G.theaterTarget then
        G.theaterOwner = nil
        G.theaterTarget = nil
        G.currentColor = nil
        G.targeting = nil
        logTo(player.color, 'THEATER: Character exchange cancelled. Starting the turn phase.')
        Wait.time(beginTurnPhase, 0.1)
        return
    else
        logTo(player.color, 'Targeting cancelled.')
    end
    -- Cancel never consumes a targeting ability. Clear any half-finished pick state.
    G.abbotTotal = nil
    G.spyData = nil
    G.blackmailReal = nil
    G.blackmailRealRank = nil
    G.destroyTarget = nil
    G.warlordDistrictList = nil
    G.seizeTarget = nil
    G.marshalDistrictList = nil
    G.diplomatTarget = nil
    G.diplomatMyDistrict = nil
    G.diplomatMyList = nil
    G.diplomatTheirList = nil
    G.emperorTarget = nil
    G.armoryTarget = nil
    G.armoryDistrictList = nil
    G.armoryUser = nil
    if not G.wizardPeeking then
        G.wizardFreeBuilds = 0
        G.wizardBorrowedFrom = nil
    end
    if G.currentChar == GUID.magistrate and not G.abilityUsed then
        G.warrantedChar = nil
        G.warrantedRank = nil
        G.warrantBlankRanks = nil
        G.warrantBuilds = nil
    end
    -- Restore ability buttons. Abbot income/collect stay independent and
    -- Collect is shown only while the Abbot is not among the richest.
    local e = G.turnOrder[G.turnStep]
    if e then
        local labels = ABILITY_LABEL[e.guid]
        if labels then
            if labels[1] and labels[1] ~= '' then
                UI.setAttribute('btnAbility','text','✨  '..labels[1]); btn('btnAbility',true)
            end
            if labels[2] and labels[2] ~= '' then
                UI.setAttribute('btnAbility2','text','✨  '..labels[2]); btn('btnAbility2',true)
            end
        end
        if e.guid == GUID.abbot and refreshCharacterAbilityButtons then
            refreshCharacterAbilityButtons(player.color)
        end
    end
end

-- ============================================================
--  THIEVES' DEN — CARD PICKER
--  Replaces the old rank-number prompt with a panel that shows
--  the player's actual hand cards so they can pick which to discard.
-- ============================================================
function showThievesDenPicker()
    local color = G.currentColor
    local pb    = G.thievesDenPendingBuild
    if not pb then return end

    -- Build list of hand cards available to discard (excluding already-selected)
    local selectedSet = {}
    G.thievesDenSelectedCards = G.thievesDenSelectedCards or {}
    for _, sc in ipairs(G.thievesDenSelectedCards) do selectedSet[sc.guid] = true end

    local available = {}
    pcall(function()
        local p = Player[color]
        if not p then return end
        for _, c in ipairs(p.getHandObjects()) do
            local n = (c.getName() or ''):match('^%s*(.-)%s*$')
            -- Only district cards may be discarded — skip character cards
            if n ~= '' and not selectedSet[c.getGUID()] and DISTRICT_DATA[n] then
                table.insert(available, {guid=c.getGUID(), name=n})
            end
        end
    end)
    G.thievesDenHandList = available

    local selectedCount = #G.thievesDenSelectedCards
    local gap           = G.thievesDenGoldGap or 0
    local remaining     = math.max(0, gap - selectedCount)

    G.targeting = 'thieves_pick_card'

    local prompt
    if remaining > 0 then
        prompt = "THIEVES' DEN — pick "..remaining.." more card(s) to discard ("
                 ..selectedCount.." selected, "..remaining.."g still owed):"
    else
        prompt = "THIEVES' DEN — "..selectedCount.." card(s) selected. Confirm to build, or pick more."
    end
    UI.setValue('txtTargetPrompt', prompt)

    local btnIdx = 1
    -- Show Confirm button when enough cards are selected
    if remaining <= 0 then
        UI.setAttribute('btnPick'..btnIdx, 'active',  'true')
        UI.setAttribute('btnPick'..btnIdx, 'text',    '✅  Build now ('..selectedCount..' card(s) used)')
        UI.setAttribute('btnPick'..btnIdx, 'color',   '#88FF88')
        UI.setAttribute('btnPick'..btnIdx, 'colors',  '#1B6B3A|#27AE60|#145A32|#1B6B3A')
        btnIdx = btnIdx + 1
    end

    -- List available hand cards
    for _, hc in ipairs(available) do
        if btnIdx > 8 then break end
        UI.setAttribute('btnPick'..btnIdx, 'active', 'true')
        UI.setAttribute('btnPick'..btnIdx, 'text',   hc.name)
        UI.setAttribute('btnPick'..btnIdx, 'color',  'white')
        UI.setAttribute('btnPick'..btnIdx, 'colors', '#333355|#5555AA|#222244|#333355')
        btnIdx = btnIdx + 1
    end

    -- Hide unused slots
    for i = btnIdx, 9 do UI.setAttribute('btnPick'..i, 'active', 'false') end

    UI.setAttribute('pnlTarget',       'active', 'false')
    UI.setAttribute('pnlTargetPlayer', 'active', 'true')
    btn('btnAbility', false); btn('btnAbility2', false)
    if HUD.syncTargetingHud then HUD.syncTargetingHud() end
end

function confirmThievesDenBuild()
    local pb       = G.thievesDenPendingBuild
    local selected = G.thievesDenSelectedCards or {}
    if not pb then return end

    local discardCount = #selected
    G.thievesDenDiscount       = discardCount
    G.thievesDenPending        = nil
    G.thievesDenPendingBuild   = nil
    G.thievesDenSelectedCards  = {}
    G.thievesDenHandList       = {}
    G.thievesDenGoldGap        = 0
    hideTargetPanels()

    -- Restore character ability buttons that showThievesDenPicker() disabled
    if not G.abilityUsed then
        local labels   = ABILITY_LABEL[G.currentChar]
        local tooltips = ABILITY_TOOLTIP[G.currentChar]
        if labels and labels[1] and labels[1] ~= '' then
            UI.setAttribute('btnAbility','text','✨  '..labels[1])
            if tooltips and tooltips[1] and tooltips[1] ~= '' then
                UI.setAttribute('btnAbility','tooltip',tooltips[1])
            end
            btn('btnAbility', true)
        end
        if labels and labels[2] and labels[2] ~= '' then
            UI.setAttribute('btnAbility2','text','✨  '..labels[2])
            if tooltips and tooltips[2] and tooltips[2] ~= '' then
                UI.setAttribute('btnAbility2','tooltip',tooltips[2])
            end
            btn('btnAbility2', true)
        end
    end

    -- Physically move selected hand cards to the district deck face-down
    local deck = findDistrictDeck()
    for i, sc in ipairs(selected) do
        local cardObj = obj(sc.guid)
        if cardObj then
            local delay = (i - 1) * 0.18
            pcall(function()
                local p = Player[pb.color]
                if p and p.seated then pcall(function() p.removeHandObject(cardObj) end) end
            end)
            Wait.time(function()
                pcall(function()
                    cardObj.setRotation({0, 0, 180})
                    if deck then deck.putObject(cardObj)
                    else liftThenPlace(cardObj, DISCARD_DOWN_POS) end
                end)
            end, delay)
        end
    end

    -- Resume the build after the cards have been sent to the deck
    Wait.time(function()
        local result = onDistrictBuilt({
            color        = pb.color,
            cost         = pb.cost,
            districtType = pb.dtype,
            districtName = pb.dname,
            droppedGuid  = pb.guid,
        })
        if not result then
            local cardObj = obj(pb.guid)
            if cardObj then pcall(function() cardObj.flip() end) end
        end
    end, #selected * 0.18 + 0.4)

    logTo(pb.color, "THIEVES' DEN: Discarded "..discardCount..' card(s) → building '
          ..pb.dname..' with -'..discardCount..'g discount!')
end

-- Declared here, assigned later. handleRankPick runs from a UI click after load,
-- but a local declared later is not visible here and resolves as a nil global.
local blackmailerReveal
local blackmailerPass
local botBestPublicRankTargetRandomized
local botPublicStrategicRankScore

-- Shared rank pick handler
function handleRankPick(player, rank)
    local mode = G.targeting
    if not mode then return end
    -- Magistrate confiscation, Blackmailer reveal, and killed-Emperor crown gift
    -- happen off the current player's turn.
    if mode == 'magistrate_confiscate' then
        if player.color ~= G.magistrateColor then return end
    elseif mode == 'blackmail_reveal' then
        if player.color ~= G.blackmailerColor then return end
    elseif mode == 'emperor_heir' then
        if player.color ~= G.emperorHeirColor then return end
    elseif player.color ~= G.currentColor then
        return
    end
    hideTargetPanels()

    local target = G.gameCast[rank]

    if mode == 'blackmail_reveal' then
        if rank == 1 then
            blackmailerReveal(player.color)
        else
            blackmailerPass()
        end
        return
    elseif mode == 'emperor_heir' then
        local heir = G.targetPlayerList and G.targetPlayerList[rank]
        if not heir or heir == G.emperorHeirColor or heir == (G.players and G.players[G.crownIndex]) then
            logTo(player.color, 'EMPEROR: Give the crown to a different player, not yourself and not the current holder.')
            showPlayerPicker('EMPEROR (killed): Give crown to which player?', 'emperor_heir', false, G.players[G.crownIndex])
            G.targeting = 'emperor_heir'
            return
        end
        for i,c in ipairs(G.players) do
            if c == heir then G.crownIndex = i; break end
        end
        G.crownMovedThisRound = true
        moveCrown(heir); setCrownUI()
        printToAll('👑  Killed Emperor ('..G.emperorHeirColor..') gives the crown to '..heir..'.', {1,0.9,0.4})
        G.emperorHeirColor = nil
        if finishEndRound then finishEndRound() end
        return
    elseif mode == 'abbot_richest' then
        local chosen = G.targetPlayerList and G.targetPlayerList[rank]
        if not chosen then logTo(player.color, 'Invalid selection.'); return end
        G.abbotRichUsed = true
        takeGold(chosen, 1)
        giveGold(player.color, 1)
        logTo(player.color, 'ABBOT: Received 1g from '..chosen..' (tied richest player).')
        logTo(chosen, 'Abbot ('..player.color..') collected 1g from you (tied richest player).')
        refreshCharacterAbilityButtons(player.color)
        return
    end

    if mode == 'kill' then
        if rank == 1 then
            logTo(player.color,'Cannot kill rank 1! Choose another.')
            showRankPicker('ASSASSIN: Kill which rank? (not rank 1, yourself, or revealed)', 'kill')
            return
        end
        if not target then
            logTo(player.color,'No character at rank '..rank..'. Choose another.')
            showRankPicker('ASSASSIN: Kill which rank? (not rank 1, yourself, or revealed)', 'kill')
            return
        end
        if target == G.currentChar then
            logTo(player.color,'Cannot kill yourself! Choose another.')
            showRankPicker('ASSASSIN: Kill which rank? (not rank 1, yourself, or revealed)', 'kill')
            return
        end
        if G.faceUpDiscards and G.faceUpDiscards[target] then
            logTo(player.color,'That character was discarded face-up — they are not in play! Choose another.')
            showRankPicker('ASSASSIN: Kill which rank? (not rank 1, yourself, or revealed)', 'kill')
            return
        end
        G.killedChar = target
        G.abilityUsed = true
        logTo(player.color,'ASSASSIN: Rank '..rank..' ('..CHAR_NAME[target]..') will be killed this round. Their turn will be skipped.')
        debugLog(player.color..' (Assassin) used their ability.')

    elseif mode == 'bewitch' then
        if rank == 1 then
            logTo(player.color,'Cannot bewitch rank 1! Choose another.')
            showRankPicker('WITCH: Bewitch which rank? (not rank 1, yourself, or revealed)', 'bewitch')
            return
        end
        if not target then
            logTo(player.color,'No character at rank '..rank..'. Choose another.')
            showRankPicker('WITCH: Bewitch which rank? (not rank 1, yourself, or revealed)', 'bewitch')
            return
        end
        if target == G.currentChar then
            logTo(player.color,'Cannot bewitch yourself! Choose another.')
            showRankPicker('WITCH: Bewitch which rank? (not rank 1, yourself, or revealed)', 'bewitch')
            return
        end
        if G.faceUpDiscards and G.faceUpDiscards[target] then
            logTo(player.color,'That character was discarded face-up — they are not in play! Choose another.')
            showRankPicker('WITCH: Bewitch which rank? (not rank 1, yourself, or revealed)', 'bewitch')
            return
        end
        G.bewitchedChar = target
        G.witchColor    = player.color
        G.abilityUsed   = true   -- can't use ability again
        G.witchOnHold   = true   -- witch cannot build until she resumes after bewitched player
        G.buildLimit    = 0      -- no building while on hold
        btn('btnAbility', false); btn('btnAbility2', false)
        printToAll('🧙  '..player.color..' (Witch) has bewitched rank '..rank..' — '..CHAR_NAME[target]..'. When that rank is called, they gather only, then the Witch takes their turn.',{0.7,0.4,1.0})
        logTo(player.color,'WITCH: Your turn is now on hold — click End Turn. You will resume after rank '..rank..' gathers.')
        debugLog(player.color..' (Witch) used their ability.')

    elseif mode == 'rob' then
        if rank == 1 then
            logTo(player.color,'Cannot rob rank 1! Choose a different rank.')
            showRankPicker('THIEF: Rob which rank? (not rank 1, yourself, killed, or revealed)', 'rob')
            return
        end
        if not target then
            logTo(player.color,'No character at rank '..rank..'. Choose another.')
            showRankPicker('THIEF: Rob which rank? (not rank 1, yourself, killed, or revealed)', 'rob')
            return
        end
        if target == G.currentChar then
            logTo(player.color,'Cannot rob yourself! Choose a different rank.')
            showRankPicker('THIEF: Rob which rank? (not rank 1, yourself, killed, or revealed)', 'rob')
            return
        end
        if target == G.killedChar then
            logTo(player.color,'Cannot rob the killed character! Choose a different rank.')
            showRankPicker('THIEF: Rob which rank? (not rank 1, yourself, killed, or revealed)', 'rob')
            return
        end
        if target == G.bewitchedChar then
            logTo(player.color,'Cannot rob the bewitched character! Choose a different rank.')
            showRankPicker('THIEF: Rob which rank? (not rank 1, yourself, killed, or revealed)', 'rob')
            return
        end
        if G.faceUpDiscards and G.faceUpDiscards[target] then
            logTo(player.color,'That character was discarded face-up — they are not in play! Choose another.')
            showRankPicker('THIEF: Rob which rank? (not rank 1, yourself, killed, or revealed)', 'rob')
            return
        end
        G.robbedChar = target
        G.thiefColor = player.color
        G.abilityUsed = true
        logTo(player.color,'THIEF: Will rob rank '..rank..' ('..CHAR_NAME[target]..') when they are revealed.')
        debugLog(player.color..' (Thief) used their ability.')

    elseif mode == 'necropolis_sacrifice' then
        local pickList = G.necropolisPickList or {}
        local pending  = G.necropolisPendingBuild
        local color    = player.color
        hideTargetPanels()
        G.necropolisPickList    = nil
        G.necropolisPendingBuild = nil

        -- Slot after the last district is the "Pay normally" button
        local paySlot = math.min(#pickList, 7) + 1
        if rank == paySlot then
            -- Player chose to pay gold normally
            local cost  = pending and pending.cost  or 5
            local dtype = pending and pending.dtype or 'unique'
            local dname = pending and pending.dname or 'Necropolis'
            local result = onDistrictBuilt({
                color        = color,
                cost         = cost,
                districtType = dtype,
                districtName = dname,
            })
            if not result then
                local dropObj = pending and obj(pending.guid)
                if dropObj then dropObj.flip() end
            end
            return
        end

        local distName = pickList[rank]
        if not distName then logTo(color,'Invalid selection.'); return end

        local ddata = DISTRICT_DATA[distName] or {0,'unknown'}
        local dCost, dType = ddata[1], ddata[2]
        local prevNecropolisScore = G.cityScore[color] or 0

        -- Remove sacrificed district from city state
        removeDistrictFromCity(color, distName, dCost, dType)

        -- Move sacrificed card to bottom of district deck
        local pp = PLAYER_POS[color]
        if pp then
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName() == distName then
                        local op = o.getPosition()
                        if math.sqrt((op.x-pp.x)^2+(op.z-pp.z)^2) < 25 then
                            discardToBottom(o)
                        end
                    end
                end)
            end
        end

        -- Build Necropolis for free (cost=0, card already in city from the drop)
        G.necropolisMode = true
        local result = onDistrictBuilt({
            color        = color,
            cost         = 0,
            districtType = 'unique',
            districtName = 'Necropolis',
        })
        G.necropolisMode = false
        if not result then
            -- Build was rejected (shouldn't happen but flip the card back if so)
            local dropObj = pending and obj(pending.guid)
            if dropObj then dropObj.flip() end
        end
        logTo(color,'NECROPOLIS: Sacrificed '..distName..'. Necropolis placed for free! (+' ..(DISTRICT_DATA['Necropolis'] or {5})[1]..' pts)')
        printToAll('💀 '..color..' (Necropolis): sacrificed '..distName..' to build Necropolis!',{0.7,0.4,1.0})
        announceScoreChange(color, (G.cityScore[color] or 0) - prevNecropolisScore, 'Necropolis (sacrificed '..distName..')')

    elseif mode == 'framework_choice' then
        local pending = G.frameworkPendingBuild
        local color   = player.color
        hideTargetPanels()
        G.frameworkPendingBuild = nil
        if not pending or pending.color ~= color then
            logTo(color,'FRAMEWORK: Pending build lost.')
            return
        end

        local dropObj = pending.guid and obj(pending.guid)
        if rank == 1 then
            local frameworkCard = findDistrictCardInCity(color, 'Framework')
            local prevFrameworkScore = G.cityScore[color] or 0
            removeDistrictFromCity(color, 'Framework', 3, 'unique')
            if frameworkCard then discardToBottom(frameworkCard) end

            G.frameworkResume = true
            G.frameworkMode   = true
            local result = onDistrictBuilt({
                color        = color,
                cost         = 0,
                districtType = pending.dtype,
                districtName = pending.dname,
                droppedGuid  = pending.guid,
            })
            G.frameworkMode   = false
            G.frameworkResume = false

            if not result then
                if dropObj then dropObj.flip() end
                logTo(color,'FRAMEWORK: Free build failed.')
                return
            end

            announceScoreChange(color, (G.cityScore[color] or 0) - prevFrameworkScore, 'built '..pending.dname..' using Framework')
            logTo(color,'FRAMEWORK: Destroyed Framework to build '..pending.dname..' for free.')
            printToAll('🧱 '..color..' destroyed Framework to build '..pending.dname..' for free!',{0.8,0.6,1.0})
            return
        end

        G.frameworkResume = true
        local result = onDistrictBuilt({
            color        = color,
            cost         = pending.cost,
            districtType = pending.dtype,
            districtName = pending.dname,
            droppedGuid  = pending.guid,
        })
        G.frameworkResume = false
        if not result and dropObj then dropObj.flip() end
        return

    elseif mode == 'armory_target' then
        local aTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not aTarget then return end
        -- Check target city isn't completed (protection rule)
        if (G.citySize[aTarget] or 0) >= cityThreshold() then
            logTo(player.color,'Cannot target a completed city with Armory!')
            showPlayerPicker('ARMORY: Destroy a district from which player?','armory_target',false)
            return
        end
        G.armoryTarget = aTarget
        -- Show their districts as named buttons
        local districts = {}
        for name,_ in pairs(G.cityNames[aTarget] or {}) do
            if findDistrictCardInCity(aTarget, name) then
                table.insert(districts, name)
            end
        end
        table.sort(districts)
        if #districts == 0 then logTo(player.color,aTarget..' has no districts!'); return end
        G.armoryDistrictList = districts
        G.targeting = 'armory_district'
        UI.setValue('txtTargetPrompt','ARMORY: Destroy which district in '..aTarget.."'s city?")
        for i=1,9 do
            local bid = 'btnPick'..i
            if i <= #districts then
                local dname = districts[i]
                local ddata = DISTRICT_DATA[dname] or {0,'unknown'}
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text', dname..' ('..ddata[1]..'g)')
                UI.setAttribute(bid,'color','#FF9988')
                UI.setAttribute(bid,'colors','#661111|#AA2222|#330808|#661111')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')

    elseif mode == 'armory_district' then
        local aTarget   = G.armoryTarget
        local distList  = G.armoryDistrictList or {}
        local distName  = distList[rank]
        if not aTarget or not distName then logTo(player.color,'Invalid selection.'); return end
        G.armoryTarget = nil; G.armoryDistrictList = nil
        local ddata = DISTRICT_DATA[distName] or {0,'unknown'}
        local dCost, dType = ddata[1], ddata[2]
        local districtCard = findDistrictCardInCity(aTarget, distName)
        if not districtCard then
            logTo(player.color,'Could not find a built '..distName..' in '..aTarget.."'s city.")
            return
        end
        local color = player.color
        G.armoryUsed = true
        removeDistrictFromCity(color, 'Armory', 3, 'unique')
        local ap = PLAYER_POS[color]
        if ap then
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName() == 'Armory' then
                        local op = o.getPosition()
                        if math.sqrt((op.x-ap.x)^2+(op.z-ap.z)^2) < 20 then
                            discardToBottom(o)
                        end
                    end
                end)
            end
        end
        removeDistrictFromCity(aTarget, distName, dCost, dType)
        discardToBottom(districtCard)
        if refreshUniqueAbilityButton then refreshUniqueAbilityButton(color) end
        logTo(aTarget,'Armory destroyed your '..distName..'.')
        printToAll('💥 Armory ('..player.color..') destroyed '..aTarget.."'s "..distName..'!',{1,0.5,0.3})
        updateGoldUI()

    elseif mode == 'blackmail_real' then
        if rank == 1 then logTo(player.color,'Cannot threaten rank 1!'); showRankPicker('🖤 BLACKMAIL — REAL THREAT: Choose a different rank.','blackmail_real'); return end
        local realTarget = G.gameCast[rank]
        if not realTarget then logTo(player.color,'No character at rank '..rank..'.'); return end
        if realTarget == G.currentChar then logTo(player.color,'Cannot threaten yourself!'); showRankPicker('🖤 BLACKMAIL — REAL THREAT: Choose a different rank.','blackmail_real'); return end
        if realTarget == G.killedChar then logTo(player.color,'Cannot threaten the killed character!'); showRankPicker('🖤 BLACKMAIL — REAL THREAT: Choose a different rank.','blackmail_real'); return end
        if realTarget == G.bewitchedChar then logTo(player.color,'Cannot threaten the bewitched character!'); showRankPicker('🖤 BLACKMAIL — REAL THREAT: Choose a different rank.','blackmail_real'); return end
        G.blackmailReal = realTarget
        G.blackmailRealRank = rank
        showRankPicker('🖤 BLACKMAIL — STEP 2 of 2: Choose your FAKE bluff rank (decoy — they will NOT have to pay).', 'blackmail_fake')

    elseif mode == 'blackmail_fake' then
        if rank == 1 then logTo(player.color,'Cannot use rank 1!'); showRankPicker('🖤 BLACKMAIL — FAKE THREAT: Choose a different rank.','blackmail_fake'); return end
        local fakeTarget = G.gameCast[rank]
        if not fakeTarget then logTo(player.color,'No character at rank '..rank..'.'); return end
        if fakeTarget == G.blackmailReal then logTo(player.color,'Must be a different rank than the real threat!'); showRankPicker('🖤 BLACKMAIL — FAKE THREAT: Choose a different rank.','blackmail_fake'); return end
        if fakeTarget == G.currentChar then logTo(player.color,'Cannot threaten yourself!'); showRankPicker('🖤 BLACKMAIL — FAKE THREAT: Choose a different rank.','blackmail_fake'); return end
        if fakeTarget == G.killedChar then logTo(player.color,'Cannot threaten the killed character!'); showRankPicker('🖤 BLACKMAIL — FAKE THREAT: Choose a different rank.','blackmail_fake'); return end
        if fakeTarget == G.bewitchedChar then logTo(player.color,'Cannot threaten the bewitched character!'); showRankPicker('🖤 BLACKMAIL — FAKE THREAT: Choose a different rank.','blackmail_fake'); return end
        -- Register both threats (guard against real target being nil if it was rejected earlier)
        if not G.blackmailReal then
            logTo(player.color, 'Blackmail cancelled — real threat was not confirmed (target may have been killed or bewitched).')
            return
        end
        G.blackmailTargets[G.blackmailReal] = true
        G.blackmailTargets[fakeTarget]       = true

        -- Collect target positions (next to each character token)
        local function threatPos(charGuid)
            local tg  = charGuid and CHAR_TOKEN[charGuid]
            local tok = tg and obj(tg)
            if tok then
                local p = tok.getPosition()
                return {x=p.x+1.5, y=p.y+0.3, z=p.z}
            end
            local tp = MARKER_POS.threat or {x=16, y=3.0, z=-8}
            return {x=tp.x, y=tp.y, z=tp.z}
        end

        local realPos = threatPos(G.blackmailReal)
        local fakePos = threatPos(fakeTarget)

        -- Fisher-Yates shuffle: randomly swap which physical token goes to which position
        local threatObjs = {obj(GUID.threat1), obj(GUID.threat2)}
        local positions  = {realPos, fakePos}
        if math.random(2) == 1 then
            positions[1], positions[2] = positions[2], positions[1]
        end
        -- Track which physical token ends up on the real target so we can flip it on reveal
        -- After potential swap: threatObjs[1] goes to positions[1], threatObjs[2] to positions[2]
        -- We need to know: does threat1 land on realPos or fakePos?
        -- positions[1] is either realPos or fakePos depending on the swap.
        -- Re-derive: if we swapped, threat1→fakePos and threat2→realPos, so realToken=threat2
        -- If no swap: threat1→realPos, realToken=threat1
        -- Simpler: compare position tables
        local function samePos(a, b) return math.abs(a.x-b.x)<0.1 and math.abs(a.z-b.z)<0.1 end
        G.blackmailRealTokenGuid = samePos(positions[1], realPos) and GUID.threat1 or GUID.threat2

        -- Flip both face-down and place at shuffled positions simultaneously
        for i, tobj in ipairs(threatObjs) do
            if tobj then
                local dest  = positions[i]
                local delay = (i-1) * 0.15
                local captured = tobj
                local capDest  = dest
                Wait.time(function()
                    liftThenPlace(captured, capDest)
                    -- Apply rotation AFTER the token has finished landing (~0.7s)
                    Wait.time(function()
                        pcall(function() captured.setRotation({0, 0, 180}) end)
                    end, 0.75)
                end, delay)
            end
        end

        local realName = CHAR_NAME[G.blackmailReal] or 'rank '..G.blackmailRealRank
        local fakeName = CHAR_NAME[fakeTarget]      or 'rank '..rank
        logTo(player.color,'BLACKMAILER: Both threat tokens shuffled face-down and placed. Only you know which is real ('..realName..'). Threatened characters must pay half gold or refuse when revealed.')
        printToAll('🖤  Blackmailer ('..player.color..') has placed 2 threat tokens face-down on character ranks.',{0.7,0.4,0.9})
        -- NOTE: real/fake targets deliberately NOT logged publicly — that would spoil the bluff
        G.blackmailRealChar = G.blackmailReal   -- keep for reveal announcement
        G.abilityUsed = true
        G.blackmailReal = nil; G.blackmailRealRank = nil

    elseif mode == 'magistrate_warrant' then
        -- Step 1: choose the rank that gets the REAL (signed) warrant
        if rank == 1 then
            logTo(player.color,'Cannot warrant rank 1!')
            showRankPicker('MAGISTRATE: Place REAL warrant on which rank?','magistrate_warrant')
            return
        end
        local target = G.gameCast[rank]
        if not target then
            logTo(player.color,'No character at rank '..rank..' — cannot place the real warrant on an empty slot. Choose an occupied rank.')
            showRankPicker('MAGISTRATE: Place REAL warrant on which rank?','magistrate_warrant')
            return
        end
        if target == G.currentChar then
            logTo(player.color,'Cannot warrant yourself!')
            showRankPicker('MAGISTRATE: Place REAL warrant on which rank?','magistrate_warrant')
            return
        end
        G.magistrateColor   = player.color
        G.warrantedChar     = target
        G.warrantedRank     = rank
        G.warrantBuilds     = {}
        G.warrantBlankRanks = {}

        -- Don't place anything yet — wait until all 3 targets are chosen, then place simultaneously
        logTo(player.color, 'MAGISTRATE: Rank '..rank..' marked as real target. Now choose where to place blank warrant #1.')
        showRankPicker('MAGISTRATE: Place BLANK warrant #1 on which rank? (any rank except '..rank..')', 'magistrate_blank1')

    elseif mode == 'magistrate_blank1' then
        -- Step 2: choose first blank warrant placement
        if rank == 1 then
            logTo(player.color,'Cannot place a warrant on rank 1!')
            showRankPicker('MAGISTRATE: Place BLANK warrant #1 on which rank?', 'magistrate_blank1')
            return
        end
        if rank == G.warrantedRank then
            logTo(player.color,'Rank '..rank..' already has the real warrant! Choose a different rank.')
            showRankPicker('MAGISTRATE: Place BLANK warrant #1 on which rank?', 'magistrate_blank1')
            return
        end
        if not G.gameCast[rank] then
            logTo(player.color,'No character at rank '..rank..' — warrants must be placed on character cards.')
            showRankPicker('MAGISTRATE: Place BLANK warrant #1 on which rank?', 'magistrate_blank1')
            return
        end
        G.warrantBlankRanks = G.warrantBlankRanks or {}
        G.warrantBlankRanks[1] = rank
        logTo(player.color, 'MAGISTRATE: Blank warrant #1 on rank '..rank..'. Now choose rank for blank warrant #2.')
        showRankPicker('MAGISTRATE: Place BLANK warrant #2 on which rank? (not ranks '..G.warrantedRank..' or '..rank..')', 'magistrate_blank2')

    elseif mode == 'magistrate_blank2' then
        -- Step 3: choose second blank, then place ALL 3 simultaneously face-down in random order
        local usedRanks = {G.warrantedRank, G.warrantBlankRanks and G.warrantBlankRanks[1]}
        if rank == 1 then
            logTo(player.color,'Cannot place a warrant on rank 1!')
            showRankPicker('MAGISTRATE: Place BLANK warrant #2 on which rank?', 'magistrate_blank2')
            return
        end
        for _, ur in ipairs(usedRanks) do
            if rank == ur then
                logTo(player.color,'Rank '..rank..' already has a warrant! Choose a different rank.')
                showRankPicker('MAGISTRATE: Place BLANK warrant #2 on which rank?', 'magistrate_blank2')
                return
            end
        end
        if not G.gameCast[rank] then
            logTo(player.color,'No character at rank '..rank..' — warrants must be placed on character cards.')
            showRankPicker('MAGISTRATE: Place BLANK warrant #2 on which rank?', 'magistrate_blank2')
            return
        end
        G.warrantBlankRanks[2] = rank

        -- ── Collect the 3 target positions ─────────────────────────────
        local function tokenPos(charRank)
            local cg  = G.gameCast[charRank]
            local tg  = cg and CHAR_TOKEN[cg]
            local tok = tg and obj(tg)
            if tok then
                local p = tok.getPosition()
                return {x=p.x+1.2, y=p.y, z=p.z}
            end
            -- Fallback for unoccupied slot
            local wp = MARKER_POS.warrant or {x=12, y=3.0, z=-8}
            return {x=wp.x + charRank*1.5, y=wp.y, z=wp.z}
        end

        -- positions[i] is where the warrant for warrantAssign[i] rank should land
        local positions = {
            tokenPos(G.warrantedRank),
            tokenPos(G.warrantBlankRanks[1]),
            tokenPos(G.warrantBlankRanks[2]),
        }

        -- ── Shuffle which physical warrant object goes to which position ─
        -- warrant1 = signed, warrant2/3 = blanks; we randomise token↔position mapping
        local warrantObjs = {obj(GUID.warrant1), obj(GUID.warrant2), obj(GUID.warrant3)}

        -- Fisher-Yates shuffle of position indices
        local perm = {1, 2, 3}
        for i = 3, 2, -1 do
            local j = math.random(i)
            perm[i], perm[j] = perm[j], perm[i]
        end

        -- Flip ALL three tokens face-down, then place at shuffled positions
        for i, wo in ipairs(warrantObjs) do
            if wo then
                local dest  = positions[perm[i]]
                local delay = (i-1) * 0.15
                local captured_wo   = wo
                local captured_dest = dest
                Wait.time(function()
                    liftThenPlace(captured_wo, captured_dest)
                    -- Apply rotation AFTER the token has finished landing (~0.7s)
                    Wait.time(function()
                        pcall(function() captured_wo.setRotation({0, 0, 180}) end)
                    end, 0.75)
                end, delay)
            end
        end

        G.warrantBlankRanks = nil
        G.abilityUsed = true
        logTo(player.color, 'MAGISTRATE: All 3 warrants shuffled face-down and placed. Only you know which rank bears the signed warrant (rank '..G.warrantedRank..').')
        printToAll('📜  Magistrate ('..player.color..') has placed 3 warrant tokens face-down on character ranks.',{0.9,0.8,0.5})
        -- NOTE: signed warrant rank deliberately NOT logged publicly — that would spoil the bluff

    elseif mode == 'magistrate_confiscate' then
        if rank == 1 then
            magistrateResolveConfiscation(true)
        else
            magistrateResolveConfiscation(false)
        end
        return

    elseif mode == 'wizard_target' then
        local wTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not wTarget then logTo(player.color,'Invalid selection.'); return end
        -- Move only DISTRICT cards from the target player's hand to the wizard's area.
        -- Character cards (active char guids, or any card whose name is a character name)
        -- are skipped entirely so they stay in the target's hand.
        local hand = Player[wTarget] and Player[wTarget].getHandObjects() or {}
        local distHand = {}
        for _, c in ipairs(hand) do
            pcall(function()
                local cname = (c.getName() or ''):match('^%s*(.-)%s*$')
                -- Keep only if it's a known district card
                if DISTRICT_DATA[cname] then
                    table.insert(distHand, c)
                end
            end)
        end
        if #distHand == 0 then
            logTo(player.color, 'WIZARD: '..wTarget..' has no district cards in hand.')
            return
        end
        G.abilityUsed = true
        G.wizardFreeBuilds = 1
        local myPos = PLAYER_POS[player.color]
        G.wizardBorrowedFrom = wTarget
        G.wizardBorrower = player.color
        G.wizardBorrowedGuids = {}
        -- Spread cards toward the center of the table so they don't land on city
        -- areas or inside hand zones.  Use 55% of the player's seat position (toward origin).
        local isSideW  = myPos and math.abs(myPos.x) > 40
        local peekCX   = myPos and myPos.x * 0.55 or 0
        local peekCZ   = myPos and myPos.z * 0.55 or 0
        local n        = #distHand
        for i, c in ipairs(distHand) do
            table.insert(G.wizardBorrowedGuids, c.getGUID())
            if myPos then
                local offset = (i-1)*CARD_SPREAD_GAP - (n-1)*CARD_SPREAD_GAP*0.5
                local dest = isSideW
                    and {x=peekCX, y=myPos.y+1, z=peekCZ+offset}
                    or  {x=peekCX+offset, y=myPos.y+1, z=peekCZ}
                pcall(function()
                    local p = Player[wTarget]
                    if p and p.seated then p.removeHandObject(c) end
                end)
                local idx = i
                Wait.time(function()
                    pcall(function()
                        c.setPosition(dest)
                        c.setRotation({0, 0, 180})  -- face-down: only wizard peeks privately
                    end)
                end, (idx-1)*0.12)
            end
        end
        G.wizardPeeking = true
        UI.setAttribute('btnAbility2','text','✅  Done — return rest to '..wTarget)
        btn('btnAbility2', true)
        if HUD.syncTargetingHud then HUD.syncTargetingHud() end
        logTo(player.color, 'WIZARD: '..n..' card(s) from '..wTarget..' placed face-down near the table center. '..
            'Peek at them privately, drag ONE chosen card into your HAND, then press Done — you may keep only 1; '..
            'any others are returned to '..wTarget..'. '..
            'After Done you may build the chosen card for free (does not count toward build limit).')
        logTo(wTarget, 'Wizard ('..player.color..') took your district cards to look at them. They will be returned shortly.')

    elseif mode == 'spy_target' then
        -- Player index from rank buttons
        local spyTargetPlayer = G.targetPlayerList and G.targetPlayerList[rank]
        if not spyTargetPlayer then logTo(player.color,'Invalid selection.'); return end
        G.spyData = { color=player.color, target=spyTargetPlayer }
        showTypePicker('SPY: Which district type to spy on?', 'spy_rank')

    elseif mode == 'spy_rank' then
        -- Button index (1-5) maps to district type via DTYPE_LABELS
        local types = {[1]='noble',[2]='religious',[3]='trade',[4]='military',[5]='unique'}
        local dtype = types[rank]
        if not dtype then
            showTypePicker('SPY: Which district type to spy on?', 'spy_rank')
            return
        end
        local spyTarget = G.spyData and G.spyData.target
        if not spyTarget then logTo(player.color,'Spy target lost.'); return end
        hideTargetPanels()
        -- Auto-count matching district cards in target's hand using DISTRICT_DATA
        local hand = Player[spyTarget] and Player[spyTarget].getHandObjects() or {}
        local count = 0
        for _, hcard in ipairs(hand) do
            local hn = (hcard.getName() or ''):match('^%s*(.-)%s*$')
            local dd = DISTRICT_DATA[hn]
            if dd and dd[2] == dtype then count = count + 1 end
        end
        -- Execute spy effect immediately
        local goldTake = math.min(count, G.gold[spyTarget] or 0)
        if goldTake > 0 then takeGold(spyTarget, goldTake); giveGold(player.color, goldTake) end
        local deck = findDistrictDeck()
        if deck and count > 0 then deck.deal(count, player.color) end
        G.abilityUsed = true
        logTo(player.color, 'SPY: '..spyTarget.." had "..#hand.." cards; "..count.." matched "..dtype..". Took "..goldTake.."g and drew "..count.." card(s).")
        logTo(spyTarget, 'Spy ('..player.color..') found '..count..' '..dtype..' card(s) in your hand. Took '..goldTake..'g and drew '..count..' card(s).')

        -- Spread the target's hand face-up near the Spy so they can examine it.
        -- First teleport each card just outside the hand zone, then smooth-move
        -- to the final spread position so the animation looks natural.
        local spyPos = PLAYER_POS[player.color]
        local isSide = spyPos and math.abs(spyPos.x) > 40
        -- Use the same anchor as character-selection: halfway between seat and table centre
        local selX   = spyPos and spyPos.x * 0.50 or 0
        local selZ   = spyPos and spyPos.z * 0.50 or 0
        local revealed = {}
        for i, hcard in ipairs(hand) do
            local guid = hcard.getGUID()
            table.insert(revealed, guid)
            local ci = i
            local n  = #hand
            Wait.time(function()
                local c = getObjectFromGUID(guid)
                if c and spyPos then pcall(function()
                    -- Face-down so only the Spy can read them by physically picking them up
                    local rot = {0, isSide and ((spyPos.x > 0) and 270 or 90) or (spyPos.z < 0 and 180 or 0), 180}
                    c.setRotation(rot)
                    -- Step 1: instant teleport to character-selection area (clears hand zone)
                    c.setPosition({ x=selX, y=spyPos.y + 3, z=selZ })
                    -- Step 2: smooth-move to centered spread, same layout as character selection
                    local offset = (ci - (n+1)*0.5) * CARD_SPREAD_GAP
                    local dest
                    if isSide then
                        dest = { x=selX, y=spyPos.y + 0.5, z=selZ + offset }
                    else
                        dest = { x=selX + offset, y=spyPos.y + 0.5, z=selZ }
                    end
                    Wait.time(function()
                        pcall(function() c.setPositionSmooth(dest, false, false) end)
                    end, 0.05)
                end) end
            end, (i-1)*0.15)
        end
        G.spyRevealedCards = revealed
        G.spyRevealTarget  = spyTarget
        G.spyData = nil
        if #hand > 0 then
            logTo(player.color, "SPY: "..spyTarget.."'s "..#hand.." card(s) are spread near you. Cards return to them when you End Turn.")
        end

    elseif mode == 'emperor_target' then
        -- rank buttons repurposed as player index
        local empTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not empTarget then logTo(player.color,'Invalid selection.'); return end
        if empTarget == player.color or empTarget == (G.players and G.players[G.crownIndex]) then
            logTo(player.color, 'EMPEROR: Give the crown to a different player, not yourself and not the current holder.')
            showPlayerPicker('EMPEROR: Give crown to which player?', 'emperor_target', true, G.players[G.crownIndex])
            return
        end
        G.emperorTarget = empTarget
        -- Show two clearly named buttons instead of rank numbers
        G.targeting = 'emperor_resource'
        UI.setValue('txtTargetPrompt', 'EMPEROR: Take from '..empTarget..'?')
        for i = 1, 9 do
            local bid = 'btnPick'..i
            if i == 1 then
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text','💰  Take 1 Gold')
                UI.setAttribute(bid,'color','#FFD700')
                UI.setAttribute(bid,'colors','#664400|#AA8800|#332200|#664400')
            elseif i == 2 then
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text','🃏  Take 1 Card')
                UI.setAttribute(bid,'color','#88CCFF')
                UI.setAttribute(bid,'colors','#002266|#1144BB|#001144|#002266')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')
        btn('btnAbility',false); btn('btnAbility2',false)

    elseif mode == 'emperor_resource' then
        local empTarget = G.emperorTarget
        if not empTarget then return end
        G.emperorTarget = nil
        G.abilityUsed = true
        local income = countDistrictType(player.color,'noble')
        if income > 0 then giveGold(player.color, income) end
        logTo(player.color, 'EMPEROR: Gained '..income..'g from noble districts.')
        for i,c in ipairs(G.players) do
            if c == empTarget then G.crownIndex = i; break end
        end
        G.crownMovedThisRound = true
        moveCrown(empTarget); setCrownUI()
        if rank == 1 then
            local taken = math.min(1, G.gold[empTarget] or 0)
            takeGold(empTarget, taken); giveGold(player.color, taken)
            logTo(player.color,'EMPEROR: Crown to '..empTarget..'. Took '..taken..'g.')
        else
            local hand = Player[empTarget] and Player[empTarget].getHandObjects() or {}
            local distCards = {}
            for _, hc in ipairs(hand) do
                pcall(function()
                    local n = (hc.getName() or ''):match('^%s*(.-)%s*$')
                    if DISTRICT_DATA[n] then table.insert(distCards, hc) end
                end)
            end
            if #distCards > 0 then
                local card   = distCards[math.random(#distCards)]
                local srcPos = PLAYER_POS[empTarget]
                local hp     = HAND_POS[player.color]
                if card and srcPos then
                    -- Eject from source hand zone
                    pcall(function()
                        local p = Player[empTarget]
                        if p and p.seated then p.removeHandObject(card) end
                    end)
                    -- Teleport above source seat to clear the hand zone
                    pcall(function() card.setPosition({x=srcPos.x, y=srcPos.y+4, z=srcPos.z}) end)
                    -- Fly into the Emperor's hand zone
                    Wait.time(function()
                        pcall(function()
                            if hp then
                                card.setPosition(hp)
                            end
                        end)
                    end, 0.15)
                end
            end
            logTo(player.color,'EMPEROR: Crown to '..empTarget..'. Took a random card.')
        end
        printToAll(player.color..' (Emperor) gives the crown to '..empTarget..'!',{1,0.9,0.4})

    elseif mode == 'warlord_target' then
        local wTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not wTarget then logTo(player.color,'Invalid selection.'); return end
        if wTarget == G.bishopColor then
            logTo(player.color,'Cannot target the Bishop\'s districts! Choose a different player.')
            showPlayerPicker('WARLORD: Destroy a district of which player?', 'warlord_target', false)
            return
        end
        if BOT.rank8CityComplete(wTarget) then
            logTo(player.color, wTarget.."'s city is complete — Warlord cannot destroy a district there!")
            showPlayerPicker('WARLORD: Destroy a district of which player?', 'warlord_target', false)
            return
        end
        G.destroyTarget = wTarget
        -- Show target's city as named district buttons. Keep is immune; other districts stay legal.
        local districts = {}
        for name,_ in pairs(G.cityNames[wTarget] or {}) do
            if name ~= 'Keep' and findDistrictCardInCity(wTarget, name) then
                table.insert(districts, name)
            end
        end
        table.sort(districts)
        if #districts == 0 then
            logTo(player.color, wTarget..' has no districts to destroy!')
            G.destroyTarget = nil; return
        end
        G.warlordDistrictList = districts
        G.targeting = 'warlord_district'
        setTargetPlayerPanelLayout('district', #districts)
        UI.setValue('txtTargetPrompt','WARLORD: Choose a district in '..wTarget.."'s city.")
        for i=1,9 do
            local bid = 'btnPick'..i
            if i <= #districts then
                local dname = districts[i]
                local destroyCost = BOT.rank8WarlordPay(wTarget, dname)
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text', formatDistrictChoiceLabel(dname, 'Pay '..destroyCost..'g'))
                UI.setAttribute(bid,'color','#FF6644')
                UI.setAttribute(bid,'colors','#661100|#AA2200|#330800|#661100')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')

    elseif mode == 'warlord_district' then
        local wTarget   = G.destroyTarget
        local distList  = G.warlordDistrictList or {}
        local distName  = distList[rank]
        if not wTarget or not distName then logTo(player.color,'Invalid selection.'); return end
        G.destroyTarget = nil; G.warlordDistrictList = nil
        if distName == 'Keep' then
            logTo(player.color,'WARLORD: The Keep cannot be destroyed by rank 8.')
            return
        end
        if BOT.rank8CityComplete(wTarget) then
            logTo(player.color, wTarget.."'s city is complete — Warlord cannot destroy a district there!")
            return
        end
        local ddata = DISTRICT_DATA[distName] or {0,'unknown'}
        local dCost = ddata[1]
        local pay = BOT.rank8WarlordPay(wTarget, distName)
        local districtCard = findDistrictCardInCity(wTarget, distName)
        if not districtCard then
            logTo(player.color,'Could not find a built '..distName..' in '..wTarget.."'s city.")
            return
        end
        if (G.gold[player.color] or 0) < pay then
            logTo(player.color,'Not enough gold to destroy '..distName..' (need '..pay..'g, have '..(G.gold[player.color] or 0)..'g).')
            return
        end
        if pay > 0 then takeGold(player.color, pay) end
        G.abilityUsed = true
        local dType = ddata[2] or 'unknown'
        local prevWarlordVictimScore = G.cityScore[wTarget] or 0
        removeDistrictFromCity(wTarget, distName, dCost, dType)
        discardToBottom(districtCard)
        hideTargetPanels()
        logTo(player.color,'WARLORD: Paid '..pay..'g. Destroyed '..distName..' in '..wTarget.."'s city.")
        if wTarget ~= player.color then
            logTo(wTarget,'Warlord ('..player.color..') destroyed your '..distName..'.')
        end
        printToAll('⚔  Warlord ('..player.color..') destroys '..distName..' in '..wTarget.."'s city!",{1,0.5,0.3})
        announceScoreChange(wTarget, (G.cityScore[wTarget] or 0) - prevWarlordVictimScore, 'Warlord destroyed '..distName)

    elseif mode == 'marshal_target' then
        local mTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not mTarget then return end
        if mTarget == G.bishopColor then
            logTo(player.color,'Cannot target the Bishop\'s districts! Choose a different player.')
            showMarshalPicker(player)
            return
        end
        -- Cannot seize from a completed city
        if (G.citySize[mTarget] or 0) >= cityThreshold() then
            logTo(player.color, mTarget..'\'s city is complete — Marshal cannot seize from a completed city!')
            showMarshalPicker(player)
            return
        end
        -- Build list of target's districts with building cost ≤ 3, excluding Keep
        -- and districts identical to ones already in the Marshal's own city.
        -- Beautify raises building cost; Great Wall is a payment surcharge only.
        local myCity    = G.cityNames[player.color] or {}
        local eligible  = {}
        for name,_ in pairs(G.cityNames[mTarget] or {}) do
            local dd = DISTRICT_DATA[name]
            if dd and BOT.rank8BuildingCost(mTarget, name) <= 3 then
                -- Keep: rank 8 cannot use its ability on the Keep
                if name == 'Keep' then goto continue end
                -- Cannot seize a district identical to one already in Marshal's city
                if myCity[name] then goto continue end
                table.insert(eligible, name)
            end
            ::continue::
        end
        table.sort(eligible)
        if #eligible == 0 then
            logTo(player.color, mTarget..' has no districts costing 3 or less that you can seize! Choose a different player.')
            showMarshalPicker(player)
            return
        end
        G.seizeTarget = mTarget
        G.marshalDistrictList = eligible
        G.targeting = 'marshal_district'
        setTargetPlayerPanelLayout('district', #eligible)
        UI.setValue('txtTargetPrompt', 'MARSHAL: Choose a district to seize from '..mTarget.."'s city.")
        for i=1,9 do
            local bid = 'btnPick'..i
            if i <= #eligible then
                local dname = eligible[i]
                local dcost = BOT.rank8MarshalPay(mTarget, dname)
                local canAfford = (G.gold[player.color] or 0) >= dcost
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text', formatDistrictChoiceLabel(dname, 'Pay '..dcost..'g'..(canAfford and '' or ' x')))
                UI.setAttribute(bid,'color', canAfford and 'white' or '#888888')
                UI.setAttribute(bid,'colors', canAfford and '#1A5E20|#27AE60|#0D3B13|#1A5E20'
                                                          or '#444444|#666666|#222222|#444444')
                if not canAfford then
                    UI.setAttribute(bid,'active','false')
                end
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')

    elseif mode == 'marshal_district' then
        local mTarget   = G.seizeTarget
        local distList  = G.marshalDistrictList or {}
        local distName  = distList[rank]
        if not mTarget or not distName then logTo(player.color,'Invalid selection.'); return end
        G.seizeTarget = nil; G.marshalDistrictList = nil
        local ddata    = DISTRICT_DATA[distName] or {0,'unknown'}
        local baseCost = ddata[1]
        local building = BOT.rank8BuildingCost(mTarget, distName)
        local cost     = BOT.rank8MarshalPay(mTarget, distName)
        if distName == 'Keep' then
            logTo(player.color, 'MARSHAL: Rank 8 cannot seize the Keep!')
            return
        end
        if building > 3 then
            logTo(player.color, distName..' costs more than 3 — Marshal cannot seize it!')
            return
        end
        if (G.gold[player.color] or 0) < cost then
            logTo(player.color, 'Not enough gold to seize '..distName..' (need '..cost..'g, have '..(G.gold[player.color] or 0)..'g).')
            return
        end
        -- Pay the district's building cost (plus Great Wall) to the target player
        if cost > 0 then takeGold(player.color, cost); giveGold(mTarget, cost) end
        G.seizeUsed = true
        -- Museum cards stay with the Museum; transfer before removal so they are not discarded.
        if distName == 'Museum' then transferMuseumCards(mTarget, player.color) end
        -- Remove district from source city, add to Marshal's city. Score uses printed cost.
        local dType = ddata[2] or 'unknown'
        local prevMarshalVictimScore = G.cityScore[mTarget] or 0
        local beautifyCoinGuid = removeDistrictFromCity(mTarget, distName, baseCost, dType, true)
        addCityCompletion(player.color, distName)
        G.cityScore[player.color] = (G.cityScore[player.color] or 0)+baseCost
        cityAddDistrictName(player.color, distName)
        G.buildTypes[player.color] = G.buildTypes[player.color] or {}
        G.buildTypes[player.color][dType] = (G.buildTypes[player.color][dType] or 0)+1
        G.cityTypes[player.color] = G.cityTypes[player.color] or {}
        G.cityTypes[player.color][dType] = true
        G.cityCosts[player.color] = G.cityCosts[player.color] or {}
        table.insert(G.cityCosts[player.color], baseCost)
        if dType=='unique' and G.uniqueBuilt then
            G.uniqueBuilt[player.color] = G.uniqueBuilt[player.color] or {}
            G.uniqueBuilt[player.color][distName] = true
        end
        if beautifyCoinGuid then
            G.cityScore[player.color] = (G.cityScore[player.color] or 0) + 1
            bumpBeautifiedCityCost(player.color, distName)
            transferBeautifyCoin(beautifyCoinGuid, player.color, distName)
        end
        -- Move the seized district into its exact city slot so it cannot stack on
        -- top of an existing built district by accident.
        local seizedCard = findDistrictCardInCity(mTarget, distName)
        if seizedCard then moveDistrictCardToCity(player.color, distName, seizedCard) end
        hideTargetPanels()
        logTo(player.color,'MARSHAL: Paid '..cost..'g. '..distName..' seized from '..mTarget..' and added to your city.')
        logTo(mTarget,'Marshal ('..player.color..') seized your '..distName..' (cost '..cost..'g). You received '..cost..'g.')
        printToAll('🏇  Marshal ('..player.color..') seizes '..distName..' from '..mTarget..'!',{0.4,0.9,0.5})
        announceScoreChange(mTarget, (G.cityScore[mTarget] or 0) - prevMarshalVictimScore, 'Marshal seized '..distName)
        announceScoreChange(player.color, baseCost + (beautifyCoinGuid and 1 or 0), 'seized '..distName..' from '..mTarget)
        checkCityCompletion(player.color)

    elseif mode == 'diplomat_target' then
        local dTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not dTarget then return end
        if dTarget == G.bishopColor then
            logTo(player.color,"Cannot target the Bishop's districts! Choose a different player.")
            showPlayerPicker('DIPLOMAT: Swap a district with which player?','diplomat_target',true)
            return
        end
        if BOT.rank8CityComplete(dTarget) then
            logTo(player.color, dTarget.."'s city is complete — Diplomat cannot exchange for a district there!")
            showPlayerPicker('DIPLOMAT: Swap a district with which player?','diplomat_target',true)
            return
        end
        G.diplomatTarget = dTarget
        -- Show the Diplomat's own city as named buttons. Keep cannot be given away.
        -- Diplomat may swap from a completed city.
        local myDistricts = {}
        local theirCity = G.cityNames[dTarget] or {}
        for name,_ in pairs(G.cityNames[player.color] or {}) do
            if name ~= 'Keep' and not theirCity[name] then
                table.insert(myDistricts, name)
            end
        end
        table.sort(myDistricts)
        if #myDistricts == 0 then
            logTo(player.color,'You have no districts you can give away (Keep is immune, and you cannot create a duplicate in their city)!'); return
        end
        G.diplomatMyList = myDistricts
        G.targeting = 'diplomat_mydistrict'
        setTargetPlayerPanelLayout('district', #myDistricts)
        UI.setValue('txtTargetPrompt','DIPLOMAT: Which of YOUR districts to give away?')
        for i=1,9 do
            local bid = 'btnPick'..i
            if i <= #myDistricts then
                local dname = myDistricts[i]
                local shown = BOT.rank8BuildingCost(player.color, dname)
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text', formatDistrictChoiceLabel(dname, shown..'g'))
                UI.setAttribute(bid,'color','#DDDDDD')
                UI.setAttribute(bid,'colors','#333355|#5566AA|#222233|#333355')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')

    elseif mode == 'diplomat_mydistrict' then
        local myList = G.diplomatMyList or {}
        local myDistrict = myList[rank]
        if not myDistrict then
            logTo(player.color,'Invalid selection — pick a district from the list.')
            return
        end
        G.diplomatMyDistrict = myDistrict
        -- Show the target's city as named buttons. Keep is immune; no duplicates.
        local dTarget = G.diplomatTarget
        local myCity = G.cityNames[player.color] or {}
        local theirDistricts = {}
        for name,_ in pairs(G.cityNames[dTarget] or {}) do
            if name ~= 'Keep' and not myCity[name] then
                table.insert(theirDistricts, name)
            end
        end
        table.sort(theirDistricts)
        if #theirDistricts == 0 then
            logTo(player.color,dTarget..' has no districts you can take (Keep is immune, and you cannot take a duplicate)!'); return
        end
        G.diplomatTheirList = theirDistricts
        G.targeting = 'diplomat_theirdistrict'
        setTargetPlayerPanelLayout('district', #theirDistricts)
        UI.setValue('txtTargetPrompt','DIPLOMAT: Which of '..dTarget.."'s districts to take?")
        for i=1,9 do
            local bid = 'btnPick'..i
            if i <= #theirDistricts then
                local dname = theirDistricts[i]
                local shown = BOT.rank8BuildingCost(dTarget, dname) + BOT.rank8GreatWallExtra(dTarget, dname)
                local pay = BOT.rank8DiplomatPay(player.color, myDistrict, dTarget, dname)
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text', formatDistrictChoiceLabel(dname, shown..'g / pay '..pay..'g'))
                UI.setAttribute(bid,'color','#DDDDDD')
                UI.setAttribute(bid,'colors','#553333|#AA5566|#332222|#553333')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')

    elseif mode == 'diplomat_theirdistrict' then
        local dTarget       = G.diplomatTarget
        local myDistrict    = G.diplomatMyDistrict
        local theirList     = G.diplomatTheirList or {}
        local theirDistrict = theirList[rank]
        if not dTarget or not myDistrict or not theirDistrict then
            logTo(player.color,'Diplomat swap data lost — please restart ability.'); return
        end
        G.diplomatTarget=nil; G.diplomatMyDistrict=nil
        G.diplomatMyList=nil; G.diplomatTheirList=nil

        local myData    = DISTRICT_DATA[myDistrict]    or {0,'unknown'}
        local theirData = DISTRICT_DATA[theirDistrict] or {0,'unknown'}
        local myCost    = myData[1];    local myType    = myData[2]
        local theirCost = theirData[1]; local theirType = theirData[2]
        if BOT.rank8CityComplete(dTarget) then
            logTo(player.color, dTarget.."'s city is complete — Diplomat cannot exchange for a district there!")
            return
        end
        if myDistrict == 'Keep' or theirDistrict == 'Keep' then
            logTo(player.color,'DIPLOMAT: Rank 8 cannot use its ability on the Keep.')
            return
        end
        if (G.cityNames[player.color] or {})[theirDistrict] then
            logTo(player.color,'DIPLOMAT: You already have '..theirDistrict..' — cannot take a duplicate.')
            return
        end
        if (G.cityNames[dTarget] or {})[myDistrict] then
            logTo(player.color,'DIPLOMAT: '..dTarget..' already has '..myDistrict..' — cannot give a duplicate.')
            return
        end
        local myShown    = BOT.rank8BuildingCost(player.color, myDistrict)
        local theirShown = BOT.rank8BuildingCost(dTarget, theirDistrict) + BOT.rank8GreatWallExtra(dTarget, theirDistrict)
        local diff = BOT.rank8DiplomatPay(player.color, myDistrict, dTarget, theirDistrict)

        if (G.gold[player.color] or 0) < diff then
            logTo(player.color,'DIPLOMAT: Need '..diff..'g to take '..theirDistrict..' (cost '..theirShown..') for your '..myDistrict..' (cost '..myShown..'). You only have '..(G.gold[player.color] or 0)..'g.')
            return
        end

        -- Monument cannot enter a city that already has 5+ districts after the swap-out.
        if theirDistrict == 'Monument' and (physicalCityCount(player.color) - 1) >= 5 then
            logTo(player.color, 'MONUMENT: You cannot take the Monument if you would still have 5 or more districts.')
            return
        end
        if myDistrict == 'Monument' and (physicalCityCount(dTarget) - 1) >= 5 then
            logTo(player.color, 'MONUMENT: '..dTarget..' cannot receive the Monument with 5 or more districts remaining.')
            return
        end

        hideTargetPanels()
        G.abilityUsed = true

        -- Pay the cost difference
        if diff > 0 then
            takeGold(player.color, diff)
            giveGold(dTarget, diff)
        end

        -- ── Update game state for both players ──────────────────────────────
        local prevMyScore    = G.cityScore[player.color] or 0
        local prevTheirScore = G.cityScore[dTarget] or 0

        -- Museum cards stay with the Museum; transfer before removal so they are not discarded.
        if theirDistrict == 'Museum' then transferMuseumCards(dTarget, player.color) end
        if myDistrict    == 'Museum' then transferMuseumCards(player.color, dTarget) end

        -- Remove each district from its current city but preserve any beautify marker so
        -- it can transfer with the district instead of returning to circulation.
        local myBeautifyCoin    = removeDistrictFromCity(player.color, myDistrict, myCost, myType, true)
        local theirBeautifyCoin = removeDistrictFromCity(dTarget, theirDistrict, theirCost, theirType, true)

        -- Add theirDistrict to Diplomat's city
        cityAddDistrictName(player.color, theirDistrict)
        G.cityScore[player.color] = (G.cityScore[player.color] or 0) + theirCost
        addCityCompletion(player.color, theirDistrict)
        G.buildTypes[player.color] = G.buildTypes[player.color] or {}
        G.cityTypes[player.color] = G.cityTypes[player.color] or {}
        G.cityCosts[player.color] = G.cityCosts[player.color] or {}
        G.buildTypes[player.color][theirType] = (G.buildTypes[player.color][theirType] or 0) + 1
        G.cityTypes[player.color][theirType]  = true
        table.insert(G.cityCosts[player.color], theirCost)
        if theirType == 'unique' then
            G.uniqueBuilt = G.uniqueBuilt or {}
            G.uniqueBuilt[player.color] = G.uniqueBuilt[player.color] or {}
            G.uniqueBuilt[player.color][theirDistrict] = true
        end
        if theirBeautifyCoin then
            G.cityScore[player.color] = (G.cityScore[player.color] or 0) + 1
            bumpBeautifiedCityCost(player.color, theirDistrict)
            transferBeautifyCoin(theirBeautifyCoin, player.color, theirDistrict)
        end
        -- Add myDistrict to target's city
        cityAddDistrictName(dTarget, myDistrict)
        G.cityScore[dTarget] = (G.cityScore[dTarget] or 0) + myCost
        addCityCompletion(dTarget, myDistrict)
        G.buildTypes[dTarget] = G.buildTypes[dTarget] or {}
        G.cityTypes[dTarget] = G.cityTypes[dTarget] or {}
        G.cityCosts[dTarget] = G.cityCosts[dTarget] or {}
        G.buildTypes[dTarget][myType] = (G.buildTypes[dTarget][myType] or 0) + 1
        G.cityTypes[dTarget][myType]  = true
        table.insert(G.cityCosts[dTarget], myCost)
        if myType == 'unique' then
            G.uniqueBuilt = G.uniqueBuilt or {}
            G.uniqueBuilt[dTarget] = G.uniqueBuilt[dTarget] or {}
            G.uniqueBuilt[dTarget][myDistrict] = true
        end
        if myBeautifyCoin then
            G.cityScore[dTarget] = (G.cityScore[dTarget] or 0) + 1
            bumpBeautifiedCityCost(dTarget, myDistrict)
            transferBeautifyCoin(myBeautifyCoin, dTarget, myDistrict)
        end

        updateGoldUI()

        -- ── Move the physical cards ──────────────────────────────────────────
        local myCard    = findDistrictCardInCity(player.color, myDistrict)
        local theirCard = findDistrictCardInCity(dTarget, theirDistrict)
        if myCard then moveDistrictCardToCity(dTarget, myDistrict, myCard) end
        if theirCard then moveDistrictCardToCity(player.color, theirDistrict, theirCard, 0.05) end

        local msg = 'DIPLOMAT: Swapped '..myDistrict..' → '..dTarget..' for '..theirDistrict
        if diff > 0 then msg = msg..' (paid '..diff..'g)' end
        logTo(player.color, msg..'.')
        logTo(dTarget, 'Diplomat ('..player.color..') swapped their '..myDistrict..' into your city and took your '..theirDistrict..'.')
        printToAll('🤝 Diplomat ('..player.color..'): '..myDistrict..' ↔ '..dTarget.."'s "..theirDistrict,{0.7,0.8,1.0})
        announceScoreChange(player.color,   (G.cityScore[player.color]  or 0) - prevMyScore,    'Diplomat swap')
        announceScoreChange(dTarget,        (G.cityScore[dTarget] or 0) - prevTheirScore, 'Diplomat swap')
        checkCityCompletion(player.color)
        checkCityCompletion(dTarget)

    elseif mode == 'theater_char_target' then
        local tTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not tTarget then return end
        hideTargetPanels()
        local owner      = G.theaterOwner
        local ownerChar2 = G.chosenBy2 and G.chosenBy2[owner]
        if ownerChar2 then
            -- 2-3 player: owner has 2 characters; let them choose which to give
            G.theaterTarget  = tTarget
            G.targeting = 'theater_char_mychoice'
            UI.setValue('txtTargetPrompt','THEATER: Which of your characters to give away?')
            local c1name = CHAR_NAME[G.chosenBy[owner]] or '?'
            local c2name = CHAR_NAME[ownerChar2] or '?'
            local r1 = CHAR_RANK[G.chosenBy[owner]] or '?'
            local r2 = CHAR_RANK[ownerChar2] or '?'
            for i = 1, 9 do UI.setAttribute('btnPick'..i,'active','false') end
            UI.setAttribute('btnPick1','active','true')
            UI.setAttribute('btnPick1','text', c1name..' (rank '..r1..')')
            UI.setAttribute('btnPick1','color','white')
            UI.setAttribute('btnPick1','colors','#333355|#5566AA|#222233|#333355')
            UI.setAttribute('btnPick2','active','true')
            UI.setAttribute('btnPick2','text', c2name..' (rank '..r2..')')
            UI.setAttribute('btnPick2','color','white')
            UI.setAttribute('btnPick2','colors','#553333|#AA5566|#332222|#553333')
            UI.setAttribute('pnlTarget','active','false')
            UI.setAttribute('pnlTargetPlayer','active','true')
        else
            -- 4+ player: owner has 1 character — no choice, swap immediately
            local ownerGuid = G.chosenBy[owner]
            G.theaterOwner = nil; G.currentColor = nil
            theaterDoSwap(owner, tTarget, ownerGuid)
            Wait.time(beginTurnPhase, 0.8)
        end

    elseif mode == 'theater_char_mychoice' then
        local owner  = G.theaterOwner
        local target = G.theaterTarget
        if not owner or not target then return end
        hideTargetPanels()
        local charToGive = (rank == 1) and G.chosenBy[owner] or (G.chosenBy2 and G.chosenBy2[owner])
        G.theaterOwner = nil; G.theaterTarget = nil; G.currentColor = nil
        theaterDoSwap(owner, target, charToGive)
        Wait.time(beginTurnPhase, 0.8)

    elseif mode == 'magician_swap' then
        local swapTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not swapTarget then return end
        G.abilityUsed = true
        G.magicianSwapPending = true

        -- Snapshot both hands BEFORE moving anything, filtering out character cards.
        -- Build a set of all character GUIDs so we can skip them during the swap.
        local charGuidSet = {}
        for rank = 1, 9 do
            if G.gameCast and G.gameCast[rank] then charGuidSet[G.gameCast[rank]] = true end
        end
        local function isDistrictCard(obj)
            if charGuidSet[obj.getGUID()] then return false end  -- skip character cards
            local n = obj.getName()
            return DISTRICT_DATA[n] ~= nil or DISTRICT_DATA[(n or ''):match('^%s*(.-)%s*$')] ~= nil
        end

        local myCards, theirCards = {}, {}
        local ok1, mh = pcall(function() return Player[player.color].getHandObjects() end)
        local ok2, th = pcall(function() return Player[swapTarget].getHandObjects() end)
        if ok1 and mh then
            for _,c in ipairs(mh) do
                if isDistrictCard(c) then table.insert(myCards, c) end
            end
        end
        if ok2 and th then
            for _,c in ipairs(th) do
                if isDistrictCard(c) then table.insert(theirCards, c) end
            end
        end

        -- Move cards using direct setPosition (smooth movement doesn't work on hand objects).
        -- Place cards near the player's area but well inside the table surface.
        -- Clamp x to ±20 and push z toward center so nothing ends up in a hand zone.
        local function tableDropPos(color, i)
            local p = PLAYER_POS[color]
            if not p then return nil end
            local zDir = (p.z >= 0) and -1 or 1
            local xDir = (p.x >= 0) and -1 or 1
            -- Use a modest x offset from center, not the full seat x value
            local baseX = math.max(-20, math.min(20, p.x)) + xDir*(i-1)*2.5
            local baseZ = p.z + zDir*10
            return {x = baseX, y = p.y + 1.5, z = baseZ}
        end

        -- Step 1: eject cards from hand zones onto the table so both sides can briefly see the count
        for i, card in ipairs(myCards) do
            local dest = tableDropPos(swapTarget, i)
            if dest then pcall(function()
                card.setPosition(dest)
                card.setRotation({0, card.getRotation().y, 180})
            end) end
        end
        for i, card in ipairs(theirCards) do
            local dest = tableDropPos(player.color, i)
            if dest then pcall(function()
                card.setPosition(dest)
                card.setRotation({0, card.getRotation().y, 180})
            end) end
        end

        -- Step 2: after a short pause deal them into the receiving player's hand zone
        local magColor   = player.color
        local tgtColor   = swapTarget
        local mySnap     = myCards
        local theirSnap  = theirCards
        local swapSettleDelay = 1.5 + math.max(#mySnap, #theirSnap) * 0.12 + 0.25
        Wait.time(function()
            -- Magician's cards → swap target's hand
            local hp1   = HAND_POS[tgtColor]
            local faceZ1 = (G.bots and G.bots[tgtColor]) and 0 or 180
            for i, card in ipairs(mySnap) do
                local ci, c = i, card
                Wait.time(function()
                    pcall(function()
                        if hp1 then
                            c.setRotation({0, 0, faceZ1})
                            c.setPosition({x=hp1.x, y=hp1.y+4, z=hp1.z})
                            Wait.time(function() pcall(function() c.setPosition(hp1) end) end, 0.1)
                        end
                    end)
                end, (ci-1)*0.12)
            end
            -- Target's cards → Magician's hand
            local hp2   = HAND_POS[magColor]
            local faceZ2 = (G.bots and G.bots[magColor]) and 0 or 180
            for i, card in ipairs(theirSnap) do
                local ci, c = i, card
                Wait.time(function()
                    pcall(function()
                        if hp2 then
                            c.setRotation({0, 0, faceZ2})
                            c.setPosition({x=hp2.x, y=hp2.y+4, z=hp2.z})
                            Wait.time(function() pcall(function() c.setPosition(hp2) end) end, 0.1)
                        end
                    end)
                end, (ci-1)*0.12)
            end
        end, 1.5)
        Wait.time(function()
            G.magicianSwapPending = false
            if magColor == G.currentColor then
                scheduleAutoEndTurnCheck(magColor, 0.15)
            end
        end, swapSettleDelay)

        G.mustDiscard = 0
        G.mustDiscardShuffle = false
        logTo(player.color,'MAGICIAN: Swapped hands with '..swapTarget..
              '. ('..#myCards..' sent, '..#theirCards..' received.) Cards will be dealt to each player\'s hand.')
        logTo(swapTarget,'Magician ('..player.color..') swapped hands with you! Their cards will be dealt to your hand shortly.')

    elseif mode == 'cardinal_target' then
        local cTarget = G.targetPlayerList and G.targetPlayerList[rank]
        if not cTarget then return end
        local pb = G.cardinalPendingBuild
        if not pb then
            logTo(player.color,'CARDINAL: No pending build to borrow for.'); return
        end
        local shortfall  = pb.shortfall
        local targetGold = G.gold[cTarget] or 0
        -- Cannot take more than needed; cannot take more than target has
        local borrow = math.min(shortfall, targetGold)
        if borrow < shortfall then
            logTo(player.color,'CARDINAL: '..cTarget..' only has '..targetGold..'g — not enough to cover the '..shortfall..'g shortfall. Choose a different player.')
            showPlayerPicker('CARDINAL: Borrow '..shortfall..'g from which player?', 'cardinal_target', true)
            return
        end
        -- Build list of district cards currently in Cardinal's hand
        local districtCardsInHand = {}
        local hand = Player[player.color] and Player[player.color].getHandObjects() or {}
        for _, hcard in ipairs(hand) do
            local hn = (hcard.getName() or ''):match('^%s*(.-)%s*$')
            if DISTRICT_DATA[hn] then
                table.insert(districtCardsInHand, {name=hn, guid=hcard.getGUID()})
            end
        end
        if #districtCardsInHand < borrow then
            logTo(player.color,'CARDINAL: Not enough district cards in hand ('..#districtCardsInHand..' available, need '..borrow..').')
            G.cardinalPendingBuild = nil
            return
        end
        -- Store state and show card picker for first card to give
        G.cardinalCardTarget  = cTarget
        G.cardinalCardsNeeded = borrow
        G.cardinalCardPicks   = {}   -- GUIDs of cards chosen so far
        G.cardinalHandCards   = districtCardsInHand
        -- Show card pick panel
        local remaining = borrow
        UI.setValue('txtTargetPrompt', 'CARDINAL: Choose card 1 of '..borrow..' to give to '..cTarget..' (you borrow '..borrow..'g):')
        for i = 1, 9 do
            local bid = 'btnPick'..i
            if i <= #districtCardsInHand then
                local entry = districtCardsInHand[i]
                local dd    = DISTRICT_DATA[entry.name] or {0,'unknown'}
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text', entry.name..' ('..dd[2]..', '..dd[1]..'g)')
                UI.setAttribute(bid,'color','white')
                UI.setAttribute(bid,'colors','#1A5276|#2E86C1|#154360|#1A5276')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        G.targeting = 'cardinal_card_pick'
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')

    elseif mode == 'cardinal_card_pick' then
        -- rank = btnPick index of chosen card
        local handCards = G.cardinalHandCards or {}
        local entry     = handCards[rank]
        if not entry then logTo(player.color,'Invalid selection.'); return end
        -- Check not already picked
        for _, g in ipairs(G.cardinalCardPicks) do
            if g == entry.guid then
                logTo(player.color,'Already picked that card — choose a different one.'); return
            end
        end
        table.insert(G.cardinalCardPicks, entry.guid)
        local picked  = #G.cardinalCardPicks
        local needed  = G.cardinalCardsNeeded
        local cTarget = G.cardinalCardTarget
        local pb      = G.cardinalPendingBuild
        if picked < needed then
            -- Need more cards — rebuild picker without already-chosen cards
            local remaining = {}
            for _, e in ipairs(handCards) do
                local alreadyPicked = false
                for _, g in ipairs(G.cardinalCardPicks) do if g == e.guid then alreadyPicked = true; break end end
                if not alreadyPicked then table.insert(remaining, e) end
            end
            G.cardinalHandCards = remaining  -- update list for next pick
            UI.setValue('txtTargetPrompt', 'CARDINAL: Choose card '..(picked+1)..' of '..needed..' to give to '..cTarget..':')
            for i = 1, 9 do
                local bid = 'btnPick'..i
                if i <= #remaining then
                    local e  = remaining[i]
                    local dd = DISTRICT_DATA[e.name] or {0,'unknown'}
                    UI.setAttribute(bid,'active','true')
                    UI.setAttribute(bid,'text', e.name..' ('..dd[2]..', '..dd[1]..'g)')
                    UI.setAttribute(bid,'color','white')
                    UI.setAttribute(bid,'colors','#1A5276|#2E86C1|#154360|#1A5276')
                else
                    UI.setAttribute(bid,'active','false')
                end
            end
            -- hideTargetPanels() (called at the top of handleRankPick) hid the panel
            -- and cleared G.targeting — restore both so the next pick works.
            G.targeting = 'cardinal_card_pick'
            UI.setAttribute('pnlTargetPlayer','active','true')
        else
            -- All cards chosen — execute transfer
            hideTargetPanels()
            G.targeting = nil
            -- Transfer: target pays `needed` gold directly to the bank (bowl).
            -- Cardinal pays only the remainder from their own stash.
            -- We never give gold TO the Cardinal — that would fly coins into their
            -- stash only to immediately take them back out again.
            takeGold(cTarget, needed)
            local cardinalPays = math.max(0, pb.cost - needed)
            if cardinalPays > 0 then takeGold(player.color, cardinalPays) end
            -- Move chosen cards directly into the target's hand zone
            local theirHand = HAND_POS[cTarget]
            local faceZC = (G.bots and G.bots[cTarget]) and 0 or 180
            for i, guid in ipairs(G.cardinalCardPicks) do
                local ci, cardObj = i, getObjectFromGUID(guid)
                if cardObj and theirHand then
                    Wait.time(function()
                        pcall(function()
                            cardObj.setRotation({0, 0, faceZC})
                            cardObj.setPosition({x=theirHand.x, y=theirHand.y+4, z=theirHand.z})
                            Wait.time(function()
                                pcall(function() cardObj.setPosition(theirHand) end)
                            end, 0.1)
                        end)
                    end, (ci-1)*0.15)
                end
            end
            logTo(player.color,'CARDINAL: Borrowed '..needed..'g from '..cTarget..'. Gave them '..needed..' card(s). Building '..pb.distName..'.')
            logTo(cTarget,'Cardinal ('..player.color..') borrowed '..needed..'g and gave you '..needed..' district card(s).')

            -- ── Execute the build INLINE ─────────────────────────────────────────
            -- We NEVER call onDistrictBuilt here because the district card is still
            -- physically on the table and would re-trigger onObjectDrop → build limit.
            -- Instead: lock the card by GUID, do every state update directly, then
            -- move the card to the city so it can never be dropped again.
            local color    = player.color
            local cost     = pb.cost
            local dtype    = pb.dtype
            local distName = pb.distName
            local droppedGuid = pb.droppedGuid

            -- Lock this GUID so onObjectDrop ignores it forever
            G.cardinalBuiltGuids = G.cardinalBuiltGuids or {}
            if droppedGuid then G.cardinalBuiltGuids[droppedGuid] = true end

            -- Count toward build limit (Cardinal's borrow can only build 1 district)
            G.buildCount = (G.buildCount or 0) + 1

            -- Payment was already split above (target paid `needed`, Cardinal paid remainder).
            -- No takeGold here.

            -- Property tax
            chargeTax(color)

            -- City state updates. Score the printed face value, not Factory-discounted gold.
            local faceValue = cost
            if distName and distName ~= '' and DISTRICT_DATA[distName] then
                faceValue = DISTRICT_DATA[distName][1]
            end
            addCityCompletion(color, distName)
            G.cityScore[color] = (G.cityScore[color] or 0) + faceValue
            G.cityTypes[color] = G.cityTypes[color] or {}
            G.cityTypes[color][dtype] = true
            G.cityNames[color] = G.cityNames[color] or {}
            if distName and distName ~= '' then
                cityAddDistrictName(color, distName)
            end
            G.buildTypes[color] = G.buildTypes[color] or {}
            G.buildTypes[color][dtype] = (G.buildTypes[color][dtype] or 0) + 1
            G.cityCosts[color] = G.cityCosts[color] or {}
            table.insert(G.cityCosts[color], faceValue)

            -- Unique district effects
            if dtype == 'unique' and distName ~= '' then
                onUniqueDistrictBuilt(color, distName, cost)
            end

            -- On-build passives (Poor House, etc.)
            applyOnBuildPassives(color, cost, dtype)

            updateGoldUI()
            checkCityCompletion(color)
            debugLog(color..' (Cardinal borrow) built '..distName..' (cost '..cost..'g). City: '..G.citySize[color]..'/'..cityThreshold())

            -- Move the district card after the state update so it lands in the next
            -- visible city slot instead of stacking on special city layouts.
            local cardObj = droppedGuid and getObjectFromGUID(droppedGuid)
            if cardObj then
                Wait.time(function()
                    moveDistrictCardToCity(color, distName, cardObj)
                end, 0.4)
            end

            -- Clean up all Cardinal borrow state
            G.cardinalPendingBuild = nil
            G.cardinalCardTarget   = nil
            G.cardinalCardsNeeded  = nil
            G.cardinalCardPicks    = nil
            G.cardinalHandCards    = nil
            G.cardinalBuildResuming = false

            logTo(color, 'Resources gathered. Use ability, build, then End Turn.')
            setStatus(color.."'s turn (Cardinal). District built via borrow. Build another or End Turn.")
        end

    elseif mode == 'abbot_income' then
        -- rank here = btnPick index (1-based); gold = index-1, cards = total-(index-1)
        local total = G.abbotTotal or countDistrictType(player.color,'religious')
        local gold  = rank - 1
        local cards = total - gold
        if gold < 0 or gold > total then
            logTo(player.color, 'ABBOT: Invalid income combination.')
            return
        end
        G.abbotTotal = nil
        G.abilityUsed = true
        if cards < 0 then cards = 0 end
        hideTargetPanels()
        if gold > 0 then giveGold(player.color, gold) end
        if cards > 0 then
            local deck = findDistrictDeck()
            if deck then deck.deal(cards, player.color) end
        end
        logTo(player.color,'ABBOT: Gained '..gold..'g and '..cards..' card(s) from religious districts.')
        refreshCharacterAbilityButtons(player.color)
        scheduleAutoEndTurnCheck(player.color, 0.1)

    elseif mode == 'artist_beautify' then
        local pickList = G.artistPickList or {}
        local needsPaging = #pickList > 8
        local pageSize = needsPaging and 6 or 8
        -- Page controls occupy buttons 7/8 when the city has >8 unbeautified districts
        if needsPaging and rank == 7 then
            if (G.artistPickPage or 0) > 0 then
                G.artistPickPage = (G.artistPickPage or 0) - 1
                refreshArtistPickButtons()
            end
            return
        elseif needsPaging and rank == 8 then
            local maxPage = math.max(0, math.ceil(#pickList / pageSize) - 1)
            if (G.artistPickPage or 0) < maxPage then
                G.artistPickPage = (G.artistPickPage or 0) + 1
                refreshArtistPickButtons()
            end
            return
        end
        local idx = (G.artistPickPage or 0) * pageSize + rank
        local distName = pickList[idx]
        if not distName then logTo(player.color,'Invalid selection.'); return end
        G.artistPickList = nil
        G.artistPickPage = nil
        -- Deduct gold
        if (G.gold[player.color] or 0) < 1 then
            logTo(player.color,'ARTIST: No longer enough gold!'); return
        end
        -- Decrement gold count directly (don't return coin to bowl — it goes on the card)
        G.gold[player.color] = (G.gold[player.color] or 0) - 1
        updateGoldUI()
        notifyAbbotGoldChanged()
        -- Find the district card in the player's city and place the coin on top of it
        local pp = PLAYER_POS[player.color]
        local distCard = nil
        if pp then
            local bestDist = math.huge
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName() == distName then
                        local op = o.getPosition()
                        local d = math.sqrt((op.x-pp.x)^2+(op.z-pp.z)^2)
                        if d < 30 and d < bestDist then
                            distCard = o; bestDist = d
                        end
                    end
                end)
            end
        end
        -- Find a gold coin near the player and move it onto the district card.
        -- Mark it in G.lockedCoins before moving so onObjectDrop does not re-credit it.
        -- Also skip any coin already used as a beautify token this turn.
        if distCard and pp then
            local cardPos = distCard.getPosition()
            local coinMoved = false
            local beautifyCoinObj = nil
            G.artistUsedCoins = G.artistUsedCoins or {}
            for _, o in ipairs(getAllObjects()) do
                if coinMoved then break end
                pcall(function()
                    if o.getName() == 'Gold' and not G.artistUsedCoins[o.getGUID()] then
                        local op = o.getPosition()
                        local d = math.sqrt((op.x-pp.x)^2+(op.z-pp.z)^2)
                        if d < 15 then
                            G.artistUsedCoins[o.getGUID()] = true  -- mark as consumed by beautify
                            registerBeautifyCoin(player.color, distName, o)
                            o.setPositionSmooth({x=cardPos.x+(math.random()-0.5)*0.3,
                                                 y=cardPos.y+0.5,
                                                 z=cardPos.z+(math.random()-0.5)*0.3})
                            beautifyCoinObj = o
                            coinMoved = true
                        end
                    end
                end)
            end
            -- Fallback: if no coin found near player, take one from the bowl
            if not coinMoved then
                local bp = bowlPos()
                for _, o in ipairs(getAllObjects()) do
                    if coinMoved then break end
                    pcall(function()
                        if o.getName() == 'Gold' then
                            local op = o.getPosition()
                            local d = math.sqrt((op.x-bp.x)^2+(op.z-bp.z)^2)
                            if d < 15 then
                                registerBeautifyCoin(player.color, distName, o)
                                o.setPositionSmooth({x=cardPos.x+(math.random()-0.5)*0.3,
                                                     y=cardPos.y+0.5,
                                                     z=cardPos.z+(math.random()-0.5)*0.3})
                                beautifyCoinObj = o
                                coinMoved = true
                            end
                        end
                    end)
                end
            end
            if beautifyCoinObj then
                syncBeautifyCoin(player.color, distName, 0.2)
            end
        else
            -- Card not found on table — fall back to just returning to bowl
            if pp then returnToBowl({x=pp.x, y=pp.y, z=pp.z-4}, 1) end
        end
        -- Register beautification
        G.beautified = G.beautified or {}
        G.beautified[player.color] = G.beautified[player.color] or {}
        G.beautified[player.color][distName] = true
        G.artistBeautifyCount = (G.artistBeautifyCount or 0) + 1
        -- Add +1 to cityScore immediately (it increases both effective cost and points)
        G.cityScore[player.color] = (G.cityScore[player.color] or 0) + 1
        bumpBeautifiedCityCost(player.color, distName)
        local remaining = 2 - G.artistBeautifyCount
        logTo(player.color,'ARTIST: Beautified '..distName..' (+1 pt). '..remaining..' beautify action(s) remaining this turn.')
        printToAll('🎨 '..player.color..' (Artist) beautified '..distName..'!',{1,0.9,0.5})
        announceScoreChange(player.color, 1, 'beautified '..distName)
        hideTargetPanels()
        -- Re-enable ability buttons if under limit
        if G.artistBeautifyCount < 2 then
            local labels   = ABILITY_LABEL[G.currentChar]
            local tooltips = ABILITY_TOOLTIP[G.currentChar]
            if labels and labels[1] ~= '' then
                UI.setAttribute('btnAbility','text','✨  '..labels[1])
                btn('btnAbility',true)
                if tooltips and tooltips[1] ~= '' then
                    UI.setAttribute('btnAbility','tooltip',tooltips[1])
                end
            end
        end

    elseif mode == 'museum_pick' then
        local handList = G.museumHandList or {}
        local chosen   = handList[rank]
        if not chosen then logTo(player.color,'Invalid selection.'); return end
        G.museumHandList = nil
        hideTargetPanels()
        G.museumUsed = true
        G.museumCards = G.museumCards or {}
        G.museumCards[player.color] = G.museumCards[player.color] or {}
        table.insert(G.museumCards[player.color], chosen.guid)
        local cardObj = obj(chosen.guid)
        if cardObj then
            pcall(function()
                local p = Player[player.color]
                if p and p.seated then p.removeHandObject(cardObj) end
                -- Park card near the Museum temporarily; stackMuseumCards will arrange it
                local pp = PLAYER_POS[player.color]
                if pp then cardObj.setPosition({x=pp.x, y=pp.y+2, z=pp.z+6}) end
            end)
        end
        local total = #G.museumCards[player.color]
        logTo(player.color, 'MUSEUM: Tucked '..chosen.name..'. ('..total..' card(s) assigned — +'..total..' pts at game end.)')
        printToAll('🏛  '..player.color..' (Museum) tucked a card!',{0.7,0.9,1.0})
        refreshUniqueAbilityButton(player.color)
        -- Restore character ability buttons that were hidden when the picker opened
        if not G.abilityUsed then
            local labels   = ABILITY_LABEL[G.currentChar]
            local tooltips = ABILITY_TOOLTIP[G.currentChar]
            if labels and labels[1] and labels[1] ~= '' then
                UI.setAttribute('btnAbility','text','✨  '..labels[1])
                if tooltips and tooltips[1] ~= '' then UI.setAttribute('btnAbility','tooltip',tooltips[1]) end
                btn('btnAbility', true)
            end
            if labels and labels[2] and labels[2] ~= '' then
                UI.setAttribute('btnAbility2','text','✨  '..labels[2])
                if tooltips and tooltips[2] ~= '' then UI.setAttribute('btnAbility2','tooltip',tooltips[2]) end
                btn('btnAbility2', true)
            end
        end
        -- Lift Museum, stack tucked cards beneath it, lower Museum back on top
        stackMuseumCards(player.color, 0.5)

    elseif mode == 'thieves_pick_card' then
        local available     = G.thievesDenHandList or {}
        G.thievesDenSelectedCards = G.thievesDenSelectedCards or {}
        local selectedCount = #G.thievesDenSelectedCards
        local gap           = G.thievesDenGoldGap or 0
        local remaining     = math.max(0, gap - selectedCount)

        -- When enough cards are selected the first button is "Confirm / Build now"
        if remaining <= 0 and rank == 1 then
            confirmThievesDenBuild()
            return
        end

        -- Adjust index when Confirm button occupies slot 1
        local cardIdx = (remaining <= 0) and (rank - 1) or rank
        local chosen  = available[cardIdx]
        if not chosen then
            logTo(player.color, "THIEVES' DEN: Invalid selection.")
            return
        end

        -- Add chosen card to the discard selection
        table.insert(G.thievesDenSelectedCards, chosen)
        logTo(player.color, "THIEVES' DEN: Selected '"..chosen.name.."' for discard. "
              ..(#G.thievesDenSelectedCards)..'/'..gap..' cards chosen.')

        -- If we now have exactly enough, auto-confirm; otherwise refresh picker
        local newRemaining = math.max(0, gap - #G.thievesDenSelectedCards)
        if newRemaining <= 0 and #available <= 1 then
            -- No more choices needed and no more cards — confirm immediately
            confirmThievesDenBuild()
        else
            showThievesDenPicker()
        end
    end
end

-- Wire up the 9 rank buttons
function onTargetRank_1(p) handleRankPick(p,1) end
function onTargetRank_2(p) handleRankPick(p,2) end
function onTargetRank_3(p) handleRankPick(p,3) end
function onTargetRank_4(p) handleRankPick(p,4) end
function onTargetRank_5(p) handleRankPick(p,5) end
function onTargetRank_6(p) handleRankPick(p,6) end
function onTargetRank_7(p) handleRankPick(p,7) end
function onTargetRank_8(p) handleRankPick(p,8) end
function onTargetRank_9(p) handleRankPick(p,9) end
-- Player picker buttons (shown in pnlTargetPlayer, each maps to G.targetPlayerList[i])
function onBtnPick_1(p) handleRankPick(p,1) end
function onBtnPick_2(p) handleRankPick(p,2) end
function onBtnPick_3(p) handleRankPick(p,3) end
function onBtnPick_4(p) handleRankPick(p,4) end
function onBtnPick_5(p) handleRankPick(p,5) end
function onBtnPick_6(p) handleRankPick(p,6) end
function onBtnPick_7(p) handleRankPick(p,7) end
function onBtnPick_8(p) handleRankPick(p,8) end
function onBtnPick_9(p) handleRankPick(p,9) end

-- ------------------------------------------------------------
--  BLACKMAILER REVEAL HELPERS
--  Called after a threatened player refuses to pay.
--  Blackmailer chooses to flip the marker (!flip) or pass (!pass).
-- ------------------------------------------------------------
blackmailerReveal = function(revealerColor)
    local pending = G.blackmailRefusalPending
    if not pending then return end
    G.blackmailRefusalPending = nil
    local targetColor = pending.color
    local targetGuid  = pending.charGuid
    -- Determine which physical token is on the refusing player's character
    local isReal = (targetGuid == G.blackmailRealChar)
    local myTokenGuid
    if isReal then
        myTokenGuid = G.blackmailRealTokenGuid
    else
        myTokenGuid = (G.blackmailRealTokenGuid == GUID.threat1) and GUID.threat2 or GUID.threat1
    end
    local tok = obj(myTokenGuid)
    if tok then pcall(function() tok.setRotation({0, 0, 0}) end) end  -- flip face-up
    if isReal then
        -- Real target refused → Blackmailer takes ALL their gold
        local allGold = G.gold[targetColor] or 0
        if allGold > 0 then
            takeGold(targetColor, allGold)
            giveGold(revealerColor, allGold)
        end
        printToAll('🖤  Flowered lace revealed! '..revealerColor..' takes ALL '..allGold..'g from '..targetColor..'!',{1,0.4,0.1})
        logTo(targetColor, 'BLACKMAIL: Your marker was real. '..revealerColor..' takes all '..allGold..'g.')
    else
        -- Fake target refused → nothing, bluff exposed
        printToAll('🖤  Blank marker! '..targetColor..' was not the real target — the bluff is exposed.',{0.7,0.7,0.7})
        logTo(revealerColor, 'BLACKMAIL: '..targetColor..' was your fake target. No gold taken.')
    end
    updateGoldUI()
    if (G.buildLimit or 1) == 0 then
        setStatus(targetColor..': blackmail resolved. Use ability,\nthen End Turn.')
    else
        setStatus(targetColor..': blackmail resolved. Use ability,\nbuild, then End Turn.')
    end
end

blackmailerPass = function()
    local pending = G.blackmailRefusalPending
    if not pending then return end
    G.blackmailRefusalPending = nil
    printToAll('🖤  Blackmailer chooses not to reveal '..pending.color.."'s marker.",{0.6,0.6,0.6})
    if (G.buildLimit or 1) == 0 then
        setStatus(pending.color..': blackmail resolved. Use ability,\nthen End Turn.')
    else
        setStatus(pending.color..': blackmail resolved. Use ability,\nbuild, then End Turn.')
    end
end

function promptBlackmailerReveal(blackmailerColor, refusedColor)
    if not blackmailerColor then return end
    logTo(blackmailerColor, 'BLACKMAIL: '..tostring(refusedColor)..' refused. Choose Reveal or Pass on the picker. (!flip / !pass still work.)')
    G.targeting = 'blackmail_reveal'
    setTargetPlayerPanelLayout('compact', 2)
    UI.setValue('txtTargetPrompt', 'BLACKMAILER: Reveal '..tostring(refusedColor).."'s marker?")
    UI.setAttribute('btnPick1','active','true')
    UI.setAttribute('btnPick1','text','🖤  Reveal marker')
    UI.setAttribute('btnPick1','colors','#661111|#CC2222|#330808|#661111')
    UI.setAttribute('btnPick2','active','true')
    UI.setAttribute('btnPick2','text','Pass (leave face-down)')
    UI.setAttribute('btnPick2','colors','#333355|#5555AA|#222244|#333355')
    for i = 3, 9 do UI.setAttribute('btnPick'..i,'active','false') end
    UI.setAttribute('pnlTarget','active','false')
    UI.setAttribute('pnlTargetPlayer','active','true')
    if HUD.syncTargetingHud then HUD.syncTargetingHud() end
end

function countDistrictCardsInHand(color)
    local n = 0
    pcall(function()
        local p = Player[color]
        if not p then return end
        for _, c in ipairs(p.getHandObjects() or {}) do
            local name = (c.getName() or ''):match('^%s*(.-)%s*$')
            if DISTRICT_DATA[name] then n = n + 1 end
        end
    end)
    return n
end

function startMagicianDiscard(color)
    G.magicianDiscardMode = true
    G.magicianHandAtStart = countDistrictCardsInHand(color)
    UI.setAttribute('btnAbility2','text','🃏  Draw replacements')
    UI.setAttribute('btnAbility2','tooltip','After dragging discards to the district deck, click to draw that many cards.')
    btn('btnAbility2', true)
    logTo(color, 'MAGICIAN: Drag any number of district cards face-down onto the district deck, then click Draw replacements. You may also type !magicdraw.')
end

function finishMagicianDiscard(color, forcedCount)
    if G.abilityUsed then logTo(color, 'Ability already used this turn!'); return end
    local startN = G.magicianHandAtStart or countDistrictCardsInHand(color)
    local nowN = countDistrictCardsInHand(color)
    local drawn = forcedCount
    if drawn == nil then drawn = math.max(0, startN - nowN) end
    local deck = findDistrictDeck()
    if drawn > 0 and deck then deck.deal(drawn, color) end
    G.abilityUsed = true
    G.magicianDiscardMode = false
    G.magicianHandAtStart = nil
    btn('btnAbility', false); btn('btnAbility2', false)
    logTo(color, 'MAGICIAN: Discarded '..drawn..' card(s) and drew '..drawn..' replacement(s).')
    printToAll('🔮  '..color..' (Magician) discarded and redrew '..drawn..' card(s).', {0.7,0.7,1.0})
end

function onBtnAbility(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end

    local guid = G.currentChar
    if not guid then return end

    -- ── Blackmail resolution (Pay) — checked FIRST so it overrides any character ability ──
    if G.blackmailPending and G.blackmailPending == G.currentChar then
        if G.blackmailNeedsGather then
            logTo(player.color,'You must gather resources FIRST before resolving the blackmail threat!'); return
        end
        if G.blackmailResolved then logTo(player.color,'Already resolved!'); return end
        G.blackmailResolved = true
        -- A player with only 1 gold bribes for 0 gold (half of 1 rounded down = 0)
        local half = math.floor((G.gold[player.color] or 0) / 2)
        if half > 0 then
            takeGold(player.color, half)
            giveGold(G.blackmailerColor, half)
        end
        G.blackmailPending = nil
        -- Physically remove this player's threat marker face-down (identity stays secret)
        local isReal = (G.currentChar == G.blackmailRealChar)
        local myTokGuid = isReal and G.blackmailRealTokenGuid
            or ((G.blackmailRealTokenGuid == GUID.threat1) and GUID.threat2 or GUID.threat1)
        local myTok = obj(myTokGuid)
        if myTok then
            pcall(function()
                myTok.setRotation({0, 0, 180})   -- keep face-down
                liftThenPlace(myTok, {x=DISCARD_DOWN_POS.x+(math.random()-0.5), y=DISCARD_DOWN_POS.y, z=DISCARD_DOWN_POS.z+2})
            end)
        end
        -- Restore normal ability buttons
        local labels   = ABILITY_LABEL[G.currentChar]
        local tooltips = ABILITY_TOOLTIP[G.currentChar]
        btn('btnAbility', false); btn('btnAbility2', false)
        if labels and labels[1] ~= '' then
            UI.setAttribute('btnAbility','text','✨  '..labels[1])
            if tooltips and tooltips[1] ~= '' then UI.setAttribute('btnAbility','tooltip',tooltips[1]) end
            btn('btnAbility', true)
        end
        if labels and labels[2] and labels[2] ~= '' then
            UI.setAttribute('btnAbility2','text','✨  '..labels[2])
            if tooltips and tooltips[2] ~= '' then UI.setAttribute('btnAbility2','tooltip',tooltips[2]) end
            btn('btnAbility2', true)
        end
        local bribeMsg = half > 0 and (half..'g') or '0g (1 gold rounds to 0)'
        logTo(player.color,'BLACKMAIL: Bribed with '..bribeMsg..'. Threat marker removed — your identity is safe.')
        logTo(G.blackmailerColor,'BLACKMAIL: '..player.color..' bribed ('..half..'g). Marker removed face-down.')
        if (G.buildLimit or 1) == 0 then
            setStatus(player.color..': blackmail paid. Use ability,\nthen End Turn.')
        else
            setStatus(player.color..': blackmail paid. Use ability,\nbuild, then End Turn.')
        end
        scheduleAutoEndTurnCheck(player.color, 0.2)
        return
    end

    -- ── Rank 1 ──
    if guid == GUID.assassin then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        showRankPicker('ASSASSIN: Kill which rank?', 'kill')

    elseif guid == GUID.witch then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        if not G.hasGathered then logTo(player.color,'WITCH: Gather resources first, then bewitch a character.'); return end
        showRankPicker('WITCH: Bewitch which rank?', 'bewitch')

    elseif guid == GUID.magistrate then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        showRankPicker('MAGISTRATE: Place the SIGNED warrant on which rank? Blanks go on two other ranks. Warrants stay face-down until you confiscate a paid build.', 'magistrate_warrant')

    -- ── Rank 2 ──
    elseif guid == GUID.thief then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        showRankPicker('THIEF: Rob which rank? (taken when revealed)', 'rob')

    elseif guid == GUID.spy then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.spyData = { color=player.color }
        showPlayerPicker('SPY: Spy on which player?', 'spy_target', true)

    elseif guid == GUID.blackmailer then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.blackmailerColor = player.color
        G.blackmailTargets = {}
        logTo(player.color,
            'BLACKMAILER — 2 steps:\n'..
            '  STEP 1: Choose the REAL target (that player must pay half their gold or be exposed).\n'..
            '  STEP 2: Choose the FAKE bluff target (a decoy — they will NOT pay anything).\n'..
            'Both tokens are placed face-down in a random order so only you know which is real.')
        showRankPicker('🖤 BLACKMAIL — STEP 1 of 2: Choose your REAL target rank.', 'blackmail_real')

    -- ── Rank 3 ──
    elseif guid == GUID.magician then
        if G.abilityUsed then logTo(player.color,'Ability already used this turn!'); return end
        showPlayerPicker('MAGICIAN: Swap hands with which player?', 'magician_swap', true)

    elseif guid == GUID.wizard then
        if G.abilityUsed then logTo(player.color,'Ability already used this turn!'); return end
        showPlayerPicker('WIZARD: Look at whose hand?', 'wizard_target', true)

    elseif guid == GUID.seer then
        if G.abilityUsed then logTo(player.color,'Already used Seer ability!'); return end
        G.abilityUsed = true
        G.seerReturnTargets = {}
        -- Take 1 random card from each other player.
        -- Cards are in hand zones and cannot be moved directly — we teleport each card
        -- to a safe escape position (50% of the source player's seat position, which is
        -- the character-selection area and is outside all hand zones), then smooth-move
        -- it to the Seer's area.
        local destPos = PLAYER_POS[player.color]
        local cardIdx = 0
        for _, c in ipairs(G.players) do
            if c ~= player.color then
                local hand = Player[c] and Player[c].getHandObjects() or {}
                -- Filter to district cards only
                local distCards = {}
                for _, hc in ipairs(hand) do
                    pcall(function()
                        local n = (hc.getName() or ''):match('^%s*(.-)%s*$')
                        if DISTRICT_DATA[n] then table.insert(distCards, hc) end
                    end)
                end
                if #distCards > 0 then
                    local card = distCards[math.random(#distCards)]
                    local guid = card.getGUID()
                    local srcPos = PLAYER_POS[c]
                    G.seerReturnTargets[c] = true
                    cardIdx = cardIdx + 1
                    local ci = cardIdx
                    if srcPos and destPos then
                        local escX = srcPos.x * 0.5  -- halfway to table centre = outside hand zone
                        local escZ = srcPos.z * 0.5
                        Wait.time(function()
                            local freshCard = getObjectFromGUID(guid)
                            if freshCard then pcall(function()
                                -- Step 1: teleport above the escape position (clear of hand zone)
                                freshCard.setRotation({0, 0, 180})  -- face-down for the Seer
                                freshCard.setPosition({x=escX, y=srcPos.y + 4, z=escZ})
                                -- Step 2: smooth-move to a spread toward the TABLE CENTRE
                                -- (pushing toward centre keeps cards out of the Seer's hand zone)
                                Wait.time(function()
                                    pcall(function()
                                        local spread = (ci - 1) * CARD_SPREAD_GAP
                                        local isSide = math.abs(destPos.x) > 40
                                        local dest
                                        if isSide then
                                            -- Side seat: push x toward centre
                                            local xDir = destPos.x > 0 and -10 or 10
                                            dest = {x=destPos.x+xDir, y=destPos.y+0.5, z=destPos.z-4+spread}
                                        else
                                            -- Top/bottom seat: push z toward centre
                                            local zDir = destPos.z >= 0 and -10 or 10
                                            dest = {x=destPos.x-4+spread, y=destPos.y+0.5, z=destPos.z+zDir}
                                        end
                                        freshCard.setPositionSmooth(dest, false, false)
                                    end)
                                end, 0.15)
                            end) end
                        end, (ci-1)*0.25)
                    end
                    logTo(c, 'Seer ('..player.color..') took a random card from your hand.')
                end
            end
        end
        G.seerMustReturn = seerRemainingReturns()  -- must give 1 card back to each player taken from
        logTo(player.color, 'SEER: Took '..cardIdx..' card(s). Drag 1 card to each other player\'s area to return it. ('..cardIdx..' return(s) required before you can End Turn.) Build limit is 2.')
        G.buildLimit = 2

    -- ── Rank 4 ──
    elseif guid == GUID.king then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local income = countDistrictType(player.color,'noble')
        if income > 0 then giveGold(player.color, income) end
        -- Pass crown, unless the Witch is resuming as a bewitched King (King already took it).
        if not G.witchResuming then
            for i,c in ipairs(G.players) do
                if c == player.color then G.crownIndex = i; break end
            end
            G.crownMovedThisRound = true
            moveCrown(player.color); setCrownUI()
            printToAll(player.color..' (King) takes the crown!',{1,0.9,0.4})
        end
        if income > 0 then
            logTo(player.color, 'KING: '..(G.witchResuming and 'Bewitched King income. ' or 'Took the crown. ')..'Gained '..income..'g from noble districts.')
        else
            logTo(player.color, 'KING: '..(G.witchResuming and 'Bewitched King income. ' or 'Took the crown. ')..'No noble districts in your city yet, so no income this time.')
        end

    elseif guid == GUID.emperor then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        showPlayerPicker('EMPEROR: Give crown to which player?', 'emperor_target', true, G.players[G.crownIndex])

    elseif guid == GUID.patrician then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local deck = findDistrictDeck()
        local cards = countDistrictType(player.color,'noble')
        if cards > 0 and deck then deck.deal(cards, player.color) end
        if not G.witchResuming then
            for i,c in ipairs(G.players) do
                if c == player.color then G.crownIndex = i; break end
            end
            G.crownMovedThisRound = true
            moveCrown(player.color); setCrownUI()
            printToAll(player.color..' (Patrician) takes the crown!',{1,0.9,0.4})
        end
        logTo(player.color, 'PATRICIAN: '..(G.witchResuming and 'Bewitched Patrician income. ' or 'Took the crown. ')..'Drew '..cards..' card(s) from noble districts.')

    -- ── Rank 5 ──
    elseif guid == GUID.bishop then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local income = countDistrictType(player.color,'religious')
        if income > 0 then giveGold(player.color, income) end
        if income == 0 then
            logTo(player.color, 'BISHOP: No religious districts in your city, so no income. Your districts are still protected from rank 8 this round.')
        else
            logTo(player.color, 'BISHOP: Gained '..income..'g from religious districts. Your districts are protected from rank 8 this round.')
        end
        G.bishopColor = player.color

    elseif guid == GUID.abbot then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        local relig = countDistrictType(player.color,'religious')
        if relig == 0 then logTo(player.color,'No religious districts to gain income from.'); return end
        -- Declare the gold/card combination before taking either resource.
        -- Income stays available until a combination is chosen; Cancel does not consume it.
        G.abbotTotal = relig
        G.targeting = 'abbot_income'
        setTargetPlayerPanelLayout('compact', math.min(9, relig + 1))
        UI.setValue('txtTargetPrompt','ABBOT: Declare income from '..relig..' religious district'..(relig~=1 and 's' or '')..' (gold and/or cards):')
        for i=1,9 do
            local bid = 'btnPick'..i
            local gold = i - 1  -- 0-indexed: button 1 = 0g/all cards, button 2 = 1g, etc.
            if gold <= relig then
                local cards = relig - gold
                local label
                if gold == 0 then
                    label = cards..' card'..(cards~=1 and 's' or '')
                elseif cards == 0 then
                    label = gold..' gold'
                else
                    label = gold..' gold + '..cards..' card'..(cards~=1 and 's' or '')
                end
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text', label)
                UI.setAttribute(bid,'color','white')
                UI.setAttribute(bid,'colors','#1A5276|#2E86C1|#154360|#1A5276')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')
        if HUD.syncTargetingHud then HUD.syncTargetingHud() end

    elseif guid == GUID.cardinal then
        -- Ability 1: draw cards equal to religious districts (always usable once per turn)
        if G.cardinalIncomeUsed then logTo(player.color,'Already drew cards this turn!'); return end
        G.cardinalIncomeUsed = true
        G.abilityUsed = true   -- also set generic flag so stale-state misfires are blocked
        local income = countDistrictType(player.color,'religious')
        if income > 0 then
            local deck = findDistrictDeck()
            if deck then deck.deal(income, player.color) end
        end
        logTo(player.color, 'CARDINAL: Drew '..income..' card(s) from religious districts. If you need to build but lack gold, drop the district card on the table — you will be prompted to borrow gold from a player.')

    -- ── Rank 6 ──
    elseif guid == GUID.merchant then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local income = countDistrictType(player.color,'trade')
        local total = income + 1  -- +1 bonus
        giveGold(player.color, total)
        logTo(player.color, 'MERCHANT: Gained '..income..'g from trade districts + 1 bonus = '..total..'g total.')

    elseif guid == GUID.alchemist then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        logTo(player.color, 'ALCHEMIST: All gold you spend building districts this turn will be refunded at End Turn.')

    elseif guid == GUID.trader then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local income = countDistrictType(player.color,'trade')
        if income > 0 then giveGold(player.color, income) end
        logTo(player.color, 'TRADER: Gained '..income..'g from trade districts. Trade districts do not count toward your build limit.')

    -- ── Rank 7 ──
    elseif guid == GUID.architect then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local deck = findDistrictDeck()
        if deck then deck.deal(2, player.color) end
        G.buildLimit = 3
        logTo(player.color, 'ARCHITECT: Drew 2 extra cards. You may build up to 3 districts this turn.')

    elseif guid == GUID.navigator then
        -- Ability 1: Take 4 gold (separate from normal 2g gather)
        if G.abilityUsed then logTo(player.color,'NAVIGATOR: Ability already used this turn!'); return end
        G.abilityUsed = true
        giveGold(player.color, 4)
        updateGoldUI()
        logTo(player.color, 'NAVIGATOR: Took 4 gold. You cannot build any districts this turn.')
        printToAll('⛵  '..player.color..' (Navigator) takes 4 gold!',{0.7,0.9,1.0})
        btn('btnAbility', false); btn('btnAbility2', false)

    elseif guid == GUID.scholar then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local deck = findDistrictDeck()
        if deck then
            local drawCount = math.min(7, deck.getQuantity and deck.getQuantity() or 7)
            deck.deal(drawCount, player.color)
            G.mustDiscard = math.max(0, drawCount - 1)
            G.mustDiscardShuffle = G.mustDiscard > 0
            if G.mustDiscard > 0 then
                logTo(player.color, 'SCHOLAR: Drew '..drawCount..' cards - keep 1, drag the other '..G.mustDiscard..' face-down onto the district deck. They will be shuffled back in. Build limit is 2.')
            else
                logTo(player.color, 'SCHOLAR: Drew '..drawCount..' card. No shuffle return needed. Build limit is 2.')
            end
        else
            G.mustDiscard = 0
            G.mustDiscardShuffle = false
            logTo(player.color, 'SCHOLAR: District deck not found.')
        end
        G.buildLimit = 2

    -- ── Rank 8 ──
    elseif guid == GUID.warlord then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        showPlayerPicker('WARLORD: Destroy a district of which player?', 'warlord_target', false)

    elseif guid == GUID.diplomat then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        showPlayerPicker('DIPLOMAT: Swap a district with which player?', 'diplomat_target', true)

    elseif guid == GUID.marshal then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local income = countDistrictType(player.color,'military')
        if income > 0 then giveGold(player.color, income) end
        logTo(player.color, 'MARSHAL: Gained '..income..'g from military districts. Use the Seize button to seize a district.')

    -- ── Rank 9 ──
    elseif guid == GUID.queen then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        -- Check seating adjacency to the player who revealed rank 4.
        local rank4color, rank4guid = nil, nil
        for _,e in ipairs(G.turnOrder) do
            if e.rank == 4 then rank4color = e.color; rank4guid = e.guid; break end
        end
        local adjacent = false
        if rank4color then
            for i,p in ipairs(G.players) do
                if p == player.color then
                    local prev = G.players[((i-2) % G.playerCount) + 1]
                    local nextp = G.players[(i % G.playerCount) + 1]
                    if prev == rank4color or nextp == rank4color then adjacent = true end
                end
            end
        end
        if adjacent and rank4guid and rank4guid == G.killedChar then
            G.abilityUsed = true
            logTo(player.color, 'QUEEN: Rank 4 was killed. If you sit next to that player, you gain 3g when the card is revealed at the end of the round.')
        elseif adjacent then
            G.abilityUsed = true
            giveGold(player.color, 3)
            logTo(player.color, 'QUEEN: Seated next to the rank 4 character. Gained 3g!')
        else
            logTo(player.color, 'QUEEN: You are not seated next to the rank 4 character. No gold gained.')
        end

    elseif guid == GUID.artist then
        if G.artistBeautifyCount >= 2 then
            logTo(player.color,'ARTIST: Already beautified 2 districts this turn (max 2).')
            return
        end
        if (G.gold[player.color] or 0) < 1 then
            logTo(player.color,'ARTIST: Not enough gold (need 1g to beautify).')
            return
        end
        -- Build list of districts in own city that haven't been beautified yet
        G.beautified = G.beautified or {}
        G.beautified[player.color] = G.beautified[player.color] or {}
        local available = {}
        for name,_ in pairs(G.cityNames[player.color] or {}) do
            if not G.beautified[player.color][name] then
                table.insert(available, name)
            end
        end
        table.sort(available)
        if #available == 0 then
            logTo(player.color,'ARTIST: All your districts have already been beautified.')
            return
        end
        G.artistPickList = available
        G.artistPickPage = 0
        G.targeting = 'artist_beautify'
        refreshArtistPickButtons()
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')
        btn('btnAbility',false); btn('btnAbility2',false)

    elseif guid == GUID.taxcollector then
        if G.abilityUsed then logTo(player.color,'Already used!'); return end
        G.abilityUsed = true
        local tcToken = obj(GUID.taxcollectorToken)
        local pp = PLAYER_POS[player.color]
        if tcToken and pp then
            local tp = tcToken.getPosition()
            -- Collect ALL gold coins physically near the tax token (radius 18, any Y)
            local coinsNear = {}
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName() == 'Gold' then
                        local op = o.getPosition()
                        if math.sqrt((op.x-tp.x)^2+(op.z-tp.z)^2) < 18 then
                            table.insert(coinsNear, o)
                        end
                    end
                end)
            end
            local collected = #coinsNear
            if collected > 0 then
                G.taxGold = 0
                G.gold[player.color] = (G.gold[player.color] or 0) + collected
                notifyAbbotGoldChanged()
                for i, coin in ipairs(coinsNear) do
                    pcall(function()
                        G.lockedCoins = G.lockedCoins or {}
                        G.lockedCoins[coin.getGUID()] = nil
                        G.coinPickedFrom = G.coinPickedFrom or {}
                        G.coinPickedFrom[coin.getGUID()] = nil
                        liftThenPlace(coin, {
                            x = pp.x + (math.random()-0.5)*1.5,
                            y = pp.y,
                            z = pp.z - 4 + (math.random()-0.5)*1.5,
                        }, (i-1) * 0.08)
                    end)
                end
                updateGoldUI()
                logTo(player.color, 'TAX COLLECTOR: Collected '..collected..'g from the tax plate!')
            else
                logTo(player.color, 'TAX COLLECTOR: No gold on the tax plate yet.')
            end
        else
            -- Fallback: use G.taxGold counter if token not found
            if (G.taxGold or 0) > 0 then
                local collected = G.taxGold
                G.taxGold = 0
                G.gold[player.color] = (G.gold[player.color] or 0) + collected
                if pp then takeFromBowl({x=pp.x, y=pp.y, z=pp.z-4}, collected) end
                updateGoldUI()
                notifyAbbotGoldChanged()
                logTo(player.color, 'TAX COLLECTOR: Collected '..collected..'g from the tax plate!')
            else
                logTo(player.color, 'TAX COLLECTOR: No gold on the tax plate yet.')
            end
        end
    end
    scheduleAutoEndTurnCheck(player.color, 0.2)
end

function onBtnAbility2(player)
    if G.phase ~= 'TURN' then return end
    if player.color ~= G.currentColor then logTo(player.color,'Not your turn!'); return end

    local guid = G.currentChar
    if not guid then return end

    -- ── Blackmail resolution (Refuse) — checked FIRST so it overrides any character ability ──
    if G.blackmailPending and G.blackmailPending == G.currentChar then
        if G.blackmailNeedsGather then
            logTo(player.color,'You must gather resources FIRST before resolving the blackmail threat!'); return
        end
        if G.blackmailResolved then logTo(player.color,'Already resolved!'); return end
        G.blackmailResolved = true
        G.blackmailPending = nil
        -- Restore ability buttons so player can continue their turn
        local labels   = ABILITY_LABEL[G.currentChar]
        local tooltips = ABILITY_TOOLTIP[G.currentChar]
        btn('btnAbility', false); btn('btnAbility2', false)
        if labels and labels[1] ~= '' then
            UI.setAttribute('btnAbility','text','✨  '..labels[1])
            if tooltips and tooltips[1] ~= '' then UI.setAttribute('btnAbility','tooltip',tooltips[1]) end
            btn('btnAbility', true)
        end
        if labels and labels[2] and labels[2] ~= '' then
            UI.setAttribute('btnAbility2','text','✨  '..labels[2])
            if tooltips and tooltips[2] ~= '' then UI.setAttribute('btnAbility2','tooltip',tooltips[2]) end
            btn('btnAbility2', true)
        end
        -- Threatened player refuses — Blackmailer now decides whether to flip the marker.
        -- If real (flowered lace): Blackmailer takes ALL their gold.
        -- If fake: nothing happens.
        printToAll('🃏  '..player.color..' refuses to pay the Blackmailer!',{1,0.6,0.3})
        logTo(player.color,'BLACKMAIL: You refused. The Blackmailer may reveal your marker; Flowered Lace takes all your gold.')
        setStatus(player.color..' refused blackmail.\nWaiting for the Blackmailer, then use ability and build.')
        G.blackmailRefusalPending = { color=player.color, charGuid=G.currentChar }
        local tcColor = G.blackmailerColor
        if tcColor and isBot(tcColor) then
            -- Bot Blackmailer always flips (optimal play — free information and potentially all gold)
            Wait.time(function() blackmailerReveal(tcColor) end, 1.5)
        else
            promptBlackmailerReveal(tcColor, player.color)
        end
        scheduleAutoEndTurnCheck(player.color, 0.2)
        return
    end

    if guid == GUID.navigator then
        -- Ability 2: Draw 4 cards (separate from normal 2-card gather)
        if G.abilityUsed then logTo(player.color,'NAVIGATOR: Ability already used this turn!'); return end
        G.abilityUsed = true
        local deck = findDistrictDeck()
        if deck then deck.deal(4, player.color) end
        logTo(player.color, 'NAVIGATOR: Drew 4 cards — keep them all. You cannot build any districts this turn.')
        printToAll('⛵  '..player.color..' (Navigator) draws 4 cards!',{0.7,0.9,1.0})
        btn('btnAbility', false); btn('btnAbility2', false)

    elseif guid == GUID.magician then
        -- Ability 2: discard & draw
        if G.abilityUsed then logTo(player.color,'Ability already used this turn!'); return end
        if G.magicianDiscardMode then
            finishMagicianDiscard(player.color)
        else
            startMagicianDiscard(player.color)
        end

    elseif guid == GUID.wizard then
        -- Done: keep the ONE borrowed card in the Wizard's hand; return the rest.
        -- If they grabbed more than one, make them choose instead of picking for them.
        local inHand = wizardBorrowedInHand(player.color)
        if #inHand > 1 then
            logTo(player.color, 'WIZARD: You have '..#inHand..' of '..tostring(G.wizardBorrowedFrom)
                .."'s cards in your hand, but you may keep only 1. "
                ..'Drag the extra card(s) back onto the table, then press Done again.')
            return
        end
        btn('btnAbility2', false)
        local borrowedCount = #(G.wizardBorrowedGuids or {})
        local returned = returnWizardCards(player.color)
        if returned == borrowedCount and borrowedCount > 0 then
            logTo(player.color, 'WIZARD: No card was kept or built. You can still build normally this turn (build limit applies).')
        end

    elseif guid == GUID.abbot then
        -- Ability 2: receive 1g from the richest other player (once per turn).
        -- Consume the use only after gold actually moves, or after a tied player is picked.
        if G.abbotRichUsed then logTo(player.color,'ABBOT: Already collected from richest this turn!'); return end
        local richest, richestGold = richestPlayer(player.color)
        local myGold = G.gold[player.color] or 0
        if richest and richestGold > myGold then
            local tied = richestPlayersTied(player.color)
            if #tied > 1 then
                G.targetPlayerList = tied
                G.targeting = 'abbot_richest'
                setTargetPlayerPanelLayout('compact', #tied)
                UI.setValue('txtTargetPrompt', 'ABBOT: Tied richest players — choose who gives 1g:')
                for i = 1, 9 do
                    local bid = 'btnPick'..i
                    if i <= #tied then
                        UI.setAttribute(bid,'active','true')
                        UI.setAttribute(bid,'text', tied[i])
                        UI.setAttribute(bid,'colors', COLOR_BTN[tied[i]] or '#225533|#33AA66|#1A4428|#225533')
                        UI.setAttribute(bid,'color', hexOf(tied[i]))
                    else
                        UI.setAttribute(bid,'active','false')
                    end
                end
                UI.setAttribute('pnlTarget','active','false')
                UI.setAttribute('pnlTargetPlayer','active','true')
                if HUD.syncTargetingHud then HUD.syncTargetingHud() end
                return
            end
            takeGold(richest, 1)
            giveGold(player.color, 1)
            G.abbotRichUsed = true
            logTo(player.color, 'ABBOT: Received 1g from '..richest..' ('..richestGold..'g — richest player).')
            logTo(richest, 'Abbot ('..player.color..') collected 1g from you (richest player).')
        elseif richest and richestGold <= myGold then
            logTo(player.color, 'ABBOT: You are among the richest players — you do not receive gold. Spend gold first if you want to collect later this turn.')
        else
            logTo(player.color, 'ABBOT: No other player has any gold.')
        end
        refreshCharacterAbilityButtons(player.color)

    elseif guid == GUID.warlord then
        if G.warlordIncomeUsed then logTo(player.color,'WARLORD: Already collected military income this turn!'); return end
        G.warlordIncomeUsed = true
        local income = countDistrictType(player.color,'military')
        if income > 0 then giveGold(player.color, income) end
        logTo(player.color, 'WARLORD: Gained '..income..'g from military districts.')
        btn('btnAbility2', false)

    elseif guid == GUID.diplomat then
        if G.diplomatIncomeUsed then logTo(player.color,'DIPLOMAT: Already collected military income this turn!'); return end
        G.diplomatIncomeUsed = true
        local income = countDistrictType(player.color,'military')
        if income > 0 then giveGold(player.color, income) end
        logTo(player.color, 'DIPLOMAT: Gained '..income..'g from military districts.')
        btn('btnAbility2', false)

    elseif guid == GUID.marshal then
        if G.seizeUsed then logTo(player.color,'Already seized a district this turn!'); return end
        showMarshalPicker(player)

    elseif guid == GUID.artist then
        -- Ability 2 for artist: same as ability 1 (second beautify)
        if G.artistBeautifyCount >= 2 then
            logTo(player.color,'ARTIST: Already beautified 2 districts this turn (max 2).')
            return
        end
        if (G.gold[player.color] or 0) < 1 then
            logTo(player.color,'ARTIST: Not enough gold (need 1g to beautify).')
            return
        end
        G.beautified = G.beautified or {}
        G.beautified[player.color] = G.beautified[player.color] or {}
        local available = {}
        for name,_ in pairs(G.cityNames[player.color] or {}) do
            if not G.beautified[player.color][name] then
                table.insert(available, name)
            end
        end
        table.sort(available)
        if #available == 0 then
            logTo(player.color,'ARTIST: All your districts have already been beautified.')
            return
        end
        G.artistPickList = available
        G.artistPickPage = 0
        G.targeting = 'artist_beautify'
        refreshArtistPickButtons()
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')
        btn('btnAbility',false); btn('btnAbility2',false)
    end
    scheduleAutoEndTurnCheck(player.color, 0.2)
end

-- ============================================================
--  UI TARGETING SYSTEM
--  Abilities that need a rank/player target show a picker panel
--  instead of requiring chat commands.
-- ============================================================



-- ============================================================
--  CHAT COMMAND HANDLER for ability effects
-- ============================================================
function onChat(message, player)
    local color = player.color
    local msg = message:lower():gsub('^%s+',''):gsub('%s+$','')

    -- ── Debug / host commands (any phase) ───────────────────────
    if player.host then
        if message=='!reset' then
            resetGameToSetupState()
            log('Game reset by host.'); return false
        end
        if message=='!skip' then
            if G.phase=='SELECTION' then
                local expected=G.selectionOrder[G.selectionStep]
                if expected and #G.activeCharGuids>0 then
                    local guid=G.activeCharGuids[1]
                    local isSecond3p = (G.playerCount==2 and G.selectionStep>=3)
                                    or (G.playerCount==3 and G.selectionStep>=4)
                    if isSecond3p then
                        G.chosenBy2[expected]=guid
                    else
                        G.chosenBy[expected]=guid
                    end
                    removeValue(G.activeCharGuids,guid)
                    logTo(player.color,'!skip: auto-assigned '..CHAR_NAME[guid]..' to '..expected)
                end
                G.selectionBusy=false; btn('btnReady',false); advanceSelection()
            elseif G.phase=='TURN' then
                G.hasGathered=true
                btn('btnGold',false); btn('btnDraw',false); btn('btnEnd',false)
                btn('btnAbility',false); btn('btnAbility2',false)
                log('!skip: force-ending '..(G.currentColor or '?').."'s turn")
                scheduleAdvanceTurn(0.2)
            end
            return false
        end
        if message=='!state' then
            log('Phase: '..G.phase..' | Round: '..G.roundNumber)
            if G.phase=='TURN' then
                log('Current: '..(G.currentColor or 'none')..' | Char: '..(G.currentChar and CHAR_NAME[G.currentChar] or '?'))
                log('Gathered: '..tostring(G.hasGathered)..' | Build: '..G.buildCount..'/'..G.buildLimit)
                log('Killed: '..(G.killedChar and CHAR_NAME[G.killedChar] or 'none'))
                debugLog('TaxGold: '..(G.taxGold or 0))
            end
            return false
        end
    end

    -- Magician discard-redraw fallback
    local magicN = msg:match('^!magicdraw%s*(%d*)$')
    if magicN ~= nil then
        if G.currentChar ~= GUID.magician or color ~= G.currentColor then
            logTo(color, 'MAGICIAN: !magicdraw is only for the Magician on their turn.')
            return false
        end
        local n = tonumber(magicN)
        finishMagicianDiscard(color, n)
        return false
    end

    -- Blackmailer post-refusal: flip/pass (any phase; not current-player gated)
    if msg == '!flip' then
        if not G.blackmailRefusalPending then logTo(color,'No refusal pending.'); return false end
        if color ~= G.blackmailerColor then logTo(color,'Only the Blackmailer can reveal the marker.'); return false end
        blackmailerReveal(color)
        return false
    end
    if msg == '!pass' then
        if G.magistratePending then
            if color ~= G.magistrateColor then logTo(color,'Only the Magistrate can leave the warrant face-down.'); return false end
            magistrateResolveConfiscation(false)
            return false
        end
        if not G.blackmailRefusalPending then return true end
        if color ~= G.blackmailerColor then return true end
        blackmailerPass()
        return false
    end
    if msg == '!seize' or msg == '!confiscate' then
        if not G.magistratePending then logTo(color,'No Magistrate confiscation pending.'); return false end
        if color ~= G.magistrateColor then logTo(color,'Only the Magistrate can confiscate.'); return false end
        magistrateResolveConfiscation(true)
        return false
    end

    -- Ability chat commands: TURN + current player only
    if G.phase ~= 'TURN' then return true end
    if color ~= G.currentColor then return true end

    -- !emperor [color] gold|card
    local empTarget, empRes = msg:match('^!emperor%s+(%a+)%s+(%a+)')
    if empTarget then
        empTarget = empTarget:gsub('^%l',string.upper)
        if not G.gold[empTarget] then logTo(color,'Player '..empTarget..' not found.'); return false end
        if empTarget == color or empTarget == (G.players and G.players[G.crownIndex]) then
            logTo(color, 'EMPEROR: Give the crown to a different player, not yourself and not the current holder.')
            return false
        end
        if G.abilityUsed then logTo(color,'Emperor ability already used this turn!'); return false end
        G.abilityUsed = true
        -- Give crown
        for i,c in ipairs(G.players) do
            if c == empTarget then G.crownIndex = i; break end
        end
        G.crownMovedThisRound = true
        moveCrown(empTarget); setCrownUI()
        -- Take resource
        if empRes == 'gold' then
            local taken = math.min(1, G.gold[empTarget] or 0)
            takeGold(empTarget, taken); giveGold(color, taken)
            logTo(color,'EMPEROR: Gave crown to '..empTarget..', took '..taken..'g.')
        else
            local hand = Player[empTarget] and Player[empTarget].getHandObjects() or {}
            local distCards = {}
            for _, hc in ipairs(hand) do
                pcall(function()
                    local n = (hc.getName() or ''):match('^%s*(.-)%s*$')
                    if DISTRICT_DATA[n] then table.insert(distCards, hc) end
                end)
            end
            if #distCards > 0 then
                local card = distCards[math.random(#distCards)]
                local pos = PLAYER_POS[color]
                if pos and card then liftThenPlace(card,{x=pos.x,y=pos.y,z=pos.z-5}) end
            end
            logTo(color,'EMPEROR: Gave crown to '..empTarget..', took a random card.')
        end
        printToAll(color..' (Emperor) gives the crown to '..empTarget..'!',{1,0.9,0.4})
        return false
    end

    -- !beautify <n> — Artist fallback when city has many districts (1-based index into sorted list)
    local beautifyIdx = msg:match('^!beautify%s+(%d+)$')
    if beautifyIdx then
        if G.currentChar ~= GUID.artist then
            logTo(color, 'ARTIST: !beautify is only for the Artist.')
            return false
        end
        if G.artistBeautifyCount >= 2 then
            logTo(color, 'ARTIST: Already beautified 2 districts this turn (max 2).')
            return false
        end
        if (G.gold[color] or 0) < 1 then
            logTo(color, 'ARTIST: Not enough gold (need 1g to beautify).')
            return false
        end
        G.beautified = G.beautified or {}
        G.beautified[color] = G.beautified[color] or {}
        local available = {}
        for name,_ in pairs(G.cityNames[color] or {}) do
            if not G.beautified[color][name] then
                table.insert(available, name)
            end
        end
        table.sort(available)
        local n = tonumber(beautifyIdx)
        if not n or not available[n] then
            logTo(color, 'ARTIST: Usage !beautify <n> where n is 1..'..tostring(#available)..' (sorted unbeautified districts).')
            for i, name in ipairs(available) do
                logTo(color, string.format('  %d) %s', i, name))
            end
            return false
        end
        -- Single-item list so handleRankPick never treats 7/8 as page controls
        G.artistPickList = { available[n] }
        G.artistPickPage = 0
        G.targeting = 'artist_beautify'
        handleRankPick(player, 1)
        return false
    end

    return true  -- pass through to normal chat

end

-- ============================================================
--  DISTRICT BUILDING
-- ============================================================

-- Magistrate helpers are globals so the main chunk stays under the 200-local limit.
function magistrateWarrantOnCurrentRank()
    local guid = G.currentChar
    local tokenGuid = guid and CHAR_TOKEN and CHAR_TOKEN[guid]
    local tok = tokenGuid and obj(tokenGuid)
    if not tok then return false end
    local tp = tok.getPosition()
    for _, wguid in ipairs({GUID.warrant1, GUID.warrant2, GUID.warrant3}) do
        local w = obj(wguid)
        if w then
            local wp = w.getPosition()
            if math.abs((wp.x or 0) - (tp.x or 0)) < 3.2 and math.abs((wp.z or 0) - (tp.z or 0)) < 3.2 then
                return true
            end
        end
    end
    return false
end

function magistratePrintedValue(distName, fallback)
    if distName and distName ~= '' and DISTRICT_DATA and DISTRICT_DATA[distName] then
        return DISTRICT_DATA[distName][1] or fallback or 0
    end
    return fallback or 0
end

function magistrateBuildWasPaid(cost, thievesPaid)
    if G.frameworkMode or G.necropolisMode then return false end
    if thievesPaid then return true end
    return (cost or 0) > 0
end

function magistrateHasIdentical(magistrateColor, distName)
    if not magistrateColor or not distName or distName == '' then return false end
    return G.cityNames and G.cityNames[magistrateColor] and G.cityNames[magistrateColor][distName] and true or false
end

function showMagistrateConfiscatePicker(pending)
    G.targeting = 'magistrate_confiscate'
    setTargetPlayerPanelLayout('compact', 2)
    local label = (pending and pending.distName ~= '' and pending.distName) or 'that district'
    UI.setValue('txtTargetPrompt', 'MAGISTRATE: '..(pending and pending.color or '?')..' paid to build '..label..'. Reveal the signed warrant?')
    UI.setAttribute('btnPick1','active','true')
    UI.setAttribute('btnPick1','text','⚖️  Reveal & confiscate')
    UI.setAttribute('btnPick1','color','#FFD700')
    UI.setAttribute('btnPick1','colors','#664400|#AA7700|#443300|#664400')
    UI.setAttribute('btnPick2','active','true')
    UI.setAttribute('btnPick2','text','Leave warrant face-down')
    UI.setAttribute('btnPick2','color','white')
    UI.setAttribute('btnPick2','colors','#333355|#5566AA|#222233|#333355')
    for i = 3, 9 do
        UI.setAttribute('btnPick'..i,'active','false')
    end
    UI.setAttribute('pnlTarget','active','false')
    UI.setAttribute('pnlTargetPlayer','active','true')
    btn('btnAbility', false); btn('btnAbility2', false)
    if HUD.syncTargetingHud then HUD.syncTargetingHud() end
end

function magistrateApplyConfiscation(pending)
    local color = pending.color
    local magistrateColor = pending.magistrateColor
    local distName = pending.distName or ''
    local dtype = pending.dtype or 'unique'
    local cost = pending.cost or 0
    local face = magistratePrintedValue(distName, pending.scoreValue or cost)
    giveGold(color, cost)
    addCityCompletion(magistrateColor, distName)
    G.cityScore[magistrateColor] = (G.cityScore[magistrateColor] or 0) + face
    G.buildTypes[magistrateColor] = G.buildTypes[magistrateColor] or {}
    G.buildTypes[magistrateColor][dtype] = (G.buildTypes[magistrateColor][dtype] or 0) + 1
    G.cityTypes[magistrateColor] = G.cityTypes[magistrateColor] or {}
    G.cityTypes[magistrateColor][dtype] = true
    G.cityCosts[magistrateColor] = G.cityCosts[magistrateColor] or {}
    table.insert(G.cityCosts[magistrateColor], face)
    if distName ~= '' then
        cityAddDistrictName(magistrateColor, distName)
    end
    if dtype == 'unique' and distName ~= '' then
        G.uniqueBuilt[magistrateColor] = G.uniqueBuilt[magistrateColor] or {}
        G.uniqueBuilt[magistrateColor][distName] = true
    end
    local signedWarrant = obj(GUID.warrant1)
    if signedWarrant then
        pcall(function() signedWarrant.setRotation({0, 0, 0}) end)
    end
    local bPos = PLAYER_POS[color]
    if bPos and distName ~= '' then
        local searchRadius = 25
        for _, o in ipairs(getAllObjects()) do
            pcall(function()
                if o.getName() == distName then
                    local op = o.getPosition()
                    if math.sqrt((op.x-bPos.x)^2+(op.z-bPos.z)^2) < searchRadius then
                        moveDistrictCardToCity(magistrateColor, distName, o)
                    end
                end
            end)
        end
    end
    G.magistrateConfiscating = { from=color, to=magistrateColor, cost=cost, dtype=dtype, face=face }
    printToAll('⚖️  Magistrate ('..magistrateColor..') reveals the signed warrant and CONFISCATES '..distName..' from '..color..'!',{1,0.85,0.2})
    if pending.thievesPaid then
        logTo(color, 'Your '..distName..' was confiscated. Gold spent is refunded; discarded cards are not.')
    else
        logTo(color, 'Your '..distName..' was confiscated by the Magistrate! Gold refunded.')
    end
    logTo(magistrateColor, 'MAGISTRATE: Confiscated '..distName..' (face '..face..', paid '..cost..'g, '..dtype..'). Added to your city for free.')
    announceScoreChange(magistrateColor, face, 'Magistrate confiscated '..distName)
    chargeTax(magistrateColor)
    checkCityCompletion(magistrateColor)
    if distName == 'Stables' and not pending.isFree then
        G.buildCount = pending.buildCountBeforeAttempt or 0
        logTo(color, 'STABLES: Magistrate confiscation did not use up one of your builds this turn.')
    end
    refreshUniqueAbilityButton(color)
    refreshUniqueAbilityButton(magistrateColor)
    updateGoldUI()
    scheduleAutoEndTurnCheck(color, 0.2)
end

function finishPaidDistrictBuild(pending)
    local color = pending.color
    local cost = pending.cost or 0
    local dtype = pending.dtype or 'unique'
    local distName = pending.distName or ''
    local scoreValue = pending.scoreValue or cost
    local districtData = pending.districtData or {}
    if G.currentChar == GUID.alchemist and color == G.currentColor then
        G.alchemistGold = (G.alchemistGold or 0) + cost
    end
    chargeTax(color)
    addCityCompletion(color, distName)
    G.cityScore[color] = (G.cityScore[color] or 0) + scoreValue
    if scoreValue > 0 then
        local label = (distName and distName ~= '') and distName or (dtype..' district')
        announceScoreChange(color, scoreValue, 'built '..label)
    end
    G.cityTypes[color] = G.cityTypes[color] or {}
    G.cityTypes[color][dtype] = true
    if distName and distName ~= '' then
        cityAddDistrictName(color, distName)
    end
    G.buildTypes[color] = G.buildTypes[color] or {}
    G.buildTypes[color][dtype] = (G.buildTypes[color][dtype] or 0) + 1
    G.cityCosts[color] = G.cityCosts[color] or {}
    table.insert(G.cityCosts[color], scoreValue)
    if dtype == 'unique' and distName ~= '' then
        onUniqueDistrictBuilt(color, distName, cost)
    end
    if color == G.currentColor then
        applyOnBuildPassives(color, cost, dtype)
    end
    debugLog(color..' built '..dtype..' district (cost '..cost..'). City: '..G.citySize[color]..'/'..cityThreshold())
    if color == G.currentColor then refreshUniqueAbilityButton(color) end
    updateGoldUI()
    checkCityCompletion(color)
    scheduleAutoEndTurnCheck(color, 0.2)
    return true
end

function magistrateResolveConfiscation(doConfiscate)
    local pending = G.magistratePending
    if not pending then return false end
    G.magistratePending = nil
    hideTargetPanels()
    if doConfiscate then
        magistrateApplyConfiscation(pending)
        return true
    end
    printToAll('📜  Magistrate leaves the warrant face-down.', {0.85,0.8,0.55})
    logTo(pending.magistrateColor, 'MAGISTRATE: You left the warrant face-down. '..(pending.distName or 'The district')..' stays with '..pending.color..'.')
    return finishPaidDistrictBuild(pending)
end

function magistrateBotShouldConfiscate(magistrateColor, pending)
    if not pending then return false end
    if magistrateHasIdentical(magistrateColor, pending.distName) then return false end
    local face = magistratePrintedValue(pending.distName, pending.scoreValue or pending.cost or 0)
    local mySize = G.citySize[magistrateColor] or 0
    local theirSize = G.citySize[pending.color] or 0
    local threshold = cityThreshold()
    local score = face * 1.6
    if mySize + 1 >= threshold then score = score + 10 end
    if theirSize + 1 >= threshold then score = score + 8 end
    if face >= 5 then score = score + 3 end
    local diff = (BOT and BOT.difficultyOf and BOT.difficultyOf(magistrateColor)) or 'normal'
    if diff == 'easy' then
        return math.random() < 0.45 or score >= 12
    elseif diff == 'hard' then
        return score >= 6
    end
    return score >= 8 or math.random() < 0.25
end

function magistrateOfferConfiscation(pending)
    G.magistratePending = pending
    local mag = pending.magistrateColor
    logTo(mag, 'MAGISTRATE: '..pending.color..' paid to build '..(pending.distName ~= '' and pending.distName or 'a district')..'. Reveal the signed warrant to confiscate, or leave it face-down. Buttons, or type !seize / !pass.')
    logTo(pending.color, 'A warrant may apply to this paid build. Waiting for the Magistrate.')
    if isBot and isBot(mag) then
        local function decide()
            if not G.magistratePending then return end
            local take = magistrateBotShouldConfiscate(mag, G.magistratePending)
            if BOT and BOT.debug then
                BOT.debug(mag, 'magistrate confiscate', {name = take and 'seize' or 'pass', score = take and 1 or 0, reason = 'public district value'})
            end
            magistrateResolveConfiscation(take)
        end
        if BOT and BOT.instant then
            decide()
        else
            local delay = (BOT and BOT.thinkDelay and BOT.thinkDelay(mag, 0.6)) or 0.8
            Wait.time(decide, delay)
        end
    else
        showMagistrateConfiscatePicker(pending)
    end
    return true
end

function onDistrictBuilt(districtData)
    local color=districtData.color; local cost=districtData.cost or 0; local dtype=districtData.districtType or 'unique'

    if G.magistratePending then
        logTo(color, 'Wait for the Magistrate to reveal or leave the warrant face-down.')
        return false
    end

    -- Only the active player can build during the TURN phase
    if G.phase ~= 'TURN' then
        logTo(color, 'You can only build during the Turn phase.')
        return false
    end
    if color ~= G.currentColor then
        logTo(color, 'It is not your turn — you cannot build right now.')
        return false
    end

    -- Secret Vault cannot be placed in a city — keep it in hand until end of game
    if requireBlackmailResolved(color, 'building a district') then
        return false
    end

    local _distName = districtData.districtName or ''
    if _distName == 'Secret Vault' then
        logTo(color, 'SECRET VAULT: This card stays in your hand — it cannot be built. At the end of the game it reveals itself for +3 points.')
        return false
    end

    -- Monument cannot be built if the city already has 5 or more districts.
    if _distName == 'Monument' and monumentBlockedForCity(color) then
        logTo(color, 'MONUMENT: You cannot build the Monument if you already have 5 or more districts in your city.')
        return false
    end

    -- Wizard peek: block building borrowed cards until the player clicks Done.
    -- After Done, wizardPeeking is cleared and the chosen card can be built for free.
    if G.wizardPeeking and color == G.currentColor and G.wizardBorrowedGuids then
        local droppedGuid = districtData.droppedGuid
        if droppedGuid and contains(G.wizardBorrowedGuids, droppedGuid) then
            logTo(color, 'WIZARD: Drag your chosen card into your hand first, then press Done before building it.')
            return false
        end
    end
    -- Duplicate exemption: Wizard may build cards identical to ones already in their city.

    -- Must gather resources before building
    if not G.hasGathered and color == G.currentColor then
        logTo(color, 'You must gather resources (take gold or draw cards) before building a district!')
        return false
    end

    -- Witch cannot build during her initial turn (buildLimit=0 handles this),
    -- but the witchResuming flag additionally gives a clear message if somehow attempted
    if G.currentChar == GUID.witch and color == G.currentColor and not G.witchResuming then
        logTo(color, 'Witch cannot build during her initial turn! Use your Bewitch ability, then End Turn. You will build during the resume phase.')
        return false
    end

    -- Block building while Witch is on hold (has bewitched but resume not yet started)
    if G.witchOnHold and color == G.currentColor then
        logTo(color, 'Your turn is on hold — click End Turn. You will resume after the bewitched character takes their gather-only turn.')
        return false
    end

    -- Navigator: absolutely no building this turn
    if G.currentChar == GUID.navigator and color == G.currentColor then
        logTo(color, 'Navigator cannot build any districts this turn.')
        return false
    end

    -- Printed face value is used for cityScore / cityCosts / Basilica.
    -- Always start from the card's printed cost so humans, bots, and resumed
    -- Framework/Thieves' Den builds share one Factory discount path.
    local printedCost = cost
    local builtName = districtData.districtName or ''
    if builtName ~= '' and DISTRICT_DATA[builtName] then
        printedCost = DISTRICT_DATA[builtName][1]
        cost = printedCost
    end

    -- Apply Factory cost reductions for unique districts.
    -- Framework and Necropolis sacrifice bypass the gold payment entirely.
    if G.frameworkMode or G.necropolisMode then
        cost = 0
    elseif dtype == 'unique' then
        cost = adjustedBuildCost(color, dtype, cost)
    end

    -- Thieves' Den discount: player discarded cards to reduce the GOLD PAID,
    -- but the district still scores its full face value.
    local scoreValue = printedCost   -- face value used for cityScore / cityCosts
    local thievesPaid = false
    if (G.thievesDenDiscount or 0) > 0 then
        local disc = G.thievesDenDiscount
        thievesPaid = true
        cost = math.max(0, cost - disc)   -- reduced gold payment only
        G.thievesDenDiscount = 0
        logTo(color, "THIEVES' DEN discount applied: -"..disc..'g → cost now '..cost..'g.')
    end

    -- Duplicate district check: cannot build a district with the same name twice
    -- (unless the player has Quarry, which allows building any duplicate district)
    local distName = districtData.districtName or ''
    if distName ~= '' then
        G.cityNames = G.cityNames or {}
        G.cityNames[color] = G.cityNames[color] or {}
        if cityDistrictCount(color, distName) > 0 then
            local hasQuarry  = hasUnique and hasUnique(color,'Quarry')
            local isWizardTurn = (G.currentChar == GUID.wizard and color == G.currentColor)
            if not hasQuarry and not isWizardTurn then
                logTo(color, 'You already built '..distName..' — you cannot build the same district twice.')
                return false
            end
        end
    end

    -- Monument cannot be built if the city already has 5 or more districts.
    if distName == 'Monument' then
        local physical = 0
        if G.cityCosts and G.cityCosts[color] then
            physical = #G.cityCosts[color]
        elseif G.buildTypes and G.buildTypes[color] then
            for _, cnt in pairs(G.buildTypes[color]) do physical = physical + (cnt or 0) end
        end
        if physical >= 5 then
            logTo(color, 'MONUMENT: You cannot build the Monument if you already have 5 or more districts.')
            return false
        end
    end

    if color == G.currentColor and districtData.droppedGuid and distName ~= ''
       and hasUnique(color,'Framework') and not G.frameworkMode and not G.frameworkResume
       and not G.frameworkPendingBuild and distName ~= 'Necropolis'
       and ((G.buildCount or 0) < (G.buildLimit or 1) or distName == 'Stables'
            or (G.currentChar == GUID.wizard and (G.wizardFreeBuilds or 0) > 0)) then
        local canPayNormally = (G.gold[color] or 0) >= cost
        local faceValue = (DISTRICT_DATA[distName] and DISTRICT_DATA[distName][1]) or cost
        G.frameworkPendingBuild = {
            guid = districtData.droppedGuid,
            color = color,
            cost = cost,
            dtype = dtype,
            dname = distName,
            faceValue = faceValue,
        }
        G.targeting = 'framework_choice'
        setTargetPlayerPanelLayout('compact', 2)
        UI.setValue('txtTargetPrompt', 'FRAMEWORK: Destroy Framework to build '..distName..' for free?')
        for i = 1, 9 do
            local bid = 'btnPick'..i
            if i == 1 then
                UI.setAttribute(bid,'active','true')
                UI.setAttribute(bid,'text','🧱  Use Framework\nFree build')
                UI.setAttribute(bid,'color','white')
                UI.setAttribute(bid,'colors','#440077|#7733BB|#220044|#440077')
            elseif i == 2 then
                UI.setAttribute(bid,'active', canPayNormally and 'true' or 'false')
                UI.setAttribute(bid,'text','💰  Pay normally\n'..cost..'g')
                UI.setAttribute(bid,'color', canPayNormally and '#FFD700' or '#888888')
                UI.setAttribute(bid,'colors', canPayNormally and '#664400|#AA7700|#443300|#664400'
                                                          or '#444444|#666666|#222222|#444444')
            else
                UI.setAttribute(bid,'active','false')
            end
        end
        UI.setAttribute('pnlTarget','active','false')
        UI.setAttribute('pnlTargetPlayer','active','true')
        btn('btnAbility', false); btn('btnAbility2', false)
        return false
    end

    -- Cardinal borrow: if Cardinal can't afford, offer to borrow difference from a player
    if (G.gold[color] or 0) < cost and G.currentChar == GUID.cardinal and color == G.currentColor then
        local shortfall = cost - (G.gold[color] or 0)
        -- Count district cards in hand (not character cards)
        local handDistCards = 0
        pcall(function()
            local p = Player[color]; if not p then return end
            for _, hcard in ipairs(p.getHandObjects()) do
                local hn = hcard.getName() or ''
                if DISTRICT_DATA[hn] or DISTRICT_DATA[hn:match('^%s*(.-)%s*$')] then
                    handDistCards = handDistCards + 1
                end
            end
        end)
        if handDistCards >= shortfall then
            -- Enough cards to cover the borrow — store the pending build and ask who to borrow from
            G.cardinalPendingBuild = { cost=cost, dtype=dtype, distName=distName, shortfall=shortfall,
                                       droppedGuid=districtData.droppedGuid }
            showPlayerPicker('CARDINAL: Borrow '..shortfall..'g from which player? (you give them '..shortfall..' district card(s))', 'cardinal_target', true)
            return false  -- halt build; will resume after borrow
        else
            logTo(color, 'CARDINAL: Cannot afford '..distName..' (need '..cost..'g, have '..(G.gold[color] or 0)..'g, only '..handDistCards..' card(s) to give).')
            return false
        end
    end

    -- Afford check
    if (G.gold[color] or 0) < cost then
        debugLog(color..' cannot afford district (cost '..cost..', has '..(G.gold[color] or 0)..'g).')
        return false
    end

    -- Build limit: Wizard gets 1 free build (doesn't count toward limit), then normal limit applies.
    -- Framework only replaces the gold payment; the build still counts toward the limit.
    local buildCountBeforeAttempt = G.buildCount or 0
    local isFree = false
    if color == G.currentColor and G.currentChar == GUID.wizard
       and (G.wizardFreeBuilds or 0) > 0 then
        isFree = true
        G.wizardFreeBuilds = G.wizardFreeBuilds - 1
        logTo(color, 'WIZARD: Free build — does not count toward your build limit.')
    else
        -- Trader: trade districts do not count toward the building limit.
        local traderTradeFree = (G.currentChar == GUID.trader and dtype == 'trade')
        if not traderTradeFree then
            G.buildCount = (G.buildCount or 0) + 1
        end
        if (G.buildCount or 0) > (G.buildLimit or 1) then
            logTo(color, 'Build limit reached ('..tostring(G.buildLimit)..' this turn).')
            if not traderTradeFree then G.buildCount = G.buildCount - 1 end
            return false
        end
        if G.currentChar == GUID.trader and dtype ~= 'trade' and (G.buildCount or 0) > 1 then
            logTo(color, 'TRADER: You may build 1 non-trade district, plus any number of trade districts.')
            G.buildCount = G.buildCount - 1
            return false
        end
    end

    -- Stables: the turn it is built, it does not count toward the build limit
    if distName == 'Stables' and not isFree then
        G.buildCount = math.max(0, G.buildCount - 1)
        logTo(color, 'STABLES: This build did not count toward your build limit!')
    end

    takeGold(color, cost)

    -- Magistrate: first PAID build by the signed-warrant character may be confiscated.
    -- Unpaid Framework / Necropolis builds do not spend the warrant window (p. 15).
    if G.warrantedChar and G.currentChar == G.warrantedChar
       and not (G.warrantBuilds and G.warrantBuilds[color])
       and magistrateBuildWasPaid(cost, thievesPaid) then
        G.warrantBuilds = G.warrantBuilds or {}
        G.warrantBuilds[color] = true
        local magistrateColor = G.magistrateColor
        if magistrateColor and magistrateColor ~= color
           and not magistrateHasIdentical(magistrateColor, distName) then
            -- Monument still cannot enter a city that already has 5+ districts.
            if distName == 'Monument' and monumentBlockedForCity(magistrateColor) then
                logTo(magistrateColor, 'MONUMENT: You already have 5 or more districts, so you cannot confiscate the Monument.')
                logTo(color, 'The Magistrate could not confiscate Monument (5-district limit). You keep it.')
            else
                magistrateOfferConfiscation({
                    color = color,
                    magistrateColor = magistrateColor,
                    cost = cost,
                    dtype = dtype,
                    distName = distName,
                    scoreValue = scoreValue,
                    isFree = isFree,
                    buildCountBeforeAttempt = buildCountBeforeAttempt,
                    thievesPaid = thievesPaid,
                    districtData = districtData,
                })
                return true
            end
        end
        if magistrateColor and magistrateHasIdentical(magistrateColor, distName) then
            logTo(magistrateColor, 'MAGISTRATE: You already have '..distName..' — you cannot confiscate it. The warrant stays face-down.')
        end
    end
    return finishPaidDistrictBuild({
        color = color,
        cost = cost,
        dtype = dtype,
        distName = distName,
        scoreValue = scoreValue,
        districtData = districtData,
    })
end

function checkCityCompletion(color)
    if (G.citySize[color] or 0)>=cityThreshold() then
        if not G.completedFirst then
            G.completedFirst=color
            printToAll('🏰 '..color..' completed their city first!',{1,0.85,0})
            -- Play city-completion sound
            pcall(function()
                MusicPlayer.setCurrentAudioclip({
                    title = 'A city has been completed',
                    url   = 'https://steamusercontent-a.akamaihd.net/ugc/17229559286410266333/79F9AD2836D005100448539CF283AE3F4444CAD0/',
                })
                MusicPlayer.play()
            end)
        end
        G.gameOver=true
    end
end

-- ============================================================
--  END OF ROUND
-- ============================================================

function endRound()
    if G.resetting then return end
    if G.roundEnding then return end
    G.roundEnding = true
    G.turnAdvancePending = false
    clearTurnTimer()
    log('=== End of Round '..G.roundNumber..' ===')

    -- Re-stage all character cards into fixed slots instead of dropping them into a
    -- random center pile. The old pile-up could auto-stack cards into transient decks,
    -- which then caused null-key errors when the next selection phase tried to extract
    -- specific GUIDs back out of that stack.
    local charGuids = {}
    if G.gameCast then
        for _, guid in pairs(G.gameCast) do charGuids[guid] = true end
    end
    -- Also include any that were in chosenBy / chosenBy2
    for _, guid in pairs(G.chosenBy or {}) do charGuids[guid] = true end
    for _, guid in pairs(G.chosenBy2 or {}) do charGuids[guid] = true end

    local returnIdx = 0
    for _, o in ipairs(getAllObjects()) do
        pcall(function()
            local g = o.getGUID()
            if charGuids[g] then
                returnIdx = returnIdx + 1
                local idx = returnIdx
                Wait.time(function()
                    if G.resetting or G.phase == 'SETUP' then return end
                    pcall(function()
                        o.setRotation({0, 0, 180})  -- face-down while waiting for next round
                        liftThenPlace(o, charStagingPos(idx, -1), 0)
                    end)
                end, (idx-1)*0.08)
            end
        end)
    end
    -- If bewitched character was not in play (killed or not in cast), witch does not resume.
    if G.bewitchedChar and G.witchColor then
        local charName = CHAR_NAME[G.bewitchedChar] or '?'
        printToAll('🧙  Bewitched character ('..charName..') was not in play — Witch does not resume.',{0.7,0.5,1.0})
        G.bewitchedChar = nil
        G.witchColor    = nil
        G.witchOnHold   = false
    end
    -- Queen: if adjacent rank 4 was killed, pay 3g when that card is revealed at round end.
    for _, e in ipairs(G.turnOrder) do
        if e.rank == 4 and e.guid == G.killedChar then
            local card = obj(e.guid)
            if card then pcall(function() card.setRotation({0,0,0}) end) end
            printToAll('👑  Rank 4 — '..e.name..' ('..e.color..') was killed and is revealed at round end.', {1,0.9,0.4})
            for _, qc in ipairs(G.players) do
                local qGuid = (G.chosenBy and G.chosenBy[qc]) or nil
                local qGuid2 = (G.chosenBy2 and G.chosenBy2[qc]) or nil
                if qGuid == GUID.queen or qGuid2 == GUID.queen then
                    for i,p in ipairs(G.players) do
                        if p == qc then
                            local prev = G.players[((i-2) % G.playerCount) + 1]
                            local nextp = G.players[(i % G.playerCount) + 1]
                            if prev == e.color or nextp == e.color then
                                giveGold(qc, 3)
                                logTo(qc, 'QUEEN: Rank 4 was killed and revealed at round end. Gained 3g!')
                            end
                        end
                    end
                end
            end
        end
    end

    -- Crown auto-passes to rank 4 ONLY if nobody explicitly moved it this round.
    -- Emperor, King, Patrician, and !emperor chat command set G.crownMovedThisRound=true.
    if not G.crownMovedThisRound then
        for _,e in ipairs(G.turnOrder) do
            if e.rank==4 then
                if e.guid == GUID.emperor and e.guid == G.killedChar then
                    -- Killed Emperor reveals and gives the crown to a different player, not self.
                    G.emperorHeirColor = e.color
                    printToAll('👑  Killed Emperor ('..e.color..') must give the crown to a different player.', {1,0.9,0.4})
                    if isBot(e.color) then
                        local pick = nil
                        for _, c in ipairs(G.players) do
                            if c ~= e.color and c ~= (G.players[G.crownIndex]) then pick = c; break end
                        end
                        if not pick then
                            for _, c in ipairs(G.players) do if c ~= e.color then pick = c; break end end
                        end
                        if pick then
                            for i,c in ipairs(G.players) do if c == pick then G.crownIndex = i; break end end
                            G.crownMovedThisRound = true
                            moveCrown(pick); setCrownUI()
                            printToAll('👑  Killed Emperor bot gives the crown to '..pick..'.', {1,0.9,0.4})
                        end
                    else
                        G.currentColor = e.color -- picker helpers use currentColor for some UI paths
                        showPlayerPicker('EMPEROR (killed): Give crown to which player?', 'emperor_heir', false, G.players[G.crownIndex])
                        G.targeting = 'emperor_heir'
                        return
                    end
                else
                    for i,color in ipairs(G.players) do
                        if color==e.color then G.crownIndex=i; break end
                    end
                    debugLog('Crown passes to '..e.color..' ('..e.name..') — rank 4 auto-pass.')
                    moveCrown(e.color)
                end
                break
            end
        end
    else
        debugLog('Crown was moved explicitly this round — keeping current holder.')
    end
    finishEndRound()
end

function finishEndRound()
    G.crownMovedThisRound = false   -- reset for next round
    setCrownUI()
    if G.gameOver then Wait.time(endGame,1.5) else Wait.time(beginSelectionPhase,0.5) end
end

-- ============================================================
--  SCORING
-- ============================================================

function endGame()
    G.phase='END'; setPhaseUI('GAME OVER')
    log('=== GAME OVER — Calculating scores ===')

    local scores={}; local winner=nil; local highScore=-1; local winnerRank=-1
    local lastRevealRank = {}
    local lastRevealGuid = {}
    local playerOrder = {}
    -- Per-player score breakdown for scoreboard UI
    local scoreData = {}

    for idx, color in ipairs(G.players) do
        playerOrder[color] = idx
    end

    for _,color in ipairs(G.players) do
        local score = G.cityScore[color] or 0
        local bonuses = {}
        local baseScore = score

        -- ── Standard bonuses ─────────────────────────────
        local flex = optimizeFlexibleTypeScoring(color)
        local tc = flex.typeCount or 0
        if tc>=5 then score=score+3; table.insert(bonuses,'+3  All 5 district types') end
        if G.completedFirst==color then score=score+4; table.insert(bonuses,'+4  First completed city')
        elseif (G.citySize[color] or 0)>=cityThreshold() then score=score+2; table.insert(bonuses,'+2  Completed city') end

        -- ── Unique district bonus scoring ─────────────────
        local ub = G.uniqueBuilt and G.uniqueBuilt[color] or {}

        -- Artist: +1 per beautified district
        local beautifyCount = 0
        if G.beautified and G.beautified[color] then
            for _ in pairs(G.beautified[color]) do beautifyCount = beautifyCount + 1 end
        end
        if beautifyCount > 0 then table.insert(bonuses, '+'..beautifyCount..'  Beautified districts (Artist)') end

        -- Dragon Gate: +2 points
        if ub['Dragon Gate'] then score=score+2; table.insert(bonuses,'+2  Dragon Gate') end

        -- Ivory Tower: +5 if it is the ONLY unique district in the city
        -- Haunted Quarter counted as non-unique no longer counts as unique.
        if ub['Ivory Tower'] then
            local uniqueCount = flex.uniqueCount or 0
            if uniqueCount == 1 then
                score=score+5; table.insert(bonuses,'+5  Ivory Tower (only unique)')
            else
                table.insert(bonuses,'0   Ivory Tower (not only unique)')
            end
        end

        -- Wishing Well: +1 per unique district, including itself (2016 card text)
        if ub['Wishing Well'] then
            local ucount = flex.uniqueCount or 0
            score=score+ucount; table.insert(bonuses,'+'..ucount..'  Wishing Well ('..ucount..' uniques)')
        end

        -- Imperial Treasury: +1 per gold in stash
        if ub['Imperial Treasury'] then
            local g = G.gold[color] or 0
            score=score+g; table.insert(bonuses,'+'..g..'  Imperial Treasury ('..g..'g)')
        end

        -- Map Room: +1 per district card in hand (character cards excluded)
        if ub['Map Room'] then
            local dCount = 0
            forEachHandCardName(color, function(hn)
                if DISTRICT_DATA[hn] then
                    dCount = dCount + 1
                end
            end)
            score=score+dCount
            table.insert(bonuses,'+'..dCount..'  Map Room ('..dCount..' cards in hand)')
        end

        -- Museum: +1 per card tucked under it
        if ub['Museum'] then
            local mc = G.museumCards and G.museumCards[color] and #G.museumCards[color] or 0
            score=score+mc; table.insert(bonuses,'+'..mc..'  Museum ('..mc..' tucked cards)')
        end

        -- Monument has no empty-hand bonus; it only counts as 2 districts for completion.

        -- Statue: +5 if this player holds the crown
        if ub['Statue'] then
            local crownHolder = G.players[G.crownIndex]
            if crownHolder==color then score=score+5; table.insert(bonuses,'+5  Statue (has crown)') end
        end

        -- Capitol: +3 if 3+ districts of same type (Haunted Quarter may fill that type)
        if ub['Capitol'] then
            if (flex.maxSame or 0)>=3 then score=score+3; table.insert(bonuses,'+3  Capitol (3+ same type)') end
        end

        -- Secret Vault: +3 if held in hand at game end (it is never built into the city)
        local hasSecretVault = false
        forEachHandCardName(color, function(n)
            if n == 'Secret Vault' then hasSecretVault = true end
        end)
        if hasSecretVault then score=score+3; table.insert(bonuses,'+3  Secret Vault (revealed from hand)') end

        -- Basilica: +1 per odd-cost district
        if ub['Basilica'] then
            local oc = countOddCostDistricts(color)
            score=score+oc; table.insert(bonuses,'+'..oc..'  Basilica ('..oc..' odd-cost districts)')
        end

        scores[color]=score
        scoreData[color] = {score=score, base=baseScore, bonuses=bonuses}

        -- Print detailed breakdown to that player's private log
        logTo(color,'── FINAL SCORE: '..score..' pts ──')
        logTo(color,'  Base (districts): '..baseScore..'pts')
        for _,b in ipairs(bonuses) do logTo(color,'  '..b) end

        local g1 = G.chosenBy[color]
        local g2 = G.chosenBy2 and G.chosenBy2[color] or nil
        local r1 = revealedTiebreakRank(g1)
        local r2 = revealedTiebreakRank(g2)
        local lastRank = r1
        local lastGuid = (r1 > 0) and g1 or nil
        if r2 > r1 then
            lastRank = r2
            lastGuid = g2
        end
        lastRevealRank[color] = lastRank
        lastRevealGuid[color] = lastGuid
        scoreData[color].lastRank = lastRank
        scoreData[color].lastGuid = lastGuid
        if score>highScore or (score==highScore and lastRank>winnerRank) then
            highScore=score; winner=color; winnerRank=lastRank
        end
    end

    local tiedLeaders = {}
    for _, color in ipairs(G.players) do
        if scores[color] == highScore then
            table.insert(tiedLeaders, color)
        end
    end

    local tieBreakNote = nil
    if #tiedLeaders > 1 then
        local winningGuid = lastRevealGuid[winner]
        local winningName = winningGuid and CHAR_NAME[winningGuid] or ('rank '..tostring(winnerRank))
        tieBreakNote = 'Tie at '..highScore..' pts. '..winner..' wins the tiebreak because among the tied players, whoever revealed the highest-numbered character rank during the last round wins ('..winner..' revealed rank '..winnerRank..' - '..winningName..').'
    end

    -- One printToAll for the whole box: separate prints issued in the same frame
    -- can appear out of order in the console/chat.
    local boxLines = {
        '',
        '╔═══════════════════════════╗',
        '║       FINAL  SCORES       ║',
        '╠═══════════════════════════╣',
    }
    for _,color in ipairs(G.players) do
        table.insert(boxLines, '  '..color..':  '..scores[color]..' pts')
    end
    table.insert(boxLines, '╚═══════════════════════════╝')
    if tieBreakNote then table.insert(boxLines, tieBreakNote) end
    table.insert(boxLines, '🏆  WINNER:  '..winner..'  ('..highScore..' pts)')
    printToAll(table.concat(boxLines, '\n'),{1,0.9,0.3})
    if tieBreakNote then
        setStatus('🏆 Winner: '..winner..' — '..highScore..' pts (tiebreak: highest revealed rank)')
    else
        setStatus('🏆 Winner: '..winner..' — '..highScore..' pts')
    end
    setTurnUI('')

    -- ── Build scoreboard UI text ──────────────────────────────────
    -- Sort players by score, then by the last revealed rank from the final round.
    local sorted = {}
    for _,color in ipairs(G.players) do table.insert(sorted,color) end
    table.sort(sorted, function(a,b)
        if (scores[a] or 0) ~= (scores[b] or 0) then
            return (scores[a] or 0) > (scores[b] or 0)
        end
        if (lastRevealRank[a] or 0) ~= (lastRevealRank[b] or 0) then
            return (lastRevealRank[a] or 0) > (lastRevealRank[b] or 0)
        end
        return (playerOrder[a] or 999) < (playerOrder[b] or 999)
    end)

    local bodyLines = {}
    if tieBreakNote then
        table.insert(bodyLines, 'TIEBREAK: If players tie on points, the tied player who revealed the highest-numbered rank during the last round wins.')
        for _, color in ipairs(tiedLeaders) do
            local infoGuid = lastRevealGuid[color]
            local infoName = infoGuid and CHAR_NAME[infoGuid] or '?'
            table.insert(bodyLines, '  '..color..': rank '..(lastRevealRank[color] or 0)..' ('..infoName..')')
        end
        table.insert(bodyLines, '————————————————————————————————————————')
    end
    for rank_pos, color in ipairs(sorted) do
        local sd = scoreData[color]
        local medal = rank_pos==1 and '🥇' or rank_pos==2 and '🥈' or rank_pos==3 and '🥉' or '  '
        table.insert(bodyLines, medal..' '..color..'   TOTAL: '..sd.score..' pts')
        table.insert(bodyLines, '   Districts built: '..sd.base..'pts')
        for _,b in ipairs(sd.bonuses) do
            table.insert(bodyLines, '   '..b)
        end
        if rank_pos < #sorted then
            table.insert(bodyLines, '────────────────────────────────────────')
        end
    end

    if tieBreakNote then
        UI.setValue('txtScoreWinner', '🏆  Winner: '..winner..'  —  '..highScore..' pts (tiebreak)')
    else
        UI.setValue('txtScoreWinner', '🏆  Winner: '..winner..'  —  '..highScore..' pts')
    end
    UI.setValue('txtScoreBody', table.concat(bodyLines, '\n'))
    HUD.setDragShown('pnlScoreboard', true)

    -- Disable turn system on game end; restore setup panel for next game
    if setupHubShow then setupHubShow(true) else btn('setupPanel',true) end
    btn('btnStart',true)
    btn('btnReady', false); btn('btnGold', false); btn('btnDraw', false)
    btn('btnEnd', false); btn('btnAbility', false); btn('btnAbility2', false)
    btn('btnUniqueAbility', false); btn('btnDistrictLab', false)
    btn('btnDistrictMuseum', false); btn('btnDistrictArmory', false)
    btn('btnBotsToggle', false)
    UI.setAttribute('pnlBotsGame', 'active', 'false')
    UI.setAttribute('pnlTarget', 'active', 'false')
    UI.setAttribute('pnlTargetPlayer', 'active', 'false')
    if clearTurnTimer then pcall(clearTurnTimer) end
    UI.setValue('btnBotsToggle', '🤖  Manage Bots  v')
    UI.setValue('btnStart','↺  Play Again')
    G.starting = false
    G.phase='SETUP'
    if hudApply then pcall(hudApply) end
end

function onBtnCloseScore()
    HUD.setDragShown('pnlScoreboard', false)
end

function onBtnResetGame(player)
    if not player.host then
        logTo(player.color, 'Only the host can reset the table.')
        return
    end
    resetGameToSetupState()
    log('Game reset by host.')
end

-- TTS Lua cannot load a Workshop item by ID. This button guides the host through
-- Games → Workshop for a true fresh load (preferred over in-script Reset Table).
function onBtnReloadWorkshop(player)
    if not player or not player.host then
        logTo(player and player.color or 'White', 'Only the host can reload the Workshop mod.')
        return
    end
    HUD.setDragShown('pnlScoreboard', false)
    local name = 'Citadels (Scripted setup)'
    local id   = '2186767639'
    local url  = 'https://steamcommunity.com/sharedfiles/filedetails/?id='..id
    broadcastToAll(
        '↻  RELOAD FROM WORKSHOP\n'
        ..'1. Games → Workshop\n'
        ..'2. Search: citadels\n'
        ..'3. Open: '..name..' (id '..id..')\n'
        ..'4. Skip autosave — load the Workshop version fresh\n'
        ..url,
        {0.4, 0.75, 1.0}
    )
    printToAll(
        '[Citadels] Host: reload "'..name..'" from Workshop for a clean game. '
        ..'In-script Reset Table is only a soft reset.',
        {0.7, 0.85, 1.0}
    )
    -- Notebook reminder for the host
    upsertNotebookTab(
        'Reload Workshop',
        'Fresh reload path:\n'
            ..'Games → Workshop → search "citadels"\n'
            ..'Load: '..name..'\n'
            ..'Workshop id: '..id..'\n'
            ..url..'\n\n'
            ..'Skip autosave when prompted.',
        (player and player.color) or 'Grey'
    )
    log('Workshop reload instructions shown by host.')
end

-- ── Minimize / restore: Character Setup panel ────────────────────────────
-- Hides the full panel and shows a compact tab in the bottom-left corner.
function onBtnMinimizeSetup(player)
    HUD.setupMinimized = not HUD.setupMinimized
    if HUD.setupMinimized then
        HUD.setDragShown('setupPanel', false)
        HUD.setDragShown('pnlSetupTab', true)
    else
        HUD.setDragShown('setupPanel', true)
        HUD.setDragShown('pnlSetupTab', false)
        if setupHubApplyTab then setupHubApplyTab() end
    end
end

function onBtnMinimizeUq(player)
    HUD.setupTab = 'uniques'
    HUD.setupMinimized = false
    HUD.setDragShown('setupPanel', true)
    HUD.setDragShown('pnlSetupTab', false)
    HUD.setDragShown('pnlUqTab', false)
    if setupHubApplyTab then setupHubApplyTab() end
end

-- ============================================================
--  DISTRICT CARD SCRIPT  — NO LONGER NEEDED
--  All district drops are now handled centrally via onObjectDrop
--  in the Global script using the DISTRICT_DATA lookup table.
--  You do NOT need to paste any script into individual district cards.
-- ============================================================
--[[  (kept for reference only — this code is not used)

cardCost = 3        -- building cost in gold
cardType = 'noble'  -- noble | military | religious | trade | unique
-- cardName should be set to self.getName() for unique districts so scoring works.
-- For non-unique districts this can be left blank.

function onDrop(player_color)
    -- Only trigger building when dropped face-up on the TABLE, not inside a hand zone.
    -- Note: this script is no longer used — drops are handled centrally in Global onObjectDrop.
    -- self.isHandObject() would be valid here but the script is inactive.

    -- Ignore face-down drops (card being passed, not played).
    local rot = self.getRotation()
    local faceDown = (math.abs(rot.z - 180) < 45 or math.abs(rot.z + 180) < 45)
    if faceDown then return end

    local result = Global.call('onDistrictBuilt', {
        color        = player_color,
        cost         = cardCost,
        districtType = cardType,
        districtName = self.getName(),  -- used for unique district ability tracking
    })
    if not result then
        -- Can't build: flip back face-down and return to hand
        self.flip()
    end
end

--]]

-- ============================================================
--  TTS CALLBACKS
-- ============================================================

-- ============================================================
--  GOLD DROP CORRECTION
--  Dropping a Gold coin near any player's area credits that player's count.
--  This lets players fix mistakes without needing a command.
-- ============================================================
function onObjectDrop(player_color, dropped_object)
    if G.resetting then return end
    -- Pool character card during selection: offer the confirm popup. Character
    -- cards are never districts or gold, so nothing below applies to them.
    if G.phase == 'SELECTION' and selectionPopupOnDrop
       and selectionPopupOnDrop(player_color, dropped_object) then return end
    -- Beautify markers are not spendable gold. If one gets bumped, snap it back.
    if dropped_object.getName() == 'Beautify Gold' then
        local guid = dropped_object.getGUID()
        local meta = G.beautifyCoinMeta and G.beautifyCoinMeta[guid]
        if meta then syncBeautifyCoin(meta.color, meta.districtName, 0.05) end
        return
    end
    -- ── District card: handle building centrally (no card script needed) ──
    local dname = dropped_object.getName()
    if not dname or dname == '' then return end  -- nil-guard: unnamed objects can't be districts
    -- Try exact match first, then strip any trailing/leading whitespace
    local ddata = DISTRICT_DATA[dname] or DISTRICT_DATA[dname:match('^%s*(.-)%s*$')]
    if ddata then
        -- Beautified districts are already built. Re-seat the attached marker and stop.
        for ownerColor, marks in pairs(G.beautifyCoins or {}) do
            if marks and marks[dname] then
                local ownerPos = PLAYER_POS[ownerColor]
                local dropPos = dropped_object.getPosition()
                if ownerPos and math.sqrt((dropPos.x-ownerPos.x)^2+(dropPos.z-ownerPos.z)^2) < 25 then
                    syncBeautifyCoin(ownerColor, dname, 0.05)
                    return
                end
            end
        end
        -- Bots handle their own builds via explicit onDistrictBuilt calls in botBuildAndEnd.
        -- Suppress onObjectDrop for bot colors (and script-driven "" drops) to prevent
        -- double-builds and deck.deal placement false triggers.
        if isBot(player_color) or player_color == '' then return end
        -- If a borrow/intercept picker is active, ignore table-drop events for this card
        -- to prevent the face-up card settling on the table from triggering a second build.
        if G.cardinalPendingBuild or G.cardinalCardTarget or G.cardinalBuildResuming then return end
        if G.magistratePending then return end
        -- Card was already built by the Cardinal borrow flow — ignore all future drops for it
        if G.cardinalBuiltGuids and G.cardinalBuiltGuids[dropped_object.getGUID()] then return end
        -- Tucked Museum cards cannot be built — they are permanently assigned to the Museum
        do
            local droppedGuid = dropped_object.getGUID()
            for _, c in ipairs(G.players or {}) do
                local pile = G.museumCards and G.museumCards[c]
                if pile then
                    for _, g in ipairs(pile) do
                        if g == droppedGuid then
                            logTo(player_color, 'That card is tucked under the Museum and cannot be built.')
                            dropped_object.flip()
                            return
                        end
                    end
                end
            end
        end
        -- Block building while Witch is on hold (has bewitched but not yet resumed)
        if G.witchOnHold and player_color == G.witchColor then
            logTo(player_color, 'You cannot build while your turn is on hold — End Turn and wait for the bewitched character.')
            return
        end
        -- Detect if the card landed inside a hand zone by position.
        -- Seat positions: top/bottom at abs(z)≈27-28, side at abs(x)≈46.
        -- Hand zones extend just beyond those — use 30 (Z) and 48 (X) as thresholds
        -- so legitimate drops anywhere on the table surface are never mis-flagged.
        local pos = dropped_object.getPosition()
        local HAND_ZONE_Z = 30   -- Green sits at z=28.21; 30 clears it safely
        local HAND_ZONE_X = 48   -- Side players sit at x≈±46; 48 clears them safely
        local guid = dropped_object.getGUID()
        G.cardFromHand = G.cardFromHand or {}
        -- Seer returns can be dropped straight into another player's hand zone.
        -- Handle that before the generic hand-zone early-return marks the card
        -- as "from hand" and swallows the drop without decrementing the counter.
        if tryHandleSeerReturn(player_color, dropped_object, pos, guid) then return end
        if math.abs(pos.z) > HAND_ZONE_Z or math.abs(pos.x) > HAND_ZONE_X then
            -- Dropped back into a hand zone — mark as from-hand so the next
            -- time it is pulled out we will still require an explicit table drop.
            G.cardFromHand[guid] = true
            return
        end

        -- ── Seer card-return detection ──
        -- seerMustReturn > 0 means the Seer owes a card back to each other player.
        -- Detect a drop near ANY other player's area and route the card to their hand zone.
        if tryHandleSeerReturn(player_color, dropped_object, pos, guid) then return end
        if (G.seerMustReturn or 0) > 0 and G.phase == 'TURN' and player_color == G.currentColor
           and G.currentChar == GUID.seer then
            for _, otherColor in ipairs(G.players) do
                if otherColor ~= player_color then
                    local op = PLAYER_POS[otherColor]
                    local hp = HAND_POS[otherColor]
                    -- Accept drop in the player's general area or directly in their hand zone
                    local nearArea = op and math.sqrt((pos.x-op.x)^2+(pos.z-op.z)^2) < 20
                    local nearHand = hp and math.sqrt((pos.x-hp.x)^2+(pos.z-hp.z)^2) < 18
                    if nearArea or nearHand then
                            -- Card dropped near this player — route to their hand zone
                            if hp then
                                local faceZ = (G.bots and G.bots[otherColor]) and 0 or 180
                                pcall(function()
                                    dropped_object.setRotation({0,0,faceZ})
                                    dropped_object.setPosition({x=hp.x, y=hp.y+4, z=hp.z})
                                    Wait.time(function()
                                        pcall(function() dropped_object.setPosition(hp) end)
                                    end, 0.1)
                                end)
                            end
                            G.seerMustReturn = G.seerMustReturn - 1
                            if G.seerMustReturn > 0 then
                                logTo(player_color, 'SEER: Card returned to '..otherColor..'. '..G.seerMustReturn..' more card(s) to return.')
                            else
                                logTo(player_color, 'SEER: All cards returned. You may now End Turn.')
                                scheduleAutoEndTurnCheck(player_color, 0.15)
                            end
                            return
                    end
                end
            end
        end

        -- ── Discard-back detection (before cardFromHand guard, any orientation) ──
        -- mustDiscard > 0 means the player owes a card back to the deck.
        -- Cards from hand are face-up in TTS, so we check proximity NOT orientation.
        -- This must run before the cardFromHand guard or the flag swallows the drop.
        if G.labPending and not G.labPendingDiscarded and G.phase == 'TURN' and player_color == G.currentColor then
            local deck = getObjectFromGUID(GUID.districtCards)
            if deck then
                local dp = deck.getPosition()
                local distToDeck = math.sqrt((pos.x-dp.x)^2+(pos.z-dp.z)^2)
                if distToDeck < 10 then
                    G.cardFromHand[guid] = nil
                    G.labPendingDiscarded = true
                    G.labPendingCardName  = dname
                    discardToBottom(dropped_object)
                    logTo(player_color, 'LABORATORY: '..dname..' staged for discard. Click the Laboratory button again to gain 2 gold.')
                    refreshUniqueAbilityButton(player_color)
                    return
                end
            end
        end

        if (G.mustDiscard or 0) > 0 and G.phase == 'TURN' and player_color == G.currentColor then
            local deck = getObjectFromGUID(GUID.districtCards)
            if deck then
                local dp = deck.getPosition()
                local distToDeck = math.sqrt((pos.x-dp.x)^2+(pos.z-dp.z)^2)
                if distToDeck < 10 then
                    G.cardFromHand[guid] = nil
                    discardToBottom(dropped_object)
                    G.mustDiscard = G.mustDiscard - 1
                    if G.mustDiscard > 0 then
                        if G.mustDiscardShuffle then
                            logTo(player_color, 'Card returned to deck. Still need to return '..G.mustDiscard..' more card(s).')
                        else
                            logTo(player_color, 'Card returned to bottom of deck. Still need to discard '..G.mustDiscard..' more card(s).')
                        end
                    else
                        local shouldShuffle = G.mustDiscardShuffle
                        G.mustDiscardShuffle = false
                        local function finishPendingDiscards()
                            if G.witchPendingResume then
                                G.witchPendingResume = false
                                local eW = G.turnOrder[G.turnStep]
                                if eW and G.witchColor then
                                    logTo(player_color, shouldShuffle and 'Scholar returns complete. Witch resumes now.' or 'Discard complete. Witch resumes now.')
                                    Wait.time(function() resumeWitchTurn(eW) end, 0.6)
                                end
                            else
                                if shouldShuffle then
                                    logTo(player_color, 'SCHOLAR: All returned cards have been shuffled back into the district deck. You may now End Turn.')
                                else
                                    logTo(player_color, 'Card returned to bottom of deck. You may now End Turn.')
                                end
                                scheduleAutoEndTurnCheck(player_color, 0.15)
                            end
                        end
                        if shouldShuffle then
                            Wait.time(function()
                                local dd = findDistrictDeck()
                                if dd then pcall(function() dd.shuffle() end) end
                                finishPendingDiscards()
                            end, 0.4)
                        else
                            finishPendingDiscards()
                        end
                    end
                    return
                end
            end
        end

        -- If the card just came from a hand zone, clear the flag and allow
        -- the build to proceed — dropping on the table IS the deliberate intent.
        -- (Dropping back into a hand zone is already caught by the zone-boundary
        --  check above, so no extra guard is needed here.)
        if G.cardFromHand[guid] then
            G.cardFromHand[guid] = nil
        end

        -- Ignore face-down drops that are not near the deck (being passed around)
        local rot = dropped_object.getRotation()
        local faceDown = (math.abs(rot.z - 180) < 45 or math.abs(rot.z + 180) < 45)
        if faceDown then return end

        -- Position guard: card must be dropped in the current player's own area.
        -- Find which player's seat is closest to the drop position.
        if G.phase == 'TURN' then
            local nearestColor, nearestDist = nil, math.huge
            for _, c in ipairs(G.players or {}) do
                local pp = PLAYER_POS[c]
                if pp then
                    local d = math.sqrt((pos.x-pp.x)^2+(pos.z-pp.z)^2)
                    if d < nearestDist then nearestColor = c; nearestDist = d end
                end
            end
            if nearestColor and nearestColor ~= player_color then
                logTo(player_color, 'Build rejected: drop the card near your own area, not '..nearestColor.."'s.")
                dropped_object.flip()
                return
            end
        end

        local buildCost = ddata[1]
        local buildType = ddata[2]

        -- Necropolis intercept: when player drops Necropolis, offer to sacrifice a city
        -- district instead of paying the 5g cost.
        if dname == 'Necropolis'
           and G.phase == 'TURN'
           and player_color == G.currentColor
           and (G.necropolisUsed ~= true)
        then
            local available = {}
            for name,_ in pairs(G.cityNames[player_color] or {}) do
                if name ~= 'Necropolis' then table.insert(available, name) end
            end
            table.sort(available)
            if #available > 0 then
                -- Save pending build so sacrifice handler can resume it
                G.necropolisPendingBuild = {
                    guid  = dropped_object.getGUID(),
                    color = player_color,
                    cost  = buildCost,
                    dtype = buildType,
                    dname = dname,
                }
                G.necropolisPickList = available
                G.targeting = 'necropolis_sacrifice'
                -- Build named buttons for each sacrificeable district + a "Pay normally" option
                local maxSlot = math.min(#available, 7)  -- leave slot 8 for "Pay normally"
                UI.setValue('txtTargetPrompt','NECROPOLIS: Sacrifice a district (free) or pay '..buildCost..'g?')
                for i=1,9 do
                    local bid = 'btnPick'..i
                    if i <= maxSlot then
                        local nm = available[i]
                        local dd = DISTRICT_DATA[nm] or {0,'unknown'}
                        UI.setAttribute(bid,'active','true')
                        UI.setAttribute(bid,'text', nm..' ('..dd[1]..'g)')
                        UI.setAttribute(bid,'color','#CC88FF')
                        UI.setAttribute(bid,'colors','#440077|#7733BB|#220044|#440077')
                    elseif i == maxSlot + 1 then
                        UI.setAttribute(bid,'active','true')
                        UI.setAttribute(bid,'text','💰 Pay '..buildCost..'g normally')
                        UI.setAttribute(bid,'color','#FFD700')
                        UI.setAttribute(bid,'colors','#664400|#AA7700|#443300|#664400')
                    else
                        UI.setAttribute(bid,'active','false')
                    end
                end
                UI.setAttribute('pnlTarget','active','false')
                UI.setAttribute('pnlTargetPlayer','active','true')
                return  -- leave card in city area; build resumes after picker
            end
            -- No districts to sacrifice — fall through to normal 5g build
        end

        -- Thieves' Den intercept: if the player owns Thieves' Den,
        -- can't afford with gold alone, but has cards that could cover the gap,
        -- pause the build and ask how many cards to discard.
        if G.phase == 'TURN'
           and player_color == G.currentColor
           and dname == "Thieves' Den"
           and (G.thievesDenDiscount or 0) == 0   -- not already set
        then
            -- Effective cost after other discounts (Quarry/Factory)
            local effCost = buildCost
            if buildType == 'unique' then
                effCost = adjustedBuildCost(player_color, buildType, buildCost)
            end
            local haveGold = G.gold[player_color] or 0
            if haveGold < effCost then
                -- How many cards does the player have in hand?
                local handSize = 0
                pcall(function()
                    local hobj = Player[player_color]
                    if hobj then handSize = #hobj.getHandObjects() end
                end)
                local goldGap   = effCost - haveGold          -- gold deficit
                local maxDiscard = math.min(handSize, effCost) -- can't discard more than cost
                if maxDiscard >= goldGap then
                    -- Save pending build so we can resume after picker
                    G.thievesDenPendingBuild = {
                        guid     = dropped_object.getGUID(),
                        color    = player_color,
                        cost     = buildCost,
                        dtype    = buildType,
                        dname    = dname,
                    }
                    G.thievesDenGoldGap       = goldGap
                    G.thievesDenSelectedCards = {}
                    G.thievesDenPending       = maxDiscard
                    showThievesDenPicker()
                    -- Leave the card face-up where it is; build will proceed after picker
                    return
                end
                -- Not enough cards either — fall through to normal build (which will fail & flip)
            end
        end

        -- Ensure card is face-up before registering the build
        pcall(function() dropped_object.setRotation({0, dropped_object.getRotation().y, 0}) end)

        local result = onDistrictBuilt({
            color        = player_color,
            cost         = buildCost,
            districtType = buildType,
            districtName = dname,
            droppedGuid  = dropped_object.getGUID(),
        })
        if result then
            -- If this was one of the Wizard's borrowed cards, mark it as handled
            -- so the Done button doesn't try to return it to the target.
            if G.wizardBorrowedGuids then
                local builtGuid = dropped_object.getGUID()
                removeValue(G.wizardBorrowedGuids, builtGuid)
            end
        end
        if not result then
            -- Can't build: flip the card back face-down, UNLESS a borrow/sacrifice
            -- intercept is pending (Cardinal, Necropolis, Thieves' Den) — in those
            -- cases the card must stay face-up so the resumed build can find it.
            if not G.cardinalPendingBuild
               and not G.frameworkPendingBuild
               and not G.necropolisPendingBuild
               and not G.thievesDenPendingBuild
               and not G.magistratePending then
                dropped_object.flip()
            end
        end
        return
    end

    -- ── Gold coin correction ──────────────────────────────────────────────────
    if dropped_object.getName() ~= 'Gold' then return end
    if not G.players or #G.players == 0 then return end

    local guid = dropped_object.getGUID()

    -- Coins locked by script (e.g. Artist beautify placed on a district card) must not
    -- be re-credited to the player when setPositionSmooth fires onObjectDrop.
    if G.lockedCoins and G.lockedCoins[guid] then return end

    local now  = os.time()
    G.recentDrops    = G.recentDrops    or {}
    G.coinPickedFrom = G.coinPickedFrom or {}

    -- Cooldown: ignore drops within 2 seconds of last credit for this coin
    if G.recentDrops[guid] and (now - G.recentDrops[guid]) < 2 then return end

    local p = dropped_object.getPosition()
    local CREDIT_RADIUS = 12

    -- Find nearest player area to drop position
    local nearest, nearestDist = nil, CREDIT_RADIUS + 1
    for _, color in ipairs(G.players) do
        local pp = PLAYER_POS[color]
        if pp then
            local dist = math.sqrt((p.x-pp.x)^2+(p.z-pp.z)^2)
            if dist < nearestDist then nearest = color; nearestDist = dist end
        end
    end

    -- Check if dropped near bowl
    local bp = bowlPos()
    local distToBowl = math.sqrt((p.x-bp.x)^2+(p.z-bp.z)^2)
    local nearBowl = distToBowl <= (BOWL_RADIUS + 4)

    local fromPlayer = G.coinPickedFrom[guid]  -- which player area it was picked from
    G.coinPickedFrom[guid] = nil               -- consume the pickup record

    if nearest then
        -- Coin dropped in a player area
        if fromPlayer == nearest then
            -- Same player area — no change, just moving within their pile
            return
        elseif fromPlayer then
            -- Moved from one player to another
            G.gold[fromPlayer] = math.max(0, (G.gold[fromPlayer] or 0) - 1)
            G.gold[nearest]    = (G.gold[nearest] or 0) + 1
            G.recentDrops[guid] = now
            updateGoldUI()
            notifyAbbotGoldChanged()
            logTo(player_color, 'Gold: -1g '..fromPlayer..' → +1g '..nearest..
                  '. ('..fromPlayer..': '..(G.gold[fromPlayer])..'g, '..nearest..': '..(G.gold[nearest])..'g)')
        else
            -- Fresh from bowl or unknown — credit nearest player
            G.gold[nearest] = (G.gold[nearest] or 0) + 1
            G.recentDrops[guid] = now
            updateGoldUI()
            notifyAbbotGoldChanged()
            logTo(player_color, '+1g to '..nearest..'. Total: '..G.gold[nearest]..'g')
        end
    elseif nearBowl then
        -- Returned to bowl
        if fromPlayer then
            G.gold[fromPlayer] = math.max(0, (G.gold[fromPlayer] or 0) - 1)
            G.recentDrops[guid] = now
            updateGoldUI()
            notifyAbbotGoldChanged()
            logTo(player_color, '-1g from '..fromPlayer..' (returned to bowl). Total: '..G.gold[fromPlayer]..'g')
        end
    end
end

-- Called when a gold coin leaves a player's area (picked up from their zone).
-- We DON'T deduct gold here because the player might just be moving it within their area.
-- Deduction only happens when the coin lands somewhere new (onObjectDrop handles that).
function onObjectPickUp(player_color, picked_up_object)
    if G.resetting then return end
    if not player_color or player_color == '' then return end
    local name = picked_up_object.getName()
    local guid = picked_up_object.getGUID()

    -- Beautify markers should stay attached to their district until that district is destroyed.
    if name == 'Beautify Gold' then
        local meta = G.beautifyCoinMeta and G.beautifyCoinMeta[guid]
        if meta then syncBeautifyCoin(meta.color, meta.districtName, 0.2) end
        return
    end

    -- Track which player area this gold coin was picked up from
    if name == 'Gold' then
        if not G.players or #G.players == 0 then return end
        G.recentDrops = G.recentDrops or {}
        G.recentDrops[guid] = nil  -- clear cooldown so re-drop registers
        -- If this was a locked beautify coin, unlock it now that a player grabbed it
        if G.lockedCoins and G.lockedCoins[guid] then
            G.lockedCoins[guid] = nil
        end
        local p = picked_up_object.getPosition()
        G.coinPickedFrom = G.coinPickedFrom or {}
        -- Check if it was in a player area
        local CREDIT_RADIUS = 12
        for _, color in ipairs(G.players) do
            local pp = PLAYER_POS[color]
            if pp then
                local dist = math.sqrt((p.x-pp.x)^2+(p.z-pp.z)^2)
                if dist <= CREDIT_RADIUS then
                    G.coinPickedFrom[guid] = color
                    return
                end
            end
        end
        -- Not from a player area (came from bowl or elsewhere)
        G.coinPickedFrom[guid] = nil
    end

    -- Track district cards being picked up from hand zones so we can
    -- ignore the first drop (which may land mid-table while player is still deciding).
    if DISTRICT_DATA and DISTRICT_DATA[name] then
        G.cardFromHand = G.cardFromHand or {}
        -- We can't call isHandObject() here either, but we can check position.
        -- Hand zones are at abs(x or z) > 28.
        local p = picked_up_object.getPosition()
        -- Match onObjectDrop thresholds: Z>30 for top/bottom, X>48 for sides.
        if math.abs(p.z) > 30 or math.abs(p.x) > 48 then
            G.cardFromHand[guid] = true
        else
            G.cardFromHand[guid] = nil
        end
    end
end


-- ============================================================
--  BOT BRAIN  (global BOT table — no new main-chunk locals)
--
--  NO-CHEAT RULE (all difficulties):
--  A bot may only use information a human in that seat would have:
--    * its own hand
--    * public cities, gold counts, and hand sizes
--    * face-up character discards
--    * characters it personally saw in the draft pool
--    * what has been revealed this round (called characters, kills, etc.)
--  A bot must NEVER read:
--    * other players' hands (except when a character ability legally
--      reveals that hand: Wizard peek, Seer take, Spy, Emperor taking a card)
--    * face-down character discards
--    * other players' unrevealed character picks (G.chosenBy / chosenBy2)
--  Targeting therefore scores RANKS from public board state, not owners.
-- ============================================================
BOT = BOT or {}
BOT.COLORS = BOT.COLORS or {'Red','Green','Blue','White','Pink','Yellow','Orange','Purple'}
BOT.LETTER = BOT.LETTER or {
    Red='R', Green='G', Blue='B', White='W', Pink='P', Yellow='Y', Orange='O', Purple='U',
}
BOT.PROFILES = {
    easy = {
        temp=1.85, blunder=0.25, forgetAbility=0.22, forgetUnique=0.28,
        thinkMin=0.60, thinkMax=1.35, hardThink=0.35, label='Easy',
    },
    normal = {
        temp=0.90, blunder=0.08, forgetAbility=0.06, forgetUnique=0.08,
        thinkMin=0.75, thinkMax=1.70, hardThink=0.45, label='Normal',
    },
    hard = {
        temp=0.32, blunder=0.02, forgetAbility=0.00, forgetUnique=0.02,
        thinkMin=0.90, thinkMax=2.00, hardThink=0.55, label='Hard',
    },
}
BOT.FLAVOR = {
    'The crown looks heavy today.',
    'A quiet district is a safe district.',
    'Gold first, glory later.',
    'I have a feeling about this card.',
    'The city grows, one stone at a time.',
    'Let them wonder what I picked.',
    'Patience. The last district wins the race.',
    'A merchant never rushes a bargain.',
}

function BOT.gameState()
    return G
end

function BOT.normalizeDiff(value)
    value = tostring(value or ''):lower()
    if value == 'easy' or value == 'hard' or value == 'normal' then return value end
    return 'normal'
end

function BOT.defaultDifficulty()
    return BOT.normalizeDiff(G.botDefaultDifficulty or 'normal')
end

function BOT.difficultyOf(color)
    G.botDifficulty = G.botDifficulty or {}
    local override = color and G.botDifficulty[color]
    if override then return BOT.normalizeDiff(override) end
    return BOT.defaultDifficulty()
end

function BOT.profile(color)
    return BOT.PROFILES[BOT.difficultyOf(color)] or BOT.PROFILES.normal
end

function BOT.diffLabel(color)
    local p = BOT.profile(color)
    return p.label or 'Normal'
end

function BOT.shortDiff(diff)
    diff = BOT.normalizeDiff(diff)
    if diff == 'easy' then return 'E' end
    if diff == 'hard' then return 'H' end
    return 'N'
end

function BOT.debug(color, decision, option)
    if not G.debugMode then return end
    local score = option and option.score
    local reason = option and option.reason or ''
    local name = option and (option.label or option.name or option.rank or option.color) or '?'
    local scoreTxt = score and string.format('%.1f', score) or '?'
    print(string.format('[BOT DBG] %s(%s) %s %s (score %s; %s)',
        tostring(color), BOT.diffLabel(color), tostring(decision), tostring(name), scoreTxt, tostring(reason)))
end

function BOT.pick(color, options, decision)
    if not options or #options == 0 then return nil end
    local prof = BOT.profile(color)
    if #options > 1 and math.random() < (prof.blunder or 0) then
        local pick = options[math.random(#options)]
        pick = pick or options[1]
        BOT.debug(color, decision..' [blunder]', pick)
        return pick
    end
    local maxS = -math.huge
    for _, opt in ipairs(options) do
        if (opt.score or 0) > maxS then maxS = opt.score or 0 end
    end
    local temp = math.max(0.08, prof.temp or 1)
    local sum = 0
    for _, opt in ipairs(options) do
        opt._w = math.exp(((opt.score or 0) - maxS) / temp)
        sum = sum + opt._w
    end
    local roll = math.random() * sum
    local acc = 0
    local chosen = options[#options]
    for _, opt in ipairs(options) do
        acc = acc + (opt._w or 0)
        if roll <= acc then chosen = opt; break end
    end
    BOT.debug(color, decision, chosen)
    return chosen
end

function BOT.thinkDelay(color, hardness)
    if BOT.instant then return 0 end
    local prof = BOT.profile(color)
    local lo = prof.thinkMin or 0.6
    local hi = prof.thinkMax or 2.0
    local t = lo + math.random() * (hi - lo)
    if hardness and hardness > 0 then
        t = t + (prof.hardThink or 0.4) * math.min(1, hardness)
    end
    if t < 0.6 then t = 0.6 end
    if t > 2.0 then t = 2.0 end
    return t
end

function BOT.maybeFlavor(color)
    if not G.botFlavorChat then return end
    if math.random() >= 0.09 then return end
    local line = BOT.FLAVOR[math.random(#BOT.FLAVOR)]
    printToAll('🤖  '..tostring(color)..': "'..line..'"', {0.75, 0.82, 1.0})
end

function BOT.handSize(color)
    if BOT.simHands and BOT.simHands[color] then return #BOT.simHands[color] end
    local n = 0
    pcall(function()
        local p = Player[color]
        if p then n = #(p.getHandObjects() or {}) end
    end)
    return n
end

function BOT.ownHand(color)
    if BOT.simHands and BOT.simHands[color] then return BOT.simHands[color] end
    local hand = {}
    pcall(function()
        local p = Player[color]
        if not p then return end
        for _, c in ipairs(p.getHandObjects() or {}) do
            local n = c.getName() or ''
            local d = DISTRICT_DATA[n]
            if d then table.insert(hand, {name=n, cost=d[1], dtype=d[2], obj=c}) end
        end
    end)
    return hand
end

function BOT.publicLeader(exclude)
    local best, bestSize, bestScore, bestGold = nil, -1, -1, -1
    for _, c in ipairs(G.players or {}) do
        if c ~= exclude then
            local size = G.citySize[c] or 0
            local score = G.cityScore[c] or 0
            local gold = G.gold[c] or 0
            if size > bestSize or (size == bestSize and score > bestScore)
               or (size == bestSize and score == bestScore and gold > bestGold) then
                best, bestSize, bestScore, bestGold = c, size, score, gold
            end
        end
    end
    return best, bestSize, bestScore
end

function BOT.richest(exclude)
    local best, bestG = nil, -1
    for _, c in ipairs(G.players or {}) do
        if c ~= exclude and (G.gold[c] or 0) > bestG then
            best, bestG = c, G.gold[c] or 0
        end
    end
    return best, bestG
end

function BOT.colorVariety(color)
    -- Public city types only. Haunted Quarter is assigned the way end-game scoring would.
    if optimizeFlexibleTypeScoring then
        local flex = optimizeFlexibleTypeScoring(color)
        return flex.typeCount or 0
    end
    local n = 0
    local types = G.cityTypes and G.cityTypes[color]
    if types then
        for _, dtype in ipairs({'noble','religious','trade','military','unique'}) do
            if types[dtype] then n = n + 1 end
        end
    end
    return n
end

function BOT.missingTypes(color)
    local missing = {}
    local types = (G.cityTypes and G.cityTypes[color]) or {}
    for _, dtype in ipairs({'noble','religious','trade','military','unique'}) do
        if not types[dtype] then missing[dtype] = true end
    end
    return missing
end

function BOT.characterFit(playerColor, guid)
    local score = 0
    local citySize = G.citySize[playerColor] or 0
    local gold = G.gold[playerColor] or 0
    local handSize = BOT.handSize(playerColor)
    local threshold = cityThreshold()
    local nearFinish = citySize >= threshold - 1
    local closeFinish = citySize >= threshold - 2
    local rank = CHAR_RANK[guid] or 0
    local inc = 0
    if incomeForChar then inc = incomeForChar(guid, playerColor) or 0 end

    score = score + inc * 1.7
    if guid == GUID.merchant then score = score + 1.3 end
    if guid == GUID.architect then
        score = score + gold * 0.45 + handSize * 0.55 + 2
        if nearFinish then score = score + 6 elseif closeFinish then score = score + 3 end
    elseif guid == GUID.navigator then
        score = score + ((gold < 3 or handSize <= 1) and 3.5 or 2.2)
        if G.currentChar == GUID.navigator then score = score + 1 end
    elseif guid == GUID.scholar then
        score = score + 2.4 + handSize * 0.2
        if nearFinish then score = score + 3 end
    elseif guid == GUID.king or guid == GUID.emperor or guid == GUID.patrician then
        score = score + 2.2 + inc * 0.4
        if (G.players and G.players[G.crownIndex] ~= playerColor) then score = score + 1.4 end
        if (G.roundNumber or 0) >= 4 then score = score + 1.2 end
    elseif guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then
        score = score + 1.6 + inc * 0.3
        local leader = BOT.publicLeader(playerColor)
        if leader and (G.citySize[leader] or 0) >= threshold - 1 then score = score + 3.5 end
    elseif guid == GUID.assassin or guid == GUID.witch or guid == GUID.magistrate then
        local leader = BOT.publicLeader(playerColor)
        if leader and (G.citySize[leader] or 0) >= threshold - 2 then score = score + 3.2 end
        score = score + 1.4
    elseif guid == GUID.thief or guid == GUID.blackmailer then
        local _, richG = BOT.richest(playerColor)
        score = score + math.max(0, (richG or 0) - 2) * 0.45 + 1.1
    elseif guid == GUID.magician or guid == GUID.wizard or guid == GUID.seer then
        score = score + math.max(0, 3 - handSize) * 1.1 + math.max(0, 3 - gold) * 0.4
    elseif guid == GUID.bishop or guid == GUID.abbot or guid == GUID.cardinal then
        score = score + 1.3 + inc * 0.3
        if nearFinish then score = score + 1.6 end
    elseif guid == GUID.queen then
        score = score + 1.5
    elseif guid == GUID.artist then
        score = score + citySize * 0.35 + 1
    elseif guid == GUID.taxcollector then
        score = score + (G.taxGold or 0) * 0.4 + 1
    else
        score = score + 1 + rank * 0.05
    end
    if gold <= 1 and (guid == GUID.merchant or guid == GUID.alchemist or guid == GUID.navigator) then
        score = score + 1.4
    end
    if handSize <= 1 and (guid == GUID.architect or guid == GUID.scholar or guid == GUID.magician) then
        score = score + 1.2
    end
    return score
end

function BOT.scoreCharacter(color, guid)
    local score = BOT.characterFit(color, guid)
    local leader, leaderSize = BOT.publicLeader(color)
    if leader then
        -- Deny a character that is especially good for the public leader.
        score = score + BOT.characterFit(leader, guid) * 0.18
        if (G.citySize[color] or 0) + 1 < (leaderSize or 0) then
            score = score + 0.4
        end
    end
    -- Seen-in-pool cards are still available; no extra cheat.
    local seen = G.botSeenChars and G.botSeenChars[color]
    if seen and seen.round == G.roundNumber and seen.guids and seen.guids[guid] then
        score = score + 0.15
    end
    -- Late game: prefer finishers and disruption.
    if (G.roundNumber or 0) >= 6 then
        local rank = CHAR_RANK[guid] or 0
        if rank == 4 or rank == 7 or rank == 8 or rank == 1 then score = score + 1.1 end
    end
    -- 2p/3p: slightly prefer flexible mid ranks on the first pick.
    local picksLeft = 0
    for _, g in ipairs(G.activeCharGuids or {}) do picksLeft = picksLeft + 1 end
    if (G.playerCount or 0) <= 3 and picksLeft >= 4 then
        score = score + 0.2
    end
    local reason = 'fit for own city/hand/gold'
    if leader then
        reason = reason .. '; leader '..leader..' at '..tostring(leaderSize)..' districts'
    end
    return score, reason
end

function BOT.chooseCharacter(color, pool)
    pool = pool or G.activeCharGuids or {}
    local options = {}
    for _, guid in ipairs(pool) do
        local score, reason = BOT.scoreCharacter(color, guid)
        table.insert(options, {
            guid = guid,
            score = score,
            reason = reason,
            label = CHAR_NAME[guid] or guid,
            name = CHAR_NAME[guid] or guid,
        })
    end
    return BOT.pick(color, options, 'picked')
end

function BOT.chooseDiscardCharacter(color, pool)
    pool = pool or G.activeCharGuids or {}
    local options = {}
    for _, guid in ipairs(pool) do
        -- Discard the card that helps us least / helps the leader most.
        local own = BOT.characterFit(color, guid)
        local leader = BOT.publicLeader(color)
        local threat = leader and BOT.characterFit(leader, guid) or 0
        local score = -own + threat * 0.35
        table.insert(options, {
            guid = guid,
            score = score,
            reason = 'weakest remaining character for this seat',
            label = CHAR_NAME[guid] or guid,
        })
    end
    return BOT.pick(color, options, 'discarded')
end

function BOT.isFaceUpDiscard(guid)
    return G.faceUpDiscards and guid and G.faceUpDiscards[guid] == true
end

function BOT.publicRankOptions(color, excludeGuid, scorer)
    local options = {}
    for rank, guid in pairs(G.gameCast or {}) do
        if rank ~= 1 and guid and guid ~= excludeGuid
           and guid ~= G.killedChar and guid ~= G.bewitchedChar
           and guid ~= G.currentChar
           and not BOT.isFaceUpDiscard(guid) then
            local candidate = {rank=rank, guid=guid, label='rank '..rank..' '..(CHAR_NAME[guid] or '?')}
            candidate.score = scorer and scorer(candidate) or rank
            candidate.reason = 'public rank inference'
            table.insert(options, candidate)
        end
    end
    return options
end

function BOT.choosePublicRank(color, excludeGuid, scorer, decision)
    local options = BOT.publicRankOptions(color, excludeGuid, scorer)
    return BOT.pick(color, options, decision or 'targeted')
end

function BOT.scoreKeepCard(color, card, gold)
    gold = gold or (G.gold[color] or 0)
    local score = (card.cost or 0) * 1.4
    if (card.cost or 0) <= gold then score = score + 3.2 end
    if (card.cost or 0) <= gold + 2 then score = score + 1.1 end
    local missing = BOT.missingTypes(color)
    if card.dtype and missing[card.dtype] then score = score + 2.4 end
    if G.cityNames[color] and G.cityNames[color][card.name] and not (hasUnique and hasUnique(color, 'Quarry')) then
        score = score - 4
    end
    if card.name == 'Secret Vault' then score = score + 2.5 end
    if card.dtype == 'unique' then score = score + 1.3 end
    local citySize = G.citySize[color] or 0
    local threshold = cityThreshold()
    if citySize >= threshold - 2 and (card.cost or 99) <= gold then score = score + 2 end
    return score
end

function BOT.chooseKeepCard(color, cards, gold)
    local options = {}
    for _, card in ipairs(cards or {}) do
        table.insert(options, {
            card = card,
            name = card.name,
            label = card.name,
            score = BOT.scoreKeepCard(color, card, gold),
            reason = 'affordability, color variety, and plan',
        })
    end
    return BOT.pick(color, options, 'kept')
end

function BOT.scoreBuildCard(color, card, gold, extra)
    extra = extra or {}
    local cost = card.cost
    if card.dtype == 'unique' and adjustedBuildCost then
        cost = adjustedBuildCost(color, card.dtype, cost)
    end
    local score = (card.cost or 0) * 1.8
    local citySize = G.citySize[color] or 0
    local threshold = cityThreshold()
    local add = (card.name == 'Monument') and 2 or 1
    if card.name == 'Monument' and monumentBlockedForCity and monumentBlockedForCity(color) then
        return -100, cost
    end
    if citySize + add >= threshold then
        score = score + 18
    elseif citySize + add == threshold - 1 then
        score = score + 8
    elseif citySize + add == threshold - 2 then
        score = score + 3.5
    end
    local missing = BOT.missingTypes(color)
    if card.dtype and missing[card.dtype] then
        score = score + 3.2
        if BOT.colorVariety(color) >= 4 then score = score + 2.5 end
    end
    if card.dtype == 'unique' then
        score = score + 2.0
        if card.name == 'Smithy' or card.name == 'Laboratory' or card.name == 'Museum'
           or card.name == 'Library' or card.name == 'Factory' or card.name == 'Quarry' then
            score = score + 1.4
        end
        if card.name == 'Dragon Gate' or card.name == 'Monument' then score = score + 1.6 end
        if card.name == 'Statue' and G.players and G.players[G.crownIndex] == color then
            score = score + 2.2
        end
    end
    -- Race if ahead; spend efficiently if behind.
    local leader = BOT.publicLeader(color)
    if leader and (G.citySize[color] or 0) >= (G.citySize[leader] or 0) then
        if (cost or 99) <= 3 then score = score + 1.4 end
    end
    if extra.followup then score = score + extra.followup * 5 end
    if cost and gold and cost == gold and (card.cost or 0) >= 5 then score = score - 0.6 end
    -- Public warrant tokens: if this revealed character has a face-down warrant and
    -- has not paid to build yet, prefer a cheaper first district.
    if (G.buildCount or 0) == 0 and G.currentChar and magistrateWarrantOnCurrentRank
       and magistrateWarrantOnCurrentRank() then
        score = score - math.max(0, (card.cost or 0) - 2) * 0.7
    end
    return score, cost
end

function BOT.scoreGather(color)
    local goldScore, cardScore = 0, 0
    local gold = G.gold[color] or 0
    local hand = BOT.ownHand(color)
    local affordableNow, affordablePlus2, bestGap = 0, 0, nil
    local hasQuarry = hasUnique and hasUnique(color, 'Quarry')
    for _, card in ipairs(hand) do
        local dup = G.cityNames[color] and G.cityNames[color][card.name]
        if card.name ~= 'Secret Vault' and (not dup or hasQuarry)
           and (card.name ~= 'Monument' or isDistrictBuildLegal(color, card.name, card.dtype)) then
            local cost = card.cost
            if card.dtype == 'unique' and adjustedBuildCost then
                cost = adjustedBuildCost(color, card.dtype, cost)
            end
            if cost <= gold then affordableNow = affordableNow + 1 end
            if cost <= gold + 2 then affordablePlus2 = affordablePlus2 + 1 end
            local gap = math.max(0, cost - gold)
            if not bestGap or gap < bestGap then bestGap = gap end
        end
    end
    if affordablePlus2 > affordableNow then goldScore = goldScore + 6 end
    if bestGap and bestGap <= 2 then goldScore = goldScore + 5 end
    if bestGap and bestGap >= 3 then cardScore = cardScore + 3 end
    if #hand <= 1 then cardScore = cardScore + 6 end
    if #hand >= 4 then goldScore = goldScore + 2 end
    if affordableNow == 0 then
        if bestGap and bestGap <= 2 then goldScore = goldScore + 4 else cardScore = cardScore + 4 end
    end
    local citySize = G.citySize[color] or 0
    if citySize >= cityThreshold() - 2 then goldScore = goldScore + 3 end
    if hasUnique and hasUnique(color, 'Gold Mine') then goldScore = goldScore + 1.2 end
    if hasUnique and (hasUnique(color, 'Library') or hasUnique(color, 'Observatory')) then
        cardScore = cardScore + 1.4
    end
    return goldScore, cardScore
end

function BOT.chooseGather(color)
    local goldScore, cardScore = BOT.scoreGather(color)
    local options = {
        {takeGold=true, score=goldScore, label='gold', reason='hand affordability and plan'},
        {takeGold=false, score=cardScore, label='cards', reason='need more district options'},
    }
    local pick = BOT.pick(color, options, 'gathered')
    return pick and pick.takeGold
end

function BOT.shouldForgetUnique(color)
    local prof = BOT.profile(color)
    return math.random() < (prof.forgetUnique or 0)
end

function BOT.shouldForgetAbility(color)
    local prof = BOT.profile(color)
    return math.random() < (prof.forgetAbility or 0)
end

function BOT.refreshDifficultyUI()
    local def = BOT.defaultDifficulty()
    local function paintDefault(id, diff, selectedColors, idleColors)
        pcall(function()
            UI.setAttribute(id, 'colors', def == diff and selectedColors or idleColors)
        end)
    end
    paintDefault('btnBotDiffEasy', 'easy', '#1B5A32|#2E8A4A|#123D22|#1B5A32', '#3A2A1C|#5A4330|#24180F|#3A2A1C')
    paintDefault('btnBotDiffNormal', 'normal', '#1B5A32|#2E8A4A|#123D22|#1B5A32', '#3A2A1C|#5A4330|#24180F|#3A2A1C')
    paintDefault('btnBotDiffHard', 'hard', '#1B5A32|#2E8A4A|#123D22|#1B5A32', '#3A2A1C|#5A4330|#24180F|#3A2A1C')
    if HUD and HUD.setThemedColors then
        -- In-game copies are themed; highlight the active default with primary vs muted.
        local function themePaint(id, on)
            pcall(function() HUD.setThemedColors(id, on and 'btnPrimary' or 'btnMuted') end)
        end
        themePaint('btnBotDiffEasyG', def == 'easy')
        themePaint('btnBotDiffNormalG', def == 'normal')
        themePaint('btnBotDiffHardG', def == 'hard')
    end
    for _, color in ipairs(BOT.COLORS) do
        local letter = BOT.LETTER[color] or '?'
        local short = BOT.shortDiff(BOT.difficultyOf(color))
        local label = letter..' '..short
        local tip = color..' bot difficulty: '..BOT.diffLabel(color)..' (click to cycle)'
        pcall(function()
            UI.setValue('btnBotDiff_'..color, label)
            UI.setAttribute('btnBotDiff_'..color, 'tooltip', tip)
            UI.setValue('btnBotDiffG_'..color, label)
            UI.setAttribute('btnBotDiffG_'..color, 'tooltip', tip)
        end)
    end
    local flavor = G.botFlavorChat and 'True' or 'False'
    pcall(function() UI.setAttribute('togBotFlavor', 'isOn', flavor) end)
    pcall(function() UI.setAttribute('togBotFlavorG', 'isOn', flavor) end)
end

function BOT.setDefaultDifficulty(diff)
    G.botDefaultDifficulty = BOT.normalizeDiff(diff)
    BOT.refreshDifficultyUI()
    log('[BOT] Default difficulty set to '..BOT.PROFILES[G.botDefaultDifficulty].label..'.')
end

function BOT.cycleDifficulty(color)
    if not color then return end
    G.botDifficulty = G.botDifficulty or {}
    local cur = BOT.difficultyOf(color)
    local nxt = 'easy'
    if cur == 'easy' then nxt = 'normal' elseif cur == 'normal' then nxt = 'hard' end
    G.botDifficulty[color] = nxt
    BOT.refreshDifficultyUI()
    log('[BOT] '..color..' difficulty set to '..BOT.PROFILES[nxt].label..'.')
end

function BOT.announceAdded(color)
    log('[BOT] '..color..' ('..BOT.diffLabel(color)..') is now a computer player.')
end

function BOT.encodeSave()
    G.botDifficulty = G.botDifficulty or {}
    local parts = {
        'botDefaultDifficulty='..tostring(BOT.defaultDifficulty()),
        'botFlavorChat='..tostring(G.botFlavorChat and true or false),
        'debugMode='..tostring(G.debugMode and true or false),
        'autoEndTurn='..tostring(G.autoEndTurn and true or false),
        'turnTimerEnabled='..tostring(G.turnTimerEnabled and true or false),
        'turnTimerSeconds='..tostring(G.turnTimerSeconds or 60),
    }
    local bots = {}
    for color, on in pairs(G.bots or {}) do
        if on then table.insert(bots, color) end
    end
    table.insert(parts, 'bots='..table.concat(bots, ','))
    local diffs = {}
    for color, diff in pairs(G.botDifficulty) do
        table.insert(diffs, color..':'..BOT.normalizeDiff(diff))
    end
    table.insert(parts, 'botDifficulty='..table.concat(diffs, ','))
    return table.concat(parts, ';')
end

function BOT.decodeSave(saved)
    if not saved or saved == '' then return end
    for pair in string.gmatch(saved, '[^;]+') do
        local k, v = pair:match('^([^=]+)=(.*)$')
        if k == 'botDefaultDifficulty' then
            G.botDefaultDifficulty = BOT.normalizeDiff(v)
        elseif k == 'botFlavorChat' then
            G.botFlavorChat = (v == 'true')
        elseif k == 'debugMode' then
            G.debugMode = (v == 'true')
        elseif k == 'autoEndTurn' then
            G.autoEndTurn = (v == 'true')
        elseif k == 'turnTimerEnabled' then
            G.turnTimerEnabled = (v == 'true')
        elseif k == 'turnTimerSeconds' then
            G.turnTimerSeconds = tonumber(v) or G.turnTimerSeconds
        elseif k == 'bots' then
            G.bots = G.bots or {}
            for color in string.gmatch(v or '', '[^,]+') do
                G.bots[color] = true
            end
        elseif k == 'botDifficulty' then
            G.botDifficulty = G.botDifficulty or {}
            for item in string.gmatch(v or '', '[^,]+') do
                local color, diff = item:match('^([^:]+):(.+)$')
                if color then G.botDifficulty[color] = BOT.normalizeDiff(diff) end
            end
        end
    end
end

function onBotDiffDefault(player, value, id)
    id = id or ''
    if id:find('Easy') then BOT.setDefaultDifficulty('easy')
    elseif id:find('Hard') then BOT.setDefaultDifficulty('hard')
    else BOT.setDefaultDifficulty('normal') end
end

function onBotDiffCycle(player, value, id)
    local color = id and id:match('btnBotDiff_(.+)$')
    BOT.cycleDifficulty(color)
end

function onBotDiffCycleGame(player, value, id)
    local color = id and id:match('btnBotDiffG_(.+)$')
    BOT.cycleDifficulty(color)
end

function onBotFlavorToggle(player, value, id)
    G.botFlavorChat = (value == 'True')
    BOT.refreshDifficultyUI()
    if G.botFlavorChat then
        log('[BOT] Flavor chat enabled.')
    else
        log('[BOT] Flavor chat disabled.')
    end
end

-- ============================================================
--  BOT (COMPUTER PLAYER) SYSTEM
--  Bots can be toggled per color in the setup panel.
--  Difficulty (Easy / Normal / Hard) is a global default plus
--  optional per-bot overrides. Decisions use scored options and
--  softmax sampling; see the BOT brain comment for the no-cheat rule.
-- ============================================================

-- Colors currently assigned as bots (set from UI toggles)
G.bots = G.bots or {}

-- Debug mode toggle handler
function onDebugToggle(player, value, id)
    G.debugMode = (value == 'True')
    pcall(function() UI.setAttribute('togDebug', 'isOn', value) end)
    if G.debugMode then
        printToAll('⚠️  Debug logging ENABLED — scripting console will reveal secret game info. For testing only!', {1,0.5,0.3})
        log('[DEBUG] Debug mode enabled by '..player.color)
    else
        printToAll('🔧 Debug logging disabled.', {0.8,0.8,0.8})
    end
end

-- ============================================================
--  TURN TIMER (optional countdown for human selection / turns)
--  Helpers live in an IIFE so they do not blow the main-chunk 200-local limit.
-- ============================================================
;(function()
local function formatTimerSeconds(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local m = math.floor(sec / 60)
    local s = sec % 60
    if m > 0 then return string.format('%d:%02d', m, s) end
    return tostring(s)..'s'
end

function refreshTurnTimerDurationButtons()
    local selected = G.turnTimerSeconds or 60
    local map = {[30]='btnTimer30',[60]='btnTimer60',[90]='btnTimer90',[120]='btnTimer120'}
    for secs, id in pairs(map) do
        if HUD.setThemedColors then
            HUD.setThemedColors(id, secs == selected and 'btnPrimary' or 'btnMuted')
        elseif secs == selected then
            UI.setAttribute(id, 'colors', '#446644|#66AA66|#335533|#446644')
        else
            UI.setAttribute(id, 'colors', '#444466|#6666AA|#333355|#444466')
        end
    end
end

function clearTurnTimer()
    G.turnTimerToken = (G.turnTimerToken or 0) + 1
    G.turnTimerRemaining = 0
    G.turnTimerContext = nil
    pcall(function()
        UI.setAttribute('txtTurnTimer', 'active', 'false')
        UI.setValue('txtTurnTimer', '⏱ —')
    end)
    if hudRefreshHeader then hudRefreshHeader() end
end

local function onTurnTimerExpired(token, context, color)
    if token ~= G.turnTimerToken then return end
    if not G.turnTimerEnabled then return end
    if G.resetting or G.gameOver then return end
    clearTurnTimer()

    if context == 'SELECTION' and G.phase == 'SELECTION' then
        local expected = G.selectionOrder and G.selectionOrder[G.selectionStep]
        if expected ~= color then return end
        if selectionPopupHide then selectionPopupHide() end
        G.selectionBusy = false
        -- A card the player already put in hand / on their area beats a random pick.
        if selectionLockInEligibleCard and selectionLockInEligibleCard(color) then
            printToAll('⏱  Time up for '..color..' (selection) — locked in the character card they had already placed.', {1.0, 0.75, 0.35})
            logTo(color, '⏱ Time is up — the character card you had placed was locked in as your choice.')
            return
        end
        printToAll('⏱  Time up for '..color..' (selection) — auto-picking a character.', {1.0, 0.75, 0.35})
        logTo(color, '⏱ Time is up — a character was chosen automatically.')
        if botDoSelection then
            botDoSelection(color)
        elseif onChat then
            onChat('!skip', {color=color, host=true})
        end
        return
    end

    if context == 'TURN' and G.phase == 'TURN' then
        if G.currentColor ~= color then return end
        -- If they never gathered, auto-take 2 gold so the timeout is not a full skip
        if not G.hasGathered then
            G.hasGathered = true
            giveGold(color, 2)
            if applyGatherPassives then
                pcall(function() applyGatherPassives(color, 'gold') end)
            end
            printToAll('⏱  Time up for '..color..' — auto-took 2g and ending their turn.', {1.0, 0.75, 0.35})
            logTo(color, '⏱ Time is up — you automatically took 2 gold, then your turn ended.')
        else
            printToAll('⏱  Time up for '..color..' — ending their turn.', {1.0, 0.75, 0.35})
            logTo(color, '⏱ Time is up — your turn was ended automatically.')
        end
        G.mustDiscard = 0
        G.mustDiscardShuffle = false
        G.seerMustReturn = 0
        G.targeting = nil
        if G.magistratePending then
            magistrateResolveConfiscation(false)
        end
        pcall(function()
            UI.setAttribute('pnlTarget', 'active', 'false')
            UI.setAttribute('pnlTargetPlayer', 'active', 'false')
        end)
        btn('btnGold', false); btn('btnDraw', false); btn('btnEnd', false)
        btn('btnAbility', false); btn('btnAbility2', false)
        btn('btnUniqueAbility', false); btn('btnDistrictLab', false)
        btn('btnDistrictMuseum', false); btn('btnDistrictArmory', false)
        if returnSpyCards then returnSpyCards() end
        if returnWizardCards then returnWizardCards(color) end
        if G.currentChar == GUID.witch and not G.witchResuming and not G.abilityUsed then
            local target = botBestPublicRankTargetRandomized and botBestPublicRankTargetRandomized(nil, function(candidate)
                return botPublicStrategicRankScore and botPublicStrategicRankScore(color, candidate, 'witch') or 1
            end)
            if target then
                G.bewitchedChar = target.guid
                G.witchColor = color
                G.witchOnHold = true
                G.buildLimit = 0
                G.abilityUsed = true
                printToAll('⏱  Witch timed out — auto-bewitched rank '..tostring(target.rank)..'.', {1.0, 0.75, 0.35})
            end
        end
        if scheduleAdvanceTurn then
            scheduleAdvanceTurn(0.25)
        end
    end
end

local function tickTurnTimer(token)
    if token ~= G.turnTimerToken then return end
    if not G.turnTimerEnabled then clearTurnTimer(); return end
    local remaining = (G.turnTimerRemaining or 0) - 1
    G.turnTimerRemaining = remaining
    local color = (G.turnTimerContext == 'SELECTION'
        and (G.selectionOrder and G.selectionOrder[G.selectionStep]))
        or G.currentColor
    local label = '⏱  '..formatTimerSeconds(remaining)
    if color then label = label..'  ·  '..color end
    pcall(function()
        UI.setAttribute('txtTurnTimer', 'active', 'true')
        UI.setValue('txtTurnTimer', label)
        if remaining <= 10 then
            UI.setAttribute('txtTurnTimer', 'color', '#FF6666')
        else
            UI.setAttribute('txtTurnTimer', 'color', '#FFCC66')
        end
    end)
    if remaining <= 0 then
        onTurnTimerExpired(token, G.turnTimerContext, color)
        return
    end
    if remaining == 10 or remaining == 5 then
        if color then
            logTo(color, '⏱ '..remaining..' seconds left!')
        end
    end
    Wait.time(function() tickTurnTimer(token) end, 1)
end

function startTurnTimer(context, color)
    clearTurnTimer()
    if not G.turnTimerEnabled then return end
    if not color or color == '' then return end
    if isBot and isBot(color) then return end
    if G.resetting or G.gameOver then return end

    local secs = tonumber(G.turnTimerSeconds) or 60
    if secs < 15 then secs = 15 end
    G.turnTimerSeconds = secs
    G.turnTimerRemaining = secs
    G.turnTimerContext = context
    G.turnTimerToken = (G.turnTimerToken or 0) + 1
    local token = G.turnTimerToken

    local label = '⏱  '..formatTimerSeconds(secs)..'  ·  '..color
    pcall(function()
        UI.setAttribute('txtTurnTimer', 'active', 'true')
        UI.setAttribute('txtTurnTimer', 'color', '#FFCC66')
        UI.setValue('txtTurnTimer', label)
    end)
    if hudRefreshHeader then hudRefreshHeader() end
    logTo(color, '⏱ Turn timer: '..formatTimerSeconds(secs)..' — act before it runs out.')
    Wait.time(function() tickTurnTimer(token) end, 1)
end

-- ── Main HUD panel: per-player collapse / compact view ───────────────────
-- Global UI attributes are shared by every client, so per-player state is
-- expressed with the `visibility` attribute (pipe list of colors that may see
-- an element) instead of `active`. Dragging is already client-side in TTS.
-- Globals on purpose: the main chunk is at the Lua 5.2 200-local limit.
HUD.minimized = HUD.minimized or {}
HUD.compact = HUD.compact or {}
HUD_COLORS = HUD.COLORS

-- Show every id in `ids` only to colors for which showFor(color) is true.
-- All colors -> visibility cleared (visible to all); no colors -> inactive.
function hudApplyVisibility(ids, showFor)
    local keep = {}
    for _, c in ipairs(HUD_COLORS) do
        if showFor(c) then keep[#keep + 1] = c end
    end
    local vis = (#keep == #HUD_COLORS) and '' or table.concat(keep, '|')
    for _, id in ipairs(ids) do
        pcall(function()
            UI.setAttribute(id, 'visibility', vis)
            UI.setAttribute(id, 'active', (#keep > 0) and 'true' or 'false')
        end)
    end
end

-- hudApply is defined with the Setup Hub / UI picker module.

-- Title-bar summary so a collapsed panel still shows what is going on.
function hudRefreshHeader()
    local g = G or {}
    local who
    if g.phase == 'TURN' then
        who = g.currentColor
    elseif g.phase == 'SELECTION' then
        who = g.selectionOrder and g.selectionStep and g.selectionOrder[g.selectionStep]
    end
    if who == '' then who = nil end
    local label
    if g.phase == 'END' then
        label = 'GAME OVER'
    elseif g.phase == 'TURN' or g.phase == 'SELECTION' then
        label = g.phase
    else
        label = 'SETUP'
    end
    if who then label = label .. ' · ' .. tostring(who) end
    pcall(function() UI.setValue('txtHdrInfo', label) end)
end

-- ── Body height ──────────────────────────────────────────────────────────
-- mainBody is a fixed-height Panel (HUD_BODY_MIN fits Setup and a full turn
-- view with 8 players). When the active rows need more (targeting panels,
-- Manage Bots, several ability buttons) the height is raised to fit, and it
-- drops back to the floor afterwards. Rows are read from their current
-- preferredHeight so txtGold / pnlTargetPlayer, which resize themselves, are
-- measured correctly. Keep the fallbacks in sync with buildUI().
HUD_BODY_MIN = 220
HUD_BODY_ROWS = {
    { 'txtPhase', 18 }, { 'hudRowRoundCrown', 16 }, { 'txtMode', 16 },
    { 'txtTurn', 30 }, { 'btnStart', 36 }, { 'hudSec1', 18 },
    { 'btnReady', 36 }, { 'btnGold', 32 }, { 'btnDraw', 32 }, { 'btnEnd', 32 },
    { 'txtTurnTimer', 20 }, { 'hudSec2', 64 }, { 'txtGold', 20 },
    { 'btnAbility', 32 }, { 'btnAbility2', 32 }, { 'btnUniqueAbility', 30 },
    { 'btnDistrictLab', 30 }, { 'btnDistrictMuseum', 30 }, { 'btnDistrictArmory', 30 },
    { 'pnlTarget', 142 }, { 'pnlTargetPlayer', 258 }, { 'txtStatus', 40 },
    { 'hudSecFeedback', 22 },
}
HUD_BODY_SPACING, HUD_BODY_PADDING = 3, 8 + 8 + 4   -- spacing, top+bottom+slack

function hudAttr(id, attr)
    return HUD.cachedAttr(id, attr, nil)
end

function hudIsActive(id)
    if HUD.activeState and HUD.activeState[id] ~= nil then
        return HUD.activeState[id] and true or false
    end
    local cached = HUD.cachedAttr(id, 'active', nil)
    if cached ~= nil then
        cached = tostring(cached):lower()
        return cached ~= 'false' and cached ~= '0'
    end
    -- Unknown ids keep the TTS default of active until Lua writes otherwise.
    return true
end

function HUD.refreshBodyHeightForPrefix(prefix)
    prefix = prefix or ''
    local total, rows = 0, 0
    for _, row in ipairs(HUD_BODY_ROWS) do
        local id = HUD.xid(prefix, row[1])
        if hudIsActive(id) then
            total = total + (tonumber(HUD.cachedAttr(id, 'preferredHeight', row[2])) or row[2])
            rows = rows + 1
        end
    end
    if hudIsActive(HUD.xid(prefix, 'btnBotsToggle')) then
        total = total + 26 + (hudIsActive(HUD.xid(prefix, 'pnlBotsGame')) and 209 or 0)
        rows = rows + 1
    end
    if rows > 1 then total = total + HUD_BODY_SPACING * (rows - 1) end
    total = math.max(HUD_BODY_MIN, total + HUD_BODY_PADDING)
    HUD.bodyHeights = HUD.bodyHeights or {}
    if HUD.bodyHeights[prefix] ~= total then
        HUD.bodyHeights[prefix] = total
        pcall(function() UI.setAttribute(HUD.xid(prefix, 'mainBody'), 'height', tostring(total)) end)
    end
    return total
end

function hudRefreshBodyHeight()
    HUD.pending = false
    HUD.refreshBodyHeightForPrefix('')
    HUD.refreshBodyHeightForPrefix('md_')
    if HUD.refreshPillDock then pcall(HUD.refreshPillDock) end
    if HUD.refreshRibbonDrawer then pcall(HUD.refreshRibbonDrawer) end
    if HUD.refreshRibbonBar then pcall(HUD.refreshRibbonBar) end
    if HUD.refreshRibbonCompact then pcall(HUD.refreshRibbonCompact) end
end

-- Coalesce bursts of visibility / preferredHeight writes into one measurement
-- next frame. Direct UI.setAttribute(...,'active') sites go through the HUD
-- cache wrapper, which schedules this same refresh.
function hudScheduleBodyHeight()
    if HUD.pending then return end
    HUD.pending = true
    Wait.frames(function() hudRefreshBodyHeight() end, 1)
end

function hudSetFlag(bucket, player, value)
    local c = player and player.color
    if not c or c == '' then return end
    HUD[bucket][c] = value or nil
    hudApply()
end
function onBtnHudMin(player)     hudSetFlag('minimized', player, true)  end
function onBtnHudRestore(player) hudSetFlag('minimized', player, false) end
function onBtnHudCompact(player) hudSetFlag('compact',   player, true)  end
function onBtnHudFull(player)    hudSetFlag('compact',   player, false) end

function onTurnTimerToggle(player, value, id)
    G.turnTimerEnabled = (value == 'True')
    pcall(function() UI.setAttribute('togTurnTimer', 'isOn', value) end)
    if G.turnTimerEnabled then
        refreshTurnTimerDurationButtons()
        log('Turn timer ON ('..(G.turnTimerSeconds or 60)..'s) by '..player.color..'.')
        printToAll('⏱ Turn timer enabled ('..(G.turnTimerSeconds or 60)..'s per human action).', {1.0, 0.8, 0.4})
        -- If a human is already mid-action, start now
        if G.phase == 'TURN' and G.currentColor and not (isBot and isBot(G.currentColor)) then
            startTurnTimer('TURN', G.currentColor)
        elseif G.phase == 'SELECTION' then
            local expected = G.selectionOrder and G.selectionOrder[G.selectionStep]
            if expected and not (isBot and isBot(expected)) then
                startTurnTimer('SELECTION', expected)
            end
        end
    else
        clearTurnTimer()
        log('Turn timer OFF by '..player.color..'.')
        printToAll('⏱ Turn timer disabled.', {0.8, 0.8, 0.8})
    end
end

local function setTurnTimerDuration(player, seconds)
    G.turnTimerSeconds = seconds
    refreshTurnTimerDurationButtons()
    log('Turn timer set to '..seconds..'s by '..(player and player.color or '?')..'.')
    if G.turnTimerEnabled then
        printToAll('⏱ Timer duration: '..formatTimerSeconds(seconds)..'.', {1.0, 0.8, 0.4})
        -- Restart active countdown with new duration
        if G.turnTimerContext == 'TURN' and G.currentColor then
            startTurnTimer('TURN', G.currentColor)
        elseif G.turnTimerContext == 'SELECTION' then
            local expected = G.selectionOrder and G.selectionOrder[G.selectionStep]
            if expected then startTurnTimer('SELECTION', expected) end
        end
    end
end

function onBtnTimerDur_30(player) setTurnTimerDuration(player, 30) end
function onBtnTimerDur_60(player) setTurnTimerDuration(player, 60) end
function onBtnTimerDur_90(player) setTurnTimerDuration(player, 90) end
function onBtnTimerDur_120(player) setTurnTimerDuration(player, 120) end

end)()

function onAutoEndToggle(player, value, id)
    G.autoEndTurn = (value == 'True')
    pcall(function() UI.setAttribute('togAutoEnd', 'isOn', value) end)
    if G.autoEndTurn then
        log('Auto-end when no actions remain enabled by '..player.color..'.')
        scheduleAutoEndTurnCheck(G.currentColor, 0.1)
    else
        log('Auto-end when no actions remain disabled by '..player.color..'.')
    end
end

-- Called from UI toggle: mark/unmark a color as a bot
function onBotToggle(player, value, id)
    -- id = e.g. "togBot_Red"
    local color = id:match('togBot_(.+)$')
    if not color then return end
    if value == 'True' then
        G.bots[color] = true
        if BOT and BOT.announceAdded then BOT.announceAdded(color) else log('[BOT] '..color..' is now a computer player.') end
    else
        G.bots[color] = nil
        log('[BOT] '..color..' is now a human player.')
    end
    -- Sync the in-game panel toggle to match
    pcall(function() UI.setAttribute('togBotG_'..color, 'isOn', value) end)
    if BOT and BOT.refreshDifficultyUI then BOT.refreshDifficultyUI() end
    if G.setupMode == 'manual' then refreshManualValidation() end
end

-- In-game bot toggle (same logic, also syncs back to setup panel toggle)
function onBotToggleGame(player, value, id)
    local color = id:match('togBotG_(.+)$')
    if not color then return end
    if value == 'True' then
        G.bots[color] = true
        if BOT and BOT.announceAdded then BOT.announceAdded(color) else log('[BOT] '..color..' is now a computer player.') end
        -- Resume if game is waiting on this player
        if G.phase == 'TURN' and G.currentColor == color then
            Wait.time(function() botDoTurn(color) end, 1.5)
        elseif G.phase == 'SELECTION' then
            local expected = G.selectionOrder and G.selectionOrder[G.selectionStep]
            if expected == color and not G.selectionBusy then
                G.selectionBusy = true
                Wait.time(function() botDoSelection(color) end, 1.5)
            end
        end
    else
        G.bots[color] = nil
        log('[BOT] '..color..' is now a human player.')
    end
    if BOT and BOT.refreshDifficultyUI then BOT.refreshDifficultyUI() end
    -- Sync the setup panel toggle and every HUD copy of the in-game toggle
    pcall(function() UI.setAttribute('togBot_'..color, 'isOn', value) end)
    pcall(function() UI.setAttribute('togBotG_'..color, 'isOn', value) end)
    if G.phase == 'SETUP' and G.setupMode == 'manual' then refreshManualValidation() end
end

-- Show/hide the in-game bot panel and sync toggle states
function onBtnBotsToggle(player)
    local current = hudIsActive('pnlBotsGame') and 'true' or 'false'
    if current == 'true' then
        UI.setAttribute('pnlBotsGame', 'active', 'false')
        UI.setValue('btnBotsToggle', '🤖  Manage Bots  v')
        if hudScheduleBodyHeight then hudScheduleBodyHeight() end
    else
        -- Sync all toggle states from G.bots before showing
        local colors = {'Red','Green','Blue','White','Pink','Yellow','Orange','Purple'}
        for _, c in ipairs(colors) do
            pcall(function()
                UI.setAttribute('togBotG_'..c, 'isOn', isBot(c) and 'True' or 'False')
            end)
        end
        if BOT and BOT.refreshDifficultyUI then BOT.refreshDifficultyUI() end
        UI.setAttribute('pnlBotsGame', 'active', 'true')
        UI.setValue('btnBotsToggle', '🤖  Manage Bots  ^')
        if hudScheduleBodyHeight then hudScheduleBodyHeight() end
    end
end

function isBot(color)
    return G.bots and G.bots[color] == true
end

-- ── Bot selection logic ───────────────────────────────────────────────────
-- Called by advanceSelection when the current chooser is a bot.
-- Picks a random card from G.activeCharGuids, simulates the confirm flow.
function botDoSelection(color)
    if G.resetting then return end
    if selectionPopupHide then selectionPopupHide() end   -- seat may have just become a bot
    if #G.activeCharGuids == 0 then return end

    -- Remember the public cards this bot actually saw before making its pick.
    -- Abilities like Witch may use this later as imperfect information, but must
    -- not peek at who secretly took which character.
    G.botSeenChars = G.botSeenChars or {}
    local seen = G.botSeenChars[color]
    if not seen or seen.round ~= G.roundNumber then
        seen = { round = G.roundNumber, guids = {} }
        G.botSeenChars[color] = seen
    end
    for _, guid in ipairs(G.activeCharGuids or {}) do
        seen.guids[guid] = true
    end

    -- Score available characters from public info + own seat, then sample.
    local choice = BOT and BOT.chooseCharacter and BOT.chooseCharacter(color, G.activeCharGuids)
    local pick = (choice and choice.guid) or G.activeCharGuids[math.random(#G.activeCharGuids)]
    local pickName = CHAR_NAME[pick] or '?'

    -- Register choice (same logic as onBtnReady for normal step)
    local isSecondPick = (G.playerCount==2 and G.selectionStep>=3)
                      or (G.playerCount==3 and G.selectionStep>=4)
    if isSecondPick then
        G.chosenBy2[color] = pick
    else
        G.chosenBy[color] = pick
    end
    removeValue(G.activeCharGuids, pick)

    -- Timer auto-pick on a human seat (or a seat that just turned bot): any pool
    -- card that player had pulled into their hand / area must not stay there.
    if selectionReturnUnchosenCards then
        pcall(selectionReturnUnchosenCards, color, pick)
    end

    -- Place card face-down near bot's area
    local card = obj(pick)
    local pos  = PLAYER_POS[color]
    if card and pos then
        local isSide = math.abs(pos.x) > 40
        local zOff = isSecondPick and -5.5 or -3.5
        pcall(function()
            card.setRotation(isSide and {0, 90, 180} or {0, 0, 180})
            liftThenPlace(card, {x=pos.x, y=pos.y, z=pos.z+zOff})
        end)
    end

    debugLog('[BOT] '..color..' chose '..pickName..' (step '..G.selectionStep..')')
    printToAll('🤖  '..color..' (Bot) has chosen their character.',{0.7,0.8,1.0})

    -- Handle mid-round discard for 2p/3p rules
    local needsMidDiscard = (G.playerCount==2 and (G.selectionStep==2 or G.selectionStep==3))
                         or (G.playerCount==3 and G.selectionStep==3)
    if needsMidDiscard then
        -- Bot discards a random card face-down
        Wait.time(function()
            if #G.activeCharGuids == 0 then
                G.selectionBusy = false
                Wait.time(function() G.twoPlayerDiscardPending=false; advanceSelection() end, 0.3)
                return
            end
            -- 3p mid-round discard is random (p.7). 2p bots choose, matching the human rule.
            if G.playerCount==3 then
                selectionRandomMidDiscard()
            else
                local discardChoice = BOT and BOT.chooseDiscardCharacter and BOT.chooseDiscardCharacter(color, G.activeCharGuids)
                local discard = (discardChoice and discardChoice.guid) or G.activeCharGuids[math.random(#G.activeCharGuids)]
                removeValue(G.activeCharGuids, discard)
                local dc = obj(discard)
                if dc then
                    pcall(function()
                        dc.setRotation({0,0,180})
                        liftThenPlace(dc, {
                            x=DISCARD_DOWN_POS.x+(math.random()-0.5)*1.5,
                            y=DISCARD_DOWN_POS.y,
                            z=DISCARD_DOWN_POS.z+(math.random()-0.5)*1.5,
                        })
                    end)
                end
            end
            G.selectionBusy = false
            G.twoPlayerDiscardPending = false
            Wait.time(advanceSelection, 0.8)
        end, 1.0)
        return
    end

    G.selectionBusy = false
    Wait.time(advanceSelection, 0.8)
end

-- ── Bot turn logic ────────────────────────────────────────────────────────
local function botGetHand(color)
    local hand = {}
    pcall(function()
        local p = Player[color]
        if p then
            for _, c in ipairs(p.getHandObjects()) do
                local n = c.getName() or ''
                local d = DISTRICT_DATA[n]
                if d then table.insert(hand, {name=n, cost=d[1], dtype=d[2], obj=c}) end
            end
        end
    end)
    return hand
end

local function botCountFollowupBuilds(color, hand, chosenCard, goldLeft, buildsLeft, hasQuarry, traderLockedToTrade)
    if buildsLeft <= 0 or goldLeft <= 0 then return 0 end

    local builtNames = {}
    for name, present in pairs(G.cityNames[color] or {}) do
        if present then builtNames[name] = true end
    end
    if chosenCard and chosenCard.name then
        builtNames[chosenCard.name] = true
    end

    local candidates = {}
    for _, card in ipairs(hand) do
        local sameObject = chosenCard and chosenCard.obj and card.obj == chosenCard.obj
        local duplicateBlocked = builtNames[card.name] and not hasQuarry
        local traderBuildAllowed = (not traderLockedToTrade) or card.dtype == 'trade'
        if not sameObject
           and card.name ~= 'Secret Vault'
           and card.name ~= 'Necropolis'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and not duplicateBlocked
           and traderBuildAllowed then
            local cost = card.cost
            if card.dtype == 'unique' then
                cost = adjustedBuildCost(color, card.dtype, cost)
            end
            table.insert(candidates, {
                name = card.name,
                cost = cost,
                faceValue = card.cost,
                dtype = card.dtype,
            })
        end
    end

    table.sort(candidates, function(a, b)
        if a.cost ~= b.cost then return a.cost < b.cost end
        return a.faceValue > b.faceValue
    end)

    local count = 0
    local gold = goldLeft
    for _, candidate in ipairs(candidates) do
        if count >= buildsLeft then break end
        if candidate.cost <= gold and (not builtNames[candidate.name] or hasQuarry) then
            gold = gold - candidate.cost
            count = count + 1
            builtNames[candidate.name] = true
        end
    end
    return count
end

local function botPickBuild(color, extraGold)
    -- Score legal builds instead of always taking the most expensive one.
    -- Bots should still like strong cards, but when multiple builds are possible,
    -- city tempo and finishing pressure matter more than raw face value.
    local gold = (G.gold[color] or 0) + (extraGold or 0)
    local hand  = botGetHand(color)
    local best  = nil
    local bestScore = -math.huge
    local hasQuarry = hasUnique(color, 'Quarry')
    local traderLockedToTrade = (G.currentChar == GUID.trader and (G.buildCount or 0) >= 1)
    local remainingBuilds = math.max(1, (G.buildLimit or 1) - (G.buildCount or 0))
    if G.currentChar == GUID.trader then remainingBuilds = 8 end
    local citySize = G.citySize[color] or 0
    local threshold = cityThreshold()
    for _, card in ipairs(hand) do
        -- Respect duplicate-build restrictions unless Quarry explicitly allows it.
        local alreadyBuilt = G.cityNames[color] and G.cityNames[color][card.name]
        local duplicateAllowed = hasQuarry
        local traderBuildAllowed = (not traderLockedToTrade) or card.dtype == 'trade'
        if card.name ~= 'Secret Vault'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and (not alreadyBuilt or duplicateAllowed)
           and traderBuildAllowed then
            local cost = card.cost
            -- Unique districts can be discounted by the same helper humans use.
            if card.dtype == 'unique' then
                cost = adjustedBuildCost(color, card.dtype, cost)
            end
            if cost <= gold then
                local goldLeft = gold - cost
                local followupBuilds = botCountFollowupBuilds(
                    color, hand, card, goldLeft, remainingBuilds - 1, hasQuarry, traderLockedToTrade
                )
                local score = card.cost * 2
                if BOT and BOT.scoreBuildCard then
                    score = BOT.scoreBuildCard(color, card, gold, {followup = followupBuilds})
                end

                local add = (card.name == 'Monument') and 2 or 1
                if citySize + add >= threshold then
                    score = score + 40
                elseif citySize + add == threshold - 1 then
                    score = score + 16
                elseif citySize + add == threshold - 2 then
                    score = score + 8
                end

                if remainingBuilds > 1 then
                    score = score + followupBuilds * 14
                    if followupBuilds == 0 and card.cost >= 4 and cost == gold then
                        score = score - 8
                    end
                end

                if citySize < threshold - 1 and cost <= 2 then
                    score = score + 3
                end

                if card.dtype == 'unique' then
                    score = score + 1
                end

                if not best then best = {} end
                best._options = best._options or {}
                table.insert(best._options, {
                    name = card.name,
                    cost = cost,
                    faceValue = card.cost,
                    obj = card.obj,
                    dtype = card.dtype,
                    score = score,
                    label = card.name,
                    reason = 'cost, points, color variety, and race',
                })
            end
        end
    end
    if best and best._options and #best._options > 0 then
        local picked = (BOT and BOT.pick) and BOT.pick(color, best._options, 'built') or best._options[1]
        if picked then
            return {
                name = picked.name,
                cost = picked.cost,
                faceValue = picked.faceValue,
                obj = picked.obj,
                dtype = picked.dtype,
            }
        end
    end
    return nil
end

local function botPickCardinalBorrowTarget(color, shortfall)
    local best, bestScore = nil, -math.huge
    for _, candidate in ipairs(G.players or {}) do
        local gold = G.gold[candidate] or 0
        if candidate ~= color and gold >= shortfall then
            local score = gold * 3 + (G.cityScore[candidate] or 0) * 1.4 + (G.citySize[candidate] or 0) * 1.2
            if (G.citySize[candidate] or 0) >= cityThreshold() - 1 then
                score = score + 4
            end
            if not best or score > bestScore then
                best = candidate
                bestScore = score
            end
        end
    end
    return best
end

local function botPickCardinalBorrowBuild(color, extraGold)
    if G.currentChar ~= GUID.cardinal or color ~= G.currentColor then return nil end
    if G.witchOnHold or (G.buildLimit or 1) == 0 then return nil end

    local gold = (G.gold[color] or 0) + (extraGold or 0)
    local hand = botGetHand(color)
    local hasQuarry = hasUnique(color, 'Quarry')
    local best = nil
    local bestScore = -math.huge
    local citySize = G.citySize[color] or 0
    local threshold = cityThreshold()

    for _, card in ipairs(hand) do
        local alreadyBuilt = G.cityNames[color] and G.cityNames[color][card.name]
        local duplicateAllowed = hasQuarry
        if card.name ~= 'Secret Vault'
           and card.name ~= 'Necropolis'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and (not alreadyBuilt or duplicateAllowed) then
            local cost = card.cost
            if card.dtype == 'unique' then
                cost = adjustedBuildCost(color, card.dtype, cost)
            end
            if cost > gold then
                local shortfall = cost - gold
                local gifts = {}
                for _, other in ipairs(hand) do
                    if other.obj ~= card.obj then
                        table.insert(gifts, other)
                    end
                end
                table.sort(gifts, function(a, b)
                    if a.cost ~= b.cost then return a.cost < b.cost end
                    return a.name < b.name
                end)
                if shortfall <= #gifts then
                    local target = botPickCardinalBorrowTarget(color, shortfall)
                    if target then
                        local chosenGifts = {}
                        for i = 1, shortfall do
                            chosenGifts[i] = gifts[i]
                        end
                        local score = card.cost * 2 - shortfall * 4
                        if card.dtype == 'unique' then score = score + 1 end
                        if citySize + 1 >= threshold then
                            score = score + 40
                        elseif citySize + 1 == threshold - 1 then
                            score = score + 16
                        elseif citySize + 1 == threshold - 2 then
                            score = score + 8
                        end
                        if shortfall == 1 then
                            score = score + 3
                        end
                        if not best
                           or score > bestScore
                           or (score == bestScore and shortfall < (best.borrowAmount or math.huge))
                           or (score == bestScore and shortfall == (best.borrowAmount or math.huge) and card.cost > (best.faceValue or 0)) then
                            bestScore = score
                            best = {
                                name = card.name,
                                cost = cost,
                                faceValue = card.cost,
                                obj = card.obj,
                                dtype = card.dtype,
                                useCardinalBorrow = true,
                                borrowTarget = target,
                                borrowAmount = shortfall,
                                giftCards = chosenGifts,
                            }
                        end
                    end
                end
            end
        end
    end
    return best
end

local function botPickAnyBuild(color, extraGold)
    local build = botPickBuild(color, extraGold)
    if build then return build end
    return botPickCardinalBorrowBuild(color, extraGold)
end

local function botPickFrameworkBuild(color)
    if not hasUnique(color, 'Framework') then return nil end
    if G.frameworkMode or G.frameworkResume or G.frameworkPendingBuild then return nil end
    if (G.buildLimit or 0) <= 0 then return nil end
    -- Framework is a payment method, not an extra build beyond the limit.
    if (G.buildCount or 0) >= (G.buildLimit or 0) then return nil end

    local hand = botGetHand(color)
    local best = nil
    local hasQuarry = hasUnique(color, 'Quarry')
    for _, card in ipairs(hand) do
        local alreadyBuilt = G.cityNames[color] and G.cityNames[color][card.name]
        local duplicateAllowed = hasQuarry
        if card.cost >= 4
           and card.name ~= 'Necropolis'
           and card.name ~= 'Secret Vault'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and (not alreadyBuilt or duplicateAllowed) then
            if not best or card.cost > best.faceValue then
                best = {
                    name = card.name,
                    cost = 0,
                    faceValue = card.cost,
                    obj = card.obj,
                    dtype = card.dtype,
                    useFramework = true,
                }
            end
        end
    end

    if best and math.random() <= 0.10 then
        return nil
    end
    return best
end

local function botIncomeBoostDistrictType(guid)
    if guid == GUID.king or guid == GUID.emperor then return 'noble' end
    if guid == GUID.bishop or guid == GUID.abbot then return 'religious' end
    if guid == GUID.merchant or guid == GUID.trader then return 'trade' end
    if guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then return 'military' end
    return nil
end

local function botCurrentIncomeAbilityGold(color, guid)
    local dtype = botIncomeBoostDistrictType(guid)
    if not dtype then return 0 end
    local inc = countDistrictType(color, dtype)
    if guid == GUID.merchant then
        return inc + 1
    end
    return inc
end

local function botPickPreAbilityIncomeBuild(color)
    local guid = G.currentChar
    local boostType = botIncomeBoostDistrictType(guid)
    if not boostType then return nil end
    if G.witchOnHold or (G.buildLimit or 1) == 0 then return nil end

    local goldAfterGather = (G.gold[color] or 0) + (G.hasGathered and 0 or 2)
    local hand = botGetHand(color)
    local hasQuarry = hasUnique(color, 'Quarry')
    local traderLockedToTrade = (guid == GUID.trader and (G.buildCount or 0) >= 1)
    local candidate = nil

    for _, card in ipairs(hand) do
        local alreadyBuilt = G.cityNames[color] and G.cityNames[color][card.name]
        local duplicateAllowed = hasQuarry
        local traderBuildAllowed = (not traderLockedToTrade) or card.dtype == 'trade'
        if card.dtype == boostType
           and card.name ~= 'Secret Vault'
           and card.name ~= 'Necropolis'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and (not alreadyBuilt or duplicateAllowed)
           and traderBuildAllowed then
            local cost = card.cost
            if card.dtype == 'unique' then
                cost = adjustedBuildCost(color, card.dtype, cost)
            end
            if cost <= goldAfterGather then
                local prefer = false
                if not candidate then
                    prefer = true
                elseif cost < candidate.cost then
                    prefer = true
                elseif cost == candidate.cost and card.cost > (candidate.faceValue or candidate.cost) then
                    prefer = true
                end
                if prefer then
                    candidate = {
                        name = card.name,
                        cost = cost,
                        faceValue = card.cost,
                        obj = card.obj,
                        dtype = card.dtype,
                    }
                end
            end
        end
    end

    if not candidate then return nil end

    local citySize = G.citySize[color] or 0
    local nearFinish = citySize >= cityThreshold() - 1
    local prebuildValue = 1
    if guid == GUID.abbot then
        prebuildValue = 1.25
    elseif guid == GUID.merchant then
        prebuildValue = 1.1
    end
    if nearFinish then
        prebuildValue = prebuildValue + 0.75
    end
    if candidate.cost > (prebuildValue + 1.5) then
        return nil
    end

    local abilityGoldNow = botCurrentIncomeAbilityGold(color, guid)
    local goldIfAbilityFirst = goldAfterGather + abilityGoldNow
    local goldIfPrebuildThenAbility = goldAfterGather - candidate.cost + abilityGoldNow + 1
    for _, card in ipairs(hand) do
        local alreadyBuilt = G.cityNames[color] and G.cityNames[color][card.name]
        local duplicateAllowed = hasQuarry
        local traderBuildAllowed = (not traderLockedToTrade) or card.dtype == 'trade'
        if card.name ~= candidate.name
           and card.name ~= 'Secret Vault'
           and card.name ~= 'Necropolis'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and (not alreadyBuilt or duplicateAllowed)
           and traderBuildAllowed then
            local otherCost = card.cost
            if card.dtype == 'unique' then
                otherCost = adjustedBuildCost(color, card.dtype, otherCost)
            end
            if otherCost > candidate.cost
               and otherCost <= goldIfAbilityFirst
               and otherCost > goldIfPrebuildThenAbility then
                return nil
            end
        end
    end

    if math.random() <= 0.35 then
        return nil
    end

    return candidate
end

-- Returns the opponent with the biggest city (by score), excluding `color`
local function botBiggestCity(color)
    local best, bestS = nil, -1
    for _, c in ipairs(G.players) do
        if c ~= color and (G.cityScore[c] or 0) > bestS then
            best = c; bestS = G.cityScore[c]
        end
    end
    return best
end

-- Use any available interactive unique district abilities during the bot's turn.
-- Calls onDone() when finished (may be async if multiple abilities chain).
local function botUseUniqueAbilities(color, onDone)
    -- Bewitched bots gather only. Witch bots use uniques on resume, with the Witch's city.
    if witchBewitchedGatherOnly and witchBewitchedGatherOnly() then
        onDone()
        return
    end
    if G.currentChar == GUID.witch and not G.witchResuming then
        onDone()
        return
    end
    if BOT and BOT.shouldForgetUnique and BOT.shouldForgetUnique(color) then
        if G.debugMode then
            print('[BOT DBG] '..color..'('..BOT.diffLabel(color)..') forgot a district ability this turn')
        end
        onDone()
        return
    end
    -- Laboratory: discard cheapest hand card for 2g — do this if bot can't afford anything
    if hasUnique(color, 'Laboratory') and not G.labUsed and not G.labPending then
        local build = botPickAnyBuild(color, 0)
        if not build then
            -- Find cheapest card in hand to throw away
            local hand = botGetHand(color)
            local cheapCard, cheapCost = nil, math.huge
            for _, c in ipairs(hand) do
                if c.cost < cheapCost then cheapCost = c.cost; cheapCard = c end
            end
            if cheapCard then
                G.labUsed = true
                -- Put card back into bottom of deck, gain 2g
                pcall(function()
                    cheapCard.obj.setPosition({x=0, y=3, z=0})  -- escape hand zone
                    Wait.time(function() discardToBottom(cheapCard.obj) end, 0.15)
                end)
                Wait.time(function()
                    giveGold(color, 2)
                    printToAll('🤖  '..color..' (Bot/Laboratory) discarded '..cheapCard.name..' for 2g.',{0.7,0.8,1.0})
                    updateGoldUI()
                    botUseUniqueAbilities(color, onDone)  -- check remaining abilities
                end, 0.5)
                return
            end
        end
    end

    -- Smithy: pay 2g, draw 3 cards — use when the hand is weak or gold can spare 2
    if hasUnique(color, 'Smithy') and not G.smithyUsed then
        local build = botPickAnyBuild(color, 0)
        local goldNow = G.gold[color] or 0
        local handNow = botGetHand(color)
        local weakHand = (#handNow <= 2) or (not build)
        if weakHand and goldNow >= 2 and (not build or goldNow >= ((build.cost or 0) + 2) or (build.faceValue or 0) <= 2) then
            G.smithyUsed = true
            takeGold(color, 2)
            local deck = findDistrictDeck()
            if deck then deck.deal(3, color) end
            updateGoldUI()
            printToAll('🤖  '..color..' (Bot/Smithy) paid 2g, drew 3 cards.',{0.7,0.8,1.0})
            Wait.time(function() botUseUniqueAbilities(color, onDone) end, 0.5)
            return
        end
    end

    -- Museum: tuck cheapest hand card for +1 endgame pt (once per turn)
    if hasUnique(color, 'Museum') and not G.museumUsed then
        local hand = botGetHand(color)
        local planned = botPickAnyBuild(color, 0)
        if #hand > 1 or (planned == nil and #hand > 0) then
            G.museumUsed = true
            local cheapCard, cheapCost = nil, math.huge
            for _, c in ipairs(hand) do
                if planned and c.name == planned.name then
                    -- keep the planned build in hand
                elseif c.cost < cheapCost then
                    cheapCost = c.cost; cheapCard = c
                end
            end
            if not cheapCard then
                for _, c in ipairs(hand) do
                    if c.cost < cheapCost then cheapCost = c.cost; cheapCard = c end
                end
            end
            if cheapCard then
                G.museumCards = G.museumCards or {}
                G.museumCards[color] = G.museumCards[color] or {}
                table.insert(G.museumCards[color], cheapCard.obj.getGUID())
                -- Park card near city temporarily; stackMuseumCards will arrange it
                local pp = PLAYER_POS[color]
                pcall(function()
                    if pp then cheapCard.obj.setPosition({x=pp.x, y=pp.y+2, z=pp.z+6}) end
                end)
                printToAll('🤖  '..color..' (Bot/Museum) tucked '..cheapCard.name..' for +1 endgame pt.',{0.7,0.8,1.0})
                stackMuseumCards(color, 0.5)
            end
            Wait.time(function() botUseUniqueAbilities(color, onDone) end, 1.2)
            return
        end
    end

    -- Armory: sacrifice itself to destroy the most valuable district in the biggest
    -- opposing city when that trade is actually favorable.
    if hasUnique(color, 'Armory') and not G.armoryUsed then
        local target = botBiggestCity(color)
        local myScore = G.cityScore[color] or 0
        local theirScore = target and (G.cityScore[target] or 0) or 0
        if target and target ~= G.bishopColor and theirScore > myScore then
            G.armoryUsed = true
            -- Keep cityCosts / Basilica / beautify in sync with the sacrificed Armory.
            removeDistrictFromCity(color, 'Armory', 3, 'unique')
            -- Move Armory card to deck
            local ap = PLAYER_POS[color]
            if ap then
                for _, o in ipairs(getAllObjects()) do
                    pcall(function()
                        if o.getName() == 'Armory' then
                            local op = o.getPosition()
                            if math.sqrt((op.x-ap.x)^2+(op.z-ap.z)^2) < 20 then
                                discardToBottom(o)
                            end
                        end
                    end)
                end
            end
            -- Find and destroy the highest-value district in the target's city so the
            -- bot uses Armory as a real swing tool instead of trading down.
            local bestObj2, bestCost2 = nil, -1
            for n, _ in pairs(G.cityNames[target] or {}) do
                local d = DISTRICT_DATA[n]
                local districtCard = findDistrictCardInCity(target, n)
                if d and districtCard and n ~= 'Keep' and d[1] > bestCost2 then
                    bestCost2 = d[1]
                    bestObj2 = districtCard
                end
            end
            if bestObj2 and bestCost2 >= 3 then
                local dname  = bestObj2.getName()
                local dType2 = (DISTRICT_DATA[dname] or {0,'unknown'})[2]
                local prevArmoryTargetScore = G.cityScore[target] or 0
                removeDistrictFromCity(target, dname, bestCost2, dType2)
                discardToBottom(bestObj2)
                printToAll('💥  '..color..' (Bot/Armory) destroys '..dname..' in '..target.."'s city!",{1,0.5,0.3})
                announceScoreChange(target, G.cityScore[target] - prevArmoryTargetScore, 'Armory destroyed '..dname)
            end
            Wait.time(function() botUseUniqueAbilities(color, onDone) end, 0.5)
            return
        end
    end

    -- No more abilities to use — proceed
    onDone()
end

local function botEndTurn(color)
    if G.phase ~= 'TURN' then return end
    if color ~= G.currentColor then return end
    if G.turnAdvancePending or G.roundEnding then return end
    if G.magistratePending then
        Wait.time(function() botEndTurn(color) end, 0.4)
        return
    end
    local bewitchedGatherOnly = (G.bewitchedChar and G.currentChar == G.bewitchedChar)
    if not (G.currentChar == GUID.witch and not G.witchResuming) and not bewitchedGatherOnly then
        applyEndOfTurnUniques(color)
    end
    -- Alchemist refund after Poor House
    if G.currentChar == GUID.alchemist and (G.alchemistGold or 0) > 0 then
        giveGold(color, G.alchemistGold)
        G.alchemistGold = 0
    end
    returnSpyCards()  -- return any Spy-revealed cards to the target
    returnWizardCards(color)  -- return any Wizard-borrowed cards to the target
    btn('btnGold',false); btn('btnDraw',false); btn('btnEnd',false)
    btn('btnAbility',false); btn('btnAbility2',false); btn('btnUniqueAbility',false)
    log('[BOT] '..color..' ended their turn.')

    -- Witch on-hold: just advance turn (bewitched char will trigger resume)
    if G.witchOnHold and color == G.witchColor then
        G.witchOnHold = false
        scheduleAdvanceTurn(0.6)
        return
    end

    -- Bewitched: this bot was the bewitched player — resume witch's turn
    local e = G.turnOrder and G.turnOrder[G.turnStep]
    if e and e.guid == G.bewitchedChar and G.witchColor then
        resumeWitchTurn(e)
        return
    end

    scheduleAdvanceTurn(0.6)
end

local function botExecuteCardinalBorrowBuild(color, build, onDone)
    local pos = PLAYER_POS[color]
    if not pos or not build or not build.obj or not build.borrowTarget or not build.borrowAmount then
        if onDone then onDone(false) end
        return
    end
    if (G.gold[build.borrowTarget] or 0) < build.borrowAmount then
        if onDone then onDone(false) end
        return
    end

    local citySlot = citySlotForPendingDistrict(color)
    local dest, rot = cityDistrictPlacement(color, citySlot)

    pcall(function()
        build.obj.setLock(true)
        if dest then build.obj.setPosition(dest) end
        if rot then build.obj.setRotation(rot) end
    end)

    Wait.time(function()
        pcall(function() build.obj.setLock(false) end)
        Wait.time(function()
            takeGold(build.borrowTarget, build.borrowAmount)
            giveGold(color, build.borrowAmount)

            local result = onDistrictBuilt({
                color        = color,
                cost         = build.cost,
                districtType = build.dtype,
                districtName = build.name,
            })

            if result then
                local theirHand = HAND_POS[build.borrowTarget] or PLAYER_POS[build.borrowTarget]
                local faceZ = (G.bots and G.bots[build.borrowTarget]) and 0 or 180
                for i, gift in ipairs(build.giftCards or {}) do
                    local giftObj = gift.obj or (gift.guid and getObjectFromGUID(gift.guid))
                    if giftObj and theirHand then
                        local dropPos = {x=theirHand.x, y=theirHand.y+4, z=theirHand.z}
                        Wait.time(function()
                            pcall(function()
                                giftObj.setRotation({0,0,faceZ})
                                giftObj.setPosition(dropPos)
                                Wait.time(function()
                                    pcall(function() giftObj.setPosition(theirHand) end)
                                end, 0.1)
                            end)
                        end, (i-1)*0.15)
                    end
                end
                printToAll('🤖  '..color..' (Bot/Cardinal) borrowed '..build.borrowAmount..'g from '..build.borrowTarget..' and built '..build.name..'!',{0.7,0.8,1.0})
                logTo(color,'[BOT] Cardinal borrowed '..build.borrowAmount..'g from '..build.borrowTarget..' and gave '..build.borrowAmount..' district card(s) to build '..build.name..'.')
                logTo(build.borrowTarget,'Cardinal ('..color..') borrowed '..build.borrowAmount..'g and gave you '..build.borrowAmount..' district card(s).')
            else
                takeGold(color, build.borrowAmount)
                giveGold(build.borrowTarget, build.borrowAmount)
                logTo(color,'[BOT] Cardinal borrow build failed.')
            end

            magistrateAfterBuild(result, onDone)
        end, 0.4)
    end, 0.3)
end

function magistrateAfterBuild(result, onDone)
    if result and G.magistratePending then
        Wait.condition(function()
            if onDone then onDone(true) end
        end, function() return G.magistratePending == nil end, 45, function()
            if G.magistratePending then magistrateResolveConfiscation(false) end
            if onDone then onDone(true) end
        end)
        return
    end
    if onDone then onDone(result) end
end

local function botExecuteBuild(color, build, onDone)
    local pos = PLAYER_POS[color]
    if not pos or not build or not build.obj then
        if onDone then onDone(false) end
        return
    end

    local frameworkCard = nil
    if build.useFramework then
        frameworkCard = findDistrictCardInCity(color, 'Framework')
    end

    local citySlot = citySlotForPendingDistrict(color, frameworkCard)
    local dest, rot = cityDistrictPlacement(color, citySlot)

    pcall(function()
        build.obj.setLock(true)
        if rot then build.obj.setRotation(rot) end
        if dest and not build.useFramework then build.obj.setPosition(dest) end
    end)

    Wait.time(function()
        pcall(function() build.obj.setLock(false) end)
        Wait.time(function()
            local prevFrameworkScore = nil
            if build.useFramework then
                prevFrameworkScore = G.cityScore[color] or 0
                removeDistrictFromCity(color, 'Framework', 3, 'unique')
                if frameworkCard then discardToBottom(frameworkCard) end
                if dest then
                    pcall(function()
                        build.obj.setRotation(rot or build.obj.getRotation())
                        build.obj.setPosition({x=dest.x, y=dest.y + 4, z=dest.z})
                    end)
                end
                G.frameworkResume = true
                G.frameworkMode = true
            end

            local result = onDistrictBuilt({
                color        = color,
                cost         = build.useFramework and 0 or build.cost,
                districtType = build.dtype,
                districtName = build.name,
            })

            if build.useFramework then
                G.frameworkMode = false
                G.frameworkResume = false
            end

            if result and build.useFramework then
                if dest then
                    pcall(function()
                        if rot then build.obj.setRotation(rot) end
                        liftThenPlace(build.obj, dest, 0.05)
                    end)
                else
                    moveDistrictCardToCity(color, build.name, build.obj, 0.05)
                end
            end

            if result and build.useFramework then
                announceScoreChange(color, (G.cityScore[color] or 0) - (prevFrameworkScore or 0), 'built '..build.name..' using Framework')
                printToAll('🧱 '..color..' (Bot/Framework) destroyed Framework to build '..build.name..' for free!',{0.8,0.6,1.0})
                logTo(color, '[BOT] Framework built '..build.name..' for free.')
            elseif result then
                printToAll('🤖  '..color..' (Bot) built '..build.name..' ('..build.cost..'g).',{0.7,0.8,1.0})
            end

            if not result and build.useFramework then
                logTo(color, '[BOT] Framework build failed.')
            end
            magistrateAfterBuild(result, onDone)
        end, 0.4)
    end, 0.3)
end

function botAbbotTryCollect(color)
    if G.currentChar ~= GUID.abbot then return false end
    if G.abbotRichUsed then return false end
    if not color then return false end
    local richest, richestGold = richestPlayer(color)
    local myGold = G.gold[color] or 0
    if not (richest and richestGold > myGold) then return false end
    local tied = richestPlayersTied(color)
    if #tied > 1 then richest = tied[math.random(#tied)] end
    takeGold(richest, 1)
    giveGold(color, 1)
    G.abbotRichUsed = true
    logTo(richest, 'Abbot ('..color..') collected 1g from you (richest player).')
    logTo(color, '[BOT] Abbot collected 1g from '..richest..'.')
    return true
end

local function botBuildAndEnd(color)
    -- Build recursively until the bot runs out of legal builds, then end the turn.
    -- This lets Architect / Trader / Scholar / Seer actually spend their extra builds.
    local function finishTurn()
        if botAbbotTryCollect then botAbbotTryCollect(color) end
        Wait.time(function() botEndTurn(color) end, 0.4)
    end

    local function executeBuild(build)
        if true then
            if build.useCardinalBorrow then
                return botExecuteCardinalBorrowBuild(color, build, function(result)
                    if result then
                        Wait.time(function()
                            botUseUniqueAbilities(color, function()
                                Wait.time(function() botBuildAndEnd(color) end, 0.2)
                            end)
                        end, 0.2)
                    else
                        finishTurn()
                    end
                end)
            end
            return botExecuteBuild(color, build, function(result)
                if result then
                    Wait.time(function()
                        botUseUniqueAbilities(color, function()
                            Wait.time(function() botBuildAndEnd(color) end, 0.2)
                        end)
                    end, 0.2)
                else
                    finishTurn()
                end
            end)
        end

        -- Legacy inline build path retained only as reference.
        --[[ 
        local pos = PLAYER_POS[color]
        if not pos or not build.obj then
            finishTurn()
            return
        end

        local citySlot = G.citySize[color] or 0
        if build.useFramework then
            citySlot = math.max(0, citySlot - 1)
        end
        local dest, rot = cityDistrictPlacement(color, citySlot)

        pcall(function()
            build.obj.setLock(true)
            if dest then build.obj.setPosition(dest) end
            if rot then build.obj.setRotation(rot) end
        end)

        Wait.time(function()
            pcall(function() build.obj.setLock(false) end)
            Wait.time(function()
                local prevFrameworkScore = nil
                if build.useFramework then
                    local frameworkCard = findDistrictCardInCity(color, 'Framework')
                    prevFrameworkScore = G.cityScore[color] or 0
                    removeDistrictFromCity(color, 'Framework', 3, 'unique')
                    if frameworkCard then discardToBottom(frameworkCard) end
                    G.frameworkResume = true
                    G.frameworkMode = true
                end

                local result = onDistrictBuilt({
                    color        = color,
                    cost         = build.useFramework and 0 or build.cost,
                    districtType = build.dtype,
                    districtName = build.name,
                })

                if build.useFramework then
                    G.frameworkMode = false
                    G.frameworkResume = false
                end

                if result and build.useFramework then
                    local faceValue = build.faceValue or ((DISTRICT_DATA[build.name] or {0})[1] or 0)
                    G.cityScore[color] = (G.cityScore[color] or 0) + faceValue
                    if G.cityCosts and G.cityCosts[color] then
                        for i = #G.cityCosts[color], 1, -1 do
                            if G.cityCosts[color][i] == 0 then
                                G.cityCosts[color][i] = faceValue
                                break
                            end
                        end
                    end
                    announceScoreChange(color, (G.cityScore[color] or 0) - (prevFrameworkScore or 0), 'built '..build.name..' using Framework')
                    printToAll('🧱 '..color..' (Bot/Framework) destroyed Framework to build '..build.name..' for free!',{0.8,0.6,1.0})
                    logTo(color, '[BOT] Framework built '..build.name..' for free.')
                elseif result then
                    printToAll('🤖  '..color..' (Bot) built '..build.name..' ('..build.cost..'g).',{0.7,0.8,1.0})
                end

                if result then
                    Wait.time(function()
                        botUseUniqueAbilities(color, function()
                            Wait.time(function() botBuildAndEnd(color) end, 0.2)
                        end)
                    end, 0.2)
                else
                    if build.useFramework then
                        logTo(color, '[BOT] Framework build failed.')
                    end
                    finishTurn()
                end
            end, 0.4)
        end, 0.3)
        ]]
    end

    -- Witch on-hold: no building allowed, just end turn
    if G.witchOnHold or (G.buildLimit or 1) == 0 then
        finishTurn()
        return
    end

    local build = nil
    local buildLimitReached = (G.buildLimit or 0) > 0 and (G.buildCount or 0) >= (G.buildLimit or 0)
    if G.currentChar == GUID.trader then buildLimitReached = false end
    if buildLimitReached then
        build = botPickFrameworkBuild(color)
    else
        build = botPickAnyBuild(color, 0)
        if not build then
            -- Framework can pay for a remaining legal build the bot cannot afford.
            build = botPickFrameworkBuild(color)
        end
    end
    if build then
        executeBuild(build)
    else
        finishTurn()
    end
end

-- Returns a random opponent color (excluding `color`), or nil if none
local function botRandomOpponent(color)
    local opts = {}
    for _, c in ipairs(G.players) do
        if c ~= color then table.insert(opts, c) end
    end
    if #opts == 0 then return nil end
    return opts[math.random(#opts)]
end

-- Returns the opponent with the most gold, excluding `color`
local function botRichestOpponent(color)
    local best, bestG = nil, -1
    for _, c in ipairs(G.players) do
        if c ~= color and (G.gold[c] or 0) > bestG then
            best = c; bestG = G.gold[c]
        end
    end
    return best, bestG
end

-- Returns a random rank from G.gameCast that belongs to an opponent and isn't the bot
local function botPickTargetRank(color, exclude)
    local opts = {}
    for rank, guid in pairs(G.gameCast or {}) do
        local owner = nil
        for c, g in pairs(G.chosenBy) do if g==guid then owner=c; break end end
        if not owner then for c,g in pairs(G.chosenBy2 or {}) do if g==guid then owner=c; break end end end
        if owner and owner ~= color and (not exclude or guid ~= exclude) and rank ~= 1
           and guid ~= G.killedChar and guid ~= G.bewitchedChar then
            table.insert(opts, {rank=rank, guid=guid, color=owner})
        end
    end
    if #opts == 0 then return nil end
    return opts[math.random(#opts)]
end

local BOT_DISTRICT_TYPES = {'noble','religious','trade','military','unique'}

local function botHandStats(color)
    local stats = {count=0, total=0, bestCost=0, cheapCount=0, duplicateCount=0}
    for _, card in ipairs(botGetHand(color)) do
        stats.count = stats.count + 1
        stats.total = stats.total + card.cost
        if card.cost > stats.bestCost then stats.bestCost = card.cost end
        if card.cost <= 2 then stats.cheapCount = stats.cheapCount + 1 end
        if G.cityNames[color] and G.cityNames[color][card.name] then
            stats.duplicateCount = stats.duplicateCount + 1
        end
    end
    return stats
end

local function botBuildGapStats(color)
    local stats = {bestGap=nil, legalCount=0, nearMissCount=0, cheapLegal=0}
    local gold = G.gold[color] or 0
    local hasQuarry = hasUnique(color, 'Quarry')
    local traderLockedToTrade = (G.currentChar == GUID.trader and (G.buildCount or 0) >= 1)
    for _, card in ipairs(botGetHand(color)) do
        local duplicate = G.cityNames[color] and G.cityNames[color][card.name]
        local traderBuildAllowed = (not traderLockedToTrade) or card.dtype == 'trade'
        if card.name ~= 'Secret Vault'
           and card.name ~= 'Necropolis'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and traderBuildAllowed
           and (not duplicate or hasQuarry) then
            local cost = card.cost
            if card.dtype == 'unique' then cost = adjustedBuildCost(color, card.dtype, cost) end
            local gap = math.max(0, cost - gold)
            stats.legalCount = stats.legalCount + 1
            if cost <= 2 then stats.cheapLegal = stats.cheapLegal + 1 end
            if gap <= 4 then stats.nearMissCount = stats.nearMissCount + 1 end
            if stats.bestGap == nil or gap < stats.bestGap then
                stats.bestGap = gap
            end
        end
    end
    return stats
end

local function botEstimateBuildValue(color, extraGold)
    local gold = (G.gold[color] or 0) + (extraGold or 0)
    local best = 0
    local hasQuarry = hasUnique(color, 'Quarry')
    for _, card in ipairs(botGetHand(color)) do
        local duplicate = G.cityNames[color] and G.cityNames[color][card.name]
        local cost = card.cost
        if card.dtype == 'unique' then cost = adjustedBuildCost(color, card.dtype, cost) end
        if card.name ~= 'Secret Vault'
           and isDistrictBuildLegal(color, card.name, card.dtype)
           and (not duplicate or hasQuarry)
           and cost <= gold and cost > best then
            best = cost
        end
    end
    return best
end

local function botShouldTakeGoldOnGather(color)
    if BOT and BOT.chooseGather then
        local takeGold = BOT.chooseGather(color)
        if takeGold ~= nil then return takeGold end
    end
    local buildWithGold = botPickAnyBuild(color, 2)
    if buildWithGold then
        return true
    end

    local handStats = botHandStats(color)
    local gapStats = botBuildGapStats(color)
    if gapStats.legalCount == 0 then
        return false
    end

    local score = 0
    local currentBest = botEstimateBuildValue(color, 0)
    local bestWithGold = botEstimateBuildValue(color, 2)
    local citySize = G.citySize[color] or 0
    local threshold = cityThreshold()

    if bestWithGold > currentBest then
        score = score + 6
    end
    if gapStats.bestGap and gapStats.bestGap <= 3 then
        score = score + 8
    elseif gapStats.bestGap and gapStats.bestGap <= 4 then
        score = score + 5
    end
    if gapStats.nearMissCount >= 2 then
        score = score + 4
    end
    if handStats.cheapCount >= 2 or gapStats.cheapLegal >= 2 then
        score = score + 4
    end
    if handStats.count >= 4 then
        score = score + 2
    end
    if citySize >= threshold - 2 then
        score = score + 6
    end
    if handStats.duplicateCount >= math.max(2, handStats.count - 1) then
        score = score - 6
    end
    if handStats.count <= 1 then
        score = score - 8
    elseif handStats.count == 2 then
        score = score - 3
    end
    if handStats.bestCost >= 5 and handStats.cheapCount == 0 then
        score = score - 2
    end

    return score >= 8
end

local function botRankThreatScore(color, target)
    local owner = target.color
    local score = 0
    score = score + (G.cityScore[owner] or 0) * 3
    score = score + (G.citySize[owner] or 0) * 4
    score = score + (G.gold[owner] or 0) * 1.5
    score = score + botEstimateBuildValue(owner, 0) * 2
    if target.guid == GUID.king or target.guid == GUID.emperor or target.guid == GUID.patrician then score = score + 4 end
    if target.guid == GUID.architect or target.guid == GUID.scholar or target.guid == GUID.navigator then score = score + 6 end
    return score + target.rank
end

local function botBestTargetRank(color, excludeGuid, scorer)
    local best, bestScore = nil, -math.huge
    for rank, guid in pairs(G.gameCast or {}) do
        local owner = nil
        for c, g in pairs(G.chosenBy or {}) do if g == guid then owner = c break end end
        if not owner then
            for c, g in pairs(G.chosenBy2 or {}) do if g == guid then owner = c break end end
        end
        if owner and owner ~= color and rank ~= 1 and guid ~= excludeGuid
           and guid ~= G.killedChar and guid ~= G.bewitchedChar then
            local candidate = {rank=rank, guid=guid, color=owner}
            local score = scorer and scorer(candidate) or botRankThreatScore(color, candidate)
            if score > bestScore then
                best = candidate
                bestScore = score
            end
        end
    end
    return best, bestScore
end

-- Use only public information about the cast when picking a target rank.
-- This avoids bots cheating by looking up who secretly owns each character.
local function botBestPublicRankTarget(excludeGuid, scorer)
    local best, bestScore = nil, -math.huge
    for rank, guid in pairs(G.gameCast or {}) do
        if rank ~= 1 and guid ~= excludeGuid and guid ~= G.killedChar and guid ~= G.bewitchedChar
           and guid ~= G.currentChar and not (BOT and BOT.isFaceUpDiscard and BOT.isFaceUpDiscard(guid)) then
            local candidate = {rank=rank, guid=guid}
            local score = scorer and scorer(candidate) or rank
            if score > bestScore then
                best = candidate
                bestScore = score
            end
        end
    end
    return best, bestScore
end

local function botSeenCharSet(color)
    local seen = G.botSeenChars and G.botSeenChars[color]
    if seen and seen.round == G.roundNumber then
        return seen.guids or {}
    end
    return {}
end

-- Pick among the strongest public target ranks, but allow a little randomness
-- inside a narrow score band so Witch does not feel perfectly scripted.
botBestPublicRankTargetRandomized = function(excludeGuid, scorer)
    local candidates = {}
    local topScore = -math.huge
    for rank, guid in pairs(G.gameCast or {}) do
        if rank ~= 1 and guid ~= excludeGuid and guid ~= G.killedChar and guid ~= G.bewitchedChar
           and guid ~= G.currentChar and not (BOT and BOT.isFaceUpDiscard and BOT.isFaceUpDiscard(guid)) then
            local candidate = {rank=rank, guid=guid, label='rank '..rank..' '..(CHAR_NAME[guid] or '?')}
            local score = scorer and scorer(candidate) or rank
            candidate.score = score
            candidate.reason = 'public rank inference'
            table.insert(candidates, candidate)
            if score > topScore then topScore = score end
        end
    end
    if #candidates == 0 then return nil, nil end
    if BOT and BOT.pick then
        local picked = BOT.pick(G.currentColor, candidates, 'targeted')
        if picked then return {rank=picked.rank, guid=picked.guid}, picked.score end
    end
    table.sort(candidates, function(a, b)
        if a.score == b.score then return a.rank < b.rank end
        return a.score > b.score
    end)
    local shortlist = {}
    local floorScore = topScore - 4
    for _, candidate in ipairs(candidates) do
        if candidate.score >= floorScore then table.insert(shortlist, candidate) end
    end
    local totalWeight = 0
    for _, candidate in ipairs(shortlist) do
        candidate.weight = math.max(1, math.floor(candidate.score - floorScore + 1))
        totalWeight = totalWeight + candidate.weight
    end
    local roll = math.random(totalWeight)
    local running = 0
    for _, candidate in ipairs(shortlist) do
        running = running + candidate.weight
        if roll <= running then
            return {rank=candidate.rank, guid=candidate.guid}, candidate.score
        end
    end
    local fallback = shortlist[1]
    return fallback and {rank=fallback.rank, guid=fallback.guid} or nil, fallback and fallback.score or nil
end

local function botVisibleRiskFromRankEight(color)
    local risk = 0
    for name, _ in pairs(G.cityNames[color] or {}) do
        local d = DISTRICT_DATA[name]
        if d then
            if d[1] >= 4 then risk = risk + 3 end
            if name == 'Keep' then risk = risk - 4 end
            if name == 'Monument' or name == 'Dragon Gate' or name == 'Town Hall' then
                risk = risk + 2
            end
        end
    end
    if (G.citySize[color] or 0) >= cityThreshold() - 1 then risk = risk + 6 end
    return risk
end

local function botPublicCharacterFitForPlayer(observerColor, playerColor, guid, role)
    local score = 0
    local citySize = G.citySize[playerColor] or 0
    local cityScore = G.cityScore[playerColor] or 0
    local gold = G.gold[playerColor] or 0
    local threshold = cityThreshold()
    local nearFinish = citySize >= threshold - 1
    local closeFinish = citySize >= threshold - 2
    local tradeCount = countDistrictType(playerColor, 'trade')
    local nobleCount = countDistrictType(playerColor, 'noble')
    local religiousCount = countDistrictType(playerColor, 'religious')
    local militaryCount = countDistrictType(playerColor, 'military')
    local myGold = G.gold[observerColor] or 0
    local myRankEightRisk = botVisibleRiskFromRankEight(observerColor)

    score = score + citySize * 1.5 + cityScore * 0.8

    if guid == GUID.architect then
        score = score + gold * 2.4 + citySize * 1.8
        if nearFinish then score = score + 18 elseif closeFinish then score = score + 9 end
    elseif guid == GUID.navigator or guid == GUID.scholar then
        score = score + gold * 0.5 + citySize * 1.2
        if nearFinish then score = score + 15 elseif closeFinish then score = score + 8 end
    elseif guid == GUID.merchant or guid == GUID.trader then
        score = score + tradeCount * 5 + math.max(0, 5 - gold)
    elseif guid == GUID.king or guid == GUID.emperor or guid == GUID.patrician then
        score = score + nobleCount * 5 + citySize
        if guid == GUID.king and role == 'assassin' then score = score - 2 end
    elseif guid == GUID.bishop or guid == GUID.abbot or guid == GUID.cardinal then
        score = score + religiousCount * 4
        if nearFinish then score = score + 4 end
    elseif guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then
        score = score + militaryCount * 4.5 + myRankEightRisk
        if nearFinish then score = score + 5 end
    elseif guid == GUID.magician or guid == GUID.wizard or guid == GUID.seer then
        score = score + math.max(0, 4 - gold) * 1.8 + math.max(0, 3 - citySize) * 1.2
        if role == 'assassin' and guid == GUID.magician then score = score + 2 end
    elseif guid == GUID.thief then
        score = score + math.max(0, myGold - 2) * 2.5
    elseif guid == GUID.blackmailer then
        score = score + math.max(0, myGold - 2) * 1.8
    elseif guid == GUID.artist then
        score = score + citySize + math.floor(cityScore / 3)
    else
        score = score + citySize + gold * 0.5
    end

    if role == 'witch' then
        if guid == GUID.architect or guid == GUID.scholar or guid == GUID.navigator then score = score + 3 end
        if nearFinish then score = score + 4 end
    elseif role == 'assassin' then
        if guid == GUID.thief and myGold >= 4 then score = score + 5 end
        if guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then score = score + 2 end
    end

    return score
end

botPublicStrategicRankScore = function(color, candidate, role)
    local seenChars = botSeenCharSet(color)
    local bestFit = -math.huge
    for _, playerColor in ipairs(G.players or {}) do
        if playerColor ~= color then
            local fit = botPublicCharacterFitForPlayer(color, playerColor, candidate.guid, role)
            if fit > bestFit then bestFit = fit end
        end
    end
    if bestFit == -math.huge then bestFit = candidate.rank end
    local score = bestFit + candidate.rank * 0.25
    if seenChars[candidate.guid] then score = score + 3 end
    return score
end

local function botPublicBlackmailerFitForPlayer(observerColor, playerColor, guid)
    local score = botPublicCharacterFitForPlayer(observerColor, playerColor, guid, 'blackmailer')
    local citySize = G.citySize[playerColor] or 0
    local gold = G.gold[playerColor] or 0
    local threshold = cityThreshold()
    local nearFinish = citySize >= threshold - 1
    local closeFinish = citySize >= threshold - 2
    local myGold = G.gold[observerColor] or 0

    score = score + gold * 0.8

    if guid == GUID.architect then
        score = score + 8
        if nearFinish then score = score + 8 elseif closeFinish then score = score + 4 end
    elseif guid == GUID.scholar or guid == GUID.navigator then
        score = score + 6
        if nearFinish then score = score + 6 elseif closeFinish then score = score + 3 end
    elseif guid == GUID.merchant or guid == GUID.trader or guid == GUID.alchemist then
        score = score + 4 + math.max(0, 4 - gold)
    elseif guid == GUID.cardinal or guid == GUID.abbot then
        score = score + 3 + math.max(0, 3 - gold)
    elseif guid == GUID.king or guid == GUID.emperor or guid == GUID.patrician then
        score = score + 3
    elseif guid == GUID.thief then
        score = score + math.max(0, myGold - 2) * 1.8
    elseif guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then
        score = score + botVisibleRiskFromRankEight(observerColor) * 0.7
    elseif guid == GUID.magician or guid == GUID.wizard or guid == GUID.seer then
        score = score + math.max(0, 3 - gold) * 1.4
    elseif guid == GUID.artist then
        score = score + citySize
    end

    return score
end

local function botPublicBlackmailerRankScore(color, candidate)
    local seenChars = botSeenCharSet(color)
    local bestFit = -math.huge
    for _, playerColor in ipairs(G.players or {}) do
        if playerColor ~= color then
            local fit = botPublicBlackmailerFitForPlayer(color, playerColor, candidate.guid)
            if fit > bestFit then bestFit = fit end
        end
    end
    if bestFit == -math.huge then bestFit = candidate.rank end
    local score = bestFit + candidate.rank * 0.2
    if seenChars[candidate.guid] then score = score + 2.5 end
    return score
end

local function botBlackmailerBluffGroup(guid)
    if guid == GUID.architect or guid == GUID.scholar or guid == GUID.navigator then return 'tempo' end
    if guid == GUID.merchant or guid == GUID.trader or guid == GUID.alchemist
       or guid == GUID.cardinal or guid == GUID.abbot then
        return 'economy'
    end
    if guid == GUID.king or guid == GUID.emperor or guid == GUID.patrician then return 'crown' end
    if guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal or guid == GUID.bishop then
        return 'pressure'
    end
    if guid == GUID.magician or guid == GUID.wizard or guid == GUID.seer then return 'cards' end
    if guid == GUID.thief or guid == GUID.blackmailer then return 'disruption' end
    if guid == GUID.artist or guid == GUID.taxcollector then return 'value' end
    return 'misc'
end

local function botWeightedBlackmailerCandidatePick(candidates, band)
    if #candidates == 0 then return nil end
    local topScore = -math.huge
    for _, candidate in ipairs(candidates) do
        if candidate.score > topScore then topScore = candidate.score end
    end
    local cutoff = topScore - (band or 5)
    local shortlist = {}
    local totalWeight = 0
    for _, candidate in ipairs(candidates) do
        if candidate.score >= cutoff then
            candidate.weight = math.max(1, math.floor(candidate.score - cutoff + 1))
            totalWeight = totalWeight + candidate.weight
            table.insert(shortlist, candidate)
        end
    end
    if #shortlist == 0 then return nil end
    local roll = math.random(totalWeight)
    local running = 0
    for _, candidate in ipairs(shortlist) do
        running = running + candidate.weight
        if roll <= running then return candidate end
    end
    return shortlist[1]
end

-- Nested function scope: keep main-chunk locals under Lua's 200 limit (bot AI helpers).
-- do...end is NOT enough — locals still count toward the enclosing function.
;(function()
local function botBestBlackmailerTargets(color)
    local baseCandidates = {}
    for rank, guid in pairs(G.gameCast or {}) do
        if rank ~= 1 and guid and guid ~= G.killedChar and guid ~= G.bewitchedChar
           and guid ~= G.currentChar and not (BOT and BOT.isFaceUpDiscard and BOT.isFaceUpDiscard(guid)) then
            table.insert(baseCandidates, {
                rank = rank,
                guid = guid,
                score = botPublicBlackmailerRankScore(color, {rank=rank, guid=guid}),
            })
        end
    end
    table.sort(baseCandidates, function(a, b)
        if a.score == b.score then return a.rank < b.rank end
        return a.score > b.score
    end)

    local real = botWeightedBlackmailerCandidatePick(baseCandidates, 6)
    if not real then return nil, nil end

    local realGroup = botBlackmailerBluffGroup(real.guid)
    local fakePool = {}
    for _, candidate in ipairs(baseCandidates) do
        if candidate.rank ~= real.rank then
            local decoyScore = candidate.score
            if botBlackmailerBluffGroup(candidate.guid) == realGroup then
                decoyScore = decoyScore + 4
            end
            if math.abs(candidate.rank - real.rank) <= 2 then
                decoyScore = decoyScore + 1.5
            end
            if candidate.score >= real.score - 5 then
                decoyScore = decoyScore + 1
            elseif candidate.score < real.score - 12 then
                decoyScore = decoyScore - 2
            end
            table.insert(fakePool, {
                rank = candidate.rank,
                guid = candidate.guid,
                score = decoyScore,
            })
        end
    end

    local fake = botWeightedBlackmailerCandidatePick(fakePool, 7)
    if not fake then
        for _, candidate in ipairs(baseCandidates) do
            if candidate.rank ~= real.rank then
                fake = {rank=candidate.rank, guid=candidate.guid}
                break
            end
        end
    end
    if not fake then return nil, nil end

    return {rank=real.rank, guid=real.guid}, {rank=fake.rank, guid=fake.guid}
end

-- Magistrate should bluff from public board state only.
-- The real warrant aims at the rank most likely to produce a valuable first build,
-- while blank warrants stay close to other plausible public threats.
local function botPublicMagistrateFitForPlayer(observerColor, playerColor, guid)
    local citySize = G.citySize[playerColor] or 0
    local cityScore = G.cityScore[playerColor] or 0
    local gold = G.gold[playerColor] or 0
    local threshold = cityThreshold()
    local nearFinish = citySize >= threshold - 1
    local closeFinish = citySize >= threshold - 2
    local tradeCount = countDistrictType(playerColor, 'trade')
    local nobleCount = countDistrictType(playerColor, 'noble')
    local religiousCount = countDistrictType(playerColor, 'religious')
    local militaryCount = countDistrictType(playerColor, 'military')
    local uniqueCount = countDistrictType(playerColor, 'unique')
    local score = citySize * 1.9 + cityScore * 0.9 + gold * 1.15

    if nearFinish then
        score = score + 11
    elseif closeFinish then
        score = score + 5
    end

    if guid == GUID.architect then
        score = score + 24 + gold * 1.9 + citySize * 2.3
        if nearFinish then score = score + 14 elseif closeFinish then score = score + 7 end
    elseif guid == GUID.scholar then
        score = score + 18 + gold * 0.9 + citySize * 1.9
        if nearFinish then score = score + 12 elseif closeFinish then score = score + 6 end
    elseif guid == GUID.navigator then
        score = score + 17 + citySize * 1.5
        if gold <= 2 then score = score + 5 end
        if nearFinish then score = score + 10 elseif closeFinish then score = score + 5 end
    elseif guid == GUID.merchant or guid == GUID.trader then
        score = score + 12 + tradeCount * 4.5 + math.max(0, 6 - gold)
    elseif guid == GUID.alchemist then
        score = score + 10 + gold * 1.2 + uniqueCount
    elseif guid == GUID.cardinal then
        score = score + 10 + religiousCount * 3.2 + gold * 1.1
        if nearFinish then score = score + 4 end
    elseif guid == GUID.king or guid == GUID.emperor or guid == GUID.patrician then
        score = score + 9 + nobleCount * 4.2 + citySize
        if nearFinish then score = score + 3 end
    elseif guid == GUID.abbot or guid == GUID.bishop then
        score = score + 7 + religiousCount * 3 + citySize * 0.6
    elseif guid == GUID.magician or guid == GUID.wizard or guid == GUID.seer then
        score = score + 8 + math.max(0, 4 - gold) * 2 + math.max(0, 3 - citySize) * 1.5
    elseif guid == GUID.artist then
        score = score + 6 + citySize * 1.2 + math.floor(cityScore / 4)
    elseif guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then
        score = score + 6 + militaryCount * 3 + uniqueCount
        if nearFinish then score = score + 2 end
    elseif guid == GUID.thief or guid == GUID.blackmailer then
        score = score + 4 + gold * 0.9
    elseif guid == GUID.taxcollector then
        score = score + 3 + citySize + tradeCount
    else
        score = score + citySize + gold * 0.5
    end

    return score
end

local function botPublicMagistrateRankScore(color, candidate)
    local seenChars = botSeenCharSet(color)
    local bestFit = -math.huge
    for _, playerColor in ipairs(G.players or {}) do
        if playerColor ~= color then
            local fit = botPublicMagistrateFitForPlayer(color, playerColor, candidate.guid)
            if fit > bestFit then bestFit = fit end
        end
    end
    if bestFit == -math.huge then bestFit = candidate.rank end
    local score = bestFit + candidate.rank * 0.2
    if seenChars[candidate.guid] then score = score + 2.5 end
    return score
end

local function botMagistrateBluffGroup(guid)
    if guid == GUID.architect or guid == GUID.scholar or guid == GUID.navigator then return 'tempo' end
    if guid == GUID.merchant or guid == GUID.trader or guid == GUID.alchemist
       or guid == GUID.cardinal or guid == GUID.abbot then
        return 'economy'
    end
    if guid == GUID.king or guid == GUID.emperor or guid == GUID.patrician then return 'crown' end
    if guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal or guid == GUID.bishop then
        return 'pressure'
    end
    if guid == GUID.magician or guid == GUID.wizard or guid == GUID.seer then return 'cards' end
    if guid == GUID.thief or guid == GUID.blackmailer then return 'disruption' end
    if guid == GUID.artist or guid == GUID.taxcollector then return 'value' end
    return 'misc'
end

local function botWeightedPublicCandidatePick(candidates, band)
    if #candidates == 0 then return nil end
    local topScore = -math.huge
    for _, candidate in ipairs(candidates) do
        if candidate.score > topScore then topScore = candidate.score end
    end
    local cutoff = topScore - (band or 5)
    local shortlist = {}
    local totalWeight = 0
    for _, candidate in ipairs(candidates) do
        if candidate.score >= cutoff then
            candidate.weight = math.max(1, math.floor(candidate.score - cutoff + 1))
            totalWeight = totalWeight + candidate.weight
            table.insert(shortlist, candidate)
        end
    end
    if #shortlist == 0 then return nil end
    local roll = math.random(totalWeight)
    local running = 0
    for _, candidate in ipairs(shortlist) do
        running = running + candidate.weight
        if roll <= running then return candidate end
    end
    return shortlist[1]
end

local function botPublicTheaterFitForPlayer(observerColor, playerColor, guid)
    local score = botPublicCharacterFitForPlayer(observerColor, playerColor, guid, 'theater')
    local citySize = G.citySize[playerColor] or 0
    local cityScore = G.cityScore[playerColor] or 0
    local gold = G.gold[playerColor] or 0
    local threshold = cityThreshold()
    local nearFinish = citySize >= threshold - 1
    local closeFinish = citySize >= threshold - 2
    local tradeCount = countDistrictType(playerColor, 'trade')
    local nobleCount = countDistrictType(playerColor, 'noble')
    local religiousCount = countDistrictType(playerColor, 'religious')
    local militaryCount = countDistrictType(playerColor, 'military')
    local _, richestGold = botRichestOpponent(playerColor)
    richestGold = richestGold or 0

    if guid == GUID.assassin then
        score = score + 9 + cityScore * 0.25
        if nearFinish then score = score + 5 elseif closeFinish then score = score + 2 end
    elseif guid == GUID.witch then
        score = score + 10 + citySize
        if nearFinish then score = score + 6 elseif closeFinish then score = score + 3 end
    elseif guid == GUID.magistrate then
        score = score + 11 + citySize * 1.1 + gold * 0.8
    elseif guid == GUID.architect then
        score = score + 10 + gold * 1.5 + citySize * 1.4
        if nearFinish then score = score + 8 elseif closeFinish then score = score + 4 end
    elseif guid == GUID.scholar or guid == GUID.navigator then
        score = score + 8 + citySize * 0.9
        if nearFinish then score = score + 6 elseif closeFinish then score = score + 3 end
    elseif guid == GUID.merchant or guid == GUID.trader then
        score = score + tradeCount * 2.2
    elseif guid == GUID.king or guid == GUID.emperor or guid == GUID.patrician then
        score = score + nobleCount * 2.0 + citySize * 0.5
    elseif guid == GUID.bishop or guid == GUID.abbot or guid == GUID.cardinal then
        score = score + religiousCount * 1.8
    elseif guid == GUID.warlord or guid == GUID.diplomat or guid == GUID.marshal then
        score = score + militaryCount * 1.8
    elseif guid == GUID.thief then
        score = score + richestGold * 1.6
    elseif guid == GUID.blackmailer then
        score = score + richestGold * 1.2
    elseif guid == GUID.taxcollector then
        score = score + (G.taxGold or 0) * 1.4 + citySize * 0.6
    end

    return score
end

local function botLikelyTheaterCharsForTarget(ownerColor, targetColor, ownerGuidSet)
    local seenChars = botSeenCharSet(ownerColor)
    local targetCount = ((G.chosenBy2 and G.chosenBy2[targetColor]) and 2) or 1
    local candidates = {}

    for rank, guid in pairs(G.gameCast or {}) do
        if guid and not ownerGuidSet[guid] then
            local score = botPublicTheaterFitForPlayer(ownerColor, targetColor, guid) + rank * 0.1
            if seenChars[guid] then score = score + 2.5 end
            table.insert(candidates, {
                rank = rank,
                guid = guid,
                score = score,
            })
        end
    end

    table.sort(candidates, function(a, b)
        if a.score == b.score then return a.rank < b.rank end
        return a.score > b.score
    end)

    local likely = {}
    for i = 1, math.min(targetCount, #candidates) do
        table.insert(likely, candidates[i])
    end
    return likely
end

-- Theater bots infer likely target hands from public board state and the cards
-- they personally saw during draft; they never read opponents' hidden picks.
botBestFairTheaterSwap = function(ownerColor)
    local ownChoices = {}
    local ownerGuidSet = {}
    if G.chosenBy and G.chosenBy[ownerColor] then
        table.insert(ownChoices, {guid = G.chosenBy[ownerColor]})
        ownerGuidSet[G.chosenBy[ownerColor]] = true
    end
    if G.chosenBy2 and G.chosenBy2[ownerColor] then
        table.insert(ownChoices, {guid = G.chosenBy2[ownerColor]})
        ownerGuidSet[G.chosenBy2[ownerColor]] = true
    end
    if #ownChoices == 0 then return nil end

    local plans = {}
    for _, own in ipairs(ownChoices) do
        local giveSelfValue = botPublicTheaterFitForPlayer(ownerColor, ownerColor, own.guid)
        for _, targetColor in ipairs(G.players or {}) do
            if targetColor ~= ownerColor and G.chosenBy and G.chosenBy[targetColor] then
                local likely = botLikelyTheaterCharsForTarget(ownerColor, targetColor, ownerGuidSet)
                if #likely > 0 then
                    local receiveValue = 0
                    local denyValue = 0
                    for _, candidate in ipairs(likely) do
                        receiveValue = receiveValue + botPublicTheaterFitForPlayer(ownerColor, ownerColor, candidate.guid)
                        denyValue = denyValue + botPublicTheaterFitForPlayer(ownerColor, targetColor, candidate.guid)
                    end
                    receiveValue = receiveValue / #likely
                    denyValue = denyValue / #likely

                    local targetGiftFit = botPublicTheaterFitForPlayer(ownerColor, targetColor, own.guid)
                    local denyWeight = (#likely > 1) and 0.28 or 0.45
                    local score = receiveValue
                        - giveSelfValue * 0.78
                        + denyValue * denyWeight
                        - targetGiftFit * 0.18

                    local targetSize = G.citySize[targetColor] or 0
                    if targetSize >= cityThreshold() - 1 then
                        score = score + 4
                    elseif targetSize >= cityThreshold() - 2 then
                        score = score + 2
                    end
                    if (G.cityScore[targetColor] or 0) > (G.cityScore[ownerColor] or 0) then
                        score = score + 1.5
                    end
                    if (G.gold[targetColor] or 0) >= 6 then
                        score = score + 1.0
                    end

                    table.insert(plans, {
                        targetColor = targetColor,
                        ownerGuid = own.guid,
                        score = score,
                    })
                end
            end
        end
    end

    local picked = botWeightedPublicCandidatePick(plans, 4)
    if picked and picked.score and picked.score > 3 then
        return {
            targetColor = picked.targetColor,
            ownerGuid = picked.ownerGuid,
            score = picked.score,
        }
    end
    return nil
end

local function botBestMagistrateTargets(color)
    local baseCandidates = {}
    for rank, guid in pairs(G.gameCast or {}) do
        if rank ~= 1 and guid and guid ~= G.killedChar and guid ~= G.bewitchedChar
           and guid ~= G.currentChar and not (BOT and BOT.isFaceUpDiscard and BOT.isFaceUpDiscard(guid)) then
            table.insert(baseCandidates, {
                rank = rank,
                guid = guid,
                score = botPublicMagistrateRankScore(color, {rank=rank, guid=guid}),
            })
        end
    end
    table.sort(baseCandidates, function(a, b)
        if a.score == b.score then return a.rank < b.rank end
        return a.score > b.score
    end)

    local real = botWeightedPublicCandidatePick(baseCandidates, 6)
    if not real then return nil, {} end

    local realGroup = botMagistrateBluffGroup(real.guid)
    local blanksPool = {}
    for _, candidate in ipairs(baseCandidates) do
        if candidate.rank ~= real.rank then
            local decoyScore = candidate.score
            if botMagistrateBluffGroup(candidate.guid) == realGroup then
                decoyScore = decoyScore + 5
            end
            if math.abs(candidate.rank - real.rank) <= 2 then
                decoyScore = decoyScore + 1.5
            end
            if candidate.score < real.score - 10 then
                decoyScore = decoyScore - 2
            end
            table.insert(blanksPool, {
                rank = candidate.rank,
                guid = candidate.guid,
                score = decoyScore,
            })
        end
    end

    local blankRanks = {}
    local chosen = {}
    for pickIndex = 1, 2 do
        local available = {}
        for _, candidate in ipairs(blanksPool) do
            if not chosen[candidate.rank] then
                local score = candidate.score
                if pickIndex == 2 and #blankRanks == 1 and math.abs(candidate.rank - blankRanks[1]) <= 2 then
                    score = score + 1
                end
                table.insert(available, {
                    rank = candidate.rank,
                    guid = candidate.guid,
                    score = score,
                })
            end
        end
        local picked = botWeightedPublicCandidatePick(available, 7)
        if not picked then break end
        chosen[picked.rank] = true
        table.insert(blankRanks, picked.rank)
    end

    if #blankRanks < 2 then
        for _, candidate in ipairs(baseCandidates) do
            if candidate.rank ~= real.rank and not chosen[candidate.rank] then
                chosen[candidate.rank] = true
                table.insert(blankRanks, candidate.rank)
                if #blankRanks >= 2 then break end
            end
        end
    end

    return {rank=real.rank, guid=real.guid}, blankRanks
end

local function botDistrictPressureScore(ownerColor, name, cost, dtype)
    local score = cost * 4
    if dtype == 'unique' then score = score + 4 end
    if (G.citySize[ownerColor] or 0) >= cityThreshold() - 1 then score = score + 10 end
    if name == 'Keep' then score = score - 100 end
    if name == 'Monument' then score = score + 5 end
    if G.beautified and G.beautified[ownerColor] and G.beautified[ownerColor][name] then score = score + 2 end
    return score
end

local function botBestWarlordTarget(color)
    local best = nil
    local bestScore = 0
    for targetColor, city in pairs(G.cityNames or {}) do
        if targetColor ~= color and targetColor ~= G.bishopColor and not BOT.rank8CityComplete(targetColor) then
            for name, _ in pairs(city or {}) do
                local d = DISTRICT_DATA[name]
                local districtCard = findDistrictCardInCity(targetColor, name)
                if d and districtCard and name ~= 'Keep' then
                    local destroyCost = BOT.rank8WarlordPay(targetColor, name)
                    if destroyCost <= (G.gold[color] or 0) then
                        local score = botDistrictPressureScore(targetColor, name, d[1], d[2]) - destroyCost * 2
                        if score > bestScore then
                            bestScore = score
                            best = {targetColor=targetColor, name=name, cost=d[1], dtype=d[2], destroyCost=destroyCost, card=districtCard}
                        end
                    end
                end
            end
        end
    end
    return best, bestScore
end

local function botBestDiplomatSwap(color)
    local best = nil
    local bestScore = 0
    for targetColor, city in pairs(G.cityNames or {}) do
        if targetColor ~= color and targetColor ~= G.bishopColor and not BOT.rank8CityComplete(targetColor)
           and next(city or {}) and next(G.cityNames[color] or {}) then
            for myName, _ in pairs(G.cityNames[color] or {}) do
                local myData = DISTRICT_DATA[myName]
                if myData and myName ~= 'Keep' and not (city and city[myName]) then
                    for theirName, _ in pairs(city or {}) do
                        local theirData = DISTRICT_DATA[theirName]
                        if theirData and theirName ~= 'Keep'
                           and not (G.cityNames[color] and G.cityNames[color][theirName]) then
                            local monumentOk = true
                            if theirName == 'Monument' and (physicalCityCount(color) - 1) >= 5 then monumentOk = false end
                            if myName == 'Monument' and (physicalCityCount(targetColor) - 1) >= 5 then monumentOk = false end
                            local myShown = BOT.rank8BuildingCost(color, myName)
                            local theirShown = BOT.rank8BuildingCost(targetColor, theirName)
                                + BOT.rank8GreatWallExtra(targetColor, theirName)
                            local diff = BOT.rank8DiplomatPay(color, myName, targetColor, theirName)
                            if monumentOk and theirShown > myShown and diff <= (G.gold[color] or 0) then
                                local score = botDistrictPressureScore(targetColor, theirName, theirData[1], theirData[2])
                                    - botDistrictPressureScore(color, myName, myData[1], myData[2]) * 0.6
                                    - diff * 2
                                if score > bestScore then
                                    bestScore = score
                                    best = {
                                        targetColor=targetColor,
                                        myDist=myName, myCost=myData[1], myType=myData[2],
                                        theirDist=theirName, theirCost=theirData[1], theirType=theirData[2],
                                        diff=diff
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best, bestScore
end

local function botBestMarshalTarget(color)
    local best = nil
    local bestScore = 0
    for targetColor, city in pairs(G.cityNames or {}) do
        if targetColor ~= color and targetColor ~= G.bishopColor and not BOT.rank8CityComplete(targetColor) then
            for name, _ in pairs(city or {}) do
                local d = DISTRICT_DATA[name]
                local pay = d and BOT.rank8MarshalPay(targetColor, name) or 99
                if d and name ~= 'Keep' and BOT.rank8BuildingCost(targetColor, name) <= 3
                   and pay <= (G.gold[color] or 0)
                   and not (G.cityNames[color] and G.cityNames[color][name]) then
                    local score = botDistrictPressureScore(targetColor, name, d[1], d[2]) - pay * 1.5
                    if score > bestScore then
                        bestScore = score
                        best = {targetColor=targetColor, name=name, cost=d[1], dtype=d[2], pay=pay}
                    end
                end
            end
        end
    end
    return best, bestScore
end

-- Simulate the rank-picker selection for bot
local function botSimulateRankPick(color, rank, mode)
    -- Guard: if the turn has already moved on, do nothing.
    -- Wait.time callbacks (e.g. 0.4s fake blackmail pick) can fire during a different
    -- player's turn if the bot's turn ends faster than expected.
    if G.currentColor ~= color then return end
    -- Build a fake player-like table and call the rank handler directly
    local fakePlayer = { color = color }
    G.targeting = mode   -- set targeting mode so handleRankPick routes correctly
    handleRankPick(fakePlayer, rank)
end

-- Simulate the player-picker selection for bot
local function botSimulatePlayerPick(color, targetColor, mode)
    -- Find the index of targetColor in targetPlayerList
    for i, c in ipairs(G.targetPlayerList or {}) do
        if c == targetColor then
            local fakePlayer = { color = color }
            G.targeting = mode
            handleRankPick(fakePlayer, i)
            return true
        end
    end
    return false
end

-- ── Full per-character bot ability logic ─────────────────────────────────
-- Returns the delay (seconds) the bot turn logic should wait after this
-- before proceeding to gather/build. Most abilities are instant (0.3s).
-- Abilities that involve async UI flows return a longer delay.
local function botDoCharacterAbility(color, onDone)
    local guid = G.currentChar
    if G.abilityUsed then onDone(); return end
    if guid ~= GUID.witch and BOT and BOT.shouldForgetAbility and BOT.shouldForgetAbility(color) then
        if G.debugMode then
            print('[BOT DBG] '..color..'('..BOT.diffLabel(color)..') forgot to use '..tostring(CHAR_NAME[guid] or 'ability'))
        end
        G.abilityUsed = true
        Wait.time(onDone, 0.3)
        return
    end
    G.abilityUsed = true

    -- ── Rank 1 ──
    if guid == GUID.assassin then
        -- Infer the most valuable hidden target from public board state and visible draft info.
        local target = botBestPublicRankTargetRandomized(nil, function(candidate)
            return botPublicStrategicRankScore(color, candidate, 'assassin')
        end)
        if target then
            G.killedChar = target.guid
            printToAll('💀  '..color..' (Bot/Assassin) kills rank '..target.rank..' ('..CHAR_NAME[target.guid]..')!',{0.8,0.3,0.3})
            logTo(color, '[BOT] Assassin killed rank '..target.rank..'.')
        else
            logTo(color, '[BOT] Assassin: explicit pass (no legal target).')
        end
        Wait.time(onDone, 0.4)

    elseif guid == GUID.witch then
        -- Witch uses the same public-info inference model, with extra weight on acceleration.
        local target = botBestPublicRankTargetRandomized(nil, function(candidate)
            return botPublicStrategicRankScore(color, candidate, 'witch')
        end)
        if target then
            G.bewitchedChar = target.guid
            G.witchColor = color
            G.witchOnHold = true   -- witch cannot build until she resumes
            G.buildLimit  = 0      -- no building while on hold
            printToAll('🧙  '..color..' (Bot/Witch) bewitches rank '..target.rank..'!',{0.7,0.4,1.0})
        else
            logTo(color, '[BOT] Witch: explicit pass (no legal target).')
        end
        Wait.time(onDone, 0.4)

    elseif guid == GUID.magistrate and botBestMagistrateTargets then
        -- Magistrate now bluffs from public board-state inference only.
        local target, blankRanks = botBestMagistrateTargets(color)
        if target and blankRanks and #blankRanks >= 2 then
            G.magistrateColor = color
            G.warrantBuilds   = {}

            -- Simulate the exact same three rank-picker clicks a human would make.
            botSimulateRankPick(color, target.rank,       'magistrate_warrant')
            Wait.time(function()
                botSimulateRankPick(color, blankRanks[1], 'magistrate_blank1')
                Wait.time(function()
                    botSimulateRankPick(color, blankRanks[2], 'magistrate_blank2')
                end, 0.3)
            end, 0.3)
        else
            logTo(color, '[BOT] Magistrate: explicit pass (no legal target).')
        end
        Wait.time(onDone, 1.5)

    elseif false and guid == GUID.magistrate then -- legacy hidden-info Magistrate path kept only as reference
        -- Pick real target + 2 distinct blank ranks, then simulate the three rank-picker steps
        local target = botBestTargetRank(color, nil, function(candidate)
            return botRankThreatScore(color, candidate) + botEstimateBuildValue(candidate.color, 0) * 2
        end)
        if target then
            G.magistrateColor = color
            G.warrantBuilds   = {}

            -- Collect up to 2 blank ranks (occupied, ≠ rank 1, ≠ target, ≠ each other)
            local blankRanks = {}
            local usedRanks  = { [target.rank]=true, [1]=true }
            for rank = 2, 9 do
                if #blankRanks >= 2 then break end
                if not usedRanks[rank] and G.gameCast[rank] then
                    table.insert(blankRanks, rank)
                    usedRanks[rank] = true
                end
            end
            -- Fall back: if fewer than 2 blank ranks found, reuse target rank
            while #blankRanks < 2 do table.insert(blankRanks, target.rank) end

            -- Simulate the exact same three rank-picker clicks a human would make
            botSimulateRankPick(color, target.rank,       'magistrate_warrant')
            Wait.time(function()
                botSimulateRankPick(color, blankRanks[1], 'magistrate_blank1')
                Wait.time(function()
                    botSimulateRankPick(color, blankRanks[2], 'magistrate_blank2')
                end, 0.3)
            end, 0.3)
        else
            logTo(color, '[BOT] Magistrate: explicit pass (no legal target).')
        end
        Wait.time(onDone, 1.5)

    -- ── Rank 2 ──
    elseif guid == GUID.thief then
        -- Public-info only: infer a rich / high-tempo rank. Never look up hidden owners.
        local target = botBestPublicRankTargetRandomized(G.killedChar, function(candidate)
            return botPublicStrategicRankScore(color, candidate, 'thief')
        end)
        if target then
            G.robbedChar = target.guid
            G.thiefColor = color
            printToAll('💰  '..color..' (Bot/Thief) targets rank '..target.rank..'.',{1,0.8,0.2})
        else
            logTo(color, '[BOT] Thief: explicit pass (no legal target).')
        end
        Wait.time(onDone, 0.4)

    elseif guid == GUID.blackmailer then
        -- Pick a strong real target and a plausible fake target using public
        -- board-state inference only, with a little randomness in both picks.
        G.blackmailerColor = color
        G.blackmailTargets = {}
        local real, fake = botBestBlackmailerTargets(color)
        if real and fake and real.rank ~= fake.rank then
            -- Simulate blackmail_real pick, then blackmail_fake pick
            botSimulateRankPick(color, real.rank, 'blackmail_real')
            Wait.time(function()
                botSimulateRankPick(color, fake.rank, 'blackmail_fake')
            end, 0.4)
        else
            logTo(color, '[BOT] Blackmailer: explicit pass (not enough legal targets).')
        end
        Wait.time(onDone, 1.5)

    elseif guid == GUID.spy then
        -- Pick a target from public hand size / gold, then legally inspect that hand.
        local options = {}
        for _, candidateColor in ipairs(G.players or {}) do
            if candidateColor ~= color then
                local hs = BOT and BOT.handSize and BOT.handSize(candidateColor) or 0
                local score = hs * 3 + (G.gold[candidateColor] or 0) * 0.8 + (G.citySize[candidateColor] or 0) * 0.4
                table.insert(options, {color=candidateColor, score=score, label=candidateColor, reason='public hand size and gold'})
            end
        end
        local picked = BOT and BOT.pick and BOT.pick(color, options, 'spied')
        local opp = picked and picked.color
        local dtype, matches = 'trade', 0
        if opp then
            -- After naming the target, looking at their hand is legal for Spy.
            local typeCounts = {noble=0, religious=0, trade=0, military=0, unique=0}
            pcall(function()
                local hand = Player[opp] and Player[opp].getHandObjects() or {}
                for _, hcard in ipairs(hand) do
                    local hn = (hcard.getName() or ''):match('^%s*(.-)%s*$')
                    local dd = DISTRICT_DATA[hn]
                    if dd and typeCounts[dd[2]] then typeCounts[dd[2]] = typeCounts[dd[2]] + 1 end
                end
            end)
            local bestTypeScore = -1
            for _, candidateType in ipairs(BOT_DISTRICT_TYPES) do
                if (typeCounts[candidateType] or 0) > bestTypeScore then
                    bestTypeScore = typeCounts[candidateType] or 0
                    dtype = candidateType
                    matches = bestTypeScore
                end
            end
            G.spyData = { color=color, target=opp }
            local goldTake = math.min(matches, G.gold[opp] or 0)
            if goldTake > 0 then takeGold(opp, goldTake); giveGold(color, goldTake) end
            local deck = findDistrictDeck()
            if deck and matches > 0 then deck.deal(matches, color) end
            printToAll('🕵  '..color..' (Bot/Spy) spied on '..opp..'.',{0.7,0.9,0.7})
            logTo(color, '[BOT] Spy found '..matches..' '..dtype..' card(s) in '..opp.."'s hand.")
        else
            logTo(color, '[BOT] Spy: explicit pass (no legal target).')
        end
        Wait.time(onDone, 0.4)

    -- ── Rank 3 ──
    elseif guid == GUID.magician then
        -- Swap using public hand sizes only. Card names in other hands stay hidden.
        local options = {}
        local myCount = BOT and BOT.handSize and BOT.handSize(color) or botHandStats(color).count
        for _, c in ipairs(G.players or {}) do
            if c ~= color then
                local theirCount = BOT and BOT.handSize and BOT.handSize(c) or 0
                local gain = (theirCount - myCount) * 3 + ((G.citySize[c] or 0) - (G.citySize[color] or 0))
                table.insert(options, {color=c, score=gain, label=c, reason='public hand size'})
            end
        end
        table.insert(options, {color=nil, score=1.5, label='redraw', reason='keep own hand and cycle weak cards'})
        local magPick = BOT and BOT.pick and BOT.pick(color, options, 'magician')
        local best = magPick and magPick.color
        local bestGain = magPick and magPick.score or 0
        if best and bestGain >= 3 then
            -- Swap hands
            local myHand, theirHand = {}, {}
            pcall(function()
                local pm = Player[color]; if pm then myHand = pm.getHandObjects() end
                local pt = Player[best];  if pt then theirHand = pt.getHandObjects() end
            end)
            local myHP    = HAND_POS[color]
            local theirHP = HAND_POS[best]
            local faceMe   = (G.bots and G.bots[color]) and 0 or 180
            local faceThem = (G.bots and G.bots[best])  and 0 or 180
            for i, card in ipairs(myHand) do
                local ci, c = i, card
                Wait.time(function()
                    pcall(function()
                        if theirHP then
                            c.setRotation({0,0,faceThem})
                            c.setPosition({x=theirHP.x,y=theirHP.y+4,z=theirHP.z})
                            Wait.time(function() pcall(function() c.setPosition(theirHP) end) end, 0.1)
                        end
                    end)
                end, (ci-1)*0.1)
            end
            for i, card in ipairs(theirHand) do
                local ci, c = i, card
                Wait.time(function()
                    pcall(function()
                        if myHP then
                            c.setRotation({0,0,faceMe})
                            c.setPosition({x=myHP.x,y=myHP.y+4,z=myHP.z})
                            Wait.time(function() pcall(function() c.setPosition(myHP) end) end, 0.1)
                        end
                    end)
                end, (ci-1)*0.1)
            end
            printToAll('🔮  '..color..' (Bot/Magician) swaps hands with '..best..'!',{0.7,0.7,1.0})
        else
            -- Use discard-and-draw when the hand has low-value or duplicate cards.
            local hand = botGetHand(color)
            local protected = botPickBuild(color)
            local discardList = {}
            local used = {}
            for _ = 1, math.min(2, #hand) do
                local worst, worstScore = nil, math.huge
                for _, card in ipairs(hand) do
                    if not used[card.obj.getGUID()] then
                        local score = card.cost
                        if protected and card.name == protected.name then score = score + 50 end
                        if G.cityNames[color] and G.cityNames[color][card.name] then score = score - 3 end
                        if card.cost <= 2 then score = score - 1 end
                        if score < worstScore then
                            worst = card
                            worstScore = score
                        end
                    end
                end
                if worst then
                    used[worst.obj.getGUID()] = true
                    table.insert(discardList, worst)
                end
            end
            if #discardList > 0 then
                for i, card in ipairs(discardList) do
                    local captured = card.obj
                    Wait.time(function()
                        pcall(function()
                            captured.setPosition({x=0, y=3, z=0})
                            Wait.time(function() discardToBottom(captured) end, 0.12)
                        end)
                    end, (i-1) * 0.12)
                end
                local deck = findDistrictDeck()
                if deck then deck.deal(#discardList, color) end
                printToAll('🔮  '..color..' (Bot/Magician) discarded '..#discardList..' card(s) and drew replacements!',{0.7,0.7,1.0})
                logTo(color, '[BOT] Magician used discard-and-draw for '..#discardList..' card(s).')
            else
                logTo(color, '[BOT] Magician: explicit pass (hand already strong).')
            end
        end
        G.abilityUsed = true
        Wait.time(onDone, 0.6)

    elseif guid == GUID.wizard then
        G.wizardFreeBuilds = 1  -- extra build that doesn't count toward the limit
        -- Take the best card available across all opponent hands.
        local wTarget, best, bestScore = nil, nil, -math.huge
        for _, candidateColor in ipairs(G.players or {}) do
            if candidateColor ~= color then
                local hand = Player[candidateColor] and Player[candidateColor].getHandObjects() or {}
                for _, c in ipairs(hand) do
                    local hn = (c.getName() or ''):match('^%s*(.-)%s*$')
                    local d  = DISTRICT_DATA[hn]
                    if d and not (G.cityNames[color] and G.cityNames[color][hn]) then
                        local score = d[1] * 3 + ((d[1] <= (G.gold[color] or 0)) and 4 or 0)
                        if score > bestScore then
                            bestScore = score
                            best = c
                            wTarget = candidateColor
                        end
                    end
                end
            end
        end
        if wTarget then
            if best then
                -- Move card directly into bot's hand zone so botPickBuild finds it
                local hp = HAND_POS[color]
                pcall(function()
                    local p = Player[wTarget]; if p and p.seated then p.removeHandObject(best) end
                end)
                if hp then
                    pcall(function()
                        best.setRotation({0, 0, 0})   -- face-up for bot
                        best.setPosition({x=hp.x, y=hp.y+4, z=hp.z})
                        Wait.time(function() pcall(function() best.setPosition(hp) end) end, 0.1)
                    end)
                else
                    local pp = PLAYER_POS[color]
                    if pp then pcall(function() liftThenPlace(best,{x=pp.x+(math.random()-0.5)*2,y=pp.y,z=pp.z-4}) end) end
                end
                logTo(color, '[BOT] Wizard took '..best.getName()..' from '..wTarget.."'s hand.")
                logTo(wTarget, 'Wizard ('..color..') took a card from your hand.')
                printToAll('🔮  '..color..' (Bot/Wizard) took a card from '..wTarget.."'s hand!",{0.7,0.7,1.0})
            else
                logTo(color, '[BOT] Wizard: no useful card in target hand.')
            end
        else
            logTo(color, '[BOT] Wizard: explicit pass (no legal target).')
        end
        Wait.time(onDone, 0.6)

    elseif guid == GUID.seer then
        G.abilityUsed = true
        -- Step 1: take 1 random district card from each other player
        local targets = {}
        local takenTargets = {}
        local seerTakeSpacing = 0.45
        local seerTransitDelay = 0.18
        local seerSettleDelay = 0.22
        local seerReturnSpacing = 0.35
        for _, c in ipairs(G.players) do
            if c ~= color then table.insert(targets, c) end
        end
        local hp = HAND_POS[color]
        for i, c in ipairs(targets) do
            local ci = i
            Wait.time(function()
                pcall(function()
                    local hand = Player[c] and Player[c].getHandObjects() or {}
                    local districtCards = {}
                    for _, hc in ipairs(hand) do
                        pcall(function()
                            local n = (hc.getName() or ''):match('^%s*(.-)%s*$')
                            local d = DISTRICT_DATA[n]
                            if d then districtCards[#districtCards + 1] = hc end
                        end)
                    end
                    local card = (#districtCards > 0) and districtCards[math.random(#districtCards)] or nil
                    if card and hp then
                        takenTargets[#takenTargets + 1] = c
                        local sourceHP = HAND_POS[c]
                        local sourcePlayer = Player[c]
                        pcall(function()
                            if sourcePlayer then sourcePlayer.removeHandObject(card) end
                        end)
                        card.setRotation({0,0,0})
                        if sourceHP then
                            card.setPosition({x=sourceHP.x, y=sourceHP.y+4, z=sourceHP.z})
                        else
                            card.setPosition({x=hp.x, y=hp.y+7, z=hp.z})
                        end
                        Wait.time(function()
                            pcall(function()
                                card.setPosition({x=hp.x, y=hp.y+4, z=hp.z})
                                Wait.time(function() pcall(function() card.setPosition(hp) end) end, seerSettleDelay)
                            end)
                        end, seerTransitDelay)
                    end
                end)
            end, (ci-1)*seerTakeSpacing)
        end
        -- Step 2: after cards have settled in bot's hand, return one distinct card to
        -- each player the Seer actually took from.
        Wait.time(function()
            local myHand = {}
            pcall(function()
                local p = Player[color]
                if p then myHand = p.getHandObjects() or {} end
            end)

            local protected = botPickBuild(color)
            local returnPool = {}
            for _, hc in ipairs(myHand) do
                pcall(function()
                    local n = (hc.getName() or ''):match('^%s*(.-)%s*$')
                    local d = DISTRICT_DATA[n]
                    if d then
                        local score = d[1]
                        if protected and n == protected.name then score = score + 50 end
                        if G.cityNames[color] and G.cityNames[color][n] then score = score - 3 end
                        if d[1] <= 2 then score = score - 1 end
                        returnPool[#returnPool + 1] = {obj=hc, score=score}
                    end
                end)
            end

            table.sort(returnPool, function(a, b) return a.score < b.score end)

            for idx, targetColor in ipairs(takenTargets) do
                local chosen = table.remove(returnPool, 1)
                if chosen and chosen.obj then
                    local targetHP = HAND_POS[targetColor]
                    local faceZ = (G.bots and G.bots[targetColor]) and 0 or 180
                    local captured = chosen.obj
                    Wait.time(function()
                        pcall(function()
                            local p = Player[color]
                            if p then pcall(function() p.removeHandObject(captured) end) end
                            if targetHP then
                                captured.setRotation({0,0,faceZ})
                                if hp then
                                    captured.setPosition({x=hp.x, y=hp.y+4, z=hp.z})
                                end
                                Wait.time(function()
                                    pcall(function()
                                        captured.setPosition({x=targetHP.x, y=targetHP.y+4, z=targetHP.z})
                                        Wait.time(function()
                                            pcall(function() captured.setPosition(targetHP) end)
                                        end, seerSettleDelay)
                                    end)
                                end, seerTransitDelay)
                                logTo(color, '[BOT] Seer returned a card to '..targetColor..'.')
                                logTo(targetColor, 'Seer ('..color..') returned a card to your hand.')
                            end
                        end)
                    end, (idx - 1) * seerReturnSpacing)
                end
            end
            logTo(color, '[BOT] Seer took cards from opponents and returned one to each.')
            local returnWindow = math.max(0, (#takenTargets - 1) * seerReturnSpacing) + seerTransitDelay + seerSettleDelay + 0.6
            Wait.time(onDone, returnWindow)
        end, math.max(0, (#targets - 1) * seerTakeSpacing) + seerTransitDelay + seerSettleDelay + 0.8)

    -- ── Rank 4 ──
    elseif guid == GUID.king then
        local inc = countDistrictType(color,'noble')
        if inc > 0 then giveGold(color, inc) end
        if not G.witchResuming then
            for i,c in ipairs(G.players) do if c==color then G.crownIndex=i; break end end
            G.crownMovedThisRound = true; moveCrown(color); setCrownUI()
            printToAll(color..' (Bot/King) takes the crown!',{1,0.9,0.4})
        end
        Wait.time(onDone, 0.3)

    elseif guid == GUID.emperor then
        local inc = countDistrictType(color,'noble')
        if inc > 0 then giveGold(color, inc) end
        -- Give the crown where it helps the bot most and take the best payment available.
        local weakest, weakN = nil, -math.huge
        local crownHolder = G.players and G.players[G.crownIndex]
        for _, c in ipairs(G.players) do
            if c ~= color and c ~= crownHolder then
                local score = -((G.cityScore[c] or 0) * 0.4 + (G.citySize[c] or 0))
                score = score + (((G.gold[c] or 0) > 0) and 8 or 4)
                if score > weakN then weakest = c; weakN = score end
            end
        end
        if weakest then
            for i,c in ipairs(G.players) do if c==weakest then G.crownIndex=i; break end end
            G.crownMovedThisRound = true
            moveCrown(weakest); setCrownUI()
            -- Take 1g if possible; otherwise take a district card from the target's hand.
            if (G.gold[weakest] or 0) > 0 then
                takeGold(weakest,1); giveGold(color,1)
                logTo(color,'[BOT] Emperor gave crown to '..weakest..', took 1g.')
            else
                local targetHand = Player[weakest] and Player[weakest].getHandObjects() or {}
                local stolen = nil
                for _, card in ipairs(targetHand) do
                    local n = (card.getName() or ''):match('^%s*(.-)%s*$')
                    if DISTRICT_DATA[n] then stolen = card break end
                end
                if stolen then
                    local hp = HAND_POS[color]
                    pcall(function()
                        local p = Player[weakest]
                        if p and p.seated then p.removeHandObject(stolen) end
                    end)
                    if hp then
                        pcall(function()
                            stolen.setRotation({0,0,0})
                            stolen.setPosition({x=hp.x, y=hp.y+4, z=hp.z})
                            Wait.time(function() pcall(function() stolen.setPosition(hp) end) end, 0.1)
                        end)
                    end
                    logTo(color,'[BOT] Emperor gave crown to '..weakest..', took 1 card.')
                    logTo(weakest,'Emperor ('..color..') took a card from your hand.')
                end
            end
        else
            logTo(color,'[BOT] Emperor: explicit pass (no legal target).')
        end
        Wait.time(onDone, 0.3)

    elseif guid == GUID.patrician then
        local deck = findDistrictDeck()
        local cards = countDistrictType(color,'noble')
        if cards > 0 and deck then deck.deal(cards, color) end
        if not G.witchResuming then
            for i,c in ipairs(G.players) do if c==color then G.crownIndex=i; break end end
            G.crownMovedThisRound = true; moveCrown(color); setCrownUI()
            printToAll(color..' (Bot/Patrician) takes the crown!',{1,0.9,0.4})
        end
        Wait.time(onDone, 0.4)

    -- ── Rank 5 ──
    elseif guid == GUID.bishop then
        local inc = countDistrictType(color,'religious')
        if inc > 0 then giveGold(color, inc) end
        G.bishopColor = color
        logTo(color,'[BOT] Bishop: '..inc..'g income, city protected.')
        Wait.time(onDone, 0.3)

    elseif guid == GUID.abbot then
        local inc = countDistrictType(color,'religious')
        local handN = #(botGetHand(color) or {})
        -- Low hand: take cards. Otherwise take gold so later builds stay funded.
        local bestCards = (handN <= 2) and inc or 0
        local bestGold = inc - bestCards
        if bestGold > 0 then giveGold(color, bestGold) end
        local deck = findDistrictDeck()
        if bestCards > 0 and deck then deck.deal(bestCards, color) end
        -- Collect is deferred until after builds so the bot can spend first
        -- and become eligible ("at any point during your turn").
        if inc > 0 then
            logTo(color,'[BOT] Abbot: '..bestGold..'g and '..bestCards..' card(s) from religious districts.')
        else
            logTo(color,'[BOT] Abbot: no religious income this turn.')
        end
        -- If already eligible, collect now so the extra gold can fund a build.
        -- If currently richest, finishTurn collects after spending.
        if botAbbotTryCollect then botAbbotTryCollect(color) end
        Wait.time(onDone, 0.3)

    elseif guid == GUID.cardinal then
        -- Draw cards equal to religious districts (income ability only)
        -- Borrowing gold is handled automatically in onDistrictBuilt if bot can't afford
        local inc = countDistrictType(color,'religious')
        local deck = findDistrictDeck()
        if inc > 0 and deck then deck.deal(inc, color) end
        G.cardinalIncomeUsed = true
        logTo(color,'[BOT] Cardinal: drew '..inc..' card(s) from religious districts.')
        Wait.time(onDone, 0.4)

    -- ── Rank 6 ──
    elseif guid == GUID.merchant then
        local inc = countDistrictType(color,'trade')
        giveGold(color, inc + 1)
        logTo(color,'[BOT] Merchant: '..(inc+1)..'g.')
        Wait.time(onDone, 0.3)

    elseif guid == GUID.alchemist then
        -- Alchemist: all building costs refunded — just note it
        logTo(color,'[BOT] Alchemist: build costs refunded at end of turn.')
        Wait.time(onDone, 0.3)

    elseif guid == GUID.trader then
        local inc = countDistrictType(color,'trade')
        if inc > 0 then giveGold(color, inc) end
        logTo(color,'[BOT] Trader: '..inc..'g, trade builds ignore the limit.')
        Wait.time(onDone, 0.3)

    -- ── Rank 7 ──
    elseif guid == GUID.architect then
        local deck = findDistrictDeck()
        if deck then deck.deal(2, color) end
        G.buildLimit = 3
        logTo(color,'[BOT] Architect: drew 2 cards, 3 build limit.')
        Wait.time(onDone, 0.5)

    elseif guid == GUID.navigator and botHandStats then
        G.abilityUsed = true
        local chooseCards = botEstimateBuildValue(color, 0) == 0 or botHandStats(color).count <= 1
        if chooseCards then
            local deck = findDistrictDeck()
            if deck then deck.deal(4, color) end
            logTo(color,'[BOT] Navigator: ability used - drew 4 cards.')
            printToAll('Navigator '..color..' (Bot) draws 4 cards!',{0.7,0.9,1.0})
        else
            giveGold(color, 4)
            updateGoldUI()
            logTo(color,'[BOT] Navigator: ability used - took 4g.')
            printToAll('Navigator '..color..' (Bot) takes 4 gold!',{0.7,0.9,1.0})
        end
        Wait.time(onDone, 0.3)

    elseif guid == GUID.navigator then
        -- Navigator ability: use both slots — gather 2g normally, then ability gives +4g
        -- (bot always prefers gold since it cannot build anyway)
        G.abilityUsed = true
        giveGold(color, 4)
        updateGoldUI()
        logTo(color,'[BOT] Navigator: ability used — took 4g.')
        printToAll('⛵  '..color..' (Bot/Navigator) takes 4 gold!',{0.7,0.9,1.0})
        Wait.time(onDone, 0.3)

    elseif guid == GUID.scholar then
        -- Scholar: deal 7 cards, keep best of the newly drawn cards, shuffle the rest back in.
        local deck = findDistrictDeck()
        if deck then
            local drawCount = math.min(7, deck.getQuantity and deck.getQuantity() or 7)
            local existingHand = {}
            pcall(function()
                local p = Player[color]
                if not p then return end
                for _, ho in ipairs(p.getHandObjects() or {}) do
                    existingHand[ho.getGUID()] = true
                end
            end)
            deck.deal(drawCount, color)
            Wait.time(function()
                local drawnEntries = {}
                local keepGuid  = nil
                local keepScore = -math.huge
                local currentGold = G.gold[color] or 0
                pcall(function()
                    local p = Player[color]
                    if not p then return end
                    for _, ho in ipairs(p.getHandObjects()) do
                        local guid = ho.getGUID()
                        if not existingHand[guid] then
                            local name = (ho.getName() or ''):match('^%s*(.-)%s*$')
                            local d    = DISTRICT_DATA[name]
                            table.insert(drawnEntries, { guid=guid, cost=d and d[1] or -1 })
                            if d then
                                local score = d[1] * 3 + ((d[1] <= currentGold) and 4 or 0)
                                if G.cityNames[color] and G.cityNames[color][name] then score = score - 6 end
                                if score > keepScore then
                                    keepScore = score
                                    keepGuid = guid
                                end
                            end
                        end
                    end
                end)
                for i, entry in ipairs(drawnEntries) do
                    if entry.guid ~= keepGuid then
                        local capturedGuid = entry.guid
                        local delay = i * 0.18
                        Wait.time(function()
                            local cardObj = getObjectFromGUID(capturedGuid)
                            if cardObj then
                                pcall(function()
                                    cardObj.setPosition({x=0, y=3, z=0})
                                    Wait.time(function() discardToBottom(cardObj) end, 0.12)
                                end)
                            end
                        end, delay)
                    end
                end
                G.buildLimit = 2
                logTo(color,'[BOT] Scholar: kept the strongest drawn card and shuffled the rest back in.')
                local shuffleDelay = math.max(0.4, (#drawnEntries) * 0.18 + 0.45)
                Wait.time(function()
                    local dd = findDistrictDeck()
                    if dd then pcall(function() dd.shuffle() end) end
                    onDone()
                end, shuffleDelay)
            end, 1.5)
        else
            Wait.time(onDone, 0.3)
        end

    -- ── Rank 8 ──
    elseif guid == GUID.warlord then
        local inc = countDistrictType(color,'military')
        if inc > 0 then giveGold(color, inc) end
        local bestTarget = botBestWarlordTarget(color)
        if bestTarget and bestTarget.card then
            if bestTarget.destroyCost > 0 then takeGold(color, bestTarget.destroyCost) end
            local prevBotWarlordScore = G.cityScore[bestTarget.targetColor] or 0
            removeDistrictFromCity(bestTarget.targetColor, bestTarget.name, bestTarget.cost, bestTarget.dtype)
            discardToBottom(bestTarget.card)
            printToAll('⚔️  '..color..' (Bot/Warlord) destroys '..bestTarget.name..' in '..bestTarget.targetColor.."'s city!",{0.8,0.3,0.3})
            announceScoreChange(bestTarget.targetColor, G.cityScore[bestTarget.targetColor] - prevBotWarlordScore, 'Warlord destroyed '..bestTarget.name)
        end
        Wait.time(onDone, 0.5)

    elseif guid == GUID.diplomat then
        local inc = countDistrictType(color,'military')
        if inc > 0 then giveGold(color, inc) end
        -- Try to swap: give cheapest own district, take most expensive from biggest opponent
        local dTarget = botBiggestCity(color)
        local swapped = false
        if dTarget and dTarget ~= G.bishopColor and not BOT.rank8CityComplete(dTarget)
           and G.cityNames[color] and next(G.cityNames[color])
           and G.cityNames[dTarget] and next(G.cityNames[dTarget]) then
            -- Cheapest legal district we own to give away (Keep is immune; no duplicates)
            local myDist, myCost, myType = nil, math.huge, nil
            for name,_ in pairs(G.cityNames[color]) do
                local d = DISTRICT_DATA[name]
                if d and name ~= 'Keep' and not G.cityNames[dTarget][name]
                   and BOT.rank8BuildingCost(color, name) < myCost then
                    myCost=BOT.rank8BuildingCost(color, name); myDist=name; myType=d[2]
                end
            end
            -- Most expensive legal district they own to take (skip Keep and duplicates)
            local theirDist, theirCost, theirType = nil, -1, nil
            for name,_ in pairs(G.cityNames[dTarget]) do
                if name ~= 'Keep' and not G.cityNames[color][name] then
                    local d = DISTRICT_DATA[name]
                    local shown = d and (BOT.rank8BuildingCost(dTarget, name) + BOT.rank8GreatWallExtra(dTarget, name)) or -1
                    if d and shown > theirCost then theirCost=shown; theirDist=name; theirType=d[2] end
                end
            end
            local printedMy = myDist and BOT.rank8PrintedCost(myDist) or nil
            local printedTheir = theirDist and BOT.rank8PrintedCost(theirDist) or nil
            local diff = (myDist and theirDist) and BOT.rank8DiplomatPay(color, myDist, dTarget, theirDist) or nil
            local monumentOk = true
            if theirDist == 'Monument' and (physicalCityCount(color) - 1) >= 5 then monumentOk = false end
            if myDist == 'Monument' and (physicalCityCount(dTarget) - 1) >= 5 then monumentOk = false end
            if myDist and theirDist and diff ~= nil and theirCost > myCost and (G.gold[color] or 0) >= diff and monumentOk then
                myCost, theirCost = printedMy, printedTheir
                if diff > 0 then takeGold(color, diff); giveGold(dTarget, diff) end
                local prevMyScore    = G.cityScore[color]  or 0
                local prevTheirScore = G.cityScore[dTarget] or 0
                -- Museum cards stay with the Museum; transfer before removal so they are not discarded.
                if theirDist == 'Museum' then transferMuseumCards(dTarget, color) end
                if myDist    == 'Museum' then transferMuseumCards(color, dTarget) end
                -- Remove each district from its owner, add to the other
                local myBeautifyCoin    = removeDistrictFromCity(color,   myDist,    myCost,    myType, true)
                local theirBeautifyCoin = removeDistrictFromCity(dTarget, theirDist, theirCost, theirType, true)
                -- Give theirDist to diplomat
                cityAddDistrictName(color, theirDist)
                G.cityScore[color] = (G.cityScore[color] or 0) + theirCost
                addCityCompletion(color, theirDist)
                G.buildTypes[color] = G.buildTypes[color] or {}
                G.buildTypes[color][theirType] = (G.buildTypes[color][theirType] or 0) + 1
                G.cityTypes[color][theirType] = true
                G.cityCosts[color] = G.cityCosts[color] or {}
                table.insert(G.cityCosts[color], theirCost)
                if theirType == 'unique' then
                    G.uniqueBuilt = G.uniqueBuilt or {}
                    G.uniqueBuilt[color] = G.uniqueBuilt[color] or {}
                    G.uniqueBuilt[color][theirDist] = true
                end
                if theirBeautifyCoin then
                    G.cityScore[color] = (G.cityScore[color] or 0) + 1
                    bumpBeautifiedCityCost(color, theirDist)
                    transferBeautifyCoin(theirBeautifyCoin, color, theirDist)
                end
                -- Give myDist to target
                cityAddDistrictName(dTarget, myDist)
                G.cityScore[dTarget] = (G.cityScore[dTarget] or 0) + myCost
                addCityCompletion(dTarget, myDist)
                G.buildTypes[dTarget] = G.buildTypes[dTarget] or {}
                G.buildTypes[dTarget][myType] = (G.buildTypes[dTarget][myType] or 0) + 1
                G.cityTypes[dTarget][myType] = true
                G.cityCosts[dTarget] = G.cityCosts[dTarget] or {}
                table.insert(G.cityCosts[dTarget], myCost)
                if myType == 'unique' then
                    G.uniqueBuilt = G.uniqueBuilt or {}
                    G.uniqueBuilt[dTarget] = G.uniqueBuilt[dTarget] or {}
                    G.uniqueBuilt[dTarget][myDist] = true
                end
                if myBeautifyCoin then
                    G.cityScore[dTarget] = (G.cityScore[dTarget] or 0) + 1
                    bumpBeautifiedCityCost(dTarget, myDist)
                    transferBeautifyCoin(myBeautifyCoin, dTarget, myDist)
                end
                printToAll('🤝  '..color..' (Bot/Diplomat) swaps '..myDist..' → '..theirDist..' with '..dTarget..'!',{0.4,0.9,0.9})

                local myCard    = findDistrictCardInCity(color, myDist)
                local theirCard = findDistrictCardInCity(dTarget, theirDist)
                if myCard then moveDistrictCardToCity(dTarget, myDist, myCard) end
                if theirCard then moveDistrictCardToCity(color, theirDist, theirCard, 0.05) end

                logTo(dTarget, 'Diplomat ('..color..') swapped '..theirDist..' for your '..myDist..'.')
                announceScoreChange(color,   (G.cityScore[color]  or 0) - prevMyScore,    'Diplomat swap')
                announceScoreChange(dTarget, (G.cityScore[dTarget] or 0) - prevTheirScore, 'Diplomat swap')
                checkCityCompletion(color)
                checkCityCompletion(dTarget)
                swapped = true
            end
        end
        if not swapped then logTo(color,'[BOT] Diplomat: '..inc..'g income, no beneficial swap found.') end
        Wait.time(onDone, 0.3)

    elseif guid == GUID.marshal then
        local inc = countDistrictType(color,'military')
        if inc > 0 then
            giveGold(color, inc)
            updateGoldUI()
        end
        logTo(color, '[BOT] Marshal: '..inc..'g from military districts (School of Magic counts if owned).')
        -- Seize the most valuable district (cost ≤ 3) from the biggest opponent's city
        local mTarget = botBiggestCity(color)
        local seized = false
        if mTarget and mTarget ~= G.bishopColor
           and (G.citySize[mTarget] or 0) < cityThreshold() then
            local bestName, bestCost, bestType, bestPay = nil, -1, nil, 0
            for name,_ in pairs(G.cityNames[mTarget] or {}) do
                if name ~= 'Keep' then
                    local d = DISTRICT_DATA[name]
                    -- Marshal can only seize districts with building cost ≤ 3 (beautify counts)
                    if d and BOT.rank8BuildingCost(mTarget, name) <= 3 and d[1] > bestCost
                       and not (G.cityNames[color] and G.cityNames[color][name]) then
                        bestCost = d[1]; bestName = name; bestType = d[2]
                        bestPay = BOT.rank8MarshalPay(mTarget, name)
                    end
                end
            end
            if bestName and (G.gold[color] or 0) >= bestPay then
                G.seizeUsed = true
                if bestPay > 0 then takeGold(color, bestPay); giveGold(mTarget, bestPay) end
                local prevMarshalVictimScore = G.cityScore[mTarget] or 0
                -- Museum cards stay with the Museum; transfer before removal so they are not discarded.
                if bestName == 'Museum' then transferMuseumCards(mTarget, color) end
                -- Capture the live district card before city-state removal so we can move
                -- the physical card into the Marshal's city after ownership changes.
                local seizedCard = findDistrictCardInCity(mTarget, bestName)
                local beautifyCoinGuid = removeDistrictFromCity(mTarget, bestName, bestCost, bestType, true)
                -- Add to marshal's city
                cityAddDistrictName(color, bestName)
                G.cityScore[color] = (G.cityScore[color] or 0) + bestCost
                addCityCompletion(color, bestName)
                G.buildTypes[color] = G.buildTypes[color] or {}
                G.buildTypes[color][bestType] = (G.buildTypes[color][bestType] or 0) + 1
                G.cityTypes[color] = G.cityTypes[color] or {}
                G.cityTypes[color][bestType] = true
                G.cityCosts[color] = G.cityCosts[color] or {}
                table.insert(G.cityCosts[color], bestCost)
                if bestType == 'unique' then
                    G.uniqueBuilt = G.uniqueBuilt or {}
                    G.uniqueBuilt[color] = G.uniqueBuilt[color] or {}
                    G.uniqueBuilt[color][bestName] = true
                end
                printToAll('🏇  '..color..' (Bot/Marshal) seizes '..bestName..' from '..mTarget..'!',{0.4,0.9,0.5})
                if beautifyCoinGuid then
                    G.cityScore[color] = (G.cityScore[color] or 0) + 1
                    bumpBeautifiedCityCost(color, bestName)
                    transferBeautifyCoin(beautifyCoinGuid, color, bestName)
                end
                -- Move the seized district card into the Marshal's visible city row.
                if seizedCard then moveDistrictCardToCity(color, bestName, seizedCard) end
                logTo(mTarget, 'Marshal ('..color..') seized your '..bestName..' (paid '..bestPay..'g).')
                announceScoreChange(mTarget, (G.cityScore[mTarget] or 0) - prevMarshalVictimScore, 'Marshal seized '..bestName)
                announceScoreChange(color,   bestCost, 'seized '..bestName..' from '..mTarget)
                checkCityCompletion(color)
                seized = true
            end
        end
        if not seized then logTo(color,'[BOT] Marshal: no seizure target found.') end
        Wait.time(onDone, 0.3)

    -- ── Rank 9 ──
    elseif guid == GUID.queen then
        -- Seating adjacency to the player who revealed rank 4. Killed rank 4 pays at round end.
        local rank4color, rank4guid = nil, nil
        for _,e in ipairs(G.turnOrder) do if e.rank==4 then rank4color=e.color; rank4guid=e.guid; break end end
        local adjacent = false
        if rank4color then
            for i,p in ipairs(G.players) do
                if p == color then
                    local prev = G.players[((i-2) % G.playerCount) + 1]
                    local nextp = G.players[(i % G.playerCount) + 1]
                    if prev == rank4color or nextp == rank4color then adjacent = true end
                end
            end
        end
        if adjacent and rank4guid ~= G.killedChar then
            giveGold(color,3); logTo(color,'[BOT] Queen: 3g from adjacency.')
        elseif adjacent then
            logTo(color,'[BOT] Queen: rank 4 was killed; 3g waits until round-end reveal.')
        end
        Wait.time(onDone, 0.3)

    elseif guid == GUID.artist then
        -- Beautify up to 2 of the most expensive unbeautified districts (1g each, +1 pt each)
        G.beautified = G.beautified or {}
        G.beautified[color] = G.beautified[color] or {}
        local candidates = {}
        for name, _ in pairs(G.cityNames[color] or {}) do
            if not G.beautified[color][name] then
                local d = DISTRICT_DATA[name]
                if d then table.insert(candidates, {name=name, cost=d[1]}) end
            end
        end
        table.sort(candidates, function(a,b) return a.cost > b.cost end)
        local nBeautified = 0
        for _, c in ipairs(candidates) do
            if nBeautified >= 2 or (G.gold[color] or 0) < 1 then break end
            G.beautified[color][c.name] = true
            G.cityScore[color] = (G.cityScore[color] or 0) + 1
            bumpBeautifiedCityCost(color, c.name)
            G.artistBeautifyCount = (G.artistBeautifyCount or 0) + 1
            -- Beautify gold stays on the district, so do not send a coin back to the bowl first.
            G.gold[color] = (G.gold[color] or 0) - 1
            updateGoldUI()
            notifyAbbotGoldChanged()
            nBeautified = nBeautified + 1
            local districtCard = findDistrictCardInCity(color, c.name)
            if districtCard then
                local cardPos = districtCard.getPosition()
                local usedCoin = nil
                G.artistUsedCoins = G.artistUsedCoins or {}
                for _, o in ipairs(getAllObjects()) do
                    if usedCoin then break end
                    pcall(function()
                        if o.getName() == 'Gold' and not G.artistUsedCoins[o.getGUID()] then
                            local op = o.getPosition()
                            if math.sqrt((op.x-PLAYER_POS[color].x)^2+(op.z-PLAYER_POS[color].z)^2) < 15 then
                                G.artistUsedCoins[o.getGUID()] = true
                                registerBeautifyCoin(color, c.name, o)
                                o.setPositionSmooth({
                                    x=cardPos.x+(math.random()-0.5)*0.3,
                                    y=cardPos.y+0.5,
                                    z=cardPos.z+(math.random()-0.5)*0.3,
                                }, false, false)
                                usedCoin = o
                            end
                        end
                    end)
                end
                if not usedCoin then
                    local bp = bowlPos()
                    for _, o in ipairs(getAllObjects()) do
                        if usedCoin then break end
                        pcall(function()
                            if o.getName() == 'Gold' then
                                local op = o.getPosition()
                                if math.sqrt((op.x-bp.x)^2+(op.z-bp.z)^2) < 15 then
                                    G.artistUsedCoins[o.getGUID()] = true
                                    registerBeautifyCoin(color, c.name, o)
                                    o.setPositionSmooth({
                                        x=cardPos.x+(math.random()-0.5)*0.3,
                                        y=cardPos.y+0.5,
                                        z=cardPos.z+(math.random()-0.5)*0.3,
                                    }, false, false)
                                    usedCoin = o
                                end
                            end
                        end)
                    end
                end
                if usedCoin then syncBeautifyCoin(color, c.name, 0.2) end
            end
            logTo(color, '[BOT] Artist beautified '..c.name..' (+1 pt).')
            printToAll('🎨  '..color..' (Bot/Artist) beautified '..c.name..'!',{1,0.9,0.5})
            announceScoreChange(color, 1, 'beautified '..c.name)
        end
        if nBeautified == 0 then logTo(color, '[BOT] Artist: no gold or all districts already beautified.') end
        Wait.time(onDone, 0.3)

    elseif guid == GUID.taxcollector then
        -- Tax Collector: collect ALL coins physically near the plate
        local tcToken = obj(GUID.taxcollectorToken)
        local pp = PLAYER_POS[color]
        if tcToken and pp then
            local tp = tcToken.getPosition()
            local coinsNear = {}
            for _, o in ipairs(getAllObjects()) do
                pcall(function()
                    if o.getName() == 'Gold' then
                        local op = o.getPosition()
                        if math.sqrt((op.x-tp.x)^2+(op.z-tp.z)^2) < 18 then
                            table.insert(coinsNear, o)
                        end
                    end
                end)
            end
            local collected = #coinsNear
            if collected > 0 then
                G.taxGold = 0
                G.gold[color] = (G.gold[color] or 0) + collected
                for i, coin in ipairs(coinsNear) do
                    pcall(function()
                        G.lockedCoins = G.lockedCoins or {}
                        G.lockedCoins[coin.getGUID()] = nil
                        G.coinPickedFrom = G.coinPickedFrom or {}
                        G.coinPickedFrom[coin.getGUID()] = nil
                        liftThenPlace(coin, {
                            x = pp.x + (math.random()-0.5)*1.5,
                            y = pp.y,
                            z = pp.z - 4 + (math.random()-0.5)*1.5,
                        }, (i-1) * 0.08)
                    end)
                end
                updateGoldUI()
                logTo(color,'[BOT] Tax Collector: collected '..collected..'g from plate.')
            else
                logTo(color,'[BOT] Tax Collector: no gold on plate.')
            end
        elseif (G.taxGold or 0) > 0 then
            local collected = G.taxGold
            G.taxGold = 0
            giveGold(color, collected)
            logTo(color,'[BOT] Tax Collector: collected '..collected..'g (no token found).')
        end
        Wait.time(onDone, 0.3)

    else
        -- Unknown / unimplemented — leave a debug trace instead of noisy player-facing output.
        debugLog('[BOT] Ability fallback passed for '..tostring(CHAR_NAME[guid] or guid)..'.')
        Wait.time(onDone, 0.3)
    end

    updateGoldUI()
end

function botDoTurn(color)
    if G.resetting then return end
    if not isBot(color) then return end  -- human claimed this seat after a bot was queued
    if G.phase ~= 'TURN' then return end
    if G.currentColor ~= color then return end

    -- If this character is bewitched, only gather (no ability, no build) then hand off to witch
    if G.bewitchedChar and G.currentChar == G.bewitchedChar and G.witchColor then
        printToAll('🤖  '..color..' (Bot) is bewitched — gathering only.',{0.7,0.8,1.0})
        Wait.time(function()
            if not G.hasGathered then
                G.hasGathered = true
                giveGold(color, 2)
                applyGatherPassives(color, 'gold')
                logTo(color, '[BOT] Bewitched: took 2g only.')
            end
            local e = G.turnOrder and G.turnOrder[G.turnStep]
            if e and e.guid == G.bewitchedChar and G.witchColor then
                resumeWitchTurn(e)
            else
                botEndTurn(color)
            end
        end, 1.0)
        return
    end

    printToAll('🤖  '..color..' (Bot/'..((BOT and BOT.diffLabel and BOT.diffLabel(color)) or 'Normal')..') is taking their turn...',{0.7,0.8,1.0})
    if BOT and BOT.maybeFlavor then BOT.maybeFlavor(color) end

    -- Witch must gather resources before bewitching.
    if G.currentChar == GUID.witch and not G.witchResuming then
        if not G.hasGathered then
            G.hasGathered = true
            giveGold(color, 2)
            applyGatherPassives(color, 'gold')
            logTo(color, '[BOT] Witch gathered 2g before bewitching.')
        end
        Wait.time(function()
            botDoCharacterAbility(color, function()
                botEndTurn(color)
            end)
        end, 0.6)
        return
    end

    -- Resolve blackmail if this bot is threatened.
    -- The token is face-down so the bot doesn't know if it is the real or fake target.
    -- Bots refuse ~40% of the time (calling the bluff), otherwise pay.
    if G.blackmailPending and G.blackmailPending == G.currentChar and not G.blackmailResolved then
        G.blackmailNeedsGather = false
        -- Gather first (blackmail rules require gathering before resolving)
        if not G.hasGathered then
            G.hasGathered = true
            giveGold(color, 2)
            applyGatherPassives(color, 'gold')
        end
        G.blackmailResolved = true
        G.blackmailPending = nil
        if math.random() < 0.4 then
            -- Refuse: keep gold, but Blackmailer may flip the marker
            printToAll('🤖  '..color..' (Bot) refuses to pay the Blackmailer!',{1,0.6,0.3})
            logTo(color, '[BOT] Refused blackmail.')
            G.blackmailRefusalPending = { color=color, charGuid=G.currentChar }
            local tcColor = G.blackmailerColor
            if tcColor and isBot(tcColor) then
                Wait.time(function() blackmailerReveal(tcColor) end, 1.5)
            else
                promptBlackmailerReveal(tcColor, color)
            end
        else
            -- Pay: hand over half gold, keep identity secret
            local half = math.floor((G.gold[color] or 0) / 2)
            if half > 0 then
                takeGold(color, half)
                if G.blackmailerColor then giveGold(G.blackmailerColor, half) end
            end
            printToAll('🤖  '..color..' (Bot) pays '..half..'g blackmail.',{0.8,0.7,1.0})
            logTo(color, '[BOT] Paid blackmail: '..half..'g to '..(G.blackmailerColor or '?')..'.')
        end
    end

    -- 1. Use character ability (async — calls onDone when finished)
    local function afterAbility()
        -- Use any interactive unique district abilities before gathering
        botUseUniqueAbilities(color, function()
        if G.hasGathered then
            Wait.time(function() botBuildAndEnd(color) end, 0.5)
            return
        end

        -- 3. Decide: take gold or draw cards
        local takeGold = botShouldTakeGoldOnGather(color)
        G.hasGathered = true

        if takeGold then
            giveGold(color, 2)
            logTo(color, '[BOT] Took 2g. Total: '..G.gold[color]..'g')
            applyGatherPassives(color, 'gold')
            Wait.time(function() botBuildAndEnd(color) end, 0.5)
        else
            -- Draw 2, keep 1 (Library keeps both). Score the keep from own hand.
            local before = {}
            pcall(function()
                local p = Player[color]
                if p then
                    for _, ho in ipairs(p.getHandObjects() or {}) do before[ho.getGUID()] = true end
                end
            end)
            local deck = findDistrictDeck()
            if deck then
                local drawN = 2
                if hasUnique(color, 'Observatory') then drawN = 3 end
                deck.deal(drawN, color)
                Wait.time(function()
                    local drawn = {}
                    pcall(function()
                        local p = Player[color]
                        if not p then return end
                        for _, ho in ipairs(p.getHandObjects() or {}) do
                            if not before[ho.getGUID()] then
                                local n = ho.getName() or ''
                                local d = DISTRICT_DATA[n]
                                if d then table.insert(drawn, {name=n, cost=d[1], dtype=d[2], obj=ho}) end
                            end
                        end
                    end)
                    local keepBoth = hasUnique(color, 'Library')
                    if not keepBoth and #drawn > 1 then
                        local keep = BOT and BOT.chooseKeepCard and BOT.chooseKeepCard(color, drawn, G.gold[color] or 0)
                        local keepObj = keep and keep.card and keep.card.obj
                        for _, card in ipairs(drawn) do
                            if card.obj ~= keepObj then
                                local extra = card.obj
                                pcall(function()
                                    extra.setPosition({x=0, y=4, z=0})
                                    Wait.time(function() discardToBottom(extra) end, 0.15)
                                end)
                            end
                        end
                    end
                    Wait.time(function() botBuildAndEnd(color) end, 0.6)
                end, 1.2)
            else
                giveGold(color, 2)
                applyGatherPassives(color, 'gold')
                Wait.time(function() botBuildAndEnd(color) end, 0.5)
            end
            if hasUnique(color, 'Library') and hasUnique(color, 'Observatory') then
                logTo(color, '[BOT] LIBRARY + OBSERVATORY: Drew 3 cards and kept all of them.')
            else
                logTo(color, '[BOT] Drew cards.')
            end
        end
        end)  -- end botUseUniqueAbilities callback
    end

    local function startAbilityPhase()
        local delay = (BOT and BOT.thinkDelay and BOT.thinkDelay(color, 0.7)) or 0.8
        Wait.time(function()
            botDoCharacterAbility(color, afterAbility)
        end, delay)
    end

    local preAbilityBuild = botPickPreAbilityIncomeBuild(color)
    if preAbilityBuild then
        if not G.hasGathered then
            G.hasGathered = true
            giveGold(color, 2)
            applyGatherPassives(color, 'gold')
            logTo(color, '[BOT] Took 2g before ability to line up a better income build.')
        end
        botExecuteBuild(color, preAbilityBuild, function(result)
            if result then
                logTo(color, '[BOT] Built '..preAbilityBuild.name..' before using '..(CHAR_NAME[G.currentChar] or 'their ability')..' for extra income.')
            end
            Wait.time(startAbilityPhase, result and 0.35 or 0.15)
        end)
    else
        Wait.time(startAbilityPhase, 1.0)
    end
end

-- ============================================================
--  SEAT ↔ BOT HANDOFF
--  Spectator/disconnect → bot takes over.
--  Human sits on a bot color → bot deactivated, human plays that seat.
-- ============================================================

-- Shared logic: assign a bot to `color` and resume if it's their turn
function botTakeover(color)
    if not color or color == '' or color == 'Grey' then return end
    if not G.players or #G.players == 0 then return end
    if G.phase == 'SETUP' and not G.gameOver then return end

    -- Must be part of the current game
    local inGame = false
    for _, c in ipairs(G.players) do if c == color then inGame = true; break end end
    if not inGame then return end

    -- Already a bot — nothing to do
    if isBot(color) then return end

    G.bots = G.bots or {}
    G.bots[color] = true
    printToAll('👤➜🤖  '..color..' left — a bot will take over.',{0.8,0.8,0.5})
    if BOT and BOT.announceAdded then BOT.announceAdded(color) else log(color..' seat is now a bot (spectator/disconnect takeover).') end
    if BOT and BOT.refreshDifficultyUI then BOT.refreshDifficultyUI() end

    -- Sync toggles (setup + in-game bot panel)
    pcall(function() UI.setAttribute('togBot_'..color,'isOn','True') end)
    pcall(function() UI.setAttribute('togBotG_'..color,'isOn','True') end)
    if clearTurnTimer then clearTurnTimer() end

    -- Resume if the game was waiting on this seat
    if G.phase == 'TURN' and G.currentColor == color then
        Wait.time(function()
            if G.phase == 'TURN' and G.currentColor == color and isBot(color) then
                botDoTurn(color)
            end
        end, 1.0)
    elseif G.phase == 'SELECTION' then
        local expected = G.selectionOrder and G.selectionOrder[G.selectionStep]
        if expected == color then
            G.selectionBusy = false
            Wait.time(function()
                if G.phase == 'SELECTION' and G.selectionOrder and G.selectionOrder[G.selectionStep] == color and isBot(color) then
                    botDoSelection(color)
                end
            end, 1.0)
        end
    end
end

-- Shared logic: human claimed `color` — deactivate bot and hand control over
function humanTakeover(color)
    if not color or color == '' or color == 'Grey' then return end
    if not isBot(color) then return end

    G.bots = G.bots or {}
    G.bots[color] = nil
    printToAll('🤖➜👤  '..color..' claimed by a human — bot deactivated.',{0.8,0.9,0.6})
    log(color..' seat claimed by human; bot deactivated.')

    pcall(function() UI.setAttribute('togBot_'..color,'isOn','False') end)
    pcall(function() UI.setAttribute('togBotG_'..color,'isOn','False') end)

    -- Mid-action: cancel bot control and start a human timer if enabled
    if G.phase == 'TURN' and G.currentColor == color then
        if clearTurnTimer then clearTurnTimer() end
        if startTurnTimer then startTurnTimer('turn', color) end
    elseif G.phase == 'SELECTION' then
        local expected = G.selectionOrder and G.selectionOrder[G.selectionStep]
        if expected == color then
            G.selectionBusy = false
            if clearTurnTimer then clearTurnTimer() end
            if startTurnTimer then startTurnTimer('selection', color) end
        end
    elseif G.phase == 'SETUP' and G.setupMode == 'manual' then
        pcall(refreshManualValidation)
    end
end

-- Diff game seats vs seated humans: empty seats → bots; seated bot seats → humans.
function syncBotTakeoversFromSeats()
    local seated = {}
    pcall(function()
        for _, p in ipairs(getSeatedPlayers() or {}) do seated[p] = true end
    end)

    -- Always demote bots when a human is sitting on that color (setup + in-game)
    local colors = {}
    if G.players and #G.players > 0 then
        for _, c in ipairs(G.players) do colors[#colors+1] = c end
    else
        -- Setup / pre-start: check all known seat colors that might be toggled as bots
        for _, c in ipairs({'Red','Green','Blue','White','Pink','Yellow','Orange','Purple'}) do
            colors[#colors+1] = c
        end
    end
    for _, color in ipairs(colors) do
        if seated[color] and isBot(color) then
            humanTakeover(color)
        end
    end

    -- Promote empty in-game seats to bots (not during setup)
    if not G.players or #G.players == 0 then return end
    if G.phase == 'SETUP' then return end
    for _, color in ipairs(G.players) do
        if not seated[color] and not isBot(color) then
            botTakeover(color)
        end
    end
end
end)() -- bot AI nested scope (locals limit)

-- TTS API: onPlayerChangeColor(player_color) — ONE string arg (the NEW color).
-- Grey = spectator/disconnect. Any other color = player sat in that seat.
function onPlayerConnect(player)
    if hudOnPlayerSeated then hudOnPlayerSeated(player) end
    if G.phase=='SETUP' then
        refreshRank9Toggles()
        refreshScenarioDisplay()
        refreshManualValidation()
    end
end

function onPlayerChangeColor(player_color)
    if type(player_color) ~= 'string' then
        -- Defensive: some older snippets passed a Player; accept either
        if type(player_color) == 'table' and player_color.color then
            player_color = player_color.color
        else
            return
        end
    end
    -- Seat list can lag one tick; retry briefly
    Wait.time(function()
        if player_color ~= 'Grey' and humanTakeover then
            humanTakeover(player_color)
        end
        if hudOnPlayerSeated and player_color ~= 'Grey' then
            hudOnPlayerSeated({ color = player_color })
        end
        if syncBotTakeoversFromSeats then
            syncBotTakeoversFromSeats()
            Wait.time(function()
                if player_color ~= 'Grey' and humanTakeover then
                    humanTakeover(player_color)
                end
                syncBotTakeoversFromSeats()
            end, 0.35)
        end
        if G.phase=='SETUP' then
            refreshRank9Toggles()
            refreshScenarioDisplay()
            refreshManualValidation()
        end
    end, 0.1)
end

-- TTS API: onPlayerDisconnect(player) — Player object.
function onPlayerDisconnect(player)
    local color = player and player.color
    if color and color ~= 'Grey' then
        botTakeover(color)
    else
        -- Color may already be Grey; fall back to seat diff
        Wait.time(syncBotTakeoversFromSeats, 0.1)
    end
end

function onSave()
    if BOT and BOT.encodeSave then return BOT.encodeSave() end
    return ''
end

function onLoad(saved_data)
    math.randomseed(os.time())
    if BOT and BOT.decodeSave then BOT.decodeSave(saved_data) end
    if HUD and HUD.installUiWrap then HUD.installUiWrap() end
    buildUI()
    refreshUniqueSetupUI()
    captureDeckResetAnchors()
    captureWorkshopLoadHomes(true)  -- Workshop/save load = new baseline (overwrite)
    refreshScenarioDisplay()
    refreshManualButtons()
    refreshManualValidation()
    refreshRank9Toggles()
    -- Init mode display
    UI.setValue('txtMode','Mode: Scenario — '..SCENARIOS[1].name)
    UI.setAttribute('togAutoEnd', 'isOn', G.autoEndTurn and 'True' or 'False')
    UI.setAttribute('togTurnTimer', 'isOn', G.turnTimerEnabled and 'True' or 'False')
    refreshTurnTimerDurationButtons()
    clearTurnTimer()
    if HUD and HUD.installUiWrap then HUD.installUiWrap() end
    if setupHubApplyTab then setupHubApplyTab() end
    if hudShowPickerForSeated then hudShowPickerForSeated() end
    if BOT and BOT.refreshDifficultyUI then BOT.refreshDifficultyUI() end
    log('loaded. '..BUILD_LABEL..'. Workshop homes snapshotted for Reset Table. Configure the cast, then Start Game.')
end