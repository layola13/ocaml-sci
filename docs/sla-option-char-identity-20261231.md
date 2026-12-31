# Option<char> identity and payload dispatch（epoch131）

## 根因与通用修复

epoch130 已修 XML chars/match/block-tail，但原版 bob 的
test_names_that_are_no_identifiers 在 USDA 读入名称时仍得到
`say 34<233>34`，而非 `say "<é>"`。Json::name 使用
char::from_u32(n.u32()).unwrap_or('_')：mono 将 char 限定名归一为 u32，
lowering 的字符身份分类又不认识 Option payload，因此 Piece 走数值实现。
独立 Tag char/u32 小例原exit1，修后exit42，不改bob或SA后端。

- 保留 builtin char::from_u32 的书写限定名；不改 runtime tag/layout。
- char_vars 从scalar marker扩为Option包装深度，0是char，1是
  Option<char>；支持Some、unwrap/expect/default、copied/clone、map、
  and_then、try、if/None、借用、字段、参数、返回值和词法别名。
- parser 在类型擦除前记录参数/字段包装深度；显式let注解按物理span
  登记，显式u32/Option<u32>清除字符身份。返回值按声明物理span登记，
  避免同名但不同impl的返回类型串扰。模块/mono保留这些span。
- Option闭包的payload binder使用receiver的身份，清除外层同名
  数值/字符标记；None/default分支与方法结束前恢复外层表。
  默认值是char并不能让Option<u32>变为Option<char>。

## 独立验收

6新增case：compat from_u32/Unicode/实际字符串/派发/显式u32反例；
native from_u32响亮拒绝；native/compat Option的alias/shadow/copied/
参数/字段/函数及同名impl返回/显式注解/None/nested Option/try；
native/compat map闭包遮蔽、格式内容和外层身份恢复。
另测map、and_then、filter、is_some_and和map_or默认分支。

- dune build bin/main.exe test/test_sla.exe与diff --check通过。
- 默认/SLA_MOVE=0各22/22相关小批量通过，日志
  `/tmp/opencode/sla-audit-20261230/char-option-131-{default,move0}.log`。
- unchanged bob pin `689603988d84789473f795b675bbe93106859ee0`、status空。
  最终epoch131冷编exit0，单次10.01s（与小回归并行，不作性能结论）；
  fallback1仅既有fsin。二进制`/tmp/opencode/sla-audit-20261230/bob-131-run`。
- 原版test_names_that_are_no_identifiers/test_amf/test_dae/test_usda/
  test_usdz 5/5：前者包括USDA的全部6个原始名称和后续DAE名称，
  其他项包含颜色、体积、法线、ZIP和USDZ对齐断言。
- 六模型cube/cylinder/sphere/torus/boolean/assembly的6个命令exit0，
  完整stdout JSON ok:true、parts非空且watertight；12份新GLB/OBJ真实
  index/finite/bbox/normal/area/volume验证通过，assembly保留base/ball。
  证据`/mnt/e/projects/bob-models-20261230/commands-131.json`及
  `geometry-validation-131.json`，不复用epoch130产物。
- epoch130完整GHA run52877886314已独立回读success。本笔完整测试走
  独立修复分支GHA，本地仅相关子集。

## 保留门与未闭

char::from_u32合法性仍为原有compat always-Some降级warning，native仍
响亮拒绝；本节不是标量合法性实现。原有native chars禁用门不变。
尝试Option.as_ref().copied()发现既有`__sla_opt_ref_u32`未声明错误，
未改成静默通过；本节copied验的是Some(&char-place)路径，不虚称
as_ref完整可用。Result<char>、完整泛型类型别名身份等未做全组合证明。
SVG pocket分段、全入口/语料执行sweep、PNG逐像素oracle、直接local
&mut String alias长度缓存仍未闭，不称全部bob/格式套件通过。
不扩堆、不停释放、不全局放宽安全门；bounded Vec<u8> retain+warning
与c-float默认off契约保留。
