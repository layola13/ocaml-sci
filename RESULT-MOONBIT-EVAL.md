# RESULT-MOONBIT-EVAL — MoonBit core 对 wasm 线借鉴评估

Muse DM 63355 转用户令评估 moonbitlang/core。
对象：浅克隆 HEAD 8b563c6（2026-12-18），Apache-2.0，
约 1726 个 .mbt / 39.7 万行（含测试）。三路只读
调研：文本/JSON、集合/builtin、crypto/async/压缩；
跳过 _test/_bench，算法体多为结构级阅读（见文末
未读清单）。本线基线：xiaohuoche-wasm 头 287e9d28，
普查 1942/1942，宿主缺口 456 名。

## 总判断

**没有可直接应用的代码借鉴；有若干未来缺口单元
的设计参照。** 三个结构性原因：

1. 宿主 extern 语义字节级镜像 interp，MoonBit 的
   语义选择（JSON 孤代理报错、Number 一律 Double+
   repr 保真、base64 查 pad bits、trim 默认集仅
   4 空白、case 仅 ASCII）只能当核对清单逐项对
   interp，不能默认采纳。
2. 宿主是 Node v24：crypto（OpenSSL）、zlib、
   Buffer、TextDecoder、Number.toString/parseFloat、
   Map/Set、Array.sort、BigInt、URL、path 已覆盖
   MoonBit 纯实现的大部分对应物；MoonBit 自己的
   JS 后端对这些也是直接委托宿主（Ryu 一行
   `number.toString()`、bigint 委托 JS BigInt、
   utf8 委托 TextDecoder、find 委托 indexOf），
   与本线现有路线同构，等于第三方验证了现路线。
3. 缺口大族在 MoonBit core 无对应包：dtls 11、
   mysql ~25、pg ~15、toml 22、yaml 23、time_get 8
   （仅 env.now 毫秒）、pty ~10、term_epoll 4、
   ecdsa_p256、rsa、bcrypt、x509 解析、thread_local
   均缺席（ls+grep 确认）。async/tls 是 OpenSSL/
   SChannel FFI（同本线 node/OpenSSL 路线），
   websocket/http 是纯协议帧处理。

## 可借鉴（未来单元的设计参照，已标注落点）

- **sa_regex_*（20 名）**：MoonBit 有完整引擎
  （string/bytes 两套，tagged NFA→lazy DFA，
  leftmost-first，约 5.9k 行非测试），但语法是
  POSIX 类、无 \d\s\w、`.` 含换行，且无回溯/
  反向引用；interp 是递归回溯 VM（split/jmp/
  save/backref，200 万步帽，lib/interp.ml
  rx_exec）。语义不同，引擎不可移植；仅
  leftmost-first、空匹配步进、split/replace
  边界处理可作对照。宿主实现仍须按 interp
  回溯语义自研（Node RegExp 语法接近但步帽/
  错误码须镜像）。
- **sa_fs_watch（6 名）**：async/fs/watch.mbt
  （824 行）"后端只标脏、树快照 diff 出
  Modify/Create/Remove/Rename 事件批 + debounce"
  归一化设计，Node fs.watch 事件语义对不齐
  interp 时的现成方案。
- **sa_pem_decode（1 名）**：encoding/pem
  （440 行）与缺口最对位：多块、块外垃圾容忍、
  label RFC 7468 校验、嵌套 BEGIN 报错、
  256 字节 LUT 单遍 base64 体解、查 pad bits。
  Node 无 PEM 块解析；实现层可借 LUT 解法，
  语义分歧点（多块/单块、1421 头、pad 严格）
  逐项对 interp。
- **sa_b64dec*/sa_base64url_*/sa_hexdec*（6 名）**：
  MoonBit 标量版严格规则清单（pad bits 为零、
  字母表互斥、padding 后尾随、奇数 hex 报错）
  作核对表——Node Buffer 是宽松语义，直用可能
  字节级不一致。
- **sa_esc_html（1 名）**：5 字符集
  `& ' < > "`→`&amp; &#39; &lt; &gt; &#34;`
  （数字实体，同 Go EscapeString，非 &quot;），
  逐字对 interp。
- **sa_bytes_buffer/io_buffer/growvec（约 19 名）**：
  增长三件套（2 倍、最小 8、溢出回退精确值、
  grow 冷路径分离、定长写先预留）+ capacity
  hint=含初始元素总条数语义 + release_unused
  与 shrink_to_fit 分离（只清闲置槽不重分配，
  与 must-owning provenance 粒度契合）。
- **sa_idmap_*/idset_*（约 15 名）**：若将来从
  宿主挪进 wasm 线性内存减跨界调用，Robin Hood
  开放寻址 + PSL + backward-shift 无墓碑删除 +
  缓存 hash + 只在新插入时 grow 是紧凑现成
  设计（Entry 须改 SoA 内联槽）；在 JS 宿主侧
  重实现则不如原生 Map。整数 key 须先 avalanche
  打散（顺序 id + mask 取低位）。
