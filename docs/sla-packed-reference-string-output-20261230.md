# Reference-typed String output proof (picked b918f37)

Constructive String projection checks unwrap reference/owner payload spelling before checking String type, matching the already recursive field projection logic. This permits checked push_str helper bodies whose parameter is still Mut_ref_ty(String) during summary analysis. No pointer-ownership exemption or direct assignment allowance.

Picked into mainline epoch98 without the a7eec03 specialization tightening (mainline retain+warning route; specialization chain preserved for bob help perf).
