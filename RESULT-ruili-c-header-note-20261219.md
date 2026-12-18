# RESULT ruili-c 头注段 2026-12-19

基线 ruili-c 头 `37b497679d0b775518e2b941deae2c680e5cb048`
（已推送远程，全量 843/1 pty flaky），本机
`~/workspace/ocaml-sci`，工作树干净，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace，未连 25027，未碰
SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工
走）。先读残差收尾评估 RESULT，执行其建议 2
（backing+无 main 头注，约 3–6 行）。

## 实现

生成 C 头注（runtime override 块后，无条件 emit）新增
const backing 段：大 repeat @const 住可写 BSS 一次填充
（小 const .rodata），backing 可写但裸写未定义、checked
访问走 const shadow；无 @main 非 GNU 无 constructor
填充，裸读大 const 前须先经 SA 调用/registry 路径，
否则读零。不改语义，仅明示两分叉面。

## 探针与全量

新探针 `emit_c const backing header note`（pure_c 文本
断言六短语）。

- fail-before 全量 **844 passed; 1 failed; 0 skipped**，
  唯一失败恰新探针，无 flaky。
- 实现后首跑探针仍红：短语跨头注换行（探针设计误），
  手工 build-c 实证头注在盘，探针短语改行内形。
- pass-after 全量 **844 passed; 1 failed; 0 skipped**，
  唯一 `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（845 = 基线 844 + 新探针；suite 残留已删
  未提交）。

## 残差

- AGENTS B 归属、unknown B 支持面待 muse 裁；
  recv sentinel 待裁不变（63269）；剩余 stub 209 名
  全已裁集。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
