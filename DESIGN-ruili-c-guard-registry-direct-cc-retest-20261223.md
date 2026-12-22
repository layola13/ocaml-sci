# DESIGN ruili-c guard 注册表直查 + emit_c 守卫 cc 墙钟复测口径（合并设计稿，2026-12-23）

muse relay 83331 派单：「emitc设计树挂起登记，不催放行。
改在已成功推过的panic设计分支上续段：guard注册表直查加
cc复测口径合并设计稿，推回读，不再新开隔离树。——muse」
本稿在既有分支 ruili-c-panic-residual-design 上续段，
基线 ba43ffe7bdfa81443cfc59f6bb46edc07afc0b9d（开工现读
核对 HEAD/分支一致、工作树干净）。纯静态设计：不实施、
不构建、不跑 suite、不运行任何探针/基准。原分别派在
挂起树 ruili-c-guard-registry-design /
ruili-c-emitc-guard-cc-design 的两设计段合并于此；
那两棵树与 corpus-timeout/tls-flaky/cap-loud5 等挂起树
未动。所有数字引 RESULT 原文并标注出处；估算明确标注
非实测。

## 0. 背景读数（引原文）

### 残项19 守卫 perf（整块发射时代）

出处：~/workspace/ocaml-sci-residual19/
RESULT-ruili-c-residual19-guard-perf-20261223.md
（基线 9be3fea9，478 语料、363 例双端可编译、
cc -std=c99 -O1 -lm 4 worker 3 轮中位、
微基准 cc -O2 9 轮中位、cc Ubuntu 13.3.0、nproc 4
共享 CPU）。

- 生成 C 全语料 +39.2%（27,961,106 -> 38,917,091 B）；
  受影响 240 例 +75.0%，均 +45,650 B/例；未受影响
  123 例差为 0，逐字节对账闭合。
- cc 编译墙钟 +10.2%（47.031s -> 51.812s，中位）。
- emit_c 生成墙钟 +1.4%，噪声内。
- 合法热路径：feof 7.71x（+13.0 ns/调用，FILE 注册表
  查找）、snprintf 2.51x（+52.1 ns/调用，格式扫描 +
  buffer 界查）、sscanf 1.37x（+18.5 ns/调用）、
  write +3.6%（+20.4 ns/调用）、access/fopen 噪声内。
- 该 RESULT 建议 3 即本稿 (a) 的源头：「FILE 注册表
  查找内联/小表直查」；建议 1（懒发射）、2（格式
  快速路径）已由残项22 实施。

### 残项22 懒发射 G2 + 格式快速路径后

出处：~/workspace/ocaml-sci-residual21-design/
RESULT-ruili-c-residual22-20261223.md
（基线 3ada00f，提交链 15eb42d/6b3f4cd/23ad78e/
b275acc；本树基线 ba43ffe 已含该实施，源码现读
r22_guard_chunks/r22_guard_direct 在 lib/emit_c.ml
2782/4279 行）。

- 守卫块拆 44 chunk（base + 41 helper + streams/
  ifaddrs 两状态表），按实际 extern 调用点选 chunk
  加依赖闭包、原顺序发射；need_registry 改由入选
  chunk 的 registry 标记决定。85 名单名程序 C 总量
  -41.4%；printf-only 81,276 -> 10,310 B，
  access-only 81,359 -> 6,631 B（无 registry），
  send 81,382 -> 47,163 B（cap+registry 保留）。
- 生成 C（363 集）39,913,752 -> 30,514,481 B
  （-23.5%）；受影响 240 例 -35.8%。
- **cc 墙钟改善未证**：中位 51.095s -> 52.597s
  （+2.9%）；复测一轮 53.146s -> 53.749s（+1.1%）；
  轮次漂移 52.5-64.3s（共享 CPU）。原文：「cc 墙钟
  改善未证、不冒认；C 体积回落为实测。」
- feof 快路（closed 墓碑表为空免锁）后约 1.36x
  守卫关（0.0759s -> 0.0132s，5M 次；每调用增量约
  +0.7ns，原 +13.0ns）；snprintf 约 1.34x
  （0.0878s -> 0.0463s，1M 次；约 +11.8ns/调用，
  原 +52.1ns）。
