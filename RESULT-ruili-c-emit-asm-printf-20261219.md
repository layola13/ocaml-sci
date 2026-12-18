# RESULT ruili-c emit_asm printf variadic 修复段 2026-12-19

基线：ruili-c 头 `8277e5245c0b7de6f139f29ee341c8ab2d6c9ddd`
（已推送远程，全量 792/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按 muse 65008 裁定走）。先读了 emit_asm 分叉评估 RESULT
全文；本段为 muse 65008 顺序第五（最后一项）。

## 实现

`lib/emit_asm.ml` +84/-24。`emit_call` 新增 `variadic_params`：
callee `is_variadic` 时走 SysV 分类，固定参按声明类型、
extra 按 tracked 类型（reg_ty/Float_lit，float 槽存 f64 位，
f32 extra 即已提升的 double）。float 参进 xmm0–7，GP 参保持
rdi–r9 独立序号，任一类溢出按参数序上栈，`al` = 向量计数
（无 float 时 0）。非 variadic 调用保持内部全 GP 约定不变。

顺带同因修复：栈参奇数个时 rsp 在 call 处错位 8 字节，
libc printf 直接 segfault（nofloat/interleave 两形实测）。
`emit_push_stack_args` 改收栈参表，奇数时先 `sub rsp, 8`
垫一槽，call 后一并回收；直接与间接 call 同路。序言保证
rsp 16 字节对齐（push rbp + 16 倍数 frame）为前提，
`stack_alloc` 任意减 rsp 后对齐不在本段。

探针注：@const utf8 无 NUL 终止，格式串须显式 `\0`，
否则 printf 读穿到下一 const（手工首跑多出 `hi` 实证，
与 variadic 无关，登记残差）。

## 探针与全量

新探针 asm e2e 五例入 test_sci（printf_mix/many/nofloat/
f32/interleave，stub 标签改名后 cc -nostartfiles 链接真
libc printf/fflush，期望先手工核 build-c + cc 一致；
解释器 printf 未知 extern，裁判缺席）。scratch
`~/workspace/ocaml-sci-tmp/emit-asm-printf/`（probe.py +
suite-before/after.log）。

- 手工 fail-before：mix `f=0.000000 x=0 u=255 c=*`、
  many 前八 %f 全 0 且整数全错位、f32 `f=0.000000 d=0`、
  nofloat/interleave segfault（栈对齐）。
- fail-before 全量：**792 passed; 5 failed; 0 skipped**，
  恰五新探针，无 flaky。
- 手工 pass-after：五形 asm 与 C 逐行一致 rc0（含 10 个
  float 溢出 2 个上栈、GP 溢出 7 个上栈、f32 提升）。
- pass-after 全量：**797 passed; 0 failed; 0 skipped**，
  无失败名（总数 797 = 基线 792 + 五新探针）。
  suite 残留已删未提交。

## 残差

- emit_asm 五项（into/sdiv/zext/atomic/printf）按 muse
  65008 顺序全部关闭；pty 已销登记。
- 声明形 f64 参数（非 variadic extern）仍走 GP 槽位，
  评估已登记另行审计，未在本段。
- tracked 类型文本序扫描 merge 分叉（emit_c 已流敏感、
  冲突响亮）asm 侧未对齐：分支 merge 后 float/int 混型
  extra 按扫描末态分类，登记不在本段。
- `stack_alloc` 后 rsp 对齐、@const 无 NUL 终止，
  登记不在本段。
- recv sentinel 待裁不变（63269）；未知指针洞 B 暂缓、
  AGENTS.md deferred 未变；剩余 stub 209 名全已裁集。
