# PROBE-SPEC ruili-c panic 残差三类收口（2026-12-23）

muse relay 83159 派单探针规格。配套 DESIGN-
ruili-c-panic-residual-closure-20261223.md
（下称 DESIGN，PQ 编号同该稿）。本稿只写规格，
不运行探针、不构建、不改 lib/ 与 test/。基线
4548f4014c132f64beeef7919c20cd56570e4713，
分支 ruili-c-panic-residual-design。

## 口径

- 三端：interp（run_module，stdout/stderr 回调
  分开捕获）、emit_c（build-c + cc，stdout/
  stderr 分文件）、emit_asm（build-asm + as/ld，
  同）。每形三端同源 SA 程序；构造中 extern
  签名以 test/test_sci.ml 既有 pin 形为准
  （如 sa_unicode_normalize test:3077、
  sa_num_add_checked :8134、sa_assert_eq_i64
  与 panic/panic_msg :136609-136680），实施段
  落 pin 前先核签名现形，不新造签名。
- 期望列为收口目标形（DESIGN 推荐全取时）；
  fail-before 列为基线现形预期分叉（静态推导，
  实施段实测为准，实测与预期不符先登记再改）。
- rc 为 wait status 解码：exited n 记 n，
  signaled s 记 -s。stdout 期望除注明外为空；
  带前缀形 stdout=`pre\n`（panic 前
  sa_print_bytes 写出，锁 flush/保留形）。
- stderr 逐字节：`\n` 为 0x0A；101 形 interp
  允许细节后缀（DESIGN 1A 等价类），记
  `…bounds[ (block <id> @ <off> + <w>)]\n`，
  id 不锁值、off/w 锁值。
- 每形 pin 名建议 `panicres <组><号> <名>`，
  三端同名一 pin（rc+stdout+stderr 三比）；
  现有 r22 P1b 6 名不改名、不删。

## A 组 101 细节（DESIGN 一）

| 号 | 触发构造 | 期望 rc / stderr（目标） | fail-before 分叉形 |
|---|---|---|---|
| A1 | alloc 16 后负偏移 load（ptr_add -8，load i64） | 229 / interp `PANIC: code=101 memory access out of bounds (block <id> @ -8 + 8)\n`；C 同前缀无后缀；ASM 登记 -11 无文（PQ7） | C 无后缀（等价类内）；ASM -11 |
| A2 | alloc 16 后 past-cap load（偏移 1073741824，load i64） | 229 / 后缀 `@ 1073741824 + 8`；C 无后缀 | 同 A1 |
| A3 | 宽度形：偏移 1073741824 load u8 / store i32 两子形 | 229 / 后缀宽 1 / 4 | C 无后缀 |
| A4 | data-cap 形：memcpy 类 extern len=1073741825（取一 data-cap 点，如 sa_mem_copy） | 229 / interp 后缀形或哨兵形以对应臂为准（实施段先核该臂 interp 形再定 pin）；C 规范文 | 触发对应性未核前不锁 interp 文 |
| A5 | pipe 形：pipe(out) out 为 past-cap 偏移指针 | 229 / 后缀宽 8 | C 对应臂形待核（pipe C 守卫形） |
| A6 | waitpid 形：status 指针 past-cap 偏移 | 229 / 后缀宽 4 | 同 A5 |
| A7 | socketpair 形：sv 指针 past-cap 偏移 | 229 / 后缀宽 8 | 同 A5 |
| A8 | stdout 前缀 + A1 | stdout=`pre\n`，余同 A1 | ASM stdout 保留、stderr 空、rc -11 |
| A9 | 恰界不触发：偏移 1073741816 load i64（off+w=cap） | rc0、stderr 空（三端值形以零增长/shadow 形为准，单锁不 panic） | ASM 裸读该址可能 -11（登记，不锁 ASM） |

内部 OOM 6 点（DESIGN 一表）无用户触发构造，
不设探针；以代码审计 + 注释登记覆盖，故障
注入另议。

## B 组 第二文本（DESIGN 二，段 P-A）

每码规范文/第二文各一形，interp/C 双端锁，
ASM 列目标（B2 后）与现形。

