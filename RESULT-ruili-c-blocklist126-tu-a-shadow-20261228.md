# RESULT ruili-c 段126 分TU A 函数级 shadow 实现（2026-12-28）

依据 muse relay 102980「Jev裁定分TU选A函数级
(0.77,B0.03,C0.20)。段125按A推进,shadow等价
先行零默认变化。」+ 103093「段125入账
8d54e6b8 suite2629。口径裁定:POSIX合法形
成功不写,你对。续段126。」+ 102960 已裁
参数（cap 按真实规模不设硬顶、符号面
static 改外部、helper 归 emit_c）。基线
8d54e6b8f7dd269d05d22bfa229e7c2cc6f474ad
（段125头，开工现读 branch/HEAD 合、tracked
干净，既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169）、SAB、47 类型差（待 BEAR）
一律未碰；BEAR 试拼期冻结 emit_c 接口与
build-c 接线，bin/ 与 lib/compile.ml 对基线
diff 0 行现读核；不合并 ruili-c；不推送、
不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）。

**结论：TU-A 函数级 shadow 实现落地
（env 门控多 TU 写出：共享头 + runtime TU +
用户函数分片 + manifest，默认零输出变化），
十三形×双粒度 26 例与语料子集 80 例多 TU
vs 单 TU rc/stdout/stderr 全同、强弱符号
重名 0、链接全解，默认输出与段125逐字节
等价，闸过。多 TU cc 墙钟未胜单 TU（头面
重复解析），如实登记不宣称收益。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 8d54e6b | 段125头 |
| checkpoint | a86e349 | DESIGN 125行：A 案 shadow 设计 |
| shadow | a3aade4 | TU-A 分区/头/分片，env 门控零输出变化 |
| shadow 修 | 32bc159 | 宏 helper externalize + shrink-retained 分区源 |
| DESIGN 修订 | b06169a | 分区源/宏 helper 口径与实现对齐（138行） |
| pin | 1a5e910 | blocklist126 pin 5 名 |
| 登记+证据 | 7f845bb | change_log165、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

每提交带 relay 102980。前三提交为前 worker
超时中断前已落，本段续跑核完整性后补齐
DESIGN 修订/pin/等价/suite/478/登记/RESULT。

## shadow 实现（零默认变化）

lib/emit_c.ml shadow126 分区 + env 门控写出，
emit_c/emit_c_opt 签名与返回字节不变：

- env SA_EMIT_C_TU126_DIR=<dir>（未设/空=关）：
  默认结果算出后额外写 sa_tu_common.h、
  sa_tu_runtime.c、sa_tu_0000.c… 分片、
  sa_tu_manifest.json（分片数/函数数/
  dropped_funcs/字节/外部符号清单）。
  返回串不依赖 shadow（pin + 探针双锚）。
- 粒度 env SA_EMIT_C_TU126_FUNCS（默认 64）、
  SA_EMIT_C_TU126_BYTES（默认 262144）：
  超限关片，单个超限函数自成一 TU。
  登记可调，不宣称最优。
- 分区源（实现期修订，DESIGN b06169a 对齐）：
  默认路径 = block-list shrink 后文本 +
  shrink kept-chunk map 把 Bk_user_func span
  （段79 注册，全文坐标）重映射进 shrink
  文本；死用户函数随 shrink 判定丢弃
  （manifest dropped_funcs 登记），与默认
  单 TU 同口径。shrink 关/blocklist 逃生时
  分区源 = 未 shrink 全文，死函数亦分片、
  可能带 shrink 本会丢弃的引用，登记不
  冒充。分区源为 pre-constpool 文本，行为
  等价对账非字节等价。
- helper 归属按已裁「helper 归 emit_c」选
  集中一份进 runtime TU（不选 weak 每 TU）：
  registry/glock/const shadow/TLS 表 static
  状态必须单例，weak 每 TU 会复制状态或
  靠链接器选一定义而其余 TU static 仍分裂。
  core weak 定义亦只 runtime 一份，sa_std
  强符号覆盖语义不变。
