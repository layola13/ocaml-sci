# RESULT ruili-c KF-NBR-01 sa_std_compress 守卫（2026-12-24）

依据 muse relay 90667「33段5d7ee01登记。34段
自选最弱邻簇真修复，held不动。」，基线
5d7ee01c297ce7f4ad99e1fd1d3540b159e98faa
（第三十三段头，suite1855/0/0，登记
23/0/18 change_log73，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（含 cookie jar14 名、multipart
panic101 明细文 fork6、fmt bytes null 正
len、global/bytes_buffer/env/idmap fork、
growvec 超帽、chan、sync、modstate 4096
帽、buffer write_to wh3、io/deno fork2、
json writer 等已列残差），不扩大到
sa_std_compress 以外新面。

**结论：自选最弱面第三十四段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_compress 全 6 名
（supported/encode/decode/buffer_data/
buffer_len/buffer_free）。方向以 interp
为准：fmt/len i63 归一（Int64.to_int 截断，
huge62 归负、bit63 归 0、bit63+1 fmt 归
1），data 切片先于 fmt 判定（负 len 为空
串，null 正 len 响亮 error[Runtime]:
expected pointer rc1，超 DATA_MAX
（1073741824）panic101），fmt4 返 8、其余
坏 fmt 返 1，null out 槽仅成功路响亮
store to non-pointer rc1（坏 fmt/坏流先
返），unknown/dead buffer 返 null/0/2，
判定序不变（data→fmt→out 槽，decode 坏流
先于 out 槽）。旧分叉：ASM fmt 以 edi 截
i32（2^32+1 别名 gzip、1-2^32 别名），len
无符号（负/huge62/bit63 len SIGSEGV），
fmt 判定先于 data（坏 fmt+null 正 len/超
帽静默返 1/8），null out SIGSEGV，decode
块载荷无界检（截断 deflate 静默收）、gzip
n<18 误收，buffer 三名无校验（unknown
data 非 null、负句柄 SIGSEGV、free no-op
死后仍活）；emit_c fmt/len 未 i63 归一
（huge62 len panic101、bit63+1 fmt 拒），
fmt 先于 data，null data/out 静默返 1。
probe 101 形 before match56/fork45/静默
11 → after match96/fork5/段内静默0（fork5
仅 panic101 明细文：interp block 明细对
ASM/emit_c canonical，rc229 同）；pin 10
名；full suite 1865/0/0（复跑定版，首跑
540s 时限内未跑完见读数）；登记 23/0/18
不变、change_log74；478 全扫复跑定版
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0（首跑
时序边缘 1 例，见读数）。

选型：登记表 gaps[2] 已闭合面为
multipart/cookie 值层/json/yaml/toml/
regex/deno/io/buffer/modstate/sync/chan/
growvec/idmap/env/bytes_buffer/global/
fmt/net-addr/DER/crypto/string/str/mem
等簇；任务明列残差子簇均不碰。
sa_std_compress 6 名为尚未覆盖的
fmt/len/句柄同构邻簇（纯编解码，无网络/
文件副作用），probe 实测 fork45/静默11
为可真推进最弱面，故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 5d7ee01 | 第三十三段头 |
| probe | 837b5c9 | 证据 before，101 形 match56/fork45/静默11 |
| 实施 | babb686 | ASM fmt/len i63+data 先行+响亮槽+gzip/zlib/块界检+buffer 校验毒化，emit_c fmt/len i63+data 先行+槽响亮，after 96/101 段内静默0 |
| pin | cda65b2 | cp1 pin 10 名，suite 日志内 10/10 |
| 登记+语料 | e0ad9d1 | gaps 核正、change_log74、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：新增 .Lcomp_loud_ptr/
  .Lcomp_loud_store/.Lcomp_panic101/
  .Lcomp_buf_valid（任一 compress 名声明
  即发）；supported null out 响亮；encode/
  decode 入口 fmt/len shl/sar i63 归一，
  data 先行校验（len<=0 钳空、null 正 len
  响亮、超 DATA_MAX panic101）后 fmt 全宽
  判定，encode null out 响亮（fmt 合法后），
  decode 空流返 1、gzip n>=18 先于读头、
  FEXTRA 两字节界检、FNAME/FCOMMENT 有界
  扫描、zlib n>=2、块载荷 rbx+5+blen<=end
  界检、null out 在流校验后响亮；buffer
  三名描述符校验（[h]=len、[h+8]=cap>=len、
  heap offset 8 mod 16）+ free 毒化
  [h]=-1/[h+8]=0。
