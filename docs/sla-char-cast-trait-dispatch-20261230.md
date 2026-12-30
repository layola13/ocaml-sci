# char cast trait 派发修复

bob 的 text.rt:213 `put!(*out, b as char)` 错选 Piece for u32，导致 Tight 解压后的 JSON key 打成十进制码点。

本批在 parser 记录 cast 的 written char 目标（物理 span 防不同模块同 offset 混淆），async 的 trait 方法重命名使用 char 目标，lowering 的 primitive 派发复用字符身份检查。保持 U32 ABI，不改 SA 后端/bob。

本地 char_cast_trait_dispatch、numeric_char_param_field、numeric_char_fmt、native_float_format_gate、numeric_f64_extreme：5 passed; 0 failed。

unchanged bob 默认阈值 build exit0，epoch108，fsin fallback=1；`eval --json bob-smoke.pipe` exit0，输出为可解析的 `{"ok":true,"elapsed_ms":0,"parts":{}}`。空 parts 仍需调查，不声称几何导出/渲染成功。

完整 char_trait_dispatch（别名、if、chars iterator、ASCII 方法链）尚未全支持，本批只修已定位 cast/literal 路径。

用户最新授权：允许实现 &mut 返回，旧 native 一律冻结约束被取代；仍不修改 SA 后端、不查 Rattle 证明、以具体返回来源/实际运行小回归逐项放行，不直接删除所有借用门。
