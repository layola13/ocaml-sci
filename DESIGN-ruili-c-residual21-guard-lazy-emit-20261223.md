# DESIGN ruili-c 残项21-1 守卫懒发射静态设计（2026-12-23）

muse relay 82669 派单第二项：残项21 第一项
（守卫懒发射，只发射实际用到的 guard helper）
的静态设计。只读既有 RESULT/DESIGN 与静态源码，
不构建、不跑 suite/语料、不改 lib/。基线残项20
头 f6935efcfa3a97e12ebb99fdf51342f4d89ec4c4
（开工现读核对 HEAD 一致、工作树干净）。行号
均为该头现读；perf 数字引残项19 守卫 perf
RESULT 原文并注明出处。

## 结论先行（推荐）

- **推荐 G2 按 helper 懒发射 + 依赖闭包表**：
  现整块模板拆为 43 个 helper chunk（+9 个状态
  全局随所属 helper），引用收集以实际调用点
  为准（extern callee 名 -> guard/post/open
  条件调用所引 helper），闭包按依赖表补齐，
  按原块相对顺序发射子集。原顺序即依赖顺序
  （静态核对见下），子集保序则无需前向声明。
- **need_registry 改由实际用到的 helper 依赖
  决定**，不再因声明任一守卫名就拉 registry：
  只用 L1 null 检查（如 access）的程序可同时
  省掉 registry 块，这是单例体积的大头
  （printf-only 例 77,229 B 中 registry 与
  守卫块各约一半，见下量测）。
- 语义与响亮形不变论证：helper 均为 static
  SA_UNUSED、无构造器、无外部调用者（与 core
  弱定义「声明即发射、链接 runtime 可调用」
  不同，prelude-ondemand RESULT 已立此区分）；
  发射的 helper 文本与调用点语句逐字不变，
  只是省略可证无引用的 chunk。依赖表若漏项，
  后果是 cc 未定义符号响亮失败（非静默错值），
  suite + 语料 cc 全量可捕获。
- 预期收益只在生成 C 体积与 cc 墙钟；运行时
  热路径（feof 7.71x、snprintf 2.51x，残项19
  perf RESULT）不因懒发射改变，那是格式快速
  路径/注册表查找的账，登记为后续项、不混报。

## 现形（静态量测）

### 发射触发：声明粒度，非调用粒度

- 守卫名表 r18_guard_externs 共 85 名
  （lib/emit_c.ml:2735-2762，cap/L4/L1/L6/L2/
  L3/L5 簇注释分组，残项20 增 read/fread 形
  已在表内）。
- r18_declared = 任一声明 extern 在表内
  （4340-4341）；need_registry 含 r18_declared
  （4342-4344）；守卫块 `if r18_declared then
  emit {|...|}` 单块整发（6178-7337）。
- 调用点守卫则按 callee 名逐点发射：r18_guard
  match（49835-50243）、r18_post 登记语句
  （50243-50262：fopen/fdopen/tmpfile->
  stream_open、freopen->freopen_post、
  getifaddrs->ifaddrs_open）、open accmode
  条件调用（49826-49834，残项20 E3）。调用点
  分支只对无 body 的 extern callee 生效
  （49682 一带 has_body 分流），故声明未调用、
  或只调用一个守卫名，都拉整块 + registry。
- core helper 内引用：sa_cx_guard_store_out 被
  sa_global_* core helper 模板调用 4 处
  （27869、27891、27909、27940）。core 块按
  声明发射（core_present 7452、弱定义可被链接
  runtime 调用），故 store_out 的触发必须保留
  声明粒度（sa_global_u64_get/set_once/add、
  sa_global_bytes_get 在守卫名表 L5 簇，
  2760-2762），不能只看 SA 调用点——残项19
  守卫关补丁漏此 4 处曾致 14 例 cc 链接失败
  （perf RESULT 方法节），是现成反例证据。

### 块体积与簇构成（模板源量测）

守卫块 6178-7337 共 1160 行、模板源 37,474 B；
registry 块 4355-5408 共 1054 行、38,573 B
（awk 现读，含 OCaml 模板行本身，生成 C 量级
同此）。簇构成（按源码注释簇界切分）：

