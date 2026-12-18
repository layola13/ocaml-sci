# RESULT ruili-c B 类域核心+Ed25519 扩面 (2026-12-17)

基线：`ruili-c` 头 `3bc99260f3621c6503bd667822cd12d3fd131548`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 556 passed; 1 failed（tls
mtls 预存 flaky）。muse relay 60335 裁定 B 类按建议序扩面，本段
为序 3 域核心+Ed25519 3 名。

提交链：checkpoint `2ab90de`（2 族探针 + 1 pin 改 core 值）→
实现 `0d768fc`（lib/emit_c.ml +516/-1）→ 本 RESULT。

## 扩面名清单（3 core）

- `sa_ed25519_public_key`：seed 32B→pk 32B（SHA512 clamp +
  基点乘）；null seed/out 返 1，out 不动。
- `sa_ed25519_sign`：seed+msg→sig 64B，确定性（RFC8032）；
  null seed/out、mlen 负、mlen>0 且 msg null 返 1，out 不动；
  msg null 且 mlen 0 可过。
- `sa_ed25519_verify`：out_valid 先清零 u32（先于守卫，null
  out_valid 返 1）；null pk/sig、mlen 负、mlen>0 且 msg null
  返 1 且 valid=0；pk/R 解码失败（y≥p、x=0 且符号位 1、无
  平方根）返 1；s≥L 或验签方程不过返 0 且 valid=0；过返 0
  且 valid=1。无小阶点检查，与解释器同。

形态：`sa_cx_fe_*` 通用模域核心（8×32 limb，addmod/submod/
mulmod/powmod 取模数参数，double-and-add 与解释器 p256_*_m
同形，ECDSA 段复用）+ `sa_cx_sha512_*`（流式 ctx）+
`sa_cx_ed_*` 扭曲 Edwards 扩展坐标点加/乘、encode/decode、
scalar reduce、clamp，helper 块仅当 3 名之一被声明时发出；
core 定义 SA_CORE_LINK（GNU/Clang weak，余 static），arity
不符回落 weak stub，与既有 core 同构。语义逐字镜像
lib/interp.ml：守卫序、verify 先清 out_valid 再读 pk/msg/sig
（out_valid 别名输入时清零先行同解释器）、k 哈希取原始 sig
R 字节与原始 pk 字节（非重编码）。输入经快照（seed/pk/sig
定长拷贝、msg malloc 拷贝），out 可别名 seed/msg。零新链接
依赖（仅 libc malloc/free/memcpy/memcmp/memset）。

## 探针

新增 2 族例，源先经解释器 `sa run` 核期望（ok/rc=0）再入
test，向量为 RFC 8032 TEST 1/2 加 seq/zero seed，另经纯
Python 参考实现独立核对：core_ed25519_sign（48 检查：TEST1/2
pk+sig 逐字节、seq/zero pk、seq sign hello、null msg 零长、
六类守卫 out 不动、out 别名 seed 的 pk/sign）、
core_ed25519_verify（33 检查：TEST1/2 valid、null msg 零长、
sig R/s 篡改与错 msg/错 pk 返 0/valid 清零、s=L 返 0/0、
y=p 与 y=1 符号位 1 与 0xff pk 解码返 1/0、R 解码坏返 1/0、
五类守卫）。plain ptr 参数声明（非 &ptr）以便探针传 null
走守卫路径。B 盘点 pin 改 core 值：core_ed25519_pin
（r=0/pk[0]=3，和 3）。

fail-before 全量 **555 passed; 4 failed; 0 skipped**，FAIL 正是
2 族例 + pin + tls mtls flaky。
pass-after 全量 **558 passed; 1 failed; 0 skipped**（556 基线
+ 2 族例），唯一 FAIL `tls server asm 1302 mtls openssl`
预存 flaky，无新失败名。

手工 build-c 两例 `-std=c99 -pedantic-errors -Wall -Wextra`
全过（仅探针源自身未用 sa_chkb 警告，helper 零警告）；两例
ASan/UBSan 无报告（detect_leaks=0）。生成 C 两例运行约
0.7–0.9s（double-and-add 域运算未加速，与解释器同形）。

## 残差

- 域运算 double-and-add bit-serial 未加速（mulmod 256 步
  addmod），单次 sign/verify 约 0.1s 量级；性能优化（limb
  乘法约化）未做，登记。
- mlen 以 int64 口径镜像；超大正 mlen 配小 buffer 的实际
  读越界与既有 core 同类（解释器抛错收 1，C 快照 malloc
  失败返 1、成功则读越界），登记未探。
- B 类余 8 名按序待扩：ECDSA → RSA PKCS1 → bcrypt 镜像 →
  unicode。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
