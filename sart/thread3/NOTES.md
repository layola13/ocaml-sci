# thread3 NOTES — emit_asm sart transcription census

- Source: `~/workspace/bear-ocaml/wasm-replay-20261231/repo/lib/emit_asm.ml` (146801 lines)
- Target: `~/workspace/bear-ocaml/sart-copy-20261231/thread3/emit_asm.rt` (146818 lines = 17 header + 146801 verbatim body)
- Method: mechanical verbatim copy (cp/sed equivalent), comments/structure preserved; body diff-verified identical to source after header.
- sart: immutable by default; mutability explicit via `let mut`. OCaml mutable points below map to `let mut` in sart.
- Rattle / .rti: targets rattle + .rti; structure reserves a `.rti` precompiled-interface reuse slot — a future `.rti` companion may supply the precompiled interface for this unit instead of recompiling the body. No `.rti` generated/consumed here; structural reservation only, pending rattle/.rti interface definition.
- Not compiled / not run; no compilation or execution proof claimed. Census is grep statistics only (counts + first 50 examples per category).

## Counts (grep on source = verbatim body)

| pattern | lines (grep -c) | occurrences (grep -o) |
|---|---:|---:|
| `ref` | 125 | 136 |
| `mutable` | 14 | 14 |
| `:=` | 155 | 156 |
| `Hashtbl` | 409 | 458 |

Related: `incr` 24 occurrences, `decr` 10 occurrences (ref mutation helpers).

### Hashtbl sub-operations (occurrences)

- `Hashtbl.replace`: 98
- `Hashtbl.create`: 84
- `Hashtbl.mem`: 67
- `Hashtbl.t`: 60
- `Hashtbl.find_opt`: 60
- `Hashtbl.find`: 32
- `Hashtbl.remove`: 14
- `Hashtbl.iter`: 13
- `Hashtbl.length`: 12
- `Hashtbl.fold`: 9
- `Hashtbl.reset`: 6
- `Hashtbl.clear`: 2
- `Hashtbl.copy`: 1

Note: counts are textual grep counts — they include occurrences inside comments/strings and type mentions (e.g. `Hashtbl.t`); not a semantic mutability analysis.

## First 50 examples: `ref`

- L78: `let clean = ref true in`
- L348: `const_labels : (string, string) Hashtbl.t option ref;`
- L969: `let k = ref 0 and v = ref n in`
- L1754: `let alloc_st_census_on = ref false`
- L1892: `let reads = ref [] and writes = ref [] in`
- L1986: `(let ok = ref true in`
- L1992: `let steps = ref 0 in`
- L2000: `let ch = ref false in`
- L2080: `let changed = ref true and rounds = ref 0 in`
- L2118: `let j = ref lo in`
- L2164: `let arr = ref (Array.sub insts lo n) in`
- L2165: `let changed = ref false in`
- L2178: `let start = ref 0 in`
- L2179: `let continue_ = ref true in`
- L2236: `let found = ref None in`
- L2237: `let j = ref !start in`
- L2247: `let zfill = ref [] in`
- L2248: `let ok = ref (a0 < !j) in`
- L2279: `let good = ref (rootd <> t) in`
- L2306: `let r = ref !j in`
- L2339: `let good_head = ref true in`
- L2390: `let ws = ref [] and bad = ref false in`
- L2392: `let un = ref false in`
- L2410: `let used = ref false in`
- L2431: `let p = ref 0 in`
- L2495: `let cands : (string, bool ref) Hashtbl.t = Hashtbl.create 16 in`
- L2499: `let bail = ref false in`
- L2515: `then Hashtbl.replace cands dst (ref true)`
- L2581: `let var = ref (dst ^ "#m2r") in`
- L2681: `let changed = ref false in`
- L2700: `let coal_label_idx : (string, int) Hashtbl.t option ref =`
- L2701: `ref None`
- L2732: `let stack = ref (succs idx) in`
- L2733: `let visited = ref 0 in`
- L2734: `let dead = ref true in`
- L2782: `let d = ref (-1) in`
- L2783: `let k = ref (i - 1) in`
- L2803: `let reads_ok = ref true in`
- L2826: `let u = ref (-1) and ok = ref true in`
- L2827: `let k = ref (i + 1) in`
- L2838: `let k = ref (!u + 1) in`
- L2936: `let cands = ref [] in`
- L2977: `let colors : (int * string) list ref = ref [] in`
- L2978: `let next_color = ref 0 in`
- L2979: `let changed = ref false in`
- L2984: `let cname = ref (Printf.sprintf "sa_tmp%d" !next_color) in`
- L3056: `let bail = ref false in`
- L3063: `let repeats = ref [] in`
- L3126: `let queue = ref (List.init n (fun k -> lo + k)) in`
- L3132: `let out = ref in_mask.(i - lo) in`

