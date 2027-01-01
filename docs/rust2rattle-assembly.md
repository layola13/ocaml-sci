# symplect3d 整程序组装方案（2026-12-31，批8B 收仓）

基线：rust2rattle 分支批8（8A 嵌套 fn/static 提升、const
块、match 模式残余 + 8B fn 指针类型/字符串续行/未初始化
元组 let/裸 `union`）；语料 symplect3d `src/` 70 个 `.rs`
（59,426 行）；rattle = Abreto 预编译，std = 预编译 7 crate
`.rti` 集；一律 `--unproved`，禁止证明，无 rustc。
组装试验（最小组装 + 多 crate 形）仓外完成，结论收仓于此；
垫片 `lib/rust2rattle/shims/{glam,rayon,png,crc32fast}.rt`。

**口径待裁（未定，不预设）**：png 垫片 IDAT 为 stored
（未压缩）DEFLATE——合法 PNG、像素/解码等价，**与 png
crate 产物不字节等价**（png crate 默认压缩 + 自适应过滤）。
验收若要求 PNG 字节 1:1，需真 DEFLATE 复刻 flate2/miniz
默认档（大件）；像素等价 vs 字节等价待用户/主代理裁定。
同类待裁：rayon 串行垫片 `worker_threads=1` 如实上报，
info 输出与原版多线程机不同，比对口径待定；glam 比特
等价审计已做（8 项，7 修 1 等价，`shims/GLAM-CENSUS.md`）。

## 1. 模块树盘点

Cargo：单 package `symplect3d 0.5.0`，edition 2021，
**无 default feature**；`wgpu`（pollster+wgpu）、
`adult-motion` 默认关——转换 cfg 口径已按此求值。
依赖：crc32fast 1、glam 0.30（default-features=false+std）、
png 0.17、rayon 1.12。

lib（src/lib.rs）：`pub use glam;` + 45 个 pub mod +
3 个私有 mod（device/output/yarn）；gpu/soft_tissue cfg 关；
doctest/test mod 剥离。子模块：math::portable、
material::{bsdf,tables}、cloth::{contact,layered}、
audio::asmr、qa::parity、
scenes::{mod,snow_shore_macro,sunset_pole_clouds{,clouds}}。
scenes 无 scenes.rs、根是 scenes/mod.rs。

bin（src/main.rs）：`fn main() -> ExitCode`，自有 mod
device/machine/output/proof——**device/output 与 lib
私有 mod 同文件双编译**（Rust 形），machine/proof 仅 bin，
且反向 `use crate::{...}` 依赖 main.rs 根项；bin 以
`use symplect3d::{audio,backend,motion,qa,render,scenes}`
消费 lib 公开面。命令面：info [--json] / list-scenes /
render / verify / audio / benchmark / autotune / parity /
--help / --version。

## 2. 组装方案：多 crate .rti（推荐）vs 单 crate pub mod 树

### 推荐：镜像 Cargo 的多 crate

```text
glam.rt ─┐
rayon.rt ┤ 各自 interface/codegen-interface/bodies/export/object
png.rt   ┤ → .rti/.rtc/.rtb/.rtg/.rts 五件套（同 std 预编译形）
crc32fast.rt ┘
lib 根（转换 lib.rs）→ symplect3d crate 五件套
bin 根（转换 main.rs + mod device/machine/output/proof）→ build
```

理由（组装试验实测）：
- 转换产物裸路径 `glam::/rayon::/png::/crc32fast::` 与
  `use glam::Vec3;` 在子模块内**只对 extern crate 解析**；
  单 crate 根 `pub mod glam;` 时子模块
  `rayon::current_num_threads()` 报
  `nothing named rayon is in scope`（rattle 无 Rust 2018
  extern prelude 对本地 mod 的等价物）。
- lib.rs `pub use glam;` 在单 crate 与 `pub mod glam;`
  冲突（`the name glam is already taken`）；多 crate 下
  原样成立。
