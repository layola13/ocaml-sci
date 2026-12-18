# RESULT ruili-c 窄声明截断对齐段 2026-12-18

## 基线与提交链

- 基线：`ruili-c` 头 `eef57a9ec19aa2523adea7b1ba100d03dd895408`
  （已推送远程，全量 724 passed; 1 failed，唯一 tls mtls flaky）。
- checkpoint `83dd6a3`（探针入 test_sci，+118 行；全 hash 见报告）。
- 实现 `a1e93eb`（lib/emit_c.ml +51/-5）。
- 本 RESULT 提交为新头（全 hash 见报告）。
- 本机 `~/workspace/ocaml-sci`，OCaml 5.3.0/dune 3.25.0，
  TMPDIR 指 workspace，未连 25027，未碰 SAB/仓 AGENTS.md/
  emit_asm/解释器。未自行推送，待主会话推送远程并回读。

## 审计清单（窄声明参数截断 ABI 分叉全类）

解释器 `call_builtin` 读全 u64 槽、忽略声明参数类型；emit_c
原在调用点按声明窄型 cast、core wrapper 原型亦按声明窄型，
槽值超窄宽即截断（RSA 段 hash_alg: u32 登记的通用类）。
逐类核：

- core extern（约 1300 名，含 math_direct 转发）：**本段对齐**。
  wrapper 整数参数与整数返回改 `uint64_t` 槽型（ptr/float 声明
  保 C 形，本就全值），调用点整数实参 cast `(uint64_t)`。
  body 内 int_p/ptr_p/float_p 转换不变，fmt 格式 cast 原已齐。
- builtin 8 名：定义原已全宽（len uint64_t/code int64_t 等），
  仅调用点窄 cast 截断；本段调用点全槽 cast 对齐。
- weak stub（剩余 57 已裁强符号/不镜像集 + core arity 不符
  回落）：保声明形。sentinel 忽略实参；链接 runtime 强符号时
  声明形即其 ABI，截断为正确 ABI 行为。
- libc direct：保声明形，即 libc 原型 ABI；解释器 fake 语义
  分叉为既有登记类，不变。
- defined 函数/call_indirect/variadic extras：原已 uint64 槽形，
  无截断。
- 解释器内部显式 mask 臂：bcrypt cost 解释器
  `logand 0xFFFFFFFF`，C 窄截断原已对齐，探针钉 rc0 不变；
  全槽后 helper 内 cost 检查同形。
- 解释器 OCaml int（63 位）截断臂：fmt_into cap 等
  `Int64.to_int` 读槽，cap 槽 ≥2^63 时解释器回绕小正数、
  C int64 cap 为负拷贝 0，分叉登记未改（探针 cap 臂改用
  2^32+3 全槽形核）。

## 实现

- `slot_type`/`core_ret_type`/`core_params`：core wrapper
  整数参/返 `uint64_t`，ptr `void *`，f32 `float`，f64
  `double`，fallible struct 不变。
- wrapper 返回整数 `(uint64_t)(value)`，不再 `(narrow)(value)`。
- 调用点：callee 属 core/builtin/math_direct 时整数实参
  `(uint64_t)(e)`；其余 extern 保声明 cast。arity 不符回落
  stub 时 uint64 实参入窄参隐式截断，sentinel 不变。
- 生成 C 例：`SA_CORE_LINK uint64_t sa_fmt_i64(uint64_t,
  uint64_t)`、`sa_sha256(void *, uint64_t, void *)`。

## 探针与读数

`core_narrow_decl_truncation` 8 检查：fmt base i32 槽
2^32+16 解释器十进制 "255"（byte 50/len 3，C 原截断 base 16
十六进制）；buffer_len 返回 i8 = 200（C 原 -56 符号扩展）；
fmt_into cap i32 槽 2^32+3 全拷贝 byte4=53（C 原 cap 3 截断
拷贝）；bcrypt cost u32 槽 2^32+4 rc0（mask 对齐钉）；
sha256 len u16 槽 65539 零增长摘要 byte0=254（Python
hashlib 核，C 原 len 3 摘要 byte0=186）。
另两 panic 例：unicode form i32 槽 2^32 解释器 panic 1402
exit 250（C 原 form 0 成功 exit 2）；builtin print_bytes
len i32 槽 2^32+3 解释器 panic 101 exit 229（C 原 len 3
打印 abc exit 0）。期望先手工核解释器。

- 手工 fail-before：解释器 ok exit 0，build-c err exit 1；
  panic 两例解释器 250/229，C 2/0。
- fail-before 全量：**725 passed; 3 failed; 0 skipped**，
  恰 3 个新例，无其他失败名、无 flaky。
- 手工 pass-after：三例 build-c
  `cc -std=c99 -pedantic-errors -Wall -Wextra` 干净，
  ok/250/229 与解释器一致；ASan/UBSan（detect_leaks=0）ok。
- pass-after 全量：**728 passed; 0 failed; 0 skipped**，
  无新失败名（724 基线 + 3 新例 + 基线 tls flaky 本轮过）。

## 残差

- runtime 强符号覆盖 core weak 时：窄参 runtime 读寄存器低位，
  与原行为同；窄返回 runtime 只写 eax，调用方现读全 rax，
  高 32 位未定（原符号扩展）——partial override 既有类登记。
- f32 声明参/返精度截断、解释器 63 位 int 回绕臂（上）未动。
- recv/read cap sentinel 待 muse 新裁不变（63269 裁定不变）；
  未知指针洞（provenance）、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉、json 空 key 未变。
- 剩余 stub 仅已裁强符号/不镜像集（tls/ssh/quic/db +
  C/ts/keyring）。