- **sa_string_index（5 名）**：two-anchor 预过滤
  + 失败过密切 KMP/Rabin-Karp 的结构；以及
  Node 相关警告：V8 indexOf 的 Boyer-Moore 表
  只取模式末 250 code unit，长 needle 可构造
  二次方（builtin/string_find_js.mbt 注释，
  阈值 250）。本线现有 indexOf 用法 needle 均
  短（multipart delim 有界），无现存暴露。
- **sa_json_array/scanner/stream/as（20 名）**：
  MoonBit 无流式/扫描器 API（整串 parse），
  形状须按 interp 自行设计；可借实现层三件：
  词法状态机同时校验文法+定位首个非法字符、
  无转义字符串切片物化、深度阈值切换显式栈
  （本线 parseJson 已按 interp 深度帽 128，
  无栈溢出面）。lexbuf 分块骨架（chunk 不
  重建、捕获时才拼、retention 界定可丢弃
  前缀）仅当 scanner 确为增量喂入时参考。
- **netx reactor / 宿主桥语义**：async 取消模型
  （粘性取消、catch 抓不到、protect_from_cancel、
  nocancel 类型标注）+ TaskGroup 无孤儿保证
  （allow_failure/no_wait 两维）+ io 的
  peek/read_exactly 组合子抽象，是语义设计
  模板；事件循环本体在运行时 C 侧，无实现可借。
- **差分/属性测试**：quickcheck（Arbitrary+
  Shrink、false 与 raise 反例分别收缩、seed
  确定性复现）可作 census 之外属性 harness
  蓝本；bench/test 的 snapshot + keep 防优化
  小而完整。属流程参照，非代码。
- **intrinsics 绑定**：`#intrinsic`+参考函数体
  双层（intrinsic 是优化而非语义来源）值得
  记：host extern 若同时有 wasm 侧参考实现，
  trimming 可从剪 import 升级为可降级内联，
  参考体即差分 oracle。他们无能力分组元数据，
  本线按族开关需自加 family/purity 标注。

## 不适用（明确排除）

- crypto 全部纯实现（约 12k 行：aes bitsliced/
  vpaes、ed25519、x25519、sha 家族、hmac/hkdf/
  pbkdf2、subtle）：Node OpenSSL 全覆盖；
  ecdh 仅 X25519，无 RSA/ECDSA/bcrypt/x509。
- compress 全部（flate 约 7.9k 行含 Optimal
  解析、gzip/zlib）：Node zlib 覆盖；仅当压缩
  输出须与 interp 逐字节一致时 relevant，
  裁决仍在 interp。
- Ryu/Eisel-Lemire/Decimal（约 2.2k 行）：
  Node Number 已是正确舍入最短表示；无
  printf 式 fmt 可借。
- 全部 v128 SIMD 路径与 simd 包（262 函数含
  relaxed-simd）：宿主是 JS 跑不了；va_*/v128
  本线按 interp loud-reject 对齐，现零价值，
  仅作将来放开的指令清单。
- 持久化集合（HAMT/RRB/weight-balanced）：
  语义无需求，且结构共享与 bump+free-list
  must-owning provenance 冲突（多所有者）。
- AVL sorted_map/set、Iter 闭包链、View
  valtype 三元组原样搬、TimSort：无落点或
  与 i64 值模型/dispatch-loop 形态相悖；
  只借 size_hint 传播思想。
- 随机 hash 种子：与差分确定性冲突（他们
  wasm 目标种子亦恒 0）。
- UTF-16 字符串偏移语义：与 JS 同构是利好，
  但 interp 为字节语义，整体不可借。
- math（fdlibm/musl 移植）/random（ChaCha8/
  PCG）：Node Math/crypto 已有；仅当 interp
  指定同算法时有对照价值（未核实）。
- 错误模型（类型化效应 raise E + 取消为第三
  信号）：与本线 fallible try 多值返回是不同
  路线，签名显式错误这一共同点已具备。
- mime/path/argparse/csv/percent/base32/env：
  缺口无对应或 Node 已覆盖。

## 应用结论

本评估不产生代码改动：可借鉴项全部落在未来
缺口单元（regex/fs_watch/pem/base64/hex/
esc_html/buffer/growvec/idmap/string_index/
json scanner）的实现参照，已在上文逐项标注
落点与语义核对点；现存宿主代码经核查无对应
暴露（indexOf needle 有界、parseJson 深度帽
已镜像 interp、sa_num_*_checked 为 i64 检算
非 bigint）。克隆留 ~/workspace/moonbit-core
（只读参照，不入仓）。许可 Apache-2.0：将来
若借算法结构，在对应 RESULT 注明出处即可，
不搬代码。

未读/抽读（诚实标注）：全部 _test/_bench；
crypto/compress 算法体为 API+结构级阅读；
async event_loop/scheduler 实现、tls wasm/
schannel 细部；json from/to_json 派生层；
builtin array.mbt/iterator.mbt/view 方法体
抽读；regex dfa/nfa 内部结构级；argparse/
mime/csv/percent/base32 签名级。结论置信度：
缺席类判断（ls/grep）高；语义对照类中
（未逐项核 interp）；算法内部未审。
