# RESULT ruili-c E 类 regex 整族扩面 (2026-12-17)

基线：`ruili-c` 头 `bf9e4941b190f0b0d197bf6a7b3ab322673c74b7`
（已推送远程），本机 `~/workspace/ocaml-sci`，工作树干净，
未连 25027，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。
全量基线 584 passed; 0 failed（tls mtls 预存 flaky，判失败
看名字）。muse relay 60634 裁定：E 类按 multipart→regex→
json→toml→yaml 扩面，ts 不镜像；本段 regex 整族（第二段，
multipart 已完工 bf9e494）。盘点见
RESULT-ruili-c-stub-e-20261217.md，sa_fs_alloc 形态见
RESULT-ruili-c-core-d-20261217.md。

提交链：checkpoint `62529f6`（3 例探针入 test_sci，替换
stub_e_regex，fail-before 582 passed; 4 failed：3 例 regex
探针 code=139 weak stub 空解引用 + asm e2e pty 预存 flaky
1 例）→ 实现 `bde2823`（lib/emit_c.ml +1614/-7）→
本 RESULT。pass-after 全量 586 passed; 0 failed
（584 -1 stub_e_regex +3 core_regex_*）。

## 扩面名清单（22 core）

- 编译/匹配/组读数 8：sa_regex_compile / match /
  group_ptr / group_len / group_start / group_count /
  free / match_free。
- match_all/list 4：match_all / match_list_count /
  match_list_at / match_list_free。
- replace/buffer 5：replace / replace_all / buffer_data /
  buffer_len / buffer_free。
- split 5：split / split_count / split_ptr / split_len /
  split_free。

形态：新建 regexes/matches/lists/splits/buffers 五表
（append-only，free 只置 dead、字节保留——解释器
intern_text 指针 group_ptr/split_ptr/buffer_data 在 free
后存活，保留拷贝使该观测行为一致；跨句柄同文本指针
identity 仍分叉，同 fmt/D 残差类）。句柄走共享
sa_fs_alloc（sa_fs_next 初值 1000000，单调不复用，与
D 类探针族同一计数器，交错分配跳号与解释器一致；
multipart/toml/yaml 的 sa_nh_alloc 100000 是另一计数器，
不混）。本段把 fs 计数器从 D 类 helper 块抽出独立发出
（probe_present || regex_present），D 类行为不变
（core_d 探针全量内 ok）。helper 块 sa_cx_rx_*/sa_fs_*
仅声明时发出，SA_CORE_LINK，arity 不符回落 weak stub；
零新链接依赖，不直连 regcomp。

## 语义镜像要点（逐项对 interp.ml）

- 引擎：解释器自研 BRE/ERE 递归下降 parser → AST →
  指令 VM（save/split/jmp/backref/词边界），逐字镜像
  含怪癖：flags bit0=ERE bit1=icase bit2=newline（其余位
  忽略，flags=-1 全开、flags=9 仅 ERE+未知位探针钉住）；
  BRE `\(...\)`/`\|`/`\+`/`\?`/`\{m,n\}`，ERE 裸形；
  另一模式的分隔符是字面量（BRE `a|b`、ERE `a\|b`）；
  `^`/`$` BRE 位置敏感（非首/非尾字面量）、ERE 恒锚；
  量词可叠（`a+?` 贪心、`a**` 空循环撞步数上限
  no-match）；interval lo 必填、>255 或 hi<lo 编译失败、
  前导零合法、超长数字串按 OCaml 63 位 int 回绕镜像；
  `{` 作原子字面量；ERE 裸 `*+?`/游离 `)` 编译失败、
  BRE 字面量；backref `\1`-`\9` 双模式、前向引用编译
  失败、`\0` 字面 0；`\b\B\<\>` 词边界（\w 含下划线）；
  `\w\W\s\S` 位图（\s 含 \v\f）；其余转义字面量
  （`\n`=n、`\d`=d）；dot 仅 newline flag 下排 `\n`。
