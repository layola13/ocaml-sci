# RESULT ruili-c 段127 头文件瘦身 shadow（2026-12-28）

依据 muse relay 103176「段126入账6acd781f。
裁定段127:头文件瘦身(前置声明最小化/PCH),
目标多TU胜单TU,shadow等价不变。」基线
6acd781fe682ede2b53ab593c0f737ed86fe4a21
（段126头，开工现读 branch/HEAD 合、tracked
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

**结论：头文件瘦身 shadow 落地（env 门控
每片最小头 + 引用图 static 恢复 + runtime
原型最小化，默认零输出变化），十三形×双
粒度 26 例与语料子集 80 例多 TU vs 单 TU
rc/stdout/stderr 全同、强弱符号重名 0、
链接全解，默认输出与段126逐字节等价，
闸过。缩放 2000/4000/8000 多 TU 并行-j4
三档全胜单 TU（0.84/1.57/3.38s 对
0.99/2.19/4.90s），串行 8000 胜、2000/
4000 约平。PCH 探针后登记不采（理由下）。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 6acd781 | 段126头 |
| checkpoint | 465ad91 | DESIGN 150行：头瘦身设计+probe |
| shadow | 4c96549 | TU127 最小头/static 恢复，env 门控 |
| pin | 30950ed | blocklist127 pin 5 名 |
| 登记+证据 | ad8e9eb | change_log166、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

每提交带 relay 103176。前三提交为前 worker
取消中断前已落，续跑核完整性后补齐
suite B/尾、登记、RESULT。原 worker 中断时
test/test_sci.ml 暂留 B 段门控变体（顶部
[@@@warning "-32"] + 删 46 行调用），系
seg.py 分段跑 suite 的临时手段，未入仓；
续跑已 git checkout 还原 30950ed 版
（md5 8fc887bd）再跑 B/尾定版。

## probe 定刀（DESIGN 465ad91）

全头 99.5% 为用户前置声明（8000 档
280366 字节中 278914）。最小头/PCH/粒度
单独或组合（外部符号面不变）仍不胜单 TU
（8000 档 64/片全头串行 12.41/并行-j4
9.29，最小头 10.45/8.26，PCH 10.53/7.58，
512/片最小头 8.09/5.83，单 TU 4.65 量级）：
根因不在头解析，单 TU 用户函数 static 的
-O1 单调用者内联+死消除，段126 static 改
外部后 IPA 消除全失，串行总 CPU 约 8.1s
对单 TU 4.65s。LTO 对照（512/片最小头
编译并行 2.4s + 链接 -flto=4 1.9s = 4.3s）
勉强胜但与增量/并行模型冲突，登记不采。

定刀为引用图驱动的声明面+链接面最小化
（前置声明最小化的自然延伸）：用户函数仅
被 runtime 真引用（原型行不算）、被其他片
引用、被头 pp/类型行引用、或为 root
（export/无 main 时全部定义，extra_roots
口径）时才外部，其余恢复 static（定义+
本片头声明），片内 IPA 消除恢复；runtime
未真引用用户原型行删除；每片头只带本片
标识符集引用的声明（pp/typedef/struct/
宏调用声明恒保留，pp 条件栈原序只删声明
行）；粒度默认 256 函数/1MiB。

PCH 登记不采：与最小头同量级收益，.gch
8390634 字节、与编译 flags/宏严格绑定、
gcc/clang 不互通、失效靠驱动纪律，且与
每片最小头不兼容（每片头不同，PCH 无
复用）；最小头是可移植文本。

## shadow 实现（零默认变化）

lib/emit_c.ml shadow127 复用段126分区
（shadow126_partition）后变换，emit_c/
emit_c_opt 签名与返回字节不变，段126 env
行为不变：

- env SA_EMIT_C_TU127_DIR=<dir>（未设/空=关）：
  写 sa_tu_common.h（全头，PCH/对照用）、
  sa_tu_runtime.c（原型最小化）、
  sa_tu_h0000.h…（每片最小头）、
  sa_tu_0000.c… 分片、sa_tu_manifest.json
  （segment127/relay103176、外部/static
  函数数、每片头字节）。
- 粒度 env SA_EMIT_C_TU127_FUNCS（默认 256）、
  SA_EMIT_C_TU127_BYTES（默认 1048576）。
- 引用判定：标识符集扫描（去注释、字符串
  内容亦扫，假阳性只多保留外部，安全侧）；
  宏定义 pp 行/typedef/struct 行恒保留且其
  标识符视为全片引用（宏展开引用不漏）。
- 声明名提取失败/宏调用声明/typedef/
  struct/函数指针 extern 恒保留（安全侧）。
- root 口径：extra_roots（export + 无 main
  时全部定义）恒外部，库形符号面不缩。
- helper/core/weak 定义仍集中 runtime 且
  外部（weak 覆盖语义不动）；helper 仅
  runtime 内引用时再 static 化登记不做。
- SA_INLINE 仍去除（段126 口径），static
  恢复只加 static 不加 inline 属性。

## 等价证据（探针 .tmp/blocklist127/tu_probe.py）

