# RESULT ruili-c emit_asm stack_alloc/@const 修复段 2026-12-19

基线 ruili-c 头 `e68ae10d99b1c423b640945f6c63c731e09a161a`
（已推送远程，全量 807/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。先读 merge/unknown 评估 RESULT 全文，
本段做其 §3/§4 建议小段。探针 scratch
`~/workspace/ocaml-sci-tmp/emit-asm-stack-const/`
（probe.py + .sa/.c/.s，解释器/build-c/build-asm+真 libc
三路；printf 解释器未知 extern，以 build-c 为准）。

## 实现

- emit_asm stack_alloc 立即数路：尺寸下限 8→16，size 0
  亦减 rsp 16，call 处保持 16 字节对齐（旧形 printf %f
  movaps segfault）；负尺寸/超 1 GiB 发 panic 107 出口
  exit 235，与解释器/C 一致（旧形静默接受）。
- emit_asm stack_alloc 动态路：`cmp rax, 1073741824; ja`
  无符号上界检查同出口（负数位形为大无符号，一并拦）；
  取整/最小 16 不变。
- emit_asm 字节 @const（含 repeat/空）后补 `.byte 0`
  尾 NUL，不计 SA 可见长度，镜像 emit_c；vtable 不动。
  旧形 %s/格式串读穿相邻 const（AAABBB、hi+ZZZ、空读
  BBB）。
- 顺带同因修复 emit_c repeat const：旧形忽略 crepeat，
  纯 repeat 字面 cbytes 为空，发 `{0}` 且注册尺寸 0，
  C 端 %s 得空串（解释器/asm 为 AAA）。现 const_bytes
  展开 cbytes+count×byte，发射与注册尺寸同用。

## 探针与全量

新探针十例入 test_sci asm e2e：printf 形六例
（stk0/stk_dyn0 对照、const_nonul/empty/fmt_nonul/
repeat，stub 改名链真 libc）+ exit 码四例
（stk_neg/dyn_neg/huge/dyn_huge 期望 235）。期望先手工
核解释器与 build-c 双端一致（probe.py 十形三路）。

- fail-before：**807 passed; 10 failed; 0 skipped**，
  恰九新探针（stk0 code=139、const 四形读穿、neg/huge
  四形 code=0）+ tls mtls 预存 flaky；stk_dyn0 对照绿。
- 手工 pass-after：十形三路一致（printf 形 C/asm 逐行
  同、neg/huge 三端 235）。
- pass-after：**817 passed; 0 failed; 0 skipped**，
  无失败名（817 = 基线 807 + 十新探针；tls 本轮绿）。
  suite 残留已删未提交。

## 残差

- merge A、unknown B 待 muse 裁（评估 §1/§2 不变）；
  recv sentinel 待裁不变（63269）；AGENTS.md deferred
  未变；剩余 stub 209 名全已裁集。
- repeat 负 count/byte>255：解释器 Bytes.make/Char.chr
  未捕获异常、asm .fill 汇编期报错、C 端 String.make/
  Char.chr 发射期异常，三端均响亮但形态不一，登记
  不在本段。
