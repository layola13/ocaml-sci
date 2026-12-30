# Bob runtime receiver capture repair

User requested stop strict static-proof work and prioritize runnable bob using upstream warning downgrades. Fresh independent branch based on af5d528 (epoch97), old audit branch preserved.

Default bob build succeeded in 13.79s, peak RSS767360KiB. help/version/spec cli run. Minimal external script part = cube(1) crashes. ptrace + symbolized debug build traced first crash to Vec copy inside owned Mesh capture in face_normal's ring_normal closure. Method receiver kind was absent from mono borrow_params, unlike explicit borrowed parameters. Pass self_kind through plain/generic method rewriting and classify Self_ref/Self_mut captures as borrow words; Self_copy unchanged. Regression uses Rc strong_count inside borrowed method closure: exit42 requires no owned capture retain.

This repair moves bob past owned Mesh capture copy but does not close eval: next crash is inside __slabob_dyn_8 reading a borrowed face Vec. Runtime investigation continues; no whole-bob success claim. Bob and SA backend unchanged. Full test coverage via CI.
