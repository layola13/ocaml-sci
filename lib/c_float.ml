(* --c-float=on: optional float-kernel offload to a C kernel
   (user order 2026-12-30, after --rattle-float).  Same shape as
   the rattle pilot, but the final link stays ours: the whole
   SA program (object unit + runtime unit; whole mode would
   emit an exit-99 stub for the unknown extern) is assembled
   with [as], the C kernel is compiled with [cc -O3] into a
   plain object, and [ld] links the three.  No foreign image, no sparse-hole postprocess, no
   external compiler package or std version to pin.

   Shape: the whole float hot loop moves, never per-element
   calls.  SA code declares

     @extern sa_c_f64_dot(a: ptr, b: ptr, n: i64, reps: i64) -> f64

   and passes raw pointers + length into shared process memory
   (no copy, no sandbox: native code, trusted kernels only).
   The kernel object also exports [sa_rattle_f64_dot] as an
   alias with the identical signature, so a program written
   for --rattle-float links unchanged under --c-float=on.

   FP semantics: the kernel is compiled
   [-O3 -fno-fast-math -ffp-contract=off], so the accumulation
   is the same sequential f64 sum the SA loop computes, bit
   for bit; no reassociation, no FMA contraction.  A future
   vectorized tier would need its own opt-in and a relaxed
   equivalence contract.

   GC keeping / capability caliber: identical to rattle-float.
   The kernel allocates nothing, takes no SA safepoint and
   never calls back into SA; the caller keeps both arrays live
   across the call and the pointers are borrowed for the call
   only.  Pure compute, no FS/NET; at the SA declaration site
   it is an ordinary @extern for cap-contract accounting.
   Native, unisolated: a kernel fault kills the process.

   Cross-backend note: the same C kernel source is the shared
   layer for the other targets -- ASM links the native object,
   WASM can compile it with clang --target=wasm32 (shared
   linear memory, pointer+length unchanged), JS reaches it
   through that wasm module.  Only the ASM link is wired here.

   Toolchain discovery: SA_CC_BIN (default "cc" on PATH).
   A missing or failing tool is a loud error, never a silent
   fallback to the SA loop. *)

let platform () =
  match Sys.getenv_opt "SA_C_FLOAT_PLATFORM" with
  | Some p -> p
  | None -> Rattle_float.platform ()

(* The SA asm target is x86-64 GNU asm, so the C object must
   match that ABI; other platforms are a loud error. *)
let supported_platform p = p = "Linux-x86_64"

(* ---- kernel source (pure, unit-testable) ---- *)

let kernel_source =
  "double sa_c_f64_dot(const double *a, const double *b,\n\
  \                    long n, long reps) {\n\
  \  double s = 0.0;\n\
  \  for (long r = 0; r < reps; r++)\n\
  \    for (long i = 0; i < n; i++)\n\
  \      s += a[i] * b[i];\n\
  \  return s;\n\
   }\n\
   /* Same signature as the rattle-float kernel, so one SA\n\
  \   source links under either offload. */\n\
   double sa_rattle_f64_dot(const double *a, const double *b,\n\
  \                         long n, long reps) {\n\
  \  return sa_c_f64_dot(a, b, n, reps);\n\
   }\n"

let cc_flags =
  [ "-O3"; "-fno-fast-math"; "-ffp-contract=off"; "-fno-stack-protector" ]

(* ---- build driver ---- *)

exception Error of string

let run argv =
  let pid =
    Unix.create_process argv.(0) argv Unix.stdin Unix.stdout Unix.stderr
  in
  match Unix.waitpid [] pid with
  | _, Unix.WEXITED 0 -> ()
  | _, Unix.WEXITED n ->
      raise
        (Error
           (Printf.sprintf "%s exited %d"
              (String.concat " " (Array.to_list argv)) n))
  | _, Unix.WSIGNALED s ->
      raise (Error (Printf.sprintf "%s killed by signal %d" argv.(0) s))
  | _, Unix.WSTOPPED s ->
      raise (Error (Printf.sprintf "%s stopped by signal %d" argv.(0) s))

let write_file path contents =
  let oc = open_out_bin path in
  output_string oc contents;
  close_out oc

(* Build [out] (executable) from SA object-unit asm
   [sa_obj_asm] + runtime-unit asm [sa_runtime_asm] plus the
   C kernel object.  We own the final link ([ld]).
   Raises [Error] loudly on any missing tool or failed step. *)
let build ~sa_obj_asm ~sa_runtime_asm ~out =
  let p = platform () in
  if not (supported_platform p) then
    raise
      (Error
         (Printf.sprintf
            "--c-float=on is Linux x86_64 only (this platform: %s)" p));
  let cc =
    match Sys.getenv_opt "SA_CC_BIN" with
    | Some v when v <> "" -> v
    | _ -> "cc"
  in
  let tmp =
    let base = Filename.temp_file "sa_c_float_" "" in
    Sys.remove base;
    Unix.mkdir base 0o700;
    base
  in
  let at name = Filename.concat tmp name in
  let cleanup () =
    (try
       Array.iter
         (fun f -> try Sys.remove (Filename.concat tmp f) with _ -> ())
         (Sys.readdir tmp)
     with _ -> ());
    try Unix.rmdir tmp with _ -> ()
  in
  try
    write_file (at "kernel.c") kernel_source;
    write_file (at "sa_obj.s") sa_obj_asm;
    write_file (at "sa_runtime.s") sa_runtime_asm;
    run [| "as"; "-o"; at "sa_obj.o"; at "sa_obj.s" |];
    run [| "as"; "-o"; at "sa_runtime.o"; at "sa_runtime.s" |];
    run
      (Array.of_list
         ([ cc ] @ cc_flags @ [ "-c"; at "kernel.c"; "-o"; at "kernel.o" ]));
    run [| "ld"; "-o"; out; at "sa_obj.o"; at "sa_runtime.o"; at "kernel.o" |];
    Unix.chmod out 0o755;
    cleanup ()
  with e ->
    cleanup ();
    raise e