| 簇 | 行段 | 行数 | 模板 B | helper |
|---|---|---|---|---|
| base（loud/wild + extern 声明） | 6178-6214 | 37 | 1,669 | 2 |
| cap（cap/cap_in/fread） | 6215-6377 | 163 | 5,602 | 3 |
| L1/L4（open_accmode/null_string/mode/socket/lseek/execvpe/truncate） | 6378-6519 | 142 | 4,321 | 7 |
| L6（bad_ptr/accept/clock/fcntl/ioctl/line_slots/stat_buf/poll/select） | 6520-6667 | 148 | 5,407 | 9 |
| L2 stream（set_has/add/del、stream/open/close、freopen_post + 6 全局） | 6668-6763 | 96 | 3,378 | 7 |
| L3 fmt（fmt_loud/fmt/printf_fmt/dest/is_ws/scan_spec/scan_conv/scan_stream/sscanf/snprintf_buf/snprintf/sprintf） | 6764-7303 | 540 | 15,937 | 12 |
| L5（ifaddrs_open/freeifaddrs + 3 全局、store_out） | 7304-7337 | 34 | 1,160 | 3 |
| 合计 | 6178-7337 | 1160 | 37,474 | 43 |

L3 一簇占块 43% 字节（15,937/37,474），其中
scan 半（scan_stream/sscanf 一带）与 printf 半
互不引用——簇粒度懒发射对 printf-only 例仍
留 15.9 KB，是选 G2 而非 G1 的主要理由。

### helper 依赖（静态引用核对）

- 全簇共用 base：sa_cx_guard_loud（块内 37 处
  引用）、sa_cx_guard_wild（16 处）。
- registry 依赖（sa_reg_lookup 8 处、
  sa_derived_find 9 处）只出现在 cap 簇、L6 的
  stat_buf、L3 的 dest；L1/L4、L2、L5、base
  不查 registry（逐簇 grep 现读）。glock/
  gunlock（L2/L5 状态表用）定义在无条件
  prelude（4237 一带），不构成门控依赖。
- 跨簇依赖：L5 ifaddrs_open/freeifaddrs 用
  L2 的 set_has/add/del；freopen_post（L2）用
  stream_open/close；snprintf/sprintf 用
  printf_fmt + snprintf_buf；scan_stream/sscanf
  用 fmt/is_ws/scan_spec/scan_conv/dest；
  execvpe/truncate/mode 用 null_string；
  accept/clock/fcntl/ioctl/select 用 bad_ptr；
  fmt 族用 fmt_loud。全部为「后定义者引用先
  定义者」，原块顺序即拓扑序（逐 helper 核对
  定义行序与引用，无前向引用）；base 内
  `struct stat;` 前向声明与 fcntl/getsockopt
  extern 声明（6197-6200）须随 base 或随
  stat_buf/fcntl/cap 任一使用者发射。
- 状态全局：stream/closed 两表 6 全局
  （6668-6673）、ifaddrs 表 3 全局
  （7304-7306），零初始化、无构造器，只被
  所属 helper 触碰；省略未用表无可观测差。

### perf 基线（残项19 实测，引原文）

RESULT-ruili-c-residual19-guard-perf-20261223.md：
478 语料 363 可编译、240 例声明守卫名受影响；
生成 C 全量 27,961,106 -> 38,917,091 B
（+39.2%），受影响子集 +75.0%、均 +45,650 B/例；
cc 墙钟中位 47.031s -> 51.812s（+10.2%，
-O1 4 worker 3 轮）；emit 墙钟噪声内；产物
文件受影响子集 +8.2%（未用守卫函数被 cc
丢弃）。极端例：只声明 printf 的最小程序
C 5,164 -> 77,229 B。残项20 后守卫块又增
cap_in/fread/open_accmode 三 helper（已含在
上表量测内），perf 数字为残项18 头口径，
对拍时须同机同语料重测基线、不得直接拿
旧数比新头（见对拍口径）。

## 方案

### 粒度选项

- **G1 簇粒度**：单块拆 7 chunk，flag 由调用
  名所属簇决定。改动最小；printf-only 仍留
  L3 15.9 KB + registry（dest 在 L3 内查
  registry，簇粒度下 registry 不能省），
  单例收益约半。作回退档。
