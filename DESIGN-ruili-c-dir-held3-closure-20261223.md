# DESIGN ruili-c mismatch DIR held3 收口（2026-12-23）

muse relay 83256 派单原文：「cap-loud5设计树挂起
登记，不催放行。转独立段：mismatch DIR held3收口
设计加探针规格，新隔离分支推回读，不动挂起树。
——muse」
工作区 ~/workspace/ocaml-sci-dir-held3-design、分支
ruili-c-dir-held3-design、基线 abort 设计头
b5f84a898b6d08f85a7546a7a150efa646fe9328（开工现读
核对 HEAD/分支一致、工作树干净、磁盘 113G；已读
该树 AGENTS.md）。本稿纯静态设计：只读既有文档与
源码文本（grep/读行/md5 核对字面量），不改 lib/ 与
test/、不构建、不跑 suite、不运行探针或树内程序、
不推送、不发 relay、不改水位；挂起树
（cap-loud5/residual21/residual24 等）与残项11/
inventory166/169/resweep99/ococ hello 未碰。
行号/计数本头现读；静态推断标「未实测」，与既有
RESULT 实测读数分开。

既有依据：DESIGN-ruili-c-residual18-mismatch104-
classification-20261223（L5 簇与分类全表）、
RESULT 残项18/20/22/23（语料478 mismatch 演进）、
RESULT inventory151 closedir / inventory168
readdir（两名真实现段与 DIR 来源边界登记）、
DESIGN/RESULT abort 信号文本（AB0-AB2）、DESIGN
panic 残差收口（B0/PQ 裁定登记）。

## 结论先行（推荐总表）

DIR held3 不是三个独立缺陷，是同一缺口的三张
观测面：interp 无 DIR 来源（opendir 未实现、
inventory166 held），故 closedir 非空/readdir
任意指针在 interp 响亮拒，而 emit_c 直连真 libc
按 glibc 形续跑或信号死。三例全在误用面（无活
DIR 可传），静默错值 0。收法分三档、按序：

| 档 | 内容 | 前提 | 效果 |
|---|---|---|---|
| D0 登记 known-fork（推荐先行） | 三例逐名登记为已解释分叉 + sweep known-fork 归一口径 + pin 锁现形（含 ASM stub99 实测锁） | 无，不越 166 | mismatch 9 的 DIR 3 转解释例；零 lib 改 |
| D1 emit_c 窄守卫（可选，待裁） | 只拒「可证非 DIR」形：readdir(NULL)、registry inbound 可解析的 closedir/readdir 指针（语料 stack_alloc buf 形）；外来/野指针放行真 libc | muse 裁；不实施 opendir、不建 DIR 注册表 | 语料 3 例转双端响亮同形；外来 DIR 真枚举不破 |
| D2 真 DIR 注册表（166 放行后） | opendir 真实现 + DIR 注册表，closedir/readdir 响亮分支换真关闭/真枚举（inventory151/168 登记的接口边界兑现） | 用户本人放行 inventory166 | 合法 DIR 程序三端同值；held3 语料形仍为误用面响亮形 |

拒绝：interp 对非空 closedir 返 -1、readdir 返
NULL（静默 EOF/掩盖误用，inventory168 明记
「绝不」）；166 前 emit_c 全响亮（破 rt 辅助
供给的真 DIR 枚举，见下）；interp 放宽到 glibc
信号形（安全倒退，残项18 路线丁已拒）。

## 一、三例逐例盘清（名字与现形，盘上原文）

语料口径：478 例、mismatch 9 = abort1 + cap
响亮5 + DIR held3、静默错值 0（RESULT 残项20
:111-131；残项22 :131-138、残项23 :99-112
逐名不变）。三例 hash 为源码 md5 前 10 位
（残项18 DESIGN :39-46 口径）；本段以 test 内
loud pin 字面量现算 md5 核对，三例与 pin 形
逐一对上（静态核对，未运行）：

| hash | 程序形（test/test_sci.ml 现读） | interp | emit_c（真 libc） | ASM（静态推断，未实测） |
|---|---|---|---|---|
| 0222a233a8 | `buf=stack_alloc 16; r=call @closedir(buf)`（:40892-40901 interp closedir loud pin 字面量，md5 前10 对上） | exit1 `closedir: no DIR source in the interpreter yet (opendir unimplemented)` | SIGABRT -6（残项18 分类表 #73 :222；全零/非 DIR 缓冲 glibc abort，inventory151 :17-19 实测登记） | 疑似响亮 stub exit99 无文 |
| ede20be5ee | `de=call @readdir(0)`（:43661-43670 interp readdir loud pin 字面量，md5 对上） | exit1 `readdir: no DIR source in the interpreter yet (opendir unimplemented)` | SIGSEGV -11（分类表 #78 :227；readdir(NULL) glibc segfault、无 errno 形，inventory168 :37-41） | 同上 stub99 推断 |
| aa9973f338 | `buf=stack_alloc 16; de=call @readdir(buf)`（:43671-43680 interp readdir loud nonnull pin，md5 对上） | exit1 同上文 | rc0（分类表 #77 :226；全零缓冲 glibc 返 NULL/ENOTDIR(20)，inventory168 :40-41，程序不查 de 直接 return 0） | 同上 stub99 推断 |