- bin/lib 双编译 device/output、bin 私有 mod 反向依赖
  main 根项——多 crate 与 Rust 形 1:1，零改写；单 crate
  需提升 machine/proof、剥 main 的 mod 声明、处理同名
  与可见性。
- 跨 crate `Box<dyn Scene + Drop>` 工厂 + 泛型
  `par_rows<T,F: Fn+Drop>` 实测通，转换器的 +Drop
  纪律正好满足。
- 垫片 .rti 可缓存，lib 改动不重编垫片；代价是每 crate
  5 步流水线（glam 五件套实测秒级）。

单 crate 仍可作回退：根注入 4 个 shim mod + 转换器把
外部路径改写 `crate::glam::` 等 + 删 `pub use glam;` +
bin 提升。最小组装试验即此形并已跑通（§4），但改写面
随文件数增长，不推荐为终形。

### rattle build 命令形（实测）

垫片/lib crate 五步（依赖的 --interface/
--codegen-interface 逐个传，export 的 .rtg 逐个传）：

```bash
rattle interface         --crate-name glam --library-crates core,os,global,access,alloc,heap,std,glam \
  --interface $P/core.rti ... --interface $P/std.rti \
  --codegen-interface $P/core.rtc ... --output glam.rti glam.rt
rattle codegen-interface ... --output glam.rtc glam.rt
rattle bodies            ... --output glam.rtb glam.rt
rattle export  --crate-name glam --output glam.rtg glam.rtb
rattle object  --crate-name glam --output glam.rts glam.rtb $P/*.rtg
```

终局 build（bin crate，--unproved + 预编译 std +
垫片/lib .rti）：

```bash
rattle build --crate-name symplect3d --output symplect3d.bin --unproved \
  --library-crates core,os,global,access,alloc,heap,std,glam,rayon,png,crc32fast,symplect3d \
  core="$P/core.rti" os="$P/os.rti,core" global="$P/global.rti,core" \
  access="$P/access.rti,core,os" alloc="$P/alloc.rti,core,global" \
  heap="$P/heap.rti,core,access,os" \
  std="$P/std.rti,core,access,alloc,global,heap,os" \
  glam="glam.rti,core,std" rayon="rayon.rti,core,std" \
  png="png.rti,core,std" crc32fast="crc32fast.rti,core,std" \
  symplect3d="symplect3d.rti,core,std,glam,rayon,png,crc32fast" \
  "symplect3d=main.rt,core,std,symplect3d,rayon"
```

（bin 与 lib 同名 crate：rattle --crate-name 是否容忍与
library crate 同名未测，施工时 bin 改名 symplect3d-bin
或实测同名。）

## 3. 转换现状（批8 全量复测）

70 文件逐个转换：**42 OK / 28 FAIL**（顶层 34/51；
批7 基线 36/70、30/51；8A 后 38/70；8B 新增
audio/asmr、material/bsdf、fluid、post）。每文件首墙
清单见 `lib/rust2rattle/README.md` 已知差距。

## 4. 最小组装验证（组装试验，仓外）

单 crate 形：根注入 glam/rayon/png/crc32fast 四垫片 mod
+ 转换 backend/device 原样入树 + 手写 cli bin 桩
（main.rs 未转换，桩镜像 info/list-scenes/--version 形）。
**rattle build --unproved 通，产物 149,320B，运行
exit 0**：info 输出 Backend/Worker threads=1（rayon
串行垫片经转换 backend 真调用）/CUDA/Deterministic/
场景名；list-scenes 两名；selftest：crc32fast 校验值、
png 编码 75B 经 python zlib 独立解码 + 逐 chunk CRC
通过、glam length、rayon threads、device 谓词。

多 crate 形：glam.rt 独立五件套 .rti，app crate
`pub use glam;` + 子模块内裸 `glam::Vec3::new` +
`use glam::Vec3;` 编译运行通；dynlib crate
`Box<dyn Scene + Drop>` + 泛型 par_rows 跨 crate
编译运行通。

