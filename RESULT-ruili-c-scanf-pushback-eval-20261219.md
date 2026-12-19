# RESULT ruili-c scanf-pushback 评估段 2026-12-19

基线：ruili-c 头 374e410ed1bc28deaa9564cf2e1da4c5f7569c70
（已推送远程，全量 900/0），本机 ~/workspace/ocaml-sci，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。只读评估，无代码
改动。探针 scratch
~/workspace/ocaml-sci-tmp/scanf-pushback-eval/。

## 现状三通道

stdin 有三条互不可见的通道：
1. scanf/getchar：解释器 fd 0 逐字节读，lookahead
   压回 handle -1 pushback 槽（scanf B）；生成 C 是
   libc stdin FILE，全缓冲（BUFSIZ）。
2. sa_io_read/read_exact/read_line（core）：解释器
   Unix.read fd 0 直读，绕过 pushback 槽；生成 C
   sa_cx_io_read* 同样 raw read(0)，绕过 libc stdin
   缓冲。
3. fdopen(0) 独立句柄：解释器自有 pushback 槽；
   glibc 亦第二 FILE 缓冲，与 stdin 分裂（实测
   fgetc+ungetc('Z') 后 getchar 读到 EOF 形、scanf
   返 -1，纯 glibc 亦坏，非本面独有）。

## 实测分叉（合法程序静默错值）

输入 "42 hello\n"，scanf("%d") 后 sa_io_read：
- 解释器：a=42 n=6 s=[hello\n]（仅分隔空格留在
  pushback 槽被绕过丢失）。
- 生成 C：a=42 n=0 s=[]（libc stdin 已把整段管道
  输入读入缓冲，read(0) 见 EOF）。纯 glibc 同形。
getchar 后 sa_io_read：解释器 n=8 全余串；生成 C
n=0。反向 sa_io_read(3) 后 scanf：双端 n=3 a=7
一致。尾巴 5000 字节时 glibc read 读到缓冲窗外
字节——丢失量随输入大小/管道分块变，非确定形。
sweep 语料 278 程序中 scanf/getchar 15 例、与
sa_io_read 混用 0 例（sa_io_read 语料零命中），
分叉未被语料行使。emit_asm scanf 为弱 stub 响亮
形，混用不成立。

## 关键钉：_IONBF 对齐

glibc setvbuf(stdin,NULL,_IONBF,0) 后 scanf+read(0)：
n=12 s=[hello\nZrest\n]，分隔空格留 libc pushback、
read 绕过丢失、其后 getchar 仍读回空格——与解释器
现行语义逐字节同形（pushback 丢失形）。生成 C
stdio.h 恒含、main 包装单点（emit_c.ml 主函数
发射处），门控条件现成（externs 含 scanf/getchar；
stdin FILE 值在解释器面不存在，fscanf/fgets 的
stdin 形不可达，故触发集仅此二名）。

## 选项（定价请 muse 裁）

- A 生成 C stdin 无缓冲对齐（推荐）：main 包装内
  externs 含 scanf/getchar 时 emit setvbuf(stdin,
  NULL, _IONBF, 0)，约 15–30 行 + 探针两例
  （mix1/mix3 同源差分）。双端统一为 pushback
  丢失形（同 glibc ungetc+read 的既有契约），
  静默分叉关闭；代价 scanf/getchar 逐字节 syscall
  （仅声明二名程序）、无 main 库形不覆盖（登记）、
  程序自调 setvbuf 后以其为准。
- B 解释器无损统一：sa_io_read* 先排空 pushback
  槽约 40–70 行，解释器内无损，但生成 C 仍丢
  BUFSIZ 窗，分叉反转且量级更大，不推荐单做；
  与 A 叠加则 C 仍丢 pushback 一字节，分叉残留。
- C 生成 C core io 读改 stdio 排空（getc+__fpending
  形）：read 短读语义不可移植复刻，管道行为可变，
  约 60–100 行且脆，不推荐。
- D 保登记：混用分叉登记不变，零成本，合法程序
  静默错值留存。
- E 解释器 pushback 非空时 sa_io_read 响亮拒：
  约 5 行但单端响亮、双端不对称，不推荐。

## 全量

本段现跑 900 passed; 0 failed; 0 skipped，无失败名。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、
scanf-pushback A/B/C/D/E 待 muse 裁；tmpnam/tempnam
保登记；recv sentinel 已裁保不变（63269）；剩余
stub 209 名全已裁集，待镜像 0。