三例共同点：stdout 双端皆空（程序无输出语句，
字面量现读）；分叉在 exit 形与 stderr（interp
响亮文 vs C 信号/空文），残项22 stderr 附带
计数 19 例中 DIR held 占 3（:136-138）。
静默错值判定：0222/ede20 双端响亮停（形异）；
aa997 C 端 rc0 的 NULL/ENOTDIR 是 glibc 对全零
缓冲的真值、非错值，interp 侧响亮拒——无一例
双端静默续跑出不同值，与残项18「合法程序静默
错值 0」(:18-22) 及残项20「静默错值 0 例」
(:131) 一致。aa997 是三例中观测形最接近静默
分叉的一例（C rc0），D0 登记须明记其 de 未被
程序检查、值本身为 glibc 真形，不得登记成
「双端等价」。

对照合法形（不在 mismatch 内）：closedir(0)
双端同 -1/EINVAL(22) 已 pin（test :40850-40891
closedir_src、interp 臂 lib/interp.ml:26655-26657
NULL 镜像）；emit_c readdir 真枚举 pin 由 rt
辅助函数 libc opendir 供给 DIR（test
:43471-43660、:43657-43658 sa_test_opendir），
枚举四项/EOF errno 不动/closedir 0 全 pin——
即 emit_c 端今天已有真 DIR 消费面，只是 DIR
来源不在 SA 用户面。

## 二、三端现形与 166 边界（源码现读）

- interp：closedir 臂 lib/interp.ml:26619-26661
  （NULL 返 -1/22，非空抛 Runtime_error 响亮文）；
  readdir 臂 :27907-27958（任意指针抛同形文，
  注释明记返 NULL 即静默 EOF、绝不）。opendir
  在 interp 无臂（grep `"opendir"` 0 处，现读），
  core sa_fs 目录扫描返回条目表、从不返回 DIR
  （两臂注释 :26638-26646、:27939-27946）。
- emit_c：opendir/readdir/closedir 在
  libc_externs 防劫持名单（lib/emit_c.ml
  :2663-2665），用户面调用直连真 libc；closedir/
  readdir 自声明门 :5040-5078（guarded
  <dirent.h> + extern 原型）。L5 守卫 chunk 注释
  明记排除边界：「readdir/closedir stay excluded
  with inventory166 (no DIR source ruling yet)」
  （:4236-4237）——残项18 L5 只做了 freeifaddrs/
  store，DIR 3 例排除（RESULT 残项18 :80-84、
  :140-141）。fs helper 内部 opendir/readdir/
  closedir 循环（:34550-34589、:34891-34909）
  是 sa_fs 实现内用，不经用户面守卫。
- ASM：closedir/readdir/opendir 三名在
  lib/emit_asm.ml grep 0 处、不在 builtin_externs
  （:1343 起名单现读无此三名），按尾部响亮 stub
  规则（:127493-127505，非 builtin 未 defined
  extern 发 exit99 stub）静态推断三名皆 exit99
  无文——与 abort libc 名同形问题（abort DESIGN
  :92-103 已登记该推断法）。未实测，探针规格
  先锁现形。语料 sweep 只比 interp/build-c，
  ASM 形不在 mismatch 计数内，但收口登记须含。
- 与 inventory166 的关系：166 是 opendir 序59
  真实现段，停在执行风险检查等用户本人放行
  （RESULT inventory167 :3-4、168 :3-5 逐段
  登记；残项18 DESIGN :111、:271-273 Q6 明记
  三例「与 inventory166 held 相连，不碰」）。
  151/168 两段已把接口边界写死：opendir 段必须
  引入 DIR 注册表，把 closedir 非空响亮分支换
  真关闭（0/errno 不动/fd 释放/double-close 形）
  （151 :29-31）、readdir 响亮分支换真枚举
  （顺序/dirent 镜像/EOF NULL errno 不动/fd 关后
  EBADF）（168 :54-57）。本段只做设计登记，
  不实施 opendir、不越 166/169（169 recvfrom
  与 DIR 面无关，仅同为 held 登记）。
- Windows 形：closedir/readdir 无此形状，两臂
  注释与 emit_c 自声明门均登记（interp
  :26651、:27952；emit_c :5051、:5072 一带），
  D1/D2 实施段须保持登记不扩。