入树时暴露的转换产物编译缺口（转换 OK ≠ rattle 能编）：
1. backend：`use std::sync::PoisonError` rattle std 无此
   重导出；`queue.lock().unwrap_or_else(PoisonError::into_inner)`
   ——rattle Mutex::lock 直接返 guard 无 poison Result。
2. backend：`name: &'static str` 字段擦除为 String 而
   字面量未补 .to_string()。
3. backend：`(first..).zip(run)` for 脱糖坏（RangeFrom
   无 len/索引）；`Ok::<_,Infallible>(())` 印成 `Ok(0)`
   （unit 擦除）；min_by_key 闭包解构残留 `.1;` 语句。
4. device/hdr：字节串字面量 `b"..."` 印成 &str
   （`ChunkType(*b"cICP")` → `ChunkType(*"cICP")`，
   与垫片 `ChunkType(pub [u8; 4])` 不合）。
5. 单 crate 特有：`pub use glam;` 冲突、子模块裸
   `rayon::` 不解析（多 crate 形均消失）。

## 5. 冲验收剩余差距

转换器：28 文件首墙（类见 README 已知差距），含
main.rs:213 路径形、machine 未知宏、output/mesh/render
match 模式残余、bvh 元组模式中段 `..`、proof:935
路径形等。转换产物编译面：§4 五项 + 未知 crate 单元
变体印 `Rgb()`（垫片已适配）、`Vec4::select` 函数指针
形等（GLAM-CENSUS 残墙）。
垫片：png 字节等价口径待裁（文首）；glam 比特审计
已做（probe80）；rayon 串行性能口径待裁。
组装：bin/lib 同名 crate 未测；lib 五件套在真实 45 mod
树上的 interface 成本/内存未测（全树 build 峰值未知）；
info --json 依赖 machine.rs 转换；list-scenes 描述依赖
scenes 两文件 + render Scene trait 转换；全命令面依赖
main.rs 转换。

## 6. 组装清零验收（2026-12-31）

转换 66/70（剩 4 个排除面：gpu/soft_tissue 等 cfg 关
树）；垫片 glam/rayon/png/crc32fast 五件套通；lib
interface/codegen-interface/bodies/export/object 全通
（bodies 错误 274→0）；bin build 通（129→0，产物
约 1.6MB）。探针 27/27、reject 探针 9/9。

运行验收（rattle --unproved + 预编译 std，串行）：
- `info` exit 0（Worker threads: 1，rayon 串行垫片）；
- `list-scenes` exit 0，两场景名+描述；
- `render --width 64 --height 36 --threads 1` 两场景
  均 exit 0，beauty/clay PNG 合法（python zlib 独立
  解码 + 逐 chunk CRC + raw 长度核对通过）：
  sunset geo_hash=1e8ebb1c70963b02，
  beauty sha256=b068e844c2aa20c5a0f5125c160bce5174448dd1a08a3fc324d072cccf606a39，
  clay sha256=810189788d222b3b6ffb5c702e5f3f1cdede6954cc07168c0de72d16c7c68ecd；
  shore geo_hash=98f24a3cbbe1c627，
  beauty sha256=9ec7f05c1b927631796f311a39fddd6dcc86eccbdb504da874c6eb5fb28ce132，
  clay sha256=110ffde58d8263bac7853b78f1d78192214e1e22a9e6536b49cdd1330c8245e8。
- 与原版 hash 对拍未做：无原版二进制、无 rustc；
  且 png stored DEFLATE 与原版不字节等价（文首口径
  待裁），像素等价需原版产物或像素级参照裁定。

语义 stub/降级（如实登记）：
- `std::process::Command`：RT-STUB panic 单点
  （macOS sysctl 分支；Linux 走 /proc，不到达）；
  extern C 声明单独存在即要求 --image，故未声明。
