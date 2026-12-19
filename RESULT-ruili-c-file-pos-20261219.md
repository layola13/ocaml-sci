# RESULT ruili-c 定位族段 2026-12-19

基线：ruili-c 头 ed77927291f4b7c91db2d3a49fd1cf7115ba8548
（已推送远程，全量 859/0），本机 ~/workspace/ocaml-sci，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。先读文件模型 RESULT，执行 A+
定位族。

提交链（本地，工作树干净）：
- checkpoint ba11c05ba51e17d15fdcdf68ae14448b7a788694
  （探针入 test_sci，+335 行）
- 实现 c7e4b782b8f49f8492cb64aee36f683847dd91d8
  （lib/interp.ml +142/-22、lib/emit_c.ml 直连集六名）
- 本 RESULT 提交（新头）

## 实现

解释器六分支 fseek/ftell/rewind/feof/ferror/clearerr；
emit_c libc 直连集补六名（此前弱 stub 与 stdio.h
冲突 cc 失败，同 puts/sprintf 旧形；ferror 另为生成
C helper 调用，劫持类）。

- 每 handle EOF/error 指示标志入新表 file_flags
  （fopen 建、fclose 删）；既有九分支同步置位：
  读撞文件尾（fgetc/fgets/fread 读 0）置 EOF，读/写
  失败（fprintf/fputs/fputc/fwrite 写失败、fgetc/
  fgets/fread 读异常，如只读流写、只写流读）置
  error。恰读满不置 EOF，下一次读才置（glibc）。
- fseek SEEK_SET/CUR/END（0/1/2）走 LargeFile.lseek，
  成功返 0 并清 EOF 不清 error；坏 whence/负结果位
  置返 -1，位置不变、不置 error（glibc 实测）。
  ftell 返当前偏移，失败 -1。rewind 回 0 并清双
  标志；clearerr 清双标志；feof/ferror 返 1/0
  （glibc 实测）。append 流 ftell 初值 0、写跳文件
  尾（O_APPEND fd 形天然一致，glibc 实测）。
- null/坏/已关闭 stream 响亮拒（同文件模型安全侧）。
- 附带修正 fgets n=1：返 buf 空串不读、不置 EOF
  （glibc 实测；此前返 NULL 分叉，探针钉住）。

## 探针与全量

新探针三例：emit_c file_pos（C 差分）、interp file
pos（同源：三 whence 定位、恰读满 feof=0、撞尾
feof=1、fseek 清 EOF、短读 feof=1、坏 whence/负
位置 -1 且位置不变 ferror=0、只读流写 ferror=1、
fseek 不清 error、clearerr/rewind 清标志、append
ftell 0→11→12、fgets n=1 空串）、interp file pos
loud（null stream 四形 + 关闭后 ftell）。scratch
~/workspace/ocaml-sci-tmp/file-pos/，探针数据文件
/tmp/ocaml_sci_file_pos_probe.txt。glibc 口径先以
C 探针顺序实测（scratch glibc.c）。

- 手工 fail-before：解释器 unknown extern 'ftell'
  rc1；build-c 六名弱 stub 与 stdio.h 冲突 cc 失败。
- fail-before 全量 **860 passed; 2 failed;
  0 skipped**：恰 emit_c file_pos（cc failed）+
  interp file pos（unknown ftell），无 flaky；loud
  探针先绿（unknown extern 同为 Runtime_error，
  同文件模型 loud 先例）。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）输出逐字节 diff
  一致 rc0，文件内容 `0123456789!?` 对。
- pass-after 全量首跑中途被 SIGTERM 打断（717 ok
  0 FAIL 时终止），重跑 **862 passed; 0 failed;
  0 skipped**，无失败名（862 = 基线 859 + 三新
  探针；tls/pty/ssh flaky 本轮绿；suite 残留已删
  未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点
待 muse 裁；recv sentinel 已裁保不变（63269）；
fgetpos/fsetpos、ungetc、setvbuf/setbuf、tmpfile/
tmpnam、perror 等 stdio 余面未做（按需另段）；
剩余 stub 209 名全已裁集，待镜像 0。
