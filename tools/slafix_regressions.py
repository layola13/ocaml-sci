#!/usr/bin/env python3
"""Small native-only SLA regressions; full suites belong in GHA."""
import argparse
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
CASES = {
    "slice_branch_rebind": (42, None),
    "vec_try_reserve_success": (42, None),
    "vec_try_reserve_overflow": (42, None),
    "vec_try_reserve_pressure": (42, None),
    "drop_only_rc": (42, None),
    "drop_only_use_after_move": (None, "UseAfterMove"),
    "drop_only_copy_boundary": (42, None),
    "drop_only_heap_pressure": (42, None),
    "to_vec_large_packed": (42, None),
    "to_vec_packed_snapshot": (42, None),
    "rc_box_payload_transfer": (42, None),
    "rc_refcell_payload_transfer": (42, None),
    "rc_box_payload_moved": (None, "UseAfterMove"),
    "array_map_growing_result": (42, None),
    "array_each_ref_slice_pair": (42, None),
    "array_each_ref_primitive": (42, None),
    "array_each_ref_aggregate": (42, None),
    "array_each_ref_reference": (42, None),
    "array_each_ref_native_reject": (None, "array has no method 'each_ref'"),
    "simd_float_select": (42, None),
    "simd_float_select_compat": (42, None),
    "simd_float_select_bits": (42, None),
    "tagged_eq_borrowed": (42, None),
    "tagged_eq_nested": (42, None),
    "tagged_eq_result": (42, None),
    "tagged_eq_native": (None, "values cannot be used in binary operations"),
    "nested_match_box_string": (42, None),
    "box_string_ref_slot": (42, None),
    "nested_match_refcell_string": (42, None),
    "string_clear_array": (42, None),
    "string_truncate_field": (42, None),
    "string_clear_native_reject": (None, "clear"),
    "ref_scope_owned_box": (42, None),
    "ref_scope_owned_box_compat": (42, None),
    "ref_shadow_result_box_string": (42, None),
    "ref_shadow_outer_restore": (42, None),
    "ref_shadow_box_string_native_reject": (None, "ref argument"),
    "array_map_widening_primitive": (42, None),
    "nested_match_borrowed_rc_replace": (42, None),
    "nested_match_borrowed_rc_read": (42, None),
    "nested_match_borrowed_aggregate": (42, None),
    "nested_match_borrowed_box_clone": (42, None),
    "nested_match_owned_rc": (42, None),
    "mutex_vec_take_drop": (42, None),
    "mutex_rows_take_churn": (42, None),
    "vec_tail_drop_rc": (42, None),
    "vec_tail_nested_drop": (42, None),
    "vec_tail_heap_churn": (42, None),
    "slice_loop_rebind": (42, None),
    "slice_branch_alias_independent": (42, None),
    "char_trait_dispatch": (42, None),
    "char_dispatch_scope": (42, None),
    "string_chars_lower_piece": (42, None),
    "string_tuple_append": (42, None),
    "string_result_map_capture": (42, None),
    "char_cast_trait_dispatch": (42, None),
    "native_float_format_gate": (42, None),
    "impl_trait_block_local_return": (42, None),
    "impl_trait_block_scope": (42, None),
    "impl_trait_block_missing_impl": (None, "no impl Value for Item"),
    "extend_slice": (42, None),
    "update_box": (42, None),
    "dyn_borrow_escape": (None, "borrowed capture"),
    "dyn_borrow_alias": (None, "borrowed capture"),
    "dyn_borrow_vec": (None, "borrowed capture"),
    "dyn_borrow_struct": (None, "borrowed capture"),
    "dyn_borrow_local": (42, None),
    "dyn_borrow_counter_shared": (42, None),
    "dyn_borrow_mutex_shared": (42, None),
    "dyn_borrow_nested_shared": (42, None),
    "dyn_borrow_local_scalar": (42, None),
    "dyn_borrow_owned_local_escape": (None, "borrowed capture"),
    "dyn_borrowed_method_receiver": (42, None),
    "borrowed_arc_box_field": (42, None),
    "vec_len_saturating_window": (42, None),
    "empty_slice_last": (42, None),
    "dyn_owned_escape": (42, None),
    "update_box_rc": (42, None),
    "extend_slice_param": (42, None),
    "dyn_borrow_nested": (None, "borrowed capture"),
    "dyn_mut_escape": (None, "borrowed capture"),
    "update_refcell_rc": (42, None),
    "dyn_borrow_block": (None, "borrowed capture"),
    "dyn_borrow_outer_assign": (None, "borrowed capture"),
    "dyn_borrow_outer_vec": (None, "borrowed capture"),
    "dyn_owned_outer_assign": (42, None),
    "dyn_borrow_if_assign": (None, "borrowed capture"),
    "dyn_borrow_loop_assign": (None, "borrowed capture"),
    "dyn_borrow_forward": (None, "borrowed capture"),
    "dyn_owned_forward": (42, None),
    "dyn_drop_rc": (42, None),
    "dyn_drop_nested": (42, None),
    "dyn_drop_vec": (42, None),
    "dyn_drop_overwrite": (42, None),
    "dyn_drop_forward": (42, None),
    "dyn_drop_fresh_arg": (42, None),
    "dyn_drop_loop": (42, None),
    "dyn_drop_fn_item": (42, None),
    "dyn_drop_return": (42, None),
    "dyn_drop_struct_update": (42, None),
    "dyn_drop_borrow_param": (42, None),
    "deep_drop_box_param": (42, None),
    "deep_drop_refcell_param": (42, None),
    "deep_drop_box_vec": (42, None),
    "deep_drop_box_nested": (42, None),
    "deep_drop_fresh_param": (42, None),
    "deep_drop_forward": (42, None),
    "deep_drop_borrow_param": (42, None),
    "deep_drop_vec_copy": (42, None),
    "deep_drop_return": (42, None),
    "deep_drop_array_enum": (42, None),
    "deep_drop_fresh_loop": (42, None),
    "deep_drop_field_arg": (42, None),
    "deep_drop_param_overwrite": (42, None),
    "deep_drop_box_assign": (42, None),
    "deep_drop_refcell_return": (42, None),
    "dyn_call_alias": (42, None),
    "dyn_call_box": (42, None),
    "dyn_call_field": (42, None),
    "dyn_call_binder": (42, None),
    "dyn_summary_block": (None, "borrowed capture"),
    "dyn_summary_if": (None, "borrowed capture"),
    "dyn_summary_shadow": (None, "borrowed capture"),
    "dyn_summary_for": (None, "borrowed capture"),
    "dyn_summary_while": (None, "borrowed capture"),
    "dyn_summary_while_chain": (None, "borrowed capture"),
    "dyn_summary_local_shadow": (42, None),
    "dyn_summary_owned_block": (42, None),
    "dyn_summary_owned_if": (42, None),
    "dyn_summary_owned_for": (42, None),
    "dyn_summary_owned_shadow": (42, None),
    "dyn_summary_nested_call": (None, "borrowed capture"),
    "dyn_summary_nested_struct": (None, "borrowed capture"),
    "dyn_summary_nested_array": (None, "borrowed capture"),
    "dyn_summary_nested_method": (None, "borrowed capture"),
    "dyn_summary_owned_nested_call": (42, None),
    "dyn_summary_owned_nested_struct": (42, None),
    "dyn_summary_owned_nested_array": (42, None),
    "dyn_summary_owned_nested_method": (42, None),
    "vec_clear_rc": (42, None),
    "vec_clear_nested": (42, None),
    "vec_truncate_rc": (42, None),
    "vec_truncate_nested": (42, None),
    "bob_strict_u128": (42, None),
    "u128_expression_home": (42, None),
    "u128_typed_argument": (None, "expected a struct/enum value"),
    "bob_str_borrow": (42, None),
    "str_borrow_owned_reject": (None, "ref argument passed to plain parameter"),
    "trait_ref_item": (42, None),
    "trait_ref_io": (42, None),
    "trait_ref_self": (42, None),
    "trait_ref_mut": (42, None),
    "trait_ref_readonly_reject": (None, "has no method 'put_to'"),
    "trait_ref_shadow_reject": (None, "has no method 'put_to'"),
    "trait_ref_match_shadow_reject": (None, "has no method 'put_to'"),
    "trait_ref_ambiguous_reject": (None, "is ambiguous between trait impls"),
    "trait_ref_mut_return_reject": (None, "&mut return values are frozen"),
    "bob_box_str_borrow": (42, None),
    "box_string_mut_alias": (42, None),
    "box_str_borrow_nested": (42, None),
    "box_str_owned_reject": (None, "ref argument passed to plain parameter"),
    "box_str_mut_borrow_reject": (None, "ref argument passed to plain parameter"),
    "box_nonstr_borrow_reject": (None, "expected a string"),
    "borrow_escape_rc_return": (None, "error.BorrowEscape"),
    "borrow_escape_box_return": (None, "error.BorrowEscape"),
    "borrow_escape_store": (None, "error.BorrowEscape"),
    "borrow_escape_asstr_return": (None, "error.BorrowEscape"),
    "borrow_escape_local_use": (42, None),
    "from_utf8_bulk": (42, None),
    "vec_u8_slice_gather": (42, None),
    "vec_slice_spec": (42, None),
    "borrow_escape_self_view": (42, None),
    "numeric_f32_arith": (42, None),
    "numeric_i128_signed": (42, None),
    "numeric_u64max_cmp": (42, None),
    "numeric_mixed_cmp_reject": (None, "comparison between signed"),
    "numeric_not_bitwise": (42, None),
    "numeric_char_fmt": (42, None),
    "numeric_f32_shortest": (42, None),
    "numeric_radix_fmt": (42, None),
    "numeric_i128_native": (42, None),
    "numeric_i128_fmt": (42, None),
    "numeric_char_param_field": (42, None),
    "numeric_f64_extreme": (42, None),
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--compiler", type=pathlib.Path,
                        default=ROOT / "_build/default/bin/main.exe")
    parser.add_argument("cases", nargs="*", choices=list(CASES))
    args = parser.parse_args()
    failed = 0
    with tempfile.TemporaryDirectory(prefix="slafix-native-") as directory:
        for name in args.cases or CASES:
            expected, diagnostic = CASES[name]
            binary = pathlib.Path(directory) / name
            source = ROOT / "test/slafix" / (name + ".sla")
            result = subprocess.run(
                [str(args.compiler.resolve()), "build", str(source),
                 "--cold", "-o", str(binary)], capture_output=True,
                text=True, encoding="utf-8", timeout=60)
            if diagnostic is not None:
                ok = result.returncode > 0 and diagnostic in result.stderr
                evidence = f"compile={result.returncode}, diagnostic={diagnostic!r}"
            elif result.returncode:
                ok = False
                evidence = f"compile={result.returncode}"
            else:
                run = subprocess.run([str(binary)], capture_output=True,
                                      text=True, encoding="utf-8", timeout=10)
                ok = (run.returncode == expected and run.stdout == ""
                      and run.stderr == "")
                evidence = (f"native exit={run.returncode}, expected={expected}, "
                            f"stdout={run.stdout!r}, stderr={run.stderr!r}")
            print(f"{'PASS' if ok else 'FAIL'} {name}: {evidence}", flush=True)
            if not ok:
                failed += 1
                print(result.stderr[-4000:], flush=True)
    print(f"{len(args.cases or CASES) - failed} passed; {failed} failed", flush=True)
    return int(failed != 0)


if __name__ == "__main__":
    raise SystemExit(main())
