# RESULT ruili-c B 类 AES-GCM 扩面 (2026-12-17)

基线：`ruili-c` 头 `41522cd14f2a0d2842c85f9eac47e20aab3e7b03`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 555 passed; 0 failed（tls
mtls 预存 flaky）。muse relay 60335 裁定 B 类按建议序扩面，本段
为序 2 AES-GCM 2 名。

提交链：checkpoint `ac8f27a`（2 族探针 + 1 pin 改 core 值）→
实现 `93ebc50`（lib/emit_c.ml +246/-1）→ 本 RESULT。

## 扩面名清单（2 core）

- `sa_aes_gcm_encrypt`：key 16/32、nonce 12、aad/data 任意长；
  out = ct‖tag16，先写 out_len = dlen+16，cap 不足返 9，
  参数坏返 1，成功 0。
- `sa_aes_gcm_decrypt`：dlen<16 返 1 且 out_len 不动；先写
  out_len = dlen-16；tag 不符返 4 且 out 不动；其余口径同上。

形态：`sa_cx_aes_*`/`sa_cx_ghash*` helper 块（sbox 表 256B、
key expansion、block cipher、bit-serial GHASH、CTR + tag），
仅当 2 名之一被声明时发出；core 定义 SA_CORE_LINK（GNU/Clang
weak，余 static），arity 不符回落 weak stub，与既有 core
同构。语义逐字镜像 lib/interp.ml：守卫序（null/负长先于
dlen<16，先于 out_len 写出；out_len 写出先于 cap 9，先于
out null 1，先于 key 长度 1；klen=0 且 key null 过守卫落
key 长度检查）、计数器低 32 位递增回绕、GHASH 长度块
aad/ct bit 长。输入经 scratch buffer 快照（解释器先读成
string），out 可别名 key/nonce/aad/data；解密先算 tag 比对
再写 out，篡改不落盘。零新链接依赖（仅 libc
malloc/free/memcpy/memcmp）。

## 探针

新增 2 族例，源先经解释器 `sa run` 核期望（ok/rc=0）再入
test，向量另经 OpenSSL EVP 独立核对：core_aes_gcm_enc
（68 检查：AES-128 零 key/nonce 空与 16B、AES-256 空、
McGrew-Viega case 4 AAD+60B、AES-256/AAD/37B、cap 精确/
不足 9 + out_len 已写 + out 不动、cap 负、坏 klen 15/24/0
out_len 已写、null key klen 0、cap 先于 klen、六类守卫
out_len 不动、null aad/pt 零长可过、null out、null
out_len）、core_aes_gcm_dec（52 检查：三向量回环、tag-only
空明文、tag/ct 篡改与错 AAD 返 4 out 不动、dlen 15/0
返 1 out_len 不动、cap 15/16/负、坏 klen、null out、
守卫三类、null out_len）。plain ptr 参数声明（非 &ptr）
以便探针传 null 走守卫路径。B 盘点 pin 改 core 值：
core_aes_gcm_pin（r=0/out_len=16，和 16）。

fail-before 全量 **554 passed; 3 failed; 0 skipped**，FAIL 正是
2 族例 + pin（tls mtls 本轮通过）。
pass-after 全量 **556 passed; 1 failed; 0 skipped**（555 基线
+ 2 族例），唯一 FAIL `tls server asm 1302 mtls openssl`
预存 flaky（fail-before 轮通过），无新失败名。

手工 build-c 两例 `-std=c99 -pedantic-errors -Wall -Wextra`
零警告全过；两例 ASan/UBSan 无报告（detect_leaks=0，SA
alloc 泄漏除外，既有 release 泄漏类）。

## 残差

- 长度/cap 以 int64 口径镜像（解释器 Int64.to_int 截断）；
  dlen/alen > 2^62 时 C 在 out_len 写出与 cap 检查后返 1
  （解释器 bytes_of_ptr 越界抛错收 1），out_len 回绕口径
  同为无符号加 16。超大正长度配小 buffer 的实际读越界
  与既有 core 同类（解释器返 1，C 读越界），登记未探。
- GHASH bit-serial 与解释器同形，未做表驱动加速；大输入
  性能未测。
- B 类余 11 名按序待扩：Ed25519 → ECDSA → RSA PKCS1 →
  bcrypt 镜像 → unicode。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
