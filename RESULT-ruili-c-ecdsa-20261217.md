# RESULT ruili-c B 类 ECDSA P-256 扩面 (2026-12-17)

基线：`ruili-c` 头 `66d95ce4aaa6d9fa1b1e45a679d83c023ee94cd4`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 558 passed; 1 failed（tls
mtls 预存 flaky）。muse relay 60335 裁定 B 类按建议序扩面，本段
为序 4 ECDSA P-256 3 名。

提交链：checkpoint `2d98de2`（2 族探针 + 1 pin 改 core 值）→
实现 `4eef24f`（lib/emit_c.ml +578/-42）→ 本 RESULT。

## 扩面名清单（3 core）

- `sa_ecdsa_p256_sign`：priv 32B + msg→sig 64B rs，RFC 6979
  确定性 nonce（HMAC-SHA256，h1 为 digest mod n 的 32B 形，与
  解释器同）；null priv/out、mlen 负、mlen>0 且 msg null 返 1，
  out 不动；priv 0 或 ≥n 返 1；msg null 且 mlen 0 可过。
- `sa_ecdsa_p256_verify`：pk 64B xy + msg（内部 SHA256）+ sig
  64B rs；out_valid 先清零 u32（先于守卫，null out_valid 返
  1）；null pk/sig、mlen 负、mlen>0 且 msg null 返 1 且
  valid=0；pk 坐标 ≥p 或不在曲线上返 1；r/s 不在 [1,n) 或
  验签方程不过返 0 且 valid=0；过返 0 且 valid=1。
- `sa_ecdsa_p256_verify_prehashed`：同上但入参为 32B digest；
  null pk/digest/sig 返 1 且 valid=0。

形态：`sa_cx_fe_*` 通用模域核心自 Ed25519 块拆出共享（ed 与
ecdsa 任一声明即发出一次，两族同程序不重复定义；emit 符号表
同步拆分）+ `sa_cx_ec_*` Jacobian 点加/倍/乘、曲线常数
（p/b/n/G/p-2/n-2，避 DER 块既有 `sa_cx_p256_*` 符号改 ec
前缀）+ `sa_cx_sha256_*` 流式 + `sa_cx_hmac_sha256`，helper
块仅当 3 名之一被声明时发出；core 定义 SA_CORE_LINK（GNU/Clang
weak，余 static），arity 不符回落 weak stub，与既有 core 同构。
语义逐字镜像 lib/interp.ml：守卫序、verify 先清 out_valid 再读
pk/msg/sig、e 与 x_aff 的 mod n 只减一次 n、RFC6979 重试环
（nonce 域外/r=0/s=0 时 k=HMAC(k, v‖0x00)）。输入经快照
（priv/pk/sig/digest 定长拷贝、msg malloc 拷贝），out 可别名
priv/msg。零新链接依赖（仅 libc
malloc/free/memcpy/memcmp/memset）。

## 探针

新增 2 族例，源先经解释器 `sa run` 核期望（ok/rc=0）再入
test，sign 向量为 RFC 6979 P-256 "sample"（k/r/s/pk 与官方
向量逐字节同）加 priv=1/n-1，另经纯 Python 参考实现独立核对：
core_ecdsa_sign（36 检查：RFC6979 sig 逐字节、确定性重签、
priv=1 hello/空/null msg 零长、priv=n-1、priv 0/n 与五类守卫
out 不动、out 别名 priv）、core_ecdsa_verify（44 检查：valid、
null msg 零长、prehashed valid、sig 篡改/错 msg/错 pk 返
0/0、r=0/s=0/r=n/s=n 返 0/0、pk 零点/x=p/y=p 返 1/0、守卫与
prehashed 守卫、digest 篡改）。plain ptr 参数声明（非 &ptr）
以便探针传 null 走守卫路径。B 盘点 pin 改 core 值：
core_ecdsa_pin（零 pk 离曲线 r=1、out_valid 清零、和 1）。

fail-before 全量 **557 passed; 4 failed; 0 skipped**，FAIL 正是
2 族例 + pin + tls mtls flaky。
pass-after 全量 **561 passed; 0 failed; 0 skipped**（558 基线
+ 2 族例 + tls 本轮通过），无新失败名。

手工 build-c 两例 `-std=c99 -pedantic-errors -Wall -Wextra`
全过（仅探针源自身未用 sa_chkb 警告，helper 零警告）；两例
ASan/UBSan 无报告（detect_leaks=0）。ed25519+ecdsa+DER spki
三族同程序合并声明 build-c 编译运行 ok（fe 核心只发一次、
ec 前缀避 DER p256 符号）。生成 C sign 例运行约 0.45s、verify
约 0.69s（double-and-add 域运算未加速，与解释器同形）。

## 残差

- 域运算 double-and-add bit-serial 未加速（mulmod 256 步
  addmod），单次 sign/verify 约 0.1–0.3s 量级；性能优化
  （limb 乘法约化）未做，登记。
- mlen 以 int64 口径镜像；超大正 mlen 配小 buffer 的实际
  读越界与既有 core 同类（解释器抛错收 1，C 快照 malloc
  失败返 1、成功则读越界），登记未探。
- B 类余 5 名按序待扩：RSA PKCS1 → bcrypt 镜像 → unicode。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
