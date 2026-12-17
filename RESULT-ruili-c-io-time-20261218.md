# RESULT ruili-c io+time_rest 整族扩面段（2026-12-18）

F 类序 6（muse relay 61117 裁定：compress→cookie→crypto_rest→
string 组→env/os→io+time_rest→js 组→task 组→mem/dl/signal；
tls/ssh/quic/db 强符号不镜像，keyring 不镜像）。

## 基线与提交链

- 基线：`ruili-c` 头 `a8ca1f0cc085c38b2b7d17a15ec608db35b61292`
  （env/os 整族，已推送远程），全量基线 613 passed; 0 failed。
- checkpoint：`1dbf1df96e83c4b3dc5e639c42d0ecb2ade0756f`
  （3 例探针入 test_sci，+912 行）
- 实现：`104c55e15c3a7b64ca39a65716f88cf45ceb64e7`
  （lib/emit_c.ml +415/−1）
- 本 RESULT 提交为头（见 git log）。
- 本机 `~/workspace/ocaml-sci`，工作树干净，OCaml
  5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
  未碰 SAB/仓 AGENTS.md/emit_asm/解释器。未自行推送，
  待主会话推送远程并回读。

## 扩面名清单（26 core）

盘点 io 15 + time_rest 10 = 25 名，另 `sa_std_last_error`
一并扩面登记（sleep/utc_now/time-buffer 三臂的 finish_std
状态读臂，crypto 段 buf_length 先例）。

- io 15：sa_io_stdin/stdout/stderr、sa_io_write、
  sa_io_write_all、sa_io_read、sa_io_read_exact、
  sa_io_read_line、sa_io_buffer_data/len/free、sa_io_close、
  sa_io_flush、sa_io_writev_all、sa_io_writev_pairs
- time_rest 10：sa_time_instant_ns、sa_time_unix_s/ms/ns、
  sa_time_sleep_ns/ms、sa_time_utc_now、
  sa_time_buffer_data/len/free
- 另 1：sa_std_last_error

句柄不自起计数器：io/time buffer 走既有 sa_fmt 表
（next_fmt 基数 1，与 fmt/string/env 同表，探针钉句柄
1/2/3 交错与跨臂读数）。SA_CORE_LINK，零新链接依赖
（libc only；POSIX read/write/clock_gettime/nanosleep
守卫 include + 自声明原型过严格 C99，四名入
libc_externs 防劫持）。少参声明回落 weak stub（手验
哨兵 −1），未声明 io/time 程序零 sa_cx_io_/sa_cx_time_/
sa_cx_std_ 符号（手验 grep 0）。

## 语义镜像（逐字对 interp.ml）

- 句柄 1/2/3 = stdin/stdout/stderr。write/write_all：
  h<1 或 h>3 返 2；h=2 写 fd 1、h=3 写 fd 2（解释器
  stdout_cb/stderr_cb 捕获面）、h=1 写 fd 1（解释器
  Unix.write stdout）；len≤0（63 位截断后）空写返 0，
  write 的 out_len 写截断后 blen（负 len 写 −1 探针钉）。
- read：h≠1 返 2 且 out_len 不动；cap≤0 返 0
  out_len=0 不触 stdin；EOF 返 0 out_len=0；单次 read
  不循环（短读原样）。read_exact：h≠1 返 2（len=0 亦
  先查 h）；len≤0 返 0；EOF/错误返 6 且已读部分不回写
  （解释器先攒 Buffer 成功才 mem_copy_in，C 直写 buf
  ——失败时 buf 内容分叉，探针不钉，登记）。
- read_line：h≠1 返 2 且 out 槽不动；maxb≤0 不读
  stdin 产空串句柄；逐字节读至 \n（含）/EOF/maxb；
  句柄走 sa_fmt 表。
- buffer 三臂同表：data miss 空指针、len miss 0；
  io_buffer_free 恒 0（同 env 臂），time_buffer_free
  命中 0、miss/二次 2 并写 last_error——两臂返码差异
  探针钉死。
- close：1..3 返 0，余 2（不真关 fd，同解释器）。
  flush 恒 0。
