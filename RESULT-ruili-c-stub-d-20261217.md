# RESULT ruili-c D 类常量 JSON/buffer 面盘点 (2026-12-17)

基线：`ruili-c` 头 `e4f74cc0a475d67640e3eaeac9138bc49f6a8d3e`，本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace。全量基线 545 passed; 1 failed（tls
mtls 预存 flaky）。本段只盘点 + 探针钉现状，不扩面；扩面形态
报 muse 裁定。A 类已扩面完工，C 类 muse 裁定不镜像，B 类排序
待裁定。

提交链：checkpoint `b55cbe8`（6 探针入 test_sci）→ 本 RESULT。

D 类 9 名出处：stub-pure 段分类表
（`~/workspace/ocaml-sci-tmp/stubfreq/categories.json`），prog 和
9、calls 9 与登记一致（动态口径 stub_surface 68 + match_stub
20 例），实际出自 4 个语料程序（h2pure / http2settings /
quic probe / tls_only，后者 match_stub）。单名全 1 prog/1 call，
价值不在热度，在 buffer 句柄族耦合与能力宣称面。

## D 类清单（9 名）

生产者 5 名同走 interp.ml:15047 常量臂：out null 返 -22；否则
先清 out 槽（u64 0），常量文本进 probe_buffers 表（fam 标签 +
文本），句柄写 out，返 0。句柄取 fs_next（初值 1000000，全表
共用单调递增、永不复用）。packed 1 名是纯变换，buffer 读数
3 名是族标签校验的表读数。

| 名 | prog | calls | 解释器语义要点（手工 sa run 核实） |
|---|---|---|---|
| sa_std_http2_constants_json | 1 | 1 | fam=http2，常量 651B（NGHTTP2 帧/标志/默认值）；r=0 句柄 1000000 len=651 |
| sa_std_http2_status_json | 1 | 1 | fam=http2，常量 260B，含 supported:true/backend:libnghttp2/protocolMachine:true/exports 清单 |
| sa_std_http2_get_default_settings_json | 1 | 1 | fam=http2，常量 201B 默认 settings JSON |
| sa_std_http2_get_packed_settings | 1 | 1 | settings JSON→6B/条打包（id u16 BE + value u32 BE）；{"headerTableSize":4096,"enablePush":true}→r=0 len=12；{}→len=0 句柄照发；坏 JSON→r=-22 且 out 清零；out null→-22；json null/空→按 "" 解析失败 -22；customSettings≤10 条、标准 id 跳过、数值域逐键校验 |
| sa_std_quic_capabilities_json | 1 | 1 | fam=quic，常量 237B，supported:false + 缺库 reason |
| sa_std_tls_server_status_json | 1 | 1 | fam=tls_server，Tls_server.status_json() 常量 88B，supported:true/backend:native-ocaml（非动态，stub-pure 登记「动态文本」不成立，函数体是字面量） |
| sa_std_http2_buffer_data | 1 | 1 | fam=http2 命中返 intern_text 指针（同文本同指针、free 后仍在）；未命中/跨族返 null |
| sa_std_http2_buffer_len | 1 | 1 | fam=http2 命中返文本长；未命中/跨族/已 free 返 0（手工核：free 后 len=0，quic 句柄经 http2 读 len=0/data=null） |
| sa_std_quic_buffer_len | 1 | 1 | fam=quic 命中返文本长；未命中/跨族/已 free 返 0，语义同 http2_buffer_len |

D 类 9 名 = 生产者 6（含 packed）+ 读数 3（http2 data/len、
quic len），无任何 free 名被语料调到；同族邻名
http2_buffer_free/quic_buffer_free/tls_server_buffer_* 等
见下节，扩面必须连带 free，否则句柄无释放口。

## 与 buffer 族的耦合（句柄表/所有权/释放）

解释器有两张互不相通的 buffer 表：

