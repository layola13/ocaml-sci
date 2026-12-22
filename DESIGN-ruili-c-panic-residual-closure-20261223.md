# DESIGN ruili-c panic 残差三类收口（2026-12-23）

muse relay 83159 派单：「WQ1-WQ7全按荐：乙真实现
终局、甲续响亮现行补loud pin设计，四名共建iov
walk排残项24后。下一独立设计段：panic残差三类
（101细节/第二文本/ASM无文本）收口设计加探针
规格，隔离分支推回读。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
4548f4014c132f64beeef7919c20cd56570e4713（开工
现读核对 HEAD/分支一致、工作树干净；已读该树
AGENTS.md）。本稿纯静态设计：只读既有文档与
源码（grep/读行），不改 lib/ 与 test/、不构建、
不跑 suite、不运行探针或树内脚本、不推送、不发
relay、不改水位；挂起的 residual24/residual25 树
与残项11/166/169/resweep99/hello 未碰。数字/
行号/计数全部本头现读；区分已实施 / 登记残差 /
设计推荐。

既有依据：DESIGN-ruili-c-residual21-p1b-stderr-
fork-20261223.md（分叉现形与 B-lite 路线）、
RESULT-ruili-c-residual22-20261223.md（B-lite 已
实施：同码多文取 interp 规范文、101 细节保
interp 形、ASM 无文登记残差、Panic_msg 换行与
interp 一致，muse 82713 裁定）、DESIGN-ruili-c-
residual19-errno-panic-encoding-20261223.md
（panic 编码、abort 信号形保持登记）。

## 结论先行（推荐总表）

三类不取同一收法，按「rc/stdout 先于 stderr 文、
确定性文逐字节等、非确定性细节登记等价类」分：

| 类 | 推荐收法 | 性质 |
|---|---|---|
| 101 细节 | 登记等价类：interp 细节后缀 `(block %d @ %Ld + %d)` 为规格端可选诊断后缀，emit_c/ASM 给规范文 `memory access out of bounds`；sweep/pin 按「规范前缀 + 可选细节后缀」归一，不逐字节等、不伪造 block 号 | 登记收口（保 82713「101细节保interp形」） |
| 第二文本 | 定点传文：emit_c 新增内部 `sa_panic_msg(code,msg)`（或等价 site 枚举），只改第二文本 14 处调用点逐字给 interp 第二文；码表规范文不动 | 真实施收口（逐字节等） |
| ASM 无文本 | 分段补文：先修 rc 形（growvec/checked 算术，见下新发现），再动态形（Panic/Panic_msg/assert_eq）补全形文，最后内部固定码 rodata 整行文 | 真实施收口（逐字节等，101 除外） |

- 顺序建议：第二文本（最小、纯 emit_c）→ ASM
  rc 修 → ASM 动态文 → ASM 内部文 → 101 等价类
  pin/sweep 归一。每段独立 checkpoint + pin，
  不与残项24 的 iov walk 混段（83159 序）。
- 附带审计发现（本稿现读新登记，非三类本体，
  须 muse 裁是否入段）：(a) ASM growvec
  1215/1216 与 checked 算术 9001 的 rc 形与
  interp/emit_c 不等（不只是无文）；(b) emit_c
  两处「借码」文误导：yaml throw 借 100 得
  "division by zero" 文、unicode null/OOM 3 处
  借 1402 得 "invalid form code" 文；(c) ASM
  null/OOB 裸解引用为 SIGSEGV 形，无 101/105
  守卫（面差，非文差）。

## 现状总览（三端文形，现读）

- interp（规格端）：`Panic_exn (code,msg)`（lib/
  interp.ml:21）在 run_module 统一打印
  `PANIC: code=%d %s\n`、exit `128+(code land
  0x7F)`（lib/interp.ml:42970-42973）；
  bin/main.ml:443-445 同形兜底。msg 抛出点逐点
  写死：字面码 13 个（100/101/102/105/107/108/
  109/1215/1216/134/1402/1704/9001），动态形
  3 类（Panic->"panic" lib/interp.ml:15523、
  Panic_msg->用户文 :15533、assert_eq->
  "assert_eq" :31761）。
