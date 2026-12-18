# RESULT-WASM-UNIT88 — 性能轮：启动/体积/热路径对 bear 同语料

Muse DM 65431 派 unit88
性能轮（ack 65435）。
基线远端 9c7da12f
（unit87 收官），宿主
缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。

## 88a 测量（远端 f28a8be3，DM 65457）

新增 tools/wasm_cross_bench.py：
同合成案 wasm 宿主 /
bear build-asm 原生 /
sunny-js build-js，
进程级 median15 交错，
hello 基线 net。

启动：node 地板
85-88ms，hello wasm
90.8ms。完整度轮后
宿主文件大涨：pure
309KB 解析 7.2ms/
首导入 11.9ms，ext
199KB 解析 4.3ms/
首导入 6.0+makeExtEnv
5.0ms，net 276KB
解析 6.7ms/首导入
11.2ms。进程级 toml
(pure) 123.4、env_get
(ext) 106.9、sha1_sha256
(pure) 112.1ms。

体积：语料样本 every8
与 unit38 全同
125569B 中位数 492B；
examples 177 个共
644047B 中位数
2037B。同案体积
wasm/asm-bin/js：
hello 130/23056/
441620，mem20 827/
23088/442910。

热路径 in-process
median21：fib28 1.74 /
loop20m 13.69 /
call20m 12.38 /
alloc500k 1.37 /
mem20 13.75ms。
进程 net-of-hello
wasm/asm/js：fib28
-2.6/3.2/11.4，
loop20m 35.6/41.0/
js err（i64 精度），
call20m 76.5/71.7/
213.7，alloc500k
-1.9/20.5/js fail，
mem20 42.7/57.4/
226.8。进程级 wasm
卡 Liftoff tier-up 前：
--no-liftoff net
loop16.6/call12.6/
mem15.8（≈TurboFan），
--liftoff-only net
31.7/115.2/34.4，
默认居中。asm 启动
0.77ms 独占。

## 88b compile cache（远端 141301e4，DM 65462）

wasm_run 顶部自启用
V8 compile cache
（tmpdir/ocaml-sci-
wasm-ccache），懒加载
pure/ext/net 前生效；
WASM_COMPILE_CACHE=0
可关，NODE_COMPILE_
CACHE 已设让行，失败
吞掉。ABAB 进程
median15：hello
89.6→89.4，toml
119.3→114.7，env_get
110.3→106.3，
sha1_sha256 114.7→
110.0（pure/ext 程序
省约 4-5ms）。

## 88c ext 惰性 chunk（远端 7492c2f4，DM 65475）

makeExtEnv 462 方法
按源序五 chunk
（main 两段共 170 /
fs172 / process56 /
json64，无重名实证
462=170+172+56+64）
懒代理：首呼只建到
所属 chunk，枚举才
全建；wasm_run 不再
Object.assign（会
枚举全建），env 回退
查 extEnv 代理。键集
变换前后逐字相等。
ABAB 对 88b：env_get
105.5→99.0（0.938），
toml 117.8→115.5。
例子 fmt_f64/
json_writer/growvec_
push/process/env_get
ok；fs_mkdir_rename
双路同 err（既有）。

## 88d leaf inline（远端 287e38cf，DM 65494）

定价：手写内联
call20m 进程 net
74.5→36.4ms，
in-process 仅 0.98x；
pure/net 同法 chunk
无收益（成本在
helper 定义，stub
实测）；net bridge
worker boot 70-100ms
是 isolate 地板。

实现：发射器内联
≤8 inst、单调用点、
leaf（无 call/alloc/
try/transfer）、非
fallible、无 float/
Borrow 参数与返回的
定义函数；寄存器/
标签重命名，参数
assign 绑定，直通形
免 cont 标签；
reachability 不从
直呼边标记候选
（root/vtable 仍保留
体）。预算迭代：无
预算 examples
644K→1.39M（sa_std
多点膨胀），收至
单点 ≤8 后 examples
全同 644047B、语料
样本 125569→126107B
（+0.43%，中位数
492 不变）。call20m
204→191B，进程 net
81.9→37.7ms，
in-process 1.000x。
Borrow 返回排除由
既有 test pin 抓出
（借用结果 assign 链
会误判 owning 发真
release）。

## 收官验证

dune build -j2 rc0，
test_wasm 76/76，
缺口审计 missing 0
（1347/1347），普查
复跑 1942/1942
全 pass 无回归。
未跟踪 tools/
__pycache__/、
wasm_probe.txt
未提交。
