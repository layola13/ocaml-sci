# RESULT ruili-c sa_esc_html 小段扩面 (2026-12-18)

resweep3 登记候选：纯函数一名，F 盘点分区未收。用户
2026-12-17 16:45 令主动自取，muse 裁定到后调整。

## 基线与提交链

- 基线：`ruili-c` 头
  `034b7ded18991bd84b750ff153c5389245b5caaa`（已推送远程），
  本机 `~/workspace/ocaml-sci`，工作树干净，OCaml
  5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
  未碰 SAB/仓 AGENTS.md/emit_asm/解释器。全量基线
  668 passed; 0 failed（resweep3 报告口径，见下注）。
- checkpoint `53896fef6356102fcfefc76275e806f72ecf2e7b`
  （1 例探针入 test_sci，+210 行）
- 实现 `23740081beef74740b0d88be2e4dc0ea27aa8e7f`
  （lib/emit_c.ml +42/-4，test/test_sci.ml ERR_MSG 补定义）
- 本 RESULT 提交为新头。

## 扩面名清单（1 名）

核 interp.ml 全部 `sa_esc_*` 名：仅 `sa_esc_html` 一名，
无同类未收纯函数。进 core 面：core_externs +
core2_externs 登记、helper `sa_cx_esc_html`（A-class
helper 块）、emit arm（n >= 3，arity 不符回弱 stub）、
emitted_symbols 登记。SA_CORE_LINK，零新链接依赖。

语义逐字镜像解释器 arm：len <= 0 返 0 不写；len > 0
且 in/out 任一 null 返 0 不写；五转义
`<`→`&lt;`、`>`→`&gt;`、`&`→`&amp;`、`"`→`&quot;`、
`'`→`&#39;`，其余字节原样（含 NUL/高字节），无终止符，
返写入长度。解释器先整读输入再拷贝出，helper 经临时
缓冲中转，in == out 别名等价；malloc 失败/长度溢出守卫
返 0（解释器异常臂同返 0 类）。

## 探针与读数

1 例 `core_esc_html` 41 检查，期望先经解释器
`main.exe run` 核实 ok，再入 test_sci：五转义全形与
逐字节位置、plain 无终止符哨兵、len 0/负长不写、
null in/out 正长与零长、部分长、in == out 别名、
NUL/0x80/0xff 二进制字节。

- fail-before 全量：**666 passed; 3 failed; 0 skipped**。
  失败为新探针 `core_esc_html`（弱 stub err）加
  resweep3 两探针 `core_time_parse_iso_last_error` /
  `core_http_server_ws_write_v1`（trap UnknownRegister）：
  两例 src 用了 ERR_MSG 但未定义该 const（test_emit_c
  prelude 只定义 OK_MSG），解释器独立复跑确定性
  UnknownRegister，与 resweep3 报告 668/0 口径不符，
  登记在此。实现段给两例各补
  `@const ERR_MSG = utf8:"err\n"` 一行，未改其检查。
- pass-after 全量：**669 passed; 0 failed; 0 skipped**，
  三例均 ok，无新失败名（tls mtls/asm e2e pty 本轮过）。
- 手工 build-c 探针
  `cc -std=c99 -pedantic-errors -Wall -Wextra` 干净运行
  ok；ASan/UBSan（detect_leaks=0）ok；arity 不足声明
  （2 参）回弱 stub 哨兵 0 + 诊断；未声明程序零
  `sa_cx_esc_html`/`sa_esc_html` 符号，均实测。

## 残差

- 超大正长度小 out 缓冲 over-write、len >= 2^62 时
  解释器 Int64.to_int 截断与 C int64 分叉：core 通类
  既有登记，未探。
- 剩余 stub 仅已裁强符号/不镜像集（协议
  tls/ssh/quic/db + C/ts/keyring，muse 裁定）；
  resweep3 的 58 distinct 中 sa_esc_html 一名至此消。
- abort-vs-sentinel、仓 AGENTS.md deferred、emit_asm
  分叉、json 空 key 崩溃对齐、sleep_ms strict C99
  no-op、missing 模板例 over-read：未变，裁定待 muse。
