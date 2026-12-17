#!/usr/bin/env python3
# Drive prof5 binary, read sa_prof counters via process_vm_readv.
import os, sys, time, json, ctypes, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

libc = ctypes.CDLL("libc.so.6", use_errno=True)
class IOV(ctypes.Structure):
    _fields_ = [("iov_base", ctypes.c_void_p), ("iov_len", ctypes.c_size_t)]

def read_mem(pid, addr, n):
    buf = ctypes.create_string_buffer(n)
    local = IOV(ctypes.cast(buf, ctypes.c_void_p), n)
    remote = IOV(addr, n)
    r = libc.process_vm_readv(pid, ctypes.byref(local), 1, ctypes.byref(remote), 1, 0)
    if r != n:
        raise OSError(f"vm_readv r={r} errno={ctypes.get_errno()}")
    return buf.raw

def counters(pid):
    return (struct.unpack("<16q", read_mem(pid, 0x2183ae20, 128)),
            struct.unpack("<16q", read_mem(pid, 0x2183aea0, 128)))

NAMES = {0: "accept_common", 1: "acc_scan", 2: "acc_parse", 3: "req_free",
         4: "file_resp", 5: "get_header", 6: "resp_send", 9: "acc_handle",
         10: "file_a", 11: "file_b", 12: "file_c"}
B.ARMS["ours"]["bin"] = "/home/hatch/workspace/ocaml-nginx/cell8-run/slanginx-ours-w1Cprof3"
p = B.start_server("ours")
try:
    r0 = fixed_workload(B.ARMS["ours"]["port"], 2, 300)
    print("smoke", r0["ok"], r0["bad"], r0["err"], flush=True)
    c0, n0 = counters(p.pid)
    r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
    time.sleep(0.3)
    c1, n1 = counters(p.pid)
    out = {"ok": r["ok"], "bad": r["bad"], "err": r["err"], "rps": round(r["ok"] / r["wall"])}
    tot = 0
    for i in range(16):
        dn = n1[i] - n0[i]
        dc = c1[i] - c0[i]
        if dn:
            out[f"slot{i}_{NAMES.get(i, '')}"] = {"n": dn, "ns_per_call": round(dc / dn),
                                                  "ns_per_req": round(dc / r["ok"], 1)}
            tot += dc
    out["prof_ns_per_req_sum"] = round(tot / r["ok"], 1)
    print(json.dumps(out, indent=1), flush=True)
    json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "w1recC_prof5.json"), "w"), indent=1)
finally:
    B.stop_server(p)
print("PROF5 DONE")
