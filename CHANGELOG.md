# Changelog — Citadels (Scripted setup)

Steam Workshop: [Citadels (Scripted setup)](https://steamcommunity.com/sharedfiles/filedetails/?id=2186767639) (`2186767639`)

## Unreleased (main) — Reset Table crash fix

Script synced from the live TTS Script Builder (`.tts/bundled/Global.lua` = `.tts/objects/Global.lua`). Not yet republished to the Workshop.

- **Reset Table no longer crashes** with `Value cannot be null. Parameter name: key` right after `Game reset by host.`, and can no longer get stuck on "Resetting...". Root cause: the reset re-scanned the table (`getAllObjects()`) in the same frame as its own `takeObject`/deck-merge calls; TTS raises a .NET exception for that which Lua `pcall` cannot catch. Each step now takes one snapshot before mutating, cards go into home decks via `putObject`, and the steps run on a flat, token-guarded schedule with an always-run finalizer.
- Re-clicking Reset after ~12s recovers if a previous pass died mid-way; failed steps are reported in chat.
- **Character selection confirm popup** — when it is your turn to pick and you drop a character card from the pool into your hand **or onto your player area**, a popup only you can see asks "Choose Assassin (#1)?" with **Yes / No**. Yes locks the card in exactly like the side-panel "I've Chosen My Character" button (which still works); No just closes it. Never shown to bots, other players, or during the 2p/3p face-down discard step; it closes itself when selection moves on, the timer fires, you press the side button, or Reset Table runs.
- **Selection timer** — when the countdown runs out, a character card you already placed in your hand or on your area is locked in instead of a random pick; the random auto-pick only happens if no such card is found.
- **Unchosen character cards no longer get stuck in a hand** — if you had pulled two pool cards into your hand (e.g. Thief + Trader) and the timer ran out, or you answered Yes to the popup, the named / first-placed card is kept and every other pool card you were holding is returned face-down to the table for the next player. Cards leaving a hand are now teleported clear of the hand zone before gliding (a plain smooth move was being snapped back into the hand, which is why the card looked like it "tried to leave"). A 1st character already locked in on 2p/3p second picks is never returned.
- **Wizard can no longer keep more than 1 card** from the target's hand. Root cause: `returnWizardCards` treated *every* borrowed card sitting in the Wizard's hand as "kept", so dragging two (or more) of the target's cards into your hand let you keep all of them. Now the Wizard's **Done** button refuses to lock in while 2+ borrowed cards are in your hand (it tells you to put the extras back and press Done again), and every safety net (End Turn, turn-timer expiry, bot end, `advanceTurn`) keeps only the first borrowed card in hand order and teleports the extras — plus anything still on the table or in another hand zone — back to the target's hand. Both players get a log line naming the returned card(s).
- **Right-side HUD no longer overlaps the TTS 2.0 object hover controls.** The main Citadels panel used to be vertically centred on the right edge (600 px tall), so its bottom (status line + Manage Bots) sat on top of the new bottom-right `Flip / Rotate / Context Menu / Inspect` box that appears whenever you hover an object. It is now anchored to the top-right and occupies the 130–750 px band (1080p reference units; TTS scales screen-space XML with screen height, so 1440p is identical): below the player nameplate / Find Players row and fully above the hover box. The "Feedback" label now shares a row with the Bug / Feature buttons to keep the panel compact.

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
