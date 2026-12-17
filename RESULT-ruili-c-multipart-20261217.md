# RESULT ruili-c E 类 multipart 整族扩面 (2026-12-17)

基线：`ruili-c` 头 `2647fda012b46b01f4f0bdd55bcd839972d3fdfe`
（已推送远程），本机 `~/workspace/ocaml-sci`，工作树干净，
未连 25027，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。
全量基线 582 passed; 0 failed（tls mtls 预存 flaky）。
muse relay 60634 裁定：D 后按 multipart→regex→json→toml→
yaml 扩面，ts 不镜像；本段 multipart 整族。盘点见
RESULT-ruili-c-stub-e-20261217.md。

提交链：checkpoint `9794358`（3 例探针入 test_sci，替换
stub_e_multipart）→ 实现 `dfb3d59`（lib/emit_c.ml
+765/-2）→ 本 RESULT。

## 扩面名清单（18 core）

- 解析/读数 8：sa_std_multipart_parse / free / count /
  part_name / part_filename / part_content_type /
  part_header / part_body。
- builder 7：builder_new / builder_free / builder_add_field /
  builder_add_file / builder_boundary /
  builder_content_type / builder_finish。
- buffer 三臂 3：buffer_data / buffer_len / buffer_free。

形态：新建 parsed/builders/buffers 三表（append-only，
free 只置 dead、字节保留——解释器 intern_text 指针
part_body/buffer_data 在 free 后存活，保留拷贝使该观测
行为一致；跨句柄同文本指针 identity 仍分叉，同
fmt/D 残差类）与共享计数器 helper sa_nh_alloc
（sa_nh_next 初值 100000，单调不复用），toml/yaml 后续
复用同一 helper 保持跨表唯一与交错跳号；与 D 类
sa_fs_alloc（1000000）是两个计数器，不混。helper 块
sa_cx_mp_*/sa_nh_* 仅声明时发出，SA_CORE_LINK，arity
不符回落 weak stub；零新链接依赖（builder boundary 的
pid 经守卫 include <unistd.h>/<process.h> 取 getpid，
无则 0）。

## 语义镜像要点（逐项对 interp.ml）

- boundary 提取：首个 `boundary=` 胜（引号式到下一引号、
  裸 token 到 `;`/空白），无则裸 boundary 文本（禁 `/`、
  `;`，两端 trim 空格/tab/CR/LF）；长度 1–200 外 r=1。
  坏 boundary/坏体 r=1 且 out 槽先清零、不耗句柄。
- 体解析：首个 `--boundary` 前 preamble 忽略，`--` 收尾
  （零 part 合法）、否则须 CRLF；headers 到首个
  CRLFCRLF，content 到下一 delim 并剥一层紧邻 CRLF；
  每 part 必有 content-disposition 且 name 参数可解析
  （参数子串搜索的前置字符/`=`/引号规则逐字镜像，
  空 name 合法）；filename/content-type 可缺，缺时读数
  r=100 且 out_len 清零、out 不写，空值在场则 r=0 len 0。
- cap 拷贝（mp_write_out）：out_len 先写，cap<len 返 9
  且 out 不动，cap==len 精确拷贝无 NUL，out null 且
  cap 足返 0，cap 负返 9（len 0 亦然）。part 越界/
  负 idx/坏 doc 读数 r=3 且 out_len 不动；part_header
  缺 header r=3 out_len 不动（header 名大小写不敏感、
  首现胜、值 trim、参数名不 trim）；part_body 命中写
  指针+len，空 body 指针非 null。
- builder：boundary `----sa-std-multipart-<pid>-<n>`
  （n 自 0 递增，非确定性只钉格式/回环）；add_field/
  add_file 格式逐字，name/filename 引号转义（`"`/`\`
  加前缀、CR/LF 丢弃——解析端不认转义，回环 name 截到
  转义引号处，探针钉死），value/ct/data 原样（含 NUL）；
  finish 后 add/finish r=1（finish out 先清零），
  boundary/content_type 仍可读；buffer 独立于 builder。
- 句柄：首句柄 100000，parse/builder/finish 交错递增，
  失败不耗号；跨表误用（parsed↔builder↔buffer）与
  跨计数器误用（quic fs 句柄）全未命中（r=2/3、count
  0、len 0、data null）；double-free/未知/0/负句柄
  free 全 r=2；len<=0 输入按空串（null 指针合法）。
- 输入先快照再清 out 槽/追加，out 与 body/ct 别名时
  与解释器字符串读数一致。

## 探针与读数

新增 3 例 emit_c 探针替换 stub_e_multipart，期望值先经
解释器 sa run 逐项核实：core_multipart_parse 115 检查
（四 part 读数、absent 100、cap 全口径、idx 越界、
跨表/跨计数器、交错句柄 100000/100001/100002 与 quic
1000000 分离、double-free）、core_multipart_builder 98
检查（boundary 格式+后缀计数、转义回环、finish/buffer、
空 builder、null/负长）、core_multipart_edge 130 检查
（boundary 提取各形、200/201、坏体各形、disposition
参数怪形、len<=0/null），合计 343 检查。

- fail-before 全量 **581 passed; 3 failed; 0 skipped**，
  FAIL 正是 3 新探针（weak stub 哨兵 null 解引用
  code=139；基线 582 - 1 stub_e_multipart + 3 = 584 例，
  tls mtls 本轮通过）。
- pass-after 全量首跑 **583 passed; 1 failed**，唯一
  FAIL 名 `tls server asm 1302 mtls openssl`（预存 tls
  mtls flaky），复跑 **584 passed; 0 failed; 0 skipped**
  全绿，3 新探针 ok，无新失败名。
- 手工 build-c 三例 `-std=c99 -pedantic-errors -Wall
  -Wextra` 全过（仅 edge 探针源未用 sa_chkb 警告），
  三例 ASan/UBSan 无报告（detect_leaks=0）；18 名全
  SA_CORE_LINK，未声明 multipart 的程序无 helper 块，
  arity 不符回落 weak stub（手工核实）。

## 残差

- next_handle 跳号：stub 的同计数器生产者（toml/yaml
  未扩面、cookie/jar 等 F 面）不分配句柄，与之交错
  调用时 C 句柄序列与解释器跳号不一致，登记可观测
  残差；toml/yaml 扩面复用 sa_nh_alloc 后该面收窄。
- intern 指针 identity：同文本跨句柄指针不同（每
  part/buffer 独立拷贝）；free 后字节保留使指针存活
  与解释器一致，但表项与字节常驻不回收（append-only
  同既有 core 表）。
- 超大正长度配小 buffer 读越界、句柄/idx 超 63-bit
  的 Int64.to_int 截断口径与既有 core 同类登记未探；
  out/out_len 为 null 时解释器 Runtime_error、C 段
  错误，同既有 core 类。
- builder boundary pid 在无 unistd/process.h 的平台
  退化为 0（格式仍同形）；partial override 分裂面同
  core-link 段登记。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉等前段残差未变；ts 不镜像
  按 60634 裁定。

代推请求：请主会话推送分支 `ruili-c` 本头并
ls-remote 回读（本段未自行推送）。
