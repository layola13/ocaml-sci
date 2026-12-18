# RESULT ruili-c B 类 unicode_normalize 扩面 (2026-12-17)

基线：`ruili-c` 头 `0d8149e6fb6c0c74cf04c2fc6ac645b9d97215c7`
（已推送远程 layola13/ocaml-sci 并回读），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml
5.3.0/dune 3.25.0，TMPDIR 指 workspace。全量基线 565 passed;
0 failed（tls mtls 预存 flaky）。muse 60335 裁定 B 类按序扩，
本段序 7 末段。

提交链：checkpoint `6cfee2c668c69e24ba25527f459145fb2e7f9506`
（族例 + null-out + 9 panic 例 + pin 改 core 值）→ 实现
`d1a5e6ff1fba31c0d1557d5f4a9fa27ef64f6972`（lib/emit_c.ml
+3315/-1）→ 本 RESULT。

## 扩面名清单（1 core）

- `sa_unicode_normalize`：form 0..3=NFC/NFD/NFKC/NFKD；len≤0
  返 0（先于 form 校验）；两遍式，cap<needed 或 out null 不写
  只返 needed，cap≥needed 且 out 非 null 写出并返 needed；
  form 非法或 UTF-8 非法（过长、代理、截断、孤续字节、
  >U+10FFFF）panic 1402，退出码 128+(1402&127)=250 同解释器。

形态：`sa_cx_uni_*` helper 块仅声明时发出，Unicode 15.0 表
逐字转写自 lib/unicode_data.ml（canon/compat entries+pool、
ccc、compose 共 40939 个 uint32，分解全展开，Hangul 算法
生成），逻辑逐项镜像 lib/interp.ml（严格 UTF-8 解码、分解、
ccc 稳定冒泡排序、主组合含 blocking 规则、UTF-8 编码），
SA_CORE_LINK，arity 不符回落 weak stub；结果经临时缓冲
写出，out 可别名 text；零新链接依赖，不直连 ICU。生成 C
体积：族例 270272 B（helper 块约 234KB，其中表约 230KB），
仅声明该名时发出。

## 探针

族例源先经解释器 `sa run` 核期望（ok），期望字节另经
Python unicodedata 15.0.0 独立生成：core_unicode_normalize
141 检查（四 form、Hangul 组合/分解/尾声、ccc 重排与
blocking、Angstrom/Ohm/Kelvin 单例、兼容排除、cap 不足/
0/负不写、cap 精确、len 0/负先于 form 校验、out 别名
text）；core_unicode_null_out（out null cap 64 返 needed）；
9 例 panic（form 4/-1、0xFF、过长 C0 80、代理 ED A0 80、
截断 E2 82 与 C2、孤续 80、F4 90 80 80）期望退出 250
无 stdout，解释器同源逐例核 rc=250。B 盘点 pin 改 core
值 core_unicode_pin（r=2、首字节 195，和 197）。

表转写另经独立差分扫：抽出 helper 块编 C harness，对
Python unicodedata 15.0.0 跑 36142 例（全部带分解码点四
form、全部 ccc 标记、随机标记串重排、Hangul 采样、随机
混合串，含两遍 cap 不足不写检查），0 mismatch。

- fail-before 全量 **563 passed; 13 failed; 0 skipped**，
  FAIL 正是 12 新探针 + tls mtls flaky。
- pass-after 全量 **575 passed; 1 failed; 0 skipped**
  （565+11，pin 原地改值），唯一 FAIL
  `tls server asm 1302 mtls openssl` 预存 flaky，无新失败
  名。手工 build-c 族例 `-std=c99 -pedantic-errors -Wall
  -Wextra` 零警告，ASan/UBSan 无报告（detect_leaks=0）；
  unicode+bcrypt+aes 合并声明编译运行 ok。

## 残差

- text null 且 len>0：解释器抛 Runtime_error 退出 1，C
  panic 1402 退出 250（同为响亮退出，无静默错答），登记
  分叉未猜语义。
- 超大正 len 配小 buffer 读越界与既有 core 同类登记未探；
  内存分配失败 C panic 1402，解释器为 OCaml 异常，分叉
  登记。
- form 按语料 i32 声明时超 i32 槽值在 C 调用点截断，
  emit_c extern 窄声明参数通用 ABI 分叉（RSA 段已登记），
  未改。
- 生成 C 表体积约 230KB，仅声明时发出；运行时强符号覆盖
  可整族替换。weak stub 哨兵、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉未变。
- B 类 22 名至此全扩完（DER 9 + AES-GCM 2 + Ed25519 3 +
  ECDSA 3 + RSA 2 + bcrypt 2 + unicode 1）。
