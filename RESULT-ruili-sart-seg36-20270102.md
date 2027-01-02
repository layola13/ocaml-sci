# ruili-sart segment36 RESULT (2027-01-02)

ococ194 db open ENOENT fixed: prov custom mask
dropped O_CREAT. Base 944383fc, DESIGN 6a401f04.
Artifacts ~/workspace/rattle-refactor/seg36-out/.

## Root cause

- strace seg35 bin isolated HOME: openat
  (opencode.db, O_WRONLY|O_CLOEXEC) = ENOENT,
  dir exists, no O_CREAT. Log open same run got
  O_CREAT|O_APPEND (different caller path).
- komodo unix.ml openfile: access 1/2/3 in flags,
  rest in custom as real Linux bits (CREAT 64,
  TRUNC 512, NOCTTY 256, SYNC 1052672, APPEND
  1024, NONBLOCK 2048, EXCL 128, DSYNC 4096,
  CLOEXEC 524288).
- sa_cx_prov_open_options custom mask lacked
  0100/01000/0400/04000000 (CREAT/TRUNC/NOCTTY/
  SYNC); db [WRONLY;CREAT;CLOEXEC] custom
  64|524288 lost the 64. OCaml emit_c mask
  identical (inherited), sart-only fix.

## Fix (sa_ec_d/p02.rt ec_helpers_au)

- Mask += 0100|01000|0400|04000000.
- Cold build rattle+.rti 17/17 rc0 3.592s,
  bin 11,697,248B (same size).
- Probe provider: flags=2 custom=64|524288
  creates probe.db st=0 out=1000003; custom=
  524288 missing st=1 errno=2 ENOENT preserved.
- hello/fib/vtable 10,115/11,920/12,497B same
  as seg35, cc+run rc0.
- 478 sample15: match10 both_reject4
  timeout_both1 silent0, same as seg35.

## ococ194 relink + retest

- Rebuilt runtime+runtime-prelude TUs build-c
  --provider --weak-state (0.43s/0.03s), cc -O0,
  relink 371 cached .o + 2 new, bin
  278,308,832B (same size as seg35).
- Fresh isolated HOME: --version rc0 opencode
  v2.6.6, --help rc0 2,741B, no-args rc0
  (was rc1), models rc0 344B model list
  (was rc1). opencode.db created 458,752B.
- Next layer: none on this path; deeper
  commands (run/serve/session) untested.
