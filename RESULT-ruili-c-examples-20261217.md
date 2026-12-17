# RESULT ruili-c examples/corpus build-c 差分扩面 (2026-12-17)

基线：`ruili-c` 头 `fab321c272da50a44f02abf37894b323df78880a`，本机
`~/workspace/ocaml-sci`，未连 25027，OCaml 5.3.0/dune 3.25.0，
TMPDIR 指 workspace。全量基线 517 passed; 1 failed（tls mtls 预存 flaky）。

## 盘点

`examples/` 实际只有 3 个程序（hello/fib/vtable，std/ 与 traps/ 为空
.gitkeep），此前差分已覆盖。扩面主体取 `test/test_sci.ml` 内嵌程序语料：
抽取含 `@main`/`@ffi_wrapper main` 的字符串字面量，合并 `^` 拼接链
（含 String.make 段），跳过与变量拼接的链片段（emit_c 探针自身的
prelude/ok_tail 组合，已由探针覆盖），按源码去重。共 **184 例**
（examples 3 + 内嵌 181）。逐例 `sa run`（解释器，stdin 关闭，5s 超时）
对 `sa build-c` + `cc -std=c99 -O1 -lm` + 运行，exit/stdout 逐字比对。
sweep 脚本与 JSONL 在 `~/workspace/ocaml-sci-tmp/sweep.py` /
`sweep/sweep.jsonl`（staging，不入仓）。

## 修前分类（184 例）

| 类 | 数 | 说明 |
|---|---|---|
| match | 34 | exit/stdout 一致（含 examples 3） |
| match_stub | 20 | 一致且调过 weak stub（哨兵路径恰与解释器同结果，多为错误码检查） |
| stub_surface | 64 | weak stub 响亮诊断 + 哨兵，表面登记（见下） |
| emit_reject | 55 | 50 例 verify trap 与解释器同拒；5 例 emit_c 响亮拒（native asm 3、符号碰撞 2，均为既定设计） |
| timeout | 8 | server/网络/RSA keygen，解释器侧超时为主 |
| mismatch | 2 | 静默算错/段错误（缺陷，见下） |
| cc_fail | 1 | 生成 C 编译失败（缺陷，见下） |

另有 2 例 emit_reject 是缺陷：未声明 sys intrinsic 被拒（解释器/emit_asm
均接受无 @extern 声明的调用）。

## 缺陷与修法（emit_c 内，均小步）

1. **&const borrow 零槽段错误**（mismatch 2 例：h2pure_src、pthread
   join 例；另 task_spawn 例同根）：`vt = &VT` 是 Borrow{src=const 名}，
   emit_c 发成本地零初始化槽 `vt = VT;`，随后 load fn 解引用空指针
   段错误，无任何诊断。Assign 裸 const 走 Const_ref 本就正确，load
   base 裸 const 被 referee 拒（UnknownRegister），唯 Borrow 漏。
   修：Borrow src 命中 @const 时发 `sa_const_*` 地址。
2. **非有限浮点字面量 cc 失败**（cc_fail 1 例 yaml2_src）：
   `1.0e400` 经 float_of_string 为 inf，`%.17g` 发裸 `inf`，C99 未声明。
   修：inf/-inf/nan 发精确位型 `((uint64_t)0x...ULL)`。
3. **未声明 sys intrinsic 响亮拒**（2 例：sys_argc、sysfile_src）：
   解释器与 emit_asm 接受无 @extern 声明的 sys_* 调用，emit_c 报
   call to unknown。修：合成 intrinsic 声明（sa_print_bytes/sys_print/
   sys_exit/sa_sys_exit/sys_argc/sys_argv/sys_write_file/sys_read_file，
   签名照 interp native_sys），其中 sys_write_file/sys_read_file 此前
   无 builtin 定义，一并按解释器语义实现（create/truncate 写全或 -1；
   全文件读入新缓冲、len 经 out 槽先清零、失败返 null；path 长度
   界定，拷贝加 NUL）。

提交链：checkpoint `4ebc4fb`（5 探针入 test_emit_c）→ 实现
`0b3df69`（lib/emit_c.ml +99/-3）→ 本 RESULT。

fail-before 全量 **517 passed; 6 failed**，5 新探针 FAIL 正是：
const_borrow/const_borrow_vtable code=139（段错误）、
float_inf_literal cc failed、sys_intrinsic_undeclared /
sys_write_read_file emit_error call to unknown；第 6 为 tls mtls 同名。

## 修后分类（184 例重扫）

| 类 | 数 |
|---|---|
| match | 35 |
| match_stub | 20 |
| stub_surface | 68 |
| emit_reject | 53（verify trap 48 + native asm 3 + 符号碰撞 2） |
| timeout | 8 |
| mismatch / cc_fail | **0 / 0** |

sysfile_src 由 emit_reject 转 stub_surface（sys_write/read_file 已通，
余 sa_std_fs_* 仍 stub）；h2pure/pthread 例转 stub_surface（const
borrow 修好后走到 stub 响亮路径）；yaml2_src 转 stub_surface。

pass-after 全量 **523 passed; 0 failed; 0 skipped**（517+5 探针+tls
本轮通过），emit_c 探针 ok 70 例，无新失败名。5 新探针手工
build-c + cc -Wall -Wextra 零警告 rc=0，examples 三例差分 rc=0。

## 表面登记（不扩面）

- stub_surface 68 例共调用 214 个不同 weak-stub extern（sa_std
  runtime 面：http/tls/crypto/json/yaml/toml/url/unicode/tui/task/
  chan/pthread 等），诊断响亮、哨兵返回；其中 13 例程序解引用哨兵
  null 段错误（诊断已先打 stderr，非静默）。真 runtime 链接覆盖
  是既定路线，本段不实现。
- native asm 3 例响亮 Emit_error（既定）；符号碰撞 2 例响亮拒（既定）。
- timeout 8 例：server_src×3、httpfetch/httpasync（解释器等网络，
  C 侧 stub 快速失败 rc=1）、rsaoaep/rsakeygen（解释器慢）、m 1 例
  双侧超时。非 emit_c 缺陷。
- printf/libc extern 例（printf_mix 等）解释器无此 extern 而 C 侧
  libc 直连可用，属 C 面更宽，链片段抽取下未入 184 例计数，
  既有 printf 探针已钉。

## 残差

- 内嵌语料抽取口径：与变量拼接的程序（prelude/ok_tail/模板占位符）
  未入扫，靠既有探针覆盖；sci demos 语料（rosetta/js 2759 例）
  本机无 sci 仓，未扫，待语料到位后同法扩。
- weak stub 哨兵被解引用段错误 13 例（响亮在先）；core static/weak、
  sa_fmt 近似、GNU 风味、仓 AGENTS.md deferred 等前段残差未变。
- sys_read_file 缓冲由 malloc 分配，release 证明不可达时 free，
  与 alloc 同待遇；逃逸时泄漏，同既有口径。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
