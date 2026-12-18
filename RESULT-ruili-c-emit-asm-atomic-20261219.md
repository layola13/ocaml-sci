# RESULT ruili-c emit_asm atomic 修复段 2026-12-19

基线：ruili-c 头 `443ec7362ac12fde76b14e8bb7e919a5d331aab7`
（已推送远程，全量 786/1 tls flaky），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按 muse 65008 裁定走）。先读了 emit_asm 分叉评估 RESULT 全文。
muse 65008 顺序第四：atomic 窄型 + ordering/lock/mfence。

## 实现（lib/emit_asm.ml +137/-57）

- 窄型宽度化：全部 atomic 形按 ty 宽度发指令（byte/word/dword/
  qword 子寄存器），旧值按解释器 mem_load 口径扩展（有符号
  movsx/movsxd、无符号 movzx/零扩展）。此前 rmw 全程 qword
  读写，i32 -1 当 0x00000000ffffffff 比较/回旧值（静默错值），
  且会踩邻字节。
- rmw add/sub：`lock xadd`（sub 先 neg 操作数）；xchg：`xchg`
  （内存形隐含 lock）；and/or/xor/min/max/umin/umax：
  `lock cmpxchg` 循环，旧值精确。min/max 保持解释器口径：
  全 64 位操作数与 ty 扩展现值比较、写回截断（i32 格 10
  min 4294967301 仍 10）。
- cmpxchg：`lock cmpxchg` 宽度形，只比低 ty 位（解释器
  width-mask 等值口径）；rax 旧值扩展，ok 由 sete 取 ZF
  （扩展指令不扰 flags）。
- ordering 落点（x86 TSO）：atomic_load 普通 mov（acquire/
  seq_cst 够格，release/acq_rel 按 emit_c load_order 强化
  seq_cst 同指令）；atomic_store seq_cst 及 acquire/acq_rel
  强化形改 `xchg`（隐含 lock + 排空 store buffer），relaxed/
  release 保持普通 mov；fence 仅 seq_cst/无参发 mfence，
  acquire/release/acq_rel/relaxed 为注释 no-op（此前一律
  mfence）；locked rmw/cmpxchg 本身全屏障，覆盖各 ordering。
- 文件头注释同步更新（原「atomics plain non-locked」失效）。

## 探针与全量

新探针：asm e2e 四例 + asm 文本断言一例，期望先手工核
解释器与 build-c 双端一致（四例均 ok rc0），scratch
`~/workspace/ocaml-sci-tmp/emit-asm-atomic/`。

- `atomic_narrow_rmw`：i32 -1 add、u8 255 add + 邻字节
  guard、i32 and/or、i16 xor、i32 xchg/sub，旧值扩展与
  写回截断 15 臂。
- `atomic_narrow_minmax`：i32 -1 max 5、i32/u32 大操作数
  min/umin 不截断比较、i8 max、u8 umax、i64 umin 对照 12 臂。
- `atomic_cmpxchg_narrow`：i32 成功/失败 ok 旗 + 旧值、
  u8 成功 + guard 10 臂（对照形，fail-before 已绿）。
- `atomic_ordering_asm`：seq_cst store/load、acq_rel rmw、
  fence 三形、acquire store/release load 强化、seq_cst
  cmpxchg 6 臂（功能对照形）。
- 文本断言：生成 asm 含 lock xadd、lock cmpxchg、xchg，
  且 acquire+seq_cst 双 fence 只出一条 mfence。
- fail-before 全量：**789 passed; 3 failed; 0 skipped**，
  恰三新探针（文本断言 + narrow_rmw + narrow_minmax，
  code=1 err），无 flaky；cmpxchg/ordering 两对照绿。
- 手工 pass-after：四例 asm 均 ok rc0；ordering 生成文本
  实证 xchg seq_cst store、lock xadd、单 mfence、
  lock cmpxchg。
- pass-after 全量：**792 passed; 0 failed; 0 skipped**，
  无失败名（总数 792 = 基线 787 + 五新探针；tls 本轮绿）。
  suite 残留已删未提交。

## 残差

- emit_asm 余 printf variadic 一项（muse 65008 顺序第五）；
  pty 已销登记。
- 多线程差分无 harness：原子性由 lock 指令文本 + 单线程
  窄型值钉住，竞态行为未实测（评估口径）。
- recv sentinel 待裁不变（63269）；未知指针洞 B 暂缓、
  AGENTS.md deferred 未变；剩余 stub 209 名全已裁集。
