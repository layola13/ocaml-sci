# RESULT ruili-c 残差收尾评估段 2026-12-19

只读评估，无代码改动。基线 ruili-c 头
`8cf1e190ca39abea3133ee104896372b1ea233e4`（已推送远程，
全量 844/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按派工走）。merge A、repeat 上限、repeat C 已关闭
（resweep19 match 117），本段收尾四项：unknown B、
AGENTS B、大 repeat backing、无 main TU。探针 scratch
`~/workspace/ocaml-sci-tmp/residual-close-eval/`。

## 总览表

| # | 残差 | 性质 | 定价 | 建议 |
|---|---|---|---|---|
| 1 | AGENTS B | 文档失实 | 6–10 行 | 裁 B 定归属，先行 |
| 2 | 大 repeat backing 可写 | 裸写分叉 | 保 0 / 头注 3 行 / mprotect 20–40 行 | 保登记+头注 |
| 3 | 无 main 非 GNU TU 裸读 | 静默零值 | 保 0 / 头注 3 行 / 导出 init 5 行 | 与 2 同头注 |
| 4 | unknown B | 越界/崩溃分叉 | 150–250 行生成 C | 暂缓待支持面裁 |

## 1. AGENTS B

现状未动（本段重读原文）：方向「只做 x86-64 ASM，
C 暂不处理」、测试数 89、命令表无 build-c、施工顺序
三阶段。盘上事实已再变：build-c 现行（bin/main.ml
命令表含 build-c/build-js/build-ll/build-wasm）、
suite 844、resweep19 226 程序 match 117、emit_asm
merge A 已关闭。冲突四处同 agents-global 评估 §1，
每段 RESULT 续登记冲突税。B 最小修订 6–10 行措辞
已拟（该 RESULT），仅测试数建议改「800+ 项（以
test_sci 尾行读数为准）」防再 stale。属文档非语义，
归属未授权 ruili。建议 muse 裁 B 并定归属，四项中
唯一零风险消除登记税项，先行；全文重写仍需 bear
确认 ASM 线现状。

## 2. 大 repeat backing 可写

新探针 backing_big/small（repeat:8192/16 of 'B'，
extern memset(&X,88,1) 后 load 首字节判 88）：

| 形 | 解释器 | C | asm |
|---|---|---|---|
| big 8192 | rc0（88） | rc0（88，BSS 落盘） | segfault 139 |
| small 16 | rc0（88） | segfault 139（.rodata） | segfault 139 |

checked store 仍走 const shadow（repeat C 登记），
分叉面仅裸 libc 写：C 大形静默改 const 内容且后续
checked load 读到新值（shadow 未覆盖裸写），小形/
asm 崩、解释器接受。合法 SA 程序经 referee 不产生
裸写面（须手写 extern memset 指向 const）。
定价：A 保登记 0；B 生成头注加一行明示大 repeat
backing 可写、裸写未定义，约 3 行 emit_c；
C fill 后 mprotect 只读对齐 .rodata，约 20–40 行
且 Windows VirtualProtect 分叉、页对齐浪费；
D 阈值上调只缩面不根治。建议 A+B，与 §3 同头注
小段；C 不值。

## 3. 无 main 非 GNU TU 裸读

新探针 nomain（无 @main，@get_byte load repeat:8192
首字节；harness #include 生成 C，裸读 sa_const_BIG[0]
后调 sa_get_byte 再裸读）：

- GNU 原样：bare=66 call=66 bare2=66（constructor
  已填充）。
- 非 GNU 模拟（删 constructor 行，余同）：bare=0
  call=66 bare2=66。checked 路径经 registry init
  自愈，裸 libc 指针直读在首次 SA 调用前静默零值。
- 有 main 时 wrapper 填充，非 GNU 亦无此面。

定价：A 保登记 0；B 头注明示无 main 非 GNU TU
须先经 SA 调用/registry 路径，约 3 行，与 §2 同段；
C 导出非 static init 入口供宿主调用，约 5 行但新增
符号面（保留名/override 口径须一并裁）；
D MSVC .CRT$XCU 段构造器，约 30–60 行且本机无
MSVC 未验。建议 A+B；宿主嵌入面若裁支持再议 C。

## 4. unknown B

复核未变：before_base 旧探针重跑解释器 PANIC 101
exit 229、C segfault 139；语料 examples ptr_add
仍 1 处。past-tail/before/freed/wild 分叉与 B 定价
（150–250 行生成 C + 增长/失效协议）同
merge-unknown 评估 §2、residual-overview §2。
past-tail 算术解引用不裁支持面则继续暂缓；裁支持
面则全价接受协议。请 muse 裁，不裁不投入。

## 排序建议（请 muse 裁）

1. AGENTS B——6–10 行，归属定了即做，消登记税。
2. backing+无 main 头注——约 3–6 行 emit_c 一小段，
   两分叉面明示化，不改语义。
3. unknown B——等支持面裁定。
recv/epoll sentinel 保登记（63269）不变；剩余
stub 209 全已裁集不变。

## 全量与产物

全量 **843 passed; 1 failed; 0 skipped**，唯一
`asm e2e pty` 预存时序 flaky，无新失败名（总数
844 与基线一致；suite 残留已删未提交）。
本 RESULT 单提交收尾，bundle 更新（prerequisite
30b3d93）。

## 残差

- 四项排序请 muse 裁；recv sentinel 待裁不变
  （63269）；AGENTS.md deferred 未变；剩余 stub
  209 名全已裁集。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