- `io::Error::get_ref` downcast 分类丢失
  （is_some_and 印 false，落 io_error 类）。
- unix Metadata dev/ino 印 0u64（文件 identity 零值）。
- rayon 串行语义；png stored DEFLATE。
- Rattle 运行时同宽 unsigned->signed cast 后 shift
  为逻辑移位，转换器以符号贡献修正恢复算术移位。

## 7. hash 稳定性 + PNG 像素自检 + png 字节等价评估（2026-12-31，收尾线 C）

基线 rust2rattle @ 826be49，自有组装目录重跑
`assemble.sh`（rattle `--unproved` + 预编译 std，
产物 1,636,800B，sha256
`5880c3c9c3febf479d9a848972e83572ec0ab31b5530b29a0d8c88f26da4df46`），
同参两轮 `render --scene <scene> --width 64 --height 36
--threads 1`，两场景均 exit 0：

- geo_hash 两轮不变且与 §6 一致：sunset
  `1e8ebb1c70963b02`、snow_shore `98f24a3cbbe1c627`；
  四个 PNG（两场景 beauty/clay）两轮逐字节相同，
  sha256 与 §6 登记值逐一相等（sunset beauty
  `b068e844…a39`、clay `81018978…ecd`；snow beauty
  `9ec7f05c…132`、clay `110ffde5…8e8`），每文件
  7,016B。结论：同参重跑 hash/PNG 字节稳定
  （串行口径，threads=1；多线程文件不依赖线程数
  为原版声明，垫片串行未另测）。

PNG 像素级自检（python 独立解析，run1 四文件）：
签名/IHDR（64×36、depth 8、color 2 RGB、非隔行）/
单 IDAT 6,959B/IEND，逐 chunk CRC 全对；zlib 头
`7801`、DEFLATE 首块 BFINAL=1/BTYPE=0（stored，
与垫片登记一致），解压 raw 6,948B = 36×(1+64×3)，
Adler-32 随 zlib 解压校验通过；36 行过滤字节全 4
（Paeth，垫片默认）。解过滤后像素：四图均
2,304/2,304 非黑、黑像素 0；不同颜色数 sunset
beauty 1,444 / clay 76、snow beauty 1,216 / clay 53；
通道均值 sunset beauty (221.6,197.2,183.8)、snow
beauty (168.5,173.5,180.8)，clay 两图 R=G=B
（均值 124.8 / 137.0，灰度形如预期）。两场景
beauty 像素 2,304/2,304 全不同（通道平均绝对差
64.4），clay 2,238/2,304 不同（97.1%，差 16.8）；
同场景 beauty vs clay 全像素不同。结论：PNG 合法、
非全黑、两场景确为不同画面、clay 为灰度。

png 字节等价评估（结论：暂不做，口径待裁）：
原版 Cargo.lock 锁 png 0.17.16（依赖 fdeflate
0.3.7 + flate2 1.1.11/miniz_oxide 0.8.9）；语料
三调用点均不设 compression/filter（仅 hdr 设
Paeth），故原版形 = png 默认 Compression::Fast
（0.17.8 起走 fdeflate）+ 默认 FilterType::Sub +
NonAdaptive（垫片注释写的「adaptive default」
不准，实际 Sub/NonAdaptive）。垫片现形 = Paeth
默认 + stored，两处分歧：过滤选择（改默认一行
的事，但单独改只会换一组 sha256、仍非字节等价）
与 DEFLATE 本体。字节 1:1 需在 .rt 垫片内复刻
fdeflate 的确切匹配查找/块切分/固定 Huffman
发码与 stored 回退判定（估 800–1,500 行 .rt +
差分向量），且本地无原版二进制、无 rustc，
复刻完也无参照可验字节等价——这是硬阻塞，
不是单纯工作量。收益仅体积：本节 raw 6,948B
经 python zlib 估算（非 fdeflate 字节形）beauty
约 3.4–3.9KB、clay 约 1.9KB IDAT，即现 7,016B
文件可小约 2–4 倍；像素/geo_hash 不受影响。
裁定建议：像素等价口径下维持 stored 并登记
如上；若验收改判 PNG 字节 1:1，先取得原版
产物或可运行的 png+fdeflate 参照向量，再立项
复刻（过滤默认 Sub 与 fdeflate 同批切换，
sha256 基线随之整体更换）。

