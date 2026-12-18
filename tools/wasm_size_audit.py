#!/usr/bin/env python3
"""WASM size-composition audit (unit 20a, extended 26a/28a).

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
import re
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


def read_name(data, i):
    ln, i = uleb(data, i)
    return data[i:i + ln].decode("utf-8", "replace"), i + ln


CALLBACK_IMPORTS = {"pthread_spawn", "sa_task_spawn",
                    "sa_task_spawn_supervised", "sa_coop_run_main",
                    "sa_sync_once_do", "sa_http_server_serve_threaded"}


def decode_body(data, i, end, info, finfo=None):
    """Walk one function body (after locals) counting opcodes.
    Covers the emitter's opcode subset; unknown opcodes stop the
    walk and count as decode_fail. finfo, when given, collects
    per-function local reference sets (unit 28a)."""
    ops = info["opcodes"]
    prev = []  # last (op, operand) pairs, newest last
    entry_phase = [True]  # unit 37a: before first loop/br_table
    depth = 0
    dead_depth = None  # unit 31a: bytes after unconditional terminator
    while i < end:
        instr_start = i
        op = data[i]
        i += 1

        ops[op] = ops.get(op, 0) + 1
        operand = None
        if op in (0x02, 0x03, 0x04):  # block/loop/if + blocktype
            _bt, i = sleb(data, i)
            if _bt != -64:
                info["construct_result"] += 1
                if op == 0x04:
                    info["if_result"] += 1
        elif op in (0x0c, 0x0d, 0x10, 0x20, 0x21, 0x22, 0x23, 0x24,
                    0x25, 0x26):
            if op in (0x20, 0x21, 0x22):
                info["local_ops"] += 1
            operand, i = uleb(data, i)
            if op in (0x23, 0x24):
                gk = "global_get" if op == 0x23 else "global_set"
                info[gk] = info.get(gk, 0) + 1
                info[gk + str(operand)] = info.get(gk + str(operand), 0) + 1
            if op in (0x20, 0x21, 0x22):
                if operand >= 128:
                    info["local_ops_wide"] += 1
                if finfo is not None:
                    finfo[{0x20: "gets", 0x21: "sets",
                           0x22: "tees"}[op]].add(operand)
                    if op == 0x21:
                        sc = finfo["set_counts"]
                        sc[operand] = sc.get(operand, 0) + 1
                    finfo["set_ops" if op == 0x21 else "get_ops"] += \
                        1 if op != 0x22 else 0
        elif op == 0x0e:  # br_table
            cnt, i = uleb(data, i)
            for _ in range(cnt + 1):
                _, i = uleb(data, i)
        elif op == 0x11:  # call_indirect type + table
            info["call_indirect"] += 1
            _, i = uleb(data, i)
            _, i = uleb(data, i)
        elif 0x28 <= op <= 0x3e:  # load/store memarg
            _al, i = uleb(data, i)
            _off, i = uleb(data, i)
            if _off:
                info["mem_off_nz"] += 1
            if _al >= 128:
                info["mem_align_wide"] += 1
        elif op in (0x3f, 0x40):  # memory.size/grow + 0x00
            i += 1
        elif op == 0x41:
            _st = i
            operand, i = sleb(data, i)
            info["i32const_n"] += 1
            info["i32const_bytes"] += 1 + (i - _st)
        elif op == 0x42:
            start = i
            operand, i = sleb(data, i)
            info["i64const_bytes"] += 1 + (i - start)
            info["i64const_n"] += 1
            cv = info["const_vals"]
            cv[operand] = cv.get(operand, 0) + 1
            if i - start >= 4:
                info["i64const_big"] += 1
                info["i64const_big_bytes"] += 1 + (i - start)
        elif op == 0x43:
            info["f32const_n"] += 1
            if data[i:i+4] == b"\x00\x00\x00\x00":
                info["f32const_zero"] += 1
            i += 4
        elif op == 0x44:
            info["f64const_n"] += 1
            if data[i:i+8] == b"\x00" * 8:
                info["f64const_zero"] += 1
            i += 8
        elif op == 0xd0:  # ref.null heaptype
            _, i = sleb(data, i)
        elif op == 0xd2:  # ref.func
            _, i = uleb(data, i)
        elif op == 0xfc:
            sub, i = uleb(data, i)
            if sub == 8:  # memory.init dataidx + memidx
                _, i = uleb(data, i)
                _, i = uleb(data, i)
            elif sub == 9:  # data.drop
                _, i = uleb(data, i)
            elif sub in (10, 11, 12, 14, 15, 16, 17):
                _, i = uleb(data, i)
                _, i = uleb(data, i)
            elif sub == 13:  # elem.drop
                _, i = uleb(data, i)
            # sub 0..7 trunc_sat: no operand
        elif op in (0x00, 0x01, 0x05, 0x0b, 0x0f, 0x1a, 0x1b) or \
                0x45 <= op <= 0xc4:
            pass  # no operand
        else:
            info["decode_fail"] += 1
            return
        if dead_depth is not None:
            if op in (0x02, 0x03, 0x04):
                depth += 1
                info["dead_bytes"] += i - instr_start
                info["dead_instrs"] += 1
            elif op == 0x0b and depth == dead_depth:
                dead_depth = None
                depth -= 1
            elif op == 0x05 and depth == dead_depth:
                dead_depth = None
            else:
                if op == 0x0b:
                    depth -= 1
                info["dead_bytes"] += i - instr_start
                info["dead_instrs"] += 1
        elif op in (0x02, 0x03, 0x04):
            depth += 1
        elif op == 0x0b:
            depth -= 1
        elif op in (0x00, 0x0c, 0x0e, 0x0f):
            dead_depth = depth
        # peephole pattern census (adjacent instructions only)
        if prev:
            pop, pval = prev[-1]
            if pop == 0x21 and op == 0x20 and pval == operand:
                info["pat_set_get"] += 1  # -> local.tee saves 2B
            if pop == 0x20 and op == 0x21 and pval == operand:
                info["pat_get_set_same"] += 1
            if pop == 0xa7 and 0x28 <= op <= 0x3e:
                info["pat_wrap_mem"] += 1
            if pop == 0x42 and pval == 0 and op == 0x51:
                info["pat_const0_eq"] += 1  # -> i64.eqz saves 2B
            # unit 28a patterns
            if pop == 0x42 and pval == 0 and op == 0x21:
                info["pat_const0_set"] += 1  # wasm locals zero-init
            if pop == 0x42 and op == 0x7c:
                info["pat_const_add"] += 1
            if pop == 0x20 and op == 0x50:
                info["pat_get_eqz"] += 1
            if pop == 0x50 and op in (0x04, 0x0d):
                info["pat_eqz_branch"] += 1
                info["pat_eqz_if" if op == 0x04 else "pat_eqz_brif"] += 1
            if 0x46 <= pop <= 0x5a and op == 0xad:
                info["pat_cmp_extend"] += 1  # bool materialize
            if pop == 0xad and op in (0x21, 0x22):
                info["pat_extend_set"] += 1
            if pop == 0x20 and op == 0x20 and pval == operand:
                info["pat_get_get_same"] += 1
            if pop == 0x42 and op == 0x21:
                info["pat_const_set"] += 1
            if pop == 0x50 and op == 0x45:
                info["pat_eqz_eqz"] += 1
            if pop == 0xad and op == 0x50:
                info["pat_extend_eqz"] += 1  # -> i32.eqz saves 1B
            if pop == 0x50 and op == 0xad:
                info["pat_eqz_extend"] += 1
            # unit 31a patterns
            if op == 0x1a and pop in (0x41, 0x42, 0x20, 0x23):
                info["pat_pure_drop"] += 1  # const/get;drop deletable
            if pop == 0x42 and pval == 0 and op in (0x7c, 0x7d, 0x84, 0x85):
                info["pat_identity"] += 1  # x+0 x-0 x|0 x^0
            if pop == 0x42 and pval == 1 and op == 0x7e:
                info["pat_identity"] += 1  # x*1
            if pop == 0x42 and pval == -1 and op == 0x83:
                info["pat_identity"] += 1  # x&-1
            if pop == 0x42 and pval == 0 and op in (0x86, 0x87, 0x88):
                info["pat_identity"] += 1  # shift by 0
            if pop == 0x42 and op == 0x42:
                info["pat_const_const"] += 1
            if pop == 0x20 and op == 0x20:
                info["pat_get_get"] += 1
            if pop in (0x20, 0x22) and op == 0x10:
                info["pat_get_call"] += 1
            # unit 37a patterns
            if pop == 0x42 and pval == 0 and op == 0x21 and entry_phase[0]:
                info["pat_const0_set_entry"] += 1
            if pop == 0x45 and op == 0xad:
                info["pat_eqz32_extend"] += 1
            if pop == 0xad and op == 0x0d:
                info["pat_extend_brif"] += 1
            if pop == 0x10 and op == 0x1a:
                info["pat_call_drop"] += 1
            if pop == 0x20 and op == 0x21 and pval != operand:
                info["pat_get_set_diff"] += 1
            if pop == 0x42 and op == 0x7c:
                cv2 = info["const_add_vals"]
                cv2[pval] = cv2.get(pval, 0) + 1
            if op == 0x0f and pop in (0x20, 0x42):
                info["pat_val_return"] += 1
        if len(prev) >= 2:
            (o1, _v1), (o2, _v2) = prev[-2], prev[-1]
            if o1 == 0x50 and o2 == 0x45 and op == 0xad:
                info["pat_eqz_eqz_extend"] += 1
            if o1 == 0x50 and o2 == 0x45 and op in (0x21, 0x22):
                info["pat_eqz_eqz_set"] += 1
            if o1 == 0x20 and o2 == 0x50 and op in (0x0d, 0x04):
                info["pat_get_eqz_branch"] += 1
            if o1 == 0x50 and o2 == 0x45:
                nk = info["eqz_eqz_next"]
                nk[op] = nk.get(op, 0) + 1
            if 0x46 <= o1 <= 0x5a and o2 == 0xad and op in (0x21, 0x22):
                info["pat_cmp_extend_set"] += 1
        if len(prev) >= 3:
            (o1, v1), (o2, _v2), (o3, _v3) = prev[-3], prev[-2], prev[-1]
            if o1 == 0x20 and o2 == 0x42 and o3 == 0x7c and op == 0x21 \
                    and v1 == operand:
                info["pat_inc_self"] += 1  # x = x + const
        if len(prev) >= 3 and 0x28 <= op <= 0x3e:
            (o1, _), (o2, v2), (o3, _) = prev[-3], prev[-2], prev[-1]
            if o1 == 0x42 and o2 == 0x7c and o3 == 0xa7:
                info["pat_addconst_wrap_mem"] += 1
        if finfo is not None:
            finfo.setdefault("instrs", []).append(
                (op, operand, i - instr_start))
        if op in (0x03, 0x0e):
            entry_phase[0] = False
        prev.append((op, operand))
        if len(prev) > 4:
            prev.pop(0)


def parse(data):
    assert data[:4] == b"\x00asm"
    i = 8
    secs = {}
    info = {"total": len(data), "gzip": len(gzip.compress(data, 9)),
            "locals_decl": 0, "locals_grouped": 0, "n_locals": 0,
            "data_segs": 0, "data_payload": 0, "data_overhead": 0,
            "data_merge_saving": 0, "stubs": 0, "funcs": 0,
            "types": 0, "imports": 0, "exports": 0, "elem_entries": 0,
            "code_bodies": 0, "import_names": [], "export_names": [],
            "export_bytes": {}, "globals": 0, "type_entries": [],
            "func_types": [], "elem_list": [], "stub_idx": [],
            "opcodes": {}, "call_indirect": 0, "i64const_bytes": 0,
            "i64const_n": 0, "local_ops": 0, "decode_fail": 0,
            "pat_set_get": 0, "pat_wrap_mem": 0, "pat_const0_eq": 0,
            "pat_addconst_wrap_mem": 0, "pat_get_set_same": 0,
            "pat_const0_set": 0, "pat_const_add": 0, "pat_get_eqz": 0,
            "pat_eqz_branch": 0, "pat_cmp_extend": 0,
            "pat_extend_set": 0, "pat_get_get_same": 0,
            "pat_const_set": 0, "pat_inc_self": 0,
            "pat_eqz_eqz": 0, "pat_extend_eqz": 0,
            "pat_eqz_extend": 0,
            "local_ops_wide": 0, "const_vals": {},
            "i64const_big": 0, "i64const_big_bytes": 0,
            "unused_locals": 0, "setonly_locals": 0,
            "dead_bytes": 0, "dead_instrs": 0, "pat_pure_drop": 0,
            "pat_identity": 0, "pat_const_const": 0,
            "pat_get_get": 0, "pat_get_call": 0,
            "body_hashes": [], "data_payloads": [],
            "setonly_sets": 0, "body_sizes": [],
            "f32const_n": 0, "f32const_zero": 0,
            "f64const_n": 0, "f64const_zero": 0,
            "i32const_n": 0, "i32const_bytes": 0,
            "pat_ext_wrap": 0, "pat_wrap_ext": 0,
            "pat_const_const_binop": 0, "pat_const_unary": 0,
            "pat_br0_end": 0, "pat_brif0_end": 0,
            "pat_else_end": 0, "pat_return_end": 0,
            "pat_empty_block": 0, "pat_empty_if": 0,
            "pat_const0_set_entry": 0, "pat_eqz32_extend": 0,
            "pat_extend_brif": 0, "pat_call_drop": 0,
            "pat_get_set_diff": 0, "pat_val_return": 0,
            "pat_eqz_eqz_extend": 0, "pat_eqz_eqz_set": 0,
            "pat_get_eqz_branch": 0, "pat_cmp_extend_set": 0,
            "construct_result": 0, "if_result": 0,
            "mem_off_nz": 0, "mem_align_wide": 0,
            "const_add_vals": {}, "locals_runs": 0,
            "magic_bodies": [], "fresh_sites": 0,
            "pat_eqz_if": 0, "pat_eqz_brif": 0, "eqz_eqz_next": {},
            "data_gaps": [], "if_else_assign": 0,
            "const0_set_reg": 0, "const0_set_scratch": 0,
            "eqz_if_else": 0, "const0_set_elig": 0,
            "const0_tee_elig": 0}
    while i < len(data):
        sid = data[i]
        i += 1
        size, i = uleb(data, i)
        start = i
        secs[SEC_NAMES.get(sid, str(sid))] = size + (i - start) + 1
        end = i + size
        if sid == 1:
            cnt, j = uleb(data, i)
            info["types"] = cnt
            for _ in range(cnt):
                start = j
                assert data[j] == 0x60
                j += 1
                np_, j = uleb(data, j)
                params = tuple(data[j:j + np_]); j += np_
                nr, j = uleb(data, j)
                results = tuple(data[j:j + nr]); j += nr
                info["type_entries"].append((params, results, j - start))
        elif sid == 2:
            cnt, j = uleb(data, i)
            info["imports"] = cnt
            for _ in range(cnt):
                _mod, j = read_name(data, j)
                nm, j = read_name(data, j)
                info["import_names"].append(nm)
                kind = data[j]; j += 1
                if kind == 0:
                    ty, j = uleb(data, j)
                    info["func_types"].append(ty)
                elif kind == 1:  # table: elemtype + limits
                    j += 1
                    flags, j = uleb(data, j)
                    _, j = uleb(data, j)
                    if flags:
                        _, j = uleb(data, j)
                elif kind == 2:  # memory limits
                    flags, j = uleb(data, j)
                    _, j = uleb(data, j)
                    if flags:
                        _, j = uleb(data, j)
                elif kind == 3:  # global type
                    j += 2
        elif sid == 3:
            cnt, j = uleb(data, i)
            for _ in range(cnt):
                ty, j = uleb(data, j)
                info["func_types"].append(ty)
        elif sid == 6:
            info["globals"], _ = uleb(data, i)
        elif sid == 7:
            cnt, j = uleb(data, i)
            info["exports"] = cnt
            for _ in range(cnt):
                start = j
                nm, j = read_name(data, j)
                j += 1  # kind
                _, j = uleb(data, j)
                info["export_names"].append(nm)
                info["export_bytes"][nm] = \
                    info["export_bytes"].get(nm, 0) + (j - start)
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
                        v, j = uleb(data, j)
                        info["elem_list"].append(v)
                else:
                    raise ValueError(f"element flag {flag}")
        elif sid == 10:
            nfunc, j = uleb(data, i)
            info["funcs"] = nfunc
            for fi in range(nfunc):
                body_size, j = uleb(data, j)
                body_start = j
                if body_size == 3:  # unreachable stub: 0 locals, unreachable, end
                    info["stubs"] += 1
                    info["stub_idx"].append(fi)
                nruns, k = uleb(data, j)
                info["locals_runs"] += nruns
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
                info["body_hashes"].append(
                    data[body_start:body_start + body_size])
                info["body_sizes"].append(body_size)
                finfo = {"gets": set(), "sets": set(), "tees": set(),
                         "set_ops": 0, "get_ops": 0, "set_counts": {}}
                decode_body(data, k, body_start + body_size, info, finfo)
                ins = finfo.get("instrs", [])
                for x in range(len(ins)):
                    o, v, _sz = ins[x]
                    n1 = ins[x+1] if x+1 < len(ins) else (None, None, 0)
                    n2 = ins[x+2] if x+2 < len(ins) else (None, None, 0)
                    if o in (0xac, 0xad) and n1[0] == 0xa7:
                        info["pat_ext_wrap"] += 1
                    if o == 0xa7 and n1[0] in (0xac, 0xad):
                        info["pat_wrap_ext"] += 1
                    if o in (0x41, 0x42) and n1[0] == o and \
                            n2[0] is not None and \
                            (0x45 <= n2[0] <= 0xc4):
                        info["pat_const_const_binop"] += 1
                    if o in (0x41, 0x42) and n1[0] in \
                            (0x45, 0x50, 0x67, 0x68, 0x69, 0x79, 0x7a, 0x7b):
                        info["pat_const_unary"] += 1
                    if o == 0x0c and v == 0 and n1[0] == 0x0b:
                        info["pat_br0_end"] += 1
                    if o == 0x0d and v == 0 and n1[0] == 0x0b:
                        info["pat_brif0_end"] += 1
                    if o == 0x05 and n1[0] == 0x0b:
                        info["pat_else_end"] += 1
                    if o == 0x0f and n1[0] == 0x0b and x == len(ins) - 2:
                        info["pat_return_end"] += 1
                    if o in (0x02, 0x03) and n1[0] == 0x0b:
                        info["pat_empty_block"] += 1
                    if o == 0x04 and n1[0] == 0x0b:
                        info["pat_empty_if"] += 1
                # unit 37a: if/else both assign same local from
                # const/get (select candidate); const0-set zone
                for x in range(len(ins) - 6):
                    w = ins[x:x+7]
                    if (w[0][0] == 0x04 and w[1][0] in (0x20, 0x42)
                            and w[2][0] == 0x21 and w[3][0] == 0x05
                            and w[4][0] in (0x20, 0x42)
                            and w[5][0] == 0x21 and w[6][0] == 0x0b
                            and w[2][1] == w[5][1]):
                        info["if_else_assign"] += 1
                ty_idx0 = info["func_types"][info["imports"] + fi] \
                    if info["imports"] + fi < len(info["func_types"]) else None
                n_params = len(info["type_entries"][ty_idx0][0]) \
                    if ty_idx0 is not None and ty_idx0 < len(info["type_entries"]) else 0
                # unit 37a: eqz;if with else (swap saves eqz);
                # const0 set/tee peephole-eligible: local not a
                # param, no prior reference in body, not inside a
                # loop construct
                seen_ref = set()
                loop_depth = 0
                construct_stack = []
                for x, (o, v, _sz) in enumerate(ins):
                    if o == 0x50 and x + 1 < len(ins) and ins[x+1][0] == 0x04:
                        d = 0
                        for y in range(x + 1, len(ins)):
                            oy = ins[y][0]
                            if oy in (0x02, 0x03, 0x04):
                                d += 1
                            elif oy == 0x0b:
                                d -= 1
                                if d == 0:
                                    break
                            elif oy == 0x05 and d == 1:
                                info["eqz_if_else"] += 1
                                break
                    if o == 0x42 and v == 0 and x + 1 < len(ins) \
                            and ins[x+1][0] in (0x21, 0x22):
                        tgt = ins[x+1][1]
                        if (tgt is not None and tgt >= n_params
                                and tgt not in seen_ref
                                and loop_depth == 0):
                            info["const0_set_elig" if ins[x+1][0] == 0x21
                                 else "const0_tee_elig"] += 1
                    if o in (0x20, 0x21, 0x22) and v is not None:
                        seen_ref.add(v)
                    if o in (0x02, 0x03, 0x04):
                        construct_stack.append(o)
                        if o == 0x03:
                            loop_depth += 1
                    elif o == 0x0b and construct_stack:
                        if construct_stack.pop() == 0x03:
                            loop_depth -= 1
                # unit 28a: declared non-param locals never referenced,
                # and set-only locals (set could become drop)
                n_params = 0
                ty_idx = info["func_types"][info["imports"] + fi] \
                    if info["imports"] + fi < len(info["func_types"]) \
                    else None
                if ty_idx is not None and ty_idx < len(info["type_entries"]):
                    n_params = len(info["type_entries"][ty_idx][0])
                n_decl = sum(c for c, _t in runs)
                for x in range(len(ins) - 1):
                    if ins[x][0] == 0x42 and ins[x][1] == 0 \
                            and ins[x+1][0] == 0x21:
                        zone = ("const0_set_scratch"
                                if ins[x+1][1] >= n_params + n_decl - 9
                                else "const0_set_reg")
                        info[zone] += 1
                referenced = finfo["gets"] | finfo["sets"] | finfo["tees"]
                for li in range(n_params, n_params + n_decl):
                    if li not in referenced:
                        info["unused_locals"] += 1
                    elif li in finfo["sets"] and li not in finfo["gets"] \
                            and li not in finfo["tees"]:
                        info["setonly_locals"] += 1
                        info["setonly_sets"] += \
                            finfo["set_counts"].get(li, 0)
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
                info["data_payloads"].append(data[j:j + ln])
                info["data_overhead"] += j - seg_start
                j += ln
            # merging adjacent segments: pay the zero gap, save the
            # following segment's overhead; merge while it wins
            segs.sort()
            for (a1, l1, _o1), (a2, _l2, _o2) in zip(segs, segs[1:]):
                info["data_gaps"].append(a2 - (a1 + l1))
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
    magic = b"\x42" + sleb_bytes(-8191)
    info["magic_sites"] = data.count(magic)
    info["magic_bodies"] = [len(b) for b in info["body_hashes"]
                            if magic in b]
    # unit 36 fresh-release inline pattern:
    # global.get 1; i64.eqz; if; local.get r; i64.const 16; sub; tee
    fresh_pat = re.compile(
        rb"\x23\x01\x50\x04\x40\x20.\x42\x10\x7d\x22", re.S)
    info["fresh_sites"] = len(fresh_pat.findall(data))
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
    # unit 26a extensions
    exp_bytes = {}
    for r in rows:
        for nm, b in r["export_bytes"].items():
            exp_bytes[nm] = exp_bytes.get(nm, 0) + b
    print("  export bytes by name: " + ", ".join(
        f"{nm}={b}" for nm, b in
        sorted(exp_bytes.items(), key=lambda kv: -kv[1])[:8]))
    agg("globals"); agg("call_indirect"); agg("local_ops")
    agg("pat_set_get"); agg("pat_wrap_mem"); agg("pat_const0_eq")
    agg("pat_addconst_wrap_mem"); agg("pat_get_set_same")
    agg("i64const_n"); agg("i64const_bytes"); agg("decode_fail")
    # unit 28a
    for key in ("pat_const0_set", "pat_const_add", "pat_get_eqz",
                "pat_eqz_branch", "pat_cmp_extend", "pat_extend_set",
                "pat_get_get_same", "pat_const_set", "pat_inc_self",
                "pat_eqz_eqz", "pat_extend_eqz", "pat_eqz_extend",
                "local_ops_wide", "i64const_big", "i64const_big_bytes",
                "unused_locals", "setonly_locals", "setonly_sets",
                "n_locals"):
        agg(key)
    stub_bytes = sum(r["stubs"] * 5 for r in rows)
    print(f"  dead stub bytes (code 4 + function 1 each) {stub_bytes} "
          f"({100*stub_bytes/tot:.2f}%)")
    cv = {}
    for r in rows:
        for v, c in r["const_vals"].items():
            cv[v] = cv.get(v, 0) + c
    print("  top i64.const values: " + ", ".join(
        f"{v}={c}" for v, c in sorted(cv.items(), key=lambda kv: -kv[1])[:12]))
    print(f"  import module-name bytes {4 * sum(r['imports'] for r in rows)}"
          f" (\"env\" per import), export name bytes "
          f"{sum(sum(r['export_bytes'].values()) for r in rows)}")
    # types: entries never referenced by import/function sections,
    # and duplicate signatures
    unused_ty = dup_ty = 0
    for r in rows:
        used = set(r["func_types"])
        unused_ty += sum(sz for idx, (_p, _r, sz)
                         in enumerate(r["type_entries"]) if idx not in used)
        seen = set()
        for p, res, sz in r["type_entries"]:
            if (p, res) in seen:
                dup_ty += sz
            seen.add((p, res))
    print(f"  type bytes unused {unused_ty} duplicate {dup_ty}")
    # table+element omission: no call_indirect and no host-callback
    # import -> table section, element section and the "table"
    # export are all dead weight
    no_table = [r for r in rows if r["call_indirect"] == 0 and
                not (set(r["import_names"]) & CALLBACK_IMPORTS)]
    saving = sum(r["secs"].get("table", 0) + r["secs"].get("element", 0)
                 + r["export_bytes"].get("table", 0) for r in no_table)
    print(f"  table omittable modules {len(no_table)}/{len(rows)} "
          f"saving {saving}B ({100*saving/tot:.2f}%)")
    # element truncation: entries past the last non-stub defined
    # function (stubs are unreachable, never call_indirect targets)
    trunc = 0
    for r in rows:
        if not r["elem_list"] or not r["stub_idx"]:
            continue
        n_imp = r["imports"]
        live = [fi for fi in range(r["funcs"])
                if fi not in set(r["stub_idx"])]
        if not live:
            continue
        last_live = n_imp + max(live)
        trunc += sum(1 for v in r["elem_list"] if v > last_live)
    print(f"  element entries past last live func {trunc}")
    ops = {}
    for r in rows:
        for op, c in r["opcodes"].items():
            ops[op] = ops.get(op, 0) + c
    print("  top opcodes: " + ", ".join(
        f"{op:02x}={c}" for op, c in
        sorted(ops.items(), key=lambda kv: -kv[1])[:30]))
    # unit 31a aggregates
    for key in ("dead_bytes", "dead_instrs", "pat_pure_drop",
                "pat_identity", "pat_const_const", "pat_get_get",
                "pat_get_call", "f32const_n", "f32const_zero",
                "f64const_n", "f64const_zero", "i32const_n",
                "i32const_bytes", "pat_ext_wrap", "pat_wrap_ext",
                "pat_const_const_binop", "pat_const_unary",
                "pat_br0_end", "pat_brif0_end", "pat_else_end",
                "pat_return_end", "pat_empty_block", "pat_empty_if"):
        agg(key)
    for key in ("pat_const0_set_entry", "pat_eqz32_extend",
                "pat_extend_brif", "pat_call_drop", "pat_get_set_diff",
                "pat_val_return", "pat_eqz_eqz_extend",
                "pat_eqz_eqz_set", "pat_get_eqz_branch",
                "pat_cmp_extend_set", "construct_result", "if_result",
                "mem_off_nz", "mem_align_wide", "locals_runs",
                "fresh_sites"):
        agg(key)
    from collections import Counter
    print("  fresh sites/module dist: " + ", ".join(
        f"{k}={v}" for k, v in sorted(
            Counter(r["fresh_sites"] for r in rows).items())))
    mb = [b for r in rows for b in r["magic_bodies"]]
    if mb:
        print(f"  magic bodies {len(mb)} size total {sum(mb)} "
              f"median {statistics.median(mb):.0f} max {max(mb)} "
              f"modules with magic body "
              f"{sum(1 for r in rows if r['magic_bodies'])}/{len(rows)}")
    print("  global ops: " + ", ".join(
        f"{k}={sum(r.get(k, 0) for r in rows)}" for k in
        ("global_get", "global_set", "global_get0", "global_get1",
         "global_set0", "global_set1")))
    cav = {}
    for r in rows:
        for v, c in r["const_add_vals"].items():
            cav[v] = cav.get(v, 0) + c
    print("  top const-add values: " + ", ".join(
        f"{v}={c}" for v, c in sorted(cav.items(), key=lambda kv: -kv[1])[:10]))
    for key in ("pat_eqz_if", "pat_eqz_brif", "if_else_assign",
                "const0_set_reg", "const0_set_scratch",
                "eqz_if_else", "const0_set_elig", "const0_tee_elig"):
        agg(key)
    een = {}
    for r in rows:
        for op, c in r["eqz_eqz_next"].items():
            een[op] = een.get(op, 0) + c
    print("  eqz_eqz next op: " + ", ".join(
        f"{op:02x}={c}" for op, c in sorted(een.items(), key=lambda kv: -kv[1])))
    gaps = [g for r in rows for g in r["data_gaps"]]
    print(f"  data segs/module dist: " + ", ".join(
        f"{k}={v}" for k, v in sorted(Counter(
            r['data_segs'] for r in rows).items()))
        + f" gaps n={len(gaps)} total={sum(gaps)} max={max(gaps) if gaps else 0}")
    print("  opcode totals: " + ", ".join(
        f"{nm}={sum(r['opcodes'].get(op, 0) for r in rows)}" for nm, op in
        (("br_table", 0x0e), ("return", 0x0f), ("call", 0x10),
         ("if", 0x04), ("else", 0x05), ("block", 0x02),
         ("loop", 0x03), ("br", 0x0c), ("br_if", 0x0d))))
    tsig = Counter()
    for r in rows:
        for params, results, _sz in r["type_entries"]:
            tsig[(len(params), len(results))] += 1
    print("  type sigs (params,results): " + ", ".join(
        f"{k}={v}" for k, v in tsig.most_common(8)))
    print(f"  select {sum(r['opcodes'].get(0x1b, 0) for r in rows)} "
          f"drop {sum(r['opcodes'].get(0x1a, 0) for r in rows)} "
          f"tee {sum(r['opcodes'].get(0x22, 0) for r in rows)} "
          f"table modules {sum(1 for r in rows if 'table' in r['secs'])}/{len(rows)}")
    wrap = sum(r["opcodes"].get(0xa7, 0) for r in rows)
    extu = sum(r["opcodes"].get(0xad, 0) for r in rows)
    print(f"  i32.wrap_i64 {wrap} i64.extend_i32_u {extu}")
    # duplicate defined bodies: extra copies replaced by a wrapper
    # (locals decl 1B + param gets 2B each + call 2B + end 1B + size 1B)
    dup_extra = dup_saving = dup_groups = 0
    for r in rows:
        seen = {}
        for fi, body in enumerate(r["body_hashes"]):
            if body in seen:
                dup_extra += 1
                ty_idx = r["func_types"][r["imports"] + fi] \
                    if r["imports"] + fi < len(r["func_types"]) else None
                np_ = len(r["type_entries"][ty_idx][0]) \
                    if ty_idx is not None and ty_idx < len(r["type_entries"]) else 0
                dup_saving += max(0, len(body) + 1 - (5 + 2 * np_))
            else:
                seen[body] = fi
        dup_groups += sum(1 for b in set(r["body_hashes"])
                          if r["body_hashes"].count(b) > 1)
    print(f"  dup bodies extra {dup_extra} groups {dup_groups} "
          f"wrapper saving est {dup_saving}B")
    # data suffix-overlap: greedy pool, payload substring or
    # suffix-of-pool/prefix-of-payload overlap
    overlap_save = 0
    for r in rows:
        pool = bytearray()
        for p in sorted(r["data_payloads"], key=len, reverse=True):
            if not p:
                continue
            if bytes(p) in bytes(pool):
                overlap_save += len(p)
                continue
            best = 0
            for k in range(min(len(p), len(pool)), 0, -1):
                if bytes(pool[-k:]) == p[:k]:
                    best = k
                    break
            overlap_save += best
            pool += p[best:]
    print(f"  data suffix-overlap saving est {overlap_save}B")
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
