# RESULT ruili-c printf mismatch 评估 2026-12-19

基线：ruili-c 头 5598a018379935ac3027787317fa1b865ed01d0c
（已推送远程，全量 846/1 tls flaky），本机 ~/workspace/ocaml-sci，
工作树干净。只读评估，无代码改动；定价建议请 muse 裁，不擅自改。
探针 scratch ~/workspace/ocaml-sci-tmp/printf-eval/。

## 1. 已登记形

sweep 唯一 mismatch（resweep14 入扫，至 resweep21 未变）：
core_prelude_ondemand，`@extern printf(&fmt: ptr, ...) -> i32`
+ @const FMT 求和 1..100。解释器未知 extern printf exit 1；
build-c 真 libc printf 输出 v=5050 exit 0。sweep.jsonl 现读：
227 程序 match 116、mismatch 1 即此例，interp_err 为
unknown extern 'printf'，c_out 为 v=5050。

根源：printf 在 emit_c libc_externs 直连集（lib/emit_c.ml:2627，
15 名 libc 直连之一），生成 C 不发声明/stub、链接真 libc；
解释器 dispatch 无 printf 分支，落 unknown extern
（lib/interp.ml:31769）。但解释器并非全拒 libc：malloc/free/
realloc/mmap/munmap/mprotect/memcpy/memmove/memset/memcmp/strlen
均已实现（lib/interp.ml:18579 起）。printf 是该先例集的缺口，
不是新面扩张。

## 2. 三端实测（本段探针，%d/%s/%c/%x/%.2f/%% 混合）

- check rc0；解释器 run rc1，stderr unknown extern 'printf'，
  无输出。
- build-c rc0，cc -std=c99 -O2 仅既有 -Wformat 警告，
  运行输出 `v=5050 s=hi c=A x=ff f=1.50 %` rc0。
- build-asm rc0，但 extern stub 形：生成 printf: 标签
  mov edi,99 / exit syscall，cc -nostartfiles 链接运行 rc99
  无输出。asm printf variadic 段（muse 65008 序 5）的探针靠
  测试 harness 把 stub 标签改名后链真 libc + fflush 才绿；
  裸 build-asm 产物不链 libc printf。这是 emit_asm extern
  stub 通用模型，非 printf 专属分叉。

即三端三形：解释器响亮拒、C 真执行、asm stub exit 99。
合法程序无静默错值；分叉在可用性，不在数值。

## 3. 选项定价

A. 解释器实现 printf 子集（推荐，约 120–200 行 interp.ml
   + 探针 30–60 行）：dispatch 加 printf 分支，格式串与 %s
   经 block_bytes NUL 扫描（带上限），变参经 need idx 取值，
   输出走 it.stdout_cb（同 sa_print_bytes），返回写入字符数。
   支持 %d/%i/%u/%x/%X/%o/%c/%s/%p/%f/%e/%g/%% 及
   flags/width/precision 与 l/ll/h/hh/z 长度截断；%n 与未知
   转换响亮 Runtime_error（%n 永不支持，安全面）；width/
   precision 设上限防巨额分配；%s 空指针口径须裁（glibc
   印 (null)，解释器 null_ptr 形不同）。风险：%f/%e/%g 与
   glibc 逐位一致性（OCaml Printf 浮点格式大体同源，须探针
   差分钉住，含 inf/nan/负零）；有符号截断按长度修饰。
   收益：sweep mismatch 1→0、match 116→117，解释器恢复
   printf 程序裁判地位。配套 fflush（no-op 返 0）/putchar/
   puts 约 +30 行，asm 探针形即用 fflush，建议同段；
   fprintf/snprintf 不在内，另裁。

B. 保登记（0 行）：mismatch 永久 1 例，解释器对 printf
   程序非裁判。无风险，但 sweep 读数长期带已知噪声，
   且与 malloc/strlen 先例不一致。

C. sweep 改类 known_divergence（sweep.py 约 10 行，不入仓）：
   只藏读数，不解决分叉，不推荐单独做；若选 B 可作标注。

D. emit_c 降级 printf 为 stub/exit 对齐解释器：回退已裁
   libc 直连与 printf variadic 段，合法程序可用性倒退，否决。

E. 解释器通用 libc FFI 直通：任意符号任意签名，安全与
   确定性全失，否决。

asm 端 stub exit 99 若要三端一致，属 emit_asm extern
libc 直连弱 stub 另一段定价（全部 extern 通用面），
不在本评估范围，请 muse 另裁是否立项。

## 4. 全量

本段现跑 **847 passed; 0 failed; 0 skipped**，无失败名
（378s；tls flaky 本轮绿；suite 残留已删未提交）。

## 5. 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待 muse 裁；
recv sentinel 已裁保不变（63269）；剩余 stub 209 名全已裁集，
待镜像 0。本评估建议 A（printf+fflush/putchar/puts 子集），
裁后一段落地。
