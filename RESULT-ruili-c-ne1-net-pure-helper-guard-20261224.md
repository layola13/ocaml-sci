# RESULT ruili-c KF-NBR-01 sa_std_net 纯助手守卫（2026-12-24）

依据 muse relay 91054「36段登记37自选。」，基线
950b64c349918db6f5f9658dd005fd436ccd82fd
（第三十六段头，suite1885/0/0，登记
23/0/18 change_log76，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_std_net 纯助手 9 名以外
新面（net 网络面 connect/send/recv 等未动）。

**结论：自选最弱面第三十七段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net 纯助手全 9 名
（sha256_hex、ja3_hash、ja4_hash12、
error_code_from_status、error_code_from_posix、
error_code_from_wsa、error_code_from_native、
error_platform、error_code_name）。方向以
interp 为准：len/cap/code i63 归一
（Int64.to_int 截断，huge62 归负、bit63
归 0），digest 负 len 作空串、超 DATA_MAX
（1073741824）或 null 正 len 返 6，cap
负/huge62/bit63 截断返 9，olen 先清零且
null olen 响亮 store to non-pointer，
null out 跳拷贝仍报 olen，name cap0 只报
olen、null out 返 1、cap 负返 9 不拷贝，
判定序不变。旧分叉：ASM digest cap/plen
无符号（负 plen SIGSEGV、负 cap 写穿、
null olen/input/out 返 1），error_code
四名与 name code edi 截 i32（2^32+k 别名
k、huge62 作 code0），name cap 无符号
（负/huge62/bit63 写满名）；emit_c digest
负 len 返 6、null out 返 6、null olen
跳过；interp name cap 负 String.sub 崩
rc2（本段修）。probe 119 形 before
match71/fork48/静默31 → after
match119/fork0/段内静默0；pin 10 名；
full suite 1895/0/0；登记 23/0/18 不变、
change_log77；478 全扫复跑定版
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0（首跑
时序边缘 1 例，见读数）。

选型：登记表 gaps[2] 已闭合面为 ws 帧面/
url_parse/compress/multipart/cookie 值层/
json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem 等簇；任务明列
残差子簇均不碰。sa_std_net 纯助手为尚未
覆盖的 len/cap/code/null 槽同构邻簇
（纯摘要哈希+错误码映射，无网络/文件
副作用），且 ASM code edi 截 i32 为
2^32+k 别名静默错、interp name cap 负
崩溃，probe 实测 fork48/静默31，故取
整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 950b64c | 第三十六段头 |
| probe | 753deac | 证据 before，119 形 match71/fork48/静默31 |
| 实施 | aacf222 | ASM/emit_c 守卫+interp name cap 修，after 119/119 段内静默0 |
| pin | 02676a3 | ne1 pin 10 名 |
| 登记+语料 | 1e5315a | gaps 核正、change_log77、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：digest 三名 plen/cap
  i63、null olen 响亮、null out 跳拷贝
  报 olen、超帽/null 正 len 返 6；
  error_code 四名与 name code 全宽 i63
  比较（去 edi 截 i32 别名）；name cap
  i63（负返 9、bit63 作 cap0）。
- lib/emit_c.ml：digest 三名 len/cap i63
  与 null olen/out 序对齐 interp。
- lib/interp.ml：error_code_name cap 负
  返 9（原 String.sub 负长崩 rc2），
  其余方向真值全在 interp。

## 读数

- probe（119 形×三端同源码，期望 rc+
  ok/bad+槽/字节打印，脚本 .tmp/ne1/
  probe.py 不入仓，静默=同 rc 异 stdout）：
  before match71/fork48/静默31，after
  match119/fork0/段内静默0。证据
  known-fork-registry-ne1-evidence-
  20261224.jsonl 238 行（before119+
  after119）md5
  c331627092db0cfdfcc5cf8f3e50c02a。
- pin：ne1 10 名（sha len neg、sha cap
  neg、sha nullout、ja3 len bit63、ja4
  nullin pos、from posix big32、from wsa
  huge62、name cap neg、name cap bit63、
  asm guard text），suite 日志内 10 名
  全 ok。净增 10 名。
- full suite：1895/0/0，定版跑 9m58.1s
  （10 分钟单次上限内），日志
  .tmp/ne1/suite6.log 2076 行 md5
  2ad5e4ae7b8a9a55e44127aa5e6c0860，尾行
  原文 `1895 passed; 0 failed;
  0 skipped`，rc0，FAIL 逐名 0，ne1 10
  名全 ok。基线 1885+净增 10=1895 逐名
  合。如实披露：前 worker 三跑均 590s
  超时于尾部 tls/mlkem 面（2037/2040/
  2040 行、FAIL0、ne1 10/10 已 ok，另
  尾段单跑 37/37）；收尾续跑首跑被
  runtime 重启中断（732 行、FAIL0），
  二跑 600s 超时于 mlkem768 section7
  （2068 行、ok1892、FAIL0），三跑定版。
  TMPDIR 落 .tmp/ne1/tmp、stdin
  /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  76→77（末条 ne1-net-pure-helper-guard，
  91054，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  80caf4a66528f7e53654982ffc1dc18fba1c18d
  4e7f01d4f2570e6b02d8b2e。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log77/末条 91054；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ws1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 98.3s match327/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout11，静默0，timeout
  未解释1 为 29755ec96b interp 超时
  （ws1 定版该例 match），时序边缘非
  本段面；复跑定版 92.2s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0，如实披露首跑
  flaky。与 ws1 全扫 cat/interp_rc/
  interp_out/c_rc/c_out/interp_err diff
  各 0，c_err diff 3 为 server_src 弱
  stub 文时序形。证据
  known-fork-registry-corpus478-ne1-
  evidence-20261224.jsonl.gz 入仓（11 行，
  gz 835,344 字节 md5
  a6c032f519908c3461cb3995775940ba，解压
  md5 47d7b78c3ffa7776ef107f47ea8a9181）；
  原始 sweep.jsonl 在 .tmp/ne1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无整串拷贝
  新增、无锁；digest 仍流式/定长输出。

## 未验/残差/待裁明列

- len 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp 界检捕获返
  家族码、ASM/emit_c 越界读）属登记类，
  未动；probe 未含此形。
- wild in/out/olen 指针（interp present
  判定/响亮 store、ASM/emit_c 解引用）
  属一般 null-OOB 登记类，未动；probe
  未含此形。
- net 网络面（connect/send/recv/accept/
  listen 等）未覆盖，维持现形；本段只
  收纯助手 9 名。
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
