# Lexical statement-block tail identities（epoch130）

## 根因与通用修复

原版 bob Xml::put_to 的 chars → scalar match → 尾 if 路径把
`plate` 输出成 `11210897116101`。chars 初始绑定的 char 身份正确；
循环体先调用 lower_stmts_gen，finish 恢复 char_vars/ref_params 等
作用域元数据后才 lowering body.tail，因此尾 if 内错误派发 u32 Piece。
宏换成直接调用仍复现，不是宏或 bob 业务逻辑问题。

lower_scoped_stmts 将 statement-block/while/range-for/key-for/arena/test
的尾表达式纳入同一作用域；compute_borrow_writes 也包含 tail。
已有 block/loop/test owned cleanup 通过回调在 metadata 恢复前执行，
借用身份与所有权登记保留。tail 后才恢复外层表，避免内层名称泄漏。
函数/value-block 的结果传递路径保持原处理，不按业务名字特判。

## 独立验收

- 新增7例：compat chars+match+尾 if，macro/direct 调用，XML 转义、
  Unicode、显式 u32；native 的对应 char literal/range 路径；native/
  compat block/while/range/key-for/arena 遮蔽和 aggregate reference；
  native/compat 尾表达式 exclusive-borrow 拒绝；尾分支局部 dyn capture
  外逃拒绝。native chars 本身仍是既有不支持门，不虚称新增支持。
- epoch130 默认/SLA_MOVE=0 各21/21，含既有 char literal/cast/参数/字段/
  方法链、borrow home loop/drop、String overwrite 和 dyn 安全邻接。
  日志 `/tmp/opencode/sla-audit-20261230/char-tail-130-{default,move0}.log`。
- dune build bin/main.exe test/test_sla.exe 与 diff --check 通过。
- unchanged bob pin `689603988d84789473f795b675bbe93106859ee0`，status 空。
  epoch130 冷编 exit0，单次9.65s；fallback1仅既有 fsin，不改SA后端。
- 原版 test_amf/test_dae/test_ply/test_off/test_a_part_goes_round 5项通过，
  AMF/DAE 包含名称、颜色、体积、法线和 XML 内容断言。
- 六模型 cube/cylinder/sphere/torus/boolean/assembly：6次命令exit0，
  完整 stdout JSON 均 ok:true、非空且 watertight parts；12份 GLB/OBJ
  真实文件通过 index/finite/bbox/normal/area/volume 验证，assembly 保留
  base/ball。证据 `/mnt/e/projects/bob-models-20261230/commands-130.json`
  与 `geometry-validation-130.json`，不是复用epoch129产物。

## 范围与未闭项

扩展原版 test_names_that_are_no_identifiers 仍失败：USDA displayName
`say "<é>"` 变为 `say 34<233>34`，尚未执行该项后续DAE名称断言。
与 AMF/DAE 标准场景通过区分，不宣称完整格式套件通过。
SVG pocket、全入口/语料执行 sweep、PNG逐像素oracle、直接local
&mut String alias长度缓存问题仍未闭。不扩堆、不停止释放、不全局
放宽借用门；bounded Vec<u8> retain+warning/c-float默认off保持。

前一笔epoch129完整GHA run52784890354已独立回读success（包括test_sla
及defcache）。本笔完整测试由独立修复分支推送触发GHA，本地只相关子集。