- 产物文件受影响子集 +3.4%（快路与 sa_panic 码表
  实际链入）；未受影响 123 例 C 各 +964/981 B
  （sa_panic 码表入每 TU）。

缺口即本稿两半：(a) 运行时注册表查询仍走
锁 + 函数链 + 哈希/线性扫描，残项22 只给 feof
（墓碑为空）与 snprintf（memo 命中）开了快路，
其余守卫（cap/cap_in/fread/dest 等）每调用仍全程
查表；(b) cc 墙钟在 C 体积 -23.5% 后仍测不出改善，
3 轮中位 + 共享 CPU 漂移的口径分辨力不足，
「未证」与「无改善」未区分。

## 1. 现状盘点（源码静态检索，本树 lib/emit_c.ml）

### 1.1 两套「注册表」，不可混谈

1. **分配注册表 sa_reg_\***（registry chunk，
   need_registry 门控，emit 点约 6032 行起）：
   exact-base 开放寻址哈希（sa_reg_tab/cap/n，
   sa_reg_hash 乘法哈希、线性探查、墓碑 ptr==1）、
   interior 页哈希（sa_reg_ptab，≤64KiB 块逐 4KiB
   页登记）+ 大块 base 排序表二分、derived 表
   （sa_derived_tab，越界形成指针，cap 8192）、
   1-entry 线程本地 memo（sa_reg_memo_base/size/
   const，代际戳 sa_reg_gen 配对）。查询入口
   sa_reg_lookup（约 6930 行）：**双重加锁**——
   sa_reg_lookup 取 sa_cx_glock 后调
   sa_reg_lookup_impl，后者调 sa_reg_lookup_ex
   再取一次（递归锁靠 TLS depth 计数，约 5861 行起）；
   lookup_raw 先查 memo（代际匹配的 exact/strict
   interior 命中免哈希；end 指针先查 exact 保相邻块
   语义），未中走 sa_reg_exact 哈希探查，再走
   sa_reg_interior_ex 页/大块扫描；lookup_ex_impl
   在 rem<0 时另调 sa_derived_check。守卫调用方
   拿到 rem（剩余字节）或 -1（未知外来指针）。
2. **FILE 流墓碑集 sa_cx_guard_closed/streams**
   （streams_state chunk，约 3520 行）：普通动态数组
   + 线性扫描 sa_cx_guard_set_has（O(n)，约 3538 行），
   set_add 线性去重后 realloc 倍增、release 存 n；
   set_del 末元填补、release 存 n。guard_stream
   （约 3576 行）只查 closed 墓碑集、不查 live 集
   （live 集仅维护）；残项22 快路：closed_n acquire
   读为 0 时免锁直过，>0 时取 glock 线性扫描。
   ifaddrs 头集共用同一 set_* 三件套。

### 1.2 守卫侧查询调用点

r22_guard_chunks 中 registry 标记为 true 的 chunk
共 10 个（静态检索现读）：cap、cap_in、fread、
cap_in2、bad_ptr、ioctl、line_slots、poll、dest、
snprintf_buf。它们经 sa_reg_lookup 查 rem、经
sa_derived_find 查 derived（开放寻址哈希探查，
表未分配时 !sa_derived_cap 直接返 0）。查询顺序
分两类，响亮形依赖之：

- **lookup 先行**：cap（2837 行 rem<0 才查 derived
  与 wild）、cap_in、fread、cap_in2（readlink/
  getcwd/fgets/realpath 形，rem<0 才查 derived）。
  已知块内指针永不 consult derived。
- **derived 先行**：dest（3783 行 derived 命中即
  响亮，后查 rem）、bad_ptr（3381 行 wild/derived
  即响亮，不查 rem 但 derived 表在 registry chunk
  故标记 true）、poll、line_slots、snprintf_buf
  （4163 行 derived 先行、memo 快路、再 lookup；
  慢路测长后二次 lookup）。

注意既有形态：多处 sa_derived_find 在 glock 外
调用（cap 在 lookup 解锁后、dest/snprintf_buf
全程锁外），与并发 derived_insert（glock 内）
的竞态是既有登记面，本稿直查不得扩大之（见 2.4）。

### 1.3 need_registry 与 chunk 闭包现状

