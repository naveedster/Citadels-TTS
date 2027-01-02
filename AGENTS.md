# AGENTS.md — Citadels TTS

> **Start with `HANDOFF.md`** for the current state, the owner's workflow rules, the TTS push steps and Workshop publishing.

Practical checklist for anyone editing this Tabletop Simulator mod. The live script is MoonSharp Lua 5.2 in a single file. Read this before changing `.tts/bundled/Global.lua`.

## Script layout

- Source of truth: `.tts/bundled/Global.lua`
- `.tts/objects/Global.lua` must stay **byte-identical** to the bundled copy. After every edit, copy one onto the other.
- UI is generated from Lua strings. `buildUI()` calls `UI.setXml(...)`. Later HUD branches also build layout variants with `HUD.build*Xml` and prefixes `''`, `md_`, `rb_`, `rbmd_`, `pl_`, `plmd_`. Shared values are mirrored with `HUD.mirrorAttribute`.
- Run `python3 tools/lint.py` (or `bash tools/lint.sh`) before you commit.

## MoonSharp / Lua 5.2

TTS embeds MoonSharp, which is Lua 5.2. Do not use Lua 5.3+ features.

- No `//` integer division, no bitwise operators (`&`, `|`, `~`, `<<`, `>>`).
- Do not assume the `utf8` library exists.
- `goto` exists in 5.2, but do not jump into the scope of a local. Prefer structured loops. Existing `goto continue` labels are intentional; do not add new ones casually.
- Parse with `luac5.2 -p`. `luac` from 5.3/5.4 is the wrong checker.

## Main-chunk 200 local limit

Lua 5.2 allows 200 locals in one function. The main chunk is already near that cap (about 195–197). Crossing 200 makes the script fail to load.

- **Never add a new top-level `local`.** Put new state and helpers on global tables such as `HUD`, `BOT`, or `G`.
- A `do ... end` block does **not** free main-chunk locals. Wrap helpers in an IIFE: `;(function() ... end)()`.
- `local function foo()` at file scope counts as a main-chunk local. `function foo()` is a global and does not.
- Check the count with `luac5.2 -l .tts/bundled/Global.lua` (first `locals` line of the main chunk). Lint warns at 196+ and fails above 200.

## UI XML

- Every XML `id` must be unique across **all** generated variants, including prefixed HUD copies (`md_btnStart`, `rb_btnStart`, …).
- Every `onClick` / `onValueChanged` must name a **global** function. TTS cannot call a `local function`.
- **No ScrollView or VerticalScrollView anywhere.** That is an owner rule. Show every control; grow the panel instead of scrolling.
- `UI.setAttribute` on an inactive panel is unreliable. Unity also drops a dragged `offsetXY` when a panel is set `active=false`. Hide top-level draggable panels with `visibility="HudHidden"` and leave them `active=true`. An empty visibility string (`""`) means everyone can see the element.
- Per-player UI uses `visibility` as a pipe-separated color list (`Red|Blue`). Do not toggle `active` for one player's collapse/compact/layout choice.
- Use `UI.setXml` sparingly, and **never during play**. Rebuild attributes on the existing tree instead.
- New HUD IDs that must stay in sync across layouts belong in the mirror lists (`HUD.MIRROR_IDS` / prefixes) when those tables exist.

## Timing and game flow

- `Wait.time` callbacks can overlap. Guard async work with tokens or phase checks.
- Reset racing Start is a real failure mode: Start must refuse while a reset is in progress, and a late reset finalizer must not clobber a game that already started.
- TTS can throw uncatchable .NET errors if `getAllObjects()` runs in the same frame as spawn/merge. Snapshot first, then mutate.

## Bots and rules

- Bots may use **only public information**. Do not read hidden character owners or another player's hand unless a character ability legally reveals that information.
- Any rules change must cite the official Citadels rulebook (2021 edition / the expansion text this mod implements). Do not invent house rules.

## Testing in TTS

1. Enable **Debug Logging** in the HUD (test only — the console is visible to every player and can spoil secrets).
2. Inject the script through the TTS External Editor API on `127.0.0.1:39999`:
   - message `1` = get scripts
   - message `0` = save & play
3. Check `Player.log` for Lua errors after load, Start, Reset, and a full turn.
4. Confirm both `Global.lua` copies still match.

Typical log locations:

- Windows: `%USERPROFILE%\Documents\My Games\Tabletop Simulator\Player.log` (also `Logs\Player.log` on newer builds)
- macOS: `~/Library/Logs/Tabletop Simulator/Player.log`

## Git and publish workflow

- Work on a feature branch. Open a pull request into `main`.
- Never force-push.
- The owner approves merges and Workshop publishes. Do not merge or publish on your own.

## Lint

```bash
python3 tools/lint.py
# or
bash tools/lint.sh
```

The script needs Python 3. It uses `luac5.2 -p` / `luac5.2 -l` when Lua 5.2 is installed. If `luac5.2` is missing, `tools/lint.py` falls back to a built-in Lua 5.2 parser and local-counter (documented in the script). CI installs `lua5.2` and runs the linter on pull requests.

Checks: parse, main-chunk locals, identical `Global.lua` copies, duplicate XML IDs (including `x('name')` HUD prefixes), global UI handlers, and no scroll-view tags.

## Optional pre-commit hook

```bash
cat > .git/hooks/pre-commit << 'EOF'
#!/bin/sh
python3 tools/lint.py || exit 1
EOF
chmod +x .git/hooks/pre-commit
```

The hook is optional and local. It is not installed by the repo.