## 三、收口路线选项与推荐序

| 选项 | 内容 | 改动面 | 风险/代价 |
|---|---|---|---|
| D0 登记 known-fork（推荐先行） | 三例逐名入 known-fork 名单（hash+形+双端现形+aa997 非等价注记）；sweep 归一计数口径落文；pin 锁现形（interp loud 两 pin 已有，补 C 端三形与 ASM stub99 实测锁） | sweep 口径 + pin，零 lib 改 | mismatch 解释例化；C 端信号/rc0 形常驻待 D1/D2 |
| D1 emit_c 窄守卫（可选） | wrapper 只拒可证非 DIR：readdir(NULL) 响亮同文；closedir/readdir 指针经 allocation registry inbound 可解析（stack/alloc 缓冲形）响亮同文；closedir(NULL) 保 -1/22 真形；外来/野指针放行真 libc（信号形登记不变） | emit_c 路由 2 名 + 守卫 helper（复用 sa_cx_inbound_fast/exact_inbound 机制 :6192-6274 一带）；懒发射条件随名 | stack_alloc 是否入 registry 可解析须探针先核（未实测）；inbound 误判会拒真 DIR（DIR 指针不在 SA 分配内，理论不误判，探针锁 rt DIR 放行形）；野指针形仍分叉登记 |
| D2 真 DIR 注册表（166 后） | opendir interp 臂 + DIR 注册表（活 DIR 登记/注销、double-close、readdir 枚举状态、dirent 镜像、EOF/EBADF 形）；emit_c opendir 路由登记同一注册表或直连+登记；ASM 三名真实现或登记面差 | interp+emit_c（+ASM 待裁），量级最大 | 须用户放行 166；条目顺序文件系统相关，pin 须按名匹配（168 pin 先例）；fd 生命周期/泄漏面 |
| D-E emit_c 全响亮（166 前） | 非空 closedir/任意 readdir 一律响亮拒镜像 interp | emit_c 2 名 | 破 rt 辅助真 DIR 枚举 pin 与 FFI 供给 DIR 的合法 C 面；与 :4236 排除登记冲突。拒绝（166 后 D2 形下亦不需要） |
| D-F interp 返错误码 | closedir 非空返 -1/EINVAL、readdir 返 NULL/ENOTDIR 镜像 glibc 零缓冲形 | interp 2 臂 | readdir NULL 即静默 EOF（168 明拒）；掩盖误用、安全侧倒退。拒绝 |
| D-G 只登记不归一 | D0 去 sweep 归一 | 零 | mismatch 9 读数常驻含已解释 3 例，新 mismatch 不易见。作 D0 裁否时终局 |

推荐序：D0 先行（零风险、与 abort AB0 同批
known-fork 口径）；D1 待 muse 裁是否值得为
语料 3 例动 emit_c 路由（收益：双端响亮同形、
aa997 的 C rc0 形消；代价：守卫面 + inbound
核实）；D2 排 166 放行后、按 151/168 接口
边界实施，本稿只登记其形制要点（下节）。

D2 形制要点（登记，非实施设计细化）：注册表
键为 DIR 指针值、值含底层 fd 与枚举状态；
closedir 活 DIR 返 0/errno 不动/注销，二次
closedir 响亮（glibc double-free abort 的安全
侧，不镜像信号）；readdir 活 DIR 逐项返
dirent 镜像（280B 布局 168 :27-29 实测登记）、
EOF NULL/errno 不动、fd 先关后 NULL/EBADF(9)；
opendir 缺失目录/普通文件形 errno 形须探针
规格先行（本稿 PROBE-SPEC E 组登记待 166
放行后细化，不在本段运行）。emit_c 侧 opendir
是否入注册表决定 D1 守卫去留：D2 落地后 D1
窄守卫应被注册表校验取代或明示保留。

## 四、与既有登记的衔接

- abort AB0（DESIGN abort :50-60）：known-fork
  等价类 + sweep 归一 + pin 锁现形，mismatch
  9->8。D0 与 AB0 同哲学同口径，建议同批落
  名单与归一规则（abort 是等价类、DIR 是
  known-fork 解释例，aa997 非等价须分开标注，
  不得混称 match_loud——aa997 C 端 rc0 非响亮）。
  AB1/AB2 补文与 DIR 面无关，不抢序。
- panic B0（DESIGN panic 残差、83211「ASM rc
  错位优先 B0」）：B0 修 panic 标签 rc，与 DIR
  stub99 无关；但 ASM DIR 三名 stub99 与 abort
  libc 名 stub99 同类（真名与未知 extern 不分），
  登记合并、修法随各自 D2/AB2，不入 B0。
