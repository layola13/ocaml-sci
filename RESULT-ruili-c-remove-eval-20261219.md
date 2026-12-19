# RESULT ruili-c remove 评估（2026-12-19）

只读评估，无代码改动。基线 `716de75664b1c49917d06c9f922ce0e5c991db4b`
（已推送远程，全量 887/0），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）。
探针 scratch `~/workspace/ocaml-sci-tmp/remove-eval/`。

## 现状三端实测

remove/rename/tmpnam 解释器 dispatch 全缺席：三探针均
unknown extern rc1。emit_c 直连集：rename 已在集内（fs 三段
helper 劫持类，unlink/rmdir/rename/mkdir…），build-c 探针
实测 rc1=0 rc2=-1、perror 印 ENOENT，C 端已可用，纯解释器
缺席分叉。remove/tmpnam 不在直连集，弱 stub 与 stdio.h
conflicting types，cc -std=c99 -pedantic-errors 失败。
emit_asm 三名 stub exit 99（同既往 stdio 余面形）。
sweep 275 程序三名零命中。合法程序无静默错值，纯可用性分叉。

## glibc 语义钉

- remove：文件 0；缺失 -1 errno=2 ENOENT；空目录 0（glibc 先
  unlink 失败 EISDIR 再 rmdir，成功仍残留 errno=21）；非空
  目录 -1 errno=39 ENOTEMPTY。
- rename：覆盖既有文件 0（替换）；缺失源 -1 errno=2。
- tmpnam：NULL 返静态缓冲（两次同址，内容覆写），形如
  /tmp/fileXXXXXX 长 15；buf 形返 buf 本址；L_tmpnam=20。
  glibc 链接器警告 dangerous, better use mkstemp（竞态面）。

## 地基

file_cstr（null 响亮拒）+ file_errno 消息串模型现成，
fopen 先例同形。remove = Unix.unlink，EISDIR/EPERM 时
Unix.rmdir 回退（errno 残留形可镜像或登记）；rename =
Unix.rename；失败捕获 Unix.error_message 置 file_errno
（errno A 后 perror 面已对齐）。tmpnam 需静态缓冲块模型
（注册块 + 计数名生成 + buf 写回 + NULL 形），无现成先例。

## 选项定价（请 muse 裁）

- A remove+rename（推荐）：解释器两分支约 30–40 行 +
  emit_c 直连集补 remove 一名 + 探针两至三例。关闭三名中
  两名分叉，tmpnam 保登记（不推荐面，glibc 自警告）。
- B A + tmpnam：约 +40–60 行静态缓冲模型 + 直连集补名。
  名字唯一性/竞态语义只能近似，差分探针须避具体名字。
- C 只补直连集 remove/tmpnam 两行：C 端可用、解释器仍拒，
  分叉反转（rename 现状形），不推荐。
- D 保登记：分叉登记不变。

## 全量

本段现跑 **887 passed; 0 failed; 0 skipped**，无失败名（376s）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、remove
A/B/C/D 待 muse 裁；errno B/C 按需另段；recv sentinel
已裁保不变（63269）；剩余 stub 209 名全已裁集，待镜像 0。
