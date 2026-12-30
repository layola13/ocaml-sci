(* --rattle-float=on: optional float-kernel offload to the rattle
   compiler as a foreign-code plugin (user ruling 2026-12-30).
   Linux x86_64 only; default off, and off changes no output byte.

   Shape (pilot 2026-12-30, rattle build-3237c1496 + official std
   at the same commit): the whole float hot loop moves, never
   per-element calls.  SA code declares

     @extern sa_rattle_f64_dot(a: ptr, b: ptr, n: i64, reps: i64) -> f64

   and passes raw pointers + length into shared process memory
   (no copy, no sandbox: native code, trusted kernels only).
   Rattle owns the final link; the SA program (object unit +
   runtime unit) is the foreign image behind [foreign_main].
   Direct .o linking into an SA-owned link segfaults (pilot), so
   this module always lets rattle link.

   GC keeping / capability caliber:
   - The kernel allocates nothing, takes no SA safepoint and
     never calls back into SA, so no GC root scan can observe a
     half-moved state.  The caller must keep both arrays live
     across the call in its own frame (stack_alloc / heap roots
     as usual); the pointers are borrowed for the call only and
     must not be retained by the kernel.
   - The kernel is pure compute: no FS/NET/syscall capability.
     At the SA declaration site it is an ordinary @extern, so
     cap-contract accounting charges it exactly like any other
     extern declaration; no capability token is granted to the
     rattle side.
   - Native, unisolated: a kernel fault kills the process.
     That is the price of the ~8.5x float-loop pilot reading;
     whole-stack ococ foreign / GC / cap behaviour is untested.

   Toolchain discovery: SA_RATTLE_BIN (default "rattle" on PATH)
   and SA_RATTLE_STD_DIR (directory holding core/src/lib.rt from
   the official anthropics/rattle library at the matching
   commit).  Missing either is a loud error, never a silent
   fallback to the SA loop.

   Sparse-hole postprocess: rattle lays its segments after the
   SA runtime bss (256MiB heap + meta), so p_offset = p_vaddr
   leaves a ~288MB apparent file that is ~200KB on disk.
   [compact_elf] rewrites p_offset / sh_offset for the segments
   past the hole, preserving p_vaddr = p_offset (mod p_align),
   so cp/tar/upload see the real size. *)

let platform () =
  match Sys.getenv_opt "SA_RATTLE_FLOAT_PLATFORM" with
  | Some p -> p
  | None ->
      let machine =
        try
          let ic = Unix.open_process_in "uname -m" in
          let s = (try input_line ic with End_of_file -> "") in
          ignore (Unix.close_process_in ic);
          String.trim s
        with _ -> "unknown"
      in
      let os =
        match Sys.os_type with
        | "Unix" ->
            (try
               let ic = open_in "/proc/sys/kernel/ostype" in
               let s = (try input_line ic with End_of_file -> "Unix") in
               close_in ic;
               String.trim s
             with _ -> "Unix")
        | other -> other
      in
      os ^ "-" ^ machine

let supported_platform p = p = "Linux-x86_64"

(* ---- ELF sparse-hole compaction (pure, unit-testable) ---- *)

let get_u16 s o = Char.code s.[o] lor (Char.code s.[o + 1] lsl 8)

let get_u32 s o =
  Int32.logor (Int32.of_int (get_u16 s o))
    (Int32.shift_left (Int32.of_int (get_u16 s (o + 2))) 16)

let get_u64 s o =
  Int64.logor (Int64.of_int32 (get_u32 s o))
    (Int64.shift_left (Int64.of_int32 (get_u32 s (o + 4))) 32)

let set_u16 b o v =
  Bytes.set b o (Char.chr (v land 0xff));
  Bytes.set b (o + 1) (Char.chr ((v lsr 8) land 0xff))

let set_u32 b o v =
  set_u16 b o (Int32.to_int (Int32.logand v 0xffffl));
  set_u16 b (o + 2)
    (Int32.to_int (Int32.logand (Int32.shift_right_logical v 16) 0xffffl))

