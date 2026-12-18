# RESULT ruili-c fd/parse_float 镜像 (2026-12-18)

基线：`ruili-c` 头 `565057bd940ed5fb58fdd58f2c165b3fa1b78b6c`
（已推送远程，全量 739 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。已读仓
AGENTS.md（C deferred 与派工冲突，按派工走，未改）。

## 登记面

abort-vs-sentinel 评估段计数更正：interp dispatch 1375 名，
剩余 weak stub 213 = 已裁强符号/不镜像 209 + 未入族 4 名
`fd_open/fd_read/fd_close`、`sa_parse_float`，疑扩面盘点
漏名。本段镜像此 4 名，剩余 stub 回到已裁 209 名
（tls 42/ssh 23/quic 13/http3 10/dtls 7/http2 4/ws 11/
db 61/ts 34/keyring 4），hybrid 选项 C 的前置条件
（先镜像或明示例外）就此满足镜像侧。

## 解释器语义（逐臂实测）

- `fd_open`/`fd_read` 恒返 3、`fd_close` 恒返 0
  （interp.ml 三臂无 `need` 调用）：参数全忽略，零参声明、
  多参声明、null 指针、负 fd 同形。emit_asm 同为常量
  3/3/0，本段只动 emit_c。
- `sa_parse_float(ptr, len)`：`len = Int64.to_int`（63 位
  截断、bit62 符号），`bytes_of_ptr`（len<=0 空串不查
  指针；null/非指针、超 1 GiB cap 抛错），
  `float_of_string (String.trim s)`，一切失败 0.0。
  文法实测（OCaml stdlib 探针 + 解释器差分）：
  trim 集为 space/tab/LF/CR/FF（VT 不 trim，strtod 自身
  跳前导 VT、拒尾随 VT）；下划线全位置剥除
  （`_1`/`1_`/`i_nf`/`0_x10` 皆合法）；其后 strtod
  全消费（hex float 含无 p 形 `0x10`/`0x1.8`、
  inf/infinity/nan(payload) 大小写不敏感、溢出 inf、
  下溢 0/denormal、-0.0 符号保留）。

## 实现（lib/emit_c.ml +71/-3）

- 4 名入 `core_externs`（尾注登记来源）；`sa_parse_float`
  入 `core2_externs`（helper 块门控）+ 保留名
  `sa_cx_parse_float`。
- fd 三臂 `when n >= 0` 常量 3/3/0，prelude `(void)sa_pi;`
  消 unused-parameter 警告，任意声明 arity 镜像。
- `sa_cx_parse_float(void *in, uint64_t len_slot)`：
  63 位 to_int 精确镜像（len 槽 2^63+3 解析 3 字节、
  2^62 为负返 0.0，探针钉住；其余臂 63 位回绕登记
  未动，本臂新写故精确）；len<=0/超 cap/null 返 0.0；
  `sa_cx_stage` staging（越界零填充、const shadow 合并，
  over-bound len 的 NUL 填充使 parse 失败返 0.0 与解释器
  一致）；trim 集同上；剥下划线入 malloc 缓冲；
  `strtod` 全消费校验（内嵌 NUL 停短拒收），失败 0.0。
  strtod 已在 `libc_externs` 反劫持名单，无新链接依赖。
  小数点为 C locale，生成 C 不调 setlocale，登记。

## 探针与读数

- `core_fd_parse_float` 38 检查（fd 六形；parse 基本/
  trim/下划线/hex/inf/nan/溢出下溢/-0.0/denormal/
  子长/负 len/null/越界 len/2^40/63 位回绕两形/
  FF trim/VT 前后/内嵌 NUL）。期望先手工核解释器
  ok exit 0；手工 fail-before C err exit 1（四名弱 stub
  诊断）；fail-before 全量 **739 passed; 1 failed;
  0 skipped**，恰新探针，无 flaky。
- 手工 pass-after：build-c `cc -std=c99 -pedantic-errors
  -Wall -Wextra` 干净 ok；ASan/UBSan（detect_leaks=0）ok。
- 额外差分：91 字符串形位级输出（store f64/load i64/
  hex 打印）解释器与 C 逐行一致，含文法探针全集与
  0.1/pi/denormal 边界；fd 零参/三参声明双端 ok。
- arity 形：`sa_parse_float` 一参声明解释器 missing
  argument exit 1，C 弱 stub 哨兵 0.0 ok——既有 arity
  回落分叉类，登记不变。
- pass-after 全量 **740 passed; 0 failed; 0 skipped**，
  无失败名（总例 740 = 基线 739 + 新探针；首跑被
  runtime 重启打断无尾行，登记后重跑取数）。

## 提交链与残差

- checkpoint `f162774`（探针入 test_sci，+327 行）→
  实现 `a9002de`（lib/emit_c.ml +71/-3）→ 本 RESULT。
- 残差：abort-vs-sentinel 待 muse 裁（建议 C hybrid，
  前置镜像已毕）；recv/read cap sentinel 待裁不变
  （63269）；未知指针洞（整数伪指针 parse_float 裸读，
  同 funnel 通类）；parse_float fallible 声明形走既有
  float core 约定（value 截 uint64），未单独探；
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub
  209 名全已裁强符号/不镜像集。

代推请求：请主会话自 `565057b` 增量推送本头并回读
（本段未自行推送）。
