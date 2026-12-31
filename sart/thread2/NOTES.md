# thread2/8 sart 抄袭转写 NOTES (verify/cap)

- 源: `~/workspace/bear-ocaml/wasm-replay-20261231/repo/lib/{referee,capability,compile}.ml`
- 产物: 同名 `.rt` 骨架 (头注明 + 正文逐字机械复制, 注释结构原样保留) + 同名 `.rti` 预编译接口预留。
- rattle+.rti: `.rti` 为预编译接口, 结构预留供下游复用接口免重编正文; 本次仅占位清单, 未生成真实预编译产物。
- rattle 默认不可变: 普通 `let` 不可变; OCaml `ref`/`mutable`/`:=` 处转写时须显式 `let mut`, 清单如下。
- 严禁编译运行证明: 本次未编译、未运行、未证明等价, 仅 cp/sed/grep 机械复制。

## referee.ml — ref/mutable/:= 清单

计数: ref=32 mutable=10 :=38 (grep 行数)

```
39:let prof_cached = ref false
41:let tm_clone = ref 0.0
42:let tm_join = ref 0.0
43:let tm_process = ref 0.0
44:let stat_clones = ref 0
45:let stat_joins = ref 0
46:let stat_blocks = ref 0
52:let stat_join_fast = ref 0
53:let stat_join_merge_rows = ref 0
54:let stat_join_changed = ref 0
61:let stat_join_diff_rows = ref 0
95:  mutable rows : row IntMap.t;
101:  mutable roots : IntSet.t;
107:  mutable shared : bool;
108:  mutable locks : (int, int) Hashtbl.t;
109:  mutable atomics : ((int * int64), atomic_ordering) Hashtbl.t;
110:  mutable children : (int, int list) Hashtbl.t;
115:  mutable taken : ((int * int64), unit) Hashtbl.t;
164:    tm_clone := !tm_clone +. (Unix.gettimeofday () -. t_);
433:            (Printf.sprintf "cannot make borrow '%s' mutable while %d borrows are live"
559:    let leaked = ref [] in
579:      then leaked := fctx.reg_names.(id) :: !leaked)
640:            ~hint:"release the mutable borrow first" ();
646:            ~hint:"release the read borrows before taking a mutable borrow" ();
889:    let roots = ref [] in
897:               roots := fctx.reg_names.(id) :: !roots
1398:    let conflict = ref None in
1399:    let mask_changed = ref taken_new in
1409:                 if mb <> 0 then (mask_changed := true; incr stat_join_diff_rows);
1416:                 if nm <> ma then (mask_changed := true; incr stat_join_diff_rows);
1420:                 if Cap.mask_untracked <> ma then (mask_changed := true; incr stat_join_diff_rows);
1428:                   if (ma land mb) <> ma then (mask_changed := true; incr stat_join_diff_rows);
1434:                 if mb <> ma then (mask_changed := true; incr stat_join_diff_rows);
1440:                 if ma <> mb then (mask_changed := true; incr stat_join_diff_rows);
1446:                 if nm <> ma then (mask_changed := true; incr stat_join_diff_rows);
1450:                 if !conflict = None then conflict := Some (i, ma, mb);
1455:               if rb.mask <> 0 then (mask_changed := true; incr stat_join_diff_rows);
1509:    tm_join := !tm_join +. (Unix.gettimeofday () -. t_);
1554:  let order = ref [] in
1555:  let next_id = ref 0 in
1559:      next_id := !next_id + 1;
1560:      order := name :: !order
1573:  let jump_targets = ref [] in
1574:  let alloc_sites = ref [] in
1575:  let first_fallthrough : int option ref = ref None in
1599:     | Alloc { dst; _ } -> alloc_sites := (i, dst) :: !alloc_sites
1600:     | Jmp l -> jump_targets := (i, l) :: !jump_targets
1602:         jump_targets := (i, else_label) :: (i, then_label) :: !jump_targets
1604:         jump_targets := (i, notnull_label) :: (i, null_label) :: !jump_targets
1622:             first_fallthrough := Some i);
1724:     let depth = ref 0 in
1726:       depth := !depth + diff.(k);
1769:    let acc = ref [] in
1771:      if leaders.(k) then acc := (lo + k) :: !acc
1784:    let lo_b = ref 0 and hi_b = ref nblocks in
1787:      if block_starts.(mid) <= idx then lo_b := mid else hi_b := mid
1881:  let heap : int array ref = ref (Array.make 16 0) in
1882:  let heap_size = ref 0 in
1890:        heap := h2
1895:      heap_size := n + 1;
1896:      let i = ref n in
1899:        if h.(par) <= h.(!i) then i := -1
1904:          i := par
1913:    heap_size := n - 1;
1927:        let smallest = ref i in
1928:        if l < n - 1 && h.(l) < h.(!smallest) then smallest := l;
1929:        if r < n - 1 && h.(r) < h.(!smallest) then smallest := r;
1951:         let bi = ref start in
1952:         let stop_processing = ref false in
1957:            | Panic _ | Panic_msg _ -> stop_processing := true
1961:         if prof_on () then tm_process := !tm_process +. (Unix.gettimeofday () -. tp_);
2130:let fn_size_warn = ref default_fn_size_warn
2132:let fn_size_limit = ref default_fn_size_limit
2135:  stat_clones := 0; stat_joins := 0; stat_blocks := 0;
2136:  stat_join_fast := 0; stat_join_merge_rows := 0; stat_join_changed := 0;
2137:  stat_join_diff_rows := 0;
2138:  tm_clone := 0.0; tm_join := 0.0; tm_process := 0.0;
2140:  prof_cached := profile;
2149:  let total = ref 0 in
2180:         total := !total + verify_func module_ const_index callees fsig
```

## capability.ml — ref/mutable/:= 清单

计数: ref=0 mutable=0 :=0 (grep 行数)

```
(无)
```

## compile.ml — ref/mutable/:= 清单

计数: ref=0 mutable=0 :=2 (grep 行数)

```
28:  Referee.fn_size_warn := n
32:  Referee.fn_size_limit := n
```

