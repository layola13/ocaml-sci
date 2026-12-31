# png / crc32fast 垫片需求普查（2026-12-31，组装试验）

口径：symplect3d 克隆 `src/` 70 个 `.rs`（59,426 行含子目录），
默认 feature（wgpu/adult-motion 关）。Cargo 依赖：`png = "0.17"`、
`crc32fast = "1"`、`glam 0.30 default-features=false+std`、
`rayon 1.12`；pollster/wgpu optional 关。

## crc32fast：仅 1 个函数

| 调用面 | 处数 | 形 |
|---|---|---|
| `crc32fast::hash(&[u8]) -> u32` | 2（qa.rs:106-107，beauty/clay rgb） | 裸路径，无 use |

垫片 `shims/crc32fast.rt`：手写 IEEE CRC-32（反射多项式
0xEDB88320、init/xorout 全 1），与 crc32fast::hash 按构造比特
等价。实测 `hash(b"123456789") = 0xcbf43926`（标准校验值）。
无需 Hasher/增量面（语料零用例，不预付）。

## png：纯编码，零解码，3 个调用点

| 调用面 | 处数 | 位置 |
|---|---|---|
| `png::Encoder::new(writer, w, h)` | 3 | render.rs:143、hdr.rs:112、motion.rs:227 |
| `set_color(ColorType::Rgb)` / `::Grayscale` | 2 / 1 | render+hdr / motion |
| `set_depth(BitDepth::Eight)` / `::Sixteen` | 3 / 2 | 含 motion 参数传递 `depth: png::BitDepth` 类型位 |
| `set_filter(FilterType::Paeth)` | 1 | hdr.rs:116（16 位 RGB） |
| `set_source_srgb(SrgbRenderingIntent::RelativeColorimetric)` | 1 | hdr.rs:118（sRGB 分支） |
| `write_header() -> Result<Writer, _>` | 3 | 全部 `.map_err(io::Error::other)?` |
| `writer.write_chunk(chunk::ChunkType(*b"cICP"), &[9,16,0,1])` | 1 | hdr.rs:123-126（Rec2020Pq 分支） |
| `writer.write_image_data(&bytes)` / `writer.finish()` | 3 / 3 | 同上 map_err 形 |

writer 实际类型：`&mut BufWriter<&File>`（output::replace_file
闭包参）与 `&mut Vec<u8>`（render encode_png）。无解码、无
StreamingDecoder、无 set_compression/set_adaptive_filter 等
其余 API。

## 垫片 `shims/png.rt`（批8B 收仓，已编译运行验证）

- 枚举用**元组变体** `Rgb()`/`Eight()`/`Paeth()`…：转换器把
  未知 crate 的单元变体印成构造器调用 `png::ColorType::Rgb()`
  （本文件声明的枚举印裸名，如 BuiltinScene::SunsetPoleClouds）。
  垫片按转换产物形适配；转换器若改印裸名，垫片去括号即可。
- `Encoder<W: Write + Drop>` / `Writer<W: Write + Drop>` +
  `#[derive(Drop)]`（rattle Drop 纪律，实测必需）；
  `EncodingError: Display + Error` 满足 `io::Error::other`。
- 真编码：签名 + IHDR + 可选 sRGB chunk（intent 字节
  RelativeColorimetric=1）+ write_chunk 透传（缓冲后在 IDAT 前
  发出，cICP 序正确）+ IDAT + IEND；逐行过滤
  None/Sub/Up/Avg/Paeth 全实现（未 set_filter 时默认 Paeth）。
- IDAT 为 zlib **stored（未压缩）DEFLATE 块** + Adler-32：
  合法 PNG、像素解码等价，但**与 png crate 产物不字节等价**
  （png crate 默认压缩 + 自适应过滤）。验收若要求 PNG 字节
  1:1，需真 DEFLATE 复刻 flate2/miniz 默认档——大件，需用户/
  主代理裁定口径（像素等价 vs 字节等价）。文件体积亦大
  （stored 约 +0.03% 于原始像素，压缩版通常小得多）。
- 已知转换缺口（垫片救不了）：hdr.rs `ChunkType(*b"cICP")`
  转换印成 `ChunkType(*"cICP")`（字节串字面量降为 &str 解引用），
  与垫片 `ChunkType(pub [u8; 4])` 类型不合——转换器需修
  `b"..."` 字面量（device.rs `starts_with(b"\\\\.\\")` 同类，
  印成 &str 与 &[u8] 不合，组装试验实测）。

## 验证

组装试验最小组装 selftest：2×1 RGB8 编码 75 字节，
python zlib 独立解码 IDAT + 逐 chunk CRC 核对通过，
Paeth 行字节与手算一致；IHDR CRC 与 crc32fast 垫片互核一致。
收仓后 probe41（direct .rt）常驻验证 crc 校验值 + png
签名/IHDR CRC/IEND 结构。

## 更新（2026-12-31，第三方 link 路线落地）

用户裁定第三方 crates 尽量 link 后，png 的 DEFLATE
本体已由 stored 手写块改为 link 系统 zlib（单点
`shims/png_zlib_shim.c`，level 1），默认过滤 Paeth 改
Sub（png crate 默认形），Adaptive/sub-byte/Indexed
响亮拒、无 stored 回退。字节关系、选型评估（libpng/
转换 fdeflate 源码为何不选）、glam/rayon/crc32fast
保留垫片理由与 render 实测（四图 Sub/BTYPE=2、像素
与旧 stored 版逐字节等、7,016B→2,002–3,730B）见
`docs/rust2rattle-thirdparty-link.md`。上文 stored
描述为历史口径，不再是现形。
