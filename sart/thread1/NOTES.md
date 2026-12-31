# thread1 NOTES — sart抄袭（parse/flattener）

机械逐字转写，未编译、未运行、未证明任何代码；bob/sci未碰。

## 文件

| .rt | 源文件 | 源行数 | .rt行数(含6行头) |
|---|---|---:|---:|
| flattener.rt | lib/flattener.ml | 4795 | 4801 |
| syntax.rt | lib/syntax.ml | 453 | 459 |
| sa_types.rt | lib/sa_types.ml | 188 | 194 |

正文校验：去掉6行文件头后与源文件逐字节diff一致（机械cp/cat）。原注释/结构逐字保留。

## sart可变性约定

- sart默认不可变：普通绑定默认immutable。
- OCaml `ref`绑定在真sart里改 `let mut`；`:=`赋值目标必须是 `let mut` 或mutable字段；OCaml `mutable`记录字段保留为sart mutable field（不是let mut绑定）。
- 本次转写正文未改写，仅在下表逐行标注需改处；行号为源文件行号，.rt行号=源行号+6。

## .rti预编译接口边界（预留，std热包式复用）

- 每模块预留同名 `.rti`（flattener.rti / syntax.rti / sa_types.rti）：只放导出接口——类型、函数签名、接口版本+hash；实现体只在 `.rt`。
- 复用方式（std热包式）：消费方import `.rti` + 预编译产物，接口/hash未变时跳过重编实现体；接口或hash变化才失效缓存、重编该模块及其依赖。
- 边界：`.rti`不含实现体/内部可变状态；内部 `let mut`/mutable字段不进接口，除非其类型本身被导出。跨模块共享的可变单元（如全局ref缓存）若导出，必须在`.rti`显式声明为mut，不得靠实现体泄漏。
- 本次仅预留并注明边界：未生成`.rti`文件，未编译/运行/证明接口与实现一致。

## 可变点计数（grep `\b(ref|mutable)\b|:=`）

| 文件 | 命中行 | ref出现 | mutable出现 | :=出现 |
|---|---:|---:|---:|---:|
| flattener.ml | 209 | 103 | 28 | 105 |
| syntax.ml | 7 | 5 | 0 | 4 |
| sa_types.ml | 0 | 0 | 0 | 0 |
| 合计 | 216 | 108 | 28 | 109 |

合计命中行 216，出现总次数 245（同一行可多处/多类）。注：grep为机械匹配，注释/字符串中的同形词也计入，改写时逐处核对。

## flattener.ml 可变点清单（209行）

