# RESULT-WASM-UNIT62 — 完整度续：ecdsa_p256 + fs_remove + term_epoll

Muse DM 64114 派单 unit62
ecdsa_p256 4 名 + fs_remove 4 名 +
term_epoll 4 名（完整度优先续）。
基线头 deff94a9，普查 1942/1942，
test_wasm 76/76，宿主缺口 217 名。
三族 12 名清，缺口审计 217→205。
先查动态拼名：三族宿主此前无任何
注册（非单元 58 式误计），本单元
新实现。

## 62a ecdsa_p256（远端 50c9c5fc，DM 64130）

sign/verify/verify_prehashed/
public_key_from_spki 入 pure 宿主
（PURE_NAME 扩 sa_ecdsa_p256_）。
interp 为 RFC6979 确定性
HMAC-SHA256 签名（无 low-s
归一），node crypto 签名随机不可
镜像，宿主 BigInt EC 整段复刻：
bits2octets、nonce 重试序、r/s
计算同 interp；verify off-curve
或坐标 >= p 公钥回 1（interp
None），r/s 零或 >= n 回 valid=0
status=0，e = digest 整数 >= n
时减 n 一次。SPKI 解析镜像
der_read/der_top/der_children
（单字节 tag、定长至两字节长形、
尾随子元素忽略）与
p256_point_xy（未压缩 65 与压缩
33 解压，y=0 奇偶不符回错）。
空/负/null 边参校验序与 out u32
先清零同 interp；verify 坏 out
ptr 抛错穿透（interp mem_store
未捕获，崩溃镜像）。
examples/ecdsa_p256.sa 234 检查
双路 ok（RFC6979 A.2.5 签名全
64 字节 + 确定性复签 + 空消息
往返 + SPKI 未压缩/压缩奇偶/
长形/坏点/坏曲线/尾随字节 +
边参）。缺口 217→213。

## 62b fs_remove（远端 251529d0，DM 64135）

remove_file/remove_dir/
remove_dir_all/remove_path 入
ext 宿主。手工 rm_tree 镜像
interp lstat 递归：symlink-to-dir
只删链接、remove_dir_all 对文件
unlink、部分失败传播
fs_err_code（ENOENT 3、EACCES/
EPERM 4、EINVAL/EFAULT 1、
EBADF 2、ENOMEM 5、余 6；
EISDIR/ENOTDIR/ENOTEMPTY 回 6）。
len<=0 读空路径回 3（interp
bytes_of_ptr），null ptr len>0
回 6。SA_FS_ROOT 根策略 interp
仅 canonicalize 有，remove 无，
宿主同。
examples/fs_remove.sa 24 检查
双路 ok（预置树每路重建：
a.txt/sub/deep/emptydir/link->sub，
链接目标完好、整树删净、自建
文件删）。缺口 213→209。

## 62c term_epoll（远端 11df2112，DM 64148）

create/ctl/wait/close 入 net
宿主（不进 NET_NAME：fs/std-only
程序免 eager bridge spawn，首呼
经 env proxy fallback 加载）。
select 语义：events bit1 读
bit4 写、未知 bit 存储但永不
就绪；create flags 仅容
524288（CLOEXEC）余回 1 且 out
先清零；ctl op 1/2/3、add/mod
events=0 回 1、add 重复 11、
mod/del 缺席 3、坏 ep/target 2
（del 亦先解析 target）；wait
null buf/out 回 1 不清零、
max<=0 回 1（out 已清零）、坏
ep 回 2、记录 16 字节
u32 got/u32 0/u64 data、max
截断。就绪序插入序（interp
Hashtbl fold 序未定）。目标解析
std 1/2/3 + fs 文件 + net
stream/listener/udp（poll_multi
interests 4<->2 映射，unix-dgram
走 udgram_poll）；raw-fd 与 proc
管道句柄无真 socket 未解析回 2
（同 poll_wait 口径）。注册 fd
关闭后 wait 回 0 就绪 status 0
（interp select 失败同）。负
timeout interp 无限阻塞，宿主
封顶 BLOCK_CAP_MS
（WASM_NET_TIMEOUT_MS，默认
120s）。本地 fd 就绪：普通文件/
目录/字符设备双向就绪（select
语义）、stdout/stderr 写就绪、
stdin 管道以缓冲数据近似。
宿主句柄从 1 起与 std 目标
1/2/3 撞号（interp 从 100000
永不撞），resolve 改先查表后
std 可观察等价；余角：已开
第二文件句柄恰为 2 时 ctl
target=2 解析为该文件而非
stdout，披露。
examples/term_epoll.sa 57 检查
双路 ok。缺口 209→205，三族
清零。

## 收官验证

dune build -j2 rc0，test_wasm
76/76。普查复跑 1942/1942 全
pass，无回归。契约项未动。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 下一单元建议

env_buffer 3 + io_buffer 3 +
io_read 3 合并（缺口 205→196），
或 pty_winsize 3 + string_from 3
+ env_buffer 3 合并；2 名小族
（aes_gcm/ecdsa_signature/
ed25519_public/env_current/
fmt_f64/fs_create/fs_make/
fs_read/fs_set/hmac_sha1/
hmac_sha256/idmap_get/idmap_set/
io_write/io_writev/keyring_*4/
mem_copy/pty_ioctl/rsa_pkcs1/
str_trim/string_last/string_pad/
string_to/term_raw/thread_local/
x509_subject）亦可打包合并。
