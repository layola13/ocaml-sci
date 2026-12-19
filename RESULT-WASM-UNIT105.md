# RESULT-WASM-UNIT105 — 运行时下一热点定价优化

Muse DM 67470 派 unit105（ack 67472）。基线远端
80fca6f9（unit104 收官），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短与 memory64 仍等裁决，未动。

## 105a 定价（远端 a9e154a2，DM 67515）

新增 tools/wasm_runtime_pricing105.py（2M iter 环，
process net of hello，中位 7 次）：sha256_64 2809
（node createHash 开销）、parse_float+fmt_f64_into
2040（fmt BigInt 精确格式化主导）、esc_html64
1796、base64url_enc48 1616、b64dec60 1311、
hexdec64 644、timing_safe64 617、
mfind_u32_miss16 387、fmt_bool_into 338、
mem_copy64/256 237/238、mem_copy_nonoverlap64
229 ns/iter。计划：105b mem_copy 对 + fmt_bool；
105c encoding 五名；105d timing_safe + mfind_u32；
sha256/fmt_f64 评估后定。

## 105b mem_copy + fmt_bool 内建（远端 919aec7f，DM 67538）

sa_mem_copy/sa_mem_copy_nonoverlapping
（count i63，<=0 空操作，null src count>0 trap，
null dst 静默丢弃，重叠 memory.copy memmove 形，
OOB trap）+ sa_fmt_bool_into（全长先存 lenp，
copy min(cap,len)，cap<=0/null out 不写，OOB
out 无部分写）。ns/iter：mem_copy64 237→16.0、
mem_copy256 238→16.4、nonoverlap64 229→13.4、
fmt_bool_into 338→10.5。探针
examples/mem_bool_intrinsic.sa 内建 vs 宿主
（SA_WASM_INTRINSICS=0）逐字节同。

## 105c encoding 内建（远端 179998f7，DM 67574）

sa_b64dec(+simd)/sa_hexdec(+simd)/sa_esc_html/
sa_base64url_encode/decode，语义镜像宿主
pureChunk14：b64 停首个非字母表含 =、部分组
2->1B 3->2B、null out 只计数；hex/esc try 形
故障回 0 无部分写；base64url out_len 先存、
cap 无符号超限 9、len%4=1 回 1 不动 out_len、
坏组有效前缀已写回 1。out 容纳输出上界时单遍
写，否则精确两遍。ns/iter：b64dec60 1311→283、
hexdec64 644→235、esc_html64 1796→219、
base64url_enc48 1616→157。探针
examples/encoding_intrinsic.sa 内建 vs 宿主
逐字节同。

## 105d timing_safe + mfind_u32 内建（远端 be6de055，DM 67581）

sa_crypto_timing_safe_equal（out u32 先清零，
raw lens 等 + 字节等才置 1，span 故障回 1，
SWAR 字比）+ sa_mfind_u32（try 形，needle
u32 掩码，双字广播扫）。ns/iter：timing_safe64
617→11.2、mfind_u32_miss16 387→9.8。探针
examples/timing_mfind_intrinsic.sa 内建 vs 宿主
逐字节同。

## 105e sha256 评估：不落地（披露）

试形实现 sa_sha256 内建（64 轮展开、W 环 16
locals、工作变量轮换重命名），FIPS 向量例
examples/sha1_sha256.sa 通过，但函数体约 31KB
（模块 7.8KB→38.9KB），sha256_64 仅
2809→1869 ns/iter（1.5x）。体积/收益不划算，
撤回不落地，宿主 createHash 保留。fmt_f64_into
精确格式化同理未做：宿主 BigInt 精确路径，
wasm 侧需完整 Grisu/Ryu 级实现，风险高，
留待裁决。

## 收官验证

普查复跑 1942/1942，test_wasm 76/76，缺口审计
missing 0。examples 非新探针 183 文件发射合计
683,512B（unit104 报 180 文件 660,726B，集合
口径不同；内建体替代 import 的体积增量如上
逐项披露）。新探针 3 文件合计 14,226B。
契约项 export/import 名缩短（约 3200B）与
memory64 仍等裁决，未动。
