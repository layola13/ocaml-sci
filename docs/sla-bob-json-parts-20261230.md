# bob JSON parts 修复

前置 epoch108：`part = box(1,1,1)` 普通 eval 报 parts=1/F=6；JSON 却 parts={}。

缩例 string_tuple_append：循环创建 `let out: &mut String = &mut pj`，调用 `part().0.put_to(out)`。原先 build0/runtime1。SA 显示写入临时 pair 后，循环外仍读取 pj 的原 buffer、len0。

根因：collect_carried 未把 Ref_mut 的外层标识符列为循环携带；借用创建在调用 floor 外，未同步 pair 回原字符串。修复把外层 mutable borrow 加入携带集合，并让 ref_value_addr/ref_place_addr 复用已有 str_pair_homes。字符串每次读取稳定 home，不依赖临时 writeback drain。

验证：

```text
python3 tools/slafix_regressions.py string_tuple_append string_result_map_capture box_string_mut_alias char_cast_trait_dispatch impl_trait_block_scope borrow_escape_local_use dyn_borrow_escape
7 passed; 0 failed
```

unchanged bob 默认阈值 build exit0，epoch109，fallback1 fsin；box/cube eval --json 都 exit0：

```json
{"ok":true,"elapsed_ms":0,"parts":{"part":{"faces":6,"watertight":true,"volume":1,"bbox_min":[-0.5,-0.5,-0.5],"bbox_max":[0.5,0.5,0.5]}}}
```

未改 bob/SA 后端，无严格证明调查。导出、渲染、广泛 pipe 尚待验证，完整套件走 GHA。
