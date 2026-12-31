# 第三方 crates link 路线（2026-12-31，用户裁定）

原则（用户 2026-12-31 23:19 / 23:23 CST）：**第三方 crates
尽量用 link，不重复造轮子**——走 C 原生库 `extern "C"` 或
预编译 `.rti`，不手写垫片硬扛等价；完全通才（转换器对任意
crate 通用）才开源建独立仓库。全程禁止安装/使用 rustc
（含对照），禁止证明（`--unproved`）；原版对拍只找预编译
原版二进制或自洽验证。

## link 机制（实测，rattle 预编译 Abreto build-3237c1496）

- `.rt` 内声明 `unsafe extern "C" { fn ...; }`（非 unsafe
  声明响亮报错）；调用 foreign code 的程序 `rattle build`
  响亮拒：`needs an --image`，且只有 `link`/`verdict`
  收 `--image`。
- 管线：crate 五件套（interface/codegen-interface/bodies/
  export/object）→ `rattle imports` 写出命名 foreign 符号
  的 ELF `imports.o`（含 main，未定义符号 = libc/pthread +
  自有 C shim 符号）→ 系统 `cc` 链
  `imports.o + <shim>.c -lpthread -l<lib>` 成 image →
  `rattle link --unproved --image image <全部 .rts>`。
- 指针 ABI 实测通：`*const u8`/`*mut u8` + `i64` 长度，
  `Vec::as_ptr/as_mut_ptr` 直传。
- 产物动态依赖随 image 带入：png link 后最终二进制
  `ldd` 多 `libz.so.1`（运行机需有 zlib；缺失时加载器
  响亮失败，不假成功）。构建机缺 cc/zlib 同样在 cc 步
  响亮失败（assemble.sh/run_probes.sh `set -e`），无回退。

## png：link zlib（已落地，本批）

选型三路评估：

| 路 | 结论 |
|---|---|
| extern C 链 libpng | 不选。libpng 接管 chunk 序、sRGB/cICP 透传、writer 抽象（`&mut BufWriter`/`&mut Vec`）与 16 位字节序，C shim 面大；且 libpng 产物同样不是 png crate 的 fdeflate 字节形，字节等价收益为零。 |
| 转换 png 0.17.16 + fdeflate 0.3.7 源码 link | 不选（本批）。fdeflate 含 SIMD/unsafe 面，转换器未验该面；且本地无原版二进制、无 rustc（禁用），转完也无参照可验字节等价——硬阻塞同 assembly §7 评估。 |
| **extern C 链 zlib deflate（单点）** | **选**。旧垫片唯一不等价件就是 DEFLATE 本体（stored 块）；chunk 布局/逐行过滤/CRC 本就与 png crate 同形，留在 `shims/png.rt`，只把 DEFLATE 交给系统 zlib。 |

落地形：

- `lib/rust2rattle/shims/png_zlib_shim.c` 单点 C shim：
  `r2r_png_zlib_deflate(in, in_len, out, out_cap, level)`
  返回字节数或负错误码；`png.rt` 以
  `unsafe extern "C"` 声明，level=1（`Z_BEST_SPEED`，
  png `Compression::Fast` 的快压缩对应档）。
- 默认过滤 Paeth → **Sub**，与 png crate 默认
  （`FilterType::Sub` + NonAdaptive）同形；hdr.rs 显式
  Paeth 不变。chunk 序 IHDR → sRGB/cICP（write_chunk
  透传）→ 单 IDAT → IEND 不变。
- 响亮报错不假成功：zlib 失败/容量不足 → `EncodingError`
  （无 stored 回退）；Adaptive 过滤、sub-byte 深度
  （One/Two/Four）、Indexed 颜色在 `finish()` 响亮拒
  （语料零用例，旧垫片对 Adaptive 静默降 Paeth、
  sub-byte 算出 bpp=0，均为假成功面，本批封死）。
- `assemble.sh` bin 段改 link 管线（bin crate 五件套 +
  imports + cc image `-lz` + `link --image`）；
  `probes/run_probes.sh` 对声明 `pub mod png;` 的探针
  自动走 link 管线，其余探针不变。

### 字节关系（如实标注，不冒认 1:1）

- 与原版（png 0.17.16，Fast=fdeflate + 默认 Sub）：
  过滤选择、chunk 布局、zlib 头 `78 01` 同形；
  **DEFLATE 载荷字节不同**（zlib level 1 的匹配查找/
  Huffman 发码 ≠ fdeflate），故 PNG 文件**不与原版
  字节等价**。本地无原版产物参照，不声称 1:1；像素/
  解码等价成立（下实测）。字节形还随系统 zlib 版本
  （本机 1.3）而定，换 zlib 版本 sha256 基线随之变。
