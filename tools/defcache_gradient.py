#!/usr/bin/env python3
"""Reproducible def-cache gradient gate (expert review 2026-12-24).

Generates a deterministic synthetic project (default 100 modules,
20 functions each, call chain + const), seeds the batch cache,
then for each k in --ks changes exactly k definitions (one per
module, same-length immediate edit), rebuilds ALL modules with
def-cache-obj-batch, and byte-compares every .o against a fresh
empty-cache batch of the same sources.  Prints wall times.
Synthetic corpus: proves cache-on == fresh-full and the curve
shape; it does not replace the real-unit gradient numbers in
docs/DEF_CACHE.md.

Usage: tools/defcache_gradient.py [--sa PATH] [--modules 100]
       [--ks 1,10,50,100] [--work DIR]
"""
import argparse, hashlib, os, shutil, subprocess, sys, time

def module_src(m, changed):
    lines = [f'@const K{m} = utf8:"mod-{m}"',
             '@extern sa_print_bytes(buf: ptr, len: u64) -> void']
    for f in range(20):
        imm = 1000 + m * 100 + f + (1 if changed and f == 0 else 0)
        lines.append(f'@f{m}_{f}(x: u64) -> u64:')
        lines.append('L_ENTRY:')
        if f == 0:
            lines.append(f'    call @sa_print_bytes(&K{m}, 5)')
            lines.append(f'    y = add x, {imm}')
        else:
            lines.append(f'    a = call @f{m}_{f-1}(x)')
            lines.append(f'    y = add a, {imm}')
        lines.append('    return y')
    return '\n'.join(lines) + '\n'

def write_project(work, modules, changed_upto):
    srcdir = os.path.join(work, 'src')
    os.makedirs(srcdir, exist_ok=True)
    rows = []
    for m in range(modules):
        src = os.path.join(srcdir, f'm{m}.sa')
        with open(src, 'w') as fh:
            fh.write(module_src(m, m < changed_upto))
        rows.append((f'm{m}', src))
    return rows

def run_batch(sa, cache, rows, outdir):
    os.makedirs(outdir, exist_ok=True)
    manifest = os.path.join(outdir, 'manifest.tsv')
    with open(manifest, 'w') as fh:
        for uid, src in rows:
            fh.write(f'{uid}\t{src}\t{os.path.join(outdir, uid + ".o")}\n')
    t0 = time.time()
    r = subprocess.run([sa, 'def-cache-obj-batch', '--def-cache-dir',
                        cache, manifest],
                       capture_output=True, text=True)
    wall = time.time() - t0
    if r.returncode != 0:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit(f'batch failed rc={r.returncode}')
    return wall

def hashes(outdir, rows):
    out = {}
    for uid, _ in rows:
        with open(os.path.join(outdir, uid + '.o'), 'rb') as fh:
            out[uid] = hashlib.sha256(fh.read()).hexdigest()
    return out

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--sa', default='./_build/default/bin/main.exe')
    ap.add_argument('--modules', type=int, default=100)
    ap.add_argument('--ks', default='1,10,50,100')
    ap.add_argument('--work', default='/tmp/defcache-gradient')
    a = ap.parse_args()
    if os.path.exists(a.work):
        shutil.rmtree(a.work)
    os.makedirs(a.work)
    cache = os.path.join(a.work, 'cache')
    outdir = os.path.join(a.work, 'out')
    rows = write_project(a.work, a.modules, 0)
    print(f'seed {run_batch(a.sa, cache, rows, outdir):.2f}s')
    print(f'hot  {run_batch(a.sa, cache, rows, outdir):.2f}s')
    ok = True
    for k in [int(x) for x in a.ks.split(',')]:
        rows = write_project(a.work, a.modules, k)
        wall = run_batch(a.sa, cache, rows, outdir)
        got = hashes(outdir, rows)
        fresh_cache = os.path.join(a.work, f'fresh-cache-{k}')
        fresh_out = os.path.join(a.work, f'fresh-out-{k}')
        run_batch(a.sa, fresh_cache, rows, fresh_out)
        want = hashes(fresh_out, rows)
        same = sum(1 for u in got if got[u] == want[u])
        print(f'k={k} {wall:.2f}s byte-identical {same}/{a.modules}')
        ok = ok and same == a.modules
        rows = write_project(a.work, a.modules, 0)
        run_batch(a.sa, cache, rows, outdir)
    sys.exit(0 if ok else 1)

if __name__ == '__main__':
    main()
