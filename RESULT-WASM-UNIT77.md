# RESULT-WASM-UNIT77 — 完整度续：growvec 八合

Muse DM 64990 预派 unit77
growvec 八合。基线头
98a6a048，普查 1942/1942，
test_wasm 76/76，宿主缺口
90 名。growvec 族缺口九名
取八（new/len/push/
data_ptr/extend_from_slice/
capacity/is_empty/free），
留 reserved。8 名清，缺口
审计 90→82。先查动态
拼名：九名宿主此前无注册
（非单元 58 式误计），本
单元新实现。全入 ext：
32 字节头 {data,len,cap,
rsv} 落 wasm 内存，预留
区 hostAlloc 零填充页取整
（泄漏，同 interp block
口径）。panic 镜像
Panic_exn：stderr
"PANIC: code=%d %s" +
exit 128+(code&0x7f)。

## 77a new+len（远端 49eb8ba5，DM 65005）

max=0 默认 1048576；rsv
= eff_max*elem_size 页
取整、4096 下限；负
elem/max 小值截断一页照
interp；负 rsv/巨大 rsv
抛（interp Bytes.make
抛）。披露 interp bug
（请 bear 修）：溢出阈值
Int64.to_int(Int64.max_int
/elem) 63 位截断使
elem=1 阈值=-1，
elem_size=1 且 eff_max
>=0 恒 panic 1216，宿主
镜像。examples/
growvec_new.sa 22 检查
双路 ok，
growvec_new_panic.sa
双路 PANIC 1216 rc192
逐字等。缺口 90→88。

## 77b push+data_ptr（远端 ccd93ae8，DM 65007）

push 按 data+len*
elem_size 存，宽 1/2/4
由 elem_size 定、余尺寸
存 u64，不核对 new 的
elem_size，回 gv；
len>=cap panic 1215。
growvec_push.sa 17 检查
双路 ok（四宽、非对齐
3 尺寸、data_ptr 稳定、
恰满），push_panic 双路
PANIC 1215 rc191。
缺口 88→86。

## 77c extend_from_slice+capacity（远端 d32d13dc，DM 65013）

capacity 读头 cap。
披露 interp bug（请
bear 修）：extend 溢出
阈值 Int64.to_int
(Int64.max_int)-add_len
= -1-add_len（同 77a
截断族），add_len>0 且
len>=0 恒 panic 1216，
拷贝路径 interp 不可达；
宿主镜像，拷贝代码按
意图留置（bear 修
interp 时宿主条件须
同步改）。add_len=0
no-op 回 gv、src 不读。
growvec_extend.sa 8 检查
双路 ok，extend_panic/
extend_overflow 双路
PANIC 1216 rc192。
缺口 86→84。

## 77d is_empty+free（远端 374515d0，DM 65014）

is_empty=头 len==0；
free no-op（头/数据
泄漏），null free 双路
no-op；披露
use-after-free/
double-free interp 崩、
宿主读旧值。
growvec_free.sa 5 检查
双路 ok。缺口 84→82。

## 收官

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。
剩余 82 名全 1 名族：
b64dec/simd、base64url
decode/encode、bcrypt
hash/verify、crypto
random_bytes/timing_safe_
equal、deno atob/btoa/
random_uuid、ed25519
seed_from_pkcs8/sign/
verify、env_split_paths_
json、esc_html、fd
close/read/write、fs
chroot/fchown/lchown、
growvec reserved、
hexdec/simd、host_is_bun、
idset 七名、if_nametoindex/
ifaddrs_json、io close/
flush/stderr/stdin/stdout、
last_errno、mfind u32/u8、
monotonic_ns、num
add/mul/sub_checked、
pem_decode、pty kill/pid/
poll/pts_number/read/
resize/spawn/try_wait/
write、rsa generate_
keypair/jwk_to_spki/
oaep_sha256_decrypt/
spki_to_jwk、std_read/
url_parse、string
code_point_at/concat/
ends_with/repeat/replace/
starts_with、task
monitor/net_wait、test
debug_i64/fallible_i32_
value、thread as/into_
pthread_t/current_id/
raw_pthread_join/yield_
now、unicode_normalize、
x509 public_key/spki/
validity。
