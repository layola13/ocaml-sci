# RESULT ruili-c scanf 族评估段 2026-12-19

基线：ruili-c 头 51ed7d917a62d82b68c62f07871ca589502d0bb2
（已推送远程，全量 867/0），本机 ~/workspace/ocaml-sci，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md。只读评估，无代码改动，
定价建议请 muse 裁，不擅自改。

提交链：单提交（本 RESULT，新头）。

## 现状（三端实测，scratch ~/workspace/ocaml-sci-tmp/scanf-eval/）

scanf/sscanf/fscanf/getline/getdelim/getc/getchar/putc
八名解释器 dispatch 全缺席（unknown extern 'sscanf' /
'scanf' rc1）；emit_c libc 直连集全缺席，弱 stub 与
stdio.h 冲突 cc 失败（sscanf/scanf/fscanf/getc/putc
五名实测 conflicting types；getline/getdelim 为 POSIX
名，-std=c99 下 stdio.h 不声明，弱 stub 本身可编译
但语义为诊断 stub；getchar 签名恰合不冲突）；
emit_asm stub exit 99。可用性分叉，合法程序无静默
错值。sweep 语料 250 程序 scanf/getline/getchar 零
命中，mismatch 读数不受影响。

## glibc 语义钉（glibc.c 顺序实测）

sscanf("42 hi","%d %s") 返 2；空串/纯空白 %d 返 -1
（EOF），匹配失败 "x" 返 0；%n 写已消费数且不计入
返回值；%3s 截断；%*d 抑制不计；%[a-z] scanset；
%lf 读 inf/十六进制浮点 0x1p4=16；%d 溢出 glibc
钳制后截断（999... 返 v=-1，C 标准 UB）；%d 读
"0x1p4" 只消费 0。getline 返含换行长度、cap 由
libc 扩（实测 120）、EOF 返 -1。

## 地基复用面

- 流输入：file_read_byte（pushback 优先、EOF/error
  标志置位）+ file_pushback 栈现成，fscanf 退回
  首个不匹配字节可直接压栈（内部栈无 ungetc 一字节
  保证限制）；ftell 已按 pushback 深度扣减。
- 写回域：file_buf 块尾越界响亮拒先例（snprintf
  写回同口径），%s/%c/%[ 无界写可同法封顶。
- 浮点 token：OCaml float_of_string 同源 libc
  strtod（emit_c 注释已证），inf/nan/十六进制浮点
  免费对齐；整数手工解析钳制+按长度截断。
- stdin：解释器无 stdin FILE* handle（无 @extern
  变量语法，stderr 先例），scanf/getchar 须直读
  fd 0 并自备 stdin pushback 槽；无缓冲，与
  sa_std read(0) 混用不丢字节。
- getline 所有权：*lineptr/*n 写回 + realloc 语义，
  解释器须以 malloc 同块模型分配（free 可回收，
  A+F 注册表先例）；emit_c 直连 getline 另需
  _POSIX_C_SOURCE>=200809L 头定义或自带原型
  （生成 C 现无 feature 宏，-std=c99 pedantic 下
  未声明），整 TU 影响须评估。

## 选项定价

- A sscanf 子集先行（推荐）：扫描核（格式解析、
  d/i/u/x/X/o/f/e/g/a/s/c/[/n/%、width、抑制 *、
  长度 hh/h/l/ll/z/j/t 截断、空白/字面指令、
  EOF/匹配失败口径、%n 不计数）约 250–350 行 +
  sscanf 分支约 30 行 + 探针两例；%p/%a 宽字符
  响亮拒随 printf 子集口径；写域越块尾响亮拒。
  纯字符串无流状态，风险最低，核可被 B 复用。
- B A + fscanf/scanf/getc/getchar/putc：流输入
  适配（字节源抽象、退回压栈、stdin 槽）约
  +80–120 行，五名入直连集；getc/putc 为
  fgetc/fputc 别名分支各约 10 行。scanf 与
  sa_std stdin 读混用的 pushback 跨界登记。
- C B + getline/getdelim：所有权写回约 +60–90
  行 + emit_c feature 宏/原型决策；cap 扩容
  策略与 glibc 120 起步不逐值对齐登记（程序
  不应依赖 cap 具体值）。
- D 只补 emit_c 直连集（scanf/sscanf/fscanf/
  getc/putc 五名 5 行，getline/getdelim 另议
  宏）：解 cc 冲突，解释器仍拒，分叉只剩
  可用性，同 stdio-rest 选项 B 先例。
- E 保登记 0 行。F emit_c 降级否决（生成 C
  自身不用 scanf，但弱 stub 劫持用户程序真
  libc 调用，同 puts/sprintf 旧形）。

建议 A 先行、B 随核、C 待 feature 宏裁定；
vscanf 族无 va_list 形不做，tmpnam 不推荐
（废弃竞态），fileno/fdopen/freopen fd 互通
另议。

## 全量

本段现跑 867 passed; 0 failed; 0 skipped，无失败名
（372s；suite 残留已删未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、
scanf A/B/C 待 muse 裁；recv sentinel 已裁保不变
（63269）；stdio 余面 tmpnam/fileno 族按需另段；
perror errno 建模范围登记；剩余 stub 209 名全已裁
集，待镜像 0。
