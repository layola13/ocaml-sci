(* Target-conditional declaration materialization (face7,
   referee decl_materialize.zig / docs/target_conditional_decls.md).

   Source-text transform run before parsing: [// @target-begin]
   blocks with [// @target native] / [// @target wasm32]
   sections are reduced to the single variant for the
   compilation target.  Native everywhere except [build-wasm],
   which materializes the wasm32 variant (wasm32-width extern
   declarations).  Selection is loud: a missing or duplicated
   section, an unknown target name, an empty selected section,
   content outside a section, or a nested/unterminated/stray
   marker is a hard error with the referee's error name --
   nothing falls back to a default variant.  Files without
   marker-shaped text pass through byte-identical. *)

type target = Native | Wasm32

let target_name = function Native -> "native" | Wasm32 -> "wasm32"

(* Fast probe, referee-shaped: any marker at all (including a
   stray end/section marker, which is a hard error) routes the
   file through the full state machine.

   cold33 single pass, predicate-identical to the former
   four substring scans
   [contains "// @target-begin" || contains "// @target-end"
    || starts-with "// @target " || contains "\n// @target "]:
   every marker shape has [@] at offset 3 of [// @target], so
   scan [@] positions only; a hit needs [// ] immediately
   before and [target] immediately after, then either
   [-begin]/[-end] anywhere, or [ ] with the [//] at the
   start of the source or right after a newline. *)
let contains_target_blocks src =
  let n = String.length src in
  let has_at pos needle =
    let m = String.length needle in
    if pos < 0 || pos + m > n then false
    else begin
      let rec go k = k = m || (src.[pos + k] = needle.[k] && go (k + 1)) in
      go 0
    end
  in
  let rec scan from =
    match String.index_from_opt src from '@' with
    | None -> false
    | Some i ->
        if
          i >= 3
          && src.[i - 3] = '/' && src.[i - 2] = '/' && src.[i - 1] = ' '
          && has_at (i + 1) "target"
          && (has_at (i + 7) "-begin"
              || has_at (i + 7) "-end"
              || (i + 7 < n && src.[i + 7] = ' '
                  && (i = 3 || src.[i - 4] = '\n')))
        then true
        else scan (i + 1)
  in
  scan 0

type marker = Begin | End | Section of string | Not_marker

let classify trimmed =
  if trimmed = "// @target-begin" then Begin
  else if trimmed = "// @target-end" then End
  else if
    String.length trimmed > 11 && String.sub trimmed 0 11 = "// @target "
  then begin
    let name = String.sub trimmed 11 (String.length trimmed - 11) in
    (* Exactly [// @target <name>]; interior whitespace means
       prose, not a marker. *)
    if String.contains name ' ' || String.contains name '\t' then
      Not_marker
    else Section name
  end
  else Not_marker

let trim_line s =
  let n = String.length s in
  let i = ref 0 and j = ref (n - 1) in
  while !i < n && (s.[!i] = ' ' || s.[!i] = '\t' || s.[!i] = '\r') do
    incr i
  done;
  while !j >= !i && (s.[!j] = ' ' || s.[!j] = '\t' || s.[!j] = '\r') do
    decr j
  done;
  if !j < !i then "" else String.sub s !i (!j - !i + 1)

let materialize target src =
  if not (contains_target_blocks src) then src
  else begin
    let fail line name detail =
      Sla_error.error
        { Sla_error.start = 0; stop = 0; line; col = 1 }
        (Printf.sprintf
           "TargetDeclarationError: %s: %s (materializing for %s)"
           name detail (target_name target))
    in
    let out = Buffer.create (String.length src) in
    let in_block = ref false in
    let seen_native = ref false and seen_wasm32 = ref false in
    let section = ref None in
    let section_lines = ref 0 in
    let seen = function
      | Native -> !seen_native
      | Wasm32 -> !seen_wasm32
    in
    let mark_seen = function
      | Native -> seen_native := true
      | Wasm32 -> seen_wasm32 := true
    in
    let lines = String.split_on_char '\n' src in
    let total = List.length lines in
    List.iteri
      (fun idx raw ->
         let line = idx + 1 in
         let is_last = idx = total - 1 in
         let trimmed = trim_line raw in
         let empty_selected () =
           if !section = Some target && !section_lines = 0 then
             fail line "EmptyTargetSection"
               "the selected target section is empty"
         in
         match classify trimmed with
         | Begin ->
             if !in_block then
               fail line "NestedTargetBlock"
                 "@target-begin inside a @target block";
             in_block := true;
             seen_native := false;
             seen_wasm32 := false;
             section := None;
             section_lines := 0
         | End ->
             if not !in_block then
               fail line "EndWithoutTargetBlock"
                 "@target-end without @target-begin";
             empty_selected ();
             if not (seen target) then
               fail line "MissingTargetVariant"
                 "the block has no section for this target";
             in_block := false;
             section := None
         | Section name ->
             if not !in_block then
               fail line "TargetSectionOutsideBlock"
                 "@target section outside a @target block";
             let named =
               match name with
               | "native" -> Native
               | "wasm32" -> Wasm32
               | _ ->
                   fail line "UnknownTargetName"
                     (Printf.sprintf "unknown target `%s`" name)
             in
             empty_selected ();
             if seen named then
               fail line "DuplicateTargetVariant"
                 (Printf.sprintf "the %s section appears twice" name);
             mark_seen named;
             section := Some named;
             section_lines := 0
         | Not_marker ->
             if not !in_block then begin
               Buffer.add_string out raw;
               if not is_last then Buffer.add_char out '\n'
             end
             else if !section = None then begin
               if trimmed <> "" then
                 fail line "ContentOutsideTargetSection"
                   "content inside a @target block before any \
                    @target section"
               (* blank lines between markers carry no meaning *)
             end
             else begin
               incr section_lines;
               if !section = Some target then begin
                 Buffer.add_string out raw;
                 if not is_last then Buffer.add_char out '\n'
               end
             end)
      lines;
    if !in_block then begin
      if !section = Some target && !section_lines = 0 then
        fail total "EmptyTargetSection"
          "the selected target section is empty";
      fail total "UnterminatedTargetBlock"
        "@target block without @target-end"
    end;
    Buffer.contents out
  end
