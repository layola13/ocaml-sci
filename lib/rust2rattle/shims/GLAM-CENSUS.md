# glam 垫片覆盖面普查（2026-12-31）

口径：symplect3d 克隆 `src/` 70 个 `.rs`（验收主体；全仓
162 文件含 tests/examples 数字更大，类型面相同）。
glam 0.30，`default-features=false + std` 标量路。
垫片 `glam.rt` 手写零 vendoring，逐分量标量实现。

## 类型面（src 词频）

| 类型 | 词频 | 垫片 |
|---|---|---|
| Vec3 | 2465 | ✅ 全 |
| Vec2 | 595 | ✅ 全 |
| Vec4 | 477 | ✅ 本批新增 |
| DVec3 | 281 | ✅ 全 |
| UVec4 | 30 | ✅ 本批新增 |
| Quat | 25 | ✅ 本批新增 |
| DVec4 | 17 | ✅ 本批新增 |
| DMat3 | 13 | ✅ 本批新增 |
| Mat3 | 11 | ✅ 本批新增 |
| DQuat | 10 | ✅ 本批新增 |
| Mat4 | 2 | ✅ 本批新增（仅 from_cols/transpose 在用） |
| Vec3Swizzles/Vec4Swizzles | 1/3（use 行） | ✅ trait 本批新增 |
| DVec2/IVec2/IVec4/BVec2/3/4 | 0 直接命名 | ✅ 转换/掩码返回面必需，一并补 |
| Affine*/Mat2/DMat2/IVec3/UVec2/3 | 0 | ❌ 未做（无用例，不预付） |

## 方法/运算符面（src，关联调用与方法名计数）

- 构造：`Vec3::new` 598、`Vec2::new` 188、`Vec4::new` 14、
  `DVec3::new` 20、`splat`（Vec3 102/Vec4 52/Vec2 32/UVec4 7）、
  `from_array`（Vec4 42/Vec3 25/UVec4 5/Quat 2）、
  `from_slice`（Vec4 2/DVec4 1）、`Vec3::from([f32;3])` 7、
  `Vec2::from_angle` 2、`Quat::from_xyzw` 5/`from_rotation_z` 3/
  `from_rotation_x` 1/`from_axis_angle` 1、`DQuat::from_xyzw` 2、
  `Mat3::from_cols` 2/`from_diagonal` 1、`DMat3::from_quat` 2/
  `from_cols` 1/`from_diagonal` 1、`Mat4::from_cols` 1。✅ 全覆盖
- 常量：ZERO/ONE/X/Y/Z、NEG_X/Y/Z、NAN、INFINITY、
  NEG_INFINITY、Vec3::AXES 4、Quat/DQuat::IDENTITY、
  Mat3::IDENTITY/ZERO、DMat3::ZERO。✅ 全覆盖
- 几何：dot 229、cross 82、length 130、length_squared 66、
  normalize 56、normalize_or_zero 69、normalize_or 31、
  try_normalize 6（`Vec3::try_normalize` 作函数指针亦有）、
  distance 41、distance_squared 14、lerp 38、reflect 1、
  any_orthonormal_vector 7、is_normalized 7、recip（Vec3）3。✅
- 分量：abs/min/max/clamp（与标量同名，词频含标量）、
  floor（Vec2/Vec4，含 `Vec4::floor` 作函数指针）、
  min_element/max_element（Vec4）、to_array 127、extend 70、
  truncate 12、字段 .x/.y/.z/.w、索引 `v[axis]`。✅
- 掩码：cmp* 75（cmpeq/cmpgt/cmpge/cmplt/cmple）、
  `::select` 29（Vec4 27/Vec3 2）、BVec `&`/`|`/`&=`、
  `.all()`/`.any()`。✅ 垫片全覆盖；
  ⚠️ 转换器 parser 拒 `Vec4::select`（select 保留字，
  2026-12-31 实测 parse error）——转换器侧墙，见下。
- 转换：as_dvec3 54、as_vec3 28、as_vec4 6、as_dvec4 5、
  as_ivec2 2、as_ivec4 2、as_mat3 1（DMat3→Mat3）。✅
- 运算符：Vec/Mat/Quat 四则与复合赋值、标量左右乘、
  Vec±标量、Neg、Mat3/DMat3 * Vec、Mat * Mat、Quat * Quat、
  UVec4 wrapping_add/sub/mul、`>>`（标量与 UVec4）、
  `&`/`|`/`^`（UVec4 与标量）、IVec2 ± i32。✅
- swizzle 实测：xyz 2、xy 2、wwww 3、zwzw 1、xxyy 1、zzww 1。
  ✅ trait 给全 2/3 分量组合 + 常用 4 分量组合。

