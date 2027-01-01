# rust2rattle 求助文档（2027-01-01）

> 用途：交给其他人接手完成剩余项。现状、证据、约束、求助点都在本文；
> 细节以仓内文档为准，本文不重复造轮子，只给入口与口径。

## 1. 一句话现状

Rust → Rattle 转换器（OCaml 实现）已把验收引擎 symplect3d
转换并用 `rattle --unproved` + 预编译 std `.rti` 编译运行通，
全程无 rustc。**完全通只差最后一项：PNG 的 DEFLATE 载荷与
原版 png crate（fdeflate）逐字节对齐。** 该项已按用户令暂停，
现求助他人完成（或裁定像素等价即达标）。

## 2. 仓库 / 分支 / 入口

- 仓库：`layola13/ocaml-sci`（https://github.com/layola13/ocaml-sci）
- 分支：`rust2rattle`，本文基线头
  `649f0dcd3b18084d4891ef3f454caf6ca42932f9`
  （Rust 语法批 2：async/unsafe/patterns/control/decl/paths
  探针 90、91、96–99；父 `0a89d76` 批 1：生命周期/GAT/derive/
  macro_rules/字面量/运算符 trait 探针 92–95、100、101；
  再父 `6153b35` 第三方 link 路线、png DEFLATE link 系统 zlib）
- 转换器：`lib/rust2rattle/`（入口说明 `lib/rust2rattle/README.md`，
  设计 `docs/rust2rattle-design.md`）
- 组装脚本：`lib/rust2rattle/assemble.sh`
  （多 crate `.rti` 五件套：垫片 → lib → bin，
  `rattle build --unproved` + 预编译 std，无 rustc、禁止证明）
- 组装方案与验收记录：`docs/rust2rattle-assembly.md`
  （§6 组装清零、§7 hash 稳定性/PNG 像素自检/字节等价评估、
  全命令面验收）
- 第三方 link 路线与实测：`docs/rust2rattle-thirdparty-link.md`
- 验收引擎：https://github.com/tuzuminami/symplect3d/
  （src 70 文件；转换 66/70，剩 4 为排除面：gpu/wgpu、
  include_str/bytes、test 面）

## 3. 已通证据（口径如实，勿扩大宣称）

- **整程序**：lib 五件套 interface/codegen-interface/bodies/
  export/object 全通（bodies 错误 274→0）；bin build 通
  （129→0，产物约 1.6MB，link zlib 后 1,780,944B，
  `ldd` = libc + libz）。
- **命令面 7/8 exit 0**：info / list-scenes / render / verify /
  audio / benchmark / autotune 全通；parity（及 render --gpu）
  在默认构建（无 wgpu feature）如实 exit 2，与原版默认构建同形。
  info 报 Worker threads=1（rayon 串行垫片如实上报）。
- **探针 42/42 PASS**：旧探针 30/30 + 新探针 90–101 共 12/12
  （async、unsafe、生命周期、GAT/泛型、derive Eq/Hash/Ord、
  macro_rules 深面、模式、控制流、声明、路径/use、字面量、
  运算符 trait），含负探针响亮拒。跑法：
  `RATTLE=<rattle 二进制> RATTLE_STD_PREBUILT=<预编译 std 目录> sh lib/rust2rattle/probes/run_probes.sh`
- **渲染自洽**：64×36 两场景 render exit 0，geo_hash
  sunset=`1e8ebb1c70963b02`、snow=`98f24a3cbbe1c627`，
  两轮重跑 hash 与四图 PNG 逐字节稳定；PNG 独立解码 +
  逐 chunk CRC 全过，像素非黑、两场景确异、clay 灰度形。
- **glam 比特审计**：8 项 7 修 1 等价（normalize/dot 序/
  sin_cos/orthonormal/inverse/mul_vec3/NaN 形/
  is_normalized 阈值），见 `lib/rust2rattle/shims/GLAM-CENSUS.md`。

## 4. 剩余项：DEFLATE 字节对齐（求助主体）

### 4.1 现在是什么形

- png 垫片 `lib/rust2rattle/shims/png.rt` 保留 chunk 布局、
  逐行过滤、CRC（与 png crate 同形）；DEFLATE 本体经单点
  C shim `lib/rust2rattle/shims/png_zlib_shim.c`
  （`r2r_png_zlib_deflate`）link 系统 zlib，level 1
  （`Z_BEST_SPEED`，对应 png `Compression::Fast` 快档）；
  默认过滤已改 Sub，与 png crate 默认
  （`FilterType::Sub` + NonAdaptive）同形，hdr 显式 Paeth 不变。
- 响亮报错不假成功：zlib 失败/容量不足 → `EncodingError`，
  无 stored 回退；Adaptive 过滤、sub-byte 深度、Indexed
  颜色在 `finish()` 响亮拒。

### 4.2 与原版差在哪

- 原版 Cargo.lock 锁 png 0.17.16（依赖 fdeflate 0.3.7 +
  flate2 1.1.11 / miniz_oxide 0.8.9）；语料三调用点均不设
  compression/filter（仅 hdr 设 Paeth），故原版形 =
  `Compression::Fast`（0.17.8 起走 fdeflate）+ 默认 Sub +
  NonAdaptive。
- 我方：过滤选择、chunk 布局、zlib 头 `78 01` 与原版同形；
  **DEFLATE 载荷字节不同**——zlib level 1 的匹配查找 /
  Huffman 发码 ≠ fdeflate。故 PNG 文件**不与原版字节等价**，
  且字节形随系统 zlib 版本（本机 1.3）而定。
