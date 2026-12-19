# RESULT ruili-c fprintf/snprintf 评估 2026-12-19

基线：ruili-c 头 9a47dc99a4d0bc2620c202c6bb4ed691329bb409
（已推送远程，全量 852/0），本机 ~/workspace/ocaml-sci，
工作树干净。只读评估，无代码改动。探针 scratch
~/workspace/ocaml-sci-tmp/fprintf-eval/。

## 1. 现状三端实测

fprintf/snprintf 已在 emit_c libc 直连集（lib/emit_c.ml:2628，
与 printf/fflush 同列，生成 C 自身诊断/fmt 亦调用，不可弱
stub 劫持）；解释器 dispatch 无分支（printf/fflush/putchar/
puts 在 lib/interp.ml:19087 起，fprintf/snprintf 缺席）；
emit_asm 为 extern stub exit 99 通用形。同 printf 落地前
分叉：可用性分叉，合法程序无静默错值。

- snprintf 探针（alloc 64 + snprintf + puts 回读）：
  解释器 unknown extern 'snprintf' rc1 无输出；build-c
  真 libc 输出 `v=5050 s=hi f=1.50` rc0；build-asm stub
  形（sn.s 注 exits 99）。sweep 语料 230 程序无
  fprintf/snprintf 用例（sweep.jsonl grep 零命中），
  mismatch 读数不受影响，属先例集缺口非新面。
- sprintf 不在直连集：解释器 unknown rc1；build-c 生成
  弱 stub 与 stdio.h 原型冲突 cc 失败（同 puts 落地前
  旧形，printf 子集段已修 puts）。
- fprintf 的 FILE* 无合法来源：SA 无 @extern 变量声明
  语法（`@extern stderr: ptr` ForbiddenSyntax rc1）；
  传整数 2 作 stream，解释器 unknown rc1，build-c 真
  fprintf(2,...) 段错误 rc139。唯一合法来源 fopen
  返回值：fopen/fclose 同在直连集（emit_c.ml:2629），
  build-c 探针写文件 `file v=7` rc0；解释器 unknown
  extern 'fopen' rc1。fwrite/fread 同直连、同缺席。

## 2. 选项定价（请 muse 裁）

格式化核现成：interp_printf（lib/interp.ml:12894–13222，
约 330 行）末尾 stdout_cb 写出 + 返回长度；抽核只需参数化
fmt 参数下标与 sink（返回字符串），printf 分支改调核，
约 20–40 行改动，探针已有期望串钉住不回退。

- A snprintf 子集（推荐先行）：抽核 + snprintf 分支约
  40–70 行 + 探针两例。写回经 decode_ptr/block_bytes
  （lib/interp.ml:717/724）Bytes 直写：截断至 n-1、恒
  写尾 NUL（n>0）、返回 would-be 长度（glibc 口径）；
  n=0 不写、buf 可空（glibc 允许，须裁口径：镜像或
  响亮拒）；buf 空且 n>0 响亮拒（glibc 段错误，安全
  侧，同 puts 空指针先例）；先格式化成串后写回，fmt/
  %s 与 buf 别名天然安全（glibc 别名 UB，解释器更
  强，登记）；块尾 slack 零填充模型下写越块尾须响亮
  拒或扩块，口径待裁（建议：写域超块长响亮拒，
  合法程序 buf 必 alloc 足够）。%n 等响亮拒集与
  printf 子集共用核，自动继承。
- A+ sprintf 顺带：emit_c 直连集补 "sprintf" 一名
  （修 cc 冲突）+ 解释器同核无界写回约 +15 行；无界
  写风险由核内总输出 >16 MiB 响亮拒封顶，块尾口径
  同 A。vsnprintf/vsprintf 无 va_list 形，不做。
- B fprintf 单独做：不推荐。FILE* 无合法来源，单独
  实现只能认哨兵值（如 stream==2 转 stderr_cb）属
  发明语义，与 C 真 FILE* 不一致。真做须 fopen/
  fclose/fwrite/fread/fputs/fputc 文件模型整套
  （解释器文件表 + 路径策略 + 三端一致），另段大
  定价，不与本段捆绑。fprintf 保登记：C 端真跑、
  解释器响亮拒，安全侧分叉。
- C 保登记 0 行：snprintf 分叉留存，合法程序解释器
  不可用、C 可用。
- D emit_c 降级（移出直连集）：否决。生成 C 自身调用
  fprintf/snprintf，弱 stub 劫持全程序（emit_c.ml:
  2616 注释明示），且真 libc 形本就是目标语义。

建议顺序：A（+A+ 一并）→ resweep 实证 → B 随文件
模型需求另裁。

## 3. 全量

本段现跑 **852 passed; 0 failed; 0 skipped**，无失败名
（374s；suite 残留已删未提交）。

## 4. 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、
snprintf A/A+ 待 muse 裁；fprintf 随文件模型另裁；
recv sentinel 已裁保不变（63269）；剩余 stub 209 名
全已裁集，待镜像 0。
