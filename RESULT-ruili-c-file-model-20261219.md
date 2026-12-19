# RESULT ruili-c 文件模型段 2026-12-19

基线：ruili-c 头 77c7052f47fe43130add584c0cca1a1a09877739
（已推送远程，全量 855/0），本机 ~/workspace/ocaml-sci，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。先读文件模型评估 RESULT，执行
选项 A（六名 + 三名入集）。

提交链（本地，工作树干净）：
- checkpoint 5878d1b8621fa8e368652715ce8eaeaaaab1520c
  （探针入 test_sci，+200 行）
- 实现 04d052421a68c89920274accbad99ef7df1cfc88
  （lib/interp.ml +221、lib/emit_c.ml 直连集三名）
- 本 RESULT 提交（新头）

## 实现

解释器九分支 fopen/fclose/fprintf/fwrite/fread/fgets/
fputs/fputc/fgetc；emit_c libc 直连集补 fputs/fputc/
fgetc（此前弱 stub 与 stdio.h 冲突 cc 失败，同
puts/sprintf 旧形）。

- FILE* 为 VInt handle，复用 fs 号段与 fs_files 表
  （与 sa_std_fs 族共享；fs handle 误传 stdio 分支
  在解释器可用、C 端 UB，登记）。流为无缓冲 fd：
  fflush(NULL) 与 fflush(f) 均返 0（后者现校验
  stream 合法性，坏 stream 响亮拒）；退出未 fclose
  不丢数据（glibc exit 刷缓冲可观察一致；_exit
  丢缓冲分叉登记）。
- fopen mode 解析 r/w/a + '+' 读写、'b'/'e' 忽略、
  'x' O_EXCL；未知字母/空 mode 响亮拒（glibc 返
  NULL，安全侧分叉同 printf %n）。打开失败返
  NULL（VInt 0）镜像 glibc，errno 不建模。权限
  0o666，路径直开口径同 sa_std_fs。
- fprintf 走 interp_format 核（fmt_idx 1）写 fd，
  返回写入字节数；fputs 成功返 1（glibc 实测，
  POSIX 仅非负）；fputc 返字节；fgetc EOF 返 -1；
  fgets 逐字节读至换行（含）/n-1/EOF，EOF 无字节
  返 NULL 且不动 buf，n<=0 返 NULL（glibc 实测）；
  fread/fwrite 返回完整项数（短读/短写向下取整），
  size/count<=0 返 0。
- 响亮拒：null/bad/已关闭 stream（双 fclose、
  fclose 后再用查表缺席）、null 路径/mode/字符串、
  fread/fwrite/fgets 缓冲域越目标块尾、size*count
  超 1 GiB 形。fclose 移除表项后关 fd，关失败
  返 -1。

## 探针与全量

新探针三例：emit_c file_model（C 差分）、interp
file model（同源写/读/追加回环：fprintf 9、
fwrite 4、fputs 1、fputc 33、fclose 0，fgets 行、
fread 4、fgetc 116、EOF -1、缺失文件 NULL、
append 后全长 19）、interp file model loud（双
fclose/坏 mode/null stream）。scratch
~/workspace/ocaml-sci-tmp/file-model/，探针数据文件
/tmp/ocaml_sci_file_model_probe.txt。

- 手工 fail-before：解释器 unknown extern 'fopen'
  rc1；build-c fputs/fputc/fgetc 弱 stub 与
  stdio.h 冲突 cc 失败。glibc 口径另以 C 探针
  实测（fputs=1、fgets n=0 返 NULL 不动 buf、
  坏 mode/缺失返 NULL）。
- fail-before 全量 **855 passed; 3 failed;
  0 skipped**：恰 emit_c file_model（cc failed）+
  interp file model（unknown fopen），余一
  ssh server openssh pubkey interop 预存 flaky；
  loud 探针先绿（unknown extern 同为
  Runtime_error，同 printf loud 先例）。
- 手工 pass-after：probe.sa 解释器与 build-c
  输出逐字节 diff 一致 rc0，文件内容
  `file v=7\nraw!tail!?` 对。
- pass-after 全量 **858 passed; 0 failed;
  0 skipped**，无失败名（858 = 基线 855 + 三新
  探针；ssh/tls/pty flaky 本轮绿；suite 残留
  已删未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点
待 muse 裁；文件模型 A+ 定位族（fseek/ftell/
rewind/feof/ferror/clearerr）按需另段；recv
sentinel 已裁保不变（63269）；剩余 stub 209 名
全已裁集，待镜像 0。
