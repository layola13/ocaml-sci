# Array each_ref borrowed element layout（epoch122）

## 根因与修复

原版 bob render.rt:5067 的 `four(...).each_ref().map(...)` 输入是
四份切片的64字节 `(ptr,len)` 数组。旧 each_ref 新建32字节指针
数组，但 Ref<Slice> 的 closure/slice_pair 消费双字布局；第四项
长度读取0，span 触发 panic(32)，整程序 exit160。

compat each_ref 对 Slice 元素保留 pair home，返回 Ref<Slice>
元素类型，与既有 static_ty 一致；array_elem_stride 对借用切片
显式使用16字节。邻接测试还发现 array map 将薄引用的 slot 地址
当成 pointee 地址交给闭包：现在薄引用先 load，切片/字符串双字
引用保留 pair 地址。无业务名称特判，不修改 bob 或 SA 后端，
不扩堆、不关闭优化。native each_ref 仍响亮拒绝。

## 证据

- 最小原例从 exit160 变为42；新增切片值/长度、重复 each_ref、
  空切片、primitive/aggregate/reference/空数组与 native 拒绝。
- 新例加 array-map/nested-match/deep-drop 邻接，默认10/10，
  SLA_MOVE=0 10/10；dune build 与 git diff --check 通过。
- unchanged bob pin689603988d84789473f795b675bbe93106859ee0：
  冷编译 exit0/fallback1（fsin）；trace16x16 spp1 exit0、JSON
  ok:true，PNG RGB extrema 0..207、112种颜色。这里只证明有效
  非黑渲染内容，不冒認逐像素 oracle 一致或全部渲染路径正确。
- cube/cylinder/sphere/torus/boolean/assembly 六命令 exit0，JSON
  ok:true/parts非空；12份最新 GLB/OBJ 几何实际校验通过，assembly
  保留base/ball。证据目录 `/mnt/e/projects/bob-models-20261230/`，
  `geometry-validation-122.json` 与 `cube-trace-122.png`。
- 前一笔600bbd6 GHA52751154370确认全绿；本笔完整CI单独登记。

fast16x16 仍全黑；STEP/SVG OOM、spec shapes、convert 与完整
crates/tests sweep 尚未闭合，不宣称全部 bob 验收通过。
