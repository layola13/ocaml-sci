(* Small native/compat provenance checks; full suites belong in GHA.
   Run: ocaml unix.cma tools/slafix_mutret_regressions.ml *)
let compiler = Filename.concat (Sys.getcwd ()) "_build/default/bin/main.exe"
let read path =
  let ic = open_in_bin path in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic; s
let contains s sub =
  let rec loop i = i + String.length sub <= String.length s
    && (String.sub s i (String.length sub) = sub || loop (i + 1)) in
  loop 0
let cases = [
  "self", "fn get(&mut self) -> &mut i32 { &mut self.v }", true;
  "alias", "fn get(&mut self) -> &mut i32 { let r = &mut self.v; &mut *r }", true;
  "shadow", "fn get(&mut self, other: &mut i32) -> &mut i32 { let r = &mut self.v; let r = other; r }", false;
  "assign", "fn get(&mut self, other: &mut i32) -> &mut i32 { let mut r = &mut self.v; r = other; r }", false;
  "branch_assign", "fn get(&mut self, other: &mut i32, b: bool) -> &mut i32 { let mut r = &mut self.v; if b { r = other; } r }", false;
  "block_assign", "fn get(&mut self, other: &mut i32) -> &mut i32 { let mut r = &mut self.v; { r = other; } r }", false;
  "match_shadow", "fn get(&mut self, other: Option<&mut i32>) -> &mut i32 { let r = &mut self.v; match other { Some(r) => r, None => &mut self.v } }", false;
  "nested_return", "fn get(&mut self, other: &mut i32, b: bool) -> &mut i32 { if b { if b { return other; } } &mut self.v }", false;
  "loop_return", "fn get(&mut self, other: &mut i32, b: bool) -> &mut i32 { while b { if b { return other; } } &mut self.v }", false;
  "struct_wrapped", "fn get(&mut self) -> Holder { Holder { r: &mut self.v } }", false;
  "vec_wrapped", "fn get(&mut self) -> Vec<&mut i32> { let mut v: Vec<&mut i32> = Vec::new(); v.push(&mut self.v); v }", false;
  "parameter", "fn get(&mut self, other: &mut i32) -> &mut i32 { other }", false;
  "forward", "fn get(&mut self) -> &mut i32 { forward(&mut self.v) }", false;
  "wrapped", "fn get(&mut self) -> Option<&mut i32> { Some(&mut self.v) }", false;
]
let () =
  let directory = Filename.temp_file "sla-mutret-" "" in
  Sys.remove directory; Unix.mkdir directory 0o700;
  let failures = ref 0 in
  Fun.protect ~finally:(fun () ->
    Array.iter (fun n -> Sys.remove (Filename.concat directory n)) (Sys.readdir directory);
    Unix.rmdir directory) (fun () ->
    List.iter (fun (name, method_body, compat_ok) ->
      List.iter (fun compat ->
        let stem = name ^ (if compat then "-compat" else "-native") in
        let source = Filename.concat directory (stem ^ ".sla") in
        let output = Filename.concat directory stem in
        let log = output ^ ".log" in
        let oc = open_out_bin source in
        output_string oc ((if compat then "@rattle_compat;\n" else "")
          ^ (if name = "struct_wrapped" then "struct Holder { r: &mut i32 }\n" else "")
          ^ "struct Item { v: i32 } impl Item { " ^ method_body ^ " }\n"
          ^ (if name = "forward" then "fn forward(x: &mut i32) -> &mut i32 { x }\n" else "")
          ^ (if compat_ok then "fn main() -> i32 { let mut x = Item { v: 42 }; *x.get() }\n"
             else "fn main() -> i32 { 42 }\n"));
        close_out oc;
        let rc = Sys.command ("timeout 30 " ^ Filename.quote compiler ^ " build "
          ^ Filename.quote source ^ " --cold -o " ^ Filename.quote output
          ^ " >" ^ Filename.quote log ^ " 2>&1") in
        let diagnostic = read log in
        let allowed = compat && compat_ok in
        let ok =
          if allowed then rc = 0 && contains diagnostic "&mut return sourced"
            && Sys.command ("timeout 5 " ^ Filename.quote output ^ " >"
              ^ Filename.quote (output ^ ".run") ^ " 2>&1") = 42
            && read (output ^ ".run") = ""
          else rc > 0 && rc < 124 && not (Sys.file_exists output)
            && (contains diagnostic "&mut return values are frozen"
                || contains diagnostic "&mut fields are frozen"
                || contains diagnostic "storing &mut")
        in
        Printf.printf "%s %s compile=%d\n%!" (if ok then "PASS" else "FAIL") stem rc;
        if not ok then (incr failures; print_endline diagnostic)
      ) [false; true]
    ) cases);
  Printf.printf "%d passed; %d failed\n" (2 * List.length cases - !failures) !failures;
  exit (if !failures = 0 then 0 else 1)
