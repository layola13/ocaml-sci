#!/usr/bin/env python3
"""Bounded unchanged-bob acceptance for GHA; keep failures and optional gaps visible."""
import argparse
import json
import math
import os
from pathlib import Path
import signal
import subprocess
import sys

PIN = "689603988d84789473f795b675bbe93106859ee0"
OPTIONAL = {
    "test_cad_inspect.py": "requires the optional OCP/bob_cad integration",
    "test_fbx.py": "requires the optional FBX build, not this unchanged default build",
}


def run(command, cwd, env, timeout, stem, stdin=None):
    with subprocess.Popen(command, cwd=cwd, env=env, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, start_new_session=True) as process:
        timed_out = False
        try:
            out, err = process.communicate(stdin, timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(process.pid, signal.SIGKILL)
            out, err = process.communicate()
        stem.with_suffix(".stdout").write_text(out, encoding="utf-8")
        stem.with_suffix(".stderr").write_text(err, encoding="utf-8")
        return {"command": list(map(str, command)), "exit": process.returncode,
                "timeout": timed_out, "ok": process.returncode == 0 and not timed_out}, out


def obj_geometry(path):
    vertices, faces = [], []
    for line in path.read_text(encoding="utf-8").splitlines():
        words = line.split()
        if words and words[0] == "v":
            vertices.append(tuple(map(float, words[1:4])))
        elif words and words[0] == "f":
            ids = [int(w.split("/")[0]) for w in words[1:]]
            ids = [i - 1 if i > 0 else len(vertices) + i for i in ids]
            assert len(set(ids)) >= 3 and all(0 <= i < len(vertices) for i in ids)
            faces.append(ids)
    assert vertices and faces and all(math.isfinite(x) for v in vertices for x in v)
    area = 0.0
    for face in faces:
        a = vertices[face[0]]
        for i in range(1, len(face) - 1):
            u = [vertices[face[i]][k] - a[k] for k in range(3)]
            v = [vertices[face[i + 1]][k] - a[k] for k in range(3)]
            cross = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
            area += math.sqrt(sum(x*x for x in cross)) / 2
    assert math.isfinite(area) and area > 0
    return {"vertices": len(vertices), "faces": len(faces), "area": area}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bob-root", type=Path, required=True)
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--mode", choices=["tests", "corpus", "artifacts"], required=True)
    parser.add_argument("--shard", type=int, default=0)
    parser.add_argument("--shards", type=int, default=1)
    args = parser.parse_args()
    assert 0 <= args.shard < args.shards
    root, binary, output = args.bob_root.resolve(), args.binary.resolve(), args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    sha = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    assert sha == PIN, (sha, PIN)
    assert not subprocess.check_output(["git", "-C", str(root), "diff", "--name-only"], text=True)
    env = os.environ.copy()
    env.update(BOB=str(binary), PYTHONPATH=str(root / "bench"), FUZZ_TIMEOUT="10")
    results, skipped = {}, {}

    def record(name, result):
        results[name] = result
        print(("PASS " if result["ok"] else "FAIL ") + name, flush=True)

    if args.mode == "tests":
        for i, test in enumerate(sorted((root / "bench").glob("test_*.py"))):
            if i % args.shards != args.shard:
                continue
            if test.name in OPTIONAL:
                skipped[test.name] = OPTIONAL[test.name]
                print("SKIP " + test.name + ": " + OPTIONAL[test.name], flush=True)
                continue
            result, _ = run([sys.executable, str(test)], root, env, 180, output / test.stem)
            record(test.name, result)
    elif args.mode == "corpus":
        for path in sorted((root / "bench/tasks").glob("*.pipe")):
            result, text = run([str(binary), "eval", "--full", str(path)], root, env, 30,
                               output / ("task-" + path.stem))
            try:
                doc = json.loads(text)
                assert result["ok"] and doc["ok"] and doc["parts"]
                assert all(math.isfinite(p["volume"]) and p["faces"] > 0 for p in doc["parts"].values())
                result["json"] = doc
            except (ValueError, KeyError, TypeError, AssertionError) as error:
                result.update(ok=False, validation=repr(error))
            record("tasks/" + path.name, result)
        for path in sorted((root / "bench/cases").glob("*.pipe")):
            result, _ = run([sys.executable, str(root / "bench/fuzz.py"), "check", "--expect", "pass", str(path)],
                            root, env, 90, output / ("case-" + path.stem))
            record("cases/" + path.name, result)
        skipped["Sculta comparison / seeded fuzz"] = "external Sculta oracle not provisioned; unchanged handmade assertions run"
        skipped["optional HDR examples"] = "external environment maps not provisioned; not claimed as accepted"
    else:
        sys.path.insert(0, str(root / "bench"))
        from check_glb import check
        from test_default_look import pixels
        shapes = {"cube": "box(1)", "cylinder": "cyl(0.5,1.5)", "sphere": "sphere(1)",
                  "torus": "torus(0.7,0.2)", "boolean": "box(4,2,3)-(box(2,1,1)|move(0,0,1))",
                  "assembly": "box(1)\nother=sphere(0.4)|move(2,0,0)"}
        for name, shape in shapes.items():
            glb, obj = output / (name + ".glb"), output / (name + ".obj")
            result, text = run([str(binary), "eval", "--scene", "--json", "--out", str(glb),
                                "--out", str(obj), "-"], root, env, 20, output / name, "part=" + shape + "\n")
            try:
                doc = json.loads(text)
                assert result["ok"] and doc["ok"] and doc["parts"]
                assert all(p["faces"] > 0 and p["watertight"] for p in doc["parts"].values())
                errors, notes = check(glb)
                assert not errors, errors
                result.update(json=doc, glb_notes=notes, obj=obj_geometry(obj))
            except (OSError, ValueError, KeyError, TypeError, AssertionError) as error:
                result.update(ok=False, validation=repr(error))
            record(name + " geometry", result)
        png = output / "emissive.png"
        result, text = run([str(binary), "render", "--json", "--out", str(png), "-"], root, env, 20,
                           output / "emissive", 'part=sphere(1)|mat("neon",color=(1,0,0))\nworld(color=(0,0,0))\nrender(size=(16,12),spp=1,seed=3,threads=1,denoise=false,bloom=0)\n')
        try:
            assert result["ok"] and json.loads(text)["ok"]
            rows = pixels(png.read_bytes())
            assert len(rows) == 12 and all(len(row) == 16 for row in rows)
            red = sum(r > 40 and r > 4*max(g, b) for row in rows for r, g, b in row)
            assert red > 0
            result["red_pixels"] = red
        except (OSError, ValueError, KeyError, TypeError, AssertionError) as error:
            result.update(ok=False, validation=repr(error))
        record("decoded emissive PNG (not oracle parity)", result)
    report = {"bob_sha": sha, "mode": args.mode, "shard": args.shard,
              "results": results, "skipped": skipped, "ok": bool(results) and all(r["ok"] for r in results.values())}
    (output / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
