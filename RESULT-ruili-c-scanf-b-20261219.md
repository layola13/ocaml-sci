# RESULT ruili-c scanf B 段 2026-12-19

基线：ruili-c 头 319f6e3747cee9ac21ce2faaa296f4be3bf09c0e
（已推送远程，全量 871/0），本机 ~/workspace/ocaml-sci，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。先读 scanf 评估与 sscanf 子集
RESULT，执行选项 B（fscanf/scanf/getc/getchar/putc）。

提交链：
- checkpoint d72ada131c00851b74c7a492beb2da16581d2d79
  （探针入 test_sci，+233 行）
- 实现 0427775cdbd6de8223dd157e06fa64d5c9900d29
  （lib/interp.ml 扫描核泛化 + 流适配、lib/emit_c.ml
  直连集补五名、探针 rewind 改 void 形）
- RESULT 本提交（新头）

## 实现

sscanf 扫描核泛化为字节源引擎 interp_scan（get 按
下标取字节），sscanf 走字符串源，fscanf/scanf 走流
源：file_read_byte 按需缓冲（pushback 优先、EOF/
error 指示置位、lookahead 撞文件尾置 feof 同 glibc），
结束时未消费 lookahead 压回 pushback 栈，ftell 与
下一次读与 glibc 一致。scanf/getchar 直读 fd 0，
stdin pushback 槽（file 表 handle -1）；与 sa_std
read(0) 混用可丢压回字节，登记。getc/putc 为
fgetc/fputc 别名分支。emit_c libc 直连集补
fscanf/scanf/getchar/getc/putc（弱 stub 与 stdio.h
冲突/shadow libc）。

glibc 四份 C 探针顺序实测钉语义（scratch
~/workspace/ocaml-sci-tmp/scanf-b/）：EOF -1 仅当
输入失败在首个赋值完成前（抑制转换/%n/%% 不算，
修正 sscanf 旧口径：sscanf("7","%*d%d") 返 -1）；
匹配失败停返赋值数且消费部分 token（符号、inf/nan
词前缀加失配字节、0x 前缀、裸点），未匹配字节
退回（字面/%% 失配、%s 尾空白不消费）；inf/infinity
词匹配（infi/infinit 失配消费、infx 成功 inf 不
消费 x）、0x. 无 hex 数字为有效零、悬空指数消费；
%n 写本次调用消费数；只写流 fscanf 返 -1 且
feof/ferror 均清（读错误先于首赋值时恢复 error
指示）。%p、宽 c/s、长双精度、位置参数、printf 式
flags、未知转换、null 格式/流/目的地、写域越块尾
响亮拒（同 sscanf 口径）。

## 探针与全量

新探针三例（emit_c scanf_b C 差分、interp scanf b
同源、interp scanf b loud 四形）。
- 手工 fail-before：解释器 unknown extern 'fscanf'
  rc1；build-c fscanf/getc/putc 弱 stub 冲突 cc 失败。
- fail-before 全量 871 passed; 3 failed（恰两新探针
  + tls server asm flaky），loud 先绿。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）逐字节 diff 一致
  rc0；stdin.sa（scanf+getchar，喂 "99 helloZ"）
  双端一致 r=2 a=99 s=helloZ g=换行 g2=-1。
  探针 rewind 声明改 void 形（libc void，i32 形
  生成 C invalid use of void）。
- pass-after 全量 874 passed; 0 failed; 0 skipped，
  无失败名（874 = 基线 871 + 三新探针；suite 残留
  已删未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；scanf 族 C（getline/getdelim feature 宏）
按需另段；stdio 余面 tmpnam/fileno 族按需另段；
perror errno 建模范围、scanf 与 sa_std stdin 读
混用 pushback 跨界登记；recv sentinel 已裁保不变
（63269）；剩余 stub 209 名全已裁集，待镜像 0。