- fmt_buffers（sa_fmt_* 生产，next_fmt 初值 1）：既有 core
  三名 sa_fmt_buffer_data/len/free 已扩面，C 侧 sa_fmt 表
  （句柄 1 起、append-only、free 清槽返 0、无效 data=null/
  len=0/free=0）与解释器同构（pointer identity 残差已登记）。
- probe_buffers（D 类生产，fs_next 初值 1000000）：值带 fam
  标签，data/len/free 三臂各覆盖 8 族（quic/dtls/tls_server/
  http2/ws_client/tls_client/tls_shaped/ssh），读数先验 fam，
  跨族与不存在同返 null/0，free 跨族/不存在返 -22（ssh_free
  单独一臂返 2、h=0 也不例外）。fs_next 还与 json/fs 等多张
  句柄表共用计数器，句柄值本身可观测（首个 1000000，中间
  夹其他表分配会跳号）。

生产者邻名（同一常量臂、语料未调到）：quic_constants_json、
http3_constants_json（fam=quic）、dtls_status_json、
tls_client_status_json、http2_sensitive_headers、
ws_client_status_json，及 nghttp2_version_json（恒 -22 清槽，
无文本）；packed 邻名 get_unpacked_settings_json（6B/条→JSON，
纯变换）；buffer 三臂其余 21 名（8 族×3 减 D 类 3 名），其中
tls_server_buffer_len/free、ssh_buffer_data/len 已被语料调到
归 F 类。probe_buffers 的其他生产者（http2 handshake/client
request、ssh exec、ws payload、tls shaped 等）全在 F 类，
C 侧仍 weak stub，不产句柄。

所有权口径：句柄是普通 u64 值，无 referee 所有权跟踪（声明
多为 h: u64，free 有 ^buffer 与 h: u64 两种声明形态并存于
语料）；释放靠程序自觉调同族 free，不调则表项常驻（解释器
文本本就常驻，C 镜像须 malloc 拷贝，不 free 即泄漏，与
sa_fmt 表同口径）。data 指针解释器是 intern 缓存（同文本
同指针、写穿可见、free 后不失效），C 拷贝指针每句柄独立、
free 后悬空——与 fmt pointer identity 同一残差类。

## 镜像成本

- 常量生产者 6 名：文本合计约 1.4KB 字面量 + 共用
  probe 表 helper（fam 标签 + 文本拷贝 + 句柄计数器，
  估 80–120 行 C）。邻名 6 名同臂顺带约 +0.6KB 文本。
- buffer 三臂：与 helper 同体，8 族×3 名全扩只是 fam
  枚举 + 转发，边际近零；只扩 D 类 3 名则 quic/http2
  句柄无 free 口、tls_server 句柄（status 生产）无任何
  读数口（tls_server_buffer_data/len 是 F 类邻名），
  族面残缺。
- packed_settings：settings 校验/打包逻辑 interp 约 90 行，
  但依赖 json_parse_document（约 227 行通用 JSON 解析，
  数字分 i64/f64 两型、customSettings 对象序、重复键
  assoc 首现等语义都在解析器里）。C 镜像估 300–500 行
  （只写 settings 专用解析可省，但转义/数字/重复键差异
  面须逐项差分钉）。unpacked 邻名约 60 行，无解析依赖。
- 与既有 core buffer 三名衔接：不能复用 sa_fmt 表——
  句柄基数（1 vs 1000000）、跨表可读（fmt 句柄经
  http2_buffer_len 读到长度，解释器 0；反之亦然）、
  跨族 free 成功（解释器 -22）、double-free 返 0
  （解释器 -22）四处可观测分叉。须新建 probe 表
  （sa_probe_* helper，SA_CORE_LINK 定义同 core 族），
  与 sa_fmt 表并存；partial override 残差同 core-link
  段登记（runtime 只覆盖生产者或只覆盖读数，句柄语义
  分裂，无链接期强制）。

