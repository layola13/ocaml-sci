# RESULT ruili-c stdio 余面段 2026-12-19

基线：ruili-c 头 c0def6dedf5119e6f3519c7ec4d15955c44ea78e
（已推送远程，全量 863/0），本机 ~/workspace/ocaml-sci，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。先评估定价，再实现 A 子集七名。

提交链（本地，工作树干净）：
- checkpoint f3241cbbad34338afc44fd612b1f84a6f1cf2b1c
  （探针入 test_sci，+329 行）
- 实现 201d6d77c9d83f07087a5ebfc43d34e1279ac2a3
  （lib/interp.ml +219/-41 含七名、lib/emit_c.ml
  直连集七名）
- 本 RESULT 提交（新头）

## 评估定价

现状（探针 scratch ~/workspace/ocaml-sci-tmp/stdio-rest/）：
fgetpos/fsetpos/ungetc/setvbuf/setbuf/tmpfile/perror
七名解释器 dispatch 全缺席（unknown extern 'fgetpos'
rc1），emit_c 弱 stub 与 stdio.h 七名全冲突 cc 失败，
emit_asm stub exit 99；可用性分叉，合法程序无静默
错值。glibc 语义先以 C 探针顺序实测（glibc.c/
glibc2.c/glibc3.c）：fpos_t 16 字节；ungetc 多字节
LIFO、清 EOF、EOF 参数返 -1、ftell 按 pushback
深度扣减（位置 0 处 ungetc 后 ftell/fgetpos 均 -1）、
fseek/fsetpos 失败也丢 pushback、写丢 pushback 且
写在 fd 位置、只写流 ungetc 成功且随后 fgetc 先
返 pushback 再读错置 error；setvbuf 坏 mode -1、
IO 后调用 glibc 返 0；perror 空/NULL 前缀只印
消息、errno 0 印 Success。

选项：A 七名全做（本段执行，估 200 行级，实测
interp +219/-41）；B 只补 emit_c 直连集（7 行，
解释器仍拒，分叉只剩可用性）；C 保登记 0 行。
余面未做：tmpnam（废弃、竞态、链接警告，不推荐）、
scanf/fscanf/sscanf（大）、getline/getdelim（所有权）、
getc/putc/getchar（stdin 模型另议）、fileno/fdopen/
freopen（fd 互通另议），按需另段定价。

## 实现

解释器七分支 fgetpos/fsetpos/ungetc/setvbuf/setbuf/
tmpfile/perror；emit_c libc 直连集补七名。

- pushback 每 handle 一栈（file_pushback 表，fopen/
  tmpfile 建、fclose 删）；fgetc/fgets 经 file_read_byte
  先消费 pushback，fread 先排空 pushback 再读 fd
  （恰排满不置 EOF）；ftell/fgetpos 按深度扣减。
  fseek/fsetpos/rewind 与 fprintf/fputs/fputc/fwrite
  丢弃 pushback（seek 失败亦丢，glibc 实测）。
  ungetc EOF 返 -1 不动栈，其余按 unsigned char
  入栈并清 EOF。
- fgetpos 写 int64 偏移于 fpos_t 前 8 字节、后 8
  字节清零（mbstate 忽略）；位置为负（pos0 pushback）
  返 -1。fsetpos 读前 8 字节，负值返 -1，成功清
  EOF 不清 error。缓冲域须容 16 字节，越界响亮拒。
- setvbuf mode 0/1/2（_IOFBF/_IOLBF/_IONBF glibc
  值）返 0、坏 mode 返 -1，buf/size 忽略（无缓冲
  fd，缓冲可观察分叉同既有登记）；setbuf 同理
  no-op。null/坏/已关闭 stream 响亮拒。
- tmpfile 经 Filename.temp_file 建文件、O_RDWR 打开
  后立即 unlink，handle 入 fs 号段；失败返 NULL。
  临时目录取 TMPDIR（glibc P_tmpdir，登记）。
- perror 印最后建模 errno 消息到 stderr：fopen/
  tmpfile 失败捕获 Unix 错误消息，定位/setvbuf
  失败置 Invalid argument，初值 Success；其余失败
  不更新（登记）。空/NULL 前缀只印消息。

## 探针与全量

新探针三例：emit_c file_rest（C 差分）、interp file
rest（同源：fgetpos/fsetpos 回环、ungetc 单/多/
EOF 清除/pos0 负 ftell、fread 排空 pushback、
setvbuf 三 mode + 坏 mode、setbuf 双形、tmpfile
写读回环、缺失文件 NULL + perror、fclose）、
interp file rest loud（null stream 三形 + 关闭后
ungetc）。探针数据文件
/tmp/ocaml_sci_stdio_rest_probe.txt。

- 手工 fail-before：解释器 unknown extern 'fgetpos'
  rc1；build-c 七名弱 stub 冲突 cc 失败。
- fail-before 全量 **864 passed; 2 failed;
  0 skipped**：恰 emit_c file_rest + interp file
  rest，无 flaky；loud 先绿（unknown extern 同为
  Runtime_error）。
- 手工 pass-after：probe2.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）stdout/stderr
  逐字节 diff 一致 rc0（含 perror
  "probe-perror: No such file or directory"），
  文件内容 `0123456789` 对。
- pass-after 全量 **866 passed; 0 failed;
  0 skipped**，无失败名（866 = 基线 863 + 三新
  探针；tls/pty/ssh flaky 本轮绿；suite 残留已删
  未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点
待 muse 裁；recv sentinel 已裁保不变（63269）；
stdio 余面 tmpnam/scanf 族/getline/getc 族/fileno
族未做（见评估）；perror errno 只建模 fopen/
tmpfile/定位/setvbuf 失败；剩余 stub 209 名全已
裁集，待镜像 0。
