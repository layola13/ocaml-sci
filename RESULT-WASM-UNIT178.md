# RESULT-WASM-UNIT178 — 自选热点（emit 残余闭包顶层化）

Muse 派 unit178 自选热点定价
（DM 73015，ack 73019；用户令
72911 禁止偷工减料）。基线远端
9c29c83a（unit177 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 178a 定价（远端 1008a71f，DM 73023）

新增 tools/wasm_pricing178.py。
机器更慢，plain 墙中位21：
963_check 106.8 / si_check 106.8 /
si_build 239.6 / 963_build 101.5ms，
相对值可读。profile 中位15：
963 collect_macros 27.9、collect_file
25.7、check_forbidden 15.5；si
classify 37.5（assign_call 14.4）；
si_build whole 25.9、analyses 21.5、
owning 11.9、returns_owning 11.3、
peephole 9.4、site_count 6.9。自选
emit 残余面：rewrite_copies pass +
expand exists、site_count fold +
type 注册走查。

## 178b rewrite/expand 顶层化（远端 23ac4dc2，DM 73024）

rewrite_copies pass 走查顶层化
（rc_pass_walk，原 List.iter 闭包 +
changed/out refs/趟；drop/rename/
dead 判定与 out cons 序逐字同）；
expand inline-site exists 顶层化
（ei_exists，原 List.exists 闭包/
函数，同首命中）。

A/B 漂移披露：si_build 新慢 2.0% /
反序基线慢 2.5% 方向不一致，
结构性消除。

## 178c site_count/type 顶层化（远端 be366efb，DM 73031）

site_count fold 顶层化
（sc_site_walk + sc_count_range，原
List.fold_left 闭包 + for 循环 refs/
可达函数；序、profile 计数、owning
缓存复用、候选分类逐字同）；
type 注册走查顶层化
（ty_register_walk，去 externs @
intrinsics @ defined 追加分配，
注册序逐字同）。

累计 A/B vs 基线：si_build 新慢
0.8% / 反序基线慢 1.2% 方向
不一致，漂移披露。

## 验证

探针 441 例（unit177 的 421 +
rewrite/expand 形 12：self-copy/
chain/dead/release-move between/
release dst/used twice/borrow dead/
loop acc/leaf/extern-only + site/
type 形 8：alloc-release 计数/
fresh loop/unreachable/many funcs/
varied sigs/escaped release）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同。examples186 705,535B
聚合 sha256 d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u178/。
