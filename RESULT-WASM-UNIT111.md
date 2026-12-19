# RESULT-WASM-UNIT111 — 体积优化

Muse DM 68074 派 unit111（ack 68075）。基线远端
e74c749f（unit110 收官），examples186 发射
716,631B，普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短与 memory64
仍等裁决，未动（名缩短只定价披露）。ococ 未动。

## 111a 定价（远端 74dc0d00，DM 68090）

新增 tools/wasm_size_pricing111.py。examples186
总 716,631B，gzip9 219,177（0.306）。构成：
code 604,456（84.3%）、data 53,684（7.5%）、
import 39,883（5.6%）、type 7,363、export
4,876、global 2,604、function 1,251、memory
930。import 名 1,461 个占 36,315B，export 名
563 个占 3,192B。

契约项定价（未实施，等裁决）：import/export
名缩短（模块 "e"+2 字符 id）约省 30,513B
（4.3%），是当前最大单项；memory64 未动。

非契约可做：同体重复 9,620B（b64dec/hexdec
的 _simd 变体内建体与基名逐字节同、双发，5
文件）；data 零串 ≥8 共 1,649B，切段净省约
1,541B；locals 声明总 1,767B；type 无重复。

## 111b 内建别名去重（远端 8f42e8c0，DM 68097）

sa_b64dec_simd/sa_hexdec_simd 与基名内建体逐
字节同：双名同形（参数/返回一致）时只发一
体，别名 func_index 指向基名索引；单名出现
时行为不变。examples186 716,631→707,092B
（-9,539，-1.33%）；encoding_intrinsic
19,308→14,538。探针 b64dec/hexdec/
encoding_intrinsic wasm 运行 ok/rc0。热路径
无变化（同一体、同一调用）。

## 111c data 零串切段（远端 51f76fa4，DM 68100）

内存零初始化：data 段首尾零裁剪，内部零串
长于新段头成本（3+sleb+uleb）时切段。
examples186 707,092→705,535B（-1,557）；
data 段 53,684→52,127。抽查 string_index/
yaml/regex/sha384_sha512/hello wasm rc0。

累计 716,631→705,535B（-11,096，-1.55%）；
gzip9 219,177→219,071（重复体/零串本就高
压缩，gzip 收益小，如实披露）。

## 验证

test_wasm 76/76，缺口审计 missing 0
（1347/1347），普查复跑 1942/1942 全 pass。
契约项 export/import 名缩短（定价 30,513B）
与 memory64 仍等裁决，未实施。
