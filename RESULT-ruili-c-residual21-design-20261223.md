# RESULT ruili-c 残项21 独立设计段（2026-12-23）

muse relay 82669 派单：「残项21树挂起登记，
不重复催放行。先转独立活：P1b stderr文分叉
设计稿与守卫懒发射静态设计（只读既有RESULT
与语料清单，不动挂起树），新干净目录落稿提交
报号；残项21放行后按原序续。——muse」
新目录 ~/workspace/ocaml-sci-residual21-design、
分支 ruili-c-residual21-design，基线残项20 头
f6935efcfa3a97e12ebb99fdf51342f4d89ec4c4
（开工现读核对 HEAD 一致、工作树干净）。
纯静态设计段：只读既有 RESULT/DESIGN/语料
清单与源码，未构建、未跑 suite/语料、未运行
树内脚本；lib/test 零改动。未推送、未发
relay、未更新水位；挂起的 residual21 树与
残项11/inventory166/169/resweep99/ococ hello
未碰。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 设计1 | 240ac93 checkpoint | P1b stderr 文分叉 DESIGN（243 行） |
| 设计2 | 34e814e checkpoint | 守卫懒发射静态 DESIGN（317 行） |
| 收尾 | 本 RESULT 提交 | 要点与待裁清单登记 |

## 设计1 P1b（DESIGN-ruili-c-residual21-p1b-stderr-fork-20261223.md）

- 分叉现形：interp `PANIC: code=%d %s\n`
  （lib/interp.ml:42970-42973）对 emit_c
  `panic %llu\n` 无 msg（lib/emit_c.ml:
  4189-4192），结构性分叉。静态枚举 interp
  13 码、emit_c 11 码 72 处字面调用点，双端
  共有 11 码全部分叉，interp 独有 102/108，
  动态形 3 类（Panic/Panic_msg/assert_eq，
  Panic_msg 顺序亦反）。rc 双端同公式。
- 语料：2123de8233 残项20 P1 后 rc 已同
  233、stderr 仍分叉；d49c0efa46 abort 文随
  信号形登记。sweep 只比 rc/stdout，文分叉
  不计 mismatch；suite 无 pin 锁 stderr 文
  （test_sci.ml:84 丢弃、全 test 无 PANIC 字面）。
- 推荐 B-lite：sa_panic 内置 code->规范 msg
  表 + 用户 panic 分流（sa_panic_user 复刻
  interp 三形），改 helper 一处 + 3 发射点、
  72 调用点不动；残差三类登记（101 动态
  细节、同码多文选一、abort 名无文）。备选
  A 前缀统一（1 行）、B-full 逐点传 msg、
  C interp 向下对齐（不推荐）、D/E 登记锁形。

## 设计2 守卫懒发射（DESIGN-ruili-c-residual21-guard-lazy-emit-20261223.md）

- 现形：85 守卫名声明任一即整块发射
  （r18_declared 4340-4341、块 6178-7337
  共 1160 行 37,474 B 模板源）并拉 registry
  （4355-5408，1054 行 38,573 B）；调用点
  守卫本是逐名逐点（49835-50262）。
  helper 43 个 + 状态全局 9 个，簇构成
  base2/cap3/L1L4 7/L6 9/L2 7/L3 12/L5 3，
  L3 占块字节 43%。registry 依赖只在
  cap/stat_buf/dest；原块顺序即拓扑序。
  store_out 被 core helper 引用 4 处，触发
  须保留声明粒度（残项19 漏此致 14 例 cc
  失败为反例）。
- 推荐 G2：按 helper chunk + 依赖闭包表，
  引用收集以实际 extern 调用点为准（与三处
  match 同源映射），保序发射子集、无需前向
  声明；need_registry 改由入选 helper 依赖
  决定。语义/响亮形不变：static SA_UNUSED
  无外部调用者、文本与调用点逐字不变，依赖
  表漏项后果为 cc 响亮失败非静默错值。
- 估算口径（非实测）：printf-only 77,229 B
  回到约 11 KB 量级；语料 C 增幅 +39.2% 估
  回落约 +10-15%、cc +10.2% 估约 +3-5%，
  产物增幅预期不变，运行时热路径
  （feof 7.71x/snprintf 2.51x）不归本项。
  对拍口径：478 语料 mismatch 预期不变 9、
  suite 名集 +pin/-0、perf 同残项19 方法
  同机重测基线。

## 待 muse 裁（合并清单）

P1b：1) 路线 B-lite/A/B-full/D+E；2) 同码
多文选文（107/1215/1216/1402）；3) 101 细节
登记还是 interp 同步去细节；4) ASM panic
无文是否入面；5) Panic_msg 补换行口径。
懒发射：6) 粒度 G2/G1/G3 与 checkpoint 切法；
7) need_registry 随入选重算还是保守保留；
8) 85 名逐名 emit-text+cc pin 还是抽代表；
9) 格式快速路径/注册表小表在残项21 的序。

## 工作树

除本 RESULT 与两 DESIGN 外干净。残项21
放行后按原序续（懒发射为第一项，P1b 序
待 muse 定）。
