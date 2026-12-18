# RESULT ruili-c abort C hybrid (2026-12-18)

基线：`ruili-c` 头 `3ee26d3fce2958c68973c45c29a85edfbd75c244`
（已推送远程，全量 740 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。已读仓
AGENTS.md（C deferred 与派工冲突，按派工走，未改）。
先读评估 RESULT 全文（`RESULT-ruili-c-abort-sentinel-eval-20261218.md`，
建议 C hybrid）；muse 63932 裁定 C：未知/arity exit(1) +
已裁族保 sentinel。前置 fd/parse_float 镜像已毕，剩余
stub 209 名全已裁集。

## 提交链

- checkpoint `25bc629182af209ba85e4ada638ade706f1e750b`
  （探针入 test_sci，+111/-22）
- 实现 `27f656ed9a162829c5d13fc71ea56986b7ea77c4`
  （lib/emit_c.ml +54/-15）
- pedantic pin 修正 `db261661393c6205065137d090609ad00f296a13`
  （test/test_sci.ml +4/-2）
- 本 RESULT 提交收尾（新头见报告）

## 实现清单

- 顶层 `ruled_stub_prefixes` 12 前缀 + `ruled_stub_name`
  分类器（lib/emit_c.ml，libc_externs 后）：
  `sa_std_tls_`、`sa_std_ssh_`、`sa_std_quic_`、
  `sa_std_http3_`、`sa_std_dtls_`、`sa_std_http2_`、
  `sa_std_ws_`、`sa_mysql_`、`sa_pg_`、`sqlite3_`、
  `sa_ts_`、`sa_keyring_`。209 剩余 stub 名逐名核
  （评估 classification.json 去 fd/parse_float 4 名）
  全带其一。
- `emit_weak_stub ~fatal`：诊断行后 fatal 形 emit
  `exit(1);`（stdlib.h 已在 preamble，rc 对齐解释器
  trap 且 flush stdio；非 void 函数 exit 后无 return，
  cc 知 noreturn，pedantic 干净）；非 fatal 形保哨兵
  表（signed -1、unsigned/ptr/float 0、fallible
  status 1、void 继续）。
- 调用点 fatal 判定：core/math 名到达 stub 即 arity
  回落（emit_core 已拒），fatal 优先于前缀（已裁
  前缀内的 core 名如 sa_std_ws_frame_parse 少参亦
  exit）；其余名非已裁前缀 fatal、已裁前缀 sentinel。
  builtin/libc 名不入 stub，序不变；强符号直链仍覆盖
  两种 stub 形（weak 定义不变）。
- 注释同步三处：文件头 stub 段（旧 1271/1300 计数
  更正为 209/1375）、extern linking 段、分类器段。

## 探针与读数

期望先手工核解释器（staging
`~/workspace/ocaml-sci-tmp/abort-hybrid/`）：unknown
形 interp 先 print ok 后 trap exit 1，C 现状 ok/ok
exit 0；arity sa_fmt_i64() interp missing argument
exit 1，C 现状 ok exit 0；ruled 五名（tls supported/
ts/keyring/mysql supported/sqlite3_step）interp 成功
形 err exit 1（哨兵和 72 不成立），C 现状 ok exit 0
——已裁族哨兵分叉既定，不声称整探针干净差分。

- 8 pin 翻转期望 exit 1 无 stdout：extern_weak_stub、
  extern_variadic_stub、printf_variadic_stub_float、
  stub_void_continues、stub_unsigned_zero、
  stub_ptr_null、stub_float_zero、
  stub_core_arity_fallback。extern_fallible_stub 原
  exit 1 不翻；stub_capability_http2_supported、
  stub_e_ts 保 sentinel 不翻。
- 新例 5 + emit-text 1：hybrid_unknown_after_print
  （先 print ok，exit 1，stdout 恰 "ok\n"，不续行）、
  hybrid_arity_math（sa_math_sqrt 少参 exit 1）、
  hybrid_ruled_sentinel（五名哨兵和 72，out 槽 77
  不动，ok）、hybrid_ruled_prefix_unknown
  （sa_std_tls_foo 未知拼写仍 sentinel -1，前缀漂移
  钉）、hybrid_strong_override（runtime 强符号覆盖
  fatal stub 返 42，ok）、emit-text check
  "emit_c hybrid stub exit"（未知/arity stub 诊断后
  exit(1)，已裁 stub 诊断后 return -1）。
- fail-before 全量：**735 passed; 11 failed;
  0 skipped**，恰 8 翻转 pin + hybrid_unknown_after_
  print + hybrid_arity_math + emit-text，无 flaky；
  ruled/prefix/override 三例现状 pass 符合预测。
- 手工 pass-after：build-c 三探针
  `cc -std=c99 -pedantic-errors -Wall -Wextra` 干净，
  unknown ok 后 exit 1、arity exit 1、ruled ok
  exit 0；ASan/UBSan（detect_leaks=0）unknown
  exit 1 干净。
- pass-after 首跑 **745 passed; 1 failed**：唯一
  `emit_c gnu_pedantic_weak`（未知 my_ext 查哨兵
  -1，hybrid 下 exit 1）——评估预告的其余翻转实测
  第 9 例。例意是 pedantic weak 形，改已裁前缀
  sa_std_tls_foo 保哨兵期望（手工 pedantic 核 ok
  exit 0），修正提交 db26166。
- pass-after 复跑 **746 passed; 0 failed; 0 skipped**，
  无失败名（总例 746 = 基线 740 + 新例 5 +
  emit-text 1）。

## 残差

- 前缀漂移：已裁前缀内未知拼写名仍 sentinel vs
  解释器 trap，探针钉住登记；新已裁族须加前缀表，
  漏加则该族名 exit(1)（响亮失败，非静默算错）。
- custom runtime 名未链 runtime 时由降级恢复变
  exit 1，裁定严格性本意；归档 runtime 成员不拉取
  时未知/arity 名同 exit，已裁名仍哨兵恢复（既有
  登记形不变）。
- 非 GNU 无 weak 时 stub 强定义 duplicate 链接失败
  形不变（评估实测登记）。
- recv/read cap sentinel 待裁不变（63269），const
  recv 目标定价登记；未知指针洞、AGENTS.md
  deferred、emit_asm 分叉未变；剩余 stub 209 名全
  已裁强符号/不镜像集（tls/ssh/quic/db + C/ts/
  keyring）。

代推请求：请主会话自 `3ee26d3` 增量推送本头并回读
（本段未自行推送）。