let set_u64 b o v =
  set_u32 b o (Int64.to_int32 (Int64.logand v 0xffffffffL));
  set_u32 b (o + 4)
    (Int64.to_int32
       (Int64.logand (Int64.shift_right_logical v 32) 0xffffffffL))

(* Move every program segment whose file offset sits past
   [hole_threshold] (i.e. behind the SA bss hole) down to a
   compact offset, and fix section header offsets to match.
   Returns the input unchanged when there is no hole. *)
let compact_elf ?(hole_threshold = 1 lsl 20) (src : string) : string =
  let n = String.length src in
  if n < 64 || String.sub src 0 4 <> "\x7fELF" || src.[4] <> '\x02'
     || src.[5] <> '\x01'
  then src
  else
    let e_phoff = Int64.to_int (get_u64 src 32) in
    let e_shoff = Int64.to_int (get_u64 src 40) in
    let e_phentsize = get_u16 src 54 in
    let e_phnum = get_u16 src 56 in
    let e_shentsize = get_u16 src 58 in
    let e_shnum = get_u16 src 60 in
    if e_phentsize < 56 || e_phoff + (e_phnum * e_phentsize) > n then src
    else
      let ph =
        Array.init e_phnum (fun i ->
            let o = e_phoff + (i * e_phentsize) in
            ( get_u32 src o,
              get_u32 src (o + 4),
              Int64.to_int (get_u64 src (o + 8)),
              get_u64 src (o + 16),
              Int64.to_int (get_u64 src (o + 32)),
              Int64.to_int (get_u64 src (o + 40)) ))
      in
      let moved =
        Array.to_list ph
        |> List.filter (fun (_, _, off, _, _, _) -> off > hole_threshold)
      in
      if moved = [] then src
      else
        let head_end =
          Array.fold_left
            (fun acc (_, _, off, _, filesz, _) ->
              if off <= hole_threshold then max acc (off + filesz) else acc)
            (* ELF header + phdr table always stay *)
            (max 64
               (if e_phoff <= hole_threshold
                then e_phoff + (e_phnum * e_phentsize)
                else 64))
            ph
        in
        let out = Buffer.create (head_end + 65536) in
        Buffer.add_substring out src 0 head_end;
        (* old offset -> new offset, one entry per distinct
           segment start; contents copied once. *)
        let mapping = Hashtbl.create 16 in
        let deltas = ref [] in
        moved
        |> List.sort (fun (_, _, a, _, _, _) (_, _, b, _, _, _) ->
               compare a b)
        |> List.iter (fun (_, _, off, vaddr, filesz, _) ->
               if not (Hashtbl.mem mapping off) then begin
                 let page = 0x1000 in
                 let cur = Buffer.length out in
                 let aligned =
                   ((cur + page - 1) / page * page)
                   + Int64.to_int (Int64.logand vaddr 0xfffL)
                 in
                 let aligned = if aligned < cur then aligned + page else aligned in
                 if aligned < off then begin
                   Hashtbl.replace mapping off aligned;
                   deltas := (off, filesz, aligned - off) :: !deltas;
                   Buffer.add_string out (String.make (aligned - cur) '\x00');
                   Buffer.add_substring out src off filesz
                 end
               end);
        if Hashtbl.length mapping = 0 then src
        else begin
          (* Section headers: append a remapped copy at the end
             (the original table usually sits inside the hole). *)
          let new_shoff = ref 0 in
          if e_shoff > 0 && e_shentsize >= 64 && e_shnum > 0
             && e_shoff + (e_shnum * e_shentsize) <= n
          then begin
            let cur = Buffer.length out in
            let aligned = (cur + 7) / 8 * 8 in
            Buffer.add_string out (String.make (aligned - cur) '\x00');
            new_shoff := aligned;
            for i = 0 to e_shnum - 1 do
              let o = e_shoff + (i * e_shentsize) in
              let sh = Bytes.of_string (String.sub src o e_shentsize) in
              let sh_type = get_u32 src (o + 4) in
              let sh_off = Int64.to_int (get_u64 src (o + 24)) in
              (* SHT_NOBITS (8) occupies no file bytes: leave it. *)
              if sh_type <> 8l && sh_off > hole_threshold then begin
                let delta =
                  List.fold_left
                    (fun acc (off, filesz, d) ->
                      if sh_off >= off && sh_off < off + filesz then d
                      else acc)
                    0 !deltas
                in
                if delta <> 0 then
                  set_u64 sh 24 (Int64.of_int (sh_off + delta))
              end;
              Buffer.add_bytes out sh
            done
          end;
          let bytes = Bytes.of_string (Buffer.contents out) in
          (* Rewrite phdr offsets in place; the phdr table itself
             may have been moved, so write at its new home. *)
          let new_phoff =
            match Hashtbl.find_opt mapping e_phoff with
            | Some v -> v
            | None -> e_phoff
          in
          Array.iteri
            (fun i (_, _, off, _, _, _) ->
              match Hashtbl.find_opt mapping off with
              | Some v ->
                  set_u64 bytes
                    (new_phoff + (i * e_phentsize) + 8)
                    (Int64.of_int v)
              | None -> ())
            ph;
          set_u64 bytes 32 (Int64.of_int new_phoff);
          if !new_shoff > 0 then set_u64 bytes 40 (Int64.of_int !new_shoff)
          else begin
            set_u64 bytes 40 0L;
            set_u16 bytes 60 0;
            set_u16 bytes 62 0
          end;
          Bytes.to_string bytes
        end

