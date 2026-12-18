# RESULT ruili-c core static 覆盖面盘点探针段 2026-12-17

## 基线与提交链

- 基线：`ruili-c` 头 `64897511dde36eb77499de044ba02d1ab112db14`，本机
  `~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0 /
  dune 3.25.0，TMPDIR 指 `~/workspace/tmp-ocaml`。
- 全量基线 513 passed; 0 failed（tls mtls 预存 flaky）。
- checkpoint `60eb813`（5 探针 fail-before）→ 实现 `1e90d22`
  （lib/emit_c.ml +27/-4）→ 本 RESULT 提交。

## 覆盖面清单（盘点结论）

链接形态四类，改前 → 改后：

| 类 | 名单 | 改前 | 改后 |
|---|---|---|---|
| builtin 6 | sa_print_bytes, sys_print, sys_exit, sa_sys_exit, sys_argc, sys_argv | static | static（不变） |
| core 18 | sa_std_println, sa_modstate_get_u64, sa_modstate_set_u64, sa_fmt_i64, sa_fmt_u64, sa_fmt_f64, sa_fmt_f64_shortest, sa_fmt_bool, sa_fmt_bytes, sa_fmt_buffer_data, sa_fmt_buffer_len, sa_fmt_buffer_free, sa_fmt_i64_into, sa_fmt_u64_into, sa_fmt_f64_into, sa_fmt_f64_shortest_into, sa_fmt_bool_into, sa_fmt_bytes_into | static | SA_CORE_LINK：GNU/Clang weak，非 GNU static |
| 其余 extern | 解释器 1271 名 + 未知 | SA_WEAK stub（哨兵） | 不变 |
| libc 21 | malloc/realloc/free/memcpy/memmove/memset/memcmp/strlen/printf/exit/_exit/_Exit/abort/calloc/putchar/fprintf/fwrite/fflush/snprintf/atoi/strtod | 不发声明/stub，直连 libc | 不变 |

- core arity 不符仍回落 SA_WEAK stub（stub_core_arity_fallback 钉住）。
- core 内部 helper（sa_fmt_bufs/lens/n、sa_fmt_new/valid/data/len/
  free/into、sa_fmt_f64_text/handle/into_cap、sa_fmt_shortest、
  sa_mod_keys/vals/n、sa_modstate_get/set）仍 static SA_UNUSED：
  runtime 覆盖 core 后 helper 不被引用，SA_UNUSED 压警告。
- builtin 保持 static 的理由：语义是定义性的（print/exit/argc/argv
  接 main 的 sa_argc_g/sa_argv_g 全局），非 runtime 策略；覆盖
  sys_argc/sys_argv 会与 main 写入的全局脱钩。探针
  builtin_no_override 钉住不覆盖。

## 探针 fail-before

新增 5 探针（4 run_case + 1 文本 check），假 runtime 提供同名强符号：

- core_override_modstate：runtime sa_modstate_get_u64 返 99，
  程序 set 42 后 get 期望 99。FAIL code=1（static 内联返 42）。
- core_override_println：runtime sa_std_println（fallible struct
  同布局）打 "RT\n"。FAIL out=[hi（static 内联胜出）。
- core_override_fmt_family：runtime 提供 sa_fmt_i64 返 handle 7 +
  buffer_data "zz" + len 2 + free 0 全家。FAIL out=[42]。
- builtin_no_override：runtime 强 sa_print_bytes/sys_argc，
  期望仍走 builtin。ok（改前改后都过，守卫探针）。
- emit_c core weak linkage 文本 check：FAIL（无 SA_CORE_LINK）。

fail-before 全量 513 passed; 5 failed（3 override + 1 文本 +
tls mtls 同名 flaky），无其他新失败名。

## 改 weak 可行性评估与形态

- 独立链接不破坏：weak 定义满足引用，standalone 仍是内联解释器
  语义。extern_core / core_println_modstate / fmt 全家探针改后
  全过即证。
- 与 SA_WEAK 守卫交互：不能直接复用 SA_WEAK——非 GNU 时 SA_WEAK
  为空，core 会变强定义，与 runtime 强符号及第二个生成 TU 都
  duplicate-symbol，比 static 更差。故新宏 SA_CORE_LINK：GNU/
  Clang `__attribute__((weak))`，else `static`，非 GNU 行为与
  改前逐字一致。
- pedantic：weak 属性在保留命名空间，gnu_pedantic_core_c99
  （-std=c99 -pedantic-errors）改后仍过。
- 多生成 TU：改前各 TU static core 各一份（modstate/fmt 状态
  按 TU 分裂但能链接）；改后 weak 定义链接期选一份，胜出 core
  用其所在 TU 的 static helper，状态自洽。未探针（run_case
  单 TU），推理登记。
- archive 注意：weak 定义已满足引用，archive runtime 成员只被
  其他未定义符号拉入时才覆盖（与 weak stub 同）。直接链接
  runtime object / --whole-archive 才保证覆盖。登记。
- 部分覆盖危害：runtime 只覆盖 core 家族一部分时，fmt handle /
  modstate 由定义 buffer/state 三件套的一侧解释，handle 语义
  分裂（如只覆盖 sa_fmt_i64 返自家 handle，static buffer_data
  按内联表解释得无效）。runtime 必须整家提供。已写进 emit_c
  注释，登记残差，未探针钉死（不把危害钉成契约）。

## pass-after

- 新探针 5/5 ok（core_override_modstate / core_override_println /
  core_override_fmt_family / builtin_no_override / core weak
  linkage），-O1 下 weak 未被内联绕过，覆盖可观察。
- 全量 517 passed; 1 failed; 0 skipped（513+5-1），唯一 FAIL
  `tls server asm 1302 mtls openssl` 预存 flaky，无新失败名。

## 残差

- 部分覆盖 handle/modstate 语义分裂（上条），runtime 整家提供
  为前提，无链接期强制。
- archive runtime 不自动拉入覆盖（上条）。
- builtin 6 不可覆盖是刻意约定；若将来 runtime 要接管
  print/exit/argc，需 muse 裁定改约定。
- 非 GNU 平台 core 仍 static 不可覆盖（SA_CORE_LINK=static），
  与改前一致，登记。
- weak stub 哨兵非 sa_std 语义、生成 C GNU 风味、仓 AGENTS.md
  仍记 C 后端 deferred 待 muse 裁定，均未碰。

## 代推请求

请 muse 代推分支 `ruili-c`（头见本 RESULT 提交）并 ls-remote
回读。fine token ref API 不能上传对象，未自行推送。bundle
`~/workspace/ocaml-sci-ruili-c.bundle` 已更新。
