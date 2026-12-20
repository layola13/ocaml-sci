(* Struct layout calculator ([sa layout], sci design section 3.6b).

   Alignment rules: i8/u8 align 1, i16/u16 align 2, i32/u32/f32
   align 4, i64/u64/f64/ptr/blob_handle align 8 (4 on 32-bit
   targets), v128 align 16.  Field sizes are the primitive sizes;
   the struct size is rounded up to its maximum alignment. *)

open Sa_types

let align_of ~target_bits = function
  | I1 | I8 | U8 -> 1
  | I16 | U16 -> 2
  | I32 | U32 | F32 -> 4
  | I64 | U64 | F64 | Blob_handle -> 8
  | Ptr -> if target_bits = 32 then 4 else 8
  | V128 -> 16
  | Void -> 1

let size_of ty = prim_type_bytes ty

let align_up n a = ((n + a - 1) / a) * a

(* unit 190: layout/parse/render walks at top level (were
   List.map/iter closures + offset/max_align refs per call;
   offsets, order and trap points verbatim) *)
type lay_state = { mutable lay_off : int; mutable lay_max : int }

let rec lay_walk st target_bits acc = function
  | [] -> List.rev acc
  | (name, ty) :: rest ->
      let al = align_of ~target_bits ty in
      st.lay_max <- max st.lay_max al;
      st.lay_off <- align_up st.lay_off al;
      let off = st.lay_off in
      st.lay_off <- off + size_of ty;
      lay_walk st target_bits ((name, off, size_of ty, al) :: acc) rest

(** Returns (fields with offsets, total size, struct alignment).
    Each field entry is (name, offset, size, align). *)
let layout ~target_bits fields =
  let st = { lay_off = 0; lay_max = 1 } in
  let laid = lay_walk st target_bits [] fields in
  let total = align_up st.lay_off st.lay_max in
  (laid, total, st.lay_max)

let rec pf_walk acc = function
  | [] -> List.rev acc
  | part :: rest ->
      let part = String.trim part in
      let field =
        match Util.split_once_outside_quotes part ':' with
        | (nm, Some ty) ->
            let nm = String.trim nm in
            let ty = String.trim ty in
            (match parse_nominal_type ty with
             | Ok (t, _) -> (nm, t)
             | Error _ ->
                 Trap.raise_report
                   (Trap.make Trap.Unsupported_type
                      ~message:(Printf.sprintf "unknown layout field type '%s'" ty) ()))
        | _ ->
            Trap.raise_report
              (Trap.make Trap.Unsupported_type
                 ~message:(Printf.sprintf "layout field must be name:type, got '%s'" part) ())
      in
      pf_walk (field :: acc) rest

let parse_fields s =
  let s = String.trim s in
  if s = "" then []
  else pf_walk [] (Util.split_on_char ',' s)

let rec rt_walk b name = function
  | [] -> ()
  | (fname, off, _sz, _al) :: rest ->
      Buffer.add_string b (Printf.sprintf "#def %s_%s = +%d\n" name fname off);
      rt_walk b name rest

let render_text ~name ~target_bits fields =
  let (laid, total, _align) = layout ~target_bits fields in
  let b = Buffer.create 256 in
  Buffer.add_string b (Printf.sprintf "#def %s_SIZE = %d\n" name total);
  rt_walk b name laid;
  Buffer.contents b

let rec rj_walk esc acc = function
  | [] -> List.rev acc
  | (fname, off, sz, al) :: rest ->
      rj_walk esc
        (Printf.sprintf
           "{\"name\":\"%s\",\"offset\":%d,\"size\":%d,\"align\":%d}"
           (esc fname) off sz al
         :: acc)
        rest

let render_json ~name ~target_bits fields =
  let (laid, total, align) = layout ~target_bits fields in
  let esc = Trap.json_escape in
  let fields_json = String.concat ", " (rj_walk esc [] laid) in
  Printf.sprintf
    "{\"name\":\"%s\",\"size\":%d,\"align\":%d,\"target_bits\":%d,\"fields\":[%s]}"
    (esc name) total align target_bits fields_json