(* ---- plugin sources ---- *)

let plug_source =
  "#[unsafe(no_mangle)] extern \"C\" fn sa_rattle_f64_dot(a:*const f64,b:*const f64,n:i64,reps:i64)->f64 {\n\
  \ let mut s:f64=0.0; let mut r:i64=0;\n\
  \ while r<reps { let mut i:i64=0; while i<n {\n\
  \  s += unsafe { *((a as usize + (i as usize)*8) as *const f64) } * unsafe { *((b as usize + (i as usize)*8) as *const f64) };\n\
  \  i+=1; } r+=1; }\n\
  \ s }\n\
   fn main()->u8 { (unsafe { foreign_main(0, 0 as *const *const u8) } & 255) as u8 }\n\
   unsafe extern \"C\" { fn foreign_main(argc:i32,argv:*const *const u8)->i32; }\n"

let shim_source =
  "extern long sa_argc; extern char **sa_argv; extern char **sa_envp;\n\
   long sa_f_main(void);\n\
   int foreign_main(int argc,char**argv){sa_argc=argc;sa_argv=argv;\
   sa_envp=argv+argc+1;return (int)sa_f_main();}\n"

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
           (Printf.sprintf "%s exited %d" (String.concat " " (Array.to_list argv)) n))
  | _, Unix.WSIGNALED s ->
      raise (Error (Printf.sprintf "%s killed by signal %d" argv.(0) s))
  | _, Unix.WSTOPPED s ->
      raise (Error (Printf.sprintf "%s stopped by signal %d" argv.(0) s))

let write_file path contents =
  let oc = open_out_bin path in
  output_string oc contents;
  close_out oc

let read_file path =
  let ic = open_in_bin path in
  let len = in_channel_length ic in
  let s = really_input_string ic len in
  close_in ic;
  s

(* Build [out] (executable) from SA object-mode asm [sa_obj_asm]
   and runtime-mode asm [sa_runtime_asm].  Raises [Error] with a
   loud message on any missing tool or failed step. *)
