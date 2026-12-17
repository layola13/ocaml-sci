# RESULT ruili-c B 类 RSA PKCS1 扩面 (2026-12-17)

基线：`ruili-c` 头 `98d4f1cc2a45eaacff6d8cef1230d234bf05fb7d`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 561 passed; 0 failed（tls
mtls 预存 flaky）。muse relay 60335 裁定 B 类按建议序扩面、RSA 照
镜像，本段为序 5 RSA PKCS1 2 名。

提交链：checkpoint `d769104`（2 族探针）→ 实现 `39d8cfa`
（lib/emit_c.ml +307/-2）→ 本 RESULT。

## 扩面名清单（2 core）

- `sa_rsa_pkcs1_verify`：key DER（SPKI 或裸 PKCS#1 公钥，首子元素
  tag 自动判别，SPKI 递归剥层）+ hash_alg 0/1/2=SHA-256/384/512
  + digest + sig；out_valid 先清零 u32（先于守卫，null out_valid
  返 1）；长度负、len>0 且指针 null、hash_alg 非 0/1/2、digest_len
  与算法不符、key 解析失败返 1 且 valid=0；模数字节长 k 不满足
  前缀 19+digest+11 ≤ k ≤ 512 返 1；sig_len≠k 或 s≥n 返 0 且
  valid=0（非错误）；EMSA-PKCS1-v1_5 全字节比对，过返 0 且
  valid=1。
- `sa_rsa_pkcs1_sign`：私钥 DER（PKCS#8 或裸 PKCS#1，次子元素 tag
  自动判别，递归剥层）取 n/d，EMSA 编码后 raw modexp（无 CRT、
  无盲化，照解释器镜像）；守卫（长度负、len>0 且指针 null、
  out_len null）先于 hash_alg/digest_len/key 解析/k 范围，失败返
  1 且 out_len 不动；成功先写 out_len=k，cap<k 返 9（cap 负同），
  out null 返 1 且 out_len 已写 k，否则写 sig 返 0。

形态：复用 `sa_cx_der_*` helper 块做 key 解析（rsa 声明即发出
DER 块，与 DER 族同程序不重复定义；新增
`sa_cx_der_rsa_private` 与既有 `sa_cx_der_rsa_public` 对称）+
`sa_cx_bn_*` 学校式大数（30-bit limb 小端、乘模为乘积后逐位长
除、modexp 首个置位 bit 前不平方故指数 0/空得 1，逐项镜像
interp.ml bn_*）+ `sa_cx_rsa_prefix/emsa`，helper 块仅声明时
发出，SA_CORE_LINK，arity 不符回落 weak stub；sig 先算入栈
缓冲再写 out，out 可别名 key 缓冲、out_len 可别名 digest（写序
与解释器同）；verify 清 out_valid 先于读 sig，out_valid 别名
sig 起始时清零先生效，同解释器。零新链接依赖。

## 探针

2 族例源先经解释器 `sa run` 核期望（verify 88 检查、sign 93
检查全 ok），sig 另经纯 Python pow/EMSA 参考实现核对（openssl
生成 1024/512-bit 钥 + 手工 DER：双层 SPKI、额外子元素、e=0/1、
小模数、513 字节模数、负/空 INTEGER、0x83 长形长度、模数
INTEGER 多余前导零、version=5 裸私钥、PKCS#8 额外子元素、
d=0）。plain ptr 参数以便传 null，hash_alg 声明 u64 以便传
-2^32 验 int64 拒绝（见残差）。

- fail-before 全量 **561 passed; 2 failed; 0 skipped**，FAIL 正是
  2 族例（tls mtls 本轮通过）。
- pass-after 全量 **563 passed; 0 failed; 0 skipped**（561+2），
  无新失败名。手工 build-c 两例 `-std=c99 -pedantic-errors
  -Wall -Wextra` 全过（仅探针源未用 sa_chkb 警告），两例
  ASan/UBSan 无报告（detect_leaks=0）；rsa+DER jwk+ecdsa+
  ed25519+aes 同程序合并声明编译运行 ok；arity 不符声明回落
  weak stub 核实。

## 残差

- sign raw modexp 无 CRT/盲化照镜像（muse 60335 裁定），时序面
  与解释器同，未加速：生成 C sign 探针例（多次 1024-bit 签名）
  约 5.5s，解释器同源约 8.4s；k=512（4096-bit）未探（逐位长除
  成本随 k 立方量级，解释器同算法）。
- hash_alg 按语料声明 u32 时，超出 u32 的槽值在 C 调用点截断
  （-2^32 变 0 误收为 SHA-256），解释器读全槽返 1；属 emit_c
  extern 窄声明参数通用 ABI 分叉，非 RSA 特有，登记未改。探针
  以 u64 声明钉 helper int64 拒绝。
- 超大正长度配小 buffer 读越界与既有 core 同类登记未探；DER
  递归剥层深度无上限（解释器同为递归，设限即偏离镜像，登记）。
- B 类余 3 名按序待扩（bcrypt 镜像 → unicode）；weak stub
  哨兵、abort-vs-sentinel、AGENTS.md deferred、emit_asm 分叉
  未变。

代推请求：请 muse 代推分支 `ruili-c` 并 ls-remote 回读（fine
token ref API 不能上传对象，未自行推送）。