- emit_c（B-lite 已实施，残项22）：`sa_panic
  (code)` 内置 code->规范 msg 表（11 码 +
  default "panic"），`sa_panic_user(code,msg,
  len)` 分流用户形，两者同出 `PANIC: code=
  %lld <msg>\n`、exit `128+(code&127)`（lib/
  emit_c.ml:5800-5825，注释 :5790-5799 明记
  第二文本/101 细节/ASM 无文为登记残差）。
  字面 `sa_panic(<n>)` grep 共 72 处，其中
  1 处为注释（:5834），实际模板调用点 71 处：
  101x35、1402x15、100x5、105x4、1216x3、
  107x2、1215x2、1704x2、9001x1、109x1、
  134x1。动态调用点：Panic/Panic_msg 发射
  :50899-50908、assert_eq :29815、Try_op/
  Try_bare 非 fallible 形 `sa_panic(status)`
  :50880/:50890（未知码走 default "panic"）。
- emit_asm：无 panic 文 helper。Panic 只 exit
  （lib/emit_asm.ml:1231-1238，rc 公式同
  interp），Panic_msg 只单次 write(2,msg,len)
  用户文、无前缀/码/补换行（:1239-1254），
  assert_eq 只 exit（:68201-68216 一带，两名
  sa_assert_eq_i64/_at）；内部码各标签裸 exit
  （下表）。load/store/atomic 裸解引用
  （emit_load :157-182、emit_store :184-201、
  emit_atomic_store :243-256，无 null/界守卫）。

rc 口径：interp/emit_c 同公式 `128+(code&127)`
（负码：interp `land 0x7F`、C `code&127` 后
128+，同值；文内码有符号打印双端同形，残项22
已 pin 用户形）。stdout 口径：panic 前已写
stdout 双端均保留（interp 无缓冲、emit_c
sa_panic_user 走 exit() 刷 stdio、ASM write
syscall 无缓冲），探针规格以「stdout 前缀 +
panic」形锁之。

## 一、101 细节

### 现状证据

interp 101 细节文 4 处，形
`memory access out of bounds (block %d @ %Ld
+ %d)`（block 号 / 偏移 / 宽度）：

- check_bounds 通用形 lib/interp.ml:1044-1046
  （width 动态；check_bounds 全文引用 48 处
  grep 现读，mem_load/mem_store/bytes_of_ptr
  等经此抛；触发条件 b=0、off<0、width<0、
  off 或 off+width 超 max_block_bytes 默认
  1GiB，:1029-1046）；
- pipe 形 :24366-24369（宽固定 8）、waitpid
  形 :24467-24470（宽 4）、socketpair 形
  :25005-25008（宽 8），三者先 block_bytes
  （未知 block 先抛 105）再界检抛 101 细节文。

emit_c 101 规范文 `memory access out of bounds`
（码表 lib/emit_c.ml:5812），35 处调用点按
「能否产细节」分四组（现读分类）：

| 组 | 处数 | 调用点（lib/emit_c.ml 行） | 手边数据 |
|---|---|---|---|
| checked load/atomic/resolve 界检 | 3 | 7477、7504、7554 | base/off/width(need)、registry blk_size/avail；无 block 号 |
| derived 已知越界 | 1 | 6770（sa_derived_check） | p、e->base/e->size；无 off/width |
| data-cap 长度帽 | 25 | 7867、7983、9464、10815、10846、14074、15061、21022、23925、24412、24458、27394、28623、29357、29438、29578、29611、29717、29734、30948、37396、39047、50920、50927、50936 | 仅 len/n；多为 interp bytes_of_ptr 101 的镜像帽，但 interp 对应臂有 catch-all 返哨兵者不在此列（注释 :5826-5837） |
| 内部表 OOM/容量 | 6 | 6348、6368、6372、6728、6733、7710 | shadow/derived 表 realloc 失败、derived 8192 上限、memcpy 临时 malloc 失败；interp 无对应触发（block 零增长或宿主 OOM） |

即：能产「偏移+宽度」部分细节的只有 checked
3 处；block 号三端只有 interp 有（分配序内部
编号，const/stack/extern 块在 C/ASM 无对应
编号序）；25 处 data-cap 与 6 处内部 OOM 即使
传细节也与 interp 同触发点的文对不上（触发
条件本身不一一对应）。语料侧登记例：残项22
stderr 入比对计数中 101 细节 1 例
（0f8cea4ae4，RESULT 残项22 语料节），rc/
stdout 同、仅 stderr 差细节段。

ASM 侧无 101 形：null/OOB 裸解引用 SIGSEGV
（rc -11、无文），与 interp 229/233、emit_c
229/233 均不等——这是守卫面差（registry/
shadow 体系未入 ASM），不在「补文」可收范围，
登记见 PQ。

