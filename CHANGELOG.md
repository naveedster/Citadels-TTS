# Changelog — Citadels (Scripted setup)

Steam Workshop: [Citadels (Scripted setup)](https://steamcommunity.com/sharedfiles/filedetails/?id=2186767639) (`2186767639`)

## Unreleased — HUD performance, ribbon abilities, and Abbot rules

- Removed the 0.5s HUD height poll. Visibility and layout now refresh only when something changes, with a Lua-side attribute cache so identical `UI.setAttribute` writes are skipped. Idle HUD `setAttribute` traffic dropped from 108 calls/second to 0 in the harness.
- Compact ribbon shows the current ability and unique-district buttons on the bar next to End, with short labels. Targeting, Blackmail Reveal/Pass, and Abbot income open a centred draggable popup instead of expanding the drawer. Card and Pill layouts keep their in-panel pickers.
- Abbot Collect is consumed only after gold is transferred or a tied richest player is chosen. Spending gold later in the turn can make Collect available. Income and Collect are independent. Income asks for a gold/card combination, including School of Magic as religious. Cardinal is unchanged.
- Bug and Feature sit on the last row of every HUD layout and theme that shows them. Debug, timer, and bot controls keep their current order.
- Cancelling a targeting popup no longer consumes the ability. Marshal seize, Warlord, Diplomat, Assassin, Thief, Witch, Magician, Blackmailer, Spy, Emperor, Magistrate, Wizard, Abbot, and Armory stay usable until the action completes.
- Expand and collapse controls use ASCII `v` and `^` so TTS fonts that cannot draw ▾/▴ still show a label. Build `2027-01-02.1` is shown on the Setup Hub and UI picker.

## Unreleased — Magistrate warrant rules

- Signed warrants stay face-down when the warranted character is called. The Magistrate may reveal the warrant only after that player pays to build, and confiscation is optional.
- Confiscation refunds gold spent (Thieves' Den cards stay spent), scores the district's printed face value for the Magistrate, updates city types/costs, refuses duplicates, and skips unpaid Framework / Necropolis builds so the next paid build can still be taken.
- Blank warrants must be placed on occupied character ranks. Bot Magistrates decide confiscation from public city information only.
## Unreleased — Remaining rules audit fixes

- Rank 4 crown, Bishop protection, Queen killed-rank-4 payout, Emperor target/card rules, Witch gather-then-bewitch, Trader trade-build limit, Tax Collector 2–3p other-character tax, Artist `cityCosts`, Abbot richest-player ties, Alchemist/Poor House order, Witch Park/Poor House timing, Quarry/Wizard duplicate name counts, Magician/Blackmailer HUD instead of chat-only, 4p Queen scenario fallback, and Round 1 deal-before-selection.
- Bank gold substitutes (rulebook p. 6): when the bowl is short, clone unlocked `Gold` coins so physical coins keep matching the HUD.

## Unreleased — Bot difficulty and human-like play

- **Bot difficulty** — Setup Hub and Manage Bots now have a default Easy / Normal / Hard setting plus a per-bot cycle control, so one table can mix difficulties. Settings live on game state, survive Reset Table, and are written by a light `onSave` / `onLoad` snapshot. Adding a bot logs `[BOT] Blue (Hard) is now a computer player.`
- **Scored bot decisions** — character draft, gold vs cards, keep/build choice, rank targeting, and unique-district use now score legal options from public information and sample with softmax/temperature. Easy blunders more and sometimes forgets abilities; Hard is stronger but still imperfect.
- **No-cheat targeting** — bots no longer look up hidden character owners or other players' hands except when a character ability legally reveals that hand (Spy / Wizard / Seer / Emperor card take). Face-up discards are skipped.
- **Think time and optional flavor** — bots wait a slightly varied 0.6–2.0s. Rare in-theme chat lines sit behind a toggle that is off by default. Debug Logging prints one `[BOT DBG]` reason line per sampled decision.
- Headless harness: `lua5.2 tools/bot_harness.lua`.
- Difficulty controls stay inside Setup Hub and Manage Bots. Manage Bots grows the Card body, Pill dock, and compact ribbon drawer to fit Easy / Normal / Hard, per-bot cycle buttons, and flavor chat, with no scrolling. Controls use the shared HUD ids (`btnBotDiffEasyG`, `md_btnBotDiffG_Red`, and the other layout prefixes).

## Unreleased (main) — Setup Hub and per-player HUD layouts

Script synced from the live TTS Script Builder (`.tts/bundled/Global.lua` = `.tts/objects/Global.lua`). Not yet republished to the Workshop.

- **Unified Setup Hub** — Character Setup and Unique Districts now share one left-side panel with `Characters` | `Unique Districts` tabs. Unique-district buttons keep a fixed height (`preferredHeight` + `flexibleHeight="0"`) so they no longer stretch. The hub hides when the game starts and comes back on Reset Table / Play Again. Start Game is also on the hub footer.
- **Per-player UI picker** — each seated player can choose a HUD layout and visual theme without changing anyone else's view (`visibility` + a Lua preferences table). A compact picker appears on load / seat; every layout has a `UI` button to reopen it.
- **Three synced HUD layouts** sharing the existing state-update pipeline: Floating Card (default, ~270 px, draggable, collapsible), Top Command Ribbon (compact ~600 px bar under the TTS toolbar, with a drop-down drawer), and Minimalist Pill + contextual dock.
- **Two visual themes**, switchable per player: Medieval Thematic (dark oak, parchment, antique gold `#C8A45D`) and Modern Dark (slate). No external image URLs.
- Targeting prompts that used to share the duplicate id `txtTargetPrompt` now use `txtTargetPrompt` (rank) and `txtTargetPromptPlayer` (player/district), kept in sync by the HUD pipeline.
- Main-chunk locals stay under the Lua 5.2 limit of 200 (new HUD state lives on the global `HUD` table).
- **Playtest fixes:** TTS MoonSharp cannot assign `UI.setAttribute` / `UI.setValue`, so HUD mirroring now shadows `UI` with a proxy table around `HUD.rawUI`. Buttons use explicit `textColor`. The Top Command Ribbon sits below the TTS 2.0 toolbar. The Pill dock starts compact and grows only when details or targeting are open. Setup Hub cast list, icon-button widths, Auto End label, and Floating Card empty padding were tightened.
- **Follow-up playtest:** `onBtnReady` ignores a click after the last character is chosen, when `G.selectionOrder[G.selectionStep]` is already nil. Ribbon rank targeting wraps the 3 button rows and Cancel instead of leaving empty space under the grid.
- **Soak-test fixes:** Game Over and Reset Table hide unique-district and turn-action buttons. Start Game is blocked while a reset is in progress, and the reset finalizer no longer re-enables Start after a new game has begun. The Minimalist Pill starts to the right of the Setup Hub so it no longer covers the hub tabs.
- **Layout-switch fixes:** Card body height is measured per theme prefix. Debug / Auto End / Turn Timer / in-game bot toggles sync `isOn` across all HUD copies. Pill details height follows gold lines and Manage Bots. Game Over hides targeting and the countdown. UI picker buttons highlight the current layout and theme. Ribbon/Pill headers keep `PHASE · Player` and leave the countdown on `txtTurnTimer`. Pill top offset is `-86`. Dynamic button colors stay on each variant's theme. Setup Hub and its minimized tab are draggable.
- **Compact ribbon:** the Top Command Ribbon is a short top-center bar (~600 px) with phase, character, timer, gold/cards, and the primary turn actions. Abilities, uniques, targeting, scoreboard, and tools live in a dynamically sized drawer. The bar is draggable.
- **Draggable UI:** every top-level panel and popup can be dragged, including the UI picker, selection confirm popup, Final Scores panel, and the legacy unique-districts tab. Nested targeting panels stay inside their HUD parents. Show/hide does not reset a dragged position.
- **Ribbon playtest fixes:** targeting opens the ribbon drawer and shows the target buttons. Drag panels stay active and hide with visibility, so a dragged position survives layout switches and Setup Hub minimize. The compact bar shows each player's gold and hand cards, keeps labels on one line, and the default Pill sits clear of the Ribbon.
- **Load freeze fix:** removed the per-seat HUD copies that multiplied XML ids and froze Tabletop Simulator on load. Pill timer text still shows the countdown only.
- **Drag persistence:** shared Setup Hub, tabs, and scoreboard hide by scale and skip unchanged visibility writes. A layout or theme switch can still reset that player's dragged HUD position, because TTS rebuilds the panel when visibility changes.
- **Ribbon prompts:** Blackmail Pay/Refuse and Wizard Done open a closed Ribbon drawer, the same way targeting does.

## Unreleased (main) — Reset Table crash fix

- **Reset Table no longer crashes** with `Value cannot be null. Parameter name: key` right after `Game reset by host.`, and can no longer get stuck on "Resetting...". Root cause: the reset re-scanned the table (`getAllObjects()`) in the same frame as its own `takeObject`/deck-merge calls; TTS raises a .NET exception for that which Lua `pcall` cannot catch. Each step now takes one snapshot before mutating, cards go into home decks via `putObject`, and the steps run on a flat, token-guarded schedule with an always-run finalizer.
- Re-clicking Reset after ~12s recovers if a previous pass died mid-way; failed steps are reported in chat.
- **Character selection confirm popup** — when it is your turn to pick and you drop a character card from the pool into your hand **or onto your player area**, a popup only you can see asks "Choose Assassin (#1)?" with **Yes / No**. Yes locks the card in exactly like the side-panel "I've Chosen My Character" button (which still works); No just closes it. Never shown to bots, other players, or during the 2p/3p face-down discard step; it closes itself when selection moves on, the timer fires, you press the side button, or Reset Table runs.
- **Selection timer** — when the countdown runs out, a character card you already placed in your hand or on your area is locked in instead of a random pick; the random auto-pick only happens if no such card is found.
- **Unchosen character cards no longer get stuck in a hand** — if you had pulled two pool cards into your hand (e.g. Thief + Trader) and the timer ran out, or you answered Yes to the popup, the named / first-placed card is kept and every other pool card you were holding is returned face-down to the table for the next player. Cards leaving a hand are now teleported clear of the hand zone before gliding (a plain smooth move was being snapped back into the hand, which is why the card looked like it "tried to leave"). A 1st character already locked in on 2p/3p second picks is never returned.
- **Wizard can no longer keep more than 1 card** from the target's hand. Root cause: `returnWizardCards` treated *every* borrowed card sitting in the Wizard's hand as "kept", so dragging two (or more) of the target's cards into your hand let you keep all of them. Now the Wizard's **Done** button refuses to lock in while 2+ borrowed cards are in your hand (it tells you to put the extras back and press Done again), and every safety net (End Turn, turn-timer expiry, bot end, `advanceTurn`) keeps only the first borrowed card in hand order and teleports the extras — plus anything still on the table or in another hand zone — back to the target's hand. Both players get a log line naming the returned card(s).
- **Right-side HUD redesigned for the TTS 2.0 UI.** The main Citadels panel used to be a fixed 600 px block centred on the right edge, so it sat on top of the new bottom-right `Flip / Rotate / Context Menu / Inspect` hover box and, with 8 players connected, under the top-right player list. It is now a compact 270 px column that starts just below the host nameplate (y 130 in 1080p reference units; TTS scales screen-space XML with screen height, so 1440p is identical) and:
  - **shows everything, no scrolling** — the body is a fixed 570 px box (y 160–730, clear of the hover box) in which every row has a fixed height, so nothing is ever stretched or squeezed; a full turn view with 8 players fits exactly, and the box grows only while targeting panels, Manage Bots or extra ability buttons need more room. Score lines, buttons and rows were tightened a little so this fits;
  - **drags** — grab the `CITADELS` title bar to move it anywhere on screen (per client); only the title bar is kept on screen, so with 6–8 players connected just drag the panel down or onto the table;
  - **collapses** — `–` shrinks it to just the title bar, which keeps showing the phase / whose turn / timer countdown; `+` restores it;
  - **condenses** — `▾` hides the secondary chrome (debug toggle, feedback row, mode line, Auto End / Turn Timer settings, Manage Bots) so only live game info and action buttons remain; `▴` brings everything back.
  Collapse and compact are per player (implemented with the `visibility` attribute), so one person's choice never changes another's panel. The "Feedback" label now shares a row with the Bug / Feature buttons, Round and Crown share a row, and the minimized `Character Setup` / `Unique Districts` tabs moved 60 px right so they clear TTS 2.0's bottom-left chat bubble.

## 2026-09-14 — True soft Reset Table
- Start Game packs unused cast assets into the stash bag instead of leaving/losing them.
- Reset Table pours the bag back to setup homes and unmerges uniques (no destructive deck `Object.reset()`).
- 2026-09-16: Workshop-load homes snapshotted in `onLoad` (plain `{x,y,z}` copies); soft reset restores to those homes. Not a Save Game / Workshop reload.

## 2026-09-13 — Workshop update

Published the scripted improvements below to the Workshop item from a clean SETUP table.

### Fixes & features in this release

- **Turn timer** — optional countdown for human selection/turns (30s–2m); on turn expiry auto-takes 2g if needed then ends turn; selection auto-picks.
- **Spectator → bot** — `onPlayerChangeColor` uses the correct single-color signature; empty seats promote to bots and resume mid-action.
- **Human claims bot seat** — sitting on a bot color deactivates that bot and returns control.
- **Wizard** — borrowed hand cards return on Done, End Turn, timer expiry, and turn advance (not only Done).
- **Reset Table** — releases hands, restores districts/uniques to home decks, reseats characters/tokens, returns loose gold (two passes). Truly destroyed objects still need Workshop reload.
- **Feedback** — in-game Bug / Feature buttons draft to Notebook + chat with GitHub Issues links ([naveedster/Citadels-TTS](https://github.com/naveedster/Citadels-TTS)).
- **Notebook tabs** — use `addNotebookTab` / `editNotebookTab` (fixed non-existent `setNotebookTabs`).
- **Reload Workshop** host button + Notebook guide for a factory-fresh load.
- Earlier static fixes: `!skip`/`!state` outside TURN, Tax Collector GUID case, Artist pagination, 200-local IIFE for bot AI, crown dump in bug report.

### Triage labels on GitHub Issues

`needs-triage` → `approved` / `denied` (+ `player-report`)

### Detailed engineering notes

See [CHANGELOG_IMPROVEMENTS.md](CHANGELOG_IMPROVEMENTS.md).
