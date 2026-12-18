#!/usr/bin/env python3
# Three-arm pause class: read 200KB, pause 6s, read 25s window.
# Record body bytes + closed-by-server timing. GT decides class.
import os, sys, socket, time, hashlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
RUN = B.RUN
big8m = open(f"{RUN}/www/big8m.bin","rb").read()
want = hashlib.md5(big8m).hexdigest()

def pause_arm(arm, binpath=None):
    if binpath: B.ARMS[arm]["bin"] = binpath
    port = B.ARMS[arm]["port"]
    p = B.start_server(arm)
    try:
        s = socket.create_connection(("127.0.0.1", port), timeout=10)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4096)
        s.sendall(b"GET /big8m.bin HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
        s.settimeout(30)
        buf = b""; t0 = time.time(); closed_at = None
        while len(buf) < 200000:
            d = s.recv(65536)
            if not d: closed_at = time.time()-t0; break
            buf += d
        if closed_at is None:
            time.sleep(6.0)
            try:
                while time.time()-t0 < 35:
                    d = s.recv(65536)
                    if not d: closed_at = time.time()-t0; break
                    buf += d
            except socket.timeout:
                pass
        s.close()
        head, _, body = buf.partition(b"\r\n\r\n")
        print(f"pause_{arm}: body={len(body)}/{len(big8m)} complete={len(body)==len(big8m) and hashlib.md5(body).hexdigest()==want} closed_at={None if closed_at is None else round(closed_at,2)} elapsed={round(time.time()-t0,2)}", flush=True)
    finally: B.stop_server(p)

pause_arm("ours", f"{RUN}/slanginx-ours-w1E4")
pause_arm("ours", f"{RUN}/slanginx-ours-w1F1")
pause_arm("gt")
print("GTPAUSE_DONE")