need_registry（约 6017 行）= has_mem_inst ||
has_alloc_inst || core_declared || builtin_stage ||
mem_declared || 入选 chunk 有 registry 标记。
r22_selected 由实际 Call 指令的 extern 名经
r22_guard_direct（81 名映射，sa_global_* 4 名保
声明粒度触发 store_out）收集、再对 chunk 依赖表
迭代闭包；发射按 r22_guard_chunks 原顺序（即依赖
序）过滤。registry chunk 发射点（约 6032 行）早于
guard chunk 发射点（约 7857 行），故 guard helper
文本可直接引用 sa_reg_memo_*/sa_reg_gen 等
registry 符号——snprintf_buf 的 memo 快路已如此。
漏依赖后果为 cc 未定义符号响亮失败，非静默错值
（残项22 RESULT 原文）。

### 1.4 热路径成本构成（定性，非实测）

- feof 类：墓碑为空已免锁（残项22 后约 1.36x）；
  任一流 fclose 过（closed_n>0）后，每次 stream
  守卫回落 glock + O(closed_n) 线性扫描。此形
  无实测读数（残项19/22 微基准均墓碑为空形）。
- cap/write 类：每调用双重 glock（TLS depth 增减
  + 原子 CAS/交换）+ memo 谓词 + （memo 未中时）
  exact 哈希探查/interior 扫描 + （rem<0 时）
  derived_check 与调用方 derived_find 双探查。
  write 微基准 +20.4 ns/调用（残项19）含此全程。
- snprintf 类：memo 命中已免锁（约 1.34x）；
  双 buffer 交替（memo 抖动）或外来 buffer 形
  回落全程 lookup，无实测读数。
- dest/sscanf 类：derived 先行 + lookup，
  sscanf +18.5 ns/调用（残项19，含格式模拟）。

## 2. (a) guard 注册表直查设计

总原则：**直查只做「可证明等价的免锁捷径 +
单锁化」，不换表、不改语义、不改响亮文案与顺序；
任何不确定（未命中、代际变化、形状存疑）一律
回落现有全程路径。** 分四档，推荐 D1+D2 先行，
D3 待探针读数，D4 登记不做。

### 2.1 D1 memo 直查泛化（推荐先行）

把 snprintf_buf 内已验证的 memo 谓词抽为内联
helper，新 chunk `reg_direct`（registry 标记
true，依赖 base，置于 base 之后、cap 之前，
保原顺序即依赖序）：

```c
static SA_UNUSED SA_INLINE int sa_cx_guard_memo_rem(
    const void *p, int64_t *rem) {
  if (sa_reg_memo_base &&
      sa_reg_memo_gen ==
          __atomic_load_n(&sa_reg_gen, __ATOMIC_RELAXED) &&
      (uintptr_t)p >= (uintptr_t)sa_reg_memo_base &&
      (uintptr_t)p - (uintptr_t)sa_reg_memo_base <
          sa_reg_memo_size) {
    *rem = (int64_t)(sa_reg_memo_size -
                     ((uintptr_t)p -
                      (uintptr_t)sa_reg_memo_base));
    return 1;
  }
  return 0;
}
```

谓词与 snprintf_buf 现文本逐字同形（strict
interior + exact，end 指针不命中——end 形须走
exact 查相邻块，与 lookup_raw 既有语义一致）。
接入点按 1.2 两类分：

- lookup 先行类（cap/cap_in/fread/cap_in2）：
  memo 命中即以 rem 走原 over 判定，跳过
  lookup 与 derived（原路径 rem>=0 本就不查
  derived，等价）。未命中走原 lookup 全程。
- derived 先行类（dest/snprintf_buf/line_slots/
  poll）：derived 检查保留在前（表未分配时一
  次 load 即过；已分配时哈希探查），其后 memo
  命中跳 lookup。snprintf_buf 改用共用 helper，
  谓词不变。bad_ptr/ioctl 不查 rem，不接 D1
  （ioctl 查 rem>=0 形可接，见 GQ2）。

依赖闭包交互：cap/cap_in/fread/cap_in2/dest/
snprintf_buf/line_slots/poll 的依赖表各加
reg_direct；need_registry 不变（这些 chunk 本
就标记 true，reg_direct 亦 true，双保险）。
懒发射子集只多一个约 15 行 chunk；不选这些
chunk 的程序（printf-only/access-only/feof-only）
生成 C 逐字节不变——此为探针判据之一。
生成期固化面：chunk 文本静态、选择在 emit 期
由调用点决定，无运行时开关，无新 extern 名，
85 名 pin 面不变（结构 pin 需加 reg_direct
存在/依赖在先两项，实施段随报）。

