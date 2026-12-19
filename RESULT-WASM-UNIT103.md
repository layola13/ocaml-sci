# RESULT-WASM-UNIT103 — 双瘦身命令落地 sa_check + sa_wasm

Muse DM 67257 裁决落地（接续 unit102 定价试形；
契约项 export/import 名缩短与 memory64 不动）。
基线远端 06cf581a（unit102 收官）。

## 落地形态（103a，远端 55ab404f）

- `bin/cli_common.ml`：瘦身双命令共享 CLI 核心，
  镜像 main.ml 对应面——GC minor_heap_size 1M
  words（OCAMLRUNPARAM 优先，unit101b）、--json
  结构化诊断、--fn-size-warn/error 守卫旗、
  SA_PROFILE 阶段计时、trap 打印、退出码。
  刻意不引用 Interp/Emit_asm/Emit_js/Emit_llvm
  （连异常模式都会把模块链回）。
- `bin/sa_check.ml`：check 面（--emit-sab /
  --dump-ir），与 `sa check` 输出/诊断/退出码
  全同；未知命令 rc2 并指引 full sa。
- `bin/sa_wasm.ml`：check + build-wasm 面，
  发射与 full 逐字节同。
- `bin/dune`：新增 executables stanza
  （public_names sa_check sa_wasm，同 sci 库；
  modules 字段显式，cli_common 只归瘦身双
  main）。full sa（main.ml）未动，全命令面
  不变。

## 体积与计时（103b，交错 A/B 中位 21 次）

| | full sa | sa_check | sa_wasm |
|---|---|---|---|
| 体积 | 24,194,296B | 2,375,392B（-90.2%） | 3,036,944B（-87.5%） |
| help | 16.3ms | 2.7ms | 2.7ms |
| hello check | 16.5ms | 3.3ms | 3.4ms |
| string_index check | 75.0ms | 60.4ms | 60.8ms |
| 963 check | 96.7ms | 83.1ms | 84.3ms |
| string_index build-wasm | 158.2ms | — | 143.0ms |
| 963 build-wasm | 100.0ms | — | 86.9ms |

体积略高于 unit102 试形（2.33/2.99MB），差额
为完整 CLI 面（--json/守卫旗/profile/dump-ir）。
每进程启动地板 14.5→~1.5ms；423 输入 check
墙钟 startup 占 ~82%（unit101a），普查量级
1942 进程串行口径省 ~25s。

## 验证（103b）

- examples 180 全量对拍：sa_check vs full
  check 的 stdout+stderr+rc 0 diff；sa_wasm
  vs full build-wasm 发射逐字节同 0 diff
  （总发射 653,595B）。
- 冒烟：--json 输出同、不存在文件 rc1、
  未知命令 rc2、--fn-size-error 0 rc2。
- test_wasm 76/76；缺口审计 missing 0
  （1347/1347）；普查复跑 1942/1942 pass。

契约项 export/import 名缩短与 memory64
全程未动，仍等 Muse 裁决。
