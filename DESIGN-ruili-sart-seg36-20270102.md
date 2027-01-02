# ruili-sart segment36 DESIGN (2027-01-02)

ococ194 db open ENOENT: custom mask drops O_CREAT.
Base 944383fc. Artifacts ~/workspace/rattle-refactor/seg36-out/.

## Locate (strace seg35 bin, isolated HOME copy)

- models: openat(opencode.db, O_WRONLY|O_CLOEXEC)
  = -1 ENOENT, dir exists. No O_CREAT.
- Log open same run: O_WRONLY|O_CREAT|O_APPEND|
  O_CLOEXEC ok (different caller path).
- Caller: komodo unix.ml openfile: access bits
  1=RD 2=WR 3=RDWR in flags; everything else in
  custom as real Linux bits: NONBLOCK 2048,
  APPEND 1024, CREAT 64, TRUNC 512, EXCL 128,
  NOCTTY 256, DSYNC 4096, SYNC/RSYNC 1052672,
  CLOEXEC 524288.
- sa_cx_prov_open_options custom mask (octal):
  02000000|02000|04000|010000|0200|040000|
  0100000|0200000|0400000|01000000|020000000
  = CLOEXEC/APPEND/NONBLOCK/DSYNC/EXCL/DIRECT/
  LARGEFILE/DIRECTORY/NOFOLLOW/NOATIME/TMPFILE.
  Missing: 0100 CREAT, 01000 TRUNC, 0400 NOCTTY,
  04000000 SYNC. Db openfile [WRONLY;CREAT;
  CLOEXEC] -> custom 64|524288, 64 masked out.
- OCaml emit_c prov mask identical (inherited
  bug); fix sart only, OCaml tree untouched.

## Fix

- Add 0100|01000|0400|04000000 to prov custom
  mask in sa_ec_d/p02.rt ec_helpers_au.
- Probe: open_options flags=2 custom=64|524288
  creates file; custom=512 truncates; no-custom
  missing still ENOENT slot.
- Relink ococ194 runtime TUs, retest isolated
  HOME no-args/models; 478 sample no regression.
