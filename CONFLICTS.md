# Integration conflict log (PRs #8–#15)

Test-only merge onto `cursor/bot-difficulty-humanlike-3e8a` (PR #7 + PR #6).
Merge order: #8 → #9 → #10 → #11 → #12 → #13 → #14 → #15.

`.tts/objects/Global.lua` was kept identical to `.tts/bundled/Global.lua` after every resolution. Objects-file hunks matched the bundled hunks and are not listed twice.

## Clean merges

| PR | Branch | Result |
|---|---|---|
| #8 | `cursor/witch-resume-district-buttons-e638` | Clean |
| #9 | `cursor/rules-selection-discard-1e47` @ `8f5b7c1` | Clean (includes 2p Rank 9 skip + not-recommended override) |
| #10 | `cursor/endgame-scoring-fixes-e181` | Clean |
| #15 | `cursor/agents-md-lint-b4b5` | Clean (AGENTS.md, lint scripts, CI) |

## Later source-branch updates

- PR #9 head `8f5b7c103a32bcf0d402f487f93dcbe863135538` was already the second parent of the original #9 merge.
- PR #14 later landed `3d025aa8fa949232e04fa05c18a3caf3e0b7ac7c` (empty-bank substitute Gold, cap 40). Merged after #15 as `3153a40`. Auto-merge was clean for both `Global.lua` copies, `CHANGELOG.md`, and `tools/rules_checks.lua`. Integration tax-cost checks and the Armory / beautify `cityCosts` fixes stayed in place.

## PR #11 `cursor/unique-district-fixes-cc9b`

Conflicted with PR #10 scoring comments and earlier bot Monument checks. 10 bundled hunks (same 10 in objects).

1. **endGame Statue / Monument comments**
   - HEAD (#10): Monument has no empty-hand bonus; Statue is +5.
   - Incoming (#11): Statue +3 comment (stale).
   - **Kept HEAD.** Official 2016 Statue bonus is +5 with the crown. Monument still only counts as 2 toward completion.

2–10. **Bot build legality (nine similar sites)**
   - HEAD: inline `Monument` + `monumentBlockedForCity(color)` guards.
   - Incoming: `isDistrictBuildLegal(color, card.name, card.dtype)`.
   - **Kept incoming.** `isDistrictBuildLegal` already includes the Monument 5-district cap plus Secret Vault / duplicate / gold checks, so every PR #11 bot path stays enforced.

## PR #12 `cursor/magistrate-warrant-fixes-e2fa`

Conflicted with PR #11 printed-cost scoring and Monument confiscation. 3 bundled hunks + 2 `tools/bot_harness.lua` hunks.

1. **`onDistrictBuilt` face value**
   - HEAD: `scoreValue = printedCost`.
   - Incoming: `scoreValue = cost` and `thievesPaid = false`.
   - **Kept both:** `scoreValue = printedCost` and `thievesPaid = false`. Thieves' Den still discounts gold paid only; Magistrate refunds use `thievesPaid`.

2. **Magistrate confiscation branch**
   - HEAD: immediate confiscation, with a Monument 5-district refusal.
   - Incoming: optional `magistrateOfferConfiscation(...)` and `magistrateHasIdentical`.
   - **Kept incoming optional flow, and kept HEAD's Monument cap** in the offer/apply path so a Magistrate with 5+ districts still cannot take Monument.

3. **Paid-build completion**
   - HEAD: inline cityScore / cityNames / tax / completion updates.
   - Incoming: `finishPaidDistrictBuild(...)`.
   - **Kept incoming helper**, which already scores printed face value.

4. **`tools/bot_harness.lua` helpers**
   - HEAD: `checkSelectionRules` from PR #9.
   - Incoming: `runMagistrateRuleChecks`.
   - **Kept both helpers.**

5. **Harness call site**
   - HEAD: `checkSelectionRules()`.
   - Incoming: `runMagistrateRuleChecks()`.
   - **Kept both calls.** A missing `end` after the merge was restored so the harness still parses.

## PR #13 `cursor/rank8-warlord-diplomat-marshal-96c7`

Conflicted with Monument swap caps from PR #11. 2 bundled hunks.

1. **Bot Diplomat candidate scan**
   - HEAD: Monument swap legality + printed-cost difference.
   - Incoming: `BOT.rank8BuildingCost` / `rank8GreatWallExtra` / `rank8DiplomatPay`.
   - **Kept incoming Rank 8 cost helpers and HEAD Monument caps.** Diplomat pay uses beautify/Great Wall; Monument still cannot enter a city that would have 5+ districts after the swap.

2. **Bot Diplomat execute path**
   - Same split as hunk 1.
   - **Kept both:** Rank 8 printed/building cost helpers, Keep skip, and Monument caps.

## PR #14 `cursor/rules-remaining-audit-fixes-de28`

Conflicted with Magistrate, Rank 8, Monument, and Witch/Trader state already on the integration branch. 9 bundled hunks + CHANGELOG.

1. **Deal-before-selection delay**
   - HEAD: 1.0s after the deal (PR #9 comment).
   - Incoming: 1.5s.
   - **Kept HEAD 1.0s** and the deal-before-selection rule. Both comments describe the same rulebook requirement.

2. **`onBtnEnd` guards**
   - HEAD: wait while `G.magistratePending`.
   - Incoming: Witch must bewitch before ending the initial turn.
   - **Kept both guards.**

3. **`onTargetCancel` off-turn exceptions**
   - HEAD: Magistrate may cancel/pass confiscation.
   - Incoming: Blackmailer reveal and killed-Emperor heir exceptions.
   - **Kept all three off-turn cases.**

4. **Player-picker ownership**
   - HEAD: Magistrate confiscation picker is owned by the Magistrate.
   - Incoming: Blackmailer / Emperor heir pickers.
   - **Kept all three ownership checks.**

5. **Marshal seize scoring**
   - HEAD: add `baseCost` and set `cityNames[distName] = true`.
   - Incoming: add `cost` and `cityAddDistrictName`.
   - **Kept printed `baseCost` (HEAD/PR #13) and `cityAddDistrictName` (incoming)** so Quarry duplicate counts stay correct.

6. **Magistrate confiscation vs PR #14 rewrite**
   - HEAD: optional warrant reveal from PR #12, plus Monument cap.
   - Incoming: old immediate confiscation, but with `cityAddDistrictName`.
   - **Kept PR #12 optional flow and Monument cap.** Ported `cityAddDistrictName` into `magistrateApplyConfiscation`.

7. **Paid build completion**
   - HEAD: `finishPaidDistrictBuild`.
   - Incoming: inline updates using `cityAddDistrictName`.
   - **Kept `finishPaidDistrictBuild`**, and made that helper call `cityAddDistrictName`.

8. **`botEndTurn`**
   - HEAD: wait while Magistrate pending; Alchemist refund.
   - Incoming: skip Poor House/Park on Witch initial / bewitched gather-only; Alchemist refund after Poor House.
   - **Kept both:** Magistrate wait, unique end-of-turn skip, Alchemist-after-Poor-House.

9. **Trader bot build limit / Framework fallback**
   - HEAD: generic build-limit check.
   - Incoming: Trader ignores the 1-build cap for trade districts; Framework fallback when the limit is reached.
   - **Kept incoming Trader/Framework logic.**

10. **CHANGELOG.md**
    - HEAD: Magistrate warrant section.
    - Incoming: remaining audit section.
    - **Kept both sections.**

## Suggested real merge order

The conflict-heavy order is the one used here: land scoring (#10) and uniques (#11) before Magistrate (#12), then Rank 8 (#13), then the remaining audit (#14). Selection (#8/#9) and lint (#15) stayed clean on this base.

After that order, also take the later heads that landed while this integration was in progress:

- #9 `8f5b7c103a32bcf0d402f487f93dcbe863135538` — already included; 2-player Rank 9 skip and the not-recommended override.
- #14 `3d025aa8fa949232e04fa05c18a3caf3e0b7ac7c` — empty-bank substitute Gold, capped at 40 live clones. Merged cleanly on top of this integration.
