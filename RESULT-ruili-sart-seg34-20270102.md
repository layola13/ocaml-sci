# ruili-sart segment34 RESULT (2027-01-02)

ococ194 no-args/models segfault located + fixed.
Base 641f70cc, DESIGN fdd9def8.
Artifacts ~/workspace/rattle-refactor/seg34-out/.

## Locate (LD_PRELOAD sigaction, no gdb/core)

- models rc139 reproduced isolated HOME, fault
  addr 0x1, rip sa_ocaml_raw_desc+0x14e
  `mov (%rax),%rax` after sa_cx_addr(d,0), d=1.
- Backtrace: raw_desc <- u_path_str <- Unix
  realpath/resolve <- Config_discovery resolve <-
  Cli discover_sources/load_context/models_command.
- Root cause provider contract mismatch, not
  emitter core / not program: raw_desc derefs desc
  {len@0,data@16}; env current_dir/exe arms return
  sa_cx_desc_new desc (correct), but
  sa_cx_fs_canonicalize (native prelude) and
  sa_cx_fs_read_link (ah shard) write sa_fmt_new
  small-integer handle (base 1) into out. First
  handle 1 => deref 0x1, deterministic.

## Fix

- canonicalize arm (sa_ec_a) + read_link arm
  (sa_ec_d): on st==0 convert *out fmt handle to
  desc: sa_cx_desc_new(sa_fmt_data(h),sa_fmt_len(h)).
  Shrink closure pulls ec_helpers_an desc_new.
- Cold build rattle+.rti 17/17 rc0 3.694s,
  bin 11,697,248B (arm strings in bin x2).
- Probe SA canonicalize(/tmp)+read_link(link->/tmp)
  desc deref: st=0 len=4 b0=47 both, rc0.
- hello/fib/vtable 10,115/11,920/12,497B same as
  weak33, cc+run rc0. 478 sample15: same11
  reject4 DIFF0, no regression.

## ococ194 relink + retest

- Only runtime+runtime-prelude TUs contain these
  arms: rebuilt build-c --provider --weak-state
  (0.39s/0.03s), cc -O0, relink 371 cached .o +
  2 new, -lm -lssl -lcrypto, bin 278,308,768B.
- Isolated HOME: --version rc0 opencode v2.6.6,
  --help rc0 2,741B, no-args rc1 (was 139),
  models rc1 (was 139). Segfault gone.
- Next layer registered: Sys_error
  ".../.config/opencode/opencode.json: Bad file
  descriptor". strace: config discovery paths now
  correct, missing files open ENOENT, then
  read(-1)=EBADF (cxu-lang.json early), errno at
  raise is EBADF not ENOENT, missing config fatal.
  With {} opencode.json present, same on .jsonc.
  Next segment: open/read missing-file errno path
  (sa_std_fs_open_options / raw_open / read arm).
