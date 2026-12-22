# RESULT ruili-c 残项2 unknown B 最小面（2026-12-22）

muse relay 80248 裁定：「残项1入账。#2 unknown B支持面按
最小面裁：只支持已有语料实际用到的面，未用到的loud
reject，不扩面；开工。」基线残项1头
`b54c3cbf3f760bf90481255604c9c26c3dbb8928`（suite 1249/0），
隔离 worktree `~/workspace/ocaml-sci-residual2`，分支
`ruili-c-residual2`。主树、远程 ruili-c、inventory166/169、
resweep99、ococ hello 未碰（均等用户本人放行），未碰 SAB，
未推送、未发 relay，完工回报父级核推回读。

## 实测：语料实际用到的面（与评估记载不符处）

评估记载「语料 ptr_add 仅 1 处，覆盖面即手写 slack 形」。
实测核清（examples 3 个 .sa + test/test_sci.ml 内嵌语料，
即 resweep 口径）：

- examples 唯一 ptr_add 是 `examples/vtable.sa:27`
  `ptr_add obj, 0`（exact-base），不是 slack 形。
- test 内嵌 ptr_add 217 处（本段 pin 加入前计数）：全是
  exact/interior/end 派生（字面偏移最大 100000 亦在
  200000 块内），无负偏移 ptr_add、无负偏移 load/store。
  slack 访问形是 interior 派生 + 大偏移指令
  （`q = ptr_add p, 8; load/store q+4096`，cut4c/shadow
  已覆盖），以及 end 指针解引用（`q = ptr_add p, 64`
  alloc 64 后 `load q+0`）。
- host 指针解引用是实际用到的面（getenv 返回值 load），
  必须保持 bare。
- 未用到：past-tail 派生本身解引用（`q = ptr_add p, 4096`
  alloc 8 后 `load q+0`）、before-base、freed/wild 解引用。

即最小支持面 = exact/interior/end 派生 + interior slack
偏移访问 + host bare，现状已全支持；B 本段不扩支持面，
只把未用到的已知派生形从 bare 静默改 loud reject。

## fail-before 探针（interp / build-c plain / ASan）

探针 scratch `~/workspace/ocaml-sci-tmp/residual2/`
（probes.py/extra.py，fail-before.txt/pass-after.txt）：

- interior_slack / end_ptr / exact0 / roundtrip_back /
  host_getenv：三端 ok（支持面）。
- past_load / add_past / mem_roundtrip_past / malloc_past：
  interp ok（零增长），C plain 靠堆 slack ok，ASan
  heap-buffer-overflow。
- past_store / param_past / past_memset：interp ok，
  C plain err（静默错值），ASan overflow。
- before_base：interp panic 101 exit 229，C segfault 139。
- freed_load：interp panic 105 exit 233，C plain ok
  （UAF 静默），ASan use-after-free。
- wild_int：interp runtime exit 1，C segfault 139。

pin 先行 checkpoint `3b64ee6`（unproven）：全量
**1252 passed; 11 failed**，失败名 = 10 个新 unknown_b
pin（past_load/store、before_base、add_past、param_past、
mem_roundtrip、past_memset、freed_load、past_after_free、
derived registration 文本检查）+ `tls server asm 1302 mtls
openssl` flaky；支持面 4 pin（interior_slack/end/
roundtrip/host）改前即绿。

## 实现（lib/emit_c.ml，生成 C 约 110 行 + 发码 2 处）

- `ptr_add` 与 tracked-ptr `add`/`sub` 改走
  `sa_derived_ptr(base, off)`（need_registry 时）：base 经
  raw 注册表解析（exact/interior/end，不陷阱，round-trip
  回块内合法）；结果在 [base, base+size] 内不登记（支持
  面零表增长，环内 interior ptr_add 只付一次 inline
  解析）；结果越界（past-tail/before-base，含链式派生与
  const/stack/malloc 块）登记 derived 表
  {key, base, size}。host/unknown base 不登记、保持 bare。
- `sa_reg_lookup_ex` 在 exact/interior 未命中后查 derived
  表：命中且 base 仍同尺寸注册 → panic 101（exit 229）；
  base 已释放 → panic 105（exit 233，同解释器）；
  base 以异尺寸重注册（地址复用/resize）→ 丢弃陈旧条目
  回落普通解析（exact/interior 本就先行）。由此 load/
  store/atomic/memcpy/memset/funnel stage/out 全部 checked
  路径统一 loud reject；libc free/realloc 对 derived
  指针亦 loud（double-free 本体仍 pinned-ok，probe 走
  raw 解析）。
- 增长协议：derived 表上限 8192 条目，超限在形成处
  panic 101（未用面 loud，支持面永不入表）；失效协议
  如上 base 尺寸校验，无 generation 计数器需求。
- freed-base 本体解引用保持 bare，实测理由：地址
  tombstone 两版均误伤语料实际面——全 remove 标记版
  fmt_f64/core_string_text/core_fs_dir/
  core_libc_malloc_registry 四例 panic 105（core helper
  buffer 注销后地址复用再 stage；double-free 是 pinned
  语料行为）；仅用户 free 路径标记版仍误伤 core_fs_dir
  （released alloc root 地址被 core 未注册 buffer 复用后
  指令 load）。地址级 tombstone 无法区分复用与 UAF，
  故撤除；形成于 free 之前的 derived 指针仍 panic 105。
  wild/forged 与 host 同理不可区分，保持 bare（host 是
  支持面）。此两形登记为最小面裁下的已知例外，不静默
  扩面、亦不误伤支持面。

## 验证

- 构建：OCaml 5.3.0/dune 3.25.0（~/workspace/tools/ocaml/），
  TMPDIR 指 workspace，`dune build` rc0。
- 探针 pass-after：支持面三端 ok 不变；past_load/store、
  before_base、add_past、param_past、mem_roundtrip、
  malloc_past、past_memset 及边角 funnel_in/out_past、
  atomic_past、memcpy_dst_past、sub_before、const_past、
  stack_past 全部 C panic 101 exit 229（ASan 同，无
  overflow）；past_after_free panic 105；freed_load/wild
  保持 bare（上登记）；reuse_after_free、loop_interior
  ptr_add、fmtloop 复现例 ok。
- 中途全量（tombstone 版）：1259/4 与 1262/1，失败名见上，
  已按实测撤除 tombstone 后复跑。
- 最终全量 suite：**1262 passed; 0 failed; 0 skipped**，
  rc0，无失败名（基线 1249 + 本段 13 pin；单次约 7 分钟，
  10 分钟上限内；tls 本轮绿）。
- suite 残留已清，工作树干净（提交后复核）。

## 残项口径

- 残项 18 → **17**：#2 unknown B 按最小面关闭（支持面
  不变、未用已知派生面 loud reject；freed-base/wild 两形
  为实测不可区分例外，登记在案，若 muse 改裁支持面或
  接受误伤面再议）。
- 其余 17 项维持原登记；剩余未实现 interp libc direct
  名 2（opendir/recvfrom）等用户本人放行不变。

代推请求：请父级核推分支 `ruili-c-residual2` 本头并
回读（本段未自行推送、未发 relay）。