- **像素/解码等价成立**：解过滤像素与旧 stored 版四图
  逐字节等（隔离口径见 thirdparty-link 文档实测节），
  geo_hash 不变；体积 7,016B → sunset beauty 3,596B /
  clay 2,032B、snow beauty 3,730B / clay 2,002B。
- 硬阻塞：本地无原版二进制、无 rustc（禁用，见 §6），
  即使复刻 fdeflate 也无参照可验字节等价。

### 4.3 求助点（任选其一推进）

1. **取得参照**：原版 symplect3d 预编译产物，或可运行的
   png 0.17.16 + fdeflate 0.3.7 参照向量（同输入像素 →
   期望 PNG 字节），使字节对齐可验证。注意不得用 rustc
   现场编译原版作对照（用户禁令，含对照）。
2. **复刻/转换 fdeflate**：在 `.rt` 垫片内复刻 fdeflate
   确切匹配查找 / 块切分 / 固定 Huffman 发码与 stored
   回退判定（估 800–1,500 行 `.rt` + 差分向量），或把
   png + fdeflate 源码过转换器 link（fdeflate 含
   SIMD/unsafe 面，转换器未验该面，需先探针）。
   link zlib 是单点，换实现不堵路。
3. **裁定口径**：若验收改判像素等价即达标，则维持现
   link zlib 形并登记，完全通成立，可建独立仓库开源
   （用户定版：完全通才开源，不发 alpha）。

## 5. 预编译 std 教程（组装前提）

Rattle std 必须先一次性预编译，之后每次 build 传 `.rti`
复用；不预编译则每次全量重编约 20 万行 std。

- 编译器：Abreto 预编译
  https://github.com/Abreto/rattle-prebuilt/releases/tag/build-3237c1496
  （SHA-256
  `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`）
- std 来源：anthropics/rattle @3237c1496 `rattle/library`，
  七 crate：core / os / global / access / alloc / heap / std。
  原版 STD 可下载编译，**只许 `--unproved`，禁止证明**。
- 每 crate 四件套（interface / codegen-interface / export /
  object，依赖逐个传参），产物 `.rti/.rtc/.rtg/.rts`
  （加 bodies `.rtb` 共五件套）；我方实测 std 预编译
  28 文件齐（12.476s / 166MiB），小程序传 `.rti` 编译
  中位 27.1ms / 29MiB。
- 垫片/lib 同形五件套，命令形见 `docs/rust2rattle-assembly.md`
  §2；bin 终局 build 传全部 `.rti` + `--unproved`。
  含 extern C 的程序须走 imports → 系统 cc 链 image
  （`-lz`）→ `rattle link --unproved --image` 管线，
  `assemble.sh` / `run_probes.sh` 已接。

## 6. 约束（用户定版，接手勿破）

- **无 rustc**：禁止安装/使用 rustc，包括作对照。
  原版对拍只找预编译原版二进制或自洽验证。
- **禁止证明**：rattle 一律 `--unproved`；契约子句
  parse-and-skip 并登记，不查证明。
- **第三方 crates 尽量用 link，不重复造轮子**（已写入
  仓根 README）：走 C 原生库 `extern "C"` 单点 shim 或
  预编译 `.rti`；手写垫片只保留 link 收益为零/不可达
  且已审计等价的面（glam 比特审计、rayon 串行语义、
  crc32fast 按构造比特等价），评估见 thirdparty-link 文档。
  C/C++ 插件面暂时跳过。
- **只支持引擎用到的语法**：不为完整 Rust 扩面；
  已扩探针留着不删，后续只修 symplect3d 面。
- **过程宏响亮拒**：过程宏要跑 Rust 代码生成代码，
  等于内嵌 rustc 前端，太难且违无 rustc；引擎未用到。
  同类响亮拒登记：union 类型声明、include_str!/
  include_bytes!、未知 cfg/feature/属性/repr 参数、
  未知外部 crate use、第三方 derive。
- **降级如实登记，不假成功**：rayon 串行（threads=1）、
  `std::process::Command` RT-STUB panic 单点（Linux
  不到达）、io Error downcast 分类丢失、Metadata
  dev/ino 已修真 stat；不支持构造响亮报错
  `file:line:col` exit 1，剥离/映射以 `note:` 登记。
- **完全通才开源**：建独立仓库开源的前提是完全通
  （含 §4 裁定闭合），不发 alpha/临时包。
- 不动 SA 编译器；`&mut` 返回原生冻结（兼容层
  &mut self 来源 warning 降级为例外，见主线口径）。

## 7. 接手建议顺序

1. 先复现基线：checkout `rust2rattle` @ `649f0dc`，
   预编译 std（§5），跑 `run_probes.sh` 应 42/42，
   跑 `assemble.sh` 后 info/list-scenes/render 应 exit 0，
   geo_hash 与 §3 一致。不一致先报口径（rattle 版本、
   std 来源、zlib 版本），勿改代码凑数。
2. 攻 §4：先解决参照（求助点 1），无参照不立项复刻。
3. 闭合后更新本文与 assembly/thirdparty-link 两文档的
   口径登记，再议独立仓库开源（bevy 试跑在其后，不急）。

## 8. 已知未达（勿冒认）

- PNG 与原版不字节等价（§4）；原版像素/字节对拍未做。
- 转换器对任意 crate 通用（通才）未达；第三方 crate
  面靠垫片/link 单点。
- 探针通 ≠ 任意 Rust 工程通；bevy 级未试。
- 工作树杂文件 `probe82_a.txt` / `probe82_b.txt`
  （各 1B，探针残留）未入仓，本地可删，不影响分支。
