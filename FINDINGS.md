# Fuzz findings

Integration branch: `cursor/integration-test-all-prs`.
Harness: `tools/fuzz.lua` + `tools/fuzz_world.lua`.

## Live TTS break-test fixes

Checked against `main` and PRs #6–#15. All three bugs below are already on `main`.

### Start Game spam dealt twice

- **Source:** pre-existing on `main`. The Start button is setup UI, so the same fix is on PR #6 `cursor/hud-setup-hub-ui-picker-8a44`.
- **Cause:** `onBtnStart` only checked `G.phase ~= 'SETUP'`, and `startGame()` leaves the phase on `SETUP` until a later `Wait`. Extra clicks each called `startGame()`.
- **Fix:** set `G.starting` and disable Start before `startGame()`. Clear the lock on Reset Table, on a failed start, and when the game returns to setup. The existing `G.resetting` guard still runs first.
- **Check:** `lua5.2 tools/live_break_checks.lua` clicks Start five times and expects one deal.

### Ready crashed on Player userdata

- **Source:** pre-existing on `main` (landed with merged PR #3, `c5dcbb0`). Closest open rules branch is PR #9 `cursor/rules-selection-discard-1e47`.
- **Cause:** `onBtnReady` read `player.lockIn`. A TTS click passes Player userdata, which throws on that custom field. `confirmThroughReady` passes a plain table, so bots and popups did not hit it.
- **Fix:** read `lockIn` only when `type(player) == 'table'`, via `rawget`, so a userdata-like table stub cannot throw. The only custom Player field in this file was `lockIn`.
- **Check:** the same harness calls `onBtnReady` with a userdata stub that errors on unknown fields.

### Blackmail status stayed on Pay or Refuse

- **Source:** pre-existing on `main`. Status text is UI, so the same fix is on PR #6.
- **Fix:** after Pay or Refuse, `txtStatus` now says the threat is resolved.

### Blackmail status stayed on Waiting after Reveal or Pass

- **Source:** pre-existing on `main`. Status text is UI, so the same fix is on PR #6 `cursor/hud-setup-hub-ui-picker-8a44`.
- **Cause:** Refuse set `txtStatus` to “Waiting for the Blackmailer”. `blackmailerReveal` and `blackmailerPass` cleared the pending refusal and returned without writing a new status.
- **Fix:** both resolution paths set `txtStatus` to “blackmail resolved…”.
- **Check:** `lua5.2 tools/live_break_checks.lua` refuses, then Pass and Reveal, and expects the waiting text to be gone.

### Selection confirm used a stale character

- **Source:** pre-existing on `main`. Selection rules, so the same fix is on PR #9 `cursor/rules-selection-discard-1e47`.
- **Cause:** a rejected confirm left `G.pendingChoice` on the returned card. The next confirm assigned that stale card instead of the character still in hand.
- **Fix:** confirm adopts the single pool card still in hand, and a rejected confirm clears `G.pendingChoice`.

### Second reset short-dealt and logged 83 uniques

- **Source:** pre-existing on `main`. Setup and reset UI, so the same fix is on PR #6.
- **Cause:** TTS destroys the unique deck when its last card is taken. The fallback lookup then adopted the district deck. All-uniques counted every district card, dealing started before the long re-merge finished, and a unique that missed the merge stayed loose.
- **Fix:** rebuild the unique home deck, wait for unique setup before the deal, and return loose district cards to the district deck.
- **Check:** the live harness starts an all-uniques game, destroys emptied unique decks, and repeats reset/start three times. Each start deals 4 and 4, logs 30 uniques, and leaves no loose Armory.

### Gold recount silently zeroed tracked gold

- **Source:** pre-existing on `main`. Gold bookkeeping, so the same fix is on PR #14 `cursor/rules-remaining-audit-fixes-de28`. The earlier HUD port on PR #6 still contains the same recount change.
- **Cause:** `beginSelectionPhase` calls `recountPhysicalGold`, which scanned coins named Gold within radius 14 of each seat and assigned that count to `G.gold`. A scan that found none wrote 0 over the tracked total. Live Orange stayed at tracked 4 while the table scan reported 0, so the coins were missed by the seat scan (moved, stacked, renamed, or outside the radius). The code bug was treating that short scan as the spendable total.
- **Fix:** keep tracked gold, log both counts, and restore missing coins from the bowl.
- **Check:** the harness moves Orange’s coins off the seat, recounts, and expects tracked gold to stay 4 with coins restored.

### Reset Start logged 5 unique districts

- **Source:** the unique-deck wait on this branch and on PR #6.
- **Cause:** Start treated any non-empty unique deck as ready. After Reset #1 the returned cards were still arriving and merging, so Start counted the 5 cards already in the deck and left the other 25 at the anchor.
- **Fix:** Start waits until all 30 unique cards are in the home deck, with a bounded timeout, then counts and deals. Stale wait callbacks are cancelled on the next reset or start, so the wait does not grow across cycles.

### Reset Start logged 0 unique districts

- **Source:** the unique-deck rebuild on this branch and on PR #6.
- **Cause:** after the first reset, `ensureUniqueHomeDeck` spawned an empty Deck and stored its GUID. Real TTS cannot create an empty Deck, and the returned unique cards formed a separate deck beside that placeholder, so Start counted 0.
- **Fix:** adopt or gather the real unique cards at the anchor, and wait for that deck before counting and dealing. Do not spawn an empty Deck.

### Gold restore gave one seat another seat's coins

- **Source:** the recount restore on this branch, PR #14, and the earlier PR #6 port.
- **Cause:** `takeFromBowl` scheduled `liftThenPlace` without reserving the coin. Several short seats in one recount all saw the same bowl coins still in place and booked them twice.
- **Fix:** reserve each bowl coin by GUID until it leaves the bowl.

### Blackmailer Reveal click crashed

- **Source:** the picker call lives on this branch and on PR #14 `cursor/rules-remaining-audit-fixes-de28`.
- **Cause:** `handleRankPick` called `blackmailerReveal` and `blackmailerPass`, which were `local` functions declared later. Those names resolved as nil globals.
- **Fix:** forward-declare those locals. The same audit found Witch timeout calling later bot locals, and those are forward-declared too. `tools/lint.py` now fails on a local used before its declaration. The lint rule is also on PR #15.

### Wishing Well scoring

Official 2016 card text is +1 for each unique district in the city, including the Wishing Well. The current score already counts the Well itself. That scoring is unchanged. An older audit row that said the Well must exclude itself was wrong.

This is a test-only integration. Do not merge it to `main`.

## Real rules / state bugs

### Armory sacrifice left `cityCosts` stale

- **Seeds:** `900004` (and any game where Armory was sacrificed). Example drift: cityScore 9 vs cityCosts 12 after White sacrificed Armory.
- **Invariant:** cityScore must equal the sum of `cityCosts`; end-game Basilica / independent score read `cityCosts`.
- **Location:** `onBtnDistrictArmory` and bot Armory in `.tts/bundled/Global.lua`.
- **Cause:** sacrificing Armory updated `cityNames`, `citySize`, `cityScore`, `buildTypes`, and `uniqueBuilt`, but never removed Armory from `G.cityCosts`. A beautified Armory also always subtracted 3 instead of the recorded cost.
- **Fix on this branch:** both paths now call `removeDistrictFromCity(color, 'Armory', 3, 'unique')`.
- **Original PR:** pre-existing Armory bookkeeping, not introduced by PRs #8–#14. Port to whichever branch owns unique-district city state (closest: #11 unique districts / #14 remaining audit).

### Diplomat / Marshal beautify transfer missed receiver `cityCosts`

- **Seeds:** `74` (2p manual; White Diplomat swapped Watchtower for Red's beautified Manor). Also `152`. Failure text: `White game=32 independent=31 cityScore=23 costSum=22`.
- **Invariant:** independent end-game score uses `cityCosts`; Artist beautify is stored there as printed cost + 1.
- **Location:** human and bot Marshal seize, human and bot Diplomat swap.
- **Cause:** the receiver added printed cost to `cityScore` and `cityCosts`, then added +1 only to `cityScore` when a beautify marker transferred. Basilica / independent scoring then under-counted the beautified district.
- **Fix on this branch:** each transfer now calls `bumpBeautifiedCityCost` on the receiving city.
- **Original PR:** Rank 8 transfer scoring, closest to #13. Artist `cityCosts` itself was already handled by #14.

### Removing a beautified district could drop the wrong `cityCosts` entry

- **Seeds:** `74` after the receiver bump: Red `cityScore=14` vs `cityCosts=15` once White took the beautified Manor.
- **Invariant:** `cityScore` must stay equal to the sum of `cityCosts`.
- **Location:** `removeDistrictFromCity`.
- **Cause:** beautified districts store printed cost + 1, but removal tried the printed cost first. If another district in the city had that same printed cost, the unbeautified neighbor was removed and the beautified +1 stayed behind.
- **Fix on this branch:** if the removed district was beautified, prefer printed cost + 1 first.
- **Original PR:** pre-existing city-cost bookkeeping. Closest owners: #11 unique districts / #14 Artist `cityCosts`.

## Harness / test issues (not game-rule bugs)

### `tools/rules_checks.lua` tax cases used cost=1

- After PR #11, `onDistrictBuilt` resets to printed cost (Harbor 4, Town Hall 5). The old checks started at 5 gold and expected `before-1` / `before-2`.
- **Fix:** start at 10 gold and expect printed Harbor cost, then Town Hall + 1 tax.
- **Classification:** harness issue.

### Headless world needed TTS physics

These produced false failures until the stub matched Tabletop Simulator:

- Cards discarded with array-form `setPosition({x,y,z})` (`discardToBottom`) were placed at the origin, emptied the district deck, and stalled games at the 40-round cap (seed `2`).
- Hand-zone capture and deck merge were missing, so drawn/built cards vanished from `getHandObjects`.
- Beautify renamed coins to `Beautify Gold`; physical gold counts must include them.
- `pairs(STANDARD_COUNTS)` plus unsorted `pairs()` made seeds fail to reproduce across processes. The stub now builds the district deck in a fixed order and installs sorted `pairs`.
- Empty-bank substitutes need `clone` / `spawnObject`. Physical gold is now `160 + live substitutes`, with a hard cap of 40 live substitutes.

### Deck membership survived `setPosition`

An earlier shard pass, before the detach fix, failed two seeds:

- `1424` — `duplicate_card: Market guid a000c2 in deck and table`
- `2692` — `duplicate_card: Gold Mine guid a000dd in deck and hand`

`getObjectFromGUID` still returns a card that the stub left inside a deck. Game code can then `setPosition` that card into a city or hand. The stub cleared `inDeck` but left the GUID in the deck contents, so the card-count invariant saw the same card twice. `takeObject` also removed the top card when a requested GUID was missing.

- **Fix:** `setPosition` now strips the card from deck/bag contents, and `takeObject` returns nil when the GUID is absent.
- **Classification:** harness issue. Both seeds passed on the fixed stub, and the later 2200-game checkpoint included those seeds with 0 failures.

## Checks that stayed green

- `python3 tools/lint.py` (copies identical, locals 194/200, XML ids unique, handlers resolve, no scroll views)
- `lua5.2 tools/rules_checks.lua` (including empty-bank substitute checks from #14)
- existing witch / scoring / unique / rank8 / bot harness scripts
- directed fuzz: 17 adversarial/edge specs, 0 failures; probes 5/0 (finished-game gold check plus empty-bank clone, substitute count, conservation, and the 40-coin cap)

## Fuzz totals at stop

The planned 5000 random games were split into four shards after the single-process run slowed down. Shards were stopped on request after about 2.5 hours. Progress is printed every 25 games, so the numbers below are the last confirmed checkpoints. Each shard may have finished up to 24 more games after that checkpoint and before it was stopped; those extra games are not counted.

| Shard | Start seed | Last checkpoint | Confirmed seeds | Failures |
|---|---:|---:|---|---:|
| 1 | 1 | 550/1250 | 1–550 | 0 |
| 2 | 1251 | 550/1250 | 1251–1800 | 0 |
| 3 | 2501 | 550/1250 | 2501–3050 | 0 |
| 4 | 3751 | 550/1250 | 3751–4300 | 0 |

- Confirmed random games: **2200**
- Directed specs: **17**, failures **0**
- Probes: **5 pass / 0 fail**
- Failures by type on the fixed stub: **none**
- Confirmed coverage: seeds 1–550, 1251–1800, 2501–3050, 3751–4300

Not yet confirmed: 551–1250, 1801–2500, 3051–3750, 4301–5000.

## Why the run slowed

Early in the sharded run each process completed about 15 games/min. Later checkpoints were closer to 2 games/min per shard, about 8 games/min across four shards, and the user-facing aggregate had been about 2.5 games/min during the slowest stretch.

Known contributors:

- Four Lua processes shared a 4-CPU VM, each using about 80% CPU.
- Every `Wait` callback recounts physical gold, district cards, and held characters.
- The deck-detach fix scans deck and bag contents on `setPosition` when `inDeck` / `inBag` are unset. Gold coins move often, so that scan added harness cost after the stub fix.
- Later seeds include longer 6–8 player and Rank 9 games, which take more callbacks than the early 2-player games.

Lua RSS stayed around 20 MB, so this was not an out-of-memory stall.

## How to resume the remaining seeds

From the repo root, after the detach fix in `tools/fuzz_world.lua`:

```bash
# Directed specs and empty-bank / 2p probes. Already passed; optional.
lua5.2 tools/fuzz.lua 0 1

# Remaining random seeds. Start at the seed after each confirmed checkpoint.
# Replaying a few already-passed seeds is safe: the harness is seeded.
FUZZ_SKIP_DIRECTED=1 lua5.2 tools/fuzz.lua 700 551
FUZZ_SKIP_DIRECTED=1 lua5.2 tools/fuzz.lua 700 1801
FUZZ_SKIP_DIRECTED=1 lua5.2 tools/fuzz.lua 700 3051
FUZZ_SKIP_DIRECTED=1 lua5.2 tools/fuzz.lua 700 4301
```

Those four commands cover seeds 551–1250, 1801–2500, 3051–3750, and 4301–5000. Run them one at a time if the machine is slow, or in parallel on separate cores. A full single-process rerun is:

```bash
lua5.2 tools/fuzz.lua 5000 1
```
