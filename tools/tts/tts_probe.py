import json, socket, threading, time, sys
LUA = sys.stdin.read()
bag=[]
def run():
    s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR,1)
    s.bind(('127.0.0.1',39998)); s.listen(16); s.settimeout(0.3)
    end=time.time()+6
    while time.time()<end:
        try: c,_=s.accept()
        except socket.timeout: continue
        with c:
            c.settimeout(1.0); d=b''
            try:
                while True:
                    x=c.recv(65536)
                    if not x: break
                    d+=x
            except socket.timeout: pass
            if d: bag.append(d.decode('utf-8','replace'))
    s.close()
t=threading.Thread(target=run,daemon=True); t.start(); time.sleep(0.3)
cli=socket.socket(); cli.connect(('127.0.0.1',39999))
cli.sendall((json.dumps({"messageID":3,"returnID":"7","guid":"-1","script":LUA})+'\n').encode()); cli.close()
t.join(7)
for b in bag: print(b[:1500])