## 比特审计（2026-12-31 已审计，probe80_glam_bits）

对照 glam 0.30 上游公式（docs.rs 源码）逐项核，探针
`probes/probe80_glam_bits.rs` 打印原始比特、期望值由
python 按 glam 公式逐运算 f32/f64 舍入复算（sin_cos 用
平台 libm），转换→rattle --unproved+预编译 std 对拍。
注：`default-features=false+std` 在 x86_64 并非全标量——
Vec4/Quat/Mat4 走 SSE2，Vec2/Vec3/Mat3 与 f64 类型标量；
下述公式按实际路径取。8 项结论（7 项原垫片不等价已修，
1 项等价）：

1. normalize 家族 ❌→✅：glam `self * length_recip()`
   （`1.0/length`），normalize_or/try_normalize 守卫为
   `rcp.is_finite() && rcp > 0`；垫片原除法形末位差
   1 ulp（探针向量实测），且 INFINITY 输入
   normalize_or_zero 原得 NaN、glam 得 ZERO。Quat/DQuat
   normalize 同改倒数乘；Quat inverse glam 仅 conjugate
   （假设已归一），垫片原除 length_squared 一并改。
2. dot 求和序 ❌→✅（Vec4/Quat）：SSE2 dot4 为
   `(x+z)+(y+w)` 分组，垫片原左结合差 1 ulp；Vec2/Vec3
   标量左结合 `(x+y)+z`、DVec4 左结合，原垫片已同形。
3. sin_cos ❌→✅：from_angle/from_axis_angle/
   from_rotation_* 改 `sin_cos` 配对（原分开 sin/cos；
   本机 libm 两路结果相同，配对形与 glam 一致，跨平台
   libm 差位仍是残余风险，无法在本机消除）。
4. any_orthonormal_vector ❌→✅：glam 为 Pixar 式
   （sign=signum(z), a=-1/(sign+z), b=x*y*a,
   `(b, sign+y*y*a, -y)`），垫片原分支 normalize 形
   给出完全不同的正交向量（虽亦正交归一）。
5. Mat3/DMat3 inverse ❌→✅：glam det=`z·(x×y)`
   （垫片原 `x·(y×z)`，探针向量差 2 ulp），伴随阵
   乘 `det.recip()`；determinant() 同改。转置与缩放
   先后逐元素同比特。
6. Quat mul_vec3 ❌→✅：glam 展开形
   `v*(w*w-qv·qv) + qv*((v·qv)*2) + (qv×v)*(w*2)`，
   垫片原 `v+2·qv×(qv×v+w·v)` 差多 ulp。Mat from_quat
   改 glam x2 展开形（与原 `2*(...)` 形除次正规/溢出
   边缘外逐比特等价，因 ×2 精确）。
7. min/max/clamp NaN ❌→✅：glam 标量/SSE2 均为
   if 形（`a<b ? a : b`），NaN 在左被吞、在右传播，
   clamp=`max(min).min(max)`（NaN 输入得下界）；
   垫片原 f32::min/max 忽略 NaN、f32::clamp 语义
   不同。min_element/max_element 同改 if 形嵌套。
8. is_normalized ❌→✅：glam `|length_squared-1| <= 2e-4`
   （f32/f64 同阈值），垫片原 1e-4；边界向量
   （差 1.5e-4）原判 false、glam 判 true。

残余：sin_cos/sqrt 的 libm 平台差、FMA 收缩（rattle
后端是否生成 FMA 未核）不在本审计可消除范围。

## 剩余 glam 墙（垫片外）

1. **转换器 parser：`Vec4::select`/`Vec3::select` 拒收**
   （29 处）——需 parser 允许 select 作关联函数名，
   或预扫描改写。垫片侧已备好，probe07 直编 .rt 验证。
2. `Vec4::floor`/`Vec2::min`/`Vec3::try_normalize` 作
   函数指针传给 map/fold：垫片有同名方法，转换器打印形
   未验（probe 未覆盖，主体转换时逐墙）。
3. derive 面：symplect3d 结构体含 Vec3 字段的
   Debug/PartialEq/Default 派生依赖垫片类型同名派生——
   垫片已 derive Clone/Copy/Debug/Default/PartialEq
   （Quat/Mat Default 手写 IDENTITY，与 glam 一致）；
   Hash/Ord glam 本身亦无，不在面内。
4. `glam::` 全路径引用（foam.rs `glam::Mat3::IDENTITY` 等）：
   垫片模块名即 glam，转换器路径映射未验。
5. 未做类型（Affine*/Mat2/IVec3 等）：src 零用例；
   tests/examples 若引入再补。
