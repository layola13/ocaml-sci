# impl Trait 分支局部返回修复（2026-12-30）

基线：xiaomao-sla dda47c5 epoch100。独立分支：xiaomao-sla-syntax-fix-20261230。

目标先补语法支持，最终继续 unchanged bob 验证；不改 bob/SA 后端，不推进严格证明，native &mut 返回冻结。

## 根因与修复

合法形 `fn make(...) -> impl Value { if ... { let item = Item {...}; let alias = item; alias } else {...} }` 原先拒绝：`function tail has type Item, expected __BtDyn_Value`。

sla_async.ml 的 coerce_dyn_ret 递归分支尾时只使用外层环境，遗漏分支自身局部绑定。对已重写的语句按源顺序重建类型环境，包含显式类型、推断、别名与遮蔽，再递归转换分支尾。不重复重写或求值，不改借用逃逸门。

## 验证

本地小批次：

```text
python3 tools/slafix_regressions.py impl_trait_block_local_return impl_trait_block_scope impl_trait_block_missing_impl dyn_borrow_escape dyn_borrow_forward dyn_owned_forward trait_ref_mut_return_reject
7 passed; 0 failed
```

两个正例 native exit42；无 trait impl 正确拒绝；借用捕获逃逸和 native &mut 返回仍拒绝。

原版 Rattle 无 STD oracle 对首个正例进行必要的入口适配（main -> u8）和线性消耗适配（value(self)，通过 `let Item { n } = self` 消耗 payload）；其余分支局部返回形不变。命令始终带 --unproved：

```text
rattle build probe=/tmp/opencode/sla-audit-20261230/oracle-impl_trait_block_local_return.rt --crate-name probe --output /tmp/opencode/sla-audit-20261230/oracle-impl_trait_block_local_return --unproved
compile 0
note: this build checks no proof, so no theorem covers it
exit 42
```

不是原样全程序差分。full suites 留 GHA；本批尚未验证 bob 实际 eval。
