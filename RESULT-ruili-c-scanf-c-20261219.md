# RESULT ruili-c scanf C（2026-12-19）

scanf-eval 选项 C 执行段。基线 ruili-c 头
53170ff81774b85f61c2e8ca864308515caffd95（已推送远程，全量 879/0），
本机 ~/workspace/ocaml-sci，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）。
探针 scratch ~/workspace/ocaml-sci-tmp/scanf-c/，glibc 语义两份 C 探针
顺序实测。

## 提交链

- checkpoint 9f8f040（探针入 test_sci，+464 行）
- 实现 5070232（lib/interp.ml、lib/emit_c.ml 直连集两名 + POSIX 原型）
- 探针修正（期望串转义，见报告）
- 本 RESULT 提交为新头（见报告）

## 实现

解释器两分支 getline/getdelim；emit_c libc 直连集补两名，
getline/getdelim 为 POSIX 名、-std=c99 无声明，生成 C 在 stdio.h 后
自带原型两行（非 _WIN32，libc 已声明处为兼容重声明，fileno A 形复用；
ssize_t/size_t 以 long/unsigned long 同型声明）。

- 所有权写回：lineptr/n 槽各 8 字节，行缓冲为 malloc 同块模型
  （free 可回收，扩容保块 id 同 realloc 形，旧指针别名失效同 glibc
  realloc 登记）；cap 扩至容纳（max(120, need)，cap 具体值不逐值
  对齐 glibc 120 起步/恰 need 扩容，评估已登记，探针只查 cap>=need）。
- EOF/读错误零字节返 -1：已有缓冲时 ptr/cap/内容不变（glibc 实测），
  无缓冲或 cap=0 时仍分配初始缓冲并写回（glibc 空文件 cap=120 实测）；
  只写流 -1 且 error 指示置、EOF 指示清（glibc 实测）。
- 末行无分隔符读满撞 EOF 置 EOF 指示；ungetc pushback 消费；
  delim 取低字节（';'+256 与 -1 实测）；嵌入 NUL 计入长度、尾 NUL 追加；
  空行返 1；已有小缓冲长行扩容、内容完整。
- null lineptr/n 槽、null/坏/已关闭 stream、坏 cap（负/超 1GiB）、
  野 line 缓冲响亮拒（glibc -1 EINVAL/UB，安全侧，同既有 stdio 形）。

## 探针与全量

新探针三例（emit_c scanf_c C 差分、interp scanf c 同源、
interp scanf c loud 五形：null lineptr、null n、null stream、
getdelim null stream、关闭后 getline）。
差分面：首行/空行/getdelim ';'/末行/EOF -1 同 ptr 同 cap、
小缓冲扩容、ungetc 后 getline、delim 0、只写流、嵌入 NUL。

- 手工 fail-before：解释器 unknown extern 'getline' rc1；
  build-c 两名为 POSIX 名 c99 无声明、弱 stub 可编译，运行诊断
  stub rc1（评估实测形，非 cc 冲突）。
- fail-before 全量 880 passed; 2 failed; 0 skipped，恰两新探针，
  loud 先绿，无 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）逐字节 diff 一致 rc0。
- pass-after 首跑两新探针期望串转义多换行（生成脚本切分误），
  修正后期望与双端实测一致；重跑全量
  882 passed; 0 failed; 0 skipped，无失败名
  （882 = 基线 879 + 三新探针；suite 残留已删未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待 muse 裁；
scanf 族 A/B/C 全闭；tmpnam 不推荐；perror errno 建模范围、
scanf stdin pushback 跨界、fdopen 所有权混用、freopen null path/
未知 mode、getline cap 具体值分叉登记；recv sentinel 已裁保
不变（63269）；剩余 stub 209 名全已裁集，待镜像 0。
