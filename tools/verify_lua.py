#!/usr/bin/env python3
"""Static checks for Citadels Global.lua / generated UI."""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LUA = ROOT / '.tts/bundled/Global.lua'
LUA2 = ROOT / '.tts/objects/Global.lua'

DUMP = r'''
dofile(%q)
local ok, err = pcall(dofile, %q)
if not ok then io.stderr:write(tostring(err).."\n"); os.exit(1) end
if onLoad then
  local ok2, err2 = pcall(onLoad, '')
  if not ok2 then io.stderr:write('onLoad: '..tostring(err2).."\n"); os.exit(1) end
end
local xml = ''
-- tts_stub stores last xml on a local; rebuild by calling buildUI if needed
if buildUI then pcall(buildUI) end
-- Re-read by wrapping: stub UI.setXml saved nothing globally. Call again after patch.
'''

def main():
    errors = []
    if LUA.read_bytes() != LUA2.read_bytes():
        errors.append('bundled/Global.lua != objects/Global.lua')

    parse = subprocess.run(['luac5.2', '-p', str(LUA)], capture_output=True, text=True)
    if parse.returncode != 0:
        errors.append('luac parse failed: ' + parse.stderr.strip())
    else:
        print('luac5.2 -p: pass')

    listing = subprocess.run(['luac5.2', '-l', str(LUA)], capture_output=True, text=True)
    locals_n = None
    in_main = False
    for line in listing.stdout.splitlines():
        if line.startswith('main <'):
            in_main = True
            continue
        if in_main and line.startswith('function <'):
            break
        if in_main and 'locals' in line:
            m = re.search(r'(\d+) locals', line)
            if m:
                locals_n = int(m.group(1))
            print('main chunk:', line.strip())
    if locals_n is None:
        errors.append('could not count main-chunk locals')
    elif locals_n > 200:
        errors.append(f'main-chunk locals {locals_n} > 200')
    else:
        print(f'main-chunk locals: {locals_n} / 200')

    dump_lua = ROOT / 'tools/_dump_xml.lua'
    dump_lua.write_text(
        "dofile([[%s]])\n"
        "local captured = nil\n"
        "local old = UI.setXml\n"
        "UI.setXml = function(xml) captured = xml; return old(xml) end\n"
        "local ok, err = pcall(dofile, [[%s]])\n"
        "if not ok then io.stderr:write(tostring(err)..'\\n'); os.exit(1) end\n"
        "if onLoad then\n"
        "  local ok2, err2 = pcall(onLoad, '')\n"
        "  if not ok2 then io.stderr:write('onLoad: '..tostring(err2)..'\\n'); os.exit(1) end\n"
        "end\n"
        "if not captured and buildUI then pcall(buildUI); end\n"
        "if not captured then io.stderr:write('no xml captured\\n'); os.exit(1) end\n"
        "print(captured)\n"
        % (ROOT / 'tools/tts_stub.lua', LUA)
    )
    gen = subprocess.run(['lua5.2', str(dump_lua)], capture_output=True, text=True)
    dump_lua.unlink(missing_ok=True)
    if gen.returncode != 0:
        errors.append('XML generate failed: ' + (gen.stderr or gen.stdout).strip())
        xml = ''
    else:
        xml = gen.stdout
        print('generated XML bytes:', len(xml))

    ids = re.findall(r'\bid="([^"]+)"', xml)
    seen = {}
    dups = []
    for i in ids:
        seen[i] = seen.get(i, 0) + 1
    for i, n in seen.items():
        if n > 1:
            dups.append(f'{i} x{n}')
    print(f'XML ids: {len(ids)} refs, {len(seen)} unique')
    if dups:
        errors.append('duplicate XML ids: ' + ', '.join(dups[:30]))

    seat_bot_ids = [
        'btnBotDiffEasyG', 'btnBotDiffNormalG', 'btnBotDiffHardG',
        'btnBotDiffG_Red', 'btnBotDiffG_Blue', 'togBotFlavorG', 'pnlBotsGame',
    ]
    missing_seat = []
    for color in ('Red', 'Blue', 'White'):
        for prefix in ('', 'md_', 'rb_', 'pl_'):
            for bot_id in seat_bot_ids:
                full = f'{color}_{prefix}{bot_id}'
                if full not in seen:
                    missing_seat.append(full)
    if missing_seat:
        errors.append('missing per-player bot UI ids: ' + ', '.join(missing_seat[:20]))
    else:
        print('per-player bot UI ids present on seat HUD copies')

    handler_refs = re.findall(r'\bon(?:Click|ValueChanged)="([^"]+)"', xml)
    handlers = set(handler_refs)
    text = LUA.read_text(encoding='utf-8', errors='replace')
    missing = []
    for h in sorted(handlers):
        if re.search(r'function\s+' + re.escape(h) + r'\s*\(', text):
            continue
        # Dynamic factories: onTargetRank_3, onBtnPick_2, onBtnTimerDur_30
        base = re.sub(r'_\d+$', '', h)
        if base != h and (
            re.search(r'function\s+' + re.escape(base) + r'\s*\(', text)
            or (base + '_') in text
            or re.search(re.escape(base) + r'_', text)
        ):
            continue
        missing.append(h)
    # Count every onClick/onValueChanged attribute in generated XML, matching
    # the HUD branch checker. Unique names collapse the six HUD copies and
    # Setup Hub repeats of the same callback.
    print(f'XML handler references: {len(handler_refs)}')
    print(f'XML unique handler names: {len(handlers)}')
    if missing:
        errors.append('missing callbacks: ' + ', '.join(missing))
    else:
        print('all onClick/onValueChanged callbacks resolve')

    if errors:
        print('FAIL')
        for e in errors:
            print(' -', e)
        return 1
    print('PASS')
    return 0

if __name__ == '__main__':
    sys.exit(main())
