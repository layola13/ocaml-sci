(* Single source of truth for the compiler version and the
   cache epoch.  See compiler_version.ml. *)

val version : string
val cache_epoch : int
val version_string : string

val cache_tag_of : version:string -> epoch:int -> string
val cache_tag : string

val sla_version_label_of : string -> string
val sla_epoch_label_of : int -> string
val sa_version_label_of : string -> string
val sa_epoch_label_of : int -> string

val sla_version_label : string
val sla_epoch_label : string
val sa_version_label : string
val sa_epoch_label : string

val sla_cache_stamp_of : version:string -> epoch:int -> string
val sla_cache_stamp : string
