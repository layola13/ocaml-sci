#!/usr/bin/env python3
"""WASM size-composition audit (unit 20a).

Builds examples/*.sa + corpus sample (every 8th demo, same口径 as
wasm_bench.py) and parses each module: per-section bytes, locals
declaration bytes (run-length grouping headroom), data segment
count/overhead/merge headroom, dead-stub count, element entries,
type count, and byte-pattern counts for the inline alloc/release
bodies (heap-magic i64.const, once per site) and trunc sequences
(signed shl/shr, unsigned masks) that have shorter encodings.

Usage: wasm_size_audit.py [corpus_root]
Env: SA_STD_PATH defaults to <corpus>/sa_std.
"""
import gzip
import os
import statistics
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
CORPUS = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
TMP = tempfile.mkdtemp(prefix="wasm_size_audit_")

SEC_NAMES = {1: "type", 2: "import", 3: "function", 4: "table",
             5: "memory", 6: "global", 7: "export", 9: "element",
             10: "code", 11: "data"}


def uleb(data, i):
    n = shift = 0
    while True:
        b = data[i]
        i += 1
        n |= (b & 0x7f) << shift
        if not b & 0x80:
            return n, i
        shift += 7


def sleb(data, i):
    n = shift = 0
    while True:
        b = data[i]
        i += 1
        n |= (b & 0x7f) << shift
        shift += 7
        if not b & 0x80:
            if b & 0x40:
                n -= 1 << shift
            return n, i


