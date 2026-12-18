#!/usr/bin/env python3
# Drive prof9 binary (segment G, muse 62461), read sa_prof counters
# via process_vm_readv. rdtsc cycles, plain adds, stride 64.
# idx: 0 total 1 pre 2 rh_call 3 rh_build 4 rh_senddl 5 sendto_syscall
#      6 sf_loop 7 sf_syscall 8 mark 9 now_ms 10 rh_epi_free 11 empty
import os, sys, time, json, ctypes, struct, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

BIN = "/home/hatch/workspace/ocaml-nginx/cell8-run/slanginx-ours-w1Gprof9"
HERE = os.path.dirname(os.path.abspath(__file__))
cal = subprocess.run([os.path.join(HERE, "tsc_cal")], capture_output=True, text=True)
tsc_hz = float(cal.stdout.strip())
print("tsc_hz", tsc_hz, flush=True)
nm = subprocess.run(["nm", BIN], capture_output=True, text=True).stdout
addr = {}
for line in nm.splitlines():
    parts = line.split()
    if len(parts) == 3 and parts[2] in ("sa_prof_cyc", "sa_prof_n"):
        addr[parts[2]] = int(parts[0], 16)
assert len(addr) == 2, f"nm addr missing: {addr}"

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
    cyc = struct.unpack("<128q", read_mem(pid, addr["sa_prof_cyc"], 1024))[::8]
    n = struct.unpack("<128q", read_mem(pid, addr["sa_prof_n"], 1024))[::8]
    return cyc, n

NAMES = {0: "total", 1: "pre", 2: "rh_call", 3: "rh_build", 4: "rh_senddl",
         5: "sendto_syscall", 6: "sf_loop", 7: "sf_syscall", 8: "mark",
         9: "now_ms", 10: "rh_epi_free", 11: "empty"}
B.ARMS["ours"]["bin"] = BIN
p = B.start_server("ours")
try:
    r0 = fixed_workload(B.ARMS["ours"]["port"], 2, 300)
    print("smoke", r0["ok"], r0["bad"], r0["err"], flush=True)
    assert r0["bad"] == 0 and r0["err"] == 0, "smoke failed"
    c0, n0 = counters(p.pid)
    r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
    time.sleep(0.3)
    c1, n1 = counters(p.pid)
    out = {"ok": r["ok"], "bad": r["bad"], "err": r["err"],
           "rps": round(r["ok"] / r["wall"]), "tsc_hz": tsc_hz}
    per = {}
    for i in range(12):
        dn = n1[i] - n0[i]
        dc = c1[i] - c0[i]
        per[i] = (dn, dc)
        if dn:
            out[f"slot{i}_{NAMES[i]}"] = {
                "n": dn, "cyc_per_call": round(dc / dn),
                "ns_per_req": round(dc / r["ok"] * 1e9 / tsc_hz, 1)}
    def pr(i):
        return per[i][1] / r["ok"] * 1e9 / tsc_hz
    out["rh_glue_ns_per_req"] = round(pr(2) - pr(3) - pr(4) - pr(10), 1)
    out["sendto_glue_ns_per_req"] = round(pr(4) - pr(5), 1)
    out["sf_glue_ns_per_req"] = round(pr(6) - pr(7), 1)
    out["post_residual_ns_per_req"] = round(pr(0) - pr(1) - pr(2) - pr(6) - pr(8), 1)
    out["sendto_calls_per_req"] = round(per[5][0] / r["ok"], 3)
    out["sf_calls_per_req"] = round(per[7][0] / r["ok"], 3)
    out["counts"] = {NAMES[i]: per[i][0] for i in range(12)}
    print(json.dumps(out, indent=1), flush=True)
    json.dump(out, open(os.path.join(HERE, "w1recG_prof9.json"), "w"), indent=1)
finally:
    B.stop_server(p)
print("PROF9 DONE")