### 选项

| 选项 | 内容 | 改动面 | 风险/代价 |
|---|---|---|---|
| 1A 登记等价类（推荐） | 规格明记：101 stderr = `PANIC: code=101 memory access out of bounds` + interp 可选后缀 ` (block <id> @ <off> + <width>)`；pin 锁前缀+后缀形（正则），sweep stderr 归一剥后缀 | 文档+pin+sweep 口径，lib 零改 | 非逐字节等常驻；外部消费者须知等价类（明记即可） |
| 1B 细节透传 helper | emit_c `sa_panic_101(off,width)` 给 `... (@ %lld + %lld)` 部分细节，checked 3 处先行 | emit_c helper+3 点，后续 32 处无数据 | 造第三种文形，与 interp 仍不等且更像「等」易误读；data-cap/OOM 32 处仍规范文，形内再分叉。不推荐 |
| 1C interp 规范文降级 | interp 4 处去掉细节后缀，三端逐字等（ASM 补文后） | interp 4 处+pin | 丢诊断细节；与 82713「101细节保interp形」裁定相逆，须 muse 明示改裁；block 号本非语义、分配序不稳定，降级无语义损失 |
| 1D C/ASM 造 block 号全细节 | registry 给每块稳定 id 并全点传细节 | registry 体系大改+35 点+ASM 守卫 | id 序三端仍难对齐（const/stack/extern/fork）；体积/perf 面大；收益仅诊断文。拒绝 |
| 1E 现状不登记 | 保持残项22 登记句 | 零 | 等价类未成规格，sweep 纳入 stderr 时反复显形 |

### 推荐与分段

取 1A 收口，1C 列 PQ 请 muse 确认不改裁
82713。分段：(i) pin 段：101 三触发形
（负偏移 checked、past-cap data、pipe 宽 8）
双端 rc/stdout 全等 + stderr 前缀/后缀形锁；
(ii) sweep 口径段（若 sweep 纳入 stderr）：
101 后缀归一规则入 known-fork 表，计数单列
不并入 mismatch。守卫影响：无（不改守卫
条件）；pin 影响：新增形 pin，现有 r22 P1b
6 名（test/test_sci.ml:136609-136680）不动。
风险：静默错值无（文面）；文分叉以等价类
明记后不再算未登记分叉。

## 二、第二文本

### 现状证据（同码多文逐码盘点，现读计数）

interp 同码两文共 4 码，emit_c 码表各取首列
规范文（残项22 RESULT 登记），第二文触发点
在 emit_c 仍走 sa_panic(code) 得规范文：

| 码 | interp 规范文（码表已取） | interp 第二文（出处） | emit_c 规范文点 | emit_c 第二文点 |
|---|---|---|---|---|
| 107 | allocation size out of range（interp.ml:15314，Alloc 指令界外） | malloc size negative（:21052，malloc 负尺寸） | 1：sa_reg_stack_check :7120 | 1：libc_malloc 负尺寸 :30967 |
| 1215 | growvec push exceeds reservation（:36278） | growvec extend exceeds reservation（:36299） | 1：gv_push :28068 | 1：gv_extend needed>cap :28098 |
| 1216 | growvec reservation overflow（:36238，gv_new） | growvec extend overflow（:36296） | 2：gv_new :28032/:28038 | 1：gv_extend add_len 溢出 :28096 |
| 1402 | sa_unicode_normalize: invalid form code（:7559） | sa_unicode_normalize: invalid UTF-8 input（:7565） | 1：form 界外 :14077 | 11：UTF-8 解码各拒点 :14086/:14088/:14092/:14094/:14095/:14096/:14101/:14104/:14105/:14106/:14110 |

第二文点合计 14 处（1+1+1+11）。另有「借码
无对应文」3 处同码 1402：uni_vec realloc 失败
:14007、text null :14075、result malloc 失败
:14147，现得 "invalid form code" 文误导；
interp 对应形：len<=0 先返 0、bytes_of_ptr
先于 form 校验（interp.ml:30457-30465），
null/越界文走 105/101 细节形，OOM 无形。
同类借码：yaml throw 无 jmp 时 sa_panic(100)
（emit_c.ml:21614-21618）得 "division by
zero" 文，interp yaml 层无此 panic 形
（错误经 sa_yaml_last_error 返，interp.ml:
3091-3098 注释）。此 4 处（1402x3+100x1）为
审计新登记，收法见选项 2D/PQ。

