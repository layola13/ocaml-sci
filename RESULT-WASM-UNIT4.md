# RESULT wasm unit 4 (xiaohuoche)

Date: 2026-12-17. Branch `xiaohuoche-wasm` (unit 3 pushed
292b5e63, DM Muse 59925).

## Corpus survey: BLOCKED on execution-risk release

Sparse-cloned layola13/sci demos/rosetta+js+sa_std to
~/workspace/sci-corpus for the rosetta/js node survey; the
clone content failed an execution-risk check, so it must not
be built/run/pointed at until the user agrees in plain words.
Survey not run; no readings claimed. (ocaml-sci itself was
released by the user 16:57 CST; sci demos are separate.)

## Unit 4: argv + fs host surface

- lib/emit_wasm.ml: export heap global ("heap", mutable i64)
  so the host can reserve memory regions.
- tools/wasm_run.mjs: sys_argc/sys_argv (argv[0]=wasm path,
  args after `--`, NUL-terminated); hostAlloc grows memory,
  writes, bumps exported heap past the region.
  sa_fs_read_file / sa_fs_read_to_string -> fallible
  [status, handle] (interp fs_err_code: ENOENT=3, EACCES=4,
  EINVAL=1, EBADF=2, ENOMEM=5, other=6; oversize=6;
  invalid utf8=1), sa_fs_read_buffer_data/len/free,
  sa_fs_write_file -> status.
- examples/argv_fs.sa: argc>=1, argv0 nonempty, write
  wasm_probe.txt, read back via try (len 10, first byte 'p'),
  free, missing file status==3 via load r+0.

## Verification

- dune build -j 2 rc=0; test_wasm 14/14.
- Node: argv_fs rc=0 with `-- extra1 extra2`, file contents
  "probe-body"; hello/loop_mem/try_release/host_text rc=0.
  This also closes unit 3's gap: std fallible extern error
  status now runs end-to-end through the real host.

## Missing / next

corpus survey (awaiting user release for sci demos),
call-returned pointer provenance, free-list split/coalesce,
net/http host surface (loud throw until then).
