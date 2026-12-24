# RESULT ruili-c KF-NBR-01 sa_std_url_parse 守卫（2026-12-24）

依据 muse relay 90790「34段d50d904登记suite1865。35段
自选最弱邻簇续。」，基线
d50d9048ca2504050e278ba070a90d9d5177762c
（第三十四段头，suite1865/0/0，登记
23/0/18 change_log74，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（含 cookie jar14 名、multipart/
compress panic101 明细文 fork、fmt bytes
null 正 len 等已列残差），不扩大到
sa_std_url_parse 以外新面。

**结论：自选最弱面第三十五段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_url_parse 单名 12 参
（url/ulen、scheme/host/path out+cap+len、
port）。方向以 interp 为准：ulen i63 归一
（Int64.to_int 截断，huge62 归负、bit63
归 0），非正或超 DATA_MAX（1073741824）
ulen 返 1（空切片/界检 panic 被捕获），
null url 返 1，null out/len/port 独立跳过
（null out cap0 仍报 len），cap 负位作巨大
（cap>=0 且组件长>cap 才截断返 9），len
槽截断判定前清零（截断时该槽 0、后续槽/
port 不动），port U32 末写，dest 与输入
重叠时按快照读组件（interp 子串提取）。
旧分叉全在 ASM：ulen 无符号（负/huge62/
bit63/超帽 len 越界扫描、以巨大 len 解析
静默错组件/槽），组件源指向输入（scheme/
host out 或 len 槽别名输入时先行 copyout
覆盖未读组件，静默错）；interp/emit_c 原
已 i63 归一+alias 快照对齐。probe 99 形
before match90/fork9/静默9 → after
match99/fork0/段内静默0；pin 10 名；full
suite 1875/0/0；登记 23/0/18 不变、
change_log75；478 全扫复跑定版
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0（首跑
时序边缘 1 例，见读数）。

选型：登记表 gaps[2] 已闭合面为
compress/multipart/cookie 值层/json/yaml/
toml/regex/deno/io/buffer/modstate/sync/
chan/growvec/idmap/env/bytes_buffer/
global/fmt/net-addr/DER/crypto/string/
str/mem 等簇；任务明列残差子簇均不碰。
sa_std_url_parse 为尚未覆盖的 len/cap/
null 槽/alias 同构邻簇（纯解析，无网络/
文件副作用），probe 实测 fork9/静默9 为
可真推进最弱面，故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | d50d904 | 第三十四段头 |
| probe | 58ade8f | 证据 before，99 形 match90/fork9/静默9 |
| 实施 | ad6401e | ASM ulen i63+非正/超帽返1+dest 重叠 heap 快照，after 99/99 段内静默0 |
| pin | 939212b | ur1 pin 10 名 |
| 登记+语料 | b3ac895 | gaps 核正、change_log75、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sa_std_url_parse 入口
  ulen shl/sar i63 归一，非正或超
  DATA_MAX 返 1；七个 dest（scheme/host/
  path out+len、port）任一与输入区间
  [url,url+ulen) 重叠（dest 区间按 ulen
  计）时先把输入快照到 heap bump 区
  （heap_cap 界检，超帽返 1）再解析，
  组件源改指快照，dest 写回原址。
- lib/interp.ml、lib/emit_c.ml：未动
  （方向真值全在 interp，emit_c 原已
  ulen 界检+alias 快照对齐）。

## 读数

- probe（99 形×三端同源码，期望 rc+
  ok/bad+组件/槽打印，脚本 .tmp/ur1/
  probe.py 不入仓，静默=同 rc 异 stdout，
  单形 8s 上限、stdout 8192 字节限流
  捕获）：before match90/fork9/静默9——
  fork 全 ASM：ulen 负/-5/huge62/bit63/
  超帽 5 形，alias scheme out=buf+2、
  host out=buf+20、slen 槽=buf、hlen
  槽=buf+16 共 4 形；interp 与 emit_c
  99 形全同，interp 非响亮形全 ok。
  期望修正：U1 实长 40 非 41、null 槽须
  &np（np=0 as ptr）、alias 拷贝改
  getb 辅助，修正后重跑 before 定版。
  after match99/fork0/段内静默0。证据
  known-fork-registry-ur1-evidence-
  20261224.jsonl 198 行（before99+
  after99，stdout/stderr 截 512）md5
  5584a3dad0860ff4d528b01d71bba485。
- pin：ur1 10 名（len neg、len huge62、
  len bit63、len over、alias sout buf2、
  alias hout buf20、alias slen buf、alias
  hlen buf16、null sout cap0、ASM 守卫
  文本锁），suite 日志内 10 名全 ok。
  净增 10 名。
- full suite：1875/0/0，一次跑定版，
  9m59s（10 分钟单次上限内，含 pin 提交
  的整命令计时，suite 本体略少），日志
  .tmp/ur1/suite.log 2056 行 md5
  26d645f1cb8a575c84d6e2878ef42622，尾行
  原文 `1875 passed; 0 failed;
  0 skipped`，rc0，FAIL 逐名 0，ur1 10
  名全 ok。基线 1865+净增 10=1875 逐名合。
  TMPDIR 落 .tmp/ur1/tmp、stdin
  /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  74→75（末条 ur1-url-parse-guard，
  90790，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  52db1659ca2dd54a927e11271f99d43d6e5f8
  621e3e29b70bc634588b11969e7。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log75/末条 90790；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 cp1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 97.4s match327/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout11，静默0，timeout
  未解释1 为 29755ec96b interp 超时而 c
  完成（cp1 定版该例 match），时序边缘非
  本段面；复跑定版 94.1s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0，如实披露首跑
  flaky。与 cp1 全扫 cat/interp_rc/
  interp_out/c_rc/c_out/interp_stderr
  diff 各 0，c_stderr diff 2 为 server_src
  弱 stub 文时序形。证据
  known-fork-registry-corpus478-ur1-
  evidence-20261224.jsonl.gz 入仓（11 行，
  gz 824,406 字节 md5
  ad90b42e68cc1e56842966a69dff951e，解压
  md5 7cf46f585c2221d1a5d24a373c5c1d61）；
  原始 sweep.jsonl 在 .tmp/ur1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较；仅 dest 重叠
  输入时多一次 ulen 字节快照拷贝，无锁。

## 未验/残差/待裁明列

- ulen 在 DATA_MAX 内但超实际 buffer 的
  sub-cap over-read（interp 界检捕获返
  1、ASM/emit_c 越界读）属登记类，未动；
  probe 未含此形。
- wild out/len/port 指针（interp out/len
  present 判定跳过、port 响亮 store；
  ASM/emit_c 解引用）属一般 null-OOB
  登记类，未动；probe 未含此形。
- ASM heap 累积帽（alias 快照分配超
  heap_cap 返 1，interp/emit_c 无帽）
  登记残差类（同累积帽类）；probe 未含
  此形。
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