ASM 侧第二文现状：growvec push/extend/new
标签本已分开（emit_asm.ml:15546 push 1215、
:15589/:15594 extend 1216/1215、:15467 new
1216），补文时可逐标签给对应文；unicode 单
标签 .Luni_panic（:5533-5537）form/UTF-8
两文未分，补文须拆两入口；malloc 负尺寸
ASM 无 panic 形（malloc 失败返 null
:5012-5027，负尺寸走 heap 帽返 null），与
interp 107 第二文触发不等，登记面差。

### 选项

| 选项 | 内容 | 改动面 | 风险/代价 |
|---|---|---|---|
| 2A 定点传文（推荐） | 新增内部 `sa_panic_msg(code,msg)`（实现复用 sa_panic_user 形但语义分开命名），改第二文 14 点逐字传 interp 第二文；1402 的 11 点可共一 helper/宏避免串重复（编译器本会合并字面串） | emit_c helper 1 处+14 点 | 文变仅第二文触发形（现为误导规范文，变正确文）；无 pin 锁第二文（现读 test 无第二文字面）；体积每 TU +数十字节串 |
| 2B 码表扩子码 | 107/1215/1216/1402 拆子码入表 | 码分配+全点 | rc 公式 128+(code&127) 随子码变，破坏码规格与既有 rc pin。拒绝 |
| 2C interp 统一单文 | interp 第二文改规范文 | interp 4 处 | 丢 push/extend、form/UTF-8 诊断区分，与规格端姿态相悖。不推荐 |
| 2D 借码点顺带正文 | 1402 null/OOM 3 点、yaml 100 1 点改传真实文（如 "sa_unicode_normalize: out of memory"）或改码 | emit_c 4 点 | 新文无 interp 对应形，属新规格须 muse 裁文；或保持借码登记 |
| 2E 保持登记 | 不动 | 零 | 第二文分叉常驻，sweep stderr 纳入后 4 码显形 |

### 推荐与分段

取 2A 单段实施（fail-before pin 先行：107
malloc 负、1215 extend、1216 extend、1402
UTF-8 四形双端 stderr 逐字节，现红后绿；
规范文四形 pin 防误伤）。2D 列 PQ：推荐
1402 OOM 两点传 "sa_unicode_normalize: out
of memory"、null 点对齐 interp 先行界检形
另议、yaml 点传 "yaml: throw without handler"
类真实文——均待 muse 裁文后同段或次段。
风险：静默错值无；perf 冷路径；体积可忽略
（实施段实测每 TU 增量随报）。

## 三、ASM 无文本

### 现状证据（内部码逐形盘点，现读）

| 形 | emit_asm 出处 | 现 rc | interp/emit_c rc | 文 |
|---|---|---|---|---|
| div/rem 零除 100 | :372-376 mov edi,228 | 228 | 228 | 无 / division by zero |
| Alloc heap 帽/栈界 107 | :1008/:1021/:1049 mov edi,235 | 235 | 235 | 无 / allocation size out of range（heap 帽 16MiB 与 interp 1GiB 触发界不同，面差登记） |
| Panic 动态 | :1231-1238 | 128+(n&127) | 同 | 无 / panic |
| Panic_msg 动态 | :1239-1254 单次 write | 同 | 同 | 仅用户文裸写 / PANIC 前缀+码+文+恒补换行 |
| assert_eq 动态 | :68201-68216 一带 | 128+(n&127) | 同 | 无 / assert_eq |
| unicode 1402 | :5533-5537 mov edi,250 | 250 | 250 | 无 / form 或 UTF-8 文（单标签未分） |
| chan send closed 109 | :13075 mov edi,237 | 237 | 237 | 无 / sa_task: send on closed channel |
| checked 算术 9001 | :13665/:13677/:13689 mov edi,169 | **169** | **239**（128+(9001&127=111)） | 无 / arithmetic overflow |
| growvec push 1215 | :15546 mov edi,1215 | **191**（1215&255） | **255** | 无 / push 文 |
| growvec extend 1215/1216 | :15594/:15589 mov edi,1215/1216 | **191/192** | **255/128** | 无 / extend 文 |
| growvec new 1216 | :15467 mov edi,1216 | **192** | **128** | 无 / reservation 文 |
| growvec new OOM 1217 | :15472 mov edi,1217 | 193 | 193（公式巧合等） | 无 / 无对应（interp gv_new OOM 无形） |
| sa_std_process_abort | :70367-70379 自 kill SIGABRT，兜底 exit 131 | -6（信号） | 134 + PANIC 文（interp/C 双端同，残项19 P3 登记 libc abort 名信号形） | 无 |
| realloc 失败 | :4920 mov edi,40 | 40 | interp 负尺寸 1704 rc180 / C 同；OOM 形各异 | 无 |
| 缺失 extern stub | :127499-127502 exit 99 | 99 | interp 未知 extern Runtime_error rc1 / C 守卫响亮形 | 无（注释明记响亮形） |
| null/OOB 解引用 | emit_load/store 裸访存 | -11 SIGSEGV | 233/229 + 文 | 无 |
| Try_op/Try_bare | :1221-1229 一带跳 ret_label 返 status | 返值形 | emit_c 非 fallible sa_panic(status) 文 "panic"；interp 返 fallible 值 | 无 |

