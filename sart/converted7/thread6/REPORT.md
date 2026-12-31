# sart 第七轮 线程6/8 test_sci 语料差分（2026-12-31）

帮助对象：我自己后端。结论：**check 正例全等、build .s 约半数
逐字节等，差异全部可归因、无未解释项**。语料 541 条去重 SA 程序：
check（r6t8 全 CLI）**455/541 PASS**，且 oracle 通过的 455 条
**455/455** stdout+stderr+rc 逐字节等；build-asm（r6t5，builtins
batch1-6）双边出 .s 的 454 条中 **223/454（49.1%）逐字节等**，
差的 231 条中 154 条是纯子序列（只缺未链接的 gap/batch7 段）、
73 条含真实发码差（数据流 pass 未接线为主，另 1 个 hex 双重编码
真 bug）；run（r6t8 interp）子集 341 条 **141 PASS**，失败 200 条
中 197 条是已知 unknown extern（85 个名）、1 条 home-slot release
未转实证、2 条超时假象复测双边 ok。未 push，sart-wt 只读未改
（git status 空，头 7cd763b），bob/sci 未碰。

## 语料怎么收（不靠正则抽）

复制 sart-wt（lib/bin/test，头 7cd763b）到 `oracle-src/`，只改
`lib/compile.ml` 加转储钩子：`SA_CORPUS_DUMP=<dir>` 时每次
`Compile.load_source/load_path` 把源写 `NNNNNN_<md5>.sa` +
`index.tsv`，未设环境变量时 no-op（oracle 二进制同树构建）。
完整跑 `test_sci.exe`：**954 passed / 3 failed / 0 skipped**
（FAIL：ssh strict-kex junk reject、asm e2e pty、tls server asm
1302 mtls openssl，环境相关，非本轮引入；首跑因 /tmp tmpfs
512M 满崩在 dtls，改 TMPDIR 指本目录后跑完，没删别人的 /tmp）。
收割 **738 条**源（2,052,467B），md5 去重 **541 条**，即
test_sci 真正喂给编译器的程序（含 expect_trap 负例、模板展开、
拼接生成的源）。未覆盖：lib 内部自构造源、直接调 Emit_asm 的
模块（其源仍经 load_source，已收）。

## 差分口径

无单体全量 sart 二进制（第六轮各线程分叉），故分两维，用的都是
第六轮已交付二进制原样拷贝（sha256 见下）：

| 维 | sart 版 | 比什么 |
|---|---|---|
| check | r6t8（全 CLI+interp，builtins batch1） | rc+stdout+stderr 逐字节（路径归一） |
| build-asm | r6t5（builtins batch1-6，整 .s delta 0） | rc+stderr+.s 字节 |
| run（辅） | r6t8 | rc+stdout+stderr，子集 341 条 |

环境口径同第五/六轮：双边 `SA_NO_INLINE=1 SA_NO_CONSTPROP=1
SA_DCE=no`，测 parse/verify/emit 等价，不测已知默认管线缺口；
另抽 120 条 stride 样本跑默认环境 build-asm 量化缺口。
脚本 `diff.py`/`classify.py`/`run_diff.py`，明细
`logs/diff.jsonl`、`logs/classify.jsonl`、`logs/run-diff.jsonl`、
`logs/summary.json`，前 20 组 .s diff 对留在 `diff/`。
确定性负控：oracle-vs-oracle、sart-vs-sart 同源 .s 逐字节同。

## 结果

### check：455/541 PASS，正例 455/455 全等

- oracle rc0 的 455 条：sart 全部 rc0 且 stdout+stderr 逐字节等。
- oracle rc1 的 86 条负例：**86/86 全差**——sart 全部 SIGILL
  （rc -4/132，panic=abort 的 unreachable）而非干净 rc1；stderr
  69 条是 trap_human 形（`error[CapabilityMismatch-1013]:
  <file>:4: ...`，oracle CLI 形为 `error[CapabilityMismatch]:
  ...` 无码无定位），17 条 stderr 空（崩前未刷）。负例构成：
  CapabilityMismatch 33、UseAfterMove 13、ForbiddenSyntax 6、
  UnsupportedType 6、其余 28 条 21 种 trap。**这是本轮最该修的
  一件：错误路径不该崩，文案形要对齐 oracle CLI。**

