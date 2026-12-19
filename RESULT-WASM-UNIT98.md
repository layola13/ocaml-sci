# RESULT-WASM-UNIT98 — 运行时热点（host extern 面）

Muse DM 66837 派 unit98（ack 66850）。基线远端 06d3940f
（unit97 收官），宿主缺口 0（1347/1347），普查 1942/1942，
test_wasm 76/76。契约项 export/import 名缩短与 memory64
仍等裁决，未动。

## 98a 定价（远端 22552ad0，DM 66877）

新增 tools/wasm_runtime_bench.py：host extern 形状
5M-iter 环骨架，process net of hello 口径；另含按宿主面
的 startup。call/hot 复跑与 unit91/92 一致（indirect
1.61、guard_two 1.91、alloc_rel 2.91、divmod 10.14
ns/iter）。语料审计：extern_call=11845 是真面
（mul_const=16/div_const=2，强度削减低值）。
host 定价 delta vs base（2.27 ns/iter）：平凡 getter
+12.7–13.4ns（JS 边界地板）；num_add_checked +38.1；
纯 str_is_ascii16 +340.7、starts_with +527.6、
eq_ignore16 +567.8、mfind_u8_64 +712.0；
fmt_i64_into +885.0。startup：hello 89.3ms 地板，
toml +25.8、env_get +14.6、sha1_sha256 +17.4、
std_net_misc +99.1ms。

根因：env Proxy 懒分发 wrapper 即 wasm 绑定的 import，
每次纯/ext/net extern 调用重跑巨型 PURE_NAME/NET_NAME
正则 + 表查找。

## 98b wrapper 自缓存（远端 2051d3e0，DM 66898）

wrapper 在闭包内缓存已解析函数（正则路由只跑一次；
已核无名字被两个宿主文件重复定义，缓存不会遮蔽后来的
Object.assign）。ns/iter：is_ascii16 343→251、
starts 530→454、eq_ignore 570→476、mfind64 714→621、
fmt_into 887→539。

## 98c 缓存内存视图（远端 d1252658，DM 66908）

memU8()/memDV() 按 buffer 身份缓存整内存视图（仅
memory.grow 时重建）；memView 零拷贝 Buffer 视图只给
已审计的只读即时消费者（保留/变更调用者仍走 memBytes
拷贝语义）。store/load U64/U32、writeMem/hostAlloc/
writeOut 改走缓存视图；pure suBytes（29 调用者全只读
即时）改 memView；suI63 快路径。ns/iter：
is_ascii16 251→175、starts 454→289、eq_ignore
476→311、mfind64 621→486、fmt_into 539→393。

## 98d 直读扫描 + 数字直写（远端 4a4e5246，DM 66919）

pure 热族改 suSpan 直读缓存 u8 偏移环（校验语义同
suBytes；mfind 负 needle 读空→0 对齐）；fmt
i64/u64_into 数字直写 memU8（尾语义同 fmtIntoBytes，
OOB 预校验无部分写）。ns/iter：is_ascii16 175→126、
starts 289→188、eq_ignore 311→245、mfind64
486→373、fmt_into 393→280。JS 宿主体 ~10ns/B 是地板
（--no-liftoff/--liftoff-only 同量级）。

## 98e 纯 extern 内建（远端 9114f46b，DM 66959）

发射器把精确签名匹配的纯 extern 发射为 defined wasm
体而非 env import：host_is_bun、io_stdin/stdout/stderr、
str_is_ascii、string_starts_with/ends_with、
str_eq_ignore_ascii_case、mfind_u8、fmt_i64_into/
u64_into。异签名同名仍走 import；SA_WASM_INTRINSICS=0
可关做对拍；宿主实现保留（缺口审计不变）。
语义镜像宿主：suI63 截断、null/OOB span、负长钳 0、
fmt 尾序（全长先存、copy min(cap,len)、OOB out 预校验
无部分写；宿主抛 RangeError 处 wasm trap，披露）。
ns/iter：is_ascii16 126→13.6、starts 188→9.0、
eq_ignore 245→38.1、mfind64 373→61.7、fmt_into
280→39.5、host_is_bun/io_stdout ~15→3.3/4.0。
体积：examples 180 总 +1632B/+0.25%（8 个变化；
io 类反而变小；单内建体 100–370B 换 import 条目）。
num_checked 未内建：溢出 panic 9001 需新宿主名或 trap
语义变更，等裁决。last_errno 有宿主状态，不内建。

## 收官

普查复跑 1942/1942 全 pass，test_wasm 76/76，
缺口审计 missing 0（1347/1347）。契约项
export/import 名缩短（~3200B）与 memory64 仍等
Muse 裁决，未动；num_checked 内建的 panic 路径
一并等裁决。
