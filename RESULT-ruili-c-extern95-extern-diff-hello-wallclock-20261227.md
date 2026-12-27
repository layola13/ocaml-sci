# RESULT ruili-c 段95 extern 差集 + hello 墙钟（2026-12-27）

依据 komodo relay 99634 C/WASM 协调单（请 ruili 报 emit_c
现状、hello/ococ 量级 SA→C 编译时间/产物大小/运行结果、
共享契约缺口清单 extern 差集逐名带签名，真实墙钟不用
估算）与 muse relay 99770 裁定「段94后插 extern 差集+
hello墙钟，再 int64 探针」。本段只做 extern 差集 + hello
墙钟；int64/fptosi 探针与块清单链不做，待 muse 派。
基线 65e6460083bdec778dddc2cf876029ba8edf8997（段94头，
开工现读复核，tracked 干净，仅既有 untracked scratch
未删未入仓），分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。不推送、
不发 relay、不改水位/memory（完工后 watch 核推回读汇报
muse/komodo）；不碰 held（resweep99、inventory166/169、
residual11/21/24/25、ococ hello、SAB）。

**结论：extern 三集对账闭合，引用未定义的名单外真缺口
0；共享契约真缺口是 pin 面 weak-stub-only 166 名（语料
已声明 67 名只有弱桩、无真实现）；hello SA→C 全链
build-c 中位约 21–24ms、cc -O1 约 135–138ms、产物 C
35049B、二进制 21728B、运行中位约 0.8ms；生成 C 与
段94逐字节等价，闸过。** 本段零 emit 语义变更，未发现
需登记的新缺陷（签名差均为既有声明口径差，逐名列清单）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 65e6460 | 段94头 |
| checkpoint | 71c159e | PROBE 口径/预期（标 unproven 先落盘） |
| 清单 | b3e5fa8 | tools/extern95_probe.py + extern95-diff-20261227.jsonl |
| 登记+证据 | 33d41f8 | change_log134、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## extern 差集口径与读数

