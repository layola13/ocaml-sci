#!/usr/bin/env python3
# Drive prof8 binary (segment F, muse 62283), read sa_prof counters
# via process_vm_readv. Slots: 0 file_total 1 file_poll 2 rh_build
# 3 rh_send 4 sendto_syscall 5 sendfile_loop 6 sendfile_syscall 7 file_mark.
# Derived: sendto_glue = rh_send - sendto_syscall (per-req);
# sendfile_glue = sendfile_loop - sendfile_syscall (per-req);
# parts = poll+build+send+loop+mark; glue_gap = total - parts.
import os, sys, time, json, ctypes, struct, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

BIN = "/home/hatch/workspace/ocaml-nginx/cell8-run/slanginx-ours-w1Fprof8"
nm = subprocess.run(["nm", BIN], capture_output=True, text=True).stdout
addr = {}
for line in nm.splitlines():
    parts = line.split()
    if len(parts) == 3 and parts[2] in ("sa_prof_cyc", "sa_prof_n", "sa_prof_anom"):
        addr[parts[2]] = int(parts[0], 16)
assert len(addr) == 3, f"nm addr missing: {addr}"
print("addrs", {k: hex(v) for k, v in addr.items()}, flush=True)

libc = ctypes.CDLL("libc.so.6", use_errno=True)
class IOV(ctypes.Structure):
    _fields_ = [("iov_base", ctypes.c_void_p), ("iov_len", ctypes.c_size_t)]

def read_mem(pid, a, n):
    buf = ctypes.create_string_buffer(n)
    local = IOV(ctypes.cast(buf, ctypes.c_void_p), n)
    remote = IOV(a, n)
    r = libc.process_vm_readv(pid, ctypes.byref(local), 1, ctypes.byref(remote), 1, 0)
    if r != n:
        raise OSError(f"vm_readv r={r} errno={ctypes.get_errno()}")
    return buf.raw

def counters(pid):
    cyc = struct.unpack("<64q", read_mem(pid, addr["sa_prof_cyc"], 512))[::8]
    n = struct.unpack("<64q", read_mem(pid, addr["sa_prof_n"], 512))[::8]
    anom = struct.unpack("<64q", read_mem(pid, addr["sa_prof_anom"], 512))[::8]
    return cyc, n, anom

NAMES = {0: "file_total", 1: "file_poll", 2: "rh_build", 3: "rh_send",
         4: "sendto_syscall", 5: "sendfile_loop", 6: "sendfile_syscall",
         7: "file_mark"}
B.ARMS["ours"]["bin"] = BIN
p = B.start_server("ours")
try:
    r0 = fixed_workload(B.ARMS["ours"]["port"], 2, 300)
    print("smoke", r0["ok"], r0["bad"], r0["err"], flush=True)
    assert r0["bad"] == 0 and r0["err"] == 0, "smoke failed"
    c0, n0, a0 = counters(p.pid)
    r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
    time.sleep(0.3)
    c1, n1, a1 = counters(p.pid)
    out = {"ok": r["ok"], "bad": r["bad"], "err": r["err"],
           "rps": round(r["ok"] / r["wall"])}
    per = {}
    for i in range(8):
        dn = n1[i] - n0[i]
        dc = c1[i] - c0[i]
        per[i] = (dn, dc)
        if dn:
            out[f"slot{i}_{NAMES[i]}"] = {"n": dn, "ns_per_call": round(dc / dn),
                                          "ns_per_req": round(dc / r["ok"], 1)}
    def pr(i):
        return per[i][1] / r["ok"]
    out["sendto_glue_ns_per_req"] = round(pr(3) - pr(4), 1)
    out["sendfile_glue_ns_per_req"] = round(pr(5) - pr(6), 1)
    parts = pr(1) + pr(2) + pr(3) + pr(5) + pr(7)
    out["parts_sum_ns_per_req"] = round(parts, 1)
    out["glue_gap_ns_per_req"] = round(pr(0) - parts, 1)
    out["sendto_calls_per_req"] = round(per[4][0] / r["ok"], 3)
    out["sendfile_calls_per_req"] = round(per[6][0] / r["ok"], 3)
    out["counts"] = {NAMES[i]: per[i][0] for i in range(8)}
    out["anomalies"] = {NAMES[i]: a1[i] - a0[i] for i in range(8)}
    print(json.dumps(out, indent=1), flush=True)
    json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "w1recF_prof8.json"), "w"), indent=1)
finally:
    B.stop_server(p)
print("PROF8 DONE")
