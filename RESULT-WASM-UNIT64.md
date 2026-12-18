# RESULT-WASM-UNIT64 — 完整度续：pty_winsize + string_from

Muse DM 64199 派单 unit64
pty_winsize 3 名 + string_from
3 名（完整度优先续）。
基线头 b82a20c7，普查 1942/1942，
test_wasm 76/76，宿主缺口 196 名。
两族 6 名清，缺口审计 196→190。
先查动态拼名：两族宿主此前无任何
注册（非单元 58 式误计），本单元
新实现。

## 64a pty_winsize（远端 21ed63a4，DM 64236）

入 ext 宿主（不进 NET_NAME，
免 eager spawn）。sa_pty_winsize
镜像 interp dispatch：双 out 先
验（null→1）不置零；宿主暂无
pty 表（spawn 族未补），全句柄
缺席→2、out 不动，与 interp
未 spawn 时同形。examples/
pty_winsize.sa 13 检查双路 ok。
披露：get/set 是 interp C stub
名（pty_stubs.c）非 dispatch 臂，
直呼 interp 报 unknown extern；
宿主按 stub fd 语义实现（packed
cols|rows<<16、-EBADF 9、
-ENOTTY 25，std tty 尺寸取 node
columns/rows，set std tty 无
ioctl 无操作成功），wasm 探针
非 tty -25、坏 fd -9 形合。
缺口 196→193。

## 64b string_from（远端 e3a3c812，DM 64246）

入 ext 宿主 fmt 表（interp
fmt_buffers 同表）。char_code
取低字节单 raw 字节（可为非法
UTF-8）；code_point 越界/代理
→U+FFFD 后 UTF-8 编码；
from_bytes raw 拷贝，len<=0
空句柄（data 非空），null+
len>0→0。examples/string_from.sa
56 检查双路 ok（UTF-8 各档边界
127/128/2047/2048/65535/
0x10FFFF、FFFD 四形、空/null）。
缺口 193→190，两族清零。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass（3m47s）无回归。契约项
未动。披露：句柄 ext 本地计数
（跨家族可能数值碰撞，fmt 表内
同 interp 一表）；from_bytes
越界以 wasm 内存界为准（interp
块界更严，回码同为 0）；pty
get/set 与 interp unknown-extern
分叉如上。未跟踪
tools/__pycache__/、wasm_probe.txt
未提交。

下一单元建议：2 名小族合并，
如 aes_gcm 2 + assert_eq 2 +
ecdsa_signature 2 +
ed25519_public 2（190→182），
或 env_current/fmt_f64/fs_create
等同档组合。剩余 2 名家族共 30
个（aes_gcm、assert_eq、
ecdsa_signature、ed25519_public、
env_current、fmt_f64、fs_create、
fs_make、fs_read、fs_set、
hmac_sha1、hmac_sha256、
idmap_get、idmap_set、io_write、
io_writev、keyring_available、
keyring_get、keyring_remove、
keyring_set、mem_copy、pty_ioctl、
rsa_pkcs1、str_trim、string_last、
string_pad、string_to、term_raw、
thread_local、x509_subject），
其余为 1 名散名。