1. 十一形 + synth 形 + trio 形共 13 形 ×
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
   （默认粒度 256/片，两轮 cc 墙钟，
   nproc=4）：

   | 档 | 分片 | 外部/static | runtime | 最小头合计 | 全头 | emit | 单TU | 多TU串行 | 多TU并行-j4 |
   |---|---|---|---|---|---|---|---|---|---|
   | 2000 | 8 | 9/1992 | 3011 | 94068 | 70366 | 1.02 | 0.99 | 1.10 | 0.84 |
   | 4000 | 16 | 17/3984 | 3011 | 189228 | 140366 | 2.53 | 2.19 | 2.18 | 1.57 |
   | 8000 | 32 | 33/7968 | 3011 | 379548 | 280366 | 6.72 | 4.90 | 4.37 | 3.38 |

   两轮：单 TU 0.99/1.12、2.19/2.31、
   4.90/4.92；串行 1.10/1.08、2.18/2.27、
   4.37/4.26；并行 0.84/0.69、1.57/1.50、
   3.38/3.53。runtime 由段126 的
   71901/141901/281901 降至 3011（原型
   最小化），run rc 同 87/229/198。
   **多 TU 并行-j4 三档全胜单 TU，目标
   达成；串行 8000 胜、2000/4000 约平**
   （串行总 CPU 与单 TU 同量级，胜负在
   并行度）。合成口径，不冒充真实语料。

## 测量读数与等价证据（零字节变化）

- 十一形四模式 44 份 md5 与段126 final
  逐份同（默认总量 427630），final-report
  44 行与段126逐字节同。
- 语料 363 例四模式 1452 份 md5 与段126
  final 逐份同（逃生 32390255 /
  shrink_only 17620004 / pool_only
  32385693 / 默认 17616826），corpus-final
  478 行行集差 0、dual/shadow 字段逐例同：
  fam_aligned 94361/94606（99.7%）、
  fam_uncovered 245、named 59023、
  unnamed 35338、declared 54854、
  families 5677、fine_anchored 94606、
  fine_derived 0、ref_closure_extra_entry
  1031、ref_fallback 0、span_covered=
  span_exact=94361、constpool 候选
  10456/入池 53、ambig 403 chunk/10694
  字节、name_mismatch 1 例（const_fill
  __attribute__ 伪影，段79 登记延续）。

## 测试与门禁口径

- pin blocklist127 5 名：min_header_
  synthetic、static_restore、cross_shard_
  external、runtime_proto_min、tu_env_
  zero_output。A4 含 5 名全 ok。
- suite：**分段定版** 2639/0/0，非 full
  一次定版，如实披露。口径同段126
  （A=main 首段 33 调用计数门控四段、
  B=31、尾=3，67 调用恰覆盖一次，
  stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 30950ed 版 md5
  8fc887bd）：A 450+450+450+850=2200/0
  （段126 A2195 + pin 净增 5；A4 含
  blocklist127 5 名全 ok，日志 631/631/
  631/1031 行 md5 9d453a81/1ffaca1d/
  234c347d/930d6eeb，A1/A2/A3 与段126
  逐字节同）；B 426/0（428 行 md5
  c6cf2b7d 与段126同）；尾 13/0（15 行
  md5 e8e34230 与段126同）。TMPDIR 全程
  落 .tmp/blocklist127/tmpdir。A 段为原
  worker 中断前所跑，B/尾由续跑 worker
  还原门控变体后重跑定版。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3
  并发）：首扫 match344/mismatch0/
  emit_reject115/match_stub5/stub_surface3/
  timeout11，silent 0，与段126逐例分类
  差 0；29755ec96b 单跑 interp rc0
  （3.94s 墙钟，负载下）/C rc0 复核，
  有效口径 match345/timeout10。
- 登记表：entries/candidates/tombstones
  23/0/18 不变，change_log 165->166
  （末条 blocklist127-header-slim-shadow，
  103176，type 改，entry_id -），layers
  A24/B12/C5 不变，registry_sha256
  d869bf06a4f8c33dd42bca7557e2a5f105db7d
  06eb562aa55b4e6a0923562386。validate
  violations []、generate 后 check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/96/138，锚同步
  change_log166/末条 103176，segment2/3
  证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist127-
  evidence-20261228.jsonl 12 行（十一形
  双跑 + 语料汇总含 tu127 探针/缩放读数
  与 sweep 定版）md5
  da21c324098e5f4fa460437226c11026。
  原始探针/语料双跑/suite 日志在
  .tmp/blocklist127/（scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量不变：
  fam_uncovered 245（extern core-link root
  唯一残差）。47 类型差待 BEAR。
- 多 TU 未切默认：build-c 接线冻结，驱动
  只走探针脚本；切默认待试拼结论 + muse
  裁（cap 按片/总量、粒度 256/1MiB 是否
  定版）。多 TU 并行胜单 TU 已证（合成
  口径），shadow 等价本身已证。
- PCH 登记不采（同量级收益、.gch 8.4MB、
  flags 绑定、与每片最小头不兼容）。
- helper 仅 runtime 内引用再 static 化
  登记不做；SA_INLINE 去后 shadow 性能差
  登记；shrink 关时死函数分片引用登记；
  constpool 池化文本不进分区源登记。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C
  字节与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留
  一版，刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite
  full 未跑（分段定版如上披露）。
