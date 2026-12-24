(* Declaration sublanguage checker (BH, referee J-1): the
   [shader] kind is the only bound sublanguage.  A shader
   declaration enters the shared top-level name table under
   its own name and is checked here (declaration rules,
   dimension/type rules, stage rules); diagnostics carry the
   referee's named prefixes (ShaderStageViolation,
   ShaderDimensionMismatch, ShaderDuplicateName, ...) so
   negative tests match by name.  Target emission is library
   code (referee J-7): a shader declaration lowers to no SA.

   The [@const] entries are the shader comptime surface: the
   literal default is evaluated at compile time and must
   match the declared type (ShaderConstTypeMismatch). *)

open Sla_ast

let is_bound_kind kind = kind = "shader"

let ty_name = function
  | Sh_float -> "f32" | Sh_int -> "i32" | Sh_uint -> "u32"
  | Sh_bool -> "bool" | Sh_vec2 -> "vec2" | Sh_vec3 -> "vec3"
  | Sh_vec4 -> "vec4" | Sh_mat3 -> "mat3" | Sh_mat4 -> "mat4"
  | Sh_sampler2d -> "sampler2D"

let components = function
  | Sh_float | Sh_int | Sh_uint -> 1
  | Sh_vec2 -> 2 | Sh_vec3 -> 3 | Sh_vec4 -> 4
  | Sh_bool | Sh_mat3 | Sh_mat4 | Sh_sampler2d -> 0

let is_scalar = function
  | Sh_float | Sh_int | Sh_uint -> true
  | _ -> false

let is_vector = function
  | Sh_vec2 | Sh_vec3 | Sh_vec4 -> true
  | _ -> false

let is_matrix = function
  | Sh_mat3 | Sh_mat4 -> true
  | _ -> false

let vec_of = function
  | 1 -> Some Sh_float | 2 -> Some Sh_vec2
  | 3 -> Some Sh_vec3 | 4 -> Some Sh_vec4
  | _ -> None

type stage = Init | Vertex | Fragment
type entry_kind = Input | Param | Constant | Variable

