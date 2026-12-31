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

## 未审计面（比特等价口径，登记不假装）

与 glam 0.30 标量公式逐比特对拍**尚未做**（验收无 rustc，
oracle 只能 python 浮点复算 + 已知恒等式）。已知可能差位：

1. normalize/normalize_or/try_normalize：垫片 `self / length`；
   glam 可能 `self * length_recip`（倒数乘），末位可差 1 ulp。
2. dot/length_squared 求和序：垫片左结合 x+y+z(+w)；
   glam 标量路同形但未核源码。
3. from_angle/from_axis_angle/from_rotation_*：垫片分开
   sin()/cos()；glam 用 sin_cos，平台 libm 结果可差位。
   （symplect3d 注释亦自承 from_rotation_z 跨平台舍入不同。）
4. any_orthonormal_vector 分支选择与 glam 原算法未核。
5. Mat3/DMat3 inverse：垫片 cross 伴随阵 × 1/det；
   glam 展开式运算序未核。
6. Quat mul_vec3：垫片 `v + 2·qv×(qv×v + w·v)` 形；
   glam 展开形未核。from_quat 公式为标准形，未核运算序。
7. min/max/clamp 的 NaN 语义随标量 f32::min/max（rattle std
   与 Rust 同为忽略 NaN 的 maximumNum 形，未实测 NaN 输入）。
8. is_normalized 容差：垫片 |len²−1| ≤ 1e-4（glam 同为
   1e-4 量级，未核确切式）。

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
