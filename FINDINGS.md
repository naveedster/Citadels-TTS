# Fuzz findings

Integration branch: `cursor/integration-test-all-prs`.
Harness: `lua5.2 tools/fuzz.lua 5000 1` plus directed adversarial/edge specs.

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

## Checks that stayed green after the integration fixes

- `python3 tools/lint.py` (copies identical, locals 194/200, XML ids unique, handlers resolve, no scroll views)
- `lua5.2 tools/rules_checks.lua` (including empty-bank substitute checks from #14)
- existing witch / scoring / unique / rank8 / bot harness scripts
- smoke fuzz: 17 directed specs + 8 random games + empty-bank / 2p Rank 9 probes, 0 failures

## 5000-game run

Pending at the time this file was first written. Final stats will be filled in after `lua5.2 tools/fuzz.lua 5000 1`.
