# Borrowed home cleanup（epoch128）

## 根因与修复

epoch127 正确恢复了 lexical block 的 ref_params 名称表，但
Block_stmt/For/While 在 lower_stmts 返回后才清理新增局部变量。
aggregate/Vec/array 的借用 binder 直接绑定 pointee home，没有
ref_slots 身份；恢复名称表后 cleanup 把它当作 owned 值释放。
同名 owned shadow 还可能继承恢复后的外层借用名称而漏释放。

借用 home 现在复制到独立 pointer register 并登记 borrow_regs。
release_owned_locals/release_overwritten 按 register 身份跳过借用，
名称级豁免只用于原始参数 register。不能标记 owner 的 register：
否则 owner 的正常 drop 会被一并跳过。ref_slots 的 load/store ABI
不变，名称表仍恢复，不放宽 borrowed dyn escape 或 native 安全门。

## 验证

修前五例 block/Vec/tuple loop/loop edges/owned shadow 均 exit2；
修后新增七例含 fixed array、3000 次 owned drop，默认及 move0
各11/11（另含 deep drop、scope restore、nested match、dyn reject）。
Rc strong_count 检查借用不 decrement，owned scope/iteration 仍 drop。
另一个邻接批次含 borrow rejects、Box/Rc payload、each_ref 与 String
overwrite 为11/11。dune build、git diff --check 通过。

固定原版 bob 689603988d84789473f795b675bbe93106859ee0 未改；
与下一笔 String overwrite 补丁联合冷编 exit0，9.05s，fallback1
仅既有 fsin。此前 sphere/torus/assembly OBJ exit-11，探针在
Mesh_face_normal 读到字符串 smooth: 覆盖的 face buffer。联合修复后
六模型12份 GLB/OBJ 全部 exit0、完整 stdout JSON 解析、ok:true，
实际 geometry validator 通过（index、finite、bbox、normal、OBJ
area/volume、assembly base/ball）。cube STEP5788bytes/155entities，
SVG XML通过/10paths。联合产物不是单独本笔全 bob 通过的证据。

证据目录 /mnt/e/projects/bob-models-20261230/：
commands-128-borrow.json、geometry-validation-128-borrow.json、
各 *-128-borrow.glb/obj/log。后续 String 提交更改 epoch，需明确区分。

上游小批量 PLY/OFF/a_part_goes_round 通过；AMF/DAE 已不崩溃，
但 metadata/node name 变为 11210897116101，仍失败，未闭环。
SVG pocket、全入口/语料执行 sweep、像素 oracle 仍未完成。
全量由 GHA 执行，不把局部/联合验收记为完整CI。

历史 CI 回读：epoch127 run52776102606 success；epoch126
run52771758080 cancelled，不能记为通过。主线摘取保留 bounded
Vec<u8> retain+warning 契约；c-float 默认 off；不动 SA 或默认堆。
