#!/usr/bin/env python3
# Drive prof6 binary, read sa_prof counters via process_vm_readv.
# Addresses resolved from nm; counters padded 64B/index.
# Invariants: alloc+build+send+free ~= rh_subtotal; poll+rh+sendfile+mark
# ~= file_total (glue gap reported); counts: total==poll, alloc==free,
# build==send<=alloc, sendfile<=total.
import os, sys, time, json, ctypes, struct, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

BIN = "/home/hatch/workspace/ocaml-nginx/cell8-run/slanginx-ours-w1Dprof6"
nm = subprocess.run(["nm", BIN], capture_output=True, text=True).stdout
addr = {}
for line in nm.splitlines():
    parts = line.split()
    if len(parts) == 3 and parts[2] in ("sa_prof_cyc", "sa_prof_n"):
        addr[parts[2]] = int(parts[0], 16)
assert len(addr) == 2, f"nm addr missing: {addr}"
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
    return cyc, n

NAMES = {0: "file_total", 1: "file_poll", 2: "rh_alloc", 3: "rh_build",
         4: "rh_send", 5: "rh_free", 6: "file_sendfile", 7: "file_mark"}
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
           "rps": round(r["ok"] / r["wall"])}
    per = {}
    for i in range(8):
        dn = n1[i] - n0[i]
        dc = c1[i] - c0[i]
        per[i] = (dn, dc)
        if dn:
            out[f"slot{i}_{NAMES[i]}"] = {"n": dn, "ns_per_call": round(dc / dn),
                                          "ns_per_req": round(dc / r["ok"], 1)}
    rh = sum(per[i][1] for i in (2, 3, 4, 5)) / r["ok"]
    parts = (per[1][1] + sum(per[i][1] for i in (2, 3, 4, 5))
             + per[6][1] + per[7][1]) / r["ok"]
    total = per[0][1] / r["ok"]
    out["rh_subtotal_ns_per_req"] = round(rh, 1)
    out["parts_sum_ns_per_req"] = round(parts, 1)
    out["glue_gap_ns_per_req"] = round(total - parts, 1)
    out["counts"] = {NAMES[i]: per[i][0] for i in range(8)}
    print(json.dumps(out, indent=1), flush=True)
    json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "w1recD_prof6.json"), "w"), indent=1)
finally:
    B.stop_server(p)
print("PROF6 DONE")
