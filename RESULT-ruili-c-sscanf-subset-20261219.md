# RESULT ruili-c sscanf 子集段 2026-12-19

基线：ruili-c 头 6f838fed94cec5838f213cdaaa2359719409a037
（已推送远程，全量 867/0），本机 ~/workspace/ocaml-sci，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。先读 scanf 评估 RESULT，执行
选项 A（sscanf 子集 + 直连集）。

提交链：
- checkpoint 77de7ce726abf97c7edd2a6c943b8ea64d64b11d
  （探针入 test_sci，+214 行）
- 实现 03ada5a（lib/interp.ml 扫描核、lib/emit_c.ml
  直连集补 sscanf、探针偏移指针改 ptr_add 形）
- 探针修正 3110716（loud 两形，见下）
- RESULT 本提交（新头）

## 实现

解释器 interp_sscanf 扫描核 + dispatch sscanf 分支；
emit_c libc 直连集补 sscanf（此前弱 stub 与 stdio.h
冲突 cc 失败）。转换 d/i/u/x/X/o/f/e/E/g/G/a/A/s/c/[/n/%%
，抑制 *、width（0 当无 width，glibc 实测）、长度
hh/h/l/ll/z/j/t（q=ll）截断写回。glibc 语义顺序
实测钉住（scratch ~/workspace/ocaml-sci-tmp/
sscanf-subset/，两份 C 探针）：EOF -1 仅当输入失败
在首个赋值/抑制转换完成前（%n、%% 不算），匹配失败
停返赋值数；%n 写已消费数不计数；%i 进制探测、0x
前缀无 hex 数字仍消费两字值 0（width 窗口内同）；
整数溢出 64 位钳制后按长度截断（负无符号溢出
ULONG_MAX）；浮点 token strtod 形（inf/infinity/nan
只消费 nan、十六进制浮点无 hex 数字匹配失败、悬空
指数 e/符号仍消费）；%3c 短读成功；scanset ^/] 首
字面/- 范围；%hs 的 h 忽略（glibc）。%p、宽 c/s、
长双精度、位置参数、printf 式 flags（glibc 匹配
失败，安全侧分叉登记）、未知转换、null 输入/格式/
目的地、写域越块尾响亮拒。实现约 512 行含注释，
超评估 250–350（手工对齐所致，同 printf 先例）。

## 探针与全量

新探针三例（emit_c sscanf_subset C 差分、interp
sscanf subset 同源、interp sscanf loud 七形）。
- 手工 fail-before：解释器 unknown extern 'sscanf'
  rc1；build-c 弱 stub 冲突 cc 失败。glibc 同形
  期望另以 C 探针实测。
- fail-before 全量恰两新探针 FAIL（emit_c
  sscanf_subset cc failed、interp sscanf subset
  unknown sscanf），loud 先绿，无 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）逐字节 diff 一致
  rc0。
- pass-after 首跑 suite 在 loud 后崩 Trap_exn：
  %q 被 flattener 当长度 q=ll（改 %y）、null 输入
  &str 借用参数拒字面 0（声明改值形，fflush
  先例），两形手工实证后修正提交。
- pass-after 全量 870 passed; 0 failed; 0 skipped，
  无失败名（870 = 基线 867 + 三新探针；suite 残留
  已删未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；scanf 族 B（fscanf/scanf/getc/getchar/putc）
、C（getline/getdelim feature 宏）按需另段；recv
sentinel 已裁保不变（63269）；stdio 余面 tmpnam/
fileno 族按需另段；perror errno 建模范围登记；
剩余 stub 209 名全已裁集，待镜像 0。
