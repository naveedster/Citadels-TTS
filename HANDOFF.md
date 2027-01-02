# HANDOFF.md: start here (local AI takeover, 2027-01-02)

You are taking over development of the **Citadels (Scripted setup)** Tabletop Simulator mod from the cloud assistant. Read this file, then `AGENTS.md` (the coding rules). Follow both.

## The project

- Owner: Naveed (Steam persona `Naveed`). He is a "vibe coder" who directs AI and doesn't hand-write much code, so explain things simply and do the work yourself.
- Steam Workshop item: **Citadels (Scripted setup)**, ID **2186767639**, https://steamcommunity.com/sharedfiles/filedetails/?id=2186767639 (owned by Naveed's Steam account).
- GitHub repo (source of truth): https://github.com/naveedster/Citadels-TTS
- The whole game is one Lua file: `.tts/bundled/Global.lua` (~16,000+ lines, ~800 KB). `.tts/objects/Global.lua` must be a byte-identical copy.
- Official rulebook text: `local-notes/official_rulebook.txt` (not in git). Rules audit: `local-notes/rules_audit.txt`.

## IMPORTANT for a small local model

Global.lua is far bigger than your context window. **Never read the whole file.** Use `grep -n` (or `rg -n`) to find the function, then read only about 50–150 lines around it with `sed -n 'START,ENDp'`. Make small, targeted edits. After every edit, copy bundled to objects and run lint.

## Current state (2027-01-02)

- `main` = commit `5c6eab2` — **PR #17 merged** (HUD perf, ribbon abilities, Abbot/Marshal fixes, rank-8 dual abilities), build label `2027-01-02.4` (see `BUILD_ID` near line 32). Pushed to GitHub; the live table runs this build. **Workshop publish is in progress**: the owner was walking through Modding → Workshop Upload (update item 2186767639) as of this commit. Confirm with him that the upload finished before calling it published.
- PR #17 branch `cursor/hud-perf-ribbon-abilities-b40c` is merged; future work branches from `main`. The old build contents were:
  - The 0.5 s HUD poll removed (it was killing frame rate).
  - Ability buttons on the ribbon bar with a popup to pick targets.
  - Abbot fixes, with income as any mix of gold or cards.
  - Bug/Feature buttons on the bottom row.
  - Cancelling a targeting ability never uses it up.
  - ASCII `v`/`^` glyphs. The owner's font can't draw ▾ or ⌄.
  - A random player gets the first crown.
  - The Marshal picker only shows players with something he can seize and afford.
  - Rank 8 (Warlord, Diplomat, Marshal) can use both abilities in either order.
- Bump `BUILD_ID` / `BUILD_LABEL` every time you push a new build, so the owner can see in chat which build his table runs.

## Workflow rules the owner set (follow them)

1. **Rule changes need the owner's approval.** Look up the official rulebook, explain the change, and wait for a yes before changing game rules.
2. **Never merge a PR or publish to the Workshop without his explicit go-ahead.**
3. **Only push a build to his running TTS table when he says "push".** A push reloads the table and wipes any game in progress.
4. Batch fixes, then do one test pass at the end. Test one full game per change. His own playtest is the final pass.
5. Merge approved PRs promptly instead of stacking many open PRs.
6. UI rules:
   - No scrolling anywhere, so no ScrollView.
   - Every panel is draggable.
   - The ribbon bar stays compact.
   - Use ASCII symbols when unsure a glyph renders.
7. Bots have difficulty levels and a pinch of randomness. They play like humans, not perfectly, and use only public information.
8. When testing, always use all 30 district cards and test 2p and 3p too. Turn on debug mode while testing.
9. Rulebook facts we rely on:
   - Gold is unlimited, so spawn more when the bank runs out.
   - 2p uses ranks 1–8 with no Emperor. 3p uses ranks 1–9.
   - No Queen at 3–4 players.
   - The Wishing Well counts itself.

## Pushing a build to TTS on this Mac (External Editor API)

1. Open Tabletop Simulator and load the Citadels table (a game or a saved table).
2. From the repo folder run:
   `python3 tools/tts/tts_push_global.py .tts/bundled/Global.lua`
3. Success shows **"Captured 108 Workshop home positions"** and then **"[Citadels] loaded. Build …"**. "Captured 0" means the Citadels table isn't loaded.
4. To run a Lua snippet in the live game: `echo 'print(BUILD_LABEL)' | python3 tools/tts/tts_probe.py`. It uses port 39999 to send and 39998 to reply. `G` is local, so it isn't reachable. Global functions are.
5. Lua errors show in TTS chat and in `~/Library/Logs/Tabletop Simulator/Player.log`.

The owner also plays on his Windows "ManCave" PC (TTS at D:/SteamLibrary). The same scripts work there with `python` instead of `python3`.

## Git workflow

```bash
cd ~/Citadels-TTS
git checkout cursor/hud-perf-ribbon-abilities-b40c   # current work (PR #17)
git pull
# ...edit .tts/bundled/Global.lua...
cp .tts/bundled/Global.lua .tts/objects/Global.lua
python3 tools/lint.py          # must print PASS
git add -A && git commit -m "Describe the change"
git push                       # needs GitHub login (see below)
```

- For new work, make a branch from `main` and open a PR on GitHub.
- Never force-push.
- Main-chunk locals are at **198/200**, so NEVER add a new top-level `local`. Use `function name()` (global) or put things on `G`, `HUD` or `BOT`.
- Lua 5.2 (MoonSharp). No `//`, no bitwise operators, and no `utf8` library.
- Pushing to GitHub from this Mac needs a login once. Install GitHub CLI (`brew install gh`, then `gh auth login`), or use a personal access token as the password.

## Publishing to the Steam Workshop (only when the owner says so)

1. Merge the approved PR into `main`.
2. Load the Citadels table in TTS and push main's `Global.lua` (see above). Check that it loads clean.
3. Save the table. In TTS, use Modding, then Workshop Upload, and choose to **update the existing item 2186767639**. Don't create a new one. Add a short change note.
4. Only one TTS session per Steam account can be open. Close TTS on the other PC first.

## Open items

- Confirm the Workshop upload of build `2027-01-02.4` (item 2186767639) completed; then mark this published in HANDOFF.
- The owner still has to choose table art, minimalist or thematic.
- Owner feedback is usually about small UI or rules details. Fix it, bump the build, lint, commit, and push to TTS when he says "push".
