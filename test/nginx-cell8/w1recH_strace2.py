import os, sys, subprocess, time, json, resource
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload
RUN = B.RUN
def run(arm, binpath, tag):
    a = B.ARMS[arm]
    env = dict(os.environ); env.update(a["env"]); env["SLANGINX_CONFIG"] = a["cfg"]
    def cap(): resource.setrlimit(resource.RLIMIT_AS, (6 << 30, 6 << 30))
    log = open(f"{RUN}/logs/bench-{arm}-server.log", "ab")
    p = subprocess.Popen(["strace", "-f", "-c", "-o", os.path.abspath(f"w1recH_strace_{tag}.txt"), binpath], cwd=RUN, env=env, stdout=log, stderr=subprocess.STDOUT, preexec_fn=cap, start_new_session=True)
    try:
        for _ in range(200):
            try:
                c = B.Conn(a["port"]); st, body = c.get("/hello.txt"); c.close()
                if st == 200: break
            except Exception: time.sleep(0.05)
        w = fixed_workload(a["port"], 2, 200)
        assert w["bad"] == 0, w
        r = fixed_workload(a["port"], 8, 3000)
        print(tag, json.dumps({"ok": r["ok"], "bad": r["bad"], "err": r["err"]}), flush=True)
        return r["ok"]
    finally:
        try: os.killpg(os.getpgid(p.pid), 15)
        except Exception: pass
        time.sleep(1)
        try: os.killpg(os.getpgid(p.pid), 9)
        except Exception: pass
n1 = run("ours", f"{RUN}/slanginx-ours-w1G1", "g1")
n2 = run("gt", f"{RUN}/slanginx-gt-baseline9", "gt9")
print("STRACE2 DONE", n1, n2)
