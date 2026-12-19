# RESULT-WASM-UNIT108 — 编译速度：963 forbidden 专项

Muse DM 67849 派 unit108（ack 67853）。基线远端
b18a616a（unit107 收官），普查 1942/1942，
test_wasm 76/76，缺口 0。契约项 export/import
名缩短与 memory64 仍等裁决，未动。ococ 线
未动。

## 108a 定价（远端 b4b7062e，DM 67869）

新增 tools/wasm_pricing108.py + SA_PROFILE
构成计数（lines/skip/scan_bytes）。
963_check check_forbidden 中位 23.1ms：
lines=49767、skip=8519（17%）、
scan_bytes=2068834，11.2ns/字节；
si_check 6.5ms/425051B=15.3ns/字节；
examples186 聚合 32.7ms/2.17MB=
15.1ns/字节。构成（sa_std 近似）：引号/
花括号/点/斜杠行均 <1%，绝大多数干净
字节走全双引号状态机（每字节 tuple 分配
+ 多 ref 解引用 + 闭包谓词）。107b 尾递归
全状态机试形（23.0→26.3 更慢）未重试。

## 108b 干净段快速环（远端 f829538c，DM 67881）

256 字节类表 + unsafe_get；无引号/反斜杠
的干净段走最小环（ident run 关键字/链
lookahead、花括号停、// 注释停、prev_ident
跟踪），首个引号/反斜杠落回原双引号状态
机携 kw/chain/prev_ident 续扫；全机 strip
状态更新去 tuple。阶段中位：963
23.1→7.3ms（11.2→3.5ns/字节）、si
6.5→1.5ms、examples186 聚合
32.7→9.2ms。交错 A/B 墙钟中位21：
963_check 72.2→55.6ms、si_check
55.5→52.0ms。语义差分 1747 例（47 手工
探针 + 1500 随机行 + 200 多行，基线 vs
新二进制 stdout/stderr/rc）0 diff，报错
文案/顺序/位置逐字同。

## 108c collect_macros（远端 1e03a2a9，DM 67895）

定价：963 macros=4725、body=32608、
dup=0，阶段 ~13.5ms；热点是 opener
字符串 churn（trim/sub/Buffer 逗号替换/
split_ws/strip_macro_param 逐宏）+ 每
'[' 行 trim 分配 + Array.of_list。优化：
opener span 直解（等价 trim/逗号转空格/
split_ws/strip 顺序，含 \012 边界）、
bracket 判定免 trim（bracket_starts_word/
trimmed_eq）、list 直走、body 非 '[' 行
单检。阶段 13.5→~10.3ms（噪声
9.1–12.8）。29 例宏探针（嵌套/未终止/
重复/参数怪形/边界）基线 vs 新 0 diff。
交错 A/B 963_check 72.9→53.3ms
（108b+c 合计）。

## 收官验证

examples186 发射总字节 703,075B，基线 vs
新聚合哈希同（237b89c89ff64b8a），0 diff。
test_wasm 76/76，缺口审计 missing 0
（1347/1347）。普查复跑 1942/1942 全
pass。剩余编译热点：collect_file
（read_io/resolve）、collect_macros
~10ms 地板（4725 宏注册 + body cons/rev）、
si code analyses/whole。契约项
export/import 名缩短（约 3200B）与
memory64 仍等裁决，未动。
