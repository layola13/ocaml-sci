#!/usr/bin/env python3
# Segment J (muse 63026 ruling b): holder batching. The H2 batch cap
# (rsp+1464 >= 2 pushes per token tenure) is raised to CAP, and with
# WAKE_ONCE=1 the per-push futex WAKEs are merged into one release
# WAKE of (pushes+1) waiters at token release.
import os
CAP = int(os.environ.get("CAP", "16"))
WAKE_ONCE = os.environ.get("WAKE_ONCE", "0") == "1"
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:110]!r}"
    src = src.replace(old, new)

# ---- raise batch cap at the three sites ----
rep('      e "    cmp qword ptr [rsp+1464], 2";',
    f'      e "    cmp qword ptr [rsp+1464], {CAP}";', n=3)

if WAKE_ONCE:
    # ---- push sites B/R/F: drop per-push WAKE ----
    for tag in ("B", "R", "F"):
        rep(f'''      e "    lea rdx, [rip + sa_hs_herd_waiters]";
      e "    cmp qword ptr [rdx+rcx*8], 0";
      e "    je .Lh_acc_rqpushdone{tag}";
      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov esi, 1";
      e "    mov edx, 1";
      e "    xor r10d, r10d";
      e "    xor r8d, r8d";
      e "    xor r9d, r9d";
      e "    mov eax, 202";
      e "    syscall";
      e ".Lh_acc_rqpushdone{tag}:";''',
f'''      (* segment J (muse 63026): wake merged into the token
         release WAKE (pushes+1); no per-push futex here *)
      e ".Lh_acc_rqpushdone{tag}:";''')
    # ---- release sites (6 in accept body): WAKE val = pushes+1 ----
    rep('''      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov esi, 1";
      e "    mov edx, 1";''',
'''      e "    lea rdi, [rip + sa_hs_rq_count]";
      e "    lea rdi, [rdi+rcx*8]";
      e "    mov esi, 1";
      e "    mov rdx, [rsp+1464]";
      e "    inc rdx";''', n=6)

open(P, "w", encoding="utf-8").write(src)
print(f"J apply ok CAP={CAP} WAKE_ONCE={WAKE_ONCE}")
