(* Capability contract, FS/NET strict boundary (user ruling
   2026-12-23: check is default-on for every module, no opt-in
   switch; legacy SA must all pass).

   Model
   -----
   - A function declares the capabilities it holds by taking token
     parameters of nominal type [cap_fs(i64)] / [cap_net(i64)], or
     explicitly renounces one with [cap_fs_none(i64)] /
     [cap_net_none(i64)].  Any such parameter makes the function
     "annotated": it holds exactly the declared set, nothing more.
   - An annotated function may only call externs / callees whose
     required capability set is a subset of what it holds.  Calling
     an unannotated helper does not launder authority: the helper's
     inferred requirement (transitive extern usage) is charged to
     the caller.
   - An unannotated (legacy) function has its required set inferred
     from the call graph and propagated to its callers.  Roots
     (main / @export / @test / @ffi_wrapper entry points) are
     granted both capabilities by entry policy, which is how the
     legacy corpus passes with the check always on.  There is no
     other grant path:
   - [assume_cap cap_fs from <source>] is only honoured in a root
     function with source [entry_policy]; a macro-generated assume
     ([from_macro]) is always rejected, and any other source is a
     forged assume and rejected.  User macros therefore cannot mint
     tokens or assumes.
   - Token parameters are linear: each may be passed on at most
     once, and may not be copied through assign/op/store/return.
   - [assert_cap cap_fs] requires the function to hold (annotated)
     or require (legacy, propagated upward) that capability.
   - Indirect calls in an annotated function that does not hold
     both capabilities are rejected: the callee's requirement
     cannot be proven.

   The check runs inside [Referee.verify], so build-asm and interp
   share it.  It is a single scan plus a worklist fixpoint over the
   call graph. *)

open Syntax

let cap_fs_bit = 1
let cap_net_bit = 2
let cap_all = cap_fs_bit lor cap_net_bit

let cap_name bit = if bit = cap_fs_bit then "cap_fs" else "cap_net"

let mask_names mask =
  let parts =
    (if mask land cap_fs_bit <> 0 then [ "cap_fs" ] else [])
    @ (if mask land cap_net_bit <> 0 then [ "cap_net" ] else [])
  in
  match parts with [] -> "none" | _ -> String.concat "+" parts

let starts_with s p =
  let n = String.length p in
  String.length s >= n && String.sub s 0 n = p

(* FS/NET extern classification table (prefix rules over the sa_*
   extern surface; cross-unit sa_f_ references are unwrapped). *)
let fs_prefixes = [ "sa_fs_"; "sa_std_fs_"; "sa_fd_" ]

let net_prefixes =
  [ "sa_net_"; "sa_netx_"; "sa_http_"; "sa_std_ws_"; "sa_std_http";
    "sa_std_tls_"; "sa_std_dtls_"; "sa_std_quic_"; "sa_std_ssh_";
    "sa_std_net_"; "sa_ws_"; "sa_mysql_"; "sa_pg_" ]

let extern_cap_mask name =
  let name =
    if starts_with name "sa_f_" then
      String.sub name 5 (String.length name - 5)
    else name
  in
  let mask = ref 0 in
  if List.exists (starts_with name) fs_prefixes then
    mask := !mask lor cap_fs_bit;
  if List.exists (starts_with name) net_prefixes then
    mask := !mask lor cap_net_bit;
  !mask

let cap_of_nominal = function
  | Some "cap_fs" -> Some (cap_fs_bit, true)
  | Some "cap_net" -> Some (cap_net_bit, true)
  | Some "cap_fs_none" -> Some (cap_fs_bit, false)
  | Some "cap_net_none" -> Some (cap_net_bit, false)
  | _ -> None

(* (annotated, declared-held mask, explicit-none mask) *)
let declared_caps (s : func_sig) =
  let annotated = ref false in
  let held = ref 0 in
  let none_ = ref 0 in
  List.iter
    (fun p ->
       match cap_of_nominal p.pnominal with
       | Some (bit, true) ->
           annotated := true;
           held := !held lor bit
       | Some (bit, false) ->
           annotated := true;
           none_ := !none_ lor bit
       | None -> ())
    s.params;
  (!annotated, !held, !none_)

