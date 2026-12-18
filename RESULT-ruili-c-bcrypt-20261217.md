# RESULT ruili-c B 类 bcrypt 扩面 (2026-12-17)

基线：`ruili-c` 头 `577a73d50a27f1eb1c73d5dceca2f67c106b6352`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 563 passed; 0 failed（tls
mtls 预存 flaky）。muse 60335 裁定 B 类按序扩、bcrypt 镜像不
直连，本段序 6。

提交链：checkpoint `7df461ad94aa3395e0e827ca540907a6fa257ab2`
（2 族探针 + 1 pin 改 core 值）→ 实现
`54fd4bb4a074f4eeca9f2cb6bb3ef48a7ac37ec2`（lib/emit_c.ml
+495/-1）→ 本 RESULT。

## 扩面名清单（2 core）

- `sa_bcrypt_hash`：cost 掩码 u32 后校验 4..31，out_len 先清零，
  pw null 或 pw_len≤0 返 1，salt 读 /dev/urandom（不可用返 6，
  同解释器 Error 6），60 字符 $2b$ 文本，out_len=60 写出后
  cap<60 返 9、out null 返 1 且 out_len 已写。
- `sa_bcrypt_verify`：out_match 先清零 u32（上半字不动），pw/hash
  null 返 1，hash 长≠60 或不以 $2 开头返 1；60 字符 $2... 但
  libcrypt 不可处理（未知 minor、$ 分隔错、cost 非数字或越界
  4..31、盐非字母表）返 0/match=0；$2a$/$2b$/$2y$ 相同，$2x$
  符号扩展仿真（key 字节 ≥0x80 符号扩展进字）；候选文本全长
  常量时间比对，非规范盐尾字符不匹配。

形态：`sa_cx_bcrypt_*` helper 块仅声明时发出（pi 表 1042 字
逐字取自 lib/bcrypt.ml，EksBlowfish expand_salt/expand_zero、
bcrypt base64 LSB-first 编解码、magic ciphertext 64 轮），
SA_CORE_LINK，arity 不符回落 weak stub；key 物料（首个 NUL
截断 + 终止符）经 scratch 快照，out 可别名 pw、out_match
别名 pw/hash 起始清零先生效，写序同解释器；零新链接依赖
（只用 libc stdio/stdlib/string，不直连 -lcrypt）。

## 探针

2 族例源先经解释器 `sa run` 核期望（ok），向量另经 libxcrypt
独立核对（ctypes 直调 crypt，高字节 pw 用字节串避免 UTF-8
编码）：core_bcrypt_verify 98 检查（$2a$/$2b$/$2x$/$2y$、
高字节 pw 两 minor 互斥、72/100 字节 pw 等价、NUL 截断、
cost 5/12、点/9 盐、非规范盐尾、畸形 minor/分隔/cost/盐
字母表、null 守卫、out_match 上半字、别名清零序）；
core_bcrypt_hash 76 检查（格式前缀 + verify 回环、cost 5、
cost 掩码 0x100000004→4、坏 cost 清 out_len、cap 59/0/负
返 9 且 out 不动、cap 60 精确、null out/out_len/pw、单 NUL
pw 与空 pw 互验、高字节/长 pw 回环、out 别名 pw、out_len
别名 out 内）。hash 非确定性只钉格式/回环，不逐字节差分。
B 盘点 pin 改 core 值 core_bcrypt_pin（r=0/match=0，和 0）。

- fail-before 全量 **562 passed; 3 failed; 0 skipped**，FAIL
  正是 2 族例 + pin（tls 本轮通过）。
- pass-after 全量 **565 passed; 0 failed; 0 skipped**
  （563+2，tls 本轮通过），无新失败名。手工 build-c 两例
  `-std=c99 -pedantic-errors -Wall -Wextra` 全过（仅探针源
  未用 sa_chkb 警告），两例 ASan/UBSan 无报告
  （detect_leaks=0）；bcrypt+rsa+ecdsa+ed25519+aes 合并声明
  编译运行 ok。生成 C verify 族例约 0.48s（cost 12 一例
  为主），解释器同源约 0.88s。

## 残差

- cost 31（2^31 轮）解释器与 C 同为不可行，未探；超大正
  pw_len 配小 buffer 读越界与既有 core 同类登记未探；
  state/key malloc 失败未查（同 sa_fmt_new 口径）。
- B 类余 1 名按序待扩（unicode_normalize）；weak stub
  哨兵、abort-vs-sentinel、AGENTS.md deferred、emit_asm
  分叉未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
