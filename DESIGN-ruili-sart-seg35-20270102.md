# ruili-sart segment35 DESIGN (2027-01-02)

Missing-config EBADF errno path. Base 22d87d48.

## Locate

- seg34 strace: cxu-lang.json open ENOENT then
  read(-1)=EBADF; final Sys_error EBADF not ENOENT.
- sa_ocaml_raw_open (program TU) is correct:
  st=sa_std_fs_open_options(...); thr_e=sa_last_errno();
  st!=0 => pair(-1, thr_e).
- sa_last_errno arm returns sa_cx2_errno (provider
  slot, weak int32), NOT libc errno.
- sa_cx_prov_open_options (sa_ec_d/p02.rt, provider
  override ec_body_af) sets only libc errno
  (open fail / errno=22), never sa_cx2_errno.
  free(path) between open and return may also
  clobber libc errno. So thr_e is stale (EBADF=9
  from earlier failed read), missing config fatal
  with wrong errno instead of ENOENT handling.
- cx2 fd_read/write/close do set sa_cx2_errno=errno
  on failure: provider contract is the slot.

## Fix plan

- prov_open_options: capture errno right after open,
  set sa_cx2_errno (and restore libc errno) on fail;
  !out/path-fail set slot 22/ENOMEM-ish as libc.
- Audit sibling prov arms returning 1 on syscall
  fail (file_seek/sync/truncate/fd_dup_raw/epoll/
  shutdown/set_nonblocking): same slot set, since
  raw_* callers read sa_last_errno after any of them.
- Probe: SA open_options missing file + sa_last_errno
  expect st=1 errno=2 (ENOENT), pre-fix stale/0.
- ococ194 relink runtime TUs, isolated HOME
  no-args/models; 478 sample no regression.