### build-asm：223/454 逐字节等，差 231 条全归因

- rc 等 454/541；87 条 rc 差全是负例侧 SIGILL（86 check 负例 +
  seq108 native asm 非空模板 oracle build 拒、sart 崩）。
- .s 差 231 条：delta 中位 **-312,675B**（sart 小 193 / 大 34 /
  同大小 4）。首差行 137 条落在
  `# === probe/JSON buffer family`（gap 段 97616..105327 未链接，
  典型 delta -333,744），其余 x509/bcrypt/pg/mysql/tui 等同为
  gap+batch7 未链接段。
- 子序列分类（`classify.py`）：**154 条 sart .s 是 oracle 纯行
  子序列**（只缺段、无错发，链接 gap+batch7 即闭）；4 条反之
  （sart 多 stub 行）；**73 条双向都不是子序列**，多为小 delta
  frame/push 形（`push rax` vs `push rbp`、`sub rsp,112` vs 96、
  `lea [rbp-144]` vs `[rbp-192]`）——oracle 默认开的数据流 pass
  （mem2reg/mirror/move_elide 等，第六轮 t4 已转未接进 r6t5）
  未接线所致，整链接轮次应闭。
- **真 bug 1 个**：seq257 `@const EDEC = hex:\x65\xcc\x81`，
  oracle 发 `.ascii "e\314\201"`，sart 发 `"e\303\214\302\201"`
  ——hex 非 ASCII 字节被当字符再 UTF-8 编码（双重编码）。
- 默认环境样本 120 条：双边出 .s 97 条，逐字节等仅 **18/97
  （18.6%）**，rc 等 97/120——inline/constprop/dce 默认管线
  未接进 r6t5 的量化，整链接默认口径轮次的基线。

### run：141/341 PASS，失败几乎全是已知 extern 缺口

子集 = check 通过 + 有 main 入口（341 条，3s 超时）。失败 200：
197 条 sart `unknown extern`（85 个不同名，前五
sa_std_dtls_supported 15、sa_std_tls_server_supported 15、
sa_std_tls_shaped_connect 12、sa_std_ssh_client_connect 12、
sa_std_ssh_server_listen 10），即第六轮 t8 已报的约 1300 名
extern 未转；另 9 条双边同 unknown extern 文案计 PASS。
非 extern 差 3 条复测（15s 单跑）：seq209 双边 ok（sart interp
4.44s vs oracle 2.39s，约 1.85x 慢，3s 超时假象）、seq620
双边 ok（负载抖动）、**seq618 真差**：6000×alloc 64K 经
home 槽 release，sart PANIC 107 内存上限、oracle ok——正是
t8 已报 Release_prov home-slot 未转的语料实证。

## 二进制出处（sha256）

- `bin/sa-ocaml-oracle`：oracle-src 同树构建（钩子 no-op）。
- `bin/sa-sart-r6t5`：`1b3ed68e...`（round6 thread5/bin/sa）。
- `bin/sa-sart-r6t8`：`ae27a59e...`（round6 thread8/bin/sa）。

## 给整链接轮次的清单（按挡路程度）

1. 错误路径：trap 打印对齐 oracle CLI 形 + 干净 rc1，不 SIGILL
   （86/541 check 负例全栽这）。
2. 链接 gap（97616..105327）+ batch7（125549..145492）：
   闭 154 条纯子序列 .s 差的大头。
3. 接数据流 pass（t4）+ inline/constprop/dce 默认管线：
   闭 73 条小差与默认口径 18.6%→目标全等。
4. hex: const 非 ASCII 字节双重编码（seq257，样本在 corpus/raw）。
5. interp extern 族批量（85 名在语料中实际命中）+ home-slot
   release（seq618）。

复现：`python3 diff.py && python3 classify.py && python3 run_diff.py`
（语料已在 `corpus/raw/`，重收割见 oracle-src 钩子）。
