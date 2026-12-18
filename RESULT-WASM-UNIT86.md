# RESULT-WASM-UNIT86 — 完整度续：bcrypt+fs+if 八合

Muse DM 65330 派 unit86
八合 18→10 自选报清单
（ack 65336，清单 DM
65343：bcrypt 两名 +
fs 三名 + if 两名 +
monotonic_ns）。基线
远端 a6f46fad，普查
1942/1942，test_wasm
76/76，宿主缺口 18 名。
八名清，缺口审计
18→10。先查动态拼名：
八名宿主此前无注册，
非单元 58 式误计，本
单元新实现。if 两名与
monotonic_ns 为 interp
C stub 名（非 dispatch
臂，直呼 unknown extern
实证），宿主按 C helper
语义 SA 形投影披露。

## 86a bcrypt hash+verify（远端 608467db，DM 65349）

入 pure 宿主（PURE_NAME
扩 sa_bcrypt_(hash|
verify)$），EksBlowfish
全移植 lib/bcrypt.ml
（pi 词表脚本抽取
1042 词）。hash：out_len
null→1、u64 先清零
（坏 ptr 抛，crash
mirror）、cost u32 掩码、
pw null/pwlen<=0→1、
cost 出 4..31→1、随机
16B salt（node CSPRNG，
失败→6）、60 字符
$2b$、out_len=60 先存
后 cap<60→9、out
null→1。verify：out
null→1、u32 先清零、
pw/hash null→1（len
不验，<=0 读空）、非
60 字符/无 $2 前缀→1、
不可处理（未知 minor、
cost 出界、salt 非字母
表）→0 match 0、$2x$
符号扩展、$2a/$2b/$2y
同、pw NUL 截断且终止
符入 key。examples/
bcrypt_hash_verify.sa
62 检查双路 ok
（libxcrypt 固定向量
$2a/$2b/$2y/$2x +
随机盐往返）。缺口
18→16。

## 86b fs chroot+fchown（远端 4dfa9fb5，DM 65357）

入 ext。fchown 缺席
句柄→2、-1 缺席
uid/gid、fchownSync。
chroot 经 python3 子
进程 ctypes libc 尝试
（mkfifo 路线）：回码
镜像 fs_err_code 并记
last_errno，宿主进程
根不变——interp 自身
chroot，成功后后续 fs
相对新根，宿主不然，
分叉披露；无 python3
→6。examples/
fs_chroot_fchown.sa
19 检查双路 ok（root
运行，subdir chroot
置末）。缺口 16→14。

## 86c fs lchown+if_nametoindex（远端 85871f00，DM 65362）

lchown 镜像 interp 共享
chown 臂（Unix.chown
跟随 symlink，link 本
身不改，探针实证；
非 lchownSync）。
nametoindex 投影
(ptr,len)->ifindex 读
/sys/class/net/<name>/
ifindex，0=无此接口，
NUL 截断镜像 C 串、
'/' 名回 0、len<=0→0。
fs_lchown.sa 14 检查
双路 ok，if_nametoindex
.sa 6 检查 wasm ok
（interp unknown
extern）。缺口 14→12。

## 86d ifaddrs_json+monotonic_ns（远端 38cc2efb，DM 65366）

ifaddrs 投影同 dispatch
调用方形 (out_handle)
->status：null→1、u64
先清零、fmt 句柄存、
失败→6；JSON schema 同
C getifaddrs 快照
（name/family/address/
netmask/prefix_len/
broadcast/scope_id，
family 2/10），
os.networkInterfaces
实现，顺序与 broadcast
推导宿主定义披露（同
net 宿主面路线）。
monotonic_ns 为
CLOCK_MONOTONIC ns
（process.hrtime）。
ifaddrs_monotonic.sa
10 检查 wasm ok，
std_net_misc 回归 wasm
ok。缺口 12→10，八名
清零。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余 10 名（全 1 名族）

host_is、mfind_u32、
mfind_u8、pty_pts、
std_read、std_url、
task_monitor、task_net、
test_debug、test_fallible
（均 sa_ 前缀，缺口
审计字面名）。
