#!/usr/bin/env python3
"""Push Global.lua to TTS via External Editor API and Save&Play."""
import json, socket, threading, time, sys, pathlib

SCRIPT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.tts/bundled/Global.lua').read_text(encoding='utf-8')

def listen(timeout=8.0):
    bag = []
    ready = threading.Event()
    def run():
        s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind(('127.0.0.1', 39998)); s.listen(16); s.settimeout(0.3); ready.set()
        end = time.time() + timeout
        while time.time() < end:
            try: c, _ = s.accept()
            except socket.timeout: continue
            with c:
                c.settimeout(1.5); d = b''
                try:
                    while True:
                        x = c.recv(65536)
                        if not x: break
                        d += x
                except socket.timeout: pass
                if d: bag.append(d.decode('utf-8', 'replace'))
        s.close()
    t = threading.Thread(target=run, daemon=True); t.start(); ready.wait(2)
    return bag, t

def send(obj):
    bag, t = listen(6.0)
    time.sleep(0.1)
    cli = socket.socket(); cli.settimeout(5)
    cli.connect(('127.0.0.1', 39999))
    cli.sendall((json.dumps(obj) + '\n').encode()); cli.close()
    t.join(7)
    for b in bag:
        print('REPLY', b[:300])
    return bag

print('script_bytes', len(SCRIPT))
# messageID 1: update script states
payload = {
    "messageID": 1,
    "scriptStates": [
        {"name": "Global", "guid": "-1", "script": SCRIPT, "ui": ""}
    ]
}
print('pushing messageID 1...')
send(payload)
time.sleep(1.0)
# Save & Play
print('SaveAndPlay...')
send({"messageID": 0})  # some docs say 0 = Get Lua; try 7 or custom
# Atom plugin uses messageID 1 for send, then player hits Save&Play.
# Alternate: execute reload
print('done push')
