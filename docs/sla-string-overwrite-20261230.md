# String initialized pair replacement（epoch129）

## 根因与通用修复

通过 &mut String、field/index 写入已初始化 String pair 时，旧
lowering 仅复制/存储新 (ptr,len)，未释放旧 buffer。原版 bob 的
files Fill::one 与 text Piece 反复拼接，复杂 PLY/OFF 在默认堆
exit235；最小 append(out:&mut String){*out=format!("{}x",*out);}
24000 次同样 exit235，live heap 约234MB。不改 bob 或扩大堆。

replace_string_at 先完整求值 RHS，再复制独立 owned bytes，然后
释放当前旧 buffer、存新 pair。durable 不等于独占，不能直接共享
RHS 后释放旧槽；自赋值、另一字段别名、RHS 读写同一槽均要安全。
已 moved 的 field 不再次释放。构造 store_value_at 不读取/释放
未初始化内存。直接 substring borrow 仍 BorrowEscape，不放宽门。

此修复使 heap reuse 暴露借用 Mesh/face 被误 drop；前置提交
81e936f（epoch128）已修 home 身份，不以停止释放来掩盖。

## 验证与范围

新增8例覆盖 native/compat 24000 次ref覆盖、ref push、field、array
index、自赋值/独立字段和元素、RHS副作用一次求值、view负例。
epoch129 默认/move0各12/12（另4例借用清理与owner String邻接）。
dune build、diff --check 通过。原版 bob 固定
689603988d84789473f795b675bbe93106859ee0、status空，冷编exit0，
9.00s，fallback1为既有fsin。

原版 test_ply/test_off/test_a_part_goes_round 3/3，通过结构、颜色、
体积和 inspect 回读断言。六模型 cube/cylinder/sphere/torus/boolean/
assembly 的12份 GLB/OBJ 全部exit0、完整JSON解析、ok:true/非空parts，
实际几何验证12/12：index/finite/bbox/normals/OBJ area/volume，assembly
保留base/ball。产物 /mnt/e/projects/bob-models-20261230/*-129.glb/obj，
证据 geometry-validation-129.json。联合前版本128-borrow还有cube
STEP5788bytes/155实体、SVG XML/10paths证据，未当129独立复验。

AMF/DAE 不再崩溃但名称为数字，仍未通过原版断言；SVG pocket、
全入口/语料执行sweep/PNG逐像素oracle尚未完成，不称全部bob通过。
direct local &mut String alias 后 out.len() 的缓存偏差仍未修；本笔
RHS效果正例使用函数 ref 参数，不虚称覆盖该直接alias问题。
完整CI随独立提交在GHA执行。SA后端/默认堆/优化开关未改；主线
摘取保持bounded Vec<u8> retain+warning及c-float默认off。