- writev_all：h 坏或 stride<16 返 2；h=1 静默丢弃
  返 0（解释器只 h=2/3 回调）；count≤0 返 0；iov
  项 [ptr,len] 按 stride 步进，len 63 位截断后 ≤0 跳过。
- writev_pairs：h 坏返 6（非 2）；h=1 丢弃；base_len
  ≤0 返 0；lo clamp ≥0、hi clamp ≤base_len、lo≥hi
  跳过；count≤0 返 0。
- instant_ns：CLOCK_MONOTONIC。unix_s/ms/ns：
  CLOCK_REALTIME 整数除（解释器 float 路径
  floor(gettimeofday) 与 ns 的 float 乘量化约 256ns，
  C 更精确，探针只钉区间与 s/ms/ns 一致性容差，
  登记）。
- sleep_ns：u64 全程 nanosleep 循环（解释器
  u64_seconds float + select 分块，效果同）；返 0 写
  last_error=0。sleep_ms：unsigned >18446744073709
  返 1 写 last_error=1（负值即巨大 u64 同形），余
  睡 ms 后返 0。
- utc_now：null 返 1 写 last_error=1；布局 ms i64@0、
  ns i64@8（div_floor ns/1e6=ms）、year u16@16、
  month u8@18、day@19、hour@20、minute@21、second@22、
  milli u16@24（@23 解释器不写，C 清零——探针不钉
  @23，登记）；civil 换算 Hinnant 逐字镜像。
- sa_std_last_error：读 finish_std 状态，初值 0。
  本段三臂写状态；既有 core 名（time_parse_iso 等）
  的 finish_std 写面 C 侧未回填，last_error 在那些
  路径读旧值，与解释器分叉，登记待后续段补。

## 探针与读数

3 例差分探针共 133 检查（core_io_write 55 /
core_io_read 23 / core_time_rest 55），期望值先经
解释器 `sa run` 三例 ok 核实（io_write stdout
`ABCDGHKLMNOP234789012ok\n`、stderr `EFIJKLMN234789`
双端逐字一致）再编码。套件内 read 探针只用不触
stdin 的形（cap=0/maxb≤0/坏句柄）；真读手工差分
管道喂入 20 检查（read/read_exact/read_line/maxb
截断/EOF 形）解释器与生成 C 双端 ok。

- fail-before 全量：613 passed; 3 failed; 0 skipped，
  FAIL 正是 3 新探针（io_write/time_rest code=139
  weak stub 哨兵、io_read code=1），无其他失败名。
- pass-after 全量：616 passed; 0 failed; 0 skipped
  （613+3），无新失败名。
- 手工 build-c 三例 `-std=c99 -pedantic-errors -Wall
  -Wextra` 零 helper 警告（仅探针 chk helper unused）；
  ASan/UBSan（detect_leaks=0）三例 + stdin 差分例
  干净。期间抓修两处：helper div_floor 与 core2
  sa_cx_div_floor 撞名（改 sa_cx_time_div_floor）、
  read_line 分发 ptr 参数误写 int 形。

## 残差

- read_exact 失败时 buf 已写部分内容与解释器分叉
  （见上）；read cap<0/read_exact len<0 解释器
  Bytes/Buffer.create 未捕获崩溃，C 按空返 0
  （安全侧分歧，探针不钉）。
- write len>0 空指针解释器 bytes_of_ptr 抛
  Runtime_error，C 跳过写返 0（安全侧登记）；
  writev iov/pairs 空指针同类。
- unix_ns float 量化 vs C 精确 ns（更精确侧）；
  utc_now @23 字节 C 清零、解释器不写。
- sa_std_last_error 既有 core 名 finish_std 写面未
  回填（见上）。
- Windows _read/_write 形未验；无 POSIX 平台
  read/write 退化 −1、时钟退化 time() 秒级。
- 超大正长度/小缓冲过读、窄声明参数截断 ABI、
  partial override、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉、json 空 key 崩溃对齐
  等前段残差未变。
- 剩余 stub 约 849 名，F 类序下一段 js 组
  （js/deno/ee/misc 16）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