新发现要点：ASM 无文之外，checked 算术与
growvec 三码 rc 形本身不等（裸 mov 码值/
169 旧码），补文前须先修 rc，否则文对 rc
错。Panic_msg 边界形：len 负/超长时 ASM
write 返 EFAULT/EINVAL 至多写有效前缀页、
interp bytes_of_ptr 失败给空文（interp.ml:
15529-15533 try 兜底）、emit_c fwrite 超长
读越界（UB，可能 SIGSEGV）——三端超长文
形现均未 pin，探针规格列边界形，收法列 PQ。

### 选项

| 选项 | 内容 | 改动面 | 风险/代价 |
|---|---|---|---|
| 3A 分段全补（推荐） | B0 修 rc（growvec mov 255/128、checked mov 239）；B1 动态文 helper（十进制转换+write 循环，Panic/Panic_msg/assert_eq 全形）；B2 内部固定码 rodata 整行（100/107/109/1215 push/extend、1216 reservation/extend、1402 form/UTF-8 拆标签、9001），各标签跳 helper 写整行 | emit_asm helper+标签改跳，约 15 处模板 | 体积：helper+串仅在含 panic 形程序发射（须发射条件扫描：Panic/Panic_msg/div/alloc 指令或相关 extern 在场；无则零增）；perf 冷路径；write 部分写须循环、EINTR 重试 |
| 3B 只补动态形 | B0+B1，内部码保持无文登记 | 小一档 | 内部文分叉常驻（div0/alloc 等高频形仍无文） |
| 3C 只补前缀 | `PANIC: code=<n> ` 无 msg | 动态转换仍须 | 半形文，收益低。不推荐 |
| 3D 保持登记 | ASM 无文成规格，sweep 三端比对时 ASM stderr 豁免 | 零 | 用户可见三端不一致常驻；rc 形不等（169/191/192）仍须单修，不随登记豁免 |
| 3E ASM 向下对齐另两端去文 | interp/emit_c 去文 | 大 | 与 B-lite 已实施方向相逆。拒绝 |

### 推荐与分段

取 3A 三段：B0 rc 修（pin 先红：growvec
push/extend/new、checked add/sub/mul 三名
ASM rc；1217 形 pin 锁 193 不动）；B1 动态文
（helper 设计：入参 code 有符号 64 位十进制
转换含 INT64_MIN、msg ptr/len、write-all
循环、恒补换行、exit 公式不变；Panic_msg
len 负/超长守卫与 PQ 裁定同段）；B2 内部文
（rodata 整行串含尾换行，unicode 拆
.Luni_panic_form/_utf8 两入口，growvec 各
标签给对应第二文——ASM 侧第二文本随 B2
一并收口）。abort/realloc40/stub99/SIGSEGV/
Try 形不入 B 段，登记+PQ。
三端对照口径（B 段后目标）：rc 全等（abort
信号形、SIGSEGV 守卫面、1217 OOM 除外登记）、
stdout 前缀全等、stderr 逐字节等（101 细节
后缀等价类除外）。

## 实施顺序汇总（待 muse 裁后）

1. 段 P-A 第二文本定点传文（emit_c，2A；
   2D 借码文视 PQ 裁定并入或次段）。
2. 段 P-B0 ASM rc 修（growvec/checked）。
3. 段 P-B1 ASM 动态文 helper。
4. 段 P-B2 ASM 内部文（含 unicode 拆标签、
   growvec 第二文）。