- static 改外部（已裁符号面）：顶层
  （brace depth 0）static/inline/SA_INLINE
  去除，行首与 constructor 形一并去；
  #define 体内 static/inline/SA_INLINE 一并
  去（宏定义 helper 如 SA_CX_TK_WRAP* 定义
  static 函数，32bc159；宏名保留，
  SA_CORE_LINK 非 GNU static 回退同去）；
  SA_CORE_LINK/SA_WEAK 弱属性保留；用户
  函数 sa_ 前缀已全局唯一，跨 TU 直呼；
  函数内 static 局部不动；字符串/注释
  内容保留。SA_INLINE 去后 shadow 性能差
  登记。
- 共享头 sa_tu_common.h：include guard +
  runtime 顶层声明面抽取去重（pp 行按序 +
  条件栈、struct/union/enum/typedef 原文、
  函数头转声明、变量/const 数组转 extern
  去初始化器、已有原型转外部声明；声明去
  SA_WEAK/SA_CORE_LINK/SA_UNUSED/SA_INLINE；
  去重键含 pp 条件栈，平台变体同签名不
  互吞；定义宏调用不进头，显式原型带
  声明面）。抽取器为 emit_c 内字符串/注释/
  字符感知扫描，不引 C 解析器。runtime TU
  不 include common 头（原文自含）；分片
  只 include common 头 + 本片函数定义。
- cap 按真实规模不设硬顶只登记：现 64MiB
  源 cap（lib/util.ml）未动未切；分片 cap
  为 TU 粒度非源 cap；切默认时 cap 按片/
  总量待裁。多 TU 驱动只走探针脚本，
  build-c 接线冻结面未触。

## 等价证据（探针 .tmp/blocklist126/tu_probe.py）

1. 十一形 + synth 形（跨函数 call/const/
   vtable/export）+ trio 形共 13 形 ×
   FUNCS=1 强制多片/默认粒度 = 26 例：
   默认单 TU build-c+cc 运行 vs shadow
   多 TU cc 分别编译链接运行，rc/stdout/
   stderr 全同 26/26，env 开默认返回字节
   同 26/26，强符号重名 0、弱重名 0、
   未定义符号链接全解（nm -g 对账）。
   max shards 5（cap1 std 形）。
2. 语料子集：478 sweep match 确定性子集
   80 例 FUNCS=1 同口径 80/80 全同、强弱
   重名 0、链接全解。子集多为单用户函数
   （max shards 5），口径如实写，不冒充
   全语料多 TU 覆盖。
3. 缩放合成可达链 2000/4000/8000 函数
   （默认粒度 64/片）：分片 32/63/126，
   runtime 71901/141901/281901 字节，
   header 70366/140366/280366 字节，
   emit 0.87/2.28/6.64s，单 TU cc
   1.04/2.21/4.82s vs 多 TU 串行
   2.8/5.67/12.39s、并行 -j4
   1.9/4.25/8.97s，run rc 同 87/229/198。
   **多 TU cc 墙钟未胜单 TU**：每片
   include 全声明面头重复解析 + runtime
   重复编译，头面随函数数线性涨。切默认
   前登记项（头面瘦身/预编译头/粒度再裁），
   不宣称并行收益。合成口径，nproc=4。

## 测量读数与等价证据（零字节变化）

- 十一形四模式 44 份 md5 与段125 final
  逐份同（默认总量 427630），双跑报告
  前 11 行与段125逐字同；逃生
  SA_EMIT_C_BLOCKLIST=0 十一形四模式亦
  同基线。
