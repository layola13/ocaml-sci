#!/usr/bin/env python3
"""Machine audit: every top-level let in c_float.ml/rattle_float.ml
and the main.ml float/cache/batch entry points has a counterpart
in parts/22 + glue 19. Name presence only; behavior is gate.py."""
import pathlib, re, sys
B = pathlib.Path(__file__).parent
WT = B / "../../sart-wt"
ours = (B / "src/parts/22_float_cache_fork.rtfrag").read_text() \
    + (B / "src/parts/19_glue_cli.rtfrag").read_text()
mapping = {
    # c_float.ml
    "platform": "c_platform", "supported_platform": "supported_platform",
    "kernel_source": "C_KERNEL_SOURCE", "cc_flags": "-fno-stack-protector",
    "run": "run_argv", "write_file": "write_bytes", "build": "c_float_build",
    # rattle_float.ml
    "get_u16": "get_u16", "get_u32": "get_u32", "get_u64": "get_u64",
    "set_u16": "set_u16", "set_u32": "set_u32", "set_u64": "set_u64",
    "compact_elf": "compact_elf", "plug_source": "RATTLE_PLUG_SOURCE",
    "shim_source": "RATTLE_SHIM_SOURCE", "read_file": "read_artifact_opt",
    # main.ml
    "sort_largest_first": "sort_largest_first",
    "default_jobs": "default_jobs", "batch_jobs": "batch_jobs",
    "assemble_fallback": "assemble_fallback",
    "build_fingerprint": "build_fingerprint",
    "cache_key": "cache_key", "rattle_float_mode": "float_mode",
    "do_build_asm_rattle_float": "do_build_asm_float",
    "c_float_mode": "float_mode", "do_build_asm_c_float": "do_build_asm_float",
    "do_build_asm": "do_build_asm", "read_artifact_opt": "read_artifact_opt",
}
missing = []
for src in ["lib/c_float.ml", "lib/rattle_float.ml"]:
    text = (WT / src).read_text()
    for name in re.findall(r"(?m)^let ([a-z_0-9]+)", text):
        target = mapping.get(name)
        ok = target is not None and target in ours
        print(f"{src} let {name} -> {target} {'OK' if ok else 'MISSING'}")
        if not ok:
            missing.append(f"{src}:{name}")
for name in ["sort_largest_first", "default_jobs", "batch_jobs",
             "assemble_fallback", "build_fingerprint", "cache_key",
             "rattle_float_mode", "do_build_asm_rattle_float",
             "c_float_mode", "do_build_asm_c_float", "do_build_asm",
             "read_artifact_opt"]:
    target = mapping[name]
    ok = target in ours
    print(f"bin/main.ml let {name} -> {target} {'OK' if ok else 'MISSING'}")
    if not ok:
        missing.append(f"main.ml:{name}")
# inner batch pieces
for token in ["build_one_batch", "build_one_lazy", "build_window",
              "snapshot_bytes", "record_outcome", "env_keys",
              "cache_finish", "md5_hex", "cold_cache",
              "SA_BATCH_SNAPSHOT_MB", "window_cap"]:
    ok = token in ours
    print(f"batch inner {token} {'OK' if ok else 'MISSING'}")
    if not ok:
        missing.append(token)
print(f"missing={len(missing)} {missing}")
sys.exit(1 if missing else 0)
