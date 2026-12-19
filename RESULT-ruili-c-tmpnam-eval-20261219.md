# RESULT ruili-c tmpnam 评估（2026-12-19）

只读评估，无代码改动。基线 `9355fe045afca2a2440ab4fef14d0dffde38670d`
（已推送远程，全量 894/0），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）。
探针 scratch `~/workspace/ocaml-sci-tmp/tmpnam-eval/`。

## 更正登记

inventory3 残差表第 7 项称「安全形 mkstemp 已在面内」，
现读不成立：mkstemp/tempnam/tmpnam 三名在解释器 dispatch、
emit_c 直连集、test 探针全缺席（grep 零命中）。面内已有
的安全形是 tmpfile（匿名、立即 unlink，stdio rest 段）与
core sa_env_temp_dir；具名临时路径的安全形（mkstemp）
不在面内。本段即按此更正后定价。

## 现状三端实测

tmpnam/mkstemp/tempnam 解释器均 unknown extern rc1。
emit_c：tmpnam 弱 stub 与 stdio.h conflicting types，
cc -std=c99 -pedantic-errors 失败；mkstemp/tempnam 弱 stub
可编译（POSIX 名、严格 C99 下无声明冲突），运行诊断 rc1
（abort hybrid 形）。emit_asm 三名 stub exit 99。
sweep 278 程序三名零命中。合法程序无静默错值，纯可用性
分叉。

## glibc 语义钉

- tmpnam：NULL 返静态缓冲，两次同址、内容覆写；形如
  /tmp/fileXXXXXX 长 15，L_tmpnam=20，TMP_MAX=238328；
  buf 形返 buf 本址。文件不创建（access F_OK 失败），
  名字与使用之间竞态，链接器警告 dangerous, better use
  mkstemp。成功仍覆写 errno=2（内部存在性检查残留）。
  TMPDIR 被忽略，恒 P_tmpdir=/tmp。
- tempnam：同为危险形（链接器同警告），malloc 返串需
  free；dir=NULL 时听 TMPDIR，prefix 拼名；文件不创建。
- mkstemp：模板末尾 XXXXXX 原地改写为实际名，原子创建
  O_EXCL，mode 600，返 fd；模板无 XXXXXX 尾返 -1
  errno=22 EINVAL，目录不存在返 -1 errno=2 ENOENT。
  无链接器警告，是 glibc 推荐的安全形。

## 地基

tmpfile 先例（Filename.temp_file + Unix.openfile +
立即 unlink + fs_alloc_file）与 fdopen/fileno fd 模型
现成；mkstemp 解释器形 = 读模板串（file_cstr 先例）+
校验 XXXXXX 尾 + 随机后缀重试 O_EXCL 创建（Unix.openfile
O_CREAT|O_EXCL 0o600）+ 模板 buf 原地写回（scanf %s/
getline 写回先例）+ 返真实 fd（与 read/write/close 直连
面同 fd 空间，fdopen 可接）+ 失败置 file_errno（errno A
面）。emit_c 补直连集一名 + POSIX 自声明原型一行
（fileno/fdopen 先例形，mkstemp 在 stdlib.h POSIX 面）。
tmpnam 形需静态缓冲块模型（strerror_cache 先例可仿）+
计数/随机名生成 + buf 写回 + NULL 形，且语义本身是
竞态面：镜像等于把不安全 API 带进面内，名字唯一性只能
近似，差分探针须避具体名字（remove-eval 已定价）。

## 选项定价（请 muse 裁）

- A mkstemp 子集（推荐）：解释器一分支约 40–60 行 +
  emit_c 直连集补名与 POSIX 原型 + 探针两例（interp
  mkstemp a、emit_c mkstemp a 同源差分，避具体名字、
  验 fd 可写读、模板改写、坏模板 -1/EINVAL 形）。
  关闭具名临时路径可用性分叉且只进安全形；tmpnam/
  tempnam 保登记不推荐（glibc 自警告）。
- B A + tmpnam：约 +40–60 行静态缓冲模型 + 直连集补名。
  完整 stdio 面，但引入竞态 API 与 errno 残留怪形，
  收益仅兼容旧代码。
- C 只补直连集 tmpnam/mkstemp：C 端可用、解释器仍拒，
  分叉反转，不推荐。
- D 保登记：三名分叉登记不变，具名临时路径继续无面；
  tmpfile 匿名形已覆盖多数临时文件用途。

## 全量

本段现跑 **893 passed; 1 failed; 0 skipped**，失败名
`tls server asm 1302 mtls openssl`（既往 flaky 名，
与本段无关；基线 894/0）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、
tmpnam A/B/C/D 待 muse 裁；__errno_location 保登记；
recv sentinel 已裁保不变（63269）；剩余 stub 209 名
全已裁集，待镜像 0。
