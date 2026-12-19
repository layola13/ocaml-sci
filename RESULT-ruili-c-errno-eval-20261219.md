# RESULT ruili-c errno 评估（2026-12-19）

只读评估，无代码改动。基线 `ed6a51640191168c2d17cd67e9d69652d5978f73`
（已推送远程，全量 883/1 tls flaky），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md。探针 scratch `~/workspace/ocaml-sci-tmp/errno-eval/`。

## 现状

解释器 errno 模型为消息串单槽 `file_errno : string ref`（初值
"Success"），perror 印 `前缀: 消息`（空前缀只印消息），与 glibc 形一致。
更新点 11 处：fopen/tmpfile/freopen 捕获 Unix 错误消息；
fseek（坏 whence/负位置）、fsetpos、setvbuf、fdopen（EBADF/EINVAL）
置固定串。emit_c perror 直连真 libc，读真 errno。

不更新面：fread/fwrite/fgets/fgetc/fputs/fputc/fprintf/getline 的
读/写失败、fclose 失败、scanf 流失败均不置位。glibc 这些路径置
errno（EBADF/EIO 等），故 perror 印旧消息，与 C 端分叉。

strerror、__errno_location 两端皆缺席：解释器 unknown extern rc1；
emit_c 弱 stub 与 string.h/errno.h 冲突 cc 失败（strerror 实测
conflicting types）。顺带实测 remove 同缺席（stdio 余面）。

## 实测分叉

探针：perror 初值 → fopen 缺失文件失败 → perror → 只写流 fread
失败 → perror。解释器：`init: Success` / `open: No such file or
directory` / `read: No such file or directory`（旧值）。
build-c 与 glibc C 探针：`read: Bad file descriptor`（errno=9）。
glibc 另钉：strerror(0)="Success"，未知码 "Unknown error 9999"。

合法程序无新造错值，分叉为旧消息残留；perror 输出本身即观察面，
差分语料若含此形即 mismatch（现 sweep 275 程序零命中）。

## 选项定价（请 muse 裁）

- A 扩更新面（推荐）：读/写/关闭/scanf 失败路径补 file_errno 置位，
  消息串模型不变。约 30–60 行 + 探针两例。关闭已实证分叉。
- B A + strerror：需 errno 数值模型（现只有消息串），strerror(n)
  返静态串指针，码表或 Unix.error_message 映射。约 +80–120 行，
  emit_c 直连集补 strerror。
- C B + __errno_location：返可写 int 槽指针，数值模型全改，
  约 +60–100 行，槽所有权/别名风险高，不推荐先行。
- D 保登记：分叉登记不变。

## 全量

本段现跑 **884 passed; 0 failed; 0 skipped**，无失败名（397s）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、errno A/B/C/D
待 muse 裁；remove/tmpnam 按需另段；recv sentinel 已裁保不变
（63269）；剩余 stub 209 名全已裁集，待镜像 0。