5. 段 P-C 101 等价类 pin + sweep 归一口径
   （可与 P-A 并行不同树，序在 iov walk 后
   按 83159）。
每段：fail-before pin（探针规格对应形）→
实施 → suite 名集对照（+pin/-0 预期）→
语料复扫 rc/stdout 口径不变预期、stderr
附带计数单列 → RESULT 登记。单次测试上限
10 分钟家规照旧。

## 风险总表

- 静默错值：三类均文/rc 面，无值面；唯一
  近邻风险是 ASM 补文 helper 写坏寄存器/栈
  致 panic 路径外行为变——helper 只在已决定
  exit 的冷路径调用、入参寄存器约定 pin+
  既有 ASM spot check 覆盖。
- 文分叉再漂移：补文后三端文表三处维护
  （interp 抛出点/emit_c 码表+定点文/ASM
  rodata），新增 panic 码须三处同步——pin
  以码表逐码三端形锁之，漏一端即红。
- 体积：emit_c +串数十字节/TU；ASM helper+
  串条件发射，无 panic 形程序零增（发射条件
  漏判后果为链接未定义标签响亮失败，非静默）。
- perf：全冷路径；checked/div/alloc 热路径
  仅改失败标签目标，指令数不变（B0）或失败
  侧多一跳（B2）。

## 待 muse 裁（PQ 清单，每问带推荐）

- PQ1 101 收法：1A 登记等价类（推荐，保
  82713）/ 1C interp 降级逐字等（改裁）。
- PQ2 第二文本：2A 定点传文 14 点（推荐）/
  2E 保持登记。
- PQ3 借码文 4 点（1402 null/OOMx3、yaml
  100x1）：传真实文正名（推荐，文案待裁）/
  保持借码登记。
- PQ4 ASM 补文范围：3A 全补三段（推荐）/
  3B 只动态形 / 3D 登记（rc 修仍做）。
- PQ5 ASM rc 修（growvec 255/128、checked
  239）是否独立先行段（推荐是，rc 先于文）。
- PQ6 Panic_msg 超长/负 len 三端守卫口径：
  对齐 interp 空文形（len<0 或越界不可读时
  文为空、仍出前缀行；推荐）/ 各端现形登记。
  emit_c fwrite 超长 UB 形建议至少钳 len。
- PQ7 ASM 守卫面（null/OOB SIGSEGV、malloc
  负返 null、heap 帽 16MiB）是否另立段；
  推荐登记另议，不混 panic 文段。
- PQ8 abort 三端形（ASM/C libc 信号 vs
  interp/C sa_std 134 文）维持残项19 P3
  登记（推荐）/ 入段统一。
- PQ9 Try_op 非 fallible 三端形（C panic
  status 文 / ASM 返 status / interp 返
  fallible）是否入 panic 段审计；推荐登记
  另议，先探针锁现形。
- PQ10 sweep stderr 纳入比对时机：P-A/P-B
  后纳入并以 101 等价类+abort+SIGSEGV
  known-fork 归一（推荐）/ 继续只比
  rc/stdout。

## 证据

- 文档：DESIGN 残项21-P1b 全文、RESULT
  残项22 P1b 节与语料节、DESIGN 残项19
  分叉二节。
- 源码现读：lib/interp.ml:21、1007、1044-
  1046、1242-1258、7559/7565、15254、15314、
  15521-15533、15608、21052、21101/21147、
  22325、24366-24369、24467-24470、25005-
  25008、30457-30465、31761、32463、36238-
  36299、41615、42528、42970-42973；
  lib/emit_c.ml:5790-5825、6348-6770、
  7120、7469-7554、7710、14007-14147、
  21614-21618、28032-28098、28489、29815、
  30236、30906-31025、37305、49515-49528、
  50880-50936；lib/emit_asm.ml:157-256、
  372-376、1008-1050、1221-1254、4878-4920、
  5012-5027、5533-5537、13075、13665-13689、
  15467-15594、68201-68216、70367-70379、
  127499-127502；bin/main.ml:443-445；
  test/test_sci.ml:136609-136680（r22 P1b
  pin 6 名）。
- 计数口径：grep 字面现读，emit_c sa_panic
  字面 72 含注释 1、模板点 71；101 点 35
  分组 3+1+25+6=35；第二文点 14=1+1+1+11。
- 本稿只新增本文档；lib/test 零改动。未推送、
  未发 relay、未改水位。
