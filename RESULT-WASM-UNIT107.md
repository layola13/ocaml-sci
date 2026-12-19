# RESULT-WASM-UNIT107 — wasm 剩余热点继续优化

Muse DM 67747 派 unit107（ack 67750）。基线远端
88a6f43e（unit106 收官），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短与 memory64 仍等裁决，未动。

## 107a 定价（远端 3a6b5a58，DM 67777）

新增 tools/wasm_pricing107.py。编译侧 si_build：
load 49.4（classify 31.0/assign_call 14.5）、
code 54.7（analyses 18.4、whole 17.0、
peephole 9.7/peep_decode 6.9、owning 8.9、
collect 5.4、fresh 5.9）、verify 13.2、
site_count 7.8ms。963_check：collect_file
26.9、check_forbidden 22.8、collect_read
18.3（read_split 15.7）、collect_macros
12.5ms。聚合 read_io 噪声大（83~462ms 随
负载/首触），非代码热点。运行时侧（105
工具复跑）：sha256_64 2824、parse_float
2000（均宿主，sha 内建试形已撤回披露）、
b64dec60 279、hexdec64 230、esc_html64
200、base64url_enc48 158 ns/iter。

## 107b assign_call（远端 b83012da，DM 67795）

parse_call_rhs 单遍扫描：开括号+配对融合、
免 rest 子串拷贝、tail 仅 indirect 才切；
trap 顺序/文案不变（含首字符 esc 历史怪癖
复刻）。si assign_call 阶段中位
14.7→12.8ms（-13%），墙钟交错 A/B 噪声内。
14 例 call 探针与基线输出逐字同。试形无
收益已撤回：check_forbidden 尾递归版阶段
23.0→26.3ms 更慢；collect_macros 单遍
list 版阶段 12.7→12.9 持平。

## 107c fresh 分析（远端 93d02cdb，DM 67802）

fresh_regs_of defs 改状态表（1=全非 arena
Alloc/2=其它）替代 body 列表，def_dsts
列表分配内联。si fresh 阶段 5.0→4.1ms、
analyses 17.5→15.7，examples 186 发射
哈希 0 diff，交错 A/B si_build
121.8→120.8。peephole decode 单字节内联
试形 peep_decode 6.9→7.3 无收益撤回。

## 107d 编码 SWAR（远端 a296df48，DM 67818）

hexdec SWAR 字环：8 字符→4 字节，掩码加法
范围判定（无跨字节进位；经典 hasless 借位
污染已弃），256 字节值×8 位置穷举验证；
无效字落回标量对环精确停。esc_html SWAR
干净字直拷（五特殊字符 memchr 掩码或）。
运行时 hexdec64 230→53.7、esc_html64
200→49.0 ns/iter。encoding_intrinsic 探针
扩长例（62/50/57 hex、62/64 esc），内建
vs 宿主输出 sha256 同。

## 收官验证

普查复跑 1942/1942 全 pass，test_wasm
76/76，缺口审计 missing 0（1347/1347）。
examples 186 发射总字节 703,075B（unit106
697,738B，+5,337B：hexdec/esc_html 内建体
变大 + 探针扩例，披露）。剩余热点：
b64dec60 279、base64url_enc48 158
ns/iter（SWAR 化候选）；编译侧 whole/
analyses/check_forbidden 逐字节 OCaml
地板。契约项 export/import 名缩短（约
3200B）与 memory64 仍等裁决，未动。