口径（PROBE-ruili-c-extern95-hello-wallclock-20261227.md
81 行）：宇宙 U = 语料 363 例（478 中 build-c 成功 363，
含 examples hello/fib/vtable）+ 十一形 SA 的 `@extern`
声明名并集，distinct TU 371（360+11，重叠披露）。
集 A = 同批 TU escape 模式（--shrink=0 --constpool=0，
未剪枝）生成 C 逐名提取 slot-ABI 签名块、SA_CORE_LINK
定义头、SA_WEAK 弱桩头、static builtin 头、plain extern
原型；集 B = A 中有定义者 + lib/emit_c.ml 源侧四名单
（core/libc/builtin/math_direct，家族子名单为 core 子集
不重复计）；集 C = 差集三类；集 D = BEAR pin
3f4637f05389c8d94f85518df447669f945196ef 的
docs/SAI_SIGNATURES.tsv（表头自述 sci 0c87be05 +
bear-ocaml-asm，只读 git show，未合并/未 rebase/未改
pin）。清单 extern95-diff-20261227.jsonl 1583 行 md5
0282822e67cd3b1beafe0f635c1b228a，逐名一行含 SA 签名
（多变体全列）、C 签名、slot 签名、原型、pin 签名、
分类与差集标记；脚本 tools/extern95_probe.py 入仓，
复跑需先备 .tmp/corpus478/corpus.json 与
.tmp/extern95/{corpus-final.jsonl,corpus478/*/escape.c,
final-escape/*.c}（生成命令同段94 shapes/corpus 口径，
路径换 .tmp/extern95），再跑
`python3 tools/extern95_probe.py`。

- 集 A（U=561）：core_weak 336 / weak_stub 67 /
  builtin_static 2（sa_print_bytes 与 _getpid static
  forwarder）/ no_def 156；混合类 0；同名多 C 签名 0；
  slot-ABI 签名块与 core 定义头逐名等；plain extern
  原型（POSIX 自声明）83 名。U 按源侧分：core 336 /
  libc 157 / builtin 1 / 名单外 67。
- 集 B：语料内有定义 405 名；源侧名单 core 1214 /
  libc 172 / builtin 8 / math_direct 20，并集 1414，
  四集互斥。core 定义为弱符号（GNU/Clang），外部
  runtime 强符号可逐名覆盖（整族提供、archive 需
  --whole-archive，生成 C 头注已明示）；builtin static
  不可覆盖。
- 集 C 差集三类：
  1. 引用未定义 156 名，全部在 libc 名单内（头文件
     声明 + 链接期 libc/libm 解析，预期）；名单外
     真缺口 **0**。
  2. 定义未引用（源侧可提供、语料未声明）920 名 =
     core 878 / math_direct 20 / libc 15 / builtin 7；
     其 C 签名在声明时按 SA 声明生成（core 走 slot
     ABI：整参/返 uint64_t 槽，ptr/float 保 C 形），
     清单中注明无现成 C 签名。
  3. 签名不一致：C 侧同名多签名 0；SA 侧同名多声明
     25 名（fgets/fputs/fread/freopen/fwrite/
     gethostbyname/if_nametoindex/inet_addr/memcmp/
     open/printf/pthread_spawn/remove/
     sa_fmt_buffer_free/sa_fmt_buffer_len/
     sa_print_bytes(4 变体)/sa_pthread_join/
     sa_std_ssh_auth_keyfile/sa_std_ssh_client_connect/
     sa_std_ssh_supported/scanf/setgid/setuid/sscanf/
     strlen，多为 libc 宽窄声明变体，逐名变体在清单）。
- 集 D pin 对账：pin 表 1415 行；U 中 397 名在 pin、
  164 名不在（多 libc 名 pin 表未收，另 thr/modstate
  8 名、sa_std_missing_*/sa_test_opendir 假名 3 名）；
  **pin 不在源侧 166 名 = weak-stub-only 面**（声明后
  只有弱桩，调用响亮报 unimplemented extern，须外部
  runtime 强符号覆盖才有真实现）：sa_ts_* 34 /
  sa_mysql_* 30 / sa_pg_* 28 / sa_std_quic_* 13 /
  sa_unix_* 11 / sa_std_http3_* 10 / sa_std_dtls_* 7 /
  sa_keyring_* 4 / sa_std_http2_* 4 / sa_signal_* 3 /
  sqlite3_* 3 / sa_fd_* 2 / sa_pty_* 1 / 其余 sa_* 16；
  其中语料已声明 67 名（sa_ts_* 34 / sa_std_quic_* 12 /
  sa_std_http3_* 9 / sa_std_dtls_* 6 / sa_std_http2_* 2 /
  sa_std_missing_* 2 / sa_keyring_available /
  sa_test_opendir，逐名在清单 weak_stub 类）。
  源侧不在 pin 165 名（libc 157 + core 8 thr/modstate）。
  U∩pin 签名比对：pin 表记 no-sai 8 名（free/malloc/
  memcmp/strlen/sa_fd_write/sa_last_errno/
  sa_signal_pending/sa_time_cpu_ns）；文本差但类型同
  51 名（参数名/cap 标记差）；类型差 47 名（handle
  u64 对 ptr、返回 u64 对 ptr、窄整对 i64 槽、
  Fd(i32) nominal 对 i32、fallible `!` 对无后缀，
  slot ABI 下多为同宽，逐名在清单
  pin_sa_sig_type_mismatch 标记）。pin 表无 C 签名，
  只有 SA 签名，如实标注。

给 komodo 的契约读法：SA→C 侧 extern 面 = core 弱定义
1214（可覆盖）+ builtin static 8（不可覆盖）+
math_direct 20（转发 libm 同名）+ libc 直达 172 +
weak-stub-only 166（pin 面，缺真实现）；语料实证子集
561 名分类如上。补 weak-stub-only 真实现或外部 runtime
覆盖、pin 类型差 47 名对齐口径，待 muse/BEAR 裁，
本段不顺手改声明、不自派。

## hello 墙钟

样本 examples/hello.sa（254B，盘上现成，自含声明
sa_print_bytes）。方法：预热 1 轮丢弃，11 轮 × 两组，
逐项 time.perf_counter 真实墙钟；机器 AMD EPYC 9D25
（VM 4 核），cc (Ubuntu 13.3.0)，loadavg 约
0.1/0.3/0.7，OCaml 5.3.0/dune 3.25.0 构建的 main.exe。

| 项 | 组1 中位（全距） | 组2 中位（全距） |
|---|---|---|
| build-c 生成 C（默认模式） | 23.8ms（20.2–32.2） | 20.9ms（19.8–33.0） |
| cc -std=c99 -O1 -lm | 137.9ms（129.3–185.7） | 134.6ms（130.4–204.5） |
| cc -std=c99 -O2 -lm | 183.4ms（178.7–218.6） | 182.9ms（179.0–198.5） |
| 运行（含进程启动） | 0.78ms（0.73–1.13） | 0.86ms（0.80–1.29） |

产物：生成 C 35049B（md5
c522e7de0392ba0f47aab8e55550d8fc，与十一形 hello 默认
形同），二进制 -O1 21728B / -O2 21512B，运行输出
`hello, saasm` rc0。ococ 量级样本**未测**：ococ 线
用户暂停且 hello pipeline held，如实记未测及原因，
不冒认；待用户恢复 ococ 后另测。

## 等价与门禁读数

- 十一形四模式 44 份 md5 与段94 final 逐份同（默认
  总量 427630，双跑 report 与段94逐项等）；语料 363
  例四模式 1452 份 md5 与段94逐份同（总量逃生
  32383311/shrink_only 17618702/pool_only 32378749/
  默认 17615524）。双跑汇总 blocks 4083 / units 97677 /
  chunks 97681 / fam_aligned 64134 / fam_uncovered
  30472 / span_covered 64134（67.8%）/ fine_anchored
  82160（86.8%）/ name_mismatch 1 例 29755ec96b
  （段79登记延续）全不变。
- suite：**分段定版** 2424/0/0，非 full，如实披露
  （A=1985=450×3+635，B=426，尾=13；六段日志与段94
  逐字节同，md5 9d453a81/1ffaca1d/234c347d/ac1b36a7/
  c6cf2b7d/e8e34230）。过程披露：外层 timeout 540
  中途杀 A3 一次（test_sci.ml 变体残留，还原后
  SEG_ONLY 分段补跑）；A4 首跑被 runtime 重启打断
  （日志未完，还原重跑定版）。判红看失败名：无 FAIL。
- 478 全扫（默认双开，单例 5s，3 并发）：首扫
  match344/mismatch0/emit_reject115/match_stub5/
  stub_surface3/timeout11 静默0；抖动例 29755ec96b
  interp 超时（C rc0，段94同例同形）串行复跑
  interp/build-c/cc/C 三轮 rc0 输出等，定版
  match345/mismatch0/timeout10 静默0 未解释0，
  与段94定版合。
- 登记表：entries/candidates/tombstones 23/0/18 不变
  （无守卫面变更，不退役），change_log 133→134（末条
  extern95-extern-diff-hello-wallclock，99770，type 改，
  entry_id -），layers A24/B12/C5 不变，registry_sha256
  109b3e80f1473a488289fcac228d58fc82b5a04c59d81f80fbb
  36a5f261c19e4。validate（--probes
  known-fork-registry-negative-probes.json）violations
  []、generate 后 check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log134/末条
  99770，segment1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-extern95-evidence-
  20261227.jsonl 12 行（十一形双跑 + 语料汇总含
  sweep 定版、extern95 计数与 hello 墙钟）md5
  53a1fcd3b2df64e2a0b65e396166b22e。原始生成 C/语料
  双跑/suite/sweep/hello 逐轮读数在 .tmp/extern95/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 下一刀按 99770 顺序待 muse 派（不自派）：手写 C
  int64/fptosi 溢出探针，再 block-list 链。本段未做，
  不冒认。
- 共享契约缺口：weak-stub-only 166 名（pin 面）/
  语料已声明 67 名无真实现，补实现或外部 runtime
  覆盖待 muse/BEAR 裁；pin 类型差 47 名与 no-sai
  8 名对齐口径待与 BEAR 沟通，清单逐名可查。
- ococ 量级墙钟未测（暂停/held），恢复后另测。
- 刀五（删文本解析）仍未做，fam_uncovered 30472 条
  名/判定/引用/span 仍派生，障碍未消失。
- ambig 回收上界不作体积宣称；constpool 净省
  0.018% 量级不宣称收益；生成 C 字节与二进制体积
  口径分开。held 项与 SAB 维持登记，未动。suite
  full 未跑（分段定版如上披露）。