let check_shader (decl : shader_decl) =
  let fail fmt =
    Printf.ksprintf (fun msg -> Sla_error.error decl.shspan msg) fmt
  in
  let entries : (string, shader_ty * entry_kind) Hashtbl.t =
    Hashtbl.create 16
  in
  let groups : (string, shader_global) Hashtbl.t = Hashtbl.create 4 in
  let declare_name name =
    if name = "clip_position" || name = "frag_color" then
      fail "ShaderDuplicateName: `%s` is a reserved stage output name"
        name;
    if Hashtbl.mem entries name || Hashtbl.mem groups name then
      fail
        "ShaderDuplicateName: `%s` is declared more than once in \
         this shader"
        name
  in
  List.iter
    (fun g ->
       declare_name g.shgname;
       let seen = Hashtbl.create 8 in
       List.iter
         (fun f ->
            if Hashtbl.mem seen f.shfname then
              fail
                "ShaderDuplicateName: field `%s` is declared twice \
                 in @global struct `%s`"
                f.shfname g.shgname;
            Hashtbl.add seen f.shfname ())
         g.shgfields;
       Hashtbl.add groups g.shgname g)
    decl.shglobals;
  let add_fields kind fields =
    List.iter
      (fun f ->
         declare_name f.shfname;
         Hashtbl.add entries f.shfname (f.shfty, kind))
      fields
  in
  add_fields Input decl.shinputs;
  add_fields Param decl.shparams;
  add_fields Variable decl.shvars;
  List.iter
    (fun c ->
       declare_name c.shcname;
       Hashtbl.add entries c.shcname (c.shcty, Constant);
       let matches =
         match c.shcvalue with
         | Sh_lit_bool _ -> c.shcty = Sh_bool
         | Sh_lit_float _ -> c.shcty = Sh_float
         | Sh_lit_int v ->
             c.shcty = Sh_int || (c.shcty = Sh_uint && v >= 0L)
       in
       if not matches then
         fail
           "ShaderConstTypeMismatch: @const `%s` is declared %s but \
            its literal default has a different type"
           c.shcname (ty_name c.shcty))
    decl.shconsts;
  let resolve_writable name stage =
    if name = "clip_position" then begin
      if stage <> Vertex then
        fail
          "ShaderStageViolation: clip_position may only be written \
           in the vertex stage";
      Sh_vec4
    end else if name = "frag_color" then begin
      if stage <> Fragment then
        fail
          "ShaderStageViolation: frag_color may only be written in \
           the fragment stage";
      Sh_vec4
    end else
      match Hashtbl.find_opt entries name with
      | None ->
          fail "ShaderUnknownName: `%s` is not declared in this shader"
            name
      | Some (ty, Variable) -> ty
      | Some (_, Param) ->
          fail "ShaderReadOnlyAssign: @param `%s` is read-only" name
      | Some (_, Constant) ->
          fail "ShaderReadOnlyAssign: @const `%s` is read-only" name
      | Some (_, Input) ->
          fail "ShaderReadOnlyAssign: @input `%s` is read-only" name
  in
  let resolve_readable name stage =
    if name = "clip_position" then begin
      if stage <> Vertex then
        fail
          "ShaderStageViolation: clip_position is a vertex-stage \
           output and cannot be read in this stage";
      Sh_vec4
    end else if name = "frag_color" then begin
      if stage <> Fragment then
        fail
          "ShaderStageViolation: frag_color is a fragment-stage \
           output and cannot be read in this stage";
      Sh_vec4
    end else if Hashtbl.mem groups name then
      fail
        "ShaderUnqualifiedGlobal: @global struct `%s` must be \
         accessed as `%s.<field>`"
        name name
    else
      match Hashtbl.find_opt entries name with
      | None ->
          fail "ShaderUnknownName: `%s` is not declared in this shader"
            name
      | Some (ty, kind) ->
          if kind = Input && stage <> Vertex then
            fail
              "ShaderStageViolation: @input `%s` may only be read in \
               the vertex stage"
              name;
          ty
  in
  let check_swizzle base_ty mask is_lvalue =
    if not (is_vector base_ty) then
      fail "ShaderInvalidSwizzle: cannot swizzle %s" (ty_name base_ty);
    let len = String.length mask in
    if len = 0 || len > 4 then
      fail
        "ShaderInvalidSwizzle: swizzle `.%s` must have 1 to 4 \
         components"
        mask;
    let set =
      if mask.[0] = 'r' || mask.[0] = 'g' || mask.[0] = 'b'
         || mask.[0] = 'a'
      then "rgba" else "xyzw"
    in
    let seen = Array.make 4 false in
    String.iter
      (fun ch ->
         let idx =
           match String.index_opt set ch with
           | Some i -> i
           | None ->
               fail
                 "ShaderInvalidSwizzle: `.%s` mixes or uses unknown \
                  swizzle components"
                 mask
         in
         if idx >= components base_ty then
           fail
             "ShaderInvalidSwizzle: component `%c` does not exist on %s"
             ch (ty_name base_ty);
         if is_lvalue && seen.(idx) then
           fail
             "ShaderInvalidSwizzle: lvalue swizzle `.%s` repeats a \
              component"
             mask;
         seen.(idx) <- true)
      mask;
    match vec_of len with
    | Some ty -> ty
    | None -> fail "ShaderInvalidSwizzle: swizzle `.%s`" mask
  in
  let promote a b =
    if a = b then Some a
    else if a = Sh_float && (b = Sh_int || b = Sh_uint) then Some Sh_float
    else if b = Sh_float && (a = Sh_int || a = Sh_uint) then Some Sh_float
    else None
  in
  let check_arithmetic lhs rhs =
    if is_scalar lhs && is_scalar rhs then
      match promote lhs rhs with
      | Some ty -> ty
      | None ->
          fail "ShaderTypeMismatch: cannot combine %s with %s"
            (ty_name lhs) (ty_name rhs)
    else if is_vector lhs && rhs = Sh_float then lhs
    else if is_vector rhs && lhs = Sh_float then rhs
    else if is_vector lhs && is_vector rhs && lhs = rhs then lhs
    else if is_matrix lhs && rhs = Sh_float then lhs
    else if is_matrix rhs && lhs = Sh_float then rhs
    else if lhs = Sh_mat4 && rhs = Sh_vec4 then Sh_vec4
    else if lhs = Sh_vec4 && rhs = Sh_mat4 then Sh_vec4
    else if lhs = Sh_mat3 && rhs = Sh_vec3 then Sh_vec3
    else if lhs = Sh_vec3 && rhs = Sh_mat3 then Sh_vec3
    else if is_matrix lhs && lhs = rhs then lhs
    else
      fail "ShaderDimensionMismatch: cannot combine %s with %s"
        (ty_name lhs) (ty_name rhs)
  in
  let rec check_expr stage = function
    | Sh_float_lit _ -> Sh_float
    | Sh_int_lit _ -> Sh_int
    | Sh_bool_lit _ -> Sh_bool
    | Sh_ident name -> resolve_readable name stage
    | Sh_member (Sh_ident base, field)
      when Hashtbl.mem groups base ->
        let g = Hashtbl.find groups base in
        (match
           List.find_opt (fun f -> f.shfname = field) g.shgfields
         with
         | Some f -> f.shfty
         | None ->
             fail
               "ShaderUnknownMember: @global struct `%s` has no \
                field `%s`"
               g.shgname field)
    | Sh_member (base, field) ->
        check_swizzle (check_expr stage base) field false
    | Sh_sample (tex, uv) ->
        let tex_ty = check_expr stage tex in
        if tex_ty <> Sh_sampler2d then
          fail "ShaderSampleTarget: .get() samples a sampler2D, got %s"
            (ty_name tex_ty);
        let uv_ty = check_expr stage uv in
        if uv_ty <> Sh_vec2 then
          fail
            "ShaderSampleCoord: sampler2D coordinates must be vec2, \
             got %s"
            (ty_name uv_ty);
        Sh_vec4
    | Sh_construct (target, args) ->
        let arg_tys = List.map (check_expr stage) args in
        if is_vector target then begin
          let total =
            List.fold_left
              (fun acc arg_ty ->
                 if is_scalar arg_ty then acc + 1
                 else if is_vector arg_ty then acc + components arg_ty
                 else
                   fail "ShaderConstructType: cannot build %s from %s"
                     (ty_name target) (ty_name arg_ty))
              0 arg_tys
          in
          if total = components target
             || (match arg_tys with [ t ] -> is_scalar t | _ -> false)
          then target
          else
            fail "ShaderConstructArity: %s needs %d components, got %d"
              (ty_name target) (components target) total
        end else if is_matrix target then begin
          let order = if target = Sh_mat3 then 3 else 4 in
          match arg_tys with
          | [ t ] when is_scalar t || t = target -> target
          | _ ->
              List.iter
                (fun arg_ty ->
                   if not (is_scalar arg_ty) then
                     fail "ShaderConstructType: cannot build %s from %s"
                       (ty_name target) (ty_name arg_ty))
                arg_tys;
              if List.length arg_tys = order * order then target
              else
                fail
                  "ShaderConstructArity: %s needs %d scalar \
                   components, got %d"
                  (ty_name target) (order * order)
                  (List.length arg_tys)
        end else if is_scalar target then begin
          match arg_tys with
          | [ t ] when is_scalar t -> target
          | _ ->
              fail
                "ShaderConstructArity: %s construction takes one \
                 scalar argument"
                (ty_name target)
        end else
          fail "ShaderInvalidConstruct: %s cannot be constructed"
            (ty_name target)
    | Sh_call (name, _) ->
        fail
          "ShaderUnknownCall: `%s` is not a shader builtin in this \
           subset"
          name
    | Sh_neg inner ->
        let ty = check_expr stage inner in
        if is_scalar ty || is_vector ty || is_matrix ty then ty
        else
          fail "ShaderTypeMismatch: cannot negate %s" (ty_name ty)
    | Sh_not inner ->
        let ty = check_expr stage inner in
        if ty = Sh_bool then Sh_bool
        else
          fail "ShaderTypeMismatch: logical not needs bool, got %s"
            (ty_name ty)
    | Sh_binary (op, lhs_e, rhs_e) ->
        let lhs = check_expr stage lhs_e in
        let rhs = check_expr stage rhs_e in
        (match op with
         | Sh_and | Sh_or ->
             if lhs = Sh_bool && rhs = Sh_bool then Sh_bool
             else
               fail
                 "ShaderTypeMismatch: logical operators need bool \
                  operands, got %s and %s"
                 (ty_name lhs) (ty_name rhs)
         | Sh_eq | Sh_ne ->
             if lhs = rhs then Sh_bool
             else if is_scalar lhs && is_scalar rhs
                     && promote lhs rhs <> None
             then Sh_bool
             else
               fail "ShaderTypeMismatch: cannot compare %s with %s"
                 (ty_name lhs) (ty_name rhs)
         | Sh_lt | Sh_le | Sh_gt | Sh_ge ->
             if is_scalar lhs && is_scalar rhs
                && promote lhs rhs <> None
             then Sh_bool
             else
               fail
                 "ShaderTypeMismatch: ordered comparison needs \
                  numeric scalars, got %s and %s"
                 (ty_name lhs) (ty_name rhs)
         | Sh_mod ->
             if (lhs = Sh_int || lhs = Sh_uint) && lhs = rhs then lhs
             else
               fail
                 "ShaderTypeMismatch: %% needs matching integer \
                  operands, got %s and %s"
                 (ty_name lhs) (ty_name rhs)
         | Sh_add | Sh_sub | Sh_mul | Sh_div ->
             check_arithmetic lhs rhs)
  in
  let check_target stage = function
    | Sh_ident name -> resolve_writable name stage
    | Sh_member (Sh_ident base, field) ->
        if Hashtbl.mem groups base then
          fail
            "ShaderReadOnlyAssign: @global group `%s` is \
             host-provided and cannot be assigned"
            base;
        check_swizzle (resolve_writable base stage) field true
    | _ ->
        fail
          "ShaderAssignTarget: only a variable or stage output can \
           be assigned"
  in
  let rec check_stage stage stmts =
    List.iter
      (function
        | Sh_assign (target, value) ->
            let target_ty = check_target stage target in
            let value_ty = check_expr stage value in
            let int_lit_to_float =
              match value with
              | Sh_int_lit _ -> target_ty = Sh_float
              | _ -> false
            in
            if value_ty <> target_ty && not int_lit_to_float then
              fail "ShaderAssignTypeMismatch: cannot assign %s to %s"
                (ty_name value_ty) (ty_name target_ty)
        | Sh_if (cond, body) ->
            let cond_ty = check_expr stage cond in
            if cond_ty <> Sh_bool then
              fail
                "ShaderConditionType: an if condition must be bool, \
                 got %s"
                (ty_name cond_ty);
            check_stage stage body)
      stmts
  in
  check_stage Init decl.shinit;
  check_stage Vertex decl.shvertex;
  check_stage Fragment decl.shfragment