let is_root (s : func_sig) =
  s.fname = "main"
  || (match s.fkind with
      | Sa_types.Exported | Sa_types.Test_func | Sa_types.Ffi_wrapper ->
          true
      | _ -> false)

let fail_at (s : func_sig) inst msg =
  Trap.raise_report
    (Trap.make Trap.Capability_mismatch ~message:msg
       ~file:inst.origin_file ~line:inst.expanded_line
       ~source_line:inst.source_line
       ~func:(write_header s) ())

let cap_bit_of_name (s : func_sig) inst = function
  | "cap_fs" -> cap_fs_bit
  | "cap_net" -> cap_net_bit
  | other ->
      fail_at s inst
        (Printf.sprintf
           "cap-contract: unknown capability '%s' in function '%s' \
            (want cap_fs or cap_net)"
           other s.fname)

type finfo = {
  sig_ : func_sig;
  annotated : bool;
  declared : int;
  mutable required : int; (* inferred requirement charged to callers *)
  mutable assume_grant : int; (* entry-policy assume grants (roots) *)
  calls : (instruction * string) list; (* direct call sites *)
  mutable callees : string list;
}

let check (m : module_) =
  (* first definition wins, matching Syntax.find_sig *)
  let infos : (string, finfo) Hashtbl.t = Hashtbl.create 64 in
  let order = ref [] in
  List.iter
    (fun s ->
       if has_body s && not (Hashtbl.mem infos s.fname) then begin
         let (annotated, declared, none_) = declared_caps s in
         if declared land none_ <> 0 then begin
           let (lo, _) = func_range m s in
           let inst =
             if lo < Array.length m.insts then m.insts.(lo)
             else
               { body = Label ""; source_line = 0; expanded_line = 0;
                 upstream = None; origin_file = ""; raw_text = "";
                 from_macro = false }
           in
           fail_at s inst
             (Printf.sprintf
                "cap-contract: function '%s' both holds and renounces %s"
                s.fname (mask_names (declared land none_)))
         end;
         let info =
           { sig_ = s; annotated; declared; required = 0;
             assume_grant = 0; calls = []; callees = [] }
         in
         Hashtbl.add infos s.fname info;
         order := info :: !order
       end)
    m.sigs;
  let infos_list = List.rev !order in
  (* single scan per function: direct extern requirements, call
     edges, assume/assert, token linearity, indirect calls *)
  let callers_of : (string, finfo list) Hashtbl.t = Hashtbl.create 64 in
  List.iter
    (fun info ->
       let s = info.sig_ in
       let (lo, hi) = func_range m s in
       let token_params =
         List.filter_map
           (fun p ->
              match cap_of_nominal p.pnominal with
              | Some (_, true) -> Some p.pname
              | _ -> None)
           s.params
       in
       let token_uses = Hashtbl.create 4 in
       let note_token_use inst name =
         if List.mem name token_params then begin
           let n = try Hashtbl.find token_uses name with Not_found -> 0 in
           if n >= 1 then
             fail_at s inst
               (Printf.sprintf
                  "cap-contract: capability token '%s' in function '%s' \
                   used more than once (tokens are linear, move-only)"
                  name s.fname);
           Hashtbl.replace token_uses name (n + 1)
         end
       in
       let forbid_token_copy inst = function
         | Reg r when List.mem r token_params ->
             fail_at s inst
               (Printf.sprintf
                  "cap-contract: capability token '%s' in function '%s' \
                   may not be copied (tokens are linear, move-only)"
                  r s.fname)
         | _ -> ()
       in
       let calls = ref [] in
       for i = lo to hi - 1 do
         let inst = m.insts.(i) in
         match inst.body with
         | Call { func; args; _ } ->
             calls := (inst, func) :: !calls;
             List.iter
               (fun a ->
                  match a.aval with
                  | Reg r -> note_token_use inst r
                  | _ -> ())
               args;
             (match Hashtbl.find_opt infos func with
              | Some _ ->
                  info.callees <- func :: info.callees;
                  let prev =
                    try Hashtbl.find callers_of func with Not_found -> []
                  in
                  Hashtbl.replace callers_of func (info :: prev)
              | None ->
                  (* extern / cross-unit: charge its classified mask *)
                  info.required <-
                    info.required lor extern_cap_mask func)
         | Call_indirect _ ->
             if info.annotated && info.declared <> cap_all then
               fail_at s inst
                 (Printf.sprintf
                    "cap-contract: annotated function '%s' holds %s but \
                     makes an indirect call whose FS/NET requirement \
                     cannot be proven"
                    s.fname (mask_names info.declared))
         | Assume_cap { cap; source } ->
             let bit = cap_bit_of_name s inst cap in
             if inst.from_macro then
               fail_at s inst
                 (Printf.sprintf
                    "cap-contract: macro-generated assume_cap %s in \
                     function '%s' is forbidden (user macros cannot \
                     mint capability assumes)"
                    cap s.fname)
             else if source <> "entry_policy" || not (is_root s) then
               fail_at s inst
                 (Printf.sprintf
                    "cap-contract: forged assume_cap %s from '%s' in \
                     function '%s': source does not trace to entry \
                     policy or a registered contract"
                    cap source s.fname)
             else info.assume_grant <- info.assume_grant lor bit
         | Assert_cap { cap } ->
             let bit = cap_bit_of_name s inst cap in
             if info.annotated then begin
               if (info.declared lor info.assume_grant) land bit = 0 then
                 fail_at s inst
                   (Printf.sprintf
                      "cap-contract: assert_cap %s in function '%s' \
                       which holds %s"
                      cap s.fname (mask_names info.declared))
             end
             else info.required <- info.required lor bit
         | Assign { src; _ } -> forbid_token_copy inst src
         | Op { a; b; c; _ } ->
             forbid_token_copy inst a;
             Option.iter (forbid_token_copy inst) b;
             Option.iter (forbid_token_copy inst) c
         | Store { value; _ } -> forbid_token_copy inst value
         | Return (Some v) -> forbid_token_copy inst v
         | _ -> ()
       done;
       (* annotated functions require exactly their declared set
          from callers; legacy functions require what they use *)
       if info.annotated then
         info.required <- info.declared land lnot info.assume_grant;
       ignore calls)
    infos_list;
  (* fixpoint: propagate inferred requirements to legacy callers *)
  let queue = Queue.create () in
  let in_queue = Hashtbl.create 64 in
  let enqueue info =
    if not (Hashtbl.mem in_queue info.sig_.fname) then begin
      Hashtbl.add in_queue info.sig_.fname ();
      Queue.add info queue
    end
  in
  List.iter enqueue infos_list;
  while not (Queue.is_empty queue) do
    let info = Queue.pop queue in
    Hashtbl.remove in_queue info.sig_.fname;
    if not info.annotated then begin
      let before = info.required in
      List.iter
        (fun callee ->
           match Hashtbl.find_opt infos callee with
           | Some ci -> info.required <- info.required lor ci.required
           | None -> ())
        info.callees;
      if info.required <> before then
        (match Hashtbl.find_opt callers_of info.sig_.fname with
         | Some callers -> List.iter enqueue callers
         | None -> ())
    end
  done;
  (* strict check for annotated functions, per call site *)
  List.iter
    (fun info ->
       if info.annotated then begin
         let s = info.sig_ in
         let held = info.declared lor info.assume_grant in
         let (lo, hi) = func_range m s in
         for i = lo to hi - 1 do
           let inst = m.insts.(i) in
           match inst.body with
           | Call { func; _ } ->
               let need =
                 match Hashtbl.find_opt infos func with
                 | Some ci -> ci.required
                 | None -> extern_cap_mask func
               in
               if need land lnot held <> 0 then
                 fail_at s inst
                   (Printf.sprintf
                      "cap-contract: function '%s' holds %s but calls \
                       '%s' which requires %s (FS/NET boundary)"
                      s.fname (mask_names held) func (mask_names need))
           | _ -> ()
         done
       end)
    infos_list
