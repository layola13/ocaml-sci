# RESULT ruili-c KF-NBR-01 sa_modstate 守卫（2026-12-24）

依据 muse relay 89426「第二十二段03339977
入账。第二十三段自选最弱面即开工。」
基线 03339977531c4d8b8302d1d0ba5d96e4324c37e8
（第二十二段头，suite1745/0/0，登记
23/0/18 change_log62，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删），
磁盘 110G。不推送、不发 relay、不改水位
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（一般 null/OOB、
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形）。

**结论：自选最弱面第二十三段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_modstate 四名
（sa_modstate_get_u64/sa_modstate_set_u64/
sa_modstate_get/sa_modstate_set）。方向以
interp 为准：全宽 key/value、alias 同表、
0/负/2^62/bit63 key 互异、miss 返 0、
overwrite、set 返 0，无条数帽（emit_c
realloc 无帽同形）。旧分叉：ASM 64 条表，
第 65 个 distinct key set 返 5 且静默丢弃
（get 返 0），与 interp/emit_c 返 0 读回
静默分叉。probe 58 形 before match26/
fork32/静默32 → after match57/fork1（p58
4097 条帽残差）/段内静默0；pin 10 名；
full suite 1755/0/0；登记 23/0/18 不变、
change_log63；478 全扫 match328/
mismatch0/timeout10 未解释0
（flaky 披露见下）。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面残差挂账。前段已覆盖 mem_copy/
null helpers/unicode/malloc/sa_str/
sa_string 检索+产出/crypto hash+余簇/
DER/net 地址/sa_fmt/sa_global/
sa_bytes_buffer/sa_env/sa_idmap/sa_idset/
sa_growvec/sa_chan/sa_sync；sa_modstate
四名为未覆盖的键表邻簇（与 sa_env/
sa_idmap 同为活表帽旧形，64 条为现存
最小帽），方向已锁可真推进；一般
null-OOB 与累积超帽维持登记。sa_deno
atob/btoa 亦未覆盖，但 null 正 len 方向
三端分歧（interp Runtime 响亮/emit_c
返 0/ASM SIGSEGV）未锁，本段不取。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 0333997 | 第二十二段头 |
| probe | 062e2dd | 证据 before，58 形 match26/fork32/静默32 |
| 实施 | 92fbd43 | ASM 表 64→4096 条，after 57/58 段内静默0，证据补 116 行 |
| pin | 793f364 | ms1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | d061e85 | gaps 核正、change_log63、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sa_modstate 表 64→4096
  条（.Lmod_set_new cmp rcx,64→4096，
  sa_modstate_tab .skip 1024→65536），
  bss 净增 63KiB；get/set 线性查全宽
  key 不变，alias 双标签不变。
- lib/interp.ml、lib/emit_c.ml：未动
  （方向真值，两端本就无帽）。

## 读数

- probe（58 形×三端同源码，期望 rc+
  ok/bad，脚本 .tmp/ms1/probe.py 不入仓，
  静默=同 rc 异 stdout，单形 8s 上限）：
  before match26/fork32/静默32——静默32
  全为超过 64 distinct key 形（65/66/
  100/130/200/1000/4096 条、fill64 后
  新 key、stride/base 变体、65th 为
  bit63/负/2^62 key、overwrite-all65
  的 set 返回和），ASM bad 对两端 ok；
  ≤64 条、alias、bit63/负 key/value、
  overwrite 既有 key 全 match。after
  match57/fork1/段内静默0，唯一 fork
  p58 many4097 为 4096 活表帽残差
  （ASM 第 4097 distinct key set 返 5
  静默丢弃，两端无帽）。证据
  known-fork-registry-ms1-evidence-
  20261224.jsonl 116 行（before58+
  after58）md5 447da9b6c72d53845fee37
  bade6e6d25。
- pin：ms1 10 名（set/get、alias 交叉、
  bit63 key 互异、65 条、fill64 新
  65th、1000 条、65th bit63 key、
  overwrite-all65、4096 条、ASM 守卫
  文本锁），抽块单独编译跑 10/10
  （.tmp/ms1/pin_only），suite 日志内
  10 名全 ok。净增 10 名。
- full suite：一跑日志 .tmp/ms1/suite.log
  1936 行 md5 baad7800eb9a350e25be92f
  8bbc76182，尾行原文 `1755 passed; 0
  failed; 0 skipped`，rc0，536.1s <10
  分钟，FAIL 逐名 0。基线 1745+净增
  10=1755 逐名合。TMPDIR 落
  .tmp/ms1/tmp。无 flaky FAIL。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  62→63（末条 ms1-modstate-guard，
  89426，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  c547816bd40e11e20e77aa4e193764d5053
  6b64f2f463be90545370b8ee0a4a1。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log63/末条 89426；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 sy1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。定版跑 89.7s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 sy1
  全扫 cat/rc/stdout 逐名 diff 0
  （c_stderr diff 3 为 server_src
  weak-stub 重复文时序形）。语料
  sa_modstate 文本 2 例（5a456d7953/
  ad9bab9cfa），cat 逐名不变。flaky
  披露：首跑 match326/timeout12，
  29755ec96b 与 9167d8f1f9 interp 5s
  timeout（consumer 判 flaky 边缘2、
  未解释0）；第二跑定版登记等价10。
  证据 known-fork-registry-corpus478-
  ms1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 769,805 字节 md5
  4ba2aa4c8f2e8b0bec7e8231dd35c2cb，
  解压 md5 2964b935f95ef31ad73580ab
  a3f2adcb）；原始 sweep.jsonl 在
  .tmp/ms1/corpus478/（scratch 保留
  未清）。
- 性能：ASM get/set 线性扫 entry 表，
  正常 modstate key 在表头命中；无锁
  无分配。bss 净增 63KiB。suite 536.1s
  对 sy1 541.7s，同量级无回退读数
  （净增 10 pin）。

## 未验/残差/待裁明列

- ASM 活表帽：4096 条满后新 distinct
  key set 仍返 5 静默丢弃（p58 实测），
  interp/emit_c 无帽，活表帽残差登记
  未硬修，待裁（同 sa_env/sa_idmap 形）。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 wild 非 null ptr、
  sa_deno atob/btoa null 方向未锁）、
  bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面、heap
  累积超帽 panic107、unicode 40M arena
  残差、RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
- 478 flaky：首跑 29755ec96b 与
  9167d8f1f9 interp timeout（见读数），
  未修（非本段面）。
