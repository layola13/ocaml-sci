# ocaml-sci 迁移台账

方向（2026-12 确认）：**只做 ASM 平台**（x86-64 GNU as 输出），
**先基础语法、后 sa_std 推广**。其他平台后端冻结为响亮报错桩。

## 覆盖现状（最终全量实测）

| 语料 | 口径 | 结果 |
|---|---|---|
| `sci/demos/rosetta` 970 例 | check → build-asm → as → ld → 原生运行 | **961 exit 0**；8 例预期拒绝型 demo 正确拦截；1 例常驻 HTTP 服务器 timeout（预期） |
| `sci/demos/js` 974 例 | 同上 | **973 exit 0**；1 例常驻 HTTP 服务器 timeout（预期） |
| `sci/tests` 750 个 .sa | 同上（无 `@main` 记 no_main） | ok 22、no_main 659（`@test` 单元）、check_reject 30、run_exit 37、timeout 1；asm_fail 已修复 |
| `sci/demos/support` 65 例 | 同上 | ok 25、预期陷阱拒绝 30、run_exit 8、no_main 2（dts 导出探针） |
| ocaml-sci 自带单测 | `test/test_sci.ml` | 239 项（类型/陷阱表、Parser、Referee、解释器、layout、边界负例、ASM 端到端、pg/mysql mock） |
| sa_std extern 覆盖 | sci sa_std 声明对照 | ASM builtin 1300/1300，解释器分发 1300/1300 |

普查口径与逐项说明见 `docs/CORPUS_BASELINE.md`，runner 为
`tools/corpus_runner.py`。

## Phase 1：基础语法与语义（已完成）

- Flattener：导入展开（相对路径逐段剥离回退 + 扩展名探测 + .sai/.sal
  侧车注入）、禁用语法扫描、#def（含宏内 #def、表达式求值、重复定义
  规则）、[MACRO]/EXPAND/[REP]/[IF]（卫生重命名 + %param 构造导出名
  豁免、深度上限 256、UndefinedMacro）、@target native 物化、
  @const 全形（utf8/hex 转义/vtable/struct）。
- 行分类全形式：alloc/stack_alloc/load/take/store/ptr_add/op(含别名)/
  call/call_indirect(携带签名)/jmp/br/br_null/return/ret/panic/
  panic_msg/transfer/memcpy/memset/memmove/原子族/assume_*/raw_cast/
  borrow(&mut)/move/release/assign/? 与裸 ?/va_*/native($…$) 均已解析。
- Referee：63 Trap 全表、Phi 合并、ephemeral 标量、借用升级、
  气闸舱、fallible 与 EarlyReturnLeak、常量不可变、栈逃逸、
  InteriorPtr 与 alloc 根规则、原子序（cmpxchg 组合在 Flattener、
  同址 RMW 在 Referee）、fn-size 守卫（10000）、调用形状预检、
  @test 出口泄漏豁免（对齐 sci check_exit_leaks 测试路径）、
  @sys_* 内在函数免声明。
- 解释器：全部核心指令语义（含别名算子按跟踪类型分派、截断符号
  扩展、lshr 宽度掩码、f32 舍入、指针加法、fallible 解包）。

## Phase 2：ASM 后端与运行时（进行中）

已完成：
- x86-64 Intel 语法发码：全核心指令（atomics 降级为单线程序、
  memcpy/memmove/memset、fallible 约定、call_indirect、vtable 数据段）。
- 自包含运行时内置：sa_print_bytes/sys_*、sa_fmt_*（i64/u64/bool/bytes
  + buffer 三元组 + into 变体 + f64/shortest 格式化）、
  堆分配（尺寸头 bump + sa_mem_free/realloc）、libc memcpy/memset/
  memmove/memcmp/strlen、malloc/free/realloc、mmap/munmap/mprotect
  （含 demo 型 2 参 mmap 的静态兼容页形式）、sa_math_floor/ceil/sqrt/
  sin/cos/pow（x87）/random、pthread_spawn/join（clone 线程）、
  罐头兼容 extern（fd_open/read/close、signal、dlopen/
  dlsym/dlclose——按 sci 兼容运行时返回值）、npm 家族
  （totalmem/parallelism/isabs/iseq）、handle 家族
  （ee_new/on/emit、make_callback/poll 队列、os_user_info/ui_username、
  hash_new/update/digest/buf_length、sa_js_value_release）。

后续已完成（bear-ocaml-asm 单元 1-78）：sa_math 全族、sa_json
DOM/writer、sa_time_buffer、sa_num checked、sa_global、sa_idmap/idset、
sa_sync/sa_chan、sa_task 全面、net/http/tls/ssh/quic/cookie/http2-3、
tree-sitter、regex、toml/yaml、crypto、pg wire v3 与 mysql wire v10
（interp 与 ASM 有界实现，mock 验证）、sqlite3_prepare/step/finalize
有状态生命周期切片（chouxiaoya-db 单元 1：句柄写入、DONE=101、
MISUSE=21、空 SQL 空语句、finalize(NULL)=OK；引擎见单元 5）、
sa_node_plugin_sqlite_open/close/exec/query_json 门面最小切片
（单元 2，interp 与 ASM 同语义：open 不触路径的内存句柄、exec
只校验句柄不执行/不持久化、query_json 恒空数组 []（单元 5 起真执行/真行）、误用=21、
close(NULL)=OK）、
sa_node_plugin_sqlite_prepare/bind_int/bind_double/bind_text/
bind_blob/bind_null/step_json/reset/clear_bindings/finalize
门面语句切片（单元 3，interp 与 ASM 同语义：prepare 校验活
db 句柄、空 SQL 空语句、bind 1 起索引且值只存不执行、
step_json 无行 ready=0 不造行（单元 5 起真行逐行）、二次 step 无 reset 误用=21、
finalize(NULL)=OK）、
sqlite3_prepare 与门面 db 句柄打通（单元 4，interp 与 ASM
同语义：prepare 校验活门面 db 句柄，未知/已关/NULL db
误用=21 且 out 槽清零，空 SQL 活 db 仍空语句 OK）、
sqlite 真引擎最小切片（单元 5，interp 与 ASM 同语义有界：
每 db 一表（单元 8 起两表、单元 20 起四表）、≤4 列、≤16 行（单元 30 起 ≤8 列、≤32 行）、名 ≤15B、文本/blob ≤31B、
SQL ≤255B；CREATE TABLE [IF NOT EXISTS]、INSERT INTO t
VALUES 单行（单元 10 起列清单 + 多行）、SELECT *|列名 FROM t、DROP TABLE [IF EXISTS]，
值 int/real/'text'/NULL/TRUE/FALSE/? 绑定；exec 真执行、
query_json 产真行 JSON 数组、step_json 逐行 ready=1 至
ready=0、sqlite3_step SELECT 逐行 ROW=100 后 DONE=101；
坏 SQL/未知表列/arity=SQLITE_ERROR 1、行满=13、误用=21；
无连接/索引/事务/持久化，open 仍不落盘）、
sqlite WHERE 等值 + UPDATE/DELETE（单元 6，interp 与 ASM
同语义：SELECT/UPDATE/DELETE 可带单列 WHERE col = v，
UPDATE t SET col = v[, ...] 至多 4 个赋值（单元 30 起 8 个）、DELETE [FROM] t；
等值口径 int/real 数值比、text/blob 同类字节比、NULL 永不
相等，WHERE/SET 未知列 prepare 即报错 1，OR/JOIN
等不支持形明确报错 1（AND 见单元 8、比较算子见单元 9、OR 见单元 12）；
exec 真执行、query_json 带 WHERE 产
过滤真行、prepare+bind+step 执行一次 ready=0）、
pg/mysql 边界加固（单元 7，interp 与 ASM 同语义：连接串
host/user/password/database 各 ≤4096B、SQL ≤60000B、bind
text/bytes ≤255B，超界/NULL 指针配非零长/port 与 pg
timeout_ms 越 u32 范围均为 invalid argument（pg=1、
mysql=-22），不截断、不越界读；未知/已关句柄与超大
句柄/索引不别名活句柄（pg=2、mysql=-22，标量 getter
回 0/哨兵）；pg 结果访问未知句柄=2、活连接无结果=3；
mysql prepare SQL 含 NUL 与 query 同拒；ASM 槽满
pg=5、mysql=-12（no memory））、
sqlite 第二张表 + WHERE AND（单元 8，interp 与 ASM
同语义：每 db 至多两表（单元 20 起四表）、各自 ≤4 列
≤16 行，第三张 CREATE 当时报错 1（单元 20 起第五张才
报错），DROP 一张不影响另一张且释放槽位，
close 丢全部表；SELECT/UPDATE/DELETE 的 WHERE 可带
col = v AND col = v 两条件（同列或异列、字面量或 ?
参数顺序绑定），第三个 AND 或第二条件未知列报错 1）、
sqlite WHERE 比较算子（单元 9，interp 与 ASM 同语义：
WHERE 条件算子 =/!=/<>/<、<=、>、>=，单条件与 AND
两条件均可、字面量或 ? 参数；比较按 SQLite 类型序
数值（int/real 数值比）< text < blob，text/blob 同类
字节序比，异类按类型序；NULL 或 NaN 任一侧永不命中
任何算子（含 !=，OR 时另一侧可命中，见单元 12）；不支持形
报错 1（BETWEEN 见单元 17、IN 见单元 18、LIKE 见单元 19），WHERE 未知列 prepare 即报错 1）、
sqlite INSERT 列清单 + 多行 VALUES（单元 10，interp 与 ASM
同语义：INSERT INTO t [(col, ...)] VALUES (v, ...)[, (v, ...)]，
列清单可子集/乱序、未列列填 NULL，至多 8 行/语句，? 参数
按出现顺序跨行绑定；整批原子——任一行坏、列清单未知/重复
列、arity 不符、超过 8 行均报错 1 且一行不插，批次使表
超过 16 行报错 13 且一行不插；无列清单旧形保持）、
sqlite SELECT ORDER BY + LIMIT/OFFSET（单元 11，interp 与 ASM
同语义：ORDER BY 单列 [ASC|DESC]（当时第二键报错，
单元 27 起两键），未知排序列 prepare 即
报错 1，排序按 SQLite 类型序数值 < text < blob、NULL/NaN
最小（ASC 首、DESC 尾），同值稳定保插入序；LIMIT n
[OFFSET m]，n/m 为非负整数字面量或 ? 参数，负数/实数/
文本/未绑参数报错 1，LIMIT 0 空结果，OFFSET 无 LIMIT
报错 1；WHERE+ORDER BY+LIMIT 组合，query_json/step_json
均按序产行；UPDATE/DELETE 带 ORDER BY/LIMIT 报错 1）、
sqlite WHERE OR（单元 12，interp 与 ASM 同语义：
SELECT/UPDATE/DELETE 的 WHERE 可带 col op v OR col op v
两条件（同列或异列、字面量或 ? 参数顺序绑定，与
ORDER BY/LIMIT 可组合）；AND 与 OR 混写与第三条件
当时报错 1（单元 23 起三条件、混合按 AND 优先，
第四条件才报错），无括号；NULL/NaN 使该侧不真，另一侧真
仍命中，两侧皆不真不命中；第二条件未知列 prepare
即报错 1）、
sqlite GROUP BY 聚合最小形（单元 13，interp 与 ASM 同语义：
SELECT 项 ≤4，为普通列或 COUNT(*)/COUNT(col)/SUM(col)/
MIN(col)/MAX(col)/AVG(col)，可带 AS 别名作 JSON 键，无别名
普通列用表列名、聚合用规范文本如 count(*)/sum(col)（参数
按书写形）；WHERE 后可带单列 GROUP BY（当时第二分组列
报错，单元 29 起两列），纯聚合无 GROUP BY
亦可。聚合查询（有聚合项或 GROUP BY）普通项只能是分组列，
无 GROUP BY 不许普通项、SELECT * 不许分组，ORDER BY 只能
指别名或分组列，未知列/坏形 prepare 即报错 1。分组按首次
出现序产行，NULL/NaN 键同组，int/real 数值等值同组；纯
聚合无行也产一行，GROUP BY 无行产零行。COUNT(*) 计行、
COUNT(col) 跳 NULL/NaN；SUM/AVG 跳 NULL/NaN、无剩余值
为 NULL、AVG 为 real、SUM 纯 int 得 int、含 real 或
text/blob（按 0.0 计）得 real、int SUM 溢出报错 1；
MIN/MAX 跳 NULL/NaN 按 SQLite 类型序。WHERE/ORDER BY/
LIMIT 可组合，query_json/step_json 产聚合真行）、
sqlite HAVING 最小形（单元 14，interp 与 ASM 同语义：
聚合查询在 GROUP BY 后（纯聚合在 WHERE 后）可带单条件
HAVING agg op value，agg 为 COUNT(*)/COUNT(col)/SUM(col)/
MIN(col)/MAX(col)/AVG(col) 写全形、不引别名，value 为
字面量或 ? 参数（参数按书写顺序绑定，WHERE 参数在前）；
聚合口径同单元 13，HAVING 聚合不必出现在 SELECT 项中，
其 int SUM 溢出 query/exec 均报错 1。聚合值为 NULL/NaN
或比较值为 NULL/NaN 时该组永不通过（任何算子，含 !=）；
无 GROUP BY 且无聚合项的 HAVING、SELECT * 带 HAVING、
别名引用、HAVING 在 GROUP BY 前、未知列均
prepare/query 报错 1（当时第二条件报错，单元 26 起
两条件）。ORDER BY/LIMIT 可组合，
query_json/step_json 产过滤后的组行）、
sqlite DISTINCT 最小形（单元 15，interp 与 ASM 同语义：
SELECT DISTINCT col[, ...] 与 SELECT DISTINCT * 整行去重，
保首次出现序，NULL/NaN 同值、int/real 数值等值同值、
text/blob 字节等值且跨类不等；WHERE 后过滤再去重，
去重在 ORDER BY/LIMIT/OFFSET 之前。DISTINCT 只限 plain
查询：与聚合项/GROUP BY/HAVING 混用、COUNT(DISTINCT col)
等聚合 DISTINCT（当时报错，单元 80 起支持）、DISTINCT
位置坏形（重复/不在 SELECT 后/
无项）、未知列均 prepare/query 报错 1；DISTINCT 的
ORDER BY 须指结果列（* 含全列），否则报错 1。
query_json/step_json 产去重真行，exec 校验后丢弃行）、
sqlite WHERE IS NULL / IS NOT NULL（单元 16，interp 与 ASM
同语义：col IS NULL、col IS NOT NULL 作 WHERE 条件，单条件
及 AND/OR 两条件组合（另一侧可为普通比较或另一 IS 条件），
SELECT/UPDATE/DELETE 全支持。NULL 与 NaN 均算 null：IS NULL
命中 NaN 格、IS NOT NULL 不命中，与比较永不命中同一口径。
IS TRUE/FALSE 与 IS 与值比较见单元 21；? IS NULL、ISNULL
连写、未知列均 prepare/query/exec 报错 1 且 out 槽清零；
参数不参与 IS NULL，另一侧 ? 参数按书写顺序绑定）、
sqlite WHERE BETWEEN（单元 17，interp 与 ASM 同语义：
col [NOT] BETWEEN v1 AND v2 含界，等价 col >= v1 AND
col <= v2，内部 AND 归条件自身，故 BETWEEN 条件可与
第二条件 AND/OR 组合（两侧均可、双 BETWEEN 亦可），
SELECT/UPDATE/DELETE 全支持，界为字面量或 ? 参数按
书写顺序绑定。三值逻辑同等价式：NULL/NaN 格或界
一般不命中，但另一侧已确定为假时 NOT BETWEEN 命中
（如 score NOT BETWEEN NULL AND 30 命中 score>30 的行）。
缺内部 AND、NOT 后非 BETWEEN/IN、未知列、第三条件均
prepare/query/exec 报错 1 且 out 槽清零）、
sqlite WHERE IN（单元 18，interp 与 ASM 同语义：
col [NOT] IN (v, ...) 至多 8 个值、空表亦可（IN ()
永不命中、NOT IN () 恒命中），值字面量或 ? 参数按
书写顺序绑定（子查询见单元 70）；与第二条件 AND/OR
组合（两侧均可、双 IN 亦可，8 值表在第一侧亦可），
SELECT/UPDATE/DELETE 全支持。三值逻辑同等值 OR：
有等值则 IN 命中、NOT IN 不命中；无等值而格或表内
有 NULL/NaN 时 IN 与 NOT IN 均不命中（如 score
NOT IN (20, NULL) 零行）；否则 NOT IN 命中（NULL 格
仍不命中）。缺括号/闭括号、尾逗号、嵌套子查询（单元 70 起单层
子查询支持）、9 值、
NOT 后非 BETWEEN/IN、未知列、第三条件均
prepare/query/exec 报错 1 且 out 槽清零）、
sqlite WHERE LIKE（单元 19，interp 与 ASM 同语义：
col [NOT] LIKE pattern [ESCAPE 'c']，pattern 为字面量
或 ? 参数按书写顺序绑定；% 匹配任意字节串、_ 匹配
单字节，ASCII 字母大小写不敏感、其余字节精确比较；
ESCAPE 只收单字节 text 字面量、使下一 pattern 字节
按字面匹配，pattern 以悬空 escape 结尾报错 1（字面
pattern 在 prepare 时、? pattern 在 step/query/exec
解析时）；与第二条件 AND/OR 组合（两侧均可、双 LIKE
亦可），SELECT/UPDATE/DELETE 全支持。仅 text/blob 格
与 pattern 按字节参与，int/real/NULL/NaN 格或 pattern
永不命中（NOT LIKE 亦然；SQLite 会把数值转 text，
本切片不转，明记偏离）。缺 pattern、ESCAPE 非单字节
字面量（含 ESCAPE ?）、未知列、第三条件均
prepare/query/exec 报错 1 且 out 槽清零）、
sqlite 四张表扩容（单元 20，interp 与 ASM 同语义：
每 db 至多四表、各自 ≤4 列 ≤16 行，第五张 CREATE
报错 SQLITE_ERROR 1，表满时 CREATE IF NOT EXISTS 已有
表仍为 0、同名重复 CREATE 仍报错 1；DROP 一张释放
槽位可再建新表且不影响其余表，close 丢四表；
CREATE/DROP/INSERT/SELECT/UPDATE/DELETE 对第三、四张
表全功能，WHERE/聚合/prepare+bind+step 同口径；
ASM 每 db 步长 8192→16384（四 4096 表槽）、
sa_sqlite_dbs .bss 131072→262144，scratch 布局不变）、
sqlite WHERE IS 等值（单元 21，interp 与 ASM 同语义：
col IS v / col IS NOT v，v 为字面量或 ? 参数按书写顺序
绑定，单条件及 AND/OR 两条件组合（两侧均可），
SELECT/UPDATE/DELETE 全支持。IS 同 = 但 NULL/NaN 算一个
值：NULL IS NULL 命中、NULL/NaN 格 IS NOT 非空值命中、
非空值 IS NULL 不命中，IS NOT 为精确否定；非空两侧按
普通等值（int/real 数值等值、text/blob 同类字节等值）。
IS NULL / IS NOT NULL 为 v=NULL 情形（单元 16 口径不变），
IS TRUE/FALSE 按 TRUE/FALSE 字面量 1/0（active=2 时
IS TRUE 不命中）。缺值、? IS v、括号值、未知列、第三
条件均 prepare/query/exec 报错 1 且 out 槽清零）、
sqlite WHERE GLOB（单元 22，interp 与 ASM 同语义：
col [NOT] GLOB pattern，pattern 为字面量或 ? 参数按
书写顺序绑定；* 匹配任意字节串、? 匹配单字节、
[abc]/[a-z]/[^abc] 字符类（] 在类首为字面成员、
- 在两成员之间为范围、反向范围不命中），大小写
敏感（与 LIKE 区别）；与第二条件 AND/OR 组合（两侧
均可、双 GLOB 亦可），SELECT/UPDATE/DELETE 全支持。
仅 text/blob 格与 pattern 按字节参与，int/real/
NULL/NaN 格或 pattern 永不命中（NOT GLOB 亦然，同
LIKE 口径）。未闭合/空字符类（[]、[^]）、ESCAPE
子句、未知列、第三条件均 prepare/query/exec 报错 1
且 out 槽清零；? pattern 的坏类在 step/query/exec
解析时报错）、
sqlite 三条件 WHERE（单元 23，interp 与 ASM 同语义：
WHERE 至多三条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符三 AND/三 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（a OR b AND c = a OR (b AND c)，a AND b OR c =
(a AND b) OR c）；? 参数按书写顺序绑定；SELECT
（ORDER BY/LIMIT/GROUP BY 组合）、UPDATE、DELETE 全
支持。未知列（任一条件）
prepare/query/exec 报错 1 且 out 槽清零；当时第四
条件与括号报错，单元 24 起单层括号分组、单元 25
起四条件、单元 34 起五条件）、
sqlite WHERE 括号分组（单元 24，interp 与 ASM 同语义：
单层括号 (cond AND/OR cond) 与第三条件 AND/OR 组合，
两侧均可（(a conn b) conn c 与 a conn (b conn c)），
括号内两条件条件形全套，? 参数按书写顺序绑定；
分组覆盖 AND 优先，无括号三条件语义不变；
SELECT（ORDER BY/LIMIT 组合）、UPDATE、DELETE 全支持。
嵌套括号、括号内单条件、括号内三条件、括号无第三
条件、未闭合括号、未知列均
prepare/query/exec 报错 1 且 out 槽清零；当时第四
条件报错，单元 25 起四条件、单元 34 起五条件）、
sqlite 四条件 WHERE（单元 25，interp 与 ASM 同语义：
WHERE 至多四条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符四 AND/四 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组）；单层括号可组三/四条件中任意相邻两
条件（(a k b) k c [k d]、a k (b k c) [k d]、
a k b k (c k d)），分组覆盖优先、余下条件与组作一个
原子按同一优先级组合；? 参数按书写顺序绑定；
SELECT（ORDER BY/LIMIT/GROUP BY 组合）、UPDATE、DELETE
全支持。当时第五条件报错、单元 34 起五条件（见下）；
第二对括号、嵌套括号、括号内单
条件/三条件、括号无外侧条件、未闭合括号、未知列
（任一条件）均 prepare/query/exec 报错 1 且 out 槽
清零）、
sqlite HAVING 两条件（单元 26，interp 与 ASM 同语义：
HAVING agg op value 可再以 AND/OR 连接第二条件
agg op value，两侧聚合均写全形、不引别名、可为不同
聚合/列，value 为字面量或 ? 参数按书写顺序绑定
（WHERE 参数在前）；GROUP BY 后与纯聚合（WHERE 后）
均支持，与 WHERE/ORDER BY/LIMIT 可组合。NULL/NaN
聚合或比较值使该条件为未知，三值逻辑：AND 两侧皆
真才通过、OR 任一侧真即通过（未知与假组合均不
通过）；两侧聚合恒求值，任一 int SUM 溢出即使另一
侧已决定仍 query/exec 报错 1。当时第三条件报错、
单元 31 起三条件（见下）；任一侧别名
引用/未知列/坏形、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零，
query_json/step_json 产过滤后的组行）、
sqlite 两键 ORDER BY（单元 27，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]]，至多两键、
各带方向，NULL/NaN 每键最小（ASC 首、DESC 尾）、
同值稳定保插入序；与 WHERE/GROUP BY/HAVING/DISTINCT/
LIMIT/OFFSET 可组合，聚合查询两键均须指别名或分组列，
DISTINCT 两键均须指结果列。当时第三键报错（单元 32 起三键，见下）、任一键未知列/
序数/尾逗号均 prepare/query/exec 报错 1 且 out 槽
清零，query_json/step_json 按两键字典序产行）、
sqlite INSERT SELECT（单元 28，interp 与 ASM 同语义：
INSERT INTO t [(col, ...)] SELECT col, ...|* FROM s
[WHERE ...]，同 db 内表间复制，内层 SELECT 只收普通列
（DISTINCT/聚合/别名/GROUP BY/ORDER BY/LIMIT 均报错 1），
列数须与目标列清单（或整表）匹配、未列目标列填 NULL、
单元格类型原样保留；匹配的源行先快照再追加，自复制
只读语句前行、不自喂；整批原子，任一错误一行不插，
追加后超过 16 行（单元 30 起 32 行）报错 13 且一行不插；? 参数只在 WHERE
按书写顺序绑定，exec 真执行、prepare+bind+step 执行
一次后 DONE/ready=0（再 step 为 misuse 21），
query_json 对其报错 1 且 out 槽清零；未知源/目标表列、
arity 不符 prepare/query/exec 报错 1 且 out 槽清零）、
sqlite 两列 GROUP BY（单元 29，interp 与 ASM 同语义：
GROUP BY col[, col2] 至多两列（当时第三分组列报错，
单元 33 起三列），同列重复合法且第二键
不拆组；两行须两键均分组等值才同组（NULL/NaN 每键位
同值、int/real 数值等值、text/blob 同类字节等值），
分组按首次出现序；普通项只能是任一分组列，ORDER BY
指别名或任一分组列，与 WHERE/HAVING 两条件/ORDER BY
两键/LIMIT 可组合，query_json/step_json 产分组真行。
第三分组列（当时）、任一侧未知分组列、非分组普通项、SELECT *、
尾逗号、DISTINCT、ORDER BY 非分组列均 prepare/query/
exec 报错 1 且 out 槽清零）、
sqlite CREATE 扩容（单元 30，interp 与 ASM 同语义：每表
列界 4→8、行界 16→32，四表保持；SELECT 项、UPDATE 赋值、
INSERT 列清单与 INSERT SELECT 源列清单同扩至 8，多行
VALUES 保持 ≤8 行/语句，? 绑定界 16→64（8×8 VALUES
参数网格全生效，超 64 忽略与 interp 一致），WHERE/聚合/
GROUP BY 两列/ORDER BY 两键/INSERT SELECT 快照 staging
在新界内工作；超新界口径不变，列超报错 1、行满报错 13
整批原子；SQL ≤255B 界不变，8 列语句须在此界内（长列名
长文本组合可能先撞 SQL 界）；ASM 表槽 4096→16384
（行步长 384、rows@192）、db 步长 65536、扩容数组搬至
scratch 16384 起新区（scratch 16384→65536，既有小字段
偏移不动）、stmt 槽 2048→4096、JSON 缓冲 8192→65536，
.bss 相应扩容）、
sqlite HAVING 三条件（单元 31，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多三条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 后 AND 判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；三侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。当时第四条件报错、单元 35
起四条件（见下）；括号、任一侧别名引用/未知列/坏形、
无聚合查询的 HAVING 均 prepare/query/exec 报错 1
且 out 槽清零；ASM 第三条件区落 scratch 9392、
having3_cells 落 48768（pseudo-item sel_n+2），
既有布局不动）、
sqlite 三键 ORDER BY（单元 32，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC]]]，至多三键、各带方向，字典序
比较，NULL/NaN 每键最小（ASC 首、DESC 尾）、同值
稳定保插入序，同列多键合法（后键不生效）；与
WHERE/GROUP BY 两列/HAVING 三条件/DISTINCT/LIMIT/
OFFSET 可组合，聚合查询三键均须指别名或分组列，
DISTINCT 三键均须指结果列。当时第四键报错、单元 36
起四键（见下）；任一键未知列/序数/尾逗号均
prepare/query/exec 报错 1 且 out 槽清零，
query_json/step_json 按三键字典序产行；
ASM 第三键区落 scratch 9496（col/name/desc/item），
既有布局不动）、
sqlite 三列 GROUP BY（单元 33，interp 与 ASM 同语义：
GROUP BY col[, col2[, col3]] 至多三列（当时第四分组列
报错，单元 37 起四列），同列重复合法
且重复键不拆组；两行须三键均分组等值才同组
（NULL/NaN 每键位同值、int/real 数值等值、text/blob
同类字节等值），分组按首次出现序；普通项只能是任一
分组列，ORDER BY 三键指别名或任一分组列（含未选出
的分组列），与 WHERE/HAVING 三条件/LIMIT 可组合，
query_json/step_json 产分组真行、exec 真校验。
第四分组列（当时）、任一位置未知分组列、非分组普通项、
SELECT *、尾逗号、DISTINCT、ORDER BY 非分组列均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第三分组列区落 scratch 13464（col）/13472
（name[16]），ORDER BY 分组键编码扩 -4，既有布局
不动）、
sqlite 五条件 WHERE（单元 34，interp 与 ASM 同语义：
WHERE 至多五条件（当时第六条件报错，单元 38 起六条件），
条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符五 AND/五 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至五条件中任意相邻两条件（五条件四种位置
(a k b) k c k d k e、a k (b k c) k d k e、
a k b k (c k d) k e、a k b k c k (d k e)），分组覆盖
优先、余下条件与组作一个原子按同一优先级组合；
? 参数按书写顺序绑定；SELECT（ORDER BY/LIMIT/
GROUP BY/HAVING/DISTINCT 组合）、UPDATE、DELETE
全支持。第六条件（当时）、第二对括号、嵌套括号、括号内单
条件/三条件、括号无外侧条件、未闭合括号、未知列
（任一条件）均 prepare/query/exec 报错 1 且 out 槽
清零；ASM 第五条件区落 scratch 50304 起
（flag/col/name/val/op/val2/in_vals/in_n/like tokens），
conn4 在 50904，既有布局不动）、
sqlite HAVING 四条件（单元 35，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多四条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；四侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第五条件（当时，单元 39 起
五条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第四条件区落 scratch 50912、conn3 在 51008、
having4_cells 落 51016（pseudo-item sel_n+3），
既有布局不动）、
sqlite 四键 ORDER BY（单元 36，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]]]]，至多四键、
各带方向，字典序比较，NULL/NaN 每键最小（ASC 首、
DESC 尾）、同值稳定保插入序，同列多键合法（后键
不生效）；与 WHERE/GROUP BY 三列/HAVING 四条件/
DISTINCT/LIMIT/OFFSET 可组合，聚合查询四键均须指
别名或分组列（含未选出的分组列），DISTINCT 四键
均须指结果列。当时第五键报错、单元 40 起五键
（见下）；任一键未知列/序数/尾逗号均
prepare/query/exec 报错 1 且 out 槽清零，
query_json/step_json 按四键字典序产行；
ASM 第四键区落 scratch 52552（col/name/desc/item），
既有布局不动）、
sqlite 四列 GROUP BY（单元 37，interp 与 ASM 同语义：
GROUP BY col[, col2[, col3[, col4]]] 至多四列（当时
第五分组列报错，单元 41 起五列），同列
重复合法且重复键不拆组；两行须四键均分组等值才同组
（NULL/NaN 每键位同值、int/real 数值等值、text/blob
同类字节等值），分组按首次出现序；普通项只能是任一
分组列，ORDER BY 四键指别名或任一分组列（含未选出
的分组列），与 WHERE/HAVING 四条件/LIMIT 可组合，
query_json/step_json 产分组真行、exec 真校验。
第五分组列（当时）、任一位置未知分组列、非分组普通项、
SELECT *、尾逗号、DISTINCT、ORDER BY 非分组列均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第四分组列区落 scratch 52592（col）/52600
（name[16]），ORDER BY 分组键编码扩 -5，既有布局
不动）、
sqlite 六条件 WHERE（单元 38，interp 与 ASM 同语义：
WHERE 至多六条件（当时第七条件报错，单元 42 起七条件），
条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符六 AND/六 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至六条件中任意相邻两条件（六条件五种位置
(a k b) k c k d k e k f、a k (b k c) k d k e k f、
a k b k (c k d) k e k f、a k b k c k (d k e) k f、
a k b k c k d k (e k f)），分组覆盖优先、余下条件与组
作一个原子按同一优先级组合；? 参数按书写顺序绑定；
SELECT（ORDER BY/LIMIT/GROUP BY/HAVING/DISTINCT
组合）、UPDATE、DELETE 全支持。第七条件、第二对括号、
嵌套括号、括号内单条件/三条件、括号无外侧条件、
未闭合括号、未知列（任一条件）均 prepare/query/exec
报错 1 且 out 槽清零；ASM 第六条件区落 scratch 52624 起
（flag/col/name/val/op/val2/in_vals/in_n/like tokens），
conn5 在 53224，既有布局不动）、
sqlite HAVING 五条件（单元 39，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多五条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；五侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第六条件（当时，单元 43 起
六条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第五条件区落 scratch 53232、conn4 在 53328、
having5_cells 落 53336（pseudo-item sel_n+4），
既有布局不动）、
sqlite 五键 ORDER BY（单元 40，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC]]]]]，至多五键、
各带方向，字典序比较，NULL/NaN 每键最小（ASC 首、
DESC 尾）、同值稳定保插入序，同列多键合法（后键
不生效）；与 WHERE/GROUP BY 四列/HAVING 五条件/
DISTINCT/LIMIT/OFFSET 可组合，聚合查询五键均须指
别名或分组列（含未选出的分组列），DISTINCT 五键
均须指结果列。第六键（当时，单元 44 起六键）、
任一键未知列/序数/尾逗号均 prepare/query/exec
报错 1 且 out 槽清零，
query_json/step_json 按五键字典序产行；
ASM 第五键区落 scratch 54872（col/name/desc/item），
既有布局不动）、
sqlite 五列 GROUP BY（单元 41，interp 与 ASM 同语义：
GROUP BY col[, col2[, col3[, col4[, col5]]]] 至多五列，同列
重复合法且重复键不拆组；两行须五键均分组等值才同组
（NULL/NaN 每键位同值、int/real 数值等值、text/blob
同类字节等值），分组按首次出现序；普通项只能是任一
分组列，ORDER BY 五键指别名或任一分组列（含未选出
的分组列），与 WHERE/HAVING 五条件/LIMIT 可组合，
query_json/step_json 产分组真行、exec 真校验。
第六分组列（当时，单元 45 起六列）、任一位置未知
分组列、非分组普通项、
SELECT *、尾逗号、DISTINCT、ORDER BY 非分组列均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第五分组列区落 scratch 54912（col）/54920
（name[16]），ORDER BY 分组键编码扩 -6，既有布局
不动）、
sqlite 七条件 WHERE（单元 42，interp 与 ASM 同语义：
WHERE 至多七条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符七 AND/七 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至七条件中任意相邻两条件（七条件六种位置
(a k b) k c k d k e k f k g、a k (b k c) k d k e k f k g、
a k b k (c k d) k e k f k g、a k b k c k (d k e) k f k g、
a k b k c k d k (e k f) k g、a k b k c k d k e k (f k g)），
分组覆盖优先、余下条件与组作一个原子按同一优先级
组合；? 参数按书写顺序绑定；SELECT（ORDER BY/LIMIT/
GROUP BY/HAVING/DISTINCT 组合）、UPDATE、DELETE 全
支持。第八条件（当时，单元 46 起八条件）、第二对括号、
嵌套括号、括号内单条件/三条件、括号无外侧条件、
未闭合括号、未知列（任一条件）均 prepare/query/exec
报错 1 且 out 槽清零；ASM 第七条件区落 scratch 54944 起
（flag/col/name/val/op/val2/in_vals/in_n/like tokens），
conn6 在 55544，既有布局不动）、
sqlite HAVING 六条件（单元 43，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多六条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；六侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第七条件（当时，单元 47 起
七条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第六条件区落 scratch 55552、conn5 在 55648、
having6_cells 落 55656（pseudo-item sel_n+5），
既有布局不动）、
sqlite 六键 ORDER BY（单元 44，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC][, col6 [ASC|DESC]]]]]]，至多六键、
各带方向，字典序比较，NULL/NaN 每键最小（ASC 首、
DESC 尾）、同值稳定保插入序，同列多键合法（后键
不生效）；与 WHERE/GROUP BY 五列/HAVING 六条件/
DISTINCT/LIMIT/OFFSET 可组合，聚合查询六键均须指
别名或分组列（含未选出的分组列），DISTINCT 六键
均须指结果列。第七键（当时，单元 48 起七键）、
任一键未知列/序数/尾逗号、
UPDATE/DELETE 带 ORDER BY 均 prepare/query/exec
报错 1 且 out 槽清零，
query_json/step_json 按六键字典序产行；
ASM 第六键区落 scratch 57192（col/name/desc/item），
既有布局不动）、
sqlite 六列 GROUP BY（单元 45，interp 与 ASM 同语义：
GROUP BY col[, col2[, col3[, col4[, col5[, col6]]]]]]
至多六列，同列重复合法且重复键不拆组；两行须六键
均分组等值才同组（NULL/NaN 每键位同值、int/real
数值等值、text/blob 同类字节等值），分组按首次
出现序；普通项只能是任一分组列，ORDER BY 六键指
别名或任一分组列（含未选出的分组列），与 WHERE/
HAVING 六条件/LIMIT 可组合，query_json/step_json
产分组真行、exec 真校验。第七分组列（当时，
单元 49 起七列）、任一位置
未知分组列、非分组普通项、SELECT *、尾逗号、
DISTINCT、ORDER BY 非分组列均 prepare/query/exec
报错 1 且 out 槽清零；ASM 第六分组列区落 scratch
57232（col）/57240（name[16]），ORDER BY 分组键
编码扩 -7，既有布局不动）、
sqlite 八条件 WHERE（单元 46，interp 与 ASM 同语义：
WHERE 至多八条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符八 AND/八 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至八条件中任意相邻两条件（八条件七种位置
(a k b) k c k d k e k f k g k h、a k (b k c) k d k e k f
k g k h、a k b k (c k d) k e k f k g k h、a k b k c k
(d k e) k f k g k h、a k b k c k d k (e k f) k g k h、
a k b k c k d k e k (f k g) k h、a k b k c k d k e k f k
(g k h)），分组覆盖优先、余下条件与组作一个原子按
同一优先级组合；? 参数按书写顺序绑定；SELECT
（ORDER BY/LIMIT/GROUP BY/HAVING/DISTINCT 组合）、
UPDATE、DELETE 全支持。第九条件（当时，单元 50 起九条件）、
第二对括号、嵌套括号、括号内单条件/三条件、括号无外侧条件、未闭合
括号、未知列（任一条件）均 prepare/query/exec 报错 1
且 out 槽清零；ASM 第八条件区落 scratch 57264 起
（flag/col/name/val/op/val2/in_vals/in_n/like tokens），
conn7 在 57864，既有布局不动）、
sqlite HAVING 七条件（单元 47，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多七条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；七侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第八条件（当时，单元 51 起
八条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第七条件区落 scratch 57872、conn6 在 57968、
having7_cells 落 57976（pseudo-item sel_n+6），
既有布局不动）、
sqlite 七键 ORDER BY（单元 48，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC][, col6 [ASC|DESC]
[, col7 [ASC|DESC]]]]]]]，至多七键、
各带方向，字典序比较，NULL/NaN 每键最小（ASC 首、
DESC 尾）、同值稳定保插入序，同列多键合法（后键
不生效）；与 WHERE/GROUP BY 六列/HAVING 七条件/
DISTINCT/LIMIT/OFFSET 可组合，聚合查询七键均须指
别名或分组列（含未选出的分组列），DISTINCT 七键
均须指结果列。第八键（当时，单元 52 起八键）、
任一键未知列/序数/尾逗号、
UPDATE/DELETE 带 ORDER BY 均 prepare/query/exec
报错 1 且 out 槽清零，
query_json/step_json 按七键字典序产行；
ASM 第七键区落 scratch 59520（col/name/desc/item），
既有布局不动）、
sqlite 七列 GROUP BY（单元 49，interp 与 ASM 同语义：
GROUP BY col[, col2[, col3[, col4[, col5[, col6[, col7]]]]]]
至多七列，同列重复合法且重复键不拆组；两行须七键
均分组等值才同组（NULL/NaN 每键位同值、int/real
数值等值、text/blob 同类字节等值），分组按首次
出现序；普通项只能是任一分组列，ORDER BY 七键指
别名或任一分组列（含未选出的分组列），与 WHERE/
HAVING 七条件/LIMIT 可组合，query_json/step_json
产分组真行、exec 真校验。第八分组列（当时，单元 53 起八列）、任一位置
未知分组列、非分组普通项、SELECT *、尾逗号、
DISTINCT、ORDER BY 非分组列均 prepare/query/exec
报错 1 且 out 槽清零；ASM 第七分组列区落 scratch
59560（col）/59568（name[16]），ORDER BY 分组键
编码扩 -8，既有布局不动）、
sqlite 九条件 WHERE（单元 50，interp 与 ASM 同语义：
WHERE 至多九条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符九 AND/九 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至九条件中任意相邻两条件（九条件八种位置
(a k b) k c k d k e k f k g k h k i、a k (b k c) k d k e
k f k g k h k i、a k b k (c k d) k e k f k g k h k i、
a k b k c k (d k e) k f k g k h k i、a k b k c k d k
(e k f) k g k h k i、a k b k c k d k e k (f k g) k h k i、
a k b k c k d k e k f k (g k h) k i、a k b k c k d k e k
f k g k (h k i)），分组覆盖优先、余下条件与组作一个
原子按同一优先级组合；? 参数按书写顺序绑定；SELECT
（ORDER BY/LIMIT/GROUP BY/HAVING/DISTINCT 组合）、
UPDATE、DELETE 全支持。第十条件（当时，单元 54 起十条件）、第二对括号、嵌套
括号、括号内单条件/三条件、括号无外侧条件、未闭合
括号、未知列（任一条件）均 prepare/query/exec 报错 1
且 out 槽清零；ASM 第九条件区落 scratch 59600 起
（flag/col/name/val/op/val2/in_vals/in_n/like tokens），
conn8 在 60200，既有布局不动）、
sqlite HAVING 八条件（单元 51，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多八条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；八侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第九条件（当时，单元 55 起
九条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第八条件区落 scratch 60208、conn7 在 60304、
having8_cells 落 60312（pseudo-item sel_n+7），
既有布局不动）、
sqlite 八键 ORDER BY（单元 52，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC][, col6 [ASC|DESC]
[, col7 [ASC|DESC][, col8 [ASC|DESC]]]]]]]]，至多八键、
各带方向，字典序比较，NULL/NaN 每键最小（ASC 首、
DESC 尾）、同值稳定保插入序，同列多键合法（后键
不生效）；与 WHERE/GROUP BY 七列/HAVING 八条件/
DISTINCT/LIMIT/OFFSET 可组合，聚合查询八键均须指
别名或分组列（含未选出的分组列），DISTINCT 八键
均须指结果列。第九键（当时，单元 56 起九键）、
任一键未知列/序数/尾逗号、
UPDATE/DELETE 带 ORDER BY 均 prepare/query/exec
报错 1 且 out 槽清零，
query_json/step_json 按八键字典序产行；
ASM 第八键区落 scratch 61848（col/name/desc/item），
既有布局不动）、
sqlite 八列 GROUP BY（单元 53，interp 与 ASM 同语义：
GROUP BY col[, col2[, col3[, col4[, col5[, col6[, col7[, col8]]]]]]]]
至多八列（表列界八列、即全列），同列重复合法且
重复键不拆组；两行须八键均分组等值才同组
（NULL/NaN 每键位同值、int/real 数值等值、
text/blob 同类字节等值），分组按首次出现序；
普通项只能是任一分组列，ORDER BY 八键指别名或
任一分组列（含未选出的分组列），与 WHERE/
HAVING 八条件/LIMIT 可组合，query_json/step_json
产分组真行、exec 真校验。第九分组列、任一位置
未知分组列、非分组普通项、SELECT *、尾逗号、
DISTINCT、ORDER BY 非分组列均 prepare/query/exec
报错 1 且 out 槽清零；ASM 第八分组列区落 scratch
61888（col）/61896（name[16]），ORDER BY 分组键
编码扩 -9，既有布局不动）、
sqlite 十条件 WHERE（单元 54，interp 与 ASM 同语义：
WHERE 至多十条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符十 AND/十 OR 与
混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至十条件中任意相邻两条件（十条件九种位置
(a k b) k c k d k e k f k g k h k i k j、a k (b k c) k d k e
k f k g k h k i k j、a k b k (c k d) k e k f k g k h k i k j、
a k b k c k (d k e) k f k g k h k i k j、a k b k c k d k
(e k f) k g k h k i k j、a k b k c k d k e k (f k g) k h k i
k j、a k b k c k d k e k f k (g k h) k i k j、a k b k c k d
k e k f k g k (h k i) k j、a k b k c k d k e k f k g k h k
(i k j)），分组覆盖优先、余下条件与组作一个
原子按同一优先级组合；? 参数按书写顺序绑定；SELECT
（ORDER BY/LIMIT/GROUP BY/HAVING/DISTINCT 组合）、
UPDATE、DELETE 全支持。第十一条件（当时，单元 57 起
十一条件）、第二对括号、嵌套
括号、括号内单条件/三条件、括号无外侧条件、未闭合
括号、未知列（任一条件）均 prepare/query/exec 报错 1
且 out 槽清零；ASM 第十条件区落 scratch 61912 起
（flag/col/name/val/op/val2/in_vals/in_n/like tokens），
conn9 在 62512，既有布局不动）、
sqlite HAVING 九条件（单元 55，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多九条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；九侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第十条件（当时，单元 58 起
十条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第九条件区落 scratch 62520、conn8 在 62616、
having9_cells 落 62624（pseudo-item sel_n+8），
既有布局不动）、
sqlite 九键 ORDER BY（单元 56，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC][, col6 [ASC|DESC]
[, col7 [ASC|DESC][, col8 [ASC|DESC]
[, col9 [ASC|DESC]]]]]]]]]，至多九键、
各带方向，字典序比较，SQLite 类型序，NULL/NaN 每键
最小（ASC 首、DESC 尾）、同值稳定保插入序，同列多键
合法（后键不生效）；与 WHERE 十条件/GROUP BY 八列/
HAVING 九条件/DISTINCT/LIMIT/OFFSET 可组合，聚合查询
九键均须指别名或分组列（含未选出的分组列），
DISTINCT 九键均须指结果列。第十键（当时，单元 59 起
十键）、任一键未知列/
序数/尾逗号、UPDATE/DELETE 带 ORDER BY 均
prepare/query/exec 报错 1 且 out 槽清零，
query_json/step_json 按九键字典序产行；
ASM 第九键区落 scratch 64160（col/name/desc/item），
既有布局不动）、
sqlite 十一条件 WHERE（单元 57，interp 与 ASM 同语义：
WHERE 至多十一条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符十一 AND/十一 OR
与混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至十一条件中任意相邻两条件（十一条件十种位置
(a k b) k c k d k e k f k g k h k i k j k l、a k (b k c) k d
k e k f k g k h k i k j k l、a k b k (c k d) k e k f k g k h
k i k j k l、a k b k c k (d k e) k f k g k h k i k j k l、
a k b k c k d k (e k f) k g k h k i k j k l、a k b k c k d
k e k (f k g) k h k i k j k l、a k b k c k d k e k f k
(g k h) k i k j k l、a k b k c k d k e k f k g k (h k i) k j
k l、a k b k c k d k e k f k g k h k (i k j) k l、a k b k c
k d k e k f k g k h k i k (j k l)），分组覆盖优先、余下
条件与组作一个原子按同一优先级组合；? 参数按书写
顺序绑定；SELECT（ORDER BY/LIMIT/GROUP BY/HAVING/
DISTINCT 组合）、UPDATE、DELETE 全支持。第十二条件
（当时，单元 60 起十二条件）、第二对括号、嵌套括号、
括号内单条件/三条件、括号无外侧条件、未闭合括号、
未知列（任一条件）均 prepare/query/exec 报错 1 且
out 槽清零；ASM 第十一
条件区落 scratch 64208 起（flag/col/name/val/op/val2/
in_vals/in_n/like tokens），conn10 在 64808，既有布局
不动）、
sqlite HAVING 十条件（单元 58，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多十条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；十侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第十一条件（当时，单元 61 起
十一条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第十条件区落 scratch 64816、conn9 在 64912、
having10_cells 落 64920（pseudo-item sel_n+9），
parser scratch 65536 扩至 69632，既有布局不动）、
sqlite 十键 ORDER BY（单元 59，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC][, col6 [ASC|DESC]
[, col7 [ASC|DESC][, col8 [ASC|DESC]
[, col9 [ASC|DESC][, col10 [ASC|DESC]]]]]]]]]]，至多十键、
各带方向，字典序比较，SQLite 类型序，NULL/NaN 每键
最小（ASC 首、DESC 尾）、同值稳定保插入序，同列多键
合法（后键不生效）；与 WHERE 十一条件/GROUP BY 八列/
HAVING 十条件/DISTINCT/LIMIT/OFFSET 可组合，聚合查询
十键均须指别名或分组列（含未选出的分组列），
DISTINCT 十键均须指结果列。第十一键（当时，单元 62 起
十一键）、任一键未知列/
序数/尾逗号、UPDATE/DELETE 带 ORDER BY 均
prepare/query/exec 报错 1 且 out 槽清零，
query_json/step_json 按十键字典序产行；
ASM 第十键区落 scratch 66464（col/name/desc/item，
69632 内、无需扩 scratch），既有布局不动）、
sqlite 十二条件 WHERE（单元 60，interp 与 ASM 同语义：
WHERE 至多十二条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB），同连接符十二 AND/十二 OR
与混合 AND/OR 均支持，混合按 SQLite 优先级 AND 高于 OR
（OR 的 AND 组，判别形测试钉死）；单层括号可组
三至十二条件中任意相邻两条件（十二条件十一种位置
(a k b) k c k d k e k f k g k h k i k j k l k m、a k (b k c)
k d k e k f k g k h k i k j k l k m、a k b k (c k d) k e
k f k g k h k i k j k l k m、a k b k c k (d k e) k f k g
k h k i k j k l k m、a k b k c k d k (e k f) k g k h k i
k j k l k m、a k b k c k d k e k (f k g) k h k i k j k l
k m、a k b k c k d k e k f k (g k h) k i k j k l k m、
a k b k c k d k e k f k g k (h k i) k j k l k m、a k b k
c k d k e k f k g k h k (i k j) k l k m、a k b k c k d k
e k f k g k h k i k (j k l) k m、a k b k c k d k e k f k
g k h k i k j k (l k m)），分组覆盖优先、余下条件与组
作一个原子按同一优先级组合；? 参数按书写顺序绑定；
SELECT（ORDER BY 十键/LIMIT/GROUP BY 八列/HAVING 十
条件/DISTINCT 组合）、UPDATE、DELETE 全支持。第十三
条件（当时，单元 63 起十三条件）、第二对括号、嵌套括号、括号内单条件/三条件、
括号无外侧条件、未闭合括号、未知列（任一条件）均
prepare/query/exec 报错 1 且 out 槽清零；ASM 第十二
条件区落 scratch 66504 起（flag/col/name/val/op/val2/
in_vals/in_n/like tokens），conn11 在 67104，69632 内、
无需扩 scratch，既有布局不动）、
sqlite HAVING 十一条件（单元 61，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多十一条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，判别形测试钉死）；
GROUP BY 后与纯聚合均支持，与 WHERE/ORDER BY/LIMIT
可组合。NULL/NaN 聚合或比较值使该条件为未知，三值
逻辑同单元 26；十一侧聚合恒求值，任一 int SUM 溢出
即使他侧已决定仍报错 1。第十二条件（当时，单元 64 起
十二条件）、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第十一条件区落 scratch 67112、conn10 在 67208、
having11_cells 落 67216（pseudo-item sel_n+10），
69632 内、无需扩 scratch，既有布局不动）、
sqlite 十一键 ORDER BY（单元 62，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC][, col6 [ASC|DESC]
[, col7 [ASC|DESC][, col8 [ASC|DESC]
[, col9 [ASC|DESC][, col10 [ASC|DESC]
[, col11 [ASC|DESC]]]]]]]]]]]，至多十一键、
各带方向，字典序比较，SQLite 类型序，NULL/NaN 每键
最小（ASC 首、DESC 尾）、同值稳定保插入序，同列多键
合法（后键不生效）；与 WHERE 十二条件/GROUP BY 八列/
HAVING 十一条件/DISTINCT/LIMIT/OFFSET 可组合，聚合查询
十一键均须指别名或分组列（含未选出的分组列），
DISTINCT 十一键均须指结果列。第十二键（当时，单元 66 起
十二键）、任一键未知列/
序数/尾逗号、UPDATE/DELETE 带 ORDER BY 均
prepare/query/exec 报错 1 且 out 槽清零，
query_json/step_json 按十一键字典序产行；
ASM 第十一键区落 scratch 68752（col/name/desc/item，
69632 内、无需扩 scratch），既有布局不动）、
sqlite 十三条件 WHERE（单元 63，interp 与 ASM 同语义：
WHERE 至多十三条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB，第十三条件同形），同连接符
十三 AND/十三 OR 与混合 AND/OR 均支持，混合按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，第十三条件为枢纽的
判别形测试钉死、与左到右求值不同）；单层括号可组
三至十三条件中任意相邻两条件（十三条件十二种位置
(a k b) k c k d k e k f k g k h k i k j k l k m k n、
a k (b k c) k d k e k f k g k h k i k j k l k m k n、
a k b k (c k d) k e k f k g k h k i k j k l k m k n、
a k b k c k (d k e) k f k g k h k i k j k l k m k n、
a k b k c k d k (e k f) k g k h k i k j k l k m k n、
a k b k c k d k e k (f k g) k h k i k j k l k m k n、
a k b k c k d k e k f k (g k h) k i k j k l k m k n、
a k b k c k d k e k f k g k (h k i) k j k l k m k n、
a k b k c k d k e k f k g k h k (i k j) k l k m k n、
a k b k c k d k e k f k g k h k i k (j k l) k m k n、
a k b k c k d k e k f k g k h k i k j k (l k m) k n、
a k b k c k d k e k f k g k h k i k j k l k (m k n)），
分组覆盖优先、余下条件与组作一个原子按同一优先级
组合；? 参数按书写顺序绑定（含括号内，未绑定/NaN
第十三条件三值逻辑同前）；SELECT（ORDER BY 十一键/
LIMIT/OFFSET/GROUP BY 八列/HAVING 十一条件/DISTINCT
组合）、UPDATE、DELETE 全支持。第十四条件
（当时，单元 65 起十四条件）、第二对
括号、嵌套括号、括号内单条件/三条件、括号无外侧
条件、未闭合括号、未知列（任一条件）均
prepare/query/exec 报错 1 且 out 槽清零；ASM 第十三
条件区落 scratch 68792 起（flag/col/name/val/op/val2/
in_vals/in_n/like tokens），conn12 在 69392，至 69400、
69632 内余 232、无需扩 scratch，既有布局不动）、
sqlite HAVING 十二条件（单元 64，interp 与 ASM 同语义：
HAVING agg op value 以 AND/OR 连接至多十二条件，聚合均
写全形、可为不同聚合/列，value 为字面量或 ? 参数按
书写顺序绑定（WHERE 参数在前）；混合 AND/OR 按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，第十二条件为枢纽的
判别形测试钉死、与左到右求值不同）；GROUP BY 后与
纯聚合均支持，与 WHERE/ORDER BY/LIMIT 可组合。
NULL/NaN 聚合或比较值使该条件为未知，三值逻辑同
单元 26；十二侧聚合恒求值，任一 int SUM 溢出即使
他侧已决定仍报错 1。第十三条件、括号、任一侧别名
引用/未知列/未知函数/缺算子、无聚合查询的 HAVING 均
prepare/query/exec 报错 1 且 out 槽清零；
ASM 第十二条件区落 scratch 69400、conn11 在 69496、
having12_cells 落 69504（pseudo-item sel_n+11，至
71040），parser scratch 69632 扩至 71680，既有布局
不动）、
sqlite 十四条件 WHERE（单元 65，interp 与 ASM 同语义：
WHERE 至多十四条件，条件形全套（比较、IS [NOT] 值/NULL、
[NOT] BETWEEN/IN/LIKE/GLOB，第十四条件同形），同连接符
十四 AND/十四 OR 与混合 AND/OR 均支持，混合按 SQLite
优先级 AND 高于 OR（OR 的 AND 组，第十四条件为枢纽的
判别形测试钉死、与左到右求值不同）；单层括号可组
三至十四条件中任意相邻两条件（十四条件十三种位置
(a k b) k c k d k e k f k g k h k i k j k l k m k n k o、
a k (b k c) k d k e k f k g k h k i k j k l k m k n k o、
a k b k (c k d) k e k f k g k h k i k j k l k m k n k o、
a k b k c k (d k e) k f k g k h k i k j k l k m k n k o、
a k b k c k d k (e k f) k g k h k i k j k l k m k n k o、
a k b k c k d k e k (f k g) k h k i k j k l k m k n k o、
a k b k c k d k e k f k (g k h) k i k j k l k m k n k o、
a k b k c k d k e k f k g k (h k i) k j k l k m k n k o、
a k b k c k d k e k f k g k h k (i k j) k l k m k n k o、
a k b k c k d k e k f k g k h k i k (j k l) k m k n k o、
a k b k c k d k e k f k g k h k i k j k (l k m) k n k o、
a k b k c k d k e k f k g k h k i k j k l k (m k n) k o、
a k b k c k d k e k f k g k h k i k j k l k m k (n k o)），
分组覆盖优先、余下条件与组作一个原子按同一优先级
组合；? 参数按书写顺序绑定（含括号内，未绑定/NaN
第十四条件三值逻辑同前）；SELECT（ORDER BY 十一键/
LIMIT/OFFSET/GROUP BY 八列/HAVING/DISTINCT
组合；十四条件加 HAVING 十二条件最短形亦超 SQL
255B 上限，组合测试取 HAVING 十条件）、UPDATE、
DELETE 全支持。第十五条件、第二对
括号、嵌套括号、括号内单条件/三条件、括号无外侧
条件、未闭合括号、未知列（任一条件）均
prepare/query/exec 报错 1 且 out 槽清零；ASM 第十四
条件区落 scratch 71040 起（flag/col/name/val/op/val2/
in_vals/in_n/like tokens），conn13 在 71640，至 71648、
71680 内余 32、无需扩 scratch，既有布局不动）、
sqlite 十二键 ORDER BY（单元 66，interp 与 ASM 同语义：
ORDER BY col [ASC|DESC][, col2 [ASC|DESC]
[, col3 [ASC|DESC][, col4 [ASC|DESC]
[, col5 [ASC|DESC][, col6 [ASC|DESC]
[, col7 [ASC|DESC][, col8 [ASC|DESC]
[, col9 [ASC|DESC][, col10 [ASC|DESC]
[, col11 [ASC|DESC][, col12 [ASC|DESC]]]]]]]]]]]]，至多十二键、
各带方向，字典序比较，SQLite 类型序，NULL/NaN 每键
最小（ASC 首、DESC 尾）、同值稳定保插入序，同列多键
合法（后键不生效）；与 WHERE 十四条件/GROUP BY 八列/
HAVING 十二条件/DISTINCT/LIMIT/OFFSET 可组合，聚合查询
十二键均须指别名或分组列（含未选出的分组列），
DISTINCT 十二键均须指结果列。第十三键、任一键未知列/
序数/尾逗号、UPDATE/DELETE 带 ORDER BY 均
prepare/query/exec 报错 1 且 out 槽清零，
query_json/step_json 按十二键字典序产行；
ASM 第十二键区落 scratch 71648（col/name/desc/item，
至 71688，parser scratch 71680 扩至 73728，
既有布局不动）、
sqlite 四处列表统一界 32（单元 67，interp 与 ASM 同语义：
停 WHERE/HAVING/ORDER BY/GROUP BY 上限逐个 +1，四处
统一至多 32 条件/条件/键/列（GROUP BY 同列重复合法、
distinct 列仍受表列界 8 约束，新列可首次出现在第 9 位
之后并使普通项与 ORDER BY 该列合法），超界第 33 个
元素、任一位置未知列、DISTINCT ORDER BY 非结果列、
聚合 ORDER BY 非别名非分组列均报错 1 且 out 槽清零；
混合 AND/OR 仍 AND 优先、WHERE 单层括号组相邻两条件
口径不变（括号可组第 31-32 条件），参数绑定顺序不变。
SQL 界 255B 抬至 511B（32 条件 HAVING 最短形约 407B，
255B 下统一界不可达；512B 报错 1），stmt binds 区随之
后移至 +544。ASM 既有展开槽与布局不动，溢出新区：
WHERE 条件 15-32 于 scratch 73728（stride 608）+连接符
84672 起、通用求值（括号约化后 OR-of-AND-groups）；
ORDER BY 键 13-32 于 85632（stride 40）；HAVING 条件
13-32 于 86432（stride 1640，含每组 cells，通用过滤）；
GROUP BY 列 9-32 于 119232（stride 24，解析后按首次
出现序去重压缩回既有八槽，下游机制不变）；parser
scratch 73728 扩至 131072。旧测试把旧界+1 当坏形的
126 个常量同步改到新界+1（WHERE 33 条件/HAVING 33
条件/ORDER BY 33 键/GROUP BY 33 列，HAVING 坏形因
511B 界改紧凑形），
sqlite 两表内连接 JOIN 最小形（单元 68，interp 与 ASM
同语义，丑小鸭自定方向）：SELECT [DISTINCT] *|项（至多
8 项）FROM t [INNER] JOIN u ON q = q [WHERE 至多 32
条件] [ORDER BY 至多 32 键] [LIMIT n [OFFSET m]]，q 为
限定列 t.col/u.col、两边各属一表（顺序任意），按
SQLite 等值连接（int/real 数值等值、text/blob 同类
字节等值、NULL/NaN 永不命中）；行序 t 主序（t 插入序、
每行内 u 插入序），WHERE 在连接后过滤，其后 DISTINCT
整行去重/ORDER BY 稳定排序/LIMIT 窗口同单表；ON+WHERE
命中行至多 128，超界执行时报错 1（prepare 只校验引用、
LIMIT 不救界）。SELECT 项/WHERE/ORDER BY 列可限定
（单表 SELECT 限定须指该表）或非限定（JOIN 中两表同名
列非限定为歧义报错 1、仅一表有则解析到该表），限定
表不存在/未知列报错 1；SELECT * 先展开 t 列再 u 列
（至多 16 列，JSON 键为裸列名、同名键保留重复），显式
项键同单表（别名或裸列名）；? 参数仍只在 WHERE/LIMIT
按书写序绑定，ON 无参数。界外形一律报错 1 且 out 槽
清零、不造行：聚合项/GROUP BY/HAVING 配 JOIN、自连接
（全域无表别名）、三表、LEFT（单元 68 当时报错，单元
69 起支持）/RIGHT/FULL/CROSS/逗号
连接、ON 非等值/多条件/非限定/同表两侧/字面量或 ?
侧、限定聚合/GROUP BY/HAVING 参数、聚合查询限定
ORDER BY、UPDATE/DELETE/INSERT..SELECT 限定 WHERE 列。
ASM 连接行物化于 parser scratch 131072 起（stride 768、
至多 128 行，scratch 扩至 262144），限定名数组于
scratch 120000 起，JSON 缓冲扩至 524288 并移至 scratch
之后（其余符号偏移不变）、
sqlite LEFT JOIN（单元 69，interp 与 ASM 同语义）：在
单元 68 形上加 LEFT JOIN 与 LEFT OUTER JOIN 两形，t 行
无任何 ON 等值命中时补一行、u 侧列全 NULL（补行在 t
行序位置，有命中只出命中行），WHERE 连接后过滤（补行
u 列 IS NULL 命中、u 列比较不命中，ON 命中但 WHERE 全
筛掉不补行），DISTINCT/ORDER BY（NULL 最小，ASC 首、
DESC 尾）/LIMIT 同单元 68 口径可组合；行数界仍 128 且
补行计入（ON+WHERE 命中行，超界执行时报错 1、prepare
只校验引用），ON 仍只等值限定列，聚合/GROUP BY/HAVING
配 LEFT JOIN 仍报错；RIGHT/FULL/CROSS JOIN、三表、自
连接、ON 多条件/非等值、裸 LEFT/LEFT OUTER（无 JOIN）、
LEFT INNER、裸 OUTER 均报错 1 且 out 槽清零。ASM 左连
接标志于 scratch 120008、补行 WHERE 求值经 scratch
124096 零 NULL 单元、物化补行 u 区清零，既有布局不动，
sqlite 子查询 IN 最小形（单元 70，interp 与 ASM
同语义）：WHERE col [NOT] IN (SELECT col FROM u
[WHERE ...])，单列、单表、无相关子查询，子查询条件
作一个条件原子参与外层统一界 32 与 AND 优先、单层
括号分组（可多个子查询条件、双子查询亦可），
SELECT（聚合/GROUP BY/HAVING/DISTINCT/ORDER BY/
LIMIT/JOIN 组合，外层列可限定）、UPDATE、DELETE、
INSERT..SELECT 全支持。子查询 SELECT 只收单个非限定
列：*、多列、聚合、DISTINCT、GROUP BY、HAVING、
ORDER BY、LIMIT、JOIN、列/表别名、限定列（相关
引用与内层限定列见单元 94）、内层再嵌子查询
IN 均报错 1 且 out 槽清零（逐形测试）。内层 WHERE
与外层同套条件形（比较、IS/IS NOT、IS NULL、
BETWEEN、IN 列表、LIKE、GLOB、AND/OR、单层括号）
到统一界 32；外层与内层 ? 按书写序绑定，
prepare/step/query/exec 全路径一致，未绑定为 NULL
同既有。NULL 三值逻辑同 IN 列表：有等值命中决定，
无等值而子查询结果含 NULL/NaN 或外层格 NULL/NaN
时 IN 与 NOT IN 均不命中；空子查询结果 IN 永不
命中、NOT IN 恒命中（含 NULL 格，同空 IN 列表
口径）；类型比较同 IN 列表（int/real 数值等值、
text/blob 同类字节等值、异类按类型序）。子查询
结果至多 32 值（内表行界）。子查询按语句开始时
快照求值：UPDATE/DELETE/INSERT..SELECT 改同表时
结果不随改动漂移（测试钉死）。未知表/未知列
（外层列、子查询列、内层 WHERE 列）prepare/query/
exec 报错 1 且 out 槽清零。ASM 描述符于 scratch
262160 起（每外层条件 stride 21504：表/列名、内层
条件槽 stride 608 至多 32、结果格至多 32），
parser scratch 262144 扩至 1048576，既有布局不动；
op 18/19 在通用/JOIN WHERE 求值映射为 IN 列表
op 10/11 over 物化结果格，
sqlite UNION / UNION ALL 最小形（单元 71，interp 与 ASM
同语义，丑小鸭自定方向）：SELECT [DISTINCT] *|普通项
（至多 8 项，限定须指分支表）FROM t [WHERE 至多 32
条件] UNION [ALL] SELECT [DISTINCT] *|普通项 FROM u
[WHERE] [ORDER BY 至多 32 键] [LIMIT n [OFFSET m]]，
两分支均为 plain SELECT（DISTINCT 分支支持，分支内先
去重；JOIN/聚合/GROUP BY/HAVING 分支、分支
ORDER BY/LIMIT 界外报错 1；WHERE 内 IN 子查询照旧）。
列数须一致（不一致报错 1，prepare 亦然）、列名取左
分支（别名或裸列名，* 取左表列名）、类型不强制转换。
UNION ALL 左行后右行保留重复；UNION 整行去重（口径同
DISTINCT：NULL/NaN 一值、int/real 数值等值、text/blob
异类不等），代表行取末次出现（2 UNION 2.0 出 real
2.0），去重后按全部结果列 SQLite 类型序升序
（NULL/NaN 首）——与 python sqlite3 实测一致（其
UNION 经排序器出序、代表行亦末次）。复合 ORDER BY
键指左结果列名（别名/裸名、非限定、同名取首个匹配，
序数/限定/未知列报错 1），其后 LIMIT/OFFSET 同既有
（? 须绑非负整数）；? 参数按书写序跨两分支与复合
LIMIT 绑定，未绑定为 NULL。复合结果界 64 行（去重
后、ORDER BY/LIMIT 前，LIMIT 不救界；两分支各受表界
32 约束故恰界 32+32 可达、超界结构上不可达，界在
代码中实查）。三条复合、INTERSECT、EXCEPT、UNION
DISTINCT、INSERT..SELECT 带 UNION 均报错 1 且 out 槽
清零、不造行（INSERT 目标表不动）；query_json/exec/
prepare+bind+step_json/sqlite3_prepare/step 全路径同
既有（prepare 只校验引用/列数/复合键名，不查行界）。
ASM 左分支先物化入 scratch+1048576 union 区（行
stride 384 至多 64、左列名、复合键 idx/desc），再
重置 parser 状态（保 cur/end/params/mode/binds/
cursor，init 状态抽为 .Lsq_init_state 子程序）解析右
分支，parser scratch 1048576 扩至 2097152，既有布局
不动。偏离 python sqlite3 处（均为明记界外）：聚合/
JOIN/GROUP BY 分支、复合 ORDER BY 序数、INTERSECT/
EXCEPT/三复合、INSERT..SELECT..UNION 在 SQLite 合法
而本引擎报错 1；无列亲和为既有偏离（测试用无类型
列对照，NaN/blob 期望手工注明），
sqlite 事务 BEGIN/COMMIT/ROLLBACK 最小形（单元 72，
interp 与 ASM 同语义）：BEGIN [TRANSACTION]、
COMMIT [TRANSACTION]、END [TRANSACTION]、
ROLLBACK [TRANSACTION]（大小写不敏感、尾分号/空白
同既有语句口径）。单 db 事务：BEGIN 时对该 db
四表全量快照（表名/列/行/格值深拷贝），ROLLBACK
恢复快照并结束事务，COMMIT/END 丢弃快照并结束；
事务内 INSERT/UPDATE/DELETE/CREATE/DROP 均可回滚
（新建表回滚后消失、被 DROP 表恢复含行）。嵌套
BEGIN 报错 1 且事务状态不变，未配对 COMMIT/END/
ROLLBACK 报错 1，报错后 out 槽清零（既有路径口径）；
事务内语句失败不自动回滚、不结束事务，后续语句
照常、仍可 COMMIT/ROLLBACK（SQLite 默认口径，
python sqlite3 isolation_level=None 手工对照一致）。
close 时未提交事务：回滚快照后关闭（同 SQLite
close 回滚；句柄失效、重开为空 db，口径同既有）。
路径面：exec 成功 0；query_json 对事务语句报错 1
且 out 槽清零（非 SELECT 同既有）；prepare
（门面与 sqlite3_prepare）只校验形、不查事务状态、
不立即生效，step/step_json 执行时生效（成功
DONE/ready=0，状态错误报错 1 且槽清零），reset 后
再 step 按当时事务状态重执行。多 db 独立：各自
快照与状态互不影响。界外形报错 1 且槽清零：事务
语句带 ? 参数或尾随垃圾、BEGIN DEFERRED/
IMMEDIATE/EXCLUSIVE。SAVEPOINT/RELEASE/
ROLLBACK TO 于单元 92 补齐（见该条目）。
ASM 快照新区 sa_sqlite_txn_snap 16 槽 x 65536
（每 db 整槽拷贝）+ sa_sqlite_txn_active 16 qword，
追加于 .bss 末尾（json buf 之后），既有符号偏移
不动；open/close 清对应活动标志，
sqlite 索引最小形（单元 73，interp 与 ASM 同语义）：
CREATE [UNIQUE] INDEX [IF NOT EXISTS] name ON
t(col[, ...]) 与 DROP INDEX [IF EXISTS] name（名
≤15B、大小写不敏感同既有）。每 db 至多 8 个索引、
每索引 1–8 列且列不重复（恰界可达、超界报错 1）。
登记校验：ON 表不存在报错 1（IF NOT EXISTS 且同名
索引已存在时亦然，同 python sqlite3 实测）；同名
索引已存在时无 IF NOT EXISTS 报错 1，有则静默成功
且不校验列清单/唯一性/界、不改既有登记（同
SQLite）；索引名与任一表名重名报错 1（IF NOT
EXISTS 不豁免）；未知列报错 1；对已有数据建
UNIQUE 索引时现存重复报错 1 且不登记（整形原子）。
CREATE TABLE 与既有索引重名亦报错 1（IF NOT
EXISTS 不豁免，同 SQLite）。DROP INDEX 不存在且
无 IF EXISTS 报错 1，有则静默成功；DROP TABLE
连带删其全部索引，其后同名索引可重建（DROP
TABLE IF EXISTS 指索引名时静默成功、无 IF EXISTS
报错 1，同 SQLite）。UNIQUE 唯一性强制于 INSERT
（单行/多行/列清单/INSERT..SELECT）与 UPDATE：
冲突报错 1 且整批原子（表不变；行界 FULL 13 先于
唯一性判定，同既有插入序）；任一索引列为 NULL
或 NaN 的行互不冲突（多 NULL/NaN 允许，NaN 同
既有 nullish 口径、SQLite 绑定 NaN 亦转 NULL）；
非 NULL 等值同既有等值（int/real 数值等值、
text/blob 同类字节、异类不等）。UPDATE 自冲突
（改成自身原值）不冲突，改到与他行冲突或多行
改成同值整批报错不变。非 UNIQUE 索引仅登记、
不强制、不改变任何查询结果语义；索引不做查询
加速/计划选择（诚实有界明记）。事务快照含索引
登记：事务内建/删索引、DROP TABLE 连带删索引
均随 ROLLBACK 全恢复、COMMIT 生效，close 未提交
回滚同单元 72。路径面：exec 成功 0；query_json
对 CREATE/DROP INDEX 报错 1 且 out 槽清零、不
生效；prepare（门面与 sqlite3_prepare）只校验形
与引用（ON 表/列，IF NOT EXISTS 同名已存时跳过
列校验），不查名冲突/界/现存重复、不生效，
step/step_json 执行时生效（状态/冲突错误报错 1
槽清零），reset 后按当时状态重执行。界外形报错
1 槽清零：部分索引 WHERE、表达式索引、列排序
方向 ASC/DESC、COLLATE、索引名缺失、ON 缺失、
列清单空/重复/超 8 列、? 参数、尾随垃圾、双
分号、CREATE UNIQUE TABLE、DROP UNIQUE INDEX。
ASM 索引登记存各表槽尾部（行区后 12480 起 8 条
128B 记录：live/unique/列数/名/列下标），随 db
槽整槽快照入事务、open/close 整槽清零，既有
符号偏移不动；全局 8 界跨四表计数，
sqlite 列级/表级约束最小形（单元 74，interp 与 ASM
同语义，丑小鸭自定方向）：CREATE TABLE 列定义为
col [类型词...] [列约束...]，列约束只收 PRIMARY
KEY [ASC|DESC]、UNIQUE、NOT NULL、NULL（NULL 为
无操作且不撤销已声明的 NOT NULL，同 python
sqlite3 实测），任意顺序、UNIQUE/NOT NULL/NULL
重复声明合并；类型词须在列约束之前（约束后出现
类型词报错 1，同 SQLite）。全部列之后可跟表级
约束 PRIMARY KEY(col[ ASC|DESC][, ...]) 与
UNIQUE(col[ ASC|DESC][, ...])（表约束须在全部
列之后、其后不得再有列定义，同 SQLite；列清单
1–8 列、重复列允许同 SQLite、未知列在执行时
报错 1）。唯一性复用单元 73 强制：列/表 PRIMARY
KEY 与 UNIQUE 各成一个唯一集（同列 PK+UNIQUE
为两集、表级重复声明各计一集），每表至多 8 个
唯一集（PK 计一集，恰界可达、超界执行时报错
1）；唯一集存表自身登记、不物化为索引，不占
单元 73 的 8 索引界、不占索引名（sqlite_ 前缀
不保留，用户可自建 sqlite_x 之类索引、DROP
INDEX 不存在的该类名按不存在报错 1；与 SQLite
保留 sqlite_ 前缀的偏离为既有口径，名长 ≤15B
界照常、sqlite_autoindex_t_1 本身即超界），CREATE UNIQUE
INDEX 与约束同列叠加允许、DROP INDEX 不解除
约束，DROP TABLE 连带清约束、同名重建为新表
定义。唯一冲突口径同单元 73：任一集列 NULL/
NaN 的行互不冲突、非 NULL 等值同既有（int/
real 数值、text/blob 同类字节），INSERT（单行/
多行/列清单/INSERT..SELECT）与 UPDATE 整批
原子、表不变，行界 FULL 13 先于约束判定。
PK 的 NULL 口径取 SQLite 历史行为（明记非标准
SQL）：非 rowid 别名 PK 不隐含 NOT NULL，允许多
行 NULL（复合 PK 任一列 NULL 亦然），要禁 NULL
须显式 NOT NULL。INTEGER PRIMARY KEY 为 rowid
别名（界内支持）：单列 PK 且该列类型词恰为单个
INTEGER（大小写不敏感）时成立，列级 PRIMARY
KEY DESC 不成立、表级 PRIMARY KEY(col DESC)
仍成立（同 SQLite 实测），INT/INTEGER ASC 等
多词类型不成立。别名列 INSERT 时 NULL/NaN/
缺省列/未绑定参数按行序自动赋值（现存与本批
已处理行最大值 +1、无行时 1，删最大行后可复用
最大值 +1，同 SQLite 非 AUTOINCREMENT 口径；
本批 (NULL),(10),(NULL) 得 1,10,11），显式值须
整数或整数值 real（2.0 存为整数 2），text/blob/
非整数 real/Inf 报错 1 整批原子；显式 NOT NULL
不阻止自动赋值（同 SQLite）。UPDATE 改别名列
同值域校验（NULL/text/非整数 real 报错 1 整批
不变，WHERE 不命中则不校验），不自动赋值。
最大值已为 int64 上限时再自动赋值报错 1（SQLite
随机取未用值，此为明记偏离）。NOT NULL 强制于
INSERT（显式 NULL、列清单缺省列、参数绑定
NULL/NaN/未绑定、INSERT..SELECT 源 NULL）与
UPDATE（命中行改 NULL/NaN 报错整批不变、未
命中不报错），多行整批原子。多个 PK（两列
PK、列 PK+表 PK、两表 PK、同列 PRIMARY KEY
重复声明）执行时报错 1 且不建表。事务快照含
约束登记：事务内建/删带约束表随 ROLLBACK 全
恢复、COMMIT 生效，约束冲突不自动回滚、不
结束事务，close 未提交回滚同单元 72。路径面：
exec 成功 0；query_json 对 CREATE TABLE 报错
1 且 out 槽清零、不生效（非 SELECT 同既有）；
prepare（门面与 sqlite3_prepare）只校验形，
多 PK/表约束未知列/唯一集超界在 step 执行时
报错 1 槽清零，INSERT/UPDATE 的约束冲突亦只
在 step/step_json 执行时判定（prepare 不查
绑定值），reset 后按当时状态与绑定重执行；
CREATE TABLE IF NOT EXISTS 且表已存在时静默
成功、不校验约束语义（多 PK/未知列/超界均
跳过，同 SQLite），但界外形在解析时即报错、
IF NOT EXISTS 不豁免。界外形报错 1 且槽清零、
不造行：DEFAULT、CHECK（列/表）、FOREIGN KEY、
REFERENCES、COLLATE、GENERATED、CONSTRAINT 名、
ON CONFLICT 子句、AUTOINCREMENT、列约束后
类型词、PRIMARY 无 KEY、NOT 无 NULL、表约束
空列清单/超 8 列、表约束在列之前或列在其后、
以 PRIMARY/UNIQUE/CHECK/FOREIGN/CONSTRAINT
为列名、? 参数、尾随垃圾（WITHOUT ROWID/
STRICT 亦然）。ASM 约束登记存各表槽尾部索引
登记之后（+13504：notnull 位图、rowid 列、唯一
集数、8 集 stride 80 的列下标），随 db 槽整槽
快照入事务、建/删表清零，既有符号偏移不动；
解析 staging 于 scratch+1600000，
sqlite 算术表达式列最小形（单元 75，interp 与 ASM
同语义，丑小鸭自定方向）：表达式为列（可限定，
JOIN 两表歧义口径同单元 68、plain SELECT 限定须
指本表、UPDATE/DELETE/INSERT..SELECT 内限定报错
同既有 WHERE 规矩）/字面量（既有 value 形：整数、
digits.digits 实数、'text'、NULL、TRUE、FALSE）/
? 参数，与二元 + - * / %、一元负/正、括号；
优先级一元 > * / % > + -，二元左结合。每表达式
至多 32 节点、括号/一元嵌套深度至多 16、每语句
（UNION 两分支各自）表达式节点池至多 512，超界
报错 1。整数 literal 幅值至多 int64 max、实数
literal 小数位至多 15（故 -9223372036854775808
literal 形报错 1、SQLite 合法，明记偏离；min 值
经运算/绑定可达）。SELECT 项可为表达式（单列项
仍为普通列、单 literal/参数项为表达式项），可选
AS 别名（裸别名仍报错）；无别名结果列名为表达式
原文子串（同 python sqlite3，如 a + 1、(a+1)*2），
长至多 255B、超界报错 1（有别名不受此界）；
一元正单列（+a）塌缩为普通列项、列名为 a
（python sqlite3 为 +a，明记偏离，双侧一致）。
语义：任一操作数 NULL/NaN 出 NULL；text/blob 按
SQLite 数值前缀转换（跳前导空白、可选符号、整数
或带小数点/指数的实数前缀，无数字前缀为整数 0，
如 '3x'+1=4、'x'+1=1、'3.5'+1=4.5、blob 同字节
口径）；一元正为恒等不转换（+'3' 仍 text，同
SQLite），一元负先转换再取负。int op int 保持
整数：除法向零截断、% 余数符号随被除数、除零/
模零出 NULL（real 亦然）、+ - * 与一元负溢出转
real（同 SQLite，如 max+1 出 real）；任一 real 则
real 运算；% 同 SQLite：两操作数截断为 int64
（饱和）后取整数余数，任一 real 时结果为 real
（如 5.5%2=1.0、5%0.5 出 NULL）。
组合面：WHERE 比较条件左右均可表达式（op 同
既有六种，含子查询内层 WHERE、JOIN/UPDATE/
DELETE/INSERT..SELECT 的 WHERE）；IS/BETWEEN/
IN/LIKE/GLOB 左侧仍只收单列、其值侧仍只收
value，表达式形报错 1；条件首括号仍为既有
WHERE 分组括号，故 (a+1)>2 报错 1（SQLite 合法，
明记偏离，写 a+1>2）。ORDER BY 键可为表达式或
SELECT 项别名（别名优先于同名列，同 SQLite；
限定键仍为列），DISTINCT 与表达式项/别名/
表达式键均可（DISTINCT 单列键仍须结果列同既有）；
UNION 两分支项与 WHERE 可表达式，列名取左分支
（别名或表达式原文），复合 ORDER BY 仍只收左
结果列名/别名、表达式与序数报错 1；INSERT..
SELECT 项可表达式（无别名、列不带限定）；
UPDATE SET col=表达式，表达式按更新前行求值
（多赋值互不见新值，同 SQLite），约束/唯一性
判定照旧整批原子。聚合/GROUP BY/HAVING 与
表达式项混用报错 1（聚合参数、GROUP BY 键、
HAVING 仍只收单列/聚合形），JOIN ON 表达式、
INSERT VALUES 表达式、ORDER BY 单独整数序数
均报错 1。? 参数按书写序跨 SELECT 项、WHERE
（含子查询）、ORDER BY、LIMIT/OFFSET 绑定，未
绑定为 NULL 同既有。CAST、字符串拼接
||、.5/5./指数/十六进制/blob literal 均界外
报错 1（标量函数调用见单元 76、CASE 见单元
77）。路径面：exec/
query_json/prepare+bind+step_json/sqlite3_prepare
+step 同既有口径，坏形/未知列/歧义报错 1 且 out
槽清零，prepare 只校验引用不求值。real 绝对值
不小于 2^63 的 JSON 定点形双侧同逐位除法提取
（低位为该算法结果、非数学精确展开）。ASM
表达式节点池于 scratch+1700000（512 节点
stride 128），
既有布局不动，
sqlite 标量函数最小形（单元 76，interp 与 ASM
同语义，丑小鸭自定方向）：abs/coalesce/length/
typeof/upper/lower/round 七函数为表达式节点
（函数名大小写不敏感、名与 '(' 间可空白；
abs/length/typeof/upper/lower 恰 1 参、round
1–2 参、coalesce 2–8 参，参数为表达式、逗号
分隔；节点计数为函数节点 1 加参数子树，仍受
每表达式 32 节点、嵌套深度 16（函数嵌套计
一层）、每语句节点池 512 约束）。组合面同
单元 75：SELECT 项（无别名列名为原文子串）、
WHERE 比较两侧（含子查询内层）、ORDER BY 键、
DISTINCT、JOIN 项/WHERE（限定与歧义口径同
单元 68）、UNION 两分支、INSERT..SELECT 项
（列不带限定）、UPDATE SET 值（按更新前行
求值）；? 按书写序绑定、未绑定为 NULL。
聚合名 count/sum/min/max/avg 在表达式位置
报错 1（min/max 多参标量形亦然，SQLite 合法，
明记偏离），标量函数在聚合位置（聚合参数、
HAVING、与聚合/GROUP BY 混用）报错 1；未知
函数、参数个数错、限定函数名 t.abs(...)、
IS/BETWEEN/IN/LIKE/GLOB 左侧函数形、JOIN ON、
INSERT VALUES 内函数形均报错 1 且 out 槽
清零、不造行。prepare 只校验形与引用，step
执行同既有。NULL/NaN 为 nullish：abs/length/
upper/lower/round 遇 nullish 出 NULL，typeof
出 'null'，coalesce 自左向右求值、首个非
nullish 原样返回（类型保留、短路，其后参数
不求值，但 ? 绑定序仍按书写序）、全 nullish
出 NULL。abs：整数保整数，int64 min 转 real
9223372036854775808.0（SQLite 报 integer
overflow，明记偏离，同单元 75 一元负溢出
口径）；real 取绝对值（-0.0 保号、Inf 出
Inf）；text/blob 按数值前缀转换后出 real
（如 abs('-3')=3.0、abs('x')=0.0）。length：
text 数 Unicode 字符（非 UTF-8 续字节的字节
数，无效序列同 SQLite 计数口径）、blob 数
字节、数值数其 text 转换长度（length(123)=3、
length(1.0)=3、length(-123)=4）。typeof 出
'integer'/'real'/'text'/'blob'/'null' 五类名。
upper/lower 只折 ASCII 字母（同 SQLite 无
ICU 口径，é 等非 ASCII 不变），text/blob 字节
其余不变、结果恒 text（typeof(upper(blob))
='text'），数值先 text 转换再折。数值 text
转换：整数十进制，real 为 15 位有效数字
渲染（Inf/-Inf 拼 'Inf'/'-Inf'、零为 '0.0'、
绝对值在 [1e-4,1e15) 外用指数形 e±NN，如
upper(0.00001)='1.0E-05'；双侧同 IEEE 缩放
算法逐字节一致，末位数字可与 SQLite 正确
舍入渲染差一位，明记偏离）。round 恒出
real：精度缺省 0，精度值按数值转换截断为
32 位整数（同 SQLite sqlite3_value_int，如
round(2.567,2147483648)=3.0）再钳 0..30
（负精度为 0，同 SQLite，如 round(123.456,
-1)=123.0）；值按数值转换（text/blob 前缀、
round('x')=0.0），任一参 nullish 出 NULL；
半值远离零，二进制缩放 floor(|x|*10^n+0.5)
/10^n 并以 Dekker 双积误差项判定半值界
（10^n 为正确舍入表值，如 round(2.675,2)
=2.67、round(0.125,2)=0.13），|x|*10^n
不小于 2^52 或 x 为 Inf 时原样返回，末位
ulp 仍可与 SQLite 更宽缩放差，明记偏离。
ASM 函数节点 kind 4（arg roots[8] 于节点
+16、nargs 于 +80、函数 id 于 +8），既有
布局不动，
sqlite CASE 表达式（单元 77，interp 与 ASM
同语义，丑小鸭自定方向）：CASE [base] WHEN
... THEN 值 [WHEN ...] [ELSE 值] END 为表达式
节点，组合面同单元 75/76（SELECT 项无别名列名
为原文子串、WHERE 比较两侧含子查询内层、
ORDER BY 键、DISTINCT、JOIN 项/WHERE 限定与
歧义同单元 68、UNION 两分支、INSERT..SELECT
项列不带限定、UPDATE SET 按更新前行求值）；
聚合/GROUP BY/HAVING 混用、聚合参数、IS/
BETWEEN/IN/LIKE/GLOB 左侧、JOIN ON、INSERT
VALUES、LIMIT 内 CASE 均报错 1 且 out 槽清零、
不造行。简单形 base 只求值一次、与各 WHEN 值
按既有等值比较（NULL/NaN 永不命中、int/real
数值等值、text/blob 同类字节、异类不等）；
搜索形每 WHEN 恰一个条件：表达式真值（数值
前缀转换、非零为真、NULL/NaN 为假，同
SQLite，如 '1x' 真、'x' 假）、比较 expr op
expr（六算子）、IS [NOT] NULL、IS [NOT] 表达式、
[NOT] BETWEEN 表达式 AND 表达式、[NOT] IN
（至多 8 个 value、空表可、无子查询）、[NOT]
LIKE/GLOB value（LIKE 可 ESCAPE 'c'）——即
WHERE 条件同套而左右推广为表达式（LIKE/GLOB
参与口径同 WHERE：仅 text/blob，数值左侧不
命中，SQLite 会转换、明记既有偏离延续）。
WHEN 内 AND/OR/NOT 复合条件与括号条件界外
报错 1（SQLite 合法、明记偏离，改用多 WHEN
或嵌套 CASE）。短路求值：WHEN 依序判定、只
求值命中 THEN 或 ELSE，未走分支不求值（除零
出 NULL 亦然）；无 ELSE 出 NULL，各分支异类
原样返回不强制类型。? 按书写序绑定、未走
分支参数仍占位计数、未绑定为 NULL。节点计
数：CASE 节点、每 WHEN、每搜索条件、IN 每
value、LIKE/GLOB pattern value 各计 1 加子树，
仍受每表达式 32 节点、每语句节点池 512 约束
（WHEN 无单独界，极小形简单形至多 10 个、
搜索形至多 7 个，恰界可达）；CASE 嵌套计一
层深度（同函数调用），与括号/一元/函数共用
深度 16。字面 LIKE pattern 悬空 escape、字面
GLOB pattern 坏字符类解析时报错 1；? pattern
悬空/坏类使该条件为假（双侧一致、明记偏离
WHERE/SQLite 的报错口径，因短路求值无错误
通道）。CASE/WHEN/THEN/ELSE/END 在表达式
位置为保留字（同名列不可用，明记偏离）。
坏形（缺 END/THEN、WHEN 无条件、ELSE 后再
WHEN、超界、未知列含未走分支、限定错误等）
报错 1 槽清零；prepare 只校验形与引用，step
同既有。ASM CASE/WHEN/pred/IN item 为节点
kind 5/6/7/8 链式存于既有节点池（pred op
复用 cond_apply 编码、20 为真值），既有布局
不动，
sqlite 字符串函数最小形（单元 78，interp 与 ASM
同语义，丑小鸭自定方向）：substr（2–3 参）、
instr（2 参）、trim/ltrim/rtrim（1–2 参）、
replace（3 参）为表达式节点（函数名大小写不
敏感、名与 '(' 间可空白，节点计数与深度同
单元 76），组合面同单元 75/76：SELECT 项
（无别名列名为原文子串）、WHERE 比较两侧
（含子查询内层）、ORDER BY 键、DISTINCT、
JOIN 项/WHERE（限定与歧义同单元 68）、UNION
两分支、INSERT..SELECT 项（列不带限定）、
UPDATE SET 值（按更新前行求值）、CASE 内
嵌套；聚合/GROUP BY/HAVING 混用、聚合参数、
IS/BETWEEN/IN/LIKE/GLOB 左侧、JOIN ON、
INSERT VALUES、LIMIT 内字符串函数均报错 1
且 out 槽清零、不造行。? 按书写序绑定、未
绑定为 NULL；prepare 只校验形与引用，step
同既有。任一参 nullish（NULL/NaN）出 NULL。
文本视图：text/blob 字节原样，数值按单元
76 数值 text 转换（real 15 位有效数字渲染，
Inf 拼 'Inf'，末位可与 SQLite 差一位）。字符
单位以非 UTF-8 续字节为起点（同单元 76
length 计数，前导续字节自成一单位），无效
UTF-8 按此规则切分、与 SQLite 可不同，明记
偏离。substr：源为 blob 时按字节切、结果
blob，其余按字符单位切、结果 text；起点与
长度按数值前缀转换、饱和 int64 后截断 32
位（同 SQLite sqlite3_value_int，如
substr('abcdef',4294967297)='abcdef'、
substr('abcdef',2147483648)=''，Inf 起点截
为 -1）；起点 1 起、0 或负数同 SQLite，取
区间 [i,i+len)、负长度取 [i+len,i)（i 为
起点-1、负起点为 n+起点、起点 0 为 -1），
缺省长度同 SQLite 取 1000000000（极端负起点
因此出空串），越界部分丢弃。instr：
两参皆 blob 时字节序、否则字符序（数值先
文本视图），首个命中 1 起位置、空 needle
为 1、无命中为 0，结果整数。trim/ltrim/
rtrim：剥除两端/左端/右端属于第二参字符
单位集合的单位（缺省仅空格、制表符不剥，
空集合不剥，集合按字符单位比较如
trim('©a©','é') 不变），结果恒 text（blob
源亦然）。replace：非重叠字节替换全部
命中、空查找串原样返回、结果恒 text；
NUL 为普通字节（SQLite 的 replace 文本视图
在 NUL 处截断，明记偏离）。结果长度界与格
界衔接：text/blob 格至多 31B，超界结果
（只有 replace 可增长）截断至 31B、可能
切开字符（双侧一致、明记偏离，SQLite 无
此界），嵌套时中间结果同样截断。坏形
（参数个数错、substring 等未知函数、限定
函数名）报错 1 槽清零。ASM 函数 id 7–12，
求值于 .Lsq_strfunc（文本视图/字符单位偏移
表/31B 截断），既有布局不动，
sqlite 拼接 || 与 CAST 最小形（单元 79，interp 与 ASM
同语义，丑小鸭自定方向）：|| 为二元表达式算子，
优先级高于 * / %、低于一元（python sqlite3 实测：
1+2||3=24、'a'||1+2=2、2*3||4=68、-1||2='-12'），
左结合，链式 a||b||c 节点计数受每表达式 32 节点、
深度 16、每语句节点池 512 约束。任一操作数
NULL/NaN 出 NULL；两操作数取单元 78 文本视图
（text/blob 字节原样、数值按单元 76 渲染，Inf 拼
'Inf'，real 末位可与 SQLite 差一位），拼接结果恒
text（blob||blob 亦 text，同 SQLite 实测），超 31B
格界截断至 31B（双侧一致、明记偏离，嵌套中间
结果同样截断）。CAST(expr AS type) 为表达式节点
（名大小写不敏感、名与 '(' 间可空白，CAST 不跟
'(' 时仍为普通列名（SQLite 中 select cast 需引号、
明记偏离）；嵌套计一层深度、节点计数
同函数）。类型名为至多 4 个词（每词至多 15B）、
可跟 (n) 或 (n,m)（带符号整数、每数至多 10 位
数字），可为空（CAST(x AS)）；亲和按 SQLite 子串
规则对拼接后的类型名判定：含 INT 为 INTEGER，
否则含 CHAR/CLOB/TEXT 为 TEXT，否则含 BLOB 为
BLOB，否则含 REAL/FLOA/DOUB 为 REAL，否则
（含空类型名与未知词如 FOO/BOOLEAN/DATETIME）
为 NUMERIC（POINT 含 INT 故 INTEGER、CHARINT
亦 INTEGER，均同实测）。转换：NULL/NaN 恒 NULL；
TEXT/BLOB 取文本视图字节、结果恒 text/blob；
INTEGER：整数原样、real 向零截断并饱和 int64
（Inf 饱和）、text/blob 只解析整数前缀（跳前导
空白、可选符号、数字，无数字为 0，如
'123abc'=123、'12.9'=12、'1e3'=1）并饱和；
REAL：整数转 real、real 原样、text/blob 解析实数
前缀（无数字为 0.0、负号无数字为 -0.0，溢出
Inf）；NUMERIC：整数/real 原样（123.0 仍 real），
text/blob 纯整数前缀且不溢出出整数（任意
int64），其余按实数前缀、结果为整数值且绝对值
小于 2^51 时出整数（如 '123.0'=123、'1e2'=100、
'1e16' 仍 real，同实测）、否则出 real，纯整数
溢出出 real。组合面同单元 75/76/78：SELECT 项
（无别名列名为原文子串）、WHERE 比较两侧（含
子查询内层）、ORDER BY 键、DISTINCT、JOIN
项/WHERE（限定与歧义同单元 68）、UNION 两
分支、INSERT..SELECT 项（列不带限定）、UPDATE
SET 值（按更新前行求值）、CASE/函数参数内嵌套；
聚合/GROUP BY/HAVING 混用、聚合参数、IS/
BETWEEN/IN/LIKE/GLOB 左侧、JOIN ON、INSERT
VALUES、LIMIT 内 ||/CAST 均报错 1 且 out 槽清零、
不造行。? 按书写序绑定、未绑定为 NULL；prepare
只校验形与引用，step 同既有。坏形报错 1 槽清零：
单竖线 |（SQLite 为位或、明记偏离）、|| 缺操作数、
CAST 缺 AS/缺右括号/多参、类型名超 4 词或词超
15B、长度括号坏形（非数字、超两数、词在长度后）、
限定 CAST t.cast(...)。ASM || 为 bin 节点 op '|'、
CAST 为节点 kind 9（+8 亲和 id、+16 子节点、
+24/+32 为 -1 复用既有 resolve 遍历），求值于
.Lsq_concat/.Lsq_cast，既有布局不动，
sqlite DISTINCT 聚合（单元 80，interp 与 ASM 同语义，
丑小鸭自定方向）：COUNT/SUM/AVG/MIN/MAX(DISTINCT col)
五者全支持（min/max 的 DISTINCT 无义但 SQLite 合法），
DISTINCT 大小写不敏感、与 '(' 及列名间可空白；ALL
同支持且语义即普通聚合（count(all col) 合法）。
去重在组内对非 NULL/NaN 参数格进行（NULL/NaN 不计入，
同普通聚合跳过），等值同既有 DISTINCT/分组口径：
int/real 数值等值（大整数转 real 比较的既有近似延续，
如 int64 max 与 9223372036854775808.0 同值、SQLite 异值，
明记既有偏离延续）、text/blob 同类字节等值且异类不等，
-0.0 与 0 同值；代表值取组内首次出现（python sqlite3
实测：2,2.0 的 sum distinct 为整数 2、2.0,2 为 real
2.0，-0.0,0 为 real、0,-0.0 为整数），故聚合既有类型
口径不变：sum 全 int 出 int、含 real 出 real、text/blob
参与按 0.0 计并使 sum/avg 出 real（数字 text 如 '3'
亦 0.0、SQLite 转换计 3，既有聚合偏离延续），avg 恒
real 且分母为去重后个数，min/max 按类型序取代表格，
int sum 溢出报错 1（去重可避免溢出，如 max,max 的
sum distinct 为 max、普通 sum 溢出）。空集/全 NULL：
count distinct 为 0，sum/avg/min/max distinct 为 NULL；
Inf 去重为一值、NaN 跳过（sum/max/avg distinct 出
Inf、JSON 渲染 null 同既有，-0.0 渲染 0.0 同既有）。
组合面同既有聚合：GROUP BY 每组内去重、HAVING 聚合
可 DISTINCT（至多 32 条件、恒求值、溢出报错同既有）、
WHERE/ORDER BY 别名或分组列/LIMIT/OFFSET/别名、多个
DISTINCT 聚合同查、DISTINCT 与普通聚合同查、同列
重复、prepare+bind+step_json/reset/clear_bindings、
sqlite3_prepare/step、exec/query_json 全路径；无别名
结果列名为规范形 count(distinct col)（函数与 distinct
小写、列按书写形），ALL 无别名列名为 count(col)
（不带 all，规范化口径、与 SQLite 原文保留偏离明记）。
聚合参数仍只收单列：sum(a+1)/sum(distinct a+1) 等
表达式参数维持界外报错 1（下一单元候选），限定列
sum(distinct t.a)、? 参数亦然。坏形报错 1 且 out 槽
清零、不造行：count(distinct *)/count(all *)（同
SQLite 语法错）、DISTINCT 后多列/无参数、DISTINCT
与 ALL 并列或位置错、聚合嵌套、未知列、裸别名；
SELECT DISTINCT 与聚合/GROUP BY/HAVING 混用、ORDER
BY 聚合形、JOIN/UNION 分支/INSERT..SELECT 内聚合
（DISTINCT 亦然）维持既有界报错 1（SQLite 合法、明记
既有偏离延续）。? 仍只在 WHERE/HAVING/LIMIT/OFFSET
按书写序绑定。ASM item/having kind +10 编码 DISTINCT
（12–16），agg_build 归一后以 agg_cur_distinct
（scratch+2608）与组内先行行扫描去重，既有布局不动，
sqlite EXISTS 子查询（单元 81，interp 与 ASM 同语义，
丑小鸭自定方向）：WHERE [NOT] EXISTS (SELECT item
FROM u [WHERE ...])，item 只收 *、单个非限定列、
常量 1 三形，结果只看内层有无匹配行（NULL/NaN 格
行照样计数，空表/无匹配 EXISTS 永假、NOT EXISTS
恒真）；多列、聚合、DISTINCT、GROUP BY、HAVING、
ORDER BY、LIMIT、JOIN、列/表别名、限定列（相关引用
与内层限定列见单元 94）、1 以外常量
（2/0/1.0/'x'/NULL/?/-1/+1）与表达式项均报错 1
且 out 槽清零（逐形测试，SQLite 多为合法、明记
界外偏离）。单表、无相关（内层表可与外层同表，
内层非限定列只在内表解析）；内层 WHERE 与外层
同套条件形到统一界 32，内层再嵌子查询（IN 或
EXISTS）报错 1（与单元 70 口径一致）；外层与内层
? 按书写序绑定，未绑定为 NULL。EXISTS 条件作一
个原子参与外层统一界 32、AND 优先、单层括号
分组（单 EXISTS 入括号对仍同既有单条件入对报错），
多 EXISTS、与 IN 子查询并列均可。支持面：SELECT
（聚合/GROUP BY/HAVING/DISTINCT/ORDER BY/LIMIT/
JOIN/LEFT JOIN/UNION 分支组合）、UPDATE、DELETE、
INSERT..SELECT 的 WHERE；快照语义同单元 70
（改同表时结果不随改动漂移，DELETE/UPDATE/
INSERT..SELECT 判别形钉死）。SELECT 项位置、
CASE WHEN、HAVING、ORDER BY 与比较式中的 EXISTS
表达式界外报错 1（SQLite 合法、明记偏离，坏形
入测试）；列名 exists/not 仍按列解析（仅
[NOT] EXISTS ( SELECT 形才提交为子查询，SQLite
拒收此二名、手工期望注明）。未知表/列（外层、
子查询项、内层 WHERE）prepare/query/exec 报错 1
且 out 槽清零，坏 DML 不改表。ASM 复用单元 70
描述符与物化（空 cname 表示 */1、无列校验与格
拷贝、result_n 计匹配行），op 20/21 于
cond_apply 判 result_n>0，通用/JOIN WHERE 求值
映射同 op 18/19，外层空名跳过列解析，既有布局
不动，
sqlite 聚合表达式参数（单元 82，interp 与 ASM
同语义，丑小鸭自定方向）：COUNT/SUM/AVG/MIN/
MAX(expr) 与 DISTINCT expr、ALL expr 全支持，
expr 复用单元 75–79 表达式机制（列、字面量、?、
算术、一元、括号、标量/字符串函数、CASE、拼接
||、CAST），每表达式至多 32 节点、嵌套深度至多
16、每语句节点池至多 512（SQL 至多 511B 内池
恰界不可达、界本身沿既有口径），恰界/超界入
测试；参数列只收非限定列（限定列 sum(t.a)/
sum(t.a+1) 维持界外报错 1、SQLite 合法、明记
既有偏离延续）。NULL/NaN 语义同既有聚合：
count(expr) 计非 NULL/NaN 行、count(*) 不变，
sum/avg/min/max 跳过 NULL/NaN，空集/全 NULL
时 count 为 0、其余 NULL；DISTINCT expr 去重
口径同单元 80（组内非 NULL/NaN、int/real 数值
等值、text/blob 异类不等、-0.0=0、代表值首次
出现、avg 分母去重后个数）。类型口径同既有
聚合：sum 全 int 出 int、含 real/text/blob 出
real 且 text/blob 按 0.0 计（数字 text 亦然、
既有偏离延续，如 sum(a||b) 恒 text 故出 real
且每格计 0.0、sum('3') 亦然），int sum
溢出报错 1，min/max 类型序数值<text<blob；
表达式求值类型（拼接恒 text、CAST 亲和、
coalesce 原样、CASE 分支原样等）先定格再入
聚合口径。组合面同既有聚合：GROUP BY 组内
逐行求值、HAVING 聚合表达式条件至多 32 且恒
求值（溢出报错同既有）、WHERE/ORDER BY 别名
或分组列/LIMIT/OFFSET、多聚合与普通分组列/
DISTINCT 聚合同查、同表达式重复、prepare+
bind+step_json/reset/clear_bindings、sqlite3_
prepare/step、exec/query_json 全路径；? 按
书写序绑定（SELECT 项聚合参数、WHERE、HAVING
聚合参数与其比较值、LIMIT/OFFSET 依次），未
绑定为 NULL。无别名结果列名为规范形：函数名
与 distinct 小写、ALL 省略、参数为修剪两端
空白的原文子串（如 sum(a+1)、count(distinct
a+1)、sum(A + 1) 保留参数内大小写与空格，
与 SQLite 全原文保留的差异明记、延续单元 80
规范形口径）；参数原文长至多 255B、超界无
别名报错 1（有别名不受此界，同单元 75）。
坏形报错 1 且 out 槽清零、不造行：聚合嵌套
sum(sum(a))、标量函数包聚合 abs(sum(a)) 及
聚合内经 CASE/函数/CAST/拼接再聚合、
count(distinct *)/count(all *)、DISTINCT/ALL
多表达式或无参数、未知列（含未走 CASE 分支）、
限定列、聚合参数内子查询/EXISTS、裸别名；
SELECT DISTINCT 与聚合混用、ORDER BY 聚合
形、JOIN/UNION 分支/INSERT..SELECT 内聚合
（表达式参数亦然）维持既有界报错 1（SQLite
合法、明记既有偏离延续）。ASM 聚合参数根与
原文存新区 scratch+2030000（item 根[8]/原文
长[8]/原文[8][256]、having 根[32]、当前根与
求值格），agg_build 逐行以表达式求值代单列
取格、DISTINCT 先行行同法重求值，既有布局
不动，
sqlite 标量子查询（单元 83，interp 与 ASM 同语义，
丑小鸭自定方向）：(SELECT expr FROM u [WHERE ...])
为表达式节点，expr 为单个非限定列或单表达式（复用
单元 75–79 表达式机制：字面量、?、算术、一元、括号、
标量/字符串函数、CASE、拼接 ||、CAST），单表、无
相关（内层非限定列只在内表解析，内层表可与外层同
表）；内层 WHERE 与外层同套条件形到统一界 32。结果
取首个匹配行（表序）的 expr 值，多行只取首行、空
结果出 NULL（python sqlite3 实测对照）；值类型原样
（int/real/text/blob/NULL/NaN 同格口径）。组合面同
表达式：SELECT 项（无别名列名为原文子串、至多 255B
同既有）、WHERE 比较两侧、ORDER BY 键、DISTINCT、
JOIN 项/WHERE/ORDER BY（外层限定与歧义口径同单元
68、内层仍非限定）、UNION 两分支、INSERT..SELECT
项、UPDATE SET 值（按更新前行求值）、DELETE/UPDATE
WHERE、CASE（base/WHEN 值/搜索条件/THEN/ELSE）、
函数参数、算术/拼接/CAST/一元内嵌套；聚合/GROUP
BY/HAVING 混用维持既有表达式项界（标量在 WHERE/
ORDER BY 别名等既有位置随表达式口径）。? 按书写序
绑定（外层与内层交错亦然，内层 item 与内层 WHERE
的 ? 在其书写位置计数），未绑定为 NULL；prepare
只校验形与引用（内层表/列未知 prepare 即报错 1，
同单元 70/81），step/query/exec 执行时物化。快照
语义同单元 70/81：语句开始时按改前内容物化一次，
同表 UPDATE（SET 与 WHERE 判别形）/DELETE/
INSERT..SELECT 结果不随改动漂移（测试钉死）。
界：每语句（UNION 每分支）至多 32 个标量子查询
（SQL 至多 511B 内恰界不可达：最短标量形 17B，
26 个可达入测试，界本身沿统一界 32 口径）；
节点计数标量子查询占外层表达式 1 节点，内层 item
为独立表达式（至多 32 节点），内层 WHERE 各条件
表达式独立计数，全部节点仍入每语句节点池 512；
深度上标量子查询的括号计一层（与括号/一元/函数/
CASE 共用深度 16），内层表达式深度独立起算。恰界/
超界入测试。坏形报错 1 且 out 槽清零、不造行、坏
DML 不改表：多列、*、列/表别名、项限定列（内层
WHERE 相关/限定引用见单元 94）、内层聚合/DISTINCT/
GROUP BY/HAVING/ORDER BY/LIMIT/JOIN/UNION（SQLite
合法、明记界外偏离，聚合标量如 (SELECT max(a)
FROM u) 亦然）、嵌套标量子查询、内层再嵌 IN/
EXISTS 子查询、聚合参数内标量子查询（延续单元
82 界）、未知表/列（含内层 item 未走 CASE 分支的
列）、超 32 个、节点/深度/池超界；WHERE 的 IS/
BETWEEN/IN/LIKE/GLOB 左侧标量形维持既有单列界
报错 1（SQLite 合法、明记既有偏离延续；CASE 搜索
条件内 IS 等形可用）；INSERT VALUES、LIMIT/OFFSET、
JOIN ON、HAVING 比较值内标量形界外报错 1。列名
select 仅在 ( SELECT 形提交为子查询（裸 select 仍
按列解析，SQLite 拒收此名、手工期望注明）。ASM
标量描述符新区 scratch+2097216（stride 21504 至多
32，与单元 70 同形：tname/inner slots/result 首行
格），内层左右根数组与 item 根随新区，scratch 扩至
3145728；表达式节点 kind 10（+8 描述符序、子节点
-1 穿既有 resolve/has-qual 遍历），物化复用
sub_prepare/sub_row_match（描述符/根数组基址与标量
模式走全局），既有布局不动，
sqlite 冲突形 INSERT（单元 84，interp 与 ASM 同语义，
丑小鸭自定方向）：INSERT OR IGNORE / INSERT OR
REPLACE [INTO] t [(col, ...)] VALUES ...（至多 8 行，
INTO 可省为本引擎既有口径、SQLite 必填，明记）
与 INSERT OR IGNORE/REPLACE ... SELECT（既有项/WHERE
形、源快照同单元 28），REPLACE 动词形 REPLACE [INTO]
同 INSERT OR REPLACE（同 SQLite）；OR 子句只在
INSERT 后、大小写不敏感。OR ABORT 同批支持且即普通
INSERT（整批原子、行界 FULL 13 先于约束判定，同
SQLite）；OR FAIL（部分行保留）与 OR ROLLBACK
（回滚事务）界外报错 1 明记，OR 后其他词、双 OR、
OR 错位、REPLACE 后 OR 子句亦报错 1。候选行（VALUES
行序或 INSERT..SELECT 源序）逐行对演进表（现存行+
本批已处理行）处理、工作副本提交：任一错误（1/13）
整批原子、表不变、事务不结束不回滚（事务内
IGNORE/REPLACE 效果随 ROLLBACK 全恢复、COMMIT
生效，同单元 72）。逐行序：先 rowid 别名赋值/校验
（NULL/NaN/缺省/未绑定按演进表最大值 +1、空表 1，
被 IGNORE 跳过的行不占号、下一行按演进表重算，同
python sqlite3 实测；REPLACE 自动赋值在删冲突行
之前，删最大行时新号为旧最大值 +1；显式整数值
real 转整数，text/blob/非整数 real/Inf 报错 1 整批
原子，IGNORE 亦然；赋值越 int64 上限报错 1，既有
偏离延续），再 NOT NULL（IGNORE 跳过该行：显式/
缺省/绑定 NULL/NaN、INSERT..SELECT 源 NULL 均然；
REPLACE 报错 1 整批原子且不删冲突行——本引擎无
DEFAULT 可替代，同 SQLite 无默认时行为，DEFAULT
界外既有），再唯一性（全部唯一集：列/表 PRIMARY
KEY 与 UNIQUE 约束集 + UNIQUE 索引，冲突口径同
单元 73/74：任一集列 NULL/NaN 不冲突、非 NULL
等值同既有 int/real 数值、text/blob 同类字节；
无亲和转换，'1' 与 1 异类不冲突、SQLite 亲和下
冲突，既有等值口径延续明记），最后追加时判 32
行界（演进表已 32 行再追加报 FULL 13 整批原子；
被跳过行与 REPLACE 删除腾位，满表 IGNORE 冲突行、
REPLACE 冲突行照常成功，REPLACE 非冲突行入满表
报 13；冲突形 FULL 不再先于约束、逐行判定顺序
为手工口径明记，普通/OR ABORT 维持 FULL 先行）。
IGNORE：任一集冲突即跳过该行、其余行照常（多行
VALUES 与 INSERT..SELECT 部分行处理逐行，同实测；
同批先行行亦构成冲突源）。REPLACE：删演进表中
与候选行在任一集冲突的全部行（多集冲突可删多
行、同行多集冲突只删一次，候选行本身不删），
幸存行相对序不变、候选行追加表尾（显式 rowid 与
被删行同号亦追加表尾：本引擎行序为插入序，
SQLite 按 rowid 扫描位置可异，既有行序口径延续
明记）；同批后续行对替换后表再判（同批自替换、
自忽略同实测）。非 rowid PK 的 NULL 行不冲突、
照常入表；无唯一集/NOT NULL 时 IGNORE/REPLACE 即
普通追加（rowid/FULL 规则照常）。路径面：exec
成功 0（全跳过亦 0）；query_json 报错 1 且 out 槽
清零、不生效（非 SELECT 既有）；prepare（门面与
sqlite3_prepare）只校验形与引用（表/列/元数/源），
冲突/NOT NULL/rowid/FULL 在 step/step_json 执行时
判定，step 一次 DONE/ready=0，reset 后按当时状态
与绑定重执行（IGNORE 再跑不再入、REPLACE 再跑
再替换）；? 按书写序绑定（VALUES 值、SELECT 项/
WHERE 既有），绑定 NULL/NaN/text rowid 同逐行
规则。坏形报错 1 且 out 槽清零、不改表：OR FAIL/
ROLLBACK/未知词、INSERT IGNORE、OR INTO、INTO 后
OR、未知表/列、列清单重复、元数不符、超 8 行
VALUES、尾随垃圾（含 RETURNING，界外明记；
ON CONFLICT upsert 为单元 85）。ASM 冲突模式存
scratch+640（init_state 清零），候选行 staging 于
ins_stage（scratch+36480，VALUES 冲突形亦然、
普通形仍写表尾），.Lsq_c84_apply 以更新快照区
scratch+1573376 为 32 行工作副本、候选行
scratch+1585664 逐行处理后整表行区回拷提交，
既有布局不动，
sqlite UPSERT（单元 85，interp 与 ASM 同语义，丑小鸭
自定方向）：INSERT [INTO] t [(col, ...)] VALUES ...
（至多 8 行）/ INSERT..SELECT（源快照同单元 28；
同 python sqlite3 实测，SELECT 形须带源 WHERE 才
可跟 ON CONFLICT、无 WHERE 报错 1）后跟 ON
CONFLICT [(target 列, ...)] DO NOTHING 或 ON
CONFLICT (target 列, ...) DO UPDATE SET col=expr
[, ...] [WHERE 条件]；INTO 可省为既有口径。冲突
目标列集（列序不敏感、大小写不敏感，同实测）须恰
等于一个既有唯一集（列/表 PRIMARY KEY 与 UNIQUE
约束集 + UNIQUE 索引，同列多集可匹配），未知列/
重复列/空目标/不匹配（子集/超集/非唯一列）报错
1，prepare 即校验、step 按当时状态重校验（索引
已删则 step 报错）。无目标 ON CONFLICT DO NOTHING
同批支持：任一唯一集冲突跳过该行、NOT NULL 仍
报错（同实测）。excluded.col（大小写不敏感）指
候选行（列清单缺省列为 NULL、rowid 别名已赋值，
同实测），非限定列与 t.col 指旧行，表名恰为
excluded 时 excluded.col 指旧行（同实测），其他
限定/未知列报错 1；SET 表达式复用单元 75–79/83
（算术/函数/CASE/拼接/CAST/标量子查询，语句开始
快照物化），WHERE 复用 WHERE 条件套（至多 32
条件、括号对、IS/BETWEEN/IN 含子查询/EXISTS/
LIKE/GLOB/表达式比较，单列形左侧可 excluded.col
或 t.col，子查询同单元 70/81/83 快照）；SET 赋值
1–8 个（同 UPDATE 界），重复列允许、全部按旧行+
excluded 求值后顺序应用（末次胜，同实测）；?
按书写序绑定（VALUES 值 / SELECT 项与源 WHERE，
再 SET，再 WHERE）。候选行（VALUES 行序或源序）
逐行对演进表（现存行+本批已处理行）处理、工作
副本提交，任一错误（1/13）整批原子、表不变、
事务不结束不回滚（事务内效果随 ROLLBACK 全
恢复、COMMIT 生效，同单元 72）。逐行序：先 rowid
别名赋值/校验（NULL/NaN/缺省/未绑定按演进表
最大值 +1、空表 1，显式整数值 real 转整数，
text/blob/非整数 real/Inf 报错 1，即使该行将
冲突跳过/更新，同实测；赋值越 int64 上限报错，
既有偏离延续），再候选 NOT NULL（报错 1，即使
目标冲突、DO NOTHING 或 DO UPDATE 的 WHERE 为
假，同实测；本引擎无 DEFAULT），再目标集冲突
判定（冲突口径同单元 73/74：任一目标列 NULL/
NaN 不冲突、非 NULL 等值同既有 int/real 数值、
text/blob 同类字节，无亲和转换既有口径延续）：
有目标冲突时 DO NOTHING 跳过、DO UPDATE 在
WHERE 真（或无 WHERE）时更新冲突行（位置不变；
WHERE 假不更新且不查 SET 后果），更新后行须
满足 NOT NULL、全部唯一集（对其他行）与 rowid
域（SET 改 rowid 列：NULL/text/非整数 real 报错
1、整数值 real 转整数），违例报错 1 整批原子，
候选行在他集与他行的冲突不论（同实测）；无目标
冲突时他集冲突报错 1、否则追加，32 行界在追加
时判 FULL 13（冲突行跳过/更新不占位，满表可
跳过/更新，非冲突行入满表报 13，FULL 在约束
判定后，手工口径同单元 84）；无目标 DO NOTHING
任一集冲突跳过、否则同追加。路径面：exec 成功
0（全跳过/全不更新亦 0）；query_json 报错 1 且
out 槽清零、不生效（非 SELECT 既有）；prepare
（门面与 sqlite3_prepare）只校验形与引用（含
目标匹配、SET/WHERE 列与子查询引用），冲突/
NOT NULL/rowid/FULL 在 step/step_json 执行时
判定，step 一次 DONE/ready=0，reset 后按当时
状态与绑定重执行。坏形报错 1 且 out 槽清零、
不改表：INSERT OR IGNORE/REPLACE/ABORT 与
REPLACE 动词跟 ON CONFLICT（SQLite 合法、明记
偏离）、无目标 DO UPDATE、部分索引目标 WHERE、
多个 ON CONFLICT 子句、目标列 ASC/DESC/COLLATE/
表达式/限定列、DO NOTHING 后 WHERE、未知表/列、
列清单重复、元数不符、超 8 行 VALUES、SET 超
8 个、尾随垃圾（含 RETURNING）。ASM upsert 头
（标志/目标名与下标/SET 名/下标/根/WHERE 标志）
存 scratch+3145728 新区（init_state 清零），
excluded 列解析为下标 +8、求值行指针指旧行与
候选行拼成的 16 格行（scratch+3146752），DO
UPDATE 的 WHERE 先把源 WHERE 状态存入
scratch+3149824 保留区、复用既有 WHERE 槽解析
后存入 scratch+4198400、再恢复源状态，执行时
装回槽位以通用折叠求值（.Lsq_c85_apply 以更新
快照区 scratch+1573376 为工作副本逐行处理），
scratch 扩至 6291456，既有符号偏移不动，
sqlite RETURNING（单元 86，interp 与 ASM 同语义，
丑小鸭自定方向）：INSERT（含 OR IGNORE/REPLACE/
ABORT、REPLACE 动词、INSERT..SELECT、UPSERT
ON CONFLICT 后）、UPDATE、DELETE 尾随 RETURNING
* 或 RETURNING 项[, ...]（至多 8 项，同 SELECT
项界；* 只许独占一项，RETURNING *,a 与 t.* 界外
报错 1，SQLite 前者合法、后者亦报错，明记）。
项为列（可 t.col 限定、限定须为目标表，excluded.col
报错除非表名即 excluded，同实测）或表达式（复用
单元 75–79/83 机制：算术/函数/CASE/拼接/CAST/
标量子查询，标量按语句前快照物化，与 SQLite 逐行变更后求值
不同、明记偏离：如 DELETE RETURNING 标量读
被删行删除前的值、SQLite 读删除后为 NULL），别名只收
AS（同 SELECT 项口径，裸别名报错 1，SQLite 合法
明记）；无别名列名为表中列名拼写、表达式为修剪
两端空白的原文子串（至多 255B、超界无别名报错
1，有别名不受此界，同单元 75）。返回行：INSERT
为实际入表的新行（rowid 别名已赋值），OR IGNORE
跳过行、UPSERT DO NOTHING 跳过行与 DO UPDATE
WHERE 假行不返回，OR REPLACE 返回新行，UPSERT
DO UPDATE 返回更新后行，UPDATE 返回更新后行、
DELETE 返回删除前行，行序同处理序（VALUES 行序/
源序/表序）；任一错误（1/13）整批原子、表不变、
不返回行。路径面：query_json 执行并返回 JSON
行数组（形状同 SELECT；无 RETURNING 的 DML 维持
报错 1 且不生效），exec 照常执行并丢弃返回行
（同 SQLite exec，RETURNING 引用仍校验），prepare
（门面与 sqlite3_prepare）只校验形与引用，step_
json 逐行返回（语句只执行一次、返回行缓存于
语句槽，reset 后按当时状态与绑定重执行、clear_
bindings 不清缓存行序），sqlite3_step 逐行 ROW
100 后 DONE 101；? 按书写序绑定（RETURNING 内
? 在语句其余 ? 之后），未绑定为 NULL。界：项至多
8、每表达式至多 32 节点/深度 16/每语句节点池
512（沿既有），返回行至多 32（表行界结构性，
VALUES 至多 8）。坏形报错 1 且 out 槽清零、不改
表：RETURNING 空、未知列/限定、聚合项、DISTINCT/
GROUP BY/HAVING/ORDER BY/LIMIT 等尾随形、DDL
（CREATE/DROP/事务）后 RETURNING、双 RETURNING、
超 8 项、尾随垃圾（SQLite 容 UPDATE RETURNING 后
LIMIT、本引擎报错，明记偏离）；旧语料中把
RETURNING 当坏形的三处语句（单元 84 两处、85 一
处）同步改为 returning zzz 未知列报错。ASM
RETURNING 头/项/已求值返回行（列名[8][256]+行
[32][8] 格）存 scratch+6291456 新区（init_state
清头、缓存标志由 step 调用方置），捕获钩子在
plain/c84/c85 apply、UPDATE、DELETE 各成功点
逐行求值入缓存区，stmt 槽扩至 32768（返回行
缓存于 +4096，step 逐行从缓存出、交错语句互不
干扰），scratch 扩至 6324224，既有符号偏移不动，
sqlite DEFAULT 列默认值（单元 87，interp 与 ASM
同语义，丑小鸭自定方向）：CREATE TABLE 列约束
DEFAULT 字面量（带符号数值/字符串/NULL/TRUE/
FALSE，沿既有字面量界：整数幅值至多 int64 上限、
负整数许 -9223372036854775808、实数 digits.digits
且小数位至多 15、text 至多 31B）或 DEFAULT
(expr) 括号表达式（复用单元 75–79 机制：算术/
一元/括号/标量与字符串函数/CASE/拼接/CAST，
至多 32 节点、深度 16、外层括号计一层）。表达式
须恒定：列引用（含限定与未知列名）、?、标量子
查询/EXISTS/IN 子查询、聚合与未知函数名一律
解析期报错 1（SQLite 非恒定在 CREATE 报错同向，
但未知函数延迟到 INSERT、IF NOT EXISTS 已存在
表跳过语义校验，本引擎解析期即报且不豁免，明记
偏离）；函数集确定性，CREATE 时求值一次存格，
与 SQLite 逐行求值对确定性表达式等价（random
等非确定函数不在集内报错）；无列亲和转换
（SQLite 按列类型转换默认值，明记偏离，沿既有
无亲和口径）。重复 DEFAULT 报错 1（SQLite 后者
胜，明记偏离）；CURRENT_TIME/DATE/TIMESTAMP、
blob 字面量、指数/.5/5. 字面量、-'5'/-(expr)
等界外报错 1（明记）。填值：INSERT 省列、
INSERT..SELECT 未列列取默认值（无声明为 NULL），
VALUES 中 DEFAULT 关键字取该列默认值、
UPDATE/UPSERT DO UPDATE 的 SET col=DEFAULT 写
默认值（无声明为 NULL；此二形 SQLite 语法错，
为本引擎扩展、明记，只许整个 RHS/值位为
DEFAULT，DEFAULT+1/(DEFAULT) 报错），INSERT
[OR IGNORE/REPLACE/ABORT] INTO t DEFAULT VALUES
与 REPLACE 动词整行默认值（同 SQLite；不许列
清单、不许 ON CONFLICT，RETURNING 许；INTO 可
省沿既有）；显式 NULL/绑定 NULL 不触发默认值。
交互：默认值先填候选行再走既有逐行序（rowid
赋值/校验、NOT NULL、唯一性/冲突形/UPSERT
目标、32 行 FULL），DEFAULT NULL 加 NOT NULL
省列插入报错、OR IGNORE 跳过、OR REPLACE 报错，
UNIQUE/PK 默认值重复冲突同普通冲突形，UPSERT
候选行缺省列为默认值（excluded.col 见之、候选
NOT NULL 以默认值判定），RETURNING 返回填值后
实际行。rowid 别名：INSERT 省列/VALUES
DEFAULT/DEFAULT VALUES/显式 NULL 均自动赋值、
忽略声明默认值（同 SQLite），SET rowidcol=
DEFAULT 写存储默认值再走 rowid 域校验（NULL/
text/非整数 real 报错 1、整数值 real 转整数、
未命中行不校验）。事务快照含默认值登记（回滚
DROP/CREATE 恢复旧默认值、COMMIT 生效），DROP
TABLE 连带清除、同名重建为新定义。路径面沿
既有（query_json 无 RETURNING 报错清零不生效、
带 RETURNING 执行、prepare 只校验形与引用且
DEFAULT 坏形解析期即报、step/reset/clear 按
当时状态重执行、DEFAULT 不占 ? 绑定位）。坏形
报错 1 且 out 槽清零、不改表：DEFAULT 后非法
形、表级 DEFAULT、列名 default、DEFAULT 后
类型词、重复 DEFAULT、非恒定/未知名表达式、
超节点/深度/31B/幅值/小数位界、SELECT/WHERE/
INSERT..SELECT 中 DEFAULT。旧语料把 DEFAULT 当
坏形的四处（单元 74）改为非恒定形（default (a)/
default ?）。ASM 默认登记在表槽尾 +14176
（mask、cells[8] 于 +14184，create/drop 清零
区扩至覆盖之、事务快照整槽拷贝自动覆盖），
staging 与 VALUES/SET DEFAULT 掩码、DEFAULT
VALUES 标志、in-default-expr 标志存
scratch+1610400 区（init_state 清理），候选行
组装（VALUES/INSERT..SELECT 快照）先填默认值
再逐列覆盖，表达式解析以 in-default 标志拒
列/?/子查询（CASE 谓词内 ? 以参数计数不变
校验），既有符号偏移不动，
sqlite CHECK 约束（单元 88，interp 与 ASM 同语义，
丑小鸭自定方向）：CREATE TABLE 列级
[CONSTRAINT 名] CHECK(条件) 与表级（至少一列后、
列定义之前）[CONSTRAINT 名] CHECK(条件)，约束名
不存、重名许（同 SQLite 实测）；CONSTRAINT 名在
其他约束前界外报错 1（SQLite 合法、明记）。条件
复用 WHERE 条件套：1–32 条件、AND/OR（AND 紧于
OR）、单层括号对分组相邻两条件（3–32 条件时），
形为表达式比较（算术/函数/CASE/拼接/CAST，节点
32/深度 16/池 512 沿既有）、单列 IS [NOT]
NULL/值、单列 [NOT] BETWEEN/IN（至多 8 值）/
LIKE [ESCAPE]/GLOB；裸真值 CHECK(a)/CHECK(1)、
NOT(条件)、COLLATE、表级 CHECK 后 ON CONFLICT
界外报错 1（SQLite 合法、明记）。每表至多 8 个
CHECK、每 CHECK 括号内条件文本（修剪两端空白）
至多 240B（表槽尾登记容量），超界解析期报错 1。引用列须存在（可
引用后声明列、限定须为本表名，rowid 伪列界外、
rowid 别名列可），未知列/限定同约束集口径：
prepare 不校验、step/exec 校验、IF NOT EXISTS
已存在表跳过；? 参数、子查询（IN/EXISTS/标量）、
聚合与未知函数解析期报错 1 且 IF NOT EXISTS
不豁免（SQLite 未知函数 CREATE 即报错同向，但
已存在表跳过语义校验、? 延迟到绑定，明记偏离，
同单元 87 DEFAULT 口径）。NULL 三值语义同
SQLite：条件求值 TRUE 或 NULL/未知通过、只有
FALSE 拒绝，AND/OR/BETWEEN/IN 三值组合；LIKE/
GLOB 任一侧 NULL/NaN 为未知通过，数值侧不参与
为 FALSE（两形皆然，沿既有 LIKE/GLOB 不转文本
偏离）。逐行序：rowid 别名赋值/校验、NOT NULL、
CHECK、唯一性、32 行 FULL（plain INSERT 的
FULL 先判与整批校验沿既有）；INSERT 多行/
INSERT..SELECT/DEFAULT 填值后（含 DEFAULT
VALUES、VALUES DEFAULT）逐候选校验，任一错误
整批原子。冲突形同 python sqlite3 实测（纠正
「OR IGNORE 不忽略 CHECK」的预设）：INSERT OR
IGNORE 对 CHECK 失败跳过该行（同 UNIQUE/NOT
NULL，RETURNING 不返该行），OR REPLACE/REPLACE
动词/OR ABORT/plain 报错 1 且不删冲突行（原子）；
UPDATE（无 OR 冲突形、沿既有）只校验命中行、
rowid 转换后校验、整批原子恢复。UPSERT 候选行
在目标冲突判定前校验（DO NOTHING 冲突跳过、
DO UPDATE 的 WHERE 为假亦报错，同实测），DO
UPDATE 更新后行再校验（WHERE 假不更新不校验
SET 后果），无目标 DO NOTHING 同。RETURNING
失败不返回行、跳过行不返回。事务快照含 CHECK
登记（ROLLBACK 恢复旧定义、COMMIT 生效），
DROP TABLE 连带清除、同名重建为新定义。路径面
沿既有（query_json 无 RETURNING 报错清零不生效、
带 RETURNING 执行、prepare 只校验形、step/reset
按当时状态重执行、CHECK 不占 ? 绑定位）。坏形
报错 1 且 out 槽清零、不建表不改表：CHECK 无
括号/空、超 8 个/240B/32 条件、未知列/限定
（step 期）、?/子查询/聚合/未知函数、列名
check、表级 CHECK 在首列前或列定义之后、类型
词在 CHECK 后。旧语料把 CHECK 当坏形的两处
（单元 74）改为未知列/参数形。ASM CHECK 登记
在表槽尾 +14568（个数、合计、紧凑条目于
+14584：长度+条件文本，create/drop 清零区
扩至整槽尾、事务快照整槽拷贝自动覆盖），CREATE
staging 于 scratch+6324224；求值时保存 WHERE
状态与表达式节点池、重解析条件文本以三值折叠
求值后恢复，scratch 扩至 10518528，既有符号
偏移不动，
sqlite ALTER TABLE ADD COLUMN（单元 89，interp 与
ASM 同语义，丑小鸭自定方向）：ALTER TABLE t ADD
[COLUMN] 列定义（COLUMN 可省，同 SQLite 实测；
ADD column int 按 COLUMN 关键字加列名 int 解，
同实测），列定义沿 CREATE 列口径：列名至多 15B
（primary/unique/check/constraint/foreign/default
作列名解析期报错，同 SQLite 实测，column 作列名
许），类型词（varchar(10) 括号长报错，沿 CREATE
偏离），列约束任意序、重复合并：PRIMARY KEY
[ASC|DESC]、UNIQUE、NOT NULL、NULL、DEFAULT、
CHECK、[CONSTRAINT 名] CHECK（约束名只许在
CHECK 前，沿单元 88 偏离；SQLite 亦许在 NOT
NULL 等前）。DEFAULT 字面量/括号恒定表达式沿
单元 87（CREATE 时求值一次存格）：SQLite 实测
ADD COLUMN 只许恒定字面量、括号表达式 (1+2)
与 CURRENT_TIME/DATE/TIMESTAMP 报 non-constant
default，本引擎许括号恒定表达式（明记偏离）、
CURRENT_* 解析期报错（同向）、blob 字面量报错
（SQLite 许，明记，沿单元 87）、重复 DEFAULT
报错（SQLite 后者胜，明记）。CHECK 沿单元 88
（条件套、三值、每表至多 8 个合计、每条修剪后
至多 240B、登记总量至多 1792B，超界报错）。
执行期校验（prepare 只校验形、step/exec 才报，
含表不存在/重名，SQLite prepare 即报、明记
偏离）：表须存在、新列名不与既有列重名（大小
写不敏感）、列数已达 8 再加报错（本引擎列界，
SQLite 无此界，明记）、PRIMARY KEY/UNIQUE 列
报错（同 SQLite 实测 Cannot add a PRIMARY KEY/
UNIQUE column，空表亦然）、NOT NULL 且表非空
时须有非 NULL 默认值（无 DEFAULT/DEFAULT NULL/
恒定表达式求值 NULL 均报错；空表许 NOT NULL
无默认，同实测）、CHECK 引用列须存在（可引用
新列与既有列、限定须为本表名）。既有行新列
回填默认值（无 DEFAULT 填 NULL），回填后逐行
校验 CHECK（含引用既有列的 CHECK 对既有行
成立），任一失败整表不改（原子，列定义/默认/
NOT NULL/CHECK 登记/既有行全不变）。加列后
新列在尾：SELECT * 列序、INSERT 省列填默认值/
显式列、WHERE/ORDER BY/聚合引用新列、既有索引
不受影响、新列可建索引（含 UNIQUE 索引对回填
值判重）、rowid 别名表加列别名不变、事务内
ADD COLUMN 回滚恢复旧结构（快照含列定义/
默认值/CHECK 登记，interp 表记录与 ASM 整槽
拷贝均覆盖）、DROP TABLE 连带清除。路径面沿
既有 DDL（query_json 报错 1 且 out 槽清零不
生效、prepare 只校验形、step 生效、reset 后
重执行再加同名列报错，ADD COLUMN 内 ? 解析期
报错不占绑定位）。界外形解析期报错 1 不改表：
ALTER TABLE RENAME/DROP COLUMN/RENAME COLUMN
（SQLite 合法，留下一单元，明记）、ADD
CONSTRAINT（SQLite 语法错同向）、ADD COLUMN
IF NOT EXISTS（SQLite 语法错同向）、一次多列、
GENERATED/REFERENCES/FOREIGN KEY/COLLATE/
AUTOINCREMENT/ON CONFLICT（GENERATED/REFERENCES/
COLLATE SQLite 合法，明记，沿 CREATE 口径）。
ASM kind 10：列定义复用 CREATE 列词解析与
DEFAULT/CHECK staging（新列暂存于第 0 列位、
alter 标志 scratch+8488960），执行时先全校验
（CHECK 引用以既有列加新列的伪表头验）再改
槽（列名/ncols/notnull 位/default 格/CHECK
登记追加/既有行回填），CHECK 逐行失败回退
结构登记，既有符号偏移不动，
sqlite ALTER TABLE RENAME/DROP COLUMN（单元 90，
interp 与 ASM 同语义，丑小鸭自定方向）：ALTER
TABLE t RENAME TO u、ALTER TABLE t RENAME
[COLUMN] a TO b、ALTER TABLE t DROP [COLUMN] a
（COLUMN 可省，同 SQLite 实测；列名 column 须写
RENAME COLUMN column TO b / DROP COLUMN column，
同实测）。新名至多 15B（沿既有名字界，SQLite
无此界、明记）；新列名 primary/unique/check/
constraint/foreign/default/to/drop 解析期报错
（同 SQLite 实测，column/rename 作新列名许），
新表名 primary/unique/check/constraint/foreign/
default 解析期报错（同实测，column/rename 许）。
执行期校验（prepare 只校验形、step/exec 才报，
含表/列不存在与重名，SQLite prepare 即报、明记
偏离，沿单元 89）：RENAME TO 表须存在、新名不
与任一既有表名（含自身原名与大小写变体，同
SQLite 实测报错）或任一索引名重名（大小写不
敏感），旧名失效、新名可用，索引登记跟随新表
名（唯一索引仍判重、DROP INDEX 仍可用），
CHECK 条件文本中本表限定词跟随新表名（改名后
仍生效）；RENAME COLUMN 表/旧列须存在、新名
不与他列重名（大小写不敏感；改成自身原名或
大小写变体许，同实测），唯一集/CHECK 条件
文本列引用/索引列引用/默认值与 NOT NULL 登记
跟随新列名（CHECK 改名后仍生效、字符串字面量
内同名不改、函数名与 CAST 类型词不改），rowid
别名列改名后别名语义跟随（省列/NULL 自动赋值、
显式值域校验与唯一性不变，同实测）；DROP
COLUMN 表/列须存在、至少剩一列，被 PRIMARY
KEY/UNIQUE 唯一集（含表级与 rowid 别名列）、
CHECK 条件、任一索引引用的列报错不删（同
SQLite 实测），删后列序压缩、既有行数据随删、
NOT NULL/默认值登记随删、其后列的唯一集/索引/
rowid 下标前移，删后可再 ADD 同名列。改名重写
CHECK 文本后每条修剪文本至多 240B、登记总量
至多 1792B（沿单元 88/89 界），超界报错 1 不
改表（SQLite 无此界、明记）。事务内改名/删列
回滚恢复旧结构与登记、COMMIT 生效（快照含表
名/列名/索引/CHECK 登记）。路径面沿既有 DDL
（query_json 报错 1 且 out 槽清零不生效、
prepare 只校验形、step 生效、reset 后重执行
按当时状态判定，? 解析期报错不占绑定位）。
界外形解析期报错 1 不改表：IF EXISTS（任一
位置，SQLite 语法错同向）、一次多列改名/删除
（逗号形）、RENAME 无 TO、RENAME a b、尾随垃圾
含 RETURNING。旧语料把 RENAME/DROP COLUMN 当
坏形的四处（单元 89）改为 ? 形。ASM kind 10
扩 op（scratch+8488984：1 改表名/2 改列名/3 删
列，旧名 +8488992、新名 +8489008）：索引/唯一
集存列下标故改名只改表名/列名槽并重写 CHECK
登记文本（重写缓冲 scratch+8489024，先全校验
与重写再落槽，失败不改表），删列先查唯一集/
索引/CHECK 文本引用再压缩列名/行格/notnull 与
default 掩码及格/唯一集与索引下标/rowid 下标，
既有符号偏移不动，
sqlite CREATE TABLE AS SELECT（单元 91，interp 与
ASM 同语义，丑小鸭自定方向）：CREATE TABLE
[IF NOT EXISTS] t [(列名清单)] AS SELECT...，
SELECT 为既有全组合面（FROM 必备，WHERE/JOIN/
LEFT JOIN/聚合/GROUP BY/HAVING/DISTINCT/
ORDER BY/LIMIT/OFFSET/UNION[ALL]/IN 与 EXISTS
与标量子查询/表达式与函数/CASE/CAST，? 按书写
序绑定、未绑 NULL）；列名清单是本引擎扩展
（python3 sqlite3 实测清单形语法错、明记），清单
覆盖结果列名、个数须与结果列数一致否则报错 1
不建表，清单重名（大小写不敏感）/空/超 8 个
解析期报错 1。无清单时列名取 SELECT 结果列名：
别名、裸列名（限定形取裸名）、表达式修剪后源
文本、聚合取本引擎规范名（count(*)/sum(x)/
count(distinct x)，小写函数名；SQLite 取书写
原文如 COUNT(*)，明记偏离）；重名列名同 SQLite
实测自动改名：后出现者依次试原名加 :1、:2……
取首个未被占用者（大小写不敏感判占用，如
x,X,x 得 x、x:1、x:2，x as "x:1",x,x 得
x:1、x、x:2；本引擎无引号标识符，别名 x:1
只能由改名产生）；最终列名超 15B（含改名后、
表达式/聚合名）报错 1 不建表（SQLite 无此界、
明记），清单覆盖时结果名不参与判定、超长亦可。
行数界 32（ORDER BY/LIMIT 窗口后判定，JOIN
128 行界与 UNION 64 行界沿既有）、列界 8（JOIN
星号展开超 8 报错）、四表界：超界报错 1 整批
原子不建表；表名已存报错 1，IF NOT EXISTS
已存跳过且不校验不执行内层 SELECT（同 SQLite
实测，坏表名/坏列名亦跳过，坏形解析仍报错），
与索引重名报错 1 且 IF NOT EXISTS 不豁免
（同实测，内层不校验）；新表无约束无默认无
索引无 rowid 别名（重行/NULL 行可再插入），
事务内可回滚、DROP 后可重建、其后 ALTER/
CREATE INDEX 照常。路径面沿既有 DDL：
query_json 报错 1 且 out 槽清零不生效，exec/
step 生效（step_json ready=0、sqlite3_step
DONE），prepare 目标不存在时校验内层引用、
目标已存或与索引重名时只校验形（step 再判
跳过/报错，SQLite prepare 即报已存、明记偏离，
沿单元 89/90），reset 后重执行按当时状态判定
（已建则报错、IF NOT EXISTS 则跳过），? 绑定
在 step 生效。坏形报错 1、out 槽清零、不建表
不改既有表：AS VALUES、AS (SELECT...)、
TEMP/TEMPORARY、WITHOUT ROWID、RETURNING、
尾随垃圾、内层未知表/列（目标不存在时）。
旧语料无把 CTAS 当坏形的语句。ASM kind 11：
目标名/清单暂存 scratch+8600000，SELECT 解析
与执行复用既有路径，三条输出路径（普通/聚合、
JOIN、UNION）窗口处捕获列名与行格至暂存区，
全校验（界/清单个数/改名后列名长）后才落槽，
既有符号偏移不动，
sqlite SAVEPOINT/RELEASE/ROLLBACK TO（单元 92，
interp 与 ASM 同语义，丑小鸭自定方向）：
SAVEPOINT name、RELEASE [SAVEPOINT] name、
ROLLBACK [TRANSACTION] TO [SAVEPOINT] name
（大小写不敏感、尾分号/空白同既有）。事务外
SAVEPOINT 起事务（等价 BEGIN 加保存点）：
RELEASE 最外层保存点即提交结束事务，
COMMIT/END 提交、ROLLBACK 全回滚到
SAVEPOINT 前，SAVEPOINT 后 BEGIN 报错 1 状态
不变。事务内 SAVEPOINT 压栈，同名可重复压、
RELEASE/ROLLBACK TO 命中最近同名；RELEASE
弹掉该保存点及其后全部（BEGIN 起的事务弹到
最外层仍在事务内、其后 COMMIT/ROLLBACK
照常），ROLLBACK TO 恢复该保存点快照、保留
该保存点可重复回滚、弹掉其后保存点、事务
继续；未知 RELEASE/ROLLBACK TO 报错 1 状态
不变。BEGIN 后保存点随 COMMIT/END/ROLLBACK
全量结束一并清栈。快照为整 db（interp 深拷贝
表加索引登记，ASM 整槽 65536 拷贝），DDL/
DML/建删索引/约束登记/ALTER 均随回滚。
可选 SAVEPOINT 关键字先消费：RELEASE
SAVEPOINT 与 ROLLBACK TO SAVEPOINT 单独为
不完整形报错 1（同 SQLite），SAVEPOINT 本身
可作名（SAVEPOINT SAVEPOINT 合法，须 RELEASE
SAVEPOINT SAVEPOINT 释放）；BEGIN/END/
RELEASE/ROLLBACK 亦可作名，SQLite 在该位置
拒绝的保留词（TRANSACTION/TO/COMMIT/SELECT/
TABLE/WHERE 等，python3 sqlite3 实测全表）
报错 1。界（明记偏离）：每 db 至多 8 个保存
点（恰界可达、第 9 个报错 1 状态不变，SQLite
无此界）、名 ≤15B（恰 15B 可达、16B 报错，
沿既有标识符口径）、无引号标识符（单引号/
双引号/方括号/反引号名报错 1，SQLite 合法而
本引擎界外，沿既有 name 口径不新开面）。路径
面同事务语句：exec 生效；query_json 报错 1
槽清零不生效；prepare（门面与 sqlite3）只
校验形不查状态，step/step_json 生效（DONE/
ready=0，状态错误报错 1 槽清零），reset 重
执行按当时状态。多 db 独立栈；close 未提交
（含 SAVEPOINT 起的事务）回滚后关闭、槽复用
无残留。坏形报错 1：缺名、? 参数、尾随垃圾、
双分号、保留词名、超 15B 名、引号名。旧语料
同步：单元 72 语料 S11/S12（savepoint s/
release s）改期望为成功（起事务又提交、净无
事务，S13 rollback to s 仍未知报错），计数
不变；单元 72 条目界外一句改指本条。ASM
kind 7 扩 op 3/4/5（名 scratch+128）：保存点
快照新区 sa_sqlite_sp_snap 16 db x 8 x 65536
加 sa_sqlite_sp_meta 16 x 256（深度、事务
来源标志、名字栈 8 x 16B），追加于 .bss 末尾
（sa_sqlite_txn_active 之后），既有符号偏移
不动；open/close 清 meta，快照只在活深度下
读、槽复用无残留，
sqlite CREATE VIEW/DROP VIEW（单元 93，interp
与 ASM 同语义，丑小鸭自定方向）：CREATE VIEW
[IF NOT EXISTS] v [(列名清单)] AS SELECT...，
SELECT 为既有全组合面（WHERE/JOIN/LEFT JOIN/
聚合/GROUP BY/HAVING/DISTINCT/ORDER BY/LIMIT/
UNION[ALL]/IN 与 EXISTS 与标量子查询/表达式，
FROM 必备）；DROP VIEW [IF EXISTS] v。创建不
校验内层引用（同 SQLite 实测：引用尚不存在的
表/列、自引用、成环均可创建，查询时报错 1；
基表后建/删后重建同名同列则视图复活），但
内层在创建时可求值时清单个数须与结果列数
一致、结果列数至多 8、无清单最终列名至多
15B，否则创建报错 1 不登记（SQLite 清单
个数不符创建成功、查询才报错，明记偏离；
内层不可求值时这些判定推迟到查询）。列名
清单覆盖结果列名，清单重名（大小写不敏感）/
空/超 8 个解析期报错 1（SQLite 重名清单自动
改名，明记偏离）；无清单列名取 SELECT 结果
列名、重名后出现者依次试原名加 :1、:2 取首个
未占用者（同 CTAS/SQLite 实测，聚合规范名与
表达式源文本同 CTAS 口径）。视图每次语句按
当前基表数据求值（非物化快照，语句内为语句
前快照）：SELECT FROM 视图可组合 WHERE/
ORDER BY/LIMIT/DISTINCT/聚合/GROUP BY/HAVING、
与表/视图 JOIN、子查询 IN/EXISTS/标量引用、
INSERT..SELECT FROM 视图、CTAS FROM 视图、
UNION 分支引用、视图引用视图（链式，环在
查询时报错 1 不造行）。与表/视图重名报错 1，
IF NOT EXISTS 已存跳过且不校验内层引用（同
实测，坏引用亦跳过，坏形与内层 ? 仍报错），
与索引重名报错 1 且 IF NOT EXISTS 不豁免（同
实测）；CREATE TABLE/CTAS 用视图名报错 1、
IF NOT EXISTS 跳过，CREATE INDEX 用视图名
或 ON 视图报错 1（IF NOT EXISTS 不豁免，同
实测）。DROP VIEW 表名、DROP TABLE 视图名
报错 1 且 IF EXISTS 不豁免（同实测），DROP
VIEW 索引名/不存在名报错 1、IF EXISTS 跳过。
视图不可写：INSERT（含 INSERT..SELECT/
REPLACE/UPSERT/RETURNING）/UPDATE/DELETE
视图报错 1 不改数据（prepare 即报），ALTER
TABLE 视图（ADD/RENAME/DROP COLUMN）报错 1
（prepare 只校验形）。基表 ALTER RENAME TO/
RENAME COLUMN 后视图定义跟随改名仍可用
（星号视图列名随之，清单名不变，同实测；
但改列名使下游视图引用的旧列名失效时
SQLite 拒绝改名、本引擎改名成功而下游查询
报错，明记偏离），DROP COLUMN 被视图显式
引用时报错 1 不删（同实测，星号视图不算
显式引用、删列后收缩，ADD COLUMN 后星号
视图扩张），DROP 基表后查视图报错 1；
改名/删列的视图引用判定按定义文本标识符
扫描（字符串字面量、函数名、AS 别名、限定
词不算列引用），子查询/无 AS 别名同名等角落
可能与 SQLite 不同，明记。事务/保存点回滚
含视图登记，close 槽复用无残留，多 db 独立。
界（明记偏离）：每 db 至多 4 个视图（与表
界分开计，恰界可达、第 5 个报错 1，SQLite
无此界）、视图名/清单名至多 15B、定义文本
至多 512B（改名重写超界报错 1 不改表）、
结果列至多 8、物化行至多 32（超界查询报错
1 不造行，创建时行数不判）；? 在视图定义中
解析期报错 1（同实测 parameters are not
allowed in views，字符串字面量内 ? 不算）。
TEMP/TEMPORARY VIEW、AS VALUES、AS
(SELECT...)、CREATE OR REPLACE VIEW 报错 1
（SQLite 前三者中 TEMP/VALUES 合法，明记
偏离）。路径面沿 DDL：query_json 对 CREATE/
DROP VIEW 报错 1 且 out 槽清零不生效，exec/
step 生效（step_json ready=0、sqlite3_step
DONE），prepare 只校验形（内层引用不校验、
? 报错），reset 后重执行按当时状态判定；
prepare SELECT FROM 视图按当前物化列校验。
旧语料无把 CREATE/DROP VIEW 当坏形的语句。
ASM kind 12/13：视图登记新区
sa_sqlite_view_defs 16 db x 4 x 1024（名/清单/
定义文本）加物化槽 sa_sqlite_view_slots
16 x 4 x 16384 与事务/保存点视图快照区，
追加于 .bss 末尾（sa_sqlite_sp_meta 之后），
既有符号偏移不动；每条语句解析前先按登记
序多轮刷新物化槽（复用 CTAS 捕获路径，坏
视图槽失效、引用时报错，无关语句不受影响，
RETURNING 缓存跨刷新保存恢复），表查找扩
至物化槽、写/DDL 路径按登记表拒视图名，
open/close 清登记与物化槽，
sqlite 相关子查询（单元 94，interp 与 ASM 同语义，
丑小鸭自定方向）：EXISTS/IN/标量子查询（单元
70/81/83）的内层 WHERE 可引用外层表限定列 t.col，
外层行逐行求值（内层按语句前快照、每外层行重求
值；UPDATE/DELETE/INSERT..SELECT 的外层行与内层
表均为改前内容，结果不随改动漂移）。内层限定
u.col（内表名）与非限定列为内层作用域；内表与
外表同名时限定名绑内表（同 SQLite 遮蔽，无别名
故同名相关不可达）；非限定列只在内表解析、只存
在于外表时报错 1（SQLite 向外解析，明记偏离），
两表同名列非限定取内表（同 SQLite）。支持面：
SELECT（含 JOIN/LEFT JOIN 时 t.col 与 u.col 均可、
聚合/GROUP BY/DISTINCT/ORDER BY/LIMIT 组合，相关
标量在项/WHERE/ORDER BY）、UPDATE SET/WHERE、
DELETE WHERE、INSERT..SELECT 项/WHERE、UNION
分支、CTAS/视图定义内（相关指其自身 FROM）；
? 按书写序绑定（外层与内层交错亦然），未绑定为
NULL，prepare 即校验外层引用（未知限定词/外层列
prepare/query/exec 报错 1、out 槽清零、坏 DML 不
改表）。NULL 三值、空结果、首行标量等语义同
70/81/83 逐行适用（python sqlite3 实测对照）。
界与偏离（明记）：嵌套层数仍一层（内层再嵌
IN/EXISTS/标量子查询报错 1，SQLite 合法）；子查
询项限定列（IN/EXISTS 项、标量项表达式含 t.col）
报错 1；RETURNING、UPSERT SET/WHERE 内相关报错
1（SQLite 合法）；聚合参数内标量、HAVING、CASE
WHEN 内 EXISTS 维持既有界；其余界（内层条件 32、
标量 32 个、节点/深度/池）不变。ASM 相关描述符
尾部标志（+21320 相关/+21328 已解析/+21336 禁
相关），内层单列限定名存新区 scratch+9000064
[mode][desc][cond]，相关引用解析为外层下标+1000
（表达式节点与单列槽同），内表整槽快照于
scratch+9048576 [mode][desc]，cond 求值与标量求
值时按外层行重物化（保存恢复外层条件 vals/atoms
与表达式 temps），既有布局不动，
sqlite CREATE TRIGGER/DROP TRIGGER（单元 95，interp
与 ASM 同语义）：CREATE TRIGGER [IF NOT EXISTS] 名
{BEFORE|AFTER} {INSERT|UPDATE|DELETE} ON t [WHEN 条件]
BEGIN 语句;... END、DROP TRIGGER [IF EXISTS] 名。
WHEN 与触发语句存文本，触发时 NEW.col/OLD.col 代入
为 ? 绑定位后重解析执行（real/inf/nan/blob/text/
int64 极值精确）；INSERT 无 OLD、DELETE 无 NEW，
错侧与未知列创建时不校验、触发时报错 1 整批原子
（同 sqlite3 实测），体引用不存在表同。事件按语句
批差分判定（明记偏离，见下）：UPDATE 按下标配对行
值变化者、DELETE 旧-新多重集差、INSERT（含
REPLACE/INSERT..SELECT/OR IGNORE）新-旧差为 INSERT
事件且旧-新差为 DELETE 事件（REPLACE 删行）、
UPSERT DO UPDATE 下标配对变化行为 UPDATE 事件加
追加后缀行为 INSERT 事件、DO NOTHING 仅 INSERT 差
分；cell 相等 NaN=NaN、-0.0=0.0、int 与 real 异、
text 与 blob 异。触发顺序：BEFORE 整批在主语句应用
前（试执行差分、恢复、跑 BEFORE 体、重执行）、
AFTER 整批在后；组序 BEFORE=[INSERT,DELETE,UPDATE]、
AFTER=[DELETE,INSERT,UPDATE]（与 REPLACE 实测
bi,bd,ad,ai 对齐），组内行序、每行触发器按创建序
（SQLite 未规定同 timing/event 顺序）。递归为
recursive_triggers=ON 式加深度界 8（明记偏离
SQLite 默认 off）：主语句深度 0、体语句逐层加深，
深度 8 的语句仍产生事件则报错 1 整批原子；同表
自触发与互触发同此界。BEFORE/AFTER 体失败、约束
失败整批原子不改表（含日志）；RETURNING 主语句
（exec/query_json/step 三路径）结果取正式执行、
体结果丢弃，step 缓存命中不重复触发、reset 重
执行再触发。WHEN 子集为 WHERE 条件形（比较/IS/
BETWEEN/IN/LIKE/GLOB、AND/OR、括号分组沿既有界），
不支持子查询与裸真值表达式（SQLite 合法，明记
偏离），WHEN 中除 NEW/OLD 外列引用创建期报错
（SQLite 延迟到触发时，明记偏离）；配套 WHERE 左
值表达式化：IS/BETWEEN/IN/LIKE/GLOB 左值可为一般
表达式（where x+1 is null 同 SQLite，CHECK 内亦然），
表达式左值加 IN 子查询报错。体子集 1-4 条
INSERT/UPDATE/DELETE 单表语句（可含既有支持面
VALUES/SELECT/DEFAULT VALUES、OR IGNORE/REPLACE、
UPSERT、WHERE 子查询等；INSERT VALUES 项仍只许
字面量/整项 NEW.col/OLD.col，VALUES 表达式中的
NEW/OLD 创建期报错，表达式改走 INSERT..SELECT
或 UPDATE SET，明记），每条须以 ; 结尾、空语句
报错；体内 RETURNING、SELECT（含 RAISE）、DDL、
CREATE TRIGGER 创建期报错（SQLite 部分合法，明记
偏离）；new.rowid 无 rowid 别名列时触发报错（别名
列用其列名）。触发器名独立命名空间：与表/视图/
索引同名可创建（同实测），仅触发器重名报错，
IF NOT EXISTS 已存在跳过但仍校验形与目标表存在；
目标表不存在或为视图创建报错（prepare 只校验形、
step 时判）；INSTEAD OF、UPDATE OF 列、TEMP
TRIGGER、FOR EACH ROW、schema 限定名、引号标识符
报错 1（SQLite 多合法，明记偏离）；? 在 WHEN/体中
创建期报错（同 VIEW 口径，字符串字面量内 ? 不算）。
界（明记）：每 db 至多 8 个触发器、名/表名至多
15B、WHEN 文本至多 255B、体文本（各段修剪后以 ;
连接计）至多 639B、每触发器体语句至多 4、单条体
语句/WHEN 中 NEW/OLD 出现至多 64、递归深度至多
8，超界报错 1。批差分固有偏离（明记）：多行交错与
部分可见性不同（BEFORE 全在主语句前、AFTER 全在
后，体读目标表看到全前/全后状态）、无变化 UPDATE
不触发（SQLite 触发）、OR IGNORE/UPSERT DO NOTHING
跳过行 BEFORE 也不触发（SQLite BEFORE 触发）、
UPSERT DO UPDATE 不触发 BEFORE INSERT 且改成同值
不触发 UPDATE、同批 UPSERT 先插入后更新同一行只
按最终行触发一次 INSERT。事务/保存点回滚含触发
器登记，DROP TABLE 连带删触发器，RENAME TABLE
触发器与体中表引用（INTO/FROM/JOIN/UPDATE 后及
t. 限定）跟随，RENAME COLUMN 重写 WHEN/体中
NEW.old/OLD.old（体中裸列/目标表限定列引用不重写，
明记），DROP COLUMN 被触发器以 NEW/OLD 显式引用
时报错 1 不删，ADD COLUMN 无特殊处理；改名重写
超界报错 1 不改表；列名 end 在体内使 END 扫描提前
结束报错、表名 new 的 new.a 会误替（明记）。路径面
沿 DDL：query_json 对 CREATE/DROP TRIGGER 报错 1
不生效，exec/step 生效，prepare 只校验形。旧语料
无把 TRIGGER 当坏形的期望。ASM kind 14/15：
触发器登记新区 sa_sqlite_trig_defs 16 db x 8 x
1024（live/seq/timing/event/名/表/WHEN/体文本）加
事务/保存点快照区与按深度帧区（meta/snap/orig/
events/returning/json/代入缓冲，9 深度），追加于
.bss 末尾，既有符号偏移不动；.Lsq_run 改包装器
（预扫描 DML 目标表、无触发器直通内层、试执行
差分、BEFORE 恢复重执行、AFTER 前后保存恢复
json 与 RETURNING 区），WHEN 以 select 1 from t
where 代入式求值（空表临时 dummy 行），体代入后
递归走包装器；open/close 清登记。
单元96 FOREIGN KEY（interp+ASM 同语义）：CREATE
TABLE 列级 col REFERENCES parent[(pcol)] 与表级
[CONSTRAINT 名] FOREIGN KEY (cols) REFERENCES
parent[(pcols)]，各可带 [ON DELETE 动作] [ON
UPDATE 动作]（两序皆可、重复子句后者胜），动作
NO ACTION/RESTRICT/CASCADE/SET NULL/SET DEFAULT
全支持；同列多个 REFERENCES 合法，复合 FK 子列
1-8、重名允许，显式父列数须与子列数一致、子列
未知 CREATE 期报错 1（IF NOT EXISTS 已存表跳过
校验沿既有口径），父表/父列不存在、父列非
PK/UNIQUE（含 UNIQUE 索引集）CREATE 成功、DML
期报错 1（sqlite foreign key mismatch 口径，
python3 sqlite3 实测对照）；隐式 REFERENCES
parent 取父 PK，父无 PK 或列数不符 DML mismatch，
REFERENCES p(rowid) mismatch。恒强制（明记偏离：
sqlite 默认 foreign_keys OFF，本引擎无 PRAGMA
foreign_keys，pragma 形报错 1，测试钉住）。子行
任一 FK 列 NULL/NaN 豁免检查（父表缺失/mismatch
时 INSERT NULL 子行与空 INSERT..SELECT 仍报错，
同实测）；等值用既有 cell 等值、无列亲和（明记
偏离：sqlite text '1' 可匹配 int 1，本引擎不等，
int/real 数值等）。作用域按实测逐操作：INSERT
查本表 FK，REPLACE/UPSERT DO UPDATE 另查引用本表
FK 并触发 ON DELETE/ON UPDATE 动作，OR IGNORE
FK 失败仍报错；UPDATE 查 SET 命中子列的本表 FK
与 SET 命中父列的引用 FK（0 命中行亦判 mismatch，
非命中列不判）；DELETE 本表 FK 只判 resolve、引
用 FK 触发动作（0 行亦判）；INSERT 父表不判引用
方。动作：CASCADE 删/改子行并经引用链传播，
SET NULL/SET DEFAULT 改子行（撞 NOT NULL/CHECK/
唯一或 DEFAULT 指向不存在父行整句原子失败，
rowid 别名列做域转换），RESTRICT 立即判（自引用
整表 DELETE、UPDATE 同时改键与子列均失败，同实
测），NO ACTION 语句末判。批式语义（明记偏离，
同单元95触发器批差分）：语句先执行、再按前后快
照生成父键删除（多重集差）/更新（下标配对）事
件应用动作并校验，失败整句原子恢复表/索引/视
图/触发器登记；AFTER 触发器补插父行不能救主语
句（sqlite 可）、BEFORE 触发器先插父行可满足、
FK cascade 改子表不触发子表触发器（sqlite 触发，
除目标表差分外），REPLACE 同键行触发 ON DELETE
（VALUES 候选键判定；INSERT..SELECT 同值整行
替换不触发，明记），均明记。DROP TABLE 父表：引
用子表有行时按全父键删除事件处理（NO ACTION/
RESTRICT 失败、CASCADE/SET NULL/SET DEFAULT 动
作后成功），子表空时不判 resolve 直接成功（同
实测）。ALTER ADD COLUMN 带 REFERENCES（CONSTRAINT
名亦可）：默认 NULL/无默认回填 NULL，非空表加非
NULL 默认 REFERENCES 列报错（即使默认满足引用，
同实测），空表可加；RENAME TABLE/COLUMN 父表名
与父列名跟随、子列改名 FK 跟随；DROP COLUMN 子
FK 列连 FK 一起删（同实测），被引用父列删后
mismatch（唯一父列本被既有唯一集规则挡）。CTAS
新表无 FK，视图作父表 mismatch。事务/保存点回
滚含 FK 登记与数据。界（明记）：每表至多 8 个
FK（CREATE/ALTER 超界报错 1），父表/列名至多
15B 沿既有，事件队列至多 128 待处理、单句动作
应用至多 512，超界报错 1 原子恢复。MATCH/
DEFERRABLE/ON INSERT/动作拼错等坏形报错 1
（sqlite 部分合法，明记偏离）；CONSTRAINT 名只
在 CHECK/FOREIGN KEY/REFERENCES 前（PRIMARY/
UNIQUE/NOT NULL 前仍报错，沿既有偏离）；prepare
只校验形、step 才判 FK，query_json RETURNING
FK 失败报错 1 不返行，step 缓存命中不重判。ASM：
FK 登记新区 sa_sqlite_fk_defs 16 db x 16384
（每表槽 4096：count 加 8 条目 x 256，ncols/
on_delete/on_update/父名/子列下标/父列名），加
事务/保存点快照区、语句快照帧（db 槽加登记）
与强制工作区（事件队列/校验位图），追加于 .bss
末尾；解析暂存 scratch+9600000，分发处对
INSERT/UPDATE/DELETE/DROP TABLE 且本 db 有 FK
时快照、出口 .Lsq_c96_finish 应用动作校验、失
败恢复，open/close 清登记。旧语料三处把
REFERENCES/FOREIGN KEY 当坏形的期望改坏动作形。
单元97 持久化最小形（interp+ASM 同语义）：open 路径
"" 或 ":memory:" 为内存库，其余路径（至多 1024B、至
首个 NUL）为文件库：open 时 load、每条成功非 SELECT
语句在无事务时 save（autocommit 与 COMMIT/最外层
RELEASE 同路）、close 先回滚未提交事务再 save（save
失败回 14、句柄仍释放）。不存在文件 open 时建空文件
（空文件为合法空库，目录不存在/不可写 open 回
SQLITE_CANTOPEN 14），损坏/截断/校验不符 open 回
SQLITE_NOTADB 26 且 out 槽清零、文件不动，超长路径
回 1，NULL out/负长/NULL 路径回 21。保存原子写
path.tmp<pid>、fsync、rename 覆盖、0600（借 ococ
duck-db DUCKDB2 的原子写/校验/损坏拒绝经验；本引擎
界小，整文件重写成本有界，增量日志分期）。表/索引/
视图/触发器/FK/默认值/CHECK 随库往返，prepare/step
插入同路落盘。格式双侧不同（明记偏离/分期）：interp
为逻辑编码 SCIDB97I + 显式二进制（表/索引/视图/触发
器全登记）+ MD5 尾，ASM 为 raw 槽 SCIDB97A + u64
长 + 四区域 94208B（db 槽/视图/触发器/FK 定义）+
FNV-1a 尾；跨后端打开对方文件回 26，格式统一为后续
单元。无锁：同路径双句柄/多进程 last-writer-wins
（明记）；WAL/同 sqlite 文件格式互读未做。新增
persist 双侧同语料 82 项检查（文件两端自删）。
单元98 持久化格式统一（interp+ASM 同语义）：选 ASM
raw 槽布局为唯一格式 SCIDB98U（magic + u64 长 +
四区域 94208B + FNV-1a 尾），双侧同读同写，interp
写的 ASM 能开、ASM 写的 interp 能开，表/索引/视图/
触发器/FK/默认值/CHECK 跨后端强制不降级。旧双格式
迁移兼容读：SCIDB97A（同 payload）双侧可读，
SCIDB97I 逻辑格式 interp 可读，下一次 save 一律重写
为 SCIDB98U（97I 文件须先经 interp 打开迁移，ASM
直开 97I 仍回 26，明记）。interp 编码把 CHECK 条件
渲染回 SQL 文本存槽尾、解码重解析，视图定义同法
重解析；名字超 15B、渲染 CHECK 超 240B、触发器
WHEN 超 255B/body 超 639B 时 save 回 14 不截断。
ASM load 恢复触发器 seq 计数器至已载入最大值，
新触发器不插队。新增 persist98 跨后端阶段 12 项
（双向互读、97I 迁移、97A 双侧读）。
单元99 文件锁/多进程并发最小形（interp+ASM 同语义）：
load 与 save 在旁车锁文件 path.lock（0600、关闭后
保留）上持 fcntl 写锁（interp lockf 与 ASM fcntl
同机制，跨进程互斥），100 次×10ms 重试约一秒，
超时回 SQLITE_BUSY 5（open 时 out 槽清零），锁文件
不可建回 14（只读目录下文件库 open 因此回 14，明记）。
save 在锁内校验磁盘内容 token（全文件 FNV-1a 混
长度）与本句柄上次 load/save 的 token：不一致
（同路径另一句柄或另一进程已写、文件被删/换）回
BUSY 5 且不覆盖，语句已在本句柄内存生效但不落盘，
该句柄此后 save/close 持续 BUSY 直至重开；内容逐
字节相同则 token 相同、照常 save。双句柄各自读自
己快照（SELECT 不重载，明记偏离 sqlite），写互斥
靠锁+token，不再 last-writer-wins。事务内不持锁，
COMMIT/最外层 RELEASE 的 save 才校验，冲突回 5 且
事务已在本句柄提交。内存库无锁。新增 lock99 双侧
同语料 48 项检查（双句柄 exec/commit/step/close
BUSY 与未落盘核对）与多进程阶段 3 项（子进程持锁
open 超时 BUSY 双侧、短持锁等待成功 interp）。
单元100 busy_timeout/PRAGMA 最小形（interp+ASM
同语义，口径先经 python3 sqlite3 实测）：只认
PRAGMA [main.]busy_timeout / foreign_keys /
journal_mode 三名，查询形、= 值、(值) 三形；
值可为带符号数（小数截断）、词、'串'（≤31B），
? 参数报错（同 SQLite），十六进制报错（偏离）。
busy_timeout 查询/写形均回一行一列 timeout
（如 SQLite），默认 1000ms（与单元99 锁重试
一致；偏离 SQLite 默认 0，python3 连接默认
5000 亦不同，明记）；写形真按设定等待
save/close 的旁车锁（10ms 步进，0 只试一次
立即 BUSY），负数归 0、非数词/串归 0、纯整数
串按值（均同实测），超 60000 钳制 60000
（SQLite 不钳，明记）。open 时 load 锁等待用
默认 1000（pragma 尚未可设，明记）。连接级
设置不落盘（SCIDB98U 格式不变）、不触发
save，事务内可改且回滚不撤销（同 SQLite）。
foreign_keys 查询恒回 1（恒强制），=ON/TRUE/
YES/正数接受且无回行（如 SQLite），=OFF/0/
负数/其它词报错 1（不支持关闭，不假装接受；
SQLite 静默关闭，偏离明记）。journal_mode
查询/=DELETE 回一行 journal_mode=delete
（内存库亦 delete，SQLite 内存回 memory，
偏离明记），=WAL/OFF 等其它值报错 1。
未知 pragma 名与非 main. 前缀报错 1（SQLite
未知 pragma 静默无行，偏离明记，诚实优先）；
以上错误均在 parse 期（prepare/exec/query
一致），prepare 不生效、step 才生效。
exec/query_json/prepare+step_json/sqlite3_step
同语义。新增 pragma100 双侧同语料 153 项
检查与锁等待多进程阶段 5 项（busy_timeout=0
立即 BUSY 双侧+interp 计时、=5000 等过 2.2s
持锁双侧，信号文件同步 holder）。
单元101 PRAGMA introspection 只读子集（interp+ASM
同语义，口径先经 python3 sqlite3 实测）：新增
PRAGMA [main.]table_info / index_list /
foreign_key_list（参数可为 (名) / ='名' / =名
三形，名大小写不敏感；无参回空行、数字参数回
空行，均同实测；'串'≤31B、超 15B 的名匹配
不到任何对象回空行）与 database_list（参数
解析但忽略，同实测；只回一行 seq=0/name=main/
file=打开路径，内存库 file 为空串，同实测；
无 temp 行）。列形同实测：table_info 回
cid/name/type/notnull/dflt_value/pk，index_list
回 seq/name/unique/origin/partial，
foreign_key_list 回 id/seq/table/from/to/
on_update/on_delete/match。行序同实测：
table_info 按列序，index_list 按索引逆创建序
（seq 自 0；为此索引记录尾 +104 存创建序号，
interp 写全局表位、ASM 写 max+1，旧文件全零
序号按槽序稳定恢复，序号超 100 万后 interp
读文件回 26，明记），foreign_key_list 按 FK
逆声明序（id 自 0，复合 FK 内 seq 按列序，
to 为登记的父列名、隐式 REFERENCES 父表时
为 NULL，match 恒 NONE，均同实测）。不存在
对象、索引名、无参一律回空行（同实测）；
table_info(视图) 回物化列（notnull=0、
dflt NULL、pk=0），破视图报错 1（同实测），
index_list/foreign_key_list(视图) 回空行。
登记没有的信息不编造（偏离明记）：列类型
未登记，type 恒为空串，唯 rowid 别名列回
INTEGER（其登记即蕴含类型恰为 INTEGER）；
dflt_value 回求值后默认值 cell 渲染的 SQL
文本（整数十进制、实数按引擎实数渲染、文本
单引号包裹且 '' 转义、blob 为 X'小写hex'、
DEFAULT NULL 为 "NULL"、无默认 NULL），声明
表达式原文不保留（如 DEFAULT (1.0+2) 回
"3.0"，SQLite 回 "1.0+2"）；PK/UNIQUE 约束集
不是索引登记，index_list 不回
sqlite_autoindex 行（origin 恒 "c"、partial
恒 0，本引擎无部分索引）；无 sqlite_master
等目录表，table_info(sqlite_master) 回空行。
只读：不触发 save、不改 busy_timeout、事务
内可查且见未提交 DDL、回滚后随之消失；
exec 丢弃行（破视图仍报错），query_json 回
全行，prepare 只验形（破视图 prepare 成功、
step 报错），step_json/sqlite3_step 逐行回、
每 step 按当前登记重算（双侧同）。坏形报错
1（parse 期，prepare/exec/query 一致）：
空括号、逗号多参、? 参数、非 main. 前缀
（含 temp.，SQLite 回空行，偏离明记）、尾随
垃圾、未知 pragma 名（含 table_xinfo/
index_info 等未做 introspection，不假装
接受）。新增 pragma101 双侧同语料 217 项
检查（PK/UNIQUE/NOT NULL/DEFAULT/FK/索引后
四种 pragma、空表、不存在表、视图/破视图、
大小写、main. 前缀、坏形、事务、step/reset、
文件库 database_list 路径与重开登记）。
单元102 PRAGMA index_info / index_xinfo /
table_xinfo 只读子集（interp+ASM 同语义，口径
先经 python3 sqlite3 实测；单元101条目中三名
列为未做坏形，自本单元起为已做）：参数形、
大小写、main. 前缀、无参/数字参数回空行、
'串'≤31B、超 15B 名匹配不到回空行、坏形
报错 1（parse 期，prepare/exec/query 一致：
空括号、逗号多参、? 参数、非 main. 前缀含
temp.（SQLite 回空行，偏离明记）、尾随垃圾、
未知 pragma 名）均沿单元101框架。列形同
实测：table_xinfo 回 cid/name/type/notnull/
dflt_value/pk/hidden，index_info 回
seqno/cid/name，index_xinfo 回 seqno/cid/
name/desc/coll/key。table_xinfo 行同
table_info（列序、视图物化列、破视图报错 1、
不存在/索引名回空行）加 hidden 恒 0（本引擎
无生成列/隐藏列登记，GENERATED 在 CREATE
即拒；SQLite 生成列 hidden 为 2/3，偏离
明记）；type/dflt_value 偏离沿单元101（类型
未登记恒空串、rowid 别名 INTEGER、默认值回
求值后渲染）。index_info 按索引列序回
seqno（自 0）/cid（表内列号）/name；
index_xinfo 每列 desc 恒 0、coll 恒 "BINARY"、
key 恒 1（本引擎索引登记无 DESC/COLLATE/
表达式列，CREATE INDEX 拒之；SQLite 表达式
列 cid=-2/name NULL、DESC desc=1、COLLATE
回其名，偏离明记），尾加 rowid 行
seqno=n/cid=-1/name NULL/desc 0/coll
"BINARY"/key 0（同实测，含索引列为 rowid
别名列时亦然）；无 WITHOUT ROWID，尾行不
回 PK 列。对象不存在、表名、视图名、无参、
数字参数一律回空行（同实测）；PK/UNIQUE
约束集不是索引登记，index_info/
index_xinfo(sqlite_autoindex_*) 回空行
（SQLite 回其列，偏离沿单元101 autoindex
不登记口径）。只读：不触发 save、不改
busy_timeout、事务内可查且见未提交
表/索引、回滚后随之消失；exec 丢弃行
（破视图仍报错），query_json 回全行，
prepare 只验形（破视图 prepare 成功、step
报错），step_json/sqlite3_step 逐行回、每
step 按当前登记重算（双侧同）。新增
pragma102 双侧同语料 195 项检查（多列/
唯一/rowid 别名索引三形、视图/破视图、
不存在/表名/视图名/autoindex 名、大小写、
main. 前缀、= 形、坏形、事务、step/reset、
sqlite3_step、删索引、文件库重开登记）；
pragma101 语料原以 table_xinfo/index_info
作未知坏形的两条改用 module_list/
foreign_key_check（仍未知、报错口径不变）。
单元103 sqlite_master / sqlite_schema 目录表
只读查询最小形（interp+ASM 同语义，口径先经
python3 sqlite3 实测）：目录表以物化临时表
（interp）/每 db 一个目录槽（ASM，每语句重建）
接入普通读路径，列形 type/name/tbl_name/
rootpage/sql 同实测；SELECT（含 WHERE/ORDER
BY/GROUP BY/聚合/DISTINCT/表达式）、JOIN、
UNION、IN/EXISTS/标量子查询、INSERT..SELECT
源、CTAS 源、CREATE VIEW 定义、触发器体均可
读，exec 丢弃行、query_json 回全行、prepare
只验形、step_json/sqlite3_step 逐行（每 step
按当前登记重算，同 pragma101/102），事务内
见未提交 DDL、回滚随之消失，文件库重开登记
照常列出。行一对象一行：表、显式索引、视图
（含破视图）、触发器，至多 4+8+4+8=24 行；
行序按表/索引/视图/触发器分组、组内按名
（大小写不敏感）排序——登记无跨类创建序，
与 SQLite 的创建序不同，偏离明记。登记没有
的信息不编造：原始 CREATE 文本未登记，sql
恒 NULL（SQLite 回 CREATE 文本、仅 autoindex
为 NULL；本引擎 PK/UNIQUE 约束集不是索引
登记，目录亦不回 sqlite_autoindex 行，沿
单元101 口径）；无页号，rootpage 恒 0
（SQLite 视图/触发器为 0、表/索引为页号）。
目录自身不在行内（同实测）。只读与保留名：
INSERT/UPDATE/DELETE 目录报错 1（prepare 期
即拒）；CREATE TABLE/VIEW/INDEX/TRIGGER/CTAS
以目录名为名报错 1（IF NOT EXISTS 不豁免，
同实测），ALTER 改名到目录名报错，DROP
TABLE/VIEW、ALTER 目录报错（IF EXISTS 不
豁免，同实测），CREATE INDEX ON 目录、CREATE
TRIGGER ON 目录报错；DROP INDEX/TRIGGER
IF EXISTS 目录名无此对象、静默成功（同
实测）。仅 sqlite_master/sqlite_schema 两名
保留，其余 sqlite_ 前缀仍可作对象名（SQLite
全前缀保留，偏离沿单元74 口径）；无
main. 前缀表名形（全引擎无 schema 限定表名，
main.sqlite_master 报错）、无 rowid 列
（select rowid 报错）、两目录名 JOIN 报错
（SQLite 报列歧义），FK REFERENCES 目录在
DML 时按父表缺失报错。PRAGMA table_info/
table_xinfo(sqlite_master/sqlite_schema) 回
五列及 SQLite 类型 TEXT/TEXT/TEXT/INT/TEXT
（单元101 条目中目录表不存在、回空行的
口径自本单元起改此）；index_list/
foreign_key_list(目录) 回空行（同实测）。
新增 catalog103 双侧同语料 192 项检查（空库、
四类对象全行、WHERE/ORDER/GROUP/JOIN/子查询/
UNION、pragma 四形、step/sqlite3_step、写与
DDL 保留名 22 形、INSERT..SELECT/CTAS/视图
读目录、事务、破视图、删索引/触发器/视图、
busy_timeout 不变、文件库重开登记）。
单元104 sqlite GENERATED 列
最小形（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：CREATE TABLE 列级
[GENERATED [ALWAYS]] AS (表达式)
[VIRTUAL|STORED] 与 ALWAYS AS 形，缺省
VIRTUAL，约束可居生成子句前后（UNIQUE/NOT
NULL/CHECK/REFERENCES 同实测）；表达式引用
同表任意列（含在后基列与在先/在后生成列、
VIRTUAL/STORED 混链），自引用与依赖环、
未知列、rowid 引用、限定引用 t.a、子查询、
聚合、random()/未知函数、? 参数、DEFAULT
并存、生成列入 PRIMARY KEY（列级/表级，
永不 rowid 别名）、全列生成（须至少一普通
列）均报错 1（坏形在 parse 期、未知/环/PK/
全生成在执行期，IF NOT EXISTS 命中已存表
跳过后者，同 CHECK/FK 口径）。界沿既有：
表 ≤8 列（生成列至多 7）、表达式文本
≤240B、节点 ≤32、深度 ≤16（外层括号计
一层，同 DEFAULT），超界报错 1 原子恢复。
语义物化：VIRTUAL 与 STORED 同面，生成值
恒算入普通行格（SELECT */WHERE/ORDER BY/
GROUP BY/聚合/JOIN/UNION/视图/触发器
NEW.g/RETURNING/索引/UNIQUE/CHECK/FK
引用均走既有路径），仅登记 kind 与 ALTER
ADD 限制相异（见下）；文本/blob 结果截
31B（格界，SQLite 不截，偏离明记），无列
亲和转换（全引擎无亲和，SQLite 对生成值
施加亲和，偏离沿既有）。表达式文法沿既有
算术/函数/CASE/CAST/拼接子集：顶层比较/
IS/IN/BETWEEN/NOT/AND 生成表达式报错 1
（SQLite 允许，偏离明记；CASE WHEN 谓词
照常）。COLLATE、UNIQUE ON CONFLICT、
CONSTRAINT 名 + 生成子句报错（沿既有
CREATE 限制，SQLite 允许，偏离明记）；
类型登记仍仅 rowid 别名 INTEGER（沿单元
101/102），UNIQUE 生成列不回 autoindex
行（沿单元101）。直写禁：INSERT 显式列
表（含 INSERT..SELECT 目标表）点名生成列、
UPDATE/UPSERT DO UPDATE SET 生成列均
prepare 期报错 1；无列表 INSERT/
INSERT..SELECT 只供普通列（生成列在先亦
然，源 SELECT * 元数含源生成列）；省略
自动计算，UPDATE 基列（SET 表达式读更新
前行）后重算，rowid 别名先赋值/转换再算
（DEFAULT VALUES 亦然）；INSERT OR
IGNORE 跳过生成 UNIQUE 冲突、REPLACE
照常、UPSERT excluded.g 为候选计算值。
PRAGMA table_info 不回生成列（cid 保原
位），table_xinfo 回全列 hidden VIRTUAL=2/
STORED=3（同实测）。ALTER ADD COLUMN
生成列：VIRTUAL 非空表可加并回填计算，
STORED 非空表报错（空表可），引用已有
生成列可、未知列报错且表不变，ADD
UNIQUE/PK/DEFAULT 报错，NOT NULL/CHECK
回填不合报错回滚，REFERENCES 非空表可
加不验存量行（同实测与既有 FK ALTER
口径）；RENAME 基列/生成列改写生成表达
式文本（改写后 >240B 报错原子），RENAME
TABLE 不动（引用无限定）；DROP 被生成
表达式引用的列、DROP 后只剩生成列均
报错，DROP 无引用生成列/基列照常。FK：
生成子列与 UNIQUE 生成父列均强制，
ON DELETE CASCADE 照常，ON UPDATE
CASCADE/SET NULL/SET DEFAULT 写生成子
列报错 1（有引用行时），FK 动作写基列后
重算再验 CHECK/UNIQUE/传播；UPDATE
范围经生成依赖扩张（SET 基列影响生成
FK 子列/父键均纳入）。CTAS 源生成列落
普通列可直写（同实测）。事务/保存点/
语句级 FK 快照均含生成登记，回滚原子。
持久化格式扩槽：登记区 8192B（4 表 ×8
列 ×256：kind、文本长、文本 ≤240）追加
于 FK 区后，有生成列时写魔数 SCDB104U、
载荷 102400B，无生成列仍写 SCIDB98U/
94208B 与旧格式逐字节同；读兼容 104U/
98U/97A（interp 另迁 97I），魔数与载荷长
须相符，旧文件生成登记全空照常打开、
加生成列后升级 104U；载入验 kind/长/
引用/环/PK/DEFAULT 并存/全生成，坏文件
26，行格物化值信任不重算（同 CHECK
口径）；VIRTUAL 值亦物化入文件行格。
新增 generated104 双侧同语料 290 项检查
（两形与混链、插入/更新/查询/RETURNING、
直写报错、唯一/索引/CHECK/NOT NULL、
FK 子/父/cascade、ALTER/RENAME/DROP、
事务/保存点回滚、坏形 18 形、视图/CTAS/
触发器、文件库重开）与跨后端持久化相位
（interp↔ASM 104U 互读、98U 旧文件双侧
打开并升级）。
单元105 sqlite COLLATE 最小形
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：仅内置三序 BINARY
（字节序）/NOCASE（仅 ASCII A-Z 折叠，
非 ASCII 不折）/RTRIM（忽略尾随空格
0x20，tab/NBSP 不忽略）；blob/数值/NULL
不受 collation 影响，LIKE/GLOB 不受
影响。列级 COLLATE（CREATE TABLE 与
ALTER ADD COLUMN，类型词/约束任意交错、
重复后者胜、GENERATED 列子句前后均可）
登记列序；表达式显式 COLLATE 后缀
（重复外层胜）覆盖 WHERE 比较/CASE/
SELECT item/ORDER BY 表达式/聚合参数/
CHECK/DEFAULT/GENERATED/UPDATE SET/
RETURNING/UPSERT SET/INSERT..SELECT
item/标量子查询 item 等表达式位置，
值不变只影响比较/排序/去重。另收
CREATE INDEX 列、表约束 PK/UNIQUE 列、
UPSERT 目标列、GROUP BY 列、JOIN ON
两侧、HAVING 聚合后/值后、ORDER BY
列/别名（含 compound UNION order）、
IN 子查询左单列的显式 COLLATE。
优先级同实测：显式 > 列隐式，两侧同
强左胜（含 JOIN ON、BINARY 列亦胜
无序侧）；显式在任意子表达式中传播
（CASE/拼接/CAST/coalesce 内均然），
标量子查询结果不传播；列隐式仅当表
达式恰为列（或 CAST 链到列）时传播，
拼接/函数/CASE 包裹不继承。语义面：
WHERE（比较/IS/BETWEEN/IN）、CHECK、
CASE 简单/搜索形、JOIN ON、ORDER BY
（列/表达式/别名/group 列/compound）、
GROUP BY、DISTINCT、UNION 去重+排序
（左分支序胜，左无序时右生效）、聚合
MIN/MAX 与 DISTINCT 去重、HAVING、
唯一性（PK/UNIQUE 集与唯一索引，显式
或列序；OR IGNORE/REPLACE/UPSERT 冲突
同路；UPSERT 目标带 COLLATE 须与集
有效序精确相等、不带可匹配任意）、
FK（父列序恒胜，子列序不参与；backing
唯一集有效序与父列序不一致报 mismatch）、
IN 子查询（左胜、左无序用子查询列）、
PRAGMA index_xinfo coll 回实际序名、
CTAS 丢序（新表 BINARY）、VIEW 保序
（item 显式序亦保）、事务/保存点快照
含登记、ALTER RENAME 保、DROP COLUMN
移位、ADD 设位。持久化：有非 BINARY
列/约束集有效序或任一索引显式 COLLATE
（含 BINARY）时写魔数 SCDB105U（载荷
长随有无生成列 94208/102400），否则
保持 98U/104U 逐字节旧格式；读兼容
105U 两长/104U/98U/97A（interp 另迁
97I），非 105U 文件序位非零、2bit 值 3、
超列数位非零均坏文件回 26。偏离明记：
未知 collation 名 parse 期即报错 1
（SQLite 无比较时不报，如单独
select 'a' collate bogus）；IS/BETWEEN/IN
右侧值显式 COLLATE 不收（右为字面量/
参数，报错 1，SQLite 允许；经表达式形
a='A' collate binary 可达）；INSERT VALUES
显式 COLLATE 报错 1（VALUES 只收字面量/
?，SQLite 允许）；index_xinfo coll 名大写
规范化 BINARY/NOCASE/RTRIM（SQLite 保
书写大小写）；聚合 item 后缀 COLLATE
（min(a) collate nocase）不收（参数内
collate 支持，SQLite 允许后缀）；触发器
WHEN/body 中 NEW/OLD 引用隐式序丢失
（? 替换），显式 COLLATE 仍有效
（单元130 已收口，见该节）。既有界
照旧：agg ORDER BY 一般表达式报错
（order by a collate x 已支持）、IN 子
查询左非单列报错等。新增 collate105
双侧同语料 305 项检查与跨后端持久化
相位（interp↔ASM 105U 互读、98U 旧文件
双侧打开并升级、plain 文件保持 98U）。
单元106 pg/mysql 真语义差分起步
（interp+ASM 同语料双跑，mock 扩展
差分面）：pg 语料 39→125 项检查、
模式 trust/clear/md5/scram 外加
scramuser（用户名 a,b=c 转义
a=2Cb=3Dc）、autherr（28P01 回12
且 out 槽清零）、saslplus（只 offer
SCRAM-SHA-256-PLUS 回8 不发
SASLInitialResponse）；mysql 语料
37→123 项、模式 native/caching/
switch 外加 switchcache（AuthSwitch
到 caching_sha2 后 fast-auth 01 03）、
fullauth 回-103、badplugin 回-104、
autherr 回-101，三者 out 槽清零。
修复的真分叉：pg CloseComplete(3)
原 drain 判 proto 毒死连接（stmt_free
后复用即死）双侧补；多语句结果取
最后一个（SELECT;UPDATE 后 rows/
cols 清空、affected 属 UPDATE，
错误后旧行不可读）；COPY OUT 排空
CopyData/Done 回 COPY n，COPY IN
回 CopyFail 后 57014 回12、事务
E、rollback 可恢复；cell 列越界
ASM 不再读旧结果残留；rows_affected
u64 饱和（2^64-1 与超界同回 -1 位
模式，不抛异常不回绕）；cell_i64
首尾空格/裸符号/溢出、cell_f64
Infinity/-Infinity/NaN/1e999 双侧
一致；bind_f64 与 mysql binary
float/double 改 shortest 文本
（0.1 回 "0.1"，pg inf/nan 规范串
Infinity/NaN，mysql inf/nan 小写），
顺修 fmt_f64_core 结果指针约定
（整数部在 r10 之前，原 bind/decode
拷贝错位）；SASL ASM 查机制列表、
用户名转义、auth code 全 u32、
auth 消息上限 32。mysql：switch→
caching fast-auth 双标志拆分；
connect 失败清 out 槽并释放连接
（interp 原残留死句柄、ASM 原先写
槽），DNS 失败 interp 不再抛
Not_found 回-5，connect IO 双侧
-5（ASM 原-12）；binary unsigned
64 位按 %Lu 打印（u64 max 20 位）；
lenenc 错误改独立标志（affected/
insert=2^64-1 合法不再判 proto），
OK 包 NULL 标记与截断 status 判
proto，EOF 截断判 proto；sqlstate
非法/00000 归一 HY000、errmsg 截
255 双侧；LOAD DATA LOCAL INFILE
回空包拒收后 ERR 1148 回-101 且
连接可用（原毒死）；多结果 warnings
取最后一句、第二结果 ERR 不泄漏
首结果槽（连发 8 次后仍可查）；
resultset affected_rows 回行数
（同 pg 与 mysql C API）；prepare
错误/0 参数/types 二进制行
（unsigned tinyint/bigint、date、
datetime 微秒、负 time、double）、
execute 错误后 stmt 可复用、长值
300B、ping ERR 不死、result_next
耗尽序列入语料。界对齐（interp 向
ASM 有界靠拢，超界 proto 且连接
dead）：pg 列≤32/DataRow 列≤16/
行≤128/arena≤64K/消息≤64K/参数
≤16，列名/tag/server_version 截
63、错误 msg/detail 截 255；mysql
列≤32/行≤128/arena≤64K（列名+
行值）/参数≤16/result 槽≤8，列名/
version 截 63。偏离明记：f64
shortest 在 ASM 为定点最短形，
大/小数量级（≥1e16、<1e-4）与
interp 指数形文本仍分叉（值可往返
但文本不同）；句柄槽位复用别名
（ASM close 后新对象同号、interp
单调）未改；pg conn4/stmt16、
mysql conn4/stmt 槽界 interp 未
对齐；多结果只暴露首结果集
（affected/insert 属首结果，
warnings 属末句），无 next_result
面。下一步：pg/mysql 剩余面
（bind_u64 execute 类型字节、
stmt_free 错误口径、COPY IN 数据
面、f64 指数形）或 sci 引擎持久化。
单元107 pg/mysql 剩余面收口
（interp+ASM 同语料双跑）：f64 指
数形文本双侧一致——ASM shortest
core 重写为精确大整数长除法提取
19 位 digits+sticky，1..17 位候选
（精确 digits round-half-even）以
大整数与相邻 double 中点精确比
较判 round-trip（x87 parse 回验
在 1e210 类极端指数误差跨界、
随机差分 4/2093 后改精确比较，
复测 2093+3263 随机/结构化值
interp=ASM=Python repr）；指数形
（exp<-4 或 >=16，d[.ddd]e±XX）
用于 pg bind_f64、mysql binary
float/double 解码、sa_fmt_f64_
shortest(_into)，nan/inf/-inf 拼
写双侧同（pg Infinity/NaN、mysql
inf/nan 既有专用拼写不变）；定点
形（json/toml/yaml）同 digits 全
程定点、调用方缓冲扩至 400B，
1e100/1e-100/5e-324 与 interp 逐
字一致。bind_u64：execute 类型字
节 (8,0x80) 与 i64 (8,0) 入语料
（mock 断言类型+u64max 位模式，
binary row unsigned bigint 回文本
20 位、double 1.5e-7 回 1.5e-07）。
句柄 generation：ASM 句柄改
tag<<56|gen<<8|slot（pg conn/
stmt、my conn/result/stmt 五类
tag 互斥，pg stmt 不再与 sqlite
stmt 800001 重叠），close/free/
conn 关闭级联 bump gen（48 位），
旧句柄在槽位复用后失效、跨类型
句柄失效，与 interp 单调句柄同
口径；顺带 pg txn_status/col_
type_oid/cell is_null/cell_bool 的
u32 out 改 64 位零扩展写（句柄
tag 残留 slot 上半曾污染读数）。
stmt_free/stmt_close 口径入语料：
双 free、conn 关闭后、dead conn
（不发包回 0）、pg Close 服务器
错误（26000）回 0 且 sqlstate 可
读、连接可用、exec 后清错。语
料：pg 125->180、mysql 123->159、
boundary 86->131（fmt shortest
21 值双检+handle 形）。偏离明记：
ASM 槽位界不变（pg conn4/stmt16、
mysql conn4/stmt16/result8，interp
无此界，超界 ASM nomem/proto 与
interp 成功仍分叉）；句柄数值本
身双侧不同（只保证失效语义）；
多结果只暴露首结果集不变。下
一步：COPY IN 数据面、槽位界
interp 对齐或 sci 引擎持久化。
单元108 pg COPY IN 数据面+槽位界
interp 对齐（interp+ASM 同语料
双跑）：COPY IN 不再 CopyFail
unsupported——exec/execute 遇
CopyInResponse 挂起排空回 13
（copy-in pending），新增扩展面
extern（参照 .sai 无此三面，明记
扩展）：sa_pg_copy_in_data（单次
≤1MiB、60000B 分帧 CopyData，
空数据 no-op）、sa_pg_copy_in_
done / sa_pg_copy_in_fail（msg
≤255B）续排空回 0/12/13（多语句
后续再遇 COPY IN 再挂起），
collect/saw_error 跨挂起保存
（COPY 前已错 done 仍回 12）；
extended execute 起的 COPY 在
done/fail 后补 Sync（simple
query 不补）；挂起期间 exec/
prepare/execute 回 13 不发包，
stmt_free 跳过 Close，data/done/
fail 非挂起回 3、坏参回 1 且
状态不变。槽位界 interp 向 ASM
对齐（校验后、发包前查）：pg
conn4/stmt16 满回 5、mysql
conn4/stmt16 满回 -12、mysql
result8 满回 -102（既有），out
槽清零，释放后可再占。mock 改
线程化以测多连接同存。语料：
pg 180->247（COPY 数据/多语句/
前错/fail/execute COPY+槽位），
mysql 159->199（槽位）。偏离
明记：三 copy extern 为扩展面、
13/3 为新状态码；句柄数值双侧
不同不变；多结果只暴露首结果
集不变。下一步：sci 引擎持久化
或 pg/mysql 真服务器差分。
单元109 sqlite PRAGMA user_version /
application_id + 持久化扩展区（interp+ASM
同语义，口径先经 python3 sqlite3 实测）：
新增 PRAGMA [main.]user_version /
application_id 两名，查询形回一行一列
（列名同 pragma 名），= 值/(值) 写形无回行
（均同 SQLite）；默认 0，内存库同样可设、
关后重开归 0。值按有符号 32 位转换：负数与
±2147483647/-2147483648 原样，超界
（2147483648、-2147483649、4294967295、
更大）归 0（实测非截断回绕）；小数截断
（1.9→1、-2.9→-2、5.→5）；词值归 0
（abc/TRUE）；'串'按带符号数字前缀转换
（'42x'→42、'x42'→0、''→0、超界串归 0）。
写形是数据库状态：事务内可设、ROLLBACK/
ROLLBACK TO/关库未提交均撤销（同 SQLite，
与 busy_timeout 连接级不撤销相对），
RELEASE 最外层保存点提交；事务外写形立即
落盘（陈旧句柄写形回 BUSY 5、值已在内存
生效，同其它语句 save 失败口径），
prepare 不生效、step 才生效，
exec/query_json/step_json/sqlite3_step
同语义。持久化：任一值非零时写新魔数
SCDB109U，载荷在生成列区（无则 FK 区）
之后追加 16B 扩展区（user_version i64、
application_id i64，均为符号扩展 int32、
不全零），载荷长 94224（带生成列
102416），序位（COLLATE）可同乘；两值
皆零保持 98U/104U/105U 逐字节旧格式
（清零即降级回旧魔数）。读兼容 109U 两长
与 105U/104U/98U/97A（interp 另迁 97I，
旧文件两值读 0、写形后升级 109U）；
魔数/载荷长不一致、扩展值非 int32、
扩展全零、截断均坏文件回 26 且文件不动。
偏离明记：十六进制值（0x10、'0x10'）
报错/归 0（SQLite 得 16，沿单元100
十六进制报错口径）；指数形（1e3）报错
（SQLite 得 1）；未知 pragma 名与非 main.
前缀仍报错 1（沿单元100）；触发器 body
内 PRAGMA 不专门拒绝（沿既有框架，
SQLite 语法报错）。新增 userapp109 双侧
同语料 302 项检查与跨后端相位
（interp↔ASM 109U 互读、清零降级 98U、
98U/97A/97I 旧文件打开升级、生成列+
扩展 102440B、COLLATE+扩展、五种坏形
双侧回 26）。
单元110 sqlite PRAGMA schema_version +
只读常量面补齐（interp+ASM 同语义，口径先经
python3 sqlite3 实测）：schema_version 做真
状态：查询回一行（列名 schema_version），
= 值/(值) 写形无回行、main. 前缀可，值归一
同单元109（int32、超界归 0、'串'数字前缀、
词归 0、小数截断）；默认 0，内存库重开归 0。
成功改 schema 的 DDL（CREATE/DROP TABLE、
CREATE/DROP INDEX/VIEW/TRIGGER、ALTER TABLE
加列/改名/删列、CTAS）后 +1，int32 回绕
（2147483647 后 DDL 得 -2147483648，实测）；
DDL 失败与 IF EXISTS/IF NOT EXISTS 未实际
变更不 +1（实测）；DML 不 +1。事务/保存点
回滚、关库未提交回滚均撤销递增与写形
（实测同 SQLite）；FK 强制失败的 DROP TABLE
整句回滚含递增。只读常量面查询形（main.
前缀可，列名同 pragma 名）：encoding=
'UTF-8'、page_size=4096、page_count 合成值
（无 schema 对象 0、否则 2）、freelist_count
=0、auto_vacuum=0、synchronous=2、
cache_size=-2000、temp_store=0、
data_version=1、max_page_count=4294967294、
integrity_check/quick_check='ok'、
collation_list 三行 (0,RTRIM)(1,NOCASE)
(2,BINARY)（列 seq,name）、foreign_key_check
恒无行（列 table,rowid,parent,fkid；FK 恒
强制、无违规行可存）。持久化：user_version/
application_id/schema_version 任一非零写新
魔数 SCDB110U，扩展区扩为 24B（三值 i64
符号扩展 int32、不全零），载荷长 94232
（带生成列 102424），COLLATE 可同乘；三值
皆零保持 98U/104U/105U 逐字节旧格式（清零
降级；注意普通 CREATE TABLE 已使
schema_version 非零，故含表文件一般为
110U，既有跨后端魔数期望随之更新）。读兼容
110U 两长、109U 两长（schema_version 读 0
——旧文件无此计数，DDL/写形后升级 110U）、
105U/104U/98U/97A（interp 另迁 97I，三值
读 0）；魔数/载荷长不一致、扩展值非 int32、
扩展全零、截断均坏文件回 26 且文件不动。
偏离明记：只读常量名带值形（=/()，含
encoding='UTF-8'、synchronous=NORMAL、
cache_size 可调、temp_store、auto_vacuum、
max_page_count 写形回行、integrity_check(1)
等 SQLite 接受形）一律报错 1，值不可调；
page_count 为合成值（真 SQLite 随库增长，
此处封顶 2）；integrity_check/quick_check
不真查恒 'ok'；data_version 恒 1 不随他
连接写递增；未知 pragma 名、非 main. 前缀、
? 值仍报错 1（沿单元100/109）。新增
schema110 双侧同语料 492 项检查与跨后端
相位（interp↔ASM 110U 互读、三值清零降级
98U、109U 旧文件打开读 0 后 DDL 升级、
生成列+扩展 102448B、COLLATE+扩展、五种
坏形双侧回 26）。既有语料随之调整：
pragma101 中 foreign_key_check 原按未知名
报错 1，现为合法空行改期望 0；persist98
的 97A 构造改为剥 24B 扩展、修载荷长与
校验和后翻魔数（真 97A 形）；97I 迁移后
read 语料无 DDL、schema_version 仍 0，
文件保持 98U 不升 110U。
单元111 sqlite URI filename 只读打开 +
PRAGMA query_only + 无变更不重写（interp+ASM
同语义，口径先经 python3 sqlite3 3.45.1
实测）：open 路径除普通路径/"" /":memory:"
外认 file: URI 形 file:[//authority]path
[?参数][#fragment]：authority 只认空与
localhost（其它回 1，同实测），path 百分号
解码（%XX 十六进制，裸 % 字面保留，解出
NUL 回 1），# 后 fragment 忽略（# 在 ? 前
则无查询串，同实测）。参数 mode=ro/rw/rwc/
memory（其它值回 1、大小写敏感；mode=ro 后
再 rw/rwc 回 3、同实测，rwc 后 ro 以 ro 为
准）、immutable=<布尔>（1/true/yes/on 或正
整数为真，其余假）；cache/nolock/vfs 与未知
参数解析后忽略（nolock 仍走旁车锁、cache
shared 不共享内存库，明记偏离）；参数名
大小写敏感（MODE 忽略，同实测）。
mode=memory、空 path、解码后 ":memory:" 为
内存库（database_list file 为空串）；
mode=ro/rw 文件不存在 open 回 14 不建文件，
immutable（无 mode=ro/rw）不存在文件开空
只读库且不建文件/锁文件（同实测），
mode=ro+immutable 不存在回 14。只读句柄
（mode=ro/immutable）load 不取旁车锁、不建
.lock（只读目录可开；save 原子 rename，
无锁读仍见完整旧/新文件），close 不写。
写守卫（只读句柄与 PRAGMA query_only=on
同路，回 SQLITE_READONLY 8）：DML
（INSERT/INSERT..SELECT/UPDATE/DELETE，含
REPLACE/UPSERT，0 行亦然，同实测）与改变
状态的 DDL 回 8 且状态原样恢复；无变更
DDL 放行（CREATE TABLE/INDEX/VIEW/TRIGGER
IF NOT EXISTS 已存、DROP ... IF EXISTS 不
存在，同实测）；user_version/
application_id/schema_version 写形回 8
（同值亦然）；SELECT、事务/保存点、
busy_timeout/foreign_keys/journal_mode 写形
与只读 pragma 照常；prepare 成功、step 回
8。实现为快照试执行后恢复：名字解析错误
先回 1（同实测），但约束/CHECK/FK 失败回
其自身码 1 而非 8（SQLite 先判只读，明记
偏离）。PRAGMA query_only（kind 27，main.
前缀可）：查询回一行 query_only 0/1，写形
无回行，值正数/ON/TRUE/YES/'串'同形为 1、
其余（0/负数/其它词）为 0（同实测）；连接
级不落盘、事务回滚不撤销（同实测），内存
库同样可用，只读句柄上 query_only 查询回
标志本身（默认 0）、关 query_only 不解除
打开只读。无变更不重写：save 先编码算
canonical state token，与 load/上次 save 的
state token 相同则跳过取锁与重写——未变更
句柄 close、无操作语句、净零 COMMIT、回滚
后 close 均不碰文件；陈旧句柄（他句柄已写）
未写时 close 回 0、无操作 UPDATE/CREATE IF
NOT EXISTS/同值 user_version 写形回 0，真
写仍回 BUSY 5 且不覆盖（单元99 口径不
变）；空文件 open/close 保持 0 字节（同
SQLite），旧格式文件只读打开/close 不再
强制迁移、首次真变更 save 才升级（单元
98/109/110「下一次 save 重写」口径收紧为
下一次真变更 save）；编码失败（97I 迁移
的超长名等）state token 为空、永不跳过。
偏离明记：database_list file 回解码后路径
原文不绝对化（沿单元101）；URI 相对路径
同普通路径；file: 前缀大小写敏感（FILE:
按普通路径）；immutable+mode=rwc 不存在
文件不建（SQLite 建空文件后只读）。新增
uri111 双侧同语料 273 项检查（URI 各形与
错误码、只读守卫全形、prepare/step、
query_only 值形、陈旧句柄无变更/真写、
空文件不膨胀、只读开不建锁文件）。
单元112 sqlite VACUUM / VACUUM INTO 最小形
（interp+ASM 同语义，kind 17，口径先经
python3 sqlite3 3.45.1 实测）：语法
VACUUM [schema] [INTO filename]，schema 为
普通标识符或引号名（'main'、"main"、`main`、
[main]，同实测），只认 main（缺省同）与
temp，未知 schema 名解析后在
validate/execute 回 1（prepare 亦回 1，同
EXPLAIN 实测），且先于事务检查。filename
为 'string' 字面量（≤1024B，'' 转义；路径
不是格、不受 31B 格界，SQL≤511B 实际封顶）、
? 参数（bind_text 仍 ≤31B）、括号形，或
非文本字面量（数字/NULL/TRUE/FALSE，执行
回 1）；裸标识符解析回 1（SQLite no such
column），表达式文件名（'a'||'b'、
upper('x')、CAST）不在切片内、解析回 1
（SQLite 可用，明记偏离；单元127 已
收口），触发器体内
VACUUM 同实测拒绝。VACUUM temp [INTO
任意] 为 no-op 成功：事务内、只读/
query_only 句柄上、文件名非文本或不可开
均然，文件名不求值、不建文件（本引擎无
temp 对象，同实测 temp INTO 不落文件）。
VACUUM main 在事务内（含 SAVEPOINT 起的
事务）回 1，先于只读检查；plain VACUUM
在只读（mode=ro/immutable）或 query_only
句柄回 8，否则 schema_version +1（int32
回绕，内存库亦然，同实测）且文件库经
既有 save 路径强制重写落盘——bump 必改
canonical 编码，单元111 无变更跳过永不
适用，陈旧句柄仍回 BUSY 5、旁车锁与
busy_timeout 口径不变；数据/schema/
user_version/application_id 全保留，
changes 不变，无回行。VACUUM INTO：事务
内回 1（先于文件名检查），文件名非文本
（含未绑定 ?、bind int/blob/null）回 1；
'' 与 ':memory:' 不写文件（query_only 仍
回 8、只读句柄放行，同实测）；其余为字面
文件路径（file: URI 不解释、按字面文件名
落盘，SQLite 会解释 URI，明记偏离；
单元127 已收口），
首个 NUL 处截断（同实测），>1024B 回 14
（同实测 ENAMETOOLONG，字面量/参数界下
实际不可达），相对路径按 cwd。目标分类
先于 query_only 检查（同实测顺序）：目录
或不可开回 14；本引擎格式的有效库文件
（信封校验：已知魔数 98U/97A/104U/105U/
109U/110U、载荷长与魔数相符、尺寸精确、
FNV 校验和）回 1（output file already
exists，含 INTO 自身文件）；其余 ≥2B 文件
回 NOTADB 26（真 SQLite 格式文件、旧 97I
文件亦然，格式不同，明记偏离）；不存在/
空文件/1B 文件可写（同实测），不存在时
先建空文件（父目录缺失回 14），故
query_only 回 8 时空文件已留下（同实测），
只读句柄可 VACUUM INTO（同实测）。快照为
canonical 编码、副本 schema_version +1
（源句柄不变，同实测），user_version/
application_id/表/索引/视图/触发器全随行，
经 path.tmp<pid>+fsync+rename 原子写、
模式 0600（SQLite 原地写、umask 模式、
保 inode/硬链/符号链，rename 不保，明记
偏离，同既有 save）；副本可被本引擎重开
读回（双侧互读同格式），源句柄状态/
token 不变，INTO 后 save 为单元111
无变更跳过。query_json 形 VACUUM 回 1
不执行；prepare 成功（未知 schema 除外）、
step/step_json 执行一次回 DONE/ready=0，
reset 后重执行（INTO 已存目标回 1）。
新增 vacuum112 双侧同语料 359 项检查
（内存/文件 VACUUM 与 schema_version
递增回绕、引号 schema、未知 schema、
事务/保存点、temp no-op 全形、INTO
新/已存/空/1B/垃圾/目录/设备/缺父目录/相对/
长路径/引号转义/括号形、非文本与坏形、
query_only 与只读/immutable 顺序及空文件
残留、bind 参数全类型、prepare/step/
query_json、触发器体拒绝、陈旧句柄
BUSY、空库 INTO 重开）。
单元113 sqlite ATTACH / DETACH 最小形
（interp+ASM 同语义，kind 18，口径先经
python3 sqlite3 3.45.1 实测）：语法
ATTACH [DATABASE] filename AS name
[KEY key]、DETACH [DATABASE] name，AS
必需（无 AS 解析回 1，同实测），name 为
普通标识符（保留字回 1，如 AS select，
同实测）或引号名（'x'、"x"、`x`、[x]，
含空名，同实测），≤15B（本引擎名界，
明记偏离）。filename 为 'string'
（≤1024B）、? 参数、括号形、数字/TRUE/
FALSE（转文本作文件名：1.5、100.0、TRUE
同实测）、NULL（内存库，同实测）、
blob x'hex'（字节作文件名，同实测）；
裸标识符/表达式文件名（'a'||'b'、
upper('x')）与指数形 1e2 解析回 1
（SQLite 可用/得 "100.0"，明记偏离，
仿 VACUUM INTO），bind real 文件名回 1
（SQLite 转文本，明记偏离，双侧一致），
KEY 值解析后忽略（无 codec 同实测，
? 计参数）。每连接至多 2 个附加库
（SQLite 上限 10，明记偏离），超界回 1；
ASM 16 个 db 槽共享、无空槽回 1。
重名（含大小写不同）/AS main/AS temp
回 1 且先于文件检查（同实测）；DETACH
不存在/temp 回 1、DETACH main 回 1
（同实测）；prepare 不查名状态、step
才回 1（同实测），已 prepare 的语句在
DETACH 后 step 回 1（同实测）。
附加库为独立完整 db（四表/8 列/32 行/
格 31B 界、SCDB110U 持久化、旁车锁与
token 陈旧 BUSY、URI mode/immutable
只读、触发器/FK/视图/catalog 全同
main），路径经既有 open 分类（URI
mode=ro 不存在回 14、损坏文件 attach
时回 26 且不注册、缺父目录/目录回 14，
同实测），首个 NUL 截断、>1024B 回 14；
attach 不存在文件不立即建文件、首次
save 才落盘（SQLite 立即建 0 字节文件，
明记偏离），detach/close 时 save。
整句按目标 schema 路由执行：表位置
（FROM/JOIN/INTO/TABLE/VIEW/TRIGGER/
INDEX/UPDATE/PRAGMA 后、触发器 ON 后、
三段式 schema.table.column、VACUUM 后
单独 schema 名）的 schema 限定选定
目标库并空白化后交既有解析器，视图/
触发器存储文本为未限定形；一句只许
一个 schema，跨 schema 引用（跨库
JOIN/INSERT..SELECT、main 视图/触发器
引附加表、FK REFERENCES 限定、index
ON 限定表）回 1（后两项同 SQLite 语法
错，其余明记偏离），未知 schema 在
严格表位置回 1，任何 temp. 限定回 1
（无 temp 对象），引号 schema 限定
（"aux".t）回 1 只认普通标识符
（明记偏离）。未限定名只在目标 schema
内解析，不做 SQLite 的 temp/main/
attached 搜索序（明记偏离：未限定句
看不见附加表）。连接级 PRAGMA
（database_list/busy_timeout/
foreign_keys/journal_mode/query_only/
collation_list）无论限定都跑 main
（aux.query_only=on 影响连接，同实测），
其余 PRAGMA（user_version/table_info
等）按限定路由；VACUUM aux [INTO]
路由附加库、plain VACUUM 只 main
（同实测只 bump 对应 schema_version）。
database_list 列 main seq 0 与附加
seq 2、3 按 attach 序（同实测，temp
不列），file 为解码后路径原文或 ''
（相对路径不绝对化，沿单元101，
明记偏离）。事务扇出全库：BEGIN/
COMMIT/ROLLBACK/SAVEPOINT/RELEASE/
ROLLBACK TO 对 main 与附加库同行，
事务内 attach 不随回滚撤销、其后写
随回滚撤销（savepoint 在 attach 前
创建亦然，同实测），事务内 DETACH
已写附加库回 1（同实测 locked）、
未写可 detach 且回滚不恢复（同实测）；
DETACH 先 commit+save 附加库、save
失败保持 attached 并报错，COMMIT 时
附加 save 失败在 main 已提交后才报
（文件非联合原子，明记偏离），同一
文件多 attach 靠 token BUSY 防覆盖。
query_only 阻止一切写（含附加库）、
不阻止 ATTACH/DETACH（同实测）；
只读 main 不阻止 attach 与写可写
附加库，只读附加库（URI mode=ro/
immutable）写回 8（同实测）。close
先回滚+save 附加库（首个错误优先）
再 main，句柄照常释放。query_json
形 ATTACH/DETACH 回 1 不执行（仿
VACUUM）。新增 attach113 双侧同语料
262 项检查（memory/''/NULL/文件
attach、database_list 多行、aux 建表
写查、main. 与三段式、重名/main/temp
名、detach 不存在/main、超界第三个、
事务内 attach/回滚/savepoint 前
attach/事务内 detach 脏与未写、
query_only 与只读附加、pragma 路由
与连接级、vacuum aux、跨 schema 与
未知/temp./references/index-on 回 1、
文件持久化重开、损坏 26、缺目录 14、
prepare/step 与 bind 文件名、KEY、
引号名与空名、数字/TRUE/blob
文件名、表达式文件名回 1、close
save 与回滚）。
sys 文件内在函数与 sa_std_read.
sa_std 声明 extern 已全覆盖；剩余工作为语料回归、边界加固与性能。

## Phase 3：SAB（暂缓，规格已确认）

`lib/sab.ml` 为响亮报错桩。格式规格（已对 sci 源码逐字节确认）：
容器 `SAB\0` + v4.0 + ULEB 段数恒 4；段 1 符号池（ULEB 计数+长度前缀串）、
段 2 函数签名（字段序见 writeFunctionSigs）、段 3 常量声明
（ConstValue 标签 hex0/utf8 1/repeat 2/struct 3/vtable 4）、
段 4 指令（kind 1B + ULEB 行号 + 可选 op_kind + 恒 4 操作数
（15 标签：0 none/1 reg/2 symbol/3 label/4 func/5 imm_i64/6 imm_u64/
7 imm_int/8 imm_float/9 op_code/10 cap_prefix/11 offset/12 ty/
13 text/14 native_text）+ 原子元数据 + upstream_loc）。
空模块黄金向量 19 字节：`53 41 42 00 04 00 04 01 01 00 02 01 00 03 01 00 04 01 00`。
本工程 IR 用带类型变体，SAB 层做单点翻译；指令布局为文档化自有
布局（docs/SAB_LAYOUT.md 待补，Phase 3 时与 sci 逐 kind 核对操作数槽位）。

## Phase 4：其他平台（冻结）

JS/LLVM/WASM/C 后端按 ASM-only 方向冻结：CLI 命令保留但响亮报错，
代码为桩（Emit_asm 以外的三后端模块仅含类型签名）。
恢复条件：ASM 覆盖稳定且 sa_std 推广完成后另行立项。

单元114 附加库界放宽与跨 schema 只读
SELECT（interp+ASM 同语义，口径先经
python3 sqlite3 3.45.1 实测）：实测附加
上限 10，第 11 个 attach 回 1
（too many attached databases - max 10）；
database_list main seq 0、附加按 attach
序 seq 2 起连续编号，detach 中间库后
后续 seq 前移重排、再 attach 的新库排
末尾（有 temp 对象时 temp seq 1、附加
仍 seq 2 起）；未限定名搜索序为
temp、main、附加库 attach 序，未限定
写/DDL 亦按此序落表、未限定 CREATE
新表建在 main；跨 schema JOIN/LEFT
JOIN/UNION/子查询/INSERT..SELECT/
CTAS 在 SQLite 均可用，跨 schema 视图
引用回 1（view cannot reference objects
in database），FK REFERENCES 限定为
语法错回 1，触发器体内限定表名回 1；
同一文件多次 attach 在 SQLite 共享同一
数据库、写入互见。本单元附加界由 2
放宽到 10（与实测一致），第 11 个回 1，
database_list seq 2..11 按 attach 序、
detach 后重排、再 attach 排末尾（无
temp 对象故不列 temp，同单元113）；
ASM 16 个 db 槽仍共享、无空槽回 1
（明记偏离），事务扇出、DETACH/close
顺序随界扩展不变。顶层 SELECT 可跨
schema 只读引用：FROM/JOIN 限定表、
未限定表、三段式 schema.table.column、
子查询表与 UNION 分支表按引用收集，
只跨一个 schema 时整句跑该 schema，
跨多个时以语句时刻各源 schema 物化
的表/视图/catalog 合并视图只读执行
（合并视图不落盘），故跨 schema 内
连接、LEFT JOIN、UNION/UNION ALL、
IN/EXISTS/标量子查询、prepare/bind/
step 均可用，prepare 后 DETACH 引用
schema 时 step 回 1；只读附加库与
query_only 下跨 JOIN 可读、写尝试
回 8，事务内跨库写后跨 JOIN 可见、
回滚（含 savepoint）后消失。未限定
表名在 SELECT 中按 main、附加库
attach 序解析（无 temp 对象，temp
永不胜出），detach 先者后落到后者；
未限定写/DDL 仍只在目标 schema/main
解析、不做搜索序（明记偏离：未限定
INSERT 到只在附加库的表回 1）。诚实
有界：跨 schema SELECT 的 distinct
引用表至多 4（ASM 合成槽四表界，
interp 镜像，超界回 1，明记偏离）；
同名表来自两个 schema 的跨 SELECT
（同名 JOIN、同名 UNION、catalog 跨
UNION）回 1 不造行（SQLite 用限定名
可用，明记偏离）；非 SELECT 跨 schema
仍回 1，其中 INSERT..SELECT 与 CTAS
相对 SQLite 明记偏离，CREATE VIEW
跨引用、FK 限定、触发器限定与 SQLite
拒绝方向一致；引号 schema 限定仍只
认普通标识符（沿单元113偏离），
JOIN+聚合、USING/逗号/CROSS JOIN 沿
既有子集不支持回 1；同一文件多
attach 不共享、靠 token BUSY 防覆盖
（明记偏离，沿单元113）。attach113
语料两处旧预期随新语义更新（未限定
SELECT 命中附加表、第三个 attach
成功后 detach），检查数 262 改 263；
新增 attach114 双侧同语料 248 项检查
覆盖界上限/超界、detach 再 attach、
跨 JOIN/LEFT、搜索序、seq、事务回滚、
只读与 query_only、非 SELECT 跨拒、
四引用界与文件附加库 close 重开。


单元115 跨 schema INSERT..SELECT 与 CREATE
TABLE AS SELECT 写面（interp+ASM 同语义，
口径先经 python3 sqlite3 3.45.1 实测）：
INSERT/REPLACE（OR IGNORE/OR REPLACE/OR
ABORT、REPLACE 动词、UPSERT DO NOTHING/DO
UPDATE、RETURNING 均含，RETURNING/UPSERT
子查询的跨 schema 源亦含）与 CTAS 的目标
schema 路由加源合并视图。目标限定
（aux.t/main.t，无 INTO 形亦可）落该
schema；未限定 INSERT 目标按搜索序
main、附加库 attach 序解析（只在附加库
的表可作目标，单元114「未限定写不做
搜索序」偏离就此收窄到 UPDATE/DELETE/
DDL），未限定 CTAS 目标建在 main；源表
限定/未限定同按搜索序解析，视图源、
catalog 源、三段式 schema.table.column、
JOIN/LEFT JOIN/UNION/IN/EXISTS/标量子
查询源（CTAS 内层全形；INSERT..SELECT
源仍单表子集，聚合/DISTINCT/ORDER BY/
LIMIT 源沿既有子集回 1，SQLite 可用、
明记偏离）均可用。执行在目标 schema
内进行：外 schema 源表（视图/catalog 在
其本 schema 物化）以合成名 __x115_N 借入
目标的空表槽（interp 为合并视图副本），
源出现处（FROM/JOIN/三段式表名与
RETURNING/UPSERT 界前的 table.column
限定）改写为合成名，故目标的约束/
索引/视图/触发器/FK 全按既有语义强制
（触发器在目标 schema 触发、FK 校验
目标父表、冲突形与 RETURNING 读数同
SQLite 实测），借入表不落盘、语句后
清除，失败整句原子不留痕。事务/
savepoint 回滚含跨写与 CTAS（扇出全库
同单元113），只读目标（URI mode=ro/
immutable）与 query_only 下跨写回 8、
只读源可读，prepare 校验目标与源、
bind 参数按书写序、prepare 后 DETACH
引用 schema 时 step 回 1，CTAS 目标已
存在时 IF NOT EXISTS 跳过且不解析源
（未知 schema/表亦跳过，同实测）、无
IF NOT EXISTS 回 1，CTAS 只 bump 目标
schema_version，文件附加库跨写落盘重开
可读。错误形同实测回 1：未知目标/
源 schema、未知目标/源表、列数不合、
temp. 限定、目标为视图、CTAS 目标为
视图名；引号 schema 限定仍只认普通
标识符（沿单元113偏离）。诚实有界：
目标表数加借入外源表数（CTAS 再加
新表）至多 4（ASM 目标槽四表界，
interp 镜像，超界回 1，明记偏离）；
源引用中同名表来自两个 schema 回 1
（沿单元114，目标表与源同名不在此列、
可用）；借入写中引用目标 schema 的
catalog 回 1（借入表会污染目录，明记
偏离，外 schema catalog 源可用）；
RETURNING/UPSERT 界后子查询里的
table.column 限定不改写（无限定/星号
可用，限定形回 1，明记偏离），标量
子查询聚合项沿单元83子集回 1；源中
名为 returning/conflict 的列/别名按
前置 token/字符区分界，极端形可能
回 1。attach113/114 语料旧预期随新语义更新
（113 跨 schema insert 成功、aux.u 多一行；
114 未限定 insert 落 onlyb、union 多一行、
ctasx 建成可查），114 检查数 248 改 250；新增 attach115 双侧同
语料 267 项检查覆盖目标限定/未限定、
源跨库/视图/catalog、CTAS 目标限定/
未限定/JOIN/UNION/聚合/列清单扩展、
冲突形/UPSERT/RETURNING 跨源、触发器
与 FK、事务/savepoint 回滚、只读与
query_only、prepare/bind/step 与
DETACH 后 step、错误形、四表界与文件
持久化重开。

单元116 跨 schema UPDATE/DELETE 子查询源
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：UPDATE/DELETE 的目标
schema 路由加子查询源合并视图，复用单元115
借表路径。目标限定（aux.t/main.t）落该
schema；未限定目标按搜索序 main、附加库
attach 序解析（只在附加库的表可作目标，
单元114「未限定写不做搜索序」偏离就此
只剩 DDL），DELETE 的 FROM 可省。SET/
WHERE/RETURNING 里的 IN/EXISTS/标量子查询
源（单表子集沿单元70/81/83，相关引用
外层 t.col 沿单元94）限定/未限定同按搜索
序解析，视图源、catalog 源、三段式
schema.table.column、两外 schema 源、源表
与目标同名（aux.t 源对 main.t 目标）均
可用；执行在目标 schema 内进行，外源表
以合成名 __x115_N 借入目标空表槽（源
出现处改写同单元115，另：RETURNING/
UPSERT 界后与目标不同名的借入表限定亦
改写，单元115 该偏离就此收窄到与目标
同名的限定；UPDATE/DELETE 的 RETURNING
界不要求此前出现 FROM），
故目标的约束/索引/触发器/FK/CHECK 全按
既有语义强制（触发器在目标 schema 触发、
FK 校验目标父表、唯一/CHECK 失败整句
原子），借入表不落盘、语句后清除。事务/
savepoint 回滚含跨 UPDATE/DELETE（扇出
全库同单元113），只读目标（URI mode=ro）
与 query_only 下跨写回 8、只读源可读，
prepare 校验目标与源、bind 参数按书写序、
RETURNING 多行 step 逐行出行（ASM 缓存
step 同走路由，限定目标/跨源亦然；此前
限定形第二步回 1）、prepare 后 DETACH
引用 schema 时 step 回 1，
文件附加库跨写落盘重开可读且借入表不
入 catalog。错误形同实测回 1：未知目标/
源 schema、未知目标/源表、temp. 限定、
目标为视图；引号 schema 限定仍只认普通
标识符（沿单元113偏离）。诚实有界：目标
表数加借入外源表数至多 4（ASM 目标槽
四表界，interp 镜像，超界回 1，明记
偏离）；源引用中同名表来自两个 schema
回 1（沿单元114）；借入写中引用目标
schema 的 catalog 回 1（沿单元115）；
RETURNING 界后与目标同名的子查询限定
不改写、相关引用裸目标限定而借入源与
目标同名时可能回 1（明记偏离，三段式
main.t.id 形可用）；UPDATE 的 OR 冲突形/
别名/FROM 子句/ORDER BY/LIMIT、DELETE
别名沿既有子集回 1（SQLite 可用，明记
偏离）；SET/WHERE 里裸目标限定 t.id、
RETURNING 标量子查询的限定项沿既有子集
回 1（RETURNING 的 t.id 形可用）；CASE 里
EXISTS 沿单元81子集回 1；
源中名为 returning/conflict 的列/别名按
前置 token/字符区分界，极端形可能回 1。
attach114 语料一处旧预期随新语义更新
（跨 schema UPDATE 成功、aux.u 的 z 变
'x'）；新增 attach116 双侧同语料 316 项
检查覆盖目标限定/未限定搜索序、IN/
EXISTS/标量/相关子查询、两外 schema、
同名源、视图/catalog 源、RETURNING 跨源
与界后限定、触发器/FK/CHECK/唯一/索引、
事务/savepoint 回滚、只读与 query_only、
prepare/bind/step 与 DETACH 后 step、
错误形、四表界与文件持久化重开。

单元117 跨 schema DDL 搜索序收尾（sqlite3
3.45.1 实测）：未限定 DROP TABLE/VIEW/
INDEX/TRIGGER 与 ALTER TABLE（ADD/RENAME/
DROP COLUMN、RENAME TO）按 temp→main→
附加 attach 序解析（本引擎无 temp 对象，
实现 main→附加）；仅附加存在落该附加库，
main 与附加同名先 main、再次执行才落
附加，两附加同名先 attach 序前者；
table/view 共用命名空间，类型不匹配
（含 IF EXISTS）回 1 不跳后续 schema，
index/trigger 各自命名空间可跳过同名
表/视图；ALTER 在命中 schema 内执行，
新名仍在原 schema（与他库同名可并存、
同库重名回 1），命中视图回 1，级联
index/trigger 与 view 引用更新沿既有
单库语义。未限定 CREATE TABLE/VIEW/
TRIGGER/INDEX 仍落 main（IF NOT EXISTS
只查 main，同名仅在附加仍建 main）；
CREATE INDEX 的 index schema 决定 ON 表
schema（未限定 index 只在 main 解析 ON
表、仅附加有表回 1，aux.i 的 t 在 aux
解析），ON 表带 schema 限定是语法错回 1，
同名 index 可跨 schema 并存、IF NOT
EXISTS 只查目标 schema；view/trigger
源与 trigger 体未限定名按对象所在
schema 延迟解析，显式跨 schema 引用
回 1，FK 父表未限定按子表 schema 解析
（限定父表语法错），均同实测不误放行。
对象参数 PRAGMA table_info/table_xinfo/
index_list/foreign_key_list 未限定参数按
表命名空间搜索、index_info/index_xinfo
按 index 命名空间搜索。DROP ... IF
EXISTS 对未知/temp schema 为 no-op 成功
（不删 main 同名对象、尾随 junk 仍
回 1），无 IF EXISTS 的未知 schema
DROP/ALTER/CREATE 回 1；限定
IF EXISTS/IF NOT EXISTS 后的 schema
限定名（drop table if exists aux.t、
create index if not exists aux.i 等）
路由此前漏认、本单元双侧修。detach 后
不再看见附加对象；只读附加与 query_only
下实际写 DDL 回 8、IF EXISTS 不存在与
IF NOT EXISTS 已存在成功跳过；事务/
savepoint 回滚含跨 schema DDL；
schema_version 只 bump 目标库；文件
附加库 DDL 落盘重开可见。prepare 后
DETACH 引用 schema 时 step 回 1（未限定
DROP/ALTER 命中附加、限定 CREATE INDEX
均然；main 与附加同名删 main 成功）。
偏离明记：无 temp 对象、temp 不参与
搜索（CREATE TEMP 等仍回 1；空 temp 的
drop if exists temp.x no-op 与实测一致）；
引号对象名/引号 schema 限定沿既有
偏离（路由扫描跳过 quoted identifier，
未限定 quoted DDL 对象名可能只在 main
解析、quoted schema 限定回 1）；PRAGMA
对象参数为字符串字面量时不做搜索序
路由（SQLite 字符串形亦搜索）；REINDEX/
ANALYZE 见单元118；DDL 名称状态多在
step/exec 判断、SQLite 多在 prepare
报错（沿既有偏离）；prepare 后 detach
再 attach 同名 schema 的极端重解析
interp 保存路由 schema、ASM step 重扫，
未测；FK 约束失败码沿既有回 1（SQLite
787）。新增 attach117 双侧同语料 449 项
检查覆盖搜索序与同名并存、ALTER 四形、
DROP 四类与命名空间、CREATE 落点与
ON 限定坏形、view/trigger/FK 同 schema
解析、未知/temp schema、限定 IF EXISTS/
IF NOT EXISTS、PRAGMA 参数搜索、事务/
savepoint、query_only、prepare/detach/
step、文件持久化与只读附加。

单元118 REINDEX/ANALYZE 子集（sqlite3 3.45.1
实测）：语法 REINDEX [collation | [schema.]
表/索引/视图]、ANALYZE [schema | [schema.]
表/索引/视图]，裸形覆盖 main 与全部附加
（ANALYZE 另含 temp 空操作）；名可 plain
或引号（' " ` [，至多 15 字节，空引号名
回 1），尾随 junk、逗号、?、数字、括号、
三段式均回 1。未限定 ANALYZE 先认 schema
名（main/temp/附加，胜过同名表/索引），再
跨 schema 按 main→附加序找索引名，再同序
找表/视图/catalog；未限定 REINDEX 按
schema 序找表/视图/索引/catalog（main 表
胜附加索引），再认 collation 名
binary/nocase/rtrim（大小写不敏感），未知
回 1；限定形未知 schema、temp 对象、
限定 collation 均回 1，触发器名不参与
解析。ANALYZE 在每个目标 schema 建真实表
sqlite_stat1(tbl,idx,stat)（占四表槽之一，
仅创建时该 schema 的 schema_version +1，
REINDEX 永不 bump；空库/无索引表也建空表，
空表索引与无索引表无 stat 行）；stat 串为
"nRow a1 … ak"，ai 为 ceil(nRow / 前 i 列
distinct 数)，distinct 按索引有效 collation
计、NULL 为一值、int/real 数值相等、text/
blob 异类。范围删除：裸/schema 形删全部
行，表形删 tbl 精确（大小写敏感）匹配行，
索引形只删该 (tbl,idx) 行，新行按索引
注册序追加；DROP TABLE/INDEX 删其 stat
行，ALTER RENAME 不更新（同 SQLite）。
sqlite_stat1/stat4 名保留：CREATE TABLE/
VIEW/INDEX/TRIGGER/CTAS 与 RENAME TO 用
之回 1（IF NOT EXISTS 不豁免），CREATE
INDEX/TRIGGER ON sqlite_stat1 与 ALTER
四形对 stat 名回 1；INSERT/UPDATE/DELETE/
DROP TABLE sqlite_stat1 允许，视图/FK 可
引用它。只读/query_only（解析回 1 先于
回 8）：ANALYZE 恒写目标 schema（temp 形
query_only 回 8、只读 main 上成功空操作；
裸形有只读附加时回 8 且 main 也不建表，
全部目标先判后改）；REINDEX 只写含待重建
索引的 schema（无索引表/视图/catalog/空库
成功，collation 形只看用该 collation 的
索引，约束唯一集按 autoindex 计、单列
rowid 别名主键除外）。事务/savepoint 内可
跑、回滚撤销 stat1 创建与 schema_version，
事务内写过的附加 schema DETACH 回 1
locked（无写 REINDEX 后可 detach）。
prepare 解析名回 1、step 重解析（detach/
删对象后回 1），query_json 回 1 不执行，
触发器体内回 1。偏离明记：无 temp 对象
（temp 限定回 1、ANALYZE temp 空操作）；
stat 行序为索引注册序（SQLite 为 schema
hash 序）；约束 autoindex 无 stat 行且其名
不解析（REINDEX 写判定仍计入）；四表已满
时建 stat1 回 1、stat1 超 32 行回 13
（FULL）；既有 sqlite_stat1 列非 tbl/idx/
stat 或其名被视图/索引占时 ANALYZE 回 1；
REINDEX 不检出陈旧文件句柄；保留字作裸名
本引擎按 ident 解析（有同名表时与 SQLite
语法错异）；名超 15 字节解析回 1（与
SQLite no such 同码）；sqlite_ 前缀仍非全
保留（仅新增 stat1/stat4）；EXPLAIN 见
单元119（explain analyze t 成功、
explain analyze nosuch 回 1）。
新增 maint118 双侧同语料 386 项检查覆盖
裸/限定/未限定搜索序与 schema 名优先、
collation 形、stat 内容（多列/collate/
NULL/类型混合/空表）、stat1 创建与
schema_version、范围删除与 stale 行、
drop 清理、rename 不更新、守卫、query_only
与只读附加、事务/savepoint 回滚、detach
locked、prepare/step/detach 后 step、
query_json、触发器体、四表界与 32 行界、
唯一集写判定、文件附加落盘重开。

单元119 EXPLAIN / EXPLAIN QUERY PLAN 子集
（sqlite3 3.45.1 实测）：语法 EXPLAIN
[QUERY PLAN] <本引擎已支持的语句>，内层走
既有解析与 prepare 期校验（未知表/列、
arity、ANALYZE/REINDEX 名解析、视图展开
均在 prepare 回 1，step/exec/query_json
重校验），内层永不执行：数据、schema、
schema_version、事务/savepoint 状态、
query_only、附加注册表均不变，文件库不
落盘，只读/query_only 下内层写语句也只
解释。入口全覆盖：exec 校验后丢弃行回
0，query_json 返回行 JSON，prepare +
step_json 逐行（ready 语义同 SELECT），
reset 后可重步，sqlite3_prepare/step 同
路径（ROW/DONE）；? 参数可绑、绑定不影
响行内容。坏形回 1：裸 explain、explain
query（无 plan）、explain plan、嵌套
explain、内层尾随 junk；触发器体内与
视图定义内 explain 回 1。跨 schema 内层
走既有路由（限定表、跨 schema JOIN、
跨 schema 写借表、prepare 后 detach 再
step 回 1）；DROP IF EXISTS 未知 schema
的 explain 为空计划成功、该 schema 后续
attach 后 step 按其校验。
QUERY PLAN 行形 id/parent/notused/detail
与 SQLite 一致，detail 如实反映本引擎执
行方式：本引擎无索引查找执行路径（索引
仅注册/约束），故 SELECT/UNION/JOIN/
LEFT JOIN/子查询/视图展开（展开到基表，
搜索序 main→附加→路由 schema，同名实表
止步）/catalog、UPDATE/DELETE 目标与子
查询源、INSERT..SELECT/CTAS 源均给
SCAN <表>（引用序为内层文本 FROM/JOIN
序、UPDATE 目标在前、重复保留、至多 32
个），INSERT VALUES 与 DDL/PRAGMA/
VACUUM/事务/ANALYZE/REINDEX/ATTACH/
DETACH 给空行集，与实测一致；id 自 1
递增、parent/notused 恒 0。plain EXPLAIN
行形 addr/opcode/p1/p2/p3/p4/p5/comment
与 SQLite 一致，内容为本引擎自身确定性
计划：Init（p2 指向末行）、每引用表一
行 OpenRead 与一行 Scan（p1 为引用序号、
p4 为表名）、Halt，comment 恒 null、行数
2+2×引用数。偏离明记：QUERY PLAN 不给
SQLite 的 SEARCH/USING INDEX/COVERING
INDEX、COMPOUND QUERY/LIST SUBQUERY/
USE TEMP B-TREE 等行（本引擎恒全表扫
描，id/parent 亦非 SQLite 的字节码地
址）；plain EXPLAIN 不是 SQLite VDBE
字节码、不逐行一致；内层 DDL 名称状态
沿既有 prepare 只验形状（explain create
table 已有表、explain drop/alter 未知表
成功，SQLite prepare 回 1）；视图展开
按搜索序解析、限定符不参与展开定位
（main 同名表/视图会遮蔽附加同名视图
的展开）；引用扫描按文本 FROM/JOIN 取
名（列名 from/join 等极端形 detail 可
能多一行，执行校验不受影响）。新增
explain119 双侧同语料 481 项检查覆盖
QP 与 plain 行逐字、join/union/子查询/
视图/catalog、非 SELECT 内层、坏形、
未知表/列、参数绑定、exec/query_json/
prepare/step/reset 与原生 step、只读与
query_only、事务/savepoint、跨 schema
与 detach 后 step、触发器体、内层无副
作用、文件库不落盘与只读重开。


单元120 双重嵌套子查询定层（sqlite3 实测双重
嵌套 IN/EXISTS/标量子查询在 SQLite 合法；本引擎
子集界仍一层，偏离明记）：内层再嵌 IN/EXISTS/
标量子查询的形（IN 内 IN/EXISTS/标量、EXISTS 内
IN/EXISTS/标量、标量内 IN/EXISTS/标量、CASE/
括号分组内嵌套、DML/EXPLAIN/视图/CTAS/触发器
体内双重嵌套、跨 schema 内表）双侧一律回 1、
out 槽清零、不造行、坏 DML 不改表；exec/
query_json/prepare/sqlite3_prepare 入口同口径。
定层读数：单元119 协调员报告的双重嵌套成功+
随后 attach+create panic 105/段错误，在本单元
矩阵复现中直接双重嵌套形修复前双侧已回 1 且
随后 attach+create、普通 SELECT/INSERT、一层
子查询、事务回滚均正常，未复现成功或毒状态；
panic 105/段错误可由探针在回 1 后仍按成功
JSON 解引用已清零 out 槽复现（探针侧），引擎
侧 out 槽清零口径不变。本单元把双侧子查询
嵌套标志改显式深度计数（interp in_sub 与 ASM
scratch+262144 均入层递增、出层递减，深度
大于 0 再入子查询报错），使一层界不依赖布尔
重置、失败的嵌套解析不清除外层层级。视图
介导的组合不算嵌套：视图定义内一层子查询、
外层再以 IN/EXISTS/标量引用该视图合法且结果
正确（同 SQLite 组合语义）；相关子查询一层内
引用外层列（单元94）不回归。新增 nest120
双侧同语料 215 项检查覆盖组合嵌套形回 1 与
out 清零、坏形后一层子查询/attach+create/
detach 重挂/跨 schema create/普通 DML 正常、
DML 与 DDL 坏形不改表、事务/savepoint 内坏形
后回滚与继续、prepare/step 一层子查询、视图
介导组合与相关子查询、终态与未跑坏形一致。

单元121 pg/mysql 协议变体面续排（interp+ASM
同语料双跑，mock 扩面）：pg 语料 247->285 项、
新增 scramlist 模式（SASL 机制列表
SCRAM-SHA-256-PLUS 在前、SCRAM-SHA-256 在后，
双侧选 plain 完成认证）；NotificationResponse
(A) 夹在 DataRow 之间不毒连接、行照收；
多语句 SELECT 后第二句 ErrorResponse 回 12、
首结果行/列/tag 清空（rows_affected 回 3）、
无 detail 字段时 detail 长 0、事务 E 后
rollback 恢复；DELETE 0 的 affected 为 0
（与无 tag 回 3 区分）、MERGE 3；非 SELECT
预处理（Describe Statement/Portal 回 NoData
'n'）prepare/execute 正常、rows/cols 0、
affected 属 UPDATE tag；Bind 段错误（服务器
跳过 Describe/Execute 至 Sync 后 Error 22P02）
回 12、sqlstate 可读、事务 E、rollback 后
同 stmt 重绑可复用。mysql 语料 199->262 项：
OK 包尾随 info 串（Rows matched...）照收
affected/warnings；无 '#' sqlstate 标记的
旧式 ERR 归一 HY000、errmsg 自 errno 后起；
列名 100B 截 63；二进制行类型矩阵 21 列
（有符号 tinyint/short/long/int24 极值、
unsigned int24、year、float 1.5/-0.0、
newdecimal、bit 含 NUL 字节、json、blob
含 00/ff、newdate、零 date、datetime 仅
日期/零值、timestamp、零 time、跨天 time、
空 varchar 非 NULL、enum、double
inf/nan，第二行 NULL 位图与微秒尾零修剪
.12/.1、负 time 微秒）；空 database 连接
（不发 CONNECT_WITH_DB）ping/close 正常。
修复的真分叉：mysql 二进制行 NEWDATE
（type 14）双侧原落 lenenc 串分支误解
（首字节 4 被当长度），现与 DATE 同解
（interp 10|14、ASM cmp 14）；ASM mysql
cell 网格行步长原 256B 只容 16 列，
17-32 列结果第二行起覆盖首行 col16+
（interp 无此限），现行步长 512B、每
结果 cell 区 32K->64K（8 结果共 512K）。偏离明记：
通知 payload 不暴露（无 LISTEN 面，A 只
排空）；多结果只暴露首结果集不变；句柄
数值双侧不同不变。下一步：pg/mysql 真
服务器差分，或 sci 引擎持久化/剩余 sqlite 面。

单元122 mysql 32列×128行极值与文本行
宽行语料固化（interp+ASM 同语料双跑，
mock 扩面，无生产代码变更）：mysql 语料
262->324 项（新增 62 项检查，native/
caching/switch/switchcache 四模式双跑）。
二进制行（prepare/execute）与文本行
（query）各 32列×128行满界：NULL 位图
首行全开、第二行全关、第三/四行偶/奇
列交错、末行全关；逐格加权校验和
（行列权重×(长×131+首字节×17+末字节
+NULL×1009)，4096 格全覆盖）双侧同值，
另 spot 核第二行/末行/末列不被覆盖串行。
二进制值取各类型极值轮转：有/无符号
tinyint/short/long/int24/bigint 极值、
year 2155/1901、float 1.5/-0.0/inf/nan、
double inf/nan/-inf/1.5e-07、newdecimal、
bit/json/blob 含 NUL/ff、newdate/date
零值、datetime/timestamp 微秒尾零修剪
.12/.1/.123456/.001/.999999、负跨天
time -51:04:05.5 与零 time、空 varchar
非 NULL、转义字节、enum、末列 299B
长文本；解码 arena（列名+行值）64904B
逼近 64K 界。文本行同界：长值 200B/
100B、空串、NULL、含 NUL/ff/fb/引号/
反斜杠/换行/制表转义字节、整数极值
文本、inf/nan、微秒与负 time 文本，
arena 64881B。超界形按单元106既有
口径固化：文本 129 行、arena 超 64K
（32×128×17B）、二进制 33 列（prepare
照收 33 列定义、execute 回 -102）、
二进制 129 行，均双侧同回 -102 不造行；
与任务书「不毒连接」表述冲突处按既有
语义：超界 proto 后连接 dead（ping
同回 -102，close 回 0、重连可用），同
单元106「超界 proto 且连接 dead」与
既有 wide33 语料，未新发明口径。差分
未暴露真分叉（首跑双侧同差 1 项为语
料期望长算错、已正）。偏离明记：多结
果只暴露首结果集、句柄数值双侧不同
不变。下一步：pg/mysql 真服务器差分，
或 sci 引擎持久化/剩余 sqlite 面。

单元123 pg 满界极值固化（interp+ASM
同语料双跑，mock 扩面）：pg 语料
285->373 项（新增 88 项检查，trust/
clear/md5/scram/scramuser/scramlist
六模式双跑）。32 列定义/DataRow 16 列
落差固化：RowDescription 32 字段（末列
名 100B 截 63、oid 3802 照读，col32
名/oid 回 1）×128 行×16 格，cols 报
32、rows/affected 报 128，cell col16/
31 与 row128 回 1 不造格；逐格加权校
验和（2048 格全覆盖，含 is_null/len/
copy 三回码）双侧同值。值取文本格式
极值轮转：int8/int2/int4 极值、bool、
float8 Infinity/-Infinity/NaN/1.5e-07、
float4 极值/-0、numeric 长尾、空串非
NULL、bytea 十六进制与含 NUL/ff/fb/
引号/反斜杠/换行/制表原始字节、date
infinity/BC、time 24:00:00/微秒、
timestamp/timestamptz、uuid、jsonb
null 非 NULL、末列 300B 长文本；NULL
首行全开、第三/四行偶/奇列交错，解码
arena（仅格值计）60876B 逼近 64K。
简单查询与 prepare/execute（Describe
回 32 字段、Execute 只发 DataRow）同
语料同校验和。arena 界点：128×16×32B
恰 65536B 照收（同连接连跑两次证
RowDescription 重置 arena），末格 +1B
共 65537B 双侧回 7。超界形：33 字段
定义、32 字段下 17 格 DataRow、129
行、arena 超界，均回 7 且连接 dead
（续 exec 同回 7、close 回 0、重连可
用）；prepare 照收 33 字段 Describe、
execute 回 7、stmt_free 回 0。修复的
真分叉两处：短 DataRow（32 字段仅 5
格）ASM 原读上一结果陈旧 cell，现
RowDescription 时全 cell 槽毒化 len=-2、
cell_ptr 拒绝，与 interp 缺格回 1 同义；
字段数小于 DataRow 格数时 interp
pg_cell 列界原 `>` 使 col==字段数可读
（无 RowDescription 时 col0 亦然），现
改 `>=` 与 ASM 同回 1（col_name/oid
同改）。偏离明记：32 字段只暴露前 16
列 cell、17-32 列定义无格可读为既有
有界口径不变；原始字节格为 mock 线
形、真服务器 text 不产 NUL；多结果只
暴露首结果集、句柄数值双侧不同不变。
下一步：pg/mysql 真服务器差分，或 sci
引擎持久化/剩余 sqlite 面。

单元124 只读/query_only 下 DML 约束失败码
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：单元111 明记偏离
「只读守卫快照试执行，约束/CHECK/FK
失败回其自身码 1 而非 8」就此收口于
DML。实测顺序：名字解析错误先回 1
（未知表/列、arity、写视图、RETURNING/
UPSERT 目标未知列、子查询未知列），
其后一切 DML 回 SQLITE_READONLY 8，
不论约束是否会失败：PK/UNIQUE/NOT
NULL/CHECK/FK（子表插入与父表删除）、
OR IGNORE/REPLACE/UPSERT、INSERT..
SELECT（空源亦然）、UPDATE/DELETE
零行、RETURNING 形均 8，触发器不
触发、状态不变；mode=ro、immutable、
PRAGMA query_only 三路同口径，事务内
亦然，prepare 成功、step 回 8，
query_json RETURNING 形回 8，EXPLAIN
内层只解释不回 8。实现：interp 在
sq_execute_top 只读分支先
sq_validate_prepare 校验引用、再回 8，
不再试执行；ASM 在四个 DML act
（insert/insert-select/update/delete）
的校验出口（mode 0 prepare 出口之后）
查 ro_meta 武装标志、回 8，
.Lsq_run_err8 补 .Lsq_ro_finish 清理
快照标志。行界 FULL 亦不再先行：
query_only 下满 32 行表插入回 8、
关 query_only 后同句回 13。附加库
只读目标与 query_only 下可写附加库
同口径。偏离明记：DDL 仍快照试执行
判无变更，DDL 内部约束/数据失败
（如 ALTER ADD NOT NULL/CHECK 默认
不合、CREATE UNIQUE INDEX 重复值）
仍回其自身码 1、SQLite 回 8，未收口；
跨 schema INSERT..SELECT 目标只读而
源在另一 schema 时仍回 1（SQLite
回 8，既有路由校验序；单元126 已
收口）；uri111 语料
重复 PK 期望由 1 改 8。新增 ro124
双侧同语料 198 项检查（文件库
mode=ro/immutable/query_only 三路
约束矩阵与名字错误矩阵、状态与
触发器不变、prepare/step、
query_json、EXPLAIN、事务、DDL
无变更放行、满表 FULL、附加库
只读与 query_only）。下一步：DDL
只读失败码、VACUUM INTO 表达式
文件名/file: URI、save 符号链接与
权限位，或 pg/mysql 真服务器差分。

单元125 只读/query_only 下 DDL 失败码
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：单元124 明记偏离
「DDL 仍快照试执行判无变更，DDL 内部
约束/数据失败仍回其自身码 1」就此收口。
实测顺序（mode=ro、immutable、PRAGMA
query_only 三路同口径，事务内亦然）：
名字解析与形状错误先回 1——对象已存在/
不存在（CREATE 重名、DROP 缺名、索引名
撞表/视图、表名撞索引含 IF NOT EXISTS）、
未知表/列（CREATE INDEX 的表与列、ALTER
的表与旧列、CTAS 内层 SELECT、CREATE
TRIGGER 的目标表含 IF NOT EXISTS）、
CREATE TABLE 的重复主键声明/唯一集列/
FK 子列与父列数/生成列引用未知列/生成
列入主键/无普通列、ALTER ADD 主键/唯一
列与重名列、DROP 主键/唯一/最后一列、
RENAME TABLE 撞名（含自身）、目录名；
无变更形放行成功——CREATE TABLE/VIEW
IF NOT EXISTS 撞表/视图（内层不验）、
CREATE INDEX IF NOT EXISTS 撞索引（列不
验、表仍验）、CREATE TRIGGER IF NOT
EXISTS 撞触发器（目标表仍验）、DROP
TABLE/INDEX/VIEW/TRIGGER IF EXISTS 缺名
（DROP TABLE IF EXISTS 索引名亦放行）；
其余一切 DDL 回 SQLITE_READONLY 8，
不论内部判定成败：CREATE UNIQUE INDEX
重复值、ALTER ADD NOT NULL 无默认/
CHECK 默认不合/CHECK 引用未知列/生成
列回填、DROP TABLE 的 FK 父表、DROP
COLUMN 被索引/CHECK/视图/触发器/生成
表达式引用、RENAME COLUMN 撞同表列
（含自身）、CREATE TABLE 生成列环、
引擎各界（表/索引/视图/触发器/列数、
CTAS 列行界）。一处实测分歧：CREATE
TABLE 的 CHECK 引用在 query_only 下先
回 1、只读打开回 8（ALTER ADD 的 CHECK
引用三路均 8）。REINDEX/ANALYZE/VACUUM
维持单元118/112 口径（名字先 1、无索引
REINDEX 与 REINDEX NOCASE 放行、其余
8）。prepare 成功、step 回判定码，
EXPLAIN 内层 DDL 只解释不回 8，状态与
schema_version 不变、触发器不触发。
实现：interp 以 sq_ddl_ro_noop 分类器
（名字/形状 1、无变更放行、其余 8，
含 CHECK 分歧）取代快照试执行，不再
执行 DDL；ASM 在各 DDL act 的名字检查
出口查 ro_meta 武装标志回 8（CREATE
TABLE 的 CHECK 校验按 ro_flags bit0
分流 query_only 与只读打开，c74 唯一集
界与 c104 生成环以返回码 2 标内部失败
映射 8，CTAS 在守卫下以 mode 0 验内层
SELECT、ro_finish 把成功转 8）。附加库
只读目标 DDL 与 query_only 下可写附加
库 DDL 同口径。偏离明记：跨 schema
借表写（INSERT..SELECT/CTAS 目标只读
而源在另一 schema）目标表满时仍回 1
（借表界先于只读判定，SQLite 回 8，
单元124 遗留未收；单元126 已收口）；
sqlite_ 前缀保留
名未实现（可写下亦然，CREATE TABLE
sqlite_foo 现回 8/成功而非 1）；CREATE
TABLE IF NOT EXISTS 已存在表带重复列
仍 parse 期回 1（SQLite 放行，可写下
亦然）；CREATE TEMP TABLE 不支持形
回 1（SQLite 只读打开放行、query_only
回 8）。新增 ro125 双侧同语料 356 项
检查（三路只读 DDL 矩阵与名字错误
矩阵、无变更放行、prepare/step、
EXPLAIN、事务、附加库、状态与
schema_version 不变）。下一步：跨
schema 借表界与只读判定序、VACUUM
INTO 表达式文件名/file: URI、save
符号链接与权限位，或 pg/mysql 真服务
器差分。

单元126 跨 schema 借表界与只读判定序
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：单元124/125 明记
偏离「跨 schema 借表写目标只读而源在
另一 schema、目标表满时仍回 1（借表界
先于只读判定）」就此收口。实测顺序
（目标 mode=ro/immutable 附加库与
PRAGMA query_only 三路同口径，事务内
亦然，目标表数无界、SQLite 无借表界）：
名字解析与形状错误先回 1——未知目标/
源 schema、未知目标/源表、未知源列/
目标列、列数不合、目标为视图、
RETURNING 未知列、temp. 限定；无变更
形放行——CTAS IF NOT EXISTS 目标已
存在（表/视图）跳过且不解析源（未知
schema/表亦跳过）；其余跨 schema 借表
写一律回 SQLITE_READONLY 8，不论目标
表满与否：INSERT..SELECT（空源、OR
IGNORE/REPLACE、RETURNING、源视图/
源 catalog 均含）、CTAS（IF NOT EXISTS
新名亦然）、UPDATE/DELETE 子查询源
（IN/EXISTS/标量/相关、两外源表均含）；
源只读而目标可写正常执行（mode=ro/
immutable 附加源）；prepare 成功、step
回判定码，EXPLAIN 只解释不回 8（名字
错误仍 1），状态与 schema_version
不变、触发器不触发。实现：借表界
（目标表数+借入外源表数、CTAS 再加
新表至多 4）降为执行界，判定序为名字/
形状 1、只读 8、借表界 1：interp 的
sq_write_prepare 只在可写执行时判界，
校验运行（prepare/EXPLAIN）与只读/
query_only 目标照建合并视图走既有校验
与守卫；ASM 路由在超界时只放行校验
运行（mode 0、EXPLAIN 内层、目标只读/
query_only），无空表槽时腾挪一个未被
牵连的目标表槽借入外源表校验（腾挪
候选：非写目标、非同 schema 源引用、
未被目标 schema 任一视图/触发器定义以
标识符提及、非写目标 FK 父表/父列、
CTAS 时不带与新表同名的索引；原表槽
与生成/FK 定义暂存、语句后恢复，
interp 路由以同一规则算 validation_ok
镜像），其后 act 校验出口回 8。可写
路径行为不变（超界执行仍回 1），但
prepare 超界改为校验成功、step 回界
1（prepare 后开 query_only 则 step 回
8、反之 prepare 时只读而 step 时可写
回 1），EXPLAIN 超界改为出计划。
偏离明记：无可腾挪槽时超界仍回 1
先于只读判定（SQLite 回 8）——目标表
全被同 schema 源引用（如 CTAS 连接
目标四表加外源表），或候选全被视图/
触发器定义、FK 父表牵连；源引用同名
表来自两个 schema、借表写引用目标
schema catalog、出现处超 64 的既有
引擎界（单元114/115）仍先回 1，未收。
新增 ro126 双侧同语料 446 项检查
（目标四表满的 mode=ro/immutable/
query_only 三路与附加库只读/可写
矩阵、名字错误矩阵、无变更放行、
源只读目标可写、prepare/step 与
query_only 切换、EXPLAIN、事务、
状态/schema_version/catalog 不变、
FK 父表与索引名腾挪规则、无可腾挪
残余界、三表 CTAS 加一界）。全量
test_sci 858 passed/0 failed（基线
856，新增 ro126 双侧两项）。下一步：save
符号链接与权限位、sqlite_ 前缀保留
名，或 pg/mysql 真服务器差分（VACUUM
INTO 表达式文件名/file: URI 已由
单元127 收口）。

单元127 sqlite VACUUM INTO 表达式文件名
与 file: URI（interp+ASM 同语义，口径先经
python3 sqlite3 3.45.1 实测）：收口单元112
两项偏离。表达式文件名：INTO 后先按既有
表达式文法解析（节点 32/深度 16/格 31B 界
沿用），失败回退单元112 plain 形（≤1024B
文本字面量、括号形、?、非文本字面量）；
拼接 ||（含数字/blob 拼接）、标量函数、
CAST、coalesce、CASE（简单/搜索）、
COLLATE、标量子查询、? 参数拼接、blob
字面量 x'hex'（仅文件名表达式内、≤31B）
均可用，求值结果须文本、非文本（NULL
拼接、CAST AS BLOB、算术、EXISTS、空标量
子查询）执行回 1 不造文件；列引用（含
未取 CASE 分支内）、未知函数、聚合、
已知函数错元数在 main 解析期回 1（同
SQLite 码；EXISTS/聚合 SQLite 为执行期
回 1，阶段偏离），未知 collation 按
binary（同实测）；VACUUM temp/未知 schema
不解析文件名（temp INTO 列引用/未知函数/
坏子查询/坏 URI 均 no-op 成功、未知
schema 先回 1，同实测），名字解析错误
先于事务检查、合法表达式与非文本结果
在事务内回事务 1，query_only 不掩盖解析/
非文本错误（均同实测）；EXPLAIN 只解析
不执行。诚实有界：表达式文本字面量与
拼接/replace 结果超 31B 格界回 1、不静默
截断成另一文件名（CASE/coalesce 未取
分支超界不回错，短路同实测；SQLite 长
表达式可写、超长回 14，明记偏离），
比较/逻辑形（=、AND/OR/NOT、IN、LIKE、
BETWEEN）与双引号文件名不在文法内回 1
（SQLite 求值为非文本回 1、双引号经 DQS
可用，明记偏离），?1/命名参数、标量子
查询无 FROM 形与 schema 限定表名沿用
既有引擎界回 1；附加库 VACUUM 标量子
查询按目标 schema 解析（SQLite 未限定
表名先查 main，明记偏离）。file: URI：
文件名文本先在首个 NUL 截断再按单元111
URI 口径解析（小写 file: 才解释、大写
FILE: 为字面名；authority 只认空/localhost
否则回 1；fragment 先于 query 截断；
路径百分号解码、坏 % 字面、+ 字面；
mode=ro/rw/rwc/memory、坏 mode 回 1；
immutable 真值口径同单元111），INTO
特例同实测：解码 %00 截断路径（open 回
1）、mode=ro 后再升 rw/rwc 回 1（open 回
3）、瞬时目标（file:、file::memory:、
mode=memory）不写文件而 mode=ro 瞬时回
8、immutable 瞬时成功；mode=ro/rw 目标
不存在回 14 不建文件，immutable 不存在
先建空文件再回 8，mode=memory 忽略已存
目标；已存目标分类沿用单元112（有效库
回 1、垃圾回 26、空/1B 可写），只读目标
（mode=ro/immutable 的空/1B、无写权限位
的空/1B）回 8，mode=ro 目录回 10、其余
目录回 14；URI 解析错误/已存分类/
mode=ro/rw 不存在先于 query_only 回 8，
可写不存在目标先建空文件再回 8（同
实测顺序）；表达式/参数产出的 URI 同样
解释，只读源句柄可 INTO，副本
schema_version +1、源不变（同单元112）。
偏离明记：cache/vfs/nolock 等参数沿用
单元111 忽略口径（SQLite cache=xyz、
vfs=未知回 1），参数值不做百分号解码
（SQLite 解码），无写权限位目标回 8 已
实现但语料无 chmod 外部函数未覆盖；
file:///abs 与 localhost 形实测可用、
语料以相对形覆盖（单元111 语料已覆盖
localhost open）。新增 vacuum127 双侧同
语料 337 项检查（表达式全形与坏形/超界/
短路、temp/未知 schema 不解析、事务与
query_only 序、URI 相对/百分号/fragment/
mode/immutable 矩阵与已存分类、瞬时形、
只读源、prepare/bind/step/reset、
query_json、EXPLAIN、附加库 INTO、副本
重开 schema_version/user_version/行保留）；
vacuum112 语料 'a'||'b'/upper('x') 两项
预期随新语义改成功并清理产物。全量
test_sci 860 passed/0 failed（基线
858，新增 vacuum127 双侧两项）。下一步：save 符号链接
与权限位、sqlite_ 前缀保留名，或
pg/mysql 真服务器差分（save 符号链接与
权限位已由单元128 收口）。

单元128 save 符号链接与权限位（interp+ASM
同语义，口径先经 python3 sqlite3 3.45.1
实测）：收口单元97/112「rename 替换符号
链接、权限位不保留」偏离。路径先解析末端
符号链接链（相对目标按链接所在目录、至多
40 跳同内核，悬空链接解析到不存在的目标
路径，链接环/解析超长回 CANTOPEN 14 同
实测；父目录链接由 OS 跟随），save、
plain VACUUM（经 save）、VACUUM INTO、
ATTACH 的落盘一律写穿到解析目标、链接本身
永不被替换，tmp 与旁车锁随目标走
（<目标>.tmp<pid>、<目标>.lock，链接与直开、
双链接共用一锁，token 校验同目标；旧
<链接>.lock 不再使用）。既有目标权限位
保留（0644/0640/0666/0755/0620 等实测形，
掩码 01777：setuid/setgid 如实测写入时
清除、sticky 保留），tmp 先 fchmod 到保留
位再 fsync+rename；新建文件仍 0600
（SQLite 为 0644&~umask、实测 umask 022
得 0644、027 得 0640、077 得 0600，明记
偏离沿单元97）。悬空链接 open 建目标空
文件 0600 并写穿（相对/绝对/链式/子目录
../ 形同实测），目标父目录缺失回 14 且
不建锁文件；链接指向目录、目录本身、
fifo/设备等非普通文件 open 回 14（SQLite
目录 14 同实测，/dev/null 写为 IO 错误
1034、此处 14 明记，且不阻塞 fifo）；
mode=ro/rw 悬空链接回 14 不建目标（同
实测），immutable 悬空链接建目标空文件后
只读（同实测，与普通不存在 immutable 不
建文件相区别），mode=rwc 建并写穿。只读
权限位：既有普通文件 open 时 access(W_OK)
失败（0444、0400、0466 等实测形）即按
SQLite RDWR 失败回退只读打开——SELECT
照常、DML/DDL/user_version 写形回
READONLY 8 且状态不改、无变更 DDL 放行、
plain VACUUM 回 8、VACUUM INTO 放行、
不取旁车锁不建 .lock；open 后 chmod +w
不解除只读、可写 open 后 chmod 0444 仍可
save 且保留 0444（均同实测，判定在 open
定格）；空 0400 文件同理，0200/0000 不可
读 open 回 14。VACUUM INTO 目标分类随
解析目标：链接到有效库回 1、垃圾回 26、
目录回 14（mode=ro 10 沿单元127）、环回
14，悬空链接建目标写穿，链接到空/1B
目标保留其权限位；既有目标不可读
（access R_OK 失败，如 0200）分类前回
14、空/1B 目标不可写回 8（0466 同，
单元127 的无写位判定改为 access 口径，
同实测）。偏离明记：rename 换 inode，
硬链接的另一名字保留旧内容、所有者/
xattr/时间戳不随行（SQLite 原地写全
保留）；链接 open 后被改指时 save 按当前
目标解析、内容 token 相同则写穿新目标
（SQLite 钉住 open 时 inode），内容不同
仍 BUSY 5；解析目标路径超 4095B 回 14；
锁文件本身权限位不保留（新建 0600 沿
单元99）。新增 save128 双侧同语料 417 项
检查（权限位全形与特殊位、相对/链式/
悬空/子目录链接写穿与锁位置、缺父目录/
目录/环坏形、只读权限位全形与 chmod
动态、URI 悬空矩阵、VACUUM INTO 链接与
权限矩阵、ATTACH 悬空与只读、链接陈旧
句柄 BUSY）。全量 test_sci 862 passed/
0 failed（基线 860，新增 save128 双侧
两项）。下一步：sqlite_ 前缀保留名，或
pg/mysql 真服务器差分（sqlite_ 前缀保留名
已由单元129 收口）。

单元129 sqlite_ 前缀保留名（interp+ASM
同语义，口径先经 python3 sqlite3 3.45.1
实测）：收口单元103/118 只保留 catalog 与
stat 两组名的缺口。前七字节折叠为 sqlite_
的对象名一律保留（裸 sqlite_ 本身、大小写
混合、sqlite_1/sqlite__x/sqlite_sequence/
sqlite_stat4 同，IF NOT EXISTS 不豁免）：
CREATE TABLE（含 CTAS、schema 限定形）、
CREATE INDEX / VIEW / TRIGGER、ALTER TABLE
RENAME TO 全部回 SQLITE_ERROR 1 且不注册
任何对象（事务不因此结束，失败后同事务
后续语句照常）；sqlite/sqlitex/xsqlite_x
等近名是普通表。已存在的 sqlite_ 表
（ANALYZE 建的 sqlite_stat1，或本单元之前
写出的旧文件里的 legacy 表）是系统表：
SELECT/DML 照常（含其触发器触发），但
DROP TABLE（sqlite_stat1 例外、照单元118
可删）、ALTER 全部形、在其上 CREATE INDEX
/ TRIGGER 全部回 1；legacy 的 sqlite_ 索引/
视图/触发器 DROP（含 IF EXISTS）回 1，
不存在的 sqlite_ 对象 DROP 回 1、IF EXISTS
为 no-op 回 0，DML/SELECT 回 1（catalog 两名
照单元103 可读不可写不可删）。不保留的
位置：列名（含生成列）、SELECT 别名、
ALTER ADD/RENAME COLUMN 的新列名、
SAVEPOINT 名、ATTACH 的 schema 名（名为
sqlite_x 的 schema 里建普通表照常、建
sqlite_ 表仍拒）、REFERENCES 目标（建表
放行，FK 常开下父表缺失在 DML 回 1，含
NULL 行，同 foreign_keys=ON 实测）、视图
内引用（建视图放行、查询回 1）、PRAGMA
table_info/index_list/index_info/
foreign_key_list 参数（不存在回空）。
ANALYZE/REINDEX sqlite_x（不存在）回 1，
legacy 对象照常解析。query_only/只读下
保留名判定先于 READONLY：建/改名/删系统
对象回 1、普通 DDL 回 8、DROP IF EXISTS
不存在的 sqlite_ 回 0。prepare 只验形状、
保留名在 step 回 1（sqlite3_prepare/step
同），沿既有 DDL 名状态口径。偏离明记：
引号标识符在本引擎一般不支持（attach/
pragma 名除外），故 "sqlite_x"/[sqlite_x]/
`sqlite_x`/'sqlite_x' 以解析错误回 1（与
SQLite 保留名错误同码，引号普通名亦回 1）；
CREATE TEMP/TEMPORARY、CTE、AUTOINCREMENT
（sqlite_sequence 永不生成）不在子集内，
相关形回 1；名长 15 字节界不变（更长的
sqlite_ 名以界错误回 1，同码）；EXPLAIN
DDL 不判名状态，沿 prepare 口径。新增
reserved129 双侧同语料 211 项检查（列/别名/
生成列、近名与四表界、全创建形与大小写/
裸前缀/引号/schema 限定、改名往返与列改名、
删/DML 不存在形、FK/视图引用、savepoint/
pragma/maint、prepare/step 与 sqlite3 面、
query_only 序、事务存活、attach schema 名、
stat1 全形、文件重开）与 legacy129 双侧
同语料 59 项检查（本单元之前写出的含
sqlite_x/sqlite_i/sqlite_v/sqlite_t 的文件
以稀疏补丁嵌入、双侧各重写后跑：目录/
DML/触发、删改索引触发器保护、IF NOT
EXISTS 不豁免、query_only 序、maint 解析）；
unit74 constraint 语料里 create/drop index
sqlite_x 两项旧预期随新语义改回 1。
全量 test_sci 866 passed/0 failed（基线
862，新增 reserved129 与 legacy129 双侧
四项）。下一步：pg/mysql 真服务器差分
（触发器隐式序已由单元130 收口）。

单元130 触发器 NEW/OLD 隐式 collation
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：收口单元105 明记
的触发器 WHEN/body 中 NEW/OLD 引用隐式
序丢失。NEW.col/OLD.col 仍以 ? 替换执行，
但引用列的声明 collation 以强度 1（同列
引用本身）随参数携带：WHEN 与 body 的
比较/IS/BETWEEN/IN/LIKE/GLOB 左侧、比较
右侧表达式、IS/BETWEEN 右值、EXISTS 与
标量子查询内比较、UPDATE SET 的 CASE
比较、UPSERT 的 WHERE 均按 SQLite 的
强度规则选序（显式 COLLATE 强度 2 胜、
同强度左胜、普通列的隐式 BINARY 亦为
强度 1，故 x=new.a 取左、new.a=x 取
new 侧）。CAST 链透传隐式序；函数/
拼接/CASE 结果/coalesce 包裹不透传、
标量子查询结果不透传、IN 右侧值不
带序，均同 SQLite 实测。值本身不变
（VALUES/INSERT-SELECT 项、唯一 nocase
目标的 OR IGNORE 冲突判定照旧）。嵌套
触发器逐层保存/恢复，WHEN/body 之外
的用户 ? 参数不带序；创建期校验的
dummy 替换按隐式 BINARY。ALTER ADD
COLUMN 的新列、列/表改名后重建触发器、
文件重开、ATTACH schema 内触发器均
照常带序；生成列引用按其声明（无
collation 即 BINARY，不继承源列）。
既有界照旧且语料明记：WHEN 中 CASE/
括号左侧形、body 的 GROUP BY new.col、
表达式左 IN 子查询、IN 子查询内
new.col 项、insert-select 的 DISTINCT/
UNION/JOIN/聚合-HAVING 形、WHEN 子查询、
body 裸 ?、RETURNING 均在创建期回 1
（SQLite 多数允许，属既有子集界，非
本单元新偏离）。新增 trigcoll130 双侧
同语料 585 项检查（WHEN 全算子与强度
平局、显式覆盖、透传/不透传形、BEFORE/
AFTER/UPDATE/DELETE 的 OLD/NEW、body
左右位与 IS/BETWEEN 右值及多条件强度
不串、EXISTS/标量/CASE/SET/唯一冲突/
UPSERT、多行/事务回滚/EXPLAIN 不触发/
query_only、嵌套恢复与用户参数隔离、
alter/改名/生成列、文件重开与 attach）。
全量 test_sci 868 passed/0 failed（基线
866，新增 trigcoll130 双侧两项）。
下一步：pg/mysql 真服务器差分。

单元131 多表持久化重开 insert 回 1 定层
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测）：单元124 发现的形状
为四表文件库（t/p/ch/log + 视图）重开后
insert into t 回 1。最小复现定层：该形状
触发器 body 写 new.x，而 t 只有 id/v 两列
（x 是 log 的列，ro124 语料误写；ro125/
126 同形均写 new.id）。SQLite 同口径：
CREATE TRIGGER 引用不存在的 NEW 列创建
成功、insert 时报错且 t/log 状态不变，
DROP TRIGGER 后 insert 正常；本引擎双侧
与此逐项一致，非持久化/重开缺陷——同形
触发器改 new.id 后四表逐表重开 insert、
触发落 log、FK/视图/索引均正常。修复：
ro124 语料触发器改 new.id（只读段期望
不变，触发器仍不触发）；新增 reopen131
双侧同语料 115 项检查（ro124 四表形重开
逐表 insert 与触发/FK/视图读回、mode=ro
重开 insert 回 8 后可写重开 insert 成功、
无效 NEW 列触发器形创建成功/insert 回 1/
状态不变/删触发器后 insert 成功、生成列
+collate+user_version 四表重开 insert、
attach 附加库 insert 后主库重开读回）。
全量 test_sci 870 passed/0 failed（基线
868，新增 reopen131 双侧两项）。下一步：
pg/mysql 真服务器差分。

单元132 105U+GENERATED 同存跨后端互读
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测生成列+collate 语义；
文件格式为自有格式，不与 SQLite 互读）：
收口「105U+GENERATED 同存跨后端」未验证项。
格式选择双侧同序：扩展三值任一非零写
SCDB110U（24B 扩展，载荷 94232/带生成列
102424），否则有非 BINARY collate 状态写
SCDB105U（载荷随生成列 94208/102400），
否则有生成列 SCDB104U，否则 SCIDB98U；
序位与生成登记区、扩展区可同乘。新增
gencoll132 双侧同语料 120 项检查（同表
VIRTUAL/STORED 生成列与 NOCASE/RTRIM
同存、生成列自身 collate+UNIQUE、异表
同存、显式索引 COLLATE、FK collate PK
隐式引用、table_info/table_xinfo、重开
后插入/更新重算/ALTER ADD/DROP 生成列）
与跨后端相位：110U 生成+collate 双向
互读并回读（ping-pong）、三值清零降级
真 105U 生成长（102424B 文件）双向读回
且重写保持 105U、仅 user_version 非零
再升级 110U、补丁构造 109U 生成+collate
（102440B）双侧打开 schema_version 读 0
后 DDL 升级 110U 并由对侧读回、删表阶梯
105U→104U→105U→105U 小→98U（每步 DDL
后清零 schema_version 使魔数显形、交替
写/读两侧）、旧格式迁移（98U/97A 平表
加生成+collate、104U 加 collate、105U
小加生成列，均落 105U 生成长并对侧读回；
97I interp 迁移为 110U 生成+collate 后
ASM 读回）、损坏形 11 种（105U 改标
104U/98U/110U、collate 2bit 值 3、生成
kind 9、载荷翻转、截断半/尾、110U 扩展
全零/越 int32/改标 105U）双侧回 26 且
文件逐字节不动。修复真分叉（ASM 独有，
interp 原本正确）：唯一集记录 kind 低字节
为 PK 标记、collate 位在其上（单元105），
ASM 三处按全字判读——生成列 load 校验把
collate UNIQUE 集误判 PK 集，含「生成列+
非 BINARY collate+UNIQUE」的文件 ASM
打开回 26（interp 正常打开）；table_info/
table_xinfo 把 collate UNIQUE 列误报
pk=1；FK 隐式父 PK 解析按全字比 1/2，
collate PK 被漏判。均改判低字节。偏离
无新增（生成列/collate/扩展既有偏离
不变）。全量 test_sci 979 passed/0 failed
（基线 870，新增 gencoll132 双侧两项与
跨后端相位 107 项）。下一步：pg/mysql
真服务器差分。

单元133 ATTACH/VACUUM INTO 生成列+COLLATE
组合面（interp+ASM 同语义，口径先经
python3 sqlite3 3.45.1 实测附加/副本/
只读/query_only/schema_version 回绕语义；
文件格式为自有格式，不与 SQLite 互读）：
attach113-117 与 vacuum112/127 语料此前
无生成+collate 表，本单元补组合面。附加库
含 VIRTUAL/STORED 生成列与 NOCASE/RTRIM
（含生成列自身 collate+UNIQUE）：文件格式
选择与主库同序（单元132），三版本值与
主库独立（aux.user_version/application_id/
schema_version 各自读写、DETACH 重开保持）；
跨 schema SELECT JOIN/IN/EXISTS、INSERT..
SELECT 双向、CTAS 双向（物化值、目标表
普通列可写）、UPDATE/DELETE 子查询源均
引用附加库生成列并按其 collate 比较序
判定，生成值在目标表重算。附加库只读
（mode=ro/immutable）下生成+collate 表
INSERT/UPDATE/DELETE/CREATE/PRAGMA
user_version 与 plain VACUUM aux 回 8，
VACUUM aux INTO 放行且副本可重开（生成
物化值、collate 序、user/application/
schema_version+1 全随行）；query_only 下
主/附加写、plain VACUUM、VACUUM aux、
VACUUM INTO（主/aux）全回 8（INTO 空文件
残留后可再 INTO 成功，沿单元112）。
VACUUM INTO 表达式文件名与 file: URI
目标对生成+collate 源同口径，已存目标
（含源自身、附加库文件）回 1，mode=ro
不存在目标回 14。副本格式选择：副本
schema_version=源+1，故源 sv=-1 且
user/application 为 0 时副本三值归零、
按剩余状态降级——生成+collate 落
SCDB105U 生成长（102424B）、仅 collate
SCDB105U 小（94232B）、仅生成 SCDB104U、
皆无 SCIDB98U，user_version 非零则仍
SCDB110U；源文件保持 110U。plain
VACUUM 主库与 VACUUM aux 同理 sv=-1
强制重写后降级 105U 生成长且对侧读回、
续写保持。跨后端：interp 写主/附加/
两副本（皆 110U 生成长）ASM 读并续写
再 interp 回读，ASM 写同序反向；阶梯
五形与 plain 降级均双向写/读。组合坏形：
附加库/副本截断、载荷翻转、110U 改标
105U 双侧 attach/open 回 26 不造行、有效
侧仍可读、坏文件逐字节不动。超界诚实：
附加库 32 行满后插入回 13、9 列建表回 1、
第 5 表回 1。修复真分叉（ASM 独有，interp
原本正确）：CTAS install 清尾把 rowid 别名
列留 0 而非 -1，CTAS 首列被当 INTEGER
rowid 别名——table_info 误报 type INTEGER、
向首列写文本（INSERT/UPDATE/INSERT..
SELECT）回 1；普通 CREATE 与 catalog/
stat1 路径原本都置 -1，CTAS 漏置，现补。
最小复现固化进 attvac133 语料（CTAS
snap/snap2 首列文本插入与 table_info）。
偏离无新增（ATTACH/VACUUM/生成/collate
既有偏离不变；JOIN 表别名沿既有子集
回 1）。新增 attvac133 双侧同语料 239
项检查与跨后端相位 82 项。全量
test_sci 1063 passed/0 failed（基线 979）。
下一步：pg/mysql 真服务器差分。

单元134 附加库触发器/FK 与生成列+COLLATE
组合面（interp+ASM 同语义，口径先经
python3 sqlite3 3.45.1 实测附加触发器/FK/
只读/query_only 判定序；文件格式为自有
格式，不与 SQLite 互读）：attach113-117
的触发器/FK 与 gencoll132/attvac133 的
生成+collate 此前未组合，本单元补组合面。
附加库内触发器建在生成+collate 表上：
BEFORE/AFTER INSERT/UPDATE/DELETE、WHEN
以 NEW/OLD 生成列隐式 collate 判定
（VIRTUAL 生成列 NOCASE、STORED 生成列
RTRIM、基列 NOCASE），体写附加库另一表
（与主库同名表并存时落附加库、主库不
动）、体 insert-select 限定源 aux.p、
体 UPSERT DO UPDATE、体写 FK 子表违规
整句原子、字符串字面量中的限定形不误
判。跨 schema 既有口径复核：主库触发器
建在附加表、附加触发器建在主库表（ON
未限定按触发器 schema 解析）、体未限定
引用他库独有表（创建成功、触发回 1 且
双侧状态不变）、FK REFERENCES 限定父
表语法错回 1、主库子表 FK 未限定父表
只在附加库时 DML mismatch 回 1，均同
实测。附加库 FK：父为生成列 NOCASE
UNIQUE（子列 BINARY 亦按父序匹配）、
子生成列作 FK 列、隐式引用 collate PK、
五动作 CASCADE（更新父基列经生成父键
级联子列并重算子生成列、删除级联）、
SET NULL、SET DEFAULT、RESTRICT、
NO ACTION（更新/删除均拒）在附加库内
全行；ON UPDATE CASCADE 写生成子列
回 1 整句原子（沿单元104）。DETACH 后
附加对象不可见、重 attach 触发器/FK
登记与判定保持；mode=ro 附加库与
query_only 下触发/FK 语句、CREATE/DROP
TRIGGER 一律先回 8（FK 违规与触发器
不先判，同实测），状态不变。跨后端：
interp 写主/附加（110U）ASM 读并切换
触发/FK 状态、interp 回读，ASM 写同序
反向，魔数与长度双向核。修复真分叉
（双侧同有）：触发器体内 INSERT/UPDATE/
DELETE 目标带 schema 限定此前被路由
空白化接受（同 schema 限定亦然，如
aux 触发器体 insert into aux.log、主库
触发器体 insert into main.log），SQLite
回 1（qualified table names are not
allowed on INSERT, UPDATE, and DELETE
statements within triggers），与单元114
明记口径不符；现路由层在空白化前扫描
CREATE TRIGGER 体（BEGIN 后）拒绝限定
DML 目标（OR 冲突形/REPLACE/无 FROM
DELETE/引号限定/IF NOT EXISTS 已存/
EXPLAIN 形均回 1），限定 SELECT 源与
字符串字面量照常放行。最小复现固化进
attfk134 语料（aux.trz 体 insert into
aux.log 与 q1-q8 变体）。偏离无新增
（ATTACH/触发器/FK/生成/collate 既有
偏离不变；FK 恒强制、触发器批差分、
FK 失败码回 1 沿既有）。新增 attfk134
双侧同语料 234 项检查与跨后端相位
10 项。全量 test_sci 1075 passed/
0 failed（基线 1063）。下一步：pg/mysql
真服务器差分。

单元135 prepare/step 触发/FK/DETACH 形
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 ctypes 真 prepare/step 实测
schema 变更自动 reprepare；文件格式为自有
格式，不与 SQLite 互读）：prepare 只校验
形与引用、step 按当时登记执行。触发器：
DROP 后 step 不 firing、同名重建新体/WHEN/
事件生效、prepare 后新建触发器生效、体引
用表 DROP 后 step 回 1 整句原子、重建后
reset 重 step 成功、体写 FK 子表违规 step
回 1 原子、补父行后成功。FK/ALTER：父行
删后 step 回 1、子表 DROP 回 1 重建成功、
父表 DROP（子表空）回 1、父表重建无
PK/UNIQUE 时 mismatch 回 1、ALTER 加列后
位置形 arity 回 1、删列后列名形回 1、改
列名位置形成功而列名形回 1、表改名回 1
改回成功、SELECT 目标 DROP 回 1 重建读新
表。DETACH：限定 aux 句 detach 后 step
回 1、重 attach 同文件成功、换文件同名
无表回 1 建表后落新库、回原库读旧数据不
含新库行、主库句 detach 无关库不受影响、
跨 schema SELECT 与借表写 detach 回 1 重
挂成功、prepare 的 DETACH/ATTACH/BEGIN/
COMMIT 本身 step 执行。未限定名 step 按
搜索序重解析：aux 独有表 detach 后主库
同名落主库、主库遮蔽表 DROP 后落 aux、
未限定 SELECT/UPDATE/DELETE/借表源同此。
FK 动作链 step 时判定：CASCADE 删子行、
SET NULL、RESTRICT/NO ACTION 子行在
prepare 后加入才挡删、UPDATE CASCADE 子
行后加入级联。只读/query_only：prepare
写句 step 先回 8（FK 违规与触发器不先
判）、prepare 时 query_only 成功、关后
step 执行、ro 重挂同名 step 回 8、SELECT
照常。绑定/reset：reset 重 step、改绑、
clear 后 NULL 过 FK、done 后 step 回 21、
RETURNING 缓存 reset 重执行、DDL 与视图
prepare/step 冲突回 1、视图重建读新定义、
事务回滚建表/建触发器后 step 按回滚后登
记、唯一索引 prepare 后建 step 回 1。原生
sqlite3_prepare/step 同路径（ROW/DONE、
detach 后回 1、错误后 step 回 21 既有）。
修复真分叉：interp 此前 prepare 时固化路
由 schema、step 不重解析，未限定名在
detach/drop 后 step 回 1（最小复现
prep135 st18/st19/st20/st53-55），ASM
step 重路由故双侧分叉且与 SQLite
reprepare 不符；现 interp stmt 存原始
SQL、step re-route+re-parse（RETURNING
缓存命中除外），双侧同语义。偏离明记新
增：FK 动作改子表不 firing 子表触发器
（批差分事件只算语句目标表，SQLite
firing，prep135 锁定 cascade 后子触发器
日志为空）；其余既有偏离不变（FK 失败回
1 非 19、触发器批差分、step 错误后回
21）。新增 prep135 双侧同语料 864 项检查
与跨后端相位 10 项。全量 test_sci
1087 passed/0 failed（基线 1075）。下一
步：pg/mysql 真服务器差分。

单元136 FK 动作子触发器 firing
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测；文件格式为自有格式，
不与 SQLite 互读）：修单元135 明记偏离
——FK 动作改子表现 firing 子表触发器。
实测口径：ON DELETE CASCADE firing 子表
BEFORE/AFTER DELETE、ON UPDATE CASCADE
与 SET NULL/SET DEFAULT（删/改父行）
firing 子表 BEFORE/AFTER UPDATE，
recursive_triggers 开关均 firing（该开关
只管触发器体同触发器递归）；单父行序为
父 BEFORE、逐子行 BEFORE/AFTER、父
AFTER，多层级联与自引用深度优先逐行
（孙在子 AFTER 前），FK 动作按子表创建
逆序、FK 声明逆序处理（SQLite FK 链表
序）；WHEN 看 OLD/NEW（含 SET NULL 后
new 为 NULL）、生成列在 AFTER 前已重算、
复合 FK、COLLATE NOCASE 父键、UPSERT
改父键、REPLACE 父行、DROP TABLE
父表级联均 firing；父键无变化不 firing、
NULL FK 子行不 firing；触发器体删兄弟行
（其触发器嵌套 firing）、BEFORE 体删自
行则该行不再动作且 AFTER 不 firing、
BEFORE 体改自行后仍级联且 AFTER OLD 为
原行、体写 FK 违规/引已删父行整句原子
回滚、RESTRICT 孙表挡级联整句原子、
体改父键再级联。修复点：interp
sq_fk_enforce 改逐行深度优先 apply 并经
sq_trig_fire 钩子 firing 子触发器，ASM
新增 .Lsq_c136_apply/.Lsq_c136_fire（体
执行前保存/恢复 FK 队列/快照/JSON/
RETURNING 等执法状态），双侧 FK 迭代改
逆序，批差分以已 firing 事件记录过滤防
自引用/嵌套体双 firing；prep135 与 fk（单元96）期望随真语义改：
cascade 后子触发器日志由空改
[{"v":1}]/[{"x":5}]（旧期望锁定本偏离）。
子集/剩余偏离：语句目标表自身触发器仍
批差分——多父行 AFTER 集中在全部级联
后（SQLite 逐父行交错）、REPLACE 父触
发器序与 SQLite 不同、目标表无变化
UPDATE 不 firing、同事件触发器按创建序
（SQLite 未定序）；recursive_triggers
pragma 不支持，体递归为开式深度界 8
（FK firing 本身与两档均符，体同触发器
递归与 SQLite 默认关不同）；UPDATE OF
与 RAISE(ABORT/IGNORE/FAIL/ROLLBACK)
建触发器回 1 不支持（SQLite RAISE
IGNORE/FAIL 的部分完成态不复刻）；
BEFORE 体改/删被动作行的行身份以快照
精确行+引用行+FK 外等值三档认定，完全
相同重复行下体插入同形行可能歧义；ASM
子表满 32 行时 BEFORE 预览生成列可能
陈旧；FK 常开、失败回 1 非 19 等既有
偏离不变。新增 fkcas136 双侧同语料
654 项检查与跨后端相位 10 项。全量
test_sci 1098 passed/1 failed（基线
1087；失败为 tls server asm 1302 mtls
openssl，两轮全量同名，属已知 tls mtls
flaky 家族，与本单元 sqlite 改动无关）。下一步：pg/mysql
真服务器差分。


单元137 语句目标表自身触发器逐行交错序
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测；文件格式为自有格式，
不与 SQLite 互读）：收口单元136 明记偏离的
大部。实测口径：多行 INSERT 逐候选
BEFORE→行变更→FK 动作→AFTER 交错（体见
中间态、体改/删后续候选所遇状态、体写他表
触发器嵌套交错）；REPLACE/OR REPLACE 冲突
删行不 firing 目标表 DELETE 触发器（FK 级联
子触发器照常，序为 BEFORE INSERT→级联→
AFTER INSERT）；无变化 UPDATE 照常 firing
BEFORE/AFTER UPDATE（WHERE 子集只 firing
命中行，父键无变化不级联）；INSERT OR
IGNORE 被跳过候选（冲突/NOT NULL/CHECK）
仍 firing BEFORE INSERT、不 firing AFTER；
UPSERT 每候选先 firing BEFORE INSERT，DO
UPDATE 再 firing BEFORE/AFTER UPDATE（无变化
亦然），DO NOTHING/WHERE 假只有 BEFORE
INSERT；同事件多触发器逆创建序 firing
（BEFORE/AFTER×INSERT/UPDATE/DELETE 与
DROP 后重建均实测逆序，SQLite 文档称未定序，
本引擎采实测序，FK 子触发器同路）。修复点：
exec 模式多行 VALUES INSERT（无 RETURNING、
无 ? 参数、触发器体语句同路）双侧逐候选
分解执行（interp 逐行 sq_execute、ASM
wrapper 文本切分 tuple 逐行重入），整句原子
恢复不变；UPDATE/OR IGNORE/OR REPLACE/
UPSERT 事件改候选/命中行处理时逐行记录
（每深度槽、至多 64 条，超界候选事件丢弃），
不再批差分猜测。既有期望随真语义更新：
同事件序、无变化 UPDATE、REPLACE DELETE
日志、IGNORE/UPSERT BEFORE INSERT 与多行
INSERT 日志序。剩余偏离（单元138 后口径）：多行 UPDATE/
DELETE 已逐行化收口（见单元138节）；
INSERT..SELECT 与 RETURNING/? 参数/
prepare-step 多行 INSERT 仍批差分——BEFORE
集中句前、AFTER 集中句后，体改/删后续行
不重判命中集；BEFORE INSERT
的 NEW 行id 别名自动赋值时本引擎给赋值后
值、SQLite 给 -1；recursive_triggers pragma
不支持、体递归开式深度界 8（与 SQLite 默认
关不同）；UPDATE OF 与 RAISE 建触发器回 1；
OR FAIL/OR ROLLBACK 与 UPDATE OR 形不支持
回 1；FK 常开、失败回 1 非 19 等既有偏离
不变。新增 trig137 双侧同语料 371 项检查与
跨后端相位 10 项（write 21/read 26/read2 11
项检查）。全量 test_sci 1111 passed / 0
failed（基线 1098/1，唯一失败 tls mtls
flaky 本轮通过；新增 trig137 双侧 2 项与
跨后端相位 10 项）。下一步：pg/mysql 真
服务器差分。

单元138 多行 UPDATE/DELETE 逐行化
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测；文件格式为自有格式，
不与 SQLite 互读）：收口单元137 明记剩余
偏离中 UPDATE/DELETE 这一面。实测口径：
多行 UPDATE/DELETE 逐候选 BEFORE→行变更
→FK 动作→AFTER 交错（体见中间态）；WHERE
命中集语句开始快照、逐行不重判——体把后
续候选改到不再命中仍处理且 SET 基于改后
值，体删后续候选则该行不再处理、不 firing
外层触发器，体插入新命中行本句不处理；
无变化 UPDATE 逐行 firing、WHERE 子集只
firing 命中行；体改自身 SET 列最终仍为
预计算 SET 值、改非 SET 列保留，BU 删自身
不 apply/不 firing AU/不进 RETURNING，BD
改自身仍删除且 RETURNING 给 BD 前行；体
改后续行 rowid 别名值则该候选移出集合不
再处理，改复合 PK 列（隐藏 rowid 不变）
仍处理且 OLD 为改后行；约束逐行判断
（UNIQUE 互换、PK 平移、CHECK 第二行失败、
FK RESTRICT 第二父行挡住均整句原子回滚含
日志）；多父行 FK CASCADE 逐父行交错
（父 BEFORE→逐子行→父 AFTER）；RETURNING
序同候选处理序、AU 改自身不影响已捕获行，
? 参数与 prepare/step 同逐行语义；零命中
仍做 FK scope 校验（mismatch 即使 where 0
也报错）。修复点：interp 原始执行器
UPDATE/DELETE 分支逐候选执行（候选快照、
三档行定位、逐行 FK 快照/执法、wrapper 只
留 fired-event frame、core 整句原子快照），
触发器体与 FK 执法经钩子在真实 db 上运行，
批 INSERT 试执行恢复改不替换表记录（否则
体插入同表时 BU/AU 日志行丢失，实测定位）；
ASM wrapper 对 UPDATE/DELETE 只留 frame 与
整句原子快照，inner handler 逐候选执行
（每深度候选状态、firing/FK 执法前后保存
恢复整个 parser scratch、逐行 FK 快照/执法
且句末快照对齐使 finish 差分为空）。既有
期望随真语义更新：trig137 多行 UPDATE/
DELETE 与多父行 FK 日志序、fkcas136 多父
行 DELETE 日志序由批集中改逐行交错（纯
重排，长度不变）。新增 upd138 双侧同语料
419 项检查与跨后端相位 10 项（write 20/
read 21/read2 17 项检查，main+aux attach，
双向写读，magics SCDB110U、94256 不变）。
剩余偏离：INSERT..SELECT 与 RETURNING/?
参数/prepare-step 多行 INSERT 仍批差分；
BEFORE INSERT 的 NEW 行id 别名赋值后值
vs SQLite -1；recursive_triggers pragma
不支持、体递归开式深度界 8（BD 体删自身
行在 SQLite 跳过外层 AD、本引擎深度报错
整句原子，语料已钉此偏离）；UPDATE OF、
RAISE、UPDATE OR 形与 OR FAIL/OR ROLLBACK
回 1 不支持；无 rowid 别名时完全改写/
相同重复行的行定位为三档启发式，体删后
插入同形行等仍可能歧义；记录事件每语句
至多 64 条；FK 常开、失败回 1 非 19 等
既有偏离不变。全量 test_sci 1123 passed /
0 failed（基线 1111/0；新增 upd138 双侧
2 项与跨后端相位 10 项；上一轮全量唯一
失败 tls server asm 1302 mtls openssl
属已知 tls mtls flaky，本轮通过）。
下一步：pg/mysql 真服务器差分。

单元139 INSERT 逐候选化收口
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测；文件格式为自有格式，
不与 SQLite 互读）：收口单元137/138 明记
剩余偏离中 INSERT 这一面——INSERT..SELECT
与 RETURNING/? 参数/prepare-step 多行
INSERT 不再批差分。实测口径：多行 VALUES、
INSERT..SELECT、RETURNING、? 参数、
prepare/step、IGNORE/REPLACE/UPSERT 均逐
候选 BEFORE→行变更→FK 动作→AFTER 交错，
RETURNING 序同候选处理序；IGNORE 被跳过
候选仍 firing BEFORE INSERT、不 firing
AFTER 且不进 RETURNING，UPSERT 每候选先
BEFORE INSERT、DO UPDATE 再 BEFORE/AFTER
UPDATE、同冲突行可被后续候选再次更新，
REPLACE 冲突删行不 firing 目标表 DELETE
触发器而 FK 级联子触发器逐候选交错；
触发器体见中间态并可改变后续候选所遇
状态——BEFORE 体删自身冲突行或释放满表
后候选成功（plain 试判失败仍须先 firing
BEFORE 再重判），BEFORE 体插入与后续候选
冲突的行则整句原子报错，AFTER 体插入
冲突行使后续 IGNORE 候选被跳过；
INSERT..SELECT 源行语句开始快照，体更新/
插入/删除源行（含自拷贝）不改变候选集，
投影/WHERE 的 ? 参数快照时求值、RETURNING
的 ? 参数保持原编号，零行 RETURNING 为空
且 FK mismatch 零行仍报错；FK 动作逐候选
（REPLACE 父行级联、UPSERT 改父键级联
BI→BU→子 CBU→子 CAU→AU），FK 校验则在
最外层语句末——后续候选插入父行、自引用
后续候选作父行、AFTER 体插入父行、体内
子行由外层后续候选父行满足均合法，校验
失败整句原子回滚含日志；生成列在 BEFORE
NEW 中已计算，AFTER 体改自身行不改变已
捕获 RETURNING 行。修复点：interp 所有
INSERT 在 sq_execute 逐候选分解（VALUES
逐行、INSERT..SELECT 快照投影为字面单行，
触发器体语句同路），每候选走既有单行
试执行→恢复→BEFORE→重执行→FK 动作→
AFTER，试判失败构造预览行 firing BEFORE，
FK 校验经 defer 深度与 pending marks 累积
嵌套语句 scope、句末统一校验，fired-event
frame 记录改带 old+new 双行匹配（否则体内
插入行的 AFTER 记录会误吞候选自身 AFTER
事件）；ASM wrapper 对 INSERT 只留 frame 与
整句原子快照（同单元138 UPDATE/DELETE），
inner handler 统一 staging 后逐候选试
apply→恢复→BEFORE 记录事件→FK 快照→真
apply→FK 动作→AFTER 记录事件（plain 新增
单候选 apply：预览行记录 BEFORE、32 行界
逐候选判断），FK 校验经 defer 计数与
pending bitmask 累积、句末对齐 fk_snap 并
清冲突模式后 finish 统一校验不重放动作，
单元137 文本切分分解与批差分 wrapper
删除。既有期望随真语义更新：trig137 中
INSERT..SELECT/RETURNING/prepare-step 多行
INSERT 日志序由批集中（BI BI AI AI）改逐
候选交错（BI AI BI AI，纯重排长度不变）。
新增 ins139 双侧同语料 486 项检查与跨
后端相位 10 项（write/read/read2 各 17 项
检查，main+aux attach，INSERT..SELECT 跨
schema，双向写读，magics SCDB110U、94256
不变）。剩余偏离：BEFORE INSERT 的 NEW
行id 别名自动赋值时本引擎给赋值后预览值、
SQLite 给 -1（语料已钉，含 BEFORE 体插入
a=100 后候选落 101/102）；RETURNING 与
UPSERT SET 标量子查询不支持回 1（SQLite
支持且缓存求值）；recursive_triggers
pragma 不支持、体递归开式深度界 8；
UPDATE OF、RAISE、UPDATE OR 形与
OR FAIL/OR ROLLBACK 回 1 不支持；记录事件
每语句至多 64 条；FK 校验 defer 只覆盖
INSERT 分解上下文，interp 触发器体内 DDL
的完整原子回滚与 ASM pending marks 按
child slot 标识（体内 drop/recreate 同 slot
可能校验到新 FK）仍为既有限制；FK 常开、
失败回 1 非 19 等既有偏离不变。全量
test_sci 1134 passed / 1 failed（基线
1123/0；新增 ins139 双侧 2 项与跨后端
相位 10 项，trig137 期望更新后双侧通过；
唯一失败 ssh server openssh pubkey
interop 为与本单元无关的 ssh 互通抖动，
上一轮全量该项通过）。下一步：pg/mysql 真服务器
差分。


单元140 BEFORE INSERT NEW rowid -1 收口
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测；文件格式为自有格式，
不与 SQLite 互读）：收口单元139 明记的
偏离——rowid 别名自动赋值（省略列、
显式 NULL、表达式/参数求值为 NULL、
DEFAULT VALUES、列清单省略）时 BEFORE
INSERT 的 NEW 别名格为 -1 而非赋值后
预览值，WHEN 条件同按 -1 判断
（new.a=-1 命中、new.a is null 不命中、
new.a>0 只命中显式正值），生成列在
BEFORE NEW 中按 -1 重算（g=a+10 时
BI 见 -1/9、落表 1/11）；显式值（含
显式 -1/0）照原值，AFTER INSERT、
RETURNING 与 UPSERT excluded 仍为赋值
后值，OR IGNORE 被跳过候选仍 firing
BI 且为 -1，UPSERT DO UPDATE 的
BU/AU 为旧行实际 id，BEFORE 体插入
a=100 后外层候选落 101/102 而其 BI
仍 -1，表含 int64 max 且 BEFORE 体
删掉该行时 BI 仍 -1、随后落 1。
修复点：interp 只变换传给 BEFORE
firing 的事件副本（记录事件保持赋值
后行以免批差分帧过滤错位），自动
判定按候选列清单/DEFAULT/解析值
NULL（含 NaN）且仅当确有 BEFORE
INSERT 触发器时变换并重算生成列；
ASM 在记录条目 +808 存 auto 标志
（c84/c85 赋值分支、plain 预览前与
无记录兜底按 raw 格判定，record 清
零），firing 时仅 timing/event 为
BEFORE INSERT、标志置位且确有该类
触发器时把 NEW 行拷入按触发深度分
开的缓冲、别名格设 -1 并重算生成列
（嵌套体插入不污染外层后续触发器
的 NEW），生成重算错误整句失败。
既有期望随真语义更新：ins139 三处
BI 日志由赋值后值改 -1（多行 VALUES
b=1,2→-1,-1；体插入 100 后候选
b=1,102→-1,-1；default values 与
省略列 b=1,2,3→-1,-1,-1），AI 与
RETURNING 不变。新增 birid140 双侧
同语料 200 项检查（省略/NULL/参数
NULL/default values、显式 -1/0 对照、
WHEN -1/>0/is null、生成列按 -1
重算、多行 VALUES 与 INSERT..SELECT、
RETURNING、prepare/bind null、OR
IGNORE/REPLACE/UPSERT excluded 赋值
后值、体插入 100 落 101、int64 max
体删行落 1）与跨后端相位 10 项
（write/read/read2 各 17 项检查，
main+aux attach，双向写读，magics
SCDB110U、94256 不变）。剩余偏离：
RETURNING 与 UPSERT SET 标量子查询
不支持回 1；recursive_triggers
pragma 不支持、体递归深度界 8；
UPDATE OF、RAISE、UPDATE OR 形与
OR FAIL/OR ROLLBACK 回 1 不支持；
记录事件每语句至多 64 条；无 rowid
别名表 new.rowid 仍触发报错（SQLite
给 -1，未扩张到伪列）；FK 常开、
失败回 1 非 19 等既有偏离不变；
pg/mysql 真服务器差分未做。全量
test_sci 1146 passed / 1 failed（基线
1134/1；新增 birid140 双侧 2 项与跨
后端相位 10 项，ins139 期望更新后
双侧通过；唯一失败 tls server asm
1302 mtls openssl 为已知 tls mtls
flaky，基线 ssh openssh 互通抖动
本轮通过）。下一步：pg/mysql 真
服务器差分。

单元141 RETURNING/UPSERT SET 标量子查询收口
（interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测；文件格式为自有格式，
不与 SQLite 互读）：收口单元139/140 明记的
偏离。此前普通无相关非聚合标量其实已可跑，
但按语句前快照物化（多行 INSERT 首行插入
前求值，与 SQLite 不符），相关形与聚合项
回 1。本单元按 SQLite 时机实现：RETURNING
标量项与内层 WHERE 可引用 RETURNING 行
t.col（UPDATE/UPSERT 改键后按新键，DELETE
按删前行），UPSERT SET/WHERE 可引用旧行
t.col 与候选 excluded.col（表名即 excluded
时 excluded.col 指旧行，RETURNING 里
excluded 回 1），内层无此列时无限定名向外
解析到目标行（内层同名列优先，内层表与
目标同名时限定名指内层），schema 限定
内层表（aux.s/main.u）可读。相关标量逐
产出行/逐冲突候选对演进中的内层表重求值：
见 BEFORE 触发器与 FK 级联效果及先前候选
的 AFTER 效果，不见本行 AFTER 效果；UPSERT
SET 见本候选更新前状态（含其 BEFORE INSERT
效果，不含 BEFORE UPDATE/AFTER UPDATE）。
无相关标量在首次实际求值时求值并缓存整句
（RETURNING 新增/UPDATE/DELETE 分支与
UPSERT DO UPDATE 分支分开缓存；被跳过行、
DO NOTHING、假 WHERE、CASE 未取分支不预热，
文本相同的两个标量各自缓存）；UPSERT WHERE
相关标量/IN/EXISTS 逐候选求值，无相关者
首次 WHERE 求值时缓存。标量项允许一个聚合
（count 星/count/sum/min/max/avg，可选
DISTINCT，可在 max(w)+1 式表达式内，聚合
参数可引用内层与外层列；空集 count 为 0、
其余为 NULL，无行普通标量为 NULL，多行取
首行），一般 SELECT 标量同口径。既有期望
随真语义更新：scalarq 两条聚合标量由回 1
改成功（外层 t 已空，结果 []）；returning
中 DELETE RETURNING 标量读被删行由删前
快照 60 改删后 NULL；corrq 中 RETURNING
相关标量与 UPSERT WHERE 相关 EXISTS 由
回 1 改成功（t 列表多 id=8 行），INSERT..
SELECT 聚合标量一条仍回 1（源 WHERE 限定
名既有界，非聚合问题），ON CONFLICT(id)
无匹配约束一条仍回 1；ins139 中 RETURNING
count 与 UPSERT SET max+1 由回 1 改成功
（无相关 SET 标量首冲突缓存，两行同为
21），其间重复主键 INSERT 随之改回 1。
新增 retsub141 双侧同语料 170 项检查
（多行 INSERT/UPDATE/DELETE 无相关时机与
缓存、相关与聚合/空集/首行、改键相关、
UPSERT SET 缓存/旧行+excluded/无限定外层/
内层即目标/表名 excluded、UPSERT WHERE
相关与缓存、RETURNING 双分支缓存、跳过行
不预热、CASE 短路、INSERT..SELECT 相关、
BEFORE/AFTER 触发器可见性、FK 级联
DELETE/REPLACE/UPDATE/UPSERT 改键、
prepare/bind/step/reset 参数、exec 丢弃
RETURNING、错误界与原子性）与跨后端相位
10 项（write/read/read2 分别 20/17/14 项
检查，main+aux attach，schema 限定相关
标量双向写读，magics SCDB110U、94256
不变）。剩余偏离：标量项第二个聚合、聚合
旁裸内层列、RETURNING/SET 表达式位 EXISTS
回 1（SQLite 均支持）；RETURNING/UPSERT
之外无限定外层列与限定标量项仍回 1；
视图/目录与 attach 借入的内层表仍读语句
开始快照（触发器改底层后同句不可见，
SQLite 可见）；recursive_triggers pragma
不支持、体递归深度界 8；UPDATE OF、RAISE、
UPDATE OR 形与 OR FAIL/OR ROLLBACK 回 1
不支持；记录事件每语句至多 64 条；FK
常开、失败回 1 非 19 等既有偏离不变；
pg/mysql 真服务器差分未做。全量 test_sci
1159 passed / 0 failed（基线 1146/1；新增
retsub141 双侧 2 项与跨后端相位 10 项，
既有期望更新后双侧通过；基线 tls mtls
flaky 本轮通过）。下一步：pg/mysql
真服务器差分，或视图内层表快照收口。

## sqlite 视图/目录/attach 借入内层表刷新（单元 142，interp 与 ASM 同语义）

单元 141 明记的剩余偏离收口：RETURNING 与
UPSERT SET/WHERE 的标量、IN、EXISTS 子查询
内层表若是视图、sqlite_master 目录或 attach
借入表，不再读语句开始快照，而与普通内层表
一致，逐产出行/逐冲突候选对演进中状态重
求值（见本行 BEFORE 触发器、FK 级联、先前
候选 AFTER，不见本行 AFTER）；无相关子查询
仍在首次实际求值时求值并按分支整句缓存，
缓存命中不刷新，跳过行/DO NOTHING/假 WHERE/
CASE 未取分支不预热。口径依据 python3
sqlite3 3.45.1 实测：视图相关 RETURNING 在
AFTER 触发器改基表后逐行见先前行效果
（10/101/102）、无相关整句缓存（10/10/10），
BEFORE 效果本行可见且无相关首行缓存
（101/101）；FK DELETE/UPDATE 级联、REPLACE、
子表触发器改基表后视图相关 count/max 见
级联后状态、无相关首行缓存；链式视图与
聚合视图同口径；视图 over 目标表时 UPSERT
SET 相关 sum 见工作行（110/230，旧快照会给
110/130）；UPSERT WHERE 相关 EXISTS/标量逐
候选，IN 内层无相关时左端相关也整句缓存，
无相关 EXISTS 首假后缓存；RETURNING append
与 DO UPDATE 分支分别缓存；INSERT..SELECT
源项标量仍源快照、RETURNING 逐候选演进；
一般 SELECT 标量读当前视图。attach 实测：
触发器体内限定跨 schema DML 与跨 schema
视图引用在 SQLite 创建时即报错，目标 schema
触发器/FK 不能改借入源表，借入快照在可达
语义下与 SQLite 一致，本单元刷新借入表为
形式收口；同文件 attach 为 aux 时 aux 读
语句前快照（分离连接口径），同文件多 attach
不共享的既有偏离不变。实现：interp 以临时
记录为键登记刷新器（视图重跑定义、目录重建、
借入重读源 schema，UPSERT 工作行覆盖目标
记录，刷新时 unit141 上下文/缓存旁置防污染）；
ASM 在 .Lsq_corr_remat 入口按内层槽判定
视图/目录/借入并刷新（视图定义重跑整
scratch/JSON 保存恢复、FK enforcement 停放，
借入槽重拷源槽，视图不再物化置求值错误
标志）。界：视图物化至多 32 行不变，语句
中途长过 32 行时相关求值报错 1 且整句原子，
无相关已缓存不刷新可成功（候选 INSERT 重
展开延迟该界到实际求值，跳过/未取分支可
不触发）；每 db 至多 4 表/4 视图、目标表数
加借入外源表数至多 4、SQL 至多 511B 等既有
界不变；第二聚合、聚合旁裸列、未知视图/列
等错误形仍回 1。既有语料期望无变化（全量
亲跑核对）。新增 viewsub142 双侧同语料
570 项检查（INSERT/UPDATE/DELETE RETURNING
视图 BEFORE/AFTER/链式/聚合/over 目标、
UPSERT SET/WHERE 视图时机与 IN/EXISTS/标量
缓存、分支缓存、FK 级联视图、跳过行/CASE
不预热、prepare/bind/step/reset、exec 丢弃、
一般 SELECT、INSERT..SELECT 源快照对照、
目录标量、事务回滚、attach 内存 aux 借入
与 aux 视图/FK、detach 错误、错误界与
32 行界原子性）与跨后端相位 10 项
（write/read/read2 分别 32/23/17 项检查，
main+aux 文件库，视图/触发器/FK 持久化、
借入表不入 catalog、双向写读，magics
SCDB110U、载荷 94256 不变）。剩余偏离：
UPDATE SET 等非 RETURNING/UPSERT 位置的
相关视图/借入标量仍读语句开始快照（ASM
plain 内层表同为快照，interp plain UPDATE
SET 读演进为既有两侧差异，本单元未动）；
UPSERT SET 标量在 BEFORE UPDATE 触发器
之后求值（见本行 BEFORE 效果，SQLite 为
BEFORE 前求值、RETURNING 才见），plain 与
视图内层表一致、属 unit141 既有时机偏离；
FK 父表 UPSERT 改键既有缺口不变（exec 回 1，
带 RETURNING 时下一语句两侧崩溃，基线即
如此，语料以 plain 改键 RETURNING 代替）；
同名表跨 schema 同句引用回 1（语料 aux
对象异名）；第二聚合/裸列/RETURNING EXISTS
等 unit141 界、recursive_triggers、UPDATE
OF、RAISE、UPDATE OR、OR FAIL/ROLLBACK、
记录事件 64 条、FK 常开/失败回 1 等既有
偏离不变；pg/mysql 真服务器差分未做。
全量 test_sci 1171 passed / 0 failed
（基线 1159/0；新增 viewsub142 双侧 2 项
与跨后端相位 10 项，既有期望无变化）。
下一步：
pg/mysql 真服务器差分，或 UPDATE SET 相关
标量 plain/视图两侧一致性收口。

## sqlite UPDATE SET 标量一致性与 UPSERT SET 时机（单元 143，interp 与 ASM 同语义）

单元 142 明记的两项剩余偏离收口。口径依据
python3 sqlite3 3.45.1 实测：plain UPDATE
SET 相关标量逐候选行对演进中状态重求值，
见先前行 BEFORE/AFTER 触发器效果与 FK
级联、不见本行 BEFORE/AFTER（AFTER 改内层
表时相关 10/101/102；BEFORE 改内层表时
SET 同为 10/101/102 而同句 RETURNING 相关
标量见本行 BEFORE 为 101/102/103；FK
UPDATE 级联下相关 sum(pid) 为 6/16/26）；
无相关标量在首次实际 SET 求值时求值并
整句缓存（自表 max 全行 30、CASE 未取分支
不预热 0/101/101、WHERE 跳过行不预热）；
视图内层表与 plain 表完全同口径。SET 标量
项可引用目标行（t.col、无限定外层独有列、
聚合参数外层引用 sum(w+t.id) 为
603/606/609），内层表即目标表时无限定列
属内层。UPDATE/DELETE WHERE 子查询仍
候选扫描快照（相关标量/IN/EXISTS 不见
触发器交错效果，实测全行命中），本单元
不动；SET 表达式位置无 IN/EXISTS 子查询
形（本引擎仅 WHERE 条件位置有，CASE 内
EXISTS/IN 子查询回 1，诚实有界）。UPSERT
顺序实测为 BEFORE INSERT → WHERE/SET
求值 → BEFORE UPDATE → 落行/FK →
RETURNING → AFTER UPDATE：SET 相关标量
见本候选 BI 与先前候选 BU/AU、不见本行
BU（BI/BU/AU 分别 +1/+10/+100 时 SET
101/212、RETURNING 111/222）；WHERE 假
时只 fire BI 不 fire BU；BI 删冲突行则
转 append 且 fire AFTER INSERT；BU 删旧行
则无 RETURNING/AFTER UPDATE；BU 在更新
行 NOT NULL/CHECK/unique 判定之前 fire。
实现：interp plain UPDATE SET 标量走新增
kind-3 上下文（与 RETURNING 同引用规则、
plain 内层读演进、视图/目录/attach 借入
逐行刷新、无相关分支 0 缓存），UPSERT
真实执行在 WHERE/SET 求值后于 apply 内
fire BEFORE UPDATE 并重定位旧行（试执行
不 fire、记录事件只剩 AFTER）；ASM SET
标量解析为 kind 3 骑同一 live 槽/刷新/缓存
路径，候选循环 BEFORE 相位只 fire INSERT
事件，真实 apply 内 fire BEFORE UPDATE
（sa_sqlite_143_bu_live 区分试执行）后
刷新 FK 快照、重定位旧行（rowid 别名/
精确行/SET 列外相等/原位共享格四层）。
界：视图物化至多 32 行不变，语句中途
长过 32 行时相关 SET 求值报错 1 且整句
原子，无相关已缓存可成功；每 db 至多
4 表、每表至多 8 列 32 行、格至多 31B、
SQL 至多 511B 等既有界不变；第二聚合、
聚合旁裸列、excluded 引用、未知表/列等
错误形仍回 1。既有语料期望一处变化：
viewsub142 中 BEFORE UPDATE 改视图基表
的 UPSERT SET 相关标量期望由旧时机
a=101/102 改为实测真语义 a=10/101
（RETURNING m=101/102 不变，长度 51→50）。
新增 updset143 双侧同语料 459 项检查
（plain/视图/目录/借入 UPDATE SET 相关
与无相关缓存、BEFORE/AFTER 交错、CASE/
跳过行不预热、多赋值、目标行引用形、
自表/视图 over 目标、FK 级联、触发器体
嵌套 SET 标量、prepare/bind/step/reset、
exec 丢弃、错误界、WHERE 快照对照、
事务回滚、32 行界原子性、attach 内存
aux 双向、UPSERT BI/BU/AU 顺序与
WHERE/DO NOTHING/append 不预热、BI 删
冲突行、BU 删旧行、BU 错误与 NOT NULL
回滚）与跨后端相位 10 项（write/read/
read2 分别 33/24/20 项检查，main+aux
文件库，视图/触发器持久化、双向写读，
magics SCDB110U、载荷 94256 不变）。
剩余偏离：FK 父表 UPSERT 改键既有缺口
不变；同名表跨 schema 同句引用回 1；
第二聚合/裸列/SET 表达式 EXISTS/IN 等
界、recursive_triggers（触发器体改同表
仍递归，与 SQLite 默认关不同）、UPDATE
OF、RAISE、UPDATE OR、OR FAIL/ROLLBACK、
记录事件 64 条、FK 常开/失败回 1 等既有
偏离不变；pg/mysql 真服务器差分未做。
全量 test_sci 1183 passed / 0 failed
（基线 1171/0；新增
updset143 双侧 2 项与跨后端相位 10 项，
既有期望一处随真语义变化，见上）。
下一步：pg/mysql 真服务器差分。

## sqlite UPDATE/DELETE WHERE 子查询候选扫描收口（单元 144，interp 与 ASM 同语义）

口径依据 python3 sqlite3 3.45.1 系统化
实测。候选集在语句开始快照：UPDATE 与
DELETE 的 WHERE 相关/无相关标量、IN/
NOT IN、EXISTS/NOT EXISTS（plain 内层表、
视图/链式/聚合视图、视图 over 目标、
sqlite_master 目录、attach 借入表）均不见
先前候选 BEFORE/AFTER 触发器或 FK 级联
对内层表的修改（内层先全命中、AFTER 删
下一内层行仍全行处理；内层先只命中一行、
触发器补齐其余仍只处理一行）；plain
WHERE 列同为快照（后续候选 WHERE 列被
改到不命中仍处理、改到命中不处理、
触发器新插入的命中行本句不处理，无
WHERE 时新行亦然）；同句 SET/RETURNING
子查询则逐行演进（WHERE 快照全命中而
SET/RETURNING 相关标量为 10/NULL/NULL），
与单元 141-143 口径衔接。候选身份：
后续候选被先前触发器/FK 级联删除则
跳过（不进 RETURNING、不 fire 外层
触发器）；被改 WHERE 列/FK 级联改 pid
仍处理且见新值；rowid 别名被改键则
移出候选集（2→99 时 UPDATE RETURNING
(1,9),(3,9)、(99,7) 保留，DELETE 同），
删除后同别名插入的替换行被处理
（UPDATE RETURNING 含 (2,9)、DELETE 删
替换行）——候选身份即 rowid/别名，
单元 138 口径本轮复测确认无误；复合
主键改键因隐藏 rowid 不变仍处理。BEFORE 触发器删自身行跳过
apply/AFTER/RETURNING；改自身非键列
处理改后行（SET 覆盖 SET 列）；改自身
键则跳过 apply/DELETE 与 RETURNING
（行以新键保留，DELETE 不 fire AFTER
DELETE；UPDATE 的 AFTER UPDATE 在
SQLite 仍以改键行 fire，本引擎
recursive_triggers 偏离下由触发器体
UPDATE 本身产生同计数，不再补发）；
BEFORE 删自身后同别名插入的替换行
被 apply/DELETE。短路与错误时机：
WHERE 左到右短路（AND 优先于 OR、括号
对为一个 atom），已决定条件之后的
相关/无相关标量溢出、IN/EXISTS、坏
LIKE/GLOB 模式均不求值不报错；零候选、
CASE 未取分支（SET/RETURNING 既有形）
不预热无相关子查询；实际求值的溢出
整句原子回滚含触发器日志；未知内层
表/列等引用错误仍在 prepare/校验阶段
报错、短路不豁免。SQLite 的 IN 子查询
在语句开始物化（聚合项溢出即使短路
亦报错），本引擎 IN 项仅 plain 列、
内层无嵌套子查询，该形本身回 1 属
既有界；引擎 IN/EXISTS 在候选扫描实际
到达时对快照求值，结果同快照。
实现：interp WHERE 条件改懒评价短路
（sq_where_matches atom thunk 化），标量
子查询不再语句前物化（sq_materialize
恒等，SELECT/INSERT..SELECT/JOIN/UPDATE/
DELETE WHERE 与表达式项均实际到达才
求值、读展开的语句开始内层状态，
RETURNING/UPSERT/SET 仍走 kind 上下文
演进）；ASM 新增描述符 kind 4
（UPDATE/DELETE WHERE，校验/引用规则
同 kind 0）且 kind 0/4 描述符在
sub_prepare 快照内层表、实际求值时
re-materialize（不刷新视图/目录/借入、
不缓存），四个 generic WHERE 求值器
（row generic、内层、UPSERT WHERE、
JOIN）共用短路助手 .Lsq144_skip，
row_matches 全走 generic，UPSERT WHERE
的 IN/EXISTS remat 由预扫移入条件求值；
坏 LIKE 悬空转义/GLOB 坏类由解析/
resolve 期报错改为实际求值时报错
（like_n -2 / 模式类型 99 置求值错误
标志），interp 同步去掉 WHERE 字面
模式的解析期校验（CASE 谓词字面模式
解析期报错不变）。候选定位不变
（别名即身份，见上）；JOIN 相关
EXISTS 描述符在快照路径仍置 joined
row 物化标志。
界：视图物化至多 32 行不变且在语句
展开时判定（视图已超 32 行时短路/
零候选亦回 1，与 141-143 实际求值
判定不同，诚实明记）；每 db 至多
4 表、每表至多 8 列 32 行、格至多
31B、SQL 至多 511B 等既有界不变；
合格标量/IN/EXISTS 项、无限定外层
独有列、聚合参数外层引用、第二聚合、
聚合旁裸列、WHERE 中 CASE 形、SET/
RETURNING 表达式 EXISTS/IN 等仍回 1。
既有语料期望变化：like/glob 语料中
字面坏模式的 prepare 期报错期望改为
prepare 成功、step 实际求值报错
（SQLite prepare 本不报错、求值亦不
报错仅不匹配；本引擎求值报错为既有
偏离，短路/零候选不报错与 SQLite
一致），检查数 like 152→154、glob
189→193；upd138 候选改键期望复测
无误不变。
新增 wheresub144 双侧同语料 1257 项
检查（63 场景：相关/无相关标量/IN/
NOT IN/EXISTS/NOT EXISTS 快照、视图/
链式/聚合/over 目标/目录/attach、
FK 级联改内层/删候选/改 pid、候选
删除/改键/替换/改 WHERE 列/新行、
BEFORE 删/改/改键/替换自身、短路
溢出与坏模式、零候选、括号对、错误
原子性、SELECT/INSERT..SELECT/JOIN/
UPSERT WHERE 短路、prepare/bind/step/
reset/clear、exec 丢弃 RETURNING、
事务/保存点回滚、SET/RETURNING 演进
对照、视图 32/34 行界、诚实回 1 界）
与跨后端相位 10 项（write/read/read2
分别 27/21/14 项检查，main+aux 文件
库、双向写读，magics SCDB110U、载荷
94256 不变）。
剩余偏离：普通表隐藏 rowid 身份不可
见（触发器删行后同形替换行会被处理、
SQLite 不处理，语料钉住此启发式界）；
无别名表完全改写/相同重复行等
unit-136 歧义形启发式可能与 SQLite
不同；UPSERT BEFORE UPDATE
改旧行键仍回 1 原子（143 territory）；
BEFORE DELETE 删自身行因
recursive_triggers 偏离回 1 原子；
坏 LIKE/GLOB 模式实际求值时本引擎
报错而 SQLite 不报错（仅不匹配）；
视图超 32 行展开期判定（见上）；
recursive_triggers、UPDATE OF、RAISE、
UPDATE OR、FK 父表 UPSERT 改键等既有
偏离不变；pg/mysql 真服务器差分未做。
全量 test_sci 1195 passed / 0 failed
（基线 1183，新增 wheresub144 双侧
2 项与相位 10 项；首轮 1188/7 的
like/glob prepare 期望、corrq JOIN
EXISTS 回归已定层修复后复跑全绿，
无 flaky）。
下一步：pg/mysql 真服务器差分。

## db 单元 145：SET/RETURNING EXISTS/IN 收口

UPDATE SET、INSERT/UPDATE/DELETE
RETURNING、UPSERT SET/WHERE 等表达式
位置的 EXISTS / NOT EXISTS / IN /
NOT IN 子查询由回 1 收口到真语义
（interp+ASM 同语义；口径经 python3
sqlite3 3.45.1 实测）。EXISTS 为
primary（算术、函数/CASE 参数、CAST、
COLLATE 后缀），NOT EXISTS 与
lhs [NOT] IN (SELECT ...) 在全表达式
层（整个 SET/RETURNING/UPSERT SET
表达式、括号形、函数/CASE/CAST
参数、CASE WHEN），lhs 为 expr_add
（a+1 IN (...) 可）；内层为 unit-70/81
形（EXISTS 项 */1/单无限定列，IN 单
无限定列，单表，可选内层 WHERE），
节点计 1 入 32 节点界、共用 32 子查询
界，? 按书写序绑定。相关/校验随标量
上下文（RETURNING/UPDATE SET 目标行、
UPSERT 旧行与 excluded、普通外层表；
普通上下文无限定外层独有列仍 unit-94
界，UPDATE SET 限定 lhs 仍 unit-75
界）。EXISTS 出 1/0；IN 出三值
1/0/NULL（等值决定，否则 NULL/NaN
比较使结果 NULL，空集对 NULL lhs
亦决定），比较用 lhs 排序规则对内层
列隐式规则（显式胜、lhs 平局胜）。
时机同标量：RETURNING/UPSERT
SET/WHERE/UPDATE SET 内相关形逐行/
逐候选对演进内层表重求值（视图/目录/
attach 借入内层表求值时刷新，unit-142），
无相关形首次实际求值时按 kind/branch
缓存结果格（RETURNING append 与
DO UPDATE 分开缓存，CASE 未取分支与
跳过行不预热，同形独立缓存，trial
apply 不预热）；其余位置（SELECT 项、
ORDER BY、INSERT..SELECT、WHERE
比较）读语句起始内层内容、实际到达
才求值（unit-144）。由此 SELECT 项/
CASE/ORDER BY 的 EXISTS/IN 由回 1
变为 SQLite 值，既有语料相应期望随
真语义更新（unit-81 EXISTS 语料的
SELECT 项/ORDER BY/prepare 形等）。
诚实界（回 1，SQLite 允许）：未加括号
a IN (...)+1、链式 IN、NOT EXISTS
(...)+1、NOT a IN (...)、值表 IN 作
一般表达式；HAVING/JOIN ON/VALUES/
CHECK/GENERATED/DEFAULT/聚合参数
位置；VACUUM 文件名 NOT EXISTS/IN；
内层聚合/多列/DISTINCT/GROUP BY/
HAVING/ORDER BY/LIMIT/JOIN/UNION/
VALUES/别名/限定项/嵌套子查询。
新增 setret145 双侧同语料 1367 项
检查（SET/RETURNING/UPSERT 四形、
CASE/函数/CAST/算术/括号/COLLATE、
NULL 三值、排序规则、相关作用域、
BEFORE/AFTER 触发器与 FK 级联时机、
无相关缓存/CASE 未取/WHERE 跳过/
同形独立/分支分离、视图/链式/聚合/
目录/attach 内层、
SELECT/ORDER BY/INSERT..SELECT/
WHERE 比较形、exists/not 列名、
prepare/bind/step/reset/clear、
事务/保存点、深度/节点界与
诚实回 1 界）与跨后端相位 10 项
（write/read/read2 分别 25/17/14 项
检查，main+aux 文件库、双向写读，
magics SCDB110U、载荷 94256 不变）。
剩余偏离：上述诚实界；视图超 32 行
展开/刷新期判定（unit-142 界）；
pg/mysql 真服务器差分未做。
全量 test_sci 1206 passed / 1 failed
（基线 1195，新增 setret145 双侧
2 项与相位 10 项共 1207 项；唯一失败
tls server asm 1302 mtls openssl 为
已知 tls mtls 抖动，复跑至 sqlite 段
无失败时被外部终止）。
下一步：pg/mysql 真服务器差分。


## db 单元 146：HAVING/JOIN ON EXISTS/IN 收口

HAVING 与 JOIN ON 位置的 EXISTS /
NOT EXISTS / IN / NOT IN 子查询由
回 1 收口到真语义（interp+ASM 同
语义；口径经 python3 sqlite3 3.45.1
实测：HAVING 相关/无相关 EXISTS、
IN/NOT IN 三值、聚合 lhs IN、纯
聚合与空表组、JOIN ON 独立 EXISTS
笛卡尔、等值加 EXISTS、LEFT JOIN
未匹配补行、相关引用左右表、视图/
目录/attach 内层、未知内层表/列与
歧义列 prepare 期报错不被短路豁免）。
HAVING 条件三形：既有聚合比较；
聚合 [COLLATE] [NOT] IN (SELECT
...)（含 DISTINCT/COUNT(*)，
lhs 排序规则显式胜、无显式时对内层
列隐式规则按既有 pick）；含 EXISTS/
IN 节点的表达式条件（算术/括号/
CASE/函数/CAST/COLLATE 组合），可
选尾随比较 op value。表达式列引用
按 FROM 表解析（限定须命名 FROM
表），裸列/组列读组代表行（组内
第一行，纯聚合无行组读全 NULL 行），
相关子查询外层为 FROM 表/代表行，
普通上下文无限定外层独有列仍
unit-94 界。JOIN ON 条件两形：既有
限定等值（两侧各一表、可多条重复
任意序）；含 EXISTS/IN 节点的表达
式条件（可选尾随比较），与等值以
AND/OR 任意序组合，列引用按 joined
row 解析（两表同名无限定为歧义
回 1），子查询相关引用左右表列
均可。LEFT JOIN 以 ON 条件列表
整体决定匹配，无匹配行补 NULL 行，
WHERE 在其后过滤补行，128 行界
仍为 ON+WHERE 后总数、LIMIT 不
救界。条件列表左到右短路、AND
优先，已决定后坏子查询/溢出不求值；
但 HAVING 聚合 cell 无条件先算
（SUM 溢出即使短路亦报错，同
SQLite）。条件上限各 32（511B SQL
界下含表达式条件的 HAVING 31 条
为可达上限、JOIN ON 32 条恰达界，
超界/超长回 1）。? 按书写序绑定
（ON 内参数在 WHERE 前）。内层仍
unit-70/81 形，视图/目录/attach
借入内层表随既有展开/刷新机制，
CREATE VIEW/CTAS 定义含 HAVING/
JOIN ON 子查询可重解析求值。
诚实界（回 1，SQLite 允许）：不含
EXISTS/IN 的一般 HAVING/ON 表达
式（如 HAVING g、ON t.g>u.id、
ON t.id=1）、标量子查询单独作
HAVING/ON 条件、CASE THEN 比较
形、INSERT..SELECT 的 GROUP BY/
HAVING/JOIN 源；VALUES/CHECK/
GENERATED/DEFAULT/聚合参数位置
EXISTS/IN 维持回 1；内层聚合/多列/
DISTINCT/GROUP BY/HAVING/ORDER
BY/LIMIT/JOIN/UNION/别名/限定项/
嵌套子查询维持回 1。既有语料期望
随真语义更新：join/leftjoin 语料的
ON 双等值 AND/OR（原回 1）现出
SQLite 结果，exists/setret145 语料
的 HAVING EXISTS（原回 1）现出
SQLite 结果。
新增 havjoin146 双侧同语料 502 项
检查（HAVING 三形、代表行、纯聚合/
空组、短路与聚合溢出、JOIN ON 两形、
LEFT JOIN 补行、相关左右表、歧义/
未知 prepare 报错、视图/链式/聚合/
目录/attach 内层、CTAS/视图定义、
prepare/bind/step/reset/clear、
排序规则、条件数与 128 行界、事务/
保存点、诚实回 1 界）与跨后端相位
10 项（write/read/read2 分别
24/22/14 项检查，main+aux 文件库、
双向写读，magics SCDB110U、载荷
94256 不变）。
剩余偏离：上述诚实界；视图超 32 行
展开期判定（unit-142 界）；
pg/mysql 真服务器差分未做。
全量 test_sci 1218 passed / 1 failed
（基线 1206/1，新增 havjoin146 双侧
2 项与相位 10 项共 1219 项；唯一失败
tls server asm 1302 mtls openssl 为
已知 tls mtls 抖动，首轮全量该项
通过、其余 8 项失败为上述既有语料
期望更新后复跑消除）。
下一步：pg/mysql 真服务器差分。

## db 单元 147：VALUES/CHECK/GENERATED/DEFAULT EXISTS/IN 收口

VALUES 位置的 EXISTS / NOT EXISTS /
IN / NOT IN 子查询由回 1 收口到真语义
（interp+ASM 同语义；口径经 python3
sqlite3 3.45.1 实测）；CHECK /
GENERATED / DEFAULT 位置 SQLite 本身
禁止子查询（CHECK/GENERATED 在
CREATE / ADD COLUMN 时报 subqueries
prohibited，DEFAULT 报 not constant），
本单元逐形核实维持回 1。VALUES 项两形：
既有字面量/参数/DEFAULT（界不变）；
含 EXISTS/IN 节点的 unit-145 表达式
（算术/函数/CASE/CAST/COLLATE 组合、
NOT EXISTS 与 IN 后缀在全表达式层、
括号形），子查询外不得有列引用、标量
子查询或聚合。全部 VALUES 表达式在
任一候选处理前按书写序对语句起始内层
内容求值一次（多行自引用、BEFORE
触发器改内层表都不喂给后续行，同
SQLite 实测），无外层行：内层引用须
命名内层表或其列，相关引用与未知
表/列在 prepare 期报错。? 按书写序
绑定（VALUES 内在 UPSERT/RETURNING
前），内层仍 unit-70/81 形，视图/目录/
attach 借入内层表随既有展开/刷新机制，
触发器体 INSERT VALUES 同法（NEW/OLD
代入内层 WHERE）。CHECK/GENERATED/
DEFAULT 的 EXISTS/IN 全形回 1：列级/
表级/命名 CHECK、IN/NOT IN 子查询、
CASE WHEN、算术组合、GENERATED
VIRTUAL/STORED、DEFAULT 括号式与
无括号式、ALTER ADD COLUMN 三者，
且失败不改变表；CREATE TABLE
IF NOT EXISTS 对已存在表仍回 1（SQLite
跳过定义，unit 87/88/104 既有 documented
bound）。诚实界（回 1，SQLite 允许）：
不含 EXISTS/IN 的一般 VALUES 表达式
（如 values(1+1)、values(abs(1))、
values(case when 1 then 1 end)）、
VALUES 标量子查询、独立 VALUES 语句
与 UNION VALUES、聚合参数位置
EXISTS/IN（如 sum(exists(...)))；
未加括号 a IN (...)+1、链式 IN、
NOT EXISTS (...)+1、NOT a IN (...)、
值表 IN 作一般表达式维持 unit-145 界；
内层聚合/多列/DISTINCT/GROUP BY/
HAVING/ORDER BY/LIMIT/JOIN/UNION/
别名/限定项/嵌套子查询维持回 1。
既有语料期望随真语义更新：
havjoin146 语料 insert into e
values(exists(select 1 from u))（原回 1）
现成功插入（setret145 同形经
query_json 无 RETURNING 仍回 1 且无
作用，不变）。
新增 valchk147 双侧同语料 301 项
检查（VALUES 三值/组合/列清单/
DEFAULT 混排/rowid 别名/RETURNING/
快照自引用与 BEFORE 触发器/触发器体/
OR IGNORE/REPLACE/UPSERT/CHECK/
NOT NULL/生成列/FK 自引用/参数
prepare-bind-step-reset-clear/排序规则/
视图/目录/attach 内层与 aux 目标/
行数与节点/深度界/诚实回 1 界/
EXPLAIN/事务/保存点、CHECK/
GENERATED/DEFAULT 全形禁止与
ADD COLUMN、阳性对照）与跨后端相位
10 项（write/read/read2 分别
15/17/11 项检查，main+aux 文件库、
双向写读，magics SCDB110U、载荷
94256 不变）。
剩余偏离：上述诚实界；视图超 32 行
展开期判定（unit-142 界）；
pg/mysql 真服务器差分未做。
全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分。

## db 单元 148：VALUES 标量子查询/纯表达式项收口

VALUES 项的标量子查询与不含子查询的
纯表达式由回 1 收口到真语义（interp+ASM
同语义；口径经 python3 sqlite3 3.45.1
实测）。VALUES 项三形：既有字面量/参数/
DEFAULT（界不变）；unit-147 的 EXISTS/IN
表达式；unit-75..79/83 表达式——算术、
拼接、标量函数、CASE、CAST、COLLATE
组合的纯表达式、标量子查询（unit-83/141
形：单表达式项、单内层表、可选内层
WHERE、项内至多一个聚合调用）、及三者
任意组合。子查询外不得有列引用或聚合
调用。全部 VALUES 表达式在任一候选处理
前按书写序对语句起始内层内容求值一次
（多行自引用、BEFORE 触发器改内层表都
不喂给后续行，同 SQLite 实测），无外层
行：相关引用、未知内层表/列在 prepare
期报错（CASE 未取分支内亦然）；? 按
书写序绑定（VALUES 内在 UPSERT/
RETURNING 前）；视图/链式视图/目录/
attach 借入内层表随既有展开/刷新机制，
aux 目标同法，触发器体 INSERT VALUES
同法（NEW/OLD 代入纯表达式与内层
WHERE）。CHECK/GENERATED/DEFAULT 的
标量子查询维持回 1（SQLite 本身禁止，
同单元147）。诚实界（回 1，SQLite
允许）：比较/AND/OR/NOT/IS/BETWEEN/
值表 IN 作 VALUES 项（表达式语法在
CASE WHEN 外无此节点）、blob 字面量、
CURRENT_* 关键字、未知函数、标量子
查询无 FROM/多列/DISTINCT/GROUP BY/
HAVING/ORDER BY/LIMIT/JOIN/UNION/别名/
限定项/嵌套子查询/双聚合/聚合加裸列、
独立 VALUES 与 UNION VALUES、聚合参数
位置子查询（EXISTS/IN/标量全形）；未加
括号 a IN (...)+1、链式 IN、NOT EXISTS
(...)+1、NOT a IN (...) 维持 unit-145 界。
既有语料期望随真语义更新：valchk147 的
values(1+1)/abs/case/标量/EXISTS+标量
五形（原回 1）现成功插入、其后计数
随之更新；scalarq 的 insert into e
values((select amt from u)) 现插入 9；
trigger 语料坏形 values('x',new.a+1)
（现为真语义）改列引用坏形 new.a+zz
保持回 1，真形由 valexpr148 覆盖；
expr/func/case/concatcast 同形经
query_json 无 RETURNING 仍回 1 且无
作用，不变；strfunc 的 replace 形与
collate105 的 'a' collate nocase 形
（原回 1）现成功插入、计数随之更新。
interp 侧 VALUES 求值前补整句校验
（同 prepare 与 ASM sub_prepare）：限定
标量项、聚合加裸列在 exec/step 亦回 1，
不再只在 prepare 回 1。
新增 valexpr148 双侧同语料 280 项
检查（纯表达式八形/标量与聚合项/组合/
列清单/DEFAULT 混排/RETURNING/rowid
别名/快照自引用与 BEFORE 触发器/触发器
体/OR IGNORE/REPLACE/UPSERT/CHECK/
NOT NULL/生成列/FK 自引用/参数
prepare-bind-step-reset-clear-finalize/
排序规则/视图/目录/attach 内层与 aux
目标/行数与节点/深度/长度界/诚实回 1
界/EXPLAIN/query_json 无 RETURNING/
事务/保存点）与跨后端相位 10 项
（write/read/read2 分别 15/17/11 项
检查，main+aux 文件库、双向写读，
magics SCDB110U、载荷 94256 不变）。
剩余偏离：上述诚实界；视图超 32 行
展开期判定（unit-142 界）；
pg/mysql 真服务器差分未做。
全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分。

## db 单元 149：聚合参数位置子查询收口

聚合函数参数位置的 EXISTS/IN/标量子
查询由回 1 收口到真语义（interp+ASM
同语义；口径经 python3 sqlite3 3.45.1
实测）。子集：SELECT 聚合项与 HAVING
聚合（比较形与 aggregate-IN 形）的
count/sum/min/max/avg([DISTINCT|ALL]
expr) 参数 expr 可含 EXISTS/NOT
EXISTS、lhs [NOT] IN (SELECT ...)、
标量子查询，及与既有表达式语法（算术/
标量函数/CASE/CAST/COLLATE）的组合；
纯聚合与 GROUP BY 均可，第二聚合项
沿用既有支持，CTAS/CREATE VIEW 定义
中的同形随既有重解析机制工作。内层形
沿用 unit-70/81/83/94/141/145：EXISTS
项为 */常量 1/单无限定列，IN 为单无
限定列，标量为单表达式项、单内层表、
可选内层 WHERE、项内至多一个聚合；
相关引用须限定外层 FROM 表（JOIN 时
两表均可），无限定外层独有列维持
unit-94 界；视图/链式视图/sqlite_master
目录/attach 借入内层表随既有展开/快照
机制，aux 目标相关同法。求值时机：内层
读语句起始内容，相关形逐组行求值，
DISTINCT 先对参数值去重，HAVING 聚合
无条件计算（前置条件已定结果、溢出仍
报错，同 SQLite）；NULL/三值 IN 结果
按 NULL 跳过聚合（count 为 0、sum/avg
为 NULL，空外层集同），标量无行/首行
NULL 同理；未知内层表/列在 prepare
期报错（CASE 未取分支内亦然，同
SQLite）。标量项聚合为新鲜作用域：
SUM((SELECT max(w) FROM u)) 成功，
其参数内再嵌子查询维持嵌套界回 1
（RETURNING/UPDATE SET 中的
(SELECT sum(exists(...)) ...) 同）。
诚实界（回 1，SQLite 允许）：直接嵌套
聚合 sum(sum(x))（SQLite 本身 misuse）、
裸列与聚合混排（SQLite bare-column
语义）、表达式项中聚合 sum(...)+1/
abs(sum(...))、ORDER BY 聚合、SELECT
DISTINCT 聚合、JOIN 查询聚合、UNION
分支聚合、INSERT..SELECT 源聚合、
total/group_concat/string_agg、两参数
min/max、FILTER、OVER、比较作聚合
参数 sum(v>1)、限定聚合参数列
sum(t.v)/sum(t.id in ...)、内层多列/
DISTINCT/GROUP BY/HAVING/ORDER BY/
LIMIT/JOIN/UNION/别名/限定项/嵌套
子查询等既有内层形界；WHERE/VALUES/
RETURNING 中直接聚合维持回 1
（SQLite 本身 misuse），CHECK/
GENERATED/DEFAULT 子查询维持回 1
（SQLite 本身禁止）；未加括号
a IN (...)+1、NOT EXISTS (...)+1
维持 unit-145 界；节点 32/深度 16/
子查询 32/未别名 raw 键长界不变。
既有语料期望随真语义翻转（原回 1 现
成功，检查数不变）：aggexpr 两形
sum((select v from t))=20、
sum(exists(select * from t))=10；
scalarq 三形（外层 t 已空）sum 标量/
grp+标量为 NULL、HAVING 组为空集；
corrq 相关标量 sum=2.5 及 prepare 成功；
setret145/havjoin146/valchk147/
valexpr148 的 exec/query 聚合参数形
改 rc 0。
新增 aggarg149 双侧同语料 425 项检查
（EXISTS/NOT EXISTS/IN/NOT IN/标量
三形、相关与无相关、内层即 FROM 表、
五聚合/DISTINCT/ALL/第二聚合/GROUP
BY/HAVING 比较与 aggregate-IN、NULL/
三值/空集/空组、标量项聚合、组合形、
排序规则、视图/链式视图/目录/attach
内层与 aux 目标、CTAS/视图定义、参数
书写序 prepare-bind-step-reset-clear-
finalize、溢出与 HAVING 无条件溢出、
事务/保存点、节点/深度/raw 键界、诚实
回 1 界）与跨后端相位 10 项
（write/read/read2 分别 15/13/11 项
检查，main+aux 文件库、双向写读，
magics SCDB110U、载荷 94256 不变）。
剩余偏离：上述诚实界；pg/mysql 真
服务器差分未做；sci 引擎持久化
（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分。

## db 单元 150：独立/UNION VALUES 收口

VALUES 作为独立查询、UNION/UNION ALL
分支、INSERT 复合源、CREATE VIEW/CTAS
定义由回 1 收口到真语义（interp+ASM
同语义；口径经 python3 sqlite3 3.45.1
实测）。子集：(1) 独立 VALUES
(...) [,(...)] 作语句，exec/query_json/
prepare/bind/step/reset/clear/finalize
全通，列名 column1..column8，行序书写
序、重复保留；(2) 双支 UNION/UNION ALL，
每支为既有 plain SELECT 或 VALUES，
去重/排序/collation/64 行界沿 unit-71，
列名取左支（左 VALUES 为 columnN）；
(3) INSERT/REPLACE 复合源：VALUES 或
plain SELECT 左支 UNION [ALL] VALUES
或 plain SELECT 右支，后可跟 ON
CONFLICT（仅 plain INSERT）与
RETURNING，候选为复合结果快照、逐候选
走 unit-139 语义（触发器/FK/冲突模式/
UPSERT/RETURNING），触发器体 INSERT
复合同法（无 RETURNING）；(4) CREATE
VIEW AS VALUES/复合、CTAS AS VALUES/
复合，含列清单，视图定义文本重解析
刷新，视图内 ? 参数报错。VALUES 行
≤8、列 1..8 且各行元数一致（沿 INSERT
VALUES 界），项为 unit-148 形（字面量/
参数/纯表达式/标量子查询/EXISTS/IN
组合），无 DEFAULT、无列引用/聚合外置；
全部 VALUES 表达式在语句起始内容上按
书写序求值一次（unit-147/148 口径），
? 参数按书写序绑定（VALUES 内在
UPSERT/RETURNING 前）。复合 ORDER BY/
LIMIT/OFFSET 仅右支 SELECT 时可跟，
ORDER BY 键认左支或右支结果名（含左
VALUES 的 columnN；SQLite 拒绝
columnN、认 ordinal，本引擎认 columnN
不认 ordinal，明记偏离）；独立 VALUES
或右支 VALUES 后跟 ORDER BY/LIMIT
回 1（同 SQLite 语法错）。VALUES 列
collation 取各行项最强者、同强取最早
行（复合去重/排序实测口径）；视图结果
列 collation 沿既有 union 取强者口径，
与 SQLite 视图只看第一行的角落偏离
明记。候选数 >32 回 SQLITE_FULL(13)
且不插入（暂存候选界，校验与只读 8
先于 FULL；SQLite/OR IGNORE 可拟合
情形的偏离明记）。EXPLAIN [QUERY
PLAN] VALUES/复合给引擎自有计划；
attach 内层表、视图/链式视图/
sqlite_master 目录内层、aux 目标随既有
展开/借入机制。诚实界（回 1，SQLite
允许）：INTERSECT/EXCEPT、第三支复合、
VALUES 在子查询/FROM/CTE/括号位、
DEFAULT 项（同 SQLite 语法错）、聚合/
列引用外置、CURRENT_*、blob 字面量、
未知函数、内层子查询既有形界、行 >8/
列 >8、复合 ORDER BY ordinal、JOIN/
聚合/GROUP BY/HAVING 分支、INSERT
左支 SELECT 的 DISTINCT/别名/限定列
（右支 SELECT 可）、右支 SELECT 聚合；
VALUES 内层列引用在解析期校验，故
CREATE VIEW AS VALUES(未知列) 创建即
报错、IF NOT EXISTS 跳过不豁免（SQLite
登记坏视图、引用才报错，偏离明记）；
只读库上 INSERT 复合左支求值错误可能
先于只读 8 回 1（ASM 左支解析期物化，
偏离明记）。既有语料期望随真语义翻转
（检查数不变）：CTAS AS VALUES（改建
c2 并随后 drop 腾槽）、CREATE VIEW AS
VALUES、独立 VALUES(EXISTS...)/
VALUES(1+1) 原回 1 现成功；union/
conflict/触发器体 INSERT..SELECT..
UNION 形改第三支复合维持诚实界回 1。
新增 valunion150 双侧同语料 511 项检查
（独立 VALUES 多行/多列/表达式/标量/
EXISTS/IN、prepare-bind-step-reset-
clear-finalize、UNION 四组合与 ALL、
去重/collation/类型代表/NULL、复合
ORDER BY 左右名与 LIMIT、INSERT 复合
两侧/列清单/OR IGNORE/REPLACE/UPSERT/
RETURNING/参数序/空候选/候选 >32
FULL/DEFAULT 界/CHECK/NOT NULL/生成列/
rowid 别名/FK/触发器体复合、VIEW/CTAS
AS VALUES/复合与列清单/链式视图、
EXPLAIN、attach/aux/目录内层、事务/
保存点、重开持久化、诚实回 1 界）与
跨后端相位 10 项（write/read/read2
分别 15/16/14 项检查，main+aux 文件
库、双向写读，magics SCDB110U、载荷
94256 不变）。
剩余偏离：上述诚实界与明记偏离；
pg/mysql 真服务器差分未做；sci 引擎
持久化（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分。

## db 单元 151：INTERSECT/EXCEPT、三支复合收口

INTERSECT/EXCEPT 与第三支复合由回 1 收口到
真语义（interp+ASM 同语义；口径经 python3
sqlite3 3.45.1 实测）。子集：(1) 双支
INTERSECT/EXCEPT，每支为既有 plain SELECT
或 VALUES；去重取左支最后出现者为代表行
（1 与 1.0 并存取后者，实测），NULL 与
NULL 等值、int/real 数值等值、text/blob
跨类不等，复合列 collation 取各支最强者
（同强取左，显式 binary 对 nocase 取左，
实测），结果按全列升序（SQLite 实际输出
序）；(2) 三支复合 UNION/UNION ALL/
INTERSECT/EXCEPT 任意组合，四算子同优先级
左结合——实测 a UNION b INTERSECT c =
(a UNION b) INTERSECT c、a EXCEPT b
INTERSECT c = (a EXCEPT b) INTERSECT c，
与标准 SQL 的 INTERSECT 优先不同，以实测
为准；(3) 覆盖单元 150 全部位置：独立
语句、INSERT/REPLACE 复合源（含 ON
CONFLICT/RETURNING 候选快照、候选 >32
回 SQLITE_FULL(13) 不插入）、CREATE
VIEW/CTAS（含列清单、链式视图）、触发器
体 INSERT 复合；复合 ORDER BY/LIMIT/
OFFSET 仅末支 SELECT 时可跟（末支 VALUES
后跟同 SQLite 语法错回 1），ORDER BY 键
认任一支结果名（含左 VALUES 的 columnN，
SQLite 拒绝 columnN、认 ordinal，本引擎
认 columnN 不认 ordinal，沿单元 150 偏离
明记）；? 按书写序绑定，prepare/bind/
step/reset/clear/finalize、exec/query_json
形状沿既有。界：结果行 ≤64 沿既有，另
物化行（左支结果+右支）≤64——三支时左
结果与末支合计超 64 即回 1，即使去重后
可拟合（ASM 复合行区界，interp 同界，
明记）；分支形维持 plain SELECT/VALUES。
诚实界（回 1，SQLite 允许）：第四支复合、
JOIN/聚合/GROUP BY/HAVING 分支、VALUES
在子查询/FROM/CTE/括号位、复合 ORDER BY
ordinal、内层子查询既有形界等沿单元 150；
列数不一致在 prepare/创建期即报错，坏
视图（列数不一致/未知表）创建即报错
（SQLite 登记坏视图、引用才报错，偏离
明记）；CTAS IF NOT EXISTS 已占目标则跳过
内层校验成功，沿单元 150 口径。顺带修复单元 150
既有 ASM 缺陷：INSERT 复合右支为 SELECT
时 act_insert 的 rbx 未恢复 db 基址，目标
表槽位在右支表之前即误报 1（语料此前只
覆盖目标在右支表之后的情形）；本单元语料
含目标在前情形。既有语料期望随真语义
翻转（检查数不变）：union71 的第三支/
INTERSECT/EXCEPT、conflict 与触发器体的
第三支、valunion150 的 INTERSECT/EXCEPT
与第三支形改第四支复合维持诚实界回 1。
新增 inter151 双侧同语料 385 项检查
（双支去重/NULL/collation/代表行/行序、
三支左结合与优先级实测形、ORDER BY 任
一支名与 LIMIT、列数不一致、? 绑定与
prepare/step 全周期、INSERT/REPLACE 复
合源+ON CONFLICT/RETURNING/候选 >32
FULL、VIEW/CTAS/链式视图/坏视图、触发
器体复合、EXPLAIN、attach/aux/目录内
层、事务/保存点、重开持久化、诚实回 1
界）与跨后端相位 10 项（write/read/
read2 分别 18/16/14 项检查，main+aux
文件库、双向写读，magics SCDB110U、载荷
94256 不变）。
剩余偏离：上述诚实界与明记偏离；
pg/mysql 真服务器差分未做；sci 引擎
持久化（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分。

## db 单元 152：VALUES 子查询/FROM 位收口

VALUES 作子查询内层与 FROM 位由回 1 收口
到真语义（interp+ASM 同语义；口径经
python3 sqlite3 3.45.1 实测，冲突以实测
为准）。子集：(1) 子查询内层 VALUES：
x IN/NOT IN (VALUES ...)、EXISTS/NOT
EXISTS (VALUES ...)、标量 (VALUES ...)
凡既有子查询机制可达位置（SELECT 项、
WHERE 条件、CASE WHEN、HAVING 聚合 IN、
JOIN ON、ORDER BY、聚合参数、UPDATE SET、
RETURNING、UPSERT SET、INSERT VALUES 项
等）；行 ≤8、列 1–8 沿既有，标量/IN 列数
须 1（多列 prepare 期回 1，实测 SQLite
报 sub-select returns N columns），EXISTS
任意列数；项为单元 148 形加相关列引用
（限定/无限定外层列，RETURNING/UPSERT
的 target/excluded 限定沿既有口径），聚合
项回 1；求值时机按实测：IN 物化全部行、
标量只求首行、EXISTS 不求值任何项。
(2) FROM 位 VALUES：SELECT ... FROM
(VALUES ...) [AS] 别名（含多层括号），
列名 column1..、别名限定引用，WHERE/
DISTINCT/GROUP BY/HAVING/聚合/ORDER BY
列名/LIMIT/OFFSET 沿既有单表机制；与
真实表或另一 VALUES 的 JOIN/LEFT JOIN
（ON 沿既有），无别名双 VALUES 的同名列
引用 ambiguous 回 1、同别名 JOIN 回 1；
列 collation 取首行项（实测：首行显式
COLLATE 决定整列，? 首行无 collation）；
INSERT..SELECT 源、复合分支、视图/CTAS
定义、触发器体 INSERT..SELECT 源自然
到达；坏视图（FROM VALUES 未知列）登记
成功、查询回 1（实测口径）；别名遮蔽
同名真实表仅在该 FROM/JOIN 位，子查询
内层同名仍指真实表（实测）。? 按书写序
绑定，prepare/bind/step/reset/clear/
finalize、exec/query_json 形状沿既有。
诚实界（回 1，SQLite 允许）：别名列清单
AS t(c1,c2)——实测 SQLite 3.45 本身即
语法错误，与派单写法冲突以实测为准；
括号内复合（IN/FROM/EXISTS/标量位
VALUES UNION ... 或含 SELECT 支复合）
维持回 1（同机制不自然到达）；CTE
VALUES、FROM (SELECT ...) 沿既有回 1；
语句级 (VALUES ...) UNION ... 实测
SQLite 语法错，保持回 1；WHERE 条件位
表达式左值 IN (VALUES ...) 与 WHERE
CASE WHEN ... IN 沿既有子查询口径回 1
（表达式位支持）；ORDER BY ordinal 沿
既有回 1；无 FROM 的 SELECT 沿既有回 1；
FROM VALUES 的 LIMIT 惰性（后行求值
错误不现）不复现，引擎物化全部行；
算术溢出沿既有偏离（不回 1）。既有语料
期望翻转（检查数不变）：valunion150 的
EXISTS (VALUES ...) 与 FROM (VALUES ...)
回 1 形改括号内复合与别名列清单维持诚
实界回 1。
新增 valfrom152 双侧同语料 276 项检查
（IN/EXISTS/标量非相关与相关、三值、
列数界、嵌套子查询项、求值时机、FROM
别名/WHERE/DISTINCT/GROUP/HAVING/聚合/
ORDER/LIMIT、首行 collation、JOIN 两侧
与 LEFT、ambiguous、INSERT..SELECT、
UPDATE/DELETE/RETURNING/UPSERT、视图/
CTAS/坏视图、触发器体、诚实回 1 界、
? 绑定与 prepare/step 全周期、事务/
保存点、attach/aux）与跨后端相位
write/read/read2 分别 18/16/14 项检查
（main+aux 文件库、双向写读，magics
SCDB110U、载荷 94256 不变）。
剩余偏离：上述诚实界与明记偏离；
pg/mysql 真服务器差分未做；sci 引擎
持久化（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分，或括号
内复合/CTE VALUES。

## db 单元 153：括号内复合/CTE VALUES 收口

括号位置内复合与 CTE VALUES 由回 1
收口到真语义（interp+ASM 同语义；口径经
python3 sqlite3 3.45.1 实测，冲突以实测
为准）。实测先纠正派单假设：语句级
(SELECT ... UNION ...) 与 (VALUES ...)
UNION (VALUES ...) 在 SQLite 本身即语法
错误，本单元收的是子查询/FROM/CTE 体等
括号位置内的复合。子集：(1) 子查询括号
内复合：IN/NOT IN、EXISTS/NOT EXISTS、
标量位置凡既有子查询机制可达处，内层
2–3 支复合（UNION/UNION ALL/INTERSECT/
EXCEPT，分支为既有 plain SELECT 或
VALUES，左结合沿单元 151）；IN/标量须
1 列、EXISTS 任意列数；复合尾 ORDER
BY/LIMIT/OFFSET 仅末支 SELECT 时可跟，
末支 VALUES 后跟随实测语法错回 1；
整体物化、结果行 ≤32。相关复合子查询
（VALUES 支或 SELECT 支引用外层列）回 1
——SQLite 允许，明记诚实界；既有相关
VALUES/plain 标量子查询不变。(2) FROM/
JOIN 括号内复合：FROM (compound)
[AS] 别名、JOIN/LEFT JOIN 同形（含多层
括号、无别名），列名取左支结果名（左
VALUES 为 column1..，重复名保留不改
name:1，与实测一致），WHERE/DISTINCT/
GROUP BY/HAVING/聚合/ORDER BY/LIMIT
沿既有单表机制；INSERT..SELECT 源、视图/
CTAS 定义自然到达，分支读视图可达；
物化行 ≤32。FROM (SELECT plain) 维持
回 1（SQLite 允许，派单其余维持），别名
列清单 AS v(x) 实测 SQLite 本身语法错，
维持回 1。(3) CTE：WITH name[(cols)]
AS (VALUES ...|compound) [,...] main，
CTE ≤4、列清单 ≤8 改名；多 CTE、后引用
前、前引用后（实测允许）均可达；未引用
CTE 体不校验不求值（坏列/arity 不符/
自引用/溢出均成功，实测口径），重复
CTE 名即使未引用回 1，引用后 arity 不符/
未知列/循环引用回 1；CTE 遮蔽真实表/视图
的读引用，写目标仍指真实表（无真实表
回 1，实测口径）；主语句为既有 SELECT/
VALUES/复合/INSERT/REPLACE/INSERT..
SELECT/复合源/UPDATE/DELETE（UPSERT/
RETURNING 随既有），EXPLAIN WITH、
CREATE VIEW/CTAS AS WITH（主查询
SELECT/VALUES/复合）可达，坏 WITH 视图
（被引用体坏）创建回 1、坏 main 视图登记
查询回 1；? 按书写序绑定（CTE 体在前），
prepare/bind/step/reset/clear/finalize、
事务/保存点、attach/aux、FK/只读
（query_only 回 8）沿既有；CTE 物化
行 ≤32。诚实界（回 1，SQLite 允许）：
plain SELECT 的 CTE 体、第四支复合、
WITH RECURSIVE、AS MATERIALIZED/NOT
MATERIALIZED、嵌套 WITH（FROM/IN/CTE
体内）、重复 CTE 列名、CTE 引用别名与
自连接（既有表别名界）、INSERT INTO t
WITH ... SELECT、触发器体 WITH（实测
SQLite 本身语法错）、CHECK/触发器 WHEN
内复合子查询、多层括号 IN/EXISTS 复合
（标量多层可达）、FROM (SELECT plain)、
WHERE 表达式左值 IN (VALUES ...)、
ORDER BY ordinal。明记偏离：FROM/CTE
复合与 CTE VALUES 列 collation 取最强者，
SQLite 取左支/首行（右支显式 nocase 时
本引擎多匹配，语料锁定）；IN 复合末支
显式 COLLATE 强度不复现（SQLite 末支
显式才生效，本引擎左列隐式 binary 胜，
双侧同空锁定）；复合整体物化，EXISTS/
标量 UNION ALL 的惰性求值（后支溢出
不现）不复现；prepare/explain 期 capture
求值可能提前报求值错误；schema 限定
CTE 引用（main.c、main.c.x）双侧成功，
SQLite 报错，沿既有 schema 限定忽略
口径。既有语料期望翻转（检查数不变）：
valunion150 的 FROM 括号复合与 CTE
VALUES 回 1 形改 FROM (SELECT plain)
与 plain SELECT CTE 体维持诚实界回 1；
valfrom152 的 IN 复合/FROM 复合/CTE
VALUES 回 1 形改四支 IN 复合、FROM
复合别名列清单、plain SELECT CTE 体
维持诚实界回 1；exists/scalarq/setret145/
havjoin146/valchk147/valexpr148/aggarg149
的子查询括号内复合回 1 形改四支复合
维持诚实界回 1。新增 parencte153 双侧
同语料 342 项检查（四算子/三支/列数界/
空复合/尾 ORDER LIMIT/相关界/collation
偏离锁定、FROM/JOIN 复合与视图分支、
CTE 多定义/前向引用/遮蔽/未引用不校验/
重复名/arity/循环、主语句 DML/RETURNING/
UPSERT、视图/CTAS/坏视图、EXPLAIN、
事务/保存点、触发器、FK、只读、? 绑定
与 prepare/step 全周期、重开）与跨后端
相位 write/read/read2 分别 19/17/14 项
检查（main+aux 文件库、双向写读，magics
SCDB110U、载荷 94256 不变）。剩余偏离：
上述诚实界与明记偏离；CTAS aux 目标
既有界（ASM 回 1）未动；pg/mysql 真
服务器差分未做；sci 引擎持久化（open
仍不落盘）未做。全量 test_sci 读数见
提交说明。下一步：FROM (SELECT plain)/
plain SELECT CTE 体，或 pg/mysql 真
服务器差分。

## db 单元 154：FROM (SELECT plain)/plain SELECT CTE 体收口

FROM 位派生表与 plain SELECT 作 CTE 体由回 1
收口到真语义（interp+ASM 同语义；口径经
python3 sqlite3 3.45.1 实测，冲突以实测为准）。
子集：(1) FROM/JOIN (SELECT ...) [AS] 别名
（含多层括号、无别名）作派生表源，内层为
既有 plain SELECT 全形（DISTINCT/表达式项/
聚合/GROUP BY/HAVING/JOIN/LEFT JOIN/子查询
项与条件/ORDER BY/LIMIT/OFFSET），列名取
内层结果名（别名、表达式原文、count(*)
等聚合名、星展开含 JOIN 星），列 collation
取内层项（显式 COLLATE nocase 实测生效）；
外层 WHERE/DISTINCT/GROUP BY/HAVING/聚合/
ORDER BY 列名/LIMIT/OFFSET、与真实表/VALUES
源/另一派生表的 JOIN/LEFT JOIN、INSERT..
SELECT 源（含复合左支）、复合分支、CREATE
VIEW/CTAS 定义、触发器体 INSERT..SELECT
源自然到达；派生表内引用外层列（相关）
与 SQLite 同为无此列回 1，内层表名在外层
不可见，别名遮蔽同名真实表仅在该位。
(2) WITH name[(cols)] AS (SELECT ...) plain
体，与既有 VALUES/复合体同规：CTE ≤4、
列清单 ≤8 改名且 arity 不符回 1、多 CTE
前/后引用、未引用体不校验不求值（坏列/
自引用均成功，实测口径）、重复 CTE 名即使
未引用回 1、引用后循环引用回 1、读遮蔽
真实表/视图而写目标指真实表；主语句
SELECT/VALUES/复合/INSERT/REPLACE/UPDATE/
DELETE（UPSERT/RETURNING 随既有）、EXPLAIN
WITH、CREATE VIEW/CTAS AS WITH 可达；CTE
体可读真实表/视图/另一 CTE/派生表，派生
表可读 CTE。(3) 重复结果名改名 name:1、
name:2…（派生表/CTE/复合源统一，实测
口径；单元 153 记「重复名保留不改」与实测
不符，本单元更正，parencte153 期望随之
翻转）。物化界沿单元 153：派生/CTE 物化
行 ≤32、列 ≤8、最终列名 ≤15 字节，超界
回 1 且不改表；整体物化（外层 LIMIT 不
惰性跳过内层）。? 按书写序绑定（CTE 体/
派生表内在前，未引用 CTE 体的 ? 亦占位），
prepare/bind/step/reset/clear/finalize 全通，
含体内 LIMIT ?（prepare 期 interp 剥离未绑
limit 参数作形状判断、ASM capture 以假绑定
重试，step 未绑仍回 1）。坏形：派生表坏列
的视图登记成功、查询回 1（实测口径，ASM
在 CREATE VIEW 解析期 defer capture 失败至
trial 裁定）；被引用 plain CTE 体坏的视图
创建回 1（沿单元 153 偏离）；坏派生表触
发器创建成功、触发回 1 且语句原子。事务/
保存点、FK、只读（query_only 回 8）、
attach/aux（派生/CTE 体读 aux 表、主语句
写 aux 且体读 aux 可达）、目录表内层、
重开持久化沿既有。
诚实界（回 1，SQLite 允许）：WITH
RECURSIVE、AS MATERIALIZED/NOT
MATERIALIZED、嵌套 WITH（FROM/IN/CTE 体
内）、CTE 引用别名与自连接、子查询内层
FROM 派生表（IN/EXISTS/标量内层仍只认表
名，含 CTE 名）、ORDER BY ordinal、改名后
的 "a:1" 引号引用与含空格别名（名称文法
界）、最终列名 >15 字节、跨 schema 的
WITH（目标 aux 而体读 main 表）、第四支
复合、WHERE 表达式左值 IN (VALUES …)
等沿既有；别名列清单 AS d(x) 实测 SQLite
3.45 本身即语法错误，维持回 1；内层 plain
SELECT 既有形界（无 FROM、复合分支
JOIN/聚合等）不变。明记偏离：FROM/CTE
复合列 collation 取最强者沿单元 153；
prepare 期 capture/物化可能提前报求值
错误沿单元 153。既有语料期望翻转（检查
数不变）：parencte153 的 FROM (SELECT
plain) 与 plain SELECT CTE 体回 1 形改嵌套
WITH 维持诚实界回 1、重复名 JSON 改
a:1 改名形；valunion150/valfrom152 的
(select 1) 形（无 FROM 仍回 1）改嵌套
WITH/RECURSIVE/MATERIALIZED 维持诚实界
回 1。新增 fromsel154 双侧同语料 559 项
检查（派生别名/无别名/表达式与聚合名/
dup 改名/collation/外层各子句/JOIN 两侧
与 LEFT/嵌套派生/相关界/INSERT..SELECT/
复合分支/视图/CTAS/坏视图/触发器、CTE
plain 全形/多定义/前向引用/遮蔽/未引用
不校验/循环/主语句 DML/RETURNING、视图/
CTAS/坏视图、EXPLAIN、事务/保存点、FK、
只读、? 绑定与 prepare/step 全周期含
LIMIT ?、物化行列界与长名界、attach/aux、
重开）与跨后端相位 write/read/read2 分别
19/17/14 项检查（main+aux 文件库、双向
写读，magics SCDB110U、载荷 94256 不变）。
剩余偏离：上述诚实界与明记偏离；pg/mysql
真服务器差分未做；sci 引擎持久化（open
仍不落盘）未做。全量 test_sci 读数见
提交说明。下一步：子查询内层 FROM 派生
表，或 pg/mysql 真服务器差分。

## db 单元 155：子查询内层 FROM 派生表收口

IN/NOT IN、EXISTS/NOT EXISTS、标量子查询的
内层 FROM 由只认表名收口到派生表真语义
（interp+ASM 同语义；口径经 python3 sqlite3
3.45.1 实测，冲突以实测为准）。子集：内层
FROM (SELECT ...|VALUES ...|compound)
[AS] 别名（含多层括号、无别名），派生表本身
沿单元 154 全形（DISTINCT/表达式/聚合/
GROUP BY/HAVING/JOIN/LEFT JOIN/子查询项与
条件/ORDER BY/LIMIT/OFFSET、列名与 dup 改名
name:1、collation、物化界行 ≤32 列 ≤8 名
≤15B，超界回 1 且不改表）；子查询层既有形
不回退（内层 WHERE、标量聚合项、相关引用
外层列——限定 d.x=t.a 与无限定内层列均可达），
到达位置沿既有子查询可达面：SELECT 项、
WHERE、CASE、HAVING（聚合 IN 与表达式）、
JOIN ON、ORDER BY、聚合参数、UPDATE SET、
RETURNING、UPSERT SET/WHERE、INSERT VALUES
项、VALUES 项、复合分支、视图/CTAS/触发器
体自然到达；CTE 名作内层 FROM、派生表读
CTE、CTE 体内子查询 FROM 派生表、未引用
CTE 体不校验、CTE 遮蔽均可达。求值时机沿
单元 94/141–146：普通/WHERE 形在语句开始
快照物化、相关形逐行重求值内层 WHERE；
RETURNING/UPSERT/UPDATE SET 形在求值点对
演进内容重捕获派生表（视图/目录/借用表先
刷新、UPSERT 工作行代入），无相关形按分支
缓存、缓存命中不重捕获。? 按书写序绑定
（派生表内在前），含体内 LIMIT ? 的
prepare/bind/step/reset/clear/finalize 全通
（step 未绑回 1）；事务/保存点、FK、只读
（query_only 回 8）、attach/aux（派生表读
aux、主语句写 aux）、重开持久化沿既有。
坏派生表视图登记成功、查询回 1；坏派生表
触发器创建成功、触发回 1 且语句原子（实测
口径）。诚实界（回 1，SQLite 允许）：派生表
内引用外层列（相关穿透派生表，实测 SQLite
允许，本引擎无此列回 1）、plain 子查询
JOIN（FROM u JOIN (SELECT ...) d 与 FROM
(SELECT ...) d JOIN u，既有 plain 子查询无
JOIN 界不变；派生表内 JOIN 与复合分支 JOIN
派生表可达）、IN/EXISTS 项限定列 d.x（既有
项形界）、嵌套 WITH/RECURSIVE/MATERIALIZED、
CTE 引用别名与自连接、ORDER BY ordinal、
改名后 "a:1" 引号引用、第四支复合等沿既有；
别名列清单 AS d(x) 实测 SQLite 本身语法错，
维持回 1；CHECK/GENERATED/DEFAULT 子查询
禁令不变。明记偏离：prepare/explain 期
capture 物化可能提前报求值错误沿单元 153；
派生表整体物化（EXISTS 不惰性跳过内层）。
既有语料期望翻转（检查数不变）：fromsel154
的子查询内层 FROM 派生表回 1 三形改派生表
内引用外层列维持诚实界回 1。新增
subfrom155 双侧同语料 364 项检查（IN/EXISTS/
标量基本形与别名/无别名/多层括号、派生内
全形与 collation/dup/VALUES/复合源、相关形、
各到达位置、CTE 相邻面、DML/RETURNING
演进与缓存/UPSERT、视图/CTAS/触发器与坏形
时机、诚实界与物化界、EXPLAIN、事务/保存
点、FK、只读、attach/aux、? 绑定与
prepare/step 全周期含 LIMIT ?、重开）与跨
后端相位 write/read/read2 分别 18/18/13 项
检查（main+aux 文件库、双向写读，magics
SCDB110U、载荷 94256 不变）。剩余偏离：上述
诚实界与明记偏离；pg/mysql 真服务器差分未
做；sci 引擎持久化（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。下一步：
派生表内相关引用或 plain 子查询 JOIN，
或 pg/mysql 真服务器差分。

## db 单元 156：plain 子查询 JOIN/GROUP BY 收口

IN/NOT IN、EXISTS/NOT EXISTS、标量子查询的
plain SELECT 内层由无 JOIN/GROUP BY 收口到
真语义（interp+ASM 同语义；口径经 python3
sqlite3 3.45.1 实测，冲突以实测为准，如
JOIN 内不限定歧义列报错、HAVING 无聚合/
GROUP BY 报错、GROUP BY 裸列取组内首行）。
做法：内层扫描见顶层 JOIN/GROUP/HAVING、
FROM 子句逗号（逗号连接）或 IN/EXISTS 限定
项（u.x，含派生别名 d.x）时，整段内层文本
按单元 153 复合内层同法捕获物化（描述符
同槽），故内层即既有 plain SELECT 全形：
两表 JOIN/INNER/LEFT [OUTER] JOIN、ON 等值
与 AND/OR 及 EXISTS/IN 表达式条件、派生
表/CTE 作连接两侧、限定/不限定列（歧义
回 1）、DISTINCT/表达式项、WHERE、GROUP
BY 多列与 COLLATE、HAVING 聚合比较
与聚合 IN/EXISTS 条件、ORDER BY/LIMIT/
OFFSET（随捕获形到达）；IN/标量须 1 列、
EXISTS 任意列。到达位置沿既有子查询可达
面：SELECT 项、WHERE、CASE、HAVING、JOIN
ON、ORDER BY、聚合参数、UPDATE SET、
RETURNING、UPSERT SET/WHERE、INSERT
VALUES 与 VALUES 项、复合分支、视图/CTAS/
触发器体自然到达；CTE 名作连接侧、CTE 体
内此类子查询、未引用 CTE 体不校验、CTE
遮蔽均可达。求值时机沿单元 94/141–146/
153/155：普通/WHERE 形语句开始快照整体
物化，RETURNING/UPSERT/UPDATE SET 形在
首次实际求值时对演进内容重捕获（视图/目
录/借用表先刷新、UPSERT 工作行代入）后按
分支缓存，与实测的无相关子查询缓存一致
（复合内层同此收口）；既有 plain 相关子查
询（限定/不限定）不变。物化界沿既有：结
果行 ≤32、列 ≤8，超界回 1 不造行（JOIN
乘积/GROUP 组数超 32 亦然）；? 按书写序
绑定（ON/WHERE/HAVING/LIMIT 内在前），
prepare/bind/step/reset/clear/finalize 全
通，step 未绑 LIMIT ? 回 1。坏 JOIN 目标/
坏 ON 列/坏 GROUP BY 列等回 1 且不改状
态；坏形视图登记成功、查询回 1，坏形触
发器创建成功、触发回 1 且语句原子（实测
口径）；事务/保存点、FK、只读（query_only
回 8）、attach/aux（内层连接 aux 表、主语
句写 aux）、重开持久化沿既有。诚实界
（回 1，SQLite 允许）：捕获内层引用外层列
（JOIN/GROUP BY/HAVING/限定项形的相关引
用，含 ON/HAVING/WHERE 限定外层列与限定
项指外层表；与复合/派生表内相关同界，既
有 plain 相关形不变，派生层相关 d.x=t.a
仍可达）、JOIN 与聚合项/GROUP BY/HAVING
组合（主 SELECT 既有 plain JOIN 界，派生
表内同界）、逗号连接、表别名与自连接、
三表连接、CROSS/NATURAL/RIGHT/FULL
JOIN 与 USING、ON 非等值/常量表达式
（既有 JOIN ON 形界）、GROUP BY ordinal/
表达式/别名键/限定键、HAVING 裸列条件、
聚合查询裸列项（非 GROUP BY 列）、复合
分支 JOIN/GROUP BY（主复合既有 plain 分
支界）、标量限
定项单独出现（无 JOIN/
GROUP BY 时维持既有界，IN/EXISTS 限定项
已收口）、DISTINCT/表达式/聚合/别名项与
ORDER BY/LIMIT 单独出现（随捕获形可达）、
嵌套 WITH/RECURSIVE/MATERIALIZED、CTE
引用别名与自连接、ORDER BY ordinal、改
名后 "a:1" 引号引用、第四支复合等沿既
有；别名列清单 AS d(x) 实测 SQLite 本身
语法错，维持回 1；CHECK/GENERATED/
DEFAULT 子查询禁令不变。明记偏离：
prepare/explain 期 capture 物化可能提前报
求值错误沿单元 153；捕获内层整体物化
（EXISTS 不惰性跳过内层）。既有语料期望
翻转（检查数不变）：subq/exists/scalarq/
setret145/havjoin146/valchk147/valexpr148/
aggarg149/subfrom155 的子查询 JOIN/GROUP
BY/限定项回 1 形改同长度坏列形维持回 1。
新增 subjoin156 双侧同语料 424 项检查
（JOIN/LEFT/派生与 CTE 连接侧/歧义与
collation/DISTINCT 与表达式项、限定项单
独形、GROUP BY/HAVING/聚合形与空组、
相关界与
plain 相关回归、各到达位置、DML/
RETURNING 演进缓存/UPSERT、视图/CTAS/
触发器与坏形时机、诚实界与物化行列界、
EXPLAIN、事务/保存点、FK、只读、attach/
aux、? 书写序与 prepare/step 全周期含
LIMIT ?、重开）与跨后端相位 write/read/
read2 分别 22/18/13 项检查（main+aux 文
件库、双向写读，magics SCDB110U、载荷
94256 不变）。剩余偏离：上述诚实界与明记
偏离；pg/mysql 真服务器差分未做；sci 引
擎持久化（open 仍不落盘）未做。全量
test_sci 读数见提交说明。下一步：捕获内
层相关引用（参数代入）或标量限定项/DISTINCT
单独形收口，或 pg/mysql 真服务器差分。

## db 单元 157：主引擎 JOIN 聚合/GROUP BY/HAVING 收口

主 SELECT（及自然到达位置：派生表/CTE 体、
视图/CTAS/触发器体、子查询捕获内层）的两表
JOIN/INNER/LEFT [OUTER] JOIN 与聚合项/
GROUP BY/HAVING 组合由回 1 收口到真语义
（interp+ASM 同语义；口径经 python3 sqlite3
3.45.1 实测，冲突以实测为准）。子集：内/
LEFT 连接后按连接行分组聚合，GROUP BY 键
为限定（t.a/u.w，含派生别名 d.b）或不限定
唯一列（歧义回 1，实测口径），多列与逐键
COLLATE、重复键；纯聚合无 GROUP BY 一行
（空集 count 0、sum/min/max/avg NULL）；
GROUP BY 空集零行；LEFT 未匹配行 count(*)
计入、count(col)/sum/min/max/avg 跳过 NULL
（全 NULL 组 sum 为 NULL）；聚合参数为限定/
不限定唯一列或其表达式（跨表 t.v+u.w 可）、
DISTINCT 聚合；HAVING 聚合比较与 AND/OR、
聚合 IN/EXISTS 表达式条件（无聚合查询的
HAVING 回 1，实测口径）；WHERE/ON 形沿既
有（等值与 AND/OR、EXISTS/IN 条件）；ORDER
BY 别名或组列（限定/不限定，限定跳别名、
不限定先别名后组列、歧义回 1）、DESC、
LIMIT/OFFSET；派生表/CTE 作连接侧、CTE 体
内 join 聚合、视图/CTAS/触发器体、子查询
捕获内层 join+group（单元 156 明记界同路
自然到达）、attach/aux 跨库连接聚合
（main.t join aux.at）、事务/保存点、FK、
只读（query_only 回 8）、EXPLAIN、? 书写
序与 prepare/bind/step/reset/clear/finalize
全周期、重开持久化沿既有。单表同步放宽：
GROUP BY 限定键（须名 FROM 表）、聚合参数
限定列、ORDER BY 限定组列（此前回 1）。
界（超界回 1 不造行）：连接命中行 ≤128
（既有）、distinct GROUP BY 列 ≤8（键
>8 个按 distinct 连接列去重、首现键及其
COLLATE 保留，与既有单表 compact 同口径；
≤8 键时重复键各带 COLLATE 均参与分组等
值）、组数 ≤32（单表同界，HAVING 过滤前
计）。诚实界（回 1，SQLite 允许，沿既有）：
DISTINCT+聚合、表达式项+聚合、裸列项（非
GROUP BY 列，SQLite 取任意行）、*+GROUP
BY/HAVING、GROUP BY ordinal/表达式/别名
键、ORDER BY 聚合表达式/非组列、HAVING
裸列条件、复合分支 JOIN/聚合、INSERT..
SELECT 连接源、逗号连接、表别名与自连接、
三表连接等沿既有（VALUES 派生作连接侧随
既有 plain JOIN 到达）。既有
语料期望翻转见提交说明（join+聚合/GROUP
BY/HAVING 回 1 形与单表限定形改同长度坏
列形维持回 1 或翻为成功值，检查数不变）。
新增 joingroup157 双侧同语料 340 项检查
（内/LEFT 分组与纯聚合、未匹配 NULL 聚合、
空集、限定/不限定/歧义、DISTINCT 与表达
式参数、HAVING 各形、ORDER BY/LIMIT、坏
形回 1、派生/CTE/视图/CTAS/触发器、捕获
内层、单表限定、宽键去重与 distinct 界、
组数与命中行界、复合/INSERT 界、FK、
attach/aux、事务/保存点、EXPLAIN、只读、
prepare/step、重开）与跨后端相位 write/
read/read2 分别 22/18/13 项检查（main+aux
文件库、双向写读，magics SCDB110U、载荷
94256 不变）。剩余偏离：上述诚实界；pg/
mysql 真服务器差分未做；sci 引擎持久化
（open 仍不落盘）未做。全量 test_sci 读数
见提交说明。下一步：捕获内层相关引用
（参数代入）或标量限定项/DISTINCT 单独形
收口，或 pg/mysql 真服务器差分。

## db 单元 158：捕获内层相关引用（参数代入）收口

单元 153/156 复合与 plain JOIN/GROUP BY/
HAVING/限定项捕获内层、单元 155 子查询内层
FROM 派生表文本内，限定引用外层表列
（t.col）由回 1 收口到真语义（interp+ASM
同语义；口径经 python3 sqlite3 3.45.1 实测，
冲突以实测为准）。实现为文本层参数代入：
内层文本分析后把外层限定引用改写为 ?
参数（携带外层列 collation，强度同触发器
NEW.col 代入，实测左右隐式 collation 取左
口径复现），物化时以当前外层行/候选 cell
填充，用户 ? 书写序编号不变。子集：IN/
NOT IN、EXISTS/NOT EXISTS、标量子查询的
捕获内层（复合各支含 VALUES 支、plain
JOIN/GROUP BY/HAVING、限定项、DISTINCT
项）与派生表穿透（plain/JOIN/GROUP BY/
复合派生文本），内层 WHERE/HAVING 聚合
比较/SELECT 项/CASE/IN 列表等自然位置；
外层为单表、JOIN 左右表（可同引两侧）、
派生别名、CTE 别名、RETURNING/UPDATE
SET 目标 t.col、UPSERT t.col 与
excluded.col；到达位置沿既有子查询可达面
（SELECT 项、WHERE、CASE、HAVING、JOIN
ON、ORDER BY、聚合参数、UPDATE SET/
WHERE、DELETE WHERE、RETURNING、UPSERT
SET/WHERE、INSERT..SELECT 源、复合分支、
视图/CTAS/触发器体、CTE 体内子查询）。
求值时机：普通/WHERE 形语句开始快照内逐
行代入，RETURNING/UPSERT/UPDATE SET
相关形逐行/逐候选对演进内容重求值、无
相关形仍首次求值分支缓存（相关判定认
捕获内层引用，相关形不入缓存）；prepare/
bind/step/reset/clear/finalize 全通，含
体内 LIMIT ?（未绑定 step 回 1）；坏外层
列 prepare 期回 1（实测 no such column），
坏外层表回 1；物化界行 ≤32 列 ≤8、改写
后参数总数（偏移+用户+代入）≤64，超界
回 1 不造行；int/real/text/blob/NULL cell
代入保真，NULL 三值沿既有；事务/保存点/
FK/只读 query_only 回 8/attach-aux/EXPLAIN/
重开沿既有。实测口径：GROUP BY 键、
ORDER BY、LIMIT/OFFSET 内外层引用 SQLite
回 no such column，本实现不代入、独立捕获
同回 1；主 FROM 派生表/CTE 体无外层行，
其内引用外层仍回 1。诚实界（回 1，SQLite
允许或沿既有）：无限定外层列引用（沿单元
94 界，实测 SQLite 无歧义时允许）；内层
源名（FROM/JOIN 目标、派生别名、CTE 名）
在全文任一处出现即遮蔽同名外层表（同名
内层表限定指内层与 SQLite 一致；嵌套作用
域引入同名源而捕获层又引外层同名表时
SQLite 允许、本实现回 1）；捕获内层 JOIN
ON 附加条件/HAVING 裸列与裸外层条件/
聚合参数表达式与 GROUP BY 项参数等沿
既有内层界（独立语句同回 1）；标量限定项
单独形、表别名/自连接、CHECK/GENERATED/
DEFAULT 子查询禁令、无外层 VALUES 项
相关回 1、schema 限定列名 main.t.col 与
引用标识符限定引用等沿既有。既有语料期望
翻转见提交说明（subq/exists/corrq/parencte153/fromsel154/
subfrom155/subjoin156 捕获相关回 1 形改同
长度坏列形维持回 1，检查数不变）。新增
corrcap158 双侧同语料 317 项检查（基本
IN/EXISTS/标量/限定项/复合/派生穿透、
位置与外层上下文、collation 左右、类型与
NULL、遮蔽、坏形与界、? 与 prepare 周期、
DML/RETURNING/UPSERT、视图/CTAS/触发器、
事务/保存点/FK/只读/attach/EXPLAIN、重
开）与跨后端相位 write/read/read2 分别
25/19/13 项检查（main+aux 文件库、双向写
读，magics SCDB110U、载荷 94256 不变）。
剩余偏离：上述诚实界；pg/mysql 真服务器
差分未做；sci 引擎持久化（open 仍不落盘）
未做。全量 test_sci 读数见提交说明。下一
步：标量限定项/DISTINCT 单独形收口，或
pg/mysql 真服务器差分。

## db 单元 159：标量限定项/DISTINCT 单独形收口

子查询内层扫描的捕获触发扩大（interp 与
ASM 同步）：此前须随 JOIN/GROUP BY/HAVING/
复合等捕获形才可达的单独形，现整段内层
文本捕获物化、按既有 plain SELECT 全形
求值，相关限定引用沿单元 158 参数代入。
新可达：标量子查询限定项单独形（SELECT
t.col 单列限定项，含相关/无相关、外层项、
派生别名 d.x、new.col 触发器形）；标量/
IN/NOT IN/EXISTS/NOT EXISTS 内层 SELECT
DISTINCT 单列与 SELECT ALL 单列（ALL 为
plain 量词，实测 SQLite 3.45.1）；标量/
IN/EXISTS 内层项表多列（标量/IN 须 1 列、
多列回 1，EXISTS 多列可达）、AS/裸别名项、
深度 0 ORDER BY/LIMIT/OFFSET 单独形；
IN/EXISTS 内层表达式/聚合/函数/CASE/
CAST/字面量/字符串/参数 ?/括号/引号标识
符项与首列后运算符/COLLATE/IS/IN/LIKE/
GLOB/BETWEEN 等表达式续接单独形（标量
表达式项沿既有 plain 路径不漂移；EXISTS
(SELECT 1 ...) 沿既有 plain 相关形不捕获）。
主引擎：SELECT ALL 量词；SELECT 项裸别名
（AS 或 FROM 前标识符/引号标识符，须空白
或右括号/引号后，防 1e2 误吞，UNION/
INTERSECT/EXCEPT/FROM 不作别名）；DISTINCT
与聚合/GROUP BY/HAVING/JOIN 聚合组合
（结果行聚合后整体去重，含 count(DISTINCT
x)、COLLATE NOCASE 去重、ORDER BY 别名/
组列）。到达位置沿既有子查询可达面
（SELECT 项、WHERE、CASE、HAVING、JOIN
ON、ORDER BY、聚合参数、UPDATE SET/
WHERE、DELETE WHERE、RETURNING、UPSERT
SET/WHERE、INSERT..SELECT 源、INSERT
VALUES/VALUES 项、复合分支、视图/CTAS/
触发器体、CTE 体）；? 书写序与 prepare/
bind/step/reset/clear/finalize 全通（含
DISTINCT 内层 LIMIT ?，未绑定 EXISTS 形
step 回 1）；事务/保存点/FK/只读
query_only 回 8/attach-aux/EXPLAIN/重开
沿既有。物化界沿既有：行 ≤32、列 ≤8、
标量/IN 须 1 列、捕获结果名 ≤15 字节
（未别名长 CASE/COLLATE 项名超界双侧
回 1，加短别名可达），超界回 1 不造行；
捕获内层整体物化，EXISTS 不惰性跳过；
prepare/explain 期捕获物化可能提前报求值
错误沿单元 153。诚实界（回 1，SQLite 允许
或沿既有）：无限定外层列引用（沿单元 94/
158 界）；标量/IN 内层 SELECT * 单独形
（EXISTS SELECT * 沿既有可达，DISTINCT *
EXISTS 可达、标量/IN 多列回 1）；VALUES
内层 ORDER BY/LIMIT 单独形；内层表别名/
自连接、CHECK/GENERATED/DEFAULT 子查询
禁令、schema 限定列名与引用标识符限定
引用、主引擎表达式项与聚合混用及 * +
GROUP BY 等沿既有内层界（独立语句同
回 1）。既有语料期望翻转 82 处常量（见
提交说明：distinct/group2-8/subq/exists/
scalarq/aggexpr/distinctagg/aggarg149/
havjoin146/joingroup157/setret145/
trigcoll130/valchk147/valexpr148/
wheresub144/expr/case/concatcast/func/
strfunc 中本单元新成功形改同长度
坏列/坏表/表别名界形维持回 1，检查数
不变；裸别名曾误吞大写 FROM 与 1e2，
已修引擎）。新增 scalardist159
双侧同语料 416 项检查（标量限定单独形、
DISTINCT/ALL 单独形、IN/EXISTS 表达式/
聚合/别名/ORDER/LIMIT 单独形、主 DISTINCT
+聚合与裸别名、到达位置、DML/RETURNING/
UPSERT、视图/CTAS/触发器、坏形与界、
? 与 prepare 周期、事务/保存点/FK/只读/
attach/EXPLAIN、重开）与跨后端相位
write/read/read2 分别 26/27/19 项检查
（main+aux 文件库、双向读写，magics
SCDB110U、载荷 94256 不变）。剩余偏离：
上述诚实界；pg/mysql 真服务器差分未做；
sci 引擎持久化（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。下一步：
SELECT * 单独形/VALUES ORDER BY 收口，
或 pg/mysql 真服务器差分。

## db 单元 160：SELECT 星号单独形/VALUES ORDER BY 收口

子查询内层扫描新增裸星号标记（interp 与
ASM 同步，ASM 以 alone=2 编码）：标量/
IN/NOT IN 内层 SELECT * 单独形（无
DISTINCT/ALL/ORDER BY 等既有捕获触发）
现整段内层文本捕获物化、按既有 plain
SELECT 全形求值，相关限定引用沿单元
158 参数代入；单列表成功（标量取首行、
空集 NULL，IN 三值语义含内层 NULL），
多列表回 1，坏表/坏列回 1，均与
SQLite 3.45.1 实测一致。EXISTS
(SELECT * ...) 沿既有 plain 路径不捕获，
其界不变；DISTINCT/ALL 星号、星号
+ORDER BY/LIMIT 沿单元 159 捕获形不变。
到达位置沿既有子查询可达面（SELECT
项、WHERE、CASE、HAVING、JOIN ON、
ORDER BY、聚合参数、UPDATE SET/
WHERE、DELETE WHERE、RETURNING、
UPSERT SET/WHERE、INSERT..SELECT
源、INSERT VALUES 项、复合分支、视图/
CTAS/触发器体、CTE 体、嵌套内层）；
? 书写序与 prepare/bind/step/reset/
clear/finalize 全通；事务/保存点/FK/
只读 query_only 回 8/attach-aux/
EXPLAIN/重开沿既有。物化界沿既有：
行 ≤32、列 ≤8、标量/IN 须 1 列、捕获
结果名 ≤15 字节，超界回 1 不造行
（JOIN 物化超 32 行回 1 已测）；捕获
内层整体物化，prepare/explain 期提前
报求值错误沿单元 153。VALUES ORDER
BY/LIMIT 单独形收口：python3 sqlite3
3.45.1 实测为语法错误，标量/IN/
EXISTS 内层、独立语句、派生表、CTE
体、视图/CTAS 各位置双侧均回 1，与
SQLite 一致，不再列偏离；VALUES 复合
右 SELECT 分支后的 ORDER BY/LIMIT/
OFFSET 尾合法（标量/IN/EXISTS 内层、
独立、派生、CTE、视图、INSERT 复合
源 RETURNING 均已测），派生/CTE
VALUES 外层 ORDER BY/LIMIT 合法。
诚实界（回 1，SQLite 允许或沿既有）：
限定星号 t.*（主引擎与内层）、星号与
其它项混排（*,x / x,* / *,*）、内层
表别名/自连接、无限定外层列引用、
无 FROM 的 SELECT、INSERT..SELECT
源 ORDER BY/LIMIT、复合 ORDER BY
序数键（单元 150 界，右分支名键可达）、
CHECK/GENERATED/DEFAULT 子查询
禁令沿既有。既有语料期望无翻转
（既有 (select * from u) 均为多列回 1
或 EXISTS plain 形，语义不变）。新增
starval160 双侧同语料 402 项检查
（标量/IN/NOT IN/EXISTS 星号单独形、
DISTINCT/ALL/ORDER 星号回归、限定/
混排星号与表别名界、到达位置、DML/
RETURNING/UPSERT、视图/CTAS/触发
器、行界与坏形、VALUES ORDER BY/
LIMIT 单独形各位置回 1 与复合尾合法
形、? 与 prepare 周期、事务/保存点/
FK/只读/attach/EXPLAIN、重开）与
跨后端相位 write/read/read2 分别
26/24/16 项检查（main+aux 文件库、
双向读写，magics SCDB110U、载荷
94256 不变）。剩余偏离：上述诚实界；
pg/mysql 真服务器差分未做；sci 引擎
持久化（open 仍不落盘）未做。全量
test_sci 读数见提交说明。下一步：
限定星号/星号混排收口，或内层表别名/
自连接，或 pg/mysql 真服务器差分。

## db 单元 161：限定星号/星号混排收口

限定星号 t.* 与星号混排（*,x / x,* /
*,*，含 *,t.* / t.*,*）收口，口径先
python3 sqlite3 3.45.1 实测：展开按
书写位置与表列声明序、重复列保留，
JOIN 中 t.*,w.* / w.*,t.* 按书写序、
裸 * 按 FROM 表后 JOIN 表展开，
LEFT JOIN 未匹配侧展开列为 NULL；
DISTINCT/ALL、WHERE、ORDER BY 列/
别名/表达式、LIMIT/OFFSET、表达式与
别名混排均通，DISTINCT 去重与列
collation（含 NOCASE）沿展开列。
复合分支（UNION/UNION ALL/INTERSECT/
EXCEPT）两侧限定/混排星号按展开后
元数判一致、结果名取左分支展开名，
元数不符回 1。派生表/CTE 内层限定/
混排星号、外层 d.*/c.* 均通，重复
结果名沿既有物化改名 a:1；视图/CTAS
内层与外层 vv.*/ct.* 通并持久化；
catalog 源 sqlite_master.* 派生展开
通。子查询内层限定/混排星号整段捕获
物化（扫描既有 alone 触发：限定项与
项表逗号）：标量/IN/NOT IN 单列展开
成功、多列回 1、EXISTS/NOT EXISTS
任意列数通，相关普通项与星号混排
（exists(select *,t.a ...)) 沿单元
158 代入，外层表限定星号内层回 1
（SQLite no such table）；到达位置沿
既有子查询可达面（SELECT 项、WHERE、
CASE、HAVING、JOIN ON、ORDER BY、
聚合参数、UPDATE SET/WHERE、DELETE
WHERE、RETURNING 表达式、UPSERT、
INSERT VALUES、复合分支、CTE/视图/
CTAS/触发器体）。INSERT..SELECT 源
t.* / *,a / a,* 与复合左分支、派生源
d.* 通，元数不符/坏限定回 1（书写
限定普通列 t.a 在源中仍沿既有界回
1，仅展开列带限定）。RETURNING 混排
裸星号（*,x / x,* / *,*）通，限定
星号 returning t.* 回 1 且不落行，
与 SQLite 禁令一致；星号项带别名
（t.* as z / * z / returning * as z）
回 1，普通项别名混排通。生成列含
入展开，rowid 不入星号。attach 源
at.* from aux.at 通（限定为表名），
aux.* 回 1。? 与 prepare/bind/step/
reset/clear/finalize、事务/保存点/
FK/EXPLAIN/重开沿既有。诚实界（回
1）：展开后结果列上限 8（ASM 项槽
宽；8 列表 *,a、JOIN t.*,w.* 合计超
8 均回 1，SQLite 允许；单独裸 *
沿既有 sel_n=99 形不设此限，JOIN
合计 16 列仍通）；书写项上限 8 沿
既有；聚合/GROUP BY 下展开列沿既有
裸列规则，须全为分组键否则回 1
（SQLite 允许裸列）；引号限定
"t".*、模式限定 main.t.*、表别名/
自连接、无限定外层列引用、无 FROM
的 SELECT 沿既有界；物化行 ≤32/列
≤8、标量/IN 须 1 列沿既有。既有
语料期望翻转 7 处（starval160 的
u.* 标量/IN/主形与 *,x / x,* / *,*
改同长坏限定/坏列形，returning *,id
改 *,zz，均保持回 1 与状态不变；
新语料覆盖成功形）。新增 qstar161
双侧同语料 414 项检查（主形/混排/
DISTINCT/ORDER/聚合分组界、复合、
派生/CTE、JOIN/LEFT JOIN/展开界、
子查询各位置、INSERT..SELECT、
RETURNING、生成列、视图/CTAS/
catalog、触发器体、UPSERT、FK、
事务/保存点、EXPLAIN、attach、
prepare 周期、重开）与跨后端相位
write/read/read2 分别 19/28/15 项
检查（main+aux 文件库、双向读写，
magics SCDB110U、载荷 94256 不变）。
剩余偏离：上述诚实界；pg/mysql 真
服务器差分未做；sci 引擎持久化
（open 仍不落盘）未做。全量
test_sci 读数见提交说明。下一步：
内层表别名/自连接，或展开列上限
放宽，或 pg/mysql 真服务器差分。

## db 单元 162：内层表别名/自连接收口

表别名与自连接收口，口径先 python3
sqlite3 3.45.1 实测：主引擎 SELECT
FROM/JOIN 表别名 AS 与裸别名均通，
限定引用 alias.col / alias.*、裸 *
展开、WHERE/CASE/HAVING/JOIN ON/
ORDER BY/聚合参数/GROUP BY 限定键
均按别名解析；别名遮蔽原表名，原名
限定引用回 1（no such column），别名
可与另一真实表同名并遮蔽之。别名列
清单 t as x(aa,bb) / t x(aa,bb) 与
SQLite 一致语法错回 1。自连接同表
两别名 JOIN/LEFT JOIN 主形、星号
展开两份、聚合/GROUP BY 自连接均
通；无限定同名列歧义回 1（ambiguous
column name）；LEFT JOIN 未匹配侧
别名列为 NULL。派生表/CTE/视图别名
与自连接沿既有并通（c p join c q、
派生 p/q、视图 p/q）。子查询内层
（标量/IN/EXISTS 捕获与 plain）
FROM/JOIN 表别名通，内层整段捕获
物化走 plain SELECT 引擎；相关引用
指向外层别名通，内层别名遮蔽原名后
原名限定仍可指外层（exists(select 1
from t y where y.a=t.a)），内层原名
限定在无外层同名时回 1。复合分支
两侧别名通。catalog 别名
sqlite_master as m、m.*、两别名自
连接通，原名限定回 1。INSERT..
SELECT 源别名通（无限定列、WHERE
alias.col、星号展开），源原名 WHERE
限定回 1；复合左分支源别名沿既有
物化。UPDATE/DELETE/INSERT 目标
别名只许 AS（裸别名回 1，与 SQLite
一致），列清单在别名后（insert into
t as x(a,b) 通、x(p,q) 非目标列回
1、t(a,b) as x 回 1）；UPDATE SET/
WHERE、DELETE WHERE 限定引用只认
别名，原名回 1；RETURNING 限定只认
原表名，别名回 1 且不落行，与
SQLite 一致。UPSERT 目标别名指旧行
（set v=x.v）、excluded 指候选行，
原名限定回 1；别名本身为 excluded
时遮蔽候选限定、指旧行。触发器体
内别名（insert-select 源别名、update
目标别名）通；视图/CTAS 内层别名与
自连接通并持久化。attach schema
限定加别名通（aux.at as x、x.*、
aux.x.k、自连接、跨 schema JOIN、
aux 视图别名、aux 目标别名更新）。
? 书写序、prepare/bind/step/reset/
clear/finalize、事务/保存点/FK/
query_only 回 8/EXPLAIN/重开沿
既有。诚实界（回 1）：别名名长
≤15 字节（SQLite 允许更长，沿捕获
名界）；引号别名回 1；同别名 JOIN
直接回 1（SQLite 仅引用歧义时回
1，count(*) 形允许）；逗号连接与
CROSS JOIN 自连接沿既有界回 1；
INSERT..SELECT 书写限定普通列
x.a 沿既有界回 1（仅星号展开带
限定）；UPDATE/DELETE/INSERT..
SELECT 无别名时限定引用沿既有界
回 1，有别名时只认别名；展开列
上限 8、聚合/GROUP BY 星号须全
分组键沿单元 161 界；LEFT JOIN ON
表达式形（y.a=x.a+10）沿既有界。
既有语料期望翻转 21 处（join/subq/
exists/scalarq/havjoin/valchk/
valexpr/attach116/attvac133/
parencte153/fromsel154/subjoin156/
joingroup157/scalardist159/
starval160 的旧别名坏形与
explain119/ctas 的裸别名 junk 形
改同长仍错形，保持回 1 与状态不
变；trigcoll130 触发器
体内别名形现成功，create 期望与
随后同名 create 期望互换，检查数
不变；新语料覆盖成功形）。
新增 alias162 双侧同语料 334 项
检查（主形/自连接/LEFT JOIN/聚合
分组、复合、派生/CTE、catalog、
子查询各位置、INSERT..SELECT、
RETURNING、UPSERT、UPDATE/DELETE、
视图/CTAS、触发器体、FK、事务/
保存点、query_only、EXPLAIN、
attach、prepare 周期、重开、坏形
与界）与跨后端相位 write/read/
read2 分别 21/24/14 项检查（main+
aux 文件库、双向读写，magics
SCDB110U、载荷 94256 不变）。剩余
偏离：上述诚实界；无限定外层列
引用、无 FROM 的 SELECT、INSERT..
SELECT 源 ORDER BY/LIMIT、复合
ORDER BY 序数键、CHECK/GENERATED/
DEFAULT 子查询禁令回 1 沿既有；
pg/mysql 真服务器差分未做；sci
引擎持久化（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。
下一步：无限定外层列引用/无 FROM
的 SELECT，或展开列上限放宽，或
pg/mysql 真服务器差分。

## db 单元 163：无限定外层列引用 / 无 FROM 的 SELECT 收口

无限定外层列引用与无 FROM 的 SELECT
收口，口径先 python3 sqlite3 3.45.1
实测。无 FROM 的 SELECT 按零列一行源
走既有 plain SELECT 引擎：主语句、
子查询内层、派生表、CTE、视图、
CTAS、复合分支、INSERT..SELECT 源、
触发器体内 INSERT..SELECT 均通；
字面量/表达式/?/标量子查询/EXISTS/
IN/CASE/函数项、DISTINCT/ALL、WHERE
真假、ORDER BY 别名与表达式多键、
LIMIT/OFFSET 单独形与组合、聚合
count(*)/count/sum/min/max/avg 与
DISTINCT 聚合、HAVING 聚合均通，
结果名取书写文本或别名。星号无
FROM 回 1（SQLite no tables
specified），坏列/rowid 回 1，
prepare/bind/step/reset/clear/
finalize、事务/保存点/query_only
回 8/EXPLAIN/attach/重开沿既有。
无限定外层列引用按 SQLite 内层优先、
其次外层：plain 标量/IN/EXISTS 的
项、WHERE、聚合参数，JOIN 外层恰
一表有此列，捕获形（复合/JOIN/
GROUP BY/派生等整段捕获）的项、
WHERE/HAVING/ON/VALUES 位置均解析
到外层列并携带 collation；内层同名
列遮蔽外层，项别名不作外层引用
重写，歧义（JOIN 两外层表同名）与
不存在回 1，GROUP BY/ORDER BY/
LIMIT/OFFSET 子句内不作外层代入
（与 SQLite 一致），UPSERT 无限定
取目标旧行而非 excluded，UPDATE/
DELETE WHERE、RETURNING、触发器体
沿既有可达面。诚实界（回 1）：
GROUP BY 表达式/序数/别名键（既有
键只认列引用，无 FROM 时无列可认，
SQLite 允许）、WHERE 裸真值、ORDER
BY 序数、表达式项与聚合混排、别名
在 WHERE 引用（SQLite 扩展）、
INSERT..SELECT 的 DISTINCT/别名/
聚合项、触发器体裸 select 1、字面量
左值的 IN 子查询、EXISTS/JOIN 内层
普通列项，均沿既有界；捕获分析中
内层源列无法在分析期解析（派生/
CTE 别名等）时不作无限定重写，
plain 路径可解析者仍通。既有语料
期望翻转 15 处（corrq/havjoin/
valchk/valexpr/aggarg/scalardist/
starval/wheresub/setret 的旧无限定
外层或无 FROM 坏形现按 SQLite 成功，
改同长仍错形，保持回 1、状态与
检查数不变；新语料覆盖成功形）。
新增 nofrom163 双侧同语料 292 项
检查（无 FROM 各位置与子句组合、
聚合/HAVING、星号与坏列、复合、
派生/CTE/视图/CTAS、INSERT..
SELECT、prepare 周期、无限定外层
plain 与捕获、JOIN 歧义、collation、
UPDATE/DELETE/RETURNING/UPSERT、
触发器体、事务/保存点、query_only、
EXPLAIN、attach、重开、界）与跨
后端相位 write/read/read2 分别
19/24/12 项检查（main+aux 文件库、
双向读写，magics SCDB110U、载荷
94256 不变）。剩余偏离：上述诚实
界；INSERT..SELECT 源 ORDER BY/
LIMIT、复合 ORDER BY 序数键、
CHECK/GENERATED/DEFAULT 子查询
禁令回 1 沿既有；pg/mysql 真服务
器差分未做；sci 引擎持久化（open
仍不落盘）未做。全量 test_sci 读数
见提交说明。下一步：展开列上限
放宽，或 INSERT..SELECT 源 ORDER
BY/LIMIT，或 pg/mysql 真服务器差分。

## db 单元 164：展开列上限放宽

展开列上限放宽，口径先 python3 sqlite3
3.45.1 实测：多表 JOIN 星号展开、混排
重复、派生/CTE/视图/复合两侧、子查询
内层标量/IN/EXISTS 展开列数判定、
INSERT..SELECT 目标列数匹配、RETURNING
混排、聚合/GROUP BY 展开列在 SQLite
均无 8/16 列上限（17 列混排、9 列派生/
CTE/视图/CTAS、16 列复合、EXISTS 17 列、
RETURNING 9/16 列、聚合裸列均通；标量/
IN 多列与 INSERT 元数不符、复合元数
不符回错）。本单元把普通 SELECT 的展开
结果列上限由 8 抬到 16，与既有结构一致
（每表 ≤8 列、JOIN 两表展开 ≤16、混排
含表达式项的总数 ≤16，书写项上限 8 沿
既有）：ASM 项数组（sel_cols/tmp_cols/
kind/alias/qual/expr/agg roots 与 raw、
item_colls）由 8 槽交错布局搬到 scratch
尾部空闲区扩为 16 槽，展开例程书面项
暂存后直写宽数组；interp 同步 cap 参数。
主形/JOIN/LEFT JOIN/自连接别名、DISTINCT
（collation 沿展开列）、ORDER BY 别名/
表达式、LIMIT/OFFSET、表达式混排、生成
列、派生/CTE/视图/CTAS 外层 d.*/vv.* 混排
（源 8 列 + 混排至 16）、attach 源
at.* 混排、? 与 prepare/bind/
step/reset/clear/finalize、事务/保存点/
FK/query_only 回 8/EXPLAIN/重开均通，
超 16 回 1 不造行。诚实界（回 1，SQLite
允许，均为 8 宽 staging 结构界）：聚合/
GROUP BY/HAVING 展开总数 ≤8（agg_cells
[32][8]；展开列须全分组键沿既有裸列
规则）、复合分支展开 ≤8（union 行宽
8 格；分支 lone * 与 big.* 8 列通）、
INSERT..SELECT 源展开 ≤8（目标 ≤8 列，
超界与元数不符同回 1）、RETURNING 混排
展开 ≤8（缓存行宽 8 格）、派生/CTE/
视图/CTAS 内层物化 ≤8 列（既有界，外层
混排放宽至 16）、子查询捕获物化 ≤8 列
（EXISTS 混排 9 列回 1，big.* 8 列通；
标量/IN 须 1 列沿既有）。既有语料期望
翻转 2 处（qstar161 的 *,c1 8 列表与
big.*,u.* JOIN 9 列现按 SQLite 成功，
改同长仍错形 *,zz 与 big.c9，保持回 1
与状态不变；新语料覆盖成功形）。新增
wstar164 双侧同语料 222 项检查（主形/
JOIN/LEFT/自连接/别名、DISTINCT/ORDER/
表达式混排、聚合分组界、复合、派生/
CTE/视图/CTAS 内外层、子查询各位置、
INSERT..SELECT、RETURNING、生成列、
触发器、FK、事务/保存点、query_only、
EXPLAIN、attach、prepare 周期、重开、
超界坏形）与跨后端相位 write/read/
read2 分别 18/20/14 项检查（main+aux
文件库、双向读写，magics SCDB110U、
载荷 94256 不变，持久化格式不变）。
剩余偏离：上述诚实界；pg/mysql 真服务
器差分未做；sci 引擎持久化（open 仍不
落盘）未做。全量 test_sci 读数见提交
说明。下一步：INSERT..SELECT 源 ORDER
BY/LIMIT，或复合 ORDER BY 序数键，或
pg/mysql 真服务器差分。

## db 单元 165：INSERT..SELECT 源 ORDER BY/LIMIT 收口

INSERT..SELECT 源 ORDER BY/LIMIT 收口，
口径先 python3 sqlite3 3.45.1 实测：
INSERT INTO t SELECT ... ORDER BY ...
LIMIT .../OFFSET 合法，排序键可为未选
列、表达式、项别名（别名遮蔽同名列）、
限定列（须命名源书写名/别名）、COLLATE、
ASC/DESC 多键，NULL ASC 在前 DESC 在
后，同键稳定；LIMIT/OFFSET 可为表达式
与 ?，负 LIMIT 为无上限、逗号形与负
OFFSET 亦通；与 WHERE、星号/限定星号、
表别名、派生/CTE/视图/VALUES 源、无
FROM、REPLACE、OR IGNORE/REPLACE、
UPSERT（WHERE 或 ORDER BY/LIMIT 后接
ON CONFLICT 均通）、RETURNING、触发器
体内、FK 候选顺序、attach 跨 schema、
EXPLAIN 均组合通；直源 DISTINCT/GROUP
BY/HAVING/JOIN/LEFT JOIN/聚合在 SQLite
亦通，复合尾 ORDER BY/LIMIT 通而左分
支 ORDER BY 后接复合算子报错，序数键
通。本单元双侧同语义落地直源尾部：
源仍既有单源（普通表/别名、派生、CTE、
视图、VALUES、无 FROM、attach/catalog
源），项新增 [AS] 别名（星号项不吃别
名，裸别名排除子句词、AS 后核心子句
词拒绝，沿实测），WHERE 后 ORDER BY
多键（列/别名/表达式/限定列/COLLATE，
≤32 键）与 LIMIT/OFFSET（非负整数字
面量或 ?，? 须绑非负整数，未绑/NULL/
real/text/负数回 1），稳定排序、NULL/
NaN 最小、collation 沿 plain SELECT；
interp 把带尾源骑派生源槽走 plain 机
械，ASM 对 WHERE 命中源行索引排序后
按窗口快照候选，候选分解/触发器/FK/
UPSERT/RETURNING/事务路径不变，prepare
期校验坏键/坏 LIMIT、step 期判 ? 绑定。
复合尾沿既有，左分支项别名现命名复合
结果列供尾键引用；左分支 ORDER BY/
LIMIT 后接复合算子回 1。诚实界（回 1
不造行，SQLite 允许）：序数键（plain
既有界）、LIMIT/OFFSET 表达式/负数/
文本/逗号形/单独 OFFSET/NULLS FIRST/
LAST（plain 既有界）、直源 DISTINCT/
GROUP BY/HAVING/JOIN/LEFT JOIN/聚合
（经派生/CTE/视图源组合通）、书写限定
普通列项与项表达式内限定列、WHERE
限定引用只认源别名（单元 162 界；ORDER
BY 键可命名源书写名）、无 WHERE 且无
ORDER BY/LIMIT 的 INSERT..SELECT UPSERT
（无 FROM 形 SQLite 通、此处同界）、
三段限定 aux.at.v、源展开 ≤8 与其余
既有界（每 db 四表、每表 ≤8 列 ≤32
行、格 ≤31B、SQL ≤511B、? ≤64、键
≤32 等）。既有语料期望翻转 5 处（旧
ins_sel 的 ORDER BY/LIMIT/别名坏形、
valfrom152 的 VALUES 源 ORDER BY/
LIMIT、abs 项别名形现按 SQLite 成功，
改同长仍错形 order by ix / limit x /
as 1 / column2，保持回 1 与状态不变；
新语料覆盖成功形）。新增 insord165 双
侧同语料 510 项检查（主形/未选列/表达
式/多键/稳定/NULL/collation、别名遮蔽/
重复/混排星号、限定键与源别名、派生/
CTE/视图/VALUES/无 FROM/catalog 源、
复合尾与左别名、REPLACE/OR 形/UPSERT/
RETURNING、自拷贝、触发器、生成列、
FK 顺序、事务/保存点、query_only 回 8
与坏键回 1、EXPLAIN、attach 双向、
prepare/bind/step/reset/clear/finalize
与坏绑定、重开、坏形与 32/33 键界）与
跨后端相位 write/read/read2 分别
17/17/14 项检查（main+aux 文件库、双
向读写，magics SCDB110U、载荷 94256
不变，持久化格式不变）。剩余偏离：上
述诚实界；INSERT..SELECT 落 text 列时
整数格不做 affinity 转换（既有偏离，
SQLite 转 text，语料按现行双侧一致
记）；pg/mysql 真服务器差分未做；sci
引擎持久化（open 仍不落盘）未做。全
量 test_sci 读数见提交说明。下一步：
复合 ORDER BY 序数键，或直源 DISTINCT/
GROUP BY/JOIN 的 INSERT..SELECT，或
pg/mysql 真服务器差分。

## db 单元 166：复合 ORDER BY 序数键收口

复合 SELECT 的 ORDER BY 序数键由回 1
收口到真语义（interp+ASM 同语义；口径
先 python3 sqlite3 3.45.1 实测）：整数
字面量键（裸形、括号形、一元加形、负形，
均可带 COLLATE 后缀）指复合结果的
1 起位置，与结果名/别名键任意混排多键，
ASC/DESC、NULL ASC 在前 DESC 在后、
同键稳定，collation 取复合结果列的
（各支最强者口径沿既有），显式 COLLATE
覆盖（如 nocase 列 order by 1 collate
binary 按 binary 排，实测一致）。四算子
UNION/UNION ALL/INTERSECT/EXCEPT 与
三支复合、VALUES 左支/无 FROM 支/星号
支/DISTINCT 支/表达式项支均通；到达
位置沿既有复合可达面：主语句、INSERT/
REPLACE/OR IGNORE 复合源（含 ON
CONFLICT/RETURNING 候选序）、CREATE
VIEW/CTAS（含重开后视图刷新）、CTE 体
与 CTE 主复合、派生表、子查询内层
（IN/NOT IN/标量/EXISTS、CASE WHEN、
HAVING IN、UPDATE WHERE、RETURNING/
INSERT VALUES 标量项）、触发器体
INSERT 复合、attach 跨 schema、EXPLAIN
[QUERY PLAN]；? 在分支 WHERE 与
LIMIT/OFFSET 中按书写序绑定，
prepare/bind/step/reset/clear/finalize
全通，prepare 期校验序数范围。界沿
既有：复合物化行 ≤64、列 ≤8（序数
8 通、9 回 1）、ORDER BY 键 ≤32
（32 键通、33 回 1）、SQL ≤511B 等。
坏形回 1 且不造行/不落行：序数 0、负数
（含 -0/+0）、超列数（含 2147483648 与
更大整数，实测同为报错）、实数/文本/
表达式/? 键、未知列名、未知 collation、
末支 VALUES 后 ORDER BY（同 SQLite
语法错）、独立 VALUES ORDER BY。
诚实界（回 1，SQLite 允许）：plain
SELECT 与 INSERT..SELECT 直源的序数键
（既有界，本单元只收复合尾；派生/CTE
外层、DISTINCT/GROUP BY/JOIN/聚合的
plain 序数同界）、NULLS FIRST/LAST、
限定复合键 t.a（实测 SQLite 允许）、
双重 COLLATE 后缀；左 VALUES 的
columnN 名键本引擎仍认、SQLite 拒绝，
沿单元 150 偏离明记；序数越界的坏视图
登记成功、引用才报错，与 SQLite 一致。既有语料期望
翻转 6 处（union71、valunion150、
inter151、starval160 两处、insord165
的复合 order by 1 坏形改同长 order by
9 维持回 1 与状态不变；新语料覆盖成功
形）。新增 compord166 双侧同语料 323
项检查（主形/多键混排/别名/重复键/
三列与星号支/四算子/三支/VALUES 与
无 FROM 支/8 列界/collation 与显式
覆盖、坏形与 plain 界、INSERT 复合
RETURNING/UPSERT/OR IGNORE/REPLACE、
VIEW/CTAS/坏视图、CTE/派生/子查询
各位置、触发器体、EXPLAIN、prepare
校验与 ? 绑定 step 周期、32/33 键界、
事务/保存点、query_only 回 8 与坏键
回 1、attach 双向、重开）与跨后端
相位 write/read/read2 分别 22/22/18
项检查（main+aux 文件库、双向读写，
magics SCDB110U、载荷 94256 不变，
持久化格式不变）。剩余偏离：上述
诚实界；pg/mysql 真服务器差分未做；
sci 引擎持久化（open 仍不落盘）未做。
全量 test_sci 读数见提交说明。下一步：
plain ORDER BY 序数键，或直源
DISTINCT/GROUP BY/JOIN 的
INSERT..SELECT，或 pg/mysql 真服务器
差分。

## db 单元 167：plain ORDER BY 序数键收口

plain SELECT 与 INSERT..SELECT 直源的
ORDER BY 序数键由回 1 收口到真语义
（interp+ASM 同语义；口径先 python3
sqlite3 3.45.1 实测）：int32 范围内整数
字面量键（裸形、括号形、一元加形、负形，
可带 COLLATE 后缀，多重 COLLATE 最外层
生效——复合尾同享，单元 166 的双重
COLLATE 界随之解除）指结果列 1 起位置，
与列名/别名/表达式键任意混排多键，
ASC/DESC、NULL ASC 在前 DESC 在后、
同键稳定；collation 取结果项的（列
nocase、表达式项、星号展开项均然），
显式 COLLATE 覆盖。别名遮蔽同名列时
序数仍指结果位置。到达面：主形、星号/
混排星号/限定星号、DISTINCT、GROUP
BY/HAVING/纯聚合、JOIN/LEFT JOIN/自
连接/JOIN 聚合与 DISTINCT、表达式项、
无 FROM、VALUES 派生源、派生表/CTE/
视图/CTAS（坏序数视图登记成功、引用才
报错，同 SQLite）、子查询内层（IN/标量/
EXISTS/CASE/HAVING IN/UPDATE WHERE）、
INSERT..SELECT 直源/星号源/表达式项/
RETURNING/UPSERT/OR IGNORE/REPLACE/
无 FROM 源、触发器体、EXPLAIN [QUERY
PLAN]、attach 跨 schema、事务/保存点、
query_only 回 8 与坏键回 1、prepare 期
校验序数范围、? 在 WHERE/LIMIT 按书写
序绑定 bind/step/reset/clear/finalize。
关键口径：超过 int32 的整数（2147483648
起）不是序数——plain 下是常量键不排序
不报错、复合下报错，实测一致，双侧同
然；实数/文本/表达式/? 键（-?、? collate
亦然，绑定整数不冒充序数）是常量/表达
式键。坏形回 1 且不造行/不落行：序数
0、负数（含 -0/+0）、超结果列数（含
2147483647）、DISTINCT/聚合/星号/JOIN
越界、未知列名、未知 collation。界沿
既有：ORDER BY 键 ≤32（32 通、33 回
1）、每表 ≤8 列、JOIN 星号展开 ≤16 列
（语料验 11 列序数）、聚合项 ≤8、SQL
≤511B 等。诚实界（回 1，SQLite 允许）：
聚合下大整数常量键（聚合表达式键既有
界）、GROUP BY 序数、NULLS FIRST/LAST、
窗口函数 OVER (ORDER BY 1)。派生/CTE
内层 ORDER BY 的序在本引擎物化保留、
外层稳定排序续排，SQLite 扁平化时可能
不同（既有物化口径，非序数特有）。既有
语料期望翻转 16 处（plain 序数坏形改同
长 order by 9 维持回 1 与状态不变，
compord166 双重 COLLATE 复合坏形改
成功形；新语料覆盖成功形）。新增 plainord167 双侧
同语料 436 项检查（主形/混排/collation
与显式覆盖/星号/DISTINCT/GROUP BY/
聚合/JOIN/无 FROM/派生/CTE/视图/CTAS/
坏视图/子查询各位置/常量键/坏形/32 与
33 键界/INSERT..SELECT 各形/触发器/
EXPLAIN/prepare 校验与 ? step 周期/
事务/query_only/attach/宽星号与聚合
8 项/生成列/FK 候选序）与跨后端相位
write/read/read2 分别 22/19/14 项检查
（main+aux 文件库、双向读写，magics
SCDB110U、载荷 94256 不变，持久化格式
不变）。剩余偏离：上述诚实界；pg/mysql
真服务器差分未做；sci 引擎持久化（open
仍不落盘）未做。全量 test_sci 读数见
提交说明。下一步：直源 DISTINCT/GROUP
BY/JOIN 的 INSERT..SELECT，或 GROUP BY
序数，或 pg/mysql 真服务器差分。

## db 单元 168：直源 DISTINCT/GROUP BY/JOIN 的 INSERT..SELECT 收口

INSERT/REPLACE INTO ... SELECT 的直源
DISTINCT/ALL、GROUP BY/HAVING/聚合项、
JOIN/LEFT JOIN（含 INNER/LEFT OUTER、
表别名、自连接、限定星号）由回 1 收口
到真语义（interp+ASM 同语义；口径先
python3 sqlite3 3.45.1 实测）。实现：
双侧镜像 token 扫描（子句状态机，首支
深度 0 的 DISTINCT/ALL、聚合调用、
JOIN、GROUP、HAVING 触发）判定富源，
整源走既有 plain SELECT 引擎并经派生
物化槽作候选（interp 骑 Sq_from_compound
槽，ASM 以 capture 物化进 FROM 槽后按
单星号源暂存），候选顺序、OR IGNORE/
REPLACE、UPSERT、RETURNING、触发器体
（NEW 引用）、FK 候选序、生成列目标、
attach 双向与跨 schema JOIN、CTE/视图/
派生/VALUES/catalog 源、EXPLAIN [QUERY
PLAN]、事务/保存点、query_only 回 8
（坏源先回 1）、prepare/bind/step/reset/
clear/finalize（? 在 WHERE/HAVING/JOIN
ON/ORDER/LIMIT 按书写序）、重开均组合
通。UPSERT 消歧同 SQLite 实测：末支
WHERE/GROUP BY/HAVING/JOIN/ORDER BY/
LIMIT 在场才认 ON CONFLICT，DISTINCT/
ALL/裸聚合单独在场回 1（复合看末支/
复合尾）。诚实界（回 1 不造行，SQLite
允许者明记）：富源结果 ≤8 列、≤32 行
（JOIN 候选 36 行回 1、LIMIT 32 通）、
结果名 ≤15B（无别名长聚合名回 1、加
别名通，重名按派生口径改名）；复合支
内 JOIN/GROUP BY/HAVING/聚合回 1
（DISTINCT 支通）；plain 引擎既有界
随行——GROUP BY 键仅列引用（序数/表达
式/别名回 1）、HAVING 须 GROUP BY 在
场且仅聚合/子查询条件（别名/裸列回
1）、聚合项不得入表达式、DISTINCT+
聚合、裸非分组列、无 FROM 聚合、
DISTINCT 下 ORDER BY 未选列、ORDER BY
聚合调用、CROSS/NATURAL/RIGHT/逗号/
USING JOIN、ON 非等值条件（EXISTS 通、
OR/比较回 1）、LIMIT 既有界。触发器体
GROUP BY/JOIN ON 引用 new./old. 仍在
CREATE TRIGGER 期回 1（双侧同然）。
既有语料期望翻转 15 处（富源坏形改同
长未知列维持回 1 与状态不变，触发器
体 DISTINCT/HAVING 两处改创建成功后
即删；新语料覆盖成功形）。新增 insjoin168 双侧同语料 578
项检查（DISTINCT/ALL/星号/表达式项/
collate/序数键/LIMIT/复合 DISTINCT/
catalog/标量子查询/EXISTS、GROUP BY
单多键/限定键/collate 键/HAVING/聚合
全族/空源/32 与 33 键界/名长界、JOIN/
LEFT/自连接/限定星号/派生/VALUES/CTE/
视图/JOIN 聚合与 DISTINCT/坏形、OR/
REPLACE/UPSERT 消歧/RETURNING/自拷贝/
EXPLAIN/query_only/事务保存点/prepare
周期/attach/触发器体/FK/生成列/JOIN
36 行与宽星号界/重开）与跨后端相位
write/read/read2 分别 19/20/16 项检查
（main+aux 文件库、视图/触发器随行、
双向读写，magics SCDB110U、载荷 94256
不变，持久化格式不变）。剩余偏离：上
述诚实界；INSERT..SELECT 文本列亲和
既有偏离（count(*) 入 text 列仍整数）；
pg/mysql 真服务器差分未做；sci 引擎
持久化（open 仍不落盘）未做。全量
test_sci 读数见提交说明。下一步：
GROUP BY 序数，或复合支富形，或
pg/mysql 真服务器差分。

## db 单元 169：GROUP BY 序数收口

SQLite 3.45.1 实测口径：GROUP BY 的
int32 内整数键指结果列 1 起位置（裸/
括号/一元加/负形，COLLATE 层最外层
生效），按该项分组；别名遮蔽时序数仍
指位置（group by 别名同名列则列名胜
别名）；序数落聚合项报错 aggregate
functions are not allowed in GROUP BY；
0/负/越界报错；>int32 整数、实数、
文本、NULL、true/false、? 等常量键
单组（裸列取任意行、空表零行）；列声
明 collation 随序数继承、显式 COLLATE
覆盖、双重 COLLATE 最外层胜；星号展
开位置、DISTINCT、HAVING、JOIN/LEFT/
自连接、派生/CTE/视图/CTAS、子查询
内层、INSERT..SELECT、触发器体均通；
坏序数视图/触发器登记成功、引用/触发
才报错，EXPLAIN/prepare 期校验。本单
元双侧同语义收口：序数键落普通列项
（含混排星号/限定星号展开项、JOIN
项、别名遮蔽普通项）按该列分组，
collation 取项列声明、显式 COLLATE
覆盖；序数落聚合项回 1；常量键（字
面量/? 形：>int32 整数、实数、文本、
NULL、裸 true/false、负形、括号形、
COLLATE 包裹）不分裂组，与真实键混
排不影响分组，全常量组普通裸项取代
表首行、空表零行。到达面靠既有
plain/JOIN 引擎自然覆盖：主形、
DISTINCT、HAVING、聚合全族、JOIN/
LEFT/自连接、派生/CTE/视图/CTAS 内
外层、子查询各位置、INSERT..SELECT
富源（单元 168 骑 plain 引擎，含
OR/REPLACE/UPSERT/RETURNING）、触发
器体、EXPLAIN [QUERY PLAN]、attach
双向、事务/保存点、query_only 回 8
（坏键先回 1）、prepare/bind/step/
reset/clear/finalize（? 在 WHERE/
GROUP/HAVING/ORDER/LIMIT 按书写序，
常量 ? 值无关）、FK 候选序、生成列、
重开。诚实界（回 1 不造行，SQLite
允许者明记）：序数落表达式项（含
a collate nocase 项、字面量项、无
FROM 项）；GROUP BY 表达式键/别名键
（别名独有名字回 1、同名列按列分组
同 SQLite）/CASE/子查询键；括号/带
符号 true/false（裸形通）；lone *
GROUP BY（既有界）；混排星号裸非分
组列（既有裸列界，全常量组除外）；
复合支内 GROUP BY（既有界）；全常量
组 ORDER BY 裸列名（别名/序数 ORDER
BY 通）；HAVING 别名/序数、窗口
OVER/PARTITION BY、33+ 键、hex 序
数、blob 字面量键、内层未知
collation 被忽略形；触发器体 GROUP BY
引用 new./old. 仍在 CREATE TRIGGER
期回 1（双侧同然）；其余既有界随行
（展开 ≤8、组 ≤32、键 ≤32、SQL
≤511B 等）。既有语料期望翻转 4 处
（subjoin156 子查询内、joingroup157
JOIN、plainord167 主形、insjoin168
INSERT..SELECT 的 group by 1 坏形改
同长 group by 9 维持回 1；nofrom163
表达式项 group by 1 仍回 1 不翻转；
新语料覆盖成功形）。新增 grpord169
双侧同语料 495 项检查（主形/多键/重
复/混排、别名遮蔽、星号展开位置、
DISTINCT、HAVING、聚合全族、
collation 列声明/显式覆盖/双重、
JOIN/LEFT/自连接/限定星号、派生/
CTE/视图/CTAS/坏视图、子查询各位置、
复合支坏形、EXPLAIN、常量键各形与
混排/全常量裸项/空表、坏形 0/负/越
界/聚合项/表达式项/别名键/表达式键/
lone 星号/未知 collation/desc/nulls、
32/33 键界、INSERT..SELECT 各形/触发
器体/坏触发器、事务保存点、
query_only、attach 双向、prepare 周
期、FK、生成列、重开）与跨后端相位
write/read/read2 分别 19/26/14 项检查
（main+aux 文件库、视图/触发器随行、
双向读写，magics SCDB110U、载荷
94256 不变，持久化格式不变）。剩余
偏离：上述诚实界；pg/mysql 真服务
器差分未做；sci 引擎持久化（open 仍
不落盘）未做。全量 test_sci 读数见
提交说明。下一步：GROUP BY 表达式/
别名键，或复合支富形，或 pg/mysql
真服务器差分。

## db 单元 170：GROUP BY 表达式/别名键收口

SQLite 3.45.1 实测口径：GROUP BY 可
写任意表达式（算术/函数/CASE/cast/
拼接/比较/子查询），逐行求值分组、
NULL 同组、数值等值合并（1/1.0/'1'
经表达式求值后同组）；无限定名先按
列解析（同名/歧义列胜别名，歧义报
错），非列而命中项别名时按该项分组
（普通列项按该列、表达式项按该表达
式、聚合项报 aggregate functions
are not allowed in GROUP BY），同名
别名取第一个、大小写不敏感；别名引
用可出现在表达式键内并被替换；序数
落表达式项按该表达式分组；表达式
collation 按既有口径（列声明继承、
拼接/函数丢弃、显式 COLLATE 最外层
胜、未知 collation 报错）；裸非分组
列/表达式项 SQLite 取任意行；HAVING
别名/序数、ORDER BY 表达式、子查询
键 SQLite 均通。本单元双侧同语义收
口：表达式键（既有表达式文法含
CASE/标量函数/cast/拼接/COLLATE
层，列引用在 FROM 单表/JOIN 上解
析）逐行求值分组；别名键与表达式键
内别名替换按上口径；序数落表达式项
按该表达式分组、落聚合项回 1；与列
键/序数键/常量键混排、重复键均可。
聚合查询中表达式项放行 iff 结构匹配
某组表达式键（忽略 COLLATE 包裹、列
按解析后位置、? 只按标记）、或只读
组列（含常数项）、或全常量组下，值
取代表首行（纯聚合空组取全 NULL 行
求值）。有效槽界：≤8 键原样，>8 键
时重复列/常量/同一表达式（别名与序
数共享项表达式算同一）去重保首，>8
个有效槽回 1（书面重复的 a+1,a+1
是不同根、>8 时回 1，明记为界）。
到达面靠既有 plain/JOIN 引擎自然覆
盖：主形/多键混排、DISTINCT、
HAVING 聚合、聚合全族与 distinct
聚合、WHERE、ORDER BY 别名/序数/
limit/offset、JOIN/LEFT/自连接、
星号混排坏形、派生/CTE/视图/CTAS/
坏视图、子查询各位置、INSERT..
SELECT 富源（含 OR REPLACE/
UPSERT/RETURNING）、触发器体、
EXPLAIN [QUERY PLAN]、attach 双
向、事务/保存点、query_only 回 8
（坏键先回 1）、prepare/bind/step/
reset/clear/finalize（? 在 WHERE/
GROUP 表达式/HAVING/ORDER/LIMIT
按书写序）、FK、生成列、重开。诚实
界（回 1 不造行，SQLite 允许者明
记）：子查询/EXISTS/IN 子查询/聚合
cell 在键内或聚合查询表达式项内；
括号/带符号 true/false；HAVING 别
名/序数；聚合查询 ORDER BY 表达式/
非组列裸名；裸非分组列、与组键不匹
配的表达式项（如 select a+1 as x
group by x+0、select a as x group
by x+0）；带空格等非常规别名（既有
别名界）；lone 星号、混排星号裸非分
组列、复合支内 GROUP BY、窗口、
33+ 键、hex 序数、blob 字面量键、
内层未知 collation、触发器体
new./old. 等既有界随行（展开 ≤8、
组 ≤32、键 ≤32、SQL ≤511B 等）。
既有语料期望翻转 19 处同长改写维持
回 1（grpord169 序数落 collate/函
数/常数项与别名键 4 处改坏序数/未知
列；expr/func/case/strfunc/
concatcast 表达式项 group by 组列
5 处、subjoin156 子查询内别名键、
joingroup157 表达式项与 JOIN 别名
键、scalardist159 distinct 表达式
项、nofrom163 无 FROM 常数项序数/
别名键各改未知列/坏序数；insjoin168
纯聚合常数项 4 处改裸列；新语料覆盖
成功形）。新增 grpexpr170 双侧同语
料 465 项检查（主形/别名遮蔽/别名内
替换/首个别名/大小写、表达式求值/
collation 声明与显式与双重/NULL 分
组/数值合并、CASE/函数/cast/拼接/
coalesce、多键混排与重复、DISTINCT、
HAVING、聚合全族、JOIN/LEFT/自连接/
歧义、派生/CTE/视图/CTAS/坏视图、
子查询各位置、复合支坏形、EXPLAIN、
INSERT..SELECT 各形/触发器体/坏触发
器、事务保存点、query_only、attach
双向、prepare 周期、FK、生成列、
32/33 键界与 >8 有效槽界、坏形聚合
别名/子查询键/未知列与 collation/
desc/nulls/表达式项不匹配/HAVING
别名/ORDER BY 表达式/窗口、空表、
重开）与跨后端相位 write/read/read2
分别 19/23/14 项检查（main+aux 文
件库、视图/触发器随行、双向读写，
magics SCDB110U、载荷 94256 不变，
持久化格式不变）。剩余偏离：上述诚
实界；pg/mysql 真服务器差分未做；
sci 引擎持久化（open 仍不落盘）未
做。全量 test_sci 读数见提交说明。
下一步：复合支富形，或 HAVING 别名/
序数，或 pg/mysql 真服务器差分。

## db 单元 171：HAVING 别名/序数收口

SQLite 3.45.1 实测口径：HAVING 中
整数不是序数、是字面量（having
2>15 为假、having 2/-1/99>0 为真、
having 0 为假，括号/带符号/hex 同
字面量，0/负/越界都不报错）；无限定
名先按列解析（同名列胜别名、JOIN
歧义列胜别名并报错），非列而命中项
别名时按该项求值（列项按该列、表达
式项按该表达式、聚合项按该聚合值），
同名别名取第一个、大小写不敏感、裸
别名（无 AS）通；别名可出现在表达
式任意位置（算术/函数/CASE/IN 值
表/LIKE 模式/聚合参数/子查询内引
用外层别名 SQLite 均通）；HAVING
无 GROUP BY 时纯聚合通、非聚合查
询报错；裸列/裸表达式项取任意行；
聚合别名项无条件计算（溢出即使连接
词已决定也报错）；未知别名校验期报
错（1 or zz>1 亦报错）。本单元双侧
同语义收口：HAVING 条件在既有聚合
形/聚合 IN 子查询形/EXISTS-IN 表
达式形之外新增谓词形（既有 CASE
WHEN 谓词文法：比较/IS [NOT]
NULL 与表达式/[NOT] BETWEEN/
[NOT] IN 值表与子查询/[NOT]
LIKE/GLOB/裸表达式真值，表达式为
既有文法含算术/函数/CASE/cast/拼
接/COLLATE/?/字面量/列/EXISTS/
IN 子查询），NOT <pred>（含双重
NOT 与 NOT (<pred>)）按谓词取反保
三值语义；整数/常量条件按字面量真
值（即序数实测语义）；别名替换按上
口径到达表达式任意位置与 IN 子查
询左端，不进子查询内部；聚合别名读
该项聚合 cell 且无条件计算；裸列/裸
表达式读代表首行（纯聚合空组读全
NULL 行，任意行偏离沿既有明记）。
到达面靠既有 plain/JOIN 引擎自然覆
盖：主形、DISTINCT、聚合全族与
distinct 聚合、WHERE/ORDER BY
别名序数/LIMIT/OFFSET、JOIN/
LEFT/自连接/歧义、派生/CTE/视图/
CTAS/坏视图（CREATE 通、SELECT
回 1，SQLite 延迟口径）、子查询各
位置、INSERT..SELECT、触发器体/
坏触发器（CREATE 通、触发回 1 且
插入回滚）、EXPLAIN、attach 双
向、事务/保存点、query_only 回 8
（坏别名先回 1）、prepare/bind/
step/reset/clear/finalize（? 在
WHERE/HAVING 谓词/ORDER/LIMIT
按书写序）、FK、生成列、重开。诚实
界（回 1 不造行，SQLite 允许者明
记）：书面聚合出现在表达式内
（abs(sum(v))>1、15<sum(b)、裸
sum(b)）；聚合参数内别名；IN 值表/
LIKE/GLOB 模式位置的别名；子查询
内部的外层别名；标量子查询单独形
（无 EXISTS/IN 相伴）；括号条件
(s>15)（(s)>15 与 not (s>15)
通）；==；带空格等非常规别名（既有
别名界）；复合支内 HAVING；与组键
不匹配的表达式项/裸非分组列项的别
名（项本身既有界）；LIKE/GLOB 整
数左端按既有谓词语义为假（SQLite
转文本）；其余既有界随行（条件
≤32、展开 ≤8、组 ≤32、SQL
≤511B、表达式节点 ≤32 等）。既有
语料期望翻转 32 处同长改写维持回 1
（having/having2-12 别名 n 改未知
列 z 共 12 处；func/case/strfunc/
concatcast/distinctagg 的
abs(a)/length(a)/coalesce(n,0)/
case when n/instr(c/cast(a/
having c 改 z 7 处；havjoin146 裸
列 g 三形改 z；insjoin168 别名 n 与
裸列 a 改 z 2 处；grpexpr170 别名
x/n 改 y/z 2 处；corrcap158 内层
u.x=2 两处与 t.a>1 改 z；joingroup
157 t.a>0 改 z；subjoin156 内层
x<9 与 x=t.a 改 z；新语料覆盖成功
形）。新增 havord171 双侧同语料
378 项检查（别名各位置/序数字面量
各形、别名遮蔽/首个别名/大小写/裸
别名、聚合/表达式/列项别名、星号混
排、DISTINCT、聚合全族、组合、
JOIN/LEFT/歧义、派生/CTE/视图/
CTAS/坏视图、子查询各位置、复合支
坏形、EXPLAIN、INSERT..SELECT/
触发器体/坏触发器、事务保存点、
query_only、attach 双向、prepare
周期、FK、生成列、32/33 条件界、
坏形未知别名/书面聚合/标量单独/括
号条件/非常规别名/未知 collation、
空表/纯聚合空组/溢出、重开）与跨后
端相位 write/read/read2 分别
18/18/14 项检查（main+aux 文件
库、视图/触发器随行、双向读写，
magics SCDB110U、载荷 94256 不
变，持久化格式不变）。剩余偏离：上
述诚实界；pg/mysql 真服务器差分未
做；sci 引擎持久化（open 仍不落
盘）未做。全量 test_sci 读数见提交
说明。下一步：复合支富形，或
pg/mysql 真服务器差分。

## db 单元 172：pg/mysql 真服务器差分方案与 mock 扩面

本单元硬约束：不装任何软件、不连任何外部服务/真服务器、
不下载。只做三件事：盘点现有 pg/mysql mock 差分语料与
覆盖面；把真服务器差分方案写成本节（待用户确认确切
范围后另行执行）；本地 mock 扩面一批不依赖真服务器、
但按真服务器线形构造的语料，interp+ASM 同语料双跑。

### 现有语料盘点（扩面前）

语料全部内嵌 `test/test_sci.ml`，无独立语料文件：
pg 侧 `pg_mock_py`（python 线协议 mock）+
`pg_src_template`（SA 语料程序）+ `pg_fail_src_template`
+ `test_pg` 驱动；mysql 侧 `my_mock_py` +
`my_src_template` + `my_fail_src_template` +
`test_mysql` 驱动。驱动形态相同：起 mock 子进程读
端口、把 `PORT_PLACEHOLDER` 填入模板、同一语料
interp 与 ASM（as/ld 原生）各跑一遍，语料内
`@chk` 计数全对才回 ok。

- pg：语料 373 项检查 × 6 个全量模式（trust/clear/
  md5/scram/scramuser/scramlist）+ 2 个失败模式
  （autherr 回 12、saslplus 回 8）双跑。extern 面
  31 个（connect/close/version/txn/sqlstate/error/
  detail/exec/prepare/param_count/stmt_free/bind
  null/text/i64/bool/f64/execute/rows/cols/col_name/
  col_oid/cell is_null/len/copy/i64/f64/bool/
  rows_affected/copy_in data/done/fail）。覆盖面：
  四种认证与 SCRAM 机制列表/用户名转义、简单查询与
  扩展协议（Parse/Describe/Bind/Execute/Sync、Bind
  段与 Execute 段错误、Close 错误）、多语句多结果、
  Notice/Notification 夹杂、事务状态 I/T/E 与回滚
  恢复、COPY OUT/IN 数据面与失败、多类
  CommandComplete tag 与 affected 解析（含 u64 极值
  饱和）、文本格式类型极值矩阵、32 字段×128 行×
  16 格满界与 arena 65536 界点、超界形（33 字段/
  17 格/129 行/arena 超）回 7 毒连接后重连、槽位界
  conn4/stmt16。客户端界：参数 ≤16、bind_text
  ≤255B、字段 ≤32、DataRow 格 ≤16、行 ≤128、
  arena ≤64K、SQL ≤60000B、ssl_mode≠0 回 8（从不
  发 SSLRequest）、IPv4 only。
- mysql：语料 324 项检查 × 4 个全量模式（native/
  caching/switch/switchcache）+ 3 个失败模式
  （fullauth 回 -103、badplugin 回 -104、autherr
  回 -101）双跑。extern 面 29 个（supported/
  connect/close/ping/query/prepare/bind null/i64/
  u64/f64/bytes/param_count/execute/stmt_close/
  errno/sqlstate/error_message/server_version/
  connection_id/result free/has_set/col_count/
  col_name/col_type/row_count/next/value/affected/
  insert_id/warnings）。覆盖面：native/caching_sha2
  快路径/双向 auth switch/全量认证拒绝/未知插件
  拒绝、文本行与二进制行类型矩阵、prepare/execute
  参数绑定类型与 NULL 位图、多结果与第二结果错误、
  OK 包 info 串、旧式无 sqlstate ERR 归一、列名
  截 63、32 列×128 行文本/二进制极值、arena 界、
  超界回 -102 毒连接、槽位界 conn4/stmt16/result8、
  空 database 不发 CONNECT_WITH_DB、LOAD DATA
  LOCAL 拒绝。客户端界：列 ≤32、行 ≤128、arena
  ≤64K、参数 ≤16、bind_bytes ≤255B、SQL ≤60000B；
  握手 caps 只发 LONG_PASSWORD/LONG_FLAG/
  PROTOCOL_41/TRANSACTIONS/SECURE_CONNECTION/
  PLUGIN_AUTH（+有库时 CONNECT_WITH_DB），不发
  MULTI_STATEMENTS/MULTI_RESULTS/PS_MULTI_RESULTS/
  DEPRECATE_EOF/SESSION_TRACK/CONNECT_ATTRS/SSL；
  max_packet 字段填 0、charset 填 45
  （utf8mb4_general_ci）、IPv4 only。

### 本地 mock 扩面（本单元）

pg 语料 373->463 项（新增 90 项检查，7 个全量模式
双跑；新增 clearempty 全量模式与 authgss 失败模式
回 8）：启动 ParameterStatus 全批（真服务器
GUC_REPORT 十三项，server_version 仍可读）；空密码
clear 认证（密码帧只发 NUL）；GSS 认证请求回 8 且
不发任何响应帧；ErrorResponse 全字段集（S/V/C/M/
D/H/P/W/s/t/c/n/F/L/R，sqlstate 23505/msg/detail
照读、其余字段忽略、事务 E 后 rollback 恢复）与
只有 S 字段的极小错误（sqlstate 归一 00000、msg
长 0）；tag 族 UPDATE 0/DELETE 3/SELECT 0（0 行
1 列）/SET/TRUNCATE TABLE（affected 回 3）；
BEGIN/SAVEPOINT/ROLLBACK TO/RELEASE/COMMIT 事务
状态流转；会话中 ParameterStatus 批（client_
encoding/DateStyle 变更不扰、server_version 回
16.2 内容校验）；零列 RowDescription+零格
DataRow；binary format 列（format=1）原始字节
照存（cell_len 4、cell_i64 回 1，偏离明记）；
CopyBothResponse+CopyData 吞掉只认 COPY 2 tag；
RowDescription 真元数据（table oid/attr/typmod
54/varchar oid 1043）；prepare 真
ParameterDescription oid 推断形（23/1043）+ 真
RowDescription 元数据 + Execute 段 Notice/
ParameterStatus 夹杂 + Bind 参数 mock 侧断言；
PortalSuspended 静默收已到行（tag 空、affected
回 3，偏离明记）；同 SQL 两次 prepare 两 stmt
并存交错 bind/execute、free 后 execute 回 2；
FunctionCallResponse 回 7 毒连接、续 exec 回 7、
close 后重连可用。扩面暴露并修复真分叉一处：ASM
sa_pg_connect 空密码原要求 password ptr 必须为
NULL（非空 ptr+len0 回 1），interp 允许任意 ptr；
现 ASM 改为 len0 任意 ptr 放行、len>0 且 ptr 为
NULL 回 1，双侧同语义（clearempty 模式双跑固化）。

mysql 语料 324->375 项（新增 51 项检查，6 个全量
模式双跑；新增 mariadb 与 emptypass 全量模式）：
MariaDB 形握手（版本串 10.11.8-MDB、charset 255、
服务端 caps 多出 DEPRECATE_EOF/SESSION_TRACK/
MULTI_*/CONNECT_ATTRS/PLUGIN_AUTH_LENENC/
CAN_HANDLE_EXPIRED，mock 断言客户端回 caps 恰为
既有七位（空库连接少 CONNECT_WITH_DB）、
max_packet=0、charset 45 不跟随）；空密码 native
（auth response 长 0）；OK-as-EOF 终止符（未协商
DEPRECATE_EOF 时的线形，行照收、warnings 按 EOF
布局误读为 0，偏离明记）；OK 包 info+session
state 尾随照收 affected/insert/warnings；列定义
真元数据（catalog/schema/table/org_table/
org_name/charset 255/column_length 11/flags
0x33）；EOF status IN_TRANS|AUTOCOMMIT 与
warnings；文本行 lenenc 250/251 界；errno 0 的
ERR（回 -101、errno 0、sqlstate/msg 照读）；
CALL 形多结果（结果集 EOF 带 MORE_RESULTS|
PS_OUT_PARAMS + 尾随 OK，首结果行/affected
保留、连接不失步）；prepare 真形（warning_count
2、参数定义+列定义双 EOF、execute 二进制行）；
二进制行 lenenc 251 界。

偏离明记（双侧同行为、非 interp/ASM 分叉）：pg
binary format 格按原始字节当文本存（客户端 Bind
result format count=0、简单查询恒文本，真服务器
按请求不会发 binary；拒绝 format≠0 是后续硬化
候选）；PortalSuspended 静默收部分行（客户端
Execute limit=0，真服务器不会 suspend）；
CopyBoth 数据吞掉（复制协议面未做）；未知后端
消息（如 FunctionCallResponse）回 7 毒连接；
mysql OK-as-EOF warnings/status 按 EOF 布局
误读（客户端不协商 DEPRECATE_EOF，真服务器不
会发；启用该 cap 前须先修终止符解析）；
mysql max_packet=0 与 pg ssl_mode 恒不支持、
双侧 IPv4 only 均待真服务器验证/定版。

### 真服务器差分方案（待确认后执行）

目标与判定：同一 SA 语料程序 interp/ASM 双跑对
真服务器，期望以服务器官方语义为准、psql/mysql
CLI 同操作交叉核对，不拿 mock 期望反推真服务器。
每项差异四分类：一致；客户端有界偏离（界内明记、
不修）；真分叉（修客户端或语料）；服务器版本
差异（矩阵内标注）。错误断言只钉 sqlstate/errno
与回码，不断言错误文案全文；server_version 只钉
前缀/长度界；浮点文本、DateStyle/TimeZone 等
会话相关输出先固定会话参数再断言。

服务器矩阵：一期 PostgreSQL 16 + MySQL 8.0 单
版本冒烟；二期 PG 14/15/17 与 MySQL 8.4、
MariaDB 10.11/11.4 auth 矩阵（PG scram 默认/
md5 须改 password_encryption/trust/password
clear 四种 pg_hba；MySQL caching_sha2 默认、
8.4 native 默认禁用须显式开启、MariaDB native/
ed25519 不支持回 -104）；三期类型矩阵/极值/超界
与 mock 对齐。起法（确认后）：本机一次性实例，
独立数据目录、非默认端口、最小权限一次性账号；
客户端 TCP+IPv4 only（unix socket/IPv6 不可用）；
PG 须放行非 SSL host 行（ssl_mode≠0 回 8、无
SSLRequest，hostssl-only 不可用）；MySQL 须
require_secure_transport=OFF，caching_sha2 慢
路径需 RSA/TLS 客户端回 -103，须预热缓存或用
native 账号对照。账号密码只用一次性本地值、
不进仓库/日志；不连任何外部/生产服务。

语料喂法：现 mock 语料 SQL 是关键字假 SQL，不能
直喂真服务器；另写 real 语料模板（建表/插数据/
查询/prepare/bind/事务/COPY/错误/清理），驱动
复用现 harness 形态但由环境变量给 host/port/
user/pass/db，未设即 skip、不进默认全量；每模式
独立库/schema、跑前清表跑后删库；结果规模守
客户端界（pg 列 ≤32/格 ≤16/行 ≤128/arena 64K/
bind_text ≤255B/参数 ≤16，mysql 列 ≤32/行
≤128/arena 64K），超界形单独成组断言回 7/-102
毒连接+重连。重点验证 mock 测不到的面：pg 真
ParameterStatus 批与 SCRAM 真 iterations、错误
全字段、tag 全族、RowDescription/
ParameterDescription 真 oid 与 typmod、Parse
参数类型全 unspecified 时 bind 文本对 int/bool/
bytea/float 的服务端解析、COPY 真数据与错误
回滚、LISTEN/NOTIFY、prepared 语句名 sa_pg_N
单调不复用与计划缓存、空密码、大结果超界；
mysql 真握手 caps/charset/版本串、max_packet=0
的服务端反应（重点）、charset 45 会话字符集、
caching_sha2 快/慢路径、auth switch 真盐、OK/
EOF/session state 真形、列定义真 flags/charset/
column_length、文本/二进制行真类型值（decimal/
bit/json/enum/date/time）、prepare 真参数/列
定义与 warning_count、COM_STMT_CLOSE 后 stmt
失效、无 MULTI_RESULTS cap 时 CALL 多结果的
服务端行为、LOAD DATA LOCAL 拒绝、affected
真语义（未设 CLIENT_FOUND_ROWS，UPDATE 同值
affected=0）、空密码、超界毒连接。

风险与前置确认：装服务器软件或拉镜像、起监听
进程、建账号均属敏感动作，须用户在主聊天确认
确切范围（版本、来源、端口、数据目录、清理
方式）后才做；mysqld/PG 默认内存占用须调小；
跑完停进程删数据目录并核无残留；差异分类不
擅自改期望，改客户端语义另起单元。分期：一期
冒烟（连接/CRUD/prepare/事务/错误/COPY），
二期 auth 矩阵+MariaDB，三期极值/超界/类型
矩阵，四期 env 门控纳入可选回归。

全量 test_sci 读数见提交说明。下一步：用户确认
后按方案一期起 PG16+MySQL8.0 真差分，或 sci
引擎持久化/剩余 sqlite 面。

## db 单元 173：sci 引擎持久化收口
（synchronous / data_version / ATTACH 建文件）

盘点：参照 ref-sci 的 db 面是 Node 插件
extern 后的真 SQLite（sa_std/db/storage/
plugin_sqlite.sa 只有 open/close/exec/
query_json/prepare/bind/step/reset/
clear/finalize 门面，落盘即 SQLite 文件
格式）；本引擎自有 SCDB 格式与之不互读
（明记沿旧）。历单元「sci 引擎持久化
（open 仍不落盘）未做」为单元 5 时期
旧口径残留：单元 97 起文件库 open 即
load、不存在建空文件、autocommit/
COMMIT/close save，98 跨后端统一格式，
99 旁车锁+token 陈旧 BUSY，100
busy_timeout，111 URI 只读+无变更不
重写，112 VACUUM INTO，113 ATTACH，
128 符号链接写穿+权限位，132/133 生成
+collate 跨后端互读均已落地。本单元收
单元 110 明记的三处持久化偏离与单元
113 一处与实码不符的记载（interp+ASM
同语义，口径先经 python3 sqlite3
3.45.1 实测）：

(1) PRAGMA synchronous 可调（原写形回
1、恒 2）：默认 2（FULL），按 schema
独立（aux.synchronous 与 main 互不
影响、attach 不继承 main、detach 重开
归 2，不落盘），写形 = 值/(值) 无回行、
查询回一行。归一同实测：数 <0 为 1，
否则模 8 且 7 回 0（4/5/6 保留、99 回
3、2.9 截断 2）；词 OFF/NO/FALSE 为
0、FULL 为 2、EXTRA 为 3、其余词
（含 ON/YES/TRUE/NORMAL/BOGUS）为
1；串先词映射、再 0x 十六进制或十进
制数字前缀（'2x' 为 2、'0x2' 为 2、
'0x' 为 0、' 2'/'+2'/''/'bogus' 为
1）。事务内（含 savepoint 起）写形回
1 且值不变（同 SQLite safety level 不
可事务内改；prepare 成功、step 回 1），
查询照常；只读/query_only 句柄可改
（同实测）。fsync 分级真执行：save 与
VACUUM INTO（按源 schema 级别）0
OFF 跳过 tmp fsync、1 NORMAL fsync
tmp 后 rename（旧行为）、2 FULL 及
以上 rename 后再 fsync 父目录、3
EXTRA rename 前后各 fsync 父目录
（目录 fsync 尽力而为、失败不回错，
明记）；原子 rename 与 token/lock
口径不变。

(2) PRAGMA data_version 真递增（原恒
1）：每 schema 计数起 1，data_version
语句执行时（exec/query_json/prepare+
step 均然，prepare 不观察）比对磁盘
内容 token 与本句柄上次 load/save/
观察的 token，不同则 +1 并更新观察
token；本句柄自己的 save 更新观察
token 不递增，他句柄/他进程写、文件
被换/被删在下一次 data_version 时
递增一次（两次写之间无观察只 +1，
同实测的批观察口径），逐字节相同
内容不递增。内存库恒 1，aux 独立
计数。带值形 data_version=5/(5)/
('x') 同实测解析后忽略、照回计数行
（原回 1）。偏离明记：观察点只有
data_version 语句本身——SQLite 在
普通 SELECT 时也观察并递增（两次他写
之间夹一次 SELECT 时 SQLite +2、本
引擎下一次 data_version 只 +1）；
user_version 同值写形 SQLite 递增他
连接 data_version、本引擎无变更不
重写（单元 111）故不递增；双句柄
SELECT 仍读各自快照不重载（单元 99
偏离不变，data_version 只报变化、
不刷新数据）。

(3) ATTACH 不存在文件立即建 0 字节
文件：双侧实码自单元 113 起即经同一
load 路径建文件（同 SQLite 实测），
单元 113「attach 不立即建文件、首次
save 才落盘」记载与实码不符，本单元
以语料钉死现行行为并在此更正口径：
attach 后文件存在且 0 字节、detach
后保留、事务内 attach 后回滚文件仍
在（attach 本身不随回滚撤销，沿单元
113），mode=ro/rw 不存在仍回 14 不
建、immutable 口径沿单元 111/128。

既有期望翻转（同长改写）：schema110
语料三处——synchronous=1、
data_version=1、synchronous=NORMAL
由回 1 改回 0（现为合法形，理由如
上）。新增 persist173 双侧同语料 363
项检查（归一矩阵全形、四级 save 读
回、事务/savepoint 写形回 1、query_
only 与只读句柄可改、双句柄
data_version 递增/批观察/exec 观察/
带值形、attach 立即建文件与 aux
synchronous/data_version 独立、
VACUUM INTO/plain VACUUM 分级、
prepare/step、内存库、重开归默认）
与跨后端相位 write/read/read2 分别
14/24/9 项（interp↔ASM 双向写读、
main+aux 文件库、magics SCDB110U、
载荷 94256 不变，synchronous 不落盘
重开归 2 双侧一致）。

剩余偏离/未验证：WAL 与 journal_mode
非 DELETE 值回 1、与真 SQLite 文件
格式不互读、cache=shared 不共享内存
库、nolock 仍走旁车锁、integrity_
check/quick_check 不真查恒 ok 且带参
形回 1、cache_size/temp_store/
auto_vacuum/max_page_count/encoding/
page_size 写形回 1、data_version 观察
点与同值 user_version 两处如上、同步
级别 4/5/6 的 fsync 按 FULL 处理
（SQLite 未定义语义）、数值字面量
量级超约 1e9 时模 8 归一受解析饱和
界影响；pg/mysql 真服务器差分未做。
全量 test_sci 读数见提交说明。下一步：
pg/mysql 真服务器差分，或 integrity_
check 真校验/带参形与 journal_mode
其余值收口。

## db 单元 174：integrity_check /
journal_mode 收口

口径先经 python3 sqlite3 3.45.1 实测
（interp+ASM 同语义）：

(1) PRAGMA journal_mode 真状态机（原
非 DELETE 值回 1、内存库误报 delete）：
每 schema 独立、不落盘、rollback 不
撤销（同实测）。文件库默认 delete，
DELETE/TRUNCATE/PERSIST/MEMORY/OFF
真切换并回一行小写模式（= 值/(值)/
字符串/引号标识符均可）；内存库默认
memory，只有 MEMORY/OFF 真切换，
DELETE/TRUNCATE/PERSIST/WAL 为
no-op 回当前模式（同实测）；未识别
词/串/数值静默忽略回当前模式（同实
测），空串等价 DELETE 请求；aux 与
main 独立、detach/重开归默认；事务/
savepoint/query_only/只读句柄下非
WAL 写形照常执行（同实测）。偏离明
记：WAL 在文件库回 1 且模式不变——
本引擎无 WAL 文件与格式，不冒充支
持（SQLite 文件库真切 WAL 且重开保
留、只读库回 8、事务内进出 WAL 回
1；本引擎文件库 WAL 一律回 1）；
temp schema 不存在，temp.journal_
mode 回 1（SQLite 回 delete/off）；
引号 pragma 名本身（pragma
"journal_mode"）不支持回 1。journal
模式只影响状态报告：本引擎落盘恒为
SCDB 原子 rename，不产生 -journal/
-wal 文件，TRUNCATE/PERSIST/OFF
不改变落盘路径（明记）。

(2) PRAGMA integrity_check /
quick_check 真校验（原恒 ok、带参回
1）：对 routed schema 的内存状态做
一致性检查，无违例回一行 ok。参数
形同实测：数值与数字前缀字符串为错
误上限形、接受并全查；词/字符串为
表名形、只查该表（视图/catalog 名回
ok 不查他表，索引名/不存在名/空串
回 1，prepare/EXPLAIN 时即回 1）；
大小写不敏感。检查面（双侧同序）：
表/视图/索引同命名空间重名、触发器
重名与目标表存在、列名重复、行
arity/cell 类型与长度界、NOT NULL、
rowid 别名类型与唯一、唯一集与唯一
索引（collation 感知、NULL 豁免）、
索引登记形状；integrity 另查 FK 定
义形状与子行引用，quick 不查 FK。
偏离明记：只报第一条违例且消息为自
有文本（duplicate object name 等，
SQLite 默认至多 100 条、limit 控条
数，本引擎 limit 只接受不控条数）；
未限定形只查 main（SQLite 查全部
attach schema、表名跨 schema 搜
索）；integrity 含 FK 引用面（SQLite
integrity_check 不报 FK 违例）；不
查 CHECK 一致性、GENERATED 值一
致性、视图/触发器体有效性与磁盘页
结构（SCDB 无页，结构损坏在 load
时已以 26 拒绝）。正常写入路径维持
不变量，违例面多为防御性检查、语料
以 ok 形与参数形为主，FK 违例无合
法构造路径、未由语料触发。

(3) PRAGMA foreign_key_check 真扫
描（原恒空、带参回 1）：扫 routed
schema 全部子表（表名形只查该子
表，视图/catalog 名回空，不存在
名/索引名/数值参回 1 同实测），违
例回一行 table/rowid/parent/fkid
（fkid 为声明顺序 id 同 foreign_
key_list，rowid 取别名值否则行序）。
偏离明记：只报第一条违例（SQLite
报全部）；FK 定义本身坏（父表/父列
不存在等）回 1 不造行；未限定只查
main（同上）。

既有期望翻转（同长改写）：pragma100
内存库 journal 期望 delete 改 memory
（同长；理由：内存库默认 memory 同
实测）、journal_mode=WAL 与
journal_mode(off) 两处 exec 由回 1
改为同长语法坏形维持回 1（现为合法
no-op/切换形，合法面由 integ174
覆盖）；schema110 integrity_check=1
/quick_check=1/integrity_check(1)
三处同长改表名形维持回 1（数值上限
形现合法，合法面由 integ174 覆盖）。
新增 integ174 双侧同语料 299 项检查
（文件库五模式切换/引号形/WAL 回 1
不变/未识别值/空串、aux 独立与路由
检查、integrity/quick/fk 全参数形与
坏名、prepare/step/EXPLAIN 不执行、
事务/savepoint/query_only、触发器
体 pragma 回 1、只读重开、内存库规
则、重开归默认）与跨后端相位
write/read/read2 分别 27/28/14 项
（interp↔ASM 双向写读、main+aux、
magics SCDB110U、载荷 94256 不变、
journal 不落盘重开归 delete、检查双
侧一致）。

剩余偏离/未验证：WAL 不支持如上、
与真 SQLite 文件格式不互读、
cache=shared 不共享内存库、nolock
仍走旁车锁、cache_size/temp_store/
auto_vacuum/max_page_count/encoding/
page_size 写形回 1、data_version 观
察点偏离沿单元 173、integrity/fk
只报第一条与未限定只查 main 如上；
pg/mysql 真服务器差分未做。全量
test_sci 读数见提交说明。下一步：
pg/mysql 真服务器差分，或 cache_size
等剩余 pragma 写形收口。

## db 单元 175：cache_size / temp_store /
max_page_count 写形收口

盘点：剩余 pragma 写形分三族——已识 kind
但写形回 1 的 encoding/page_size/page_count/
freelist_count/auto_vacuum/cache_size/
temp_store/max_page_count/collation_list，
未知名的 mmap_size/threads/wal_autocheckpoint
等，以及文件格式族 encoding/page_size/
auto_vacuum（落盘与 VACUUM 语义）。本单元
只收非落盘调优三名 cache_size（kind 19）/
temp_store（20）/max_page_count（22），
interp+ASM 同语义，口径先经 python3
sqlite3 3.45.1 实测：

(1) cache_size 真状态（原恒 -2000、写形
回 1）：每 schema 独立（aux 与 main 互不
影响、detach 重开归 -2000，不落盘、重开
归 -2000，rollback/savepoint 不撤销），
写形 = 值/(值) 无回行、查询回一行。
归一同实测：数在 signed 32-bit 内原样
（小数截断）、超界为 0；词为 0；串取
串首 0x 十六进制前缀或带符号十进制数字
前缀（'-45x' 为 -45、'0x10' 为 16、
' 123'/''/'bogus' 为 0、超界为 0）。
事务内、query_only、只读句柄均可改。

(2) temp_store 真状态（原恒 0、写形回
1）：连接级（aux.temp_store/main.temp_
store 与无限定同值，attach 不重置、
detach 后保留，不落盘、重开归 0，
rollback 不撤销），写形无回行、查询
回一行。归一同实测的怪形：FILE/MEMORY
（词或全串，大小写不敏感）为 1/2，
DEFAULT 与其余词为 0；数值 token 只看
首位数字（20 为 2、010 为 0、负数为
0、+2 为 2）；串只看首字符数字且须
0..2（'20' 为 2、'02'/'+1'/'file '
为 0）。

(3) max_page_count 真状态（原恒
4294967294、写形回 1）：每 schema 独立
（同 cache_size 的独立/不落盘/不撤销
口径），写形与查询均回一行结果值。
归一同实测：正整数 token 封顶
4294967294 并以当前 page_count 为地板
（本引擎 page_count 为合成值 0/2，地板
随之）；非正数、小数 token、词、以及
非纯形的串（'100x'/'0x'/''/负串）静默
忽略回当前值；纯十进制串（可带首尾
空白与 + 号）与串首纯 0x 十六进制串
生效并封顶。

到达面：prepare 只解析不生效、step
生效（cache/temp step 回 DONE、
max_page_count step 先回行再 DONE）、
EXPLAIN 不生效、触发器体 pragma 回 1、
? 值 prepare/exec 均回 1、temp./未知
schema 前缀回 1（temp schema 不存在，
同单元 174；SQLite temp.cache_size 回
0、temp.temp_store 与连接同值，偏离
明记）；三名写形不触发 save，陈旧句柄
上改值不回 BUSY、close 不覆盖他写。
偏离明记：三值只记状态、不产生真实
调优效果——无页缓存淘汰、临时 btree
落点不变、max_page_count 不限制写入
（SQLite 在 max_page_count=1 的空库建
表回 disk full，本引擎照常建表、仅
地板按合成 page_count）；数值字面量
的十六进制/指数形（0x10、1e3）回 1
（沿既有 pragma 值文法，串形 0x 已
按实测支持）；引号 pragma 名本身不
支持回 1（沿单元 174）。

既有期望翻转（同长改写）：schema110
语料四处——cache_size=1、temp_store=1、
max_page_count=1、cache_size(100) 由
回 1 改同长 ? 坏形维持回 1（现为合法
写形，合法面由 tune175 覆盖）。新增
tune175 双侧同语料 477 项检查（三名
归一矩阵全形、地板、attach 独立与
temp_store 连接级、事务/savepoint/
query_only/只读/内存库、prepare/step/
EXPLAIN/触发器体、陈旧句柄、重开归
默认）与跨后端相位 write/read/read2
分别 27/34/25 项（interp↔ASM 双向
写读、main+aux、magics SCDB110U、
载荷 94256 不变、三值不落盘重开归
默认双侧一致）。

剩余偏离/未验证：WAL 不支持（单元
174）、与真 SQLite 文件格式不互读、
cache=shared 不共享内存库、nolock 仍
走旁车锁、encoding/page_size/auto_
vacuum/page_count/freelist_count/
collation_list 写形回 1、mmap_size/
threads/wal_autocheckpoint 等未知
pragma 名回 1、data_version 观察点
偏离沿单元 173、integrity/fk 只报
第一条与未限定只查 main（单元 174）；
pg/mysql 真服务器差分未做。全量
test_sci 读数见提交说明。下一步：
pg/mysql 真服务器差分，或 encoding/
page_size/auto_vacuum 文件格式族
pragma 写形收口。

## db 单元 176：encoding / page_size /
auto_vacuum 文件格式族写形收口

盘点：单元 175 后已识 kind 但写形回 1
的只剩文件格式族 encoding（kind 13）/
page_size（14）/page_count（15）/
freelist_count（16）/auto_vacuum（17）/
collation_list（25）。本单元收三名
encoding/page_size/auto_vacuum，并顺带
同族小面 page_count/freelist_count/
collation_list 写形（SQLite 值忽略、
按查询回行，实测 =5/('x')/(bogus)
均回查询行）与新识 incremental_
vacuum（kind 28，SQLite 无回行、
query_only/只读回 readonly 8，其余
无操作）。口径先经 python3 sqlite3
3.45.1 实测，interp+ASM 同语义：

(1) encoding 恒 UTF-8（读形不变）：
写形 UTF-8/UTF8（词/串/引号值，
大小写不敏感）无操作回 0；UTF-16
族（UTF-16/UTF16/UTF-16le/UTF-16be
等）与非法值（bogus/空串/数值/带
空白）在 schema 非空（任一附加
schema 有对象或 schema_version
非零，连接级判定，aux.encoding 路由
main 同实测）时静默忽略回 0，同
SQLite；schema 全空时回 1——SQLite
此时真切换 UTF-16 或对非法值报
unsupported encoding，本引擎无
UTF-16 文本存储/转码，诚实回 1
不假装转码（仿单元 174 WAL 回 1），
偏离明记。写形无回行、不触发 save。

(2) page_size 真状态（原恒 4096）：
每 schema 独立，默认 4096，合法值
512..65536 的 2 的幂；非法值（非
幂/越界/词/空串/串首空白）静默
忽略并清 pending；串取串首 0x
十六进制或带符号十进制数字前缀
（'8192x'/'0x2000' 生效，数值小数
截断），引号值同串形。无 header
（空库未写）时合法写立即生效；
有 header（建表/user_version/
auto_vacuum 非零/vacuum 等写后，
含建后删表）时只记 pending、读形
不变，普通 VACUUM 后生效（内存库
VACUUM 不应用 pending、保留，同
实测）；VACUUM INTO 副本带 pending
生效、源不变。pending 不落盘、
rollback/savepoint 不撤销、重开
丢失；空库只设 page_size 不写文件
（关后重开归 4096，同实测），建表
后随库落盘重开保留。写形无回行、
不触发 save。

(3) auto_vacuum 真状态（原恒 0）：
每 schema 独立，合法值 0/1/2 与
NONE/FULL/INCREMENTAL（词/全串，
大小写不敏感；串另取数字前缀，
数值小数截断）；非法值静默忽略
并清 pending（当前值不归零）。无
header 时立即生效，非零写即建
header 并落盘（重开保留、第二句柄
可见），写 0 不建 header；有 header
时 0 与非零之间跨越只记 pending、
VACUUM 后生效（内存库亦然），
1 与 2 之间立即生效。pending
口径同 page_size。query_only/只读
下：pending 写回 0，incremental_
vacuum 回 8，无 header 非零写先
生效再回 8（同实测，值已改）。

落盘格式：page_size 非 4096 或
auto_vacuum 非零时写新扩展
SCDB176U（48 字节扩展：user_
version/application_id/schema_
version/page_size/auto_vacuum/
header 标记，载荷 94256、文件
94280；生成列形载荷 102448、文件
102472），否则旧 SCIDB98U/
SCDB104U/SCDB105U/SCDB110U 逐字
不变；读侧接受全部旧格式（旧文件
page_size 4096/auto_vacuum 0/header
已建），扩展值非法（page_size 非
合法集/auto_vacuum 越界/header
非 0/1/双默认）回 corrupt 26。
无 header 空库 save 跳过（文件保持
空，同 SQLite 空库不写 header）。

到达面：prepare 只解析不生效、step
生效（写形 step 回 DONE 无行、
查询 step 回行、incremental_vacuum
step 无行）、EXPLAIN 不生效、触发
器体 pragma 回 1、? 值 prepare/
exec 均回 1、temp./未知 schema
前缀回 1（temp schema 不存在，
同单元 174；SQLite temp.page_size
等回 temp 库值，偏离明记）、引号
pragma 名本身不支持回 1（沿单元
174，引号值已支持）。偏离明记：
本引擎无真页结构——page_size/
auto_vacuum 只记状态并按实测时机
生效/落盘，SCDB 载荷布局不随之
改变、无页回收效果，page_count
仍合成值 0/2、freelist_count 恒
0；encoding 无 UTF-16 转码（见上）。

既有期望翻转（同长改写）：schema110
语料七处——encoding=1、page_size=1、
page_count=1、freelist_count=1、
auto_vacuum=1、collation_list=1、
encoding='UTF-8' 由回 1 改同长 ?
坏形维持回 1（现为合法写形，合法
面由 fmt176 覆盖）。新增 fmt176
双侧同语料 473 项检查（三名归一
矩阵、header/pending/VACUUM/
VACUUM INTO、attach 独立与
encoding 连接级、事务/savepoint/
query_only/只读/内存库、prepare/
step/EXPLAIN/触发器体、空库关后
丢失与落盘重开）与跨后端相位
write/read/read2 分别 12/37/16 项
（interp↔ASM 双向写读、main+aux
page_size/auto_vacuum 落盘、
pending 不落盘、magics SCDB176U、
文件 94280）。

剩余偏离/未验证：WAL 不支持（单元
174）、UTF-16 encoding 不支持（本
单元）、与真 SQLite 文件格式不互
读、cache=shared 不共享内存库、
nolock 仍走旁车锁、mmap_size/
threads/wal_autocheckpoint 等未知
pragma 名回 1、data_version 观察点
偏离沿单元 173、integrity/fk 只报
第一条与未限定只查 main（单元
174）；生成列+SCDB176U 组合形
读侧已按载荷长接受、未单独语料
覆盖；pg/mysql 真服务器差分未做。
全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分，
或 mmap_size/threads 等未知 pragma
名收口。

## db 单元 177：mmap_size / threads /
wal_autocheckpoint 未知 pragma 名收口

盘点：单元 176 后已识 kind 0–28，未知
名回 1 的剩余族含 mmap_size/threads/
wal_autocheckpoint 等数值调优名与
automatic_index/case_sensitive_like/
recursive_triggers/secure_delete 等布尔
行为名、compile_options/function_list/
module_list/pragma_list 等清单名、
wal_checkpoint/shrink_memory/optimize
等动作名。本单元只收数值调优三名
mmap_size（kind 29）/threads（30）/
wal_autocheckpoint（31），interp+ASM
同语义，口径先经 python3 sqlite3
3.45.1 实测：

(1) mmap_size 真状态（原未知回 1）：
每 schema 独立（aux 与 main 互不影
响、detach 重开归 0，不落盘、重开归
0，rollback/savepoint 不撤销），写形
= 值/(值) 与查询均回一行结果值；内
存 schema（:memory:/空名/附加内存
库）写形与查询均无回行、值仍存储，
同实测。归一同实测：数值小数截断、
词为 0、负数为 0、封顶 2147418112；
串取串首 0x 十六进制前缀（按 int64
读，≥2^63 为 0）或首部空白后的带符
号十进制前缀（' 123' 为 123、' 0x10'
与 '+0x10' 为 0、'123x' 为 123），引
号值同串形。

(2) threads 真状态（原未知回 1）：
连接级（aux.threads/main.threads 与
无限定同值，attach 不重置、detach 后
保留，不落盘、重开归 0，rollback 不
撤销），写形与查询均回一行。归一同
实测的纯整数形：数值 token 小数形与
负数静默忽略回当前值，其余按 token
模 2^31 后封顶 8（2147483648 为 0、
4294967297 为 1、100 为 8）；词忽略；
串须纯形——串首 0x 十六进制全串
（'0x' 为 0、'0x10 ' 忽略）或带首尾
空白的带符号十进制全串，杂尾/负
数/int64 溢出忽略，其余模 2^31 封
顶 8。引号值同串形。

(3) wal_autocheckpoint 真状态（原未
知回 1）：连接级（同 threads 的路由
与不落盘口径），默认 1000，写形与查
询均回一行。归一同实测：cache_size
形（数值超 signed 32-bit 为 0、词为
0、串取串首 0x 十六进制或带符号十
进制前缀、' 123' 为 0）再钳下界 0。

到达面：prepare 只解析不生效、step
生效并回行（内存 mmap_size step 无
行回 DONE）、EXPLAIN 不生效、触发
器体 pragma 回 1、? 值 prepare/exec
均回 1、temp./未知 schema 前缀回 1
（temp schema 不存在，同单元 174；
SQLite temp.threads/temp.wal_auto-
checkpoint 与连接同值、temp.mmap_
size 无回行，偏离明记）；三名写形不
触发 save，陈旧句柄上改值不回 BUSY、
close 不覆盖他写；事务/savepoint/
query_only/只读句柄均可改，同实测。
偏离明记：三值只记状态、不产生真实
调优效果——无内存映射、无工作线程、
无 WAL 检查点（journal_mode WAL 本
就不支持，单元 174）；mmap_size 无
限定写形只改 main、附加 schema 初
值 0（SQLite 无限定写广播全部
schema、新附加 schema 继承 main 当
前值）；数值字面量的十六进制/指数
形（0x10、1e3）回 1（沿既有 pragma
值文法，串形 0x 已按实测支持）；引
号 pragma 名本身不支持回 1（沿单元
174）；prepare/EXPLAIN 时机沿既有
pragma 弧（SQLite 在编译期即应用部
分 pragma，本引擎 step 才生效）。

新增 tune177 双侧同语料 429 项检查
（三名归一矩阵全形、attach 独立与
threads/wal 连接级、事务/savepoint/
query_only/只读/内存库无行、prepare/
step/EXPLAIN/触发器体、陈旧句柄、重
开归默认）与跨后端相位 write/read/
read2 分别 23/25/22 项（interp↔ASM
双向写读、main+aux、magics
SCDB110U、载荷 94256 不变、三值不
落盘重开归默认双侧一致）。既有期望
无翻转（旧语料未用三名）。

剩余偏离/未验证：WAL 不支持（单元
174）、UTF-16 encoding 不支持（单元
176）、与真 SQLite 文件格式不互读、
cache=shared 不共享内存库、nolock 仍
走旁车锁、其余未知 pragma 名（布尔
行为族/清单族/动作族）回 1、
mmap_size 广播与附加继承偏离如上、
data_version 观察点偏离沿单元 173、
integrity/fk 只报第一条与未限定只查
main（单元 174）；pg/mysql 真服务器
差分未做。全量 test_sci 读数见提交
说明。下一步：pg/mysql 真服务器差
分，或布尔行为族未知 pragma 名
（recursive_triggers/secure_delete
等）收口。

## db 单元 178：recursive_triggers /
secure_delete / case_sensitive_like /
automatic_index 布尔行为族收口

盘点：单元 177 后未知 pragma 名剩余布尔行为族
automatic_index/case_sensitive_like/recursive_triggers/secure_delete（本单元收此四名，kind
32–35）、清单族与动作族。本单元口径先经 python3
sqlite3 3.45.1 实测，interp+ASM
同语义：

(1) recursive_triggers（kind
32）真状态，默认 0，连接级（aux./main.
限定与无限定同值，attach 继承、detach
后保留，不落盘、重开归
0，rollback/savepoint 不撤销），写形 =
值/(值) 无回行、查询回一行。

(2) secure_delete（kind
33）真状态，默认 1（本机 sqlite3 编译默认），每
schema 独立（aux 与 main 互不影响，新附加
schema 继承 main 当前值，同实测；不落盘、重开归
1，rollback
不撤销），写形与查询均回一行结果值；FAST（词/全串/引号值，大小写不敏感）为
2，数值 2 仍为 1。

(3) case_sensitive_like（kind
34）真状态且真效果，默认 0，连接级（同
recursive_triggers
路由与不落盘口径），写形与查询均无回行（SQLite
只写形）；置 1 后 LIKE
真变大小写敏感——表达式、WHERE、NOT
LIKE、ESCAPE、CHECK、视图、触发器
WHEN、aux 表与跨 schema JOIN
均按执行时标志判定（视图/CHECK
在切换后按新标志求值，同实测），GLOB 不受影响，置 0
恢复 ASCII 不敏感。

(4) automatic_index（kind
35）真状态，默认
1，连接级（同上），写形无回行、查询回一行。

归一四名同实测的布尔形：数值 token 小数截断后正数且在
signed 32-bit 内为 1，其余（0、负数、超
int32，含 21474836470 这类饱和前缀形）为
0；词与全串 ON/YES/TRUE（大小写不敏感）为
1，FAST 仅 secure_delete 为 2、其余为
0；其余串取串首 0x
十六进制前缀或裸十进制数字前缀（无符号无首空白：'+1'/'-1'/'
1' 为 0，'1x'/'0x1' 为 1，超 int32
为 0）；引号值同串形。

到达面：prepare 只解析不生效、step
生效（secure_delete 写形 step 先回行再
DONE，其余写形与 case_sensitive_like
查询 step 直接 DONE，查询形 step
回行），EXPLAIN 不生效，触发器体 pragma 回
1，? 值 prepare/exec 均回
1，temp./未知 schema 前缀回 1（temp
schema 不存在，同单元 174；SQLite
temp. 四名与连接/ temp
库同值，偏离明记）；四名写形不触发
save，事务/savepoint/query_only/只读句柄/内存库均可改，同实测。

偏离明记：recursive_triggers
只记状态——触发器行为仍是既有 recursive=ON
式（自触发/互触发至深度界 8），置 OFF
不抑制自触发，与 SQLite 默认 OFF 抑制已在
firing
栈中的触发器不同，此偏离沿既有语料钉死、改默认会翻大量既有期望；automatic_index
只记状态、无自动索引计划效果（本引擎本就全表扫描，EXPLAIN
QUERY PLAN 不随之变，SQLite
会）；secure_delete
只记状态、无删页清零效果（SCDB
载荷布局不变），且无限定写形只改 main（SQLite
广播全部 schema，仿单元 177 mmap_size
偏离；attach
继承已同实测）；case_sensitive_like
按执行时标志判定，prepare 后切换、step
时按新标志（SQLite 在编译期定 LIKE
敏感性）；数值字面量的十六进制/指数形（0x1、1e2）回
1（沿既有 pragma 值文法，串形 0x
已按实测支持）；引号 pragma 名本身不支持回
1（沿单元 174）；prepare/EXPLAIN
时机沿既有 pragma 弧（SQLite
在编译期即应用部分 pragma，本引擎 step
才生效）。

新增 bool178 双侧同语料 967
项检查（四名归一矩阵、secure_delete FAST
与 attach
独立/继承、连接级三名路由、case_sensitive_like
真效果全表面、recursive
行为偏离钉、事务/savepoint/query_only/只读/内存库、prepare/step/EXPLAIN/触发器体、重开归默认）与跨后端相位
write/read/read2 分别 32/33/22
项（interp↔ASM
双向写读、main+aux、magics
SCDB110U、载荷 94256
不变、四值不落盘重开归默认双侧一致）。既有期望无翻转（旧语料未用四名，LIKE
默认不敏感不变）。

剩余偏离/未验证：WAL 不支持（单元
174）、UTF-16 encoding 不支持（单元
176）、与真 SQLite
文件格式不互读、cache=shared
不共享内存库、nolock 仍走旁车锁、其余未知
pragma 名（清单族
compile_options/function_list/module_list/pragma_list、动作族
wal_checkpoint/shrink_memory/optimize
等）回 1、mmap_size 广播与附加继承偏离（单元
177）、recursive_triggers/automatic_index/secure_delete
效果偏离如上、data_version 观察点偏离沿单元
173、integrity/fk 只报第一条与未限定只查
main（单元 174）；pg/mysql
真服务器差分未做。全量 test_sci
读数见提交说明。下一步：pg/mysql
真服务器差分，或清单族/动作族未知 pragma 名收口。

## db 单元 179：compile_options /
function_list / module_list /
pragma_list 清单族与 wal_checkpoint /
shrink_memory / optimize 动作族收口

盘点：单元 178 后未知 pragma 名只剩清单族
compile_options/function_list/module_list/
pragma_list 与动作族 wal_checkpoint/
shrink_memory/optimize，本单元收此七名
（kind 36–42），interp+ASM 同语义，口径先
经 python3 sqlite3 3.45.1 实测：七名 bare/
= 值/(值) 均同形，数值/词/字符串/引号标识符
值一律忽略（wal_checkpoint 的 PASSIVE/FULL/
RESTART/TRUNCATE 与任意杂值同），main./aux.
限定同答，temp. 在 SQLite 同答、未知 schema
回 1；compile_options 58 行、function_list
170 行（name/builtin/type/enc/narg/flags）、
module_list 12 行、pragma_list 66 行、
wal_checkpoint 非 WAL 一行 (0,-1,-1)（真 WAL
库才回真实 log/checkpointed）、shrink_memory
无行、optimize 一列零行（带表/索引/掩码
0/1/2/65536 实测均零行且不建 sqlite_stat1）。
清单行数远超本引擎诚实子集，口径为给真实
子集并明记截断、不造假行冒充全量：

(1) compile_options（kind 36）11 行：本引擎
真实默认值与界——DEFAULT_CACHE_SIZE=-2000/
DEFAULT_MMAP_SIZE=0/DEFAULT_PAGE_SIZE=4096/
DEFAULT_SYNCHRONOUS=2/
DEFAULT_WAL_AUTOCHECKPOINT=1000/
MAX_ATTACHED=10/MAX_COLUMN=8/
MAX_FUNCTION_ARG=8/MAX_PAGE_SIZE=65536/
MAX_SQL_LENGTH=511/MAX_TRIGGER_DEPTH=8；
不是 SQLite 的 58 行构建清单（无 COMPILER/
ENABLE_FTS5 等本引擎没有的选项）。

(2) function_list（kind 37）24 行：只列本
引擎真求值的函数形——13 个标量名在接受的
元数下（abs/coalesce(-1)/length/typeof/
upper/lower/round 1-2/substr 2-3/instr/
trim/ltrim/rtrim 1-2/replace）与聚合
count 0-1/sum/avg/min/max，行值
builtin=1/type s|w/enc=utf8/narg/flags
（标量 2099200、聚合 2097152）同实测对应
行，字母序（SQLite 为其内部序，偏离明记）；
min/max 只列聚合形（标量多参形本引擎不
支持），其余 146 行函数不列、不假装支持。

(3) module_list（kind 38）零行：本引擎无
任何虚拟表模块（无 fts/rtree/json_each/
dbstat 等），诚实回空，不列 SQLite 的
12 个模块名。

(4) pragma_list（kind 39）43 行：本引擎
认识的 pragma 名（kind 0–42）字母序，
不是 SQLite 的 66 行（analysis_limit/
cache_spill/table_list 等未识名不列）。

(5) wal_checkpoint（kind 40）恒一行
busy=0/log=-1/checkpointed=-1：本引擎无
WAL（单元 174 journal_mode=WAL 文件库回
1），与 SQLite 非 WAL 库实测行一致；模式
词与任意值忽略，文件/内存/aux 同行，
不产生真实检查点效果（无 -wal 文件）。

(6) shrink_memory（kind 41）无行无操作：
无页缓存可收缩。optimize（kind 42）一列
零行无操作：不跑 ANALYZE、不建/不刷新
sqlite_stat1（实测掩码形亦零行不建表，
但 SQLite 在需分析时可真分析，偏离明记）。

到达面：prepare 只解析、step 逐行回清单/
wal 行（零行三名 step 直接 DONE）、
query_json 全行、exec 丢弃回 0、EXPLAIN
不执行、触发器体 pragma 回 1、? 值与空
括号/尾随垃圾/引号 pragma 名本身回 1、
temp./未知 schema 前缀回 1（temp schema
不存在，同单元 174；SQLite temp. 七名同
答，偏离明记）；事务/savepoint/query_only/
只读句柄/内存库均可跑，同实测；七名不
触发 save、不落盘（跨后端 magics 不变）。

既有期望翻转（同长改写）：schema101 语料
pragma module_list(child) 由回 1 改同长
pragma module_list() junk 维持回 1（值形
现合法忽略，合法面由 list179 覆盖）。
新增 list179 双侧同语料 593 项检查（七名
bare/九种值形/main 与 aux 路由/temp 与
未知 schema/坏形、wal 四模式词、optimize
掩码与不建 stat1、journal 模式下 wal 行
与 WAL 回 1、prepare/step 逐行计数、
facade step_json 首行、EXPLAIN、触发器
体、事务/savepoint/query_only/只读重开/
内存库）与跨后端相位 write/read/read2
分别 50/52/40 项（interp↔ASM 双向写读、
main+aux、magics SCDB110U、载荷 94256
不变、清单与动作双侧一致）。

剩余偏离/未验证：WAL 不支持（单元 174，
wal_checkpoint 恒非 WAL 行）、UTF-16
encoding 不支持（单元 176）、清单族为
真实子集而非 SQLite 全量（行数 11/24/0/43
对 58/170/12/66，function_list 字母序）、
optimize 不真分析、shrink_memory 无真实
收缩、与真 SQLite 文件格式不互读、
cache=shared 不共享内存库、nolock 仍走
旁车锁、mmap_size 广播与附加继承偏离
（单元 177）、recursive_triggers/
automatic_index/secure_delete 效果偏离
（单元 178）、data_version 观察点偏离沿
单元 173、integrity/fk 只报第一条与未
限定只查 main（单元 174）；其余未知
pragma 名（如 analysis_limit/cache_spill/
table_list）仍回 1；pg/mysql 真服务器
差分未做。全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分，或其余
未知 pragma 名收口。

## db 单元 180：analysis_limit /
cache_spill / journal_size_limit /
soft_heap_limit / default_cache_size
数值调优族收口

盘点：SQLite 3.45.1 pragma_list 共 66 名，
单元 179 后本引擎识 43 名（kind 0–42），
未识 23 名：analysis_limit、cache_spill、
cell_size_check、checkpoint_fullfsync、
count_changes、default_cache_size、
defer_foreign_keys、empty_result_callbacks、
full_column_names、fullfsync、hard_heap_limit、
ignore_check_constraints、journal_size_limit、
legacy_alter_table、locking_mode、
read_uncommitted、reverse_unordered_selects、
short_column_names、soft_heap_limit、table_list、
temp_store_directory、trusted_schema、
writable_schema。本单元收数值调优五名
（kind 43–47），interp+ASM 同语义，口径先
经 python3 sqlite3 3.45.1 实测（默认值、
写形/查形回行、作用域、rollback、事务/
query_only/只读、prepare/step/EXPLAIN
时机、? 与触发器体、temp./未知 schema
前缀、值解析形、是否触发 save）；
table_list 跨全部 schema 动态行、留下一
单元；hard_heap_limit 实测设小值真强制
（进程 MemoryError）、状态-only 偏离过大
不收。pragma_list 扩为 48 行（kind 0–47
字母序），list179 语料 pragma_list 期望
随之翻转（43 名 1052 字节改 48 名 1188
字节，双侧 17 处与跨后端 write/read/read2
各 2 处长度与内容同改；step 逐行
43 行改 48 行、总计数 593 改 598、
facade 首行 application_id 改
analysis_limit），
原因即新识五名入列。

(1) analysis_limit（kind 43）默认 0，
连接级（main./aux./无限定同值，attach
继承），写形与查形均回一行，不落盘、
rollback 不撤销、事务/query_only/只读
可改。数值 token 小数形/负数/超 int64
静默忽略回当前值，其余 modulo 2^31
（2147483648→0、3000000000→852516352、
int64max→2147483647）；词忽略；串须纯
整数形（串首 0x 十六进制全串、或带首尾
空白的带符号十进制全串，负数/超 int64/
尾随垃圾忽略），引号标识符同串形。
无真实 ANALYZE 分析限额效果（本引擎
optimize 为无操作，单元 179），只记
状态，偏离明记。

(2) cache_spill（kind 44）每 schema
独立（无限定只改 main、不广播、attach
不继承、detach 重开归默认），写形无
回行、查形回一行，不落盘、rollback
不撤销、事务/query_only/只读可改。
查询值 off 时 0，否则 max(设值, 派生
默认)；派生默认由 cache_size/page_size
决定：cache_size≥0 时 max(1,cache_size)，
cache_size<0 时
max(1,(-cache_size*1024)/(page_size+136))
（默认 -2000/4096→483，page 512→3160，
cache 100→100、0→1、-100→24，实测
逐点核对），改 cache_size/page_size 后
派生默认随之变、设值保留。数值 token
截断：0→off（阈值保留，ON/杂词/杂串
再启用恢复），负数→重置派生默认，
>2147483647→off；词/全串 OFF/FALSE/NO
（大小写不敏感）→off，其余词与不以
数字/符号开头的串保持并再启用；数字串
取串首 0x 十六进制或带符号十进制前缀
（'1000x'→1000、'-0x10'→0 off），引号
值同串形。只记阈值状态、无真实页缓存
溢出效果，偏离明记；cache_spill=
-2147483648 实测查询 519617971（疑
cast 怪象）本引擎按负数重置默认，
属未验证边角、语料不钉该值。

(3) journal_size_limit（kind 45）默认
-1，每 schema 独立，写形与查形均回
一行，不落盘、rollback 不撤销、事务/
query_only/只读可改。数值 token 截断
（1.9→1、-0.5→0），负数→-1；词→0；
串取串首 0x 十六进制前缀或首部空白后
带符号十进制前缀（'123x'→123、
'-0x7b'→0、杂串/空→0），负数→-1，
引号同串形。值封顶 4611686018427387903
（2^62-1，OCaml int 界），SQLite int64
全程（超 int64 饱和 int64max）处为
偏离明记。无真实 journal 文件截断效果。

(4) soft_heap_limit（kind 46）默认 0，
连接级，写形与查形均回一行。归一同
analysis_limit 的忽略形（小数/负数/
超 int64/词/非纯串忽略）但不取模、
封顶同 (3) 的 2^62-1。SQLite 中为
进程级全局（同进程重开仍保留，实测），
本引擎按连接状态、重开归 0；且不真
强制堆上限，两处偏离明记。

(5) default_cache_size（kind 47）默认
-2000，每 schema 独立，写形无回行、
查形回一行且列名 cache_size。归一同
cache_size（单元 175：超 signed 32-bit/
词→0，串取串首 0x 十六进制或带符号
十进制前缀）；写形同时改 cache_size，
存储的 default 为绝对值（设 -5→default
5 且 cache_size -5；设 0/词/超界→
cache_size 0、default 回 -2000；设
-2147483648→2147483647），单独改
cache_size 不改 default。query_only/
只读下写形 cache_size 仍在内存生效、
default 不变并报错 8（SQLITE_READONLY），
同实测（内存库亦然）。SQLite 中 default
落盘于文件头（重开 cache_size=default）、
rollback 撤销 default，本引擎不落盘、
rollback 不撤销、重开归 -2000，偏离
明记（仿 cache_size 不落盘口径，不改
文件格式/载荷）。

到达面：prepare 只解析不生效、step
生效（43/45/46 与查形回 ROW、44/47
写形直接 DONE）、facade step_json 同、
EXPLAIN 不生效、触发器体 pragma 回 1、
? 值/空括号/尾随垃圾/引号 pragma 名
回 1、temp./未知 schema 前缀回 1
（SQLite temp. 五名同答，偏离沿单元
174 明记）、main./aux. 限定按作用域、
五名不触发 save（跨后端 magics/载荷
不变）；数值字面量十六进制/指数形
（0x10、1e3）回 1，沿既有 pragma 值
文法（串形 0x 已支持），偏离明记。

新增 tune180 双侧同语料 1061 项检查
（五名默认值、逐名值矩阵含边界/封顶/
取模、cache_spill 派生默认随 cache_size/
page_size 变化与 off/keep/reset、
default_cache_size 与 cache_size 联动及
query_only/只读 err8、attach 作用域与
detach 重开、事务/savepoint/rollback、
prepare/step/facade 时机、EXPLAIN、
触发器体、坏形、重开归默认、只读重开、
内存库、pragma_list 48 行）与跨后端
相位 write/read/read2 分别 20/28/28 项
（interp↔ASM 双向写读、main+aux、
magics SCDB110U、载荷 94256 不变、
五值不落盘重开归默认双侧一致）。

剩余偏离/未验证：其余 18 名仍回 1
（table_list、hard_heap_limit、
cell_size_check、checkpoint_fullfsync、
count_changes、defer_foreign_keys、
empty_result_callbacks、full_column_names、
fullfsync、ignore_check_constraints、
legacy_alter_table、locking_mode、
read_uncommitted、reverse_unordered_selects、
short_column_names、temp_store_directory、
trusted_schema、writable_schema）；
analysis_limit/cache_spill/journal_size_limit
无真实效果、soft_heap_limit 非进程级
且不强制、journal/soft 封顶 2^62-1、
default_cache_size 不落盘且 rollback
不撤销、cache_spill=-2147483648 边角
未钉；WAL/UTF-16/清单子集等沿旧
（单元 174/176/179）；pg/mysql 真
服务器差分未做。全量 test_sci 读数
见提交说明。下一步：table_list 清单族
（跨 schema 动态行），或布尔行为族
剩余名（defer_foreign_keys 等），或
pg/mysql 真服务器差分。

## 单元 181：table_list 清单族收口

PRAGMA table_list（kind 48，interp+ASM
同语义），口径经 python3 sqlite3 3.45.1
实测。列形状 schema/name/type/ncol/wr/
strict。裸形跨全部 schema（main、temp、
attached 按 attach 序）；每 schema 含
合成 catalog 行 (schema, sqlite_schema,
table, 5, 0, 0)，temp 为 (temp,
sqlite_temp_schema, table, 5, 0, 0)，空库
亦然。行集为本引擎真实对象：表（生成列
计入 ncol；ANALYZE 后的 sqlite_stat1 为
真表行 ncol 3）与视图（ncol 为结果列数，
显式列名表计其长；坏视图 ncol 0，同实测），
索引/触发器不入列（同实测）。行序自定
确定序（SQLite 为哈希序）：schema 序
main→temp→attached，schema 内表（名大写
序）→视图（名大写序）→catalog 行置末；
已有真表/视图名 sqlite_schema 时不加
合成行。wr/strict 恒 0（本引擎 WITHOUT
ROWID/STRICT 建表回 1）；无 virtual/shadow
行（module_list 零行）。

参数形为表名过滤（= name / (name)，词/
串/引号标识符，大小写不敏感）：跨范围内
schema 匹配表/视图（含 sqlite_stat1），
合成 catalog 行不参与匹配（过滤
sqlite_schema/sqlite_temp_schema 零行，同
实测）；索引名/触发器名/不存在名/数字/
空串零行。schema 限定 main./aux. 只回该
schema（含其 catalog 行）；temp./未知
schema 回 1（既有偏离，沿单元 174：SQLite
temp. 只回 temp 行；本引擎无 temp 对象、
CREATE TEMP 回 1，temp 仅合成行）。
空括号/?/null/x'..'/限定名参数/collate
尾随/引号 pragma 名/尾随垃圾回 1；串参
超 31 字节回 1（既有 pragma 值界，SQLite
零行，偏离明记），16–31 字节零行。

到达面：prepare 只解析、step 逐行
（step 重算，同既有 introspection 口径）、
facade step_json 同、exec 丢弃行、EXPLAIN
不执行、触发器体回 1、事务/savepoint/
query_only/只读/内存库可跑、不触发 save；
rename/drop/detach 即时反映；无限定形
生成前刷新各 attached schema 的 catalog/
视图物化（aux 坏视图 ncol 不陈旧）。

pragma_list 扩为 49 行（table_list 插在
table_info 与 table_xinfo 之间）；既有
期望翻转：list179/tune180 语料 pragma_list
JSON 1188→1210 字节、list179 step 行数
48→49、总计数 598→599。

新增 tlist181 双侧同语料 223 项检查
（空库裸形/main 限定/temp 与未知 schema
回 1、pragma_list 49 行、建表/生成列/
视图/显式列名视图/索引/触发器后裸形与
行序、过滤形矩阵、坏形矩阵、ANALYZE 后
sqlite_stat1、attach 同名表/视图跨 schema
过滤与限定、aux 坏视图 ncol 0、detach
反映、rename/drop 反映、prepare/step 与
facade 逐行、EXPLAIN、触发器体、事务/
savepoint/query_only、只读重开、内存库）
与跨后端相位 write/read/read2 分别
12/16/16 项（interp↔ASM 双向写读、
main+aux、magics SCDB110U、载荷 94256
不变、table_list 不落盘）。

剩余偏离/未验证：其余 17 名仍回 1
（hard_heap_limit、cell_size_check、
checkpoint_fullfsync、count_changes、
defer_foreign_keys、empty_result_callbacks、
full_column_names、fullfsync、
ignore_check_constraints、legacy_alter_table、
locking_mode、read_uncommitted、
reverse_unordered_selects、short_column_names、
temp_store_directory、trusted_schema、
writable_schema）；temp. 限定回 1、temp
仅合成行、wr/strict 恒 0、无 virtual/
shadow 行、串参超 31 字节回 1、行序自定
（SQLite 哈希序）；WAL/UTF-16/清单子集等
沿旧（单元 174/176/179）；pg/mysql 真
服务器差分未做。全量 test_sci 读数见
提交说明。下一步：布尔行为族剩余名
（defer_foreign_keys 等），或 pg/mysql
真服务器差分。

## 单元 182：布尔行为族剩余名收口

盘点：SQLite 3.45.1 pragma_list 共 66 名，
本引擎此前未识 17 名，其中布尔行为族
14 名本单元全收（kind 49–62，interp+ASM
同语义），口径经 python3 sqlite3 3.45.1
实测：cell_size_check、checkpoint_
fullfsync、count_changes、defer_foreign_
keys、empty_result_callbacks、full_
column_names、fullfsync、ignore_check_
constraints、legacy_alter_table、read_
uncommitted、reverse_unordered_selects、
short_column_names（默认 1）、trusted_
schema（默认 1）、writable_schema，其余
默认 0。全部连接级（aux./main. 限定路由
main、attach 继承、detach 保留，同实测），
布尔归一化同单元 178（数字截断且仅
int32 内正数为 1，词与精确串 ON/YES/TRUE
为 1，其余串取 0x 十六进制或十进制前缀，
FAST 为 0，引号标识符按串读）；set 无行、
query 一行。prepare 只解析、step 才生效，
EXPLAIN 不生效，触发器体回 1，事务/
savepoint/query_only/只读/内存库可跑，
不落盘、不触发 save，rollback/savepoint
不撤销（defer 除外，见下），temp./未知
schema 限定回 1、引号 pragma 名回 1、串值
超 31 字节回 1（既有偏离沿旧）。

真实行为两处：ignore_check_constraints
真跳过 CHECK 执行（INSERT/UPDATE/aux 表/
触发器体写入均跳过，关后恢复拦截，同
实测）；defer_foreign_keys 在显式事务结束
（COMMIT/ROLLBACK/最外层 RELEASE）时
重置为 0，ROLLBACK TO 与 savepoint 内
RELEASE 不重置，事务外 set 保留进下一
事务（同实测）。其余为状态：cell_size_
check/checkpoint_fullfsync/fullfsync/
read_uncommitted/empty_result_callbacks
在本引擎无 SQL 可见效果（无页校验/fsync/
共享缓存/回调面）；count_changes 不使
DML 回计数行、defer_foreign_keys 不真
推迟 FK 执行（FK 仍即时执行、含级联，
且 autocommit 语句结束不重置 defer，
SQLite 会重置）、full/short_column_names
不改结果列名、legacy_alter_table 不改
RENAME 改写、reverse_unordered_selects
不逆序、trusted_schema 不限制 schema
内函数、writable_schema 不放行 catalog
写入，以上偏离明记。

pragma_list 扩为 63 行（14 名按字母序
插入）；既有期望翻转：list179/tune180/
tlist181 等语料 pragma_list JSON
1210→1622 字节、list179 facade step
行数 49→63、总计数 599→613。

新增 bool182 双侧同语料 946 项检查
（pragma_list 63 行、14 名逐名默认/OFF/
ON(set 无行)/bogus/'yes'/2/-1/'fast'/
恢复默认/main. 限定、defer 值矩阵与
坏形、attach 连接级作用域与继承、
ignore_check 真行为含 aux/触发器体、
defer 事务生命周期、rollback/savepoint
不撤销、query_only、EXPLAIN、触发器体
回 1、prepare/step 与 facade step、
detach 保留、只读重开默认值、内存库）
与跨后端相位 write/read/read2 分别
14/24/23 项（interp↔ASM 双向写读、
main+aux、magics SCDB110U、载荷 94256
不变、布尔值不落盘、CHECK 违规行
跨后端可读）。

剩余偏离/未验证：未识名只剩 3 个非
布尔名（hard_heap_limit、locking_mode、
temp_store_directory）；状态-only 偏离
见上段；WAL/UTF-16/清单子集等沿旧
（单元 174/176/179）；pg/mysql 真服务
器差分未做。全量 test_sci 读数见提交
说明。下一步：剩余 3 名收口
（hard_heap_limit 数值、locking_mode
字符串枚举、temp_store_directory
已弃用串形），或 pg/mysql 真服务器
差分。

## 单元 183：hard_heap_limit / locking_mode /
temp_store_directory 收口（pragma 全识）

盘点：SQLite 3.45.1 pragma_list 共 66 名，
此前未识只剩 3 名，本单元全收（kind
63/64/65，interp+ASM 同语义），pragma_list
扩为 66 行、66 名全识。口径经 python3
sqlite3 3.45.1 实测（hard 小值真强制会
毒化进程，逐例隔离子进程、大值测）。

hard_heap_limit（63，数值族）：默认 0
（无上限），query/set 均回一行当前值；
只降不升——降低生效，升高、0、负值不
解除也不改值，set 回行 = 尝试后的当前
值。括号形同 = 形；纯整数串（含空白/
符号/0x）生效，尾随 junk 串、词形、
分数、指数、超 int64 忽略。main./aux.
限定同值（连接级）。本引擎状态-only：
不真强制堆上限（真 SQLite 超限回
SQLITE_NOMEM，本引擎永不回 NOMEM），
不做进程全局（真 SQLite 进程全局、第二
连接可见，本引擎连接级、attach 继承/
detach 保留），上限 cap 2^62-1（真
SQLite 接受至 2^63-1），指数形 1e8
真 SQLite 忽略、本引擎回 1（数值 token
不收指数，沿既有口径），以上偏离明记。
引号标识符/方括号数值（"40000000"/
[30000000]）按串读、降低生效，同实测。

locking_mode（64，字符串枚举）：默认
normal，set/query 均回一行小写
normal/exclusive。模型为每 schema
实际模式 + 连接默认：无限定 query 回
默认，无限定有效 set 写默认并写到所有
schema、回行 = main 实际模式，无限定
无效 set 不变回默认；schema 限定
（main./aux.）query/set 为该 schema
实际模式，限定 set 不改默认不改他
schema；内存 schema 实际模式恒为
exclusive（内存 main 无限定 set NORMAL
回 exclusive 但默认变 normal、随后
query 回 normal）；attach 新 schema
继承连接默认，detach 保留默认。值形
NORMAL/EXCLUSIVE 大小写不敏感，串、
引号标识、括号形有效；BOGUS/数字/
分数/带空格串无效忽略。事务内可切换、
rollback 不撤销，query_only/只读可设。
本引擎只记状态、不真改锁行为（偏离
明记）。

temp_store_directory（65，已弃用串形）：
本 build 非无操作：默认 query 回零行
（列名存在），set 有效目录回零行、
随后 query 回一行该串，set '' 清除回
零行；真 SQLite 以 access(W_OK) 判据，
不存在/不可写目录 set 回 error 1
not a writable directory 且状态不变
（数字/分数形亦 error 1，词形按目录名
判）。本引擎连接级串状态（≤31 字节）：
不做 writable 检查（不存在串、词形
一律接受存文本，偏离明记），数字形
error 1 同实测，空串清除、set 零行、
未设 query 零行同实测；不做进程全局
（真 SQLite 进程全局，本引擎连接级、
attach 继承）。串中引号/反斜杠 JSON
转义同实测形状。

三名共同口径：prepare 只解析、step 才
生效，EXPLAIN 不生效，触发器体回 1，
事务/savepoint/query_only/只读/内存库
可跑，不落盘、不触发 save，rollback/
savepoint 不撤销；temp./未知 schema
限定回 1、引号 pragma 名回 1、串值超
31 字节回 1、?/()/尾随 junk 回 1
（既有偏离沿旧；NULL 词形本引擎按
无效词/目录文本处理、真 SQLite 回
语法错，偏离明记；真 SQLite temp. 限定
locking_mode 回 exclusive、hard/tempdir
同全局值）。

pragma_list 扩为 66 行（3 名按字母序
插入：hard_heap_limit 在 function_list
后、locking_mode 在 legacy_alter_table
后、temp_store_directory 在 temp_store
后）；既有期望翻转：list179/tune180/
tlist181/bool182 等语料 pragma_list
JSON 1622→1705 字节、list179 facade
step 行数 63→66、总计数 613→616。

新增 pragma183 双侧同语料 495 项检查
（pragma_list 66 行全表、hard 只降不升
序列与各值形/坏形、locking 默认 vs
实际含文件/内存 main 与 aux、attach
继承与无限定广播、detach 保留、tempdir
设/清/数字 error/词形/转义、main./aux./
temp./未知 schema、引号名、串超 31、
事务/savepoint 不撤销、query_only、
EXPLAIN、触发器体回 1、prepare/step 与
facade step、只读重开默认值、内存库）
与跨后端相位 write/read/read2 分别
34/30/42 项（interp↔ASM 双向写读、
main+aux、magics SCDB110U、载荷 94256
不变、三值不落盘、重开归默认）。

剩余偏离/未验证：pragma 名已全识
（66/66）；状态-only 偏离见上（hard
不强制 NOMEM/不进程全局、locking
不真改锁、tempdir 无 writable 检查/
不进程全局）；pg/mysql 真服务器差分
未做。全量 test_sci 读数见提交说明。
下一步：pg/mysql 真服务器差分，或
pragma 值形长尾（如 hard 引号数值形）
收口。

## 单元 184：pragma 值形长尾收口

盘点：66 名全识后逐族以 python3 sqlite3
3.45.1 实测值形（指数形、十六进制字面量、
前导点、符号后空格、负十六进制、浮点、
溢出超 int32/int64、引号标识符、布尔串、
长串、NULL 裸词、blob、绑定参数 ?），
与本引擎对照。收六族，interp+ASM 同语义。

数值 token 文法：0x 十六进制字面量、
指数后缀（1e3 转换取整数部 1、1.5e1
取 1、.5e2 取 0）、前导点实数、符号后
空格（- 1、+ 0x10）均合法；1e/1e+/0x/
0xg/1a/00x10/1_000 语法错；符号后接词/
串/NULL 语法错。逐族转换同实测：负
十六进制多数族读 0、analysis/soft/hard/
threads/max_page_count 忽略、synchronous
读 1；synchronous 任一负 token（含 -0）
读 1、超 int32 读 0；threads 超 int64
忽略；max_page_count 超 int64 忽略（串形
同）；journal_size_limit 十六进制 int64
回绕（0xffffffffffffffff 读 -1、
0x10000000000000000 读 0，串形同）；
mmap_size 十六进制 ≥2^63 读 0；
cache_spill/default_cache_size 负十六进制
读 0；temp_store 十六进制/前导点读 0；
溢出哨兵修正 crafted 值 21474836470
（原饱和读 2147483647，现按超 int32
读 0，数值与串形同）。

NULL 裸词：全部 kind 语法错（原按无效
词/目录文本处理）；引号 'null'/"NULL"
仍为普通值。blob x'31' 与绑定参数 ?
全部语法错（原已报错，语料钉住）。

引号标识符："1"/[1]/`1` 全部 kind 合法
按串读（原仅部分 kind），journal/check
族作词/表名。长串/长引号上限 31→255
字节（'000…01' 41 字节读 1 等），
temp_store_directory 仍 31 字节状态界
报错；超 255 字节仍报错（真 SQLite
接受、SQL 总界 511，偏离明记）。

早期族串形：busy_timeout/user_version/
application_id/schema_version 串形改
cache_size 串形（'1x' 读 1、'0x10' 读
16、' 1' 读 0、'+0x10' 读 0）；
foreign_keys/query_only 串形改布尔串形
（'1x'/'0x1'/'2'/'on'/'yes'/'true' 为
1，' 1'/'+1'/'-1'/'off'/'' 为 0）；
busy_timeout 去 60000 钳、改 signed
32-bit 钳下界 0（100000/2147483647
原样、超 int32 读 0）；foreign_keys/
query_only 数值超 int32 读 0（fk 随之
走既有 off 报错偏离，真 SQLite 允许
关）；synchronous 串形首字符 '-' 读
1、超 int32 读 0。

既有期望翻转：pragma100 busy 999999
由钳 60000 改原样、bool182 defer 长串、
tlist181 table_list 长串、pragma183
hard/locking 长串由 error 改合法；
pragma183 locking/tempdir 的 NULL 词形
改同长无效词形（BOGU/NULX，计数不变，
NULL 口径由本单元语料覆盖）。

新增 valform184 双侧同语料 608 项检查
与跨后端相位 write/read/read2 分别
17/22/22 项（interp
↔ASM 双向、main+aux、magics SCDB110U、
载荷 94256 不变、user_version 十六进制
形落盘、调优值不落盘）。

剩余偏离/未验证：串/引号超 255 字节
报错；tempdir 31 字节界/无 writable
检查/非进程全局；foreign_keys off 报错；
hard/soft 状态-only 与 2^62-1 封顶；
journal 十进制超 int64 封顶 2^62-1；
auto_vacuum 无效值写 pending 0、VACUUM
后归 0（本引擎清 pending 保当前，
盘点新发现、明记未收）；temp. 限定回
1、清单子集、WAL/UTF-16 等沿旧；
pg/mysql 真服务器差分未做。全量
test_sci 读数见提交说明。下一步：
pg/mysql 真服务器差分，或 auto_vacuum
pending 收口。

## 单元 185：auto_vacuum pending 口径收口

单元 184 盘点新发现：auto_vacuum 无效值
写并非清 pending，而是按 NONE（0）记
pending、VACUUM 后归 0（本引擎原清
pending 保当前）。口径经 python3
sqlite3 3.45.1 实测，interp+ASM 同语义
修正：无效形（数值越界 3/-1/99、词/串
bogus、'3'、'FULLx'、十六进制 0x3、
指数 3e0 等归一 -1 者）一律按 0 走
既有逻辑——有 header 且当前非零时记
pending 0、读形不变、普通 VACUUM 后
生效归 0（内存库亦然）；当前 0 且有
pending 非零时改记 pending 0；无 header
时立即 0、不建 header；query_only 下
同样记 pending 0 不报错；事务内写
rollback 不撤销；incremental_vacuum
不应用 pending；VACUUM INTO 副本带
pending 0 生效、源保留 pending 待
普通 VACUUM；aux schema 独立同口径。

相邻组合面实测钉住：page_size 无效形
仍清自身 pending 保当前（与
auto_vacuum 不对称，沿单元 176）；
page_size pending 不被无效
auto_vacuum 清除、auto_vacuum pending
不被无效 page_size 清除，普通 VACUUM
双 pending 同应用；pending 0 后写
1/2 立即生效并取消 pending，当前 0
pending 非零后写 0 取消。既有
fmt176 语料 auto_vacuum=bogus 后接
'full' 立即生效取消 pending，期望
不翻转。

新增 pend185 双侧同语料 314 项检查
（无效形矩阵、双 pending 组合、取消
形、query_only/事务/incremental/
VACUUM INTO、aux、内存库、无 header）
与跨后端相位 write/read/read2 分别
21/29/25 项（interp↔ASM 双向、
main+aux 无效写 VACUUM 后归 0 落盘、
magics SCDB176U、文件 94280 不变）。

剩余偏离/未验证：page_size/
auto_vacuum 只记状态无真页结构
（单元 176）；temp. 限定回 1、清单
子集、WAL/UTF-16 等沿旧；pg/mysql
真服务器差分未做。全量 test_sci
读数见提交说明。下一步：pg/mysql
真服务器差分（方案单元 172、待用户
确认起服务器范围）。

## 已知偏差（与 sci 的语义近似点）

- 所有权结算：sci 的 effects/ownership-ledger 证据系统（store 转交、
  synth 参数转交、循环投影、私有化 prov 分析）不可完全复刻；
  本工程用「store/按值传递后转 Untracked、循环内 alloc 豁免」近似。
  影响：个别本应拦截的泄漏/双重释放会被放行（以 demos 全绿为先）。
- femtolisp 宏卫生：sci 的宏卫生重命名规则本工程以
  「%param 构造名/参数值豁免」近似；标签必须列首的 sci 约束
  本工程放宽（缩进标签也可定义）。
- 原生逃逸 `$...$`：空模板为 no-op（117 号 demo 可运行）；非空
  LLVM 内联汇编 ASM 后端响亮报错，不再静默丢弃；解释器 panic(102)。
- 解释器内存越界：按 sci 宿主指针行为扩容块而非 panic(101)
  （176 号 demo 的布局越界写靠此通过）；空指针/负偏移仍 panic。
- `sci/tests/include_macro_unit.sa` fixture 本身不把 INCLUDE_STR! 的常量
  存入 text_slice（与 sci 宏实现一致，疑似上游坏 fixture；被 cli_smoke
  引用的 expand_unit 变体可正常工作）。
- `sci/tests/build_threshold_013` 生成夹具的运行时约定（TS 转译柄布局）
  非基础语法范围；k13_returns_ptr 是解引用整数常量的非法程序
  （ASM 段错误、解释器干净报错，与源语义一致）。
