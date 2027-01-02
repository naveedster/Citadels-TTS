#!/usr/bin/env python3
"""Execute Lua on TTS Global via External Editor API (port 39999 / reply 39998)."""
import json, socket, threading, sys, time

def exec_lua(script, timeout=6.0):
    responses = []
    def listen():
        srv = socket.socket()
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        srv.bind(('127.0.0.1', 39998))
        srv.listen(8)
        srv.settimeout(timeout)
        end = time.time() + timeout
        try:
            while time.time() < end:
                try:
                    conn, _ = srv.accept()
                except socket.timeout:
                    break
                with conn:
                    conn.settimeout(1.5)
                    data = b''
                    try:
                        while True:
                            chunk = conn.recv(65536)
                            if not chunk: break
                            data += chunk
                    except socket.timeout:
                        pass
                    if data:
                        responses.append(data.decode('utf-8', errors='replace'))
        finally:
            srv.close()
    t = threading.Thread(target=listen, daemon=True)
    t.start()
    time.sleep(0.15)
    msg = json.dumps({"messageID": 3, "guid": "-1", "script": script}) + "\n"
    s = socket.socket(); s.settimeout(5)
    s.connect(('127.0.0.1', 39999))
    s.sendall(msg.encode()); s.close()
    t.join(timeout=timeout+1)
    return responses

if __name__ == '__main__':
    script = sys.argv[1] if len(sys.argv) > 1 else 'return "ok"'
    for r in exec_lua(script):
        print(r)
