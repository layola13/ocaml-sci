# Fixed-array map 结果布局（epoch120）

compat container spelling `__SlaArr3_u32::map` 按输入sl_size分配
16字节结果，但bob `Mesh::even_mesh` 的闭包返回24字节V3，实际
三次写入72字节。第二个V3覆盖局部vs home，第三次读取把0.5的
浮点位模式当指针，地址0x3fe0000000000048 signal11。

结果home现在按第一个闭包结果的元素类型/数组长度分配，后续
结果保持同一类型；仍逐元素立即存储，不延迟到后续闭包调用后。
空数组沿用静态闭包返回类型，没有执行闭包。只改SLA，不改bob、
SA后端或默认堆。新增growing V3和widening primitive回归，加
邻接默认6/6、SLA_MOVE=0 6/6；原最小local-Vec例exit1，修后42；
dune build、git diff --check通过。

unchanged bob epoch120冷编译exit0/fallback1。cube、cylinder、
sphere、torus和assembly GLB+OBJ五个命令全部exit0/ok:true，
assembly使用--scene保留base/ball。实际10份最新产物已校验
GLB chunks/accessors/索引/法线和OBJ面/bbox/面积/体积，结果在
/mnt/e/projects/bob-models-20261230/geometry-validation-120.json。

仍非完整验收：fast16x16 exit0但PNG解码全黑；boolean在Args::base
的Arc clone对空handle执行atomic_add时signal11，需另笔定位。
trace、STEP/SVG、spec及其他入口仍待最新构建验收。

前一提交85d8512 GHA52740429170全部成功：test_sla1853/1853、
sla_def_cache774/774。274 crates/1042 tests执行证据仍另账，
本提交完整测试只走GHA。
