# RESULT-WASM-UNIT76 — 完整度续：fmt 八合

Muse DM 64947 派 unit76
fmt 八合。基线头
ba96efef，普查 1942/1942，
test_wasm 76/76，宿主缺口
98 名。fmt 族缺口五名
（bool/bytes/i64/u64_into、
buffer_write_to）全取，
加 parse_float、
str_is_ascii、
str_eq_ignore_ascii_case
凑八。8 名清，缺口审计
98→90，fmt 族清零。先查
动态拼名：八名宿主此前
无注册（非单元 58 式
误计），本单元新实现。

## 76a fmt_i64_into+fmt_u64_into（远端 1f1a4aec，DM 64967）

入 ext。interp base 16
两者皆 Printf %Lx（无符号
补码 hex，-1→
ffffffffffffffff）；i64
其他 base（含 8）有符号
十进制，u64 其他 base
无符号十进制。尾部全长
先存 lenp、拷
min(cap,slen)、cap<=0/
null out 不拷、恒回 0。
附带修 handle 形
sa_fmt_i64 base16/8 为
%Lx/%Lo 无符号形（原
负数 "-ff" 与 interp
分叉，披露）。
examples/fmt_int_into.sa
66 检查双路 ok。缺口
98→96。

## 76b fmt_bool_into+fmt_bytes_into（远端 cfaf1e3d，DM 64974）

bool_into 正常尾部
（true/false）。bytes_into
镜像 interp arg-shift bug
（披露，请 bear 修）：
五参 (ptr,len,out,cap,
lenp)，interp 共享尾部按
bool 形读 need1/2/3 作
out/cap/lenp，实际把
slen 写到 cap 值所指
地址、不拷任何数据、
out/lenp 全忽略，cap=0
时 mem_store 抛。ASM
后端为正确五参语义。
宿主按普查 oracle=interp
字节镜像（同 json_object
crash-mirror 先例），探针
以 cap 位传 lenp 指针
观测。len<=0 空、null
len>0 抛在写前。
examples/
fmt_bool_bytes_into.sa 30
检查双路 ok。缺口
96→94。

## 76c fmt_buffer_write_to+str_is_ascii（远端 161a3894，DM 64984）

write_to 入 ext：缺席
句柄→2，wh 1/2 写
stdout/stderr 全量，
wh 0/其他→2（interp 经
net 表解析，ext 无 net
表，披露同 term_raw），
写错→6。str_is_ascii 入
pure（PURE_NAME 扩
sa_str_is_ascii$）：全
字节<=0x7F→1，len<=0→1，
null len>0→0。examples/
fmt_write_to.sa 16 检查
双路 stdout/stderr 逐字等
（"42ok"/"42"）。缺口
94→92。

## 76d parse_float+str_eq_ignore_ascii_case（远端 57a15538，DM 64987）

入 pure。parse_float 镜像
float_of_string
(String.trim s)：trim
空白、全域去下划线
（"_1"/"i_nf"/"0_x1" 皆
可 parse，OCaml 解析器
实证）、inf/infinity/nan
大小写不敏感、hex float
（p 可省）、十进制文法
校验后 Number 正确舍入、
hex 经 BigInt 精确半偶
舍入（含 subnormal、
溢出 inf、-nan 符号位），
失败/null len>0→0.0。
eq_ignore_ascii_case 仅折
A-Z，长度须等，坏 ptr→0。
examples/parse_float.sa
40 检查双路 ok。缺口
92→90。

## 收官

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。
剩余 90 名全 1 名族，
清单见 docs/WASM.md。
下一单元建议 growvec
八合（九名取八）或
string 六名+两名，
90→82。
