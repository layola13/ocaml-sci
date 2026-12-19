type value = Simple of string | Error of string | Int of int64 | Bulk of string option | Array of value list option | Multi of value list
let rec encode = function
 | Simple s -> "+"^s^"\r\n" | Error s -> "-"^s^"\r\n"
 | Int n -> ":"^Int64.to_string n^"\r\n"
 | Bulk None -> "$-1\r\n" | Bulk (Some s) -> "$"^string_of_int (String.length s)^"\r\n"^s^"\r\n"
 | Multi xs -> String.concat "" (List.map encode xs)
 | Array None -> "*-1\r\n"
 | Array (Some xs) -> "*"^string_of_int (List.length xs)^"\r\n"^String.concat "" (List.map encode xs)
let parse s =
 let n=String.length s in
 let line i = match String.index_from_opt s i '\n' with
   | Some j when j>i && s.[j-1]='\r' -> Some (String.sub s i (j-i-1), j+1) | _ -> None in
 let rec go i = if i>=n then None else match s.[i] with
  | '+' -> (match line (i+1) with Some (v,j)->Some(Simple v,j)|None->None)
  | '-' -> (match line (i+1) with Some (v,j)->Some(Error v,j)|None->None)
  | ':' -> (match line (i+1) with Some (v,j)->(try Some(Int (Int64.of_string v),j) with _->None)|None->None)
  | '$' -> (match line (i+1) with Some (v,j)->(match int_of_string_opt v with
      | Some (-1)->Some(Bulk None,j)
      | Some len when len>=0 && j+len+2<=n && s.[j+len]='\r' && s.[j+len+1]='\n' -> Some(Bulk (Some (String.sub s j len)), j+len+2)
      | _->None)|None->None)
  | '*' -> (match line (i+1) with Some (v,j)->(match int_of_string_opt v with
      | Some (-1)->Some(Array None,j)
      | Some cnt when cnt>=0 ->
        let rec items k pos acc = if k=0 then Some(List.rev acc,pos) else
          match go pos with Some(x,p)->items (k-1) p (x::acc)|None->None in
        (match items cnt j [] with Some(xs,p)->Some(Array(Some xs),p)|None->None)
      | _->None)|None->None)
  | _ -> None in
 go 0