## 7. 全命令面验收（2026-12-31，收尾线 A）

命令分母（--help）：8 子命令 info/list-scenes/render/
verify/audio/benchmark/autotune/parity + --help/--version。
parity 与 render --gpu 在默认构建（无 wgpu feature）如实
exit 2 报需 wgpu 构建，与原版默认构建同形；其余 7 子
命令全通。选项面实测：render 五 pass、region、shutter、
多帧、qa-json、motion 全开关、progress、proof（默认/
显式路径）与 verify 往返（含 split/timeline/shutter/
多帧/region+motion+qa proof、篡改检出、--max-work）、
audio 四 profile + 两场景、benchmark/autotune --json、
--errors json、默认 640x360 render 与默认 audio。

本线修复三处：
- rayon 垫片 max_num_threads 1→32768（rayon 支持上限，
  非实际并行度）：原形把 --threads 文档面 1..=4096 压到
  1，--threads 4 与 RAYON_NUM_THREADS=4 均被拒。执行仍
  串行，current_num_threads/info/progress/proof 如实 1。
- dev/ino 零桩拆除：rattle std MetadataExt 有真 stat
  字段；零值使已有文件全判同文件，重渲染进已有 out
  目录被拒。fn-local use（identity 内的 MetadataExt）
  由预扫描提升到模块级（叶名已导入则跳过，as _ 不跳）。
- byte-string 列扫描跳过字符串/char 内容：plain string
  内的 b-quote 曾被误记，打印机模糊匹配把 b 印到邻近
  plain literal 上。探针 82 新增，探针全集 29/29、
  reject 9/9。

残余登记：--errors json 错误码分类仍 io_error（get_ref
downcast 桩，§6 已登记，verify_failed/invalid_proof/
qa_failed 不区分）；build cpu_features=[]（rattle 基线，
detected 列表正常）；verify note 打印请求线程数而实际
串行（语料文本，proof/progress 记录 1）。

## 8. 停点登记（2027-01-01，用户令暂停）

- 本地树已同步远程 `0dbc0cb`（求助文档笔，父 `649f0dc`）；
  杂文件 `probe82_a.txt`/`probe82_b.txt`（各 1B，probe82
  在 cwd 写出）已删，未入仓。
- `--errors json` 分类残余已修（探针级验证）：转换器把
  `e.get_ref().is_some_and(|inner| inner.is::<T>())` 印为
  Rattle `io::Error` Debug 锚点检查
  （`Custom { kind: .., error: T(..) }`，split_once 锚定，
  伪造串不分类、context 重包丢分类与 Rust 同形）。
  probe102 新增（qa/verify/invalid/plain/伪造/重包/
  invalid_arguments 七行），探针全集 43/43 PASS
  （rattle --unproved + 预编译 std，2027-01-01）。
  残余：同名 payload 类型跨模块合并；手工 Debug 不印
  类型名则不匹配；裸 `get_ref()` 值仍印 None。
- **未验证**：整引擎组装复跑在 lib interface 阶段失败
  4 错（`&ChunksMut`/`&Copied<Iter>` 不实现 IntoIterator，
  math.rt:831、render.rt:674 的 `.zip(&..)` 借用插入形），
  与本次 downcast 改动无关面；是批 1/2 语法扩面回归还是
  语料漂移未判，暂停未修。续作先判此 4 错（对照
  `6153b35` 转换器同语料组装），再验 `--errors json`
  三类码与命令面 7/8、geo_hash 不变。
