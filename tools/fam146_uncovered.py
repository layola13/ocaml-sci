#!/usr/bin/env python3
"""Segment146 (relay 105510): fam_uncovered classification inventory.

Runs the 478 corpus (475 cases from .tmp/corpus478/corpus.json
+ examples/hello|fib|vtable) through build-c in four modes with
SA_EMIT_C_BLOCKLIST_REPORT set, sums the dual JSON over cases
with escape_rc=0 (363), and classifies every fam_uncovered_list
entry (kind|name|names|drop|root, segment146 report field) by
family: the first segment after stripping a sa_std_/sa_ prefix.
Writes the inventory markdown (family / entries / cases / names /
members with counts) and a per-case jsonl under .tmp/stream146/.

Usage: python3 tools/fam146_uncovered.py <tag> [inventory.md]
"""
import json, os, subprocess, concurrent.futures, hashlib, time, sys
from collections import Counter, defaultdict

SA = '_build/default/bin/main.exe'
WORK = '.tmp/stream146/corpus478'


def load_cases():
    corpus = json.load(open('.tmp/corpus478/corpus.json'))
    cases = [dict(name=c['name'], hash=c['hash'], text=c['text'])
             for c in corpus]
    for fn in ['hello.sa', 'fib.sa', 'vtable.sa']:
        text = open(os.path.join('examples', fn), encoding='utf-8').read()
        cases.append(dict(name='examples/' + fn,
                          hash=hashlib.md5(text.encode()).hexdigest()[:10],
                          text=text))
    return cases


def one(case):
    h = case['hash']
    d = os.path.join(WORK, h)
    os.makedirs(d, exist_ok=True)
    sa = os.path.join(d, 'prog.sa')
    open(sa, 'w', encoding='utf-8').write(case['text'])
    r = dict(name=case['name'], hash=h)
    env = dict(os.environ)
    for k in ('SA_EMIT_C_SHRINK', 'SA_EMIT_C_CONSTPOOL',
              'SA_EMIT_C_BLOCKLIST'):
        env.pop(k, None)
    rep = os.path.abspath(os.path.join(d, 'report.jsonl'))
    if os.path.exists(rep):
        os.remove(rep)
    env['SA_EMIT_C_BLOCKLIST_REPORT'] = rep
    for mode, args in [('escape', ['--shrink=0', '--constpool=0']),
                       ('default', []),
                       ('shrink_only', ['--constpool=0']),
                       ('pool_only', ['--shrink=0'])]:
        c = os.path.join(d, mode + '.c')
        p = subprocess.run([SA, 'build-c', sa, '-o', c] + args,
                           capture_output=True, text=True, env=env,
                           timeout=60)
        r[mode + '_rc'] = p.returncode
        r[mode + '_bytes'] = (os.path.getsize(c)
                              if p.returncode == 0 and os.path.exists(c)
                              else None)
        r[mode + '_md5'] = (hashlib.md5(open(c, 'rb').read()).hexdigest()
                            if p.returncode == 0 and os.path.exists(c)
                            else None)
        if p.returncode != 0:
            r[mode + '_err'] = p.stderr[-300:]
    if os.path.exists(rep):
        lines = open(rep).read().strip().split('\n')
        r['dual'] = json.loads(lines[0])
        r['dual_lines'] = len(lines)
        r['dual_consistent'] = all(json.loads(l) == r['dual']
                                   for l in lines)
    return r


def family_of(name):
    n = name
    for p in ('sa_std_', 'sa_'):
        if n.startswith(p):
            n = n[len(p):]
            break
    return n.split('_')[0] if n else name


def classify(results):
    ok = [r for r in results if r.get('escape_rc') == 0]
    fams = {}
    for r in ok:
        for entry in r['dual'].get('fam_uncovered_list', []):
            kind, name, names, drop, root = entry.split('|')
            fam = family_of(name)
            f = fams.setdefault(fam, dict(entries=0, cases=set(),
                                          members=Counter(),
                                          kinds=Counter()))
            f['entries'] += 1
            f['cases'].add(r['hash'])
            f['members'][name] += 1
            f['kinds'][kind] += 1
    return ok, fams


def main():
    tag = sys.argv[1]
    inv_path = sys.argv[2] if len(sys.argv) > 2 else None
    os.makedirs(WORK, exist_ok=True)
    cases = load_cases()
    t0 = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        results = list(ex.map(one, cases))
    print('elapsed', round(time.time() - t0, 1), 'cases', len(results))
    ok, fams = classify(results)
    print('with C', len(ok))
    for mode in ['escape', 'default', 'shrink_only', 'pool_only']:
        print(mode, 'total', sum(r[mode + '_bytes'] for r in ok))
    agg = Counter()
    for r in ok:
        for k, v in r['dual'].items():
            if isinstance(v, int):
                agg[k] += v
    for k in sorted(agg):
        print(k, agg[k])
    print('dual_consistent all',
          all(r.get('dual_consistent') for r in ok))
    total_unc = sum(f['entries'] for f in fams.values())
    print('uncovered classified', total_unc,
          'fam_uncovered', agg['fam_uncovered'])
    rows = sorted(fams.items(), key=lambda kv: -kv[1]['entries'])
    for fam, f in rows:
        print('FAM', fam, f['entries'], 'cases', len(f['cases']),
              'names', len(f['members']), dict(f['kinds']))
    with open(f'.tmp/stream146/corpus-{tag}.jsonl', 'w') as fh:
        for r in results:
            fh.write(json.dumps(r, ensure_ascii=False) + '\n')
    if inv_path:
        lines = []
        lines.append('# FAM146 uncovered 分类清单（段146，relay 105510）')
        lines.append('')
        lines.append('口径：478 语料（.tmp/corpus478/corpus.json 475 例'
                     ' + examples/hello|fib|vtable）build-c 四模式，'
                     'SA_EMIT_C_BLOCKLIST_REPORT dual JSON 首行，'
                     f"escape_rc=0 的 {len(ok)} 例求和；"
                     'fam_uncovered = fine entry 首个非空白字节落在'
                     '任一 family span 外（lib/emit_c.ml family_align，'
                     '段83）；成员逐名来自段146 新增只读报告字段 '
                     'fam_uncovered_list（kind|name|names|drop|root）。'
                     '族键 = 名去 sa_std_/sa_ 前缀后首段。'
                     '生成：python3 tools/fam146_uncovered.py '
                     f'{tag} {inv_path}。')
        lines.append('')
        lines.append(f"fam_aligned {agg['fam_aligned']}，"
                     f"fam_uncovered {agg['fam_uncovered']}，"
                     f"分类合计 {total_unc}。")
        lines.append('')
        lines.append('| 族 | 条 | 例 | 名 | 成员（名×条） |')
        lines.append('|---|---|---|---|---|')
        for fam, f in rows:
            members = '、'.join(
                f"{n}×{c}" for n, c in
                sorted(f['members'].items(), key=lambda kv: (-kv[1], kv[0])))
            lines.append(f"| {fam} | {f['entries']} | {len(f['cases'])} "
                         f"| {len(f['members'])} | {members} |")
        lines.append('')
        open(inv_path, 'w', encoding='utf-8').write('\n'.join(lines))
        print('inventory', inv_path)


if __name__ == '__main__':
    main()