语义等价论证：memo 命中证明 p 在代际未变的
已登记块 strict interior/exact 处，rem 与
lookup_raw memo 分支返回值逐字相同；代际协议
（任一 registry 变异 bump gen、memo 失效规则）
为既有机制，snprintf 快路已依赖之。并发下
gen 读后、rem 使用前另一线程 free 该块：
与 snprintf 快路同形——守卫判定基于调用时刻
快照，被守 libc 调用本身与并发 free 竞态本为
UB 面，不新开。响亮形：命中形只会走原 over/
too-small 判定，文案与 exit 形不变；未命中形
全程原路径。

预期收益（估算，非实测）：cap/write 热形省
双重 glock + 函数链，量级参照 feof 免锁后
增量 +13.0ns -> +0.7ns（残项19/22 原文）与
snprintf memo 命中省约 40ns/调用（同出处）；
write 形 syscall 主导，相对收益小；纯用户态
cap 形（send 小包）相对收益大。须探针实测
后才可报数。

### 2.2 D2 lookup 单锁化（推荐与 D1 同段）

sa_reg_lookup 现双重取锁（1.1）。新增守卫专用
入口或直接改 sa_reg_lookup 本体：取锁一次调
sa_reg_lookup_ex_impl（其内 derived_check 与
lookup_raw 均假定锁内，与现状一致）。改本体
影响全部调用方（mem/funnel 面亦经此入口），
语义逐字等价（递归锁 depth 少一层，无重入
依赖点——实施段须静态检索确认无调用方在
持锁状态下依赖 depth>1 的解锁语义）。保守形：
只加 sa_cx_guard_reg_lookup 单锁入口、守卫
chunk 改调之，mem 面不动。推荐保守形（GQ3），
diff 面限 guard chunk 文本。

### 2.3 D3 closed 墓碑集哈希化（待读数，不先行）

closed_n>0 后 stream 守卫 O(n) 线性扫描 +
glock。方案：closed 集换开放寻址哈希（键
FILE*，墓碑删除标记与空槽区分，负载 >1/2
倍增重哈希），set_has 形接口不变、streams/
ifaddrs 集不动（或三集共用哈希实现，GQ4）；
closed_n 的 release 存/acquire 读快路谓词
不变；stream_open 清墓碑（地址复用）语义
不变；仍在 glock 内查（免锁哈希查需发布
协议，见 2.4，不做）。收益只在「关过流 +
高频 stream 调用 + 墓碑多」形，当前无实测
读数；先以探针规格 P-G4 量此形，再裁是否
实施。估算（非实测）：墓碑 ≤8 时线性扫描
与哈希同量级，哈希化主要防病态大 n。

### 2.4 明确不做（风险登记）

- **免锁 exact 哈希直查**：sa_reg_grow 换表
  （tab/cap 非原子发布）、add/remove 并发写
  槽、墓碑复用，免锁探查需 seqlock/代际双读
  + 发布序改造，触 registry 核心协议；收益
  相对 D1（memo 命中已覆盖同块重复形）边际，
  风险不成比例。登记为远期项，须单独设计段。
- **derived 表免锁化/合并探查**：derived_find
  锁外调用为既有竞态面；D1 不扩大、不顺手修，
  修须单独裁决（GQ5）。
- **生成期常量 buffer 守卫消去**（@const 直接
  实参、已知 rem 与常量 len 时 emit 期判定）：
   provenance 经变量即失，适用面窄且触调用点
  发射逻辑，登记 GQ6 不先行。
- **格式串 memo**（printf_fmt 按 fmt 指针缓存
  校验结果）：非注册表面，snprintf 残余
  +11.8ns/调用含格式扫描，但缓存失效面
  （fmt buffer 被改写）需单独论证，不混入本段。

### 2.5 风险与回退

- memo 谓词抽取改文本：snprintf_buf 改用共用
  helper 后须逐字核谓词等价，pin 形（残项22
  快速路径 5 pin）全过为实施判据。