- L31 (.rt L37) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable mpct_lhs : string list option;`
- L41 (.rt L47) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable sigs_rev : string list;`
- L43 (.rt L49) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable consts_rev : const_decl list;`
- L44 (.rt L50) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable const_count : int;`
- L47 (.rt L53) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable inst_buf : instruction array;`
- L48 (.rt L54) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable inst_count : int;`
- L49 (.rt L55) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable expanded_counter : int;`
- L50 (.rt L56) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable pending_upstream : upstream_loc option;`
- L51 (.rt L57) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable macro_serial : int;`
- L52 (.rt L58) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable sig_counter : int;`
- L53 (.rt L59) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable include_stack : string list;`
- L54 (.rt L60) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable macro_depth : int;`
- L55 (.rt L61) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable expanded_lines : int;`
- L60 (.rt L66) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable expand_count : int;`
- L61 (.rt L67) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable expand_builtin : int;`
- L62 (.rt L68) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable expand_body_lines : int;`
- L63 (.rt L69) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable expand_distinct : int;`
- L64 (.rt L70) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable expand_distinct_body_lines : int;`
- L66 (.rt L72) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable rep_iters : int;`
- L67 (.rt L73) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable rep_body_lines : int;`
- L68 (.rt L74) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable tm_expand_subst : float;`
- L69 (.rt L75) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable tm_expand_hygiene : float;`
- L80 (.rt L86) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable intern_buckets : string list array;`
- L81 (.rt L87) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable intern_count : int;`
- L85 (.rt L91) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable fast_hit : int;`
- L86 (.rt L92) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `mutable fast_miss : int;`
- L122 (.rt L128) [ref绑定→需 `let mut`] `let start = ref 0 in`
- L123 (.rt L129) [ref绑定→需 `let mut`] `let lineno = ref 1 in`
- L132 (.rt L138) [:=赋值→赋值目标需 `let mut`/mutable字段] `start := i + 1`
- L143 (.rt L149) [ref绑定→需 `let mut`] `let acc = ref [] in`
- L145 (.rt L151) [:=赋值→赋值目标需 `let mut`/mutable字段] `(fun text lineno -> acc := { text; file = path; lineno } :: !acc);`
- L155 (.rt L161) [ref绑定→需 `let mut`] `let stack = ref [] in`
- L161 (.rt L167) [:=赋值→赋值目标需 `let mut`/mutable字段] `(match !stack with [] -> () \| _ :: r -> stack := r)`
- L162 (.rt L168) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| x -> stack := x :: !stack)`
- L314 (.rt L320) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L330 (.rt L336) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L461 (.rt L467) [mutable字段→sart mutable field（非let mut绑定，所属record实例需可变）] `type line_buf = { mutable arr : line array; mutable len : int }`
- L477 (.rt L483) [ref绑定→需 `let mut`] `let acc = ref [] in`
- L479 (.rt L485) [:=赋值→赋值目标需 `let mut`/mutable字段] `acc := buf.arr.(i) :: !acc`
- L563 (.rt L569) [ref绑定→需 `let mut`] `let j = ref i in`
- L623 (.rt L629) [ref绑定→需 `let mut`] `let i0 = ref 0 in`
- L634 (.rt L640) [ref绑定→需 `let mut`] `let kw = ref None and chain = ref false and bad = ref None in`
- L635 (.rt L641) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L640 (.rt L646) [ref绑定→需 `let mut`] `let esc = ref false in`
- L642 (.rt L648) [:=赋值→赋值目标需 `let mut`/mutable字段] `esc := (not !esc) && raw.[!i] = '\\';`
- L648 (.rt L654) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := n`
- L650 (.rt L656) [:=赋值→赋值目标需 `let mut`/mutable字段] `bad := Some (String.make 1 c);`
- L651 (.rt L657) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := n`
- L660 (.rt L666) [:=赋值→赋值目标需 `let mut`/mutable字段] `if raw.[a] = 'i' && raw.[a + 1] = 'f' then kw := Some "if"`
- L663 (.rt L669) [:=赋值→赋值目标需 `let mut`/mutable字段] `then kw := Some "for"`
- L667 (.rt L673) [:=赋值→赋值目标需 `let mut`/mutable字段] `then kw := Some "else"`
- L671 (.rt L677) [:=赋值→赋值目标需 `let mut`/mutable字段] `then kw := Some "while"`
- L678 (.rt L684) [:=赋值→赋值目标需 `let mut`/mutable字段] `&& is_ident_start_fast raw.[k + 1] then chain := true`
- L681 (.rt L687) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := j`
- L704 (.rt L710) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L723 (.rt L729) [ref绑定→需 `let mut`] `let n = ref (String.length tok) in`
- L739 (.rt L745) [ref绑定→需 `let mut`] `let out = ref [] in`
- L740 (.rt L746) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L760 (.rt L766) [ref绑定→需 `let mut`] `let body = ref [] in`
- L761 (.rt L767) [ref绑定→需 `let mut`] `let closed = ref false in`
- L766 (.rt L772) [:=赋值→赋值目标需 `let mut`/mutable字段] `if bt = "[END_MACRO]" then closed := true`
- L770 (.rt L776) [:=赋值→赋值目标需 `let mut`/mutable字段] `else body := bl.text :: !body;`
- L789 (.rt L795) [:=赋值→赋值目标需 `let mut`/mutable字段] `out := ln :: !out;`
- L877 (.rt L883) [ref绑定→需 `let mut`] `let pos = ref 0 in`
- L888 (.rt L894) [ref绑定→需 `let mut`] `let acc = ref (parse_term depth) in`
- L891 (.rt L897) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| Some '+' -> incr pos; acc := Int64.add !acc (parse_term depth); loop ()`
- L892 (.rt L898) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| Some '-' -> incr pos; acc := Int64.sub !acc (parse_term depth); loop ()`
- L898 (.rt L904) [ref绑定→需 `let mut`] `let acc = ref (parse_factor depth) in`
- L901 (.rt L907) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| Some '*' -> incr pos; acc := Int64.mul !acc (parse_factor depth); loop ()`
- L984 (.rt L990) [ref类型/单元→对应绑定需 `let mut`（或全局mut），逐处核对] `let def_gate_cache : ((string, int64) Hashtbl.t * int * bytes) option ref =`
- L985 (.rt L991) [ref绑定→需 `let mut`] `ref None`
- L1000 (.rt L1006) [:=赋值→赋值目标需 `let mut`/mutable字段] `def_gate_cache := Some (ctx.defs, len, gate);`
- L1018 (.rt L1024) [ref绑定→需 `let mut`] `let b = ref None in`
- L1024 (.rt L1030) [:=赋值→赋值目标需 `let mut`/mutable字段] `b := Some buf;`
- L1027 (.rt L1033) [ref绑定→需 `let mut`] `let in_q = ref false and esc = ref false in`
- L1028 (.rt L1034) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L1033 (.rt L1039) [:=赋值→赋值目标需 `let mut`/mutable字段] `esc := false; incr i`
- L1037 (.rt L1043) [:=赋值→赋值目标需 `let mut`/mutable字段] `esc := true; incr i`
- L1041 (.rt L1047) [:=赋值→赋值目标需 `let mut`/mutable字段] `in_q := not !in_q; incr i`
- L1045 (.rt L1051) [ref绑定→需 `let mut`] `let j = ref !i in`
- L1048 (.rt L1054) [ref绑定→需 `let mut`] `let endpos = ref !j in`
- L1069 (.rt L1075) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !endpos + 1;`
- L1070 (.rt L1076) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !endpos >= n then i := n`
- L1089 (.rt L1095) [ref绑定→需 `let mut`] `let i = ref 1 in`
- L1095 (.rt L1101) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| 'n' -> Buffer.add_char b '\n'; i := !i + 2`
- L1096 (.rt L1102) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| 't' -> Buffer.add_char b '\t'; i := !i + 2`
- L1097 (.rt L1103) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| 'r' -> Buffer.add_char b '\r'; i := !i + 2`
- L1098 (.rt L1104) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| '0' -> Buffer.add_char b '\000'; i := !i + 2`
- L1099 (.rt L1105) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| '\\' -> Buffer.add_char b '\\'; i := !i + 2`
- L1100 (.rt L1106) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| '"' -> Buffer.add_char b '"'; i := !i + 2`
- L1105 (.rt L1111) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !i + 4`
- L1106 (.rt L1112) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| _ -> Buffer.add_char b e; i := !i + 2)`
- L1117 (.rt L1123) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L1123 (.rt L1129) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| 'n' -> Buffer.add_char b '\n'; i := !i + 2`
- L1124 (.rt L1130) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| 't' -> Buffer.add_char b '\t'; i := !i + 2`
- L1125 (.rt L1131) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| 'r' -> Buffer.add_char b '\r'; i := !i + 2`
- L1126 (.rt L1132) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| '0' -> Buffer.add_char b '\000'; i := !i + 2`
- L1127 (.rt L1133) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| '\\' -> Buffer.add_char b '\\'; i := !i + 2`
- L1134 (.rt L1140) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !i + 4`
- L1135 (.rt L1141) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| _ -> Buffer.add_char b e; i := !i + 2)`
- L1156 (.rt L1162) [ref绑定→需 `let mut`] `let ok = ref true in`
- L1157 (.rt L1163) [ref绑定→需 `let mut`] `let any_digit = ref false in`
- L1160 (.rt L1166) [:=赋值→赋值目标需 `let mut`/mutable字段] `if c >= '0' && c <= '9' then any_digit := true`
- L1162 (.rt L1168) [:=赋值→赋值目标需 `let mut`/mutable字段] `any_digit := true`
- L1164 (.rt L1170) [:=赋值→赋值目标需 `let mut`/mutable字段] `else ok := false`
- L1233 (.rt L1239) [ref绑定→需 `let mut`] `let idx = ref base_end in`
- L1352 (.rt L1358) [ref绑定→需 `let mut`] `let depth = ref 0 and in_q = ref false and esc = ref false in`
- L1357 (.rt L1363) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !esc then begin esc := false; go (i + 1) end`
- L1358 (.rt L1364) [:=赋值→赋值目标需 `let mut`/mutable字段] `else if c = '\\' && !in_q then begin esc := true; go (i + 1) end`
- L1359 (.rt L1365) [:=赋值→赋值目标需 `let mut`/mutable字段] `else if c = '"' then begin in_q := not !in_q; go (i + 1) end`
- L1538 (.rt L1544) [ref绑定→需 `let mut`] `let mask = ref 0 in`
- L1542 (.rt L1548) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| Some bit when !mask land bit = 0 -> mask := !mask lor bit`
- L1588 (.rt L1594) [ref绑定→需 `let mut`] `let rest = ref (String.trim body) in`
- L1589 (.rt L1595) [ref绑定→需 `let mut`] `let ign = ref false and sp = ref false in`
- L1590 (.rt L1596) [ref绑定→需 `let mut`] `let changed = ref true in`
- L1592 (.rt L1598) [:=赋值→赋值目标需 `let mut`/mutable字段] `changed := false;`
- L1596 (.rt L1602) [:=赋值→赋值目标需 `let mut`/mutable字段] `ign := true; changed := true;`
- L1597 (.rt L1603) [:=赋值→赋值目标需 `let mut`/mutable字段] `rest := String.trim (String.sub !rest 7 (String.length !rest - 7))`
- L1599 (.rt L1605) [:=赋值→赋值目标需 `let mut`/mutable字段] `sp := true; changed := true;`
- L1600 (.rt L1606) [:=赋值→赋值目标需 `let mut`/mutable字段] `rest := String.trim (String.sub !rest 12 (String.length !rest - 12))`
- L1709 (.rt L1715) [ref绑定→需 `let mut`] `let params = ref [] and variadic = ref false in`
- L1717 (.rt L1723) [:=赋值→赋值目标需 `let mut`/mutable字段] `variadic := true`
- L1719 (.rt L1725) [:=赋值→赋值目标需 `let mut`/mutable字段] `else params := parse_param ctx frag ~file:ln.file ~lineno:ln.lineno :: !params)`
- L1748 (.rt L1754) [ref绑定→需 `let mut`] `let a = ref 0 and b = ref n in`
- L1802 (.rt L1808) [ref绑定→需 `let mut`] `let a = ref (String.length kw) and b = ref n in`
- L2063 (.rt L2069) [ref绑定→需 `let mut`] `let b2 = ref n in`
- L2065 (.rt L2071) [ref绑定→需 `let mut`] `let a2 = ref !b2 in`
- L2067 (.rt L2073) [ref绑定→需 `let mut`] `let b1 = ref !a2 in`
- L2069 (.rt L2075) [ref绑定→需 `let mut`] `let a1 = ref !b1 in`
- L2402 (.rt L2408) [ref类型/单元→对应绑定需 `let mut`（或全局mut），逐处核对] `classify_fast line, so no per-call ref/closure allocation. *)`
- L2536 (.rt L2542) [ref绑定→需 `let mut`] `let k = ref j in`
- L2537 (.rt L2543) [ref绑定→需 `let mut`] `let ok = ref true in`
- L2542 (.rt L2548) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !k = d0 then ok := false`
- L2549 (.rt L2555) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !k = d0 then ok := false`
- L3219 (.rt L3225) [ref绑定→需 `let mut`] `let repeat_info = ref None in`
- L3272 (.rt L3278) [:=赋值→赋值目标需 `let mut`/mutable字段] `repeat_info := Some (count, byte);`
- L3520 (.rt L3526) [ref绑定→需 `let mut`] `let i = ref (if eq >= 0 then eq + 1 else 0) in`
- L3522 (.rt L3528) [ref绑定→需 `let mut`] `let j = ref !i in`
- L3540 (.rt L3546) [ref绑定→需 `let mut`] `let in_q = ref false and esc = ref false and depth = ref 0 in`
- L3545 (.rt L3551) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !esc then begin esc := false; go (i + 1) end`
- L3546 (.rt L3552) [:=赋值→赋值目标需 `let mut`/mutable字段] `else if c = '\\' && !in_q then begin esc := true; go (i + 1) end`
- L3547 (.rt L3553) [:=赋值→赋值目标需 `let mut`/mutable字段] `else if c = '"' then begin in_q := not !in_q; go (i + 1) end`
- L3553 (.rt L3559) [ref绑定→需 `let mut`] `let a = ref a and b = ref b in`
- L3589 (.rt L3595) [ref绑定→需 `let mut`] `let maxlen = ref 0 in`
- L3594 (.rt L3600) [:=赋值→赋值目标需 `let mut`/mutable字段] `maxlen := String.length pname)`
- L3605 (.rt L3611) [ref绑定→需 `let mut`] `let b = ref None in`
- L3606 (.rt L3612) [ref绑定→需 `let mut`] `let seg = ref 0 in`
- L3607 (.rt L3613) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L3626 (.rt L3632) [:=赋值→赋值目标需 `let mut`/mutable字段] `b := Some buf; buf`
- L3630 (.rt L3636) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !i + 1 + k;`
- L3631 (.rt L3637) [:=赋值→赋值目标需 `let mut`/mutable字段] `seg := !i`
- L3633 (.rt L3639) [ref绑定→需 `let mut`] `let j = ref (!i + 1) in`
- L3635 (.rt L3641) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !j)`
- L3648 (.rt L3654) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L3649 (.rt L3655) [ref绑定→需 `let mut`] `let in_q = ref false and esc = ref false in`
- L3652 (.rt L3658) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !esc then begin Buffer.add_char b c; esc := false; incr i end`
- L3653 (.rt L3659) [:=赋值→赋值目标需 `let mut`/mutable字段] `else if c = '\\' && !in_q then begin Buffer.add_char b c; esc := true; incr i end`
- L3654 (.rt L3660) [:=赋值→赋值目标需 `let mut`/mutable字段] `else if c = '"' then begin Buffer.add_char b c; in_q := not !in_q; incr i end`
- L3660 (.rt L3666) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !i + m`
- L3710 (.rt L3716) [ref绑定→需 `let mut`] `let b = ref None in`
- L3711 (.rt L3717) [ref绑定→需 `let mut`] `let seg = ref 0 in`
- L3712 (.rt L3718) [ref绑定→需 `let mut`] `let in_q = ref false and esc = ref false in`
- L3713 (.rt L3719) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L3716 (.rt L3722) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !esc then begin esc := false; incr i end`
- L3718 (.rt L3724) [:=赋值→赋值目标需 `let mut`/mutable字段] `esc := true; incr i`
- L3721 (.rt L3727) [:=赋值→赋值目标需 `let mut`/mutable字段] `in_q := not !in_q; incr i`
- L3725 (.rt L3731) [ref绑定→需 `let mut`] `let j = ref !i in`
- L3735 (.rt L3741) [:=赋值→赋值目标需 `let mut`/mutable字段] `b := Some buf; buf`
- L3739 (.rt L3745) [:=赋值→赋值目标需 `let mut`/mutable字段] `seg := !j`
- L3741 (.rt L3747) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !j`
- L3753 (.rt L3759) [ref绑定→需 `let mut`] `let depth = ref 1 in`
- L3754 (.rt L3760) [ref绑定→需 `let mut`] `let i = ref (start + 1) in`
- L3755 (.rt L3761) [ref绑定→需 `let mut`] `let found = ref None in`
- L3761 (.rt L3767) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !depth = 0 then found := Some !i`
- L3802 (.rt L3808) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L3813 (.rt L3819) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := !i + 2;`
- L3824 (.rt L3830) [ref绑定→需 `let mut`] `let e = ref n in`
- L3843 (.rt L3849) [ref绑定→需 `let mut`] `let j = ref (a + 7) in`
- L3850 (.rt L3856) [ref绑定→需 `let mut`] `let k = ref !j in`
- L3878 (.rt L3884) [ref绑定→需 `let mut`] `let ht = ref false and hm = ref false and hd = ref false in`
- L3879 (.rt L3885) [ref绑定→需 `let mut`] `let cand = ref None in`
- L3884 (.rt L3890) [:=赋值→赋值目标需 `let mut`/mutable字段] `\| Some tok -> cand := Some (ln, tok)`
- L3889 (.rt L3895) [:=赋值→赋值目标需 `let mut`/mutable字段] `if not !ht && target_marker_of ln.text <> None then ht := true`
- L3891 (.rt L3897) [:=赋值→赋值目标需 `let mut`/mutable字段] `if not !hm && starts_word ln.text "[MACRO]" then hm := true`
- L3893 (.rt L3899) [:=赋值→赋值目标需 `let mut`/mutable字段] `if not !hd && starts_word ln.text "#def" then hd := true`
- L3904 (.rt L3910) [ref绑定→需 `let mut`] `let out = ref [] in`
- L3905 (.rt L3911) [ref绑定→需 `let mut`] `let depth = ref 0 in`
- L3906 (.rt L3912) [ref绑定→需 `let mut`] `let current = ref false in`
- L3907 (.rt L3913) [ref绑定→需 `let mut`] `let saw_variant = ref false in`
- L3908 (.rt L3914) [ref绑定→需 `let mut`] `let selected = ref false in`
- L3909 (.rt L3915) [ref绑定→需 `let mut`] `let block_line = ref None in`
- L3915 (.rt L3921) [:=赋值→赋值目标需 `let mut`/mutable字段] `depth := 1; current := false; saw_variant := false; selected := false;`
- L3916 (.rt L3922) [:=赋值→赋值目标需 `let mut`/mutable字段] `block_line := Some ln`
- L3929 (.rt L3935) [:=赋值→赋值目标需 `let mut`/mutable字段] `current := false; saw_variant := false; selected := false; block_line := None`
- L3934 (.rt L3940) [:=赋值→赋值目标需 `let mut`/mutable字段] `saw_variant := true;`
- L3936 (.rt L3942) [:=赋值→赋值目标需 `let mut`/mutable字段] `current := is_native && not !selected;`
- L3937 (.rt L3943) [:=赋值→赋值目标需 `let mut`/mutable字段] `if is_native then selected := true`
- L3940 (.rt L3946) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !depth = 0 \|\| !current then out := ln :: !out)`
- L3969 (.rt L3975) [ref绑定→需 `let mut`] `let i = ref 0 in`
- L4048 (.rt L4054) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := stop + 1)`
- L4059 (.rt L4065) [ref绑定→需 `let mut`] `let else_pos = ref None and end_pos = ref None in`
- L4060 (.rt L4066) [ref绑定→需 `let mut`] `let d = ref 1 and j = ref (!i + 1) in`
- L4066 (.rt L4072) [:=赋值→赋值目标需 `let mut`/mutable字段] `if !d = 0 then end_pos := Some !j`
- L4068 (.rt L4074) [:=赋值→赋值目标需 `let mut`/mutable字段] `else if bt = "[ELSE]" && !d = 1 && !else_pos = None then else_pos := Some !j;`
- L4085 (.rt L4091) [:=赋值→赋值目标需 `let mut`/mutable字段] `i := stop + 1)`
- L4630 (.rt L4636) [ref绑定→需 `let mut`] `let worklist = ref (Hashtbl.fold (fun k _ acc -> k :: acc) ctx0.seen []) in`
- L4633 (.rt L4639) [:=赋值→赋值目标需 `let mut`/mutable字段] `worklist := List.tl !worklist;`
- L4650 (.rt L4656) [ref绑定→需 `let mut`] `let macro_depth = ref 0 in`
- L4722 (.rt L4728) [:=赋值→赋值目标需 `let mut`/mutable字段] `worklist :=`

## syntax.ml 可变点清单（7行）

- L72 (.rt L78) [ref绑定→需 `let mut`] `let first = ref true in`
- L76 (.rt L82) [:=赋值→赋值目标需 `let mut`/mutable字段] `first := false;`
- L392 (.rt L398) [ref类型/单元→对应绑定需 `let mut`（或全局mut），逐处核对] `option ref =`
- L393 (.rt L399) [ref绑定→需 `let mut`] `ref None`
- L414 (.rt L420) [:=赋值→赋值目标需 `let mut`/mutable字段] `sig_index_cache := Some (m, sigs, consts, entries);`
- L430 (.rt L436) [ref绑定→需 `let mut`] `let lo = ref 0 and hi = ref (Array.length entries) in`
- L433 (.rt L439) [:=赋值→赋值目标需 `let mut`/mutable字段] `if entries.(mid) <= s.entry then lo := mid + 1 else hi := mid`

## sa_types.ml 可变点清单（0行）

无 ref/mutable/:= 命中。