- cap 响亮5（挂起树 cap-loud5，83256 明示不催
  放行）：本树内登记为 mismatch 9 中 cap 5 例
  （残项20 :126-128 逐名：f043b8a771 send、
  0a2362ff5e sendto、a33df6abe4 write、
  20b9cc63b3 loud_cap_src、9d8c7d5e5b recv），
  形为 interp 截断 rc0 / C 响亮拒 rc1。DIR3 与
  cap5 方向相反（interp 响亮 / C 续跑或信号），
  known-fork 名单须分形登记；本段不动挂起树、
  不预判其设计结论。
- 残项18 路线乙（emit_c 守卫）已实施 L1-L6
  （DIR 除外）；D1 是路线乙在 DIR 面的窄续，
  须新裁（Q6 当时裁为排除随 166，本稿 D1 是
  在不越 166 前提下的新选项，不推翻 Q6 的
  「不实施 opendir」部分）。
- PQ10（sweep stderr 纳入 + known-fork 归一，
  abort DESIGN :199-202）：D0 归一是其 DIR
  子集，口径须一致。

## 五、风险与不做清单

- 静默错值：D0 零代码无新面；D1 唯一近邻风险
  是 inbound 误判拒真 DIR 或漏判 stack 形（守卫
  无效但不产错值），探针双向锁；D2 风险在
  dirent 镜像/顺序/EOF errno 形，168 实测登记
  为据、pin 按名匹配。
- aa997 登记误读：C rc0 形若登记成等价，后续
  sweep 归一会掩盖同形真分叉——D0 名单逐例
  写明双端形、aa997 标「非等价 known-fork」。
- 外来 DIR 面：rt 辅助/FFI 供给 DIR 是 emit_c
  现有合法面（168 pin），D1 放行形必须 pin 锁，
  D-E 全响亮已拒即因此。
- perf/体积：D0 零；D1 冷路径两名 wrapper，
  懒发射下无关程序零增（估算，实施段实测）；
  D2 注册表查表在 readdir 热循环形须实施段
  量测（枚举大目录），本稿不估数。
- 不做：不实施 opendir/DIR 注册表（166 held）；
  不动 recvfrom（169）；不改 interp 响亮文与
  NULL 镜像形；不碰 cap-loud5/residual21/
  residual24 挂起树；不扩 Windows 形；不把
  sa_fs 内部 DIR 循环改走用户面守卫。

## 待 muse 裁（DQ 清单，每问带推荐）

- DQ1 收口档位：D0 先行 + D1 待裁 + D2 随
  166（推荐）/ 只 D0 登记终局（D-G 形）。
- DQ2 D0 归一落点：与 abort AB0 同批 known-
  fork 名单（推荐）/ 随 PQ10 sweep 段落。
- DQ3 D1 窄守卫：裁准探针先行核 inbound
  可解析性后实施（推荐，若 DQ1 取全档）/
  不做、等 D2 一并收。
- DQ4 D1 守卫文形：与 interp 响亮文逐字同
  `closedir/readdir: no DIR source...`（推荐，
  双端同形）/ emit_c 自有文登记。
- DQ5 ASM 三名 stub99 定性：登记面差随 D2
  修（推荐）/ 提前独立段补 ASM DIR 名。
- DQ6 D2 时 emit_c opendir 入注册表否：
  入表统一校验（推荐）/ 直连 libc 仅 interp
  注册表、双端形登记。
- DQ7 aa997 归一标注：「非等价 known-fork」
  单列（推荐）/ 与另两例同等价类归一。

## 证据

- 文档：残项18 DESIGN :18-35、:95-135、
  :222-228、:271-273；RESULT 残项18 :80-84、
  :106-119、:140-141；RESULT 残项20 :111-131；
  RESULT 残项22 :131-138；RESULT 残项23
  :99-112；RESULT inventory151 全文、
  inventory168 全文、inventory167 :98-107；
  DESIGN abort :35-64、:92-103、:185-210；
  DESIGN panic 残差 B0/PQ 节。
- 源码现读：lib/interp.ml:26619-26661、
  :27907-27958（opendir grep 0 处）；
  lib/emit_c.ml:2663-2665、:4236-4237、
  :5040-5078、:34550-34589、:34891-34909、
  :6192-6274 一带；lib/emit_asm.ml:1343、
  :127493-127505（三名 grep 0 处）；
  test/test_sci.ml:40837-40901、:43444-43680。
  三例 hash 以 pin 字面量 md5 前 10 位现算
  核对对上（0222a233a8/ede20be5ee/aa9973f338）。
- 本稿只新增本文档；lib/test 零改动。未构建、
  未跑 suite、未运行探针；ASM stub99 为静态
  推断未实测。未推送、未发 relay、未改水位。
