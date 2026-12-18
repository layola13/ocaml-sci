# RESULT-WASM-UNIT79 — 完整度续：encoding 八合

Muse DM 65045 预派 unit79
八合 74→66 自选族报清单
（DM 65065 报清单）。基线
远端 f816a8bd，普查
1942/1942，test_wasm
76/76，宿主缺口 74 名。
自选 encoding 八名：
sa_b64dec/sa_b64dec_simd、
sa_hexdec/sa_hexdec_simd、
sa_base64url_encode/decode、
sa_esc_html、sa_pem_decode。
8 名清，缺口审计 74→66。
先查动态拼名：八名宿主
此前无注册，非单元 58 式
误计，本单元新实现。
全入 pure 宿主。

## 79a b64dec 双名（远端 d6ae0ffc，DM 65067）

interp 遇非字母表字符
（含 '='）即停，部分组
2→1 字节、3→2 字节、
1→0；null out 只回计数
不写；len<=0 读空；坏
data 指针 len>0 interp
无 try 抛错，宿主 throw
镜像（crash mirror）。
examples/b64dec.sa 39
检查双路 ok。缺口 74→72。

## 79b hexdec 双名（远端 58232553，DM 65068）

interp try 形：len>0 且
data/out 任一 null 先回
0，成对解码遇无效
nibble 或奇尾即停，
len<=0 回 0，故障回 0。
examples/hexdec.sa 28
检查双路 ok。缺口 72→70。

## 79c base64url 双名（远端 c1494904，DM 65069）

校验序照 interp：len<0
或 null data→1，out_len
null→1，out_len 先存后
unsigned cap→9、out
null→1；encode 无填充
（fb ff→-_8）；decode
剥全部尾 '='，len%4=1
→1 且 out_len 不动，
组式解码坏组前有效
前缀已写回 1（TWFu####
前缀 Man 可见），'+'
非字母表回 1。
examples/base64url.sa 77
检查双路 ok。缺口 70→68。

## 79d esc_html+pem_decode（远端 6899511a，DM 65070）

esc_html 五实体
&lt; &gt; &amp; &quot;
&#39;，try 形回 0。
pem_decode 标记查找
缺失回 3 存 0；body 行
trim 跳空行与 ':' 头行；
严格四组解码含 interp
"AB=C" quirk（出
byte0+byte2=[0,2] 双路
实证）；out_len 先存后
signed cap→9、out
null→1；解码失败回 1
且 out_len 不动；负
pem 长读空回 3。
examples/esc_html_pem.sa
83 检查双路 ok。
缺口 68→66。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查复跑
1942/1942 全 pass 无回归。
契约项未动。未跟踪
tools/__pycache__/、
wasm_probe.txt 未提交。

剩余 66 名全 1 名族：
bcrypt hash/verify、crypto
random/timing、deno
atob/btoa/random、ed25519
seed/sign/verify、env_split、
fs chroot/fchown/lchown、
growvec reserved、host_is、
idset 七名、if_nametoindex/
ifaddrs、last_errno、mfind
u32/u8、monotonic_ns、num
add/mul/sub、pty 九名、rsa
四名、std_read/url、string
六名、task monitor/net、
test debug/fallible、thread
五名、unicode_normalize、
x509 三名。