## First 50 examples: `mutable`

- L234: `mutable slot : string;`
- L235: `mutable ty : prim_type;`
- L236: `mutable defs : int;`
- L237: `mutable uses : int;`
- L238: `mutable br_uses : int;`
- L239: `mutable hinted : bool;`
- L240: `mutable pin : string;`
- L243: `mutable loop_bonus : int;`
- L299: `mutable fallible_regs : (string, bool) Hashtbl.t;`
- L300: `mutable tmp_counter : int;`
- L323: `mutable rax_cache : string option;`
- L332: `mutable reload_hint : (string, unit) Hashtbl.t;`
- L2456: `mutable variable.  Frontend mirror shape is`
- L49519: `(* .Lsa_fs_mkdir_p: rdi=pathz (mutable) esi=mode -> eax=status *)`

(only 14 matching lines in total)

## First 50 examples: `:=`

- L83: `then clean := false)`
- L369: `ctx.const_labels := Some t;`
- L970: `while !v > 1L do v := Int64.shift_right_logical !v 1; incr k done;`
- L1893: `let r x = reads := x :: !reads in`
- L1895: `let w x = writes := x :: !writes in`
- L1987: `for b = off to off + w - 1 do if Bytes.unsafe_get s b = '\000' then ok := false done;`
- L2003: `then (Bytes.unsafe_set old b '\000'; ch := true)`
- L2082: `changed := false; incr rounds;`
- L2106: `Hashtbl.replace out_cov fs.fname c; changed := true`
- L2249: `for k = a0 + 1 to !j - 1 do if !ok && barrier a.(k).body then ok := false done;`
- L2280: `Hashtbl.iter (fun r () -> if not (single r) && r <> t then good := false) tset;`
- L2286: `|| List.exists (fun r -> Hashtbl.mem tset r) ws then good := false`
- L2307: `for k = !j - 1 downto a0 + 1 do if writes_t a.(k) then r := k done;`
- L2351: `(if !good then me_why "a_dlocal"; good := false)`
- L2357: `good := false)`
- L2364: `(if !good then me_why "a_dwrite"; good := false))`
- L2394: `if Bytes.get c b = '\000' then un := true done;`
- L2395: `if !un then (if w * 8 + 8 > nb then bad := true else ws := w :: !ws)`
- L2401: `| Some ws when List.length ws <= zmax -> zfill := ws; Some (Bytes.make nb '\001')`
- L2413: `if k <> !j && List.mem d (fst (inst_reads_writes ins)) then used := true)`
- L2417: `me_why (if !zfill = [] then "ok" else "ok_zfill"); found := Some (a0, !j, dk, rbody, !zfill)`
- L2426: `| None -> continue_ := false`
- L2428: `changed := true;`
- L2448: `arr := b;`
- L2449: `start := max 0 (jm - 2)`
- L2502: `(match ins.body with Native _ | Va_op _ -> bail := true | _ -> ());`
- L2522: `| Some ok -> ok := false`
- L2582: `while Hashtbl.mem names !var do var := !var ^ "#" done;`
- L2714: `coal_label_idx := Some t;`
- L2737: `stack := List.tl !stack;`
- L2741: `if !visited > 2048 then dead := false`
- L2744: `| Native _ -> dead := false`
- L2746: `stack := succs i @ !stack`
- L2749: `if List.mem name rs then dead := false`
- L2751: `stack := succs i @ !stack`
- L2769: `changed := true;`
- L2789: `| Native _ | Va_op _ -> k := lo - 1`
- L2794: `if List.mem src ws then d := !k`
- L2811: `| _ -> reads_ok := false)`
- L2830: `if List.mem src ws || List.mem dst ws then ok := false`
- L2834: `| _ -> u := !k);`
- L2841: `if List.mem dst ws then k := hi`
- L2845: `| _ -> if List.mem dst rs then ok := false);`
- L2849: `if !k - i > 512 then ok := false`
- L2873: `changed := true`
- L2967: `then cands := (di, last, name, us) :: !cands`
- L2987: `cname := !cname ^ "#"`
- L2990: `colors := (last, !cname) :: !colors;`
- L2994: `colors :=`
- L3005: `changed := true;`

