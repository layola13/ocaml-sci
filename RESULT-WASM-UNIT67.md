# RESULT-WASM-UNIT67 — 完整度续：keyring 四合

Muse DM 64437 派单 unit67
keyring available 2 名 + get 2 名 +
remove 2 名 + set 2 名
（完整度优先续）。
基线头 9392e0ed，普查 1942/1942，
test_wasm 76/76，宿主缺口 174 名。
四族 8 名清，缺口审计 174→166。
先查动态拼名：keyring 四族宿主
此前无任何注册，非单元 58 式
误计，本单元新实现。每族 2 名 =
dispatch 名 + interp C stub 名
（*_c，lib/keyring_stubs.c 的
OCaml C 原语名，interp 直呼
unknown extern 已实证）；宿主按
C helper 语义注册 SA 形投影
（跳 OCaml 校验层），同 unit64a
pty winsize get/set 先例。
小节序按依赖调整：available →
set → get → remove，每族一节推。

后端：interp dlopen libsecret-1
（SA_KEYRING_LIB 覆盖，schema
org.sa.std.Keyring、attr key，
secret_password_*_sync）。node
无 FFI，wasm 宿主骑 bridge
worker 内常驻 python3 ctypes
helper（tools/wasm_net_bridge.mjs，
同 udgram 先例）dlopen 同一
库、同一 schema/attr/状态码
（0 ok、3 缺席、5 nomem、
6 io、8 缺库、1 invalid、
9 截断）；常驻保假 libsecret
夹具内存 map 跨呼状态，同
interp 进程内语义。库路径每呼
按 SA_KEYRING_LIB 环境归一
（空→libsecret-1.so.0），路径
变化 helper 重载，同 interp
ensure_secret。披露：宿主
keyring 依赖 python3+ctypes，
缺失时 available=0/状态 8
（缺库语义）；真实 libsecret
在场时走真后端，与 interp
同库同形。对拍用假 libsecret
夹具（同 test_sci 内置版，
/tmp 编译注入 SA_KEYRING_LIB，
不碰真实 keyring）+ 缺库
双环境，期望按 available
分支。

## 67a available（远端 3afcfab6，DM 64474）

sa_keyring_available 入 ext
宿主（经 bridge helper 探库：
dlopen + 五符号齐才 1，g_error_free/
g_free 缺时 libglib 兜底，
镜像 keyring_stubs.c）；
available_c 同投影。
examples/keyring_available.sa
2 检查三环境双路 ok（假库
双路 rc=1、缺库 rc=0、
SA_KEYRING_LIB 空 rc=0）；
available_c wasm-only rc=1。
缺口 174→172。

## 67b set（远端 eb97edc6，DM 64484）

sa_keyring_set 入 ext：检查序
镜像 interp（key/secret null
或 key_len 0→1 探库前、缺库
→8、null collection 非零长
→5、col_len 0 为 "default"、
负长读空——空 key/空
collection/空 secret 照存）；
store err→6、ok→0。set_c
投影 collection 字面、无
校验层。examples/keyring_set.sa
14 检查双环境双路 ok（假库
session/default/badcol 6/
boom 6/null 序/负长，缺库
8 形）；set_c wasm-only 假库
0/0/6、缺库 8/8/8。
缺口 172→170。

## 67c get（远端 457fc26a，DM 64487）

sa_keyring_get 入 ext：out_len
null→1、out_len 先清零（坏
ptr 崩溃镜像）、key null/len
0→1、lookup 状态透传（3
缺席/6 io/8 缺库）、out_len
存后 cap→9（cap 无符号，
负 cap 通过）、out null→1
（cap 检后）。get_c 投影跳
key 校验。examples/keyring_get.sa
34 检查双环境双路 ok（假库
secret 全字节/miss 3/boom 6/
cap3 9/cap6/负 cap/out null
序/空 secret/负 key_len 读
空 key 3，缺库 8 形）；
get_c wasm-only ok。
缺口 170→168。

## 67d remove（远端 932c1543，DM 64491）

sa_keyring_remove 入 ext：
key null/len 0→1 探库前，
clear 状态透传（0 已删/3
缺席/6 io/8 缺库），负
key_len 读空 key。remove_c
投影跳校验。
examples/keyring_remove.sa
11 检查双环境双路 ok（假库
删/再删 3/miss 3/boom 6/
空 key 删，缺库 8 形）；
remove_c wasm-only ok。
缺口 168→166，四族清零。

## 验证

dune build -j2 rc0，test_wasm
76/76，普查复跑 1942/1942 全
pass（3m45s）无回归。契约项未动。
披露：*_c 投影为宿主定义
SA 形（interp 无 dispatch
臂）；keyring 后端依赖
python3+ctypes（见上）；句柄/
ptr 既有口径延续。剩余缺口
166 名：2 名族 18 个
（env_current/fmt_f64/
fs_create/fs_make/fs_read/
fs_set/idmap_get/idmap_set/
io_write/io_writev/mem_copy/
pty_ioctl/str_trim/string_last/
string_pad/string_to/term_raw/
thread_local）+ 1 名族 130。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。
