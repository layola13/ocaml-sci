# RESULT ruili-sart 段26：ocaml_reject 19件前端校验对齐 2027-01-02

基线 068a8806（段25 match348/mismatch1/silent0，
ocaml_reject_sart_run16+cc_fail3=19）。
DESIGN 2f558bba先行。

## 分类与实现

1. multi-word operand 6件：sa_front flattener p02
   parse_value_atom 加含空格/tab响亮检，文案
   multi-word operand '<tok>' 与OCaml逐字同
   （cast/borrow已在parse_value剥、字符串字面量
   引号先行，无误杀）。
2. repeat越界 6件：p05 repeat分支加三检
   count>=0 / count<=1073741824 / byte 0..255，
   文案与OCaml逐字同。
3. C symbol碰撞 2件cc_fail：sa_ec_d p02
   ec_emit_module入口查重（prelude常发17名+
   非libc/非builtin extern名+defined sa_名+
   const sa_const_名），Err文案与OCaml逐字同，
   caller拼 error: build-c: 前缀同形。
4. tracked types冲突 5件（zext3/shr1/variadic1）：
   登记待裁决。sart无tracked-type面（全槽uint64），
   对齐需新建分支合并类型追踪+冲突判定，
   动emit语义大，本段不擅改。

14件探针逐件拒绝文案与OCaml identical；
tracked 5件仍放行（登记）。

冷编17/17 rc0 3.488s，bin 11,631,104B。
hello/fib/vtable生成C 10077/11896/12473B与段25
逐一相同，cc运行rc0。逃逸hello两路md5同
475c4feb…，890,773B与段25同。

## 478重跑（同口径三段，diff26.py）

| cat | 段25 | 段26 |
|---|---|---|
| match | 348 | 348 |
| both_reject | 96 | 110 |
| cc_fail_sart | 7 | 7 |
| mismatch | 1 | 1 |
| ocaml_reject_sart_run | 16 | 5 |
| ocaml_reject_sart_cc_fail | 3 | 0 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 3 | 3 |
| silent | 0 | 0 |

余项：cc_fail7（fallible type对齐6+_getpid1）、
tracked types 5待裁决、timeout7、mismatch1
http2settings口径差。

证据：~/workspace/rattle-refactor/diff26.py、
diff26-out/sweep-{0-160,160-320,320-478}.jsonl（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。