| 号 | 触发构造 | 期望 rc / stderr | fail-before |
|---|---|---|---|
| B1 | Alloc 界外：alloc -1（或 >1GiB） | 235 / `PANIC: code=107 allocation size out of range\n` | ASM 无文（rc 同）；interp/C 已等 |
| B2 | malloc(-1) | 235 / `PANIC: code=107 malloc size negative\n` | C 误给 allocation 文；ASM 返 null 不 panic（面差登记，PQ7） |
| B3 | growvec_new(8,1) 后 push 两次 | 255 / `PANIC: code=1215 growvec push exceeds reservation\n` | ASM rc191 无文 |
| B4 | growvec_new(8,1) 后 extend 2 元 slice | 255 / `PANIC: code=1215 growvec extend exceeds reservation\n` | C 误给 push 文；ASM rc191 无文 |
| B5 | growvec_new(8, 2^60)（reservation 溢出） | 128 / `PANIC: code=1216 growvec reservation overflow\n` | ASM rc192 无文 |
| B6 | growvec extend add_len 使 len+add 溢出（slice len 伪造近 INT64_MAX） | 128 / `PANIC: code=1216 growvec extend overflow\n` | C 误给 reservation 文；ASM rc192 无文 |
| B7 | sa_unicode_normalize("a",1,form=99,out,cap) | 250 / `PANIC: code=1402 sa_unicode_normalize: invalid form code\n` | ASM 无文 rc 同 |
| B8 | sa_unicode_normalize("\xFF",1,0,out,cap) | 250 / `PANIC: code=1402 sa_unicode_normalize: invalid UTF-8 input\n` | C 误给 form 文；ASM 无文 |
| B9 | UTF-8 截断形 "\xE2\x82" len2 form0；过长形 "\xC0\x80"；代理形 "\xED\xA0\x80" 三子形 | 250 / 同 B8 文 | 同 B8（锁 11 点中不同拒点） |
| B10 | unicode 空输入 len0 form99 | rc0 返 0、stderr 空（form 不校验，interp.ml:30460） | C len<=0 先返 0 同；ASM 待核 |
| B11 | 借码形（PQ3）：unicode text=null len1 form0 | 目标待 PQ3 裁（推荐对齐 interp bytes_of_ptr 形）；现形登记：interp 105/101 形、C 1402 form 文、ASM 待核 | 三端分叉登记，不锁目标 |
| B12 | stdout 前缀 + B8 | stdout=`pre\n` 余同 B8 | C 文误、ASM 无文 |

## C 组 ASM 动态形（段 P-B1）与内部形（P-B0/P-B2）

| 号 | 触发构造 | 期望 rc / stderr | fail-before |
|---|---|---|---|
| C1 | panic(7) | 135 / `PANIC: code=7 panic\n` | ASM 无文 rc 同 |
| C2 | panic(105)（撞内部码） | 233 / `PANIC: code=105 panic\n`（不取码表文） | ASM 无文 |
| C3 | panic(0) / panic(127) / panic(128) 三子形 | 128/255/128 / 码文原样打印 | ASM 无文 rc 同 |
| C4 | panic(-1) | 255 / `PANIC: code=-1 panic\n` | ASM 无文；C 有符号打印已等 |
| C5 | panic(INT64_MIN) | 128 / `PANIC: code=-9223372036854775808 panic\n`（转换边界） | ASM 无文 |
| C6 | panic_msg(7,"boom",4) | 135 / `PANIC: code=7 boom\n` | ASM 仅 `boom` 无前缀/换行 |
| C7 | panic_msg(7,"boom\n",5) | 135 / `PANIC: code=7 boom\n\n` | ASM 仅 `boom\n` |
| C8 | panic_msg(7,"",0) 空文 | 135 / `PANIC: code=7 \n`（码后空格+换行） | ASM 空 stderr |
| C9 | panic_msg 无 msg/len 形（语法允许时） | 同 C8 | ASM 空 |
| C10 | panic_msg(7,"a\0b",3) 内嵌 NUL | 135 / `PANIC: code=7 a\0b\n` 逐字节 | ASM 仅 `a\0b`；interp/C 已等预期 |
| C11 | panic_msg 超长文 100000 字节 'x' | 135 / 前缀+100000 x+`\n` 全量（write 循环锁） | ASM 单次 write 管道下可能截断；interp/C 全量 |
| C12 | panic_msg(7,ptr,-1) 负 len | PQ6 目标：135 / `PANIC: code=7 \n`（空文形） | interp 空文形；C fwrite 超长 UB；ASM write 失败近空 |
| C13 | panic_msg(7,ptr,2^40) 超长 len 不可读 | PQ6 目标同 C12 | interp 空文；C 可能 -11；ASM 至多前缀页 |
| C14 | assert_eq(5,6,777)；assert_eq_at 同形子形 | 137（128+(777&127=9)）/ `PANIC: code=777 assert_eq\n` | ASM 无文 rc 同 |
| C15 | assert_eq(5,5,777) 不触发 | rc0 stderr 空 | 三端已等预期 |
| C16 | sdiv 10,0；srem/udiv/urem 零除子形 | 228 / `PANIC: code=100 division by zero\n` | ASM 无文 |
| C17 | sa_num_add_checked(INT64_MAX,1)；sub/mul 溢出子形 | 239 / `PANIC: code=9001 arithmetic overflow\n` | ASM rc169 无文（P-B0 先红） |
| C18 | chan_make 后 close 再 chan_send（109 形，构造以既有 chan pin 为准） | 237 / `PANIC: code=109 sa_task: send on closed channel\n` | ASM 无文 rc 同；interp 形 sa_task 与 chan 名对应待核 |
| C19 | realloc(ptr,-1)；sa_mem_realloc(ptr,-1) 子形 | 180 / `PANIC: code=1704 realloc size negative\n` | ASM rc40 无文（登记，PQ7） |
| C20 | sa_std_process_abort() | 登记形：interp/C 134+`PANIC: code=134 abort\n`；ASM -6 无文 | 现形即登记形（PQ8） |
| C21 | abort() libc 名 | 登记形：interp 134+文；C -6 无文；ASM 待核（stub/直连形） | 残项19 P3 登记 |
| C22 | stdout 前缀 + C6 | stdout=`pre\n` 余同 C6 | ASM stderr 仅用户文 |
| C23 | 无 panic 程序（return 0）体积形 | rc0；ASM 产物不含 panic helper/串（发射条件锁，emit-text pin） | helper 无条件发射时红 |

