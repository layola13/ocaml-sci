# ruili-sart segment34 DESIGN (2027-01-02)

ococ194 no-args/models segfault si_addr=0x1 locate+fix.
Base 641f70cc (weak33).

## Located (LD_PRELOAD sigaction handler, no gdb/core)

- models rc139 reproduced, fault addr 0x1, rip in
  `sa_ocaml_raw_desc+0x14e`: `mov (%rax),%rax` after
  `sa_cx_addr(d,0)`, rax=1 => d=1.
- Backtrace: raw_desc <- sa_ocaml_u_path_str <-
  Unix realpath/resolve <- Config_discovery resolve
  <- Cli discover_sources/load_context/models_command.
- u_path_str: out slot, st=sa_std_fs_canonicalize
  (kind=1) or sa_std_fs_read_link, st==0 =>
  d=*out, raw_desc(d) derefs desc {len@0,data@16}.

## Root cause: provider contract mismatch

- raw_desc expects descriptor pointer. env arms
  (sa_cx_env_current_dir/exe) return sa_cx_desc_new
  desc: correct.
- sa_cx_fs_canonicalize (native prelude) and
  sa_cx_fs_read_link (transplanted ah shard) write
  sa_fmt_new small-integer handle (base 1) into out.
  First fmt handle = 1 => deref 0x1. Deterministic.
- Only SA consumer in ococ194 units is raw_desc.
  Generic SA consumers via sa_env_buffer_* already
  desc-aware (desc_is check); fs/io/bytes buffer
  arms are fmt-only but keyed to their own handles.

## Fix

- Convert out fmt handle -> desc in the two arms
  (canonicalize ec_a, read_link ec_d) on st==0:
  *out = sa_cx_desc_new(sa_fmt_data(h), sa_fmt_len(h)).
  Arm text token pulls ec_helpers_an desc_new block
  via shrink closure; fmt_data/len are prelude.
- Probe: SA program canonicalize+read_link out deref
  desc len/data; hello/fib/vtable; 478 sample.
- Relink ococ194: rebuild runtime+runtime-prelude
  units only (only TUs with these arms), cc, link
  all .o, retest --version/--help/no-args/models
  isolated HOME.