- lib/emit_c.ml：sa_cx_comp_i63/
  sa_cx_comp_input（i63 len、null 正 len
  响亮 expected pointer 先于超帽
  panic101）+ sa_cx_comp_loud；encode/
  decode data 先行、fmt i63 归一，supported/
  encode null out 响亮 store，decode null
  out 在解码成功后响亮（坏流先返 1）。
- lib/interp.ml：未动（方向真值全在
  interp，无反向修）。

## 读数

- probe（101 形×三端同源码，期望 rc+
  ok/bad+内容打印，脚本 .tmp/cp1/probe.py
  不入仓，静默=同 rc 异 stdout，单形 8s
  上限、stdout 8192 字节限流捕获）：
  before match56/fork45/静默11——fork 含
  supported null out、fmt 2^32+1/2^32+4/
  1-2^32/bit63+1、encode len 负/huge62/
  bit63/超帽/null 各形、坏 fmt+null 正
  len/超帽、null out、decode 截断 deflate/
  gzip len17/多块截断、decode len
  huge62/bit63/超帽/null 各形、buffer
  unknown 五形与 free 后仍活。期望修正：
  zlib adler 尾字节按 interp 实算核正
  （01 3b 00 d2），修正后重跑 before 定版，
  interp 非响亮形全 ok，响亮形 11 为预期
  loud、panic229 形 5 为超帽。after
  match96/fork5/段内静默0，fork5 全为超
  DATA_MAX panic101 明细文（interp block
  明细对 ASM/emit_c canonical，rc229/
  stdout 同）。证据
  known-fork-registry-cp1-evidence-
  20261224.jsonl 202 行（before101+
  after101，stdout/stderr 截 512）md5
  38a249bcb0e3e2d1ff11cecc616f6ef2。
- pin：cp1 10 名（enc len neg、enc len
  huge62、enc fmt f32p1、enc fmt f63p1、
  dec deflate trunc、dec gzip len17、dec
  len bit63、buffer unknown unk、buffer
  free dead、ASM 守卫文本锁），suite 日志
  内 10 名全 ok。净增 10 名。
- full suite：首跑 540s 时限截断（1716
  ok、cp1 10/10 已过、FAIL 逐名 0，日志
  .tmp/cp1/suite.log 1892 行 md5
  22c518d0611bd31ffa946237b1e96fd6，机器
  负载/网络等待时序形，非本段面）；复跑
  定版 1865/0/0，9m49s（10 分钟单次上限
  内），日志 .tmp/cp1/suite2.log 2046 行
  md5 ad04ee2525e8c8290afe125dae4d02d3，
  尾行原文 `1865 passed; 0 failed;
  0 skipped`，rc0，FAIL 逐名 0，cp1 10
  名全 ok。基线 1855+净增 10=1865 逐名合。
  TMPDIR 落 .tmp/cp1/tmp、stdin
  /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  73→74（末条 cp1-compress-guard，90667，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  87b2c233723a2858f9652972cc1740412a827
  57cc06936f6abbea292c383fbb4。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log74/末条 90667；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 mp1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 96.0s match327/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout11，静默0，timeout
  未解释1 为 29755ec96b interp 超时而 c
  完成（mp1 定版该例 match），时序边缘非
  本段面；复跑定版 90.6s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0，如实披露首跑
  flaky。与 mp1 全扫 cat/interp_rc/
  interp_out/c_rc/c_out/interp_stderr
  diff 各 0，c_stderr diff 3 为 server_src
  弱 stub 文时序形。证据
  known-fork-registry-corpus478-cp1-
  evidence-20261224.jsonl.gz 入仓（11 行，
  gz 819,146 字节 md5
  8995991b18ad98714e4a1e78ee00e531，解压
  md5 ac1c01f2b773cd2f22e011107f3ad098）；
  原始 sweep.jsonl 在 .tmp/cp1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无锁无分配；
  suite 复跑定版与 mp1 同量级（净增 10
  pin，机器负载差异内）。

## 未验/残差/待裁明列

- live 句柄 bit63 形：interp i63 截断
  命中活句柄，ASM 描述符校验/emit_c 全宽
  miss，登记残差（同 json/yaml/toml/
  regex/cookie/multipart 句柄 bit63 类）；
  probe 未含此形。
- len 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp 界检 panic101
  明细、emit_c/ASM 越界读）属登记类，
  未动；probe 未含此形。
- 超 DATA_MAX panic101 明细文（interp
  block 明细对 ASM/emit_c canonical，
  rc229 同）登记残差，probe fork5 即此。
- ASM heap 累积帽（alloc 满返 5，interp/
  emit_c 无帽）登记残差类（同累积帽类）；
  probe 未含此形。
- wild heap 描述符巧合形（buffer 校验
  通过的伪造描述符，含跨族同构描述符）
  登记残差类（同 bf1/mp1 buffer 句柄类）；
  probe 未含此形。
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