- chunk 依赖漏加 reg_direct：cc 未定义符号
  响亮失败，85 名逐名 emit+cc 核可捕获
  （残项22 已有此核法）。
- 回退：D1/D2 均为 chunk 文本级改动，单
  checkpoint 可整段 revert；生成 C 对照
  （非目标程序逐字节不变、目标程序只多
  reg_direct chunk 与调用点文本差）为回退
  判据。无数据格式/持久状态，回退无迁移面。

## 3. (b) cc 墙钟复测口径设计

### 3.1 要回答的问题与变体矩阵

问题：懒发射（C -23.5%）与后续直查对 cc 墙钟
的改善是否成立；残项22 口径（3 轮中位、整语料
4 worker 墙钟、共享 CPU 漂移 52.5-64.3s）分辨力
不足以区分「无改善」与「改善被噪声淹没」。

变体（同机同语料、各自 worktree 构建 sa 后
生成 C，C 文件落盘后 cc 阶段与 emit 阶段分离
计时）：

| 变体 | 定义 | 用途 |
|---|---|---|
| V0 | 守卫关临时补丁（残项19 三处补丁形，不提交） | 守卫总代价下界 |
| V1 | 懒发射前头（残项19 基线 9be3fea9 形） | 整块发射对照 |
| V2 | 懒发射+快路头（残项22 b275acc 形） | 现状 |
| V3 | V2 + 直查 D1/D2 候选（实施段头） | 直查 cc 非退化核 |

主对照 V1->V2（懒发射 cc 改善是否成立）、
V2->V3（直查 cc 非退化）；V0 只作量级锚，
不进判定。历史头构建若与本机工具链不兼容，
以「V2 生成 C 人工拼回整块」替代 V1 须登记
口径变更并经 muse 裁（CQ1）。

### 3.2 样本集

- 主集：478 语料中 363 例双端可编译交集
  （残项18/19/22 同口径冻结清单，hash 随报），
  分层报：受影响 240 例、未受影响 123 例
  （未受影响集 cc 差应为噪声，作阴性对照——
  其比值偏离 1 的程度即本轮噪声标尺）。
- 分层辅集：按入选 guard chunk 数 / 生成 C
  体积四分位分层，报各层配对比值，防总量被
  大文件主导掩盖小文件改善（printf-only 形
  C 81,276 -> 10,310 B 的 cc 差在总量中被稀释）。
- 单名合成集：85 守卫名逐名最小程序
  （残项22 已有生成法），只报 C 体积与
  -fsyntax-only 时间，不进主判定。

### 3.3 计时协议（噪声控制为核心）

1. **逐文件配对计时为主口径**：363 例逐例
   编译各变体 C，变体序逐例交替（AB/BA 轮换，
   防序效应），每例每变体 3 次取中位；聚合报
   总和比、逐例比值几何均值、配对差中位。
   整语料 4 worker 墙钟降为辅口径（吞吐形，
   与残项19/22 读数可比），7 轮 ABBA 交替
   取中位（原 3 轮不足，漂移原文见 0 节）。
2. **环境固定**：同机、cc 版本与旗标固定并
   随报（主口径 -std=c99 -O1 -lm，残项18
   sweep 形；辅 -O2 shipping 形只报不判）；
   nproc/worker 数固定；记录每轮 loadavg 与
   起止时刻，预注册作废规则：轮内 loadavg
   超阈值（CQ2 定值）整轮作废重跑，不事后
   挑轮。taskset 绑核若可用则用并登记，
   不可用登记共享 CPU 事实。
3. **缓存**：每变体先 1 轮热身丢弃（页缓存/
   cc 自身缓存热），不 drop_caches（无权限
   假设）；C 文件预生成落盘，cc 计时不含 emit。
4. **阶段分离**：每例另测 -fsyntax-only
   （前端解析面，懒发射直接作用面）与全编译
   链接（-c + 链接分开报），区分「解析省」
   与「代码生成/链接不省」——残项22 产物
   +3.4% 提示后段可能反噬，此分离为定位项。
5. **双指标**：生成 C 字节（确定量，逐例
   对账）、产物文件字节与 text+data+bss
   （未 strip，残项19 口径）、cc 墙钟（统计量）。
   C 体积差为 0 的子集 cc 差直接作噪声读数。

