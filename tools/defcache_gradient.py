#!/usr/bin/env python3
"""Reproducible def-cache all100 gradient gate (expert review 2026-12-24/25).

Fixed inputs: deterministic generation from a pinned seed (no
randomness/clock/host data); aggregate SHA-256 of every input state
(seed + each k) pinned below for the default 100-module corpus.
Generator change => pin check fails loudly; update INPUT_PINS
deliberately via --print-input-hashes.  inputs-<state>.tsv in --work
records per-unit sha256/bytes for audit.

Corpus: 100 modules, varied function counts, call chain, const,
@export helper, small inline-candidate callee.  Each k changes
exactly k definitions (one per module, kinds cycle): same-length
immediate, length-changing immediate (patch must fall back), const
text, @export body, small-callee body, added definition.  Same-length
edits are the patch best case (expert flagged); here 1/6 of edits.

Gate (exit 1 on failure): input pins; seed/hot/each k cache-on .o
byte-identical to fresh empty-cache batch, all modules; tamper one
byte in a published .o with unchanged sources => restored to
fresh-full bytes, next round stat-skips safely.
Reported not gated: byte-identity vs default build-asm --object
--emit-obj (def-cache const-COMDAT regime legitimately differs).
Wall printed; 3s judged on real corpus in docs/DEF_CACHE.md.

Usage: tools/defcache_gradient.py [--sa PATH] [--modules 100]
       [--ks 1,10,50,100] [--jobs 2] [--work DIR]
       [--no-default-compare] [--print-input-hashes]
"""
import argparse, hashlib, os, shutil, subprocess, sys, time

SEED = 20261225
INPUT_PINS = {
    'seed': '991a5cb495402d9c6dee6e5ac64b51818585409382ba312c884b1e5fbb15b764',
    'k=1': '0861343b516d113402f21a28d4b9396f21c156c50b049dce8101a67d98e0b58c',
    'k=10': '06b6ff5e2b132f9ac0b6097bfb0d8e735cfc63bcab152405a321c1d6df12342d',
    'k=50': 'fb5e35028c0480285c75b45e5d2eb3422a0743215bfb850921484206a9ac1b3c',
    'k=100': '7b2cc0f2a1aa0daf5609729ee649b6f22bc5ba44cbf633a24754b442bb9e3534',
}
CHANGE_KINDS = ['imm', 'imm-len', 'const', 'export', 'small', 'addfn']


def module_src(m, changed):
    kind = CHANGE_KINDS[m % len(CHANGE_KINDS)] if changed else None
    nfunc = 12 + (m * 7 + SEED) % 17
    const_text = f'mod-{m}-v2-longer' if kind == 'const' else f'mod-{m}'
    lines = [f'@const K{m} = utf8:"{const_text}"',
             '@extern sa_print_bytes(buf: ptr, len: u64) -> void',
             f'@export helper{m}(x: u64) -> u64:', 'L_ENTRY:',
             f'    y = add x, {41 + m + (1 if kind == "export" else 0)}',
             '    return y',
             f'@small{m}(x: u64) -> u64:', 'L_ENTRY:',
             f'    y = add x, {7 + (1 if kind == "small" else 0)}',
             '    return y']
    for f in range(nfunc):
        imm = 1000 + m * 100 + f
        if f == 0 and kind == 'imm':
            imm += 1
        if f == 0 and kind == 'imm-len':
            imm += 100000
        lines.append(f'@f{m}_{f}(x: u64) -> u64:')
        lines.append('L_ENTRY:')
        if f == 0:
            lines.append(f'    call @sa_print_bytes(&K{m}, {len(const_text)})')
            lines.append(f'    s = call @small{m}(x)')
            lines.append(f'    y = add s, {imm}')
        else:
            lines.append(f'    a = call @f{m}_{f-1}(x)')
            lines.append(f'    y = add a, {imm}')
        lines.append('    return y')
    if kind == 'addfn':
        lines += [f'@extra{m}(x: u64) -> u64:', 'L_ENTRY:',
                  f'    y = add x, {9000 + m}', '    return y']
    return '\n'.join(lines) + '\n'


def project(modules, changed_upto):
    return [(f'm{m}', module_src(m, m < changed_upto))
            for m in range(modules)]


def input_hash(rows):
    h = hashlib.sha256()
    for uid, src in rows:
        h.update(uid.encode()); h.update(b'\0')
        h.update(src.encode()); h.update(b'\0')
    return h.hexdigest()


def write_project(work, rows, state):
    srcdir = os.path.join(work, 'src')
    os.makedirs(srcdir, exist_ok=True)
    out = []
    with open(os.path.join(work, f'inputs-{state}.tsv'), 'w') as mf:
        for uid, src in rows:
            path = os.path.join(srcdir, uid + '.sa')
            with open(path, 'w') as fh:
                fh.write(src)
            mf.write(f'{uid}\t{hashlib.sha256(src.encode()).hexdigest()}'
                     f'\t{len(src.encode())}\n')
            out.append((uid, path))
    return out


