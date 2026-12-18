#!/usr/bin/env python3
# Futex candidate (muse 62996 investigation): spin-then-park on the
# segment C scan token. On token cmpxchg failure, spin up to N pause
# iterations retrying the token (and bailing to the rq pop path if
# rq_count becomes nonzero) before entering the futex herdwait.
# Converts short token handoffs from futex WAIT/WAKE pairs into
# userspace handoffs. N from env SPIN_N (default 256).
import os
N = int(os.environ.get("SPIN_N", "256"))
P = "/home/hatch/workspace/ocaml-nginx/ocaml-sci/lib/emit_asm.ml"
src = open(P, encoding="utf-8").read()

def rep(old, new, n=1):
    global src
    c = src.count(old)
    assert c == n, f"anchor count {c} != {n}: {old[:110]!r}"
    src = src.replace(old, new)

rep('''      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_tokgo";
      e "    jmp .Lh_acc_herdwait";''',
f'''      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_tokgo";
      (* futex candidate (muse 62996): spin-then-park. Short
         token handoffs (holder in scan/claim phase) complete
         in userspace instead of a futex WAIT/WAKE pair; a
         holder in pollwait tenure outlasts the spin bound
         and the waiter parks as before. rq_count bail lets
         a spinning waiter pop queued work directly. *)\n      e "    mov qword ptr [rsp+1472], {N}";
      e ".Lh_acc_tokspin:";
      e "    pause";
      e "    cmp qword ptr [rdx], 0";
      e "    je .Lh_acc_tokretry";
      e "    lea r11, [rip + sa_hs_rq_count]";
      e "    cmp qword ptr [r11+rcx*8], 0";
      e "    jne .Lh_acc_scanpool";
      e "    dec qword ptr [rsp+1472]";
      e "    jne .Lh_acc_tokspin";
      e "    jmp .Lh_acc_herdwait";
      e ".Lh_acc_tokretry:";
      e "    xor eax, eax";
      e "    mov r10, 1";
      e "    lock cmpxchg [rdx], r10";
      e "    je .Lh_acc_tokgo";
      e "    dec qword ptr [rsp+1472]";
      e "    jne .Lh_acc_tokspin";
      e "    jmp .Lh_acc_herdwait";''')

open(P, "w", encoding="utf-8").write(src)
print(f"spin apply ok N={N}")
