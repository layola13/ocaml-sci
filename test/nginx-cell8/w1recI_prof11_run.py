#!/usr/bin/env python3
# Drive prof11 binary (segment I, muse 62921), read sa_prof counters via process_vm_readv.
# idx: 0 find_sub_crlf 1 hv_cl 2 hv_te 3 recv_syscall 4 poll_probe 5 accept4
#      6 qclaim 7 store_parse 8 allocbuf 9 parse_total 10 empty 11 acc_entry->recvdone
import os, sys, time, json, ctypes, struct, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

BIN = "/home/hatch/workspace/ocaml-nginx/cell8-run/slanginx-ours-w1Iprof11"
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

NAMES = {0: "find_sub_crlf", 1: "hv_cl", 2: "hv_te", 3: "recv_syscall",
         4: "poll_probe", 5: "accept4", 6: "qclaim", 7: "store_parse",
         8: "allocbuf", 9: "parse_total", 10: "empty", 11: "acc_entry_recvdone"}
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
                "ns_per_req": round(dc / r["ok"] * 1e9 / tsc_hz, 1),
                "calls_per_req": round(dn / r["ok"], 3)}
    def pr(i):
        return per[i][1] / r["ok"] * 1e9 / tsc_hz
    out["parse_residual_ns_per_req"] = round(pr(9) - pr(0) - pr(1) - pr(2), 1)
    out["acc_preparse_ns_per_req"] = round(pr(11) - pr(9) - pr(3) - pr(4) - pr(5) - pr(8), 1)
    print(json.dumps(out, indent=1), flush=True)
    json.dump(out, open(os.path.join(HERE, "w1recI_prof11.json"), "w"), indent=1)
finally:
    B.stop_server(p)
print("PROF11 DONE")