def parse(data):
    assert data[:4] == b"\x00asm"
    i = 8
    secs = {}
    info = {"total": len(data), "gzip": len(gzip.compress(data, 9)),
            "locals_decl": 0, "locals_grouped": 0, "n_locals": 0,
            "data_segs": 0, "data_payload": 0, "data_overhead": 0,
            "data_merge_saving": 0, "stubs": 0, "funcs": 0,
            "types": 0, "imports": 0, "exports": 0, "elem_entries": 0,
            "code_bodies": 0}
    while i < len(data):
        sid = data[i]
        i += 1
        size, i = uleb(data, i)
        start = i
        secs[SEC_NAMES.get(sid, str(sid))] = size + (i - start) + 1
        end = i + size
        if sid == 1:
            info["types"], _ = uleb(data, i)
        elif sid == 2:
            info["imports"], _ = uleb(data, i)
        elif sid == 7:
            info["exports"], _ = uleb(data, i)
        elif sid == 9:
            nseg, j = uleb(data, i)
            for _ in range(nseg):
                flag, j = uleb(data, j)
                if flag == 0:
                    assert data[j] == 0x41
                    _, j = sleb(data, j + 1)
                    assert data[j] == 0x0b
                    j += 1
                    cnt, j = uleb(data, j)
                    info["elem_entries"] += cnt
                    for _ in range(cnt):
                        _, j = uleb(data, j)
                else:
                    raise ValueError(f"element flag {flag}")
        elif sid == 10:
            nfunc, j = uleb(data, i)
            info["funcs"] = nfunc
            for _ in range(nfunc):
                body_size, j = uleb(data, j)
                body_start = j
                if body_size == 3:  # unreachable stub: 0 locals, unreachable, end
                    info["stubs"] += 1
                nruns, k = uleb(data, j)
                decl_start = j
                runs = []
                for _ in range(nruns):
                    cnt, k = uleb(data, k)
                    runs.append((cnt, data[k]))
                    k += 1
                    info["n_locals"] += cnt
                info["locals_decl"] += k - decl_start
                # grouped: merge adjacent same-type runs
                grouped = []
                for cnt, ty in runs:
                    if grouped and grouped[-1][1] == ty:
                        grouped[-1] = (grouped[-1][0] + cnt, ty)
                    else:
                        grouped.append((cnt, ty))
                def uleb_len(n):
                    return max(1, (n.bit_length() + 6) // 7)
                info["locals_grouped"] += uleb_len(len(grouped)) + sum(
                    uleb_len(c) + 1 for c, _ in grouped)
                info["code_bodies"] += body_size
                j = body_start + body_size
        elif sid == 11:
            nseg, j = uleb(data, i)
            info["data_segs"] = nseg
            segs = []
            for _ in range(nseg):
                seg_start = j
                flag, j = uleb(data, j)
                assert flag == 0
                assert data[j] == 0x41
                addr, j = sleb(data, j + 1)
                assert data[j] == 0x0b
                j += 1
                ln, j = uleb(data, j)
                segs.append((addr, ln, j - seg_start))
                info["data_payload"] += ln
                info["data_overhead"] += j - seg_start
                j += ln
            # merging adjacent segments: pay the zero gap, save the
            # following segment's overhead; merge while it wins
            segs.sort()
            cur_end = None
            for addr, ln, ovh in segs:
                if cur_end is not None and addr - cur_end < ovh:
                    info["data_merge_saving"] += ovh - (addr - cur_end)
                cur_end = max(cur_end or 0, addr + ln)
        i = end
    info["secs"] = secs
    # byte patterns: heap magic sleb (alloc+release sites, 1 each),
    # signed trunc shl/shr pairs, unsigned mask consts
    def sleb_bytes(n):
        out = bytearray()
        while True:
            b = n & 0x7f
            n >>= 7  # arithmetic for negative in python
            sign = b & 0x40
            if (n == 0 and not sign) or (n == -1 and sign):
                out.append(b)
                return bytes(out)
            out.append(b | 0x80)
    magic = b"\x42" + sleb_bytes(0x5a17f00d12345678)
    info["magic_sites"] = data.count(magic)
    info["strunc"] = sum(
        data.count(b"\x42" + sleb_bytes(64 - bits) + b"\x86\x42"
                   + sleb_bytes(64 - bits) + b"\x87")
        for bits in (8, 16, 32))
    info["umask32"] = data.count(b"\x42" + sleb_bytes(0xffffffff) + b"\x83")
    info["umask_small"] = sum(
        data.count(b"\x42" + sleb_bytes((1 << bits) - 1) + b"\x83")
        for bits in (8, 16))
    return info


def build(src, name):
    out = os.path.join(TMP, name + ".wasm")
    p = subprocess.run([SA, "build-wasm", src, "-o", out], env=ENV,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return out if p.returncode == 0 else None


def pct(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(q * len(xs)))]


def report(label, items):
    rows, fails = [], 0
    for name, src in items:
        wasm = build(src, label + "_" + name.replace("/", "_"))
        if wasm is None:
            fails += 1
            continue
        info = parse(open(wasm, "rb").read())
        info["name"] = name
        rows.append(info)
    tot = sum(r["total"] for r in rows)
    print(f"\n== {label}: built {len(rows)} build_fail {fails} "
          f"total {tot}B median {statistics.median([r['total'] for r in rows]):.0f}B "
          f"p90 {pct([r['total'] for r in rows], 0.9)}B "
          f"max {max(r['total'] for r in rows)}B "
          f"gzip median {statistics.median([r['gzip'] for r in rows]):.0f}B ==")
    sec_tot = {}
    for r in rows:
        for k, v in r["secs"].items():
            sec_tot[k] = sec_tot.get(k, 0) + v
    for k, v in sorted(sec_tot.items(), key=lambda kv: -kv[1]):
        med = statistics.median([r["secs"].get(k, 0) for r in rows])
        print(f"  sec {k:9s} total {v:8d} ({100*v/tot:5.1f}%) median {med:.0f}B")
    def agg(key, note=""):
        vals = [r[key] for r in rows]
        print(f"  {key:18s} total {sum(vals):8d} median "
              f"{statistics.median(vals):.0f} max {max(vals)} {note}")
    agg("locals_decl")
    saving = sum(r["locals_decl"] - r["locals_grouped"] for r in rows)
    print(f"  locals grouping saving total {saving}B "
          f"({100*saving/tot:.2f}% of total), modules affected "
          f"{sum(1 for r in rows if r['locals_decl'] > r['locals_grouped'])}/{len(rows)}")
    agg("data_segs"); agg("data_payload"); agg("data_overhead")
    agg("data_merge_saving")
    agg("stubs"); agg("funcs"); agg("types"); agg("imports")
    agg("exports"); agg("elem_entries")
    agg("magic_sites", "(alloc+release inline sites)")
    print(f"  modules magic_sites>=2: "
          f"{sum(1 for r in rows if r['magic_sites'] >= 2)}/{len(rows)}, "
          f">=4: {sum(1 for r in rows if r['magic_sites'] >= 4)}")
    agg("strunc", "(signed trunc seqs, 6B -> 1B extend)")
    agg("umask32", "(u32 mask 6B -> wrap+extend 2B)")
    agg("umask_small")
    for r in sorted(rows, key=lambda r: -r["total"])[:8]:
        print(f"  big {r['name']}: {r['total']}B gzip {r['gzip']} "
              f"code {r['secs'].get('code',0)} data {r['secs'].get('data',0)} "
              f"funcs {r['funcs']} stubs {r['stubs']} magic {r['magic_sites']} "
              f"locals_decl {r['locals_decl']} data_segs {r['data_segs']}")
    return rows


def main():
    ex = sorted(f[:-3] for f in os.listdir(os.path.join(ROOT, "examples"))
                if f.endswith(".sa"))
    report("examples", [(n, os.path.join(ROOT, "examples", n + ".sa"))
                        for n in ex])
    demos = []
    for suite in ("rosetta", "js"):
        base = os.path.join(CORPUS, "demos", suite)
        for name in sorted(os.listdir(base)):
            p = os.path.join(base, name, "main.sa")
            if os.path.exists(p):
                demos.append((f"{suite}/{name}", p))
    report("corpus-sample-every8", demos[::8])


if __name__ == "__main__":
    main()
