# pc-thin AGENTS

## welcome demo 反复修改总结的经验（2027-01-02）

1. 参数必须逐项抄原版，不原创。灯面 scale/emissive/diffuse、bloom blurLevel、
   neutral tone mapping、fitFov 全是漏抄原版 example.mjs 才反复调。
   移植前先通读原例，逐项对表，缺一项就记缺口，不许自己发明参数凑效果。
2. host 直通名必须名实相符。pc_setLocalPosition 误用世界坐标 setPosition，
   body 每帧被钉回地面、倒影却正常动，现象误导排查。extern 名即契约，
   实现必须与 PlayCanvas 同名 API 语义一致。
3. 缓存会伪装成逻辑 bug。改 host/logic 后必须 bump demo index.html 里
   import 的版本后缀，并靠 serve.py no-store，否则浏览器跑旧代码，
   extern 未实现、init 抛错、画布黑/冻结。
4. extern 完整性要机器核查。区间替换曾误删 pc_logo_point/mesh/place 三个
   host 函数。改生成器后逐个核对 host/pc.rt 全部 extern 在
   host/pc.rt 都有 // js: 模板定义，grep 循环通过才算完。
5. 自己截图对比原版再汇报，不让用户当测试员。修复后自己打开公网页面、
   截图、与原版对照、再修复，循环到对齐才汇报。
6. rt 目前只是 sla 装饰层：lowering 是剥离 pub/mut/unsafe/Mutex，
   不是抽象展开，表达力等于 sla。真问题在 API 表面（magic ID、位置参数、
   全局状态散放），不在语法装饰。后续要么让 rt 真正高一层
   （struct/enum/具名属性/Vec3/Color，rt2sla 展开），要么承认 sla 直写。
   在用户定方向前不扩 rt2sla 超集。

## 流程红线（用户令）

- 源码用 .rt 写，走 rt→sla→sa→js/wasm，不直接手写 .sla；
  main.sla 顶部 AUTO-GENERATED 标记，不手改。
- extern 链接导入：demo main.rt 只 `use pc;`，extern 声明只剩 host 一份。
- JS 仅允许链接 PlayCanvas 底层引擎，其他不能写壳；逻辑在 rt 里；
  extern 仅直通 PlayCanvas 接口；logic.mjs 由 RT 生成器
  tools/gen_js.rt 内联 host/pc.rt 模板生成，无 host 文件（见文末）。
- 按官网原组织方式 examples/src/examples/<类>/<例>/，支持所有 demos，先完成底层薄映射。

## thin 去除令（2027-01-02 17:32 用户令，19:00 全部去掉）
- 去掉 rt 薄包装口径，全部用 RT 写，去掉共享 thin host。内核不许藏 JS：
  thin 439 行曾藏资产表/prop表/frame路径表/area light/planar反射等逻辑，
  rt 只剩少量代码。改：JS 只留 import 转发（import playcanvas + 注册 extern），
  逻辑全进 rt；extern 一一对应 PlayCanvas 原 API，参数在 rt 里逐项写。

## 禁止 py 生成器（2027-01-02 18:50 用户令）
- 禁止出现 py 生成器，用 rt。生成器是 RT 程序 tools/gen_js.rt，
  编译 rt→sla→sa→js 后由 tools/run_gen_js.mjs 做字节 IO 转发
  （只读 main.rt/host/pc.rt、写 logic.mjs，无逻辑无模板）。

## 彻底不要薄包装（2027-01-02 19:12 用户令）
- JS 里不许藏逻辑表/分发（原 host 模板面）：frame 路径表、light kind
  分发/area LUT 配置、材质名表、planar 搭建、logo 几何、ASSET/
  setProp 表全部迁 RT，改具名 extern（212 个，一名一 PlayCanvas
  字段/方法/资产），参数在 main.rt 逐项写；JS 只剩 import 转发 +
  一行式直通 + 引擎引导（canvas/Application/Draco/注册/init/tick）。
- async 顺序也在 RT：area LUT fetch/ready/apply、planar import/
  ready/搭建/逐帧更新、anim 模型+clip ready 后建状态图，全是
  main.rt tick 状态机；JS 只提供 fetch/import 与 ready 查询转发。
- 算术在 RT：roughness→glossiness 换算、emissiveIntensity 倍增
  （milli getter）、顶点色 255 缩放、logo 几何/法线全在 main.rt。

## 不要任何包装（2027-01-02 19:18 用户令）
- host.mjs 已删，pc_* 转发层已删。包装仅允许在 RT：host/pc.rt 每条
  extern 带 `// js:` 模板，写明 PlayCanvas 原 API 表达式（$0..$n 为
  main.rt 里写的实参）；细节全在 main.rt / host/pc.rt，JS 侧 0 包装。
- tools/gen_js.rt 是 RT 转译器：main.rt -> logic.mjs，调用点内联展开
  模板，生成 JS 只有直接 PlayCanvas 调用（new pc.Entity()、
  car.setLocalPosition、app.scene...、mat.diffuse.set...），无 pc_*
  名、无 host 表、无句柄表；RT 句柄就是 JS 真对象。材质 extern 收
  材质，实体取材质用 pc_render_material（entity.render.material）；
  render 组件创建显式传材质 pc_addComponent_render_box(e, mat)。
- 生成器单遍扫描 pc.rt 建哈希索引（Vec<i64>）；逐调用扫描 pc.rt 会
  SA 堆泄漏 panic（实测）。byte IO shim tools/run_gen_js.mjs 只读写
  字节。build-rt.sh 仍跑 rt2sla + build-sla 做 SLA/SA 验证，logic.mjs
  由 gen_js.rt 生成（不再是 sa build-js 的寄存器机产物）。
