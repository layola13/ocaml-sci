# RESULT ruili-c A+B/A+D 实现段 2026-12-19

## 基线与范围

- 基线：`ruili-c` 头 `9667cf650137b891cd098e421702b3ad5f6edf64`
  （已推送远程，全量 761/0），本机 `~/workspace/ocaml-sci`，
  OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
  未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工
  走）/emit_asm/解释器。
- 裁定：muse 64822 partial override 按 A+B、narrow return 按
  A+D、builtin 按 A。先读
  `RESULT-ruili-c-partial-override-eval-20261218.md` 全文。

## 实现

生成 C 头部（link/build 注释之后、include 之前）无条件注释：

- 整家：core 定义 weak，runtime 强符号逐符号覆盖；须整家
  提供，partial 覆盖静默分裂语义（丢数据/错内容/无诊断，
  评估实测三档）。
- whole-archive：弱定义满足引用，archive runtime 须
  `--whole-archive`（或直接对象）否则成员不拉入、什么都不
  覆盖。
- 槽 ABI：core 强符号须匹配签名块，整数参数/返回为
  `uint64_t` 槽（SA 声明窄型 i8/i32 等亦然），ptr/float 保
  C 形；自然窄 C 定义高 32 位未定。
- builtin A：builtin extern static、不可覆盖，注释写明。

已声明 core 签名注释块：仅当声明了 core/math-direct extern
时发射，逐名一行槽 ABI 签名
（`core_ret_type`/`core_params` 与包装定义同源，fallible 为
`struct sa_fallible`，variadic 带 `...`），runtime 作者可
直接抄。纯计算程序无签名块（探针钉）。

`slot_type`/`core_ret_type`/`core_params` 定义上移到头部
发射之前（原在 extern 链接段），签名块与包装共用同一定义，
无第二份拼写；原处留指针注释。语义零改动，纯注释发射。

## 探针与全量

- emit-text 检查 `emit_c runtime override header note`：
  pure 含 whole family/--whole-archive/slot ABI/cannot be
  overridden 且无签名块；core 含签名块与
  `uint64_t sa_sha256(void * sa_p0, uint64_t sa_p1, void * sa_p2);`；
  窄声明 `sa_fmt_buffer_len -> i8`/`sa_fmt_buffer_free -> i32`
  签名仍 `uint64_t ...(uint64_t sa_p0);`。
- fail-before 全量：**760 passed; 2 failed; 0 skipped**，
  恰新检查 + `tls server asm 1302 mtls openssl` 预存 flaky。
  首轮探针源转义误写（`\\` 字面反斜杠）致 Trap 中止，修正
  后 amend checkpoint 重跑，以上为修正后读数，如实登记。
- 手工 pass-after：narrow 形 build-c 头注释如上，
  `cc -std=c99 -pedantic-errors -Wall -Wextra -O2` 零警告
  rc 0，ASan/UBSan（detect_leaks=0）rc 0。
- pass-after 首两轮 **761 passed; 1 failed**，恰新检查
  （注释措辞与探针钉字面不一致：签名块标记词出现在无条件
  注释、Slot 大写、cannot be 跨行；逐项改注释措辞，两小
  提交）。第三轮 **761 passed; 1 failed; 0 skipped**，唯一
  `tls server asm 1302 mtls openssl` 预存 flaky，无新失败
  名（总数 762 = 基线 761 + 新检查 1）。

## 残差

- partial override 错内容档仍在（A+B 只降误用率，评估登记）；
  handle 标记/注册握手仅当 partial 裁为支持面（C/D 未做）。
- narrow return 调用点掩码/改包装 ABI 不做（保 narrow 对齐，
  评估 B/C）；ABI 版本符号 E 随 runtime 约定面一并裁。
- builtin 保 static（A），接管需求无路，评估登记。
- recv sentinel 待裁不变（63269）；未知指针洞 B 暂缓、
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub 209 名
  全已裁集。
