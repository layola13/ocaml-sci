(* Differential oracle: same rich module as probe diff_module(),
   dump_text + dump_json from the ORIGINAL OCaml cap_contract.
   Built by diff_check.py from copies in /tmp; sart-wt untouched. *)
open Syntax

let inst body =
  { body; source_line = 1; expanded_line = 1; upstream = None;
    origin_file = "probe.sa"; raw_text = ""; from_macro = false }

let sig_ ?(params = []) ?(fkind = Sa_types.Normal) ?fails fname entry =
  { fid = 0; fname; params; fkind; return_cap = None;
    return_ty = Sa_types.Void; return_nominal = None;
    return_fallible = false; fails_declared = fails; entry;
    is_variadic = false; ignored = false; should_panic = false }

let param_nom pname nominal =
  { pname; pty = Sa_types.I64; pcap = Sa_types.By_value;
    pnominal = Some nominal }

let call0 func = Call { dst = None; func; args = [] }

let call_imm func =
  Call { dst = None; func;
         args = [ { acap = Sa_types.By_value; aval = Imm 0L } ] }

let diff_module =
  { sigs =
      [ sig_ "main" 0;
        sig_ ~params:[ param_nom "tok" "cap_fs" ] "f" 4;
        sig_ "helper" 6;
        sig_ ~params:[ param_nom "tok" "cap_fs_none" ] ~fails:0 "g" 8;
        sig_ ~fkind:Sa_types.External ~fails:fails_io_bit "sa_fs_open" 11;
        sig_ ~fkind:Sa_types.External "sa_net_connect" 12 ];
    consts = [];
    insts =
      [| inst (call_imm "f"); inst (call0 "helper");
         inst (call_imm "g"); inst (Return None);
         inst (call0 "sa_fs_open"); inst (Return None);
         inst (call0 "sa_net_connect"); inst (Return None);
         inst (Assume_cap { cap = "cap_fs"; source = "contract:nope:1" });
         inst (call0 "sa_fs_open"); inst (Return None) |] }

(* check-mode oracle for a few trap messages: prints message or PASS *)
let check_case name m =
  try
    Cap_contract.check m;
    Printf.printf "%s PASS\n" name
  with Trap.Trap_exn r -> Printf.printf "%s TRAP %s\n" name r.Trap.message

let denied_module =
  { sigs =
      [ sig_ "main" 0;
        sig_ ~params:[ param_nom "tok" "cap_fs_none" ] "g" 2;
        sig_ ~fkind:Sa_types.External "sa_fs_open" 4 ];
    consts = [];
    insts =
      [| inst (call_imm "g"); inst (Return None);
         inst (call0 "sa_fs_open"); inst (Return None) |] }

let fails_escape_module =
  { sigs =
      [ sig_ ~fails:0 "main" 0;
        sig_ ~fkind:Sa_types.External "sa_fs_open" 2 ];
    consts = [];
    insts = [| inst (call0 "sa_fs_open"); inst (Return None) |] }

let covered_module =
  { sigs =
      [ sig_ "main" 0;
        sig_ ~params:[ param_nom "tok" "cap_fs" ] "f" 2;
        sig_ ~fkind:Sa_types.External "sa_fs_open" 4 ];
    consts = [];
    insts =
      [| inst (call_imm "f"); inst (Return None);
         inst (call0 "sa_fs_open"); inst (Return None) |] }

let () =
  let rows = Cap_contract.dump_rows diff_module in
  print_string (Cap_contract.dump_text rows);
  print_string (Cap_contract.dump_json rows);
  check_case "cap_fs_denied" denied_module;
  check_case "fails_declared_escape" fails_escape_module;
  check_case "covered" covered_module
