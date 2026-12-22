# PROBE-SPEC ruili-c mismatch DIR held3 收口（2026-12-23）

muse relay 83256 派单独立设计段探针规格。
基线 b5f84a898b6d08f85a7546a7a150efa646fe9328、
分支 ruili-c-dir-held3-design。只写规格不运行：
本稿未运行任何探针、未构建、未跑 suite；
fail-before 为静态预期（依据 DESIGN
ruili-c-dir-held3-closure-20261223 现状盘点与
既有 RESULT 实测登记），实施段逐形先实测锁
现形再改。lib/test 零改动。E 组为 inventory166
放行后才可运行的形，本段及 D0/D1 段不得运行
E 组的用户面 opendir 构造（166 held 边界）。

## 判定口径（三端通用）

- 每形记五元组：wait 形（exited N / signaled S，
  不只 shell 码）、stdout 逐字节、stderr 逐字节、
  返回值/errno 预置读回（预置 42，沿 inventory
  151/168 口径）、续行与否（响亮停后 print 不得
  出现）。
- 响亮同形判定（D1 目标）：interp 与 emit_c 皆
  exited1、stderr 含同一响亮文整行
  （`closedir: no DIR source in the interpreter
  yet (opendir unimplemented)` 或 readdir 同形，
  DQ4 裁定文形）、stdout 逐字节等。ASM 端在
  D2 前为 stub99 登记形，不入双端同形判定，
  单独锁现形（D 组）。
- known-fork 判定（D0）：三例逐名对名单
  （hash+形+双端现形），aa9973f338 标非等价，
  不得因归一掩盖新同形分叉——新 hash 出现同
  文分叉即报新 mismatch，不自动入名单。
- 构造以既有 pin 源形为准：closedir loud /
  readdir loud / readdir loud nonnull 字面量
  （test/test_sci.ml:40892-40901、:43661-43680）、
  closedir_src（:40850-40891）、readdir_src
  rt 辅助形（:43471-43660）；新形只换触发行/
  前置行，不发明语法。
- 单次测试上限 10 分钟；信号形（SIGABRT/
  SIGSEGV 预期）须子进程隔离跑，core dump
  关闭或限额防盘耗（实施段环境口径随 RESULT
  登记）；目录形探针自清理（168 pin 先例）。

## A 组 语料三例现形锁（D0）

| 号 | 触发构造 | 目标（D0 后） | fail-before 预期现形 |
|---|---|---|---|
| A1 | 0222a233a8 原形：stack_alloc 16 -> closedir(buf) | 名单登记形：interp exited1+响亮文 / C signaled6；pin 锁双端 | 同目标（现形即登记形，残项18 分类表 #73） |
| A2 | ede20be5ee 原形：readdir(0) | interp exited1+响亮文 / C signaled11，登记 | 同目标（分类表 #78） |
| A3 | aa9973f338 原形：stack_alloc 16 -> readdir(buf)，不查 de | interp exited1+响亮文 / C exited0（de=NULL、errno 20 须加读回行核，见 C3）；登记标非等价 | 同目标（分类表 #77；errno 20 为 inventory168 全零缓冲实测登记，本形 buf 是否全零实施段实测锁） |
| A4 | A1-A3 各加前置 print 与后置 print | stdout 只含前置行（响亮/信号端）；A3 的 C 端含后置行（rc0 续行形明示） | 静态预期同目标，未实测 |

## B 组 合法对照形（不得回归）

| 号 | 触发构造 | 目标 | fail-before |
|---|---|---|---|
| B1 | closedir_src 原形：closedir(0) 两次、errno 预置 42 | 双端 exited0、逐字 `fails=0 e=22,22`（已有 pin） | 已等；D1 后须不变（NULL 真形不被守卫抢） |
| B2 | readdir_src 原形：rt sa_test_opendir 供给 DIR、枚举四项、EOF 两次、closedir | emit_c exited0 逐字 `fails=0 cnt=4 matched=4 clean=0,0,0 e=42,42`（已有 pin）；interp 无此面（rt 名非 interp 面，登记） | 已成立；D1 后须不变（外来真 DIR 放行锁，D-E 全响亮的否决证据形） |
| B3 | B2 变体：枚举中途 closedir 后再 readdir（rt DIR） | emit_c de=NULL、errno 9 EBADF（168 实测登记形）；interp 登记无面 | 静态预期，未实测；D1 放行形须保此 glibc 形不被守卫改文 |
| B4 | sa_fs 目录扫描名（core 面）对新建目录 | 三端条目表同值（既有 pin 面），不经 DIR 用户面 | 已成立面；防 D1/D2 误伤 helper 内部 DIR 循环（emit_c :34550-34589） |

## C 组 D1 窄守卫形（DQ3 裁准后）

