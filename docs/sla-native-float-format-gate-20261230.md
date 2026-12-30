# native / Rattle 浮点格式兼容门

基线含 epoch100 格式化改动。GHA 52713779276 报 float print shortest / exponent forms / inf nan 三例失败，输出变为 Rattle Display 口径。

修复：在实际 lowering 调用点按兼容模式选择 helper，native 调用原 sa_fmt_f64_shortest_into；Rattle 调用新 __sla_fmt_f64_shortest_into。不能在最终 helper 拼装处读取全局模式，它可能已被内部源码解析重置。numeric_f64_extreme 原本没有 @rattle_compat 却验证 Rattle 文案，本批补声明。

验证：native_float_format_gate、numeric_f64_extreme、numeric_f32_shortest、impl_trait_block_scope 四例 exit42，4 passed; 0 failed。

边界：本机 CLI 的原后端 formatter 在大数/非有限值探针仍有既有问题，未修改 SA 后端，也未声称三项 GHA 全部修绿；完整测试由推送后的 GHA 复验。

bob 当前 epoch106 实测：默认阈值 build exit0，cube eval --json exit0，但输出包含字符码数字串，不是合法 JSON，parts 为空，尚未全部跑通。下一步 char 与 u32 trait 派发身份修复（text.rt letter 中 b as char 错选 u32 Piece）。
