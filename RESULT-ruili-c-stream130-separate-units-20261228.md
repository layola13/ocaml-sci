# RESULT ruili-c 段130 流式读入 + separate units 接口（2026-12-28）

依据 muse relay 103535「裁定:流式读入+separate units
接口,cap不抬。prepare分片驻留,逐TU释放。」；
103626 整点催报。基线 7441f09b（段129头）。
DESIGN checkpoint fdcedaf，实现 a5741db，
registry 12e3607。

## 契约供料核实

komodo 103551 separate-supply 3e60aba /
103560 chunks-only 8c6c673。本地 clone
~/workspace/komodo-c-chain-20261228/ocaml-sa
现读无 docs/SEPARATE-SUPPLY.md，如实登记；
契约按 relay 摘要推进（prog.units/prog.chunks、
每 chunk .sa+manifest.json、段序注释/preamble/
extern 头/foreign @export 声明/const 头/函数体、
runtime chunk 声明全部 extern、manifest
foreign/inits/segments、chunks-only
chunks_only/linker null）。komodo 新代码未获
用户运行放行，未运行；盘上既有
ococ194-lset.units（373 份 .sa，无 manifest）
只读作量测输入。

## probe：驻留点

整文件峰值 = 源 string（cap 64MiB）+ 行表 +
指令表/sig 表 + referee 全量 + emit_c_prepare
全文 C/blocks/families/shrink/constpool 多份
拷贝 + ep_result/ep_source 双持 + 分区 shards
表 + bin files 全表，随总规模叠加。
单 chunk 现读：List.sa 197191B/7093 insts、
runtime.sa 583386B/16416、最大
Catalog_marshal.sa 2227077B/433（约 cap 1/29）、
hello.sa 13199 insts；chunk 独立
parse+verify+emit 成立。

## 实施（env 门控 shadow，默认零变化）

- SA_EMIT_C_STREAM130=1 时 build-c 输入须为
  chunk 目录；逐 chunk parse（cap 逐 chunk、
  64MiB 不抬）+ verify + emit_c_files_opt，
  写盘后释放并 Gc.full_major，峰值随最大单
  chunk。manifest.json 名单序定序，无 manifest
  文件名序 runtime 优先。产物每 chunk
  <stem>.c（+段128 分片）+
  stream130_manifest.json（segment130/
  relay103535/chunk 表/总量/VmHWM 自报）。
- 链接面（关键发现）：foreign colon-less
  @export 声明原被 flattener 转 External，
  emit 发裸名 weak stub，定义是 static
  sa_<name>，跨 chunk 不通。shadow 激活期：
  foreign 声明引 sa_<name> 原型不发桩，
  @export 定义去 static 外部链接；非激活
  默认字节不变（语料四模式零差证）。
- 接口面新增待裁：(a) env 名
  SA_EMIT_C_STREAM130；(b) lib 入口
  emit_c_stream130_dir；(c) manifest 字段集；
  (d) 定序规则；(e) 每 chunk runtime/helper
  静态面重复（static 单例分裂风险，切默认前
  须裁 runtime chunk 唯一发射）；(f) inits/
  segments 链接序（透传登记不解释）。
  不擅自切默认。

## 等价核

- 合成 3 chunk（runtime/mid/main，契约段序 +
  manifest chunks_only/linker null/foreign/
  inits/segments）：流式 cc 链接运行 rc0
  stdout「stream130 ok」与整文件 concat 同；
  per-chunk diff 仅链接面（原型/去 static/
  调用名）。
- hello.sa 单 chunk 流式 md5
  ea68f57de6283bccf0d2b0566e85b9b8 = 整文件。
- 无 env 目录输入 rc1 同旧；env 开普通文件
  rc1 响亮。
- 语料 478 四模式 1452 份 md5 + dual 逐例
  同段129 final；fam_aligned 94388/94606，
  uncovered 218；默认 17616826、逃生
  32390255、shrink_only 17620004、
  pool_only 32385693。

## 量测（ococ194 units 全量流式）

373 chunk，源 166895318B，insts 5289363，
C 549030805B，产物 1456 文件，墙钟 282.03s，
峰值 RSS 291276KB（VmHWM 自报与子进程
ru_maxrss 一致）。对照抬 cap 探针 600s 未完
RSS 约 4.2GB（relay 103531）：流式跑完且
峰值约 1/14。C 体积大因每 chunk runtime
重复发射，登记不宣称；生成 C 字节与二进制
体积分开。282s 含每 chunk prepare 重复成本。

## pin / suite / 478 / registry

- pin stream130 3 名
  （chunk_dir_manifest_linkage /
  default_zero_change / cap_per_chunk_loud），
  A4 含 3 名全 ok。
- suite 分段 2654/0/0 非 full
  （A450+450+450+865=2215/0，B426/0，
  尾13/0，67 调用恰覆盖一次，stdin</dev/null；
  A1/A2/A3/B/尾日志 md5 同段129
  9d453a81/1ffaca1d/234c347d/c6cf2b7d/
  e8e34230，A4 b39de2e9；test_sci.ml 还原
  pin 版 md5 939bcec2）。
- 478 全扫 match344/mismatch0/
  emit_reject115/match_stub5/stub_surface3/
  timeout11，silent0；timeout 中 4 例单跑
  interp/C rc0 stdout 同，有效口径
  match348/timeout7。
- registry entries/candidates/tombstones
  23/0/18 不变，change_log 168->169 末条
  stream130-separate-units ruling103535；
  evidence 12 行；harness 同步，
  check-view ok。

## 残差

刀五仍未做；fam_uncovered 218 不变；
47 pin 类型差待 BEAR；流式未切默认
（runtime 唯一发射/inits 链接序/manifest
字段待裁）；held（resweep99、residual11/21/
24/25、inventory166/169）与 SAB 未动；
不合并 ruili-c；不推送不发 relay 不改
水位/memory，待 watch 核推回读。
