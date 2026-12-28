# DESIGN ruili-c 段126 分TU A 函数级 shadow 实现（2026-12-28）

依据 muse relay 102980「Jev裁定分TU选A函数级
(0.77,B0.03,C0.20)。段125按A推进,shadow等价
先行零默认变化。」+ 102960 已裁参数（cap 按
真实规模不设硬顶、符号面 static 改外部、
helper 归 emit_c）。基线
8d54e6b8f7dd269d05d22bfa229e7c2cc6f474ad
（段125头，开工现读 branch/HEAD 合、tracked
干净，既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
段124 DESIGN A 案（函数级分 TU：多 .c + 共享
头，跨 TU static 改外部，helper 集中或 weak
去重）与段125 RESULT/DESIGN 已读：shadow
预分析函数面 450=450、流式 md5 等价已证。
held（resweep99、residual11/21/24/25、
inventory166/169）/SAB/47 类型差不碰；BEAR
试拼冻结 emit_c 接口与 build-c 接线，bin/ 与
lib/compile.ml 对基线 diff 0；不合并 ruili-c；
不推送/不发 relay/不改水位/memory（watch 核推）。

本段 shadow 等价先行、零默认变化：不切默认
输出形状、不切 cap、不进默认 build-c 路径；
多 TU 驱动只走 shadow 探针脚本。

## 一、shadow 发射（env 门控，默认关）

lib/emit_c.ml 新增 shadow126 分区 + env 门控
写出，emit_c/emit_c_opt 签名与返回字节不变：

- env SA_EMIT_C_TU126_DIR=<dir>（未设/空=关）：
  在 emit_c_opt 内、默认结果算出后，额外把
  shadow 多 TU 写进 dir：sa_tu_common.h、
  sa_tu_runtime.c、sa_tu_0000.c… 分片、
  sa_tu_manifest.json（分片数/函数数/字节/
  外部符号清单计数）。返回串不依赖 shadow。
- env SA_EMIT_C_TU126_FUNCS（默认 64）、
  SA_EMIT_C_TU126_BYTES（默认 262144）：一 TU
  函数数/字节上限，超限关闭当前分片（单个
  超限函数自成一 TU）。粒度读数以探针为准，
  默认值登记可调，不宣称最优。
- 分区源（实现期修订，32bc159）：默认路径
  = block-list shrink 后文本 + shrink kept-
  chunk map 把 blocks 的 Bk_user_func 精确
  span（段79 注册，全文坐标）重映射进
  shrink 文本；死用户函数随 shrink 判定
  一并丢弃（manifest dropped_funcs 登记），
  与默认单 TU 同口径。shrink 关/blocklist
  逃生时分区源 = 未 shrink 全文（map=None），
  死函数亦分片、可能带 shrink 本会丢弃的
  引用，登记不冒充。用户函数定义按序分片；
  其余全部（header/prelude helper/core/weak/
  extern 原型/const/const fill/registry
  init/main wrapper）进 runtime TU 一份。
  行为等价对账对象是默认单 TU（shrink+
  constpool 开）的 rc/输出，不是字节等价
  （constpool 池化文本不进分区源，分区源
  为 pre-constpool shrink 文本）。
- helper 归属按已裁「helper 归 emit_c」选
  集中一份进 runtime TU（不选 weak 每 TU
  一份）：理由 static 状态全局（registry/
  glock/const shadow/TLS 表）必须单例，weak
  每 TU 会复制状态或靠链接器选一定义而其余
  TU 的 static 状态仍分裂；集中定义状态单例、
  符号面最小。core weak 定义亦只在 runtime
  一份，sa_std 强符号覆盖语义不变。
- static 改外部（已裁符号面）：runtime 与
  分片中顶层（brace depth 0）定义的 static
  去除——行首 static 与
  `__attribute__((constructor)) static` 形
  一并去；SA_INLINE（always_inline）顶层
  去除（外部 inline 定义不保证出符号，
  shadow 性能差登记）；#define 体内
  static/inline/SA_INLINE 一并去（宏定义
  helper 如 SA_CX_TK_WRAP* 定义 static
  函数，32bc159；宏名本身保留，
  SA_CORE_LINK 非 GNU static 回退同去）；
  SA_CORE_LINK/SA_WEAK
  弱属性保留在定义上。用户函数 sa_ 前缀
  已全局唯一形，改外部后跨 TU 直呼。
  函数内 static 局部不动。
- 共享头 sa_tu_common.h：include guard +
  从 runtime 文本顶层抽取的声明面去重进头：
  pp 行（#include/#define/#if 条件栈）按序
  保留、struct/union/enum/typedef 定义原文、
  函数定义头转声明、变量/const 数组定义转
  extern 声明（去初始化器）、已有原型转
  外部声明；声明去 SA_WEAK/SA_CORE_LINK/
  SA_UNUSED/SA_INLINE；去重键含 pp 条件栈
  （平台变体同签名声明不互吞）。抽取器为
  emit_c 内字符串/注释/字符感知扫描（生成
  C 机器形），不引 C 解析器。runtime TU 不
  include common 头（原文自含，用户原型
  static 已去、与分片外部定义对接）；分片
  TU 只 include common 头 + 本片函数定义。

## 二、等价证据（探针脚本，不进默认路径）

.tmp/blocklist126/tu_probe.py（scratch）驱动：

1. 十一形 + trio 形 + 合成跨 TU 形（跨函数
   call/const/vtable/export）：默认单 TU
   build-c+cc 运行 vs shadow 多 TU
   （FUNCS=1 强制多片 + 默认粒度各一轮）
   cc 编译链接运行，rc/stdout 一致
   （stderr 登记比对）。
2. 语料子集：478 中 sweep match 例确定性
   子集，单 TU vs 多 TU rc/stdout 对账。
3. 符号面：nm -g --defined-only 各 .o 外部
   定义清单，强符号重名=0（weak 重名计数
   登记）、外部符号总数、未定义符号链接
   全解。
4. 分片粒度/缩放：合成可达链函数 N 档，
   TU 数（默认粒度）、单 TU cc 墙钟 vs
   多 TU 串行/并行（-j nproc）墙钟、emit
   墙钟；单次测试上限 10 分钟，不跑 ococ
   全量，合成口径如实写。
5. 默认等价：十一形四模式 + 语料四模式
   md5 对段125 final 逐份同；TU env 开时
   默认返回字节不变（pin + 探针）。

## 三、cap 与冻结面

cap 按真实规模不设硬顶只登记口径：现
64MiB cap（lib/util.ml）本段不动、不切；
分 TU 后 cap 按片/总量待切默认段裁。
build-c 接线冻结面 bin/+lib/compile.ml
diff 0 行；多 TU 驱动只走探针脚本。

## 四、门禁

pin blocklist126 新增（分区合成形/分片
上限/env 零输出/头去重 extern/static 去除）；
registry change_log+1、evidence 落盘；
suite 分段跑；478 mismatch 复核；生成 C
默认逐份等价核。小步提交每提交带 relay
102980，checkpoint 先行。
