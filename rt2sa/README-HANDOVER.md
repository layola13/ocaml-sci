# rt2sa handover for Kit

Chain: .rt -> assemble_rt -> rt2sla_rt --p0 -> .sla -> SLA frontend (ocaml-sci branch xiaomao-sla, epoch120+) -> .sa -> sa_utf8 -> sart build-js/build-wasm/build-asm.

Verified 2027-01-02 by komodo with freshly rebuilt translator binaries:
- examples/hello2.rt: full native chain rc0, stdout 42, binary 33,240B.
- examples/cube_f64.rt: translator + SLA frontend rc0, cube_f64.sa 56,781B, exports @init/@tick(f64)/@get_scalar()->f64 unchanged, extern host_log_f64 via bits adapter host_log_f64__rt2sa_bits(i64). Note frontend reported fallback=1 (parse fallback on asm label) yet rc0 with SA emitted.

Commands (RT2SA = this rt2sa/ dir, FRONTEND = sla-frontend main.exe):
  $RT2SA/rt2sla_rt/assemble_rt cube_f64.rt cube_f64.assembled.rt
  $RT2SA/rt2sla_rt/rt2sla_rt cube_f64.assembled.rt cube_f64.sla --p0
  $FRONTEND build cube_f64.sla --dump-sa -o cube_f64.frontend_bin
  $RT2SA/rt2sla_rt/sa_utf8 cube_f64.sa cube_f64.sa.esc && mv cube_f64.sa.esc cube_f64.sa
  # then sart build-js --lib / build-wasm on cube_f64.sa
Native one-shot (needs sla-frontend/ beside rt2sa.sh and sart sa-cold): RT2SLA_P0=1 ./rt2sa.sh examples/hello2.rt hello2_bin
Rebuild translator: rt2sla_rt/build.sh (Rattle + prebuilt std .rti, --unproved).