- **G2 helper 粒度（推荐）**：43 chunk +
  依赖表 + 闭包。printf-only 只留 base +
  fmt_loud/fmt/printf_fmt（约 1.7+3.5 KB 量级，
  模板行段估算）且不拉 registry，77 KB 量级
  回到 11 KB 量级；access-only 只留 base +
  null_string 且无 registry；feof-only 留
  base + L2 stream 子集。代价：依赖表维护，
  新增守卫 helper 必须登记 chunk 与依赖
  （漏登记 = cc 响亮失败，见风险）。
- **G3 混合**：簇拆 + L3 内分 printf/scan/
  snprintf 三子块、L2 状态单列。收益接近 G2、
  表更小；但子块界与 helper 界不一致、长期
  维护两套界。不推荐，除非 muse 嫌 G2 表大。

### 引用收集点

1. 扫描 m.insts 的 Call 指令，callee 解析与
   调用点发射同口径（find_sig + 无 body 才算
   extern 调用），名 -> 直接 helper 集映射表
   与 r18_guard/r18_post/open 条件调用三处
   match 一一对应（映射表即三处 match 引用的
   helper 名静态清单：cap/cap_in/fread/mode/
   null_string/socket/lseek/execvpe/truncate/
   accept/clock/fcntl/ioctl/line_slots/
   stat_buf/poll/select/bad_ptr/stream/
   stream_close/printf_fmt/scan_stream/
   snprintf/sprintf/sscanf/freeifaddrs/loud/
   wild + post 的 stream_open/freopen_post/
   ifaddrs_open + open_accmode）。
   收集与发射共用同一映射来源是防漂移关键：
   实施时映射表放一处、调用点 match 不动，
   pin 用 emit-text 逐名核（见对拍）。
2. store_out 例外：sa_global_* 四名声明即
   触发（core 弱定义面），不看调用点。
3. 间接调用（Call_indirect）现无守卫语句，
   懒发射不改变此登记面；被间接调用的守卫名
   若无直接调用点，helper 不发射、语义与
   现形同（现形亦无守卫、只有未用块）。
4. 闭包：直接集按依赖表传递补齐（base 恒入
   只要任一 helper 入选；set_* 随 L2/L5 状态
   helper 入；dest 入则 registry 入，见下）。
5. 发射：入选 chunk 按原块相对顺序输出，
   文本逐字不变；无入选则整块不发（现
   r18_declared 为假的形）。

### need_registry 重算

- 现：need_registry 含 r18_declared（声明
  粒度）。改：含「入选 helper 中有 registry
  依赖者」（cap/cap_in/fread/stat_buf/dest
  及其闭包），其余触发（mem 指令/alloc/core
  声明/builtin stage/mem 声明，4342-4344）
  不动。
- 安全性审计点：registry 块同时承载 const
  注册（sa_reg_init 随 need_registry 门控，
  48810 一带）与 shadow/derived 表。若程序
  只因守卫声明拉 registry、且入选 helper 不
  查表，则 const 注册无读者（查 const 者只有
  registry 消费者与 core/mem 面，后者自带
  触发）；prelude-ondemand 已立同型论证
  （无 registry 时无处查 const）。实施段须
  pin 一例：声明 access + const + 调用
  access，生成 C 无 registry 且行为不变；
  及一例 cap 名（send）仍拉 registry。
- sa_reg_init 定义随 registry 门控的现形
  不动，避免无 registry 时悬空引用。

### 预期回落估算口径（估算，非实测）

- 单例：入选 chunk 模板 B 之和 + registry
  是否入选（38.6 KB 量级）即生成 C 守卫增量；
  printf-only 77,229 -> 约 11 KB 量级
  （5,164 基底 + base/printf 子集约 5 KB，
  registry 省），access/feof 类同理个位数 KB。
- 语料：受影响 240 例现均增 45,650 B（残项19
  口径）。若入选子集平均保留守卫块 25% 且
  半数例省 registry，则全量 C 增幅由 +39.2%
  回落到约 +10-15% 量级；cc 墙钟增幅按
  「守卫归因部分与 C 字节近似线性」估由
  +10.2% 回落到约 +3-5% 量级。两数均为
  口径估算，实施段以同机同语料对拍实测
  为准，不预认。
- 产物文件增幅（现 +8.2%）预期基本不变：
  未用 helper 本就被 cc 丢弃，懒发射省的是
  C 源与 cc 前端时间，不是产物。此点须在
  RESULT 明记，防误读为产物优化。