## D 组 边界与回归形

| 号 | 触发构造 | 期望 | fail-before/注 |
|---|---|---|---|
| D1 | panic_msg 文含尾多换行 "x\n\n" len3 | `PANIC: code=7 x\n\n\n` | ASM 仅用户文 |
| D2 | panic_msg 文为纯空格/制表 | 原样透传+恒补换行 | 同上 |
| D3 | 用户 panic 码 1402/1215（撞第二文码） | 文 "panic" 不取规范/第二文 | ASM 无文；防分流回归 |
| D4 | Try_op 非 fallible status=7 | PQ9 登记形：C 135+`PANIC: code=7 panic\n`；interp/ASM 返值形待核锁现形 | 三端分叉登记 |
| D5 | 未知 extern 调用 | 登记形：interp Runtime_error rc1 文 `error[Runtime]: …`；ASM exit99 无文；C 守卫响亮形 | 面差登记 |
| D6 | null load | 233 / `PANIC: code=105 null or invalid pointer dereference\n` | ASM -11 无文（PQ7） |
| D7 | 既有 r22 P1b 6 名全形 | 原期望不变 | 回归锁，任一红即停段 |
| D8 | 语料 stderr 附带计数复跑（478 口径） | mismatch（rc/stdout）不变；stderr 不同例按 101 等价/abort/SIGSEGV/expected-pointer 分类计数 | 与残项22 计数 19 对照 |

## 段与探针映射

- 段 P-A（第二文本）：B2/B4/B6/B8/B9 先红，
  B1/B3/B5/B7/B10 防误伤，D3/D7 回归。
- 段 P-B0（ASM rc）：B3/B4/B5/B6/C17 的 ASM
  rc 先红（191/192/169 -> 255/128/239）。
- 段 P-B1（ASM 动态文）：C1-C15/C22 先红，
  C12/C13 随 PQ6 裁定定目标。
- 段 P-B2（ASM 内部文）：B1/B3-B9/C16/C18
  的 ASM stderr 先红，C23 体积锁。
- 段 P-C（101 等价类）：A1-A9 形锁 + D8
  归一计数。
- 登记不锁目标：B11/C19/C20/C21/D4/D5/D6
  （PQ3/PQ7/PQ8/PQ9 裁后转锁）。

## 证据与纪律

- 构造/签名依据：test/test_sci.ml:3077、
  :8134、:8657、:136609-136680；源码行号见
  DESIGN 证据节。本稿只新增本文档；未运行
  任何探针，fail-before 为静态预期。lib/test
  零改动，未推送、未发 relay、未改水位。
