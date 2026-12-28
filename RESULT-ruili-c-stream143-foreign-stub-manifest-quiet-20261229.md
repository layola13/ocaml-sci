# RESULT ruili-c 段143 foreign stub 等价 + manifest 静默（2026-12-29）

依据 muse relay 104940：「段142入账。裁定:foreign
stub补等价不接受新语义;manifest文件保留但
stdout/stderr默认抑制。段143真实现这两项带测试
推报号,多chunk ococ验随后。」基线段142头
f9480d81ef97309899280a758a405217121b7d37，
DESIGN checkpoint 6a826ca，实现+pin eabae97，
registry 8343fca。流式仍 shadow/env 门控，
未切默认；多 chunk ococ 验未做（随后）。

## 实现

1. foreign stub 等价：lib/emit_c.ml
   emit_c_stream130_dir 在 chunk 数恰 1 时不
   激活 stream130_active/stream130_foreign
   （保持 false/[]）。单 chunk foreign
   （@export 无体）走默认 extern 面：SA_WEAK
   stub 裸名、extern_ret_type、fatal/ruled
   sentinel 同默认，调用裸名；有体 @export
   回 static。STREAM131 单 chunk 回退委托
   同一入口（段141），自动同形。单 chunk
   streaming 的 C 产物与默认逐字节同。
   多 chunk（>=2）跨 chunk foreign 引用语义
   原样（provider chunk 提供 sa_<name>），
   pin 守。未取「foreign 发 SA_WEAK
   sa_<name> stub」形：单 chunk 字节仍不同，
   且多 chunk stream131 union 同名冲突
   （weak stub 与 provider 强定义同名异文，
   keep-first 序依赖吞 provider），属多
   chunk 面，随 ococ 验再议（DESIGN 记）。
2. manifest 静默：manifest 文件保留、内容
   不变（emit_c_stream130/131_dir 写盘与
   返回值不变；foreign 形 c_bytes 随产物
   3490）。bin/main.ml 仅 streaming 分支：
   默认不再 print manifest 到 stdout、不再
   eprintf 成功行。调试出口
   SA_EMIT_C_STREAM_VERBOSE=1 恢复两形；
   unset/0 抑制；其它值响亮 exit 2 无产物
   （Emit_c.stream_verbose_of 解析器，段132
   风格）。解析只在 streaming 分支、发射前，
   默认路径带该 env 为 1/非法均 rc0、stdout
   空、产物逐字节不变。失败诊断 stderr/rc
   不变。

## probe / 对拍读数

probe（.tmp/stream143/probe.py，改前全貌在
DESIGN）：单 chunk foreign 各形改后 diff []
、extra 恰 stream130_manifest.json、stdout/
stderr 两边空、链接/运行同默认——i64 rt_add
3490B 05196814 链接 rc0 运行 rc1（fatal
stub）；void rt_go 3289B e35bccbf 链接0
运行1；f64/ptr/fallible 同形；多 foreign
3836B 3d452b76；foreign+有体混排；仅有体
export 3539B a8bd0a08 static 回归链接0
运行0；未调用 stub 保留；ruled 前缀
sentinel 运行0；core 名 8214B 7351a9c9
本就同。多 chunk：provider 在场 STREAM130/
131 链接运行 rc0 不变，两引用 rc0，无
provider 链接 rc1 undefined sa_rt_add
（登记随多 chunk ococ 验）。

gate compare（tools/stream142_gate.py 更新
段143 口径，18.4s 并行4）：identical_c
363/363、both_reject 115/115、c_diff 0、
rc_mismatch 0、file_set_mismatch 0；363 例
C 逐字节同、默认总量 17616826，streaming
仅多 stream130_manifest.json，manifest
文件 363/363，streaming stdout 空 363/363、
stderr 空 363/363，默认 stdout 空 363/363。
115 拒绝 105 例 stderr 原文同，10 例仅
前缀差同段142 逐名（1fb6868503、
55a837bdb9、ad38091327、a474fe03cc、
61f417b66d、2093e01150、c3477c287b、
44294cc176、c4540e740f、dea6f361cf）。
synthetic：foreign/foreign_void/
foreign_multi/defined_export diff []、
链接 rc0、运行同默认；big300 分片 6 产物
同除 manifest；verbose opt-in stdout=
manifest 字节+stderr 成功行，非法 rc2
无产物，默认带 verbose 不变。
hello 两边 prog.c 同 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B，
cc rc0、运行 rc0、stdout「hello, saasm」，
streaming stdout/stderr 空，manifest 文件在。

## pin / suite / 478 / registry

pin stream143 4 名（foreign_stub_equiv：
由段142 gate_foreign_gap 改名改等价断言；
foreign_shapes_equiv：八形逐字节同；
manifest_quiet_contract：解析器默认关/
opt-in/非法响亮+manifest 文件在且返回值
等文件文本；multi_foreign_unchanged：
多 chunk 原样），stream141
single_fallback_equivalence 的 foreign
断言翻等价。先范围 1950-2100 单跑 151/0
含 4 名，A4 含 4 名全 ok。
suite 分段 2711/0/0 非 full（基线 2708
+3；A450+450+450+922=2272/0，B426/0，
尾13/0，67 调用恰覆盖一次，
stdin</dev/null，TMPDIR 落
.tmp/stream143/tmpdir；A1/A2/A3/B/尾日志
md5 同段142 9d453a81/1ffaca1d/234c347d/
c6cf2b7d/e8e34230，A4 883bafce 含
stream143 4 名；test_sci.ml pin 版 md5
afb43ae9）。
478 四模式 1452 份 md5 + dual 逐例同
段142 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。
478 全扫 match345/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout10，
silent0；单跑 30s 三例 interp/C rc0
stdout 同（acfa451075/ad9bab9cfa/
e4bc24474d），有效口径 match348/timeout7
同段142；b035b476ae thr_sig interp 30s
仍 timeout、C rc8 stdout 同 1 字节，
时序抖动。
registry entries/candidates/tombstones
23/0/18 不变，change_log 181->182 末条
stream143-foreign-stub-manifest-quiet
ruling104940；evidence 10 行；validate
violations 空、generate 后 check-view
diffs 空、gate --expect 23,0,18 ok，
registry_sha256
d95982fbba4e0a60cd79c6f53b15378e9689cc2ae
96eaa6ccdf56b14b27600e9。

## 冻结面

相对 f9480d8：bin/main.ml +18/-（仅
streaming 分支 verbose 解析+静默门，默认
分支一字不动，默认等价由 compare 363/363
stdout 空+hello+verbose 形证明）；
lib/emit_c.ml +64/-（emit_c_stream130_dir
单 chunk linkage 关、stream_verbose 解析器、
注释；默认路径 stream130_active 本就
false/[]，产物逐字节不变由 478 四模式
diffs0 证明）；lib/compile.ml diff0。
其余 test pin、gate 工具、DESIGN/RESULT/
registry/evidence/harness 同步。

## 结论

段142 两缺口关闭：foreign 单 chunk 与默认
逐字节等价、weak stub 链接 rc0；manifest
文件保留、stdout/stderr 默认抑制、verbose
opt-in 恢复。剩余缺口只剩多 chunk ococ 验
（随后，含无 provider foreign 形与
ococ194 units 全量链接运行）；流式仍
shadow/env 门控，未切默认。fam_uncovered218、
47 类型差、刀五与切默认正交登记不变。
held（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
