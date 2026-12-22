# RESULT ruili-c 残项3 demos 语料落点最小面段 2026-12-22

muse relay 80377 裁定「残项2入账，续派残项3同口径最小面」。
最小面 = support 66 预期陷阱集入扫，不扩 rosetta/js/c/compare
970 面，未入扫面保持登记。基线残项2头
`171a3cb3b1ed6598a9d2e777e63fdde033265def`（suite 1262/0），
隔离 worktree `~/workspace/ocaml-sci-residual3` 分支
`ruili-c-residual3`，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/主树/远程 ruili-c/
inventory166/169/resweep99/ococ hello。本段无仓代码改动，
纯语料落点 + 脚本 + 本 RESULT。

## 语料锚与落点

sci 远程 main 现行头经 GitHub API 只读回读仍
`c0dd0c13de8344b374ed9a2b346588a8d481f4b6`，与 2026-12-19
评估锚（RESULT-ruili-c-demos-eval-20261219.md，原始读数
`~/workspace/ocaml-sci-tmp/demos-eval/{tree.json,main-ref.json}`）
一致，语料锚定此 commit。只取最小面所需：demos/support
66 个 .sa（唯一 blob 65，forbidden_property_chain 与
forbidden_syntax 同 blob）+ 其 @import 传递闭包 sa_std
125 文件 1,833,956 B，逐 blob 以 git sha1 校验与 tree.json
登记一致，零缺失。落本机只读副本
`~/workspace/ocaml-sci-tmp/residual3-corpus/`（193 文件
2.5 MB，含 demos/support + sa_std 子集），不整仓克隆。
SA_STD_PATH 指语料根。

## 入扫口径

脚本 `~/workspace/ocaml-sci-tmp/sweep_support.py`
（md5 `bb9a7304be2f0e89df364cbb3b69983b`，沿 sweep.py 在
tmp 非仓内惯例，故不入仓 tools/）：枚举 support *.sa、
内容 md5 去重（65 唯一执行、重复路径映射同记录）、
interp（sa run）vs emit_c（sa build-c + cc -std=c99 -O1
-lm + 运行）差分、stdin DEVNULL、单例超时 5s、4 线程。
support 为预期陷阱集，分类单列不混 match 率：both_reject
（双端同拒并比错误码）/ match（双端同 rc 同 stdout，
rc≠0 即同 trap 码）/ mismatch / interp_reject_only /
emit_reject_only / stub_surface / cc_fail / timeout。
探针先行验证口径（panic_code 双端 rc227、borrow_conflict
双端 BorrowConflict、sys_exit_300 双端 rc44）后全跑。
原始记录 `~/workspace/ocaml-sci-tmp/residual3-sweep/support-sweep.jsonl`。

## 分类读数（66 文件口径）

5s 口径首跑：both_reject 30、match 27、timeout 6、
interp_reject_only 1、cc_fail 2；mismatch 0、
emit_reject_only 0、stub_surface 0。

timeout 6 例逐个串行复核（放宽至 20–90s）全部双端
同 rc 同 stdout，属 flatten 成本而非分叉：hashmap_probe
interp 8.60s/build-c 7.29s、hashset_probe 8.50/8.49s
（串行仍超 5s）、macro_core 21.2/21.8s（sa_core 闭包，
sys 时间占大头）、mutex_probe 3.62/3.12s、mpsc_probe
2.55/2.33s、time_probe 2.30/2.32s（后三例仅 4 线程
争用下超 5s）。复核口径终局：**both_reject 30（29 唯一，
错误码双端全同）、match 33、interp_reject_only 1、
cc_fail 2，mismatch 0，合法程序静默错值 0**。

非干净类逐个登记：

- interp_reject_only 1：jsh_reject_ctor_ns，interp 响亮拒
  `error[Runtime]: unknown extern 'bad_ctor'`，C 端弱桩
  `unimplemented extern bad_ctor` rc1。双端皆响亮拒、
  机制不同，预期陷阱实质满足，登记非缺陷。
- cc_fail 2：dts_probe_types、dts_probe_v128，无 @main
  库形（--emit-dts 负探针），interp 响亮拒
  `no @main function found`，build-c 发无 main 库 C，
  链接 undefined reference to main。语料形，与残项
  scanf no-main 库形同族，登记非 emit_c 缺陷。
- match 内探针自报失败双端一致：pthread_vtable_store
  rc1 `error`、sys_runtime_probe rc1 `fail`、
  sys_argc_only rc1、jstask_send_on_closed rc237、
  panic_code rc227、panic_msg_probe rc151（同 trap 码）。
- default_immutable_write 双端同接受 rc0（名实登记，
  双端一致非分叉）。
- flatten 成本登记：sa_std 大闭包单例 flatten 8–22s/端
  （macro_print 首跑冷缓存 6.9s、热后 0.29s），5s 口径
  下入扫大面（rosetta）须预热 + 分片或放宽单例时限，
  性能面登记，本段不修。

## 未入扫面与残项口径

rosetta main 970、js/c 非重复增量、compare 42 保持登记
未入扫，扩面待 muse 另裁（分片定价见 demos-eval）。
残项3最小面闭合：残项 17→16（demos 语料落点由
「待裁未入扫」转为「support 已入扫、大面登记」，
sweep 覆盖面残项 #17 的 demos 部分同步收窄，变量拼接
内嵌程序部分仍登记）。

## 全量与产物

全量 **1262 passed; 0 failed; 0 skipped**（本段现跑
438s，基线不变，无失败名，suite 残留已删未提交，
工作树干净）。本 RESULT 单提交收尾，bundle
`~/workspace/ocaml-sci-residual3.bundle`（prerequisite
171a3cb，沿残项2 bundle 链式口径）。

代推请求：请父级核推分支 `ruili-c-residual3` 本头并回读
（本段未自行推送、未发 relay）。
