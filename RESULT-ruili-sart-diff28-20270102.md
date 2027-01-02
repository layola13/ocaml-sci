# RESULT ruili-sart 段28：tracked types 5件对齐 2027-01-02

基线 76cc0fdb（段27 match354/mismatch2/silent1，
cc_fail0，ocaml_reject_sart_run5）。DESIGN ed82ba87先行。

## 盘点与实现

5件：zext u8/i64、shr u16/u8、zext u64/i8、
variadic i64/f64、zext u64/i8（循环回边）。
最小对齐成立、无需登记大改：sa_ec_d p02
ec_emit_function入口加 ec_tracked_check，同形
OCaml may-analysis（env_in reg->type set、join
union+prepend序、strong update、worklist CFG、
payload表供try），消费者冲突返Err、发码不变：
zext width、div/rem/lt/gt sign、shr sign+width、
lshr width、variadic extra float混。文案与OCaml
逐字同，5件探针拒绝文案含type名序identical。

冷编17/17 rc0 3.416s，bin 11,663,888B。
hello/fib/vtable生成C 10077/11896/12473B与段27
逐一相同cc运行rc0；逃逸hello两路md5同
475c4feb…890,773B同段27。

## 478重跑（同口径三段，diff28.py）

| cat | 段27 | 段28 |
|---|---|---|
| match | 354 | 356 |
| both_reject | 110 | 115 |
| cc_fail_sart | 0 | 0 |
| mismatch | 2 | 1 |
| ocaml_reject_sart_run | 5 | 0 |
| timeout_both | 4 | 4 |
| timeout_ocaml | 3 | 2 |
| silent | 1 | 0 |

tracked5全转both_reject，match不降反升：
bind_src端口复用flaky mismatch->match、
timeout_ocaml1件本轮跑完转match（flaky登记）。
余项：timeout6、mismatch1 http2settings口径差。

证据：~/workspace/rattle-refactor/diff28.py、
diff28-out/（仓外）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读）。
