#!/usr/bin/env python3
"""sart round17 line1: graft round16 line5 (SLA float fmt,
frag 52/54/55/64/66 + float_fmt sample + deep.py) and line6
(rodata intern_patch + build.py hook) onto round16 line1
full-assembly base work/. Assertions on every anchor; other
lines untouched. rattle std only via precompiled .rti roots
already in base build.py (assert kept)."""
import pathlib
import shutil

HERE = pathlib.Path(__file__).parent
ROOT = HERE.parent
BASE = ROOT / "sart-round16-line1/work"
L5 = ROOT / "sart-round16-line5"
L6 = ROOT / "sart-round16-line6/work"
WORK = HERE / "work"
FRAGS = ["52_sla_lower.rtfrag", "54_sla_stmt.rtfrag",
         "55_sla_prog.rtfrag", "64_sla_debug.rtfrag",
         "66_sla_dbg_sa.rtfrag"]


def main():
    assert not WORK.exists(), "work/ exists; remove to rerun"
    shutil.copytree(BASE, WORK, ignore=shutil.ignore_patterns(
        "__pycache__", "logs", "diff", "tmp"))
    (WORK / "logs").mkdir()
    # keep base bin for A/B, drop slim post-process copy
    (WORK / "bin/sa").rename(WORK / "bin/sa.base16")
    slim = WORK / "bin/sa.slim"
    if slim.exists():
        slim.unlink()

    # line5: exactly the 5 frags differ from base src_sla
    for src in sorted((L5 / "src").glob("*.rtfrag")):
        dst = WORK / "src_sla" / src.name
        assert dst.exists(), src.name
        if src.name in FRAGS:
            assert src.read_bytes() != dst.read_bytes(), src.name
            shutil.copy2(src, dst)
        else:
            assert src.read_bytes() == dst.read_bytes(), src.name
    shutil.copy2(L5 / "samples/float_fmt.sla",
                 WORK / "samples_sla/float_fmt.sla")
    # deep differential, oracle path depth adjusted to work/
    deep = (L5 / "deep.py").read_text()
    old = 'ORACLE = B.parent / "sart-round8-20261231'
    assert deep.count(old) == 1
    deep = deep.replace(old, 'ORACLE = B.parent.parent / '
                             '"sart-round8-20261231')
    (WORK / "deep_sla.py").write_text(deep)

    # line6: intern patch + build hook (outermost wrap)
    shutil.copy2(L6 / "intern_patch.py", WORK / "intern_patch.py")
    build = (WORK / "build.py").read_text()
    assert "__INTERN_" not in build
    for anchor, repl in [
        ("import bugfix_patch\n",
         "import bugfix_patch\nimport intern_patch\n"),
        ("    app = sla_patch.apply_sla(unicode_patch."
         "apply_unicode(\n",
         "    # round16 line6: rodata intern outermost (after\n"
         "    # every other patch, so literals they introduce\n"
         "    # also intern)\n"
         "    app = intern_patch.apply_intern(sla_patch."
         "apply_sla(\n        unicode_patch.apply_unicode(\n"),
        ('                    perf_patch.apply_perf('
         '"\\n".join(parts)))))))))))))\n',
         '                    perf_patch.apply_perf('
         '"\\n".join(parts))))))))))))))\n'),
        ("        (BUILD / _n).write_text(_t)\n",
         "        (BUILD / _n).write_text("
         "intern_patch.apply_intern(_t, _n))\n"),
    ]:
        assert build.count(anchor) == 1, anchor
        build = build.replace(anchor, repl)
    # .rti-root-only guard from base must survive
    assert 'assert "rattle-std" not in' in build
    assert "STD_SRC" not in build
    (WORK / "build.py").write_text(build)

    for p in [WORK / "build.py", WORK / "intern_patch.py",
              WORK / "deep_sla.py"] + \
            [WORK / "src_sla" / f for f in FRAGS]:
        n = len(p.read_text().splitlines())
        assert n <= 1000, (p, n)
        print(f"{p.relative_to(HERE)}: {n} lines")
    print("setup ok")


if __name__ == "__main__":
    main()
