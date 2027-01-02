# ruili-sart segment35 RESULT (2027-01-02)

Missing-config EBADF errno path fixed.
Base 22d87d48, DESIGN 81e2dcf9.
Artifacts ~/workspace/rattle-refactor/seg35-out/.

## Root cause

- sa_ocaml_raw_open correct: st=open_options,
  thr_e=sa_last_errno(), st!=0 => pair(-1,thr_e).
- sa_last_errno returns sa_cx2_errno slot, not
  libc errno. sa_cx_prov_open_options (provider
  override) set only libc errno, never the slot;
  free(path) after open could clobber libc errno
  too. thr_e stale (EBADF=9), missing config
  fatal Sys_error EBADF instead of ENOENT path.
- Probe pre-fix: open missing st=1 out=0 errno=0.

## Fix (sa_ec_d/p02.rt ec_helpers_au)

- New sa_cx_prov_fail(): slot=errno?:5, restore
  libc errno, return 1. sa_cx_prov_neg also sets
  slot.
- open_options: capture errno before free(path),
  fail via prov_fail (!out/path/open).
- Sibling prov arms same slot: file_seek/sync/
  truncate, fd_dup_raw, epoll_create/close,
  shutdown, set_nonblocking.
- Cold build rattle+.rti 17/17 rc0 4.085s,
  bin 11,697,248B (same size as seg34).
- Probe post-fix: st=1 out=0 errno=2 (ENOENT).
- hello/fib/vtable 10,115/11,920/12,497B same
  as seg34, cc+run rc0.
- 478 sample15 (every 32nd): match10 both_reject4
  timeout_both1 silent0, no regression
  (seg34 sample same11 reject4 by its calibre).

## ococ194 relink + retest

- Rebuilt runtime+runtime-prelude TUs build-c
  --provider --weak-state (0.51s/0.04s), cc -O0,
  relink 371 cached .o + 2 new, bin 278,308,832B.
- Isolated HOME: --version rc0 opencode v2.6.6,
  --help rc0 2,741B, no-args rc1, models rc1.
  EBADF gone; missing config now ENOENT-handled,
  first-run deps check passes, next layer:
  Unix_error(ENOENT,"open",
  ".../.local/share/opencode/opencode.db")
  though dir exists (created, log written).
  Next segment: db open flags/create mapping
  (sqlite open via raw_open flags translation).
