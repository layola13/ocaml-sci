# RESULT ruili-c 段142 切默认门禁证据包（2026-12-29）

依据 muse relay 104873：「段141入账,清单归零。
裁定:暂不切默认。段142做切默认门禁证据包:
streaming与默认全语料逐字节对拍+478+hello+
耗时,缺口逐名列,推后报号。」基线 2a73ce1，
DESIGN checkpoint 4d1e131，实现 5527e6b，
registry cd36d91。只出证据，不切默认。

## 口径

默认 = build-c 单文件（multi-TU 默认段128，
shrink/constpool 默认开，成功 stdout 空）；
streaming = SA_EMIT_C_STREAM131=1 单 chunk
目录（段141 回退段130 形，stdout=manifest）。
同源同 stem prog 逐字节对拍，工具
tools/stream142_gate.py（compare/hello/
synthetic/timing 可复跑，原始读数
.tmp/stream142/*.jsonl）。语料 478 =
corpus.json 475 + examples hello/fib/vtable
3（段141 同口径）；fam_aligned 94388/94606
uncovered218 是同一 478 逃生模式 dual 族
对齐读数，非另一套语料，本段复跑不变。
多 chunk 无默认对应物（默认目录响亮），
不对拍、只登记缺口。

## 全语料逐字节对拍（compare，18.8s 并行4）

- identical_c 363/363：C 产物逐字节全同，
  默认 C 总量 17616826 同段141；streaming
  仅多 stream130_manifest.json 一份
  （363/363，合计 70153B，stream 总量
  17686979），stdout=manifest 字节 363/363。
- both_reject 115/115：两边 rc1；105 例
  stderr 原文同；10 例仅前缀差
  （「error: build-c:」vs「error: build-c
  stream131:」，emit 段拒绝）逐名：
  1fb6868503、55a837bdb9、ad38091327、
  a474fe03cc、61f417b66d、2093e01150、
  c3477c287b、44294cc176、c4540e740f、
  dea6f361cf。
- c_diff 0、rc_mismatch 0、
  file_set_mismatch 0。8 例含
  unimplemented extern stub 两边逐字节同
  （9457cd26d3、b6f4c2fd2b、47b3403ea5、
  703f815919、1ae1238210、85c0669361、
  7233d01d93、ea49857b41，core/extern
  stub 非 foreign 形）。
- 语料覆盖盲区：@export 0 例、分片 0 例，
  下两形靠合成形补，语料对拍看不见。

## 合成形（synthetic）

- plain：prog.c md5 074cb5e8 两边同，
  仅多 manifest。
- foreign（@export rt_add 无体）：默认
  prog.c 3490B md5 05196814，发 SA_WEAK
  stub rt_add、调用 rt_add，链接 rc0；
  streaming 3334B md5 f919507d，发外部
  声明 uint64_t sa_rt_add、调用
  sa_rt_add，链接 rc1（undefined
  reference sa_rt_add）。切默认直路由
  此形行为/链接面改变，头号缺口。
- big300 export（可达分片）：6 份产物
  （prog.c+2 shard+2 header+tu manifest）
  逐字节全同，仅多 stream130 manifest。
- reject：rc1 两边，stderr 同，无产物。
- multichunk：默认目录 rc1
  ImportResolutionFailed Is a directory；
  streaming rc0 产物 9 份。无默认对应物。

## hello / 耗时

hello 两边 prog.c 同 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
同段141；两边 cc rc0、运行 rc0、stdout
「hello, saasm」。
耗时同机串行单进程、全 478、3 轮交替序、
逐例落盘 timing.jsonl：轮0 默认 12.59s /
streaming 13.00s（中位 0.0245/0.0253），
轮1 12.95/13.42（0.0245/0.0256），轮2
12.78/13.18（0.0247/0.0257）；可发射 363
例三轮均值默认 11.13s / streaming
11.48s。streaming 约慢 3.1–3.6%，中位
约 +1ms/例（manifest+目录面开销）。

## pin / suite / 478 / registry

pin stream142 5 名（gate_identical_file_
set：文件集差恰 manifest 一份；
gate_foreign_gap：foreign 差形定版；
gate_sharded_identical：300 export 分片
同除 manifest；gate_reject_parity：坏源
两边响亮无产物；gate_default_off：env
关 Stream_off、默认单文件无 manifest
面），先 gate 范围 1800-2200 单跑 401/0
含 5 名，A4 含 5 名全 ok。
suite 分段 2708/0/0 非 full（基线 2703
+5；A450+450+450+919=2269/0，B426/0，
尾13/0，67 调用恰覆盖一次，
stdin</dev/null，TMPDIR 落
.tmp/stream142/tmpdir；A1/A2/A3/B/尾日志
md5 同段141 9d453a81/1ffaca1d/234c347d/
c6cf2b7d/e8e34230，A4 79c92e06 含
stream142 5 名；test_sci.ml pin 版 md5
0de36af8）。
478 四模式 1452 份 md5 + dual 逐例同
段141 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。
478 全扫 match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0，timeout 集合段141；单跑 30s
四例 interp/C rc0 stdout 同（29755ec96b/
acfa451075/ad9bab9cfa/e4bc24474d），有效
口径 match348/timeout7；b035b476ae
thr_sig interp 30s 仍 timeout、C rc8
stdout 同 1 字节，时序抖动。
registry entries/candidates/tombstones
23/0/18 不变，change_log 180->181 末条
stream142-default-switch-gate
ruling104873；evidence 10 行；validate
violations 空、generate 后 check-view
diffs 空、gate --expect 23,0,18 ok，
registry_sha256
c3073ff9297aa04c01302f0a6b3703020b297b11c
216121f43c23ca34aaaafca。

## 冻结面

相对 2a73ce1：tools/stream142_gate.py
新 +396、test/test_sci.ml +136（pin 5
名）；bin/main.ml、lib/compile.ml、
lib/emit_c.ml 全部 diff0。其余为 DESIGN/
RESULT/registry/evidence/harness 同步。
默认行为零变化，流式仍 shadow/env 门控。

## 门禁结论

语料字节门：过。363/363 C 逐字节同、
115/115 拒绝同面（10 例 stderr 仅前缀）、
hello 同、耗时 +3% 量级。
切默认仍缺（逐名，须裁定/补证）：
1. foreign stub 语义差：@export 无体形
   默认 weak stub 可链接运行，streaming
   外部声明无提供者链接失败；语料零覆盖，
   须裁定接受新语义或先补 stub 等价。
2. 产物面：streaming 多一份
   stream130_manifest.json + stdout
   manifest + stderr 行，默认 stdout 空；
   切默认须裁定该面保留/抑制/改形。
3. 多 chunk 无默认对应物，不可对拍；
   ococ194 units 373 chunk 全量链接运行
   未验（段131 登记，源不在本树，本段
   未复跑，不冒充全量）。
4. 语料无分片例（合成 big300 已补同）；
   fam_uncovered218、47 类型差待 BEAR、
   刀五未做，均与切默认正交登记。
held（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/
memory，待 watch 核推回读。
