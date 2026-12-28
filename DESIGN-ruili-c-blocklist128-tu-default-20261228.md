# DESIGN ruili-c 段128 多TU切默认 cap256 + 试拼准备（2026-12-28）

依据 muse relay 103300「段127入账1c7b5f3d。
裁定:多TU切默认,cap256函数/片,段128做
切换+试拼。」基线 1c7b5f3d（段127头）。
held 项（resweep99、residual11/21/24/25、
inventory166/169）、SAB、47 类型差不碰；
不合并 ruili-c、不动 BEAR 分支；不推送、
不发 relay（watch 核推汇报）。

## 定刀

段126 分区 + 段127 最小头/static 恢复形态
（shadow127_partition）切为 build-c 默认
路径，cap 256 函数/片（bytes cap 沿用
段127 默认 1MiB/片，单函数超限自成一片，
段126 口径）。

接口面（试拼冻结的唯一授权变更，103300）：
- lib/emit_c.ml 新增一个对外入口
  `emit_c_files_opt ~shrink ~constpool
  ~out_name m : (string * string) list`
  （文件名, 内容），既有 emit_c / emit_c_opt
  签名与返回字节不变（单 TU 字符串 API
  保留给嵌入方/测试，登记为单 TU 入口）。
- bin/main.ml do_build_c 改走
  emit_c_files_opt，把文件集写到 -o 所在
  目录；多片时 stderr 一行提示文件数与
  manifest 名（响亮，不静默）。其余 CLI
  不动。lib/compile.ml 不动（0 行）。
- shadow127_partition/write 增加 ~prefix
  参数（默认 "sa_tu"，段126/127 shadow
  行为与文件名逐字节不变）；默认路径
  prefix 由 -o 文件名 stem 派生
  （prog.c -> prog_tu），同目录多程序
  不撞名。头文件 guard 由 prefix 大写
  派生（非字母数字转 _）。

## 输出形状

- 分区后片数 <= 1（用户函数 <=256 且
  不超 bytes cap 的常态）：只写 -o 一份，
  内容 = 段127 默认单 TU 逐字节同
  （constpool 已应用）。hello/语料常态
  形状零变化，md5 变化范围只在真多片
  程序。
- 片数 >= 2：-o 本身写 runtime TU
  （helper/core/weak/main wrapper 集中，
  段126/127 口径），另写
  <stem>_tu_NNNN.c 分片、
  <stem>_tu_hNNNN.h 每片最小头、
  <stem>_tu_manifest.json（segment128/
  relay103300、片表、外部/static 数、
  编译文件清单）。编译口径
  `cc -std=c99 -O1 <out> <stem>_tu_*.c -lm`
  （并行逐片 -c 后链接同义）。
  多片源为 pre-constpool 文本（段126
  登记延续：constpool 池化文本不进分区
  源），语义等价对账非字节等价。
- 回退开关：SA_EMIT_C_SINGLE_TU=1 强制
  单文件旧形状（逐字节同段127 默认）；
  SA_EMIT_C_TU_FUNCS=<k> 覆盖 cap
  （默认 256，探针强制多片用，登记可调
  不宣称最优）。既有 SA_EMIT_C_TU126_DIR/
  TU127_DIR shadow env 语义不变。

## 实现形

emit_c_opt 内部抽 prepare（算 result/
source/map/roots/blocks + 既有 report/
shadow env 副作用，顺序不变），
emit_c_opt = prepare.result；
emit_c_files_opt = prepare + 分区判定。
分区只在默认路径多算一次（小规模亦算，
判片数；成本在 RESULT 登记 hello/语料
抽测）。

## 验证口径

- 等价：默认多 TU（TU_FUNCS=1 强制）vs
  SA_EMIT_C_SINGLE_TU=1 单 TU，13 形 +
  语料子集 80 例 rc/stdout/stderr 全同、
  强弱重名 0、链接全解（沿用 26/26+
  80/80 口径，默认 cap 下小规模单片
  逐字节同另锚）。
- hello 默认 build-c rc0 + cc 运行 rc0。
- 语料 363 例四模式 md5 对段127 final
  （单 TU API 路径，预期逐份同）+ 默认
  build-c 形状统计（多少份单片/多片）；
  478 全扫 mismatch0（默认 build-c 路径
  驱动，单例 5s，3 并发）。
- suite 分段定版（A 四段/B/尾，67 调用
  恰覆盖一次，门控补丁不入仓），pin
  blocklist128 新增。
- 缩放：默认路径抽一档（4000）复测
  多 TU 并行-j4 vs 单 TU，引用段127
  三档读数说明口径。
- 试拼增量：git diff --stat
  3624355..HEAD -- lib/emit_c.ml bin/
  lib/compile.ml 及相关，逐文件标内部
  实现/接口面，供 BEAR 选择性移植；
  不实际合并。
- 登记 change_log167，证据 jsonl 12 行。