let build ~sa_obj_asm ~sa_runtime_asm ~out =
  let p = platform () in
  if not (supported_platform p) then
    raise
      (Error
         (Printf.sprintf
            "--rattle-float=on is Linux x86_64 only (this platform: %s)"
            p));
  let rattle =
    match Sys.getenv_opt "SA_RATTLE_BIN" with
    | Some v when v <> "" -> v
    | _ -> "rattle"
  in
  let std_dir =
    match Sys.getenv_opt "SA_RATTLE_STD_DIR" with
    | Some v when v <> "" -> v
    | _ ->
        raise
          (Error
             "--rattle-float=on needs SA_RATTLE_STD_DIR pointing at the \
              official rattle library (core/src/lib.rt) matching \
              SA_RATTLE_BIN")
  in
  let core_root = Filename.concat std_dir "core/src/lib.rt" in
  if not (Sys.file_exists core_root) then
    raise (Error ("rattle core not found: " ^ core_root));
  let tmp =
    let base = Filename.temp_file "sa_rattle_float_" "" in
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
    write_file (at "plug.rt") plug_source;
    write_file (at "shim.c") shim_source;
    write_file (at "sa_obj.s") sa_obj_asm;
    write_file (at "sa_runtime.s") sa_runtime_asm;
    let lib = [| "--library-crates"; "core" |] in
    let rattle_step args = run (Array.concat [ [| rattle |]; args; lib ]) in
    (* core crate: interface/bodies/export/object *)
    rattle_step
      [| "interface"; core_root; "--crate-name"; "core"; "--output";
         at "core.rti"; "--codegen-output"; at "core.rtc" |];
    rattle_step
      [| "bodies"; core_root; "--crate-name"; "core"; "--output";
         at "core.bodies" |];
    rattle_step
      [| "export"; at "core.bodies"; "--crate-name"; "core"; "--output";
         at "core.export" |];
    rattle_step
      [| "object"; at "core.bodies"; "--crate-name"; "core"; "--output";
         at "core.o" |];
    (* plug crate (kernel + main -> foreign_main) *)
    let dep =
      [| "--interface"; at "core.rti"; "--codegen-interface"; at "core.rtc" |]
    in
    rattle_step
      (Array.concat
         [ [| "interface"; at "plug.rt"; "--crate-name"; "plug"; "--output";
              at "plug.rti"; "--codegen-output"; at "plug.rtc" |];
           dep ]);
    rattle_step
      (Array.concat
         [ [| "bodies"; at "plug.rt"; "--crate-name"; "plug"; "--output";
              at "plug.bodies" |];
           dep ]);
    rattle_step
      (Array.concat
         [ [| "export"; at "plug.bodies"; "--crate-name"; "plug";
              "--output"; at "plug.export" |];
           dep ]);
    rattle_step
      (Array.concat
         [ [| "object"; at "plug.bodies"; at "core.export"; "--crate-name";
              "plug"; "--output"; at "plug.o" |];
           dep ]);
    (* imports object naming the foreign kernel for the image *)
    rattle_step
      [| "imports"; at "plug.o"; "--crate-name"; "plug"; "--output";
         at "imports.o" |];
    (* SA foreign image: object unit + runtime (_start renamed so
       libc keeps the entry) + shim, linked by the system cc.
       The image itself is not run; rattle reads the foreign
       symbols/layout from it and owns the final link. *)
    run [| "as"; "-o"; at "sa_obj.o"; at "sa_obj.s" |];
    run [| "as"; "-o"; at "sa_runtime.o"; at "sa_runtime.s" |];
    run
      [| "objcopy"; "--redefine-sym"; "_start=sa_rattle_unused_start";
         at "sa_runtime.o"; at "sa_runtime2.o" |];
    run [| "cc"; "-c"; at "shim.c"; "-o"; at "shim.o" |];
    run
      [| "cc"; "-o"; at "image"; at "shim.o"; at "sa_obj.o";
         at "sa_runtime2.o"; at "imports.o" |];
    let linked = at "prog" in
    rattle_step
      [| "link"; at "core.o"; at "plug.o"; "--crate-name"; "plug";
         "--output"; linked; "--unproved"; "--image"; at "image" |];
    let bytes = compact_elf (read_file linked) in
    write_file out bytes;
    Unix.chmod out 0o755;
    cleanup ()
  with e ->
    cleanup ();
    raise e