### 3.4 判定阈值（预注册，实施/复测段不得事后改）

- **改善成立**：主口径配对总和比 ≤0.97 且
  逐例比值 95% 置信区间（配对 bootstrap 或
  符号秩，方法随报）上界 <1.00，且阴性对照
  集比值在 [0.98, 1.02] 内（噪声标尺合格）。
- **未证**：置信区间跨 1.00，或效应 |比-1|
  <3%，或阴性对照不合格。报「未证」不报
  「无改善」。
- **退化**：配对比 ≥1.03 且置信区间下界
  >1.00。
- V2->V3 直查对照用**非退化判据**：配对比
  置信区间上界 ≤1.02 即过（直查收益在运行
  时微基准，不在 cc；C 体积预期微增
  reg_direct chunk，逐例对账登记）。
- 运行时微基准（直查主判据）：残项19 六形
  （feof/snprintf/sscanf/write/access/
  fopen+fclose，-O2 9 轮中位、双端输出逐字
  校验先行）+ 新增形：墓碑非空 feof
  （先 fclose 他流）、多墓碑 feof（64/1024）、
  双 buffer 交替 snprintf（memo 抖动）、
  cap write 已登记 buffer 命中/外来 buffer
  未命中/derived 越界响亮形。改善成立：
  目标形增量 ns/调用下降 ≥30% 且非目标形
  不退化 >5%（噪声内形除外，登记）。

### 3.5 成本与纪律

逐文件配对 363 例 × 变体数 × 3 次单例 cc，
单次命令分片跑、每片 ≤10 分钟（家规单次
测试上限），原始读数落 .tmp 并随 RESULT
报中位/区间/轮次原文；不改 lib/test 测
V0-V2，V3 在其实施分支测。复测段本身不
实施优化、不顺手改旗标口径。

## 4. 待 muse 裁决问题清单

### guard 直查（GQ）

- GQ1 直查档位：D1+D2 先行、D3 待 P-G4 读数、
  D4/免锁 exact 登记不做。**推荐：如拟。**
- GQ2 ioctl 接 D1（rem>=0 判定形）与否：
  ioctl 非热形，接入多一依赖边。**推荐：
  不接，保 diff 面最小；line_slots/poll 同理
  可议，推荐只接 cap/cap_in/fread/cap_in2/
  dest/snprintf_buf 六 chunk。**
- GQ3 D2 形：守卫专用单锁入口 vs 改
  sa_reg_lookup 本体。**推荐：专用入口，
  mem 面零触。**
- GQ4 D3 若实施，closed 集单独哈希 vs 三集
  共用哈希实现。**推荐：单独，streams/ifaddrs
  不动。**
- GQ5 derived_find 锁外竞态既有面：本段
  登记不动 vs 顺手收进 glock（性能回退面）。
  **推荐：登记不动，单独裁。**
- GQ6 生成期常量 buffer 守卫消去登记为
  后续设计段与否。**推荐：登记，不排期。**

### cc 复测口径（CQ）

- CQ1 V1 历史头重建 vs 人工拼回整块替代。
  **推荐：优先历史头 worktree 重建；不可行
  再议替代并登记口径变更。**
- CQ2 loadavg 作废阈值与绑核要求。
  **推荐：1 分钟 loadavg > nproc 即作废该轮；
  taskset 可用则绑、不可用登记。**
- CQ3 判定阈值 3% 效应线与非退化上界 1.02
  是否合意。**推荐：如拟，预注册不事后改。**
- CQ4 -fsyntax-only 分离与单名合成集进
  复测段与否（成本面）。**推荐：进，只报
  不判。**
- CQ5 复测段排在直查实施段之前（先证
  V1->V2）还是合并一轮测 V1/V2/V3。
  **推荐：合并一轮，变体矩阵一次跑齐，
  省机器时且同噪声环境可比。**

## 5. 声明

本稿纯静态设计：未实施、未构建、未跑 suite、
未运行探针/基准、未推送（watch 核推回读）、
未发 relay、未改水位；挂起树与残项11/
inventory166/169/resweep99/hello/SAB 未碰；
lib/test 零改动。探针规格见同段
PROBE-SPEC-ruili-c-guard-registry-direct-cc-retest-20261223.md。
