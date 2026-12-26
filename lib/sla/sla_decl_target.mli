(** Target-conditional declaration materialization: reduce
    [// @target-begin] blocks to the variant for one target
    before parsing (referee decl_materialize.zig). *)

type target = Native | Wasm32

val target_name : target -> string

(** Marker-shaped text present (the referee probe); such files
    must go through {!materialize}, and cache routes that work
    on raw source text must refuse them. *)
val contains_target_blocks : string -> bool

(** Reduce every target-conditional block to [target]'s
    variant; identity (byte-for-byte) without blocks.  Raises
    [Sla_error.Error] with the referee error name
    (MissingTargetVariant, DuplicateTargetVariant,
    UnknownTargetName, EmptyTargetSection,
    TargetSectionOutsideBlock, ContentOutsideTargetSection,
    NestedTargetBlock, EndWithoutTargetBlock,
    UnterminatedTargetBlock) on any malformed block. *)
val materialize : target -> string -> string
