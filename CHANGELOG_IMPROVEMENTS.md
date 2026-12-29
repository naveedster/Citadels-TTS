# Citadels TTS — Improvements Changelog

**Date:** 2026-09-11 → 2026-09-13 (Workshop publish)  
**Source edited:** `scripts/lua_0.lua`  
**Deliverable:** `Global.lua` (copy of fixed script)

## Fixes applied

### HIGH — Host / blackmail chat commands gated behind TURN
- `onChat` previously returned immediately when `G.phase ~= 'TURN'`, so host `!reset` / `!skip` / `!state` never ran in SELECTION (dead `!skip` SELECTION branch). Blackmail `!flip` / `!pass` were also after that gate (and after the current-player check).
- Restructured: host commands first (any phase, `player.host`); then blackmail `!flip`/`!pass` (any phase, blackmailer-gated); then TURN + current-player gate for `!emperor` / `!beautify` only.

### HIGH — Spectator → bot takeover typo
- In `onPlayerChangeColor`, corrected `G.playersa` → `G.players`.
- Without this, leaving a seat to Grey (spectator) errored on `ipairs(nil)` and never called `botTakeover`.

### MEDIUM — Bot AI Tax Collector GUID case
- Replaced `GUID.taxCollector` with `GUID.taxcollector` at 4 bot-AI sites (bluff groups + score branches).
- Matches the GUID table key and the human/execute paths. Bots now classify/score Tax Collector correctly.

### LOW — Bug-report crown dump
- `onBtnBugReport` now reports `G.players[G.crownIndex]` instead of unset `G.crownColor`.

### HIGH — Main-chunk 200-local limit (`luac5.4 -p`)
- Late bot-AI helpers (`botBestBlackmailerTargets` … `botTakeover`, including `botDoTurn`) are wrapped in an IIFE `;(function() … end)()`.
- Note: a plain `do … end` does **not** help — locals still count toward the enclosing function’s 200-slot limit. A nested function scope is required.
- `botTakeover` is a global function (callable from `onPlayerChangeColor` / `onPlayerDisconnect`); internal bot helpers remain locals inside the IIFE.
- `luac5.4 -p Global.lua` exits 0.

### MEDIUM — Artist beautify picker (>8 districts)
- Added `refreshArtistPickButtons()` with simple pagination:
  - ≤8 unbeautified districts: same 8-button UI as before.
  - >8: page size 6 on buttons 1–6; buttons 7/8 are Prev/Next.
- Both Artist ability entry points use the helper; `handleRankPick` (`artist_beautify`) maps button index through `G.artistPickPage`.
- Chat fallback: `!beautify <n>` (1-based index into the sorted unbeautified list; lists names if invalid).

## Skipped / remaining

### MEDIUM — `onSave` / mid-game `onLoad` restore
- **Skipped** for this pass (per request): full serialize of `G` mid-game is large and risky (phase, gold, cast, warrants, museum piles, physical card sync).
- `onLoad` still only builds UI / captures reset homes.
- **Remaining work:** selective JSON save of critical `G` fields + careful restore if mid-game reload matters.

### LOW — Abbot income split UI capped at 0–7 gold
- Not in this fix list; left unchanged.

## Verification
- `luac5.4 -p Global.lua` → exit 0
- No remaining `G.playersa` or `GUID.taxCollector` in code

## Turn timer option (2026-09-12)
- New sidebar toggle: **⏱ Turn Timer** (off by default).
- Duration buttons: **30s / 60s / 90s / 2m** (default 60s).
- When enabled, humans get a countdown on:
  - character **selection**
  - their **turn**
- Countdown shown in `txtTurnTimer` (turns red at ≤10s; private nags at 10s and 5s).
- On expiry: selection auto-picks via `botDoSelection`; turns auto-end (same idea as `!skip`).
- Bots are not timed. Timer clears on confirm / end-turn / round boundaries.

## Timer gold + Workshop reload button (2026-09-12)
- Turn timer expiry on a **turn**: if the player has not gathered yet, auto-take **2 gold** (Gold Mine passive applies), then end the turn.
- End-game scoreboard: host button **↻ Reload Workshop Mod** — TTS cannot load Workshop by ID from Lua, so it broadcasts the Games → Workshop path for Citadels (Scripted setup) id `2186767639` and writes a Notebook tab.

## Spectator → bot takeover fix (2026-09-12)
- Root cause: `onPlayerChangeColor` used the wrong signature. TTS passes a single `player_color` string; the handler expected `(player_object, new_color)` and always returned early.
- Now correctly treats `"Grey"` as spectator/disconnect, diffs empty seats vs `G.players`, promotes them to bots, and resumes if that seat was mid-selection/turn.