## 能力宣称面（裁定项，与 C 类同维）

status/capabilities 文本是能力宣称：http2_status 宣称
supported:true + libnghttp2 后端 + exports 清单，
tls_server_status 宣称 supported:true + native-ocaml，
quic_capabilities 宣称 supported:false（与 C 侧 stub 现实
反而一致）。C 类能力探针 muse 已裁定不镜像；D 类若整族
镜像，等于在 C 程序里宣称 http2/tls_server 能力而其
client_request/handshake/session 等 F 类面仍是 weak stub。
constants/default_settings/sensitive_headers 是纯数据、
packed/unpacked 是纯变换，无宣称问题。建议切分见下。

## 哨兵碰撞风险

- 生产者 i32：解释器码集 {0,-22}，哨兵 -1 不碰撞，查 r
  即知失败。风险在 out 槽不动（解释器先清槽，stub 保留
  预置/陈旧句柄）：程序忽略 r 时拿陈旧句柄读 buffer，
  stub 读数返 0/null，静默空文本；陈旧句柄若恰是先前
  真句柄（runtime 覆盖场景）则读到旧文本。
- buffer_len u64 哨兵 0 与无效/跨族/空文本 len 全碰撞，
  不可区分 stub 与空结果，静默。
- buffer_data ptr 哨兵 null 与无效句柄碰撞；不查 null
  直接解引用段错误（诊断在先，非静默）。
- packed 同生产者口径（-1 不碰撞，out 不动）。

## 探针（钉现状，非扩面）

新增 6 例 emit_c 探针覆盖 9 名，解释器值手工 sa run 核实
（见上表），生成 C 全 weak stub：stub_d_http2_constants /
stub_d_http2_status_buffer（status+len+data 三名）/
stub_d_http2_default_settings / stub_d_http2_packed_settings /
stub_d_quic_capabilities（+quic_buffer_len）/
stub_d_tls_server_status。生产者 r=-1 且 out 槽不动
（预置 77，和 76），buffer_len 哨兵 0，buffer_data null。

## 读数

全量 **552 passed; 0 failed; 0 skipped**（545 基线 + 6 新
探针全 ok，tls mtls 本轮通过），无新失败名。本段无实现改动，
探针即钉现状。

## 扩面形态建议（报 muse 裁定）

1. **切分先行**：纯数据/变换面（constants、default
   settings、sensitive_headers 邻名、packed/unpacked）
   与能力宣称面（http2_status、tls_server_status、
   quic_capabilities 及 status 邻名）分开裁定；后者与
   C 类同口径，建议不镜像或改文本（改文本即偏离解释器
   逐字镜像，须 muse 明示）。
2. **整族一段**：若扩，probe 表 helper + buffer 三臂
   8 族 24 名 + 批准的生产者一次做完（估 C 200–300 行
   + 文本），不单扩 D 类 9 名——否则句柄无 free 口、
   tls 句柄无读数口，族面残缺且 partial override
   分裂面更大。ssh_free 返 2 的异例照抄。
3. **packed 单独一段**：JSON 解析镜像成本与差分面独立，
   估 300–500 行，建议排在 probe 表段之后、或与 B 类
   DER 段合并评估（同为解析面）。
4. 句柄基数照抄 1000000 起、append-only 不复用；
   fs_next 跨表跳号不镜像（C 侧其他表句柄基数各异，
   跳号序列不可复现，登记为可观测残差）。

## 残差

- D 类扩面未做，切分与整族口径待 muse 裁定。
- stub-pure 登记 tls_server_status_json 为动态文本，
  实为字面量常量，本段更正。
- data 指针 identity（intern 同文本同指针/free 后存活）
  与 C 拷贝分叉，同 fmt 残差类。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变。

代推请求：请 muse 代推分支 `ruili-c` 本头并 ls-remote 回读
（fine token ref API 不能上传对象，未自行推送）。
