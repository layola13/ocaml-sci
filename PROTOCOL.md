# pc-thin 薄接口 v1（bevy 架构 + rt-sla-sa-js/wasm + PlayCanvas HTML）

流程（用户 2027-01-02 纠正）：用 .rt 写 → rt 转 .sla → sa → js/wasm。
不直接手写 .sla；.sla 是中间产物。

分工：rt/SLA 侧是 bevy 式 World（static mut 状态 + tick system），
每帧 Extract 成标量行；JS host 薄层把标量行同步成 PlayCanvas
Entity/Component。引擎渲染、资产、后效全归 PlayCanvas 本体，
SLA 不碰 DOM/GPU，JS 不写游戏逻辑。

## SLA 导出（--lib 库形态，不自动跑 main）
- `init() -> i32` 归零重置
- `tick(dt_micros: i32) -> i32` 返回帧号；角度按 dt 比例步进
- `entity_count() -> i32`
- `get_scalar(entity: i32, field: i32) -> f64`

## field 表（entity 行）
| field | 含义 |
|---|---|
| 0-2 | position xyz |
| 3-5 | euler xyz（度，PlayCanvas setEulerAngles 口径） |
| 6-8 | scale xyz |
| 9 | kind: 0 box 1 sphere 2 plane 3 capsule 4 cylinder 5 cone 6 torus 10 directional-light 11 point-light 12 spot-light 13 camera |
| 10-12 | diffuse / light color rgb（camera: fov, near, far） |
| 13 | emissive intensity / light intensity（camera: clear r） |
| 14-16 | emissive rgb（point/spot: 14=range, 15=spot angle 度；camera: 14-15 clear g,b） |
| 17 | metalness |
| 18 | glossiness |
| 19 | visible（0/1，缺省实现返回 1） |

跨界只传标量；String/Vec/struct 不映射 JS 对象，ownership 在 SA 侧。
wasm 形态同签名（小火车守 host/glue），JS 形态先行验证。

## 例子台账
humanoc playcanvas 分支 c26af8f 共 20 例（examples/playcanvas_*），
逐例移植到本协议，状态见 LEDGER.md。资产（GLB/纹理）由 host
按 URL 加载，不进 SLA；后效（bloom/taa/fog 等）由 host 按
例子配置开 PlayCanvas 本体功能，参数可经 get_scalar 驱动。

## rt 入口（科莫多确认 2027-01-02）
- 顶层 `pub fn init/tick/get_scalar` 不改名；static 状态 `pub static X: Mutex<i64>` / AtomicI64 / 裸 static。
- extern: `unsafe extern "C" { fn pc_entity() -> i32; }`，调用包 unsafe{}。
- extern 只吃标量/指针：f64 参数走 i64 bits（host 侧 f64() 解 bits），f64 返回/f32 不支持，返回值用 i32 handle。
- 链：assemble_rt → rt2sla_rt --p0 → sla 前端 build --dump-sa → sa_utf8 → sart build-js --lib。
- rt2sa 转译器待科莫多推分支交接；前端本地 xiaomao-sla 3bcdffe。
