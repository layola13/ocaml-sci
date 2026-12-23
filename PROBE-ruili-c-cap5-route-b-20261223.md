# PROBE ruili-c cap5 路线B B5 五名同翻探针（2026-12-23）

muse relay 84756：「AB2完工收到。cap5裁定:B5五名同翻
按设计实施,probe先跑P-B1..13再翻规格,静默0为闸。
——muse」基线 c41273f369e1b20e0fb0a86f541d5082b2898715
（开工现读 HEAD/分支一致、工作树除 .tmp/ 外干净、
磁盘 113G；已读 AGENTS.md、DESIGN/PROBE-SPEC
cap5-route-b、RESULT ab2-cap5-route-b）。
BQ 映射按 DESIGN 荐走：BQ1=B5 五名同翻、
BQ2=直接翻+pin 审计、BQ3=镜像 emit_c 守卫探针、
BQ4=cap 响亮先于 addr errno、BQ5=例5 先核源、
BQ6=补 interp stderr 文锁。

双端口径：interp `sa run` 对 emit_c build-c +
cc -std=c99 -O1 -lm，rc/stdout/stderr 逐字，
errno 预置 42 形在源内。证据
known-fork-registry-capb-evidence-20261223.jsonl
43 行（翻转前全量，md5 da31782d）；翻转后同集
复跑追加。探针源在 .tmp/capb/（不提交，关键形
落新 pin cap_b_*）。

## 翻转前判定（fail-before）

- P-B1 send cap f043b8a771：interp rc0
  `n=8,8 e=42,42 b=65,72` / C rc1 send cap 文。
  与登记形逐字合。
- P-B2 sendto cap 0a2362ff5e：同形 sendto 文。合。
- P-B3 write short a33df6abe4：interp rc0
  `abcdr=4 e=42` / C rc1 write cap 文。合。
- P-B4 loud_cap_src 20b9cc63b3：interp rc0
  `sendgt=0 sendn=8 wr=4` / C rc1 send cap 文。合。
- P-B5 recv 负 len 9d8c7d5e5b：语料副本源码
  本树仍未定位（478 冻结语料 corpus.json 不在
  本树，.tmp/m9 已清，tools 无抽取器）；按 BQ5
  替代形 r20 cap recv neg 源：interp rc0 `rc=8` /
  C rc1 recv cap 文，明记替代不冒认同源。
  fork 观察形（子 recv 超界、父后 recv 恰界）：
  C 父 `after=8 b=65`+子响亮文（队列未消费）；
  interp 父 `after=8 b=0`（子已截断消费 8）。
- P-B6 不翻形：恰界五名、零长五名+坏 fd 零长、
  read/write 负 count 合法/坏 fd（-1 e=14/9）、
  null buf send/sendto/recv（-1 e=14/14/11）、
  read/write null 与五名 wild（双端 rc1
  expected buffer pointer 文逐字同）——双端
  逐字同。fread 双端响亮既有 pin 覆盖
  （r20 cap fread over），cap_in2 合法形既有
  r23 fit pin 覆盖，本探针不重复造形。
  write 超界 fd2：interp stderr `abcd` rc0 /
  C rc1 write cap 文（翻转形，capture 会传输）。
- P-B7 fd 探针集：send/sendto/recv 超界+
  pipe/坏 fd//dev/null/普通文件/已关闭 fd
  双端 -1 e=88/9 逐字同不响亮；read 超界+
  坏/只写 pipe/目录（e=21 EISDIR）/已关闭
  双端同；write 超界+只读文件/读 pipe/目录/
  已关闭/坏 fd 双端 -1 e=9 同。会传输形
  （pipe 读端 read 超界、pipe 写端 write 超界、
  普通文件 read 超界、/dev/null read/write
  超界、inet 未连接 stream send/recv 超界、
  inet dgram sendto 超界）interp 截断/errno、
  C 响亮——翻转面。inet send 超界 interp
  现形 SIGPIPE 死 rc-13（C 响亮 rc1），翻后
  响亮先于 SIGPIPE。accmode 3 形 open 本身
  -1/EINVAL（r18/r20 pin），无 fd 可探。
- P-B8 附带形：dgram send 超界 interp sn=8 /
  C 响亮；recv MSG_TRUNC/MSG_WAITALL 超界
  interp rc=8 / C 响亮；recv MSG_OOB 超界
  interp -1 / C 响亮（cap 先于 flags）。
  fork 零传输观察：C 父 peer=-1 e=11（对端
  无数据）+子响亮文；interp 父 peer=8。
- P-B9 sendto 判定序：addrlen 负/200、addr
  null+addrlen16 + len 超界：interp r=8 /
  C cap 响亮（cap 先行形）。dest wild+len
  超界：interp rc1 `sendto: bad destination
  pointer` / C rc1 cap 文——文分叉，实施须
  cap 判定先于 dest 解码。buf wild+dest wild：
  interp dest 文 / C `sendto: expected buffer
  pointer`——同序问题，buf 判定先于 dest。
  null buf+dest wild：双端 dest 文逐字同
  （null buf 不触发 cap，dest 形保持）。
- P-B10 pin 审计：翻预期名集=DESIGN 七名
  （interp write short、interp send cap、
  interp sendto cap、interp loud cap forks、
  r19 cap const over interp、r19 cap inbound
  interp、r20 cap recv neg interp）现读行号
  与 DESIGN 合；五名综合例（send/sendto/
  recv/read/write 双端同源 pin）现形双端同
  stdout，内含超界形只许 errno 形（否则现已
  分叉），翻后预期不变，suite 红名只许审计
  表内名。r19 cap unified（write 负 count/
  send null/恰界零长）不翻形双端同保持。
- P-B11 stderr 锁：现 expect_run 只锁
  rc+stdout；实施补 cap_b_* pin 双端锁
  `error[Runtime]: <名>: length past buffer
  bound` 逐字（run_module stderr 回调形现读
  test harness 后定）。
- P-B12 语料/登记表：478 全扫本段未跑——
  冻结语料副本不在本树且无抽取器（上 P-B5），
  不冒充；定向子集=cap5 五名+abort+
  本探针 43 形双端判定。登记表终点预期
  entries 35→30、tombstones 5→10。
- P-B13 回退：整段 revert 回 A 登记等价形
  （emit_c 未动）；只在副本验证，不落主线，
  本段以提交链可 revert 性登记，不实演。

静默错值：翻转前双端 rc0 且 stdout 分叉
0 例（分叉形均为 interp rc0 截断对 C rc1
响亮，或双端 rc1 文分叉 dest 形）；恰界
误拒 0、errno 形误响亮 0。闸通过，可翻。
