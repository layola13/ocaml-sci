# RESULT ruili-c KF-NBR-01 sa_std_multipart 守卫（2026-12-24）

依据 muse relay 90469「第三十二段1e93c725
入账。第三十三段自选最弱面probe先行静默0门。
——muse」，基线
1e93c725f271a0731b5a7461936ed83ae83c4176
（第三十二段头，suite1845/0/0，登记
23/0/18 change_log72，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（含第三十二段 sa_cookie jar14 名子簇），
不扩大到 sa_std_multipart 以外新面。

**结论：自选最弱面第三十三段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_multipart 全 18 名
（parse/free/count/part_name/part_filename/
part_content_type/part_header/part_body/
builder_new/builder_free/builder_add_field/
builder_add_file/builder_boundary/
builder_content_type/builder_finish/
buffer_data/buffer_len/buffer_free）。
方向以 interp 为准：len/cap/idx i63 归一
（Int64.to_int 截断，huge62 归负、bit63
归 0），负 len 为空串，超 DATA_MAX
（1073741824）panic101，null 正 len 响亮
error[Runtime]: expected pointer rc1，
null out/olen 槽响亮 store to non-pointer
rc1，cap 短返 9 且 olen 先写，absent
filename/ct 返 100 且 olen 0，unknown part
返 3，unknown builder/buffer 返 2，判定序
不变（parse body→ct→out 槽、header name
先于 part 查找、add unknown/finished 先于
len、finish out 槽先于 builder 查找）。
旧分叉：ASM parse/header/add len 无符号
（负 body/add len SIGSEGV、bit63 body 错过
空串），write_out cap 无符号（负/huge62/
bit63 cap 写穿），idx 无符号（bit63 错过
part0），零句柄别名 slot255 gen0（free/
builder unknown 零误收），buffer 三名无
校验（unknown data 非 null、负句柄
SIGSEGV、free 后仍活）；emit_c
input_len/cap/idx 未 i63 归一（huge62 len
panic101、huge62 cap 写穿、bit63 idx
错过），null 槽静默跳过、null 输入
SIGSEGV。probe 101 形 before
match40/fork61/静默15 → after match95/
fork6/段内静默0（fork6 仅 panic101 明细
文：interp block 明细对 ASM/emit_c
canonical，rc229 同）；pin 10 名；full
suite 1855/0/0（首跑定版）；登记
23/0/18 不变、change_log73；478 全扫
复跑定版 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0
（首跑时序边缘 1 例，见读数）。

选型：登记表 gaps[2] 已闭合面为
cookie 值层/json/yaml/toml/regex/deno/io/
buffer/modstate/sync/chan/growvec/idmap/
env/bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem 等簇；sa_cookie
jar14 名为第三十二段明列残差子簇，按任务
口径不碰。sa_std_multipart 18 名为尚未
覆盖的句柄+len/cap/idx 同构邻簇（纯
parse/builder，无网络/文件副作用），probe
实测 fork61/静默15 为可真推进最弱面，故
取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 1e93c72 | 第三十二段头 |
| probe | a91ccfb | 证据 before，101 形 match40/fork61/静默15 |
| 实施 | 706a186 | ASM len/cap/idx i63+响亮槽+零句柄+buffer 校验毒化，emit_c input_len/cap/idx i63+dup/槽响亮，after 95/101 段内静默0 |
| pin | 0049fdd | mp1 pin 10 名，抽块单跑 10/10 |
| 登记+语料 | f68eac9 | gaps 核正、change_log73、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：新增 .Lmp_loud_ptr/
  .Lmp_loud_store/.Lmp_panic101/
  .Lmp_buf_valid；parse 入口 body/ct len
  shl/sar i63 归一、负钳 0、null 正 len
  响亮、超 DATA_MAX panic101、out 槽 null
  响亮（判定序 body→ct→out）；header name
  len 同守卫且先于 part 查找；add_field/
  add_file 四 len 同守卫（unknown/finished
  判定后）；write_out olen null 响亮、cap
  i63 有符号比、null out 跳过拷贝返 0；
  part_name/filename/ct/header/body idx
  i63 归一；count/free/builder_free/
  add/boundary/ct/finish 零句柄拒（slot255
  gen0 别名）；part_body/builder_new/
  finish/absent olen 槽 null 响亮；buffer
  三名描述符校验（[h]=len、[h+8]=cap>=len、
  heap offset 8 mod 16）+ free 毒化
  [h]=-1/[h+8]=0。
- lib/emit_c.ml：sa_cx_mp_input_len i63
  归一，sa_cx_mp_dup null 正 len 响亮
  expected pointer（先于超帽 panic101），
  write_out olen null 响亮+cap i63，
  part_at idx i63，parse/part_field absent/
  part_body/builder_new/finish 槽 null
  响亮 store to non-pointer（判定序同
  interp）。