- 若验收日后要求与原版字节 1:1，前提仍是取得原版
  产物或可运行的 png+fdeflate 参照向量，再立项转换/
  复刻 fdeflate；link zlib 不堵这条路（单点可换）。

### 实测（2026-12-31，本机 cc 13.3 / zlib 1.3）

- probe81（新，direct .rt，link 管线）：16×8 RGB 渐变
  默认 Sub，PNG 112B、IDAT 55B（raw 过滤行 392B）、
  zlib 头 `78 01`、首块 BTYPE=1（非 stored）；Adaptive
  响亮拒；16 位灰度编码通。独立 python 核验导出的
  PNG：逐 chunk CRC 全对、8 行过滤字节全 1（Sub）、
  解过滤像素与输入逐字节等、IDAT 与 python
  `zlib.compress(Sub过滤流, 1)` 逐字节等（同 libz，
  自洽验证，非原版对拍）。
- probe41：104B → 101B（Paeth 显式形 + 真压缩），
  CRC 校验值/IHDR CRC/IEND 结构不变。
- 真 render（assemble shims/lib/bin 重跑 link 管线，
  转换树复用 hashpng 批产物；`render --width 64
  --height 36 --threads 1`，两场景 exit 0）：
  四图全 Sub 过滤（36 行过滤字节全 1）、zlib `78 01`、
  BTYPE=2、逐 chunk CRC 全对；体积 7,016B →
  sunset beauty 3,596B / clay 2,032B、snow beauty
  3,730B / clay 2,002B；解过滤像素与旧 stored 版
  四图逐字节等（隔离口径见下），geo_hash 不变
  （sunset `1e8ebb1c70963b02`、snow `98f24a3cbbe1c627`）。
- 隔离注记：首轮重跑 snow beauty 11/6,912 通道 ±1、
  geo_hash 变——因 shims 段同时重建了 adf9058 glam
  比特审计版垫片（hashpng 组装早于该审计）。换回旧
  glam/rayon 垫片重链后 snow 像素全等、geo_hash 回
  `98f24a3cbbe1c627`，证明差异源是 glam 审计、非
  png link。证据目录
  `~/workspace/goals/goal/hidden_files/r2r-pnglink-20261231/`
  （png-check.txt、shims/lib/bin*.log、run1/run2）。
- 产物：`symplect3d.bin` 1,636,800B → 1,780,944B
  （image 嵌入），`ldd` = libc + libz。

## glam / rayon / crc32fast：保留垫片（评估登记）

原则是「尽量 link」，不是「无条件 link」；下三者 link
收益为零或不可达，保留垫片并登记理由，新语料面出现
时重评：

- **glam：保留**。纯数学面，无 C 原生等价库（cglm 等
  语义/NaN/布局均不同，link 反而引入不等价）；垫片已
  做比特审计 8 项修复（adf9058，probe80）。转换 glam
  源码 = SIMD/unsafe 大面，且 Vec3 等小结构体跨
  extern C ABI 传值与 Rattle 布局对齐未验。审计面外
  新 API 出现时先扩审计、再议 link。
- **rayon：保留串行垫片**。rayon 是 Rust crate 无 C
  ABI，转换其源码 = 线程池/atomics 全面；C 线程池
  link 无法承载泛型闭包跨 extern C。串行语义与
  rayon 的结果确定性契约一致（find_map_first 序等），
  差异仅性能，如实登记（RAYON-CENSUS.md）；性能验收
  若立项，再议并行化（非等价问题）。
- **crc32fast：保留**。单函数 `hash(&[u8]) -> u32`，
  IEEE CRC-32 按构造比特等价（校验值 `0xcbf43926`
  实测），不是「硬扛等价」。链 zlib `crc32()` 技术上
  可并入 png C shim 单点，但零收益且给所有 crc 用户
  加 image/libz 依赖；若将来 image 已成全程序标配，
  可顺手并入。

## 通才/开源门槛（登记，未达）

转换器目前对 symplect3d 语料面收敛（66/70 文件转换、
组装 render 通），第三方 crate 面靠垫片/link 单点；
「完全通才」= 任意 crate 依赖自动 link/转换，未达，
不建独立仓库、不开源，待通才面成立再议。
