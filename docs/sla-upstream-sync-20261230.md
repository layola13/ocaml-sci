# Audit branch sync to 4c6bb0a (epoch 99)

Remote xiaomao-sla verified at 4c6bb0a; upstream full CI 52696175739 passed. Includes default-size outlining, from_utf8 bulk copying, Vec parameter specialization, demos100–103 and Rattle project TOML support. This supersedes old fn-size/S-11 pending claims. Original matching Rattle STD is now authorized for isolated --unproved use; proofs remain out of scope.

Merge retains audit's fail-closed packed gate and Vec-owned readonly backing. Upstream packed retain-and-leak warnings, broad aggregate ptr-slot exemption and __sla_ prefix bypass are deliberately not imported. Vec specialization is restricted to scalar-return, nonmutable-output, nonforwarding bodies: merge regression caught eight bypasses (forwarded views and String output assignments), and two pointer-bearing aggregate-return bypasses. Packed subset restored to 93/93. No backend/bob source edits.

This is not complete bob acceptance. Frontend now stops earlier at cli.rt:250 __sla_from_utf8 because upstream bulk copy helper needs a constructive independent-result proof; no blanket prefix exemption will be used. Loaded::add iteration/insertion remain subsequent proof work. Full tests delegated to CI, local build and packed subset only.