## Human sits on bot color (2026-09-12)
- Choosing a bot seat now deactivates that bot (`humanTakeover`) and syncs both bot toggles off.
- Works in setup and mid-game; if that seat is mid selection/turn, control returns to the human (timer restarts if enabled).
- `botDoTurn` bails if the seat is no longer a bot (stops a queued bot action after claim).
- `onPlayerChangeColor` now handles non-Grey sits as well as Grey spectator/disconnect.

## Wizard return-to-hand fix (2026-09-12)
- Root cause: borrowed district cards were only returned when pressing Ability2 **Done**. End Turn, timer auto-end, and `advanceTurn` cleared `wizardBorrowed*` without moving cards back, leaving them on the table.
- Added shared `returnWizardCards()` (keeps any card already in the Wizard's hand; returns the rest to the target hand zone).
- Called from Done, `onBtnEnd`, `botEndTurn`, timer TURN expiry, and as a safety net at the start of `advanceTurn` (before `currentColor` flips).
- Tracks `G.wizardBorrower` so keep/return logic stays correct across turn advance.

## Reset Table restores setup assets (2026-09-12)
- Soft reset now: release hands → restore districts/uniques to home decks → reseat known character cards/tokens → return loose gold → second pass after settle.
- Captures home positions for crown, decks, bags, and setup board too.
- Note: TTS cannot resurrect objects that were truly `destruct()`'d; Workshop reload is still the factory-fresh path.

## Player feedback → GitHub Issues (2026-09-12)
- In-game **🐛 Bug** / **💡 Feature** buttons dump state to chat + Notebook tab `Citadels Feedback` and print the GitHub new-issue URL.
- Repo: https://github.com/naveedster/Citadels-TTS — templates + labels `needs-triage` / `approved` / `denied` / `player-report`.
- No API tokens in the script; filing happens in the player's browser.

## Notebook Feedback tab fix (2026-09-13)
- Root cause: used non-existent `Notes.setNotebookTabs` (pcall swallowed the error).
- Now uses `Notes.getNotebookTabs` + `editNotebookTab` / `addNotebookTab` via `upsertNotebookTab`.
- Same fix for the Reload Workshop notebook reminder.


## Workshop publish (2026-09-13)
- Updated Steam Workshop item **Citadels (Scripted setup)** id `2186767639` from a clean SETUP table.
- URL: https://steamcommunity.com/sharedfiles/filedetails/?id=2186767639
- Includes all fixes above through the Notebook Feedback tab fix.

## True Reset Table via stash bag (2026-09-14)
- Start Game now **stashes** unused character cards/tokens/markers into `GUID.bag` (does not destroy them).
- Tracks unique districts merged into the district deck (`G.mergedUniqueGuids`).
- Reset Table no longer calls `Object.reset()` on decks (that fought `putObject` ownership).
- Reset now: clear hands → unmerge uniques to unique deck → pour stash bag back to `RESET_HOME` → reseat known pieces → return gold (two settle passes).
- Factory-fresh Workshop reload still required only if something was truly destroyed outside this flow.

## Reset Table nil-key crash fix (2026-09-15)
- Guarded `Player[color]` / `takeObject` / `RESET_HOME[guid]` against nil keys (TTS `Parameter name: key`).
- Skip `Object.reset()` on bags/decks during soft reset.
- Reset steps run under `xpcall` and log the failing step if anything still blows up.

## Workshop-load home snapshot for Reset Table (2026-09-16)
- `captureWorkshopLoadHomes(force)` walks top-level `getAllObjects()` and stores position/rotation (plus name/type) into `RESET_HOME`.
- `onLoad` calls it with **force overwrite** so each Workshop/save load becomes the soft-reset baseline; logs capture count.
- `captureKnownResetHomes()` is fill-missing only (Start Game / stash never overwrite Workshop homes with mid-setup positions).
- Stash still packs unused cast into `GUID.bag` (no `destruct`/`destroyObject`); also stashes loose unused unique cards (never the whole unique deck).
- Reset settle passes call `restoreAllWorkshopHomes()` after pouring the stash, then reseat known pieces + gold.
- Reset tooltip/status text: restores Workshop-load homes + stashed unused cast (soft reset; not a Save Game load).

## Reset Table: plain home copies + no Object.reset (2026-09-16)
- Workshop homes now store plain `{x,y,z}` copies (live Vector refs died after bag putObject → nil-key errors).
- Soft reset no longer calls `Object.reset()` at all.
- Gold / scripting triggers skipped in `restoreAllWorkshopHomes`.

## Reset Table: root-cause fix for `Value cannot be null. Parameter name: key` (2026-09-17)
- **Symptom:** host clicks Reset Table → chat shows `Game reset by host.` then red
  `[Global] Lua Error: Value cannot be null. Parameter name: key`; status stays on
  "Resetting…", Start button stuck on "↺ Resetting...", further Reset clicks ignored.
- **Root cause:** the error is a .NET `ArgumentNullException` raised inside TTS when
  `getAllObjects()` enumerates the object registry while an object is mid-spawn
  (`takeObject` in the same frame) or mid-merge (card dropped onto a deck). The Reset
  steps did exactly that: `restoreDistrictCardsToHomeDecks` swept the table **twice in
  one frame** (second `getAllObjects()` right after the first pass's `takeObject` /
  drop-merge calls), `restoreKnownResetObjects` did the same two-pass loop, and
  `returnLooseGoldToBowl` enumerated again in the same frame. MoonSharp's `pcall` /
  `xpcall` only unwind `ScriptRuntimeException`, so a CLR exception passes straight
  through every wrapper — which is why no yellow "Reset step failed" line ever appeared
  and why the earlier nil-GUID / Vector / `Object.reset` guards did not help.
- **Why it wedged the table:** the `Wait.time` chain was nested, so the escaped exception
  also cancelled every later step and the finalizer (`G.resetting` never cleared).
- **Fix:**
  - `resetTableSnapshot()` is the single `getAllObjects()` entry point for Reset/stash
    code; each step takes **one** snapshot first, then mutates. No same-frame re-scans.
  - `sweepResetSnapshot()` + `extractResetCardsFromCarrier()` do one visit per object
    (district/unique cards → home deck, known pieces → Workshop home) and stop before a
    deck collapses to its last card (TTS spawns the remainder asynchronously).
  - `moveDistrictCardToHomeDeck` prefers `homeDeck.putObject(card)` (merges this frame)
    over dropping the card above the deck (physics merge pending for several frames).
  - Reset is now a **flat** schedule (`hands` 0.1s → `unmerge` 0.8s → `stash` 1.6s →
    `homes` 2.4s → `gold` 3.2s → finalizer 4.0s), token-guarded, with the finalizer
    scheduled up-front so the UI/`G.resetting` always recover; failed steps are listed
    in chat. Re-clicking Reset after 12s starts a fresh pass if a previous one died.
  - District/unique cards are owned by deck logic only — never re-homed from `RESET_HOME`
    (a mid-game save load would otherwise "home" city cards to the table).
  - Start Game stash takes its snapshot before any `putObject` (same rule).
- Main chunk is at 197 locals (limit 200): new helpers are globals, two dead locals
  (`resetAllPhysicalObjects`, `extractKnownObjectsFromCarrier`) removed.
- Still a soft reset: TTS Lua has no Save/Load API; Workshop reload remains the
  factory-fresh path.

## Character selection confirm popup + timer lock-in (2026-12-27)
- **Why:** `onObjectClick` in the script is not a TTS event, so the only way to confirm a
  character was to drag it to hand and then walk over to the side panel for
  `btnReady`. Players asked for the confirm to come to them.
- **Trigger:** `onObjectDrop` → `selectionPopupOnDrop(player_color, obj)` runs first
  (before the district/gold handlers; a pool character card is neither). It only acts
  when `G.phase=='SELECTION'`, the dropped GUID is in `G.activeCharGuids`, the dropper
  is the human at `G.selectionOrder[G.selectionStep]`, and neither `selectionBusy` nor
  `twoPlayerDiscardPending` is set. Hand-zone membership lags the drop by a tick, so
  the location check runs 0.3 s later: **in hand** = `Player[c].getHandObjects()`
  (loose card or inside a hand deck); **on area** = within 10 units of `PLAYER_POS[c]`
  (the spread lands ≥ ~14 units out, built districts at seat ± 6, so the mat is the
  only thing inside the radius). Script moves (`player_color == ''`) and bots never
  trigger; a non-active human gets a one-line "it is X's turn" note instead.
- **UI:** top-level `pnlSelConfirm` panel (centre screen, above the table centre),
  `active="false"` in XML; `visibility` is set to the chooser's colour right before it is
  activated so only they see it. Text and the two `<Button>`s sit in a
  `VerticalLayout`/`HorizontalLayout` — no overlapping `Text` over buttons (TTS 2.0 click
  blocking). Prompt: `"Assassin (#1) is in your hand. Choose Assassin (#1)?"` (adds
  "as your 2nd character" on 2p/3p second picks).
- **Yes** (`onSelConfirmYes`): re-validates (same player, same step, card still in
  pool, not busy / not discard step), then sets `G.pendingChoice` and calls
  `onBtnReady({color=c})` — so the hand-count guard, `chosenBy` vs `chosenBy2`, card
  seating, and the 2p/3p mid-round discard hand-off are the existing code paths. If
  `onBtnReady` refuses (e.g. two pool cards in hand) the refusal message is shown and
  `pendingChoice` is cleared so a later `btnReady` press re-scans the hand.
- **No** (`onSelConfirmNo`): hides the popup only; nothing advances. It does not
  re-appear on its own — only a new player drop (same or another pool card) re-asks.
  Moving the offered card back out of hand/area also closes it.
- **Auto-hide:** `advanceSelection` (every step change, incl. the step → Theater/TURN
  hand-off and host `!skip`), `beginSelectionPhase`, `onBtnReady`, `botDoSelection`
  (seat became a bot), timer expiry, and `resetGameToSetupState` (which now also clears
  `pendingChoice` / `twoPlayerDiscardPending`).
- **Timer:** `onTurnTimerExpired` (SELECTION) now calls `selectionLockInEligibleCard(c)`
  first: `selectionFindEligibleCharCard` returns the first pool card in the player's
  hand, else the first on their area, and confirms it through the same `onBtnReady`
  path. Only when nothing eligible is found (or the 2p/3p discard step is pending) does
  it fall back to `botDoSelection`'s random pick. Chat says "locked in the character
  card they had already placed" vs "auto-picking a character".
- **200-local limit:** all state (`popup`, `AREA_RADIUS`) and helpers live in an IIFE;
  the globals exposed are `selectionPopupHide`, `selectionPopupOnDrop`,
  `selectionFindEligibleCharCard`, `selectionLockInEligibleCard`, `onSelConfirmYes`,
  `onSelConfirmNo`. Main chunk stays at 197 locals (`luac5.4 -l -l`).
- **Verification:** `luac5.3 -p` / `luac5.4 -p` exit 0; generated XML parses; a
  mocked-TTS harness (UI / Wait / Player / objects) covers hand + area triggers, Yes /
  No, dedupe, non-active / bot / district / gold / off-pool drops, 2p discard step and
  second pick, `btnReady` fallback, phase-change / reset / bot-takeover auto-hide, and
  timer expiry locking in hand or area cards (hand preferred) vs. random fallback.

## Selection lock-in: unchosen cards stuck in hand (2026-12-27)
- **Symptom (live playtest):** a player dragged two pool character cards (Thief + Trader)
  into their hand; the selection timer ran out; the game "forced" one pick, but the other
  card stayed in the player's hand and never reached the next chooser. It visibly
  "tried to move out" and snapped back.
- **Root cause 1 — lock-in refused, random fallback:** `selectionLockInEligibleCard` →
  `confirmThroughReady` → `onBtnReady`, whose hand-count guard (`#charCardsInHand > 1`)
  refused the pick *and* returned the card to the pool, so the timer fell through to
  `botDoSelection`'s random pick. Whatever was picked, every other pool card the player
  held was left in `G.activeCharGuids` **and** in their hand.
- **Root cause 2 — hand-zone recapture:** everything that moves a selection card
  (`advanceSelection` spread, mid-discard re-spread, `botDoSelection` seating) goes
  through `liftThenPlace`, which only ever called `setPositionSmooth`. A smooth move
  started on a card that is still inside a hand zone is overridden by the hand's own
  per-frame layout, so the card never escapes — exactly the "tries to leave, snaps back"
  the player saw.
- **Fix:**
  - `liftThenPlace` is hand-aware: `handZoneColorOf(o)` (`Player.getColors()` ×
    `getHandObjects()`, GUID match) finds the owning hand; if any, the card is
    **teleported** with `setPosition` to `handEjectPos(color)` = `(PLAYER_POS.x, LIFT_Y,
    PLAYER_POS.z)` — above the owner's mat, ~13 units inside the table from `HAND_POS`,
    clear of the hand volume — and the glide to `dest` is issued 0.3 s later so the hand
    has registered the exit. Cards on the table keep the old lift → glide path.
  - New `selectionReturnUnchosenCards(color, keepGuid)` (in the popup IIFE): after a pick
    is registered it walks `G.activeCharGuids` only (so a locked-in 1st character on 2p/3p
    second picks is never touched), and every other pool card in that player's hand or on
    their area is sent face-down to the centre staging row (`charStagingPos(n, 1)`); cards
    the player stacked into a hand deck are pulled out with `takeObject` at the eject spot.
    Called from `onBtnReady` (after `removeValue`) and from `botDoSelection` (timer
    auto-pick on a human seat).
  - Popup **Yes** and the timer lock-in call `onBtnReady({color=c, lockIn=true})`: the card
    is explicit, so extra pool cards in hand no longer block the pick — they are returned
    instead (player is told). The side-panel button with no explicit card still refuses
    ("return extras first"), since it cannot tell which card was meant.
- **No new top-level locals:** `handZoneColorOf`, `handEjectPos`,
  `selectionReturnUnchosenCards` are globals; `takeFromHandDeck` lives in the IIFE. Main
  chunk stays at 197 locals (`luac5.2 -l`).
- **Verification:** `luac5.2 -p` on both script copies (identical); mocked-TTS harness
  (hand zones that recapture `setPositionSmooth`, release on `setPosition`; `Wait` queue)
  covers: 4p timer expiry with two hand cards (one kept, other ejected → centre, step
  advances); popup Yes on an area card with another pool card in hand; 2p step-3 and 3p
  step-4 second picks (1st character never moved, mid-discard sub-step still reached);
  side-button refusal unchanged; random auto-pick fallback leaves no pool card in hand;
  `advanceSelection` spreading a card out of the previous chooser's hand. The same harness
  against `main` reproduces the report (lock-in refused, card recaptured by the hand).

## Setup Hub and per-player HUD layouts (2026-12-28)
- Character Setup and Unique Districts are one Setup Hub with tabs. Unique-district
  toggles use `preferredHeight` + `flexibleHeight="0"` so they no longer stretch.
- Each seated player can pick Floating Card / Top Command Ribbon / Minimalist Pill and
  Medieval / Modern Dark independently via XML `visibility` and `HUD.prefs`.
- Canonical HUD ids stay on the medieval Floating Card. `UI.setAttribute` / `UI.setValue`
  are wrapped so the other layout/theme copies stay in sync.
- Duplicate `txtTargetPrompt` ids were split; player/district targeting uses
  `txtTargetPromptPlayer`, mirrored from the original prompt updates.
- **200-local limit:** all new HUD state lives on the global `HUD` table. Main chunk is
  195 locals (`luac5.2 -l`).
- **Verification:** `luac5.2 -p`; generated XML parses with 551 unique ids and no
  duplicates; every XML handler exists in Lua; mocked-TTS harness covers default card
  layout, per-player ribbon/theme switch, picker dismiss, setup-tab switching, hub
  hide/restore, and collapse. Live TTS playtest is still required.
- **Playtest follow-up:** `HUD.installUiWrap` no longer assigns methods on TTS `UI`
  userdata. It stores the real API on `HUD.rawUI` and replaces global `UI` with a
  proxy table. Buttons set `textColor`. Ribbon sits below the TTS 2.0 toolbar. Pill
  dock height is computed from visible actions/details/targeting. Setup Hub cast
  list, icon buttons, Auto End label, and Floating Card min height were tightened.
- **Follow-up playtest:** `onBtnReady` returns when `G.selectionOrder[G.selectionStep]`
  is nil after the last character pick. Ribbon rank targeting height wraps the 3
  button rows and Cancel.
- **Soak-test follow-up:** Reset Table and Game Over hide Smithy/Lab/Museum/Armory
  and turn-action buttons. `onBtnStart` refuses clicks while `G.resetting` is true,
  and the reset finalizer skips SETUP UI restore if a new game already started.
  Pill default position is `384, -68`, to the right of the Setup Hub.
- **Layout-switch follow-up:** Card body height is measured per `''` / `md_` prefix.
  Toggle `isOn` is synced across all HUD copies. Pill details height follows gold
  lines and Manage Bots. Game Over hides targeting and the countdown. Picker
  buttons highlight the current layout/theme. Headers no longer duplicate the
  timer. Pill offset is `384, -86`. Dynamic button colors stay theme-local.
  Setup Hub and its minimized tab are draggable.
- **Compact ribbon:** Top Command Ribbon is a ~600 px top-center bar at y `-86`.
  The bar shows phase, character, timer, gold/cards, and primary turn actions.
  Abilities, uniques, targeting, scoreboard, and tools live in a drawer sized to
  its contents. The bar is draggable.
