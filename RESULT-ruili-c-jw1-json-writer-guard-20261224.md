# RESULT ruili-c KF-NBR-01 sa_json writer/scanner/stream 守卫（2026-12-24）

依据 muse relay 90250「第三十段df782519
入账。第三十一段自选同构面probe先行静默0
为门。——muse」，基线
df7825196488bf85daeeb9bfd0143eee221fb5f5
（第三十段头，suite1825/0/0，登记
23/0/18 change_log70，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_json writer/scanner/
stream 以外新面。

**结论：自选最弱面第三十一段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_json writer/scanner/
stream 31 名（writer 21：new/begin_object/
begin_array/write_bool/write_i64/write_f64/
write_string/write_null/write_node/
end_object/end_array/object_field/
field_string/field_bool/field_i64/field_f64/
field_null/field_node/finish/finish_buffer/
free；scanner 5：new/feed/end_input/next/
free；stream 5：new/next/get_slice_ptr/
get_slice_len/free；即第三十段 RESULT 登记
的 writer/scanner/stream 残差子簇，现读
interp 分发为 21+5+5=31 名）。方向以 interp
为准：ws/klen/vlen/len i63 归一（Int64.to_int
截断，huge62 归负、bit63 归 0），负 len/klen/
vlen 为空串/空 key，超 DATA_MAX
（1073741824）或 null 正 len 返 1
（stream_new 返 0），unknown 句柄返 2，
判定序不变（unknown 先于 complete 先于
len，scanner ended 先于 len）。旧分叉：ASM
ws/klen/vlen/len 无符号且 unwrap/finish/
free 野句柄直接解引用（负/huge len 与负/
bit63 句柄 SIGSEGV，负 len 错过空串），
field 先 append 后验 scalar（unknown node/
over vlen 残留「{」），stream/scanner free
不毒化 magic（二 free 返 0、死后仍活）；
emit_c ws/klen/dlen/len 未 i63 归一
（huge62/bit63 分叉）。probe 111 形 before
match68/fork43/静默16 → after match111/
fork0/段内静默0；pin 10 名；full suite
1835/0/0（第三跑定版，前两跑各一例无关
时序 flaky，见读数）；登记 23/0/18 不变、
change_log71；478 全扫 match328/mismatch0/
timeout10 静默0，mismatch 未解释0，
timeout 未解释1（rsakeygen 时序边缘，
见读数）。

选型：登记表 gaps[2] sa_json 核心已于
第三十段修闭，writer/scanner/stream 为其
明列残差子簇且与核心同构（句柄+len/klen
守卫形），probe 实测 fork43/静默16 为
可真推进最弱面，故取之整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | df78251 | 第三十段头 |
| probe | 2f921cd | 证据 before，111 形 match68/fork43/静默16 |
| 实施 | 1a7dc81 | ASM i63+堆区守卫+field 预验/rollback+free 毒化，emit_c i63，after 111/111 段内静默0 |
| pin | 917dac8 | jw1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | a4ef3c4 | gaps 核正、change_log71、harness 锚、478 证据 gz、probe after 证据 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：.Ljw_unwrap 加堆区范围
  守卫（sa_heap..sa_heap+1090519040，野/负/
  bit63 句柄不再解引用），writer_finish
  判定与 writer_free 同形守卫；writer_new
  ws i63 后有符号判 0..6；write_common
  string 形、object_field、field_common
  klen/vlen 入口 i63 守卫（负归空串/空 key、
  超帽/null 正 len 返 1 且不 append，判定序
  与 interp 同）；field_common 预验 node
  句柄与 f64 非有限（nonportable 除外），
  rollback 除 buf 长外恢复 pending 与顶层
  count；stream_new len i63（<=0 空流、
  超帽/null 正 len 返 0）；scanner_feed
  len i63（<=0 空 feed 返 0，ended 先判）；
  stream/scanner free 毒化 magic
  （[h+64]=0，二 free/死后访问返家族码）。
- lib/emit_c.ml：writer_new ws、writer_write
  string dlen、object_field/field klen 与
  field_string dlen、stream_new/scanner_feed
  len 入口 sa_cx_json_i63 归一（js1 已备
  helper，sa_cx_json_bytes 既有负空串/超帽/
  null 正 len 失败形不变）。
- lib/interp.ml：未动（方向真值全在 interp，
  无反向修）。

## 读数

- probe（111 形×三端同源码，期望 rc+
  ok/bad+内容打印，脚本 .tmp/jw1/probe.py
  不入仓，静默=同 rc 异 stdout，单形 8s
  上限、stdout 8192 字节限流捕获）：before
  match68/fork43/静默16——fork 含 writer
  unknown 句柄六形、write/field/object_field
  负/huge62/bit63 klen/vlen 与 null 正 len
  ASM SIGSEGV，ws bit63、objfield/field
  klen/vlen over、field_node unknown、
  scanner feed 负/huge62/bit63 len 与 null
  负 len、scanner/stream 二 free、stream
  负/huge62/bit63/over len 与 null 负 len
  静默。期望修正 1 形（p028 begin after
  complete 期望 0 误写实为 1，before 三端
  同 bad 的 match，修正单跑三端 ok，
  计数不变，证据行已换修正行）。after
  match111/fork0/段内静默0，111 形全 ok。
  证据 known-fork-registry-jw1-evidence-
  20261224.jsonl 222 行（before111+
  after111，stdout/stderr 截 512）md5
  1938d291a1949d896c3577a0a045e6c0。
- pin：jw1 10 名（writer new ws bit63、
  writer unknown begin、write string len
  huge62、object_field klen over、
  field_string vlen over、field_node
  unknown、scanner feed len neg、scanner
  free double、stream new len over、ASM
  守卫文本锁），抽块单独核 10/10，suite
  日志内 10 名全 ok。净增 10 名。
- full suite：三跑。首跑 1834/1/0
  （586.9s，FAIL 逐名 emit_c core_pty，
  与本段无关的 pty 时序形）；二跑 1834/1/0
  （579.3s，core_pty ok，FAIL 逐名 ssh
  server openssh pubkey interop，ssh 时序
  形）；三跑定版 1835/0/0（579.9s
  <10 分钟），日志 .tmp/jw1/suite.log
  2016 行 md5
  6bb68a49c97216ced946f2bd4b760fe6，尾行
  原文 `1835 passed; 0 failed; 0 skipped`，
  rc0，FAIL 逐名 0，jw1 10 名全 ok。
  基线 1825+净增 10=1835 逐名合。两例
  flaky 互在对方跑次 ok、均非本段面，
  如实披露不冒认首跑定版。TMPDIR 落
  .tmp/jw1/tmp、stdin /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  70→71（末条 jw1-json-writer-guard，
  90250，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  6062730549992cd2e6880d4a0828c7b1f9224f
  bd0d4c46d33ae188522472f8e6。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log71/末条 90250；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 js1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match326/
  timeout12（两例 interp 超时时序形），
  复跑定版 89.1s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价9/未解释1——未解释
  1 为 e4bc24474d rsakeygen_src interp
  超时而 c 端完成（js1 该例两端超时登记
  等价），时序边缘非本段面，如实披露。
  与 js1 全扫 cat/interp_rc/interp_out/
  interp_stderr 逐名 diff 0，c_rc/c_out
  diff 1（即 rsakeygen），c_stderr diff
  3 为 weak-stub 重复文时序形。证据
  known-fork-registry-corpus478-jw1-
  evidence-20261224.jsonl.gz 入仓（11 行，
  gz 813,035 字节 md5
  22b0087c3d88e5d681025302f3eddc11，解压
  md5 f86447d09a5eae6b7d813f9470ec76fc）；
  原始 sweep.jsonl 在 .tmp/jw1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 三跑 579–587s 对 js1 565s，
  同量级（净增 10 pin，机器负载差异内）。

## 未验/残差/待裁明列

- live 句柄 bit63 形：interp i63 截断命中
  活句柄，ASM 堆区守卫/emit_c 全宽 miss，
  登记残差（同核心/yaml/toml/regex 句柄
  bit63 类）；probe 未含此形。ASM 堆区内
  野指针巧合 magic 形同登记类。
- len/klen/vlen 在 DATA_MAX 内但超实际
  buffer 的 sub-cap over-read（interp
  界检被 try 捕获返家族码、emit_c/ASM
  越界读）属登记类，未动；probe 未含此形。
- ASM scanner feed 累积 1048560 字节帽
  （interp/emit_c 无帽，超帽 feed ASM
  返 1）与 writer depth 256 帽
  （begin 深度>=256 ASM 返 1，interp/
  emit_c 无帽）登记残差；probe 未含此形。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync）、RLIMIT_AS 代价，未动。
  超帽正数 malloc/realloc fork2 维持
  登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