- emit 墙钟：收集为 insts 一遍扫描 + 表查，
  量级同现有 inst_exists 扫描，预期噪声内；
  对拍一并测。

## 残项21 放行后实施步骤与对拍口径

1. fail-before pin（emit-text）：printf-only
   生成 C 现含 sscanf/stream helper 与
   registry（红），access-only 现含整块（红）；
   send 例含 cap+registry（绿，防过度裁剪）。
2. 实施：拆 chunk + 依赖表 + 收集 + registry
   重算，调用点语句与 helper 文本逐字不动；
   分 checkpoint：先 G1 簇拆保序（行为等价
   可验），再 G2 helper 化，或一步 G2 由
   muse 裁（见待裁）。
3. suite 全量名集对照：预期 +emit-text pin
   名、-0，既有守卫 pin（r18/r19/r20）全绿
   ——响亮形不变的直接证据。
4. 语料对拍：478 例同口径复扫，mismatch
   预期不变（残项20 后 9 例逐名同），
   cc_fail/buildc_fail 0（依赖表漏项在此
   显形）；perf 对拍同残项19 方法（同机、
   363 可编译集、cc -O1 4 worker 3 轮中位、
   emit 5 轮中位、开/关交替序），基线为
   实施前头同机重测，不用残项19 旧数直接比；
   报 C 总量/受影响子集/单例极端形三口径。
5. RESULT 登记：保留率实测、registry 省例
   计数、产物增幅不变的明记。

## 风险

- 依赖表漂移：新增守卫名/helper 时漏登记
  映射或依赖 -> 生成 C 未定义符号、cc 响亮
  失败（非静默），suite/语料 cc 捕获；但
  语料未覆盖的守卫名组合可能漏网——mitigation
  是 emit-text pin 逐守卫名各一例（85 名
  逐名生成 + cc 语法核，实施段定成本），
  或映射表与调用点 match 同源生成。
- 过度裁剪 registry：见上审计点，pin 两例
  锁形；若 muse 不放心，可保守保留
  r18_declared 拉 registry（只省守卫块，
  单例收益减半、语料收益大部保留）。
- 状态表省略：stream/ifaddrs 表只被 helper
  触碰已核；fopen 声明未调用而 fclose 调用
  的形，stream_close 入选带入状态表与
  set_*，闭包覆盖。
- Windows 形：守卫块内 #if 分支随 chunk
  原样保留，懒发射不改条件编译面；本机
  对拍只验 Linux 形，Windows 登记未验。

## 待 muse 裁

1. 粒度：G2 helper（推荐）/ G1 簇 / G3 混合；
   实施一步到位还是 G1->G2 两 checkpoint。
2. need_registry 是否随入选 helper 重算
   （推荐是），还是保守保留声明触发。
3. 逐名 emit-text+cc pin（85 名）是否入
   实施段，还是只抽代表名（每簇 2-3 名）。
4. 格式快速路径与 FILE 注册表小表直查
   （残项19 建议 2/3）是否同属残项21 后续
   项、序如何（本稿只做懒发射，不混报
   运行时收益）。

## 证据

- 源码现读：lib/emit_c.ml:2735-2762（85 名）、
  4237（glock 无条件）、4340-4344（触发）、
  4355-5408（registry 块）、6178-7337（守卫
  块，簇界与 helper 定义行见上表）、7452
  （core_present）、27869/27891/27909/27940
  （store_out 四引用）、48810（sa_reg_init
  门控）、49682（has_body 分流）、49826-
  50262（调用点三 match）。体积为 awk 模板
  源量测（守卫块 1160 行 37,474 B、registry
  1054 行 38,573 B）。
- 文档：RESULT 残项19 守卫 perf（+39.2%/
  +10.2%/feof 7.71x/snprintf 2.51x/printf-only
  77,229 B/守卫关补丁漏 store_out 反例）；
  RESULT 残项20（cap_in/fread/open_accmode
  入块、mismatch 9）；RESULT prelude-ondemand
  （static 块按需发射先例与 core 弱定义区分）。
- 本稿只新增本文档；lib/test 零改动，未构建、
  未跑 suite/语料。未推送、未发 relay、未更新
  水位；挂起树与 held 项未碰。
