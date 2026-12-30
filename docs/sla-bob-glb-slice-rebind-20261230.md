# bob GLB 读取：切片分支重绑定

前置 epoch110：cube GLB 导出0，Python 解析 JSON/bin 正常，但 inspect229，报 broken/cut short。

诊断只在 /tmp/opencode/sla-audit-20261230/bob-glb-diagnostic-110 副本加日志，原 bob 未改。发现 gltf_text json=860/bin=648，Json tokens=135/open=0/bad=false，accessors/nodes/meshes/scenes 均有值；Gltf.values 的 b 在 `if k == 0 && b.is_empty() { b = self.bin; }` 后仍 bytes=0。切片赋值生成新环境绑定，但分支环境丢弃。

修复：carried Slice_ty 以独立16字节 pair home 贯穿分支/循环；读/借用加载当前pair，赋值存ptr+len。slice let 用独立寄存器key复制pair，避免 `let copy=view` 重绑定污染另一绑定。原 slice loop 冻结由真实pair状态实现替换，未删除逃逸/类型检查。epoch111。

```text
python3 tools/slafix_regressions.py slice_branch_rebind slice_loop_rebind slice_branch_alias_independent extend_slice extend_slice_param empty_slice_last vec_u8_slice_gather vec_slice_spec borrow_escape_local_use borrow_escape_asstr_return borrow_escape_store dyn_borrow_escape char_trait_dispatch
13 passed; 0 failed
```

unchanged bob 默认阈值 build0，inspect cube.glb exit0：part faces12/verts8/tris12/watertight=true/volume1/surface_area6。render16x16仍235堆耗尽，留待独立修复，未扩堆或改SA后端。

此前 JSON修复16aca77 GHA52718411083 success；字符ad44d7a GHA52720124193正在运行。