- lib/interp.ml：未动（方向真值全在
  interp，无反向修）。

## 读数

- probe（101 形×三端同源码，期望 rc+
  ok/bad+内容打印，脚本 .tmp/mp1/probe.py
  不入仓，静默=同 rc 异 stdout，单形 8s
  上限、stdout 8192 字节限流捕获）：
  before match40/fork61/静默15——fork 含
  parse body/ct len 负/huge62/bit63/超帽/
  null、out 槽 null、count/free 零句柄、
  part idx bit63、cap 负/huge62/bit63、
  header nlen huge62/超帽/null、part_body
  idx bit63/槽 null、builder 零句柄/
  new/finish 槽 null、add_field/file len
  负/huge62/超帽/null、boundary cap
  负/huge62/bit63、buffer unknown/零/负/
  huge62/bit63。期望修正：&ptr 形参改
  plain ptr 声明以便 null 形、roundtrip
  buffer 字节拷贝后 parse（同既有 test
  口径）、ct len 变量不被 finish 覆盖、
  escape name 不验打印长（修正后重跑
  before 定版，interp 非响亮形全 ok，
  响亮形 21 为预期 loud）。after
  match95/fork6/段内静默0，fork6 全为
  超 DATA_MAX panic101 明细文（interp
  block 明细对 ASM/emit_c canonical，
  rc229/stdout 同）。证据
  known-fork-registry-mp1-evidence-
  20261224.jsonl 202 行（before101+
  after101，stdout/stderr 截 512）md5
  28e56c64f5c09b85dcbc396f217ccae4。
- pin：mp1 10 名（parse body len neg、
  parse ct len huge62、part name idx
  bit63、part name cap huge62、header
  nlen huge62、builder unknown zero、
  add field vlen neg、boundary cap
  bit63、buffer unknown unk、ASM 守卫
  文本锁），抽块单独核 10/10，suite 日志
  内 10 名全 ok。净增 10 名。
- full suite：首跑定版 1855/0/0，日志
  .tmp/mp1/suite.log 2037 行 md5
  eae7af2f247f24dd8456c14d2355e8ef，
  尾行原文 `1855 passed; 0 failed;
  0 skipped`，rc0，FAIL 逐名 0，mp1
  10 名全 ok。基线 1845+净增 10=1855
  逐名合。无 flaky。TMPDIR 落
  .tmp/mp1/tmp、stdin /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  72→73（末条 mp1-multipart-guard，
  90469，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  0ae1d522f862138d6d86f56cea598964d8d
  114d882eca6d9a5189a0bd1978a78。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log73/末条 90469；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ck1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 97.2s
  match327/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout11，
  静默0，timeout 未解释1 为 29755ec96b
  interp 超时而 c 完成（ck1 该例 match），
  时序边缘非本段面；复跑定版 91.6s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0，如实披露
  首跑 flaky。与 ck1 全扫 cat diff 0，
  interp_rc/interp_out diff 各 1
  （e4bc24474d rsakeygen 时序形），
  c_rc/c_out diff 0，interp_stderr diff
  0，c_stderr diff 2 为 server_src 弱
  stub 文时序形。证据
  known-fork-registry-corpus478-mp1-
  evidence-20261224.jsonl.gz 入仓
  （11 行，gz 815,182 字节 md5
  9682db1bd6da893351c09ce2775f7a26，
  解压 md5
  9f99f0e92ab20a6fbb0f016efb899e8c）；
  原始 sweep.jsonl 在 .tmp/mp1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 首跑定版与 ck1 同量级（净增
  10 pin，机器负载差异内）。

## 未验/残差/待裁明列

- live 句柄 bit63 形：interp i63 截断
  命中活句柄，ASM gen 表查/emit_c 全宽
  miss，登记残差（同 json/yaml/toml/
  regex/cookie 句柄 bit63 类）；probe
  未含此形。
- len 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp 界检 panic101
  明细、emit_c/ASM 越界读）属登记类，
  未动；probe 未含此形。
- 超 DATA_MAX panic101 明细文（interp
  block 明细对 ASM/emit_c canonical，
  rc229 同）登记残差，probe fork6 即此。
- ASM 活表帽（parsed/builder 各 256 槽、
  part 16/ doc，满返 5/1，interp/emit_c
  无帽）登记残差类（同 modstate/env/
  idmap/chan/sync 活表帽类）；probe 未含
  此形。
- wild heap 描述符巧合形（buffer 校验
  通过的伪造描述符）登记残差类（同 bf1
  buffer 句柄类）；probe 未含此形。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync）、cookie jar14 名子簇、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