- 语料 363 例四模式 1452 份 md5 与段125
  final 逐份同（逃生 32390255 /
  shrink_only 17620004 / pool_only
  32385693 / 默认 17616826），dual/shadow
  字段与段125逐例同（diff 0）：fam_aligned
  94361/94606（99.7%）、fam_uncovered 245、
  named 59023、unnamed 35338、declared
  54854、families 5677、fine_anchored
  94606、fine_derived 0、ref_closure_
  extra_entry 1031、ref_fallback 0、
  span_covered=span_exact=94361、constpool
  候选 10456/入池 53、ambig 403 chunk/
  10694 字节、name_mismatch 1 例
  （const_fill __attribute__ 伪影，段79
  登记延续）。

## 测试与门禁口径

- pin blocklist126 5 名：partition_
  synthetic（6 用户函数 cap1 六片/cap64
  一片、符号面、头声明/extern、runtime
  无用户函数定义含 main wrapper）、
  shard_caps（funcs/bytes 双上限）、
  externalize（宏 helper/顶层 static/
  SA_INLINE/constructor/函数内 static
  保留/字符串保留）、header_extract
  （去重 1、pp 变体 2、extern 变量/数组、
  struct 原文、符号名）、tu_env_zero_
  output（env 开返回字节同、manifest
  segment126/relay102980、三文件落盘）。
  A4 含 5 名全 ok。
- suite：**分段定版** 2634/0/0，非 full
  一次定版，如实披露。口径同段125
  （A=main 首段 33 调用计数门控四段、
  B=31、尾=3，67 调用恰覆盖一次，
  stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  d18c82dc）：A 450+450+450+845=2195/0
  （段125 A2190 + pin 净增 5；A4 含
  blocklist126 5 名全 ok，日志 631/631/
  631/1026 行 md5 9d453a81/1ffaca1d/
  234c347d/8ab9d243，A1/A2/A3 与段125
  逐字节同）；B 426/0（428 行 md5
  c6cf2b7d 与段125同）；尾 13/0（15 行
  md5 e8e34230 与段125同）。TMPDIR 全程
  落 .tmp/blocklist126/tmpdir。A1-A3 链
  首跑 560s 外层 timeout 中断于 A3 中途，
  test_sci.ml 暂留门控版，已 git checkout
  还原并核 md5，A3 单独重跑定版。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3
  并发）：首扫 match344/mismatch0/
  emit_reject115/match_stub5/stub_surface3/
  timeout11，silent 0；唯一分类差
  29755ec96b match->timeout（interp 5s 限
  负载抖动，单跑 interp rc0 1.56s、C rc0
  复核），有效口径 match345/timeout10
  与段125逐例分类差 0。
- 登记表：entries/candidates/tombstones
  23/0/18 不变，change_log 164->165
  （末条 blocklist126-tu-a-shadow，102980，
  type 改，entry_id -），layers A24/B12/C5
  不变，registry_sha256 a61cf8e510b44a1a
  15066846832a81157deb722c00522671a104d22
  fd0053a21。validate violations []、
  generate 后 check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138，
  锚同步 change_log165/末条 102980，
  segment2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist126-
  evidence-20261228.jsonl 12 行（十一形
  双跑 + 语料汇总含 tu126 探针/缩放读数
  与 sweep 定版）md5
  7905974b1fa7bf297621b5f5b6dc7226。
  原始探针/语料双跑/suite 日志在
  .tmp/blocklist126/（scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量不变：
  fam_uncovered 245（extern core-link root
  唯一残差）。47 类型差待 BEAR。
- 多 TU 未切默认：build-c 接线冻结，驱动
  只走探针脚本；切默认待试拼结论 + muse
  裁（cap 按片/总量、粒度、头面瘦身）。
  多 TU cc 墙钟未胜单 TU 为切默认前
  登记项，shadow 等价本身已证。
- SA_INLINE 去后 shadow 性能差登记；
  shrink 关时死函数分片引用登记；
  constpool 池化文本不进分区源登记。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C
  字节与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留
  一版，刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite
  full 未跑（分段定版如上披露）。