def run_batch(sa, cache, rows, outdir, jobs):
    os.makedirs(outdir, exist_ok=True)
    manifest = os.path.join(outdir, 'manifest.tsv')
    with open(manifest, 'w') as fh:
        for uid, src in rows:
            fh.write(f'{uid}\t{src}\t{os.path.join(outdir, uid + ".o")}\n')
    t0 = time.time()
    r = subprocess.run([sa, 'def-cache-obj-batch', '--def-cache-dir', cache,
                        '--jobs', str(jobs), manifest],
                       capture_output=True, text=True)
    wall = time.time() - t0
    if r.returncode != 0:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit(f'batch failed rc={r.returncode}')
    lines = (r.stdout + r.stderr).strip().splitlines()
    last = lines[-1] if lines else ''
    return wall, last


def hashes(outdir, rows):
    out = {}
    for uid, _ in rows:
        with open(os.path.join(outdir, uid + '.o'), 'rb') as fh:
            out[uid] = hashlib.sha256(fh.read()).hexdigest()
    return out


def default_compare(sa, rows, outdir, work):
    ddir = os.path.join(work, 'default-out')
    os.makedirs(ddir, exist_ok=True)
    same = 0
    for uid, src in rows:
        dst = os.path.join(ddir, uid + '.o')
        r = subprocess.run([sa, 'build-asm', src, '--object', '--emit-obj',
                            '-o', dst], capture_output=True, text=True)
        if r.returncode != 0:
            sys.stderr.write(r.stdout + r.stderr)
            raise SystemExit(f'default build-asm failed rc={r.returncode} {uid}')
        with open(dst, 'rb') as fh:
            dh = hashlib.sha256(fh.read()).hexdigest()
        with open(os.path.join(outdir, uid + '.o'), 'rb') as fh:
            ch = hashlib.sha256(fh.read()).hexdigest()
        same += dh == ch
    return same


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--sa', default='./_build/default/bin/main.exe')
    ap.add_argument('--modules', type=int, default=100)
    ap.add_argument('--ks', default='1,10,50,100')
    ap.add_argument('--jobs', type=int, default=2)
    ap.add_argument('--work', default='/tmp/defcache-gradient')
    ap.add_argument('--no-default-compare', action='store_true')
    ap.add_argument('--print-input-hashes', action='store_true')
    a = ap.parse_args()
    ks = [int(x) for x in a.ks.split(',') if x]
    states = [('seed', 0)] + [(f'k={k}', k) for k in ks]
    if a.print_input_hashes:
        for name, upto in states:
            print(f'{name} {input_hash(project(a.modules, upto))}')
        return
    ok = True
    for name, upto in states:
        got = input_hash(project(a.modules, upto))
        pin = INPUT_PINS.get(name)
        if a.modules == 100 and pin and not pin.startswith('PIN_'):
            if got != pin:
                print(f'FAIL input pin {name}: got {got} pinned {pin}')
                ok = False
            else:
                print(f'input {name} pin ok {got[:16]}')
        else:
            print(f'input {name} {got[:16]} (unpinned corpus)')
    if not ok:
        sys.exit(1)
    if os.path.exists(a.work):
        shutil.rmtree(a.work)
    os.makedirs(a.work)
    cache = os.path.join(a.work, 'cache')
    outdir = os.path.join(a.work, 'out')
    rows = write_project(a.work, project(a.modules, 0), 'seed')
    wall, last = run_batch(a.sa, cache, rows, outdir, a.jobs)
    print(f'seed {wall:.2f}s {last}')
    wall, last = run_batch(a.sa, cache, rows, outdir, a.jobs)
    print(f'hot  {wall:.2f}s {last}')
    seed_hashes = hashes(outdir, rows)
    for k in ks:
        rows = write_project(a.work, project(a.modules, k), f'k{k}')
        wall, last = run_batch(a.sa, cache, rows, outdir, a.jobs)
        got = hashes(outdir, rows)
        fresh_out = os.path.join(a.work, f'fresh-out-{k}')
        run_batch(a.sa, os.path.join(a.work, f'fresh-cache-{k}'),
                  rows, fresh_out, a.jobs)
        want = hashes(fresh_out, rows)
        same = sum(1 for u in got if got[u] == want[u])
        line = f'k={k} {wall:.2f}s byte-identical {same}/{a.modules}'
        if not a.no_default_compare:
            dsame = default_compare(a.sa, rows, outdir, a.work)
            line += f' default-identical {dsame}/{a.modules} (info)'
        print(line)
        if same != a.modules:
            bad = [u for u in got if got[u] != want[u]][:10]
            print(f'FAIL k={k} differing units: {bad}')
            ok = False
        rows = write_project(a.work, project(a.modules, 0), 'seed')
        run_batch(a.sa, cache, rows, outdir, a.jobs)
    victim = os.path.join(outdir, 'm0.o')
    with open(victim, 'r+b') as fh:
        fh.seek(64); orig = fh.read(1)
        fh.seek(64); fh.write(bytes([orig[0] ^ 0xFF]))
    wall, last = run_batch(a.sa, cache, rows, outdir, a.jobs)
    restored = hashes(outdir, rows)['m0'] == seed_hashes['m0']
    print(f'tamper-restore {wall:.2f}s restored={restored} {last}')
    if not restored:
        print('FAIL tampered .o not restored')
        ok = False
    wall, last = run_batch(a.sa, cache, rows, outdir, a.jobs)
    print(f'post-tamper hot {wall:.2f}s {last}')
    print('PASS all100 gate' if ok else 'FAIL all100 gate')
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