## First 50 examples: `Hashtbl`

- L297: `reg_info : (string, reg_info) Hashtbl.t;`
- L298: `texts : (string, string) Hashtbl.t;`
- L299: `mutable fallible_regs : (string, bool) Hashtbl.t;`
- L325: `dirty_pins : (string, unit) Hashtbl.t;`
- L328: `stale_pins : (string, unit) Hashtbl.t;`
- L332: `mutable reload_hint : (string, unit) Hashtbl.t;`
- L336: `label_dirty : (string, int) Hashtbl.t;`
- L348: `const_labels : (string, string) Hashtbl.t option ref;`
- L356: `let const_alias : (string, string) Hashtbl.t = Hashtbl.create 64`
- L359: `match Hashtbl.find_opt const_alias n with`
- L368: `let t = Hashtbl.create 8 in`
- L372: `match Hashtbl.find_opt tbl n with`
- L376: `Hashtbl.replace tbl n l;`
- L480: `match (try (Hashtbl.find ctx.reg_info name).slot`
- L490: `match Hashtbl.find_opt ctx.reg_info name with`
- L509: `if Hashtbl.mem ctx.dirty_pins name`
- L510: `&& not (Hashtbl.mem ctx.stale_pins name) then begin`
- L516: `Hashtbl.remove ctx.dirty_pins name`
- L529: `Hashtbl.remove ctx.dirty_pins name;`
- L530: `if Hashtbl.mem ctx.reload_hint name then begin`
- L531: `Hashtbl.remove ctx.stale_pins name;`
- L538: `else Hashtbl.replace ctx.stale_pins name ())`
- L540: `ctx.reload_hint <- Hashtbl.create 4`
- L545: `if Hashtbl.mem ctx.stale_pins name then begin`
- L546: `Hashtbl.remove ctx.stale_pins name;`
- L554: `ctx.reload_hint <- Hashtbl.create 4`
- L579: `if Hashtbl.length ctx.stale_pins > 0 then`
- L588: `match Hashtbl.find_opt ctx.label_dirty l with`
- L592: `Hashtbl.clear ctx.dirty_pins;`
- L596: `Hashtbl.replace ctx.dirty_pins name ())`
- L598: `ctx.reload_hint <- Hashtbl.create 4`
- L607: `if Hashtbl.mem ctx.stale_pins name then`
- L612: `if Hashtbl.mem ctx.stale_pins n then begin`
- L613: `Hashtbl.remove ctx.stale_pins n;`
- L625: `match Hashtbl.find_opt ctx.texts s with`
- L628: `let l = Printf.sprintf "sa_text_%d" (Hashtbl.length ctx.texts) in`
- L629: `Hashtbl.replace ctx.texts s l;`
- L751: `when pin_of ctx r <> None && Hashtbl.mem ctx.stale_pins r ->`
- L766: `Hashtbl.remove ctx.stale_pins dst;`
- L767: `Hashtbl.replace ctx.dirty_pins dst ()`
- L882: `if Hashtbl.mem ctx.fallible_regs base && offset = 0L then begin`
- L885: `end else if Hashtbl.mem ctx.fallible_regs base && offset = 8L then begin`
- L935: `(match Hashtbl.find_opt ctx.reg_info r with`
- L1079: `Hashtbl.remove ctx.stale_pins dst;`
- L1080: `Hashtbl.replace ctx.dirty_pins dst ();`
- L1242: `Hashtbl.remove ctx.stale_pins dst;`
- L1243: `Hashtbl.replace ctx.dirty_pins dst ();`
- L1565: `| Some _ when not (Hashtbl.mem ctx.stale_pins r) ->`
- L1595: `if preserve_pins then ctx.reload_hint <- Hashtbl.create 4`
- L1601: `ignore (Hashtbl.replace ctx.fallible_regs d true);`