| 号 | 触发构造 | 目标（D1 后） | fail-before 预期现形 |
|---|---|---|---|
| C1 | A1 形（stack buf closedir） | 双端 exited1+同响亮文（先红后绿） | C signaled6（A1） |
| C2 | A2 形（readdir NULL） | 双端 exited1+同响亮文 | C signaled11（A2） |
| C3 | A3 形加 de/errno 读回 print | 双端 exited1+同响亮文、无读回行 | C exited0、de=NULL/e=20 预期（A3） |
| C4 | alloc 堆缓冲（非 stack）-> closedir/readdir 各一 | 双端响亮同形（registry inbound 堆形覆盖核） | C signaled6 / exited0 或 signaled 形，实施段实测锁；若堆形不可解析则 D1 范围收缩登记 |
| C5 | 缓冲内部指针（buf+8）-> closedir/readdir | 响亮同形（inbound 内部形）或登记漏判 | 未实测；漏判不产错值（glibc 信号/NULL 形），但须登记守卫边界 |
| C6 | 已释放 alloc 缓冲 -> closedir/readdir | 响亮同形或登记（registry 注销后不可解析形） | 未实测；判定门：不得静默续跑出值，信号形可登记 |
| C7 | 野指针常量（如 12345）-> closedir/readdir | 放行真 libc：C signaled11（168 野指针实测登记）/ interp exited1，known-fork 登记不变 | 同目标；防 D1 扩成全响亮（D-E） |
| C8 | B2 rt DIR 形（外来真 DIR） | 放行真枚举，B2 逐字不变 | 同目标；D1 误判即红、段停报 |
| C9 | closedir(0)（B1）与 readdir(0)（C2）对照 | 前者 -1/22 真形、后者响亮拒，两名 NULL 形不对称明示 | 现 B1 已等、C2 为 signaled11 |
| C10 | 守卫懒发射核：不含两名的程序生成 C | 无守卫 helper/串增（体积口径随 RESULT） | 实施段实测；沿残项21 懒发射登记口径 |

C 组判定门：C1-C3 全绿且 B1/B2/C8 不变，
D1 才算收语料 3 例；C4-C6 任一漏判须在
RESULT 登记守卫边界（漏判形仍为信号/NULL
登记形、无静默错值），不得宣称全形统一。

## D 组 ASM 现形锁（D0 登记、D2 修）

| 号 | 触发构造 | 目标 | fail-before 预期现形 |
|---|---|---|---|
| D1 | A1 形 build-asm + as/ld | D0 锁现形登记；D2 后响亮文形（DQ5） | 静态推断 exited99 空文（stub，未实测） |
| D2 | A2/A3 形 ASM 端 | 同 D1 | 同推断 exited99 |
| D3 | B1 形 ASM 端（closedir NULL） | D2 后 -1/22 同值；D0 锁现形 | 推断 exited99（NULL 真形 ASM 亦无） |
| D4 | opendir 名 ASM 端（仅声明+调用形，166 前只锁 stub 现形、不构造真枚举） | D0 锁现形；真形随 166/D2 | 推断 exited99 |

## E 组 D2 真 DIR 形（166 放行后规格登记，本段不运行）

| 号 | 触发构造 | 目标（D2 后） | 依据 |
|---|---|---|---|
| E1 | opendir 新建目录（aaa.txt/bbb/ccc 链接）-> readdir 枚举 -> EOF 两次 -> closedir | 条目按名匹配、d_type 形、EOF NULL/errno 不动、closedir 0/errno 不动，三端同值（顺序按名集判定） | 168 :24-33 实测登记、readdir_src pin 形 |
| E2 | opendir 缺失路径 / 普通文件路径 | NULL + errno 形（实施段探针先测 glibc 形再定） | 无既有登记，166 段 fail-before 先行 |
| E3 | 活 DIR 二次 closedir；closedir 后 readdir | 二次响亮（安全侧）；readdir NULL/EBADF(9) | 151 :17-19、168 :34-36 实测登记 |
| E4 | 先 close 底层 fd 再 readdir/closedir | readdir NULL/EBADF(9)；closedir 形实施段实测 | 168 :34-35 |
| E5 | A1-A3 误用形复跑 | 双端（+ASM）响亮同形，语料 3 例转 match_loud 或登记形 | D1 形在 D2 注册表校验下保持 |
| E6 | 大目录枚举（条目数千级）perf 形 | 注册表查表开销读数随 RESULT，不设本稿阈值 | DESIGN 风险节登记 |

## F 组 sweep 归一形（D0/AB0/PQ10 口径）

| 号 | 构造 | 目标 | fail-before |
|---|---|---|---|
| F1 | 语料 478 复扫（r18 口径） | mismatch 9 中 DIR3 转 known-fork 解释例、abort1 按 AB0、cap5 按挂起树登记不变；新 mismatch 逐名报 | mismatch 9 未归一（残项20/22/23） |
| F2 | 人造新 hash 同文分叉（改 A1 前置行）入扫 | 报新 mismatch、不自动入名单 | 无名单机制（静态预期） |
| F3 | stderr 纳入比对复扫（PQ10 形） | DIR3 stderr 差按名单解释、aa997 非等价标注可见 | stderr 附带计数 19 例含 DIR3（残项22） |

## 段映射

- D0 段：A 组 + B 组回归 + D 组锁现形 + F 组。
- D1 段（DQ3 裁准后）：C 组先红后绿 + A/B/F
  复跑；C8/B2 红即停报。
- D2 段（166 放行后）：E 组 + D 组转绿 + A5
  形（E5）+ 全量 suite/语料复扫。
每段 fail-before pin 先行、单次测试上限
10 分钟、RESULT 登记读数口径（wait 形分记
signaled/exited、errno 预置值明示）。
