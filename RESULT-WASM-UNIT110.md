# RESULT-WASM-UNIT110 — 运行时性能：base64 SWAR

Muse DM 67972 派 unit110（ack 67979）。基线远端
fbd795e7（unit109 收官），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短与 memory64 仍等裁决，未动。ococ 未动。

## 110a 定价（远端 bdf12933，DM 68023）

新增 tools/wasm_pricing110.py（中位11，2M iter）。
base64url_dec64 458、b64dec60 285、
base64url_enc48 154 ns/iter（现标量内建）；
hexdec64 52、esc_html64 52（unit107 SWAR
参考）。宿主地板：md5_64 2887、sha256_64
2808、sha1_64 2672、parse_float+fmt_f64
2000（sha 内建试形 31KB 仅 1.5x 已撤回、
fmt_f64 精确格式化风险高，均不重试）。
string_repeat8x8 2997、string_concat32
1963 虽大但返回宿主 handle（handles 表
协议，buffer_data/len/free 消费），内建需
改契约，不做。

## 110b b64dec/base64url_decode SWAR

（远端 11da62ac，DM 68046）8 字→6 字节字环：
掩码加法范围判定（无跨字节进位，高位字节
~src 清除）+ 精确等值掩码（~((x&L7)+L7|x)，
经典 (x-ONES)&~x 在 0x00 后 0x01 假阳性，
已弃）+ 折叠字母值（(w|0x20..)+57·ONES
&0x3f..，大写减 26）+ 数字/符号选择 +
12 项移位掩码打包，store 4+2 字节精确不
溢写。设计经 256 字节值×8 位置穷举 +
随机词验证（编解码双向）。无效字落回
标量：b64dec 精确停字、url_decode 坏组
前缀语义不变。b64dec60 285→153、
base64url_dec64 458→212 ns/iter（中位11）。

## 110c base64url_encode SWAR

（远端 ffbe9858，DM 68050）6 字节→8 字字环：
12 项值打包 + 无分支字符映射（base v+65，
过 Z +6、过 z -75、62 处 -13、63 处 +36；
62/63 掩码由 range62-63 与 eq63 导出）。
字载入越尾 2 字节仅当仍在内存内时使用
（值不用，span 语义不变），尾部标量。
base64url_enc48 154→118 ns/iter（中位11）。

## 验证

encoding_intrinsic 探针扩长例（b64 60 字有效/
20 位无效/8 位等号、url 60 字/17 位坏组/
62 字尾组、encode 60/47/46），内建 vs 宿主
（SA_WASM_INTRINSICS=0）输出逐字节同。
examples186 发射总字节 703,075→716,631B
（+13,556B：SWAR 内建体进入 b64/url 使用
模块 + 探针扩例，披露），聚合 sha256
619def9b06301c0e。test_wasm 76/76，缺口
审计 missing 0（1347/1347）。普查复跑
1942/1942 全 pass。剩余运行时大头为宿主
地板（crypto ~2700-2900、parse_float+fmt
2000、repeat/concat handle 协议
1963-2997），均需契约/裁决层面动作。
契约项 export/import 名缩短（约 3200B）与
memory64 仍等裁决，未动。
