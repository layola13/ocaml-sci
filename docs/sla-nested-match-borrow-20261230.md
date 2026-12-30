# Nested borrowed match payload homes（epoch121）

## 根因与范围

原版 bob `lang.rt:1437` 的 `if let Some(Value::Mesh(m)) =
self.pos.get_mut(0)` 由 parser 拆为条件 match 和独立提取 match。
条件内的借用 binder 存在 ref_slots，提取链中的 reference let
存入 ref_params；旧 lower_match 没识别这两种形式，清零 Arc
payload，随后 clone 空 handle signal11。只识别借用不足：提取
match 仍按 owned Rc 返回，会复制 handle 且 replace 写不到原槽。

现在共用借用识别；仅 parser 合成的 nested-pattern 提取 match
直接返回 payload binder 时保留 Ref 类型/home。type-only block
环境镜像 reference let 的 pointee 类型，不修改 live ref tables。
Rc slot 读取与 compat deref、aggregate slot 写回、array 提取和
Vec branch expected type 同步支持。普通 owned match 不改复制/
消费 ABI；plain Ident 不能因复用的 ref_params 名字误判借用。
不改 parser、bob、SA 后端，不扩堆，不关闭优化；DBG 输出已移除。

## 小回归与原版验收

新增 Arc 两次 replace（原 slot 可见）、Rc 八次读取（strong_count
始终正确且退出归一）、aggregate/Vec 写回与 nested array、
Box<Vec> 显式 clone 独立性、owned Rc match。加邻接与拒绝门，
默认10/10、SLA_MOVE=0 10/10；native/compat mutret 门28/28。
dune build -j1 bin/main.exe test/test_sla.exe、diff --check 通过。

unchanged bob pin 689603988d84789473f795b675bbe93106859ee0，
冷编译 exit0/fallback1（fsin 走 assembler fallback）。cube、
cylinder、sphere、torus、boolean、assembly 六命令均 exit0、
JSON ok:true、parts 非空；assembly --scene 保留 base/ball。
12份最新 GLB/OBJ 已实际校验 chunks/accessors/索引/法线、
OBJ 面/bbox/面积/体积，证据：
`/mnt/e/projects/bob-models-20261230/geometry-validation-121.json`。
boolean 76面/genus1/volume6.447；sphere 288面/volume4.071。

仍非完整 bob 验收：fast16x16 exit0/PNG存在，但解码 RGB extrema
全部0；trace16x16 exit160且无成功产物。STEP/SVG/spec与其他
入口仍须新构建复验，274 crates/1042 tests 执行证据仍另账。
全量只走 GHA；前一提交6c957d6 GHA52742206582 全绿。

## 给主线 epoch104 的摘取交接

独立分支 `xiaomao-sla-syntax-fix-20261230`，0ebee24之后已推：

- 54071be：packed to_vec/into_bytes 大栈快照改 heap scratch；
  GHA52739190806成功。
- 85d8512：Rc/Arc::new 消费 named Box/RefCell owning payload；
  GHA52740429170成功。
- 6c957d6：fixed-array map 结果按输出元素分配（16字节输入home
  被72字节V3结果覆盖）；GHA52742206582成功。

前两笔覆盖 materialisation 栈溢出与 owning payload 退出双释，
第三笔覆盖 sphere/torus triangulation 崩溃。本页借用 match 补
boolean，但不冒认 fast 图像/trace 已正确。主线保留 Vec<u8>
bounded retain+warning 口径时须自行复验整程序，不直接搬全版本
号或把这里的 fallible reserve 契约覆盖主线适配。--c-float 默认
off、stack_alloc_nozero 后端工作不在本修复范围。
