# Builtin smart handle drop (epoch145)

The compat builtin drop path passed a lowered smart-pointer handle to
release_at, which expects a slot home. This loaded the refcount/payload
word as an address. Epoch141 fixed drop-only ordinary helper calls but
not this independent builtin path. Use rc_drop_base/release_box_base for
Rc/Arc/Weak and Box/RefCell handle values. Aggregate home release and move
marking remain unchanged. No bob/backend/heap/drop suppression changes.

Seven new cases cover four smart kinds with nested Rc count2->1 and three
borrowed enum/cache controls previously SIGSEGV. Default/move0 each14/14
including seven adjacent cases and UseAfterMove rejection. Compiler build,
AST/YAML/diff checks pass; unchanged bob cold build0 epoch145 existing
fsin fallback1; original adjacent31/31, geometry+decoded emissive PNG7/7.

This does NOT fix combined animated GLB+PNG output. Fresh bob-145-probe
still exits1 after writing GLB with no renderable part. Diagnostic copies
(outside bob) show frame0 assigns mesh; cached parsed program count1/len2;
subsequent frame assigns number and later the Expr changes Call->Num.
There is another independent corruption in cached expression evaluation.
Simple Box<struct Vec> swap controls pass. Minimal explicit-drop fix is
independently validated; do not call it animation acceptance.