- 字符类：`[]a]` 首 `]` 字面、`[^]a]`、`[]` 失败；
  范围/首尾 `-` 字面/`[z-a]` 失败；类内反斜杠字面
  （`[\d]`={\,d}、`[a\-z]`=a+`\`..`z`）；collating
  `[.x.]`/`[=x=]` 只置 x 并吞后两字符；否定类 +
  newline 剔除 `\n`；icase 类匹配试 c/upper/lower。
  POSIX 类解释器 bug 逐字镜像：parse_class_item 在
  bump 吞 `[` 后 pos+=2 越过 `:` 再多一位，类名首字母
  被吃——`[[:digit:]]` 名 `igit` 编译失败返 0、
  `[[:ddigit:]]` 才是 digit、`[[:^alpha:]]` 名 `alpha`
  编译成 alpha 类、`[[:xdigit:]]` 名 `digit` 成 digit
  类；探针四形全钉，C 同算术复刻，不"修好"。
- 编译/匹配失败码：compile 失败返 0 不耗句柄；pattern
  截断于首个 NUL，plen<=0 空 pattern（null 合法），
  plen>0 且 null 返 0；match 坏句柄先于 text 检查返 0，
  text 含 NUL 返 0，tlen<=0 空 text，no-match 返 0
  不耗句柄；match_all/replace/replace_all/split 成功
  恒分配句柄（0 匹配/无替换照分配）；replace 的 repl
  可含 NUL 逐字节展开；读数坏句柄/越界 idx（含负）/
  未匹配组返 0 或 null，空组 group_ptr 非 null；
  list_at 每次新分配 match 句柄；五表跨表句柄互 miss；
  free 命中 0、miss/双 free/0/负/跨表返 2。
- 执行：左most 搜索、split 左支优先贪心、caps
  save/restore、backref 未匹配/未闭合组失败、空组
  backref 匹配空、icase 比较；BOL 在 range_start 恒真
  （collect/split 续搜中段亦然）或 newline 下 `\n` 后，
  EOL 对称；词边界看全文（range_start 前字符计入）；
  每 start 步数上限 2000000。C 执行器是递归 run 的
  迭代形（显式回溯栈：split 压二支、save 压 caps
  还原标记，失败时弹栈还原顺序与递归一致），空循环
  模式在步数上限终止 no-match，不爆 C 栈；parser/
  compiler 递归带深度守卫（4000/20000）返编译失败，
  对应解释器 Stack_overflow 被 dispatch 捕获返 0。
- collect/replace/split：空匹配推进 me+1、末尾空匹配
  计入；replace 展开 `$$`/`$&`/`` $` ``/`$'`/`$1`-`$9`
  两位优先（10*d1+d2 在组数内）否则一位、越界 `$`
  字面后重处理数字、未匹配组展开空；replace_all
  `a*` on `baa` repl `-` → `-b--` 探针钉。split
  limit 0 不限、limit 计入组 piece、达 limit 立停余文
  丢弃（负 limit 1 piece）；空 text 模式匹配空→0
  piece 否则 1 piece；me==p 的分隔匹配跳过；组 piece
  随分隔 piece 后、未匹配组 None（len 0 ptr null）；
  `(a)|(b)` on `xaxbx` 7 piece 含 None 槽探针钉。

## 探针（差分对拍解释器，先解释器验定期望再编码）

- core_regex_match 299 检查：compile/match/组读数/
  flags/icase/newline/BRE-ERE/类/POSIX bug 四形/
  interval/backref/词边界/锚/空 pattern/空 text/NUL
  截断与拒绝/null 与负 len/坏句柄/跨表（quic fs_next
  交错、multipart next_handle 分离）/free 码。
- core_regex_list_replace 123 检查：match_all/list
  读数与 list_at 新句柄、replace 首个/全部与展开全形、
  buffer 三臂、no-match 拷贝、空匹配推进。
- core_regex_split_edge 249 检查：split limit/piece/
  组 piece/None 槽/空 text、BRE-ERE 边缘形、类边缘、
  量词叠、a** 步数上限、高字节范围、编译失败形。
- fail-before：582 passed; 4 failed（3 例 regex
  code=139 + asm e2e pty flaky 1）；pass-after：
  586 passed; 0 failed，三例 ok。
- 手工：build-c 三例 gcc -std=c99 -pedantic-errors
  -Wall -Wextra 零 helper 警告（仅探针自身 unused）；
  ASan/UBSan 三例 ok 零报告（迭代 VM 后 a** 不再
  ASan 栈溢出）；arity 不符（compile 1 参）回落 weak
  stub；未声明 regex 程序零 sa_cx_rx_ 符号。

## 残差

- 指针 identity：group_ptr/split_ptr/buffer_data 保留
  拷贝，free 后存活一致；同文本跨句柄指针 identity
  分叉，读过组长字节为拷贝 NUL 终止（解释器越界
  trap 返 0），同 fmt/D 残差类。
- 深度窗口：parser 4000/compiler 20000 守卫返编译
  失败，解释器在更深处才 Stack_overflow 返 0，窗口内
  分叉登记；执行器迭代形无深度分叉（解释器深匹配
  Stack_overflow 返 0 处 C 可成功，属同类窗口，
  步数上限仍同）。
- 超大长度：len>2^62 返 0（AES 先例）；较小超大
  len 过读同既有残差类；pattern NUL 扫描在 NUL 处
  停（解释器先全长 bounds 检查），更安全侧分叉。
- 句柄/idx 截断：(int64)h<0 miss + 精确比较，>63 位
  截断分叉同既有 core 族。
- 部分覆盖分叉、archive 不自动拉取、weak stub
  abort-vs-sentinel、仓 AGENTS.md deferred 注释、
  emit_asm 分叉：既有登记不变。
- E 类后续序：json（55+ 名，顺带解 D packed_settings
  parser 复用）→ toml（29）→ yaml（31）；ts 不镜像。
